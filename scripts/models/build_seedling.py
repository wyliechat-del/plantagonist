"""Builds the potted plant and the level 1 Seedling as one model (Wylie's
sketches and brief, 2026-12-22; models/plants/art/).

Wylie: a terracotta pot with soil, a few light green leaves, a long stem
neck, a small light yellow flower collar, a green mouth full of long white
teeth that show when the mouth is closed. Head, draft 2: a Venus flytrap,
wider than long, with needle teeth, and eyes set wide apart into bulges of
the head like a frog's (but a predator's stare). Loose and flexible: leaf legs that
move like tentacles, not joints; arms that wave, and stretch out like wings
in a jump. Cheeky and hungry, with hooded eyes rather than goggly ones.

Usage (from the repo root):
  python3 scripts/models/build_seedling.py models/plants/Seedling.glb

Front is -Z, y 0 is the ground under the unbroken pot. The mesh follows
bones (see skin_kit.py); scripts/models/preview/seedling-motion.mjs moves
them. The rest pose is laid out straight, it isn't a pose to look at.

Meshes (each with a black keyline mesh "<name>Line"):
  Plant     head, jaw, teeth, tongue, lids, neck, collar, leaves, legs
  Eyes      eyeballs with painted pupils
  Pot       the pot's rim, and the soil
  PotWhole  the unbroken wall, swapped for PotBroken and Shards as it cracks
  PotBroken the wall with a jagged bottom edge
  Cracks    dark cracks up the wall, shown from just before it breaks
  Shards    broken bottom pieces and crumbs of soil, a bone each

Bones: Pot, Neck1.., Head, Jaw, Tongue1.., EyeR/L, LidR/L, UnderR/L, Petal1..,
LeafR1.. / LeafL1.. (arms), LegR1.. / LegL1.., SprigR/L, Shard1..
R is the plant's own right... +X, which shows on the left from the front.
"""
import math
import os
import sys

import numpy as np
import trimesh

from skin_kit import Atlas, Model, bent_strip, blob, kit, mix

LINE = 0.022

# Colours ---------------------------------------------------------------
TERRACOTTA, TERRACOTTA_DARK, TERRACOTTA_LIGHT = (205, 104, 58), (160, 72, 40), (228, 134, 84)
SOIL, SOIL_LIGHT = (74, 47, 32), (104, 69, 46)
HEAD_TOP, HEAD_SIDE, HEAD_LOW = (58, 142, 52), (98, 184, 66), (168, 216, 98)
LEAF, LEAF_TIP, LEAF_VEIN = (142, 208, 78), (190, 232, 112), (98, 168, 60)
MOUTH, THROAT, LIP = (214, 44, 74), (96, 10, 34), (196, 226, 88)
TOOTH, TOOTH_ROOT = (255, 255, 250), (214, 234, 130)
PETAL, PETAL_ROOT = (255, 242, 150), (246, 206, 78)

# Pot -------------------------------------------------------------------
POT_H, RIM_Y = 1.6, 1.12
R_BOTTOM, R_TOP, R_RIM = 0.62, 0.84, 1.0
WALL = 0.11
SOIL_Y = 1.44
SHARDS = 9                  # pieces of wall
FLOORS = 4                  # and of the floor
CRUMBS = 12

# Bendy parts -----------------------------------------------------------
NECK_LEN, NECK_N = 2.95, 17
LEG_LEN, LEG_N, LEG_X, LEG_Y = 2.15, 14, 0.32, 0.56
LEAF_LEN, LEAF_N = 1.85, 11
TONGUE_LEN, TONGUE_N = 0.78, 6
PETALS = 8

# Head, in its own space: the neck joins at the origin, front at -Z ------
HEAD_AT = np.array([0.0, 5.4, 0.0])      # rest place (well clear of the pot)
JAW_HINGE = np.array([0.0, 0.1, -0.2])
# Eye looks to choose from (Wylie, 2026-12-22): he chose 2, the cat eyes;
# EYES=1 or 3 builds the others, 0 is draft 2. at, r: the eye. bulge: the swelling it sits in (place, size).
# dome: a taller top of the head (place, size). upper, lower: how far each lid
# is cut back (degrees) from the inner corner (-1) to the outer (1), so the
# opening is a shape with pointed ends `half` degrees from the middle.
# tilt: inner corner down. wide: turned outwards. lids: [shut, open] turn of
# the upper lid. All angles in degrees.
EYE_LOOKS = {
    "0": dict(name="round", at=(0.62, 0.50, -0.68), r=0.28, bulge=((0.60, 0.46, -0.50), (0.38, 0.37, 0.38)), pupil="round"),
    "1": dict(name="angry", at=(0.58, 0.52, -0.68), r=0.33, bulge=((0.58, 0.48, -0.50), (0.41, 0.39, 0.38)), pupil="round",
              half=58, upper=((-1, 0), (-0.6, 5), (0.5, 12), (0.85, 10), (1, 0)),
              lower=((-1, 0), (-0.5, 13), (0.1, 28), (0.5, 38), (0.75, 26), (1, 0)), tilt=30, wide=9),
    "2": dict(name="cat", at=(0.45, 0.41, -0.85), r=0.28, bulge=((0.48, 0.34, -0.62), (0.42, 0.31, 0.42)), pupil="slit",
              half=62, upper=((-1, 0), (-0.5, 10), (0, 15), (0.5, 12), (1, 0)),
              lower=((-1, 0), (-0.5, 9), (0, 13), (0.5, 10), (1, 0)), tilt=17, wide=8),
    "3": dict(name="glow", at=(0.50, 0.60, -0.62), r=0.40, bulge=((0.47, 0.57, -0.46), (0.46, 0.44, 0.45)), pupil="none",
              dome=((0, 0.56, -0.40), (0.70, 0.60, 0.58)),
              half=52, upper=((-1, 0), (-0.5, 13), (0, 20), (0.5, 20), (0.8, 12), (1, 0)),
              lower=((-1, 0), (-0.5, 14), (0, 22), (0.5, 18), (1, 0)), tilt=27, wide=13),
}
LOOK = EYE_LOOKS[os.environ.get("EYES", "2")]
EYE_AT = np.array(LOOK["at"])
EYE_R = LOOK["r"]
TEETH_UP, TEETH_DOWN = 15, 14


