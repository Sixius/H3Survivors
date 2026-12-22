"""DEF animations, HoMM3 PCX images, and PNG output. All integers little-endian.

DEF: u32 type, u32 width, u32 height, u32 group count, 256 x RGB palette. Per
group: u32 id, u32 frame count, 8 unused bytes, count x char name[13], count x
u32 offset. At each offset: u32 size, compression, full width, full height,
width, height, i32 left, i32 top, then pixels (palette indices).
VCMI's CDefFile.cpp is the reference for the four compression types.

PCX (not the standard format): u32 byte size, u32 width, u32 height. Then
either width*height indices followed by a 256 x RGB palette, or width*height
BGR triples.
"""
import re
import struct
import zlib

TRANSPARENT = (0, 0, 0, 0)
# Runs in a row's alpha bytes: drawn pixels, and solid or half see-through ones.
# Rows are handled a run at a time, since a loop over single pixels is slow.
_DRAWN = re.compile(rb"[^\x00]+")
_SOLID_OR_SHADE = re.compile(rb"\xff+|[^\x00\xff]+")
# Fast and nearly as small: level 6 takes four times as long for files an
# eighth smaller.
PNG_LEVEL = 2


class ImageError(Exception):
    pass


class Image:
    """RGBA, 8 bits per channel."""

    def __init__(self, width, height, pixels=None):
        self.width = width
        self.height = height
        self.pixels = pixels if pixels is not None else bytearray(width * height * 4)

    def paste(self, source, x, y):
        """Copy source over this image, skipping its fully transparent pixels."""
        first, last = max(0, -x), min(source.width, self.width - x)
        if first >= last:
            return
        pixels, mine = source.pixels, self.pixels
        for row in range(max(0, -y), min(source.height, self.height - y)):
            start = (row * source.width + first) * 4
            to = ((y + row) * self.width + x + first) * 4
            alpha = pixels[start + 3:(row * source.width + last) * 4:4]
            for run in _DRAWN.finditer(alpha):
                a, b = run.span()
                mine[to + a * 4:to + b * 4] = pixels[start + a * 4:start + b * 4]

    def lay_over(self, source, x, y):
        """Draw source over this image as the game blits it: see-through pixels
        keep what is below, half see-through ones (shadows) darken it, and
        pixels already the same are left alone so a shadow is not doubled."""
        first, last = max(0, -x), min(source.width, self.width - x)
        if first >= last:
            return
        pixels, mine = source.pixels, self.pixels
        for row in range(max(0, -y), min(source.height, self.height - y)):
            start = (row * source.width + first) * 4
            begin = ((y + row) * self.width + x + first) * 4
            alphas = pixels[start + 3:(row * source.width + last) * 4:4]
            for run in _SOLID_OR_SHADE.finditer(alphas):
                a, b = run.span()
                if alphas[a] == 255:
                    mine[begin + a * 4:begin + b * 4] = pixels[start + a * 4:start + b * 4]
                    continue
                for col in range(a, b):
                    at, to = start + col * 4, begin + col * 4
                    if mine[to:to + 4] == pixels[at:at + 4]:
                        continue
                    if not mine[to + 3]:
                        mine[to:to + 4] = pixels[at:at + 4]
                        continue
                    alpha = alphas[col]
                    top, below = alpha * 255, mine[to + 3] * (255 - alpha)
                    out = top + below
                    for c in range(3):
                        mine[to + c] = (pixels[at + c] * top + mine[to + c] * below + out // 2) // out
                    mine[to + 3] = (out + 127) // 255

    def copy_into(self, source, x, y):
        """Overwrite a rectangle with source, which must fit inside this image."""
        if x < 0 or y < 0 or x + source.width > self.width or y + source.height > self.height:
            raise ImageError("image does not fit")
        for row in range(source.height):
            to = ((y + row) * self.width + x) * 4
            self.pixels[to:to + source.width * 4] = (
                source.pixels[row * source.width * 4:(row + 1) * source.width * 4])

    def rotated(self):
        """A quarter turn clockwise."""
        out = Image(self.height, self.width)
        for y in range(self.height):
            for x in range(self.width):
                at = (y * self.width + x) * 4
                to = (x * out.width + out.width - 1 - y) * 4
                out.pixels[to:to + 4] = self.pixels[at:at + 4]
        return out

    def crop(self, x, y, width, height):
        """A part of the picture; it must lie inside it."""
        if x < 0 or y < 0 or x + width > self.width or y + height > self.height:
            raise ImageError(f"crop {x},{y} {width}x{height} is outside {self.width}x{self.height}")
        out = bytearray()
        for row in range(y, y + height):
            start = (row * self.width + x) * 4
            out += self.pixels[start:start + width * 4]
        return Image(width, height, out)

    def bounds(self):
        """(left, top, right, bottom) of the visible pixels, or None."""
        alpha = self.pixels[3::4]
        rows = [r for r in range(self.height) if any(alpha[r * self.width:(r + 1) * self.width])]
        if not rows:
            return None
        cols = [c for c in range(self.width) if any(alpha[c::self.width])]
        return cols[0], rows[0], cols[-1] + 1, rows[-1] + 1

    def middle(self):
        """Where the body's middle lies, as a column, or None: the average of the
        visible pixels, each column weighing its count squared, so that a wing, a
        tail or a lance hardly pulls it off the trunk."""
        alpha = self.pixels[3::4]
        weights = [(self.height - alpha[c::self.width].count(0)) ** 2 for c in range(self.width)]
        total = sum(weights)
        return sum((c + 0.5) * n for c, n in enumerate(weights)) / total if total else None

    def to_png(self):
        """The picture as PNG bytes."""
        stride = self.width * 4
        raw = b"".join(b"\0" + bytes(self.pixels[r * stride:(r + 1) * stride])
                       for r in range(self.height))

        def chunk(tag, data):
            return (struct.pack(">I", len(data)) + tag + data
                    + struct.pack(">I", zlib.crc32(tag + data)))

        header = struct.pack(">IIBBBBB", self.width, self.height, 8, 6, 0, 0, 0)
        return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                + chunk(b"IDAT", zlib.compress(raw, PNG_LEVEL)) + chunk(b"IEND", b""))


