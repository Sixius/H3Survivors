"""The kitbash step "bend": a siege castle's side moat run on round the bottom
corner and along the closing wall, out of its own pixels.

HoMM3 draws the moat only down the castle's front. Its outer edge, smoothed, is
a path; a pixel lies some way along that path (u) and some way in from it (v).
The new stretch has a path of its own: on down the slope, round a circle's arc,
then level. Each of its pixels takes the pixel at the same v of some stretch of
the old moat, so the moat turns with its path and nothing is drawn or mixed.

The stretches are laid one after another, each overlapping the one before. In
the overlap the two are parted along the cut where they differ least, and the
next stretch is the one with the cheapest cut that was not used just before.
The last one is cut to the mirror image of the first corner, so the bottom
itself needs no mirroring.

All points and lengths are battlefield pixels (siege.json's). Standard library
only; the same recipe always gives the same picture.
"""
import json
import math

from images import Image

_CLEAR = b"\0\0\0\0"
_made = {}  # the last recipes' castles, as a moat, its bank and their bottoms share one


class Bend:
    """One castle's moat and bank bent round its west corner and on to the east one."""

    def __init__(self, rules, source, mirror_x):
        self.rules = rules
        self.mirror_x = mirror_x
        self.layers = [(source(name), at[0], at[1]) for name, at in rules["layers"]]
        self.out, self.wide = -rules["outside"], rules["width"]
        self.overlap = rules.get("overlap", 36)
        self.fill = rules.get("fill", [])
        self.fill_from = rules.get("fill_from", self.wide // 2)
        self._trace()
        self._lay_path()
        self._choose()

    # The old moat.

    def _pixel(self, layer, x, y):
        picture, left, top = self.layers[layer]
        x, y = x - left, y - top
        if 0 <= x < picture.width and 0 <= y < picture.height:
            at = (y * picture.width + x) * 4
            return bytes(picture.pixels[at:at + 4])
        return _CLEAR

    def _seen(self, x, y):
        """What shows at a point: the last layer drawn there."""
        for layer in range(len(self.layers) - 1, -1, -1):
            pixel = self._pixel(layer, x, y)
            if pixel[3]:
                return pixel
        return _CLEAR

    def _trace(self):
        """The old moat's outer edge, smoothed, as a point and an inward direction per pixel of its length."""
        first, last = self.rules["rows"]
        edge = []
        for y in range(first, last):
            lefts = []
            for layer in self.rules.get("edge", range(len(self.layers))):
                picture, left, top = self.layers[layer]
                if 0 <= y - top < picture.height:
                    row = (y - top) * picture.width * 4
                    alphas = bytes(picture.pixels[row + 3:row + picture.width * 4:4])
                    start = len(alphas) - len(alphas.lstrip(b"\0"))
                    if start < len(alphas):
                        lefts.append(left + start)
            edge.append(min(lefts) if lefts else edge[-1])
        reach = self.rules.get("smooth", 70)
        # Beyond its ends the edge goes on turned about them, so the slope is kept.
        long = ([2 * edge[0] - x for x in edge[reach:0:-1]] + edge
                + [2 * edge[-1] - x for x in edge[-2:-reach - 2:-1]])
        smooth = [sum(long[i:i + 2 * reach + 1]) / (2 * reach + 1) for i in range(len(edge))]
        self.path, self.rows_at = [], {}
        along = 0.0
        for i in range(len(smooth) - 1):
            step = math.hypot(smooth[i + 1] - smooth[i], 1)
            self.rows_at[first + i] = len(self.path)
            while len(self.path) < along + step:
                part = (len(self.path) - along) / step
                dx, dy = (smooth[i + 1] - smooth[i]) / step, 1 / step
                self.path.append((smooth[i] + dx * part * step, first + i + part, dy, -dx))
            along += step

    def _old(self, along, into):
        """The battlefield pixel at a place on the old moat."""
        whole = min(max(int(along), 0), len(self.path) - 2)
        part = along - whole
        x0, y0, nx, ny = self.path[whole]
        x1, y1, _, _ = self.path[whole + 1]
        return round(x0 + (x1 - x0) * part + nx * into), round(y0 + (y1 - y0) * part + ny * into)

    # The new path.

    def _lay_path(self):
        rules = self.rules
        self.start = self.path[self.rows_at[rules["join"]]]
        x, y, nx, ny = self.start
        self.dx, self.dy = -ny, nx
        bottom, radius = rules["bottom"], rules["bend"]
        turn = math.acos(self.dx)
        slope = (bottom - y) / self.dy
        tangent = radius * math.tan(turn / 2)
        self.line = slope - tangent
        if self.line < self.overlap:
            raise ValueError(f"bend: the slope is {self.line:.0f} px long before the bend, less than the overlap")
        self.arc = radius * turn
        self.level_x = x + self.dx * slope + tangent
        self.middle = (self.level_x, bottom - radius)
        self.turn = turn

    def place(self, x, y):
        """(u, v) of a battlefield point on the new path, u from the join."""
        px, py = x - self.start[0], y - self.start[1]
        along, into = px * self.dx + py * self.dy, px * self.start[2] + py * self.start[3]
        past = x - self.level_x
        level = self.rules["bottom"] - y
        if along < self.line and (past < 0 or into <= level):
            return along, into
        if past >= 0:
            return self.line + self.arc + past, level
        cx, cy = x - self.middle[0], y - self.middle[1]
        angle = math.atan2(-cx, cy)  # 0 straight below the arc's middle, growing to the west
        return self.line + self.turn_length(angle), self.rules["bend"] - math.hypot(cx, cy)

    def turn_length(self, angle):
        """How far round the arc a direction from its middle lies."""
        return self.rules["bend"] * (self.turn - angle)

    def _point(self, along, into):
        """The battlefield point at a place on the new path."""
        if along < self.line:
            return (self.start[0] + self.dx * along + self.start[2] * into,
                    self.start[1] + self.dy * along + self.start[3] * into)
        if along < self.line + self.arc:
            angle = self.turn - (along - self.line) / self.rules["bend"]
            far = self.rules["bend"] - into
            return self.middle[0] - math.sin(angle) * far, self.middle[1] + math.cos(angle) * far
        return self.level_x + along - self.line - self.arc, self.rules["bottom"] - into

    # The stretches laid along it.

    def _cut(self, before, after):
        """The cut from the outer edge to the inner one along which two overlapping
        strips (columns by v, then u) differ least: (mean cost, first u of after per v)."""
        costs = []
        for a_row, b_row in zip(before, after):
            row = []
            for a, b in zip(a_row, b_row):
                if a == b:
                    row.append(0)
                elif a[3] and b[3]:
                    row.append(abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2]))
                else:
                    row.append(600)
            costs.append(row)
        size = len(costs[0])
        total, ways = costs[0], []
        for row in costs[1:]:
            now, way = [], []
            for u in range(size):
                best, best_u = total[u], u
                if u and total[u - 1] < best:
                    best, best_u = total[u - 1], u - 1
                if u + 1 < size and total[u + 1] < best:
                    best, best_u = total[u + 1], u + 1
                now.append(best + row[u])
                way.append(best_u)
            total = now
            ways.append(way)
        u = min(range(size), key=total.__getitem__)
        cost, cut = total[u] / len(costs), [u]
        for way in reversed(ways):
            u = way[u]
            cut.append(u)
        return cost, cut[::-1]

    def _strip(self, pixel_at, start):
        """The overlap's pixels, by v, then u."""
        return [[pixel_at(start + u, v) for u in range(self.overlap)] for v in range(self.out, self.wide)]

    def _choose(self):
        overlap, length = self.overlap, self.rules.get("piece", 190)
        looks = {}

        def look(along, into):
            if (along, into) not in looks:
                looks[along, into] = self._seen(*self._old(along, into))
            return looks[along, into]

        def original(along, into):
            x, y = self._point(along, into)
            return self._seen(round(x), round(y))

        ranges = [(self.rows_at[first], self.rows_at[last]) for first, last in self.rules["from"]]
        starts = [o for first, last in ranges for o in range(first, last - overlap - 60, 6)]
        ends = {o: min(length, last - o) for first, last in ranges
                for o in range(first, last - overlap - 60, 6)}
        self.pieces = []  # (u where its overlap begins, where on the old path, cut)
        # The west corner first, to a little past the seam with the bottom's own picture.
        self.seam = self.line + self.arc + self.rules["seam_x"] - self.level_x
        whole = 2 * (self.line + self.arc + self.mirror_x - self.level_x)
        self.end = whole - self.seam - overlap
        at, before = 0, original
        self.corner_pieces = None
        while at < self.end:
            if self.corner_pieces is None and at > self.seam + overlap:
                self.corner_pieces = len(self.pieces)
            old = self._strip(before, at)
            best = None
            for start in starts:
                again = sum(max(0.0, 1 - abs(start - used) / length) / (1 + 0.5 * back)
                            for back, (_, used, _) in enumerate(reversed(self.pieces)))
                if best is not None and again * 200 >= best[0]:
                    continue
                cost, cut = self._cut(old, self._strip(lambda u, v, s=start: look(s + u - at, v), at))
                cost += again * 200
                if best is None or cost < best[0]:
                    best = (cost, start, cut)
            _, start, cut = best
            self.pieces.append((at, start, cut))
            before = lambda u, v, s=start, a=at: look(int(s + u - a), v)
            at += ends[start] - overlap
        if self.corner_pieces is None:
            self.corner_pieces = len(self.pieces)
        # The east corner is the west one's mirror image: one more cut to it.
        self.end = int(self.end)
        last = next(p for p in reversed(self.pieces) if p[0] <= self.end)
        mirrored = lambda u, v: self._look_new(whole - u, v, look)
        _, cut = self._cut(self._strip(lambda u, v: look(int(last[1] + u - last[0]), v), self.end),
                           self._strip(mirrored, self.end))
        self.end_cut = cut

    def _piece_at(self, along, into):
        """The stretch that covers a place on the new path, or None where the old moat stays."""
        row = min(max(round(into) - self.out, 0), self.wide - self.out - 1)
        for at, start, cut in reversed(self.pieces):
            if along >= at + cut[row]:
                return at, start
        return None

    def _look_new(self, along, into, look):
        piece = self._piece_at(along, into)
        return look(int(piece[1] + along - piece[0]), into) if piece else _CLEAR

    def pixel(self, layer, x, y):
        """(a layer's pixel at a battlefield point of the new castle, whether it is new)."""
        along, into = self.place(x, y)
        row = min(max(round(into) - self.out, 0), self.wide - self.out - 1)
        if along >= self.end + self.end_cut[row]:
            return self.pixel(layer, 2 * self.mirror_x - 1 - x, y)
        piece = self._piece_at(along, into)
        if piece is None:
            return self._pixel(layer, x, y), False
        inner = self.rules.get("inner")
        if inner:
            straight = self._straight_on(inner, layer, x, y)
            if straight is not None:
                return straight, True
        if not self.out <= into < self.wide:
            return _CLEAR, True
        old = self._old(piece[1] + along - piece[0], into)
        if self._seen(*old)[3] and not (inner and into >= inner["from"] and self._pixel(1, *old)[3]):
            return self._pixel(layer, *old), True
        if into >= self.fill_from:  # ground between the moat and the wall: the moat itself, from further out
            for further in self.fill:
                filled = self._pixel(0, *self._old(piece[1] + along - piece[0], into - further))
                if filled[3]:
                    return filled if layer == 0 else _CLEAR, True
        return _CLEAR, True


    def _straight_on(self, inner, layer, x, y):
        """The inner bank's rocks run on down the slope at the wall's foot, instead of
        turning with the moat: a layer's pixel there, clear behind them, or None where
        the moat goes on (outside them, and beyond the point they end at)."""
        if x >= inner["until"][0] or y >= inner["until"][1]:
            return None
        while y >= inner["last_row"]:
            x, y = x - inner["step"][0], y - inner["step"][1]
        edge_x, _, across, _ = self.path[self.rows_at[y]]
        first = math.ceil(edge_x + inner["from"] / across)
        if x < first:
            return None
        if self._pixel(1, x, y)[3]:
            return self._pixel(layer, x, y)
        # A hole between rocks lets the moat through; what lies past the last rock is ground.
        before = any(self._pixel(1, at, y)[3] for at in range(first, x))
        return _CLEAR if before and not any(self._pixel(1, at, y)[3] for at in range(x, x + 40)) else None


