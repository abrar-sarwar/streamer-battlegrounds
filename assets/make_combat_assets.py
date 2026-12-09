#!/usr/bin/env python3
"""Generates the project's own combat VFX textures and sounds (needs numpy and pillow).

Everything is synthesised here from math and noise: no sampled or third-party material.
Textures are white on transparent so Roblox can tint them. Run from the repo root.
"""
import math
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent
TEX = ROOT / "textures"
SND = ROOT / "audio"
SIZE = 512
SS = 2  # supersampling
RATE = 44100
rng = np.random.default_rng(7)


# ───────── textures ─────────
def canvas():
    img = Image.new("L", (SIZE * SS, SIZE * SS), 0)
    return img, ImageDraw.Draw(img)


def save(mask, name):
    mask = mask.resize((SIZE, SIZE), Image.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    out.putalpha(mask)
    out.save(TEX / f"{name}.png")


def polar(r, a):
    c = SIZE * SS / 2
    return (c + math.cos(a) * r * c, c + math.sin(a) * r * c)


def spike(draw, angle, inner, outer, half_width, value=255):
    draw.polygon(
        [polar(inner, angle - half_width), polar(outer, angle), polar(inner, angle + half_width), polar(inner * 0.4, angle)],
        fill=value,
    )


def impact_burst():
    img, d = canvas()
    n = 17
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-0.12, 0.12)
        long = i % 3 == 0
        spike(d, a, 0.2, rng.uniform(0.82, 0.98) if long else rng.uniform(0.42, 0.66), 0.2 if long else 0.13)
    core = [polar(rng.uniform(0.2, 0.31), i / 22 * math.tau) for i in range(22)]
    d.polygon(core, fill=255)
    save(img, "impact_burst")


def shockwave():
    img, d = canvas()
    for i in range(150):
        a = i / 150 * math.tau + rng.uniform(-0.03, 0.03)
        outer = rng.uniform(0.84, 0.97)
        inner = outer - rng.uniform(0.07, 0.3)
        w = rng.uniform(0.008, 0.028)
        d.polygon([polar(inner, a), polar(outer, a - w), polar(outer, a + w)], fill=int(rng.uniform(150, 255)))
    c, r = SIZE * SS / 2, 0.86 * SIZE * SS / 2
    d.ellipse([c - r, c - r, c + r, c + r], outline=255, width=9 * SS)
    save(img, "shockwave")


def fractal(scale):
    out = np.zeros((SIZE * SS, SIZE * SS))
    amp, total = 1.0, 0.0
    for octave in range(4):
        n = scale * 2**octave
        layer = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8)).resize(out.shape, Image.BICUBIC)
        out += np.asarray(layer, float) / 255 * amp
        total += amp
        amp *= 0.55
    return out / total


def smoke_puff():
    """Ragged cloud: a disc whose rim and density are torn up by fractal noise."""
    n = SIZE * SS
    y, x = np.mgrid[0:n, 0:n] / (n / 2) - 1
    wx, wy = (fractal(5) - 0.5) * 0.7, (fractal(5) - 0.5) * 0.7
    d = np.hypot(x + wx, y + wy)
    body = np.clip((0.74 - d) / 0.28, 0, 1)
    body *= np.clip((1 - np.hypot(x, y)) / 0.12, 0, 1)  # never touch the border
    alpha = body * np.clip(0.35 + 1.3 * (fractal(6) - 0.2), 0, 1)
    save(Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)), "smoke_puff")


def slash_arc():
    n = SIZE * SS
    y, x = np.mgrid[0:n, 0:n] / (n / 2) - 1
    r, a = np.hypot(x, y), np.arctan2(y, x)
    t = np.clip((a + math.pi * 0.85) / (math.pi * 1.35), 0, 1)  # 0 tail .. 1 head
    live = (a > -math.pi * 0.85) & (a < math.pi * 0.5)
    width = 0.34 * np.sin(math.pi * np.clip(t, 0, 1) ** 1.7)
    body = live & (r < 0.92) & (r > 0.92 - width)
    depth = np.clip((r - (0.92 - width)) / np.maximum(width, 1e-4), 0, 1)
    streak = 0.55 + 0.45 * (np.sin(r * 95 + np.sin(a * 3) * 2) > -0.2)
    alpha = body * np.clip(depth**1.4 * streak * (0.25 + 0.75 * t), 0, 1)
    alpha = np.where(body & (depth > 0.82), 0.4 + 0.6 * t, alpha)  # solid leading edge
    save(Image.fromarray((alpha * 255).astype(np.uint8)), "slash_arc")


