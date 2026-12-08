"""Builds the Wasp from Wylie's drawing (models/creatures/art/wasp-drawing.png):
a purple teardrop head with a big black eye each side, elbowed black
antennae, a round furry purple middle (thorax), a purple teardrop tail
(abdomen) with three black bands ending in the stinger point, two white
wings a side (50% see-through, black rims), three bent black legs a side
and a black keyline.

Usage (from the repo root):
  python3 scripts/models/build_wasp.py models/creatures/Wasp.glb

Measured from the drawing (1738 x 1726 px, side view, facing left). The
wasp is about 3.4 studs from the front of the head to the back of the tail.
Front is -Z; the middle of the thorax is at z 0; y 0 is the stinger tip,
the lowest point.

Motion:
  The four wings flap all the time, FLAPS times a loop (the bee does 5).
  The thin outer antennae flap gently up and down about their elbow, and
  each leg swings out to its side a little and back, once a loop (Wylie).
  "onEvent": "flee": the wasp flies up RISE studs and tips nose up BODY_TILT
  degrees about the thorax's middle, its legs stretch forward, and its tail
  swings back and down TAIL_SWINGS times about the waist ball (up and down
  only); then it all settles back.

Parts:
  Head, Thorax, Waist, Abdomen  purple body (Waist is the small ball before
             the tail; Abdomen is the tail between the bands)
  Fur        purple tufts all over the thorax (Wylie: furry middle)
  Stripes    the tail's black bands
  Outline    black keyline round the head and thorax
  TailRim    black keyline round the tail (moves with it)
  Limbs      black antennae bases (to the elbow)
  AntennaTips  black thin outer antennae (flap)
  LegR1-3, LegL1-3  black legs, front to back (swing out in flight, reach forward in the flee)
  Eyes       big black eyes;  EyeShine  white spot in each
  WingFrontR/L, WingBackR/L   wing insides (white, Transparency 0.5)
  WingRimFrontR/L, WingRimBackR/L   black rims round the wings
"""
import math
import sys

import numpy as np

import creature_kit as kit

# Studs per drawing px: the first drawing was 2.5 studs from the head (x 200)
# to the tail (x 1505). With the round 3 waist and the round 4 gaps it is about 3.4 long.
PX = 2.5 / (1505 - 200)
THORAX = (808, 798, 272)     # centre x, y and radius (px)
GROUND = 1570                # drawing y of the stinger tip (y 0)
KEYLINE_W = 0.03

PURPLE = (172, 100, 217, 255)   # ac64d9, picked from the drawing
BLACK = (0, 0, 0, 255)
WHITE = (255, 255, 255, 255)
WING = (255, 255, 255, 128)     # Wylie: white, 50% see-through

# Head: a teardrop, round end (centre, radius) and point, plus its width.
HEAD = ((437, 612), 237, (320, 1050), 0.85)
# Tail spine, waist to stinger tip: (x, y, half thickness, half width).
# Round 3 (Wylie): a small round waist between the thorax and the tail, and
# the tail further back and lower, measured from art/wasp-drawing-waist.png
# (its thorax is at (685, 840), radius 215) and moved onto this drawing's scale.
NEW_THORAX = (685, 840, 215)


def from_new(x, y):
    k = THORAX[2] / NEW_THORAX[2]
    return THORAX[0] + (x - NEW_THORAX[0]) * k, THORAX[1] + (y - NEW_THORAX[1]) * k


WAIST_R = 65 * THORAX[2] / NEW_THORAX[2]
WAIST = from_new(850, 1005)  # the waist ball's middle; the tail swings about it
# Tail spine, waist to stinger tip, new drawing px: (x, y, half thickness).
TAIL_NEW = [(878, 1004, 10), (888, 1004, 85), (910, 1004, 130), (970, 1010, 175), (1095, 1065, 195), (1200, 1180, 185), (1280, 1290, 130),
            (1310, 1380, 70), (1318, 1445, 10)]
TAIL = [(*from_new(x, y), h * THORAX[2] / NEW_THORAX[2], 0.93 * h * THORAX[2] / NEW_THORAX[2])
        for x, y, h in TAIL_NEW]   # (x, y, half thickness, half width)
BANDS = [(0.30, 0.38), (0.50, 0.58), (0.70, 0.78)]   # black bands, share of the tail's length
# Round 4 (Wylie, art/wasp-touching-reference.png): the sections only just
# touch. Each is moved straight out from the one before until it overlaps
# it by this many px (the thorax counts out to its fur's keyline).
HEAD_OVERLAP = 15            # head into the thorax
WAIST_OVERLAP = 6            # waist ball into the thorax
TAIL_INTO_WAIST = 0.4        # tail end into the waist ball, share of the ball's radius

