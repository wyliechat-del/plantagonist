"""Builds the Snake from Wylie's concept (models/creatures/art/snake-drawing.png,
head from the front and side, and the tail end; snake-tongue.png for the
tongue): a red snake with a big round head, two big eyes on top, a long
flat snout with a wide upper lip over the lower jaw, two white fangs at the
front, a smile line on each cheek, a forked purple tongue, a round body and
a stepped rattle (black and red bands and a pointed tip) at the tail end.
Black keyline all round.

Usage (from the repo root):
  python3 scripts/models/build_snake.py models/creatures/Snake.glb

Size: the drawing has no length for the body, so it is my choice: the body
tube is BODY_LENGTH studs, and the whole snake, stretched straight, about
8 studs. Head and tail are measured from the drawings (body 0.6 studs thick).
Front is -Z. y 0 is the ground. The neck (where the body meets the back of
the head) is at z 0; the body runs back along +z.

The body bends, so it is made of short pieces (Body1..), each its own part
with its own keyline part (BodyLine1..), and the rattle bands follow it
(Rattle1..6, with RattleLine for the red ones). Every pose is worked out
here as a curve (the spine) and each piece is placed on it, written as keys
(position and turn) for the preview and for the game.

Motion:
  Slither (always): the body goes from a tight S to a loose S and back,
  once a loop; the head stays in front. The tongue flicks out and in
  twice a loop.
  "onEvent": "flee": the snake jumps into a coil on the ground, its head
  raised and sticking out at the front facing forward (the game turns the
  snake to face the plant), the tail end raised straight up at the back of
  the coil, shaking from side to side (turning about where it leaves the
  coil) all the while; then it uncoils.

Parts:
  Head       red head (round back, eye bumps, snout, lower jaw)
  HeadLine   black keyline, pupils and the smile lines
  Whites     eye whites and fangs
  Tongue, TongueLine   purple forked tongue and its keyline (flicks in and out)
  Body1..N, BodyLine1..N   body pieces, neck to tail
  Rattle1..6   rattle bands, black, red, black, red, black, red tip
  RattleLine2, 4, 6   keylines round the red bands
"""
import math
import sys

import numpy as np
import trimesh

import creature_kit as kit

RED = (206, 51, 84, 255)      # ce3354, from the drawing
BEIGE = (209, 174, 128, 255)  # d1ae80, underside (Wylie)
ORANGE = (241, 90, 36, 255)   # f15a24, ellipses on the red (Wylie)
BLACK = (0, 0, 0, 255)
WHITE = (255, 255, 255, 255)
PURPLE = (66, 32, 166, 255)   # 4220a6, the tongue

# Head drawings (snake-drawing.png, 2296 x 2282): side view facing left and
# front view. The head is drawn to the round 1 size: the body tube, 335 px
# tall in the side view, was 0.6 studs.
PX = 0.6 / 335
R = 0.3 * 1.75 * 0.8          # body radius (studs): round 2 1.75x, round 3 0.8x as thick
GROUND = 1768                 # side view: bottom of the head
NECK_X = 1900                 # side view: where the body meets the head (z 0)
FRONT_MID = 437               # front view: middle of the face
KEYLINE_W = 0.035

# Tail drawing: bands from the body back, (length px, height px); the body
# block (355 px) is the body's thickness, so the rattle grows with the body.
TPX = 2 * R / 355
BANDS = [(125, 333), (90, 335), (135, 293), (75, 280), (130, 243), (440, 225)]
BAND_COLOURS = [BLACK, RED, BLACK, RED, BLACK, RED]

BODY_LENGTH = 5.8 * 1.5       # round 1 my choice (4.8); round 2 +1 stud; round 3 1.5x
PIECE = 0.29                  # body piece length
PIECES = round(BODY_LENGTH / PIECE)

# Slither: tight and loose S, side to side amplitude in studs; one S wave
# (two bends) along the whole snake.
LOOP_SECONDS = 1.6
TIGHT, LOOSE = 2.3, 0.45        # round 3: tighter S at full contraction
WAVES = 1.0
SLITHER_KEYS = 24
# Tongue: out over TONGUE_OUT s, held TONGUE_HOLD, in over TONGUE_OUT, then
# hidden; one flick every TONGUE_SECONDS. Rounds 1 to 3 flicked every 0.8 s
# (hidden about 0.2 s); round 4 hides it 1.5 times as long (about 0.3 s).
TONGUE_OUT, TONGUE_HOLD, TONGUE_SECONDS = 0.2, 0.28, 0.9

