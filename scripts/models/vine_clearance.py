"""How far the Deciduodocus's vines keep out of its trunk while they wind on,
in the game's own model and motion.

Usage (from the repo root): python3 scripts/models/vine_clearance.py [CACHE_DIR]
LUNE says where lune is. Prints, for each vine, the least that the middle of
any ring of it is outside the wood, in its own thicknesses (under 0: inside).
"""
import json
import os
import struct
import subprocess
import sys

import numpy as np

import build_deciduodocus as B
import tree_change as C
import tree_options as T

PATH = "models/plants/Deciduodocus.glb"


def mesh(name):
    data = open(PATH, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    info, blob = json.loads(data[20:20 + n]), data[28 + n:]
    at = next(m for m in info["meshes"] if m["name"] == name)["primitives"][0]["attributes"]

    def read(key, kind, wide):
        a = info["accessors"][at[key]]
        return np.frombuffer(blob, kind, a["count"] * wide, info["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, wide)
    names = [info["nodes"][j]["name"].removeprefix("Bone") for j in info["skins"][0]["joints"]]
    return read("POSITION", np.float32, 3), read("JOINTS_0", np.uint16, 4), read("WEIGHTS_0", np.float32, 4), names


def main(cache=None):
    made = []
    T.Model = lambda atlas: made.append(B.Taker(atlas)) or made[0]
    T.mark = lambda *a, **k: made[0].mark(*a, **k)
    if cache:
        T.blob = C.remembered(T.blob, cache)
    B.lighten()
    T.build(B.NUMBER, None)
    field = made[0].trunk["field"]
    v, j, w, names = mesh("Vines")
    rest = json.load(open(PATH.replace(".glb", ".json")))
    home = np.array([rest["rest"].get(n, (0, 0, 0)) for n in names])
    times = np.arange(6.9, 13.4, .1)
    out = subprocess.run([os.environ.get("LUNE", "lune"), "run", "scripts/models/preview/deciduodocus-frames.luau", "change", ",".join(f"{t:.2f}" for t in times)], capture_output=True, text=True, check=True)
    number = np.array([[int(x) for x in n[4:].split("_")] if n.startswith("Vine") else [0, 0] for n in names])
    which = number[j[np.arange(len(j)), w.argmax(1)], 0]
    share = ((number[j, 1] - 1) * w).sum(1) / (B.VINE_BONES - 1)
    worst = {}
    for t, frame in zip(times, json.loads(out.stdout)):
        m = np.array([frame["tree"].get(n, [0] * 3 + [1, 0, 0, 0, 1, 0, 0, 0, 1]) for n in names]).reshape(-1, 4, 3)
        p = sum(w[:, i, None] * (m[j[:, i], 0] + np.einsum("ij,ijk->ik", v - home[j[:, i]], m[j[:, i], 1:])) for i in range(4))
        for n, vine in enumerate(rest["vines"], 1):
            r = np.round(share[which == n], 3)
            mine = p[which == n]
            for s in np.unique(r):
                if .08 < s < .92:
                    d = field(*mine[r == s].mean(0)[:, None])[0] / vine["r"]
                    worst[n] = min(worst.get(n, (99,)), (round(float(d), 2), round(float(t), 1), float(s)))
    for n, (d, t, s) in sorted(worst.items()):
        print(f"vine {n}: its middle stays {d} thicknesses outside the wood (least at {t} s, {s:.0%} along)")


if __name__ == "__main__":
    main(*sys.argv[1:2])
