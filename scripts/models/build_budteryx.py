"""Builds Budteryx, the level 2 plant, as one bendy model that moves (Wylie
chose option 3, then draft 2 with a longer tail; 2026-12-22). The shapes are
the ones drawn by budteryx_options.py; this lays them on bones.

Usage (from the repo root):
  python3 scripts/models/build_budteryx.py models/plants/Budteryx.glb
  python3 scripts/models/budteryx_config.py

Front is -Z. At rest the hips are HIP over y 0 and the legs, neck, arms, tail
and stalk lie straight: it isn't a pose to look at. Rules/BudteryxMotion
moves it.

Meshes (each with a black keyline mesh "<name>Line"):
  Plant   body, neck, legs, arms, tail, petals
  Eyes    eyeballs, and Lids: both hidden while the petals are open
  Mouth   the inner mouth and its stalk, hidden while the petals are shut
  Pot     the two pot shards of the lap-lap
  Flaps   two flaps inside the shut petals that meet in a smile, so nobody
          sees into the head; hidden while the petals are open

Bones: Pot (the body), Neck1.., Head (the middle of the flower), Petal1.. (the
little leaves behind it), Bud<petal>_<row>_<column>, Stalk1.., Mouth, Jaw,
Tongue1.., EyeR/L, LidR/L, UnderR/L, LegR1.., LeafR<row>_<column> (arms),
Tail1.., Roots, ShardFront, ShardBack, FlapTop, FlapLow. R is +X.
"""
import math
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation
from trimesh.transformations import euler_matrix, rotation_matrix

import build_seedling as S
import budteryx_options as B
from skin_kit import Atlas, Model, bent_strip

rad = math.radians
O = B.OPTIONS[5]
HIP = 0.9                                   # the body leans about this height
CHEST = HIP + 0.55                          # where the neck and arms start
HEAD_AT = np.array([0, 7.0, 0.0])
NECK_LEN, NECK_N = 3.4, 12
LEG_LEN, LEG_N, LEG_AT = 4.0, 12, np.array([0.30, HIP, 0.0])
LEAF_LEN, LEAF_N, LEAF_WIDE, LEAF_FOLD = 2.5, 7, 0.40, 0.28
TAIL_LEN, TAIL_N, TAIL_AT = 3.55, 9, np.array([0, HIP + 0.02, 0.22])
STALK_LEN, STALK_N = 2.2, 8
TONGUE_LEN, TONGUE_N = 0.80, 5
SMALL = O["mouth"]
MOUTH_AT = HEAD_AT + (0, 0.05, -4.0)
SEPALS = 6
ROWS = 5                                    # bones along each petal
# Bones across: more on the top petal, which wraps furthest round.
ACROSS = [(-1, -.5, 0, .5, 1)] + [(-1, 0, 1)] * 4
# The upper lid turns from open to 14 degrees wider. Shut is 46 the other way,
# but what that needs of its back isn't kept: it would show inside the head.
# A second skin just under it, that stays still, is there when it shuts; it
# starts this many degrees further back.
LID_TURNS = (0, 14)
UNDER_LID = 16
# The flaps: how far along the petals they are (0 to 1), how high the corners of
# the smile are (degrees), how low its middle, and how far they bulge forwards.
FLAP_AT, SMILE_CORNER, SMILE_LOW, FLAP_BULGE = 0.68, 14, -0.13, 0.16
EYE_ROW = 2                                 # the row of the top petal the eyes follow


def at(p):
    m = np.eye(4)
    m[:3, 3] = p
    return m


def turn_vector(m, near=None):
    """A turn as an axis times an angle (radians). The same turn can be
    written the other way round: `near` picks the one closest to it."""
    v = Rotation.from_matrix(m[:3, :3]).as_rotvec()
    angle = np.linalg.norm(v)
    if near is not None and angle > 1e-6:
        other = v * (1 - 2 * math.pi / angle)
        if np.linalg.norm(other - near) < np.linalg.norm(v - near):
            v = other
    return v


