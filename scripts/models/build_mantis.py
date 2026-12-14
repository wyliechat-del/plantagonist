"""Builds the Praying Mantis (Wylie's brief, 2026-12-14: designed from the
current creatures, cues from the spider and wasp; red and warm grey; big
eyes made of lots of oblong shapes). A long abdomen that lies low and
tapers to a point, red wing covers on top, a slim upright chest, a
triangle head with big compound eyes (white, covered in small black
oblong facets, one bigger oblong pupil) and two antennae, folded spiked
front legs and four thin walking legs. Black keyline.
v2 (Wylie): the fat red front legs walk too (tripod gait), bulbous
fly-style eyes with big pupils, head 20% bigger with the nut's smile, and
the front legs fold into the praying pose clear of the head.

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
# v3: wing covers twice as big (1.33 wider, 1.58 longer), front edge kept.
WINGS = ((0, 1.2, 1.65), (0.36, 0.1, 1.9), -4)   # centre, radii, tilt (degrees, tip down)
# Chest: from its back (over the hips) up and forward to the neck: (x, z, y, radius).
CHEST = [(0.0, -0.3, 1.0, 0.17), (0.0, -0.65, 1.3, 0.14), (0.0, -0.95, 1.75, 0.13), (0.0, -1.08, 2.05, 0.12)]
# Head: a triangle seen from the front (eyes at the top corners), point down.
HEAD_GROW = 1.2                 # v2: Wylie, a little bigger
HEAD_CENTRE = (0, 2.3, -1.2)
HEAD_TRI = [(-0.36 * HEAD_GROW, 0.22 * HEAD_GROW), (0.36 * HEAD_GROW, 0.22 * HEAD_GROW), (0, -0.33 * HEAD_GROW)]
HEAD_ROUND = 0.1
HEAD_THICK = 0.36 * 1.1
# Eyes (v2): big bulbous balls like the fly's, black keyline, big pupil.
EYE = (0.47, 2.6, -1.2)         # right eye (x mirrored for the left)
EYE_R = (0.3, 0.32, 0.3)
PUPIL_R = 0.16                  # Wylie: bigger than the fly's (fly 0.1 on a 0.27 eye)
PUPIL_LOOK = (0.45, 0.08, -1.0)   # out, up, forward
ANTENNA = [(0.08, 2.66, -1.3), (0.2, 3.4, -1.55), (0.36, 4.1, -1.5), (0.55, 4.6, -1.3)]   # v3: longer
ANTENNA_WAVE = (12, 8)       # degrees the antennae wave side to side and forward/back
# Smile: the nut's crooked smile with the tick at its right end (front
# view), nut drawing px scaled onto the head (+x shows on the left).
NUT_MOUTH = [(80, 175), (45, 163), (5, 170), (-30, 192), (-50, 213)]
NUT_TICK = [(-35, 250), (-42, 228), (-50, 213), (-68, 210), (-85, 211)]
MOUTH_AT = (0.0, -0.2)          # (x, y) from HEAD_CENTRE for nut px (0, 190)
MOUTH_SCALE = 0.0024            # studs per nut px
MOUTH_R = 0.022

# Front legs (v2, Wylie: they walk too, bigger and fatter than the others).
# Right side; left mirrored. Shoulder, coxa end, knee; the fore leg runs
# from the knee to the foot on the ground.
ARM = [(0.13, 1.62, -0.98), (0.24, 1.2, -1.3), (0.5, 1.05, -1.62)]
ARM_R = (0.09, 0.11)            # coxa, femur
FOOT = (0.72, 0.08, -1.9)
FORE_R = 0.08
# v3: the fore leg is a wide flat paddle (Wylie's paint over), narrow at
# the knee, widest near the bottom, rounded end on the ground.
PADDLE = [(0.0, 0.09, 0.075), (0.2, 0.17, 0.07), (0.45, 0.23, 0.065), (0.7, 0.26, 0.065), (0.88, 0.25, 0.065),
          (0.97, 0.2, 0.06), (1.0, 0.11, 0.05)]   # (share knee to foot, half width, half thickness)
# v3: little flat feet on the four grey legs: length, width, thickness.
LEG_FOOT = (0.44, 0.17, 0.045)
SPIKES = 5
# Praying pose (seen after the rear): the femur points forward and a
# little up from the shoulder, the fore leg folds back down along it.
PRAY_FEMUR = (-0.04, 0.5, -1.0)
PRAY_FORE = (0.0, -1.0, 0.55)
# Walking legs: hip (x, y, z), the way the foot points (degrees from
# straight out, positive forward), reach out to the foot, knee height.
LEGS = {"2": ((0.12, 0.98, -0.2), 35, 1.5, 0.55), "3": ((0.14, 0.95, 0.15), -40, 1.8, 0.6)}
LEG_R = 0.045

# Walk
# One loop: each of the 6 legs steps once, one at a time (Wylie), seconds:
LEG_STEP = 0.9               # a grey leg's step
FRONT_STEP = 2.2             # a front leg's step, back and step again (slower, Wylie)
SHIFT = 0.45                 # after each step all planted feet push back together
LOOP_SECONDS = 4 * (LEG_STEP + SHIFT) + 2 * (FRONT_STEP + SHIFT)
# Order the legs step in (v3b): right hind, middle, front, then the left.
STEP_ORDER = ["R3", "R2", "R1", "L3", "L2", "L1"]
SWING = 18                   # degrees each leg swings either side of its rest angle
LIFT = 0.28                   # studs a leg lifts on its real step
SWAY = 2.5                   # degrees the body sways side to side
HEAD_TURN = 8                # degrees the head looks left and right
# Flee
PRAY_SECONDS = 3.0           # Wylie OK'd (as long as the snake's coil)
REAR = 38                    # degrees the chest rears up from the abdomen (it rests on the hind legs)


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
    ball = kit.ellipsoid(c, EYE_R, rings=10, segments=14)
    # The pupil sits on the front of the eye, turned a little outward so it
    # shows from the side as well (as on the fly).
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.035), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * np.array(EYE_R) * 0.97)
    return ball, pupil


def ray_hit(mesh, origin, direction):
    """Distance along a ray to the mesh's nearest face (no rtree needed)."""
    tri = mesh.triangles
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    d = np.asarray(direction, float)
    p = np.cross(d, e2)
    det = np.einsum("ij,ij->i", e1, p)
    ok = np.abs(det) > 1e-12
    inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
    s = np.asarray(origin, float) - tri[:, 0]
    u = np.einsum("ij,ij->i", s, p) * inv
    q = np.cross(s, e1)
    v = (q @ d) * inv
    t = np.einsum("ij,ij->i", e2, q) * inv
    hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
    return float(t[hit].min())


