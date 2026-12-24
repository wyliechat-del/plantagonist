"""Builds the Snaposauras Rex, the level 6 plant, as one bendy model that
moves (Wylie chose draft 7 with the legs closer to the ribs, 2026-12-24).
snaposauras_options.py draws it standing (its option 9) and this lays every
piece on bones where it stands, with fewer triangles.

Usage (from the repo root), then scripts/models/snaposauras_config.py:
  python3 scripts/models/build_snaposauras.py models/plants/Snaposauras.glb

Front is -Z, feet on y 0. It rests as it stands; Rules/SnaposaurasMotion
moves it. Meshes (each with a black keyline mesh "<name>Line"):
  Body    tail, trunk, ribs, hips, legs and feet
  Skull   the wooden head, its leaves and branches
  Petals
  Plant   the four arms, the four back vines, the mouth vines, leaf spines
  Hands   the four small mouths
  Glow    eyes and heart

Bones: Spine1.. (the tail's tip to the head), Pot (the hips), Chest, Bloom
(where the petals grow), Head, Jaw, Fin1.., LegR1.., FootR, ToesR,
Petal<k>_1.., Arm<k>_1.. (a small mouth's vine), Hand<k>, Trap<k>1 and 2,
Vine<k>_1.. (back), Tongue<k>_1.. (mouth vines). R is +X.
"""
import math
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree

import build_shrubosaurus as L4
import shrubosaurus_options as H
import snaposauras_options as U
from budteryx_options import curve, unit

NUMBER = 9
TOES_AT = .55                                    # the toes bend this far ahead of the ankle
ROWS = {"long": 6, "middle": 5, "short": 4}      # bones along a petal, by its length
STEPS = 20                                       # a petal's slope is kept at this many steps


def frames(points, across):
    """Bones at `points`, laid as Rules/SnaposaurasMotion lays them: y runs
    along the line, and x is carried from bone to bone."""
    n, out, x = len(points), [], np.array(across, float)
    for i in range(n):
        k = min(max(i, 1), n - 2)
        y = unit(points[k + 1] - points[k - 1])
        x = unit(x - y * (x @ y))
        m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, y, np.cross(x, y), points[i]
        out.append(m)
    return out