# Eye on the side of the head: centre, half sizes and tilt (degrees, the
# top leaning back); the white spot in it.
EYE = ((445, 640), (100, 140), 20)
SHINE = ((422, 607), (38, 47), 20)

# Legs, near side, drawing px: thick upper part, then the thin bent rest.
LEGS = [[(642, 955), (640, 1150), (495, 1085), (390, 1375)],
        [(720, 1000), (757, 1180), (640, 1390), (657, 1545)],
        [(795, 1025), (835, 1150), (915, 1140), (900, 1330), (922, 1490)]]
LEG_THICK, LEG_THIN = 19, 9  # px, half widths
LEG_SPREAD = (0.5, 0.75, 0.95)   # x out from the middle (share of the thorax radius): hip, knee, foot
# Antennae: thick base from the head up to the elbow, then thin forward and down.
ANTENNA = [(355, 515), (308, 306), (100, 605)]
ANTENNA_X = (95, 110, 190)   # px out from the middle at each point
ANTENNA_THICK, ANTENNA_THIN = 20, 10

# Wings, drawing px, from the base round the outline.
WING_FRONT = [(850, 750), (1000, 600), (1200, 400), (1380, 210), (1450, 150), (1560, 110), (1660, 100),
              (1650, 200), (1640, 300), (1620, 370), (1590, 430), (1540, 470), (1500, 488), (1300, 570),
              (1100, 660), (880, 765)]
WING_BACK = [(880, 765), (1100, 670), (1300, 580), (1500, 490), (1480, 550), (1450, 600), (1370, 628),
             (1200, 670), (1050, 715)]
WING_BASE = (865, 758)
WING_HINGE_X = 0.55          # share of the thorax radius out from the middle
WING_TILT = {"Front": 55, "Back": 38}   # degrees up from flat sideways
WING_RIM = 12                # px
FLAP = 25                    # degrees either side
FLAPS = 6                    # flaps a loop (Wylie: a bit faster than the bee's 5)
LOOP_SECONDS = 1.2

# Fur: tufts over the thorax.
FUR_COUNT = 1100
FUR_LENGTH = 46              # px
FUR_BASE = 9                 # px, tuft base radius
FUR_LINE = 0.55              # the keyline sits this share of the fur's length out, so tufts poke through it
FUR_SEED = 5

# Flee (preview): rise, swing the tail round, come down.
FLEE_SECONDS = 2.4
RISE = 1.6                   # studs in the preview (Wylie: higher); the game sets its own height
BODY_TILT = 20               # degrees the whole wasp tips nose up about the thorax's middle
TAIL_SWINGS = 3              # back then down, 3 times
TAIL_BACK = -30              # degrees about +x from rest, about the waist: tail out behind
TAIL_DOWN = 30               # tail hanging down under the body
LEG_FORWARD = 40             # degrees the legs stretch forward for the whole flee
LEG_OUT = 15                 # degrees each leg swings out to its side in flight (Wylie: a little)
LEG_OUT_CYCLES = 1           # out and back once a loop
ANTENNA_FLAP = 35            # degrees the outer antennae lift (Wylie: gently)
ANTENNA_FLAPS = 2            # flaps a loop


def P(x, y, side=0.0):
    """Drawing px (and px out to the side) to model studs."""
    return np.array([side * PX, (GROUND - y) * PX, (x - THORAX[0]) * PX])


def chaikin(pts, rounds=2):
    for _ in range(rounds):
        q = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            q += [tuple(0.75 * u + 0.25 * v for u, v in zip(a, b)), tuple(0.25 * u + 0.75 * v for u, v in zip(a, b))]
        pts = q + [pts[-1]]
    return pts