# Flee (coil). Times are shares of FLEE_SECONDS.
FLEE_SECONDS = 3.0
COIL_IN, COIL_OUT = 0.1, 0.88     # coiled from COIL_IN to COIL_OUT
JUMP = 0.5                        # hop height into the coil (studs)
COIL_TURNS = 2                    # round 3: two coils round
COIL_GAP = 0.85                   # coil to coil, in body thicknesses (under 1 overlaps)
COIL_STRETCH = 1.55               # body stretched this much while coiled (faked)
COIL_INNER_LIFT = 0.12            # inside coil sits this much higher
TAIL_OUT = 1.0                    # round 5: this much body sticks out before the rattle
TAIL_RISE = 65                    # raised tail: degrees up from flat, pointing back
TAIL_LEAVE = 60                   # round 8: the tail leaves the coil this many degrees before its back
TAIL_BEND_UP, TAIL_BEND_HANDLE = 0.6, 0.35   # and curves up over that stretch (studs)
FANG = 1.5                        # round 5: fangs 1.5 times the drawing
SQUINT_SLANT = 0.8                # flee lids: upper lid slants down to the nose
SQUINT_TOP, SQUINT_BOTTOM = 0.05, 0.6   # lids reach this far past the eye's middle (a slit)
PUPIL_W, PUPIL_H = 24, 52         # flee slit pupils (drawing px)
PUPIL_ROUND = 45                  # normal pupils: round (Wylie: keep round 5's when not fleeing)
SLIT_OUT = 0.35                   # flee slits turned out this far, into the whites
FANG_INTO_LIP = 0.05              # fangs reach this far up over the lip line
FANG_FORWARD = 0.12               # fangs sit this far forward, in front of the lip's keyline
HEAD_UP = 3.1                     # neck height under the head when coiled
RATTLE_SHAKE = 25                 # degrees either side
RATTLE_HZ = 7                     # shakes a second
FLEE_STEP = 1 / 56                # key spacing (seconds) while rattling


def S(x, y):
    """Side view px -> (z, y) studs."""
    return (x - NECK_X) * PX, (GROUND - y) * PX


def sweep_z(rows, front_cap, back_cap, sections=28):
    """Smooth closed shape along z from rows of (side x, top y, bottom y,
    half width px), front to back; each row an oval cross-section. The ends
    are rounded off over `front_cap` and `back_cap` px past the first and
    last rows."""
    rows = np.asarray(rows, float)
    n = len(rows)
    t = np.linspace(0, n - 1, n * 8)
    fine = np.c_[[np.interp(t, np.arange(n), rows[:, i]) for i in range(4)]].T
    def cap(row, length, sign):
        x, top, bot, hw = row
        mid, half = (top + bot) / 2, (bot - top) / 2
        out = []
        for i in range(1, 12):
            u = i / 12                       # 0 at the tip, 1 at the row
            f = math.sqrt(1 - (1 - u) ** 2)
            out.append((x + sign * length * (1 - u), mid - half * f, mid + half * f, hw * f))
        return out
    allrows = cap(fine[0], front_cap, -1) + [tuple(r) for r in fine] + cap(fine[-1], back_cap, 1)[::-1]
    pts = [(0, (S(x, top)[1] + S(x, bot)[1]) / 2, S(x, top)[0]) for x, top, bot, hw in allrows]
    hs = [max((bot - top) / 2 * PX, 1e-3) for x, top, bot, hw in allrows]
    ws = [max(hw * PX, 1e-3) for x, top, bot, hw in allrows]
    return kit.sweep(np.array(pts), ws, hs, sections=sections)


def capsule(r, length, front=True, back=True, sections=18):
    """Round tube along z, centred on 0, with round ends (or flat)."""
    prof = []
    h = length / 2
    steps = 6
    if back:   # bottom of the lathe = +z end after turning
        prof += [(r * math.sin(math.pi / 2 * i / steps), -h - r * math.cos(math.pi / 2 * i / steps))
                 for i in range(steps + 1)]
    else:
        prof += [(0, -h), (r, -h)]
    if front:
        prof += [(r * math.cos(math.pi / 2 * i / steps), h + r * math.sin(math.pi / 2 * i / steps))
                 for i in range(steps + 1)]
    else:
        prof += [(r, h), (0, h)]
    m = kit.lathe(prof, sections=sections)
    # lathe stands along +Y with the first point at the bottom; turn +Y to -Z
    # so `front` ends up at -z.
    m.apply_transform(trimesh.transformations.rotation_matrix(-math.pi / 2, (1, 0, 0)))
    return m


def band(r, length, rounding=0.035, sections=18):
    """A rattle band: a short cylinder with slightly rounded edges, along z."""
    h = length / 2
    e = min(rounding, h * 0.45)
    prof = [(0, -h), (r - e, -h), (r - e * 0.3, -h + e * 0.3), (r, -h + e),
            (r, h - e), (r - e * 0.3, h - e * 0.3), (r - e, h), (0, h)]
    m = kit.lathe(prof, sections=sections)
    m.apply_transform(trimesh.transformations.rotation_matrix(-math.pi / 2, (1, 0, 0)))
    return m


VALLEY_DEPTH = 0.25     # share of the snout's half height at the middle
VALLEY_WIDTH = 0.45     # share of the half width (spread of the valley)
VALLEY_END = 1500       # side view x where it has faded out


