"""QR codes for the party server, written from the ISO/IEC 18004 model with the standard library.

A phone reads a barcode at a distance; it does not type "192.168.68.102:8123" on a soft keyboard.
So the room screen shows a square of dots, and the game ships no third-party code -- which is why
this encoder is written here instead of imported. One rule holds the whole project together:
`python server.py` on a clean machine, nothing to install, nothing to build.

Subset implemented: byte mode, error level M, versions 1..15. A join link is about 34 characters
and lands in version 3, so the ceiling is comfortable margin, not a target.

    python qr.py http://192.168.68.102:8123/r/ABCD out.png
"""

import struct
import sys
import zlib

# ---------------------------------------------------------------------- galois field
# GF(256) with the primitive polynomial the spec fixes: x^8 + x^4 + x^3 + x^2 + 1.
_PRIM = 0x11D
EXP = [0] * 512
LOG = [0] * 256


def _build_tables():
    x = 1
    for i in range(255):
        EXP[i] = x
        LOG[x] = i
        x <<= 1
        if x & 0x100:
            x ^= _PRIM
    for i in range(255, 512):
        EXP[i] = EXP[i - 255]


_build_tables()


def gmul(a, b):
    if a == 0 or b == 0:
        return 0
    return EXP[LOG[a] + LOG[b]]


_DIVISORS = {}


def rs_divisor(degree):
    """Generator polynomial of degree `degree`, without its leading 1 (descending remainder order)."""
    cached = _DIVISORS.get(degree)
    if cached is not None:
        return cached
    out = [0] * degree
    out[-1] = 1
    root = 1
    for _ in range(degree):
        for j in range(degree):
            out[j] = gmul(out[j], root)
            if j + 1 < degree:
                out[j] ^= out[j + 1]
        root = gmul(root, 2)
    _DIVISORS[degree] = out
    return out


def rs_remainder(data, degree):
    """Remainder of data / generator, i.e. the error-correction codewords of one block."""
    div = rs_divisor(degree)
    rem = [0] * degree
    for byte in data:
        factor = byte ^ rem[0]
        rem = rem[1:] + [0]
        for i in range(degree):
            rem[i] ^= gmul(div[i], factor)
    return rem


def bch(value, gen_bits, data_bits):
    """BCH(15,5) and BCH(18,6) share this: divide the generator out of the shifted value, then put it back."""
    width = gen_bits.bit_length() - 1
    rem = value << width
    for i in range(data_bits + width - 1, width - 1, -1):
        if (rem >> i) & 1:
            rem ^= gen_bits << (i - width)
    return (value << width) | rem


# ---------------------------------------------------------------------- spec tables
# Error level M, versions 1..15: (block count, total codewords, data codewords).
ECC_M = {
    1: [(1, 26, 16)],
    2: [(1, 44, 28)],
    3: [(1, 70, 44)],
    4: [(2, 50, 32)],
    5: [(2, 67, 43)],
    6: [(4, 43, 27)],
    7: [(4, 49, 31)],
    8: [(2, 60, 38), (2, 61, 39)],
    9: [(3, 58, 36), (2, 59, 37)],
    10: [(4, 69, 43), (1, 70, 44)],
    11: [(1, 80, 50), (4, 81, 51)],
    12: [(6, 58, 36), (2, 59, 37)],
    13: [(8, 59, 37), (1, 60, 38)],
    14: [(4, 64, 40), (5, 65, 41)],
    15: [(5, 65, 41), (5, 66, 42)],
}

_MIN_VERSION = 1
_MAX_VERSION = 15
# Level M is the two bits 00 in the format field.
_ECL_BITS_M = 0b00
_FORMAT_GEN = 0b10100110111        # x^10 + x^8 + x^5 + x^4 + x^2 + x + 1
_VERSION_GEN = 0b1111100100101     # degree 12, for versions 7 and up
_FORMAT_MASK_XOR = 0b101010000010010


def matrix_size(version):
    return version * 4 + 17


def blocks_of(version):
    """Flat list of (data codewords, correction codewords), shorter blocks first -- the interleave order."""
    out = []
    for count, total, data in ECC_M[version]:
        for _ in range(count):
            out.append((data, total - data))
    return out


def data_capacity(version):
    return sum(data for data, _ in blocks_of(version))


def count_bits(version):
    """Bits that carry the character count in byte mode: eight up to version 9, sixteen after."""
    return 8 if version < 10 else 16


def fits(version, length):
    return 4 + count_bits(version) + 8 * length <= data_capacity(version) * 8


