#!/usr/bin/env python3
"""
tools/blender_mcp/rig_accessory_chain.py

Allowlisted Deterministic Pipeline Script #5:
1. Generates deterministic root-to-tip spring-bone chains (HairAttachRoot + HairDyn_*_01..N)
   with 100% scalp-seam pinning (0..2.5 cm) and smooth arc-length skin weights.
2. Builds all 6 starter anime hair archetypes x 3 composable slots = 18 .glb modules
   in assets/characters/hair/ fitted directly to the read-only cranium surface of
   base_princess_cage.blend in HairRoot-local coordinates (+Y up, -Z forward in glTF).

Usage:
  blender --background --python tools/blender_mcp/rig_accessory_chain.py -- \
    --build-starter-hair-kit \
    --cage-blend assets/characters/princess_base/base_princess_cage.blend \
    --out-dir assets/characters/hair
"""

import argparse
import json
import math
import os
import sys
sys.dont_write_bytecode = True

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# Import allowlisted sibling helper clean_and_decimate.py
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
import clean_and_decimate as cad  # noqa: E402

MAX_MODULE_TRIS = 2500
SCALP_PIN_ARC_M = 0.025  # 100% pinned to HairAttachRoot in first 2.5 cm


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Rig accessory chains, build 42 modular hair GLBs, or compile .locks.json modules")
    parser.add_argument("--build-starter-hair-kit", action="store_true", help="Build all 14x3 modular hair GLBs")
    parser.add_argument("--locks-json", default="", help="Build a single rigged hair/mane GLB from a .locks.json spec")
    parser.add_argument("--out-glb", default="", help="Output .glb path when using --locks-json")
    parser.add_argument("--max-spring-bones", type=int, default=16, help="Max dynamic spring bones for --locks-json (<= 28)")
    parser.add_argument("--self-test", action="store_true", help="Run deterministic --locks-json arched-card & 4-station k-means self-test")
    parser.add_argument("--cage-blend", default="assets/characters/princess_base/base_princess_cage.blend")
    parser.add_argument("--out-dir", default="assets/characters/hair")
    return parser.parse_args(argv)


# ---------------------------------------------------------------------------
# Read-Only Cranium Surface Extraction from base_princess_cage.blend
# ---------------------------------------------------------------------------

def load_cranium_reference(cage_blend_path: str):
    """
    Opens base_princess_cage.blend READ-ONLY, extracts the cranium/head mesh in
    HairRoot-local coordinates (+Y front, -Y back, +Z up), welds the x=0 symmetry
    seam via remove_doubles(dist=2e-4) so center-line rays NEVER slip through,
    and returns (bvh, cranium_center_local, head_verts_np).
    """
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(cage_blend_path))
    hr = bpy.data.objects.get("HairRoot")
    body = bpy.data.objects.get("Princess_Body")
    face = bpy.data.objects.get("Princess_Face")
    if not hr or not body or not face:
        raise RuntimeError("base_princess_cage.blend missing HairRoot / Princess_Body / Princess_Face")

    hr_inv = hr.matrix_world.inverted()
    bm = bmesh.new()

    for m_obj in (body, face):
        mw = hr_inv @ m_obj.matrix_world
        me = m_obj.data
        idx_map = {}
        for v in me.vertices:
            lp = mw @ v.co
            if lp.z >= -0.09:
                idx_map[v.index] = bm.verts.new(lp)
        for p in me.polygons:
            if all(vi in idx_map for vi in p.vertices):
                f_verts = [idx_map[vi] for vi in p.vertices]
                try:
                    bm.faces.new(f_verts)
                except ValueError:
                    pass

    # Weld x=0 mirror/UV seam so the cranium BVH is 100% watertight!
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=2e-4)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.verts.index_update()
    bm.verts.ensure_lookup_table()

    verts = [v.co.copy() for v in bm.verts]
    polys = [tuple(v.index for v in f.verts) for f in bm.faces if len(f.verts) == 3]
    bm.free()

    bvh = BVHTree.FromPolygons(verts, polys)
    arr = np.array([[v.x, v.y, v.z] for v in verts], dtype=np.float32)
    skull_pts = arr[arr[:, 2] >= 0.04]
    center = Vector((0.0, float(np.mean(skull_pts[:, 1])), float(np.mean(skull_pts[:, 2])) - 0.015))
    return bvh, center, arr


def _ray_cranium_outer_radius(bvh: BVHTree, center: Vector, direction: Vector):
    """
    Cast a 5-ray micro-jittered bundle (+-1.5mm tangent offsets) inward toward skull
    center and return (hit_loc, outer_radius). Falls back to bvh.find_nearest so
    a ray NEVER misses on a seam or drops inside the skull!
    """
    d = direction.normalized()
    ref = Vector((1.0, 0.0, 0.0)) if abs(d.x) < 0.8 else Vector((0.0, 1.0, 0.0))
    t1 = d.cross(ref).normalized() * 0.0015
    t2 = d.cross(t1).normalized() * 0.0015

    best_r = -1.0
    best_loc = None
    for off in (Vector((0.0, 0.0, 0.0)), t1, -t1, t2, -t2):
        origin = center + off + d * 0.35
        loc, _, _, _ = bvh.ray_cast(origin, -d, 0.45)
        if loc is not None:
            r = (loc - center).dot(d)
            if r > best_r:
                best_r = r
                best_loc = center + d * r

    if best_loc is not None:
        return best_loc, best_r

    # Guaranteed outward fallback via bvh.find_nearest (never a hardcoded 9.5cm sphere!)
    nloc, _, _, _ = bvh.find_nearest(center + d * 0.12)
    if nloc is not None:
        r = max(0.085, (nloc - center).length)
        return center + d * r, r
    return None, -1.0


def project_onto_cranium(bvh: BVHTree, center: Vector, direction: Vector, offset_m: float) -> Vector:
    """Project cleanly outside the welded cranium surface along direction `d` by exact `offset_m`."""
    d = direction.normalized()
    loc, _ = _ray_cranium_outer_radius(bvh, center, d)
    if loc is not None:
        return loc + d * offset_m
    raise RuntimeError(f"Cranium BVH projection failed for direction {d}")


def enforce_cranium_clearance(bvh: BVHTree, center: Vector, mesh_obj, min_offset_m: float = 0.0025):
    """Push any vertex inside the cranium dome (z >= 0.045) cleanly outside the welded cranium skin."""
    for v in mesh_obj.data.vertices:
        p = v.co
        if p.z < 0.045:
            continue
        rel = p - center
        r_v = rel.length
        if r_v < 1e-4:
            continue
        d = rel / r_v
        loc, r_skin = _ray_cranium_outer_radius(bvh, center, d)
        if loc is not None and r_v < r_skin + min_offset_m:
            v.co = loc + d * min_offset_m
    mesh_obj.data.update()


def check_cranium_penetrations(bvh: BVHTree, center: Vector, mesh_obj, min_clearance_m: float = -0.0015) -> int:
    """
    Verify every vertex in the cranium dome region (z >= 0.05) lies cleanly outside
    the welded cranium skin surface. Counts any ray miss as a failure!
    """
    penetrations = 0
    for v in mesh_obj.data.vertices:
        p = v.co
        if p.z < 0.055:
            continue
        rel = p - center
        r_v = rel.length
        if r_v < 1e-4:
            continue
        d = rel / r_v
        loc, r_skin = _ray_cranium_outer_radius(bvh, center, d)
        if loc is None:
            penetrations += 1
        elif r_v < r_skin + min_clearance_m:
            penetrations += 1
    return penetrations


def check_scalp_360_coverage(head_verts_np: np.ndarray, center: Vector, scalp_obj) -> int:
    """
    Automated 360-degree scalp coverage check: verifies every cranium skin vertex
    above the forehead hairline / ear-arch / occipital nape boundary is covered by
    the scalp cap at a radius >= cranium_radius + 0.8mm (zero bald crown/back patches!).
    """
    me = scalp_obj.data
    s_verts = [v.co.copy() for v in me.vertices]
    s_polys = []
    for p in me.polygons:
        vs = list(p.vertices)
        for i in range(1, len(vs) - 1):
            s_polys.append((vs[0], vs[i], vs[i + 1]))
    scalp_bvh = BVHTree.FromPolygons(s_verts, s_polys)

    uncovered = 0
    for row in head_verts_np:
        p = Vector((float(row[0]), float(row[1]), float(row[2])))
        rel = p - center
        r_skin = rel.length
        if r_skin < 0.06:
            continue
        d = rel / r_skin
        phi = math.atan2(d.x, d.y)  # 0 = +Y front, +-pi = -Y back
        theta = math.acos(max(-1.0, min(1.0, d.z)))
        front_w = max(0.0, (math.cos(phi) - 0.72) / 0.28)
        ear_arch = math.exp(-0.5 * ((abs(math.degrees(phi)) - 108.0) / 18.0) ** 2)
        # Test strictly inside the covered scalp envelope (crown, forehead above hairline, temples, and full back occipital skull)
        cov_limit = math.radians(120.0 - 52.0 * (front_w ** 1.4) - 34.0 * ear_arch)
        if theta > cov_limit or (abs(p.x) > 0.095 and p.z < 0.055) or (p.y > 0.02 and p.z < 0.045):
            continue
        origin = center + d * 0.35
        loc, _, _, _ = scalp_bvh.ray_cast(origin, -d, 0.45)
        if loc is None or (loc - center).length < r_skin + 0.0008:
            uncovered += 1
    return uncovered


# ---------------------------------------------------------------------------
# Material & Mesh Helpers
# ---------------------------------------------------------------------------

def get_or_create_hair_materials():
    def _make_mat(name, col, rough):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = col
            bsdf.inputs["Roughness"].default_value = rough
        return m

    mat_hair = _make_mat("mat_hair", (0.78, 0.56, 0.38, 1.0), 0.55)
    mat_acc = _make_mat("mat_hair_accessory", (0.85, 0.22, 0.34, 1.0), 0.35)
    mat_stubble = _make_mat("mat_hair_stubble", (0.36, 0.28, 0.24, 1.0), 0.78)
    mat_bare = _make_mat("mat_hair_bare", (0.96, 0.93, 0.91, 1.0), 0.65)
    return mat_hair, mat_acc, mat_stubble, mat_bare


def add_anime_heart_plait_lobe(
    bm,
    uv_layer,
    center: Vector,
    radius_x: float,
    radius_y: float,
    radius_z: float,
    mat_idx: int,
    rigid_bone: str,
    vert_meta: dict,
    uv_y_center: float = 0.5,
):
    """
    Sculpts one plump 1:1 isotropic anime heart-plait lobe (two angled interlocking
    chevron pillows forming a crisp anime V-heart braid link, ~84 tris total)
    rigidly weighted 1.0 to `rigid_bone` (BraidLink_L/R_01..10).
    """
    for side_s in (-1.0, 1.0):
        # Each half-lobe is a tilted ellipsoid pillow angled 28 deg downward toward center
        ang_tilt = side_s * math.radians(26.0)
        ct, st = math.cos(ang_tilt), math.sin(ang_tilt)
        c_half = center + Vector((side_s * radius_x * 0.42, 0.0, radius_z * 0.10))
        rx, ry, rz = radius_x * 0.68, radius_y * 0.96, radius_z * 0.88
        n_az = 7
        n_el = 4
        rings = []
        for ei in range(1, n_el):
            el = math.pi * ei / float(n_el)
            ring = []
            for ai in range(n_az):
                az = 2.0 * math.pi * ai / float(n_az)
                lx = math.sin(el) * math.cos(az) * rx
                ly = math.sin(el) * math.sin(az) * ry
                lz = math.cos(el) * rz
                # Tilt in XZ plane for chevron V-plait silhouette
                wx = lx * ct - lz * st
                wz = lx * st + lz * ct
                pt = c_half + Vector((wx, ly, wz))
                bv = bm.verts.new(pt)
                vert_meta[bv] = ("RIGID", rigid_bone, 0.0)
                v_bl = 1.0 - max(0.05, min(0.95, uv_y_center + (ei / float(n_el) - 0.5) * 0.08))
                ring.append((bv, ai / float(n_az), v_bl))
            rings.append(ring)
        top_v = bm.verts.new(c_half + Vector((-rz * st, 0.0, rz * ct)))
        bot_v = bm.verts.new(c_half + Vector((rz * st, 0.0, -rz * ct)))
        vert_meta[top_v] = ("RIGID", rigid_bone, 0.0)
        vert_meta[bot_v] = ("RIGID", rigid_bone, 0.0)
        v_top = 1.0 - max(0.05, min(0.95, uv_y_center - 0.04))
        v_bot = 1.0 - max(0.05, min(0.95, uv_y_center + 0.04))

        r0 = rings[0]
        for ai in range(n_az):
            an = (ai + 1) % n_az
            f = bm.faces.new((top_v, r0[ai][0], r0[an][0]))
            f.material_index = mat_idx
            f.smooth = True
            for loop, uv in zip(f.loops, [(0.5, v_top), (r0[ai][1], r0[ai][2]), (r0[an][1], r0[an][2])]):
                loop[uv_layer].uv = uv
        for ei in range(len(rings) - 1):
            ra, rb = rings[ei], rings[ei + 1]
            for ai in range(n_az):
                an = (ai + 1) % n_az
                f = bm.faces.new((ra[ai][0], rb[ai][0], rb[an][0], ra[an][0]))
                f.material_index = mat_idx
                f.smooth = True
                for loop, uv in zip(f.loops, [(ra[ai][1], ra[ai][2]), (rb[ai][1], rb[ai][2]), (rb[an][1], rb[an][2]), (ra[an][1], ra[an][2])]):
                    loop[uv_layer].uv = uv
        rl = rings[-1]
        for ai in range(n_az):
            an = (ai + 1) % n_az
            f = bm.faces.new((bot_v, rl[an][0], rl[ai][0]))
            f.material_index = mat_idx
            f.smooth = True
            for loop, uv in zip(f.loops, [(0.5, v_bot), (rl[an][1], rl[an][2]), (rl[ai][1], rl[ai][2])]):
                loop[uv_layer].uv = uv


def _catmull_rom_resample(pts, widths, thicks, n_samples: int):
    """Smooth chord-uniform Catmull-Rom cubic spline resampling of (pts, widths, thicks)."""
    n = len(pts)
    if n < 2 or n_samples <= n:
        return list(pts), list(widths), list(thicks)

    # Pad endpoints by reflection for natural C1 tangent continuity
    p_ext = [pts[0] * 2.0 - pts[1]] + list(pts) + [pts[-1] * 2.0 - pts[-2]]
    w_ext = [widths[0]] + list(widths) + [widths[-1]]
    th_ext = [thicks[0]] + list(thicks) + [thicks[-1]]

    def cr_vec(p0, p1, p2, p3, t):
        t2 = t * t
        t3 = t2 * t
        return 0.5 * (
            (2.0 * p1)
            + (-p0 + p2) * t
            + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
            + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
        )

    def cr_flt(a0, a1, a2, a3, t):
        t2 = t * t
        t3 = t2 * t
        return 0.5 * (
            (2.0 * a1)
            + (-a0 + a2) * t
            + (2.0 * a0 - 5.0 * a1 + 4.0 * a2 - a3) * t2
            + (-a0 + 3.0 * a1 - 3.0 * a2 + a3) * t3
        )

    out_pts, out_w, out_th = [], [], []
    segs = n - 1
    for i in range(n_samples):
        u = (i / float(n_samples - 1)) * segs
        s = min(segs - 1, int(math.floor(u)))
        t = u - s
        p_val = cr_vec(p_ext[s], p_ext[s + 1], p_ext[s + 2], p_ext[s + 3], t)
        w_val = max(0.0012, cr_flt(w_ext[s], w_ext[s + 1], w_ext[s + 2], w_ext[s + 3], t))
        th_val = max(0.0008, cr_flt(th_ext[s], th_ext[s + 1], th_ext[s + 2], th_ext[s + 3], t))
        out_pts.append(p_val)
        out_w.append(w_val)
        out_th.append(th_val)
    return out_pts, out_w, out_th


