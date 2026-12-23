"""Rough options for Saplodocus, the level 3 plant (Wylie's brief and
sketches, 2026-12-23; models/plants/art/saplodocus-sketch-*.png). Still
figures to choose a design from: the moving model is built once one is chosen.

Wylie: an evolution of Budteryx. The same head when shut; open, no inner mouth
but rows of small teeth inside the petals, and the top petal hangs over and
curls back into a lip. Arms like vines with fly traps for hands. The body is a
spiral of green and brown wood vines, with no pot. Brown vines wrap the tops of
the leg leaves.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs:
  python3 scripts/models/saplodocus_options.py OUT_DIR
Writes option<N>-shut.glb and option<N>-bite.glb. Front is -Z, y 0 the ground.

Option 5 is draft 2 (Wylie chose option 3, with edits): the shut petal tips
make lips (side ones bend in, top and bottom ones out), hands 1.1 times as big
and held by the middle of their backs, big leaves on the chest instead of the
fern curl, little leaves 1.1 times as big, and a yawn for the idle (a third
pose, option5-yawn.glb).

Option 6 is draft 3: all five petal tips curl back, and one hand is shut while
the other is open. build_saplodocus.py makes the moving model from it.
"""
import math
import os
import sys

import numpy as np
import trimesh
from trimesh.transformations import euler_matrix, rotation_matrix

import budteryx_options as B
import build_seedling as S
from budteryx_options import FRONT, along, curve, rad, sheet, unit
from skin_kit import Atlas, Model, mix

LOOK = dict(B.OPTIONS[5], eye=dict(B.OPTIONS[5]["eye"]))
# How far each open petal leans: (share along it, degrees from straight
# ahead; 90 is flat out, over 90 folds back). The top one hangs over and
# then curls up and back as a lip.
LIP = [(0, 70), (.2, 40), (.42, 0), (.62, -10), (.76, 60), (.88, 160), (1, 240)]
OPTIONS = {
    # Closest to the sketches.
    1: dict(top=LIP, side=[(0, 40), (.5, 82), (1, 120)], low=[(0, 40), (.5, 88), (1, 135)],
            size=1.0, half=1.0, teeth="edges", eyes_open=False, red=.30,
            neck=[(.0, .55, .10), (0, 1.5, .38), (0, 2.7, .22), (0, 3.55, -.75)], thick=1.0,
            body="basket", radius=(.86, .74, .80), hip=2.55, stance=1.0,
            hand="pod", hand_size=.62, arms=[(1, 1.0, .55, -.9), (-1, 1.05, .15, .15)], tail="leaf"),
    # Heavy head, coiled body, big jaws for hands.
    2: dict(top=[(0, 66), (.25, 40), (.55, 4), (.7, 14), (.82, 100), (1, 225)], side=[(0, 30), (.5, 62), (1, 96)], low=[(0, 30), (.5, 66), (1, 118)],
            size=1.05, half=1.34, teeth="rows", eyes_open=True, red=.55,
            neck=[(0, .55, .05), (0, 1.2, .30), (0, 1.9, .10), (0, 2.45, -.85)], thick=1.5,
            body="coil", radius=(1.02, .86, .96), hip=2.35, stance=1.25,
            hand="mouth", hand_size=.66, arms=[(1, .95, .25, -.95), (-1, .95, .05, -.75)], tail="leaf"),
    # Long neck and long tail, like the dinosaur.
    3: dict(top=LIP, side=[(0, 34), (.5, 74), (1, 128)], low=[(0, 34), (.5, 80), (1, 140)],
            size=.86, half=.95, teeth="rings", eyes_open=False, red=.42,
            neck=[(0, .45, -.35), (0, 1.35, -.62), (0, 3.0, -.45), (0, 4.35, -1.25)], thick=.95, wound=True,
            body="twist", radius=(.70, .66, 1.05), hip=2.45, stance=.95,
            hand="trap", hand_size=.60, arms=[(1, 1.2, .35, -.7), (-1, 1.2, .75, -.2)], tail="long"),
    # Gnarled wood with thorns and four hands; the lip shows when shut.
    4: dict(top=[(0, 80), (.2, 58), (.45, 20), (.6, 22), (.74, 100), (.88, 190), (1, 265)], side=[(0, 38), (.5, 78), (1, 110)], low=[(0, 38), (.5, 84), (1, 125)],
            size=1.0, half=1.10, teeth="all", eyes_open=True, red=.75, lip_shut=True,
            neck=[(0, .55, .10), (0, 1.35, .42), (0, 2.35, .30), (0, 3.0, -.75)], thick=1.15, wound=True,
            body="knot", radius=(.92, .80, .84), hip=2.6, stance=1.1, thorns=True,
            hand="trap", hand_size=.47, arms=[(1, 1.05, .95, -.65), (-1, 1.05, .80, -.35), (1, 1.0, -.15, -.95), (-1, 1.0, -.20, -.75)], tail="vine"),
}
OPTIONS[5] = dict(
    OPTIONS[3], lips=True, hand_size=.66, held="back", bib=True, sprig=1.1,
    side=[(0, 34), (.5, 74), (.72, 78), (1, 20)],
    yawn=dict(top=[(0, 58), (.3, 26), (.56, 12), (.72, 60), (.86, 150), (1, 230)], side=[(0, 36), (.3, 26), (.65, 4), (1, -30)],
              low=[(0, 46), (.4, 34), (.62, 40), (.82, 130), (1, 220)], eyes_open=True),
)
OPTIONS[6] = dict(
    OPTIONS[5], lips="all", side=[(0, 34), (.5, 74), (.70, 88), (.85, 150), (1, 230)], low=[(0, 34), (.5, 80), (.70, 95), (.85, 155), (1, 235)],
    yawn=dict(OPTIONS[5]["yawn"], side=[(0, 36), (.3, 28), (.62, 24), (.80, 110), (1, 215)]),
)
# The bud's outline when its tips make lips: they don't flare by themselves.
LIPS = dict(LOOK, floppy=False, r=[(0, .22), (.08, .52), (.22, .82), (.36, .94), (.55, .74), (.70, .43), (.80, .25), (1, .19)])


