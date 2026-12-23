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
    parser.add_argument("--in-glb", required=True, help="Input .glb path")
    parser.add_argument("--out-glb", required=True, help="Output .glb path")
    parser.add_argument("--max-tris", type=int, default=2500, help="Maximum allowed triangle count")
    parser.add_argument("--bake-outline-colors", action="store_true", help="Bake welded TBN outline normals into COLOR")
    return parser.parse_args(argv)


def clean_mesh_geometry(mesh_obj):
    """Remove loose vertices/edges and zero-area degenerate faces, enforce smooth shading."""
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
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


def enforce_tri_budget(mesh_obj, max_tris: int):
    """Decimate cleanly if triangle count exceeds max_tris."""
    cur_tris = count_tris(mesh_obj)
    if cur_tris <= max_tris or cur_tris == 0:
        return cur_tris
    ratio = max(0.05, min(0.98, (max_tris * 0.96) / float(cur_tris)))
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    mod = mesh_obj.modifiers.new(name="BudgetDecimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = False
    bpy.ops.object.modifier_apply(modifier=mod.name)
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


def main():
    args = parse_args()
    in_glb = os.path.abspath(args.in_glb)
    out_glb = os.path.abspath(args.out_glb)
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=in_glb)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    total_tris = 0
    total_nans = 0
    per_mesh_budget = max(100, args.max_tris // max(1, len(meshes)))

    for m_obj in meshes:
        clean_mesh_geometry(m_obj)
        enforce_tri_budget(m_obj, per_mesh_budget)
        if args.bake_outline_colors:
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
    print(f"[clean_and_decimate] PASS: {out_glb} (tris={total_tris}/{args.max_tris}, nans={total_nans})")


if __name__ == "__main__":
    main()
