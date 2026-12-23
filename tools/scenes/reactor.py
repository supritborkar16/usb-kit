"""Reactor: a cold blue energy core at the end of a star-field jump. The kit's original look."""
import math
import random

from artkit import (BLACK, FRAMES, H, HIT, HOME, R, TAU, W, band, clamp, ease, quant,
                    save, save_wav, to_cells)

LOOP = 60
rng = random.Random(7)


def glow_rgb(i, amber=0.0):
    """Intensity to colour: black, deep blue, cyan, white; plus an amber accent."""
    i = clamp(i, 0, 1.6)
    return (
        255 * clamp((i - 0.85) / 0.6) + 255 * amber,
        225 * clamp(i) ** 1.25 + 30 * clamp(i - 1) + 140 * amber,
        255 * clamp(i * 1.25) ** 0.9 + 20 * amber,
    )


def reactor(dx, dy, p, scale=1.0, energy=1.0):
    """Light at an offset from the centre. p is the loop phase; whole numbers repeat."""
    r = math.hypot(dx, dy) / (R * scale)
    if r > 1.08:
        return 0.0, 0.0
    a = math.atan2(dy, dx) / TAU
    s = 1.3 / (R * scale)
    pulse = 0.5 + 0.5 * math.cos(TAU * p * 2)
    v = energy * (1.5 * math.exp(-((r / (0.15 + 0.02 * pulse)) ** 2)) + 0.28 * math.exp(-r * 4))
    v += band(r, 0.25, 0.32, s) * (0.95 if ((a - p / 3) * 3) % 1 < 0.68 else 0.12)
    coil = (a + p / 10) * 10 % 1
    if 0.14 < coil < 0.86:
        chase = ((a - p) % 1) ** 3
        v += band(r, 0.41, 0.55, s) * (0.38 + 0.75 * chase) * (0.3 + 0.7 * energy)
    v += band(r, 0.625, 0.665, s) * 0.32
    comet = ((a - p / 2) * 2) % 1
    v += band(r, 0.74, 0.83, s) * (0.10 + 1.05 * comet ** 2.2)
    tick = ((a + p / 18) * 36) % 1
    lit = band(r, 0.93, 1.0, s) if tick < 0.5 else 0.0
    if (a - p) % 1 < 0.12:
        return v * (1 - lit), lit
    v += lit * 0.5
    amber = 0.0
    return v, amber


def make_core(folder):
    frames = []
    for f in range(LOOP):
        px = [[quant(glow_rgb(*reactor(x - 19.5, y - 19.5, f / LOOP))) for x in range(40)] for y in range(40)]
        frames.append(to_cells(px, 40, 20))
    save(folder / "core.gz", frames, 3, 3, False)


def make_opening(folder):
    n, ignite = FRAMES, HIT
    stars = [(rng.random() * TAU, rng.random(), 0.5 + rng.random()) for _ in range(170)]
    frames, travel = [], 0.0
    for f in range(n):
        speed = 0.004 + 0.035 * ease(f / 55) * (1 - ease((f - 66) / 30))
        travel += speed
        slide = ease((f - 82) / 24)
        cx = 59.5 + (HOME[0] - 59.5) * slide
        cy = 28.5 + (HOME[1] - 28.5) * slide
        scale = 1 + 2.6 * (1 - ease((f - 6) / 48))
        power = ease((f - 8) / 30)
        energy = 0.15 * power if f < ignite else 1.0
        phase = (f - n) / LOOP - 2.2 * (1 - clamp(f / 100)) ** 2
        light = [[0.0] * W for _ in range(H * 2)]
        amber = [[0.0] * W for _ in range(H * 2)]

        fade = ease(f / 10) * (1 - ease((f - 88) / 22))
        if fade > 0:
            for angle, offset, pace in stars:
                q = (offset + travel * pace) % 1
                for k in range(int(2 + speed * 420)):
                    d = max(0.0, q - k * 0.004) ** 2 * 80
                    x = int(59.5 + d * math.cos(angle))
                    y = int(28.5 + d * math.sin(angle))
                    if 0 <= x < W and 0 <= y < H * 2:
                        light[y][x] = max(light[y][x], fade * q * (0.95 - k * 0.045))

        since = f - ignite
        for y in range(H * 2):
            for x in range(W):
                dx, dy = x - cx, y - cy
                v, a = reactor(dx, dy, phase, scale, energy)
                v, a = v * power, a * power
                if since >= 0:
                    d = math.hypot(dx, dy)
                    v += 1.5 * math.exp(-since / 4.5) * math.exp(-d / 45)
                    if since < 32:
                        v += 1.1 * (1 - since / 32) * math.exp(-(((d - since * 3.0) / 2.6) ** 2))
                        a += 0.5 * (1 - since / 32) * math.exp(-(((d - since * 3.0 + 6) / 2.0) ** 2))
                light[y][x] += v
                amber[y][x] = a
        if f < 14:                                  # opening line of light
            half = 60 * ease(f / 9)
            for x in range(W):
                if abs(x - 59.5) <= half:
                    light[28][x] += 1.3 * (1 - ease((f - 7) / 7))

        px = [[quant(glow_rgb(light[y][x], amber[y][x])) for x in range(W)] for y in range(H * 2)]
        cells = to_cells(px, W, H)
        frames.append(cells)
    save(folder / "opening.gz", frames, 1, 1, True)


