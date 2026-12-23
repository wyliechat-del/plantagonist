"""Rough options for Bushiraptor, the level 5 plant (Wylie's brief and
sketches, 2026-12-23; models/plants/art/bushiraptor-sketch-*.png). Still
figures to choose a design from: the moving model is built once one is chosen.

Wylie: a different body shape. Shrubosaurus's head moves down, so its skirt is
a frill round the neck. Four tentacles with fly trap heads all face forward,
hunting; every bite comes from the nearest of them, and the main head is
decorative. Bigger leaf spines lead back to big back legs, each of three
trunks with green vines at the top and rootlike toes. It balances like a
velociraptor, with a tail whose leaf spines get smaller to the end. The front
legs in the sketches became small leaf arms that don't touch the ground, and
grow bigger to fly.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs
with PRE=bushiraptor-option COLS=2 ASPECT=1.4 VIEWS=shut5,side5,front5,fly5:
  python3 scripts/models/bushiraptor_options.py OUT_DIR
Writes option<N>-shut.glb, -bite.glb (one small mouth striking) and -fly.glb.
Front is -Z, y 0 the ground.

Option 5 is draft 2 (Wylie chose option 1, with edits): the top petal comes
forward to stand up behind the head, so the frill is more like a lion's mane;
a shorter snout; the main head looks at a target while the nearest small mouth
bites it (-bite); the top two tentacles come out from behind the petals; and it walks like a T. rex, its tail swinging with each step
(-walk). ONLY=5 POSES=shut,bite,walk,fly, then NAME=bushiraptor-draft-2
VIEWS=shut5,stand5,front5,target5,walk5,fly5.
"""
import math
import os
import sys

import numpy as np
import trimesh
from trimesh.transformations import euler_matrix

import build_seedling as S
import saplodocus_options as P
import shrubosaurus_options as H
from budteryx_options import along, curve, rad, sheet, unit
from saplodocus_options import ringed, spike, tube
from skin_kit import Atlas, Model

