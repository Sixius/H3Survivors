"""Merges exported run data (RunExport's runs-*.json) into one smaller file, for balancing.

    python -I tools/run_logs.py                      # every exports/runs-*.json, listed
    python -I tools/run_logs.py --out exports/merged.json --min-version 0.5.14 --difficulty impossible
    python -I tools/run_logs.py some/folder file.json --list-only
    python -I tools/run_logs.py --new --mark-seen --out exports/new.json   # only runs not looked at yet

Reads files and folders (a folder's runs-*.json; exports/ when none is named; files
this tool wrote are skipped), from any number of players. The same run in several
exports counts once (player, start time, seed, Hero), the copy from the newest export
kept. Each run is pruned: `history` goes when the run has a log (its log's `days` holds
the same and more), and the Day samples are cut as the game cuts them since log format
11: every Day of the first Week and of the last 28 Days before the end, between them
each Week's last Day and the Day of the lowest Hit Points (`--days-every N` keeps one
in N instead, the last always; 1 keeps all, 0 drops them). Then the filters, then the sort.

--new keeps only the runs not in the seen list (exports/seen.json, or --seen), and
--mark-seen adds the runs kept to it once written or listed, so the next --new skips
them: export files that repeat runs, from older games, cost nothing twice.

Prints one line per run kept and writes, with --out, a file in RunExport's own shape
that tools/run_report.py reads: each run carries its `player` and `export` (the file it
came from), the High Scores carry their `player`, and `progress` is by player.
"""

import argparse
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MERGED_FORMAT = "run_logs"
SORTS = ("started", "version", "difficulty", "hero", "days", "level", "kills", "player")
DIFFICULTIES = ("easy", "normal", "hard", "expert", "impossible")
SEEN_FILE = REPO / "exports" / "seen.json"
DAYS_PER_WEEK = 7
DAYS_ALL_LAST = 28  # the last Days before the end that keep a sample each, as RunLog


def version_key(text):
    """'0.5.14' -> (0, 5, 14), so 0.5.9 sorts before 0.5.14; unknown versions first."""
    parts = []
    for piece in str(text or "").split("."):
        parts.append(int(piece) if piece.isdigit() else -1)
    return tuple(parts) or (-1,)


def run_version(run):
    return (run.get("log") or {}).get("game_version") or run.get("game_version") or ""


def run_started(run):
    return (run.get("log") or {}).get("started") or ""


def run_key(run):
    return (run.get("player"), run_started(run) or None, run.get("seed"), run.get("hero"),
            None if run.get("log") else run.get("days"))


def outcome(run):
    if "left" in run:
        return "left"
    if run.get("retreat"):
        return "retreat"
    return "victory" if run.get("victory") else "defeat"


def find_files(paths):
    if not paths:
        paths = [str(REPO / "exports")]
    files = []
    for name in paths:
        path = Path(name)
        files.extend(sorted(path.glob("runs-*.json")) if path.is_dir() else [path])
    return files


def read_exports(files):
    """Every export's runs, each tagged with its player and file; files this tool wrote are skipped."""
    exports = []
    for path in files:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        if data.get("merged") == MERGED_FORMAT or "runs" not in data:
            print("skipped %s (not a game export)" % path, file=sys.stderr)
            continue
        exports.append((path, data))
    exports.sort(key=lambda item: str(item[1].get("exported", "")), reverse=True)
    return exports


def kept_days(days):
    """The Day samples RunLog keeps since log format 11: every Day of the first Week and
    of the last DAYS_ALL_LAST before the end, each Week's last Day and the lowest Day."""
    if not days:
        return days
    last = days[-1]["day"]
    low_key = "hit_points_low" if "hit_points_low" in days[0] else "hit_points"
    lowest = min(days, key=lambda d: d.get(low_key, 0) / max(d.get("max_hit_points", 1), 1))["day"]
    return [d for d in days if d["day"] <= DAYS_PER_WEEK or d["day"] > last - DAYS_ALL_LAST
            or d["day"] % DAYS_PER_WEEK == 0 or d["day"] == lowest]


def prune(run, days_every):
    log = run.get("log")
    if log:
        run.pop("history", None)
        days = log.get("days")
        if isinstance(days, list):
            if days_every is None:
                log["days"] = kept_days(days)
            elif days_every <= 0:
                log.pop("days")
            elif days_every > 1:
                log["days"] = [day for index, day in enumerate(days)
                               if (index + 1) % days_every == 0 or index == len(days) - 1]
    return run


def wanted(run, args):
    log = run.get("log") or {}
    if args.logged and not log:
        return False
    if args.version and run_version(run) not in args.version:
        return False
    if args.min_version and version_key(run_version(run)) < version_key(args.min_version):
        return False
    if args.min_format and int(log.get("format") or 0) < args.min_format:
        return False
    if args.difficulty and str(run.get("difficulty", "")).lower() not in args.difficulty:
        return False
    if args.hero and run.get("hero") not in args.hero:
        return False
    if args.player and run.get("player") not in args.player:
        return False
    if args.outcome and outcome(run) not in args.outcome:
        return False
    if args.since and run_started(run)[:len(args.since)] < args.since:
        return False
    return True