def smile(hd):
    """The nut's smile and tick, laid onto the front of the head."""
    def on_front(px, h):
        x = HEAD_CENTRE[0] + MOUTH_AT[0] + px * MOUTH_SCALE
        y = HEAD_CENTRE[1] + MOUTH_AT[1] + (h - 190) * MOUTH_SCALE
        o = np.array([x, y, HEAD_CENTRE[2] - 2])
        return o + (0, 0, ray_hit(hd, o, (0, 0, 1)) - MOUTH_R * 0.5)
    lines = [kit.tube([on_front(*p) for p in pts], MOUTH_R, sections=6) for pts in (NUT_MOUTH, NUT_TICK)]
    return kit.trimesh.util.concatenate(lines)


def arm(side):
    """A front leg: coxa and fat femur (ArmR/L, with spikes), and the fore
    leg from the knee to the foot (ForeR/L)."""
    pts = [np.array(p) * (side, 1, 1) for p in ARM]
    foot = np.array(FOOT) * (side, 1, 1)
    parts = []
    for (a, b), r in zip(zip(pts, pts[1:]), ARM_R):
        parts.append(kit.sweep([a, (a + b) / 2, b], [r] * 3, [r] * 3, sections=8))
    parts.append(kit.ellipsoid(pts[1], (ARM_R[1] * 0.95,) * 3, rings=5, segments=8))
    parts.append(kit.ellipsoid(pts[2], (ARM_R[1] * 1.0,) * 3, rings=5, segments=8))
    # Spikes along the inside of the femur (towards the middle and down).
    a, b = pts[1], pts[2]
    spikes = []
    for k in range(SPIKES):
        t = 0.2 + 0.6 * k / (SPIKES - 1)
        base = a + (b - a) * t
        tip = base + np.array([-side * 0.06, -0.12, 0.04])
        spikes.append(trimesh.creation.cone(radius=0.028, height=0.15, sections=5,
                                            transform=trimesh.geometry.align_vectors((0, 0, 1), tip - base)))
        spikes[-1].apply_translation(base)
    end = foot + (0, PADDLE[-1][2] - foot[1], 0)
    fore = [kit.sweep([pts[2] + (end - pts[2]) * u for u, _, _ in PADDLE], [w for _, w, _ in PADDLE],
                      [h for _, _, h in PADDLE], sections=12, up=(0, 0, 1))]
    cat = kit.trimesh.util.concatenate
    line = cat([kit.outline_shell(m, KEYLINE_W) for m in parts])
    fore_line = cat([kit.outline_shell(m, KEYLINE_W) for m in fore])
    return cat(parts + spikes), line, cat(fore), fore_line, pts[0], pts[2], foot


