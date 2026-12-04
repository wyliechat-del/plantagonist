"""Builds the Bee from Wylie's design (models/creatures/art/bee-design.png):
a round yellow head, a body of stepped yellow and black bands getting
narrower to a black stinger, two heart-shaped white wings (the inside 50%
see-through, a black rim round them), two antennae with ball ends, three
legs each side and a black keyline. Two faces are drawn on: the happy one
normally, the angry one when the bee does its jump reaction.

Usage (from the repo root):
  python3 scripts/models/build_bee.py models/creatures/Bee.glb

Measured from the design in pixels (as shown at 1880 px across). Side view:
the head is a circle of radius 272 with its middle at x 682; the bands run
back from there (BANDS). Front view: the happy face's head middle is at
(497, 560), the angry face's at (1320, 560). The whole bee is LENGTH studs
from the front of the head to the stinger tip. Front is -Z.

Motion:
  The wings flap all the time (FLAPS a loop, about their point on the body's side).
  "onEvent": "jumpReaction": the bee hops and the face swaps from happy to
  angry as it takes off (keys, 5th value opacity) and the legs turn in
  under the body until it lands (keys, 4th value turn about "axis"). In the game the swap is
  just FaceHappy hidden and FaceAngry shown; the game decides when it ends.

Parts:
  Body       yellow head and bands
  Stripes    black bands and stinger
  Limbs      black antennae (with ball ends)
  LegsR, LegsL  black legs, three a side (turn in on the jump reaction)
  WingR, WingL        wing insides (white, Transparency 0.5)
  WingRimR, WingRimL  black rims round the wings (flap with them)
  Outline    black keyline round the whole body outline (one line, not one per band)
  FaceHappy  black eyes and smile (shown normally)
  FaceAngry  black angry eyes and frown (hidden until the jump reaction)
"""
import math
import sys

import numpy as np

import creature_kit as kit

LENGTH = 2.5                 # studs, front of head to stinger tip (Medium creature)
PX = LENGTH / (1650 - 410)   # studs per drawing pixel (side view, head front x 410, tip x 1650)
KEYLINE_W = 0.03
FLAP = 25                    # degrees either side of the rest angle
WING_TILT = 35               # degrees the wings point up from flat, at rest
WING_TWIST = 35              # degrees each wing is turned about its own length, so the front view shows it as a lobe
FLAPS = 5                    # flaps in one loop (Wylie: a little slower than 6)
LOOP_SECONDS = 1.2
JUMP_SECONDS = 0.8
JUMP_HEIGHT = 0.6            # studs, preview hop only (the game has its own jump)
ROCK = 6                     # degrees the bee rocks side to side as it moves (Wylie)
LEG_TUCK = 55                # degrees the legs turn in under the body on the jump reaction

YELLOW = (248, 229, 78, 255)    # f8e54e, picked from the design
WING = (255, 255, 255, 128)     # Wylie: white, 50% see-through (Transparency 0.5); first tried bc397f at 30%
BLACK = (0, 0, 0, 255)

R = 272                      # head radius, px
HEAD_X = 682                 # side view x of the head middle
CENTRE_Y = 355               # px from the ground up to the head middle (feet touch the ground)
# Bands, side view: (from x, to x, half height px, black?)
# The first two are 2 px wider than the head so the head doesn't show through
# where they meet.
BANDS = [(682, 778, 274, True), (778, 908, 274, False), (908, 1000, 246, True),
         (1000, 1130, 210, False), (1130, 1222, 210, True), (1222, 1355, 155, False)]
STINGER = (1355, 1650, 80)   # from x, tip x, base half height

# Wings: heart outline (side view px) round its tip at (840, 1325).
WING_TIP = (840, 1325)
HEART = [(840, 1325), (900, 1250), (950, 1175), (975, 1110), (972, 1080), (950, 1068), (915, 1072),
         (880, 1100), (855, 1140), (840, 1152), (825, 1140), (800, 1100), (765, 1072), (730, 1068),
         (708, 1080), (705, 1110), (730, 1175), (780, 1250)]
WING_HINGE = (0.6 * R, 230)     # px out from the middle and up from the head middle: the point sits on the body's side
WING_RIM = 12                   # px

LEG_R = 8                       # px
LEG_Z = [690, 780, 860]         # side view x where each leg leaves the body
ANTENNA_R = 10
ANTENNA = ((0.43, 0.54, -0.42), (0.88, 1.46, -0.87), 28)   # base and tip (in head radii), ball px

# Faces, front view px from the head middle (+x is to the right in the drawing).
HAPPY_EYES = [((-104, -72), (-129, -15)), ((103, -72), (128, -15))]
SMILE = [(-62, 77), (-27, 98), (3, 105), (33, 100), (63, 77)]
ANGRY_EYE = [(-162, -86), (-90, -40), (-50, -7), (-80, 20), (-105, 43), (-120, 30), (-122, 0),
             (-117, -20), (-140, -45)]
