"""Finds what looks wrong in a kitbashed siege castle, for import_assets.py's faults.

Four kinds, each with the battlefield box it lies in:

- gap: ground shut in between the castle's pieces, such as grass between a wall
  and its moat. The courtyard and the ground outside are not shut in.
- straight cut: the edge of a flat piece running dead level or upright, as a
  pasted box's edge does and drawn stones don't.
- copy: a part of the flat pieces seen again close by.
- mirror: a part of them seen again turned left to right close by. The castle's
  own mirror image across mirror_x doesn't count.

It points at places to look at; whether they show is for the eye. HoMM3's own
pictures have a few too. Standard library only.
"""
from collections import namedtuple

from images import Image
from siege_preview import compose

Fault = namedtuple("Fault", "kind box size note")  # box x, y, w, h; size is what the list is sorted by

BLOCK = 8  # the side of the squares compared to find copies
LEAST_COLORS = 12  # a square with fewer colors, such as plain tar, is no pattern
NOTHING = (255, 0, 255)  # a background color the art doesn't use


def _mask(image):
    """1 where something is drawn, row by row."""
    pixels, empty = image.pixels, bytes((*NOTHING, 255))
    return bytearray(pixels[i:i + 4] != empty for i in range(0, len(pixels), 4))


def _box(places, x0, y0, side=1):
    xs, ys = [x for x, _ in places], [y for _, y in places]
    return (min(xs) + x0, min(ys) + y0, max(xs) - min(xs) + side, max(ys) - min(ys) + side)