def turn_between(u, v):
    """Unit axis and degrees that turn direction u onto direction v."""
    u, v = np.asarray(u, float) / np.linalg.norm(u), np.asarray(v, float) / np.linalg.norm(v)
    ax = np.cross(u, v)
    ax /= np.linalg.norm(ax)
    return ax, math.degrees(math.acos(max(-1.0, min(1.0, float(u @ v)))))


def rot(axis, deg):
    return trimesh.transformations.rotation_matrix(math.radians(deg), axis)[:3, :3]


def pray_turns(side, shoulder, knee, foot, waist):
    """The two turns (shoulder, knee) that fold a front leg into the
    praying pose, worked out before the rear (the rear is the outer turn)."""
    rear = rot((1, 0, 0), REAR)
    s_up = rear @ (shoulder - waist) + waist
    femur = np.linalg.norm(knee - shoulder)
    fore = np.linalg.norm(foot - knee)
    d = np.array(PRAY_FEMUR) * (side, 1, 1)
    k_up = s_up + femur * d / np.linalg.norm(d)
    f_up = k_up + fore * np.array(PRAY_FORE) / np.linalg.norm(PRAY_FORE)
    back = rear.T
    k_rest = back @ (k_up - waist) + waist
    f_rest = back @ (f_up - waist) + waist
    ax1, a1 = turn_between(knee - shoulder, k_rest - shoulder)
    r1 = rot(ax1, a1)
    ax2, a2 = turn_between(foot - knee, r1.T @ (f_rest - k_rest))
    return (ax1, a1), (ax2, a2)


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
    # A little flat foot on the ground, pointing on out from the leg.
    from shapely.geometry import LineString
    ln, wd, th = LEG_FOOT
    shape = LineString([(0, 0), (ln - wd, 0)]).buffer(wd / 2, resolution=4)
    f = kit.flat_shape(list(shape.exterior.coords)[:-1], th)
    f.apply_transform(trimesh.transformations.rotation_matrix(math.radians(90), (1, 0, 0)))   # lie flat
    f.apply_transform(trimesh.transformations.rotation_matrix(math.atan2(-d[2], d[0]), (0, 1, 0)))
    f.apply_translation((foot[0] - d[0] * 0.04, th / 2, foot[2] - d[2] * 0.04))
    cat = kit.trimesh.util.concatenate
    return cat([m, f]), cat([line, kit.outline_shell(f, KEYLINE_W)]), hip


def walk_slots():
    """Loop share windows: for each leg its step, then a shift in which all
    the planted feet push back together (final, Wylie: the other legs stay
    still while a leg steps; front legs slower)."""
    total = sum((FRONT_STEP if k.endswith("1") else LEG_STEP) + SHIFT for k in STEP_ORDER)
    t, steps, shifts = 0.0, {}, []
    for k in STEP_ORDER:
        d = FRONT_STEP if k.endswith("1") else LEG_STEP
        steps[k] = (t / total, (t + d) / total)
        shifts.append(((t + d) / total, (t + d + SHIFT) / total))
        t += d + SHIFT
    return steps, shifts, total


