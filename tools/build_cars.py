"""First half of making the cars from Daniel Zhabotinsky's models (CC BY 4.0, docs/CAR_CREDITS.md).

    python tools/build_cars.py <folder with the unpacked glTF models> <work folder> <godot console program>

Turns every car to the game's directions (-Z forward, metres, on the ground), fits its axles to data/vehicles,
sorts its pieces, cuts out doors and hatches along the grooves of the panels, and writes work/<car>.json + .bin.
Then import, and tools/build_cars.gd turns those into assets/cars/*.res.
"""
import json, math, os, subprocess, sys
import numpy as np
from build_photos import IMPORT, HERE

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
AMBER, RED = (.37, .94), (.12, .94)  # plain patches in the lamp picture

# Outlines in the model's own metres: doors as (forward, up), hatches as (right, up).
CARS = {
    "kiri_86": dict(axles=(-1.25, 1.15), radius=.29, scale=1.0,
        door=[(-.154, .285), (-.154, .852), (-.187, 1.28), (.097, 1.264), (.168, 1.251), (.205, 1.239), (.263, 1.207), (.56, 1.015), (.69, .934), (.77, .878), (.803, .852), (.818, .83), (.8355, .77), (.8375, .65), (.8375, .285)],
        bay=(.93, 1.87, .56), wall=.6),
    "milano_95": dict(axles=(-1.25, 1.10), radius=.27, scale=.97,
        door=[(-.553, .268), (-.567, .56), (-.571, .899), (-.523, 1.325), (-.323, 1.322), (-.197, 1.310), (-.055, 1.288), (.07, 1.257), (.16, 1.226), (.25, 1.183), (.35, 1.129), (.495, 1.043), (.645, .941), (.70, .935), (.718, .805), (.724, .65), (.724, .51), (.711, .236)],
        hatch=[(-.585, .600), (-.585, .932), (-.604, .94), (-.489, 1.284), (-.477, 1.335), (-.25, 1.349), (0, 1.354), (.25, 1.349), (.477, 1.335), (.489, 1.284), (.604, .94), (.585, .932), (.585, .600)], hatch_from=-1.38,
        bay=(.92, 1.78, .60), wall=.6),
    "bokaroo_67": dict(axles=(-1.25, 1.234), radius=.37, scale=.95,
        door=[(-.262, .588), (-.262, 1.797), (.482, 1.797), (.672, 1.315), (.694, 1.235), (.707, 1.16), (.705, .588)],
        hatch=[(-.3975, .845), (-.3975, 1.863), (.3975, 1.863), (.3975, .845)], hatch_from=-1.80,
        bay=(.86, 1.96, .60), wall=.66,
        lamps=[("left", (1.86, .78, -.90), (2.08, 1.02, -.5)), ("right", (1.86, .78, .5), (2.08, 1.02, .90)), ("left", (-2.14, .86, -.72), (-2.08, .95, -.55)), ("right", (-2.14, .86, .55), (-2.08, .95, .72))]),
    "tiara_gt_83_tuned": dict(axles=(-1.27, 1.20), radius=.30, scale=1.03,
        door=[(-.542, .251), (-.561, .345), (-.584, .475), (-.59, .61), (-.57, .71), (-.554, .765), (-.53, .815), (-.495, 1.06), (-.472, 1.232), (-.23, 1.231), (.09, 1.2195), (.155, 1.2115), (.19, 1.1975), (.415, 1.0625), (.737, .836), (.746, .765), (.755, .71), (.761, .61), (.759, .48), (.744, .345), (.723, .251)],
        bay=(.80, 1.86, .56), wall=.6, mirrors=(.69, .79)),
    "riverside_88": {}, "fairheaven_sw_84": {}, "fairheaven_lt_80": {}, "sialia_sw_68": {}, "conquer_89_pickup": {}, "sanremo_70": {}, "duke_69": {}, "ukrainer_79": {},
}

