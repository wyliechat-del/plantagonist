"""Builds the Chameleon (Wylie's brief, build 26N, 2026-12-17). Green
8cc63f with yellow bands and spots, goggle eyes (skin turrets with a white
eyeball and black pupil at the tip), a casque on the head, a tail curled
into a spiral, and big grippy feet: each foot is two fat toe clumps that
wrap round the perch. Black keyline as on the other creatures.

It never moves off its perch.

Usage (from the repo root):
  python3 scripts/models/build_chameleon.py models/creatures/Chameleon.glb

Front is -Z, y 0 is the top of the perch under the feet, about 4 studs
from the snout to the hips, with the tail curl behind.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Normal (always): it rocks side to side (leans about the feet), then
  forward and back (the body shifts along, the legs leaning about their
  ankles), on a loop of LOOP_SECONDS. The feet stay put.
  "onEvent": "flee" (FLEE_SECONDS): the rocking stops; it turns orange
  ("recolour": skin f15a24, bands red, spots stay yellow), shoots its
  tongue straight ahead once and pulls it back, holds the colours, then
  fades back to green. The game turns it to face the plant first.

Parts:
  Body                         skin: body, head, casque, tail, eye turrets
  Jaw, JawLine, MouthBottom    the lower jaw (swings open in the flee); MouthTop pink
  LegRF, LegLF, LegRB, LegLB   skin, each leaning about its own ankle
  Feet                         skin, the toe clumps (they stay put)
  Bands, Spots                 yellow pattern (bands turn red in the flee)
  Eyes, Pupils                 white eyeballs, black pupils
  Line, Leg..Line, FeetLine    black keylines 
  Tongue, TongueTip            dark red, only out in the flee
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

SKIN = (140, 198, 63, 255)           # 8cc63f (Wylie)
YELLOW = (247, 225, 53, 255)         # f7e135 (my pick: Wylie said yellow)
FLEE_SKIN = (241, 90, 36)            # f15a24 (Wylie)
FLEE_BANDS = (212, 32, 42)           # d4202a (my pick: Wylie said red)
TONGUE = (122, 20, 20, 255)          # 7a1414 (my pick: Wylie said dark red)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
KEYLINE_W = 0.03

# Body along the spine: (z, centre y, half width, half height). Tall and
# thin like a real one, the back arched.
TORSO = [(-1.5, 1.45, 0.24, 0.36), (-1.15, 1.4, 0.33, 0.54), (-0.6, 1.37, 0.4, 0.67), (0.0, 1.35, 0.42, 0.72),
         (0.5, 1.32, 0.38, 0.62), (0.95, 1.25, 0.3, 0.45), (1.25, 1.2, 0.21, 0.28)]
# Head, the same way, ending in the snout.
HEAD = [(-1.35, 1.48, 0.28, 0.38), (-1.7, 1.52, 0.4, 0.45), (-2.0, 1.46, 0.36, 0.4), (-2.25, 1.38, 0.25, 0.28),
        (-2.42, 1.32, 0.1, 0.12)]
# Casque. v2 (Wylie, with a veiled chameleon photo): a proud upright crown,
# a tall flat-sided helmet rising from above the eyes, rounded on top, its
# back edge sloping down to the neck. Side outline (z, y); the bottom edge
# is buried in the head. Thick at the base, thinner at the top.
# v3 (Wylie's trimmed picture): the back cut off straight down from the
# top, then a low slope back to the neck.
CASQUE = [(-2.08, 1.72), (-2.02, 2.1), (-1.86, 2.48), (-1.66, 2.72), (-1.48, 2.8), (-1.38, 2.78), (-1.36, 2.2),
          (-1.0, 2.0), (-0.86, 1.9), (-1.0, 1.6), (-1.8, 1.55)]
CASQUE_ROUND = 0.06
CASQUE_THICK = (0.56, 0.3)           # at the base, at the top
# v2 (Wylie): a swinging jaw that opens when the tongue shoots. The head
# is cut along the mouth (y MOUTH_Y) in front of the jaw hinge; the lower
# piece is the Jaw. Inside of the mouth pink (my pick).
MOUTH_Y = 1.3
JAW_HINGE = (0.0, 1.3, -1.48)
JAW_OPEN = 30                        # degrees it drops
JAW_TIMES = (0.22, 0.34, 1.08, 1.22)   # seconds: starts opening, open, starts closing, shut
MOUTH_PINK = (224, 122, 138, 255)    # e07a8a
SNOUT = np.array([0.0, 1.24, -2.2])  # the tongue comes out here
# Goggle eyes: a skin cone turret on each side of the head, its tip a white
# eyeball with a black pupil (right side; left mirrored).
TURRET_AT = (0.33, 1.6, -1.85)
TURRET_DIR = (1.0, 0.22, -0.4)
TURRET = [(0.0, -0.1), (0.25, -0.1), (0.26, 0.1), (0.21, 0.3), (0.16, 0.38), (0.0, 0.38)]
EYEBALL_R = 0.15
PUPIL_R = 0.075
# Tail: a lead-in from the hips, then a spiral curling down and under.
TAIL_LEAD = [(1.1, 1.2), (1.5, 1.25), (1.8, 1.24)]
TAIL_CENTRE = (2.05, 0.66)           # (z, y) of the spiral's middle
TAIL_R = 0.58                        # spiral radius at the start
TAIL_TURNS = 1.45
TAIL_INWARD = 0.78                   # how much the spiral closes by its end
TAIL_THICK = (0.24, 0.035)           # half thickness at the hips and the tip
# Legs (right side; left mirrored): shoulder, elbow, ankle. Feet staggered,
# right front and left back forward a little, so the toe clumps don't meet.
LEGS = {
    "RF": ((0.27, 1.05, -0.8), (0.52, 0.62, -1.2), (0.32, 0.1, -1.15)),
    "LF": ((0.27, 1.05, -0.75), (0.52, 0.62, -1.05), (0.32, 0.1, -0.95)),
    "RB": ((0.27, 1.0, 0.65), (0.52, 0.6, 0.98), (0.32, 0.1, 0.65)),
    "LB": ((0.27, 1.0, 0.7), (0.52, 0.6, 1.1), (0.32, 0.1, 0.85)),
}
LEG_R = (0.17, 0.145)
# Feet: two fat toe clumps per foot, one wrapping down the outside of the
# perch, one over the top to the inside (studs, radians round the perch).
PERCH_R = 0.7                        # the preview's log; y 0 is its top
TOE_LIFT = 0.09
TOE_OUT, TOE_IN = 0.8, 0.42          # how far round each clump reaches
TOE_W = [0.15, 0.16, 0.15, 0.13, 0.1, 0.045]   # half width (along the perch) base to tip
TOE_H = [0.1, 0.1, 0.095, 0.085, 0.07, 0.035]   # half thickness
# Pattern: bands round the body and tail, spots on the body sides.
BAND_ZS = [-0.95, -0.42, 0.1, 0.62]
BAND_HALF = 0.09
BAND_PROUD = 0.015
TAIL_BAND_EVERY = 0.5                # studs along the tail
SPOTS = [(-0.68, -0.3), (-0.68, 0.35), (-0.16, -0.38), (-0.16, 0.3), (0.36, -0.32), (0.36, 0.36), (0.85, 0.0)]
SPOT_R = 0.075
# Normal: rock side to side, then forward and back.
LOOP_SECONDS = 4.0
ROLL = 6                             # degrees each way it leans
SHIFT = 0.2                          # studs forward and back
HINGE = (0.0, 0.0, -0.15)            # it leans about the middle of its feet
LOOP_SAMPLES = 64
# Flee: turn orange, spit the tongue once, hold, then fade back.
FLEE_SECONDS = 4.0
COLOUR_IN = 0.3                      # seconds to turn orange
TONGUE_OUT = (0.35, 0.55, 0.75, 1.05)   # starts, fully out, starts back, back in (seconds)
FADE_BACK = (3.3, 4.0)               # seconds: the colours fade back to green
TONGUE_LENGTH = 6.0
TONGUE_R = 0.06
TONGUE_TIP_R = 0.17


def smooth(points, rounds=2):
    pts = [np.asarray(p, float) for p in points]
    for _ in range(rounds):
        q = [pts[0]]
        for a, c in zip(pts[:-1], pts[1:]):
            q += [0.75 * a + 0.25 * c, 0.25 * a + 0.75 * c]
        pts = q + [pts[-1]]
    return pts


def profile_sweep(table, z0=None, z1=None, grow=0.0, n=22, sections=12):
    """A body piece along the spine from a (z, y, half width, half height)
    table, from z0 to z1 (the whole table if none), `grow` studs fatter."""
    zs, ys, ws, hs = (np.array(c) for c in zip(*table))
    order = np.argsort(zs)
    zs, ys, ws, hs = zs[order], ys[order], ws[order], hs[order]
    a = zs[0] if z0 is None else z0
    b = zs[-1] if z1 is None else z1
    pz = np.linspace(a, b, n)
    pts = [np.array([0.0, np.interp(z, zs, ys), z]) for z in pz]
    w = [float(np.interp(z, zs, ws)) + grow for z in pz]
    h = [float(np.interp(z, zs, hs)) + grow for z in pz]
    return kit.sweep(pts, w, h, sections=sections)


def torso_at(z):
    zs, ys, ws, hs = (np.array(c) for c in zip(*TORSO))
    return float(np.interp(z, zs, ys)), float(np.interp(z, zs, ws)), float(np.interp(z, zs, hs))


def casque():
    from shapely.geometry import Polygon
    poly = Polygon(CASQUE).buffer(CASQUE_ROUND, resolution=4)
    m = kit.flat_shape(list(poly.exterior.coords)[:-1], 1.0)   # (z, y) slab, thickness along its own z
    v, f = trimesh.remesh.subdivide_to_size(m.vertices, m.faces, max_edge=0.35)
    m = trimesh.Trimesh(v, f)
    lo, hi = min(y for _, y in CASQUE), max(y for _, y in CASQUE)
    out = []
    for zz, yy, t in m.vertices:
        f = min(1.0, max(0.0, (yy - lo) / (hi - lo)))
        half = (CASQUE_THICK[0] + (CASQUE_THICK[1] - CASQUE_THICK[0]) * f) / 2
        out.append((t * 2 * half, yy, zz))
    m.vertices = np.array(out)
    m.fix_normals()
    return m


def split_head(hd):
    """Upper head, jaw (in front of the hinge, below the mouth) and the
    throat behind it, each closed where it was cut."""
    up = hd.slice_plane((0, MOUTH_Y, 0), (0, 1, 0), cap=True)
    low = hd.slice_plane((0, MOUTH_Y, 0), (0, -1, 0), cap=True)
    jaw = low.slice_plane(JAW_HINGE, (0, 0, -1), cap=True)
    throat = low.slice_plane(JAW_HINGE, (0, 0, 1), cap=True)
    return up, jaw, throat


def mouth_inside(y, sign):
    """A thin pink lining just inside the cut along the mouth."""
    m = kit.ellipsoid((0, y, -1.86), (0.2, 0.012, 0.36), rings=4, segments=14)
    m.apply_translation((0, sign * 0.004, 0))
    return m


def tail_path():
    """Points along the tail from the hips to the tip of the curl."""
    lead = [np.array([0.0, y, z]) for z, y in TAIL_LEAD]
    cz, cy = TAIL_CENTRE
    spiral = []
    amax = 2 * math.pi * TAIL_TURNS
    for a in np.linspace(0, amax, 70):
        r = TAIL_R * (1 - TAIL_INWARD * a / amax)
        spiral.append(np.array([0.0, cy + r * math.cos(a), cz + r * math.sin(a)]))
    # Join the lead-in to the top of the spiral.
    pts = smooth(lead, 2) + spiral[1:]
    d = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])])])
    # Even spacing along the tail.
    even = np.linspace(0, d[-1], 56)
    return [np.array([np.interp(t, d, [p[i] for p in pts]) for i in range(3)]) for t in even], even, d[-1]


def tail_thick(s, total):
    f = s / total
    return TAIL_THICK[0] + (TAIL_THICK[1] - TAIL_THICK[0]) * f ** 0.8


def tail(grow=0.0, lo=None, hi=None):
    pts, dist, total = tail_path()
    keep = [i for i, s in enumerate(dist) if (lo is None or s >= lo) and (hi is None or s <= hi)]
    p = [pts[i] for i in keep]
    t = [tail_thick(dist[i], total) + grow for i in keep]
    # The tail curls in the y-z plane, so its sweep is set up about x;
    # it is a bit taller (in the curl) than wide.
    return kit.sweep(p, [v * 1.1 for v in t], [v * 0.85 for v in t], sections=10, up=(1, 0, 0))


def align(src, dst):
    return trimesh.geometry.align_vectors(np.asarray(src, float), np.asarray(dst, float))


def turret(side):
    d = np.array(TURRET_DIR) * (side, 1, 1)
    d /= np.linalg.norm(d)
    at = np.array(TURRET_AT) * (side, 1, 1)
    t = kit.lathe([(r, h) for r, h in TURRET], sections=12)
    t.apply_transform(align((0, 1, 0), d))
    t.apply_translation(at)
    tip = at + d * 0.38
    ball = kit.ellipsoid(tip, (EYEBALL_R,) * 3, rings=8, segments=12)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.03), rings=4, segments=10)
    pupil.apply_transform(align((0, 0, 1), d))
    pupil.apply_translation(tip + d * EYEBALL_R * 0.95)
    return t, ball, pupil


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
    return float(t[hit].min()) if hit.any() else None


def perch_point(angle, x_side, z, lift=TOE_LIFT):
    """A point on the preview log's surface (y 0 at its top), `angle`
    radians round from the top towards +x (times x_side)."""
    r = PERCH_R + lift
    return np.array([x_side * r * math.sin(angle), -PERCH_R + r * math.cos(angle), z])


def foot(ankle, side):
    """Two fat toe clumps from under the ankle, wrapping round the perch."""
    x = abs(ankle[0])
    a0 = math.asin(x / (PERCH_R + TOE_LIFT))
    out = []
    for reach in (TOE_OUT, -TOE_IN):
        pts = [perch_point(a0 + reach * f, side, ankle[2]) for f in np.linspace(0, 1, len(TOE_W))]
        out.append(kit.sweep(pts, TOE_W, TOE_H, sections=8))
    base = perch_point(a0, side, ankle[2])
    out.append(kit.ellipsoid(base + (0, 0.04, 0), (0.15, 0.11, 0.16), rings=4, segments=8))
    return kit.trimesh.util.concatenate(out), base


def leg(name):
    side = 1 if name[0] == "R" else -1
    sh, el, an = (np.array(p, float) * (side, 1, 1) for p in LEGS[name])
    ft, base = foot(an, side)
    an = base + (0, 0.1, 0)
    m = kit.tube([sh, el, an], [LEG_R[0], LEG_R[1]], sections=10)
    m = kit.trimesh.util.concatenate([m, kit.ellipsoid(sh, (LEG_R[0] * 1.1,) * 3, rings=5, segments=10)])
    return m, ft, an, sh


def bands():
    out = []
    for z in BAND_ZS:
        out.append(profile_sweep(TORSO, z - BAND_HALF, z + BAND_HALF, BAND_PROUD, n=6))
    _, _, total = tail_path()
    s = 0.35
    while s < total - 0.4:
        out.append(tail(BAND_PROUD, s - BAND_HALF * 0.8, s + BAND_HALF * 0.8))
        s += TAIL_BAND_EVERY
    return kit.trimesh.util.concatenate(out)


def spots():
    out = []
    for side in (1, -1):
        for z, a in SPOTS:
            cy, w, h = torso_at(z)
            p = np.array([side * w * math.cos(a), cy + h * math.sin(a), z])
            n = np.array([side * math.cos(a) / w, math.sin(a) / h, 0.0])
            n /= np.linalg.norm(n)
            s = kit.ellipsoid((0, 0, 0), (SPOT_R, SPOT_R * 1.3, 0.03), rings=4, segments=8)
            s.apply_transform(align((0, 0, 1), n))
            s.apply_translation(p + n * 0.005)
            out.append(s)
    return kit.trimesh.util.concatenate(out)


def ramp(u, a, b):
    f = min(1.0, max(0.0, (u - a) / (b - a)))
    return f * f * (3 - 2 * f)


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    torso = profile_sweep(TORSO)
    hd = profile_sweep(HEAD, n=16, sections=12)
    cq = casque()
    tl = tail()
    turrets = [turret(s) for s in (1, -1)]
    upper, jaw, throat = split_head(hd)
    body_pieces = [torso, upper, throat, cq, tl] + [t[0] for t in turrets]
    parts = {
        "Body": cat(body_pieces),
        "Bands": bands(),
        "Spots": spots(),
        "Eyes": cat([t[1] for t in turrets]),
        "Pupils": cat([t[2] for t in turrets]),
        "Line": cat([kit.outline_shell(p, KEYLINE_W) for p in body_pieces]
                    + [kit.outline_shell(t[1], KEYLINE_W) for t in turrets]),
        "Jaw": jaw, "JawLine": kit.outline_shell(jaw, KEYLINE_W),
        "MouthTop": mouth_inside(MOUTH_Y, -1), "MouthBottom": mouth_inside(MOUTH_Y, 1),
    }
    colours = {"Body": SKIN, "Bands": YELLOW, "Spots": YELLOW, "Eyes": WHITE, "Pupils": BLACK, "Line": BLACK,
               "Jaw": SKIN, "JawLine": BLACK, "MouthTop": MOUTH_PINK, "MouthBottom": MOUTH_PINK}
    feet, ankles, shoulders = [], {}, {}
    for name in LEGS:
        m, ft, an, sh = leg(name)
        parts[f"Leg{name}"] = m
        parts[f"Leg{name}Line"] = kit.outline_shell(m, KEYLINE_W)
        colours[f"Leg{name}"], colours[f"Leg{name}Line"] = SKIN, BLACK
        feet.append(ft)
        ankles[name], shoulders[name] = an, sh
    parts["Feet"] = cat(feet)
    parts["FeetLine"] = cat([kit.outline_shell(f, KEYLINE_W) for f in feet])
    colours["Feet"], colours["FeetLine"] = SKIN, BLACK
    # Tongue: a thin tube from inside the snout straight ahead, and a club
    # tip; both hidden until the flee.
    back = SNOUT + (0, 0, 0.3)
    tip = SNOUT + (0, 0, -TONGUE_LENGTH)
    parts["Tongue"] = kit.tube([back, tip], TONGUE_R, sections=8, joints=False)
    parts["TongueTip"] = kit.ellipsoid(tip, (TONGUE_TIP_R, TONGUE_TIP_R, TONGUE_TIP_R * 1.15), rings=8, segments=12)
    colours["Tongue"] = colours["TongueTip"] = TONGUE

    body_group = ["Body", "Bands", "Spots", "Eyes", "Pupils", "Line", "Jaw", "JawLine", "MouthTop", "MouthBottom"]
    z, one = [0, 0, 0], [1, 1, 1]
    moving = []
    split = 0.5   # share of the loop spent rocking side to side
    rolls, shifts = [], []
    for i in range(LOOP_SAMPLES + 1):
        u = i / LOOP_SAMPLES
        a = ROLL * math.sin(2 * math.pi * u / split) if u < split else 0.0
        s = -SHIFT * math.sin(2 * math.pi * (u - split) / (1 - split)) if u >= split else 0.0
        rolls.append((q(u), a))
        shifts.append((q(u), s))
    roll_keys = [[u, z, one, round(a, 3)] for u, a in rolls]
    moving.append({"parts": body_group, "hinge": list(HINGE), "axis": [0, 0, 1], "linear": True,
                   "stillDuring": ["flee"], "keys": roll_keys})
    moving.append({"parts": body_group, "hinge": list(HINGE), "linear": True, "stillDuring": ["flee"],
                   "keys": [[u, [0, 0, round(s, 4)], one, 0] for u, s in shifts]})
    for name in LEGS:
        legs = [f"Leg{name}", f"Leg{name}Line"]
        an, sh = ankles[name], shoulders[name]
        h = float(sh[1] - an[1])
        moving.append({"parts": legs, "hinge": r3(an), "axis": [0, 0, 1], "linear": True,
                       "stillDuring": ["flee"], "keys": roll_keys})
        moving.append({"parts": legs, "hinge": r3(an), "axis": [1, 0, 0], "linear": True,
                       "stillDuring": ["flee"],
                       "keys": [[u, z, one, round(math.degrees(math.asin(s / h)), 3)] for u, s in shifts]})
    # Flee: the jaw drops open, the tongue shoots out and back once, the jaw shuts.
    j0, j1, j2, j3 = (q(t / FLEE_SECONDS) for t in JAW_TIMES)
    moving.append({"parts": ["Jaw", "JawLine", "MouthBottom"], "hinge": list(JAW_HINGE), "axis": [1, 0, 0],
                   "onEvent": "flee", "keys": [[0, z, one, 0], [j0, z, one, 0], [j1, z, one, -JAW_OPEN],
                                               [j2, z, one, -JAW_OPEN], [j3, z, one, 0], [1, z, one, 0]]})
    t0, t1, t2, t3 = (t / FLEE_SECONDS for t in TONGUE_OUT)
    out_keys = [[0, z, [1, 1, 0.01], 0], [q(t0), z, [1, 1, 0.01], 0], [q(t1), z, one, 0], [q(t2), z, one, 0],
                [q(t3), z, [1, 1, 0.01], 0], [1, z, [1, 1, 0.01], 0]]
    moving.append({"parts": ["Tongue"], "hinge": r3(back), "onEvent": "flee", "hiddenAtRest": True,
                   "keys": out_keys})
    gone = [0, 0, TONGUE_LENGTH + 0.3]
    moving.append({"parts": ["TongueTip"], "hinge": r3(tip), "onEvent": "flee", "hiddenAtRest": True,
                   "keys": [[0, gone, one, 0], [q(t0), gone, one, 0], [q(t1), z, one, 0], [q(t2), z, one, 0],
                            [q(t3), gone, one, 0], [1, gone, one, 0]]})
    skin_parts = ["Body", "Jaw", "Feet"] + [f"Leg{n}" for n in LEGS]
    recolour = {"flee": {
        "colours": {**{p: list(FLEE_SKIN) for p in skin_parts}, "Bands": list(FLEE_BANDS)},
        # [time 0..1, share of the flee colours], eased between keys.
        "keys": [[0, 0], [q(COLOUR_IN / FLEE_SECONDS), 1], [q(FADE_BACK[0] / FLEE_SECONDS), 1],
                 [q(FADE_BACK[1] / FLEE_SECONDS), 0], [1, 0]],
    }}
    # Preview only: a log for it to sit on.
    log = trimesh.creation.cylinder(radius=PERCH_R, height=9, sections=28)
    log.apply_translation((0, -PERCH_R, -0.5))
    parts["PreviewLog"] = log
    colours["PreviewLog"] = (138, 106, 74, 255)
    extras = {"previewOnly": ["PreviewLog"], "frameSkip": ["Tongue", "TongueTip"], "moving": moving, "recolour": recolour,
              "loopSeconds": LOOP_SECONDS, "eventSeconds": {"flee": FLEE_SECONDS},
              "tongueLength": TONGUE_LENGTH, "snout": r3(SNOUT),
              "motionFrames": 100, "eventFrames": {"flee": 100},
              "motionView": {"azimuth": -60, "elevation": 15},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 12, "zoom": 1.6}},
              "previewBackground": "#cfe3f2"}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
