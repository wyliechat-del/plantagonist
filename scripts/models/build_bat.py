"""Builds the flying Bat (Wylie's brief, build 27A, 2026-12-21). The last
creature, meant to be extra cute with a great flying action. References: a
slow motion clip of a bat in flight (wings spread wide and sweep down, then
fold at the wrist and lift on the way up; legs trail behind) and a photo of
a pale fruit bat (big round head, rounded ears, finger bones in the wings).

Usage (from the repo root):
  python3 scripts/models/build_bat.py models/creatures/Bat.glb

Front is -Z. The model's origin is the middle of the body: the game flies it
about 6 studs up (the top of a level 2 plant). Wingspan about 8 studs (my
pick, on the Large 3.5 stud block).

Colours (Wylie): body and head f4e260; wings, ears, snout and legs 7f752a;
black eyes with a white glint. My picks: finger and arm bones a darker
shade of the wing colour, inner ears the same darker shade, black nose pad
and mouth, black keyline as on the other creatures.

Each wing is two flat panels that turn about their own seams, so the
membrane never tears open:
  inner panel (body side to wrist and the last finger) flaps about the line
    from the shoulder to the ankle (where the wing meets the leg);
  outer panel (the hand: wrist to the finger tips) also folds about the last
    finger, the seam with the inner panel.

Motion (keys: [time 0..1, offset, scale, quaternion [x, y, z, w]], each wing
part turning about the shoulder):
  Normal (always, NORMAL_STROKES x STROKE_SECONDS + GLIDE_SECONDS; one stroke
  and a 1 s glide until build 27F): round strokes (the
  arm spins round the shoulder with the wing folded: under the body,
  forward, up over the head, back; then it stretches out wide), then a 1 s
  glide on the outstretched wings with the hands drooping (tips below the
  elbows), and repeat. Keys carry a scale too: the membrane gathers towards
  the arm while folded. The body bobs with each downstroke and
  sinks a little in the glide.
  "onEvent": "flee" (Wylie): 3 quicker strokes while it climbs to
  twice its height (FLEE_RISE studs up, preview only: the game moves the
  bat), then a 2 s glide back down to its normal height. The game plays
  the screech at the start.

Parts:
  Body, Head, Snout             f4e260 body and head; 7f752a snout
  Ears, EarsInner, EarsLine     7f752a ears, darker inner ears, keyline; they tilt back
                                in the wind while gliding
  Eyes, Glints, Nose, Mouth     black eyes, white glints, black nose and mouth
  Legs, LegsLine                7f752a legs and little feet trailing behind, their keyline;
                                they swing a little with each stroke
  Line                          keyline round body, head, snout
  WingInR/L, WingOutR/L         7f752a wing panels (inner, hand)
  BoneInR/L, BoneOutR/L         darker arm and finger bones
  WingLineInR/L, WingLineOutR/L black rims round the wing edges
"""
import math
import sys

import numpy as np
import trimesh

sys.path.insert(0, __import__("os").path.dirname(__file__))
import creature_kit as kit  # noqa: E402

YELLOW = (0xF4, 0xE2, 0x60, 255)
OLIVE = (0x7F, 0x75, 0x2A, 255)
BONE = (0x5C, 0x54, 0x1C, 255)      # my pick: darker shade of 7f752a
BLACK = (20, 20, 20, 255)
WHITE = (255, 255, 255, 255)
LINE = (0, 0, 0, 255)

KEYLINE_W = 0.035

