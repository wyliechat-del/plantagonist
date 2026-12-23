"""Builds Saplodocus, the level 3 plant, as one bendy model that moves (Wylie
chose option 3, then two rounds of edits; 2026-12-23). The shapes are the ones
drawn by saplodocus_options.py; this lays them on bones.

Usage (from the repo root):
  python3 scripts/models/build_saplodocus.py models/plants/Saplodocus.glb
  python3 scripts/models/saplodocus_config.py

Front is -Z. At rest the hips are HIP over y 0 and the legs, neck, arms and
tail lie straight: it isn't a pose to look at. Rules/SaplodocusMotion moves it.

Meshes (each with a black keyline mesh "<name>Line"):
  Plant   neck, legs, arms, petals, leaves
  Vines   the body's vines, and the brown ones wound round everything
  Hands   the two fly traps
  Eyes    eyeballs, and Lids: both hidden while it bites
  Teeth   the petals' teeth and the throat, hidden while the petals are shut
  Plug    a red disc behind the shut lips, so nobody sees into the head

Bones: Pot (the body), Neck1.., Head (the middle of the flower), Petal1.. (the
collar behind it), Bud<petal>_<row>_<column>, EyeR/L, LidR/L, UnderR/L,
LegR1.., ArmR1.., HandR, TrapR1 (upper lobe), TrapR2 (lower), Tail1..,
Chest<leaf>_1.. (the big chest leaves). R is +X.
"""
import math
import sys

import numpy as np
import trimesh
from trimesh.transformations import rotation_matrix

import budteryx_options as B
import build_seedling as S
import saplodocus_options as P
from build_budteryx import at, turn_vector
from saplodocus_options import spike, tube
from skin_kit import Atlas, Model, bent_strip

rad = math.radians
O = P.OPTIONS[6]
LINE = .02
HIP = 0.9                                   # the body leans about this height
MIDDLE = np.array([0, HIP, .05])
CHEST = HIP + 0.32                          # where the neck starts
HEAD_AT = np.array([0, 7.6, 0.0])
NECK_LEN, NECK_N = 4.1, 13
LEG_LEN, LEG_N, LEG_AT = 3.85, 12, np.array([0.36, HIP - .22, 0])  # under the neck: the game measures the model by both
ARM_LEN, ARM_N, ARM_AT = 2.15, 8, np.array([0.38, HIP + .40, -.12])
TAIL_LEN, TAIL_N, TAIL_AT = 4.1, 12, np.array([0, HIP + .04, .70])
CHEST_N = 4                                 # bones along each chest leaf
SEPALS = 5
# Where the bones are along each petal (0 its foot, 1 its tip): closest where
# the lip curls.
ROWS = np.array([0, .25, .5, .72, .81, .90, 1])
ACROSS = [(-1, -.5, 0, .5, 1)] + [(-1, 0, 1)] * 4
EYE_ROW = 2                                 # the eyes follow this row of the top petal
PLUG_AT = .70                               # how far along the petals the red disc is
HAND = O["hand_size"] * 1.5
# The chest leaves: degrees round from the front, out from the body and up it,
# length, half width.
LEAVES = [(-36, .96, .16, 1.30, .38), (36, .96, .16, 1.30, .38), (-76, .98, .24, 1.10, .32), (76, .98, .24, 1.10, .32), (0, .88, .42, 1.50, .47)]


def lobe(upper, along=15, out=8):
    """Half a fly trap, its hinge along X through the origin and its mouth
    towards -Z, folded shut: the sheet's places, (along the hinge, out)."""
    way = 1 if upper else -1
    u, q = np.meshgrid(np.linspace(-1, 1, along), np.linspace(0, 1, out), indexing="ij")
    wide = np.sqrt(np.clip(1 - np.abs(u) ** 2.6, 0, 1)) * .62 + .03
    dome = .24 * np.sin(np.pi * np.clip(q * .97, 0, 1)) * (1 - .6 * u * u)
    return np.stack([.60 * u, way * (dome + .004), .05 - wide * q], -1) * HAND, u