FROWN = [(-52, 115), (-20, 80), (2, 65), (25, 80), (48, 115)]
FACE_LINE = 11                  # px, half width of eye bars and mouth lines
FACE_LIFT = 6                   # px off the skin


def s(px):
    return px * PX


def head_point(x, y, lift):
    """Front view pixel offset from the head middle to a point on the head's
    front, lifted `lift` px off the skin."""
    mx, my = -s(x), -s(y)
    r = s(R)
    d = min(math.hypot(mx, my), r * 0.97)
    k = d / max(math.hypot(mx, my), 1e-9)
    mx, my = mx * k, my * k
    z = -math.sqrt(r * r - mx * mx - my * my)
    n = np.array([mx, my, z]) / r
    return np.array([mx, s(CENTRE_Y) + my, z]) + n * s(lift)


def band(z0, z1, half):
    m = kit.trimesh.creation.cylinder(radius=s(half), height=s(z1 - z0), sections=32)
    m.apply_translation((0, 0, s((z0 + z1) / 2 - HEAD_X)))
    m.apply_translation((0, s(CENTRE_Y), 0))
    return m


def silhouette():
    """The whole body's outside (head, steps and stinger) as one shape, so
    it gets one keyline round it instead of one per band."""
    prof = [(R * math.sin(a), -R * math.cos(a)) for a in np.linspace(0, math.pi / 2, 12)]
    for z0, z1, half, _ in BANDS:
        prof += [(half, z0 - HEAD_X + 0.01), (half, z1 - HEAD_X)]
    z0, z1, half = STINGER
    prof += [(half, z0 - HEAD_X + 0.01), (0, z1 - HEAD_X)]
    m = kit.lathe([(s(r), s(h)) for r, h in prof], sections=32)
    m.apply_transform(kit.trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))
    m.apply_translation((0, s(CENTRE_Y), 0))
    return m


def stinger():
    z0, z1, half = STINGER
    m = kit.trimesh.creation.cone(radius=s(half), height=s(z1 - z0), sections=24)
    m.apply_translation((0, 0, s(z0 - HEAD_X)))
    m.apply_translation((0, s(CENTRE_Y), 0))
    return m


def wing(side):
    """Heart wing on one side: (inside, rim, hinge, axis)."""
    a = math.radians(WING_TILT)
    up = np.array([side * math.cos(a), math.sin(a), 0])      # tip to lobes
    flat = np.cross(np.array([0, 0, 1.0]), up)
    t = math.radians(WING_TWIST)
    back = np.array([0, 0, 1.0]) * math.cos(t) + flat * side * math.sin(t)
    hinge = np.array([side * s(WING_HINGE[0]), s(CENTRE_Y + WING_HINGE[1]), s(WING_TIP[0] - HEAD_X)])
    pts = [(x - WING_TIP[0], WING_TIP[1] - y) for x, y in HEART]
    for _ in range(2):   # round the corners of the outline (Chaikin)
        q = []
        for i, p in enumerate(pts):
            n = pts[(i + 1) % len(pts)]
            q += [(0.75 * p[0] + 0.25 * n[0], 0.75 * p[1] + 0.25 * n[1]),
                  (0.25 * p[0] + 0.75 * n[0], 0.25 * p[1] + 0.75 * n[1])]
        pts = q

    def place(m):
        m.vertices = np.array([hinge + back * s(u) + up * s(v) + np.cross(back, up) * s(w)
                               for u, v, w in m.vertices])
        m.fix_normals()
        return m
    inside = place(kit.flat_shape(pts, 3))
    rim = place(kit.ring_shape(pts, WING_RIM, 6))
    return inside, rim, hinge


def leg(side, z):
    base = np.array([side * s(0.3 * R), s(CENTRE_Y - 240), s(z - HEAD_X)])
    foot = np.array([side * s(0.49 * R), s(LEG_R), s(z + 55 - HEAD_X)])
    return kit.tube([base, foot], s(LEG_R), sections=6)


def antenna(side):
    (bx, by, bz), (tx, ty, tz), ball = ANTENNA
    base = np.array([side * bx * s(R), s(CENTRE_Y) + by * s(R), bz * s(R)])
    tip = np.array([side * tx * s(R), s(CENTRE_Y) + ty * s(R), tz * s(R)])
    return [kit.tube([base, tip], s(ANTENNA_R), sections=6), kit.ellipsoid(tip, (s(ball),) * 3, rings=8, segments=12)]


def line_on_head(pts):
    return kit.tube([head_point(x, y, FACE_LIFT) for x, y in pts], s(FACE_LINE), sections=6)


def faces():
    happy = [line_on_head(e) for e in HAPPY_EYES] + [line_on_head(SMILE)]
    angry = [line_on_head(FROWN)]
    for side in (1, -1):
        eye = [(side * x, y) for x, y in ANGRY_EYE]
        angry.append(kit.bend_onto(lambda x, y, lift: head_point(x, y, lift), eye, FACE_LIFT, 4, max_edge=20))
    cat = kit.trimesh.util.concatenate
    return cat(happy), cat(angry)