class Teardrop:
    """A round end (centre c, radius r) narrowing to a point, spun about the
    line from c to the point, then squashed sideways to `width`."""

    def __init__(self, c, r, tip, width):
        self.c, self.r, self.w = P(*c), r * PX, width
        d = P(*tip) - self.c
        self.L = float(np.linalg.norm(d))
        self.d = d / self.L
        self.n = np.array([0, -self.d[2], self.d[1]])   # across, in the side view
        a = math.acos(self.r / self.L)
        prof = [(self.r * math.sin(f), -self.r * math.cos(f)) for f in np.linspace(0, math.pi - a, 28)]
        x0, h0 = prof[-1]
        # bulging, not a straight cone, so the point stays blunt like the drawing
        prof += [(x0 * (1 - k ** 1.6), h0 + (self.L - h0) * k) for k in np.linspace(0, 1, 14)[1:]]
        self.prof = prof

    def radius(self, h):
        hs = [p[1] for p in self.prof]
        return float(np.interp(h, hs, [p[0] for p in self.prof]))

    def mesh(self):
        m = kit.lathe(self.prof, sections=40)
        m.vertices[:, 0] *= self.w
        th = math.atan2(self.d[2], self.d[1])
        m.apply_transform(kit.trimesh.transformations.rotation_matrix(th, (1, 0, 0)))
        m.apply_translation(self.c)
        return m

    def side_point(self, x, y, lift, side=-1):
        """The point on the head's side for drawing px (x, y), lifted `lift`
        px off the skin (`side` -1 is the side the drawing shows)."""
        def at(px, py):
            q = P(px, py) - self.c
            h, a = q @ self.d, q @ self.n
            rho = self.radius(h)
            return np.array([side * self.w * math.sqrt(max(rho * rho - a * a, 1e-8)), *P(px, py)[1:]])
        p = at(x, y)
        ty, tz = at(x, y + 2) - at(x, y - 2), at(x + 2, y) - at(x - 2, y)
        n = np.cross(ty, tz)
        n /= np.linalg.norm(n)
        if n[0] * side < 0:
            n = -n
        return p + n * lift * PX


def tail_sweep(spine, scale=1.0):
    pts = [P(x, y) for x, y, _, _ in spine]
    return kit.sweep(pts, [w * PX * scale for *_, w in spine], [h * PX * scale for *_, h, _ in spine],
                     sections=28, up=(1, 0, 0))


def tail_piece(spine, t0, t1):
    """The part of the smoothed tail spine between shares t0 and t1 of its length."""
    a = np.array(spine, float)
    seg = np.linalg.norm(np.diff(a[:, :2], axis=0), axis=1)
    s = np.concatenate([[0], np.cumsum(seg)]) / seg.sum()
    ts = [t0] + [t for t in s if t0 < t < t1] + [t1]
    return [tuple(np.interp(t, s, a[:, k]) for k in range(4)) for t in ts]


def ellipse(c, half, tilt, n=40):
    t = math.radians(tilt)
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        u, v = half[0] * math.cos(a), half[1] * math.sin(a)
        out.append((c[0] + u * math.cos(t) - v * math.sin(t), c[1] + u * math.sin(t) + v * math.cos(t)))
    return out


def thorax_x(x, y):
    dz, dy = x - THORAX[0], y - THORAX[1]
    return math.sqrt(max(THORAX[2] ** 2 - dz * dz - dy * dy, 0))


def leg(pts, side):
    """One leg: a thick upper part, then the thin bent rest."""
    spread = [LEG_SPREAD[0]] + list(np.linspace(LEG_SPREAD[1], LEG_SPREAD[2], len(pts) - 1))
    p3 = [P(x, y, side * s * THORAX[2]) for (x, y), s in zip(pts, spread)]
    return [kit.tube(p3[:2], LEG_THICK * PX, sections=8), kit.tube(p3[1:], LEG_THIN * PX, sections=6)]


def antenna(side):
    """(base to the elbow, thin outer part)"""
    p3 = [P(x, y, side * sx) for (x, y), sx in zip(ANTENNA, ANTENNA_X)]
    return ([kit.tube(p3[:2], ANTENNA_THICK * PX, sections=8),
             kit.ellipsoid(p3[1], (ANTENNA_THICK * PX,) * 3, rings=5, segments=8)],
            [kit.tube(p3[1:], ANTENNA_THIN * PX, sections=6)])


def fur():
    rng = np.random.default_rng(FUR_SEED)
    c, r = P(THORAX[0], THORAX[1]), THORAX[2] * PX
    tufts = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(FUR_COUNT):
        y = 1 - 2 * (i + 0.5) / FUR_COUNT
        rr = math.sqrt(1 - y * y)
        n = np.array([rr * math.cos(g * i), y, rr * math.sin(g * i)])
        lean = n + rng.normal(0, 0.5, 3)
        lean /= np.linalg.norm(lean)
        base = c + n * r * 0.97
        tip = base + lean * FUR_LENGTH * PX * rng.uniform(0.7, 1.2)
        cone = kit.trimesh.creation.cone(radius=FUR_BASE * PX, height=float(np.linalg.norm(tip - base)), sections=4)
        cone.apply_transform(kit.trimesh.geometry.align_vectors((0, 0, 1), lean))
        cone.apply_translation(base)
        tufts.append(cone)
    return kit.trimesh.util.concatenate(tufts)


