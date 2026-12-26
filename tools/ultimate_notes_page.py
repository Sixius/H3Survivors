"""A local page to browse what Ultimate does and write change notes on it, a tab of
tools/main_editor.py (python tools/main_editor.py ultimate).

It lists the Ultimate Spells and Skills (their Ultimate line and numbers beside
the lower levels), the other Ultimate unlocks, the Market of Wishes' wishes and
every artifact. The Artifacts screen and the Artifact Forge are shown as the
game draws them (tools/ultimate_notes_shot.gd, Godot run off-screen). Beside each
is a box for notes on how it should change; a General box takes the
rest. The notes go to docs/ULTIMATE-CHANGES.md.

Two kinds of words can also be rewritten here: the Market of Wishes' (its name,
window words and each wish's name and description, in data/map_objects.json,
only those strings changed in place) and the Artifact Forge window's (the code's
sentences, rewritten in data/ui_texts.json as the Window texts tab does).
Nothing else of the game's data is written here.
"""
import re
import subprocess
import tempfile
from pathlib import Path

import ui_texts_page
import hidden_game
import kept_pictures
from page_server import COMMON, REPO, Tool, file_stamp, godot, read, write, write_strings

NOTES = REPO / "docs" / "ULTIMATE-CHANGES.md"
SPELLS = REPO / "data" / "spells.json"
SKILLS = REPO / "data" / "skills.json"
ULTIMATE = REPO / "data" / "ultimate.json"
ARTIFACTS = REPO / "data" / "artifacts.json"
MAP_OBJECTS = REPO / "data" / "map_objects.json"
# The game's pictures that tools/ultimate_notes_shot.gd makes, and the entry each belongs to.
# The code whose sentences make the Artifact Forge window, and the one-word
# labels on its buttons (rewritten everywhere the game shows them alone).
FORGE_CODE = ("ui/forge_window.gd", "ui/forge_animation.gd", "scripts/artifact_forge.gd")
FORGE_WORDS = ["Forge", "Combinations"]
SHOTS = {"artifacts": "screen:artifacts", "forge_twin": "unlock:forge", "forge_quarter": "unlock:quarterfacts"}
# The kinds of entry a note belongs to, as the file's headings name them.
KINDS = {"spell": "Spell", "skill": "Skill", "unlock": "Unlock", "wish": "Wish", "artifact": "Artifact", "screen": "Screen"}
HEAD = """# Ultimate changes

Notes on how Ultimate Spells, Skills, unlocks, the Market of
Wishes, artifacts and the Forge should change,
written in the editors' Ultimate tab (`python tools/main_editor.py ultimate`).
Each section below is one request, about the entry its heading names. The tab
rewrites this file on Save; a heading's id (in brackets) ties a note to its entry.
"""
HEADING = re.compile(r"^## (General|(Spell|Skill|Unlock|Wish|Artifact|Screen): .* \[([a-z0-9_]+)\])\s*$")


def _text_stamp() -> str:
    """The notes file's text, to tell whether it changed since the page loaded."""
    return NOTES.read_text(encoding="utf-8") if NOTES.is_file() else ""


def read_notes(text: str) -> dict:
    """{"general": str, "spell:<id>": str, ...} from the file's text."""
    notes, key, lines = {}, None, []

    def done() -> None:
        if key is not None and "\n".join(lines).strip():
            notes[key] = "\n".join(lines).strip("\n")

    for line in text.splitlines():
        found = HEADING.match(line)
        if found:
            done()
            key = "general" if found.group(1) == "General" else found.group(2).lower() + ":" + found.group(3)
            lines = []
        elif key is not None:
            lines.append(line)
    done()
    return notes


