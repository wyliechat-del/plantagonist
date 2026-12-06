"""Builds the Snail from Wylie's drawings (models/creatures/art/snail-*.png):
a red shell with a star spiral pressed into both sides, a tan body that
rises into a neck at the front, two eye stalks with white eyes, a small
"^" mouth and a black keyline.

Usage (from the repo root):
  python3 scripts/models/build_snail.py models/creatures/Snail.glb

Measured from the colour side view in pixels (as shown at 1440 px across):
the shell is a circle of radius 420 round (717, 545), the ground is at
y 1165. The snail is LENGTH studs from the eyes to the tail tip. Front is -Z.
Needs `pip install manifold3d` for the pressed-in spiral.

Motion:
  Crawl (while moving): the body stretches longer and flatter and back,
  the head parts riding on its front.
  "onEvent": "fright": the snail hops, the body pulls into the shell, a
  black half circle hole shows at the bottom front of the shell with just
  the eyes in it, the shell shakes for SHAKE_SECONDS, then the body comes
  back out (Wylie). Keys: [time 0..1, offset, scale, turn about axis, opacity].

Parts:
  Shell       red shell
  Groove      black inside of the pressed-in star spiral
  Body        tan body and neck
  Stalks      tan eye stalks
  Eyes        white eyes
  Outline     black keyline round shell, body, stalks and eyes, plus pupils and mouth
  BodyRim     black keyline round the body (stretches with it)
  Hole        black half circle hole (hidden until the fright)
  HoleEyes    white eyes in the hole (hidden until the fright)
  HolePupils  their pupils (hidden until the fright)
"""
import math
import sys

import numpy as np

import creature_kit as kit

LENGTH = 3.0                 # studs, eyes to tail tip
PX = LENGTH / (1345 - 60)    # studs per drawing pixel
KEYLINE_W = 0.03
GROUND = 1165
SHELL = (717, 545, 420)      # centre x, y and radius (px)
SHELL_WIDE = 0.62            # shell half thickness, as a share of its radius (front view)
GROOVE_R = 30.6              # px, half width of the spiral groove (Wylie: 90% of the last one)
GROOVE_DEPTH = 20            # px, how deep it is pressed in

SHELL_RED = (165, 27, 17, 255)    # a51b11 (Wylie)
BODY_TAN = (169, 138, 100, 255)   # a98a64 (Wylie)
SPIRAL_ORANGE = (239, 119, 0, 255)   # ef7700 (Wylie)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)

LOOP_SECONDS = 1.2           # one crawl stretch
STRETCH = 1.3                # body length at the longest, as a share
STALK_SHORT = 0.6            # stalk length when the body is longest (Wylie)
FLATTEN = 0.93               # body height at the longest, as a share
HOP = 0.5                    # studs, the fright hop
HOP_SECONDS = 0.4            # the game's fright hop (Creatures.frightHopSeconds)
SHAKE_SECONDS = 2.5          # Wylie
OUT_SECONDS = 0.5            # coming back out
SHAKE = 5                    # degrees the shell rocks while it shakes
SHAKES = 25                  # rocks in the shake

# Body spine, head to tail, side view px: (x, y, half thickness in the side
# view, half width sideways).
SPINE = [(190, 560, 25, 70), (190, 600, 40, 105), (192, 700, 50, 120), (225, 800, 75, 130),
         (285, 900, 105, 140), (380, 990, 130, 145), (500, 1030, 135, 145), (650, 1050, 110, 140),
         (800, 1035, 95, 130), (1000, 1005, 70, 115), (1200, 951, 61, 95), (1300, 930, 52, 75),
         (1345, 912, 22, 35)]
STALKS = ((0.8, 190, 570), (127, 110, 295))   # base (share of neck half width, x, y), eye (x out px, x, y)
EYE_R = 50
# Wylie: the eye sits on the front of the stalk's tip, not centred on it, so
# the stalk meets the eye low at its back (share of EYE_R, forward and up).
EYE_ON_TIP = (0.6, 0.3)
PUPIL = 0.5                  # pupil size, share of the eye
MOUTH = [(-35, 755), (-15, 725), (0, 715), (15, 725), (35, 755)]   # front view px from the middle, y side view

