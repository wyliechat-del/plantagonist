"""Builds the Deciduodocus (level 7, the tree) for the game: the still figure
that tree_options.py draws (option 7, Wylie's choice), with far fewer
triangles, on bones.

Usage (from the repo root):
  python3 scripts/models/build_deciduodocus.py models/plants/Deciduodocus.glb [CACHE_DIR]
Then run scripts/models/deciduodocus_config.py. Films of its motion:
scripts/models/preview/tree-game.py.

Roblox bones can't change size, but much of the tree grows and thins. So most
of it sits in cages: every point is held by the four bones of a pyramid round
it (tet_weights), and goes wherever they go. Moving the four apart or together
makes what is inside bigger or smaller. All bones rest unturned.
  Trunk{row}_{1..3}      the wood, face and head's leaves: rows up the trunk
  RootR, RootL{1..4}     the roots, which grow out of the feet
  Rib{n}_{row}_{1..3}    a rib that opens into a branch
  Clump{n}_{1..4}        a clump of leaves (with its side branch)
  Limb{n}_{1..4}         a limb of the crown
  Antler{n}_{1..4}       a Snaposaurus antler, which its limb grows over
  OldHead, OldJaw{1..4}  the Snaposaurus's skull, which sinks into the trunk
Rows of single bones: Vine{n}_{1..}; and one each: Skirt{n}, Litter{n}.
The wood is in bands from the ground up, which appear one after another.
"""
import json
import os
import struct
import sys

import fast_simplification
import numpy as np
import trimesh
from scipy.spatial import cKDTree

import tree_change as C
import tree_options as T
from skin_kit import Model

NUMBER = 7
RIB_ROWS, VINE_BONES = 6, 26
# The rows of bones up the trunk: how high, and how far out the wood may go.
ROWS = [(-.45, 6.6), (.3, 6.6), (.9, 6.4), (1.5, 5.5), (2.1, 4.4), (2.7, 3.6), (3.3, 3.0), (3.9, 2.7), (4.5, 2.5), (5.2, 2.4), (6.4, 2.4), (7.7, 2.6), (8.9, 2.8), (10.1, 2.8), (11.3, 2.8), (12.6, 2.8), (14.6, 2.8)]
BANDS = [1.3, 2.9, 4.5, 6.1, 7.7, 9.3, 10.9]   # where one band of wood ends and the next begins
THREE = np.array([[np.sin(a), 0, -np.cos(a)] for a in np.radians((60, -60, 180))])
FOUR = np.array([[1, 1, 1], [1, -1, -1], [-1, 1, -1], [-1, -1, 1]]) / np.sqrt(3)
CRACKS = 4                                    # the light runs up in this many steps
WOOD, FACE = 15000, 7000                      # triangles
NOW = {"kind": None}                          # what tree_options is drawing


def tet_weights(p, corners):
    """How much each of four corners holds each point (barycentric)."""
    m = np.vstack([corners.T, np.ones(4)])
    return np.linalg.solve(m, np.c_[p, np.ones(len(p))].T).T


def cage_weights(p, rows, first):
    """Points in a column of triangles: rows[i] is a 3x3 of places, the bones
    are numbered from `first`. Picks the pyramid that each point is in."""
    best, joints, weights = np.full(len(p), -np.inf), np.zeros((len(p), 4), int), np.zeros((len(p), 4))
    for i in range(len(rows) - 1):
        at = np.vstack([rows[i], rows[i + 1]])
        for pick in ((0, 1, 2, 5), (0, 1, 4, 5), (0, 3, 4, 5)):
            w = tet_weights(p, at[list(pick)])
            better = w.min(1) > best + 1e-9
            best[better] = w.min(1)[better]
            joints[better], weights[better] = first + i * 3 + np.array(pick), w[better]
    weights = np.clip(weights, 0, None)
    return joints, weights / weights.sum(1, keepdims=True), best


def fewer(mesh, count):
    v, f = fast_simplification.simplify(np.asarray(mesh.vertices, np.float32), np.asarray(mesh.faces, np.int32), target_count=int(count), agg=4)
    m = trimesh.Trimesh(v, f, process=False)
    m.update_faces(m.nondegenerate_faces())
    m.remove_unreferenced_vertices()
    return m


