"""Builds the Toad from Wylie's drawings (models/creatures/art/toad-*.png:
front, front without front legs, side, side leaping, tongue out, and the
pencil sketch): a purple egg body leaning back, a pale purple tummy, two big
eyes on top of the head in purple bumps, a downturned mouth, front legs with
webbed feet, oval back thighs over flat feet with webbed toes, and a pink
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
  FrontLegs, FrontWebs, FrontLine   front legs, their webbed feet, keyline
  Thighs, ThighLine       back thighs
  Feet, BackWebs, FootLine   flat back feet, their webbed toes, keyline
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
EYE_GROW = 1.2               # Wylie v2: eyes and bumps 120%
EYE_R = 52 * EYE_GROW        # white
BUMP_R = 64 * EYE_GROW       # purple bump round it
PUPIL = (0.32, 0.62)         # pupil half width and height, share of EYE_R
# Mouth: a crescent, thick at the top, thin at the rounded ends (Wylie v2).
# Wylie v3: it follows the tummy's top edge (an oval arc round the tummy's
# middle) and is wider, its ends running down and out beside the tummy.
MOUTH_TOP = 174.5            # front px y of the top (as v2)
MOUTH_HALF_W = 155           # front px, half width of the arc's oval (tummy's is 128)
MOUTH_ENDS = 118             # front px each end is out from the middle (v2: 67)
MOUTH_THICK, MOUTH_END = 26, 7   # px: thickness at the top and at the ends
# Front leg: (front px x, side px y, side px x) for shoulder, elbow, wrist.
FRONT_LEG = [(200, 250, 300), (130, 372, 290), (175, 480, 218)]
ARM_LENGTH = 0.75            # Wylie v2: arms 75% as long (shoulder comes down towards the wrist)
ARM_FORWARD = 45             # side px the arm moves forward (Wylie v2)
LEG_R = 26
# Webbed feet (Wylie v2, from the sketch): three round-tipped toes fanned
# out with webbing between them, flat on the ground.
WEB_GROW = 1.5               # Wylie v3: feet 150%
FRONT_WEB = (0.5 * WEB_GROW, 0.13 * WEB_GROW)   # toe length and toe half width, studs
BACK_WEB = (0.65 * WEB_GROW, 0.16 * WEB_GROW)
ARM_FLARE = 1.6              # Wylie v3: the arm widens into the foot instead of a separate ball
WEB_SPREAD = 32              # degrees between toes
WEB_DIP = 0.62               # webbing between toes reaches this share of the toe length
WEB_OUT = 15                 # degrees each foot points outward
WEB_THICK = 0.09
THIGH = (210, 380, 500, (70, 90, 135))   # front px x, side px y, side px x, radii (side, up, along)
FOOT = (200, 492, 490, (58, 32, 150))    # the same for the flat foot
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
# Wylie v2: the thigh turns down (clockwise seen from the left) to stay on
# the foot's top end; how far is worked out in thigh_contact().
POSE = {"tilt": -22, "front": 40, "foot": -95}
CROUCH, CROUCH_LEAN = 0.92, 6   # take off: squash to this height, face up this many degrees
AIR = (0.18, 0.82)           # share of a hop between take off and landing (the game moves it only then)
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


POUT_HALF_W, POUT_HIGH = 46, 54   # front px: half width and height of the pout
POUT_END, POUT_HOLLOW = 13, 16     # px: thickness at its ends, height of the hollow underneath
POUT_BELOW = 32                    # px the pout's bottom sits below the mouth's top


def mouth_outline():
    """The crescent in front px: (x out from the middle, y up from the ground)."""
    hw, my, hh = TUMMY_OVAL
    cy = FRONT_GROUND - my                    # the tummy's middle, px up
    b = cy - (FRONT_GROUND - MOUTH_TOP)       # arc half height (negative: the top is above)
    b = -b
    a = MOUTH_HALF_W
    end = math.asin(MOUTH_ENDS / a)
    n = 48
    ts = np.linspace(-end, end, n)
    outer, inner = [], []
    for t in ts:
        p = np.array([a * math.sin(t), cy + b * math.cos(t)])
        nrm = np.array([math.sin(t) / a, math.cos(t) / b])
        nrm /= np.linalg.norm(nrm)
        th = MOUTH_END + (MOUTH_THICK - MOUTH_END) * math.cos(math.pi / 2 * t / end)
        outer.append(p)
        inner.append(p - nrm * th)
    def cap(o, i):                            # round end from the outer edge to the inner
        c, r = (o + i) / 2, np.linalg.norm(o - i) / 2
        d = (o - c) / r
        q = np.array([-d[1], d[0]])
        return [c + (d * math.cos(u) + q * math.sin(u)) * r for u in np.linspace(0, math.pi, 8)[1:-1]]
    right = cap(outer[-1], inner[-1])
    if np.dot(right[3] - (outer[-1] + inner[-1]) / 2, outer[-1] - outer[-2]) < 0:
        right = cap(inner[-1], outer[-1])[::-1]
    left = cap(inner[0], outer[0])
    if np.dot(left[3] - (outer[0] + inner[0]) / 2, outer[0] - outer[1]) < 0:
        left = cap(outer[0], inner[0])[::-1]
    return [tuple(p) for p in outer + right + inner[::-1] + left]


def mouth():
    from shapely.geometry import Polygon
    poly = Polygon(mouth_outline()).buffer(0)
    pts = list(poly.exterior.coords)[:-1]
    m = kit.flat_shape([(u * PX, v * PX) for u, v in pts], 0.012)
    v, f = trimesh.remesh.subdivide_to_size(m.vertices, m.faces, max_edge=0.06)
    out = np.array([on_surface(-x, y, 0.012 + z) for x, y, z in v])
    m = trimesh.Trimesh(out, f)
    m.fix_normals()
    return m


def pout():
    """Wylie v3b: while the tongue is out the mouth is a small fat crescent
    (a pout) at the front, round the tongue's root."""
    from shapely.geometry import Polygon
    a, b = POUT_HALF_W, POUT_HIGH
    ai, bi = a - POUT_END, POUT_HOLLOW
    outer = [(a * math.cos(t), b * math.sin(t)) for t in np.linspace(0, math.pi, 30)]
    inner = [(ai * math.cos(t), bi * math.sin(t)) for t in np.linspace(math.pi, 0, 30)]
    poly = Polygon(outer + inner).buffer(-POUT_END / 2.2).buffer(POUT_END / 2.2)
    base = FRONT_GROUND - MOUTH_TOP - POUT_BELOW
    m = kit.flat_shape([(u * PX, (base + v) * PX) for u, v in list(poly.exterior.coords)[:-1]], 0.012)
    v, f = trimesh.remesh.subdivide_to_size(m.vertices, m.faces, max_edge=0.07)
    m = trimesh.Trimesh(np.array([on_surface(x, y, 0.014 + z) for x, y, z in v]), f)
    m.fix_normals()
    return m


