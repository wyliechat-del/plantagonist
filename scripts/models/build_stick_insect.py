"""Builds the Stick Insect (Wylie's brief, build 26M, 2026-12-16). A long
thin body: a leaf-shaped back section (abdomen) f4bb47 whose tail curves up
a little, a thin rod front body (thorax) a1633b, and a big triangle head
a1633b (bigger than a real one) with the mantis's bobble eyes and smile.
Front legs a1633b, twice as thick as the others and reaching forward;
middle and back legs f4bb47, thin, the back pair sitting wide. Antennae
and feet 653a2a. Black keyline on the body and head only (none on legs or
antennae, like the centipede).
v2 (Wylie): the body curves (tail low, rising to a neck that curves up),
the head hangs lower off the neck looking straight ahead, the back section
is a tall thin leaf-shaped fin with darker veins, the walk is half speed
with a stop to look left and right after each cycle, and the flee curve is
bigger (two bends) so the front legs go higher.

Usage (from the repo root):
  python3 scripts/models/build_stick_insect.py models/creatures/StickInsect.glb

Front is -Z, y 0 is the ground, about 6 studs from the head to the tail
(a Small creature), the antennae about 2 more.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always): alternating tripod gait with all six legs, the front legs
  too: R1 L2 R3 together, then L1 R2 L3. A planted foot goes back at the
  body's speed (WALK_SPEED) so it stays put on the ground. One cycle takes
  the first "walkShare" of the loop; then it stands still and the head
  looks left and right (the game stops moving it and pauses the walk sound).
  Antennae wave slowly all the time, on their own clock (ANTENNA_SECONDS).
  "onEvent": "flee" (FLEE_SECONDS): it stops, the front body (chest, neck,
  head and front legs) rears up about the middle hips and bends again at
  BEND_Z (the head turning back to look forward), so it stands on the back
  four legs, which walk it backwards (BACK_DISTANCE) while the front legs
  wave in the air; then it settles down again.

Parts:
  Abdomen, Veins                 leaf fin and its darker veins
  Thorax, Chest, Neck, Head      body (Thorax: the rod from the abdomen to
                                 the middle hips; Chest: to BEND_Z; Neck: on to the head)
  Eyes, Pupils                   white bobble eyes, black pupils
  Outline, ThoraxLine, ChestLine, NeckLine, HeadLine   black keylines (HeadLine has the smile)
  AntennaR1-3, AntennaL1-3      653a2a, base to tip (v3: three segments)
  LegR1-3, LegL1-3               legs, front to back
  FootR1-3, FootL1-3             653a2a feet
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

BACK_COLOUR = (244, 187, 71, 255)    # f4bb47 (Wylie): abdomen, middle and back legs
FRONT_COLOUR = (161, 99, 59, 255)    # a1633b (Wylie): thorax, chest, head, front legs
DARK = (101, 58, 42, 255)            # 653a2a (Wylie): antennae and feet
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
KEYLINE_W = 0.03

# Body (studs). v2 (Wylie): a gentle curve in side view, the tail low and
# the body rising to a neck that curves up at the front. Spine as (z, y),
# head end first; every body piece follows it.
SPINE = [(-2.62, 1.66), (-2.3, 1.42), (-1.85, 1.2), (-1.15, 1.05), (-0.3, 0.97), (0.6, 0.92), (1.6, 0.85),
         (2.5, 0.74), (3.4, 0.58)]
ROD_R = 0.12                          # thorax, chest and neck radius
WAIST_Z = -0.3                        # where the thorax meets the abdomen
MID_HIP_Z = -1.15                     # the chest rears about here (the middle legs' hips)
BEND_Z = -1.85                        # v2: the neck bends up again here in the flee
NECK_Z = -2.62
# Abdomen (v2, Wylie: a vertical fin with a leaf look): along the spine
# from the waist to the tail, (z, half width, half height); tall and thin,
# widest in the middle, pointed at the tail. A midrib and side veins on
# each face (VEIN, darker gold, my pick).
FIN = [(-0.3, 0.1, 0.09), (0.3, 0.11, 0.27), (0.9, 0.11, 0.37), (1.5, 0.11, 0.4), (2.2, 0.1, 0.34),
       (2.9, 0.08, 0.2), (3.4, 0.03, 0.03)]
VEIN = (190, 136, 40, 255)            # be8828
VEIN_R = 0.02
VEIN_ZS = [0.15, 0.6, 1.05, 1.5, 1.95, 2.4, 2.8]   # where side veins leave the midrib
VEIN_BACK = 0.55                      # how far back (studs) a side vein runs
VEIN_REACH = 0.8                      # share of the fin's half height it reaches
# Head (Wylie: a bigger triangle than a real one): seen from the front,
# eyes at the top corners, point down, like the mantis's. v2 (Wylie): it
# hangs lower off the front of the neck, face still looking straight ahead.
HEAD_CENTRE = (0.0, 1.5, -2.86)
HEAD_TRI = [(-0.42, 0.26), (0.42, 0.26), (0.0, -0.4)]
HEAD_ROUND = 0.1
HEAD_THICK = 0.38
EYE = (0.42, 1.82, -2.86)             # right eye (x mirrored for the left)
EYE_R = (0.21, 0.22, 0.21)
PUPIL_R = 0.12
PUPIL_LOOK = (0.45, 0.08, -1.0)       # out, up, forward
# Smile: the nut's crooked smile with the tick, as on the mantis.
NUT_MOUTH = [(80, 175), (45, 163), (5, 170), (-30, 192), (-50, 213)]
NUT_TICK = [(-35, 250), (-42, 228), (-50, 213), (-68, 210), (-85, 211)]
MOUTH_AT = (0.0, -0.17)               # (x, y) from HEAD_CENTRE for nut px (0, 190)
MOUTH_SCALE = 0.0021
MOUTH_R = 0.02
# Antennae: from the top of the head forward, up and out (right side).
ANTENNA = [(0.1, 1.77, -2.99), (0.25, 2.17, -3.49), (0.45, 2.42, -4.14), (0.7, 2.47, -4.79)]
ANTENNA_R = 0.022
ANTENNA_GROW = 2.0                    # v3 (Wylie): twice as long
ANTENNA_SEGMENTS = 3                  # v3 (Wylie): two extra segments, each waving on the one before
ANTENNA_WAVE = [(8, 6), (10, 8), (13, 10)]   # degrees each segment turns side to side, and up and down
ANTENNA_LAG = 0.12                    # share of a wave each segment runs behind the one before
ANTENNA_SECONDS = 2.6                 # one slow wave
# Legs: hip z on the spine, x out from the middle, knee and foot (right
# side; left mirrored), radius.
LEG_R = 0.045
FRONT_R = 2 * LEG_R                   # Wylie: front legs twice as fat
LEGS = {
    "1": (-2.3, 0.1, (0.8, 1.75, -2.65), (1.05, 0.0, -3.75), FRONT_R),
    "2": (MID_HIP_Z, 0.1, (0.75, 1.7, -1.25), (1.9, 0.0, -1.35), LEG_R),
    "3": (-0.35, 0.1, (0.85, 1.75, 0.05), (2.0, 0.0, 1.45), LEG_R),
}
FOOT = (0.36, 0.15, 0.05)             # flat foot: length, width, thickness
# Walk. v2 (Wylie): half speed; after each walk cycle it stops and looks
# left and right, then walks on (the game pauses the walk sound then).
WALK_SPEED = 1.0                      # studs a second
WALK_SECONDS = 1.8                    # one full tripod cycle (v1: 0.9 at 2 st/s, same stride)
LOOK_SECONDS = 1.8                    # the stop: look left, look right, back to the front
LOOP_SECONDS = WALK_SECONDS + LOOK_SECONDS
WALK_SHARE = WALK_SECONDS / LOOP_SECONDS
HALF_STRIDE = WALK_SPEED * WALK_SECONDS / 4   # the body goes 2 half strides while a foot is planted
LOOK = 30                             # degrees the head turns each way
LIFT = 0.3
WALK_SAMPLES = 72
# Flee. v2 (Wylie): a bigger curve so the front legs lift higher: the
# chest rears at the middle hips and the neck bends up again at BEND_Z;
# the head turns back down so it keeps looking forward.
FLEE_SECONDS = 3.0
REAR = 30                             # degrees the chest rears up at the middle hips
BEND = 28                             # and the neck on top of that
BACK_DISTANCE = 2.0                   # studs it backs away over the flee
FRONT_UP = 45                         # degrees the front legs lift (forward and up) at the shoulder in the flee
WAVE = 18                             # degrees either side they wave
WAVES = 4                             # waves in the flee
FLEE_SAMPLES = 120
T_UP, T_BACK, T_SETTLE = 0.1, 0.14, 0.86   # reared by, backing from, backing until / settling from
# The tripod walk the back legs do while backing away (as v1's walk).
BACK_CYCLE = 1.8                      # studs backed per tripod cycle


def spine_pts(z0, z1, n):
    """n points along the smoothed spine from z0 to z1."""
    fine = smooth([(0.0, y, z) for z, y in SPINE], 3)
    fz = np.array([p[2] for p in fine])
    fy = np.array([p[1] for p in fine])
    order = np.argsort(fz)
    return [np.array([0.0, float(np.interp(z, fz[order], fy[order])), z]) for z in np.linspace(z0, z1, n)]


def spine_point_y(z):
    return float(spine_pts(z, z, 1)[0][1])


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


def fin_at(z):
    k = [f[0] for f in FIN]
    return float(np.interp(z, k, [f[1] for f in FIN])), float(np.interp(z, k, [f[2] for f in FIN]))


def abdomen():
    pts = spine_pts(FIN[0][0], FIN[-1][0], 40)
    w, h = zip(*(fin_at(p[2]) for p in pts))
    return kit.sweep(pts, list(w), list(h), sections=16)


def fin_surface(z, share, side):
    """A point on one face of the fin at z, `share` of the half height up
    (negative down), just proud of the surface."""
    w, h = fin_at(z)
    x = w * math.sqrt(max(0.0, 1 - share * share))
    return np.array([side * (x + VEIN_R * 0.3), spine_point_y(z) + share * h, z])


def veins():
    cat = kit.trimesh.util.concatenate
    out = []
    for side in (1, -1):
        zs = np.linspace(FIN[0][0] + 0.1, FIN[-1][0] - 0.15, 24)
        out.append(kit.tube([fin_surface(z, 0, side) for z in zs], VEIN_R, sections=5, joints=False))
        for z0 in VEIN_ZS:
            for up in (1, -1):
                pts = []
                for t in np.linspace(0, 1, 6):
                    z = z0 + VEIN_BACK * t
                    pts.append(fin_surface(z, up * VEIN_REACH * (t ** 0.8), side))
                out.append(kit.tube(pts, VEIN_R * 0.8, sections=4, joints=False))
    return cat(out)


def rod(z0, z1, end_ball):
    pts = spine_pts(z0, z1, 8)
    m = kit.sweep(pts, [ROD_R] * len(pts), [ROD_R] * len(pts), sections=10)
    if end_ball:
        m = kit.trimesh.util.concatenate([m, kit.ellipsoid(pts[-1], (ROD_R * 1.12,) * 3, rings=6, segments=10)])
    return m


def head():
    from shapely.geometry import Polygon
    poly = Polygon(HEAD_TRI).buffer(HEAD_ROUND, resolution=4)
    m = kit.flat_shape(list(poly.exterior.coords)[:-1], HEAD_THICK)
    v = m.vertices
    v[:, 2] *= 1 + 0.6 * (1 - (v[:, 0] / 0.52) ** 2).clip(0, 1)   # rounder at the front
    m.vertices = v
    m.apply_translation(HEAD_CENTRE)
    return m


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, EYE_R, rings=10, segments=14)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.03), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * np.array(EYE_R) * 0.97)
    return ball, pupil


def ray_hit(mesh, origin, direction):
    """Distance along a ray to the mesh's nearest face."""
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
    def on_front(px, h):
        x = HEAD_CENTRE[0] + MOUTH_AT[0] + px * MOUTH_SCALE
        y = HEAD_CENTRE[1] + MOUTH_AT[1] + (h - 190) * MOUTH_SCALE
        o = np.array([x, y, HEAD_CENTRE[2] - 2])
        return o + (0, 0, ray_hit(hd, o, (0, 0, 1)) - MOUTH_R * 0.5)
    return kit.trimesh.util.concatenate([kit.tube([on_front(*p) for p in pts], MOUTH_R, sections=6)
                                        for pts in (NUT_MOUTH, NUT_TICK)])


