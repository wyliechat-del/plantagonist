"""Builds the Blowfish from Wylie's brief (build 26H, 2026-12-15) and photos
(a thin pufferfish for the normal look, spiky puffed porcupinefish for the
flee): a thin yellow fish with a light belly, dark yellow fins, goggly eyes
whose pupils look outward, and the nut's smile. On a flee it blows up into
a round spiky ball, eyes and fins staying on it, and the smile becomes a
white 3D pout.

Usage (from the repo root):
  python3 scripts/models/build_blowfish.py models/creatures/Blowfish.glb

Front is -Z, +Y up, 1 unit = 1 stud. The fish is about LENGTH studs from
the snout to the tail fin tip, its middle at BODY_Y (the game sets height).

Motion (keys: [time 0..1, offset, scale, turn about the mover's axis, opacity]):
  Always (SWIM_SECONDS loop): the tail fin sweeps side to side and the side
  fins paddle.
  "onEvent": "flee" (FLEE_SECONDS): the thin body swaps for the Ball (same
  shape at first), which swells to BALL_R over PUFF_SECONDS while the
  spikes grow out of it; eyes, fins and pout ride out to the ball's skin.
  Held, then it shrinks back over the same time and swaps back. The smile
  hides and the Pout shows for the whole flee.

Parts:
  Body, Belly, BodyLine     thin fish, light belly, keyline
  Mouth                     black smile (the nut's), hides on a flee
  EyeR/L, PupilR/L, EyeLineR/L   goggly eyes, pupils looking outward, keylines
  Tail, TailLine            tail fin and its rim
  FinR/L, FinLineR/L        side fins and rims
  Dorsal, DorsalLine, Anal, AnalLine   small top and bottom fins near the tail
  Ball, BallBelly, BallLine     the puffed ball (hidden at rest)
  Spikes, SpikeLine         light yellow spikes on the ball (hidden at rest)
  Pout, PoutHole            white 3D pout with a dark middle (hidden at rest)
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

YELLOW = (244, 187, 71, 255)      # f4bb47 body (Wylie)
DARK = (204, 137, 18, 255)        # cc8912 fins (Wylie)
LIGHT = (247, 228, 193, 255)      # f7e4c1 belly and spikes (Wylie)
WHITE = (255, 255, 255, 255)
BLACK = (0, 0, 0, 255)
HOLE = (60, 25, 25, 255)

LENGTH = 4.0
BODY_Y = 1.6                  # middle of the body above y 0 (preview only)
KEYLINE_W = 0.035
# Side profile: (z, half height) from the snout to the tail root. Blunt
# head, widest just behind the eyes, tapering to the tail.
PROFILE = [(-1.75, 0.02), (-1.73, 0.2), (-1.66, 0.36), (-1.52, 0.5), (-1.28, 0.62), (-0.95, 0.7), (-0.55, 0.72),
           (-0.1, 0.67), (0.3, 0.56), (0.7, 0.4), (1.0, 0.28), (1.25, 0.2), (1.36, 0.12), (1.4, 0.02)]
THIN = 0.72                   # half width as a share of half height (a thin fish)
BELLY_CUT = -0.22             # belly below this height from the middle
# Eyes: big and bulging out of the head sides, pupils looking outward.
EYE = (0.34, 0.22, -1.15)     # right eye centre from (0, BODY_Y, 0); v2 0.2 forward (Wylie)
EYE_R = 0.3
PUPIL_R = 0.15
PUPIL_LOOK = (1.0, 0.1, -0.3)
# Smile: the nut's crooked smile with its tick (as the mantis), nut px.
NUT_MOUTH = [(80, 175), (45, 163), (5, 170), (-30, 192), (-50, 213)]
NUT_TICK = [(-35, 250), (-42, 228), (-50, 213), (-68, 210), (-85, 211)]
MOUTH_Y = -0.12               # height of nut px y 190, from the middle
MOUTH_SCALE = 0.0034          # studs per nut px
MOUTH_R = 0.028
# Fins: outlines in (u back, v up) studs, root at u 0.
TAIL = [(0, -0.16), (0.35, -0.42), (0.68, -0.54), (0.82, -0.32), (0.86, 0), (0.82, 0.32), (0.68, 0.54),
        (0.35, 0.42), (0, 0.16)]
TAIL_ROOT = 1.22              # z
SIDE_FIN = [(0, -0.13), (0.22, -0.27), (0.46, -0.3), (0.58, -0.15), (0.6, 0.05), (0.52, 0.22), (0.32, 0.27),
            (0, 0.13)]
SIDE_ROOT = (0.42, -0.08, -0.5)   # right fin root
SIDE_OUT = 35                 # degrees the side fin points out from the body
SMALL_FIN = [(0, -0.04), (0.12, 0.24), (0.27, 0.36), (0.42, 0.3), (0.5, 0.08), (0.5, -0.04)]
SMALL_AT = 0.55               # z where the dorsal and anal fins start
FIN_THICK = 0.05
# The ball (flee).
BALL_R = 2.25                 # 4.5 across (plan)
BALL_Z = -0.18                # ball middle z (the body's middle)
SPIKES = 110
SPIKE_LEN, SPIKE_R = 0.6, 0.1
SPIKE_HIDE = 0.78             # spike scale inside the ball while it swells (tips stay under the skin)
EYE_ON_BALL = (0.55, 0.33, -0.77)  # direction from the ball middle
FIN_ON_BALL = (0.98, -0.05, 0.2)
POUT_ON_BALL = (0.0, -0.18, -1.0)
PUPIL_AHEAD = 73              # v2 (Wylie): on the ball the pupils turn this far about up to look ahead
POUT_R, POUT_LIP = 0.3, 0.13  # pout ring radius and lip thickness

# Motion
SWIM_SECONDS = 1.6
TAIL_SWEEP, TAIL_CYCLES = 25, 2
FIN_PADDLE, FIN_CYCLES = (-10, 30), 3
FLEE_SECONDS = 3.0
PUFF_SECONDS = 0.5


def centre():
    return np.array([0.0, BODY_Y, 0.0])


def half_height(z):
    zs, hs = zip(*PROFILE)
    return float(np.interp(z, zs, hs))


def body():
    zs = np.linspace(PROFILE[0][0], PROFILE[-1][0], 48)
    # Bunch the rings at the rounded snout and tail end.
    zs = PROFILE[0][0] + (PROFILE[-1][0] - PROFILE[0][0]) * (0.5 - 0.5 * np.cos(np.linspace(0, math.pi, 48)))
    h = [half_height(z) for z in zs]
    pts = [centre() + (0, 0, z) for z in zs]
    return kit.sweep(pts, [v * THIN for v in h], h, sections=24)


def split_belly(m):
    c = centre()
    box = trimesh.creation.box(extents=(4, 2, 6))
    box.apply_translation((0, c[1] + BELLY_CUT - 1, 0))
    return m.difference(box, engine="manifold"), m.intersection(box, engine="manifold")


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
    v = np.einsum("j,ij->i", d, q) * inv
    t = np.einsum("ij,ij->i", e2, q) * inv
    hit = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
    return float(t[hit].min())


def smile(b):
    c = centre()

    def on_front(px, py):
        o = np.array([px * MOUTH_SCALE, c[1] + MOUTH_Y + (py - 190) * MOUTH_SCALE, -3.0])
        return o + (0, 0, ray_hit(b, o, (0, 0, 1)) - MOUTH_R * 0.5)
    lines = [kit.tube([on_front(*p) for p in pts], MOUTH_R, sections=6) for pts in (NUT_MOUTH, NUT_TICK)]
    return trimesh.util.concatenate(lines)


def eye(side):
    c = centre() + np.array(EYE) * (side, 1, 1)
    ball = kit.ellipsoid(c, (EYE_R,) * 3, rings=12, segments=16)
    look = np.array(PUPIL_LOOK) * (side, 1, 1)
    look /= np.linalg.norm(look)
    pupil = kit.ellipsoid((0, 0, 0), (PUPIL_R, PUPIL_R, 0.035), rings=5, segments=12)
    pupil.apply_transform(kit.frame((0.0, 1.0, 0.0), look))
    pupil.apply_translation(c + look * EYE_R * 0.97)
    return ball, pupil, c


def rounded(outline, rounds=2):
    """Corner cutting (Chaikin) on a closed outline, so fin edges are smooth."""
    pts = [np.asarray(p, float) for p in outline]
    for _ in range(rounds):
        q = []
        for a, b in zip(pts, pts[1:] + pts[:1]):
            q += [0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b]
        pts = q
    return [tuple(p) for p in pts]


def fin_mesh(outline, rim=False):
    """A flat fin in the y-z plane (u -> +z, v -> +y), root at the origin."""
    outline = rounded(outline)
    m = kit.ring_shape(outline, KEYLINE_W, FIN_THICK + 0.014) if rim else kit.flat_shape(outline, FIN_THICK)
    v = m.vertices.copy()
    m = trimesh.Trimesh(np.c_[v[:, 2], v[:, 1], v[:, 0]], m.faces)
    m.fix_normals()
    return m


def fins():
    c = centre()
    out = {}
    root = c + (0, 0, TAIL_ROOT)
    out["Tail"] = fin_mesh(TAIL)
    out["TailLine"] = fin_mesh(TAIL, rim=True)
    for n in ("Tail", "TailLine"):
        out[n].apply_translation(root)
    for s, tag in ((1, "R"), (-1, "L")):
        r = c + np.array(SIDE_ROOT) * (s, 1, 1)
        for n, rim in ((f"Fin{tag}", False), (f"FinLine{tag}", True)):
            m = fin_mesh(SIDE_FIN, rim)
            m = kit.rotate_about(m, s * SIDE_OUT, (0, 1, 0), (0, 0, 0))
            m.apply_translation(r)
            out[n] = m
    # Dorsal on top, anal underneath (mirrored), rooted a little inside the skin.
    for n, up in (("Dorsal", 1), ("Anal", -1)):
        for name, rim in ((n, False), (n + "Line", True)):
            m = fin_mesh(SMALL_FIN, rim)
            m.apply_transform(np.diag([1, up, 1, 1]))
            m.fix_normals()
            m.apply_translation(c + (0, up * (half_height(SMALL_AT + 0.2) - 0.06), SMALL_AT))
            out[name] = m
    return out


def ball():
    c = centre() + (0, 0, BALL_Z)
    m = kit.ellipsoid(c, (BALL_R,) * 3, rings=18, segments=26)
    box = trimesh.creation.box(extents=(6, 4, 6))
    box.apply_translation((0, c[1] - BALL_R * 0.3 - 2, c[2]))
    return m.difference(box, engine="manifold"), m.intersection(box, engine="manifold"), m


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def spikes():
    """Spikes spread evenly over the ball (a Fibonacci spiral), leaving room
    round the eyes, side fins, tail, small fins and pout."""
    c = centre() + (0, 0, BALL_Z)
    keep_clear = [(unit(EYE_ON_BALL) * (1, 1, 1), 0.42), (unit(EYE_ON_BALL) * (-1, 1, 1), 0.42),
                  (unit(FIN_ON_BALL), 0.3), (unit(FIN_ON_BALL) * (-1, 1, 1), 0.3), (np.array([0, 0, 1.0]), 0.35),
                  (unit(POUT_ON_BALL), 0.3), (unit((0, 0.6, 0.8)), 0.25), (unit((0, -0.6, 0.8)), 0.25)]
    cones, lines = [], []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(SPIKES):
        y = 1 - 2 * (i + 0.5) / SPIKES
        r = math.sqrt(1 - y * y)
        d = np.array([math.cos(golden * i) * r, y, math.sin(golden * i) * r])
        if any(math.acos(np.clip(np.dot(d, k), -1, 1)) < a for k, a in keep_clear):
            continue
        cone = trimesh.creation.cone(radius=SPIKE_R, height=SPIKE_LEN + 0.15, sections=7)
        cone.apply_transform(kit.frame(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0, 0)) @
                             np.array([[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]]))
        cone.apply_translation(c + d * (BALL_R - 0.15))
        cones.append(cone)
        lines.append(kit.outline_shell(cone, KEYLINE_W * 0.6))
    return trimesh.util.concatenate(cones), trimesh.util.concatenate(lines)


def pout():
    """A white puckered ring of lips with a dark middle, at the ball's front."""
    c = centre() + (0, 0, BALL_Z)
    at = c + unit(POUT_ON_BALL) * (BALL_R - 0.02)
    ring = trimesh.creation.torus(major_radius=POUT_R, minor_radius=POUT_LIP, major_sections=24, minor_sections=10)
    ring.apply_scale((1.25, 1.0, 1.6))    # wider than tall, pushed out
    ring.apply_translation(at + (0, 0, -0.08))
    hole = kit.ellipsoid(at + (0, 0, -0.05), (POUT_R * 1.15, POUT_R * 0.85, 0.12), rings=8, segments=16)
    return ring, hole, at


