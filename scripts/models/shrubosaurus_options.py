"""Rough options for Shrubosaurus, the level 4 plant (Wylie's brief and
sketches, 2026-12-23; models/plants/art/shrubosaurus-sketch-*.png). Still
figures to choose a design from: the moving model is built once one is chosen.

Wylie: the first of the bigger, slower plants. Saplodocus's mouth petals fold
back down into a skirt, more orange but with the same splotches. The two arms
with mouths are tentacles, or smaller necks. Four leaf legs come from beneath
the skirt; no tail. The head is more like a toad's, longer than wide, almost
smooth, with the Seedling's long teeth, eyes in small bulbs on the sides that
face forward, and a jaw that opens like a reptile's. In flight the two side
petals are wings. Under the petals is a knot of vine and wood.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs
with PRE=shrubosaurus-option COLS=2 VIEWS=shut4,front4,open4,fly4:
  python3 scripts/models/shrubosaurus_options.py OUT_DIR
Writes option<N>-shut.glb, -bite.glb and -fly.glb. Front is -Z, y 0 the ground.
"""
import math
import os
import sys

import numpy as np
import trimesh
from scipy.interpolate import PchipInterpolator
from trimesh.transformations import euler_matrix, rotation_matrix

import budteryx_options as B
import build_seedling as S
import saplodocus_options as P
from budteryx_options import FRONT, along, curve, rad, sheet, unit
from saplodocus_options import facing, repaint, ringed, spike, tube
from skin_kit import Atlas, Model, blob, mix

# Skirt petals: which way each points (degrees from the front, + is the
# plant's right). The two called wings lift in flight.
FIVE = dict(ways=(0, 76, -76, 146, -146), wings=(1, 2))
# How a hanging petal leans along its length: (share, degrees above level).
HANG = [(0, 34), (.18, 6), (.42, -48), (.72, -66), (.88, -40), (1, -4)]
OPTIONS = {
    # Closest to the sketches.
    1: dict(FIVE, head=dict(long=2.05, wide=.66, snout=.47, tall=.40, blunt=.30, size=1.12),
            eye=dict(at=(.50, .36, -.60), r=.25, bulge=(.27, .25, .33), tilt=16, out=.42),
            neck=[(0, .1, .05), (0, 1.0, .34), (0, 2.0, .30), (0, 2.9, -.35)], thick=.40, hip=3.0,
            petal=dict(long=2.75, half=1.02, lean=HANG), leaves=6, leaf_long=1.05,
            arms="pod", arm=[(1, 1.0, .75, -.45), (-1, 1.0, .45, -.55)], arm_size=.60,
            leg=1.0, stance=1.0, knot=(.80, .62, .80)),
    # Heavy toad: a broad blunt head on a short neck, over a wide skirt.
    2: dict(FIVE, head=dict(long=1.80, wide=.98, snout=.80, tall=.46, blunt=.46, size=1.22),
            eye=dict(at=(.70, .47, -.62), r=.29, bulge=(.33, .31, .38), tilt=20, out=.38),
            neck=[(0, .1, .05), (0, .75, .28), (0, 1.45, .12), (0, 2.0, -.55)], thick=.62, hip=2.85, throat=True,
            petal=dict(long=2.95, half=1.28, lean=[(0, 40), (.2, 14), (.45, -36), (.75, -64), (.9, -48), (1, -20)]), leaves=8, leaf_long=.75,
            arms="trap", arm=[(1, 1.22, 1.0, -.30), (-1, 1.22, .70, -.15)], arm_size=.62,
            leg=1.32, stance=1.12, knot=(1.0, .68, .98)),
    # Long neck, crocodile snout, and a skirt in two layers.
    3: dict(ways=(0, 72, -72, 144, -144), wings=(1, 2), under=(36, -36, 108, -108, 180),
            head=dict(long=2.45, wide=.58, snout=.36, tall=.34, blunt=.24, size=1.02),
            eye=dict(at=(.43, .33, -.56), r=.23, bulge=(.24, .23, .30), tilt=22, out=.46),
            neck=[(0, .1, .0), (0, 1.1, .50), (0, 2.45, .55), (0, 3.65, -.35)], thick=.34, hip=2.95, wound=True,
            petal=dict(long=2.35, half=.80, lean=[(0, 40), (.2, 8), (.45, -42), (.7, -58), (.85, 0), (1, 60)]), leaves=5, leaf_long=1.3,
            arms="trap", arm=[(1, 1.3, 1.25, -.55), (-1, 1.3, .80, -.75)], arm_size=.50, curl=.55,
            leg=.88, stance=1.15, knot=(.74, .74, .74)),
    # The splotches climb the neck, and the tentacles are small copies of the
    # head. Ragged petals, an underbite and thorny vines.
    4: dict(ways=(28, -28, 84, -84, 140, -140), wings=(2, 3),
            head=dict(long=2.05, wide=.80, snout=.60, tall=.40, blunt=.36, size=1.14, under=.16),
            eye=dict(at=(.60, .42, -.66), r=.25, bulge=(.29, .28, .34), tilt=26, out=.40),
            neck=[(0, .1, .05), (0, .9, .46), (0, 1.75, .36), (0, 2.45, -.55)], thick=.50, hip=3.0, wound=True, thorns=True, spotted=True,
            petal=dict(long=2.75, half=.92, lean=HANG, ragged=True), leaves=6, leaf_long=.9,
            arms="head", arm=[(1, 1.1, .95, -.70), (-1, 1.1, .50, -.60)], arm_size=.46,
            leg=1.12, stance=1.05, knot=(.90, .66, .90)),
}
# Draft 2 (Wylie chose 3, with edits): a wider, shorter mouth, bigger fly traps
# and petals, a plain swirl of vines underneath, and leaves from the back of
# the head down the neck.
OPTIONS[5] = dict(
    OPTIONS[3], head=dict(long=2.02, wide=.74, snout=.58, tall=.38, blunt=.32, size=1.08),
    eye=dict(at=(.54, .37, -.60), r=.25, bulge=(.27, .25, .32), tilt=20, out=.42),
    petal=dict(OPTIONS[3]["petal"], long=2.68, half=.94), arm_size=.62, plain=True, mane=7,
)
# In flight: the wings, and the petals that only lift and flap a bit.
WING = [(0, 30), (.3, 22), (.6, 4), (.85, -14), (1, -4)]
LIFT = [(0, 34), (.2, 10), (.5, -22), (.8, -34), (1, 0)]
GAPE = 46                                         # how far the jaw drops
HINGE = np.array([0, .05, -.34])