HEAD = H.OPTIONS[5]["head"]
EYE = H.OPTIONS[5]["eye"]
# A frill petal's lean along its length: (share, degrees; 90 points at the
# head, -90 back along the body).
SWEPT = [(0, 50), (.14, 18), (.32, -44), (.60, -66), (.86, -56), (1, -22)]
# spine: the middle of the body from the tail's tip to the neck, as (up,
# ahead is less than 0). thick: its half width by share of that line.
OPTIONS = {
    # Closest to the sketches, balanced on its back legs.
    1: dict(spine=[(4.55, 7.3), (4.05, 5.4), (3.95, 3.4), (4.15, 1.5), (4.10, -.4), (4.15, -1.9), (4.45, -2.9)],
            thick=[(0, .05), (.18, .15), (.36, .34), (.50, .72), (.62, .86), (.78, .74), (.90, .52), (1, .44)], body="twist",
            head=HEAD, eye=EYE, size=1.18, tilt=2,
            ways=(0, 70, -70, 138, -138), petal=dict(long=3.0, half=.98, lean=SWEPT), ring=.46,
            tentacle=[(38, 1.45, 1.95, 3.9), (-50, 2.05, 1.05, 3.3), (128, 1.85, -1.10, 3.1), (-128, 1.45, -1.60, 3.6)], trap=.64, thin=.155, strike=2,
            leg=1.0, stance=1.15, trunks="bundle", arm=dict(long=1.35, wide=.32, leaves=1), wing=dict(long=4.6, wide=1.05),
            spines=11, spine_long=1.45, spine_wide=.46),
    # Heavy: thick trunks that stand apart, a double frill, and broad arms.
    2: dict(spine=[(3.0, 6.0), (3.10, 4.6), (3.55, 3.0), (4.10, 1.3), (3.85, -.5), (3.45, -1.9), (3.50, -2.9)],
            thick=[(0, .07), (.16, .24), (.34, .54), (.50, .98), (.62, 1.10), (.78, .92), (.90, .64), (1, .54)], body="hide",
            head=dict(long=1.95, wide=.94, snout=.76, tall=.45, blunt=.42), eye=dict(at=(.68, .45, -.62), r=.28, bulge=(.32, .30, .36), tilt=20, out=.38), size=1.26, tilt=3,
            ways=(0, 72, -72, 144, -144), under=(36, -36, 108, -108), petal=dict(long=2.55, half=1.12, lean=[(0, 52), (.2, 28), (.45, -22), (.75, -52), (.9, -40), (1, -10)]), ring=.56,
            tentacle=[(30, 1.45, 2.05, 3.0), (-34, 1.75, 1.50, 3.6), (112, 2.15, -.55, 3.1), (-112, 2.05, -.85, 2.7)], trap=.74, thin=.20, strike=2,
            leg=1.28, stance=1.35, trunks="apart", arm=dict(long=1.25, wide=.48, leaves=1), wing=dict(long=4.3, wide=1.45),
            spines=9, spine_long=1.75, spine_wide=.66),
    # Fast: lean and long, thin arms of three leaves, a whip of a tail and tall narrow
    # spines. The tentacles are long and rise over the head.
    3: dict(spine=[(6.1, 8.2), (5.0, 6.4), (4.35, 4.2), (4.25, 1.9), (4.45, .1), (4.85, -1.3), (5.15, -2.5)],
            thick=[(0, .03), (.2, .10), (.40, .24), (.54, .54), (.66, .64), (.80, .56), (.92, .38), (1, .32)], body="twist",
            head=dict(long=2.45, wide=.60, snout=.38, tall=.35, blunt=.25), eye=dict(at=(.45, .34, -.56), r=.23, bulge=(.25, .24, .30), tilt=24, out=.46), size=1.06, tilt=6,
            ways=(0, 60, -60, 120, -120, 180), petal=dict(long=2.45, half=.62, lean=[(0, 40), (.18, 10), (.42, -46), (.7, -62), (.86, -20), (1, 45)]), ring=.38,
            tentacle=[(24, 1.10, 1.85, 3.9), (-30, 1.75, 1.50, 3.3), (112, 2.15, -.60, 3.2), (-118, 1.70, -.95, 4.0)], trap=.54, thin=.12, strike=1,
            leg=.84, stance=1.45, trunks="rope", arm=dict(long=1.15, wide=.18, leaves=3), wing=dict(long=4.9, wide=.52),
            spines=14, spine_long=1.60, spine_wide=.30),
    # Wild: bark and thorns, a ragged frill that stands out like a lizard's,
    # two rows of spines and a leafy end to the tail.
    4: dict(spine=[(4.9, 5.9), (4.1, 4.9), (3.65, 3.2), (4.05, 1.4), (3.95, -.4), (3.70, -1.8), (3.95, -2.8)],
            thick=[(0, .08), (.16, .17), (.34, .40), (.50, .82), (.62, .94), (.78, .82), (.90, .56), (1, .48)], body="wood", thorns=True, spotted=True,
            head=dict(HEAD, long=2.15, wide=.80, snout=.60, under=.16), eye=dict(EYE, at=(.60, .40, -.66), tilt=26), size=1.18, tilt=4, gape=14,
            ways=(0, 52, -52, 104, -104, 154, -154), petal=dict(long=2.45, half=.80, ragged=True, lean=[(0, 40), (.25, 12), (.55, -6), (.8, -34), (1, -74)]), ring=.50,
            tentacle=[(40, 1.75, 2.15, 3.2), (-44, 2.05, 1.50, 3.3), (132, 1.95, -1.05, 3.5), (-132, 2.10, -.75, 2.9)], trap=.62, thin=.15, strike=2,
            leg=1.12, stance=1.2, trunks="bundle", arm=dict(long=1.20, wide=.26, leaves=2), wing=dict(long=4.5, wide=.80),
            spines=9, spine_long=1.35, spine_wide=.42, double=True, fan=True),
}
OPTIONS[5] = dict(
    OPTIONS[1], head=dict(HEAD, long=1.72, blunt=.34), tilt=3,
    petal=dict(OPTIONS[1]["petal"], lean=[(0, 52), (.16, 26), (.38, -24), (.66, -46), (.88, -46), (1, -20)],
               top=[(0, 80), (.18, 62), (.42, 28), (.68, 6), (.88, -24), (1, -58)],
               side=[(0, 70), (.18, 40), (.42, 2), (.68, -18), (.88, -36), (1, -55)]),
    behind=(0, 1),
    target=(2.35, 2.75, -8.1),
)