# ---- Body (studs) ----
BODY_C, BODY_R = (0.0, -0.02, 0.2), (0.64, 0.62, 0.88)
HEAD_C, HEAD_R = (0.0, 0.22, -0.9), (0.82, 0.74, 0.74)
SNOUT_C, SNOUT_R = (0.0, -0.02, -1.55), (0.34, 0.26, 0.28)
EYE = (0.37, 0.36)                  # x, y of each eye on the head's front
EYE_R = (0.25, 0.29, 0.14)
GLINT_R, GLINT2_R = 0.075, 0.035
EAR_C, EAR_R = (0.5, 0.92, -0.82), (0.34, 0.56, 0.13)
EAR_TILT, EAR_TURN = 28, 18          # degrees out to the side, turned to face forward-out
HIP, KNEE, ANKLE = (0.32, -0.28, 0.85), (0.44, -0.24, 1.4), (0.5, -0.06, 1.85)
LEG_R = 0.085

# ---- Wing, right side (x, z); its plane holds the shoulder and the ankle ----
S = (0.5, -0.35)        # shoulder
E = (1.5, 0.2)          # elbow
W = (2.4, -0.55)        # wrist
THUMB = (2.5, -0.82)
J = (3.4, -0.72)        # leading edge finger joint
T3 = (4.25, 0.05)       # wing tip
T4 = (3.9, 1.15)
T5 = (2.85, 1.8)        # last finger tip: the seam between the panels
A = (0.5, 1.85)         # ankle
SCALLOP = 0.22          # how far each trailing edge curves in between tips
MEMBRANE = 0.05
ARM_R, FINGER_R, RIM_R = 0.075, 0.045, 0.03
S_Y, A_Y = 0.15, ANKLE[1]


def wing_y(z):
    return S_Y + (z - S[1]) * (A_Y - S_Y) / (A[1] - S[1])


def p3(pt):
    return np.array([pt[0], wing_y(pt[1]), pt[1]])


def scallop(a, b, n=8):
    """Trailing edge between two finger tips, curving in towards the body."""
    a, b = np.array(a), np.array(b)
    mid = (a + b) / 2
    d = b - a
    inward = np.array([-d[1], d[0]]) / np.linalg.norm(d)
    if np.dot(inward, np.array(W) - mid) < 0:
        inward = -inward
    c = mid + inward * SCALLOP * np.linalg.norm(d)
    return [tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * c + t * t * b) for t in np.linspace(0, 1, n)]


def panel(outline):
    """A flat wing panel in the wing plane from (x, z) points."""
    m = kit.flat_shape([(x, z) for x, z in outline], MEMBRANE)
    # flat_shape lies in (u, v, thickness) = (x, z, y): put it into the plane.
    v = m.vertices.copy()
    m.vertices = np.c_[v[:, 0], wing_y(v[:, 1]) + v[:, 2], v[:, 1]]
    m.fix_normals()
    return m


def edge_tube(points, r):
    return kit.tube([p3(p) for p in points], r, sections=6)


def right_wing():
    trail_hand = scallop(T3, T4)[:-1] + scallop(T4, T5)
    trail_in = scallop(T5, A)
    inner = panel([S, W] + trail_in)
    outer = panel([W, J, T3] + trail_hand)
    bones_in = edge_tube([S, E, W], ARM_R)
    bones_out = kit.util_concat([edge_tube([W, J, T3], FINGER_R), edge_tube([W, T4], FINGER_R),
                                 edge_tube([W, T5], FINGER_R), edge_tube([W, THUMB], FINGER_R * 1.2)])
    line_in = kit.util_concat([edge_tube([S, W], RIM_R), edge_tube(trail_in, RIM_R)])
    line_out = edge_tube([T3] + trail_hand, RIM_R)
    return inner, outer, bones_in, bones_out, line_in, line_out


kit.util_concat = trimesh.util.concatenate


def on_surface(centre, radii, x, y, lift=0.0):
    """Front surface point (smallest z) of an ellipsoid at (x, y)."""
    cx, cy, cz = centre
    rx, ry, rz = radii
    k = 1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
    z = cz - rz * math.sqrt(max(k, 0.0))
    return np.array([x, y, z - lift])


