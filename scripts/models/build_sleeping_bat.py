"""Builds the Sleeping Bat (Wylie's brief, build 27D, 2026-12-21): the flying
bat's design (scripts/models/build_bat.py) hanging upside down by its feet,
its wings wrapped round its body, as in two photos of sleeping fruit bats
(the head peeking out at the bottom, upside down, looking out; the folded
wings' finger bones showing as ridges).

Usage (from the repo root):
  python3 scripts/models/build_sleeping_bat.py models/creatures/SleepingBat.glb

Front is -Z. The model's origin is where the feet grip the branch: the bat
hangs below it. The game imports it under its own name (Wylie: the flying
bat is "Bat").

Colours as the flying bat: body and head f4e260; wings, ears, snout and legs
7f752a; black eyes with white glints; darker bones and inner ears; black
keyline. Same head, ears, eyes and snout as the flying bat, turned upside
down.

Each wing is a curved shell round one side of the body, the right one
overlapping the left at the front, like a cloak.

Motion, one loop of LOOP seconds:
  every ROCK_EVERY seconds the whole bat rocks slightly side to side from
  its feet, a little swing that dies away;
  once a loop (Wylie: every 15 s) the wings open out a little from the
  front, hold, and tuck back up.
"""
import math
import sys

import numpy as np
import trimesh

sys.path.insert(0, __import__("os").path.dirname(__file__))
import build_bat as bat  # noqa: E402
import creature_kit as kit  # noqa: E402

YELLOW, OLIVE, BONE, BLACK, WHITE, LINE = bat.YELLOW, bat.OLIVE, bat.BONE, bat.BLACK, bat.WHITE, bat.LINE
KEYLINE_W = bat.KEYLINE_W

# ---- Shape (studs; y down from the feet at 0) ----
FOOT_X = 0.26
HIP_Y = -0.85                      # inside the body's top, so the legs join it
BODY_C, BODY_R = (0.0, -1.5, 0.05), (0.6, 1.0, 0.56)
HEAD_AT = (0.0, -2.62, -0.2)       # where the head's middle goes
HEAD_TILT = 12                     # degrees: the face turned up a little to look out
# The wrap: rings from top to bottom, each (y, half width x, half depth z).
WRAP = [(-0.35, 0.34, 0.3), (-0.7, 0.6, 0.52), (-1.2, 0.8, 0.68), (-1.7, 0.92, 0.76),
        (-2.15, 0.9, 0.74), (-2.45, 0.8, 0.68)]
# Each wing goes round from the back (BACK degrees from the front, measured
# towards its own side) to past the middle at the front (FRONT, negative
# is over the other side). The right wing lies over the left one.
BACK, FRONT_R, FRONT_L = 190.0, -14.0, 8.0
OVER = 1.05                        # the right wing's size against the left's
MEMBRANE = 0.05
BONE_R, RIM_R = 0.05, 0.03
RIDGES = (35.0, 80.0, 125.0)       # finger ridges, degrees round from the front edge's side
SCALLOP = 0.1                      # bottom edge curves up between the ridges

# ---- Motion ----
LOOP = 15.0
ROCK_EVERY = 5.0
ROCK_DEG = 5.0                     # first swing (degrees about the feet)
ROCK_PERIOD = 1.3                  # seconds a swing there and back
ROCK_FADE = 1.0                    # seconds for the swing to die to a third
ROCK_SECONDS = 3.0
OPEN_AT = 11.0                     # the wings' stretch, seconds into the loop
OPEN_IN, OPEN_HOLD, OPEN_OUT = 0.8, 1.0, 1.0
OPEN_OUT_DEG = 32.0                # front edge swings out (about up)
OPEN_LIFT_DEG = 20.0               # and out from the body (about front)
FPS = 25
# Closed eyes: "U" lines (studs on the face), and the peek: during the
# wing stretch the eyes open a crack (to PEEK_OPEN of their height) and the
# lines go, then they close again.
LID_HALF_WIDTH, LID_RISE, LID_DROP, LID_LIFT, LID_R = 0.2, 0.16, 0.06, 0.01, 0.035
PEEK_FROM, PEEK_TO = OPEN_AT + 0.4, OPEN_AT + OPEN_IN + OPEN_HOLD + 0.4
PEEK_EASE = 0.15
PEEK_OPEN = 0.3


def wrap_ring(y_share):
    """(y, half width, half depth) of the wrap at a share 0 (top) to 1 (bottom)."""
    ys = np.linspace(0, 1, len(WRAP))
    return [float(np.interp(y_share, ys, [r[i] for r in WRAP])) for i in range(3)]


def wrap_point(side, deg, y_share, scale=1.0):
    """A point on the wrap: `deg` round from the front towards `side` (+1 right, -1 left)."""
    y, ax, az = wrap_ring(y_share)
    a = math.radians(deg)
    return np.array([side * math.sin(a) * ax * scale, y, -math.cos(a) * az * scale])


def bottom_share(deg):
    """How far down the wing goes at `deg`: scalloped up between the ridges."""
    edges = (FRONT_R,) + RIDGES + (BACK,)
    for a, b in zip(edges, edges[1:]):
        if a <= deg <= b:
            f = (deg - a) / (b - a)
            return 1.0 - SCALLOP * math.sin(math.pi * f)
    return 1.0


