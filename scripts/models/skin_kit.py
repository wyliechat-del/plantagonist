"""Bendy (skinned) models for the plants.

The creatures are rigid pieces on hinges. The plants have to bend smoothly
(neck, leaf arms, tentacle legs), so their meshes follow bones instead: each
point of the mesh is pulled along by one to four bones. Studio's importer
turns the bones in a GLB into Bone objects that a script can move.

Roblox bones can move and turn but not scale, so nothing here scales a bone.

Axes match Roblox: +Y up, -Z is the front, 1 unit = 1 stud.

A Model collects pieces. Every piece is a trimesh plus:
  cell, uv    which square of the shared picture (the atlas) colours it, and
              where in the square each point sits (0 to 1 both ways)
  joints      up to four bones per point, with weights
All pieces added under one mesh name become one MeshPart.
"""
import io
import json
import os
import struct

import numpy as np
import trimesh

import creature_kit as kit

# Joint names start with this: Roblox mixes up a joint and a mesh (or part)
# of the same name.
BONE = "Bone"
CELLS = 4          # the atlas is CELLS x CELLS squares
CELL_PX = 256


class Atlas:
    """One picture that colours every part. paint(name, fn) fills the next
    square: fn(u, v) gets two arrays (0 to 1) and returns r, g, b (0-255)."""

    def __init__(self):
        self.img = np.zeros((CELLS * CELL_PX, CELLS * CELL_PX, 3), np.uint8)
        self.at = {}

    def paint(self, name, fn):
        k = len(self.at)
        cx, cy = k % CELLS, k // CELLS
        self.at[name] = (cx, cy)
        t = (np.arange(CELL_PX) + 0.5) / CELL_PX
        # The outer 4% is margin, so neighbouring squares never bleed in.
        t = np.clip((t - 0.04) / 0.92, 0, 1)
        u, v = np.meshgrid(t, t)
        rgb = np.broadcast_arrays(*fn(u, v))
        y, x = cy * CELL_PX, cx * CELL_PX
        self.img[y:y + CELL_PX, x:x + CELL_PX] = np.clip(np.stack(rgb, -1), 0, 255)

    def uv(self, name, uv):
        cx, cy = self.at[name]
        q = 0.04 + 0.92 * np.clip(uv, 0, 1)
        return np.c_[(cx + q[:, 0]) / CELLS, (cy + q[:, 1]) / CELLS]


def mix(a, b, f):
    return [x + (y - x) * f for x, y in zip(a, b)]


def smooth_corners(mesh, angle=40):
    """Splits points where faces meet at more than `angle` degrees, so hard
    edges stay hard. Returns (which old point, normal, faces)."""
    f = np.asarray(mesh.faces)
    fn = np.asarray(mesh.face_normals)
    area = np.asarray(mesh.area_faces)
    limit = np.cos(np.radians(angle))
    around = [[] for _ in range(len(mesh.vertices))]
    for i, tri in enumerate(f):
        for p in tri:
            around[p].append(i)
    index, normals, faces, seen = [], [], np.zeros_like(f), {}
    for i, tri in enumerate(f):
        for c, p in enumerate(tri):
            near = [j for j in around[p] if fn[j] @ fn[i] >= limit]
            n = (fn[near] * area[near, None]).sum(0)
            n /= max(np.linalg.norm(n), 1e-9)
            key = (p, *np.round(n, 3))
            if key not in seen:
                seen[key] = len(index)
                index.append(p)
                normals.append(n)
            faces[i, c] = seen[key]
    return np.array(index), np.array(normals), faces


