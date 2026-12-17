"""Builds the Skunk (Wylie's brief, build 26O, 2026-12-17). The first
mammal, made extra cute: a big round head, short chunky body, stubby legs
and a huge fluffy tail. Black and white only (dark grey for the inner
ears and the tail's middle): a white stripe from the forehead along the
back into the white tail. Small black eyes, the nut's crooked smile and a
small round black nose. Black keyline as on the other creatures.

Usage (from the repo root):
  python3 scripts/models/build_skunk.py models/creatures/Skunk.glb

Front is -Z, y 0 is the ground, about 5 studs from the nose to the back of
the tail.

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Normal (always): a trot (diagonal legs together, each swinging about its
  hip and lifting a little as it swings forward), the body bobbing twice a
  step and the tail swaying side to side, LOOP_SECONDS a loop, drawn for
  WALK_SPEED studs a second.
  "onEvent": "flee" (FLEE_SECONDS): the trot stops; the tail lifts up over
  the back, holds while the spray squirts, then lowers. The turn to put
  the tail to the plant is the game's ("spin" in the JSON is preview only).
  The orange puffs (the trail and the spray) are made by the game, not the
  model; their numbers are in the JSON's "puffs" for the preview and game.

Parts:
  Body          black: body, head, ears
  Stripe        white: forehead and back stripe
  Tail, TailStripe, TailLine   black plume, white stripe along its top, keyline
                (v1 SKUNK_TAIL=white: white Tail, dark grey TailCore on each side)
  LegRF, LegLF, LegRB, LegLB (+Line each)   black, each swings about its hip
  EarInner      dark grey
  Muzzle        grey, so the nose and smile show
  Eyes, Glints  small black eyes with a white glint
  Nose, Smile   black
  Line          black keyline (body, head, ears)
"""
import math
import os
import sys

import numpy as np
import trimesh

import creature_kit as kit

BLACK = (22, 22, 24, 255)            # near black, so the keyline still reads
GREY = (58, 58, 62, 255)             # 3a3a3e dark grey (tail middle, inner ears)
MUZZLE_GREY = (92, 92, 98, 255)      # 5c5c62 (my pick, so the black nose and smile show)
WHITE = (250, 250, 250, 255)
LINE = (0, 0, 0, 255)
KEYLINE_W = 0.035

# Body along the spine: (z, centre y, half width, half height). Short and
# chunky, the rump higher than the shoulders.
TORSO = [(-0.95, 1.2, 0.42, 0.45), (-0.6, 1.08, 0.6, 0.62), (-0.1, 1.02, 0.7, 0.68), (0.5, 1.05, 0.72, 0.7),
         (0.95, 1.12, 0.6, 0.62), (1.22, 1.16, 0.36, 0.38), (1.34, 1.18, 0.08, 0.1)]
