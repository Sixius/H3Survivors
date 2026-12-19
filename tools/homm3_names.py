"""Which of HoMM3's own files HoMM3 itself names: in its programs (Heroes3.exe
and the two editors), its text tables and campaigns (.txt and .h3c in its
archives) and its maps. A file nothing names is likely cut content, left in the
archives but never shown or played. Used by the Assets tab (tools/assets_page.py).

A guess from text: a name the programs build in a way not written out (beyond
the patterns such as "%sattk.82M" found in them) looks unnamed. A ".82M" in the
programs is a sound (".wav" in the archives); a DEF's mask (.msk) goes with its DEF;
a Town building's area picture (TZ...) goes with its outline (TO...) or its
picture (TB...), whose name HoMM3 changes to get it; a siege wall's destroyed
picture (SG..WA.3) goes with its whole one (SG..WA.1).

effect_of() tells which spell or ability a battle effect is in HoMM3, from
Heroes3.exe's table of effects, each name written just before its file there
("Bless", "C01spW0.def").
"""
import gzip
import re
import zlib
from pathlib import Path

# HoMM3's own programs, in the install's top folder (mods' programs are not HoMM3's).
PROGRAMS = ["Heroes3.exe", "h3maped.exe", "h3ccmped.exe"]
# Horn of the Abyss's, to tell its own files (and HoMM3's it brought back) apart.
HOTA_PROGRAMS = ["h3hota.exe", "HotA.dll", "HotA.dat"]
# Names HoMM3 makes from another by changing the start: Town building outline and area.
DERIVED = {"to": ["tb"], "tz": ["to", "tb"]}
DESTROYED_WALL = re.compile(r"^(sg..wa\d)3\.pcx$")
EXTENSIONS = "def|pcx|wav|82m|smk|bik|msk|fnt|txt|bmp|pal|h3c|mp3|xmi"
FORMAT = re.compile(rf"^[a-z0-9_%]*%[a-z0-9_%]*\.(?:{EXTENSIONS})$")
TOKEN = re.compile(rb"[a-z0-9_]{3,}")
# Heroes3.exe's battle effects: a name in CamelCase, then a spell or ability effect's file.
EFFECT_NAME = re.compile(r"[A-Z][A-Za-z]+(?:_[A-Za-z0-9]+)?")
EFFECT_FILE = re.compile(r"(?:[cC]\d{2}[sS][pP]\w*|[sS][pP]\d\d_\w*|[cC]0\w+|poof)\.(?:def|DEF)")
SPACED = re.compile(rb"[a-z0-9_]+(?: [a-z0-9_]+)+")  # music names such as "win battle"
PRINTABLE = re.compile(rb"[\x21-\x7e]{4,}")
# Map versions of HoMM3 itself: Restoration of Erathia, Armageddon's Blade, Shadow of Death.
MAP_VERSIONS = {0x0E, 0x15, 0x1C}


def _readable(name: str) -> str:
    """ "ChainLightning_Bolt" as "Chain Lightning (bolt)"."""
    main, _, part = name.partition("_")
    words = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", main)
    return words + (f" ({part.replace('_', ' ').lower()})" if part else "")


def _alias(name: str) -> str:
    """The name a file goes by: an .82m sound is its .wav."""
    return name[:-4] + ".wav" if name.endswith(".82m") else name


def _pattern(text: str):
    """A printf name such as "puz%s%02d.pcx" as a regex; %s parts are checked as names."""
    out, count = "", 0
    for part in re.split(r"(%0?\d*[sdcx])", _alias(text)):
        if part == "%s":
            out += f"(?P<s{count}>[a-z0-9_]+)"
            count += 1
        elif part == "%c":
            out += "[a-z0-9]"
        elif re.fullmatch(r"%0?\d*[dx]", part):
            width = re.search(r"\d+", part)
            out += rf"[0-9a-f]{{{int(width.group())}}}" if width and part.startswith("%0") else "[0-9a-f]+"
        else:
            out += re.escape(part)
    return re.compile(f"^{out}$")


