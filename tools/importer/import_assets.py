#!/usr/bin/env python3
"""Converts art, sound and music from your own HoMM3 install into assets/imported/.

    python tools/importer/import_assets.py import  [--game DIR]
    python tools/importer/import_assets.py detect
    python tools/importer/import_assets.py list    [--game DIR] [PATTERN]
    python tools/importer/import_assets.py extract [--game DIR] --out DIR NAME...
    python tools/importer/import_assets.py preview [--game DIR] TOWN [options]
    python tools/importer/import_assets.py repeat  [--game DIR] PCX [options]

The game folder is only read. Standard library only, Python 3.8 or newer.
"""
import argparse
import fnmatch
import hashlib
import json
import multiprocessing
import multiprocessing.connection
import os
import struct
import sys
import threading
import time
import traceback
import zlib
from concurrent.futures import FIRST_COMPLETED, ProcessPoolExecutor, wait
from concurrent.futures.process import BrokenProcessPool
from pathlib import Path

sys.dont_write_bytecode = True

from archives import ArchiveError, open_archive  # noqa: E402
from audio import AudioError, to_pcm_wav  # noqa: E402
from converters import CONVERTERS  # noqa: E402
from images import Def, ImageError, decode_pcx, sprite_colors  # noqa: E402
from siege_faults import find_faults, marked  # noqa: E402
from siege_preview import PreviewError, Pictures, compose, enlarged, find_repeats, run_on, side_by_side, town_rules  # noqa: E402

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
DEFAULT_OUT = REPO / "assets" / "imported"
REPORT = "import_report.json"
# Lies in the output folder while an import runs: files newer than it, when it is
# still there at the next, are from one cut short.
STARTED = "import_started"
# Failures that spoil one asset but not the whole import. A cut-short file gives
# struct.error, a table with fewer rows than the map asks for IndexError.
ASSET_ERRORS = (ArchiveError, ImageError, AudioError, KeyError, ValueError, IndexError, struct.error, zlib.error, OSError)
# Job types whose assets take seconds each (a menu word takes about 3). They are
# handed out first, one per batch, so they don't hold up the end of the import.
SLOW_TYPES = {"menu_words"}


class ImportFailed(Exception):
    """A problem to show the user as is."""


# HoMM3's players, in the order of players.pal: red, blue, tan, green, orange,
# purple, teal, pink. Art in the first player's colour ("player_color": 0) is
# also made in every other's, as <id>_player<n> (AssetDB.PLAYER_SUFFIX).
PLAYER_COLORS = 8
PLAYER_SUFFIX = "_player%d"


def player_color_jobs(jobs):
    """For each job (or item of a job) in the first player's colour, the same
    for players 1 to 7 under <id>_player<n>. Other colours are left as they are."""
    more = []
    for job in jobs:
        items = job.get("items")
        own = [key for key, item in items.items()
               if isinstance(item, dict) and item.get("player_color") == 0] if isinstance(items, dict) else []
        if job.get("player_color") != 0 and not own:
            continue
        for player in range(1, PLAYER_COLORS):
            suffix = PLAYER_SUFFIX % player
            copy = json.loads(json.dumps(job))
            if job.get("player_color") == 0:
                copy["player_color"] = player
                if "id" in copy:
                    copy["id"] += suffix
                if isinstance(items, dict):
                    copy["items"] = {key + suffix: item for key, item in copy["items"].items()}
            else:
                copy["items"] = {key + suffix: dict(copy["items"][key], player_color=player) for key in own}
            more.append(copy)
    return more


def load_map():
    """asset_map.json, with a job added for each player colour of the jobs that have them."""
    path = HERE / "asset_map.json"
    try:
        asset_map = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise ImportFailed(f"cannot read {path}: {error}") from error
    # After the map's own jobs, so those keep their numbers.
    asset_map["jobs"] = asset_map["jobs"] + player_color_jobs(asset_map["jobs"])
    return asset_map


def child(folder, relative):
    """folder/relative, matching each part without regard to case."""
    path = Path(folder)
    for part in relative.split("/"):
        direct = path / part
        if not direct.exists() and path.is_dir():
            direct = next((p for p in path.iterdir() if p.name.lower() == part.lower()), direct)
        path = direct
    return path


def missing_files(folder, asset_map):
    """The files a HoMM3 Complete install must have that the folder lacks."""
    return [f for f in asset_map["install"]["required"] if not child(folder, f).is_file()]


