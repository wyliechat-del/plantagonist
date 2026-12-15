"""Builds the Bull Ant (Wylie's brief, build 26J, 2026-12-15). Red head and
thorax c1272d, legs, antennae and mandibles 935232, black keyline.
White fly-style goggle eyes with big pupils; two long jagged mandibles,
about a third of the ant's length; all six legs from the thorax; two small
balls for the waist; a big round black tail.

Usage (from the repo root):
  python3 scripts/models/build_bull_ant.py models/creatures/BullAnt.glb

Front is -Z, y 0 is the ground, about 4.8 studs from the mandible tips to
the tail (a Small creature).

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always): alternating tripod gait, R1 L2 R3 together then L1 R2 L3,
  all in rhythm (Wylie: not one at a time like the mantis). A planted foot
  goes back at the body's speed (WALK_SPEED) so it stays put on the ground.
  Antennae: short forward jabs, right then left (own clock, ANTENNA_SECONDS).
  "onEvent": "flee" (FLEE_SECONDS): the ant stands still, raises the tail,
  drops the head and snaps the mandibles shut SNAPS times ("snaps": the
  times of each snap, for the game's snap sound).

Parts:
  Head, Thorax, Waist      red c1272d (Waist: the two small balls)
  Tail                     black tail with its own keyline
  Eyes, Pupils             white eyes, black pupils
  HeadLine, BodyLine       black keylines (head and eyes; thorax and waist)
  MandibleR/L (+Line)      the mandibles with teeth, 935232
  AntennaR/L (+Line)       935232
  LegR1-3, LegL1-3 (+Line) 935232, front to back
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

RED = (193, 39, 45, 255)        # c1272d (Wylie)
BROWN = (147, 82, 50, 255)      # 935232 (Wylie)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
KEYLINE_W = 0.03

# Body (studs): (centre, radii).
HEAD = ((0, 1.1, -0.52), (0.42, 0.37, 0.44))
THORAX = ((0, 1.0, 0.28), (0.26, 0.25, 0.52))
WAIST = [((0, 0.97, 0.92), 0.15), ((0, 1.02, 1.2), 0.17)]
TAIL = ((0, 1.12, 1.88), (0.5, 0.46, 0.6))
# Eyes: big goggle eyes on the sides of the head (fly style).
EYE = (0.36, 1.3, -0.68)
EYE_R = (0.2, 0.21, 0.2)
PUPIL_R = 0.12
PUPIL_LOOK = (0.55, 0.05, -1.0)   # out, up, forward
# Mandibles (right; left mirrored): spine from the base to the tip, half
# width and half height at each point. Tips meet at the front.
MANDIBLE = [(0.17, 0.95, -0.82), (0.27, 0.9, -1.3), (0.24, 0.84, -1.8), (0.07, 0.78, -2.32)]
MANDIBLE_W = [0.14, 0.13, 0.11, 0.04]
MANDIBLE_H = [0.09, 0.08, 0.07, 0.035]
TEETH = 7                          # along the inside edge, from the middle to near the tip
# Antennae (right): elbowed, up from the head then forward.
ANTENNA = [(0.14, 1.38, -0.86), (0.3, 1.78, -1.0), (0.42, 1.72, -1.5), (0.5, 1.5, -1.95)]
ANTENNA_R = 0.03
ANTENNA_SECONDS = 0.7              # one jab of each antenna (one walk loop)
JAB = 0.22                         # studs the antenna thrusts forward
# Legs: hip (x, y, z) on the thorax, foot angle (degrees from straight out,
# positive forward), reach out to the foot, knee height above the hip.
LEGS = {"1": ((0.17, 0.88, 0.0), 45, 1.55, 0.38), "2": ((0.2, 0.88, 0.28), -5, 1.5, 0.38),
        "3": ((0.17, 0.88, 0.56), -45, 1.85, 0.42)}
LEG_R = 0.055
# Walk
WALK_SPEED = 2.5                   # studs a second (the spider moves at 2)
LOOP_SECONDS = 0.7                 # one full tripod cycle
LIFT = 0.25
BOB = 0.04
WALK_SAMPLES = 28
# Flee
FLEE_SECONDS = 3.0
SNAPS = [0.3, 0.55, 0.8]           # share of the flee when the mandibles shut
OPEN = 38                          # degrees each mandible opens
TAIL_UP = 40
HEAD_DOWN = 18


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, EYE_R, rings=10, segments=14)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.035), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * np.array(EYE_R) * 0.97)
    return ball, pupil


def mandible(side):
    pts = [np.array(p) * (side, 1, 1) for p in MANDIBLE]
    # Smooth the spine into more points.
    fine = []
    for a, b in zip(pts, pts[1:]):
        for t in np.linspace(0, 1, 4, endpoint=False):
            fine.append(a + (b - a) * t)
    fine.append(pts[-1])
    u = np.linspace(0, 1, len(fine))
    w = np.interp(u, np.linspace(0, 1, len(pts)), MANDIBLE_W)
    h = np.interp(u, np.linspace(0, 1, len(pts)), MANDIBLE_H)
    blade = kit.sweep(fine, list(w), list(h), sections=8)
    teeth = []
    for k in range(TEETH):
        f = 0.35 + 0.55 * k / (TEETH - 1)
        i = f * (len(fine) - 1)
        j = int(i)
        p = fine[j] + (fine[min(j + 1, len(fine) - 1)] - fine[j]) * (i - j)
        width = float(np.interp(f, u, w))
        base = p + np.array([-side * width * 0.8, 0, 0])
        cone = trimesh.creation.cone(radius=0.04, height=0.13, sections=5,
                                     transform=trimesh.geometry.align_vectors((0, 0, 1), (-side, 0, -0.35)))
        cone.apply_translation(base)
        teeth.append(cone)
    cat = kit.trimesh.util.concatenate
    shape = cat([blade] + teeth)
    line = cat([kit.outline_shell(blade, KEYLINE_W)] + [kit.outline_shell(t, KEYLINE_W * 0.7) for t in teeth])
    return shape, line, pts[0]


def line_tube(pts, r, sections=6):
    m = kit.tube(pts, r + KEYLINE_W, sections=sections)
    m.invert()
    return m


def antenna(side):
    pts = [np.array(p) * (side, 1, 1) for p in ANTENNA]
    return kit.tube(pts, ANTENNA_R, sections=5), line_tube(pts, ANTENNA_R, 5), pts[0]


def leg(side, hip, angle, reach, knee_up):
    a = math.radians(angle)
    d = np.array([side * math.cos(a), 0, -math.sin(a)])
    hip = np.array(hip) * (side, 1, 1)
    knee = hip + d * reach * 0.42 + (0, knee_up, 0)
    foot = hip + d * reach
    foot[1] = LEG_R
    pts = [hip, knee, foot]
    return kit.tube(pts, LEG_R, sections=6), line_tube(pts, LEG_R), hip


def walk_keys(sign, reach, phase):
    """Planted half: the foot goes from front (+1) to back (-1) at the
    body's speed (straight line). Lifted half: it swings forward again."""
    half_stride = WALK_SPEED * LOOP_SECONDS / 4   # the body goes 2 half strides while a foot is planted
    swing = math.degrees(half_stride / reach)
    keys = []
    for i in range(WALK_SAMPLES + 1):
        u = i / WALK_SAMPLES
        p = (u + phase) % 1
        if p < 0.5:
            place, lift = 1 - 4 * p, 0.0
        else:
            f = (p - 0.5) * 2
            e = f * f * (3 - 2 * f)
            place, lift = -1 + 2 * e, LIFT * math.sin(math.pi * f)
        keys.append([round(u, 4), [0, round(lift, 4), 0], [1, 1, 1], round(sign * place * swing, 3)])
    return keys


