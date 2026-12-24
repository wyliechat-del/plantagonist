"""Rough options for the Snaposaurus Rex, the level 6 plant (Wylie's brief and
sketch, 2026-12-23; models/plants/art/snaposaurus-sketch-1.png). Still figures
to choose a design from: the moving model is built once one is chosen.

Wylie: a nightmare creature. Humanoid, on long legs that bend backwards like a
bird's (trunks tied with vines, large root feet). The legs stand upright and
the body slumps forward as if in pain: visible hips, a narrow waist, then a
chest of vine ribs. The tail is up, with leaf spines. A long neck ends in a
long faced head with wide jaws and the fly trap teeth; four vine tongues shoot
from it. Orange and yellow petals burst from the back, some drooping. From
them rise four tentacles with small mouths (two up, two hanging clear of the
ground) and four plain vines. In flight the petals stretch like wings and the
small mouths drag behind.

Usage (from the repo root), then scripts/models/preview/budteryx-options.mjs
with PRE=snaposaurus-option COLS=2 ASPECT=1.25
VIEWS=shut6,side6,front6,face6,bite6,chest6,walk6,fly6:
  python3 scripts/models/snaposaurus_options.py OUT_DIR
Writes option<N>-shut.glb, -bite.glb, -walk.glb and -fly.glb. Front is -Z, y 0
the ground.
"""
import math
import os
import sys

import numpy as np
import trimesh
from trimesh.transformations import rotation_matrix, translation_matrix

import budteryx_options as B
import build_seedling as S
import saplodocus_options as P
import shrubosaurus_options as H
from budteryx_options import FRONT, along, curve, rad, sheet, unit
from saplodocus_options import facing, repaint, ringed, spike, tube
from skin_kit import Atlas, Model, blob, mix

UP = np.array([0, 1.0, 0])
# How a petal leans along its length: (share, degrees; 90 stands straight out
# of the back, 0 lies along it).
STAND = [(0, 86), (.3, 78), (.6, 62), (.85, 40), (1, 14)]
ARCH = [(0, 78), (.25, 56), (.5, 26), (.78, -6), (1, -30)]
DROOP = [(0, 64), (.2, 28), (.42, -18), (.7, -56), (.9, -70), (1, -50)]
LIMP = [(0, 50), (.15, 10), (.35, -48), (.65, -80), (.9, -86), (1, -70)]
WING = [(0, 34), (.3, 20), (.6, 4), (.85, -10), (1, -4)]

# spine: (up, ahead is less than 0, half width) from the tail's tip to the
# head; hip, chest and neck are places in it. petals: (way, length, half
# width, lean, yellow). Ways: 0 points at the head, + is the plant's right.
OPTIONS = {
    # Closest to the sketch.
    1: dict(spine=[(10.4, 8.2, .04), (8.3, 6.1, .16), (7.05, 3.6, .36), (6.75, 1.1, .66), (6.60, -.7, .36), (6.45, -2.0, .40), (5.45, -4.3, .40), (5.05, -5.2, .36), (4.80, -6.2, .32), (4.10, -6.95, .32)],
            hip=3, chest=(5, 6), neck=7, tilt=66,
            head=dict(long=3.0, wide=.68, snout=.40, tall=.44, blunt=.30), size=1.12, fang=1.25, hollow=.10,
            eye=dict(at=(.46, .40, -.62), r=.27, bulge=(.29, .28, .35), tilt=30, out=.50),
            ribs=dict(n=6, wide=1.12, deep=1.16, end=168, thick=.125, slant=.75, cell="pot"), core="flesh",
            petals=[(12, 3.1, .86, ARCH, 0), (-42, 3.0, .84, DROOP, 1), (62, 2.9, .84, DROOP, 1), (-100, 3.0, .80, LIMP, 0), (128, 2.8, .84, STAND, 0), (-150, 3.1, .80, STAND, 1), (28, 2.6, .72, STAND, 1), (-20, 2.7, .74, STAND, 0)],
            leg=1.0, hips=1.05, bend=2.1, toes=1.0, spines=12, spine_long=1.35, spine_wide=.42, trap=.64),
    # Starved: tall, human and thin, its chest an open cage with a heart in it.
    2: dict(spine=[(11.6, 6.6, .03), (9.6, 5.4, .10), (8.05, 3.3, .22), (7.75, 1.0, .42), (8.25, -.35, .21), (8.65, -1.7, .27), (7.55, -3.75, .27), (6.80, -4.50, .23), (5.85, -5.1, .20), (4.85, -5.4, .21)],
            hip=3, chest=(5, 6), neck=7, tilt=78,
            head=dict(long=3.15, wide=.54, snout=.27, tall=.42, blunt=.24), size=1.08, fang=1.45, hollow=.17,
            eye=dict(at=(.36, .34, -.58), r=.19, bulge=(.25, .22, .28), tilt=34, out=.56), iris=((255, 250, 190), (240, 60, 20)),
            ribs=dict(n=7, wide=1.05, deep=1.30, end=160, thick=.085, slant=1.05, cell="budlid"), core="heart", skull=True,
            petals=[(8, 2.8, .58, ARCH, 1), (-46, 3.2, .60, LIMP, 0), (58, 3.0, .58, LIMP, 1), (-104, 3.3, .56, LIMP, 1), (112, 3.1, .58, DROOP, 0), (-150, 3.0, .54, STAND, 0), (160, 2.8, .54, STAND, 1), (-14, 2.7, .52, STAND, 1), (34, 2.5, .50, STAND, 0)],
            leg=.72, hips=1.0, bend=2.5, toes=1.25, spines=15, spine_long=1.25, spine_wide=.24, trap=.54,
            wood=(.80, .78, .78), green=(.74, .80, .70), grey=.45),
    # The beast: a heavy tyrant, its ribs open like a second set of jaws.
    3: dict(spine=[(8.9, 8.4, .07), (7.2, 6.6, .30), (6.1, 4.2, .62), (5.95, 1.4, 1.02), (5.95, -.6, .56), (6.1, -2.0, .62), (5.45, -4.3, .60), (5.25, -5.2, .56), (5.35, -6.1, .50), (4.95, -6.9, .50)],
            hip=3, chest=(5, 6), neck=7, tilt=38,
            head=dict(long=2.75, wide=.98, snout=.66, tall=.56, blunt=.40), size=1.30, fang=1.35, hollow=.08,
            eye=dict(at=(.68, .52, -.70), r=.25, bulge=(.34, .30, .40), tilt=32, out=.44),
            ribs=dict(n=6, wide=1.55, deep=1.42, end=134, thick=.17, slant=.35, cell="budlid", open=True), core="flesh",
            petals=[(0, 3.0, 1.10, ARCH, 1), (-48, 3.3, 1.12, DROOP, 0), (52, 3.3, 1.12, DROOP, 1), (-98, 3.2, 1.05, DROOP, 1), (102, 3.1, 1.05, LIMP, 0), (-150, 3.2, 1.0, STAND, 0), (150, 3.2, 1.0, STAND, 1), (22, 2.8, .90, STAND, 0), (-24, 2.8, .90, STAND, 1), (180, 2.6, .9, ARCH, 0)],
            leg=1.45, hips=1.25, bend=1.9, toes=1.05, spines=10, spine_long=1.65, spine_wide=.60, trap=.80),
    # The husk: black thorny wood, torn petals and a lower jaw that splits.
    4: dict(spine=[(9.4, 6.2, .06), (9.0, 5.0, .14), (7.35, 3.5, .32), (6.85, 1.1, .60), (7.05, -.7, .30), (7.05, -2.0, .36), (5.80, -4.0, .36), (5.70, -5.0, .31), (6.0, -6.1, .27), (5.05, -7.05, .28)],
            hip=3, chest=(5, 6), neck=7, tilt=58, thorns=True, face=(.52, .50, .46),
            head=dict(long=3.0, wide=.76, snout=.34, tall=.46, blunt=.24), size=1.14, fang=1.6, hollow=.15, split=24, gape=13,
            eye=dict(at=(.50, .42, -.66), r=.25, bulge=(.30, .27, .37), tilt=38, out=.48), iris=((255, 120, 60), (170, 10, 10)),
            ribs=dict(n=6, wide=1.18, deep=1.30, end=146, thick=.12, slant=.65, cell="pot", open=True), core="flesh",
            petals=[(6, 3.0, .78, ARCH, 0), (-38, 3.4, .78, LIMP, 1), (50, 3.0, .80, DROOP, 0), (-84, 3.4, .74, LIMP, 0), (94, 3.5, .76, LIMP, 1), (-138, 3.0, .74, STAND, 1), (146, 3.3, .70, STAND, 0), (-14, 2.9, .66, STAND, 0), (28, 2.6, .64, STAND, 1)], ragged=True,
            leg=.95, hips=1.1, bend=2.4, toes=1.35, spines=11, spine_long=1.45, spine_wide=.34, trap=.62,
            wood=(.50, .46, .50), green=(.62, .66, .52), grey=.30),
}
# Draft 2 (Wylie chose 1, with edits): the rib cage nearer the head, a shorter
# neck so it slumps more, heavier thighs and feet, leaf fins from the head
# down, and petals further back, in a ring round a node on its back that all
# the tentacles and vines grow from. The petals meet the fins on both sides.
OPENED = [(0, 58), (.2, 46), (.45, 26), (.75, 4), (1, -16)]
INNER = [(0, 70), (.3, 62), (.6, 44), (.85, 22), (1, 4)]
OPTIONS[5] = dict(
    OPTIONS[1],
    spine=[(10.4, 8.2, .04), (8.3, 6.1, .16), (7.05, 3.6, .36), (6.75, 1.1, .66), (6.60, -.8, .36), (6.20, -2.35, .42), (4.95, -4.65, .42), (4.68, -5.25, .38), (4.46, -5.75, .34), (4.18, -6.15, .34)],
    tilt=70, node=dict(at=.42, r=.50, long=1.45), thigh=1.28, foot=1.35, fins=5,
    petals=[(0, 2.5, .84, OPENED, 0), (36, 2.9, .90, ARCH, 1), (-36, 2.9, .90, ARCH, 0), (66, 3.0, .86, DROOP, 0), (-66, 3.0, .86, DROOP, 1), (118, 3.0, .86, DROOP, 1), (-118, 3.0, .86, DROOP, 0),
            (150, 2.7, .86, ARCH, 0), (-150, 2.7, .86, ARCH, 1), (180, 2.5, .84, OPENED, 1), (4, 2.3, .66, INNER, 1), (-28, 2.2, .60, INNER, 0), (68, 2.2, .54, INNER, 1), (154, 2.3, .62, INNER, 0), (-64, 2.2, .54, INNER, 1), (-172, 2.2, .60, INNER, 1)],
)
# Drafts 3 to 5 (Wylie's edits, 2026-12-23 and 24). The head is level 5's
# turned into a wooden skull, as if it is becoming a tree: glowing orange eyes
# in deep sockets, glowing cracks, jagged jaws instead of teeth, leaves over
# the crown and short branches sweeping back (art/snaposaurus-ref-b). It is
# weary, too heavy to lift: the tail is up and the body tilts down to a head
# near the ground. The heart glows and the hip loops rise over the back. Four
# separate mouth vines, orange and green; four separate vines wave on the
# back; the four tentacles with mouths all face forward, two above, two below.
OPTIONS[6] = dict(
    OPTIONS[5],
    spine=[(12.6, 6.4, .04), (10.7, 5.1, .16), (8.75, 3.1, .36), (7.25, 1.1, .66), (6.25, -.75, .36), (5.35, -2.3, .42), (3.85, -4.75, .42), (3.15, -5.75, .39), (2.30, -7.0, .36), (1.88, -8.25, .35)],
    tilt=10, gape=10, skull3=dict(long=2.25, wide=.76, snout=.50, tall=.40, blunt=.30, jag=.46), size=1.32,
    core="heart", heart=1.55, hip_loop=2.9, forward=True, fins=8,
    ribs=dict(OPTIONS[1]["ribs"], n=7, wide=1.18, deep=1.22, thick=.12),
)
# Draft 6 (Wylie's edits, 2026-12-24): a real rib cage (art/snaposaurus-ref-ribs:
# a sternum, and an arch at the tummy end up to its tip), a full bloom of petals
# square to the spine, four longer back vines in two greens, lower mouths just
# past the ribs like hands, the chin higher, and longer branches for a crown.
# In the bite the head stays down and the mouth vines do the work.
# bloom's petals: (way, length, half width, lean, yellow), ways as above.
OUTER = [(0, 76), (.25, 63), (.55, 42), (.8, 14), (1, -14)]
SIDE = [(0, 70), (.25, 52), (.5, 24), (.8, -10), (1, -34)]
MIDDLE = [(0, 78), (.3, 66), (.6, 48), (.85, 22), (1, -4)]
HEART = [(0, 86), (.4, 80), (.7, 62), (1, 30)]
OPTIONS[7] = dict(
    OPTIONS[6],
    spine=[*OPTIONS[6]["spine"][:7], (3.05, -5.85, .39), (2.42, -7.05, .36), (2.42, -8.35, .35)],
    tilt=3, cage=dict(wide=1.34, thick=.125), branch=1.55, vines=(5.2, 5.9, 6.5, 5.5),
    bloom=dict(turn=.14, lift=.55), node=dict(at=.42, r=.62, long=1.35),
    petals=[(a, 3.4 if abs(a) < 50 else 3.9 if abs(a) > 130 else 3.5, 1.12, OUTER if abs(a) < 50 or abs(a) > 130 else SIDE, i % 2) for i, a in enumerate((0, 42, 74, 106, 138, 180, -138, -106, -74, -42))]
    + [(a, 3.2, .98, MIDDLE, (i + 1) % 2) for i, a in enumerate((20, 60, 120, 160, -160, -120, -60, -20))]
    + [(a, 1.65, .54, HEART, i % 2) for i, a in enumerate((0, 60, 120, 180, -120, -60))],
)
# Draft 7: the petals grow from the spine itself, arch up and droop back over
# it at the ends; shorter lower mouths, every small mouth joined to its vine by
# a flared cup, no teeth on the mouth vines, slightly bigger feet.
ALONG = [(0, 84), (.25, 74), (.46, 46), (.68, 0), (.86, -42), (1, -60)]
ACROSS = [(0, 80), (.25, 64), (.45, 26), (.68, -26), (.86, -58), (1, -68)]
CROWN = [(0, 88), (.30, 78), (.55, 50), (.78, 6), (1, -36)]
CORE = [(0, 88), (.4, 78), (.7, 46), (1, -4)]
OPTIONS[8] = dict(
    OPTIONS[7],
    bloom=dict(turn=.06, lift=-.22, ring={id(CROWN): .74, id(CORE): .56}), cup=True, bare=True, foot=1.55, hands=((1.80, -1.20, .35), (1.65, -.95, .02)),
    petals=[(a, 3.9 if min(abs(a), 180 - abs(a)) < 50 else 3.5, 1.10, ALONG if min(abs(a), 180 - abs(a)) < 50 else ACROSS, i % 2) for i, a in enumerate((0, 38, 74, 106, 142, 180, -142, -106, -74, -38))]
    + [(a, 3.1, .94, CROWN, (i + 1) % 2) for i, a in enumerate((20, 60, 120, 160, -160, -120, -60, -20))]
    + [(a, 1.75, .56, CORE, i % 2) for i, a in enumerate((0, 60, 120, 180, -120, -60))],
)
# Draft 8: the legs a tiny bit closer to the ribs, everything else in place.
# Draft 9 (Wylie's edits after build 36F, 2026-12-24): the heart is set into the
# backbone at the top of the rib cavity (`nest`: how far along the chest its
# middle is, 0 the tummy end, and how far under the backbone's line), and a bowl of wood and vines closes the hips (`pelvis`:
# how deep it hangs).
OPTIONS[9] = dict(
    OPTIONS[8],
    spine=[*OPTIONS[8]["spine"][:3], (6.95, .60, .66), *OPTIONS[8]["spine"][4:]],
    node=dict(OPTIONS[8]["node"], at=.355), nest=(.36, .56), pelvis=1.75,
)
HINGE = H.HINGE