# The star spiral (side view px), one line from the open end of the
# spiral round into the star.
# Traced from Wylie's second reference (art/snail-spiral-reference.png):
# shell centre (765, 1255), radius 445 there, scaled onto SHELL.
REF = (765, 1255, 445)
SPIRAL_REF = [(452, 1135), (432, 1250), (445, 1350), (480, 1450), (540, 1530), (620, 1580), (720, 1597),
              (820, 1585), (900, 1550), (970, 1490), (1015, 1410), (1040, 1320), (1042, 1240), (1030, 1170),
              (1000, 1100), (950, 1040), (880, 995), (800, 982), (720, 990), (650, 1025), (600, 1080),
              (575, 1150), (572, 1210), (578, 1255)]
STAR_REF = [(595, 1272), (700, 1290), (710, 1390), (783, 1335), (862, 1358), (850, 1275), (888, 1183),
            (800, 1183), (750, 1123), (712, 1200), (670, 1223)]


def from_ref(pts):
    k = SHELL[2] / REF[2]
    return [(SHELL[0] + (x - REF[0]) * k, SHELL[1] + (y - REF[1]) * k) for x, y in pts]


# Wylie: the bottom of the outer arc came too low; squeeze the part below
# the middle up by ARC_TIGHTEN.
ARC_TIGHTEN = 0.85
SPIRAL_REF = [(x, y if y <= REF[1] else REF[1] + (y - REF[1]) * ARC_TIGHTEN) for x, y in SPIRAL_REF]
SPIRAL, STAR = from_ref(SPIRAL_REF), from_ref(STAR_REF)

HOLE_R = 0.85                # hole radius, share of the shell's half thickness
HOLE_EDGE = 1.0              # the hole's flat edge, share of the shell radius below its middle (Wylie: down to the bottom)


def p(x, y, side=0.0):
    """Side view pixel to model space (x sideways in studs)."""
    return np.array([side, (GROUND - y) * PX, (x - SHELL[0]) * PX])


def shell_dims():
    cx, cy, r = SHELL
    return p(cx, cy), r * PX * SHELL_WIDE, r * PX


def on_shell(y, z, side, lift=0.0):
    """Point on the shell's side (x = side * ...) at height y and depth z."""
    c, a, b = shell_dims()
    k = 1 - ((y - c[1]) / b) ** 2 - ((z - c[2]) / b) ** 2
    return np.array([side * (a * math.sqrt(max(k, 0)) + lift), y, z])


def chaikin(pts, rounds=2):
    for _ in range(rounds):
        q = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            q += [(0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]),
                  (0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1])]
        pts = q + [pts[-1]]
    return pts


def dense(pts, step=10):
    out = []
    for a, b in zip(pts[:-1], pts[1:]):
        n = max(1, int(math.dist(a, b) / step))
        out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n)]
    return out + [pts[-1]]


def shell():
    """Shell with the star spiral pressed into both sides: (shell, groove, plain)."""
    c, a, b = shell_dims()
    plain = kit.ellipsoid(c, (a, b, b), rings=40, segments=64)
    line = dense(chaikin(SPIRAL) + STAR)
    cutters = []
    for side in (1, -1):
        # The drawing is the left side (-x); the right side is its mirror.
        pts = [on_shell((GROUND - y) * PX, (x - SHELL[0]) * PX + c[2], side) for x, y in line]
        w, d = [GROOVE_R * PX] * len(pts), [GROOVE_DEPTH * PX] * len(pts)
        cutters.append(kit.sweep(pts, w, d, sections=12, up=(1, 0, 0)))
    m = plain
    for cut in cutters:
        m = m.difference(cut, engine="manifold")
    # Faces below the shell's surface are the inside of the groove.
    centres = m.triangles_center - c
    k = np.sqrt((centres[:, 0] / a) ** 2 + (centres[:, 1] / b) ** 2 + (centres[:, 2] / b) ** 2)
    inside = k < 0.996
    return m.submesh([np.where(~inside)[0]], append=True), m.submesh([np.where(inside)[0]], append=True), plain


