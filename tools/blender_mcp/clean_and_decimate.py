#!/usr/bin/env python3
"""
tools/blender_mcp/clean_and_decimate.py

Allowlisted Deterministic Pipeline Script #3:
Cleans loose/degenerate geometry, enforces triangle budget (<= max_tris),
normalizes smooth normals & UVs, and bakes position-welded tangent-space
outline expansion normals into COLOR.rgb + outline thickness mask into COLOR.a.

Usage:
  blender --background --python tools/blender_mcp/clean_and_decimate.py -- \
    --in-glb input.glb --out-glb output.glb --max-tris 2500 --bake-outline-colors
"""

import argparse
import math
import os
import sys
sys.dont_write_bytecode = True
from collections import defaultdict

import bmesh
import bpy
from mathutils import Vector


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Clean, decimate, and bake outline colors on a GLB mesh")
    parser.add_argument("--in-glb", required=False, default="", help="Input .glb path")
    parser.add_argument("--out-glb", required=False, default="", help="Output .glb path")
    parser.add_argument("--max-tris", type=int, default=2500, help="Maximum allowed triangle count")
    parser.add_argument("--bake-outline-colors", action="store_true", help="Bake welded TBN outline normals into COLOR")
    parser.add_argument("--ground-bottom-center", action="store_true", help="Flatten transforms, center XY, ground min_Z=0")
    parser.add_argument("--target-height", type=float, default=0.0, help="Optional target Z-height (Godot Y-height) in meters")
    parser.add_argument("--foliage-dome-min-z", type=float, default=-1.0, help="Height fraction [0..1] above which smooth Ghibli dome normals are blended")
    parser.add_argument("--hollow-ring-ratio", type=float, default=0.0, help="Carve open fly-through portal inside YZ hoop radius ratio (e.g. 0.48)")
    parser.add_argument("--trim-pedestal-z", type=float, default=0.0, help="Trim flat ground-pedestal skirt faces below height ratio [0..0.35] and re-ground")
    parser.add_argument("--albedo-grade", type=str, default="", help="Optional deterministic palette normalizer (cream_limestone)")
    parser.add_argument("--strip-floating-islands", action="store_true", help="Remove all disconnected floating mesh islands not grounded near Z=0")
    parser.add_argument("--extrude-base-skirt", type=float, default=0.0, help="Extrude bottom perimeter vertices downward by N meters to prevent floating horizon bases")
    parser.add_argument("--repair-pergola-arch", action="store_true", help="Strip floating vine scraps and bridge grounded pergola pillars with a continuous sculpted classical arch & airy blossom crown")
    parser.add_argument("--bake-anime-cobble-pbr", type=str, default="", help="Deterministically bake 2048x2048 tileable Anime Gouache + Flat-Plateau Chiseled Cobblestone Albedo/Normal/HeightAO maps")
    parser.add_argument("--inspect-bridge-deck", action="store_true", help="Print exact roadway deck height curve and parapet inner width of kit_stone_arch_bridge.glb")
    parser.add_argument("--repair-stone-bridge", action="store_true", help="Add precision conformal BridgeCobblestoneDeck child mesh over kit_stone_arch_bridge.glb roadway arch")
    parser.add_argument("--repair-rose-arch-lintel", action="store_true", help="Offset coplanar dark vine shards outward on kit_rose_triumphal_arch.glb upper marble lintel")
    parser.add_argument("--seal-spire-watertight", action="store_true", help="Seal all open decimation holes & add a recessed ivory-stone core inside tall spire shafts (0 black/see-through gaps)")
    return parser.parse_args(argv)


def weld_mesh_vertices_cpp(mesh_obj, rel_tol: float = 0.00008) -> None:
    """
    Fast native C++ WELD modifier that merges KHR_mesh_quantization (int16 ~3e-5 bbox) split UV-seam
    vertices BEFORE Decimate runs, without pinching thin 2-20mm geometry into non-manifold locks!
    """
    if not mesh_obj.data.vertices:
        return
    bb = mesh_obj.bound_box
    xs = [pt[0] for pt in bb]
    ys = [pt[1] for pt in bb]
    zs = [pt[2] for pt in bb]
    diag = max(0.05, math.sqrt((max(xs) - min(xs)) ** 2 + (max(ys) - min(ys)) ** 2 + (max(zs) - min(zs)) ** 2))
    thresh = max(2e-5, min(3.5e-4, diag * rel_tol))
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    mod = mesh_obj.modifiers.new(name="PreSeamWeld", type="WELD")
    mod.merge_threshold = thresh
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mesh_obj.data.update()


def seal_small_boundary_holes(mesh_obj, max_sides: int = 14) -> None:
    """
    Close remaining above-base small seam/pinhole boundary loops (<= max_sides edges) after decimation,
    inheriting adjacent loop UVs & material indices without capping wide open bottom/back cliff rims
    into spiderweb ngon fans or flipping existing overhang normals.
    """
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    if not bm.faces:
        bm.free()
        return
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=2.5e-4)
    zs = [v.co.z for v in bm.verts]
    z_min = min(zs) if zs else 0.0
    z_h = max(0.05, (max(zs) - z_min) if zs else 1.0)
    z_cut = z_min + z_h * 0.06
    uv_layers = list(bm.loops.layers.uv.values())
    b_edges = [
        e for e in bm.edges
        if e.is_boundary and (0.5 * (e.verts[0].co.z + e.verts[1].co.z)) > z_cut
    ]
    if b_edges:
        old_faces = set(bm.faces)
        bmesh.ops.holes_fill(bm, edges=b_edges, sides=max_sides)
        new_faces = [f for f in bm.faces if f not in old_faces]
        for nf in new_faces:
            nf.smooth = True
            ref_face = None
            for e in nf.edges:
                for lf in e.link_faces:
                    if lf in old_faces:
                        ref_face = lf
                        break
                if ref_face is not None:
                    break
            if ref_face is not None:
                nf.material_index = ref_face.material_index
                if nf.normal.dot(ref_face.normal) < 0.0:
                    nf.normal_flip()
            for lp in nf.loops:
                for uvl in uv_layers:
                    copied = False
                    for olp in lp.vert.link_loops:
                        if olp.face in old_faces:
                            lp[uvl].uv = olp[uvl].uv.copy()
                            copied = True
                            break
                    if not copied and ref_face is not None and ref_face.loops:
                        lp[uvl].uv = ref_face.loops[0][uvl].uv.copy()
        if new_faces:
            bmesh.ops.triangulate(bm, faces=new_faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()


def clean_mesh_geometry(mesh_obj):
    """Weld sub-millimeter seam duplicates, remove loose/degenerate geometry, enforce smooth shading."""
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=2.5e-4)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=list(bm.edges))
    loose_v = [v for v in bm.verts if not v.link_faces]
    if loose_v:
        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()


def count_tris(mesh_obj) -> int:
    return sum(max(0, len(p.vertices) - 2) for p in mesh_obj.data.polygons)


def _unlock_nonmanifold_edges(mesh_obj) -> None:
    """Split non-manifold (>2-face) pinched edges so Blender's COLLAPSE decimator never locks up above max_tris."""
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    nm_edges = [e for e in bm.edges if len(e.link_faces) > 2]
    if nm_edges:
        bmesh.ops.split_edges(bm, edges=nm_edges)
        bm.to_mesh(mesh_obj.data)
        mesh_obj.data.update()
    bm.free()


