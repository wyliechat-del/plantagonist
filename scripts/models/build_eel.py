"""Builds the Eel (Wylie's brief, build 26G, 2026-12-15): body f15a24, fins
and stripe fa951e; bulging white eyes on top of the head with big black
pupils (bigger than the fly's); a long moray mouth that opens and shuts,
with sharp white teeth; an S shaped slither seen from above (Wylie's top
down drawing). Black keyline all round.

Usage (from the repo root):
  python3 scripts/models/build_eel.py models/creatures/Eel.glb

Front is -Z, y 0 is the ground (or the water). The neck, where the body
meets the back of the head, is at z 0; the body runs back along +z. About
LENGTH studs from the snout to the tail tip (Wylie OK'd about 10).

The body bends, so it is made of short pieces (Body1..), each with its
fin strip (Fin1..) and keyline (BodyLine1..); every pose is worked out
here as a curve (the spine) and each piece is placed on it, written as
keys (offset and quaternion turn), as for the snake.

Motion:
  Swim (always): an S wave runs from the head to the tail, swinging wider
  towards the tail; the side fins paddle; the mouth opens and shuts on
  its own clock (JAW_SECONDS).
  "onEvent": "flee" (FLEE_SECONDS, Wylie): it leaps up in an arch, the
  body following the head over the hump, then swims off faster with a
  quicker, tighter S. The game moves the eel straight away from the plant
  at LEAP_SPEED during the leap and SWIM_SPEED after; the poses here are
  drawn in the eel's own moving place, so they match. A "travel" mover
  moves the preview the same way (the game skips it).

Parts:
  Head        orange head (upper jaw), HeadLine its keyline
  Jaw         lower jaw (opens), JawLine its keyline
  Mouth       dark inside of the mouth
  Teeth       upper teeth (white), JawTeeth lower teeth
  Eyes        white eyes, Pupils black, EyeLine keylines
  FinR, FinL  side fins (fa951e), FinLineR/L keylines
  Body1..N, Fin1..N, BodyLine1..N   body pieces, neck to tail
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

ORANGE = (241, 90, 36, 255)     # f15a24 body (Wylie)
YELLOW = (250, 149, 30, 255)    # fa951e fins and stripe (Wylie)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
MOUTH = (90, 20, 20, 255)
KEYLINE_W = 0.04

LENGTH = 10.0
HEAD_LENGTH = 1.5               # snout tip at z -HEAD_LENGTH
BODY_LENGTH = LENGTH - HEAD_LENGTH
PIECES = 22
PIECE = BODY_LENGTH / PIECES
R_NECK, R_MAX, R_TAIL = 0.48, 0.55, 0.07   # body radius at the neck, widest, tail tip
R_MAX_AT = 0.15                  # share of the body where it is widest
FIN_H = 0.22 * 1.5              # back fin height at the front, tapering to the tail (v2: 150%)
FIN_FRONT = -0.4                # v2: a triangle rises from the head here to the fin's start
FIN_THICK = 0.05

# Head: (z, half width, half height, centre height) from snout to neck.
HEAD = [(-1.5, 0.09, 0.09, 0.38), (-1.38, 0.23, 0.19, 0.4), (-1.1, 0.37, 0.3, 0.44), (-0.7, 0.52, 0.42, 0.48),
        (-0.3, 0.58, 0.49, 0.5), (0.0, 0.53, 0.48, 0.48), (0.15, R_NECK, R_NECK, R_NECK)]
MOUTH_BACK = -0.3               # the mouth runs from the snout back to here
MOUTH_Y = (0.33, 0.37)           # mouth line height at its back and at the snout
JAW_OPEN = 28                   # degrees the jaw opens
TEETH = 6                       # teeth along each side of each jaw
EYE = (0.27, 0.9, -0.7)       # right eye (x mirrored)
EYE_R = 0.27
PUPIL_R = 0.15                 # Wylie: bigger than the fly's (fly 0.1 on 0.27)
PUPIL_LOOK = (0.25, 0.2, -1.0)   # v2: looking a little up
SIDE_FIN = [(0.0, 0.0), (0.19, -0.29), (0.67, -0.42), (0.99, -0.29), (1.06, 0.03), (0.8, 0.19), (0.32, 0.16)]
SIDE_FIN_AT = (0.42, 0.34, 0.45)   # right fin root (x mirrored)
FIN_PADDLE = 18                 # degrees the side fins paddle

# Swim: a wave of WAVES bends along the body, amplitude from AMP_NECK to
# AMP_TAIL (studs), one wave length passing every LOOP_SECONDS.
LOOP_SECONDS = 1.4
WAVES = 1.5
AMP_NECK, AMP_TAIL = 0.12, 0.75
SWIM_KEYS = 28
JAW_SECONDS = 2.0               # the mouth opens and shuts once every this long

# Flee (Wylie: leap up in an arch, then go faster away).
FLEE_SECONDS = 3.0
LEAP_SECONDS = 1.0
LEAP_SPEED = 6.0                # studs a second forward during the leap
SWIM_SPEED = 9.0                # and after it
LEAP_HEIGHT = 2.4               # top of the arch above the ground
LEAP_SPAN = LEAP_SPEED * LEAP_SECONDS   # the arch's length on the ground
FLEE_WAVE = 2.0                 # the S runs this many times faster after the leap
FLEE_AMP = 0.7                  # and swings this share as wide (tighter)
FLEE_KEYS = 75


def radius(s):
    """Body radius at distance s behind the neck."""
    u = s / BODY_LENGTH
    if u < R_MAX_AT:
        return R_NECK + (R_MAX - R_NECK) * u / R_MAX_AT
    f = (u - R_MAX_AT) / (1 - R_MAX_AT)
    return R_TAIL + (R_MAX - R_TAIL) * (1 - f ** 2.2)


def piece(s0, s1, sections=10):
    """A body piece from s0 to s1 along +z (centred on its middle, axis at
    y 0), with rounded ends so the joins don't show when it bends."""
    r0, r1 = radius(s0), radius(s1)
    h = (s1 - s0) / 2
    zs, rs = [], []
    for i in range(5):        # front cap
        a = math.pi / 2 * (1 - i / 4)
        zs.append(-h - r0 * 0.8 * math.sin(a))
        rs.append(max(r0 * math.cos(a), 0.004))
    for i in range(1, 4):
        f = i / 4
        zs.append(-h + 2 * h * f)
        rs.append(r0 + (r1 - r0) * f)
    for i in range(5):        # back cap
        a = math.pi / 2 * i / 4
        zs.append(h + r1 * 0.8 * math.sin(a))
        rs.append(max(r1 * math.cos(a), 0.004))
    pts = np.c_[np.zeros(len(zs)), np.zeros(len(zs)), zs]
    return kit.sweep(pts, rs, rs, sections=sections)


