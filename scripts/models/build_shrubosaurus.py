"""Builds Shrubosaurus, the level 4 plant, as one bendy model that moves
(Wylie chose option 3, then draft 2; 2026-12-23). The shapes are the ones
drawn by shrubosaurus_options.py; this lays them on bones.

Usage (from the repo root):
  python3 scripts/models/build_shrubosaurus.py models/plants/Shrubosaurus.glb
  python3 scripts/models/shrubosaurus_config.py

Front is -Z. At rest the middle of the knot is HIP over y 0, and the legs,
neck and tentacles lie straight: it isn't a pose to look at.
Rules/ShrubosaurusMotion moves it.

Meshes (each with a black keyline mesh "<name>Line"):
  Plant   neck, legs, tentacles, leaves
  Skirt   the petals
  Young   the petals again, in the colours they had as the Saplodocus's
          flower; no keyline. Shown only while it grows up, fading out
  Vines   the swirl underneath, and the vines wound round everything
  Skull   both halves of the head, the tongue and the skin of the cheeks
  Teeth   the main head's teeth
  Hands   the two fly trap heads on the tentacles
  Eyes    eyeballs, and Lids

Bones: Pot (the body), Neck1.., Head, Jaw, Tongue1.., EyeR/L, LidR/L,
UnderR/L, LegR1.. (front legs), HindR1.., ArmR1.. (tentacles), HandR, TrapR1
(upper lobe), TrapR2 (lower), Skirt<petal>_1.. (from the neck out), Sprout1..
(leaves round the neck's foot), Mane1.. (leaves down the back of it). R is +X.
"""
import math
import sys

import numpy as np
import trimesh
from trimesh.transformations import rotation_matrix

import budteryx_options as B
import build_saplodocus as L3
import build_seedling as S
import saplodocus_options as P
import shrubosaurus_options as H
from build_budteryx import at, turn_vector
from saplodocus_options import spike, tube
from skin_kit import CELL_PX, Atlas, Model, bent_strip

rad = math.radians
O = H.OPTIONS[5]
LINE = .02
HIP = 0.9                                   # the body leans about this height
MIDDLE = np.array([0, HIP, 0])
TOP = HIP + .52                             # where the petals start
CHEST = TOP + .10                           # and the neck
HEAD_AT = np.array([0, 7.6, 0.0])
SIZE = O["head"]["size"]
THICK = O["thick"]
NECK_LEN, NECK_N = 4.3, 13
LEG_LEN, LEG_N = 4.3, 11
# The game measures the model by the front legs and the neck, so these rest
# under the neck. HIP_AT is where they really grow, front and back.
LEG_AT = np.array([.46, HIP - .26, 0])
HIP_AT = [.50, HIP - .26, .62]
ARM_LEN, ARM_N, ARM_AT = 3.5, 13, np.array([.25, TOP + .18, -.05])
TONGUE_LEN, TONGUE_N = 1.15, 5
# Where the bones are along each petal (0 its foot, 1 its tip).
ROWS = np.array([0, .13, .28, .44, .60, .75, .88, 1])
HAND = O["arm_size"] * 1.5
SPROUTS, MANE = O["leaves"], O["mane"]


def lean_at(lean, t):
    """The slope of a petal along its length, as shrubosaurus_options draws
    it (degrees)."""
    fine = np.linspace(0, 1, 201)
    a = np.interp(fine, *zip(*lean))
    return np.interp(t, fine, np.convolve(np.pad(a, 15, "edge"), np.ones(31) / 31, "valid"))


def petals():
    """Every petal: the five underneath, then the five on top."""
    p, out = O["petal"], []
    for way in O["under"]:
        out.append(dict(way=way, long=p["long"] * 1.12, half=p["half"] * .95, ring=THICK * .9, up=-.04, wing=False, under=True,
                        hang=[(a, b - 6) for a, b in p["lean"]], air=[(a, b - 14) for a, b in H.LIFT]))
    for i, way in enumerate(O["ways"]):
        flop = (0, 5, -5, 6, -4)[i]
        wing = i in O["wings"]
        out.append(dict(way=way, long=p["long"], half=p["half"], ring=THICK * .95, up=.06 + .035 * (i % 2), wing=wing, under=False,
                        hang=[(a, b + flop * a) for a, b in p["lean"]], air=H.WING if wing else H.LIFT))
    return out