def pack_sheet(frames, padding=1):
    """Frames cut down to their drawn pixels and packed on one sheet, identical
    ones only once. Returns (sheet, places) with [x, y, w, h, left, top] per
    frame: its rectangle on the sheet and where that rectangle sits on the frame.
    A frame with nothing drawn gets one see-through pixel."""
    pieces, seen, uses = [], {}, []
    for frame in frames:
        box = frame.bounds()
        if box is None:
            piece, left, top = Image(1, 1), 0, 0
        else:
            left, top = box[0], box[1]
            piece = frame.crop(left, top, box[2] - left, box[3] - top)
        key = (piece.width, piece.height, bytes(piece.pixels))
        if key not in seen:
            seen[key] = len(pieces)
            pieces.append(piece)
        uses.append((seen[key], left, top))

    # Rows of pieces, tallest first, on a sheet about as wide as it is tall.
    area = sum((p.width + padding) * (p.height + padding) for p in pieces)
    width = max(max(p.width for p in pieces), int(area ** 0.5) + 1)
    spots = [None] * len(pieces)
    x = y = row_height = 0
    for i in sorted(range(len(pieces)), key=lambda i: -pieces[i].height):
        piece = pieces[i]
        if x and x + piece.width > width:
            x, y, row_height = 0, y + row_height + padding, 0
        spots[i] = (x, y)
        x += piece.width + padding
        row_height = max(row_height, piece.height)

    used = max(sx + p.width for p, (sx, _) in zip(pieces, spots))
    sheet = Image(used, y + row_height)
    for piece, (sx, sy) in zip(pieces, spots):
        sheet.copy_into(piece, sx, sy)
    return sheet, [[*spots[i], pieces[i].width, pieces[i].height, left, top]
                   for i, left, top in uses]