def valley(verts, rows):
    rows = np.asarray(rows, float)
    out = np.array(verts, float)
    for v in out:
        x = NECK_X + v[2] / PX
        xc = min(max(x, rows[0, 0]), rows[-1, 0])
        top, bot, hw = (np.interp(xc, rows[:, 0], rows[:, i]) for i in (1, 2, 3))
        mid = (GROUND - (top + bot) / 2) * PX
        half = (bot - top) / 2 * PX
        k = (v[1] - mid) / half
        if k <= 0:
            continue
        fade = min(1.0, max(0.0, (VALLEY_END - x) / (VALLEY_END - rows[0, 0])))
        v[1] -= VALLEY_DEPTH * half * k * k * math.exp(-(v[0] / (VALLEY_WIDTH * hw * PX)) ** 2) * fade
    return out


def oval_x(rows, x, y):
    """Half width at side view point (x, y) of a sweep_z shape (0 if outside)."""
    xs = [r[0] for r in rows]
    if not xs[0] <= x <= xs[-1]:
        return 0.0
    top, bot, hw = (np.interp(x, xs, [r[i] for r in rows]) for i in (1, 2, 3))
    k = (y - (top + bot) / 2) / ((bot - top) / 2)
    return hw * math.sqrt(1 - k * k) if abs(k) < 1 else 0.0


# ---- Head ----

def head():
    # Round back of the head: side (1760, 1480), 210 wide, 290 tall; 318 to
    # each side (front view).
    cz, cy = S(1760, 1480)
    cranium = kit.ellipsoid((0, cy, cz), (318 * PX, 290 * PX, 210 * PX), rings=24, segments=36)
    # Eyes: side (1670, 1285), front 194 px either side of the middle, r 97.
    ez, ey = S(1670, 1285)
    ex = 194 * PX
    er = 97 * PX
    sockets = [kit.ellipsoid((s * ex, ey, ez + 0.12), (115 * PX,) * 3, rings=16, segments=24) for s in (1, -1)]
    # Snout (upper lip): side view rows (x, top, lip line, half width).
    snout = sweep_z(SNOUT := [
        (1065, 1345, 1662, 318), (1090, 1345, 1662, 322),
        (1200, 1352, 1638, 328), (1300, 1368, 1602, 328), (1400, 1380, 1586, 322), (1500, 1398, 1578, 312),
        (1600, 1425, 1580, 296), (1660, 1450, 1590, 260)], 45, 40)
    # Round 2: a valley down the middle of the top of the snout, so the lip
    # has a round lobe each side (snake-snout-valley.png). Deepest at the
    # front, gone by the eyes.
    snout.vertices = valley(snout.vertices, SNOUT)
    # Lower jaw, under the lip line.
    jaw = sweep_z(JAW := [
        (1175, 1642, 1757, 245), (1300, 1615, 1767, 272),
        (1500, 1590, 1768, 280), (1700, 1570, 1762, 275), (1800, 1560, 1745, 240)], 48, 40)
    red = trimesh.util.concatenate([cranium, snout, jaw] + sockets)
    # Eye whites, pupils at the front of each eye (looking forward).
    eyes = [kit.ellipsoid((s * ex, ey, ez), (er,) * 3, rings=16, segments=24) for s in (1, -1)]
    # Pupils on the front of each eye, turned a little outward so they show
    # from the side too (the side view has the pupil at the front edge).
    pupils = []
    for s in (1, -1):
        d = np.array([0.3 * s, 0.08, -1.0])
        d /= np.linalg.norm(d)
        pu = kit.ellipsoid((0, 0, 0), (PUPIL_ROUND * PX, PUPIL_ROUND * PX, 0.05), rings=10, segments=18)
        pu.apply_transform(trimesh.geometry.align_vectors((0, 0, -1), d))
        pu.apply_translation(np.array((s * ex, ey, ez)) + d * (er - 0.03))
        pupils.append(pu)
    # Fangs: side x 1095..1150 from the lip (1650) to the tip (1762);
    # front view 212 px either side.
    fz, ftop = S(1122, 1648)
    ftop += FANG_INTO_LIP   # the fangs reach up over the lip line
    fz -= FANG_FORWARD      # and stand in front of it, so its keyline doesn't cross them
    _, ftip = S(1125, 1762)
    fangs = []
    for s in (1, -1):
        # Round 5: 1.5 times the drawing's size, hanging from the same place.
        f = trimesh.creation.cone(radius=27 * PX * FANG, height=(ftop - FANG_INTO_LIP - ftip) * FANG + FANG_INTO_LIP,
                                  sections=12)
        f.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, (1, 0, 0)))   # point down
        f.apply_scale((1, 1, 0.75))
        f.apply_translation((s * 212 * PX, ftop, fz))   # tip stays where round 5 had it
        fangs.append(f)
    # Smile: the lip line curls up under the cheek, side view.
    smile_pts = [(1600, 1582), (1640, 1572), (1662, 1545), (1662, 1500)]
    curl_pts = [(1662, 1545), (1685, 1585), (1712, 1606)]
    lines = []
    for s in (1, -1):
        for pts in (smile_pts, curl_pts):
            p3 = []
            for x, y in pts:
                z, yy = S(x, y)
                k2 = ((x - 1760) / 210) ** 2 + ((y - 1480) / 290) ** 2
                cran = 318 * math.sqrt(1 - k2) if k2 < 1 else 0.0
                side = max(cran, oval_x(SNOUT, x, y), oval_x(JAW, x, y)) * PX
                p3.append((s * (side + 0.005), yy, z))
            lines.append(kit.tube(p3, 0.016, sections=8))
    # Flee face (round 5): squinting lids over each eye, the upper one
    # slanting down towards the nose, and slit pupils turned out into the whites.
    lids, lid_lines, cross = [], [], []
    for s in (1, -1):
        c = np.array((s * ex, ey, ez))
        ball = kit.ellipsoid(c, (er * 1.05,) * 3, rings=24, segments=32)
        for n, d in ((np.array([-s * SQUINT_SLANT, 1.0, 0]), -SQUINT_TOP), (np.array([0, -1.0, 0]), SQUINT_BOTTOM)):
            n = n / np.linalg.norm(n)
            lid = trimesh.intersections.slice_mesh_plane(ball, n, c + n * d * er)
            lids.append(lid)
            lid_lines.append(kit.outline_shell(lid, KEYLINE_W))
            # Black line along the lid's edge, across the eye.
            ring_r = er * 1.05 * math.sqrt(max(0.0, 1 - d * d / 1.05 ** 2))
            a = np.cross(n, [0, 0, 1.0])
            a /= np.linalg.norm(a)
            b = np.cross(n, a)
            pts = [c + n * d * er + ring_r * (math.cos(t) * a + math.sin(t) * b)
                   for t in np.linspace(0, 2 * math.pi, 41)]
            lid_lines.append(kit.tube(pts, 0.02, sections=6, joints=False))
        dd = np.array([SLIT_OUT * s, -0.12, -1.0])   # out into the white, down in the slit
        dd /= np.linalg.norm(dd)
        pu = kit.ellipsoid((0, 0, 0), (PUPIL_W * PX, PUPIL_H * PX, 0.05), rings=10, segments=18)
        pu.apply_transform(trimesh.geometry.align_vectors((0, 0, -1), dd))
        pu.apply_translation(c + dd * (er - 0.03))
        cross.append(pu)
    white = trimesh.util.concatenate(eyes + fangs)
    keyline = [kit.outline_shell(m, KEYLINE_W) for m in [cranium, snout, jaw] + sockets + eyes]
    keyline += [kit.outline_shell(f, 0.012) for f in fangs]
    black = trimesh.util.concatenate(keyline + lines)
    face = {"Pupils": trimesh.util.concatenate(pupils), "Lids": trimesh.util.concatenate(lids),
            "LidLines": trimesh.util.concatenate(lid_lines), "CrossPupils": trimesh.util.concatenate(cross)}
    return red, white, black, face


