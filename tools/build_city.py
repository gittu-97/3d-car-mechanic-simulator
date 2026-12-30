"""Draws the walls of the city: one picture per kind of wall, each one window wide and one floor high.

    python tools/build_city.py <work folder> [name ...]
    godot --path . -s tools/build_city.gd -- <work folder>     (not headless: that keeps no pictures)

Only needed to change them; the game loads assets/city/*.res. Needs Python with numpy.
Every picture repeats in both directions and comes as two files:
  name_a.png   colour; alpha = how much the building's own colour tints it
  name_b.png   red, green = normal map (green up), blue = roughness, alpha = glass
The order in LAYERS is the order of CityMesh.Wall in scripts/world/city_mesh.gd.
"""
import os, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_character import noise
from build_house import png, srgb

N = 1024
W, H = 3.2, 3.4                                        # metres covered by one picture
Y, X = np.mgrid[0:N, 0:N].astype(np.float32); X = (X + .5) / N * W; Y = H - (Y + .5) / N * H
PX = W / N
step = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
GLASS = (.035, .045, .05)


def box(x0, x1, y0, y1, soft=PX * 1.2):
    return step(-soft, soft, np.minimum(np.minimum(X - x0, x1 - X), np.minimum(Y - y0, y1 - Y)))


def arch(cx, half, y0, y1):                            # round top; y1 = highest point
    d = np.where(Y < y1 - half, np.minimum(half - np.abs(X - cx), Y - y0), half - np.hypot(X - cx, Y - (y1 - half))); return step(-PX, PX, d)


def blur(a, metres):
    s = metres / PX; f = np.fft.fftfreq(N)[:, None]; g = np.fft.rfftfreq(N)[None]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (np.pi * s) ** 2 * (f * f + g * g)), (N, N))


class Wall:
    def __init__(self, color, rough=.85, tint=1.):
        o = np.ones((N, N), np.float32); self.c = np.array(color, np.float32)[None, None] * o[..., None]; self.h = o * 0; self.r = o * rough; self.g = o * 0; self.t = o * tint; self.shade = o.copy()

    def put(self, m, color=None, h=None, add=0., rough=None, glass=None, tint=None):
        k = m[..., None]
        if color is not None: self.c = self.c * (1 - k) + np.array(color, np.float32) * k
        if h is not None: self.h = self.h * (1 - m) + h * m
        self.h = self.h + add * m
        for name, v in (("r", rough), ("g", glass), ("t", tint)):
            if v is not None: setattr(self, name, getattr(self, name) * (1 - m) + v * m)
        return self

    def pane(self, x0, x1, y0, y1, h): return self.put(box(x0, x1, y0, y1), GLASS, h, rough=.06, glass=1., tint=0.)

    def save(self, dirt=1.):
        ao = np.clip(1 - 5.5 * np.maximum(blur(self.h, .05) - self.h, 0) - 1.6 * np.maximum(blur(self.h, .2) - self.h, 0), .25, 1)
        grime = 1 - dirt * (.05 * noise(N, 1.6, 5) + .02 * noise(N, .8, 6)); solid = 1 - self.g
        col = self.c * ((ao * grime * self.shade) * solid + (.6 + .4 * ao) * self.g)[..., None]
        dx = (np.roll(self.h, -1, 1) - np.roll(self.h, 1, 1)) / (2 * PX); dy = (np.roll(self.h, -1, 0) - np.roll(self.h, 1, 0)) / (2 * PX)
        dx, dy = np.clip(dx, -1.6, 1.6), np.clip(dy, -1.6, 1.6); l = np.sqrt(dx * dx + dy * dy + 1)
        a = np.dstack([srgb(col), np.clip(self.t, 0, 1) * 255]); b = np.dstack([(-dx / l * .5 + .5) * 255, (dy / l * .5 + .5) * 255, np.clip(self.r, 0, 1) * 255, np.clip(self.g, 0, 1) * 255])
        return a, b