# Pictures: name in the game -> (model, file, size). Most cars share them.
PICTURES = {
    "trim": ("milano_95", "UCB_BOTTOM_baseColor.jpeg", 2048), "trim_orm": ("milano_95", "UCB_BOTTOM_metallicRoughness.png", 1024),
    "trim_gt": ("kiri_86", "UCB_BOTTOM_GT_baseColor.png", 2048), "trim_gt_orm": ("kiri_86", "UCB_BOTTOM_GT_metallicRoughness.png", 1024),
    "trim_lt": ("duke_69", "UCB_BOTTOM_LT_baseColor.jpeg", 2048), "trim_lt_orm": ("duke_69", "UCB_BOTTOM_LT_metallicRoughness.png", 1024),
    "mask": ("sanremo_70", "UCB_GenMaskTrim_baseColor.png", 1024), "mask_orm": ("sanremo_70", "UCB_GenMaskTrim_metallicRoughness.png", 1024),
    "cabin": ("milano_95", "UCB_Interiors_2_baseColor.jpeg", 2048), "cabin_orm": ("milano_95", "UCB_Interiors_2_metallicRoughness.png", 1024),
    "cabin_gt": ("kiri_86", "UCB_BOTTOM_GT_baseColor.png", 2048),
    "cabin_one": ("ukrainer_79", "UCB_Interiors_1_baseColor.jpeg", 1024), "cabin_one_orm": ("ukrainer_79", "UCB_Interiors_1_metallicRoughness.png", 512),
    "lens": ("bokaroo_67", "UCB_Lights_and_Glass_baseColor.jpeg", 2048),
    "tire": ("milano_95", "RB1c_Tire_1k_baseColor.jpeg", 1024), "tire_orm": ("milano_95", "RB1c_Tire_1k_metallicRoughness.png", 1024),
    "tire_kiri": ("kiri_86", "RB1c_Tire_1k_baseColor.jpeg", 1024), "tire_kiri_orm": ("kiri_86", "RB1c_Tire_1k_metallicRoughness.png", 1024),
    "tire_lt": ("fairheaven_lt_80", "RB1c_Tire_1k_baseColor.jpeg", 1024), "tire_lt_orm": ("fairheaven_lt_80", "RB1c_Tire_1k_metallicRoughness.png", 1024),
    "tire_sw": ("fairheaven_sw_84", "RB1c_Tire_1k_baseColor.jpeg", 1024), "tire_sw_orm": ("fairheaven_sw_84", "RB1c_Tire_1k_metallicRoughness.png", 1024),
    "tire_mud": ("bokaroo_67", "RO1a_Tire_baseColor.jpeg", 1024), "tire_mud_orm": ("bokaroo_67", "RO1a_Tire_metallicRoughness.png", 1024), "tire_mud_n": ("bokaroo_67", "RO1a_Tire_normal.png", 1024),
    "badges": ("kiri_86", "Carbadges_misc_U_baseColor.png", 1024), "badges_two": ("riverside_88", "Carbadges_misc_U_baseColor.png", 1024),
    "plates": ("kiri_86", "Numberplates_Misk_U_baseColor.png", 512),
}
TIRES = {"kiri_86": "tire_kiri", "fairheaven_lt_80": "tire_lt", "fairheaven_sw_84": "tire_sw", "bokaroo_67": "tire_mud"}
DARK_TRIM = {"UCB_BOTTOM": "trim", "UCB_BOTTOM_GT": "trim_gt", "UCB_BOTTOM_LT": "trim_lt", "UCB_GenMaskTrim": "mask", "UCB_Interiors_2": "cabin", "UCB_Interiors_1": "cabin_one", "UCB_Interior_Trim": "cabin_gt"}


# --- Reading ----------------------------------------------------------------

