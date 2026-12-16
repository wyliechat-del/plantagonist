"""Builds the Centipede (Wylie's brief, build 26K, 2026-12-15). Body
f4bb47, legs and antennae 5b4112, mandibles 8e351a, black keyline round
the head and each body plate. No eyes for now (Wylie: may change later).

Usage (from the repo root):
  python3 scripts/models/build_centipede.py models/creatures/Centipede.glb

Front is -Z, y 0 is the ground. A Small creature: about 5.6 studs from the
front of the head to the back of the last plate, plus the long last legs
trailing behind and the antennae in front.

The body is SEGMENTS plates behind a head. Every pose is worked out here
(the spine as a curve, each plate on it, each leg on its plate, each
antenna piece on the one before it) and written as keys
[time, offset, scale, quaternion x y z w] for every moving group, like the
snake. Groups: the head (Head, HeadLine, Mandibles, MandibleLine), the
antenna pieces (AntennaR1..5, AntennaL1..5), the plates
(Plate1..N + PlateLine1..N), the walking legs (LegR1..N-1, LegL1..N-1, one
pair per plate but the last) and the last plate's long trailing legs
(TailLegs). Legs and antennae have no keyline (dark brown, and it halves
the number of moving parts).

Motion:
  Walk (always): the leg wave (metachronal): along each side the legs step
  one after another, the wave running from the head to the tail, the two
  sides half a step apart. A planted foot goes back at the walking speed
  so it stays put. The body lies in a slight S that runs back along it as
  it walks (the head leads, the rest follows its path), not the snake's
  slither. The antennae wave gently (a wave out along each one).
  "onEvent": "flee" (FLEE_SECONDS): it runs fast (RUN_SPEED) with a bigger
  S and quicker legs, jumping over a small arch at the start like the eel:
  the head goes up first and the body follows it over (v2, Wylie), each
  plate a little lower, none from half way back (v3). The game turns it
  away from the plant and moves it (the normal dodge after the hop).
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

BODY = (244, 187, 71, 255)       # f4bb47 (Wylie)
LEGS = (91, 65, 18, 255)         # 5b4112 (Wylie): legs and antennae
JAWS = (142, 53, 26, 255)        # 8e351a (Wylie): mandibles
BLACK = (0, 0, 0, 255)
SEAM = (249, 207, 133, 255)      # f9cf85 (Wylie, v2): lighter line between the plates
KEYLINE_W = 0.025
SEAM_W = 0.06                    # the light line is a bit thicker than the black one
SEAM_FACING = 0.55               # outline faces pointing this much along the body are light

# Body (studs). Arc s runs back along the spine from the head's middle.
SEGMENTS = 16
BODY_Y = 0.61                    # height of the spine (v4: 0.5, raised on the longer legs)
HEAD_HALF = (0.3, 0.14, 0.24)
HEAD_ROUND = 0.55                # rounded cube: 1 is an egg, smaller is squarer
PITCH = 0.36                     # plate spacing (v2: 0.32, pulled apart a little)
FIRST = 0.38                     # arc of the first plate's middle
PLATE_HALF = (0.36, 0.15, 0.185)  # widest plate; they overlap a little
PLATE_ROUND = 0.5
LENGTH = FIRST + PITCH * (SEGMENTS - 1)   # arc of the last plate's middle
Z0 = -(LENGTH + PLATE_HALF[2] - HEAD_HALF[2]) / 2   # centres the body on z 0


def plate_width(k):
    """Half width of plate k (1..N): narrower at the head and the tail."""
    u = (k - 1) / (SEGMENTS - 1)
    return PLATE_HALF[0] * (0.82 + 0.18 * min(1, u * 4)) * (1 - 0.3 * max(0, (u - 0.8) / 0.2))


# Legs: one pair on each plate but the last. Hip on the plate's side, knee
# out and up, foot on the ground; angle from straight out (positive
# forward) goes from LEG_ANGLE[0] at the front to LEG_ANGLE[1] at the back.
LEG_REACH = 0.95 * 1.25         # v4 (Wylie): legs 125% longer, so it stands higher
LEG_KNEE = (0.36, 0.27 * 1.25)          # share of the reach out, height above the hip
LEG_ANGLE = (28, -30)
LEG_R = (0.045, 0.035, 0.012)    # radius at hip, knee, foot tip
# The last plate's legs: long, trailing straight back (the drawing).
TAIL_LEG = [(0.16, 0.0, 0.08), (0.38, -0.1, 0.55), (0.5, -0.32, 1.15), (0.55, -0.51, 1.5)]   # v4: down to the raised body's ground
# Mandibles: two hooks under the front of the head, curving in.
JAW = [(0.2, -0.1, -0.1), (0.26, -0.1, -0.3), (0.2, -0.08, -0.45), (0.07, -0.06, -0.5)]
JAW_R = (0.055, 0.05, 0.035, 0.008)
# Antennae: ANT_PIECES pieces each, from the front of the head, curving
# out to the side; (heading out degrees, up degrees) at each piece's start.
ANT_BASE = (0.1, 0.06, -0.18)    # from the head's middle
ANT_PIECES = 5
ANT_PIECE = 0.45
ANT_SHAPE = [(8, 38), (14, 22), (34, 6), (62, -4), (95, -14)]
ANT_R = (0.03, 0.012)
ANT_WAVE = 7                     # degrees each joint turns at most
ANT_LAG = 0.9                    # radians the wave lags at each joint
ANT_SECONDS = 1.4                # one wave (walk loop is 2 waves)

# Walk
WALK_SPEED = 2.0                 # studs a second (Creatures.wanderSpeed)
WAVE_LENGTH = 5.6                # body S wavelength (about the body's length)
WALK_SWAY = 9                    # degrees the spine turns at most (slight S)
LOOP_SECONDS = WAVE_LENGTH / WALK_SPEED   # the S comes round once a loop
STEPS_PER_LOOP = 6               # leg cycles a loop
LEG_LAG = 0.12                   # share of a step each leg is behind the one in front
STANCE = 0.55                    # share of a step a foot is down
LIFT = 0.16
WALK_SAMPLES = 96

# Flee
HOP = 0.7                        # top of the arch above the spine's rest height
JUMP_SHARE = 0.5                 # v3: the jump fades to nothing this far along the body
ARCH_SPAN = 2.4                  # studs of ground the arch covers (head in the air 0.4 s)
FLEE_SECONDS = 2.3               # about Creatures.frightHopSeconds + dodgeSeconds
RUN_FROM = 0.3                   # seconds in when the big S starts to grow
RUN_SPEED = 6.0                  # Creatures.dodgeSpeed
RUN_WAVE = 4.0
RUN_SWAY = 30                    # pronounced S
RUN_STEP = 0.2                   # seconds a leg cycle while running
EASE_IN, EASE_OUT = 0.5, 0.3     # seconds to reach the full run S, to settle
FLEE_SAMPLES = 92


def rounded_cube(centre, half, power, rings=7, segments=12):
    m = trimesh.creation.uv_sphere(radius=1.0, count=[rings, segments])
    v = m.vertices
    m.vertices = np.sign(v) * np.abs(v) ** power * np.array(half) + np.array(centre)
    m.fix_normals()
    return m


def split_outline(m):
    """Black outline round the sides and top, and a light (SEAM) outline on
    the front and back ends, where one plate meets the next (Wylie, v2)."""
    m = m.copy()
    m.merge_vertices()
    ends = np.abs(m.face_normals[:, 2]) > SEAM_FACING
    out = []
    for keep, w in ((~ends, KEYLINE_W), (ends, SEAM_W)):
        part = m.copy()
        part.vertices = part.vertices + part.vertex_normals * w
        part.update_faces(keep)
        part.remove_unreferenced_vertices()
        part.invert()
        out.append(part)
    return out


def taper_tube(pts, radii, sections=6):
    """Smooth tube through pts, radius per point."""
    pts = np.asarray(pts, float)
    # Fill in points so the bends are smooth.
    fine, fr = [], []
    for a, b, ra, rb in zip(pts, pts[1:], radii, radii[1:]):
        for u in np.linspace(0, 1, 2, endpoint=False):
            fine.append(a + (b - a) * u)
            fr.append(ra + (rb - ra) * u)
    fine.append(pts[-1])
    fr.append(radii[-1])
    return kit.sweep(fine, fr, fr, sections=sections)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def rot_axis(axis, a):
    return trimesh.transformations.rotation_matrix(a, axis)[:3, :3]


def mat(R, t):
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = R, t
    return m


def about(R, p):
    """Turn R about point p."""
    p = np.asarray(p, float)
    return mat(R, p - R @ p)


def rest_point(s):
    return np.array([0.0, BODY_Y, Z0 + s])


# ---- Shapes ----

def leg_points(k, side):
    u = (k - 1) / (SEGMENTS - 2)
    ang = math.radians(LEG_ANGLE[0] + (LEG_ANGLE[1] - LEG_ANGLE[0]) * u)
    d = np.array([side * math.cos(ang), 0, -math.sin(ang)])
    s = FIRST + PITCH * (k - 1)
    hip = rest_point(s) + (side * plate_width(k) * 0.8, -0.06, 0)
    knee = hip + d * LEG_REACH * LEG_KNEE[0] + (0, LEG_KNEE[1], 0)
    foot = hip + d * LEG_REACH
    foot[1] = 0.02
    # The tip curls a little back under, like a claw.
    mid = knee + (foot - knee) * 0.75 + d * 0.06
    return hip, [hip, knee, mid, foot]


def antenna_pieces(side):
    """Rest pieces of one antenna in body coordinates: (points, joint).
    The antenna is one smooth curve (its heading turns steadily through
    ANT_SHAPE), cut into ANT_PIECES pieces that bend at their joints."""
    head = rest_point(0)
    p = head + np.array(ANT_BASE) * (side, 1, 1)
    n = 6 * ANT_PIECES
    outs = np.interp(np.linspace(0, len(ANT_SHAPE) - 1, n), range(len(ANT_SHAPE)), [o for o, _ in ANT_SHAPE])
    ups = np.interp(np.linspace(0, len(ANT_SHAPE) - 1, n), range(len(ANT_SHAPE)), [u for _, u in ANT_SHAPE])
    curve = [p.copy()]
    for out, up in zip(outs, ups):
        a, b = math.radians(out), math.radians(up)
        d = np.array([side * math.sin(a) * math.cos(b), math.sin(b), -math.cos(a) * math.cos(b)])
        curve.append(curve[-1] + d * ANT_PIECE * ANT_PIECES / n)
    pieces = []
    for j in range(ANT_PIECES):
        pts = curve[j * 6:(j + 1) * 6 + 1]
        pieces.append((pts, pts[0].copy()))
    return pieces


def build_parts():
    cat = trimesh.util.concatenate
    parts, colours = {}, {}
    head = rounded_cube(rest_point(0), HEAD_HALF, HEAD_ROUND)
    jaws = []
    for side in (1, -1):
        pts = [rest_point(0) + np.array(p) * (side, 1, 1) for p in JAW]
        jaws.append(taper_tube(pts, JAW_R, sections=6))
    parts["Head"], colours["Head"] = head, BODY
    parts["HeadLine"], parts["HeadSeam"] = split_outline(head)
    colours["HeadLine"], colours["HeadSeam"] = BLACK, SEAM
    parts["Mandibles"], colours["Mandibles"] = cat(jaws), JAWS
    parts["MandibleLine"], colours["MandibleLine"] = cat([kit.outline_shell(j, KEYLINE_W) for j in jaws]), BLACK
    groups = [(["Head", "HeadLine", "HeadSeam", "Mandibles", "MandibleLine"], ("spine", 0.0), rest_point(0))]
    for side, n in ((1, "R"), (-1, "L")):
        for j, (pts, joint) in enumerate(antenna_pieces(side)):
            r0 = ANT_R[0] + (ANT_R[1] - ANT_R[0]) * j / ANT_PIECES
            r1 = ANT_R[0] + (ANT_R[1] - ANT_R[0]) * (j + 1) / ANT_PIECES
            m = taper_tube(pts, list(np.linspace(r0, r1, len(pts))), sections=5)
            # a small ball at the joint hides the gap when it bends
            if j:
                m = cat([m, kit.ellipsoid(joint, (r0,) * 3, rings=4, segments=5)])
            name = f"Antenna{n}{j + 1}"
            parts[name], colours[name] = m, LEGS
            groups.append(([name], ("antenna", side, j), joint))
    for k in range(1, SEGMENTS + 1):
        s = FIRST + PITCH * (k - 1)
        half = (plate_width(k), PLATE_HALF[1], PLATE_HALF[2])
        m = rounded_cube(rest_point(s), half, PLATE_ROUND)
        parts[f"Plate{k}"], colours[f"Plate{k}"] = m, BODY
        parts[f"PlateLine{k}"], parts[f"PlateSeam{k}"] = split_outline(m)
        colours[f"PlateLine{k}"], colours[f"PlateSeam{k}"] = BLACK, SEAM
        groups.append(([f"Plate{k}", f"PlateLine{k}", f"PlateSeam{k}"], ("spine", s), rest_point(s)))
        if k < SEGMENTS:
            for side, n in ((1, "R"), (-1, "L")):
                hip, pts = leg_points(k, side)
                m = taper_tube(pts, [LEG_R[0], LEG_R[1], LEG_R[1] * 0.8, LEG_R[2]], sections=4)
                m = cat([m, kit.ellipsoid(pts[1], (LEG_R[1] * 1.15,) * 3, rings=4, segments=6)])
                parts[f"Leg{n}{k}"], colours[f"Leg{n}{k}"] = m, LEGS
                groups.append(([f"Leg{n}{k}"], ("leg", k, side), hip))
        else:
            tails = []
            for side in (1, -1):
                pts = [rest_point(s) + np.array(p) * (side, 1, 1) for p in TAIL_LEG]
                tails.append(taper_tube(pts, [0.045, 0.04, 0.03, 0.012], sections=5))
                tails.append(kit.ellipsoid(pts[1], (0.045,) * 3, rings=4, segments=6))
                tails.append(kit.ellipsoid(pts[2], (0.035,) * 3, rings=4, segments=6))
            parts["TailLegs"], colours["TailLegs"] = cat(tails), LEGS
            groups.append((["TailLegs"], ("spine", s), rest_point(s)))
    return parts, colours, groups


# ---- Poses ----

class Spine:
    """The spine at one moment: turn angle alpha(s) = sway * cos(2 pi (s -
    shift) / wave), laid out from the middle of the body (which stays put),
    with the mean turn taken off so the centipede points straight ahead."""

    def __init__(self, sway_deg, wave, shift, lift=None):
        self.ss = np.linspace(-0.4, LENGTH + 0.4, 400)
        a = math.radians(sway_deg) * np.cos(2 * math.pi * (self.ss - shift) / wave)
        a -= a[(self.ss >= 0) & (self.ss <= LENGTH)].mean()
        ds = self.ss[1] - self.ss[0]
        x = np.concatenate([[0], np.cumsum(np.sin(a[:-1]) * ds)])
        z = np.concatenate([[0], np.cumsum(np.cos(a[:-1]) * ds)])
        mid = np.searchsorted(self.ss, LENGTH / 2)
        self.x, self.z, self.a = x - x[mid], z - z[mid] + Z0 + LENGTH / 2, a
        # lift(s): height of the spine above its rest at arc s (the jump);
        # each piece tips to follow the slope.
        self.h = np.zeros_like(self.ss) if lift is None else np.array([lift(v) for v in self.ss])
        self.pitch = -np.arctan(np.gradient(self.h, ds))

    def frame(self, s):
        """Matrix taking the rest pose round arc s to its place now."""
        x = np.interp(s, self.ss, self.x)
        z = np.interp(s, self.ss, self.z)
        a = np.interp(s, self.ss, self.a)
        h = np.interp(s, self.ss, self.h)
        p = np.interp(s, self.ss, self.pitch)
        return mat(rot_y(a) @ rot_axis((1, 0, 0), p), np.array([x, BODY_Y + h, z])) @ mat(np.eye(3), -rest_point(s))

    def lift_at(self, s):
        return float(np.interp(s, self.ss, self.h))


def leg_turn(phase, sweep, lift_h):
    """Planted (phase < STANCE): from forward to back in a straight line.
    Lifted: swings forward again. Returns (forward share -1..1, lift)."""
    p = phase % 1
    if p < STANCE:
        return 1 - 2 * p / STANCE, 0.0
    f = (p - STANCE) / (1 - STANCE)
    e = f * f * (3 - 2 * f)
    return -1 + 2 * e, lift_h * math.sin(math.pi * f)


def pose(spine, steps, sweep, lift_h, ant_t, ant_amp=1.0, tuck=0.0):
    """tuck: share of a plate's jump height its legs draw up by (in the air)."""
    """Matrix for every group. steps: leg cycles done; sweep: half the
    distance a foot goes back while down."""
    out = []
    head = spine.frame(0.0)
    ant_cache = {}
    for names, kind, hinge in GROUPS:
        if kind[0] == "spine":
            out.append(spine.frame(kind[1]))
        elif kind[0] == "antenna":
            _, side, j = kind
            m = head
            for i in range(j + 1):
                key = (side, i)
                if key not in ant_cache:
                    joint = ANT_JOINTS[key]
                    ang = math.radians(ANT_WAVE * ant_amp) * math.sin(2 * math.pi * ant_t - i * ANT_LAG)
                    up = math.radians(ANT_WAVE * 0.4 * ant_amp) * math.sin(2 * math.pi * ant_t * 0.5 - i * ANT_LAG + 1)
                    R = rot_y(side * ang) @ rot_axis((1, 0, 0), up)
                    ant_cache[key] = about(R, joint)
                m = m @ ant_cache[key]
            out.append(m)
        else:
            _, k, side = kind
            hip = hinge
            # Wave from head to tail: each leg a little behind the one in
            # front; the left side half a step behind the right.
            phase = steps - (k - 1) * LEG_LAG + (0 if side == 1 else 0.5)
            fwd, lift = leg_turn(phase, sweep, lift_h)
            reach = LEG_REACH
            yaw = side * math.asin(max(-0.9, min(0.9, fwd * sweep / reach)))
            up = lift + tuck * spine.lift_at(FIRST + PITCH * (k - 1))
            roll = side * math.atan2(up, reach)
            out.append(spine.frame(FIRST + PITCH * (k - 1)) @ about(rot_y(yaw) @ rot_z(roll), hip))
    return out