def _colors(palette):
    """A 768-byte palette as 256 RGBA colours."""
    return [bytes((palette[i], palette[i + 1], palette[i + 2], 255)) for i in range(0, 768, 3)]


def _indexed(width, height, indices, colors):
    """Palette indices as an RGBA Image, through the colours given."""
    # One channel at a time, each through a 256-byte table.
    flat = b"".join(colors)
    pixels = bytearray(width * height * 4)
    for channel in range(4):
        pixels[channel::4] = indices.translate(flat[channel::4])
    return Image(width, height, pixels)


# Palette indices 0-7 of a sprite are markers, recognisable by these key colors.
# A marker is only replaced when the palette really holds its key color.
_MARKERS = {
    0: ((0, 255, 255), TRANSPARENT),
    1: ((255, 150, 255), (0, 0, 0, 64)),     # shadow edge
    2: ((255, 100, 255), (0, 0, 0, 64)),     # shadow edge (fog of war, a few stray pixels elsewhere)
    3: ((255, 50, 255), (0, 0, 0, 128)),     # shadow (fog of war)
    4: ((255, 0, 255), (0, 0, 0, 128)),      # shadow
    5: ((255, 255, 0), TRANSPARENT),         # selection outline
    6: ((180, 0, 255), (0, 0, 0, 128)),      # shadow under the selection outline
    7: ((0, 255, 0), (0, 0, 0, 64)),         # shadow edge under the selection outline
}


def _is_close(color, key):
    """Whether a colour is within 80 of the key colour in every channel."""
    return all(abs(a - b) <= 80 for a, b in zip(color, key))


def sprite_colors(palette, player_color=None, shadows=True):
    """player_color (r, g, b) fills the flag marker (index 5) of map sprites."""
    colors = _colors(palette)
    for index, (key, replacement) in _MARKERS.items():
        if index == 0 or _is_close(colors[index][:3], key):
            if not shadows and replacement[3]:
                replacement = TRANSPARENT
            colors[index] = bytes(replacement)
    if player_color is not None:
        colors[5] = bytes((*player_color, 255))
    return colors