def bricks(rows=48, cols=16, seed=1, header=False):
    r = np.floor(Y / H * rows).astype(int); xs = X / W * cols + (r % 2) * .5; c = np.floor(xs).astype(int) % cols; fx, fy = xs % 1 * W / cols, Y / H * rows % 1 * H / rows
    rng = np.random.default_rng(seed); v, u = rng.random((rows, cols))[r % rows, c], rng.random((rows, cols))[r % rows, c]
    e = np.minimum(np.minimum(fx, W / cols - fx), np.minimum(fy, H / rows - fy)); m = step(.003, .0075, e); f = noise(N, .6, seed + 1)
    k = (.8 + .3 * (v - .5) + .05 * f) * np.where(u > .93, .66, 1.)
    w = Wall((1, 1, 1), .9); w.c = np.dstack([k * (1 + .06 * (u - .5)), k, k * (1 - .05 * (u - .5))]) * m[..., None] + np.array((.62, .6, .57)) * (1 - m[..., None]); w.t = .55 + .45 * m; w.h = m * .006 + f * .0004; w.r = .92 - .08 * m
    return w


def ashlar(rows, cols, gap, depth, seed, spread=.1, tone=.92, stagger=True):
    r = np.floor(Y / H * rows).astype(int); xs = X / W * cols + (r % 2) * (.5 if stagger else 0); c = np.floor(xs).astype(int) % cols; fx, fy = xs % 1 * W / cols, Y / H * rows % 1 * H / rows
    v = np.random.default_rng(seed).random((rows, cols))[r % rows, c]; e = np.minimum(np.minimum(fx, W / cols - fx), np.minimum(fy, H / rows - fy)) if cols else np.minimum(fy, H / rows - fy)
    m = step(gap * .4, gap, e); f, b = noise(N, .7, seed + 1), noise(N, 1.7, seed + 2)
    w = Wall((1, 1, 1), .82); w.c = w.c * ((tone + spread * (v - .5) + .02 * f + .025 * b) * (.7 + .3 * m))[..., None]; w.h = m * depth + f * .0005; return w


TRIM = (.80, .77, .70)


def sash(w, cx, y0, wide, tall, frame=(.75, .74, .7), depth=.13, lights=1, tint=0., rail=True):
    """Opening with a frame and two sashes, one behind the other."""
    a, b, t = cx - wide / 2, cx + wide / 2, y0 + tall
    w.put(box(a, b, y0, t), frame, -depth, rough=.5, tint=tint)
    for k, (lo, hi) in enumerate(((y0, y0 + tall * .5), (y0 + tall * .5, t)) if rail else ((y0, t),)):
        f = .05; w.put(box(a + .03, b - .03, lo + .02, hi - .01), frame, -depth - .03 + .02 * k, rough=.45, tint=tint)
        p = (b - a - 2 * f - .03) / lights
        for i in range(lights): w.pane(a + f + .015 + i * p + .012 * (i > 0), a + f + .015 + (i + 1) * p - .012 * (i < lights - 1), lo + f + .01, hi - f, -depth - .055 + .02 * k)


def sill(w, cx, y, wide, color=TRIM, tall=.11, out=.07): w.put(box(cx - wide / 2, cx + wide / 2, y - tall, y), color, out, rough=.75, tint=.25)


def brick():                                           # flats: one large window
    w = bricks(seed=11); sash(w, W / 2, .92, 1.12, 1.75); sill(w, W / 2, .92, 1.4); w.put(box(W / 2 - .72, W / 2 + .72, 2.67, 2.93), TRIM, .03, rough=.75, tint=.25); w.put(box(W / 2 - .1, W / 2 + .1, 2.64, 2.99), TRIM, .055, rough=.75, tint=.25); return w


def tenement():                                        # two narrow windows with hoods, a belt course
    w = bricks(seed=21)
    for cx in (.86, 2.34):
        sash(w, cx, .85, .86, 1.8, (.2, .2, .19)); sill(w, cx, .85, 1.1, (.55, .5, .43)); w.put(box(cx - .56, cx + .56, 2.66, 2.8), (.55, .5, .43), .05, rough=.75, tint=.3); w.put(box(cx - .62, cx + .62, 2.8, 2.88), (.6, .55, .48), .11, rough=.75, tint=.3)
        for s in (-1, 1): w.put(box(cx + s * .5 - .05, cx + s * .5 + .05, 2.46, 2.68), (.55, .5, .43), .06, rough=.75, tint=.3)
    w.put(box(-1, W + 1, .04, .14), (.6, .55, .48), .03, rough=.8, tint=.4); return w


