"""Puts another word on a main-menu button, spelled with letters cut from the
other buttons, so it looks painted like the rest.

A menu button is a picture with a word painted across it, inside a halo: the
backdrop the button sits on, darkened near the picture in the normal and
pressed frames and lit in the hover frame. The word casts a soft shadow down
and right, on the halo and on the picture alike. The pressed frame is the normal
one moved down and right. The letters are the same in every frame.

The old word is taken off and the picture behind it filled in smoothly from
the picture around it. The new letters go where the old word was. The halo and
the word's shadow are measured on the old button and drawn again around the new
outline, the halo as see-through shade or light so it fits wherever the button
sits.
"""
from images import Image, ImageError

NORMAL, PRESSED, HOVER = 0, 1, 2
# Letters reach this far below their top row, with their dark edges.
LETTER_ROWS = (-3, 26)
# Halo that is fainter than this is left out.
FAINTEST = 0.02
# A piece of picture smaller than this, cut off by the old word, is dropped.
SMALLEST_PIECE = 40
# How far from the old word its shadow is looked for, and the halo is not.
SHADOW_REACH = 8
# Backdrop shaded no darker than this, beside a letter, is not its dark edge.
PALE = 0.7
# Picture lighter than the backdrop by less than this in every colour, reached
# from outside, is glow (such as a candle's light), not solid picture.
GLOW_LIFT = 60
# The least light a glow pixel is, as a share of the way to its colour.
GLOW_LEAST = 0.25
# How far the picture's shade may fall from it, and how blurred it may be.
SHADE_REACH = 6
SHADE_BLUR = 6
# Picture thinner than this above the old word (the share of the 5x5 square
# from the pixel above it upwards), such as a strand of smoke, is not filled in
# behind it.
FILL_THICK = 0.5
# Rounds of smoothing for the picture behind the old word.
FILL_ROUNDS = 200
AROUND = ((-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1))


def is_gold(pixel):
    """Whether a pixel is of the buttons' painted gold."""
    r, g, b, a = pixel
    return bool(a) and ((r > 200 and g > 180) or (r > 150 and g > 115 and b < 110 and r > b + 60))


def is_pale_gold(pixel):
    """The duller gold at the ends of serifs, warm and light but not bright."""
    r, g, b, a = pixel
    return bool(a) and r > 150 and g > 140 and r >= g > b + 30


def _pixel(image, x, y):
    """A pixel's RGBA bytes."""
    at = (y * image.width + x) * 4
    return image.pixels[at:at + 4]


def _is_lit(pixel, under):
    """Whether a pixel looks like the backdrop under it with light on it."""
    lift = [pixel[c] - under[c] for c in range(3)]
    return min(lift) >= -8 and max(lift) < GLOW_LIFT


def _looks_like_backdrop(pixel, under):
    """The backdrop, maybe darkened, which is what a normal frame's halo is."""
    if not pixel[3]:
        return False
    ratios = [pixel[c] / max(under[c], 1) for c in range(3)]
    return min(ratios) >= 0.35 and max(ratios) <= 1.1 and max(ratios) - min(ratios) < 0.12


def _components(points):
    """The 8-connected groups of a set of (x, y)."""
    left = set(points)
    while left:
        stack = [left.pop()]
        group = set(stack)
        while stack:
            x, y = stack.pop()
            for dx, dy in AROUND:
                near = (x + dx, y + dy)
                if near in left:
                    left.remove(near)
                    group.add(near)
                    stack.append(near)
        yield group


def distances(width, height, points):
    """How far each pixel is from the nearest of points, as rows of floats."""
    far = float(width + height)
    rows = [[far] * width for _ in range(height)]
    for x, y in points:
        if 0 <= x < width and 0 <= y < height:
            rows[y][x] = 0.0
    forward = ((-1, 0, 1.0), (0, -1, 1.0), (-1, -1, 1.414), (1, -1, 1.414))
    backward = tuple((-dx, -dy, cost) for dx, dy, cost in forward)
    for _ in range(2):
        for steps, ys, xs in ((forward, range(height), range(width)),
                              (backward, range(height - 1, -1, -1), range(width - 1, -1, -1))):
            for y in ys:
                row = rows[y]
                for x in xs:
                    for dx, dy, cost in steps:
                        u, v = x + dx, y + dy
                        if 0 <= u < width and 0 <= v < height and rows[v][u] + cost < row[x]:
                            row[x] = rows[v][u] + cost
    return rows