def leg(side, hip, knee, foot, r):
    """Two segments (thigh and shin) with a knee, and a flat foot."""
    hip, knee, foot = (np.array(p, float) * (side, 1, 1) for p in (hip, knee, foot))
    foot[1] = r
    m = kit.tube([hip, knee, foot], r, sections=8 if r > LEG_R else 6)
    m = kit.trimesh.util.concatenate([m, kit.ellipsoid(hip, (r,) * 3, rings=3, segments=6)])
    d = foot - knee
    d[1] = 0
    d /= np.linalg.norm(d)
    from shapely.geometry import LineString
    ln, wd, th = FOOT
    shape = LineString([(0, 0), (ln - wd, 0)]).buffer(wd / 2, resolution=4)
    f = kit.flat_shape(list(shape.exterior.coords)[:-1], th)
    f.apply_transform(trimesh.transformations.rotation_matrix(math.radians(90), (1, 0, 0)))   # lie flat
    f.apply_transform(trimesh.transformations.rotation_matrix(math.atan2(-d[2], d[0]), (0, 1, 0)))
    f.apply_translation((foot[0] - d[0] * 0.05, th / 2, foot[2] - d[2] * 0.05))
    ankle = kit.ellipsoid(foot + (0, 0.02, 0), (r * 1.05,) * 3, rings=4, segments=8)
    return m, kit.trimesh.util.concatenate([f, ankle]), hip, foot