def bend(out, step, source, retexture):
    """Kitbash step (see the module's text): fills the canvas, whose top left corner
    is the battlefield point "corner", with one layer of the bent moat."""
    rules = {key: value for key, value in step.items() if key not in ("do", "layer", "corner", "part")}
    key = json.dumps(rules, sort_keys=True)
    pictures = tuple(source(name) for name, _ in rules["layers"])
    kept = _made.get(key)
    if kept is None or any(a is not b for a, b in zip(kept[0], pictures)):
        for old in list(_made)[:-1]:
            del _made[old]
        kept = _made[key] = (pictures, Bend(rules, source, rules["mirror_x"]))
    shape = kept[1]
    left, top = step["corner"]
    seam, mirror_x = rules["seam_x"], rules["mirror_x"]
    first, last = {"side": (left, seam), "bottom": (seam, 2 * mirror_x - seam),
                   "all": (left, left + out.width)}[step["part"]]
    fresh = Image(out.width, out.height)
    for y in range(out.height):
        for x in range(max(0, first - left), min(out.width, last - left)):
            pixel, new = shape.pixel(step["layer"], left + x, top + y)
            if pixel[3]:
                (fresh if new else out).pixels[(y * out.width + x) * 4:(y * out.width + x + 1) * 4] = pixel
    water = rules.get("water")
    if water and step["layer"] == 0:
        _level(fresh, water, source, retexture, left, top, rules)
    out.paste(fresh, 0, 0)