def enforce_tri_budget(mesh_obj, max_tris: int):
    """Decimate cleanly if triangle count exceeds max_tris while preserving UV2 seam & material boundaries."""
    cur_tris = count_tris(mesh_obj)
    if cur_tris <= max_tris or cur_tris == 0:
        return cur_tris
    for attempt in range(3):
        cur_tris = count_tris(mesh_obj)
        if cur_tris <= max_tris or cur_tris == 0:
            break
        if attempt >= 1:
            _unlock_nonmanifold_edges(mesh_obj)
            cur_tris = count_tris(mesh_obj)
        safety = 0.96 if attempt == 0 else (0.90 if attempt == 1 else 0.82)
        ratio = max(0.001, min(0.98, (max_tris * safety) / float(cur_tris)))
        bpy.ops.object.select_all(action="DESELECT")
        mesh_obj.select_set(True)
        bpy.context.view_layer.objects.active = mesh_obj
        mod = mesh_obj.modifiers.new(name="BudgetDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = (attempt >= 2)
        if attempt == 0:
            try:
                mod.delimit = {"MATERIAL"}
            except Exception:
                pass
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mesh_obj.data.update()
    for p in mesh_obj.data.polygons:
        p.use_smooth = True
    mesh_obj.data.update()
    return count_tris(mesh_obj)


def bake_outline_vertex_colors(mesh_obj, tip_thin_uv_y: float = 0.86, zero_boundary_alpha: bool = False):
    """
    Bake position-welded smooth vertex normals projected into loop tangent space
    into COLOR.rgb (0.5 * N_ts + 0.5) and outline thickness mask into COLOR.a.
    When zero_boundary_alpha=True (e.g. scalp_* caps), sets COLOR.a = 0.0 along
    open rim boundary edges (ear-arch, hairline, nape) so backface outlines never
    poke out as a dark sliver above the ear.
    """
    me = mesh_obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active
    me.calc_tangents()

    boundary_verts = set()
    if zero_boundary_alpha:
        edge_face_cnt = defaultdict(int)
        for poly in me.polygons:
            vs = poly.vertices
            n_v = len(vs)
            for k in range(n_v):
                a, b = vs[k], vs[(k + 1) % n_v]
                edge_face_cnt[(a, b) if a < b else (b, a)] += 1
        for (a, b), cnt in edge_face_cnt.items():
            if cnt == 1:
                boundary_verts.add(a)
                boundary_verts.add(b)
        # Also include 1-ring neighbors of boundary verts for smooth fade to 0.0
        near_boundary = set()
        for poly in me.polygons:
            if any(vi in boundary_verts for vi in poly.vertices):
                for vi in poly.vertices:
                    if vi not in boundary_verts:
                        near_boundary.add(vi)
    else:
        near_boundary = set()

    pos_groups = defaultdict(list)
    for v in me.vertices:
        key = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        pos_groups[key].append(v.index)

    smooth_normals = [Vector((0.0, 0.0, 1.0))] * len(me.vertices)
    for v_indices in pos_groups.values():
        acc = Vector((0.0, 0.0, 0.0))
        for vi in v_indices:
            acc += me.vertices[vi].normal
        if acc.length > 1e-8:
            acc.normalize()
        else:
            acc = Vector((0.0, 0.0, 1.0))
        for vi in v_indices:
            smooth_normals[vi] = acc

    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    col_attr = me.color_attributes.new(name="COLOR", type="BYTE_COLOR", domain="CORNER")
    me.color_attributes.active_color = col_attr
    me.color_attributes.default_color_name = "COLOR"

    for poly in me.polygons:
        for li in poly.loop_indices:
            loop = me.loops[li]
            vi = loop.vertex_index
            n_s = smooth_normals[vi]
            nx = max(-1.0, min(1.0, n_s.dot(loop.tangent)))
            ny = max(-1.0, min(1.0, n_s.dot(loop.bitangent)))
            nz = max(-1.0, min(1.0, n_s.dot(loop.normal)))

            if vi in boundary_verts:
                alpha = 0.0
            elif vi in near_boundary:
                alpha = 0.25
            else:
                uv_y = uv_layer.data[li].uv.y
                # Remember glTF flips V, so tip (glTF UV.y > tip_thin_uv_y) is Blender uv_y < 1 - tip_thin_uv_y
                gltf_v = 1.0 - uv_y
                if gltf_v > tip_thin_uv_y:
                    t = max(0.0, min(1.0, (gltf_v - tip_thin_uv_y) / max(1.0 - tip_thin_uv_y, 1e-4)))
                    alpha = 0.85 * (1.0 - 0.65 * t)
                else:
                    alpha = 0.85

            col_attr.data[li].color = (
                0.5 * nx + 0.5,
                0.5 * ny + 0.5,
                0.5 * nz + 0.5,
                alpha,
            )

    me.free_tangents()


def check_nan_vertices(mesh_obj) -> int:
    nans = 0
    for v in mesh_obj.data.vertices:
        if math.isnan(v.co.x) or math.isnan(v.co.y) or math.isnan(v.co.z):
            nans += 1
    return nans


def normalize_ground_and_height(meshes, target_height: float) -> tuple[float, float, float]:
    """Flatten object transforms, strip tiny disconnected floating crumbs, center XY, ground Z=0, and scale height."""
    bpy.ops.object.select_all(action="DESELECT")
    for m_obj in meshes:
        m_obj.select_set(True)
    if meshes:
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Remove non-mesh empty parents so glTF exports clean root mesh nodes
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    # Strip tiny disconnected floating dust islands (< 16 faces and < 0.4% of mesh faces)
    for m_obj in meshes:
        bm = bmesh.new()
        bm.from_mesh(m_obj.data)
        total_f = len(bm.faces)
        if total_f > 80:
            visited = set()
            islands = []
            for f in bm.faces:
                if f in visited:
                    continue
                comp = []
                stack = [f]
                visited.add(f)
                while stack:
                    cur = stack.pop()
                    comp.append(cur)
                    for e in cur.edges:
                        for nf in e.link_faces:
                            if nf not in visited:
                                visited.add(nf)
                                stack.append(nf)
                islands.append(comp)
            if len(islands) > 1:
                largest = max(len(c) for c in islands)
                to_del = []
                for comp in islands:
                    if len(comp) < 16 and len(comp) < max(4, int(largest * 0.004)):
                        to_del.extend(comp)
                if to_del:
                    bmesh.ops.delete(bm, geom=to_del, context="FACES")
                    loose_v = [v for v in bm.verts if not v.link_faces]
                    if loose_v:
                        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
        bm.to_mesh(m_obj.data)
        bm.free()
        m_obj.data.update()

    min_v = Vector((1e18, 1e18, 1e18))
    max_v = Vector((-1e18, -1e18, -1e18))
    for m_obj in meshes:
        for v in m_obj.data.vertices:
            min_v.x = min(min_v.x, v.co.x)
            min_v.y = min(min_v.y, v.co.y)
            min_v.z = min(min_v.z, v.co.z)
            max_v.x = max(max_v.x, v.co.x)
            max_v.y = max(max_v.y, v.co.y)
            max_v.z = max(max_v.z, v.co.z)

    cur_h = max(1e-5, max_v.z - min_v.z)
    scale_f = (target_height / cur_h) if target_height > 0.0 else 1.0
    cx = 0.5 * (min_v.x + max_v.x)
    cy = 0.5 * (min_v.y + max_v.y)
    cz = min_v.z

    for m_obj in meshes:
        for v in m_obj.data.vertices:
            v.co.x = (v.co.x - cx) * scale_f
            v.co.y = (v.co.y - cy) * scale_f
            v.co.z = (v.co.z - cz) * scale_f
        m_obj.data.update()

    # In glTF Y-up export: Godot X = Blender X, Godot Y = Blender Z, Godot Z = -Blender Y
    return ((max_v.x - min_v.x) * scale_f, (max_v.z - min_v.z) * scale_f, (max_v.y - min_v.y) * scale_f)


def hollow_out_ring_portal(mesh_obj, ratio: float) -> None:
    """Carve open interior armillary crossbars/sphere inside a YZ-plane ring while keeping outer rim, bells & ribbons."""
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    if not bm.verts:
        bm.free()
        return
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    y_min, y_max = min(ys), max(ys)
    z_min, z_max = min(zs), max(zs)
    ring_rad = 0.5 * (y_max - y_min)
    # Hoop center sits ~1 ring_rad below top spike (bottom excess is hanging bells & silk ribbons)
    cy = 0.5 * (y_min + y_max)
    cz = z_max - ring_rad * 1.04
    cut_r = ring_rad * ratio
    to_del = []
    for f in bm.faces:
        c = f.calc_center_median()
        if math.hypot(c.y - cy, c.z - cz) < cut_r:
            to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
        loose_v = [v for v in bm.verts if not v.link_faces]
        if loose_v:
            bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()


def apply_foliage_dome_normals(mesh_obj, min_z_frac: float) -> None:
    """Blend chaotic per-leaf triangle normals with smooth outward Ghibli cloud-dome normals."""
    me = mesh_obj.data
    if not me.vertices:
        return
    zs = [v.co.z for v in me.vertices]
    z_min, z_max = min(zs), max(zs)
    h = max(1e-4, z_max - z_min)
    z_cut = z_min + h * min_z_frac
    canopy_vs = [v.co for v in me.vertices if v.co.z >= z_cut]
    if not canopy_vs:
        return
    center = sum(canopy_vs, Vector((0.0, 0.0, 0.0))) / float(len(canopy_vs))
    # Place dome center slightly lower in Z so lower canopy undersides still tilt gently outward-upward
    center.z = z_cut + (center.z - z_cut) * 0.55

    custom_nrms = []
    for v in me.vertices:
        orig_n = v.normal.normalized() if v.normal.length > 1e-6 else Vector((0.0, 0.0, 1.0))
        if v.co.z <= z_cut - h * 0.08:
            custom_nrms.append(orig_n)
        else:
            t = max(0.0, min(1.0, (v.co.z - (z_cut - h * 0.08)) / max(h * 0.16, 1e-4)))
            dome_n = (v.co - center)
            dome_n.z *= 1.15
            dome_n = dome_n.normalized() if dome_n.length > 1e-6 else Vector((0.0, 0.0, 1.0))
            blended = orig_n.lerp(dome_n, 0.84 * t)
            custom_nrms.append(blended.normalized() if blended.length > 1e-6 else dome_n)
    me.normals_split_custom_set_from_vertices(custom_nrms)
    me.update()


def trim_ground_pedestal(meshes, trim_z_ratio: float) -> None:
    """Strip flat Tripo ground-puddle skirt faces near Z=0 and re-ground remaining geometry cleanly."""
    if trim_z_ratio <= 0.001 or not meshes:
        return
    z_all = [v.co.z for m in meshes for v in m.data.vertices]
    if not z_all:
        return
    z_min, z_max = min(z_all), max(z_all)
    h = max(1e-4, z_max - z_min)
    z_cut = z_min + h * trim_z_ratio
    xy_all = [(abs(v.co.x), abs(v.co.y)) for m in meshes for v in m.data.vertices]
    rx = max(x for x, _ in xy_all)
    ry = max(y for _, y in xy_all)

    for m_obj in meshes:
        bm = bmesh.new()
        bm.from_mesh(m_obj.data)
        to_del = []
        for f in bm.faces:
            c = f.calc_center_median()
            # Delete low ground-skirt faces or nearly-horizontal outer puddle flanges below z_cut
            if c.z < z_cut * 0.72 or (c.z < z_cut and (abs(f.normal.z) > 0.62 or abs(c.x) > rx * 0.76 or abs(c.y) > ry * 0.76)):
                to_del.append(f)
        if to_del and len(to_del) < len(bm.faces) - 24:
            bmesh.ops.delete(bm, geom=to_del, context="FACES")
            loose_v = [v for v in bm.verts if not v.link_faces]
            if loose_v:
                bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
        bm.to_mesh(m_obj.data)
        bm.free()
        m_obj.data.update()

    z_rem = [v.co.z for m in meshes for v in m.data.vertices]
    if z_rem:
        new_min_z = min(z_rem)
        for m_obj in meshes:
            for v in m_obj.data.vertices:
                v.co.z -= new_min_z
            m_obj.data.update()


def apply_albedo_grade(mode: str) -> None:
    """Deterministically normalize embedded baseColor textures ONLY (never touch NormalGL / ORM Non-Color maps!)."""
    if not mode:
        return
    import numpy as np

    base_color_imgs = set()
    for mat in bpy.data.materials:
        if not mat.use_nodes or not mat.node_tree:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                bc_in = node.inputs.get("Base Color")
                if bc_in and bc_in.is_linked:
                    src = bc_in.links[0].from_node
                    if src.type == "TEX_IMAGE" and getattr(src, "image", None) is not None:
                        base_color_imgs.add(src.image)

    for img in bpy.data.images:
        if base_color_imgs and img not in base_color_imgs:
            continue
        iname_low = img.name.lower()
        if any(tok in iname_low for tok in ("normal", "orm", "rough", "metal", "nrm")):
            continue
        if getattr(img, "colorspace_settings", None) is not None and img.colorspace_settings.name == "Non-Color":
            continue
        w, h = img.size[0], img.size[1]
        if w <= 4 or h <= 4 or img.channels < 3:
            continue
        px = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, img.channels))
        rgb = px[..., :3]
        if mode == "cream_limestone":
            # Preserve green moss pixels (g > r + 0.03), remap muddy yellow-brown stone to warm cream-ivory limestone!
            r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
            is_moss = (g - r) > 0.025
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            # Lift dark muddy crevices into soft warm sandstone shadow & highlights into sunlit ivory
            norm_l = np.clip(0.56 + (luma - 0.42) * 0.68, 0.48, 0.99)
            cream_hi = np.array([0.96, 0.93, 0.85], dtype=np.float32)
            cream_lo = np.array([0.74, 0.68, 0.58], dtype=np.float32)
            t = np.clip((norm_l - 0.48) / 0.51, 0.0, 1.0)[..., None]
            stone_rgb = cream_lo * (1.0 - t) + cream_hi * t
            px[..., :3] = np.where(is_moss[..., None], rgb, stone_rgb)
            img.pixels.foreach_set(np.ascontiguousarray(px, dtype=np.float32).ravel())
            img.update()
            img.file_format = "PNG"
            img.pack()
        elif mode == "noble_castle_limestone":
            # Refine saturated yellow walls & bright cyan roofs into noble pale ivory-travertine limestone & soft royal slate-blue spires!
            r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            is_blue_roof = (b - r) > 0.06
            # Warm stone walls: soft travertine shadow -> luminous cream-ivory highlight
            t_s = np.clip((luma - 0.25) / 0.72, 0.0, 1.0)[..., None]
            stone_lo = np.array([0.70, 0.67, 0.64], dtype=np.float32)
            stone_hi = np.array([0.95, 0.92, 0.87], dtype=np.float32)
            wall_rgb = stone_lo * (1.0 - t_s) + stone_hi * t_s
            # Royal slate-cerulean spires: sophisticated dusty anime castle slate
            t_b = np.clip((luma - 0.18) / 0.68, 0.0, 1.0)[..., None]
            roof_lo = np.array([0.24, 0.34, 0.52], dtype=np.float32)
            roof_hi = np.array([0.46, 0.60, 0.78], dtype=np.float32)
            roof_rgb = roof_lo * (1.0 - t_b) + roof_hi * t_b
            px[..., :3] = np.where(is_blue_roof[..., None], roof_rgb, wall_rgb)
            img.pixels.foreach_set(np.ascontiguousarray(px, dtype=np.float32).ravel())
            img.update()
            img.file_format = "PNG"
            img.pack()
        elif mode == "sakura_blossom_tree":
            # Rich warm roasted-walnut furrowed bark contrasting cleanly against vibrant emerald woodland root moss!
            r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            is_moss = (g - r) > 0.020
            yy, xx = np.meshgrid(np.linspace(0.0, 1.0, h, dtype=np.float32), np.linspace(0.0, 1.0, w, dtype=np.float32), indexing="ij")
            bark_grain = (
                0.50
                + 0.30 * np.sin(xx * 380.0 + np.sin(yy * 32.0) * 3.5)
                + 0.20 * np.cos(xx * 820.0 - yy * 70.0)
            )
            t_b = np.clip((luma - 0.05) / 0.50 * 0.68 + bark_grain * 0.32, 0.0, 1.0)[..., None]
            bark_lo = np.array([0.33, 0.19, 0.12], dtype=np.float32)
            bark_hi = np.array([0.65, 0.44, 0.28], dtype=np.float32)
            bark_rgb = bark_lo * (1.0 - t_b) + bark_hi * t_b
            t_m = np.clip((luma - 0.08) / 0.52 * 0.75 + bark_grain * 0.25, 0.0, 1.0)[..., None]
            moss_lo = np.array([0.14, 0.38, 0.13], dtype=np.float32)
            moss_hi = np.array([0.32, 0.62, 0.22], dtype=np.float32)
            moss_rgb = moss_lo * (1.0 - t_m) + moss_hi * t_m
            px[..., :3] = np.where(is_moss[..., None], moss_rgb, bark_rgb)
            img.pixels.foreach_set(np.ascontiguousarray(px, dtype=np.float32).ravel())
            img.update()
            img.file_format = "PNG"
            img.pack()