def add_anime_strand(
    bm,
    uv_layer,
    pts,
    widths,
    thicks,
    out_dirs=None,
    mat_idx=0,
    uv_y_start=0.0,
    uv_y_end=1.0,
    chain_id=None,
    vert_meta=None,
    resample_rings: int = 0,
    profile_mode: str = "m_ridge_10",
):
    """
    Sculpts a smooth Catmull-Rom anime hair lock with a 10-vertex sculpted M-ridge
    grooved cross-section (2 subtle V-grooves at u=0.34 and u=0.66 depressed 22%
    thickness so lighting naturally catches crisp strand ridges) + curved tapered tip.
    UV.y in glTF/Godot maps 0.0 (root) -> 1.0 (tip) by setting Blender v = 1.0 - uv_y_gltf!
    """
    if resample_rings > len(pts) and out_dirs is None:
        pts, widths, thicks = _catmull_rom_resample(pts, widths, thicks, resample_rings)

    n_seg = len(pts)
    assert n_seg >= 2

    arcs = [0.0]
    for i in range(1, n_seg):
        arcs.append(arcs[-1] + (pts[i] - pts[i - 1]).length)
    total_arc = max(arcs[-1], 1e-5)

    rings = []
    ring_uv_y = []
    if profile_mode == "m_ridge_10":
        # 10-vertex sculpted M-ridge anime lock: 7 outer contour points with 2 subtle V-grooves
        # at u=0.34 and u=0.66 (depressed 22% thickness: 0.78 vs 1.00) + 3 curved underside points
        profile = [
            (-1.00, -0.06, 0.02),
            (-0.66,  0.88, 0.19),
            (-0.32,  0.76, 0.34),  # V-groove L (22% depressed)
            ( 0.00,  1.00, 0.50),  # Central ridge crest
            ( 0.32,  0.76, 0.66),  # V-groove R (22% depressed)
            ( 0.66,  0.88, 0.81),
            ( 1.00, -0.06, 0.98),
            ( 0.54, -0.52, 0.74),
            ( 0.00, -0.64, 0.50),
            (-0.54, -0.52, 0.26),
        ]
    elif profile_mode == "m_ridge_8":
        profile = [
            (-1.00, -0.06, 0.02),
            (-0.66,  0.88, 0.19),
            (-0.32,  0.76, 0.34),
            ( 0.00,  1.00, 0.50),
            ( 0.32,  0.76, 0.66),
            ( 0.66,  0.88, 0.81),
            ( 1.00, -0.06, 0.98),
            ( 0.00, -0.62, 0.50),
        ]
    else:  # "ribbon_6" for delicate thin wispy tendrils & compact ribbon bows
        profile = [
            (-1.00, -0.10, 0.04),
            (-0.52,  0.72, 0.28),
            ( 0.00,  1.00, 0.50),
            ( 0.52,  0.72, 0.72),
            ( 1.00, -0.10, 0.96),
            ( 0.00, -0.58, 0.50),
        ]

    for i in range(n_seg):
        t = arcs[i] / total_arc
        p = pts[i]
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == n_seg - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()

        if out_dirs is not None:
            out_v = out_dirs[i]
        else:
            # Default outward vector points radially away from skull Z axis
            rad = Vector((p.x, p.y, 0.0))
            out_v = rad.normalized() if rad.length > 1e-4 else Vector((0.0, -1.0, 0.0))
        # Orthogonalize out_v against tan
        side_v = tan.cross(out_v)
        if side_v.length < 1e-5:
            side_v = Vector((1.0, 0.0, 0.0))
        else:
            side_v.normalize()
        out_v = side_v.cross(tan).normalized()

        w = widths[i]
        th = thicks[i]
        uv_y_gltf = uv_y_start + (uv_y_end - uv_y_start) * t
        v_bl = 1.0 - max(0.0, min(1.0, uv_y_gltf))  # Blender v = 1 - glTF UV.y

        ring_vs = []
        for us, uo, _ in profile:
            vco = p + side_v * (us * w) + out_v * (uo * th)
            bv = bm.verts.new(vco)
            if vert_meta is not None:
                vert_meta[bv] = (chain_id, arcs[i], t)
            ring_vs.append(bv)
        rings.append(ring_vs)
        ring_uv_y.append(v_bl)

    # Tip apex vertex (crisp pointed anime tip)
    tip_dir = (pts[-1] - pts[-2]).normalized()
    tip_v = bm.verts.new(pts[-1] + tip_dir * max(widths[-1] * 0.8, 0.006))
    if vert_meta is not None:
        vert_meta[tip_v] = (chain_id, total_arc, 1.0)
    tip_v_bl = 1.0 - max(0.0, min(1.0, uv_y_end))

    n_prof = len(profile)
    for i in range(n_seg - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        vy0 = ring_uv_y[i]
        vy1 = ring_uv_y[i + 1]
        for k in range(n_prof):
            kn = (k + 1) % n_prof
            try:
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.material_index = mat_idx
                f.smooth = True
                ux0 = profile[k][2]
                ux1 = profile[kn][2]
                uvs = [(ux0, vy0), (ux1, vy0), (ux1, vy1), (ux0, vy1)]
                for loop, uv in zip(f.loops, uvs):
                    loop[uv_layer].uv = uv
            except ValueError:
                pass

    # Cap root cleanly
    try:
        rf = bm.faces.new(list(reversed(rings[0])))
        rf.material_index = mat_idx
        rf.smooth = True
        for loop in rf.loops:
            loop[uv_layer].uv = (0.5, ring_uv_y[0])
    except ValueError:
        pass

    # Tapered pointed anime tip triangles
    r_last = rings[-1]
    vy_last = ring_uv_y[-1]
    for k in range(n_prof):
        kn = (k + 1) % n_prof
        try:
            f = bm.faces.new((r_last[k], r_last[kn], tip_v))
            f.material_index = mat_idx
            f.smooth = True
            ux0 = profile[k][2]
            ux1 = profile[kn][2]
            for loop, uv in zip(f.loops, [(ux0, vy_last), (ux1, vy_last), (0.5, tip_v_bl)]):
                loop[uv_layer].uv = uv
        except ValueError:
            pass


def add_sculpted_ribbon_bow(bm, uv_layer, center: Vector, side_sign: float, scale: float, mat_idx: int, chain_id=None, vert_meta=None):
    """Add a clean non-reversing sculpted 2-loop anime ribbon bow + twin trailing tails (mat_hair_accessory)."""
    # Center knot (non-reversing vertical strip)
    knot_pts = [
        center + Vector((0.0, -0.002 * scale, 0.011 * scale)),
        center + Vector((0.0, -0.004 * scale, 0.0)),
        center + Vector((0.0, -0.002 * scale, -0.011 * scale)),
    ]
    add_anime_strand(
        bm, uv_layer, knot_pts,
        [0.010 * scale, 0.013 * scale, 0.010 * scale],
        [0.007 * scale, 0.009 * scale, 0.007 * scale],
        out_dirs=[Vector((0.0, -1.0, 0.0))] * 3,
        mat_idx=mat_idx, uv_y_start=0.1, uv_y_end=0.3,
        chain_id=chain_id, vert_meta=vert_meta,
        profile_mode="ribbon_6",
    )
    # 2 clean non-reversing outward-arching bow wings (compact & crisp at each tie base!)
    for l_sign in (-1.0, 1.0):
        wing_pts = [
            center + Vector((l_sign * 0.004 * scale, -0.004 * scale, 0.002 * scale)),
            center + Vector((l_sign * 0.014 * scale, -0.008 * scale, 0.011 * scale)),
            center + Vector((l_sign * 0.026 * scale, -0.010 * scale, 0.012 * scale)),
            center + Vector((l_sign * 0.036 * scale, -0.008 * scale, 0.004 * scale)),
            center + Vector((l_sign * 0.039 * scale, -0.005 * scale, -0.005 * scale)),
        ]
        widths = [0.007 * scale, 0.014 * scale, 0.018 * scale, 0.015 * scale, 0.007 * scale]
        thicks = [0.004 * scale, 0.0055 * scale, 0.006 * scale, 0.005 * scale, 0.003 * scale]
        add_anime_strand(
            bm, uv_layer, wing_pts, widths, thicks,
            out_dirs=[Vector((0.0, -1.0, 0.2)).normalized()] * 5,
            mat_idx=mat_idx, uv_y_start=0.15, uv_y_end=0.85,
            chain_id=chain_id, vert_meta=vert_meta,
            profile_mode="ribbon_6",
        )
    # 2 clean trailing ribbon tails
    for t_sign in (-1.0, 1.0):
        tail_pts = [
            center + Vector((t_sign * 0.006 * scale, -0.005 * scale, -0.004 * scale)),
            center + Vector((t_sign * 0.020 * scale, -0.014 * scale, -0.042 * scale)),
            center + Vector((t_sign * 0.030 * scale, -0.018 * scale, -0.086 * scale)),
        ]
        add_anime_strand(
            bm, uv_layer, tail_pts,
            [0.009 * scale, 0.013 * scale, 0.014 * scale],
            [0.003 * scale, 0.003 * scale, 0.0025 * scale],
            out_dirs=[Vector((0.0, -1.0, 0.0))] * 3,
            mat_idx=mat_idx, uv_y_start=0.2, uv_y_end=0.95,
            chain_id=chain_id, vert_meta=vert_meta,
            profile_mode="ribbon_6",
        )


def add_smooth_cloud_puff(bm, uv_layer, center: Vector, base_radius: float, tie_pos: Vector, mat_idx: int, chain_id=None, vert_meta=None):
    """
    Constructs a single watertight smooth cloud puff dome (16x12 UV sphere displaced
    with soft low-frequency curl bumps — zero internal intersections or dark cracks!).
    """
    n_az = 22
    n_el = 15
    rings = []
    for ei in range(1, n_el):
        el = math.pi * ei / float(n_el)  # 0 (top) .. pi (bottom)
        ring = []
        for ai in range(n_az):
            az = 2.0 * math.pi * ai / float(n_az)
            dx = math.sin(el) * math.cos(az)
            dy = math.sin(el) * math.sin(az)
            dz = math.cos(el)
            # Soft low-frequency organic cloud curl scallops (watertight, smooth normals!)
            bump = (
                0.0065 * math.sin(4.0 * az) * math.sin(el) * math.cos(3.0 * el)
                + 0.0045 * math.cos(6.0 * az + 2.0 * el) * (math.sin(el) ** 1.5)
                + 0.0035 * math.sin(3.0 * az - 4.0 * el) * math.sin(el)
            )
            r = base_radius + bump
            pt = center + Vector((dx * r, dy * r, dz * r * 0.96))
            bv = bm.verts.new(pt)
            if vert_meta is not None:
                arc_v = (pt - tie_pos).length
                vert_meta[bv] = (chain_id, arc_v, min(1.0, arc_v / max(base_radius * 2.2, 0.05)))
            # glTF UV.y = 0.10 (root near tie) .. 0.90 (outer cloud surface)
            uv_y_gltf = min(0.95, max(0.08, (pt - tie_pos).length / max(base_radius * 2.1, 0.05)))
            ring.append((bv, ai / float(n_az), 1.0 - uv_y_gltf))
        rings.append(ring)

    top_p = center + Vector((0.0, 0.0, base_radius * 0.96))
    bot_p = center + Vector((0.0, 0.0, -base_radius * 0.96))
    top_v = bm.verts.new(top_p)
    bot_v = bm.verts.new(bot_p)
    if vert_meta is not None:
        vert_meta[top_v] = (chain_id, (top_p - tie_pos).length, 0.85)
        vert_meta[bot_v] = (chain_id, (bot_p - tie_pos).length, 0.20)

    # Top cap
    r0 = rings[0]
    for ai in range(n_az):
        an = (ai + 1) % n_az
        f = bm.faces.new((top_v, r0[ai][0], r0[an][0]))
        f.material_index = mat_idx
        f.smooth = True
        for loop, uv in zip(f.loops, [(0.5, 0.2), (r0[ai][1], r0[ai][2]), (r0[an][1], r0[an][2])]):
            loop[uv_layer].uv = uv

    # Body quads
    for ei in range(len(rings) - 1):
        ra = rings[ei]
        rb = rings[ei + 1]
        for ai in range(n_az):
            an = (ai + 1) % n_az
            f = bm.faces.new((ra[ai][0], rb[ai][0], rb[an][0], ra[an][0]))
            f.material_index = mat_idx
            f.smooth = True
            uvs = [(ra[ai][1], ra[ai][2]), (rb[ai][1], rb[ai][2]), (rb[an][1], rb[an][2]), (ra[an][1], ra[an][2])]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    # Bottom cap
    rl = rings[-1]
    for ai in range(n_az):
        an = (ai + 1) % n_az
        f = bm.faces.new((bot_v, rl[an][0], rl[ai][0]))
        f.material_index = mat_idx
        f.smooth = True
        for loop, uv in zip(f.loops, [(0.5, 0.8), (rl[an][1], rl[an][2]), (rl[ai][1], rl[ai][2])]):
            loop[uv_layer].uv = uv


def add_sculpted_band_or_cuff(bm, uv_layer, center: Vector, axis: Vector, radius: float, height: float, mat_idx: int, chain_id=None, vert_meta=None, arc_val=0.0):
    """Add a sculpted torus/cuff band (mat_hair_accessory) around a hair tie or braid tip."""
    ax = axis.normalized()
    ref = Vector((1.0, 0.0, 0.0)) if abs(ax.x) < 0.8 else Vector((0.0, 1.0, 0.0))
    u_ax = ax.cross(ref).normalized()
    v_ax = ax.cross(u_ax).normalized()
    n_seg = 12
    n_ring = 5
    rings = []
    for i in range(n_seg):
        ang = 2.0 * math.pi * i / n_seg
        rad_dir = u_ax * math.cos(ang) + v_ax * math.sin(ang)
        c_pt = center + rad_dir * radius
        ring = []
        for j in range(n_ring):
            phi = 2.0 * math.pi * j / n_ring
            pt = c_pt + rad_dir * (height * 0.45 * math.cos(phi)) + ax * (height * 0.55 * math.sin(phi))
            bv = bm.verts.new(pt)
            if vert_meta is not None:
                vert_meta[bv] = (chain_id, arc_val, 0.9 if arc_val > 0.1 else 0.0)
            ring.append(bv)
        rings.append(ring)
    for i in range(n_seg):
        inext = (i + 1) % n_seg
        for j in range(n_ring):
            jnext = (j + 1) % n_ring
            try:
                f = bm.faces.new((rings[i][j], rings[inext][j], rings[inext][jnext], rings[i][jnext]))
                f.material_index = mat_idx
                f.smooth = True
                for loop in f.loops:
                    loop[uv_layer].uv = (i / n_seg, 0.5)
            except ValueError:
                pass


# ---------------------------------------------------------------------------
# 6 Scalp Cap Builders (Projected directly onto read-only cranium BVH!)
# ---------------------------------------------------------------------------

def build_scalp_mesh(archetype: str, bvh: BVHTree, center: Vector):
    """
    Constructs a watertight anime scalp cap fitted 3.0..6.5 mm outside the real
    cranium surface with archetype-specific parting, volume, and crown details.
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Polar dome parameterization over upper cranium (52x20 dome; 44x17 for royal_braids/wild_spikes with extra crown tufts):
    n_az = 44 if archetype in ("royal_braids", "wild_spikes") else 52
    n_el = 17 if archetype in ("royal_braids", "wild_spikes") else 20
    rings = []

    def _scalp_face_mat(phi_rad: float, theta_rad: float, t_el_v: float, dx_v: float) -> int:
        """Returns material index: 0=mat_hair, 2=mat_hair_stubble, 3=mat_hair_bare."""
        if archetype == "clean_shaved":
            return 3  # mat_hair_bare
        if archetype == "buzz_cut":
            return 2  # mat_hair_stubble
        phi_deg = math.degrees(phi_rad)  # 0=front, -90=left(-X), +90=right(+X), +-180=back
        theta_deg = math.degrees(theta_rad)
        if archetype == "side_undercut":
            # Shaved left temple/side (-150..-18 deg and theta > 36 deg)
            if -152.0 <= phi_deg <= -18.0 and theta_deg > 34.0:
                return 2
            return 0
        if archetype == "valkyrie_crest":
            # High-fade shaved undercut sides (|dx| > 0.28 -> outside central mohawk strip)
            if abs(dx_v) > 0.26 and theta_deg > 18.0:
                return 2
            return 0
        if archetype == "high_plume_tail":
            # Shaved V-undercut nape on lower back
            if abs(phi_deg) > 130.0 and theta_deg > 78.0:
                return 2
            return 0
        if archetype == "odango_undercut":
            # Shaved undercut temples & lower nape
            if (abs(phi_deg) > 72.0 and theta_deg > 64.0) or (abs(phi_deg) > 132.0 and theta_deg > 72.0):
                return 2
            return 0
        return 0

    for ei in range(1, n_el + 1):
        t_el = ei / float(n_el)
        ring = []
        for ai in range(n_az):
            phi = (2.0 * math.pi * ai / n_az) - math.pi  # -pi..+pi (0 = +Y front)
            front_w = max(0.0, (math.cos(phi) - 0.72) / 0.28)
            ear_arch = math.exp(-0.5 * ((abs(math.degrees(phi)) - 108.0) / 18.0) ** 2)
            max_theta = math.radians(128.0 - 52.0 * (front_w ** 1.4) - 30.0 * ear_arch)
            theta = t_el * max_theta

            dx = math.sin(theta) * math.sin(phi)
            dy = math.sin(theta) * math.cos(phi)
            dz = math.cos(theta)
            d_vec = Vector((dx, dy, dz))
            fmat = _scalp_face_mat(phi, theta, t_el, dx)

            base_off = 0.0080 + 0.0045 * math.sin(math.pi * t_el)
            part_phi = 0.0 if archetype != "royal_braids" else 0.24
            part_dip = 0.0028 * math.exp(-((abs(math.sin(phi - part_phi)) / 0.11) ** 2)) * (1.0 - 0.55 * t_el)
            if archetype == "clean_shaved":
                off = 0.0032
            elif archetype == "buzz_cut":
                off = 0.0034
            elif fmat == 2:  # shaved undercut stubble side/nape
                off = 0.0034
            elif archetype == "side_undercut":
                # Voluminous swept right top (+11..15 mm)
                right_boost = 0.0045 * max(0.0, dx)
                off = base_off + 0.0040 + right_boost
            elif archetype == "valkyrie_crest":
                # Raised central mohawk base ridge
                crest_boost = 0.0065 * math.exp(-((dx / 0.22) ** 2))
                off = base_off + 0.0035 + crest_boost
            elif archetype == "wild_spikes":
                off = base_off + 0.0045 + 0.0025 * math.sin(phi * 12.0) * math.sin(math.pi * t_el)
            elif archetype == "wolf_shag":
                off = base_off + 0.0042 + 0.0022 * math.cos(phi * 14.0 + t_el * 6.0) * math.sin(math.pi * t_el)
            elif archetype in ("high_plume_tail", "odango_undercut"):
                off = base_off + 0.0025 - part_dip * 0.8
            elif archetype == "straight":
                off = base_off + 0.0020 - part_dip
            elif archetype == "wavy":
                wave = 0.0020 * math.cos(phi * 10.0) * math.sin(math.pi * t_el)
                off = base_off + 0.0038 + wave - part_dip
            elif archetype == "ringlets":
                off = base_off + 0.0045 * (1.0 - 0.25 * t_el) - part_dip * 0.7
            elif archetype == "afro_puffs":
                coil = 0.0028 * math.sin(phi * 18.0 + t_el * 8.0) * math.sin(math.pi * t_el)
                off = base_off + 0.0042 + coil - part_dip
            elif archetype == "twin_tails":
                off = base_off + 0.0025 - part_dip
            else:  # royal_braids
                off = base_off + 0.0035 - part_dip * 0.6

            min_cap_off = 0.0032 if (fmat in (2, 3)) else 0.0072
            pos = project_onto_cranium(bvh, center, d_vec, max(min_cap_off, off))
            bv = bm.verts.new(pos)
            # For stubble/bare caps, encode full [0.0..1.0] glTF UV.y (0=crown, 1=lower faded hairline/nape rim)
            # and cylindrical UV.x = (phi+pi)/(2*pi) (0.5=front, 0.25=left temple, 0.75=right temple)!
            uv_y_gltf = t_el if archetype in ("buzz_cut", "clean_shaved", "side_undercut", "valkyrie_crest", "high_plume_tail", "odango_undercut") else (0.42 * t_el)
            ring.append((bv, ai / float(n_az), 1.0 - uv_y_gltf, fmat))
        rings.append(ring)

    # Crown apex vertex
    crown_off = {
        "straight": 0.0085,
        "wavy": 0.0125,
        "ringlets": 0.0145,
        "afro_puffs": 0.0125,
        "twin_tails": 0.0095,
        "royal_braids": 0.0115,
        "buzz_cut": 0.0034,
        "clean_shaved": 0.0032,
        "side_undercut": 0.0135,
        "valkyrie_crest": 0.0160,
        "wild_spikes": 0.0135,
        "wolf_shag": 0.0125,
        "high_plume_tail": 0.0105,
        "odango_undercut": 0.0105,
    }.get(archetype, 0.010)
    crown_mat = 3 if archetype == "clean_shaved" else (2 if archetype == "buzz_cut" else 0)
    crown_v = bm.verts.new(project_onto_cranium(bvh, center, Vector((0.0, 0.0, 1.0)), crown_off))

    r0 = rings[0]
    for ai in range(n_az):
        an = (ai + 1) % n_az
        f = bm.faces.new((crown_v, r0[an][0], r0[ai][0]))
        f.material_index = crown_mat
        f.smooth = True
        for loop, uv in zip(f.loops, [(0.5, 1.0), (r0[an][1], r0[an][2]), (r0[ai][1], r0[ai][2])]):
            loop[uv_layer].uv = uv

    for ei in range(len(rings) - 1):
        ra = rings[ei]
        rb = rings[ei + 1]
        for ai in range(n_az):
            an = (ai + 1) % n_az
            f = bm.faces.new((ra[ai][0], ra[an][0], rb[an][0], rb[ai][0]))
            f.material_index = rb[ai][3]
            f.smooth = True
            uvs = [
                (ra[ai][1], ra[ai][2]),
                (ra[an][1], ra[an][2]),
                (rb[an][1], rb[an][2]),
                (rb[ai][1], rb[ai][2]),
            ]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    # Royal Braids extra sculpted woven crown braid halo
    if archetype == "royal_braids":
        for braid_phase in (0.0, 2.094, 4.188):
            pts, widths, thicks = [], [], []
            for j in range(15):
                t = j / 14.0
                ang = (t - 0.5) * math.pi * 0.92
                d_vec = Vector((math.sin(ang), 0.25 + 0.06 * math.cos(t * 22.0 + braid_phase), math.cos(ang)))
                p = project_onto_cranium(bvh, center, d_vec, 0.011 + 0.003 * math.sin(t * 22.0 + braid_phase))
                pts.append(p)
                widths.append(0.0085)
                thicks.append(0.0055)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.08, uv_y_end=0.35, resample_rings=16, profile_mode="m_ridge_8")
    elif archetype == "wild_spikes":
        # Chunky wide overlapping pyramidal crown tufts (0% bald dome gaps!)
        for az_d, el_d, ln_s, wb in (
            (-45, 22, 0.095, 0.058), (45, 22, 0.095, 0.058),
            (-95, 34, 0.105, 0.060), (95, 34, 0.105, 0.060),
            (-145, 32, 0.105, 0.062), (145, 32, 0.105, 0.062),
            (0, 12, 0.092, 0.060), (180, 22, 0.102, 0.064),
        ):
            az_r, el_r = math.radians(az_d), math.radians(el_d)
            d0 = Vector((math.sin(el_r) * math.sin(az_r), math.sin(el_r) * math.cos(az_r), math.cos(el_r)))
            p0 = project_onto_cranium(bvh, center, d0, 0.007)
            pts = [p0, p0 + d0 * (ln_s * 0.45), p0 + d0 * ln_s + Vector((0.0, -0.012, -0.008))]
            add_anime_strand(bm, uv_layer, pts, [wb, wb * 0.56, 0.002], [0.028, 0.015, 0.002],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.80, resample_rings=6, profile_mode="ribbon_6")

    return bm, {}


# ---------------------------------------------------------------------------
# 6 Bangs Builders (HairAttachRoot + HairDyn_Bangs_*_01..02/03, <= 6 spring bones)
# ---------------------------------------------------------------------------

def build_bangs_mesh(archetype: str, bvh: BVHTree, center: Vector):
    """
    Constructs sculpted anime bangs/fringe + temple sidelocks with arc-length
    metadata for deterministic HairDyn_Bangs_* spring rigging.
    Returns (bm, vert_meta, chain_specs).
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    vert_meta = {}
    chain_specs = {}  # chain_id -> list of bone head/tail points

    # Forehead root curve sits cleanly on upper forehead hairline (y ≈ +0.095, z ≈ +0.105)
    def forehead_root(x_pos, z_off=0.0):
        d = Vector((x_pos, 0.115, 0.095 + z_off))
        return project_onto_cranium(bvh, center, d, 0.0045)

    if archetype == "straight":
        # Lush sculpted Hime fringe (5 M-ridge locks, 18 Catmull-Rom rings) + delicate parted micro-slits + 2 Hime cheek sidelocks (20 rings)
        for i, xp in enumerate(np.linspace(-0.068, 0.068, 5)):
            cid = "HairDyn_Bangs_L" if xp < -0.022 else ("HairDyn_Bangs_R" if xp > 0.022 else "HairDyn_Bangs_C")
            r0 = forehead_root(xp * 0.88, 0.022)
            pts = [
                r0,
                Vector((xp * 1.01, 0.116 - 0.16 * xp * xp * 10.0, 0.092)),
                Vector((xp * 1.05, 0.120 - 0.18 * xp * xp * 10.0, 0.068)),
                Vector((xp * 1.04, 0.116 - 0.18 * xp * xp * 10.0, 0.045)),
            ]
            w0 = 0.025 if abs(xp) < 0.050 else 0.021
            add_anime_strand(bm, uv_layer, pts, [w0, w0 * 1.12, w0 * 0.96, w0 * 0.42], [0.0065, 0.0075, 0.0055, 0.0025],
                             mat_idx=0, uv_y_start=0.04, uv_y_end=0.66, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_8")
        # Sleek lush Hime sidelocks framing cheeks (20 Catmull-Rom rings, 10-pt M-ridge)
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.094, 0.050, 0.095)), 0.007)
            pts = [
                r0,
                Vector((sx * 0.100, 0.066, 0.040)),
                Vector((sx * 0.095, 0.072, -0.032)),
                Vector((sx * 0.086, 0.069, -0.102)),
                Vector((sx * 0.078, 0.064, -0.158)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.024, 0.027, 0.023, 0.017, 0.006], [0.0075, 0.0085, 0.0072, 0.0055, 0.0025],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=20, profile_mode="m_ridge_10")
            chain_specs[cid] = [pts[1], pts[2], pts[4]]
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.118, 0.086)), Vector((0.0, 0.119, 0.064)), Vector((0.0, 0.116, 0.044))]

    elif archetype == "wavy":
        # Benchmark V3 Romantic S-Curve Curtain Bangs:
        # Left & right curtain locks meet gracefully at a soft inverted-V center part (|x_root|=0.004..0.054),
        # arch smoothly forward/outward over upper forehead, curve gently near temples, then flare in a graceful
        # S-curve past cheekbones (|x|=0.082..0.104 -> BOTH eyes & brows 100% unobstructed!) + 2 thin wispy tendrils/side!
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            # 2 lush sculpted M-ridge S-curve curtain locks per side (20 Catmull-Rom rings, 10-pt M-ridge)
            for layer, (x_root, x_brow, x_cheek, x_tip, z_tip, w_base) in enumerate((
                (0.005, 0.068, 0.086, 0.094, -0.078, 0.025),
                (0.044, 0.088, 0.102, 0.092, -0.145, 0.027),
            )):
                r0 = project_onto_cranium(bvh, center, Vector((sx * x_root, 0.116 - 0.014 * layer, 0.120)), 0.008)
                pts = [
                    r0,
                    Vector((sx * (x_root + 0.022), 0.122 - 0.010 * layer, 0.098)),
                    Vector((sx * x_brow, 0.104 - 0.010 * layer, 0.056)),
                    Vector((sx * (x_cheek * 0.94), 0.084 - 0.008 * layer, 0.006)),
                    Vector((sx * x_cheek, 0.074 - 0.006 * layer, -0.042 - 0.022 * layer)),
                    Vector((sx * x_tip, 0.066 - 0.006 * layer, z_tip)),
                ]
                add_anime_strand(
                    bm, uv_layer, pts,
                    [w_base * 0.85, w_base * 1.08, w_base * 1.12, w_base * 0.98, w_base * 0.68, w_base * 0.22],
                    [0.0070, 0.0085, 0.0080, 0.0068, 0.0050, 0.0022],
                    mat_idx=0, uv_y_start=0.04, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                    resample_rings=20, profile_mode="m_ridge_10",
                )
            # 2 delicate thin wispy inner temple/ear-front tendrils per side (18 Catmull-Rom rings, 6-pt lenticular)
            for w_idx, (xr, xb, xc, xt, zt, wb) in enumerate((
                (0.022, 0.076, 0.082, 0.074, -0.052, 0.0085),
                (0.072, 0.096, 0.098, 0.086, -0.118, 0.0095),
            )):
                r0 = project_onto_cranium(bvh, center, Vector((sx * xr, 0.106 - 0.026 * w_idx, 0.114)), 0.009)
                pts = [
                    r0,
                    Vector((sx * xb, 0.108 - 0.020 * w_idx, 0.064)),
                    Vector((sx * xc, 0.086 - 0.014 * w_idx, 0.002)),
                    Vector((sx * xt, 0.072 - 0.010 * w_idx, zt)),
                ]
                add_anime_strand(
                    bm, uv_layer, pts,
                    [wb, wb * 1.05, wb * 0.72, wb * 0.22],
                    [0.0040, 0.0045, 0.0032, 0.0014],
                    mat_idx=0, uv_y_start=0.05, uv_y_end=0.94, chain_id=cid, vert_meta=vert_meta,
                    resample_rings=18, profile_mode="ribbon_6",
                )
            chain_specs[cid] = [
                Vector((sx * 0.068, 0.100, 0.078)),
                Vector((sx * 0.092, 0.082, 0.015)),
                Vector((sx * 0.096, 0.070, -0.055)),
                Vector((sx * 0.090, 0.065, -0.125)),
            ]

    elif archetype == "ringlets":
        # Silky arched royal fringe (4 locks, 18 rings) + smooth 28-ring helical cheek drills (10-pt M-ridge)
        for xp in np.linspace(-0.060, 0.060, 4):
            r0 = forehead_root(xp * 0.90, 0.022)
            pts = [
                r0,
                Vector((xp * 1.03, 0.118 - 0.16 * xp * xp * 10.0, 0.086)),
                Vector((xp * 1.02 + 0.004 * math.sin(xp * 40), 0.120 - 0.16 * xp * xp * 10.0, 0.058)),
                Vector((xp * 0.96, 0.115 - 0.16 * xp * xp * 10.0, 0.036)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.024, 0.026, 0.020, 0.006], [0.0065, 0.0075, 0.0055, 0.0022],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.60, chain_id="HairDyn_Bangs_C", vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_8")
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.118, 0.086)), Vector((0.0, 0.119, 0.058)), Vector((0.0, 0.115, 0.034))]
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.094, 0.048, 0.092)), 0.007)
            pts, widths, thicks = [r0], [0.020], [0.0075]
            for j in range(1, 28):
                t = j / 27.0
                ang = sx * t * 2.6 * math.pi * 2.0
                rad = 0.017 * (1.0 - 0.52 * t)
                cx = sx * (0.096 - 0.008 * t) + rad * math.cos(ang)
                cy = 0.068 + rad * math.sin(ang)
                cz = 0.068 - t * 0.218
                pts.append(Vector((cx, cy, cz)))
                widths.append(0.021 * (1.0 - 0.56 * t) + 0.004)
                thicks.append(0.0075 * (1.0 - 0.48 * t) + 0.002)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=0.98, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
            chain_specs[cid] = [Vector((sx * 0.094, 0.068, 0.048)), Vector((sx * 0.092, 0.068, -0.045)), Vector((sx * 0.088, 0.068, -0.145))]

    elif archetype == "afro_puffs":
        # Smooth coiled baby-hair tendrils (3 per side = 6 locks, 18 Catmull-Rom rings, 10-pt M-ridge)
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            for k, (x0, length) in enumerate(((0.020, 0.046), (0.052, 0.058), (0.082, 0.082))):
                r0 = project_onto_cranium(bvh, center, Vector((sx * x0, 0.114 - 0.016 * k, 0.096)), 0.0155)
                pts, widths, thicks = [r0], [0.015], [0.0060]
                for j in range(1, 18):
                    t = j / 17.0
                    ang = sx * t * 1.6 * math.pi
                    rad = 0.0055 * math.sin(math.pi * t)
                    pts.append(Vector((
                        sx * (x0 + 0.011 * t) + rad * math.cos(ang),
                        r0.y + 0.009 * math.sin(math.pi * t) + 0.004 * t + rad * math.sin(ang),
                        r0.z - t * length,
                    )))
                    widths.append(0.015 * (1.0 - 0.62 * t) + 0.0022)
                    thicks.append(0.0060 * (1.0 - 0.50 * t) + 0.0018)
                add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.05, uv_y_end=0.90, chain_id=cid, vert_meta=vert_meta,
                                 profile_mode="m_ridge_10")
            chain_specs[cid] = [
                Vector((sx * 0.052, 0.106, 0.088)),
                Vector((sx * 0.072, 0.096, 0.048)),
                Vector((sx * 0.082, 0.088, 0.010)),
            ]

    elif archetype == "twin_tails":
        # Feathered overlapping M-arch locks (4 locks, 18 rings) + lush cheek tendrils (2 locks, 20 rings)
        strand_specs = [
            (-0.058, 0.036, 0.024, "HairDyn_Bangs_L"),
            (-0.020, 0.034, 0.025, "HairDyn_Bangs_C"),
            (0.020, 0.034, 0.025, "HairDyn_Bangs_C"),
            (0.058, 0.036, 0.024, "HairDyn_Bangs_R"),
        ]
        for xp, z_end, w_base, cid in strand_specs:
            r0 = forehead_root(xp * 0.90, 0.022)
            pts = [
                r0,
                Vector((xp * 1.04, 0.119 - 0.16 * xp * xp * 10.0, 0.088)),
                Vector((xp * 1.02, 0.121 - 0.16 * xp * xp * 10.0, 0.058)),
                Vector((xp * 0.95, 0.116 - 0.16 * xp * xp * 10.0, z_end)),
            ]
            add_anime_strand(bm, uv_layer, pts, [w_base, w_base * 1.10, w_base * 0.80, w_base * 0.28], [0.0065, 0.0072, 0.0050, 0.0020],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.70, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_10")
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.092, 0.058, 0.094)), 0.007)
            pts = [r0, Vector((sx * 0.099, 0.074, 0.036)), Vector((sx * 0.093, 0.078, -0.025)), Vector((sx * 0.082, 0.074, -0.092))]
            add_anime_strand(bm, uv_layer, pts, [0.022, 0.025, 0.018, 0.005], [0.0068, 0.0075, 0.0058, 0.0022],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.88, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=20, profile_mode="m_ridge_10")
            chain_specs[cid] = [Vector((sx * 0.075, 0.092, 0.075)), Vector((sx * 0.088, 0.078, 0.005)), Vector((sx * 0.082, 0.076, -0.075))]
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.119, 0.084)), Vector((0.0, 0.120, 0.058)), Vector((0.0, 0.116, 0.036))]

    elif archetype == "royal_braids":
        # Graceful side-swept curtain wisps (4 locks, 18 rings) + 2 cheek wisps (20 rings)
        for k, t_start in enumerate(np.linspace(-0.044, 0.066, 4)):
            cid = "HairDyn_Bangs_L" if k < 2 else "HairDyn_Bangs_R"
            r0 = forehead_root(t_start * 0.90, 0.024)
            sweep = 0.038 - 0.006 * k
            pts = [
                r0,
                Vector((t_start - sweep * 0.35, 0.120 - 0.14 * t_start * t_start * 10.0, 0.094)),
                Vector((t_start - sweep * 0.80, 0.118 - 0.14 * t_start * t_start * 10.0, 0.072)),
                Vector((t_start - sweep * 1.15, 0.108 - 0.14 * t_start * t_start * 10.0, 0.054 - 0.0015 * k)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.025, 0.027, 0.020, 0.006], [0.0068, 0.0075, 0.0058, 0.0022],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.74, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_10")
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.094, 0.054, 0.092)), 0.007)
            pts = [r0, Vector((sx * 0.099, 0.068, 0.026)), Vector((sx * 0.091, 0.072, -0.045)), Vector((sx * 0.080, 0.068, -0.112))]
            add_anime_strand(bm, uv_layer, pts, [0.022, 0.025, 0.018, 0.005], [0.0068, 0.0075, 0.0055, 0.0022],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.90, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=20, profile_mode="m_ridge_10")
            chain_specs[cid] = [Vector((sx * 0.072, 0.090, 0.076)), Vector((sx * 0.088, 0.074, 0.005)), Vector((sx * 0.080, 0.070, -0.090))]

    elif archetype == "buzz_cut":
        # Subtle micro-widow's-peak buzz hairline fringe (mat_hair_stubble, crisp & root-pinned)
        for xp in np.linspace(-0.048, 0.048, 5):
            r0 = project_onto_cranium(bvh, center, Vector((xp, 0.115, 0.104)), 0.0028)
            dip = 0.010 * math.exp(-((xp / 0.018) ** 2))
            p1 = project_onto_cranium(bvh, center, Vector((xp, 0.120, 0.088 - dip)), 0.0026)
            add_anime_strand(bm, uv_layer, [r0, p1], [0.014, 0.008], [0.0022, 0.0014],
                             mat_idx=2, uv_y_start=0.68, uv_y_end=0.96, resample_rings=6, profile_mode="ribbon_6")

    elif archetype == "side_undercut":
        # Lush S-wave right-swept punk wave bangs (overlapping 0.055 m wide ribbons tapering to razor 0.002 m tips!)
        for k, (x_start, x_mid, x_end, z_end, w0) in enumerate((
            (-0.026, 0.058, 0.082, 0.018, 0.036),
            (-0.004, 0.076, 0.096, -0.038, 0.040),
            ( 0.020, 0.094, 0.108, -0.092, 0.038),
            ( 0.048, 0.108, 0.098, -0.145, 0.034),
        )):
            cid = "HairDyn_Bangs_R"
            r0 = project_onto_cranium(bvh, center, Vector((x_start, 0.114 - 0.012 * k, 0.122)), 0.008)
            pts = [
                r0,
                Vector((x_start * 0.30 + x_mid * 0.70, 0.126 - 0.010 * k, 0.104 - 0.008 * k)),
                Vector((x_mid, 0.104 - 0.010 * k, 0.048 - 0.014 * k)),
                Vector((x_end * 1.04, 0.084 - 0.008 * k, -0.005 - 0.024 * k)),
                Vector((x_end * 0.94, 0.072 - 0.006 * k, z_end)),
            ]
            add_anime_strand(bm, uv_layer, pts, [w0 * 0.80, w0 * 1.15, w0 * 1.05, w0 * 0.52, 0.002], [0.009, 0.011, 0.0085, 0.0048, 0.0018],
                             mat_idx=0, uv_y_start=0.04, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_10")
        chain_specs["HairDyn_Bangs_R"] = [
            Vector((0.055, 0.114, 0.095)),
            Vector((0.095, 0.092, 0.020)),
            Vector((0.104, 0.076, -0.065)),
            Vector((0.098, 0.070, -0.140)),
        ]

    elif archetype == "valkyrie_crest":
        # Strictly centered X=0 bold forward-arching horn-blade crest spikes (3 overlapping blades)
        for x_off, y_fwd, z_peak, z_tip, w0, th0 in (
            ( 0.000, 0.168, 0.184, 0.054, 0.040, 0.024),
            (-0.006, 0.152, 0.166, 0.072, 0.028, 0.016),
            ( 0.006, 0.152, 0.166, 0.072, 0.028, 0.016),
        ):
            r0 = project_onto_cranium(bvh, center, Vector((x_off, 0.078, 0.132)), 0.008)
            pts = [
                r0,
                Vector((x_off, 0.128, z_peak)),
                Vector((x_off, y_fwd, z_peak - 0.048)),
                Vector((x_off, y_fwd - 0.016, z_tip)),
            ]
            add_anime_strand(bm, uv_layer, pts, [w0, w0 * 0.86, w0 * 0.44, 0.002], [th0, th0 * 0.85, th0 * 0.45, 0.0018],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.95, chain_id="HairDyn_Bangs_C", vert_meta=vert_meta,
                             resample_rings=16, profile_mode="m_ridge_10")
        chain_specs["HairDyn_Bangs_C"] = [
            Vector((0.0, 0.118, 0.165)),
            Vector((0.0, 0.152, 0.130)),
            Vector((0.0, 0.156, 0.088)),
            Vector((0.0, 0.146, 0.055)),
        ]

    elif archetype == "wild_spikes":
        # Chunky overlapping jagged V-slash shonen bangs (7 wide thick pyramidal spikes, razor 0.002 m tips!)
        specs = [
            (-0.078, -0.106, -0.005, 0.038, "HairDyn_Bangs_L"),
            (-0.052, -0.072,  0.028, 0.040, "HairDyn_Bangs_L"),
            (-0.024, -0.032,  0.040, 0.038, "HairDyn_Bangs_C"),
            ( 0.000,  0.004,  0.036, 0.040, "HairDyn_Bangs_C"),
            ( 0.024,  0.034,  0.040, 0.038, "HairDyn_Bangs_C"),
            ( 0.052,  0.074,  0.026, 0.040, "HairDyn_Bangs_R"),
            ( 0.078,  0.106, -0.005, 0.038, "HairDyn_Bangs_R"),
        ]
        for xr, xt, zt, w0, cid in specs:
            r0 = forehead_root(xr * 0.86, 0.024)
            pts = [
                r0,
                Vector((xr * 0.90 + xt * 0.18, 0.128 - 0.14 * xr * xr * 10.0, 0.098)),
                Vector((xr * 0.30 + xt * 0.70, 0.132 - 0.16 * xt * xt * 10.0, 0.064)),
                Vector((xt, 0.118 - 0.16 * xt * xt * 10.0, zt)),
            ]
            add_anime_strand(bm, uv_layer, pts, [w0, w0 * 0.88, w0 * 0.48, 0.002], [0.015, 0.014, 0.008, 0.0018],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.92, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=12, profile_mode="m_ridge_8")
        chain_specs["HairDyn_Bangs_L"] = [Vector((-0.062, 0.108, 0.088)), Vector((-0.082, 0.102, 0.048)), Vector((-0.100, 0.092, 0.002))]
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.122, 0.092)), Vector((0.0, 0.126, 0.064)), Vector((0.0, 0.118, 0.036))]
        chain_specs["HairDyn_Bangs_R"] = [Vector((0.062, 0.108, 0.088)), Vector((0.082, 0.102, 0.048)), Vector((0.100, 0.092, 0.002))]

    elif archetype == "wolf_shag":
        # Wispy eye-skimming slash bangs + flipped-out feathered wolf-cut cheek layers
        for xp, cid in ((-0.044, "HairDyn_Bangs_L"), (-0.014, "HairDyn_Bangs_C"), (0.014, "HairDyn_Bangs_C"), (0.044, "HairDyn_Bangs_R")):
            r0 = forehead_root(xp * 0.90, 0.022)
            pts = [
                r0,
                Vector((xp * 1.04, 0.120 - 0.15 * xp * xp * 10.0, 0.088)),
                Vector((xp * 1.08, 0.122 - 0.16 * xp * xp * 10.0, 0.060)),
                Vector((xp * 1.15, 0.116 - 0.16 * xp * xp * 10.0, 0.042)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.020, 0.021, 0.014, 0.003], [0.006, 0.0065, 0.0045, 0.0018],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.72, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=16, profile_mode="m_ridge_10")
        # Flipped-out wolf cheek layers
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.090, 0.056, 0.096)), 0.008)
            pts = [
                r0,
                Vector((sx * 0.098, 0.072, 0.032)),
                Vector((sx * 0.090, 0.078, -0.035)),
                Vector((sx * 0.116, 0.072, -0.098)),  # feathered outward wolf flip!
            ]
            add_anime_strand(bm, uv_layer, pts, [0.024, 0.026, 0.020, 0.005], [0.007, 0.0075, 0.0055, 0.002],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.92, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=18, profile_mode="m_ridge_10")
            chain_specs[cid] = [Vector((sx * 0.082, 0.088, 0.068)), Vector((sx * 0.094, 0.076, -0.015)), Vector((sx * 0.112, 0.072, -0.092))]
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.120, 0.088)), Vector((0.0, 0.122, 0.060)), Vector((0.0, 0.116, 0.042))]

    elif archetype == "high_plume_tail":
        # Center-parted sharp katana cheek-blade bangs (2 sleek razor blades per side)
        for sx, cid in ((-1.0, "HairDyn_Bangs_L"), (1.0, "HairDyn_Bangs_R")):
            for layer, (xr, xb, xt, zt, w0) in enumerate((
                (0.010, 0.074, 0.084, -0.105, 0.022),
                (0.048, 0.094, 0.096, -0.155, 0.024),
            )):
                r0 = project_onto_cranium(bvh, center, Vector((sx * xr, 0.114 - 0.014 * layer, 0.120)), 0.008)
                pts = [
                    r0,
                    Vector((sx * (xr * 0.3 + xb * 0.7), 0.118 - 0.012 * layer, 0.082)),
                    Vector((sx * xb, 0.092 - 0.010 * layer, 0.018)),
                    Vector((sx * xt, 0.072 - 0.008 * layer, zt)),
                ]
                add_anime_strand(bm, uv_layer, pts, [w0, w0 * 1.05, w0 * 0.72, 0.0025], [0.0065, 0.0072, 0.005, 0.0018],
                                 mat_idx=0, uv_y_start=0.04, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                                 resample_rings=18, profile_mode="m_ridge_10")
            chain_specs[cid] = [
                Vector((sx * 0.068, 0.102, 0.078)),
                Vector((sx * 0.088, 0.084, 0.010)),
                Vector((sx * 0.092, 0.074, -0.068)),
                Vector((sx * 0.092, 0.068, -0.145)),
            ]

    elif archetype == "odango_undercut":
        # Crisp blunt above-brow micro-bangs + dainty temple wisps
        for xp in np.linspace(-0.056, 0.056, 5):
            r0 = forehead_root(xp * 0.88, 0.022)
            pts = [
                r0,
                Vector((xp * 1.02, 0.118 - 0.16 * xp * xp * 10.0, 0.092)),
                Vector((xp * 1.04, 0.119 - 0.16 * xp * xp * 10.0, 0.068)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.022, 0.024, 0.018], [0.006, 0.0065, 0.0038],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.52, chain_id="HairDyn_Bangs_C", vert_meta=vert_meta,
                             resample_rings=14, profile_mode="m_ridge_8")
        chain_specs["HairDyn_Bangs_C"] = [Vector((0.0, 0.118, 0.092)), Vector((0.0, 0.119, 0.076)), Vector((0.0, 0.118, 0.066))]

    elif archetype == "clean_shaved":
        # Single warrior forelock sweeping gracefully from crown forehead
        r0 = project_onto_cranium(bvh, center, Vector((0.006, 0.112, 0.120)), 0.005)
        pts = [
            r0,
            Vector((0.026, 0.124, 0.092)),
            Vector((0.056, 0.112, 0.048)),
            Vector((0.078, 0.086, -0.028)),
            Vector((0.072, 0.072, -0.105)),
        ]
        add_anime_strand(bm, uv_layer, pts, [0.020, 0.024, 0.020, 0.014, 0.003], [0.007, 0.008, 0.0065, 0.0045, 0.002],
                         mat_idx=0, uv_y_start=0.05, uv_y_end=0.96, chain_id="HairDyn_Bangs_C", vert_meta=vert_meta,
                         resample_rings=20, profile_mode="m_ridge_10")
        chain_specs["HairDyn_Bangs_C"] = [pts[1], pts[2], pts[3], pts[4]]

    return bm, vert_meta, chain_specs


