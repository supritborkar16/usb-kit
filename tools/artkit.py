"""Shared tools for drawing themes: easing, pixels to terminal cells, saving, sounds, previews.

Frame files are gzipped UTF-8: a line "F" starts a frame, and every other line is
"row;col;text" (1-based), holding only the part of that row that changed.
Standard library only, so the Python on the stick can run it.
"""
import gzip
import math
import random
import struct
import wave
import zlib
from multiprocessing import Pool
from pathlib import Path

THEMES = Path(__file__).resolve().parent.parent / "KIT" / "themes"
W, H = 120, 29                 # full screen in character cells; one cell = 2 stacked pixels
R = 19.5                       # radius of the core in pixels
HOME = (21.5, 23.5)            # core centre in the menu (row 3, col 3, 40x20 cells)
FRAMES, HIT = 125, 62          # length of an opening, and the frame where everything ignites.
                               # The launcher writes the title over the last 29 frames.
TAU = math.tau
BLACK = (0, 0, 0)

def clamp(v, lo=0.0, hi=1.0):
    return max(lo, min(hi, v))


def ease(v):
    v = clamp(v)
    return v * v * (3 - 2 * v)


def band(r, lo, hi, soft):
    return clamp((r - lo) / soft + 0.5) * clamp((hi - r) / soft + 0.5)


def quant(rgb):
    return tuple(min(255, int(clamp(c, 0, 255) / 17 + 0.5) * 17) for c in rgb)


def to_cells(px, w, h):
    cells = []
    for row in range(h):
        line = []
        for x in range(w):
            top, bottom = px[row * 2][x], px[row * 2 + 1][x]
            # Black is only ever a background, so the launcher can swap it for a see-through one.
            if top == bottom:
                line.append((" ", None, top))
            elif top == BLACK:
                line.append(("▄", bottom, BLACK))
            else:
                line.append(("▀", top, bottom))
        cells.append(line)
    return cells


def encode(cells):
    out, fg, bg = [], None, None
    for ch, f, b in cells:
        if b != bg:
            out.append("\x1b[48;2;%d;%d;%dm" % b)
            bg = b
        if f is not None and f != fg:
            out.append("\x1b[38;2;%d;%d;%dm" % f)
            fg = f
        out.append(ch)
    return "".join(out) + "\x1b[48;2;0;0;0m"


def save(path, frames, row0, col0, delta):
    lines, prev = [], None
    for frame in frames:
        lines.append("F")
        for r, row in enumerate(frame):
            lo, hi = 0, len(row) - 1
            if delta and prev:
                changed = [c for c in range(len(row)) if row[c] != prev[r][c]]
                if not changed:
                    continue
                lo, hi = changed[0], changed[-1]
            lines.append(f"{row0 + r};{col0 + lo};{encode(row[lo:hi + 1])}")
        prev = frame
    data = "\n".join(lines).encode("utf-8")
    path.parent.mkdir(parents=True, exist_ok=True)
    packed = gzip.compress(data, 9, mtime=0)
    path.write_bytes(packed)
    print(f"  {path.name}: {len(frames)} frames, {len(packed) // 1024} KB, {len(data) // len(frames) // 1024} KB per frame unpacked")


# ---------------------------------------------------------------- scenes made of core() and backdrop()
def stage(f):
    """Where the core is during an opening: centre x, centre y, and how far the move home has got."""
    slide = ease((f - 82) / 24)
    return 59.5 + (HOME[0] - 59.5) * slide, 28.5 + (HOME[1] - 28.5) * slide, slide


def shade(paint, w, h, n):
    """Calls paint(x, y) for n x n points inside every pixel and averages them."""
    offs = [(i + 0.5) / n - 0.5 for i in range(n)]
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            r = g = b = 0.0
            for oy in offs:
                for ox in offs:
                    c = paint(x + ox, y + oy)
                    r += min(c[0], 255); g += min(c[1], 255); b += min(c[2], 255)
            row.append(quant((r / n / n, g / n / n, b / n / n)))
        px.append(row)
    return px


def core_frame(job):
    scene, f = job
    size = 1 / R
    return to_cells(shade(lambda x, y: scene.core((x - 19.5) / R, (y - 19.5) / R, size, f / scene.LOOP, {}), 40, 40, 3), 40, 20)


def opening_frame(job):
    scene, f = job
    cells = to_cells(shade(scene.opening(f), W, H * 2, 2), W, H)
    if hasattr(scene, "decorate"):
        scene.decorate(cells, f)
    return cells


def closing_frame(job):
    """The core collapses into a line of light."""
    scene, f = job
    if f >= 26:
        return to_cells([[BLACK] * W for _ in range(H * 2)], W, H)
    scale = max(0.04, 1 - ease(f / 16))
    flash = 1.4 * math.exp(-(((f - 16) / 2.5) ** 2))

    def paint(x, y):
        dx, dy = x - HOME[0], y - HOME[1]
        col = scene.core(dx / R / scale, dy / R / scale, 1 / R / scale, f / scene.LOOP, {}) if f < 17 else BLACK
        v = flash * math.exp(-abs(dy) / 0.8) * math.exp(-abs(dx) / (10 + 5 * f))
        return [c + t * v for c, t in zip(col, scene.FLASH)]
    return to_cells(shade(paint, W, H * 2, 1), W, H)