def replace_tree_canopy_with_blossom_cards(meshes) -> list:
    """Strip solid opaque green decimated leaf-balloon faces, keep 100% of sculpted gnarled bark trunk & branches,
    and build a lush 3D multi-layered crown of 76 crossed blossom-bough cards ('SakuraBlossomCrown') for 2K alpha-cutout sakura rendering."""
    import numpy as np

    if not meshes:
        return meshes
    trunk_obj = meshes[0]
    bc_img = None
    for img in bpy.data.images:
        iname_low = img.name.lower()
        if any(tok in iname_low for tok in ("normal", "orm", "rough", "metal", "nrm")):
            continue
        if getattr(img, "colorspace_settings", None) is not None and img.colorspace_settings.name == "Non-Color":
            continue
        if img.size[0] > 4 and img.size[1] > 4 and img.channels >= 3:
            bc_img = img
            break
    if bc_img is None:
        return meshes

    w, h_px = bc_img.size[0], bc_img.size[1]
    if w <= 4 or h_px <= 4:
        return meshes
    px = np.array(bc_img.pixels[:], dtype=np.float32).reshape((h_px, w, bc_img.channels))

    bm = bmesh.new()
    bm.from_mesh(trunk_obj.data)
    uv_lay = bm.loops.layers.uv.active
    if uv_lay is None:
        bm.free()
        return meshes

    zs = [v.co.z for v in bm.verts]
    z_min, z_max = min(zs), max(zs)
    tree_h = max(1e-4, z_max - z_min)
    # Strictly restrict canopy leaf stripping & blossom card anchors to the upper 54% crown (z >= 0.46 * tree_h -> ZERO low trunk/balustrade clipping cards!)
    z_leaf_cut = z_min + tree_h * 0.46

    leaf_faces = []
    canopy_pts = []
    bark_sample_uv = (0.5, 0.5)
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z < z_min + tree_h * 0.35 and f.loops:
            bark_sample_uv = (f.loops[0][uv_lay].uv.x, f.loops[0][uv_lay].uv.y)
        if c.z < z_leaf_cut:
            continue
        # Protect central bark trunk & primary structural boughs from moss-tinted face deletion (0 trunk holes!)
        r_xy_c = math.hypot(c.x, c.y)
        if c.z < z_min + tree_h * 0.66 and r_xy_c < 0.82:
            continue
        u_avg = sum(lp[uv_lay].uv.x for lp in f.loops) / float(len(f.loops))
        v_avg = sum(lp[uv_lay].uv.y for lp in f.loops) / float(len(f.loops))
        ix = max(0, min(w - 1, int((u_avg % 1.0) * (w - 1))))
        iy = max(0, min(h_px - 1, int((v_avg % 1.0) * (h_px - 1))))
        r_c, g_c, b_c = float(px[iy, ix, 0]), float(px[iy, ix, 1]), float(px[iy, ix, 2])
        is_green_canopy = (g_c - r_c) > 0.024
        is_pink_canopy = (r_c > 0.48 and b_c > 0.38 and (r_c - g_c) > 0.055)
        if is_green_canopy or is_pink_canopy:
            leaf_faces.append(f)
            canopy_pts.append(c.copy())

    if len(canopy_pts) < 24:
        bm.free()
        return meshes

    # Delete solid opaque outer leaf-balloon faces, SEAL all amputated branch cross-sections watertight, and sculpt 7-lobe root toes!
    bmesh.ops.delete(bm, geom=leaf_faces, context="FACES")
    loose_v = [v for v in bm.verts if not v.link_faces]
    if loose_v:
        bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=3e-4)
    old_f_set = set(bm.faces)
    open_branch_edges = [e for e in bm.edges if e.is_boundary]
    if open_branch_edges:
        bmesh.ops.holes_fill(bm, edges=open_branch_edges, sides=160)
        capped_f = [f for f in bm.faces if f not in old_f_set]
        for cf in capped_f:
            cf.smooth = True
            for lp in cf.loops:
                copied_uv = False
                for olp in lp.vert.link_loops:
                    if olp.face in old_f_set:
                        lp[uv_lay].uv = olp[uvl].uv.copy() if (uvl := uv_lay) else bark_sample_uv
                        copied_uv = True
                        break
                if not copied_uv:
                    lp[uv_lay].uv = bark_sample_uv
        if capped_f:
            bmesh.ops.triangulate(bm, faces=capped_f, quad_method="BEAUTY", ngon_method="BEAUTY")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for v in bm.verts:
        h_rel = v.co.z - z_min
        if h_rel < 2.15:
            r_xy = math.hypot(v.co.x, v.co.y)
            if r_xy > 0.15:
                ang_r = math.atan2(v.co.y, v.co.x)
                # 7 organic gnarled buttress root toes with concave mossy hollows between toes
                toe_wave = 0.78 + 0.22 * math.cos(ang_r * 7.0 + math.sin(ang_r * 3.0) * 0.6)
                t_low = max(0.0, min(1.0, 1.0 - h_rel / 2.15))
                max_allow_r = (0.72 + 1.18 * (t_low ** 1.35)) * toe_wave
                if r_xy > max_allow_r:
                    new_r = max_allow_r + (r_xy - max_allow_r) * 0.22
                    sc_r = new_r / r_xy
                    v.co.x *= sc_r
                    v.co.y *= sc_r
    bm.to_mesh(trunk_obj.data)
    bm.free()
    trunk_obj.data.update()

    # Deterministic farthest-point sampling of 54 airy outer-branch crown anchor points (preserves natural interior sky windows at 80-180m!)
    step_sub = max(1, len(canopy_pts) // 1100)
    pool_raw = canopy_pts[::step_sub]
    crown_center = sum(pool_raw, Vector((0.0, 0.0, 0.0))) / float(len(pool_raw))
    dists = sorted((p - crown_center).length for p in pool_raw)
    min_shell_r = dists[len(dists) // 4] if len(dists) > 16 else 0.0
    pool = [p for p in pool_raw if (p - crown_center).length >= min_shell_r * 0.85] or pool_raw
    target_anchors = min(54, len(pool))
    anchors = [pool[0]]
    min_d2 = [(p - pool[0]).length_squared for p in pool]
    for _ in range(1, target_anchors):
        best_i = max(range(len(pool)), key=lambda idx: min_d2[idx])
        chosen = pool[best_i]
        anchors.append(chosen)
        for idx, p in enumerate(pool):
            d2 = (p - chosen).length_squared
            if d2 < min_d2[idx]:
                min_d2[idx] = d2

    print(f"[clean_and_decimate] Built SakuraBlossomCrown with {len(anchors)} airy 2K blossom boughs (stripped {len(leaf_faces)} solid balloon faces)")

    # Build 3D multi-angled crossed blossom-spray mesh ('SakuraBlossomCrown')
    crown_bm = bmesh.new()
    crown_uv = crown_bm.loops.layers.uv.new("UVMap")
    for idx, ap in enumerate(anchors):
        rad_dir = (ap - crown_center)
        if rad_dir.length < 1e-4:
            rad_dir = Vector((0.0, 0.0, 1.0))
        else:
            rad_dir.normalize()
        pos = ap + rad_dir * 0.12
        sc = 0.84 + 0.34 * (((idx * 47 + 13) % 100) / 100.0)
        hw = 1.12 * sc
        hh = 0.84 * sc
        base_yaw = float((idx * 137) % 360) * (math.pi / 180.0)
        for pl in range(2):
            yaw = base_yaw + pl * (math.pi * 0.5)
            tilt = 0.24 * math.sin(float(idx * 3 + pl))
            right_v = Vector((math.cos(yaw), math.sin(yaw), tilt * 0.35)).normalized()
            up_v = Vector((-math.sin(yaw) * tilt, math.cos(yaw) * tilt, 1.0)).normalized()
            # Gently arched quad (4 verts), clamped strictly above 0.42 * tree_h so boughs never clip ground balustrades!
            min_card_z = z_min + tree_h * 0.42
            p0 = pos - right_v * hw - up_v * hh
            p1 = pos + right_v * hw - up_v * hh
            p2 = pos + right_v * hw + up_v * hh + rad_dir * 0.14
            p3 = pos - right_v * hw + up_v * hh + rad_dir * 0.14
            if min(p0.z, p1.z) < min_card_z:
                lift_z = min_card_z - min(p0.z, p1.z)
                p0.z += lift_z; p1.z += lift_z; p2.z += lift_z; p3.z += lift_z
            v0 = crown_bm.verts.new(p0)
            v1 = crown_bm.verts.new(p1)
            v2 = crown_bm.verts.new(p2)
            v3 = crown_bm.verts.new(p3)
            f_q = crown_bm.faces.new((v0, v1, v2, v3))
            f_q.smooth = True
            # glTF flips V (gltf_v = 1 - blender_v), so bottom (v0,v1) gets blender_v=0.02 -> gltf_v=0.98, top (v3,v2) gets blender_v=0.98 -> gltf_v=0.02
            uvs = ((0.02, 0.02), (0.98, 0.02), (0.98, 0.98), (0.02, 0.98))
            for lp, uv_c in zip(f_q.loops, uvs):
                lp[crown_uv].uv = uv_c

    crown_me = bpy.data.meshes.new("SakuraBlossomCrown")
    crown_bm.to_mesh(crown_me)
    crown_bm.free()

    crown_mat = bpy.data.materials.new(name="SakuraBlossomCrownMat")
    crown_me.materials.append(crown_mat)
    crown_obj = bpy.data.objects.new("SakuraBlossomCrown", crown_me)
    bpy.context.collection.objects.link(crown_obj)
    return [trunk_obj, crown_obj]


def _find_3d_position_welded_islands(bm, weld_radius: float = 0.06) -> list:
    """Group faces into true 3D volumetric islands across UV seams using exact C++ KDTree spatial welding on boundary vertices."""
    from mathutils.kdtree import KDTree

    n_v = len(bm.verts)
    if n_v == 0:
        return []
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bnd_indices = [idx for idx, v in enumerate(bm.verts) if any(e.is_boundary for e in v.link_edges)]
    kd = None
    is_bnd = set(bnd_indices)
    if bnd_indices:
        kd = KDTree(len(bnd_indices))
        for idx in bnd_indices:
            kd.insert(bm.verts[idx].co, idx)
        kd.balance()

    visited = set()
    islands = []
    for f in bm.faces:
        if f in visited:
            continue
        comp = []
        stack = [f]
        visited.add(f)
        c_min_z = 1e18
        visited_bnd_v = set()
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for v in cur.verts:
                if v.co.z < c_min_z:
                    c_min_z = v.co.z
                for nf in v.link_faces:
                    if nf not in visited:
                        visited.add(nf)
                        stack.append(nf)
                if kd is not None and v.index in is_bnd and v.index not in visited_bnd_v:
                    visited_bnd_v.add(v.index)
                    for (_co, near_idx, _dist) in kd.find_range(v.co, weld_radius):
                        if near_idx not in visited_bnd_v:
                            visited_bnd_v.add(near_idx)
                            for nf2 in bm.verts[near_idx].link_faces:
                                if nf2 not in visited:
                                    visited.add(nf2)
                                    stack.append(nf2)
        islands.append((comp, c_min_z))
    return islands


def strip_floating_debris_islands(meshes, prune_spire_outliers: bool = False) -> None:
    """Delete true 3D disconnected floating face islands (exact KDTree UV-seam-safe!) so zero detached rock fragments float in mid-air."""
    for m_obj in meshes:
        if m_obj.name.startswith("SakuraBlossomCrown") or m_obj.name.startswith("PergolaWisteriaCrown"):
            continue
        bm = bmesh.new()
        bm.from_mesh(m_obj.data)
        if not bm.faces:
            bm.free()
            continue
        zs0 = [v.co.z for v in bm.verts]
        h0 = max(1.0, max(zs0) - min(zs0)) if zs0 else 1.0
        # Adaptive 3D weld tolerance (~0.25% of model height: 0.20m on 78m spire, 0.06m on 23m cliff -> welds all UV seams, severs any >0.25m air gap!)
        weld_r = max(0.04, h0 * 0.0028)
        islands = _find_3d_position_welded_islands(bm, weld_radius=weld_r)
        if len(islands) > 1:
            largest_n = max(len(c) for c, _ in islands)
            to_del = []
            for comp, _c_min_z in islands:
                if len(comp) < largest_n:
                    to_del.extend(comp)
            if to_del:
                bmesh.ops.delete(bm, geom=to_del, context="FACES")
                loose_v = [v for v in bm.verts if not v.link_faces]
                if loose_v:
                    bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
        bm.to_mesh(m_obj.data)
        bm.free()
        m_obj.data.update()


def add_bedrock_foundation_skirt(meshes, skirt_depth_m: float) -> None:
    """Extend a solid flared limestone foundation skirt downward below Z=0 so horizon landmarks never show flat-sliced floating bottoms."""
    if not meshes or skirt_depth_m <= 0.05:
        return
    m_obj = meshes[0]
    bm = bmesh.new()
    bm.from_mesh(m_obj.data)
    if not bm.verts:
        bm.free()
        return
    uv_lay = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    zs = [v.co.z for v in bm.verts]
    z_min, z_max = min(zs), max(zs)
    z_span = max(1e-4, z_max - z_min)
    low_cut = z_min + min(3.5, z_span * 0.10)
    low_pts = [v.co for v in bm.verts if v.co.z <= low_cut]
    if len(low_pts) < 6:
        low_pts = [v.co for v in bm.verts]
    cx = sum(p.x for p in low_pts) / float(len(low_pts))
    cy = sum(p.y for p in low_pts) / float(len(low_pts))

    # Sample an authentic stone UV from a low face so the extruded skirt uses the asset's real limestone texture!
    stone_uv = (0.5, 0.5)
    for f in bm.faces:
        if f.calc_center_median().z <= low_cut and f.loops:
            stone_uv = (f.loops[0][uv_lay].uv.x, f.loops[0][uv_lay].uv.y)
            break

    n_bins = 36
    radii = [0.5] * n_bins
    for p in low_pts:
        dx, dy = p.x - cx, p.y - cy
        r = math.hypot(dx, dy)
        ang = math.atan2(dy, dx)
        bi = int(((ang + math.pi) / (2.0 * math.pi)) * n_bins) % n_bins
        if r > radii[bi]:
            radii[bi] = r
    # Smooth radial profile so it hugs the sculpted spire/viaduct base seamlessly
    sm_r = []
    for i in range(n_bins):
        sm_r.append(0.25 * radii[(i - 1) % n_bins] + 0.50 * radii[i] + 0.25 * radii[(i + 1) % n_bins])

    top_ring = []
    bot_ring = []
    top_z = z_min + min(1.8, z_span * 0.045)
    bot_z = z_min - skirt_depth_m
    for i in range(n_bins):
        ang = -math.pi + (float(i) / float(n_bins)) * 2.0 * math.pi
        ca, sa = math.cos(ang), math.sin(ang)
        rt = max(0.6, sm_r[i] * 0.94)
        rb = max(0.9, sm_r[i] * 1.28)
        top_ring.append(bm.verts.new((cx + ca * rt, cy + sa * rt, top_z)))
        bot_ring.append(bm.verts.new((cx + ca * rb, cy + sa * rb, bot_z)))

    cap_top = bm.verts.new((cx, cy, top_z + 0.25))
    for i in range(n_bins):
        ni = (i + 1) % n_bins
        f_side = bm.faces.new((top_ring[i], bot_ring[i], bot_ring[ni], top_ring[ni]))
        f_side.smooth = True
        for lp in f_side.loops:
            lp[uv_lay].uv = stone_uv
        f_cap = bm.faces.new((cap_top, top_ring[i], top_ring[ni]))
        f_cap.smooth = True
        for lp in f_cap.loops:
            lp[uv_lay].uv = stone_uv

    bm.to_mesh(m_obj.data)
    bm.free()
    m_obj.data.update()


def repair_floral_pergola_arch(meshes) -> list:
    """Build crisp Classical Dressed-Limestone Plinth Columns + Slender Curved Antique Wrought-Iron Lattice Archway
    + Vibrant 2K Alpha-Cutout Climbing Pink Rose/Sakura Sprays & Cascading Purple Wisteria Garlands (0 melted Tripo lumps!)."""
    if not meshes:
        return meshes
    m_obj = meshes[0]
    bm = bmesh.new()
    bm.from_mesh(m_obj.data)
    uv_lay = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    # Sample bright warm cream-limestone UV & dark antique bronze-iron UV from the embedded texture (or clean procedural material)
    stone_uv = (0.5, 0.5)
    best_z = -1.0
    for f in bm.faces:
        fc = f.calc_center_median()
        if 1.0 < fc.z < 3.5 and f.loops and fc.z > best_z:
            stone_uv = (f.loops[0][uv_lay].uv.x, f.loops[0][uv_lay].uv.y)
            best_z = fc.z
    bm.clear()
    uv_lay = bm.loops.layers.uv.new("UVMap")

    def add_profile_extrusion(cx: float, cy: float, z0: float, z1: float, rx0: float, ry0: float, rx1: float, ry1: float, n_sides: int, fluting: float = 0.0):
        ring0 = []
        ring1 = []
        for k in range(n_sides):
            ang = (float(k) / float(n_sides)) * 2.0 * math.pi + (math.pi / float(n_sides))
            fl = 1.0 - fluting * (0.5 + 0.5 * math.cos(ang * 12.0))
            ca, sa = math.cos(ang), math.sin(ang)
            ring0.append(bm.verts.new((cx + ca * rx0 * fl, cy + sa * ry0 * fl, z0)))
            ring1.append(bm.verts.new((cx + ca * rx1 * fl, cy + sa * ry1 * fl, z1)))
        for k in range(n_sides):
            nk = (k + 1) % n_sides
            fq = bm.faces.new((ring0[k], ring0[nk], ring1[nk], ring1[k]))
            fq.smooth = (n_sides >= 12)
            u0 = float(k) / float(n_sides)
            u1 = float(k + 1) / float(n_sides)
            for lp, uvc in zip(fq.loops, ((u0, 0.2), (u1, 0.2), (u1, 0.8), (u0, 0.8))):
                lp[uv_lay].uv = stone_uv
        if abs(z1 - z0) < 0.35:
            cap_c = bm.verts.new((cx, cy, z1))
            for k in range(n_sides):
                nk = (k + 1) % n_sides
                fc = bm.faces.new((ring1[k], ring1[nk], cap_c))
                fc.smooth = False
                for lp in fc.loops:
                    lp[uv_lay].uv = stone_uv

    # 1. Twin Classical Dressed Cream-Limestone Plinths & Fluted Columns at Y = -4.25m and +4.25m (wide 8.5m base -> 11.9m scaled clear avenue span!)
    y_l, y_r = -4.25, 4.25
    z_cap = 4.20
    for py in (y_l, y_r):
        # Molded octagonal/square pedestal plinth (z = -0.35..0.95m)
        add_profile_extrusion(0.0, py, -0.35, 0.28, 0.72, 0.72, 0.68, 0.68, 8)
        add_profile_extrusion(0.0, py, 0.28, 0.42, 0.68, 0.68, 0.56, 0.56, 8)
        add_profile_extrusion(0.0, py, 0.42, 0.92, 0.56, 0.56, 0.54, 0.54, 8)
        add_profile_extrusion(0.0, py, 0.92, 1.04, 0.58, 0.58, 0.46, 0.46, 12)
        # Classical 12-flute tapered Corinthian/Doric column shaft (z = 1.04..3.88m)
        add_profile_extrusion(0.0, py, 1.04, 3.88, 0.43, 0.43, 0.37, 0.37, 24, fluting=0.07)
        # Carved capital necking, echinus & abacus cornice (z = 3.88..4.22m)
        add_profile_extrusion(0.0, py, 3.88, 4.04, 0.38, 0.38, 0.56, 0.56, 16)
        add_profile_extrusion(0.0, py, 4.04, 4.22, 0.64, 0.60, 0.66, 0.62, 8)

    bm.to_mesh(m_obj.data)
    bm.free()
    # Clean pure cream-limestone material on pillars so stylized_pbr_environment applies crisp 2K chiseled limestone relief!
    stone_mat = bpy.data.materials.new(name="PergolaCreamLimestoneMat")
    stone_mat.use_nodes = True
    bsdf_s = stone_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf_s:
        bsdf_s.inputs["Base Color"].default_value = (0.91, 0.88, 0.81, 1.0)
        bsdf_s.inputs["Roughness"].default_value = 0.72
    m_obj.data.materials.clear()
    m_obj.data.materials.append(stone_mat)
    m_obj.data.update()

    # 2. Slender Curved Dark Antique Wrought-Iron Filigree Lattice Archway ('PergolaWroughtIronLattice')
    iron_bm = bmesh.new()
    iron_uv = iron_bm.loops.layers.uv.new("UVMap")

    def add_iron_tube(p_a: Vector, p_b: Vector, rad_x: float, rad_z: float):
        d = p_b - p_a
        if d.length < 1e-4:
            return
        fwd = d.normalized()
        side = Vector((1.0, 0.0, 0.0)) if abs(fwd.x) < 0.85 else Vector((0.0, 1.0, 0.0))
        up = fwd.cross(side).normalized()
        side = up.cross(fwd).normalized()
        ra, rb = [], []
        for k in range(6):
            a = (float(k) / 6.0) * 2.0 * math.pi
            off = side * (math.cos(a) * rad_x) + up * (math.sin(a) * rad_z)
            ra.append(iron_bm.verts.new(p_a + off))
            rb.append(iron_bm.verts.new(p_b + off))
        for k in range(6):
            nk = (k + 1) % 6
            fq = iron_bm.faces.new((ra[k], rb[k], rb[nk], ra[nk]))
            fq.smooth = True
            for lp in fq.loops:
                lp[iron_uv].uv = (0.5, 0.5)

    arch_segs = 36
    arch_rise = 2.25
    # Lower & upper twin wrought-iron arch chords + delicate filigree scrollwork struts between chords!
    for rx in (-0.36, 0.36):
        low_pts, hi_pts = [], []
        for si in range(arch_segs + 1):
            t = float(si) / float(arch_segs)
            yy = y_l + (y_r - y_l) * t
            zz = z_cap + math.sin(t * math.pi) * arch_rise
            low_pts.append(Vector((rx, yy, zz)))
            hi_pts.append(Vector((rx, yy, zz + 0.34)))
        for si in range(arch_segs):
            add_iron_tube(low_pts[si], low_pts[si + 1], 0.048, 0.055)
            add_iron_tube(hi_pts[si], hi_pts[si + 1], 0.042, 0.048)
            # Filigree diagonal lattice truss web between lower & upper chords
            if si % 2 == 0:
                add_iron_tube(low_pts[si], hi_pts[si + 1], 0.024, 0.024)
            else:
                add_iron_tube(hi_pts[si], low_pts[si + 1], 0.024, 0.024)

    # 13 Transverse Wrought-Iron Trellis Purlins across the arch
    rafter_centers = []
    for ri in range(13):
        t = (float(ri) + 0.5) / 13.0
        yy = y_l + (y_r - y_l) * t
        zz = z_cap + math.sin(t * math.pi) * arch_rise + 0.36
        rafter_centers.append((t, Vector((0.0, yy, zz))))
        add_iron_tube(Vector((-0.62, yy, zz)), Vector((0.62, yy, zz)), 0.036, 0.036)

    iron_me = bpy.data.meshes.new("PergolaWroughtIronLattice")
    iron_bm.to_mesh(iron_me)
    iron_bm.free()
    iron_mat = bpy.data.materials.new(name="PergolaWroughtIronMat")
    iron_mat.use_nodes = True
    bsdf_i = iron_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf_i:
        bsdf_i.inputs["Base Color"].default_value = (0.20, 0.22, 0.24, 1.0)
        bsdf_i.inputs["Roughness"].default_value = 0.42
    iron_me.materials.append(iron_mat)
    iron_obj = bpy.data.objects.new("PergolaWroughtIronLattice", iron_me)
    bpy.context.collection.objects.link(iron_obj)

    # 3. Vibrant 2K Alpha-Cutout Pink Sakura/Rose Sprays ('SakuraBlossomCrown') along the upper arch & capitals!
    crown_bm = bmesh.new()
    crown_uv = crown_bm.loops.layers.uv.new("UVMap")
    for idx, (_t_r, rc) in enumerate(rafter_centers):
        for side_x in (-0.34, 0.34):
            pos = Vector((side_x, rc.y, rc.z + 0.14))
            hw, hh = 0.68, 0.48
            yaw = float((idx * 73 + (32 if side_x > 0 else 0)) % 360) * (math.pi / 180.0)
            for pl in range(2):
                a = yaw + pl * (math.pi * 0.5)
                rv = Vector((math.cos(a), math.sin(a), 0.14)).normalized()
                uv_v = Vector((0.0, 0.0, 1.0))
                v0 = crown_bm.verts.new(pos - rv * hw - uv_v * hh)
                v1 = crown_bm.verts.new(pos + rv * hw - uv_v * hh)
                v2 = crown_bm.verts.new(pos + rv * hw + uv_v * hh)
                v3 = crown_bm.verts.new(pos - rv * hw + uv_v * hh)
                fq = crown_bm.faces.new((v0, v1, v2, v3))
                fq.smooth = True
                for lp, uvc in zip(fq.loops, ((0.02, 0.02), (0.98, 0.02), (0.98, 0.98), (0.02, 0.98))):
                    lp[crown_uv].uv = uvc
    crown_me = bpy.data.meshes.new("SakuraBlossomCrown")
    crown_bm.to_mesh(crown_me)
    crown_bm.free()
    crown_mat = bpy.data.materials.new(name="SakuraBlossomCrownMat")
    crown_me.materials.append(crown_mat)
    crown_obj = bpy.data.objects.new("SakuraBlossomCrown", crown_me)
    bpy.context.collection.objects.link(crown_obj)

    # 4. Cascading Purple Wisteria & Emerald Ivy Garlands ('PergolaWisteriaCrown') hanging gracefully from the arch & wrapping the column capitals!
    wist_bm = bmesh.new()
    wist_uv = wist_bm.loops.layers.uv.new("UVMap")
    wist_pts = []
    for idx, (_t_r, rc) in enumerate(rafter_centers):
        if idx % 2 == 0:
            wist_pts.append((Vector((-0.38, rc.y, rc.z - 0.52)), 0.78, 0.68))
            wist_pts.append((Vector((0.38, rc.y, rc.z - 0.52)), 0.78, 0.68))
    for py_c in (y_l, y_r):
        for h_c in (2.2, 3.1, 3.9):
            sgn_in = 1.0 if py_c < 0.0 else -1.0
            wist_pts.append((Vector((0.0, py_c + sgn_in * 0.48, h_c)), 0.65, 0.72))
    for w_i, (wp, whw, whh) in enumerate(wist_pts):
        for pl in range(2):
            a = float((w_i * 57) % 360) * (math.pi / 180.0) + pl * (math.pi * 0.5)
            rv = Vector((math.cos(a), math.sin(a), 0.0)).normalized()
            uv_v = Vector((0.0, 0.0, 1.0))
            # glTF flips V: top (v3,v2) gets blender_v=0.98 -> gltf_v=0.02, bottom (v0,v1) gets blender_v=0.02 -> gltf_v=0.98
            v0 = wist_bm.verts.new(wp - rv * whw - uv_v * whh)
            v1 = wist_bm.verts.new(wp + rv * whw - uv_v * whh)
            v2 = wist_bm.verts.new(wp + rv * whw + uv_v * whh)
            v3 = wist_bm.verts.new(wp - rv * whw + uv_v * whh)
            fq = wist_bm.faces.new((v0, v1, v2, v3))
            fq.smooth = True
            for lp, uvc in zip(fq.loops, ((0.02, 0.02), (0.98, 0.02), (0.98, 0.98), (0.02, 0.98))):
                lp[wist_uv].uv = uvc
    wist_me = bpy.data.meshes.new("PergolaWisteriaCrown")
    wist_bm.to_mesh(wist_me)
    wist_bm.free()
    wist_mat = bpy.data.materials.new(name="PergolaWisteriaCrownMat")
    wist_me.materials.append(wist_mat)
    wist_obj = bpy.data.objects.new("PergolaWisteriaCrown", wist_me)
    bpy.context.collection.objects.link(wist_obj)

    return [m_obj, iron_obj, crown_obj, wist_obj]


def _periodic_fbm_2d(res: int, freq_base: int, octaves: int, seed_val: int):
    import numpy as np
    rng = np.random.default_rng(seed_val)
    acc = np.zeros((res, res), dtype=np.float32)
    amp = 0.55
    tot_amp = 0.0
    yy = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)[None, :]
    for oc in range(octaves):
        f = freq_base * (2 ** oc)
        grid = rng.random((f, f), dtype=np.float32)
        gx = xx * f
        gy = yy * f
        ix0 = np.floor(gx).astype(np.int32) % f
        iy0 = np.floor(gy).astype(np.int32) % f
        ix1 = (ix0 + 1) % f
        iy1 = (iy0 + 1) % f
        fx = gx - np.floor(gx)
        fy = gy - np.floor(gy)
        ux = fx * fx * (3.0 - 2.0 * fx)
        uy = fy * fy * (3.0 - 2.0 * fy)
        v00 = grid[iy0, ix0]
        v10 = grid[iy0, ix1]
        v01 = grid[iy1, ix0]
        v11 = grid[iy1, ix1]
        val = (v00 * (1.0 - ux) + v10 * ux) * (1.0 - uy) + (v01 * (1.0 - ux) + v11 * ux) * uy
        acc += val * amp
        tot_amp += amp
        amp *= 0.5
    return acc / max(tot_amp, 1e-5)


def _save_np_png(out_path: str, rgba_top_down, is_linear_data: bool = False):
    import numpy as np
    h, w, _ = rgba_top_down.shape
    arr = np.clip(rgba_top_down, 0.0, 1.0).astype(np.float32)
    if is_linear_data:
        # Blender's byte PNG saver applies Scene Linear -> sRGB OETF on float pixels[], so pre-invert sRGB OETF
        # so exact linear values (e.g., 0.5000 neutral normal -> byte 128!) land untouched in the 8-bit PNG!
        hi = arr[:, :, :3] > 0.04045
        lin_rgb = np.where(
            hi,
            np.power((np.maximum(arr[:, :, :3], 0.04045) + 0.055) / 1.055, 2.4),
            arr[:, :, :3] / 12.92,
        )
        arr = np.concatenate([lin_rgb.astype(np.float32), arr[:, :, 3:4]], axis=-1)
    flipped = np.flipud(arr).ravel()
    im = bpy.data.images.new("bake_tmp", width=w, height=h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = "sRGB"
    im.pixels.foreach_set(flipped)
    im.filepath_raw = out_path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def bake_anime_cobble_pbr_maps(out_dir: str, res: int = 2048):
    """
    Deterministically bake 2048x2048 100% seamless periodic Granblue Relink / Infinity Nikki / Ghibli
    Anime Gouache + 3D Pillow-Dome Cobblestone Albedo, Normal (OpenGL +Y), and Height/AO/Roughness maps.
    """
    import numpy as np
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(20261226)

    # 1. Generate 12 tightly-fitted undulating running-bond courses of hand-dressed European river-cobble setts on [0,1)^2 torus!
    n_rows = 12
    raw_rh = rng.uniform(0.88, 1.14, size=n_rows).astype(np.float32)
    row_heights = raw_rh / np.sum(raw_rh)
    row_y0 = np.concatenate([[0.0], np.cumsum(row_heights)[:-1]])

    stones = []
    for r_idx in range(n_rows):
        n_cols = int(rng.integers(8, 12))
        raw_cw = rng.uniform(0.76, 1.34, size=n_cols).astype(np.float32)
        col_widths = raw_cw / np.sum(raw_cw)
        col_x0 = np.concatenate([[0.0], np.cumsum(col_widths)[:-1]])
        row_shift = float(rng.uniform(0.0, 1.0))
        yc = float(row_y0[r_idx] + row_heights[r_idx] * 0.5)
        hr = float(row_heights[r_idx] * 0.5)
        for c_idx in range(n_cols):
            xc = float((col_x0[c_idx] + col_widths[c_idx] * 0.5 + row_shift) % 1.0)
            hw = float(col_widths[c_idx] * 0.5)
            # Tight, crisp European dressed-sett mortar joints (~2.5-3.5 cm in world space, matching Panel 1 & Courtyard stones!)
            gap_x = float(rng.uniform(0.0022, 0.0035))
            gap_y = float(rng.uniform(0.0022, 0.0034))
            sx = max(0.015, hw - gap_x)
            sy = max(0.015, hr - gap_y)
            rc = min(sx, sy) * float(rng.uniform(0.24, 0.48))  # Dressed stone corners with soft mason bevels
            ang = float(rng.uniform(-0.055, 0.055))
            tilt_x = float(rng.uniform(-0.13, 0.13))  # Individual stone bedding tilt so adjacent stones catch sun differently!
            tilt_y = float(rng.uniform(-0.13, 0.13))
            h_scale = float(rng.uniform(0.86, 1.06))
            mineral_id = float(rng.random())
            val_var = float(rng.uniform(0.91, 1.09))
            crack_ang = float(rng.uniform(0.0, math.pi))
            crack_off = float(rng.uniform(-0.55, 0.55))
            has_chip = float(rng.random()) < 0.42
            stones.append((xc, yc, sx, sy, rc, math.cos(ang), math.sin(ang), tilt_x, tilt_y, h_scale, mineral_id, val_var, crack_ang, crack_off, has_chip))

    yy = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)[None, :]

    # Periodic domain warp so mason courses gently wave & stone edges have hand-chiseled silhouette character!
    course_wave_y = 0.0065 * np.sin(xx * (2.0 * math.pi * 2.0) + 0.6) + 0.0035 * np.cos(xx * (2.0 * math.pi * 3.0) - 1.1)
    edge_wob_x = (_periodic_fbm_2d(res, 22, 3, 101) - 0.5) * 0.0075
    edge_wob_y = (_periodic_fbm_2d(res, 22, 3, 202) - 0.5) * 0.0075
    fine_grain = _periodic_fbm_2d(res, 56, 3, 303)
    micro_pock = _periodic_fbm_2d(res, 112, 2, 505)
    brush_f = _periodic_fbm_2d(res, 14, 2, 404)

    qx = (xx + edge_wob_x) % 1.0
    qy = (yy + course_wave_y + edge_wob_y) % 1.0

    best_sdf = np.full((res, res), 1.0, dtype=np.float32)
    stone_height = np.zeros((res, res), dtype=np.float32)
    stone_min_id = np.zeros((res, res), dtype=np.float32)
    stone_val = np.ones((res, res), dtype=np.float32)
    stone_bevel_mask = np.zeros((res, res), dtype=np.float32)
    stone_vein_mask = np.zeros((res, res), dtype=np.float32)

    for (xc, yc, sx, sy, rc, ca, sa, tx, ty, h_sc, m_id, v_var, c_ang, c_off, has_chip) in stones:
        dx = qx - xc
        dx -= np.round(dx)
        dy = qy - yc
        dy -= np.round(dy)
        rad_b = max(sx, sy) + 0.025
        ys, xs = np.where((np.abs(dx) < rad_b) & (np.abs(dy) < rad_b))
        if ys.size == 0:
            continue
        ldx = dx[ys, xs]
        ldy = dy[ys, xs]
        rx = ldx * ca + ldy * sa
        ry = -ldx * sa + ldy * ca
        bx = np.abs(rx) - (sx - rc)
        by = np.abs(ry) - (sy - rc)
        out_d = np.sqrt(np.maximum(bx, 0.0) ** 2 + np.maximum(by, 0.0) ** 2)
        in_d = np.minimum(np.maximum(bx, by), 0.0)
        sdf = out_d + in_d - rc

        closer = sdf < best_sdf[ys, xs]
        if not np.any(closer):
            continue
        cy = ys[closer]
        cx = xs[closer]
        csdf = sdf[closer]
        crx = rx[closer]
        cry = ry[closer]
        best_sdf[cy, cx] = csdf

        inside = csdf < 0.0
        if np.any(inside):
            iy = cy[inside]
            ix = cx[inside]
            d_in = -csdf[inside]
            min_half = min(sx, sy)
            # Flat-plateau dressed stone top + crisp 45-deg chiseled chamfer (matches Target Panel 1 & eliminates fish-scale dome shearing!)
            bevel_t = np.clip(d_in / max(min_half * 0.24, 1e-4), 0.0, 1.0)
            shoulder = np.power(bevel_t, 0.56) * 0.78
            nx_loc = crx[inside] / max(sx, 1e-4)
            ny_loc = cry[inside] / max(sy, 1e-4)
            r2_loc = np.clip(nx_loc * nx_loc + ny_loc * ny_loc, 0.0, 1.0)
            pillow_dome = np.sqrt(np.maximum(0.0, 1.0 - r2_loc * 0.58)) * 0.11
            tilt_plane = (nx_loc * tx + ny_loc * ty) * 0.55 * bevel_t
            chisel_facet = ((fine_grain[iy, ix] - 0.5) * 0.044 + (micro_pock[iy, ix] - 0.5) * 0.020) * bevel_t
            vein = np.zeros_like(d_in)
            if has_chip:
                c_proj = nx_loc * math.cos(c_ang) + ny_loc * math.sin(c_ang) - c_off + (fine_grain[iy, ix] - 0.5) * 0.22
                vein = np.exp(-((c_proj / 0.055) ** 2)) * bevel_t
                chisel_facet -= vein * 0.050
            h_val = np.clip((0.10 + (shoulder + pillow_dome) * h_sc + tilt_plane + chisel_facet), 0.08, 1.0)
            stone_height[iy, ix] = h_val
            stone_min_id[iy, ix] = m_id
            stone_val[iy, ix] = v_var
            stone_bevel_mask[iy, ix] = np.exp(-(((bevel_t - 0.68) / 0.20) ** 2))
            stone_vein_mask[iy, ix] = vein

    in_mortar = best_sdf >= 0.0
    mortar_h = 0.025 + fine_grain * 0.035
    H = np.where(in_mortar, mortar_h, stone_height).astype(np.float32)

    H_blur = (
        H * 0.38
        + (np.roll(H, 1, 0) + np.roll(H, -1, 0) + np.roll(H, 1, 1) + np.roll(H, -1, 1)) * 0.105
        + (np.roll(np.roll(H, 1, 0), 1, 1) + np.roll(np.roll(H, 1, 0), -1, 1)
           + np.roll(np.roll(H, -1, 0), 1, 1) + np.roll(np.roll(H, -1, 0), -1, 1)) * 0.05
    ).astype(np.float32)

    # 2. Linear Tangent-Space Normal Map (exact RGB 128,128,255 on flat mortar & flat stone plateaus!)
    dH_du = ((np.roll(H_blur, -1, axis=1) - np.roll(H_blur, 1, axis=1)) * 0.5
             + (np.roll(H_blur, -3, axis=1) - np.roll(H_blur, 3, axis=1)) * 0.32)
    dH_dv = ((np.roll(H_blur, -1, axis=0) - np.roll(H_blur, 1, axis=0)) * 0.5
             + (np.roll(H_blur, -3, axis=0) - np.roll(H_blur, 3, axis=0)) * 0.32)
    n_strength = 16.5
    nx_map = -dH_du * n_strength
    ny_map = dH_dv * n_strength
    nz_map = np.ones_like(nx_map)
    n_len = np.sqrt(nx_map * nx_map + ny_map * ny_map + nz_map * nz_map)
    nrm_rgb = np.stack([
        (nx_map / n_len) * 0.5 + 0.5,
        (ny_map / n_len) * 0.5 + 0.5,
        (nz_map / n_len) * 0.5 + 0.5,
        np.ones_like(H_blur),
    ], axis=-1)

    # 3. Linear 8-Direction Horizon-Raymarched Cavity AO + Stylized Satin-Crown Roughness
    occ = np.zeros_like(H_blur)
    dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)]
    for (ox, oy) in dirs:
        d_scale = 1.0 / math.sqrt(ox * ox + oy * oy)
        max_elev = np.zeros_like(H_blur)
        for step_px in (2, 5, 10, 18):
            shifted = np.roll(np.roll(H_blur, -oy * step_px, axis=0), -ox * step_px, axis=1)
            elev = np.maximum(0.0, shifted - H_blur) / (float(step_px) * d_scale * 0.016)
            max_elev = np.maximum(max_elev, elev)
        occ += np.clip(max_elev, 0.0, 1.0)
    ao_map = np.clip(1.0 - (occ / 8.0) * 0.86, 0.14, 1.0)
    rough_map = np.where(in_mortar, 0.95, np.clip(0.48 - stone_bevel_mask * 0.08 + (fine_grain - 0.5) * 0.12, 0.36, 0.68))
    hao_rgba = np.stack([H_blur, ao_map, rough_map, np.ones_like(H_blur)], axis=-1)

    # 4. Target Panel 1 Warm Sunlit Ochre, Travertine Cream, Buff Sandstone & Soft Dove-Slate Gouache Albedo + Deep Umber Recessed Mortar!
    c_ochre = np.array([0.85, 0.72, 0.51], dtype=np.float32)
    c_cream = np.array([0.88, 0.82, 0.71], dtype=np.float32)
    c_buff = np.array([0.79, 0.71, 0.60], dtype=np.float32)
    c_dove = np.array([0.69, 0.71, 0.74], dtype=np.float32)

    alb = np.zeros((res, res, 3), dtype=np.float32)
    m1 = stone_min_id < 0.32
    m2 = (stone_min_id >= 0.32) & (stone_min_id < 0.64)
    m3 = (stone_min_id >= 0.64) & (stone_min_id < 0.84)
    m4 = stone_min_id >= 0.84
    alb[m1] = c_ochre
    alb[m2] = c_cream
    alb[m3] = c_buff
    alb[m4] = c_dove

    gouache_mod = (0.93 + brush_f * 0.13 + (fine_grain - 0.5) * 0.07 + (micro_pock - 0.5) * 0.03) * stone_val
    alb = (
        alb * gouache_mod[:, :, None]
        + stone_bevel_mask[:, :, None] * np.array([0.055, 0.050, 0.038], dtype=np.float32)
        - stone_vein_mask[:, :, None] * np.array([0.065, 0.062, 0.058], dtype=np.float32)
    )

    mortar_col = np.array([0.22, 0.19, 0.17], dtype=np.float32)[None, None, :] * (0.82 + fine_grain[:, :, None] * 0.28)
    moss_patch = np.clip((brush_f - 0.58) * 2.2, 0.0, 0.44)[:, :, None]
    mortar_col = mortar_col * (1.0 - moss_patch) + np.array([0.24, 0.36, 0.21], dtype=np.float32)[None, None, :] * moss_patch

    stone_blend = np.clip((-best_sdf) / 0.0020, 0.0, 1.0)[:, :, None]
    final_alb = mortar_col * (1.0 - stone_blend) + alb * stone_blend
    alb_rgba = np.concatenate([np.clip(final_alb, 0.0, 1.0), np.ones((res, res, 1), dtype=np.float32)], axis=-1)

    _save_np_png(os.path.join(out_dir, "tex_cobble_village_road_albedo.png"), alb_rgba, is_linear_data=False)
    _save_np_png(os.path.join(out_dir, "tex_cobble_village_road_normal.png"), nrm_rgb, is_linear_data=True)
    _save_np_png(os.path.join(out_dir, "tex_cobble_village_road_height_ao.png"), hao_rgba, is_linear_data=True)
    print(f"[clean_and_decimate] PASS: Baked linear-calibrated 2048x2048 3D-Domed Anime Cobblestone maps to {out_dir}")