class Model:
    def __init__(self, atlas):
        self.atlas = atlas
        self.bones = []          # (name, 4x4 rest place)
        self.bone_at = {}
        self.meshes = {}

    def bone(self, name, rest):
        self.bone_at[name] = len(self.bones)
        self.bones.append((name, np.asarray(rest, float)))

    def chain(self, name, base, along, across, length, count):
        """A row of `count` bones from `base`: local Y runs along the row,
        local X across it."""
        y = np.asarray(along, float)
        x = np.asarray(across, float)
        z = np.cross(x, y)
        for i in range(count):
            m = np.eye(4)
            m[:3, 0], m[:3, 1], m[:3, 2] = x, y, z
            m[:3, 3] = np.asarray(base) + y * length * i / (count - 1)
            self.bone(f"{name}{i + 1}", m)

    def rigid(self, name, n):
        return np.full((n, 2), self.bone_at[name]), np.tile([1.0, 0.0], (n, 1))

    def along_chain(self, name, count, share):
        """Weights for points at `share` (0 to 1) along a chain."""
        q = np.clip(share, 0, 1) * (count - 1)
        i = np.minimum(q.astype(int), count - 2)
        first = self.bone_at[f"{name}1"]
        return np.c_[first + i, first + i + 1], np.c_[1 - (q - i), q - i]

    def across_grid(self, name, rows, qs, share, q):
        """Weights for points on a sheet of bones: `rows` along it, and one
        at each of the places `qs` across it (-1 to 1). The bones are called
        name + row + "_" + column, both from 1."""
        r = np.clip(share, 0, 1) * (rows - 1)
        i = np.minimum(r.astype(int), rows - 2)
        c = np.interp(q, qs, np.arange(len(qs)))
        j = np.minimum(c.astype(int), len(qs) - 2)
        r, c = r - i, c - j
        at = lambda a, b: np.array([self.bone_at[f"{name}{x + 1}_{y + 1}"] for x, y in zip(a, b)])
        return (np.c_[at(i, j), at(i + 1, j), at(i, j + 1), at(i + 1, j + 1)],
                np.c_[(1 - r) * (1 - c), r * (1 - c), (1 - r) * c, r * c])

    def add(self, mesh_name, mesh, cell, uv, skin, line=0.0, angle=40, face=None):
        """line: thickness of the black keyline round this piece (0 = none).
        face: lean the shading this way, so thin parts stay bright all round."""
        joints, weights = (np.pad(a, ((0, 0), (0, 4 - a.shape[1]))) for a in skin)
        idx, normals, faces = smooth_corners(mesh, angle)
        if face is not None:
            normals = normals * 0.35 + np.asarray(face)
            normals /= np.linalg.norm(normals, axis=1, keepdims=True)
        self._put(mesh_name, mesh.vertices[idx], normals, faces, self.atlas.uv(cell, uv)[idx],
                  joints[idx], weights[idx])
        if line:
            v = np.asarray(mesh.vertices) + np.asarray(mesh.vertex_normals) * line
            f = np.asarray(mesh.faces)[:, ::-1]
            self._put(mesh_name + "Line", v, -np.asarray(mesh.vertex_normals), f, np.zeros((len(v), 2)),
                      joints, weights)

    def _put(self, name, v, n, f, uv, j, w):
        self.meshes.setdefault(name, []).append((v, n, f, uv, j, w))

    def export(self, path, extras):
        from PIL import Image
        blob, views, accessors = bytearray(), [], []

        def view(data, target=None):
            while len(blob) % 4:
                blob.append(0)
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data),
                          **({"target": target} if target else {})})
            blob.extend(data)
            return len(views) - 1

        def accessor(a, kind, comp, target=None, bounds=False):
            a = np.ascontiguousarray(a)
            acc = {"bufferView": view(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
            if bounds:
                acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
            accessors.append(acc)
            return len(accessors) - 1

        png = io.BytesIO()
        Image.fromarray(self.atlas.img).save(png, "PNG")
        picture = view(png.getvalue())
        nodes, meshes = [], []
        for name, rest in self.bones:
            q = trimesh.transformations.quaternion_from_matrix(rest)
            nodes.append({"name": BONE + name, "translation": rest[:3, 3].tolist(),
                          "rotation": [q[1], q[2], q[3], q[0]]})
        n_bones = len(nodes)
        # One root joint over all the bones; no points follow it.
        root = len(nodes)
        nodes.append({"name": BONE + "Root", "children": list(range(n_bones))})
        inverse = np.stack([np.linalg.inv(m).T for _, m in self.bones] + [np.eye(4)]).astype(np.float32)
        ibm = accessor(inverse.reshape(-1, 16), "MAT4", 5126)
        info = {"meshes": {}, "triangles": 0}
        for name, pieces in self.meshes.items():
            start, all_f = 0, []
            for p in pieces:
                all_f.append(p[2] + start)
                start += len(p[0])
            v, n, uv, j, w = (np.vstack([p[i] for p in pieces]) for i in (0, 1, 3, 4, 5))
            f = np.vstack(all_f)
            j4 = np.zeros((len(v), 4), np.uint16)
            w4 = np.zeros((len(v), 4), np.float32)
            j4[:], w4[:] = j, w
            j4[w4 == 0] = 0
            attr = {"POSITION": accessor(v.astype(np.float32), "VEC3", 5126, 34962, True),
                    "NORMAL": accessor(n.astype(np.float32), "VEC3", 5126, 34962),
                    "TEXCOORD_0": accessor(uv.astype(np.float32), "VEC2", 5126, 34962),
                    "JOINTS_0": accessor(j4, "VEC4", 5123, 34962),
                    "WEIGHTS_0": accessor(w4, "VEC4", 5126, 34962)}
            faces = accessor(f.astype(np.uint32).reshape(-1), "SCALAR", 5125, 34963)
            meshes.append({"name": name, "primitives": [{"attributes": attr, "indices": faces,
                                                         "material": 1 if name.endswith("Line") else 0}]})
            nodes.append({"name": name, "mesh": len(meshes) - 1, "skin": 0})
            info["meshes"][name] = {"triangles": len(f), "points": len(v)}
            info["triangles"] += len(f)
        nodes.append({"name": os.path.splitext(os.path.basename(path))[0],
                      "children": list(range(root, len(nodes)))})
        pbr = {"metallicFactor": 0, "roughnessFactor": 0.7}
        gltf = {
            "asset": {"version": "2.0", "generator": "plantagonist skin_kit"},
            "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes, "meshes": meshes,
            "skins": [{"joints": list(range(n_bones + 1)), "skeleton": root, "inverseBindMatrices": ibm}],
            "materials": [{"name": "Plant", "pbrMetallicRoughness": {**pbr, "baseColorTexture": {"index": 0}}},
                          {"name": "Line", "pbrMetallicRoughness": {**pbr, "baseColorFactor": [0, 0, 0, 1]}}],
            "textures": [{"source": 0}], "images": [{"bufferView": picture, "mimeType": "image/png"}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
        text = json.dumps(gltf).encode()
        text += b" " * (-len(text) % 4)
        while len(blob) % 4:
            blob.append(0)
        with open(path, "wb") as out:
            out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)))
            out.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
            out.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
        info["bones"] = [n for n, _ in self.bones]
        info.update(extras)
        with open(path.rsplit(".", 1)[0] + ".json", "w") as out:
            json.dump(info, out, indent=1)
        return info


def blob(field, lo, hi, step, faces):
    """A smooth solid from a distance field (negative inside): sampled on a
    grid, then cut down to about `faces` triangles."""
    import fast_simplification
    from skimage.measure import marching_cubes
    axes = [np.arange(a, b + step, step) for a, b in zip(lo, hi)]
    g = np.meshgrid(*axes, indexing="ij")
    v, f, _, _ = marching_cubes(field(*g).astype(np.float32), 0, spacing=(step,) * 3)
    v = v + np.asarray(lo)
    v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32),
                                        target_count=faces, agg=3)
    m = trimesh.Trimesh(v, f)
    m.fix_normals()
    return m