# Head: a big round ball.
HEAD = ((0.0, 1.68, -1.35), (0.74, 0.68, 0.68))
# Muzzle: a small round bump low on the front of the head.
MUZZLE = ((0.0, 1.42, -1.9), (0.34, 0.27, 0.32))
NOSE = ((0.0, 1.57, -2.2), (0.15, 0.11, 0.1))
# Small black eyes (right side; left mirrored), aimed at from the front.
EYE_AT = (0.3, 1.86)                 # x, y; z found on the head
EYE_R = (0.085, 0.1, 0.05)
GLINT_R = 0.026
# Ears: small round ones on the sides of the top of the head.
EAR_AT = (0.5, 2.22, -1.2)
EAR_R = (0.19, 0.18, 0.08)
EAR_TILT = 30                        # degrees outward
# The nut's crooked smile (build_nut.py MOUTH and MOUTH_TICK, drawing
# pixels), drawn on the front of the muzzle below the nose.
MOUTH = [(80, 175), (45, 163), (5, 170), (-30, 192), (-50, 213)]
MOUTH_TICK = [(-35, 250), (-42, 228), (-50, 213), (-68, 210), (-85, 211)]
MOUTH_CENTRE = (15, 200)             # drawing pixel placed at SMILE_AT
SMILE_AT = (0.0, 1.3)
SMILE_SCALE = 0.0023                 # studs per drawing pixel
SMILE_R = 9 * SMILE_SCALE
# White stripe: (z, half angle in degrees from the top) along the head and
# body. Thin on the forehead, widening over the back to the tail.
# On the head: (degrees over the top from the front, half width in degrees).
HEAD_STRIPE = [(28, 5), (60, 7), (110, 10), (160, 14)]
BODY_STRIPE = [(-1.0, 20), (-0.5, 26), (0.1, 38), (0.6, 50), (1.0, 62), (1.3, 70)]
STRIPE_PROUD = 0.012
# Tail: a fat plume from the rump going back and up in an S, ending in a
# curl over the top. (z, y) along its middle, with its half width in its
# own plane and its half thickness side to side.
TAIL_PATH = [(1.0, 1.35), (1.5, 1.6), (1.95, 2.0), (2.2, 2.5), (2.2, 3.0), (2.0, 3.4), (1.5, 3.62)]
TAIL_W = [0.3, 0.5, 0.7, 0.78, 0.72, 0.5, 0.04]
TAIL_T = [0.44, 0.52, 0.58, 0.6, 0.56, 0.4, 0.04]
# Tail look: "black" (v2, Wylie: a black tail with the white stripe running
# along its top) or "white" (v1: a white plume with a dark grey middle).
# SKUNK_TAIL=white rebuilds v1.
TAIL_STYLE = os.environ.get("SKUNK_TAIL", "black")
# v2: the back stripe carried on along the top of the tail: (share along
# the tail, half angle in degrees).
# v3 (Wylie): the tail's white starts as wide as the back stripe where
# they meet (the whole top half of a fatter tail root), then narrows.
TAIL_STRIPE = [(0.0, 90), (0.15, 82), (0.35, 55), (0.7, 38), (0.97, 22)]
TAIL_CORE = 16                       # half angle (degrees) of the dark middle on each side
TAIL_CORE_SHARE = (0.15, 0.75)
TAIL_MARK = "TailStripe" if TAIL_STYLE == "black" else "TailCore"       # where along the tail the dark middle runs
TAIL_HINGE = (0.0, 1.35, 1.05)
# Legs (right side; left mirrored): hip, then the paw on the ground.
LEGS = {"RF": (0.36, 0.62, -0.45), "LF": (0.36, 0.62, -0.45), "RB": (0.4, 0.62, 0.7), "LB": (0.4, 0.62, 0.7)}
LEG_R = (0.21, 0.19)
PAW_R = (0.2, 0.13, 0.25)
# Walk: a trot. Diagonal pairs swing together (RF with LB).
WALK_SPEED = 2.0                     # studs a second (Creatures.wanderSpeed)
LOOP_SECONDS = 0.6
LOOP_SAMPLES = 24
LEG_SWING = 24                       # degrees either side
PAW_LIFT = 0.08                      # studs, as the leg swings forward
BOB = 0.05
TAIL_SWAY = 10                       # degrees either side
# Flee: the tail lifts over the back, the spray, a hold, the tail lowers.
FLEE_SECONDS = 3.0
SPIN_SECONDS = 0.3                   # the game turns it tail to the plant (preview: "spin")
TAIL_UP = (0.3, 0.6)                 # seconds: starts lifting, up
TAIL_DOWN = (2.6, 3.0)               # seconds: starts lowering, down
TAIL_LIFT = -55                      # degrees about x (up and over the back)
SPRAY_AT = (0.0, 0.9, 1.3)         # under the tail; the spray goes +z (backwards)
# Orange puffs (made by the game; the preview draws them the same way).
# Colour as the skunk power up cloud (PowerUpLooks.skunkCloud), opacity
# 0.6 = Roblox Transparency 0.4 (Wylie).
PUFFS = {
    "colour": [240, 140, 30],
    "transparency": 0.4,
    # Trail while walking: one puff every `every` s at `from` (model space,
    # behind the tail's base), `size` across growing to `sizeEnd`, rising
    # `rise` studs a second, fading out over `life` s where it was left.
    # `spread` jitters where each starts (`upShare` of it up and down); each
    # fades out over its last `fade` share of `life`.
    "trail": {"every": 0.14, "from": [0.0, 1.35, 1.6], "size": 0.5, "sizeEnd": 1.4, "rise": 0.3,
              "spread": 0.25, "upShare": 0.5, "life": 1.2, "fade": 0.5},
    # Spray: from SPRAY_AT for `seconds` after `start` (flee seconds), one
    # puff every `every` s flying `speed` studs a second backwards (and
    # `up` studs a second up) for `reach` studs, then hanging and fading;
    # each flies up to `spread` times `sideSpread` (and `upSpread`) studs a
    # second off to the side (and up or down), so the stream fans out.
    "spray": {"start": 0.6, "seconds": 1.0, "every": 0.04, "from": list(SPRAY_AT), "speed": 9.0, "up": 1.2,
              "reach": 6.0, "size": 0.35, "sizeEnd": 1.3, "spread": 0.3, "sideSpread": 3, "upSpread": 2,
              "life": 1.6, "fade": 0.4},
}