def ground_crack():
    img, d = canvas()

    def branch(p, angle, width, length):
        while length > 0.03 and width > 1:
            angle += rng.uniform(-0.6, 0.6)
            step = rng.uniform(0.07, 0.14)
            q = (p[0] + math.cos(angle) * step * SIZE * SS / 2, p[1] + math.sin(angle) * step * SIZE * SS / 2)
            d.line([p, q], fill=255, width=int(width))
            if rng.random() < 0.3:
                branch(q, angle + rng.choice([-1, 1]) * rng.uniform(0.7, 1.2), width * 0.55, length * 0.5)
            p, width, length = q, width * 0.78, length - step

    for i in range(9):
        a = i / 9 * math.tau + rng.uniform(-0.2, 0.2)
        branch(polar(0.1, a), a, 20 * SS, rng.uniform(0.6, 0.85))
    d.polygon([polar(rng.uniform(0.09, 0.17), i / 14 * math.tau) for i in range(14)], fill=255)
    save(img, "ground_crack")


# ───────── sounds ─────────
def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def lowpass(x, hz):
    a = math.exp(-math.tau * hz / RATE)
    out = np.empty_like(x)
    y = 0.0
    for i, v in enumerate(x):
        y = (1 - a) * v + a * y
        out[i] = y
    return out


def noise(n, low, high):
    x = rng.uniform(-1, 1, n)
    return lowpass(x, high) - lowpass(x, low)


def thump(x, start, end, decay):
    f = end + (start - end) * np.exp(-x * 30)
    return np.sin(math.tau * np.cumsum(f) / RATE) * np.exp(-x * decay)


def write(name, x, drive=1.6):
    x = np.tanh(x / np.max(np.abs(x)) * drive)
    x *= 0.9 / np.max(np.abs(x))
    fade = int(0.008 * RATE)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(str(SND / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def punch(name, pitch):
    x = t(0.2)
    smack = noise(len(x), 900, 6000) * np.exp(-x * 70)
    meat = noise(len(x), 120, 900) * np.exp(-x * 30)
    write(name, smack * 1.3 + meat * 1.8 + thump(x, 190 * pitch, 65 * pitch, 24) * 1.1, 2.2)


def heavy_hit():
    x = t(0.55)
    crack = noise(len(x), 1500, 9000) * np.exp(-x * 90)
    body = noise(len(x), 80, 700) * np.exp(-x * 14)
    write("hit_heavy", crack * 1.5 + body * 2 + thump(x, 160, 42, 9) * 1.6, 3)


def slam():
    x = t(1.5)
    boom = thump(x, 120, 32, 3.5) * 1.6
    blast = noise(len(x), 60, 1400) * np.exp(-x * 7) * 2.2
    rubble = np.zeros(len(x))
    for _ in range(90):  # falling stones: short filtered clicks
        at = int(rng.uniform(0.08, 1.2) * RATE)
        n = int(rng.uniform(0.008, 0.04) * RATE)
        grain = noise(n, rng.uniform(300, 900), rng.uniform(1500, 4000)) * np.exp(-np.linspace(0, 6, n))
        rubble[at : at + n] += grain * (1.2 - at / len(x))
    write("slam", boom + blast + rubble * 0.9 + noise(len(x), 1200, 8000) * np.exp(-x * 60), 2.8)


def block():
    x = t(0.25)
    ring = sum(np.sin(math.tau * f * x) * np.exp(-x * d) for f, d in ((420, 30), (1130, 45), (1870, 60)))
    write("block", ring * 0.5 + noise(len(x), 500, 5000) * np.exp(-x * 55) * 1.5 + thump(x, 150, 90, 30), 1.8)


def whoosh(name, seconds, low, high):
    x = t(seconds)
    env = np.sin(math.pi * x / seconds) ** 3
    sweep = x / seconds
    air = noise(len(x), low, high) * (1 - sweep) + noise(len(x), low * 2, high * 2.2) * sweep
    write(name, air * env, 1.2)


if __name__ == "__main__":
    TEX.mkdir(exist_ok=True)
    SND.mkdir(exist_ok=True)
    for make in (impact_burst, shockwave, smoke_puff, slash_arc, ground_crack):
        make()
    punch("hit_light_1", 1.0)
    punch("hit_light_2", 1.18)
    punch("hit_light_3", 0.88)
    heavy_hit()
    slam()
    block()
    whoosh("swing", 0.2, 350, 1800)
    whoosh("dash", 0.4, 250, 1200)