def tongue():
    """Forked tongue, from inside the mouth forward, a flat ribbon with a wave
    up and down (snake-tongue.png, mapped onto the side view)."""
    def T(x, y):
        return S(1070 + (x - 560) * 1.16, 1660 + (y - 415) * 1.16)
    stem = [(640, 432), (590, 432), (520, 438), (460, 440), (400, 420), (350, 360), (310, 300), (270, 268), (230, 262)]
    prongs = [[(230, 262), (170, 250), (100, 232)], [(230, 262), (160, 285), (75, 312)]]
    parts = []
    def ribbon(pts, w0, w1, h):
        p = np.array([(0, *T(x, y)[::-1]) for x, y in pts])   # (x 0, y, z)
        n = len(p)
        return kit.sweep(p, np.linspace(w0, w1, n), np.full(n, h), sections=10)
    # Round 2: twice as thick, and the fork ends 1.7 times as long.
    parts.append(ribbon(stem, 0.1, 0.08, 0.044))
    for pr in prongs:
        f = np.array(pr[0], float)
        pr = [tuple(f + (np.array(q, float) - f) * 1.7) for q in pr]
        parts.append(ribbon(pr, 0.06, 0.012, 0.032))
    m = trimesh.util.concatenate(parts)
    return m, kit.outline_shell(m, 0.012)


# ---- Body paint (round 2) ----

BELLY = 60          # beige underside: degrees either side of the bottom
SPOT_EVERY = 1.31 * 2 * R   # orange ellipses along the body (snake-pattern.png:
SPOT_LONG = 0.383 * 2 * R     # 392 px apart, 230 px long on a 300 px tall body)
SPOT_FROM = 1.0     # first ellipse's middle, back from the neck
TEX_W, TEX_H = 256, 3072
V_FROM, V_TO = -0.8, BODY_LENGTH + 0.8   # body length the picture covers