def wing_shell(side, front, scale):
    """One wing: a thin curved shell from BACK round to `front` degrees."""
    us = np.linspace(front, BACK, 40)
    vs = np.linspace(0, 1, 18)
    outer, inner = [], []
    for u in us:
        bottom = bottom_share(u)
        for v in vs:
            p = wrap_point(side, u, v * bottom, scale)
            centre = np.array([0, p[1], 0.02])
            n = p - centre
            n = n / (np.linalg.norm(n) + 1e-9)
            outer.append(p)
            inner.append(p - n * MEMBRANE)
    nu, nv = len(us), len(vs)
    verts = np.array(outer + inner)
    faces = []

    def idx(i, j, layer):
        return layer * nu * nv + i * nv + j
    for i in range(nu - 1):
        for j in range(nv - 1):
            a, b, c, d = idx(i, j, 0), idx(i + 1, j, 0), idx(i + 1, j + 1, 0), idx(i, j + 1, 0)
            faces += [(a, b, c), (a, c, d)]
            a, b, c, d = idx(i, j, 1), idx(i + 1, j, 1), idx(i + 1, j + 1, 1), idx(i, j + 1, 1)
            faces += [(a, c, b), (a, d, c)]
    # Close the four edges.
    rims = [[(i, 0) for i in range(nu)], [(i, nv - 1) for i in range(nu)],
            [(0, j) for j in range(nv)], [(nu - 1, j) for j in range(nv)]]
    for rim in rims:
        for (i0, j0), (i1, j1) in zip(rim, rim[1:]):
            a, b = idx(i0, j0, 0), idx(i1, j1, 0)
            c, d = idx(i1, j1, 1), idx(i0, j0, 1)
            faces += [(a, b, c), (a, c, d)]
    m = trimesh.Trimesh(verts, np.array(faces), process=True)
    m.fix_normals()
    return m


def wing_bones_and_rim(side, front, scale):
    lift = MEMBRANE + 0.01
    def on(deg, share):
        return wrap_point(side, deg, share, scale * (1 + lift))
    shares = np.linspace(0.02, 1.0, 9)
    # The forearm along the front edge, the finger ridges, a thumb at the bottom.
    bones = [kit.tube([on(front + 4, s) for s in shares], BONE_R * 1.3, sections=6)]
    for r in RIDGES:
        bones.append(kit.tube([on(r, s * bottom_share(r)) for s in shares[2:]], BONE_R, sections=6))
    thumb_base = on(front + 4, 0.97)
    bones.append(kit.tube([thumb_base, thumb_base + (side * 0.05, -0.16, -0.06)], BONE_R * 1.1, sections=6))
    degs = np.linspace(front, BACK, 28)
    rim = kit.tube([on(front, s) for s in shares] + [on(d, bottom_share(d)) for d in degs], RIM_R, sections=5)
    return kit.util_concat(bones), rim


def head_parts():
    """The flying bat's head, turned upside down (ears down), looking out."""
    src = bat.head_parts()
    names = ["Head", "Snout", "Ears", "EarsInner", "EarsLine", "Eyes", "Glints", "Nose", "Mouth"]
    centre = np.array(bat.HEAD_C)
    # Closed eyes (Wylie, build 27F): a "U" line where each eye is, the right
    # way up on screen, so drawn upside down (a hump) on the upright head.
    lids = []
    for side in (1, -1):
        ex, ey = bat.EYE[0] * side, bat.EYE[1]
        pts = []
        for u in np.linspace(-1, 1, 9):
            x = ex + u * LID_HALF_WIDTH
            y = ey - LID_DROP + LID_RISE * (1 - u * u)
            pts.append(bat.on_surface(bat.HEAD_C, bat.HEAD_R, x, y, LID_LIFT))
        lids.append(kit.tube(pts, LID_R, sections=5))
    src["EyeLines"] = kit.util_concat(lids)
    names.append("EyeLines")
    out = {}
    for n in names:
        m = src[n].copy()
        m.apply_translation(-centre)
        m.apply_transform(trimesh.transformations.rotation_matrix(math.pi, (0, 0, 1)))
        m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(HEAD_TILT), (1, 0, 0)))
        m.apply_translation(HEAD_AT)
        out[n] = m
    return out


def legs():
    parts = []
    for side in (1, -1):
        foot = np.array([side * FOOT_X, 0.0, 0.05])
        hip = np.array([side * FOOT_X * 0.85, HIP_Y, 0.08])
        knee = (foot + hip) / 2 + (side * 0.05, 0, 0.08)
        parts.append(kit.tube([hip, knee, foot], bat.LEG_R, sections=8))
        for k in (-1, 0, 1):   # toes hooked over the branch, front to back
            parts.append(kit.tube([foot, foot + (0.06 * k, 0.12, -0.08), foot + (0.07 * k, 0.16, 0.05)], 0.035, sections=5))
    return kit.util_concat(parts)