def smooth(points, rounds=3):
    pts = [np.asarray(p, float) for p in points]
    for _ in range(rounds):
        q = [pts[0]]
        for a, c in zip(pts[:-1], pts[1:]):
            q += [0.75 * a + 0.25 * c, 0.25 * a + 0.75 * c]
        pts = q + [pts[-1]]
    return pts


def web(length, toe_w):
    """Webbed foot outline (u across, v forward from the heel), studs."""
    pts = [(-toe_w * 1.3, -toe_w * 0.6)]
    angles = [-WEB_SPREAD, 0, WEB_SPREAD]
    for k, a in enumerate(angles):
        r = math.radians(a)
        d = np.array([math.sin(r), math.cos(r)])
        n = np.array([d[1], -d[0]])             # to the right of the toe
        tip = d * length
        pts.append(tuple(d * length * 0.75 - n * toe_w * 0.8))
        for t in np.linspace(math.pi, 0, 9):     # round tip, left to right
            pts.append(tuple(tip + (np.cos(t) * n + np.sin(t) * d) * toe_w))
        pts.append(tuple(d * length * 0.75 + n * toe_w * 0.8))
        if k < 2:
            m = math.radians((a + angles[k + 1]) / 2)
            pts.append((math.sin(m) * length * WEB_DIP, math.cos(m) * length * WEB_DIP))
    pts.append((toe_w * 1.3, -toe_w * 0.6))
    return pts


