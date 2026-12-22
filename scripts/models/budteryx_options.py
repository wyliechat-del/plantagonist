"""Rough options for Budteryx, the level 2 plant (Wylie's brief and sketches,
2026-12-22; models/plants/art/). Still figures to choose a design from: the
moving model is built once one is chosen.

Wylie: taller than the Seedling; the front and back of the pot left as a
lap-lap; petals (orange, e89323) grown over the head as a bud, with scary eyes
on the top petals; longer arms and legs, and a leaf tail. In a bite the petals
open round the Seedling's own mouth, which has no eyes, and the mouth reaches
out of them.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs:
  python3 scripts/models/budteryx_options.py OUT_DIR
Writes option<N>-shut.glb and option<N>-bite.glb. Front is -Z, y 0 the ground.

Option 5 is draft 2 (Wylie chose option 3, with edits): the body is a messy
tangle of leaves and roots behind the shards, slit pupils in the glowing eyes,
petal tips that flop about, a smaller mouth on its own stalk, and arms 1.5
times as big in flight (a third pose, option5-fly.glb).
"""
import math
import os
import sys

import numpy as np
import trimesh
from trimesh.transformations import euler_matrix, rotation_matrix

import build_seedling as S
from skin_kit import Atlas, Model, bent_strip, mix

# The Seedling's mouth without eyes.
S.LOOK = dict(S.LOOK, bulge=((0, 0.05, -0.5), (0.1, 0.1, 0.1)))
S.EYE_AT = np.array([9.0, 9.0, 9.0])

rad = math.radians
ORANGE = (232, 147, 35)                       # e89323
FRONT = np.array([0, 0, -1.0])

# Each petal: angle round the bud (degrees, 0 is the plant's right, 90 up),
# half its width shut (degrees), layer (higher is outside), and its length and
# half width open.
FIVE = [(90, 92, 0, 1.0, 1.0), (-52, 56, 0, 1.0, 0.9), (-128, 56, 0, 1.0, 0.9), (2, 37, 1, 1.0, 0.95), (178, 37, 1, 1.0, 0.95)]
OPTIONS = {
    1: dict(petals=FIVE, tip=-2.05, r=[(0, .26), (.08, .60), (.22, .90), (.4, 1.0), (.6, .84), (.8, .47), (.92, .20), (1, .012)],
            wide=1.12, up=0.92, low=0.62, length=2.0, half=0.60, sharp=1.0, open=(25, 100), marks="veins", inside=(255, 206, 96),
            eye=dict(pupil="slit", s=.52, q=.40, r=.36, tilt=24, iris=((236, 250, 90), (96, 176, 30)), half=62), neck=2.5, thick=1.0, hip=2.25, legs=1.0, stoop=0.55),
    2: dict(petals=[(90, 96, 0, .92, 1.25), (-52, 58, 0, .92, 1.15), (-128, 58, 0, .92, 1.15), (2, 44, 1, .92, 1.2), (178, 44, 1, .92, 1.2)],
            tip=-1.75, r=[(0, .34), (.08, .74), (.22, 1.04), (.42, 1.14), (.65, 1.0), (.82, .68), (.93, .36), (1, .012)],
            wide=1.12, up=1.0, low=0.70, length=1.75, half=0.66, sharp=0.6, open=(30, 88), marks="tips", inside=(255, 190, 80),
            eye=dict(pupil="round", s=.58, q=.36, r=.38, tilt=30, half=60, brow=True), neck=1.75, thick=1.5, hip=1.95, legs=1.35, stoop=0.8),
    3: dict(petals=[(90, 90, 0, 1.15, .80), (-52, 54, 0, 1.1, .74), (-128, 54, 0, 1.1, .74), (2, 33, 1, 1.15, .78), (178, 33, 1, 1.15, .78)],
            tip=-2.55, r=[(0, .22), (.08, .52), (.22, .82), (.36, .94), (.55, .74), (.72, .40), (.84, .20), (.92, .26), (1, .56)],
            wide=1.10, up=0.88, low=0.60, length=2.15, half=0.58, sharp=1.3, open=(20, 150), marks="freckles", inside=(255, 176, 66),
            eye=dict(pupil="none", s=.42, q=.42, r=.37, tilt=24, half=52), neck=3.1, thick=0.8, hip=2.65, legs=0.85, stoop=0.95),
    4: dict(petals=[(62, 60, 1, 1.05, .85), (118, 60, 1.6, 1.05, .85), (-52, 56, 0, .95, .85), (-128, 56, 0, .95, .85), (-8, 34, 1, 1.0, .85), (188, 34, 1, 1.0, .85)],
            tip=-1.95, r=[(0, .30), (.08, .66), (.22, .96), (.4, 1.04), (.6, .90), (.8, .56), (.92, .28), (1, .012)],
            wide=1.12, up=0.95, low=0.62, length=1.95, half=0.58, sharp=1.0, open=(28, 112), marks="ragged", inside=(255, 222, 120),
            eye=dict(pupil="slit", s=.54, q=0, r=.37, tilt=26, iris=((255, 120, 60), (190, 14, 20)), half=62, own=True), crest=True, fangs=True, neck=2.3, thick=1.15, hip=2.2, legs=1.1, stoop=0.35),
}
OPTIONS[5] = dict(
    OPTIONS[3], tangle=True, floppy=True, mouth=0.72, stalk=2.15, shard=0.94, stoop=1.0,
    eye=dict(OPTIONS[3]["eye"], slit=True, r=.38, s=.43),
)
# How each petal's tip flops: (out from the middle, sideways), shut and open.
FLOP = [((.16, .16), (34, .30)), ((-.10, -.22), (-48, .22)), ((.20, .18), (26, -.34)), ((-.18, .26), (-40, .25)), ((.12, -.24), (42, -.28))]


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def curve(points, n=40):
    """A smooth line through the points, evenly spaced."""
    from scipy.interpolate import CubicSpline
    p = np.array(points, float)
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1) ** 0.6)]
    q = CubicSpline(d, p)(np.linspace(0, d[-1], 300))
    at = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    return np.stack([np.interp(np.linspace(0, at[-1], n), at, q[:, i]) for i in range(3)], 1), at[-1]