def to_key(t, m, hinge):
    R, T = m[:3, :3], m[:3, 3]
    off = R @ hinge + T - hinge
    q = trimesh.transformations.quaternion_from_matrix(mat(R, [0, 0, 0]))   # w x y z
    return [round(t, 4), [round(float(v), 4) for v in off], [1, 1, 1],
            [round(float(v), 5) for v in (q[1], q[2], q[3], q[0])]]


def simplify(keys, tol=0.006):
    if len(keys) <= 2:
        return keys
    out = [keys[0]]
    for i in range(1, len(keys) - 1):
        a, b, c = out[-1], keys[i], keys[i + 1]
        f = (b[0] - a[0]) / (c[0] - a[0])
        va, vb, vc = (np.r_[k[1], k[3]] for k in (a, b, c))
        if np.max(np.abs(va + (vc - va) * f - vb)) > tol:
            out.append(b)
    out.append(keys[-1])
    return out


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def walk_frames():
    frames = []
    sweep = WALK_SPEED * LOOP_SECONDS / STEPS_PER_LOOP * STANCE / 2
    for i in range(WALK_SAMPLES + 1):
        u = i / WALK_SAMPLES
        secs = u * LOOP_SECONDS
        spine = Spine(WALK_SWAY, WAVE_LENGTH, WALK_SPEED * secs)
        frames.append((u, pose(spine, u * STEPS_PER_LOOP, sweep, LIFT, secs / ANT_SECONDS)))
    return frames


