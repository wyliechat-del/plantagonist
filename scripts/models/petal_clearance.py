"""Measures how far the Snaposaurus Rex's small mouths, their vines and the
four plain vines stay from its petals as it moves.

Usage (from the repo root):
  python3 scripts/models/petal_clearance.py walk|bite|fly|sleep|rest [FPS]
Skins models/plants/Snaposaurus.glb with the frames of
scripts/models/preview/snaposaurus-frames.luau. For each vine and mouth it
prints the smallest gap to a petal and when; less than 0 is clipping. The
first part of each vine is left out, as it grows from the bloom's middle.
Exits with an error if anything goes into the petals.
"""
import json
import struct
import subprocess
import sys

import numpy as np
from scipy.spatial import cKDTree

GLB = "models/plants/Snaposaurus.glb"
FROM = .22  # of a vine's length, from the bloom
KINDS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

raw = open(GLB, "rb").read()
size = struct.unpack("<I", raw[12:16])[0]
gltf, data = json.loads(raw[20:20 + size]), raw[28 + size:]


def read(i):
    a = gltf["accessors"][i]
    view = gltf["bufferViews"][a["bufferView"]]
    at, kind, wide = view.get("byteOffset", 0) + a.get("byteOffset", 0), np.dtype(KINDS[a["componentType"]]), WIDE[a["type"]]
    stride = view.get("byteStride", 0) or kind.itemsize * wide
    rows = np.ndarray((a["count"], wide), kind, data, at, (stride, kind.itemsize))
    return rows / np.iinfo(kind).max if a.get("normalized") else rows.copy()


skin = gltf["skins"][0]
names = [gltf["nodes"][j]["name"].removeprefix("Bone") for j in skin["joints"]]
inverse = read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
rest = np.linalg.inv(inverse)


def points(owner):
    """Corners and middles of the triangles that follow bones named like
    `owner`, with their bones."""
    P, J, W = [], [], []
    for node in gltf["nodes"]:
        if "mesh" not in node or node["name"].endswith("Line"):
            continue
        for part in gltf["meshes"][node["mesh"]]["primitives"]:
            a = part["attributes"]
            p, j, w = read(a["POSITION"]), read(a["JOINTS_0"]).astype(int), read(a["WEIGHTS_0"])
            f = read(part["indices"]).reshape(-1, 3).astype(int)
            mine = np.array([n.startswith(owner) for n in names])[j[np.arange(len(j)), w.argmax(1)]]
            f = f[mine[f].all(1)]
            if len(f):
                used = np.unique(f)
                P += [p[used], p[f].mean(1)]
                J += [j[used], j[f[:, 0]]]
                W += [w[used], w[f[:, 0]]]
    return np.vstack(P), np.vstack(J), np.vstack(W)


def pose(part, bones):
    p, j, w = part
    m = bones[j] @ np.c_[p, np.ones(len(p))][:, None, :, None]
    return (m[..., 0] * w[..., None]).sum(1)[:, :3]


petals = points("Petal")
lines = {}
for kind in ("Arm", "Vine"):
    for k in range(1, 5):
        row = [names.index(n) for n in sorted((n for n in names if n.startswith(f"{kind}{k}_")), key=lambda n: int(n.split("_")[1]))]
        spots = np.linspace(0, len(row) - 1, 60)

        def along(bones, row=row, spots=spots):
            at = bones[row][:, :3, 3]
            return np.stack([np.interp(spots, np.arange(len(row)), at[:, c]) for c in range(3)], 1)

        far, i = cKDTree(along(rest)).query(points(f"{kind}{k}_")[0])
        thick = np.array([np.percentile(far[abs(i - n) < 5], 90) for n in range(60)])
        lines[f"{kind} {k}"] = (along, thick)
mouths = {f"Mouth {k}": points(f"Trap{k}") for k in range(1, 5)}

out = subprocess.run(["lune", "run", "scripts/models/preview/snaposaurus-frames.luau", sys.argv[1], (sys.argv[2:] or ["10"])[0]], stdout=subprocess.PIPE, check=True).stdout
least = {}
for frame in json.loads(out)["frames"]:
    world = np.stack([np.array(frame["bones"].get(n, np.eye(4).ravel())).reshape(4, 4).T for n in names])
    moved = world @ inverse
    tree = cKDTree(pose(petals, moved))
    first = int(60 * FROM)
    for name, (along, thick) in lines.items():
        gap = (tree.query(along(world))[0] - thick)[first:]
        least[name] = min(least.get(name, (9, 0, 0)), (gap.min(), frame["t"], (gap.argmin() + first) / 59))
    for name, part in mouths.items():
        gap = tree.query(pose(part, moved))[0].min()
        least[name] = min(least.get(name, (9, 0, 0)), (gap, frame["t"], 1))
for name, (gap, t, where) in sorted(least.items(), key=lambda x: x[1][0]):
    print(f"{gap:6.2f}  {name} at {t:.2f} s, {where:.2f} along it")
sys.exit(any(g < 0 for g, _, _ in least.values()))