def back_fin(s0, s1):
    """The fa951e fin strip along the top of a piece (a thin slab)."""
    h = (s1 - s0) / 2
    r0, r1 = radius(s0), radius(s1)
    f0 = FIN_H * (1 - s0 / BODY_LENGTH) + 0.04
    f1 = FIN_H * (1 - s1 / BODY_LENGTH) + 0.04
    outline = [(-h - 0.1, r0 * 0.7), (h + 0.1, r1 * 0.7), (h + 0.1, r1 + f1), (-h - 0.1, r0 + f0)]
    m = kit.flat_shape(outline, FIN_THICK)       # in x (here z) and y, thickness along z
    m.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (0, 1, 0)))  # thickness along x
    v = m.vertices.copy()
    v[:, 2] = -v[:, 2]
    m.vertices = v
    m.fix_normals()
    return m


def fin_front():
    """v2 (Wylie): a triangle from the back of the head up to the front of
    the back fin, so the fin doesn't start with a straight edge."""
    top_head = float(np.interp(FIN_FRONT, [p[0] for p in HEAD], [p[3] + p[2] for p in HEAD]))
    top_fin = 2 * R_NECK + FIN_H + 0.04
    # v3 (Wylie): reaches the fin's full height before the fin starts.
    outline = [(FIN_FRONT, top_head - 0.08), (0.15, R_NECK * 1.7), (0.15, top_fin), (-0.08, top_fin)]
    m = kit.flat_shape(outline, FIN_THICK)
    m.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (0, 1, 0)))
    v = m.vertices.copy()
    v[:, 2] = -v[:, 2]
    m.vertices = v
    m.fix_normals()
    return m