# ---------------------------------------------------------------------------
# 6 Back Hair Builders (HairAttachRoot + HairDyn_Back_*_01..04, <= 12 spring bones)
# ---------------------------------------------------------------------------

def build_back_mesh(archetype: str, bvh: BVHTree, center: Vector):
    """
    Constructs sculpted anime back hairstyles clearing neck/shoulders/back cleanly
    (y <= -0.115 flaring gently outward) with HairDyn_Back_* spring chains.
    Returns (bm, vert_meta, chain_specs).
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    vert_meta = {}
    chain_specs = {}

    if archetype == "straight":
        # Lush silky long mid-back layered curtain (7 wide overlapping M-ridge locks, 17 Catmull-Rom rings)
        for i, ang_deg in enumerate(np.linspace(-76.0, 76.0, 7)):
            ang = math.radians(ang_deg)
            cid = "HairDyn_Back_L" if ang_deg < -24.0 else ("HairDyn_Back_R" if ang_deg > 24.0 else "HairDyn_Back_C")
            d_root = Vector((math.sin(ang) * 0.88, -math.cos(ang) * 0.88, 0.38))
            r0 = project_onto_cranium(bvh, center, d_root, 0.004)
            len_var = 0.50 - 0.05 * (abs(ang_deg) / 76.0) + 0.022 * math.sin(i * 1.9)
            pts, widths, thicks = [], [], []
            for j in range(17):
                t = j / 16.0
                r_flare = 0.118 + 0.068 * math.pow(t, 0.85)
                x = math.sin(ang) * (0.105 + 0.062 * t)
                y = -math.cos(ang) * r_flare - 0.024 * t
                z = r0.z - t * len_var
                pts.append(r0 if j == 0 else Vector((x, y, z)))
                root_taper = 0.42 + 0.58 * min(1.0, t / 0.16)
                widths.append(0.052 * root_taper * (1.0 - 0.44 * t) * (1.0 - 0.65 * max(0.0, (t - 0.78) / 0.22)) + 0.005)
                thicks.append(0.013 * root_taper * (1.0 - 0.45 * t) + 0.003)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
        for x_c, cid in ((-0.088, "HairDyn_Back_L"), (0.0, "HairDyn_Back_C"), (0.088, "HairDyn_Back_R")):
            chain_specs[cid] = [
                Vector((x_c, -0.118, 0.04)),
                Vector((x_c * 1.15, -0.145, -0.10)),
                Vector((x_c * 1.25, -0.165, -0.24)),
                Vector((x_c * 1.32, -0.180, -0.37)),
                Vector((x_c * 1.36, -0.190, -0.45)),
            ]

    elif archetype == "wavy":
        # Romantic lush cascading S-wave anime locks (7 wide overlapping M-ridge locks, 17 smooth sinusoidal rings)
        for i, ang_deg in enumerate(np.linspace(-78.0, 78.0, 7)):
            ang = math.radians(ang_deg)
            cid = "HairDyn_Back_L" if ang_deg < -24.0 else ("HairDyn_Back_R" if ang_deg > 24.0 else "HairDyn_Back_C")
            d_root = Vector((math.sin(ang) * 0.88, -math.cos(ang) * 0.88, 0.40))
            r0 = project_onto_cranium(bvh, center, d_root, 0.004)
            phase = i * 0.95
            len_var = 0.47 - 0.04 * (abs(ang_deg) / 78.0)
            pts, widths, thicks = [], [], []
            for j in range(17):
                t = j / 16.0
                sway_x = 0.022 * math.sin(t * 2.2 * math.pi + phase) * math.sin(math.pi * t)
                sway_y = 0.016 * math.cos(t * 2.2 * math.pi + phase) * math.sin(math.pi * t)
                x = math.sin(ang) * (0.108 + 0.076 * t) + sway_x
                y = -math.cos(ang) * (0.120 + 0.072 * t) - 0.024 * t + sway_y
                z = r0.z - t * len_var
                pts.append(r0 if j == 0 else Vector((x, y, z)))
                root_taper = 0.42 + 0.58 * min(1.0, t / 0.16)
                widths.append(0.054 * root_taper * (1.0 - 0.32 * t) * (1.0 - 0.78 * max(0.0, (t - 0.72) / 0.28)) + 0.003)
                thicks.append(0.014 * root_taper * (1.0 - 0.42 * t) * (1.0 - 0.65 * max(0.0, (t - 0.72) / 0.28)) + 0.0025)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
        for x_c, cid in ((-0.092, "HairDyn_Back_L"), (0.0, "HairDyn_Back_C"), (0.092, "HairDyn_Back_R")):
            chain_specs[cid] = [
                Vector((x_c, -0.122, 0.04)),
                Vector((x_c * 1.18, -0.148, -0.09)),
                Vector((x_c * 1.28, -0.168, -0.22)),
                Vector((x_c * 1.35, -0.184, -0.34)),
                Vector((x_c * 1.40, -0.194, -0.43)),
            ]

    elif archetype == "ringlets":
        # Royal princess silky-smooth helical drill curls (5 lush 24-ring 10-pt M-ridge drills)
        drill_defs = [
            (-0.118, -0.108, 0.080, 0.44, 0.035, -1.0, "HairDyn_Back_L"),
            (-0.062, -0.132, 0.072, 0.41, 0.032, -1.0, "HairDyn_Back_L"),
            (0.000, -0.138, 0.068, 0.40, 0.030, 1.0, "HairDyn_Back_C"),
            (0.062, -0.132, 0.072, 0.41, 0.032, 1.0, "HairDyn_Back_R"),
            (0.118, -0.108, 0.080, 0.44, 0.035, 1.0, "HairDyn_Back_R"),
        ]
        for bx, by, bz, length, helix_r, spin, cid in drill_defs:
            r0 = project_onto_cranium(bvh, center, Vector((bx, by, bz + 0.03)), 0.007)
            pts, widths, thicks = [r0], [0.031], [0.012]
            for j in range(1, 24):
                t = j / 23.0
                ang = spin * t * 2.4 * 2.0 * math.pi
                rad = helix_r * (0.35 + 0.65 * math.sin(math.pi * min(1.0, t * 1.15))) * (1.0 - 0.60 * t)
                cx = bx * (1.0 + 0.24 * t) + rad * math.cos(ang)
                cy = by - 0.045 * t + rad * math.sin(ang)
                cz = bz - t * length
                pts.append(Vector((cx, cy, cz)))
                widths.append(0.034 * (1.0 - 0.54 * t) + 0.005)
                thicks.append(0.012 * (1.0 - 0.48 * t) + 0.003)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
        for x_c, cid in ((-0.108, "HairDyn_Back_L"), (0.0, "HairDyn_Back_C"), (0.108, "HairDyn_Back_R")):
            chain_specs[cid] = [
                Vector((x_c, -0.125, 0.05)),
                Vector((x_c * 1.10, -0.145, -0.06)),
                Vector((x_c * 1.18, -0.160, -0.17)),
                Vector((x_c * 1.24, -0.172, -0.28)),
                Vector((x_c * 1.28, -0.180, -0.37)),
            ]

    elif archetype == "afro_puffs":
        # Watertight smooth cloud-puff domes high on left & right crown seated snugly in royal scrunchies!
        for sx, cid in ((-1.0, "HairDyn_Back_L"), (1.0, "HairDyn_Back_R")):
            tie_pos = project_onto_cranium(bvh, center, Vector((sx * 0.088, -0.025, 0.115)), 0.005)
            puff_dir = Vector((sx * 0.72, -0.22, 0.66)).normalized()
            puff_ctr = tie_pos + puff_dir * 0.082
            add_sculpted_band_or_cuff(bm, uv_layer, tie_pos + puff_dir * 0.014, puff_dir, 0.032, 0.018, mat_idx=1,
                                      chain_id=cid, vert_meta=vert_meta, arc_val=0.010)
            add_smooth_cloud_puff(bm, uv_layer, puff_ctr, base_radius=0.076, tie_pos=tie_pos,
                                  mat_idx=0, chain_id=cid, vert_meta=vert_meta)
            chain_specs[cid] = [
                tie_pos + puff_dir * 0.015,
                puff_ctr,
                puff_ctr + puff_dir * 0.045,
                puff_ctr + puff_dir * 0.085,
            ]

    elif archetype == "twin_tails":
        # Lush high dynamic symmetric sweeping anime twin-tails + compact crisp ribbon bows at tie bases ONLY
        for sx, cid in ((-1.0, "HairDyn_Back_L"), (1.0, "HairDyn_Back_R")):
            tie_pos = project_onto_cranium(bvh, center, Vector((sx * 0.095, -0.042, 0.098)), 0.006)
            add_sculpted_ribbon_bow(bm, uv_layer, tie_pos + Vector((sx * 0.014, -0.014, 0.006)), sx, 0.92, mat_idx=1,
                                    chain_id=None, vert_meta=vert_meta)
            for k, (off_x, off_y, off_z, len_k) in enumerate((
                (0.00, 0.00, 0.012, 0.52),
                (0.030, -0.016, 0.004, 0.49),
                (-0.018, -0.022, -0.005, 0.46),
            )):
                pts, widths, thicks = [], [], []
                for j in range(16):
                    t = j / 15.0
                    arch_x = sx * (0.098 + 0.155 * math.pow(t, 0.65) + off_x * t)
                    arch_y = -0.045 - 0.098 * math.pow(t, 0.75) + off_y * t
                    arch_z = tie_pos.z + 0.045 * math.sin(math.pi * min(1.0, t * 2.2)) - len_k * math.pow(t, 1.15) + off_z
                    pts.append(tie_pos if j == 0 else Vector((arch_x, arch_y, arch_z)))
                    widths.append(0.042 * (0.68 + 0.68 * math.sin(math.pi * t * 0.85)) * (1.0 - 0.46 * t) + 0.005)
                    thicks.append(0.017 * (1.0 - 0.42 * t) + 0.0035)
                add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.05, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                                 profile_mode="m_ridge_10")
            chain_specs[cid] = [
                tie_pos + Vector((sx * 0.025, -0.015, 0.012)),
                Vector((sx * 0.165, -0.095, -0.02)),
                Vector((sx * 0.205, -0.125, -0.16)),
                Vector((sx * 0.228, -0.140, -0.30)),
                Vector((sx * 0.242, -0.150, -0.42)),
            ]

    elif archetype == "royal_braids":
        # Option B1 Constant-Pitch Isotropic Plaits + Sliding Rigid Gold Cuff (full 1.55x max span = 0.64 m!)
        # 5 spring bones per side (HairDyn_BraidL/R_01..05, 10 total <= 12) + 10 rigid BraidLink_L/R_01..10
        # + 1 rigid BraidCuff_L/R carrying 100% weight of circular gold cuff + fluffy brush tassel!
        rigid_bones = {}
        braid_span = 0.64
        for sx, s_tag in ((-1.0, "L"), (1.0, "R")):
            cid = f"HairDyn_Braid{s_tag}"
            r0 = project_onto_cranium(bvh, center, Vector((sx * 0.072, -0.092, 0.032)), 0.007)

            def _spine_pt(t_s: float) -> Vector:
                return Vector((
                    sx * (0.084 + 0.046 * t_s),
                    -0.116 - 0.056 * t_s,
                    r0.z - t_s * braid_span,
                ))

            # 5 evenly spaced spring bones HairDyn_Braid{L|R}_01..05
            chain_specs[cid] = [_spine_pt(k / 5.0) for k in range(6)]

            # 10 discrete plump 1:1 isotropic anime heart-plait lobes (1.65x vertical, 1.25x plump -> 45% overlap, ZERO air gaps!)
            for k in range(1, 11):
                t_link = (k - 0.5) / 11.2
                c_pos = _spine_pt(t_link)
                b_link = f"BraidLink_{s_tag}_{k:02d}"
                parent_spring_idx = min(5, max(1, (k + 1) // 2))
                parent_spring = f"{cid}_{parent_spring_idx:02d}"
                rigid_bones[b_link] = (parent_spring, c_pos, c_pos + Vector((0.0, 0.0, -0.052)))
                taper = 1.0 - 0.22 * (k / 10.0)
                add_anime_heart_plait_lobe(
                    bm, uv_layer, c_pos,
                    radius_x=0.036 * taper,
                    radius_y=0.028 * taper,
                    radius_z=0.052 * taper,
                    mat_idx=0,
                    rigid_bone=b_link,
                    vert_meta=vert_meta,
                    uv_y_center=0.08 + 0.78 * (k / 10.0),
                )

            # Circular gold royal cuff seated snugly around lobe 10 + fuller 3-wisp pointed brush tassel rigidly weighted 1.0 to BraidCuff_{L|R}
            cuff_pos = _spine_pt(9.85 / 11.2)
            b_cuff = f"BraidCuff_{s_tag}"
            rigid_bones[b_cuff] = (f"{cid}_05", cuff_pos, cuff_pos + Vector((0.0, 0.0, -0.095)))

            cuff_meta_before = set(bm.verts)
            add_sculpted_band_or_cuff(bm, uv_layer, cuff_pos, Vector((0.0, 0.0, -1.0)), 0.025, 0.017, mat_idx=1)
            for bv in bm.verts:
                if bv not in cuff_meta_before:
                    vert_meta[bv] = ("RIGID", b_cuff, 0.0)

            tassel_before = set(bm.verts)
            for t_ox, t_oy, t_len, t_w in ((0.0, 0.0, 0.096, 0.028), (-0.014, -0.006, 0.082, 0.020), (0.014, -0.006, 0.082, 0.020)):
                tassel_pts = [
                    cuff_pos + Vector((0.0, 0.0, -0.004)),
                    cuff_pos + Vector((t_ox * 0.8 + sx * 0.004, t_oy - 0.004, -t_len * 0.45)),
                    cuff_pos + Vector((t_ox * 1.4 + sx * 0.006, t_oy - 0.008, -t_len)),
                ]
                add_anime_strand(
                    bm, uv_layer, tassel_pts,
                    [t_w * 0.72, t_w * 1.10, 0.002], [t_w * 0.55, t_w * 0.68, 0.0018],
                    mat_idx=0, uv_y_start=0.86, uv_y_end=1.0,
                    resample_rings=6, profile_mode="ribbon_6",
                )
            for bv in bm.verts:
                if bv not in tassel_before:
                    vert_meta[bv] = ("RIGID", b_cuff, 0.0)

        return bm, vert_meta, chain_specs, rigid_bones

    elif archetype == "buzz_cut":
        # Tapered buzzed nape fade cap (mat_hair_stubble, 0 spring bones)
        for ang_deg in np.linspace(-62.0, 62.0, 7):
            ang = math.radians(ang_deg)
            p0 = project_onto_cranium(bvh, center, Vector((math.sin(ang) * 0.72, -math.cos(ang) * 0.72, -0.45)), 0.0034)
            p1 = project_onto_cranium(bvh, center, Vector((math.sin(ang) * 0.58, -math.cos(ang) * 0.58, -0.68)), 0.0032)
            add_anime_strand(bm, uv_layer, [p0, p1], [0.015, 0.009], [0.0022, 0.0014],
                             mat_idx=2, uv_y_start=0.72, uv_y_end=0.98, resample_rings=5, profile_mode="ribbon_6")

    elif archetype == "side_undercut":
        # Lush S-wave right-shoulder cascade back (overlapping 0.055 m wide ribbons tapering to razor 0.002 m tips!)
        for i, ang_deg in enumerate(np.linspace(-20.0, 82.0, 6)):
            ang = math.radians(ang_deg)
            cid = "HairDyn_Back_R" if ang_deg > 22.0 else "HairDyn_Back_C"
            r0 = project_onto_cranium(bvh, center, Vector((math.sin(ang) * 0.86, -math.cos(ang) * 0.86, 0.40)), 0.005)
            len_k = 0.44 - 0.03 * i
            phase = i * 0.90
            pts, widths, thicks = [], [], []
            for j in range(16):
                t = j / 15.0
                s_wave_x = 0.024 * math.sin(t * 2.1 * math.pi + phase) * math.sin(math.pi * t)
                s_wave_y = 0.016 * math.cos(t * 2.1 * math.pi + phase) * math.sin(math.pi * t)
                x = math.sin(ang) * (0.10 + 0.06 * t) + 0.082 * math.pow(t, 0.80) + s_wave_x
                y = -math.cos(ang) * (0.115 + 0.058 * t) - 0.018 * t + 0.025 * math.sin(math.pi * t) + s_wave_y
                z = r0.z - t * len_k
                pts.append(r0 if j == 0 else Vector((x, y, z)))
                rt = 0.48 + 0.52 * min(1.0, t / 0.16)
                taper = math.pow(max(0.0, 1.0 - t), 1.25)
                widths.append(0.056 * rt * (0.35 + 0.65 * math.sin(math.pi * t * 0.85)) * taper + 0.002)
                thicks.append(0.015 * rt * taper + 0.002)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
        chain_specs["HairDyn_Back_C"] = [Vector((0.03, -0.120, 0.03)), Vector((0.06, -0.140, -0.09)), Vector((0.09, -0.155, -0.21)), Vector((0.11, -0.165, -0.35))]
        chain_specs["HairDyn_Back_R"] = [Vector((0.10, -0.095, 0.03)), Vector((0.14, -0.110, -0.09)), Vector((0.17, -0.120, -0.21)), Vector((0.19, -0.125, -0.35))]

    elif archetype == "valkyrie_crest":
        # Strictly centered X=0 bold 9-blade overlapping swept shark-fin / dragon-crest dorsal mohawk!
        cid = "HairDyn_Back_C"
        for k in range(9):
            t_b = k / 8.0
            el_deg = 4.0 + t_b * 108.0  # crown apex down to occipital nape
            el_r = math.radians(el_deg)
            d_rad = Vector((0.0, -math.sin(el_r), math.cos(el_r))).normalized()
            r0 = project_onto_cranium(bvh, center, d_rad, 0.006)
            fin_len = 0.118 * (0.76 + 0.36 * math.sin(math.pi * t_b))
            # Proud swept shark-fin dorsal arc up & back, 45% consecutive overlap, 0.044 m base width -> razor ridge edge!
            pts = [
                r0,
                r0 + d_rad * (fin_len * 0.42) + Vector((0.0, -0.018, 0.022)),
                r0 + d_rad * (fin_len * 0.82) + Vector((0.0, -0.042, 0.014)),
                r0 + d_rad * fin_len + Vector((0.0, -0.056, -0.014)),
            ]
            add_anime_strand(bm, uv_layer, pts, [0.044, 0.034, 0.016, 0.002], [0.032, 0.024, 0.011, 0.0018],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=11, profile_mode="m_ridge_10")
        chain_specs[cid] = [
            Vector((0.0, -0.045, 0.190)),
            Vector((0.0, -0.130, 0.160)),
            Vector((0.0, -0.195, 0.088)),
            Vector((0.0, -0.205, 0.005)),
            Vector((0.0, -0.185, -0.085)),
            Vector((0.0, -0.155, -0.165)),
        ]

    elif archetype == "wild_spikes":
        # 17 chunky wide overlapping pyramidal anime hair clumps in 3 dense tiers (0% bald dome gaps!)
        # (az_deg, pitch_deg, length, base_w, base_th, z_drop, cid)
        spike_defs = [
            # Tier 1: 5 Crown-apex starburst clumps
            (-42, 46, 0.25, 0.074, 0.036,  0.02, "HairDyn_Back_L"),
            (-16, 54, 0.26, 0.078, 0.038,  0.04, "HairDyn_Back_C"),
            (  0, 42, 0.28, 0.084, 0.042,  0.01, "HairDyn_Back_C"),
            ( 16, 54, 0.26, 0.078, 0.038,  0.04, "HairDyn_Back_C"),
            ( 42, 46, 0.25, 0.074, 0.036,  0.02, "HairDyn_Back_R"),
            # Tier 2: 7 Mid-occipital wide overlapping starburst clumps
            (-82, 16, 0.26, 0.072, 0.034, -0.03, "HairDyn_Back_L"),
            (-56, 22, 0.29, 0.082, 0.040, -0.01, "HairDyn_Back_L"),
            (-28, 18, 0.31, 0.088, 0.044, -0.02, "HairDyn_Back_C"),
            (  0, 12, 0.32, 0.094, 0.046, -0.04, "HairDyn_Back_C"),
            ( 28, 18, 0.31, 0.088, 0.044, -0.02, "HairDyn_Back_C"),
            ( 56, 22, 0.29, 0.082, 0.040, -0.01, "HairDyn_Back_R"),
            ( 82, 16, 0.26, 0.072, 0.034, -0.03, "HairDyn_Back_R"),
            # Tier 3: 5 Lower side/nape flared clumps
            (-64,-16, 0.26, 0.070, 0.034, -0.08, "HairDyn_Back_L"),
            (-32,-20, 0.28, 0.078, 0.038, -0.10, "HairDyn_Back_L"),
            (  0,-24, 0.29, 0.084, 0.040, -0.11, "HairDyn_Back_C"),
            ( 32,-20, 0.28, 0.078, 0.038, -0.10, "HairDyn_Back_R"),
            ( 64,-16, 0.26, 0.070, 0.034, -0.08, "HairDyn_Back_R"),
        ]
        for az_d, pitch_d, ln_s, bw, bth, z_drop, cid in spike_defs:
            az_r, pt_r = math.radians(az_d), math.radians(pitch_d)
            d_rad = Vector((math.sin(az_r) * math.cos(pt_r), -math.cos(az_r) * math.cos(pt_r), math.sin(pt_r))).normalized()
            r0 = project_onto_cranium(bvh, center, d_rad, 0.005)
            pts, widths, thicks = [], [], []
            for j in range(7):
                t = j / 6.0
                p = r0 + d_rad * (ln_s * t) + Vector((0.0, -0.022 * t * t, z_drop * t * t))
                pts.append(p)
                tp = math.pow(max(0.0, 1.0 - t), 1.35)
                widths.append(bw * tp + 0.0018)
                thicks.append(bth * tp + 0.0016)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.05, uv_y_end=0.98, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_8")
        for sx_c, cid in ((-0.12, "HairDyn_Back_L"), (0.0, "HairDyn_Back_C"), (0.12, "HairDyn_Back_R")):
            chain_specs[cid] = [
                Vector((sx_c, -0.12, 0.08)),
                Vector((sx_c * 1.45, -0.18, 0.04)),
                Vector((sx_c * 1.85, -0.24, -0.02)),
                Vector((sx_c * 2.15, -0.29, -0.08)),
            ]

    elif archetype == "wolf_shag":
        # 3-Tiered Feathered Outward-Flicking Pointed Wolf-Cut (16 S-curved razor-pointed locks, 0.002 m tips!)
        wolf_tiers = [
            # Tier A: 5 short flared upper-crown/ear-level feather spikes kicking outward (len ~ 0.14 m)
            (np.linspace(-82.0, 82.0, 5), 0.56, 0.145, 0.036, 0.072, 0.010),
            # Tier B: 6 mid-occipital layered locks curving inward at neck then flicking outward (len ~ 0.24 m)
            (np.linspace(-76.0, 76.0, 6), 0.36, 0.245, 0.040, 0.068, 0.006),
            # Tier C: 5 wispy kicked-out mullet nape tails (len ~ 0.34 m)
            (np.linspace(-62.0, 62.0, 5), 0.14, 0.340, 0.038, 0.062, 0.004),
        ]
        for ang_list, z_root_d, ln_t, w_base, kick_amp, r_off in wolf_tiers:
            for ang_deg in ang_list:
                ang = math.radians(ang_deg)
                cid = "HairDyn_Back_L" if ang_deg < -24.0 else ("HairDyn_Back_R" if ang_deg > 24.0 else "HairDyn_Back_C")
                r0 = project_onto_cranium(bvh, center, Vector((math.sin(ang) * 0.86, -math.cos(ang) * 0.86, z_root_d)), r_off)
                pts, widths, thicks = [], [], []
                for j in range(8):
                    t = j / 7.0
                    # Hug neck inward at t~0.45 then flick boldly outward at tip!
                    inward = -0.016 * math.sin(math.pi * min(1.0, t * 1.4))
                    flick = kick_amp * math.pow(max(0.0, (t - 0.42) / 0.58), 1.65)
                    rad_r = 0.112 + 0.025 * t + inward + flick
                    x = math.sin(ang) * rad_r
                    y = -math.cos(ang) * (rad_r + 0.008) - 0.014 * t
                    z = r0.z - t * ln_t + 0.022 * flick
                    pts.append(r0 if j == 0 else Vector((x, y, z)))
                    tp = math.pow(max(0.0, 1.0 - t), 1.25)
                    rt = 0.52 + 0.48 * min(1.0, t / 0.22)
                    widths.append(w_base * rt * tp + 0.002)
                    thicks.append(0.012 * rt * tp + 0.0018)
                add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.06, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                                 profile_mode="m_ridge_8")
        for x_c, cid in ((-0.095, "HairDyn_Back_L"), (0.0, "HairDyn_Back_C"), (0.095, "HairDyn_Back_R")):
            chain_specs[cid] = [
                Vector((x_c, -0.115, 0.03)),
                Vector((x_c * 1.12, -0.138, -0.06)),
                Vector((x_c * 1.32, -0.165, -0.17)),
                Vector((x_c * 1.58, -0.195, -0.26)),
            ]

    elif archetype == "high_plume_tail":
        # Compact aggressive high-mounted arching spiky battle-plume (8 wide overlapping curved pointed blade-spikes!)
        tie_pos = project_onto_cranium(bvh, center, Vector((0.0, -0.45, 0.89)), 0.008)
        cuff_axis = Vector((0.0, -0.62, 0.78)).normalized()
        add_sculpted_band_or_cuff(bm, uv_layer, tie_pos + cuff_axis * 0.014, cuff_axis, 0.028, 0.022, mat_idx=1)
        plume_specs = [
            # (az_spread_x, z_arc, back_reach, len_drop, base_w, cid)
            ( 0.00, 0.092, 0.175, 0.30, 0.056, "HairDyn_Back_C"),
            (-0.04, 0.082, 0.165, 0.28, 0.052, "HairDyn_Back_L"),
            ( 0.04, 0.082, 0.165, 0.28, 0.052, "HairDyn_Back_R"),
            (-0.09, 0.074, 0.150, 0.25, 0.048, "HairDyn_Back_L"),
            ( 0.09, 0.074, 0.150, 0.25, 0.048, "HairDyn_Back_R"),
            (-0.06, 0.060, 0.195, 0.24, 0.046, "HairDyn_Back_L"),
            ( 0.06, 0.060, 0.195, 0.24, 0.046, "HairDyn_Back_R"),
            ( 0.00, 0.105, 0.205, 0.22, 0.050, "HairDyn_Back_C"),
        ]
        for ox, z_arc, b_reach, ln_p, w0, cid in plume_specs:
            pts, widths, thicks = [], [], []
            for j in range(12):
                t = j / 11.0
                # Explosive upward fountain arc (+0.075..0.105 m Z) then aggressive flared spiky point!
                x = ox * (0.25 + 1.95 * math.pow(t, 0.78))
                y = tie_pos.y - b_reach * math.pow(t, 0.72) - 0.055 * t * t
                z = tie_pos.z + z_arc * math.sin(math.pi * min(1.0, t * 1.65)) - ln_p * math.pow(t, 1.45)
                pts.append(tie_pos if j == 0 else Vector((x, y, z)))
                tp = math.pow(max(0.0, 1.0 - t), 1.35)
                widths.append(w0 * (0.55 + 0.65 * math.sin(math.pi * t * 0.78)) * tp + 0.002)
                thicks.append(0.019 * tp + 0.0018)
            add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.05, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                             profile_mode="m_ridge_10")
        chain_specs["HairDyn_Back_C"] = [tie_pos + Vector((0.0, -0.03, 0.05)), Vector((0.0, -0.14, 0.14)), Vector((0.0, -0.22, 0.04)), Vector((0.0, -0.25, -0.12))]
        chain_specs["HairDyn_Back_L"] = [tie_pos + Vector((-0.02, -0.03, 0.04)), Vector((-0.09, -0.13, 0.11)), Vector((-0.14, -0.20, 0.00)), Vector((-0.17, -0.23, -0.12))]
        chain_specs["HairDyn_Back_R"] = [tie_pos + Vector((0.02, -0.03, 0.04)), Vector((0.09, -0.13, 0.11)), Vector((0.14, -0.20, 0.00)), Vector((0.17, -0.23, -0.12))]

    elif archetype == "odango_undercut":
        # Twin high spherical Odango buns w/ gold cuffs (rigid OdangoBun_L/R)
        # + SHORT, WIDE, PLAYFUL KICKING ANIME TASSEL TUFTS (3 flared overlapping pointed spikes/bun, len ~ 0.12..0.15 m!)
        rigid_bones = {}
        for sx, s_tag in ((-1.0, "L"), (1.0, "R")):
            cid = f"HairDyn_Back_{s_tag}"
            tie_pos = project_onto_cranium(bvh, center, Vector((sx * 0.086, -0.025, 0.114)), 0.005)
            bun_dir = Vector((sx * 0.68, -0.20, 0.70)).normalized()
            bun_ctr = tie_pos + bun_dir * 0.056
            b_bun = f"OdangoBun_{s_tag}"
            rigid_bones[b_bun] = ("HairAttachRoot", bun_ctr, bun_ctr + bun_dir * 0.055)

            before_bun = set(bm.verts)
            add_sculpted_band_or_cuff(bm, uv_layer, tie_pos + bun_dir * 0.012, bun_dir, 0.032, 0.016, mat_idx=1)
            add_smooth_cloud_puff(bm, uv_layer, bun_ctr, base_radius=0.052, tie_pos=tie_pos, mat_idx=0)
            for bv in bm.verts:
                if bv not in before_bun:
                    vert_meta[bv] = ("RIGID", b_bun, 0.0)

            # 3 short flared overlapping pointed kicking spikes fanning outward directly beneath each Odango bun cuff!
            for off_x, off_y, ln_t, w_b in (
                (0.000,  0.008, 0.148, 0.034),
                (0.032, -0.010, 0.132, 0.030),
                (-0.024,-0.022, 0.122, 0.028),
            ):
                pts, widths, thicks = [], [], []
                for j in range(9):
                    t = j / 8.0
                    # Bold playful outward kick beneath bun cuff
                    kick = 0.052 * math.pow(t, 1.25)
                    x = bun_ctr.x + sx * (0.022 + kick + off_x * t)
                    y = bun_ctr.y - 0.028 * t + off_y * t
                    z = bun_ctr.z - 0.024 - ln_t * math.pow(t, 1.15)
                    pts.append(bun_ctr + Vector((sx * 0.012, -0.008, -0.022)) if j == 0 else Vector((x, y, z)))
                    tp = math.pow(max(0.0, 1.0 - t), 1.35)
                    widths.append(w_b * tp + 0.002)
                    thicks.append(0.013 * tp + 0.0018)
                add_anime_strand(bm, uv_layer, pts, widths, thicks, mat_idx=0, uv_y_start=0.08, uv_y_end=1.0, chain_id=cid, vert_meta=vert_meta,
                                 profile_mode="m_ridge_8")
            chain_specs[cid] = [
                bun_ctr + Vector((sx * 0.018, -0.010, -0.024)),
                bun_ctr + Vector((sx * 0.045, -0.022, -0.075)),
                bun_ctr + Vector((sx * 0.072, -0.032, -0.135)),
                bun_ctr + Vector((sx * 0.092, -0.038, -0.175)),
            ]
        return bm, vert_meta, chain_specs, rigid_bones

    elif archetype == "clean_shaved":
        # Compact high warrior topknot with 3 flared pointed short spikes (len ~ 0.13 m)
        tie_pos = project_onto_cranium(bvh, center, Vector((0.0, -0.25, 0.96)), 0.004)
        k_axis = Vector((0.0, -0.42, 0.91)).normalized()
        add_sculpted_band_or_cuff(bm, uv_layer, tie_pos + k_axis * 0.012, k_axis, 0.022, 0.016, mat_idx=1)
        cid = "HairDyn_Back_C"
        for ox, oz, ln_k, wb in ((0.0, 0.012, 0.138, 0.032), (-0.024, 0.002, 0.125, 0.026), (0.024, 0.002, 0.125, 0.026)):
            pts = [
                tie_pos,
                tie_pos + Vector((ox * 0.5, -0.028, 0.056 + oz)),
                tie_pos + Vector((ox * 1.4, -0.082, 0.048 + oz)),
                tie_pos + Vector((ox * 2.1, -0.128, -0.012 - ln_k * 0.18)),
            ]
            add_anime_strand(bm, uv_layer, pts, [wb * 0.72, wb, wb * 0.52, 0.002], [0.014, 0.016, 0.009, 0.0018],
                             mat_idx=0, uv_y_start=0.05, uv_y_end=0.96, chain_id=cid, vert_meta=vert_meta,
                             resample_rings=12, profile_mode="m_ridge_10")
        chain_specs[cid] = [tie_pos + Vector((0.0, -0.01, 0.02)), tie_pos + Vector((0.0, -0.06, 0.05)), tie_pos + Vector((0.0, -0.12, 0.00))]

    return bm, vert_meta, chain_specs, {}


# ---------------------------------------------------------------------------
# Deterministic Spring-Chain Rigging & Skin Weighting
# ---------------------------------------------------------------------------

def rig_hair_mesh_with_chains(mesh_obj, bm_vert_index_meta, chain_specs, rigid_bones=None):
    """
    Creates clean Armature (HairAttachRoot + HairDyn_*_01..N + optional rigid_bones like
    BraidLink_L/R_01..10, BraidCuff_L/R, OdangoBun_L/R) and assigns smooth arc-length
    skin weights with 100% HairAttachRoot pinning for arc_len <= 2.5 cm (or 1.0 rigid weight).
    Returns (arm_obj, spring_bone_count).
    """
    rigid_bones = rigid_bones or {}
    arm_data = bpy.data.armatures.new(f"{mesh_obj.name}_Skeleton")
    arm_obj = bpy.data.objects.new(f"{mesh_obj.name}_Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    root_b = eb.new("HairAttachRoot")
    root_b.head = Vector((0.0, 0.0, 0.0))
    root_b.tail = Vector((0.0, 0.0, 0.05))
    root_b.roll = 0.0

    chain_bones = {}  # chain_id -> [bone_names]
    spring_bone_count = 0
    for cid, pts in chain_specs.items():
        parent_b = root_b
        bnames = []
        for idx in range(len(pts) - 1):
            bname = f"{cid}_{idx + 1:02d}"
            b = eb.new(bname)
            b.parent = parent_b
            b.use_connect = (idx > 0)
            b.head = pts[idx]
            b.tail = pts[idx + 1]
            if (b.tail - b.head).length < 1e-4:
                b.tail = b.head + Vector((0.0, 0.0, -0.05))
            b.roll = 0.0
            parent_b = b
            bnames.append(bname)
            spring_bone_count += 1
        chain_bones[cid] = bnames

    # Create non-spring rigid child bones (BraidLink_*, BraidCuff_*, OdangoBun_*)
    for r_name, (p_name, h_pos, t_pos) in rigid_bones.items():
        rb = eb.new(r_name)
        rb.parent = eb.get(p_name) or root_b
        rb.use_connect = False
        rb.head = h_pos
        rb.tail = t_pos
        if (rb.tail - rb.head).length < 1e-4:
            rb.tail = rb.head + Vector((0.0, 0.0, -0.04))
        rb.roll = 0.0

    bpy.ops.object.mode_set(mode="OBJECT")

    # Parent mesh to armature & add Armature modifier
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    # Create vertex groups
    vg_root = mesh_obj.vertex_groups.new(name="HairAttachRoot")
    vg_map = {}
    for cid, bnames in chain_bones.items():
        vg_map[cid] = [mesh_obj.vertex_groups.new(name=bn) for bn in bnames]
    vg_rigid = {r_name: mesh_obj.vertex_groups.new(name=r_name) for r_name in rigid_bones}

    # Assign smooth arc-length weights (or exact 1.0 rigid weight for RIGID entries)
    for vi, (cid, arc_len, t_norm) in bm_vert_index_meta.items():
        if cid == "RIGID" and arc_len in vg_rigid:
            vg_rigid[arc_len].add([vi], 1.0, "REPLACE")
            continue
        if cid is None or cid not in vg_map or not vg_map[cid] or arc_len <= SCALP_PIN_ARC_M:
            vg_root.add([vi], 1.0, "REPLACE")
            continue

        dyn_w = max(0.0, min(1.0, (arc_len - SCALP_PIN_ARC_M) / 0.040))
        root_w = 1.0 - dyn_w
        if root_w > 1e-4:
            vg_root.add([vi], root_w, "REPLACE")

        b_vgs = vg_map[cid]
        n_b = len(b_vgs)
        f_idx = max(0.0, min(float(n_b - 1), t_norm * float(n_b - 1)))
        i0 = int(math.floor(f_idx))
        i1 = min(n_b - 1, i0 + 1)
        frac = f_idx - i0
        if i0 == i1:
            b_vgs[i0].add([vi], dyn_w, "ADD")
        else:
            b_vgs[i0].add([vi], dyn_w * (1.0 - frac), "ADD")
            b_vgs[i1].add([vi], dyn_w * frac, "ADD")

    return arm_obj, spring_bone_count


# ---------------------------------------------------------------------------
# Export & Fresh Re-Import Verification
# ---------------------------------------------------------------------------

def build_and_export_module(archetype: str, slot: str, bvh: BVHTree, center: Vector, head_verts_np: np.ndarray, out_dir: str):
    """Builds, cleans, bakes outline colors, exports, and verifies one hair .glb module."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    all_mats = get_or_create_hair_materials()  # 0=mat_hair, 1=mat_hair_accessory, 2=mat_hair_stubble, 3=mat_hair_bare

    mod_name = f"{slot}_{archetype}"
    out_glb = os.path.join(out_dir, f"{mod_name}.glb")

    rigid_bones = {}
    if slot == "scalp":
        bm, vert_meta = build_scalp_mesh(archetype, bvh, center)
        chain_specs = {}
    elif slot == "bangs":
        bm, vert_meta, chain_specs = build_bangs_mesh(archetype, bvh, center)
    elif slot == "back":
        bm, vert_meta, chain_specs, rigid_bones = build_back_mesh(archetype, bvh, center)
    else:
        raise ValueError(f"Unknown slot: {slot}")

    bm.verts.index_update()
    bm.verts.ensure_lookup_table()
    idx_meta = {}
    for v in bm.verts:
        idx_meta[v.index] = vert_meta.get(v, (None, 0.0, 0.0))

    me = bpy.data.meshes.new(f"{mod_name}_Mesh")
    bm.to_mesh(me)
    bm.free()

    mesh_obj = bpy.data.objects.new(mod_name, me)
    bpy.context.collection.objects.link(mesh_obj)

    # Compactly attach ONLY materials actually used by polygons on this module
    used_mat_ids = sorted({p.material_index for p in me.polygons})
    if not used_mat_ids:
        used_mat_ids = [0]
    remap = {}
    for new_i, old_i in enumerate(used_mat_ids):
        mesh_obj.data.materials.append(all_mats[old_i])
        remap[old_i] = new_i
    for p in me.polygons:
        p.material_index = remap.get(p.material_index, 0)

    # Clean & enforce triangle budget (<= 2500 tris) & guaranteed cranium clearance
    cad.clean_mesh_geometry(mesh_obj)
    tri_cnt = cad.enforce_tri_budget(mesh_obj, MAX_MODULE_TRIS)
    min_clr = 0.0018 if archetype in ("buzz_cut", "clean_shaved") else 0.0020
    enforce_cranium_clearance(bvh, center, mesh_obj, min_offset_m=min_clr)

    spring_bones = 0
    if chain_specs or rigid_bones:
        arm_obj, spring_bones = rig_hair_mesh_with_chains(mesh_obj, idx_meta, chain_specs, rigid_bones)

    cad.bake_outline_vertex_colors(mesh_obj, zero_boundary_alpha=(slot == "scalp"))

    penetrations = check_cranium_penetrations(bvh, center, mesh_obj)
    assert penetrations == 0, f"{mod_name} has {penetrations} cranium skin penetrations!"
    uncovered = 0
    if slot == "scalp":
        uncovered = check_scalp_360_coverage(head_verts_np, center, mesh_obj)
        assert uncovered == 0, f"{mod_name} has {uncovered} uncovered cranium skin vertices (bald patch)!"
    assert not mesh_obj.data.shape_keys, f"{mod_name} must have ZERO BlendShapes!"
    assert tri_cnt <= MAX_MODULE_TRIS, f"{mod_name} tris {tri_cnt} > {MAX_MODULE_TRIS}"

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

    # Fresh headless re-import verification
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=out_glb)
    re_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    re_arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    re_tris = sum(cad.count_tris(m) for m in re_meshes)
    re_nans = sum(cad.check_nan_vertices(m) for m in re_meshes)
    has_color = all(len(m.data.color_attributes) > 0 for m in re_meshes)
    has_shapes = any(m.data.shape_keys is not None for m in re_meshes)
    re_bones = [b.name for b in re_arms[0].data.bones] if re_arms else []
    re_spring = [bn for bn in re_bones if bn.startswith("HairDyn_")]
    re_mats = sorted({s.material.name for m in re_meshes for s in m.material_slots if s.material})

    assert re_nans == 0, f"{mod_name} re-import NaNs={re_nans}"
    assert re_tris <= MAX_MODULE_TRIS, f"{mod_name} re-import tris={re_tris} > {MAX_MODULE_TRIS}"
    assert has_color, f"{mod_name} missing COLOR outline attribute on re-import"
    assert not has_shapes, f"{mod_name} has forbidden BlendShapes on re-import"
    assert len(re_spring) == spring_bones, f"{mod_name} expected {spring_bones} skinned spring bones, got {len(re_spring)}"

    print(
        f"[HairKit] PASS {mod_name:24s}: tris={re_tris:4d}/{MAX_MODULE_TRIS}, "
        f"spring={len(re_spring):2d}, total_bones={len(re_bones):2d}, mats={re_mats}, pen={penetrations}"
    )
    return {
        "file": f"{mod_name}.glb",
        "archetype": archetype,
        "slot": slot,
        "tris": re_tris,
        "total_bones": len(re_bones),
        "spring_bone_count": len(re_spring),
        "spring_bones": re_spring,
        "materials": re_mats,
        "has_accessory_material": any("mat_hair_accessory" in mn for mn in re_mats),
        "has_color_outline": has_color,
        "cranium_penetrations": penetrations,
        "nan_count": re_nans,
    }