def tripod_place(p):
    """A foot's place (+1 front, -1 back) and lift at cycle share p: planted
    for the first half (front to back), swinging forward the second."""
    if p < 0.5:
        return 1 - 4 * p, 0.0
    f = (p - 0.5) * 2
    return -1 + 2 * f * f * (3 - 2 * f), LIFT * math.sin(math.pi * f)


def swing_degrees(hip, foot):
    """Degrees a leg turns about up at its hip to move its foot HALF_STRIDE
    studs along the body (the foot's sideways distance from the hip does
    the moving, so the feet keep step with the body)."""
    return math.degrees(HALF_STRIDE / abs(foot[0] - hip[0]))


def walk_keys(sign, swing, phase):
    """One tripod cycle over the walk share of the loop, then still (all
    feet planted) while it looks about."""
    keys = []
    for i in range(WALK_SAMPLES + 1):
        u = i / WALK_SAMPLES
        place, lift = tripod_place((min(u / WALK_SHARE, 1.0) + phase) % 1)
        keys.append([round(u, 4), [0, round(lift, 4), 0], [1, 1, 1], round(sign * place * swing, 3)])
    return keys


def ramp(u, a, b):
    f = min(1.0, max(0.0, (u - a) / (b - a)))
    return f * f * (3 - 2 * f)


