"""Turns the game's IMA ADPCM WAV files into 16-bit PCM WAV, which Godot can load."""
import array
import struct
import sys
import warnings

try:
    # Many times faster than the loop below. Python 3.13 no longer has it.
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", DeprecationWarning)
        import audioop
except ImportError:
    audioop = None

PCM, IMA_ADPCM = 1, 0x11


class AudioError(Exception):
    pass


_STEPS = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66,
    73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408,
    449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
    2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630,
    9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794,
    32767]
_INDEX_CHANGE = [-1, -1, -1, -1, 2, 4, 6, 8]


def _transition(index, nibble):
    """One ADPCM nibble: the change to the sample and the next step index."""
    step = _STEPS[index]
    change = step >> 3
    if nibble & 4:
        change += step
    if nibble & 2:
        change += step >> 1
    if nibble & 1:
        change += step >> 2
    return (-change if nibble & 8 else change,
            min(88, max(0, index + _INDEX_CHANGE[nibble & 7])))


_TABLE = [[_transition(i, n) for n in range(16)] for i in range(89)]
# audioop reads each byte's high half first; the files have the low half first.
_SWAPPED = bytes((b >> 4 | (b & 15) << 4) for b in range(256))


def _samples(sample, index, data):
    """The first sample and those that data's half bytes lead to from it."""
    if audioop is not None:
        values = array.array("h", [sample])
        values.frombytes(audioop.adpcm2lin(data.translate(_SWAPPED), 2, (sample, index))[0])
        return values
    values = [sample]
    for byte in data:
        for nibble in (byte & 15, byte >> 4):
            change, index = _TABLE[index][nibble]
            sample += change
            if sample > 32767:
                sample = 32767
            elif sample < -32768:
                sample = -32768
            values.append(sample)
    return values


def _chunks(data):
    """A WAV file's chunks, as {tag: data}."""
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise AudioError("not a WAV file")
    at, chunks = 12, {}
    while at + 8 <= len(data):
        tag, size = struct.unpack_from("<4sI", data, at)
        chunks[tag] = data[at + 8:at + 8 + size]
        at += 8 + size + (size & 1)
    return chunks


def to_pcm_wav(data):
    """A WAV file as 16-bit PCM: PCM ones as they are, IMA ADPCM ones decoded."""
    chunks = _chunks(data)
    try:
        form, channels, rate, _, block, bits = struct.unpack_from("<HHIIHH", chunks[b"fmt "])
        body = chunks[b"data"]
    except (KeyError, struct.error) as error:
        raise AudioError("WAV file without format or data") from error
    if form == PCM:
        return data
    if form != IMA_ADPCM or bits != 4 or channels not in (1, 2) or block <= 4 * channels:
        raise AudioError(f"unsupported WAV format {form}, {bits} bit, {channels} channels")
    samples = _decode(body, channels, block)
    if b"fact" in chunks:
        total, = struct.unpack_from("<I", chunks[b"fact"])
        del samples[total * channels:]
    if sys.byteorder == "big":
        samples.byteswap()
    pcm = samples.tobytes()
    header = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(pcm), b"WAVE", b"fmt ", 16, PCM,
                         channels, rate, rate * channels * 2, channels * 2, 16, b"data", len(pcm))
    return header + pcm


def _decode(body, channels, block):
    """Each block starts with i16 sample, u8 step index, u8 pad per channel. Then the
    channels take turns with 4 bytes (8 samples), low nibble first."""
    out = array.array("h")
    for start in range(0, len(body), block):
        piece = body[start:start + block]
        if len(piece) < 4 * channels:
            break
        decoded = []
        for channel in range(channels):
            sample, index = struct.unpack_from("<hB", piece, 4 * channel)
            index = min(index, 88)
            if channels == 1:
                data = piece[4:]
            else:
                data = b"".join(piece[at:at + 4]
                                for at in range(4 * channels + 4 * channel, len(piece), 4 * channels))
            decoded.append(_samples(sample, index, data))
        if channels == 1:
            out.extend(decoded[0])
        else:
            for frame in zip(*decoded):
                out.extend(frame)
    return out
