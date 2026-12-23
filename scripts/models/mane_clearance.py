"""Measures how far Bushipaptor's tentacles and small mouths stay from its
mane and main head as it moves (Wylie: minimize clipping through the mane).

Usage (from the repo root):
  python3 scripts/models/mane_clearance.py show|walk|idle
Skins models/plants/Bushipaptor.glb with the frames of
scripts/models/preview/bushipaptor-frames.luau. For each tentacle it prints
the smallest gap to each petal and to the head, and when; less than 0 is
clipping. Exits with an error if anything goes into the mane.
"""
import json
import subprocess
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree

import build_bushipaptor as D

FPS = 25
info = json.load(open("models/plants/Bushipaptor.json"))
out = subprocess.run(["lune", "run", "scripts/models/preview/bushipaptor-frames.luau", sys.argv[1], str(FPS)], stdout=subprocess.PIPE, check=True).stdout
frames = json.loads(out)["frames"]
D.S.tooth = D.L4.light_tooth
model, _ = D.build()
names = [n for n, _ in model.bones]
inverse = np.stack([np.linalg.inv(m) for _, m in model.bones])


def points(mesh, owner=None, step=.07):
    """Places all over a mesh, with their bones; only those that follow
    bones named like `owner`, if given."""
    P, J, W = [], [], []
    for v, _, f, _, j, w in model.meshes[mesh]:
        if owner and not names[int(j[0, 0])].startswith(owner):
            continue
        area = trimesh.Trimesh(v, f, process=False).area
        n = max(int(area / step ** 2), 20)
        _, tri, bary = sample(v, f, n)
        corner = f[tri]
        P.append((v[corner] * bary[..., None]).sum(1))
        # The nearest corner's bones: near enough at this spacing.
        near = corner[np.arange(n), bary.argmax(1)]
        P[-1] = v[near]
        J.append(j[near])
        W.append(w[near])
    P, J, W = np.vstack(P), np.vstack(J), np.vstack(W)
    _, one = np.unique(np.round(P, 3), axis=0, return_index=True)
    return P[one], J[one].astype(int), W[one]


def sample(v, f, n):
    rng = np.random.default_rng(1)
    a = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1)
    tri = rng.choice(len(f), n, p=a / a.sum())
    b = rng.dirichlet((1, 1, 1), n)
    return None, tri, b


def skin(part, pose):
    P, J, W = part
    m = pose[J] @ np.c_[P, np.ones(len(P))][:, None, :, None]
    return (m[..., 0] * W[..., None]).sum(1)[:, :3]


petals = {f"petal {k + 1} (way {p['way']})": points("Mane", f"Mane{k + 1}_") for k, p in enumerate(D.MANE)}
others = {**petals, "head": points("Skull")}
hands = {k: points("Hands", f"Trap{k}") for k in range(1, 5)}
wings = {n: points("Plant", f"Wing{n}") for n in "RL"}
VINE = model.bone_at
radius = np.interp(np.linspace(0, 1, 60), [0, .2, .6, .9, 1], np.array([1.5, 1.12, .86, .78, .95]) * D.O["thin"]) + .035
least = {}


def note(key, gap, t, where=""):
    if gap < least.get(key, (9, 0, ""))[0]:
        least[key] = (gap, t, where)


for frame in frames:
    rest = np.stack([np.array(frame["bones"][n]).reshape(4, 4).T for n in names])
    pose = rest @ inverse
    shape = {n: skin(p, pose) for n, p in others.items()}
    lines, tips = {}, {}
    for k in range(1, 5):
        chain = np.stack([rest[VINE[f"Vine{k}_{i + 1}"]][:3, 3] for i in range(D.VINE_N)])
        q = np.linspace(0, D.VINE_N - 1, 60)
        lines[k] = np.stack([np.interp(q, np.arange(D.VINE_N), chain[:, c]) for c in range(3)], 1)
        tips[k] = cKDTree(skin(hands[k], pose))
        tree = cKDTree(lines[k])
        for n, p in shape.items():
            far, i = tree.query(p)
            m = int((far - radius[i]).argmin())
            note((f"tentacle {k}", n), float(far[m] - radius[i[m]]), frame["t"], f", {i[m] / 59:.2f} along it")
            note((f"mouth {k}", n), float(tips[k].query(p)[0].min()), frame["t"])
    for a in range(1, 5):
        for b in range(a + 1, 5):
            far = np.linalg.norm(lines[a][:, None] - lines[b][None], axis=2) - radius[:, None] - radius[None]
            note((f"tentacle {a}", f"tentacle {b}"), float(far.min()), frame["t"])
        for b in range(1, 5):
            if a != b:
                far, i = tips[a].query(lines[b])
                note((f"mouth {a}", f"tentacle {b}"), float((far - radius).min()), frame["t"])
    for n, w in wings.items():
        w = skin(w, pose)
        for m in petals:
            note((f"arm {n}", m), float(cKDTree(shape[m]).query(w)[0].min()), frame["t"])
bad = 0
for (a, b), (gap, t, where) in sorted(least.items(), key=lambda x: x[1][0]):
    if gap < .12:
        print(f"{gap:6.2f}  {a} / {b} at {t:.2f} s{where}")
    bad += gap < 0 and "petal" in b
print("mane is clear" if not bad else f"{bad} pairs clip the mane")
sys.exit(bad > 0)