def back_travel(u):
    """Studs backed away by flee share u: speeds up, steady, slows down."""
    span = T_SETTLE - T_BACK
    x = min(1.0, max(0.0, (u - T_BACK) / span))
    ease = 0.15   # share spent speeding up (and slowing down)
    v = 1 / (1 - ease)   # steady speed, as distance share per span share
    if x < ease:
        d = v * x * x / (2 * ease)
    elif x > 1 - ease:
        y = 1 - x
        d = 1 - v * y * y / (2 * ease)
    else:
        d = v * (x - ease / 2)
    return BACK_DISTANCE * d


def flee_leg_keys(sign, swing, phase):
    """Back four legs in the flee: the tripod walk run backwards, the
    cycle following the distance backed (planted feet go forward under the
    body as it goes back), easing back to rest at the end."""
    cycle = BACK_CYCLE
    keys = []
    for i in range(FLEE_SAMPLES + 1):
        u = i / FLEE_SAMPLES
        p = (phase + back_travel(u) / cycle) % 1
        place, lift = tripod_place(p)
        env = ramp(u, T_BACK - 0.06, T_BACK) * (1 - ramp(u, T_SETTLE, T_SETTLE + 0.08))
        keys.append([round(u, 4), [0, round(lift * env, 4), 0], [1, 1, 1], round(-sign * place * swing * env, 3)])
    return keys


