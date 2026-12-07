"""Checks that every name in docs/SHARED-NAMES.md still exists in the code or data.

Run from the repo root: python tools/check_names.py
The pre-commit hook runs it after tools/check_rules.py.

Each `backticked` span below the doc's first **heading** is checked:
  - a span holding "<" (a pattern such as sfx/<place id>) is skipped
  - a file or folder path must exist
  - otherwise every word in it must appear somewhere in the game's scripts,
    scenes, data or the importer
A name that is gone is either stale (take it out of the doc, with the maintainer's
approval) or was renamed without updating the doc.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOC = "docs/SHARED-NAMES.md"
SEARCH = ["scripts", "ui", "scenes", "data", "tools/importer", "tools/validate_data.gd", "test/smoke.gd", "project.godot"]
KINDS = (".gd", ".json", ".py", ".tscn", ".tres", ".godot")
PATH_STARTS = ("scripts/", "ui/", "scenes/", "data/", "tools/", "test/", "docs/", "addons/")
WORD = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")


def known_words():
    """Every word in the code, data and tests that SEARCH names."""
    words = set()
    for entry in SEARCH:
        full = os.path.join(ROOT, entry)
        files = [full] if os.path.isfile(full) else [
            os.path.join(folder, name)
            for folder, _, names in os.walk(full) for name in names if name.endswith(KINDS)]
        for path in files:
            with open(path, encoding="utf-8", errors="replace") as handle:
                words.update(WORD.findall(handle.read()))
    return words


def main():
    """Checks each backticked name after the doc's first heading; returns 1 if any is gone."""
    words = known_words()
    problems = []
    with open(os.path.join(ROOT, DOC), encoding="utf-8") as handle:
        started = False
        for number, line in enumerate(handle, 1):
            started = started or line.startswith("**")
            if not started:
                continue
            for span in re.findall(r"`([^`]+)`", line):
                if "<" in span:
                    continue
                if span.startswith(PATH_STARTS):
                    if not os.path.exists(os.path.join(ROOT, span)):
                        problems.append((number, span, "no such file or folder"))
                    continue
                for word in WORD.findall(span):
                    if word not in words:
                        problems.append((number, word, "not found in code or data"))
    for number, name, why in problems:
        print("%s:%d: `%s` %s" % (DOC, number, name, why))
    if problems:
        print("check_names: %d name(s) gone. Fix the doc or the code (signals, autoloads, save fields and data keys need the maintainer's approval)." % len(problems))
        return 1
    print("check_names: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
