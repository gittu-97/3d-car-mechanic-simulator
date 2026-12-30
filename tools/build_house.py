"""Builds the coastal villa assets/houses/villa.glb.

Only needed to change the model; the game just loads the GLB. Needs Python with numpy.

    python tools/build_house.py [output.glb]

Metres, front towards +Z, origin on the ground in the middle of the house. Nodes:
  House    walls, roof, windows, always drawn
  Palms    always drawn
  Details  railings, tiles at the eaves, plants: the game hides them at a distance
  *-convcolonly  boxes that Godot's importer turns into collision shapes
The colour of the material "Stucco" is changed by the game, "WindowA..C" glow at night.
"""
import json, struct, sys, zlib
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from build_character import noise, normal_map

rng = np.random.default_rng(6)
UP = np.array([0, 1.0, 0])
V = lambda *a: np.array(a, float)
unit = lambda a: a / np.linalg.norm(a)

# --- Collecting polygons ----------------------------------------------------
# material: metres covered by one repeat of its texture
SCALE = {"Stucco": 2.0, "Trim": 2.0, "Stone": 1.6, "Roof": 1.76, "Wood": 1.0, "Metal": 1.0, "Pavers": 1.6, "Clay": 1.0, "Bark": 1.0, "Canvas": 1.0,
         "WindowA": 1, "WindowB": 1, "WindowC": 1, "Frond": 1, "Leaves": 1}
faces = {}       # (part, material) -> list of (points, normals, uvs, triangles)
occluders = []   # big triangles that shade others
colliders = []


def emit(part, mat, p, n, uv, tri): faces.setdefault((part, mat), []).append((np.asarray(p, float), np.asarray(n, float), np.asarray(uv, float), np.asarray(tri, int)))

def flat_uv(p, n, mat):
    a = np.abs(n); s = SCALE[mat]
    if a[1] > .9: return p[:, [0, 2]] / s
    return np.column_stack([p[:, 2] if a[0] > a[2] else p[:, 0], -p[:, 1]]) / s

def poly(mat, pts, uv=None, part="House", solid=False, both=False):
    """Flat polygon, counter-clockwise seen from outside."""
    p = np.array(pts, float); n = unit(np.cross(p, np.roll(p, -1, 0)).sum(0) + 1e-12); tri = [(0, i, i + 1) for i in range(1, len(p) - 1)]
    if solid: occluders.extend(p[list(t)] for t in tri)
    emit(part, mat, p, np.tile(n, (len(p), 1)), flat_uv(p, n, mat) if uv is None else uv, tri)
    if both: emit(part, mat, p, np.tile(-n, (len(p), 1)), flat_uv(p, n, mat) if uv is None else uv, [t[::-1] for t in tri])

