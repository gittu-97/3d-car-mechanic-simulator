"""First half of making the props from the downloaded CC0 models: copies their pictures into the project.

    python tools/build_models.py <downloads> <godot console program>

Then the program imports the pictures and tools/build_models.gd makes the meshes. JPG files have no
transparency; where a model needs it (wire mesh, bristles, holes in a crate) black becomes clear.
"""
import json, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from build_photos import IMPORT, HERE
OUT = os.path.join(HERE, "..", "assets", "models", "textures")
CLEAR = {"modular_chainlink_fence_wire": 26, "plastic_broom": 0, "plastic_crate_02": 14}  # brightness below which it is clear
RED = "metal_jerrycan_green"  # fuel canisters are red here
LARGE = ("tool_chest", "tool_cart", "compressor", "Barrel", "barrel", "cardboard", "tyre", "rack", "hydrant", "trash", "seating", "fence", "barrier", "drill_press", "extinguisher_01_body", "vice", "crate", "ladder", "truck")
SKIP = ("glass", "paper", "connectors")


def main(root, godot):
    os.makedirs(OUT, exist_ok=True); tmp = tempfile.mkdtemp(prefix="models").replace("\\", "/") + "/"; godot_run = lambda *a: subprocess.run([godot, "--headless", "--path", os.path.join(HERE, "..")] + list(a), check=True, stdout=subprocess.DEVNULL)
    first, second, made = [], [], []
    for asset in sorted(os.listdir(root)):
        d = os.path.join(root, asset, "textures")
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            name = f.replace("_1k.jpg", ""); size = 1024 if any(k in name for k in LARGE) else 512
            if any(k in name for k in SKIP): continue
            src = os.path.join(d, f).replace("\\", "/"); key = next((k for k in CLEAR if name == k + "_diff"), None) or (RED if name == RED + "_diff" else None); ext = ".png" if key in CLEAR else ".jpg"
            to = os.path.abspath(os.path.join(OUT, name + ext)).replace("\\", "/"); made.append((name, ext))
            if key: first.append([src, tmp + name + ".raw", size]); second.append((key, tmp + name + ".raw", to, size))
            else: first.append([src, to, size])
    def run(jobs, i): p = tmp + "jobs%d.json" % i; open(p, "w").write(json.dumps(jobs)); godot_run("-s", "tools/pictures.gd", "--", p)
    with ThreadPoolExecutor(3) as pool: list(pool.map(lambda i: run(first[i::3], i), range(3)))
    for key, raw, to, size in second:
        a = np.fromfile(raw, np.uint8).reshape(size, size, 4)
        if key == RED: v = a[..., :3].astype(float) @ [.3, .6, .1]; a = a.copy(); a[..., :3] = np.clip(v[..., None] * np.array([3.0, .5, .4]) + 6, 0, 255); a.tofile(raw); continue
        light = a[..., :3].max(-1).astype(float); m = np.clip((light - CLEAR[key] * .6) / (CLEAR[key] * .8 + 1e-6), 0, 1)
        if key == "plastic_broom": m[:] = 1; m[int(.685 * size):, :int(.16 * size)] = np.clip((light[int(.685 * size):, :int(.16 * size)] - 18) / 25, 0, 1)
        a = a.copy(); a[..., 3] = m * 255; a[m < .5, :3] = a[m >= .5, :3].mean(0); a.tofile(raw)
    run([[raw, to, size] for _, raw, to, size in second], 9)
    for name, ext in made:
        path = os.path.join(OUT, name + ext + ".import")
        if not os.path.exists(path): open(path, "w", newline="\n").write(IMPORT.format("models/textures/" + name + ext, int(name.endswith("_nor_gl")), "true" if ext == ".png" and "fence" not in name else "false"))
    print(len(made), "pictures")


if __name__ == "__main__": main(*sys.argv[1:3])