def build():
    head = kit.ellipsoid((0, s(CENTRE_Y), 0), (s(R),) * 3, rings=18, segments=28)
    yellow = [head] + [band(a, b, h) for a, b, h, black in BANDS if not black]
    black = [band(a, b, h) for a, b, h, black in BANDS if black] + [stinger()]
    limbs = []
    for side in (1, -1):
        limbs += antenna(side)
    happy, angry = faces()
    cat = kit.trimesh.util.concatenate
    parts = {
        "Body": cat(yellow),
        "Stripes": cat(black),
        "Limbs": cat(limbs),
        "Outline": kit.outline_shell(silhouette(), KEYLINE_W),
        "FaceHappy": happy,
        "FaceAngry": angry,
    }
    colours = {"Body": YELLOW, "Stripes": BLACK, "Limbs": BLACK, "Outline": BLACK,
               "FaceHappy": BLACK, "FaceAngry": BLACK}
    moving = []
    for side, name in ((1, "R"), (-1, "L")):
        inside, rim, hinge = wing(side)
        parts[f"Wing{name}"], parts[f"WingRim{name}"] = inside, rim
        colours[f"Wing{name}"], colours[f"WingRim{name}"] = WING, BLACK
        # Turning about +Z by a positive angle lifts a right (+x) wing.
        moving.append({"parts": [f"Wing{name}", f"WingRim{name}"], "hinge": [round(float(v), 3) for v in hinge],
                       "axis": [0, 0, 1], "from": -side * FLAP, "to": side * FLAP, "cycles": FLAPS})
    # Legs, one part a side, turn in under the body on the jump reaction
    # (Wylie). Turning about +Z by a negative angle swings a right foot in.
    tuck = [[t, [0, 0, 0], [1, 1, 1], a] for t, a in
            ((0, 0), (0.1, 0), (0.25, 1), (0.75, 1), (0.92, 0), (1, 0))]
    for side, name in ((1, "R"), (-1, "L")):
        parts[f"Legs{name}"] = cat([leg(side, z) for z in LEG_Z])
        colours[f"Legs{name}"] = BLACK
        hinge = [side * s(0.3 * R), s(CENTRE_Y - 240), s(LEG_Z[1] - HEAD_X)]
        moving.append({"parts": [f"Legs{name}"], "hinge": [round(float(v), 3) for v in hinge], "axis": [0, 0, 1],
                       "onEvent": "jumpReaction",
                       "keys": [[t, o, sc, -side * LEG_TUCK * a] for t, o, sc, a in tuck]})
    # Rocks side to side about its middle, once a loop, as it moves.
    moving.append({"parts": "all", "hinge": [0, round(s(CENTRE_Y), 3), 0], "axis": [0, 0, 1],
                   "swing": ROCK, "cycles": 1})
    # Jump reaction: the face swaps to angry as the bee takes off.
    hop = [[t, [0, y, 0], [1, 1, 1]] for t, y in
           ((0, 0), (0.1, 0), (0.45, JUMP_HEIGHT), (0.8, 0), (1, 0))]
    moving += [
        {"parts": "all", "hinge": [0, 0, 0], "onEvent": "jumpReaction", "keys": hop},
        {"parts": ["FaceHappy"], "hinge": [0, 0, 0], "onEvent": "jumpReaction",
         "keys": [[0, [0, 0, 0], [1, 1, 1], 0, 1], [0.1, [0, 0, 0], [1, 1, 1], 0, 1],
                  [0.11, [0, 0, 0], [1, 1, 1], 0, 0], [1, [0, 0, 0], [1, 1, 1], 0, 0]]},
        {"parts": ["FaceAngry"], "hinge": [0, 0, 0], "onEvent": "jumpReaction", "hiddenAtRest": True,
         "keys": [[0, [0, 0, 0], [1, 1, 1], 0, 0], [0.1, [0, 0, 0], [1, 1, 1], 0, 0],
                  [0.11, [0, 0, 0], [1, 1, 1], 0, 1], [1, [0, 0, 0], [1, 1, 1], 0, 1]]},
    ]
    extras = {"faces": {"normal": "FaceHappy", "angry": "FaceAngry"}, "wingTransparency": 0.5, "rock": ROCK,
              "moving": moving, "loopSeconds": LOOP_SECONDS, "eventSeconds": {"jumpReaction": JUMP_SECONDS},
              "motionFrames": 30, "eventFrames": {"jumpReaction": 30},
              "motionView": {"azimuth": -40, "elevation": 15},
              "eventViews": {"jumpReaction": {"azimuth": -15, "elevation": 0, "zoom": 1.3}},
              "looks": {"angry": {"hide": ["FaceHappy"], "show": ["FaceAngry"]}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    extras["previewBackground"] = "#a9c98f"   # pale green, so the white wings show up
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
