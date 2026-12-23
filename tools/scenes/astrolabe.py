"""Astrolabe: rings of an old star clock lock into place around the Earth at night, in a storm."""
import math
import random

from artkit import FRAMES, HIT, R, TAU, add, band, clamp, ease, glyph, noise, save_wav, stage

LOOP = 120
FLASH = (255, 246, 215)
IVORY = (240, 230, 198)
# 48 columns of 7.5 degrees starting at 180 west, 16 rows of 11.25 degrees from the north pole.
EARTH = [
    "............###..######.........................",
    "......#...#####.#######.......##....#########...",
    "..#################.####...#.##################.",
    ".####.############...#.....#################.##.",
    "........##########........##################....",
    ".........########........########.########.#....",
    "..........####...........####..##########.......",
    "...........##.#.........#########.##.###........",
    ".............####.......#########..#..#.#.......",
    "..............#####.........#####......##.##....",
    "..............#####..........###..........##....",
    "...............###...........###.#......####....",
    "...............##............##.........#####...",
    "...............##.........................#...#.",
    "...............#................................",
    "......####################################......",
]
STARS = [                                                    # small constellations: points joined in order
    ((0.1, 0.7), (0.35, 0.25), (0.6, 0.55), (0.9, 0.2)),
    ((0.15, 0.2), (0.3, 0.8), (0.7, 0.75), (0.85, 0.25), (0.45, 0.35)),
    ((0.1, 0.4), (0.45, 0.6), (0.5, 0.15), (0.9, 0.85)),
    ((0.2, 0.85), (0.2, 0.3), (0.55, 0.15), (0.8, 0.5), (0.55, 0.85)),
]


def near_line(x, y, points, wide):
    """Distance to a chain of lines. x is stretched by `wide` so that distances are even."""
    best = 9.0
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        ax, bx = x0 * wide, x1 * wide
        t = clamp(((x * wide - ax) * (bx - ax) + (y - y0) * (y1 - y0)) / ((bx - ax) ** 2 + (y1 - y0) ** 2))
        best = min(best, math.hypot(x * wide - ax - t * (bx - ax), y - y0 - t * (y1 - y0)))
    return best


def earth(x, y, p, lights):
    z = math.sqrt(max(0, 1 - x * x - y * y))
    lat = math.asin(clamp(y, -1, 1)) / math.pi + 0.5
    lon = (math.atan2(x, z) / TAU + 0.72 + p) % 1            # turns once per loop
    if EARTH[min(15, int(lat * 16))][int(lon * 48) % 48] != "#":
        return add((0, 0, 0), (20, 24, 26), z)
    city = noise(lon * 64, lat * 32 + 7) ** 2 * (1.7 if 0.15 < lat < 0.6 else 0.7)
    return add((52 * z, 47 * z, 38 * z), (255, 225, 150), city * lights * (0.4 + 0.6 * z))


def core(u, v, size, p, k):
    """k can hold: spin (extra turns per ring), rings (how many are lit, 0 to 4), lights and globe."""
    r = math.hypot(u, v)
    if r > 1.03:
        return (0, 0, 0)
    a = math.atan2(v, u) / TAU
    spin, rings = k.get("spin", 0), k.get("rings", 4)
    globe = k.get("globe", 1)
    if r < 0.45:
        if r < 0.4:
            col = earth(u / 0.4, v / 0.4, p, k.get("lights", 1))
            return tuple(c * globe for c in col)
        return add((0, 0, 0), (135, 130, 108), globe * (1 - (r - 0.4) / 0.07))
    line = band(r, 0.655, 0.67, size) + band(r, 0.89, 0.9, size)
    col = add((0, 0, 0), IVORY, 0.5 * line * clamp(rings))

    on = clamp(rings)
    if 0.45 < r < 0.66 and on:
        place = ((a - p / 2 - spin) % 1) * 8                 # 4 patterns, twice
        d = near_line(place % 1, (0.64 - r) / 0.17, STARS[int(place) % 4], 2.4)
        col = add(col, IVORY, 1.15 * on * clamp((0.14 - d) / 0.1))
    on = clamp(rings - 1)
    if 0.67 < r < 0.885 and on:
        place = ((a + p / 4 + spin * 1.7) % 1) * 24          # 3 white, 3 black, four times
        i = int(place)
        white = i % 6 < 3
        plate = band(r, 0.675, 0.865, size)
        ink = glyph(i % 6 + 2, (place % 1) * 1.15 - 0.15, (0.85 - r) / 0.16)
        col = add(col, IVORY, on * plate * ((0.5 if ink else 1.0) if white else (0.4 if ink else 0)))
    on = clamp(rings - 2)
    if r > 0.9 and on:
        place = ((a - p / 12 - spin * 0.6) % 1) * 36
        deep = 0.915 if int(place) % 3 == 0 else 0.95
        if place % 1 < 0.4:
            col = add(col, IVORY, 0.8 * on * band(r, deep, 0.995, size))
    return col