def profile_sweep(table, grow=0.0, n=22, sections=14):
    zs, ys, ws, hs = (np.array(c) for c in zip(*sorted(table)))
    pz = np.linspace(zs[0], zs[-1], n)
    pts = [np.array([0.0, np.interp(z, zs, ys), z]) for z in pz]
    w = [float(np.interp(z, zs, ws)) + grow for z in pz]
    h = [float(np.interp(z, zs, hs)) + grow for z in pz]
    return kit.sweep(pts, w, h, sections=sections)


def arc_strip(points, widths, heights, centre_deg, half_degs, grow, up=(0, 1, 0), samples=9):
    """A thin band on the outside of a sweep (same points, widths and
    heights as kit.sweep), between centre_deg -/+ half_degs[k] round its
    cross-section (90 is `up`'s side), `grow` proud of the surface."""
    pts = np.asarray(points, float)
    n = len(pts)
    up = np.asarray(up, float)
    outer, inner = [], []
    for k in range(n):
        t = pts[min(k + 1, n - 1)] - pts[max(k - 1, 0)]
        t /= np.linalg.norm(t)
        side = np.cross(t, up)
        side /= np.linalg.norm(side)
        lift = np.cross(side, t)
        for j in range(samples):
            a = math.radians(centre_deg + half_degs[k] * (2 * j / (samples - 1) - 1))
            d = side * math.cos(a), lift * math.sin(a)
            outer.append(pts[k] + d[0] * (widths[k] + grow) + d[1] * (heights[k] + grow))
            inner.append(pts[k] + d[0] * (widths[k] - grow) + d[1] * (heights[k] - grow))
    verts = np.vstack([outer, inner])
    o = len(outer)
    faces = []
    for k in range(n - 1):
        for j in range(samples - 1):
            a, b, c, d = k * samples + j, k * samples + j + 1, (k + 1) * samples + j + 1, (k + 1) * samples + j
            faces += [[a, b, c], [a, c, d], [o + a, o + c, o + b], [o + a, o + d, o + c]]
        for j in (0, samples - 1):
            a, d = k * samples + j, (k + 1) * samples + j
            faces += [[a, d, o + d], [a, o + d, o + a]]
    for k in (0, n - 1):
        for j in range(samples - 1):
            a, b = k * samples + j, k * samples + j + 1
            faces += [[a, b, o + b], [a, o + b, o + a]]
    m = trimesh.Trimesh(verts, np.array(faces), process=False)
    m.fix_normals()
    return m