def flee_frames():
    """v2 (Wylie): the jump goes like the eel's. An arch stands still on the
    ground just in front of the head; the centipede runs through it, so the
    head goes up first and each plate follows it over the same arch."""
    frames = []
    run_sweep = RUN_SPEED * RUN_STEP * STANCE / 2
    dt = FLEE_SECONDS / FLEE_SAMPLES
    steps = 0.0
    for i in range(FLEE_SAMPLES + 1):
        u = i / FLEE_SAMPLES
        secs = u * FLEE_SECONDS
        if i == 0 or i == FLEE_SAMPLES:
            frames.append((u, pose(Spine(0, RUN_WAVE, 0), 0, 0, 0, 0, 0)))
            continue
        gone = RUN_SPEED * secs              # how far it has run

        def lift(s_, gone=gone):
            g = gone - s_                    # this plate's distance past the head's start
            # v3 (Wylie): each plate jumps a little less than the one in
            # front, down to none from half way along the body.
            fade = max(0.0, 1 - s_ / (LENGTH * JUMP_SHARE))
            return HOP * fade * math.sin(math.pi * g / ARCH_SPAN) if 0 < g < ARCH_SPAN else 0.0

        k = smooth((secs - RUN_FROM) / EASE_IN) * smooth((FLEE_SECONDS - secs) / EASE_OUT)
        steps += dt / RUN_STEP
        spine = Spine(RUN_SWAY * k, RUN_WAVE, gone, lift)
        frames.append((u, pose(spine, steps, run_sweep * k, LIFT * 1.2 * k, secs / ANT_SECONDS * 1.5, 1.4,
                               tuck=0.35)))
    return frames