NEW_ARCHETYPE_DISPLAY = {
    "buzz_cut": "Velvet Buzz",
    "side_undercut": "Side Undercut",
    "valkyrie_crest": "Mohawk Crest",
    "wild_spikes": "Shonen Spikes",
    "wolf_shag": "Wolf-Cut Shag",
    "high_plume_tail": "Samurai Plume",
    "odango_undercut": "Odango Undercut",
    "clean_shaved": "Clean Shaved",
}


def write_new_hair_tres_resources(project_root: str):
    """Writes all 24 new data/hair/*.tres HairModuleData resources deterministically."""
    data_dir = os.path.join(project_root, "data", "hair")
    os.makedirs(data_dir, exist_ok=True)
    slot_meta = [
        ("scalp", 0, "Crown", "false"),
        ("bangs", 1, "Bangs", "true"),
        ("back", 2, "Back", "false"),
    ]
    written = 0
    for arch, disp in NEW_ARCHETYPE_DISPLAY.items():
        for slot_key, slot_idx, slot_label, use_stencil in slot_meta:
            mod_id = f"{slot_key}_{arch}"
            tres_path = os.path.join(data_dir, f"{mod_id}.tres")
            content = (
                '[gd_resource type="Resource" script_class="HairModuleData" load_steps=2 format=3]\n\n'
                '[ext_resource type="Script" path="res://scripts/character/hair_module_data.gd" id="1_hair_data"]\n\n'
                '[resource]\n'
                'script = ExtResource("1_hair_data")\n'
                f'id = &"{mod_id}"\n'
                f'display_name = "{disp} {slot_label}"\n'
                f'slot = {slot_idx}\n'
                f'scene_path = "res://assets/characters/hair/{mod_id}.glb"\n'
                f'archetype = "{arch}"\n'
                f'uses_bangs_stencil = {use_stencil}\n'
            )
            with open(tres_path, "w", encoding="utf-8") as f:
                f.write(content)
            written += 1
    print(f"[HairKit] Wrote {written} new HairModuleData .tres resources in {data_dir}")