class Taker:
    """Stands in for skin_kit's Model while tree_options draws: keeps each
    piece with what it is (tree_options.mark)."""

    def __init__(self, atlas):
        self.atlas, self.pieces, self.meshes, self.extras = atlas, [], {"Plant": []}, None
        self.kind, self.about, self.trunk, self.crown, self.vines = None, {}, None, None, []

    def bone(self, name, rest):
        pass

    def rigid(self, name, n):
        return None

    def mark(self, kind, **about):
        self.kind, self.about = kind, about
        NOW["kind"] = kind
        if kind == "trunk":
            self.trunk = about
        elif kind == "vine":
            self.vines.append(about)
        elif kind == "crown":
            self.crown = np.asarray(about["pivot"])

    def add(self, name, mesh, cell, uv, skin, line=0.0, angle=40, face=None):
        self.meshes["Plant"].append((np.asarray(mesh.vertices),))
        self.pieces.append({"crown": self.crown, "kind": self.kind, "about": self.about, "mesh": mesh, "cell": cell, "uv": np.asarray(uv, float), "line": line, "angle": angle})

    def export(self, path, extras):
        self.extras = extras
        return {"triangles": 0, "height": extras["height"]}


def leaf_shapes(random):
    """A leaf of eight triangles, folded down its middle. The dark edge that a
    keyline gives the other plants is painted on it (edged)."""
    out = []
    for _ in range(5):
        long, bend = random.uniform(.85, 1.15) * 1.08, random.uniform(.10, .32)
        top = np.array([(0, 0, bend * .3), (-.25, long * .28, -.02), (-.25, long * .64, -.03), (.25, long * .28, -.02), (.25, long * .64, -.03), (0, long, -bend * .5)])
        v = np.vstack([top, top - (0, 0, .025)])
        f = np.array([[0, 2, 1], [0, 5, 2], [0, 3, 4], [0, 4, 5]])
        m = trimesh.Trimesh(v, np.vstack([f, f[:, ::-1] + 6]), process=False)
        uv = np.array([(0, .5), (.28, 0), (.64, 0), (.28, 1), (.64, 1), (1, .5)])
        out.append((m, np.vstack([uv, uv])))
    return out


def lighten():
    fine_tube, fine_along, fine_sheet, fine_ball, fine_ico = T.tube, T.along, T.sheet, trimesh.creation.uv_sphere, trimesh.creation.icosphere

    def tube(points, radius, sections=9, count=None, smooth=True):
        if NOW["kind"] == "light":
            return fine_tube(points, radius, sections=sections, count=count, smooth=smooth)   # see Builder.light
        _, _, line = fine_tube(points, radius, sections=3, count=count, smooth=smooth)
        n = len(line)
        if NOW["kind"] == "vine":
            m, uv, _ = fine_tube(line, radius, sections=6, count=56, smooth=True)
            return m, uv, line
        few = {70: 20, 160: 60, 26: 9}.get(n, max(6, round(n * .3)))
        if not smooth:
            few = min(few * 3, 60)
        around = {12: 8, 9: 6, 8: 6, 7: 4, 6: 5}.get(sections, 5)
        m, uv, _ = fine_tube(line, radius, sections=around, count=few, smooth=True)
        return m, uv, line

    T.tube = tube
    T.along = lambda *a, **k: fine_along(*a, **{**k, "sections": 4, "count": 5})
    T.sheet = lambda P, thick: fine_sheet(P[np.round(np.linspace(0, len(P) - 1, 7)).astype(int)][:, np.round(np.linspace(0, P.shape[1] - 1, 5)).astype(int)], thick)
    T.leaf_shapes = leaf_shapes
    trimesh.creation.uv_sphere = lambda radius=1, count=None, **k: fine_ball(radius=radius, count=[max(8, round(count[0] * .45)), max(10, round(count[1] * .45))], **k)
    trimesh.creation.icosphere = lambda subdivisions=3, radius=1, **k: fine_ico(subdivisions=1, radius=radius, **k)


