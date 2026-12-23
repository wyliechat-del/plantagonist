"""Builds Bushiraptor, the level 5 plant, as one bendy model that moves
(Wylie chose option 1, then draft 2; 2026-12-23). The shapes are the ones
drawn by bushiraptor_options.py; this lays them on bones.

Usage (from the repo root):
  python3 scripts/models/build_bushiraptor.py models/plants/Bushiraptor.glb
  python3 scripts/models/bushiraptor_config.py

Front is -Z. At rest the body lies straight along Z at the height of the
hips, the legs hang straight down and the tentacles stand straight up over
the hips: it isn't a pose to look at. Rules/BushiraptorMotion moves it.

Meshes (each with a black keyline mesh "<name>Line"):
  Body    the rope of vines, the trunks, the toes
  Plant   neck, tentacles, leaf arms, leaf spines
  Mane    the petals round the neck
  Skull   both halves of the head, the tongue and the skin of the cheeks
  Teeth   the main head's teeth
  Hands   the four fly trap heads
  Young   shown only as it grows out of a Shrubosaurus, fading out: a green
          skin over the trunks, and the two front legs that merge into them
  Eyes    eyeballs, and Lids

Bones: Pot (the hips), Spine1.. (the tail's tip to the neck), Neck1..,
Head, Jaw, Tongue1.., EyeR/L, LidR/L, UnderR/L, LegR1.., FootR, ToesR,
OldR1.. (the old front legs, in Young),
WingR<row>_<column> (a leaf arm; three across, so it can grow wider),
Vine<k>_1.. (tentacle k), Hand<k>, Trap<k>1 (upper lobe), Trap<k>2,
Mane<petal>_1.. (from the neck out), Fin1.. (leaf spines). R is +X.
"""
import math
import sys

import numpy as np
import trimesh
from scipy.interpolate import PchipInterpolator

import budteryx_options as B
import build_seedling as S
import build_shrubosaurus as L4
import bushiraptor_options as U
import saplodocus_options as P
import shrubosaurus_options as H
from budteryx_options import curve, unit
from build_budteryx import at, turn_vector
from saplodocus_options import tube
from skin_kit import Atlas, Model, bent_strip

rad = math.radians
O = U.OPTIONS[5]
LINE = .02
SIZE = O["size"]

# ---- The body's line, from the tail's tip to the neck ----
SPINE_N = 17
HIP_Q = .615                                     # Wylie: legs a tiny bit forward (was .565)
line, SPINE_LEN = curve([(0, y, z) for y, z in O["spine"]], 401)
thick = lambda q: np.interp(q, *zip(*O["thick"]))
HIP_AT = line[int(HIP_Q * 400)]
STAND = HIP_AT[1]                                # how high the hips stand
SPINE = line[np.round(np.linspace(0, 400, SPINE_N)).astype(int)] - HIP_AT
HIP = STAND                                      # the hips' height at rest
rest_z = lambda q: (HIP_Q - q) * SPINE_LEN       # the straight body at rest
END = np.array([0, HIP, rest_z(1.0)])            # the neck's end of it

NECK_LEN, NECK_N = .98, 5
HEAD_AT = END + (0, 0, -NECK_LEN)
TONGUE_LEN, TONGUE_N = 1.0, 5
G = O["leg"]
LEG_AT = np.array([thick(HIP_Q) * .80, HIP - .02, 0])
LEG_LEN, LEG_N = 4.75, 12
OLD_LEN, OLD_N = 3.4, 9                          # the old plant's front legs
FOOT_UP = .20                                    # the leg ends this far over the sole
TOES_AT = .42                                    # the toes bend this far ahead of it
VINE_LEN, VINE_N = 4.6, 14
VINE_X = (0, .9, -.9, 1.8)                       # the first is right over the hips
WING_LEN, WING_WIDE = O["wing"]["long"], O["wing"]["wide"]
WING_ROWS = np.array([0, .10, .20, .42, .64, .84, 1])
WING_Q = .80
ROWS = np.array([0, .13, .28, .46, .64, .82, 1])
RING = O["ring"]
# The mane: way, length, half width, lean, and how far ahead its foot is.
# Clear gaps either side of the top petal let the upper tentacles through
# (Wylie: minimize clipping through the mane).
p = O["petal"]
low = [(s, a + 16 * s) for s, a in p["lean"]]
MANE = [dict(way=0, long=p["long"] * .92, half=.96, lean=p["top"], up=.16),
        dict(way=84, long=p["long"] * .94, half=.90, lean=p["side"], up=.10),
        dict(way=-84, long=p["long"] * .94, half=.90, lean=p["side"], up=.13),
        dict(way=145, long=p["long"] * .82, half=p["half"] * .86, lean=low, up=.0),
        dict(way=-145, long=p["long"] * .82, half=p["half"] * .86, lean=[(s, a - 4 * s) for s, a in low], up=-.04)]