def head_parts():
    body = kit.ellipsoid(BODY_C, BODY_R, rings=12, segments=20)
    head = kit.ellipsoid(HEAD_C, HEAD_R, rings=14, segments=22)
    snout = kit.ellipsoid(SNOUT_C, SNOUT_R, rings=10, segments=16)
    ears, inner = [], []
    for side in (1, -1):
        ear = kit.ellipsoid((0, 0, 0), EAR_R, rings=10, segments=16)
        cup = kit.ellipsoid((0, -0.04, -0.1), (EAR_R[0] * 0.68, EAR_R[1] * 0.72, 0.06), rings=8, segments=14)
        for m in (ear, cup):
            m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(-EAR_TILT * side), (0, 0, 1)))
            m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(EAR_TURN * side), (0, 1, 0)))
            m.apply_translation((EAR_C[0] * side, EAR_C[1], EAR_C[2]))
        ears.append(ear)
        inner.append(cup)
    eyes, glints = [], []
    for side in (1, -1):
        p = on_surface(HEAD_C, HEAD_R, EYE[0] * side, EYE[1]) + (0, 0, 0.07)
        eyes.append(kit.ellipsoid(p, EYE_R, rings=10, segments=16))
        front = p[2] - EYE_R[2]
        glints.append(kit.ellipsoid((p[0] + 0.08 * side, p[1] + 0.1, front + 0.03), (GLINT_R,) * 3, rings=6, segments=10))
        glints.append(kit.ellipsoid((p[0] - 0.06 * side, p[1] - 0.1, front + 0.035), (GLINT2_R,) * 3, rings=4, segments=8))
    nose_p = on_surface(SNOUT_C, SNOUT_R, 0, SNOUT_C[1] + 0.1)
    nose = kit.ellipsoid(nose_p + (0, 0, 0.01), (0.12, 0.075, 0.05), rings=6, segments=12)
    mouth_pts = [on_surface(SNOUT_C, SNOUT_R, x, y, -0.01) for x, y in
                 ((-0.17, -0.1), (-0.09, -0.17), (0.0, -0.12), (0.09, -0.17), (0.17, -0.1))]
    mouth = kit.tube(mouth_pts, 0.022, sections=5)
    legs = []
    for side in (1, -1):
        s = np.array([side, 1, 1])
        legs.append(kit.tube([np.array(HIP) * s, np.array(KNEE) * s, np.array(ANKLE) * s], LEG_R, sections=8))
        for k in (-1, 0, 1):   # three little toes curling down behind the ankle
            a = np.array(ANKLE) * s
            legs.append(kit.tube([a, a + (0.07 * k * side, -0.05, 0.16), a + (0.09 * k * side, -0.14, 0.2)], 0.035, sections=5))
    legs = kit.util_concat(legs)
    ears = kit.util_concat(ears)
    line = kit.util_concat([kit.outline_shell(m, KEYLINE_W) for m in (body, head, snout)])
    return {
        "Body": body, "Head": head, "Snout": snout, "Ears": ears, "EarsInner": kit.util_concat(inner),
        "EarsLine": kit.outline_shell(ears, KEYLINE_W),
        "Eyes": kit.util_concat(eyes), "Glints": kit.util_concat(glints), "Nose": nose, "Mouth": mouth,
        "Legs": legs, "LegsLine": kit.outline_shell(legs, KEYLINE_W * 0.7), "Line": line,
    }


