"""What the local editing pages share: one server for all of them, a check of a
data file against its schema, and a writer that keeps a data file's own layout.

Each page is a Tool, served under /<name>/:
    /<name>/          the page          /<name>/data    what it edits (JSON)
    /<name>/art/...   imported art      POST /<name>/save, or a name in Tool.posts (needs the X-Tool header)
    /common/...       the shared form script and style

tools/main_editor.py serves them all with tabs to switch between them. The server
listens on this computer only (127.0.0.1) and reads the art straight from
assets/imported/, so nothing of the game's is copied.
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import traceback
import webbrowser
from dataclasses import dataclass, field
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Callable, Optional

REPO = Path(__file__).resolve().parent.parent
ART = REPO / "assets" / "imported"
COMMON = Path(__file__).resolve().parent / "editor_common"


@dataclass
class Tool:
    name: str
    title: str
    page: Callable[[], str]
    state: Optional[Callable[[], dict]] = None
    # Returns the errors (empty when saved), or an answer {"errors": [...], ...}.
    save: Optional[Callable[[dict], object]] = None
    # Other files of the page: path under /<name>/ -> (bytes or a file's Path, content type), or None.
    file: Optional[Callable[[str], Optional[tuple]]] = None
    # What else the page writes at once: path under /<name>/ -> as save (POST, with the same header).
    posts: dict = field(default_factory=dict)
    # What the page sends in X-Tool when saving; the name when empty.
    header: str = ""
    # Why the page can't be shown now, or "".
    problem: Callable[[], str] = lambda: ""
    # The tab group it is listed under in tools/main_editor.py.
    group: str = ""
    # A line under its name in the side menu: what it edits.
    about: str = ""
    # For a page of several files, whose Save checks only those it writes: the stamps of all
    # of them, as its state has them. A Save based on others is answered with "moved".
    stamps: Optional[Callable[[], dict]] = None


def godot() -> str:
    """The Godot executable, as tools/find-godot.ps1 finds it: GODOT, then the
    clone's h3.godot git setting (an executable, or a folder whose newest
    *_console.exe is taken), then godot on PATH; "" when there is none."""
    try:
        configured = subprocess.run(["git", "-C", str(REPO), "config", "--get", "h3.godot"],
                                    capture_output=True, text=True).stdout.strip()
    except OSError:
        configured = ""
    if configured and Path(configured).is_dir():
        builds = sorted(Path(configured).glob("*_console.exe"), reverse=True)
        configured = str(builds[0]) if builds else ""
    for candidate in (os.environ.get("GODOT"), configured, shutil.which("godot")):
        if candidate and Path(candidate).exists():
            return candidate
    return ""


# ---------------------------------------------------------------- the data files

def read(path: Path) -> dict:
    """A JSON file, parsed."""
    return json.loads(path.read_text(encoding="utf-8"))


def stamp(value) -> str:
    """A short fingerprint of a part of a file, to tell whether it changed on disk."""
    return hashlib.sha1(json.dumps(value, sort_keys=True).encode("utf-8")).hexdigest()[:16]


def _parse(text: str) -> tuple:
    """Where things are in a file's text: ({path of a container: [on one line,
    ...]}, {exact path of a value: (start, end)}, {exact path of an object's
    value: where its key starts}). A container's path in the first has "*" for
    any place in a list; the others have the place itself."""
    seen: dict = {}
    strings: dict = {}
    keys: dict = {}
    pos = 0
    decode = json.JSONDecoder().raw_decode

    def skip() -> None:
        nonlocal pos
        while pos < len(text) and text[pos].isspace():
            pos += 1

    def value(path: tuple, exact: tuple) -> None:
        nonlocal pos
        skip()
        start = pos
        char = text[pos]
        if char in "{[":
            close = "}" if char == "{" else "]"
            pos += 1
            skip()
            if text[pos] == close:
                pos += 1
                strings[exact] = (start, pos)
                return
            index = 0
            while True:
                skip()
                if char == "{":
                    key_start = pos
                    key, pos = decode(text, pos)
                    keys[exact + (key,)] = key_start
                    skip()
                    pos += 1  # the colon
                    value(path + (key,), exact + (key,))
                else:
                    value(path + ("*",), exact + (index,))
                    index += 1
                skip()
                if text[pos] == ",":
                    pos += 1
                    continue
                pos += 1  # the closing bracket
                break
            seen.setdefault(path, []).append(text.count("\n", start, pos) == 0)
            strings[exact] = (start, pos)
        else:
            found, pos = decode(text, pos)
            strings[exact] = (start, pos)

    value((), ())
    return seen, strings, keys


def _layout(text: str) -> dict:
    """{path: kept on one line} for the file's objects and lists."""
    return {path: flags.count(True) >= flags.count(False) for path, flags in _parse(text)[0].items()}


def _inline(value) -> str:
    """A value as JSON on one line, as the data files write short lists."""
    return json.dumps(value, ensure_ascii=False, separators=(", ", ": "))


def _format(item, layout: dict, path: tuple, depth: int) -> str:
    """item as JSON at depth (two spaces each), laid out by layout ({path: on
    one line}); a container layout doesn't know goes on one line if short."""
    if not isinstance(item, (dict, list)) or not item:
        return _inline(item)
    one_line = layout.get(path)
    if one_line is None:
        one_line = len(_inline(item)) <= 100
    if one_line:
        return _inline(item)
    pad = "  " * (depth + 1)
    if isinstance(item, dict):
        parts = [f"{pad}{_inline(key)}: {_format(each, layout, path + (key,), depth + 1)}" for key, each in item.items()]
        return "{\n" + ",\n".join(parts) + "\n" + "  " * depth + "}"
    parts = [pad + _format(each, layout, path + ("*",), depth + 1) for each in item]
    return "[\n" + ",\n".join(parts) + "\n" + "  " * depth + "]"


def dumps_like(value, old_text: str) -> str:
    """value as JSON laid out as old_text is: what was on one line stays on one."""
    return _format(value, _layout(old_text), (), 0) + "\n"