def build():
    cat = trimesh.util.concatenate
    line = lambda ms: cat([kit.outline_shell(m, KEYLINE_W) for m in ms])
    b = body()
    skin, belly = split_belly(b)
    eyes = {s: eye(s) for s in (1, -1)}
    fin = fins()
    bskin, bbelly, bwhole = ball()
    spike, spike_line = spikes()
    pout_ring, pout_hole, pout_at = pout()
    parts = {"Body": skin, "Belly": belly, "BodyLine": line([b]), "Mouth": smile(b)}
    colours = {"Body": YELLOW, "Belly": LIGHT, "BodyLine": BLACK, "Mouth": BLACK}
    for s, tag in ((1, "R"), (-1, "L")):
        e, p, _ = eyes[s]
        parts.update({f"Eye{tag}": e, f"Pupil{tag}": p, f"EyeLine{tag}": line([e])})
        colours.update({f"Eye{tag}": WHITE, f"Pupil{tag}": BLACK, f"EyeLine{tag}": BLACK})
    for n, m in fin.items():
        parts[n] = m
        colours[n] = BLACK if "Line" in n else DARK
    parts.update({"Ball": bskin, "BallBelly": bbelly, "BallLine": line([bwhole]), "Spikes": spike,
                  "SpikeLine": spike_line, "Pout": pout_ring, "PoutHole": pout_hole})
    colours.update({"Ball": YELLOW, "BallBelly": LIGHT, "BallLine": BLACK, "Spikes": LIGHT, "SpikeLine": BLACK,
                    "Pout": WHITE, "PoutHole": HOLE})

    r3 = lambda v: [round(float(x), 3) for x in v]
    q = lambda v: round(v, 4)
    c = centre()
    bc = c + (0, 0, BALL_Z)
    T = FLEE_SECONDS
    a, p = 0.03 / T, PUFF_SECONDS / T             # swap, puffed
    h, e = (T - PUFF_SECONDS - 0.03) / T, (T - 0.03) / T   # start shrinking, swapped back
    one, zero = [1, 1, 1], [0, 0, 0]

    def k(t, o=zero, s=one, turn=0, op=1):
        return [q(t), r3(o), r3(s), round(turn, 2), op]

    # The thin body (and smile) vanish while the ball is out.
    body_keys = [k(0), k(0.01), k(a, op=0), k(e, op=0), k(min(1, e + 0.01)), k(1)]
    # The ball starts the same size as the thin body and swells.
    fish = (max(PROFILE, key=lambda x: x[1])[1] * THIN / BALL_R, max(x[1] for x in PROFILE) / BALL_R,
            (PROFILE[-1][0] - PROFILE[0][0]) / 2 / BALL_R)
    ball_keys = [k(0, s=fish, op=0), k(0.01, s=fish, op=0), k(a, s=fish), k(p, s=one), k(h, s=one), k(e, s=fish),
                 k(min(1, e + 0.01), s=fish, op=0), k(1, s=fish, op=0)]
    hid = [v * SPIKE_HIDE for v in fish]
    grown = p + 0.12
    spike_keys = [k(0, s=hid, op=0), k(0.01, s=hid, op=0), k(a, s=hid), k(p, s=[SPIKE_HIDE] * 3), k(grown, s=one),
                  k(h - 0.08, s=one), k(h, s=[SPIKE_HIDE] * 3), k(e, s=hid), k(min(1, e + 0.01), s=hid, op=0),
                  k(1, s=hid, op=0)]

    def ride(offset, turn=0):
        """Out to the ball's skin and back."""
        return [k(0), k(a), k(p, o=offset, turn=turn), k(h, o=offset, turn=turn), k(e), k(1)]

    # The pout starts small at the snout and rides out to the ball's front.
    snout = c + (0, MOUTH_Y, PROFILE[0][0]) - pout_at
    small = [0.3] * 3
    pout_keys = [k(0, snout, small, op=0), k(0.01, snout, small, op=0), k(a, snout, small), k(p, s=one), k(h, s=one),
                 k(e, snout, small), k(min(1, e + 0.01), snout, small, op=0), k(1, snout, small, op=0)]

    y_axis, x_axis = [0, 1, 0], [1, 0, 0]
    body_names = ["Body", "Belly", "BodyLine", "Mouth"]
    ball_names = ["Ball", "BallBelly", "BallLine"]
    spike_names = ["Spikes", "SpikeLine"]
    pout_names = ["Pout", "PoutHole"]
    moving = []
    tail_root = c + (0, 0, TAIL_ROOT)
    # Flee: swap, swell, ride out.
    moving.append({"parts": body_names, "hinge": r3(c), "onEvent": "flee", "keys": body_keys})
    moving.append({"parts": ball_names, "hinge": r3(bc), "onEvent": "flee", "keys": ball_keys, "hiddenAtRest": True})
    moving.append({"parts": spike_names, "hinge": r3(bc), "onEvent": "flee", "keys": spike_keys,
                   "hiddenAtRest": True})
    moving.append({"parts": pout_names, "hinge": r3(pout_at), "onEvent": "flee", "keys": pout_keys,
                   "hiddenAtRest": True})
    for s, tag in ((1, "R"), (-1, "L")):
        _, _, ec = eyes[s]
        target = bc + unit(np.array(EYE_ON_BALL) * (s, 1, 1)) * (BALL_R + EYE_R * 0.1)
        moving.append({"parts": [f"Eye{tag}", f"Pupil{tag}", f"EyeLine{tag}"], "hinge": r3(ec), "onEvent": "flee",
                       "keys": ride(target - ec)})
        # Listed after the ride, so an inner pivot: the pupil turns from looking out to looking ahead.
        moving.append({"parts": [f"Pupil{tag}"], "hinge": r3(ec), "axis": y_axis, "onEvent": "flee",
                       "keys": ride(zero, turn=s * PUPIL_AHEAD)})
        root = c + np.array(SIDE_ROOT) * (s, 1, 1)
        target = bc + unit(np.array(FIN_ON_BALL) * (s, 1, 1)) * (BALL_R - 0.1)
        moving.append({"parts": [f"Fin{tag}", f"FinLine{tag}"], "hinge": r3(root), "onEvent": "flee",
                       "keys": ride(target - root)})
    moving.append({"parts": ["Tail", "TailLine"], "hinge": r3(tail_root), "onEvent": "flee",
                   "keys": ride(bc + (0, 0, BALL_R - 0.12) - tail_root)})
    for n, up in (("Dorsal", 1), ("Anal", -1)):
        root = c + (0, up * (half_height(SMALL_AT + 0.2) - 0.06), SMALL_AT)
        d = unit((0, up * 0.6, 0.8))
        target = bc + d * (BALL_R - 0.08)
        # Turned back so it stands out from the ball's skin there.
        moving.append({"parts": [n, n + "Line"], "hinge": r3(root), "axis": x_axis, "onEvent": "flee",
                       "keys": ride(target - root, turn=up * 50)})
    # Always: the tail sweeps, side fins paddle. Listed after the flee
    # movers: a later mover is an inner pivot, so the flaps turn about the
    # fin roots wherever the flee has carried them.
    moving.append({"parts": ["Tail", "TailLine"], "hinge": r3(tail_root), "axis": y_axis,
                   "from": -TAIL_SWEEP, "to": TAIL_SWEEP, "cycles": TAIL_CYCLES})
    for s, tag in ((1, "R"), (-1, "L")):
        root = c + np.array(SIDE_ROOT) * (s, 1, 1)
        moving.append({"parts": [f"Fin{tag}", f"FinLine{tag}"], "hinge": r3(root), "axis": y_axis,
                       "from": s * FIN_PADDLE[0], "to": s * FIN_PADDLE[1], "cycles": FIN_CYCLES})

    extras = {"moving": moving, "loopSeconds": SWIM_SECONDS, "eventSeconds": {"flee": FLEE_SECONDS},
              "hiddenAtRest": ball_names + spike_names + pout_names, "alwaysRealTime": True,
              "ball": {"radius": BALL_R, "puffSeconds": PUFF_SECONDS, "centre": r3(bc)},
              "motionFrames": 40, "eventFrames": {"flee": 75},
              "motionView": {"azimuth": -50, "elevation": 15, "zoom": 1.0},
              "eventViews": {"flee": {"azimuth": -50, "elevation": 15, "zoom": 1.6}},
              "previewViews": {"three-quarter": {"azimuth": -40, "elevation": 18}}}
    return parts, colours, extras