# ---- Motion ----
# v4 (Wylie, with a drawing; v5: stretched out fully at 1 o'clock): a round stroke. The arm bone spins round the
# shoulder in a circle seen from the side, and the folded wing follows it:
# under the body, forward, up over the head, back, then it stretches out
# wide and the bat glides on it for GLIDE_SECONDS. The wing tips hang lower
# than the elbows (the hand droops at the wrist).
# A stroke as keys: (share of the stroke, flap degrees (+ raises the wing
# about the line from shoulder to ankle; -90 hangs it straight down),
# circle degrees (turn about the line across the shoulders: from hanging
# down, 90 is forward, 180 up over the head, 270 back), hand degrees (- bends
# the tip down and in, + up and back), fold (how far the membrane is
# gathered towards the arm: 1 open, smaller narrower)). Eased round
# through the keys.
STROKE = (
    (0.0, 4.0, 0.0, -18.0, 1.0),       # stretched out wide (the glide pose)
    (0.16, -60.0, 15.0, -90.0, 0.6),   # folding, going under the body
    (0.4, -60.0, 110.0, -120.0, 0.4),  # forward, past the face
    (0.58, -60.0, 180.0, -80.0, 0.6),  # up over the head
    (0.72, -55.0, 215.0, -18.0, 1.0),  # fully stretched out at 1 o'clock (Wylie v5)
    (1.0, 4.0, 360.0, -18.0, 1.0),     # swept back and down, out wide
)
STROKE_SECONDS = 0.75                # build 27F (Wylie: lazy at 10 st/s): 2 slightly quicker strokes
NORMAL_STROKES = 2                   # strokes before each glide (1 until build 27F)
GLIDE_SECONDS = 0.6                  # and a shorter glide (1.0 until build 27F)
GLIDE_WOBBLE = 3.0
BOB = 0.3                           # body lift while the wing goes under and forward (studs)
DIP = 0.12                          # and drop while it goes over and back
EAR_BACK = 22.0                     # ears tilt back in the wind while gliding (degrees, Wylie v5)
EAR_EASE = 0.3                      # seconds to tilt back and to come up again
EAR_HINGE = (0.0, 0.75, -0.82)      # on the line across both ear roots
LEG_SWING = 12.0                    # legs swing with the stroke (degrees)
FLEE_STROKES = 3
FLEE_STROKE_SECONDS = 0.55
FLEE_RISE = 6.0                     # twice a 6 stud flying height
FLEE_GLIDE = 2.0
FPS = 50


def timeline(strokes, stroke_s, glide_s):
    return [("stroke", stroke_s)] * strokes + [("glide", glide_s)]


def smooth(keys, u, col):
    """Catmull-Rom through the stroke keys (ends held), so the wing moves round."""
    i = 0
    while i < len(keys) - 2 and u > keys[i + 1][0]:
        i += 1
    p0, p1, p2 = keys[max(i - 1, 0)][col], keys[i][col], keys[i + 1][col]
    p3_ = keys[min(i + 2, len(keys) - 1)][col]
    f = (u - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
    f = min(1.0, max(0.0, f))
    return 0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3_) * f * f
                  + (-p0 + 3 * p1 - 3 * p2 + p3_) * f ** 3)


def sample(line, t):
    """Pose (flap, circle, hand, fold), piece kind, share through the piece, at time t."""
    for k, (kind, secs) in enumerate(line):
        if t <= secs or k == len(line) - 1:
            u = min(1.0, t / secs)
            if kind == "glide":
                g = STROKE[0]
                return (g[1] + GLIDE_WOBBLE * math.sin(2 * math.pi * u), 0.0, g[3], 1.0), kind, u
            flap, circle, hand, fold = (smooth(STROKE, u, c) for c in (1, 2, 3, 4))
            return (flap, circle, hand, min(1.0, fold)), kind, u
        t -= secs
    raise AssertionError


def rot(deg, axis, point):
    return trimesh.transformations.rotation_matrix(math.radians(deg), axis, point)


def quat(m):
    w, x, y, z = trimesh.transformations.quaternion_from_matrix(m)
    return [round(float(x), 5), round(float(y), 5), round(float(z), 5), round(float(w), 5)]


def frames(total):
    n = int(round(total * FPS))
    return [(i / n, total * i / n) for i in range(n + 1)]


