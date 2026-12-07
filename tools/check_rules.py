#!/usr/bin/env python3
"""Project rule check. Run from the repo root: python tools/check_rules.py

Fails (exit 1) when code breaks a project rule. Exceptions live in
tools/check_rules.allow and need a reason and the user's approval.
"""
import fnmatch
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path.cwd()
GAME_DIRS = ("scripts/", "scenes/", "ui/")
HOMM_EXTS = {".lod", ".snd", ".vid", ".def", ".pcx", ".h3m", ".h3c"}
# .claude/worktrees holds other sessions' copies of the repo, not this one's code.
SKIP_DIRS = {".git", ".godot", "assets/imported", ".claude/worktrees"}


def code_only(line, keep_strings):
    """Drop a GDScript comment; blank string contents unless keep_strings."""
    out, quote = [], None
    for i, ch in enumerate(line):
        if quote:
            if ch == quote and line[i - 1] != "\\":
                quote = None
                out.append(ch)
            else:
                out.append(ch if keep_strings else " ")
        elif ch in "\"'":
            quote = ch
            out.append(ch)
        elif ch == "#":
            break
        else:
            out.append(ch)
    return "".join(out)


# name, regex, extensions, keep_strings, in-scope test, built-in exempt globs, message
RULES = [
    ("no-3d", r"\b[A-Z]\w*3D\b", {".gd", ".tscn", ".tres"}, False,
     lambda p: True, [], "3D class or node. This is a 2D game."),
    ("creature-physics",
     r"\b(CharacterBody2D|RigidBody2D|StaticBody2D|Area2D|CollisionShape2D|move_and_slide)\b",
     {".gd", ".tscn"}, False,
     lambda p: re.search(r"(^|/)creature[^/]*\.(gd|tscn)$|scripts/creature_behaviors/", p) is not None,
     [], "Creatures have no physics bodies. Use SpatialGrid."),
    ("asset-path",
     r"res://assets|\.(png|webp|jpg|jpeg|ogg|wav|mp3)\b",
     {".gd"}, True, lambda p: p.startswith(GAME_DIRS),
     ["scripts/autoload/asset_db.gd", "scripts/autoload/audio_db.gd"],
     "Hardcoded asset path. Go through AssetDB or AudioDB."),
    ("scene-texture", r'ext_resource[^\n]*type="(Texture2D|CompressedTexture2D|AudioStream\w*)"',
     {".tscn", ".tres"}, True, lambda p: p.startswith(GAME_DIRS), [],
     "Texture or audio set in a scene or resource. Load it through AssetDB or AudioDB."),
    ("wall-clock",
     r"\b(Time\.get_ticks_(msec|usec)|Time\.get_unix_time_from_system|OS\.get_ticks_(msec|usec))\b",
     {".gd"}, False, lambda p: p.startswith(GAME_DIRS),
     ["scripts/autoload/game_clock.gd", "scripts/autoload/save_data.gd",
      "scripts/autoload/debug_overlay.gd", "scripts/autoload/debug_console.gd"],
     "Wall-clock time. Use GameClock."),
    ("global-random",
     r"(?<![\w.])(randf|randi|randf_range|randi_range|randomize|rand_range)\(|RandomNumberGenerator\.new|\.shuffle\(|\.pick_random\(",
     {".gd"}, False, lambda p: p.startswith(GAME_DIRS), ["scripts/autoload/rng.gd"],
     "Unseeded randomness. Use Rng."),
    ("raw-input",
     r"\b(is_key_pressed|InputEventKey|keycode|physical_keycode|get_joy_axis|is_joy_button_pressed)\b|\bKEY_[A-Z0-9_]+\b",
     {".gd"}, False, lambda p: p.startswith(GAME_DIRS), [],
     "Raw key or joypad read. Use Input Map actions."),
    ("network",
     r"\b(HTTPRequest|HTTPClient|WebSocketPeer|ENetMultiplayerPeer|UDPServer|PacketPeerUDP|StreamPeerTCP|TCPServer)\b",
     {".gd", ".tscn"}, False, lambda p: p.startswith(GAME_DIRS), ["scripts/update_check.gd"],
     "Network access. Only UpdateCheck goes online, after the player allows it."),
    ("raw-ui",
     r'type="(Button|CheckBox|CheckButton|OptionButton|MenuButton|AcceptDialog|ConfirmationDialog|PopupMenu|PopupPanel|Window)"|\b(Button|AcceptDialog|ConfirmationDialog)\.new\(',
     {".gd", ".tscn"}, True, lambda p: p.startswith(("scripts/", "scenes/", "ui/")),
     ["ui/components/*"], "Raw default control. Use the UIKit components."),
    ("homm-internal-names", r"H3sprite|H3bitmap|Heroes3\.snd|\bVIDEO\.VID\b",
     {".gd", ".tscn", ".tres", ".json"}, True,
     lambda p: p.startswith(GAME_DIRS + ("data/",)) and not p.startswith("data/schemas/"),
     [], "HoMM3 internal file name. Only tools/importer may know these."),
]


def load_allow():
    entries, errors = [], []
    path = ROOT / "tools" / "check_rules.allow"
    if not path.exists():
        return entries, errors
    for n, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        body, _, reason = line.partition("#")
        parts = body.split()
        if len(parts) != 2 or not reason.strip():
            errors.append(f"tools/check_rules.allow:{n}: needs 'rule glob  # reason'")
            continue
        entries.append((parts[0], parts[1]))
    return entries, errors


def files():
    for p in sorted(ROOT.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT).as_posix()
        if any(rel == d or rel.startswith(d + "/") for d in SKIP_DIRS):
            continue
        yield p, rel


def main():
    if "--list-rules" in sys.argv:
        for name, *_rest in RULES:
            print(name)
        print("homm-files\ngitignore")
        return 0
    allow, problems = load_allow()
    found = []

    def allowed(rule, rel, builtin):
        return any(fnmatch.fnmatch(rel, g) for g in builtin) or any(
            r == rule and fnmatch.fnmatch(rel, g) for r, g in allow)

    for p, rel in files():
        ext = p.suffix.lower()
        if ext in HOMM_EXTS:
            found.append(f"{rel}: [homm-files] HoMM3 game file in the repo. Never commit these.")
        if ext not in {".gd", ".tscn", ".tres", ".json"}:
            continue
        try:
            lines = p.read_text(encoding="utf-8").splitlines()
        except UnicodeDecodeError:
            continue
        for name, rx, exts, keep, scope, exempt, msg in RULES:
            if ext not in exts or not scope(rel) or allowed(name, rel, exempt):
                continue
            pat = re.compile(rx)
            for n, line in enumerate(lines, 1):
                text = code_only(line, keep) if ext == ".gd" else line
                if pat.search(text):
                    found.append(f"{rel}:{n}: [{name}] {msg}")

    gi = ROOT / ".gitignore"
    if not gi.exists() or "assets/imported" not in gi.read_text(encoding="utf-8"):
        found.append(".gitignore: [gitignore] must list assets/imported/")
    try:
        tracked = subprocess.run(["git", "ls-files", "assets/imported"], capture_output=True,
                                 text=True, cwd=ROOT).stdout.split()
        for t in tracked:
            found.append(f"{t}: [homm-files] tracked file under assets/imported/.")
    except OSError:
        pass

    for line in problems + found:
        print(line)
    if problems or found:
        print(f"\n{len(problems) + len(found)} problem(s). Fix the code. Do not edit this script, "
              "the allow list or the hook without the user's approval.")
        return 1
    print("check_rules: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