def build():
    # Fewer triangles for the inner mouth: it is small.
    whole = S.blob
    S.blob = lambda field, lo, hi, step, faces: whole(field, lo, hi, step, faces // 2)
    atlas = Atlas()
    B.paint(atlas, O)
    M = Model(atlas)
    bud = B.Bud(O)

    # ---- Bones ----
    M.bone("Pot", at((0, 0, 0)))
    M.bone("Roots", at((0, HIP - .35, .05)))
    M.bone("ShardFront", at((0, HIP + .3, -.85)))
    M.bone("ShardBack", at((0, HIP + .3, .85)))
    M.chain("Neck", (0, CHEST, 0), (0, 1, 0), (1, 0, 0), NECK_LEN, NECK_N)
    M.bone("Head", at(HEAD_AT))
    M.bone("Mouth", at(MOUTH_AT))
    M.bone("Jaw", at(MOUTH_AT + S.JAW_HINGE * SMALL))
    M.chain("Stalk", HEAD_AT + (0, .02, -1.6), (0, 0, -1), (1, 0, 0), STALK_LEN, STALK_N)
    M.chain("Tongue", MOUTH_AT + (0, -.09, -.25), (0, 0, -1), (1, 0, 0), TONGUE_LEN, TONGUE_N)
    M.chain("Tail", TAIL_AT, (0, 0, 1), (1, 0, 0), TAIL_LEN, TAIL_N)
    leaf_width = lambda q: LEAF_WIDE * np.interp(q, [0, .1, .28, .52, .78, .93, 1], [.24, .30, .80, 1, .65, .24, .02])
    arm_rows = np.linspace(0, 1, LEAF_N)
    for n, s in (("R", 1), ("L", -1)):
        M.chain("Leg" + n, LEG_AT * (s, 1, 1), (0, -1, 0), (1, 0, 0), LEG_LEN, LEG_N)
        for i, q in enumerate(arm_rows):
            m = np.eye(4)
            m[:3, 0], m[:3, 1] = (0, 0, s), (s, 0, 0)
            m[:3, 2] = np.cross(m[:3, 0], m[:3, 1])
            for k, side in enumerate((-1, 0, 1)):
                w = max(float(leaf_width(q)), .06)
                place = m.copy()
                place[:3, 3] = np.array([.08 * s + s * q * LEAF_LEN, CHEST - .05, 0]) + m[:3, 0] * side * w + m[:3, 2] * LEAF_FOLD * w * abs(side)
                M.bone(f"Leaf{n}{i + 1}_{k + 1}", place)

    sepals = []
    for k in range(SEPALS):
        a = k / SEPALS * 2 * math.pi + .3
        out = np.array([math.cos(a), math.sin(a), 0])
        m = np.eye(4)
        m[:3, 1], m[:3, 2] = out, (0, 0, 1)
        m[:3, 0] = np.cross(m[:3, 1], m[:3, 2])
        m[:3, 3] = HEAD_AT + (0, .02, .46) + out * .06
        sepals.append(m)
        M.bone(f"Petal{k + 1}", m)

    # Petals: each bone's place from the one it follows (towards the root,
    # or towards the middle), shut and open.
    petals = []
    for k, petal in enumerate(O["petals"]):
        qs = ACROSS[k]
        mid = len(qs) // 2
        grid = {}
        for pose in (False, True):
            for i in range(ROWS):
                for j, q in enumerate(qs):
                    # Just inside the ends, where the surface has a direction.
                    m = bud.frame(petal, pose, np.clip(i / (ROWS - 1), .012, .985), q * .98)
                    y, z = m[:3, 1], m[:3, 2]
                    x = B.unit(np.cross(y, z))
                    m[:3, 0], m[:3, 2] = x, np.cross(x, y)
                    grid[pose, i, j] = m
        rows = []
        order = [(i, mid, None if i == 0 else (i - 1, mid)) for i in range(ROWS)]
        for i in range(ROWS):
            for j in range(mid + 1, len(qs)):
                order.append((i, j, (i, j - 1)))
            for j in range(mid - 1, -1, -1):
                order.append((i, j, (i, j + 1)))
        for i, j, parent in order:
            entry = {"name": f"Bud{k + 1}_{i + 1}_{j + 1}", "parent": f"Bud{k + 1}_{parent[0] + 1}_{parent[1] + 1}" if parent else "Head",
                     "row": i + 1, "middle": j == mid}
            for pose, key in ((False, "shut"), (True, "open")):
                m = grid[pose, i, j]
                local = np.linalg.inv(grid[(pose, *parent)]) @ m if parent else m
                entry[key] = [*local[:3, 3], *turn_vector(local, np.array(entry["shut"][3:]) if pose else None)]
            rows.append(entry)
            M.bone(entry["name"], at(HEAD_AT) @ grid[False, i, j])
        petals.append(rows)

    # The flaps fill the inside of the shut petals at one place along them.
    q = np.linspace(-1, 1, 81)
    around = [bud.shut(petal, np.full_like(q, FLAP_AT), q) for petal in O["petals"]]
    flap_z = float(around[0][0, 2])
    middle_y = (max(p[:, 1].max() for p in around) + min(p[:, 1].min() for p in around)) / 2

    def rim(degrees):
        """The petals' inner side in this direction from the middle."""
        found = []
        for p in around:
            a = np.degrees(np.arctan2(p[:, 1] - middle_y, p[:, 0]))
            off = np.abs((a - degrees + 180) % 360 - 180)
            i = int(np.argmin(off))
            if off[i] < 4:
                found.append(math.hypot(p[i, 0], p[i, 1] - middle_y))
        return min(found) if found else np.nan

    every = np.arange(0, 360, 4.0)
    rims = np.array([rim(a) for a in every])
    rims = np.interp(every, every[~np.isnan(rims)], rims[~np.isnan(rims)], period=360)
    rims = np.min([np.roll(rims, 1), rims, np.roll(rims, -1)], 0)
    rims = np.mean([np.roll(rims, k) for k in (-1, 0, 1)], 0)

    def edge(degrees):
        r = np.interp(np.mod(degrees, 360), every, rims, period=360)
        return np.stack([np.cos(np.radians(degrees)) * r, np.sin(np.radians(degrees)) * r], -1)

    flaps = {}
    for name, first, last in (("FlapTop", SMILE_CORNER, 180 - SMILE_CORNER), ("FlapLow", SMILE_CORNER, -180 - SMILE_CORNER)):
        outer = edge(np.linspace(first, last, 25))
        corner = outer[0]
        # The smile: under each point of the edge, a curve between the corners.
        x = outer[:, 0] * 1.0
        share = np.linspace(1, -1, 25)
        x = np.sin(share * math.pi / 2) * abs(corner[0])
        lip = np.stack([x, SMILE_LOW + (corner[1] - SMILE_LOW) * (x / corner[0]) ** 2], -1)
        f = np.linspace(0, 1, 9)[:, None, None]
        flat = outer[None] * (1 - f) + lip[None] * f
        # Fuller towards the smile, like lips.
        most = np.hypot(*np.moveaxis(flat, -1, 0)) / np.hypot(*edge(np.degrees(np.arctan2(flat[..., 1], flat[..., 0]))).transpose(2, 0, 1))
        z = flap_z - FLAP_BULGE * np.clip(1 - most ** 2, 0, 1)
        sheet_at = np.concatenate([flat[..., :1], flat[..., 1:] + middle_y, z[..., None]], -1)
        if name == "FlapLow":
            sheet_at = sheet_at[:, ::-1]
        flaps[name] = sheet_at
        hinge = edge(90 if name == "FlapTop" else -90)
        M.bone(name, at(HEAD_AT + (0, middle_y + hinge[1], flap_z)))

    # Eyes on the top petal, each following one of its bones. What would hang
    # down inside the head is cut away, or it shows when the lips part.
    s, q = np.meshgrid(np.linspace(.02, .98, 90), np.linspace(-1, 1, 90), indexing="ij")
    skin_at = bud.shut(O["petals"][0], s, q)
    skin_out = np.cross(np.gradient(skin_at, axis=1), np.gradient(skin_at, axis=0))
    skin_out /= np.maximum(np.linalg.norm(skin_out, axis=2, keepdims=True), 1e-9)
    skin_at, skin_out = skin_at.reshape(-1, 3), skin_out.reshape(-1, 3)
    if (skin_out * (skin_at - (0, 0, skin_at[:, 2].mean()))).sum(1).mean() < 0:
        skin_out = -skin_out
    near_skin = cKDTree(skin_at)

    def height(v):
        """How far points in the head's space are outside the top petal, and
        which way out is."""
        _, i = near_skin.query(v - HEAD_AT)
        return ((v - HEAD_AT - skin_at[i]) * skin_out[i]).sum(1), skin_out[i]

    def trim(m, uv, turns, pivot, tuck_in):
        """Cuts away what stays inside the head at all the lid's `turns`
        (degrees), and tucks the cut edge `tuck_in` into the petal."""
        outside = np.zeros(len(m.vertices), bool)
        for turn in turns:
            v = trimesh.transform_points(m.vertices, pivot @ rotation_matrix(rad(turn), (1, 0, 0)) @ np.linalg.inv(pivot))
            outside |= height(v)[0] > -.01
        faces = m.faces[outside[m.faces].any(1)]
        used, faces = np.unique(faces, return_inverse=True)
        v = m.vertices[used].copy()
        deep, way = height(v)
        tuck = ~outside[used] & (deep < -tuck_in)
        v[tuck] -= way[tuck] * (deep[tuck] + tuck_in)[:, None]
        cut = trimesh.Trimesh(v, faces.reshape(-1, 3), process=False)
        return cut, uv[used]

    e = O["eye"]
    eyes = {}
    for n, s in (("R", 1), ("L", -1)):
        q = -s * e["q"]
        f = bud.frame(O["petals"][0], False, e["s"], q)
        up = f[:3, 2] * (1 if f[1, 2] > 0 else -1)
        look = B.unit(B.FRONT * .95 + up * .55 + np.array([.22 * s, -.25, 0]))
        z = -look
        x = B.unit(np.cross((0, 1, 0), z))
        place = np.eye(4)
        place[:3, 0], place[:3, 1], place[:3, 2] = x, np.cross(z, x), z
        place[:3, 3] = f[:3, 3] - up * e["r"] * .38
        place = at(HEAD_AT) @ place @ rotation_matrix(rad(e["tilt"] * s), (0, 0, 1))
        for part in ("Eye", "Lid", "Under"):
            M.bone(part + n, place)
        follows = f"Bud1_{EYE_ROW + 1}_{2 if q < 0 else 4}"
        local = np.linalg.inv(M.bones[M.bone_at[follows]][1]) @ place
        eyes[n] = {"follows": follows, "place": [*local[:3, 3], *turn_vector(local)]}
        for name, m, cell, uv, line in B.eye(O, s):
            top = name == "Plant" and m.vertices[:, 1].mean() > 0
            bone = "Eye" if name == "Eyes" else "Lid" if top else "Under"
            m = m.copy()
            m.apply_transform(place)
            if bone == "Lid":
                skin = m.copy()
                skin.apply_transform(place @ rotation_matrix(rad(UNDER_LID), (1, 0, 0)) @ np.diag([.955, .955, .955, 1]) @ np.linalg.inv(place))
                skin, plain = trim(skin, np.c_[uv[:, 0] * 0 + .8, uv[:, 1]], (0,), place, .02)
                M.add("Lids", skin, cell, plain, M.rigid("Under" + n, len(plain)), 0, angle=60)
            m, uv = trim(m, uv, LID_TURNS if bone == "Lid" else (0,), place, .055 if bone == "Lid" else .02)
            M.add("Eyes" if name == "Eyes" else "Lids", m, cell, uv, M.rigid(bone + n, len(uv)), line, angle=60)

    # ---- Shapes ----
    def strip_on(mesh, name, length, count, width, thick, fold, cell, n, sections=10, line=S.LINE):
        """A leaf or stem along a row of bones. width, thick: (share, size)."""
        s = np.linspace(0, 1, n)
        m, across = bent_strip(s * length, np.interp(s, *zip(*width)), np.interp(s, *zip(*thick)), fold, sections=sections)
        share = m.vertices[:, 1] / length
        m.apply_transform(M.bones[M.bone_at[f"{name}1"]][1])
        m.fix_normals()
        uv = np.c_[share * 0, share] if cell == "neck" else np.c_[share, across * .5 + .5]
        if cell == "tongue":
            uv = np.c_[share, np.clip(np.abs(across) * 1.2, 0, 1)]
        M.add(mesh, m, cell, uv, M.along_chain(name, count, share), line, angle=60)

    round_neck = [(0, .22), (.16, .17), (.4, .125), (.85, .115), (1, .16)]
    strip_on("Plant", "Neck", NECK_LEN, NECK_N, round_neck, round_neck, 0, "neck", 24)
    for n in "RL":
        strip_on("Plant", "Leg" + n, LEG_LEN, LEG_N, [(0, .24), (.12, .23), (.4, .16), (.62, .19), (.8, .27), (.92, .15), (1, .02)],
                 [(0, .19), (.4, .12), (.8, .07), (1, .015)], 0, "leg", 30)
    # The tail: a stem that ends in a leaf.
    strip_on("Plant", "Tail", TAIL_LEN, TAIL_N, [(0, .16), (.2, .12), (.45, .12), (.58, .25), (.74, .37), (.89, .20), (1, .01)],
             [(0, .15), (.3, .09), (.6, .04), (1, .015)], .22, "leaf", 26)
    stalk = [(0, .24), (.12, .25), (.25, .17), (.6, .125), (.88, .14), (1, .20)]
    strip_on("Mouth", "Stalk", STALK_LEN, STALK_N, stalk, stalk, 0, "neck", 20)
    # Arms: a sheet of bones, so they can grow both ways as wings.
    for n, s in (("R", 1), ("L", -1)):
        q = np.linspace(0, 1, 22)
        m, across = bent_strip(q * LEAF_LEN, np.maximum(leaf_width(q), .01), np.interp(q, [0, 1], [.07, .025]), LEAF_FOLD, sections=8)
        share = m.vertices[:, 1] / LEAF_LEN
        m.apply_transform(M.bones[M.bone_at[f"Leaf{n}1_2"]][1])
        m.fix_normals()
        M.add("Plant", m, "leaf", np.c_[share, across * .5 + .5], M.across_grid("Leaf" + n, LEAF_N, (-1, 0, 1), share, across), S.LINE, angle=60)

    size = O["shard"]
    shard_place = {}
    for front in (True, False):
        place = np.diag([size, size, size, 1.0])
        place[:3, 3] = (0, HIP + .42 - S.POT_H * size, 0)
        shard_place[front] = rotation_matrix(rad(9 if front else -10), (1, 0, 0), (0, HIP + .3, 0)) @ place

    def behind_shards(v):
        """Pushes points of the tangle that would go through a pot shard, or
        lie over its outside, back behind it."""
        v = v.copy()
        for front, place in shard_place.items():
            p = trimesh.transform_points(v, np.linalg.inv(place))
            round_ = np.degrees(np.arctan2(p[:, 0], -p[:, 2] if front else p[:, 2]))
            low = (-.02 if front else .16) + (S.RIM_Y - .4) * np.clip(np.abs(round_) / 50, 0, 1) ** 1.25
            far = np.hypot(p[:, 0], p[:, 2])
            most = S.pot_radius(p[:, 1]) - S.WALL - .07
            # Eased in at the shard's sides and point, so nothing creases.
            ease = np.clip((66 - np.abs(round_)) / 9, 0, 1) * np.clip((p[:, 1] - low + .3) / .2, 0, 1)
            to = np.where(far > most, far + (most - far) * ease, far)
            p[:, [0, 2]] *= (to / np.maximum(far, 1e-6))[:, None]
            v = trimesh.transform_points(p, place)
        return v

    # The body: the tangle, over a swelling that fills it.
    def strip(points, width, thick, across, fold, cell, line=S.LINE):
        # The hanging roots start low: they swing.
        hangs = cell == "root" and len(points) == 4
        count, sections = (6, 5) if hangs else (7, 6) if cell == "leaf" else (15, 5)
        m, share, side = B.along(points, width, thick, across, fold, sections=sections, count=count)
        m.vertices = behind_shards(m.vertices)
        m.fix_normals()
        skin = M.rigid("Pot", len(share))
        if hangs:
            skin = np.tile([M.bone_at["Pot"], M.bone_at["Roots"]], (len(share), 1)), np.c_[1 - share, share]
        M.add("Plant", m, cell, np.c_[share, side * .5 + .5], skin, line, angle=60)

    B.tangle(strip, HIP, 1.0)
    m = trimesh.creation.icosphere(subdivisions=2)
    k = O["thick"] ** .5
    m.vertices = m.vertices * (.40 * k * 1.62, .50 * 1.62 * .74, .37 * k * 1.62) + (0, HIP - .08, .05)
    M.add("Plant", m, "neck", np.c_[m.vertices[:, 0] * 0, np.clip((m.vertices[:, 1] - HIP) * .5 + .4, 0, 1)], M.rigid("Pot", len(m.vertices)), S.LINE, angle=60)

    for front in (True, False):
        for m in B.lap(front, -.02 if front else .16):
            uv = S.pot_uv(m)
            m.apply_transform(shard_place[front])
            m.fix_normals()
            M.add("Pot", m, "pot", uv, M.rigid("ShardFront" if front else "ShardBack", len(uv)), S.LINE, angle=45)

    # Petals, and the little leaves behind them.
    for k, petal in enumerate(O["petals"]):
        m, g, outside = B.sheet(bud.grid(petal, False, n=24, k=13), .032)
        m.apply_translation(HEAD_AT)
        x = np.clip(g[:, 1] * .5 + .5, .02, .98) * .5
        M.add("Plant", m, "bud", np.c_[np.where(outside > .5, .5 + x, x), g[:, 0]],
              M.across_grid(f"Bud{k + 1}_", ROWS, ACROSS[k], g[:, 0], g[:, 1]), S.LINE, angle=55)
    for name, sheet_at in flaps.items():
        m, g, outside = B.sheet(sheet_at, .03)
        m.apply_translation(HEAD_AT)
        # The plain orange of an eyelid, a little darker towards the petals.
        M.add("Flaps", m, "bud", np.c_[.25 + g[:, 1] * .2, .30 + g[:, 0] * .2], M.rigid(name, len(g)), S.LINE, angle=60)
    for k, rest in enumerate(sepals):
        q = np.linspace(0, 1, 8)
        m, across = bent_strip(q * .46, np.interp(q, [0, .45, 1], [.10, .16, .01]), np.interp(q, [0, 1], [.05, .02]), .2, sections=6)
        m.vertices[:, 2] -= .12 * (m.vertices[:, 1] / .46) ** 2
        share = m.vertices[:, 1] / .46
        m.apply_transform(rest)
        m.fix_normals()
        M.add("Plant", m, "leaf", np.c_[share, across * .5 + .5], M.rigid(f"Petal{k + 1}", len(share)), .018, angle=70)

    # The inner mouth: the Seedling's, smaller, without eyes.
    put = at(MOUTH_AT) @ np.diag([SMALL, SMALL, SMALL, 1.0])

    def mouth(m, cell, uv, bone, line, **more):
        m = m.copy()
        m.apply_transform(put)
        m.fix_normals()
        M.add("Mouth", m, cell, uv, M.rigid(bone, len(uv)), line, **more)

    for upper, bone in ((True, "Mouth"), (False, "Jaw")):
        m, uv = S.half_head(upper)
        mouth(m, "skin" if upper else "chin", uv, bone, S.LINE, angle=55)
        for t, share in S.teeth(upper):
            mouth(t, "tooth", np.c_[share * 0 + .5, share], bone, .008, angle=80, face=(0, .6, -.8))
    m = trimesh.creation.uv_sphere(radius=1, count=[10, 16])
    m.merge_vertices()
    m.vertices = m.vertices * (.76, .27, .27) + S.JAW_HINGE
    mouth(m, "chin", np.full((len(m.vertices), 2), (.5, .96)), "Mouth", S.LINE)
    strip_on("Mouth", "Tongue", TONGUE_LEN, TONGUE_N, [(0, .20), (.6, .215), (.85, .16), (1, .04)], [(0, .045), (1, .022)], -.12, "tongue", 12, line=.014)

    extras = {
        "size": {"soilY": CHEST, "potHeight": HIP + .42, "neckLength": NECK_LEN, "legLength": LEG_LEN, "legAt": LEG_AT.tolist(),
                 "leafLength": LEAF_LEN, "leafFold": LEAF_FOLD, "tongueLength": TONGUE_LEN, "tailLength": TAIL_LEN, "hip": HIP},
        "count": {"neck": NECK_N, "leg": LEG_N, "leaf": LEAF_N, "tongue": TONGUE_N, "petal": SEPALS, "tail": TAIL_N, "stalk": STALK_N, "row": ROWS},
        "leafWidth": [max(float(leaf_width(q)), .06) for q in arm_rows],
        "jawHinge": (S.JAW_HINGE * SMALL).tolist(),
        "tongueAt": [0, -.09, -.25],
        "tailAt": TAIL_AT.tolist(),
        "eyes": eyes,
        "buds": petals,
        "rest": {n: np.round(m, 5).T.reshape(-1).tolist() for n, m in M.bones},
    }
    return M, extras


if __name__ == "__main__":
    model, extras = build()
    info = model.export(sys.argv[1], extras)
    print("triangles", info["triangles"], {k: v["triangles"] for k, v in info["meshes"].items()}, "bones", len(info["bones"]))
