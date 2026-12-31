"""Cuts the two training dummies at their joints, so that a charged blow can break them apart.

The intact models stay as they are. This writes one extra file per model with the same surface in pieces. Every piece
has its origin in its middle and its place in its node transform, and it carries no material: the game gives it the one
of the intact model.

blender --background --factory-startup --python-exit-code 1 --python tools/blender_mcp/build_breakaway_dummies.py
"""

import os

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FOLDER = os.path.join(ROOT, "assets", "mobs_and_obstacles")

# All places are in the space of the model in the game: x to its front, y up, z to its side.
# cuts: name of the piece, then half spaces (point, direction into the piece). A face belongs to the first piece in which
# it lies in all of them. "loose" takes a separate part of the mesh instead.
# cap: place on the model with the colour that the cut surfaces get.
MODELS = {
    "dummy_scarecrow_knight": {
        "out": "dummy_scarecrow_knight_pieces.glb",
        "rest": "Torso",
        "loose": {"Shield": (0.30, 1.00, -0.36)},
        "cuts": [
            ("Head", [((0.0, 1.49, 0.0), (0.0, 1.0, 0.0))]),
            ("Post", [((0.0, 0.53, 0.0), (0.0, -1.0, 0.0))]),
            ("ArmLeft", [((0.0, 0.0, -0.32), (0.0, 0.0, -1.0))]),
            ("ArmRight", [((0.0, 0.0, 0.32), (0.0, 0.0, 1.0))]),
        ],
        "cap": (0.0, 1.30, 0.74),
    },
    "ground_patrol_knight_dummy": {
        "out": "ground_patrol_knight_dummy_pieces.glb",
        "rest": "Body",
        "loose": {},
        "cuts": [
            # The shoulder plates reach up beside the helmet and stay with the body.
            ("Head", [((0.0, 1.505, 0.0), (0.0, 1.0, 0.0)), ((0.0, 0.0, -0.165), (0.0, 0.0, 1.0)), ((0.0, 0.0, 0.165), (0.0, 0.0, -1.0))]),
            ("ArmLeft", [((0.0, 0.0, -0.25), (0.0, 0.0, -1.0)), ((0.0, 0.80, 0.0), (0.0, 1.0, 0.0))]),
            ("ArmRight", [((0.0, 0.0, 0.25), (0.0, 0.0, 1.0)), ((0.0, 0.80, 0.0), (0.0, 1.0, 0.0))]),
        ],
        "cap": (0.03, 0.90, 0.09),
    },
}


def to_blender(v):
    return Vector((v[0], -v[2], v[1]))


