"""Turns the downloaded CC0 photo textures (docs/ASSET_LIST.md) into the surfaces of the game.

    python tools/fetch_assets.py <downloads>
    python tools/build_photos.py <downloads> <godot console program> [surface ...]

Colours are matched to the brightness the game was tuned for, so its tints keep working. Writes
assets/textures/<surface>.jpg, _n.jpg (normal map) and _r.jpg (red = occlusion, green = roughness),
and branches and grass tufts put together from photographed leaves.
"""
import json, os, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "assets", "textures")
# surface: (download, pixels, mean brightness in linear light, share of the photo's own colour, contrast)
SURFACES = {
    "asphalt": ("clean_asphalt", 2048, .059, .5, 1.25), "oldasphalt": ("asphalt_02", 2048, .06, .6, 1.0), "pavement": ("concrete_pavement_02", 2048, .3, .75, 1.0),
    "concrete": ("concrete_floor_worn_001", 1024, .306, .8, 1.2), "garagefloor": ("garage_floor", 2048, .187, .45, 1.0), "gravel": ("gravel_floor_02", 2048, .228, 1, 1.0),
    "grass": ("Grass004", 2048, .124, .8, 1.0), "soil": ("dirt_floor", 1024, .112, .75, 1.0), "plaster": ("PaintedPlaster017", 1024, .856, 0, 1.0),
    "shutter": ("painted_metal_shutter", 1024, .6, .1, 1.0), "sheet": ("box_profile_metal_sheet", 1024, .65, 0, 1.0), "bark": ("pine_bark", 1024, .13, .75, 1.0),
    "wood": ("plywood", 1024, .201, 1, 1.0), "leather": ("Leather026", 1024, .85, 0, 1.0), "fabric": ("poly_wool_herringbone", 1024, .75, 0, 1.4),
    "rubber": ("Rubber004", 1024, .8, 0, .6), "rooftiles": ("clay_roof_tiles_02", 1024, .16, .85, 1.0),
}
ROUGH = dict(asphalt=.85, oldasphalt=.88, pavement=.87, concrete=.85, gravel=.92, plaster=.88, fabric=.93, leather=.55, rubber=.8, shutter=.6, sheet=.5, bark=.93)  # wanted average
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/{0}"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map={1}\nmipmaps/generate=true\nmipmaps/preserve_alpha_test_coverage={2}\nmipmaps/alpha_test_threshold=0.4\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n'
linear = lambda v: np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055) ** 2.4)
srgb = lambda v: np.where(v <= .0031308, v * 12.92, 1.055 * np.clip(v, 1e-9, 1) ** (1 / 2.4) - .055)
GREY = np.array([.3, .6, .1])


def files(root, name):
    """Colour, normal map and roughness of a download; the last as one packed or two files."""
    d = os.path.join(root, name); u = os.path.join(d, "unzipped")
    if os.path.isdir(u):
        f = {k: os.path.join(u, n) for n in os.listdir(u) for k in ("Color", "NormalGL", "Roughness", "AmbientOcclusion", "Opacity") if n.endswith("_" + k + ".jpg")}
        return f
    f = {k: os.path.join(d, n) for n in os.listdir(d) for k, e in (("Color", "_diff_2k.jpg"), ("NormalGL", "_nor_gl_2k.jpg"), ("Arm", "_arm_2k.jpg")) if n.endswith(e)}
    assert len(f) == 3, (name, f); return f