def build():
    global GROUPS, ANT_JOINTS
    parts, colours, GROUPS = build_parts()
    ANT_JOINTS = {}
    for side in (1, -1):
        for j, (_, joint) in enumerate(antenna_pieces(side)):
            ANT_JOINTS[(side, j)] = joint
    walk = walk_frames()
    flee = flee_frames()
    all_parts = [n for names, _, _ in GROUPS for n in names]
    r3 = lambda v: [round(float(x), 3) for x in v]
    moving = []
    # Preview only: the centipede going forward (the game moves it itself).
    moving.append({"parts": all_parts, "hinge": [0, 0, 0], "travel": True, "linear": True,
                   "stillDuring": ["flee"],
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0],
                            [1, [0, 0, round(-WALK_SPEED * LOOP_SECONDS, 4)], [1, 1, 1], 0]]})
    moving.append({"parts": all_parts, "hinge": [0, 0, 0], "travel": True, "linear": True, "onEvent": "flee",
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0],
                            [1, [0, 0, round(-RUN_SPEED * FLEE_SECONDS, 3)], [1, 1, 1], 0]]})
    for g, (names, kind, hinge) in enumerate(GROUPS):
        keys = simplify([to_key(u, ms[g], hinge) for u, ms in flee])
        moving.append({"parts": names, "hinge": r3(hinge), "keys": keys, "linear": True, "onEvent": "flee"})
    for g, (names, kind, hinge) in enumerate(GROUPS):
        keys = simplify([to_key(u, ms[g], hinge) for u, ms in walk])
        moving.append({"parts": names, "hinge": r3(hinge), "keys": keys, "linear": True,
                       "stillDuring": ["flee"]})
    # Preview only: ground with stripes a quarter of a loop's travel apart.
    cat = trimesh.util.concatenate
    ground = trimesh.creation.box(extents=(40, 0.04, 70))
    ground.apply_translation((0, -0.02, -22))
    parts["PreviewGround"], colours["PreviewGround"] = ground, (130, 160, 95, 255)
    marks = []
    for z in np.arange(-56, 12, WALK_SPEED * LOOP_SECONDS / 8):
        m = trimesh.creation.box(extents=(40, 0.01, 0.05))
        m.apply_translation((0, 0.005, z))
        marks.append(m)
    parts["PreviewMarks"], colours["PreviewMarks"] = cat(marks), (105, 135, 75, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving,
              "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"flee": FLEE_SECONDS},
              "flee": {"hop": HOP, "archSpan": ARCH_SPAN, "runSpeed": RUN_SPEED},
              "motionFrames": round(LOOP_SECONDS / 0.04), "eventFrames": {"flee": round(FLEE_SECONDS / 0.04)},
              "motionView": {"azimuth": -55, "elevation": 35},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 30}},
              "previewViews": {"front": {"azimuth": 0, "elevation": 12},
                               "three-quarter": {"azimuth": -40, "elevation": 28}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    game = sum(p["triangles"] for n, p in info["parts"].items() if not n.startswith("Preview"))
    print("size", info["size"], "triangles (without preview ground)", game, "parts", len(info["parts"]) - 2)