# From the plant to the petals' own space (shrubosaurus_options.skirt), where
# up is ahead.
TURN = np.array([[-1, 0, 0], [0, 0, -1.0], [0, -1, 0]])

FINE_SHELL = S.shell


def lighten():
    """Fewer triangles where it doesn't show: a level 5 plant has four small
    mouths where level 4 has two."""
    S.tooth = L4.light_tooth
    L4.HAND_DETAIL = {"lobe": (9, 6), "tooth": (4, 4), "bulb": [8, 10], "throat": [5, 10]}
    S.shell = lambda *a, **k: FINE_SHELL(*a, **{**k, "n": 9, "m": 12})


def build():
    lighten()
    atlas = Atlas()
    H.paint(atlas, O)
    M = Model(atlas)

    # ---- Bones ----
    M.bone("Pot", at((0, HIP, 0)))
    M.chain("Spine", (0, HIP, rest_z(0)), (0, 0, -1), (1, 0, 0), SPINE_LEN, SPINE_N)
    M.chain("Neck", END, (0, 0, -1), (1, 0, 0), NECK_LEN, NECK_N)
    M.bone("Head", at(HEAD_AT))
    hinge = H.HINGE * SIZE
    M.bone("Jaw", at(HEAD_AT + hinge))
    M.chain("Tongue", HEAD_AT + (0, -.04, -.42), (0, 0, -1), (1, 0, 0), TONGUE_LEN, TONGUE_N)
    wing_half = PchipInterpolator([0, .10, .20, .30, .50, .74, .92, 1], [.12, .11, .16, .62, 1.0, .78, .32, .02])
    for n, s in (("R", 1), ("L", -1)):
        M.chain("Leg" + n, LEG_AT * (s, 1, 1), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        M.chain("Old" + n, LEG_AT * (s, 1, 1), (0, -1, 0), (1, 0, 0), OLD_LEN, OLD_N)
        sole = LEG_AT * (s, 1, 1) - (0, LEG_LEN + FOOT_UP, 0)
        M.bone("Foot" + n, at(sole))
        M.bone("Toes" + n, at(sole + (0, .06, -TOES_AT)))
        for i, share in enumerate(WING_ROWS):
            half = 1 if i in (0, 1) else float(wing_half(share))
            for j, side in enumerate((-1, 0, 1)):
                m = np.eye(4)
                m[:3, 0], m[:3, 1], m[:3, 2] = (0, 0, s), (s, 0, 0), (0, 1, 0)
                m[:3, 3] = np.array([0, HIP, 0]) + m[:3, 1] * share * WING_LEN + m[:3, 0] * side * WING_WIDE * max(half, .05)
                M.bone(f"Wing{n}{i + 1}_{j + 1}", m)
    for k, x in enumerate(VINE_X):
        base = np.array([x, HIP + .4, 0])
        M.chain(f"Vine{k + 1}_", base, (0, 1, 0), (1, 0, 0), VINE_LEN, VINE_N)
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, 1), (0, -1, 0), base + (0, VINE_LEN, 0)
        for name in (f"Hand{k + 1}", f"Trap{k + 1}1", f"Trap{k + 1}2"):
            M.bone(name, m)
    ring = np.eye(4)
    ring[:3, :3], ring[:3, 3] = TURN.T, END
    fine = np.linspace(0, 1, 401)
    for k, p in enumerate(MANE):
        a = rad(p["way"])
        out, side = np.array([math.sin(a), 0, -math.cos(a)]), np.array([math.cos(a), 0, math.sin(a)])
        slope = np.radians(L4.lean_at(p["lean"], fine))
        far, high = np.cumsum(np.cos(slope)) * p["long"] / 400, np.cumsum(np.sin(slope)) * p["long"] / 400
        for i, share in enumerate(ROWS):
            e = np.interp(share, fine, slope)
            m = np.eye(4)
            m[:3, 0], m[:3, 1] = side, out * math.cos(e) + np.array([0, math.sin(e), 0])
            m[:3, 2] = np.cross(m[:3, 0], m[:3, 1])
            m[:3, 3] = (0, p["up"], 0) + out * (RING + np.interp(share, fine, far)) + (0, np.interp(share, fine, high), 0)
            M.bone(f"Mane{k + 1}_{i + 1}", ring @ m)

    # Eyes: sunk into their bulbs, looking ahead.
    e = O["eye"]
    look, eyes = dict(eye=dict(e, half=62, pupil="slit")), {}
    for n, s in (("R", 1), ("L", -1)):
        place = P.facing(unit(B.FRONT + np.array([e["out"] * s, .02, 0])), at=np.array(e["at"]) * (s, 1, 1) * SIZE, roll=e["tilt"] * s)
        eyes[n] = [*place[:3, 3], *turn_vector(place, None)]
        rest = at(HEAD_AT) @ place
        for part in ("Eye", "Lid", "Under"):
            M.bone(part + n, rest)
        for name, m, cell, uv, line_ in B.eye(look, s):
            bone = "Eye" if name == "Eyes" else "Lid" if m.vertices[:, 1].mean() > 0 else "Under"
            m = m.copy()
            if bone == "Eye":
                # The back of the ball never shows.
                keep = m.faces[(m.vertices[m.faces][..., 2] < .35 * np.abs(m.vertices).max()).any(1)]
                used, faces = np.unique(keep, return_inverse=True)
                m, uv = trimesh.Trimesh(m.vertices[used], faces.reshape(-1, 3), process=False), uv[used]
            m.vertices *= SIZE
            m.apply_transform(rest)
            M.add("Eyes" if name == "Eyes" else "Lids", m, "lid" if cell == "budlid" else cell, uv, M.rigid(bone + n, len(uv)), line_, angle=60)

    # ---- The body: a rope of vines, green and brown in turn ----
    def on_spine(m):
        return M.along_chain("Spine", SPINE_N, HIP_Q - m.vertices[:, 2] / SPINE_LEN)

    q = np.linspace(0, 1, 18)
    core = [(a, r * .86) for a, r in O["thick"]]
    m, uv, _ = tube([(0, HIP, rest_z(a)) for a in q], core, sections=10, smooth=False)
    M.add("Body", m, "petal", uv * 0 + .5, on_spine(m), 0)
    n = 9
    q = np.linspace(0, 1, 34)
    for i in range(n):
        a = 2 * math.pi * i / n + 3.6 * q
        r = thick(q) * .80
        pts = np.stack([np.sin(a) * r, HIP + np.cos(a) * r * 1.08, rest_z(q)], -1)
        m, uv, _ = tube(pts, [(b, max(c * .36, .02)) for b, c in O["thick"]], sections=6, smooth=False)
        M.add("Body", m, "pot" if i % 2 else "petal", uv, on_spine(m), LINE, angle=80)
    # Something for the hips' own bone to hold: Studio drops empty ones.
    m = trimesh.creation.icosphere(subdivisions=0, radius=.2)
    m.apply_translation((0, HIP, 0))
    M.add("Body", m, "petal", np.full((len(m.vertices), 2), .5), M.rigid("Pot", len(m.vertices)), 0)

    # ---- Legs: three trunks, green vines round the top, toes like roots ----
    girth = lambda q: np.interp(q, [0, .14, .34, .55, .78, .92, 1], [.36, .34, .235, .185, .150, .160, .19]) * G
    gap = lambda q: girth(q) * (1.02 + .80 * np.interp(q, [0, .2, .5, .75, .95, 1], [.1, .5, 1, .9, .1, 0])) * np.interp(q, [0, .86, 1], [1, 1, .25])
    def young(m, share, skin):
        """The same piece in the old legs' green, just outside it."""
        m = m.copy()
        m.vertices = m.vertices + np.asarray(m.vertex_normals) * (LINE + .008)
        M.add("Young", m, "leg", np.c_[share, share * 0 + .5], skin, 0, angle=80)

    for n, s in (("R", 1), ("L", -1)):
        top = LEG_AT * (s, 1, 1)
        c = np.linspace(0, 1, 16)
        half = PchipInterpolator([0, .15, .32, .54, .70, .80, .90, .96, 1], np.array([.24, .22, .18, .40, .27, .22, .25, .13, .02]) * G)(c)
        m, across = bent_strip(c * OLD_LEN, half, np.interp(c, [0, .3, .6, .85, 1], [.23 * G, .17 * G, .12 * G, .07, .015]), .05, sections=8)
        share = m.vertices[:, 1] / OLD_LEN
        m.apply_transform(M.bones[M.bone_at[f"Old{n}1"]][1])
        m.fix_normals()
        M.add("Young", m, "leg", np.c_[share, across * .5 + .5], M.along_chain("Old" + n, OLD_N, share), 0, angle=70)

        def on_leg(m):
            return M.along_chain("Leg" + n, LEG_N, (top[1] - m.vertices[:, 1]) / LEG_LEN)

        q = np.linspace(0, 1, 18)
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2 + .10 * 2 * math.pi * q * s
            pts = top + np.stack([np.cos(a) * gap(q), -q * LEG_LEN, np.sin(a) * gap(q)], -1)
            m, uv, _ = tube(pts, [(c, float(girth(c)) * (1.0, .92, .84)[k]) for c in np.linspace(0, 1, 12)], sections=7, smooth=False)
            M.add("Body", m, "pot", uv, on_leg(m), LINE, angle=80)
            young(m, uv[:, 0] * .8, on_leg(m))
        for start, w in ((0, .10), (2.1, .085), (4.2, .10)):
            c = np.linspace(0, .40, 24)
            a = start + c / .40 * 2.4 * (1 if start != 2.1 else -1) * 2 * math.pi
            wide = (girth(c) + gap(c) * .8) * .92 + w * .55
            m, uv, _ = tube(top + np.stack([wide * np.cos(a), -c * LEG_LEN, wide * np.sin(a)], -1), [(0, w * .35), (.08, w), (.9, w), (1, w * .3)], sections=5, smooth=False)
            M.add("Body", m, "petal", uv, on_leg(m), LINE, angle=80)
        sole = M.bones[M.bone_at["Foot" + n]][1][:3, 3]

        def on_foot(m):
            f = np.clip((sole[2] - m.vertices[:, 2] - TOES_AT + .16) / .32, 0, 1)
            return np.tile([M.bone_at["Foot" + n], M.bone_at["Toes" + n]], (len(f), 1)), np.c_[1 - f, f]

        for turn, long in ((-38, 1.0), (-2, 1.22), (34, 1.05), (176, .62)):
            a = rad(turn * s)
            go = np.array([math.sin(a), 0, -math.cos(a)])
            over, long, b = np.array([go[2], 0, -go[0]]), long * G, .10 * (1 if turn % 20 else -1)
            root = [(0, .30 * G, 0) - go * .05, go * .30 * long + (0, .26 * G, 0), go * .62 * long + over * b + (0, .11 * G, 0), go * long + over * b * .3 + (0, .05, 0)]
            m, uv, _ = tube([sole + v for v in root], [(0, .19 * G), (.35, .15 * G), (.7, .095 * G), (1, .015)], sections=7, count=11)
            M.add("Body", m, "pot", uv, on_foot(m), LINE, angle=80)
            young(m, uv[:, 0] * 0 + .9, on_foot(m))
            fork = curve(root, 20)[0][11]
            split = unit(go + over * (.75 if b > 0 else -.75))
            m, uv, _ = tube([sole + v for v in (fork, fork + split * .20 * long + (0, -.02, 0), np.array([1, 0, 1]) * (fork + split * .42 * long) + (0, .04, 0))],
                            [(0, .075 * G), (1, .012)], sections=5, count=6)
            M.add("Body", m, "pot", uv, on_foot(m), .016, angle=80)
            young(m, uv[:, 0] * 0 + .9, on_foot(m))

        # ---- Leaf arms, drawn as wide as they get in flight ----
        rest = M.bones[M.bone_at[f"Wing{n}1_2"]][1]
        rows = lambda share: np.interp(share, WING_ROWS, np.linspace(0, 1, len(WING_ROWS)))
        c = np.linspace(.12, 1, 18)
        half = wing_half(c) * WING_WIDE
        m, across = bent_strip(c * WING_LEN, half, np.interp(c, [.12, .3, 1], [.08, .045, .014]), 0, sections=12)
        share = m.vertices[:, 1] / WING_LEN
        # How far across is by the bones' own places in each row.
        edge = np.interp(share, WING_ROWS, [max(1 if i < 2 else float(wing_half(r)), .05) * WING_WIDE for i, r in enumerate(WING_ROWS)])
        skin = M.across_grid("Wing" + n, len(WING_ROWS), [-1, 0, 1], rows(share), m.vertices[:, 0] / edge)
        m.vertices[:, 2] += .10 * (m.vertices[:, 0] / np.maximum(edge, .1)) ** 2
        m.apply_transform(rest)
        m.fix_normals()
        M.add("Plant", m, "leg", np.c_[(share - .12) / .88, across * .5 + .5], skin, LINE, angle=70)
        for r, turns, cell in ((.12, 0, "petal"), (.035, 2.5, "pot")):
            c = np.linspace(0 if not turns else .02, .21 if not turns else .17, 8 if not turns else 22)
            a = c / .17 * turns * 2 * math.pi
            off = .135 if turns else 0
            m, uv, _ = tube(np.stack([off * np.cos(a), c * WING_LEN, off * np.sin(a)], -1), [(0, r * 1.25), (.5, r), (.8, r * .9), (1, r * .3)], sections=7 if not turns else 5, smooth=False)
            share = m.vertices[:, 1] / WING_LEN
            q_ = rows(share) * (len(WING_ROWS) - 1)
            i = np.clip(q_.astype(int), 0, len(WING_ROWS) - 2)
            names = np.array([M.bone_at[f"Wing{n}{k + 1}_2"] for k in range(len(WING_ROWS))])
            m.apply_transform(rest)
            m.fix_normals()
            M.add("Plant", m, cell, uv, (np.c_[names[i], names[i + 1]], np.c_[1 - (q_ - i), q_ - i]), LINE, angle=80)

    # ---- Tentacles, each with a fly trap head ----
    t = O["thin"]
    keys = [(0, t * 1.5), (.2, t * 1.12), (.6, t * .86), (.9, t * .78), (1, t * .95)]
    L4.HAND = O["trap"] * 1.5
    for k in range(4):
        name, base = f"Vine{k + 1}_", M.bones[M.bone_at[f"Vine{k + 1}_1"]][1]
        c = np.linspace(0, 1, 26)
        w = np.interp(c, *zip(*keys))
        m, _ = bent_strip(c * VINE_LEN, w, w, 0, sections=8)
        share = m.vertices[:, 1] / VINE_LEN
        shade = np.clip(.5 + .5 * np.asarray(m.vertex_normals)[:, 2], 0, 1)
        m.apply_transform(base)
        M.add("Plant", m, "neck", np.c_[share, shade], M.along_chain(name, VINE_N, share), LINE, angle=80)
        c = np.linspace(.05, .72, 34)
        a, r = (c - .05) / .67 * 4.5 * 2 * math.pi, .040
        w = np.interp(c, *zip(*keys)) + r * .55
        m, uv, _ = tube(np.stack([w * np.cos(a), c * VINE_LEN, w * np.sin(a)], -1), [(0, r * .35), (.08, r), (.9, r), (1, r * .3)], sections=4, smooth=False)
        share = m.vertices[:, 1] / VINE_LEN
        m.apply_transform(base)
        m.fix_normals()
        M.add("Plant", m, "pot", uv, M.along_chain(name, VINE_N, share), .016, angle=80)
        L4.hand(M, str(k + 1))

    # ---- The mane ----
    for k, p in enumerate(MANE):
        grid = H.skirt(p["way"], p["long"], p["half"], p["lean"], p["up"], RING, n=17, k=9)
        m, uv, first = B.sheet(grid, .034)
        front = first > .5
        n = np.asarray(m.vertex_normals)[(uv[:, 0] < .3) & (uv[:, 0] > .1) & (np.abs(uv[:, 1]) < .5) & front]
        if n[:, 1].mean() < 0:
            front = ~front
        x = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        m.apply_transform(ring)
        m.fix_normals()
        share = np.interp(uv[:, 0], ROWS, np.linspace(0, 1, len(ROWS)))
        M.add("Mane", m, "bud", np.c_[np.where(front, x, .5 + x), uv[:, 0]], M.along_chain(f"Mane{k + 1}_", len(ROWS), share), LINE, angle=55)

    # ---- The neck, from inside the body to the back of the head ----
    r = thick(1.0)
    c = np.linspace(-.35, 1.12, 12)
    m, _ = bent_strip(c * NECK_LEN, c * 0 + r * .97, c * 0 + r * .97, 0, sections=14)
    share = m.vertices[:, 1] / NECK_LEN
    shade = np.clip(.5 + .5 * np.asarray(m.vertex_normals)[:, 2], 0, 1)
    m.apply_transform(M.bones[M.bone_at["Neck1"]][1])
    M.add("Plant", m, "neck", np.c_[np.clip(share, 0, 1), shade], M.along_chain("Neck", NECK_N, share), LINE, angle=80)

    # ---- Leaf spines on edge down the back, getting smaller to the end ----
    fins, n = [], O["spines"]
    for i in range(n):
        q = .90 + (.045 - .90) * (i / (n - 1)) ** .92
        big = np.interp(q, [0, .12, .35, .60, .78, .92], [.20, .30, .58, 1.0, .98, .72])
        long, w = O["spine_long"] * big, O["spine_wide"] * big ** .8
        high = float(thick(q)) * .86 * 1.08
        base = np.array([0, HIP + high, rest_z(q)])
        M.bone(f"Fin{i + 1}", at(base))
        fins.append([q, high])
        lean = np.array([.05 * (-1) ** i * long, 0, 0])
        tip = np.array([0, .78, .86]) * long
        m, share, over = B.along([base * 0, np.array([0, .34, .16]) * long, np.array([0, .64, .46]) * long + lean * .5, tip + lean],
                                 [(0, w * .55), (.4, w), (.75, w * .62), (1, .01)], [(0, .06), (1, .014)], unit(np.cross((1, 0, 0), tip)), .10, sections=6, count=10)
        m.apply_translation(base)
        M.add("Plant", m, "leaf", np.c_[share, over * .5 + .5], M.rigid(f"Fin{i + 1}", len(share)), .018, angle=60)

    L4.O, L4.HEAD_AT, L4.SIZE, L4.TONGUE_LEN = O, HEAD_AT, SIZE, TONGUE_LEN
    L4.skull(M)
    extras = {
        "size": {"hip": HIP, "neckLength": NECK_LEN, "legLength": LEG_LEN, "oldLength": OLD_LEN, "vineLength": VINE_LEN, "wingLength": WING_LEN, "wingWide": WING_WIDE,
                 "tongueLength": TONGUE_LEN, "snout": O["head"]["long"] * SIZE, "footUp": FOOT_UP, "toesAt": TOES_AT, "wingShare": WING_Q, "neckWide": float(r), "ring": RING},
        "count": {"spine": SPINE_N, "neck": NECK_N, "leg": LEG_N, "old": OLD_N, "vine": VINE_N, "tongue": TONGUE_N, "row": len(ROWS), "wingRow": len(WING_ROWS), "fin": n},
        "legAt": [LEG_AT[0], HIP - .02, 0], "hipShare": HIP_Q, "spine": SPINE[:, 1:].tolist(),
        "wingAt": [float(thick(WING_Q)) * .78, float(-thick(WING_Q)) * .30], "wingRows": WING_ROWS.tolist(),
        "wingHalf": [max(1 if i < 2 else float(wing_half(r)), .05) for i, r in enumerate(WING_ROWS)],
        "jawHinge": hinge.tolist(), "eyes": eyes, "rows": ROWS.tolist(), "fins": fins,
        "mane": [{"way": p["way"], "long": p["long"], "up": p["up"], "slope": L4.lean_at(p["lean"], np.linspace(0, 1, 21)).tolist()} for p in MANE],
        "rest": {n: np.round(m, 5).T.reshape(-1).tolist() for n, m in M.bones},
    }
    return M, extras


if __name__ == "__main__":
    model, extras = build()
    info = model.export(sys.argv[1], extras)
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
