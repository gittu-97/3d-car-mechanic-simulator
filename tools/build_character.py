"""Builds the character tests/assets/plain.glb (test material since the people come from tools/build_people.gd).

Only needed to change the stand-in; the game just loads the GLB. Needs Python with numpy.
The body is modelled with distance functions, meshed with surface nets, skinned to a
52-bone humanoid skeleton and exported in T-pose, facing +Z as glTF demands.

    python tools/build_character.py [--variant] [output.glb]
    python tools/build_character.py --people     (assets/characters/people/man.glb and woman.glb)

--variant writes the same person the way other tools export people: Mixamo bone names,
centimetres, rolled bones and lowered arms. The tests use it to check the character loader.
"""
import json, struct, sys, zlib
import numpy as np

rng = np.random.default_rng(4)

# --- Skeleton (metres, person's left is +X) ---------------------------------
J = {"Hips": (None, (0, .97, 0)), "Spine": ("Hips", (0, 1.07, -.005)), "Chest": ("Spine", (0, 1.19, -.01)),
     "UpperChest": ("Chest", (0, 1.31, -.015)), "Neck": ("UpperChest", (0, 1.49, -.02)), "Head": ("Neck", (0, 1.585, -.002))}
END = {"Head": (0, 1.80, 0)}
FINGERS = {"Index": (.028, (.046, .027, .023)), "Middle": (.007, (.05, .031, .024)), "Ring": (-.014, (.046, .029, .023)), "Little": (-.034, (.036, .021, .02))}
for side, s in (("Left", 1), ("Right", -1)):
    def add(name, parent, p):
        J[side + name] = (parent if parent == "UpperChest" or parent == "Hips" else side + parent, (s * p[0], p[1], p[2]))
    add("Shoulder", "UpperChest", (.03, 1.44, -.01)); add("UpperArm", "Shoulder", (.182, 1.44, -.02))
    add("LowerArm", "UpperArm", (.465, 1.44, -.02)); add("Hand", "LowerArm", (.725, 1.44, -.02))
    for f, (z, lens) in FINGERS.items():
        x, last = .725 + .092 - abs(z) * .25, "Hand"
        for part, l in zip(("Proximal", "Intermediate", "Distal"), lens):
            add(f + part, last, (x, 1.438, z - .02)); last = f + part; x += l
        END[side + last] = (s * x, 1.436, z - .02)
    add("ThumbMetacarpal", "Hand", (.748, 1.43, .002)); add("ThumbProximal", "ThumbMetacarpal", (.785, 1.42, .03)); add("ThumbDistal", "ThumbProximal", (.815, 1.414, .048))
    END[side + "ThumbDistal"] = (s * .84, 1.41, .062)
    add("UpperLeg", "Hips", (.095, .93, 0)); add("LowerLeg", "UpperLeg", (.1, .5, .008)); add("Foot", "LowerLeg", (.1, .09, -.025)); add("Toes", "Foot", (.108, .03, .105))
    END[side + "Toes"] = (s * .112, .025, .185)
BONES = list(J)
POS = {b: np.array(J[b][1], float) for b in BONES}


def tail(b):
    if b in END: return np.array(END[b], float)
    if b.endswith("Hand"): return (POS[b] + POS[b[:-4] + "MiddleProximal"]) / 2 + (POS[b[:-4] + "MiddleProximal"] - POS[b]) * .45
    kids = [k for k in BONES if J[k][0] == b and "Shoulder" not in k and "UpperLeg" not in k]
    return POS[kids[0]]

# --- Distance functions -----------------------------------------------------
def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)

def smax(a, b, k): return -smin(-a, -b, k)

def cone(p, a, b, ra, rb, squash=(1, 1, 1)):
    """Capsule with two radii; squash > 1 makes it thinner along that axis."""
    q = np.array(squash, float); a = np.array(a, float); b = np.array(b, float)
    d = b - a; t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    off = (p - a - t[:, None] * d) * q
    return (np.linalg.norm(off, axis=1) - (ra + (rb - ra) * t)) / q.max() ** .5

def ball(p, c, r):
    r = np.array(r, float) * np.ones(3); q = (p - np.array(c, float)) / r
    n = np.linalg.norm(q, axis=1); g = np.linalg.norm(q / r, axis=1) + 1e-9
    return n * (n - 1) / g

def mirror(p): return np.column_stack([np.abs(p[:, 0]), p[:, 1:]])

def wave(p, f, seed):
    r = np.random.default_rng(seed); out = 0
    for _ in range(5): out = out + np.sin(p @ (r.normal(size=3) * f) + r.random() * 6.28)
    return out / 5

