"""Change notes on spells, skills, Hero specialties,
creatures and creature abilities, written in the editors' tabs and kept in
docs/CHANGE-NOTES.md.

A note belongs to a kind and an id ("spell:fireball", "creature:pikeman"). Every
entry of a kind has a box, whether or not it has anything yet (most creatures
have no specialty), so a note can ask for one. A note whose entry is gone from
the data, or whose kind no tab knows, is kept as it is. Two tabs may write notes
of the same kind (Creatures and Creature abilities both write creature notes):
each Save sends only the notes it changed with the text it started from, and is
refused for a note that another tab changed in the meantime.
"""
import re

from page_server import REPO, stamp

NOTES = REPO / "docs" / "CHANGE-NOTES.md"
# The kinds of entry, as the file's headings name them, in the file's order.
KINDS = {"spell": "Spell", "skill": "Skill", "hero": "Hero specialty", "creature": "Creature specialty",
         "ability": "Creature ability", "enemy_ability": "Enemy ability"}
HEADING = re.compile(r"^## (.+?): (.*) \[([a-z0-9_]+)\]\s*$")
HEAD = """# Change notes

Notes on how spells, skills, Hero specialties, creatures'
specialties and creature abilities (the Hero's and the enemies') should change, written in the editors' tabs
(Spells, Skills, Heroes, Creatures, Creature abilities; `python tools/main_editor.py`).
Each section below is one request, about the
entry its heading names. The tabs rewrite this file on Save; a heading's id (in
brackets) ties a note to its entry.
"""


def _parse(text: str) -> dict:
    """{key: (heading kind, name, note)} in the file's order."""
    kinds = {v: k for k, v in KINDS.items()}
    notes, key, head, lines = {}, None, None, []

    def done() -> None:
        if key is not None and "\n".join(lines).strip():
            notes[key] = (head[0], head[1], "\n".join(lines).strip("\n"))

    for line in text.splitlines():
        found = HEADING.match(line)
        if found:
            done()
            label, name, entry = found.groups()
            key = kinds.get(label, label.lower().replace(" ", "_")) + ":" + entry
            head, lines = (label, name), []
        elif key is not None:
            lines.append(line)
    done()
    return notes


def read_notes() -> dict:
    """{key: note}."""
    if not NOTES.is_file():
        return {}
    return {key: note for key, (_, _, note) in _parse(NOTES.read_text(encoding="utf-8")).items()}


def of_kind(kind: str) -> dict:
    """{id: note} of one kind, for a tab's page."""
    return {key.split(":", 1)[1]: note for key, note in read_notes().items() if key.startswith(kind + ":")}


def problems(changes: dict, names: dict) -> list:
    """What stops a Save of changes ({kind: {id: [as the page loaded it, new]}}):
    a wrong shape, or a note another tab changed since. names is {kind: {id: name}}."""
    if not isinstance(changes, dict) or not all(
            kind in KINDS and isinstance(notes, dict) and all(
                isinstance(v, list) and len(v) == 2 and all(isinstance(x, str) for x in v) for v in notes.values())
            for kind, notes in changes.items()):
        return ["The page sent its notes in a shape this server doesn't know."]
    parsed = _parse(NOTES.read_text(encoding="utf-8")) if NOTES.is_file() else {}
    errors = []
    for kind, notes in changes.items():
        for entry, (was, new) in notes.items():
            now = parsed.get(f"{kind}:{entry}", ("", "", ""))[2]
            if now.strip() not in (was.strip(), new.strip()):
                errors.append(f"The note on {names.get(kind, {}).get(entry, entry)} was changed in another tab since "
                              "this one loaded. Reload to see it (copy your note first).")
            if any(HEADING.match(line) for line in new.splitlines()):
                errors.append(f"The note on {names.get(kind, {}).get(entry, entry)} has a line like a heading of the "
                              "file (## Kind: name [id]), which would split it. Write that line another way.")
    return errors


def write(changes: dict, names: dict) -> None:
    """Writes the changed notes (as problems() takes them, checked first)."""
    if not any(changes.values()):
        return
    parsed = _parse(NOTES.read_text(encoding="utf-8")) if NOTES.is_file() else {}
    for kind, notes in changes.items():
        for entry, (_, new) in notes.items():
            key = f"{kind}:{entry}"
            if new.strip():
                name = names.get(kind, {}).get(entry) or parsed.get(key, ("", entry, ""))[1] or entry
                parsed[key] = (KINDS[kind], name, new.strip("\n"))
            else:
                parsed.pop(key, None)
    NOTES.write_text(_text(parsed), encoding="utf-8", newline="\n")


def _text(parsed: dict) -> str:
    """The file: the kinds in KINDS' order, then any other; within a kind, by name."""
    order = list(KINDS.values())
    keys = sorted(parsed, key=lambda k: (order.index(parsed[k][0]) if parsed[k][0] in order else len(order),
                                         parsed[k][0], parsed[k][1].lower()))
    parts = [HEAD]
    for key in keys:
        label, name, note = parsed[key]
        parts.append(f"## {label}: {name} [{key.split(':', 1)[1]}]\n\n{note}\n")
    return "\n".join(parts)


def with_notes(tool, kinds: dict):
    """The tool, its page also sent the notes of each kind (D.notes, {kind: {id:
    note}}) and its Save also writing the body's notes ({kind: {id: [was, new]}}).
    kinds is {kind: names}, names() giving {id: name}. A notes problem stops the
    Save before anything is written; the notes are written once the data is."""
    plain_state, plain_save = tool.state, tool.save

    def notes_of() -> dict:
        return {kind: of_kind(kind) for kind in kinds}

    def state() -> dict:
        notes = notes_of()
        return {**plain_state(), "notes": notes, "notes_stamp": stamp(notes)}

    def save(body: dict):
        changes = body.pop("notes", None) or {}
        if any(kind not in kinds for kind in changes):
            return ["This tab doesn't write notes of " + ", ".join(k for k in changes if k not in kinds) + "."]
        names = {kind: kinds[kind]() for kind in changes}
        errors = problems(changes, names)
        if errors:
            return errors
        answer = plain_save(body)
        if answer if isinstance(answer, list) else answer.get("errors"):
            return answer
        write(changes, names)
        return answer

    tool.state, tool.save = state, save
    tool.stamps = lambda: {"notes_stamp": stamp(notes_of())}
    return tool