def write_notes(notes: dict, names: dict) -> str:
    """The file's text: General first, then each note in the tab's order (names' order)."""
    parts = [HEAD]
    if notes.get("general", "").strip():
        parts.append("## General\n\n" + notes["general"].strip("\n") + "\n")
    for key, name in names.items():
        text = notes.get(key, "").strip("\n")
        if text.strip():
            kind, entry = key.split(":", 1)
            parts.append(f"## {KINDS[kind]}: {name} [{entry}]\n\n{text}\n")
    return "\n".join(parts)


def _entries() -> list:
    """Everything with an Ultimate side, for the page's list: spells, skills, unlocks, the
    Market's wishes and the artifacts."""
    out = []
    for spell in read(SPELLS)["spells"]:
        if spell.get("name_only"):
            continue
        ultimate = (spell.get("levels") or {}).get("ultimate")
        creatures = spell.get("on_creatures") or {}
        out.append({"key": "spell:" + spell["id"], "kind": "spell", "id": spell["id"], "name": spell["name"],
                    "status": spell.get("status", ""), "tag": f"{spell.get('school', '')} {spell.get('spell_level', '')}",
                    "school": spell.get("school", ""), "level": spell.get("spell_level"),
                    "behavior": spell.get("behavior", ""), "description": spell.get("description", ""),
                    "lines": spell.get("level_descriptions", []), "has_ultimate": ultimate is not None,
                    "base": spell.get("base", {}), "levels": spell.get("levels", {}),
                    "creatures_lines": creatures.get("level_descriptions", [])})
    for skill in read(SKILLS)["skills"]:
        levels = skill.get("levels", [])
        out.append({"key": "skill:" + skill["id"], "kind": "skill", "id": skill["id"], "name": skill["name"],
                    "status": skill.get("status", ""), "tag": "skill",
                    "lines": skill.get("level_descriptions", []), "has_ultimate": len(levels) >= 4,
                    "levels": levels})
    for unlock in read(ULTIMATE)["unlocks"]:
        out.append({"key": "unlock:" + unlock["id"], "kind": "unlock", "id": unlock["id"],
                    "name": " ".join(unlock.get("scroll", unlock["id"]).split()).replace("- ", "").title().replace(" Of ", " of "),
                    "status": unlock.get("status", ""), "tag": f"{unlock['grails']} Grails",
                    "grails": unlock["grails"], "scroll": unlock.get("scroll", ""), "has_ultimate": True,
                    "shots": [name for name, key in SHOTS.items() if key == "unlock:" + unlock["id"]]})
        if unlock["id"] == "forge":
            out[-1]["settings"] = read(ULTIMATE).get("forge", {})
        if unlock["id"] == "upgrades":
            out[-1]["settings"] = read(ULTIMATE).get("upgrades", {})
    market = next((o for o in read(MAP_OBJECTS)["objects"] if o.get("effect", {}).get("type") == "wish_shop"), None)
    if market:
        effect = market["effect"]
        for unlock in out:
            if unlock["key"] == "unlock:market":
                unlock["settings"] = {k: v for k, v in effect.items() if k not in ("wishes", "type")}
                unlock["icon"] = market.get("art", "")
        for wish in effect.get("wishes", []):
            wish_id = wish.get("id") or wish["becomes"]
            out.append({"key": "wish:" + wish_id, "kind": "wish", "id": wish_id, "name": wish["name"], "status": "enabled",
                        "tag": "wish", "description": wish.get("description", ""), "icon": wish.get("icon", ""),
                        "becomes": wish["becomes"], "has_ultimate": True})
    artifacts = read(ARTIFACTS)["artifacts"]
    part_of = {}
    for artifact in artifacts:
        for part in artifact.get("parts", []):
            part_of.setdefault(part, []).append(artifact["name"])
    out.append({"key": "screen:artifacts", "kind": "artifact", "id": "artifacts", "name": "Artifacts screen",
                "status": "enabled", "tag": "screen", "has_ultimate": True, "shots": ["artifacts"],
                "description": "A Town's artifact collection, kept between runs, and its three presets; opened from New Game."})
    names = {a["id"]: a["name"] for a in artifacts}
    for artifact in artifacts:
        facts = {k: v for k, v in artifact.items() if k not in ("id", "name", "status", "parts")}
        out.append({"key": "artifact:" + artifact["id"], "kind": "artifact", "id": artifact["id"], "name": artifact["name"],
                    "status": "enabled" if artifact.get("status") == "working" else artifact.get("status", ""),
                    "tag": artifact.get("class", ""), "facts": facts, "has_ultimate": True,
                    "parts": [names.get(p, p) for p in artifact.get("parts", [])], "part_of": part_of.get(artifact["id"], [])})
    return out


