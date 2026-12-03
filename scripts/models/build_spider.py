"""Builds the Spider from Wylie's sketch (models/creatures/art/spider-sketch.png):
a magenta body in three parts (a wedge head pointing forward, a round
middle and a big oval abdomen), four eyes on the front (two big, two small), eight
straight black legs bent at the knee, and a black keyline.

Usage (from the repo root):
  python3 scripts/models/build_spider.py models/creatures/Spider.glb

About LENGTH studs long (a Small creature). Front is -Z.

Walk (Wylie: a 3 or 4 step cycle, light on the processor): each leg is its
own part on one hinge at the hip. The legs move in two alternating sets of
four, like a real spider (right 1, left 2, right 3, left 4, then the
others). Each loop has 4 steps: a set lifts and swings forward, plants, then
pushes back while the other set swings. Keyframes in the JSON "moving" list
([time 0..1, offset, scale, turn degrees about up]); the body bobs a little
on each step. One loop is LOOP_SECONDS.

Parts:
  Body     magenta head, middle and abdomen
  Eyes     white of the four eyes
  Outline  black keyline round body and eyes, plus pupils
  LegR1-4, LegL1-4  the legs, front to back (black, so no keyline)
"""
import math
import sys

import numpy as np

import creature_kit as kit

LENGTH = 4.4                 # studs, roughly, face point to the back of the abdomen
LOOP_SECONDS = 0.8           # one walk loop (4 steps)
SWING = 14                   # degrees each leg swings either side of its rest angle
LIFT = 0.22                  # studs a leg lifts as it swings forward
BOB = 0.05                   # studs the body bobs on each step
KEYLINE_W = 0.035
BODY_SCALE = 1.3             # body, head and eyes (not the legs); Wylie wanted the body about 1 stud longer

MAGENTA = (188, 57, 127, 255)   # bc397f, picked from the sketch
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)

ABDOMEN = ((0, 0.95, 0.85), (0.85, 0.72, 1.0))
MIDDLE = ((0, 0.8, -0.4), (0.55, 0.42, 0.58))
# Head (Wylie's face references): a wedge seen from the side, tall at the
# back, the top sloping down to a point facing straight forward, then back
# underneath. Side outline as (z, y), front is -z.
HEAD_SIDE = [(-0.78, 1.18), (-1.5, 0.66), (-1.2, 0.38), (-0.78, 0.38)]
POINT = (-1.5, 0.66)
HEAD_HALF_WIDTH = (0.2, 0.33)    # studs, at the bottom and at the top: wider at the top, like the front view

# Wylie: big eyes wide apart (overhanging the sides of the head), small
# eyes higher up and further back between them.
BIG_EYES = [((s * 0.3, 0.88, -1.27), 0.2) for s in (1, -1)]
SMALL_EYES = [((s * 0.13, 1.16, -1.0), 0.14) for s in (1, -1)]

# Legs, front to back: hip z, and the angle each points at from straight
# out sideways (positive is forward), how far out the foot lands.
LEGS = [(-0.62, 52, 1.45), (-0.47, 18, 1.35), (-0.32, -16, 1.35), (-0.17, -48, 1.5)]
HIP = (0.42, 0.82)           # hip x (out from the middle) and height
KNEE_UP = 0.85               # studs above the hip
KNEE_OUT = 0.32              # share of the way out to the foot
LEG_R = 0.08


def head():
    """The wedge head: the side outline pushed out sideways, wider at the top."""
    m = kit.flat_shape([(z, y) for z, y in HEAD_SIDE], 1.0)
    lo, hi = HEAD_SIDE[2][1], HEAD_SIDE[0][1]
    verts = []
    for z, y, x in m.vertices:
        t = (y - lo) / (hi - lo)
        half = HEAD_HALF_WIDTH[0] + (HEAD_HALF_WIDTH[1] - HEAD_HALF_WIDTH[0]) * t
        verts.append((x * 2 * half, y, z))
    m.vertices = np.array(verts)
    m.fix_normals()
    return m