# Centres of the alignment patterns, ISO/IEC 18004 Table E.1. The spacing is not a formula: the standard
# sets each row by hand, and version 15 is the one that trips up anyone who tries (20, 22, 22).
ALIGNMENT = {
    1: (),
    2: (6, 18),
    3: (6, 22),
    4: (6, 26),
    5: (6, 30),
    6: (6, 34),
    7: (6, 22, 38),
    8: (6, 24, 42),
    9: (6, 26, 46),
    10: (6, 28, 50),
    11: (6, 30, 54),
    12: (6, 32, 58),
    13: (6, 34, 62),
    14: (6, 26, 46, 66),
    15: (6, 26, 48, 70),
}


def alignment_positions(version):
    return ALIGNMENT[version]


# ---------------------------------------------------------------------- bit stream
def _append_bits(out, value, width):
    for i in range(width - 1, -1, -1):
        out.append((value >> i) & 1)


def encode_codewords(payload, version):
    """Byte-mode payload as the final codeword sequence: interleaved data, then interleaved corrections."""
    bits = []
    _append_bits(bits, 0b0100, 4)
    _append_bits(bits, len(payload), count_bits(version))
    for byte in payload:
        _append_bits(bits, byte, 8)

    capacity = data_capacity(version) * 8
    # The terminator is four zero bits, or whatever room is left if the message ends near the limit.
    for _ in range(min(4, capacity - len(bits))):
        bits.append(0)
    while len(bits) % 8:
        bits.append(0)
    codewords = [int("".join(str(b) for b in bits[i:i + 8]), 2) for i in range(0, len(bits), 8)]
    pad = [0xEC, 0x11]
    k = 0
    while len(codewords) < capacity:
        codewords.append(pad[k % 2])
        k += 1

    blocks = blocks_of(version)
    data_chunks = []
    ec_chunks = []
    at = 0
    for size, ecc in blocks:
        chunk = codewords[at:at + size]
        at += size
        data_chunks.append(chunk)
        ec_chunks.append(rs_remainder(chunk, ecc))

    out = []
    widest = max(len(chunk) for chunk in data_chunks)
    for i in range(widest):
        for chunk in data_chunks:
            if i < len(chunk):
                out.append(chunk[i])
    widest = max(len(chunk) for chunk in ec_chunks)
    for i in range(widest):
        for chunk in ec_chunks:
            if i < len(chunk):
                out.append(chunk[i])
    return out


def codeword_bits(codewords):
    bits = []
    for value in codewords:
        _append_bits(bits, value, 8)
    return bits