class Head:
    """A toad's head, longer than wide, in its own space: the neck joins at
    the origin and the snout points along -Z."""

    def __init__(self, o, eyes=True):
        self.h, self.e, self.eyes = o["head"], o["eye"], eyes

    def mouth_y(self, z):
        """The mouth line: level at the snout, up a little at its corners."""
        t = np.clip((-np.asarray(z, float) + HINGE[2]) / (self.h["long"] + HINGE[2]), 0, 1)
        return -.05 + .12 * (1 - t) ** 2.2 + .03 * t ** 3

    def field(self, x, y, z):
        h, ax = self.h, np.abs(x)
        long = h["long"]
        d = S.ellipsoid(x, y, z, (0, .07, -.46), (h["wide"], h["tall"], .72))
        mid = S.ellipsoid(x, y, z, (0, .03, -long * .55), ((h["wide"] + h["snout"]) * .5, h["tall"] * .78, long * .36))
        tip = S.ellipsoid(x, y, z, (0, .01, -long + h["blunt"] * 1.25), (h["snout"], h["tall"] * .66, h["blunt"] * 1.25))
        d = S.join(S.join(d, mid, .22), tip, .24)
        if self.eyes:
            x0, y0, z0 = self.e["at"]
            d = S.join(d, S.ellipsoid(ax, y, z, (x0, y0 - .05, z0 + .16), self.e["bulge"]), .16)
            # Nostrils: two small bumps.
            d = S.join(d, S.ellipsoid(ax, y, z, (h["snout"] * .34, h["tall"] * .60, -long + h["blunt"] * .75), (.09, .07, .11)), .08)
        # The lips stand out a little.
        lip = .055 * np.exp(-((y - self.mouth_y(z)) / .07) ** 2) * np.clip((HINGE[2] - z) / .25, 0, 1)
        return d - lip

    def half(self, upper, faces):
        def field(x, y, z):
            d, m = self.field(x, y, z), self.mouth_y(z)
            low = np.maximum(y - m, z - HINGE[2])               # the jaw's share of the head
            low = np.maximum(low, -.62 - z * 0 - .5)
            roof = .20 * np.clip(1 - (x / (self.h["wide"] * .95)) ** 2, 0, 1)
            if upper:
                hollow = np.maximum(np.maximum(d + .11, m - y - .5), np.maximum(y - m - roof, z - HINGE[2] - .06))
                d = S.meet(d, -(low - .004), .05)
                if self.eyes:
                    x0, y0, z0 = self.e["at"]
                    far = np.sqrt((np.abs(x) - x0) ** 2 + (y - y0) ** 2 + (z - z0) ** 2)
                    hollow = np.maximum(hollow, self.e["r"] * 1.15 + .05 - far)
            else:
                hollow = np.maximum(d + .10, m - y - roof * .9)
                d = S.meet(S.meet(d, y - m + .004, .05), z - HINGE[2] - .10, .10)
            return S.meet(d, -hollow, .05)

        w, long = self.h["wide"] + .45, self.h["long"]
        m = blob(field, (-w, -.85, -long - .2), (w, 1.1, .45), .034, faces)
        x, y, z = m.vertices.T
        deep = np.maximum(-self.field(x, y, z), 0)
        share = np.clip(np.abs(y - self.mouth_y(z)) / .42, 0, 1)
        share = np.maximum(share, np.clip((z - HINGE[2]) / .12, 0, 1) * .6)      # no lip behind the mouth
        v = np.where(deep < .014, .3 * (1 - share), .34 + (deep - .014) * 2.4)
        v = np.where(v > .5, .52 + .45 * np.clip((z + long * .8) / (long * .6), 0, 1), v)
        u = np.clip(.5 + np.arctan2(x, .25 - z) / math.pi, 0, 1)
        return m, np.c_[u, v]

    def lip(self):
        """The mouth's edge from above: one corner, the snout, the other."""
        from skimage.measure import find_contours
        long = self.h["long"]
        xs, zs = np.arange(-1.5, 1.5, .012), np.arange(-long - .3, .9, .012)
        x, z = np.meshgrid(xs, zs, indexing="ij")
        c = max(find_contours(self.field(x, self.mouth_y(z), z), -.05), key=len)[:-1]
        p = np.c_[-1.5 + c[:, 0] * .012, -long - .3 + c[:, 1] * .012]
        p = np.roll(p, -int(np.argmax(p[:, 1])), axis=0)
        p = p[p[:, 1] < HINGE[2] - .12]
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        return p, s

    def teeth(self, upper, gap=.225):
        line, s = self.lip()
        n = int(s[-1] / gap) // 2 * 2 + 1
        out = []
        for k in range(n - (not upper)):
            q = (k + (.5 if upper else 1)) / n
            i = int(np.argmin(np.abs(s / s[-1] - q)))
            a, b = line[max(i - 6, 0)], line[min(i + 6, len(line) - 1)]
            t = (b - a) / np.linalg.norm(b - a)
            side = np.array([t[1], 0, -t[0]])
            at = np.array([line[i][0], float(self.mouth_y(line[i][1])), line[i][1]])
            if side @ (at - (0, 0, -self.h["long"] * .5)) < 0:
                side = -side
            front = 1 - abs(q - .5) * 2
            long = (.24 + .26 * front ** .7) * (1.16 if k % 2 else .86) * (1 if upper else .86)
            tusk = self.h.get("under", 0) if not upper and .22 < abs(q - .5) * 2 < .36 else 0
            sign = -1 if upper else 1
            out.append(S.tooth(at - np.array([0, sign * .05, 0]) + side * tusk * .25, side, sign, long + .05 + tusk * 1.6, .040 + .012 * front + tusk * .10))
        return out