class Names:
    """Every name HoMM3 writes, and where it was first seen."""

    def __init__(self, folder: Path, archives: list, programs: list = PROGRAMS, maps: bool = True):
        self.where: dict = {}  # name or bare token -> where it was seen first
        self.patterns: list = []  # (regex, program, printf text)
        self.effects: dict = {}  # battle effect file -> its spell or ability in HoMM3
        self._stems: dict = {}  # a battle effect file less its number -> those files
        self._stemmed = 0  # how many effects _stems was made from
        for program in programs:
            path = folder / program
            if path.is_file():
                raw = path.read_bytes()
                if program == PROGRAMS[0]:
                    self._read_effects(raw)
                self._read_program(raw.lower(), program)
        for archive in archives:
            for name in sorted(archive.entries):
                if name.endswith((".txt", ".h3c")):
                    data = archive.read(name)
                    if name.endswith(".h3c"):
                        data = self._unpack_campaign(data)
                    self._tokens(data.lower(), name.upper())
        folder_of_maps = folder / "Maps"
        for path in sorted(folder_of_maps.glob("*.h3m")) if maps and folder_of_maps.is_dir() else []:
            try:
                data = gzip.decompress(path.read_bytes())
            except (OSError, EOFError, zlib.error):
                continue
            if data[:1] and data[0] in MAP_VERSIONS:
                self._tokens(data.lower(), "map " + path.name)

    def _read_program(self, data: bytes, program: str) -> None:
        """Every file name a program holds, and its printf patterns ("cprsmall%d.def")."""
        for run in PRINTABLE.findall(data):
            text = run.decode("latin-1")
            for word in re.findall(rf"[a-z0-9_%]+\.(?:{EXTENSIONS})", text):
                if "%" in word and FORMAT.match(word):
                    self.patterns.append((_pattern(word), program, word))
        self._tokens(data, program)

    def _read_effects(self, data: bytes) -> None:
        """The battle effects' table: a name such as "ChainLightning_Bolt", then its file."""
        runs = [run.decode("latin-1") for run in re.findall(rb"[ -~]{3,}", data)]
        for before, run in zip(runs, runs[1:]):
            if EFFECT_FILE.fullmatch(run) and EFFECT_NAME.fullmatch(before):
                self.effects.setdefault(run.lower(), _readable(before))

    def effect_of(self, name: str) -> str:
        """The HoMM3 spell or ability whose battle effect this file is, "a variant of X's"
        for a file named like one but for its number, or ""."""
        name = name.lower()
        if name in self.effects:
            return self.effects[name]
        if self._stemmed != len(self.effects):
            self._stems = {}
            for known in self.effects:
                self._stems.setdefault(re.sub(r"\d*\.def$", "", known), []).append(known)
            self._stemmed = len(self.effects)
        alike = self._stems.get(re.sub(r"\d*\.def$", "", name))
        if not alike:
            return ""
        # The lowest number is the effect itself; higher ones are its later stages.
        known = min(alike, key=lambda k: int(re.search(r"(\d*)\.def$", k).group(1) or 0))
        return f"a variant of {self.effects[known]}'s ({known})"

    def _tokens(self, data: bytes, label: str) -> None:
        """Notes every name-like word (and spaced name) in the data, with where it was first
        seen."""
        for token in TOKEN.findall(data):
            self.where.setdefault(token.decode(), label)
        for words in SPACED.findall(data):
            self.where.setdefault(words.decode(), label)

    @staticmethod
    def _unpack_campaign(data: bytes) -> bytes:
        """A campaign is gzip pieces one after another: the header and its maps."""
        out, rest = b"", data
        while rest[:2] == b"\x1f\x8b":
            piece = zlib.decompressobj(31)
            try:
                out += piece.decompress(rest)
            except zlib.error:
                break
            rest = piece.unused_data
        return out or data

    def named(self, name: str) -> str:
        """Where HoMM3 names this archive file, or "" when nothing does."""
        name = _alias(name.lower())
        base, _, ext = name.rpartition(".")
        if ext == "msk":
            return self.named(base + ".def")
        if base[:2] in DERIVED and ext == "pcx":
            found = self._named(name)
            return found or next((w for w in (self._named(start + name[2:]) for start in DERIVED[base[:2]]) if w), "")
        wall = DESTROYED_WALL.match(name)
        return self._named(name) or (self._named(wall.group(1) + "1.pcx") if wall else "")

    def _named(self, name: str) -> str:
        """Where HoMM3 names a file (itself, its bare name, or a pattern all of whose parts
        it names), or ""."""
        base = name.rpartition(".")[0]
        for key in (name, base):
            if key in self.where:
                return self.where[key]
        for regex, program, text in self.patterns:
            found = regex.match(name)
            if found and all(part in self.where for part in found.groupdict().values()):
                return f"{program} ({text})"
        return ""