def paint(atlas, o):
    H.paint(atlas, dict(o, spotted=False))
    n = atlas.img.shape[0] // 4

    def cell(name):
        x, y = atlas.at[name]
        return atlas.img[y * n:y * n + n, x * n:x * n + n]

    # Yellow petals: the same splotches on yellow. The orange ones turn
    # yellow at the root, so the two belong together.
    c = cell("bud").astype(float)
    plain = np.clip((c[..., :1] - 150) / 40, 0, 1)
    v = np.linspace(0, 1, n)[:, None, None]
    gold = np.array((255, 206, 48.0)) * (1 - .22 * np.clip((v - .7) / .3, 0, 1)) - (0, 0, 8)
    shade = np.clip(c.sum(2, keepdims=True) / 420, .75, 1.08)
    cell("leg")[:] = np.clip(c + (gold * shade - c) * plain * .88, 0, 255)
    cell("bud")[:] = np.clip(c + (gold * shade - c) * plain * .75 * np.clip(1 - v / .35, 0, 1), 0, 255)
    # Ribs: old wood, as pale as bone.
    repaint(atlas, "budlid", lambda u, v: np.array(mix((150, 116, 74), (226, 204, 156), np.clip(.55 + .3 * np.sin(v * 24 + np.sin(u * 22)) + .2 * np.sin(u * 60), 0, 1))))
    if "skull3" in o:
        # Orange vines, and a wooden face: v is 0 in the hollows and .3 on the
        # ridges; past that is the inside of the mouth.
        repaint(atlas, "budlid", lambda u, v: np.array(mix((206, 84, 18), (255, 158, 44), np.clip(.5 + .5 * np.sin(v * 6.28), 0, 1))) * np.where(np.abs(np.sin(u * 44 + np.sin(v * 6.28))) < .07, .78, 1))

        def face(u, v):
            t = np.clip(v / .30, 0, 1)
            c = np.array(mix((20, 10, 8), (112, 78, 50), np.clip(t / .42, 0, 1)))
            c = c + (np.array((196, 164, 116.0))[:, None, None] - c) * np.clip((t - .42) / .58, 0, 1)
            grain = np.sin(u * 95 + np.sin(v * 50 + u * 9) * 1.6) * .5 + np.sin(u * 41 + np.sin(v * 31) * 2) * .5
            c = c * (1 + .27 * grain) * np.where(grain < -.74, .62, 1)
            return np.where(v < .325, c, np.array(mix((92, 14, 18), (34, 4, 10), np.clip((v - .34) / .3, 0, 1))))
        repaint(atlas, "lid", face)
    if "vines" in o:
        # No painted eyes on the skull, so their square holds a darker green.
        cell("eye")[:] = np.clip(cell("petal") * np.array((.46, .56, .52)), 0, 255)
    repaint(atlas, "dark", (lambda u, v: np.array(mix((255, 236, 130), (255, 110, 14), np.clip(.45 + .55 * np.sin(u * 26 + np.sin(v * 9) * 2), 0, 1)))) if "skull3" in o else lambda u, v: np.array(mix((255, 214, 90), (232, 40, 30), np.clip(.5 + .5 * np.sin(u * 26 + np.sin(v * 9) * 2), 0, 1))))
    if o.get("skull"):
        # The face is bare old wood, like a skull, dark at the lips.
        for name in ("skin", "chin"):
            c = cell(name).astype(float)
            u = np.linspace(0, 1, n)[None, :, None]
            grain = np.clip(.62 + .22 * np.sin(u * 70 + np.sin(v * 40) * 1.5) + .16 * np.sin(u * 31 + v * 30), 0, 1)
            wood = np.array((158, 124, 84.0)) + (np.array((232, 214, 172.0)) - (158, 124, 84)) * grain
            wood = wood * (1 - .55 * np.clip((v - .20) / .12, 0, 1))
            cell(name)[:] = np.where(v < .335, wood, c)
    # Older and more sickly than the plants before it.
    for names, tint in ((("pot", "root"), o.get("wood", (.90, .86, .84))), (("petal", "neck", "leaf") + (() if "skull3" in o else ("lid",)) + (() if o.get("skull") else ("skin",)), o.get("green", (.82, .88, .76)))):
        for name in names:
            c = cell(name).astype(float)
            grey = c.mean(2, keepdims=True)
            # The mouth's red and the lips keep their colour.
            keep = (c[..., :1] > c[..., 1:2] * 1.25) if name == "skin" else np.zeros_like(grey, bool)
            tone = o.get("face", tint) if name in ("skin", "lid") else tint
            cell(name)[:] = np.where(keep, c, np.clip((c + (grey - c) * o.get("grey", .12)) * tone, 0, 255))
    if "skull3" in o:
        weather(cell, n)


def weather(cell, n):
    """Dark burnt tips on the petals, and glowing cracks in the skull. cell:
    a square of the atlas, [the picture's v][its u]."""
    v, u = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n), indexing="ij")
    wave = np.sin(u * 31 + np.sin(v * 17) * 2) * .5 + np.sin(v * 23 + np.sin(u * 13) * 2.2) * .5

    def blend(name, colour, much):
        c = cell(name).astype(float)
        much = np.clip(much, 0, 1)[..., None]
        cell(name)[:] = np.clip(c + (np.array(colour, float) - c) * much, 0, 255)

    for name in ("bud", "leg"):
        x = np.abs(np.where(u < .5, u * 4 - 1, (u - .5) * 4 - 1))
        blend(name, (96, 26, 12), (v - .66 + wave * .07) * 3.8)
        blend(name, (26, 14, 14), (v - .82 + wave * .06 + .13 * x ** 3) * 7)
    line = np.abs(np.sin(u * 15 + np.sin(v * 12) * 1.5 + np.sin(u * 47) * .35))
    gate = (np.sin(u * 9 + v * 11) > -.15) * (v < .31)
    blend("lid", (150, 40, 8), np.clip(1 - line / .17, 0, 1) * gate)
    blend("lid", (255, 150, 30), np.clip(1 - line / .075, 0, 1) * 1.5 * gate)