def bent_strip(share, half_width, thickness, fold, sections=10, sharp=1.0):
    """A leaf or stem lying along +Y from 0: `share` heights, with a half
    width (X) and half thickness (Z) at each, the edges lifted `fold` times
    the half width towards +Z. Returns the mesh and each point's across
    position (-1 to 1)."""
    v, across = [], []
    for y, w, h in zip(share, half_width, thickness):
        for j in range(sections):
            a = 2 * np.pi * j / sections
            c, s = np.cos(a), np.sin(a)
            v.append((w * c, y, h * np.sign(s) * abs(s) ** sharp + fold * w * c * c))
            across.append(c)
    n = len(share)
    v += [(0, share[0], 0), (0, share[-1], fold * half_width[-1])]
    across += [0, 0]
    f = []
    for k in range(n - 1):
        for j in range(sections):
            a, b = k * sections + j, k * sections + (j + 1) % sections
            f += [[a, b, b + sections], [a, b + sections, a + sections]]
    for j in range(sections):
        f += [[n * sections, (j + 1) % sections, j],
              [n * sections + 1, (n - 1) * sections + j, (n - 1) * sections + (j + 1) % sections]]
    m = trimesh.Trimesh(np.array(v), np.array(f), process=False)
    m.fix_normals()
    return m, np.array(across)


__all__ = ["Atlas", "Model", "blob", "bent_strip", "mix", "kit"]