def rough(n, seed):
    return np.random.default_rng(seed).uniform(-1, 1, n)


def paint(atlas):
    def ramp(*stops):
        """Blend through colours as v goes 0 to 1."""
        def fn(u, v):
            q = v * (len(stops) - 1)
            i = np.minimum(q.astype(int), len(stops) - 2)
            c = np.array(stops, float)
            return np.moveaxis(c[i] + (c[i + 1] - c[i]) * (q - i)[..., None], -1, 0)
        return fn

    def skin(top):
        def fn(u, v):
            # u: round the head (0.5 the front). v: 0 high on the head (or low
            # under the chin) to 0.3 at the lip, then the lip, and over 0.5
            # the mouth's lining. Faint veins run down to the lip, which has
            # a pale edge, like a flytrap's.
            q = np.clip(v / 0.3, 0, 1)
            stops = (HEAD_TOP, HEAD_TOP, HEAD_SIDE, HEAD_SIDE) if top else (HEAD_LOW, HEAD_LOW, HEAD_LOW, HEAD_SIDE)
            c = np.array(ramp(*stops)(u, q))
            vein = (np.abs(((u * 17) % 1) - 0.5) < 0.05) & (q > 0.25) & (q < 0.8)
            c = np.where(vein, c * 0.86, c)
            edge = np.clip((q - 0.74) / 0.14, 0, 1)
            c = c + (np.array(LIP, float)[:, None, None] - c) * edge
            c = np.where(v > 0.34, np.array(LIP, float)[:, None, None], c)
            lining = np.array(mix(MOUTH, THROAT, np.clip((v - 0.5) / 0.5, 0, 1)))
            return np.where(v > 0.5, lining, c)
        return fn

    def leaf(u, v):
        # u: along the leaf, v: across it (0.5 the middle vein).
        d = np.abs(v - 0.5)
        c = np.array(mix(LEAF, LEAF_TIP, u ** 1.5))
        vein = (d < 0.035 * (1.15 - u)) | ((np.abs(((u * 7 + d * 3.2) % 1) - 0.5) < 0.05) & (d < 0.42) & (u < 0.9))
        return np.where(vein, np.array(LEAF_VEIN)[:, None, None], c)

    def leg(u, v):
        d = np.abs(v - 0.5)
        c = np.array(mix(HEAD_SIDE, LEAF_TIP, u))
        return np.where(d < 0.05 * (1.1 - u), np.array(LEAF_VEIN)[:, None, None], c)

    def pot(u, v):
        # v: height on the pot, u: round it.
        c = np.array(ramp(TERRACOTTA_DARK, TERRACOTTA, TERRACOTTA, TERRACOTTA_LIGHT)(u, v))
        band = 5 * np.sin(v * 70 + np.sin(u * 12.57) * 1.5)
        return c + band

    def eye(u, v):
        x, y = u * 2 - 1, v * 2 - 1          # what the eye shows from the front
        r = np.hypot(x, y)
        def on(c, where, colour):
            return np.where(where, np.array(colour, float)[:, None, None], c)
        white = np.broadcast_to(np.array((255, 253, 240), float)[:, None, None], (3, *u.shape))
        if LOOK["pupil"] == "none":
            # Glowing orange all over: darker at the top, a slanted glint.
            c = np.array(ramp((255, 214, 84), (255, 172, 40), (250, 120, 20), (178, 58, 12))(u, np.clip(0.42 + y * 1.5, 0, 1)))
            streak = np.hypot((x * 0.8 + y * 0.6 - 0.10) / 0.26, (y * 0.8 - x * 0.6 - 0.16) / 0.045) < 1
            return on(c, streak | (np.hypot(x + 0.26, y - 0.03) < 0.035), (255, 250, 226))
        if LOOK["pupil"] == "slit":
            # The iris fills the eye, with a cat's upright slit.
            c = np.array(mix((255, 222, 70), (226, 132, 16), np.clip((r - 0.12) / 0.55, 0, 1) ** 1.3))
            spoke = np.abs(((np.arctan2(y, x) * 4.6) % 1) - 0.5) < 0.09
            c = np.where(spoke & (r > 0.22) & (r < 0.64), c * 0.88, c)
            c = on(c, r > 0.70, (110, 60, 8))
            c = on(c, r > 0.76, (255, 246, 214))
            c = on(c, np.abs(x) < 0.125 * np.clip(1 - (y / 0.60) ** 2, 0, 1), (12, 12, 12))
            return on(c, np.hypot(x + 0.20, y - 0.12) < 0.075, (255, 255, 255))
        c = on(white, r < 0.56, (250, 204, 40))
        c = on(c, (r >= 0.52) & (r < 0.58), (150, 96, 10))
        c = on(c, r < (0.34 if LOOK["name"] == "round" else 0.27), (12, 12, 12))
        c = on(c, np.hypot(x + 0.16, y - 0.12) < 0.13, (255, 255, 255))
        return on(c, np.hypot(x - 0.14, y + 0.16) < 0.06, (255, 255, 255))

    def soil(u, v):
        speck = np.random.default_rng(3).random((32, 32))
        i = np.minimum((np.stack([v, u]) * 32).astype(int), 31)
        return np.array(mix(SOIL, SOIL_LIGHT, (speck[i[0], i[1]] ** 3)))

    atlas.paint("skin", skin(True))
    atlas.paint("chin", skin(False))
    atlas.paint("leaf", leaf)
    atlas.paint("leg", leg)
    atlas.paint("pot", pot)
    atlas.paint("eye", eye)
    atlas.paint("soil", soil)
    atlas.paint("neck", ramp(LEAF_VEIN, HEAD_SIDE, LEAF))
    atlas.paint("petal", ramp(PETAL_ROOT, PETAL, PETAL))
    atlas.paint("tooth", ramp(TOOTH_ROOT, *[TOOTH] * 6))
    atlas.paint("tongue", ramp((150, 24, 60), (236, 96, 120), (244, 120, 138)))
    atlas.paint("dark", ramp((38, 16, 10), (38, 16, 10)))
    def lid(u, v):
        # u: degrees back from the lid's edge / 60. A shaped lid has a dark
        # rim and a crease over the eye.
        c = np.array(ramp(HEAD_TOP, HEAD_SIDE)(u, v)) if "half" not in LOOK else np.array(mix(HEAD_TOP, HEAD_TOP, u))
        if "half" in LOOK:
            c = np.where(u < 0.10, c * 0.62, c)
            c = np.where(np.abs(u - 0.30) < 0.022, c * 0.45, c)
        return c
    atlas.paint("lid", lid)