def detect(asset_map):
    """The first of asset_map.json's usual install places that holds the game, or None."""
    for candidate in asset_map["install"]["candidates"]:
        folder = Path(candidate.replace("{repo}", str(REPO))).resolve()
        if not missing_files(folder, asset_map):
            return folder
    return None


# Beside an installed game, as GameFolder.MARKER in scripts/game_folder.gd.
INSTALL_MARKER = "h3survivors_install.json"
# Beside the progress file, what went wrong when the import broke off unexpectedly.
LOG_FILE = "import_log.txt"


def output_problem(target, folder):
    """Why the import may not write to target, or None. Never into the game folder
    itself or any of its own folders. The game's own install inside it (the
    install screen's In HoMM3 Folder, holding INSTALL_MARKER) is fine below its top."""
    if target == folder:
        return "the output folder must not be the game folder"
    if folder in target.parents:
        own = folder / target.relative_to(folder).parts[0]
        if own == target or not (own / INSTALL_MARKER).is_file():
            return "the output folder must not be inside the game folder"
    return None


def find_game(argument, asset_map):
    """The install folder: the one given (checked), else the one detect() finds."""
    if argument:
        folder = Path(argument).resolve()
        missing = missing_files(folder, asset_map)
        if missing:
            raise ImportFailed(f"{folder} is not a HoMM3 Complete install: missing {', '.join(missing)}")
        return folder
    folder = detect(asset_map)
    if folder is None:
        raise ImportFailed("no HoMM3 install found. Point to it with --game DIR.")
    return folder


class Game:
    """Read-only access to the install. Later archives are fallbacks. An archive that
    can't be read stops everything only when the install requires it; else it is left
    out and named in notes, and its assets are missing."""

    def __init__(self, folder, asset_map):
        self.folder = folder
        self.music_dir = asset_map["music_dir"]
        self.archives = {}
        self.notes = []
        for kind, files in asset_map["archives"].items():
            self.archives[kind] = []
            for name in files:
                path = child(folder, name)
                if not path.is_file():
                    continue
                try:
                    self.archives[kind].append(open_archive(path))
                except ArchiveError as error:
                    if name in asset_map["install"]["required"]:
                        raise
                    self.notes.append(f"left out: {error}")

    def _find(self, kind, name):
        return next((a for a in self.archives[kind] if name.lower() in a.entries), None)

    def has(self, kind, name):
        return self._find(kind, name) is not None

    def read(self, kind, name):
        """An entry's bytes from the first archive of that kind that has it."""
        archive = self._find(kind, name)
        if archive is None:
            raise ArchiveError(f"'{name}' is not in the {kind} archives")
        return archive.read(name)

    def read_music(self, name):
        """A music file's bytes, from the install's music folder."""
        path = child(self.folder, f"{self.music_dir}/{name}")
        if not path.is_file():
            raise ArchiveError(f"music file '{name}' is missing")
        return path.read_bytes()


# A translated table keeps its rows but none of these names, or the odd one spelled alike.
FEW_NAMES = 4  # fewer than one in this many
TABLE_ROWS = 20


def is_translated(game, asset_map):
    """Whether the install is clearly in another language: each table in
    install.english can be read and is a whole one, and hardly any of the English
    names listed for it are in its first column. The names make the asset ids, so
    such an install would give ids the game doesn't know. In doubt False: a mod may
    rename some, and a table that can't be read says nothing."""
    tables = asset_map["install"].get("english", {})
    for table, known in tables.items():
        try:
            text = game.read("bitmaps", table).decode("cp1252", "replace")
        except ASSET_ERRORS:
            return False
        names = {row.split("\t")[0].strip().lower() for row in text.splitlines() if "\t" in row} - {""}
        found = sum(name.lower() in names for name in known)
        if len(names) < TABLE_ROWS or found * FEW_NAMES >= len(known):
            return False
    return bool(tables)


def _replace(source, target):
    """os.replace, waiting a little while the game has the target open."""
    for attempt in range(50):
        try:
            os.replace(source, target)
            return
        except PermissionError:
            if attempt == 49:
                raise
            time.sleep(0.02)