class Bud(B.Bud):
    """Budteryx's petals, shut the same way but opening as Saplodocus's."""

    def __init__(self, o):
        super().__init__(LIPS if o.get("lips") else LOOK)
        self.p = o

    def shut(self, petal, s, q):
        if self.p.get("lips") == "all" and LOOK["petals"].index(petal) > 2:
            # The side tips stay wide enough to curl.
            q = q * (1 + 1.1 * np.clip((s - .60) / .25, 0, 1))
        P = super().shut(petal, s, q)
        if self.p.get("lip_shut") and petal is LOOK["petals"][0]:
            # The tip already rolls up and back.
            f = np.clip((s - .74) / .26, 0, 1)
            a = f * rad(210)
            P = P + np.stack([0 * f, .20 * (1 - np.cos(a)) + .10 * f, .26 * f - .20 * np.sin(a)], -1)
        if self.p.get("lips"):
            i = LOOK["petals"].index(petal)
            f = np.clip((s - .76) / .24, 0, 1)
            z = P[..., 2] + 2.93 * np.maximum(s - .76, 0)       # as if it stopped there
            if i > 2 and self.p["lips"] == "all":
                a, big, way = f * rad(205), .13, 1 if i == 3 else -1
                P = np.stack([P[..., 0] + way * big * (1 - np.cos(a)), P[..., 1] * (1 + .5 * f), z - big * np.sin(a) - .06 * f], -1)
            elif i > 2:
                # The side ones tuck in between the lips.
                g = f * f * (3 - 2 * f)
                P = np.stack([P[..., 0] * (1 - .80 * g), P[..., 1] * (1 - .5 * g) - .05 * g, z - .34 * f], -1)
            else:
                a, big = f * rad(215 if i == 0 else 200), .15 if i == 0 else .13
                up = 1 if i == 0 else -1
                P = np.stack([P[..., 0] * (1 + (1.1 if i == 0 else .9) * f), P[..., 1] + up * big * (1 - np.cos(a)), z - big * np.sin(a) - .10 * f], -1)
        return P

    def spread(self, petal, s, q):
        o, i = self.p, LOOK["petals"].index(petal)
        keys = o["top"] if i == 0 else o["side"] if i > 2 else o["low"]
        # No two flop the same way.
        flop = (0, 8, -9, 10, -7)[i]
        a = rad(petal[0])
        out, side = np.array([math.cos(a), math.sin(a), 0]), np.array([-math.sin(a), math.cos(a), 0])
        t = np.linspace(0, 1, 201)
        lean = np.interp(t, *zip(*keys))
        lean = np.radians(np.convolve(np.pad(lean, 15, "edge"), np.ones(31) / 31, "valid") + flop * t)
        step = 2.15 * o["size"] * (1.42 if i == 0 else 1.05) / 200
        fwd, rise = np.cumsum(np.cos(lean)) * step, np.cumsum(np.sin(lean)) * step
        f, g = np.interp(s, t, fwd), np.interp(s, t, rise)
        w = .56 * o["half"] * np.maximum(self.outline(s), np.interp(s, [0, .25, .8, 1], [.62, .80, .86, .62] if not i else [.62, .75, .60, .42] if o.get("lips") == "all" else [.62, .75, .5, .05])) * (1.32 if i == 0 else 1)
        cup = .26 * w * q * q * np.interp(s, [0, .6, .85], [1, 1, .3])
        n = np.stack([np.interp(s, t, np.sin(lean)), np.interp(s, t, np.cos(lean))], -1)  # share ahead, share inward
        p = out * (.38 + g - cup * n[..., 1])[..., None] + side * (w * q)[..., None]
        return p + FRONT * (f - .32 + cup * n[..., 0])[..., None] + np.array([0, .05, 0])