def inspect_bridge_deck_profile(meshes):
    import numpy as np
    pts = []
    for m in meshes:
        mw = m.matrix_world
        for p in m.data.polygons:
            wn = (mw.to_3x3() @ p.normal).normalized()
            # In Blender Z-up: upward-facing roadway/parapet top faces have wn.z > 0.7
            if wn.z > 0.72:
                wc = mw @ p.center
                pts.append((wc.x, wc.y, wc.z))
    arr = np.array(pts, dtype=np.float32)
    # Roadway center strip is |x| < 2.2 in Blender X (= Godot X)
    deck = arr[np.abs(arr[:, 0]) < 2.2]
    parapet = arr[np.abs(arr[:, 0]) > 3.5]
    print(f"[inspect_bridge] deck_pts={len(deck)} z_min={deck[:,2].min():.3f} z_max={deck[:,2].max():.3f} y_span=({deck[:,1].min():.2f}..{deck[:,1].max():.2f})")
    for y_bin in np.linspace(-6.2, 6.2, 13):
        sub = deck[np.abs(deck[:, 1] - y_bin) < 0.65]
        if len(sub) > 0:
            print(f"  y_loc={y_bin:+5.2f} -> z_deck_med={np.median(sub[:,2]):.3f} z_deck_max={sub[:,2].max():.3f}")
    if len(parapet) > 0:
        print(f"[inspect_bridge] parapet |x| min={np.abs(parapet[:,0]).min():.3f} max={np.abs(parapet[:,0]).max():.3f} z_top_max={parapet[:,2].max():.3f}")