class SceneRef:
    """Lets worker processes import a scene by name (modules cannot be sent to them)."""
    def __init__(self, name):
        self.name = name

    def __getattr__(self, item):
        import importlib
        if item.startswith("__") or item == "name":
            raise AttributeError(item)
        return getattr(importlib.import_module("scenes." + self.name), item)


def build(name, folder):
    """Renders every file of a theme whose scene has core() and opening()."""
    scene = SceneRef(name)
    with Pool() as pool:
        save(folder / "core.gz", pool.map(core_frame, [(scene, f) for f in range(scene.LOOP)]), 3, 3, False)
        save(folder / "opening.gz", pool.map(opening_frame, [(scene, f) for f in range(FRAMES)], 1), 1, 1, True)
        save(folder / "closing.gz", pool.map(closing_frame, [(scene, f) for f in range(27)]), 1, 1, True)
    scene.sounds(folder)


# ---------------------------------------------------------------- drawing helpers
def add(col, tint, v):
    """Adds light of colour `tint` at strength v."""
    return (col[0] + tint[0] * v, col[1] + tint[1] * v, col[2] + tint[2] * v)


GLYPHS = [g.split("/") for g in (          # an invented script, 3 wide and 5 tall
    "###/#.#/#.#/#.#/#.#", "#.#/#.#/###/..#/##.", ".##/#../##./#../###", "#.#/###/#.#/#.#/#.#",
    "##./.#./.#./.#./.##", "###/..#/.##/..#/###", "#../#.#/#.#/#.#/###", ".#./###/.#./#.#/#.#",
)]


def glyph(index, gx, gy):
    """Is there ink at (gx, gy) of a letter? Both run 0 to 1; gy 0 is the top. A quarter of gx is the gap."""
    x, y = int(gx * 4), int(gy * 5)
    return 0 <= x < 3 and 0 <= y < 5 and GLYPHS[index % len(GLYPHS)][y][x] == "#"


_grid = random.Random(11)
_GRID = [[_grid.random() for _ in range(64)] for _ in range(64)]


def noise(x, y):
    """Smooth random value from 0 to 1 that repeats every 64 units."""
    x0, y0 = math.floor(x), math.floor(y)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _GRID[y0 % 64], _GRID[(y0 + 1) % 64]
    x0, x1 = x0 % 64, (x0 + 1) % 64
    top = a[x0] + (a[x1] - a[x0]) * fx
    return top + (b[x0] + (b[x1] - b[x0]) * fx - top) * fy


# ---------------------------------------------------------------- sound
RATE = 22050


def save_wav(path, seconds, sample):
    data = [sample(i / RATE) for i in range(int(seconds * RATE))]
    peak = max(abs(v) for v in data) or 1
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v / peak * 21000)) for v in data))
    print(f"  {path.name}")


# ---------------------------------------------------------------- preview
def preview(path, out, picks, cols):
    """Writes chosen frames of a .gz file side by side into a PNG, to check a scene without a terminal."""
    grid = [[BLACK] * W for _ in range(H * 2)]
    shots, frames = [], gzip.decompress(path.read_bytes()).decode("utf-8").split("F\n")[1:]
    picks = [p % len(frames) for p in picks]
    for n, frame in enumerate(frames):
        for line in frame.splitlines():
            row, col, text = line.split(";", 2)
            y, x, fg, bg, i = (int(row) - 1) * 2, int(col) - 1, BLACK, BLACK, 0
            while i < len(text):
                if text[i] == "\x1b":
                    end = text.index("m", i)
                    kind, _, *rgb = map(int, text[i + 2:end].split(";"))
                    if kind == 38:
                        fg = tuple(rgb)
                    else:
                        bg = tuple(rgb)
                    i = end + 1
                    continue
                ch = text[i]
                mix = tuple((a + b * 2) // 3 for a, b in zip(fg, bg))     # letters look about this bright
                grid[y][x] = bg if ch in " ▄" else fg if ch in "▀█" else mix
                grid[y + 1][x] = bg if ch in " ▀" else fg if ch in "▄█" else mix
                x, i = x + 1, i + 1
        if n in picks:
            shots.append([row[:] for row in grid])
    zoom, raw = 4, bytearray()
    for i in range(0, len(shots), cols):
        group = shots[i:i + cols] + [[[BLACK] * W] * (H * 2)] * (cols - len(shots[i:i + cols]))
        for y in range(H * 2):
            line = b"".join(bytes(c) * zoom for s in group for c in s[y])
            raw += (b"\0" + line) * zoom
    width, height = W * zoom * cols, len(raw) // (W * zoom * cols * 3 + 1)

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))
    out.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b""))