def ease(f):
    f = min(1.0, max(0.0, f))
    return f * f * (3 - 2 * f)


def walk_keys(sign, leg):
    """One leg over the loop. Its foot steps from back (-1) to front (+1)
    in its own window while every other leg is still; after each step all
    planted feet push back a sixth of the way together. Turn about up moves
    a right foot forward with a positive angle; `sign` flips it for the
    left. A front leg steps, comes back, then steps again."""
    steps, shifts, _ = walk_slots()
    a, b = steps[leg]
    if leg.endswith("1"):
        marks = [(0.0, -1, 0), (0.15, 0, LIFT), (0.3, 1, 0), (0.36, 1, 0), (0.46, 0.3, LIFT * 0.5),
                 (0.56, -0.6, 0), (0.62, -0.6, 0), (0.76, 0.2, LIFT), (0.92, 1, 0), (1.0, 1, 0)]
    else:
        marks = [(0.0, -1, 0), (0.5, 0, LIFT), (1.0, 1, 0)]
    mine = STEP_ORDER.index(leg)
    later = shifts[mine:] + shifts[:mine]   # shifts from its own step on
    back = 2 / len(STEP_ORDER)

    def pose(u):
        if a <= u <= b:
            v = (u - a) / (b - a)
            for (t0, s0, l0), (t1, s1, l1) in zip(marks, marks[1:]):
                if v <= t1:
                    f = ease((v - t0) / (t1 - t0))
                    return s0 + (s1 - s0) * f, l0 + (l1 - l0) * f
        # Count the shifts done since this leg's step (wrapping round).
        since = (u - b) % 1
        done = 0.0
        for c, d in later:
            c0, d0 = (c - b) % 1, (d - b) % 1 or 1.0
            if since >= d0:
                done += 1
            elif since > c0:
                done += ease((since - c0) / (d0 - c0))
        return 1 - back * done, 0
    keys = []
    n = 288
    for i in range(n + 1):
        s, l = pose(i / n)
        keys.append([round(i / n, 4), [0, round(l, 4), 0], [1, 1, 1], round(sign * s * SWING, 3)])
    return keys


