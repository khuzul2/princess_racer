"""Mesh container, atlas cells and .glb writer of the painted plants.

A plant is one mesh with one surface. shaders/painted_flora.gdshader reads:
  UV       place in flora_atlas.png; on wood the direction of the bark
  COLOR    r sky light, g chance 0..1, b how far the wind moves the point
  UV2.x    1 leaf cut out by the atlas, 0 solid leaves or petals, -1 wood
  UV2.y    turn of a leaf dab, in full circles
  CUSTOM0  w 1: xyz leads from this corner to the middle of the leaf dab
           w -1: x is how far a flower moves towards the camera
The scripts model with Z up; the file has Y up, as Godot wants it.
"""

import json
import struct

import numpy as np

CELL = 0.25  # the atlas has 4 x 4 cells
MARGIN = 0.012  # empty edge of a cell, as a share of the cell
FLOAT, USHORT, UINT = 5126, 5123, 5125
VERTICES, INDICES = 34962, 34963
CUT_OUT, SOLID, WOOD = 1.0, 0.0, -1.0


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def cell_uv(cell, x, y):
    """Atlas place for x, y in 0..1 inside a cell; y points up."""
    inner = 1 - 2 * MARGIN
    u = (cell % 4 + MARGIN + np.asarray(x) * inner) * CELL
    v = (cell // 4 + MARGIN + (1 - np.asarray(y)) * inner) * CELL
    return np.stack([u, v], -1)


def grid_faces(nx, ny):
    faces = []
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces += [(a, a + 1, a + nx + 2), (a, a + nx + 2, a + nx + 1)]
    return faces


class Mesh:
    """Collects pieces; every list holds one array per piece."""

    def __init__(self):
        self.points, self.normals, self.uvs, self.faces = [], [], [], []
        self.colors, self.flags, self.ways = [], [], []
        self.count = 0

    def add(self, points, normals, uvs, faces, color, flag, way=None):
        n = len(points)
        self.points.append(np.asarray(points, float))
        self.normals.append(unit(normals))
        self.uvs.append(np.asarray(uvs, float))
        self.faces.append(np.asarray(faces, int) + self.count)
        self.colors.append(np.broadcast_to(np.asarray(color, float), (n, 3)).copy())
        self.flags.append(np.broadcast_to(np.asarray(flag, float), (n, 2)).copy())
        self.ways.append(np.zeros((n, 4)) if way is None else np.asarray(way, float))
        self.count += n

    def only(self, keep):
        """A copy with these pieces alone."""
        out, first = Mesh(), np.cumsum([0] + [len(p) for p in self.points])
        for k in keep:
            rest = (self.colors[k], self.flags[k], self.ways[k])
            out.add(self.points[k], self.normals[k], self.uvs[k], self.faces[k] - first[k], *rest)
        return out

    def arrays(self):
        parts = (self.points, self.normals, self.uvs, self.faces)
        return [np.concatenate(x) for x in (*parts, self.colors, self.flags, self.ways)]


def weld(p, n, uv, f, c, k, w):
    """Joins vertices that are equal in every value and drops empty triangles."""
    key = [p.round(4), n.round(3), uv.round(4), c.round(3), k.round(3), w.round(4)]
    _, first, inverse = np.unique(
        np.concatenate(key, 1), axis=0, return_index=True, return_inverse=True
    )
    f = inverse.reshape(-1)[f]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    return p[first], n[first], uv[first], f, c[first], k[first], w[first]


def y_up(v):
    return np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1).astype(np.float32)


def save_glb(path, name, meshes, material="PaintedFlora", body=None, extras=None):
    """Writes all meshes as one surface and returns the number of triangles. body: points and triangles of a second
    part that Godot turns into a solid body, because its name ends in -colonly. extras: values that Godot gives the
    node as its meta "extras"."""
    welded = [weld(*m.arrays()) for m in meshes]
    start = np.cumsum([0] + [len(w[0]) for w in welded])
    p, n, uv, _, c, k, w = [np.concatenate(x) for x in zip(*welded)]
    f = np.concatenate([part[3] + s for part, s in zip(welded, start)])
    w = np.concatenate([y_up(w[:, :3]), w[:, 3:].astype(np.float32)], 1)
    c = np.concatenate([c, np.ones((len(c), 1))], 1).clip(0, 1)
    buffers, views, accessors = [], [], []

    def put(a, component, kind, target, bounds=False, normalized=False):
        raw = a.tobytes()
        raw += b"\0" * (-len(raw) % 4)
        offset = sum(map(len, buffers))
        views.append(dict(buffer=0, byteOffset=offset, byteLength=len(raw), target=target))
        buffers.append(raw)
        entry = dict(bufferView=len(views) - 1, componentType=component, type=kind)
        entry["count"] = a.size if kind == "SCALAR" else len(a)
        if normalized:
            entry["normalized"] = True
        if bounds:
            entry["min"] = [float(x) for x in a.min(0)]
            entry["max"] = [float(x) for x in a.max(0)]
        accessors.append(entry)
        return len(accessors) - 1

    attributes = dict(
        POSITION=put(y_up(p), FLOAT, "VEC3", VERTICES, bounds=True),
        NORMAL=put(y_up(n), FLOAT, "VEC3", VERTICES),
        TEXCOORD_0=put(uv.astype(np.float32), FLOAT, "VEC2", VERTICES),
        TEXCOORD_1=put(k.astype(np.float32), FLOAT, "VEC2", VERTICES),
        COLOR_0=put(
            (c * 65535).round().astype(np.uint16), USHORT, "VEC4", VERTICES, False, True
        ),
    )
    if w.any():  # buildings have no leaves to turn
        attributes["TEXCOORD_2"] = put(w[:, :2].copy(), FLOAT, "VEC2", VERTICES)
        attributes["TEXCOORD_3"] = put(w[:, 2:].copy(), FLOAT, "VEC2", VERTICES)
    indices = put(f.astype(np.uint32).ravel(), UINT, "SCALAR", INDICES)
    surface = dict(attributes=attributes, indices=indices, material=0)
    parts = [dict(name=name, primitives=[surface])]
    if body is not None:
        solid = dict(POSITION=put(y_up(body[0]), FLOAT, "VEC3", VERTICES, bounds=True))
        corners = put(body[1].astype(np.uint32).ravel(), UINT, "SCALAR", INDICES)
        parts.append(dict(name=name + "_body-colonly", primitives=[dict(attributes=solid, indices=corners)]))
    nodes = [dict(mesh=i, name=part["name"]) for i, part in enumerate(parts)]
    if extras is not None:
        nodes[0]["extras"] = extras
    document = dict(
        asset=dict(version="2.0", generator="painted_flora"),
        scene=0,
        scenes=[dict(nodes=list(range(len(parts))))],
        nodes=nodes,
        meshes=parts,
        materials=[dict(name=material, doubleSided=True)],
        accessors=accessors,
        bufferViews=views,
        buffers=[dict(byteLength=sum(map(len, buffers)))],
    )
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    data = b"".join(buffers)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(data), b"BIN\0") + data)
    return len(f)
