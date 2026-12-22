"""Two editing pages for words, served as tabs by tools/main_editor.py:

- Texts: every text the game shows from data/ (tooltips, cards, windows), file
  by file, with a search. Only the words change: every other byte of the file
  stays as it was.
- Spells and Skills: every spell's and skill's fields, their words first, with
  their cards as the game draws them. Saving writes only what changed
  (page_server.write_changes), so spells.json keeps its hand-made layout.

The Texts tab can't add or remove a field: a text that isn't in a file yet is
added in the tab for that file, or by hand.
"""
import json

from previews import with_previews
from page_server import ART, COMMON, REPO, Tool, changed_values, entries_tool, file_stamp, mana_cost_mult, read, texts

DATA = REPO / "data"
SPELLS = DATA / "spells.json"
SKILLS = DATA / "skills.json"


def _schema(path):
    """A data file's schema."""
    return read(DATA / "schemas" / (path.stem + ".schema.json"))


def _save_files(body: dict) -> list:
    """body: {"files": {name: {"stamp", "changes": [{path, value}]}}}."""
    files = body.get("files", {})
    for name, part in files.items():
        path = DATA / name
        if path.parent != DATA or path.suffix != ".json" or not path.is_file():
            return [f"There is no data file {name}."]
        if part.get("stamp") != file_stamp(path):
            return [f"data/{name} was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    # All are checked before the first is written: a refused one leaves none half saved.
    errors, made = [], {}
    for name, part in files.items():
        if part.get("changes"):
            wrong, made[DATA / name] = changed_values(DATA / name, part["changes"], _schema(DATA / name), numbers=False)
            errors += wrong
    if not errors:
        for path, content in made.items():
            path.write_bytes(content)
    return errors


# ---------------------------------------------------------------- Texts

def _texts_stamps() -> dict:
    """Every data file's stamp, by its name."""
    return {"stamps": {path.name: file_stamp(path) for path in sorted(DATA.glob("*.json"))}}


def texts_state() -> dict:
    """The Texts page's data: every data file's texts, and the files' stamps."""
    stamps = _texts_stamps()
    files = []
    for path in sorted(DATA.glob("*.json")):
        found = texts(read(path))
        if found:
            files.append({"file": path.name, "texts": found})
    return {"files": files, **stamps}


TEXTS = Tool("texts", "Texts", lambda: (COMMON / "texts_page.html").read_text(encoding="utf-8"), texts_state, _save_files,
             stamps=_texts_stamps)


# ---------------------------------------------------------------- Spells and Skills

def _spells_extra() -> dict:
    """What the Spells page shows beside the data: HoMM3's own texts and the mana cost
    multiplier."""
    imported = ART / "text" / "spells.json"
    heroes3 = json.loads(imported.read_text(encoding="utf-8")) if imported.is_file() else {}
    # The game shows mana_cost times balance.json's mana.cost_mult (SpellManager.cost_mult).
    return {"heroes3": heroes3, "cost_mult": mana_cost_mult()}


SPELLS_TOOL = with_previews(entries_tool("spells", "Spells", SPELLS, "spells", "spells_page.html", _spells_extra))
SKILLS_TOOL = with_previews(entries_tool("skills", "Skills", SKILLS, "skills", "skills_page.html"))