def body():
    parts = [kit.ellipsoid(c, r, rings=14, segments=20) for c, r in (ABDOMEN, MIDDLE)]
    return parts + [head()]


def point_line():
    """Black line across the point of the face (the line in the front view)."""
    z, y = POINT
    t = (y - HEAD_SIDE[2][1]) / (HEAD_SIDE[0][1] - HEAD_SIDE[2][1])
    half = HEAD_HALF_WIDTH[0] + (HEAD_HALF_WIDTH[1] - HEAD_HALF_WIDTH[0]) * t
    return kit.tube([(-half, y, z - 0.01), (half, y, z - 0.01)], 0.03, sections=6)


def eye(c, r, pupil):
    white = kit.ellipsoid(c, (r, r, r * 0.6), rings=10, segments=16)
    p = kit.ellipsoid(np.add(c, (0, 0, -r * 0.5)), (r * pupil, r * pupil, r * 0.25), rings=8, segments=12)
    return white, p


def leg(side, hip_z, angle, reach):
    a = math.radians(angle)
    d = np.array([side * math.cos(a), 0, -math.sin(a)])
    hip = np.array([side * HIP[0], HIP[1], hip_z]) * BODY_SCALE   # hips move with the bigger body
    knee = hip + d * reach * KNEE_OUT + (0, KNEE_UP, 0)
    foot = hip + d * reach
    foot[1] = LEG_R
    return kit.tube([hip, knee, foot], LEG_R, sections=6), hip


def walk_keys(forward_sign, phase):
    """4 steps: lift and swing forward, plant, push back, push back further."""
    poses = [(-1, 0), (0, LIFT), (1, 0), (0, 0)]   # (swing share, lift) at the start of each step
    keys = []
    for step in range(5):
        swing, lift = poses[(step + phase) % 4]
        keys.append([round(step / 4, 3), [0, lift, 0], [1, 1, 1], forward_sign * swing * SWING])
    return keys


def build():
    shapes = body()
    whites, blacks = [], []
    for c, r in BIG_EYES + SMALL_EYES:
        w, p = eye(c, r, 0.5)
        whites.append(w)
        blacks.append(p)
    line = point_line()
    # Wylie: body bigger next to the legs, about 1 stud longer.
    for m in shapes + whites + blacks + [line]:
        m.apply_scale(BODY_SCALE)
    outline = [kit.outline_shell(s, KEYLINE_W) for s in shapes + whites] + blacks + [line]
    parts = {
        "Body": kit.trimesh.util.concatenate(shapes),
        "Eyes": kit.trimesh.util.concatenate(whites),
        "Outline": kit.trimesh.util.concatenate(outline),
    }
    colours = {"Body": MAGENTA, "Eyes": WHITE, "Outline": BLACK}
    moving = [
        # The body bobs down a little as each set of feet plants.
        {"parts": "all", "hinge": [0, 0, 0],
         "keys": [[t, [0, y, 0], [1, 1, 1]] for t, y in
                  ((0, 0), (0.25, BOB), (0.5, 0), (0.75, BOB), (1, 0))]},
    ]
    for side, name in ((1, "R"), (-1, "L")):
        for i, (z, angle, reach) in enumerate(LEGS, 1):
            m, hip = leg(side, z, angle, reach)
            parts[f"Leg{name}{i}"] = m
            colours[f"Leg{name}{i}"] = BLACK
            # Sets: R1, L2, R3, L4 together; the others half a loop later.
            in_first = (i % 2 == 1) == (side == 1)
            # Turning about up by a positive angle moves a right (+x) foot
            # forward (-z); a left foot needs the opposite sign.
            moving.append({"parts": [f"Leg{name}{i}"], "hinge": [round(float(v), 3) for v in hip],
                           "keys": walk_keys(side, 0 if in_first else 2)})
    extras = {"moving": moving, "loopSeconds": LOOP_SECONDS, "motionFrames": 20,
              "motionView": {"azimuth": -50, "elevation": 22},
              "previewViews": {"front": {"azimuth": 0, "elevation": 12}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
