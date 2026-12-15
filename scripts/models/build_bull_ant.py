"""Builds the Bull Ant (Wylie's brief, build 26J, 2026-12-15). Red head and
thorax c1272d, legs, antennae and mandibles 935232, black keyline.
White fly-style goggle eyes with big pupils; two long jagged mandibles,
about a third of the ant's length; all six legs from the thorax; two small
balls for the waist; a big round black tail.

Usage (from the repo root):
  python3 scripts/models/build_bull_ant.py models/creatures/BullAnt.glb

Front is -Z, y 0 is the ground, about 5.6 studs from the mandible tips to
the tail (a Small creature). v2 (Wylie): rounded cube head with the eyes
out at its front corners, two-piece antennae, body pieces touching end to
end, mandibles kept a third of the length, small flat feet.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Walk (always): alternating tripod gait, R1 L2 R3 together then L1 R2 L3,
  all in rhythm (Wylie: not one at a time like the mantis). A planted foot
  goes back at the body's speed (WALK_SPEED) so it stays put on the ground.
  Antennae (v2): the base piece turns forward at the head and the straight
  stalk rides on its elbow, punching forward; right then left (own clock,
  ANTENNA_SECONDS).
  "onEvent": "flee" (FLEE_SECONDS): the ant stands still, raises the tail,
  drops the head and snaps the mandibles shut SNAPS times ("snaps": the
  times of each snap, for the game's snap sound).

Parts:
  Head, Thorax, Waist      red c1272d (Waist: the two small balls)
  Tail                     black tail with its own keyline
  Eyes, Pupils             white eyes, black pupils
  HeadLine, BodyLine       black keylines (head and eyes; thorax)
  WaistLine                black keyline of the waist balls (lifts with them)
  LidR/L (+Line)           red angry lids, shown only in the flee
  MandibleR/L (+Line)      the mandibles with teeth, 935232
  AntennaR/L (+Line)       935232, base piece (head to elbow)
  StalkR/L (+Line)         935232, the straight forward piece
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

# Body (studs). v2 (Wylie): the pieces touch end to end, so the ant is
# longer; the head is a rounded cube (HEAD_ROUND: 2 is an egg, smaller is
# squarer). Each piece is placed from the one in front of it.
HEAD_HALF = (0.45, 0.36, 0.42)
HEAD_Y = 1.1
HEAD_ROUND = 0.45
THORAX_R = (0.26, 0.25, 0.52)
THORAX_Y = 1.0
WAIST_R = [(0.97, 0.15), (1.02, 0.17)]   # (height, radius) of the two balls
TAIL_R = (0.5, 0.46, 0.6)
TAIL_Y = 1.12
THORAX_Z = 0.35                    # thorax centre; the rest follows from it
HEAD_Z = THORAX_Z - THORAX_R[2] - HEAD_HALF[2]
HEAD_FRONT = HEAD_Z - HEAD_HALF[2]
WAIST = []
_z = THORAX_Z + THORAX_R[2]
for _y, _r in WAIST_R:
    WAIST.append(((0, _y, _z + _r), _r))
    _z += 2 * _r
TAIL = ((0, TAIL_Y, _z + TAIL_R[2]), TAIL_R)
BODY_BACK = _z + 2 * TAIL_R[2]
# Eyes (v2, Wylie's drawing): out at the front corners of the head, past
# its sides, pupils toward the front.
EYE = (HEAD_HALF[0] + 0.1, 1.22, HEAD_Z - 0.2)
EYE_R = (0.24, 0.24, 0.24)
PUPIL_R = 0.13
PUPIL_LOOK = (0.3, -0.15, -1.0)   # out, up, forward
# v4 (Wylie's reference): angry eyes in the flee. A red lid drops over the
# top of each eye, sloping down towards the middle, with a black edge.
LID_GAP = 0.05                     # studs the lid sits outside the eye
LID_SLOPE = 0.4                    # how much lower the lid is on the inner side
LID_CUT = 0.12                    # lid edge height at the eye's middle, share of the eye's radius
# Mandibles (v2, Wylie's drawing): flat, from under the eyes straight
# forward, teeth along the inside edge, the tip hooking in. A third of the
# ant's length (Wylie: keep them big). Right one as (x, forward) points.
MANDIBLE_LEN = (BODY_BACK - HEAD_FRONT) / 2
MANDIBLE_BASE = (0.5, 0.84, HEAD_FRONT + 0.08)   # v3: lower, further apart   # outer back corner (right)
MANDIBLE_DROP = 0.14               # studs lower at the tip than the base
MANDIBLE_THICK = 0.13
MANDIBLE_OUT = 0.51                # outer edge x
MANDIBLE_IN = 0.37                 # inner edge x (tooth roots)
TOOTH = 0.07                       # how far each tooth points in
TEETH = 8
HOOK = 0.28                        # x of the hooked tip
# Antennae (v2, drawing): two pieces each. Base: from the top of the head
# between the eyes, out, forward and up to the elbow. Stalk: straight
# forward from the elbow.
ANTENNA_BASE = (0.12, HEAD_Y + HEAD_HALF[1] - 0.04, HEAD_Z - 0.2)
ANTENNA_ELBOW = (0.62, HEAD_Y + 0.55, HEAD_Z - 0.68)
# v3 (Wylie): the straight piece reaches as far forward as the mandible tips.
ANTENNA_STALK = ANTENNA_ELBOW[2] - (MANDIBLE_BASE[2] - MANDIBLE_LEN)
ANTENNA_TIP_DROP = 0.15
ANTENNA_R = 0.03
ANTENNA_SECONDS = 0.7              # one punch of each antenna (one walk loop)
PUNCH = 28                         # degrees the base piece turns forward; the stalk rides with it
# Legs: hip (x, y, z) on the thorax, foot angle (degrees from straight out,
# positive forward), reach out to the foot, knee height above the hip.
LEGS = {"1": ((0.17, 0.88, THORAX_Z - 0.28), 45, 1.55, 0.38), "2": ((0.2, 0.88, THORAX_Z), -5, 1.5, 0.38),
        "3": ((0.17, 0.88, THORAX_Z + 0.28), -45, 1.85, 0.42)}
LEG_R = 0.055
LEG_FOOT = (0.26, 0.12, 0.04)      # v2: small flat foot, length, width, thickness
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
HEAD_DOWN = 14


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, EYE_R, rings=10, segments=14)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.035), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * np.array(EYE_R) * 0.97)
    return ball, pupil


def lid(side):
    """The angry lid over one eye: the top of a ball just bigger than the
    eye, cut by a plane that slopes down towards the middle of the head."""
    c = np.array(EYE) * (side, 1, 1)
    r = EYE_R[0] + LID_GAP
    ball = kit.ellipsoid(c, (r, r, r), rings=12, segments=16)
    n = np.array([-side * LID_SLOPE, 1.0, 0.0])
    n /= np.linalg.norm(n)
    m = ball.slice_plane(c + n * LID_CUT * EYE_R[0], n, cap=True)
    m.fix_normals()
    return m, kit.outline_shell(m, KEYLINE_W), c + (0, r, 0)


def rounded_cube(centre, half, power, rings=12, segments=20):
    """A cube with round edges (a superellipsoid): a sphere's points pushed
    out towards the corners; power 1 is the sphere, smaller is squarer."""
    m = trimesh.creation.uv_sphere(radius=1.0, count=[rings, segments])
    v = m.vertices
    m.vertices = np.sign(v) * np.abs(v) ** power * np.array(half) + np.array(centre)
    m.fix_normals()
    return m


def mandible_outline():
    """The right mandible seen from above as (x, forward) points, round
    the outer edge to the hooked tip and back up the toothed inside."""
    n = MANDIBLE_LEN
    pts = [(MANDIBLE_IN + 0.02, 0.0), (MANDIBLE_OUT, 0.0), (MANDIBLE_OUT, n * 0.72)]
    # The outer edge bends round to the tip, which hooks in.
    for k in range(1, 9):
        a = math.pi / 2 * k / 8
        pts.append((HOOK + (MANDIBLE_OUT - HOOK) * math.cos(a), n * 0.72 + n * 0.28 * math.sin(a)))
    # Back up the inside of the hook to the last tooth.
    pts += [(HOOK + 0.03, n * 0.96), (MANDIBLE_IN - 0.01, n * 0.86)]
    # Teeth: zigzag back to the base, each pointing in and a little forward.
    top, bottom = n * 0.84, n * 0.12
    step = (top - bottom) / TEETH
    for k in range(TEETH):
        f = top - k * step
        pts += [(MANDIBLE_IN, f), (MANDIBLE_IN - TOOTH, f - step * 0.25), (MANDIBLE_IN + 0.005, f - step * 0.6)]
    pts.append((MANDIBLE_IN, bottom))
    return pts


def mandible(side):
    """Flat mandible slab, sloping down a little towards the tip."""
    slab = kit.flat_shape(mandible_outline(), MANDIBLE_THICK)
    v, f = trimesh.remesh.subdivide_to_size(slab.vertices, slab.faces, max_edge=0.25)
    bx, by, bz = MANDIBLE_BASE
    out = []
    for x, fwd, up in v:
        out.append((side * x, by + up - MANDIBLE_DROP * fwd / MANDIBLE_LEN, bz - fwd))
    m = trimesh.Trimesh(np.array(out), f)
    m.fix_normals()
    return m, kit.outline_shell(m, KEYLINE_W), np.array([side * (bx - 0.05), by, bz])


def line_tube(pts, r, sections=6):
    m = kit.tube(pts, r + KEYLINE_W, sections=sections)
    m.invert()
    return m


def antenna(side):
    """Base piece (head to elbow) and the straight stalk forward."""
    base = np.array(ANTENNA_BASE) * (side, 1, 1)
    elbow = np.array(ANTENNA_ELBOW) * (side, 1, 1)
    tip = elbow + (0, -ANTENNA_TIP_DROP, -ANTENNA_STALK)
    b = kit.tube([base, elbow], ANTENNA_R, sections=5)
    s_ = kit.tube([elbow, tip], ANTENNA_R, sections=5)
    s_ = kit.trimesh.util.concatenate([s_, kit.ellipsoid(elbow, (ANTENNA_R * 1.3,) * 3, rings=4, segments=6)])
    return b, line_tube([base, elbow], ANTENNA_R, 5), s_, line_tube([elbow, tip], ANTENNA_R, 5), base, elbow


def leg(side, hip, angle, reach, knee_up):
    a = math.radians(angle)
    d = np.array([side * math.cos(a), 0, -math.sin(a)])
    hip = np.array(hip) * (side, 1, 1)
    knee = hip + d * reach * 0.42 + (0, knee_up, 0)
    foot = hip + d * reach
    foot[1] = LEG_R
    pts = [hip, knee, foot]
    # v2: a small flat foot on the ground, pointing on out from the leg.
    from shapely.geometry import LineString
    ln, wd, th = LEG_FOOT
    shape = LineString([(0, 0), (ln - wd, 0)]).buffer(wd / 2, resolution=3)
    f = kit.flat_shape(list(shape.exterior.coords)[:-1], th)
    f.apply_transform(trimesh.transformations.rotation_matrix(math.radians(90), (1, 0, 0)))
    f.apply_transform(trimesh.transformations.rotation_matrix(math.atan2(-d[2], d[0]), (0, 1, 0)))
    f.apply_translation((foot[0] - d[0] * 0.03, th / 2, foot[2] - d[2] * 0.03))
    cat = kit.trimesh.util.concatenate
    return (cat([kit.tube(pts, LEG_R, sections=6), f]),
            cat([line_tube(pts, LEG_R), kit.outline_shell(f, KEYLINE_W)]), hip)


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
    head = rounded_cube((0, HEAD_Y, HEAD_Z), HEAD_HALF, HEAD_ROUND)
    thorax = kit.ellipsoid((0, THORAX_Y, THORAX_Z), THORAX_R, rings=12, segments=18)
    waist = [kit.ellipsoid(c, (r, r, r), rings=8, segments=12) for c, r in WAIST]
    tail = kit.ellipsoid(*TAIL, rings=14, segments=20)
    balls, pupils = zip(*(eye(s) for s in (1, -1)))
    parts = {
        "Head": head, "Eyes": cat(balls), "Pupils": cat(pupils),
        "HeadLine": cat([kit.outline_shell(head, KEYLINE_W)] + [kit.outline_shell(b, KEYLINE_W * 1.3) for b in balls]),
        "Thorax": thorax, "Waist": cat(waist),
        "BodyLine": kit.outline_shell(thorax, KEYLINE_W),
        # v3: the waist balls' keyline is its own part so it lifts with them.
        "WaistLine": cat([kit.outline_shell(m, KEYLINE_W) for m in waist]),
        "Tail": cat([tail, kit.outline_shell(tail, KEYLINE_W)]),
    }
    colours = {"Head": RED, "Eyes": WHITE, "Pupils": BLACK, "HeadLine": BLACK, "Thorax": RED, "Waist": RED,
               "BodyLine": BLACK, "WaistLine": BLACK, "Tail": BLACK}
    hinges = {}
    for side, n in ((1, "R"), (-1, "L")):
        m, line, base = mandible(side)
        parts[f"Mandible{n}"], parts[f"MandibleLine{n}"] = m, line
        colours[f"Mandible{n}"], colours[f"MandibleLine{n}"] = BROWN, BLACK
        a, aline, st, sline, abase, elbow = antenna(side)
        parts[f"Antenna{n}"], parts[f"AntennaLine{n}"] = a, aline
        parts[f"Stalk{n}"], parts[f"StalkLine{n}"] = st, sline
        for k in ("Antenna", "Stalk"):
            colours[f"{k}{n}"], colours[f"{k}Line{n}"] = BROWN, BLACK
        hinges[n] = (side, base, abase, elbow)
    lids = {}
    for side, n in ((1, "R"), (-1, "L")):
        m, line, top = lid(side)
        parts[f"Lid{n}"], parts[f"LidLine{n}"] = m, line
        colours[f"Lid{n}"], colours[f"LidLine{n}"] = RED, BLACK
        lids[n] = top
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
    head_parts = ["Head", "Eyes", "Pupils", "HeadLine", "LidR", "LidLineR", "LidL", "LidLineL"] + [f"{p}{n}" for n in "RL"
                                                          for p in ("Mandible", "MandibleLine", "Antenna", "AntennaLine", "Stalk", "StalkLine")]
    back = ["Waist", "WaistLine", "Tail"]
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
    rear_joint = (0, THORAX_Y, THORAX_Z + THORAX_R[2] * 0.95)
    neck = (0, HEAD_Y - 0.05, HEAD_Z + HEAD_HALF[2] * 0.9)
    moving.append({"parts": back, "hinge": r3(rear_joint), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_keys(-TAIL_UP)})
    moving.append({"parts": head_parts, "hinge": r3(neck), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": flee_keys(-HEAD_DOWN)})
    # Angry lids drop over the eyes for the whole flee (hidden otherwise).
    for n, top in lids.items():
        z, flat = [0, 0, 0], [1, 0.01, 1]
        moving.append({"parts": [f"Lid{n}", f"LidLine{n}"], "hinge": r3(top), "onEvent": "flee",
                       "hiddenAtRest": True,
                       "keys": [[0, z, flat, 0], [0.06, z, [1, 1, 1], 0], [0.94, z, [1, 1, 1], 0], [1, z, flat, 0]]})
    # Mandibles snap (inner to the head drop).
    for n, (side, base, _, _) in hinges.items():
        moving.append({"parts": [f"Mandible{n}", f"MandibleLine{n}"], "hinge": r3(base), "axis": [0, 1, 0],
                       "onEvent": "flee", "keys": snap_keys(-side * OPEN)})
    # Antennae (v2, Wylie): the base piece turns forward at the head and
    # the straight stalk rides on its elbow, still pointing forward, so it
    # punches forward and back. Right then left, all the time.
    for n, (side, _, abase, elbow) in hinges.items():
        lag = 0 if side == 1 else 0.5
        arm = elbow - abase
        def at(u):
            # Share of the punch at loop time u: out fast, back slower.
            u = (u - lag) % 1
            if u < 0.12:
                f = u / 0.12
            elif u < 0.32:
                f = 1 - (u - 0.12) / 0.2
            else:
                return 0.0
            return f * f * (3 - 2 * f)
        base_keys, stalk_keys = [], []
        for i in range(41):
            u = i / 40
            ang = side * PUNCH * at(u)
            r = trimesh.transformations.rotation_matrix(math.radians(ang), (0, 1, 0))[:3, :3]
            base_keys.append([round(u, 4), [0, 0, 0], [1, 1, 1], round(ang, 3)])
            stalk_keys.append([round(u, 4), r3(r @ arm - arm), [1, 1, 1], 0])
        moving.append({"parts": [f"Antenna{n}", f"AntennaLine{n}"], "hinge": r3(abase), "linear": True,
                       "seconds": ANTENNA_SECONDS, "keys": base_keys})
        moving.append({"parts": [f"Stalk{n}", f"StalkLine{n}"], "hinge": r3(elbow), "linear": True,
                       "seconds": ANTENNA_SECONDS, "keys": stalk_keys})
    for names, h, side, reach, phase in legs:
        moving.append({"parts": names, "hinge": r3(h), "keys": walk_keys(side, reach, phase),
                       "linear": True, "stillDuring": ["flee"]})
    # Preview only: ground with stripes STRIPE apart (a quarter of a loop's travel),
    # so the feet can be seen to stay put and a clip can loop the walk unseen.
    ground = trimesh.creation.box(extents=(40, 0.04, 34))
    ground.apply_translation((0, -0.02, -3))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (196, 170, 120, 255)
    marks = []
    for z in np.arange(-20, 14, WALK_SPEED * LOOP_SECONDS / 4):
        m = trimesh.creation.box(extents=(40, 0.01, 0.05))
        m.apply_translation((0, 0.005, z))
        marks.append(m)
    parts["PreviewMarks"] = cat(marks)
    colours["PreviewMarks"] = (170, 142, 96, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving,
              "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"flee": FLEE_SECONDS}, "snaps": SNAPS,
              "looks": {"angry": {"hide": [], "show": ["LidR", "LidLineR", "LidL", "LidLineL"]}},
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
