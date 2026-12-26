"""Lays the level 7 tree (tree_options.py, option 7) out so that it can move,
for the films of its change (preview/tree-film.html): it grows out of the
Snaposaurus Rex, and later turns into light and glitter. Only for films: it has
too many triangles for the game.

Usage (from the repo root):
  python3 scripts/models/tree_change.py OUT_DIR [LINES]
Writes OUT_DIR/tree.json and OUT_DIR/tree.bin, and prints how far the vines
are from the wood; with LINES (from tree-film.py) also while they wind on,
and writes nothing. Every point has, besides its place, normal and colour:
  joints, weights   the bones it follows (ribs, vines, petals, fruit)
  pivotA, a         where it grows from: (order 0 to 1, how much it grows)
  pivotB, b         what that is on: (1 if it is on something that grows)
  kind, seed        KINDS below, and a chance number for each leaf or piece
"""
import hashlib
import itertools
import json
import os
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree

import tree_options as T
from budteryx_options import curve, unit

KINDS = ["trunk", "rib", "twig", "leaf", "vine", "ribvine", "egg", "eye", "light", "skirt", "small", "fruit"]
WOOD = {"trunk": "trunk", "face": "trunk", "claw": "trunk", "fork": "rib", "on": "rib", "crown": "twig"}
RIB_BONES, VINE_BONES = 12, 48
BOW = -.52   # how far the head is bowed as the crown grows over its antlers
rng = np.random.default_rng(7)


def frames(points):
    out, x = [], np.array([1.0, 0, 0])
    n = len(points)
    for i in range(n):
        y = unit(points[min(i + 1, n - 1)] - points[max(i - 1, 0)])
        if abs(x @ y) > .98:
            x = np.array([0, 0, 1.0])
        x = unit(x - y * (x @ y))
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, y, np.cross(x, y), points[i]
        out.append(m)
    return out


