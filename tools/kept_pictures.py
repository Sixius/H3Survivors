"""The game's pictures for the editors' tabs, kept on disk in .previews/
(git-ignored) so each is drawn once: shown again at once, also after the editor
restarts, until something it is drawn from changes (source()).

Each tab has its own Shelf, so one's many small pictures don't push out
another's films.
"""
import hashlib
import os
import shutil
import tempfile
import threading
from pathlib import Path

from page_server import REPO, read, stamp

FOLDER = REPO / ".previews"
DATA = REPO / "data"
# The game's code, and the list of the art it imports.
CODE = ["scripts", "ui", "scenes"]
ART = "tools/importer/asset_map.json"
CODE_TYPES = {".gd", ".tscn", ".tres", ".gdshader"}


def data_files(*but: str) -> dict:
    """{name: content without its _meta} of every data file, those named left out."""
    return {path.name: plain(path) for path in sorted(DATA.glob("*.json")) if path.name not in but}


def plain(path: Path):
    """A data file's content without its _meta, which the game never shows."""
    content = read(path)
    if isinstance(content, dict):
        content.pop("_meta", None)
    return content


def bare(text: str) -> str:
    """Code without its comment lines and empty lines, which change no picture."""
    if '"""' in text:
        return text  # A line of a long text may start as a comment does.
    return "\n".join(line.rstrip() for line in text.splitlines() if line.strip() and not line.lstrip().startswith("#"))


# Path -> (size and date, the stamp of its code): a file is read again only once it was written.
_stamps = {}


def _code_stamp(path: Path) -> str:
    about = path.stat()
    age = (about.st_size, about.st_mtime_ns)
    kept = _stamps.get(path)
    if not kept or kept[0] != age:
        text = path.read_text(encoding="utf-8")
        kept = _stamps[path] = (age, stamp(bare(text) if path.suffix == ".gd" else text))
    return kept[1]


def imported() -> list:
    """The jobs of the last import, by their fingerprints: the art the game draws with."""
    try:
        return sorted(read(REPO / "assets" / "imported" / "import_report.json").get("jobs", {}))
    except (OSError, ValueError):
        return []


def source(script: str, data, shows=lambda path: True, art=None) -> str:
    """A fingerprint of what a picture is drawn from: data, the game's code and
    the script that draws it (its path in the checkout), by what the files say
    and not by their dates. shows(path) tells whether a file of the game's code
    can change the picture; art is the part of the list of the art that can, all
    of it, as last imported, by default."""
    code = []
    for folder in CODE:
        for part in sorted((REPO / folder).rglob("*")):
            name = part.relative_to(REPO).as_posix()
            if part.suffix in CODE_TYPES and shows(name):
                code.append([name, _code_stamp(part)])
    code.append([script, _code_stamp(REPO / script)])
    return stamp([data, code, [_code_stamp(REPO / ART), imported()] if art is None else art])


class Shelf:
    """One tab's pictures: a folder of files for each thing drawn, the last `most` used."""

    def __init__(self, name: str, most: int):
        self.name, self.most = name, most
        self._lock = threading.Lock()

    def get(self, address: list, draw, again: bool = False):
        """The folder that holds the files of address (words that tell this
        picture and its source from every other); None when they can't be drawn.
        draw() gives {file name: bytes}, {} when it can't, and is called only
        when they aren't kept, or again is asked."""
        folder = FOLDER / self.name / hashlib.sha1("|".join(address).encode("utf-8")).hexdigest()
        if again or not folder.is_dir():
            # One at a time; what is kept already doesn't wait.
            with self._lock:
                if again or not folder.is_dir():
                    files = draw()
                    if files:
                        self._keep(folder, files)
        if not folder.is_dir():
            return None
        os.utime(folder)
        return folder

    def _keep(self, folder: Path, files: dict) -> None:
        """Writes the files whole or not at all, and lets the longest unused go."""
        shelf = folder.parent
        shelf.mkdir(parents=True, exist_ok=True)
        made = Path(tempfile.mkdtemp(prefix="new-", dir=shelf))
        for name, content in files.items():
            (made / name).write_bytes(content)
        shutil.rmtree(folder, ignore_errors=True)
        try:
            made.rename(folder)
        except OSError:
            # Another editor kept the same one first.
            shutil.rmtree(made, ignore_errors=True)
        for old in sorted(shelf.iterdir(), key=lambda each: each.stat().st_mtime, reverse=True)[self.most:]:
            shutil.rmtree(old, ignore_errors=True)