# ---- Head ----

def ellipsoid(x, y, z, c, r):
    q = [(x - c[0]) / r[0], (y - c[1]) / r[1], (z - c[2]) / r[2]]
    k0 = np.sqrt(sum(v * v for v in q))
    k1 = np.sqrt(sum((v / w) ** 2 for v, w in zip(q, r)))
    return np.where(k0 < 0.05, -min(r), k0 * (k0 - 1) / np.maximum(k1, 1e-6))


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def meet(a, b, k):
    return -join(-a, -b, k)


def head_field(x, y, z):
    """The whole head with the mouth shut: two wide lobes like a flytrap's,
    a lip that flares where they meet, and a bulge round each eye."""
    ax = np.abs(x)
    d = ellipsoid(x, y, z, (0, 0.10, -0.55), (1.02, 0.36, 0.74))
    d = join(d, ellipsoid(x, y, z, (0, -0.03, -0.56), (0.92, 0.30, 0.69)), 0.12)
    d = join(d, ellipsoid(ax, y, z, *LOOK["bulge"]), 0.26)
    if "dome" in LOOK:
        d = join(d, ellipsoid(x, y, z, *LOOK["dome"]), 0.22)
    return d - 0.085 * np.exp(-((y - mouth_y(x)) / 0.075) ** 2)


def mouth_y(x):
    """Height of the mouth line: a wide grin, up at the corners."""
    return 0.34 * np.clip(np.abs(np.asarray(x, float)) / 0.98, 0, 1.1) ** 2.4 - 0.02


def half_head(upper):
    sign = 1 if upper else -1

    def field(x, y, z):
        d = head_field(x, y, z)
        m = mouth_y(x)
        side = meet(d, -sign * (y - m) + 0.005, 0.06)
        # Hollow it: the inside of the mouth, away from the skin.
        roof = (0.28 if upper else 0.30) * np.clip(1 - (x / 0.98) ** 2, 0, 1)
        hollow = np.maximum(d + 0.13, sign * (y - m) - roof)
        # Leave the head solid round the eyes and their lids.
        eye = np.sqrt((np.abs(x) - EYE_AT[0]) ** 2 + (y - EYE_AT[1]) ** 2 + (z - EYE_AT[2]) ** 2)
        hollow = np.maximum(hollow, EYE_R * 1.15 + 0.05 - eye)
        return meet(side, -hollow, 0.05)

    m = blob(field, (-1.2, -0.75, -1.5), (1.2, 1.35, 0.35), 0.032, 3900 if upper else 2700)
    x, y, z = m.vertices.T
    inside = np.maximum(-head_field(x, y, z), 0)
    # How far from the lip towards the crown (or chin), as a share.
    share = np.clip(np.abs(y - mouth_y(x)) / 0.45, 0, 1)
    v = np.where(inside < 0.012, 0.3 * (1 - share), 0.34 + (inside - 0.012) * 2.2)
    deep = np.clip((z + 1.15) / 1.0, 0, 1)
    v = np.where(v > 0.5, 0.52 + 0.45 * deep, v)
    u = np.clip(0.5 + np.arctan2(x, 0.25 - z) / math.pi, 0, 1)
    return m, np.c_[u, v]


