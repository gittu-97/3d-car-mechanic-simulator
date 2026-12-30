"""First half of making the people from Microsoft's Rocketbox library: their pictures.

    python tools/build_people.py <downloads> <godot console program>

Then import, and tools/build_people.gd makes the figures. The mechanic's brown work clothes become blue here.
"""
import json, os, subprocess, sys, tempfile
import numpy as np
from build_photos import IMPORT, HERE

OUT = os.path.join(HERE, "..", "assets", "characters", "people", "textures")
MECHANIC = "m106"
SIZES = {"body_color": 1024, "head_color": 1024, "opacity_color": 1024, "body_normal": 1024, "head_normal": 512}
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def green_up(a):
    """True when green means 'faces the top of the picture': the slopes of a real surface then fit together."""
    x, y = a[..., 0].astype(float), a[..., 1].astype(float)
    return float((-np.gradient(x, axis=0) * np.gradient(y, axis=1)).sum()) > 0


def dye(a):
    """Brown cloth to workshop blue, yellow boots to dark leather; gloves, shirt and trim stay."""
    c = a[..., :3].astype(float) / 255; n = len(c); high, low = c.max(-1), c.min(-1); full = (high - low) / (high + 1e-6)
    v, u = np.mgrid[0:n, 0:n] / n; gloves = (v > .885) & ((u < .2) | (u > .8))
    yellow = smooth(.45, .62, full) * smooth(.4, .55, high); warm = smooth(.02, .06, c[..., 0] - c[..., 2])
    brown = warm * (1 - yellow) * ~gloves * (1 - smooth(.3, .42, c @ [.3, .59, .11])); soles = (v > .9) * brown; brown = brown - soles; yellow = yellow + soles; light = c @ [.3, .59, .11]
    blue = light[..., None] * np.array([.68, .98, 1.5]) + np.array([.004, .008, .016]); boots = light[..., None] * np.array([.3, .24, .2])
    out = c * (1 - brown - yellow * ~gloves)[..., None] + blue * brown[..., None] + boots * (yellow * ~gloves)[..., None]
    a = a.copy(); a[..., :3] = np.clip(out, 0, 1) * 255; return a


def main(root, godot):
    os.makedirs(OUT, exist_ok=True); tmp = tempfile.mkdtemp(prefix="people").replace("\\", "/") + "/"; out = os.path.abspath(OUT).replace("\\", "/") + "/"
    def run(jobs, name):
        p = tmp + name; json.dump(jobs, open(p, "w")); subprocess.run([godot, "--headless", "--path", os.path.join(HERE, ".."), "-s", "tools/pictures.gd", "--", p], check=True, stdout=subprocess.DEVNULL)
    first, second, made = [], [], []
    for person in sorted(os.listdir(root)):
        for f in sorted(os.listdir(os.path.join(root, person))):
            name = f[:-4]; kind = name.split("_", 1)[-1]
            if not f.endswith(".tga") or kind not in SIZES: continue
            size = SIZES[kind] * (2 if name.startswith(MECHANIC) and kind != "opacity_color" else 1); src = os.path.join(root, person, f).replace("\\", "/")
            ext = ".png" if kind == "opacity_color" else ".jpg"; made.append((name + ext, kind))
            if kind.endswith("normal") or name == MECHANIC + "_body_color": first.append([src, tmp + name + ".raw", size]); second.append((name, tmp + name + ".raw", out + name + ext, size))
            else: first.append([src, out + name + ext, size])
    run(first, "a.json"); flipped = 0
    for name, raw, to, size in second:
        a = np.fromfile(raw, np.uint8).reshape(size, size, 4)
        if name.endswith("_normal"):
            if green_up(a): continue
            a = a.copy(); a[..., 1] = 255 - a[..., 1]; flipped += 1
        else: a = dye(a)
        a.tofile(raw)
    run([list(x[1:]) for x in second], "b.json")
    for name, kind in made:
        path = OUT + "/" + name + ".import"
        if not os.path.exists(path): open(path, "w", newline="\n").write(IMPORT.format("characters/people/textures/" + name, int(kind.endswith("normal")), "true" if name.endswith("png") else "false"))
    print(len(made), "pictures,", flipped, "of", sum(n.endswith("_normal") for n, *_ in second), "relief maps turned over")


if __name__ == "__main__": main(*sys.argv[1:3])
