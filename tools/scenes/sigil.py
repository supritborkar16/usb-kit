"""Sigil: a burning script writes itself around a white ring, then a star ignites inside it."""
import math
import random

from artkit import FRAMES, HIT, R, TAU, add, band, clamp, ease, glyph, save_wav, stage

LOOP = 120
FLASH = (255, 200, 90)
LETTERS = 24
_rng = random.Random(5)
RAYS = [((i + _rng.uniform(-0.3, 0.3)) / 14, _rng.uniform(0.5, 1), _rng.randint(1, 3), _rng.random()) for i in range(14)]


def core(u, v, size, p, k):
    """k can hold: written, ring and star (each 0 to 1), and reach (length of the rays)."""
    r = math.hypot(u, v)
    reach = k.get("reach", 0.56)
    if r > max(1.05, reach):
        return (0, 0, 0)
    a = math.atan2(v, u) / TAU
    ring, star, written = k.get("ring", 1), k.get("star", 1), k.get("written", 1)
    col = add((0, 0, 0), (34, 28, 25), band(r, -1, 1.0, size * 3) * ring)

    if star > 0:
        light = 0.0
        if r < reach:
            for angle, length, beat, phase in RAYS:
                off = (a - angle + 0.5) % 1 - 0.5
                if abs(off) < 0.12:
                    fade = 1 - r / (reach * length)
                    if fade > 0:
                        d = r * math.sin(off * TAU) / (size * 0.55)
                        light += fade * math.exp(-d * d) * (0.75 + 0.35 * math.sin(TAU * (p * beat + phase)))
        col = add(col, (235, 205, 60), light * star)
        col = add(col, (255, 245, 170), star * (1.5 * math.exp(-((r / 0.075) ** 2)) + 0.35 * math.exp(-r * 9)))

    if ring > 0:                                             # a hand-cut ring, never quite round
        edge = 0.6 + 0.014 * math.cos(TAU * 13 * a) + 0.012 * math.sin(TAU * (5 * a + p)) + 0.35 * (1 - ring)
        d = abs(r - edge)
        col = add(col, (255, 250, 240), 1.3 * ring * clamp((0.062 - d) / size + 0.5))
        col = add(col, (120, 70, 25), 0.6 * ring * math.exp(-max(0, d - 0.06) * 16))

    if written > 0 and 0.7 < r < 1.02:                       # the script, written clockwise from the top
        turn = (a + 0.25) % 1
        if turn < written:
            col = add(col, (150, 95, 20), 0.55 * (band(r, 0.985, 1.005, size) + band(r, 0.705, 0.72, size)))
            place = ((a + p / 3) % 1) * LETTERS              # 8 letters, three times: a third of a turn repeats
            if glyph(int(place), place % 1, (0.965 - r) / 0.225):
                heat = ((a - p) % 1) ** 5
                fresh = math.exp(-(written - turn) * 14) if written < 1 else 0
                col = add(col, (255, 125 + 110 * max(heat, fresh), 12 + 120 * max(heat, fresh)), 1)
    return col


def opening(f):
    cx, cy, slide = stage(f)
    scale = R * (1.42 - 0.42 * slide)
    since = f - HIT
    hot = math.exp(-since / 7) if since >= 0 else 0
    k = {
        "star": 0.7 * ease(f / 10) if since < 0 else 1 + hot,
        "written": clamp((f - 12) / 44) ** 0.8,
        "ring": ease((f - HIT + 3) / 5),
        "reach": 0.05 + 0.5 * ease(f / 40) + 3.2 * hot + 0.01 * max(0, 1 - f / HIT) * math.sin(f * 2.3),
    }
    p = (f - FRAMES) / LOOP

    def paint(x, y):
        dx, dy = x - cx, y - cy
        col = core(dx / scale, dy / scale, 1 / scale, p, k)
        if since >= 0 and since < 34:
            d = math.hypot(dx, dy)
            left = 1 - since / 34
            col = add(col, (255, 170, 60), left * math.exp(-(((d - since * 3) / 2.2) ** 2)))
            col = add(col, (255, 230, 180), 1.2 * math.exp(-since / 3) * math.exp(-d / 40))
        return col
    return paint


def sounds(folder):
    hit, low, rng = HIT / 25, [0.0], random.Random(5)

    def sample(t):
        if t < hit:                                          # a scratching pen over a rising hum
            low[0] += 0.5 * (rng.uniform(-1, 1) - low[0])
            stroke = max(0, math.sin(TAU * 5.5 * t)) ** 3 * clamp(t * 2)
            return 0.35 * stroke * low[0] + 0.35 * (t / hit) ** 2 * (math.sin(TAU * 73.4 * t) + 0.6 * math.sin(TAU * 110.3 * t))
        u = t - hit
        out = 1.0 * math.exp(-3 * u) * math.sin(TAU * (48 * u + 7 * (1 - math.exp(-9 * u))))
        for n, hz in enumerate((146.8, 220, 293.7, 440, 587.3)):
            out += 0.2 / (1 + n * 0.4) * math.exp(-(0.9 + n * 0.3) * u) * math.sin(TAU * hz * u)
        return out * clamp((5.2 - t) * 2)
    save_wav(folder / "opening.wav", 5.2, sample)