def place_web(outline, heel, s, lift=0.0, ring=None):
    """Lay a web outline flat at heel (x, z), pointing forward and out."""
    m = kit.ring_shape(outline, ring, WEB_THICK + 0.012) if ring else kit.flat_shape(outline, WEB_THICK)
    yaw = math.radians(WEB_OUT) * s
    v = m.vertices
    u, w, h = v[:, 0] * s, v[:, 1], v[:, 2]
    x = heel[0] + u * math.cos(yaw) + w * math.sin(yaw)
    z = heel[2] - (w * math.cos(yaw) - u * math.sin(yaw))
    m = trimesh.Trimesh(np.c_[x, h + WEB_THICK / 2 + 0.005 + lift, z], m.faces)
    m.fix_normals()
    return m


def ball(c, r):
    return kit.ellipsoid(c, (r, r, r), rings=10, segments=16)


def arm_points(s):
    pts = [side(sx - ARM_FORWARD, sy, s * (FRONT_MID - fx) * PX) for fx, sy, sx in FRONT_LEG]
    wrist = pts[-1]
    return [wrist + (p - wrist) * ARM_LENGTH for p in pts]


def front_legs():
    legs, webs, lines = [], [], []
    shape = web(*FRONT_WEB)
    for s in (1, -1):
        arm = arm_points(s)
        wrist = arm[-1]
        # Down from the wrist into the top of the foot, widening as it goes.
        arm.append(np.array([wrist[0], WEB_THICK, wrist[2] - 0.08]))
        pts = smooth(arm, 2)
        r = LEG_R * PX
        widths = [r * (1 + (ARM_FLARE - 1) * max(0, (k - (len(pts) - 7)) / 6)) for k in range(len(pts))]
        legs.append(kit.sweep(pts, widths, widths, sections=12))
        legs.append(ball(pts[0], r))           # round shoulder
        heel = pts[-1] + (0, 0, r * 0.9)
        webs.append(place_web(shape, heel, s))
        lines.append(place_web(shape, heel, s, ring=KEYLINE_W))
    return legs, webs, lines


def back_legs():
    thighs, feet, webs, lines = [], [], [], []
    tx, ty, tz, tr = THIGH
    fx, fy, fz, fr = FOOT
    shape = web(*BACK_WEB)
    for s in (1, -1):
        thighs.append(kit.ellipsoid(side(tz, ty, s * tx * PX), tuple(r * PX for r in tr), rings=16, segments=24))
        feet.append(kit.ellipsoid(side(fz, fy, s * fx * PX), tuple(r * PX for r in fr), rings=12, segments=24))
        # Wylie v3: the toes come out from under the front of the foot, with
        # an instep sloping down from the foot onto them.
        heel = side(fz - fr[2] * 0.6, SIDE_GROUND, s * fx * PX)
        feet.append(kit.ellipsoid(heel + (0, 0.1, -0.3), (BACK_WEB[1] * 2.0, 0.14, 0.42), rings=10, segments=20))
        webs.append(place_web(shape, heel, s))
        lines.append(place_web(shape, heel, s, ring=KEYLINE_W))
    return thighs, feet, webs, lines


