# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow", "numpy"]
# ///
# Procedural VFX texture sheet for Rift Rush (white + alpha, tinted in Roblox via Color).
# Usage:  uv run tools/vfx/make_vfx.py   -> assets/vfx/*.png  (+ assets/vfx/_preview.png contact sheet)
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "vfx")
S = 256
rng = np.random.default_rng(7)


def grid(n=S):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2
    return (x - c) / c, (y - c) / c


def save(name, alpha, rgb=None):
    a = np.clip(alpha, 0, 1)
    h, w = a.shape
    img = np.zeros((h, w, 4), np.uint8)
    if rgb is None:
        img[..., :3] = 255
    else:
        img[..., :3] = np.clip(rgb * 255, 0, 255).astype(np.uint8)
    img[..., 3] = (a * 255).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"))
    print("wrote", name)


def value_noise(n, cells, seed):
    r = np.random.default_rng(seed)
    g = r.random((cells + 1, cells + 1)).astype(np.float32)
    g[-1, :] = g[0, :]
    g[:, -1] = g[:, 0]
    t = np.linspace(0, cells, n, endpoint=False, dtype=np.float32)
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a = g[i][:, i]
    b = g[i][:, i + 1]
    c = g[i + 1][:, i]
    d = g[i + 1][:, i + 1]
    fx = f[None, :]
    fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(n, seed, octaves=5, base=4):
    out = np.zeros((n, n), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += value_noise(n, base * 2**o, seed + o) * amp
        tot += amp
        amp *= 0.5
    return out / tot


def glow():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    core = np.exp(-(r / 0.16) ** 2)
    halo = np.exp(-(r / 0.5) ** 2) * 0.55
    save("glow", (core + halo) * np.clip(1 - r, 0, 1) ** 0.5)


def spark():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    rays = np.exp(-np.abs(x) / 0.025) * np.exp(-np.abs(y) / 0.55) + np.exp(-np.abs(y) / 0.025) * np.exp(-np.abs(x) / 0.55)
    d1, d2 = (x + y) / 1.414, (x - y) / 1.414
    rays += 0.45 * (np.exp(-np.abs(d1) / 0.02) * np.exp(-np.abs(d2) / 0.28) + np.exp(-np.abs(d2) / 0.02) * np.exp(-np.abs(d1) / 0.28))
    core = np.exp(-(r / 0.09) ** 2) + 0.35 * np.exp(-(r / 0.3) ** 2)
    save("spark", np.clip(rays + core, 0, 1) * np.clip(1 - r, 0, 1))


def ring():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    save("ring", np.exp(-((r - 0.86) / 0.045) ** 2) + 0.25 * np.exp(-((r - 0.86) / 0.12) ** 2))


def shockwave():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    ang = np.arctan2(y, x)
    wobble = 0.85 + 0.15 * np.sin(ang * 9 + 1.3) * np.sin(ang * 5)
    edge = np.exp(-((r - 0.9) / 0.05) ** 2)
    inner = np.clip((r - 0.35) / 0.55, 0, 1) ** 2.2 * (r < 0.9) * 0.75
    save("shockwave", (edge + inner) * wobble)


def bolt():
    w, h = 512, 128
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    for k, (width, jit) in enumerate([(7, 26), (3, 34), (2, 40)]):
        r = np.random.default_rng(11 + k)
        pts = []
        steps = 18
        for i in range(steps + 1):
            px = i * w / steps
            py = h / 2 + (r.uniform(-jit, jit) if 0 < i < steps else 0)
            pts.append((px, py))
        d.line(pts, fill=255 if k == 0 else 150, width=width, joint="curve")
    blur = img.filter(ImageFilter.GaussianBlur(7))
    core = np.asarray(img, np.float32) / 255
    halo = np.asarray(blur, np.float32) / 255
    save("bolt", np.clip(core + halo * 1.6, 0, 1))


def smoke():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    n = fbm(S, 3)
    shape = np.clip(1 - r * 1.15 + (n - 0.5) * 0.9, 0, 1)
    save("smoke", np.clip(shape * 1.6, 0, 1) ** 1.4 * (0.55 + 0.45 * n))


def slash():
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    ang = np.arctan2(y, x)
    # crescent: a thick arc over ~200 degrees, thinning toward the tips
    span = np.clip(1 - np.abs(ang + 0.2) / 1.9, 0, 1)
    band = np.exp(-((r - 0.72) / (0.03 + 0.11 * span)) ** 2)
    save("slash", band * span**0.6)


def trail():
    w, h = 256, 64
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    y = np.linspace(-1, 1, h, dtype=np.float32)[:, None]
    a = np.exp(-(y / 0.32) ** 2) * (0.35 + 0.65 * x) + np.exp(-(y / 0.08) ** 2) * x
    save("trail", np.clip(a, 0, 1))


def flame():
    x, y = grid()
    n = fbm(S, 21, base=3)
    xd = x + (n - 0.5) * 0.45 * np.clip((0.4 - y), 0, 1.4)
    cy = 0.38
    width = np.where(y > cy, np.sqrt(np.clip(0.5**2 - (y - cy) ** 2, 0, None)), 0.5 * np.clip((y + 0.95) / (cy + 0.95), 0, 1) ** 1.4)
    body = np.clip(1 - np.abs(xd) / np.maximum(width, 1e-3), 0, 1) * (width > 1e-3)
    save("flame", np.clip(body * 1.5, 0, 1) ** 0.9 * (0.55 + 0.6 * n))


def rune():
    n = 512
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    c = n / 2

    def circ(r, w):
        d.ellipse([c - r, c - r, c + r, c + r], outline=255, width=w)

    circ(240, 8)
    circ(222, 3)
    circ(150, 5)
    circ(132, 2)
    # crystal hexagon with spokes
    hexa = [(c + 150 * math.cos(i * math.pi / 3), c + 150 * math.sin(i * math.pi / 3)) for i in range(7)]
    d.line(hexa, fill=255, width=4)
    for i in range(6):
        a = i * math.pi / 3 + math.pi / 6
        tip = (c + 108 * math.cos(a), c + 108 * math.sin(a))
        l, r_ = (c + 70 * math.cos(a - 0.22), c + 70 * math.sin(a - 0.22)), (c + 70 * math.cos(a + 0.22), c + 70 * math.sin(a + 0.22))
        d.polygon([tip, l, (c + 40 * math.cos(a), c + 40 * math.sin(a)), r_], outline=255, width=3)
    # rune ticks between the outer rings
    r2 = np.random.default_rng(5)
    for i in range(36):
        a = i / 36 * 2 * math.pi
        l = r2.uniform(6, 14)
        x0, y0 = c + 231 * math.cos(a), c + 231 * math.sin(a)
        d.line([(x0 - l * math.sin(a) * 0.5, y0 + l * math.cos(a) * 0.5), (x0 + l * math.sin(a) * 0.5, y0 - l * math.cos(a) * 0.5)], fill=220, width=3)
        if i % 3 == 0:
            d.ellipse([c + 186 * math.cos(a) - 7, c + 186 * math.sin(a) - 7, c + 186 * math.cos(a) + 7, c + 186 * math.sin(a) + 7], outline=255, width=3)
    core = np.asarray(img, np.float32) / 255
    halo = np.asarray(img.filter(ImageFilter.GaussianBlur(6)), np.float32) / 255
    save("rune", np.clip(core + halo * 1.2, 0, 1))


def preview():
    names = [f[:-4] for f in sorted(os.listdir(OUT)) if f.endswith(".png") and not f.startswith("_")]
    cell = 160
    sheet = Image.new("RGBA", (cell * len(names), cell), (24, 18, 36, 255))
    for i, nme in enumerate(names):
        im = Image.open(os.path.join(OUT, nme + ".png")).convert("RGBA")
        im.thumbnail((cell - 10, cell - 10))
        tint = Image.new("RGBA", im.size, (255, 170, 230, 255))
        tint.putalpha(im.split()[3])
        sheet.alpha_composite(tint, (i * cell + (cell - im.width) // 2, (cell - im.height) // 2))
    sheet.save(os.path.join(OUT, "_preview.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (glow, spark, ring, shockwave, bolt, smoke, slash, trail, flame, rune):
        fn()
    preview()