class LongHead(H.Head):
    """The long face: H.Head with a brow, a ridge down the nose, sunken
    cheeks and longer teeth. Its jaw can come in two halves."""

    def __init__(self, o):
        super().__init__(o, True)
        self.o = o

    def field(self, x, y, z):
        h, ax = self.h, np.abs(x)
        long, (ex, ey, ez) = h["long"], self.e["at"]
        d = super().field(x, y, z)
        # A ridge down the nose, and a heavy brow over each eye.
        d = S.join(d, S.ellipsoid(x, y, z, (0, h["tall"] * .70, -long * .48), (.10, .13, long * .42)), .12)
        t = np.clip((z - (ez - .34)) / .62, 0, 1)
        line = np.sqrt((ax - (ex * .42 + t * ex * .80)) ** 2 + ((y - (ey + .10 + t * .13)) * 1.2) ** 2 + np.maximum(np.abs(z - ez + .03) - .30, 0) ** 2)
        d = S.join(d, line - .080, .20)
        # Sunken cheeks behind the lips, and hollows beside the nose.
        k = self.o["hollow"]
        for at, r in (((h["wide"] * 1.06, h["tall"] * .36, -long * .42), (.20 + k, .13 + k * .6, long * .17)),
                      ((h["snout"] * 1.10, h["tall"] * .42, -long * .70), (.12 + k * .6, .10 + k * .4, long * .11)),
                      ((h["wide"] * 1.02, -h["tall"] * .62, -long * .34), (.16 + k, .16 + k * .5, long * .22))):
            d = S.meet(d, -S.ellipsoid(ax, y, z, at, r), .10)
        return d

    def jaw(self, side, faces):
        """Half of the lower jaw, cut down the middle."""
        keep = LongHead.field
        try:
            LongHead.field = lambda me, x, y, z: S.meet(keep(me, x, y, z), .015 - side * x, .06)
            return self.half(False, faces)
        finally:
            LongHead.field = keep

    def teeth(self, upper, gap=.235):
        line, s = self.lip()
        n = int(s[-1] / gap) // 2 * 2 + 1
        out, rng = [], np.random.default_rng(5 + upper)
        for k in range(n - (not upper)):
            q = (k + (.5 if upper else 1)) / n
            i = int(np.argmin(np.abs(s / s[-1] - q)))
            a, b = line[max(i - 6, 0)], line[min(i + 6, len(line) - 1)]
            t = unit(b - a)
            side = np.array([t[1], 0, -t[0]])
            at = np.array([line[i][0], float(self.mouth_y(line[i][1])), line[i][1]])
            if side @ (at - (0, 0, -self.h["long"] * .5)) < 0:
                side = -side
            front = 1 - abs(q - .5) * 2
            long = (.22 + .30 * front ** .8) * (1.25 if k % 2 else .80) * (1 if upper else .88) * self.o["fang"] * rng.uniform(.86, 1.14)
            sign = -1 if upper else 1
            tooth, share = S.tooth(at - np.array([0, sign * .05, 0]) + side * .01, side, sign, long + .05, .044 + .016 * front)
            out.append((tooth, share, np.sign(at[0]) or 1))
        return out


def segment(x, y, z, a, b, r0, r1):
    """A tapering rod from a to b, as a distance field."""
    a, d = np.array(a, float), np.array(b, float) - np.array(a, float)
    t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1] + (z - a[2]) * d[2]) / (d @ d), 0, 1)
    return np.sqrt((x - a[0] - t * d[0]) ** 2 + (y - a[1] - t * d[1]) ** 2 + (z - a[2] - t * d[2]) ** 2) - (r0 + (r1 - r0) * t)


class WoodSkull(H.Head):
    """Level 5's head with the flesh gone: brows and cheekbones like bent
    wood, deep sockets, a skull's nose, and jaws that end in jagged points."""

    def __init__(self, h):
        super().__init__(dict(head=h, eye=None), False)
        long = h["long"]
        self.socket = np.array([.37, .33, -.90])
        line, s = self.lip()
        self.points = {}
        rng = np.random.default_rng(11)
        for upper in (True, False):
            out = []
            n = 17 if upper else 16
            for k in range(n):
                q = (k + .5) / n
                i = int(np.argmin(np.abs(s / s[-1] - q)))
                x, z = line[i]
                front = 1 - abs(q - .5) * 2
                size = h["jag"] * (.55 + .55 * front) * (1.25 if (k % 3 == 1) else .72) * rng.uniform(.85, 1.15) * (1 if upper else .9)
                away = unit(np.array([x, 0, z + long * .55]))
                base = np.array([x, float(self.mouth_y(z)), z]) - away * (.05 if upper else .12)
                way = np.array([0, -1.0 if upper else 1.0, 0]) + away * (.30 if upper else .06) + np.array([0, 0, rng.uniform(-.1, .22)])
                out.append((base - way * .05, base + way * size, .150))
            self.points[upper] = out

    def field(self, x, y, z):
        h, ax = self.h, np.abs(x)
        long = h["long"]
        d = super().field(x, y, z)
        if getattr(self, "socket", None) is None:
            return d
        d = S.join(d, S.ellipsoid(x, y, z, (0, .24, -.36), (.60, .46, .58)), .16)
        # Brows that sweep up and out, cheekbones, and a ridge to the nose.
        d = S.join(d, segment(ax, y, z, (.08, .42, -1.24), (.58, .70, -.66), .080, .075), .09)
        d = S.join(d, segment(ax, y, z, (.58, .70, -.66), (.62, .66, -.10), .075, .04), .10)
        d = S.join(d, segment(ax, y, z, (.42, .12, -1.40), (.74, .15, -.76), .055, .085), .09)
        d = S.join(d, segment(ax, y, z, (.74, .15, -.76), (.72, .12, -.10), .085, .045), .10)
        d = S.join(d, segment(x, y, z, (0, .42, -1.10), (0, .27, -long + .55), .09, .07), .12)
        # Hollows: the sockets, the nose, the cheeks and the temples.
        for at, r, k in ((self.socket, (.25, .21, .40), .05), ((.105, .27, -long + .50), (.080, .17, .27), .03),
                         ((h["snout"] * 1.18, .17, -long * .72), (.18, .10, .34), .08), ((.80, .40, -.42), (.18, .13, .24), .08)):
            d = S.meet(d, -S.ellipsoid(ax, y, z, at, r), k)
        return d

    def part(self, upper, faces):
        plain = H.Head.field

        def field(x, y, z):
            d, m = self.field(x, y, z), self.mouth_y(z)
            low = np.maximum(y - m, z - HINGE[2])
            roof = .20 * np.clip(1 - (x / (self.h["wide"] * .95)) ** 2, 0, 1)
            if upper:
                hollow = np.maximum(np.maximum(d + .10, m - y - .5), np.maximum(y - m - roof, z - HINGE[2] - .06))
                d = S.meet(d, -(low - .004), .05)
            else:
                hollow = np.maximum(d + .10, m - y - roof * .9)
                d = S.meet(S.meet(d, y - m + .004, .05), z - HINGE[2] - .10, .10)
            d = S.meet(d, -hollow, .04)
            for a, b, r in self.points[upper]:
                d = S.join(d, segment(x, y, z, a, b, r, .006), .035)
            return d

        w, long = self.h["wide"] + .45, self.h["long"]
        m = blob(field, (-w, -1.0, -long - .35), (w, 1.1, .45), .030, faces)
        x, y, z = m.vertices.T
        inside = -self.field(x, y, z) > .03
        near = np.min([segment(x, y, z, a, b, r, .006) for a, b, r in self.points[upper]], 0) < .012
        tip = np.min([np.linalg.norm(m.vertices - b, axis=1) / np.linalg.norm(b - a) for a, b, r in self.points[upper]], 0)
        # Pale on what stands out, dark in what is carved away.
        raised = plain(self, x, y, z)
        v = np.clip(.50 + raised * 3.4, .02, .92)
        v = np.where(near, np.clip(1.0 - tip * .50, .45, 1), v)
        if upper:
            far = np.linalg.norm((np.c_[np.abs(x), y, z] - self.socket) / (.29, .25, .44), axis=1)
            v = np.where(far < 1.04, np.minimum(v, .02 + .3 * np.clip((far - .92) / .12, 0, 1)), v)
        v = np.where(inside & ~near, .36 + .5 * np.clip((z + long) / long, 0, 1), v * .30)
        return m, np.c_[np.clip(.5 + np.arctan2(x, .25 - z) / math.pi, 0, 1), v]

    def surface(self, start, way):
        """Where a line from inside the head comes out of it."""
        t = np.linspace(0, 1.6, 240)[:, None]
        p = np.array(start, float) + unit(np.array(way, float)) * t
        d = self.field(*p.T)
        out = np.nonzero(d > 0)[0]
        return p[out[0]] if len(out) else p[-1]


def rib_cage(add, vine, o, at, axes, q0, q1, full):
    """Ribs as in a skeleton. They leave the backbone, slope back towards the
    tummy round the sides, then turn up to a flat sternum. The last ones join
    one edge on each side, and the two edges rise in an arch to the sternum's
    tip (the xiphoid process). Behind them is one short free rib a side.
    Returns the middle of the chest."""
    c, thick = o["cage"], o["cage"]["thick"]
    f, side, up = axes((q0 + q1) / 2)
    length = np.linalg.norm(at(q1) - at(q0))
    # Down from the backbone at a share of the chest's length (0 the neck end).
    head = lambda t: at(q1 + (q0 - q1) * (t * 1.16 - .10))
    place = lambda t, out, down, s=1: head(0) + side * s * out - up * down - f * length * t
    wide = lambda t: c["wide"] * full * float(np.interp(t, [0, .15, .35, .6, .85, 1.1], [.56, .80, .95, 1.0, .95, .84]))
    top, tip = place(.16, 0, 1.30), place(.62, 0, 2.22 * full)
    bone = lambda t: top + (tip - top) * t - up * .10 * math.sin(math.pi * t)
    # The sternum: flat, broad at the neck end, with a small pointed tip.
    points = [bone(t) for t in np.linspace(0, 1, 9)]
    m, uv, _ = tube([bone(0) + (bone(0) - bone(.1)) * .8, *points, tip - f * .26 - up * .02], [(0, .10), (.08, .30), (.25, .21), (.80, .25), (.90, .13), (1, .03)], sections=14, count=60)
    flat = unit(np.cross(side, tip - top))
    m.vertices = m.vertices - ((m.vertices - top) @ flat)[:, None] * flat * .45
    add("Plant", m, "pot", uv, angle=80)
    for s in (1, -1):
        # The edge of the arch, from the sternum's tip back and up to the side.
        end = place(1.32, wide(1.05) * .96, 1.22, s)
        edge = curve([tip + side * s * .06, tip + side * s * .30 - f * .24, place(.88, wide(.8) * .50, 2.16 * full, s), place(1.14, wide(1) * .80, 1.86 * full, s), end], 60)[0]
        vine(edge, [(0, thick * 1.25), (.5, thick * 1.05), (1, thick * .8)], "pot", sections=9, count=50)
        for i in range(8):
            t = i / 7
            w = wide(t)
            deep = float(np.interp(t, [0, .5, 1], [1.30, 2.10, 1.75])) * full
            slant = float(np.interp(t, [0, .5, 1], [.10, .26, .30]))
            spine = head(t) - up * .05
            path = [spine, spine + side * s * w * .55 - f * length * slant * .15 + up * .02, spine + side * s * w * .93 - up * deep * .22 - f * length * slant * .5, spine + side * s * w - up * deep * .48 - f * length * slant * .9]
            if i < 5:
                # Its own way to the sternum, turning up towards the neck.
                join = bone((0, .22, .45, .68, .90)[i])
                low = join + side * s * w * .62 + (path[3] - join) @ f * f * .72 + up * .10
                path += [low, join + side * s * .16]
            else:
                path += [edge[(27, 42, 58)[i - 5]]]
            vine(path, [(0, thick * 1.35), (.5, thick * 1.05), (.8, thick * .92), (1, thick * .80)], "pot", sections=9, count=44)
        spine = head(1.17)
        vine([spine, spine + side * s * .60 - f * .12, spine + side * s * .92 - up * .34 - f * .34, spine + side * s * .96 - up * .72 - f * .52], [(0, thick * 1.2), (.7, thick * .8), (1, .02)], "pot", sections=8)
    return place(.62, 0, 1.12)