HEADS = {}


def put_head(add, o, place, gape, eyes=True, number=0):
    """The head with its jaw dropped `gape` degrees."""
    key = (number, eyes)
    if key not in HEADS:
        h = Head(o, eyes)
        HEADS[key] = [(h.half(u, (5200 if u else 3600) if eyes else (1500 if u else 1100)), h.teeth(u, .225 if eyes else .36)) for u in (True, False)]
    size = np.linalg.norm(place[:3, 0])
    jaw = trimesh.transformations.translation_matrix(HINGE) @ rotation_matrix(rad(-gape), (1, 0, 0)) @ trimesh.transformations.translation_matrix(-HINGE)
    for upper, ((m, uv), teeth) in zip((True, False), HEADS[key]):
        move = place if upper else place @ jaw
        add("Plant", m, "skin" if upper else "chin", uv, line=S.LINE, angle=55, move=move)
        for t, share in teeth:
            add("Plant", t, "tooth", np.c_[share * 0 + .5, share], line=.009, angle=80, face=(0, .6, -.8), move=move)
    h = o["head"]
    # The corners of the jaw, and the skin stretched between the two halves.
    m = trimesh.creation.uv_sphere(radius=1, count=[14, 22])
    m.merge_vertices()
    m.vertices = m.vertices * (h["wide"] * .90, h["tall"] * .66, .30) + HINGE + (0, -.07, .10)
    add("Plant", m, "chin", np.c_[m.vertices[:, 0] * 0 + .5, np.full(len(m.vertices), .1)], line=S.LINE, move=place)
    if gape > 12:
        m = trimesh.creation.uv_sphere(radius=1, count=[14, 22])
        m.merge_vertices()
        m.vertices = m.vertices * (h["wide"] * .70, h["tall"] * .62, .16) + HINGE + (0, -.08, -.10)
        add("Plant", m, "chin", np.c_[m.vertices[:, 0] * 0 + .5, np.full(len(m.vertices), .97)], line=0, move=place)
        for s in (1, -1):
            edge = []
            for part in np.linspace(0, 1, 9):
                turn = rotation_matrix(rad(-gape * part), (1, 0, 0), HINGE)
                z = np.linspace(HINGE[2] + .06, HINGE[2] - .52 * (1 - .75 * math.sin(part * math.pi)), 9)
                x = np.interp(z, [-1.6, -.9, -.3], [(h["wide"] + h["snout"]) * .44, h["wide"] * .84, h["wide"] * .90])
                pts = np.c_[x * s * (1 - .10 * math.sin(part * math.pi)), z * 0 + HINGE[1] - .02, z, z * 0 + 1]
                edge.append((turn @ pts.T).T[:, :3])
            m, g, _ = sheet(np.array(edge), .022)
            add("Plant", m, "chin", np.c_[g[:, 0] * 0 + .5, np.full(len(g), .60)], line=S.LINE, move=place)
    if eyes or gape > 12:
        # The tongue lies along the jaw.
        far = h["long"]
        pts = [(place @ jaw @ np.r_[p, 1])[:3] for p in [(0, -.16, -.40), (0, -.10, -far * .42), (0, -.02, -far * .62), (0, -.06, -far * .80)]]
        w = h["snout"] * .52 * size
        m, share, side = along(pts, [(0, w), (.6, w * 1.05), (.88, w * .75), (1, w * .15)], [(0, .06 * size), (1, .03 * size)], place[:3, 0], -.12)
        add("Plant", m, "tongue", np.c_[share, side * .5 + .5], line=.014)
    if not eyes:
        return
    e = o["eye"]
    for s in (1, -1):
        at = np.array(e["at"]) * (s, 1, 1)
        look = unit(FRONT + np.array([e["out"] * s, .02, 0]))
        spot = facing(look, at=at, roll=e["tilt"] * s)
        for name, m, cell, uv, line in B.eye(dict(eye=dict(e, half=62, pupil="slit")), s):
            add(name, m, "lid" if cell == "budlid" else cell, uv, line=line, move=place @ spot)