def _level(fresh, water, source, retexture, left, top, rules):
    """Refills turned water from unturned patches, so its ripples stay level. The
    patches are counted from one battlefield point, so the side's picture and the
    bottom's match; the bottom fades into the east side's mirrored water at its end."""
    x0, y0 = water["from"]
    settings = {"source": rules["layers"][0][0], "boxes": water["boxes"], "blend": water["blend"]}
    area = [x0 - left, y0 - top, left + fresh.width - x0, top + fresh.height - y0]
    mirror_x, fade, seam = rules["mirror_x"], water["blend"], rules["seam_x"]
    east = 2 * mirror_x - seam

    def refill(image, area):
        """Row after row of patches, each row beginning further on in the list."""
        boxes, tall = settings["boxes"], settings["boxes"][0][3]
        for row, y in enumerate(range(area[1], area[1] + area[3], tall)):
            turn = row * water["row_step"] % len(boxes)
            retexture(image, {**settings, "boxes": boxes[turn:] + boxes[:turn],
                              "area": [area[0], y, area[2], min(tall, area[1] + area[3] - y)]}, source)

    refill(fresh, area)
    if left + fresh.width < east:
        return
    # The mirrored water, as it runs on from the east side into the bottom's end.
    whole = Image(seam + fade - x0, fresh.height, bytearray(b"\1\1\1\xff" * ((seam + fade - x0) * fresh.height)))
    refill(whole, [0, y0 - top, whole.width, area[3]])
    for x in range(east - fade, east):
        share = (x - (east - fade) + 0.5) / fade
        for y in range(fresh.height):
            at = ((y * fresh.width) + x - left) * 4
            if fresh.pixels[at + 3]:
                other = (y * whole.width + 2 * mirror_x - 1 - x - x0) * 4
                for c in range(3):
                    fresh.pixels[at + c] = round(fresh.pixels[at + c] * (1 - share) + whole.pixels[other + c] * share)