def flee_keys(angle, t_in=0.12, t_out=0.9):
    z = [0, 0, 0]
    one = [1, 1, 1]
    return [[0, z, one, 0], [t_in, z, one, angle], [t_out, z, one, angle], [1, z, one, 0]]


def snap_keys(open_angle):
    """Open a little before each snap, shut fast on the snap."""
    z, one = [0, 0, 0], [1, 1, 1]
    keys = [[0, z, one, 0], [0.12, z, one, 0]]
    for s in SNAPS:
        keys += [[round(s - 0.12, 3), z, one, 0], [round(s - 0.02, 3), z, one, open_angle], [s, z, one, 0]]
    keys.append([1, z, one, 0])
    return keys


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    head = kit.ellipsoid(*HEAD, rings=12, segments=18)
    thorax = kit.ellipsoid(*THORAX, rings=12, segments=18)
    waist = [kit.ellipsoid(c, (r, r, r), rings=8, segments=12) for c, r in WAIST]
    tail = kit.ellipsoid(*TAIL, rings=14, segments=20)
    balls, pupils = zip(*(eye(s) for s in (1, -1)))
    parts = {
        "Head": head, "Eyes": cat(balls), "Pupils": cat(pupils),
        "HeadLine": cat([kit.outline_shell(head, KEYLINE_W)] + [kit.outline_shell(b, KEYLINE_W * 1.3) for b in balls]),
        "Thorax": thorax, "Waist": cat(waist),
        "BodyLine": cat([kit.outline_shell(m, KEYLINE_W) for m in [thorax] + waist]),
        "Tail": cat([tail, kit.outline_shell(tail, KEYLINE_W)]),
    }
    colours = {"Head": RED, "Eyes": WHITE, "Pupils": BLACK, "HeadLine": BLACK, "Thorax": RED, "Waist": RED,
               "BodyLine": BLACK, "Tail": BLACK}
    hinges = {}
    for side, n in ((1, "R"), (-1, "L")):
        m, line, base = mandible(side)
        parts[f"Mandible{n}"], parts[f"MandibleLine{n}"] = m, line
        colours[f"Mandible{n}"], colours[f"MandibleLine{n}"] = BROWN, BLACK
        a, aline, abase = antenna(side)
        parts[f"Antenna{n}"], parts[f"AntennaLine{n}"] = a, aline
        colours[f"Antenna{n}"], colours[f"AntennaLine{n}"] = BROWN, BLACK
        hinges[n] = (side, base, abase)
    legs = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hip, angle, reach, knee) in LEGS.items():
            m, line, h = leg(side, hip, angle, reach, knee)
            parts[f"Leg{n}{i}"], parts[f"LegLine{n}{i}"] = m, line
            colours[f"Leg{n}{i}"], colours[f"LegLine{n}{i}"] = BROWN, BLACK
            # Tripod sets: R1 L2 R3, then L1 R2 L3 half a loop later.
            first = (int(i) % 2 == 1) == (side == 1)
            legs.append(([f"Leg{n}{i}", f"LegLine{n}{i}"], h, side, reach, 0 if first else 0.5))
    ant = list(parts)
    head_parts = ["Head", "Eyes", "Pupils", "HeadLine"] + [f"{p}{n}" for n in "RL"
                                                          for p in ("Mandible", "MandibleLine", "Antenna", "AntennaLine")]
    back = ["Waist", "Tail"]
    moving = []
    # Preview only: the ant walking forward (the game moves it itself).
    moving.append({"parts": ant, "hinge": [0, 0, 0], "travel": True, "linear": True, "stillDuring": ["flee"],
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0],
                            [1, [0, 0, round(-WALK_SPEED * LOOP_SECONDS, 4)], [1, 1, 1], 0]]})
    # Body bob on each tripod landing.
    moving.append({"parts": [p for p in ant if not p.startswith(("Leg", "LegLine"))], "hinge": [0, 0, 0],
                   "stillDuring": ["flee"],
                   "keys": [[t, [0, y, 0], [1, 1, 1]] for t, y in ((0, 0), (0.25, BOB), (0.5, 0), (0.75, BOB), (1, 0))]})
    # Flee: tail up about the back of the thorax, head down about the neck.
    rear_joint = (0, THORAX[0][1], THORAX[0][2] + THORAX[1][2] * 0.95)
    neck = (0, HEAD[0][1] - 0.05, HEAD[0][2] + HEAD[1][2] * 0.75)
    moving.append({"parts": back, "hinge": r3(rear_joint), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_keys(-TAIL_UP)})
    moving.append({"parts": head_parts, "hinge": r3(neck), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_keys(-HEAD_DOWN)})
    # Mandibles snap (inner to the head drop).
    for n, (side, base, _) in hinges.items():
        moving.append({"parts": [f"Mandible{n}", f"MandibleLine{n}"], "hinge": r3(base), "axis": [0, 1, 0],
                       "onEvent": "flee", "keys": snap_keys(-side * OPEN)})
    # Antennae jab forward and back, right then left, all the time.
    for n, (side, _, abase) in hinges.items():
        d = np.array(ANTENNA[-1]) * (side, 1, 1) - abase
        d = d / np.linalg.norm(d) * JAB
        lag = 0 if side == 1 else 0.5
        keys = []
        for t, f in ((0, 0), (0.12, 1), (0.3, 0), (1, 0)):
            keys.append([round((t + lag) % 1, 3), r3(d * f), [1, 1, 1], 0])
        keys.sort(key=lambda k: k[0])
        # Wrap so the loop starts and ends at the same place.
        first = keys[0]
        if first[0] > 0:
            keys.insert(0, [0, keys[-1][1], [1, 1, 1], 0])
        if keys[-1][0] < 1:
            keys.append([1, keys[0][1], [1, 1, 1], 0])
        moving.append({"parts": [f"Antenna{n}", f"AntennaLine{n}"], "hinge": r3(abase),
                       "seconds": ANTENNA_SECONDS, "keys": keys})
    for names, h, side, reach, phase in legs:
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, reach, phase),
                       "linear": True, "stillDuring": ["flee"]})
    # Preview only: ground with stripes STRIPE apart (a quarter of a loop's travel),
    # so the feet can be seen to stay put and a clip can loop the walk unseen.
    ground = trimesh.creation.box(extents=(10, 0.04, 24))
    ground.apply_translation((0, -0.02, -6))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (196, 170, 120, 255)
    marks = []
    for z in np.arange(-18, 6, WALK_SPEED * LOOP_SECONDS / 4):
        m = trimesh.creation.box(extents=(10, 0.01, 0.05))
        m.apply_translation((0, 0.005, z))
        marks.append(m)
    parts["PreviewMarks"] = cat(marks)
    colours["PreviewMarks"] = (170, 142, 96, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving,
              "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"flee": FLEE_SECONDS}, "snaps": SNAPS,
              "motionFrames": 35, "eventFrames": {"flee": 75},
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
