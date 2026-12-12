"""Builds the Toad from Wylie's drawings (models/creatures/art/toad-*.png:
front, front without front legs, side, side leaping, tongue out, and the
pencil sketch): a purple egg body leaning back, a pale purple tummy, two big
eyes on top of the head in purple bumps, a downturned mouth, front legs with
round toe balls, oval back thighs over flat feet with toe balls, and a pink
tongue with a round blob tip. Black keyline all round.

Usage (from the repo root):
  python3 scripts/models/build_toad.py models/creatures/Toad.glb

Measured from the side and front drawings in pixels (as shown 700 px
across). The toad is LENGTH studs from the face to the back of the feet
(Wylie: 4). Front is -Z, y 0 is the ground.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis, opacity]):
  Always: HOPS little hops (HOP_HIGH high; the game moves the toad forward
  during each one), then it sits and flicks its tongue out and back.
  "onEvent": "flee": two big leaps (LEAP_HIGH high; the game moves it away
  from the plant), then back to normal.
  "travel" movers only move the preview forward; the game skips them.

Parts:
  Body, Tummy, BodyLine   purple body, pale tummy, keyline
  EyeBumps, Eyes, Pupils, EyeLine   purple bumps, whites, black pupils, keyline
  Mouth                   black mouth line
  FrontLegs, FrontToes, FrontLine   front legs, their toe balls, keyline
  Thighs, ThighLine       back thighs
  Feet, BackToes, FootLine   flat back feet, their toe balls, keyline
  Tongue, TongueLine      pink tongue (hidden at rest)
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

PURPLE = (144, 52, 232, 255)      # 9034e8 (Wylie)
TUMMY = (201, 179, 226, 255)      # c9b3e2 (Wylie)
PINK = (212, 80, 226, 255)        # d450e2 (Wylie)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)

LENGTH = 4.0                 # studs, face to the back of the feet (Wylie)
SIDE_GROUND, SIDE_MID = 525, 380   # side drawing: ground y, x of z 0
FRONT_GROUND, FRONT_MID = 535, 355  # front drawing: ground y, x of the middle
PX = LENGTH / (640 - 125)    # studs per drawing pixel (face 125 to feet 640)
KEYLINE_W = 0.035

# Body: an egg leaning back, long axis from the rear (low) up to the face.
BODY_CENTRE = (375, 300)     # side px
BODY_RADII = (290, 200, 172)  # px: along the lean, across it, sideways
BODY_LEAN = 31.5             # degrees the face end is raised
EGG = 0.16                   # the face end narrows sideways by this share (front view)
TUMMY_OVAL = (128, 392, 140)  # front px: half width, middle y, half height
TUMMY_BACK = 440             # side px x where the tummy stops under the belly
# Eyes (Wylie: skew towards the sketch, so a bit bigger and bulgier than the colour drawings)
EYE = (110, 130, 225)        # front px out from the middle, front px y, side px x
EYE_R = 52                   # white
BUMP_R = 64                  # purple bump round it
PUPIL = (0.32, 0.62)         # pupil half width and height, share of EYE_R
MOUTH = [(265, 262), (272, 215), (300, 178), (355, 162), (410, 178), (438, 215), (445, 262)]   # front px
# Front leg: (front px x, side px y, side px x) for shoulder, elbow, wrist.
FRONT_LEG = [(200, 250, 300), (130, 372, 290), (175, 480, 218)]
LEG_R = 26
TOE_R = 25
FRONT_TOES = [(235, 178), (185, 200), (135, 178)]   # (front px x, side px x)
THIGH = (210, 380, 500, (70, 90, 135))   # front px x, side px y, side px x, radii (side, up, along)
FOOT = (200, 492, 490, (58, 32, 150))    # the same for the flat foot
BACK_TOES = [(250, 322), (195, 312), (140, 322)]
TONGUE = [(0.3, -0.05), (-0.2, -0.08), (-0.7, -0.22), (-1.2, -0.3), (-1.6, -0.24), (-1.85, -0.1)]   # (forward, up) studs from the mouth
TONGUE_W = [0.1, 0.12, 0.15, 0.17, 0.18, 0.17]   # half width across
TONGUE_FLAT = 0.6            # half height, share of the half width
TONGUE_BLOB = 0.27           # round tip (from the sketch), studs

# Motion
HOPS = 3
HOP_SECONDS = 0.45
SIT_SECONDS = 2.0
TONGUE_AT, TONGUE_OUT, TONGUE_HOLD, TONGUE_IN = 0.5, 0.1, 0.25, 0.15   # seconds into the sit
HOP_HIGH, HOP_FORWARD = 1.0, 3.0
LEAPS, LEAP_SECONDS = 2, 0.7
LEAP_HIGH, LEAP_FORWARD = 3.0, 8.0
# The leaping pose (side-leap drawing): body levels out, front legs reach
# forward, thighs swing back and the feet stretch down.
POSE = {"tilt": -22, "front": 40, "thigh": -30, "foot": -95}
CROUCH, CROUCH_LEAN = 0.92, 6   # take off: squash to this height, face up this many degrees
LITTLE = 0.6                 # a little hop stretches this share of the full pose


def side(x, y, sideways=0.0):
    """Side drawing px (x, y) to model space; sideways in studs."""
    return np.array([sideways, (SIDE_GROUND - y) * PX, (x - SIDE_MID) * PX])


def body():
    a, b, c = (r * PX for r in BODY_RADII)
    m = kit.ellipsoid((0, 0, 0), (c, b, a), rings=48, segments=72)
    v = m.vertices
    # Egg: narrower towards the face end (-z before the lean).
    v[:, 0] *= 1 - EGG * (-v[:, 2] / a)
    m.vertices = v
    m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(BODY_LEAN), (1, 0, 0)))
    m.apply_translation(side(*BODY_CENTRE))
    return m


def split_tummy(m):
    """The tummy is the part of the body inside an oval tube running front
    to back (the oval seen in the front drawing), cut off at TUMMY_BACK so it
    reaches under the belly to the thighs (side drawing). Cut with booleans,
    so its edge is smooth."""
    hw, my, hh = TUMMY_OVAL
    front, back = -6.0, (TUMMY_BACK - SIDE_MID) * PX
    tube = trimesh.creation.cylinder(radius=1.0, height=back - front, sections=96)
    tube.apply_scale((hw * PX, hh * PX, 1))
    tube.apply_translation((0, (FRONT_GROUND - my) * PX, (front + back) / 2))
    return m.difference(tube, engine="manifold"), m.intersection(tube, engine="manifold")


def eyes():
    out, fy, sx = EYE
    bumps, whites, pupils = [], [], []
    for s in (1, -1):
        c = side(sx, SIDE_GROUND - (FRONT_GROUND - fy), s * out * PX)
        bumps.append(kit.ellipsoid(c + (-s * 0.04, -0.04, 0.1), (BUMP_R * PX,) * 3, rings=16, segments=24))
        # Out and forward of the bump, so the white shows from the side too.
        w = c + np.array([s * 0.1, 0.04, -0.2])
        r = EYE_R * PX
        whites.append(kit.ellipsoid(w, (r,) * 3, rings=16, segments=24))
        pupils.append(kit.ellipsoid(w + (0, 0.02, -r * 0.86), (r * PUPIL[0], r * PUPIL[1], r * 0.25),
                                    rings=10, segments=16))
    return bumps, whites, pupils


def inside_body(p):
    """Below 0 inside the body egg, above 0 outside (the same shape as body())."""
    a, b, c = (r * PX for r in BODY_RADII)
    q = np.asarray(p, float) - side(*BODY_CENTRE)
    t = math.radians(-BODY_LEAN)
    y, z = q[1] * math.cos(t) - q[2] * math.sin(t), q[1] * math.sin(t) + q[2] * math.cos(t)
    x = q[0] / (1 - EGG * (-z / a))
    return (x / c) ** 2 + (y / b) ** 2 + (z / a) ** 2 - 1


def on_surface(x, y, lift):
    """Front-most point of the body at (x, y), looking along +z."""
    lo, hi = -6.0, side(*BODY_CENTRE)[2]
    for _ in range(40):
        mid = (lo + hi) / 2
        if inside_body((x, y, mid)) > 0:
            lo = mid
        else:
            hi = mid
    return np.array([x, y, hi - lift])


def mouth():
    pts = smooth([(-(x - FRONT_MID) * PX, (FRONT_GROUND - y) * PX) for x, y in MOUTH], 3)
    pts = [on_surface(x, y, 0.01) for x, y in pts]
    return kit.sweep(pts, [0.03] * len(pts), [0.03] * len(pts), sections=8, up=(0, 0, -1))


def smooth(points, rounds=3):
    pts = [np.asarray(p, float) for p in points]
    for _ in range(rounds):
        q = [pts[0]]
        for a, c in zip(pts[:-1], pts[1:]):
            q += [0.75 * a + 0.25 * c, 0.25 * a + 0.75 * c]
        pts = q + [pts[-1]]
    return pts


def ball(c, r):
    return kit.ellipsoid(c, (r, r, r), rings=10, segments=16)


def front_legs():
    legs, toes = [], []
    for s in (1, -1):
        pts = smooth([side(sx, sy, s * (FRONT_MID - fx) * PX) for fx, sy, sx in FRONT_LEG], 2)
        legs.append(kit.sweep(pts, [LEG_R * PX] * len(pts), [LEG_R * PX] * len(pts), sections=12))
        legs.append(ball(pts[-1], LEG_R * PX))          # round wrist
        for fx, sx in FRONT_TOES:
            toes.append(ball(side(sx, SIDE_GROUND - TOE_R, s * (FRONT_MID - fx) * PX), TOE_R * PX))
    return legs, toes


def back_legs():
    thighs, feet, toes = [], [], []
    tx, ty, tz, tr = THIGH
    fx, fy, fz, fr = FOOT
    for s in (1, -1):
        thighs.append(kit.ellipsoid(side(tz, ty, s * tx * PX), tuple(r * PX for r in tr), rings=16, segments=24))
        feet.append(kit.ellipsoid(side(fz, fy, s * fx * PX), tuple(r * PX for r in fr), rings=12, segments=24))
        for bx, sx in BACK_TOES:
            toes.append(ball(side(sx, SIDE_GROUND - TOE_R, s * (FRONT_MID - bx) * PX), TOE_R * PX))
    return thighs, feet, toes


def tongue():
    """Comes out at the top of the mouth arch, forward and a little down,
    the round blob tip rising (tongue drawing and sketch)."""
    root = on_surface(0, (FRONT_GROUND - MOUTH[3][1]) * PX, 0)
    pts = smooth([root + (0, dy, dz) for dz, dy in TONGUE], 2)
    w = np.interp(np.linspace(0, 1, len(pts)), np.linspace(0, 1, len(TONGUE_W)), TONGUE_W)
    t = kit.sweep(pts, list(w), list(w * TONGUE_FLAT), sections=12)
    tip = kit.ellipsoid(pts[-1] + (0, 0.04, -0.08), (TONGUE_BLOB, TONGUE_BLOB * 0.8, TONGUE_BLOB), rings=12, segments=18)
    return [t, tip], root


def build():
    cat = kit.trimesh.util.concatenate
    line = lambda ms: cat([kit.outline_shell(m, KEYLINE_W) for m in ms])
    b = body()
    body_skin, tummy = split_tummy(b)
    bumps, whites, pupils = eyes()
    legs, ftoes = front_legs()
    thighs, feet, btoes = back_legs()
    tongue_parts, mouth_at = tongue()
    parts = {
        "Body": body_skin, "Tummy": tummy, "BodyLine": line([b]),
        "EyeBumps": cat(bumps), "Eyes": cat(whites), "Pupils": cat(pupils), "EyeLine": line(bumps + whites),
        "Mouth": mouth(),
        "FrontLegs": cat(legs), "FrontToes": cat(ftoes), "FrontLine": line(legs + ftoes),
        "Thighs": cat(thighs), "ThighLine": line(thighs),
        "Feet": cat(feet), "BackToes": cat(btoes), "FootLine": line(feet + btoes),
        "Tongue": cat(tongue_parts), "TongueLine": line(tongue_parts),
    }
    colours = {"Body": PURPLE, "Tummy": TUMMY, "BodyLine": BLACK, "EyeBumps": PURPLE, "Eyes": WHITE,
               "Pupils": BLACK, "EyeLine": BLACK, "Mouth": BLACK, "FrontLegs": PURPLE, "FrontToes": PURPLE,
               "FrontLine": BLACK, "Thighs": PURPLE, "ThighLine": BLACK, "Feet": PURPLE, "BackToes": PURPLE,
               "FootLine": BLACK, "Tongue": PINK, "TongueLine": BLACK}
    toad = [n for n in parts]
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)

    # Hinges
    centre = side(*BODY_CENTRE)
    shoulder = side(FRONT_LEG[0][2], FRONT_LEG[0][1])
    hip = side(THIGH[2] - THIGH[3][2] * 0.5, THIGH[1])
    knee = side(FOOT[2] + FOOT[3][2] * 0.8, FOOT[1])

    foot_length = (FOOT[2] + FOOT[3][2] * 0.8 - BACK_TOES[0][1]) * PX

    def hop_keys(spans, total, height, share, forward=None):
        """Keys for each mover over hops at (start, length) seconds within
        `total`, every hop the same shape. Returns {mover: keys}."""
        names = ["body", "front", "thigh", "foot", "travel"]
        keys = {n: [] for n in names}
        rest = {"body": ([0, 0, 0], [1, 1, 1], 0), "front": ([0, 0, 0], [1, 1, 1], 0),
                "thigh": ([0, 0, 0], [1, 1, 1], 0), "foot": ([0, 0, 0], [1, 1, 1], 0), "travel": ([0, 0, 0], [1, 1, 1], 0)}

        def add(t, n, o, s, turn):
            key = [q(t / total), r3(o), r3(s), round(turn, 2)]
            if keys[n] and keys[n][-1][0] == key[0]:   # two keys at one time break the easing
                keys[n][-1] = key
            else:
                keys[n].append(key)

        for n in names:
            add(0, n, *rest[n])
        moved = 0.0
        for start, length in spans:
            # (share of the hop, crouch/stretch, height share, forward share)
            for f, pose, h in [(0.0, 0, 0), (0.18, -0.25, 0), (0.5, 1, 1), (0.82, 0.3, 0), (1.0, 0, 0)]:
                t = start + f * length
                crouch = pose < 0
                squash = CROUCH if crouch else 1
                lean = CROUCH_LEAN * share if crouch else POSE["tilt"] * share * pose
                add(t, "body", (0, height * h, 0), (1, squash, 1), lean)
                add(t, "front", (0, 0, 0), (1, 1, 1), POSE["front"] * share * max(pose, -0.3 if f > 0.6 else 0))
                add(t, "thigh", (0, 0, 0), (1, 1, 1), POSE["thigh"] * share * max(pose, 0))
                # The feet stretch down only as far as the hop has lifted the
                # toad, so the toes never go under the ground.
                room = math.degrees(math.asin(min(1, (height * h + knee[1] - TOE_R * PX) / foot_length)))
                add(t, "foot", (0, 0, 0), (1, 1, 1), -min(-POSE["foot"] * share * max(pose, 0), room) if h else 0)
                d = moved + (forward or 0) * (0.5 - 0.5 * math.cos(math.pi * f))
                add(t, "travel", (0, 0, -d), (1, 1, 1), 0)
            moved += forward or 0
        for n in names:
            add(total, n, keys[n][-1][1], keys[n][-1][2], 0)
        return keys

    loop_seconds = HOPS * HOP_SECONDS + SIT_SECONDS
    hops = hop_keys([(i * HOP_SECONDS, HOP_SECONDS) for i in range(HOPS)], loop_seconds, HOP_HIGH, LITTLE, HOP_FORWARD)
    flee_seconds = LEAPS * LEAP_SECONDS
    leaps = hop_keys([(i * LEAP_SECONDS, LEAP_SECONDS) for i in range(LEAPS)], flee_seconds, LEAP_HIGH, 1.0, LEAP_FORWARD)

    front = ["FrontLegs", "FrontToes", "FrontLine"]
    thigh = ["Thighs", "ThighLine", "Feet", "BackToes", "FootLine"]
    foot = ["Feet", "BackToes", "FootLine"]
    tongue_names = ["Tongue", "TongueLine"]
    sit = HOPS * HOP_SECONDS
    t0 = sit + TONGUE_AT
    tiny = [1, 1, 0.05]
    tongue_keys = [[0, [0, 0, 0], tiny, 0, 0], [q(t0 / loop_seconds), [0, 0, 0], tiny, 0, 0],
                   [q((t0 + 0.02) / loop_seconds), [0, 0, 0], tiny, 0, 1],
                   [q((t0 + TONGUE_OUT) / loop_seconds), [0, 0, 0], [1, 1, 1], 0, 1],
                   [q((t0 + TONGUE_OUT + TONGUE_HOLD) / loop_seconds), [0, 0, 0], [1, 1, 1], 0, 1],
                   [q((t0 + TONGUE_OUT + TONGUE_HOLD + TONGUE_IN - 0.02) / loop_seconds), [0, 0, 0], tiny, 0, 1],
                   [q((t0 + TONGUE_OUT + TONGUE_HOLD + TONGUE_IN) / loop_seconds), [0, 0, 0], tiny, 0, 0],
                   [1, [0, 0, 0], tiny, 0, 0]]
    x_axis = [1, 0, 0]
    moving = [
        {"parts": toad, "hinge": [0, 0, 0], "travel": True, "keys": hops["travel"], "stillDuring": ["flee"]},
        {"parts": toad, "hinge": [0, 0, 0], "travel": True, "onEvent": "flee", "keys": leaps["travel"]},
        {"parts": toad, "hinge": r3(centre), "axis": x_axis, "onEvent": "flee", "keys": leaps["body"]},
        {"parts": toad, "hinge": r3(centre), "axis": x_axis, "keys": hops["body"], "stillDuring": ["flee"]},
        {"parts": front, "hinge": r3(shoulder), "axis": x_axis, "onEvent": "flee", "keys": leaps["front"]},
        {"parts": front, "hinge": r3(shoulder), "axis": x_axis, "keys": hops["front"], "stillDuring": ["flee"]},
        {"parts": thigh, "hinge": r3(hip), "axis": x_axis, "onEvent": "flee", "keys": leaps["thigh"]},
        {"parts": thigh, "hinge": r3(hip), "axis": x_axis, "keys": hops["thigh"], "stillDuring": ["flee"]},
        {"parts": foot, "hinge": r3(knee), "axis": x_axis, "onEvent": "flee", "keys": leaps["foot"]},
        {"parts": foot, "hinge": r3(knee), "axis": x_axis, "keys": hops["foot"], "stillDuring": ["flee"]},
        {"parts": tongue_names, "hinge": r3(mouth_at), "keys": tongue_keys, "hiddenAtRest": True,
         "stillDuring": ["flee"]},
    ]
    # Preview only: a strip of ground the toad hops along.
    ground = kit.trimesh.creation.box(extents=(4.5, 0.04, 30))
    ground.apply_translation((0, -0.02, -9))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    extras = {"previewOnly": ["PreviewGround"], "moving": moving, "loopSeconds": round(loop_seconds, 3),
              "eventSeconds": {"flee": round(flee_seconds, 3)}, "hiddenAtRest": tongue_names,
              "hop": {"count": HOPS, "seconds": HOP_SECONDS, "high": HOP_HIGH, "forward": HOP_FORWARD,
                      "sitSeconds": SIT_SECONDS},
              "leap": {"count": LEAPS, "seconds": LEAP_SECONDS, "high": LEAP_HIGH, "forward": LEAP_FORWARD},
              "motionFrames": 84, "eventFrames": {"flee": 40},
              "motionView": {"azimuth": -70, "elevation": 12, "zoom": 1.9, "aim": [0, 1.4, -4.5]},
              "eventViews": {"flee": {"azimuth": -80, "elevation": 10, "zoom": 3.0, "aim": [0, 2.2, -8]}},
              "looks": {"tongue": {"show": tongue_names}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']} size {part['size']}")