class Rig:
    """Lays the pieces that snaposauras_options draws on bones."""
    line = 1.0

    def start(self, M):
        self.M, self.chains, self.fins = M, {}, []
        self.petals, self.legs = [], {}

    # ---- What the next pieces belong to ----
    def use(self, kind, name, *a, **k):
        getattr(self, "use_" + kind)(name, *a, **k)

    def use_rigid(self, name, at=None, axes=None, **more):
        if at is not None and name not in self.M.bone_at:
            m = np.eye(4)
            m[:3, :3] = np.stack([unit(np.array(v, float)) for v in axes], 1)
            m[:3, 3] = at
            self.M.bone(name, m)
            if "share" in more:
                self.fins.append(more["share"])
        self.now = lambda m, uv: self.M.rigid(name, len(m.vertices))
        self.group = {"Head": "Skull", "Jaw": "Skull"}.get(name, "Plant" if name[:3] in ("Fin", "Han") else "Body")

    def use_chain(self, name, line=None, count=None, share=False, joint=None, foot=None):
        if line is not None and name not in self.chains:
            points = line[np.round(np.linspace(0, len(line) - 1, count)).astype(int)]
            for i, m in enumerate(frames(points, (1, 0, 0))):
                self.M.bone(f"{name}{i + 1}", m)
            self.chains[name] = count, cKDTree(line), len(line) - 1
            if joint is not None:
                self.legs[name[3:]] = {"joint": joint, "foot": foot}
        count, tree, last = self.chains[name]
        self.now = lambda m, uv: self.M.along_chain(name, count, uv[:, 0] if share else tree.query(m.vertices)[1] / last)
        self.group = "Plant" if share else "Body"

    def use_foot(self, name, foot):
        for bone, at in (("Foot", foot), ("Toes", foot + (0, .06, -TOES_AT))):
            m = np.eye(4)
            m[:3, 3] = at
            self.M.bone(bone + name, m)

        def skin(m, uv):
            f = np.clip((foot[2] - m.vertices[:, 2] - TOES_AT + .2) / .4, 0, 1)
            return np.tile([self.M.bone_at["Foot" + name], self.M.bone_at["Toes" + name]], (len(f), 1)), np.c_[1 - f, f]
        self.now, self.group = skin, "Body"

    def petal(self, k, turn, way, long, lean, up, ring, stretch):
        """The next piece is petal k: its bones, from its foot to its tip."""
        slope = L4.lean_at(lean, (np.arange(STEPS) + .5) / STEPS)
        count = ROWS["long" if long > 3.3 else "middle" if long > 2 else "short"]
        a, e = math.radians(way), np.radians(slope)
        far, high = np.r_[0, np.cumsum(np.cos(e))] * long / STEPS, np.r_[0, np.cumsum(np.sin(e))] * long / STEPS
        at = np.linspace(0, STEPS, count)
        far, high = ring + np.interp(at, range(STEPS + 1), far), up + np.interp(at, range(STEPS + 1), high)
        points = trimesh.transform_points(np.c_[math.sin(a) * far, high, -math.cos(a) * far], turn)
        side = turn[:3, :3] @ (math.cos(a), 0, math.sin(a))
        for i, m in enumerate(frames(points, side)):
            self.M.bone(f"Petal{k + 1}_{i + 1}", m)
        self.petals.append({"way": way, "long": long, "up": up, "ring": ring, "count": count, "slope": slope.tolist()})
        self.stretch, self.turn = stretch, turn.copy()
        self.now = lambda m, uv: self.M.along_chain(f"Petal{k + 1}_", count, uv[:, 1])
        self.group = "Petals"

    def hand(self, k, o):
        rest = self.M.bones[self.M.bone_at[f"Hand{k}"]][1]
        for n in (1, 2):
            self.M.bone(f"Trap{k}{n}", rest)
        L4.HAND = o["trap"] * 1.5
        L4.hand(self.M, str(k))

    # ---- For snaposauras_options.add ----
    def mesh(self, name, cell):
        return "Glow" if name == "Glow" else self.group

    def skin(self, m, uv):
        return self.now(m, np.asarray(uv))

    def finish(self, path, extras):
        at = self.M.bone_at
        bones = self.M.bones
        bloom = bones[at["Bloom"]][1]
        inside = np.linalg.inv(bloom) @ self.turn
        legs = {n: {"joint": np.asarray(leg["joint"]).tolist(), "foot": np.asarray(leg["foot"]).tolist()} for n, leg in self.legs.items()}
        glow = [[*g, "Chest" if i == 0 else "Head"] for i, g in enumerate(extras.pop("glow"))]
        return self.M.export(path, dict(
            extras, glow=glow, legs=legs, petals=self.petals, stretch=self.stretch, petalsAt=inside[:3, 3].tolist(), fins=self.fins, toesAt=TOES_AT,
            count={n: c[0] for n, c in self.chains.items()},
            rest={n: np.round(m, 5).T.reshape(-1).tolist() for n, m in bones}))


def lighten():
    """Fewer triangles than the still figures, for the game."""
    fine_tube, fine_along, fine_skirt, fine_ball = U.tube, U.along, H.skirt, trimesh.creation.uv_sphere

    def tube(points, radius, sections=9, count=None, smooth=True):
        if smooth and count is None:
            count = int(np.clip(np.linalg.norm(np.diff(np.array(points, float), axis=0), axis=1).sum() / .07, 12, 150)) * 1.3
        few = max(6, round((count or 0) * .27))
        return fine_tube(points, radius, sections=max(4, round(sections * .55)), count=few, smooth=smooth)

    U.tube = tube
    U.along = lambda *a, **k: fine_along(*a, **{**k, "sections": 6, "count": 8})
    H.skirt = lambda way, long, *a, **k: fine_skirt(way, long, *a, **{**k, "n": 13 if long > 2 else 9, "k": 7})
    trimesh.creation.uv_sphere = lambda radius=1, count=None, **k: fine_ball(radius=radius, count=[max(6, round(count[0] * .5)), max(8, round(count[1] * .5))], **k)
    L4.HAND_DETAIL = {"lobe": (9, 6), "tooth": (4, 4), "bulb": [8, 10], "throat": [10, 14]}
    k = U.WoodSkull(U.OPTIONS[NUMBER]["skull3"])
    U.SKULLS[NUMBER] = k, k.part(True, 4200), k.part(False, 2300)


if __name__ == "__main__":
    lighten()
    info = U.build(NUMBER, "shut", sys.argv[1], Rig())
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
