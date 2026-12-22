"""Readers for the game's archives. Files are only ever opened for reading.

All integers are little-endian.
.lod  "LOD\\0", u32 version, u32 count, padding up to byte 92, then 32-byte
      entries: char name[16], u32 offset, u32 size, u32 type, u32 packed size.
      A non-zero packed size means the data is zlib compressed.
.snd  u32 count, then 48-byte entries: char name[40], u32 offset, u32 size.
      The name is "BASE\\0wav"; the extension sits after the first NUL.
.vid  u32 count, then 44-byte entries: char name[40], u32 offset. A file ends
      where the next one starts.
"""
import struct
import zlib
from pathlib import Path


class ArchiveError(Exception):
    pass


class Archive:
    """Name (lower case) to location. read() returns the unpacked bytes."""

    def __init__(self, path):
        self.path = Path(path)
        self.entries = {}  # name -> (offset, size, packed size)
        size = self.path.stat().st_size
        with open(self.path, "rb") as stream:
            try:
                self._read_table(stream, size)
            except struct.error as error:
                raise ArchiveError(f"{self.path.name}: not a readable archive, empty or cut short") from error
        for name, (offset, length, packed) in self.entries.items():
            if offset + (packed or length) > size:
                raise ArchiveError(f"{self.path.name}: '{name}' points past the end of the file")

    def _read_table(self, stream, size):
        raise NotImplementedError

    def _unpack(self, stream, pattern, count, size):
        length = struct.calcsize(pattern)
        if count * length > size:
            raise ArchiveError(f"{self.path.name}: not a readable archive (entry count {count})")
        data = stream.read(count * length)
        return struct.iter_unpack(pattern, data)

    def _add(self, name, entry):
        if not name or not name.isascii() or not name.isprintable():
            raise ArchiveError(f"{self.path.name}: file names are not readable (scrambled archive?)")
        self.entries[name.lower()] = entry

    def read(self, name):
        """An entry's bytes, unpacked when it is packed."""
        offset, size, packed = self.entries[name.lower()]
        with open(self.path, "rb") as stream:
            stream.seek(offset)
            data = stream.read(packed or size)
        if packed:
            data = zlib.decompress(data)
        return data


def _text(raw):
    """A fixed-length name field, up to its first zero byte."""
    return raw.split(b"\0")[0].decode("latin-1")


class LodArchive(Archive):
    def _read_table(self, stream, size):
        magic, _version, count = struct.unpack("<4sII", stream.read(12))
        if magic != b"LOD\0":
            raise ArchiveError(f"{self.path.name}: not a LOD archive")
        stream.seek(92)
        for name, offset, length, _type, packed in self._unpack(stream, "<16sIIII", count, size):
            self._add(_text(name), (offset, length, packed))


class SndArchive(Archive):
    def _read_table(self, stream, size):
        count, = struct.unpack("<I", stream.read(4))
        for raw, offset, length in self._unpack(stream, "<40sII", count, size):
            parts = raw.split(b"\0")
            name = parts[0].decode("latin-1")
            # Some archives omit the extension; every entry is a WAV file.
            self._add(name + ".wav", (offset, length, 0))


class VidArchive(Archive):
    def _read_table(self, stream, size):
        count, = struct.unpack("<I", stream.read(4))
        table = [(_text(raw), offset) for raw, offset in self._unpack(stream, "<40sI", count, size)]
        ends = sorted(offset for _, offset in table) + [size]
        for name, offset in table:
            end = next((e for e in ends if e > offset), None)
            if end is None:
                raise ArchiveError(f"{self.path.name}: '{name}' points past the end of the file")
            self._add(name, (offset, end - offset, 0))


KINDS = {".lod": LodArchive, ".snd": SndArchive, ".vid": VidArchive}


def open_archive(path):
    """The reader for an archive, by its file's extension."""
    return KINDS[Path(path).suffix.lower()](path)