def body_texture():
    """One picture for all the body pieces: across (u) is round the body,
    from the bottom (0) over the top (0.5) and back to the bottom (1); up
    (v) is along the body from the neck. Beige underside, red top, and an
    orange ellipse every SPOT_EVERY studs, centred on top of the body
    (round 3) and reaching most of the way down each side."""
    from PIL import Image
    k = 4   # drawn 4 times bigger, then shrunk (smooth edges)
    u = (np.arange(TEX_W * k) + 0.5) / (TEX_W * k)
    v = 1 - (np.arange(TEX_H * k) + 0.5) / (TEX_H * k)        # row 0 is the top (v 1)
    s = V_FROM + v * (V_TO - V_FROM)
    U, Sg = np.meshgrid(u, s)
    belly = (U < BELLY / 360) | (U > 1 - BELLY / 360)
    red_from = BELLY / 360
    half = (0.5 - red_from) * 0.85                              # ellipse half width round the body
    du = np.abs(U - 0.5)
    ds = (Sg - SPOT_FROM + SPOT_EVERY / 2) % SPOT_EVERY - SPOT_EVERY / 2
    spot = ((ds / SPOT_LONG) ** 2 + (du / half) ** 2 < 1) & (Sg > SPOT_FROM - SPOT_LONG) \
        & (Sg < BODY_LENGTH - 0.3) & ~belly
    img = np.empty(U.shape + (3,), np.uint8)
    img[:] = RED[:3]
    img[spot] = ORANGE[:3]
    img[belly] = BEIGE[:3]
    return Image.fromarray(img).resize((TEX_W, TEX_H), Image.LANCZOS)


def body_uv(mesh, s_centre):
    """uv for a body piece built round the z axis at the origin, centred
    at s_centre along the body. Each triangle gets its own corners, so the
    seam under the belly doesn't smear the picture."""
    m = mesh.copy()
    m.unmerge_vertices()
    x, y, z = m.vertices.T
    u = (np.arctan2(x, -y) / (2 * math.pi)) % 1
    v = (s_centre + z - V_FROM) / (V_TO - V_FROM)
    u = u.reshape(-1, 3)
    # Corners on the axis (the round ends' tips) take their triangle's others.
    r = np.hypot(x, y).reshape(-1, 3)
    for f, rf in zip(u, r):
        on = rf < 1e-6
        if on.any() and (~on).any():
            f[on] = f[~on].mean()
        if f.max() - f.min() > 0.5:
            f[f < 0.5] += 1
    return m, np.c_[u.reshape(-1), v]


# ---- Spine poses ----

def band_layout():
    """Rattle bands: (s centre, length, radius), bottoms on the ground."""
    out = []
    s = BODY_LENGTH
    for length_px, height_px in BANDS:
        L = length_px * TPX
        out.append((s + L / 2, L, height_px * TPX / 2))
        s += L
    return out, s