def edged(atlas):
    """Leaves with a dark edge and a pale rib, as they have no keyline."""
    n = atlas.img.shape[0] // 4
    v = np.clip((np.arange(n) + .5) / n, 0, 1)[:, None, None]
    v = np.clip((v - .04) / .92, 0, 1)
    u = np.swapaxes(v, 0, 1)
    # How near the leaf's side is: it is widest from .28 to .64.
    half = np.minimum(np.minimum(u / .28, 1), (1 - u) / .36) * .5
    rim = np.clip((half - np.abs(v - .5)) / .055, 0, 1)
    rib = np.clip(1 - np.abs(v - .5) / .025, 0, 1) * np.clip((.9 - u) / .1, 0, 1)
    for name in ("leaf", "skin"):
        x, y = atlas.at[name]
        cell = atlas.img[y * n:y * n + n, x * n:x * n + n].astype(float)
        plain = cell[int(n * .35), int(n * .80)].copy()
        cell = cell * (.30 + .70 * rim) * (1 + .22 * rib)
        if name == "skin":
            cell[int(n * .93):, int(n * .93):] = plain      # the dark middle of a clump
        atlas.img[y * n:y * n + n, x * n:x * n + n] = np.clip(cell, 0, 255)


def shorter(m, whole, below, long):
    """Splits the triangles that are taller than `long` on the legs and tail,
    which unwind in the change: tall ones would show as dents there."""
    near = cKDTree(np.vstack([whole.vertices, whole.triangles_center]))
    places = np.vstack([whole.vertices, whole.triangles_center])
    v, f = np.asarray(m.vertices), np.asarray(m.faces)
    for _ in range(4):
        y = v[f][:, :, 1]
        pick = np.nonzero((np.ptp(y, axis=1) > long) & (y.min(1) < below))[0]
        if not len(pick):
            break
        before = len(v)
        v, f = trimesh.remesh.subdivide(v, f, pick)
        _, at, same = np.unique(np.round(v, 6), axis=0, return_index=True, return_inverse=True)
        v, f = v[at], same.reshape(-1)[f]
        old = at < before
        v = np.where(old[:, None], v, places[near.query(v)[1]])
    out = trimesh.Trimesh(v, f, process=False)
    out.update_faces(out.nondegenerate_faces())
    out.remove_unreferenced_vertices()
    return out


def wood(pieces, count, below=None):
    """One solid out of the pieces it was cut in for its colours, with fewer
    triangles: [(mesh, cell, uv)] and the whole."""
    v = np.vstack([p["mesh"].vertices for p in pieces])
    at = np.cumsum([0] + [len(p["mesh"].vertices) for p in pieces])
    f = np.vstack([np.asarray(p["mesh"].faces) + a for p, a in zip(pieces, at)])
    whose = np.repeat(np.arange(len(pieces)), [len(p["mesh"].faces) for p in pieces])
    _, first, same = np.unique(np.round(v, 5), axis=0, return_index=True, return_inverse=True)
    whole = trimesh.Trimesh(v[first], same.reshape(-1)[f], process=False)
    trees = [cKDTree(p["mesh"].vertices) for p in pieces]
    faces = cKDTree(v[f].mean(1))
    m = fewer(whole, count)
    if below:
        m = shorter(m, whole, below, .62)
    mine = whose[faces.query(m.vertices[m.faces].mean(1))[1]]
    out = []
    for i, p in enumerate(pieces):
        pick = np.asarray(m.faces)[mine == i]
        if len(pick):
            used = np.unique(pick)
            part = trimesh.Trimesh(m.vertices[used], np.searchsorted(used, pick), process=False)
            out.append((part, p["cell"], p["uv"][trees[i].query(part.vertices)[1]], used))
    return out, m