def brownstone():                                      # smooth dressed stone, tall windows
    w = ashlar(6, 2, .012, .004, 31, .05, .9); w.h *= .5
    for cx in (.82, 2.38):
        m = box(cx - .66, cx + .66, .52, 3.02); w.put(m, (.86, .86, .86), .04); sash(w, cx, .7, .92, 2.0, (.16, .1, .07), .16); sill(w, cx, .7, 1.34, (.82, .82, .82), .13, .13); w.t = np.maximum(w.t, box(cx - .7, cx + .7, .5, .72))
        w.put(box(cx - .76, cx + .76, 2.86, 3.04), (.9, .9, .9), .16); w.put(box(cx - .66, cx + .66, 2.76, 2.87), (.85, .85, .85), .09)
        for s in (-1, 1): w.put(box(cx + s * .6 - .07, cx + s * .6 + .07, 2.5, 2.8), (.85, .85, .85), .1)
    return w


def limestone():                                       # prewar offices and flats
    w = ashlar(6, 2, .014, .006, 41, .08); w.put(box(.62, 2.58, .3, 3.05), (.9, .9, .9), -.05); w.put(box(.72, 2.48, .32, .86), (.78, .78, .78), -.09)
    for i in range(3): w.put(box(.84 + i * .53, 1.3 + i * .53, .42, .76), (.84, .84, .84), -.05)
    sash(w, W / 2 - .45, .9, .84, 2.02, (.13, .16, .14), .2); sash(w, W / 2 + .45, .9, .84, 2.02, (.13, .16, .14), .2); sill(w, W / 2, .92, 1.98, (.9, .9, .9), .1, .02); w.t = np.maximum(w.t, box(.6, 2.6, .8, .93)); return w


def deco():                                            # tower: ribs run up the whole height
    w = ashlar(3, 2, .012, .004, 51, .06, .94, False)
    for cx in (0., W): w.put(box(cx - .42, cx + .42, -1, H + 1), (.97, .97, .97), .1); w.put(box(cx - .14, cx + .14, -1, H + 1), (1, 1, 1), .19)
    w.put(box(W / 2 - .2, W / 2 + .2, -1, H + 1), (.95, .95, .95), .06)
    for cx in (W / 2 - .69, W / 2 + .69):
        w.put(box(cx - .48, cx + .48, -1, H + 1), (.2, .2, .19), -.12, rough=.45, tint=.3)
        for i in range(5): w.put(box(cx - .4 + i * .2 - .025, cx - .4 + i * .2 + .025, .1, .92), (.33, .32, .29), -.07, rough=.4, tint=.3)
        sash(w, cx, 1.02, .9, 2.2, (.2, .2, .2), .15)
    return w


def glass():                                           # curtain wall, all panes
    w = Wall((.3, .32, .33), .35, 0.); w.put(box(-1, W + 1, .0, .62), (.09, .12, .14), -.012, rough=.12, glass=.35, tint=.6)
    for i in range(2): w.pane(i * W / 2 + .03, (i + 1) * W / 2 - .03, .66, H - .03, -.015)
    for x in (0., W / 2, W): w.put(box(x - .03, x + .03, -1, H + 1), (.52, .54, .55), .06, rough=.3)
    for y in (0., .64, H): w.put(box(-1, W + 1, y - .025, y + .025), (.5, .52, .53), .03, rough=.3)
    return w


def concrete():                                        # deep frames of the sixties
    w = Wall((1, 1, 1), .9); f, b = noise(N, .7, 61), noise(N, 1.7, 62); w.c = w.c * (.88 + .03 * f + .04 * b)[..., None]; w.h = f * .0006; w.put(box(.3, W - .3, .5, H - .32), (.7, .7, .7), -.26); w.put(box(.38, W - .38, .56, H - .4), (.1, .1, .1), -.3, rough=.4, tint=0.)
    for a, b in ((.44, 1.98), (2.04, W - .44)): w.pane(a, b, .64, H - .46, -.33)
    return w


def bronze():                                          # dark steel and brown glass
    w = Wall((.075, .058, .045), .4, .15); w.put(box(-1, W + 1, .0, .85), (.06, .048, .04), 0, rough=.35)
    for i in range(2): w.pane(i * W / 2 + .1, (i + 1) * W / 2 - .1, .92, H - .1, -.04)
    for x in (0., W / 2, W): w.put(box(x - .05, x + .05, -1, H + 1), (.13, .1, .07), .12, rough=.3); w.put(box(x - .015, x + .015, -1, H + 1), (.16, .12, .08), .17, rough=.3)
    return w