# ---------------------------------------------------------------------- matrix
# The eight data masks, numbered as the spec numbers them.
MASKS = [
    lambda r, c: (r + c) % 2 == 0,
    lambda r, c: r % 2 == 0,
    lambda r, c: c % 3 == 0,
    lambda r, c: (r + c) % 3 == 0,
    lambda r, c: (r // 2 + c // 3) % 2 == 0,
    lambda r, c: (r * c) % 2 + (r * c) % 3 == 0,
    lambda r, c: ((r * c) % 2 + (r * c) % 3) % 2 == 0,
    lambda r, c: ((r + c) % 2 + (r * c) % 3) % 2 == 0,
]


def _blank(size):
    return [[0] * size for _ in range(size)]


def build_grid(version, codewords):
    """Place the function patterns and the codewords, before masking.

    Returns (modules, reserved) with both indexed [row][col]; reserved marks the cells that belong to
    a pattern, because a mask may flip data only and those cells have to stay exactly as drawn.
    """
    size = matrix_size(version)
    modules = _blank(size)
    reserved = _blank(size)

    def draw(row, col, value, function=True):
        modules[row][col] = value
        if function:
            reserved[row][col] = 1

    def finder(top, left):
        # Seven by seven of rings around a centre, plus the one-module separator that keeps it clear
        # of everything else; the parts that would fall off the symbol are simply skipped.
        # Counted from the centre: the middle and the outer edge are dark, the ring between them is light.
        for r in range(-1, 8):
            for c in range(-1, 8):
                rr, cc = top + r, left + c
                if 0 <= rr < size and 0 <= cc < size:
                    ring = max(abs(r - 3), abs(c - 3))
                    draw(rr, cc, 1 if ring in (0, 1, 3) else 0)

    finder(0, 0)
    finder(0, size - 7)
    finder(size - 7, 0)

    # Timing patterns: alternating modules that let a reader find the grid between the finders.
    for i in range(size):
        if not reserved[6][i]:
            draw(6, i, 1 if i % 2 == 0 else 0)
        if not reserved[i][6]:
            draw(i, 6, 1 if i % 2 == 0 else 0)

    for r in alignment_positions(version):
        for c in alignment_positions(version):
            # The three corners where an alignment pattern would sit on a finder are left to the finder.
            if (r <= 8 and c <= 8) or (r <= 8 and c >= size - 9) or (r >= size - 9 and c <= 8):
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    ring = max(abs(dr), abs(dc))
                    draw(r + dr, c + dc, 1 if ring != 1 else 0)

    # Format information comes in two copies and both are reserved now, so no codeword lands on them.
    for i in range(9):
        reserved[8][i] = 1
        reserved[i][8] = 1
    for i in range(8):
        reserved[8][size - 1 - i] = 1
    for i in range(8):
        reserved[size - 1 - i][8] = 1
    if version >= 7:
        # Six by three blocks above the bottom-left finder and left of the top-right one.
        for r in range(6):
            for c in range(3):
                reserved[r][size - 11 + c] = 1
                reserved[size - 11 + c][r] = 1

    # Data runs in two-module-wide columns, right to left, zigzagging up and down. The pair that would
    # sit on the vertical timing column steps one further left, so the timing is never written over.
    bits = codeword_bits(codewords)
    index = 0
    right = size - 1
    while right >= 1:
        if right == 6:
            right = 5
        upward = ((right + 1) & 2) == 0
        for step in range(size):
            row = size - 1 - step if upward else step
            for offset in (0, 1):
                col = right - offset
                if reserved[row][col]:
                    continue
                bit = bits[index] if index < len(bits) else 0
                index += 1
                modules[row][col] = bit
        right -= 2
    return modules, reserved


def apply_mask(modules, reserved, mask, version):
    size = matrix_size(version)
    out = [row[:] for row in modules]
    flip = MASKS[mask]
    for r in range(size):
        for c in range(size):
            if not reserved[r][c] and flip(r, c):
                out[r][c] ^= 1
    return out


def draw_format_info(modules, version, mask):
    size = matrix_size(version)
    value = bch((_ECL_BITS_M << 3) | mask, _FORMAT_GEN, 5) ^ _FORMAT_MASK_XOR
    for i in range(15):
        bit = (value >> i) & 1
        if i < 6:
            modules[i][8] = bit
        elif i == 6:
            modules[7][8] = bit
        elif i == 7:
            modules[8][8] = bit
        elif i == 8:
            modules[8][7] = bit
        else:
            modules[8][14 - i] = bit
        if i < 8:
            modules[8][size - 1 - i] = bit
        else:
            modules[size - 15 + i][8] = bit
    modules[size - 8][8] = 1          # the dark module the reader uses as a fixed point


def draw_version_info(modules, version):
    if version < 7:
        return
    size = matrix_size(version)
    value = bch(version, _VERSION_GEN, 6)
    for i in range(18):
        bit = (value >> i) & 1
        row = i // 3
        col = size - 11 + i % 3
        modules[row][col] = bit       # top-right block
        modules[col][row] = bit       # bottom-left block


_FINDER_PATTERN = "1011101"


def finder_pattern_penalty(line):
    """Penalty rule 3: the finder-like 1:1:3:1:1 run counts once per line position.

    A hit only counts when the pattern is faced by four light modules; a run that is shorter
    because the pattern touches the edge of the symbol satisfies the rule as well, since there
    is no room for the light area. The next search position depends on the outcome: after a
    counted hit the following candidate starts past the pattern, after an uncounted one four
    modules on -- a light-dark boundary can never be part of a hit, so nothing is skipped.
    """
    joined = "".join(str(v) for v in line)
    edge = len(joined)
    total = 0
    start = joined.find(_FINDER_PATTERN)
    while start != -1:
        stop = start + 7
        before = joined[max(start - 4, 0):start]
        after = joined[stop:stop + 4]
        if "1" not in before or "1" not in after:
            total += 40
            start = joined.find(_FINDER_PATTERN, stop)
        else:
            start = joined.find(_FINDER_PATTERN, start + 4)
    return total


def score(modules):
    """The four penalty rules; the smallest total wins, and ties keep the lower mask number."""
    size = len(modules)
    total = 0
    rows = modules
    cols = [[modules[r][c] for r in range(size)] for c in range(size)]
    for line in rows + cols:
        # Rule 1: a run of five same-colour modules costs three, and each extra module three more.
        run = 1
        for i in range(1, size):
            if line[i] == line[i - 1]:
                run += 1
            else:
                if run >= 5:
                    total += 3 + (run - 5)
                run = 1
        if run >= 5:
            total += 3 + (run - 5)
        # Rule 3: the finder-like pattern and its neighbours.
        total += finder_pattern_penalty(line)
    # Rule 2: every two by two block of one colour costs three.
    for r in range(size - 1):
        for c in range(size - 1):
            v = modules[r][c]
            if v == modules[r][c + 1] == modules[r + 1][c] == modules[r + 1][c + 1]:
                total += 3
    # Rule 4: staying near half dark keeps the symbol readable under uneven print or exposure.
    dark = sum(sum(row) for row in modules)
    ratio = dark * 100 / (size * size)
    low = int(ratio // 5) * 5
    steps = min(abs(low - 50), abs(low + 5 - 50)) // 5
    total += steps * 10
    return total


def symbol(base, reserved, version, mask):
    """The finished module grid for one mask choice: masked data plus format and version fields."""
    modules = apply_mask(base, reserved, mask, version)
    draw_format_info(modules, version, mask)
    draw_version_info(modules, version)
    return modules


def pick_mask(base, reserved, version):
    """The mask with the smallest penalty, per ISO/IEC 18004 Table 11; ties keep the lower number.

    The penalty is evaluated on the masked data alone: clause 7.8 draws the format and version
    fields only after the winning mask is known, so scoring them would rank the candidates by a
    symbol that does not exist yet.
    """
    scores = [score(apply_mask(base, reserved, mask, version)) for mask in range(8)]
    best = min(range(8), key=lambda m: scores[m])
    return best, scores


def encode(text, version=None, mask=None, max_version=_MAX_VERSION):
    """Return (version, size, modules) for `text` -- modules is a list of rows of 0 and 1."""
    payload = text.encode("utf-8") if isinstance(text, str) else bytes(text)
    if not payload:
        raise ValueError("nothing to encode")
    chosen = version
    if chosen is None:
        for v in range(_MIN_VERSION, max_version + 1):
            if fits(v, len(payload)):
                chosen = v
                break
        else:
            raise ValueError(f"{len(payload)} bytes needs a version above {max_version}")
    elif not fits(chosen, len(payload)):
        raise ValueError(f"{len(payload)} bytes does not fit version {chosen}")

    codewords = encode_codewords(payload, chosen)
    base, reserved = build_grid(chosen, codewords)
    best = mask if mask is not None else pick_mask(base, reserved, chosen)[0]
    return chosen, matrix_size(chosen), symbol(base, reserved, chosen, best)


# ---------------------------------------------------------------------- png
def png_bytes(modules, scale=8, quiet=4):
    """A one-bit-per-pixel grayscale PNG of `modules`, with the four-module quiet zone a reader needs."""
    size = len(modules)
    edge = (size + 2 * quiet) * scale
    margin = bytes([0xFF] * (quiet * scale))
    band = bytes([0xFF] * edge)
    rows = []
    for r in range(size + 2 * quiet):
        if r < quiet or r >= quiet + size:
            line = band
        else:
            cells = bytearray()
            for value in modules[r - quiet]:
                cells.extend(bytes([0x00 if value else 0xFF]) * scale)
            line = margin + bytes(cells) + margin
        for _ in range(scale):
            rows.append(b"\x00" + line)
    raw = b"".join(rows)

    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF))

    header = struct.pack(">IIBBBBB", edge, edge, 8, 0, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def png_for(text, scale=8, quiet=4, **kwargs):
    _version, _size, modules = encode(text, **kwargs)
    return png_bytes(modules, scale=scale, quiet=quiet)


def ascii_art(modules):
    """The symbol as text, for reading a generated code with your eyes in a terminal."""
    light = "\u2800"
    lines = []
    for row in modules:
        lines.append("".join("\u2588\u2588" if v else light for v in row).rstrip(light))
    return "\n".join(l or light for l in lines)


if __name__ == "__main__":  # pragma: no cover - manual check: python qr.py <text> [out.png]
    if len(sys.argv) < 2:
        print(__doc__)
        raise SystemExit(2)
    target = sys.argv[1]
    _v, _s, _m = encode(target)
    print(f"version {_v}, {_s}x{_s} modules")
    print(ascii_art(_m))
    if len(sys.argv) > 2:
        with open(sys.argv[2], "wb") as handle:
            handle.write(png_bytes(_m, scale=8))
        print(f"png -> {sys.argv[2]}")