def antenna(side):
    """v3: twice as long, cut into ANTENNA_SEGMENTS equal pieces (a small
    ball at each joint). Returns the pieces and each one's base point."""
    first = np.array(ANTENNA[0])
    ctrl = [(first + (np.array(p) - first) * ANTENNA_GROW) * (side, 1, 1) for p in ANTENNA]
    pts = smooth(ctrl, 3)
    d = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])])])
    segs, bases = [], []
    for k in range(ANTENNA_SEGMENTS):
        lo, hi = d[-1] * k / ANTENNA_SEGMENTS, d[-1] * (k + 1) / ANTENNA_SEGMENTS
        at = lambda t: np.array([np.interp(t, d, [p[i] for p in pts]) for i in range(3)])
        piece = [at(t) for t in np.linspace(lo, hi, 8)]
        m = kit.tube(piece, ANTENNA_R, sections=5, joints=False)
        if k:
            m = kit.trimesh.util.concatenate([m, kit.ellipsoid(piece[0], (ANTENNA_R * 1.4,) * 3, rings=4, segments=6)])
        segs.append(m)
        bases.append(piece[0])
    return segs, bases


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    ab = abdomen()
    thorax = rod(WAIST_Z, MID_HIP_Z, True)
    chest = rod(MID_HIP_Z, BEND_Z, True)
    neck = rod(BEND_Z, NECK_Z, False)
    hd = head()
    balls, pupils = zip(*(eye(s) for s in (1, -1)))
    antenna_parts, antenna_bases = {}, {}
    for side, n in ((1, "R"), (-1, "L")):
        for k, (seg, base) in enumerate(zip(*antenna(side)), 1):
            antenna_parts[f"Antenna{n}{k}"] = seg
            antenna_bases[f"Antenna{n}{k}"] = base
    parts = {
        "Abdomen": ab, "Veins": veins(), "Thorax": thorax, "Chest": chest, "Neck": neck, "Head": hd,
        "Eyes": cat(balls), "Pupils": cat(pupils), **antenna_parts,
        "Outline": kit.outline_shell(ab, KEYLINE_W),
        "ThoraxLine": kit.outline_shell(thorax, KEYLINE_W),
        "ChestLine": kit.outline_shell(chest, KEYLINE_W),
        "NeckLine": kit.outline_shell(neck, KEYLINE_W),
        "HeadLine": cat([kit.outline_shell(hd, KEYLINE_W)] + [kit.outline_shell(b, KEYLINE_W * 1.3) for b in balls]
                        + [smile(hd)]),
    }
    colours = {"Abdomen": BACK_COLOUR, "Veins": VEIN, "Thorax": FRONT_COLOUR, "Chest": FRONT_COLOUR,
               "Neck": FRONT_COLOUR, "Head": FRONT_COLOUR, "Eyes": WHITE, "Pupils": BLACK,
               **{a: DARK for a in antenna_parts}, "Outline": BLACK, "ThoraxLine": BLACK, "ChestLine": BLACK, "NeckLine": BLACK,
               "HeadLine": BLACK}
    legs = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hz, hx, knee, foot, r) in LEGS.items():
            hip = (hx, spine_point_y(hz), hz)
            m, f, h, ft = leg(side, hip, knee, foot, r)
            parts[f"Leg{n}{i}"], parts[f"Foot{n}{i}"] = m, f
            colours[f"Leg{n}{i}"] = FRONT_COLOUR if i == "1" else BACK_COLOUR
            colours[f"Foot{n}{i}"] = DARK
            # Tripod sets: R1 L2 R3, then L1 R2 L3 half a cycle later.
            first = (int(i) % 2 == 1) == (side == 1)
            legs.append((n, i, side, h, swing_degrees(h, ft), 0 if first else 0.5))
    insect = list(parts)
    head_parts = ["Head", "HeadLine", "Eyes", "Pupils"] + list(antenna_parts)
    neck_group = ["Neck", "NeckLine"] + head_parts + ["LegR1", "FootR1", "LegL1", "FootL1"]
    chest_group = ["Chest", "ChestLine"] + neck_group
    mid_hip = np.array([0.0, spine_point_y(MID_HIP_Z), MID_HIP_Z])
    bend = np.array([0.0, spine_point_y(BEND_Z), BEND_Z])
    neck_tip = np.array([0.0, spine_point_y(NECK_Z), NECK_Z])
    z, one = [0, 0, 0], [1, 1, 1]
    moving = []
    # Preview only: walking forward during the walk share, then still (the
    # game moves the insect itself; see "walkShare").
    moving.append({"parts": insect, "hinge": [0, 0, 0], "travel": True, "linear": True, "stillDuring": ["flee"],
                   "keys": [[q(i / 36), [0, 0, round(-WALK_SPEED * WALK_SECONDS * min(i / 36 / WALK_SHARE, 1), 4)],
                             one, 0] for i in range(37)]})
    # Preview only: backing away in the flee.
    moving.append({"parts": insect, "hinge": [0, 0, 0], "travel": True, "linear": True, "onEvent": "flee",
                   "keys": [[q(i / FLEE_SAMPLES), [0, 0, round(back_travel(i / FLEE_SAMPLES), 4)], one, 0]
                            for i in range(FLEE_SAMPLES + 1)]})

    def flee_turn(angle):
        return [[0, z, one, 0], [T_UP, z, one, angle], [T_SETTLE, z, one, angle],
                [q(T_SETTLE + 0.1), z, one, 0], [1, z, one, 0]]
    # Flee: the chest rears up about the middle hips, the neck bends up
    # more at BEND_Z, and the head turns back down to look forward.
    moving.append({"parts": chest_group, "hinge": r3(mid_hip), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_turn(REAR)})
    moving.append({"parts": neck_group, "hinge": r3(bend), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_turn(BEND)})
    moving.append({"parts": head_parts, "hinge": r3(neck_tip), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_turn(-(REAR + BEND))})
    # Walk stop: the head looks left, then right, then back to the front.
    look = []
    for i in range(41):
        u = i / 40
        x = max(0.0, (u - WALK_SHARE) / (1 - WALK_SHARE))
        # 0..1 of the stop: left by 0.3, right by 0.7, front by 0.95.
        if x < 0.3:
            a = -ramp(x, 0.0, 0.3)
        elif x < 0.7:
            a = -1 + 2 * ramp(x, 0.3, 0.7)
        else:
            a = 1 - ramp(x, 0.7, 0.95)
        look.append([q(u), z, one, round(LOOK * a, 3)])
    moving.append({"parts": head_parts, "hinge": r3(neck_tip), "linear": True, "stillDuring": ["flee"],
                   "keys": look})
    # Antennae wave slowly all the time (own clock): side to side once,
    # up and down twice, the left a little behind. v3: each segment waves
    # about its own base, carrying the segments after it, a little behind
    # the one before, so the wave runs out along the antenna.
    for n, side, lag in (("R", 1, 0.0), ("L", -1, 0.3)):
        for k in range(1, ANTENNA_SEGMENTS + 1):
            carried = [f"Antenna{n}{j}" for j in range(k, ANTENNA_SEGMENTS + 1)]
            base = antenna_bases[f"Antenna{n}{k}"]
            phase = lag - ANTENNA_LAG * (k - 1)
            side_amp, up_amp = ANTENNA_WAVE[k - 1]
            for ax, amp, times in (((0, 1, 0), side_amp * side, 1), ((1, 0, 0), up_amp, 2)):
                keys = [[q(i / 24), z, one, round(amp * math.sin(2 * math.pi * (times * i / 24 + phase)), 3)]
                        for i in range(25)]
                moving.append({"parts": carried, "hinge": r3(base), "axis": list(ax), "linear": True,
                               "seconds": ANTENNA_SECONDS, "keys": keys})
    for n, i, side, h, swing, phase in legs:
        names = [f"Leg{n}{i}", f"Foot{n}{i}"]
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, swing, phase),
                       "linear": True, "stillDuring": ["flee"]})
        if i == "1":
            # Front legs wave in the air in the flee: up at the shoulder
            # (pitching forward and up, like the reference stance), then
            # up and down, the two opposite ways.
            keys = []
            for k in range(FLEE_SAMPLES + 1):
                u = k / FLEE_SAMPLES
                env = ramp(u, 0.04, T_UP + 0.06) * (1 - ramp(u, T_SETTLE - 0.04, T_SETTLE + 0.08))
                wave = math.sin(2 * math.pi * WAVES * (u - T_UP) / (T_SETTLE - T_UP) + (0 if side == 1 else math.pi))
                keys.append([q(u), z, one, round(env * (FRONT_UP + WAVE * wave), 3)])
            moving.append({"parts": names, "hinge": r3(h), "axis": [1, 0, 0], "linear": True, "onEvent": "flee",
                           "keys": keys})
        else:
            moving.append({"parts": names, "hinge": r3(h), "linear": True, "onEvent": "flee",
                           "keys": flee_leg_keys(side, swing, phase)})
    # Preview only: ground with stripes a quarter of a loop's travel apart.
    ground = trimesh.creation.box(extents=(40, 0.04, 34))
    ground.apply_translation((0, -0.02, -3))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    marks = []
    for zz in np.arange(-20, 14, 0.45):
        m = trimesh.creation.box(extents=(40, 0.01, 0.05))
        m.apply_translation((0, 0.005, zz))
        marks.append(m)
    parts["PreviewMarks"] = cat(marks)
    colours["PreviewMarks"] = (140, 176, 115, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving,
              "loopSeconds": round(LOOP_SECONDS, 3), "walkSpeed": WALK_SPEED,
              "walkShare": round(WALK_SHARE, 4),   # the walk (and its sound) runs for this share of the loop, then stops
              "eventSeconds": {"flee": FLEE_SECONDS}, "backDistance": BACK_DISTANCE,
              "motionFrames": 45, "eventFrames": {"flee": 75},
              "motionView": {"azimuth": -55, "elevation": 18},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 10}},
              "previewViews": {"front": {"azimuth": 0, "elevation": 10}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