def paint(atlas, o):
    B.paint(atlas, dict(P.LOOK, eye=dict(pupil="slit", iris=((255, 226, 70), (236, 128, 16)))))

    def bud(u, v):
        # The same splotches, on a deeper orange. u: 0 to 0.5 across the face
        # that shows (once the inside of the mouth), then the underside.
        top = u < .5
        x = np.where(top, u * 4 - 1, (u - .5) * 4 - 1)
        c = np.array(mix((252, 164, 44), (238, 108, 22), np.clip(v / .55, 0, 1)))
        c = c + (np.array((214, 74, 20.0))[:, None, None] - c) * np.clip((v - .62) / .38, 0, 1)
        c = c * (1 - .22 * np.clip((np.abs(x) - .72) / .28, 0, 1))
        c = np.where((np.abs(x) < .025) & (v < .94), c * .80, c)
        under = np.array(mix((236, 104, 48), (255, 164, 66), np.clip(v / .8, 0, 1)))
        rng = np.random.default_rng(4)
        for px, pv, pr, long in zip(rng.uniform(-.85, .85, 64), rng.uniform(.10, .92, 64), rng.uniform(.012, .034, 64), rng.uniform(1.0, 1.9, 64)):
            far = np.hypot((x - px) * .40, (v - pv) / long) + .006 * np.sin(np.arctan2(v - pv, x - px) * 3 + px * 9)
            c = np.where(far < pr, np.array((132, 28, 18.0))[:, None, None], c)
            under = np.where(far < pr * .8, np.array((140, 34, 24.0))[:, None, None], under)
        return np.where(top, c, under)

    def bark(u, v):
        grain = np.sin(v * 38 + np.sin(u * 30) * 1.2) * .5 + np.sin(v * 19 + np.sin(u * 17 + 2) * 1.8) * .5
        c = np.array(mix((104, 66, 38), (158, 108, 64), np.clip(.55 + grain * .45, 0, 1)))
        return np.where(grain < -.72, c * .68, c)

    def vine(u, v):
        c = np.array(mix((70, 140, 44), (126, 190, 62), np.clip(.5 + .5 * np.sin(v * 6.28), 0, 1)))
        return np.where(np.abs(np.sin(u * 44 + np.sin(v * 6.28))) < .07, c * .78, c)

    def stem(u, v):
        # The neck. u: along it from the skirt. v: 0 at the throat, 1 at the back.
        c = np.array(mix((150, 206, 92), (74, 156, 56), np.clip((v - .12) / .35, 0, 1)))
        if o.get("spotted"):
            rng = np.random.default_rng(7)
            for pu, pv in zip(rng.uniform(.04, 1, 70) ** 1.15 * .9, rng.uniform(0, 1, 70)):
                c = np.where(np.hypot(u - pu, (v - pv) * .36) < .029 * (1.05 - pu), np.array((132, 34, 18.0))[:, None, None], c)
        return c

    repaint(atlas, "bud", bud)
    repaint(atlas, "pot", bark)
    repaint(atlas, "petal", vine)
    repaint(atlas, "neck", stem)
    repaint(atlas, "soil", lambda u, v: np.array(mix((44, 4, 16), (190, 36, 52), v)))