def body():
    spine = list(SPINE)
    for _ in range(3):   # smooth the spine (Chaikin), keeping its ends
        q = [spine[0]]
        for a, c in zip(spine[:-1], spine[1:]):
            q += [tuple(0.75 * u + 0.25 * v for u, v in zip(a, c)), tuple(0.25 * u + 0.75 * v for u, v in zip(a, c))]
        spine = q + [spine[-1]]
    pts = [p(x, y) for x, y, _, _ in spine]
    return kit.sweep(pts, [h * PX for *_, h, _ in spine], [w * PX for *_, w in spine], sections=20, up=(1, 0, 0))


def stalks():
    (share, bx, by), (out, ex, ey) = STALKS
    neck = SPINE[1][3]
    tubes, eyes, pupils = [], [], []
    for side in (1, -1):
        base = p(bx, by, side * share * neck * PX)
        tip = p(ex, ey, side * out * PX)
        eye = p(ex - EYE_ON_TIP[0] * EYE_R, ey - EYE_ON_TIP[1] * EYE_R, side * out * PX)
        tubes.append(kit.tube([base, tip], 14 * PX, sections=8))
        eyes.append(kit.ellipsoid(eye, (EYE_R * PX,) * 3, rings=10, segments=16))
        pupils.append(kit.ellipsoid(eye + (0, 0, -EYE_R * PX * 0.75), (EYE_R * PX * PUPIL,) * 2 + (EYE_R * PX * 0.35,),
                                    rings=8, segments=12))
    return tubes, eyes, pupils


def mouth(body_mesh):
    """The "^" on the front of the neck: each point goes on the body's
    front-most skin at that height and side."""
    v = body_mesh.vertices
    pts = []
    for dx, y in MOUTH:
        want = p(0, y, dx * PX)
        near = v[(np.abs(v[:, 1] - want[1]) < 0.06) & (np.abs(v[:, 0] - want[0]) < 0.06)]
        z = near[:, 2].min() if len(near) else p(150, y)[2]
        pts.append(np.array([want[0], want[1], z - 0.015]))
    return kit.tube(pts, 7 * PX, sections=6)


def hole():
    """Black half circle at the bottom front of the shell, with two eyes."""
    c, a, b = shell_dims()
    r, edge = HOLE_R * a, c[1] - HOLE_EDGE * b

    def front(u, v, lift):
        y = edge + v
        k = 1 - (u / a) ** 2 - ((y - c[1]) / b) ** 2
        return np.array([u, y, c[2] - b * math.sqrt(max(k, 0)) - lift])
    n = 24
    from shapely.geometry import Polygon
    half = Polygon([(r * math.cos(math.pi * i / n), r * math.sin(math.pi * i / n)) for i in range(n + 1)])
    # Kept inside the shell's outline seen from the front, so it reaches
    # the bottom without sticking out past the sides.
    shell_front = Polygon([(0.97 * a * math.cos(t), (c[1] - edge) + 0.97 * b * math.sin(t))
                           for t in np.linspace(0, 2 * math.pi, 96, endpoint=False)])
    outline = list(half.intersection(shell_front).exterior.coords)[:-1]
    m = kit.flat_shape(outline, 0.01)
    v, f = kit.trimesh.remesh.subdivide_to_size(m.vertices, m.faces, max_edge=r / 6)
    m = kit.trimesh.Trimesh(np.array([front(x, y, 0.012 + z) for x, y, z in v]), f)
    m.fix_normals()
    eyes, pupils = [], []
    er = EYE_R * PX              # Wylie: same size as the eyes on the stalks
    for side in (1, -1):
        e = front(side * 0.3 * r, 0.42 * r, 0)
        n = np.array([e[0] / a ** 2, (e[1] - c[1]) / b ** 2, (e[2] - c[2]) / b ** 2])
        n /= np.linalg.norm(n)
        e = e + n * er * 0.45            # bulging out of the hole
        eyes.append(kit.ellipsoid(e, (er,) * 3, rings=10, segments=16))
        pupils.append(kit.ellipsoid(e + (0, 0, -er * 0.75), (er * PUPIL,) * 2 + (er * 0.35,), rings=8, segments=12))
    return m, kit.trimesh.util.concatenate(eyes), kit.trimesh.util.concatenate(pupils)