class Builder:
    def __init__(self, t):
        self.t, self.M = t, Model(t.atlas)
        self.about = {"ribs": [], "vines": [], "limbs": [], "clumps": [], "skirt": [], "litter": [], "antlers": []}

    def bones(self, names, places):
        for name, p in zip(names, places):
            m = np.eye(4)
            m[:3, 3] = p
            self.M.bone(name, m)

    def four(self, name, points):
        """A pyramid of bones round some points. Returns their weights."""
        lo, hi = points.min(0), points.max(0)
        middle = (lo + hi) / 2
        r = np.linalg.norm(points - middle, axis=1).max() * 3.02 + .02
        corners = middle + FOUR * r
        self.bones([f"{name}_{i + 1}" for i in range(4)], corners)
        return lambda p: self.held(tet_weights(p, corners), self.M.bone_at[f"{name}_1"])

    def held(self, w, first):
        w = np.clip(w, 0, None)
        return np.tile(first + np.arange(4), (len(w), 1)), w / w.sum(1, keepdims=True)

    def put(self, name, mesh, cell, uv, skin, line=0, angle=60):
        self.M.add(name, mesh, cell, uv, skin, line=line, angle=angle)

    # ---- The wood ----
    def trunk(self):
        t = self.t
        rows = [np.array([0, y, 0]) + THREE * far * 2 for y, far in ROWS]
        for i, row in enumerate(rows):
            self.bones(["LegR1", "LegL1", "Trunk1_3"] if i == 0 else [f"Trunk{i + 1}_{k}" for k in (1, 2, 3)], row)
        first = self.M.bone_at["LegR1"]
        hold = lambda p: cage_weights(p, rows, first)[:2]
        self.trunk_skin = hold
        strands = {s: T.curve(t.trunk["strands"][s], 200)[0] for s in (1, -1)}
        tail = cKDTree(T.curve(t.trunk["tail"], 200)[0])
        feet = {s: line[-1] * (1, 0, 1) for s, line in strands.items()}

        def roots(p):
            """Which foot's root a point is on (0: none)."""
            far = {s: np.hypot(*(p[:, [0, 2]] - feet[s][[0, 2]]).T) for s in feet}
            mine = np.where(far[1] < far[-1], 1, -1)
            line = {s: strands[s][::-1] for s in strands}
            at = np.stack([np.where(mine == 1, *[np.interp(p[:, 1], line[s][:, 1], line[s][:, k]) for s in (1, -1)]) for k in (0, 2)], 1)
            out = np.hypot(*(p[:, [0, 2]] - at).T)
            much = np.clip((out - .5) / .6, 0, 1) * np.clip((1.9 - p[:, 1]) / .6, 0, 1) * np.clip((tail.query(p)[0] - .45) / .3, 0, 1)
            return np.where(much > .5, mine, 0)

        solid, whole = wood([p for p in t.pieces if p["kind"] == "trunk"], WOOD, self.t.trunk["hips"][1] - .1)
        which = roots(np.asarray(whole.vertices))
        cage = {}
        for s, n in ((1, "RootR"), (-1, "RootL")):
            cage[s] = self.four(n, np.asarray(whole.vertices)[which == s])
        self.about["feet"] = {n: feet[s].tolist() for s, n in ((1, "R"), (-1, "L"))}

        def skin(p):
            j, w = hold(p)
            on = roots(p)
            for s in (1, -1):
                pick = on == s
                if pick.any():
                    j[pick], w[pick] = cage[s](p[pick])
            return j, w

        def bands(solid, whole, line, angle):
            normal = np.asarray(whole.vertex_normals)
            wild = lambda c: c[:, 1] + .55 * np.sin(np.arctan2(c[:, 0], -c[:, 2]) * 5 + c[:, 1] * 2) + .35 * np.sin(np.arctan2(c[:, 0], -c[:, 2]) * 13)
            for mesh, cell, uv, used in solid:
                band = np.searchsorted(BANDS, wild(np.asarray(mesh.triangles_center)))
                for b in np.unique(band):
                    pick = np.asarray(mesh.faces)[band == b]
                    own = np.unique(pick)
                    part = trimesh.Trimesh(mesh.vertices[own], np.searchsorted(own, pick), process=False)
                    name = f"Wood{b + 1}"
                    j, w = skin(part.vertices)
                    self.put(name, part, cell, uv[own], (j, w), angle=angle)
                    if line and cell != "soil":
                        shell = trimesh.Trimesh(part.vertices + normal[used[own]] * line, part.faces[:, ::-1], process=False)
                        self.M._put(name + "Line", np.asarray(shell.vertices), -normal[used[own]], np.asarray(shell.faces), np.zeros((len(own), 2)), j, w)

        bands(solid, whole, .04, 50)
        face = [p for p in t.pieces if p["kind"] == "face"]
        big, hoods = [p for p in face if len(p["mesh"].faces) > 1000 or p["cell"] == "soil"], [p for p in face if len(p["mesh"].faces) <= 1000 and p["cell"] != "soil"]
        solid, whole = wood(big, FACE)
        bands(solid, whole, .032, 50)
        for p in hoods:
            self.put(f"Wood{len(BANDS) + 1}", p["mesh"], p["cell"], p["uv"], hold(np.asarray(p["mesh"].vertices)), line=p["line"], angle=60)
        for p in t.pieces:
            m, k = p["mesh"], p["kind"]
            if k == "claw":
                self.put("Wood7", m, p["cell"], p["uv"], hold(np.asarray(m.vertices)), line=p["line"])
            elif k == "egg":
                self.put("Egg", m, p["cell"], p["uv"], hold(np.asarray(m.vertices)), line=p["line"])
            elif k == "eye":
                self.put("Eyes", m, p["cell"], p["uv"], hold(np.asarray(m.vertices)))
        # The leaves on its head, which sprout with the others.
        hair = [p for p in t.pieces if p["kind"] == "leaf"]
        grip = self.four("Hair", np.vstack([p["mesh"].vertices for p in hair]))
        for p in hair:
            self.put("Hair", p["mesh"], p["cell"], p["uv"], grip(np.asarray(p["mesh"].vertices)))
        self.light(hold)

    def light(self, hold):
        egg = self.t.trunk["egg"]
        for p in [p for p in self.t.pieces if p["kind"] == "light"][::2]:
            v = np.asarray(p["mesh"].vertices)
            ring = v[:-2].reshape(-1, 8, 3)
            keep = np.unique(np.round(np.linspace(0, len(ring) - 1, max(4, len(ring) // 5))).astype(int))
            step = np.minimum((np.linalg.norm(ring.mean(1) - egg, axis=1) / 4.4 * CRACKS).astype(int), CRACKS - 1)
            for a, b in zip(keep, keep[1:]):
                q = np.vstack([ring[a, ::2], ring[b, ::2]])
                f = np.array([[[i, (i + 1) % 4, 4 + (i + 1) % 4], [i, 4 + (i + 1) % 4, 4 + i]] for i in range(4)]).reshape(-1, 3)
                m = trimesh.Trimesh(q, f, process=False)
                m.fix_normals()
                self.put(f"Crack{step[a] + 1}", m, p["cell"], np.tile([.1356, .5], (8, 1)), hold(q))

    # ---- The branches ----
    def ribs(self):
        for n, (s, line, thick, big, _) in enumerate(self.t.trunk["ribs"]):
            mid = T.curve(line, RIB_ROWS)[0]
            pieces = [p for p in self.t.pieces if p["kind"] in ("rib", "ribvine") and p["about"]["n"] == n]
            fine = T.curve(line, 120)[0]
            out = max(cKDTree(fine).query(p["mesh"].vertices)[0].max() for p in pieces)
            # A little past both ends, so that the ends are inside too.
            long = [mid[0] - T.unit(mid[1] - mid[0]) * .25, *mid[1:-1], mid[-1] + T.unit(mid[-1] - mid[-2]) * .25]
            frames = C.frames(np.array(long))
            rows = []
            for i, m in enumerate(frames):
                rows.append(m[:3, 3] + THREE @ m[:3, :3].T * out * 2.25)
                self.bones([f"Rib{n + 1}_{i + 1}_{k}" for k in (1, 2, 3)], rows[-1])
            self.about["ribs"].append({"side": s, "points": np.array(long).tolist()})
            first = self.M.bone_at[f"Rib{n + 1}_1_1"]
            half = "R" if s > 0 else "L"
            for p in pieces:
                v = np.asarray(p["mesh"].vertices)
                j, w, inside = cage_weights(v, rows, first)
                if inside.min() < -.03:
                    print("rib", n, p["kind"], "sticks out of its cage by", round(-inside.min(), 3))
                rib = p["kind"] == "rib"
                self.put(f"{'Ribs' if rib else 'RibVines'}{half}", p["mesh"], p["cell"], p["uv"], (j, w), line=.035 if rib else 0)

    def clumps(self):
        groups, now = [], None
        pieces, fork = self.t.pieces, []
        for p in pieces:
            if p["kind"] == "fork":
                fork = [p]
            elif p["kind"] == "clump":
                groups.append({"at": np.asarray(fork[0]["about"]["pivot"] if fork else p["about"]["pivot"]), "of": [*fork, p]})
                fork = []
            elif p["kind"] == "leaves":
                groups[-1]["of"].append(p)
        for n, g in enumerate(groups):
            grip = self.four(f"Clump{n + 1}", np.vstack([p["mesh"].vertices for p in g["of"]]))
            half = "R" if g["at"][0] > 0 else "L"
            for p in g["of"]:
                skin = grip(np.asarray(p["mesh"].vertices))
                if p["kind"] == "fork":
                    self.put(f"Forks{half}", p["mesh"], p["cell"], p["uv"], skin, line=.03)
                elif p["kind"] == "clump":
                    self.put(f"Leaves{half}", p["mesh"], p["cell"], np.full((len(p["mesh"].vertices), 2), .99), skin)
                else:
                    self.put(f"Leaves{half}", p["mesh"], p["cell"], p["uv"], skin, angle=75)
            self.about["clumps"].append(g["at"].tolist())

    def crown(self, limbs):
        for n, limb in enumerate(limbs):
            pivot = np.array(limb["pivot"])
            mine = [p for p in self.t.pieces if p["kind"] == "twig" and np.allclose(p["crown"], pivot)]
            grip = self.four(f"Limb{n + 1}", np.vstack([p["mesh"].vertices for p in mine]))
            for p in mine:
                self.put("Crown", p["mesh"], p["cell"], p["uv"], grip(np.asarray(p["mesh"].vertices)), line=.024)
            points = np.array(limb["points"])
            self.about["limbs"].append({"pivot": pivot.tolist(), "long": float(np.linalg.norm(points[-1] - pivot)), "way": T.unit(points[len(points) * 2 // 3] - pivot).tolist()})

    def vines(self):
        for n, vine in enumerate(self.t.vines):
            line = vine["line"][::-1]                    # from its top
            mid = line[np.round(np.linspace(0, len(line) - 1, VINE_BONES)).astype(int)]
            self.bones([f"Vine{n + 1}_{i + 1}" for i in range(VINE_BONES)], mid)
            p = next(p for p in self.t.pieces if p["kind"] == "vine" and p["about"] is vine)
            share = cKDTree(line).query(p["mesh"].vertices)[1] / (len(line) - 1)
            self.put("Vines", p["mesh"], p["cell"], p["uv"], self.M.along_chain(f"Vine{n + 1}_", VINE_BONES, share), line=.026, angle=80)
            self.about["vines"].append({"points": mid.tolist(), "r": vine["r"]})

    def ground(self):
        for p in self.t.pieces:
            at = p["about"].get("pivot")
            if p["kind"] == "skirt":
                name, mesh, more = f"Skirt{len(self.about['skirt']) + 1}", "Petals", {"tip": np.asarray(p["about"]["tip"]).tolist()}
                self.about["skirt"].append({"at": np.asarray(at).tolist(), **more})
            elif p["kind"] == "small" and not p["about"]["falling"] and np.hypot(at[0], at[2]) < 6.9:
                name, mesh = f"Litter{len(self.about['litter']) + 1}", "Litter"
                self.about["litter"].append({"at": np.asarray(at).tolist()})
            else:
                continue
            self.bones([name], [at])
            self.put(mesh, p["mesh"], p["cell"], p["uv"], self.M.rigid(name, len(p["mesh"].vertices)), line=.024 if mesh == "Petals" else 0, angle=55)

    def old_head(self, found):
        """The Snaposaurus's own skull and antlers, where they are on its
        model. They take their places on its head and the change goes on with
        them: on its own model they couldn't turn or shrink one by one."""
        path = "models/plants/Snaposaurus.glb"
        skull = trimesh.load(path, process=False).geometry["Skull"]
        v, f = np.asarray(skull.vertices), np.asarray(skull.faces)
        uv = (np.asarray(skull.visual.uv) * (1, -1) + (0, 1)) * 4        # trimesh turns pictures over
        limb, jaw = np.array(found["Skull"]["limb"]), jaw_of(path, "Skull")
        cells = {at: name for name, at in self.t.atlas.at.items()}
        # Its bone has a colour of its own, which goes in a cell that the tree
        # doesn't use.
        n = self.t.atlas.img.shape[0] // 4
        old = np.asarray(skull.visual.material.baseColorTexture.convert("RGB"))
        spare = next(name for name in cells.values() if name not in {p["cell"] for p in self.t.pieces} | {"lid"} and name not in ("leaf", "skin", "pot", "soil"))
        x, y = self.t.atlas.at[spare]
        self.t.atlas.img[y * n:y * n + n, x * n:x * n + n] = old[:n, :n]

        def take(pick, grip, name):
            faces = f[pick[f].all(1)]
            cell = np.floor(uv[faces[:, 0]]).astype(int)
            for c in np.unique(cell, axis=0):
                mine = faces[(cell == c).all(1)]
                used = np.unique(mine)
                m = trimesh.Trimesh(v[used], np.searchsorted(used, mine), process=False)
                _, first, same = np.unique(np.round(m.vertices, 5), axis=0, return_index=True, return_inverse=True)
                m = trimesh.Trimesh(m.vertices[first], same.reshape(-1)[m.faces], process=False)
                m.update_faces(m.nondegenerate_faces())
                q = np.clip((uv[used][first] - c - .04) / .92, 0, 1)
                self.put(name, m, spare if tuple(c) == (0, 0) else cells[tuple(c)], q, grip(np.asarray(m.vertices)), line=.02, angle=50)

        for n_, each in enumerate(found["each"]):
            take(limb == n_, self.four(f"Antler{n_ + 1}", v[limb == n_]), "Antlers")
            self.about["antlers"].append(each)
        self.about["bow"] = found["bow"]
        for name, pick in (("OldHead", (limb < 0) & ~jaw), ("OldJaw", (limb < 0) & jaw)):
            take(pick, self.four(name, v[pick]), "OldSkull")


def jaw_of(path, name):
    """Which points of a mesh in a GLB follow the bone BoneJaw."""
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    info, blob = json.loads(data[20:20 + n]), data[28 + n:]
    at = next(m for m in info["meshes"] if m["name"] == name)["primitives"][0]["attributes"]["JOINTS_0"]
    at = info["accessors"][at]
    joints = np.frombuffer(blob, np.uint16, at["count"] * 4, info["bufferViews"][at["bufferView"]]["byteOffset"]).reshape(-1, 4)
    return joints[:, 0] == next(i for i, j in enumerate(info["skins"][0]["joints"]) if info["nodes"][j]["name"] == "BoneJaw")


def main(path, cache=None):
    made = []

    def model(atlas):
        made.append(Taker(atlas))
        T.mark = made[0].mark
        return made[0]

    T.Model = model
    if cache:
        os.makedirs(cache, exist_ok=True)
        T.blob = C.remembered(T.blob, cache)
    lighten()
    info = T.build(NUMBER, None)
    t = made[0]
    # The first twig from each root is the limb; the others grow on it.
    limbs = []
    for p in t.pieces:
        if p["kind"] == "twig" and not any(np.allclose(l["pivot"], p["crown"]) for l in limbs):
            around = (len(p["mesh"].vertices) - 2) // 9
            limbs.append({"pivot": p["crown"].tolist(), "points": np.asarray(p["mesh"].vertices)[:-2].reshape(9, around, 3).mean(1).tolist()})
    B = Builder(t)
    edged(t.atlas)
    B.trunk()
    B.ribs()
    B.clumps()
    B.crown(limbs)
    B.vines()
    B.ground()
    B.old_head(C.antlers(limbs))
    out = B.M.export(path, dict(B.about, height=info["height"], egg=t.trunk["egg"].tolist(), hips=float(t.trunk["hips"][1]), look=t.trunk["look"].T.reshape(-1).tolist(),
                                tail=T.curve(t.trunk["tail"], 13)[0].tolist(), strands={"R": t.trunk["strands"][1].tolist(), "L": t.trunk["strands"][-1].tolist()},
                                glow=t.extras["glow"], bark=dict(C.BARK, far=C.bark(t)), rows=[y for y, _ in ROWS], ribRows=RIB_ROWS, vineBones=VINE_BONES, bands=len(BANDS) + 1, cracks=CRACKS,
                                rest={n: np.round(m[:3, 3], 4).tolist() for n, m in B.M.bones}))
    print("triangles", out["triangles"], "bones", len(out["bones"]), {k: v["triangles"] for k, v in out["meshes"].items()})
    most = max(out["meshes"].values(), key=lambda m: m["triangles"])
    assert most["triangles"] <= 20000, "a mesh is over Roblox's limit"


if __name__ == "__main__":
    main(*sys.argv[1:3])