def lip_line():
    """The edge of the mouth seen from above, corner to front to corner."""
    from skimage.measure import find_contours
    xs, zs = np.arange(-1.3, 1.3, 0.01), np.arange(-1.6, 0.4, 0.01)
    x, z = np.meshgrid(xs, zs, indexing="ij")
    c = max(find_contours(head_field(x, mouth_y(x), z), -0.045), key=len)
    p = np.c_[-1.3 + c[:, 0] * 0.01, -1.6 + c[:, 1] * 0.01]
    p = p[:-1]
    k = int(np.argmax(p[:, 1]))              # start at the back
    p = np.roll(p, -k, axis=0)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    # Drop the part behind the mouth's corners.
    keep = p[:, 1] < -0.30
    p, s = p[keep], s[keep]
    return p, (s - s[0]) / (s[-1] - s[0])


def tooth(at, out, down, length, radius):
    """A long needle of a tooth, wide only where it grows from the lip: root at `at`, pointing up or down (`down` -1 or
    1), leaning along `out`."""
    n, sides = 7, 6
    lean = lambda f: 0.25 * math.sin(f * 2.3)
    v, share = [], []
    dirn = np.array([0, down, 0.0])
    side = np.cross(out, dirn)
    for k in range(n):
        f = (k / n) ** 1.5
        c = at + dirn * length * f + out * length * lean(f)
        r = radius * (1 - f ** 1.4) * (1 + 1.5 * math.exp(-f / 0.08))
        for j in range(sides):
            a = 2 * math.pi * j / sides
            v.append(c + side * r * math.cos(a) + out * r * 0.8 * math.sin(a))
            share.append(f)
    v += [at + dirn * length + out * length * lean(1), at]
    share += [1, 0]
    f = []
    for k in range(n - 1):
        for j in range(sides):
            a, b = k * sides + j, k * sides + (j + 1) % sides
            f += [[a, b, b + sides], [a, b + sides, a + sides]]
    for j in range(sides):
        a, b = (n - 1) * sides + j, (n - 1) * sides + (j + 1) % sides
        f += [[a, b, n * sides], [n * sides + 1, (j + 1) % sides, j]]
    m = trimesh.Trimesh(np.array(v), np.array(f), process=False)
    m.fix_normals()
    return m, np.array(share)


def teeth(upper):
    line, s = lip_line()
    count = TEETH_UP if upper else TEETH_DOWN
    out = []
    for k in range(count):
        q = (k + (0.5 if upper else 1.0)) / (TEETH_UP)
        i = int(np.argmin(np.abs(s - q)))
        p = line[i]
        a, b = line[max(i - 6, 0)], line[min(i + 6, len(line) - 1)]
        t = (b - a) / np.linalg.norm(b - a)
        n = np.array([t[1], 0, -t[0]])
        centre = np.array([0, 0, -0.5])
        at = np.array([p[0], float(mouth_y(p[0])), p[1]])
        if n @ (at - centre) < 0:
            n = -n
        front = 1 - abs(q - 0.5) * 2                 # 0 at the corners, 1 at the front
        big = 1.12 if k % 2 == 1 else 0.95
        length = (0.18 + 0.34 * front ** 0.6) * big * (1 if upper else 0.78)
        sign = -1 if upper else 1
        at = at - np.array([0, sign * 0.05, 0])
        out.append(tooth(at, n, sign, length + 0.05, 0.036 + 0.012 * front))
    return out


def shell(a0, a1, r_in, r_out, n=16, m=10, edge=None):
    """An eyelid: part of a ball round the eye, from angle a0 to a1 (degrees
    about the side to side axis, 0 is forward, 90 up). edge(b) moves the a0
    end, for b degrees round to the side."""
    v, f = [], []
    for r in (r_out, r_in):
        for i in range(n + 1):
            for j in range(m + 1):
                b = math.radians(-88 + 176 * j / m)
                start = a0 + (edge(math.degrees(b)) if edge else 0)
                a = math.radians(start + (a1 - start) * i / n)
                v.append((r * math.sin(b), r * math.cos(b) * math.sin(a), -r * math.cos(b) * math.cos(a)))
    k = (n + 1) * (m + 1)
    for i in range(n):
        for j in range(m):
            a, b = i * (m + 1) + j, (i + 1) * (m + 1) + j
            f += [[a, a + 1, b + 1], [a, b + 1, b], [k + a, k + b + 1, k + a + 1], [k + a, k + b, k + b + 1]]
    for i in range(n):
        for j in (0, m):
            a, b = i * (m + 1) + j, (i + 1) * (m + 1) + j
            f += [[a, b, k + b], [a, k + b, k + a]]
    for j in range(m):
        for i in (0, n):
            a = i * (m + 1) + j
            f += [[a, a + 1, k + a + 1], [a, k + a + 1, k + a]]
    mesh = trimesh.Trimesh(np.array(v), np.array(f), process=False)
    mesh.fix_normals()
    return mesh