def skirt(way, long, half, lean, top, ring=.34, ragged=False, sway=0.0, n=40, k=17):
    """One petal from the ring round the neck's foot, as places
    [along][across]; `way` in degrees from the front."""
    s, q = np.meshgrid(np.linspace(0, 1, n), np.linspace(-1, 1, k), indexing="ij")
    a = rad(way)
    out, side = np.array([math.sin(a), 0, -math.cos(a)]), np.array([math.cos(a), 0, math.sin(a)])
    t = np.linspace(0, 1, 201)
    ang = np.interp(t, *zip(*lean))
    ang = np.radians(np.convolve(np.pad(ang, 15, "edge"), np.ones(31) / 31, "valid"))
    far, high = np.cumsum(np.cos(ang)) * long / 200, np.cumsum(np.sin(ang)) * long / 200
    f, g, b = np.interp(s, t, far), np.interp(s, t, high), np.interp(s, t, ang)
    w = np.interp(s, [0, .08, .22, .42, .60, .78, .90, .97, 1], [.30, .42, .76, 1.0, .94, .62, .30, .10, .02]) * half
    if ragged:
        w = w * (1 - .16 * (np.abs(((s * 6) % 1) - .5) * 2) * (s > .3) * (np.abs(q) > .85))
    # Domed across, like a petal: the edges turn under.
    cup = .30 * w * q * q + .035 * np.sin(s * 11 + way) * q * s
    f, g = f + cup * np.sin(b), g - cup * np.cos(b)
    return np.array([0, top, 0]) + out * (ring + f)[..., None] + side * (w * q + sway * s ** 2)[..., None] + np.array([0, 1.0, 0]) * g[..., None]