class Def:
    def __init__(self, data, name="def"):
        self.data = data
        self.name = name
        self.groups = {}  # group id -> [frame offset]
        self.frame_names = {}  # group id -> [name]
        try:
            self.kind, self.width, self.height, count = struct.unpack_from("<IIII", data, 0)
            self.palette = data[16:784]
            at = 784
            for _ in range(count):
                group, frames = struct.unpack_from("<II", data, at)
                at += 16
                self.frame_names[group] = [
                    data[at + i * 13:at + i * 13 + 13].split(b"\0")[0].decode("latin-1")
                    for i in range(frames)]
                at += 13 * frames
                self.groups[group] = list(struct.unpack_from(f"<{frames}I", data, at))
                at += 4 * frames
        except struct.error as error:
            raise ImageError(f"{name}: truncated DEF ({error})") from error

    def frame(self, group, index, colors):
        """The frame drawn on a canvas of the DEF's full frame size."""
        _compression, full_w, full_h, width, height, left, top, _base = self._header(group, index)
        canvas = Image(full_w, full_h)
        if width and height:
            canvas.paste(self.part(group, index, colors), left, top)
        return canvas

    def rect(self, group, index):
        """(left, top, width, height) of the stored pixels, read without decoding."""
        _compression, _w, _h, width, height, left, top, _base = self._header(group, index)
        return left, top, width, height

    def part(self, group, index, colors):
        """Only the stored rectangle of the frame; rect() says where it belongs."""
        header = self._header(group, index)
        try:
            return self._decode(header, colors)
        except (struct.error, IndexError, ValueError) as error:
            raise ImageError(f"{self.name}: bad frame {group}/{index} ({error})") from error

    def _header(self, group, index):
        """A frame's header: compression, full size, size, offset and where its data starts."""
        try:
            offset = self.groups[group][index]
        except (KeyError, IndexError):
            raise ImageError(f"{self.name}: no frame {index} in group {group}") from None
        try:
            _size, compression, full_w, full_h, width, height, left, top = struct.unpack_from(
                "<IIIIIIii", self.data, offset)
        except struct.error as error:
            raise ImageError(f"{self.name}: truncated frame {group}/{index}") from error
        base = offset + 32
        if compression == 1 and width > full_w and height > full_h:
            # A few old files have a 16-byte header without the size fields.
            left, top, width, height, base = 0, 0, full_w, full_h, offset + 16
        return compression, full_w, full_h, width, height, left, top, base

    def _decode(self, header, colors):
        """A frame's pixels, unpacked by its compression (0 to 3), as an Image."""
        data = self.data
        compression, _w, _h, width, height, _left, _top, base = header
        indices = bytearray()
        if compression == 0:
            indices += data[base:base + width * height]
        elif compression == 1:
            for start in struct.unpack_from(f"<{height}I", data, base):
                at, end = base + start, len(indices) + width
                while len(indices) < end:
                    code, length = data[at], data[at + 1] + 1
                    at += 2
                    if code == 0xFF:
                        indices += data[at:at + length]
                        at += length
                    else:
                        indices += bytes((code,)) * length
        elif compression in (2, 3):
            if compression == 2:
                starts = [struct.unpack_from("<H", data, base)[0]]
                row_length, rows = width * height, 1
            else:
                stride = width // 32 * 2
                starts = [struct.unpack_from("<H", data, base + row * stride)[0]
                          for row in range(height)]
                row_length, rows = width, height
            for row in range(rows):
                at, end = base + starts[row], len(indices) + row_length
                while len(indices) < end:
                    code, length = data[at] >> 5, (data[at] & 31) + 1
                    at += 1
                    if code == 7:
                        indices += data[at:at + length]
                        at += length
                    else:
                        indices += bytes((code,)) * length
        else:
            raise ImageError(f"{self.name}: unknown compression {compression}")
        if len(indices) != width * height:
            raise ImageError(f"{self.name}: frame decoded to the wrong size")
        return _indexed(width, height, indices, colors)


def decode_pcx(data, name="pcx", recolor=None, sprite=False, key=None):
    """recolor, given the 768-byte palette, returns the one to use instead.
    sprite reads the palette's marker colors as see-through and shadow.
    key (3 bytes: r, g, b) makes pixels of that color see-through."""
    if len(data) < 12:
        raise ImageError(f"{name}: truncated PCX")
    size, width, height = struct.unpack_from("<III", data, 0)
    body = data[12:12 + size]
    if size == width * height and len(data) >= 12 + size + 768:
        palette = data[12 + size:12 + size + 768]
        palette = recolor(palette) if recolor else palette
        colors = sprite_colors(palette) if sprite else _colors(palette)
        if key is not None:
            colors = [c[:3] + b"\0" if c[:3] == key else c for c in colors]
        return _indexed(width, height, body, colors)
    if size == width * height * 3 and len(body) == size:
        pixels = bytearray(b"\xff" * (width * height * 4))
        pixels[0::4], pixels[1::4], pixels[2::4] = body[2::3], body[1::3], body[0::3]
        if key is not None:
            solid = bytes(key) + b"\xff"
            at = pixels.find(solid)
            while at >= 0:
                if at % 4:  # across two pixels
                    at += 1
                else:
                    pixels[at + 3] = 0
                    at += 4
                at = pixels.find(solid, at)
        return Image(width, height, pixels)
    raise ImageError(f"{name}: not a HoMM3 PCX image")