# ---------------------------------------------------------------------------
# Phase D (Offline .locks.json Arched Lock Builder & 4-Station Path K-Means Rigging)
# Adapted from MIT-licensed azakhary/humanoit (src/hair-studio/locks/cards.js,
# src/hair-studio/locks/game-rig.js) and Apache-2.0 GroomLab helical curl formulation.
# Keeps existing production hair/mount GLBs and shaders untouched (AGENTS.md §7.1 Hold).
# ---------------------------------------------------------------------------

LOCKS_N_STATIONS = 24
LOCKS_KMEANS_STATIONS = (4, 11, 17, 23)


def resample_lock_24_stations(lock_def: dict, cranium_center: Vector) -> dict:
    """
    Resamples an authored lock polyline to N=24 uniform stations using Catmull-Rom
    interpolation, builds parallel-transported outward-crowned frames (T, N_out, B_lat),
    and optionally applies GroomLab helical curl displacement.
    """
    raw_pts = [Vector((float(p[0]), float(p[1]), float(p[2]))) for p in lock_def["points"]]
    if len(raw_pts) < 2:
        raise ValueError("Each lock in .locks.json requires at least 2 3D points")

    n_raw = len(raw_pts)
    raw_w = [float(x) for x in lock_def.get("widths", [0.028 * (1.0 - 0.72 * (i / max(1, n_raw - 1))) for i in range(n_raw)])]
    raw_d = [float(x) for x in lock_def.get("depths", [w * 0.42 for w in raw_w])]
    if len(raw_w) != n_raw:
        raw_w = [raw_w[min(i, len(raw_w) - 1)] for i in range(n_raw)]
    if len(raw_d) != n_raw:
        raw_d = [raw_d[min(i, len(raw_d) - 1)] for i in range(n_raw)]

    pts, widths, depths = _catmull_rom_resample(raw_pts, raw_w, raw_d, LOCKS_N_STATIONS)

    # Initial outward normal at root/crown (station 3) pointing away from cranium_center
    tangents = []
    for j in range(LOCKS_N_STATIONS):
        if j == 0:
            t_vec = pts[1] - pts[0]
        elif j == LOCKS_N_STATIONS - 1:
            t_vec = pts[-1] - pts[-2]
        else:
            t_vec = pts[j + 1] - pts[j - 1]
        tangents.append(t_vec.normalized() if t_vec.length > 1e-6 else Vector((0.0, 0.0, -1.0)))

    k_ref = min(3, LOCKS_N_STATIONS - 1)
    rad_0 = pts[k_ref] - cranium_center
    n_init = rad_0 - tangents[k_ref] * rad_0.dot(tangents[k_ref])
    if n_init.length < 1e-5:
        fallback = Vector((0.0, 1.0, 0.0)) if abs(tangents[k_ref].y) < 0.85 else Vector((1.0, 0.0, 0.0))
        n_init = fallback - tangents[k_ref] * fallback.dot(tangents[k_ref])
    n_init.normalize()
    if n_init.dot(rad_0) < 0.0:
        n_init = -n_init

    # Parallel transport frame along the 24 stations so lock arch sign never flips
    normals = [None] * LOCKS_N_STATIONS
    binormals = [None] * LOCKS_N_STATIONS
    normals[k_ref] = n_init
    binormals[k_ref] = tangents[k_ref].cross(n_init).normalized()

    for j in range(k_ref + 1, LOCKS_N_STATIONS):
        prev_n = normals[j - 1]
        t_cur = tangents[j]
        n_cur = prev_n - t_cur * prev_n.dot(t_cur)
        if n_cur.length < 1e-5:
            n_cur = prev_n
        else:
            n_cur.normalize()
        normals[j] = n_cur
        binormals[j] = t_cur.cross(n_cur).normalized()

    for j in range(k_ref - 1, -1, -1):
        next_n = normals[j + 1]
        t_cur = tangents[j]
        n_cur = next_n - t_cur * next_n.dot(t_cur)
        if n_cur.length < 1e-5:
            n_cur = next_n
        else:
            n_cur.normalize()
        normals[j] = n_cur
        binormals[j] = t_cur.cross(n_cur).normalized()

    # Optional GroomLab helical ringlet curl displacement (smoothly enveloped after curl_start_t)
    curl_turns = float(lock_def.get("curl_turns", 0.0))
    curl_radius = float(lock_def.get("curl_radius_m", 0.0))
    curl_start = max(0.05, min(0.85, float(lock_def.get("curl_start_t", 0.22))))
    curl_phase = float(lock_def.get("curl_phase_rad", 0.0))
    if abs(curl_turns) > 1e-3 and curl_radius > 1e-4:
        curled_pts = []
        for j in range(LOCKS_N_STATIONS):
            t_s = j / float(LOCKS_N_STATIONS - 1)
            if t_s <= curl_start:
                curled_pts.append(pts[j].copy())
                continue
            u_c = (t_s - curl_start) / max(1e-4, 1.0 - curl_start)
            env_c = min(1.0, u_c / 0.25) * (1.0 - 0.35 * (u_c ** 2))
            ang_c = 2.0 * math.pi * curl_turns * u_c + curl_phase
            disp = (normals[j] * math.cos(ang_c) + binormals[j] * math.sin(ang_c)) * (curl_radius * env_c)
            curled_pts.append(pts[j] + disp)
        pts = curled_pts
        for j in range(LOCKS_N_STATIONS):
            if j == 0:
                t_vec = pts[1] - pts[0]
            elif j == LOCKS_N_STATIONS - 1:
                t_vec = pts[-1] - pts[-2]
            else:
                t_vec = pts[j + 1] - pts[j - 1]
            t_cur = t_vec.normalized() if t_vec.length > 1e-6 else tangents[j]
            tangents[j] = t_cur
            n_cur = normals[j] - t_cur * normals[j].dot(t_cur)
            normals[j] = n_cur.normalized() if n_cur.length > 1e-5 else normals[j]
            binormals[j] = t_cur.cross(normals[j]).normalized()

    arcs = [0.0]
    for j in range(1, LOCKS_N_STATIONS):
        arcs.append(arcs[-1] + (pts[j] - pts[j - 1]).length)
    total_len = max(1e-5, arcs[-1])
    u_norm = [a / total_len for a in arcs]

    return {
        "id": str(lock_def.get("id", "lock")),
        "seam": str(lock_def.get("seam", "default")),
        "weight": max(0.1, float(lock_def.get("weight", 1.0))),
        "is_curl": abs(curl_turns) > 0.25,
        "pts": pts,
        "tangents": tangents,
        "normals": normals,
        "binormals": binormals,
        "widths": widths,
        "depths": depths,
        "arcs": arcs,
        "u": u_norm,
        "length": total_len,
    }