class Output:
    """Writes below one folder and remembers what it wrote."""

    def __init__(self, folder):
        self.folder = folder
        self.files = []

    def write(self, relative, data):
        """Writes a file under the output folder, refusing a path that leaves it."""
        # Checked on the text, not with resolve(): that misreads paths on Windows
        # while another worker is creating the same folders.
        parts = Path(relative).parts
        if not parts or Path(relative).is_absolute() or Path(relative).drive or ".." in parts:
            raise ValueError(f"'{relative}' points outside the output folder")
        path = self.folder.joinpath(*parts)
        path.parent.mkdir(parents=True, exist_ok=True)
        # Written aside and then swapped in, so the game, which may be running
        # on the old art meanwhile, never reads half a file.
        part = path.with_name(path.name + ".part")
        part.write_bytes(data)
        _replace(part, path)
        self.files.append(relative)

    def write_json(self, relative, value):
        self.write(relative, json.dumps(value, indent=1).encode("utf-8"))

    def remove_stale(self, previous, kept):
        """Delete what an earlier import listed in previous and this one did not
        make (kept), never anything else, and folders that end up empty."""
        kept = set(kept)
        folders = set()
        for relative in previous:
            if relative in kept or not isinstance(relative, str):
                continue
            # Checked on the text, as in write(): resolve() is slow on Windows.
            parts = Path(relative).parts
            if not parts or Path(relative).is_absolute() or Path(relative).drive or ".." in parts:
                continue
            path = self.folder.joinpath(*parts)
            if path.is_file():
                path.unlink()
                folders.update(p for p in path.parents if self.folder in p.parents)
        # Deepest first. Only folders that are now empty can be removed.
        for folder in sorted(folders, key=lambda p: len(p.parts), reverse=True):
            if not any(folder.iterdir()):
                folder.rmdir()


def job_label(job):
    """A job's name in reports and messages."""
    return job.get("id") or job.get("id_prefix") or job.get("def") or job["type"]


def item_ids(job):
    """The asset ids a job's items make, such as every piece in a sprites job."""
    items = job.get("items")
    if not isinstance(items, dict):
        return []
    return [job.get("id_prefix", "") + key for key in items]


def job_matches(job, pattern):
    """Whether --only picks the job: its label or any of its item ids match the
    pattern (with * and ?), or start with it when it ends in "/". So
    'ui/siege/tower/' picks every job with a Tower siege picture, whole."""
    def matches(name):
        return fnmatch.fnmatch(name, pattern) or (pattern.endswith("/") and name.startswith(pattern))
    return any(matches(name) for name in [job_label(job)] + item_ids(job))


def read_report(folder):
    """The last import's report, or {} if there is none to go by."""
    return read_report_file(folder / REPORT)


def read_report_file(path):
    """A report read from its file, or {} if there is none to go by."""
    try:
        report = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return report if isinstance(report, dict) else {}


def previous_files(previous):
    """The files a report lists, as a set."""
    files = previous.get("files", [])
    return {f for f in files if isinstance(f, str)} if isinstance(files, list) else set()


def merge_reports(previous, partial, tried=()):
    """The report after an --only import, which adds to what is already there.
    The map version and count stay the last full import's, so the game still
    offers to import again when the map has changed (0: there never was one).
    tried: the ids of the assets this import made or tried to; an earlier failure
    of theirs goes. An earlier job that made one of the same files goes too: the
    file on disk is no longer its, so it must not count as unchanged."""
    redone = set(partial["files"])
    retried = {m["id"] for m in partial["missing"]} | set(tried)
    rewritten = {f for job in partial.get("jobs", {}).values() for f in job["files"]}
    kept = {key: job for key, job in previous.get("jobs", {}).items() if rewritten.isdisjoint(job.get("files", []))}
    return dict(
        partial,
        map_version=previous.get("map_version", 0),
        imported=previous.get("imported", partial["imported"]),
        missing=[m for m in previous.get("missing", []) if m["id"] not in retried] + partial["missing"],
        files=[f for f in previous.get("files", []) if f not in redone] + partial["files"],
        jobs={**kept, **partial.get("jobs", {})},
    )