SKULLS = {}


def put_skull(add, vine, o, place, gape, number, glow):
    """The wooden skull, with its branches, leaves and glowing eyes."""
    if number not in SKULLS:
        k = WoodSkull(o["skull3"])
        SKULLS[number] = k, k.part(True, 15000), k.part(False, 9000)
    k, top, low = SKULLS[number]
    h, size = o["skull3"], np.linalg.norm(place[:3, 0])
    jaw = place @ rotation_matrix(rad(-gape), (1, 0, 0), HINGE)
    add("Plant", top[0], "lid", top[1], angle=48, move=place)
    use = getattr(add, "use", lambda *a: None)
    use("rigid", "Jaw")
    add("Plant", low[0], "lid", low[1], angle=48, move=jaw)
    use("rigid", "Head")

    def ball(radii, at, v, line):
        m = trimesh.creation.uv_sphere(radius=1, count=[14, 22])
        m.merge_vertices()
        m.vertices = m.vertices * radii + HINGE + at
        add("Plant", m, "lid", np.c_[m.vertices[:, 0] * .4 + .5, np.full(len(m.vertices), v)], line=line, move=place)

    ball((h["wide"] * .88, h["tall"] * .66, .30), (0, -.07, .10), .13, S.LINE)
    out = lambda p: (place @ np.r_[np.array(p, float), 1])[:3]
    if gape > 10 or use.__name__ == "use":
        ball((h["wide"] * .72, h["tall"] * .66, .16), (0, -.08, -.10), .80, 0)
        # Strings of vine at the corners of the jaw.
        for s in (1, -1):
            for far in (.36, .60, .82) if gape > 10 else ():
                a = np.array([s * h["wide"] * .84, .02, HINGE[2] - far, 1])
                ends = (place @ a)[:3], (jaw @ a)[:3]
                mid = (ends[0] + ends[1]) / 2
                vine([ends[0], mid + (out(HINGE) - mid) * .25, ends[1]], [(0, .07), (.5, .035), (1, .07)], "petal", line=.012, sections=7)
    # Eyes that glow, deep in the sockets.
    for s in (1, -1):
        at = k.socket * (s, 1, 1) + (-.02 * s, -.02, -.03)
        m = trimesh.creation.uv_sphere(radius=.120, count=[12, 18])
        m.merge_vertices()
        m.vertices = m.vertices * (1.1, .85, 1) + at
        # Each on its own bone, so it can go out.
        use("rigid", "EyeR" if s > 0 else "EyeL", out(at), np.eye(3))
        add("Glow", m, "dark", np.full((len(m.vertices), 2), (.1356, .5)), line=0, move=place)
        glow.append([*out(at + (.05 * s, 0, -.12)), .21 * size])
    use("rigid", "Head")
    # Leaves lie over the crown and the back of the head, like scales.
    rng = np.random.default_rng(3)
    for row, z in enumerate((-.62, -.40, -.18, .04, .24)):
        for a in np.linspace(-1, 1, 4 + row % 2) * (30 + 17 * row):
            way = np.array([math.sin(rad(a)), math.cos(rad(a)), 0])
            base = k.surface((0, .05, z), way)
            long = rng.uniform(.46, .62) * (1 + .10 * row)
            back = np.array([way[0] * .25, .04, 1.0])
            pts = [base - way * .05 - back * .06, base + way * .08 + back * .30 * long, base + way * .13 + back * .66 * long, base + way * .20 + back * long]
            m, share, side = along([out(p) for p in pts], [(0, .09), (.35, .20), (.7, .13), (1, .01)], [(0, .045), (1, .014)], place[:3, :3] @ np.cross(way, (0, 0, 1)), -.18)
            add("Plant", m, "leaf", np.c_[share, side * .5 + .5], line=.014)

    # Bare branches that sweep back and fork.
    twigs = []

    def branch(p, way, long, r, depth, seed):
        rng = np.random.default_rng(seed)
        pts, d = [np.array(p, float)], unit(np.array(way, float))
        for i in range(5):
            d = unit(d + rng.normal(0, .17, 3) + np.array([0, .13, .04]))
            pts.append(pts[-1] + d * long / 5)
        twigs.extend(out(q) for q in pts)
        vine([out(q) for q in pts], [(0, r * size), (.5, r * .66 * size), (1, r * .22 * size)], "pot", line=.014, sections=8 if depth else 6, count=26)
        if not depth:
            return
        for j, i in enumerate((2, 3, 4) if depth > 1 else (2, 4)):
            f = unit(pts[i + 1] - pts[i])
            side = unit(np.cross(f, (math.sin(seed + j * 2.2), .4, math.cos(seed + j * 2.2))))
            branch(pts[i], f * .75 + side * .75 + np.array([0, .25, 0]), long * (.50, .44, .36)[j], r * .55, depth - 1, seed * 7 + j + 1)

    for s in (1, -1):
        for i, (at, way, long, r) in enumerate((((.34, .52, -.30), (.50, .62, .80), 1.95, .115), ((.62, .40, -.20), (.95, .16, .72), 1.60, .095), ((.60, .02, .02), (.90, -.22, .75), 1.05, .065))):
            branch(np.array(at) * (s, 1, 1), np.array(way) * (s, 1, 1), long * o.get("branch", 1) * (1 if s > 0 else .92), r * o.get("branch", 1) ** .5, 2 if i < 2 else 1, 40 + i * 3 + (s < 0) * 17)
    return np.array(twigs)


HEADS = {}


def put_head(add, o, place, gape, number):
    """The head with its jaw dropped `gape` degrees. Returns the place of the
    throat."""
    split = o.get("split", 0)
    if number not in HEADS:
        h = LongHead(o)
        low = [h.jaw(s, 2600) for s in (1, -1)] if split else [h.half(False, 4200)]
        HEADS[number] = h.half(True, 6500), low, h.teeth(True), h.teeth(False)
    top, low, up_teeth, low_teeth = HEADS[number]
    h = o["head"]
    size = np.linalg.norm(place[:3, 0])
    turn = lambda a, axis=(1, 0, 0), at=HINGE: rotation_matrix(rad(a), axis, at)
    # A split jaw's halves swing apart as it opens.
    apart = split * np.clip(gape / 50, .12, 1)
    jaws = {s: place @ turn(-gape) @ (turn(-s * apart, (0, 1, 0), HINGE + (s * h["wide"] * .7, 0, 0)) if split else np.eye(4)) for s in (1, -1)}

    def teeth(row, move):
        for t, share, s in row:
            add("Plant", t, "tooth", np.c_[share * 0 + .5, share], line=.009, angle=80, face=(0, .6, -.8), move=move(s))

    add("Plant", top[0], "skin", top[1], angle=55, move=place)
    teeth(up_teeth, lambda s: place)
    for (m, uv), s in zip(low, (1, -1)):
        add("Plant", m, "chin", uv, angle=55, move=jaws[s])
    teeth(low_teeth, lambda s: jaws[s])

    def ball(radii, at, v, line):
        m = trimesh.creation.uv_sphere(radius=1, count=[14, 22])
        m.merge_vertices()
        m.vertices = m.vertices * radii + HINGE + at
        add("Plant", m, "chin", np.c_[m.vertices[:, 0] * 0 + .5, np.full(len(m.vertices), v)], line=line, move=place)

    ball((h["wide"] * .90, h["tall"] * .66, .30), (0, -.07, .10), .1, S.LINE)
    if gape > 10:
        # The throat, and strings of skin stretched at the corners.
        ball((h["wide"] * .72, h["tall"] * .66, .16), (0, -.08, -.10), .97, 0)
        for s in (1, -1):
            for far in (.34, .60, .86) if gape > 30 else (.4,):
                x = s * np.interp(far, [.3, 1.4], [h["wide"] * .88, h["wide"] * .80])
                a = np.array([x, .02, HINGE[2] - far, 1])
                ends = (place @ a)[:3], (jaws[s] @ a)[:3]
                mid = (ends[0] + ends[1]) / 2 + (place @ np.array([0, 0, HINGE[2] + .1, 1]))[:3] * .0
                mid = mid + ((place @ np.r_[HINGE, 1])[:3] - mid) * .22
                m, uv, _ = tube([ends[0], mid, ends[1]], [(0, .075), (.5, .032), (1, .075)], sections=7)
                add("Plant", m, "chin", np.c_[uv[:, 0] * 0 + .5, np.full(len(uv), .62)], line=.012, angle=80)
    e = o["eye"]
    for s in (1, -1):
        look = unit(FRONT + np.array([e["out"] * s, .42 if o["tilt"] > 45 else .05, 0]))
        if o.get("skull"):
            # An empty looking socket round each small eye.
            m = trimesh.creation.uv_sphere(radius=1, count=[12, 20])
            m.merge_vertices()
            m.vertices = m.vertices * (e["r"] * 1.75, e["r"] * 1.55, e["r"] * .62)
            add("Plant", m, "soil", np.full((len(m.vertices), 2), (.5, 0)), move=place @ facing(look, at=np.array(e["at"]) * (s, 1, 1), roll=e["tilt"] * s))
        spot = facing(look, at=np.array(e["at"]) * (s, 1, 1), roll=e["tilt"] * s)
        for name, m, cell, uv, line in B.eye(dict(eye=dict(e, half=54, pupil="slit")), s):
            if o.get("skull") and cell == "budlid":
                continue
            add(name, m, "lid" if cell == "budlid" else cell, uv, line=line, move=place @ spot)
    return size