def repair_stone_arch_bridge_deck(meshes):
    """
    Add a precision conformal BridgeCobblestoneDeck child mesh sitting +0.032m proud of kit_stone_arch_bridge.glb's
    arched roadway deck between the inner parapet walls (eliminating the flat 45 px/m deck & dark decimation triangle!).
    """
    import numpy as np
    from mathutils.bvhtree import BVHTree

    # Flatten transforms on existing bridge mesh(es) without altering origin/bounds
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or ("BridgeCobblestoneDeck" in obj.name):
            bpy.data.objects.remove(obj, do_unlink=True)
    for me_old in list(bpy.data.meshes):
        if "BridgeCobblestoneDeck" in me_old.name and me_old.users == 0:
            bpy.data.meshes.remove(me_old)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]

    # Step 1: Recenter stone bridge X to the true midpoint of its twin upper stone parapets (|y| < 2.8, z > 3.25)!
    # (Original Tripo bridge had a +X wooden wing fence that shifted the stone masonry centerline to X = -2.01m!)
    upper_parapet_xs = [
        v.co.x for m in meshes for v in m.data.vertices
        if abs(v.co.y) < 2.8 and v.co.z > 3.25
    ]
    if upper_parapet_xs:
        px_min = float(min(upper_parapet_xs))
        px_max = float(max(upper_parapet_xs))
        true_x_mid = 0.5 * (px_min + px_max)
        outer_half_w = 0.5 * (px_max - px_min)
        if abs(true_x_mid) > 1e-4:
            for m in meshes:
                for v in m.data.vertices:
                    v.co.x -= true_x_mid
                m.data.update()
    else:
        outer_half_w = 2.50

    # Step 2: Mirror clean -Y -> +Y AND clean -X -> +X (eliminates 100% of +X wooden wing-rail remnants & enforces 4-quadrant bilateral stone symmetry!),
    # then widen ONLY the central roadway span (keeping 1.02m stone parapet thickness crisp & un-stretched!) so inner parapets sit at X = +-2.55m (+-3.01m world)!
    for m in meshes:
        bm_sym = bmesh.new()
        bm_sym.from_mesh(m.data)
        for plane_normal in (Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0))):
            bmesh.ops.bisect_plane(
                bm_sym,
                geom=list(bm_sym.verts) + list(bm_sym.edges) + list(bm_sym.faces),
                dist=1e-4,
                plane_co=Vector((0.0, 0.0, 0.0)),
                plane_no=plane_normal,
                clear_inner=False,
                clear_outer=True,
            )
            uv_layers = list(bm_sym.loops.layers.uv.values())
            neg_faces = list(bm_sym.faces)
            vert_map = {}
            is_x_mirror = (abs(plane_normal.x) > 0.5)
            for v in list(bm_sym.verts):
                coord_val = v.co.x if is_x_mirror else v.co.y
                if abs(coord_val) <= 1e-4:
                    if is_x_mirror:
                        v.co.x = 0.0
                    else:
                        v.co.y = 0.0
                    vert_map[v] = v
                else:
                    if is_x_mirror:
                        nv = bm_sym.verts.new((-v.co.x, v.co.y, v.co.z))
                    else:
                        nv = bm_sym.verts.new((v.co.x, -v.co.y, v.co.z))
                    vert_map[v] = nv
            for f in neg_faces:
                orig_loops = list(f.loops)
                mir_verts = [vert_map[lp.vert] for lp in reversed(orig_loops)]
                if len(set(mir_verts)) < 3:
                    continue
                try:
                    nf = bm_sym.faces.new(mir_verts)
                    nf.material_index = f.material_index
                    nf.smooth = True
                    for nlp, olp in zip(nf.loops, reversed(orig_loops)):
                        for uvl in uv_layers:
                            nlp[uvl].uv = olp[uvl].uv.copy()
                except ValueError:
                    pass
        # Seal any open underside/end boundary loops BEFORE recalc_face_normals so inner stone parapet normals NEVER flip inward!
        bmesh.ops.remove_doubles(bm_sym, verts=list(bm_sym.verts), dist=3e-4)
        b_ed_sym = [e for e in bm_sym.edges if e.is_boundary]
        if b_ed_sym:
            old_sym_f = set(bm_sym.faces)
            bmesh.ops.holes_fill(bm_sym, edges=b_ed_sym, sides=96)
            new_sym_f = [f for f in bm_sym.faces if f not in old_sym_f]
            uv_ls_sym = list(bm_sym.loops.layers.uv.values())
            for nf_s in new_sym_f:
                nf_s.smooth = True
                for lp_s in nf_s.loops:
                    for uvl_s in uv_ls_sym:
                        for olp_s in lp_s.vert.link_loops:
                            if olp_s.face in old_sym_f:
                                lp_s[uvl_s].uv = olp_s[uvl_s].uv.copy()
                                break
            if new_sym_f:
                bmesh.ops.triangulate(bm_sym, faces=new_sym_f, quad_method="BEAUTY", ngon_method="BEAUTY")
        bmesh.ops.recalc_face_normals(bm_sym, faces=list(bm_sym.faces))
        if outer_half_w < 3.10:
            # Idempotent roadway widening: expands inner roadway from +-1.48m to +-2.55m while translating stone parapets rigidly (0 masonry distortion!)
            for v in bm_sym.verts:
                ax = abs(v.co.x)
                if ax <= 1.48:
                    v.co.x = v.co.x * (2.55 / 1.48)
                else:
                    v.co.x = math.copysign(2.55 + (ax - 1.48), v.co.x)
        bm_sym.to_mesh(m.data)
        m.data.update()
        bm_sym.free()

    # Measure inner parapet X bounds on the clean 4-quadrant symmetric stone bridge (|y| < 2.8, z > 3.20)
    left_parapet_xs = []
    right_parapet_xs = []
    for m in meshes:
        for v in m.data.vertices:
            if abs(v.co.y) < 2.8 and v.co.z > 3.20:
                if v.co.x < -1.2:
                    left_parapet_xs.append(v.co.x)
                elif v.co.x > 1.2:
                    right_parapet_xs.append(v.co.x)
    left_inner_x = float(np.percentile(left_parapet_xs, 92.0)) if left_parapet_xs else -2.55
    right_inner_x = float(np.percentile(right_parapet_xs, 8.0)) if right_parapet_xs else 2.55
    print(f"[repair_stone_bridge] 4-quadrant symmetric centered stone arch! roadway inner_x=[{left_inner_x:.3f}..{right_inner_x:.3f}]")

    # Build BVH over symmetric bridge masonry to raycast exact roadway surface height z(x, y) strictly between inner parapets!
    all_v = []
    all_p = []
    v_off = 0
    for m in meshes:
        for v in m.data.vertices:
            all_v.append(v.co.copy())
        for p in m.data.polygons:
            all_p.append(tuple(vi + v_off for vi in p.vertices))
        v_off += len(m.data.vertices)
    bvh = BVHTree.FromPolygons(all_v, all_p)

    ny_rows = 44
    nx_cols = 18
    ys = np.linspace(-5.50, 5.50, ny_rows + 1)
    deck_mid_x = 0.0
    # Tuck BridgeCobblestoneDeck 0.34m deep inside the solid inner stone parapet core so ZERO side gap/sliver can ever appear!
    xl_fixed = left_inner_x - 0.34
    xr_fixed = right_inner_x + 0.34

    # Sample centerline profile z_row(y) via downward raycast across center roadway strip, keeping ends level with riverbank road plane!
    row_z = np.zeros(ny_rows + 1, dtype=np.float32)
    for ri, yv in enumerate(ys):
        hits = []
        for xv in (-1.2, -0.6, 0.0, 0.6, 1.2):
            loc, nrm, _idx, _dist = bvh.ray_cast(Vector((float(xv), float(yv), 3.55)), Vector((0.0, 0.0, -1.0)), 4.0)
            if loc is not None and nrm.z > 0.45:
                hits.append(loc.z)
        raw_z = float(np.median(hits)) if hits else 1.84
        # Keep approach apron inside abutments (|yv| > 3.9) aligned with riverbank road elevation (~world_Y -0.12m = local_Z 1.85m) so ZERO vertical gap forms!
        row_z[ri] = max(raw_z, 1.84 - 0.05 * max(0.0, abs(float(yv)) - 3.9))
    for _it in range(6):
        pad = np.pad(row_z, (1, 1), mode="edge")
        row_z = (pad[:-2] * 0.25 + pad[1:-1] * 0.50 + pad[2:] * 0.25).astype(np.float32)

    bm = bmesh.new()
    uv_lay = bm.loops.layers.uv.new("UVMap")
    col_lay = bm.loops.layers.color.new("Color")
    grid_v = []
    grid_u = []
    for ri in range(ny_rows + 1):
        yv = float(ys[ri])
        zv_base = float(row_z[ri]) + 0.105
        end_t = max(0.0, min(1.0, (5.50 - abs(yv)) / 0.55))
        xl_cur = xl_fixed
        xr_cur = xr_fixed
        x_hw_r = max(1.4, 0.5 * (xr_cur - xl_cur))
        row_verts = []
        row_us = []
        for ci in range(nx_cols + 1):
            t_col = float(ci) / float(nx_cols)
            xv = xl_cur + t_col * (xr_cur - xl_cur)
            crown = (1.0 - (xv / x_hw_r) ** 2) * 0.026
            zv = zv_base + crown - (1.0 - end_t) * 0.055
            row_verts.append(bm.verts.new((xv, yv, zv)))
            # Exact world-meter UV.x matching TrackSplineRibbon3D (bridge X scale = 1.18, road_width_m = 8.80 -> 1.0 UV.x = 8.80m!)
            row_us.append(0.5 + ((xv - deck_mid_x) * 1.18) / 8.80)
        grid_v.append(row_verts)
        grid_u.append(row_us)

    for ri in range(ny_rows):
        # Exact world-meter UV.y matching TrackSplineRibbon3D (bridge Z scale = 1.42, * 0.24 repeats/m)
        v0_uv = ((float(ys[ri]) + 5.50) * 1.42) * 0.24
        v1_uv = ((float(ys[ri + 1]) + 5.50) * 1.42) * 0.24
        e0 = min(1.0, min(ri, ny_rows - ri) / 2.0)
        e1 = min(1.0, min(ri + 1, ny_rows - (ri + 1)) / 2.0)
        for ci in range(nx_cols):
            u00 = grid_u[ri][ci]
            u01 = grid_u[ri][ci + 1]
            u11 = grid_u[ri + 1][ci + 1]
            u10 = grid_u[ri + 1][ci]
            va = grid_v[ri][ci]
            vb = grid_v[ri][ci + 1]
            vc = grid_v[ri + 1][ci + 1]
            vd = grid_v[ri + 1][ci]
            fq = bm.faces.new((va, vb, vc, vd))
            fq.smooth = True
            uvs = ((u00, 1.0 - v0_uv), (u01, 1.0 - v0_uv), (u11, 1.0 - v1_uv), (u10, 1.0 - v1_uv))
            es = (e0, e0, e1, e1)
            for lp, uvc, ev in zip(fq.loops, uvs, es):
                lp[uv_lay].uv = uvc
                lp[col_lay] = (1.0, max(0.85, ev), 0.0, 1.0)

    deck_me = bpy.data.meshes.new("BridgeCobblestoneDeck")
    bm.to_mesh(deck_me)
    bm.free()
    deck_mat = bpy.data.materials.new(name="BridgeCobblestoneDeckMat")
    deck_me.materials.append(deck_mat)
    deck_obj = bpy.data.objects.new("BridgeCobblestoneDeck", deck_me)
    bpy.context.collection.objects.link(deck_obj)
    return meshes + [deck_obj]