# Preview scene only (v2): river water, river bed and a grass bank, written
# to a second GLB for blowfish-preview.mjs; the game GLB never has them.
WATER_Y = BODY_Y + 0.72 + 0.25   # the fish's back sits just under the surface
BED_Y = -0.8
BANK_EDGE = 4.0                  # x where the bank starts
BANK_UP = 0.4                    # bank top above the water


def scene_parts():
    box = trimesh.creation.box
    water = box(extents=(80, 0.02, 120))
    water.apply_translation((BANK_EDGE - 40, WATER_Y, -30))
    bed = box(extents=(80, 0.1, 120))
    bed.apply_translation((BANK_EDGE - 40, BED_Y - 0.05, -30))
    marks = []
    for z in np.arange(-88, 28, 2.0):
        m = box(extents=(80, 0.02, 0.3))
        m.apply_translation((BANK_EDGE - 40, BED_Y + 0.01, z))
        marks.append(m)
    for x in np.arange(-76, BANK_EDGE, 2.0):
        m = box(extents=(0.3, 0.02, 120))
        m.apply_translation((x, BED_Y + 0.01, -30))
        marks.append(m)
    bank = box(extents=(30, WATER_Y + BANK_UP - BED_Y, 120))
    bank.apply_translation((BANK_EDGE + 15, (WATER_Y + BANK_UP + BED_Y) / 2, -30))
    blades = []
    rng = np.random.default_rng(3)
    for _ in range(500):   # tufts so the bank reads as grass
        x, z = rng.uniform(BANK_EDGE + 0.2, BANK_EDGE + 12), rng.uniform(-30, 20)
        c = trimesh.creation.cone(radius=0.06, height=0.25, sections=4)
        c.apply_translation((x, WATER_Y + BANK_UP, z))
        blades.append(c)
    parts = {"PreviewWater": water, "PreviewBed": bed, "PreviewBedMarks": trimesh.util.concatenate(marks),
             "PreviewBank": bank, "PreviewGrass": trimesh.util.concatenate(blades)}
    colours = {"PreviewWater": (74, 163, 216, 70), "PreviewBed": (120, 150, 130, 255),
               "PreviewBedMarks": (100, 130, 112, 255), "PreviewBank": (124, 179, 66, 255),
               "PreviewGrass": (96, 150, 48, 255)}
    return parts, colours


if __name__ == "__main__":
    parts, colours, extras = build()
    if len(sys.argv) > 2:
        sp, sc = scene_parts()
        kit.export(sys.argv[2], {**parts, **sp}, {**colours, **sc},
                   {**extras, "previewOnly": list(sp), "scene": {"waterY": WATER_Y, "bankEdge": BANK_EDGE,
                    "bankTop": WATER_Y + BANK_UP, "bodyY": BODY_Y, "halfHeight": 0.72}})
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, part in info["parts"].items():
        print(f"  {name}: {part['triangles']} size {part['size']}")