def build(number, pose, path, rig=None):
    """rig: build_snaposaurus.Rig, which lays the pieces on bones. use(...)
    tells it what the next pieces belong to."""
    o = OPTIONS[number]
    use = rig.use if rig else lambda *a, **k: None
    biting, flying, walking = pose == "bite", pose == "fly", pose == "walk"
    atlas = Atlas()
    paint(atlas, o)
    if "iris" in o:
        spare = Atlas()
        B.paint(spare, dict(P.LOOK, eye=dict(pupil="slit", iris=o["iris"])))
        x, y = atlas.at["eye"]
        n = atlas.img.shape[0] // 4
        atlas.img[y * n:y * n + n, x * n:x * n + n] = spare.img[y * n:y * n + n, x * n:x * n + n]
    M = Model(atlas)
    if rig:
        rig.start(M)
    else:
        M.bone("Pot", np.eye(4))
    glow = []              # [x, y, z, size] of what shines
    rng = np.random.default_rng(number + 20)

    def add(name, m, cell, uv, line=S.LINE, angle=60, face=None, move=None):
        m = m.copy()
        if move is not None:
            m.apply_transform(move)
            m.fix_normals()
        M.add(name if not rig else rig.mesh(name, cell), m, cell, uv, rig.skin(m, uv) if rig else M.rigid("Pot", len(m.vertices)), line if not rig else line * rig.line, angle=angle, face=face)

    add.use = use

    def vine(points, r, cell, line=.02, thorns=None, **more):
        keys = r if isinstance(r, list) else [(0, r * .35), (.08, r), (.9, r), (1, r * .3)]
        m, uv, mid = tube(points, keys, **more)
        add("Plant", m, cell, uv, line=line, angle=80)
        for i in range(5, len(mid) - 5, 9) if thorns is not None else ():
            t = unit(mid[i + 1] - mid[i - 1])
            away = mid[i] - thorns(mid[i])
            away = unit(away - t * (away @ t) + rng.normal(0, .2, 3))
            r = np.interp(i / len(mid), *zip(*keys))
            m, uv = spike(mid[i] + away * r * .8, away, t, .34, .065)
            add("Plant", m, "root", uv, line=.012, angle=80)
        return mid

    def stalk(points, keys, back, sections=18, count=60, cell="neck"):
        m, uv, line = tube(points, keys, sections=sections, count=count)
        n = np.asarray(m.vertex_normals)
        add("Plant", m, cell, np.c_[uv[:, 0], np.clip(.5 + .5 * n @ unit(np.array(back, float)), 0, 1)], angle=80)

    # ---- The line of the body, from the tail's tip to the head ----
    spine = np.array(o["spine"], float)
    pts = np.c_[spine[:, 0] * 0, spine[:, :2]]
    thick = spine[:, 2]
    hip_i, (c0, c1), neck_i = o["hip"], o["chest"], o["neck"]
    tilt, yaw = o["tilt"], 0
    hip_y = pts[hip_i][1]
    if biting and "cage" in o:
        # Too heavy to lift: the neck only strains ahead, close to the ground.
        for i in range(neck_i, len(pts)):
            pts[i] = pts[i] + np.array([0, .06, -.32]) * (i - neck_i + .4)
        tilt = 0
    elif biting:
        # The body lunges up and the neck shoots out ahead.
        base = pts[neck_i]
        for i in range(neck_i, len(pts)):
            k = i - neck_i
            pts[i] = base + np.array([0, .30 * k ** 1.1 + .1, (-1.05 if "skull3" not in o else -1.55) * k - .15])
        tilt = -8
    if walking:
        # The head swings one way over the ground, the tail the other.
        for i in range(hip_i):
            pts[i, 0] = -.62 * (hip_i - i) ** 1.35
        for i in range(c1, len(pts)):
            pts[i, 0] = .42 * (i - c1) ** 1.35
        yaw = -30
    if flying:
        long = np.linalg.norm(np.diff(pts, axis=0), axis=1)
        go = np.interp(np.arange(len(long)), [0, 1, hip_i, c0, c1, len(long) - 1], [4, 2, -6, -4, 6, -10])
        step = np.c_[go * 0, np.sin(np.radians(go)), -np.cos(np.radians(go))] * long[:, None]
        line = np.vstack([[0, 0, 0], np.cumsum(step, axis=0)])
        pts = line - line[hip_i] + pts[hip_i]
        tilt = 12
    N = 200
    line, _ = curve(pts, N)
    share = np.linspace(0, 1, N)
    q_at = [float(share[np.argmin(np.linalg.norm(line - p, axis=1))]) for p in pts]
    ahead = np.gradient(line, axis=0)
    ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
    width = lambda q: float(np.interp(q, q_at, thick))
    at = lambda q: np.array([np.interp(q, share, line[:, i]) for i in range(3)])
    way = lambda q: unit(np.array([np.interp(q, share, ahead[:, i]) for i in range(3)]))

    def axes(q):
        f = way(q)
        side = unit(np.cross(f, UP))
        return f, side, np.cross(side, f)

    def round_body(q, a, far=1.0):
        _, side, up = axes(q)
        return at(q) + (side * math.sin(a) + up * math.cos(a)) * width(q) * far

    centre = lambda p: line[np.argmin(np.linalg.norm(line - p, axis=1))]
    thorn = centre if o.get("thorns") else None
    qh, qc0, qc1, qn = q_at[hip_i], q_at[c0], q_at[c1], q_at[neck_i]

    use("chain", "Spine", line, 25)
    # ---- Tail, hips, waist and backbone: a rope of trunks and vines ----
    end = (qn + 1) / 2
    qs = np.linspace(0, end, 70)
    m, uv, _ = tube([at(q) for q in qs], [(q / end, width(q) * .84) for q in np.linspace(0, end, 30)], sections=14, count=100)
    add("Plant", m, "pot", uv, line=0)
    n = 8
    for i in range(n):
        keys = [(q / end, max(width(q) * .40, .018)) for q in np.linspace(0, end, 30)]
        a = 2 * math.pi * i / n
        vine([round_body(q, a + 5.2 * q, .78) for q in qs], keys, "petal" if i % 3 == 0 else "pot", thorns=thorn if i % 3 == 1 else None, sections=9, count=110)

    # ---- The ribs: hoops of vine from the backbone round the chest ----
    r = o["ribs"]
    bottoms = {1: [], -1: []}
    for i in range(r["n"] if "cage" not in o else 0):
        t = i / (r["n"] - 1)
        q = qc0 + (qc1 - qc0) * (t * 1.14 - .10)
        f, side, up = axes(q)
        big = np.interp(t, [0, .25, .6, .85, 1], [.70, .94, 1.0, .88, .66])
        w, d = r["wide"] * big, r["deep"] * big
        # Flying, and breathing in to bite, the chest is fuller.
        d *= 1.06 if biting else 1
        for s in (1, -1):
            hoop = []
            stop = r["end"] + (rng.uniform(-10, 10) if r.get("open") else 0)
            for a in np.radians(np.linspace(6, stop, 14)):
                k = (1 - math.cos(a)) / 2
                p = at(q) + up * d * (math.cos(a) - 1) + side * s * w * math.sin(a) ** .85 - f * r["slant"] * k
                hoop.append(p)
            if r.get("open"):
                # Free ends curl out like claws.
                hoop[-1] = hoop[-1] + side * s * .10 - up * .16
            keys = [(0, r["thick"] * 1.35), (.5, r["thick"]), (.85, r["thick"] * .72), (1, .02 if r.get("open") else r["thick"] * .55)]
            vine(hoop, keys, r["cell"], sections=9, count=36, thorns=(lambda p, c=at(q) - up * d: c) if o.get("thorns") and i % 2 else None)
            bottoms[s].append(hoop[-1])
    f, side, up = axes((qc0 + qc1) / 2)
    use("rigid", "Chest", at((qc0 + qc1) / 2), (side, up, -f))
    mid = at((qc0 + qc1) / 2) - up * r["deep"] * .82 - f * r["slant"] * .35
    long = np.linalg.norm(at(qc1) - at(qc0)) * .56
    if "cage" in o:
        mid = rib_cage(add, vine, o, at, axes, qc0, qc1, 1.05 if biting else 1)
        if "nest" in o:
            mid = at(qc0 + (qc1 - qc0) * o["nest"][0]) - up * o["nest"][1]
    elif not r.get("open"):
        vine([(a + b) / 2 for a, b in zip(bottoms[1], bottoms[-1])], r["thick"] * 1.1, r["cell"], sections=9)
    frame = np.eye(4)
    frame[:3, 0], frame[:3, 1], frame[:3, 2], frame[:3, 3] = side, up, -f, mid
    m = trimesh.creation.uv_sphere(radius=1, count=[30, 44])
    m.merge_vertices()
    if o["core"] == "flesh":
        m.vertices = m.vertices * (r["wide"] * .70, r["deep"] * .72, long)
        v = m.vertices[:, 1] / r["deep"]
        add("Plant", m, "soil", np.c_[v * 0 + .5, np.clip(.42 + v * .25 + .34 * np.sin(m.vertices[:, 2] / long * 9 + np.sin(np.arctan2(m.vertices[:, 0], m.vertices[:, 1]) * 5)), 0, 1)], line=0, move=frame)
        # Green vines hold the ribs together on the outside.
        for k, a in enumerate((62, 104)):
            for s in (1, -1):
                pts_ = []
                for t in np.linspace(0, 1, 9):
                    q = qc0 + (qc1 - qc0) * (t * 1.14 - .10)
                    f_, side_, up_ = axes(q)
                    big = np.interp(t, [0, .25, .6, .85, 1], [.70, .94, 1.0, .88, .66])
                    b = rad(a + 9 * math.sin(t * 9 + k * 2 + s))
                    pts_.append(at(q) + up_ * r["deep"] * big * (math.cos(b) - 1) + side_ * s * (r["wide"] * big * math.sin(b) ** .85 + r["thick"] * .9 * (1 if a < 90 else 0) + .03) - f_ * r["slant"] * (1 - math.cos(b)) / 2)
                vine(pts_, r["thick"] * .50, "petal", line=.014, sections=7)
    else:
        # A heart of seeds, hung on vines in the empty chest.
        x, y, z = m.vertices.T
        big = o.get("heart", 1)
        lobes = 1 + (.10 * np.sin(np.arctan2(x, z) * 5 + y * 2) if big > 1 else 0)
        m.vertices = np.c_[x * .34 * lobes, y * .46 - .10 * (1 - x * x), z * .34 * lobes] * big
        if big > 1:
            glow.append([*mid, 1.05 * big])
        add("Glow" if big > 1 else "Plant", m, "dark", np.c_[np.arctan2(x, z) / 6.28 + .5, y * .5 + .5], line=.02, move=frame)
        for a in range(6 if "nest" in o else 0):
            # Roots from the backbone hold it, like a stone in a ring.
            b = rad(60 * a + 30)
            go = side * math.sin(b) + f * math.cos(b)
            wide_, tall_ = .34 * big, .46 * big
            grip = [mid + up * o["nest"][1] * .55 + go * (.30 + .25 * abs(math.cos(b))), mid + up * tall_ * .55 + go * wide_ * 1.02, mid + go * wide_ * 1.16, mid - up * tall_ * (.42 if a % 2 else .22) + go * wide_ * 1.02]
            vine(grip, [(0, .15), (.5, .10), (1, .015)], "pot", line=.014, sections=7)
        for a in range(5 if "nest" not in o else 0):
            d = np.array([math.sin(a * 1.26), 0, math.cos(a * 1.26)])
            go = side * d[0] + f * d[2]
            vine([mid + up * .30 * big + go * .10, mid + up * .62 * big + go * .32, at(qc0 + (qc1 - qc0) * (.15 + .16 * a))], .035, "petal", line=.012, sections=6)

    # ---- The neck and the head ----
    use("chain", "Spine")
    q1 = np.linspace(qn - .03, 1, 24)
    stalk([at(q) for q in q1], [(t, width(q) * (1.0 if t > .1 else .9)) for t, q in zip(np.linspace(0, 1, 24), q1)], (0, .6, -.8) if tilt > 45 else UP)
    for start, turns in ((0, 1.6), (2.1, 1.6), (4.2, -1.3)):
        vine([round_body(q, start + turns * 6.28 * (q - q1[0]) / (1 - q1[0]), 1.04) for q in np.linspace(q1[0], .985, 60)], [(0, .10 * thick[-1] / .32), (.6, .075 * thick[-1] / .32), (1, .03)], "pot", sections=8, thorns=thorn)
    size = o["size"]
    head = rotation_matrix(rad(yaw), (0, 1, 0)) @ rotation_matrix(rad(-tilt), (1, 0, 0)) @ np.diag([size, size, size, 1.0])
    look = unit(head[:3, :3] @ FRONT)
    head[:3, 3] = at(1.0) + look * .42
    stalk([at(.97), at(1.0), at(1.0) + look * .30, (head @ (0, -.04, -.10, 1))[:3]], [(0, width(1) * .98), (.6, width(1) * 1.08), (1, width(1) * 1.15)], (0, .6, -.8) if tilt > 45 else UP, count=20)
    gape = (58 if "cage" not in o else 44) if biting else o.get("gape", 6)
    use("rigid", "Head", head[:3, 3], head[:3, :3].T / size)
    if rig:
        use("rigid", "Jaw", (head @ np.r_[HINGE, 1])[:3], head[:3, :3].T / size)
        use("rigid", "Head")
    if "skull3" in o:
        twigs = put_skull(add, vine, o, head, gape, number, glow)
    else:
        put_head(add, o, head, gape, number)

    # ---- Four vine tongues ----
    if "skull3" in o and (biting or rig):
        # Four separate vines, two orange and two green, each with its own
        # way out of the mouth.
        long = o["skull3"]["long"]
        for i, (x, y, side_, rise_, far) in enumerate(((-.24, -.20, -.95, 1.45, 2.05), (.24, -.24, .95, .75, 2.35), (-.16, -.42, -.70, .05, 2.45), (.16, -.46, .80, -.60, 2.10))):
            path_ = [(x * .6, y, -.25), (x, y - .22, -long * .45), (x * 1.25, y - .34, -long * .85)]
            for t in (.25, .5, .75, 1):
                sway = .13 * math.sin(t * 7.5)
                path_.append((x * 1.25 + side_ * t ** 1.3, y - .34 + rise_ * t ** 1.4 + sway, -long * (.85 + (far - .85) * t)))
            path_ = [(head @ np.r_[np.array(p, float), 1])[:3] for p in path_]
            use("chain", f"Tongue{i + 1}_", curve(path_, 200)[0], 10, share=True)
            mid = vine(path_, [(0, .10 * size), (.5, .088 * size), (.8, .068 * size), (.93, .078 * size), (1, .012)], ("budlid", "petal")[i % 2], line=.016, sections=9, count=120)
            for k in range(4 if "bare" not in o else 0):
                j = 110 - k * 6
                t = unit(mid[j + 1] - mid[j - 1])
                out = unit(np.cross(t, (math.cos(k * 1.7 + i), math.sin(k * 1.7 + i), .2)))
                m, uv = spike(mid[j] + out * .05, out - t * .5, -t, .24, .045)
                add("Plant", m, "tooth", np.c_[uv[:, 1], uv[:, 0]], line=.009, angle=80)
    for i, (x, y) in enumerate(() if "skull3" in o else ((-.20, .10), (.20, .06), (-.10, -.06), (.12, -.10))):
        if biting:
            far = o.get("skull3", o["head"])["long"] * (1.75, 1.95, 2.10, 1.62)[i]
            aim = np.array(((-.95, .55), (1.05, .30), (-.40, -.45), (.62, -.95))[i])
            path_ = [(x, y - .1, -.30), (x * 1.2, y * 1.2 - .22, -far * .28), (aim[0] * .36, aim[1] * .30 - .24, -far * .52), (aim[0] * .85, aim[1] * .95 - .05, -far * .78), (aim[0] * 1.15, aim[1] * 1.0, -far)]
            keys = [(0, .115), (.4, .092), (.8, .070), (.94, .085), (1, .012)]
        elif gape > 10:
            far = o.get("skull3", o["head"])["long"] * (.95, 1.12, 1.02, 1.20)[i]
            path_ = [(x, y - .1, -.35), (x, -.16, -far * .5), (x * 2, -.30, -far * .85), (x * 2.6, -.62, -far * 1.02)]
            keys = [(0, .10), (.7, .065), (1, .012)]
        else:
            continue
        path_ = [(head @ np.r_[np.array(p, float), 1])[:3] for p in path_]
        mid = vine(path_, [(a, b * size) for a, b in keys], "tongue", line=.016, sections=9, count=70)
        if biting:
            # Hooked thorns at the tip.
            for k in range(4):
                j = 60 - k * 5
                t = unit(mid[j + 1] - mid[j - 1])
                out = unit(np.cross(t, (math.cos(k * 1.7 + i), math.sin(k * 1.7 + i), .2)))
                m, uv = spike(mid[j] + out * .05, out - t * .5, -t, .24, .045)
                add("Plant", m, "tooth", np.c_[uv[:, 1], uv[:, 0]], line=.009, angle=80)

    # ---- The petals, bursting out of the back over the chest ----
    node = o.get("node")
    # On a node: part of the way from the hips to the chest's middle.
    qp = qc0 + (qc1 - qc0) * .16 if not node else qh + ((qc0 + qc1) / 2 - qh) * (node["at"] + .20)
    f, side, up = axes(qp)
    bloom = o.get("bloom") if not flying else None
    back = unit(up + f * (bloom["turn"] if bloom else -.10)) if not flying else UP
    turn = np.eye(4)
    turn[:3, 1], turn[:3, 2] = back, -unit(f - back * (f @ back))
    turn[:3, 0] = np.cross(turn[:3, 1], turn[:3, 2])
    root = at(qp) + back * width(qp) * .55
    turn[:3, 3] = root
    if node:
        # The node: a swollen knot of vines, longer along the back.
        use("rigid", "Bloom", root, (turn[:3, 0], turn[:3, 1], turn[:3, 2]))
        turn[:3, 2] *= node["long"]
        m = trimesh.creation.uv_sphere(radius=1, count=[18, 28])
        m.merge_vertices()
        m.vertices = m.vertices * (node["r"] * .92, node["r"] * .95, node["r"] * .92)
        add("Plant", m, "pot", np.c_[m.vertices[:, 0] + .5, m.vertices[:, 2] + .5], move=turn)
        for k in range(7):
            a = k * .9
            loop = [(np.array([math.sin(b + a) * math.cos(k * .45 - 1.3) , abs(math.sin(k * .45 - 1.3) + .35 * math.cos(b * 2 + a)) , math.cos(b + a) * math.cos(k * .45 - 1.3)])) for b in np.linspace(0, 5.6, 16)]
            loop = [(turn @ np.r_[unit(v) * node["r"] * (1.0 if not bloom or bloom["lift"] > 0 else .80), 1])[:3] for v in loop]
            vine(loop, .085, "petal" if k % 2 else "pot", line=.014, sections=8, count=50)
        # Everything grows from its top.
        root = root + back * node["r"] * .78
    if bloom:
        # On a short stem of its own, or down on the spine.
        if bloom["lift"] > 0:
            stalk([root - back * .9, root + back * bloom["lift"]], [(0, node["r"] * .95), (.6, node["r"] * .62), (1, node["r"] * .55)], -f)
        turn[:3, 3] += back * bloom["lift"]
        root = root + back * bloom["lift"]
    petal_points = []
    for i, (angle, long, half, lean, yellow) in enumerate(o["petals"]):
        high = .05 + .06 * (i % 3) if not bloom else .18 + .05 * (i % 2)
        if lean is STAND:
            long, half = long * 1.18, half * 1.12
        droop = lean in (LIMP, DROOP)
        if flying:
            # Stretched out to the sides like wings, one behind the other.
            s = 1 if angle > 0 or (angle == 0) else -1
            order = sorted((p[0] for p in o["petals"] if (p[0] >= 0) == (s > 0)), key=abs)
            k = order.index(angle) / max(len(order) - 1, 1)
            angle = s * (62 + 84 * k)
            long, half, lean = long * (2.0 - .6 * k), half * 1.25, [(a, b - 9 * k + 5 * (i % 2)) for a, b in WING]
        elif biting:
            lean = [(a, b + (14 if droop else 5) * a) for a, b in lean]
        if rig:
            rig.petal(i, turn, angle, long, lean, high, node["r"] * .80 * bloom["ring"].get(id(o["petals"][i][3]), 1), node["long"])
        m, uv, first = sheet(H.skirt(angle, long, half, lean, high, .20 if not node else node["r"] * (.80 if lean is not STAND else .62) * (1 if not bloom else bloom.get("ring", {id(HEART): .86}).get(id(o["petals"][i][3]), 1)), ragged=o.get("ragged")), .036)
        x = np.clip(uv[:, 1] * .5 + .5, .02, .98) * .5
        out = first > .5
        nrm = np.asarray(m.vertex_normals)[(uv[:, 0] < .3) & (uv[:, 0] > .1) & (np.abs(uv[:, 1]) < .5) & out]
        if nrm[:, 1].mean() < 0:
            out = ~out
        petal_points.append(trimesh.transform_points(m.vertices, turn))
        add("Plant", m, "leg" if yellow else "bud", np.c_[np.where(out, x, .5 + x), uv[:, 0]], angle=55, move=turn)
    # The torn bark they came through.
    for a in range(9 if not node else 0):
        b = a * .698
        go = turn[:3, 0] * math.sin(b) + turn[:3, 2] * math.cos(b)
        m, uv = spike(root + go * width(qp) * .75 - back * .10, go * .7 + back, go, .55 + .2 * (a % 2), .13)
        add("Plant", m, "pot", uv, line=.014, angle=80)

    # ---- Four tentacles with small mouths, and four plain vines ----
    ground = 2.0
    scale = o["trap"] / .64
    top = root[1]
    rise = (3.7, 3.0)
    lines = []
    for i in range(4):
        s = 1 if i % 2 else -1
        lifted = i < 2
        if flying:
            tip = root + np.array([s * (1.0 if lifted else 1.9), (2.0, 1.55, .75, .35)[i], (6.0, 5.2, 5.6, 6.4)[i]])
            path_ = [root + (s * .1, 0, 0), root + np.array([s * .35, .9, .3]), root + np.array([s * .8, 1.5 - .5 * (i > 1), 1.9]), root + (tip - root) * .68 + (0, .25, 0), tip]
            look = unit(np.array([s * .25, .10, 1.0]))
        elif lifted:
            # Rising in an S: one back over the hips, one ahead.
            ahead_ = (1.7, -1.7)[i]
            tip = root + np.array([s * (1.5, 1.9)[i], rise[i] + (.5 if biting else 0), ahead_])
            path_ = [root + (s * .1, 0, 0), root + np.array([s * .30, 1.0, -.1 * ahead_]), root + np.array([s * .55, 1.75, .40 * ahead_]), tip + (s * .10, -1.15, .10 * ahead_), tip]
            look = unit(np.array([s * .35, .30, -1.0]))
        else:
            # Over the side of the chest, then hanging clear of the ground.
            out = r["wide"] + .60 + (.15 if i == 2 else .35)
            z = root[2] + (.95 if i == 2 else -1.15)
            low = ground + (.35 if i == 2 else 0) + scale * .1
            path_ = [root + (s * .1, 0, 0), root + np.array([s * out * .60, .30, (z - root[2]) * .35]), np.array([s * out, top - 1.0, root[2] + (z - root[2]) * .55]),
                     np.array([s * (out + .10), (top + low) / 2 + .1, z - .55]), np.array([s * (out + .05), low + .85, z + .55]), np.array([s * out, low + .10, z + .45]), np.array([s * out, low, z - .15])]
            look = unit(np.array([s * .15, -.45, -1.0]))
            if node:
                # Up from the node, over the petals and down outside them.
                far = 2.75
                path_ = [root, root + np.array([s * .35, .62, 0]), root + np.array([s * 1.25, 1.05, (z - root[2]) * .12]), root + np.array([s * 2.25, .55, (z - root[2]) * .3]),
                         np.array([s * far, top - 1.6, root[2] + (z - root[2]) * .5]), np.array([s * (far - .25), (top + low) / 2 - .1, z - .45]), np.array([s * (far - .45), low + .85, z + .50]),
                         np.array([s * (far - .55), low + .10, z + .42]), np.array([s * (far - .55), low, z - .15])]
            tip = path_[-1]
        if o.get("forward") and not flying:
            # All four hunt ahead: two over the head and two under it.
            reach = -.5 if biting else 0
            if lifted:
                tip = root + np.array([s * (2.15, 1.85)[i], (2.25, 1.75)[i], (-3.3, -3.9)[i] + reach])
                path_ = [root, root + np.array([s * .28, .75, .05]), root + np.array([s * 1.05, 1.75, -.55])] if not bloom else [root, root + back * 1.0 + side * s * .16 + f * .12, root + back * 1.95 + side * s * .55 + f * .35]
                path_ += [ root + np.array([s * 1.95, 2.25 - .3 * i, -1.8]), tip + (s * .05, -.18, 1.0), tip]
                look = unit(np.array([-s * .12, -.10, -1.0]))
            else:
                z = root[2]
                tip = np.array([s * (2.0, 1.75)[i - 2], (1.75, 2.05)[i - 2], z - (3.6, 4.3)[i - 2] + reach])
                path_ = [root, root + np.array([s * .35, .62, 0]), root + np.array([s * 1.25, 1.05, -.05]), root + np.array([s * 2.25, .55, -.15]),
                         np.array([s * 2.75, top - 1.6, z - .30]), np.array([s * 2.70, tip[1] + 1.0, z - .75]), np.array([s * 2.45, tip[1] - .10, z - 1.75]), tip + (s * .10, -.10, .9), tip]
                look = unit(np.array([-s * .10, .06, -1.0]))
                if "cage" in o:
                    # Like hands: down beside the ribs, the mouths just past them.
                    chest = at(qc1)
                    side_, up_, far_ = o.get("hands", ((1.75, -1.35, -.55), (1.60, -1.05, -.95)))[i - 2]
                    tip = chest + np.array([s * side_, up_, far_ + reach])
                    path_ = [root, root + back * 1.0 + side * s * .22, root + back * 2.05 + side * s * .75, root + back * 2.05 + side * s * 1.9 + f * .1, root + back * 1.35 + side * s * 2.95 + f * .3,
                             root + back * .1 + side * s * 3.15 + f * .5, (root + tip) / 2 + np.array([s * 2.05, -.55, .75]), tip + (s * .95, -.12, 1.95), tip + (s * .42, -.22, .95), tip]
        lines.append((path_, i))
        t = (.140 if lifted or flying else .112) * scale ** .8
        keys = [(0, t * 1.5), (.2, t * 1.1), (.6, t * .85), (1, t)]
        ends = [*path_[:-1], tip - look * .50, tip - look * .25]
        use("chain", f"Arm{i + 1}_", curve(ends, 200)[0], 12, share=True)
        stalk([*path_, tip + look * .05] if "cup" not in o else ends, keys, UP if not lifted else (0, .2, -1), sections=12, count=70)
        if "skull3" not in o:
            vine(ringed(path_, keys, keys, (1, .2, .1), .05, .85, 5, .038), .038, "pot", line=.014, sections=7, thorns=(lambda p, c=curve(path_, 60)[0]: c[np.argmin(np.linalg.norm(c - p, axis=1))]) if o.get("thorns") else None)
        if "cup" in o:
            # The vine flares into a cup that holds the mouth's hinge.
            k = o["trap"] * 1.5
            place = P.facing(look, at=tip + look * .14, size=1, roll=-14 * s)
            use("rigid", f"Hand{i + 1}", place[:3, 3], place[:3, :3].T)
            rows, sides = (12, 20) if not rig else (6, 10)
            v = np.linspace(0, 1, rows)[:, None]
            b = np.linspace(0, 2 * math.pi, sides, endpoint=False)[None]
            w, h = t * 1.04 + (k * .50 - t) * v ** 2.4, t * 1.04 + (k * .25 - t) * v ** 1.8
            P_ = np.stack([w * np.cos(b), h * np.sin(b), .62 * k - (.62 * k + .02 * k) * v + 0 * b], -1).reshape(-1, 3)
            faces = [[r_ * sides + c_, r_ * sides + (c_ + 1) % sides, (r_ + 1) * sides + (c_ + 1) % sides, (r_ + 1) * sides + c_] for r_ in range(rows - 1) for c_ in range(sides)]
            faces = [f_ for a_, b_, c_, d_ in faces for f_ in ((a_, b_, c_), (a_, c_, d_))]
            last, n_ = (rows - 1) * sides, len(P_)
            P_ = np.vstack([P_, P_[last:].mean(0) - (0, 0, .03 * k)])
            faces += [(last + c_, last + (c_ + 1) % sides, n_) for c_ in range(sides)]
            m = trimesh.Trimesh(P_, faces, process=False)
            if (m.face_normals * (m.triangles_center * (1, 1, 0))).sum(1).mean() < 0:
                m.invert()
            share_ = np.r_[np.repeat(np.linspace(0, 1, rows), sides), 1]
            add("Plant", m, "neck", np.c_[share_, np.clip(.5 + .5 * m.vertex_normals[:, 1], 0, 1)], line=.016, angle=80, move=place)
        if rig:
            rig.hand(i + 1, o)
            continue
        P.hand(add, dict(hand="trap", hand_size=o["trap"], held="back"), tip + look * .14, look, (30, 16, 10, 24)[i] if not flying else 8, s)
    for i in range(4):
        s = 1 if i % 2 else -1
        a = rad((38, -52, 118, -142)[i])
        go = np.array([math.sin(a), 0, -math.cos(a)])
        long = (3.0, 2.6, 2.9, 3.3)[i]
        if flying:
            go = unit(np.array([math.sin(a) * .5, 0, 1.0]))
            path_ = [root + go * .1, root + go * .8 + UP * .8, root + go * 2.4 + UP * (1.1 + .2 * i), root + go * 4.0 + UP * (.6 + .25 * i), root + go * 5.2 + UP * (1.0 + .2 * i)]
        else:
            over = np.array([go[2], 0, -go[0]]) * s
            path_ = [root + go * .1, root + go * .55 + UP * .9, root + go * 1.0 * long * .4 + UP * long * .62 + over * .35, root + go * long * .75 + UP * long * .78 - over * .25,
                     root + go * long * 1.02 + UP * long * .58 + over * .1, root + go * long * 1.12 + UP * long * .74 + over * .35, root + go * long * .98 + UP * long * .84 + over * .30]
        if "skull3" in o and not flying:
            # Each on its own, fanned out over the back.
            a = rad(((72, -72, 158, -142) if not bloom else (28, -78, 164, -118))[i])
            go = np.array([math.sin(a), 0, -math.cos(a)])
            over = np.array([go[2], 0, -go[0]])
            tall = o.get("vines", (3.3, 3.7, 4.2, 3.5))[i]
            path_ = [root + go * out + UP * tall * high + over * side_ for out, high, side_ in ((0, 0, 0), (.30, .22, 0), (.75, .46, .16), (1.35, .66, -.16), (1.95, .86, .14), (2.65, 1, -.05))]
            if bloom:
                # Straight up out of the bloom first, then apart.
                path_ = [root, root + back * 1.0 + go * .22, root + back * 1.9 + go * .5] + [root + back * 1.0 + go * out + UP * tall * high + over * side_ for out, high, side_ in ((1.0, .42, .10), (1.7, .62, -.14), (2.5, .82, .14), (3.5, .95, -.05))]
        elif node and not flying:
            path_[1:2] = [root + go * .22 + UP * .60, root + go * .60 + UP * 1.15]
        lines.append((path_, 4 + i))
        use("chain", f"Vine{i + 1}_", curve(path_, 200)[0], 9, share=True)
        vine(path_, [(0, .15 * scale), (.3, .10 * scale), (.7, .065 * scale), (1, .012)], ("eye" if "vines" in o else "budlid") if "skull3" in o and i % 2 else "petal", sections=9, count=80, thorns=(lambda p, c=curve(path_, 60)[0]: c[np.argmin(np.linalg.norm(c - p, axis=1))]) if o.get("thorns") else None)

    # ---- Leaf spines along the tail, smaller towards its tip ----
    if node:
        # In one row from the tail's tip to the petals, then from the petals
        # to the back of the head.
        clear = node["r"] * node["long"] * .75 / np.linalg.norm(np.diff(line, axis=0), axis=1).sum()
        row = [(q, float(np.interp(q / qh, [0, .25, .8, 1.3], [.34, .62, 1.0, .92]))) for q in np.linspace(qp - clear, .02, o["spines"] + 3)]
        row += [(q, big) for q, big in zip(np.linspace(qp + clear * 1.1, .985, o["fins"] + 2), np.linspace(.82, .50, o["fins"] + 2))]
    else:
        row = [(q, float(np.interp(q / qh, [0, .25, .7, 1.1], [.34, .62, 1.0, .88]))) for q in np.linspace(qh + .035, .02, o["spines"])]

    def fin(base, fwd, rise_, side_, big, i):
        long, w = o["spine_long"] * big, o["spine_wide"] * big ** .8
        lean = side_ * .06 * (-1) ** i * long
        points = [base, base + rise_ * .34 * long - fwd * .12 * long, base + rise_ * .68 * long - fwd * .38 * long + lean * .5, base + rise_ * .92 * long - fwd * .74 * long + lean]
        m, share_, across = along(points, [(0, w * .55), (.35, w), (.72, w * .58), (1, .01)], [(0, .06), (1, .014)], -fwd, .10)
        add("Plant", m, "leaf", np.c_[share_, across * .5 + .5], line=.018)

    for i, (q, big) in enumerate(row):
        fwd, side_, rise_ = axes(q)
        use("rigid", f"Fin{i + 1}", round_body(q, 0, .80), (side_, rise_, -fwd), share=q)
        fin(round_body(q, 0, .80), fwd, rise_, side_, big, i)
    if node and "skull3" not in o:
        # Two more on the head itself, between and behind the eyes.
        h = head[:3, :3] / size
        for i, (z, big) in enumerate(((-.05, .46), (-.42, .38))):
            fin((head @ (0, o["head"]["tall"] * .80, z, 1))[:3], h @ FRONT, h @ UP, h @ np.array([1.0, 0, 0]), big, i)

    # ---- Hips and legs ----
    g = o["leg"]
    fat = g ** .75
    thigh_, paw = o.get("thigh", 1), o.get("foot", 1)
    hug_thorn = o.get("thorns")

    def leg(s, joints, foot, hang):
        """Three trunks from the hip to a joint that bends backwards, then to
        the foot, tied with crossing vines, and toes like roots."""
        mid, _ = curve([*joints, foot + (UP * .26 * fat if hang == 0 else 0)], 60)
        t = np.gradient(mid, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        x = np.array([1.0, 0, 0]) - t * t[:, :1]
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        z = np.cross(x, t)
        q = np.linspace(0, 1, 60)
        name = "R" if s > 0 else "L"
        use("chain", "Leg" + name, mid, 10, joint=joints[-2], foot=foot)
        # A thigh, a thin knot at the joint, a calf, and a thin ankle.
        w = np.interp(q, [0, .16, .36, .50, .56, .68, .90, 1], np.array([.33, .37, .26, .175, .195, .185, .125, .18]) * np.array([thigh_, thigh_, 1 + (thigh_ - 1) * .9, 1.06, 1.06, 1.06, paw ** .6, paw ** .8]) ** (thigh_ != 1)) * g
        apart = w * np.interp(q, [0, .1, .3, .5, .56, .7, .93, 1], [.6, 1.1, 1.15, .75, .85, 1.1, .75, .3])
        nearest = lambda p: mid[np.argmin(np.linalg.norm(mid - p, axis=1))]
        for k in range(3):
            a = 2 * math.pi * k / 3 + math.pi / 2 + .9 * q * s
            strand = mid + x * (np.cos(a) * apart)[:, None] + z * (np.sin(a) * apart)[:, None]
            vine(strand, [(c, float(np.interp(c, q, w)) * (1, .92, .85)[k]) for c in np.linspace(0, 1, 14)], "pot", sections=10, count=60, thorns=nearest if hug_thorn and k == 0 else None)
        # Vines that cross over each other down the thigh and the shin.
        hug = [(c, float(np.interp(c, q, w * .95 + apart * .82))) for c in np.linspace(0, 1, 20)]
        for start, turns, s0, s1, thin in ((0, 2.4, 0, .47, .085), (3.1, 2.4, 0, .47, .075), (1.2, -2.4, .02, .47, .085), (0, 1.6, .56, .90, .060), (1.5, -1.6, .56, .90, .060)):
            vine(ringed(mid, hug, hug, (1, 0, 0), s0, s1, turns, thin * fat, start=start), thin * fat, "petal", sections=8, line=.016)
        use("foot", name, foot)
        down = rotation_matrix(rad(-hang), (1, 0, 0))[:3, :3]
        for angle, long in ((-52, .95), (-18, 1.25), (14, 1.35), (46, 1.05), (172, .90)):
            a = rad(angle * s)
            go = np.array([math.sin(a), 0, -math.cos(a)])
            over = np.array([go[2], 0, -go[0]])
            long = long * 1.25 * o["toes"] * g ** .5 * paw ** .6
            b = .13 * (1 if angle % 4 else -1)
            toe = [UP * .34 * fat - go * .05, go * .26 * long + UP * .36 * fat, go * .55 * long + over * b + UP * .20 * fat, go * .80 * long + over * b * .6 + UP * .07, go * long + UP * .03]
            place = lambda pts_: [foot + down @ np.array(v, float) for v in pts_]
            vine(place(toe), [(0, .20 * fat * paw), (.35, .155 * fat * paw), (.7, .095 * fat * paw), (1, .012)], "pot", sections=9)
            root_ = curve(toe, 20)[0]
            for j, sign, far in ((9, 1, .44), (13, -1, .30)):
                split = unit(go + over * .8 * sign)
                p = root_[j]
                vine(place([p, p + split * .5 * far * long - UP * .02, (p + split * far * long) * (1, 0, 1) + UP * .03]), [(0, .070 * fat * paw), (1, .010)], "pot", sections=7, line=.014)

    f, side, up = axes(qh)
    if "pelvis" in o:
        # A bowl between the legs, so nobody sees up inside: a heart of dark
        # wood, trunks slung from hip to hip, one from the tail to the waist
        # under them, and green vines across.
        use("rigid", "Pot", at(qh), (side, up, -f))
        deep, half = o["pelvis"], width(qh) * .72 + .42 * g * o["hips"] * thigh_ ** .5
        base = at(qh)
        m = trimesh.creation.uv_sphere(radius=1, count=[16, 24])
        m.merge_vertices()
        x, y, z = m.vertices.T
        m.vertices = base + np.c_[x * half * .78, y * deep * .60 - deep * .32, z * .72]
        add("Plant", m, "pot", np.c_[np.arctan2(x, z) / 6.28 * 3 % 1, np.clip(y * .5 + .5, 0, 1)], line=0)
        for z, down, r_ in ((-.74, .62, .13), (-.44, .88, .17), (-.10, 1.0, .18), (.26, .96, .18), (.56, .72, .15)):
            sling = [base + (s * half * out, -deep * down * low, z * (1 - .25 * low)) for s, out, low in ((1, 1.0, .05), (1, .80, .50), (1, .42, .90), (1, 0, 1.0), (-1, .42, .90), (-1, .80, .50), (-1, 1.0, .05))]
            vine(sling, [(0, r_ * .8), (.5, r_), (1, r_ * .8)], "pot", sections=9, count=44)
        keel = [at(qh - .10) - UP * .15, base + (0, -deep * .62, .92), base + (0, -deep * 1.04, .30), base + (0, -deep * 1.0, -.30), base + (0, -deep * .55, -.95), at(qh + .11) - UP * .10]
        vine(keel, [(0, .10), (.3, .20), (.7, .20), (1, .10)], "pot", sections=10, count=50)
        for s in (1, -1):
            for z0, z1, low in ((.80, -.62, .98), (.30, -.85, .82), (.86, .10, .70)):
                lace = [base + (s * half * .95, -.20, z0 * .8), base + (s * half * .60, -deep * low * .72, z0), base + (0, -deep * low - .16, (z0 + z1) / 2), base + (-s * half * .60, -deep * low * .72, z1), base + (-s * half * .95, -.20, z1 * .8)]
                vine(lace, .075, "petal", line=.014, sections=7, count=40)
        # Roots hang from it, longest in the middle.
        for x, z, long, r_ in ((.02, -.30, 1.75, .13), (-.22, .02, 1.55, .12), (.24, -.08, 1.45, .12), (-.42, -.34, 1.20, .10), (.44, -.40, 1.25, .10), (.12, .34, 1.30, .11), (-.12, -.62, 1.45, .11), (.26, -.66, 1.15, .09), (-.58, .10, .95, .09), (.60, .05, .90, .09)):
            top = base + (x, -deep * (1.02 - .45 * abs(x)), z)
            hang = [top + UP * .30, top - UP * long * .30 + (x * .10, 0, .05), top - UP * long * .68 + (-x * .25, 0, -.07), top - UP * long + (x * .10, 0, .04)]
            vine(hang, [(0, r_), (.5, r_ * .75), (1, .012)], "petal" if z in (-.62, -.40, .02) else "pot", line=.014, sections=7)
    for s in (1, -1):
        spread = width(qh) * .72 + .42 * g * o["hips"] * thigh_ ** .5
        hip = at(qh) + np.array([s * spread, -.10, 0])
        # The hip bone: a crest of wood that flares over the joint.
        use("rigid", "Pot", at(qh), (side, up, -f))
        loop = o.get("hip_loop", 1)
        loop_up = .16 + .10 * (loop - 1)
        crest = []
        for a in np.radians(np.linspace(-65, 205, 12)):
            crest.append(at(qh) + np.array([s * (spread * 1.0 + .20 * fat - .32 * spread * abs(math.cos(a)) ** 2), loop_up + .62 * fat * loop * math.sin(a), -.78 * fat * loop ** .55 * math.cos(a)]))
        vine([at(qh + .05) + (s * width(qh) * .4, .05, 0), *crest, at(qh - .05) + (s * width(qh) * .4, .05, 0)], [(0, .09 * fat), (.3, .165 * fat), (.7, .165 * fat), (1, .09 * fat)], "budlid" if r["cell"] == "budlid" else "pot", sections=10, count=60)
        m = trimesh.creation.uv_sphere(radius=.40 * fat, count=[14, 20])
        m.merge_vertices()
        m.vertices = m.vertices + hip
        add("Plant", m, "pot", np.c_[m.vertices[:, 1] % 1, np.clip((m.vertices[:, 2] - hip[2]) + .5, 0, 1)])
        y, z = hip[1], hip[2]
        wide = s * (spread + .16)
        bend = o["bend"]
        if flying:
            low = .30 if s > 0 else 0
            knee = np.array([wide * 1.1, y - 1.1 - low, z + 2.3])
            foot = np.array([wide * 1.05, y - 1.9 - low * 2, z + 5.4])
            leg(s, [hip, np.array([wide, y - .75 - low * .4, z + .7]), knee, (knee + foot) / 2 + (0, -.05, 0)], foot, 105)
            continue
        step = (-1.0 if s > 0 else 1.05) if not walking else (-1.75 if s > 0 else 1.7)
        foot = np.array([wide * 1.42, 0, z - .10 + step])
        # Thigh forward and down, the joint pointing back, the shin forward.
        joint = np.array([wide * 1.30, y * .47, z + .35 + step * .42 + bend * .62])
        thigh = hip + (joint - hip) * .45 + np.array([s * .10, 0, -.42 * bend])
        shin = joint + (foot - joint) * .50 + np.array([0, 0, .16 * bend])
        leg(s, [hip, thigh, joint + (thigh - joint) * .22 + (0, 0, .10), joint - UP * .10, shin], foot, 0)
    if rig:
        return rig.finish(path, dict(glow=glow, shares=dict(hip=qh, chestFrom=qc0, chestTo=qc1, bloom=qp)))
    # How far each tentacle's middle keeps from the petals, past its root.
    from scipy.spatial import cKDTree
    tree = cKDTree(np.vstack(petal_points))
    clear = {}
    for path_, i in lines:
        p = curve(path_, 120)[0]
        clear[i] = round(float(tree.query(p[np.linalg.norm(p - root, axis=1) > .7])[0].min()), 2)
    if "skull3" in o:
        clear["branches"] = round(float(tree.query(twigs)[0].min()), 2)
    return M.export(path, dict(clear=clear, glow=glow))


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for number in [int(n) for n in os.environ.get("ONLY", "1234")]:
        for pose in os.environ.get("POSES", "shut,bite,walk,fly").split(","):
            info = build(number, pose, f"{out}/option{number}-{pose}.glb")
            print(number, pose, info["triangles"], "tentacles clear of petals:", info["clear"], flush=True)