def repair_rose_triumphal_arch_lintel(meshes):
    """
    Seal the decimated hollow notches across the top marble architrave cross-beam of kit_rose_triumphal_arch.glb
    with a clean sculpted classical ivory-marble architrave beam (using a pure stone-white UV region from the arch's own material!).
    """
    import numpy as np
    if not meshes:
        return
    m0 = meshes[0]
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = m0
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # First strip any previously-inserted constant-UV box faces so re-runs are 100% idempotent!
    bm_clean_a = bmesh.new()
    bm_clean_a.from_mesh(m0.data)
    uv_ca = bm_clean_a.loops.layers.uv.active
    if uv_ca is not None:
        old_box_f = []
        for f in bm_clean_a.faces:
            us_f = [lp[uv_ca].uv.x for lp in f.loops]
            vs_f = [lp[uv_ca].uv.y for lp in f.loops]
            if (max(us_f) - min(us_f)) < 1e-4 and (max(vs_f) - min(vs_f)) < 1e-4:
                old_box_f.append(f)
        if old_box_f:
            bmesh.ops.delete(bm_clean_a, geom=old_box_f, context="FACES")
            lv_a = [v for v in bm_clean_a.verts if not v.link_faces]
            if lv_a:
                bmesh.ops.delete(bm_clean_a, geom=lv_a, context="VERTS")
            bm_clean_a.to_mesh(m0.data)
            m0.data.update()
    bm_clean_a.free()

    vs = np.array([[v.co.x, v.co.y, v.co.z] for m in meshes for v in m.data.vertices], dtype=np.float32)
    z_min, z_max = float(vs[:, 2].min()), float(vs[:, 2].max())
    z_span = max(0.1, z_max - z_min)
    # Find brightest warm-cream marble UV patch on the arch texture
    marble_uv = (0.5, 0.5)
    for mat in m0.data.materials:
        if mat and mat.node_tree:
            for nd in mat.node_tree.nodes:
                if nd.type == "TEX_IMAGE" and nd.image and nd.image.size[0] > 0:
                    w, h = nd.image.size[0], nd.image.size[1]
                    px = np.array(nd.image.pixels[:], dtype=np.float32).reshape((h, w, 4))
                    rgb = px[:, :, :3]
                    luma = rgb[:, :, 0] * 0.30 + rgb[:, :, 1] * 0.59 + rgb[:, :, 2] * 0.11
                    chroma = np.max(rgb, axis=2) - np.min(rgb, axis=2)
                    warmth = rgb[:, :, 0] - rgb[:, :, 2]
                    score = np.where((luma > 0.72) & (luma < 0.94) & (chroma < 0.14) & (warmth >= -0.02), luma + warmth * 0.5, -1.0)
                    best_idx = int(np.argmax(score))
                    by, bx = divmod(best_idx, w)
                    marble_uv = (float(bx) / max(1, w - 1), float(by) / max(1, h - 1))
                    break
    band = vs[(vs[:, 2] >= z_min + z_span * 0.72) & (vs[:, 2] <= z_min + z_span * 0.83)]
    if len(band) < 12:
        return
    x_span = float(np.percentile(band[:, 0], 96) - np.percentile(band[:, 0], 4))
    y_span = float(np.percentile(band[:, 1], 96) - np.percentile(band[:, 1], 4))
    bm_b = bmesh.new()
    uv_l = bm_b.loops.layers.uv.new("UVMap")

    # Build a 4-tier Classical Molded Entablature (Upper Projecting Cornice + Stepped Dentil Band + Recessed Frieze + Lower Astragal Molding!)
    z_lo = z_min + z_span * 0.722
    z_hi = z_min + z_span * 0.838
    z_h = z_hi - z_lo
    tiers = [
        (0.00, 0.18, 0.085, 0.015),  # Lower projecting architrave astragal ledge
        (0.18, 0.68, 0.042, 0.000),  # Recessed central classical frieze panel
        (0.68, 0.84, 0.078, 0.012),  # Stepped mid-cornice band
        (0.84, 1.00, 0.115, 0.025),  # Projecting top classical cornice crown
    ]
    span_lo_p = float(np.percentile(band[:, 0] if x_span > y_span else band[:, 1], 7))
    span_hi_p = float(np.percentile(band[:, 0] if x_span > y_span else band[:, 1], 93))
    th_lo_p = float(np.percentile(band[:, 1] if x_span > y_span else band[:, 0], 5))
    th_hi_p = float(np.percentile(band[:, 1] if x_span > y_span else band[:, 0], 95))

    for (tz0, tz1, th_out, sp_out) in tiers:
        res_c = bmesh.ops.create_cube(bm_b, size=1.0)
        c_verts = res_c["verts"]
        za = z_lo + z_h * tz0
        zb = z_lo + z_h * tz1
        slo = span_lo_p - sp_out
        shi = span_hi_p + sp_out
        tlo = th_lo_p - th_out
        thi = th_hi_p + th_out
        for v in c_verts:
            if x_span > y_span:
                v.co.x = slo + (v.co.x + 0.5) * (shi - slo)
                v.co.y = tlo + (v.co.y + 0.5) * (thi - tlo)
            else:
                v.co.x = tlo + (v.co.x + 0.5) * (thi - tlo)
                v.co.y = slo + (v.co.y + 0.5) * (shi - slo)
            v.co.z = za + (v.co.z + 0.5) * (zb - za)
    bmesh.ops.bevel(bm_b, geom=list(bm_b.edges), offset=0.012, segments=1, affect="EDGES")
    for f in bm_b.faces:
        f.smooth = False
        for li_p, lp in enumerate(f.loops):
            # Subtle 0.006 UV jitter around warm cream marble patch so it carries stone texture & is identifiable cleanly
            jit_u = ((li_p % 2) - 0.5) * 0.006
            jit_v = ((li_p // 2) - 0.5) * 0.006
            lp[uv_l].uv = (min(0.99, max(0.01, marble_uv[0] + jit_u)), min(0.99, max(0.01, marble_uv[1] + jit_v)))
    # Merge sculpted architrave core into m0
    bm_main = bmesh.new()
    bm_main.from_mesh(m0.data)
    me_tmp = bpy.data.meshes.new("_tmp_lintel")
    bm_b.to_mesh(me_tmp)
    bm_b.free()
    bm_main.from_mesh(me_tmp)
    bpy.data.meshes.remove(me_tmp)
    bm_main.to_mesh(m0.data)
    bm_main.free()
    m0.data.update()
    print(f"[repair_rose_arch_lintel] Sealed classical marble architrave beam z=[{z_lo:.2f}..{z_hi:.2f}] uv={marble_uv}")


def seal_spire_watertight_core(meshes) -> None:
    """
    Eliminates all dark/see-through decimation gaps on tall limestone sky-spires:
    1) Recalculates all face normals strictly outward and fills boundary loops up to 96 sides.
    2) Embeds a clean tapered warm-ivory limestone core inside the spire's medial profile (using the spire's
       own brightest limestone UV texel) so zero dark cavities or gaps can ever show through from any angle.
    """
    import numpy as np
    for m_obj in meshes:
        seal_small_boundary_holes(m_obj, max_sides=96)
        bm = bmesh.new()
        bm.from_mesh(m_obj.data)
        if not bm.faces:
            bm.free()
            continue
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        uv_lay = bm.loops.layers.uv.active
        # Find a clean sunlit ivory-limestone UV coordinate (median UV of upper-half faces, avoiding dark ground shadow pixels)
        pts_z = [v.co.z for v in bm.verts]
        z_min = min(pts_z)
        z_max = max(pts_z)
        z_span = max(1.0, z_max - z_min)
        sample_uvs = []
        if uv_lay is not None:
            for f in bm.faces:
                fc = f.calc_center_median()
                if fc.z > z_min + z_span * 0.35 and f.normal.z > -0.1:
                    for lp in f.loops:
                        sample_uvs.append((lp[uv_lay].uv.x, lp[uv_lay].uv.y))
        stone_uv = (
            float(np.median([u for u, _ in sample_uvs])) if sample_uvs else 0.5,
            float(np.median([v for _, v in sample_uvs])) if sample_uvs else 0.5,
        )
        # Measure spire radial envelope along 16 vertical slices & build recessed 12-sided stone core (68% inner radius)
        n_slices = 16
        n_sides = 12
        rings = []
        for si in range(n_slices + 1):
            t = float(si) / float(n_slices)
            zc = z_min + z_span * (0.02 + 0.91 * t)
            band = z_span * 0.055
            band_pts = [v.co for v in bm.verts if abs(v.co.z - zc) <= band]
            if len(band_pts) < 6:
                r_core = max(0.35, (1.0 - t) * 4.2)
                cx, cy = 0.0, 0.0
            else:
                cx = float(np.median([p.x for p in band_pts]))
                cy = float(np.median([p.y for p in band_pts]))
                dists = [math.hypot(p.x - cx, p.y - cy) for p in band_pts]
                r_core = max(0.28, float(np.percentile(dists, 38)) * 0.78)
            ring_v = []
            for k in range(n_sides):
                ang = (float(k) / float(n_sides)) * math.tau
                ring_v.append(bm.verts.new((cx + math.cos(ang) * r_core, cy + math.sin(ang) * r_core, zc)))
            rings.append(ring_v)
        for si in range(n_slices):
            r0 = rings[si]
            r1 = rings[si + 1]
            for k in range(n_sides):
                kn = (k + 1) % n_sides
                f_c = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f_c.smooth = True
                f_c.material_index = 0
                if uv_lay is not None:
                    for lp in f_c.loops:
                        lp[uv_lay].uv = stone_uv
        # Cap top tip cleanly
        top_tip = bm.verts.new((0.0, 0.0, z_min + z_span * 0.945))
        for k in range(n_sides):
            kn = (k + 1) % n_sides
            ft = bm.faces.new((rings[-1][k], rings[-1][kn], top_tip))
            ft.smooth = True
            ft.material_index = 0
            if uv_lay is not None:
                for lp in ft.loops:
                    lp[uv_lay].uv = stone_uv
        bm.to_mesh(m_obj.data)
        bm.free()
        m_obj.data.update()


def main():
    args = parse_args()
    if args.bake_anime_cobble_pbr:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bake_anime_cobble_pbr_maps(os.path.abspath(args.bake_anime_cobble_pbr), 2048)
        if not args.in_glb:
            return
    in_glb = os.path.abspath(args.in_glb)
    out_glb = os.path.abspath(args.out_glb) if args.out_glb else in_glb
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=in_glb)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    if args.inspect_bridge_deck:
        inspect_bridge_deck_profile(meshes)
        return
    # CRITICAL V9 FIX: Native C++ Seam-Weld (exact int16 quantization tolerance ~8e-5 bbox) BEFORE any decimation!
    pre_cap = max(14000, int(args.max_tris * 1.85))
    for m_obj in meshes:
        weld_mesh_vertices_cpp(m_obj, rel_tol=0.00008)
        if len(m_obj.data.polygons) > pre_cap + 1500:
            enforce_tri_budget(m_obj, pre_cap)
    godot_dims = (0.0, 0.0, 0.0)
    if args.ground_bottom_center and meshes:
        godot_dims = normalize_ground_and_height(meshes, args.target_height)
    if args.trim_pedestal_z > 0.001 and meshes:
        trim_ground_pedestal(meshes, args.trim_pedestal_z)
        if args.ground_bottom_center:
            godot_dims = normalize_ground_and_height(meshes, args.target_height)
    if args.strip_floating_islands and meshes:
        is_spire = "sky_spire" in os.path.basename(out_glb).lower()
        strip_floating_debris_islands(meshes, prune_spire_outliers=is_spire)
        if args.ground_bottom_center:
            godot_dims = normalize_ground_and_height(meshes, args.target_height)
    if args.repair_pergola_arch and meshes:
        meshes = repair_floral_pergola_arch(meshes)
    if args.repair_stone_bridge and meshes:
        meshes = repair_stone_arch_bridge_deck(meshes)
    if args.repair_rose_arch_lintel and meshes:
        repair_rose_triumphal_arch_lintel(meshes)
    if args.seal_spire_watertight and meshes:
        seal_spire_watertight_core(meshes)
    if args.albedo_grade == "sakura_blossom_tree":
        # Strip solid leaf-balloon faces FIRST before any decimation so 100% of the triangle budget goes into gnarled fissured bark & mossy buttress roots!
        meshes = replace_tree_canopy_with_blossom_cards(meshes)
        apply_albedo_grade(args.albedo_grade)
    elif args.albedo_grade:
        apply_albedo_grade(args.albedo_grade)

    total_tris = 0
    total_nans = 0
    crown_tris = sum(count_tris(m) for m in meshes if (m.name.startswith("SakuraBlossomCrown") or m.name.startswith("PergolaWisteriaCrown") or m.name.startswith("BridgeCobblestoneDeck")))
    non_crown_meshes = [m for m in meshes if not (m.name.startswith("SakuraBlossomCrown") or m.name.startswith("PergolaWisteriaCrown") or m.name.startswith("BridgeCobblestoneDeck"))]
    per_mesh_budget = max(200, (args.max_tris - crown_tris) // max(1, len(non_crown_meshes)))

    # IMPORTANT: Run strip_floating_debris_islands BEFORE add_bedrock_foundation_skirt so the hollow skirt cylinder never competes as a separate island!
    for m_obj in meshes:
        is_fol_crown = m_obj.name.startswith("SakuraBlossomCrown") or m_obj.name.startswith("PergolaWisteriaCrown") or m_obj.name.startswith("BridgeCobblestoneDeck")
        if args.hollow_ring_ratio > 0.01:
            hollow_out_ring_portal(m_obj, args.hollow_ring_ratio)
        clean_mesh_geometry(m_obj)
        if not is_fol_crown:
            enforce_tri_budget(m_obj, max(200, per_mesh_budget - (144 if args.extrude_base_skirt > 0.05 else 0)))
            if args.strip_floating_islands:
                strip_floating_debris_islands([m_obj])
                clean_mesh_geometry(m_obj)
            seal_small_boundary_holes(m_obj, max_sides=14)
            # Re-verify budget if hole-capping added cap triangles
            if count_tris(m_obj) > max(200, per_mesh_budget - (144 if args.extrude_base_skirt > 0.05 else 0)):
                enforce_tri_budget(m_obj, max(200, per_mesh_budget - (144 if args.extrude_base_skirt > 0.05 else 0)))
    if args.extrude_base_skirt > 0.05 and meshes:
        add_bedrock_foundation_skirt(meshes, args.extrude_base_skirt)

    cur_sum_tris = sum(count_tris(m) for m in meshes)
    if cur_sum_tris > args.max_tris and non_crown_meshes:
        excess = cur_sum_tris - args.max_tris
        per_trim = max(200, (args.max_tris - crown_tris - 32) // max(1, len(non_crown_meshes)))
        for nm_obj in non_crown_meshes:
            if count_tris(nm_obj) > per_trim:
                enforce_tri_budget(nm_obj, per_trim)

    for m_obj in meshes:
        is_fol_crown = m_obj.name.startswith("SakuraBlossomCrown") or m_obj.name.startswith("PergolaWisteriaCrown") or m_obj.name.startswith("BridgeCobblestoneDeck")
        if args.foliage_dome_min_z >= 0.0:
            eff_dome_z = 0.0 if is_fol_crown else args.foliage_dome_min_z
            apply_foliage_dome_normals(m_obj, eff_dome_z)
        if args.bake_outline_colors and not m_obj.name.startswith("BridgeCobblestoneDeck"):
            bake_outline_vertex_colors(m_obj)
        total_tris += count_tris(m_obj)
        total_nans += check_nan_vertices(m_obj)

    assert total_nans == 0, f"Found {total_nans} NaN vertices in {in_glb}"
    assert total_tris <= args.max_tris, f"Total tris {total_tris} exceeds budget {args.max_tris}"

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_animations=False,
    )
    if args.ground_bottom_center:
        print(f"[clean_and_decimate] PASS: {os.path.basename(out_glb)} (tris={total_tris}/{args.max_tris}, godot_xyz=({godot_dims[0]:.2f}, {godot_dims[1]:.2f}, {godot_dims[2]:.2f})m)")
    else:
        print(f"[clean_and_decimate] PASS: {out_glb} (tris={total_tris}/{args.max_tris}, nans={total_nans})")


if __name__ == "__main__":
    main()