def torso_legs(p):
    m = mirror(p)
    d = ball(p, (0, 1.36, -.012), (.175, .15, .115))
    d = smin(d, ball(p, (0, 1.2, -.004), (.152, .17, .108)), .06)
    d = smin(d, ball(p, (0, 1.05, 0), (.152, .12, .112)), .05)
    d = smin(d, ball(p, (0, .96, -.012), (.168, .115, .122)), .05)
    d = smin(d, ball(m, (.078, .915, -.05), (.088, .09, .085)), .04)          # seat
    d = smin(d, cone(p, (0, 1.42, -.015), (0, 1.5, -.018), .09, .064), .05)     # collar
    d = smin(d, cone(m, (.07, 1.465, -.02), (.17, 1.445, -.02), .05, .06), .05)  # shoulders
    d = smin(d, ball(m, (.08, 1.365, .06), (.08, .065, .045)), .035)           # chest
    leg = cone(m, (.095, .92, 0), (.102, .5, .008), .094, .067)
    leg = smin(leg, cone(m, (.102, .5, .008), (.1, .16, -.02), .067, .058), .04)
    leg = smin(leg, ball(m, (.1, .37, -.032), (.055, .12, .05)), .03)          # calf
    leg = smin(leg, cone(m, (.1, .185, -.018), (.1, .15, -.016), .066, .068), .015)  # hem
    d = smin(d, leg, .035)
    arm = cone(m, (.18, 1.44, -.02), (.465, 1.44, -.02), .062, .049)
    arm = smin(arm, cone(m, (.465, 1.44, -.02), (.695, 1.44, -.02), .05, .039), .03)
    arm = smin(arm, cone(m, (.685, 1.44, -.02), (.702, 1.44, -.02), .041, .041), .008)  # cuff
    d = smin(d, arm, .05)
    # Cloth: long soft folds, deeper around elbows, knees, waist and armpits
    near = np.zeros(len(p))
    for c, w in (((.465, 1.44, -.02), .09), ((.1, .5, 0), .1), ((.05, 1.03, 0), .1), ((.17, 1.36, 0), .08), ((.1, .2, 0), .07), ((.09, .86, .05), .09)):
        near = np.maximum(near, np.exp(-(np.linalg.norm(m - np.array(c), axis=1) / w) ** 2))
    d = d - .0045 * wave(p * (1, 2.2, 1), 15, 3) * (.35 + near) - .002 * wave(p, 42, 8) * near
    # Belt, pockets with flaps, collar edge
    belt = np.exp(-((p[:, 1] - 1.035) / .016) ** 8)
    d = d - .005 * belt
    def patch(cx, cy, hw, hh, h): return h * np.exp(-((m[:, 0] - cx) / hw) ** 8 - ((p[:, 1] - cy) / hh) ** 8) * (p[:, 2] > 0)
    d = d - patch(.085, 1.335, .045, .05, .0035) - patch(.085, 1.372, .048, .012, .004) - patch(.115, .72, .05, .075, .0035)
    neck = p[:, 1] - 1.505 - .25 * np.maximum(-p[:, 2], 0) + .5 * np.maximum(p[:, 2], 0)
    d = smax(d, neck, .008)
    d = smax(d, .152 - p[:, 1], .006)
    return smax(d, m[:, 0] - .705, .006)

def head(p):
    m = mirror(p)
    d = ball(p, (0, 1.712, -.008), (.0745, .092, .094))
    d = smin(d, ball(p, (0, 1.665, .022), (.063, .078, .068)), .03)
    d = smin(d, cone(m, (.047, 1.632, .005), (.012, 1.602, .068), .021, .02), .03)      # jaw
    d = smin(d, ball(p, (0, 1.602, .077), (.021, .016, .015)), .018)                      # chin
    d = smin(d, ball(m, (.043, 1.668, .06), (.02, .016, .018)), .024)                     # cheekbones
    d = smin(d, cone(m, (.012, 1.714, .083), (.047, 1.716, .066), .01, .009), .016)       # brow
    d = smax(d, -ball(m, (.031, 1.695, .097), (.019, .0125, .018)), .012)                 # eye sockets
    d = smin(d, cone(p, (0, 1.703, .084), (0, 1.667, .106), .0075, .0095), .011)          # nose
    d = smin(d, ball(m, (.0105, 1.6625, .097), (.0078, .0068, .0095)), .006)
    d = smax(d, -ball(m, (.0065, 1.6555, .1015), (.0035, .0035, .005)), .003)
    d = smin(d, ball(p, (0, 1.638, .078), (.026, .018, .018)), .014)                      # mouth area
    lip = 1.6385 - .0015 * np.cos(p[:, 0] * 110)
    d = smin(d, cone(p, (-.016, 1.6428, .0885), (.016, 1.6428, .0885), .0046, .0046, (1, 1.1, 1)), .005)
    d = smin(d, cone(p, (-.014, 1.6335, .0885), (.014, 1.6335, .0885), .0055, .0055), .005)
    d = d + .0032 * np.exp(-((p[:, 1] - lip) / .0017) ** 2 - (p[:, 0] / .022) ** 6) * (p[:, 2] > .05)
    lid = ball(m, (.031, 1.6945, .0735), .0150)
    slit = np.exp(-((p[:, 1] - 1.6943) / .0040) ** 4 - ((m[:, 0] - .031) / .0125) ** 4) * (p[:, 2] > .075)
    d = smin(d, lid, .006) + .006 * slit
    ear = ball(m, (.079, 1.683, -.012), (.009, .031, .019))
    ear = smax(ear, -ball(m, (.088, 1.686, -.008), (.0065, .021, .0115)), .004)
    d = smin(d, ear, .006)
    d = smin(d, cone(p, (0, 1.63, -.02), (0, 1.47, -.02), .055, .06), .03)                # neck
    d = smin(d, cone(m, (.045, 1.62, -.025), (.014, 1.5, .03), .012, .012), .02)          # neck muscles
    d = smin(d, ball(p, (0, 1.572, .037), (.009, .012, .01)), .012)
    return smax(d, 1.462 - p[:, 1], .01)

