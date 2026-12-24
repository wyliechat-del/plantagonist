"""Rough options for the Deciduodocus, the level 7 tree (Wylie's brief and
sketch, 2026-12-24; models/plants/art/tree-sketch-1.png). Still figures to
choose a design from: the moving model is built once one is chosen.

Wylie: majestic and terrifying, a decaying dragon atrophied into a tree. The
level 6 plant's head swung up and its tail swung in against its legs; its
roots grew and its ribs opened into the main branches, with clumps of green
and dark green leaves. The glowing egg is still in its chest, and veins of
light follow the cracks up to its glowing eyes, now wise. The jaws are shut
and grown into the bark, a few old teeth showing. Its crown of branches and a
few leaves mark the top. Vines wrap the upper legs and the branches. The
petals fell like a skirt, autumn leaves on the ground round it. Fruit of all
kinds falls from it.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs
with PRE=tree-option COLS=2 VIEWS=front7,shut7,face7,back7 (lean7 for option 2's face):
  python3 scripts/models/tree_options.py OUT_DIR
Writes option<N>-shut.glb. Front is -Z, y 0 the ground; 18 units are the 60
studs it stands tall.
"""
import glob
import math
import os
import re
import sys

import numpy as np
import trimesh
from trimesh.transformations import rotation_matrix

import build_seedling as S
import shrubosaurus_options as H
import snaposaurus_options as O
from budteryx_options import along, curve, rad, sheet, unit
from saplodocus_options import repaint, ringed, spike, tube
from skin_kit import Atlas, Model, blob, mix

UP = np.array([0, 1.0, 0])
FRUIT_CONFIG = "src/shared/Config/FruitModels.luau"

# feet, hips, waist, chest, neck: places up the middle of the tree (x, y, z,
# half width). ribs: one row per pair of main branches: (height on the chest
# 0 to 1, degrees up at the root, degrees up at the tip, degrees to the front,
# length, thickness, clump size).
BASE = dict(O.OPTIONS[9], skull3=dict(O.OPTIONS[9]["skull3"], jag=.27), gape=3, branch=1.35, wood=(.80, .76, .76), grey=.25, tail=1, beard=0)
OPTIONS = {
    # Closest to the sketch: a straight trunk, its ribs fanned out evenly.
    1: dict(BASE, foot=2.0, leg=.98, hips=(0, 4.9, 0, 1.55), waist=(0, 6.3, .05, 1.22), chest=(0, 8.9, .10, 1.62), neck=(0, 11.3, -.05, .92), head=(0, 13.25, -.50), tilt=36, size=1.62, egg=.98,
            ribs=[(.05, 14, 30, 12, 5.6, .40, 1.45), (.34, 30, 44, -22, 5.9, .40, 1.45), (.62, 44, 58, 14, 5.2, .36, 1.25), (.92, 60, 72, -18, 4.6, .32, 1.10)], leaves=1.0),
    # The dragon: it still coils, and its neck leans out over whoever stands
    # below; its ribs sweep up and back like wings.
    2: dict(BASE, foot=2.3, leg=.90, hips=(-.75, 4.4, .95, 1.40), waist=(.55, 6.1, 1.00, 1.00), chest=(.95, 8.6, .25, 1.42), neck=(-.55, 11.5, -.55, .80), head=(-1.15, 12.75, -2.55), tilt=16, size=1.90, egg=.95, coil=True, branch=1.55,
            ribs=[(.10, -8, 70, -6, 6.6, .40, 1.05), (.36, 14, 84, -30, 8.0, .42, 1.15), (.62, 34, 88, -42, 8.2, .36, 1.05), (.90, 54, 92, -46, 6.8, .30, .90)], leaves=.8),
    # The elder: broad and very old, its face sunk in the trunk, a wide low
    # canopy and a beard of roots and vines.
    3: dict(BASE, foot=3.1, leg=1.50, hips=(0, 3.8, 0, 2.35), waist=(0, 5.2, 0, 2.20), chest=(0, 7.5, .15, 2.55), neck=(0, 10.7, .30, 1.95), head=(0, 13.05, -.95), tilt=44, size=2.15, egg=1.10, beard=11, branch=.95,
            ribs=[(.20, 16, 6, 24, 7.4, .60, 1.90), (.44, 30, 12, -24, 8.2, .58, 2.0), (.70, 46, 24, 20, 6.6, .52, 1.80), (.95, 62, 40, -20, 5.6, .44, 1.70)], leaves=1.2),
    # The gaunt king: tall and starved, on two thin legs, its ribs still a cage
    # of claws round the egg, bare branches and a high crown.
    4: dict(BASE, foot=2.1, leg=.62, hips=(0, 6.2, 0, 1.05), waist=(0, 7.7, .15, .58), chest=(0, 9.9, .55, .95), neck=(0, 12.4, .10, .52), head=(0, 13.9, -.60), tilt=30, size=1.50, egg=1.10, branch=1.85, cage=True, fork=False,
            ribs=[(.05, -16, 66, 16, 4.6, .24, .66), (.24, 0, 76, -6, 5.5, .25, .74), (.46, 10, 82, -10, 6.2, .26, .80), (.70, 28, 84, -24, 5.8, .24, .75), (.95, 50, 88, -30, 5.0, .21, .70)], leaves=.8),
}