def read(folder):
    """All pieces of a model as [name, material, points, normals, uv, triangles] in the model's own metres."""
    g = json.load(open(os.path.join(folder, "scene.gltf"), encoding="utf8")); blob = open(os.path.join(folder, "scene.bin"), "rb").read()

    def accessor(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; t = np.dtype(TYPES[a["componentType"]]); n = WIDTH[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0); step = v.get("byteStride", 0) or t.itemsize * n
        rows = np.frombuffer(blob, np.uint8, step * (a["count"] - 1) + t.itemsize * n, start)
        return np.lib.stride_tricks.as_strided(rows, (a["count"], t.itemsize * n), (step, 1)).copy().view(t).reshape(a["count"], n)

    def local(n):
        if "matrix" in n: return np.array(n["matrix"], float).reshape(4, 4).T
        m = np.eye(4); x, y, z, w = n.get("rotation", (0, 0, 0, 1))
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(n.get("scale", (1, 1, 1)))
        m[:3, 3] = n.get("translation", (0, 0, 0)); return m
    out = []

    def walk(i, above):
        n = g["nodes"][i]; m = above @ local(n)
        if "mesh" in n:
            mesh = g["meshes"][n["mesh"]]
            for p in mesh["primitives"]:
                a = p["attributes"]; points = accessor(a["POSITION"]) @ m[:3, :3].T + m[:3, 3]; normals = unit(accessor(a["NORMAL"]) @ np.linalg.inv(m[:3, :3]))
                faces = accessor(p["indices"]).reshape(-1, 3).astype(np.int64)
                if np.linalg.det(m[:3, :3]) < 0: faces = faces[:, ::-1]
                uv = accessor(a["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in a else np.zeros((len(points), 2))
                name = mesh["name"].replace(g["materials"][p["material"]]["name"], ""); out.append([name.lower(), g["materials"][p["material"]]["name"], points, normals, uv, faces])
        for c in n.get("children", []): walk(c, m)
    for root in g["scenes"][g.get("scene", 0)]["nodes"]: walk(root, np.eye(4))
    return out


unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def islands(points, faces):
    """Number of the connected island each triangle belongs to."""
    _, same = np.unique(np.round(points, 4), axis=0, return_inverse=True); f = same.ravel()[faces]; up = np.arange(f.max() + 1)
    def top(i):
        while up[i] != i: up[i] = up[up[i]]; i = up[i]
        return i
    for a, b, c in f: a = top(a); up[top(b)] = a; up[top(c)] = a
    return np.array([top(i) for i in f[:, 0]])


# --- Triangle soups: arrays of shape (n, 3, 8) = position, normal, uv ---------

soup = lambda points, normals, uv, faces: np.concatenate([points, normals, uv], 1)[faces]


def split(tris, axes, outline, keep):
    """Cuts triangles along an outline seen along one axis. Returns inside, outside and the cut edges of both.
    `keep(centres)` tells which triangles take part; the others count as outside."""
    line = np.array(outline, float); n = len(line); a, b = axes
    taking = keep(tris[:, :, :3].mean(1)); low, high = line.min(0), line.max(0)
    box0, box1 = tris[:, :, [a, b]].min(1), tris[:, :, [a, b]].max(1); taking &= ((box1 > low) & (box0 < high)).all(1)
    inside, outside = [], list(tris[~taking])
    for t in tris[taking]:
        parts = [t]
        for i in range(n):
            p, q = line[i], line[(i + 1) % n]; d = q - p; length = math.hypot(*d); d = d / length; across = np.array([-d[1], d[0]]); new = []
            for s in parts:
                at = s[:, [a, b]]; side = (at - p) @ across; side[abs(side) < 1e-6] = 0
                if side.min() >= 0 or side.max() <= 0: new.append(s); continue
                # Only where the piece of the outline itself passes through the triangle
                cross = []
                for k in range(3):
                    m = (k + 1) % 3
                    if side[k] * side[m] < 0: cross.append(at[k] + (at[m] - at[k]) * side[k] / (side[k] - side[m]))
                    if side[k] == 0: cross.append(at[k])
                along = [(c - p) @ d for c in cross]
                if max(along) < -1e-6 or min(along) > length + 1e-6: new.append(s); continue
                for sign in (1, -1):
                    ring = []
                    for k in range(3):
                        m = (k + 1) % 3
                        if side[k] * sign >= 0: ring.append(s[k])
                        if side[k] * side[m] < 0: ring.append(s[k] + (s[m] - s[k]) * side[k] / (side[k] - side[m]))
                    for k in range(1, len(ring) - 1): new.append(np.array([ring[0], ring[k], ring[k + 1]]))
            parts = new
        for s in parts:
            (inside if within(s[:, [a, b]].mean(0), line) else outside).append(s)
    pack = lambda x: np.array(x) if len(x) else np.zeros((0, 3, 8))
    return pack(inside), pack(outside)


def within(p, line):
    x, y = p; q = np.roll(line, -1, 0); hit = (line[:, 1] > y) != (q[:, 1] > y)
    with np.errstate(divide="ignore", invalid="ignore"): at = (q[:, 0] - line[:, 0]) * (y - line[:, 1]) / (q[:, 1] - line[:, 1]) + line[:, 0]
    return bool((hit & (x < at)).sum() % 2)


def jamb(tris, axes, outline, depth, facing):
    """Walls going into the car from the cut edges, so panels look thick. `facing` = +1 looks out of the outline."""
    line = np.array(outline, float); a, b = axes; middle = line.mean(0); out = []
    for t in tris:
        for k in range(3):
            p, q = t[k], t[(k + 1) % 3]; e, f = p[[a, b]], q[[a, b]]
            for i in range(len(line)):
                u, v = line[i], line[(i + 1) % len(line)]; d = (v - u) / np.linalg.norm(v - u); n = np.array([-d[1], d[0]])
                if abs((e - u) @ n) < 2e-5 and abs((f - u) @ n) < 2e-5 and np.linalg.norm(e - f) > 1e-4 and -1e-4 < ((e + f) / 2 - u) @ d < np.linalg.norm(v - u) + 1e-4:
                    if (n @ ((u + v) / 2 - middle)) * facing < 0: n = -n
                    normal = np.zeros(3); normal[a], normal[b] = n; deep = np.asarray(depth(p[:3]), float)
                    c = [np.concatenate([x, normal, [0, 0]]) for x in (p[:3], q[:3], q[:3] + deep, p[:3] + deep)]
                    turn = np.cross(c[1][:3] - c[0][:3], c[2][:3] - c[0][:3]) @ normal
                    out += [[c[0], c[1], c[2]], [c[0], c[2], c[3]]] if turn > 0 else [[c[0], c[2], c[1]], [c[0], c[3], c[2]]]
                    break
    return np.array(out) if out else np.zeros((0, 3, 8))


def finer(tris, longest):
    """Halves long edges, the same way on both sides of an edge, so that panels can be dented."""
    for _ in range(4):
        edge = np.linalg.norm(tris[:, [1, 2, 0], :3] - tris[:, :, :3], axis=2); cut = edge > longest
        if not cut.any(): break
        out = list(tris[~cut.any(1)])
        for t, c in zip(tris[cut.any(1)], cut[cut.any(1)]):
            m = (t + t[[1, 2, 0]]) / 2
            if c.sum() == 3: out += [[t[0], m[0], m[2]], [m[0], t[1], m[1]], [m[2], m[1], t[2]], [m[0], m[1], m[2]]]
            elif c.sum() == 1:
                k = int(np.argmax(c)); out += [[t[k], m[k], t[k - 1]], [m[k], t[(k + 1) % 3], t[k - 1]]]
            else:
                k = int(np.argmin(c)); p, q, r = t[k], t[(k + 1) % 3], t[(k + 2) % 3]; mq, mr = m[(k + 1) % 3], m[(k + 2) % 3]; out += [[p, q, mq], [p, mq, mr], [mr, mq, r]]
        tris = np.array(out)
    return tris


# --- Sorting ------------------------------------------------------------------

def sort_piece(name, material):
    """Which piece of the car a mesh belongs to, and what it is made of."""
    glassy = "Transperent" in material; m = material.lower()
    kind = "paint" if "body" in m else DARK_TRIM.get(material, "")
    if "Lights_and_Glass" in material: kind = "lens"
    if "badges" in m: return "badges", "badges"
    if "numberplates" in m: return "plate", "plates"
    if "tire" in m: return ("caliper" if "caliper" in name else "wheel"), "tire"
    if "steer" in name: return "steering", kind
    if "suspension" in name: return "suspension", kind
    if "headlight" in name or "foglight" in name: return ("head_lens" if glassy else "head"), "lens"
    if "taillight" in name: return "tail", "lens"
    if "brakelight" in name or "backlight" in name: return "brake", "lens"
    if "reverse" in name: return "reverse", "lens"
    if "blinker" in name: return "blinker", "lens"
    if "windshield" in name: return "windshield", "glass"
    if "glass_driver" in name: return "window_left", "glass"
    if "glass_pass" in name: return "window_right", "glass"
    if "rear_window" in name or "rear_glass" in name or "glass_rear" in name or "door_glass" in name.replace("trunkdoor", "door"): return "rear_window", "glass"
    if "glass" in name: return "quarter", "glass"
    if "hood" in name: return "hood", kind
    if "trunk" in name and "cover" not in name or "rear_door" in name: return "trunk", kind
    if "bumper" in name: return ("rear_bumper" if "rear" in name else "front_bumper"), kind
    if "interior" in name or material.startswith("UCB_Interior"): return "cabin", kind
    return "body", kind


def build(name, folder, work):
    spec = CARS[name]; player = "door" in spec; raw = read(folder)
    # Straighten: the wheels tell where the car's middle, its axles and its level are
    wheel = [r for r in raw if "wh" in r[0] and "l" in r[0] and "tire" in r[1].lower() and "caliper" not in r[0]]
    hubs = np.array([(r[2].min(0) + r[2].max(0)) / 2 for r in wheel]); size = np.mean([np.ptp(r[2][:, 1]) for r in wheel]) / 2; middle = hubs[:, 2].mean()
    left, right = hubs[hubs[:, 2] < middle], hubs[hubs[:, 2] > middle]; roll = math.atan2(right[:, 1].mean() - left[:, 1].mean(), right[:, 2].mean() - left[:, 2].mean())
    c, s = math.cos(-roll), math.sin(-roll); level = np.array([[1, 0, 0], [0, c, s], [0, -s, c]]); pivot = np.array([0, hubs[:, 1].mean(), middle]); shift = np.array([0, hubs[:, 1].mean(), 0])
    for r in raw: r[2] = (r[2] - pivot) @ level.T + shift; r[3] = r[3] @ level.T
    front, rear = hubs[hubs[:, 0] > hubs[:, 0].mean(), 0].mean(), hubs[hubs[:, 0] < hubs[:, 0].mean(), 0].mean(); axle_y = hubs[:, 1].mean(); half_track = abs(hubs[:, 2] - middle).mean()

    pieces = {}  # piece -> kind -> triangles, in the model's metres
    def put(piece, kind, tris):
        if len(tris): pieces.setdefault(piece, {}).setdefault(kind, []).append(tris)
    small = []; marks = {}
    for title, material, points, normals, uv, faces in raw:
        piece, kind = sort_piece(title, material); tris = soup(points, normals, uv, faces)
        if piece == "wheel":
            if "tire" in kind: kind = TIRES.get(name, "tire")
            hub = (points.min(0) + points.max(0)) / 2
            if hub[0] > (front + rear) / 2 and hub[2] > 0: tris[:, :, :3] -= hub; put("wheel", kind, tris)
            continue
        if piece in ("suspension", "caliper"): continue
        if piece == "badges" and name == "riverside_88": kind = "badges_two"
        if piece in ("badges", "plate"):
            if piece == "plate":
                at = tris[:, :, :3].reshape(-1, 3); marks["plate_front" if at[:, 0].mean() > 0 else "plate_rear"] = [at.min(0), at.max(0)]
                if player: continue  # the game writes its own
            for i in np.unique(islands(points, faces)): small.append((kind, tris[islands(points, faces) == i]))
            continue
        isle = islands(points, faces); centre = tris[:, :, :3].mean(1); alive = np.ones(len(tris), bool)
        for i in np.unique(isle):
            mine = isle == i; at = tris[mine][:, :, :3].reshape(-1, 3); low, high = at.min(0), at.max(0); mid = (low + high) / 2; wide = high - low
            if player and piece == "body" and kind.startswith("trim"):
                for lamp, l, h in spec.get("lamps", []):
                    if (low >= l).all() and (high <= h).all():
                        flat = tris[mine].copy(); flat[:, :, 6:] = AMBER; put("blinker_" + lamp, "lens", flat); alive[mine] = False
                x0, x1, half = spec["bay"]
                engine = low[0] > x0 - .1 and high[0] < x1 + .12 and abs(low[2]) < half + .12 and abs(high[2]) < half + .12 and high[1] > .45 and low[1] > axle_y - .15 and wide[0] < 1.2
                pipes = high[1] < axle_y + .12 and wide[2] < .55 and low[2] > -.6 and high[2] < .6 and wide[1] < .3 and name != "bokaroo_67"
                if (engine or pipes) and alive[mine].all(): alive[mine] = False
            if player and piece == "body" and max(abs(low[2]), abs(high[2])) > spec_width(raw) + .025 and wide[0] < .4 and .05 < wide[1] < .5 and mid[0] > .3 and mid[1] > .7:
                put("mirror_left" if mid[2] < 0 else "mirror_right", kind, tris[mine]); alive[mine] = False
            if piece == "cabin" and wide[0] < .06 and .14 < wide[2] < .36 and abs(mid[2]) < .05 and mid[1] > 1.0 and mid[0] > 0:
                marks["mirror"] = [low, high]
                if player: put("inner_mirror", kind, tris[mine]); alive[mine] = False
            if player and name == "milano_95" and mid[0] < -1.4 and abs(mid[2]) < .1 and mid[1] > .62 and wide[2] < 1.3 and wide[0] < .5 and piece == "body": put("trunk", kind, tris[mine]); alive[mine] = False
        if player and piece == "body" and kind.startswith("trim"):  # what is left of the painted engine and the tray below it
            x0, x1, half = spec["bay"]; alive &= ~((centre[:, 0] > x0) & (centre[:, 0] < x1) & (abs(centre[:, 2]) < half))
        put(piece, kind, tris[alive])
    joined = lambda p: {k: np.concatenate(v) for k, v in pieces.get(p, {}).items()}

    if player:
        doors = {-1: {}, 1: {}}; line = spec["door"]
        for source in ("body", "cabin"):
            for kind, tris in joined(source).items():
                for side in (-1, 1):
                    edge = spec["wall"] if source == "cabin" else .40; belt = max(y for _, y in line) - .42
                    if source == "cabin": tris = np.concatenate(split(tris, (2, 1), [(side * edge, -9), (side * edge, 9), (side * 9, 9), (side * 9, -9)], lambda c: c[:, 0] < 9))  # a straight edge where the door's inside ends
                    cut, tris = split(tris, (0, 1), line, lambda c: c[:, 2] * side > np.where((c[:, 1] < belt) & (source == "body"), .6, edge))
                    if not len(cut): continue
                    doors[side].setdefault(kind, []).append(cut)
                    if source == "body" and kind == "paint":
                        doors[side].setdefault("jamb", []).append(jamb(cut, (0, 1), line, lambda p: (0, 0, -side * .035), 1))
                        put("body", "jamb", jamb(tris[(tris[:, :, 2].mean(1) * side > .4)], (0, 1), line, lambda p: (0, 0, -side * .03), -1))
                pieces[source][kind] = [tris]
        for side, word in ((-1, "door_left"), (1, "door_right")):
            for kind, parts in doors[side].items():
                t = np.concatenate(parts)
                if "mirrors" in spec and kind.startswith("trim"):  # they are one piece with the window frame
                    far = (abs(t[:, :, 2]).min(1) > spec["mirrors"][0]) & (t[:, :, 1].min(1) > spec["mirrors"][1]); put("mirror" + word[4:], kind, t[far]); t = t[~far]
                put(word, kind, t)
        if "hatch" in spec:
            for source in ("body", "cabin"):
                for kind, tris in joined(source).items():
                    if kind == "jamb": continue
                    cut, tris = split(tris, (2, 1), spec["hatch"], lambda c, t=tris: (c[:, 0] < spec["hatch_from"] + (.06 if source == "cabin" else 0)) & ((source == "body") | (abs(unit(np.cross(t[:, 1, :3] - t[:, 0, :3], t[:, 2, :3] - t[:, 0, :3]))[:, 0]) > .55)))
                    if source == "body" or name != "milano_95": put("trunk", kind, cut)  # there the parcel shelf hangs on it
                    pieces[source][kind] = [tris]
                    if source == "body" and kind == "paint":
                        put("trunk", "jamb", jamb(cut, (2, 1), spec["hatch"], lambda p: (.04, 0, 0), 1)); put("body", "jamb", jamb(tris[tris[:, :, 0].mean(1) < spec["hatch_from"]], (2, 1), spec["hatch"], lambda p: (.07, 0, 0), -1))
        # The inside of a lid that has none
        for lid in ("hood", "trunk"):
            if all(k == "paint" for k in pieces.get(lid, {})):
                inner = joined(lid)["paint"][:, ::-1].copy(); inner[:, :, 3:6] *= -1; inner[:, :, 1] -= .012; put(lid, "liner", inner)
        if name == "milano_95": inner = joined("trunk")["paint"][:, ::-1].copy(); inner[:, :, 3:6] *= -1; inner[:, :, 0] += .014; put("trunk", "liner", inner)
    # Old lamps do several jobs at once: share them out
    rear_lamps = joined("brake").get("lens"); amber = "blinker" in pieces or "blinker_left" in pieces
    if rear_lamps is not None and ("tail" not in pieces or not amber):
        shares = [("blinker", .3)] * (not amber) + ([("tail", .4), ("brake", .3)] if "tail" not in pieces else [("brake", 1.)]); total = sum(s for _, s in shares); pieces.pop("brake")
        for side in (-1, 1):
            rest = rear_lamps[rear_lamps[:, :, 2].mean(1) * side > 0]; at = rest[:, :, :3].reshape(-1, 3); wide = np.ptp(at, 0); axis = 2 if wide[2] >= wide[1] else 1; ends = (abs(at[:, 2]).max() * side, abs(at[:, 2]).min() * side) if axis == 2 else (at[:, 1].max(), at[:, 1].min()); done = 0
            for job, share in shares:
                a, b = (ends[0] + (ends[1] - ends[0]) * x / total for x in (done - (.1 if done == 0 else 0), done + share)); done += share
                box = [(a, -9), (a, 9), (b, 9), (b, -9)] if axis == 2 else [(-9, a), (9, a), (9, b), (-9, b)]
                mine, rest = split(rest, (2, 1), box, lambda c: c[:, 0] < 9)
                if job == "blinker": mine[:, :, 6:] = AMBER
                put(job, "lens", mine)
            put("tail" if "tail" in pieces else "brake", "lens", rest)
    # Left and right lamps apart
    for whole in ("head", "head_lens", "blinker"):
        for kind, tris in joined(whole).items():
            side = tris[:, :, 2].mean(1) < 0; put(whole + "_left", kind, tris[side]); put(whole + "_right", kind, tris[~side])
        pieces.pop(whole, None)
    # Badges and plates go with the panel they sit on
    panels = {p: np.concatenate([t[:, :, :3].reshape(-1, 3) for t in joined(p).values()]) for p in ("body", "hood", "trunk", "door_left", "door_right", "front_bumper", "rear_bumper") if p in pieces}
    for kind, tris in small:
        at = tris[:, :, :3].mean((0, 1)); near = lambda p: np.linalg.norm(p - at, axis=1).min()
        put(min(panels, key=lambda p: near(finer_points(joined(p)))), kind, tris)

    # Into the game's directions
    f, r = spec["axles"] if player else (front * -1 + (front + rear) / 2, rear * -1 + (front + rear) / 2); scale = spec.get("scale", 1.0); radius = spec.get("radius", size)
    stretch = (r - f) / (front - rear)
    if not player: stretch = scale
    def place(p): return np.stack([p[..., 2] * scale, (p[..., 1] - axle_y) * scale + radius, f - (p[..., 0] - front) * stretch], -1)
    def turn(n): return unit(np.stack([n[..., 2] / scale, n[..., 1] / scale, -n[..., 0] / stretch], -1))
    if player:  # the wheel turns, the levers behind it do not
        t = np.concatenate([k for k in joined("steering").values()]); kind = next(iter(pieces.pop("steering"))); isle = islands(t[:, :, :3].reshape(-1, 3), np.arange(len(t) * 3).reshape(-1, 3))
        big = max(np.unique(isle), key=lambda i: np.ptp(t[isle == i][:, :, 1])); put("steering", kind, t[isle == big]); put("column", kind, t[isle != big])
    result = {}
    for piece, kinds in pieces.items():
        for kind, parts in kinds.items():
            t = np.concatenate(parts)
            if piece == "wheel": p = np.stack([t[..., 2], t[..., 1], -t[..., 0]], -1) * radius / size; n = np.stack([t[..., 5], t[..., 4], -t[..., 3]], -1)
            else: p, n = place(t[..., :3]), turn(t[..., 3:6])
            t = np.concatenate([p, n, t[..., 6:]], -1)
            if player and piece in ("hood", "trunk", "door_left", "door_right", "front_bumper", "rear_bumper") and kind not in ("badges",): t = finer(t, .11)
            if piece == "windshield": low, high = t[..., :3].min((0, 1)), t[..., :3].max((0, 1)); t[..., 6] = (t[..., 0] - low[0]) / (high[0] - low[0]); t[..., 7] = (high[1] - t[..., 1]) / (high[1] - low[1])
            result.setdefault(piece, {})[kind] = t
    extra = {}
    if player:
        rim = np.concatenate(list(result["steering"].values())); p = rim[..., :3].reshape(-1, 3); centre = (p.min(0) + p.max(0)) / 2; _, _, axes = np.linalg.svd(p[np.linalg.norm(p - centre, axis=1) > .75 * np.linalg.norm(p - centre, axis=1).max()] - centre, full_matrices=False)
        axis = axes[2] * np.sign(axes[2][2]); away = p - centre; along = away @ axis; far = np.linalg.norm(away - along[:, None] * axis, axis=1); outer = far > .9 * far.max(); extra["steering"] = dict(at=(centre + axis * along[outer].mean()).tolist(), axis=axis.tolist(), radius=float(far.max()))
        for side in ("left", "right", "inner"):  # the panes of the mirrors: what looks back
            t = np.concatenate(list(result["inner_mirror" if side == "inner" else "mirror_" + side].values())); n = np.cross(t[:, 1, :3] - t[:, 0, :3], t[:, 2, :3] - t[:, 0, :3]); area = np.linalg.norm(n, axis=1) / 2; n = unit(n); n *= np.where(n[:, 2:] < 0, -1, 1)
            flat = lambda i: (n @ n[i] > .998) & (abs((t[:, :, :3].mean(1) - t[i, 0, :3]) @ n[i]) < .004); best = max(np.nonzero(n[:, 2] > .75)[0], key=lambda i: area[flat(i)].sum()); q = t[flat(best)][:, :, :3].reshape(-1, 3)
            extra["mirror_" + side] = dict(at=((q.min(0) + q.max(0)) / 2).tolist(), normal=n[best].tolist(), size=np.ptp(q, 0).tolist())
        best = max(("left", "right"), key=lambda s: extra["mirror_" + s]["size"][0] * extra["mirror_" + s]["size"][1]); m = extra["mirror_" + best]
        extra["mirror_" + ("right" if best == "left" else "left")] = dict(at=[-m["at"][0]] + m["at"][1:], normal=[-m["normal"][0]] + m["normal"][1:], size=m["size"])
    for word in ("front", "rear"):
        if "plate_" + word in marks: low, high = (place(p) for p in marks["plate_" + word]); extra["plate_" + word] = dict(at=((low + high) / 2).tolist(), size=abs(high - low).tolist())
    if not player:
        rim = np.concatenate(list(result["steering"].values()))[..., :3].reshape(-1, 3); extra["steering"] = dict(at=((rim.min(0) + rim.max(0)) / 2).tolist())
    info = dict(front=f, rear=r, radius=radius, track=2 * half_track * scale, marks={k: [place(a).tolist(), place(b).tolist()] for k, (a, b) in marks.items()}, pieces={}, **extra)
    blob = bytearray()
    def store(tris):
        flat = tris.reshape(-1, 8).astype(np.float32); keys, back = np.unique(np.round(flat, 5), axis=0, return_inverse=True); back = back.ravel(); first = np.zeros(len(keys), int); first[back[::-1]] = np.arange(len(flat))[::-1]
        index = back.reshape(-1, 3)[:, ::-1]; index = index[(index[:, 0] != index[:, 1]) & (index[:, 1] != index[:, 2]) & (index[:, 0] != index[:, 2])]
        v = flat[first]; start = len(blob); blob.extend(v[:, :3].tobytes()); blob.extend(v[:, 3:6].tobytes()); blob.extend(v[:, 6:].tobytes()); blob.extend(index.astype(np.int32).tobytes()); return [start, len(v), index.size]
    for piece, kinds in result.items(): info["pieces"][piece] = {kind: store(t) for kind, t in kinds.items()}
    # Everything in one, for traffic and the showroom
    shell = {}
    lamp = {"head_left": "HEAD", "head_right": "HEAD", "tail": "TAIL", "brake": "BRAKE", "blinker_left": "LEFT", "blinker_right": "RIGHT"}
    for piece, kinds in result.items():
        if piece in ("wheel",): continue
        for kind, t in kinds.items():
            if kind == "liner": continue
            word = lamp.get(piece, {"jamb": "paint", "trim": "trim", "glass": "glass"}.get(kind, kind)); shell.setdefault(word, []).append(t)
    info["shell"] = {k: store(np.concatenate(v)) for k, v in shell.items()}
    json.dump(info, open(os.path.join(work, name + ".json"), "w")); open(os.path.join(work, name + ".bin"), "wb").write(blob)
    everything = np.concatenate([t[..., :3].reshape(-1, 3) for p, k in result.items() if p != "wheel" for t in k.values()]); low, high = everything.min(0), everything.max(0)
    print("%-18s stretch %.3f roll %.2f track %.2f size %s  %d triangles" % (name, stretch / scale, math.degrees(roll), info["track"], (high - low).round(2), sum(len(t) for k in result.values() for t in k.values())), flush=True)
    for p, k in sorted(result.items()):
        if player: a = np.concatenate([t[..., :3].reshape(-1, 3) for t in k.values()]); print("   %-15s %s" % (p, " ".join("%s:%d" % (x, len(t)) for x, t in k.items())), a.min(0).round(2), a.max(0).round(2))


def spec_width(raw):
    """Half the width of the painted body."""
    return max(abs(r[2][:, 2]).max() for r in raw if "body" in r[1].lower())


def finer_points(kinds):
    """Points spread over a panel, for finding the nearest one."""
    t = np.concatenate(list(kinds.values()))[:, :, :3]; return np.concatenate([t.reshape(-1, 3), t.mean(1), (t[:, 0] + t[:, 1]) / 2, (t[:, 1] + t[:, 2]) / 2, (t[:, 2] + t[:, 0]) / 2])


def pictures(root, work, godot):
    out = os.path.abspath(os.path.join(HERE, "..", "assets", "cars", "textures")).replace("\\", "/"); os.makedirs(out, exist_ok=True); jobs = []
    better = IMPORT.replace("compress/mode=2", "compress/mode=2\ncompress/high_quality=true"); cabins = []
    def run(what): p = os.path.join(work, "pictures.json"); json.dump(what, open(p, "w")); subprocess.run([godot, "--headless", "--path", os.path.join(HERE, ".."), "-s", "tools/pictures.gd", "--", os.path.abspath(p)], check=True, stdout=subprocess.DEVNULL)
    for name, (car, file, size) in PICTURES.items():
        ext = ".png" if name in ("badges", "badges_two", "plates") else ".jpg"; jobs.append([os.path.abspath(os.path.join(root, car, "textures", file)).replace("\\", "/"), "%s/%s%s" % (out, name, ext), size])
        path = out + "/" + name + ext + ".import"; cabin = name in ("cabin", "cabin_one", "cabin_gt")
        if cabin: raw = os.path.abspath(os.path.join(work, name + ".raw")).replace("\\", "/"); cabins.append([raw, jobs[-1][1], size]); jobs[-1][1] = raw
        if not os.path.exists(path): open(path, "w", newline="\n").write((better if cabin else IMPORT).format("cars/textures/" + name + ext, int(name.endswith("_n")), "false"))
    run(jobs)
    for raw, _, size in cabins:  # almost black, which hides seats and dashboard: lighter, and without the coloured blotches
        im = np.fromfile(raw, np.uint8).reshape(size, size, 4).astype(np.float32) / 255; c = im[..., :3]; grey = c.mean(2, keepdims=True); strong = np.clip((c.max(2, keepdims=True) - c.min(2, keepdims=True)) * 10 - .4, 0, 1)
        c = grey + (c - grey) * strong; im[..., :3] = (1 - (1 - c) ** 2.1) * (1 - (1 - strong) * np.array([0, .03, .08])); (np.clip(im, 0, 1) * 255 + .5).astype(np.uint8).tofile(raw)
    run(cabins); print(len(jobs), "pictures")


if __name__ == "__main__":
    root, work, godot = sys.argv[1:4]; os.makedirs(work, exist_ok=True); only = sys.argv[4:]
    if not only or "pictures" in only: pictures(root, work, godot)
    for car in CARS:
        if not only or car in only: build(car, os.path.join(root, car), work)