def hair(p):
    m = mirror(p)
    d = ball(p, (0, 1.722, -.013), (.0815, .098, .101))
    side = 1.7 - p[:, 1] + .85 * np.minimum(p[:, 2] + .02, 0) + .003 * wave(p, 120, 2)
    line = np.minimum(1.766 - p[:, 1] - .25 * m[:, 0], np.maximum(p[:, 2] - .034 - .2 * (p[:, 1] - 1.74), side))
    d = smax(d, line, .008)
    d = smax(d, -ball(m, (.082, 1.683, -.012), (.013, .034, .023)), .004)
    d = d - .0028 * wave(p * (3, .7, 1), 70, 5) - .0015 * wave(p * (3, .5, 1), 160, 6)
    brow = cone(m, (.0165, 1.7135, .0955), (.031, 1.7185, .0925), .0034, .0038)
    brow = np.minimum(brow, cone(m, (.031, 1.7185, .0925), (.049, 1.7135, .0765), .0038, .0022))
    return np.minimum(d, brow)

def hand(p):   # the left hand; the right one is mirrored
    w = POS["LeftHand"]
    d = ball(p, w + (.052, -.002, .002), (.056, .0155, .044))
    d = smin(d, cone(p, w + (-.045, 0, 0), w + (.02, 0, 0), .027, .026, (1, 1.25, 1)), .02)
    for f in FINGERS:
        k = POS["Left" + f + "Proximal"]; r = .0098 if f != "Little" else .0083
        d = smin(d, cone(p, w + (.03, 0, (k - w)[2] * .7), k, .0125, r + .0022), .012)
        for part in ("Proximal", "Intermediate", "Distal"):
            b = "Left" + f + part
            seg = cone(p, POS[b], tail(b), r, r - .0008); r -= .0008
            seg = smin(seg, ball(p, POS[b], r + .0017), .004)
            d = smin(d, seg, .0045 if part == "Proximal" else .003)
        e = tail("Left" + f + "Distal")
        d = smin(d, ball(p, e + (-.0035, .0062, 0), (.0065, .0022, .005)), .0012)   # nail
    d = smin(d, cone(p, w + (.012, -.006, .014), POS["LeftThumbProximal"], .0155, .0135), .014)
    d = smin(d, cone(p, POS["LeftThumbProximal"], POS["LeftThumbDistal"], .0118, .0108), .006)
    d = smin(d, cone(p, POS["LeftThumbDistal"], tail("LeftThumbDistal"), .0108, .0092), .004)
    return d

def boots(p):
    m = mirror(p)
    d = cone(m, (.1, .2, -.02), (.1, .09, -.025), .052, .05)
    d = smin(d, cone(m, (.1, .075, -.04), (.108, .058, .1), .052, .046, (1, 1.05, 1)), .03)
    d = smin(d, ball(m, (.111, .055, .135), (.05, .043, .062)), .02)
    d = d - .003 * np.exp(-((p[:, 1] - .195) / .008) ** 4)
    for z in (.02, .042, .064): d = smin(d, cone(m, (.082, .118 - (z - .02) * .7, z), (.125, .118 - (z - .02) * .7, z), .0042, .0042), .003)
    sole = np.maximum(np.maximum(ball(m * (1, 0, 1), (.108, 0, .035), (.059, 1, .172)), p[:, 1] - .03), -p[:, 1])
    d = smax(d, .016 - p[:, 1], .006)
    return np.minimum(d, sole)

def eyes(p): return ball(mirror(p), (.031, 1.6945, .0735), .0132)