def thigh_contact(hip, knee):
    """Degrees the thigh turns down about the hip (rear going down) until
    its surface reaches the top of the foot at the knee."""
    tx, ty, tz, tr = THIGH
    c0 = side(tz, ty)
    radii = np.array(tr[1:]) * PX            # (up, along)
    target = knee + np.array([0, FOOT[3][1] * PX, 0])
    for deg in np.arange(0, 91, 1.0):
        t = math.radians(-deg)               # the inverse turn, into the thigh's rest frame
        q = target - hip
        y, z = q[1] * math.cos(t) - q[2] * math.sin(t), q[1] * math.sin(t) + q[2] * math.cos(t)
        p = np.array([y, z]) + hip[1:] - c0[1:]
        if (p[0] / radii[0]) ** 2 + (p[1] / radii[1]) ** 2 <= 1:
            return deg
    return 90.0


def tongue():
    """Comes out at the top of the mouth arch, forward and a little down,
    the round blob tip rising (tongue drawing and sketch)."""
    root = on_surface(0, (FRONT_GROUND - MOUTH_TOP - MOUTH_THICK / 2) * PX, 0)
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
    legs, fwebs, flines = front_legs()
    thighs, feet, bwebs, blines = back_legs()
    tongue_parts, mouth_at = tongue()
    parts = {
        "Body": body_skin, "Tummy": tummy, "BodyLine": line([b]),
        "EyeBumps": cat(bumps), "Eyes": cat(whites), "Pupils": cat(pupils), "EyeLine": line(bumps + whites),
        "Mouth": mouth(), "Pout": pout(),
        "FrontLegs": cat(legs), "FrontWebs": cat(fwebs), "FrontLine": cat([line(legs)] + flines),
        "Thighs": cat(thighs), "ThighLine": line(thighs),
        "Feet": cat(feet), "BackWebs": cat(bwebs), "FootLine": cat([line(feet)] + blines),
        "Tongue": cat(tongue_parts), "TongueLine": line(tongue_parts),
    }
    colours = {"Body": PURPLE, "Tummy": TUMMY, "BodyLine": BLACK, "EyeBumps": PURPLE, "Eyes": WHITE,
               "Pupils": BLACK, "EyeLine": BLACK, "Mouth": BLACK, "Pout": BLACK, "FrontLegs": PURPLE, "FrontWebs": PURPLE,
               "FrontLine": BLACK, "Thighs": PURPLE, "ThighLine": BLACK, "Feet": PURPLE, "BackWebs": PURPLE,
               "FootLine": BLACK, "Tongue": PINK, "TongueLine": BLACK}
    toad = [n for n in parts]
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)

    # Hinges
    centre = side(*BODY_CENTRE)
    shoulder = arm_points(1)[0] * (0, 1, 1)
    hip = side(THIGH[2] - THIGH[3][2] * 0.5, THIGH[1])
    knee = side(FOOT[2] + FOOT[3][2] * 0.8, FOOT[1])

    foot_length = (FOOT[3][2] * 1.65) * PX + BACK_WEB[0] + BACK_WEB[1]   # knee to the toe tips
    contact = thigh_contact(hip, knee)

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
                # The feet stretch down only as far as the hop has lifted the
                # toad, so the toes never go under the ground.
                room = math.degrees(math.asin(min(1, (height * h + knee[1] - 0.05) / foot_length)))
                down = min(-POSE["foot"] * share * max(pose, 0), room) if h else 0
                add(t, "foot", (0, 0, 0), (1, 1, 1), -down)
                # The thigh follows the foot down, staying on its top end.
                add(t, "thigh", (0, 0, 0), (1, 1, 1), contact * min(1, down / 25))
                # Forward only while in the air (Wylie v3: no sliding on the ground).
                air = min(1, max(0, (f - AIR[0]) / (AIR[1] - AIR[0])))
                d = moved + (forward or 0) * air
                add(t, "travel", (0, 0, -d), (1, 1, 1), 0)
            moved += forward or 0
        for n in names:
            add(total, n, keys[n][-1][1], keys[n][-1][2], 0)
        return keys

    loop_seconds = HOPS * HOP_SECONDS + SIT_SECONDS
    hops = hop_keys([(i * HOP_SECONDS, HOP_SECONDS) for i in range(HOPS)], loop_seconds, HOP_HIGH, LITTLE, HOP_FORWARD)
    flee_seconds = LEAPS * LEAP_SECONDS
    leaps = hop_keys([(i * LEAP_SECONDS, LEAP_SECONDS) for i in range(LEAPS)], flee_seconds, LEAP_HIGH, 1.0, LEAP_FORWARD)

    front = ["FrontLegs", "FrontWebs", "FrontLine"]
    thigh = ["Thighs", "ThighLine"]
    foot = ["Feet", "BackWebs", "FootLine"]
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
    # The mouth swaps to the pout while the tongue is out, and back.
    on, off = t0, t0 + TONGUE_OUT + TONGUE_HOLD + TONGUE_IN
    swap = 0.03
    def show(during):
        a, b = (1, 0) if during else (0, 1)
        return [[0, [0, 0, 0], [1, 1, 1], 0, b], [q(on / loop_seconds), [0, 0, 0], [1, 1, 1], 0, b],
                [q((on + swap) / loop_seconds), [0, 0, 0], [1, 1, 1], 0, a],
                [q((off - swap) / loop_seconds), [0, 0, 0], [1, 1, 1], 0, a],
                [q(off / loop_seconds), [0, 0, 0], [1, 1, 1], 0, b], [1, [0, 0, 0], [1, 1, 1], 0, b]]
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
        {"parts": ["Mouth"], "hinge": r3(mouth_at), "keys": show(False), "stillDuring": ["flee"]},
        {"parts": ["Pout"], "hinge": r3(mouth_at), "keys": show(True), "hiddenAtRest": True, "stillDuring": ["flee"]},
        {"parts": tongue_names, "hinge": r3(mouth_at), "keys": tongue_keys, "hiddenAtRest": True,
         "stillDuring": ["flee"]},
    ]
    # Preview only: a strip of ground the toad hops along.
    ground = kit.trimesh.creation.box(extents=(6, 0.04, 60))
    ground.apply_translation((0, -0.02, -20))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    marks = []   # stripes across the ground, so the clips show it moving
    for z in np.arange(-48, 8, 1.0):   # 1 apart, so hop and leap lengths line up with them
        m = kit.trimesh.creation.box(extents=(6, 0.01, 0.12))
        m.apply_translation((0, 0.005, z))
        marks.append(m)
    parts["PreviewMarks"] = kit.trimesh.util.concatenate(marks)
    colours["PreviewMarks"] = (140, 176, 115, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving, "loopSeconds": round(loop_seconds, 3),
              "eventSeconds": {"flee": round(flee_seconds, 3)}, "hiddenAtRest": tongue_names + ["Pout"],
              "air": list(AIR), "hop": {"count": HOPS, "seconds": HOP_SECONDS, "high": HOP_HIGH, "forward": HOP_FORWARD,
                      "sitSeconds": SIT_SECONDS},
              "leap": {"count": LEAPS, "seconds": LEAP_SECONDS, "high": LEAP_HIGH, "forward": LEAP_FORWARD},
              "motionFrames": 84, "eventFrames": {"flee": 40},
              "motionView": {"azimuth": -70, "elevation": 12, "zoom": 1.9, "aim": [0, 1.4, -4.5]},
              "eventViews": {"flee": {"azimuth": -80, "elevation": 10, "zoom": 3.0, "aim": [0, 2.2, -8]}},
              "looks": {"tongue": {"show": tongue_names + ["Pout"], "hide": ["Mouth"]}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']} size {part['size']}")