class Curve:
    """A 3D polyline measured by distance along it (s), with a frame at
    each point: tangent (head to tail) and up, carried along it."""

    def __init__(self, pts, up0=(0, 1, 0)):
        p = np.asarray(pts, float)
        seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
        keep = np.r_[True, seg > 1e-9]
        p = p[keep]
        self.p = p
        self.s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        t = np.gradient(p, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        self.t = t
        # Up stays as near world up as it can (so a piece lying on the
        # ground is never rolled over); where the curve goes straight up,
        # it is carried on from the piece before.
        ups = []
        u = np.asarray(up0, float)
        for ti in t:
            if abs(ti[1]) < 0.9:
                u = np.array([0.0, 1.0, 0.0])
            u = u - np.dot(u, ti) * ti
            u /= np.linalg.norm(u)
            ups.append(u)
        self.u = np.array(ups)

    def at(self, s):
        """Point, tangent and up at distance s (past the end: carries straight on)."""
        if s >= self.s[-1]:
            return self.p[-1] + self.t[-1] * (s - self.s[-1]), self.t[-1], self.u[-1]
        i = int(np.searchsorted(self.s, s, side="right") - 1)
        i = max(0, min(i, len(self.s) - 2))
        f = (s - self.s[i]) / (self.s[i + 1] - self.s[i])
        p = self.p[i] + (self.p[i + 1] - self.p[i]) * f
        t = self.t[i] + (self.t[i + 1] - self.t[i]) * f
        t /= np.linalg.norm(t)
        u = self.u[i] + (self.u[i + 1] - self.u[i]) * f
        u -= np.dot(u, t) * t
        u /= np.linalg.norm(u)
        return p, t, u


def s_curve(amp, total):
    """Flat S on the ground: x = amp sin(2 pi z / wavelength), eased in
    over the neck so the head points straight ahead; the wavelength is
    chosen so the curve is `total` long with WAVES waves."""
    def build(lam):
        z = np.linspace(0, lam * WAVES * 1.4, 1400)
        ease = np.clip(z / 0.9, 0, 1)
        ease = ease * ease * (3 - 2 * ease)
        x = amp * np.sin(2 * math.pi * z / lam) * ease
        return np.c_[x, np.full_like(z, R), z]
    lo, hi = 0.5, total * 2
    for _ in range(50):
        lam = (lo + hi) / 2
        c = Curve(build(lam))
        # length of the first WAVES waves
        n = np.searchsorted(c.p[:, 2], lam * WAVES)
        if c.s[min(n, len(c.s) - 1)] > total:
            hi = lam
        else:
            lo = lam
    return Curve(build((lo + hi) / 2))


def bezier(a, b, c, d, n=60):
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t ** 2 * c + t ** 3 * d


def coil_curve(shake_deg, total):
    """Coiled pose: the body in COIL_TURNS coils lying side by side on the
    ground, one inside the other (round 4: wider, not higher), the neck
    standing up out of the middle (its beige underside to the front) with
    the head on top facing forward, and the tail end sticking out of the
    back, opposite the head, raised TAIL_RISE degrees and turned
    `shake_deg` to the side about where it leaves the coil.
    The body is stretched COIL_STRETCH times along its length in this pose
    (faked, so two wide coils fit), so this curve is measured in stretched
    lengths: see coil_s()."""
    cz = 0.5                     # coil centre (z)
    turns = COIL_TURNS
    gap = 2 * R * COIL_GAP       # out from one coil to the next
    rise_at = coil_s(BODY_LENGTH - TAIL_OUT)   # the tail starts to rise here
    head_pt = np.array([0, HEAD_UP, cz - 0.6])
    # Round 5: the neck goes straight down from just behind the head (a
    # tight bend, so no bulge at the back of the neck).
    col_z = head_pt[2] + 0.12

    def lay(r_in):
        phi = np.linspace(0, 2 * math.pi * turns, 400)
        a = phi - phi[-1]                       # ends at the back (+z)
        rad = r_in + gap * phi / (2 * math.pi)
        y = R + COIL_INNER_LIFT * (1 - phi / phi[-1])
        coil = np.c_[rad * np.sin(a), y, cz + rad * np.cos(a)]
        q = coil[0]
        tq = coil[1] - coil[0]
        tq /= np.linalg.norm(tq)
        # Neck: back from the head, bending down into a column that stands
        # over the coil's middle, then bending onto the inside coil.
        col_top = np.array([0, HEAD_UP - 0.3, col_z])
        col_bot = np.array([0, q[1] + 0.55, col_z])
        neck = np.vstack([
            bezier(head_pt, head_pt + [0, 0, 0.12], col_top + [0, 0.12, 0], col_top, n=30),
            bezier(col_top, col_top - [0, 0.2, 0], col_bot + [0, 0.2, 0], col_bot, n=20)[1:],
            bezier(col_bot, col_bot - [0, 0.45, 0], q - tq * 0.4, q, n=30)[1:]])
        # Round 8: the coil stops TAIL_LEAVE degrees short of the back, and
        # the tail rises over that last stretch instead of running out
        # sideways past the coil and turning (that made a bulge).
        cut = int(round(len(coil) * TAIL_LEAVE / (360 * turns)))
        return neck, coil[:len(coil) - cut], coil[-1]
    # The inside coil's size is whatever fits the body into the turns.
    lo, hi = 0.05, 3.0
    for _ in range(40):
        r_in = (lo + hi) / 2
        neck, coil, back = lay(r_in)
        length = Curve(np.vstack([neck, coil[1:]])).s[-1]
        lo, hi = (r_in, hi) if length < rise_at else (lo, r_in)
    # Tail: leaves the coil before the back, curving up over where the
    # coil would end, then sticks out backwards, rising TAIL_RISE.
    e = coil[-1]
    te = coil[-1] - coil[-2]
    te /= np.linalg.norm(te)
    rise = math.radians(TAIL_RISE)
    out = np.array([0, math.sin(rise), math.cos(rise)])
    top = back + out * TAIL_BEND_UP
    bend = bezier(e, e + te * TAIL_BEND_HANDLE, top - out * TAIL_BEND_HANDLE, top, n=30)
    rest = [top + out * 0.05 * i for i in range(1, 90)]
    tail = np.vstack([bend, rest])
    # Shake: the raised tail turns side to side about where it leaves the
    # coil (a turn about the back-to-front line through e).
    rot = trimesh.transformations.rotation_matrix(math.radians(shake_deg), (0, 0, 1), e)
    tail = trimesh.transformations.transform_points(tail, rot)
    return Curve(np.vstack([neck, coil[1:], tail[1:]]))


def coil_s(s):
    """Where body distance s sits along the coiled curve: the body is
    stretched COIL_STRETCH times, the rattle is not."""
    return s * COIL_STRETCH if s <= BODY_LENGTH else BODY_LENGTH * COIL_STRETCH + (s - BODY_LENGTH)


def pose_keys(curve, pieces, lift=0.0, where=None):
    """Offset and turn (quaternion x, y, z, w) for each piece on a curve.
    pieces: list of (s, hinge). where(s) maps s onto the curve (coil_s)."""
    out = []
    for s, hinge in pieces:
        p, t, u = curve.at(where(s) if where else s)
        side = np.cross(u, t)
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2] = side, u, t
        qw, qx, qy, qz = trimesh.transformations.quaternion_from_matrix(m)
        off = p - np.asarray(hinge) + [0, lift, 0]
        out.append(([round(float(v), 4) for v in off], [round(float(v), 5) for v in (qx, qy, qz, qw)]))
    return out