def paint_young(atlas):
    """The skirt's splotches in the old flower's colours: yellow orange
    outside, and red to orange on what was the inside of the mouth."""
    cx, cy = atlas.at["bud"]
    skirt = atlas.img[cy * CELL_PX:(cy + 1) * CELL_PX, cx * CELL_PX:(cx + 1) * CELL_PX].astype(float)

    def young(u, v):
        inside = u < .5
        # Splotches are the dark parts.
        spot = np.clip((225 - skirt[..., 0]) / 70, 0, 1) * np.where(inside, .75, .85)
        red = np.where(inside, np.clip(1.15 - v * 1.5, 0, 1), 0)
        base = np.array([240 + 2 * red, 158 - 70 * red, 44 + 36 * red])
        return base + (np.array((176, 44, 22.0))[:, None, None] - base) * spot
    # The picture is full; this square is for an eyelid that isn't used here.
    atlas.at["young"] = atlas.at.pop("budlid")
    P.repaint(atlas, "young", young)


def build():
    atlas = Atlas()
    H.paint(atlas, O)
    paint_young(atlas)
    M = Model(atlas)
    skirt = petals()

    # ---- Bones ----
    M.bone("Pot", at((0, 0, 0)))
    M.chain("Neck", (0, CHEST, 0), (0, 1, 0), (1, 0, 0), NECK_LEN, NECK_N)
    M.bone("Head", at(HEAD_AT))
    hinge = H.HINGE * SIZE
    M.bone("Jaw", at(HEAD_AT + hinge))
    M.chain("Tongue", HEAD_AT + (0, -.04, -.42), (0, 0, -1), (1, 0, 0), TONGUE_LEN, TONGUE_N)
    for n, s in (("R", 1), ("L", -1)):
        M.chain("Leg" + n, LEG_AT * (s, 1, 1), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        M.chain("Hind" + n, (LEG_AT + (0, 0, 1.2)) * (s, 1, 1), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        M.chain("Arm" + n, ARM_AT * (s, 1, 1), (s, 0, 0), (0, 0, -s), ARM_LEN, ARM_N)
        wrist = P.facing((s, 0, 0), at=ARM_AT * (s, 1, 1) + (s * ARM_LEN, 0, 0))
        for name in (f"Hand{n}", f"Trap{n}1", f"Trap{n}2"):
            M.bone(name, wrist)
    # A petal's bones lie along its middle as it hangs.
    fine = np.linspace(0, 1, 401)
    for k, p in enumerate(skirt):
        a = rad(p["way"])
        out, side = np.array([math.sin(a), 0, -math.cos(a)]), np.array([math.cos(a), 0, math.sin(a)])
        slope = np.radians(lean_at(p["hang"], fine))
        far, high = np.cumsum(np.cos(slope)) * p["long"] / 400, np.cumsum(np.sin(slope)) * p["long"] / 400
        for i, share in enumerate(ROWS):
            e = np.interp(share, fine, slope)
            m = np.eye(4)
            m[:3, 0], m[:3, 1] = side, out * math.cos(e) + np.array([0, math.sin(e), 0])
            m[:3, 2] = np.cross(m[:3, 0], m[:3, 1])
            m[:3, 3] = (0, TOP + p["up"], 0) + out * (p["ring"] + np.interp(share, fine, far)) + (0, np.interp(share, fine, high), 0)
            M.bone(f"Skirt{k + 1}_{i + 1}", m)
    sprouts = []
    for k in range(SPROUTS):
        a = 2 * math.pi * (k + .5) / SPROUTS
        out, side = np.array([math.sin(a), 0, -math.cos(a)]), np.array([math.cos(a), 0, math.sin(a)])
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = side, (0, 1, 0), np.cross(side, (0, 1, 0)), out * THICK * 1.3 + (0, TOP + .10, .06)
        sprouts.append(m)
        M.bone(f"Sprout{k + 1}", m)
    # The first leaf of the mane is on the head, the rest each on a neck bone.
    neck_width = [(0, THICK * 1.45), (.18, THICK * 1.12), (.5, THICK * .88), (.85, THICK * .84), (1, THICK * .92)]
    mane = []
    for k in range(MANE):
        if k == 0:
            follows, off = "Head", np.array([0, O["head"]["tall"] * .90, .05]) * SIZE
        else:
            j = NECK_N - k
            follows, off = f"Neck{j}", np.array([0, 0, np.interp((j - 1) / (NECK_N - 1), *zip(*neck_width)) * .85])
        rest = M.bones[M.bone_at[follows]][1] @ at(off)
        mane.append({"follows": follows, "at": off.tolist()})
        M.bone(f"Mane{k + 1}", rest)

    # Eyes: sunk into their bulbs, looking ahead.
    e = O["eye"]
    look = dict(eye=dict(e, half=62, pupil="slit"))
    eyes = {}
    for n, s in (("R", 1), ("L", -1)):
        place = P.facing(B.unit(B.FRONT + np.array([e["out"] * s, .02, 0])), at=np.array(e["at"]) * (s, 1, 1) * SIZE, roll=e["tilt"] * s)
        eyes[n] = [*place[:3, 3], *turn_vector(place, None)]
        rest = at(HEAD_AT) @ place
        for part in ("Eye", "Lid", "Under"):
            M.bone(part + n, rest)
        for name, m, cell, uv, line in B.eye(look, s):
            bone = "Eye" if name == "Eyes" else "Lid" if m.vertices[:, 1].mean() > 0 else "Under"
            m = m.copy()
            m.vertices *= SIZE
            m.apply_transform(rest)
            M.add("Eyes" if name == "Eyes" else "Lids", m, "lid" if cell == "budlid" else cell, uv, M.rigid(bone + n, len(uv)), line, angle=60)

    # ---- Shapes ----
    def strip_on(name, count, length, width, thick, fold, cell, n, sections=10, back=None):
        """A leaf or stem along a row of bones. width, thick: (share, size).
        back: the way (bones' own axes) a neck is darker."""
        s = np.linspace(0, 1, n)
        m, across = bent_strip(s * length, np.interp(s, *zip(*width)), np.interp(s, *zip(*thick)), fold, sections=sections)
        share = m.vertices[:, 1] / length
        shade = np.clip(.5 + .5 * np.asarray(m.vertex_normals) @ np.array(back or (0, 0, 1.0)), 0, 1)
        m.apply_transform(M.bones[M.bone_at[f"{name}1"]][1])
        m.fix_normals()
        M.add("Plant", m, cell, np.c_[share, shade if back else across * .5 + .5], M.along_chain(name, count, share), LINE, angle=70)

    def wrap(name, count, length, width, thick, s0, s1, turns, r, start=0.0):
        """A thin brown vine wound round a stem, following its bones."""
        q = np.linspace(s0, s1, int(abs(turns) * 9))
        a = start + (q - s0) / (s1 - s0) * turns * 2 * math.pi
        w, h = np.interp(q, *zip(*width)) + r * .55, np.interp(q, *zip(*thick)) + r * .55
        m, uv, _ = tube(np.stack([w * np.cos(a), q * length, h * np.sin(a)], -1), [(0, r * .35), (.08, r), (.9, r), (1, r * .3)], sections=5, smooth=False)
        share = m.vertices[:, 1] / length
        m.apply_transform(M.bones[M.bone_at[f"{name}1"]][1])
        m.fix_normals()
        M.add("Vines", m, "pot", uv, M.along_chain(name, count, share), LINE, angle=80)

    strip_on("Neck", NECK_N, NECK_LEN, neck_width, neck_width, 0, "neck", 28, sections=14, back=(0, 0, 1))
    wrap("Neck", NECK_N, NECK_LEN, neck_width, neck_width, .05, .80, 4.6, .055)
    g = O["leg"]
    half = [(0, .24 * g), (.15, .22 * g), (.32, .18 * g), (.54, .40 * g), (.70, .27 * g), (.80, .22 * g), (.90, .25 * g), (.96, .13 * g), (1, .02)]
    half = [(q, float(H.PchipInterpolator(*zip(*half))(q))) for q in np.linspace(0, 1, 40)]
    thick = [(0, .23 * g), (.3, .17 * g), (.6, .12 * g), (.85, .07), (1, .015)]
    r = .17 * (THICK / .4) ** .6
    arm = [(0, r * 1.35), (.2, r), (.6, r * .78), (.9, r * .74), (1, r * .95)]
    for n, s in (("R", 1), ("L", -1)):
        for name in ("Leg", "Hind"):
            strip_on(name + n, LEG_N, LEG_LEN, half, thick, .05, "leg", 26)
            wrap(name + n, LEG_N, LEG_LEN, half, thick, .10, .27, 1.6, .066, start=s)
        strip_on("Arm" + n, ARM_N, ARM_LEN, arm, arm, 0, "neck", 30, sections=9, back=(1, 0, 0))
        wrap("Arm" + n, ARM_N, ARM_LEN, arm, arm, .05, .70, 3.6, .040)
        hand(M, n)

    # The knot: one neat swirl, green and brown in turn.
    big = np.array(O["knot"])
    m = trimesh.creation.icosphere(subdivisions=2)
    m.vertices = m.vertices * big * .92 + MIDDLE
    M.add("Vines", m, "pot", np.full((len(m.vertices), 2), .5), M.rigid("Pot", len(m.vertices)), 0)
    for i in range(8):
        a = 2 * math.pi * i / 8 + 1.5 * (1 - np.linspace(.75, -.985, 16)) / 2
        y = np.linspace(.75, -.985, 16)
        flat = np.sqrt(np.maximum(1 - y * y, 0))
        m, uv, _ = tube(MIDDLE + big * np.stack([np.sin(a) * flat, y, -np.cos(a) * flat], -1), [(0, .12), (.35, .27), (.65, .25), (.88, .12), (1, .05)], sections=9, count=18)
        M.add("Vines", m, "pot" if i % 2 == 0 else "petal", uv, M.rigid("Pot", len(uv)), LINE, angle=80)

    # The petals.
    for k, p in enumerate(skirt):
        grid = H.skirt(p["way"], p["long"], p["half"], p["hang"], TOP + p["up"], p["ring"], n=12 if p["under"] else 16, k=6 if p["under"] else 8)
        m, uv, first = B.sheet(grid, .036)
        up = first > .5
        n = np.asarray(m.vertex_normals)[(uv[:, 0] < .3) & (uv[:, 0] > .1) & (np.abs(uv[:, 1]) < .5) & up]
        if n[:, 1].mean() < 0:
            up = ~up
        x = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        share = np.interp(uv[:, 0], ROWS, np.linspace(0, 1, len(ROWS)))
        paint, skin = np.c_[np.where(up, x, .5 + x), uv[:, 0]], M.along_chain(f"Skirt{k + 1}_", len(ROWS), share)
        M.add("Skirt", m, "bud", paint, skin, LINE, angle=60)
        # Just outside the skirt, so the two surfaces don't flicker.
        m = m.copy()
        m.vertices = m.vertices + np.asarray(m.vertex_normals) * .010
        M.add("Young", m, "young", paint, skin, 0, angle=60)

    # Leaves: round the foot of the neck, and down the back of it.
    def leaf(points, width, bone, rest, across=(1, 0, 0), cup=.22):
        m, share, over = B.along(points, width, [(0, .05), (1, .014)], across, cup, sections=6, count=10)
        m.apply_transform(rest)
        m.fix_normals()
        M.add("Plant", m, "leaf", np.c_[share, over * .5 + .5], M.rigid(bone, len(share)), .018, angle=60)

    for k, rest in enumerate(sprouts):
        long = O["leaf_long"] * (1, .82, .92)[k % 3]
        # Local -Z is out from the neck.
        leaf([(0, 0, 0), (0, .40 * long, -.14 * long), (0, .78 * long, -.34 * long), (0, 1.02 * long, -.66 * long)],
             [(0, .10), (.45, .24 * long ** .5), (.8, .14), (1, .01)], f"Sprout{k + 1}", rest)
    # Those down the back stand on edge, their broad faces to the sides, as
    # the fins on a dinosaur's back.
    for k in range(MANE):
        q = k / (MANE - 1)
        long, w, sway = 1.0 - .22 * q, .34 - .07 * q, .05 * (-1) ** k
        if k == 0:
            down, back = B.unit(np.array([0, -.80, 1])), B.unit(np.array([0, 1, .80])) * .75
        else:
            down, back = np.array([0, -1, 0]), np.array([0, 0, 1.0])
        tip = back * .86 * long + down * .74 * long
        leaf([(0, 0, 0), back * .30 * long + down * .16 * long, back * .62 * long + down * .40 * long + (sway * .5, 0, 0), tip + (sway, 0, 0)],
             [(0, .16), (.4, w), (.75, w * .62), (1, .01)], f"Mane{k + 1}", M.bones[M.bone_at[f"Mane{k + 1}"]][1],
             across=B.unit(np.cross((1, 0, 0), tip)), cup=.08)

    skull(M)
    extras = {
        "size": {"soilY": CHEST, "potHeight": HIP + .5, "neckLength": NECK_LEN, "legLength": LEG_LEN, "legAt": LEG_AT.tolist(),
                 "leafLength": 1, "tongueLength": TONGUE_LEN, "armLength": ARM_LEN, "hip": HIP},
        "count": {"neck": NECK_N, "leg": LEG_N, "arm": ARM_N, "row": len(ROWS), "tongue": TONGUE_N, "leaf": 0, "petal": 0},
        "hipAt": HIP_AT, "armAt": ARM_AT.tolist(), "jawHinge": hinge.tolist(), "eyes": eyes, "mane": mane, "rows": ROWS.tolist(),
        "sprouts": [m[:3, 3].tolist() for m in sprouts],
        "skirt": [{"way": p["way"], "long": p["long"], "ring": p["ring"], "up": TOP + p["up"], "wing": p["wing"], "under": p["under"],
                   "hang": lean_at(p["hang"], np.linspace(0, 1, 21)).tolist(), "air": lean_at(p["air"], np.linspace(0, 1, 21)).tolist()} for p in skirt],
        "rest": {n: np.round(m, 5).T.reshape(-1).tolist() for n, m in M.bones},
    }
    return M, extras


# How finely a small mouth is made: its lobes, its teeth, and the balls in it.
HAND_DETAIL = {"lobe": (15, 8), "tooth": (5, 6), "bulb": [10, 14], "throat": [8, 14]}


def hand(M, n):
    """A fly trap head. The tentacle runs into the middle of its back, through
    a collar that covers the join (Wylie: make sure they connect)."""
    bone = "Hand" + n
    place = M.bones[M.bone_at[bone]][1]
    m = trimesh.creation.uv_sphere(radius=1, count=HAND_DETAIL["bulb"])
    m.merge_vertices()
    m.vertices = m.vertices * (.27, .185, .21) + (0, 0, .13)
    m.apply_transform(place)
    M.add("Hands", m, "skin", np.full((len(m.vertices), 2), (.52, .06)), M.rigid(bone, len(m.vertices)), LINE, angle=80)
    # The dark throat over the tentacle's end.
    m = trimesh.creation.uv_sphere(radius=1, count=HAND_DETAIL["throat"])
    m.merge_vertices()
    edge = np.hypot(m.vertices[:, 0], m.vertices[:, 1])
    m.vertices = m.vertices * (.38, .215, .06) + (0, 0, -.09)
    m.apply_transform(place)
    M.add("Hands", m, "soil", np.c_[edge * 0 + .5, .02 + .10 * edge], M.rigid(bone, len(edge)), 0, angle=80)
    keep, L3.HAND = L3.HAND, HAND
    for k, upper in ((1, True), (2, False)):
        lobe, way = f"Trap{n}{k}", 1 if upper else -1
        grid, u = L3.lobe(upper, *HAND_DETAIL["lobe"])
        m, g, first = B.sheet(grid, .030)
        size = len(first) // 2
        inner = (first > .5) == (m.vertices[:size, 1].mean() * way < m.vertices[size:, 1].mean() * way)
        rim = np.clip(g[:, 1] * .5 + .5, 0, 1)
        m.apply_transform(place)
        all_in = inner[m.faces].all(1)
        for face, cell in ((all_in, "soil"), (~all_in, "skin")):
            used, faces = np.unique(m.faces[face], return_inverse=True)
            piece = trimesh.Trimesh(m.vertices[used], faces.reshape(-1, 3), process=False)
            uv = np.c_[rim * 0 + .5, .35 + rim * .6] if cell == "soil" else np.c_[rim * 0 + .52, rim * .3]
            M.add("Hands", piece, cell, uv[used], M.rigid(lobe, len(used)), LINE if cell == "skin" else 0, angle=60)
        for x in np.linspace(-.86, .86, 9) if upper else np.linspace(-.75, .75, 8):
            p = np.array([np.interp(x, u[:, 0], grid[:, -1, c]) for c in range(3)])
            t, uv = spike(p, np.array([.35 * x, way * -.05, -1]), (0, -way * .9, 0), .30 * HAND * (1 - .35 * abs(x)), .036, *HAND_DETAIL["tooth"])
            t.apply_transform(place)
            M.add("Hands", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], M.rigid(lobe, len(uv)), .008, angle=80, face=(0, .6, -.8))
    L3.HAND = keep


def skull(M):
    """The toad's head: both halves, teeth, tongue and cheeks."""
    head, h = H.Head(O), O["head"]
    place = at(HEAD_AT) @ np.diag([SIZE, SIZE, SIZE, 1])

    def put(mesh, m, cell, uv, skin, line=LINE, **more):
        m = m.copy()
        m.apply_transform(place)
        m.fix_normals()
        M.add(mesh, m, cell, uv, skin, line, **more)

    for upper, bone in ((True, "Head"), (False, "Jaw")):
        m, uv = head.half(upper, 2300 if upper else 1500)
        put("Skull", m, "skin" if upper else "chin", uv, M.rigid(bone, len(uv)), angle=55)
        for t, share in head.teeth(upper):
            put("Teeth", t, "tooth", np.c_[share * 0 + .5, share], M.rigid(bone, len(share)), .009, angle=80, face=(0, .6, -.8))
    # The corners of the jaw, and the throat inside.
    for scale, shift, shade, line in (((h["wide"] * .84, h["tall"] * .62, .24), (0, -.08, .04), .1, LINE), ((h["wide"] * .70, h["tall"] * .62, .16), (0, -.08, -.10), .97, 0)):
        m = trimesh.creation.uv_sphere(radius=1, count=[12, 18])
        m.merge_vertices()
        m.vertices = m.vertices * scale + H.HINGE + shift
        put("Skull", m, "chin", np.c_[m.vertices[:, 0] * 0 + .5, np.full(len(m.vertices), shade)], M.rigid("Head", len(m.vertices)), line)
    # Cheeks: skin that stretches between the two halves as the jaw drops,
    # and folds inside the shut mouth.
    parts = np.linspace(0, 1, 7)
    for s in (1, -1):
        rows, share = [], []
        for part in parts:
            z = np.linspace(H.HINGE[2] + .04, H.HINGE[2] - .50 * (1 - .70 * math.sin(part * math.pi)), 7)
            x = np.interp(z, [-1.6, -.9, -.3], [(h["wide"] + h["snout"]) * .42, h["wide"] * .80, h["wide"] * .86])
            rows.append(np.c_[x * s * (1 - .16 * math.sin(part * math.pi)), z * 0 + H.HINGE[1] - .02 - .05 * (part - .5), z])
            share += [part] * 7
        m, g, _ = B.sheet(np.array(rows), .016)
        share = np.r_[share, share]
        joints = np.tile([M.bone_at["Head"], M.bone_at["Jaw"]], (len(share), 1))
        put("Skull", m, "chin", np.c_[g[:, 0] * 0 + .5, np.full(len(g), .60)], (joints, np.c_[1 - share, share]), 0)
    # The tongue.
    s = np.linspace(0, 1, 14)
    w = h["snout"] * .52 * SIZE
    m, across = bent_strip(s * TONGUE_LEN, np.interp(s, [0, .6, .88, 1], [w, w * 1.05, w * .75, w * .15]), np.interp(s, [0, 1], [.06, .03]), -.12, sections=8)
    share = m.vertices[:, 1] / TONGUE_LEN
    m.apply_transform(M.bones[M.bone_at["Tongue1"]][1])
    m.fix_normals()
    M.add("Skull", m, "tongue", np.c_[share, across * .5 + .5], M.along_chain("Tongue", TONGUE_N, share), .014, angle=60)


def light_tooth(at, out, down, length, radius):
    """build_seedling's tooth with fewer faces: there are over forty."""
    n, sides = 5, 5
    lean = lambda f: .25 * math.sin(f * 2.3)
    way = np.array([0, down, 0.0])
    side = np.cross(out, way)
    v, share = [], []
    for k in range(n):
        f = (k / n) ** 1.5
        c = at + way * length * f + out * length * lean(f)
        r = radius * (1 - f ** 1.4) * (1 + 1.5 * math.exp(-f / .08))
        for j in range(sides):
            a = 2 * math.pi * j / sides
            v.append(c + side * r * math.cos(a) + out * r * .8 * math.sin(a))
            share.append(f)
    v += [at + way * length + out * length * lean(1), at]
    share += [1, 0]
    f = []
    for k in range(n - 1):
        for j in range(sides):
            a, b = k * sides + j, k * sides + (j + 1) % sides
            f += [[a, b, b + sides], [a, b + sides, a + sides]]
    for j in range(sides):
        f += [[(n - 1) * sides + j, (n - 1) * sides + (j + 1) % sides, n * sides], [n * sides + 1, (j + 1) % sides, j]]
    m = trimesh.Trimesh(np.array(v), np.array(f), process=False)
    m.fix_normals()
    return m, np.array(share)


if __name__ == "__main__":
    S.tooth = light_tooth
    model, extras = build()
    info = model.export(sys.argv[1], extras)
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
