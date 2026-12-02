"""One section of the Forest palisade: a row of sharpened log posts.

The game repeats this section along the Forest's left and bottom edges
(build 19, Wylie's reference: ref-sharp-posts.png). Logs stand side by
side along X, centred on x = 0, with their feet at y = 0. Heights and
thickness vary a little so the repeated row doesn't look stamped.

Parts:
  Logs     the bark (one part)
  Tips     the pale cut wood of each sharpened point
  Outline  black cartoon outline round both

Run: python3 scripts/models/build_palisade.py models/palisade/Palisade.glb
"""
import math
import random
import sys

import numpy as np

import creature_kit as kit

SECTION_LENGTH = 20       # studs along X
LOGS = 10                 # logs per section
LOG_RADIUS = (0.85, 1.05) # studs
LOG_HEIGHT = (9.0, 11.0)  # to the start of the point
TIP_HEIGHT = 1.8          # length of the sharpened point
LEAN = 2.5                # degrees, most a log leans
OUTLINE = 0.08

BARK = (104, 70, 44, 255)
CUT = (196, 156, 104, 255)
BLACK = (0, 0, 0, 255)


def log(x, radius, height, lean_x, lean_z):
    """A round log with a sharpened point: bark up to `height`, then a cut
    cone (the pale point)."""
    sections = 10
    bark = kit.lathe([(0, 0), (radius, 0), (radius * 0.97, height * 0.5), (radius, height),
                      (0, height)], sections=sections)
    tip = kit.lathe([(0, height), (radius, height), (0.08, height + TIP_HEIGHT),
                     (0, height + TIP_HEIGHT)], sections=sections)
    for m in (bark, tip):
        m.apply_transform(kit.trimesh.transformations.rotation_matrix(math.radians(lean_x), (0, 0, 1)))
        m.apply_transform(kit.trimesh.transformations.rotation_matrix(math.radians(lean_z), (1, 0, 0)))
        m.apply_translation((x, 0, 0))
    return bark, tip


def build(seed=19):
    random.seed(seed)
    spacing = SECTION_LENGTH / LOGS
    barks, tips = [], []
    for i in range(LOGS):
        x = -SECTION_LENGTH / 2 + spacing * (i + 0.5)
        radius = random.uniform(*LOG_RADIUS)
        height = random.uniform(*LOG_HEIGHT)
        bark, tip = log(x, radius, height, random.uniform(-LEAN, LEAN), random.uniform(-LEAN, LEAN))
        barks.append(bark)
        tips.append(tip)
    logs = kit.trimesh.util.concatenate(barks)
    points = kit.trimesh.util.concatenate(tips)
    outline = kit.trimesh.util.concatenate(
        [kit.outline_shell(m, OUTLINE) for m in barks + tips])
    parts = {"Logs": logs, "Tips": points, "Outline": outline}
    colours = {"Logs": BARK, "Tips": CUT, "Outline": BLACK}
    extras = {"sectionLength": SECTION_LENGTH, "logs": LOGS,
              "motionView": {"azimuth": 0, "elevation": 8}}
    return parts, colours, extras


if __name__ == "__main__":
    parts, colours, extras = build()
    info = kit.export(sys.argv[1], parts, colours, extras)
    print("size", info["size"], "triangles", info["triangles"])
    for name, p in info["parts"].items():
        print(f"  {name}: {p['triangles']} triangles")
