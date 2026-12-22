"""Lays two runs of tools\\ui-shots.ps1 side by side, picture by picture.

    python tools/compare_shots.py <before> <after> [--out <folder>] [--all]
            [--only <part of a name> ...] [--whole] [--scale 2] [--margin 40]

<before> and <after> are folders of pictures, or the names given to
tools\\ui-shots.ps1 (looked for in %TEMP%\\h3-ui-shots). For every picture that
differs a sheet is written, BEFORE on the left and AFTER on the right, cut to
the part that changed (--whole keeps the whole picture, --margin is how much is
kept round the change). Pictures that are the same are only counted (--all
writes their sheets too), and those on one side only are listed. The sheets go
to <after>\\compare-<before> unless --out says otherwise; like the pictures
they show HoMM3's art and stay out of the project.

Needs Pillow (pip install pillow).
"""

import argparse
import os
import sys
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw
except ImportError:
    sys.exit("compare_shots needs Pillow: pip install pillow")

BACK = (24, 24, 24)
BEFORE_INK = (255, 200, 80)
AFTER_INK = (120, 230, 120)
HEAD = 20
GAP = 10
# A change over more of the picture than this is shown whole.
WHOLE_SHARE = 0.6
# Colour steps a pixel may differ by in each channel and still count as the same.
SAME_WITHIN = 8


def folder(name):
    """The folder a name stands for: itself, or the one tools\\ui-shots.ps1 made."""
    path = Path(name)
    if path.is_dir():
        return path
    kept = Path(os.environ.get("TEMP", ".")) / "h3-ui-shots" / name
    if kept.is_dir():
        return kept
    sys.exit(f"compare_shots: no folder '{name}', and none of that name in {kept.parent}")


def changed_box(before, after):
    """The box round the pixels that differ, None if none do; the whole picture if the sizes differ."""
    if before.size != after.size:
        return (0, 0, max(before.width, after.width), max(before.height, after.height))
    # The channel that changed most: as grey, a clear change of blue alone would count as the same.
    red, green, blue = ImageChops.difference(before.convert("RGB"), after.convert("RGB")).split()
    difference = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    return difference.point(lambda step: 255 if step > SAME_WITHIN else 0).getbbox()


def cut(box, size, margin, whole):
    """The part of a picture of that size to show for a change in box."""
    if whole or box is None:
        return (0, 0) + size
    grown = (max(box[0] - margin, 0), max(box[1] - margin, 0), min(box[2] + margin, size[0]), min(box[3] + margin, size[1]))
    if (grown[2] - grown[0]) * (grown[3] - grown[1]) > WHOLE_SHARE * size[0] * size[1]:
        return (0, 0) + size
    return grown


def sheet(name, before, after, box, scale):
    """BEFORE and AFTER side by side under their headings, each cut to box where it reaches."""
    sides = []
    for picture in (before, after):
        part = picture.crop((box[0], box[1], min(box[2], picture.width), min(box[3], picture.height)))
        if scale != 1:
            part = part.resize((part.width * scale, part.height * scale), Image.NEAREST)
        sides.append(part)
    width = max(sides[0].width, 160)
    result = Image.new("RGB", (GAP * 3 + width + max(sides[1].width, 160), HEAD + GAP + max(side.height for side in sides)), BACK)
    draw = ImageDraw.Draw(result)
    draw.text((GAP, 4), f"BEFORE  -  {name}", fill=BEFORE_INK)
    draw.text((GAP * 2 + width, 4), "AFTER", fill=AFTER_INK)
    result.paste(sides[0], (GAP, HEAD))
    result.paste(sides[1], (GAP * 2 + width, HEAD))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("before")
    parser.add_argument("after")
    parser.add_argument("--out")
    parser.add_argument("--all", action="store_true", help="sheets for unchanged pictures too")
    parser.add_argument("--only", nargs="*", default=[], help="only pictures with one of these in their name")
    parser.add_argument("--whole", action="store_true", help="never cut to the change")
    parser.add_argument("--scale", type=int, default=1)
    parser.add_argument("--margin", type=int, default=40)
    args = parser.parse_args()

    before_folder, after_folder = folder(args.before), folder(args.after)
    out = Path(args.out) if args.out else after_folder / f"compare-{before_folder.name}"
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("*.png"):
        old.unlink()

    def names(side):
        return {path.stem for path in side.glob("*.png") if not args.only or any(part in path.stem for part in args.only)}

    before_names, after_names = names(before_folder), names(after_folder)
    same = 0
    for name in sorted(before_names & after_names):
        before = Image.open(before_folder / f"{name}.png").convert("RGB")
        after = Image.open(after_folder / f"{name}.png").convert("RGB")
        box = changed_box(before, after)
        if box is None:
            same += 1
            if not args.all:
                continue
        size = (max(before.width, after.width), max(before.height, after.height))
        shown = cut(box, size, args.margin, args.whole)
        sheet(name, before, after, shown, args.scale).save(out / f"{name}.png")
        if box is not None:
            print(f"changed  {name}  at {box[0]},{box[1]} to {box[2]},{box[3]}")
    for name in sorted(before_names - after_names):
        print(f"only before  {name}")
    for name in sorted(after_names - before_names):
        print(f"only after   {name}")
    changed = len(before_names & after_names) - same
    print(f"compare_shots: {changed} changed, {same} the same; sheets in {out}")


if __name__ == "__main__":
    main()