def along(points, width, thick, across, fold, sections=10, count=40):
    """A leaf or stem laid along a line of points. width, thick: (share,
    size) keys. Returns the mesh and each point's share and across place."""
    line, _ = curve(points, count)
    s = np.linspace(0, 1, len(line))
    m, side = bent_strip(s, np.interp(s, *zip(*width)), np.interp(s, *zip(*thick)), fold, sections=sections)
    t = np.gradient(line, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    x = np.array(across, float) - t * (t @ np.array(across, float))[:, None]
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    z = np.cross(x, t)
    v = m.vertices.copy()
    i = np.clip(np.round(v[:, 1] * (len(line) - 1)).astype(int), 0, len(line) - 1)
    share = v[:, 1].copy()
    m.vertices = line[i] + x[i] * v[:, :1] + z[i] * v[:, 2:]
    m.fix_normals()
    return m, share, side


def sheet(P, thickness):
    """A petal from a grid of places P[along][across]. Returns the mesh, and
    each point's (along, across) and whether it is on the outside."""
    n, k = P.shape[:2]
    ds, dq = np.gradient(P, axis=0), np.gradient(P, axis=1)
    N = np.cross(dq, ds)
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
    h = thickness * np.sqrt(np.clip(1 - np.linspace(-1, 1, k) ** 4, 0.05, 1))[None, :, None]
    v = np.vstack([(P + N * h).reshape(-1, 3), (P - N * h).reshape(-1, 3)])
    f, o = [], n * k
    for i in range(n - 1):
        for j in range(k - 1):
            a, b, c, d = i * k + j, i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j
            f += [[a, b, c], [a, c, d], [o + a, o + c, o + b], [o + a, o + d, o + c]]
    edge = [i * k for i in range(n)] + [(n - 1) * k + j for j in range(1, k)]
    edge += [i * k + k - 1 for i in range(n - 2, -1, -1)] + [j for j in range(k - 2, 0, -1)]
    for a, b in zip(edge, edge[1:] + edge[:1]):
        f += [[a, b, o + b], [a, o + b, o + a]]
    m = trimesh.Trimesh(v, np.array(f), process=False)
    m.fix_normals()
    g = np.stack(np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing="ij"), -1).reshape(-1, 2)
    return m, np.vstack([g, g]), np.r_[np.ones(o), np.zeros(o)]


