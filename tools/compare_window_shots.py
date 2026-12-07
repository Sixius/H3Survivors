"""Which text moved between two runs of tools/window_shots.gd.

    python tools/compare_window_shots.py <before folder> <after folder>

Labels are matched by window, text and left edge. A label's text is centred in
its box, so the move is that of the box's middle, in screen pixels of the
saved pictures: positive is up. Only moves of half a pixel or more are listed.
"""

import collections
import re
import sys
from pathlib import Path

LINE = re.compile(r"^(.*?) \| (.*) \| at (-?\d+),(-?\d+) size (\d+)x(\d+) \| font needs (\d+)$")


def read(folder):
    """A run's labels by window, each as (text, left edge, middle height)."""
    windows = collections.defaultdict(list)
    for line in (Path(folder) / "labels.txt").read_text(encoding="utf-8").splitlines():
        match = LINE.match(line)
        if match:
            window, text, x, y, _, h, _ = match.groups()
            windows[window].append((text, int(x), int(y) + int(h) / 2))
    return windows


def main(before_folder, after_folder):
    """Prints, window by window, which labels moved up or down and by how much."""
    before, after = read(before_folder), read(after_folder)
    for window in after:
        left = list(before.get(window, []))
        moves = collections.defaultdict(list)
        for text, x, middle in after[window]:
            same = [old for old in left if old[0] == text and old[1] == x]
            if not same:
                continue
            old = min(same, key=lambda o: abs(o[2] - middle))
            left.remove(old)
            up = old[2] - middle
            if abs(up) >= 0.5:
                moves[round(up, 1)].append(text or "(empty)")
        if moves:
            print(window)
            for up in sorted(moves):
                names = ", ".join(moves[up][:6]) + (" ..." if len(moves[up]) > 6 else "")
                print(f"  {'up' if up > 0 else 'down'} {abs(up)}: {len(moves[up])} - {names}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