def wing_keys(line, total, side, outer):
    """Keys for one wing part (right side = 1) about the shoulder: the
    membrane gathered towards the arm (scale along the body, about the
    shoulder), the hand turned about its seam, the wing flapped and spun
    round the shoulder."""
    s = p3(S) * (side, 1, 1)
    a = p3(A) * (side, 1, 1)
    flap_axis = (a - s) / np.linalg.norm(a - s)
    keys = []
    for u, t in frames(total):
        (flap, circle, hand, fold), _, _ = sample(line, t)
        gather = np.diag([1.0, 1.0, fold, 1.0])
        gather[:3, 3] = s - np.diag([1.0, 1.0, fold]) @ s
        m = rot(circle, (1, 0, 0), s) @ rot(flap * side, flap_axis, s)
        if outer:
            w = gather[:3, :3] @ (p3(W) * (side, 1, 1)) + gather[:3, 3]
            t5 = gather[:3, :3] @ (p3(T5) * (side, 1, 1)) + gather[:3, 3]
            fold_axis = (t5 - w) / np.linalg.norm(t5 - w)
            tip = gather[:3, :3] @ (p3(T3) * (side, 1, 1)) + gather[:3, 3]
            sign = 1 if (rot(10, fold_axis, w) @ np.r_[tip, 1])[1] > tip[1] else -1
            m = m @ rot(hand * sign, fold_axis, w)
        m = m @ gather
        # The page and the game build each part's move as position, turn
        # and scale about the hinge: x' = s + o + R (scale (x - s)).
        o = (m @ np.r_[s, 1])[:3] - s
        keys.append([round(u, 5), [round(float(v), 4) for v in o], [1, 1, round(fold, 4)], quat(m[:3, :3] @ np.diag([1, 1, 1 / fold]))])
    return keys


def leg_keys(line, total):
    """The legs swing a little with the stroke (turn about +x at the hips)."""
    keys = []
    for u, t in frames(total):
        (_, circle, _, _), _, _ = sample(line, t)
        keys.append([round(u, 5), [0, 0, 0], [1, 1, 1], round(LEG_SWING * math.sin(math.radians(circle)), 3)])
    return keys


def ear_keys(line, total):
    """Ears tilt back (turn about +x at their roots) while gliding."""
    keys = []
    for u, t in frames(total):
        _, kind, v = sample(line, t)
        back = 0.0
        if kind == "glide":
            secs = line[-1][1]
            g = v * secs
            e = min(1.0, g / EAR_EASE, (secs - g) / EAR_EASE)
            back = EAR_BACK * (1 - math.cos(math.pi * max(0.0, e))) / 2
        keys.append([round(u, 5), [0, 0, 0], [1, 1, 1], round(back, 3)])
    return keys


def body_keys(line, total, rise=0.0):
    """Up while the wings go under and forward, down a little while they go
    over and back; in the flee it also climbs `rise` over the strokes and
    glides back down (preview only: the game moves the bat)."""
    keys = []
    stroke_time = sum(secs for kind, secs in line if kind == "stroke")
    for u, t in frames(total):
        _, kind, v = sample(line, t)
        y = 0.0
        if kind == "stroke":
            y = BOB * math.sin(math.pi * min(1.0, v / 0.5)) - DIP * math.sin(math.pi * max(0.0, (v - 0.5) / 0.5))
            y += rise * (1 - math.cos(math.pi * t / stroke_time)) / 2
        elif rise:
            g = (t - stroke_time) / (total - stroke_time)
            y = rise * (1 + math.cos(math.pi * g)) / 2
        keys.append([round(u, 5), [0, round(y, 4), 0], [1, 1, 1], [0, 0, 0, 1]])
    return keys