SHELF = kept_pictures.Shelf("ultimate", 10)
SCRIPT = "tools/ultimate_notes_shot.gd"


def _draw() -> dict:
    """{file name: bytes} of SHOTS as the game draws them, {} when it can't draw them all."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        try:
            hidden_game.run(exe, ["--script", SCRIPT, "--", folder], timeout=90)
        except (OSError, subprocess.SubprocessError):
            return {}
        pictures = [Path(folder) / (name + ".png") for name in SHOTS]
        return {each.name: each.read_bytes() for each in pictures} if all(p.is_file() for p in pictures) else {}


def file(path: str):
    """shot/<name>.png: the game's picture; shot/again/<name>.png makes them anew."""
    name = path.rsplit("/", 1)[-1][:-4] if path.startswith("shot/") and path.endswith(".png") else ""
    if name not in SHOTS:
        return None
    folder = SHELF.get([kept_pictures.source(SCRIPT, kept_pictures.data_files())], _draw, path.startswith("shot/again/"))
    return ((folder / (name + ".png")).read_bytes(), "image/png") if folder else None


def _market_index() -> int:
    """The Market of Wishes' index in map_objects.json, -1 for none."""
    objects = read(MAP_OBJECTS)["objects"]
    return next((i for i, o in enumerate(objects) if o.get("effect", {}).get("type") == "wish_shop"), -1)


def market_texts() -> list:
    """The Market of Wishes' words: [{path, value, label, entry}], path inside map_objects.json."""
    i = _market_index()
    if i < 0:
        return []
    market = read(MAP_OBJECTS)["objects"][i]
    effect = market["effect"]
    out = [{"path": ["objects", i, "name"], "value": market["name"], "label": "Its name on the map", "entry": "unlock:market"},
           {"path": ["objects", i, "effect", "text"], "value": effect["text"], "label": "Its window's words", "entry": "unlock:market"},
           {"path": ["objects", i, "effect", "empty_text"], "value": effect["empty_text"],
            "label": "The words once every wish is granted", "entry": "unlock:market"}]
    for j, wish in enumerate(effect.get("wishes", [])):
        key = "wish:" + (wish.get("id") or wish["becomes"])
        for field, label in (("name", "Name"), ("description", "Description")):
            if field in wish:
                out.append({"path": ["objects", i, "effect", "wishes", j, field], "value": wish[field], "label": label, "entry": key})
    return out


def forge_texts() -> list:
    """The Forge window's words: [{text, new, where, pattern}], new as data/ui_texts.json has it ("" for none)."""
    rewritten = read(ui_texts_page.DATA).get("texts", {})
    found = ui_texts_page.scan()
    out = [{"text": word, "new": rewritten.get(word, ""), "where": ["the button's label"], "pattern": False} for word in FORGE_WORDS]
    for text, info in found.items():
        if any(w.split(":")[0] in FORGE_CODE for w in info["where"]):
            out.append({"text": text, "new": rewritten.get(text, ""), "where": info["where"], "pattern": info["pattern"]})
    return out


def _stamps() -> dict:
    """The stamps of the three files the page writes."""
    return {"stamp": _text_stamp(), "market_stamp": file_stamp(MAP_OBJECTS), "forge_stamp": file_stamp(ui_texts_page.DATA)}