def fruits():
    """The game's fruit models: name to [(mesh, sRGB colour)]."""
    names = sorted(set(re.findall(r'model = "(\w+)"', open(FRUIT_CONFIG).read())))
    out = {}
    for name in names:
        for path in glob.glob(f"models/creatures/{name.removesuffix('Special')}.glb"):
            parts = []
            for g in trimesh.load(path).geometry.values():
                c = np.array(g.visual.material.baseColorFactor[:3]) / 255
                parts.append((g, tuple(np.round(np.where(c < .0031, c * 12.92, 1.055 * c ** (1 / 2.4) - .055) * 255).astype(int))))
            out[name] = parts
    return out


def paint(atlas, o, colours):
    O.paint(atlas, o)
    n = atlas.img.shape[0] // 4
    x, y = atlas.at["leaf"]
    leaf = atlas.img[y * n:y * n + n, x * n:x * n + n].astype(float)
    leaf[:] = np.clip(leaf * (.72, .90, .70), 0, 255)
    atlas.img[y * n:y * n + n, x * n:x * n + n] = leaf
    x, y = atlas.at["skin"]
    atlas.img[y * n:y * n + n, x * n:x * n + n] = np.clip(leaf * (.42, .56, .62), 0, 255)
    # The fruit's colours, side by side.
    table = np.array(colours, float).T
    repaint(atlas, "chin", lambda u, v: table[:, np.clip((u * len(colours)).astype(int), 0, len(colours) - 1)])
    # The dark hollow the egg sits in.
    repaint(atlas, "soil", lambda u, v: np.array(mix((18, 8, 6), (92, 44, 20), v)))
    # Bark: long grain up the trunk, pale ridges and dark cracks.

    def bark(u, v):
        grain = np.sin(v * 44 + np.sin(u * 25) * 1.5) * .5 + np.sin(v * 21 + np.sin(u * 13 + 2) * 2.2) * .5
        c = np.array(mix((74, 50, 36), (142, 104, 72), np.clip(.52 + grain * .5, 0, 1)))
        return np.where(grain < -.70, c * .55, c)

    repaint(atlas, "pot", bark)


def leaf_shapes(rng):
    """A few bent leaves lying along +Y from the origin, their tops to +Z."""
    out = []
    for i in range(5):
        long, bend = rng.uniform(.85, 1.15), rng.uniform(.10, .32)
        m, share, side = along([(0, 0, 0), (0, long * .4, bend * .5), (0, long * .75, bend * .35), (0, long, -bend * .4)], [(0, .05), (.25, .22), (.5, .27), (.8, .15), (1, .01)], [(0, .03), (1, .012)], (1, 0, 0), .30, sections=6, count=7)
        out.append((m, np.c_[share, side * .5 + .5]))
    return out