def gaps(drawn, width, height, x0, y0, least):
    """Shut-in ground of at least so many pixels, the largest region (the courtyard) left out."""
    seen, found = bytearray(drawn), []
    for first in range(width * height):
        if seen[first]:
            continue
        seen[first] = 1
        region, open_side = [first], False
        for i in region:  # grows as it is read
            x, y = i % width, i // width
            if x in (0, width - 1) or y in (0, height - 1):
                open_side = True
            for ok, j in ((x > 0, i - 1), (x < width - 1, i + 1), (y > 0, i - width), (y < height - 1, i + width)):
                if ok and not seen[j]:
                    seen[j] = 1
                    region.append(j)
        if not open_side:
            found.append(region)
    found.sort(key=len, reverse=True)
    return [Fault("gap", _box([(i % width, i // width) for i in region], x0, y0), len(region),
                  f"{len(region)} px of ground") for region in found[1:] if len(region) >= least]


def straight_cuts(flat, whole, width, height, x0, y0, least):
    """Level and upright runs of the flat pieces' outer edge, where the ground beyond shows."""
    found = []

    def runs(lines, length, is_edge, box):
        for line in range(1, lines - 1):
            start = None
            for at in range(length + 1):
                edge = at < length and is_edge(line, at)
                if edge and start is None:
                    start = at
                elif not edge and start is not None:
                    if at - start >= least:
                        found.append(Fault("straight cut", box(line, start, at - start), at - start, f"{at - start} px long"))
                    start = None

    for step in (-1, 1):
        runs(height, width, lambda y, x: flat[y * width + x] and not whole[(y + step) * width + x],
             lambda y, x, n: (x + x0, y + y0, n, 1))
        runs(width, height, lambda x, y: flat[y * width + x] and not whole[y * width + x + step],
             lambda x, y, n: (x + x0, y + y0, 1, n))
    return found


def copies(image, shown, x0, y0, mirror_x, near, least):
    """Parts of the picture seen again within near pixels, as they are or turned left to right."""
    width, height, pixels = image.width, image.height, image.pixels
    places = {}

    def square(x, y, turned):
        rows = []
        for row in range(y, y + BLOCK):
            line = bytes(pixels[(row * width + x) * 4:(row * width + x + BLOCK) * 4])
            rows.append(b"".join(line[i:i + 4] for i in range(BLOCK * 4 - 4, -1, -4)) if turned else line)
        return b"".join(rows)

    def full(x, y):
        return all(shown[(y + dy) * width + x] and shown[(y + dy) * width + x + BLOCK - 1] for dy in (0, BLOCK - 1))

    for y in range(height - BLOCK + 1):
        for x in range(width - BLOCK + 1):
            if full(x, y):
                places.setdefault(square(x, y, False), []).append((x, y))
    groups = {}
    for y in range(0, height - BLOCK + 1, BLOCK // 2):
        for x in range(0, width - BLOCK + 1, BLOCK // 2):
            if not full(x, y):
                continue
            plain = square(x, y, False)
            if len({plain[i:i + 4] for i in range(0, len(plain), 4)}) < LEAST_COLORS:
                continue
            for ox, oy in places.get(plain, ()):
                if (ox > x or (ox == x and oy > y)) and ox - x <= near and abs(oy - y) <= near:
                    groups.setdefault(("copy", ox - x, oy - y), []).append((x, y))
            for ox, oy in places.get(square(x, y, True), ()):
                middle = ox + x + BLOCK + 2 * x0  # twice the line it is mirrored across
                if ox >= x and ox - x <= near and abs(oy - y) <= near and middle != 2 * mirror_x:
                    groups.setdefault(("mirror", middle, oy - y), []).append((x, y))
    found = []
    for (kind, across, down), squares in groups.items():
        size = len(squares) * (BLOCK // 2) ** 2
        if size >= least:
            note = f"about {size} px, seen again {across} across, {down} down" if kind == "copy" \
                else f"about {size} px, turned about x {across / 2:g}"
            found.append(Fault(kind, _box(squares, x0, y0, BLOCK), size, note))
    return found


def find_faults(rules, pictures, state="intact", near=130, least_gap=6, least_cut=14, least_copy=400):
    """A castle's faults, each kind's worst first."""
    pieces = [piece for piece in rules["pieces"] if not piece.get("bridge")]
    frame = rules["frame"]
    box = [frame[0] - 160, frame[1] - 40, frame[2] + 320, frame[3] + 180]
    whole = compose({**rules, "pieces": pieces}, pictures, state=state, box=box, background=NOTHING)
    flat = compose({**rules, "pieces": [p for p in pieces if p.get("flat")]}, pictures, box=box, background=NOTHING)
    width, height = whole.width, whole.height
    drawn, on_ground = _mask(whole), _mask(flat)
    shown = bytearray(on_ground[i] and whole.pixels[i * 4:i * 4 + 4] == flat.pixels[i * 4:i * 4 + 4]
                      for i in range(width * height))
    found = (gaps(drawn, width, height, box[0], box[1], least_gap)
             + straight_cuts(shown, drawn, width, height, box[0], box[1], least_cut)
             + copies(flat, shown, box[0], box[1], rules["mirror_x"], near, least_copy))
    kinds = ["gap", "straight cut", "copy", "mirror"]
    return sorted(found, key=lambda fault: (kinds.index(fault.kind), -fault.size))


def marked(image, faults, x0, y0):
    """The picture with a frame round each fault, a color per kind."""
    colors = {"gap": (255, 60, 220), "straight cut": (255, 230, 0), "copy": (0, 230, 255), "mirror": (80, 255, 80)}
    out = Image(image.width, image.height, bytearray(image.pixels))
    for fault in faults:
        left, top = fault.box[0] - x0 - 2, fault.box[1] - y0 - 2
        right, bottom = left + fault.box[2] + 3, top + fault.box[3] + 3
        edge = [(x, y) for x in range(left, right + 1) for y in (top, bottom)]
        edge += [(x, y) for y in range(top, bottom + 1) for x in (left, right)]
        for x, y in edge:
            if 0 <= x < out.width and 0 <= y < out.height:
                out.pixels[(y * out.width + x) * 4:(y * out.width + x + 1) * 4] = bytes((*colors[fault.kind], 255))
    return out