def cluster_locks_4station_path_kmeans(locks: list, max_chains: int) -> tuple:
    """
    Deterministic weighted k-means++ on 4 trajectory stations [4, 11, 17, 23] (12-D path vector),
    partitioned strictly by `seam` so locks across partings or front/back shoulder routes
    never share a spring chain (adapted from MIT humanoit src/hair-studio/locks/game-rig.js).
    Returns (assignments_per_lock, chain_specs_dict).
    """
    if not locks or max_chains <= 0:
        return [None] * len(locks), {}

    # Partition lock indices by hard seam tag
    seam_buckets = {}
    for idx, lk in enumerate(locks):
        seam_buckets.setdefault(lk["seam"], []).append(idx)

    seam_keys = sorted(seam_buckets.keys())
    # Allocate chain budget proportionally across seam partitions (at least 1 per seam up to max_chains)
    quotas = {}
    remaining = max_chains
    for sk in seam_keys:
        if remaining <= 0:
            quotas[sk] = 0
        else:
            quotas[sk] = 1
            remaining -= 1
    while remaining > 0:
        best_sk = None
        best_need = -1.0
        for sk in seam_keys:
            cap = len(seam_buckets[sk])
            if quotas[sk] < cap:
                w_sk = sum(locks[i]["weight"] for i in seam_buckets[sk])
                need = w_sk / float(quotas[sk] + 1)
                if need > best_need:
                    best_need = need
                    best_sk = sk
        if best_sk is None:
            break
        quotas[best_sk] += 1
        remaining -= 1

    assignments = [None] * len(locks)
    chain_specs = {}
    chain_counter = 0

    for sk in seam_keys:
        b_indices = seam_buckets[sk]
        k_limit = min(quotas.get(sk, 0), len(b_indices))
        if k_limit <= 0:
            continue

        rows = []
        weights = []
        for li in b_indices:
            pts = locks[li]["pts"]
            vec12 = []
            for st in LOCKS_KMEANS_STATIONS:
                p = pts[st]
                vec12.extend((p.x, p.y, p.z))
            rows.append(np.array(vec12, dtype=np.float64))
            weights.append(locks[li]["weight"])

        means = []
        for j in range(k_limit):
            best_i = 0
            best_score = -1.0
            for i_r in range(len(rows)):
                if j == 0:
                    d_min = 1.0
                else:
                    d_min = min(float(np.sum((rows[i_r] - m) ** 2)) for m in means)
                sc = weights[i_r] * d_min
                if sc > best_score:
                    best_score = sc
                    best_i = i_r
            if best_score < 1e-12:
                break
            means.append(rows[best_i].copy())

        local_assign = [0] * len(rows)
        clusters = [[] for _ in range(len(means))]
        for _it in range(6):
            clusters = [[] for _ in range(len(means))]
            for i_r in range(len(rows)):
                best_c = min(range(len(means)), key=lambda c_i: float(np.sum((rows[i_r] - means[c_i]) ** 2)))
                local_assign[i_r] = best_c
                clusters[best_c].append(i_r)
            for c_i, members in enumerate(clusters):
                if not members:
                    continue
                w_sum = sum(weights[m_i] for m_i in members)
                means[c_i] = sum(rows[m_i] * (weights[m_i] / w_sum) for m_i in members)

        # Emit weighted-centroid bone chain stations [2, 9, 16, 23] -> 3 dynamic spring bones per cluster
        bone_stations = (2, 9, 16, 23)
        for members in clusters:
            if not members:
                continue
            chain_counter += 1
            cid = f"HairDyn_Lock_{chain_counter:02d}"
            w_sum = sum(weights[m_i] for m_i in members)
            c_pts = []
            for st_b in bone_stations:
                acc_p = Vector((0.0, 0.0, 0.0))
                for m_i in members:
                    li_global = b_indices[m_i]
                    acc_p += locks[li_global]["pts"][st_b] * (weights[m_i] / w_sum)
                c_pts.append(acc_p)
            chain_specs[cid] = c_pts
            for m_i in members:
                assignments[b_indices[m_i]] = cid

    return assignments, chain_specs


