"""A local page for the windows' own words, a tab of tools/main_editor.py
(python tools/main_editor.py ui_texts).

It lists every sentence the game's code writes for a player to read (ui/ and
scripts/, and the scenes' texts; not errors, debug tools or checks), window by
window, with where each is. Give one new words and the game shows those
instead: data/ui_texts.json keeps {the code's words: the new words}, and
scripts/ui_text.gd puts them in place (labels, buttons and tooltips by
themselves; every sentence in the code is also looked up with UIText.t where it
is used, so words put together or into a pattern change too).
"""
import re
from collections import defaultdict

from page_server import COMMON, REPO, Tool, check, file_stamp, read, write

DATA = REPO / "data" / "ui_texts.json"
SCHEMA = REPO / "data" / "schemas" / "ui_texts.schema.json"
SKIP_FILES = {"ui/ui_test.gd", "scripts/data_references.gd", "scripts/data_validator.gd", "scripts/run_export.gd",
              "scripts/autoload/debug_console.gd", "scripts/autoload/debug_overlay.gd", "scripts/autoload/spatial_grid.gd",
              "scripts/autoload/asset_db.gd", "scripts/importer_runner.gd", "scripts/terrain_ground.gd", "scripts/ui_text.gd"}
SKIP_LINE = re.compile(r"push_error|push_warning|\bprint\(|printerr|assert|_fail\(|_check\(|register_command|OS\.|ProjectSettings|load\(|preload\(")
LIT = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
HOLE = r"%(?:[-+0]?\d*(?:\.\d+)?)[sdf%]"
PLACEHOLDER = re.compile(r"%(?:[-+0]?\d*(?:\.\d+)?)[sdf%]|\{[^}]*\}")
# The windows' names, for files whose own name doesn't say it.
NAMES = {"info_cards": "Right-click cards", "hud": "Run screen (HUD)", "towns": "Town screen", "options": "Options"}


def sentence(text: str) -> bool:
    """Words with spaces between, not an id like town/%s/icon or a file path."""
    return " " in text.strip() and len(re.findall(r"[A-Za-z]{2,}", text)) >= 2 and not text.startswith(("res://", "user://"))


def unescape(text: str) -> str:
    """A GDScript string's escapes turned into the characters, other text kept."""
    return text.encode("utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8") if "\\" in text else text


def _window(rel: str) -> str:
    """A script's window name, for grouping its sentences."""
    stem = rel.rsplit("/", 1)[-1].rsplit(".", 1)[0]
    return NAMES.get(stem, stem.replace("_", " ").capitalize())


def scan() -> dict:
    """{text: {"where": [file:line], "windows": [...], "pattern": bool}}."""
    found: dict = defaultdict(lambda: {"where": [], "windows": [], "pattern": False})
    paths = sorted(list((REPO / "ui").rglob("*.gd")) + list((REPO / "scripts").rglob("*.gd"))
                   + list((REPO / "ui").rglob("*.tscn")) + list((REPO / "scenes").rglob("*.tscn")))
    for path in paths:
        rel = path.relative_to(REPO).as_posix()
        if rel in SKIP_FILES or "/debug/" in rel:
            continue
        scene = path.suffix == ".tscn"
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.lstrip()
            if scene and not re.match(r"(text|tooltip_text|placeholder_text|title) = ", code):
                continue
            if not scene and (code.startswith("#") or SKIP_LINE.search(line)):
                continue
            for raw in LIT.findall(line):
                text = unescape(raw)
                if not sentence(text):
                    continue
                entry = found[text]
                entry["where"].append(f"{rel}:{number}")
                window = _window(rel)
                if window not in entry["windows"]:
                    entry["windows"].append(window)
                if "UIText.t(" in line or "GameText.line(" in line or PLACEHOLDER.search(text):
                    entry["pattern"] = True
    return dict(found)


def state() -> dict:
    """The page's data: every sentence the code writes, its rewording, and rewordings whose
    sentence is gone."""
    rewritten = read(DATA).get("texts", {})
    found = scan()
    texts = [{"text": text, "new": rewritten.get(text, ""), **info} for text, info in sorted(found.items(), key=lambda kv: kv[1]["where"][0])]
    # Rewritten words whose text the code no longer has.
    gone = [{"text": text, "new": new} for text, new in rewritten.items() if text not in found]
    windows = sorted({w for t in texts for w in t["windows"]})
    return {"texts": texts, "gone": gone, "windows": windows, "stamp": file_stamp(DATA)}


def placeholders(text: str) -> list:
    """What new words must keep, in this order, as the game fills them in turn: each %s, %d and the like."""
    return re.findall(HOLE, text)


def words_problem(text: str, words: str) -> str:
    """Why words can't stand for text, or "": they keep text's %s, %d and the
    like in their order, write any other percent sign of such a text as %%, and each { has its } (the words between are gold)."""
    if placeholders(words) != placeholders(text):
        want = ", ".join(placeholders(text))
        return f'"{text[:60]}": keep {want or "no %s or %d"} as the old words have them, in this order.'
    if placeholders(text) and "%" in re.sub(HOLE, "", words):
        return f'"{text[:60]}": write a percent sign as %% in these words.'
    depth = 0
    for char in words:
        depth += {"{": 1, "}": -1}.get(char, 0)
        if depth not in (0, 1):
            break
    if depth != 0:
        return f'"{text[:60]}": each {{ needs its }} after it, one pair round the words to write in gold.'
    return ""


def rewordings(body: dict) -> tuple:
    """(errors, the file with the body's texts in place of its own): the rewordings
    that differ from the code's words and keep their %s and %d. Writes nothing."""
    if body.get("stamp") != file_stamp(DATA):
        return ["data/ui_texts.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."], {}
    new = body.get("texts", {})
    errors = []
    clean = {}
    for text, words in new.items():
        if not isinstance(words, str) or not words.strip() or words == text:
            continue
        problem = words_problem(text, words)
        if problem:
            errors.append(problem)
            continue
        clean[text] = words
    if errors:
        return errors, {}
    data = read(DATA)
    data["texts"] = dict(sorted(clean.items()))
    return check(read(SCHEMA), data), data


def save(body: dict) -> list:
    """Saves the Window texts tab's rewordings. Those the tab can't send stay: words
    the code no longer has, and the Forge's single words (the Ultimate tab)."""
    found = scan()
    unseen = {text: words for text, words in read(DATA).get("texts", {}).items() if text not in found}
    errors, data = rewordings({**body, "texts": {**unseen, **body.get("texts", {})}})
    if not errors:
        write(DATA, data)
    return errors


TOOL = Tool("ui_texts", "Window texts", lambda: (COMMON / "ui_texts_page.html").read_text(encoding="utf-8"), state, save)