# --- Surface nets -----------------------------------------------------------
def mesh(f, lo, hi, step):
    lo = np.array(lo, float); n = np.ceil((np.array(hi) - lo) / step).astype(int) + 1
    axes = [lo[i] + np.arange(n[i]) * step for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    v = np.concatenate([f(c) for c in np.array_split(grid, max(1, len(grid) // 200000))]).reshape(n)
    s = v < 0; total = np.zeros(tuple(n - 1) + (3,)); count = np.zeros(tuple(n - 1)); quads = []
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    cut = lambda o: tuple(slice(o[i], n[i] - 1 + o[i]) for i in range(3))
    for a in corners:
        for ax in range(3):
            if a[ax]: continue
            b = list(a); b[ax] = 1
            va, vb = v[cut(a)], v[cut(b)]; x = s[cut(a)] != s[cut(b)]
            t = np.where(x, va / np.where(x, va - vb, 1), 0)
            for i in range(3): total[..., i] += np.where(x, a[i] + (t if i == ax else 0), 0)
            count += x
    active = count > 0; index = -np.ones(tuple(n - 1), int); index[active] = np.arange(active.sum())
    pts = lo + (np.argwhere(active) + total[active] / count[active][:, None]) * step
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        sl = [slice(1, n[i] - 1) for i in range(3)]; sl[ax] = slice(0, n[ax] - 1)
        a = s[tuple(sl)]; sl2 = list(sl); sl2[ax] = slice(1, n[ax]); b = s[tuple(sl2)]
        at = np.argwhere(a != b) + [0 if i == ax else 1 for i in range(3)]
        flip = a[a != b]; q = []
        for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
            c = at.copy(); c[:, u] -= du; c[:, w] -= dw; q.append(index[c[:, 0], c[:, 1], c[:, 2]])
        q = np.stack(q, 1); q[~flip] = q[~flip][:, ::-1]; quads.append(q)
    q = np.concatenate(quads)
    for _ in range(3):
        g, d = gradient(f, pts, step * .2); pts = pts - np.clip(d, -step, step)[:, None] * g * .8
    g, _ = gradient(f, pts, step * .5)
    tri = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    face = np.cross(pts[tri[:, 1]] - pts[tri[:, 0]], pts[tri[:, 2]] - pts[tri[:, 0]])
    if (face * g[tri[:, 0]]).sum() < 0: tri = tri[:, ::-1]
    return pts, g, tri

def gradient(f, p, e):
    g = np.stack([f(p + np.eye(3)[i] * e) - f(p - np.eye(3)[i] * e) for i in range(3)], 1) / (2 * e)
    l = np.linalg.norm(g, axis=1, keepdims=True); return g / np.maximum(l, 1e-6), f(p) / np.maximum(l[:, 0], .3)

# --- Skinning ---------------------------------------------------------------
RADIUS = {"Hips": .13, "Spine": .13, "Chest": .13, "UpperChest": .13, "Neck": .055, "Head": .08, "Shoulder": .06, "UpperArm": .055, "LowerArm": .045, "Hand": .02, "UpperLeg": .085, "LowerLeg": .06, "Foot": .045, "Toes": .035}
def weights(p, names, soft):
    d = np.zeros((len(p), len(names)))
    for i, b in enumerate(names):
        a, e = POS[b], tail(b); v = e - a; t = np.clip(((p - a) @ v) / (v @ v), 0, 1)
        r = next((RADIUS[k] for k in RADIUS if b.endswith(k)), .009)
        d[:, i] = np.linalg.norm(p - a - t[:, None] * v, axis=1) / r
        s = 1 if b.startswith("Left") else -1 if b.startswith("Right") else 0
        if s: d[:, i] += np.maximum(-p[:, 0] * s, 0) * 60
    w = np.exp(-(d - d.min(1, keepdims=True)) / soft)
    top = np.argsort(-w, 1)[:, :4]; tw = np.take_along_axis(w, top, 1)
    if top.shape[1] < 4:
        pad = 4 - top.shape[1]; top = np.pad(top, ((0, 0), (0, pad))); tw = np.pad(tw, ((0, 0), (0, pad)))
    tw[tw < .02 * tw.max(1, keepdims=True)] = 0
    ids = np.array([BONES.index(b) for b in names])[top]; ids[tw == 0] = 0
    return ids, tw / tw.sum(1, keepdims=True)

# --- Textures ---------------------------------------------------------------
def png(a):
    a = np.clip(a, 0, 255).astype(np.uint8); h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], 1).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")

def noise(n, power, seed):
    r = np.random.default_rng(seed); fx = np.fft.fftfreq(n)[:, None] * n; fy = np.fft.rfftfreq(n)[None] * n
    amp = 1 / np.maximum(np.hypot(fx, fy), 1) ** power
    a = np.fft.irfft2(amp * np.exp(2j * np.pi * r.random(amp.shape)), (n, n)); return (a - a.mean()) / a.std()

def normal_map(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    v = np.stack([-dx, dy, np.ones_like(h)], -1); return (v / np.linalg.norm(v, axis=-1, keepdims=True) * .5 + .5) * 255

def tex(shade, rough): # white albedo that the vertex colours tint; roughness sits in green
    return np.repeat((np.clip(shade, 0, 1) * 255)[..., None], 3, 2), np.stack([np.full_like(rough, 255), np.clip(rough, 0, 1) * 255, np.zeros_like(rough)], -1)

def textures():
    n = 512; y, x = np.mgrid[0:n, 0:n]; out = {}
    twill = np.sin((x + 2 * y) * 2 * np.pi / 8) * .6 + np.sin(x * 2 * np.pi / 4) * .25
    out["cloth"] = tex(.9 + .035 * twill + .05 * noise(n, 1.3, 1), .86 + .04 * noise(n, 1, 2)) + (normal_map(twill * .5 + noise(n, 1.5, 1) * 1.2, .35),)
    m = 256; pores = noise(m, .55, 3)
    out["skin"] = tex(.93 + .018 * pores + .03 * noise(m, 1.4, 4), .54 + .05 * noise(m, .8, 5)) + (normal_map(pores, .11),)
    grain = noise(m, .9, 6)
    out["leather"] = tex(.85 + .08 * noise(m, 1.2, 7), .55 + .1 * grain) + (normal_map(grain, .35),)
    yy, xx = np.mgrid[0:m, 0:m]; strands = np.random.default_rng(9).normal(size=m)[None] + .4 * noise(m, 1.2, 8)
    out["hair"] = tex(.75 + .13 * strands, .6 + .06 * strands) + (normal_map(strands, .35),)
    return out

# --- Colours ----------------------------------------------------------------
def mix(a, b, t): return a + (np.array(b) - a) * t[:, None]
def spot(p, c, r): return np.exp(-(((mirror(p) - np.array(c)) / np.array(r)) ** 2).sum(1))

def color_cloth(p, n):
    c = np.tile([.035, .062, .115], (len(p), 1)); m = mirror(p)
    c = mix(c, (.012, .012, .013), (np.abs(p[:, 1] - 1.035) < .0165).astype(float))
    c = mix(c, (.55, .55, .56), ((np.abs(p[:, 1] - 1.035) < .013) & (m[:, 0] < .02) & (p[:, 2] > 0)).astype(float))
    c = mix(c, (.3, .31, .33), ((m[:, 0] < .0055) & (p[:, 2] > .02) & (p[:, 1] > 1.06)).astype(float) * .9)
    c = mix(c, (.4, .13, .02), ((np.abs(m[:, 0] - .085) < .03) & (np.abs(p[:, 1] - 1.4) < .006) & (p[:, 2] > 0) & (p[:, 0] > 0)).astype(float))
    grease = np.clip(wave(p, 26, 12) * 1.6 - .55, 0, 1) * np.clip(1.25 - p[:, 1], .15, .6)
    return mix(c, (.01, .009, .008), grease)

def color_skin(p, n):
    c = np.tile([.41, .205, .128], (len(p), 1))
    c = mix(c, (.46, .13, .085), .22 * spot(p, (.045, 1.66, .07), (.022, .018, .03)) + .4 * spot(p, (0, 1.665, .11), (.014, .014, .02)) + .5 * spot(p, (.085, 1.685, -.01), (.012, .035, .025)))
    c = mix(c, (.36, .1, .078), np.clip(1.6 * np.exp(-(np.abs(p[:, 1] - 1.6385) / .0085) ** 4 - (np.abs(p[:, 0]) / .021) ** 4), 0, .6) * (p[:, 2] > .07))
    beard = np.clip((1.655 - p[:, 1]) / .02, 0, 1) * np.clip((p[:, 1] - 1.575) / .02, 0, 1) * np.clip((p[:, 2] + .01) / .03, 0, 1)
    c = mix(c, (.13, .075, .055), .34 * beard)
    c = mix(c, (.22, .09, .06), .55 * spot(p, (.031, 1.6945, .085), (.02, .012, .02)))
    return c

def color_hand(p, n):
    w = POS["LeftHand"]; c = np.tile([.41, .205, .128], (len(p), 1)); nail = np.zeros(len(p))
    for f in FINGERS:
        e = tail("Left" + f + "Distal"); nail = np.maximum(nail, np.exp(-(((p - e - (-.0035, .0085, 0)) / (.0062, .003, .0046)) ** 2).sum(1) ** 2))
        for part in ("Intermediate", "Proximal"):
            c = mix(c, (.38, .14, .095), .4 * np.exp(-(np.linalg.norm(p - POS["Left" + f + part], axis=1) / .011) ** 2))
    c = mix(c, (.52, .3, .23), nail * .8)
    return mix(c, (.09, .07, .06), np.clip(wave(p, 95, 21) * 1.3 - .5, 0, .35))

def color_eyes(p, n):
    q = mirror(p) - (.031, 1.6945, .0735); a = np.arctan2(np.hypot(q[:, 0], q[:, 1]), q[:, 2])
    c = np.tile([.42, .40, .38], (len(p), 1)); c = mix(c, (.12, .2, .22), (a < .47).astype(float)); return mix(c, (.004, .004, .004), (a < .2).astype(float))

def flat(rgb): return lambda p, n: np.tile(rgb, (len(p), 1))
def color_boots(p, n): return mix(np.tile([.055, .03, .015], (len(p), 1)), (.02, .02, .02), (p[:, 1] < .031).astype(float))

# --- Assembly ---------------------------------------------------------------
def box_uv(p, n, tri, scale):
    """Projects every triangle along its main axis; vertices on a border are doubled."""
    axis = np.abs(n[tri].sum(1)).argmax(1); key = tri * 3 + axis[:, None]
    uniq, inv = np.unique(key, return_inverse=True); v, a = uniq // 3, uniq % 3
    uv = np.where((a == 0)[:, None], p[v][:, [2, 1]], np.where((a == 1)[:, None], p[v][:, [0, 2]], p[v][:, [0, 1]]))
    return v, uv * (1, -1) / scale, inv.reshape(tri.shape)

def parts():
    body = [b for b in BONES if not any(k in b for k in ("Hand", "Index", "Middle", "Ring", "Little", "Thumb", "Head", "Toes", "Foot"))]
    left = [b for b in BONES if b.startswith("Left") and any(k in b for k in ("LowerArm", "Hand", "Index", "Middle", "Ring", "Little", "Thumb"))]
    feet = [s + k for s in ("Left", "Right") for k in ("LowerLeg", "Foot", "Toes")]
    yield "Coverall", "cloth", mesh(torso_legs, (-.73, .12, -.2), (.73, 1.56, .2), .0155), color_cloth, body, .55, .25
    yield "Face", "skin", mesh(head, (-.11, 1.44, -.13), (.11, 1.83, .14), .0054), color_skin, ["UpperChest", "Neck", "Head"], .28, .12
    h = mesh(hand, (.66, 1.38, -.09), (.96, 1.48, .09), .0044)
    yield "HandLeft", "skin", h, color_hand, left, .3, .12
    flip = np.array([-1, 1, 1]); mirrored = lambda p, n: color_hand(p * flip, n)
    yield "HandRight", "skin", (h[0] * flip, h[1] * flip, h[2][:, ::-1]), mirrored, [b.replace("Left", "Right") for b in left], .3, .12
    yield "Hair", "hair", mesh(hair, (-.11, 1.6, -.14), (.11, 1.85, .12), .0068), flat([.02, .012, .008]), ["Head"], 1, .06
    yield "Eyes", "eyes", mesh(eyes, (-.05, 1.675, .055), (.05, 1.715, .095), .0024), color_eyes, ["Head"], 1, 1
    yield "Boots", "leather", mesh(boots, (-.19, -.01, -.14), (.19, .23, .23), .0105), color_boots, feet, .5, .2

# --- Townspeople: everyday clothes, fewer triangles, colours set by the game ----
def civil(p, woman):
    """Body under the clothes from the neck to the ankles, arms included."""
    m = mirror(p); w = float(woman)
    d = ball(p, (0, 1.36, -.012), (.17 - .018 * w, .15, .112 - .01 * w))
    d = smin(d, ball(p, (0, 1.2, -.004), (.146 - .03 * w, .17, .104 - .016 * w)), .06)
    d = smin(d, ball(p, (0, 1.05, 0), (.146 - .006 * w, .12, .108)), .05)
    d = smin(d, ball(p, (0, .96, -.012), (.162 + .01 * w, .115, .118)), .05)
    d = smin(d, ball(m, (.078, .915, -.05), (.086, .09, .083 + .006 * w)), .04)
    d = smin(d, cone(p, (0, 1.42, -.015), (0, 1.5, -.018), .08 - .01 * w, .058), .05)
    d = smin(d, cone(m, (.07, 1.462, -.02), (.17 - .012 * w, 1.445, -.02), .046 - .006 * w, .054 - .01 * w), .05)
    d = smin(d, ball(m, (.074, 1.345 - .012 * w, .062 + .012 * w), (.072, .062, .042 + .016 * w)), .035)
    leg = cone(m, (.093, .92, 0), (.1, .5, .008), .09, .06 - .003 * w)
    leg = smin(leg, cone(m, (.1, .5, .008), (.1, .1, -.02), .06 - .003 * w, .05 - .006 * w), .04)
    leg = smin(leg, ball(m, (.1, .37, -.03), (.05, .12, .045)), .03)
    d = smin(d, leg, .03)
    arm = cone(m, (.175, 1.44, -.02), (.465, 1.44, -.02), .055 - .011 * w, .043 - .007 * w)
    arm = smin(arm, cone(m, (.465, 1.44, -.02), (.72, 1.44, -.02), .043 - .007 * w, .031 - .004 * w), .03)
    return smin(d, arm, .05)

def folds(p):
    m = mirror(p); near = np.zeros(len(p))
    for c, r in (((.465, 1.44, -.02), .1), ((.1, .5, 0), .11), ((.06, 1.0, 0), .12), ((.17, 1.36, 0), .09), ((.1, .14, 0), .08), ((.09, .86, .05), .09)):
        near = np.maximum(near, np.exp(-(np.linalg.norm(m - np.array(c), axis=1) / r) ** 2))
    return .0055 * wave(p * (1, 2.2, 1), 15, 3) * (.3 + near) + .002 * wave(p, 40, 8) * near

def shirt(woman):
    sleeve, hem = (.33, .955) if woman else (.7, .925)
    def f(p):
        m = mirror(p); d = civil(p, woman) - .009 - folds(p) - .004 * np.exp(-((p[:, 1] - hem - .012) / .008) ** 4)
        d = d - .004 * np.exp(-((m[:, 0] - sleeve + .012) / .008) ** 4)
        d = smax(d, p[:, 1] - 1.492 - .25 * np.maximum(-p[:, 2], 0) + (.75 if woman else .45) * np.maximum(p[:, 2], 0), .006)
        return smax(smax(d, hem - p[:, 1] + .012 * np.cos(p[:, 0] * 14), .005), m[:, 0] - sleeve, .005)
    return f

def trousers(woman):
    def f(p):
        m = mirror(p)
        d = civil(p, woman) - .004 - folds(p) - .003 * np.exp(-((p[:, 1] - .105) / .01) ** 4)
        d = d + .0025 * np.exp(-((m[:, 0] - .16 + .06 * (.95 - p[:, 1])) / .004) ** 2) * (p[:, 1] > .1)   # side seam
        return smax(smax(d, p[:, 1] - 1.03, .006), .09 - p[:, 1], .005)
    return f

def forearms(woman): return lambda p: smax(civil(p, woman), (.3 if woman else .6) - np.abs(p[:, 0]), .005)

def shoes(p):
    m = mirror(p)
    d = cone(m, (.1, .1, -.03), (.1, .07, -.035), .044, .044)
    d = smin(d, cone(m, (.1, .068, -.03), (.106, .05, .1), .043, .038, (1, 1.05, 1)), .03)
    d = smin(d, ball(m, (.108, .048, .13), (.044, .036, .055)), .02)
    d = smax(d, p[:, 1] - .115, .006)
    sole = np.maximum(np.maximum(ball(m * (1, 0, 1), (.106, 0, .035), (.053, 1, .16)), p[:, 1] - .026), -p[:, 1])
    return np.minimum(smax(d, .014 - p[:, 1], .006), sole)

def long_hair(p):
    m = mirror(p); d = hair(p)
    fall = ball(p, (0, 1.63, -.045), (.086, .155, .066))
    fall = smin(fall, cone(m, (.07, 1.73, -.01), (.088, 1.52, -.012), .02, .021), .035)
    fall = fall - .004 * wave(p * (3, .5, 2), 60, 5) - .002 * wave(p * (3, .4, 2), 140, 6)
    fall = smax(fall, -ball(p, (0, 1.665, .05), (.071, .1, .085)), .012)
    return smin(d, fall, .015)

def soft_face(p):
    m = mirror(p); d = head(p)
    d = smin(d, ball(p, (0, 1.6385, .0855), (.017, .0085, .0095)), .004)      # fuller lips
    return d + .004 * np.exp(-((m[:, 0] - .06) / .02) ** 2 - ((p[:, 1] - 1.61) / .025) ** 2)

def person_parts(woman):
    body = [b for b in BONES if not any(k in b for k in ("Hand", "Index", "Middle", "Ring", "Little", "Thumb", "Head", "Toes", "Foot"))]
    left = [b for b in BONES if b.startswith("Left") and any(k in b for k in ("LowerArm", "Hand", "Index", "Middle", "Ring", "Little", "Thumb"))]
    feet = [s + k for s in ("Left", "Right") for k in ("LowerLeg", "Foot", "Toes")]
    pale = lambda paint: lambda p, n: paint(p, n) / (.41, .205, .128) * .8   # white; the game gives the skin its colour
    def face(p, n):
        c = np.tile([.8, .8, .8], (len(p), 1)); lips = np.clip(1.6 * np.exp(-(np.abs(p[:, 1] - 1.6385) / .0085) ** 4 - (np.abs(p[:, 0]) / .021) ** 4), 0, 1) * (p[:, 2] > .07)
        c = mix(c, (.95, .6, .55), .3 * spot(p, (.045, 1.66, .07), (.022, .018, .03)) + .4 * spot(p, (0, 1.665, .11), (.014, .014, .02)))
        c = mix(c, (.75, .3, .3), lips * (.9 if woman else .5)); return mix(c, (.4, .3, .27), .5 * spot(p, (.031, 1.6945, .085), (.02, .012, .02)))
    def shade(p, n): return np.tile([1., 1., 1.], (len(p), 1)) * np.clip(1 + wave(p, 9, 5) * .12, .8, 1)[:, None]
    yield "Shirt", "cloth", mesh(shirt(woman), (-.74, .88, -.2), (.74, 1.54, .2), .0195), shade, body, .55, .25
    yield "Trousers", "cloth", mesh(trousers(woman), (-.24, .06, -.2), (.24, 1.06, .2), .0195), shade, body, .55, .25
    yield "Face", "skin", mesh(soft_face if woman else head, (-.11, 1.44, -.13), (.11, 1.83, .14), .0072), face, ["UpperChest", "Neck", "Head"], .28, .12
    yield "Arms", "skin", mesh(forearms(woman), (-.75, 1.36, -.1), (.75, 1.52, .06), .015), flat([.8, .8, .8]), body, .4, .12
    h = mesh(hand, (.66, 1.38, -.09), (.96, 1.48, .09), .0066); flip = np.array([-1, 1, 1])
    yield "HandLeft", "skin", h, flat([.8, .8, .8]), left, .3, .12
    yield "HandRight", "skin", (h[0] * flip, h[1] * flip, h[2][:, ::-1]), flat([.8, .8, .8]), [b.replace("Left", "Right") for b in left], .3, .12
    yield "Hair", "hair", mesh(long_hair if woman else hair, (-.125, 1.44, -.15), (.125, 1.85, .12), .0085), flat([1., 1., 1.]), ["Head"], 1, .06
    yield "Eyes", "eyes", mesh(eyes, (-.05, 1.675, .055), (.05, 1.715, .095), .0034), color_eyes, ["Head"], 1, 1
    yield "Shoes", "leather", mesh(shoes, (-.18, -.01, -.13), (.18, .14, .21), .0125), color_boots, feet, .5, .2

MIXAMO = {"Hips": "Hips", "Spine": "Spine", "Chest": "Spine1", "UpperChest": "Spine2", "Neck": "Neck", "Head": "Head", "Shoulder": "Shoulder", "UpperArm": "Arm", "LowerArm": "ForeArm", "Hand": "Hand", "UpperLeg": "UpLeg", "LowerLeg": "Leg", "Foot": "Foot", "Toes": "ToeBase"}
def mixamo(b):
    side = "Left" if b.startswith("Left") else "Right" if b.startswith("Right") else ""; r = b[len(side):]
    if r in MIXAMO: return "mixamorig:" + side + MIXAMO[r]
    for f in ("Thumb", "Index", "Middle", "Ring", "Little"):
        if r.startswith(f):
            k = {"Metacarpal": 1, "Proximal": 2 if f == "Thumb" else 1, "Intermediate": 2, "Distal": 3}[r[len(f):]]
            return "mixamorig:%sHand%s%d" % (side, f.replace("Little", "Pinky"), k)

def rot(axis, a):
    x, y, z = np.array(axis, float) / np.linalg.norm(axis); c, s = np.cos(a), np.sin(a); K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + s * K + (1 - c) * K @ K

def quat(m):
    w = np.sqrt(max(0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    if w > 1e-3: return [(m[2, 1] - m[1, 2]) / (4 * w), (m[0, 2] - m[2, 0]) / (4 * w), (m[1, 0] - m[0, 1]) / (4 * w), w]
    v = np.sqrt(np.maximum(np.diag(m) + 1, 0) / 2); k = v.argmax(); v = np.array([m[k, i] + m[i, k] for i in range(3)]); v[k] = m[k, k] + 1; v /= np.linalg.norm(v)
    return [*v, w]

def build(path, variant=False, pieces=parts):
    chunks, views, acc = [], [], []
    def view(b, target=None):
        v = {"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(b)}
        if target: v["target"] = target
        chunks.append(b + b"\0" * (-len(b) % 4)); views.append(v); return len(views) - 1
    def access(a, kind, comp, target=None, bounds=False, norm=False):
        d = {"bufferView": view(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
        if bounds: d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        if norm: d["normalized"] = True
        acc.append(d); return len(acc) - 1
    # Rest pose of every bone; the variant lowers the arms by 40 degrees and rolls each bone
    G = {b: (np.eye(3), POS[b].copy()) for b in BONES}
    delta = {b: (np.eye(3), np.zeros(3)) for b in BONES}
    if variant:
        for side, s in (("Left", 1), ("Right", -1)):
            R = rot((0, 0, 1), -s * np.radians(40)); c = POS[side + "UpperArm"]
            for b in BONES:
                k = b
                while k and k != side + "UpperArm": k = J[k][0]
                if k: delta[b] = (R, c - R @ c)
        r = np.random.default_rng(2)
        for b in BONES:
            R, t = delta[b]; v = R @ (tail(b) - POS[b]); v /= np.linalg.norm(v); up = np.array([0, 1.0, 0])
            ax = np.cross(up, v); al = np.linalg.norm(ax)
            align = np.eye(3) if al < 1e-6 and v[1] > 0 else rot((1, 0, 0), np.pi) if al < 1e-6 else rot(ax, np.arctan2(al, v[1]))
            G[b] = (align @ rot(up, r.uniform(-3, 3)), R @ POS[b] + t)
    unit = 100. if variant else 1.
    mats, images, tx, prims, total = [], [], [], [], 0
    texs = textures(); index = {}
    def image(a): images.append({"bufferView": view(png(a)), "mimeType": "image/png"}); tx.append({"source": len(images) - 1, "sampler": 0}); return {"index": len(tx) - 1}
    for name, mat, (p, n, tri), paint, names, soft, scale in pieces():
        ids, w = weights(p, names, soft); col = np.clip(paint(p, n), 0, 1)
        v, uv, tri = box_uv(p, n, tri, scale); P, N, I, W = p[v], n[v], ids[v], w[v]
        if variant:
            Rs = np.stack([delta[b][0] for b in BONES]); ts = np.stack([delta[b][1] for b in BONES])
            P = sum(W[:, k, None] * (np.einsum("nij,nj->ni", Rs[I[:, k]], P) + ts[I[:, k]]) for k in range(4)) if True else P
            N = sum(W[:, k, None] * np.einsum("nij,nj->ni", Rs[I[:, k]], n[v]) for k in range(4)); N /= np.linalg.norm(N, axis=1, keepdims=True)
        if mat not in index:
            index[mat] = len(mats); m = {"name": mat, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 1.0 if mat in texs else .3}}
            if mat in texs:
                a, r, nm = texs[mat]
                m["pbrMetallicRoughness"]["baseColorTexture"] = image(a); m["pbrMetallicRoughness"]["metallicRoughnessTexture"] = image(r); m["normalTexture"] = image(nm)
            mats.append(m)
        prims.append((name, {"attributes": {"POSITION": access((P * unit).astype("<f4"), "VEC3", 5126, 34962, True), "NORMAL": access(N.astype("<f4"), "VEC3", 5126, 34962), "TEXCOORD_0": access(uv.astype("<f4"), "VEC2", 5126, 34962),
            "COLOR_0": access(np.column_stack([col[v], np.ones(len(v))]).astype("<f4"), "VEC4", 5126, 34962), "JOINTS_0": access(I.astype("<u2"), "VEC4", 5123, 34962), "WEIGHTS_0": access(W.astype("<f4"), "VEC4", 5126, 34962)},
            "indices": access(tri.reshape(-1).astype("<u4"), "SCALAR", 5125, 34963), "material": index[mat]}))
        total += len(tri); print("%-10s %6d triangles %6d vertices" % (name, len(tri), len(v)))
    inv = []
    for b in BONES:
        m = np.eye(4); R, t = G[b]; m[:3, :3] = R.T; m[:3, 3] = -R.T @ t * unit; inv.append(m.T)
    ibm = access(np.array(inv, "<f4").reshape(-1, 16), "MAT4", 5126)
    nodes = []
    for b in BONES:
        R, t = G[b]; q = J[b][0]
        if q: Rp, tp = G[q]; R, t = Rp.T @ R, Rp.T @ (t - tp)
        nodes.append({"name": mixamo(b) if variant else b, "translation": (t * unit).tolist(), "rotation": [float(x) for x in quat(R)]})
        kids = [BONES.index(k) for k in BONES if J[k][0] == b]
        if kids: nodes[-1]["children"] = kids
    first = len(nodes); nodes += [{"name": name, "mesh": i, "skin": 0} for i, (name, _) in enumerate(prims)]
    root = {"name": "Armature", "children": [0] + list(range(first, len(nodes)))}
    if variant: root["scale"] = [.01] * 3
    nodes.append(root)
    j = {"asset": {"version": "2.0", "generator": "CarDesigner build_character.py"}, "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes,
         "meshes": [{"name": name, "primitives": [p]} for name, p in prims], "skins": [{"joints": list(range(len(BONES))), "inverseBindMatrices": ibm, "skeleton": 0}],
         "materials": mats, "textures": tx, "images": images, "samplers": [{"wrapS": 10497, "wrapT": 10497, "magFilter": 9729, "minFilter": 9987}], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": sum(map(len, chunks))}]}
    t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4); b = b"".join(chunks)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(b)) + struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(b), 0x004E4942) + b)
    print(path, "%d triangles, %d bones, %.1f MB" % (total, len(BONES), (28 + len(t) + len(b)) / 1e6))

if __name__ == "__main__":
    if "--people" in sys.argv:
        for name in ("man", "woman"): build("assets/characters/people/%s.glb" % name, False, lambda: person_parts(name == "woman"))
        sys.exit()
    args = [a for a in sys.argv[1:] if not a.startswith("--")]; v = "--variant" in sys.argv
    build(args[0] if args else ("tests/assets/variant.glb" if v else "tests/assets/plain.glb"), v)