class Bud:
    """The petals round the head, in the head's own space (see
    build_seedling.py: the neck joins at the origin)."""

    def __init__(self, o):
        self.o = o

    def outline(self, s):
        """How wide a petal is along its length, 0 to 1."""
        w = np.sin(np.clip(s, 0, 1) ** 0.85 * math.pi) ** (0.8 * self.o["sharp"] ** 0.5)
        return np.maximum(w, np.interp(s, [0, .12, .3, 1], [0.55, 0.6, 0, 0.03]))

    def shut(self, petal, s, q):
        o = self.o
        angle, half, layer = petal[:3]
        r = np.interp(s, *zip(*o["r"]))
        # Smoothed a little, so the profile has no corners.
        r = np.mean([np.interp(np.clip(s + d, 0, 1), *zip(*o["r"])) for d in (-.05, -.025, 0, .025, .05)], 0) if o["tip"] else r
        r = r + 0.085 * layer * np.sin(np.clip(s, 0, 1) * math.pi) ** 0.5
        # The petals under the side ones stay wide, so the bud has no holes.
        if half > 40:
            wide = np.interp(s, [0, .74, 1], [1, 1, .13 if o.get("floppy") else .35]) if o["marks"] == "freckles" else np.ones_like(s)
        else:
            wide = self.outline(s)
        a = np.radians(angle + half * q * wide)
        y = np.sin(a)
        z = 0.38 + (o["tip"] - 0.38) * s
        droop = -0.10 * s ** 2
        if o.get("floppy"):
            out, side = FLOP[o["petals"].index(petal)][0]
            f = np.clip((s - 0.80) / 0.20, 0, 1) ** 1.7
            r = r + out * f
            a = a + side * 1.6 * f
            y = np.sin(a)
            z = z + 0.30 * f * abs(out)
        return np.stack([np.cos(a) * r * o["wide"], 0.06 + droop + y * r * np.where(y > 0, o["up"], o["low"]), z], -1)

    def spread(self, petal, s, q):
        o = self.o
        angle, _, layer, length, wide = petal
        a = rad(angle)
        out = np.array([math.cos(a), math.sin(a), 0])
        side = np.array([-math.sin(a), math.cos(a), 0])
        t = np.linspace(0, 1, 101)
        lean = np.radians(o["open"][0] + (o["open"][1] - o["open"][0]) * t ** 1.1)
        sway = 0
        if o.get("floppy"):
            curl, sway = FLOP[o["petals"].index(petal)][1]
            lean = lean + np.radians(curl * 1.9) * np.clip((t - 0.5) / 0.5, 0, 1) ** 1.4
        step = o["length"] * length * 1.12 / 100
        fwd, rise = np.cumsum(np.cos(lean)) * step, np.cumsum(np.sin(lean)) * step
        f, g = np.interp(s, t, fwd), np.interp(s, t, rise)
        w = o["half"] * wide * self.outline(s)
        # Cupped: the edges lift towards the mouth.
        cup = 0.30 * w * q * q
        wave = 0.05 * np.sin(s * 9 + angle) * q * s
        p = out * (0.40 + g + 0.03 * layer)[..., None] + side * (w * q + sway * np.clip((s - 0.35) / 0.65, 0, 1) ** 2)[..., None]
        return p + FRONT * (f - 0.30 + cup + wave)[..., None] + np.array([0, 0.05, 0])

    def grid(self, petal, biting, n=34, k=15):
        s, q = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing="ij")
        P = (self.spread if biting else self.shut)(petal, s, q)
        if self.o["marks"] == "ragged":
            # Torn edges.
            jag = 1 - 0.13 * (np.abs(((s * 6.5) % 1) - 0.5) * 2) * (s > 0.35) * (np.abs(q) > 0.9)
            mid = P[:, k // 2:k // 2 + 1]
            P = mid + (P - mid) * jag[..., None]
        return P

    def frame(self, petal, biting, s, q):
        """Where the petal's surface is and how it is turned."""
        at = self.spread if biting else self.shut
        e = 0.01
        P = lambda a, b: at(petal, np.array(a), np.array(b))
        p = P(s, q)
        ds, dq = unit(P(s + e, q) - P(s - e, q)), unit(P(s, q + e) - P(s, q - e))
        n = unit(np.cross(dq, ds))
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = unit(np.cross(ds, n)), ds, n, p
        return m


def paint(atlas, o):
    look = dict(S.LOOK, pupil=o["eye"]["pupil"], half=60, name="bud")
    keep, S.LOOK = S.LOOK, look
    S.paint(atlas)
    S.LOOK = keep
    if "iris" in o["eye"]:
        # Its own colour of cat's eye.
        light, dark = o["eye"]["iris"]

        def cat(u, v):
            x, y = u * 2 - 1, v * 2 - 1
            r = np.hypot(x, y)
            on = lambda c, where, colour: np.where(where, np.array(colour, float)[:, None, None], c)
            c = np.array(mix(light, dark, np.clip((r - 0.12) / 0.6, 0, 1) ** 1.3))
            spoke = np.abs(((np.arctan2(y, x) * 4.6) % 1) - 0.5) < 0.09
            c = np.where(spoke & (r > 0.22), c * 0.85, c)
            c = on(c, r > 0.78, tuple(q * 0.35 for q in dark))
            c = on(c, np.abs(x) < 0.13 * np.clip(1 - (y / 0.62) ** 2, 0, 1), (10, 10, 10))
            return on(c, np.hypot(x + 0.22, y - 0.14) < 0.08, (255, 255, 255))
        cx, cy = atlas.at["eye"]
        spare = Atlas()
        spare.paint("eye", cat)
        n = spare.img.shape[0] // 4
        atlas.img[cy * n:cy * n + n, cx * n:cx * n + n] = spare.img[:n, :n]
    if o["eye"]["pupil"] == "none":
        cx, cy = atlas.at["eye"]
        spare = Atlas()
        spare.paint("eye", lambda u, v: np.array(mix((255, 255, 214), (255, 232, 60), np.clip((np.hypot(u * 2 - 1, v * 2 - 1) - .1) / .6, 0, 1)))
                    * (1 if not o["eye"].get("slit") else 1 - 0.96 * (np.abs(u * 2 - 1) < 0.15 * np.clip(1 - ((v * 2 - 1) / 0.66) ** 2, 0, 1))))
        n = spare.img.shape[0] // 4
        atlas.img[cy * n:cy * n + n, cx * n:cx * n + n] = spare.img[:n, :n]
    inside = o["inside"]
    deep, pale = (196, 84, 18), (250, 184, 70)

    def petal(u, v):
        # v: along the petal. u: 0 to 0.5 across its outside, then its inside.
        out = u < 0.5
        x = np.abs(np.where(out, u * 4 - 1, (u - 0.5) * 4 - 1))
        c = np.array(mix(pale, ORANGE, np.clip(v / 0.35, 0, 1)))
        c = c + (np.array(ORANGE, float)[:, None, None] * 0.96 - c) * np.clip((v - 0.6) / 0.4, 0, 1)
        back = np.array(mix((255, 236, 150), inside, np.clip(v / 0.7, 0, 1)))
        if o["marks"] == "tips":
            c = c + (np.array(deep, float)[:, None, None] - c) * np.clip((v - 0.62) / 0.3, 0, 1) ** 1.2
            back = back + (np.array(ORANGE, float)[:, None, None] - back) * np.clip((v - 0.6) / 0.3, 0, 1)
        if o["marks"] == "ragged":
            c = c + (np.array(deep, float)[:, None, None] - c) * np.clip((x - 0.72) / 0.28, 0, 1) * 0.8
            back = back + (np.array(ORANGE, float)[:, None, None] - back) * np.clip((x - 0.6) / 0.4, 0, 1)
        vein = (np.abs(((x * 3.0) % 1) - 0.0) < 0.045) & (v > 0.06) & (v < 0.93)
        c = np.where(vein & out, c * 0.84, c)
        # Darker along the edges, so the shut petals can be told apart.
        c = c * (1 - 0.30 * np.clip((x - 0.80) / 0.2, 0, 1))
        back = np.where(vein, back * 0.90, back)
        if o["marks"] == "freckles":
            rng = np.random.default_rng(4)
            for px, pv, pr in zip(rng.uniform(-0.8, 0.8, 46), rng.uniform(0.08, 0.72, 46), rng.uniform(0.012, 0.026, 46)):
                spot = np.hypot((np.where(out, u * 4 - 1, (u - 0.5) * 4 - 1) - px) * 0.35, v - pv) < pr
                c = np.where(spot, np.array((120, 34, 20), float)[:, None, None], c)
                back = np.where(spot, np.array((150, 34, 30), float)[:, None, None], back)
        return np.where(out, c, back)

    def lid(u, v):
        c = np.array(mix(ORANGE, tuple(q * 0.93 for q in ORANGE), v))
        c = np.where(u < 0.15, c * 0.16, c)
        return np.where(np.abs(u - 0.34) < 0.025, c * 0.6, c)

    def root(u, v):
        ring = 0.90 + 0.10 * np.sin(u * 60 + np.sin(v * 6.3) * 2)
        return np.array(mix((150, 104, 62), (214, 176, 118), u)) * ring

    atlas.paint("root", root)
    atlas.paint("bud", petal)
    atlas.paint("budlid", lid)


def eye(o, side):
    """An eye at the origin looking along -Z, as (mesh, cell, uv, line)."""
    e = o["eye"]
    r, half = e["r"], e["half"]
    out = []
    ball = trimesh.creation.uv_sphere(radius=r, count=[14, 20])
    ball.merge_vertices()
    v = ball.vertices / r
    uv = np.c_[0.5 - v[:, 0] * 0.5, 0.5 + v[:, 1] * 0.5]
    uv[v[:, 2] > 0] = [0.03, 0.03]
    out.append(("Eyes", ball, "eye", uv, 0))
    look = S.EYE_LOOKS[{"slit": "2", "round": "1", "none": "3"}[e["pupil"]]]
    for part, a1, k in (("upper", 215, 1.17), ("lower", -150, 1.12)):
        cut = np.array(look[part], float)
        way = 1 if part == "upper" else -1
        edge = lambda b, cut=cut, way=way: way * float(np.interp(b * side / half, cut[:, 0], cut[:, 1]))
        lid = S.shell(0, a1, r * 1.02, r * k, n=12, m=18, edge=edge)
        v = lid.vertices
        a = np.degrees(np.arctan2(v[:, 1], -v[:, 2]))
        b = np.degrees(np.arcsin(np.clip(v[:, 0] / np.linalg.norm(v, axis=1), -1, 1)))
        back = np.abs(np.mod(a - [edge(q) for q in b] + 180, 360) - 180) / 60
        out.append(("Plant", lid, "budlid", np.c_[back, np.clip(0.5 - v[:, 1] / r * 0.45, 0, 1)], 0.02))
    if e.get("brow"):
        # A heavy petal fold over the eye.
        m, share, _ = along([(-side * r * 1.05, r * .15, -r * .75), (0, r * .72, -r * 1.02), (side * r * 1.25, r * .56, -r * .45)],
                            [(0, .03), (.4, .13), (1, .03)], [(0, .04), (.4, .12), (1, .03)], (0, 1, 0), 0)
        out.append(("Plant", m, "budlid", np.c_[share * 0 + .22, share * 0 + .9], 0.02))
    return out


def lap(front, low):
    """Half the lap-lap: a pot shard with a piece of the rim and a pointed,
    broken bottom. In the pot's own size and place."""
    mid = 0 if front else math.pi
    n = 13
    a = np.linspace(-50, 50, n)
    ang = np.radians(a) + mid
    jag = S.rough(n, 21 if front else 22) * 0.05
    bottom = low + (S.RIM_Y - 0.25 - low) * (np.abs(a) / 50) ** 1.25 + jag * (np.abs(a) < 49)
    wall = S.ring_wall(ang, bottom, np.full(n, S.RIM_Y), False, levels=4)
    # The rim: its outline swept round.
    r = S.R_RIM
    prof = np.array([(S.R_TOP - S.WALL, S.RIM_Y - .02), (S.R_TOP + .02, S.RIM_Y - .05), (r - .02, S.RIM_Y + .02), (r + .03, S.POT_H - .06),
                     (r - .01, S.POT_H), (r - S.WALL, S.POT_H - .02), (r - S.WALL - .03, S.POT_H - .08)])
    ang = np.radians(np.linspace(-54, 54, n)) + mid
    v = np.vstack([np.c_[np.sin(t) * prof[:, 0], prof[:, 1], -np.cos(t) * prof[:, 0]] for t in ang])
    k, f = len(prof), []
    for i in range(n - 1):
        for j in range(k):
            p, q = i * k + j, i * k + (j + 1) % k
            f += [[p, q, q + k], [p, q + k, p + k]]
    for i in (0, n - 1):
        for j in range(1, k - 1):
            f.append([i * k, i * k + j, i * k + j + 1])
    rim = trimesh.Trimesh(v, np.array(f), process=False)
    rim.fix_normals()
    return wall, rim


def tangle(strip, hip, k):
    """The messy body: stems, roots and leaves wound round each other, with
    loose ends hanging out."""
    rng = np.random.default_rng(12)
    middle = np.array([0, hip - 0.08, 0.05])
    size = np.array([0.80, 0.62, 0.60]) * k
    for i in range(30):
        a, turn = rng.uniform(0, 2 * math.pi), rng.uniform(2.6, 4.6) * rng.choice([-1, 1])
        y0, y1 = rng.uniform(-0.75, 0.75, 2)
        far = rng.uniform(0.96, 1.14)
        pts = []
        for q in np.linspace(0, 1, 9):
            y = np.clip(y0 + (y1 - y0) * q + 0.16 * math.sin(q * 9 + i), -0.9, 0.9)
            ring = math.sqrt(1 - y * y * 0.8)
            pts.append(middle + size * far * (math.sin(a + turn * q) * ring, y, -math.cos(a + turn * q) * ring))
            pts[-1][2] = np.clip(pts[-1][2], -0.50, 0.58)      # behind the shards
        w = rng.uniform(0.05, 0.125)
        strip(pts, [(0, .02), (.12, w), (.85, w * .9), (1, .015)], [(0, .02), (.12, w), (.85, w * .8), (1, .015)], (0, 1, 0), 0,
              "root" if i % 2 else "leg", line=.018)
    # Roots dangling underneath.
    for i in range(20):
        a = 2 * math.pi * (i + rng.uniform(-.3, .3)) / 20
        out = np.array([math.sin(a), 0, -math.cos(a)])
        long, curl = rng.uniform(0.40, 1.15), rng.uniform(-.30, .30)
        side = np.array([out[2], 0, -out[0]])
        base = middle + out * size * 0.62 + (0, -0.30 * k, 0)
        pts = [base, base + out * .12 + (0, -long * .35, 0), base + out * .10 + side * curl * .5 + (0, -long * .7, 0),
               base + out * .20 + side * curl + (0, -long, 0)]
        w = rng.uniform(0.04, 0.085)
        strip(pts, [(0, w), (.5, w * .8), (1, .008)], [(0, w), (.5, w * .8), (1, .008)], side, 0, "root", line=.015)
    # Leaves poking out all round.
    for i in range(20):
        a = 2 * math.pi * (i + rng.uniform(-.35, .35)) / 20
        out = np.array([math.sin(a), 0, -math.cos(a)])
        side = np.array([out[2], 0, -out[0]])
        if abs(out[0]) < 0.5:
            continue                             # the shards hang here
        rise = rng.uniform(-0.75, 0.30)
        long = rng.uniform(0.55, 0.95)
        base = middle + out * size * 0.75 + (0, rise * 0.35, 0)
        pts = [base, base + out * long * .5 + (0, .10 + rise * .15, 0), base + out * long * .85 + side * rng.uniform(-.2, .2) + (0, rise * .75, 0)]
        w = rng.uniform(0.12, 0.19)
        strip(pts, [(0, .04), (.45, w), (.8, w * .6), (1, .008)], [(0, .04), (1, .012)], side, 0.25, "leaf", line=.018)


def build(number, pose, path):
    o = OPTIONS[number]
    biting, flying = pose == "bite", pose == "fly"
    atlas = Atlas()
    paint(atlas, o)
    M = Model(atlas)
    M.bone("Pot", np.eye(4))
    bud = Bud(o)

    def add(name, m, cell, uv, line=S.LINE, angle=60, face=None, move=None):
        m = m.copy()
        if move is not None:
            m.apply_transform(move)
            m.fix_normals()
        M.add(name, m, cell, uv, M.rigid("Pot", len(m.vertices)), line, angle=angle, face=face)

    def strip(points, width, thick, across, fold, cell, **more):
        m, share, side = along(points, width, thick, across, fold)
        uv = np.c_[share * 0, share] if cell == "neck" else np.c_[share, side * 0.5 + 0.5]
        add("Plant", m, cell, uv, **more)

    k, hip = o["thick"], o["hip"]
    chest = hip + 0.55
    lean = -0.12 if biting else 0
    # Neck, and where the head goes.
    n = o["neck"]
    if biting:
        top = np.array([0, chest + n * 0.62, -0.55 - n * 0.42])
        neck = [(0, hip + .1, .05), (0, chest, lean), (0, chest + n * .36, .22 + lean), (0, chest + n * .62, -.10 - n * .16), top]
        head = euler_matrix(rad(3), rad(0), 0, "rxyz")
    else:
        top = np.array([0, chest + n * 0.90, -o["stoop"] * 0.75])
        neck = [(0, hip + .1, .05), (0, chest, 0), (0, chest + n * .38, .30), (0, chest + n * .74, .26 - o["stoop"] * .25), top + (0, 0, .30)]
        head = euler_matrix(rad(-6), 0, 0, "rxyz")
    head[:3, 3] = top
    if not biting:
        # The neck comes in behind and below.
        neck[-1] = (head @ (0, -0.05, 0.42, 1))[:3]
    strip(neck, [(0, .30 * k), (.16, .22 * k), (.4, .15 * k), (.85, .13 * k), (1, .17 * k)],
          [(0, .27 * k), (.16, .20 * k), (.4, .15 * k), (.85, .13 * k), (1, .17 * k)], (1, 0, 0), 0, "neck")
    # The body: a swelling the arms, legs and tail grow from.
    m = trimesh.creation.icosphere(subdivisions=3)
    m.vertices = m.vertices * (0.40 * k ** .5, 0.50, 0.37 * k ** .5) + (0, hip + 0.12, 0.04)
    if o.get("tangle"):
        m.vertices = (m.vertices - (0, hip + .12, .04)) * 1.62 * (1, .74, 1) + (0, hip - 0.08, 0.05)
        tangle(strip, hip, 1.0)
    add("Plant", m, "neck", np.c_[m.vertices[:, 0] * 0, np.clip((m.vertices[:, 1] - hip) * .5 + .4, 0, 1)])

    # Legs: long bendy leaves, one stepping out.
    reach = 0.95 if number != 2 else 0.6
    for s, step in ((1, -1), (-1, 1)):
        z = step * reach * (1.15 if biting else 0.8)
        x = 0.30 * k ** .5
        foot = x + 0.42 * k
        if flying:
            # Trailing out behind.
            strip([(x * s, hip - .05, .05), (foot * s * .95, hip - .80, .40), (foot * s * 1.0, hip - 1.30, 1.05), (foot * s * 1.2, hip - 1.35 - .25 * step, 1.80),
                   (foot * s * 1.35, hip - 1.55 - .3 * step, 2.55)],
                  [(0, .25), (.12, .24), (.4, .17), (.62, .19), (.8, .27), (.92, .15), (1, .02)], [(0, .2), (.4, .12), (.8, .07), (1, .015)], (1, 0, 0), 0, "leg")
            continue
        strip([(x * s, hip + .05, .02), (foot * s * .92, hip * .66, z * .18), (foot * s * .80, hip * .33, z * .55 + .12),
               (foot * s, .13, z + .10), (foot * s * 1.12, .07, z - .42), (foot * s * 1.2, .16, z - .92)],
              [(0, .25), (.12, .24), (.4, .17), (.62, .19), (.8, .27), (.92, .15), (1, .02)] if k < 1.3 else
              [(0, .34), (.12, .34), (.4, .25), (.62, .27), (.8, .36), (.92, .22), (1, .02)],
              [(0, .22 * k), (.4, .13 * k), (.8, .07), (1, .015)], (1, 0, -0.25 * s), 0, "leg")
    # Arms: leaves held out wide.
    for s in (1, -1):
        up = 0.75 if biting else (0.35 if s > 0 else 0.15)
        reach = 2.35 if number != 2 else 2.0
        if flying:
            # Half as big again, held out as wings.
            g = 1.5
            strip([(.12 * s, chest - .2, 0), (.9 * s * g, chest + .55, .02), (1.75 * s * g, chest + .85, .12), (2.4 * s * g, chest + .55, .35)],
                  [(0, .10), (.08, .15), (.28, .33 * g), (.52, .43 * g), (.78, .29 * g), (.93, .11 * g), (1, .01)],
                  [(0, .08), (1, .025)], (0, -.80, -.6 * s), 0.18, "leaf")
            continue
        strip([(.12 * s, chest - .12, 0), (reach * .36 * s, chest + .28 + up * .3, -.12), (reach * .72 * s, chest + .18 + up * .8, -.35),
               (reach * s, chest + .32 + up, -.62)],
              [(0, .09), (.1, .11), (.3, .33 * k ** .5), (.55, .43 * k ** .5), (.8, .27), (.93, .10), (1, .01)],
              [(0, .07), (1, .025)], (0, -.85, -.55 * s), 0.28, "leaf")
    # Tail: a leaf that rises behind and flicks.
    strip([(0, hip + .02, .22), (.05, hip - .12, .85), (.22, hip - .02, 1.5), (.30, hip + .42, 2.15), (.22, hip + .72, 2.65)],
          [(0, .17 * k), (.2, .13 * k), (.42, .20), (.66, .36), (.86, .20), (1, .01)],
          [(0, .16 * k), (.3, .09 * k), (.6, .04), (1, .015)], (1, 0, 0), 0.22, "leaf")

    # Lap-lap, hung on a stem tied round the hips.
    size = o.get("shard", 0.66 + 0.10 * (k - 1))
    drop = 0.12 if o.get("tangle") else 0
    for front in (True, False):
        place = np.diag([size, size, size, 1.0])
        place[:3, 3] = (0, hip + 0.30 + drop - S.POT_H * size, 0)
        swing = rotation_matrix(rad(9 if front else -10), (1, 0, 0), (0, hip + .3, 0))
        for m in lap(front, -0.02 if front else 0.16):
            add("Pot", m, "pot", S.pot_uv(m), angle=45, move=swing @ place)
    ring = [(math.sin(a) * 1.0 * size, hip + .20 + .04 * math.sin(3 * a), -math.cos(a) * 1.0 * size) for a in np.linspace(0, 2 * math.pi, 25)]
    for part in () if o.get("tangle") else (ring[4:9], ring[16:21]):
        strip(part, [(0, .05), (1, .05)], [(0, .05), (1, .05)], (0, 1, 0), 0, "neck", line=.018)

    # Petals.
    for petal in o["petals"]:
        m, g, outside = sheet(bud.grid(petal, biting), 0.032)
        x = np.clip(g[:, 1] * 0.5 + 0.5, .02, .98) * 0.5
        add("Plant", m, "bud", np.c_[np.where(outside > 0.5, 0.5 + x, x), g[:, 0]], angle=55, move=head)
    # Eyes, carried by the top petal (or one on each of the top two).
    e = o["eye"]
    # As the petals open the eyes shut and flatten into them, so a bite shows
    # none.
    for s in () if biting else (1, -1):
        petal = o["petals"][0 if (not e.get("own") or s > 0) else 1]
        # Across a petal runs anticlockwise: to the plant's left on top.
        q = -s * e["q"]
        f = bud.frame(petal, False, e["s"], q)
        look = unit(FRONT * 0.95 + f[:3, 2] * (1 if f[1, 2] > 0 else -1) * 0.55 + np.array([0.22 * s, -0.25, 0]))
        z = -look
        x = unit(np.cross((0, 1, 0), z))
        place = np.eye(4)
        place[:3, 0], place[:3, 1], place[:3, 2] = x, np.cross(z, x), z
        place[:3, 3] = f[:3, 3] - f[:3, 2] * (1 if f[1, 2] > 0 else -1) * e["r"] * 0.38
        place = place @ rotation_matrix(rad(e["tilt"] * s), (0, 0, 1))
        for name, m, cell, uv, line in eye(o, s):
            add(name, m, cell, uv, line=line, move=head @ place)
    # Little leaves where the neck joins, and behind them a crest.
    for i in range(6):
        a = i / 6 * 2 * math.pi + .3
        out = np.array([math.cos(a), math.sin(a), 0])
        base = np.array([0, 0.02, 0.46])
        far = 0.50 if not o.get("crest") or math.sin(a) < 0.2 else 0.95
        pts = [base + out * .06, base + out * .30 + (0, 0, -.02), base + out * far + (0, 0, .02 + (.25 if far > .6 else -.12))]
        pts = [(head @ np.r_[p, 1])[:3] for p in pts]
        cell = "leaf"
        strip(pts, [(0, .10), (.45, .16), (1, .01)], [(0, .05), (1, .02)], np.cross(out, (0, 0, 1)), 0.2, cell, line=.018)

    def fang(at, out, down, length, radius):
        t, share = S.tooth(np.array(at, float), unit(np.array(out, float)), down, length, radius)
        add("Plant", t, "tooth", np.c_[share * 0 + .5, share], line=.008, angle=80, face=(0, .6, -.8), move=head)

    if o.get("fangs") and not biting:
        # Teeth poke out between the shut petals.
        lower = o["petals"][4]
        for s in (1, -1):
            for i, sh in enumerate((.50, .60, .70, .79, .87)):
                p = bud.shut(o["petals"][4], np.array(sh), np.array(-0.92))
                p = p * (s, 1, 1)
                fang(p, (s * .8, 0, -.4), -1, (.34 if i % 2 else .27), .042)
    if biting:
        # The Seedling's own mouth, reaching out of the flower on a stalk.
        reach = o.get("stalk", 1.05)
        small = o.get("mouth", 1)
        mouth = np.diag([small, small, small, 1.0])
        mouth[:3, 3] = (0, 0.05, -reach)
        gape = 62
        tip = euler_matrix(rad(gape * .42), 0, 0, "rxyz")
        jaw = np.eye(4)
        jaw[:3, 3] = S.JAW_HINGE
        jaw = jaw @ euler_matrix(rad(-gape), 0, 0, "rxyz")
        back = np.eye(4)
        back[:3, 3] = -S.JAW_HINGE
        jaw = jaw @ back
        for upper in (True, False):
            move = head @ mouth @ tip @ (np.eye(4) if upper else jaw)
            m, uv = S.half_head(upper)
            add("Plant", m, "skin" if upper else "chin", uv, angle=55, move=move)
            for t, share in S.teeth(upper):
                add("Plant", t, "tooth", np.c_[share * 0 + .5, share], line=.008, angle=80, face=(0, .6, -.8), move=move)
        m = trimesh.creation.uv_sphere(radius=1, count=[12, 20])
        m.merge_vertices()
        m.vertices = m.vertices * (.76, .27, .27) + S.JAW_HINGE
        add("Plant", m, "chin", np.full((len(m.vertices), 2), (.5, .96)), move=head @ mouth @ tip)
        pts = [(head @ mouth @ tip @ jaw @ np.r_[p, 1])[:3] for p in [(0, -.12, -.35), (0, -.02, -.75), (0, .10, -1.1), (0, .02, -1.45)]]
        strip(pts, [(0, .28 * small), (.6, .30 * small), (.85, .22 * small), (1, .05)], [(0, .06), (1, .03)], (1, 0, 0), -0.12, "tongue", line=.014)
        if "stalk" in o:
            # A neck of its own, out of a cup in the middle of the flower.
            ways = [(0, .02, .45), (0, .02, -.25), (.05, -.20, -reach * .48), (0, -.12, -reach * .80), (0, .03, -reach + .05)]
            pts = [(head @ np.r_[p, 1])[:3] for p in ways]
            strip(pts, [(0, .24), (.12, .27), (.25, .17), (.6, .125), (.88, .14), (1, .24)],
                  [(0, .24), (.12, .27), (.25, .17), (.6, .125), (.88, .14), (1, .18)], (1, 0, 0), 0, "neck")
        else:
            pts = [(head @ np.r_[p, 1])[:3] for p in [(0, .02, .45), (0, .0, -.1), (0, .04, -reach + .15)]]
            strip(pts, [(0, .20), (.5, .24), (1, .34)], [(0, .20), (.5, .22), (1, .24)], (1, 0, 0), 0, "neck")
    return M.export(path, {})


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        for pose in ("shut", "bite") + (("fly",) if number == 5 else ()):
            info = build(number, pose, f"{out}/option{number}-{pose}.glb")
            print(number, pose, info["triangles"])
