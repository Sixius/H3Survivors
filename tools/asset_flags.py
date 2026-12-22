"""The flags (stars) of the Assets and Sounds tabs: the author's lists of files to
import, remove, look at or never see again, each with a note, kept in user_data/asset_flags.json
(not in git) so that a session can act on them.

{"flags": {"<key>": {"list": "import", "note": "", "id", "kind", "status", "source",
"from", "def_type", "object", "w", "h", "frames", "same_as"}}}. A key is an imported asset's
id, or an install file's archive or folder and its name ("Data/H3sprite.lod/ab01_.def").
Names and facts only, never what is in the files.
"""
import json
import os
import threading

from page_server import REPO

FLAGS_FILE = REPO / "user_data" / "asset_flags.json"
LISTS = ("import", "remove", "look", "never")
NOTE_LENGTH = 2000
LOCK = threading.Lock()


def read_flags():
    """{key: flag}, or None when the file was never made (the page then brings the
    flags the browser kept before there was one)."""
    if not FLAGS_FILE.is_file():
        return None
    flags = json.loads(FLAGS_FILE.read_text(encoding="utf-8"))["flags"]
    if not isinstance(flags, dict) or not all(isinstance(flag, dict) for flag in flags.values()):
        raise ValueError("its flags are not in the right shape")
    return flags


def _write(flags: dict) -> None:
    FLAGS_FILE.parent.mkdir(parents=True, exist_ok=True)
    part = FLAGS_FILE.with_suffix(".part")
    part.write_text(json.dumps({"flags": dict(sorted(flags.items()))}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    os.replace(part, FLAGS_FILE)


def by_key(items: list) -> tuple:
    """The catalog's items for facts_of(): ({key: item}, {an install file's name: the imported ids made from it})."""
    entries, made = {}, {}
    for item in items:
        new = item["status"] == "not imported"
        entries[f"{item['top']}/{item['id']}" if new else item["id"]] = item
        for name in () if new else item.get("from", []):
            made.setdefault(name.removeprefix("music:").lower(), []).append(item["id"])
    return entries, made


def facts_of(key: str, entries: dict, made: dict) -> dict:
    """What the catalog says of a key: what an import needs to know. An install file that
    isn't listed by itself was imported: "same_as" names what was made of it."""
    item = entries.get(key)
    source, _, name = key.rpartition("/")
    if item:
        facts = {name: item.get(name) for name in ("id", "kind", "status", "from", "def_type", "object", "w", "h", "frames")}
        facts["source"] = item["folder"] if item["status"] == "not imported" else None
        facts["same_as"] = [same["id"] for same in item.get("same_as", [])]
    elif "." in name:
        facts = {"id": name, "source": source, "same_as": made.get(name.lower())}
    else:
        facts = {"id": key}
    return {name: value for name, value in facts.items() if value not in (None, "", [])}


def _flag(key: str, flag: dict, index: tuple) -> dict:
    return {"list": flag.get("list", "look"), "note": flag.get("note", ""), **facts_of(key, *index)}


def change(body: dict, items: list) -> list:
    """Writes body["set"], {key: {"list", "note"}, or None to take the flag off}, at
    once. Returns the errors; nothing is written when there are some."""
    changes = body.get("set")
    if not isinstance(changes, dict):
        return ["The page sent no flags."]
    for key, flag in changes.items():
        if flag is not None and (not isinstance(flag, dict) or flag.get("list") not in LISTS
                                 or not isinstance(flag.get("note"), str) or len(flag["note"]) > NOTE_LENGTH):
            return [f"{key}: not a flag (a list of {', '.join(LISTS)}, and a note of at most {NOTE_LENGTH} letters)."]
    index = by_key(items)
    with LOCK:
        try:
            flags = read_flags() or {}
        except (ValueError, KeyError, TypeError) as error:
            return [f"user_data/{FLAGS_FILE.name} can't be read ({error}): mend or delete it."]
        for key, flag in changes.items():
            if flag is None:
                flags.pop(key, None)
            else:
                flags[key] = _flag(key, flag, index)
        _write(flags)
    return []


def refresh(items: list):
    """The flags with their facts as the catalog has them now (written when they changed), or
    None as read_flags()."""
    with LOCK:
        flags = read_flags()
        if flags is None:
            return None
        index = by_key(items)
        now = {key: _flag(key, flag, index) for key, flag in flags.items()}
        if now != flags:
            _write(now)
        return now