def stripe(table, stripe_table, n):
    zs, ys, ws, hs = (np.array(c) for c in zip(*sorted(table)))
    sz, sa = (np.array(c) for c in zip(*sorted(stripe_table)))
    pz = np.linspace(sz[0], sz[-1], n)
    pts = [np.array([0.0, np.interp(z, zs, ys), z]) for z in pz]
    w = [float(np.interp(z, zs, ws)) for z in pz]
    h = [float(np.interp(z, zs, hs)) for z in pz]
    return arc_strip(pts, w, h, 90, [float(np.interp(z, sz, sa)) for z in pz], STRIPE_PROUD)


def head_stripe(n=16, samples=7):
    """A thin white band over the top of the round head, from the
    forehead back (HEAD_STRIPE: degrees from the front over the top, and
    half width in degrees)."""
    c, r = np.array(HEAD[0]), np.array(HEAD[1])
    th, hw = (np.array(v, float) for v in zip(*HEAD_STRIPE))
    outer, inner = [], []
    for t in np.linspace(th[0], th[-1], n):
        w = math.radians(float(np.interp(t, th, hw)))
        a = math.radians(t)
        for j in range(samples):
            p = w * (2 * j / (samples - 1) - 1)
            d = np.array([math.sin(p), math.cos(p) * math.sin(a), -math.cos(p) * math.cos(a)])
            outer.append(c + d * (r + STRIPE_PROUD))
            inner.append(c + d * (r - STRIPE_PROUD))
    verts = np.vstack([outer, inner])
    o = len(outer)
    faces = []
    for k in range(n - 1):
        for j in range(samples - 1):
            a, b, cc, d = k * samples + j, k * samples + j + 1, (k + 1) * samples + j + 1, (k + 1) * samples + j
            faces += [[a, b, cc], [a, cc, d], [o + a, o + cc, o + b], [o + a, o + d, o + cc]]
        for j in (0, samples - 1):
            a, d = k * samples + j, (k + 1) * samples + j
            faces += [[a, d, o + d], [a, o + d, o + a]]
    for k in (0, n - 1):
        for j in range(samples - 1):
            a, b = k * samples + j, k * samples + j + 1
            faces += [[a, b, o + b], [a, o + b, o + a]]
    m = trimesh.Trimesh(verts, np.array(faces), process=False)
    m.fix_normals()
    return m


def tail_frame(n=40):
    """Points along the tail, evenly spaced, with widths and thicknesses."""
    p = np.array([[0.0, y, z] for z, y in TAIL_PATH])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    s = np.linspace(0, d[-1], n)
    # Smooth path through the points (Catmull-Rom by parameter).
    from scipy.interpolate import CubicSpline
    cs = CubicSpline(d, p, bc_type="natural")
    pts = cs(s)
    w = np.interp(s, d, TAIL_W)
    t = np.interp(s, d, TAIL_T)
    return pts, w, t, s / d[-1], cs, d[-1]


def tail_parts():
    pts, w, t, share, _, _ = tail_frame()
    plume = kit.sweep(pts, list(w), list(t), sections=16, up=(1, 0, 0))
    if TAIL_STYLE == "black":
        sf, sa = (np.array(v) for v in zip(*TAIL_STRIPE))
        keep = [i for i, f in enumerate(share) if f <= sf[-1]]
        # Angle 0 is the tail's top (the side its curl bends away from), so
        # the stripe carries on from the back.
        return plume, arc_strip(pts[keep], w[keep], t[keep], 0, [float(np.interp(share[i], sf, sa)) for i in keep],
                                STRIPE_PROUD, up=(1, 0, 0))
    keep = [i for i, f in enumerate(share) if TAIL_CORE_SHARE[0] <= f <= TAIL_CORE_SHARE[1]]
    core = []
    for centre in (90, 270):
        core.append(arc_strip(pts[keep], w[keep], t[keep], centre, [TAIL_CORE * math.sin(math.pi * (share[i] - TAIL_CORE_SHARE[0]) / (TAIL_CORE_SHARE[1] - TAIL_CORE_SHARE[0])) + 4 for i in keep], STRIPE_PROUD, up=(1, 0, 0)))
    return plume, kit.trimesh.util.concatenate(core)


