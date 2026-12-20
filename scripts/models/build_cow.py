"""Builds the Cow (Wylie's brief, build 26Q, 2026-12-18). Inspired by the
"Cow Up A Tree" sculpture in Melbourne: a blocky body (a box with rounded
edges) in white with black geometric blocks, not the classic cow patches.
Pink udders. A blocky head (no long neck) with black eyes sitting on black
blocks, each eye with a white glint so it shows. Black keyline as on the
other creatures.

Usage (from the repo root):
  python3 scripts/models/build_cow.py models/creatures/Cow.glb

Front is -Z, y 0 is the ground. About the size of the old cow block
(3 wide, 3.5 tall, 6 long; Creatures.cows).

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis]):
  Normal (always): a four beat cow walk (left back, left front, right back,
  right front), each leg swinging about its hip with the hoof flat on the
  ground while it pushes back (no sliding at WALK_SPEED), the body bobbing
  twice a step, the head nodding and the tail swishing. LOOP_SECONDS a loop.
  "onEvent": "pause" (PAUSE_SECONDS, Wylie v2): standing still, the tail
  swooshes side to side and the ears wiggle (each its own flicks).
  "onEvent": "held" (HELD_SECONDS, Wylie v2): picked up, the game turns the
  cow upside down; all four legs wave about at random and the tail flops
  over the other way (towards the cow's back, which is now the ground side).

Parts:
  Body, BodyBlack, BodyLine     white body box, its black blocks, keyline
  Head, HeadBlack, HeadLine     white head box, black eye blocks, keyline
  Muzzle, Nostrils              black muzzle block, dark grey nostrils
  Eyes, Glints                  black eyes, white glints
  EarR, EarL (+Line each)       black ears, each wiggles about its root
  Horns, HornLine               cream horns
  Udder, UdderLine              pink
  Tail, TailLine                white tail, black tuft
  LegRF, LegLF, LegRB, LegLB    each leg: white, its black (hoof and
     (+Black, +Line each)       blocks) and keyline; each swings about its hip
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

WHITE = (246, 246, 244, 255)
BLACK = (22, 22, 24, 255)
LINE = (0, 0, 0, 255)
GREY = (70, 70, 74, 255)              # nostrils on the black muzzle
PINK = (244, 163, 181, 255)           # f4a3b5 udder (my pick of pink)
HORN = (233, 223, 196, 255)           # e9dfc4 cream horns (my pick, from the photo)
KEYLINE_W = 0.04

# Rounded boxes: (centre, half size, edge radius).
BODY = ((0.0, 2.15, 0.15), (1.2, 0.85, 2.0), 0.3)
HEAD = ((0.0, 3.05, -2.3), (0.68, 0.62, 0.6), 0.18)
MUZZLE = ((0.0, 2.68, -2.88), (0.56, 0.32, 0.22), 0.12)
NOSTRILS = [((0.24, 2.76, -3.1), (0.09, 0.06, 0.02))]
UDDER = ((0.0, 1.22, 1.0), (0.42, 0.2, 0.36), 0.14)
TEATS = [(sx * 0.19, 0.93, 1.0 + sz * 0.17) for sx in (1, -1) for sz in (1, -1)]
TEAT_HALF = (0.06, 0.12, 0.06)
# Black blocks: world boxes (x0, x1, y0, y1, z0, z1). Any part of the
# surface inside one is black, so a block wraps round an edge like a
# painted panel. Asymmetric on purpose, as on the sculpture.
BODY_BLOCKS = [
    (-3, 3, 1.95, 4, -0.15, 0.75),       # saddle band over the back
    (0, 3, 0.5, 2.45, 1.15, 3),          # right rump, round onto the back end
    (-3, 0, 2.15, 2.8, -1.55, -0.75),    # left shoulder square
    (-3, 0, 0.5, 1.7, 0.95, 1.75),       # left low oblong
    (0, 3, 0.5, 1.6, -3, -1.15),         # right front low square, round onto the chest
    (-0.95, -0.2, 2.9, 4, 1.3, 1.95),    # little square on top of the rump
]
HEAD_BLOCKS = [
    (0.18, 1, 2.98, 3.5, -4, -2.35),     # right eye block, round onto the side
    (-1, -0.12, 2.86, 3.42, -4, -2.05),  # left eye block, bigger and lower
]
# Eyes (right side; left mirrored): on the front of the head, inside the blocks.
EYE_AT = (0.4, 3.2)                   # x, y on the head front
EYE_R = (0.13, 0.14, 0.08)
GLINT_R = 0.045
GLINT2_R = 0.022
# Ears: flat black blocks out of the head sides, drooping.
EAR = ((0.86, 3.32, -2.15), (0.28, 0.07, 0.15), 0.05)
EAR_DROOP = 22                        # degrees down
# Horns: short cream blocks on top, leaning out.
HORN_AT = (0.44, 3.62, -2.25)
HORN_HALF = (0.08, 0.2, 0.08)
HORN_LEAN = 28
# Legs (right side; left mirrored): hip (x, z), square legs.
LEGS = {"RF": (0.75, -1.2), "LF": (0.75, -1.2), "RB": (0.75, 1.5), "LB": (0.75, 1.5)}
HIP_Y = 1.45
LEG_HALF = 0.27
LEG_R = 0.08
LEG_TOP = 1.75                         # inside the body
HOOF = 0.3                            # black hoof height
LEG_BLOCKS = {"RF": [(-3, 3, 0.95, 1.6, -3, 3)]}   # upper half black, under the chest block
# Tail: thin square tube from the top of the back end down, black tuft.
TAIL_PATH = [(0.0, 2.75, 2.1), (0.0, 2.55, 2.32), (0.0, 2.05, 2.4), (0.0, 1.6, 2.38)]
TAIL_R = 0.06
TUFT = ((0.0, 1.42, 2.38), (0.12, 0.22, 0.12), 0.06)
TAIL_HINGE = (0.0, 2.75, 2.1)
EAR_ROOT_X = 0.62                     # where an ear meets the head side
EAR_WIGGLE = 34                       # degrees up and down per flick
# Pause (Wylie v2): stops for 3 s between 3 s walks.
PAUSE_SECONDS = 3.0
PAUSE_SWOOSH = 38                      # degrees either side
PAUSE_SWOOSHES = 4                     # full side to side swings in the pause
EAR_FLICKS = {"R": [0.35, 1.5, 2.35], "L": [0.8, 1.85, 2.6]}   # seconds each flick starts
FLICK_SECONDS = 0.4                    # a flick: up, down, up, back
# Held (Wylie v2): upside down in a plant's jaws.
HELD_SECONDS = 2.0                     # one loop; the game repeats it while held
HELD_SAMPLES = 60
LEG_WAVE = 38                          # degrees, the biggest a leg waves
# Each leg's two waves (forward/back about x, out/in about z): (cycles per
# loop, phase) for the two sine waves mixed 60:40, so it looks random.
LEG_WAVES = {
    "RF": ((5, 0.1, 9, 0.6), (4, 0.3, 7, 0.2)),
    "LF": ((6, 0.7, 11, 0.2), (3, 0.8, 8, 0.5)),
    "RB": ((4, 0.4, 10, 0.9), (5, 0.6, 9, 0.1)),
    "LB": ((7, 0.2, 9, 0.4), (4, 0.9, 6, 0.7)),
}
TAIL_FLOP = -168                       # degrees about x: the tail over to the back's side
TAIL_FLOP_SECONDS = 0.25
TAIL_WOBBLE = 8                        # degrees, as the legs kick
# Walk.
WALK_SPEED = 3.0                       # studs a second (Creatures.cows.speed)
LEG_SWING = 25                         # degrees either side
STANCE = 0.75                          # share of the loop each hoof is down
LEG_LEN = HIP_Y
STRIDE = 2 * LEG_LEN * math.sin(math.radians(LEG_SWING))
LOOP_SECONDS = round(STRIDE / WALK_SPEED / STANCE, 3)
LOOP_SAMPLES = 32
PHASES = {"LB": 0.0, "LF": 0.25, "RB": 0.5, "RF": 0.75}
HOOF_LIFT = 0.18
BOB = 0.05
NOD = 3                                # degrees
NECK = (0.0, 2.75, -1.75)
TAIL_SWISH = 14


def band_coords(h, r, k=None):
    """Grid lines along one axis of a box of half size h with edge radius r:
    dense in the rounded edge bands, plus the middle."""
    k = k or max(2, min(4, round(r / 0.07)))
    a = np.linspace(0, math.pi / 2, k + 1)[1:-1]
    edge = list(h - r + r * np.sin(a))
    return sorted({-h, h, -(h - r), h - r, 0.0} | set(edge) | {-e for e in edge})


def rounded_box(centre, half, r, cuts=((), (), ()), step=0.35):
    """A box with rounded edges as one smooth mesh, cut along `cuts` (world
    coordinates per axis) so colour blocks have straight edges."""
    c, h = np.asarray(centre, float), np.asarray(half, float)
    coords = []
    for ax in range(3):
        s = set(band_coords(h[ax], r))
        n = max(1, int(math.ceil(2 * (h[ax] - r) / step)))
        s |= set(np.linspace(-(h[ax] - r), h[ax] - r, n + 1))
        s |= {v - c[ax] for v in cuts[ax] if -h[ax] < v - c[ax] < h[ax]}
        coords.append(np.array(sorted(s)))
    verts, faces = [], []
    for ax in range(3):
        u, v = (ax + 1) % 3, (ax + 2) % 3
        for sign in (1, -1):
            base = len(verts)
            cu, cv = coords[u], coords[v]
            for a in cu:
                for b in cv:
                    p = np.zeros(3)
                    p[ax], p[u], p[v] = sign * h[ax], a, b
                    verts.append(p)
            nv = len(cv)
            for i in range(len(cu) - 1):
                for j in range(nv - 1):
                    a0, a1 = base + i * nv + j, base + (i + 1) * nv + j
                    quad = [a0, a1, a1 + 1, a0 + 1]
                    if sign < 0:
                        quad = quad[::-1]
                    faces += [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
    verts = np.array(verts)
    flat = verts.copy()
    q = np.clip(verts, -(h - r), h - r)
    d = verts - q
    ln = np.linalg.norm(d, axis=1, keepdims=True)
    ln[ln == 0] = 1
    verts = q + d / ln * r
    m = trimesh.Trimesh(verts + c, np.array(faces), process=False)
    flat = flat + c
    m.merge_vertices()
    return m, flat


def split_blocks(mesh_flat, blocks):
    """Split a rounded box into (white, black) by which faces' flat centres
    sit inside any block."""
    mesh, flat = mesh_flat
    # merge_vertices kept face order; recompute centres from the flat copy
    # through the original faces (vertex ids changed, so use mesh positions).
    cen = mesh.triangles_center
    black = np.zeros(len(mesh.faces), bool)
    for x0, x1, y0, y1, z0, z1 in blocks:
        black |= ((cen[:, 0] > x0) & (cen[:, 0] < x1) & (cen[:, 1] > y0) & (cen[:, 1] < y1)
                  & (cen[:, 2] > z0) & (cen[:, 2] < z1))
    w = mesh.submesh([np.where(~black)[0]], append=True)
    b = mesh.submesh([np.where(black)[0]], append=True) if black.any() else None
    return w, b


def cuts_of(blocks):
    xs, ys, zs = set(), set(), set()
    for x0, x1, y0, y1, z0, z1 in blocks:
        xs |= {x0, x1}
        ys |= {y0, y1}
        zs |= {z0, z1}
    return xs, ys, zs


def boxed(centre, half, r, blocks=()):
    m = rounded_box(centre, half, r, cuts_of(blocks))
    w, b = split_blocks(m, blocks)
    return m[0], w, b


def leg(name):
    side = 1 if name[0] == "R" else -1
    x, z = LEGS[name]
    x *= side
    blocks = [(-3, 3, -1, HOOF, -3, 3)] + LEG_BLOCKS.get(name, [])
    whole, white, black = boxed((x, LEG_TOP / 2, z), (LEG_HALF, LEG_TOP / 2, LEG_HALF), LEG_R, blocks)
    return whole, white, black, np.array([x, HIP_Y, z])


def eyes():
    hx, hy, hz = HEAD[0]
    front = hz - HEAD[1][2]
    e_list, g_list = [], []
    for side in (1, -1):
        p = np.array([side * EYE_AT[0], EYE_AT[1], front])
        e = kit.ellipsoid(p + (0, 0, -EYE_R[2] * 0.35), EYE_R, rings=10, segments=16)
        e_list.append(e)
        g = kit.ellipsoid(p + (side * 0.04, 0.05, -EYE_R[2] * 1.3), (GLINT_R,) * 3, rings=6, segments=10)
        g2 = kit.ellipsoid(p + (-side * 0.04, -0.05, -EYE_R[2] * 1.2), (GLINT2_R,) * 3, rings=4, segments=8)
        g_list += [g, g2]
    cat = kit.trimesh.util.concatenate
    return cat(e_list), cat(g_list)


def ears():
    out = []
    for side in (1, -1):
        c, h, r = EAR
        m, _ = rounded_box((0, 0, 0), h, r)
        m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(-side * EAR_DROOP), (0, 0, 1)))
        m.apply_translation((side * c[0], c[1], c[2]))
        out.append(m)
    return out                        # right, left


def horns():
    out = []
    for side in (1, -1):
        m, _ = rounded_box((0, 0, 0), HORN_HALF, 0.05)
        m.apply_translation((0, HORN_HALF[1], 0))
        m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(-side * HORN_LEAN), (0, 0, 1)))
        m.apply_translation((side * HORN_AT[0], HORN_AT[1] - 0.06, HORN_AT[2]))
        out.append(m)
    return kit.trimesh.util.concatenate(out)


def build():
    cat = kit.trimesh.util.concatenate
    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    body, body_w, body_b = boxed(*BODY, BODY_BLOCKS)
    head, head_w, head_b = boxed(*HEAD, HEAD_BLOCKS)
    muzzle, _ = rounded_box(*MUZZLE)
    nostrils = []
    for c, r in NOSTRILS:
        for side in (1, -1):
            nostrils.append(kit.ellipsoid((side * c[0], c[1], c[2]), r, rings=6, segments=12))
    eye, glint = eyes()
    ear_r, ear_l = ears()
    horn = horns()
    udder, _ = rounded_box(*UDDER)
    teats = []
    for t in TEATS:
        m, _ = rounded_box(t, TEAT_HALF, 0.05)
        teats.append(m)
    udder_all = cat([udder] + teats)
    tail = kit.tube([np.array(p) for p in TAIL_PATH], TAIL_R, sections=4)
    tuft, _ = rounded_box(*TUFT)
    parts = {
        "Body": body_w, "BodyBlack": body_b, "BodyLine": kit.outline_shell(body, KEYLINE_W),
        "Head": head_w, "HeadBlack": head_b,
        "HeadLine": cat([kit.outline_shell(m, KEYLINE_W) for m in (head, muzzle)]),
        "EarR": ear_r, "EarL": ear_l,
        "EarRLine": kit.outline_shell(ear_r, KEYLINE_W), "EarLLine": kit.outline_shell(ear_l, KEYLINE_W),
        "Muzzle": muzzle, "Nostrils": cat(nostrils),
        "Eyes": eye, "Glints": glint,
        "Horns": horn, "HornLine": kit.outline_shell(horn, KEYLINE_W * 0.8),
        "Udder": udder_all, "UdderLine": kit.outline_shell(udder_all, KEYLINE_W * 0.8),
        "Tail": tail, "Tuft": tuft, "TailLine": kit.outline_shell(cat([tuft]), KEYLINE_W * 0.8),
    }
    colours = {"Body": WHITE, "BodyBlack": BLACK, "BodyLine": LINE, "Head": WHITE, "HeadBlack": BLACK,
               "HeadLine": LINE, "Muzzle": BLACK, "Nostrils": GREY, "Eyes": BLACK, "Glints": WHITE,
               "EarR": BLACK, "EarL": BLACK, "EarRLine": LINE, "EarLLine": LINE, "Horns": HORN, "HornLine": LINE, "Udder": PINK, "UdderLine": LINE,
               "Tail": WHITE, "Tuft": BLACK, "TailLine": LINE}
    hips = {}
    for name in LEGS:
        whole, white, black, hip = leg(name)
        parts[f"Leg{name}"], parts[f"Leg{name}Black"] = white, black
        parts[f"Leg{name}Line"] = kit.outline_shell(whole, KEYLINE_W)
        colours[f"Leg{name}"], colours[f"Leg{name}Black"], colours[f"Leg{name}Line"] = WHITE, BLACK, LINE
        hips[name] = hip

    z, one = [0, 0, 0], [1, 1, 1]
    us = [i / LOOP_SAMPLES for i in range(LOOP_SAMPLES + 1)]
    head_group = ["Head", "HeadBlack", "HeadLine", "Muzzle", "Nostrils", "Eyes", "Glints", "EarR", "EarL", "EarRLine", "EarLLine",
                  "Horns", "HornLine"]
    tail_group = ["Tail", "Tuft", "TailLine"]
    body_group = ["Body", "BodyBlack", "BodyLine", "Udder", "UdderLine"] + head_group + tail_group
    moving = []
    still = ["pause", "held"]
    # Innermost first: tail swish, head nod, then the body bob carrying both.
    moving.append({"parts": tail_group, "hinge": list(TAIL_HINGE), "axis": [0, 0, 1], "linear": True,
                   "stillDuring": still,
                   "keys": [[q(u), z, one, round(TAIL_SWISH * math.sin(2 * math.pi * u), 3)] for u in us]})
    # Pause: a big tail swoosh, easing in and out.
    ps = [i / 60 for i in range(61)]
    ease = lambda u, edge=0.08: min(1.0, u / edge, (1 - u) / edge)
    moving.append({"parts": tail_group, "hinge": list(TAIL_HINGE), "axis": [0, 0, 1], "linear": True,
                   "onEvent": "pause",
                   "keys": [[q(u), z, one, round(PAUSE_SWOOSH * ease(u) * math.sin(2 * math.pi * PAUSE_SWOOSHES * u), 3)]
                            for u in ps]})
    # Held: the tail flops over, then wobbles as the legs kick.
    hs = [i / HELD_SAMPLES for i in range(HELD_SAMPLES + 1)]
    flop = TAIL_FLOP_SECONDS / HELD_SECONDS
    tail_keys = []
    for u in hs:
        if u < flop:
            e = u / flop
            a = TAIL_FLOP * (e * e * (3 - 2 * e)) * 1.06    # a little past, then settles
        else:
            a = TAIL_FLOP + TAIL_WOBBLE * math.sin(2 * math.pi * 6 * u) * min(1.0, (u - flop) / 0.05)
        tail_keys.append([q(u), z, one, round(a, 3)])
    moving.append({"parts": tail_group, "hinge": list(TAIL_HINGE), "axis": [1, 0, 0], "linear": True,
                   "onEvent": "held", "keys": tail_keys})
    # Ears: each flicks up and down a few times in the pause.
    for side, sign in (("R", 1), ("L", -1)):
        keys = [[0, z, one, 0]]
        for t0 in EAR_FLICKS[side]:
            f = lambda t: q(t / PAUSE_SECONDS)
            d = FLICK_SECONDS / 4
            keys += [[f(t0), z, one, 0], [f(t0 + d), z, one, EAR_WIGGLE * sign], [f(t0 + 2 * d), z, one, -EAR_WIGGLE * 0.5 * sign],
                     [f(t0 + 3 * d), z, one, EAR_WIGGLE * 0.6 * sign], [f(t0 + 4 * d), z, one, 0]]
        keys.append([1, z, one, 0])
        hinge = [sign * EAR_ROOT_X, EAR[0][1], EAR[0][2]]
        moving.append({"parts": [f"Ear{side}", f"Ear{side}Line"], "hinge": hinge, "axis": [0, 0, 1],
                       "onEvent": "pause", "keys": keys})
    moving.append({"parts": head_group, "hinge": list(NECK), "axis": [1, 0, 0], "linear": True,
                   "stillDuring": still,
                   "keys": [[q(u), z, one, round(NOD * math.sin(4 * math.pi * u), 3)] for u in us]})
    moving.append({"parts": body_group, "hinge": [0, 0, 0], "linear": True, "stillDuring": still,
                   "keys": [[q(u), [0, round(BOB * (1 - math.cos(4 * math.pi * u)) / 2, 4), 0], one, 0] for u in us]})
    reach = LEG_LEN * math.sin(math.radians(LEG_SWING))
    for name in LEGS:
        legs = [f"Leg{name}", f"Leg{name}Black", f"Leg{name}Line"]
        # Held: two waves (about x, then about z), loop starts and ends at rest.
        for axis, (f1, p1, f2, p2) in zip(([1, 0, 0], [0, 0, 1]), LEG_WAVES[name]):
            keys = []
            for u in hs:
                w = 0.6 * math.sin(2 * math.pi * (f1 * u + p1)) + 0.4 * math.sin(2 * math.pi * (f2 * u + p2))
                w0 = 0.6 * math.sin(2 * math.pi * p1) + 0.4 * math.sin(2 * math.pi * p2)
                keys.append([q(u), z, one, round(LEG_WAVE * (w - w0 * (1 - min(1.0, u / 0.1))), 3)])
            moving.append({"parts": legs, "hinge": r3(hips[name]), "axis": axis, "linear": True,
                           "onEvent": "held", "keys": keys})
        keys = []
        for u in us:
            c = (u - PHASES[name]) % 1
            if c < STANCE:
                # Hoof down, moving back at the walk speed (no sliding).
                foot = -reach + 2 * reach * c / STANCE
                lift = 0.0
            else:
                s_ = (c - STANCE) / (1 - STANCE)
                e = (1 - math.cos(math.pi * s_)) / 2
                foot = reach - 2 * reach * e
                lift = HOOF_LIFT * math.sin(math.pi * s_)
            # Foot z = -L sin(turn) for a turn about +x.
            turn = math.degrees(math.asin(max(-1, min(1, -foot / LEG_LEN))))
            keys.append([q(u), [0, round(lift, 4), 0], one, round(turn, 3)])
        moving.append({"parts": legs, "hinge": r3(hips[name]), "axis": [1, 0, 0], "linear": True,
                       "stillDuring": still, "keys": keys})
    extras = {"moving": moving, "loopSeconds": LOOP_SECONDS, "walkSpeed": WALK_SPEED,
              "eventSeconds": {"pause": PAUSE_SECONDS, "held": HELD_SECONDS},
              "motionFrames": 14, "motionView": {"azimuth": -60, "elevation": 15},
              "previewBackground": "#cfe3f2"}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"], "loop", extras["loopSeconds"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