def build(number, pose, path):
    o = OPTIONS[number]
    biting, flying = pose == "bite", pose == "fly"
    atlas = Atlas()
    paint(atlas, o)
    M = Model(atlas)
    M.bone("Pot", np.eye(4))
    rng = np.random.default_rng(number)

    def add(name, m, cell, uv, line=S.LINE, angle=60, face=None, move=None):
        m = m.copy()
        if move is not None:
            m.apply_transform(move)
            m.fix_normals()
        M.add(name, m, cell, uv, M.rigid("Pot", len(m.vertices)), line, angle=angle, face=face)

    def strip(points, width, thick, across, fold, cell, **more):
        m, share, side = along(points, width, thick, across, fold)
        add("Plant", m, cell, np.c_[share, side * .5 + .5], **more)

    def vine(points, r, brown, line=.02, thorns=None, **more):
        keys = r if isinstance(r, list) else [(0, r * .35), (.08, r), (.9, r), (1, r * .3)]
        m, uv, mid = tube(points, keys, **more)
        add("Plant", m, "pot" if brown else "petal", uv, line=line, angle=80)
        for i in range(6, len(mid) - 6, 11) if thorns is not None else ():
            t = unit(mid[i + 1] - mid[i - 1])
            away = mid[i] - thorns(mid[i])
            away = unit(away - t * (away @ t) + rng.normal(0, .2, 3))
            m, uv = spike(mid[i] + away * .04, away, t, .22, .05)
            add("Plant", m, "root", uv, line=.012, angle=80)

    def stalk(points, keys, back):
        """A smooth neck, paler down the side away from `back`."""
        m, uv, line = tube(points, keys, sections=20, count=60)
        n = np.asarray(m.vertex_normals)
        add("Plant", m, "neck", np.c_[uv[:, 0], np.clip(.5 + .5 * n @ unit(np.array(back, float)), 0, 1)], angle=80)
        return line

    hip, k = o["hip"], o["thick"]
    # The neck, thick at the foot, and the head on it.
    neck = [np.array(p, float) + (0, hip, 0) for p in o["neck"]]
    if biting:
        neck = [p + np.array([0, -.10, -.20]) * i for i, p in enumerate(neck)]
    if flying:
        neck = [p + np.array([0, -.22 * i, -.30 * i]) for i, p in enumerate(neck)]
    size = o["head"]["size"]
    tilt = 16 if biting else -8 if not flying else -2
    head = euler_matrix(rad(tilt), rad(0), 0, "rxyz") @ np.diag([size, size, size, 1.0])
    head[:3, 3] = neck[-1] + FRONT * .25
    neck[-1] = (head @ (0, -.02, .10, 1))[:3]
    neck.insert(len(neck) - 1, (head @ (0, -.10, .52, 1))[:3] + (0, -.16, 0))
    nw = [(0, k * 1.45), (.18, k * 1.12), (.5, k * .88), (.85, k * .84), (1, k * .92)]
    line = stalk(neck, nw, (0, .5, 1))
    if o.get("throat"):
        # A toad's loose throat.
        m = trimesh.creation.uv_sphere(radius=1, count=[14, 22])
        m.merge_vertices()
        m.vertices = m.vertices * (.72, .36, .42) + (0, -.40, .10)
        add("Plant", m, "chin", np.c_[m.vertices[:, 0] * 0 + .5, np.full(len(m.vertices), .08)], move=head)
    if o.get("wound"):
        r = .055 if not o.get("thorns") else .07
        middle = lambda p: line[np.argmin(np.linalg.norm(line - p, axis=1))]
        vine(ringed(neck, nw, nw, (1, 0, 0), .05, .80 if number == 3 else .55, 4.6 if number == 3 else 2.6, r), r, True, thorns=middle if o.get("thorns") else None)
    put_head(add, o, head, GAPE if biting else 0, number=number)
    # Leaves from the back of the head down the neck, each over the next.
    for i in range(o.get("mane", 0)):
        q = i / (o["mane"] - 1)
        if i == 0:
            base = (head @ (0, o["head"]["tall"] * .92, .02, 1))[:3]
            down = unit((head @ (0, -.80, 1, 0))[:3])
            back = unit((head @ (0, 1, .80, 0))[:3])
        else:
            j = int((.99 - .60 * q) * (len(line) - 1))
            down = -unit(line[j + 1] - line[j - 1])
            back = unit(np.cross((1, 0, 0), down))
            back = back * (1 if back[2] > 0 else -1)
            base = line[j] + back * np.interp(j / (len(line) - 1), *zip(*nw)) * .85
        long, w = 1.0 - .30 * q, .27 - .07 * q
        lean, up = .10 * (-1) ** i, .75 if i < 2 else 1
        strip([base, base + back * .20 * long * up + down * .22 * long, base + back * .34 * long * up + down * .62 * long + (lean * .5, 0, 0), base + back * .62 * long * up + down * 1.0 * long + (lean, 0, 0)],
              [(0, .10), (.4, w), (.75, w * .62), (1, .01)], [(0, .05), (1, .014)], (1, 0, 0), .22, "leaf", line=.018)

    # The knot of vines and wood under the skirt.
    big = np.array(o["knot"])
    mid = np.array([0, hip - .52, .0])
    m = trimesh.creation.icosphere(subdivisions=3)
    m.vertices = m.vertices * big * .92 + mid
    add("Plant", m, "pot", np.full((len(m.vertices), 2), .5), line=0)
    ball = lambda a, y, far: mid + big * far * (math.sin(a) * math.sqrt(max(1 - y * y, 0)), y, -math.cos(a) * math.sqrt(max(1 - y * y, 0)))
    if o.get("plain"):
        # One neat swirl: fat vines, green and brown in turn, that wind down
        # from the rim and meet underneath.
        for i in range(8):
            a = 2 * math.pi * i / 8
            vine([ball(a + 1.5 * (1 - v) / 2, v, 1.0) for v in np.linspace(.75, -.985, 16)], [(0, .12), (.35, .27), (.65, .25), (.88, .12), (1, .05)], i % 2 == 0, sections=12)
    for i in range(0 if o.get("plain") else 15):
        a, turn = 2.4 * i, rng.uniform(2.4, 4.2) * (1 if i % 2 else -1)
        y0, y1 = (.85, -.96) if i % 3 else (rng.uniform(-.7, .1), rng.uniform(-.9, .3))
        q = np.linspace(0, 1, 13)
        vine([ball(a + turn * v, np.clip(y0 + (y1 - y0) * v + .10 * math.sin(v * 8 + i), -.97, .9), 1.0 + .07 * (i % 3)) for v in q],
             rng.uniform(.10, .18), i % 5 not in (0, 3), thorns=(lambda p: mid) if o.get("thorns") and i % 4 == 1 else None)
    # Loose ends hang from it.
    for i in range(0 if o.get("plain") else 6):
        a = 6.28 * i / 6 + .4
        p = ball(a, -.80, 1.0)
        out = unit(np.array([math.sin(a), 0, -math.cos(a)]))
        drop = rng.uniform(.28, .55)
        vine([p, p + out * .08 + (0, -drop * .5, 0), p + out * .20 + (0, -drop, 0), p + out * .30 + (0, -drop * .8, 0)], [(0, .07), (.6, .045), (1, .012)], i % 2 == 0, line=.015)

    # Four leaf legs. In the walk the feet move in pairs, corner to corner.
    g, wide = o["leg"], o["stance"]
    for s in (1, -1):
        for front in (True, False):
            step = (.30 if (s > 0) == front else -.30) * (0 if flying else 1)
            ahead = -1 if front else 1
            root = mid + big * (.62 * s, -.35, .55 * ahead)
            if flying:
                # Trailing behind, spread like a frog's.
                trail = 1.0 if front else 1.6
                pts = [root, root + (.50 * s, -.50, .35), root + (.72 * s, -.95, .85 * trail), root + (1.0 * s, -.95, 1.45 * trail), root + (1.05 * s, -1.30, 1.95 * trail)]
            else:
                foot = np.array([(1.62 if front else 1.55) * s * wide, 0, ahead * 1.18 * wide - step])
                y = root[1]
                bow = .07 / max(g, .9) ** 3                  # a wide leaf creases if it bends much sideways
                pts = [root, root + (foot - root) * (.42, 0, .42) + (0, -.16 * y, 0), np.array([foot[0] * (.83 + bow), y * .50, foot[2] * .88 + .06]),
                       np.array([foot[0] * (.93 - bow), .20 * y, foot[2] * .92 + .16]), foot + (0, .13, .02), foot + (.05 * s, .09, -.42), foot + (.12 * s, .18, -.86)]
            half = [(0, .24 * g), (.15, .22 * g), (.32, .18 * g), (.54, .40 * g), (.70, .27 * g), (.80, .22 * g), (.90, .25 * g), (.96, .13 * g), (1, .02)]
            # Rounded off, so the leaf has no corners.
            half = [(q, float(PchipInterpolator(*zip(*half))(q))) for q in np.linspace(0, 1, 40)]
            thick = [(0, .23 * g), (.3, .17 * g), (.6, .12 * g), (.85, .07), (1, .015)]
            across = (1, 0, .35 * s * ahead)
            strip(pts, half, thick, across, .05, "leg")
            r = .07 * g ** .5
            vine(ringed(pts, half, thick, across, *((.10, .27, 1.6) if o.get("plain") else (.02, .34, 2.6)), r, start=s + front), r, True)

    # The skirt. Its petals start in a ring round the foot of the neck.
    p = o["petal"]
    top = hip + .06
    def petal(way, long, half, lean, y, ring, **more):
        m, uv, first = sheet(skirt(way, long, half, lean, y, ring, ragged=p.get("ragged"), **more), .038)
        x = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        up = first > .5
        n = np.asarray(m.vertex_normals)[(uv[:, 0] < .3) & (uv[:, 0] > .1) & (np.abs(uv[:, 1]) < .5) & up]
        if n[:, 1].mean() < 0:
            up = ~up
        add("Plant", m, "bud", np.c_[np.where(up, x, .5 + x), uv[:, 0]], angle=55)

    for i, way in enumerate(o.get("under", ())):
        lean = [(a, b - 6) for a, b in p["lean"]] if not flying else [(a, b - 14) for a, b in LIFT]
        petal(way, p["long"] * 1.12, p["half"] * .95, lean, top - .10, k * .9)
    for i, way in enumerate(o["ways"]):
        lean, long, half = p["lean"], p["long"], p["half"]
        if flying:
            lean = WING if i in o["wings"] else LIFT
            long, half = (long * 1.12, half * 1.08) if i in o["wings"] else (long, half)
        flop = (0, 5, -5, 6, -4, 3)[i]
        petal(way, long, half, [(a, b + flop * a) for a, b in lean], top + .035 * (i % 2), k * .95, sway=(.10, -.12, .14, -.10, .12, -.1)[i])

    # Small leaves standing up round the foot of the neck.
    n = o["leaves"]
    for i in range(n):
        a = 2 * math.pi * (i + .5) / n
        out, side = np.array([math.sin(a), 0, -math.cos(a)]), np.array([math.cos(a), 0, math.sin(a)])
        long = o["leaf_long"] * (1, .82, .92)[i % 3]
        base = np.array([0, hip + .12, .10]) + out * k * 1.3
        strip([base, base + out * .14 * long + (0, .40 * long, 0), base + out * .34 * long + (0, .78 * long, 0), base + out * .66 * long + (0, 1.02 * long, 0)],
              [(0, .10), (.45, .24 * long ** .5), (.8, .14), (1, .01)], [(0, .05), (1, .014)], side, .22, "leaf", line=.018)

    # The tentacles: small necks with mouths, from between the leaves.
    for i, (s, long, up, ahead) in enumerate(o["arm"]):
        root = np.array([k * .75 * s, hip + .20, -.05])
        reach = unit(np.array([s, 0, ahead * .75])) * 2.15 * long
        if flying:
            # Held up, clear of the wings.
            reach, up = unit(np.array([s, 0, -.55])) * 1.75 * long, up * .5 + .95
        curl = o.get("curl", .25)
        tip = root + reach + (0, up, 0)
        pts = [root, root + reach * .22 + (0, .55 + up * .25, 0), root + reach * .50 + (0, .60 + up * .55 + curl * .3, .10 * curl), root + reach * .78 + (0, .30 + up * .95 + curl * .3, 0), tip]
        r = .17 * (k / .4) ** .6
        w = [(0, r * 1.35), (.2, r), (.6, r * .78), (.9, r * .72), (1, r * .85)]
        stalk(pts, w, (0, 1, .2))
        if o.get("wound"):
            vine(ringed(pts, w, w, (0, .2, 1), .05, .70, 3.6, .040), .040, True)
        gape = 40 if (i == 0) != biting else 5
        way = unit(unit(reach) * .75 + FRONT * .55 + np.array([0, -.10, 0]))
        if o["arms"] == "head":
            place = facing(way, at=tip + way * .10, size=o["arm_size"], roll=-8 * s) @ rotation_matrix(rad(gape * .35), (1, 0, 0))
            put_head(add, o, place, gape, eyes=False, number=number)
        else:
            P.hand(add, dict(hand=o["arms"], hand_size=o["arm_size"], held="back"), tip + way * (.13 + max(o["arm_size"] - .5, 0) * .6), way, gape, s)
    return M.export(path, {})


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        for pose in os.environ.get("POSES", "shut,bite,fly").split(","):
            info = build(number, pose, f"{out}/option{number}-{pose}.glb")
            print(number, pose, info["triangles"], flush=True)