def build():
    shell_mesh, groove, plain = shell()
    b = body()
    tubes, eyes, pupils = stalks()
    mo = mouth(b)
    hole_mesh, hole_eyes, hole_pupils = hole()
    cat = kit.trimesh.util.concatenate
    parts = {
        "Shell": shell_mesh,
        "Groove": groove,
        "Body": b,
        "BodyRim": kit.outline_shell(b, KEYLINE_W),
        "Stalks": cat(tubes),
        "Eyes": cat(eyes),
        "Outline": cat([kit.outline_shell(plain, KEYLINE_W)] + [kit.outline_shell(m, KEYLINE_W) for m in tubes + eyes]),
        "Pupils": cat(pupils),
        "Face": mo,
        "Hole": hole_mesh,
        "HoleEyes": hole_eyes,
        "HolePupils": hole_pupils,
    }
    colours = {"Shell": SHELL_RED, "Groove": SPIRAL_ORANGE, "Body": BODY_TAN, "BodyRim": BLACK, "Stalks": BODY_TAN,
               "Eyes": WHITE, "Outline": BLACK, "Face": BLACK, "Pupils": BLACK, "Hole": BLACK, "HoleEyes": WHITE, "HolePupils": BLACK}
    c, a, sb = shell_dims()
    r = lambda v: [round(float(x), 3) for x in v]
    head = ["Stalks", "Eyes", "Pupils", "Face"]
    # The stalks' outline is in Outline with the shell's, so it stays put;
    # the outline round the stalks and eyes moves with the head instead.
    parts["Outline"] = cat([kit.outline_shell(plain, KEYLINE_W)])
    parts["StalkRim"] = cat([kit.outline_shell(m, KEYLINE_W) for m in tubes])
    parts["EyeRim"] = cat([kit.outline_shell(m, KEYLINE_W) for m in eyes])
    colours["StalkRim"] = colours["EyeRim"] = BLACK
    head += ["StalkRim", "EyeRim"]
    (_, bx, by), (_, ex, ey) = STALKS
    stalk_base, eye_at = p(bx, by), p(ex, ey)
    eye_drop = (STALK_SHORT - 1) * (eye_at - stalk_base)
    eye_drop[0] = 0
    # Crawl: the body stretches about the shell's middle; the head rides on its front.
    neck = p(SPINE[2][0], SPINE[2][1])
    dz, dy = (STRETCH - 1) * (neck[2] - c[2]), (FLATTEN - 1) * neck[1]
    moving = [
        {"parts": ["Body", "BodyRim"], "hinge": r((0, 0, c[2])),
         "keys": [[0, [0, 0, 0], [1, 1, 1]], [0.5, [0, 0, 0], [1, FLATTEN, STRETCH]], [1, [0, 0, 0], [1, 1, 1]]]},
        {"parts": head, "hinge": [0, 0, 0],
         "keys": [[0, [0, 0, 0], [1, 1, 1]], [0.5, r((0, dy, dz)), [1, 1, 1]], [1, [0, 0, 0], [1, 1, 1]]]},
        # Stalks shorten to STALK_SHORT as the body stretches (Wylie); the
        # eyes ride on their tips and keep their size.
        {"parts": ["Stalks", "StalkRim"], "hinge": r(stalk_base), "keys": [
            [0, [0, 0, 0], [1, 1, 1]], [0.5, [0, 0, 0], [1, STALK_SHORT, STALK_SHORT]], [1, [0, 0, 0], [1, 1, 1]]]},
        {"parts": ["Eyes", "Pupils", "EyeRim"], "hinge": [0, 0, 0], "keys": [
            [0, [0, 0, 0], [1, 1, 1]], [0.5, r(eye_drop), [1, 1, 1]], [1, [0, 0, 0], [1, 1, 1]]]},
    ]
    # Fright: hop, pull in, shake, come out.
    total = HOP_SECONDS + SHAKE_SECONDS + OUT_SECONDS
    t_in, t_out = HOP_SECONDS / total, (HOP_SECONDS + SHAKE_SECONDS) / total
    q = lambda v: round(v, 4)
    # Wylie: while hiding the shell sits on the ground, not up where the
    # body held it; it lifts back as the body comes out.
    c0, _, b0 = shell_dims()
    drop = -round(float(c0[1] - b0), 3)
    hop = [[0, [0, 0, 0], [1, 1, 1]], [q(t_in / 2), [0, HOP, 0], [1, 1, 1]], [q(t_in), [0, drop, 0], [1, 1, 1]],
           [q(t_out), [0, drop, 0], [1, 1, 1]], [q(t_out + 0.6 * (1 - t_out)), [0, 0, 0], [1, 1, 1]],
           [1, [0, 0, 0], [1, 1, 1]]]
    shake = [[0, [0, 0, 0], [1, 1, 1], 0], [q(t_in), [0, 0, 0], [1, 1, 1], 0]]
    for i in range(1, SHAKES + 1):
        shake.append([q(t_in + (t_out - t_in) * i / (SHAKES + 1)), [0, 0, 0], [1, 1, 1], SHAKE * (-1) ** i])
    shake += [[q(t_out), [0, 0, 0], [1, 1, 1], 0], [1, [0, 0, 0], [1, 1, 1], 0]]
    small = [0.05, 0.05, 0.05]
    pull = [[0, [0, 0, 0], [1, 1, 1], 0, 1], [q(t_in * 0.7), [0, 0, 0], small, 0, 0],
            [q(t_out), [0, 0, 0], small, 0, 0], [1, [0, 0, 0], [1, 1, 1], 0, 1]]
    show = [[0, [0, 0, 0], [1, 1, 1], 0, 0], [q(t_in * 0.5), [0, 0, 0], [1, 1, 1], 0, 0],
            [q(t_in * 0.7), [0, 0, 0], [1, 1, 1], 0, 1], [q(t_out), [0, 0, 0], [1, 1, 1], 0, 1],
            [q(t_out + 0.3 * (1 - t_out)), [0, 0, 0], [1, 1, 1], 0, 0], [1, [0, 0, 0], [1, 1, 1], 0, 0]]
    inside = r((0, c[1] - HOLE_EDGE * sb, c[2]))
    SNAIL = list(parts)   # every part, so the preview ground stays put
    moving += [
        {"parts": SNAIL, "hinge": [0, 0, 0], "onEvent": "fright", "keys": hop},
        {"parts": SNAIL, "hinge": r((0, c[1] - sb, c[2])), "axis": [0, 0, 1], "onEvent": "fright", "keys": shake},
        {"parts": ["Body", "BodyRim"] + head, "hinge": inside, "onEvent": "fright", "keys": pull},
        {"parts": ["Hole", "HoleEyes", "HolePupils"], "hinge": inside, "onEvent": "fright",
         "hiddenAtRest": True, "keys": show},
    ]
    # Preview only: a patch of ground, so the clips show the snail on it.
    ground = kit.trimesh.creation.cylinder(radius=1.9, height=0.04, sections=48)
    ground.apply_transform(kit.trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))
    ground.apply_translation((0, -0.02, c[2]))
    parts["PreviewGround"] = ground
    colours["PreviewGround"] = (169, 201, 143, 255)
    extras = {"previewOnly": ["PreviewGround"], "moving": moving, "loopSeconds": LOOP_SECONDS, "eventSeconds": {"fright": round(total, 2)},
              "hiddenAtRest": ["Hole", "HoleEyes", "HolePupils"], "shakeSeconds": SHAKE_SECONDS,
              "motionFrames": 30, "eventFrames": {"fright": 68},
              "motionView": {"azimuth": -90, "elevation": 5},
              "eventViews": {"fright": {"azimuth": -30, "elevation": 10, "zoom": 0.95}},
              "looks": {"hiding": {"hide": ["Body", "BodyRim"] + head, "show": ["Hole", "HoleEyes", "HolePupils"]}}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']}")