class Progress:
    """One JSON object in a file, which the game polls."""

    # The game reads the file once a frame; writing it for every asset would
    # hold up the main process, which hands out the work.
    EVERY = 0.05

    def __init__(self, path):
        self.path = Path(path) if path else None
        self._written = 0.0

    def log(self, text):
        """Writes text to LOG_FILE beside the progress file; returns its path, or
        None without a progress file or when it can't be written."""
        if not self.path:
            return None
        log = self.path.with_name(LOG_FILE)
        try:
            log.write_text(text, encoding="utf-8")
        except OSError:
            return None
        return log

    def update(self, **state):
        """Writes the progress file, at most every EVERY seconds; the last update always
        gets through."""
        if self.path:
            # Replacing fails while the game is reading. A later update makes up for
            # a lost one, but the last one has to arrive.
            final = "finished" in state or "error" in state
            if not final and time.monotonic() - self._written < self.EVERY:
                return
            self._written = time.monotonic()
            temp = self.path.with_suffix(".tmp")
            temp.write_text(json.dumps(state), encoding="utf-8")
            for _attempt in range(100 if final else 1):
                try:
                    temp.replace(self.path)
                    return
                except PermissionError:
                    time.sleep(0.05)


def build_tasks(game, output, jobs):
    """Every asset's (id, work) in map order, the jobs that failed outright, the
    indexes of the slow tasks (from SLOW_TYPES jobs) and each task's job number.
    The same install and map always give the same list, which the workers rely on."""
    missing = []
    tasks = []
    slow = []
    owners = []
    for number, job in jobs:
        try:
            made = list(CONVERTERS[job["type"]](game, output, job))
        except ASSET_ERRORS as error:
            missing.append({"id": job_label(job), "reason": f"job {number}: {error!r}"})
            continue
        if job["type"] in SLOW_TYPES:
            slow += range(len(tasks), len(tasks) + len(made))
        tasks += made
        owners += [number] * len(made)
    return tasks, missing, slow, owners


def code_stamp():
    """Changes whenever the importer's code does, which may change any output."""
    digest = hashlib.sha1()
    for path in sorted(HERE.glob("*.py")):
        digest.update(path.name.encode("utf-8") + b"\0" + path.read_bytes())
    return digest.hexdigest()


def install_stamp(folder, asset_map):
    """Changes when the install does: another folder, or an archive replaced."""
    parts = [str(folder), asset_map["music_dir"]]
    for kind, files in sorted(asset_map["archives"].items()):
        for name in files:
            path = child(folder, name)
            stat = path.stat() if path.is_file() else None
            parts.append(f"{kind}:{name}:{stat.st_size}:{stat.st_mtime_ns}" if stat else f"{kind}:{name}:-")
    return "\n".join(parts)


def fingerprint(job, stamp):
    """What a job's output depends on: its map entry, the code and the install."""
    text = stamp + "\n" + json.dumps(job, sort_keys=True)
    return hashlib.sha1(text.encode("utf-8")).hexdigest()


def reusable_jobs(previous, prints, folder, elsewhere=frozenset(), cut_short=None):
    """Job numbers whose output from the last import can stay: the same
    fingerprint, nothing missing (a failure is tried again: a file may have been
    held for a moment, or been added since), and every file it made is still there,
    in the folder or kept elsewhere (the names in elsewhere, as the game's art pack
    holds them). cut_short is when an import that never finished began: a file
    written since is that one's, perhaps from another map or install."""
    done = previous.get("jobs", {}) if isinstance(previous.get("jobs"), dict) else {}
    reuse = set()

    def stands(name):
        file = folder / name
        if not file.is_file():
            return name in elsewhere
        return cut_short is None or file.stat().st_mtime_ns < cut_short

    for number, key in prints.items():
        entry = done.get(key)
        if isinstance(entry, dict) and not entry.get("missing") and all(
                isinstance(f, str) and stands(f) for f in entry.get("files", [])):
            reuse.add(number)
    return reuse


def run_task(tasks, output, index):
    """(files written, missing entry or None) for one task."""
    asset_id, work = tasks[index]
    output.files = []
    try:
        work()
    except ASSET_ERRORS as error:
        return output.files, {"id": asset_id, "reason": str(error)}
    return output.files, None


# Each worker process builds its own task list once, since work can't be sent
# between processes, and is then handed task numbers.
_worker = {}


def _exit_with_parent():
    """The game stops an import by killing the main process, which would leave
    the workers running, so each one leaves when the main process is gone."""
    multiprocessing.connection.wait([multiprocessing.parent_process().sentinel])
    os._exit(1)