def ray_hit(mesh, origin, direction):
    locs, _, _ = mesh.ray.intersects_location([origin], [direction])
    if not len(locs):
        return None
    d = np.linalg.norm(locs - np.asarray(origin), axis=1)
    return locs[int(np.argmin(d))]


def on_face(front, x, y):
    """Point on the face for front-view x, y (from a ray going +z)."""
    p = ray_hit(front, (x, y, -5.0), (0, 0, 1))
    return p


def face_normal(front, p):
    _, _, tri = trimesh.proximity.closest_point(front, [p])
    return front.face_normals[tri[0]]


def smile(front):
    cx, cy = MOUTH_CENTRE
    out = []
    for stroke in (MOUTH, MOUTH_TICK):
        pts = []
        for x, y in stroke:
            wx = SMILE_AT[0] + (x - cx) * SMILE_SCALE   # drawing +x is the creature's +x, as on the nut
            wy = SMILE_AT[1] + (y - cy) * SMILE_SCALE   # drawing +y is up on the nut's face
            p = on_face(front, wx, wy)
            pts.append(p + face_normal(front, p) * SMILE_R * 0.4)
        out.append(kit.tube(pts, SMILE_R, sections=6))
    return kit.trimesh.util.concatenate(out)


def eyes(front):
    eyes_, glints = [], []
    for side in (1, -1):
        p = on_face(front, side * EYE_AT[0], EYE_AT[1])
        n = face_normal(front, p)
        e = kit.ellipsoid((0, 0, 0), EYE_R, rings=8, segments=12)
        e.apply_transform(trimesh.geometry.align_vectors((0, 0, -1), n))
        e.apply_translation(p + n * EYE_R[2] * 0.2)
        eyes_.append(e)
        g = kit.ellipsoid((0, 0, 0), (GLINT_R,) * 3, rings=4, segments=8)
        g.apply_translation(p + n * EYE_R[2] * 0.9 + np.array([side * 0.025, 0.035, 0]))
        glints.append(g)
    return kit.trimesh.util.concatenate(eyes_), kit.trimesh.util.concatenate(glints)


def ears():
    outer, inner = [], []
    for side in (1, -1):
        at = np.array(EAR_AT) * (side, 1, 1)
        e = kit.ellipsoid((0, 0, 0), EAR_R, rings=6, segments=12)
        i = kit.ellipsoid((0, 0, 0), (EAR_R[0] * 0.6, EAR_R[1] * 0.6, 0.02), rings=4, segments=10)
        i.apply_translation((0, -0.01, -EAR_R[2] * 0.95))
        for m in (e, i):
            m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(-side * EAR_TILT), (0, 0, 1)))
            m.apply_translation(at)
        outer.append(e)
        inner.append(i)
    return outer, kit.trimesh.util.concatenate(inner)