def build():
    cat = kit.trimesh.util.concatenate
    ab, wg, ch, hd = abdomen(), wings(), chest(), head()
    balls, pupils = [], []
    for side in (1, -1):
        b, p = eye(side)
        balls.append(b)
        pupils.append(p)
    antennae = [kit.tube(smooth([np.array(p) * (s, 1, 1) for p in ANTENNA], 2), 0.024, sections=5, joints=False)
                for s in (1, -1)]
    parts = {
        "Abdomen": ab, "Wings": wg, "Chest": ch, "Head": hd,
        "Eyes": cat(balls), "Pupils": cat(pupils), "AntennaR": antennae[0], "AntennaL": antennae[1],
        "Outline": cat([kit.outline_shell(m, KEYLINE_W) for m in (ab, wg)]),
        "ChestLine": kit.outline_shell(ch, KEYLINE_W),
        "HeadLine": cat([kit.outline_shell(m, KEYLINE_W) for m in [hd]] +
                        [kit.outline_shell(m, KEYLINE_W * 1.3) for m in balls] + [smile(hd)]),
    }
    colours = {"Abdomen": GREY, "Wings": RED, "Chest": RED, "Head": RED, "Eyes": WHITE, "Pupils": BLACK,
               "AntennaR": BLACK, "AntennaL": BLACK, "Outline": BLACK, "ChestLine": BLACK, "HeadLine": BLACK}
    front_legs = {}
    for side, n in ((1, "R"), (-1, "L")):
        a, line, fore, fore_line, shoulder, knee, foot = arm(side)
        parts[f"Arm{n}"], parts[f"ArmLine{n}"] = a, line
        parts[f"Fore{n}"], parts[f"ForeLine{n}"] = fore, fore_line
        colours[f"Arm{n}"], colours[f"Fore{n}"] = RED, RED
        colours[f"ArmLine{n}"], colours[f"ForeLine{n}"] = BLACK, BLACK
        front_legs[n] = (side, shoulder, knee, foot)
    r3 = lambda v: [round(float(x), 3) for x in v]
    legs = []
    moving = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hip, angle, reach, knee) in LEGS.items():
            m, line, h = leg(side, hip, angle, reach, knee)
            parts[f"Leg{n}{i}"], parts[f"LegLine{n}{i}"] = m, line
            colours[f"Leg{n}{i}"], colours[f"LegLine{n}{i}"] = GREY, BLACK
            legs.append(([f"Leg{n}{i}", f"LegLine{n}{i}"], h, side, f"{n}{i}"))
    for n, (side, shoulder, _, _) in front_legs.items():
        legs.insert(0, ([f"Arm{n}", f"ArmLine{n}", f"Fore{n}", f"ForeLine{n}"], shoulder, side,
                        f"{n}1"))
    mantis = list(parts)
    head_parts = ["Head", "HeadLine", "Eyes", "Pupils", "AntennaR", "AntennaL"]
    arms = {n: [f"Arm{n}", f"ArmLine{n}", f"Fore{n}", f"ForeLine{n}"] for n in "RL"}
    q = lambda v: round(v, 4)
    # Flee: outer movers first (as the preview nests them).
    t_stop, t_up, t_hold, t_down = 0.08, 0.28, 0.78, 0.95
    rear_hinge = (0, 0.6, 1.0)   # over the hind feet (the walk's sway turns about here)
    # The chest, head and front legs rear up about the chest's back joint;
    # the abdomen, middle and hind legs stay down, so it rests on them.
    front = [n for n in mantis if n not in ("Abdomen", "Wings", "Outline") and not n[-1] in "23"]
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
    # Antennae wave slowly all the time (in the flee too): side to side
    # once a loop, forward and back twice, the left a little behind.
    for n, side, lag in (("R", 1, 0.0), ("L", -1, 0.3)):
        base = np.array(ANTENNA[0]) * (side, 1, 1)
        for ax, amp, times in (((0, 0, 1), ANTENNA_WAVE[0] * side, 1), ((1, 0, 0), ANTENNA_WAVE[1], 2)):
            keys = [[q(i / 16), [0, 0, 0], [1, 1, 1], round(amp * math.sin(2 * math.pi * (times * i / 16 + lag)), 3)]
                    for i in range(17)]
            moving.append({"parts": [f"Antenna{n}"], "hinge": r3(base), "axis": list(ax), "keys": keys})
    # Front legs fold into the praying pose: the whole leg turns up at the
    # shoulder, then the fore leg folds back down at the knee.
    for n, (side, s, k, f) in front_legs.items():
        (ax1, a1), (ax2, a2) = pray_turns(side, s, k, f, np.array(waist))
        for parts_, hinge, ax, ang, t_in in ((arms[n], s, ax1, a1, t_up), (arms[n][2:], k, ax2, a2, q(t_up + 0.08))):
            moving.append({"parts": parts_, "hinge": r3(hinge), "axis": r3(ax), "onEvent": "flee",
                           "keys": [[0, [0, 0, 0], [1, 1, 1], 0], [t_stop, [0, 0, 0], [1, 1, 1], 0],
                                    [t_in, [0, 0, 0], [1, 1, 1], round(ang, 2)],
                                    [t_hold, [0, 0, 0], [1, 1, 1], round(ang, 2)],
                                    [t_down, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]})
    for names, h, side, leg_id in legs:
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, leg_id), "linear": True,
                       "stillDuring": ["flee"]})
    # Preview only: ground.
    ground = trimesh.creation.box(extents=(6, 0.04, 7))
    ground.apply_translation((0, -0.02, 0.3))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    extras = {"previewOnly": ["PreviewGround"], "moving": moving, "loopSeconds": LOOP_SECONDS,
              "eventSeconds": {"flee": PRAY_SECONDS}, "motionFrames": 250, "eventFrames": {"flee": 60},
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