def cutouts(im, across, down):
    """The leaves of a sheet as separate pictures with their stem at the bottom middle."""
    out = []; h, w = im.shape[0] // down, im.shape[1] // across
    for r in range(down):
        for c in range(across):
            p = im[r * h:(r + 1) * h, c * w:(c + 1) * w]; ys, xs = np.nonzero(p[..., 3] > .5); p = p[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
            foot = np.nonzero(p[-6:, :, 3] > .5)[1].mean(); half = int(max(foot, p.shape[1] - foot)) + 2; q = np.zeros((p.shape[0], 2 * half, 4)); x0 = int(half - foot); q[:, x0:x0 + p.shape[1]] = p; out.append(q)
    return out


def stamp(im, leaf, x, y, angle, length, tint, squash=1.):
    """Lays a leaf with its foot at x, y and its tip in direction `angle` (0 = up, clockwise)."""
    s = leaf.shape[0] / length; n = im.shape[0]; half = leaf.shape[1] / 2 / s * squash; ends = [(x + o * half * np.cos(angle) + t * length * np.sin(angle), y + o * half * np.sin(angle) - t * length * np.cos(angle)) for o in (-1, 1) for t in (0, 1)]
    x0, y0 = (max(0, int(min(e[i] for e in ends)) - 1) for i in (0, 1)); x1, y1 = (min(n, int(max(e[i] for e in ends)) + 2) for i in (0, 1))
    if y1 <= y0 or x1 <= x0: return
    yy, xx = np.mgrid[y0:y1, x0:x1]; dx, dy = xx + .5 - x, yy + .5 - y; ca, sa = np.cos(angle), np.sin(angle)
    along = dx * sa - dy * ca; side = (dx * ca + dy * sa) / squash; v = leaf.shape[0] - 1 - along * s; u = leaf.shape[1] / 2 + side * s
    ok = (v >= 0) & (v < leaf.shape[0] - 1) & (u >= 0) & (u < leaf.shape[1] - 1); vi, ui = np.where(ok, v, 0).astype(int), np.where(ok, u, 0).astype(int); fv, fu = (np.where(ok, v, 0) - vi)[..., None], (np.where(ok, u, 0) - ui)[..., None]
    p = leaf[vi, ui] * (1 - fv) * (1 - fu) + leaf[vi + 1, ui] * fv * (1 - fu) + leaf[vi, ui + 1] * (1 - fv) * fu + leaf[vi + 1, ui + 1] * fv * fu
    a = np.where(ok, np.clip((p[..., 3] - .35) / .3, 0, 1), 0)[..., None]; t = im[y0:y1, x0:x1]
    # A soft dark border below each leaf separates it from those underneath
    t[..., :3] = t[..., :3] * (1 - a) + p[..., :3] * tint * a; t[..., 3:] = np.maximum(t[..., 3:], a)


def shrink(im):
    n = im.shape[0] // 2; a = im[..., 3:]; s = lambda v: v.reshape(n, 2, n, 2, -1).sum((1, 3)); w = s(a); c = s(im[..., :3] * a) / np.maximum(w, 1e-6)
    full = im[..., :3][im[..., 3] > .5].mean(0); return np.concatenate([np.where(w > 0, c, full), w / 4], -1)


def match(im, mean):
    """Scales the colour of the visible part to the wanted average."""
    im = im.copy(); im[..., :3] *= np.array(mean) / im[..., :3][im[..., 3] > .5].mean(0); return im


def branch(leaves, mean, size, step, seed, most):
    m = 2048; im = np.zeros((m, m, 4)); r = np.random.default_rng(seed); spots = []
    def twig(x, y, a, l, depth):
        n = int(l / 6)
        for k in range(n):
            a += r.normal(0, .035); x += np.sin(a) * 6; y -= np.cos(a) * 6; w = max(2, int((10 - depth * 3) * (1 - .7 * k / n)))
            if 16 < x < m - 16 and 16 < y < m - 16: im[int(y) - w:int(y) + w, int(x) - w:int(x) + w] = [.09, .06, .035, 1]
            if depth < 2 and k % (14 + 5 * depth) == 7 and k > n * .1: twig(x, y, a + r.choice([-1, 1]) * r.uniform(.5, 1.1), l * r.uniform(.32, .52) * (1 - .4 * k / n), depth + 1)
            if k % step == step // 2 and (depth > 0 or k > n * .25): spots.append((x, y, a))
        spots.append((x, y, a))
    twig(m / 2, m - 10, 0, m * .74, 0); r.shuffle(spots); spots = spots[:most]
    for i, (x, y, a) in enumerate(spots):
        for s in (-1, 1):
            light = .5 + .75 * i / len(spots); stamp(im, leaves[r.integers(len(leaves))], x, y, a + s * r.uniform(.25, 1.3), r.uniform(.75, 1.2) * size, light * r.uniform(.85, 1.15) * np.array([r.uniform(.85, 1.2), 1, r.uniform(.8, 1.1)]), r.uniform(.6, 1))
    return match(shrink(im), mean)


def tuft(blades, mean, seed):
    m = 2048; im = np.zeros((m, m, 4)); r = np.random.default_rng(seed); count = 110
    for i in range(count):
        x = m * r.uniform(.2, .8); q = i / count; stamp(im, blades[r.integers(len(blades))], x, m + 6, r.normal(0, .16) + (x / m - .5) * .45, m * r.uniform(.5, .97) * (1.05 - .6 * abs(x / m - .5)), (.5 + .7 * q) * r.uniform(.8, 1.2), r.uniform(.5, 1.0))
    im[..., :3] *= (1.15 - .7 * np.linspace(0, 1, m) ** 2)[:, None, None]; out = match(shrink(im), mean); return out


def surface(name, src, size, mean, own, contrast, raw):
    read = lambda k: np.fromfile(raw + name + k + ".raw", np.uint8).reshape(size, size, 4)[..., :3].astype(np.float32) / 255
    out = lambda k, im: np.concatenate([np.clip(im, 0, 1) * 255 + .5, np.full((size, size, 1), 255)], -1).astype(np.uint8).tofile(raw + "out_" + name + k + ".raw")
    c = linear(read("Color")); g = c @ GREY; c = g[..., None] * (1 - own) + c * own; avg = c.reshape(-1, 3).mean(0); c = avg + (c - avg) * contrast; c = np.clip(c * mean / (avg @ GREY), 0, None)
    out("", srgb(np.where(c > .9, .9 + .1 * np.tanh((c - .9) * 10), c))); out("_n", read("NormalGL"))
    if os.path.exists(raw + name + "Arm.raw"): r = read("Arm")
    else:
        r = np.ones((size, size, 3), np.float32); r[..., 1] = read("Roughness")[..., 0]
        if os.path.exists(raw + name + "AmbientOcclusion.raw"): r[..., 0] = read("AmbientOcclusion")[..., 0]
    if name in ROUGH: r[..., 1] += ROUGH[name] - r[..., 1].mean()
    r[..., 2] = 0; out("_r", r); return "%s roughness %.2f colour %s" % (name, r[..., 1].mean(), np.round(srgb(avg * mean / (avg @ GREY)), 2))


def plant(name, raw):
    read = lambda n: np.fromfile(raw + n + ".raw", np.uint8).reshape(1024, 1024, 4) / 255.
    sheet = lambda s: np.concatenate([linear(read(s + "Color")[..., :3]), read(s + "Opacity")[..., :1]], -1)
    if name == "leaves": im = branch(cutouts(sheet("LeafSet010"), 2, 2), [.068, .135, .024], 215, 13, 5, 190)
    elif name == "hedge": im = branch(cutouts(sheet("LeafSet009"), 3, 2), [.066, .135, .028], 190, 10, 8, 230)
    else: im = tuft(cutouts(sheet("Foliage001"), 9, 1)[:8], [.066, .104, .024], 3)
    im[..., :3] = srgb(np.clip(im[..., :3], 0, 1)); (np.clip(im, 0, 1) * 255 + .5).astype(np.uint8).tofile(raw + "out_" + name + ".raw"); return "%s covered %.2f" % (name, (im[..., 3] > .4).mean())


PLANTS = {"leaves": "LeafSet010", "hedge": "LeafSet009", "blades": "Foliage001"}


def main(root, godot, *wanted):
    raw = tempfile.mkdtemp(prefix="photos").replace("\\", "/") + "/"; wanted = wanted or list(SURFACES) + list(PLANTS)
    def run(jobs):  # in three programs at once
        def part(i):
            p = raw + "jobs%d.json" % i; open(p, "w").write(json.dumps(jobs[i::3])); subprocess.run([godot, "--headless", "--path", os.path.join(HERE, ".."), "-s", "tools/pictures.gd", "--", p], check=True, stdout=subprocess.DEVNULL)
        with ThreadPoolExecutor(3) as pool: list(pool.map(part, range(3)))
    jobs = []; made = []
    for name in wanted:
        if name in SURFACES:
            src, size = SURFACES[name][:2]; jobs += [[f.replace("\\", "/"), raw + name + k + ".raw", size] for k, f in files(root, src).items() if k != "Opacity"]; made += [(name + k, ".jpg", size) for k in ("", "_n", "_r")]
        else: jobs += [[files(root, PLANTS[name])[k].replace("\\", "/"), raw + PLANTS[name] + k + ".raw", 1024] for k in ("Color", "Opacity")]; made.append((name, ".png", 1024))
    run(jobs)
    with ProcessPoolExecutor(4) as pool:
        for f in [pool.submit(surface, n, *SURFACES[n], raw) if n in SURFACES else pool.submit(plant, n, raw) for n in sorted(wanted, key=lambda n: n in SURFACES)]: print(f.result(), flush=True)
    run([[raw + "out_" + n + ".raw", os.path.abspath(os.path.join(OUT, n + e)).replace("\\", "/"), size] for n, e, size in made])
    for n, e, _ in made:
        path = os.path.join(OUT, n + e + ".import")
        if not os.path.exists(path): open(path, "w", newline="\n").write(IMPORT.format("textures/" + n + e, int(n.endswith("_n")), "true" if e == ".png" else "false"))


if __name__ == "__main__": main(*sys.argv[1:])
