"""Builds the Praying Mantis (Wylie's brief, 2026-12-14: designed from the
current creatures, cues from the spider and wasp; red and warm grey; big
eyes made of lots of oblong shapes). A long abdomen that lies low and
tapers to a point, red wing covers on top, a slim upright chest, a
triangle head with big compound eyes (white, covered in small black
oblong facets, one bigger oblong pupil) and two antennae, folded spiked
front arms and four thin walking legs. Black keyline.

Usage (from the repo root):
  python3 scripts/models/build_mantis.py models/creatures/Mantis.glb

Front is -Z, y 0 is the ground, about LENGTH studs from the head to the
abdomen tip. Kept lean (Wylie's phones): few rings where curves don't show.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always, no sound): slow and hesitant. The four walking legs step
  in diagonal pairs (right middle with left hind, then the others). Before
  each real step the pair reaches forward a little and pulls back (a
  feint), pauses, then lifts, swings forward and plants; the planted pair
  pushes back slowly meanwhile. The body sways and the head turns a little.
  "onEvent": "flee" (PRAY_SECONDS): it stops, rocks back onto its back
  legs so the front rises, raises its front arms together into the
  praying pose and holds it, then settles back (the game plays the
  angelic sound then).

Parts:
  Abdomen       warm grey abdomen
  Wings         red wing covers along its top
  Chest         red chest (thorax)
  Head          red triangle head
  Eyes          white of the eyes
  Facets        black oblong facets and pupils on the eyes
  Antennae      black antennae
  Outline       black keyline round abdomen, wings, chest, head and eyes, and the mouth
  ArmR, ArmL    red folded front arms with spikes (their keyline in ArmLineR/L)
  LegR2, LegL2, LegR3, LegL3   warm grey walking legs (middle, hind)
  LegLine       their keylines are part of each leg's own part (black)
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

RED = (210, 58, 46, 255)        # d23a2e (Wylie OK'd)
GREY = (140, 130, 121, 255)     # 8c8279 (Wylie OK'd)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
KEYLINE_W = 0.03

# Body (studs). Abdomen spine, chest to tip: (z, y, half width, half height).
ABDOMEN = [(-0.25, 0.95, 0.2, 0.2), (0.3, 0.98, 0.3, 0.27), (0.9, 0.95, 0.33, 0.29), (1.5, 0.86, 0.28, 0.24),
           (2.0, 0.74, 0.18, 0.16), (2.4, 0.62, 0.05, 0.05)]
WINGS = ((0, 1.17, 0.95), (0.27, 0.1, 1.2), -6)   # centre, radii, tilt (degrees, tip down)
# Chest: from its back (over the hips) up and forward to the neck: (x, z, y, radius).
CHEST = [(0.0, -0.3, 1.0, 0.17), (0.0, -0.65, 1.3, 0.14), (0.0, -0.95, 1.75, 0.13), (0.0, -1.08, 2.05, 0.12)]
# Head: a triangle seen from the front (eyes at the top corners), point down.
HEAD_CENTRE = (0, 2.22, -1.2)
HEAD_TRI = [(-0.36, 0.22), (0.36, 0.22), (0, -0.33)]   # (x, y) from HEAD_CENTRE
HEAD_ROUND = 0.1
HEAD_THICK = 0.36
EYE = (0.36, 2.44, -1.2)        # right eye (x mirrored for the left)
EYE_R = (0.22, 0.27, 0.22)
FACET = (0.03, 0.075, 0.014)   # half sizes of a facet (across, long, deep)
PUPIL = (0.07, 0.12, 0.02)
ANTENNA = [(0.08, 2.52, -1.28), (0.2, 3.0, -1.45), (0.35, 3.4, -1.3)]
MOUTH = [(-0.07, 1.93, -1.39), (0, 1.9, -1.4), (0.07, 1.93, -1.39)]

# Front arm (right; left mirrored): shoulder, coxa end, femur end (knee),
# tibia end. Folded in front of the chest while it walks.
ARM = [(0.13, 1.62, -0.98), (0.2, 1.2, -1.28), (0.2, 1.72, -1.6), (0.18, 1.35, -1.52)]
ARM_R = (0.075, 0.09, 0.06)
SPIKES = 5
# Walking legs: hip (x, y, z), the way the foot points (degrees from
# straight out, positive forward), reach out to the foot, knee height.
LEGS = {"2": ((0.12, 0.98, -0.2), 35, 1.5, 0.55), "3": ((0.14, 0.95, 0.15), -40, 1.8, 0.6)}
LEG_R = 0.045

# Walk
LOOP_SECONDS = 3.6           # one loop: each pair steps once (slow, Wylie)
SWING = 18                   # degrees each leg swings either side of its rest angle
LIFT = 0.28                   # studs a leg lifts on its real step
FEINT = (0.45, 0.07)         # the feint: share of the way forward, lift
SWAY = 2.5                   # degrees the body sways side to side
HEAD_TURN = 8                # degrees the head looks left and right
# Flee
PRAY_SECONDS = 3.0           # Wylie OK'd (as long as the snake's coil)
REAR = 38                    # degrees the chest rears up from the abdomen (it rests on the hind legs)
ARM_RAISE = 55               # degrees the arms lift up in front
ARM_IN = 9                   # degrees each arm turns in, so they meet in the middle


def mirror(p):
    return (-p[0], p[1], p[2])


def smooth(points, rounds=2):
    pts = [np.asarray(p, float) for p in points]
    for _ in range(rounds):
        q = [pts[0]]
        for a, c in zip(pts[:-1], pts[1:]):
            q += [0.75 * a + 0.25 * c, 0.25 * a + 0.75 * c]
        pts = q + [pts[-1]]
    return pts


def abdomen():
    pts = smooth([(0, y, z) for z, y, _, _ in ABDOMEN])
    w = np.interp(np.linspace(0, 1, len(pts)), np.linspace(0, 1, len(ABDOMEN)), [a[2] for a in ABDOMEN])
    h = np.interp(np.linspace(0, 1, len(pts)), np.linspace(0, 1, len(ABDOMEN)), [a[3] for a in ABDOMEN])
    return kit.sweep(pts, list(w), list(h), sections=12)


def wings():
    c, r, tilt = WINGS
    m = kit.ellipsoid((0, 0, 0), r, rings=8, segments=16)
    m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(tilt), (1, 0, 0)))
    m.apply_translation(c)
    return m


def chest():
    pts = smooth([(x, y, z) for x, z, y, _ in CHEST])
    r = np.interp(np.linspace(0, 1, len(pts)), np.linspace(0, 1, len(CHEST)), [p[3] for p in CHEST])
    return kit.sweep(pts, list(r), list(r), sections=10)


def head():
    from shapely.geometry import Polygon
    poly = Polygon(HEAD_TRI).buffer(HEAD_ROUND, resolution=4)
    m = kit.flat_shape(list(poly.exterior.coords)[:-1], HEAD_THICK)
    # Rounder at the front: push the front face's middle forward.
    v = m.vertices
    v[:, 2] *= 1 + 0.6 * (1 - (v[:, 0] / 0.46) ** 2).clip(0, 1)
    m.vertices = v
    m.apply_translation(HEAD_CENTRE)
    return m


def align(mesh, normal):
    m = trimesh.geometry.align_vectors((0, 0, 1), normal)
    mesh.apply_transform(m)
    return mesh


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    a, b, d = EYE_R
    white = kit.ellipsoid(c, EYE_R, rings=10, segments=14)
    facets = []
    # Facets over the front and outer side of the eye, rows of oblongs.
    for lat in np.linspace(-55, 60, 6):
        n = 5 if abs(lat) < 40 else 4
        for lon in np.linspace(-25, 105, n) + (12 if int(lat) % 2 else 0):
            la, lo = math.radians(lat), math.radians(lon)
            # Direction from the eye's middle: lon 0 is straight forward (-z), 90 out sideways.
            d0 = np.array([side * math.sin(lo) * math.cos(la), math.sin(la), -math.cos(lo) * math.cos(la)])
            p = c + d0 * (a, b, d)
            nrm = d0 / np.array([a, b, d]) ** 2 * np.array([a, b, d])
            nrm /= np.linalg.norm(nrm)
            f = kit.ellipsoid((0, 0, 0), FACET, rings=3, segments=6)
            facets.append(align(f, nrm).apply_translation(p) or f)
    # One bigger oblong pupil, looking forward and a little in.
    d0 = np.array([-side * 0.25, 0.1, -1.0])
    d0 /= np.linalg.norm(d0)
    p = c + d0 * (a, b, d) * 1.0
    pupil = kit.ellipsoid((0, 0, 0), PUPIL, rings=5, segments=10)
    pupil.apply_transform(trimesh.geometry.align_vectors((0, 0, 1), d0))
    pupil.apply_translation(p)
    return white, facets + [pupil]


def arm(side):
    pts = [np.array(p) * (side, 1, 1) for p in ARM]
    parts = []
    for (a, b), r in zip(zip(pts, pts[1:]), ARM_R):
        parts.append(kit.sweep([a, (a + b) / 2, b], [r] * 3, [r] * 3, sections=8))
    for p in pts[1:]:
        parts.append(kit.ellipsoid(p, (ARM_R[1] * 0.95,) * 3, rings=5, segments=8))
    # Spikes along the inside of the femur (towards the middle and down).
    a, b = pts[1], pts[2]
    spikes = []
    for k in range(SPIKES):
        t = 0.2 + 0.6 * k / (SPIKES - 1)
        base = a + (b - a) * t
        tip = base + np.array([-side * 0.12, -0.04, 0.06])
        spikes.append(trimesh.creation.cone(radius=0.028, height=0.13, sections=5,
                                            transform=trimesh.geometry.align_vectors((0, 0, 1), tip - base)))
        spikes[-1].apply_translation(base)
    body = kit.trimesh.util.concatenate(parts)
    line = kit.trimesh.util.concatenate([kit.outline_shell(m, KEYLINE_W) for m in parts])
    return kit.trimesh.util.concatenate([body] + spikes), line, pts[0]


def leg(side, hip, angle, reach, knee_up):
    a = math.radians(angle)
    d = np.array([side * math.cos(a), 0, -math.sin(a)])
    hip = np.array(hip) * (side, 1, 1)
    knee = hip + d * reach * 0.35 + (0, knee_up, 0)
    foot = hip + d * reach
    foot[1] = LEG_R
    pts = smooth([hip, knee, foot], 0)
    m = kit.tube(pts, LEG_R, sections=6)
    line = kit.tube(pts, LEG_R + KEYLINE_W, sections=6)
    line.invert()
    return kit.trimesh.util.concatenate([m]), line, hip


def walk_keys(sign, phase, hip):
    """One leg over the loop: its pair steps in the first half (phase 0)
    or the second (phase 0.5). Turn about up moves a right foot forward
    with a positive angle; `sign` flips it for the left."""
    def pose(u):
        u = (u - phase) % 1
        # Step half: 0..0.5. Feint, pull back, pause, step, plant.
        marks = [(0.0, -1, 0), (0.08, -1 + FEINT[0] * 2, FEINT[1]), (0.17, -1, 0), (0.25, -1, 0),
                 (0.36, 0, LIFT), (0.46, 1, 0), (0.5, 1, 0), (1.0, -1, 0)]
        for (t0, s0, l0), (t1, s1, l1) in zip(marks, marks[1:]):
            if u <= t1:
                f = (u - t0) / (t1 - t0) if t1 > t0 else 1
                f = f * f * (3 - 2 * f)
                return s0 + (s1 - s0) * f, l0 + (l1 - l0) * f
        return -1, 0
    keys = []
    n = 48
    for i in range(n + 1):
        s, l = pose(i / n)
        keys.append([round(i / n, 4), [0, round(l, 4), 0], [1, 1, 1], round(sign * s * SWING, 3)])
    return keys


def build():
    cat = kit.trimesh.util.concatenate
    ab, wg, ch, hd = abdomen(), wings(), chest(), head()
    whites, facets = [], []
    for side in (1, -1):
        w, f = eye(side)
        whites.append(w)
        facets += f
    antennae = [kit.tube(smooth([np.array(p) * (s, 1, 1) for p in ANTENNA], 2), 0.022, sections=5, joints=False)
                for s in (1, -1)]
    mouth = kit.tube(MOUTH, 0.02, sections=5)
    parts = {
        "Abdomen": ab, "Wings": wg, "Chest": ch, "Head": hd,
        "Eyes": cat(whites), "Facets": cat(facets), "Antennae": cat(antennae),
        "Outline": cat([kit.outline_shell(m, KEYLINE_W) for m in (ab, wg)]),
        "ChestLine": cat([kit.outline_shell(ch, KEYLINE_W), mouth]),
        "HeadLine": cat([kit.outline_shell(m, KEYLINE_W) for m in [hd] + whites]),
    }
    colours = {"Abdomen": GREY, "Wings": RED, "Chest": RED, "Head": RED, "Eyes": WHITE, "Facets": BLACK,
               "Antennae": BLACK, "Outline": BLACK, "ChestLine": BLACK, "HeadLine": BLACK}
    shoulders = {}
    for side, n in ((1, "R"), (-1, "L")):
        a, line, shoulder = arm(side)
        parts[f"Arm{n}"], parts[f"ArmLine{n}"] = a, line
        colours[f"Arm{n}"], colours[f"ArmLine{n}"] = RED, BLACK
        shoulders[n] = shoulder
    r3 = lambda v: [round(float(x), 3) for x in v]
    legs = []
    moving = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hip, angle, reach, knee) in LEGS.items():
            m, line, h = leg(side, hip, angle, reach, knee)
            parts[f"Leg{n}{i}"], parts[f"LegLine{n}{i}"] = m, line
            colours[f"Leg{n}{i}"], colours[f"LegLine{n}{i}"] = GREY, BLACK
            # Diagonal pairs: right middle with left hind, then the others.
            first = (i == "2") == (side == 1)
            legs.append(([f"Leg{n}{i}", f"LegLine{n}{i}"], h, side, 0 if first else 0.5))
    mantis = list(parts)
    head_parts = ["Head", "HeadLine", "Eyes", "Facets", "Antennae"]
    arms = {n: [f"Arm{n}", f"ArmLine{n}"] for n in "RL"}
    q = lambda v: round(v, 4)
    # Flee: outer movers first (as the preview nests them).
    t_stop, t_up, t_hold, t_down = 0.08, 0.28, 0.78, 0.95
    rear_hinge = (0, 0.6, 1.0)   # over the hind feet (the walk's sway turns about here)
    # The chest, head, arms and middle legs rear up about the chest's back
    # joint; the abdomen and hind legs stay down, so it rests on them.
    front = [n for n in mantis if n not in ("Abdomen", "Wings", "Outline") and not n.endswith("3")]
    waist = (0, CHEST[0][2], CHEST[0][1])
    neck = (0, CHEST[-1][2], CHEST[-1][1])
    moving.append({"parts": front, "hinge": r3(waist), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0], [t_stop, [0, 0, 0], [1, 1, 1], 0],
                            [t_up, [0, 0, 0], [1, 1, 1], REAR], [t_hold, [0, 0, 0], [1, 1, 1], REAR],
                            [t_down, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]})
    # Walk: the body sways and the head looks about (outer, with no event).
    sway = [[q(i / 8), [0, 0, 0], [1, 1, 1], round(SWAY * math.sin(2 * math.pi * i / 8), 3)] for i in range(9)]
    moving.append({"parts": mantis, "hinge": r3(rear_hinge), "axis": [0, 0, 1], "keys": sway,
                   "stillDuring": ["flee"]})
    look = [[q(i / 8), [0, 0, 0], [1, 1, 1], round(HEAD_TURN * math.sin(2 * math.pi * (i / 8 + 0.25)), 3)]
            for i in range(9)]
    moving.append({"parts": head_parts, "hinge": r3(neck), "keys": look, "stillDuring": ["flee"]})
    for n, side in (("R", 1), ("L", -1)):
        s = shoulders[n]
        moving.append({"parts": arms[n], "hinge": r3(s), "axis": [1, 0, 0], "onEvent": "flee",
                       "keys": [[0, [0, 0, 0], [1, 1, 1], 0], [t_stop, [0, 0, 0], [1, 1, 1], 0],
                                [q(t_up + 0.05), [0, 0, 0], [1, 1, 1], ARM_RAISE],
                                [t_hold, [0, 0, 0], [1, 1, 1], ARM_RAISE],
                                [t_down, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]})
        moving.append({"parts": arms[n], "hinge": r3(s), "axis": [0, 1, 0], "onEvent": "flee",
                       "keys": [[0, [0, 0, 0], [1, 1, 1], 0], [t_stop, [0, 0, 0], [1, 1, 1], 0],
                                [q(t_up + 0.05), [0, 0, 0], [1, 1, 1], side * ARM_IN],
                                [t_hold, [0, 0, 0], [1, 1, 1], side * ARM_IN],
                                [t_down, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]})
    for names, h, side, phase in legs:
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, phase, h), "linear": True,
                       "stillDuring": ["flee"]})
    # Preview only: ground.
    ground = trimesh.creation.box(extents=(6, 0.04, 7))
    ground.apply_translation((0, -0.02, 0.3))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    extras = {"previewOnly": ["PreviewGround"], "moving": moving, "loopSeconds": LOOP_SECONDS,
              "eventSeconds": {"flee": PRAY_SECONDS}, "motionFrames": 72, "eventFrames": {"flee": 60},
              "motionView": {"azimuth": -55, "elevation": 18},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 10, "zoom": 1.1}},
              "previewViews": {"front": {"azimuth": 0, "elevation": 8}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