def leg(name):
    side = 1 if name[0] == "R" else -1
    hip = np.array(LEGS[name], float) * (side, 1, 1)
    paw = np.array([hip[0], PAW_R[1], hip[2] - 0.05])
    m = kit.tube([hip, paw + (0, 0.05, 0)], [LEG_R[0]], sections=12, joints=False)
    top = kit.ellipsoid(hip, (LEG_R[0],) * 3, rings=6, segments=12)
    foot = kit.ellipsoid(paw, PAW_R, rings=6, segments=12)
    return kit.trimesh.util.concatenate([m, top, foot]), hip


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    torso = profile_sweep(TORSO)
    head = kit.ellipsoid(*HEAD, rings=16, segments=24)
    muzzle = kit.ellipsoid(*MUZZLE, rings=10, segments=16)
    nose = kit.ellipsoid(*NOSE, rings=8, segments=12)
    front = cat([head, muzzle])
    ear_list, ear_inner = ears()
    eye, glint = eyes(front)
    tail, core = tail_parts()
    body_pieces = [torso, head] + ear_list
    parts = {
        "Body": cat(body_pieces),
        "Stripe": cat([head_stripe(), stripe(TORSO, BODY_STRIPE, 18)]),
        "Line": cat([kit.outline_shell(p, KEYLINE_W) for p in body_pieces + [muzzle]]),
        "Muzzle": muzzle,
        "EarInner": ear_inner,
        "Eyes": eye, "Glints": glint, "Nose": nose, "Smile": smile(front),
        "Tail": tail, TAIL_MARK: core,
        "TailLine": kit.outline_shell(tail, KEYLINE_W),
    }
    colours = {"Muzzle": MUZZLE_GREY, "Body": BLACK, "Stripe": WHITE, "Line": LINE, "EarInner": GREY, "Eyes": LINE, "Glints": WHITE,
               "Nose": LINE, "Smile": LINE, "Tail": WHITE, TAIL_MARK: GREY, "TailLine": LINE}
    if TAIL_STYLE == "black":
        colours["Tail"], colours[TAIL_MARK] = BLACK, WHITE
    hips = {}
    for name in LEGS:
        m, hip = leg(name)
        parts[f"Leg{name}"] = m
        parts[f"Leg{name}Line"] = kit.outline_shell(m, KEYLINE_W)
        colours[f"Leg{name}"], colours[f"Leg{name}Line"] = BLACK, LINE
        hips[name] = hip

    z, one = [0, 0, 0], [1, 1, 1]
    tail_group = ["Tail", TAIL_MARK, "TailLine"]
    body_group = ["Body", "Muzzle", "Stripe", "Line", "EarInner", "Eyes", "Glints", "Nose", "Smile"] + tail_group
    moving = []
    us = [i / LOOP_SAMPLES for i in range(LOOP_SAMPLES + 1)]
    # Tail sway (innermost), then the flee lift, then the body bob.
    moving.append({"parts": tail_group, "hinge": list(TAIL_HINGE), "axis": [0, 1, 0], "linear": True,
                   "stillDuring": ["flee"],
                   "keys": [[q(u), z, one, round(TAIL_SWAY * math.sin(2 * math.pi * u), 3)] for u in us]})
    f = lambda t: q(t / FLEE_SECONDS)
    moving.append({"parts": tail_group, "hinge": list(TAIL_HINGE), "axis": [1, 0, 0], "onEvent": "flee",
                   "keys": [[0, z, one, 0], [f(TAIL_UP[0]), z, one, 0], [f(TAIL_UP[1]), z, one, TAIL_LIFT],
                            [f(TAIL_DOWN[0]), z, one, TAIL_LIFT], [f(TAIL_DOWN[1]), z, one, 0]]})
    moving.append({"parts": body_group, "hinge": [0, 0, 0], "linear": True, "stillDuring": ["flee"],
                   "keys": [[q(u), [0, round(BOB * (1 - math.cos(4 * math.pi * u)) / 2, 4), 0], one, 0] for u in us]})
    for name in LEGS:
        phase = 0 if name in ("RF", "LB") else 0.5
        keys = []
        for u in us:
            a = 2 * math.pi * (u + phase)
            turn = LEG_SWING * math.sin(a)
            # Swinging forward (turn rising) the paw lifts.
            lift = PAW_LIFT * max(0.0, math.cos(a))
            keys.append([q(u), [0, round(lift, 4), 0], one, round(turn, 3)])
        moving.append({"parts": [f"Leg{name}", f"Leg{name}Line"], "hinge": r3(hips[name]), "axis": [1, 0, 0],
                       "linear": True, "stillDuring": ["flee"], "keys": keys})
    extras = {"moving": moving, "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"flee": FLEE_SECONDS}, "spinSeconds": SPIN_SECONDS, "puffs": PUFFS,
              "tailHinge": list(TAIL_HINGE),
              "motionFrames": 15, "motionView": {"azimuth": -60, "elevation": 15},
              "previewBackground": "#cfe3f2"}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