def state() -> dict:
    """The page's data: the entries, the notes, and the Market's and the Forge's words."""
    return {"entries": _entries(), "notes": read_notes(_text_stamp()), **_stamps(),
            "file": "docs/ULTIMATE-CHANGES.md",
            "market": market_texts(),
            "forge": forge_texts()}


def save(body: dict) -> list:
    """Saves the notes, and the Market's and the Forge's words where they changed; each file
    only if it is as the page loaded it."""
    if body.get("stamp") != _text_stamp():
        return ["docs/ULTIMATE-CHANGES.md was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    notes = body.get("notes")
    if not isinstance(notes, dict) or not all(isinstance(v, str) for v in notes.values()):
        return ["The page sent no notes."]
    entries = _entries()
    names = {e["key"]: e["name"] for e in entries}
    # A note whose entry is gone from the data stays, under its id.
    names |= {k: k.split(":", 1)[1] for k in read_notes(_text_stamp()) if k != "general" and k not in names}
    if any(HEADING.match(line) for note in notes.values() for line in note.splitlines()):
        return ["A note has a line like a heading of the file (## Spell: name [id]), which would split it. Write that line another way."]
    unknown = sorted(k for k, v in notes.items() if k != "general" and k not in names and v.strip())
    if unknown:
        return [f"There is no entry {k}." for k in unknown]

    # The Market of Wishes' words: only strings it has, changed in place.
    market = body.get("market", {})
    allowed = {json_path(item["path"]): item["value"] for item in market_texts()}
    changes = []
    for path_text, value in market.items():
        if path_text not in allowed:
            return [f"The Market of Wishes has no text at {path_text}."]
        if not isinstance(value, str) or not value.strip():
            return [f"A Market of Wishes text can't be empty ({path_text})."]
        problem = ui_texts_page.words_problem(allowed[path_text], value)
        if problem:
            return [problem]
        if value != allowed[path_text]:
            changes.append({"path": [int(p) if p.isdigit() else p for p in path_text.split("/")], "value": value})
    if changes and body.get("market_stamp") != file_stamp(MAP_OBJECTS):
        return ["data/map_objects.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]

    # The Forge window's words: {the code's words: new words, "" for the code's own}.
    forge = body.get("forge", {})
    known = {item["text"] for item in forge_texts()}
    texts = dict(read(ui_texts_page.DATA).get("texts", {}))
    errors = []
    for text, words in forge.items():
        if text not in known or not isinstance(words, str):
            return [f"The Forge window has no text \"{text[:60]}\"."]
        words = words if words.strip() and words != text else ""
        problem = ui_texts_page.words_problem(text, words) if words else ""
        if problem:
            errors.append(problem)
        elif words:
            texts[text] = words
        else:
            texts.pop(text, None)
    if errors:
        return errors
    ui_data = read(ui_texts_page.DATA)
    ui_changed = dict(sorted(texts.items())) != ui_data.get("texts", {})
    if ui_changed and body.get("forge_stamp") != file_stamp(ui_texts_page.DATA):
        return ["data/ui_texts.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]

    if changes:
        errors = write_strings(MAP_OBJECTS, changes, read(REPO / "data" / "schemas" / "map_objects.schema.json"))
        if errors:
            return ["map_objects.json: " + e for e in errors]
    if ui_changed:
        ui_data["texts"] = dict(sorted(texts.items()))
        write(ui_texts_page.DATA, ui_data)
    NOTES.write_text(write_notes(notes, names), encoding="utf-8", newline="\n")
    return []


def json_path(path: list) -> str:
    """A path into a JSON value, as "a/0/b"."""
    return "/".join(str(p) for p in path)


TOOL = Tool("ultimate", "Ultimate notes", lambda: (COMMON / "ultimate_notes_page.html").read_text(encoding="utf-8"),
            state, save, file=file)