class Button:
    """One menu button's three frames, and where it sits on the backdrop."""

    def __init__(self, frames, backdrop, at, shift):
        if len(frames) != 3:
            raise ImageError("a menu button needs normal, pressed and hover frames")
        self.frames = frames
        self.backdrop = backdrop
        self.at = at
        self.shift = {NORMAL: 0, PRESSED: shift, HOVER: 0}
        self.width = frames[0].width
        self.height = frames[0].height
        self.halo = self._find_halo()
        self.glow = self._find_glow()

    def under(self, x, y):
        """The backdrop pixel under (x, y) of the button."""
        bx = min(max(self.at[0] + x, 0), self.backdrop.width - 1)
        by = min(max(self.at[1] + y, 0), self.backdrop.height - 1)
        return _pixel(self.backdrop, bx, by)

    def drawn(self, x, y):
        """Whether the normal frame has a pixel there."""
        return bool(self.frames[NORMAL].pixels[(y * self.width + x) * 4 + 3])

    def _find_halo(self):
        """The normal frame's halo: what looks like backdrop, reached from outside."""
        normal = self.frames[NORMAL]
        stack = [(x, y) for y in range(self.height) for x in range(self.width) if not self.drawn(x, y)]
        seen = set(stack)
        halo = set()
        while stack:
            x, y = stack.pop()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                u, v = x + dx, y + dy
                if 0 <= u < self.width and 0 <= v < self.height and (u, v) not in seen:
                    seen.add((u, v))
                    if _looks_like_backdrop(_pixel(normal, u, v), self.under(u, v)):
                        halo.add((u, v))
                        stack.append((u, v))
        return halo

    def _find_glow(self):
        """The picture's glow: its faintly lit edge, reached from outside, which
        the halo fades under instead of starting at."""
        normal = self.frames[NORMAL]

        def lit(x, y):
            return _is_lit(_pixel(normal, x, y), self.under(x, y))

        stack = [(x, y) for y in range(self.height) for x in range(self.width)
                 if self.is_picture(x, y) and lit(x, y)
                 and any(not (0 <= x + dx < self.width and 0 <= y + dy < self.height)
                         or not self.is_picture(x + dx, y + dy)
                         for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
        glow = set(stack)
        while stack:
            x, y = stack.pop()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                u, v = x + dx, y + dy
                if (0 <= u < self.width and 0 <= v < self.height and (u, v) not in glow
                        and self.is_picture(u, v) and lit(u, v)):
                    glow.add((u, v))
                    stack.append((u, v))
        return glow

    def is_picture(self, x, y):
        """Whether a pixel is of the button's picture, not its halo."""
        return self.drawn(x, y) and (x, y) not in self.halo

    def pixel(self, state, x, y):
        """A frame's pixel for (x, y) of the normal frame."""
        s = self.shift[state]
        if 0 <= x + s < self.width and 0 <= y + s < self.height:
            return bytes(_pixel(self.frames[state], x + s, y + s))
        return bytes(4)

    def letter(self, box, erase=()):
        """The letter in box (left, top, right, bottom, inclusive): its gold and
        dark edge, without what is in the erase boxes. Returns (pixels per state
        keyed by (x, y) from the gold's top left, gold width)."""
        left, top, right, bottom = box

        def inside(x, y):
            return (left <= x <= right and top <= y <= bottom
                    and not any(a <= x <= c and b <= y <= d for a, b, c, d in erase))

        gold = {(x, y) for y in range(top, bottom + 1) for x in range(left, right + 1)
                if inside(x, y) and is_gold(_pixel(self.frames[NORMAL], x, y))}
        if not gold:
            raise ImageError(f"no letter at {box}")
        # The paler gold of serif ends, joined to the bright gold.
        stack = list(gold)
        while stack:
            x, y = stack.pop()
            for dx, dy in AROUND:
                u, v = x + dx, y + dy
                if (u, v) not in gold and inside(u, v) and is_pale_gold(_pixel(self.frames[NORMAL], u, v)):
                    gold.add((u, v))
                    stack.append((u, v))
        shape = set(gold)
        for x, y in gold:
            for dx, dy in AROUND:
                u, v = x + dx, y + dy
                if inside(u, v) and self.is_picture(u, v):
                    shape.add((u, v))
        # Along the outside, backdrop only lightly shaded is no part of the
        # letter: it would show as a pale line once the letter is moved.
        shape -= {(x, y) for x, y in shape - gold if self._is_pale(x, y)
                  and any((x + dx, y + dy) not in shape for dx, dy in AROUND)}
        # Bits of other letters or of the picture caught in the box are left out.
        shape = max(_components(shape), key=len)
        gold &= shape
        x0 = min(x for x, _ in gold)
        y0 = min(y for _, y in gold)
        pixels = [{(x - x0, y - y0): self.pixel(state, x, y) for x, y in shape} for state in range(3)]
        return pixels, max(x for x, _ in gold) - x0 + 1

    def _is_pale(self, x, y):
        """Whether a pixel is the backdrop only lightly shaded."""
        pixel, under = _pixel(self.frames[NORMAL], x, y), self.under(x, y)
        ratios = [pixel[c] / max(under[c], 1) for c in range(3)]
        return min(ratios) >= PALE and max(ratios) <= 1.0

    def halo_strength(self, state, skip=frozenset()):
        """How strong the halo is at each whole distance from the picture: shade
        for normal and pressed, light toward white for hover. Pixels in skip,
        such as those the word's shadow falls on, are not measured."""
        s = self.shift[state]
        outline = [(x + s, y + s) for y in range(self.height) for x in range(self.width)
                   if self.is_picture(x, y) and (x, y) not in self.glow]
        far = distances(self.width, self.height, outline)
        found = {}
        for x, y in self.halo - skip:
            u, v = x + s, y + s
            if not (0 <= u < self.width and 0 <= v < self.height):
                continue
            pixel = _pixel(self.frames[state], u, v)
            if not pixel[3]:
                continue
            under = self.under(u, v)
            if state == HOVER:
                strength = sum((pixel[c] - under[c]) / max(255 - under[c], 1) for c in range(3)) / 3
            else:
                strength = 1 - sum(pixel[c] / max(under[c], 1) for c in range(3)) / 3
            found.setdefault(round(far[v][u]), []).append(strength)
        measured = sorted((d, sum(v) / len(v)) for d, v in found.items() if len(v) > 20)
        # A halo that fades with distance and then grows again has met the
        # backdrop's own unevenness, a faint floor that would end in a visible
        # edge. Keep it up to there, less the floor, so it fades out to nothing.
        kept = []
        for d, strength in measured:
            if kept and strength > kept[-1][1]:
                break
            kept.append((d, strength))
        floor = kept[-1][1] if kept and kept[-1][1] < kept[0][1] / 2 else 0.0
        return {d: strength - max(floor, 0.0) for d, strength in kept if strength > max(floor, 0.0)}


    def picture_shade(self, skip=frozenset()):
        """The shade the solid picture casts on the backdrop in the normal frame,
        as a Shadow: down and right, as the word's. Pixels in skip are not
        measured."""
        solid = {(x, y) for y in range(self.height) for x in range(self.width)
                 if self.is_picture(x, y) and (x, y) not in self.glow}
        samples = []
        for x, y in self.halo - skip:
            pixel, under = _pixel(self.frames[NORMAL], x, y), self.under(x, y)
            samples.append((x, y, max(0.0, 1 - sum(pixel[c] / max(under[c], 1) for c in range(3)) / 3)))
        return Shadow.fit(solid, self.width, self.height, samples, SHADE_REACH, SHADE_BLUR)

    def word_shadow(self, state, word, art, halo):
        """The shadow word (normal-frame pixels) casts in a state, measured on
        the backdrop around it where art is not, given the state's halo."""
        s = self.shift[state]
        near = distances(self.width, self.height, list(word))
        every = distances(self.width, self.height, list(word | art))
        samples = []
        for y in range(self.height):
            for x in range(self.width):
                if (x, y) in word or (x, y) in art or near[y][x] > SHADOW_REACH:
                    continue
                u, v = x + s, y + s
                if not (0 <= u < self.width and 0 <= v < self.height):
                    continue
                pixel = _pixel(self.frames[state], u, v)
                if not pixel[3]:
                    samples.append((x, y, 0.0))
                    continue
                under = self.under(u, v)
                h = halo.get(round(every[y][x]), 0)
                if state == HOVER:
                    lit = [under[c] + h * (255 - under[c]) for c in range(3)]
                else:
                    lit = [under[c] * (1 - h) for c in range(3)]
                left = sum(pixel[c] / max(lit[c], 1) for c in range(3)) / 3
                samples.append((x, y, min(max(1 - left, 0.0), 1.0)))
        return Shadow.fit(word, self.width, self.height, samples)


class Shadow:
    """A word's shadow: its outline moved (dx, dy), blurred over a square of
    radius r, and k dark where it is fully covered."""

    def __init__(self, dx=0, dy=0, r=0, k=0.0):
        self.dx, self.dy, self.r, self.k = dx, dy, r, k

    @staticmethod
    def _summed(width, height, points):
        table = [[0] * (width + 1) for _ in range(height + 1)]
        for y in range(height):
            run, row, above = 0, table[y + 1], table[y]
            for x in range(width):
                run += (x, y) in points
                row[x + 1] = above[x + 1] + run
        return table

    def _cover(self, table, x, y, width, height):
        x, y, r = x - self.dx, y - self.dy, self.r
        x0, y0 = max(x - r, 0), max(y - r, 0)
        x1, y1 = min(x + r + 1, width), min(y + r + 1, height)
        if x0 >= x1 or y0 >= y1:
            return 0.0
        return (table[y1][x1] - table[y0][x1] - table[y1][x0] + table[y0][x0]) / (2 * r + 1) ** 2

    @classmethod
    def fit(cls, word, width, height, samples, reach=4, blur=2):
        """The shadow of word that best matches samples [(x, y, darkness)],
        moved at most reach each way and blurred at most blur."""
        table = cls._summed(width, height, word)
        best, best_error = cls(), sum(d * d for _, _, d in samples)
        for dx in range(reach + 1):
            for dy in range(reach + 1):
                for r in range(blur + 1):
                    shadow = cls(dx, dy, r)
                    cover = [shadow._cover(table, x, y, width, height) for x, y, _ in samples]
                    together = sum(c * c for c in cover)
                    if not together:
                        continue
                    shadow.k = min(max(sum(c * d for c, (_, _, d) in zip(cover, samples)) / together, 0.0), 1.0)
                    error = sum((min(shadow.k * c, 1.0) - d) ** 2 for c, (_, _, d) in zip(cover, samples))
                    if error < best_error:
                        best, best_error = shadow, error
        return best

    def over(self, word, width, height):
        """How dark the shadow of word is at each pixel, as rows of floats."""
        table = self._summed(width, height, word)
        return [[min(self.k * self._cover(table, x, y, width, height), 1.0) for x in range(width)]
                for y in range(height)]


def reletter(button, letters, top, gap=3):
    """button's three frames with the word across row top replaced by letters,
    a list of results of Button.letter. Returns (normal, pressed, hover), widened
    evenly on both sides when the word needs the room."""
    width, height = button.width, button.height
    rows = range(max(top + LETTER_ROWS[0], 0), min(top + LETTER_ROWS[1], height))
    old = {(x, y) for y in rows for x in range(width) if is_gold(_pixel(button.frames[NORMAL], x, y))}
    if not old:
        raise ImageError(f"no word at row {top}")
    # The old word with its dark edge and the shadow it casts down and right.
    taken = set()
    for x, y in old:
        for dx in range(-1, 4):
            for dy in range(-1, 4):
                u, v = x + dx, y + dy
                if 0 <= u < width and 0 <= v < height and button.is_picture(u, v):
                    taken.add((u, v))
    kept = {(x, y) for y in range(height) for x in range(width)
            if button.is_picture(x, y) and (x, y) not in taken}
    # What the old word cut off inside its rows goes with it when it is the
    # word's own shadow on the backdrop, but stays when it is picture, such as
    # the picture inside a letter's loop.
    first = min(y for _, y in old) - 2
    last = max(y for _, y in old) + 4
    pieces = list(_components(kept))
    whole = [p for p in pieces if len(p) >= SMALLEST_PIECE and not all(first <= y <= last for _, y in p)]
    picture = set().union(*whole) if whole else set()
    around = picture | taken
    spans = {}
    for x, y in picture:
        low, high = spans.get(y, (x, x))
        spans[y] = (min(low, x), max(high, x))

    def enclosed(p):
        """Within the picture's width on its rows, with nothing but the picture
        and the old word around it."""
        return (all(y in spans and spans[y][0] < x < spans[y][1] for x, y in p)
                and all((x + dx, y + dy) in around or (x + dx, y + dy) in p for x, y in p for dx, dy in AROUND))

    for p in pieces:
        if all(first <= y <= last for _, y in p) and not _is_shade(button, p) and enclosed(p):
            picture |= p
    filled = _fill_behind(button, picture, taken)

    total = sum(w for _, w in letters) + gap * (len(letters) - 1)
    old_xs = [x for x, _ in old]
    left = round((min(old_xs) + max(old_xs)) / 2 - total / 2)
    # The old word with its dark edge, and where its shadow falls, which is
    # left out of measuring the halo.
    old_word = {(x, y) for x, y in taken if any((x + dx, y + dy) in old for dx, dy in AROUND + ((0, 0),))}
    near = distances(width, height, list(old))
    skip = frozenset((x, y) for y in range(height) for x in range(width) if near[y][x] <= SHADOW_REACH)
    halos = [button.halo_strength(state, skip) for state in range(3)]
    # Pressed is normal moved, so it casts the same shadow; measuring it again
    # only adds noise.
    shadows = [button.word_shadow(state, old_word, picture, halos[state]) for state in (NORMAL, HOVER)]
    shadows.insert(PRESSED, shadows[0])
    shade = button.picture_shade(skip)
    margin = max(max(halos[HOVER] or {0: 0}), shade.dx + shade.r, shade.dy + shade.r)
    pad = max(0, margin - left, left + total + margin - width)
    new_width = width + 2 * pad
    placed = {}
    x = left + pad
    for pixels, letter_width in letters:
        for (u, v) in pixels[NORMAL]:
            placed[(x + u, top + v)] = [pixels[state][(u, v)] for state in range(3)]
        x += letter_width + gap

    frames = []
    for state in range(3):
        s = button.shift[state]
        art = {(x + pad + s, y + s): button.pixel(state, x, y) for x, y in picture}
        for (x, y), colours in filled.items():
            art[(x + pad + s, y + s)] = colours[state]
        word = {(x + s, y + s): pixels[state] for (x, y), pixels in placed.items()}
        # The glow, as see-through light over whatever backdrop it sits on.
        # Pressed is drawn anew, not only moved: what is picture there stays solid.
        glow = {(x + pad + s, y + s): button.under(x + s, y + s) for x, y in picture & button.glow
                if _is_lit(button.pixel(state, x, y), button.under(x + s, y + s))}
        halo = halos[state]
        solid = [p for p in art if p not in glow]
        from_all = distances(new_width, height, solid + list(word))
        # Normal and pressed: the picture's shade, down and right. Hover: light
        # all round, by distance.
        cast = shade.over(set(solid), new_width, height) if state != HOVER else None
        dark = shadows[state].over(set(word), new_width, height)
        out = Image(new_width, height)
        for y in range(height):
            for x in range(new_width):
                at = (y * new_width + x) * 4
                if (x, y) in word:
                    out.pixels[at:at + 4] = word[(x, y)]
                elif (x, y) in glow:
                    # Light a of the way to colour lit, with the letters' shadow over it.
                    color, under = art[(x, y)], glow[(x, y)]
                    lift = [color[c] - under[c] for c in range(3)]
                    # Enough light that every channel's colour stays in 0-255;
                    # and, where there is any, at least GLOW_LEAST, so a faint
                    # lift in one channel is not a faint pure colour (green
                    # specks). Over the same backdrop it adds up the same.
                    a = min(1.0, max(0.0, *(lift[c] / max(255 - under[c], 1) if lift[c] > 0
                                            else -lift[c] / max(under[c], 1) for c in range(3))))
                    if a >= FAINTEST:
                        a = max(a, GLOW_LEAST)
                    keep = 1 - dark[y][x]
                    alpha = 1 - (1 - a) * keep
                    if alpha >= FAINTEST:
                        lit = [under[c] + lift[c] / a if a else 0 for c in range(3)]
                        out.pixels[at:at + 4] = bytes(min(255, max(0, int(keep * a * lit[c] / alpha))) for c in range(3))                             + bytes((int(alpha * 255),))
                elif (x, y) in art:
                    # The letters cast the same shadow on the picture as on the halo.
                    keep = 1 - dark[y][x]
                    color = art[(x, y)]
                    out.pixels[at:at + 4] = bytes(int(color[c] * keep) for c in range(3)) + b"\xff"
                else:
                    # Halo, then shadow over it, as one see-through grey on the backdrop.
                    strength = cast[y][x] if cast else halo.get(round(from_all[y][x]), 0)
                    keep = 1 - dark[y][x]
                    alpha = 1 - (1 - strength) * keep
                    if alpha >= FAINTEST:
                        level = 255 * strength * keep / alpha if state == HOVER else 0
                        out.pixels[at:at + 4] = bytes((int(level),) * 3 + (int(alpha * 255),))
        frames.append(out)
    return tuple(frames)


def _is_shade(button, piece):
    """Whether most of piece is the backdrop darkened, not picture."""
    shaded = 0
    for x, y in piece:
        pixel, under = _pixel(button.frames[NORMAL], x, y), button.under(x, y)
        ratios = [pixel[c] / max(under[c], 1) for c in range(3)]
        shaded += max(ratios) <= 1.1 and max(ratios) - min(ratios) < 0.15
    return shaded * 2 > len(piece)


def _fill_behind(button, picture, taken):
    """Where the old word covered the picture, each state's colour smoothed in
    from the picture all around it, so no streaks show. Returns
    {(x, y): [colour per state]}; a column that the word cuts off at the top or
    bottom of the picture is left to the halo."""
    filled = _blend_columns(button, picture, taken)
    # Each unknown pixel's neighbours that are picture or unknown too.
    links = {}
    for x, y in filled:
        links[(x, y)] = [q for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))
                         if q in filled or q in picture]
    for state in range(3):
        colour = {p: list(c[state][:3]) for p, c in filled.items()}
        for p, around in links.items():
            for q in around:
                if q not in colour:
                    colour[q] = list(button.pixel(state, *q)[:3])
        # Each pixel's colour with those around it, looked up once: this loop
        # is most of the time a word takes.
        cells = [(colour[p], [colour[q] for q in around], len(around)) for p, around in links.items()]
        for _ in range(FILL_ROUNDS):
            for cell, around, count in cells:
                r = g = b = 0
                for q in around:
                    r += q[0]
                    g += q[1]
                    b += q[2]
                cell[0], cell[1], cell[2] = r / count, g / count, b / count
        for p in filled:
            filled[p][state] = bytes(int(v) for v in colour[p]) + b"\xff"
    return filled


def _thickness(points, x, y, way):
    """How much of the 5x5 square from row y on away from the word (way -1 up,
    1 down), centred on column x, is points, 0 to 1."""
    return sum((x + dx, y + way * dy) in points for dx in range(-2, 3) for dy in range(5)) / 25


def _blend_columns(button, picture, taken):
    """A first guess at the picture behind the old word: each state's colour
    blended from the picture just above and below in the same column."""
    filled = {}
    for x, y in taken:
        above = y - 1
        while (x, above) in taken:
            above -= 1
        below = y + 1
        while (x, below) in taken:
            below += 1
        if (x, above) not in picture or (x, below) not in picture:
            continue
        # A thin strand rising above the word, such as smoke, is not guessed
        # on behind it: the blend would make it a block.
        if _thickness(picture, x, above, -1) < FILL_THICK:
            continue
        t = (y - above) / (below - above)
        colours = []
        for state in range(3):
            a = button.pixel(state, x, above)
            b = button.pixel(state, x, below)
            colours.append(bytes(int(a[c] * (1 - t) + b[c] * t) for c in range(3)) + b"\xff")
        filled[(x, y)] = colours
    return filled