def build():
    parts = head_parts()
    colours = {"Body": YELLOW, "Head": YELLOW, "Snout": OLIVE, "Ears": OLIVE, "EarsInner": BONE, "EarsLine": LINE,
               "Eyes": BLACK, "Glints": WHITE, "Nose": BLACK, "Mouth": BLACK, "Legs": OLIVE, "LegsLine": LINE, "Line": LINE}
    inner, outer, bones_in, bones_out, line_in, line_out = right_wing()
    for side, tag in ((1, "R"), (-1, "L")):
        for name, m, col in (("WingIn", inner, OLIVE), ("WingOut", outer, OLIVE), ("BoneIn", bones_in, BONE),
                             ("BoneOut", bones_out, BONE), ("WingLineIn", line_in, LINE), ("WingLineOut", line_out, LINE)):
            parts[name + tag] = m if side == 1 else kit.mirror_x(m)
            colours[name + tag] = col

    normal = timeline(NORMAL_STROKES, STROKE_SECONDS, GLIDE_SECONDS)
    loop = NORMAL_STROKES * STROKE_SECONDS + GLIDE_SECONDS
    flee = timeline(FLEE_STROKES, FLEE_STROKE_SECONDS, FLEE_GLIDE)
    flee_s = FLEE_STROKES * FLEE_STROKE_SECONDS + FLEE_GLIDE
    moving = [
        {"parts": "all", "hinge": [0, 0, 0], "linear": True, "stillDuring": ["flee"],
         "keys": body_keys(normal, loop)},
        {"parts": "all", "hinge": [0, 0, 0], "linear": True, "onEvent": "flee", "previewRise": FLEE_RISE,
         "keys": body_keys(flee, flee_s, rise=FLEE_RISE)},
    ]
    ears = ["Ears", "EarsInner", "EarsLine"]
    moving.append({"parts": ears, "hinge": list(EAR_HINGE), "axis": [1, 0, 0], "linear": True, "stillDuring": ["flee"],
                   "keys": ear_keys(normal, loop)})
    moving.append({"parts": ears, "hinge": list(EAR_HINGE), "axis": [1, 0, 0], "linear": True, "onEvent": "flee",
                   "keys": ear_keys(flee, flee_s)})
    legs = ["Legs", "LegsLine"]
    moving.append({"parts": legs, "hinge": list(HIP), "axis": [1, 0, 0], "linear": True, "stillDuring": ["flee"],
                   "keys": leg_keys(normal, loop)})
    moving.append({"parts": legs, "hinge": list(HIP), "axis": [1, 0, 0], "linear": True, "onEvent": "flee",
                   "keys": leg_keys(flee, flee_s)})
    for side, tag in ((1, "R"), (-1, "L")):
        hinge = [round(float(v), 4) for v in p3(S) * (side, 1, 1)]
        for is_outer, names in ((False, ["WingIn", "BoneIn", "WingLineIn"]), (True, ["WingOut", "BoneOut", "WingLineOut"])):
            group = [n + tag for n in names]
            moving.append({"parts": group, "hinge": hinge, "linear": True, "stillDuring": ["flee"],
                           "keys": wing_keys(normal, loop, side, is_outer)})
            moving.append({"parts": group, "hinge": hinge, "linear": True, "onEvent": "flee",
                           "keys": wing_keys(flee, flee_s, side, is_outer)})
    extras = {"moving": moving, "loopSeconds": round(loop, 3), "eventSeconds": {"flee": round(flee_s, 3)},
              "strokeSeconds": STROKE_SECONDS, "strokes": NORMAL_STROKES, "glideSeconds": GLIDE_SECONDS,
              "fleeRise": FLEE_RISE, "motionFrames": int(round(loop * 25)), "eventFrames": {"flee": int(round(flee_s * 25))},
              "motionView": {"azimuth": -35, "elevation": 18}, "eventViews": {"flee": {"azimuth": -60, "elevation": 10, "zoom": 2.2}},
              "previewViews": {"three-quarter": {"azimuth": -35, "elevation": 22}},
              "previewBackground": "#cfe3f2"}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"], "loop", extras["loopSeconds"], "flee", extras["eventSeconds"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