def build(number, pose, path):
    o = OPTIONS[number]
    biting, flying, walking = pose == "bite", pose == "fly", pose == "walk"
    target = np.array(o["target"]) if biting and "target" in o else None
    atlas = Atlas()
    H.paint(atlas, o)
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
        for i in range(6, len(mid) - 6, 12) if thorns is not None else ():
            t = unit(mid[i + 1] - mid[i - 1])
            away = mid[i] - thorns(mid[i])
            away = unit(away - t * (away @ t) + rng.normal(0, .2, 3))
            r = np.interp(i / len(mid), *zip(*keys))
            m, uv = spike(mid[i] + away * r * .8, away, t, .24, .055)
            add("Plant", m, "root", uv, line=.012, angle=80)

    def stalk(points, keys, back, sections=20, count=60):
        """Smooth green skin, paler down the side away from `back`."""
        m, uv, line = tube(points, keys, sections=sections, count=count)
        n = np.asarray(m.vertex_normals)
        add("Plant", m, "neck", np.c_[uv[:, 0], np.clip(.5 + .5 * n @ unit(np.array(back, float)), 0, 1)], angle=80)
        return line

    # ---- The body, from the tail's tip to the neck ----
    # Walking, the tail swings to the side of the leg that is back.
    sway = [(.75, 0), (.45, 1), (.05, 2)] if not walking else [(-3.5, 0), (-2.3, 1), (-.85, 2), (-.06, 3), (.10, 5), (.02, 6)]
    pts = [np.array([dict((i, x) for x, i in sway).get(i, 0) * (1 if number % 2 else -1), y, z]) for i, (y, z) in enumerate(o["spine"])]
    line, _ = curve(pts, 160)
    share = np.linspace(0, 1, 160)
    ahead = np.gradient(line, axis=0)
    ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
    width = lambda q: np.interp(q, *zip(*o["thick"]))
    at = lambda q: np.array([np.interp(q, share, line[:, i]) for i in range(3)])
    way = lambda q: unit(np.array([np.interp(q, share, ahead[:, i]) for i in range(3)]))

    def round_body(q, a, far=1.0):
        """A place on the body: a is 0 on the back, + to the plant's right."""
        f = way(q)
        side = unit(np.cross(f, (0, 1, 0)))
        up = np.cross(side, f)
        return at(q) + (side * math.sin(a) + up * math.cos(a) * 1.08) * width(q) * far

    thorn = (lambda p: line[np.argmin(np.linalg.norm(line - p, axis=1))]) if o.get("thorns") else None
    if o["body"] == "hide":
        # Smooth skin with brown vines wound round it.
        stalk(pts, o["thick"], (0, 1, 0), sections=28, count=110)
        for start, turns in ((0, 5.5), (math.pi, 5.5)):
            vine([round_body(q, start + turns * 2 * math.pi * q, 1.03) for q in np.linspace(.03, .97, 110)], [(0, .03), (.3, .09), (.6, .13), (1, .08)], True)
    else:
        # A rope of vines, green and brown in turn, that thins into the tail.
        m, uv, _ = tube(pts, [(q, r * .86) for q, r in o["thick"]], sections=16, count=90)
        add("Plant", m, "pot" if o["body"] == "wood" else "petal", uv * 0 + .5, line=0)
        n = 9 if number != 3 else 7
        for i in range(n):
            a = 2 * math.pi * i / n
            turn = (3.6 if number != 4 else 2.2) * (1 if number != 3 else 1.5)
            wobble = .22 * rng.uniform(-1, 1) if o["body"] == "wood" else 0
            keys = [(q, max(r * (.36 if number != 3 else .42), .02)) for q, r in o["thick"]]
            brown = i % 2 == 1 if o["body"] == "twist" else i % 4 != 0
            vine([round_body(q, a + turn * q + wobble * math.sin(q * 14 + i), .80) for q in np.linspace(.0, 1, 60)], keys, brown, thorns=thorn if i % 3 == 1 else None, sections=10)

    # ---- The head ----
    f = way(1.0)
    size = o["size"]
    drop = o["tilt"]
    yaw = 0
    if target is not None:
        # It watches what it is about to eat.
        see = unit(target - at(1.0) - f * .95)
        yaw, drop = math.degrees(math.atan2(-see[0], -see[2])) * 1.35, -math.degrees(math.asin(see[1])) * .8
    head = euler_matrix(0, rad(yaw), 0, "rxyz") @ euler_matrix(rad(-drop), 0, 0, "rxyz") @ np.diag([size, size, size, 1.0])
    head[:3, 3] = at(1.0) + f * .95 + (0, .02, 0)
    neck = [at(.94), at(1.0), at(1.0) + f * .45, (head @ (0, -.05, .22, 1))[:3]]
    r = width(1.0)
    stalk(neck, [(0, r * .96), (.5, r), (1, r * .95)], (0, 1, 0))
    H.put_head(add, dict(o, eye=o["eye"]), head, o.get("gape", 0), number=number)

    # ---- The frill: the skirt's petals, now round the neck ----
    root = at(1.0) + f * .10
    up = unit(np.cross(np.cross(f, (0, 1, 0)), f))
    turn = np.eye(4)
    turn[:3, 0], turn[:3, 1], turn[:3, 2], turn[:3, 3] = np.cross(f, -up), f, -up, root
    p = o["petal"]

    def petal(angle, long, half, lean, high):
        m, uv, first = sheet(H.skirt(angle, long, half, lean, high, o["ring"], ragged=p.get("ragged")), .038)
        x = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        out = first > .5
        n = np.asarray(m.vertex_normals)[(uv[:, 0] < .3) & (uv[:, 0] > .1) & (np.abs(uv[:, 1]) < .5) & out]
        if n[:, 1].mean() < 0:
            out = ~out
        add("Plant", m, "bud", np.c_[np.where(out, x, .5 + x), uv[:, 0]], angle=55, move=turn)

    for angle in o.get("under", ()):
        petal(angle, p["long"] * 1.12, p["half"] * .92, [(s, a - 12) for s, a in p["lean"]], -.12)
    for i, angle in enumerate(o["ways"]):
        flop = (0, 5, -5, 6, -4, 3, -3)[i] + (10 if flying else 0)
        # The low ones are shorter, to clear the front legs.
        under_ = abs(angle) > 110
        low = .82 if under_ else 1
        if angle == 0 and "top" in p:
            petal(0, p["long"] * .92, p["half"] * 1.12, p["top"], .10)
            continue
        if not under_ and "side" in p:
            petal(angle, p["long"] * .94, p["half"] * 1.06, [(s, a + flop * s) for s, a in p["side"]], .035 * (i % 2))
            continue
        petal(angle, p["long"] * low, p["half"] * (.86 if under_ else 1), [(s, a + flop * s + 16 * s * under_) for s, a in p["lean"]], .035 * (i % 2))

    # ---- Four tentacles, from between the head and the frill ----
    for i, (angle, out, high, far) in enumerate(o["tentacle"]):
        a = rad(angle)
        s = 1 if angle > 0 else -1
        side = np.array([math.sin(a), 0, 0]) + up * math.cos(a)
        start = root + f * .16 + side * (r + .02)
        tip = root + np.array([s * out, high, -far])
        strikes = biting and i == o["strike"]
        if strikes:
            # Straight past the main head.
            tip = root + np.array([s * out * .55, high * .45 - .1, -far - 2.3])
        if strikes and target is not None:
            tip = target - unit(target - start) * 1.0
        bend = 0 if strikes else 1
        wave = .32 * bend * (1 if i % 2 else -1)
        line_ = [start, start + side * .62 + f * .18, start + (tip - start) * .38 + side * (.50 * bend + .25) + (0, wave * .35, 0),
                 start + (tip - start) * .72 + side * .16 * bend + (0, -wave * .6, 0), tip]
        if i in o.get("behind", ()):
            # From the back of the neck, up behind the top petal and forward
            # through the gap between it and the side petal.
            root_side = unit(np.array([s * .45, 0, 0]) + up * .9)
            start = root - f * .62 + root_side * (r - .06)
            over = root + np.array([s * 1.22, 0, 0]) + up * 1.34
            line_ = [start, start + root_side * .55 - f * .06, over - f * .34 - np.array([s * .22, .06, 0]), over + f * .42,
                     over + (tip - over) * .62 + (0, -wave * .6, 0), tip]
        t = o["thin"]
        keys = [(0, t * 1.5), (.2, t * 1.08), (.6, t * .82), (.9, t * .76), (1, t * .95)]
        # Every mouth looks ahead, a little in or out.
        look = unit(np.array([.22 * math.sin(i * 2.1 + number), .10 * math.cos(i * 1.7), -1.0]))
        if strikes:
            look = unit(unit(tip - start) + (0, 0, -.6))
        stalk([*line_, tip + look * .04], keys, (0, 1, .1), sections=12, count=60)
        vine(ringed(line_, keys, keys, (1, .2, 0), .05, .72, 4.5, .040), .040, True)
        gape = 52 if strikes else (30, 7, 12, 22)[(i + number) % 4]
        P.hand(add, dict(hand="trap", hand_size=o["trap"], held="back"), tip + look * (.13 + max(o["trap"] - .5, 0) * .6), look, gape, s)

    # ---- Leaf spines on edge down the back, getting smaller to the end ----
    n = o["spines"]
    q0, q1 = .90, .045
    row = [(q0 + (q1 - q0) * (i / (n - 1)) ** .92) for i in range(n)]
    for i, q in enumerate(row):
        # Biggest between the shoulders and the hips.
        big = np.interp(q, [0, .12, .35, .60, .78, .92], [.20, .30, .58, 1.0, .98, .72])
        for s in (1, -1) if o.get("double") and q > .3 else (0,):
            long, w = o["spine_long"] * big, o["spine_wide"] * big ** .8
            base = round_body(q, s * .55, .86)
            back = -way(q)
            rise = unit(base - at(q))
            lean = np.array([.05 * (-1) ** i * long, 0, 0])
            if o.get("double"):
                w, long = w * .92, long * .95
            tip = rise * .78 * long + back * .86 * long
            strip([base, base + rise * .34 * long + back * .16 * long, base + rise * .64 * long + back * .46 * long + lean * .5, base + tip + lean],
                  [(0, w * .55), (.4, w), (.75, w * .62), (1, .01)], [(0, .06), (1, .014)], np.cross(unit(np.cross(rise, back)), tip), .10, "leaf", line=.018)
    if o.get("fan"):
        # The tail ends in a fan of leaves.
        for a in (-62, -30, 0, 30, 62):
            side = np.array([math.sin(rad(a)), 0, 0])
            go = unit(-way(0) * math.cos(rad(a)) + side)
            long = 1.25 - .3 * abs(a) / 62
            strip([at(.02), at(.02) + go * .4 * long + (0, .08, 0), at(.02) + go * .75 * long + (0, .10, 0), at(.02) + go * long],
                  [(0, .06), (.45, .24), (.8, .14), (1, .01)], [(0, .05), (1, .014)], np.cross(go, (0, 1, 0)), .16, "leaf", line=.018)

    # ---- Legs ----
    def leg(s, joints, foot, g, spread, twist, toes, wrap, hang=0):
        """Three trunks side by side from the hip to the foot, with green vines
        round their tops and toes like roots. joints: from the hip down. hang:
        how far the foot is turned down from level (degrees)."""
        mid, _ = curve([*joints, foot + (0, .22 * g * (hang == 0), 0)], 48)
        t = np.gradient(mid, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        x = np.array([1.0, 0, 0]) - t * t[:, :1]
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        z = np.cross(x, t)
        q = np.linspace(0, 1, 48)
        thick = np.interp(q, [0, .14, .34, .55, .78, .92, 1], [.36, .34, .235, .185, .150, .160, .19]) * g
        apart = thick * (1.02 + spread * np.interp(q, [0, .2, .5, .75, .95, 1], [.1, .5, 1, .9, .1, 0])) * np.interp(q, [0, .86, 1], [1, 1, .25])
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2 + twist * 2 * math.pi * q * s
            pts = mid + x * (np.cos(a) * apart)[:, None] + z * (np.sin(a) * apart)[:, None]
            keys = [(c, float(np.interp(c, q, thick)) * (1.0, .92, .84)[k]) for c in np.linspace(0, 1, 12)]
            vine(pts, keys, True, sections=10, count=48, thorns=(lambda p: mid[np.argmin(np.linalg.norm(mid - p, axis=1))]) if o.get("thorns") and k == 0 else None)
        # Green vines round the top.
        hug = [(c, float(np.interp(c, q, thick + apart * .8)) * .92) for c in np.linspace(0, 1, 16)]
        for start, w in ((0, .10), (2.1, .085), (4.2, .10)):
            vine(ringed(mid, hug, hug, (1, 0, 0), .0, wrap, 2.4 * (1 if start != 2.1 else -1), w * g ** .5, start=start), w * g ** .5, False, sections=8)
        # Toes: roots that creep over the ground and fork.
        down = euler_matrix(rad(-hang), 0, 0, "rxyz")[:3, :3]
        for turn_, long in toes:
            a = rad(turn_ * s)
            go = np.array([math.sin(a), 0, -math.cos(a)])
            over = np.array([go[2], 0, -go[0]])
            long = long * g
            b = .10 * (1 if turn_ % 20 else -1)
            root_ = [(0, .30 * g, 0) - go * .05, go * .30 * long + (0, .26 * g, 0), go * .62 * long + over * b + (0, .11 * g, 0), go * long + over * b * .3 + (0, .05, 0)]
            place = lambda line: [foot + down @ np.array(v, float) for v in line]
            vine(place(root_), [(0, .19 * g), (.35, .15 * g), (.7, .095 * g), (1, .015)], True, sections=9)
            fork = curve(root_, 20)[0][11]
            split = unit(go + over * (.75 if b > 0 else -.75))
            vine(place([fork, fork + split * .20 * long + (0, -.02, 0), np.array([1, 0, 1]) * (fork + split * .42 * long) + (0, .04, 0)]), [(0, .075 * g), (1, .012)], True, sections=7, line=.016)

    hip_q = .565
    g = o["leg"]
    spread, twist = dict(bundle=(.80, .10), apart=(1.25, .05), rope=(.35, .75))[o["trunks"]]
    toes = [(-38, 1.0), (-2, 1.22), (34, 1.05), (176, .62)]
    for s in (1, -1):
        step = -.62 * o["stance"] if s > 0 else .45 * o["stance"]
        if walking:
            step = -1.15 if s > 0 else 1.55
        hip = at(hip_q) + (s * width(hip_q) * .80, -.02, 0)
        y = hip[1]
        wide = s * (width(hip_q) * .80 + .42 * g)
        if flying:
            # Trailing behind, one a little lower.
            low = .25 if s > 0 else 0
            knee = np.array([wide * 1.15, y - 1.25 - low, hip[2] + .10])
            ankle = np.array([wide * 1.15, y - 1.60 - low * 1.6, hip[2] + 1.75])
            foot = np.array([wide * 1.15, y - 2.35 - low * 2, hip[2] + 2.45])
            leg(s, [hip, hip + (knee - hip) * .5 + (.10 * s, 0, -.12), knee, (knee + ankle) / 2 + (0, -.10, 0), ankle], foot, g, spread, twist, toes, .40, hang=118)
        elif walking and s < 0:
            # The back foot pushes off from its toes.
            foot = np.array([wide * .98, .62 * g, hip[2] - .55 + step])
            knee = np.array([wide * 1.08, y * .56, hip[2] - .30])
            ankle = np.array([wide, y * .40, foot[2] + .62])
            leg(s, [hip, hip + (knee - hip) * .5 + (.10 * s, .04, -.08), knee, (knee + ankle) / 2 + (0, -.04, 0), ankle], foot, g, spread, twist, toes, .40, hang=34)
        else:
            foot = np.array([wide * 1.06, 0, hip[2] - .55 + step])
            knee = np.array([wide * 1.12, y * .62, hip[2] - .72 + step * .55])
            ankle = np.array([wide * 1.05, y * .27, foot[2] + .78])
            leg(s, [hip, hip + (knee - hip) * .5 + (.10 * s, .06, -.05), knee, (knee + ankle) / 2 + (0, 0, .04), ankle], foot, g, spread, twist, toes, .40)

        # ---- Leaf arms: small and clear of the ground, or grown into wings ----
        size_ = o["wing"] if flying else o["arm"]
        long, w, leaves = size_["long"], size_["wide"], o["arm"]["leaves"]
        q = .80
        top = at(q) + (s * width(q) * .78, -width(q) * (.05 if flying else .35), 0)
        stem = (.16 if flying else .11) * (1.15 if number == 2 else 1)
        if flying:
            out, front, high = np.array([s, 0, 0.0]), np.array([0, 0, -1.0]), np.array([0, 1.0, 0])
            beat = .20
            wrist = top + out * .16 * long + high * .10 * long
            fingers = {1: (0,), 2: (-15, 17), 3: (-24, 2, 28)}[leaves]
        else:
            wrist = top + np.array([.30 * s, -.42, -.10]) * long
            fingers = {1: (0,), 2: (-20, 22), 3: (-32, 0, 32)}[leaves]
        vine([top - (s * .15, 0, 0), top + (wrist - top) * .5 + (.05 * s, .02, .05), wrist], [(0, stem * 1.5), (.5, stem), (1, stem)], False)
        vine(ringed([top, (top + wrist) / 2 + (.05 * s, .02, .05), wrist], [(0, stem * 1.3), (1, stem)], [(0, stem * 1.3), (1, stem)], (0, 0, 1), .05, .95, 2.5, .035), .035, True)
        for k, a in enumerate(fingers):
            part = 1 if a == fingers[len(fingers) // 2] else .86
            if flying:
                # Swept back a little; a is towards the tail.
                go = unit(out * math.cos(rad(a + 12)) - front * math.sin(rad(a + 12)))
                L = long * .86 * part
                pts_ = [wrist - go * .1, wrist + go * .30 * L + high * (beat + .10) * .55 * L, wrist + go * .65 * L + high * beat * L, wrist + go * L + high * .06 * L]
                across = np.cross(go, high)
            else:
                # Hanging forwards, the leaf's face to the side.
                go = unit(np.array([.10 * s, -.62 + math.sin(rad(a)) * .7, -.78 * math.cos(rad(a))]))
                L = long * .92 * part
                pts_ = [wrist - go * .06, wrist + go * .34 * L + (.10 * s, .05, -.04), wrist + go * .70 * L + (.12 * s, .02, -.02), wrist + go * L + (0, -.12 * L, .02)]
                across = unit(np.cross(go, (s, .25, 0)))
            strip(pts_, [(0, stem * .9), (.18, w * .55), (.42, w), (.70, w * .78), (.90, w * .32), (1, .015)], [(0, stem * .8), (.3, .05), (1, .014)], across, .12, "leg")
    return M.export(path, {})


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        for pose in os.environ.get("POSES", "shut,bite,fly").split(","):
            info = build(number, pose, f"{out}/option{number}-{pose}.glb")
            print(number, pose, info["triangles"], flush=True)