def build():
    parts = head_parts()
    body = kit.ellipsoid(BODY_C, BODY_R, rings=14, segments=20)
    parts["Body"] = body
    parts["Legs"] = legs()
    parts["LegsLine"] = kit.outline_shell(parts["Legs"], KEYLINE_W * 0.7)
    parts["Line"] = kit.util_concat([kit.outline_shell(m, KEYLINE_W) for m in (body, parts["Head"], parts["Snout"])])
    colours = {"Body": YELLOW, "Head": YELLOW, "Snout": OLIVE, "Ears": OLIVE, "EarsInner": BONE, "EarsLine": LINE,
               "Eyes": BLACK, "Glints": WHITE, "Nose": BLACK, "Mouth": BLACK, "Legs": OLIVE, "LegsLine": LINE,
               "Line": LINE, "EyeLines": BLACK}
    for side, tag, front, scale in ((1, "R", FRONT_R, OVER), (-1, "L", FRONT_L, 1.0)):
        parts["Wing" + tag] = wing_shell(side, front, scale)
        bones, rim = wing_bones_and_rim(side, front, scale)
        parts["Bone" + tag] = bones
        parts["WingLine" + tag] = rim
        colours["Wing" + tag], colours["Bone" + tag], colours["WingLine" + tag] = OLIVE, BONE, LINE

    n = int(round(LOOP * FPS))
    times = [i / FPS for i in range(n + 1)]

    def rock(t):
        local = t % ROCK_EVERY
        if local > ROCK_SECONDS:
            return 0.0
        fade = math.exp(-local / ROCK_FADE * math.log(3))
        end = 1 - (local / ROCK_SECONDS) ** 4
        return ROCK_DEG * fade * end * math.sin(2 * math.pi * local / ROCK_PERIOD)

    def opened(t):
        local = t - OPEN_AT
        if local <= 0 or local >= OPEN_IN + OPEN_HOLD + OPEN_OUT:
            return 0.0
        if local < OPEN_IN:
            f = local / OPEN_IN
        elif local < OPEN_IN + OPEN_HOLD:
            f = 1.0
        else:
            f = 1 - (local - OPEN_IN - OPEN_HOLD) / OPEN_OUT
        return f * f * (3 - 2 * f)

    def quat(m):
        q = trimesh.transformations.quaternion_from_matrix(m)   # w, x, y, z
        return [round(float(q[1]), 5), round(float(q[2]), 5), round(float(q[3]), 5), round(float(q[0]), 5)]

    all_keys = [[round(t / LOOP, 5), [0, 0, 0], [1, 1, 1], round(rock(t), 3)] for t in times]
    moving = [{"parts": "all", "hinge": [0, 0, 0], "axis": [0, 0, 1], "linear": True, "keys": all_keys}]
    for side, tag in ((1, "R"), (-1, "L")):
        # Each wing opens about a line down its back, behind the body, so no
        # part of it swings in through the body.
        hinge = [side * 0.05, WRAP[0][0] - 0.15, WRAP[2][2] * OVER + 0.05]
        keys = []
        for t in times:
            f = opened(t)
            out = trimesh.transformations.rotation_matrix(math.radians(-side * OPEN_OUT_DEG * f), (0, 1, 0))
            lift = trimesh.transformations.rotation_matrix(math.radians(side * OPEN_LIFT_DEG * f), (0, 0, 1))
            keys.append([round(t / LOOP, 5), [0, 0, 0], [1, 1, 1], quat(lift @ out)])
        moving.append({"parts": ["Wing" + tag, "Bone" + tag, "WingLine" + tag], "hinge": hinge, "linear": True,
                       "keys": keys})
    # The eyes' peek: shown (opacity) and squashed to a crack about their
    # middle line, the U lines hidden while they are open.
    eye_mid = [round(float(v), 4) for v in parts["Eyes"].bounds.mean(axis=0)]

    def peek(t):
        if t <= PEEK_FROM or t >= PEEK_TO:
            return 0.0
        return min(1.0, (t - PEEK_FROM) / PEEK_EASE, (PEEK_TO - t) / PEEK_EASE)
    eye_keys, lid_keys = [], []
    for t in times:
        f = peek(t)
        eye_keys.append([round(t / LOOP, 5), [0, 0, 0], [1, round(PEEK_OPEN * max(f, 0.05), 4), 1], 0, round(f, 3)])
        lid_keys.append([round(t / LOOP, 5), [0, 0, 0], [1, 1, 1], 0, round(1 - f, 3)])
    moving.append({"parts": ["Eyes", "Glints"], "hinge": eye_mid, "linear": True, "keys": eye_keys})
    moving.append({"parts": ["EyeLines"], "hinge": eye_mid, "linear": True, "keys": lid_keys})
    extras = {"moving": moving, "loopSeconds": LOOP, "rockEvery": ROCK_EVERY, "openAt": OPEN_AT,
              "openSeconds": OPEN_IN + OPEN_HOLD + OPEN_OUT, "motionFrames": n,
              "motionView": {"azimuth": -30, "elevation": 8}, "previewViews": {"three-quarter": {"azimuth": -30, "elevation": 8}},
              "previewBackground": "#cfe3f2"}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