def build():
    atlas = Atlas()
    P.paint(atlas, O)
    M = Model(atlas)
    bud = P.Bud(O)
    yawning = P.Bud(dict(O, **O["yawn"]))
    # The poses of a petal: shut, open and yawning.
    POSES = {"shut": (bud, False), "open": (bud, True), "yawn": (yawning, True)}

    # ---- Bones ----
    M.bone("Pot", at((0, 0, 0)))
    M.chain("Neck", (0, CHEST, 0), (0, 1, 0), (1, 0, 0), NECK_LEN, NECK_N)
    M.bone("Head", at(HEAD_AT))
    M.chain("Tail", TAIL_AT, (0, 0, 1), (1, 0, 0), TAIL_LEN, TAIL_N)
    for n, s in (("R", 1), ("L", -1)):
        M.chain("Leg" + n, LEG_AT * (s, 1, 1), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        # Local Z up, so the arm's leaf grows on its top.
        M.chain("Arm" + n, ARM_AT * (s, 1, 1), (s, 0, 0), (0, 0, -s), ARM_LEN, ARM_N)
        wrist = P.facing((s, 0, 0), at=ARM_AT * (s, 1, 1) + (s * (ARM_LEN + .04), 0, 0))
        for name in (f"Hand{n}", f"Trap{n}1", f"Trap{n}2"):
            M.bone(name, wrist)
    leaves = []
    for k, (a, far, up, long, _) in enumerate(LEAVES):
        out = np.array([math.sin(rad(a)), 0, -math.cos(rad(a))])
        side = np.array([math.cos(rad(a)), 0, math.sin(rad(a))])
        base = MIDDLE + out * np.array(O["radius"]) * far + (0, up, 0)
        # Straight out from the chest: the motion hangs it down.
        M.chain(f"Chest{k + 1}_", base, out, side, long, CHEST_N)
        leaves.append({"at": base.tolist(), "turn": a, "long": long})
    sepals = []
    for k in range(SEPALS):
        a = k / SEPALS * 2 * math.pi + math.pi / 2
        out = np.array([math.cos(a), math.sin(a), 0])
        m = np.eye(4)
        m[:3, 1], m[:3, 2] = out, (0, 0, 1)
        m[:3, 0] = np.cross(m[:3, 1], m[:3, 2])
        m[:3, 3] = HEAD_AT + (0, .02, .48) + out * .06
        sepals.append(m)
        M.bone(f"Petal{k + 1}", m)

    # Petals: each bone's place from the one it follows (towards the root, or
    # towards the middle), in each pose.
    petals, grids = [], []
    for k, petal in enumerate(P.LOOK["petals"]):
        qs = ACROSS[k]
        mid = len(qs) // 2
        grid = {}
        for pose, (shape, spread) in POSES.items():
            for i, along in enumerate(ROWS):
                for j, q in enumerate(qs):
                    # Just inside the ends, where the surface has a direction.
                    m = shape.frame(petal, spread, np.clip(along, .012, .985), q * .98)
                    y, z = m[:3, 1], m[:3, 2]
                    x = B.unit(np.cross(y, z))
                    m[:3, 0], m[:3, 2] = x, np.cross(x, y)
                    grid[pose, i, j] = m
        order = [(i, mid, None if i == 0 else (i - 1, mid)) for i in range(len(ROWS))]
        for i in range(len(ROWS)):
            order += [(i, j, (i, j - 1)) for j in range(mid + 1, len(qs))]
            order += [(i, j, (i, j + 1)) for j in range(mid - 1, -1, -1)]
        rows = []
        for i, j, parent in order:
            entry = {"name": f"Bud{k + 1}_{i + 1}_{j + 1}", "parent": f"Bud{k + 1}_{parent[0] + 1}_{parent[1] + 1}" if parent else "Head",
                     "row": i + 1, "middle": j == mid}
            for pose in POSES:
                m = grid[pose, i, j]
                local = np.linalg.inv(grid[(pose, *parent)]) @ m if parent else m
                entry[pose] = [*local[:3, 3], *turn_vector(local, None if pose == "shut" else np.array(entry["shut"][3:]))]
            rows.append(entry)
            M.bone(entry["name"], at(HEAD_AT) @ grid["shut", i, j])
        petals.append(rows)
        grids.append(grid)

    def on_petal(k, s, q):
        """Weights for points at (s, q) on petal k."""
        return M.across_grid(f"Bud{k + 1}_", len(ROWS), ACROSS[k], np.interp(s, ROWS, np.linspace(0, 1, len(ROWS))), q)

    # Eyes on the top petal, each following one of its bones: sunk into it, and
    # on top of it in a yawn, shut.
    e = P.LOOK["eye"]
    eyes = {}
    for n, s in (("R", 1), ("L", -1)):
        q = -s * e["q"]
        j = 1 if q < 0 else 3
        entry = {"follows": f"Bud1_{EYE_ROW + 1}_{j + 1}"}
        for pose, share, across, lift in (("shut", e["s"], q, -.38), ("yawn", .40, -s * .52, 1.05)):
            shape, spread = POSES[pose]
            f = shape.frame(P.LOOK["petals"][0], spread, share, across)
            up = f[:3, 2] * (1 if f[1, 2] > 0 else -1)
            look = B.unit(B.FRONT * .95 + up * .55 + np.array([.22 * s, -.25, 0]))
            place = P.facing(look, at=f[:3, 3] + up * e["r"] * lift, roll=e["tilt"] * s)
            local = np.linalg.inv(grids[0][pose, EYE_ROW, j]) @ place
            entry["place" if pose == "shut" else pose] = [*local[:3, 3], *turn_vector(local, np.array(entry["place"][3:]) if pose == "yawn" else None)]
            if pose == "shut":
                rest = at(HEAD_AT) @ place
        for part in ("Eye", "Lid", "Under"):
            M.bone(part + n, rest)
        eyes[n] = entry
        for name, m, cell, uv, line in B.eye(P.LOOK, s):
            bone = "Eye" if name == "Eyes" else "Lid" if m.vertices[:, 1].mean() > 0 else "Under"
            m = m.copy()
            m.apply_transform(rest)
            M.add("Eyes" if name == "Eyes" else "Lids", m, cell, uv, M.rigid(bone + n, len(uv)), line, angle=60)

    # ---- Shapes ----
    def strip_on(mesh, name, count, length, width, thick, fold, cell, n, sections=10, line=LINE):
        """A leaf or stem along a row of bones. width, thick: (share, size)."""
        s = np.linspace(0, 1, n)
        m, across = bent_strip(s * length, np.interp(s, *zip(*width)), np.interp(s, *zip(*thick)), fold, sections=sections)
        share = m.vertices[:, 1] / length
        m.apply_transform(M.bones[M.bone_at[f"{name}1"]][1])
        m.fix_normals()
        uv = np.c_[share, np.abs(across)] if cell == "petal" else np.c_[share * 0, share] if cell == "neck" else np.c_[share, across * .5 + .5]
        M.add(mesh, m, cell, uv, M.along_chain(name, count, share), line, angle=60)

    def wrap(name, count, length, width, thick, s0, s1, turns, r, brown, start=0.0):
        """A thin vine wound round a stem, following its bones."""
        q = np.linspace(s0, s1, int(abs(turns) * 9))
        a = start + (q - s0) / (s1 - s0) * turns * 2 * math.pi
        w, h = np.interp(q, *zip(*width)) + r * .55, np.interp(q, *zip(*thick)) + r * .55
        line = np.stack([w * np.cos(a), q * length, h * np.sin(a)], -1)
        m, uv, _ = tube(line, [(0, r * .35), (.08, r), (.9, r), (1, r * .3)], sections=5, smooth=False)
        share = m.vertices[:, 1] / length
        m.apply_transform(M.bones[M.bone_at[f"{name}1"]][1])
        m.fix_normals()
        M.add("Vines", m, "pot" if brown else "petal", uv, M.along_chain(name, count, share), LINE, angle=80)

    def sprig(points, w, side, skin, fold=.2):
        """One of the little leaves. skin: gives its weights from its size."""
        g = O["sprig"]
        points = [np.array(points[0], float)] + [np.array(points[0]) + np.array(p, float) * g for p in points[1:]]
        m, share, across = P.along(points, [(0, .03), (.5, w * g), (1, .01)], [(0, .03), (1, .012)], side, fold, sections=6, count=7)
        M.add("Plant", m, "leaf", np.c_[share, across * .5 + .5], skin(len(share)), .016, angle=60)

    def on(name, count, share):
        return lambda n: M.along_chain(name, count, np.full(n, share))

    round_neck = [(0, .29), (.16, .20), (.42, .15), (.85, .135), (1, .17)]
    strip_on("Plant", "Neck", NECK_N, NECK_LEN, round_neck, round_neck, 0, "neck", 26)
    wrap("Neck", NECK_N, NECK_LEN, round_neck, round_neck, .10, .84, 5, .052, True)
    half = [(0, .31), (.15, .29), (.4, .20), (.62, .21), (.8, .31), (.92, .17), (1, .02)]
    thick = [(0, .29), (.4, .15), (.8, .07), (1, .015)]
    arm = [(0, .13), (.3, .105), (.9, .085), (1, .12)]
    for n, s in (("R", 1), ("L", -1)):
        leg = LEG_AT * (s, 1, 1)
        strip_on("Plant", "Leg" + n, LEG_N, LEG_LEN, half, thick, 0, "leg", 30)
        wrap("Leg" + n, LEG_N, LEG_LEN, half, thick, .04, .46, 4.4, .075, True, start=s)
        wrap("Leg" + n, LEG_N, LEG_LEN, half, thick, .05, .36, -2.2, .052, True, start=2)
        for q, w in ((.47, 1), (.40, -1)):
            sprig([leg - (0, q * LEG_LEN, 0), (.20 * s * w, .06, .05), (.42 * s * w, -.10, -.05)], .11, (0, 0, 1), on("Leg" + n, LEG_N, q))
        strip_on("Plant", "Arm" + n, ARM_N, ARM_LEN, arm, arm, 0, "petal", 18, sections=8)
        wrap("Arm" + n, ARM_N, ARM_LEN, arm, arm, .04, .72, 4, .042, True)
        sprig([ARM_AT * (s, 1, 1) + (s * .6 * ARM_LEN, .05, 0), (0, .20, .08), (.05 * s, .38, .02)], .10, (1, 0, 0), on("Arm" + n, ARM_N, .6))
        # The hands.
        place = M.bones[M.bone_at["Hand" + n]][1]
        m = trimesh.creation.icosphere(subdivisions=1, radius=.13)
        m.apply_transform(place)
        M.add("Hands", m, "skin", np.full((len(m.vertices), 2), (.52, .1)), M.rigid("Hand" + n, len(m.vertices)), LINE, angle=80)
        # A dark throat over the arm's end, small enough to fit the shut trap.
        m = trimesh.creation.uv_sphere(radius=1, count=[8, 14])
        m.merge_vertices()
        edge = np.hypot(m.vertices[:, 0], m.vertices[:, 1])
        m.vertices = m.vertices * (.30, .18, .055) + (0, 0, -.12)
        m.apply_transform(place)
        M.add("Hands", m, "soil", np.c_[edge * 0 + .5, .02 + .10 * edge], M.rigid("Hand" + n, len(edge)), 0, angle=80)
        for k, upper in ((1, True), (2, False)):
            bone, way = f"Trap{n}{k}", 1 if upper else -1
            grid, u = lobe(upper)
            m, g, first = B.sheet(grid, .028)
            # Which side faces the other lobe.
            size = len(first) // 2
            inner = (first > .5) == (m.vertices[:size, 1].mean() * way < m.vertices[size:, 1].mean() * way)
            rim = np.clip(g[:, 1] * .5 + .5, 0, 1)
            m.apply_transform(place)
            all_in = inner[m.faces].all(1)
            for face, cell in ((all_in, "soil"), (~all_in, "skin")):
                used, faces = np.unique(m.faces[face], return_inverse=True)
                piece = trimesh.Trimesh(m.vertices[used], faces.reshape(-1, 3), process=False)
                uv = np.c_[rim * 0 + .5, .35 + rim * .6] if cell == "soil" else np.c_[rim * 0 + .52, rim * .3]
                M.add("Hands", piece, cell, uv[used], M.rigid(bone, len(used)), LINE if cell == "skin" else 0, angle=60)
            # Lashes, the lower ones between the upper ones when it is shut.
            for x in np.linspace(-.86, .86, 9) if upper else np.linspace(-.75, .75, 8):
                p = np.array([np.interp(x, u[:, 0], grid[:, -1, c]) for c in range(3)])
                t, uv = spike(p, np.array([.35 * x, way * -.05, -1]), (0, -way * .9, 0), .30 * HAND * (1 - .35 * abs(x)), .032)
                t.apply_transform(place)
                M.add("Hands", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], M.rigid(bone, len(uv)), .008, angle=80, face=(0, .6, -.8))

    # The tail: a vine that ends in a leaf.
    vine = [(0, .34), (.3, .20), (.68, .10), (.8, .06), (1, .03)]
    strip_on("Plant", "Tail", TAIL_N, TAIL_LEN, vine, vine, 0, "petal", 28)
    share = np.linspace(.78, 1, 14)
    m, across = bent_strip(share * TAIL_LEN, np.interp(share, [.78, .81, .85, .89, .94, 1], [.03, .16, .30, .34, .24, .01]), np.interp(share, [.78, 1], [.05, .014]), .15, sections=10)
    share = m.vertices[:, 1] / TAIL_LEN
    # Turned round the stem, so the leaf shows from the side.
    m.apply_transform(M.bones[M.bone_at["Tail1"]][1] @ rotation_matrix(rad(-75), (0, 1, 0)))
    m.fix_normals()
    M.add("Plant", m, "leaf", np.c_[(share - .78) / .22, across * .5 + .5], M.along_chain("Tail", TAIL_N, share), LINE, angle=60)
    wrap("Tail", TAIL_N, TAIL_LEN, vine, vine, .03, .74, 6, .055, True)

    # The body: vines twisted like a rope from neck to tail, round a core.
    size = np.array(O["radius"])
    m = trimesh.creation.icosphere(subdivisions=2)
    m.vertices = m.vertices * size * .93 + MIDDLE
    M.add("Vines", m, "petal", np.full((len(m.vertices), 2), .5), M.rigid("Pot", len(m.vertices)), 0, angle=60)
    for i in range(8):
        points = []
        for q in np.linspace(-1, 1, 18):
            r = math.sqrt(max(1 - (q * .94) ** 2, 0)) * .82 + .16
            b = 2 * math.pi * i / 8 + q * 2.4
            points.append(MIDDLE + (math.cos(b) * size[0] * r, math.sin(b) * size[1] * r + .30 * max(-q, 0) ** 2, q * (size[2] + .12)))
        m, uv, _ = tube(points, [(0, .07), (.2, .17), (.5, .24), (.8, .17), (1, .07)], sections=8, count=20)
        M.add("Vines", m, "pot" if i % 2 else "petal", uv, M.rigid("Pot", len(uv)), LINE, angle=80)
    for i in range(5):
        # Round the sides and back, clear of the big chest leaves.
        a = 1.85 + .65 * i
        y = -.15 - .1 * (i % 2)
        out = np.array([math.sin(a) * math.sqrt(1 - y * y), y, -math.cos(a) * math.sqrt(1 - y * y)])
        p = MIDDLE + size * 1.0 * out
        out = B.unit(p - MIDDLE)
        side = np.cross(out, (0, 1, 0))
        sprig([p, out * .32 + (0, .10, 0), out * .52 + side * .12 + (0, .02, 0)], .12, side, lambda n: M.rigid("Pot", n), fold=.25)
    for k, (_, _, _, long, w) in enumerate(LEAVES):
        strip_on("Plant", f"Chest{k + 1}_", CHEST_N, long, [(0, .10), (.3, w * .8), (.55, w), (.8, w * .62), (1, .01)], [(0, .05), (1, .014)], -.18, "leaf", 14)

    # Petals, their teeth and the collar behind them.
    for k, petal in enumerate(P.LOOK["petals"]):
        # More rows where the lip curls.
        s = np.interp(np.linspace(0, 1, 27), [0, .55, 1], [0, .70, 1])
        s, q = np.meshgrid(s, np.linspace(-1, 1, 13), indexing="ij")
        m, g, first = B.sheet(bud.shut(petal, s, q), .034)
        m.apply_translation(HEAD_AT)
        along = np.r_[s.ravel(), s.ravel()]
        x = np.clip(g[:, 1] * .5 + .5, .02, .98) * .5
        M.add("Plant", m, "bud", np.c_[np.where(first > .5, .5 + x, x), along], on_petal(k, along, g[:, 1]), LINE, angle=55)
        for share, across, far in P.rows(O["teeth"], k):
            # Placed as it stands in the open petal, then carried back by the
            # bones to the shut one, which is how the model rests.
            f = bud.frame(petal, True, share, across)
            way = f[:3, 2] - f[:3, 1] * .25
            t, uv = spike(f[:3, 3] + f[:3, 2] * .02, way, -f[:3, 1], far, .044 + far * .06)
            joints, weights = on_petal(k, np.array([share]), np.array([across]))
            carry = sum(w * at(HEAD_AT) @ grids[k]["shut", *petal_cell(M, j)] @ np.linalg.inv(grids[k]["open", *petal_cell(M, j)]) for j, w in zip(joints[0], weights[0]) if w > 0)
            # The nearest whole turn, so the tooth keeps its shape.
            a, _, b = np.linalg.svd(carry[:3, :3])
            home = trimesh.transform_points([f[:3, 3]], carry)[0]
            carry[:3, :3] = a @ np.diag([1, 1, np.linalg.det(a @ b)]) @ b
            carry[:3, 3] = home - carry[:3, :3] @ f[:3, 3]
            t.apply_transform(carry)
            M.add("Teeth", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], (np.repeat(joints, len(uv), 0), np.repeat(weights, len(uv), 0)), .008, angle=80, face=(0, .6, -.8))
    head = lambda m: M.rigid("Head", len(m.vertices))
    a = np.linspace(0, 2 * math.pi, 21)
    m, uv, _ = tube([(math.cos(b) * .40, .05 + math.sin(b) * .36, .10) for b in a], [(0, .075), (1, .075)], sections=6, smooth=False)
    m.apply_translation(HEAD_AT)
    M.add("Teeth", m, "soil", np.c_[uv[:, 0], uv[:, 0] * 0 + .85], head(m), LINE, angle=60)
    m = trimesh.creation.uv_sphere(radius=1, count=[8, 18])
    m.merge_vertices()
    deep = np.clip(np.hypot(m.vertices[:, 0] * .42, m.vertices[:, 1] * .38) * 1.6 - .1, 0, 1)
    m.vertices = m.vertices * (.42, .38, .12) + (0, .05, .05) + HEAD_AT
    M.add("Teeth", m, "soil", np.c_[deep * 0 + .5, deep], head(m), 0, angle=60)
    for b in a[:-1:2]:
        out = np.array([math.cos(b), math.sin(b), 0])
        t, uv = spike(out * (.37, .33, 0) + (0, .05, .06), -out + B.FRONT * .7, -out, .17, .04)
        t.apply_translation(HEAD_AT)
        M.add("Teeth", t, "tooth", np.c_[uv[:, 1], uv[:, 0]], head(t), .008, angle=80, face=(0, .6, -.8))
    # The disc behind the lips, a little hollow.
    q = np.linspace(-1, 1, 81)
    around = np.vstack([bud.shut(petal, np.full_like(q, PLUG_AT), q) for petal in P.LOOK["petals"]])
    centre = (around.max(0) + around.min(0)) / 2
    reach = (around.max(0) - around.min(0))[:2] / 2
    m = trimesh.creation.icosphere(subdivisions=2)
    deep = np.clip(1.25 - .9 * np.sqrt(np.clip(1 - m.vertices[:, 0] ** 2 - m.vertices[:, 1] ** 2, 0, 1)), 0, 1)
    m.vertices = m.vertices * (*(reach * .96), .03) + centre + HEAD_AT
    M.add("Plug", m, "soil", np.c_[deep * 0 + .5, deep], head(m), 0, angle=80)
    for k, rest in enumerate(sepals):
        points = [(0, 0, 0), (0, .28, .06), (0, .50, -.10), (0, .54, -.30)]
        m, share, across = P.along(points, [(0, .12), (.5, .27), (.85, .20), (1, .04)], [(0, .05), (1, .02)], (1, 0, 0), .2, sections=6, count=9)
        m.apply_transform(rest)
        m.fix_normals()
        M.add("Plant", m, "leaf", np.c_[share, across * .5 + .5], M.rigid(f"Petal{k + 1}", len(share)), .018, angle=70)

    extras = {
        "size": {"soilY": CHEST, "potHeight": HIP + .5, "neckLength": NECK_LEN, "legLength": LEG_LEN, "legAt": LEG_AT.tolist(),
                 "leafLength": 1, "tongueLength": 1, "armLength": ARM_LEN, "tailLength": TAIL_LEN, "hip": HIP},
        "count": {"neck": NECK_N, "leg": LEG_N, "arm": ARM_N, "petal": SEPALS, "tail": TAIL_N, "row": len(ROWS), "chest": CHEST_N, "leaf": 0, "tongue": 0},
        "tailAt": TAIL_AT.tolist(), "armAt": ARM_AT.tolist(),
        "chest": leaves, "eyes": eyes, "buds": petals,
        "rest": {n: np.round(m, 5).T.reshape(-1).tolist() for n, m in M.bones},
    }
    return M, extras


def petal_cell(M, joint):
    """The row and column of a petal's bone."""
    _, row, column = M.bones[joint][0].split("_")
    return int(row) - 1, int(column) - 1


if __name__ == "__main__":
    # Spikes with fewer faces: there are over a hundred of them.
    whole = P.tube
    P.tube = lambda points, radius, sections=9, **more: whole(points[::2] if sections == 6 and len(points) == 5 else points, radius, 4 if sections == 6 and len(points) == 5 else sections, **more)
    model, extras = build()
    info = model.export(sys.argv[1], extras)
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