def wing(outline, tilt, side):
    a = math.radians(tilt)
    up = np.array([side * math.cos(a), math.sin(a), 0])
    back = np.array([0, 0, 1.0])
    hinge = P(*WING_BASE, side * WING_HINGE_X * THORAX[2])
    flat = [(x - WING_BASE[0], WING_BASE[1] - y) for x, y in outline]
    pts = chaikin(flat + flat[:1], 2)[:-1]   # round the corners; the outline is closed

    def place(m):
        m.vertices = np.array([hinge + back * u * PX + up * v * PX + np.cross(back, up) * w * PX
                               for u, v, w in m.vertices])
        m.fix_normals()
        return m
    return place(kit.flat_shape(pts, 3)), place(kit.ring_shape(pts, WING_RIM, 6)), hinge


def r3(v):
    return [round(float(x), 3) for x in v]


def build():
    cat = kit.trimesh.util.concatenate
    head = Teardrop(*HEAD)
    thorax = kit.ellipsoid(P(THORAX[0], THORAX[1]), (THORAX[2] * PX,) * 3, rings=24, segments=36)
    spine = chaikin(TAIL, 2)
    tail_all = tail_sweep(spine)
    purple_bits, black_bits = [], []
    edges = [0] + [t for b in BANDS for t in b] + [1]
    for i, (t0, t1) in enumerate(zip(edges[:-1], edges[1:])):
        piece = tail_sweep(tail_piece(spine, t0, t1), 1.0 if i % 2 == 0 else 1.012)
        (purple_bits if i % 2 == 0 else black_bits).append(piece)
    eyes, shine = [], []
    for side in (1, -1):
        def on(x, y, lift, side=side):
            return head.side_point(x, y, lift, side)
        e = [(x, y) for x, y in ellipse(*EYE)]
        eyes.append(kit.bend_onto(on, e, 4, 6, max_edge=20))
        shine.append(kit.bend_onto(on, ellipse(*SHINE), 9, 4, max_edge=12))
    limbs, tips = [], []
    for side in (1, -1):
        base, tip_ = antenna(side)
        limbs += base
        tips += tip_
    hm = head.mesh()
    # Pull the sections apart so each only just touches the next (round 4).
    tc = P(THORAX[0], THORAX[1])
    seen = (THORAX[2] + FUR_LINE * FUR_LENGTH) * PX   # the thorax out to its keyline
    u = P(*HEAD[0]) - tc
    u /= np.linalg.norm(u)
    head_shift = u * (seen - HEAD_OVERLAP * PX - float(np.min(np.linalg.norm(hm.vertices - tc, axis=1))))
    u = P(*WAIST) - tc
    dist = float(np.linalg.norm(u))
    u /= dist
    waist_shift = u * (seen + (WAIST_R - WAIST_OVERLAP) * PX - dist)
    waist_c = P(*WAIST) + waist_shift
    u = P(*TAIL[3][:2]) - P(*WAIST)
    u /= np.linalg.norm(u)
    near = float(np.min((tail_all.vertices + waist_shift - waist_c) @ u))
    tail_shift = waist_shift + u * ((1 - TAIL_INTO_WAIST) * WAIST_R * PX - near)
    for m in [hm, *eyes, *shine, *limbs, *tips]:
        m.apply_translation(head_shift)
    for m in [tail_all, *purple_bits, *black_bits]:
        m.apply_translation(tail_shift)
    waist = kit.ellipsoid(waist_c, (WAIST_R * PX,) * 3, rings=14, segments=20)
    fur_hull = kit.ellipsoid(P(THORAX[0], THORAX[1]), ((THORAX[2] + FUR_LINE * FUR_LENGTH) * PX,) * 3,
                             rings=24, segments=36)
    parts = {
        "Head": hm,
        "Thorax": thorax,
        "Fur": fur(),
        "Abdomen": cat(purple_bits),
        "Stripes": cat(black_bits),
        "Waist": waist,
        "Outline": cat([kit.outline_shell(hm, KEYLINE_W), kit.outline_shell(fur_hull, KEYLINE_W),
                        kit.outline_shell(waist, KEYLINE_W)]),
        "TailRim": kit.outline_shell(tail_all, KEYLINE_W),
        "Limbs": cat(limbs),
        "AntennaTips": cat(tips),
        "Eyes": cat(eyes),
        "EyeShine": cat(shine),
    }
    colours = {"Head": PURPLE, "Thorax": PURPLE, "Waist": PURPLE, "Fur": PURPLE, "Abdomen": PURPLE, "Stripes": BLACK,
               "Outline": BLACK, "TailRim": BLACK, "Limbs": BLACK, "AntennaTips": BLACK,
               "Eyes": BLACK, "EyeShine": WHITE}
    moving = []
    for i, pts in enumerate(LEGS, 1):
        for side, name in ((1, "R"), (-1, "L")):
            parts[f"Leg{name}{i}"] = cat(leg(pts, side))
            colours[f"Leg{name}{i}"] = BLACK
            # In flight each leg swings out to its side a little and back (Wylie).
            hip = P(*pts[0], side * LEG_SPREAD[0] * THORAX[2])
            moving.append({"parts": [f"Leg{name}{i}"], "hinge": r3(hip), "axis": [0, 0, 1],
                           "from": 0, "to": side * LEG_OUT, "cycles": LEG_OUT_CYCLES})
    for which, outline in (("Front", WING_FRONT), ("Back", WING_BACK)):
        for side, name in ((1, "R"), (-1, "L")):
            inside, rim, hinge = wing(outline, WING_TILT[which], side)
            parts[f"Wing{which}{name}"], parts[f"WingRim{which}{name}"] = inside, rim
            colours[f"Wing{which}{name}"], colours[f"WingRim{which}{name}"] = WING, BLACK
            moving.append({"parts": [f"Wing{which}{name}", f"WingRim{which}{name}"], "hinge": r3(hinge),
                           "axis": [0, 0, 1], "from": -side * FLAP, "to": side * FLAP, "cycles": FLAPS})
    # Outer antennae flap up and down all the time about their elbow.
    moving.append({"parts": ["AntennaTips"], "hinge": r3(P(*ANTENNA[1]) + head_shift), "axis": [1, 0, 0],
                   "from": 0, "to": ANTENNA_FLAP, "cycles": ANTENNA_FLAPS})
    # Flee (Wylie, round 3): the whole wasp rises and tips nose up about the
    # thorax's middle, the legs stretch forward, and the tail swings back and
    # down TAIL_SWINGS times about the waist ball; then it all settles back.
    up0, up1, down0, down1 = 0.15, 0.2, 0.85, 1.0
    rise = [[0, [0, 0, 0], [1, 1, 1], 0], [up0, [0, RISE, 0], [1, 1, 1], BODY_TILT],
            [down0, [0, RISE, 0], [1, 1, 1], BODY_TILT], [down1, [0, 0, 0], [1, 1, 1], 0]]
    tail = ["Abdomen", "Stripes", "TailRim"]
    ends = [0] + [a for _ in range(TAIL_SWINGS) for a in (1, -1)] + [0]   # 1 tail back, -1 tail down
    times = np.linspace(up1, down0, len(ends))
    swing = [[0, [0, 0, 0], [1, 1, 1], 0]]
    swing += [[round(float(t), 4), [0, 0, 0], [1, 1, 1], TAIL_BACK if e > 0 else TAIL_DOWN if e < 0 else 0]
              for t, e in zip(times, ends)]
    swing += [[1, [0, 0, 0], [1, 1, 1], 0]]
    reach = [[0, [0, 0, 0], [1, 1, 1], 0], [up0, [0, 0, 0], [1, 1, 1], LEG_FORWARD],
             [down0, [0, 0, 0], [1, 1, 1], LEG_FORWARD], [down1, [0, 0, 0], [1, 1, 1], 0]]
    moving += [
        {"parts": "all", "hinge": r3(P(THORAX[0], THORAX[1])), "axis": [1, 0, 0], "onEvent": "flee",
         "keys": rise},
        {"parts": tail, "hinge": r3(waist_c), "axis": [1, 0, 0], "onEvent": "flee", "keys": swing},
    ]
    for i, pts in enumerate(LEGS, 1):
        moving.append({"parts": [f"LegR{i}", f"LegL{i}"], "hinge": r3(P(*pts[0])), "axis": [1, 0, 0], "onEvent": "flee",
                       "keys": reach})
    extras = {"wingTransparency": 0.5, "moving": moving, "loopSeconds": LOOP_SECONDS,
              "eventSeconds": {"flee": FLEE_SECONDS}, "motionFrames": 30, "eventFrames": {"flee": 60},
              "motionView": {"azimuth": -40, "elevation": 15},
              "eventViews": {"flee": {"azimuth": -70, "elevation": 8, "zoom": 1.35, "lift": 0.8}},
              "looks": {"no-fur": {"hide": ["Fur"]}}, "alwaysRealTime": True}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    extras["previewBackground"] = "#a9c98f"   # pale green, so the white wings show up
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for n, p in info["parts"].items():
        print(f"  {n}: {p['triangles']}")