def opening(f):
    cx, cy, slide = stage(f)
    scale = R * (1.45 - 0.45 * slide)
    since = f - HIT
    late = 1 - clamp(f / HIT)
    k = {
        "spin": 1.1 * late ** 2.2,
        "rings": clamp((f - 14) / 40) * 4,
        "globe": ease((f - 4) / 18),
        "lights": ease((f - 34) / 26) + (1.2 * math.exp(-since / 6) if since >= 0 else 0),
    }
    p = (f - FRAMES) / LOOP
    storm = ease(f / 20) * (1 - ease((f - 76) / 24))
    beat = max(math.exp(-((f - t) % 1000) / 2.5) for t in (24, 41, HIT))     # lightning

    def paint(x, y):
        dx, dy = x - cx, y - cy
        col = core(dx / scale, dy / scale, 1 / scale, p, k)
        r = math.hypot(dx, dy) / scale
        if storm > 0 and r > 1.03:
            out = clamp((r - 1.05) / 0.9)                    # clouds gather at the sides
            sx, sy = abs(dx) / 13 - f / 26, dy / 11
            bend = noise(sx * 0.6 + 5, sy * 0.6 + f / 40)
            vein = 1 - abs(2 * noise(sx + 2.4 * bend, sy + 2.4 * bend) - 1)
            fine = 1 - abs(2 * noise(sx * 2.3 + 20, sy * 2.3 + 3 * bend) - 1)
            cloud = (0.65 * vein ** 5 + 0.35 * fine ** 4) * out
            bolt = clamp((vein * fine - 0.8) * 7) * clamp((r - 1.05) * 6)
            col = add(col, (225, 215, 188), storm * (0.8 * cloud + 0.25 * cloud * beat))
            col = add(col, (255, 250, 230), storm * bolt * beat)
        if since >= 0:
            d = r * scale
            col = add(col, FLASH, 0.9 * math.exp(-since / 3) * math.exp(-d / 45))
            if since < 30:
                col = add(col, IVORY, 0.7 * (1 - since / 30) * math.exp(-(((d - scale - since * 2.6) / 1.8) ** 2)))
        return col
    return paint


SCRIPT = "a7:v'n;x~c^r=u\"z<e|>s+m"


def decorate(cells, f):
    """Faint handwriting in the dark around the rings: real characters, not pixels."""
    seen = ease((f - 26) / 20) * (1 - ease((f - 80) / 14))
    if seen <= 0:
        return
    cx, cy, _ = stage(f)
    for row, line in enumerate(cells):
        for x, (_, _, back) in enumerate(line):
            r = math.hypot(x - cx, row * 2 + 0.5 - cy) / R
            if row % 2 or r < 1.52 or (x * 7 + row * 13) % 23 < 5 or max(back) > 60:
                continue
            glow = int(seen * (95 if (x + row * 5 - f) % 61 < 4 else 50) / 17 + 0.5) * 17
            if glow == 0:
                continue
            line[x] = (SCRIPT[(x * 5 + row * 11 + x * x // 3) % len(SCRIPT)], (glow, glow, int(glow * 0.8 / 17) * 17), back)


def sounds(folder):
    hit, low, rng = HIT / 25, [0.0, 0.0], random.Random(3)

    def sample(t):
        low[0] += 0.03 * (rng.uniform(-1, 1) - low[0])       # wind
        out = 1.6 * low[0] * clamp(t) * (0.6 + 0.4 * math.sin(TAU * 0.4 * t)) * (1 if t < hit else math.exp(-1.2 * (t - hit)))
        for n in range(26):                                  # clockwork that slows down as the rings settle
            u = t - hit * (n / 26) ** 0.62
            if 0 <= u < 0.05:
                out += 0.32 * math.exp(-130 * u) * math.sin(TAU * (1900 if n % 2 else 1400) * u)
        for start in (24 / 25, 41 / 25, hit):                # thunder
            u = t - start
            if u >= 0:
                out += (1.0 if start == hit else 0.45) * math.exp(-3.2 * u) * (math.sin(TAU * (38 * u + 5 * (1 - math.exp(-9 * u)))) + 2.2 * low[0])
        if t >= hit:                                         # one bell
            u = t - hit
            for n, (ratio, level) in enumerate(((1, 1), (2, 0.6), (2.4, 0.5), (3, 0.3), (4.5, 0.2))):
                out += 0.32 * level * math.exp(-(0.9 + 0.5 * n) * u) * math.sin(TAU * 164.8 * ratio * u)
        return out * clamp((5.2 - t) * 2)
    save_wav(folder / "opening.wav", 5.2, sample)
