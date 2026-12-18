"""Builds the Bombardier Beetle (Wylie's brief, build 26P, 2026-12-17).
Orange head, legs and antennae; black body; googly eyes; black wing cases
with big orange spots, so they look mostly orange (Wylie: "wings black
with orange dots, mostly orange"). The front shield behind the head is
orange too, like Wylie's photo (my pick). Black keyline.

Usage (from the repo root):
  python3 scripts/models/build_bombardier_beetle.py models/creatures/BombardierBeetle.glb

Front is -Z, y 0 is the ground, about 3.5 studs from head to tail plus
the antennae (a Medium creature; the game scales it).

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always): tripod gait like the bull ant, R1 L2 R3 then L1 R2 L3; a
  planted foot goes back at WALK_SPEED so it stays put. The googly pupils
  jiggle on their own clock; the antennae sway.
  "onEvent": "flee" (FLEE_SECONDS). The game turns the beetle tail to the
  plant first (SPIN_SECONDS, "spinSeconds"). Then the rear lifts and the
  game squirts a stream of orange "liquid fire" drops at the plant (JSON
  "squirt"; with the flame thrower sound); the wing cases open, the
  flying wings come out and flap, and the game flies it up and away from
  the plant (JSON "flight", shares of the flee) and lands it; wings fold,
  cases close.

Parts:
  Head, Shield            orange (Shield: the plate behind the head)
  Body                    black underside / abdomen
  CaseR, CaseL            black wing cases (each opens on its own hinge)
  SpotsR, SpotsL          orange spots on the cases (move with them)
  CaseLineR, CaseLineL    keylines of the cases
  Eyes, PupilR, PupilL    googly eyes: white balls, black pupils that jiggle
  HeadLine, BodyLine      keylines
  AntennaR/L (+Line)      orange beaded antennae
  LegR1-3, LegL1-3 (+Line) orange legs, front to back
  WingR, WingL            flying wings, white, 50% see-through, flee only
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

ORANGE = (247, 147, 30, 255)     # f7931e (photo's orange-yellow)
BLACK_BODY = (28, 28, 30, 255)   # near black so the keyline still reads
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
WING = (255, 255, 255, 128)      # white, 50% (bee and wasp wings)
KEYLINE_W = 0.025

# Body (studs): (centre, radii).
HEAD = ((0, 0.78, -1.32), (0.36, 0.3, 0.32))
SHIELD = ((0, 0.86, -0.82), (0.5, 0.32, 0.3))
BODY = ((0, 0.72, 0.45), (0.66, 0.38, 1.0))
# The wing cases: the top of a slightly bigger ellipsoid than the body,
# cut at CASE_CUT, split down the middle.
CASE = ((0, 0.72, 0.42), (0.74, 0.56, 1.1))
CASE_CUT = 0.66
CASE_GAP = 0.012                  # half the gap down the middle
# Spots on each case (right side; x out, z front to back): (x, z, rx, rz).
# Big and close, so the cases look mostly orange with black between.
# v3 (Wylie): front spots as small as the back ones, clear of the front legs.
SPOTS = [(0.3, -0.22, 0.25, 0.22), (0.36, 0.3, 0.3, 0.3), (0.28, 0.88, 0.26, 0.22)]
SPOT_LIFT = 0.012
# Googly eyes: big white balls at the front corners of the head, pupils
# looking forward; the pupils jiggle (slide over the eye) on their own clock.
EYE = (0.22, 1.04, -1.46)
EYE_R = 0.22
PUPIL_R = 0.12
PUPIL_LOOK = (0.25, 0.1, -1.0)
JIGGLE = 0.06                     # studs the pupils slide
JIGGLE_SECONDS = 1.1
# v3 (Wylie): the bee's mouths, a thick black curve under the eyes:
# a smile normally, a frown in the flee (MOUTH_BEND + or -).
MOUTH_Y = 0.64
MOUTH_HALF = 0.15                 # half width
MOUTH_BEND = 0.08                 # how far the ends rise (smile) or drop (frown)
MOUTH_R = 0.038
FROWN_WIDTH = 0.8                 # share of the smile's width
FROWN_HEIGHT = 0.12               # top of the V above MOUTH_Y
FROWN_ROUND = 0.25                # how round the top of the V is
# Antennae: from the front of the head, out, up and forward, beaded.
# v2 (Wylie): from the top of the head above the eyes, arching up and
# curving back down in front (a curve through these three points).
ANTENNA_CURVE = [(0.08, 1.08, -1.2), (0.22, 2.35, -1.55), (0.85, 1.2, -2.9)]
ANTENNA = [tuple(np.array(ANTENNA_CURVE[0]) * (1 - t) ** 2 + np.array(ANTENNA_CURVE[1]) * 2 * t * (1 - t)
                 + np.array(ANTENNA_CURVE[2]) * t * t) for t in np.linspace(0, 1, 12)]
ANTENNA_R = 0.035
BEADS = 9
SWAY = 9                          # degrees each antenna sways about up
SWAY_SECONDS = 1.6
# Legs: hip (x, y, z), foot angle (degrees from straight out, + forward),
# reach out to the foot, knee height above the hip.
LEGS = {"1": ((0.28, 0.55, -0.78), 40, 1.35, 0.42), "2": ((0.34, 0.5, -0.28), -5, 1.35, 0.45),
        "3": ((0.32, 0.5, 0.18), -42, 1.65, 0.48)}
LEG_R = 0.05
LEG_FOOT = (0.22, 0.1, 0.035)
# v2 (Wylie): front feet turned a little to the front, back feet to the back (degrees, + forward).
FOOT_TURN = {"1": 30, "2": 0, "3": -30}
# Flying wings: thin ovals hinged under the front of the cases, out to the side and back.
WING_HINGE = (0.1, 1.22, -0.4)
WING_UP = 15                      # degrees the wings tilt up from flat
WING_LEN = 2.1
WING_W = 0.7
WING_SWEEP = 25                   # degrees back from straight out
# Walk
WALK_SPEED = 2.0
LOOP_SECONDS = 0.8
LIFT = 0.22
BOB = 0.035
WALK_SAMPLES = 32
# Flee (seconds). The game spins it tail to the plant over SPIN_SECONDS.
FLEE_SECONDS = 4.0
SPIN_SECONDS = 0.3
REAR_UP = (0.35, 0.55)            # rear lifts
REAR_ANGLE = 12
SQUIRT = (0.6, 1.0)               # start, seconds long
CASES_OPEN = (1.65, 1.9)
CASE_ANGLE = 55
CASE_AXIS = (0, 0.6, 1)
CRACK = 7                         # v2 (Wylie): degrees the cases crack open in each walk loop           # lifts the outer edge and swings the back out
WINGS_OUT = (1.75, 2.0)
FLAP = 28                         # flaps over the flight
FLAP_ANGLE = 38
LAND = 3.55                       # back on the ground
CASES_SHUT = (3.6, 3.9)
REAR_DOWN = (1.6, 1.9)
# Flight (shares of the flee, the game moves it): leave the ground, up at,
# start down, land; `height` up and `distance` away from the plant.
FLIGHT = {"start": 1.95 / FLEE_SECONDS, "up": 2.5 / FLEE_SECONDS, "down": 3.0 / FLEE_SECONDS,
          "land": LAND / FLEE_SECONDS, "height": 4.0, "distance": 9.0}
SQUIRT_AT = (0.0, 0.78, 1.45)     # the tip of the abdomen; the stream goes +z
# Liquid fire drops (made by the game; the preview draws them the same way):
# one drop every `every` s for `seconds` from `from` (model space), flying
# backwards at `speed` studs a second and `up` studs a second up, pulled
# down by `gravity`, `spread` jitter; each grows from `size` to `sizeEnd`
# and lasts `life` s, fading over its last `fade` share. Two colours
# alternate (hot core and orange).
SQUIRT_DROPS = {"start": SQUIRT[0], "seconds": SQUIRT[1], "every": 0.015, "from": list(SQUIRT_AT),
                "speed": 10.0, "up": 2.5, "gravity": 6.0, "spread": 0.8, "size": 0.35, "sizeEnd": 0.8,
                "life": 0.7, "fade": 0.5, "colours": [[255, 120, 0], [255, 200, 40]]}


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, (EYE_R,) * 3, rings=12, segments=16)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.03), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * EYE_R * 0.98)
    return ball, pupil


def case(side):
    """One wing case: the top of the case ellipsoid on one side, solid."""
    c, r = CASE
    m = kit.ellipsoid(c, r, rings=28, segments=40)
    m = m.slice_plane((0, CASE_CUT, 0), (0, 1, 0), cap=True)
    m = m.slice_plane((side * CASE_GAP, 0, 0), (side, 0, 0), cap=True)
    m.fix_normals()
    return m


def case_top(x, z):
    (cx, cy, cz), (rx, ry, rz) = CASE
    q = 1 - (x / rx) ** 2 - ((z - cz) / rz) ** 2
    return cy + ry * math.sqrt(max(q, 0.0))


def spots(side):
    out = []
    for x, z, rx, rz in SPOTS:
        pts = [(x + rx * math.cos(a), z + rz * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 36, endpoint=False)]
        slab = kit.flat_shape(pts, 0.02)
        v, f = trimesh.remesh.subdivide_to_size(slab.vertices, slab.faces, max_edge=0.1)
        nv = [(side * u, case_top(u, w) + SPOT_LIFT + h, w) for u, w, h in v]
        m = trimesh.Trimesh(np.array(nv), f)
        m.fix_normals()
        out.append(m)
    return trimesh.util.concatenate(out)


def mouth(bend):
    """bend 1: the smile (a curve, ends up). bend -1 (v4, Wylie): the
    frown is an upside-down V with a round top, not the smile flipped."""
    (cx, cy, cz), (rx, ry, rz) = HEAD
    half = MOUTH_HALF if bend > 0 else MOUTH_HALF * FROWN_WIDTH
    pts = []
    for u in np.linspace(-1, 1, 15):
        x = u * half
        if bend > 0:
            y = MOUTH_Y + MOUTH_BEND * u * u
        else:
            c = FROWN_ROUND
            y = MOUTH_Y + FROWN_HEIGHT - FROWN_HEIGHT * (math.sqrt(u * u + c * c) - c) / (math.sqrt(1 + c * c) - c)
        q = 1 - (x / rx) ** 2 - ((y - cy) / ry) ** 2
        # Sunk a little into the head so no part stands off its edge.
        pts.append((x, y, cz - rz * math.sqrt(max(q, 0.0)) + MOUTH_R * 0.4))
    m = kit.tube(pts, MOUTH_R, sections=6)
    ends = [kit.ellipsoid(p, (MOUTH_R,) * 3, rings=4, segments=6) for p in (pts[0], pts[-1])]
    return trimesh.util.concatenate([m] + ends)


def line_tube(pts, r, sections=6):
    m = kit.tube(pts, r + KEYLINE_W, sections=sections)
    m.invert()
    return m


def antenna(side):
    pts = [np.array(p) * (side, 1, 1) for p in ANTENNA]
    t = kit.tube(pts, ANTENNA_R, sections=6)
    # Beads along it, like the photo's segmented antennae.
    seg = np.cumsum([0] + [np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])])
    beads = []
    for d in np.linspace(seg[-1] * 0.15, seg[-1], BEADS):
        i = min(np.searchsorted(seg, d) - 1, len(pts) - 2)
        f = (d - seg[i]) / (seg[i + 1] - seg[i])
        p = pts[i] + (pts[i + 1] - pts[i]) * f
        beads.append(kit.ellipsoid(p, (ANTENNA_R * 1.6,) * 3, rings=5, segments=8))
    m = trimesh.util.concatenate([t] + beads)
    return m, kit.outline_shell(m, KEYLINE_W), pts[0]


def leg(side, hip, angle, reach, knee_up, turn=0):
    a = math.radians(angle)
    d = np.array([side * math.cos(a), 0, -math.sin(a)])
    hip = np.array(hip) * (side, 1, 1)
    knee = hip + d * reach * 0.42 + (0, knee_up, 0)
    foot = hip + d * reach
    foot[1] = LEG_R
    pts = [hip, knee, foot]
    from shapely.geometry import LineString
    ln, wd, th = LEG_FOOT
    shape = LineString([(0, 0), (ln - wd, 0)]).buffer(wd / 2, resolution=3)
    f = kit.flat_shape(list(shape.exterior.coords)[:-1], th)
    f.apply_transform(trimesh.transformations.rotation_matrix(math.radians(90), (1, 0, 0)))
    fa = math.radians(angle + turn)
    fd = np.array([side * math.cos(fa), 0, -math.sin(fa)])
    f.apply_transform(trimesh.transformations.rotation_matrix(math.atan2(-fd[2], fd[0]), (0, 1, 0)))
    f.apply_translation((foot[0] - d[0] * 0.03, th / 2, foot[2] - d[2] * 0.03))
    cat = trimesh.util.concatenate
    # Thighs thicker than the lower legs, like the photo.
    m = cat([kit.tube(pts, [LEG_R * 1.4, LEG_R], sections=6), f])
    return m, cat([line_tube(pts, LEG_R * 1.2), kit.outline_shell(f, KEYLINE_W)]), hip


def wing(side):
    """Flat oval from the hinge, out to the side and swept back."""
    pts = [(WING_LEN / 2 * (1 - math.cos(a)), WING_W / 2 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    m = kit.flat_shape(pts, 0.01)
    m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(90), (1, 0, 0)))   # flat in x-z
    m.apply_transform(trimesh.transformations.rotation_matrix(-math.radians(WING_SWEEP), (0, 1, 0)))
    m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(WING_UP), (0, 0, 1)))
    if side < 0:
        m = kit.mirror_x(m)
    m.apply_translation(np.array(WING_HINGE) * (side, 1, 1))
    return m


def walk_keys(sign, reach, phase):
    half_stride = WALK_SPEED * LOOP_SECONDS / 4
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


def s(t):
    return round(t / FLEE_SECONDS, 4)


def ramp_keys(up, down, angle):
    """0, then to `angle` over `up` (seconds), held, back over `down`."""
    z, one = [0, 0, 0], [1, 1, 1]
    return [[0, z, one, 0], [s(up[0]), z, one, 0], [s(up[1]), z, one, angle],
            [s(down[0]), z, one, angle], [s(down[1]), z, one, 0], [1, z, one, 0]]


def wing_keys(side):
    """Hidden (scaled to nothing) until the cases open, unfold, flap fast
    through the flight, fold away as it lands."""
    z = [0, 0, 0]
    tiny, one = [0.05, 1, 0.05], [1, 1, 1]
    keys = [[0, z, tiny, 0], [s(WINGS_OUT[0]), z, tiny, 0], [s(WINGS_OUT[1]), z, one, 0]]
    a, b = WINGS_OUT[1], LAND
    for k in range(FLAP):
        t = a + (b - a) * (k + 0.5) / FLAP
        keys.append([s(t), z, one, side * (FLAP_ANGLE if k % 2 == 0 else -FLAP_ANGLE * 0.6)])
    keys += [[s(LAND + 0.05), z, one, 0], [s(CASES_SHUT[0] + 0.1), z, tiny, 0], [1, z, tiny, 0]]
    return keys


def jiggle_keys(phase):
    """Pupils slide about loosely: a few quick knocks and wobbles a loop."""
    pts = [(0, 0), (0.6, -0.5), (-0.4, 0.7), (0.9, 0.2), (-0.8, -0.3), (0.2, -0.9), (-0.2, 0.4), (0.5, 0.6), (0, 0)]
    keys = []
    n = len(pts) - 1
    for i, (dx, dy) in enumerate(pts):
        j = pts[(i + int(phase * n)) % n] if i < n else pts[int(phase * n) % n]
        keys.append([round(i / n, 4), [round(j[0] * JIGGLE, 4), round(j[1] * JIGGLE, 4), 0], [1, 1, 1], 0])
    return keys


def build():
    cat = trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    head = kit.ellipsoid(*HEAD, rings=14, segments=20)
    shield = kit.ellipsoid(*SHIELD, rings=14, segments=20)
    body = kit.ellipsoid(*BODY, rings=18, segments=24)
    balls, pupils = zip(*(eye(sd) for sd in (1, -1)))
    parts = {
        "Head": head, "Shield": shield, "Body": body, "Eyes": cat(balls),
        "PupilR": pupils[0], "PupilL": pupils[1],
        "HeadLine": cat([kit.outline_shell(head, KEYLINE_W), kit.outline_shell(shield, KEYLINE_W)]
                        + [kit.outline_shell(b, KEYLINE_W * 1.3) for b in balls]),
        "BodyLine": kit.outline_shell(body, KEYLINE_W),
        "MouthHappy": mouth(1), "MouthSad": mouth(-1),
    }
    colours = {"Head": ORANGE, "Shield": ORANGE, "Body": BLACK_BODY, "Eyes": WHITE, "PupilR": BLACK,
               "PupilL": BLACK, "HeadLine": BLACK, "BodyLine": BLACK, "MouthHappy": BLACK, "MouthSad": BLACK}
    for side, n in ((1, "R"), (-1, "L")):
        c = case(side)
        parts[f"Case{n}"], parts[f"Spots{n}"], parts[f"CaseLine{n}"] = c, spots(side), kit.outline_shell(c, KEYLINE_W)
        colours[f"Case{n}"], colours[f"Spots{n}"], colours[f"CaseLine{n}"] = BLACK_BODY, ORANGE, BLACK
        a, aline, base = antenna(side)
        parts[f"Antenna{n}"], parts[f"AntennaLine{n}"] = a, aline
        colours[f"Antenna{n}"], colours[f"AntennaLine{n}"] = ORANGE, BLACK
        parts[f"Wing{n}"] = wing(side)
        colours[f"Wing{n}"] = WING
    legs = []
    for side, n in ((1, "R"), (-1, "L")):
        for i, (hip, angle, reach, knee) in LEGS.items():
            m, line, h = leg(side, hip, angle, reach, knee, FOOT_TURN[i])
            parts[f"Leg{n}{i}"], parts[f"LegLine{n}{i}"] = m, line
            colours[f"Leg{n}{i}"], colours[f"LegLine{n}{i}"] = ORANGE, BLACK
            first = (int(i) % 2 == 1) == (side == 1)
            legs.append(([f"Leg{n}{i}", f"LegLine{n}{i}"], h, side, reach, 0 if first else 0.5))
    beetle = list(parts)
    no_legs = [p for p in beetle if not p.startswith(("Leg", "LegLine"))]
    moving = []
    # Body bob on each tripod landing.
    moving.append({"parts": no_legs, "hinge": [0, 0, 0], "stillDuring": ["flee"],
                   "keys": [[t, [0, y, 0], [1, 1, 1]] for t, y in ((0, 0), (0.25, BOB), (0.5, 0), (0.75, BOB), (1, 0))]})
    # Flee: the rear lifts (nose down) about the middle of the body, for the squirt.
    moving.append({"parts": no_legs, "hinge": r3((0, 0.5, -0.3)), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": ramp_keys(REAR_UP, REAR_DOWN, -REAR_ANGLE)})
    # Wing cases open up and out about the middle seam.
    (cx, cy, cz), (rx, ry, rz) = CASE
    for side, n in ((1, "R"), (-1, "L")):
        # Hinged at the front of the seam, so each case tips up and swings out (a V from above).
        moving.append({"parts": [f"Case{n}", f"Spots{n}", f"CaseLine{n}"],
                       "hinge": r3((side * CASE_GAP, cy + ry * 0.75, cz - rz * 0.65)),
                       "axis": list(CASE_AXIS), "onEvent": "flee", "keys": ramp_keys(CASES_OPEN, CASES_SHUT, side * CASE_ANGLE)})
        # v2 (Wylie): while walking the cases crack open a little and shut, once a loop.
        moving.append({"parts": [f"Case{n}", f"Spots{n}", f"CaseLine{n}"],
                       "hinge": r3((side * CASE_GAP, cy + ry * 0.75, cz - rz * 0.65)),
                       "axis": list(CASE_AXIS), "stillDuring": ["flee"],
                       "keys": [[t, [0, 0, 0], [1, 1, 1], side * a] for t, a in ((0, 0), (0.15, 0), (0.45, CRACK), (0.7, 0), (1, 0))]})
        moving.append({"parts": [f"Wing{n}"], "hinge": r3(np.array(WING_HINGE) * (side, 1, 1)),
                       "axis": [0, 0, 1], "onEvent": "flee", "hiddenAtRest": True, "keys": wing_keys(side)})
    # Mouths: the smile hides and the frown shows for the whole flee (the
    # game swaps them by "looks").
    z, one = [0, 0, 0], [1, 1, 1]
    moving.append({"parts": ["MouthHappy"], "hinge": [0, 0, 0], "onEvent": "flee",
                   "keys": [[0, z, one, 0, 0], [1, z, one, 0, 0]]})
    moving.append({"parts": ["MouthSad"], "hinge": [0, 0, 0], "onEvent": "flee", "hiddenAtRest": True,
                   "keys": [[0, z, one, 0], [1, z, one, 0]]})
    # Googly pupils, always, each on its own clock.
    for n, ph in (("R", 0.0), ("L", 0.4)):
        moving.append({"parts": [f"Pupil{n}"], "hinge": [0, 0, 0], "seconds": JIGGLE_SECONDS,
                       "keys": jiggle_keys(ph)})
    # Antennae sway about up at their base, right and left out of step.
    for side, n in ((1, "R"), (-1, "L")):
        base = np.array(ANTENNA[0]) * (side, 1, 1)
        lag = 0 if side == 1 else 0.5
        keys = [[round(i / 24, 4), [0, 0, 0], [1, 1, 1], round(SWAY * math.sin(2 * math.pi * (i / 24 + lag)), 3)]
                for i in range(25)]
        moving.append({"parts": [f"Antenna{n}", f"AntennaLine{n}"], "hinge": r3(base), "linear": True,
                       "seconds": SWAY_SECONDS, "keys": keys})
    for names, h, side, reach, phase in legs:
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, reach, phase),
                       "linear": True, "stillDuring": ["flee"]})
    extras = {"moving": moving, "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"flee": FLEE_SECONDS}, "spinSeconds": SPIN_SECONDS,
              "flight": FLIGHT, "squirt": SQUIRT_DROPS,
              "looks": {"flee": {"hide": ["MouthHappy"], "show": ["MouthSad"]}},
              "motionView": {"azimuth": -55, "elevation": 18},
              "previewViews": {"front": {"azimuth": 0, "elevation": 10}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