def write_changes(path: Path, new: dict, schema: Optional[dict] = None) -> list:
    """Writes new over the file, changing only what differs. Parts that didn't
    change keep their exact text; a changed value is written in its place; a
    new field or item is written in the style of its neighbours. So files laid
    out by hand keep their look. Returns the errors; nothing is written when
    there are some."""
    raw = path.read_bytes()
    text = raw.decode("utf-8")
    old = json.loads(text)
    new = keep_number_forms(new, old)
    if schema is not None:
        errors = check(schema, new)
        if errors:
            return [f"{path.name}: {error}" for error in errors]
    seen, spans, keys = _parse(text)
    layout = {key: flags.count(True) >= flags.count(False) for key, flags in seen.items()}
    nl = "\r\n" if "\r\n" in text else "\n"

    def same(x, y) -> bool:
        if isinstance(x, dict) and isinstance(y, dict):
            return list(x) == list(y) and all(same(x[k], y[k]) for k in x)
        if isinstance(x, list) and isinstance(y, list):
            return len(x) == len(y) and all(same(i, j) for i, j in zip(x, y))
        return type(x) is type(y) and x == y

    def indent_at(position: int) -> str:
        line_start = text.rfind("\n", 0, position) + 1
        line = text[line_start:position]
        return line[:len(line) - len(line.lstrip(" "))]

    def fresh(value, like: tuple, one_line: bool) -> str:
        """value written anew, laid out as the file lays out its kind of value
        and indented as the one at like."""
        if one_line or not isinstance(value, (dict, list)):
            return _inline(value)
        general = tuple("*" if isinstance(k, int) else k for k in like)
        return _format(value, layout, general, len(indent_at(spans[like][0])) // 2).replace("\n", nl)

    def joined(start: int, end: int, first: int, last_end: int, sep: str, parts: list) -> str:
        return text[start:first] + sep.join(parts) + text[last_end:end]

    def kept(start: int, end: int, children: list, pairs: list) -> str:
        """A dict or list with the same keys or places: only the children that
        changed are written anew, with all text between them as it was."""
        out, at = [], start
        for child, (x, y) in zip(children, pairs):
            out += [text[at:spans[child][0]], render(x, y, child)]
            at = spans[child][1]
        return "".join(out) + text[at:end]

    def render(a, b, exact: tuple) -> str:
        """The new text for the value at exact."""
        start, end = spans[exact]
        if same(a, b):
            return text[start:end]
        one_line = "\n" not in text[start:end]
        if isinstance(a, dict) and isinstance(b, dict) and a and list(a) == list(b):
            return kept(start, end, [exact + (key,) for key in a], list(zip(a.values(), b.values())))
        if isinstance(a, list) and isinstance(b, list) and a and len(a) == len(b):
            return kept(start, end, [exact + (i,) for i in range(len(a))], list(zip(a, b)))
        if isinstance(a, dict) and isinstance(b, dict) and a and b:
            order = list(a)
            first = keys[exact + (order[0],)]
            last = exact + (order[-1],)
            if len(order) > 1:
                sep = text[spans[exact + (order[0],)][1]:keys[exact + (order[1],)]]
            else:
                sep = ", " if one_line else "," + nl + indent_at(first)
            parts = []
            for key, value in b.items():
                child = exact + (key,)
                if key in a:
                    parts.append(text[keys[child]:spans[child][0]] + render(a[key], value, child))
                else:
                    parts.append(_inline(key) + ": " + fresh(value, last, one_line))
            return joined(start, end, first, spans[last][1], sep, parts)
        if isinstance(a, list) and isinstance(b, list) and a and b:
            first = spans[exact + (0,)][0]
            last_end = spans[exact + (len(a) - 1,)][1]
            if len(a) > 1:
                sep = text[spans[exact + (0,)][1]:spans[exact + (1,)][0]]
            else:
                sep = ", " if one_line else "," + nl + indent_at(first)
            # Items kept as they were keep their text, items with the same
            # id keep the text of what didn't change in them, the rest are new.
            unused = list(range(len(a)))
            pairs: list = [None] * len(b)
            for n, value in enumerate(b):
                match = next((i for i in unused if same(a[i], value)), None)
                if match is not None:
                    unused.remove(match)
                    pairs[n] = match
            for n, value in enumerate(b):
                if pairs[n] is None and isinstance(value, dict) and "id" in value:
                    match = next((i for i in unused if isinstance(a[i], dict) and a[i].get("id") == value["id"]), None)
                    if match is not None:
                        unused.remove(match)
                        pairs[n] = match
            parts = []
            for n, value in enumerate(b):
                if pairs[n] is None:
                    parts.append(fresh(value, exact + (0,), "\n" not in sep))
                else:
                    parts.append(render(a[pairs[n]], value, exact + (pairs[n],)))
            return joined(start, end, first, last_end, sep, parts)
        return fresh(b, exact, one_line)

    updated = render(old, new, ())
    root_start, root_end = spans[()]
    if updated != text[root_start:root_end]:
        path.write_bytes((text[:root_start] + updated + text[root_end:]).encode("utf-8"))
    return []


def keep_number_forms(new, old):
    """A page's JSON can't tell 1.0 from 1: where the file had 1.0, keep it.
    Entries with an id are looked up by it, so one added or deleted before them
    changes nothing."""
    if isinstance(new, dict) and isinstance(old, dict):
        return {key: keep_number_forms(value, old.get(key)) for key, value in new.items()}
    if isinstance(new, list) and isinstance(old, list):
        ids = {value["id"]: value for value in old if isinstance(value, dict) and isinstance(value.get("id"), str)}
        if old and len(ids) == len(old):
            return [keep_number_forms(value, ids.get(value.get("id")) if isinstance(value, dict) else None) for value in new]
        return [keep_number_forms(value, old[i] if i < len(old) else None) for i, value in enumerate(new)]
    if isinstance(new, int) and not isinstance(new, bool) and isinstance(old, float) and new == old:
        return old
    return new


def write(path: Path, data: dict) -> None:
    """Writes a data file in its own layout and line endings."""
    raw = path.read_bytes()
    old_text = raw.decode("utf-8")
    text = dumps_like(keep_number_forms(data, json.loads(old_text)), old_text)
    if b"\r\n" in raw:
        text = text.replace("\n", "\r\n")
    path.write_bytes(text.encode("utf-8"))


# ---------------------------------------------------------------- texts, changed in place

# The fields whose words the game shows: tooltips, cards, windows.
TEXT_KEYS = {"description", "text", "level_descriptions", "advanced_one_target"}


def is_text_key(key) -> bool:
    """Whether a data key holds words to show (TEXT_KEYS, or a name ending in _text)."""
    return isinstance(key, str) and (key in TEXT_KEYS or key.endswith("_text"))


def texts(data: dict) -> list:
    """Every text the game shows from a data file: [{path, label, value}]. The
    label names the entries down to it by their names or ids."""
    found = []

    def walk(item, path: list, names: list, text_key: bool) -> None:
        if isinstance(item, str):
            if text_key:
                found.append({"path": path, "label": " › ".join(names), "value": item})
            return
        if isinstance(item, dict):
            here = item.get("name") or item.get("id")
            for key, each in item.items():
                if key == "_meta":
                    continue
                inner = names + ([str(here)] if isinstance(here, str) and key not in ("name", "id") else []) + [str(key)]
                walk(each, path + [key], inner, is_text_key(key))
        elif isinstance(item, list):
            for i, each in enumerate(item):
                walk(each, path + [i], names + ([str(i + 1)] if text_key else []), text_key)

    walk(data, [], [], False)
    return found


def file_stamp(path: Path) -> str:
    """A short hash of a file, to tell whether it changed on disk since a page loaded it."""
    return hashlib.sha1(path.read_bytes()).hexdigest()[:16]


def write_strings(path: Path, changes: list, schema: Optional[dict] = None) -> list:
    """Puts new words in place of strings already in the file ([{path, value}]),
    leaving every other byte as it was. Returns the errors; nothing is written
    when there are some."""
    return write_values(path, changes, schema, numbers=False)


def write_values(path: Path, changes: list, schema: Optional[dict] = None, numbers: bool = True) -> list:
    """Puts new values in place of strings or numbers already in the file
    ([{path, value}], each of the same kind as the one it replaces), leaving
    every other byte as it was. Returns the errors; nothing is written when
    there are some."""
    errors, content = changed_values(path, changes, schema, numbers)
    if not errors:
        path.write_bytes(content)
    return errors


def changed_values(path: Path, changes: list, schema: Optional[dict] = None, numbers: bool = True) -> tuple:
    """(errors, the file's bytes) with write_values's changes in, and nothing written:
    a save of several files checks them all before it writes the first."""
    raw = path.read_bytes()
    text = raw.decode("utf-8")
    spans = _parse(text)[1]
    edits = []
    for change in changes:
        where = tuple(change["path"])
        value = change.get("value")
        span = spans.get(where)
        was_text = span is not None and text[span[0]] == '"'
        is_number = isinstance(value, (int, float)) and not isinstance(value, bool)
        if span is None or not (was_text and isinstance(value, str)
                                or numbers and not was_text and is_number and text[span[0]] in "-0123456789"):
            return [f"{path.name}: there is no {'value' if numbers else 'text'} at {'.'.join(map(str, where))} to change."], b""
        edits.append((span, json.dumps(value, ensure_ascii=False)))
    for (start, end), new in sorted(edits, reverse=True):
        text = text[:start] + new + text[end:]
    if schema is not None:
        errors = check(schema, json.loads(text))
        if errors:
            return [f"{path.name}: {error}" for error in errors], b""
    return [], text.encode("utf-8")


# ---------------------------------------------------------------- the numbers the game uses

# The game changes a few numbers as it loads them, by rules in balance.json: the
# editors show the file's numbers and, beside them, the game's.
BALANCE = REPO / "data" / "balance.json"


def gold_scale(file: str, path: str) -> float:
    """The scale the game puts on the gold reward at path ("towns.*.buildings.*.
    gold_per_day") of a data file, as GoldRewards.apply does; 1 when none."""
    rules = read(BALANCE).get("gold_rewards", {})
    for field in rules.get("fields", []):
        if field.get("file") == file and field.get("path") == path:
            return float(rules.get("scales", {}).get(field.get("scale", "default"), 1.0))
    return 1.0


def game_gold(value: float, scale: float) -> int:
    """value scaled as GoldRewards does (Godot's roundf: halves away from zero)."""
    scaled = value * scale
    return int(scaled + 0.5) if scaled >= 0 else -int(-scaled + 0.5)


def mana_cost_mult() -> float:
    """SpellManager.cost_mult: what every spell's mana_cost is multiplied by."""
    mana = read(BALANCE).get("mana", {})
    return float(mana.get("cost_mult", 1.0)) if isinstance(mana, dict) else 1.0


def where_edited() -> dict:
    """The folder whose data/ the editors change, and whether the game in the
    main folder reads it: not from another worktree until its branch is merged."""
    import subprocess

    def git(*args: str) -> str:
        try:
            return subprocess.run(["git", *args], cwd=REPO, capture_output=True, text=True, timeout=10).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            return ""

    branch = git("rev-parse", "--abbrev-ref", "HEAD")
    common = git("rev-parse", "--path-format=absolute", "--git-common-dir")
    main = str(Path(common).parent) if common else str(REPO)
    return {"folder": str(REPO), "branch": branch, "main": main,
            "is_main": Path(main).resolve() == REPO.resolve()}


# ---------------------------------------------------------------- the schema check

def check(schema: dict, value, root: Optional[dict] = None, where: str = "") -> list:
    """The ways value breaks schema (the parts of JSON Schema the data files use)."""
    root = root or schema
    while "$ref" in schema:
        node = root
        for key in schema["$ref"].lstrip("#/").split("/"):
            node = node[key]
        schema = node
    where_text = where or "the file"
    errors = []
    kinds = schema.get("type")
    if kinds is not None:
        kinds = kinds if isinstance(kinds, list) else [kinds]
        fits = {
            "object": isinstance(value, dict), "array": isinstance(value, list),
            "string": isinstance(value, str), "boolean": isinstance(value, bool), "null": value is None,
            "integer": isinstance(value, int) and not isinstance(value, bool)
            or isinstance(value, float) and value.is_integer(),
            "number": isinstance(value, (int, float)) and not isinstance(value, bool),
        }
        if not any(fits.get(kind, True) for kind in kinds):
            return [f"{where_text}: must be {' or '.join(kinds)}, not {_inline(value)[:40]}."]
    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{where_text}: must be one of {', '.join(map(_inline, schema['enum']))}.")
    if "const" in schema and value != schema["const"]:
        errors.append(f"{where_text}: must be {_inline(schema['const'])}.")
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if "minimum" in schema and value < schema["minimum"]:
            errors.append(f"{where_text}: must be at least {schema['minimum']}.")
        if "maximum" in schema and value > schema["maximum"]:
            errors.append(f"{where_text}: must be at most {schema['maximum']}.")
        if "exclusiveMinimum" in schema and value <= schema["exclusiveMinimum"]:
            errors.append(f"{where_text}: must be more than {schema['exclusiveMinimum']}.")
    if isinstance(value, str):
        if "pattern" in schema and not re.search(schema["pattern"], value):
            errors.append(f"{where_text}: {_inline(value)} doesn't have the right form ({schema['pattern']}).")
        if len(value) < schema.get("minLength", 0):
            errors.append(f"{where_text}: is too short.")
    if isinstance(value, list):
        if len(value) < schema.get("minItems", 0):
            errors.append(f"{where_text}: needs at least {schema['minItems']}.")
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            errors.append(f"{where_text}: may have at most {schema['maxItems']}.")
        if "items" in schema:
            for i, item in enumerate(value):
                errors += check(schema["items"], item, root, f"{where}[{i}]")
    if isinstance(value, dict):
        props = schema.get("properties", {})
        for key in schema.get("required", []):
            if key not in value:
                errors.append(f"{where_text}: {key} is missing.")
        extra = schema.get("additionalProperties", True)
        for key, item in value.items():
            if key in props:
                errors += check(props[key], item, root, f"{where}.{key}" if where else key)
            elif extra is False:
                errors.append(f"{where_text}: {key} isn't a field here.")
            elif isinstance(extra, dict):
                errors += check(extra, item, root, f"{where}.{key}" if where else key)
    for rule in schema.get("allOf", []):
        errors += check(rule, value, root, where)
    for word in ("anyOf", "oneOf"):
        if word in schema and all(check(rule, value, root, where) for rule in schema[word]):
            errors.append(f"{where_text}: fits none of the allowed shapes.")
    return errors


# ---------------------------------------------------------------- a page for a few parts of one file

def entries_tool(name: str, title: str, path: Path, key: str, page: str, extra=None, group: str = "") -> Tool:
    """A tool that edits the list of entries under key in one data file (spells,
    skills), each with the shared form: its page is editor_common/<page>.
    extra() adds to what the page is sent. Save writes only what changed."""
    schema_path = REPO / "data" / "schemas" / (path.stem + ".schema.json")

    def state() -> dict:
        data = read(path)
        return {"entries": data[key], "key": key, "file": f"data/{path.name}", "schema": read(schema_path),
                "stamp": file_stamp(path), **(extra() if extra else {})}

    def save(body: dict) -> list:
        if body.get("stamp") != file_stamp(path):
            return [f"data/{path.name} was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
        entries = body.get("entries")
        if not isinstance(entries, list):
            return ["The page sent no entries."]
        ids = [e.get("id") for e in entries if isinstance(e, dict)]
        twice = sorted({i for i in ids if ids.count(i) > 1})
        if twice:
            return [f"The id {i} is used more than once." for i in twice]
        data = read(path)
        data[key] = entries
        errors = write_changes(path, data, read(schema_path))
        return errors

    return Tool(name, title, lambda: (COMMON / page).read_text(encoding="utf-8"), state, save, group=group)


def json_tool(name: str, title: str, path: Path, keys: list, intro: str, notes: Optional[dict] = None) -> Tool:
    """A tool that edits some top-level parts of one data file with the shared form.
    notes: {key: a line shown above that part}."""
    schema_path = REPO / "data" / "schemas" / (path.stem + ".schema.json")

    def state() -> dict:
        data = read(path)
        part = {key: data[key] for key in keys if key in data}
        return {"title": title, "intro": intro, "file": f"data/{path.name}", "schema": read(schema_path),
                "keys": keys, "notes": notes or {}, "data": part, "stamp": stamp(part)}

    def save(body: dict) -> list:
        data = read(path)
        if body.get("stamp") != stamp({key: data[key] for key in keys if key in data}):
            return [f"data/{path.name} was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
        new = body.get("data", {})
        for key in keys:
            if key in new:
                data[key] = new[key]
        errors = check(read(schema_path), data)
        if errors:
            return errors
        write(path, data)
        return []

    page = lambda: (COMMON / "json_page.html").read_text(encoding="utf-8").replace("__TITLE__", title)
    return Tool(name, title, page, state, save)


# ---------------------------------------------------------------- the server

HUB = r"""<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>H3 Survivors editors</title>
<style>
  html, body { margin: 0; height: 100%; background: #1d1d1d; color: #e8e0c8; font: calc(14px * var(--text, 1))/1.4 sans-serif; }
  body { display: flex; }
  [hidden] { display: none !important; }
  /* The side menu: groups and their tabs, resizable, can be folded to icons. */
  #menu { width: var(--menu, 300px); min-width: 64px; max-width: 45vw; flex: none; display: flex; flex-direction: column;
          background: #26221c; border-right: 2px solid #8a6a2a; overflow: hidden; }
  #menu header { display: flex; gap: 6px; align-items: center; padding: 10px 10px 6px; }
  #menu header b { flex: 1; color: #f0d878; font: calc(17px * var(--text, 1)) Georgia, serif; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  #menu header button, #menu .foot button { font: inherit; font-size: calc(12px * var(--text, 1)); background: #3a3226; color: #e8e0c8; border: 1px solid #554a36; border-radius: 3px; cursor: pointer; padding: 2px 7px; }
  #menu header button:hover { background: #4a3d24; }
  #filter { margin: 0 10px 6px; font: inherit; background: #141414; color: #e8e0c8; border: 1px solid #555; padding: 4px 8px; border-radius: 3px; }
  #tabs { flex: 1; overflow: auto; padding: 0 6px 10px; }
  #tabs .group { color: #c09a4a; font-size: calc(11px * var(--text, 1)); margin: 12px 6px 3px; text-transform: uppercase; letter-spacing: .06em; display: flex; justify-content: space-between; }
  #tabs .group:first-child { margin-top: 2px; }
  #tabs button { display: grid; grid-template-columns: 1fr auto; gap: 0 8px; width: 100%; text-align: left; font: inherit; background: none; color: #e8e0c8;
                 border: 1px solid transparent; border-radius: 4px; padding: 5px 9px; cursor: pointer; }
  #tabs button:hover { background: #332d24; border-color: #4a4030; }
  #tabs button.on { background: #4a3d24; border-color: #8a6a2a; }
  #tabs button .t { font-size: calc(14px * var(--text, 1)); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  #tabs button.on .t { color: #fff; }
  #tabs button .k { color: #6f6858; font-size: calc(11px * var(--text, 1)); align-self: center; }
  #tabs button .d { grid-column: 1 / -1; color: #8a8474; font-size: calc(12px * var(--text, 1)); line-height: 1.3; }
  #tabs button.on .d { color: #b8b09a; }
  #tabs button.dirty .t::after { content: " \2022"; color: #ffd040; }
  #tabs button.hidden, #tabs .group.hidden { display: none; }
  #menu.short #tabs button .d { display: none; }
  #menu .foot { padding: 6px 10px 8px; border-top: 1px solid #3e372b; color: #8a8474; font-size: calc(12px * var(--text, 1)); line-height: 1.5; }
  #menu .foot summary { cursor: pointer; color: #b8b09a; }
  #menu .foot dl { display: grid; grid-template-columns: auto 1fr; gap: 1px 10px; margin: 4px 0 6px; }
  #menu .foot dt { color: #e0c070; white-space: nowrap; } #menu .foot dd { margin: 0; }
  #where { margin-bottom: 4px; padding: 3px 8px; border-radius: 3px; background: #1f2a1f; color: #b8d8b0; cursor: help; }
  #where.away { background: #3a2a14; color: #ffd080; }
  /* Folded: only each tab's initials. */
  #menu.folded { width: 64px !important; }
  #menu.folded header b, #menu.folded #filter, #menu.folded .foot, #menu.folded #tabs .group span, #menu.folded #tabs button .d, #menu.folded #tabs button .k { display: none; }
  #menu.folded #tabs .group { border-top: 1px solid #554a36; margin: 8px 4px 4px; height: 0; }
  #menu.folded #tabs button { padding: 6px 2px; text-align: center; grid-template-columns: 1fr; }
  #menu.folded #tabs button .t { font-size: calc(12px * var(--text, 1)); }
  #grip { width: 6px; margin-left: -4px; cursor: col-resize; flex: none; z-index: 3; }
  #grip:hover, #grip.on { background: #8a6a2a88; }
  #work { flex: 1; min-width: 0; display: flex; flex-direction: column; }
  /* The open tab's header: what it is, whether it has unsaved changes, Save and Revert. */
  #head { flex: none; display: flex; align-items: center; gap: 12px; padding: 7px 14px; background: #26221c; border-bottom: 1px solid #554a36; min-height: 46px; }
  #head .what { flex: 1; min-width: 0; display: flex; align-items: baseline; gap: 10px; }
  #head .what b { font: calc(18px * var(--text, 1)) Georgia, serif; color: #f0d878; white-space: nowrap; }
  #head .what span { color: #8a8474; font-size: calc(13px * var(--text, 1)); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  #badge { font-size: calc(13px * var(--text, 1)); padding: 2px 10px; border-radius: 10px; white-space: nowrap; }
  #badge.dirty { background: #4a3a10; color: #ffd040; border: 1px solid #8a6a2a; }
  #badge.ok { color: #8fd08f; }
  #badge.bad { background: #4a1e14; color: #ffb09a; border: 1px solid #a04a30; cursor: help; }
  #badge.quiet { color: #6f6858; }
  #head button { font: inherit; border-radius: 4px; cursor: pointer; padding: 5px 16px; border: 1px solid #554a36; background: #3a3226; color: #e8e0c8; }
  #head button:hover:not(:disabled) { background: #4a3d24; }
  #head button.primary:not(:disabled) { background: #8a6a2a; border-color: #c09a4a; color: #fff; }
  #head button.primary:hover:not(:disabled) { background: #a07a30; }
  #hgold .k { color: #f0d878; font-family: monospace; }
  #hgold.on { border-color: #c09a4a; }
  #head button:disabled { opacity: .4; cursor: default; }
  #head .nosave { color: #6f6858; font-size: calc(12px * var(--text, 1)); }
  #head .group { display: flex; gap: 4px; align-items: center; }
  #head button.icon { padding: 5px 10px; }
  .pop { position: relative; }
  .pop > .panel { display: none; position: absolute; right: 0; top: calc(100% + 6px); z-index: 20; background: #2a251d; border: 1px solid #8a6a2a;
    border-radius: 6px; box-shadow: 0 8px 24px #000a; padding: 8px; min-width: 300px; }
  .pop.open > .panel { display: block; }
  #history .panel { width: 520px; max-height: 70vh; overflow: auto; padding: 4px; }
  #history .step { display: grid; grid-template-columns: 1fr auto; gap: 8px; padding: 4px 8px; border-radius: 3px; cursor: pointer; font-size: calc(13px * var(--text, 1)); }
  #history .step:hover { background: #3a3226; }
  #history .step.now { background: #4a3d24; color: #fff; }
  #history .step.later { color: #6f6858; }
  #history .step .t { color: #8a8474; font-size: calc(11px * var(--text, 1)); white-space: nowrap; }
  #history .step .s { color: #8fd08f; font-size: calc(11px * var(--text, 1)); margin-left: 6px; }
  #history .empty { color: #8a8474; padding: 8px; font-size: calc(13px * var(--text, 1)); }
  #sizes .panel label { display: grid; grid-template-columns: 110px 1fr 46px; gap: 8px; align-items: center; margin: 6px 4px; font-size: calc(13px * var(--text, 1)); }
  #sizes .panel input[type=range] { width: 100%; }
  #sizes .panel .row { display: flex; justify-content: space-between; align-items: center; margin: 8px 4px 2px; color: #8a8474; font-size: calc(12px * var(--text, 1)); }
  main { flex: 1; position: relative; min-width: 0; }
  iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; display: none; }
  iframe.on { display: block; }
  body.dragging iframe { pointer-events: none; }
</style>
<nav id="menu">
  <header><b>H3 Survivors editors</b><button id="short" title="Show or hide each tab's description">&#x2261;</button><button id="fold" title="Fold the menu (Ctrl+B)">&laquo;</button></header>
  <input id="filter" placeholder="Find a tab (Ctrl+K)" autocomplete="off">
  <div id="tabs"></div>
  <div class="foot"><div id="where"></div>
    <details id="keys"><summary>Keys and tips</summary><dl>
      <dt>Ctrl+S</dt><dd>save the open tab</dd>
      <dt>Ctrl+G</dt><dd>the selected words in gold, or no longer</dd>
      <dt>Ctrl+K</dt><dd>find a tab; Enter opens it</dd>
      <dt>Alt+1 to 0</dt><dd>the first ten tabs</dd>
      <dt>Alt+&uarr; &darr;</dt><dd>the tab above or below</dd>
      <dt>Ctrl+B</dt><dd>fold the menu</dd>
    </dl>Each tab keeps its unsaved changes (a dot marks them) while another is open. Drag an edge to resize a panel; double-click it for the usual width. Run tools\check.ps1 after saving.</details></div>
</nav>
<div id="grip" title="Drag to resize; double-click for the default width"></div>
<section id="work">
  <header id="head"><div class="what"><b id="htitle"></b><span id="habout"></span></div>
    <span class="group" id="undogroup"><button id="hundo" class="icon" title="Undo (Ctrl+Z)">&#x21b6; Undo</button><button id="hredo" class="icon" title="Redo (Ctrl+Y or Ctrl+Shift+Z)">&#x21b7; Redo</button>
      <span class="pop" id="history"><button id="hhist" title="Every change made in this tab since it was opened; click one to go back or forward to it">History &#x25be;</button><div class="panel" id="steps"></div></span></span>
    <button id="hgold" title="" disabled><span class="k">{ }</span> Gold</button>
    <span id="badge"></span><button id="hrevert" title="Drop the unsaved changes of this tab">Revert</button><button id="hsave" class="primary" title="Write this tab's changes to data/ (Ctrl+S)">Save</button><span class="nosave" id="nosave">Nothing here is saved to data/</span>
    <span class="pop" id="sizes"><button id="hsizes" title="Interface and text size">Aa</button><div class="panel">
      <label>Interface size <input type="range" id="ui" min="0.7" max="2" step="0.05"><span id="uiv"></span></label>
      <label>Text size <input type="range" id="text" min="0.8" max="1.8" step="0.05"><span id="textv"></span></label>
      <div class="row"><span>Kept in this browser</span><button id="sizereset">Reset</button></div></div></span></header>
  <main id="frames"></main>
</section>
<script>
const TOOLS = __TOOLS__;
// Which folder's data/ these pages change, and whether the game in the main folder reads it.
const WHERE = __WHERE__;
const $ = id => document.getElementById(id);
const where = $('where');
if (WHERE.is_main) {
  where.textContent = `Main folder, branch ${WHERE.branch}`;
  where.title = `Editing data/ in ${WHERE.folder}: the files the game reads when run from this folder. A built .exe carries its own copy: build again to see changes there.`;
} else {
  where.className = 'away';
  where.textContent = `Worktree: ${WHERE.branch} (not the main folder)`;
  where.title = `Editing data/ in ${WHERE.folder}, not in the main folder ${WHERE.main}. The game run from the main folder sees these changes once the branch is merged; run tools/main_editor.py from the main folder to edit its data directly.`;
}
const menu = $('menu'), tabs = $('tabs'), frames = $('frames'), filter = $('filter');
const buttons = {}, open = {};
let current = '';
// What each open tab has told: {dirty, save (has a Save button), said: {ok, errors, at}}.
const state = {};
const tabState = name => (state[name] ??= {dirty: false, save: null, said: null, undo: false, history: null});
function head() {
  const tool = TOOLS.find(t => t.name === current), st = tabState(current);
  $('htitle').textContent = tool.title;
  $('habout').textContent = tool.about || '';
  const saves = st.save !== false;
  $('hsave').hidden = $('hrevert').hidden = !saves;
  $('nosave').hidden = saves;
  $('hsave').disabled = $('hrevert').disabled = !st.dirty;
  const h = st.history;
  $('undogroup').hidden = !st.undo;
  $('hundo').disabled = !h || h.at <= 0;
  $('hredo').disabled = !h || h.at >= h.items.length - 1;
  $('hundo').title = h && h.at > 0 ? 'Undo: ' + h.items[h.at].label + ' (Ctrl+Z)' : 'Nothing to undo';
  $('hredo').title = h && h.at < h.items.length - 1 ? 'Redo: ' + h.items[h.at + 1].label + ' (Ctrl+Y)' : 'Nothing to redo';
  steps();
  gold();
  const badge = $('badge');
  badge.title = '';
  if (!saves) { badge.className = ''; badge.textContent = ''; }
  else if (st.said && !st.said.ok && st.dirty) {
    badge.className = 'bad';
    badge.textContent = `Not saved: ${st.said.errors.length} problem${st.said.errors.length === 1 ? '' : 's'}`;
    badge.title = st.said.errors.join('\n') + '\n\n(Listed on the page too.)';
  } else if (st.dirty) { badge.className = 'dirty'; badge.textContent = '\u25cf Unsaved changes'; }
  else if (st.said && st.said.ok) { badge.className = 'ok'; badge.textContent = '\u2713 Saved ' + st.said.at; badge.title = 'Run tools\\check.ps1 before committing.'; }
  else { badge.className = 'quiet'; badge.textContent = 'No changes'; }
}
// The history list: newest at the top; the steps after the one shown can be redone.
function steps() {
  const h = tabState(current).history, box = $('steps');
  if (!h || h.items.length < 2) { box.replaceChildren(el('div', 'empty', 'No changes yet in this tab. Each change becomes a step here.')); return; }
  box.replaceChildren(...h.items.map((item, i) => {
    const row = el('div', 'step' + (i === h.at ? ' now' : i > h.at ? ' later' : ''));
    const label = el('span', '', item.label);
    if (item.saved) label.append(el('span', 's', '\u2713 as in the file'));
    row.append(label, el('span', 't', item.time));
    row.title = i === h.at ? 'Shown now' : (i < h.at ? 'Go back to here' : 'Go forward to here');
    row.onclick = () => { send({do: 'goto', to: i}); };
    return row;
  }).reverse());
}
// The Gold button follows the open tab's text box: on words it gilds them, on gold words it takes the gold away.
function gold() {
  const can = tabState(current).gold;
  $('hgold').disabled = !can;
  $('hgold').classList.toggle('on', can === 'off');
  $('hgold').title = can === 'off' ? 'Take the gold off these words (Ctrl+G)'
    : can ? 'Write the selected words in gold: puts {braces} round them (Ctrl+G)'
    : 'Select words in a text box to write them in gold (Ctrl+G)';
}
// Without taking the focus, so the text box keeps its selection.
$('hgold').onmousedown = e => e.preventDefault();
$('hgold').onclick = () => send({do: 'gold'});
const send = message => open[current]?.contentWindow.postMessage(message, '*');
$('hundo').onclick = () => send({do: 'undo'});
$('hredo').onclick = () => send({do: 'redo'});
for (const pop of document.querySelectorAll('.pop')) pop.firstElementChild.onclick = e => {
  e.stopPropagation();
  const was = pop.classList.contains('open');
  document.querySelectorAll('.pop.open').forEach(p => p.classList.remove('open'));
  pop.classList.toggle('open', !was);
};
for (const pop of document.querySelectorAll('.pop')) pop.lastElementChild.onclick = e => e.stopPropagation();
addEventListener('click', () => document.querySelectorAll('.pop.open').forEach(p => p.classList.remove('open')));
// Interface and text size: the pages read them from localStorage (panels.js)
// and follow its changes; here they size the menu and header.
function sizes() {
  const ui = Number(kept('ui') || 1), text = Number(kept('text') || 1);
  $('ui').value = ui; $('text').value = text;
  $('uiv').textContent = Math.round(ui * 100) + '%'; $('textv').textContent = Math.round(text * 100) + '%';
  document.documentElement.style.setProperty('--text', text);
  menu.style.zoom = ui === 1 ? '' : ui;
  $('head').style.zoom = ui === 1 ? '' : ui;
}
$('ui').oninput = () => { keep('ui', $('ui').value); sizes(); };
$('text').oninput = () => { keep('text', $('text').value); sizes(); };
$('sizereset').onclick = () => { localStorage.removeItem('editors.ui'); localStorage.removeItem('editors.text'); sizes(); };
$('hsave').onclick = () => open[current]?.contentWindow.postMessage({do: 'save'}, '*');
$('hrevert').onclick = () => open[current]?.contentWindow.postMessage({do: 'revert'}, '*');
// The menu's width, folding and descriptions are kept in this browser.
const keep = (key, value) => { try { localStorage.setItem('editors.' + key, value); } catch (e) { /* private window */ } };
const kept = key => { try { return localStorage.getItem('editors.' + key); } catch (e) { return null; } };
if (kept('menu')) menu.style.setProperty('--menu', kept('menu') + 'px');
menu.classList.toggle('folded', kept('folded') === '1');
menu.classList.toggle('short', kept('short') === '1');
const initials = title => title.split(/[\s&]+/).filter(Boolean).map(w => w[0]).join('').slice(0, 3);
function syncFold() {
  const folded = menu.classList.contains('folded');
  $('fold').innerHTML = folded ? '&raquo;' : '&laquo;';
  for (const tool of TOOLS) buttons[tool.name].querySelector('.t').textContent = folded ? initials(tool.title) : tool.title;
}
// inner: what the tab should show, the part after its own # (assets#id=creature/pikeman).
function show(name, inner = '') {
  if (!TOOLS.some(t => t.name === name)) name = TOOLS[0].name;
  current = name;
  if (!open[name]) {
    const frame = document.createElement('iframe');
    frame.src = name + '/' + (inner && '#' + inner);
    frames.append(frame);
    open[name] = frame;
  } else if (inner) {
    // A page reads its # again on a hashchange; the same one again makes none.
    const page = open[name].contentWindow;
    if (page.location.hash === '#' + inner) page.dispatchEvent(new HashChangeEvent('hashchange'));
    else page.location.hash = inner;
  }
  for (const [key, frame] of Object.entries(open)) frame.classList.toggle('on', key === name);
  for (const [key, button] of Object.entries(buttons)) button.classList.toggle('on', key === name);
  buttons[name].scrollIntoView({block: 'nearest'});
  document.title = TOOLS.find(t => t.name === name).title + ' - H3 Survivors editors';
  head();
  if (location.hash !== '#' + name) history.replaceState(null, '', '#' + name);
  open[name].focus();
}
const el = (tag, cls, text) => Object.assign(document.createElement(tag), {className: cls, textContent: text ?? ''});
TOOLS.forEach((tool, i) => {
  // Each group's name before its first tab, with how many tabs it has.
  if (tool.group && (i === 0 || TOOLS[i - 1].group !== tool.group)) {
    const label = el('div', 'group');
    label.dataset.group = tool.group;
    label.append(el('span', '', tool.group), el('span', '', String(TOOLS.filter(t => t.group === tool.group).length)));
    tabs.append(label);
  }
  const button = el('button', '');
  button.dataset.group = tool.group;
  button.append(el('span', 't', tool.title), el('span', 'k', i < 10 ? 'Alt+' + (i + 1) % 10 : ''), el('span', 'd', tool.about || ''));
  button.title = tool.title + (tool.about ? ': ' + tool.about : '');
  button.onclick = () => show(tool.name);
  tabs.append(button);
  buttons[tool.name] = button;
});
syncFold();
// Find a tab by its name, group or description; Enter opens the first one shown.
const shown = () => TOOLS.filter(t => !buttons[t.name].classList.contains('hidden'));
filter.oninput = () => {
  const words = filter.value.toLowerCase().split(/\s+/).filter(Boolean);
  for (const tool of TOOLS) {
    const text = (tool.title + ' ' + tool.group + ' ' + (tool.about || '') + ' ' + tool.name).toLowerCase();
    buttons[tool.name].classList.toggle('hidden', !words.every(w => text.includes(w)));
  }
  for (const label of tabs.querySelectorAll('.group'))
    label.classList.toggle('hidden', !TOOLS.some(t => t.group === label.dataset.group && !buttons[t.name].classList.contains('hidden')));
};
filter.onkeydown = e => {
  if (e.key === 'Enter' && shown().length) { show(shown()[0].name); filter.value = ''; filter.oninput(); }
  if (e.key === 'Escape') { filter.value = ''; filter.oninput(); open[current]?.focus(); }
};
function fold(on) {
  menu.classList.toggle('folded', on);
  keep('folded', on ? '1' : '0');
  syncFold();
}
$('fold').onclick = () => fold(!menu.classList.contains('folded'));
$('short').onclick = () => { menu.classList.toggle('short'); keep('short', menu.classList.contains('short') ? '1' : '0'); };
// Drag the menu's edge to resize it; double-click for the default width.
const grip = $('grip');
grip.onpointerdown = e => {
  if (menu.classList.contains('folded')) fold(false);
  grip.setPointerCapture(e.pointerId);
  grip.classList.add('on');
  document.body.classList.add('dragging');
};
grip.onpointermove = e => {
  if (!grip.classList.contains('on')) return;
  const width = Math.max(180, Math.min(innerWidth * 0.45, e.clientX)) / (Number(menu.style.zoom) || 1);
  menu.style.setProperty('--menu', width + 'px');
};
grip.onpointerup = () => {
  grip.classList.remove('on');
  document.body.classList.remove('dragging');
  keep('menu', Math.round(menu.getBoundingClientRect().width / (Number(menu.style.zoom) || 1)));
};
grip.ondblclick = () => { menu.style.removeProperty('--menu'); keep('menu', ''); };
// A page tells which tab has unsaved changes, and passes on the menu's keys.
addEventListener('message', event => {
  const data = event.data || {};
  if (data.tool && buttons[data.tool]) {
    const st = tabState(data.tool);
    if ('dirty' in data) { st.dirty = !!data.dirty; buttons[data.tool].classList.toggle('dirty', st.dirty); }
    if (data.page) { st.save = data.page.save; st.undo = !!data.page.undo; }
    if (data.history) { st.history = data.history; st.undo = true; }
    if (data.saved) st.said = {...data.saved, at: new Date().toLocaleTimeString([], {hour: '2-digit', minute: '2-digit'})};
    if ('gold' in data) {
      st.gold = data.gold;
      if (data.tool === current) gold();
    } else if (data.tool === current) head();
  }
  if (data.key) keys(data.key);
  // A page opens another tab on something in it.
  if (data.open) show(data.open.tool, data.open.hash);
});
function step(by) {
  const list = TOOLS.map(t => t.name), i = list.indexOf(current);
  show(list[(i + by + list.length) % list.length]);
}
// key: {key, alt, ctrl}. Returns true when it was one of the menu's.
function keys(key) {
  const n = key.key === '0' ? 10 : Number(key.key);
  if (key.alt && n >= 1 && n <= TOOLS.length) { show(TOOLS[n - 1].name); return true; }
  if (key.alt && key.key === 'ArrowDown') { step(1); return true; }
  if (key.alt && key.key === 'ArrowUp') { step(-1); return true; }
  if (key.ctrl && key.key.toLowerCase() === 'k') { if (menu.classList.contains('folded')) fold(false); filter.focus(); filter.select(); return true; }
  if (key.ctrl && key.key.toLowerCase() === 'b') { fold(!menu.classList.contains('folded')); return true; }
  if (key.ctrl && key.key.toLowerCase() === 's') { $('hsave').click(); return true; }
  if (key.ctrl && key.key.toLowerCase() === 'z' && !key.shift) { send({do: 'undo'}); return true; }
  if (key.ctrl && (key.key.toLowerCase() === 'y' || (key.key.toLowerCase() === 'z' && key.shift))) { send({do: 'redo'}); return true; }
  return false;
}
addEventListener('keydown', event => {
  // In the find box, Ctrl+Z is the box's own.
  if (event.target === filter && event.key.toLowerCase() === 'z') return;
  if (keys({key: event.key, alt: event.altKey, ctrl: event.ctrlKey || event.metaKey, shift: event.shiftKey})) event.preventDefault();
});
addEventListener('beforeunload', event => {
  if (Object.values(buttons).some(b => b.classList.contains('dirty'))) event.preventDefault();
});
// #<tab>, or #<tab>#<what to show in it>.
function fromHash() {
  const [, name, inner] = location.hash.match(/^#?([^#]*)#?(.*)$/);
  if (!current || name !== current || inner) show(name, inner);
}
addEventListener('hashchange', fromHash);
sizes();
fromHash();
</script>
"""

TYPES = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
         ".css": "text/css; charset=utf-8", ".png": "image/png", ".json": "application/json"}


class EditorServer(ThreadingHTTPServer):
    """The editors' server. On Windows, reusing an address would let a second one share
    the first's port, and the browser might get the other checkout's pages."""
    allow_reuse_address = os.name != "nt"


def serve(tools: list, port: int, open_page: bool = True, first: str = "") -> None:
    """Serves the tools on 127.0.0.1 (another port if that one is taken) and opens the
    browser, until Ctrl+C. GET serves pages, data and art inside their folders; POST to
    <tool>/save and Tool.posts needs the X-Tool header, which only the page itself sends."""
    by_name = {tool.name: tool for tool in tools}

    class Handler(BaseHTTPRequestHandler):
        # One connection carries many pictures, each sent at once.
        protocol_version = "HTTP/1.1"
        disable_nagle_algorithm = True
        timeout = 120

        def log_message(self, *_args) -> None:
            pass

        def answer(self, body: bytes, kind: str, code: int = 200, tag: str = "") -> None:
            self.send_response(code)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-cache" if tag else "no-store")
            if tag:
                self.send_header("ETag", tag)
            if self.close_connection:
                self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)

        def kept(self, tag: str) -> bool:
            """True, with the answer sent, when the browser already has what tag names."""
            if self.headers.get("If-None-Match") != tag:
                return False
            self.send_response(304)
            self.send_header("ETag", tag)
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            return True

        def picture(self, body: bytes, kind: str) -> None:
            """An answer the browser keeps and asks about again, not for."""
            tag = f'"{hashlib.sha1(body).hexdigest()[:20]}"'
            if not self.kept(tag):
                self.answer(body, kind, tag=tag)

        def disk_file(self, file: Path, kind: str) -> None:
            """A file from disk, read only when it changed since the browser had it."""
            found = file.stat()
            tag = f'"{found.st_mtime_ns:x}-{found.st_size:x}"'
            if not self.kept(tag):
                self.answer(file.read_bytes(), kind, tag=tag)

        def text(self, text: str, code: int = 200) -> None:
            self.answer(text.encode("utf-8"), "text/plain; charset=utf-8", code)

        def own_host(self) -> bool:
            """Whether the page was asked for by this computer's own name: another
            site's name that leads here (DNS rebinding) is refused, with 403 sent."""
            port = self.server.server_address[1]
            if self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}"):
                return True
            self.close_connection = True  # a body is left unread
            self.text("", 403)
            return False

        def do_GET(self) -> None:
            if not self.own_host():
                return
            try:
                self.get()
            except ConnectionError:
                self.close_connection = True  # the browser no longer wants it
            except (Exception, SystemExit) as error:  # pylint: disable=broad-except
                # The page shows why (panels.js); the other tabs go on.
                traceback.print_exc()
                where = traceback.extract_tb(error.__traceback__)[-1]
                words = f"{type(error).__name__}: {error} ({Path(where.filename).name}:{where.lineno})"
                self.answer(json.dumps({"error": words}).encode("utf-8"), TYPES[".json"], 500)

        def get(self) -> None:
            path = self.path.split("?")[0]
            if path == "/":
                if len(tools) == 1:
                    self.send_response(302)
                    self.send_header("Location", f"/{tools[0].name}/")
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                listed = [{"name": tool.name, "title": tool.title, "group": tool.group, "about": tool.about} for tool in tools]
                page = HUB.replace("__TOOLS__", json.dumps(listed)).replace("__WHERE__", json.dumps(where_edited()))
                self.answer(page.encode("utf-8"), TYPES[".html"])
                return
            name, _, rest = path.lstrip("/").partition("/")
            if name == "common" and rest == "ui_texts.json":
                # The windows' words as rewritten (data/ui_texts.json), for the previews.
                texts = read(REPO / "data" / "ui_texts.json").get("texts", {}) if (REPO / "data" / "ui_texts.json").is_file() else {}
                self.answer(json.dumps(texts, ensure_ascii=False).encode("utf-8"), TYPES[".json"])
                return
            if name == "common":
                file = (COMMON / rest).resolve()
                if COMMON.resolve() in file.parents and file.is_file():
                    self.disk_file(file, TYPES.get(file.suffix, "application/octet-stream"))
                else:
                    self.text("", 404)
                return
            tool = by_name.get(name)
            if tool is None:
                self.text("", 404)
            elif rest == "":
                problem = tool.problem()
                if problem:
                    self.answer(f"<!doctype html><meta charset=utf-8><body style='background:#1d1d1d;color:#e8e0c8;"
                                f"font:15px sans-serif;padding:20px'>{problem}".encode("utf-8"), TYPES[".html"])
                else:
                    self.answer(tool.page().encode("utf-8"), TYPES[".html"])
            elif rest == "data" and tool.state:
                self.answer(json.dumps(tool.state(), ensure_ascii=False).encode("utf-8"), TYPES[".json"])
            elif rest.startswith("art/") and rest.endswith(".png"):
                file = (ART / rest[4:]).resolve()
                if ART.resolve() in file.parents and file.is_file():
                    self.disk_file(file, "image/png")
                else:
                    self.text("", 404)
            else:
                found = tool.file(rest) if tool.file else None
                if found and isinstance(found[0], Path):
                    self.disk_file(*found)
                elif found:
                    self.picture(*found)
                else:
                    self.text("", 404)

        def do_POST(self) -> None:
            if not self.own_host():
                return
            name, _, rest = self.path.lstrip("/").partition("/")
            tool = by_name.get(name)
            # Only the page itself may save: another site can't send this header.
            write = tool and (tool.save if rest == "save" else tool.posts.get(rest))
            if not write \
                    or self.headers.get("X-Tool") != (tool.header or tool.name):
                self.close_connection = True  # its body is left unread
                self.text("", 403)
                return
            try:
                body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
                based = body.pop("based", None) if rest == "save" else None
                moved = based is not None and tool.stamps is not None \
                    and any(based.get(key) != value for key, value in tool.stamps().items())
                result = write(body)
            except (ValueError, KeyError, TypeError, AttributeError, IndexError) as error:
                result = [f"The page sent something this tool can't read ({error})."]
            # A list of errors, or a whole answer that has "errors".
            reply = result if isinstance(result, dict) else {"errors": result}
            if not reply["errors"] and moved:
                reply["moved"] = True
            self.answer(json.dumps(reply, ensure_ascii=False).encode("utf-8"), TYPES[".json"])

    try:
        server = EditorServer(("127.0.0.1", port), Handler)
    except OSError:
        server = EditorServer(("127.0.0.1", 0), Handler)
    url = f"http://127.0.0.1:{server.server_address[1]}/"
    if len(tools) == 1:
        url += tools[0].name + "/"
    elif first:
        url += "#" + first
    print(f"{tools[0].title if len(tools) == 1 else 'Editors'}: {url}  (Ctrl+C to stop)")
    if open_page:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