def load_model(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(FOLDER, name + ".glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if len(meshes) != 1:
        raise RuntimeError("%s: expected one mesh, found %d" % (name, len(meshes)))
    obj = meshes[0]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    return obj, bm


def loose_faces(bm, near):
    """Faces of the part whose surface is closest to a point. Seams of the texture don't separate parts."""
    key = {}
    for v in bm.verts:
        key.setdefault(tuple(round(c * 20000.0) for c in v.co), []).append(v)
    start = min(bm.verts, key=lambda v: (v.co - near).length_squared)
    seen = set()
    todo = [start]
    while todo:
        v = todo.pop()
        if v in seen:
            continue
        for twin in key[tuple(round(c * 20000.0) for c in v.co)]:
            if twin not in seen:
                seen.add(twin)
                todo.extend(e.other_vert(twin) for e in twin.link_edges)
    return [f for f in bm.faces if all(v in seen for v in f.verts)]


def take_faces(bm, faces):
    """Moves faces into a mesh of their own."""
    chosen = {f.index for f in faces}
    piece = bm.copy()
    piece.faces.ensure_lookup_table()
    bmesh.ops.delete(piece, geom=[f for f in piece.faces if f.index not in chosen], context="FACES")
    bmesh.ops.delete(bm, geom=list(faces), context="FACES")
    return piece


def close_cuts(bm, planes, side, cap_uv, cap_color):
    """Closes the holes of the cuts with fans around their middle. `side` is -1 for a piece that was cut off and 1 for the
    rest, so that every cut surface faces outwards."""
    uv = bm.loops.layers.uv.active
    color = bm.loops.layers.color.active or bm.loops.layers.float_color.active
    closed = 0
    for point, normal in planes:
        rim = [e for e in bm.edges if e.is_boundary and all(abs((v.co - point).dot(normal)) < 1e-4 for v in e.verts)]
        links = {}
        for e in rim:
            for v in e.verts:
                links.setdefault(tuple(round(c * 20000.0) for c in v.co), []).append(e)
        left = set(rim)
        while left:
            ring = []
            todo = [left.pop()]
            while todo:
                e = todo.pop()
                ring.append(e)
                for v in e.verts:
                    for other in links[tuple(round(c * 20000.0) for c in v.co)]:
                        if other in left:
                            left.discard(other)
                            todo.append(other)
            if len(ring) < 3:
                continue
            middle = sum(((e.verts[0].co + e.verts[1].co) * 0.5 for e in ring), Vector()) / len(ring)
            for e in ring:
                old = e.link_faces[0]
                corners = [l.vert for l in old.loops if l.vert in e.verts]
                a, b = corners[0], corners[1]
                order = [v for v in old.verts]
                if order[(order.index(a) + 1) % len(order)] is not b:
                    a, b = b, a
                if (a.co - b.co).cross(middle - b.co).dot(normal) * side < 0.0:
                    a, b = b, a
                # New corners, so that the cut has a hard edge and its own colour.
                va, vb, vm = bm.verts.new(b.co), bm.verts.new(a.co), bm.verts.new(middle)
                face = bm.faces.new((va, vb, vm))
                face.material_index = 0
                face.smooth = False
                for loop in face.loops:
                    if uv is not None:
                        loop[uv].uv = cap_uv
                    if color is not None:
                        loop[color] = cap_color
                closed += 1
    return closed


def add_object(name, bm, custom_normals_from):
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    lo = Vector((min(v.co[i] for v in bm.verts) for i in range(3)))
    hi = Vector((max(v.co[i] for v in bm.verts) for i in range(3)))
    middle = (lo + hi) * 0.5
    bm.transform(Matrix.Translation(-middle))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = middle
    bpy.context.scene.collection.objects.link(obj)
    print("  %-9s %5d triangles, middle %s, size %s" % (
        name, sum(len(p.vertices) - 2 for p in mesh.polygons),
        tuple(round(c, 3) for c in (middle.x, middle.z, -middle.y)),
        tuple(round(c, 3) for c in ((hi - lo).x, (hi - lo).z, (hi - lo).y))))
    return obj


def build(name, spec):
    print("== " + name)
    source, bm = load_model(name)
    bm.faces.ensure_lookup_table()
    total = len(bm.faces)
    uv = bm.loops.layers.uv.active
    color = bm.loops.layers.color.active or bm.loops.layers.float_color.active
    cap_at = to_blender(spec["cap"])
    cap_face = min(bm.faces, key=lambda f: (f.calc_center_median() - cap_at).length_squared)
    cap_uv = cap_face.loops[0][uv].uv.copy() if uv is not None else None
    cap_color = tuple(cap_face.loops[0][color]) if color is not None else None

    pieces = []
    for piece_name, near in spec["loose"].items():
        bm.faces.index_update()
        faces = loose_faces(bm, to_blender(near))
        if not 0 < len(faces) < total // 2:
            raise RuntimeError("%s: the loose part %s has %d of %d faces" % (name, piece_name, len(faces), total))
        pieces.append((piece_name, take_faces(bm, faces), [], -1.0))
    used = []
    for piece_name, half_spaces in spec["cuts"]:
        planes = [(to_blender(p), to_blender(d).normalized()) for p, d in half_spaces]
        for point, normal in planes:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6, plane_co=point, plane_no=normal)
        bm.faces.index_update()
        faces = [f for f in bm.faces if all((f.calc_center_median() - p).dot(n) > 0.0 for p, n in planes)]
        if not faces:
            raise RuntimeError("%s: nothing is left for %s" % (name, piece_name))
        pieces.append((piece_name, take_faces(bm, faces), planes, -1.0))
        used.extend(planes)
    pieces.append((spec["rest"], bm, used, 1.0))

    out = []
    for piece_name, piece, planes, side in pieces:
        print("  %s: %d faces close its cuts" % (piece_name, close_cuts(piece, planes, side, cap_uv, cap_color)))
        bmesh.ops.triangulate(piece, faces=piece.faces[:])
        out.append(add_object(piece_name, piece, source))
        piece.free()
    bpy.data.objects.remove(source)
    for o in list(bpy.context.scene.objects):
        if o not in out:
            bpy.data.objects.remove(o)
    for o in bpy.context.scene.objects:
        o.select_set(True)
    path = os.path.join(FOLDER, spec["out"])
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_materials="NONE",
                              export_apply=False, export_animations=False, export_skins=False, export_morph=False)
    print("  wrote %s, %d KB" % (spec["out"], os.path.getsize(path) // 1024))


for model_name, model_spec in MODELS.items():
    build(model_name, model_spec)