def repaint(atlas, name, fn):
    """The picture is full, so squares the pot used are painted again."""
    spare = Atlas()
    spare.paint(name, fn)
    n = spare.img.shape[0] // 4
    x, y = atlas.at[name]
    atlas.img[y * n:y * n + n, x * n:x * n + n] = spare.img[:n, :n]


def paint(atlas, o):
    B.paint(atlas, LOOK)
    x, y = atlas.at["bud"]
    n = atlas.img.shape[0] // 4
    old = atlas.img[y * n:y * n + n, x * n:x * n + n].astype(float)
    # Raw red inside, deepest at the throat.
    v = np.linspace(0, 1, n)[:, None, None]
    k = np.clip(1 - v / (o["red"] + .22), 0, 1) ** .8
    flesh = np.array((214, 50, 58.0)) + (np.array((104, 8, 30.0)) - np.array((214, 50, 58.0))) * np.clip(1 - v / .28, 0, 1)
    old[:, n // 2:] += (flesh - old[:, n // 2:]) * np.clip(k * 1.6, 0, 1)
    atlas.img[y * n:y * n + n, x * n:x * n + n] = np.clip(old, 0, 255)

    def bark(u, v):
        # u along the vine, v round it: long grain and a few knots.
        grain = np.sin(v * 38 + np.sin(u * 30) * 1.2) * .5 + np.sin(v * 19 + np.sin(u * 17 + 2) * 1.8) * .5
        c = np.array(mix((104, 66, 38), (158, 108, 64), np.clip(.55 + grain * .45, 0, 1)))
        return np.where(grain < -.72, c * .68, c)

    def vine(u, v):
        c = np.array(mix((70, 140, 44), (126, 190, 62), np.clip(.5 + .5 * np.sin(v * 6.28), 0, 1)))
        return np.where(np.abs(np.sin(u * 44 + np.sin(v * 6.28))) < .07, c * .78, c)

    repaint(atlas, "pot", bark)
    repaint(atlas, "petal", vine)
    repaint(atlas, "soil", lambda u, v: np.array(mix((44, 4, 16), (190, 36, 52), v)))


def tube(points, radius, sections=9, count=None, smooth=True):
    """A round vine through the points; radius: (share, size) keys."""
    long = np.linalg.norm(np.diff(np.array(points, float), axis=0), axis=1).sum()
    line = curve(points, count or int(np.clip(long / .07, 12, 150)))[0] if smooth else np.array(points, float)
    n = len(line)
    t = np.gradient(line, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    x = unit(np.cross(t[0], (0, 1, 0) if abs(t[0][1]) < .9 else (1, 0, 0)))
    s = np.linspace(0, 1, n)
    r = np.interp(s, *zip(*radius))
    v, uv = [], []
    for i in range(n):
        x = unit(x - t[i] * (x @ t[i]))
        y = np.cross(t[i], x)
        for j in range(sections):
            a = 2 * math.pi * j / sections
            v.append(line[i] + (x * math.cos(a) + y * math.sin(a)) * r[i])
            uv.append((s[i], abs(2 * j / sections - 1)))
    v += [line[0], line[-1]]
    uv += [(0, .5), (1, .5)]
    f = []
    for i in range(n - 1):
        for j in range(sections):
            a, b = i * sections + j, i * sections + (j + 1) % sections
            f += [[a, b, b + sections], [a, b + sections, a + sections]]
    for j in range(sections):
        f += [[n * sections, (j + 1) % sections, j], [n * sections + 1, (n - 1) * sections + j, (n - 1) * sections + (j + 1) % sections]]
    m = trimesh.Trimesh(np.array(v), np.array(f), process=False)
    m.fix_normals()
    return m, np.array(uv), line


def spike(at, way, bend, length, radius, steps=5, sections=6):
    """A small tooth or thorn from `at` along `way`, its tip bent to `bend`."""
    q = np.linspace(0, 1, steps)
    line = np.array(at) + unit(way) * length * q[:, None] + np.array(bend) * length * .35 * (q ** 2)[:, None]
    m, uv, _ = tube(line, [(0, radius), (.5, radius * .7), (1, .002)], sections=sections, smooth=False)
    return m, uv


def ringed(line, half, thick, across, s0, s1, turns, r, start=0.0):
    """A line wound round a leg or neck from share s0 to s1 of it."""
    mid, _ = curve(line, 80)
    s = np.linspace(0, 1, 80)
    t = np.gradient(mid, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    x = np.array(across, float) - t * (t @ np.array(across, float))[:, None]
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    z = np.cross(x, t)
    out = []
    for q in np.linspace(s0, s1, int(abs(turns) * 14)):
        a = start + (q - s0) / (s1 - s0) * turns * 2 * math.pi
        at = lambda k: np.array([np.interp(q, s, k[:, i]) for i in range(3)])
        w, h = np.interp(q, *zip(*half)) + r * .55, np.interp(q, *zip(*thick)) + r * .55
        out.append(at(mid) + at(x) * w * math.cos(a) + at(z) * h * math.sin(a))
    return out


def facing(way, up=(0, 1, 0), at=(0, 0, 0), roll=0.0, size=1.0):
    """A place whose -Z looks along `way`."""
    z = -unit(np.array(way, float))
    x = unit(np.cross(up, z))
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, np.cross(z, x), z, at
    return m @ rotation_matrix(rad(roll), (0, 0, 1)) @ np.diag([size, size, size, 1])


HALF = {}


def build(number, pose, path):
    o = OPTIONS[number]
    biting, yawning = pose != "shut", pose == "yawn"
    if yawning:
        o = dict(o, **o["yawn"])
    atlas = Atlas()
    paint(atlas, o)
    M = Model(atlas)
    M.bone("Pot", np.eye(4))
    bud = Bud(o)
    rng = np.random.default_rng(number)

    def add(name, m, cell, uv, line=S.LINE, angle=60, face=None, move=None):
        m = m.copy()
        if move is not None:
            m.apply_transform(move)
            m.fix_normals()
        M.add(name, m, cell, uv, M.rigid("Pot", len(m.vertices)), line, angle=angle, face=face)

    def strip(points, width, thick, across, fold, cell, **more):
        m, share, side = along(points, width, thick, across, fold)
        add("Plant", m, cell, np.c_[share * 0, share] if cell == "neck" else np.c_[share, side * .5 + .5], **more)

    def vine(points, r, brown, line=.02, thorns=False, **more):
        keys = r if isinstance(r, list) else [(0, r * .35), (.08, r), (.9, r), (1, r * .3)]
        m, uv, mid = tube(points, keys, **more)
        add("Plant", m, "pot" if brown else "petal", uv, line=line, angle=80)
        if thorns:
            for i in range(6, len(mid) - 6, 11):
                t = unit(mid[i + 1] - mid[i - 1])
                away = mid[i] - middle
                away = unit(away - t * (away @ t) + rng.normal(0, .25, 3))
                m, uv = spike(mid[i] + away * .05, away, t, .24, .05)
                add("Plant", m, "root", uv, line=.012, angle=80)

    k, hip = o["thick"], o["hip"]
    size = np.array(o["radius"])
    middle = np.array([0, hip, .05])
    neck = [np.array(p) + (0, hip, 0) for p in o["neck"]]
    if biting:
        neck = [p + np.array([0, -.10, -.22] if not yawning else [0, .04, .16]) * i for i, p in enumerate(neck)]
    end = neck[-1]
    head = euler_matrix(rad(24 if yawning else 4 if biting else -6), 0, 0, "rxyz")
    head = head @ np.diag([o["size"]] * 3 + [1.0])
    head[:3, 3] = end + (0, 0, -.35)
    neck[-1] = (head @ (0, -.03, .40, 1))[:3]
    neck.insert(0, middle)
    nw = [(0, .30 * k), (.2, .22 * k), (.45, .155 * k), (.85, .14 * k), (1, .18 * k)]
    strip(neck, nw, nw, (1, 0, 0), 0, "neck")
    if o.get("wound"):
        vine(ringed(neck, nw, nw, (1, 0, 0), .14, .84 if number == 3 else .62, 5 if number == 3 else 3, .055 * k), .055 * k, True, thorns=o.get("thorns"))

    # The body: vines wound round a dark core.
    core = trimesh.creation.icosphere(subdivisions=3)
    core.vertices = core.vertices * size * (.93 if o["body"] == "knot" or o.get("bib") else .84) + middle
    add("Plant", core, "petal" if o.get("bib") else "dark" if o["body"] != "knot" else "pot", np.full((len(core.vertices), 2), .5), line=0)
    ball = lambda a, y, far: middle + size * far * (math.sin(a) * math.sqrt(max(1 - y * y, 0)), y, -math.cos(a) * math.sqrt(max(1 - y * y, 0)))
    if o["body"] == "basket":
        # A swirl from the neck down and round, green and brown in turn.
        for i in range(11):
            a = 2 * math.pi * i / 11
            y = np.linspace(.96, -.97, 16)
            vine([ball(a + 2.5 * (1 - v) / 2 * 1.35, v, .97 + .05 * (i % 2)) for v in y], [(0, .05), (.15, .13), (.5, .215), (.85, .13), (1, .05)], i % 3 == 1 or i % 3 == 2 and i % 2)
    if o["body"] == "coil":
        # Two thick vines coiled round and round, like a beehive.
        turns = 4.0
        for i in range(2):
            y = np.linspace(.98, -.98, 70)
            vine([ball(math.pi * i + turns * math.pi * (1 - v), v, 1.0) for v in y], [(0, .06), (.12, .13), (.5, .15), (.88, .13), (1, .05)], i == 1, sections=10)
    if o["body"] == "twist":
        # Laid along the back and twisted like a rope, from neck to tail.
        for i in range(8):
            a = 2 * math.pi * i / 8
            pts = []
            for q in np.linspace(-1, 1, 18):
                r = math.sqrt(max(1 - (q * .94) ** 2, 0)) * .82 + .16
                b = a + q * 2.4
                pts.append(middle + (math.cos(b) * size[0] * r, math.sin(b) * size[1] * r + .30 * max(-q, 0) ** 2, q * (size[2] + .12)))
            vine(pts, [(0, .07), (.2, .17), (.5, .24), (.8, .17), (1, .07)], i % 2 == 1)
    if o["body"] == "twist" and not o.get("bib"):
        # Their front ends curl up like a fern on the chest.
        q = np.linspace(0, 1, 40)
        far = .46 * (1 - q) + .05
        vine([middle + (math.cos(b) * f, .02 + math.sin(b) * f, -size[2] - .02 - .14 * v) for b, f, v in zip(q * 4.6 * math.pi, far, q)], [(0, .06), (.2, .13), (1, .07)], False)
    if o["body"] == "knot":
        # Old wood grown over itself, with a green shoot here and there.
        for i in range(17):
            a, turn = rng.uniform(0, 6.28), rng.uniform(2.6, 4.4)
            y0, y1 = (.9, -.9) if i % 3 else (rng.uniform(-.6, .6), rng.uniform(-.6, .6))
            q = np.linspace(0, 1, 13)
            vine([ball(a + turn * v, y0 + (y1 - y0) * v + .10 * math.sin(v * 8 + i), 1.0 + .07 * (i % 3)) for v in q],
                 rng.uniform(.10, .19), i % 4 != 0, thorns=i % 2 == 1)
    if o.get("bib"):
        # Big leaves over the chest, where the vines' front ends meet: a lower
        # row, then a shorter one on top.
        for row, (far, high, long, w, turns) in enumerate(((.08, .14, .98, .33, (-33, 33)), (.10, .30, .74, .27, (-72, 72)), (.17, .50, 1.12, .43, (0,)))):
            for a in turns:
                a = rad(a)
                out = np.array([math.sin(a), 0, -math.cos(a)])
                side = np.array([math.cos(a), 0, math.sin(a)])
                base = middle + out * size * (.62, 1, .70) + (0, high, 0)
                pts = [base, base + out * (.26 + far) + (0, .10, 0), base + out * (.44 + far) + (0, -long * .42, 0), base + out * (.40 + far) + (0, -long * .78, 0), base + out * (.56 + far) + (0, -long, 0)]
                strip(pts, [(0, .10), (.3, w * .8), (.55, w), (.8, w * .62), (1, .01)], [(0, .06), (1, .014)], side, -.18, "leaf")
    # Loose curls and small leaves on it.
    g6 = o.get("sprig", 1)
    for i in range(5):
        a = 6.28 * i / 5 + .5 + number
        p = ball(a, -.15 - .1 * (i % 2), 1.05)
        out = unit(p - middle)
        side = np.cross(out, (0, 1, 0))
        strip([p - out * .1, p + (out * .22 + (0, .10, 0)) * g6, p + (out * .42 + side * .12 + (0, .02, 0)) * g6], [(0, .03), (.5, .12 * g6), (1, .01)], [(0, .03), (1, .012)], side, .25, "leaf", line=.016)

    # Legs: long leaves with brown vines round their tops.
    for s, step in ((1, -1), (-1, 1)):
        z = step * .95 * o["stance"]
        x = size[0] * .52
        foot = x + .46 * o["stance"]
        pts = [(x * s, hip - .30, .05), (foot * s, hip * .62, z * .32), (foot * s * .96, hip * .33, z * .62 + .16), (foot * s * 1.05, .13, z + .10), (foot * s * 1.12, .07, z - .45), (foot * s * 1.18, .17, z - 1.0)]
        g = .9 + .25 * (k - .9)
        half = [(0, .30 * g), (.15, .28 * g), (.4, .19 * g), (.62, .21 * g), (.8, .31 * g), (.92, .17 * g), (1, .02)]
        thick = [(0, .28 * g), (.4, .15 * g), (.8, .07), (1, .015)]
        across = (1, 0, -.25 * s)
        strip(pts, half, thick, across, 0, "leg")
        r = .075 if number != 4 else .09
        vine(ringed(pts, half, thick, across, .03, .46 if number != 2 else .40, 4.4 if number != 2 else 3.4, r, start=s), r, True, thorns=o.get("thorns"))
        vine(ringed(pts, half, thick, across, .05, .36, -2.2, r * .7, start=2), r * .7, True)
        # The wrap ends in a couple of small leaves.
        line, _ = curve(pts, 80)
        for q, w in ((.47, 1), (.40, -1)):
            p = line[int(q * 79)]
            strip([p, p + np.array([.20 * s * w, .06, .05]) * g6, p + np.array([.42 * s * w, -.10, -.05]) * g6], [(0, .03), (.5, .11 * g6), (1, .01)], [(0, .03), (1, .012)], (0, 0, 1), .2, "leaf", line=.016)

    # Vine arms with fly traps for hands.
    for i, (s, long, up, ahead) in enumerate(o["arms"]):
        a = np.array([size[0] * .55 * s, hip + size[1] * (.62 if up > -.1 else .15), -.10])
        reach = np.array([s * 1.0, 0, ahead])
        reach = unit(reach) * 1.75 * long
        wrist = a + reach + (0, up + .35, 0)
        pts = [a - reach * .12, a + reach * .24 + (0, .30 + up * .2, 0), a + reach * .52 + (0, -.05 + up * .35, .08), a + reach * .78 + (0, .05 + up * .8, 0), wrist]
        w = [(0, .13 * k ** .5), (.3, .105 * k ** .5), (.9, .085 * k ** .5), (1, .12)]
        vine(pts, w, number == 4)
        vine(ringed(pts, w, w, (0, 1, .2), .04, .72, 4, .042), .042, number != 4)
        p = curve(pts, 40)[0][24]
        strip([p, p + np.array([0, .20, .08]) * g6, p + np.array([.05 * s, .38, .02]) * g6], [(0, .03), (.5, .10 * g6), (1, .01)], [(0, .03), (1, .012)], (1, 0, 0), .2, "leaf", line=.016)
        gape = (i % 2 == 0) != biting
        gape = 48 if gape else 7
        way = unit(unit(wrist - pts[-2]) * .6 + unit(reach) * .5 + FRONT * .55 + np.array([0, .05, 0]))
        hand(add, o, wrist + way * .10, way, gape, s)

    # Tail.
    if o["tail"] == "leaf":
        # Broad and blunt, standing up behind.
        strip([(0, hip + .10, .45), (0, hip + .28, 1.05), (.04, hip + .95, 1.65), (.08, hip + 1.75, 1.95), (.06, hip + 2.35, 2.0)],
              [(0, .16 * k), (.25, .20), (.6, .42), (.85, .44), (.95, .30), (1, .06)], [(0, .14 * k), (.3, .07), (1, .02)], (1, 0, 0), .22, "leaf")
    else:
        far = 1.35 if o["tail"] == "long" else 1.0
        pts = [(0, hip + .02, .55), (.04, hip + .05, 1.25 * far), (.18, hip - .05, 2.1 * far), (.30, hip + .30, 2.9 * far), (.15, hip + .85, 3.35 * far)]
        w = [(0, .36), (.3, .22), (.7, .11), (1, .05)]
        vine(pts, w, number == 4, thorns=o.get("thorns"))
        vine(ringed(pts, w, w, (1, 0, 0), .02, .8, 6, .06), .06, number != 4)
        p = np.array(pts[-1])
        strip([p - (0, .12, .05), p + (-.04, .32, .16), p + (-.15, .85, .12)], [(0, .05), (.45, .26), (1, .01)], [(0, .05), (1, .015)], (1, 0, 0), .22, "leaf")

    # Petals, with their teeth.
    for i, petal in enumerate(LOOK["petals"]):
        P = bud.grid(petal, biting, n=44 if i == 0 else 34, k=17)
        m, g, first = sheet(P, .036)
        x = np.clip(g[:, 1] * .5 + .5, .02, .98) * .5
        inside = first > .5
        add("Plant", m, "bud", np.c_[np.where(inside, .5 + x, x), g[:, 0]], angle=55, move=head)
        if biting:
            for s, q, far in rows(o["teeth"], i):
                f = bud.frame(petal, True, s, q)
                # In from the petal, leaning to the throat and its middle.
                way = f[:3, 2] + f[:3, 1] * -.25 - f[:3, 0] * (q * .55 if abs(q) > .7 else 0) * (1 if f[:3, 0] @ (bud.spread(petal, np.array(s), np.array(q + .02)) - f[:3, 3]) > 0 else -1)
                t, uv = spike(f[:3, 3] + f[:3, 2] * .02, way, -f[:3, 1], far, .044 + far * .06)
                add("Plant", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], line=.008, angle=80, face=(0, .6, -.8), move=head)
    if biting:
        # The throat: a deep red cup with a ring of teeth.
        a = np.linspace(0, 2 * math.pi, 25)
        rim = [(math.cos(b) * .40, .05 + math.sin(b) * .36, .10) for b in a]
        m, uv, _ = tube(rim, [(0, .075), (1, .075)], smooth=False)
        add("Plant", m, "soil", np.c_[uv[:, 0], uv[:, 0] * 0 + .85], move=head)
        m = trimesh.creation.uv_sphere(radius=1, count=[16, 24])
        m.merge_vertices()
        m.vertices = m.vertices * (.42, .38, .10) + (0, .05, .22)
        add("Plant", m, "soil", np.c_[m.vertices[:, 0] * 0 + .5, np.clip(np.hypot(m.vertices[:, 0], m.vertices[:, 1] - .05) * 1.6 - .1, 0, 1)], line=0, move=head)
        for b in np.linspace(0, 2 * math.pi, 14)[:-1]:
            out = np.array([math.cos(b), math.sin(b), 0])
            t, uv = spike(out * (.37, .33, 0) + (0, .05, .06), -out + FRONT * .7, -out, .17, .04)
            add("Plant", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], line=.008, angle=80, face=(0, .6, -.8), move=head)
    # Eyes on the top petal; some options keep them in the open head.
    e = LOOK["eye"]
    for s in (1, -1) if not biting or o["eyes_open"] else ():
        f = bud.frame(LOOK["petals"][0], biting, .40 if yawning else .36 if biting else e["s"], -s * (.52 if biting else e["q"]))
        up = f[:3, 2] * (1 if f[1, 2] > 0 else -1)
        look = unit(FRONT * .95 + up * .55 + np.array([.22 * s, -.25, 0]))
        place = facing(look, at=f[:3, 3] + up * e["r"] * (-.38 if not biting else 1.05 if yawning else 1.14), roll=e["tilt"] * s)
        for part, (name, m, cell, uv, line) in enumerate(B.eye(LOOK, s)):
            if yawning and part == 1:
                m.apply_transform(rotation_matrix(rad(-50), (1, 0, 0)))    # squeezed shut
            add(name, m, cell, uv, line=line, move=head @ place)
    # The small round collar behind the head.
    for i in range(5):
        a = i / 5 * 2 * math.pi + math.pi / 2
        out = np.array([math.cos(a), math.sin(a), 0])
        pts = [np.array([0, .02, .48]) + p for p in (out * .06, out * .34 + (0, 0, .06), out * .56 + (0, 0, -.10), out * .60 + (0, 0, -.30))]
        strip([(head @ np.r_[p, 1])[:3] for p in pts], [(0, .12), (.5, .27), (.85, .20), (1, .04)], [(0, .05), (1, .02)], np.cross(out, (0, 0, 1)), .2, "leaf", line=.018)
    return M.export(path, {})


def rows(style, petal):
    """Where a petal's teeth grow: (along, across, length)."""
    out = []
    # Not on the curl of the lip, which shows its inside to the sky.
    far = .66 if petal == 0 else .84
    if style in ("edges", "all") and (petal in (0, 3, 4) or style == "all"):
        for i, s in enumerate(np.linspace(.16, far, 10)):
            for q in (-.86, .86):
                out.append((s, q, .27 if i % 2 else .20))
    if style == "rows":
        # Lines across, like a shark's.
        for r, s in enumerate(np.linspace(.15, far, 6)):
            n = (5, 6, 5, 6, 5, 4)[r]
            out += [(s, q, .23 - .018 * r) for q in np.linspace(-.78, .78, n)]
    if style == "rings":
        # Close round the throat, thinning out.
        for r, (s, n) in enumerate(((.12, 5), (.20, 6), (.28, 5), (.37, 6))):
            out += [(s, q, .25 - .03 * r) for q in np.linspace(-.80, .80, n)]
    if style == "all":
        out += [(s, 0 if i % 2 else q, .17) for i, s in enumerate(np.linspace(.18, far - .06, 6)) for q in ((0,) if i % 2 else (-.34, .34))]
    return out


def hand(add, o, at, way, gape, s):
    """A fly trap on the end of an arm. at: the wrist."""
    size = o["hand_size"]
    if o["hand"] in ("mouth", "pod"):
        # The Seedling's own mouth, which Budteryx had on a stalk. As a pod
        # it is longer and narrower, as in the sketch.
        shape = np.diag([1, 1, 1, 1.0]) if o["hand"] == "mouth" else np.diag([.70, .95, 1.22, 1.0])
        place = facing(way, at=at, size=size, roll=-12 * s) @ shape
        place = place @ euler_matrix(rad(gape * .4), 0, 0, "rxyz")
        jaw = np.eye(4)
        jaw[:3, 3] = S.JAW_HINGE
        back = np.eye(4)
        back[:3, 3] = -S.JAW_HINGE
        jaw = jaw @ euler_matrix(rad(-gape), 0, 0, "rxyz") @ back
        for upper in (True, False):
            if upper not in HALF:
                HALF[upper] = S.half_head(upper), S.teeth(upper)
            (m, uv), teeth = HALF[upper]
            move = place if upper else place @ jaw
            add("Plant", m, "skin" if upper else "chin", uv, angle=55, move=move)
            for t, share in teeth:
                add("Plant", t, "tooth", np.c_[share * 0 + .5, share], line=.008 / size, angle=80, face=(0, .6, -.8), move=move)
        m = trimesh.creation.uv_sphere(radius=1, count=[12, 20])
        m.merge_vertices()
        m.vertices = m.vertices * (.70, .27, .27) + S.JAW_HINGE
        add("Plant", m, "chin", np.full((len(m.vertices), 2), (.5, .96)), move=place)
        return
    # A real Venus flytrap: two round lobes on a long hinge, with lashes.
    place = facing(way, at=at, size=size * 1.5, roll=28 * s)
    if o.get("held") == "back":
        # The arm meets the middle of the hinge, and the lobes open away
        # from it like a pair of jaws.
        turn = np.eye(4)
        turn[:3, :3] = np.stack([(0, 1, 0), (0, 0, -1), (-1, 0, 0)], 1)     # its x is up, y ahead
        shift = np.eye(4)
        shift[:3, 3] = (0, .06, .62)
        place = facing(way, at=at, size=size * 1.5, roll=-14 * s) @ turn @ shift
    n, k = 22, 13
    u, q = np.meshgrid(np.linspace(-1, 1, n), np.linspace(0, 1, k), indexing="ij")
    wide = np.sqrt(np.clip(1 - np.abs(u) ** 2.6, 0, 1)) * .62 + .03
    for way in (1, -1):
        lean = rad(16 + gape * (.75 if o.get("held") != "back" else .48))
        dome = .24 * np.sin(np.pi * np.clip(q * .92, 0, 1)) * (1 - .6 * u * u) * (1 - gape / 110)
        high, off = wide * q, dome
        P = np.stack([way * (high * math.sin(lean) + off * math.cos(lean)), high * math.cos(lean) - off * math.sin(lean) - .10, -.62 - .60 * u], -1)
        m, g, first = sheet(P, .035)
        inner = (first > .5) == (way > 0)
        # Red inside with a pale rim, green outside.
        rim = np.clip((g[:, 1] * .5 + .5), 0, 1)
        all_in = inner[m.faces].all(1)
        for face, cell in ((all_in, "soil"), (~all_in, "skin")):
            used, faces = np.unique(m.faces[face], return_inverse=True)
            piece = trimesh.Trimesh(m.vertices[used], faces.reshape(-1, 3), process=False)
            uv = np.c_[rim * 0 + .5, .35 + rim * .6] if cell == "soil" else np.c_[rim * 0 + .52, rim * .3]
            add("Plant", piece, cell, uv[used], line=.02 / size / 1.5 if cell == "skin" else 0, move=place)
        for i in range(1, n - 1, 2):
            p = P[i, -1]
            out = unit(P[i, -1] - P[i, -3])
            t, uv = spike(p, out + (0, 0, -.35 * u[i, 0]), (-way * .9, .2, 0), .30 * (1 - .35 * abs(u[i, 0])), .034)
            add("Plant", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], line=.008, angle=80, face=(0, .6, -.8), move=place)


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        for pose in ("shut", "bite") + (("yawn",) if number > 4 else ()):
            info = build(number, pose, f"{out}/option{number}-{pose}.glb")
            print(number, pose, info["triangles"], flush=True)