def smooth_corners(mesh, angle=40):
    """skin_kit.smooth_corners, all points at once: this tree has a million."""
    f, fn, area = np.asarray(mesh.faces), np.asarray(mesh.face_normals), np.asarray(mesh.area_faces)
    points = f.reshape(-1)
    order = np.argsort(points, kind="stable")
    count = np.bincount(points, minlength=len(mesh.vertices))
    first = np.r_[0, np.cumsum(count)]
    # Every corner with every face round its point.
    many = count[points]
    corner = np.repeat(np.arange(len(points)), many)
    step = np.arange(len(corner)) - np.repeat(np.r_[0, np.cumsum(many)[:-1]], many)
    other = order[first[points[corner]] + step] // 3
    keep = (fn[other] * fn[corner // 3]).sum(1) >= np.cos(np.radians(angle))
    corner, other = corner[keep], other[keep]
    n = np.stack([np.bincount(corner, fn[other, i] * area[other], len(points)) for i in range(3)], 1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    key = np.c_[points, np.round(n * 1000)].astype(np.int64)
    key = key[:, 0] * 2001 ** 3 + (key[:, 1] + 1000) * 2001 ** 2 + (key[:, 2] + 1000) * 2001 + key[:, 3] + 1000
    _, at, new = np.unique(key, return_index=True, return_inverse=True)
    return points[at], n[at], new.reshape(-1, 3)


class Mover:
    """Takes the pieces where skin_kit's Model would, and says how each moves."""

    def __init__(self, atlas):
        self.atlas, self.bones, self.names = atlas, [], {}
        self.groups = {"skin": [], "line": [], "glow": []}
        self.meshes = {"Plant": []}          # tree_options.py reads the height off this
        self.info = {"ribs": [], "vines": [], "skirt": [], "small": [], "fruit": [], "limbs": []}
        self.on, self.twigs, self.crown, self.leaf_on = {}, [], None, {}
        self.bone("Still", np.eye(4))

    def bone(self, name, rest):
        if name not in self.names:
            self.names[name] = len(self.bones)
            self.bones.append(np.asarray(rest, float))

    def rigid(self, name, n):
        return None

    def mark(self, kind, **about):
        self.kind, self.about = kind, about
        if kind == "trunk":
            self.trunk = about
            for n, (s, line, thick, big, _) in enumerate(about["ribs"]):
                mid = curve(line, RIB_BONES)[0]
                for i, m in enumerate(frames(mid)):
                    self.bone(f"Rib{n}_{i}", m)
                self.info["ribs"].append({"side": s, "points": mid.tolist(), "thick": thick})
            self.rib_trees = [cKDTree(curve(r[1], 200)[0]) for r in about["ribs"]]
        elif kind == "crown":
            self.crown = about["pivot"]
        elif kind == "vine":
            n, p = about["n"], about["line"][::-1]          # from its top
            mid = p[np.round(np.linspace(0, len(p) - 1, VINE_BONES)).astype(int)]
            for i, m in enumerate(frames(mid)):
                self.bone(f"Vine{n}_{i}", m)
            self.info["vines"].append({"points": mid.tolist(), "r": about["r"]})
        elif kind in ("skirt", "small", "fruit"):
            m = np.eye(4)
            m[:3, 3] = about["pivot"]
            self.bone(f"{kind}{about['n'] if 'n' in about else len(self.info['small'])}", m)
            if kind == "small":
                self.info["small"].append({"at": np.asarray(about["pivot"]).tolist(), "falling": bool(about["falling"])})
            elif len(self.info[kind]) <= about["n"]:
                self.info[kind].append({"at": np.asarray(about["pivot"]).tolist(), "tip": np.asarray(about.get("tip", (0, 0, 0))).tolist(), "name": about.get("name")})
        elif kind in ("on", "fork") and "n" in about:
            self.on = about
        elif kind == "on":
            self.on = {}

    def chain(self, name, count, share):
        q = np.clip(share, 0, 1) * (count - 1)
        i = np.minimum(q.astype(int), count - 2)
        first = self.names[f"{name}0"]
        j, w = np.zeros((len(q), 4), np.uint16), np.zeros((len(q), 4), np.float32)
        j[:, 0], j[:, 1], w[:, 0], w[:, 1] = first + i, first + i + 1, 1 - (q - i), q - i
        return j, w

    def add(self, name, mesh, cell, uv, skin, line=0.0, angle=40, face=None):
        v, n = np.asarray(mesh.vertices), len(mesh.vertices)
        k, about = self.kind, self.about
        kind = WOOD.get(k, {"twig": "twig", "leaves": "leaf", "clump": "leaf"}.get(k, k))
        j, w = np.zeros((n, 4), np.uint16), np.tile(np.float32([1, 0, 0, 0]), (n, 1))
        pa, a, pb, b = np.zeros((n, 3)), np.zeros((n, 2)), np.zeros((n, 3)), np.zeros(n)
        seed = np.full(n, rng.random())
        still = lambda: np.full(n, self.names["Still"])
        if k == "trunk":
            self.stubs(v, j, w)
            self.feet(v, pa, a)
        elif k in ("rib", "ribvine"):
            share = self.rib_trees[about["n"]].query(v)[1] / 199
            j, w = self.chain(f"Rib{about['n']}_", RIB_BONES, share)
            if k == "ribvine":
                # It grows along: thick only where it has come to.
                sections, rings = 7, (n - 2) // 7
                ring = np.r_[np.repeat(np.arange(rings), sections), 0, rings - 1]
                mid = v[:-2].reshape(rings, sections, 3).mean(1)
                pa, a = mid[ring], np.c_[ring / (rings - 1) * .8 + .2 * seed, np.ones(n)]
        elif k == "vine":
            sections, rings = 8, (n - 2) // 8
            ring = np.r_[np.repeat(np.arange(rings), sections), 0, rings - 1]
            j, w = self.chain(f"Vine{about['n']}_", VINE_BONES, 1 - ring / (rings - 1))
        elif k == "twig":
            pb, b = np.tile(self.crown, (n, 1)), np.ones(n)
            pa = np.tile(about["pivot"], (n, 1))
            a = np.tile([(.90, .30, 0)[about["depth"]], about["depth"] < 2 or np.linalg.norm(about["pivot"] - self.crown) > .01], (n, 1))
            self.twigs.append((v.mean(0), self.crown, v))
            if np.linalg.norm(about["pivot"] - self.crown) < .01:
                sections = 9 if about["depth"] else 6
                mid = v[:-2].reshape(-1, sections, 3).mean(1)
                self.info["limbs"].append({"points": mid.tolist(), "pivot": np.asarray(self.crown).tolist()})
        elif k in ("leaf", "leaves", "clump", "fork"):
            if k == "fork":
                pa, a = np.tile(about["pivot"], (n, 1)), np.tile([.35, 1.0], (n, 1))
            elif k == "leaves":
                pa = np.asarray(about["pivots"])
                # Each leaf its own chance number.
                _, which = np.unique(pa, axis=0, return_inverse=True)
                seed = rng.random(which.max() + 1)[which.reshape(-1)]
                a = np.c_[.15 + .85 * seed, np.ones(n)]
            else:
                pa, a = np.tile(about["pivot"], (n, 1)), np.tile([0 if k == "clump" else seed[0], 1.0], (n, 1))
            if k != "leaf":
                if self.on:
                    share = np.full(n, self.on["share"], float)
                    j, w = self.chain(f"Rib{self.on['n']}_", RIB_BONES, share)
                    if self.on["share"] < 1 and k != "fork":
                        pb, b = np.tile(self.on["pivot"], (n, 1)), np.full(n, 2.0)
                else:
                    at = about.get("middle", about.get("pivot"))
                    near = min(self.twigs, key=lambda t: np.linalg.norm(t[2] - at, axis=1).min())
                    pb, b = np.tile(near[1], (n, 1)), np.ones(n)
        elif k in ("skirt", "small", "fruit"):
            pa = np.tile(about["pivot"], (n, 1))
            j[:, 0] = self.names[f"{k}{about['n'] if 'n' in about else len(self.info['small']) - 1}"]
        kind = np.full(n, KINDS.index(kind))
        rows = (pa, a, pb, b, kind, seed, j, w)
        idx, normals, faces = smooth_corners(mesh, angle)
        put = lambda group, v, normal, uv, f, at: self.groups[group].append(
            (np.c_[v, normal, uv, pa[at], a[at], pb[at], b[at], kind[at], seed[at], w[at]].astype(np.float32), j[at], f))
        group = "line" if name == "FruitLine" else "glow" if name == "Glow" else "skin"
        if name == "Plant":
            self.meshes["Plant"].append((v,))
        put(group, v[idx], normals, self.atlas.uv(cell, np.asarray(uv))[idx], faces, idx)
        if line:
            all_ = np.arange(n)
            normal = np.asarray(mesh.vertex_normals)
            put("line", v + normal * line, normal, np.zeros((n, 2)), np.asarray(mesh.faces)[:, ::-1], all_)

    def stubs(self, v, j, w):
        """The trunk's own stubs of the branches bend with the branches."""
        for n, (s, line, thick, *_ ) in enumerate(self.trunk["ribs"]):
            far, i = self.rib_trees[n].query(v)
            share = i / 199
            pull = np.clip((share - .10) / .16, 0, 1) * np.clip((thick * 2.6 - far) / (thick * 1.0), 0, 1)
            pick = np.nonzero(pull > np.maximum(1 - w[:, 0], 0) * (j[:, 1] > 0) + .01)[0]
            cj, cw = self.chain(f"Rib{n}_", RIB_BONES, share[pick])
            j[pick] = np.c_[np.zeros(len(pick)), cj[:, :2], np.zeros(len(pick))]
            w[pick] = np.c_[1 - pull[pick], cw[:, :2] * pull[pick, None], np.zeros(len(pick))]

    def feet(self, v, pa, a):
        """The roots grow out of the two feet; the tail's tip stays."""
        tail = cKDTree(curve(self.trunk["tail"], 200)[0]).query(v)[0]
        lines = {s: curve(self.trunk["strands"][s], 200)[0] for s in (1, -1)}
        far = {s: np.hypot(*(v[:, [0, 2]] - lines[s][-1][[0, 2]]).T) for s in lines}
        for s in lines:
            line = lines[s][::-1]
            at = np.stack([np.interp(v[:, 1], line[:, 1], line[:, i]) for i in (0, 2)], 1)
            mine = far[s] <= far[-s]
            pa[mine] = np.c_[at[:, 0], v[:, 1], at[:, 1]][mine]
            out = np.hypot(*(v[:, [0, 2]] - at).T)
            much = np.clip((out - .5) / .6, 0, 1) * np.clip((1.9 - v[:, 1]) / .6, 0, 1) * np.clip((tail - .45) / .3, 0, 1)
            a[mine, 1] = much[mine]

    def export(self, path, extras):
        self.extras = extras
        return {"triangles": sum(len(f) for g in self.groups.values() for *_, f in g), "height": extras["height"]}


def remembered(blob, folder):
    """Keeps the solids that blob() makes: they take most of the time, and
    are the same as long as their field is."""
    probe = np.random.default_rng(1).uniform(-1, 1, (4000, 3))

    def make(field, lo, hi, step, faces):
        at = (np.asarray(lo) + np.asarray(hi)) / 2 + probe * (np.asarray(hi) - np.asarray(lo)) / 2
        key = hashlib.sha1(np.round(field(*at.T), 6).tobytes() + repr((tuple(lo), tuple(hi), step, faces)).encode()).hexdigest()[:16]
        path = f"{folder}/blob-{key}.npz"
        if not os.path.exists(path):
            m = blob(field, lo, hi, step, faces)
            np.savez(path, v=m.vertices, f=m.faces)
        d = np.load(path)
        return trimesh.Trimesh(d["v"], d["f"], process=False)
    return make


def antlers(limbs, path="models/plants/Snaposaurus.glb"):
    """The Snaposaurus Rex's antlers, which the tree's crown grows over: for
    each point of its skull's meshes the limb of the crown that takes it in
    (-1: not an antler) and how far up its antler it is, 0 to 1."""
    scene = trimesh.load(path, process=False)

    def pieces(name):
        g = scene.geometry[name]
        v = np.asarray(g.vertices)
        _, same = np.unique(np.round(v, 4), axis=0, return_inverse=True)
        same = same.reshape(-1)
        label = trimesh.graph.connected_component_labels(same[np.asarray(g.edges)], node_count=same.max() + 1)[same]
        return v, [np.nonzero(label == k)[0] for k in range(label.max() + 1)]
    v, found = pieces("Skull")
    skull = cKDTree(v[max(found, key=len)])
    tubes = []
    for piece in (p for p in found if len(p) == 58):      # one twig each
        p = v[piece]
        way = np.linalg.svd(p - p.mean(0), full_matrices=False)[2][0]
        q = (p - p.mean(0)) @ way
        q = (q - q.min()) / (q.max() - q.min())
        wide = [np.linalg.norm(p[e] - p[e].mean(0), axis=1).mean() for e in (q < .15, q > .85)]
        if wide[1] > wide[0]:
            q = 1 - q
        line = np.stack([p[np.argsort(abs(q - x))[:8]].mean(0) for x in np.linspace(0, 1, 9)])
        tubes.append({"line": line, "middle": p.mean(0), "long": np.linalg.norm(np.diff(line, axis=0), axis=1).sum(), "from": None})
    # Each twig goes on from the nearest one that already has its place.
    for t in tubes:
        if skull.query(t["line"][0])[0] < .3:
            t["from"], t["root"] = 0.0, t["line"][0]
    while any(t["from"] is None for t in tubes):
        far, t, on, i = min(((np.linalg.norm(on["line"] - t["line"][0], axis=1).min(), a, b, int(np.linalg.norm(on["line"] - t["line"][0], axis=1).argmin()))
                             for a, t in enumerate(tubes) if t["from"] is None for b, on in enumerate(tubes) if on["from"] is not None))
        t, on = tubes[t], tubes[on]
        t["from"], t["root"] = on["from"] + on["long"] * i / 8, on["root"]
    # Each of the six antlers has a limb of its own: those that point most the
    # same way once the head is bowed.
    c, s_ = np.cos(BOW), np.sin(BOW)
    bowed = lambda d: unit(np.array([d[0], d[1] * c - d[2] * s_, d[1] * s_ + d[2] * c]))
    first = [t for t in tubes if t["from"] == 0]
    way = [unit(np.array(l["points"][len(l["points"]) * 2 // 3]) - np.array(l["pivot"])) for l in limbs]
    taker = {}
    for s in (1, -1):
        mine = [t for t in first if t["root"][0] * s > 0]
        ways = [i for i, l in enumerate(limbs) if l["pivot"][0] * s > 0]
        best = max(itertools.permutations(ways), key=lambda p: sum(bowed(t["line"][-1] - t["line"][0]) @ way[i] for t, i in zip(mine, p)))
        taker.update({tuple(t["root"]): i for t, i in zip(mine, best)})
    most = {}
    for t in tubes:
        key = tuple(t["root"])
        t["limb"] = taker[key]
        most[key] = max(most.get(key, 0), t["from"] + t["long"])
    out = {}
    for name in ("Skull", "SkullLine"):
        v, found = pieces(name)
        limb, up = np.full(len(v), -1), np.zeros(len(v))
        for t in tubes:
            piece = min(found, key=lambda p: np.linalg.norm((v[p].min(0) + v[p].max(0)) / 2 - (t["line"].min(0) + t["line"].max(0)) / 2) + (9 if len(p) > 100 else 0))
            _, i = cKDTree(np.stack([np.interp(np.linspace(0, 8, 81), range(9), t["line"][:, k]) for k in range(3)], 1)).query(v[piece])
            limb[piece], up[piece] = t["limb"], (t["from"] + t["long"] * i / 80) / most[tuple(t["root"])]
        out[name] = {"limb": limb.tolist(), "up": np.round(up, 3).tolist()}
        print(name, "antler points", int((limb >= 0).sum()), "of", len(v), "limbs", np.unique(limb[limb >= 0]).tolist())
    print("antlers", len(tubes), "twigs,", len(most), "roots")
    out["bow"] = BOW
    out["each"] = [{"root": t["root"].tolist(), "way": unit(t["line"][-1] - t["line"][0]).tolist(), "long": float(most[tuple(t["root"])])} for t in sorted(first, key=lambda t: t["limb"])]
    return out


def clearance(M):
    """How deep the vines' middles are in the trunk, away from their ends,
    and how near they come to each other, in their own thicknesses."""
    field = M.trunk["field"]
    lines = [(np.array(v["points"]), v["r"]) for v in M.info["vines"]]
    for n, (p, r) in enumerate(lines):
        d = field(*p[4:-4].T) / r
        near = min(((np.linalg.norm(p[4:-4, None] - q[None], axis=2).min() / (r + r1)) for m, (q, r1) in enumerate(lines) if m != n))
        print(f"vine {n}: middle {d.min():.2f} to {d.max():.2f} thicknesses out of the wood; nearest other vine {near:.2f} (1 = touching)")


BARK = {"round": 120, "rows": 90, "top": 9.0}


def bark(M):
    """How far out the wood goes, row by row up from the ground and round
    from the front (x = sin, z = -cos), so that a winding vine can keep off."""
    a = np.linspace(0, 2 * np.pi, BARK["round"], endpoint=False)
    y, far = np.linspace(0, BARK["top"], BARK["rows"]), np.linspace(0, 5, 170)
    out = []
    for h in y:
        x, z = np.outer(np.sin(a), far), -np.outer(np.cos(a), far)
        wood = M.trunk["field"](x, np.full_like(x, h), z) < 0
        out.append(np.where(wood.any(1), far[len(far) - 1 - wood[:, ::-1].argmax(1)], 0))
    return np.round(out, 3).tolist()


def winding(M, path):
    """The same while they wind on, from the lines tree-film.py wrote."""
    field, worst = M.trunk["field"], {}
    for row in map(json.loads, open(path)):
        for n, points in enumerate(row["vines"]):
            p = np.array(points)
            if p[:, 1].min() < -10:
                continue                         # not on the trunk yet
            # Away from its two ends, which go into the wood.
            s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
            whole = np.linalg.norm(np.diff(np.array(M.info["vines"][n]["points"]), axis=0), axis=1).sum()
            q = np.arange(whole * .10, min(s[-1], whole * .90), .04)
            p = np.stack([np.interp(q, s, p[:, i]) for i in range(3)], 1)
            d = field(*p.T).min() / M.info["vines"][n]["r"]
            worst[n] = min(worst.get(n, (9, 0)), (d, row["t"]))
    for n, (d, t) in sorted(worst.items()):
        print(f"vine {n} winding: its middle comes {d:.2f} thicknesses out of the wood at least, at {t:.2f} s")


def main(out, lines=None):
    os.makedirs(out, exist_ok=True)
    made = []

    def model(atlas):
        made.append(Mover(atlas))
        T.mark = made[0].mark
        return made[0]
    T.Model, T.blob = model, remembered(T.blob, out)
    info = T.build(7, None)
    M = made[0]
    clearance(M)
    if lines:
        return winding(M, lines)
    from PIL import Image
    Image.fromarray(M.atlas.img).save(f"{out}/tree-atlas.png")
    blob, groups = bytearray(), {}
    for name, pieces in M.groups.items():
        start, f = 0, []
        for v, _, faces in pieces:
            f.append(faces + start)
            start += len(v)
        parts = {"v": np.vstack([p[0] for p in pieces]).astype(np.float32), "j": np.vstack([p[1] for p in pieces]).astype(np.uint16), "f": np.vstack(f).astype(np.uint32)}
        groups[name] = {k: [len(blob) + sum(x.nbytes for x in list(parts.values())[:i]), int(p.size)] for i, (k, p) in enumerate(parts.items())}
        groups[name]["stride"] = parts["v"].shape[1]
        for p in parts.values():
            blob.extend(p.tobytes())
    open(f"{out}/tree.bin", "wb").write(blob)
    t = M.trunk
    json.dump({"kinds": KINDS, "groups": groups, "bones": list(M.names), "rest": [m.T.reshape(-1).tolist() for m in M.bones], **M.info,
               "ribBones": RIB_BONES, "vineBones": VINE_BONES, "egg": t["egg"].tolist(), "hips": float(t["hips"][1]), "look": t["look"].T.reshape(-1).tolist(),
               "bark": {**BARK, "far": bark(M)}, "tail": curve(t["tail"], 60)[0].tolist(), "body": t["body"].tolist(), "strands": {str(k): v.tolist() for k, v in t["strands"].items()},
               "glow": M.extras["glow"], "antlers": antlers(M.info["limbs"]), "height": info["height"]}, open(f"{out}/tree.json", "w"))
    print("triangles", info["triangles"], "bytes", len(blob), "bones", len(M.bones))


if __name__ == "__main__":
    main(*sys.argv[1:3])
