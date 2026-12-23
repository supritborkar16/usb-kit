"""Prism: a fall through a teal and gold kaleidoscope that folds itself into a sun."""
import math
import random

from artkit import FRAMES, HIT, R, TAU, add, band, clamp, ease, glyph, noise, save_wav, stage

LOOP = 120
FLASH = (255, 225, 120)
LETTERS = 24
PALETTE = [(4, 34, 40), (10, 120, 105), (30, 190, 130), (225, 165, 30), (255, 215, 90), (35, 60, 150), (120, 60, 130), (6, 70, 80)]


def glass(r, a, p):
    """Mirrored coloured glass. Sliding outwards by whole turns of p keeps it looping."""
    fold = abs((a * 12) % 1 - 0.5) * 2
    depth = math.log(r + 0.06)
    one = math.sin(5.5 * depth + 3.2 * fold - TAU * p * 2)
    two = math.sin(9 * depth - 4.1 * fold - TAU * p * 3 + 1)
    three = math.sin(3 * depth + 7 * fold + TAU * p + 2 * one)
    place = (one + two * 0.6 + three + 2.6) / 5.2 * len(PALETTE)
    i = int(place)
    lo, hi = PALETTE[i % len(PALETTE)], PALETTE[(i + 1) % len(PALETTE)]
    t = ease((place - i) * 1.6 - 0.3)
    gleam = 0.35 + 0.9 * max(0, two * three) + 1.1 * max(0, one * two - 0.45)
    return tuple((x + (y - x) * t) * gleam for x, y in zip(lo, hi))


def sparks(r, a, p):
    """Many thin rays of uneven length."""
    v = max(0, math.sin(TAU * 21 * a + 1.5 * math.sin(TAU * (3 * a + p)))) ** 14
    return v * (0.45 + 0.55 * math.sin(TAU * (5 * a - p)) ** 2)


def core(u, v, size, p, k):
    """k can hold: sun and script (0 to 1), and rays (how far they leave the ring)."""
    r = math.hypot(u, v)
    if r > 1.05:
        return (0, 0, 0)
    a = math.atan2(v, u) / TAU
    sun, script = k.get("sun", 1), k.get("script", 1)
    col = (0, 0, 0)
    if r > 0.8:
        g = glass(r * 1.4, a + p / 12, p)
        rim = band(r, 0.86, 1.0, size)
        col = add(col, g, 1.25 * rim)
    if sun > 0:
        inside = band(r, -1, 0.5, size * 2)
        dust = noise(u * 16 + 9, v * 16 + 9 + 3 * math.sin(TAU * p)) ** 3
        col = add(col, (150, 92, 12), sun * inside * (0.5 + 1.4 * dust))
        col = add(col, (255, 220, 110), sun * sparks(r, a, p) * clamp(1 - r / 0.56) * 1.3)
        col = add(col, (255, 238, 170), sun * (1.5 * math.exp(-((r / 0.12) ** 2)) + 0.5 * math.exp(-r * 7)))
        edge = 0.5 + 0.012 * math.cos(TAU * (14 * a)) + 0.008 * math.sin(TAU * (3 * a - 2 * p))
        d = abs(r - edge)
        col = add(col, (255, 248, 215), 1.4 * sun * clamp((0.045 - d) / size + 0.5))
        col = add(col, (235, 160, 30), 0.7 * sun * math.exp(-max(0, d - 0.04) * 20))
    if script > 0 and 0.58 < r < 0.86:
        place = ((a - p / 3) % 1) * LETTERS
        if glyph(int(place) * 3 + 1, place % 1, (0.83 - r) / 0.215):
            col = add(col, (235, 135 + 60 * math.sin(TAU * (2 * a + p)), 20), script)
    return col


def opening(f):
    cx, cy, slide = stage(f)
    scale = R * (1.3 - 0.3 * slide)
    since = f - HIT
    hot = math.exp(-since / 8) if since >= 0 else 0
    sun = 0.12 * ease(f / 30) if since < 0 else 1.0
    show = ease((f - 1) / 16)
    close = ease((f - 74) / 24)                              # the glass is drawn back into the rim
    p = (f - FRAMES) / LOOP
    rush = -0.9 * ease(f / HIT) * (1 - clamp(f / HIT) * 0.5) + 0.45
    k = {"sun": sun, "script": ease(since / 14)}

    def paint(x, y):
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy)
        r = d / scale
        a = math.atan2(dy, dx) / TAU
        col = core(dx / scale, dy / scale, 1 / scale, p, k) if since >= -1 else (0, 0, 0)
        if close < 1:
            limit = 4.2 * (1 - close) + close
            cover = show * clamp((limit - r) * 2) * (1 - 0.35 * close)
            if since >= 0:
                cover *= clamp((r - 0.95) * 8)               # keep the finished core clear
            if cover > 0:
                g = glass(r * 0.9, a + 0.25 * rush + 0.05 * math.sin(r * 2 + f / 9), f / 48 + rush)
                centre = 1 - 0.75 * math.exp(-r * 2) if since < 0 else 1
                col = add(col, g, 0.85 * cover * centre)
        if since < 0:
            col = add(col, (255, 215, 110), 1.2 * math.exp(-((r / (0.03 + 0.16 * ease(f / HIT))) ** 2)) * show)
        ray = sparks(r, a, p * 2)
        long = (0.25 * ease((f - 20) / 40) if since < 0 else 0.35 + hot) * (1 - close)
        if long > 0 and (since < 0 or r > 0.5):
            col = add(col, (255, 205, 80), ray * long * math.exp(-r * (0.9 - 0.5 * hot)))
        if hot:
            col = add(col, (255, 235, 170), 1.3 * math.exp(-since / 3.5) * math.exp(-d / 50))
        return col
    return paint


def sounds(folder):
    hit = HIT / 25
    bells = [(random.Random(i).uniform(0.1, hit - 0.3), hz) for i, hz in enumerate((523, 659, 784, 988, 1175, 1319, 1568, 1976) * 2)]

    def sample(t):
        out = 0.0
        for start, hz in bells:
            if 0 < t - start < 1.6:
                u = t - start
                out += 0.10 * math.exp(-4 * u) * (math.sin(TAU * hz * u) + 0.4 * math.sin(TAU * hz * 2.76 * u)) * (start / hit)
        if t < hit:
            sweep = 110 * t + 90 * t ** 3 / (3 * hit * hit)
            return out + 0.3 * (t / hit) ** 1.5 * (math.sin(TAU * sweep) + math.sin(TAU * sweep * 1.503))
        u = t - hit
        out += 0.7 * math.exp(-2.4 * u) * math.sin(TAU * (55 * u + 6 * (1 - math.exp(-8 * u))))
        for n, hz in enumerate((261.6, 329.6, 392, 493.9, 659.3)):
            out += 0.2 / (1 + n * 0.25) * math.exp(-0.9 * u) * clamp(u * 20) * math.sin(TAU * hz * u)
        return out * clamp((5.2 - t) * 2)
    save_wav(folder / "opening.wav", 5.2, sample)