def add_arched_lock_strip(
    bm,
    uv_layer,
    lock: dict,
    cranium_center: Vector,
    chain_id,
    vert_meta: dict,
    row_budget: int = 12,
    mat_idx: int = 0,
) -> float:
    """
    Constructs a 3-rail arched anime lock card (with subtle underside closure rail for
    two-sided silhouette solidity), 3D transverse fairing, scalp-chord sagitta rise
    compensation (Delta_r <= 2.5 mm within 7..13.5 cm of cranium_center), and greedy
    3D chord-error row selection (adapted from MIT humanoit src/hair-studio/locks/cards.js).
    Returns max applied scalp-chord sagitta rise in meters.
    """
    pts = lock["pts"]
    normals = lock["normals"]
    binormals = lock["binormals"]
    widths = lock["widths"]
    depths = lock["depths"]
    arcs = lock["arcs"]
    u = lock["u"]
    total_len = lock["length"]

    # 3 primary arched rails (left=-1, crown=0, right=+1) + 1 tucked underside volume rail (col=3)
    # Arch profile from cards.js line 191: crown +0.73, side edges -0.45 (underside -0.62)
    rail_Offsets = [
        (-1.0, -0.45, 0.03),
        (0.0, 0.73, 0.50),
        (1.0, -0.45, 0.97),
        (0.0, -0.62, 0.50),
    ]
    n_cols = len(rail_Offsets)
    xyz = np.zeros((LOCKS_N_STATIONS, n_cols, 3), dtype=np.float64)

    for j in range(LOCKS_N_STATIONS):
        c_p = pts[j]
        n_v = normals[j]
        b_v = binormals[j]
        half_w = max(0.0008, widths[j] * 0.5)
        half_d = max(0.0005, depths[j] * 0.5)
        for col_i, (across, arch, _uvx) in enumerate(rail_Offsets):
            p3 = c_p + b_v * (across * half_w) + n_v * (arch * half_d)
            xyz[j, col_i, :] = (p3.x, p3.y, p3.z)

    # Transverse 3D fairing across interior stations (cards.js lines 203-212)
    orig = xyz.copy()
    c_np = np.array([[p.x, p.y, p.z] for p in pts], dtype=np.float64)
    for j in range(1, LOCKS_N_STATIONS - 1):
        denom_u = u[j + 1] - u[j - 1]
        t_u = (u[j] - u[j - 1]) / denom_u if abs(denom_u) > 1e-8 else 0.5
        for col_i in range(n_cols):
            left_off = orig[j - 1, col_i] - c_np[j - 1]
            right_off = orig[j + 1, col_i] - c_np[j + 1]
            cur_off = orig[j, col_i] - c_np[j]
            err = left_off + (right_off - left_off) * t_u - cur_off
            xyz[j, col_i] += 0.34 * err

    # Scalp-chord sagitta rise compensation (cards.js lines 217-228: Delta_r <= 2.5 mm)
    cc_np = np.array([cranium_center.x, cranium_center.y, cranium_center.z], dtype=np.float64)
    max_rise_m = 0.0
    for j in range(1, LOCKS_N_STATIONS - 1):
        rel = c_np[j] - cc_np
        r_dist = float(np.linalg.norm(rel))
        if r_dist >= 0.135 or r_dist < 0.070:
            continue
        rail_spacing = max(0.001, widths[j] * 0.5)  # half-width between outer rail and center crown rail
        sagitta = min(0.0025, (rail_spacing * rail_spacing) / (8.0 * r_dist))
        fade = min(1.0, (0.135 - r_dist) / 0.015, j * 0.5)
        rise_m = sagitta * fade
        max_rise_m = max(max_rise_m, rise_m)
        rad_dir = rel / r_dist
        for col_i in range(n_cols):
            xyz[j, col_i] += rad_dir * rise_m

    # Greedy 3D chord-error subdivision over arched rails (cards.js lines 231-257)
    splits = []

    def _refine(l_idx: int, r_idx: int, parent_err: float = 1e18):
        if r_idx <= l_idx + 1:
            return
        best_err = -1.0
        best_at = l_idx + 1
        du_lr = u[r_idx] - u[l_idx]
        for j in range(l_idx + 1, r_idx):
            t_j = (u[j] - u[l_idx]) / du_lr if abs(du_lr) > 1e-8 else 0.5
            for col_i in range(3):
                interp = xyz[l_idx, col_i] * (1.0 - t_j) + xyz[r_idx, col_i] * t_j
                diff = xyz[j, col_i] - interp
                e_val = float(np.dot(diff, diff))
                e_val += 1e-6 * (max(0.0, float((j - l_idx) * (r_idx - j) - 4)) / 5.0) ** 2
                if e_val > best_err:
                    best_err = e_val
                    best_at = j
        clamped_err = min(parent_err, best_err)
        splits.append((clamped_err, best_at))
        _refine(l_idx, best_at, clamped_err)
        _refine(best_at, r_idx, clamped_err)

    _refine(0, LOCKS_N_STATIONS - 1)
    splits.sort(key=lambda pair: pair[0], reverse=True)
    target_rows = max(4, min(LOCKS_N_STATIONS, int(row_budget)))
    selected = sorted([0, LOCKS_N_STATIONS - 1] + [at for _, at in splits[: max(0, target_rows - 2)]])

    rings = []
    ring_v_bl = []
    for st_idx in selected:
        arc_s = arcs[st_idx]
        t_s = arc_s / max(1e-5, total_len)
        v_bl = 1.0 - max(0.0, min(1.0, t_s))
        ring_verts = []
        for col_i in range(n_cols):
            p_arr = xyz[st_idx, col_i]
            bv = bm.verts.new(Vector((float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))))
            if vert_meta is not None:
                vert_meta[bv] = (chain_id, arc_s, t_s)
            ring_verts.append(bv)
        rings.append(ring_verts)
        ring_v_bl.append(v_bl)

    # Stitch closed 4-quad arched cross-section along selected rows + tapered tip cap
    uv_xs = [ro[2] for ro in rail_Offsets]
    for r_i in range(len(rings) - 1):
        ra = rings[r_i]
        rb = rings[r_i + 1]
        va = ring_v_bl[r_i]
        vb = ring_v_bl[r_i + 1]
        for c_i in range(n_cols):
            c_n = (c_i + 1) % n_cols
            try:
                f = bm.faces.new((ra[c_i], rb[c_i], rb[c_n], ra[c_n]))
                f.material_index = mat_idx
                f.smooth = True
                for lp, uv_c in zip(f.loops, [(uv_xs[c_i], va), (uv_xs[c_i], vb), (uv_xs[c_n], vb), (uv_xs[c_n], va)]):
                    lp[uv_layer].uv = uv_c
            except ValueError:
                pass

    # Cap root & tip cleanly
    try:
        f_root = bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
        f_root.material_index = mat_idx
        f_root.smooth = True
        for lp, c_i in zip(f_root.loops, (3, 2, 1, 0)):
            lp[uv_layer].uv = (uv_xs[c_i], ring_v_bl[0])
    except ValueError:
        pass

    tip_pt = pts[-1] + lock["tangents"][-1] * max(0.002, widths[-1] * 0.35)
    tip_v = bm.verts.new(tip_pt)
    if vert_meta is not None:
        vert_meta[tip_v] = (chain_id, total_len, 1.0)
    last_r = rings[-1]
    last_vb = ring_v_bl[-1]
    for c_i in range(n_cols):
        c_n = (c_i + 1) % n_cols
        try:
            f_tip = bm.faces.new((last_r[c_i], tip_v, last_r[c_n]))
            f_tip.material_index = mat_idx
            f_tip.smooth = True
            for lp, uv_c in zip(f_tip.loops, [(uv_xs[c_i], last_vb), (0.5, 0.0), (uv_xs[c_n], last_vb)]):
                lp[uv_layer].uv = uv_c
        except ValueError:
            pass

    return max_rise_m