def simplify(keys, tol=0.004):
    """Drop keys that the keys either side already give (straight line)."""
    if len(keys) <= 2:
        return keys
    out = [keys[0]]
    for i in range(1, len(keys) - 1):
        a, b, c = out[-1], keys[i], keys[i + 1]
        f = (b[0] - a[0]) / (c[0] - a[0])
        va = np.r_[a[1], a[3]]
        vb = np.r_[b[1], b[3]]
        vc = np.r_[c[1], c[3]]
        if np.max(np.abs(va + (vc - va) * f - vb)) > tol:
            out.append(b)
    out.append(keys[-1])
    return out


def r3(v):
    return [round(float(x), 3) for x in v]


def build():
    parts, colours = {}, {}
    red, white, black, face = head()
    parts.update(Head=red, Whites=white, HeadLine=black, **face)
    colours.update(Pupils=BLACK, Lids=RED, LidLines=BLACK, CrossPupils=BLACK)
    colours.update(Head=RED, Whites=WHITE, HeadLine=BLACK)
    tg, tgl = tongue()
    parts.update(Tongue=tg, TongueLine=tgl)
    colours.update(Tongue=PURPLE, TongueLine=BLACK)

    # Moving pieces: (parts, s, hinge). The head turns about the neck (s 0).
    groups = [(["Head", "Whites", "HeadLine", "Tongue", "TongueLine", *face], 0.0, (0, R, 0))]
    textures = {}
    paint = body_texture()
    for k in range(PIECES):
        s = PIECE * (k + 0.5)
        m = capsule(R, PIECE, front=True, back=k < PIECES - 1)
        m, uv = body_uv(m, s)
        m.apply_translation((0, R, s))
        line = m.copy()
        line.merge_vertices(merge_tex=True)
        parts[f"Body{k + 1}"] = m
        parts[f"BodyLine{k + 1}"] = kit.outline_shell(line, KEYLINE_W)
        colours[f"Body{k + 1}"] = RED
        colours[f"BodyLine{k + 1}"] = BLACK
        textures[f"Body{k + 1}"] = (uv, paint)
        groups.append(([f"Body{k + 1}", f"BodyLine{k + 1}"], s, (0, R, s)))
    bands, total = band_layout()
    for i, ((s, L, r), col) in enumerate(zip(bands, BAND_COLOURS)):
        name = f"Rattle{i + 1}"
        if i == len(bands) - 1:
            # Pointed tip: top slopes down to a point on the ground.
            z0, z1 = s - L / 2, s + L / 2
            n = 14
            zz = np.linspace(z0, z1, n)
            rr = np.linspace(r, 0.004, n)
            m = kit.sweep(np.c_[np.zeros(n), rr, zz], rr, rr, sections=18)
        else:
            m = band(r, L)
            m.apply_translation((0, r, s))
        parts[name] = m
        colours[name] = col
        names = [name]
        if col == RED:
            parts[f"RattleLine{i + 1}"] = kit.outline_shell(m, KEYLINE_W)
            colours[f"RattleLine{i + 1}"] = BLACK
            names.append(f"RattleLine{i + 1}")
        groups.append((names, s, (0, R, s)))

    spine = [(s, hinge) for _, s, hinge in groups]
    moving = []
    # Flee movers first (outer), then slither (inner), then the tongue.
    # Flee: straight (rest) -> coil with a hop -> hold, rattling -> straight.
    times = [0.0]
    t = COIL_IN
    while t < COIL_OUT - 1e-9:
        times.append(t)
        t += FLEE_STEP / FLEE_SECONDS
    times += [COIL_OUT, 1.0]
    flee = [[] for _ in groups]
    rest = [([0, 0, 0], [0, 0, 0, 1])] * len(groups)
    def add(lst, tt, pose, stretch=1.0):
        for g, (off, q) in enumerate(pose):
            sc = [1, 1, stretch] if groups[g][0][0].startswith("Body") else [1, 1, 1]
            lst[g].append([round(tt, 4), off, sc, q])
    for tt in times:
        if tt == 0.0 or tt == 1.0:
            add(flee, tt, rest)
            continue
        secs = (tt - COIL_IN) * FLEE_SECONDS
        shake = RATTLE_SHAKE * math.sin(2 * math.pi * RATTLE_HZ * secs)
        add(flee, tt, pose_keys(coil_curve(shake, total), spine, where=coil_s), COIL_STRETCH)
    # The hop: halfway into the coil (and halfway out of it) everything is
    # JUMP higher, half way between straight and coiled.
    def halfway(tt, coiled):
        off, _, q = coiled[1], coiled[2], coiled[3]
        w, x, y, z = trimesh.transformations.quaternion_slerp([1, 0, 0, 0], [q[3], q[0], q[1], q[2]], 0.5)
        sc = [1 + (v - 1) / 2 for v in coiled[2]]
        return [round(tt, 4), [off[0] / 2, off[1] / 2 + JUMP, off[2] / 2], sc,
                [round(float(v), 5) for v in (x, y, z, w)]]
    for g in range(len(groups)):
        first, last = flee[g][1], flee[g][-2]
        flee[g].insert(1, halfway(COIL_IN / 2, first))
        flee[g].insert(len(flee[g]) - 1, halfway((COIL_OUT + 1) / 2, last))
    for g, (names, s, hinge) in enumerate(groups):
        keys = simplify(flee[g])
        moving.append({"parts": names, "hinge": r3(hinge), "keys": keys, "linear": True, "onEvent": "flee"})
    # Slither: amplitude TIGHT at 0 and 1, LOOSE at 0.5.
    slither = [[] for _ in groups]
    for i in range(SLITHER_KEYS + 1):
        tt = i / SLITHER_KEYS
        amp = LOOSE + (TIGHT - LOOSE) * (1 + math.cos(2 * math.pi * tt)) / 2
        add(slither, tt, pose_keys(s_curve(amp, total), spine))
    for g, (names, s, hinge) in enumerate(groups):
        moving.append({"parts": names, "hinge": r3(hinge), "keys": slither[g], "linear": True,
                       "stillDuring": ["flee"]})
    # Tongue: out, held, and back in, then hidden, every TONGUE_SECONDS on
    # its own clock (round 4: hidden 1.5 times as long as before), scaling
    # along its length from just inside the mouth.
    tz, ty = S(1150, 1680)
    T = TONGUE_SECONDS
    flick = [[0, [0, 0, 0], [1, 1, 0.02]], [TONGUE_OUT / T, [0, 0, 0], [1, 1, 1]],
             [(TONGUE_OUT + TONGUE_HOLD) / T, [0, 0, 0], [1, 1, 1]],
             [(2 * TONGUE_OUT + TONGUE_HOLD) / T, [0, 0, 0], [1, 1, 0.02]], [1.0, [0, 0, 0], [1, 1, 0.02]]]
    # Flee face: lids and crossed pupils fade in as it coils, out as it
    # uncoils; the normal pupils the other way.
    def fade(on):
        k = [[0, 0], [COIL_IN / 2, 1], [COIL_OUT, 1], [(COIL_OUT + 1) / 2, 0], [1, 0]]
        return [[t, [0, 0, 0], [1, 1, 1], 0, v if on else 1 - v] for t, v in k]
    moving.append({"parts": ["Lids", "LidLines", "CrossPupils"], "hinge": [0, 0, 0], "keys": fade(True),
                   "onEvent": "flee", "hiddenAtRest": True})
    moving.append({"parts": ["Pupils"], "hinge": [0, 0, 0], "keys": fade(False), "onEvent": "flee"})
    moving.append({"parts": ["Tongue", "TongueLine"], "hinge": r3((0, ty, tz)), "seconds": T, "keys":
                   [[round(k[0], 4), *k[1:]] for k in flick]})

    extras = {"moving": moving, "loopSeconds": LOOP_SECONDS, "eventSeconds": {"flee": FLEE_SECONDS},
              "eventFrames": {"flee": round(FLEE_SECONDS / 0.04)}, "motionFrames": round(LOOP_SECONDS / 0.04),
              "alwaysRealTime": True, "bodyLength": BODY_LENGTH, "radius": R,
              "headView": {"aim": [0, 0.55, -0.75], "zoom": 0.24},
              "fleeFaceView": {"aim": [0, 3.45, -0.85], "zoom": 0.17},
              "motionView": {"azimuth": -50, "elevation": 48, "zoom": 0.85},
              "eventViews": {"flee": {"azimuth": -55, "elevation": 30, "zoom": 0.8, "aim": [0, 0.9, 2.0]}},
              "previewViews": {"three-quarter": {"azimuth": -40, "elevation": 20},
                               "side": {"azimuth": -90, "elevation": 0, "zoom": 0.6}}}
    return parts, colours, extras, textures


if __name__ == "__main__":
    parts, colours, extras, textures = build()
    extras["previewBackground"] = "#a9c98f"
    info = kit.export(sys.argv[1], parts, colours, extras, textures=textures)
    textures["Body1"][1].save(sys.argv[1].rsplit(".", 1)[0] + "-body.png")
    print("size", info["size"], "triangles", info["triangles"])
    big = {n: p["triangles"] for n, p in info["parts"].items() if p["triangles"] > 20000}
    print("over 20k:", big or "none")