def grid(mat, a, b, c, d, cell=.8, part="House", solid=False):
    """Quad divided into cells, so that the baked shading has places to live."""
    a, b, c, d = (np.array(x, float) for x in (a, b, c, d)); n = unit(np.cross(b - a, d - a))
    nu = max(1, int(np.ceil(np.linalg.norm(b - a) / cell))); nv = max(1, int(np.ceil(np.linalg.norm(d - a) / cell)))
    u, v = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1)); u, v = u.ravel()[:, None], v.ravel()[:, None]
    p = (a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v
    tri = [t for j in range(nv) for i in range(nu) for k in [j * (nu + 1) + i] for t in ((k, k + 1, k + nu + 2), (k, k + nu + 2, k + nu + 1))]
    if solid: occluders.extend([np.array([a, b, c]), np.array([a, c, d])])
    emit(part, mat, p, np.tile(n, (len(p), 1)), flat_uv(p, n, mat), tri)

def box(mat, lo, hi, part="House", solid=False, axes=None, skip="", cell=1.6):
    """Box between two corners; `axes` = (origin, x, y, z) places it in another frame."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi; o, X, Y, Z = axes or (V(0, 0, 0), V(1, 0, 0), UP, V(0, 0, 1))
    at = lambda x, y, z: o + X * x + Y * y + Z * z
    for name, q in (("z", ((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))), ("-z", ((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0))),
                    ("x", ((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1))), ("-x", ((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0))),
                    ("y", ((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0))), ("-y", ((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)))):
        if name not in skip.split(): grid(mat, *[at(*c) for c in q], cell=cell, part=part, solid=solid)

def lathe(mat, center, profile, sides=12, part="Details", axis=UP):
    """Surface of revolution, profile = [(radius, height), ...] from bottom to top."""
    axis = unit(np.array(axis, float)); x = unit(np.cross(axis, V(0, 0, 1) if abs(axis[2]) < .9 else V(1, 0, 0))); z = np.cross(x, axis)
    pr = np.array(profile, float); m = len(pr); ang = np.linspace(0, 2 * np.pi, sides + 1); P, N, U = [], [], []
    d = np.gradient(pr, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
    for i in range(m):
        for k, a in enumerate(ang):
            r = x * np.cos(a) + z * np.sin(a); P.append(center + r * pr[i, 0] + axis * pr[i, 1]); N.append(unit(r * d[i, 1] - axis * d[i, 0] + 1e-9)); U.append((k / sides * 2, -pr[i, 1]))
    s = sides + 1; tri = [t for i in range(m - 1) for k in range(sides) for q in [i * s + k] for t in ((q, q + s + 1, q + 1), (q, q + s, q + s + 1))]
    emit(part, mat, P, N, U, tri)


# --- Walls with openings ----------------------------------------------------

def curve(u0, u1, top, rise, n=14):
    t = np.linspace(-1, 1, n + 1); return np.column_stack([(u0 + u1) / 2 + t * (u1 - u0) / 2, top - rise + rise * np.sqrt(np.maximum(1 - t * t, 0))])

def outline(h):
    """Edge of an opening from bottom left over the top to bottom right."""
    u0, v0, u1, v1, _, arch = h
    p = np.vstack([[(u0, v0)], curve(u0, u1, v1, arch) if arch else [(u0, v1), (u1, v1)], [(u1, v0)]])
    return p[np.concatenate([[True], np.linalg.norm(np.diff(p, axis=0), axis=1) > 1e-6])]

def band(at, path, width, d0, d1, mat, part="House"):
    """Moulding along a path in the wall plane, `width` to its outer side, from depth d0 to d1."""
    e = np.diff(path, axis=0); e /= np.linalg.norm(e, axis=1, keepdims=True); n = np.column_stack([-e[:, 1], e[:, 0]])
    m = np.vstack([n[:1], n[:-1] + n[1:], n[-1:]]); m /= np.linalg.norm(m, axis=1, keepdims=True)
    k = np.concatenate([[1], np.clip((m[1:-1] * n[1:]).sum(1), .5, 1), [1]]); out = path + m * (width / k)[:, None]
    for i in range(len(path) - 1):
        a, b, c, d = path[i], path[i + 1], out[i + 1], out[i]
        poly(mat, [at(*a, d1), at(*b, d1), at(*c, d1), at(*d, d1)], part=part)
        poly(mat, [at(*d, d1), at(*c, d1), at(*c, d0), at(*d, d0)], part=part)
        poly(mat, [at(*a, d0), at(*b, d0), at(*b, d1), at(*a, d1)], part=part)

def wall(origin, u, width, height, holes=(), mat="Stucco", plinth=True, thick=.16):
    """Holes: (u0, v0, u1, v1, kind, height of the arch)."""
    origin, u = np.array(origin, float), np.array(u, float); n = np.cross(u, UP)
    at = lambda a, b, d=0.: origin + u * a + UP * b + n * d
    us = sorted({0, width, *[x for h in holes for x in (h[0], h[2])]}); vs = sorted({0, height, *[x for h in holes for x in (h[1], h[3])]})
    for i in range(len(us) - 1):
        for j in range(len(vs) - 1):
            cu, cv = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
            if not any(h[0] < cu < h[2] and h[1] < cv < h[3] for h in holes):
                grid(mat, at(us[i], vs[j]), at(us[i + 1], vs[j]), at(us[i + 1], vs[j + 1]), at(us[i], vs[j + 1]), solid=True)
    for h in holes:
        path = outline(h); u0, v0, u1, v1, kind, arch = h; back = .28 if kind == "open" else thick
        for a, b in zip(path[:-1], path[1:]): poly(mat, [at(*b, 0), at(*a, 0), at(*a, -back), at(*b, -back)])
        poly("Trim", [at(u0, v0, 0), at(u1, v0, 0), at(u1, v0, -back), at(u0, v0, -back)])
        if arch:
            c = curve(u0, u1, v1, arch)
            for a, b in zip(c[:-1], c[1:]): poly(mat, [at(*a), at(*b), at(b[0], v1), at(a[0], v1)])
        globals()["fill_" + kind](at, h, path, (origin, u, n))
    if plinth:
        x = 0
        for h in sorted((h for h in holes if h[1] < .4), key=lambda h: h[0]):
            if h[0] > x: box("Stone", (x, 0, 0), (h[0], .42, .045), axes=(origin, u, UP, n), skip="-z")
            x = h[2]
        if x < width: box("Stone", (x, 0, 0), (width, .42, .045), axes=(origin, u, UP, n), skip="-z")

pane_count = 0
def glazing(at, h, axes, nu, nv, frame=.055, depth=.11, mat=None):
    global pane_count
    u0, v0, u1, v1, _, arch = h; o, u, n = axes; m = mat or "Window" + "ABC"[pane_count % 3]; pane_count += 1
    if arch:
        c = curve(u0, u1, v1, arch); pts = [(u0, v0), (u1, v0), *c[::-1]]
        poly(m, [at(a, b, -depth - .02) for a, b in pts], uv=[((a - u0) / (u1 - u0), 1 - (b - v0) / (v1 - v0)) for a, b in pts])
    else: poly(m, [at(u0, v0, -depth - .02), at(u1, v0, -depth - .02), at(u1, v1, -depth - .02), at(u0, v1, -depth - .02)], uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    ax = (o, u, UP, n); path = outline(h)
    inner = path.copy(); mid = V((u0 + u1) / 2, (v0 + v1 - arch) / 2); inner = mid + (path - mid) * (1 - 2 * frame / np.array([u1 - u0, v1 - v0]))
    band(at, inner, frame * 1.15, -depth - .02, -depth + .035, "Trim"); box("Trim", (u0, v0, -depth - .02), (u1, v0 + frame, -depth + .035), axes=ax, skip="-z")
    height = lambda a: v1 - arch + arch * np.sqrt(max(0, 1 - ((a - (u0 + u1) / 2) / ((u1 - u0) / 2)) ** 2)) if arch else v1
    for i in range(1, nu):
        a = u0 + (u1 - u0) * i / nu; w = .03 if nu > 2 and i % 2 else .02
        box("Trim", (a - w, v0, -depth - .02), (a + w, height(a) - .02, -depth + .02), axes=ax, skip="-z y -y")
    for j in range(1, nv):
        b = v0 + (v1 - arch - v0) * j / (nv if not arch else nv - 1); box("Trim", (u0, b - .015, -depth - .02), (u1, b + .015, -depth + .012), axes=ax, skip="-z x -x")

def surround(at, path, axes, width=.13): band(at, path, width, 0, .05, "Trim")

def sill(h, axes):
    o, u, n = axes; box("Trim", (h[0] - .2, h[1] - .11, 0), (h[2] + .2, h[1], .11), axes=(o, u, UP, n), skip="-z")

def fill_window(at, h, path, axes): glazing(at, h, axes, 2, 3); surround(at, path, axes); sill(h, axes)
def fill_wide(at, h, path, axes): glazing(at, h, axes, 4, 3); surround(at, path, axes, .16); sill(h, axes)
def fill_french(at, h, path, axes): glazing(at, h, axes, 4 if h[2] - h[0] > 2.4 else 2, 4); surround(at, path, axes)
def fill_open(at, h, path, axes): band(at, path, .15, 0, .05, "Trim")

def fill_shutters(at, h, path, axes):
    fill_window(at, h, path, axes); o, u, n = axes; w = (h[2] - h[0]) / 2
    for a in (h[0] - .16 - w, h[2] + .16):
        ax = (o, u, UP, n); b0, b1 = h[1] - .04, h[3] + .06
        box("Canvas", (a, b0, 0), (a + .06, b1, .055), axes=ax, skip="-z"); box("Canvas", (a + w - .06, b0, 0), (a + w, b1, .055), axes=ax, skip="-z")
        for b in (b0, (b0 + b1) / 2 - .04, b1 - .08): box("Canvas", (a + .06, b, 0), (a + w - .06, b + .08, .05), axes=ax, skip="-z x -x")
        for b in np.arange(b0 + .1, b1 - .1, .062):
            if abs(b - (b0 + b1) / 2) > .06: poly("Canvas", [at(a + .06, b, .045), at(a + w - .06, b, .045), at(a + w - .06, b + .066, .012), at(a + .06, b + .066, .012)])

def fill_door(at, h, path, axes):
    u0, v0, u1, v1, _, arch = h; o, u, n = axes; ax = (o, u, UP, n); d = -.12; mid = (u0 + u1) / 2; top = v1 - arch
    glazing(at, (u0, top, u1, v1, "", arch), axes, 4, 1, mat="WindowB"); band(at, outline((u0, v0, u1, top, "", 0)) + V(0, 0), -.06, d, d + .06, "Wood")
    for a, b in ((u0 + .05, mid - .006), (mid + .006, u1 - .05)):
        box("Wood", (a, v0, d - .05), (b, top - .03, d), axes=ax, skip="-z"); w = b - a
        for lo, hi in ((.16, .74), (.86, top - v0 - .2)):
            band(at, np.array([(a + .12, v0 + lo), (a + .12, v0 + hi), (b - .12, v0 + hi), (b - .12, v0 + lo), (a + .12, v0 + lo)]), .035, d, d + .028, "Wood")
            box("Wood", (a + .19, v0 + lo + .07, d), (b - .19, v0 + hi - .07, d + .018), axes=ax, skip="-z")
    for s in (-.09, .09):
        lathe("Metal", at(mid + s, v0 + .92, d + .06), [(0, 0), (.013, .002), (.013, .3), (0, .302)], 8)
        for b in (.97, 1.17): lathe("Metal", at(mid + s, v0 + b, d), [(.022, 0), (.01, .01), (.01, .06)], 8, axis=n)
    surround(at, path, axes, .17)

def fill_garage(at, h, path, axes):
    u0, v0, u1, v1, _, _ = h; o, u, n = axes; ax = (o, u, UP, n); d = -.13; rows, cols = 4, 4; hh = (v1 - v0) / rows; ww = (u1 - u0) / cols
    for r in range(rows):
        lo = v0 + r * hh; box("Trim", (u0, lo + .008, d - .04), (u1, lo + hh - .008, d), axes=ax, skip="-z x -x")
        for c in range(cols):
            a = u0 + c * ww; q = np.array([(a + .09, lo + .1), (a + .09, lo + hh - .1), (a + ww - .09, lo + hh - .1), (a + ww - .09, lo + .1), (a + .09, lo + .1)])
            if r == rows - 1:
                poly("WindowC", [at(*q[k], d + .004) for k in (0, 3, 2, 1)], uv=[(.3, .6), (.7, .6), (.7, .3), (.3, .3)])
            band(at, q, .03, d, d + .018, "Trim")
    poly("Metal", [at(u0, v0, d - .045), at(u1, v0, d - .045), at(u1, v1, d - .045), at(u0, v1, d - .045)]); surround(at, path, axes, .16)


# --- Roofs ------------------------------------------------------------------

def half_tile(a, b, side, up, r=.1, part="Details"):
    """Half-round clay tile from a (thick end) to b."""
    s = 6; P, N, U = [], [], []; d = unit(b - a)
    for e, q, rr in ((0, a, r), (1, b, r * .82)):
        for k in range(s + 1):
            t = np.pi * k / s; v = side * np.cos(t) + up * np.sin(t); P.append(q + v * rr); N.append(v); U.append((.03 + .19 * k / s, .1 + .5 * e))
    tri = [t for k in range(s) for t in ((k, k + s + 2, k + 1), (k, k + s + 1, k + s + 2))]
    if np.dot(np.cross(side, up), d) < 0: tri = [t[::-1] for t in tri]
    emit(part, "Roof", P, N, U, tri)

def hip_roof(x0, z0, x1, z1, y, over=.6, pitch=.42, caps=True, eaves="nsew"):
    x0, z0, x1, z1 = x0 - over, z0 - over, x1 + over, z1 + over; w, d = x1 - x0, z1 - z0; r = min(w, d) / 2; top = y + r * pitch; t = .1
    A, B, C, D = V(x0, y, z1), V(x1, y, z1), V(x1, y, z0), V(x0, y, z0)
    if w > d: E, F = V(x0 + r, top, (z0 + z1) / 2), V(x1 - r, top, (z0 + z1) / 2); slopes = [(A, B, F, E), (B, C, F), (C, D, E, F), (D, A, E)]
    else: E, F = V((x0 + x1) / 2, top, z1 - r), V((x0 + x1) / 2, top, z0 + r); slopes = [(A, B, E), (B, C, F, E), (C, D, F), (D, A, E, F)]
    lift = UP * t; s = SCALE["Roof"]
    for q in slopes:
        along = unit(q[1] - q[0]); n = unit(np.cross(q[1] - q[0], q[-1] - q[0])); rise = np.cross(n, along)
        poly("Roof", [p + lift for p in q], uv=[(np.dot(p - q[0], along) / s, -np.dot(p - q[0], rise) / s) for p in q], solid=True)
        length = np.linalg.norm(q[1] - q[0])
        for k in range(int(length / .22)):
            p = q[0] + lift + along * (.11 + k * .22); half_tile(p - rise * .05 + n * .005, p + rise * .3 - n * .03, along, n, .088)
    for a, b in ((A, B), (B, C), (C, D), (D, A)):       # fascia and soffit
        poly("Trim", [a - UP * .1, b - UP * .1, b + lift, a + lift])
    grid("Trim", D - UP * .1, C - UP * .1, B - UP * .1, A - UP * .1, cell=.7, solid=True)
    for a, b in [(A, E), (B, F if w > d else E), (C, F), (D, E if w > d else F), (E, F)]:
        l = np.linalg.norm(b - a); d_ = (b - a) / l; side = unit(np.cross(d_, UP)); up = np.cross(side, d_)
        if l < .05: continue
        n = max(1, int(l / .38))
        for k in range(n):
            p = a + lift + d_ * (l * k / n); half_tile(p + up * .035, p + d_ * (l / n + .06) + up * .0, side, up, .125, "House")


# --- Things around the house ------------------------------------------------

def railing(points, y, height=1.0):
    for a, b in zip(points[:-1], points[1:]):
        a, b = V(a[0], y, a[1]), V(b[0], y, b[1]); l = np.linalg.norm(b - a); X = (b - a) / l; ax = (a, X, UP, np.cross(X, UP))
        for v, hh, w in ((.09, .04, .025), (height - .05, .05, .04)): box("Trim", (0, v, -w), (l, v + hh, w), "Details", axes=ax, cell=9)
        n = int(l / .125)
        for k in range(n + 1): box("Trim", (l * k / n - .009, .1, -.009), (l * k / n + .009, height - .04, .009), "Details", axes=ax, skip="y -y", cell=9)
        for k in (0, l): box("Trim", (k - .05, 0, -.05), (k + .05, height + .06, .05), "Details", axes=ax, cell=9)

def lantern(p, n):
    p = np.array(p, float); n = np.array(n, float); X = np.cross(UP, n); c = p + n * .16
    box("Metal", (-.05, -.11, 0), (.05, .11, .02), "Details", axes=(p, X, UP, n)); box("Metal", (-.012, .1, 0), (.012, .125, .17), "Details", axes=(p, X, UP, n))
    lathe("Metal", c + UP * .1, [(.095, 0), (.03, .07), (0, .1)], 8); lathe("Metal", c - UP * .17, [(.03, -.03), (.07, 0), (.07, .012)], 8)
    lathe("WindowB", c - UP * .155, [(.055, 0), (.07, .25)], 6)

def card(mat, center, right, up, w, h, part):
    a = center - right * w / 2; b = center + right * w / 2; poly(mat, [a, b, b + up * h, a + up * h], uv=[(0, 1), (1, 1), (1, 0), (0, 0)], part=part, both=True)

def bush(center, radius, height, n, part="Details"):
    for _ in range(n):
        a = rng.uniform(0, 2 * np.pi); r = radius * np.sqrt(rng.random()); base = np.array(center, float) + V(np.cos(a) * r, rng.uniform(-.1, .45) * height, np.sin(a) * r)
        t = rng.uniform(0, 2 * np.pi); tilt = unit(UP + .7 * V(np.cos(a), 0, np.sin(a)) * r / radius); right = unit(np.cross(tilt, V(np.cos(t), 0, np.sin(t))))
        card("Leaves", base, right, tilt, height * 1.0, height * .85, part)

def pot(x, y, z, s=1.):
    lathe("Clay", V(x, y, z), [(.13 * s, 0), (.21 * s, .3 * s), (.24 * s, .33 * s), (.24 * s, .4 * s), (.2 * s, .4 * s), (.19 * s, .34 * s), (0, .34 * s)], 14); bush((x, y + .36 * s, z), .13 * s, .62 * s, 9)

def palm(x, z, height, lean, part="Palms"):
    n = 13; t = np.linspace(0, 1, n); path = np.column_stack([x + lean[0] * t ** 2, height * t, z + lean[1] * t ** 2]); P, N, U = [], [], []; s = 10
    for i in range(n):
        d = unit(np.gradient(path, axis=0)[i]); X = unit(np.cross(d, V(0, 0, 1))); Z = np.cross(X, d); r = .13 + .13 * np.exp(-t[i] * 9) + (.05 if i == n - 1 else 0) + .012 * (i % 2)
        for k in range(s + 1):
            v = X * np.cos(2 * np.pi * k / s) + Z * np.sin(2 * np.pi * k / s); P.append(path[i] + v * r); N.append(v); U.append((k / s, -height * t[i] / 1.2))
    emit(part, "Bark", P, N, U, [q for i in range(n - 1) for k in range(s) for j in [i * (s + 1) + k] for q in ((j, j + s + 2, j + 1), (j, j + s + 1, j + s + 2))])
    top = path[-1]
    for i in range(34):                                 # fronds: upper ones rise, lower ones hang
        a = i * 2.39996 + rng.uniform(-.15, .15); lift = 1.0 - 1.6 * i / 34; l = rng.uniform(2.1, 2.7); out = V(np.cos(a), 0, np.sin(a)); m = 6; P, U = [], []
        for k in range(m + 1):
            q = k / m; c = top + UP * .05 + out * l * q * (1 - .18 * q * abs(lift)) + UP * l * (lift * q * .75 - .62 * q * q)
            w = .44 * (np.sin(np.pi * min(q * .9 + .12, 1)) ** .6); side = np.cross(UP, out)
            for e, drop in ((-1, .38), (0, 0), (1, .38)): P.append(c + side * e * w - UP * drop * w); U.append(((e + 1) / 2, 1 - q))
        tri = [t for k in range(m) for e in (0, 1) for j in [k * 3 + e] for t in ((j, j + 1, j + 4), (j, j + 4, j + 3))]; P = np.array(P)
        nn = np.tile(unit(UP + out * .3), (len(P), 1)); emit(part, "Frond", P, nn, U, tri); emit(part, "Frond", P, nn * [1, .3, 1], U, [t[::-1] for t in tri])
    colliders.append(((x - .2, 0, z - .2), (x + .2, 3, z + .2)))


# --- The villa --------------------------------------------------------------

def villa():
    X, Z = V(1, 0, 0), V(0, 0, 1); H, F = 6.3, 3.2           # eaves of the main block, floor of the terrace
    # Main block x -6.5..2, z -5..5
    wall((-6.5, 0, 5), X, 8.5, H, [(1.0, .75, 3.7, 2.75, "wide", .55), (5.3, .16, 7.3, 2.95, "door", .6), (1.65, 4.1, 2.95, 5.55, "shutters", 0), (5.05, 4.55, 7.55, 5.75, "wide", .35)])
    wall((-6.5, 0, -5), Z, 10, H, [(1.4, .95, 2.8, 2.4, "window", 0), (6.2, .75, 8.2, 2.5, "wide", 0), (1.8, 4.1, 3.0, 5.55, "window", 0), (6.6, 4.1, 7.8, 5.55, "shutters", 0)])
    wall((2, 0, -5), -X, 8.5, H, [(1.0, .16, 4.4, 2.5, "french", 0), (5.7, .95, 7.3, 2.4, "window", 0), (1.7, 4.1, 2.9, 5.55, "window", 0), (5.6, 4.1, 6.8, 5.55, "window", 0)])
    wall((2, F, 5), -Z, 10, H - F, [(1.0, .9, 2.2, 2.35, "window", 0)], plinth=False)
    wall((2, 0, 5), -Z, .4, F)
    # Garage and the room behind the terrace, x 2..6.5
    wall((2, 0, 4.6), X, 4.5, F, [(.65, .02, 3.85, 2.4, "garage", 0)])
    wall((6.5, 0, 4.6), -Z, 9.6, F, [(4.6, 1.35, 5.9, 2.4, "window", 0), (7.2, 1.35, 8.5, 2.4, "window", 0)])
    wall((2, F, 1.2), X, 4.5, 2.8, [(1.0, .06, 3.5, 2.3, "french", .3)], plinth=False)
    wall((6.5, F, 1.2), -Z, 6.2, 2.8, [(1.0, .9, 2.2, 2.3, "window", 0), (3.9, .9, 5.1, 2.3, "window", 0)], plinth=False)
    wall((6.5, 0, -5), -X, 4.5, F + 2.8, [(1.4, 1.2, 3.0, 2.4, "window", 0), (1.6, 4.1, 2.8, 5.5, "window", 0)])
    grid("Pavers", (2, F + .02, 4.6), (6.5, F + .02, 4.6), (6.5, F + .02, 1.2), (2, F + .02, 1.2), solid=True)
    # Mouldings
    for a, b, c, d in ((-6.5, 5, 2, 5), (-6.5, -5, -6.5, 5), (2, -5, -6.5, -5)):
        o = V(a, 0, b); u = unit(V(c - a, 0, d - b)); l = np.hypot(c - a, d - b); ax = (o, u, UP, np.cross(u, UP))
        box("Trim", (-.07, F - .06, 0), (l + .07, F + .1, .07), axes=ax, skip="-z"); box("Trim", (-.1, H - .32, 0), (l + .1, H - .08, .1), axes=ax, skip="-z")
    for o, u, l in (((2, 0, 4.6), X, 4.5), ((6.5, 0, 4.6), -Z, 9.6)):
        ax = (V(*o), u, UP, np.cross(u, UP)); box("Trim", (-.02, F - .1, 0), (l + .12, F + .13, .12), axes=ax, skip="-z"); box("Trim", (-.02, F - .2, 0), (l + .06, F - .1, .06), axes=ax, skip="-z")
    box("Trim", (2, F - .06, 4.5), (6.62, F + .13, 4.6), skip="z -y"); box("Trim", (6.4, F - .06, 1.2), (6.5, F + .13, 4.6), skip="x -y")
    railing([(2.08, 4.55), (6.45, 4.55), (6.45, 1.28)], F + .13, .92)
    # Roofs
    hip_roof(-6.5, -5, 2, 5, H, .62); hip_roof(1.2, -5, 6.5, 1.2, F + 2.8, .5, .4)
    # Porch x -2.1..1.7, z 5..6.7, open arches on three sides
    x0, x1, z1, P = -2.1, 1.7, 6.7, 3.35; w = x1 - x0; t = .28
    wall((x0, 0, z1), X, w, P, [(.65, .16, w - .65, 2.95, "open", .85)]); wall((x1, 0, z1), -Z, z1 - 5, P, [(.42, .16, 1.42, 2.75, "open", .5)]); wall((x0, 0, 5), Z, z1 - 5, P, [(.28, .16, 1.28, 2.75, "open", .5)])
    for o, u, l, h in (((x1, 0, z1 - t), -X, w, (.65, .16, w - .65, 2.95, "", .85)), ((x0 + t, 0, z1), -Z, z1 - 5, (.42, .16, 1.42, 2.75, "", .5)), ((x1 - t, 0, 5), Z, z1 - 5, (.28, .16, 1.28, 2.75, "", .5))):
        o = V(*o); at = lambda a, b, o=o, u=u: o + u * a + UP * b; c = curve(h[0], h[2], h[3], h[5])    # inner faces
        grid("Stucco", at(0, 0), at(h[0], 0), at(h[0], P), at(0, P)); grid("Stucco", at(h[2], 0), at(l, 0), at(l, P), at(h[2], P)); grid("Stucco", at(h[0], h[3]), at(h[2], h[3]), at(h[2], P), at(h[0], P))
        for a, b in zip(c[:-1], c[1:]): poly("Stucco", [at(*a), at(*b), at(b[0], h[3]), at(a[0], h[3])])
    box("Pavers", (x0 - .05, 0, 5), (x1 + .05, .16, z1 + .06), solid=True, skip="-z -y", cell=.6); box("Pavers", (x0 + .3, 0, z1 + .06), (x1 - .3, .08, z1 + .42), skip="-z -y")
    grid("Trim", (x0, P - .02, 5), (x1, P - .02, 5), (x1, P - .02, z1), (x0, P - .02, z1)); hip_roof(x0, 4.2, x1, z1, P + .05, .36, .36)
    # Small things
    for x in (-1.55, 1.15): lantern((x, 2.05, 5), Z)
    lantern((2.33, 2.1, 4.6), Z); lantern((6.17, 2.1, 4.6), Z)
    pot(-1.68, .16, 6.1, 1.05); pot(1.28, .16, 6.1, 1.05); pot(2.5, F + .13, 4.1); pot(6.0, F + .13, 4.1, 1.2)
    for x, z, y, n in ((-6.42, 5.09, H, Z), (6.42, -5.09, F + 2.8, -Z), (-6.42, -5.09, H, -Z)): box("Trim", (x - .04, .1, z - .045), (x + .04, y - .1, z + .045), cell=9)
    box("Metal", (6.75, .1, -3.6), (7.5, .85, -2.85), "Details"); box("Stone", (6.68, 0, -3.67), (7.57, .1, -2.78), "Details")   # air conditioner
    lathe("Metal", V(7.12, .85, -3.22), [(.3, 0), (.3, .03), (.05, .04)], 18)
    for v in np.arange(.16, .82, .055): box("Trim", (6.74, v, -3.61), (7.51, v + .012, -2.84), "Details", cell=9)
    box("Metal", (6.5, 1.35, 3.6), (6.62, 1.85, 3.95), "Details")
    for x, z, y in ((-4.2, -2.4, 7.55), (.2, -2.9, 7.4)): lathe("Metal", V(x, y, z), [(.06, 0), (.06, .55), (.1, .56), (.1, .64), (0, .68)], 10)
    # Lounge chairs on the terrace
    for x in (3.4, 4.7):
        box("Wood", (x - .3, F + .28, 2.4), (x + .3, F + .34, 3.7), "Details"); ax = (V(x, F + .34, 2.4), X, unit(V(0, .8, -.6)), unit(V(0, .6, .8))); box("Canvas", (-.28, 0, 0), (.28, .75, .07), "Details", axes=ax)
        box("Canvas", (x - .28, F + .34, 2.42), (x + .28, F + .42, 3.68), "Details")
        for a in (-.26, .26):
            for z in (2.5, 3.6): box("Wood", (x + a - .025, F + .02, z - .025), (x + a + .025, F + .3, z + .025), "Details", cell=9)
    # Planting
    box("Stone", (-6.4, 0, 6.25), (-2.55, .28, 6.4), cell=.8); box("Stone", (-6.4, 0, 5.0), (-6.25, .28, 6.3), cell=.8); box("Bark", (-6.3, 0, 5.05), (-2.5, .2, 6.3), skip="-y")
    for x in np.arange(-5.95, -2.6, .55): bush((x, .18, 5.65 + rng.uniform(-.15, .15)), .34, .62, 11)
    bush((-6.05, .2, 5.5), .3, 1.6, 16)
    palm(-4.9, 9.4, 6.4, (.5, .35)); palm(-3.6, 10.4, 5.0, (-.35, .5)); bush((-4.4, 0, 9.8), .8, .55, 26, "Details")
    # Collision
    colliders.extend([((-6.5, 0, -5), (2, H, 5)), ((2, 0, -5), (6.5, F, 4.6)), ((2, F, -5), (6.5, F + 2.8, 1.2)), ((x0, 0, z1 - t), (x0 + .65, P, z1)), ((x1 - .65, 0, z1 - t), (x1, P, z1)),
                      ((x0, 0, 5), (x1, .16, z1)), ((x0, P - .4, 5), (x1, P + .6, z1)), ((-6.4, 0, 5), (-2.55, .28, 6.4)), ((6.7, 0, -3.65), (7.55, .9, -2.8))])


# --- Baked shading ----------------------------------------------------------

def shade(p, n, rays=48, reach=3.2):
    """How open each point is: rays against the big faces and the ground."""
    T = np.array(occluders, np.float32); lo, hi = T.min(1), T.max(1)
    k = np.arange(rays) + .5; phi = k * 2.39996; r = np.sqrt(k / rays); local = np.column_stack([r * np.cos(phi), r * np.sin(phi), np.sqrt(1 - r * r)]).astype(np.float32)
    key = np.round(np.column_stack([p, n]), 2); _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True); q, m = p[first].astype(np.float32), n[first].astype(np.float32); out = np.zeros(len(q))
    cell = np.floor(q / 1.5).astype(int); order = np.lexsort(cell.T); cuts = np.flatnonzero(np.any(np.diff(cell[order], axis=0), axis=1)) + 1
    def batch(ids):
        P, N = q[ids], m[ids]; h = np.where(np.abs(N[:, 1:2]) < .9, UP, V(1, 0, 0)).astype(np.float32); X = np.cross(h, N); X /= np.linalg.norm(X, axis=1, keepdims=True); Y = np.cross(N, X)
        D = (local[None, :, :1] * X[:, None] + local[None, :, 1:2] * Y[:, None] + local[None, :, 2:] * N[:, None]).reshape(-1, 3); O = np.repeat(P + N * np.float32(.02), rays, 0)
        near = np.full(len(D), reach); down = D[:, 1] < -1e-3; near[down] = np.minimum(near[down], np.maximum(O[down, 1], 0) / -D[down, 1]); ground = near < reach; dark = np.zeros(len(D), bool)
        t3 = T[np.all((lo < P.max(0) + reach) & (hi > P.min(0) - reach), axis=1)]; a, e1, e2 = t3[:, 0], t3[:, 1] - t3[:, 0], t3[:, 2] - t3[:, 0]
        if len(t3):
            # Moeller-Trumbore, written with matrix products: all rays against all triangles
            w = np.cross(e1, e2); det = -D @ w.T; inv = np.where(np.abs(det) > 1e-7, 1 / np.where(det == 0, 1, det), 0)
            c = np.cross(O, D); t = (O @ w.T - (a * w).sum(1)) * inv
            # u = det(D, e2, O - a), v = -det(D, e1, O - a)
            u = (c @ e2.T - D @ np.cross(e2, a).T) * inv; v = -(c @ e1.T - D @ np.cross(e1, a).T) * inv
            hit = np.where((inv != 0) & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > .005), t, reach).min(1); dark = hit < near; near = np.minimum(near, hit)
        loss = (1 - near / reach) * np.where(dark, 1., np.where(ground, .45, 0)); out[ids] = 1 - loss.reshape(-1, rays).mean(1)
    with ThreadPoolExecutor(6) as pool: list(pool.map(batch, [c[i:i + 64] for c in np.split(order, cuts) for i in range(0, len(c), 64)]))
    return out[back.ravel()]


# --- Textures ---------------------------------------------------------------

def png(a):
    a = np.clip(a, 0, 255).astype(np.uint8); h, w, c = a.shape; raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if c == 4 else 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")

def srgb(c): c = np.clip(c, 0, 1); return np.where(c < .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055) * 255
def rough_map(r): r = np.clip(r, 0, 1) * 255; return np.stack([np.full_like(r, 255), r, np.zeros_like(r)], -1)
def tone(color, k): return np.array(color)[None, None] * k[..., None]

def textures():
    n = 512; y, x = np.mgrid[0:n, 0:n] / n; out = {}
    a, b = noise(n, 1.6, 21), noise(n, .7, 22); lump = noise(n, 1.1, 23)
    out["Stucco"] = (srgb(tone((1, 1, 1), .88 + .035 * a + .015 * b)), rough_map(.9 + .03 * b), normal_map(lump * .8 + b * .35, .28))
    out["Trim"] = (srgb(tone((.84, .82, .77), .95 + .03 * a)), rough_map(.7 + .05 * a), None)
    # Coursed stone, bricks offset row by row
    def blocks(rows, cols, gap, seed):
        r = np.floor(y * rows).astype(int); xs = x * cols + (r % 2) * .5; c = np.floor(xs).astype(int) % cols; fx, fy = xs % 1, (y * rows) % 1
        edge = np.minimum(np.minimum(fx, 1 - fx) / cols, np.minimum(fy, 1 - fy) / rows); return np.clip(edge / gap, 0, 1), np.random.default_rng(seed).random((rows, cols))[r, c]
    e, v = blocks(8, 4, .008, 1); out["Stone"] = (srgb(tone((.5, .43, .34), (.7 + .4 * v + .06 * a) * (.55 + .45 * e))), rough_map(.88 + .04 * b), normal_map(e * 3 + lump * .5, .8))
    e, v = blocks(16, 8, .006, 2); out["Pavers"] = (srgb(tone((.46, .37, .3), (.75 + .35 * v + .07 * a) * (.5 + .5 * e))), rough_map(.86 + .05 * b), normal_map(e * 2 + b * .3, .8))
    # Barrel tiles: 8 columns and 5 rows of 1.76 m
    cols, rows = 8, 5; fx = (x * cols) % 1; c = np.floor(x * cols).astype(int); yy = y * rows; r = np.floor(yy).astype(int); fy = yy % 1
    cover = np.sqrt(np.clip(1 - ((fx - .5) / .33) ** 2, 0, 1)); pan = -.55 * np.sqrt(np.clip(1 - ((np.minimum(fx, 1 - fx)) / .2) ** 2, 0, 1)); hgt = np.where(cover > 0, cover, pan) + .5 * fy
    v = np.random.default_rng(3).random((rows, cols, 2))[r, c]; lip = np.clip((1 - fy) / .05, 0, 1); gap = np.clip((fy) / .1, 0, 1)
    col = np.stack([.27 + .17 * v[..., 0], .095 + .075 * v[..., 0] + .03 * v[..., 1], .05 + .045 * v[..., 1]], -1); k = (.62 + .38 * np.clip(hgt, 0, 1)) * (.55 + .45 * lip) * (.6 + .4 * gap) * (.95 + .08 * a)
    out["Roof"] = (srgb(col * k[..., None]), rough_map(.78 + .06 * b), normal_map(hgt * 13, .5))
    g = np.random.default_rng(5).normal(size=n)[None] * .5 + noise(n, 1.4, 9) * .5
    out["Wood"] = (srgb(tone((.2, .085, .035), .9 + .22 * g)), rough_map(.45 + .07 * g), normal_map(np.repeat(g[:1], n, 0) * 1.0, .3))
    rings = np.sin(y * 2 * np.pi * 9 + .8 * np.sin(x * 4 * np.pi)); out["Bark"] = (srgb(tone((.3, .25, .19), .85 + .14 * rings + .08 * b)), rough_map(.95 + 0 * a), normal_map(rings * 2 + b, .5))
    # Windows: dark room, curtains, a lit version for the night
    m = 256; yy, xx = np.mgrid[0:m, 0:m] / m
    for i, open_ in enumerate((.27, .2, .33)):
        edge = open_ + .04 * np.sin(yy * 3 + i) * yy; side = np.minimum(xx, 1 - xx); cloth = np.clip((edge - side) * 60, 0, 1); fold = .72 + .28 * np.sin(side * 2 * np.pi * 17 + np.sin(yy * 4))
        room = .04 + .13 * np.clip(1 - yy * 1.25, 0, 1) ** 1.5 + .03 * (np.sin((xx + yy * .55) * 9 + i) > .82); day = tone((.9, 1, 1.05), room) * (1 - cloth[..., None]) + tone((.42, .4, .36), fold) * cloth[..., None] * (.55 + .45 * yy[..., None])
        lamp = np.exp(-(((xx - .4 - .1 * i) / .3) ** 2 + ((yy - .35) / .35) ** 2)); night = tone((1, .8, .52), .3 + .7 * lamp) * (1 - cloth[..., None]) + tone((1, .72, .42), fold * (.35 + .4 * lamp)) * cloth[..., None]
        out["Window" + "ABC"[i]] = (srgb(day), None, None, srgb(night))
    # Palm frond, tip at the top: midrib with leaflets
    h, w = 512, 256; im = np.zeros((h, w, 4)); im[..., :3] = srgb(V(.09, .17, .035)); r2 = np.random.default_rng(8)
    for s in (-1, 1):
        for t in np.linspace(.03, .98, 74):
            l = 1.0 * np.sin(np.pi * min(t * .86 + .13, 1)) ** .5; tint = srgb(V(.1, .2, .04) * r2.uniform(.65, 1.45)); y0 = h * (1 - t); ww = 3.1
            for q in np.linspace(0, 1, 260):
                px = w / 2 + s * q * l * w * .49; py = y0 - q * 62 * (1 - .25 * q) + 9 * q * q; hw = ww * (1 - q) ** .55 * (.5 + min(q * 5, .5)); y1, y2 = int(max(py - hw, 0)), int(min(py + hw + 1, h)); xi = int(np.clip(px, 0, w - 1))
                if y2 > y1: im[y1:y2, xi, :3] = tint * (.85 + .3 * q); im[y1:y2, xi, 3] = 255
    im[:, w // 2 - 3:w // 2 + 3] = [*srgb(V(.24, .27, .09)), 255]; out["Frond"] = (im, None, None)
    # Leaves with pink blossoms
    m = 256; im = np.zeros((m, m, 4)); im[..., :3] = srgb(V(.05, .12, .03)); gy, gx = np.mgrid[0:m, 0:m]
    for i in range(170):
        t = r2.uniform(0, np.pi); cx, cy = m / 2 + r2.normal(0, .2) * m, m * (1 - abs(r2.normal(.42, .22))); flower = i > 118; l, ww = (11, 8) if flower else (r2.uniform(14, 22), r2.uniform(5, 8))
        dx, dy = gx - cx, gy - cy; u, v = dx * np.cos(t) + dy * np.sin(t), -dx * np.sin(t) + dy * np.cos(t); mask = (u / l) ** 2 + (v / ww) ** 2 < 1
        im[mask, :3] = srgb((V(.62, .05, .22) if flower else V(.07, .17, .035)) * r2.uniform(.65, 1.35)); im[mask, 3] = 255
    im[:2] = im[-1:] = 0; im[:, :2] = im[:, -2:] = 0; out["Leaves"] = (im, None, None)
    return out


# material: colour factor, roughness, metallic
LOOK = {"Stucco": ((.86, .55, .45), 1, 0), "Metal": ((.045, .045, .05), .45, .7), "Clay": ((.5, .22, .12), .85, 0), "Canvas": ((.05, .22, .25), .8, 0), "WindowA": ((1, 1, 1), .07, .25), "WindowB": ((1, 1, 1), .07, .25), "WindowC": ((1, 1, 1), .07, .25),
        "Frond": ((1, 1, 1), .75, 0), "Leaves": ((1, 1, 1), .8, 0)}


def write(path):
    chunks, views, acc, images, tx, mats, meshes, nodes = [], [], [], [], [], [], [], []
    def view(b, target=None):
        v = {"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(b)}
        if target: v["target"] = target
        chunks.append(b + b"\0" * (-len(b) % 4)); views.append(v); return len(views) - 1
    def access(a, kind, comp, target, bounds=False):
        d = {"bufferView": view(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
        if bounds: d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    def image(a): images.append({"bufferView": view(png(a)), "mimeType": "image/png"}); tx.append({"source": len(images) - 1, "sampler": 0}); return {"index": len(tx) - 1}
    texs = textures(); index = {}
    for m in dict.fromkeys(k[1] for k in faces):
        color, r, metal = LOOK.get(m, ((1, 1, 1), 1, 0)); index[m] = len(mats); pbr = {"baseColorFactor": [*color, 1], "metallicFactor": metal, "roughnessFactor": r}; d = {"name": m, "pbrMetallicRoughness": pbr}
        if m in texs:
            t = texs[m]; pbr["baseColorTexture"] = image(t[0])
            if t[1] is not None: pbr["metallicRoughnessTexture"] = image(t[1])
            if t[2] is not None: d["normalTexture"] = image(t[2])
            if len(t) > 3: d["emissiveTexture"] = image(t[3]); d["emissiveFactor"] = [1, 1, 1]
            if t[0].shape[2] == 4: d["alphaMode"] = "MASK"; d["alphaCutoff"] = .4
        mats.append(d)
    for part in dict.fromkeys(k[0] for k in faces):
        prims, count = [], 0
        for (pp, m), items in faces.items():
            if pp != part: continue
            P = np.vstack([i[0] for i in items]); N = np.vstack([i[1] for i in items]); U = np.vstack([i[2] for i in items]); off = np.cumsum([0] + [len(i[0]) for i in items[:-1]]); T = np.vstack([i[3] + o for i, o in zip(items, off)])
            N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
            inward = np.vstack([np.tile(i[0].mean(0), (len(i[0]), 1)) for i in items]) - P       # corners are sampled slightly inside their face
            ao = np.ones(len(P)) if part == "Palms" or m.startswith("Window") or m == "Leaves" else shade(P + inward * .03, N)
            c = .34 + .66 * np.clip(ao * 1.08, 0, 1) ** 1.25
            if m == "Leaves": c = c * (.6 + .4 * np.clip(P[:, 1] % 3.3 / .8, 0, 1))
            if m in ("Stucco", "Stone"): c = c * (.86 + .14 * np.clip(P[:, 1] / .8, 0, 1))
            C = np.column_stack([c, c, c, np.ones(len(c))]).astype("<f4")
            prims.append({"attributes": {"POSITION": access(P.astype("<f4"), "VEC3", 5126, 34962, True), "NORMAL": access(N.astype("<f4"), "VEC3", 5126, 34962), "TEXCOORD_0": access(U.astype("<f4"), "VEC2", 5126, 34962), "COLOR_0": access(C, "VEC4", 5126, 34962)},
                          "indices": access(T.reshape(-1).astype("<u4"), "SCALAR", 5125, 34963), "material": index[m]}); count += len(T)
        print("%-8s %6d triangles, %d materials" % (part, count, len(prims))); nodes.append({"name": part, "mesh": len(meshes)}); meshes.append({"name": part, "primitives": prims})
    for i, (lo, hi) in enumerate(colliders):
        p = np.array([[(lo, hi)[k >> a & 1][a] for a in range(3)] for k in range(8)], "<f4"); q = np.array([0, 2, 1, 1, 2, 3, 4, 5, 6, 5, 7, 6, 0, 1, 4, 1, 5, 4, 2, 6, 3, 3, 6, 7, 0, 4, 2, 2, 4, 6, 1, 3, 5, 3, 7, 5], "<u4")
        nodes.append({"name": "Solid%d-convcolonly" % i, "mesh": len(meshes)}); meshes.append({"name": "Solid%d" % i, "primitives": [{"attributes": {"POSITION": access(p, "VEC3", 5126, 34962, True)}, "indices": access(q, "SCALAR", 5125, 34963)}]})
    root = {"name": "Villa", "children": list(range(len(nodes)))}; nodes.append(root)
    j = {"asset": {"version": "2.0", "generator": "CarDesigner build_house.py"}, "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes, "meshes": meshes, "materials": mats, "textures": tx, "images": images,
         "samplers": [{"wrapS": 10497, "wrapT": 10497, "magFilter": 9729, "minFilter": 9987}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": sum(map(len, chunks))}]}
    t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4); b = b"".join(chunks)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(b)) + struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(b), 0x004E4942) + b)
    print(path, "%.1f MB" % ((28 + len(t) + len(b)) / 1e6))


if __name__ == "__main__":
    villa(); write(sys.argv[1] if len(sys.argv) > 1 else "assets/houses/villa.glb")