def sort_key(name):
    def difficulty(run):
        text = str(run.get("difficulty", "")).lower()
        return DIFFICULTIES.index(text) if text in DIFFICULTIES else -1
    return {
        "started": run_started,
        "version": lambda run: (version_key(run_version(run)), run_started(run)),
        "difficulty": lambda run: (difficulty(run), run_started(run)),
        "hero": lambda run: (run.get("hero", ""), run_started(run)),
        "days": lambda run: (run.get("days", 0), run_started(run)),
        "level": lambda run: (run.get("level", 0), run_started(run)),
        "kills": lambda run: (run.get("creatures_defeated", 0), run_started(run)),
        "player": lambda run: (run.get("player") or "", run_started(run)),
    }[name]


def seen_key(run):
    """run_key as JSON can hold it."""
    return json.dumps(run_key(run))


def read_seen(path):
    path = Path(path)
    return set(json.loads(path.read_text(encoding="utf-8"))) if path.exists() else set()


def mark_seen(path, runs):
    path = Path(path)
    keys = read_seen(path) | {seen_key(run) for run in runs}
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(sorted(keys), indent=0), encoding="utf-8")
    print("seen list %s: %d runs" % (path, len(keys)))


def merge(exports, args):
    runs, seen, scores, progress, players = [], set(), [], {}, []
    looked_at = read_seen(args.seen) if args.new else set()
    for path, data in exports:
        player = data.get("player", "unknown")
        if player not in players:
            players.append(player)
            progress[player] = data.get("progress", {})
            for score in data.get("high_scores", []):
                scores.append(dict(score, player=player))
        for run in data["runs"]:
            run = dict(run, player=player, export=path.name)
            key = run_key(run)
            if key in seen:
                continue
            seen.add(key)
            if wanted(run, args) and seen_key(run) not in looked_at:
                runs.append(prune(run, args.days_every))
    runs.sort(key=sort_key(args.sort), reverse=not args.ascending)
    players = [player for player in players if any(run["player"] == player for run in runs)]
    scores = [score for score in scores if score["player"] in players]
    progress = {player: progress[player] for player in players}
    newest = exports[0][1] if exports else {}
    return {
        "merged": MERGED_FORMAT,
        "format": newest.get("format"),
        "game_version": max((run_version(run) for run in runs), key=version_key, default=newest.get("game_version")),
        "exported": newest.get("exported"),
        "player": players[0] if len(players) == 1 else "%d players" % len(players),
        "players": players,
        "from": [path.name for path, _ in exports],
        "note": newest.get("note", ""),
        "high_scores": scores,
        "progress": progress,
        "runs": runs,
    }


def print_list(merged):
    print("%d runs from %d players, %d files" % (len(merged["runs"]), len(merged["players"]), len(merged["from"])))
    print("  %-19s %-8s %-3s %-16s %-10s %-8s %4s %3s %5s  %s" % (
        "started", "version", "fmt", "hero", "difficulty", "outcome", "day", "lvl", "slain", "player"))
    for run in merged["runs"]:
        log = run.get("log") or {}
        print("  %-19s %-8s %-3s %-16s %-10s %-8s %4s %3s %5s  %s" % (
            run_started(run) or "-", run_version(run) or "-", log.get("format", "-"), run.get("hero", "?"),
            run.get("difficulty", "-"), outcome(run), run.get("days", "-"), run.get("level", "-"),
            run.get("creatures_defeated", "-"), run.get("player", "-")))


def parse(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("paths", nargs="*", help="export files or folders (default exports/)")
    parser.add_argument("--out", help="write the merged, pruned file here")
    parser.add_argument("--days-every", type=int, help="keep one Day sample in N (1 all, 0 none); "
                        "default: as the game keeps them since log format 11")
    parser.add_argument("--sort", choices=SORTS, default="version", help="default: version, then start time")
    parser.add_argument("--ascending", action="store_true", help="oldest or smallest first")
    parser.add_argument("--version", nargs="+", help="only these game versions")
    parser.add_argument("--min-version", help="only this game version and later")
    parser.add_argument("--min-format", type=int, help="only runs whose log is this format or later")
    parser.add_argument("--difficulty", nargs="+", type=str.lower, help="only these difficulties")
    parser.add_argument("--hero", nargs="+", help="only these Heroes (ids)")
    parser.add_argument("--player", nargs="+", help="only these players' ids")
    parser.add_argument("--outcome", nargs="+", choices=("victory", "defeat", "retreat", "left"))
    parser.add_argument("--since", help="only runs started on or after this date (YYYY-MM-DD)")
    parser.add_argument("--logged", action="store_true", help="only runs with a log")
    parser.add_argument("--list-only", action="store_true", help="print the list, write nothing")
    parser.add_argument("--new", action="store_true", help="only runs not in the seen list")
    parser.add_argument("--mark-seen", action="store_true", help="add the runs kept to the seen list")
    parser.add_argument("--seen", default=str(SEEN_FILE), help="the seen list (default exports/seen.json)")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse(sys.argv[1:] if argv is None else argv)
    merged = merge(read_exports(find_files(args.paths)), args)
    print_list(merged)
    if args.out and not args.list_only:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        with open(out, "w", encoding="utf-8") as file:
            json.dump(merged, file, separators=(",", ":"))
        print("wrote %s (%d KB)" % (out, out.stat().st_size // 1024))
    if args.mark_seen:
        mark_seen(args.seen, merged["runs"])
    return merged


if __name__ == "__main__":
    main()