def make_closing(folder):
    n, frames = 26, []
    for f in range(n):
        scale = max(0.04, 1 - ease(f / 16))
        flash = math.exp(-(((f - 16) / 2.5) ** 2))
        px = []
        for y in range(H * 2):
            row = []
            for x in range(W):
                dx, dy = x - HOME[0], y - HOME[1]
                v, a = reactor(dx, dy, f / 14, scale, 1.0) if f < 17 else (0.0, 0.0)
                v += 1.4 * flash * math.exp(-abs(dy) / 0.8) * math.exp(-abs(dx) / (10 + 5 * f))
                row.append(quant(glow_rgb(v, a)))
            px.append(row)
        frames.append(to_cells(px, W, H))
    frames.append(to_cells([[BLACK] * W for _ in range(H * 2)], W, H))
    save(folder / "closing.gz", frames, 1, 1, True)


def make_sounds(folder):
    hit = 62 / 25
    state = {"low": 0.0}

    def boot(t):
        rise = clamp(t / hit)
        out = 0.0
        if t < hit:
            state["low"] += (0.02 + 0.35 * rise ** 2) * (rng.uniform(-1, 1) - state["low"])
            out += 0.5 * rise ** 2 * state["low"]
            sweep = 45 * t + 130 * t ** 3 / (3 * hit ** 2)
            out += 0.45 * rise * (math.sin(TAU * sweep) + 0.4 * math.sin(TAU * 2.01 * sweep))
        else:
            u = t - hit
            out += 1.1 * math.exp(-2.6 * u) * math.sin(TAU * (42 * u + 9 * (1 - math.exp(-8 * u))))
            out += 0.35 * math.exp(-14 * u) * rng.uniform(-1, 1)
            for k, hz in enumerate((220, 330, 440, 660, 990)):
                out += 0.13 / (1 + k * 0.4) * math.exp(-1.1 * u) * math.sin(TAU * hz * u) * clamp(u * 12)
            out += 0.10 * clamp(u) * clamp((5.2 - t) * 2) * math.sin(TAU * 55 * u)
        return out * clamp((5.2 - t) * 4)

    save_wav(folder / "opening.wav", 5.2, boot)
    save_wav(folder / "move.wav", 0.05, lambda t: math.sin(TAU * 1500 * t) * math.exp(-90 * t) * 0.6)
    save_wav(folder / "launch.wav", 0.7, lambda t: (math.sin(TAU * (300 * t + 900 * t * t)) + 0.5 * math.sin(TAU * (600 * t + 1800 * t * t)))
             * math.sin(math.pi * t / 0.7) ** 2)
    save_wav(folder / "closing.wav", 1.1, lambda t: math.sin(TAU * (420 * t - 170 * t * t)) * math.exp(-2.2 * t) * clamp((1.1 - t) * 8))


def build(folder):
    make_core(folder)
    make_opening(folder)
    make_closing(folder)
    make_sounds(folder)