def head_mesh():
    pts = [(0, y, z) for z, _, _, y in HEAD]
    m = kit.sweep(pts, [w for _, w, _, _ in HEAD], [hh for _, _, hh, _ in HEAD], sections=20)
    return m


def mouth_y(z):
    f = np.clip((z - HEAD[0][0]) / (MOUTH_BACK - HEAD[0][0]), 0, 1)
    return MOUTH_Y[1] + (MOUTH_Y[0] - MOUTH_Y[1]) * f


def split_head(m):
    """Cut the head along the mouth line: the upper part (and everything
    behind the mouth) is the head, the part under the mouth the jaw."""
    import manifold3d as mf
    # A cutter under the mouth line, open at the front, closed at MOUTH_BACK.
    zs = np.linspace(HEAD[0][0] - 0.3, MOUTH_BACK, 12)
    top = [(z, mouth_y(min(z, MOUTH_BACK))) for z in zs]
    poly = [(z, y) for z, y in top] + [(MOUTH_BACK, -1.0), (HEAD[0][0] - 0.3, -1.0)]
    cutter = kit.flat_shape(poly, 2.0)          # x = z, y = y, thickness along z -> turn
    cutter.apply_transform(trimesh.transformations.rotation_matrix(-math.pi / 2, (0, 1, 0)))
    v = cutter.vertices.copy()
    cutter.vertices = v
    cutter.fix_normals()

    def to_mf(t):
        return mf.Manifold(mf.Mesh(vert_properties=np.asarray(t.vertices, np.float32),
                                   tri_verts=np.asarray(t.faces, np.uint32)))

    def back(x):
        o = x.to_mesh()
        return trimesh.Trimesh(np.asarray(o.vert_properties)[:, :3], np.asarray(o.tri_verts), process=True)
    a, c = to_mf(m), to_mf(cutter)
    return back(a - c), back(a ^ c)


def teeth(upper, side):
    out = []
    for k in range(TEETH):
        z = HEAD[0][0] + 0.16 + (MOUTH_BACK - HEAD[0][0] - 0.3) * k / (TEETH - 1)
        w = np.interp(z, [p[0] for p in HEAD], [p[1] for p in HEAD]) * 0.86
        y = mouth_y(z)
        size = 0.1 if k < 2 else 0.08
        tip = np.array([0, -1 if upper else 1, 0.0])
        cone = trimesh.creation.cone(radius=size * 0.45, height=size * 1.6, sections=5,
                                     transform=trimesh.geometry.align_vectors((0, 0, 1), tip))
        cone.apply_translation((side * w, y + (0.02 if upper else -0.02), z))
        out.append(cone)
    return out


def eye(side):
    c = np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, (EYE_R, EYE_R, EYE_R), rings=10, segments=14)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.03), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), -look))
    pupil.apply_translation(c + look * EYE_R * 0.97)
    return ball, pupil


def side_fin(side):
    from shapely.geometry import Polygon
    poly = Polygon(SIDE_FIN).buffer(0.04, resolution=4)
    m = kit.flat_shape(list(poly.exterior.coords)[:-1], 0.05)   # in x (out) and y (back)
    # Lay it nearly flat: x out, the drawing's y along +z, tilted down a little.
    m.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))
    m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(-15), (0, 0, 1)))
    if side < 0:
        m = kit.mirror_x(m)
    m.apply_translation(np.array(SIDE_FIN_AT) * (side, 1, 1))
    return m


