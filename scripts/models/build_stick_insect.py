"""Builds the Stick Insect (Wylie's brief, build 26M, 2026-12-16). A long
thin body: a leaf-shaped back section (abdomen) f4bb47 whose tail curves up
a little, a thin rod front body (thorax) a1633b, and a big triangle head
a1633b (bigger than a real one) with the mantis's bobble eyes and smile.
Front legs a1633b, twice as thick as the others and reaching forward;
middle and back legs f4bb47, thin, the back pair sitting wide. Antennae
and feet 653a2a. Black keyline on the body and head only (none on legs or
antennae, like the centipede).

Usage (from the repo root):
  python3 scripts/models/build_stick_insect.py models/creatures/StickInsect.glb

Front is -Z, y 0 is the ground, about 6 studs from the head to the tail
(a Small creature), the antennae about 2 more.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always): alternating tripod gait with all six legs, the front legs
  too: R1 L2 R3 together, then L1 R2 L3. A planted foot goes back at the
  body's speed (WALK_SPEED) so it stays put on the ground.
  Antennae wave slowly all the time, on their own clock (ANTENNA_SECONDS).
  "onEvent": "flee" (FLEE_SECONDS): it stops, the front body (chest, head
  and front legs) rears up about the middle hips so it stands on the back
  four legs, which walk it backwards (BACK_DISTANCE) while the front legs
  wave in the air; then it settles down again.

Parts:
  Abdomen, Thorax, Chest, Head   body (Thorax: the rod from the abdomen to
                                 the middle hips; Chest: from there forward)
  Eyes, Pupils                   white bobble eyes, black pupils
  Outline, ThoraxLine, ChestLine, HeadLine   black keylines (HeadLine has the smile)
  AntennaR/L                     653a2a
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

# Body (studs). Abdomen spine from the waist to the tail tip, as
# (z, y, half width, half height): a long flat leaf, widest a third of
# the way back, tapering to a point that curves up.
ABDOMEN = [(-0.3, 0.95, 0.12, 0.11), (0.3, 0.96, 0.24, 0.13), (1.0, 0.97, 0.3, 0.14), (1.8, 0.98, 0.27, 0.13),
           (2.5, 1.02, 0.19, 0.11), (3.0, 1.12, 0.11, 0.08), (3.35, 1.32, 0.04, 0.04)]
ROD_R = 0.12                          # thorax and chest radius
WAIST = (0.0, 0.95, -0.3)             # where the thorax meets the abdomen
MID_HIP = (0.0, 0.97, -1.15)          # the chest rears about here (the middle legs' hips)
NECK = (0.0, 1.1, -2.6)
# Head (Wylie: a bigger triangle than a real one): seen from the front,
# eyes at the top corners, point down, like the mantis's.
HEAD_CENTRE = (0.0, 1.28, -2.82)
HEAD_TRI = [(-0.42, 0.26), (0.42, 0.26), (0.0, -0.4)]
HEAD_ROUND = 0.1
HEAD_THICK = 0.38
EYE = (0.42, 1.6, -2.82)              # right eye (x mirrored for the left)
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
ANTENNA = [(0.1, 1.55, -2.95), (0.25, 1.95, -3.45), (0.45, 2.2, -4.1), (0.7, 2.25, -4.75)]
ANTENNA_R = 0.022
ANTENNA_WAVE = (12, 9)                # degrees side to side, and up and down
ANTENNA_SECONDS = 2.6                 # one slow wave
# Legs: hip, knee, foot (right side; left mirrored) and radius.
LEG_R = 0.045
FRONT_R = 2 * LEG_R                   # Wylie: front legs twice as fat
LEGS = {
    "1": ((0.1, 1.02, -2.35), (0.8, 1.5, -2.7), (1.05, 0.0, -3.75), FRONT_R),
    "2": ((0.1, 0.97, -1.15), (0.75, 1.65, -1.25), (1.9, 0.0, -1.35), LEG_R),
    "3": ((0.1, 0.95, -0.35), (0.85, 1.75, 0.05), (2.0, 0.0, 1.45), LEG_R),
}
FOOT = (0.36, 0.15, 0.05)             # flat foot: length, width, thickness
# Walk
WALK_SPEED = 2.0                      # studs a second (plan OK'd by Wylie)
LOOP_SECONDS = 0.9                    # one full tripod cycle
HALF_STRIDE = WALK_SPEED * LOOP_SECONDS / 4   # the body goes 2 half strides while a foot is planted
LIFT = 0.3
WALK_SAMPLES = 36
# Flee
FLEE_SECONDS = 3.0
REAR = 38                             # degrees the chest rears up
BACK_DISTANCE = 2.0                   # studs it backs away over the flee
FRONT_UP = 60                         # degrees the front legs lift (forward and up) at the shoulder in the flee
WAVE = 18                             # degrees either side they wave
WAVES = 4                             # waves in the flee
FLEE_SAMPLES = 120
T_UP, T_BACK, T_SETTLE = 0.1, 0.14, 0.86   # reared by, backing from, backing until / settling from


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
    u = np.linspace(0, 1, len(pts))
    k = np.linspace(0, 1, len(ABDOMEN))
    w = np.interp(u, k, [a[2] for a in ABDOMEN])
    h = np.interp(u, k, [a[3] for a in ABDOMEN])
    return kit.sweep(pts, list(w), list(h), sections=12)


def rod(a, b, end_ball):
    m = kit.sweep([a, (np.array(a) + b) / 2, b], [ROD_R] * 3, [ROD_R] * 3, sections=10)
    if end_ball:
        m = kit.trimesh.util.concatenate([m, kit.ellipsoid(b, (ROD_R * 1.12,) * 3, rings=6, segments=10)])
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
    keys = []
    for i in range(WALK_SAMPLES + 1):
        u = i / WALK_SAMPLES
        place, lift = tripod_place((u + phase) % 1)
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
    cycle = WALK_SPEED * LOOP_SECONDS   # studs per tripod cycle
    keys = []
    for i in range(FLEE_SAMPLES + 1):
        u = i / FLEE_SAMPLES
        p = (phase + back_travel(u) / cycle) % 1
        place, lift = tripod_place(p)
        env = ramp(u, T_BACK - 0.06, T_BACK) * (1 - ramp(u, T_SETTLE, T_SETTLE + 0.08))
        keys.append([round(u, 4), [0, round(lift * env, 4), 0], [1, 1, 1], round(-sign * place * swing * env, 3)])
    return keys


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    ab = abdomen()
    thorax = rod(WAIST, MID_HIP, True)
    chest = rod(MID_HIP, NECK, False)
    hd = head()
    balls, pupils = zip(*(eye(s) for s in (1, -1)))
    antennae = [kit.tube(smooth([np.array(p) * (s, 1, 1) for p in ANTENNA], 2), ANTENNA_R, sections=5, joints=False)
                for s in (1, -1)]
    parts = {
        "Abdomen": ab, "Thorax": thorax, "Chest": chest, "Head": hd,
        "Eyes": cat(balls), "Pupils": cat(pupils), "AntennaR": antennae[0], "AntennaL": antennae[1],
        "Outline": kit.outline_shell(ab, KEYLINE_W),
        "ThoraxLine": kit.outline_shell(thorax, KEYLINE_W),
        "ChestLine": kit.outline_shell(chest, KEYLINE_W),
        "HeadLine": cat([kit.outline_shell(hd, KEYLINE_W)] + [kit.outline_shell(b, KEYLINE_W * 1.3) for b in balls]
                        + [smile(hd)]),
    }
    colours = {"Abdomen": BACK_COLOUR, "Thorax": FRONT_COLOUR, "Chest": FRONT_COLOUR, "Head": FRONT_COLOUR,
               "Eyes": WHITE, "Pupils": BLACK, "AntennaR": DARK, "AntennaL": DARK, "Outline": BLACK,
               "ThoraxLine": BLACK, "ChestLine": BLACK, "HeadLine": BLACK}
    legs = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hip, knee, foot, r) in LEGS.items():
            m, f, h, ft = leg(side, hip, knee, foot, r)
            parts[f"Leg{n}{i}"], parts[f"Foot{n}{i}"] = m, f
            colours[f"Leg{n}{i}"] = FRONT_COLOUR if i == "1" else BACK_COLOUR
            colours[f"Foot{n}{i}"] = DARK
            # Tripod sets: R1 L2 R3, then L1 R2 L3 half a loop later.
            first = (int(i) % 2 == 1) == (side == 1)
            legs.append((n, i, side, h, swing_degrees(h, ft), 0 if first else 0.5))
    insect = list(parts)
    front = ["Chest", "ChestLine", "Head", "HeadLine", "Eyes", "Pupils", "AntennaR", "AntennaL",
             "LegR1", "FootR1", "LegL1", "FootL1"]
    moving = []
    # Preview only: walking forward (the game moves the insect itself).
    moving.append({"parts": insect, "hinge": [0, 0, 0], "travel": True, "linear": True, "stillDuring": ["flee"],
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0],
                            [1, [0, 0, round(-WALK_SPEED * LOOP_SECONDS, 4)], [1, 1, 1], 0]]})
    # Preview only: backing away in the flee.
    moving.append({"parts": insect, "hinge": [0, 0, 0], "travel": True, "linear": True, "onEvent": "flee",
                   "keys": [[q(i / FLEE_SAMPLES), [0, 0, round(back_travel(i / FLEE_SAMPLES), 4)], [1, 1, 1], 0]
                            for i in range(FLEE_SAMPLES + 1)]})
    # Flee: the chest, head and front legs rear up about the middle hips.
    z, one = [0, 0, 0], [1, 1, 1]
    moving.append({"parts": front, "hinge": r3(MID_HIP), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": [[0, z, one, 0], [T_UP, z, one, REAR], [T_SETTLE, z, one, REAR],
                            [q(T_SETTLE + 0.1), z, one, 0], [1, z, one, 0]]})
    # Antennae wave slowly all the time (own clock): side to side once,
    # up and down twice, the left a little behind.
    for n, side, lag in (("R", 1, 0.0), ("L", -1, 0.3)):
        base = np.array(ANTENNA[0]) * (side, 1, 1)
        for ax, amp, times in (((0, 1, 0), ANTENNA_WAVE[0] * side, 1), ((1, 0, 0), ANTENNA_WAVE[1], 2)):
            keys = [[q(i / 24), z, one, round(amp * math.sin(2 * math.pi * (times * i / 24 + lag)), 3)]
                    for i in range(25)]
            moving.append({"parts": [f"Antenna{n}"], "hinge": r3(base), "axis": list(ax), "linear": True,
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
    for zz in np.arange(-20, 14, WALK_SPEED * LOOP_SECONDS / 4):
        m = trimesh.creation.box(extents=(40, 0.01, 0.05))
        m.apply_translation((0, 0.005, zz))
        marks.append(m)
    parts["PreviewMarks"] = cat(marks)
    colours["PreviewMarks"] = (140, 176, 115, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving,
              "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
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