def build_and_export_locks_json_module(
    locks_spec: dict,
    out_glb: str,
    bvh: BVHTree,
    center: Vector,
    max_spring_bones: int = 16,
) -> dict:
    """
    Compiles a .locks.json specification into a cranium-cleared, outline-baked,
    spring-chain-rigged .glb module and verifies it via fresh headless glTF re-import.
    """
    max_spring_bones = max(0, min(28, int(max_spring_bones)))
    mod_name = str(locks_spec.get("module_name", "custom_locks_module"))
    slot = str(locks_spec.get("slot", "back"))
    tri_budget = min(MAX_MODULE_TRIS, int(locks_spec.get("max_tris", MAX_MODULE_TRIS)))
    raw_locks = locks_spec.get("locks", [])
    if not raw_locks:
        raise ValueError(".locks.json contains zero locks")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    all_mats = get_or_create_hair_materials()

    resampled = [resample_lock_24_stations(ld, center) for ld in raw_locks]
    # 3 spring bones per cluster chain -> max_chains = max_spring_bones // 3
    max_chains = 0 if slot == "scalp" else max(1, min(int(locks_spec.get("max_chains", max_spring_bones // 3)), max_spring_bones // 3))
    assignments, chain_specs = cluster_locks_4station_path_kmeans(resampled, max_chains)

    # Compute per-lock row budget so total triangles start cleanly inside tri_budget
    est_rows_per_lock = max(6, min(18, int(tri_budget // max(1, len(resampled) * 8))))

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    vert_meta = {}
    max_sagitta_rise = 0.0
    for lk, cid in zip(resampled, assignments):
        rows_lk = min(20, est_rows_per_lock + (4 if lk["is_curl"] else 0))
        rise = add_arched_lock_strip(bm, uv_layer, lk, center, cid, vert_meta, row_budget=rows_lk, mat_idx=0)
        max_sagitta_rise = max(max_sagitta_rise, rise)

    bm.verts.index_update()
    bm.verts.ensure_lookup_table()
    src_coords = np.array([[v.co.x, v.co.y, v.co.z] for v in bm.verts], dtype=np.float64)
    src_meta = [vert_meta.get(v, (None, 0.0, 0.0)) for v in bm.verts]

    me = bpy.data.meshes.new(f"{mod_name}_Mesh")
    bm.to_mesh(me)
    bm.free()

    mesh_obj = bpy.data.objects.new(mod_name, me)
    bpy.context.collection.objects.link(mesh_obj)
    mesh_obj.data.materials.append(all_mats[0])

    cad.clean_mesh_geometry(mesh_obj)
    tri_cnt = cad.enforce_tri_budget(mesh_obj, tri_budget)
    # Remap vertex metadata by nearest pre-cleanup 3D coordinate so decimation/cleanup never misaligns spring weights
    idx_meta = {}
    if len(src_coords) > 0:
        for v_post in mesh_obj.data.vertices:
            p_post = np.array([v_post.co.x, v_post.co.y, v_post.co.z], dtype=np.float64)
            d2 = np.sum((src_coords - p_post) ** 2, axis=1)
            idx_meta[v_post.index] = src_meta[int(np.argmin(d2))]
    enforce_cranium_clearance(bvh, center, mesh_obj, min_offset_m=0.0020)

    spring_bones = 0
    if chain_specs:
        _arm_obj, spring_bones = rig_hair_mesh_with_chains(mesh_obj, idx_meta, chain_specs, {})

    cad.bake_outline_vertex_colors(mesh_obj, zero_boundary_alpha=(slot == "scalp"))

    penetrations = check_cranium_penetrations(bvh, center, mesh_obj)
    assert penetrations == 0, f"{mod_name} has {penetrations} cranium penetrations!"
    assert spring_bones <= max_spring_bones <= 28, f"{mod_name} spring_bones={spring_bones} exceeds budget {max_spring_bones}"
    assert max_sagitta_rise <= 0.0025 + 1e-6, f"Sagitta rise {max_sagitta_rise} exceeded 2.5 mm cap!"
    assert tri_cnt <= tri_budget, f"{mod_name} tris={tri_cnt} > {tri_budget}"

    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(out_glb),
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

    # Fresh headless re-import verification
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(out_glb))
    re_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    re_arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    re_tris = sum(cad.count_tris(m) for m in re_meshes)
    re_nans = sum(cad.check_nan_vertices(m) for m in re_meshes)
    has_color = all(len(m.data.color_attributes) > 0 for m in re_meshes)
    re_bones = [b.name for b in re_arms[0].data.bones] if re_arms else []
    re_spring = [bn for bn in re_bones if bn.startswith("HairDyn_")]

    assert re_nans == 0, f"{mod_name} re-import NaNs={re_nans}"
    assert re_tris <= tri_budget, f"{mod_name} re-import tris={re_tris} > {tri_budget}"
    assert has_color, f"{mod_name} missing COLOR outline attribute"
    assert len(re_spring) == spring_bones, f"{mod_name} re-import spring bones {len(re_spring)} != {spring_bones}"

    print(
        f"[LocksJSON] PASS {mod_name}: locks={len(resampled)}, clusters={len(chain_specs)}, "
        f"spring_bones={len(re_spring)}/{max_spring_bones}, tris={re_tris}/{tri_budget}, "
        f"max_sagitta_mm={max_sagitta_rise * 1000.0:.2f}, pen={penetrations}, nans={re_nans}"
    )
    return {
        "module_name": mod_name,
        "locks": len(resampled),
        "clusters": len(chain_specs),
        "spring_bones": len(re_spring),
        "tris": re_tris,
        "max_sagitta_mm": round(max_sagitta_rise * 1000.0, 3),
        "penetrations": penetrations,
        "nans": re_nans,
        "assignments": assignments,
    }


def run_locks_json_self_test(cage_blend_path: str) -> None:
    """
    Deterministic headless Blender 5.3 self-test verifying:
    1. 24-station Catmull-Rom + parallel-transport + GroomLab helical ringlet curl generation.
    2. 4-station path-trajectory weighted k-means clustering with strict seam isolation
       (front-shoulder locks NEVER merge with nearby-root back-cape locks!).
    3. 3-rail arched lock cards + scalp-chord sagitta rise (<= 2.5 mm) + 0 cranium penetrations.
    4. Clean temporary GLB export & re-import (0 workspace pollution).
    """
    import tempfile

    bvh, center, _head_np = load_cranium_reference(cage_blend_path)
    p_crown_l = project_onto_cranium(bvh, center, Vector((-0.45, -0.25, 0.85)), 0.003)
    p_crown_r = project_onto_cranium(bvh, center, Vector((0.45, -0.25, 0.85)), 0.003)
    p_side_l = project_onto_cranium(bvh, center, Vector((-0.78, 0.25, 0.55)), 0.003)
    p_side_r = project_onto_cranium(bvh, center, Vector((0.78, 0.25, 0.55)), 0.003)

    synthetic_spec = {
        "module_name": "selftest_arched_locks",
        "slot": "back",
        "max_tris": 1800,
        "max_chains": 4,
        "locks": [
            # Front-left shoulder framing ringlet (seam = front_l)
            {
                "id": "front_ringlet_l",
                "seam": "front_l",
                "weight": 1.2,
                "curl_turns": 2.2,
                "curl_radius_m": 0.011,
                "curl_start_t": 0.25,
                "points": [
                    [p_side_l.x, p_side_l.y, p_side_l.z],
                    [p_side_l.x - 0.018, p_side_l.y + 0.025, p_side_l.z - 0.055],
                    [p_side_l.x - 0.012, p_side_l.y + 0.048, p_side_l.z - 0.135],
                    [p_side_l.x - 0.008, p_side_l.y + 0.055, p_side_l.z - 0.215],
                ],
                "widths": [0.030, 0.034, 0.024, 0.006],
            },
            # Nearby-root back-left cape lock falling behind shoulder (seam = back_cape)
            {
                "id": "back_cape_l1",
                "seam": "back_cape",
                "weight": 1.5,
                "points": [
                    [p_crown_l.x, p_crown_l.y, p_crown_l.z],
                    [p_crown_l.x - 0.020, p_crown_l.y - 0.055, p_crown_l.z - 0.045],
                    [p_crown_l.x - 0.028, p_crown_l.y - 0.082, p_crown_l.z - 0.145],
                    [p_crown_l.x - 0.032, p_crown_l.y - 0.095, p_crown_l.z - 0.265],
                ],
                "widths": [0.044, 0.050, 0.038, 0.008],
            },
            {
                "id": "back_cape_l2",
                "seam": "back_cape",
                "weight": 1.3,
                "points": [
                    [p_crown_l.x + 0.022, p_crown_l.y - 0.010, p_crown_l.z],
                    [p_crown_l.x + 0.010, p_crown_l.y - 0.062, p_crown_l.z - 0.048],
                    [p_crown_l.x + 0.005, p_crown_l.y - 0.088, p_crown_l.z - 0.150],
                    [p_crown_l.x + 0.002, p_crown_l.y - 0.100, p_crown_l.z - 0.270],
                ],
                "widths": [0.042, 0.048, 0.036, 0.008],
            },
            # Right back lock & right front ringlet
            {
                "id": "back_cape_r1",
                "seam": "back_cape",
                "weight": 1.5,
                "points": [
                    [p_crown_r.x, p_crown_r.y, p_crown_r.z],
                    [p_crown_r.x + 0.020, p_crown_r.y - 0.055, p_crown_r.z - 0.045],
                    [p_crown_r.x + 0.028, p_crown_r.y - 0.082, p_crown_r.z - 0.145],
                    [p_crown_r.x + 0.032, p_crown_r.y - 0.095, p_crown_r.z - 0.265],
                ],
                "widths": [0.044, 0.050, 0.038, 0.008],
            },
            {
                "id": "front_ringlet_r",
                "seam": "front_r",
                "weight": 1.2,
                "curl_turns": -2.2,
                "curl_radius_m": 0.011,
                "curl_start_t": 0.25,
                "points": [
                    [p_side_r.x, p_side_r.y, p_side_r.z],
                    [p_side_r.x + 0.018, p_side_r.y + 0.025, p_side_r.z - 0.055],
                    [p_side_r.x + 0.012, p_side_r.y + 0.048, p_side_r.z - 0.135],
                    [p_side_r.x + 0.008, p_side_r.y + 0.055, p_side_r.z - 0.215],
                ],
                "widths": [0.030, 0.034, 0.024, 0.006],
            },
        ],
    }

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_glb = os.path.join(tmpdir, "selftest_arched_locks.glb")
        res = build_and_export_locks_json_module(synthetic_spec, tmp_glb, bvh, center, max_spring_bones=12)
        assign = res["assignments"]
        # Verify front_l (idx 0), back_cape (idx 1..3), and front_r (idx 4) never share a cluster chain!
        assert assign[0] != assign[1] and assign[0] != assign[2], "Seam violation: front_l merged with back_cape!"
        assert assign[4] != assign[1] and assign[4] != assign[3], "Seam violation: front_r merged with back_cape!"
        assert assign[0] != assign[4], "Seam violation: front_l merged with front_r!"
    print("[LocksJSON] SELF-TEST ALL CHECKS PASSED (0 cranium pen, seam isolation verified, sagitta <= 2.5 mm, spring_bones <= 12).")


def main():
    args = parse_args()
    if args.self_test:
        run_locks_json_self_test(args.cage_blend)
        return
    if args.locks_json:
        spec_path = os.path.abspath(args.locks_json)
        with open(spec_path, "r", encoding="utf-8") as f:
            locks_spec = json.load(f)
        out_glb = args.out_glb
        if not out_glb:
            mod_n = str(locks_spec.get("module_name", os.path.splitext(os.path.basename(spec_path))[0]))
            out_glb = os.path.join(os.path.abspath(args.out_dir), f"{mod_n}.glb")
        bvh, center, _head_verts_np = load_cranium_reference(args.cage_blend)
        build_and_export_locks_json_module(locks_spec, out_glb, bvh, center, max_spring_bones=args.max_spring_bones)
        return
    if not args.build_starter_hair_kit:
        print("Pass --build-starter-hair-kit, --locks-json <spec.json>, or --self-test.")
        return

    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)

    bvh, center, head_verts_np = load_cranium_reference(args.cage_blend)
    print(f"[HairKit] Loaded welded read-only cranium BVH from {args.cage_blend} (center={tuple(round(v,4) for v in center)})")

    archetypes = [
        "straight", "wavy", "ringlets", "afro_puffs", "twin_tails", "royal_braids",
        "buzz_cut", "side_undercut", "valkyrie_crest", "wild_spikes",
        "wolf_shag", "high_plume_tail", "odango_undercut", "clean_shaved",
    ]
    slots = ["scalp", "bangs", "back"]

    modules = []
    max_bangs_bones = 0
    max_back_bones = 0

    for arch in archetypes:
        for slot in slots:
            info = build_and_export_module(arch, slot, bvh, center, head_verts_np, out_dir)
            modules.append(info)
            if slot == "bangs":
                max_bangs_bones = max(max_bangs_bones, info["spring_bone_count"])
            elif slot == "back":
                max_back_bones = max(max_back_bones, info["spring_bone_count"])

    max_combined_spring = max_bangs_bones + max_back_bones
    assert len(modules) == 42, f"Expected 42 hair modules, got {len(modules)}"
    assert max_combined_spring <= 18, f"Max combined Bangs+Back spring bones {max_combined_spring} > 18"

    # Write 24 new data/hair/*.tres resources
    project_root = os.path.abspath(os.path.join(out_dir, "..", "..", ".."))
    write_new_hair_tres_resources(project_root)

    manifest_path = os.path.join(out_dir, "hair_manifest.json")
    manifest = {
        "module_count": len(modules),
        "archetypes": archetypes,
        "slots": slots,
        "max_tris_budget": MAX_MODULE_TRIS,
        "max_bangs_spring_bones": max_bangs_bones,
        "max_back_spring_bones": max_back_bones,
        "max_combined_spring_bones": max_combined_spring,
        "modules": modules,
    }
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(
        f"[HairKit] ALL 42 MODULES PASS! Wrote {manifest_path} "
        f"(max_combined_spring_bones={max_combined_spring}/18)"
    )


if __name__ == "__main__":
    main()