# ---- Pot ----

def pot_radius(y):
    return R_BOTTOM + (R_TOP - R_BOTTOM) * y / RIM_Y


def break_line():
    """The jagged edge: 2 points a shard, (angle, height)."""
    n = SHARDS * 2
    jitter, lift = rough(n, 5), rough(n, 8)
    a = (np.arange(n) + 0.28 * jitter) * 2 * math.pi / n
    y = np.where(np.arange(n) % 2 == 0, 0.30, 0.52) + 0.07 * lift
    return a, y


def break_at(theta):
    a, y = break_line()
    return np.interp(np.mod(theta, 2 * math.pi), np.r_[a[-1] - 2 * math.pi, a, a[0] + 2 * math.pi],
                     np.r_[y[-1], y, y[0]])


def ring_wall(angles, low, high, closed, levels=2):
    """A bit of pot wall between two heights (per angle)."""
    n, v, f = len(angles), [], []
    for inner in (0, 1):
        for k in range(levels):
            q = k / (levels - 1)
            y = low + (high - low) * q
            r = pot_radius(y) - inner * WALL
            v.append(np.c_[np.sin(angles) * r, y, -np.cos(angles) * r])
    v = np.vstack(v)
    off = n * levels
    last = n if closed else n - 1
    for j in range(last):
        b = (j + 1) % n
        for k in range(levels - 1):
            p, q = k * n, (k + 1) * n
            f += [[p + j, p + b, q + b], [p + j, q + b, q + j],
                  [off + p + j, off + q + b, off + p + b], [off + p + j, off + q + j, off + q + b]]
        f += [[j, off + j, off + b], [j, off + b, b]]
        t = (levels - 1) * n
        f += [[t + j, t + b, off + t + b], [t + j, off + t + b, off + t + j]]
    if not closed:
        for j in (0, n - 1):
            for k in range(levels - 1):
                p, q = k * n + j, (k + 1) * n + j
                f += [[p, q, off + q], [p, off + q, off + p]]
    m = trimesh.Trimesh(v, np.array(f), process=False)
    m.fix_normals()
    return m


def pot_uv(m):
    v = m.vertices
    return np.c_[(np.arctan2(v[:, 0], -v[:, 2]) / (2 * math.pi)) % 1, np.clip(v[:, 1] / POT_H, 0, 1)]


def cracks():
    """Thin dark zigzag cracks (Wylie: the pot can have cracks) that climb
    the wall from the broken edge, each getting thinner as it goes."""
    a, _ = break_line()
    out = []
    for k, (start, tall) in enumerate([(1, 0.52), (4, 0.30), (7, 0.44), (10, 0.36), (12, 0.55), (15, 0.33), (17, 0.40)]):
        jag = rough(8, 60 + k)
        y0 = float(break_at(a[start])) - 0.02
        pts = []
        for i in range(6):
            q = i / 5
            pts.append((a[start] + 0.10 * jag[i] * (i > 0) + 0.05 * jag[7] * i, y0 + tall * q))
        # And a short side branch from the middle.
        fork = [pts[2], (pts[2][0] + 0.13 * np.sign(jag[6]), pts[2][1] + 0.09), (pts[2][0] + 0.17 * np.sign(jag[6]), pts[2][1] + 0.19)]
        for line, wide in ((pts, 0.026), (fork, 0.016)):
            v, f = [], []
            for i, (ang, y) in enumerate(line):
                w = wide * (1 - i / (len(line) - 1)) + 0.002
                for side in (-1, 1):
                    r = pot_radius(y) + 0.012
                    v.append((math.sin(ang + side * w / r) * r, y, -math.cos(ang + side * w / r) * r))
            for i in range(len(line) - 1):
                f += [[2 * i, 2 * i + 2, 2 * i + 3], [2 * i, 2 * i + 3, 2 * i + 1]]
            m = trimesh.Trimesh(np.array(v), np.array(f), process=False)
            if (m.face_normals[0] * m.vertices[0]) @ (1, 0, 1) < 0:
                m.invert()
            out.append(m)
    return trimesh.util.concatenate(out)


def rim():
    r = R_RIM
    profile = [(R_TOP - WALL, RIM_Y - 0.02), (R_TOP + 0.02, RIM_Y - 0.05), (r - 0.05, RIM_Y), (r - 0.02, RIM_Y + 0.05),
               (r + 0.03, POT_H - 0.06), (r + 0.01, POT_H - 0.015), (r - 0.04, POT_H), (r - WALL, POT_H - 0.02),
               (r - WALL - 0.03, POT_H - 0.08), (R_TOP - WALL, RIM_Y - 0.02)]
    m = kit.lathe(profile, sections=36)
    m.merge_vertices()
    m.fix_normals()
    return m


