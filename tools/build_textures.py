"""Builds the surface textures in assets/textures: colour, normal map and roughness.

Only needed to change them; the game just loads the PNG files. Needs Python with numpy.

    python tools/build_textures.py [folder] [name ...]

Every texture repeats without a seam. Colours are computed as linear light. Files of a surface:
  name.png       colour, with transparency for leaves
  name_n.png     normal map (OpenGL, green up)
  name_r.png     green = roughness, red = ambient occlusion
"""
import os, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_character import noise, normal_map
from build_house import png, srgb, tone

V = lambda *a: np.array(a, float)
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def cells(n, count, seed, jitter=.9):
    """Distance to the nearest and second nearest of count*count scattered points, and a random value per cell."""
    r = np.random.default_rng(seed); px, py, val = r.random((count, count)), r.random((count, count)), r.random((count, count))
    y, x = np.mgrid[0:n, 0:n] * count / n; ix, iy = x.astype(int), y.astype(int); d1 = np.full((n, n), 9.); d2 = d1.copy(); who = np.zeros((n, n))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx, cy = ix + ox, iy + oy; wx, wy = cx % count, cy % count
            d = np.hypot(cx + .5 + (px[wy, wx] - .5) * jitter - x, cy + .5 + (py[wy, wx] - .5) * jitter - y)
            near = d < d1; d2 = np.where(near, d1, np.minimum(d2, d)); who = np.where(near, val[wy, wx], who); d1 = np.where(near, d, d1)
    return d1, d2, who


def maps(col, rough, height, strength, ao=None):
    r = np.clip(rough, 0, 1) * 255; a = np.full_like(r, 255) if ao is None else np.clip(ao, 0, 1) * 255
    return {"": srgb(col), "_r": np.stack([a, r, np.zeros_like(r)], -1), "_n": normal_map(height, strength)}


def block():                                           # painted concrete blocks, 1.6 m: 4 by 8
    n = 1024; y, x = np.mgrid[0:n, 0:n] / n; r = np.floor(y * 8).astype(int); xs = x * 4 + (r % 2) * .5; fx, fy = xs % 1, (y * 8) % 1; v = np.random.default_rng(71).random((8, 4))[r, np.floor(xs).astype(int) % 4]
    e = np.minimum(np.minimum(fx, 1 - fx) / 4, np.minimum(fy, 1 - fy) / 8); m = smooth(.0015, .006, e); f, b = noise(n, .6, 72), noise(n, 1.7, 73); d1, _, w = cells(n, 90, 74); pit = smooth(.3, .1, d1) * (w > .55)
    return maps(tone((1, 1, 1), (.8 + .06 * v + .025 * b) * (.72 + .28 * m) * (1 - .15 * pit)), .8 + .05 * f, m * 3.4 + f * .22 - pit * .9 * m, .7, .6 + .4 * m)


def metal():                                           # 1 m, brushed and used; white, so any tint works
    n = 512; f = noise(n, .5, 91); line = np.stack([np.interp((np.arange(n) * .03) % n, np.arange(n), row) for row in f]); b = noise(n, 1.7, 92); return maps(tone((1, 1, 1), .84 + .035 * line + .04 * b), .5 + .06 * line + .08 * b, line * .25, .2)


def flakes():                                          # paint with metal flakes: only bends the reflection a little
    n = 512; r = np.random.default_rng(131); _, _, v = cells(n, 170, 132); _, _, w = cells(n, 170, 133); a, q = v * 2 * np.pi, w * .16; s = np.stack([np.cos(a) * q, np.sin(a) * q, np.ones((n, n))], -1); s /= np.linalg.norm(s, axis=-1, keepdims=True); return {"_n": (s * .5 + .5) * 255}


def ribs():                                            # lamp glass, 0.04 m
    n = 256; y, x = np.mgrid[0:n, 0:n] / n; h = np.abs(np.sin(x * np.pi * 4)) + .5 * np.abs(np.sin(y * np.pi * 4)); return {"_n": normal_map(h * 12, .35)}


def shrink(im, hgt, f):                                # drawn larger, averaged down for clean edges
    n = im.shape[0] // f; p = im.reshape(n, f, n, f, 4); a = p[..., 3].mean((1, 3)); c = (p[..., :3] * p[..., 3:]).sum((1, 3)) / np.maximum(p[..., 3:].sum((1, 3)), 1e-6)
    fill = (im[..., :3] * im[..., 3:]).sum((0, 1)) / im[..., 3].sum(); c = np.where(a[..., None] > .01, c, fill); a[:1] = a[-1:] = 0; a[:, :1] = a[:, -1:] = 0
    return {"": np.concatenate([srgb(c), a[..., None] * 255], -1), "_n": normal_map(hgt.reshape(n, f, n, f).mean((1, 3)), .8)}


def needles():                                         # a flat spruce branch, root at the bottom middle
    f = 2; m = 512 * f; im = np.zeros((m, m, 4)); hgt = np.zeros((m, m)); r = np.random.default_rng(161)
    def line(x, y, a, l, w0, col, lift):
        t = np.arange(0, l, .8)
        for o in np.arange(-w0, w0 + .1, .8):
            keep = np.abs(o) <= w0 * (1 - t / l) ** .5; xi = (x + np.cos(a) * t - np.sin(a) * o)[keep].astype(int); yi = (y - np.sin(a) * t - np.cos(a) * o)[keep].astype(int); ok = (xi > 3) & (xi < m - 3) & (yi > 3) & (yi < m - 3)
            im[yi[ok], xi[ok], :3] = col * (.7 + .6 * (t[keep] / l))[ok][:, None]; im[yi[ok], xi[ok], 3] = 1; hgt[yi[ok], xi[ok]] = lift
    def bough(x, y, a, l, depth):
        n = int(l / 4)
        for k in range(n):
            q = k / n; x += np.cos(a) * 4; y -= np.sin(a) * 4; line(x, y, a, 6, 4 * (1 - q) + 1, V(.09, .06, .035), 0)
            for s in (-1, 1): line(x, y, a + s * r.uniform(.5, .95), r.uniform(20, 30) * (1 - .35 * q), 1.7, V(.024, .066, .026) * r.uniform(.65, 1.7), 2 + r.random() * 3)
            if depth == 0 and k % 9 == 5:
                for s in (-1, 1): bough(x, y, a + s * r.uniform(.75, 1.0), (1 - q * .9) * m * .4 * r.uniform(.8, 1), 1)
    bough(m / 2, m - 4, np.pi / 2, m * .9, 0); return shrink(im, hgt, f)


SURFACES = [block, metal, flakes, ribs, needles]
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/textures/{0}"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map={1}\nmipmaps/generate=true\nmipmaps/preserve_alpha_test_coverage={2}\nmipmaps/alpha_test_threshold=0.4\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n'


def make(fn, folder):
    for suffix, image in fn().items():
        name = fn.__name__ + suffix + ".png"; open(os.path.join(folder, name), "wb").write(png(image)); path = os.path.join(folder, name + ".import")
        if not os.path.exists(path): open(path, "w", newline="\n").write(IMPORT.format(name, 1 if suffix == "_n" else 0, "true" if image.shape[2] == 4 else "false"))
    return fn.__name__


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures"); os.makedirs(folder, exist_ok=True); wanted = sys.argv[2:]
    with ThreadPoolExecutor(4) as pool:
        for name in pool.map(lambda fn: make(fn, folder), [s for s in SURFACES if not wanted or s.__name__ in wanted]): print(name, flush=True)