class Curve:
    """A 3D polyline measured by distance along it (s), with a frame at
    each point: tangent (head to tail) and up."""

    def __init__(self, pts):
        p = np.asarray(pts, float)
        seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
        keep = np.r_[True, seg > 1e-9]
        p = p[keep]
        self.p = p
        self.s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        t = np.gradient(p, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        self.t = t
        u = np.tile([0.0, 1.0, 0.0], (len(t), 1))
        u -= (u * t).sum(1, keepdims=True) * t
        u /= np.linalg.norm(u, axis=1, keepdims=True)
        self.u = u

    def at(self, s):
        if s >= self.s[-1]:
            return self.p[-1] + self.t[-1] * (s - self.s[-1]), self.t[-1], self.u[-1]
        i = int(np.clip(np.searchsorted(self.s, s) - 1, 0, len(self.s) - 2))
        f = (s - self.s[i]) / (self.s[i + 1] - self.s[i])
        p = self.p[i] + (self.p[i + 1] - self.p[i]) * f
        t = self.t[i] + (self.t[i + 1] - self.t[i]) * f
        t /= np.linalg.norm(t)
        u = self.u[i] + (self.u[i + 1] - self.u[i]) * f
        u -= np.dot(u, t) * t
        u /= np.linalg.norm(u)
        return p, t, u


def wave_x(s, phase, amp_share=1.0):
    """Side to side swing at distance s behind the neck (negative s is the
    head, which swings like the neck)."""
    lam = BODY_LENGTH / WAVES
    a = (AMP_NECK + (AMP_TAIL - AMP_NECK) * max(s, 0) / BODY_LENGTH) * amp_share
    return a * math.sin(2 * math.pi * (max(s, 0) / lam - phase))


def swim_curve(phase, amp_share=1.0, path=None):
    """The spine from the neck back: S wave on the ground (or on `path`,
    which gives (y, z) for distance s along it)."""
    pts = []
    samples = np.linspace(-0.6, BODY_LENGTH + 0.5, 241)
    for s in samples:
        x = wave_x(s, phase, amp_share)
        y, z = path(s) if path else (R_NECK, s)
        pts.append((x, y, z))
    c = Curve(pts)
    # Measure from the neck: the curve's distance at the sample s = 0.
    return c, float(c.s[int(np.argmin(np.abs(samples)))])


def leap_path(head_z):
    """The ground path with the arch, in the eel's moving place, for the
    head at `head_z` along it (world forward distance, from where the leap
    started, as a negative z). Returns s -> (y, z): the point s behind the
    head (along the path)."""
    zs = np.linspace(-LEAP_SPAN - 40, 40, 4000)
    ys = np.where((zs <= 0) & (zs >= -LEAP_SPAN), LEAP_HEIGHT * np.sin(math.pi * -zs / LEAP_SPAN) ** 2, 0) + R_NECK
    seg = np.hypot(np.diff(zs), np.diff(ys))
    arc = np.r_[0, np.cumsum(seg)]          # from the front end
    a_head = np.interp(head_z, zs, arc)

    def at(s):
        a = a_head + s
        return float(np.interp(a, arc, ys)), float(np.interp(a, arc, zs))
    return at


def flee_state(t):
    """Head's world forward distance (positive) and the swim phase/amp at
    flee time t (seconds)."""
    if t <= LEAP_SECONDS:
        d = LEAP_SPEED * t
    else:
        d = LEAP_SPAN + SWIM_SPEED * (t - LEAP_SECONDS)
    return d


def pose_keys(curve, shift, groups, offset=(0, 0, 0)):
    out = []
    for s, hinge in groups:
        p, t, u = curve.at(shift + s)
        side = np.cross(u, t)
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2] = side, u, t
        qw, qx, qy, qz = trimesh.transformations.quaternion_from_matrix(m)
        off = p - np.asarray(hinge) + offset
        out.append(([round(float(v), 4) for v in off], [round(float(v), 5) for v in (qx, qy, qz, qw)]))
    return out


def r3(v):
    return [round(float(x), 3) for x in v]