def iron():                                            # cast iron front with columns and arches
    w = Wall((.93, .93, .93), .55); f = noise(N, .8, 71); w.c = w.c * (1 + .02 * f)[..., None]; w.put(box(.3, W - .3, .34, 3.02), (.9, .9, .9), -.14)
    w.put(arch(W / 2, 1.16, .44, 2.96), (.86, .86, .86), -.24); w.put(arch(W / 2, 1.06, .5, 2.86), GLASS, -.3, rough=.06, glass=1., tint=0.)
    for x in (W / 2 - .35, W / 2 + .35): w.put(box(x - .035, x + .035, .5, 2.84), (.85, .85, .85), -.25, rough=.5, glass=0., tint=1.)
    w.put(box(.5, W - .5, 1.78, 1.86), (.85, .85, .85), -.25, rough=.5, glass=0., tint=1.)
    for cx in (0., W):
        d = np.abs(X - cx); m = step(.2, .19, d) * box(-1, W + 1, .4, 2.9); w.h = w.h * (1 - m) + m * (.05 + np.sqrt(np.maximum(.04 - d * d, 0)) * .7); w.put(box(cx - .27, cx + .27, 2.62, 2.92), h=.16); w.put(box(cx - .27, cx + .27, .3, .52), h=.15)
    w.put(box(-1, W + 1, 3.04, 3.32), h=.12); w.put(box(-1, W + 1, 3.24, 3.36), h=.24); w.put(box(-1, W + 1, .0, .12), h=.06); return w


def blank():                                           # wall towards the neighbour
    w = bricks(seed=81); w.c *= (.93 + .05 * noise(N, 1.9, 83))[..., None]; return w


def shop():                                            # display window, 4 m high when used
    w = Wall((.9, .9, .9), .5); w.put(box(.12, W - .12, .08, .55), (.8, .8, .8), -.06); w.put(box(.22, W - .22, .16, .47), (.72, .72, .72), -.09); w.put(box(.12, W - .12, .6, 3.3), (.5, .5, .5), -.06, rough=.4)
    w.pane(.19, W - .19, .66, 2.55, -.12)
    for i in range(4): p = (W - .38) / 4; w.pane(.19 + i * p + .025, .19 + (i + 1) * p - .025, 2.65, 3.22, -.12)
    return w


def door():                                            # entrance with a glazed double door
    w = Wall((.9, .9, .9), .5); w.put(box(.45, W - .45, -.2, 3.25), (.6, .6, .6), -.3, rough=.5); w.put(box(.6, W - .6, -.1, 3.1), (.32, .32, .32), -.34, rough=.4)
    for s in (0, 1): a = .72 + s * .9; w.pane(a, a + .84, .34, 2.25, -.38); w.put(box(a + (.72 if s == 0 else .06), a + (.78 if s == 0 else .12), .85, 1.5), (.75, .62, .3), -.29, rough=.25, glass=0.)
    w.pane(.72, W - .72, 2.42, 3.0, -.38); return w


def shutter():                                         # rolled down for the night, or for good
    w = Wall((.9, .9, .9), .6); s = np.abs(np.sin(Y * np.pi / .1)); m = box(.15, W - .15, -.2, 3.0); n = noise(N, 1.5, 91); w.put(m, (.52, .54, .55), -.1, rough=.45, tint=.25); w.h += m * s * .014; w.c *= (1 - m * (.12 * (1 - s) + .06 * np.maximum(n, 0)))[..., None]; w.put(box(.12, W - .12, 3.0, 3.32), (.4, .41, .42), .04, rough=.45); return w


def lobby():                                           # tall stone and glass foot of a tower
    w = ashlar(4, 2, .012, .004, 95, .06, .95, False); w.put(box(.4, W - .4, -.2, 3.2), (.3, .28, .22), -.2, rough=.35, tint=.1)
    for i in range(2): w.pane(.48 + i * 1.14, .48 + i * 1.14 + 1.1, .06, 3.1, -.25)
    return w


LAYERS = [brick, tenement, brownstone, limestone, deco, glass, concrete, bronze, iron, blank, shop, door, shutter, lobby]


def main():
    out = sys.argv[1]; os.makedirs(out, exist_ok=True); wanted = [f for f in LAYERS if len(sys.argv) < 3 or f.__name__ in sys.argv[2:]]

    def one(f):
        a, b = f().save()
        for tag, im in (("a", a), ("b", b)): open(os.path.join(out, "%s_%s.png" % (f.__name__, tag)), "wb").write(png(im))
    with ThreadPoolExecutor(4) as pool: list(pool.map(one, wanted))
    open(os.path.join(out, "layers.txt"), "w").write("\n".join(f.__name__ for f in LAYERS)); print("%d walls" % len(wanted))


if __name__ == "__main__": main()