def _start_worker(folder, target, numbers):
    """numbers are the jobs' places in the map, which each worker reads itself:
    sent along, the map makes the main process wait for every worker to start
    up before it can start the next, 2 seconds for 16 of them."""
    threading.Thread(target=_exit_with_parent, daemon=True).start()
    asset_map = load_map()
    jobs = [(number, asset_map["jobs"][number]) for number in numbers]
    game = Game(folder, asset_map)
    output = Output(target)
    _worker.update(output=output, tasks=build_tasks(game, output, jobs)[0])


def _run_batch(indexes):
    """In a worker process: runs those tasks, as [(index, files, problem)]."""
    return [(i, *run_task(_worker["tasks"], _worker["output"], i)) for i in indexes]


def worker_count(tasks):
    """Processes to convert with: one per core, at most 16, and one per 50 tasks."""
    return max(1, min(os.cpu_count() or 1, 16, tasks // 50))


def make_batches(indexes, slow, size=4):
    """The task indexes in batches: each slow one alone and first, then the
    rest in map order, size at a time, so that slow assets don't end up
    together or at the end."""
    wanted = set(indexes)
    slow = [i for i in slow if i in wanted]
    slow_set = set(slow)
    rest = [i for i in indexes if i not in slow_set]
    return [[i] for i in slow] + [rest[i:i + size] for i in range(0, len(rest), size)]


def run_tasks(tasks, indexes, output, progress, workers, start_args, slow=()):
    """Runs the tasks at indexes, in worker processes when there is more than
    one worker. Returns {task index: (files, missing entry or None)}."""
    results = {}

    def finished(index, files, problem):
        results[index] = (files, problem)
        done = len(results)
        progress.update(done=done, total=len(indexes), current=tasks[index][0])
        if sys.stdout and (done % 100 == 0 or done == len(indexes)):
            print(f"{done}/{len(indexes)} {tasks[index][0]}", flush=True)

    if workers <= 1:
        for index in indexes:
            finished(index, *run_task(tasks, output, index))
        return results

    # Small batches, so slow assets such as hero animations spread out evenly.
    batches = make_batches(indexes, slow)
    with ProcessPoolExecutor(workers, initializer=_start_worker, initargs=start_args) as pool:
        pending = {pool.submit(_run_batch, batch) for batch in batches}
        while pending:
            complete, pending = wait(pending, return_when=FIRST_COMPLETED)
            for future in complete:
                try:
                    batch = future.result()
                except BrokenProcessPool:
                    raise ImportFailed("a converting process stopped unexpectedly") from None
                for index, files, problem in batch:
                    finished(index, files, problem)
    return results


def run_import(args, asset_map, progress):
    """The import command: runs the jobs that changed since the last import (or those --only
    names), keeps the rest, and writes the report last."""
    folder = find_game(args.game, asset_map)
    target = Path(args.out).resolve() if args.out else DEFAULT_OUT
    problem = output_problem(target, folder)
    if problem:
        raise ImportFailed(problem)
    # Before anything is touched, so a pattern that matches nothing changes nothing.
    jobs = [(number, job) for number, job in enumerate(asset_map["jobs"])
            if not args.only or job_matches(job, args.only)]
    if not jobs:
        raise ImportFailed(f"no job matches --only '{args.only}'")
    game = Game(folder, asset_map)
    # Also before anything is touched: the art of an earlier import stays.
    if is_translated(game, asset_map):
        raise ImportFailed("this HoMM3 is in another language. The game needs an English install.")
    output = Output(target)
    target.mkdir(parents=True, exist_ok=True)
    # The last report stays until this import has finished, so the game can go
    # on using the art it lists meanwhile. With --previous, the last import's
    # files are kept elsewhere (the game's art pack), not in the output folder:
    # its jobs count as there, and the game takes their files from its pack.
    previous = read_report_file(Path(args.previous)) if args.previous else read_report(target)
    elsewhere = previous_files(previous) if args.previous else set()
    # Keeps the Godot editor from importing thousands of files.
    (target / ".gdignore").touch()

    tasks, missing, slow, owners = build_tasks(game, output, jobs)
    stamp = code_stamp() + "\n" + install_stamp(folder, asset_map)
    prints = {number: fingerprint(job, stamp) for number, job in jobs}
    # --only and --full redo their jobs whatever the last import made.
    started = target / STARTED
    cut_short = started.stat().st_mtime_ns if started.is_file() else None
    reuse = set() if args.only or args.full else reusable_jobs(previous, prints, target, elsewhere, cut_short)
    if cut_short is None:
        started.touch()
    indexes = [i for i in range(len(tasks)) if owners[i] not in reuse]
    workers = args.workers or worker_count(len(indexes))
    results = run_tasks(tasks, indexes, output, progress, workers,
                        (folder, target, [number for number, _ in jobs]), slow)

    # In map order, whichever worker finished first; kept jobs as they were.
    files = []
    done = {}
    owned = {}
    for index, number in enumerate(owners):
        owned.setdefault(number, []).append(index)
    for number, _job in jobs:
        if number not in owned:
            continue  # failed outright
        if number in reuse:
            entry = previous["jobs"][prints[number]]
            made, problems = list(entry.get("files", [])), list(entry.get("missing", []))
        else:
            made, problems = [], []
            for index in owned[number]:
                written, problem = results[index]
                made += written
                if problem:
                    problems.append(problem)
        files += made
        missing += problems
        done[prints[number]] = {"files": made, "missing": problems}

    report = {
        "map_version": asset_map["version"],
        "game_dir": str(folder),
        "imported": len(tasks) - sum(1 for m in missing if not m["reason"].startswith("job ")),
        "redone": len(indexes),
        "missing": missing,
        "notes": game.notes,
        "files": files,
        "jobs": done,
    }
    if args.only:
        tried = {tasks[index][0] for index in indexes} | {job["id"] for _number, job in jobs if "id" in job}
        report = merge_reports(previous, report, tried)
    else:
        output.remove_stale(previous.get("files", []), files)
    # Written last, so a report means the import ran to the end.
    output.files = []
    output.write_json(REPORT, report)
    # Unless --only left what an earlier one cut short may have written.
    if cut_short is None or not args.only:
        started.unlink(missing_ok=True)
    progress.update(finished=True, imported=report["imported"], missing=len(missing))
    print(f"Imported {report['imported']} assets to {target} ({len(indexes)} redone); "
          f"{len(missing)} missing.")
    for note in report["notes"]:
        print(note)


def all_entries(game, pattern):
    """Every archive entry whose name matches the pattern, as (kind, archive, name)."""
    for kind, archives in game.archives.items():
        for archive in archives:
            for name in sorted(archive.entries):
                if fnmatch.fnmatch(name, pattern.lower()):
                    yield kind, archive, name


def run_list(args, asset_map):
    """The list command: prints the archive entries that match."""
    game = Game(find_game(args.game, asset_map), asset_map)
    count = 0
    for _kind, archive, name in all_entries(game, args.pattern):
        print(f"{archive.path.name:16} {name}")
        count += 1
    print(f"{count} files")


def run_extract(args, asset_map):
    """Unpacks raw files for browsing; DEF, PCX and WAV also become PNG and PCM."""
    folder = find_game(args.game, asset_map)
    target = Path(args.out).resolve()
    if target == folder or folder in target.parents:
        raise ImportFailed("the output folder must not be inside the game folder")
    # Game files must never end up where they could be committed.
    if REPO in target.parents and DEFAULT_OUT not in [target, *target.parents]:
        raise ImportFailed("extract inside the project only under assets/imported/")
    game = Game(folder, asset_map)
    output = Output(target)
    target.mkdir(parents=True, exist_ok=True)
    found = 0
    for pattern in args.names:
        for _kind, archive, name in all_entries(game, pattern):
            found += 1
            try:
                data = archive.read(name)
                stem, _, extension = name.rpartition(".")
                if extension == "def":
                    sprite = Def(data, name)
                    colors = sprite_colors(sprite.palette)
                    for group, offsets in sprite.groups.items():
                        for index in range(len(offsets)):
                            output.write(f"{stem}/{group:02}_{index:03}.png",
                                         sprite.frame(group, index, colors).to_png())
                elif extension == "pcx":
                    output.write(stem + ".png", decode_pcx(data, name).to_png())
                elif extension == "wav":
                    output.write(name, to_pcm_wav(data))
                else:
                    output.write(name, data)
            except ASSET_ERRORS as error:
                print(f"{name}: {error}", file=sys.stderr)
    print(f"{found} files matched; written to {target}")


def _numbers(text, count, name):
    """"a,b,..." as count integers."""
    try:
        values = [int(v) for v in text.split(",")]
    except ValueError:
        values = []
    if len(values) != count:
        raise ImportFailed(f"{name} takes {count} whole numbers separated by commas, such as "
                           + ",".join(str(10 * (i + 1)) for i in range(count)))
    return values


def run_preview(args, asset_map):
    """A town's siege castle composed from the install as siege.json lays it,
    written as a PNG under assets/imported/siege_preview/ (gitignored)."""
    siege = json.loads((REPO / "data" / "siege.json").read_text(encoding="utf-8"))
    rules = town_rules(siege, args.town)
    game = Game(find_game(args.game, asset_map), asset_map)
    sections = args.sections.split(",") if args.sections else None
    box = _numbers(args.box, 4, "--box") if args.box else None
    image = compose(rules, Pictures(game, asset_map), state=args.state, sections=sections,
                    gate_open=args.gate_open, shooters=args.shooters, courtyard=args.courtyard, box=box)
    image = enlarged(image, args.zoom)
    if args.out:
        target = Path(args.out).resolve()
    else:
        name = rules["town"] + ("" if args.state == "intact" else "_" + args.state) + (f"_x{args.zoom}" if args.zoom > 1 else "")
        target = DEFAULT_OUT / "siege_preview" / f"{name}.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(image.to_png())
    print(f"{rules['town']} castle, {image.width}x{image.height}: {target}")


def run_faults(args, asset_map):
    """Lists what looks wrong in a town's castle, with a picture of the places."""
    siege = json.loads((REPO / "data" / "siege.json").read_text(encoding="utf-8"))
    rules = town_rules(siege, args.town)
    pictures = Pictures(Game(find_game(args.game, asset_map), asset_map), asset_map)
    found = [fault for fault in find_faults(rules, pictures, state=args.state)
             if args.all or fault.box[1] + fault.box[3] > args.below]
    for kind, box, _, note in found:
        print(f"{kind:12} --box {','.join(str(v) for v in box)}: {note}")
    frame = rules["frame"]
    box = [frame[0] - 160, frame[1] - 40, frame[2] + 320, frame[3] + 180]
    image = marked(compose(rules, pictures, state=args.state, box=box), found, box[0], box[1])
    target = DEFAULT_OUT / "siege_preview" / f"{rules['town']}_faults.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(image.to_png())
    print(f"{rules['town']}: {len(found)} places to look at (gap pink, cut yellow, copy blue, mirror green): {target}")


def run_repeat(args, asset_map):
    """Where a picture's pattern repeats: the shift to paste its last rows at."""
    game = Game(find_game(args.game, asset_map), asset_map)
    picture = decode_pcx(game.read("bitmaps", args.pcx), args.pcx, sprite=True)
    box = _numbers(args.box, 4, "--box") if args.box else None
    found = find_repeats(picture, box, _numbers(args.dx, 2, "--dx"), _numbers(args.dy, 2, "--dy"), args.best)
    print(f"{args.pcx}: {picture.width}x{picture.height}")
    if not found:
        print("no shift overlaps enough to compare; widen --dx or --dy")
        return
    print("difference  dx  dy  pixels")
    for difference, dx, dy, count in found:
        print(f"{difference:10.1f} {dx:3} {dy:3} {count:7}")
    # The score can't tell a wall's repeat from half of it (merlons repeat
    # twice as often as stones), so the top shifts are drawn to judge by eye.
    shown = found[:args.show]
    sheet = enlarged(side_by_side([run_on(picture, dx, dy) for _, dx, dy, _ in shown]), args.zoom)
    target = DEFAULT_OUT / "siege_preview" / f"repeat_{Path(args.pcx).stem}.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(sheet.to_png())
    print(f"the first {len(shown)} run on three times, left to right: {target}")
    _, dx, dy, _ = found[0]
    print(f"to run it on (dx {dx}, dy {dy}): paste box [0, {picture.height - dy}, {picture.width}, {dy}] "
          f"at [{dx}, {picture.height}], then at [{2 * dx}, {picture.height + dy}] and so on (canvas grown with size)")


def main():
    """Reads the command line and runs the command; returns the exit code."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)
    importer = commands.add_parser("import", help="convert everything in asset_map.json")
    importer.add_argument("--out", help="output folder (default: assets/imported)")
    importer.add_argument("--only", help="run only jobs whose label or item ids match, e.g. 'creature/', 'sounds' or 'ui/siege/tower/'")
    importer.add_argument("--full", action="store_true",
                          help="redo every job, not only those that changed since the last import")
    importer.add_argument("--progress", help="file to write progress to")
    importer.add_argument("--previous",
                          help="the last import's report, whose files are kept outside --out (the game's art pack): "
                               "unchanged jobs are kept without their files being in the output folder")
    importer.add_argument("--workers", type=int, default=0,
                          help="processes to convert with (default: one per CPU core, up to 16)")
    commands.add_parser("detect", help="print the install folder, if one is found")
    lister = commands.add_parser("list", help="list files in the game archives")
    lister.add_argument("pattern", nargs="?", default="*")
    extract = commands.add_parser("extract", help="unpack files for browsing")
    extract.add_argument("names", nargs="+", help="file names or patterns, e.g. 'cpkman.def'")
    extract.add_argument("--out", required=True)
    preview = commands.add_parser("preview", help="compose a town's siege castle from the install, without the game")
    preview.add_argument("town", nargs="?", default="", help="a town in data/siege.json (default: its own town)")
    preview.add_argument("--state", default="intact", choices=["intact", "damaged", "destroyed"],
                         help="how the breakable sections look")
    preview.add_argument("--sections", help="only these sections take --state, e.g. 'bottom,gate'")
    preview.add_argument("--gate-open", action="store_true", help="draw the lowered bridges")
    preview.add_argument("--shooters", action="store_true", help="stand the town's shooter in each tower")
    preview.add_argument("--courtyard", action="store_true", help="lay the battle background under it all")
    preview.add_argument("--box", help="battlefield area x,y,w,h to draw (default: the whole castle)")
    preview.add_argument("--zoom", type=int, default=1, help="draw each pixel this many times wider and taller")
    preview.add_argument("--out", help="PNG file (default: assets/imported/siege_preview/<town>.png)")
    faults = commands.add_parser("faults", help="list gaps, straight cuts, copies and mirrored parts in a town's siege castle")
    faults.add_argument("town", nargs="?", default="", help="a town in data/siege.json (default: its own town)")
    faults.add_argument("--state", default="intact", choices=["intact", "damaged", "destroyed"],
                        help="how the breakable sections look")
    faults.add_argument("--below", type=int, default=505,
                        help="only faults reaching below this battlefield row, where the kitbashing begins (default 505)")
    faults.add_argument("--all", action="store_true", help="those in HoMM3's own part of the castle too")
    repeat = commands.add_parser("repeat", help="find where a picture repeats itself, such as a slanted wall")
    repeat.add_argument("pcx", help="a sprite PCX, e.g. 'sgtwwa11.pcx'")
    repeat.add_argument("--box", help="area x,y,w,h of the picture to compare (default: all of it)")
    repeat.add_argument("--dx", default="0,45", help="sideways shifts to try, from,to (default 0,45)")
    repeat.add_argument("--dy", default="10,70", help="downward shifts to try, from,to (default 10,70)")
    repeat.add_argument("--best", type=int, default=6, help="how many shifts to list")
    repeat.add_argument("--show", type=int, default=4, help="how many of them to draw run on")
    repeat.add_argument("--zoom", type=int, default=2, help="draw each pixel this many times wider and taller")
    for command in (importer, lister, extract, preview, faults, repeat):
        command.add_argument("--game", help="HoMM3 Complete folder")
    args = parser.parse_args()

    progress = Progress(getattr(args, "progress", None))
    try:
        asset_map = load_map()
        if args.command == "import":
            run_import(args, asset_map, progress)
        elif args.command == "detect":
            folder = detect(asset_map)
            if folder is None:
                return 1
            print(folder)
        elif args.command == "list":
            run_list(args, asset_map)
        elif args.command == "preview":
            run_preview(args, asset_map)
        elif args.command == "faults":
            run_faults(args, asset_map)
        elif args.command == "repeat":
            run_repeat(args, asset_map)
        else:
            run_extract(args, asset_map)
    except (ImportFailed, ArchiveError, OSError, PreviewError, ImageError) as error:
        progress.update(error=str(error))
        print(f"error: {error}", file=sys.stderr)
        return 1
    except Exception as error:  # noqa: BLE001 - the game must hear of every failure, not only the expected ones
        details = traceback.format_exc()
        print(details, file=sys.stderr)
        log = progress.log(details)
        progress.update(error=f"{type(error).__name__}: {error}" + (f" (details in {log})" if log else ""))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