def build():
    cat = kit.trimesh.util.concatenate
    parts, colours = {}, {}
    hd = head_mesh()
    upper, jaw = split_head(hd)
    inside = kit.ellipsoid((0, mouth_y(-0.9) - 0.02, -0.85), (0.36, 0.1, 0.55), rings=6, segments=12)
    balls, pupils = zip(*(eye(s) for s in (1, -1)))
    seam = []
    for side in (1, -1):
        zs = np.linspace(HEAD[0][0] + 0.05, MOUTH_BACK + 0.05, 14)
        ws = np.interp(zs, [p[0] for p in HEAD], [p[1] for p in HEAD])
        seam.append(kit.tube([(side * w * 0.98, mouth_y(z), z) for z, w in zip(zs, ws)], 0.025, sections=5))
    parts.update(Head=upper, HeadLine=cat([kit.outline_shell(upper, KEYLINE_W)] + seam), Jaw=jaw,
                 JawLine=kit.outline_shell(jaw, KEYLINE_W), Mouth=inside,
                 Teeth=cat(teeth(True, 1) + teeth(True, -1)), JawTeeth=cat(teeth(False, 1) + teeth(False, -1)),
                 Eyes=cat(balls), Pupils=cat(pupils), EyeLine=cat([kit.outline_shell(b, KEYLINE_W) for b in balls]))
    colours.update(Head=ORANGE, HeadLine=BLACK, Jaw=ORANGE, JawLine=BLACK, Mouth=MOUTH, Teeth=WHITE,
                   JawTeeth=WHITE, Eyes=WHITE, Pupils=BLACK, EyeLine=BLACK)
    for side, n in ((1, "R"), (-1, "L")):
        f = side_fin(side)
        parts[f"Fin{n}"], parts[f"FinLine{n}"] = f, kit.outline_shell(f, KEYLINE_W * 0.8)
        colours[f"Fin{n}"], colours[f"FinLine{n}"] = YELLOW, BLACK
    ff = fin_front()
    parts["FinFront"], parts["FinFrontLine"] = ff, kit.outline_shell(ff, KEYLINE_W * 0.6)
    colours["FinFront"], colours["FinFrontLine"] = YELLOW, BLACK
    head_parts = ["FinFront", "FinFrontLine", "Head", "HeadLine", "Jaw", "JawLine", "Mouth", "Teeth", "JawTeeth", "Eyes", "Pupils", "EyeLine",
                  "FinR", "FinLineR", "FinL", "FinLineL"]
    groups = [(head_parts, 0.0, (0, R_NECK, 0))]
    for k in range(PIECES):
        s0, s1 = PIECE * k, PIECE * (k + 1)
        s = (s0 + s1) / 2
        m = piece(s0, s1)
        fin = back_fin(s0, s1)
        m.apply_translation((0, R_NECK, s))
        fin.apply_translation((0, R_NECK, s))
        parts[f"Body{k + 1}"], parts[f"Fin{k + 1}"] = m, fin
        parts[f"BodyLine{k + 1}"] = cat([kit.outline_shell(m, KEYLINE_W), kit.outline_shell(fin, KEYLINE_W * 0.6)])
        colours[f"Body{k + 1}"], colours[f"Fin{k + 1}"], colours[f"BodyLine{k + 1}"] = ORANGE, YELLOW, BLACK
        groups.append(([f"Body{k + 1}", f"Fin{k + 1}", f"BodyLine{k + 1}"], s, (0, R_NECK, s)))
    spine = [(s, hinge) for _, s, hinge in groups]
    everything = list(parts)

    moving = []
    # Preview only: the eel going forward in the flee (the game moves it).
    travel = []
    for i in range(FLEE_KEYS + 1):
        t = FLEE_SECONDS * i / FLEE_KEYS
        travel.append([round(i / FLEE_KEYS, 4), [0, 0, round(-flee_state(t), 4)], [1, 1, 1], 0])
    moving.append({"parts": everything, "hinge": [0, 0, 0], "travel": True, "onEvent": "flee", "linear": True,
                   "keys": travel})
    # Flee poses (outer), in the eel's moving place: the arch is fixed on
    # the ground where the leap started, the eel slides along it.
    flee = [[] for _ in groups]
    for i in range(FLEE_KEYS + 1):
        u = i / FLEE_KEYS
        t = FLEE_SECONDS * u
        d = flee_state(t)
        path = leap_path(-d)
        # The swim wave carries on through the flee; it runs faster and
        # tighter once the head is down.
        after = min(1.0, max(0.0, (t - LEAP_SECONDS * 0.7) / 0.4))
        phase = t / LOOP_SECONDS + after * (FLEE_WAVE - 1) * (t - LEAP_SECONDS * 0.7) / LOOP_SECONDS
        amp = 1 - after * (1 - FLEE_AMP)
        if i == 0 or i == FLEE_KEYS:
            rest = [([0, 0, 0], [0, 0, 0, 1])] * len(groups)
            poses = rest
        else:
            c, shift = swim_curve(phase, amp, lambda s: (lambda y, z: (y, z + d))(*path(s)))
            poses = pose_keys(c, shift, spine)
        for g, (off, q) in enumerate(poses):
            flee[g].append([round(u, 4), off, [1, 1, 1], q])
    # Ease in and out of the swim pose at the ends: the first and last keys
    # are rest (the swim mover is still during the flee).
    for g, (names, s, hinge) in enumerate(groups):
        moving.append({"parts": names, "hinge": r3(hinge), "keys": flee[g], "linear": True, "onEvent": "flee"})
    # Swim (inner, still during the flee).
    swim = [[] for _ in groups]
    for i in range(SWIM_KEYS + 1):
        u = i / SWIM_KEYS
        c, shift = swim_curve(u)
        for g, (off, q) in enumerate(pose_keys(c, shift, spine)):
            swim[g].append([round(u, 4), off, [1, 1, 1], q])
    for g, (names, s, hinge) in enumerate(groups):
        moving.append({"parts": names, "hinge": r3(hinge), "keys": swim[g], "linear": True,
                       "stillDuring": ["flee"]})
    # Jaw: opens and shuts once every JAW_SECONDS (its own clock).
    hinge = (0, MOUTH_Y[0], MOUTH_BACK)
    moving.append({"parts": ["Jaw", "JawLine", "JawTeeth"], "hinge": r3(hinge), "axis": [1, 0, 0],
                   "seconds": JAW_SECONDS,
                   "keys": [[0, [0, 0, 0], [1, 1, 1], 0], [0.3, [0, 0, 0], [1, 1, 1], 0],
                            [0.5, [0, 0, 0], [1, 1, 1], -JAW_OPEN], [0.7, [0, 0, 0], [1, 1, 1], -JAW_OPEN],
                            [0.85, [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]})
    # Side fins paddle (twice a swim loop), about the body's length axis.
    for side, n in ((1, "R"), (-1, "L")):
        root = np.array(SIDE_FIN_AT) * (side, 1, 1)
        keys = [[round(i / 12, 4), [0, 0, 0], [1, 1, 1], round(side * FIN_PADDLE * math.sin(4 * math.pi * i / 12), 3)]
                for i in range(13)]
        moving.append({"parts": [f"Fin{n}", f"FinLine{n}"], "hinge": r3(root), "axis": [0, 0, 1], "keys": keys})

    # Preview ground with stripes 1 stud apart.
    ground = trimesh.creation.box(extents=(8, 0.04, 60))
    ground.apply_translation((0, -0.02, -20))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (120, 170, 200, 255)
    marks = []
    for z in np.arange(-48, 9, 1.0):
        m = trimesh.creation.box(extents=(8, 0.01, 0.08))
        m.apply_translation((0, 0.005, z))
        marks.append(m)
    parts["PreviewMarks"] = cat(marks)
    colours["PreviewMarks"] = (100, 150, 182, 255)
    extras = {"previewOnly": ["PreviewGround", "PreviewMarks"], "moving": moving, "loopSeconds": LOOP_SECONDS,
              "eventSeconds": {"flee": FLEE_SECONDS}, "alwaysRealTime": True,
              "motionFrames": round(LOOP_SECONDS / 0.04), "eventFrames": {"flee": round(FLEE_SECONDS / 0.04)},
              "motionView": {"azimuth": -40, "elevation": 55, "zoom": 1.0},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 12, "zoom": 1.2}},
              "previewViews": {"three-quarter": {"azimuth": -35, "elevation": 22},
                               "top": {"azimuth": 0, "elevation": 89}},
              "flee": {"leapSeconds": LEAP_SECONDS, "leapSpeed": LEAP_SPEED, "swimSpeed": SWIM_SPEED}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    big = {n: p["triangles"] for n, p in info["parts"].items() if p["triangles"] > 2000}
    print("big parts:", big)