def soil_top():
    """Lumpy soil, a little higher in the middle, down to a ragged plug that
    fills the broken pot."""
    r = R_RIM - WALL - 0.02
    profile = [(0.001, 0.50), (0.3, 0.50), (0.52, 0.55), (0.60, 0.66), (R_TOP - WALL - 0.02, RIM_Y), (r, SOIL_Y - 0.04),
               (r * 0.8, SOIL_Y), (r * 0.55, SOIL_Y + 0.05), (r * 0.25, SOIL_Y + 0.08), (0.001, SOIL_Y + 0.08)]
    m = kit.lathe(profile, sections=26)
    m.merge_vertices()
    bump = rough(len(m.vertices), 11)
    top = m.vertices[:, 1] > SOIL_Y - 0.02
    m.vertices[:, 1] += np.where(top, 0.035, 0.05 * (m.vertices[:, 1] < 0.6)) * bump
    m.fix_normals()
    return m


# ---- Build ----

def build():
    atlas = Atlas()
    paint(atlas)
    M = Model(atlas)

    def at(p):
        m = np.eye(4)
        m[:3, 3] = p
        return m

    M.bone("Pot", at((0, 0, 0)))
    M.chain("Neck", (0, SOIL_Y, 0), (0, 1, 0), (1, 0, 0), NECK_LEN, NECK_N)
    M.bone("Head", at(HEAD_AT))
    M.bone("Jaw", at(HEAD_AT + JAW_HINGE))
    M.chain("Tongue", HEAD_AT + (0, -0.06, -0.45), (0, 0, -1), (1, 0, 0), TONGUE_LEN, TONGUE_N)
    for n, s in (("R", 1), ("L", -1)):
        for part in ("Eye", "Lid", "Under"):
            M.bone(part + n, at(HEAD_AT + EYE_AT * (s, 1, 1)))
        M.chain("Leaf" + n, (0.08 * s, SOIL_Y, 0), (s, 0, 0), (0, 0, s), LEAF_LEN, LEAF_N)
        M.chain("Leg" + n, (LEG_X * s, LEG_Y, 0), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        M.bone("Sprig" + n, at((-0.10 * s, SOIL_Y, 0.16 * s)))
    petal_rest = []
    for k in range(PETALS):
        a = 2 * math.pi * (k + 0.5) / PETALS
        m = np.eye(4)
        out = np.array([math.sin(a), math.cos(a), 0])
        m[:3, 1], m[:3, 2] = out, (0, 0, 1)
        m[:3, 0] = np.cross(m[:3, 1], m[:3, 2])
        m[:3, 3] = HEAD_AT + (0, 0.08, 0.15) + out * 0.10
        petal_rest.append(m)
        M.bone(f"Petal{k + 1}", m)

    def put_chain(mesh, name, count, share, cell, uv, line=LINE):
        rest = M.bones[M.bone_at[f"{name}1"]][1]
        mesh = mesh.copy()
        mesh.apply_transform(rest)
        mesh.fix_normals()
        M.add("Plant", mesh, cell, uv, M.along_chain(name, count, share), line, angle=60)

    # Head and jaw.
    for upper, bone in ((True, "Head"), (False, "Jaw")):
        m, uv = half_head(upper)
        m.apply_translation(HEAD_AT)
        M.add("Plant", m, "skin" if upper else "chin", uv, M.rigid(bone, len(m.vertices)), LINE, angle=55)
        for t, share in teeth(upper):
            t.apply_translation(HEAD_AT)
            M.add("Plant", t, "tooth", np.c_[share * 0 + 0.5, share], M.rigid(bone, len(t.vertices)), 0.008, angle=80,
                  face=(0, 0.6, -0.8))
    # The back of the mouth: a roll round the jaw's hinge, so the neck never
    # shows through however wide it opens.
    m = trimesh.creation.uv_sphere(radius=1, count=[12, 20])
    m.merge_vertices()
    m.vertices = m.vertices * (0.76, 0.27, 0.27) + JAW_HINGE + HEAD_AT
    M.add("Plant", m, "chin", np.full((len(m.vertices), 2), (0.5, 0.96)), M.rigid("Head", len(m.vertices)))
    # Tongue: a flat strip that thins to a rounded tip.
    s = np.linspace(0, 1, 13)
    w = 0.32 * np.sqrt(np.clip(1 - np.clip((s - 0.72) / 0.29, 0, 1) ** 2, 0.02, 1)) * (0.85 + 0.15 * s)
    m, across = bent_strip(s * TONGUE_LEN, w, 0.055 * np.sqrt(w / 0.32), -0.12)
    share = m.vertices[:, 1] / TONGUE_LEN
    put_chain(m, "Tongue", TONGUE_N, share, "tongue", np.c_[share, np.clip(np.abs(across) * 1.2, 0, 1)], 0.014)

    # Eyes and lids.
    for n, sx in (("R", 1), ("L", -1)):
        c = HEAD_AT + EYE_AT * (sx, 1, 1)
        ball = trimesh.creation.uv_sphere(radius=EYE_R, count=[14, 20])
        ball.merge_vertices()
        v = ball.vertices / EYE_R
        uv = np.c_[0.5 - v[:, 0] * 0.5, 0.5 + v[:, 1] * 0.5]
        back = v[:, 2] > 0
        uv[back] = [0.03, 0.03]
        ball.apply_translation(c)
        M.add("Eyes", ball, "eye", uv, M.rigid("Eye" + n, len(v)))
        for part, a0, a1, r in (("Lid", 0, 215, 1.15), ("Under", 0, -150, 1.11)):
            edge = None
            if "half" in LOOK:
                cut = np.array(LOOK["upper" if part == "Lid" else "lower"], float)
                way = 1 if part == "Lid" else -1
                edge = lambda b: way * float(np.interp(b * sx / LOOK["half"], cut[:, 0], cut[:, 1]))
            lid = shell(a0, a1, EYE_R * 1.02, EYE_R * r, n=12 if edge else 16, m=18 if edge else 10, edge=edge)
            v = lid.vertices
            shade = np.clip(0.5 - v[:, 1] / EYE_R * 0.45, 0, 1)
            back = shade * 0
            if edge:
                a = np.degrees(np.arctan2(v[:, 1], -v[:, 2]))
                b = np.degrees(np.arcsin(np.clip(v[:, 0] / np.linalg.norm(v, axis=1), -1, 1)))
                back = np.abs(np.mod(a - [edge(q) for q in b] + 180, 360) - 180) / 60
                if part == "Under":
                    back = np.where(back > 0.2, 0.2, back)
            lid.apply_translation(c)
            M.add("Plant", lid, "lid", np.c_[back, shade], M.rigid(part + n, len(shade)), 0.018)

    # Neck: a thin stem, a touch thicker where it leaves the soil.
    s = np.linspace(-0.04, 1.04, 27)
    r = 0.095 + 0.05 * np.clip(1 - s * 4, 0, 1) ** 2 + 0.045 * np.clip(s * 4 - 3, 0, 1) ** 2
    m, _ = bent_strip(s * NECK_LEN, r, r, 0)
    share = m.vertices[:, 1] / NECK_LEN
    put_chain(m, "Neck", NECK_N, share, "neck", np.c_[share * 0, share])

    # Collar: rounded petals, cupped forward a little.
    for k in range(PETALS):
        s = np.linspace(0, 1, 9)
        length = 0.86 + 0.05 * (-1) ** k
        w = 0.05 + 0.265 * np.sin(np.clip(s * 1.02, 0, 1) ** 1.25 * math.pi * 0.93) ** 0.75
        w[-1] = 0.07
        m, across = bent_strip(s * length, w, np.full(9, 0.032), 0.22, sections=8)
        m.vertices[:, 2] -= 0.10 * (m.vertices[:, 1] / length) ** 2
        share = m.vertices[:, 1] / length
        m.apply_transform(petal_rest[k])
        m.fix_normals()
        M.add("Plant", m, "petal", np.c_[share * 0, share], M.rigid(f"Petal{k + 1}", len(share)), 0.017, angle=70, face=(0, 0.5, -0.8))

    # Leaves: the two arms, and two small sprigs.
    def leaf_shape(length, wide, count):
        s = np.linspace(0, 1, count)
        w = wide * np.interp(s, [0, 0.1, 0.25, 0.45, 0.62, 0.8, 0.92, 1], [0.16, 0.17, 0.42, 0.9, 1, 0.66, 0.28, 0.02])
        m, across = bent_strip(s * length, w, 0.03 + 0.03 * (1 - s), 0.30, sections=8)
        return m, across, m.vertices[:, 1] / length

    for n, sx in (("R", 1), ("L", -1)):
        m, across, share = leaf_shape(LEAF_LEN, 0.36, 23)
        put_chain(m, "Leaf" + n, LEAF_N, share, "leaf", np.c_[share, across * 0.5 + 0.5])
        m, across, share = leaf_shape(0.72, 0.15, 11)
        m.vertices[:, 2] += 0.22 * share ** 2                        # curls over
        m.apply_transform(trimesh.transformations.euler_matrix(math.radians(28), math.radians(150 if sx > 0 else -25), 0, "rxyz"))
        m.apply_translation((-0.10 * sx, SOIL_Y, 0.16 * sx))
        m.fix_normals()
        M.add("Plant", m, "leaf", np.c_[share, across * 0.5 + 0.5], M.rigid("Sprig" + n, len(share)), LINE * 0.9, angle=70)

        # Legs: long leaves. Thick at the hip, slim in the middle, a broad
        # leaf foot that ends in a point.
        s = np.linspace(0, 1, 34)
        w = np.interp(s, [0, 0.12, 0.35, 0.55, 0.74, 0.88, 0.96, 1], [0.20, 0.19, 0.145, 0.15, 0.215, 0.15, 0.07, 0.015])
        h = np.interp(s, [0, 0.2, 0.5, 0.8, 1], [0.17, 0.145, 0.105, 0.065, 0.015])
        m, across = bent_strip(s * LEG_LEN, w, h, 0.0)
        share = m.vertices[:, 1] / LEG_LEN
        put_chain(m, "Leg" + n, LEG_N, share, "leg", np.c_[share, across * 0.5 + 0.5])

    # Pot: broken top part, soil, the whole bottom, and the shards.
    a, y = break_line()
    grid = np.sort(np.unique(np.round(np.r_[a % (2 * math.pi), np.linspace(0, 2 * math.pi, 37)[:-1]], 4)))
    pot_skin = lambda m: M.rigid("Pot", len(m.vertices))
    wall = ring_wall(grid, break_at(grid), np.full(len(grid), RIM_Y), True)
    M.add("PotBroken", wall, "pot", pot_uv(wall), pot_skin(wall), LINE)
    m = cracks()
    M.add("Cracks", m, "dark", np.zeros((len(m.vertices), 2)), pot_skin(m), 0)
    m = rim()
    M.add("Pot", m, "pot", pot_uv(m), pot_skin(m), LINE, angle=50)
    m = soil_top()
    M.add("Pot", m, "soil", m.vertices[:, [0, 2]] * 0.5 + 0.5, pot_skin(m), 0, angle=25)
    whole = ring_wall(grid, np.zeros(len(grid)), np.full(len(grid), RIM_Y), True)
    M.add("PotWhole", whole, "pot", pot_uv(whole), pot_skin(whole), LINE)
    floor = trimesh.creation.cylinder(radius=R_BOTTOM, height=0.08, sections=36)
    floor.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))
    floor.apply_translation((0, 0.05, 0))
    M.add("PotWhole", floor, "pot", pot_uv(floor), pot_skin(floor))
    centres = []
    for k in range(SHARDS):
        a0, a1 = a[2 * k], a[(2 * k + 2) % len(a)] + (2 * math.pi if k == SHARDS - 1 else 0)
        ang = np.unique(np.r_[np.linspace(a0, a1, 4), a[2 * k + 1]])
        m = ring_wall(ang, np.zeros(len(ang)), break_at(ang), False)
        c = m.vertices.mean(0)
        centres.append(c)
        M.bone(f"Shard{k + 1}", at(c))
        M.add("Shards", m, "pot", pot_uv(m), M.rigid(f"Shard{k + 1}", len(m.vertices)), LINE)
    for k in range(FLOORS):
        q = np.linspace(k, k + 1, 6) * 2 * math.pi / FLOORS + 0.4
        r = R_BOTTOM - WALL
        slab = kit.flat_shape([(math.sin(a) * r, -math.cos(a) * r) for a in q] + [(0.05, -0.04)], 0.08)
        slab.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))
        slab.apply_translation((0, 0.05, 0))
        c = slab.vertices.mean(0)
        centres.append(c)
        name = f"Shard{SHARDS + k + 1}"
        M.bone(name, at(c))
        M.add("Shards", slab, "pot", pot_uv(slab), M.rigid(name, len(slab.vertices)), LINE)
    pick = np.random.default_rng(21)
    for k in range(CRUMBS):
        q, r = 2 * math.pi * k / CRUMBS, 0.12 + 0.3 * pick.random()
        c = np.array([math.sin(q) * r, 0.2 + 0.2 * pick.random(), -math.cos(q) * r])
        size = 0.05 + 0.06 * pick.random()
        m = trimesh.creation.icosphere(subdivisions=1, radius=size)
        m.vertices *= 1 + 0.25 * rough(len(m.vertices), 40 + k)[:, None]
        m.apply_translation(c)
        name = f"Shard{SHARDS + FLOORS + k + 1}"
        centres.append(c)
        M.bone(name, at(c))
        M.add("Shards", m, "soil", np.full((len(m.vertices), 2), 0.3 + 0.03 * k), M.rigid(name, len(m.vertices)), 0.012, angle=20)

    extras = {
        "size": {"soilY": SOIL_Y, "potHeight": POT_H, "neckLength": NECK_LEN, "legLength": LEG_LEN,
                 "legAt": [LEG_X, LEG_Y, 0], "leafLength": LEAF_LEN, "tongueLength": TONGUE_LEN},
        "count": {"neck": NECK_N, "leg": LEG_N, "leaf": LEAF_N, "tongue": TONGUE_N, "petal": PETALS,
                  "shard": SHARDS, "floor": FLOORS, "crumb": CRUMBS},
        "head": {"jawHinge": JAW_HINGE.tolist(), "eye": EYE_AT.tolist(), "eyeLook": {k: LOOK[k] for k in ("name", "tilt", "wide") if k in LOOK},
                 "tongueAt": [0, -0.06, -0.45]},
        "rest": {n: np.round(m, 5).T.reshape(-1).tolist() for n, m in M.bones},
        "shards": [np.round(c, 4).tolist() for c in centres],
    }
    return M, extras


if __name__ == "__main__":
    model, extras = build()
    info = model.export(sys.argv[1], extras)
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
