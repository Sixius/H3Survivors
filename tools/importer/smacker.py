"""Reads the pictures of a Smacker video (SMK2, as HoMM3's VIDEO.VID holds).

Written from the format's public description: a header, each frame's size and
kind, four Huffman trees of 16-bit values (each built from two trees of bytes,
with three slots that hold the values last read), then a frame after another:
its palette's changes, its sound (skipped here) and its picture in 4x4 blocks.
"""
import struct

from images import Image, ImageError

# How many blocks in a row a block's kind covers, by the six bits beside it.
RUNS = list(range(1, 60)) + [128, 256, 512, 1024, 2048]
HEADER = 104
TRACKS = 7


class _Bits:
    """Bits from the lowest of each byte up."""

    def __init__(self, data):
        self.data = data
        self.at = 0

    def bit(self):
        at = self.at
        self.at = at + 1
        return (self.data[at >> 3] >> (at & 7)) & 1

    def bits(self, count):
        value = 0
        for i in range(count):
            value |= self.bit() << i
        return value


def _byte_tree(bits):
    """A tree of bytes: a leaf is a number, a branch a pair. None: left out."""
    if not bits.bit():
        return 0

    def build():
        if not bits.bit():
            return bits.bits(8)
        left = build()
        return (left, build())

    tree = build()
    bits.bit()
    return tree


def _walk(tree, bits):
    """Follows a byte tree down the bits to its leaf."""
    while isinstance(tree, tuple):
        tree = tree[bits.bit()]
    return tree


class _BigTree:
    """A tree of 16-bit values. Three of its leaves are slots for the values
    read last, newest first; a leaf here is a one-item list, so a slot's value
    can change."""

    def __init__(self, bits):
        self.slots = [[0], [0], [0]]
        self.root = [0]
        if not bits.bit():
            return
        low = _byte_tree(bits)
        high = _byte_tree(bits)
        marks = [bits.bits(16) for _ in range(3)]
        found = [None, None, None]

        def build():
            if bits.bit():
                left = build()
                return (left, build())
            leaf = [_walk(low, bits) | (_walk(high, bits) << 8)]
            for i in range(3):
                if leaf[0] == marks[i] and found[i] is None:
                    found[i] = leaf
                    leaf[0] = 0
                    break
            return leaf

        self.root = build()
        bits.bit()
        self.slots = [leaf if leaf is not None else [0] for leaf in found]

    def reset(self):
        for slot in self.slots:
            slot[0] = 0

    def read(self, bits):
        """The next value; the last three values read are kept for the tree's marked leaves."""
        node = self.root
        while isinstance(node, tuple):
            node = node[bits.bit()]
        value = node[0]
        first, second, third = self.slots
        if value != first[0]:
            third[0] = second[0]
            second[0] = first[0]
            first[0] = value
        return value


def _palette(record, old):
    """The frame's palette from the one before and the record of its changes."""
    new = list(old)
    at = 0
    slot = 0
    while slot < 256 and at < len(record):
        byte = record[at]
        at += 1
        if byte & 0x80:
            slot += (byte & 0x7F) + 1
        elif byte & 0x40:
            count = (byte & 0x3F) + 1
            start = record[at]
            at += 1
            for i in range(count):
                if slot < 256 and start + i < 256:
                    new[slot] = old[start + i]
                slot += 1
        else:
            # Six bits a colour, widened to eight.
            new[slot] = tuple(((v & 0x3F) << 2) | ((v & 0x3F) >> 4) for v in (byte, record[at], record[at + 1]))
            at += 2
            slot += 1
    return new


def decode_smk(data, name="smk"):
    """Every frame of the video as an Image, in order."""
    if data[:4] != b"SMK2":
        raise ImageError(f"{name} is not a Smacker 2 video")
    width, height, count, _rate, flags = struct.unpack_from("<IIIiI", data, 4)
    trees_size, = struct.unpack_from("<I", data, 24 + 4 * TRACKS)
    if flags & 1:
        count += 1
    sizes = struct.unpack_from(f"<{count}I", data, HEADER)
    kinds = data[HEADER + 4 * count:HEADER + 5 * count]
    at = HEADER + 5 * count
    bits = _Bits(data[at:at + trees_size])
    map_tree, color_tree, full_tree, kind_tree = (_BigTree(bits) for _ in range(4))
    at += trees_size

    across, down = width // 4, height // 4
    pixels = bytearray(width * height)
    palette = [(0, 0, 0)] * 256
    frames = []
    for index in range(count):
        size = sizes[index] & ~3
        frame = data[at:at + size]
        at += size
        spot = 0
        if kinds[index] & 1:
            length = frame[0] * 4
            palette = _palette(frame[1:length], palette)
            spot = length
        for track in range(TRACKS):
            if kinds[index] & (2 << track):
                spot += struct.unpack_from("<I", frame, spot)[0]
        _picture(_Bits(frame[spot:] + b"\0\0\0\0"), pixels, width, across, across * down,
                map_tree, color_tree, full_tree, kind_tree)
        if not (flags & 1 and index == count - 1):
            frames.append(_image(width, height, pixels, palette))
    return frames


def _picture(bits, pixels, width, across, blocks, map_tree, color_tree, full_tree, kind_tree):
    """Decodes one frame's 4x4 blocks into pixels: two-colour, full, skipped (kept from the
    last frame) or solid runs."""
    for tree in (map_tree, color_tree, full_tree, kind_tree):
        tree.reset()
    block = 0
    while block < blocks:
        kind = kind_tree.read(bits)
        run = min(RUNS[(kind >> 2) & 0x3F], blocks - block)
        how = kind & 3
        if how == 2:
            block += run
            continue
        for _ in range(run):
            at = (block // across) * 4 * width + (block % across) * 4
            if how == 0:
                colors = color_tree.read(bits)
                pair = (colors & 0xFF, colors >> 8)
                shape = map_tree.read(bits)
                for row in range(4):
                    for x in range(4):
                        pixels[at + x] = pair[shape & 1]
                        shape >>= 1
                    at += width
            elif how == 1:
                for row in range(4):
                    right = full_tree.read(bits)
                    left = full_tree.read(bits)
                    pixels[at:at + 4] = bytes((left & 0xFF, left >> 8, right & 0xFF, right >> 8))
                    at += width
            else:
                fill = bytes((kind >> 8,)) * 4
                for row in range(4):
                    pixels[at:at + 4] = fill
                    at += width
            block += 1


def _image(width, height, pixels, palette):
    """Palette indices as an RGBA Image."""
    table = [bytes(color) + b"\xff" for color in palette]
    return Image(width, height, bytearray(b"".join(table[p] for p in pixels)))