def build(number, path):
    o = OPTIONS[number]
    kinds = fruits()
    colours = sorted({c for parts in kinds.values() for _, c in parts})
    atlas = Atlas()
    paint(atlas, o, colours)
    M = Model(atlas)
    M.bone("Pot", np.eye(4))
    rng = np.random.default_rng(number + 70)
    glow = []

    def add(name, m, cell, uv, line=S.LINE, angle=60, face=None, move=None):
        m = m.copy()
        if move is not None:
            m.apply_transform(move)
            m.fix_normals()
        M.add(name, m, cell, uv, M.rigid("Pot", len(m.vertices)), line, angle=angle, face=face)

    def vine(points, r, cell, line=.03, **more):
        keys = r if isinstance(r, list) else [(0, r * .35), (.08, r), (.9, r), (1, r * .3)]
        m, uv, mid = tube(points, keys, **more)
        # The grain keeps its size on long pieces.
        long = np.linalg.norm(np.diff(mid, axis=0), axis=1).sum()
        u = uv[:, 0] * max(long / 5, 1)
        add("Plant", m, cell, np.c_[np.abs((u + 1) % 2 - 1), uv[:, 1]], line=line, angle=80)
        return mid

    hips, waist, chest, neck = (np.array(o[k][:3], float) for k in ("hips", "waist", "chest", "neck"))
    head_at = np.array(o["head"], float)
    wide = {k: o[k][3] for k in ("hips", "waist", "chest", "neck")}

    # ---- The trunk: one skin over legs, tail, chest and neck ----
    parts = []

    def limb(points, keys, count=16):
        line = curve(points, count)[0]
        r = np.interp(np.linspace(0, 1, count), *zip(*keys))
        parts.extend((line[i], line[i + 1], r[i], r[i + 1]) for i in range(count - 1))
        return line

    g = o["leg"]
    size = o["size"]
    body = limb([hips - UP * .3, waist, chest, (chest + neck) / 2 + (0, .35, 0), neck, head_at - UP * size * .30 + (0, 0, .55)],
                [(0, wide["hips"] * .72), (.22, wide["waist"] * .86), (.45, wide["chest"] * .90), (.66, wide["chest"] * .78), (.86, wide["neck"]), (1, wide["neck"] * 1.02)], 26)
    legs, feet = {}, {}
    for s in (1, -1):
        foot = np.array([s * o["foot"], 0, -.25 - .35 * s])
        knee = np.array([s * (o["foot"] * .56), hips[1] * .50, .30 + .30 * s])
        legs[s] = limb([hips + (s * wide["hips"] * .46, .25, 0), knee, foot + UP * .35 - (s * .25, 0, 0)], [(0, g * 1.12), (.35, g * .98), (.62, g * .72), (1, g * .80)])
        feet[s] = foot
    # Roots: forked, creeping out over the ground.
    roots = []
    for s in (1, -1):
        for j, (a, long) in enumerate(((-62, 2.0), (-28, 2.9), (8, 3.3), (44, 2.7), (92, 2.6), (140, 2.5))):
            a = rad(a * s + rng.uniform(-7, 7))
            go = np.array([math.sin(a), 0, -math.cos(a)])
            over = np.array([go[2], 0, -go[0]])
            long = long * g ** .45 * rng.uniform(.9, 1.1)
            b = .22 * (1 if j % 2 else -1)
            path_ = [feet[s] + UP * 1.35 - go * .10, feet[s] + go * .75 + UP * .74, feet[s] + go * long * .55 + over * b + UP * .30, feet[s] + go * long * .82 - over * b * .5 + UP * .13, feet[s] + go * long - UP * .08]
            limb(path_, [(0, .44 * g), (.35, .36 * g), (.7, .20 * g), (1, .03)], 10)
            mid = curve(path_, 30)[0]
            for k, sign, far in ((15, 1, .42), (21, -1, .30)):
                split = unit(go + over * .85 * sign)
                p = mid[k]
                limb([p, p + split * far * long * .5 + UP * .02, (p + split * far * long) * (1, 0, 1) - UP * .05], [(0, .19 * g), (1, .02)], 6)
            roots.append(mid)
    # The tail comes down behind and swings in against the legs.
    if o.get("coil"):
        turns = np.linspace(0, 1, 15)
        tail = [hips + (0, .5, .9)] + [np.array([0, 0, .15]) + (math.sin(1.0 + t * 7.4) * (2.05 + .5 * t), hips[1] * (1 - t) * .86 + .32, math.cos(1.0 + t * 7.4) * (1.85 + .5 * t)) for t in turns]
        keys = [(0, .62), (.5, .42), (1, .05)]
    else:
        tail = [hips + (0, .6, .70), np.array([.30, hips[1] * .70, 1.05]), np.array([-1.9, 2.0, 1.1]), np.array([-2.5, 1.55, -.7]), np.array([-1.2, 1.25, -2.0]), np.array([.7, 1.0, -2.35]), np.array([2.3, .95, -2.3]), np.array([3.1, 1.45, -2.0])]
        keys = [(0, .70), (.35, .56), (.7, .30), (1, .03)]
    if not o.get("coil"):
        limb(tail[:3], [(0, .74), (.6, .60), (1, .46)], 14)
    # Stubs where the branches leave.
    ribs = []
    up_chest = lambda t: waist + (chest - waist) * (.35 + .65 * t) if t < .5 else chest + (neck - chest) * (t - .5) * 1.15
    for i, (t, a0, a1, front, long, thick, clump) in enumerate(o["ribs"]):
        for s in (1, -1):
            long_ = long * rng.uniform(.93, 1.07)
            a0_, a1_ = a0 + rng.uniform(-4, 4), a1 + rng.uniform(-5, 5)
            turn = rad(front + rng.uniform(-6, 6))
            p = up_chest(t) + np.array([s * wide["chest"] * .35, 0, .25])
            line = [p]
            steps = 8
            for k in range(steps):
                q = (k + .5) / steps
                a = rad(a0_ + (a1_ - a0_) * q ** 1.1)
                # Like a rib it bows forward first, then opens out.
                f = turn + (rad(26) * (1 - q * 2.2) if not o.get("cage") else rad(50) * (1 - q * 2.4))
                line.append(line[-1] + np.array([s * math.cos(a) * math.cos(f), math.sin(a), -math.cos(a) * math.sin(f)]) * long_ / steps + (0, .05 * math.sin(k * 2 + i), 0))
            ribs.append((s, np.array(line), thick, clump, long_))
            limb(line[:4], [(0, thick * 1.55), (1, thick * 1.02)], 7)

    def field(x, y, z, near=None):
        d = None
        for a, b, r0, r1 in parts:
            e = O.segment(x, y, z, a, b, r0, r1)
            d = e if d is None else S.join(d, e, .30)
        a = np.arctan2(x, -z)
        # Long grooves up the trunk, that wander.
        groove = np.sin(a * 9 + np.sin(y * .9) * 1.3 + np.sin(y * 2.3 + a * 2) * .5) * .5 + np.sin(a * 17 + y * .7 + np.sin(y * 1.7) * 1.2) * .3
        d = d + .085 * groove * np.clip(y / 1.5, .25, 1)
        # The hollow the egg sits in.
        c = egg
        hollow = S.ellipsoid(x, y, z, tuple(c + (0, .02, -.10)), (o["egg"] * .86, o["egg"] * 1.16, o["egg"] * 1.0))
        return S.meet(d, -hollow, .14)

    centre = lambda q: np.array([np.interp(q, np.linspace(0, 1, len(body)), body[:, i]) for i in range(3)])
    c = chest + (0, -.10, 0)
    egg = c + np.array([0, -.35, -wide["chest"] * .90 + .30])
    lo = np.array([-6.6, -.25, -5.6]) * (1, 1, 1)
    hi = np.array([6.6, head_at[1] + .6, 5.2])
    trunk = blob(field, lo, hi, .085, 60000)
    x, y, z = trunk.vertices.T
    # The keyline and shading come from the grooves; keep only what is
    # above the ground.
    a = np.arctan2(x, -z)
    zig = lambda t: np.abs((t + 1) % 2 - 1)
    inside = S.ellipsoid(x, y, z, tuple(egg + (0, .02, -.10)), (o["egg"] * .86, o["egg"] * 1.16, o["egg"] * 1.0)) < .07
    faces = np.asarray(trunk.faces)
    dark = inside[faces].all(1)
    for pick, cell, uv in ((~dark, "pot", np.c_[zig(y * .22), zig(a * 1.6 + .15 * np.sin(y))]), (dark, "soil", np.c_[x * 0 + .5, np.clip((z - egg[2]) * -.8 + .45, 0, 1)])):
        m = trimesh.Trimesh(trunk.vertices, faces[pick], process=False)
        used = np.unique(m.faces)
        m = trimesh.Trimesh(trunk.vertices[used], np.searchsorted(used, m.faces), process=False)
        add("Plant", m, cell, uv[used], line=.035 if cell == "pot" else 0, angle=50)

    def skin(q, way, over=.0):
        """Where a line from the middle of the trunk comes out of it."""
        start, way = np.array(q, float), unit(np.array(way, float))
        t = np.linspace(0, 4.5, 260)[:, None]
        p = start + way * t
        out = np.nonzero(field(*p.T) > 0)[0]
        return p[out[0]] + way * over if len(out) else p[-1]

    # ---- The tail's leaf spines ----
    mid = vine(tail, keys, "pot", sections=12, count=110)
    for i in range(16, 104, 7 if o.get("coil") else 6):
        t = unit(mid[i + 1] - mid[i - 1])
        away = unit((mid[i] - (hips[0], mid[i][1], .1)) + UP * .7)
        away = unit(away - t * (away @ t))
        r = float(np.interp(i / 109, *zip(*keys)))
        long = .50 + 1.0 * r
        base = mid[i] + away * r * .7
        m, share, side = along([base, base + away * long * .5 + t * long * .20, base + away * long + t * long * .55], [(0, .10), (.4, .24 * long), (1, .01)], [(0, .04), (1, .012)], np.cross(away, t), .15)
        add("Plant", m, "leaf", np.c_[share, side * .5 + .5], line=.02)

    # ---- The egg, still in its chest ----
    m = trimesh.creation.uv_sphere(radius=1, count=[34, 48])
    m.merge_vertices()
    x, y, z = m.vertices.T
    lobes = 1 + .06 * np.sin(np.arctan2(x, z) * 5 + y * 2)
    e = o["egg"]
    m.vertices = np.c_[x * .62 * lobes * (1 - .14 * y), y * .86, z * .62 * lobes * (1 - .14 * y)] * e + egg
    add("Glow", m, "dark", np.c_[np.arctan2(x, z) / 6.28 + .5, y * .5 + .5], line=.03)
    glow.append([*(egg + (0, 0, -.5)), 2.6 * e])
    # Bark grips its edge, like the setting of a stone.
    for i in range(9):
        b = 2 * math.pi * (i + .5) / 9
        rim = np.array([math.sin(b) * e * .86, math.cos(b) * e * 1.14, 0])
        far = egg + rim * 1.55
        a_ = skin(far * (1, 1, 0) + (0, 0, chest[2]), (0, 0, -1), .02)
        b_ = skin((egg + rim * 1.12) * (1, 1, 0) + (0, 0, chest[2]), (0, 0, -1), .10)
        c_ = egg + rim * .62 + (0, 0, -.60 * e)
        vine([a_, b_, c_], [(0, .05), (.45, .17), (1, .03)], "pot", sections=8, line=.022)

    # ---- The head, grown into the neck ----
    look = rotation_matrix(rad(-o["tilt"]), (1, 0, 0)) @ np.diag([size, size, size, 1.0])
    look[:3, 3] = head_at
    twigs = O.put_skull(add, vine, o, look, o["gape"], number, glow)
    # Heavy lids, so it looks old and wise and not just angry.
    k = O.SKULLS[number][0]
    for s in (1, -1):
        m = trimesh.creation.uv_sphere(radius=.150, count=[16, 24])
        m.merge_vertices()
        v = m.vertices.copy()
        v[:, 1] = np.maximum(v[:, 1], .072 + .0022 * max(o["tilt"] - 20, 0) - .22 * s * v[:, 0])
        m.vertices = v * (1.12, .95, 1.05) + k.socket * (s, 1, 1) + (-.02 * s, -.02, -.03)
        add("Plant", m, "lid", np.c_[v[:, 0] * 2 + .5, np.full(len(v), .17)], line=.012, move=look)
    glow[-1][3] *= 1.15
    glow[-2][3] *= 1.15
    to = lambda p: (look @ np.r_[np.array(p, float), 1])[:3]
    long, half = o["skull3"]["long"], o["skull3"]["wide"]
    # Bark that climbed over the jaw and the cheeks, and holds it shut.
    for s in (1, -1):
        for x_, z0, z1, r in ((.62, -.10, -.55, .20), (.80, -.35, -1.05, .17), (.62, -.85, -1.55, .15), (.36, -1.35, -1.95, .13)):
            top = to((s * x_ * half * 1.42, .10 - .1 * x_, z1 * .92))
            low = to((s * x_ * half * 1.36, -.42, z0))
            start = skin(np.array([neck[0], min(low[1] - .75, neck[1] + .4), neck[2]]), (s * (.45 + x_), 0, -1.05 - z0 * -.35), -.06)
            vine([start, (start + low) / 2 + (s * .12, 0, -.10), low, top], [(0, r * size * .85), (.6, r * size * .62), (1, .015)], "pot", sections=9, line=.024)
    # Its throat: strands of the neck run up under the jaw.
    for k in range(7):
        b = (k - 3) / 3
        start = skin(neck - UP * .7, (b * 1.1, 0, -1), -.10)
        vine([start, skin(neck + UP * .3, (b * .95, 0, -1), .04), to((b * half * .80, -.44, -.55 - .55 * (1 - abs(b)))), to((b * half * .70, -.30, -.95 - .75 * (1 - abs(b))))], [(0, .10), (.4, .19), (1, .05)], "pot", sections=8, line=.022)

    # ---- Veins of light from the egg up the cracks to the eyes ----
    eyes = [np.array(p[:3]) for p in glow[-2:]]
    chest_front = lambda h, x_, over: skin(np.array([np.interp(h, body[:, 1], body[:, 0]) + x_ * .4, h, np.interp(h, body[:, 1], body[:, 2])]), (x_, 0, -1), over)

    def vein(points, r, name="Glow"):
        m, uv, line = tube(points, [(0, r), (.6, r * .8), (1, r * .35)], sections=6, smooth=False)
        add(name, m, "dark", np.full((len(m.vertices), 2), (.1356, .5)), line=0)
        return line

    top_egg, jaw_low = egg[1] + e * .95, to((0, -.4, -1.2))[1]
    for s in (1, -1):
        for lane, r in ((.16, .055), (.46, .042)):
            hs = np.linspace(top_egg, max(jaw_low, top_egg + .7), 13)
            path_ = []
            for i, h in enumerate(hs):
                w = lane * (.8 + 1.1 * i / 12) + .10 * (1 if i % 2 else -1) * rng.uniform(.5, 1.2)
                path_.append(chest_front(h, s * w, .035))
            path_[0] = egg + (s * lane * .7, e * .80, -.42 * e)
            # Over the cheek to the eye.
            k = O.SKULLS[number][0]
            for z_, x_, y_ in ((-2.10, .9, -.35), (-1.95, .8, .30), (-1.70, 1.0, .55), (-1.45, .75, .60), (-1.22, .95, .50)):
                go = np.array([s * x_ * (1 if lane < .3 else 1.9), y_, 0])
                path_.append(to(k.surface((0, .02, z_), go) + unit(go) * .012))
            path_.append(eyes[0 if s > 0 else 1] + (0, 0, .12))
            line = vein(path_, r)
            # Forks that die out in the bark.
            for i in (3, 6, 9):
                p = line[i]
                h, w = hs[i], s * lane * 2.1
                fork = [p] + [chest_front(h + .22 * j, w + s * (.16 * j + .05 * (-1) ** j), .03) for j in (1, 2, 3)]
                vein(fork, r * .62)
        # Down into the trunk as well, fainter.
        hs = np.linspace(egg[1] - e * .95, hips[1] - .2, 9)
        vein([chest_front(h, s * (.22 + .10 * i % .3) + s * .07 * (-1) ** i, .03) for i, h in enumerate(hs)], .040)

    # ---- Branches, their forks, vines and clumps of leaves ----
    shapes = leaf_shapes(rng)

    def clump(at, r, much=1.0):
        """Leaves on a ball, light on top and dark below and inside."""
        at = np.array(at, float)
        m = trimesh.creation.icosphere(subdivisions=2, radius=r * .74)
        v = np.asarray(m.vertices)
        m.vertices = v * (1.12, .80, 1.12) * (1 + .14 * np.sin(v @ (3.1, 2.3, 4.2) / r * 1.6 + at[0]))[:, None] + at
        add("Plant", m, "skin", np.c_[v[:, 0] * 0 + .8, v[:, 1] * 0 + .35], line=0)
        n = int(62 * much * r ** .9)
        light, deep = [], []
        for i in range(n):
            # Evenly over the ball.
            h = 1 - 2 * (i + .5) / n
            b = i * 2.39996 + rng.uniform(-.3, .3)
            q = math.sqrt(1 - h * h)
            way = np.array([q * math.cos(b), h, q * math.sin(b)])
            flat = unit(way * (1, .30, 1) + rng.normal(0, .28, 3) + (0, -.12, 0))
            normal = unit(way + UP * .35)
            flat = unit(flat - normal * (flat @ normal) * .72)
            side = unit(np.cross(flat, normal))
            m, uv = shapes[i % len(shapes)]
            k = rng.uniform(.62, .92) * r ** .4
            place = np.eye(4)
            place[:3, 0], place[:3, 1], place[:3, 2] = side * k, flat * k, np.cross(side, flat) * k
            place[:3, 3] = at + way * r * (.95, .70, .95) * rng.uniform(.62, .86)
            (deep if h < -.05 or rng.random() < .30 else light).append((place, m, uv))
        for cell, group in (("leaf", light), ("skin", deep)):
            if group:
                all_ = trimesh.util.concatenate([m.copy().apply_transform(p) for p, m, _ in group])
                add("Plant", all_, cell, np.vstack([uv for *_, uv in group]), line=.022, angle=70)

    def wrap(line, keys, s0, s1, turns, r, start, cell="petal"):
        q = np.linspace(0, 1, 20)
        hug = [(a_, float(np.interp(a_, *zip(*keys))) * 1.02) for a_ in q]
        vine(ringed(line, hug, hug, (0, .3, 1), s0, s1, turns, r, start=start), r, cell, sections=7, line=.02)

    tips = []
    for n_, (s, line, thick, big, long_) in enumerate(ribs):
        keys = [(0, thick * 1.25), (.30, thick), (.65, thick * .66), (1, thick * .24)]
        mid = vine(line, keys, "pot", sections=12, count=70)
        wrap(line, keys, .24, .80, (2.4 + n_ % 3 * .4) * (1 if n_ % 2 else -1), .075, n_ * 1.3)
        if n_ % 2 == 0:
            wrap(line, keys, .30, .66, 1.7, .055, n_ * 1.3 + 2.5)
        clump(mid[-1], big, o["leaves"])
        tips.append((mid[-1], big))
        for j, (where, turn, far) in enumerate(((.52, 1, .40), (.72, -1, .30))):
            i = int(where * 69)
            t = unit(mid[i + 1] - mid[i - 1])
            side = unit(np.cross(t, (0, .25, 1)) * turn * s + np.array([0, .25, (.65 if (j + n_ // 2) % 2 else -.65)]))
            p = mid[i]
            end = p + unit(t * .75 + side * .85) * long_ * far
            r = float(np.interp(where, *zip(*keys)))
            vine([p, p + (end - p) * .5 + t * .16 + UP * -.04, end], [(0, r * .78), (.6, r * .45), (1, r * .22)], "pot", sections=9)
            if o.get("fork", True):
                clump(end, big * (.80, .68)[j], o["leaves"])
            else:
                # Bare twigs, with a few last leaves.
                for w in (-1, 1):
                    q = end + unit(t + side * .4 + np.array([w * .55, .35, w * .25])) * long_ * .16
                    vine([p + (end - p) * .7, end, q], [(0, r * .36), (1, .015)], "pot", sections=7)
                clump(end, .30, .8)
            tips.append((end, big * .7))
    # Its old crown marks the top, with a few leaves.
    ends = twigs.reshape(-1, 6, 3)[:, -1]
    for i, p in enumerate(ends[np.argsort(-ends[:, 1])][:16]):
        if i % 2 == 0:
            clump(p, .34 + .10 * (i % 3), .9)

    # ---- Vines round the upper legs and the trunk ----
    def trunk_vine(start, turns, y0, y1, r, cell="petal"):
        path_ = []
        for q in np.linspace(0, 1, int(abs(turns) * 22)):
            y = y0 + (y1 - y0) * q
            a = start + turns * 2 * math.pi * q
            mid = np.array([np.interp(y, body[:, 1], body[:, i]) for i in (0, 2)])
            path_.append(skin((mid[0], y, mid[1]), (math.sin(a), 0, -math.cos(a)), r * .55))
        # Smoothed, so it spans the grooves like a rope.
        p = np.array(path_)
        for _ in range(2):
            p[1:-1] = (p[:-2] + p[1:-1] * 2 + p[2:]) / 4
        vine(p, r, cell, sections=8, line=.024, count=160)

    for s in (1, -1):
        # The legs' own, where they stand apart.
        keys = [(0, g * 1.15), (.35, g * 1.06), (.62, g * .80), (1, g * .9)]
        for start, turns, r in ((0, 1.5, .10), (2.6, -1.3, .085)):
            wrap(legs[s], keys, .22, .74, turns * s, r, start)
    top = egg[1] - e * 1.25
    low = hips[1] * .42
    for start, turns, y0, y1, r in ((.4, 1.9, low, top, .150), (2.6, 1.7, low * 1.15, top - .5, .125), (4.4, -1.6, low * 1.05, top - .2, .110), (1.6, -1.2, low * 1.5, top, .085)):
        trunk_vine(start, turns, y0, y1, r)
    # A beard of roots and vines under the jaw and off the lowest branches.
    for i in range(o["beard"]):
        b = (i - (o["beard"] - 1) / 2) / ((o["beard"] - 1) / 2)
        if abs(b) < .3:
            # The egg stays in sight.
            continue
        p = to((b * half * .95, -.34, -long * (.93 - .55 * abs(b) ** 1.5)))
        far = 3.4 * (1.2 - .45 * abs(b)) * rng.uniform(.85, 1.1)
        out = np.sign(b) * 1.1 + b * .5
        vine([p + UP * .15, p + (out * .25, -far * .35, -.22), p + (out * .55, -far * .72, -.05), p + (out * .50, -far, -.20)], [(0, .17), (.5, .12), (1, .01)], "petal" if i % 3 == 1 else "pot", sections=8, line=.022)
    if o["beard"]:
        # Vines hang from the lowest branches too.
        for s_, line, thick, big, long_ in ribs[:4]:
            mid = curve(line, 40)[0]
            for i in (15, 21, 27):
                p, far = mid[i], rng.uniform(1.4, 2.8)
                vine([p, p + (.10, -far * .4, .05), p + (-.10, -far * .75, -.05), p + (.05, -far, 0)], [(0, .075), (.6, .055), (1, .01)], "petal", sections=7, line=.018)
    # Leaf fins still run down the back of its neck.
    for i, y in enumerate(np.linspace(hips[1] + .6, neck[1] + .5, 9)):
        mid = np.array([np.interp(y, body[:, 1], body[:, j]) for j in (0, 1, 2)])
        base = skin(mid, (0, 0, 1), -.12)
        far = 1.15 - .05 * i
        m, share, side = along([base, base + (0, .35, .45 * far), base + (0, 1.05, .80 * far)], [(0, .12), (.45, .34), (1, .01)], [(0, .05), (1, .014)], (1, 0, 0), .15)
        add("Plant", m, "leaf", np.c_[share, side * .5 + .5], line=.022)

    # ---- The petals, a skirt of autumn leaves on the ground ----
    lean = [(0, -56), (.20, -38), (.42, -8), (.7, 3), (.9, -6), (1, -14)]
    for i in range(22):
        ring = (0, 1, 2)[i % 3]
        angle = i * 360 / 22 + rng.uniform(-7, 7)
        long, half_ = (3.0, 2.7, 2.4)[ring] * rng.uniform(.9, 1.1), rng.uniform(.80, 1.02)
        out = (1.7, 3.0, 4.2)[ring] * (o["foot"] / 2) ** .5
        keys = lean if ring == 0 else [(0, 6), (.4, 1), (1, rng.uniform(-3, 8))]
        P_ = H.skirt(angle, long, half_, keys, 0, out + rng.uniform(-.2, .2), ragged=i % 2)
        P_[..., 1] += (.10 + .05 * (i % 4)) - P_[4:, :, 1].min()
        m, uv, first = sheet(P_, .03)
        x_ = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        up_ = np.asarray(m.vertex_normals)[:, 1] > 0
        add("Plant", m, "leg" if i % 2 else "bud", np.c_[np.where(up_, x_, .5 + x_), uv[:, 0] * .94], line=.022, angle=55)
    for i in range(70):
        # Smaller ones, blown further out, and a few still in the air.
        b, far = rng.uniform(0, 6.28), rng.uniform(3.4, 8.2)
        falling = i > 57
        at = np.array([math.sin(b) * far, .05 if not falling else rng.uniform(1.5, 8), math.cos(b) * far])
        if falling and at[2] < 0 and abs(at[0]) < 2.6:
            continue
        m, uv = shapes[i % 5]
        k = rng.uniform(.45, .75)
        tip = rotation_matrix(rng.uniform(0, 6.28), UP) @ rotation_matrix(-math.pi / 2 + (rng.uniform(-.9, .9) if falling else rng.uniform(-.10, .10)), (1, 0, 0)) @ np.diag([k * 1.5, k, k, 1])
        tip[:3, 3] = at
        add("Plant", m, ("bud", "leg")[i % 2], np.c_[uv[:, 1] * .5, uv[:, 0] * .8], line=.018, move=tip)

    # ---- Fruit of every kind falls all round ----
    names = sorted(kinds)
    spots = []
    order = rng.permutation(len(tips))
    for i in range(16):
        name = names[(i * 5 + number) % len(names)]
        tip, big = tips[order[i % len(tips)]]
        lying = i % 3 == 2
        for _ in range(30):
            p = tip * (1.08, 0, 1.08) + np.array([rng.uniform(-1.2, 1.2), 0, rng.uniform(-1.2, 1.2)])
            p[1] = .0 if lying else rng.uniform(1.2, max(tip[1] - big - 1.6, 1.6))
            if lying:
                p = p * 1.05
            if (abs(p[0]) > 2.5 or p[2] > 1) and all(np.linalg.norm(p - q) > 1.6 for q in spots):
                break
        spots.append(p)
        k = 1.05 / 2.4
        turn = rotation_matrix(rng.uniform(-.7, .7) + math.atan2(-p[0], 14) * .5, UP) @ (rotation_matrix(rng.uniform(-.6, .6), (0, 0, 1)) if not lying else np.eye(4)) @ np.diag([k, k, k, 1])
        turn[:3, 3] = p + (UP * .12 if lying else 0)
        for m, colour in kinds[name]:
            u = (colours.index(colour) + .5) / len(colours)
            # The black parts are keylines already, seen from inside.
            m = m.copy().apply_transform(turn)
            M.add("Plant" if max(colour) > 0 else "FruitLine", m, "chin", np.full((len(m.vertices), 2), (u, .5)), M.rigid("Pot", len(m.vertices)), 0, angle=50)
    height = max(np.vstack([p[0] for p in M.meshes["Plant"]])[:, 1])
    return M.export(path, dict(glow=glow, height=float(height)))


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        info = build(number, f"{out}/option{number}-shut.glb")
        print(number, info["triangles"], "height", round(info["height"], 2), flush=True)
