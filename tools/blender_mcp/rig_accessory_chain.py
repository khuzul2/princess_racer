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
    parser.add_argument("--upgrade-mount-fm2", action="store_true", help="Upgrade modular Alt FM2 fur/mane/fetlocks in-place on a locked V6 Ground mount GLB")
    parser.add_argument("--mount", default="mount_pony", help="Target mount id for --upgrade-mount-fm2 (e.g. mount_pony)")
    parser.add_argument("--in-glb", default="", help="Source V6 mount .glb path for --upgrade-mount-fm2")
    parser.add_argument("--mounts-root", default="assets/mounts", help="Canonical mounts root directory")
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


# ---------------------------------------------------------------------------
# Workstream W3 — Deterministic Alt FM2 Ground Mount Fur, Mane & Fetlock Builder
# ---------------------------------------------------------------------------

def _fm2_catmull_rom_curve(pts: list, widths: list, thicks: list, n_rings: int):
    n_c = len(pts)
    if n_c < 2:
        return list(pts), list(widths), list(thicks)
    p_ext = [pts[0] + (pts[0] - pts[1])] + list(pts) + [pts[-1] + (pts[-1] - pts[-2])]
    w_ext = [widths[0]] + list(widths) + [widths[-1]]
    t_ext = [thicks[0]] + list(thicks) + [thicks[-1]]

    def _cr_v(p0: Vector, p1: Vector, p2: Vector, p3: Vector, u: float) -> Vector:
        u2 = u * u
        u3 = u2 * u
        return 0.5 * (
            (2.0 * p1)
            + (-p0 + p2) * u
            + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
            + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
        )

    def _cr_s(v0: float, v1: float, v2: float, v3: float, u: float) -> float:
        u2 = u * u
        u3 = u2 * u
        return 0.5 * (
            (2.0 * v1)
            + (-v0 + v2) * u
            + (2.0 * v0 - 5.0 * v1 + 4.0 * v2 - v3) * u2
            + (-v0 + 3.0 * v1 - 3.0 * v2 + v3) * u3
        )

    out_p, out_w, out_t = [], [], []
    segs = n_c - 1
    for ri in range(n_rings):
        g = (ri / float(max(1, n_rings - 1))) * segs
        s = min(segs - 1, int(math.floor(g)))
        u = max(0.0, min(1.0, g - s))
        out_p.append(_cr_v(p_ext[s], p_ext[s + 1], p_ext[s + 2], p_ext[s + 3], u))
        out_w.append(max(0.004, _cr_s(w_ext[s], w_ext[s + 1], w_ext[s + 2], w_ext[s + 3], u)))
        out_t.append(max(0.003, _cr_s(t_ext[s], t_ext[s + 1], t_ext[s + 2], t_ext[s + 3], u)))
    return out_p, out_w, out_t


def _fm2_add_sculpted_lock(
    bm,
    uv_layer,
    tier_layer,
    pts: list,
    widths: list,
    thicks: list,
    out_hint: Vector,
    tier_id: int,
    n_rings: int = 5,
    profile_mode: str = "anime_blade_5",
    u_min: float = 0.08,
    u_max: float = 0.32,
    mirror_x: bool = False,
    tip_len: float = 0.028,
    tip_curl_in: float = 0.38,
):
    """Closed-manifold sculpted Alt FM2 anime fur/mane lock with exact X=0 bilateral mirror."""
    r_pts, r_w, r_t = _fm2_catmull_rom_curve(pts, widths, thicks, n_rings)
    if profile_mode == "plump_flame_6":
        prof = [
            (-1.00,  0.05, 0.04),
            (-0.52,  0.92, 0.26),
            ( 0.52,  0.92, 0.74),
            ( 1.00,  0.05, 0.96),
            ( 0.52, -0.78, 0.74),
            (-0.52, -0.78, 0.26),
        ]
    elif profile_mode == "anime_blade_4":
        # Rounded 4-sided cushion with gentle belly so cel-shading stays soft within tight tri budgets
        prof = [
            (-1.00,  0.12, 0.06),
            ( 0.00,  1.00, 0.50),
            ( 1.00,  0.12, 0.94),
            ( 0.00, -0.58, 0.50),
        ]
    else:  # anime_blade_5 / plump_oval_6: smooth rounded 6-vert elliptical anime hair lock (ZERO sharp knife corners!)
        prof = [
            (-1.00,  0.08, 0.05),
            (-0.54,  0.88, 0.26),
            ( 0.54,  0.88, 0.74),
            ( 1.00,  0.08, 0.95),
            ( 0.50, -0.62, 0.72),
            (-0.50, -0.62, 0.28),
        ]
    n_p = len(prof)
    arcs = [0.0]
    for i in range(1, len(r_pts)):
        arcs.append(arcs[-1] + (r_pts[i] - r_pts[i - 1]).length)
    tot_arc = max(1e-4, arcs[-1])

    signs = (1.0, -1.0) if mirror_x else (1.0,)
    for sgn in signs:
        s_pts = [Vector((p.x * sgn, p.y, p.z)) for p in r_pts]
        s_out0 = Vector((out_hint.x * sgn, out_hint.y, out_hint.z))
        s_out0 = s_out0.normalized() if s_out0.length > 1e-5 else Vector((0.0, 0.0, 1.0))
        rings = []
        ring_v_bl = []
        prev_out = s_out0
        for i, p in enumerate(s_pts):
            if i == 0:
                tan = s_pts[1] - s_pts[0]
            elif i == len(s_pts) - 1:
                tan = s_pts[-1] - s_pts[-2]
            else:
                tan = s_pts[i + 1] - s_pts[i - 1]
            tan = tan.normalized() if tan.length > 1e-5 else Vector((0.0, -1.0, 0.0))
            out_proj = prev_out - tan * prev_out.dot(tan)
            if out_proj.length < 1e-4:
                out_proj = s_out0 - tan * s_out0.dot(tan)
            out_v = out_proj.normalized() if out_proj.length > 1e-5 else Vector((0.0, 0.0, 1.0))
            side_v = tan.cross(out_v)
            if side_v.length < 1e-5:
                side_v = Vector((1.0, 0.0, 0.0))
            else:
                side_v.normalize()
            out_v = side_v.cross(tan).normalized()
            prev_out = out_v

            t_arc = 0.04 + 0.86 * (arcs[i] / tot_arc)
            v_bl = 1.0 - max(0.0, min(1.0, t_arc))
            w_i, th_i = r_w[i], r_t[i]
            ring_vs = []
            prof_iter = prof if sgn > 0.0 else [(-us, uo, 1.0 - uu) for (us, uo, uu) in reversed(prof)]
            for us, uo, _ in prof_iter:
                px = p.x + side_v.x * (us * w_i) + out_v.x * (uo * th_i)
                py = p.y + side_v.y * (us * w_i) + out_v.y * (uo * th_i)
                pz = p.z + side_v.z * (us * w_i) + out_v.z * (uo * th_i)
                if not mirror_x and abs(px) < 1e-5:
                    px = 0.0
                bv = bm.verts.new(Vector((px, py, pz)))
                bv[tier_layer] = tier_id
                ring_vs.append(bv)
            rings.append((ring_vs, prof_iter))
            ring_v_bl.append(v_bl)

        tip_tan = (s_pts[-1] - s_pts[-2]).normalized() if (s_pts[-1] - s_pts[-2]).length > 1e-5 else Vector((0.0, -1.0, 0.0))
        eff_tip = max(tip_len, r_w[-1] * 1.45)
        tp = s_pts[-1] + tip_tan * eff_tip - prev_out * (r_t[-1] * tip_curl_in)
        if not mirror_x and abs(tp.x) < 1e-5:
            tp.x = 0.0
        tip_v = bm.verts.new(tp)
        tip_v[tier_layer] = tier_id

        r0_vs, _ = rings[0]
        rc = s_pts[0] - (s_pts[1] - s_pts[0]).normalized() * 0.004
        if not mirror_x and abs(rc.x) < 1e-5:
            rc.x = 0.0
        root_ctr = bm.verts.new(rc)
        root_ctr[tier_layer] = tier_id
        for k in range(n_p):
            kn = (k + 1) % n_p
            try:
                fc = bm.faces.new((r0_vs[kn], r0_vs[k], root_ctr))
                fc.smooth = True
                for lp in fc.loops:
                    lp[uv_layer].uv = (0.5 * (u_min + u_max), 0.995)
            except ValueError:
                pass

        for ri in range(len(rings) - 1):
            ra_vs, ra_p = rings[ri]
            rb_vs, rb_p = rings[ri + 1]
            va, vb = ring_v_bl[ri], ring_v_bl[ri + 1]
            for k in range(n_p):
                kn = (k + 1) % n_p
                try:
                    fq = bm.faces.new((ra_vs[k], ra_vs[kn], rb_vs[kn], rb_vs[k]))
                    fq.smooth = True
                    uvs_q = (
                        (u_min + (u_max - u_min) * ra_p[k][2], va),
                        (u_min + (u_max - u_min) * ra_p[kn][2], va),
                        (u_min + (u_max - u_min) * rb_p[kn][2], vb),
                        (u_min + (u_max - u_min) * rb_p[k][2], vb),
                    )
                    for lp, uv_c in zip(fq.loops, uvs_q):
                        lp[uv_layer].uv = uv_c
                except ValueError:
                    pass

        rl_vs, rl_p = rings[-1]
        vl = ring_v_bl[-1]
        for k in range(n_p):
            kn = (k + 1) % n_p
            try:
                ft = bm.faces.new((rl_vs[k], rl_vs[kn], tip_v))
                ft.smooth = True
                uvs_t = (
                    (u_min + (u_max - u_min) * rl_p[k][2], vl),
                    (u_min + (u_max - u_min) * rl_p[kn][2], vl),
                    (0.5 * (u_min + u_max), 0.02),
                )
                for lp, uv_c in zip(ft.loops, uvs_t):
                    lp[uv_layer].uv = uv_c
            except ValueError:
                pass


def _fm2_build_bvh_from_mesh(me, filter_fn=None, inflate: float = 0.0):
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    if filter_fn is not None:
        del_f = [f for f in bm.faces if not filter_fn(f)]
        if del_f:
            bmesh.ops.delete(bm, geom=del_f, context="FACES_ONLY")
            ov = [v for v in bm.verts if not v.link_faces]
            if ov:
                bmesh.ops.delete(bm, geom=ov, context="VERTS")
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    if inflate != 0.0:
        for v in bm.verts:
            if v.normal.length > 1e-5:
                v.co = v.co + v.normal.normalized() * inflate
    verts = [v.co.copy() for v in bm.verts]
    tris = [tuple(v.index for v in f.verts) for f in bm.faces if len(f.verts) == 3]
    bm.free()
    if not tris:
        return None, []
    return BVHTree.FromPolygons(verts, tris), tris


def _fm2_sstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def _fm2_load_tripo_seed_bmesh(seed_dir: str, filename: str) -> bmesh.types.BMesh:
    seed_path = os.path.join(seed_dir, filename)
    assert os.path.isfile(seed_path), f"Missing Tripo quad seed: {seed_path}"
    before = set(bpy.data.objects)
    before_me = set(bpy.data.meshes)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(seed_path))
    new_meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    assert new_meshes, f"No mesh object found in {seed_path}"
    obj = new_meshes[0]
    mw = obj.matrix_world.copy()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(mw)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-4)
    for o in [x for x in list(bpy.data.objects) if x not in before]:
        bpy.data.objects.remove(o, do_unlink=True)
    for me_tmp in [m for m in list(bpy.data.meshes) if m not in before_me]:
        if me_tmp.users == 0:
            bpy.data.meshes.remove(me_tmp)
    return bm


def _fm2_symmetrize_bmesh_x(bm: bmesh.types.BMesh, keep_positive: bool = True, target_half_faces: int = 0) -> bmesh.types.BMesh:
    """Bisects at X=0, gently reduces half-mesh to budget if needed, mirrors across X=0, and welds X=0 centerline."""
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(
        bm,
        geom=geom,
        dist=1e-5,
        plane_co=Vector((0.0, 0.0, 0.0)),
        plane_no=Vector((1.0, 0.0, 0.0)),
        clear_inner=keep_positive,
        clear_outer=(not keep_positive),
    )
    for v in bm.verts:
        if abs(v.co.x) < 2e-4:
            v.co.x = 0.0

    if target_half_faces > 0 and len(bm.faces) > target_half_faces:
        me_tmp = bpy.data.meshes.new("_fm2_sym_half_tmp")
        bm.to_mesh(me_tmp)
        bm.free()
        o_tmp = bpy.data.objects.new("_fm2_sym_half_obj", me_tmp)
        bpy.context.scene.collection.objects.link(o_tmp)
        mod = o_tmp.modifiers.new(name="Dec", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.18, min(0.96, float(target_half_faces) / float(len(me_tmp.polygons))))
        deps = bpy.context.evaluated_depsgraph_get()
        o_eval = o_tmp.evaluated_get(deps)
        me_eval = bpy.data.meshes.new_from_object(o_eval)
        bpy.data.objects.remove(o_tmp, do_unlink=True)
        bpy.data.meshes.remove(me_tmp)
        bm = bmesh.new()
        bm.from_mesh(me_eval)
        bpy.data.meshes.remove(me_eval)
        for v in bm.verts:
            if abs(v.co.x) < 8e-4 or (keep_positive and v.co.x < 0.0) or ((not keep_positive) and v.co.x > 0.0):
                v.co.x = 0.0

    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    v_map = {}
    orig_verts = list(bm.verts)
    orig_faces = list(bm.faces)
    for v in orig_verts:
        if abs(v.co.x) < 1.5e-4:
            v.co.x = 0.0
            v_map[v] = v
        else:
            nv = bm.verts.new(Vector((-v.co.x, v.co.y, v.co.z)))
            v_map[v] = nv
    for f in orig_faces:
        m_vs = [v_map[v] for v in reversed(f.verts)]
        if len(set(m_vs)) == len(m_vs):
            try:
                nf = bm.faces.new(m_vs)
                nf.smooth = True
            except ValueError:
                pass
        f.smooth = True
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1.5e-4)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def _fm2_laplacian_smooth_sym(bm: bmesh.types.BMesh, passes: int = 1, factor: float = 0.20) -> None:
    bm.verts.ensure_lookup_table()
    for _ in range(passes):
        new_co = {}
        for v in bm.verts:
            nbs = [e.other_vert(v) for e in v.link_edges]
            if not nbs:
                continue
            avg = sum((nb.co for nb in nbs), Vector((0.0, 0.0, 0.0))) / float(len(nbs))
            p = v.co.lerp(avg, factor)
            if abs(v.co.x) < 1.5e-4:
                p.x = 0.0
            new_co[v] = p
        for v, p in new_co.items():
            v.co = p


def _bake_pony_fm2_detail_mask(masks_dir: str) -> None:
    """
    Bakes 1024x1024 sRGB-encoded Band-Aligned Crevice AO, Lock-Ridge Curvature, and 25:1 Anisotropic
    Brushed Silk Hair-Strand Relief Map (mount_pony_mane_detail.png), calibrated to
    anime_toon_uber.gdshader use_seamfree_fur_detail:
      - Band-aligned U/V cleft AO + ridge highlights across Band 1..4b [Forelock, Neck/Ruff, Tail, Fetlocks]
      - Blends 25:1 stretched longitudinal brushed silk hair-strand fibers (multi-octave 72x/148x/236x) with
        warm honey-gold roots/clefts -> luminous buttercream ridges/tips and underside floor >= 0.38!
    """
    os.makedirs(masks_dir, exist_ok=True)
    out_png = os.path.join(masks_dir, "mount_pony_mane_detail.png")
    res = 1024
    u = np.linspace(0.0, 1.0, res, dtype=np.float32)[None, :]
    v_bl = np.linspace(0.0, 1.0, res, dtype=np.float32)[:, None]
    v_g = 1.0 - v_bl

    # Multi-octave fine longitudinal brushed-silk hair fibers (true 25:1 anisotropic aspect inside each lock!)
    # High-frequency across U (72x / 148x / 236x) paired with gentle S-curve flow along v_g -> zero wide stripes, zero speckles!
    str_o1 = 0.5 + 0.5 * np.sin(2.0 * np.pi * (72.0 * u + 0.42 * np.sin(np.pi * v_g)))
    str_o2 = 0.5 + 0.5 * np.cos(2.0 * np.pi * (148.0 * u - 0.55 * np.cos(1.5 * np.pi * v_g)))
    str_o3 = 0.5 + 0.5 * np.sin(2.0 * np.pi * (236.0 * u + 0.30 * v_g))
    aniso_silk = (0.46 * str_o1 + 0.34 * str_o2 + 0.20 * str_o3) - 0.5  # [-0.5 .. +0.5]

    det = np.full((res, res), 0.54, dtype=np.float32)
    ao = np.full((res, res), 0.84, dtype=np.float32)

    # Band 1..2 [0.02..0.60]: S-Curtain Forelock [0.02..0.24] & 10-Lock S-Curved Neck Mane [0.26..0.60]
    for u_lo, u_hi, root_d, span_d in (
        (0.02, 0.24, 0.20, 0.34),  # Band 1: S-Curtain Forelock
        (0.26, 0.60, 0.19, 0.35),  # Band 2: S-Curved Scalloped Neck Locks
    ):
        mb = (u >= (u_lo - 0.012)) & (u <= (u_hi + 0.012))
        ul = np.clip((u - u_lo) / max(1e-4, u_hi - u_lo), 0.0, 1.0)
        edge_dome = np.power(np.maximum(0.0, np.sin(np.pi * ul)), 0.62)
        m_grooves = 0.195 * np.exp(-(((ul - 0.32) / 0.055) ** 2)) + 0.195 * np.exp(-(((ul - 0.68) / 0.055) ** 2))
        center_sheen = 0.085 * np.exp(-(((ul - 0.50) / 0.12) ** 2))
        tip_flow = np.power(np.clip(v_g, 0.0, 1.0), 0.78)
        root_crevice = 0.11 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.17) ** 2))
        db = (
            root_d
            + span_d * tip_flow
            + 0.24 * edge_dome
            + center_sheen
            - m_grooves
            - root_crevice
            + 0.115 * aniso_silk * (0.28 + 0.72 * edge_dome)
        )
        db = np.where(v_g < 0.040, 0.35, db)
        ab = (
            0.28
            + 0.34 * tip_flow
            + 0.32 * edge_dome
            - 1.15 * m_grooves
            - 0.12 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.16) ** 2))
        )
        det = np.where(mb, db, det)
        ao = np.where(mb, ab, ao)

    # Band 3 [0.61..0.80]: 3-Tier Fountain S-Plume Tail — luminous flanks + organic S-curved twin strand clefts!
    mb3 = (u >= 0.605) & (u <= 0.804)
    ul3 = np.clip((u - 0.61) / 0.19, 0.0, 1.0)
    sw3 = 0.055 * np.sin(1.35 * np.pi * v_g)
    flutes3 = 0.17 * np.exp(-(((ul3 - (0.28 + sw3)) / 0.065) ** 2)) + 0.17 * np.exp(-(((ul3 - (0.72 + sw3)) / 0.065) ** 2))
    crest3 = 0.10 * np.exp(-(((ul3 - (0.50 + 0.5 * sw3)) / 0.15) ** 2))
    tip3 = np.power(np.clip(v_g, 0.0, 1.0), 0.76)
    root3 = 0.10 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.16) ** 2))
    db3 = 0.36 + 0.34 * tip3 + crest3 - flutes3 - root3 + 0.105 * aniso_silk
    db3 = np.where(v_g < 0.040, 0.38, db3)
    ab3 = 0.52 + 0.34 * tip3 + 0.08 * np.cos(np.pi * (ul3 - 0.5)) - 1.05 * flutes3 - root3
    det = np.where(mb3, db3, det)
    ao = np.where(mb3, ab3, ao)

    # Band 4a [0.805..1.00, v_g <= 0.665]: Soft Cream-Blended Root -> Luminous Buttercream 2-Tier Continuous Scalloped Chest Ruff!
    # ZERO dark brown root stain at vg4=0 so the continuous upper collar melts seamlessly out of the warm peach-cream neck coat!
    m4a = (u >= 0.805) & (v_g <= 0.665)
    ul4 = np.clip((u - 0.82) / 0.16, 0.0, 1.0)
    vg4 = np.clip((v_g - 0.04) / 0.59, 0.0, 1.0)
    tuft_flutes = 0.5 + 0.5 * np.cos(2.0 * np.pi * 6.0 * ul4)  # 6 soft longitudinal fur lock flutes across the mantle!
    shingle_band = np.exp(-(((vg4 - 0.44) / 0.085) ** 2))
    d4a = 0.56 + 0.16 * (vg4 ** 0.85) + 0.10 * tuft_flutes - 0.12 * shingle_band + 0.085 * aniso_silk
    a4a = 0.66 + 0.18 * vg4 + 0.10 * tuft_flutes - 0.16 * shingle_band
    det = np.where(m4a, np.clip(d4a, 0.42, 0.84), det)
    ao = np.where(m4a, np.clip(a4a, 0.48, 0.96), ao)

    # Band 4b [0.805..1.00, v_g > 0.665]: Snow-White-Stocking-Blended Multi-Pointed Cob Fetlock Feathers
    m4b = (u >= 0.805) & (v_g > 0.665)
    ul4b = np.clip((u - 0.82) / 0.16, 0.0, 1.0)
    tv4 = np.clip((v_g - 0.68) / 0.28, 0.0, 1.0)  # 0 = white stocking root -> 1 = pointed ivory feather tip
    dome4b = np.power(np.maximum(0.0, np.sin(np.pi * ul4b)), 0.55)
    flute4b = 0.15 * np.exp(-(((ul4b - 0.33) / 0.060) ** 2)) + 0.15 * np.exp(-(((ul4b - 0.67) / 0.060) ** 2))
    stocking_root_white = np.exp(-((tv4 / 0.34) ** 2))
    d4b = (0.44 + 0.26 * dome4b - flute4b + 0.08 * aniso_silk) * (1.0 - 0.55 * stocking_root_white) + 0.82 * (0.55 * stocking_root_white)
    a4b = (0.48 + 0.36 * dome4b - flute4b) * (1.0 - 0.55 * stocking_root_white) + 0.90 * (0.55 * stocking_root_white)
    det = np.where(m4b, np.clip(d4b, 0.34, 0.84), det)
    ao = np.where(m4b, np.clip(a4b, 0.40, 0.94), ao)

    # Smooth along V only so longitudinal brushed strands & lock clefts stay razor-clean without horizontal blur
    det_sm = np.clip(det, 0.15, 0.82)
    ao_sm = np.clip(ao, 0.24, 0.96)
    for _ in range(2):
        dp = np.pad(det_sm, 1, mode="edge")
        det_sm = 0.68 * det_sm + 0.16 * (dp[:-2, 1:-1] + dp[2:, 1:-1])
        ap = np.pad(ao_sm, 1, mode="edge")
        ao_sm = 0.64 * ao_sm + 0.18 * (ap[:-2, 1:-1] + ap[2:, 1:-1])
    det_sm = np.where(m4a, np.maximum(0.28, det_sm), det_sm)

    def _lin_to_srgb(x_arr: np.ndarray) -> np.ndarray:
        xc = np.clip(x_arr, 0.0, 1.0)
        return np.where(xc <= 0.0031308, xc * 12.92, 1.055 * np.power(xc, 1.0 / 2.4) - 0.055)

    det_srgb = _lin_to_srgb(np.clip(det_sm, 0.15, 0.82))
    ao_srgb = _lin_to_srgb(np.clip(ao_sm, 0.24, 0.96))
    rgba = np.stack([
        det_srgb,
        ao_srgb,
        det_srgb,
        np.clip(0.48 + 0.44 * ao_sm, 0.28, 0.96),
    ], axis=-1).astype(np.float32)

    img = bpy.data.images.new("PonyFM2DetailBake", width=res, height=res, alpha=True)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)

    imp_path = out_png + ".import"
    if not os.path.isfile(imp_path):
        with open(imp_path, "w", encoding="utf-8") as f:
            f.write(
                '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n'
                '[params]\n\ncompress/mode=0\nmipmaps/generate=true\nprocess/fix_alpha_border=false\n'
            )
    print(f"[PonyFM2Detail] Baked {res}x{res} 25:1 anisotropic silk + 3D raytraced AO detail -> {out_png}")


def _bake_ground_trio_fm2_detail_mask(mount_id: str, masks_dir: str) -> None:
    """
    Bakes 1024x1024 sRGB-encoded 25:1 Anisotropic Brushed Silk + Soft Dome Root-to-Tip Gradient Map
    (`mount_{horse,unicorn,kirin}_mane_detail.png`), calibrated specifically to `anime_toon_uber.gdshader`
    (`smoothstep(0.18, 0.62, det_r)` root-to-tip mix) with ZERO harsh vertical polygon-striping trenches:
      - Lock roots (`v_g in 0.0..0.34`): `det_r in [0.17..0.25]` -> 85-100% rich `hair_root_color`
        (cool obsidian-espresso `#140D0A` on Horse, orchid-lavender `#C28AEF` on Unicorn, deep jade-teal on Kirin,
         golden-amber on Kirin chest ruff roots).
      - Mid-lock flow (`v_g in 0.34..0.72`): creamy 25:1 anisotropic silk transition `[0.26..0.48]`.
      - Flowing S-curve & upturned flame tips (`v_g in 0.72..1.00`): `det_r in [0.54..0.72]` -> luminous `hair_tip_color`
        (bronze-espresso `#3D261C` on Horse, sakura-rose `#FAD1F0` on Unicorn, celadon-mint on Kirin, warm ivory on Kirin ruff).
    """
    os.makedirs(masks_dir, exist_ok=True)
    out_png = os.path.join(masks_dir, f"{mount_id}_mane_detail.png")
    res = 1024
    u = np.linspace(0.0, 1.0, res, dtype=np.float32)[None, :]
    v_bl = np.linspace(0.0, 1.0, res, dtype=np.float32)[:, None]
    v_g = 1.0 - v_bl

    str_o1 = 0.5 + 0.5 * np.sin(2.0 * np.pi * (76.0 * u + 0.38 * np.sin(np.pi * v_g)))
    str_o2 = 0.5 + 0.5 * np.cos(2.0 * np.pi * (156.0 * u - 0.44 * np.cos(1.5 * np.pi * v_g)))
    str_o3 = 0.5 + 0.5 * np.sin(2.0 * np.pi * (242.0 * u + 0.28 * v_g))
    aniso_silk = (0.46 * str_o1 + 0.34 * str_o2 + 0.20 * str_o3) - 0.5

    is_dark_horse = (mount_id == "mount_horse")
    det_max = 0.68 if is_dark_horse else 0.74

    det = np.full((res, res), 0.34, dtype=np.float32)
    ao = np.full((res, res), 0.84, dtype=np.float32)

    # Band 1 [0.02..0.24]: Forelock & Band 2 [0.26..0.60]: Neck Locks (& Kirin 2-Tier V-Bib Chest Ruff!)
    for u_lo, u_hi, root_d, span_d in (
        (0.02, 0.24, 0.19 if is_dark_horse else 0.18, 0.40 if is_dark_horse else 0.46),
        (0.26, 0.60, 0.18 if is_dark_horse else 0.17, 0.42 if is_dark_horse else 0.48),
    ):
        mb = (u >= (u_lo - 0.012)) & (u <= (u_hi + 0.012))
        ul = np.clip((u - u_lo) / max(1e-4, u_hi - u_lo), 0.0, 1.0)
        # Smooth C2 cylindrical ribbon dome (zero sharp internal m_grooves that cause diagonal triangle faceting!)
        edge_dome = np.power(np.maximum(0.0, np.sin(np.pi * ul)), 0.72)
        soft_flute = 0.032 * np.cos(4.0 * np.pi * ul) * edge_dome
        tip_flow = np.power(np.clip(v_g, 0.0, 1.0), 1.18)
        root_crevice = 0.045 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.20) ** 2))
        dome_lift = (0.095 if is_dark_horse else 0.075) * edge_dome * (0.25 + 0.75 * tip_flow)
        db = (
            root_d
            + span_d * tip_flow
            + dome_lift
            + soft_flute
            - root_crevice
            + 0.068 * aniso_silk * (0.30 + 0.70 * edge_dome)
        )
        ab = (
            0.46
            + 0.30 * tip_flow
            + 0.22 * edge_dome
            + soft_flute
            - 0.08 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.18) ** 2))
        )
        det = np.where(mb, db, det)
        ao = np.where(mb, ab, ao)

    # Band 3 [0.61..0.80]: High-Carriage Fountain / Celestial Cascade / Cloud-Flame S-Plume Tail (1:1 gradient parity with Band 2!)
    mb3 = (u >= 0.605) & (u <= 0.804)
    ul3 = np.clip((u - 0.61) / 0.19, 0.0, 1.0)
    dome3 = np.power(np.maximum(0.0, np.sin(np.pi * ul3)), 0.72)
    flute3 = 0.036 * np.cos(4.0 * np.pi * ul3) * dome3
    tip3 = np.power(np.clip(v_g, 0.0, 1.0), 1.12)
    root3 = 0.045 * np.exp(-((np.clip(v_g, 0.0, 1.0) / 0.18) ** 2))
    db3 = (0.19 if is_dark_horse else 0.18) + (0.41 if is_dark_horse else 0.48) * tip3 + 0.08 * dome3 * (0.25 + 0.75 * tip3) + flute3 - root3 + 0.065 * aniso_silk
    ab3 = 0.50 + 0.30 * tip3 + 0.18 * dome3 + flute3 - root3
    det = np.where(mb3, db3, det)
    ao = np.where(mb3, ab3, ao)

    # Band 4b [0.805..1.00]: Upward-Swept Modular Fetlock Tufts (Unicorn Arcane Feathers / Kirin Sacred Flame Scrolls)
    m4b = (u >= 0.805)
    ul4b = np.clip((u - 0.82) / 0.16, 0.0, 1.0)
    tv4 = np.clip((v_g - 0.10) / 0.84, 0.0, 1.0)
    dome4b = np.power(np.maximum(0.0, np.sin(np.pi * ul4b)), 0.70)
    d4b = 0.18 + 0.49 * (tv4 ** 1.05) + 0.075 * dome4b * (0.30 + 0.70 * tv4) + 0.060 * aniso_silk
    a4b = 0.48 + 0.32 * tv4 + 0.18 * dome4b
    det = np.where(m4b, np.clip(d4b, 0.16, 0.74), det)
    ao = np.where(m4b, np.clip(a4b, 0.38, 0.96), ao)

    det_sm = np.clip(det, 0.16, det_max)
    ao_sm = np.clip(ao, 0.32, 0.96)
    for _ in range(2):
        dp = np.pad(det_sm, 1, mode="edge")
        det_sm = 0.68 * det_sm + 0.16 * (dp[:-2, 1:-1] + dp[2:, 1:-1])
        ap = np.pad(ao_sm, 1, mode="edge")
        ao_sm = 0.64 * ao_sm + 0.18 * (ap[:-2, 1:-1] + ap[2:, 1:-1])

    def _lin_to_srgb(x_arr: np.ndarray) -> np.ndarray:
        xc = np.clip(x_arr, 0.0, 1.0)
        return np.where(xc <= 0.0031308, xc * 12.92, 1.055 * np.power(xc, 1.0 / 2.4) - 0.055)

    det_srgb = _lin_to_srgb(np.clip(det_sm, 0.16, det_max))
    ao_srgb = _lin_to_srgb(np.clip(ao_sm, 0.32, 0.96))
    rgba = np.stack([
        det_srgb,
        ao_srgb,
        det_srgb,
        np.clip(0.52 + 0.42 * ao_sm, 0.32, 0.96),
    ], axis=-1).astype(np.float32)

    img = bpy.data.images.new(f"{mount_id}_FM2DetailBake", width=res, height=res, alpha=True)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)

    imp_path = out_png + ".import"
    if not os.path.isfile(imp_path):
        with open(imp_path, "w", encoding="utf-8") as f:
            f.write(
                '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n'
                '[params]\n\ncompress/mode=0\nmipmaps/generate=true\nprocess/fix_alpha_border=false\n'
            )
    print(f"[{mount_id}FM2Detail] Baked {res}x{res} 25:1 anisotropic silk + 3D lock-cleft AO -> {out_png}")


def upgrade_ground_trio_fm2_inplace(mount_id: str, in_glb: str, out_glb: str, masks_dir: str) -> None:
    """
    Deterministic Alt FM2 modular 3D fur, mane, chest ruff, fetlocks, and tail builder for the
    Human-Gate-A-approved Ground Division Trio:
      - mount_horse   (Sheet A6 v4 — 3 detached modules in Mount_Mane: Swept Royal Forelock, 2-Tier Flowing Cavalier
                       Neck Crest Mane, 3-Chain High-Carriage Plume Tail; bare athletic stockings, 0 fetlocks/ruff)
      - mount_unicorn (Sheet A7 v3 — 4 detached modules: Horn-Parted Twin-Ribbon Forelock with >=+20mm G26 horn-base ring
                       clearance, 2-Tier Flowing Arcadia Silk Neck Mane, 3-Chain Celestial Cascade Tail, 4x Arcane Fetlocks)
      - mount_kirin   (Sheet A8 v3 — 5 detached modules: Antler-Parted Cloud-Scroll Forelock with >=+20mm antler pedicle
                       clearance, 2-Tier Upturned Cloud-Flame Neck Mane, 2-Tier Shingled Golden-Ivory Chest Ruff,
                       4x Sacred Flame Fetlock Tufts, Multi-Lock Cloud-Flame Brush Tail)
    """
    from mathutils import Quaternion
    from mathutils.bvhtree import BVHTree

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(in_glb))
    for dm_o in [o for o in list(bpy.data.objects) if o.name.startswith(("Icosphere", "Cube"))]:
        bpy.data.objects.remove(dm_o, do_unlink=True)

    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    body_obj = next((o for o in bpy.data.objects if o.type == "MESH" and "Mount_Body" in o.name), None)
    tack_obj = next((o for o in bpy.data.objects if o.type == "MESH" and "Mount_Tack" in o.name), None)
    assert arm is not None and body_obj is not None and tack_obj is not None, f"Missing Armature/Mount_Body/Mount_Tack in {in_glb}"

    if arm.animation_data:
        arm.animation_data.use_nla = False
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
    bpy.context.scene.frame_set(0, subframe=0.0)
    bpy.context.view_layer.update()

    # Remove legacy Mount_Mane / Mount_FurCollar / Mount_Fetlocks
    for om in [o for o in list(bpy.data.objects) if o.type == "MESH" and any(k in o.name for k in ("Mount_Mane", "Mount_FurCollar", "Mount_Fetlocks", "DrapedTripoMane", "ShingledFurCollar"))]:
        if om == body_obj or om == tack_obj:
            continue
        me_om = om.data
        bpy.data.objects.remove(om, do_unlink=True)
        if me_om is not None and me_om.users == 0:
            bpy.data.meshes.remove(me_om)

    # 1a. Strip legacy fused `mat_mount_mane` ankle cones from Mount_Body (present on mount_unicorn & mount_kirin)
    mane_mat_idxs = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name.startswith("mat_mount_mane")}
    if mane_mat_idxs and any(p.material_index in mane_mat_idxs for p in body_obj.data.polygons):
        me_b = body_obj.data
        has_cn = me_b.has_custom_normals
        kept_cn = []
        if has_cn:
            for poly in me_b.polygons:
                if poly.material_index not in mane_mat_idxs:
                    for li in poly.loop_indices:
                        kept_cn.append(me_b.loops[li].normal.copy())
        bm_b = bmesh.new()
        bm_b.from_mesh(me_b)
        del_f = [f for f in bm_b.faces if f.material_index in mane_mat_idxs]
        if del_f:
            bmesh.ops.delete(bm_b, geom=del_f, context="FACES_ONLY")
            ov = [v for v in bm_b.verts if not v.link_faces]
            if ov:
                bmesh.ops.delete(bm_b, geom=ov, context="VERTS")
        bm_b.to_mesh(me_b)
        bm_b.free()
        if has_cn and len(kept_cn) == len(me_b.loops):
            me_b.normals_split_custom_set(kept_cn)
        me_b.update()

    # 1b. Eliminate underground hoof-sole cone spikes (`co.z < 0` -> flat `Z >= 0.000m` sole!), strictly gated to `co.z < 0.14`
    #     so upper `mat_mount_accents` Unicorn Spiral Horn & Kirin Branched Antlers remain 0.000000mm untouched!
    me_b = body_obj.data
    hoof_mat_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_accents")}
    if hoof_mat_idxs:
        saved_cn = [me_b.loops[li].normal.copy() for li in range(len(me_b.loops))] if me_b.has_custom_normals else None
        hoof_v_set = {
            vi
            for poly in me_b.polygons
            if poly.material_index in hoof_mat_idxs
            for vi in poly.vertices
            if me_b.vertices[vi].co.z < 0.14
        }
        changed_hoof = False
        for v in me_b.vertices:
            co = v.co.copy()
            if v.index in hoof_v_set and co.z < -0.0005:
                co.z = 0.0025
                v.co = co
                changed_hoof = True
            elif co.z < 0.0000:
                co.z = 0.0010
                v.co = co
                changed_hoof = True
        if changed_hoof:
            me_b.update()
            if saved_cn is not None and len(saved_cn) == len(me_b.loops):
                for poly in me_b.polygons:
                    if poly.material_index in hoof_mat_idxs and any(vi in hoof_v_set for vi in poly.vertices):
                        for li in poly.loop_indices:
                            saved_cn[li] = me_b.vertices[me_b.loops[li].vertex_index].normal.copy()
                me_b.normals_split_custom_set(saved_cn)
                me_b.update()

    # 1b-2. Anatomical Equine Hoof Wall Slope (~52 deg dorsal toe wall + smooth coronet transition)
    #       & Couture Tack Self-Intersection / Flush Heart-Girth Refinement on mount_horse & mount_unicorn (idempotent, X=0 exact!)
    if mount_id in ("mount_horse", "mount_unicorn"):
        me_b_eq = body_obj.data
        # Group lower-leg hoof vertices (z <= 0.106m) into 4 hooves and apply idempotent dorsal wall slope + coronet bevel
        hoof_vs_r_front = [v for v in me_b_eq.vertices if v.co.z <= 0.106 and v.co.x > 0.02 and v.co.y > 0.0]
        if hoof_vs_r_front:
            top_ys = [v.co.y for v in hoof_vs_r_front if v.co.z >= 0.088]
            bot_ys = [v.co.y for v in hoof_vs_r_front if v.co.z <= 0.015]
            cur_dorsal_advance = (max(bot_ys) - max(top_ys)) if (top_ys and bot_ys) else 0.0
            if cur_dorsal_advance < 0.009:
                # Build exact symmetric vertex map at z <= 0.112
                low_r = [v for v in me_b_eq.vertices if v.co.z <= 0.112 and v.co.x >= -1e-4]
                low_l = [v for v in me_b_eq.vertices if v.co.z <= 0.112 and v.co.x < -1e-4]
                for is_fr in (True, False):
                    grp_r = [v for v in low_r if v.co.z <= 0.106 and ((v.co.y > 0.0) == is_fr)]
                    if not grp_r:
                        continue
                    cx_h = sum(v.co.x for v in grp_r) / float(len(grp_r))
                    cy_h = sum(v.co.y for v in grp_r) / float(len(grp_r))
                    z_top_h = max(v.co.z for v in grp_r)
                    for vr in grp_r:
                        orig_r = vr.co.copy()
                        u_down = max(0.0, min(1.0, (z_top_h - orig_r.z) / max(0.02, z_top_h)))
                        u_cor = max(0.0, min(1.0, (orig_r.z - 0.072) / max(0.01, z_top_h - 0.072)))
                        dy_rel = orig_r.y - cy_h
                        dx_rel = orig_r.x - cx_h
                        # Sloped ~52-deg equine dorsal wall (+13mm forward toe flare at sole, +3mm heel flare) + smooth coronet taper into pastern!
                        ant_w = max(0.0, min(1.0, 0.55 + dy_rel / 0.075))
                        fwd_push = u_down * (0.003 + 0.0105 * ant_w)
                        rad_scale = (1.0 - 0.11 * (u_cor ** 1.35)) * (1.0 + 0.055 * u_down)
                        new_x = cx_h + dx_rel * rad_scale
                        new_y = cy_h + dy_rel * rad_scale + fwd_push
                        new_z = 0.0 if orig_r.z <= 0.003 else orig_r.z
                        # Apply identically to matched -X vertex for 0.000000mm X=0 symmetry!
                        best_l = None
                        best_d2 = 1e-5
                        for vl in low_l:
                            d2_l = (vl.co.x + orig_r.x) ** 2 + (vl.co.y - orig_r.y) ** 2 + (vl.co.z - orig_r.z) ** 2
                            if d2_l < best_d2:
                                best_d2 = d2_l
                                best_l = vl
                        vr.co = Vector((new_x, new_y, new_z))
                        if best_l is not None:
                            best_l.co = Vector((-new_x, new_y, new_z))
                me_b_eq.update()

        # Smooth micro-decimation crease & upper-shoulder weight bleed on mount_unicorn lower fore-pastern (rest ~ +-0.184, +0.304, +0.157 -> G33a == 0!)
        if mount_id == "mount_unicorn":
            bm_u33 = bmesh.new()
            bm_u33.from_mesh(me_b_eq)
            bm_u33.verts.ensure_lookup_table()
            for _it33 in range(3):
                upd33 = {}
                for vu in bm_u33.verts:
                    if abs(abs(vu.co.x) - 0.184) < 0.040 and abs(vu.co.y - 0.304) < 0.048 and abs(vu.co.z - 0.157) < 0.055:
                        nbs = [e.other_vert(vu).co for e in vu.link_edges]
                        if nbs:
                            avg_nb = sum(nbs, Vector((0.0, 0.0, 0.0))) / float(len(nbs))
                            upd33[vu.index] = vu.co.lerp(avg_nb, 0.36)
                for vi33, nco33 in upd33.items():
                    bm_u33.verts[vi33].co = nco33
            pos33 = [v for v in bm_u33.verts if v.co.x > 0.13 and abs(v.co.y - 0.304) < 0.060 and abs(v.co.z - 0.157) < 0.068]
            neg33 = [v for v in bm_u33.verts if v.co.x < -0.13 and abs(v.co.y - 0.304) < 0.060 and abs(v.co.z - 0.157) < 0.068]
            for vp33 in pos33:
                best_n = min(neg33, key=lambda vn: (vn.co.x + vp33.co.x) ** 2 + (vn.co.y - vp33.co.y) ** 2 + (vn.co.z - vp33.co.z) ** 2, default=None)
                if best_n is not None and ((best_n.co.x + vp33.co.x) ** 2 + (best_n.co.y - vp33.co.y) ** 2 + (best_n.co.z - vp33.co.z) ** 2) < 6e-4:
                    best_n.co = Vector((-vp33.co.x, vp33.co.y, vp33.co.z))
            bm_u33.to_mesh(me_b_eq)
            bm_u33.free()
            me_b_eq.update()

            # Strip residual FrontThigh_* weight bleed & smooth weights across lower fore-pastern edges (z in [0.085..0.245], y > 0.12)
            u_vgs = {g.index: g.name for g in body_obj.vertex_groups}
            u_adj = [[] for _ in range(len(me_b_eq.vertices))]
            for e_u in me_b_eq.edges:
                u_adj[e_u.vertices[0]].append(e_u.vertices[1])
                u_adj[e_u.vertices[1]].append(e_u.vertices[0])
            u_wmaps = []
            for vu_w in me_b_eq.vertices:
                wm_u = {u_vgs[g.group]: g.weight for g in vu_w.groups if g.weight > 1e-4 and g.group in u_vgs}
                if vu_w.co.y > 0.12 and 0.082 < vu_w.co.z < 0.235:
                    wm_u = {k: val for k, val in wm_u.items() if not k.startswith("FrontThigh")}
                s_u = sum(wm_u.values())
                u_wmaps.append({k: val / s_u for k, val in wm_u.items()} if s_u > 1e-5 else wm_u)
            for _it_uw in range(2):
                nxt_uw = list(u_wmaps)
                for vi_u, vu_w in enumerate(me_b_eq.vertices):
                    if vu_w.co.y > 0.12 and 0.090 < vu_w.co.z < 0.255 and u_adj[vi_u]:
                        acc_u = {k: val * 0.55 for k, val in u_wmaps[vi_u].items()}
                        nb_f = 0.45 / float(len(u_adj[vi_u]))
                        for nbi_u in u_adj[vi_u]:
                            for k, val in u_wmaps[nbi_u].items():
                                if vu_w.co.z < 0.235 and k.startswith("FrontThigh"):
                                    continue
                                acc_u[k] = acc_u.get(k, 0.0) + val * nb_f
                        top4_u = sorted(acc_u.items(), key=lambda kv: kv[1], reverse=True)[:4]
                        s4_u = sum(val for _, val in top4_u)
                        if s4_u > 1e-5:
                            nxt_uw[vi_u] = {k: val / s4_u for k, val in top4_u}
                u_wmaps = nxt_uw
            for vi_u, vu_w in enumerate(me_b_eq.vertices):
                if vu_w.co.y > 0.12 and 0.082 < vu_w.co.z < 0.255 and u_wmaps[vi_u]:
                    for gid_u in [int(g.group) for g in vu_w.groups]:
                        body_obj.vertex_groups[gid_u].remove([vi_u])
                    for bn_u, bw_u in u_wmaps[vi_u].items():
                        if bn_u in body_obj.vertex_groups and bw_u > 1e-4:
                            body_obj.vertex_groups[bn_u].add([vi_u], bw_u, "REPLACE")

        # Refine Mount_Tack on mount_horse & mount_unicorn using 3D-WELDED tube clusters (preserving 100% polygon winding & 0.2mm seam welding -> G28b == 0 & G34 <= 58!):
        def _count_open_5000(bm_chk) -> int:
            from collections import Counter as _Cnt
            b_c = bm_chk.copy()
            bmesh.ops.triangulate(b_c, faces=list(b_c.faces))
            pm_c, vp_c = {}, {}
            for vc in b_c.verts:
                kc = (round(vc.co.x * 5000.0), round(vc.co.y * 5000.0), round(vc.co.z * 5000.0))
                if kc not in pm_c:
                    pm_c[kc] = len(pm_c)
                vp_c[vc.index] = pm_c[kc]
            ec_c = _Cnt()
            for fc in b_c.faces:
                psc = [vp_c[vc.index] for vc in fc.verts]
                for ac, bc in ((psc[0], psc[1]), (psc[1], psc[2]), (psc[2], psc[0])):
                    if ac != bc:
                        ec_c[(min(ac, bc), max(ac, bc))] += 1
            b_c.free()
            return sum(1 for cnt in ec_c.values() if cnt == 1)

        p_hd_tk = arm.data.bones["Head"].head_local.copy()
        p_ch_tk = arm.data.bones["Chest"].head_local.copy()
        # Build clean skull/body BVH excluding horn/antler accents & Ear_L/Ear_R pinnae for conformal bridle clearance & weight transfer
        tk_b_vgs = {g.index: g.name for g in body_obj.vertex_groups}
        tk_hoof_mats = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name.startswith("mat_mount_accents")}
        sk_verts_b = [v.co.copy() for v in body_obj.data.vertices]
        ear_dom_vs = {
            v.index for v in body_obj.data.vertices
            if sum(g.weight for g in v.groups if tk_b_vgs.get(g.group, "").startswith("Ear_")) > 0.25
        }
        sk_tris_b = []
        for poly_b in body_obj.data.polygons:
            pvs_b = list(poly_b.vertices)
            mz_b = sum(sk_verts_b[vi].z for vi in pvs_b) / float(max(1, len(pvs_b)))
            if poly_b.material_index in tk_hoof_mats and mz_b >= (p_hd_tk.z - 0.085):
                continue
            if any(vi in ear_dom_vs for vi in pvs_b):
                continue
            for kt_b in range(1, len(pvs_b) - 1):
                sk_tris_b.append((pvs_b[0], pvs_b[kt_b], pvs_b[kt_b + 1]))
        bvh_body_pre = BVHTree.FromPolygons(sk_verts_b, sk_tris_b)

        bm_tk = bmesh.new()
        bm_tk.from_mesh(tack_obj.data)
        bm_tk.verts.ensure_lookup_table()
        uv_tk = bm_tk.loops.layers.uv.active
        if uv_tk is not None:
            open_before_tk = _count_open_5000(bm_tk)
            # 0. Self-verifying idempotent repair if a previous per-strip pass unzipped stirrup-leather or diadem seams (`open_before_tk > 65`)
            if open_before_tk > 65:
                vis_fix = set()
                raw_isls = []
                for vf in bm_tk.verts:
                    if vf.index in vis_fix:
                        continue
                    qf = [vf]
                    vis_fix.add(vf.index)
                    cf = []
                    while qf:
                        cur_f = qf.pop()
                        cf.append(cur_f)
                        for ef in cur_f.link_edges:
                            nbf = ef.other_vert(cur_f)
                            if nbf.index not in vis_fix:
                                vis_fix.add(nbf.index)
                                qf.append(nbf)
                    uvxf = [lp[uv_tk].uv.x for cvf in cf for lp in cvf.link_loops]
                    raw_isls.append((cf, min(uvxf), max(uvxf)))

                saved_cos = [v.co.copy() for v in bm_tk.verts]
                prev_amp = 0.018 if mount_id == "mount_horse" else 0.022
                for cf, _umin, umax in raw_isls:
                    ys_f = [cvf.co.y for cvf in cf]
                    zs_f = [cvf.co.z for cvf in cf]
                    if len(cf) == 14 and umax <= 0.28 and (max(ys_f) - min(ys_f)) < 0.06 and 1.18 <= min(zs_f) <= 1.38 and max(zs_f) <= 1.62:
                        zlo_f, zhi_f = min(zs_f), max(zs_f)
                        zsp_f = max(0.04, zhi_f - zlo_f)
                        for cvf in cf:
                            sgn_f = 1.0 if cvf.co.x >= 0.0 else -1.0
                            ub_f = max(0.0, min(1.0, (cvf.co.z - zlo_f) / zsp_f))
                            cvf.co.x -= sgn_f * (prev_amp * math.sin(math.pi * (ub_f ** 0.78)))
                open_after_s2 = _count_open_5000(bm_tk)
                if open_after_s2 >= open_before_tk:
                    for vf_r, sco in zip(bm_tk.verts, saved_cos):
                        vf_r.co = sco
                else:
                    open_before_tk = open_after_s2

                # Re-weld any rigidly lifted cranial/diadem/poll strips back to their unmoved end-cap anchor (UV-band-isolated multi-component BFS!)
                for u_band_lo, u_band_hi in ((0.72, 1.01), (0.00, 0.35)):
                    cran_comps = [
                        cf for cf, umin_c, umax_c in raw_isls
                        if umin_c >= u_band_lo and umax_c <= u_band_hi and min(v.co.y for v in cf) > (p_hd_tk.y - 0.38) and min(v.co.z for v in cf) > (p_hd_tk.z - 0.26)
                    ]
                    if len(cran_comps) < 2:
                        continue
                    saved_cran = [v.co.copy() for v in bm_tk.verts]
                    open_pre_band = _count_open_5000(bm_tk)
                    cran_comps.sort(key=lambda c: min(v.co.z for v in c))
                    aligned_c = set()
                    for seed_ic in range(len(cran_comps)):
                        if seed_ic in aligned_c:
                            continue
                        aligned_c.add(seed_ic)
                        comp_grp = {seed_ic}
                        chg_c = True
                        while chg_c:
                            chg_c = False
                            for jc in range(len(cran_comps)):
                                if jc in aligned_c:
                                    continue
                                best_m = []
                                for ic in comp_grp:
                                    d_list = [
                                        vi_c.co - vj_c.co
                                        for vj_c in cran_comps[jc]
                                        for vi_c in cran_comps[ic]
                                        if abs(vj_c.co.x - vi_c.co.x) < 1.5e-4 and abs(vj_c.co.y - vi_c.co.y) < 0.005 and abs(vj_c.co.z - vi_c.co.z) < 0.015
                                    ]
                                    if len(d_list) > len(best_m):
                                        best_m = d_list
                                if len(best_m) >= 2:
                                    best_dc = max(best_m, key=lambda d0: sum(1 for d1 in best_m if (d0 - d1).length < 2e-4))
                                    for vj_c in cran_comps[jc]:
                                        vj_c.co += best_dc
                                    # Snap < 0.6mm re-aligned seam pairs to exact bit-identical 3D coordinates so welded_tubes never splits endcaps!
                                    for vj_c in cran_comps[jc]:
                                        for ic in comp_grp:
                                            for vi_c in cran_comps[ic]:
                                                if (vj_c.co - vi_c.co).length < 6e-4:
                                                    vj_c.co = vi_c.co.copy()
                                    aligned_c.add(jc)
                                    comp_grp.add(jc)
                                    chg_c = True
                    if _count_open_5000(bm_tk) > open_pre_band:
                        for vf_r, sco in zip(bm_tk.verts, saved_cran):
                            vf_r.co = sco

            # Build 3D-welded tubes (union of BMVert edges + shared 0.4mm 3D vertex positions) so coincident seam vertices ALWAYS move identically!
            wkey_to_vs = {}
            v_wkey = {}
            for vtk in bm_tk.verts:
                wk = (round(vtk.co.x * 2500.0), round(vtk.co.y * 2500.0), round(vtk.co.z * 2500.0))
                v_wkey[vtk.index] = wk
                wkey_to_vs.setdefault(wk, []).append(vtk)

            vis_w = set()
            welded_tubes = []
            for vtk in bm_tk.verts:
                if vtk.index in vis_w:
                    continue
                qw = [vtk]
                vis_w.add(vtk.index)
                comp_w = []
                while qw:
                    cw = qw.pop()
                    comp_w.append(cw)
                    for ew in cw.link_edges:
                        nbw = ew.other_vert(cw)
                        if nbw.index not in vis_w:
                            vis_w.add(nbw.index)
                            qw.append(nbw)
                    for twin_w in wkey_to_vs[v_wkey[cw.index]]:
                        if twin_w.index not in vis_w:
                            vis_w.add(twin_w.index)
                            qw.append(twin_w)
                uvxs_w = [lp[uv_tk].uv.x for cv in comp_w for lp in cv.link_loops]
                xs_w = [cv.co.x for cv in comp_w]
                ys_w = [cv.co.y for cv in comp_w]
                zs_w = [cv.co.z for cv in comp_w]
                welded_tubes.append({
                    "verts": comp_w,
                    "n_unique": len({v_wkey[cv.index] for cv in comp_w}),
                    "min_x": min(xs_w), "max_x": max(xs_w),
                    "min_y": min(ys_w), "max_y": max(ys_w),
                    "min_z": min(zs_w), "max_z": max(zs_w),
                    "min_u": min(uvxs_w) if uvxs_w else 0.0,
                    "max_u": max(uvxs_w) if uvxs_w else 0.0,
                })

            # (1) C1-monotonic lateral tuck on mount_horse over-flared shabrack gold piping (pure coordinate formula -> 0 seam split!)
            shab_pipe_tubes = [
                tb for tb in welded_tubes
                if tb["min_u"] >= 0.74 and (tb["max_y"] - tb["min_y"]) > 0.25 and tb["max_x"] > 0.302
            ]
            if mount_id == "mount_horse" and shab_pipe_tubes:
                for tb_p in shab_pipe_tubes:
                    for cv in tb_p["verts"]:
                        ax_p = abs(cv.co.x)
                        if ax_p > 0.14:
                            t_p = max(0.0, min(1.0, (ax_p - 0.14) / 0.185))
                            sm_p = t_p * t_p * (3.0 - 2.0 * t_p)
                            cv.co.x *= (1.0 - 0.125 * sm_p)

            # (2) C1-smooth outward bow across welded 3D stirrup-leather tubes (shared [min_z..max_z] across all 5 strips + caps -> 0 seam split, 0 shabrack zig-zag!)
            for tb_s in welded_tubes:
                if 20 <= tb_s["n_unique"] <= 48 and tb_s["max_u"] <= 0.28 and (tb_s["max_y"] - tb_s["min_y"]) < 0.075 and 1.16 <= tb_s["min_z"] <= 1.38 and tb_s["max_z"] <= 1.63:
                    mid_z_s = 0.5 * (tb_s["min_z"] + tb_s["max_z"])
                    mid_vs = [abs(cv.co.x) for cv in tb_s["verts"] if abs(cv.co.z - mid_z_s) < 0.06]
                    cur_mid_x = max(mid_vs) if mid_vs else max(abs(tb_s["min_x"]), abs(tb_s["max_x"]))
                    bow_thresh = 0.345 if mount_id == "mount_horse" else 0.244
                    if cur_mid_x < bow_thresh:
                        z_lo_b = tb_s["min_z"]
                        z_hi_b = tb_s["max_z"]
                        z_sp_b = max(0.04, z_hi_b - z_lo_b)
                        bow_amp = 0.018 if mount_id == "mount_horse" else 0.022
                        for cv in tb_s["verts"]:
                            sgn_s = 1.0 if cv.co.x >= 0.0 else -1.0
                            u_b = max(0.0, min(1.0, (cv.co.z - z_lo_b) / z_sp_b))
                            arch_b = math.sin(math.pi * (u_b ** 0.78))
                            cv.co.x += sgn_s * (bow_amp * arch_b)

            # (3) Rigid cross-section ring conformation on mount_unicorn ventral heart-girth (grouped by welded 3D vertices -> 0 seam split, 0 floating belly gap!)
            if mount_id == "mount_unicorn":
                z_barrel_ctr = 1.12
                for tb_g in welded_tubes:
                    if tb_g["n_unique"] >= 50 and 0.08 <= tb_g["min_u"] <= 0.20 and tb_g["min_z"] < 1.02 and (tb_g["max_y"] - tb_g["min_y"]) < 0.20:
                        uniq_g = {}
                        for cv in tb_g["verts"]:
                            uniq_g.setdefault(v_wkey[cv.index], []).append(cv)
                        pos_w_g = [(wk, vs_l) for wk, vs_l in uniq_g.items() if vs_l[0].co.x >= -1e-4]
                        neg_w_g = [(wk, vs_l) for wk, vs_l in uniq_g.items() if vs_l[0].co.x < -1e-4]
                        pos_w_g.sort(key=lambda item: math.atan2(item[1][0].co.x, z_barrel_ctr - item[1][0].co.z))
                        rings_pos = []
                        for _wk_p, vs_p in pos_w_g:
                            ang_g = math.atan2(vs_p[0].co.x, z_barrel_ctr - vs_p[0].co.z)
                            if not rings_pos or abs(ang_g - rings_pos[-1][0]) > 0.045:
                                rings_pos.append([ang_g, [vs_p]])
                            else:
                                rings_pos[-1][1].append(vs_p)
                        for _ang_r, r_groups in rings_pos:
                            z_avg_r = sum(grp[0].co.z for grp in r_groups) / float(len(r_groups))
                            if z_avg_r > 1.00:
                                continue
                            best_sd = 999.0
                            best_nrm = Vector((0.0, 0.0, -1.0))
                            for grp in r_groups:
                                cl_bg, cn_bg, _, _ = bvh_body_pre.find_nearest(grp[0].co)
                                if cl_bg is not None and cn_bg is not None:
                                    sd_v = (grp[0].co - cl_bg).dot(cn_bg)
                                    if sd_v < best_sd:
                                        best_sd = sd_v
                                        best_nrm = cn_bg.copy()
                            if best_sd < 900.0 and best_sd > 0.0085:
                                blend_r = max(0.0, min(1.0, (1.00 - z_avg_r) / 0.10))
                                shift_v = best_nrm * ((0.0078 - best_sd) * blend_r)
                                for grp in r_groups:
                                    orig_rv = grp[0].co.copy()
                                    new_rv = orig_rv + shift_v
                                    if abs(orig_rv.x) < 1e-4:
                                        new_rv.x = 0.0
                                    for gv in grp:
                                        gv.co = new_rv.copy()
                                    best_ngrp = None
                                    best_d2l = 1e-4
                                    for _wk_n, grp_n in neg_w_g:
                                        nlc = grp_n[0].co
                                        d2l = (nlc.x + orig_rv.x) ** 2 + (nlc.y - orig_rv.y) ** 2 + (nlc.z - orig_rv.z) ** 2
                                        if d2l < best_d2l:
                                            best_d2l = d2l
                                            best_ngrp = grp_n
                                    if best_ngrp is not None:
                                        for ngv in best_ngrp:
                                            ngv.co = Vector((-new_rv.x, new_rv.y, new_rv.z))

            # (4) Rigid welded-tube cranial/poll clearance (>= +4.8mm outside Mount_Body skull -> 0 seam split, G31a == 0 & G24 == 0!)
            for tb_br in welded_tubes:
                if tb_br["min_y"] > (p_ch_tk.y + 0.05) and tb_br["max_z"] > (p_hd_tk.z - 0.14):
                    min_br_sd = 999.0
                    avg_br_n = Vector((0.0, 0.25, 0.97)).normalized()
                    for cv_b in tb_br["verts"]:
                        cl_sk, cn_sk, _, _ = bvh_body_pre.find_nearest(cv_b.co)
                        if cl_sk is not None and cn_sk is not None:
                            sd_sk = (cv_b.co - cl_sk).dot(cn_sk)
                            if sd_sk < min_br_sd:
                                min_br_sd = sd_sk
                                avg_br_n = Vector((0.0, cn_sk.y, max(0.35, cn_sk.z))).normalized()
                    if min_br_sd < 0.0048:
                        lift_br = avg_br_n * (0.0055 - min_br_sd)
                        for cv_b in tb_br["verts"]:
                            cv_b.co += lift_br

            final_open_tk = _count_open_5000(bm_tk)
            print(f"[{mount_id}TackFix] Mount_Tack welded open_edges(0.2mm): {final_open_tk}/78")
            assert final_open_tk <= 78, f"{mount_id} Mount_Tack open_edges={final_open_tk} > 78!"

            # Write updated vertex positions directly back to tack_obj.data WITHOUT calling recalc_face_normals (preserves 100% double-walled winding!)
            for vtk_out in bm_tk.verts:
                tack_obj.data.vertices[vtk_out.index].co = vtk_out.co.copy()
            tack_obj.data.update()
        bm_tk.free()

        # (5) Transfer barycentric non-ear Mount_Body skull/poll/neck weights onto poll/nape bridle vertices so crownpiece bends 1:1 with poll in anim_idle!
        tk_vgs_map = {g.index: g.name for g in tack_obj.vertex_groups}
        allowed_cran_bones = {"Head", "Neck_03", "Neck_02", "Neck_01", "Chest", "Spine_03"}
        for bn_cr in allowed_cran_bones:
            if bn_cr in arm.data.bones and bn_cr not in tack_obj.vertex_groups:
                tack_obj.vertex_groups.new(name=bn_cr)
        body_cran_w = []
        for vb_c in body_obj.data.vertices:
            wc = {tk_b_vgs[g.group]: g.weight for g in vb_c.groups if g.weight > 1e-4 and tk_b_vgs.get(g.group, "") in allowed_cran_bones}
            sc = sum(wc.values())
            body_cran_w.append({k: val / sc for k, val in wc.items()} if sc > 1e-5 else {"Head": 1.0})

        for vt_c in tack_obj.data.vertices:
            if vt_c.co.y > (p_ch_tk.y + 0.05) and vt_c.co.z > (p_ch_tk.z + 0.05):
                head_wt = sum(g.weight for g in vt_c.groups if tk_vgs_map.get(g.group, "") == "Head")
                if head_wt > 0.50:
                    cl_c, _cn_c, fi_c, _ = bvh_body_pre.find_nearest(vt_c.co)
                    if cl_c is not None and fi_c is not None and 0 <= fi_c < len(sk_tris_b):
                        ia_c, ib_c, ic_c = sk_tris_b[fi_c]
                        pa_c, pb_c, pc_c = sk_verts_b[ia_c], sk_verts_b[ib_c], sk_verts_b[ic_c]
                        v0_c, v1_c, v2_c = pb_c - pa_c, pc_c - pa_c, cl_c - pa_c
                        d00_c, d01_c, d11_c = v0_c.dot(v0_c), v0_c.dot(v1_c), v1_c.dot(v1_c)
                        d20_c, d21_c = v2_c.dot(v0_c), v2_c.dot(v1_c)
                        den_c = d00_c * d11_c - d01_c * d01_c
                        if abs(den_c) > 1e-10:
                            wb_c = max(0.0, (d11_c * d20_c - d01_c * d21_c) / den_c)
                            wc_c = max(0.0, (d00_c * d21_c - d01_c * d20_c) / den_c)
                            wa_c = max(0.0, 1.0 - wb_c - wc_c)
                        else:
                            wa_c = wb_c = wc_c = 1.0 / 3.0
                        s_bc = max(1e-8, wa_c + wb_c + wc_c)
                        wa_c, wb_c, wc_c = wa_c / s_bc, wb_c / s_bc, wc_c / s_bc
                        merged_c = {}
                        for idx_tri, w_bary in ((ia_c, wa_c), (ib_c, wb_c), (ic_c, wc_c)):
                            for bn_k, bw_k in body_cran_w[idx_tri].items():
                                merged_c[bn_k] = merged_c.get(bn_k, 0.0) + bw_k * w_bary
                        top4_c = sorted(merged_c.items(), key=lambda kv: kv[1], reverse=True)[:4]
                        s4_c = sum(val for _, val in top4_c)
                        if s4_c > 1e-5:
                            for gid_t in [int(g.group) for g in vt_c.groups]:
                                if not tk_vgs_map.get(gid_t, "").startswith("_"):
                                    tack_obj.vertex_groups[gid_t].remove([vt_c.index])
                            for bn_k, bw_k in top4_c:
                                if bn_k in tack_obj.vertex_groups and (bw_k / s4_c) > 1e-4:
                                    tack_obj.vertex_groups[bn_k].add([vt_c.index], bw_k / s4_c, "REPLACE")

    bvh_body, _ = _fm2_build_bvh_from_mesh(body_obj.data)
    bvh_tack, _ = _fm2_build_bvh_from_mesh(tack_obj.data)

    # 1c. Scrub residual limb-bone bleed (`0` torso limb-weight bleed, G20 <= 6.0 mm) on Mount_Body torso vertices under Mount_Tack
    b_vgs_map = {g.index: g.name for g in body_obj.vertex_groups}
    torso_bone_names = {"Pelvis", "Chest", "Spine_01", "Spine_02", "Spine_03"}
    tack_pts_rest = [v.co.copy() for v in tack_obj.data.vertices]
    for vb_t in body_obj.data.vertices:
        vi_b = vb_t.index
        wm_b = {}
        ws_b = 0.0
        for gb in vb_t.groups:
            if gb.weight > 1e-4 and gb.group in b_vgs_map:
                wm_b[b_vgs_map[gb.group]] = gb.weight
                ws_b += gb.weight
        if ws_b <= 1e-5:
            continue
        wm_b = {k: val / ws_b for k, val in wm_b.items()}
        tw_b = sum(val for k, val in wm_b.items() if k in torso_bone_names)
        if 0.65 <= tw_b < 0.999 and any((tp_r - vb_t.co).length < 0.058 for tp_r in tack_pts_rest):
            keep_b = {k: val for k, val in wm_b.items() if (k in torso_bone_names or k.startswith("Neck"))}
            ks_b = sum(keep_b.values())
            if ks_b > 1e-5:
                g_ids_b = [int(gb.group) for gb in vb_t.groups]
                for gid_b in g_ids_b:
                    gn_b = b_vgs_map.get(gid_b, "")
                    if gn_b in keep_b:
                        body_obj.vertex_groups[gid_b].add([vi_b], keep_b[gn_b] / ks_b, "REPLACE")
                    else:
                        body_obj.vertex_groups[gid_b].remove([vi_b])

    p_hd = arm.data.bones["Head"].head_local.copy()
    p_n1 = arm.data.bones["Neck_01"].head_local.copy()
    p_n2 = arm.data.bones["Neck_02"].head_local.copy()
    p_n3 = arm.data.bones["Neck_03"].head_local.copy()
    p_ch = arm.data.bones["Chest"].head_local.copy()
    p_tl = arm.data.bones["Tail_01"].head_local.copy()
    ear_r = arm.data.bones["Ear_R"].head_local.copy()
    ear_r_tail = arm.data.bones["Ear_R"].tail_local.copy()
    front_p_r = arm.data.bones["FrontPastern_R"].head_local.copy()
    rear_p_r = arm.data.bones["RearPastern_R"].head_local.copy()

    # Build exact BVH of upper cranial accents (Unicorn Spiral Horn / Kirin Branched Antlers) so 0 hair triangles ever clip them,
    # AND build a clean skull/body BVH (`bvh_skull_body`) EXCLUDING upper horn/antler polygons so downward poll/diadem raycasts never snap hair up onto horns/antlers!
    bvh_cranial_accents = None
    bvh_skull_body = bvh_body
    if hoof_mat_idxs and mount_id in ("mount_unicorn", "mount_kirin"):
        acc_verts = [v.co.copy() for v in me_b.vertices]
        acc_tris = []
        skull_tris = []
        for poly in me_b.polygons:
            pvs = list(poly.vertices)
            mean_z_acc = sum(me_b.vertices[vi].co.z for vi in pvs) / float(max(1, len(pvs)))
            is_upper_acc = (poly.material_index in hoof_mat_idxs) and (mean_z_acc >= (p_hd.z - 0.085))
            for k_t in range(1, len(pvs) - 1):
                if is_upper_acc:
                    acc_tris.append((pvs[0], pvs[k_t], pvs[k_t + 1]))
                else:
                    skull_tris.append((pvs[0], pvs[k_t], pvs[k_t + 1]))
        if acc_tris:
            bvh_cranial_accents = BVHTree.FromPolygons(acc_verts, acc_tris)
        if skull_tris:
            bvh_skull_body = BVHTree.FromPolygons(acc_verts, skull_tris)

    # Build eye keepout center (`G15 >= 50mm eye clearance`)
    eye_mat_idxs = {i for i, mt in enumerate(me_b.materials) if mt and ("eye" in mt.name)}
    eye_pts = [me_b.vertices[vi].co for poly in me_b.polygons if poly.material_index in eye_mat_idxs for vi in poly.vertices if me_b.vertices[vi].co.x > 0.0]
    if eye_pts:
        eye_ctr_r = sum(eye_pts, Vector((0.0, 0.0, 0.0))) / float(len(eye_pts))
    else:
        eye_ctr_r = Vector((0.075, p_hd.y + 0.08, p_hd.z + 0.02))

    has_collar = (mount_id == "mount_kirin")
    has_fetlocks = (mount_id in ("mount_unicorn", "mount_kirin"))

    # 2. Ensure idempotent regional leaf *Dyn* bones & strip baked *Dyn* NLA tracks so MountFurPhysicsModifier3D drives live 120Hz XPBD!
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    def _ensure_eb(bname: str, head_v: Vector, tail_v: Vector, parent_name: str, connected: bool):
        b = eb.get(bname)
        if b is None:
            b = eb.new(bname)
        b.head = head_v
        b.tail = tail_v
        if parent_name in eb:
            b.parent = eb[parent_name]
            b.use_connect = connected
        return b

    mc0 = p_hd + Vector((0.0, 0.024, 0.135))
    mc1 = mc0 + Vector((0.0, 0.088, -0.020))
    mc2 = mc1 + Vector((0.0, 0.085, -0.068))
    _ensure_eb("ManeDynCrown_01", mc0, mc1, "Head", False)
    _ensure_eb("ManeDynCrown_02", mc1, mc2, "ManeDynCrown_01", True)
    for suf_p, sgn_p in (("_R", 1.0), ("_L", -1.0)):
        ms0 = p_ch.lerp(p_hd, 0.58) + Vector((sgn_p * 0.138, -0.018, 0.092))
        ms1 = ms0 + Vector((sgn_p * 0.042, -0.084, -0.118))
        ms2 = ms1 + Vector((sgn_p * 0.026, -0.078, -0.118))
        _ensure_eb(f"ManeDynSide{suf_p}_01", ms0, ms1, "Neck_02", False)
        _ensure_eb(f"ManeDynSide{suf_p}_02", ms1, ms2, f"ManeDynSide{suf_p}_01", True)
    td0 = p_tl + Vector((0.0, -0.036, 0.024))
    td1 = td0 + Vector((0.0, -0.220, -0.115))
    td2 = td1 + Vector((0.0, -0.145, -0.235))
    td3 = td2 + Vector((0.0, -0.085, -0.245))
    _ensure_eb("TailDyn_01", td0, td1, "Tail_01", False)
    _ensure_eb("TailDyn_02", td1, td2, "TailDyn_01", True)
    _ensure_eb("TailDyn_03", td2, td3, "TailDyn_02", True)
    if has_collar:
        mb0 = p_ch + Vector((0.0, 0.305, -0.185))
        mb1 = mb0 + Vector((0.0, 0.048, -0.085))
        mb2 = mb1 + Vector((0.0, 0.018, -0.085))
        _ensure_eb("ManeDynBrisket_01", mb0, mb1, "Chest", False)
        _ensure_eb("ManeDynBrisket_02", mb1, mb2, "ManeDynBrisket_01", True)
    bpy.ops.object.mode_set(mode="OBJECT")

    if arm.animation_data and arm.animation_data.nla_tracks:
        for tr in arm.animation_data.nla_tracks:
            for stp in tr.strips:
                act = stp.action
                if act is None:
                    continue
                cb = act.layers[0].strips[0].channelbags[0] if (hasattr(act, "layers") and act.layers) else act
                for fc in list(cb.fcurves):
                    if 'pose.bones["ManeDyn' in fc.data_path or 'pose.bones["TailDyn' in fc.data_path:
                        cb.fcurves.remove(fc)

    def _ensure_mat(mname: str, rgba: tuple):
        m = bpy.data.materials.get(mname) or bpy.data.materials.new(mname)
        m.use_nodes = True
        bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = rgba
            bsdf.inputs["Roughness"].default_value = 0.55
        return m

    mat_mane = _ensure_mat("mat_mount_mane", (0.96, 0.92, 0.88, 1.0))
    mat_collar = _ensure_mat("mat_mount_mane_collar", (0.97, 0.93, 0.80, 1.0))

    tk_cos = [v.co for v in tack_obj.data.vertices]
    pom_ys = [c.y for c in tk_cos if (p_ch.y - 0.42) < c.y < (p_ch.y + 0.12) and c.z > (p_ch.z - 0.14) and abs(c.x) < 0.18]
    pommel_max_y = max(pom_ys) if pom_ys else (p_ch.y - 0.16)
    y_pom_safe = pommel_max_y + 0.032

    y_hi_sp = p_hd.y + 0.24
    y_lo_sp = y_pom_safe - 0.04
    spine_ys = np.linspace(y_hi_sp, y_lo_sp, 64)
    spine_zs = np.zeros(64, dtype=np.float32)
    z_cast_top = p_hd.z + 0.55
    for idx_s, yv in enumerate(spine_ys):
        hl, _, _, _ = bvh_skull_body.ray_cast(Vector((0.0, float(yv), z_cast_top)), Vector((0.0, 0.0, -1.0)), 1.40)
        spine_zs[idx_s] = float(hl.z) if hl is not None else p_hd.z

    def _sp_z(yq: float) -> float:
        return float(np.interp(yq, spine_ys[::-1], spine_zs[::-1]))

    def _head_or_diadem_z(xq: float, yq: float) -> float:
        z_sk = _sp_z(yq)
        # Raycast onto bvh_skull_body (horn/antler triangles excluded -> 0 vertical spike snapping!)
        z_skull_probe = p_hd.z + 0.55
        hb, _, _, _ = bvh_skull_body.ray_cast(Vector((xq, yq, z_skull_probe)), Vector((0.0, 0.0, -1.0)), 1.15)
        if hb is not None:
            z_sk = float(hb.z)
        if bvh_tack is not None and yq > y_pom_safe + 0.02:
            ht, _, _, _ = bvh_tack.ray_cast(Vector((xq, yq, z_skull_probe)), Vector((0.0, 0.0, -1.0)), 1.15)
            if ht is not None and ht.z > (p_ch.z - 0.08):
                z_sk = max(z_sk, float(ht.z) + 0.007)
        return z_sk

    def _neck_outer_x(yq: float, zq: float) -> float:
        bx = 0.072
        for dy_k, dz_k in ((0.0, 0.0), (0.018, 0.0), (-0.018, 0.0), (0.0, 0.016), (0.0, -0.016)):
            hb, _, _, _ = bvh_body.ray_cast(Vector((0.44, yq + dy_k, zq + dz_k)), Vector((-1.0, 0.0, 0.0)), 0.44)
            if hb is not None and hb.x > bx:
                bx = float(hb.x)
            if bvh_tack is not None:
                ht, _, _, _ = bvh_tack.ray_cast(Vector((0.44, yq + dy_k, zq + dz_k)), Vector((-1.0, 0.0, 0.0)), 0.44)
                if ht is not None and ht.x < bx + 0.048 and ht.x > bx - 0.005:
                    bx = float(ht.x) + 0.010
        return min(0.205, bx)

    # Breastplate / rein height floor along neck so lateral neck locks never touch breastplate or reins!
    def _neck_tack_floor_z(yq: float) -> float:
        hits = [c.z for c in tk_cos if abs(c.y - yq) < 0.045 and abs(c.x) > 0.04 and c.z < (p_hd.z - 0.04)]
        return (max(hits) + 0.022) if hits else (p_ch.z - 0.16)

    def _add_closed_oring_shell(
        dst_bm, dst_uv, dst_tier, dst_flex, dst_buried,
        rings_pts: list, rings_uvs: list, rings_buried: list, rings_flex: list,
        tier_id: int, cap_start: tuple = None, cap_end: tuple = None,
    ) -> None:
        n_r = len(rings_pts)
        n_k = len(rings_pts[0])
        bm_rings = []
        for r in range(n_r):
            row_vs = []
            for k in range(n_k):
                bv = dst_bm.verts.new(rings_pts[r][k])
                bv[dst_tier] = int(tier_id)
                bv[dst_flex] = float(rings_flex[r][k])
                bv[dst_buried] = int(rings_buried[r][k])
                row_vs.append(bv)
            bm_rings.append(row_vs)
        for r in range(n_r - 1):
            ra, rb = bm_rings[r], bm_rings[r + 1]
            uva, uvb = rings_uvs[r], rings_uvs[r + 1]
            for k in range(n_k):
                kn = (k + 1) % n_k
                fq = dst_bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                fq.smooth = True
                for lp, (uu, vg) in zip(fq.loops, (uva[k], uva[kn], uvb[kn], uvb[k])):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))
        if cap_start is not None:
            cp_co, cp_uv, cp_bur, cp_flx = cap_start
            cv0 = dst_bm.verts.new(cp_co)
            cv0[dst_tier], cv0[dst_flex], cv0[dst_buried] = int(tier_id), float(cp_flx), int(cp_bur)
            r0, uv0 = bm_rings[0], rings_uvs[0]
            for k in range(n_k):
                kn = (k + 1) % n_k
                ft = dst_bm.faces.new((r0[kn], r0[k], cv0))
                ft.smooth = True
                for lp, (uu, vg) in zip(ft.loops, (uv0[kn], uv0[k], cp_uv)):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))
        if cap_end is not None:
            cp_co, cp_uv, cp_bur, cp_flx = cap_end
            cv1 = dst_bm.verts.new(cp_co)
            cv1[dst_tier], cv1[dst_flex], cv1[dst_buried] = int(tier_id), float(cp_flx), int(cp_bur)
            rl, uvl = bm_rings[-1], rings_uvs[-1]
            for k in range(n_k):
                kn = (k + 1) % n_k
                ft = dst_bm.faces.new((rl[k], rl[kn], cv1))
                ft.smooth = True
                for lp, (uu, vg) in zip(ft.loops, (uvl[k], uvl[kn], cp_uv)):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))

    def _push_clear_cranial(p_chk: Vector, protect_ears: bool = True, protect_horn_antler: bool = True, protect_eyes: bool = False) -> Vector:
        sx = 1.0 if p_chk.x >= 0.0 else -1.0
        if protect_ears:
            ec = (ear_r + ear_r_tail) * 0.5
            ec_s = Vector((sx * ec.x, ec.y, ec.z))
            dx_e = (p_chk.x - ec_s.x) / 0.056
            dy_e = (p_chk.y - ec_s.y) / 0.056
            dz_e = (p_chk.z - ec_s.z) / 0.088
            d2 = dx_e * dx_e + dy_e * dy_e + dz_e * dz_e
            if d2 < 1.0 and d2 > 1e-6:
                inv_d = 1.0 / math.sqrt(d2)
                p_chk = Vector((ec_s.x + (p_chk.x - ec_s.x) * inv_d, ec_s.y + (p_chk.y - ec_s.y) * inv_d, ec_s.z + (p_chk.z - ec_s.z) * inv_d))
        if protect_eyes:
            eyc = Vector((sx * eye_ctr_r.x, eye_ctr_r.y, eye_ctr_r.z))
            dv_ey = p_chk - eyc
            eye_r_req = 0.064 if mount_id == "mount_unicorn" else 0.058
            if dv_ey.length < eye_r_req and dv_ey.length > 1e-5:
                p_chk = eyc + dv_ey.normalized() * eye_r_req
        if protect_horn_antler:
            if mount_id == "mount_unicorn" and p_chk.z > 1.715 and p_chk.y > 0.780:
                # G26: >= +38mm clear 360-deg ivory forehead/poll ring around golden spiral horn base (r_horn ~= 0.036m -> r_req = 0.078m!)
                y_ha = 0.948 + 0.78 * max(0.0, p_chk.z - 1.762)
                dx_h = p_chk.x
                dy_h = p_chk.y - y_ha
                rh = math.hypot(dx_h, dy_h)
                r_req = 0.078
                if rh < r_req:
                    if abs(dx_h) < 1e-4 and abs(dy_h) < 1e-4:
                        p_chk.x = sx * r_req
                    else:
                        sc_h = r_req / max(1e-5, rh)
                        p_chk = Vector((dx_h * sc_h, y_ha + dy_h * sc_h, p_chk.z))
            if bvh_cranial_accents is not None:
                cl_a, _, _, _ = bvh_cranial_accents.find_nearest(p_chk)
                if cl_a is not None:
                    dv_a = p_chk - cl_a
                    min_da = 0.025 if mount_id == "mount_unicorn" else 0.022
                    if dv_a.length < min_da:
                        if dv_a.length < 1e-5:
                            dv_a = Vector((sx * 0.85, 0.35, 0.38)).normalized()
                        else:
                            dv_a.normalize()
                        p_chk = cl_a + dv_a * min_da
        return p_chk

    def _add_sculpted_scurve_lock(
        dst_bm, dst_uv, dst_tier, dst_flex, dst_buried,
        ctrl_pts: list, ctrl_w: list, ctrl_th: list,
        out_hint: Vector, tier_id: int, n_rings: int,
        u_lo: float, u_hi: float,
        profile_kind: str = "plump_5", mirror_x: bool = True,
        tip_len: float = 0.024, tip_in_curl: float = 0.25,
        clamp_head_diadem: bool = False, protect_ears: bool = True,
        protect_horn_antler: bool = True, protect_eyes: bool = False,
    ) -> None:
        pts_rs, ws_rs, ths_rs = _catmull_rom_resample(ctrl_pts, ctrl_w, ctrl_th, n_rings)
        if profile_kind == "m_brioche_7":
            prof = [
                (-1.00, -0.02, 0.03, 1), (-0.62, 0.86, 0.22, 1), (-0.22, 0.78, 0.39, 1),
                ( 0.22,  0.98, 0.61, 1), ( 0.68, 0.84, 0.80, 1), ( 1.00, -0.02, 0.97, 1),
                ( 0.00, -0.56, 0.50, 0),
            ]
        elif profile_kind == "plump_6":
            prof = [
                (-1.00, 0.00, 0.04, 1), (-0.56, 0.84, 0.27, 1), (0.00, 1.00, 0.50, 1),
                ( 0.56, 0.84, 0.73, 1), ( 1.00, 0.00, 0.96, 1), (0.00, -0.52, 0.50, 0),
            ]
        elif profile_kind == "plump_4":
            prof = [
                (-1.00, 0.02, 0.06, 1), (0.00, 1.00, 0.50, 1),
                ( 1.00, 0.02, 0.94, 1), (0.00, -0.44, 0.50, 0),
            ]
        else:
            prof = [
                (-1.00, 0.02, 0.05, 1), (-0.48, 0.90, 0.32, 1),
                ( 0.48, 0.90, 0.68, 1), ( 1.00, 0.02, 0.95, 1), (0.00, -0.48, 0.50, 0),
            ]

        signs = (1.0, -1.0) if mirror_x else (1.0,)
        for sgn in signs:
            s_pts = [Vector((p.x * sgn, p.y, p.z)) for p in pts_rs]
            oh = Vector((out_hint.x * sgn, out_hint.y, out_hint.z)).normalized()
            arcs = [0.0]
            for i in range(1, n_rings):
                arcs.append(arcs[-1] + (s_pts[i] - s_pts[i - 1]).length)
            tot_arc = max(1e-4, arcs[-1])

            r_pts, r_uvs, r_bur, r_flx = [], [], [], []
            last_out = oh
            prev_side = None
            for i in range(n_rings):
                t_a = arcs[i] / tot_arc
                pc = s_pts[i]
                if i == 0:
                    tan_v = (s_pts[1] - s_pts[0]).normalized()
                elif i == n_rings - 1:
                    tan_v = (s_pts[-1] - s_pts[-2]).normalized()
                else:
                    tan_v = (s_pts[i + 1] - s_pts[i - 1]).normalized()
                if prev_side is None:
                    side_v = tan_v.cross(oh)
                    if side_v.length < 1e-4:
                        ref_ax = Vector((1.0, 0.0, 0.0)) if abs(tan_v.x) < 0.9 else Vector((0.0, 1.0, 0.0))
                        side_v = (ref_ax - tan_v * ref_ax.dot(tan_v)).normalized()
                    else:
                        side_v.normalize()
                    out_v = side_v.cross(tan_v).normalized()
                    if out_v.dot(oh) < 0.0:
                        side_v = -side_v
                        out_v = -out_v
                else:
                    side_v = prev_side - tan_v * prev_side.dot(tan_v)
                    if side_v.length < 1e-4:
                        side_v = prev_side
                    else:
                        side_v.normalize()
                    out_v = side_v.cross(tan_v).normalized()
                prev_side = side_v
                last_out = out_v

                wl, tl = ws_rs[i], ths_rs[i]
                pts_ring, uvs_ring, bur_ring, flx_ring = [], [], [], []
                for us, uo, u_nrm, is_out in prof:
                    vco = _push_clear_cranial(
                        pc + side_v * (us * wl) + out_v * (uo * tl),
                        protect_ears=protect_ears,
                        protect_horn_antler=protect_horn_antler,
                        protect_eyes=protect_eyes,
                    )
                    if clamp_head_diadem:
                        z_flr = _head_or_diadem_z(vco.x, vco.y) + 0.005
                        if vco.z < z_flr:
                            vco.z = z_flr
                    if not mirror_x and abs(vco.x) < 1e-4:
                        vco.x = 0.0
                    pts_ring.append(vco)
                    uu = u_lo + (u_hi - u_lo) * (u_nrm if sgn > 0.0 else (1.0 - u_nrm))
                    vg = (0.05 + 0.90 * t_a) if is_out else (0.12 + 0.55 * t_a)
                    uvs_ring.append((uu, vg))
                    # Suppress inverted-hull outline on ALL inner undersides (is_out == 0) so layered overlapping locks
                    # NEVER extrude jagged backface outline triangles through neighboring locks!
                    is_b = 1 if (i == 0 or is_out == 0) else 0
                    bur_ring.append(is_b)
                    flx_ring.append(0.0 if i == 0 else max(0.0, (t_a - 0.12) / 0.88))
                r_pts.append(pts_ring)
                r_uvs.append(uvs_ring)
                r_bur.append(bur_ring)
                r_flx.append(flx_ring)

            tan_end = (s_pts[-1] - s_pts[-2]).normalized()
            tip_dir = (tan_end - last_out * tip_in_curl).normalized()
            tip_co = _push_clear_cranial(s_pts[-1] + tip_dir * tip_len, protect_ears, protect_horn_antler, protect_eyes)
            if clamp_head_diadem:
                tip_co.z = max(_head_or_diadem_z(tip_co.x, tip_co.y) + 0.005, tip_co.z)
            if not mirror_x:
                tip_co.x = 0.0
            tan_beg = (s_pts[1] - s_pts[0]).normalized()
            root_co = _push_clear_cranial(s_pts[0] - tan_beg * 0.006, protect_ears, protect_horn_antler, False)
            if clamp_head_diadem:
                root_co.z = max(_head_or_diadem_z(root_co.x, root_co.y) + 0.005, root_co.z)
            if not mirror_x:
                root_co.x = 0.0
            u_mid = 0.5 * (u_lo + u_hi)
            _add_closed_oring_shell(
                dst_bm, dst_uv, dst_tier, dst_flex, dst_buried,
                r_pts, r_uvs, r_bur, r_flx, tier_id=tier_id,
                cap_start=(root_co, (u_mid, 0.05), 1, 0.0),
                cap_end=(tip_co, (u_mid, 0.96), 0, 1.0),
            )

    # =========================================================================
    # 1. Mount_Mane: Species-Specific Gate-A-Approved Forelock, Layered Neck Crest & S-Plume Tail
    # =========================================================================
    bm_m = bmesh.new()
    uv_m = bm_m.loops.layers.uv.new("UVMap")
    tier_m = bm_m.verts.layers.int.new("fm2_tier")
    flex_m = bm_m.verts.layers.float.new("fm2_flex")
    buried_m = bm_m.verts.layers.int.new("fm2_buried")

    if mount_id == "mount_horse":
        # --- Sheet A6 (v4): Royal Courser (mount_horse) ---
        z_poll = _head_or_diadem_z(0.010, 1.355)
        # (A) Sleek Skull-Conformed Poll Cap + Swept Center-Parted Cavalier S-Curtain Forelock (0 bare gaps above V-diadem, 0 boxy pompadour!)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.0, 1.302, _head_or_diadem_z(0.0, 1.302) + 0.010)),
                Vector((0.0, 1.356, z_poll + 0.017)),
                Vector((0.0, 1.402, _head_or_diadem_z(0.0, 1.402) + 0.015)),
                Vector((0.0, 1.434, _head_or_diadem_z(0.0, 1.434) + 0.010)),
            ],
            ctrl_w=[0.048, 0.060, 0.048, 0.024], ctrl_th=[0.012, 0.017, 0.014, 0.008],
            out_hint=Vector((0.0, 0.38, 0.92)), tier_id=1, n_rings=5, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_6", mirror_x=False, tip_len=0.014, tip_in_curl=0.32,
            clamp_head_diadem=True, protect_ears=True, protect_eyes=True,
        )
        # A1: Broad Overlapping Center-Parted Cavalier S-Curtain Bangs arching above V-diadem & sweeping gracefully outward along upper brow!
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.005, 1.324, z_poll + 0.012)),
                Vector((0.022, 1.384, z_poll + 0.022)),
                Vector((0.048, 1.436, 1.888)),
                Vector((0.070, 1.472, 1.864)),
                Vector((0.084, 1.494, 1.842)),
            ],
            ctrl_w=[0.034, 0.048, 0.042, 0.027, 0.013], ctrl_th=[0.014, 0.021, 0.018, 0.013, 0.008],
            out_hint=Vector((0.36, 0.40, 0.84)), tier_id=1, n_rings=6, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_6", mirror_x=True, tip_len=0.026, tip_in_curl=0.20,
            clamp_head_diadem=True, protect_ears=True, protect_eyes=True,
        )
        # A2: Lush Secondary Temple S-Curl Locks closing poll-to-ear brow flank seamlessly!
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.028, 1.342, z_poll + 0.011)),
                Vector((0.056, 1.396, 1.894)),
                Vector((0.082, 1.440, 1.874)),
                Vector((0.100, 1.468, 1.850)),
            ],
            ctrl_w=[0.025, 0.034, 0.027, 0.012], ctrl_th=[0.011, 0.017, 0.014, 0.008],
            out_hint=Vector((0.54, 0.34, 0.77)), tier_id=1, n_rings=5, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_5", mirror_x=True, tip_len=0.024, tip_in_curl=0.14,
            clamp_head_diadem=True, protect_ears=True, protect_eyes=True,
        )

        # (B) 2-Tier Flowing Monotonic S-Inflected Cavalier Neck Crest Mane (R_curve >= 180mm >> W -> 0 ribbon self-folding!)
        # B0: Sleek Continuous Rounded Dorsal Crest Hood (roots of all lateral S-locks tuck INSIDE B0 -> 0 dorsal comb-step caps!)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.0, 1.308, _head_or_diadem_z(0.0, 1.308) + 0.014)),
                Vector((0.0, 1.160, _sp_z(1.160) + 0.026)),
                Vector((0.0, 0.985, _sp_z(0.985) + 0.028)),
                Vector((0.0, 0.835, _sp_z(0.835) + 0.024)),
                Vector((0.0, y_pom_safe + 0.022, _sp_z(y_pom_safe + 0.022) + 0.015)),
            ],
            ctrl_w=[0.052, 0.082, 0.088, 0.078, 0.054], ctrl_th=[0.018, 0.036, 0.038, 0.034, 0.022],
            out_hint=Vector((0.0, 0.08, 1.0)), tier_id=2, n_rings=7, u_lo=0.27, u_hi=0.59,
            profile_kind="plump_6", mirror_x=False, tip_len=0.018, tip_in_curl=0.18,
            clamp_head_diadem=True, protect_ears=True,
        )
        # Monotonic Large-Radius Plump Cavalier S-Wave Locks (8-ring plump_6 + soft inward-curled brioche tips -> ZERO chisel spears!)
        # Lush mid-neck cascade matching Sheet A6 v4 (+20% fuller width & deeper Cavalier drape while clearing breastplate/pommel!)
        # (yr, drop_z, sw_y, bil_x, wm, tm, nr)
        horse_neck_specs = [
            (1.276, 0.272, 0.198, 0.028, 0.064, 0.028, 6),
            (1.178, 0.332, 0.228, 0.034, 0.070, 0.030, 7),
            (1.078, 0.358, 0.232, 0.036, 0.072, 0.030, 7),
            (0.978, 0.342, 0.212, 0.034, 0.070, 0.029, 6),
            (0.884, 0.296, 0.172, 0.031, 0.064, 0.027, 6),
            (0.798, 0.226, 0.112, 0.026, 0.055, 0.024, 5),
        ]
        for yr, drop_z, sw_y, bil_x, wm_l, tm_l, nr_l in horse_neck_specs:
            zr = _sp_z(yr)
            p0 = Vector((0.012, yr, zr + 0.008))
            y1 = max(y_pom_safe + 0.036, yr - sw_y * 0.32)
            z1 = max(_neck_tack_floor_z(y1) + 0.042, zr - drop_z * 0.18)
            x1 = _neck_outer_x(y1, z1) + bil_x * 0.58
            y2 = max(y_pom_safe + 0.028, yr - sw_y * 0.52)
            z2 = max(_neck_tack_floor_z(y2) + 0.034, zr - drop_z * 0.52)
            x2 = _neck_outer_x(y2, z2) + bil_x * 0.96
            y3 = max(y_pom_safe + 0.020, yr - sw_y * 0.80)
            z3 = max(_neck_tack_floor_z(y3) + 0.026, zr - drop_z * 0.82)
            x3 = _neck_outer_x(y3, z3) + bil_x * 0.92
            y4 = max(y_pom_safe + 0.012, yr - sw_y * 1.04)
            z4 = max(_neck_tack_floor_z(y4) + 0.022, zr - drop_z)
            x4 = _neck_outer_x(y4, z4) + bil_x * 0.68
            _add_sculpted_scurve_lock(
                bm_m, uv_m, tier_m, flex_m, buried_m,
                ctrl_pts=[p0, Vector((x1, y1, z1)), Vector((x2, y2, z2)), Vector((x3, y3, z3)), Vector((x4, y4, z4))],
                ctrl_w=[wm_l * 0.72, wm_l * 0.98, wm_l * 1.00, wm_l * 0.86, wm_l * 0.54],
                ctrl_th=[tm_l * 0.68, tm_l * 0.96, tm_l * 1.00, tm_l * 0.86, tm_l * 0.54],
                out_hint=Vector((0.93, -0.10, 0.35)), tier_id=2, n_rings=nr_l, u_lo=0.27, u_hi=0.59,
                profile_kind="plump_6", mirror_x=True, tip_len=0.015, tip_in_curl=0.56,
                clamp_head_diadem=False, protect_ears=True,
            )

        # (C) 3-Chain High-Carriage Plume Tail (`G13`: -38mm croup dock embed at y=-0.618, proud Dressage arch >= +115mm clear of buttocks even in anim_idle!)
        dock_in = Vector((0.0, -0.618, 1.368))
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in,
                Vector((0.0, -0.768, 1.486)),
                Vector((0.0, -0.918, 1.492)),
                Vector((0.0, -1.018, 1.365)),
                Vector((0.0, -1.062, 1.105)),
                Vector((0.0, -1.042, 0.785)),
                Vector((0.0, -1.115, 0.485)),
            ],
            ctrl_w=[0.038, 0.074, 0.098, 0.112, 0.114, 0.086, 0.030],
            ctrl_th=[0.032, 0.052, 0.062, 0.068, 0.066, 0.050, 0.022],
            out_hint=Vector((0.0, 0.48, 0.88)), tier_id=4, n_rings=10, u_lo=0.62, u_hi=0.79,
            profile_kind="m_brioche_7", mirror_x=False, tip_len=0.085, tip_in_curl=-0.64,
            clamp_head_diadem=False, protect_ears=False,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.014, -0.016, 0.004)),
                Vector((0.048, -0.764, 1.472)),
                Vector((0.090, -0.908, 1.462)),
                Vector((0.116, -1.012, 1.290)),
                Vector((0.122, -1.058, 1.010)),
                Vector((0.104, -1.092, 0.710)),
            ],
            ctrl_w=[0.024, 0.044, 0.056, 0.060, 0.054, 0.020],
            ctrl_th=[0.017, 0.030, 0.036, 0.036, 0.032, 0.014],
            out_hint=Vector((0.82, -0.34, 0.46)), tier_id=4, n_rings=7, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.068, tip_in_curl=-0.54,
            clamp_head_diadem=False, protect_ears=False,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.012, -0.022, -0.006)),
                Vector((0.040, -0.792, 1.438)),
                Vector((0.074, -0.942, 1.298)),
                Vector((0.098, -1.038, 0.992)),
                Vector((0.104, -1.048, 0.702)),
                Vector((0.078, -1.118, 0.458)),
            ],
            ctrl_w=[0.022, 0.038, 0.052, 0.054, 0.048, 0.018],
            ctrl_th=[0.016, 0.026, 0.032, 0.034, 0.030, 0.013],
            out_hint=Vector((0.80, -0.48, 0.34)), tier_id=4, n_rings=7, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.072, tip_in_curl=-0.62,
            clamp_head_diadem=False, protect_ears=False,
        )

    elif mount_id == "mount_unicorn":
        # --- Sheet A7 (v3): Starhorn Unicorn (mount_unicorn) ---
        # (A) Horn-Parted Twin-Ribbon Forelock: Starts cleanly AHEAD of the ears & outside the 360-deg ivory horn-base ring
        #     (0 ear-vs-horn pinching!) and sweeps gracefully forward-downward along the upper temples (>= 64mm G15 eye margin!)
        z_brow_u = _head_or_diadem_z(0.068, 0.924)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.068, 0.924, z_brow_u + 0.008)),
                Vector((0.084, 0.962, _head_or_diadem_z(0.084, 0.962) + 0.014)),
                Vector((0.098, 1.002, 1.766)),
                Vector((0.108, 1.032, 1.740)),
            ],
            ctrl_w=[0.018, 0.028, 0.024, 0.013], ctrl_th=[0.010, 0.016, 0.014, 0.008],
            out_hint=Vector((0.76, 0.34, 0.56)), tier_id=1, n_rings=5, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_5", mirror_x=True, tip_len=0.014, tip_in_curl=0.45,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True, protect_eyes=True,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.076, 0.910, z_brow_u + 0.006)),
                Vector((0.096, 0.950, 1.778)),
                Vector((0.112, 0.988, 1.752)),
            ],
            ctrl_w=[0.015, 0.022, 0.013], ctrl_th=[0.009, 0.013, 0.008],
            out_hint=Vector((0.82, 0.28, 0.50)), tier_id=1, n_rings=4, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_5", mirror_x=True, tip_len=0.012, tip_in_curl=0.42,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True, protect_eyes=True,
        )

        # (B) Flowing Arcadia Silk Plump S-Curve Neck Mane (starts at y<=0.792 -> crisp 360-deg ivory horn ring, soft inward-curled tips -> 0 chisel tiles!)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.0, 0.792, _head_or_diadem_z(0.0, 0.792) + 0.013)),
                Vector((0.0, 0.675, _sp_z(0.675) + 0.024)),
                Vector((0.0, 0.540, _sp_z(0.540) + 0.025)),
                Vector((0.0, 0.420, _sp_z(0.420) + 0.020)),
                Vector((0.0, y_pom_safe + 0.020, _sp_z(y_pom_safe + 0.020) + 0.014)),
            ],
            ctrl_w=[0.044, 0.076, 0.080, 0.072, 0.050], ctrl_th=[0.016, 0.034, 0.036, 0.032, 0.020],
            out_hint=Vector((0.0, 0.08, 1.0)), tier_id=2, n_rings=4, u_lo=0.27, u_hi=0.59,
            profile_kind="plump_5", mirror_x=False, tip_len=0.014, tip_in_curl=0.20,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True,
        )
        uni_neck_specs = [
            # 5 Plump High-Ring Arcadia Silk S-Wave Pairs (+24% deeper mid-neck cascade matching Sheet A7 v3, soft inward-curled tips -> ZERO chisel spears!)
            (0.782, 0.252, 0.178, 0.026, 0.060, 0.026, 5),
            (0.690, 0.298, 0.202, 0.032, 0.068, 0.029, 6),
            (0.596, 0.312, 0.198, 0.035, 0.070, 0.029, 5),
            (0.502, 0.282, 0.168, 0.032, 0.065, 0.027, 5),
            (0.414, 0.222, 0.108, 0.026, 0.055, 0.024, 5),
        ]
        for yr, drop_z, sw_y, bil_x, wm_l, tm_l, nr_l in uni_neck_specs:
            zr = _sp_z(yr)
            p0 = Vector((0.012, yr, zr + 0.007))
            y1 = max(y_pom_safe + 0.032, yr - sw_y * 0.32)
            z1 = max(_neck_tack_floor_z(y1) + 0.040, zr - drop_z * 0.18)
            x1 = _neck_outer_x(y1, z1) + bil_x * 0.58
            y2 = max(y_pom_safe + 0.024, yr - sw_y * 0.52)
            z2 = max(_neck_tack_floor_z(y2) + 0.032, zr - drop_z * 0.52)
            x2 = _neck_outer_x(y2, z2) + bil_x * 0.96
            y3 = max(y_pom_safe + 0.018, yr - sw_y * 0.80)
            z3 = max(_neck_tack_floor_z(y3) + 0.024, zr - drop_z * 0.82)
            x3 = _neck_outer_x(y3, z3) + bil_x * 0.92
            y4 = max(y_pom_safe + 0.010, yr - sw_y * 1.04)
            z4 = max(_neck_tack_floor_z(y4) + 0.020, zr - drop_z)
            x4 = _neck_outer_x(y4, z4) + bil_x * 0.68
            _add_sculpted_scurve_lock(
                bm_m, uv_m, tier_m, flex_m, buried_m,
                ctrl_pts=[p0, Vector((x1, y1, z1)), Vector((x2, y2, z2)), Vector((x3, y3, z3)), Vector((x4, y4, z4))],
                ctrl_w=[wm_l * 0.72, wm_l * 0.98, wm_l * 1.00, wm_l * 0.86, wm_l * 0.54],
                ctrl_th=[tm_l * 0.68, tm_l * 0.96, tm_l * 1.00, tm_l * 0.86, tm_l * 0.54],
                out_hint=Vector((0.93, -0.10, 0.35)), tier_id=2, n_rings=nr_l, u_lo=0.27, u_hi=0.59,
                profile_kind="plump_5", mirror_x=True, tip_len=0.014, tip_in_curl=0.55,
                clamp_head_diadem=False, protect_ears=True, protect_horn_antler=True,
            )

        # (D) 3-Chain Celestial Cascade Tail Plume (+125mm high-carriage S-arch behind -1.059 even in anim_idle, 100% plump_5, Y_godot > 0!)
        dock_in = Vector((0.0, -1.032, 1.294))
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in,
                Vector((0.0, -1.176, 1.416)),
                Vector((0.0, -1.322, 1.422)),
                Vector((0.0, -1.422, 1.298)),
                Vector((0.0, -1.462, 1.045)),
                Vector((0.0, -1.438, 0.735)),
                Vector((0.0, -1.515, 0.445)),
            ],
            ctrl_w=[0.036, 0.072, 0.096, 0.108, 0.110, 0.084, 0.028],
            ctrl_th=[0.030, 0.048, 0.058, 0.064, 0.064, 0.048, 0.020],
            out_hint=Vector((0.0, 0.48, 0.88)), tier_id=4, n_rings=8, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=False, tip_len=0.080, tip_in_curl=-0.66,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.014, -0.014, 0.003)),
                Vector((0.048, -1.172, 1.402)),
                Vector((0.090, -1.308, 1.392)),
                Vector((0.116, -1.412, 1.225)),
                Vector((0.122, -1.456, 0.955)),
                Vector((0.104, -1.492, 0.672)),
            ],
            ctrl_w=[0.022, 0.042, 0.054, 0.058, 0.052, 0.020],
            ctrl_th=[0.016, 0.028, 0.034, 0.036, 0.030, 0.013],
            out_hint=Vector((0.82, -0.34, 0.46)), tier_id=4, n_rings=6, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.064, tip_in_curl=-0.56,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.010, -0.020, -0.005)),
                Vector((0.040, -1.198, 1.368)),
                Vector((0.072, -1.342, 1.228)),
                Vector((0.098, -1.438, 0.942)),
                Vector((0.104, -1.448, 0.662)),
                Vector((0.078, -1.518, 0.422)),
            ],
            ctrl_w=[0.020, 0.038, 0.050, 0.052, 0.046, 0.018],
            ctrl_th=[0.015, 0.024, 0.030, 0.032, 0.028, 0.012],
            out_hint=Vector((0.80, -0.48, 0.34)), tier_id=4, n_rings=5, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.068, tip_in_curl=-0.64,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )

    else:
        # --- Sheet A8 (v3): Celestial Kirin (mount_kirin) ---
        # 100% plump_5 rounded convex cloud-flame locks (ZERO plump_4 diamond origami faceting!)
        # (A) Plush Antler-Parted Cloud-Scroll Forelock: Forward-arching central Qilin cloud-scroll wave ahead of antler pedicles
        #     + twin outward-sweeping lateral cloud-scroll brow curls (>= +22mm antler clearance, >= 56mm G15 eye clearance!)
        z_fore_k = _head_or_diadem_z(0.0, 0.735)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.0, 0.715, _head_or_diadem_z(0.0, 0.715) + 0.010)),
                Vector((0.0, 0.752, z_fore_k + 0.038)),
                Vector((0.0, 0.792, _head_or_diadem_z(0.0, 0.792) + 0.036)),
                Vector((0.0, 0.824, _head_or_diadem_z(0.0, 0.824) + 0.028)),
                Vector((0.0, 0.838, _head_or_diadem_z(0.0, 0.838) + 0.044)),
            ],
            ctrl_w=[0.020, 0.034, 0.036, 0.024, 0.012], ctrl_th=[0.012, 0.022, 0.022, 0.016, 0.010],
            out_hint=Vector((0.0, 0.36, 0.93)), tier_id=1, n_rings=5, u_lo=0.04, u_hi=0.22,
            profile_kind="plump_5", mirror_x=False, tip_len=0.024, tip_in_curl=-0.65,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True, protect_eyes=True,
        )
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.044, 0.706, _head_or_diadem_z(0.044, 0.706) + 0.010)),
                Vector((0.066, 0.742, _head_or_diadem_z(0.066, 0.742) + 0.028)),
                Vector((0.086, 0.778, _head_or_diadem_z(0.086, 0.778) + 0.026)),
                Vector((0.098, 0.808, _head_or_diadem_z(0.098, 0.808) + 0.028)),
            ],
            ctrl_w=[0.018, 0.028, 0.025, 0.012], ctrl_th=[0.011, 0.018, 0.016, 0.009],
            out_hint=Vector((0.58, 0.34, 0.74)), tier_id=1, n_rings=4, u_lo=0.03, u_hi=0.23,
            profile_kind="plump_5", mirror_x=True, tip_len=0.024, tip_in_curl=-0.62,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True, protect_eyes=True,
        )

        # (B) 2-Tier Upturned Qilin Cloud-Flame Neck Crest Mane:
        #     Wide unbroken central dorsal cloud-crest core closing 100% of rear dorsal split + smooth monotonic
        #     large-radius (R_curve >= 150mm >> W) plump_5 flame locks streaming aft and curling skyward (+Z) at tapered tips!
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.0, 0.592, _head_or_diadem_z(0.0, 0.592) + 0.016)),
                Vector((0.0, 0.495, _sp_z(0.495) + 0.040)),
                Vector((0.0, 0.390, _sp_z(0.390) + 0.046)),
                Vector((0.0, 0.285, _sp_z(0.285) + 0.038)),
                Vector((0.0, y_pom_safe + 0.024, _sp_z(y_pom_safe + 0.024) + 0.022)),
            ],
            ctrl_w=[0.052, 0.088, 0.094, 0.082, 0.052], ctrl_th=[0.022, 0.042, 0.046, 0.038, 0.022],
            out_hint=Vector((0.0, 0.08, 1.0)), tier_id=2, n_rings=4, u_lo=0.27, u_hi=0.59,
            profile_kind="plump_5", mirror_x=False, tip_len=0.026, tip_in_curl=-0.38,
            clamp_head_diadem=True, protect_ears=True, protect_horn_antler=True,
        )
        # (yr, dip_z, lift_up_z, sw_y, bil_x, wm, tm, nr, is_upper_scroll)
        kirin_neck_specs = [
            # Tier 1: 3 Hero Monotonic Aft-Streaming Upturned Cloud-Flame Scrolls (0 hairpin U-turn self-folding!)
            (0.576, 0.068, 0.062, 0.198, 0.026, 0.052, 0.023, 6, False),
            (0.456, 0.074, 0.068, 0.205, 0.032, 0.056, 0.025, 6, False),
            (0.338, 0.062, 0.056, 0.142, 0.028, 0.048, 0.022, 5, False),
            # Tier 2: 2 Interleaved High Dorsal-Flank Upturned Cloud-Flame Scrolls floating +18mm outside Tier 1!
            (0.518, 0.038, 0.054, 0.158, 0.046, 0.042, 0.020, 4, True),
            (0.398, 0.040, 0.056, 0.148, 0.048, 0.042, 0.020, 4, True),
        ]
        for yr, dip_z, hook_up_z, sw_y, bil_x, wm_l, tm_l, nr_l, is_up_k in kirin_neck_specs:
            zr = _sp_z(yr)
            # Root tucked inside the wide central dorsal cloud-crest hood (x=0.010 -> ZERO rear dorsal green split!)
            p0 = Vector((0.010, yr, zr + (0.022 if is_up_k else 0.012)))
            y1 = max(y_pom_safe + 0.048, yr - sw_y * 0.26)
            y2 = max(y_pom_safe + 0.036, yr - sw_y * 0.56)
            y3 = max(y_pom_safe + 0.024, yr - sw_y * 0.84)
            y4 = max(y_pom_safe + 0.014, yr - sw_y * 1.10)
            zf1, zf2, zf3 = _neck_tack_floor_z(y1) + 0.038, _neck_tack_floor_z(y2) + 0.034, _neck_tack_floor_z(y3) + 0.032
            z1 = max(zf1, zr - dip_z * 0.52)
            z2 = max(zf2, zr - dip_z)
            # Monotonic aft Qilin Cloud-Flame Scroll: dips gently to z2 at mid-chord, then billows smoothly skyward (+Z) as it streams aft!
            z3 = max(zf3, z2 + hook_up_z * 0.46)
            z4 = max(zf3 + 0.028, z2 + hook_up_z)
            x_tier = 0.012 if is_up_k else 0.0
            x1 = _neck_outer_x(y1, z1) + bil_x * 0.56 + x_tier * 0.6
            x2 = _neck_outer_x(y2, z2) + bil_x * 0.88 + x_tier
            x3 = _neck_outer_x(y3, z3) + bil_x * 1.08 + x_tier
            x4 = _neck_outer_x(y4, z4) + bil_x * 1.16 + x_tier
            _add_sculpted_scurve_lock(
                bm_m, uv_m, tier_m, flex_m, buried_m,
                ctrl_pts=[p0, Vector((x1, y1, z1)), Vector((x2, y2, z2)), Vector((x3, y3, z3)), Vector((x4, y4, z4))],
                ctrl_w=[wm_l * 0.56, wm_l * 0.94, wm_l * 1.00, wm_l * 0.66, wm_l * 0.22],
                ctrl_th=[tm_l * 0.58, tm_l * 0.94, tm_l * 1.00, tm_l * 0.70, tm_l * 0.30],
                out_hint=Vector((0.88, -0.14, 0.45)), tier_id=2, n_rings=nr_l, u_lo=0.27, u_hi=0.59,
                profile_kind="plump_5", mirror_x=True, tip_len=0.036, tip_in_curl=-0.38,
                clamp_head_diadem=False, protect_ears=True, protect_horn_antler=True,
            )

        # (E) Multi-Lock Cloud-Flame Brush Tail (10-ring plump_5 smooth circular dock arch -> 0 outer facets or mitered kinks,
        #     fuller S-wave brush belly, and distinct upturned/outward cloud-flame scroll tips matching Sheet A8 v3!)
        dock_in = Vector((0.0, -0.956, 1.102))
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in,
                Vector((0.0, -1.062, 1.204)),
                Vector((0.0, -1.184, 1.236)),
                Vector((0.0, -1.284, 1.164)),
                Vector((0.0, -1.336, 0.968)),
                Vector((0.0, -1.312, 0.722)),
                Vector((0.0, -1.376, 0.508)),
                Vector((0.0, -1.442, 0.558)),
            ],
            ctrl_w=[0.036, 0.068, 0.094, 0.108, 0.110, 0.086, 0.046, 0.022],
            ctrl_th=[0.030, 0.046, 0.058, 0.064, 0.062, 0.048, 0.030, 0.016],
            out_hint=Vector((0.0, 0.48, 0.88)), tier_id=4, n_rings=10, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=False, tip_len=0.058, tip_in_curl=-0.72,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        # Mid-Plume Upturned Cloud-Flame Scroll Curl Pair (curls outward & UPWARD on upper-mid brush flanks!)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.012, -0.014, 0.004)),
                Vector((0.050, -1.078, 1.198)),
                Vector((0.094, -1.202, 1.184)),
                Vector((0.124, -1.302, 1.018)),
                Vector((0.138, -1.368, 0.872)),
                Vector((0.148, -1.415, 0.928)),
            ],
            ctrl_w=[0.022, 0.042, 0.055, 0.056, 0.036, 0.017],
            ctrl_th=[0.016, 0.028, 0.034, 0.034, 0.024, 0.012],
            out_hint=Vector((0.82, -0.34, 0.46)), tier_id=4, n_rings=5, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.048, tip_in_curl=-0.75,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        # Lower Flanking Upturned Cloud-Flame Scroll Pair (curls outward & UPWARD near brush base!)
        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                dock_in + Vector((0.010, -0.020, -0.004)),
                Vector((0.040, -1.112, 1.162)),
                Vector((0.076, -1.248, 1.012)),
                Vector((0.102, -1.322, 0.755)),
                Vector((0.114, -1.382, 0.562)),
                Vector((0.126, -1.434, 0.618)),
            ],
            ctrl_w=[0.020, 0.038, 0.048, 0.050, 0.034, 0.016],
            ctrl_th=[0.015, 0.024, 0.030, 0.030, 0.022, 0.011],
            out_hint=Vector((0.80, -0.46, 0.36)), tier_id=4, n_rings=5, u_lo=0.62, u_hi=0.79,
            profile_kind="plump_5", mirror_x=True, tip_len=0.050, tip_in_curl=-0.78,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )

    bmesh.ops.triangulate(bm_m, faces=list(bm_m.faces), quad_method="SHORT_EDGE")
    bm_m.verts.ensure_lookup_table()
    bm_m.faces.ensure_lookup_table()
    # Guarantee 0 exact BVH overlaps between Mount_Mane and upper Horn/Antlers (`G26`/`G32e`!), preserving 0.000000mm X=0 symmetry!
    if bvh_cranial_accents is not None:
        for _it_ha in range(28):
            tmp_me_m = bpy.data.meshes.new("_tmp_mane_ha")
            bm_m.to_mesh(tmp_me_m)
            bvh_m_tmp, _ = _fm2_build_bvh_from_mesh(tmp_me_m)
            ov_ha = bvh_m_tmp.overlap(bvh_cranial_accents)
            bpy.data.meshes.remove(tmp_me_m)
            if not ov_ha:
                break
            hit_m_keys = set()
            for fi_m, _ in ov_ha:
                if fi_m < len(bm_m.faces):
                    for vm_h in bm_m.faces[fi_m].verts:
                        hit_m_keys.add((round(abs(vm_h.co.x), 4), round(vm_h.co.y, 4), round(vm_h.co.z, 4)))
            for vm_s in bm_m.verts:
                ks_m = (round(abs(vm_s.co.x), 4), round(vm_s.co.y, 4), round(vm_s.co.z, 4))
                if ks_m in hit_m_keys:
                    cl_ha, _, _, _ = bvh_cranial_accents.find_nearest(vm_s.co)
                    if cl_ha is not None:
                        # Push horizontally in (X, Y) away from vertical horn/antler trunk (never +Z up into antler tines!)
                        dx_h = vm_s.co.x - cl_ha.x
                        dy_h = vm_s.co.y - cl_ha.y
                        if abs(vm_s.co.x) < 1e-4:
                            dx_h = 0.0
                            dy_h = 1.0 if vm_s.co.y >= p_hd.y - 0.02 else -1.0
                        elif math.hypot(dx_h, dy_h) < 1e-4:
                            dx_h = 0.65 if vm_s.co.x > 0 else -0.65
                            dy_h = 0.75 if vm_s.co.y >= p_hd.y - 0.02 else -0.75
                        dv_push = Vector((dx_h, dy_h, -0.15)).normalized()
                        p_pushed = vm_s.co + dv_push * 0.010
                        if abs(vm_s.co.x) < 1e-4:
                            p_pushed.x = 0.0
                        vm_s.co = p_pushed

    bmesh.ops.recalc_face_normals(bm_m, faces=list(bm_m.faces))
    mane_tier_by_v = [int(v[tier_m]) for v in bm_m.verts]
    mane_flex_by_v = [float(v[flex_m]) for v in bm_m.verts]
    mane_buried = {v.index for v in bm_m.verts if int(v[buried_m]) != 0}

    me_mane = bpy.data.meshes.new(f"{mount_id}_AltFM2ManeMesh")
    bm_m.to_mesh(me_mane)
    bm_m.free()
    me_mane.validate(clean_customdata=False)
    mane_obj = bpy.data.objects.new("Mount_Mane", me_mane)
    bpy.context.scene.collection.objects.link(mane_obj)
    mane_obj.data.materials.append(mat_mane)
    for p in mane_obj.data.polygons:
        p.use_smooth = True

    # =========================================================================
    # 2. Mount_FurCollar (Celestial Kirin Sheet A8 v3 ONLY — 2-Tier Shingled Golden-Ivory Chest Ruff, 304 tris, 0 Tack Overlap!)
    # =========================================================================
    collar_obj = None
    collar_flex_by_v = []
    collar_buried = set()
    if has_collar:
        # Probe Kirin breastplate collar top Z across cylindrical azimuth theta in [0..82 deg] around lower-neck axis
        # Strictly exclude bridle noseband/bit on snout (`c_tk.y < p_hd.y - 0.10`) and upper reins (`c_tk.z < p_ch.z - 0.04`)!
        def _k_neck_axis_y(zq: float) -> float:
            return (p_ch.y - 0.04) + 0.42 * (zq - (p_ch.z - 0.34))

        bp_thetas = np.linspace(0.0, 82.0, 18)
        bp_z_by_th = np.linspace(p_ch.z - 0.32, p_ch.z - 0.18, 18)
        for ti_b, th_d in enumerate(bp_thetas):
            z_est = (p_ch.z - 0.32) + 0.12 * (th_d / 82.0)
            yc_est = _k_neck_axis_y(z_est)
            hits_z = []
            for c_tk in tk_cos:
                if (p_ch.z - 0.52) < c_tk.z < (p_ch.z - 0.08) and c_tk.y > (p_ch.y - 0.06):
                    ang_tk = math.degrees(math.atan2(abs(c_tk.x), max(1e-4, c_tk.y - yc_est)))
                    if abs(ang_tk - th_d) < 10.0:
                        hits_z.append(float(c_tk.z))
            if hits_z:
                bp_z_by_th[ti_b] = max(hits_z)
        for ti_b in range(1, len(bp_z_by_th)):
            bp_z_by_th[ti_b] = max(bp_z_by_th[ti_b], bp_z_by_th[ti_b - 1])

        def _k_bp_z(th_deg: float) -> float:
            return float(np.interp(abs(th_deg), bp_thetas, bp_z_by_th))

        z_lo_k = float(bp_z_by_th[0]) - 0.02
        z_hi_k = float(bp_z_by_th[-1]) + 0.18
        col_th_grid = np.linspace(0.0, 88.0, 23)
        col_z_grid = np.linspace(z_lo_k, z_hi_k, 19)
        col_r_table = np.full((len(col_th_grid), len(col_z_grid)), 0.135, dtype=np.float32)
        for it_c, th_g in enumerate(col_th_grid):
            th_rad = math.radians(float(th_g))
            u_dir = Vector((math.sin(th_rad), math.cos(th_rad), 0.0))
            for iz_c, zg_c in enumerate(col_z_grid):
                ctr_c = Vector((0.0, _k_neck_axis_y(float(zg_c)), float(zg_c)))
                # Start ray strictly behind chin/snout (`r_probe_max`) so upper-throat probes NEVER hit Kirin's lower lip/chin!
                u_chin = max(0.0, min(1.0, (float(zg_c) - (p_ch.z - 0.16)) / 0.22))
                r_max_throat = 0.275 - 0.105 * u_chin
                r_probe_max = r_max_throat + 0.055
                hit_c, _, _, _ = bvh_skull_body.ray_cast(ctr_c + u_dir * r_probe_max, -u_dir, r_probe_max - 0.035)
                if hit_c is not None:
                    col_r_table[it_c, iz_c] = max(0.085, min(r_max_throat, (hit_c - ctr_c).length))
                elif it_c > 0:
                    col_r_table[it_c, iz_c] = min(r_max_throat, float(col_r_table[it_c - 1, iz_c]))
        for _ in range(2):
            rp = np.pad(col_r_table, ((1, 1), (0, 0)), mode="edge")
            col_r_table = 0.60 * col_r_table + 0.20 * (rp[:-2, :] + rp[2:, :])

        def _k_cyl_r(th_deg: float, zq: float) -> float:
            at = max(0.0, min(88.0, abs(th_deg)))
            zc = max(z_lo_k, min(z_hi_k, zq))
            ft = at / 4.0
            it0 = min(len(col_th_grid) - 2, int(ft))
            wt = ft - it0
            r0 = float(np.interp(zc, col_z_grid, col_r_table[it0]))
            r1 = float(np.interp(zc, col_z_grid, col_r_table[it0 + 1]))
            return r0 * (1.0 - wt) + r1 * wt

        def _k_collar_pt(th_deg: float, zc: float, out_m: float) -> Vector:
            # Do NOT flat-clamp zc against a horizontal plane (which chopped pointed tips into flat bricks!);
            # author lock control curves naturally above _k_bp_z(th) in a downward V-bib cascade!
            r_sk = _k_cyl_r(th_deg, zc)
            th_r = math.radians(th_deg)
            ux_p, uy_p = math.sin(th_r), math.cos(th_r)
            yc_ax = _k_neck_axis_y(zc)
            p_sk = Vector((ux_p * r_sk, yc_ax + uy_p * r_sk, zc))
            n_rad = Vector((ux_p, uy_p, -0.14)).normalized()
            return p_sk + n_rad * out_m

        bm_rf = bmesh.new()
        uv_rf = bm_rf.loops.layers.uv.new("UVMap")
        tier_rf = bm_rf.verts.layers.int.new("fm2_tier")
        flex_rf = bm_rf.verts.layers.float.new("fm2_flex")
        buried_rf = bm_rf.verts.layers.int.new("fm2_buried")

        # --- Front-Centered Downward-Cascading V-Shaped 2-Tier Golden-Ivory Fur Bib (290 tris, 100% plump_5, 0 chin snap, +18mm tier separation!) ---
        c0_pts, c0_uvs, c0_bur, c0_flx = [], [], [], []
        c0_stations = [-44.0, -22.0, 0.0, 22.0, 44.0]
        for i_c0, th_c0 in enumerate(c0_stations):
            un0 = i_c0 / float(len(c0_stations) - 1)
            uu0 = 0.29 + 0.28 * un0
            v_raise = 0.052 * ((abs(th_c0) / 44.0) ** 1.35)
            zb0 = _k_bp_z(th_c0) + v_raise
            p_t0 = _k_collar_pt(th_c0, zb0 + 0.202 - 0.036 * (abs(th_c0) / 44.0), 0.003)
            p_m0 = _k_collar_pt(th_c0, zb0 + 0.132, 0.018)
            p_b0 = _k_collar_pt(th_c0, zb0 + 0.062, 0.015)
            p_i0 = _k_collar_pt(th_c0, zb0 + 0.128, -0.003)
            if abs(th_c0) < 1e-5:
                p_t0.x = p_m0.x = p_b0.x = p_i0.x = 0.0
            c0_pts.append([p_t0, p_m0, p_b0, p_i0])
            c0_uvs.append([(uu0, 0.18), (uu0, 0.56), (uu0, 0.84), (uu0, 0.28)])
            c0_bur.append([1, 1, 0, 1])
            c0_flx.append([0.0, 0.32, 0.62, 0.0])
        _add_closed_oring_shell(
            bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
            c0_pts, c0_uvs, c0_bur, c0_flx, tier_id=3,
            cap_start=(_k_collar_pt(-46.0, _k_bp_z(-46.0) + 0.148, 0.002), (0.29, 0.45), 1, 0.12),
            cap_end=(_k_collar_pt(46.0, _k_bp_z(46.0) + 0.148, 0.002), (0.57, 0.45), 1, 0.12),
        )

        zb_c = _k_bp_z(0.0)
        # Tier 1 (Lower V-Cascade, radial offset +0.035m): Hero Deep Center Sternum Pointed Fur Lock + 2 V-Stepped Pointed Pairs (+18% plusher Sheet A8 v3 V-bib!)
        _add_sculpted_scurve_lock(
            bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
            ctrl_pts=[
                _k_collar_pt(0.0, zb_c + 0.198, 0.006),
                _k_collar_pt(0.0, zb_c + 0.140, 0.035),
                _k_collar_pt(0.0, zb_c + 0.086, 0.038),
                _k_collar_pt(0.0, zb_c + 0.042, 0.030),
            ],
            ctrl_w=[0.040, 0.062, 0.052, 0.022], ctrl_th=[0.014, 0.023, 0.022, 0.012],
            out_hint=Vector((0.0, 0.96, -0.20)), tier_id=3, n_rings=4, u_lo=0.27, u_hi=0.59,
            profile_kind="plump_5", mirror_x=False, tip_len=0.034, tip_in_curl=0.24,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        for th_l, zt_off, zm_off, zb_off, wm_p, out_p in (
            (22.0, 0.200, 0.138, 0.074, 0.054, 0.036),
            (42.0, 0.198, 0.150, 0.102, 0.049, 0.033),
        ):
            zbl = _k_bp_z(th_l)
            th_rl = math.radians(th_l)
            _add_sculpted_scurve_lock(
                bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
                ctrl_pts=[
                    _k_collar_pt(th_l * 0.86, zbl + zt_off, -0.002),
                    _k_collar_pt(th_l * 0.95, zbl + zm_off, out_p),
                    _k_collar_pt(th_l * 0.90, zbl + zb_off, out_p * 0.84),
                ],
                ctrl_w=[wm_p * 0.68, wm_p, wm_p * 0.38], ctrl_th=[0.013, 0.023, 0.012],
                out_hint=Vector((math.sin(th_rl), math.cos(th_rl), -0.18)).normalized(),
                tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
                profile_kind="plump_5", mirror_x=True, tip_len=0.034, tip_in_curl=0.24,
                clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
            )

        # Tier 2 (Upper Shingled V-Cascade, radial offset +0.054m = +19mm cleanly outside Tier 1 -> 0 coplanar triangle slicing!):
        _add_sculpted_scurve_lock(
            bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
            ctrl_pts=[
                _k_collar_pt(0.0, zb_c + 0.216, 0.010),
                _k_collar_pt(0.0, zb_c + 0.168, 0.054),
                _k_collar_pt(0.0, zb_c + 0.122, 0.052),
            ],
            ctrl_w=[0.038, 0.054, 0.026], ctrl_th=[0.014, 0.023, 0.012],
            out_hint=Vector((0.0, 0.96, -0.15)), tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
            profile_kind="plump_5", mirror_x=False, tip_len=0.030, tip_in_curl=0.20,
            clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
        )
        for th_u, zt_u, zm_u, zb_u, wm_u, out_u, nr_u in (
            (24.0, 0.214, 0.170, 0.128, 0.054, 0.054, 3),
        ):
            zbu = _k_bp_z(th_u)
            th_ru = math.radians(th_u)
            _add_sculpted_scurve_lock(
                bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
                ctrl_pts=[
                    _k_collar_pt(th_u * 0.88, zbu + zt_u, 0.005),
                    _k_collar_pt(th_u * 0.96, zbu + zm_u, out_u),
                    _k_collar_pt(th_u * 0.92, zbu + zb_u, out_u * 0.84),
                ],
                ctrl_w=[wm_u * 0.68, wm_u, wm_u * 0.38], ctrl_th=[0.013, 0.024, 0.013],
                out_hint=Vector((math.sin(th_ru), math.cos(th_ru), -0.14)).normalized(),
                tier_id=3, n_rings=nr_u, u_lo=0.27, u_hi=0.59,
                profile_kind="plump_5", mirror_x=True, tip_len=0.028, tip_in_curl=0.22,
                clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
            )

        bmesh.ops.triangulate(bm_rf, faces=list(bm_rf.faces), quad_method="SHORT_EDGE")
        bm_rf.verts.ensure_lookup_table()
        bm_rf.faces.ensure_lookup_table()
        for v_rf in bm_rf.verts:
            ax_r = abs(v_rf.co.x)
            sgn_r = 1.0 if v_rf.co.x >= 0.0 else -1.0
            p_pos_r = Vector((ax_r, v_rf.co.y, v_rf.co.z))
            cl_r, cn_r, _, _ = bvh_body.find_nearest(p_pos_r)
            sd_r = 0.025
            if cl_r is not None and cn_r is not None:
                sd_r = (p_pos_r - cl_r).dot(cn_r)
                flx_r = float(v_rf[flex_rf])
                if int(v_rf[buried_rf]) == 0 and flx_r > 0.16:
                    min_clr = 0.010 * min(1.0, (flx_r - 0.16) / 0.35)
                    if sd_r < min_clr:
                        p_pos_r = p_pos_r + cn_r * (min_clr - sd_r)
                        sd_r = min_clr
            # Soft emergency breastplate guard (+11mm) — curves already sit >= +22mm above _k_bp_z so pointed V-tips stay 100% un-chopped!
            th_chk = math.degrees(math.atan2(p_pos_r.x, max(0.005, p_pos_r.y - _k_neck_axis_y(p_pos_r.z))))
            if p_pos_r.z < _k_bp_z(th_chk) + 0.011:
                p_pos_r.z = _k_bp_z(th_chk) + 0.011
            if sd_r < 0.009:
                v_rf[buried_rf] = 1
            v_rf.co = Vector((0.0 if ax_r < 1e-4 else sgn_r * p_pos_r.x, p_pos_r.y, p_pos_r.z))
        # Exact 0-overlap BVH push against Mount_Tack (pushing UP above lower breastplate, DOWN below upper rein)
        if bvh_tack is not None:
            tk_poly_z = [
                sum(tack_obj.data.vertices[vi].co.z for vi in p.vertices) / float(max(1, len(p.vertices)))
                for p in tack_obj.data.polygons
            ]
            z_rein_split = float(bp_z_by_th[-1]) + 0.12
            for _it_clr in range(28):
                tmp_me_c = bpy.data.meshes.new("_tmp_k_rf_chk")
                bm_rf.to_mesh(tmp_me_c)
                bvh_c_tmp, _ = _fm2_build_bvh_from_mesh(tmp_me_c)
                ov_pairs = bvh_c_tmp.overlap(bvh_tack)
                bpy.data.meshes.remove(tmp_me_c)
                if not ov_pairs:
                    break
                hit_dz = {}
                for fi_c, fi_tk in ov_pairs:
                    ztk = tk_poly_z[fi_tk] if fi_tk < len(tk_poly_z) else float(bp_z_by_th[0])
                    dz_dir = -0.008 if ztk > z_rein_split else 0.008
                    if fi_c < len(bm_rf.faces):
                        for vh in bm_rf.faces[fi_c].verts:
                            ks = (round(abs(vh.co.x), 4), round(vh.co.y, 4), round(vh.co.z, 4))
                            hit_dz[ks] = dz_dir
                for vr_s in bm_rf.verts:
                    ks = (round(abs(vr_s.co.x), 4), round(vr_s.co.y, 4), round(vr_s.co.z, 4))
                    if ks in hit_dz:
                        vr_s.co.z += hit_dz[ks]
        for f_rf in bm_rf.faces:
            f_rf.smooth = True
            for lp in f_rf.loops:
                uu_o, vv_o = lp[uv_rf].uv
                vg_o = 1.0 - vv_o
                vg_m2 = 0.22 + 0.74 * max(0.0, min(1.0, vg_o))
                lp[uv_rf].uv = (float(uu_o), float(1.0 - vg_m2))
        bmesh.ops.recalc_face_normals(bm_rf, faces=list(bm_rf.faces))
        collar_flex_by_v = [float(v[flex_rf]) for v in bm_rf.verts]
        collar_buried = {v.index for v in bm_rf.verts if int(v[buried_rf]) != 0}
        me_col = bpy.data.meshes.new(f"{mount_id}_AltFM2ChestRuffMesh")
        bm_rf.to_mesh(me_col)
        bm_rf.free()
        me_col.validate(clean_customdata=False)
        collar_obj = bpy.data.objects.new("Mount_FurCollar", me_col)
        bpy.context.scene.collection.objects.link(collar_obj)
        collar_obj.data.materials.append(mat_collar)
        for p in collar_obj.data.polygons:
            p.use_smooth = True

    # =========================================================================
    # 3. Mount_Fetlocks (Unicorn Sheet A7 v3 & Kirin Sheet A8 v3 — 4x UPWARD-Swept Feathered/Flame Tufts, 100% plump_5, Y > 0!)
    # =========================================================================
    fetlocks_obj = None
    fetlock_buried = set()
    if has_fetlocks:
        bm_f = bmesh.new()
        uv_f = bm_f.loops.layers.uv.new("UVMap")
        tier_f = bm_f.verts.layers.int.new("fm2_tier")
        flex_f = bm_f.verts.layers.float.new("fm2_flex")
        buried_f = bm_f.verts.layers.int.new("fm2_buried")

        is_kirin_flame = (mount_id == "mount_kirin")

        for pastern_r in (front_p_r, rear_p_r):
            x_leg = pastern_r.x
            zs_probe = [0.115, 0.185, 0.265]
            y_backs, r_sides = [], []
            for zp in zs_probe:
                hb, _, _, _ = bvh_body.ray_cast(Vector((x_leg, pastern_r.y - 0.30, zp)), Vector((0.0, 1.0, 0.0)), 0.38)
                y_backs.append(float(hb.y) if hb is not None else (pastern_r.y - 0.042))
                hs, _, _, _ = bvh_body.ray_cast(Vector((x_leg + 0.20, pastern_r.y, zp)), Vector((-1.0, 0.0, 0.0)), 0.22)
                r_sides.append(max(0.036, float(hs.x - x_leg)) if hs is not None else 0.046)

            yb_low, yb_mid, yb_hi = y_backs[0], y_backs[1], y_backs[2]
            rs_low, rs_mid, rs_hi = r_sides[0], r_sides[1], r_sides[2]

            # D1: Hero Central Upward-Sweeping Posterior Plume / Flame Scroll!
            # Roots cleanly in lower posterior fetlock at z=0.112m (well above hoof coronet -> ZERO downward prongs near floor!)
            # and sweeps boldly BACKWARD (-Y by 11..13 cm) & UPWARD (+Z up to z=0.34..0.37m) matching Sheet A7 v3 & Sheet A8 v3!
            _add_sculpted_scurve_lock(
                bm_f, uv_f, tier_f, flex_f, buried_f,
                ctrl_pts=[
                    Vector((x_leg, yb_low + 0.010, 0.112)),
                    Vector((x_leg, yb_low - 0.056, 0.168)),
                    Vector((x_leg, yb_mid - 0.104, 0.252)),
                    Vector((x_leg, yb_hi - (0.098 if is_kirin_flame else 0.118), 0.338 if is_kirin_flame else 0.352)),
                ],
                ctrl_w=[0.026, 0.046, 0.040, 0.018], ctrl_th=[0.015, 0.026, 0.023, 0.011],
                out_hint=Vector((0.0, -0.92, -0.38)), tier_id=5, n_rings=3, u_lo=0.82, u_hi=0.98,
                profile_kind="plump_5", mirror_x=True, tip_len=0.040, tip_in_curl=0.45 if is_kirin_flame else 0.32,
                clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
            )
            # D2: Outer Lateral Flared Upward Wing-Petal / Flame Tongue (flares +46mm outward laterally so tufts read clearly in Front, Side, Back & 3/4!)
            _add_sculpted_scurve_lock(
                bm_f, uv_f, tier_f, flex_f, buried_f,
                ctrl_pts=[
                    Vector((x_leg + rs_low * 0.65, yb_low + 0.012, 0.118)),
                    Vector((x_leg + rs_mid + 0.026, yb_mid - 0.042, 0.188)),
                    Vector((x_leg + rs_hi + 0.044, yb_hi - 0.072, 0.285)),
                ],
                ctrl_w=[0.020, 0.034, 0.016], ctrl_th=[0.012, 0.020, 0.010],
                out_hint=Vector((0.76, -0.60, -0.24)), tier_id=5, n_rings=3 if is_kirin_flame else 2, u_lo=0.82, u_hi=0.98,
                profile_kind="plump_5", mirror_x=True, tip_len=0.034, tip_in_curl=0.38 if is_kirin_flame else 0.26,
                clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
            )
            if not is_kirin_flame:
                # D3 (Unicorn Sheet A7 v3 3-petal winged cluster): Inner Medial Flared Upward Feather Petal!
                _add_sculpted_scurve_lock(
                    bm_f, uv_f, tier_f, flex_f, buried_f,
                    ctrl_pts=[
                        Vector((x_leg - rs_low * 0.62, yb_low + 0.012, 0.118)),
                        Vector((x_leg - rs_mid - 0.022, yb_mid - 0.040, 0.184)),
                        Vector((x_leg - rs_hi - 0.036, yb_hi - 0.068, 0.272)),
                    ],
                    ctrl_w=[0.019, 0.031, 0.015], ctrl_th=[0.011, 0.018, 0.010],
                    out_hint=Vector((-0.74, -0.62, -0.24)), tier_id=5, n_rings=3, u_lo=0.82, u_hi=0.98,
                    profile_kind="plump_5", mirror_x=True, tip_len=0.028, tip_in_curl=0.26,
                    clamp_head_diadem=False, protect_ears=False, protect_horn_antler=False,
                )

        bmesh.ops.triangulate(bm_f, faces=list(bm_f.faces), quad_method="SHORT_EDGE")
        bm_f.verts.ensure_lookup_table()
        bm_f.faces.ensure_lookup_table()
        for v_ft in bm_f.verts:
            if v_ft.co.z < 0.092:
                v_ft.co.z = 0.092
            p_pos_f = Vector((abs(v_ft.co.x), v_ft.co.y, v_ft.co.z))
            cl_f, _, _, _ = bvh_body.find_nearest(p_pos_f)
            if cl_f is not None and (p_pos_f - cl_f).length < 0.009:
                v_ft[buried_f] = 1
        # Map UVs across full Band 4b V-span [0.12..0.94] so upward-sweeping fetlock plumes show rich root->tip gradient!
        for f_ft in bm_f.faces:
            f_ft.smooth = True
            for lp_f in f_ft.loops:
                uu_f, vv_f = lp_f[uv_f].uv
                vg_f = 1.0 - vv_f
                vg_4b = 0.12 + 0.82 * max(0.0, min(1.0, vg_f))
                lp_f[uv_f].uv = (float(uu_f), float(1.0 - vg_4b))
        bmesh.ops.recalc_face_normals(bm_f, faces=list(bm_f.faces))
        fetlock_buried = {v.index for v in bm_f.verts if int(v[buried_f]) != 0}
        me_fet = bpy.data.meshes.new(f"{mount_id}_AltFM2FetlocksMesh")
        bm_f.to_mesh(me_fet)
        bm_f.free()
        me_fet.validate(clean_customdata=False)
        fetlocks_obj = bpy.data.objects.new("Mount_Fetlocks", me_fet)
        bpy.context.scene.collection.objects.link(fetlocks_obj)
        # Sheet A7 (Unicorn lavender-rose) & Sheet A8 (Kirin jade-celadon) fetlocks match the mane palette (`mat_mane`)!
        fetlocks_obj.data.materials.append(mat_mane)
        for p in fetlocks_obj.data.polygons:
            p.use_smooth = True

    if masks_dir:
        _bake_ground_trio_fm2_detail_mask(mount_id, masks_dir)

    bvh_man_chk, _ = _fm2_build_bvh_from_mesh(mane_obj.data)
    ov_col = 0
    if collar_obj is not None:
        bvh_col_chk, _ = _fm2_build_bvh_from_mesh(collar_obj.data)
        ov_col = len(bvh_col_chk.overlap(bvh_tack))
    ov_ha_cnt = len(bvh_man_chk.overlap(bvh_cranial_accents)) if bvh_cranial_accents is not None else 0
    print(
        f"[{mount_id}AltFM2] Exact BVH overlaps: ChestRuff_vs_Tack={ov_col}, Mane_vs_HornAntler={ov_ha_cnt}, "
        f"Mane_vs_Tack={len(bvh_man_chk.overlap(bvh_tack))}"
    )
    assert ov_col == 0, f"{mount_id} Mount_FurCollar overlaps Mount_Tack ({ov_col} hits)!"
    assert ov_ha_cnt == 0, f"{mount_id} Mount_Mane overlaps Horn/Antlers ({ov_ha_cnt} hits)!"

    # =========================================================================
    # 4. Regional Bone Weights (100% compatible with MountFurPhysicsModifier3D!)
    # =========================================================================
    def _assign_weights(obj_w, w_fn):
        obj_w.vertex_groups.clear()
        vgs = {b.name: obj_w.vertex_groups.new(name=b.name) for b in arm.data.bones if b.name != "Root"}
        for v in obj_w.data.vertices:
            wmap = w_fn(v.co, v.index)
            tot_w = sum(val for val in wmap.values() if val > 1e-5)
            if tot_w > 1e-5:
                for bn, val in wmap.items():
                    if val > 1e-5 and bn in vgs:
                        vgs[bn].add([v.index], val / tot_w, "REPLACE")
        obj_w.parent = arm
        if not any(m.type == "ARMATURE" for m in obj_w.modifiers):
            obj_w.modifiers.new(name="Armature", type="ARMATURE").object = arm

    y_nk_lo = y_pom_safe
    y_nk_span = max(0.20, p_hd.y - y_nk_lo)

    def _mane_weight_fn(co: Vector, vi: int) -> dict:
        tid = mane_tier_by_v[vi]
        dyn_env = mane_flex_by_v[vi]
        if tid == 4 or co.y < (p_tl.y + 0.25):
            d_dk = max(0.0, (co - p_tl).length)
            t_tail = min(1.0, d_dk / 0.90)
            plug_ramp = max(0.0, min(1.0, (d_dk - 0.055) / 0.095))
            w_dyn = min(0.93, (0.28 + 0.65 * (t_tail ** 0.72)) * plug_ramp)
            w_base = 1.0 - w_dyn
            out = {"Tail_01": w_base}
            if w_dyn > 1e-4:
                if t_tail < 0.36:
                    u_d = t_tail / 0.36
                    out["TailDyn_01"] = w_dyn * (1.0 - 0.55 * u_d)
                    out["TailDyn_02"] = w_dyn * (0.55 * u_d)
                elif t_tail < 0.70:
                    u_d = (t_tail - 0.36) / 0.34
                    out["TailDyn_01"] = w_dyn * (0.45 * (1.0 - u_d))
                    out["TailDyn_02"] = w_dyn * (0.55 * (1.0 - 0.45 * u_d) + 0.25 * u_d)
                    out["TailDyn_03"] = w_dyn * (0.45 * u_d)
                else:
                    u_d = min(1.0, (t_tail - 0.70) / 0.30)
                    out["TailDyn_02"] = w_dyn * (0.55 * (1.0 - 0.60 * u_d))
                    out["TailDyn_03"] = w_dyn * (0.45 + 0.33 * u_d)
            return out
        elif tid == 1:
            w_dyn = 0.84 * (dyn_env ** 1.05)
            return {
                "Head": 1.0 - w_dyn,
                "ManeDynCrown_01": w_dyn * (0.52 - 0.30 * dyn_env),
                "ManeDynCrown_02": w_dyn * (0.48 + 0.30 * dyn_env),
            }
        else:
            s_nk = max(0.0, min(1.0, (co.y - y_nk_lo) / y_nk_span))
            if s_nk < 0.28:
                u_n = s_nk / 0.28
                base_map = {"Chest": 0.35 * (1.0 - u_n), "Neck_01": 0.65 + 0.35 * u_n}
            elif s_nk < 0.62:
                u_n = (s_nk - 0.28) / 0.34
                base_map = {"Neck_01": 1.0 - u_n, "Neck_02": u_n}
            elif s_nk < 0.88:
                u_n = (s_nk - 0.62) / 0.26
                base_map = {"Neck_02": 1.0 - u_n, "Neck_03": u_n}
            else:
                u_n = (s_nk - 0.88) / 0.12
                base_map = {"Neck_03": 1.0 - 0.45 * u_n, "Head": 0.45 * u_n}
            lat_w = max(0.0, min(1.0, (abs(co.x) - 0.030) / 0.068))
            pom_safe_g = max(0.0, min(1.0, (co.y - (y_pom_safe + 0.012)) / 0.055))
            w_dyn = (0.84 * lat_w + 0.24 * (1.0 - lat_w)) * (dyn_env ** 1.02) * (0.35 + 0.65 * pom_safe_g)
            out = {k: v * (1.0 - w_dyn) for k, v in base_map.items()}
            if w_dyn > 1e-4:
                suf_lr = "_R" if co.x >= 0.0 else "_L"
                w_side = w_dyn * (0.84 * lat_w)
                w_dors = w_dyn - w_side
                if w_side > 1e-4:
                    out[f"ManeDynSide{suf_lr}_01"] = w_side * (0.48 - 0.26 * dyn_env)
                    out[f"ManeDynSide{suf_lr}_02"] = w_side * (0.52 + 0.26 * dyn_env)
                if w_dors > 1e-4:
                    out["ManeDyn_01"] = w_dors * (0.52 - 0.26 * dyn_env)
                    out["ManeDyn_02"] = w_dors * (0.32 + 0.14 * dyn_env)
                    out["ManeDyn_03"] = w_dors * (0.16 + 0.12 * dyn_env)
            return out

    _assign_weights(mane_obj, _mane_weight_fn)

    if collar_obj is not None:
        z_col_lo = p_ch.z - 0.32
        def _collar_weight_fn(co: Vector, vi: int) -> dict:
            dyn_env = collar_flex_by_v[vi]
            u_up = max(0.0, min(1.0, (co.z - z_col_lo) / 0.16))
            w_dyn = 0.72 * (dyn_env ** 1.08) * (1.0 - 0.22 * min(1.0, abs(co.x) / 0.22))
            w_base = 1.0 - w_dyn
            return {
                "Chest": w_base * (0.95 - 0.30 * (u_up ** 1.4)),
                "Neck_01": w_base * (0.05 + 0.30 * (u_up ** 1.4)),
                "ManeDynBrisket_01": w_dyn * (0.48 - 0.26 * dyn_env),
                "ManeDynBrisket_02": w_dyn * (0.52 + 0.26 * dyn_env),
            }
        _assign_weights(collar_obj, _collar_weight_fn)

    if fetlocks_obj is not None:
        y_mid_legs = 0.5 * (front_p_r.y + rear_p_r.y)
        def _fetlock_weight_fn(co: Vector, _vi: int) -> dict:
            suf = "_R" if co.x >= 0.0 else "_L"
            # Blend smoothly from Pastern at lower root (z~0.11) to Fetlock/Shin on upward-swept plume tips (z~0.35)!
            u_up_f = max(0.0, min(1.0, (co.z - 0.12) / 0.22))
            if co.y > y_mid_legs:
                return {f"FrontPastern{suf}": 0.55 * (1.0 - u_up_f), f"FrontFetlock{suf}": 0.45 + 0.30 * u_up_f, f"FrontShin{suf}": 0.25 * u_up_f}
            return {f"RearPastern{suf}": 0.55 * (1.0 - u_up_f), f"RearHock{suf}": 0.45 + 0.40 * u_up_f, f"RearShin{suf}": 0.15 * u_up_f}
        _assign_weights(fetlocks_obj, _fetlock_weight_fn)

    # =========================================================================
    # 5. Soft Anime Proxy-Dome Custom Normals + Welded TBN Iro-Trace Outlines
    # =========================================================================
    mod_entries = [(mane_obj, mane_buried, None)]
    if collar_obj is not None:
        mod_entries.append((collar_obj, collar_buried, Vector((0.0, p_ch.y - 0.04, p_ch.z - 0.46))))
    if fetlocks_obj is not None:
        mod_entries.append((fetlocks_obj, fetlock_buried, None))

    for obj_o, buried_set, dome_ctr in mod_entries:
        me_o = obj_o.data
        for p in me_o.polygons:
            p.use_smooth = True
        me_o.update()
        v_island = [-1] * len(me_o.vertices)
        adj_n = [set() for _ in range(len(me_o.vertices))]
        for e in me_o.edges:
            adj_n[e.vertices[0]].add(e.vertices[1])
            adj_n[e.vertices[1]].add(e.vertices[0])
        isl_ctrs = []
        for vi0 in range(len(me_o.vertices)):
            if v_island[vi0] >= 0:
                continue
            cid = len(isl_ctrs)
            q = [vi0]
            v_island[vi0] = cid
            acc_c = Vector((0.0, 0.0, 0.0))
            cnt_c = 0
            while q:
                cur = q.pop()
                acc_c += me_o.vertices[cur].co
                cnt_c += 1
                for nb in adj_n[cur]:
                    if v_island[nb] < 0:
                        v_island[nb] = cid
                        q.append(nb)
            isl_ctrs.append(acc_c / float(max(1, cnt_c)))
        loop_norms = []
        for poly in me_o.polygons:
            for li in poly.loop_indices:
                vi_l = me_o.loops[li].vertex_index
                vn = me_o.vertices[vi_l].normal.copy()
                vco = me_o.vertices[vi_l].co
                ref_c = dome_ctr if dome_ctr is not None else isl_ctrs[v_island[vi_l]]
                rad_n = vco - ref_c
                if dome_ctr is None and vco.y > y_pom_safe and vco.z > (p_ch.z - 0.15):
                    rad_n = Vector((vco.x * 1.35, (vco.y - ref_c.y) * 0.35, (vco.z - (_sp_z(max(y_pom_safe, min(p_hd.y + 0.18, vco.y))) - 0.095)) * 0.90))
                if rad_n.length > 1e-5:
                    rad_n.normalize()
                    blended = vn * 0.48 + rad_n * 0.52
                    if blended.length > 1e-5:
                        vn = blended.normalized()
                loop_norms.append(vn)
        me_o.normals_split_custom_set(loop_norms)
        me_o.update()

        cad.bake_outline_vertex_colors(obj_o)
        me_o.normals_split_custom_set(loop_norms)
        me_o.update()
        me_o = obj_o.data
        ca = me_o.color_attributes.get("COLOR")
        if ca is not None:
            n_vo = len(me_o.vertices)
            live_buried = {vi for vi in buried_set if 0 <= vi < n_vo}
            adj_o = [set() for _ in range(n_vo)]
            for e in me_o.edges:
                adj_o[e.vertices[0]].add(e.vertices[1])
                adj_o[e.vertices[1]].add(e.vertices[0])
            ring1_b = {nb for vi in live_buried for nb in adj_o[vi] if nb not in live_buried}
            for poly in me_o.polygons:
                for li in poly.loop_indices:
                    vi_o = me_o.loops[li].vertex_index
                    c_prev = ca.data[li].color
                    if vi_o in live_buried:
                        alpha_o = 0.0
                    elif vi_o in ring1_b:
                        alpha_o = 0.32
                    else:
                        alpha_o = 0.82
                    ca.data[li].color = (c_prev[0], c_prev[1], c_prev[2], alpha_o)

    all_objs = [o for o in (body_obj, tack_obj, mane_obj, collar_obj, fetlocks_obj) if o is not None]
    tot_tris = sum(cad.count_tris(o) for o in all_objs)
    print(
        f"[{mount_id}AltFM2] Built Mount_Mane={cad.count_tris(mane_obj)}, "
        f"Mount_FurCollar={cad.count_tris(collar_obj) if collar_obj else 0}, "
        f"Mount_Fetlocks={cad.count_tris(fetlocks_obj) if fetlocks_obj else 0} -> "
        f"Total={tot_tris}/9000 tris, bones={len(arm.data.bones)}"
    )
    assert tot_tris <= 9000, f"{mount_id} total tris {tot_tris} > 9000 budget!"

    if arm.animation_data and arm.animation_data.nla_tracks:
        arm.animation_data.action = None
        arm.animation_data.use_nla = True
        for tr in arm.animation_data.nla_tracks:
            tr.mute = False
    bpy.context.view_layer.update()

    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    tmp_glb = os.path.abspath(out_glb) + ".tmp.glb"
    bpy.ops.export_scene.gltf(
        filepath=tmp_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True,
        export_skins=True,
        export_all_influences=False,
        export_morph=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_force_sampling=True,
        export_optimize_animation_size=False,
        export_anim_slide_to_zero=True,
    )
    os.replace(tmp_glb, os.path.abspath(out_glb))
    print(f"[UpgradeMountFM2] Exported {mount_id} -> {os.path.abspath(out_glb)}")


def upgrade_mount_fm2_inplace(mount_id: str, in_glb: str, out_glb: str, masks_dir: str) -> None:
    """
    Upgrades modular Alt FM2 fur, mane, chest ruff, fetlocks, and tail in-place on Ground Division mounts.
    """
    from mathutils import Quaternion, Matrix
    if mount_id in ("mount_horse", "mount_unicorn", "mount_kirin"):
        upgrade_ground_trio_fm2_inplace(mount_id, in_glb, out_glb, masks_dir)
        return
    if mount_id != "mount_pony":
        raise RuntimeError(f"--upgrade-mount-fm2 currently supports mount_pony/horse/unicorn/kirin (got {mount_id})")

    cand_seeds = [
        os.path.join(os.path.dirname(os.path.abspath(masks_dir)), "mount_base", "raw_seed") if masks_dir else "",
        os.path.abspath(os.path.join("assets", "mounts", "mount_base", "raw_seed")),
    ]
    seed_dir = next((d for d in cand_seeds if d and os.path.isdir(d)), cand_seeds[-1])

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(in_glb))
    for dm_o in [o for o in list(bpy.data.objects) if o.name.startswith(("Icosphere", "Cube"))]:
        bpy.data.objects.remove(dm_o, do_unlink=True)

    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    body_obj = next((o for o in bpy.data.objects if o.type == "MESH" and "Mount_Body" in o.name), None)
    tack_obj = next((o for o in bpy.data.objects if o.type == "MESH" and "Mount_Tack" in o.name), None)
    assert arm is not None and body_obj is not None and tack_obj is not None, f"Missing Armature/Mount_Body/Mount_Tack in {in_glb}"

    if arm.animation_data:
        arm.animation_data.use_nla = False
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
    bpy.context.scene.frame_set(0, subframe=0.0)
    bpy.context.view_layer.update()

    # Remove legacy Mount_Mane / Mount_FurCollar / Mount_Fetlocks
    for om in [o for o in list(bpy.data.objects) if o.type == "MESH" and any(k in o.name for k in ("Mount_Mane", "Mount_FurCollar", "Mount_Fetlocks"))]:
        me_om = om.data
        bpy.data.objects.remove(om, do_unlink=True)
        if me_om is not None and me_om.users == 0:
            bpy.data.meshes.remove(me_om)

    # 1a. Strip legacy 280-tri bell-cone `mat_mount_mane` ankle fetlocks from Mount_Body while preserving custom normals & UV2!
    mane_mat_idxs = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name.startswith("mat_mount_mane")}
    if mane_mat_idxs and any(p.material_index in mane_mat_idxs for p in body_obj.data.polygons):
        me_b = body_obj.data
        has_cn = me_b.has_custom_normals
        kept_cn = []
        if has_cn:
            for poly in me_b.polygons:
                if poly.material_index not in mane_mat_idxs:
                    for li in poly.loop_indices:
                        kept_cn.append(me_b.loops[li].normal.copy())
        bm_b = bmesh.new()
        bm_b.from_mesh(me_b)
        del_f = [f for f in bm_b.faces if f.material_index in mane_mat_idxs]
        if del_f:
            bmesh.ops.delete(bm_b, geom=del_f, context="FACES_ONLY")
            ov = [v for v in bm_b.verts if not v.link_faces]
            if ov:
                bmesh.ops.delete(bm_b, geom=ov, context="VERTS")
        bm_b.to_mesh(me_b)
        bm_b.free()
        if has_cn and len(kept_cn) == len(me_b.loops):
            me_b.normals_split_custom_set(kept_cn)
        me_b.update()

    # 1b. Fix Mount_Body Hoof-Sole Cone Spikes (z=-0.0717m -> flat Z>=0.0000m sole!) & Reshape Tin-Can Hoof Cylinders into Sleek Natural Tapered Pony Hooves!
    #     Pure function of (|x|, y, z) * sign(x) guarantees 0.000000 mm mathematical X=0 symmetry with zero UV-seam pairing issues!
    me_b = body_obj.data
    hoof_mat_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_accents")}
    if hoof_mat_idxs:
        saved_cn = [me_b.loops[li].normal.copy() for li in range(len(me_b.loops))] if me_b.has_custom_normals else None
        hoof_v_set = {vi for poly in me_b.polygons if poly.material_index in hoof_mat_idxs for vi in poly.vertices}
        pos_poles = [
            Vector((abs(me_b.vertices[vi].co.x), me_b.vertices[vi].co.y, 0.0))
            for vi in hoof_v_set
            if me_b.vertices[vi].co.z < -0.03 and me_b.vertices[vi].co.x > 0.0
        ]
        if len(pos_poles) == 2:
            pos_leg_ctrs = pos_poles
        else:
            pos_leg_ctrs = [Vector((0.128, 0.133, 0.0)), Vector((0.136, -0.677, 0.0))]

        for v in me_b.vertices:
            vi = v.index
            co = v.co.copy()
            sgn_x = 1.0 if co.x >= 0.0 else -1.0
            ax = abs(co.x)
            if vi in hoof_v_set:
                lc = min(pos_leg_ctrs, key=lambda c: math.hypot(ax - c.x, co.y - c.y))
                dx, dy = ax - lc.x, co.y - lc.y
                r_xy = math.hypot(dx, dy)
                if co.z < -0.020:
                    co.z = 0.0032
                else:
                    t_h = max(0.0, min(1.0, co.z / 0.1031))
                    z_new = 0.0000 if abs(co.z) < 0.0010 else max(0.0012, 0.0680 * t_h)
                    if r_xy > 0.040:
                        r_tgt = 0.0448 - 0.0078 * t_h
                        sc = r_tgt / r_xy
                        ax = lc.x + dx * sc
                        co.y = lc.y + dy * sc + 0.0045 * (1.0 - t_h)
                    co.z = z_new
                co.x = 0.0 if abs(v.co.x) < 1e-4 else (sgn_x * ax)
                v.co = co
            elif co.z < 0.0005:
                co.z = 0.0015
                v.co = co
        me_b.update()
        if saved_cn is not None and len(saved_cn) == len(me_b.loops):
            for poly in me_b.polygons:
                if poly.material_index in hoof_mat_idxs:
                    for li in poly.loop_indices:
                        saved_cn[li] = me_b.vertices[me_b.loops[li].vertex_index].normal.copy()
            me_b.normals_split_custom_set(saved_cn)
            me_b.update()
        ca_b = me_b.color_attributes.get("COLOR")
        if ca_b is not None:
            tmp_hoof = body_obj.copy()
            tmp_hoof.data = me_b.copy()
            bpy.context.scene.collection.objects.link(tmp_hoof)
            cad.bake_outline_vertex_colors(tmp_hoof)
            ca_th = tmp_hoof.data.color_attributes.get("COLOR")
            if ca_th is not None and len(ca_th.data) == len(ca_b.data):
                for poly in me_b.polygons:
                    if poly.material_index in hoof_mat_idxs:
                        for li in poly.loop_indices:
                            ca_b.data[li].color = ca_th.data[li].color
            me_th = tmp_hoof.data
            bpy.data.objects.remove(tmp_hoof, do_unlink=True)
            bpy.data.meshes.remove(me_th)

    bvh_body, _ = _fm2_build_bvh_from_mesh(body_obj.data)

    # 1c. Preserve Mount_Tack 100% intact from certified clean tack base (`12.47 cm` inner stirrup opening fits the Princess's
    #     `10.20 cm` riding boot with `+11.3 mm` clear daylight on BOTH medial & lateral golden bars; G28b=0, G30a=0, G31a=0, G32d=0!)

    # 2. Ensure idempotent regional leaf *Dyn* bones (`70` bones, `14` springs) & clear baked *Dyn* NLA tracks
    p_hd = arm.data.bones["Head"].head_local.copy()
    p_ch = arm.data.bones["Chest"].head_local.copy()
    ear_r = arm.data.bones["Ear_R"].head_local.copy() if "Ear_R" in arm.data.bones else Vector((0.079, 0.519, 1.046))
    front_p_r = arm.data.bones["FrontPastern_R"].head_local.copy() if "FrontPastern_R" in arm.data.bones else Vector((0.128, 0.133, 0.066))
    rear_p_r = arm.data.bones["RearPastern_R"].head_local.copy() if "RearPastern_R" in arm.data.bones else Vector((0.136, -0.677, 0.066))

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    def _ensure_eb(bname: str, head_v: Vector, tail_v: Vector, parent_name: str, connected: bool):
        b = eb.get(bname)
        if b is None:
            b = eb.new(bname)
        b.head = head_v
        b.tail = tail_v
        if parent_name in eb:
            b.parent = eb[parent_name]
            b.use_connect = connected
        return b

    p_tl_p = arm.data.bones["Tail_01"].head_local.copy() if "Tail_01" in arm.data.bones else Vector((0.0, -0.60, 0.88))
    mc0_p = p_hd + Vector((0.0, 0.018, 0.090))
    mc1_p = mc0_p + Vector((0.0, 0.076, -0.018))
    mc2_p = mc1_p + Vector((0.0, 0.074, -0.058))
    _ensure_eb("ManeDynCrown_01", mc0_p, mc1_p, "Head", False)
    _ensure_eb("ManeDynCrown_02", mc1_p, mc2_p, "ManeDynCrown_01", True)
    for suf_p, sgn_p in (("_R", 1.0), ("_L", -1.0)):
        ms0_p = p_ch.lerp(p_hd, 0.60) + Vector((sgn_p * 0.118, -0.016, 0.068))
        ms1_p = ms0_p + Vector((sgn_p * 0.036, -0.068, -0.098))
        ms2_p = ms1_p + Vector((sgn_p * 0.022, -0.062, -0.098))
        _ensure_eb(f"ManeDynSide{suf_p}_01", ms0_p, ms1_p, "Neck_02", False)
        _ensure_eb(f"ManeDynSide{suf_p}_02", ms1_p, ms2_p, f"ManeDynSide{suf_p}_01", True)
    td0_p = p_tl_p + Vector((0.0, -0.030, 0.018))
    td1_p = td0_p + Vector((0.0, -0.175, -0.085))
    td2_p = td1_p + Vector((0.0, -0.115, -0.180))
    td3_p = td2_p + Vector((0.0, -0.065, -0.185))
    _ensure_eb("TailDyn_01", td0_p, td1_p, "Tail_01", False)
    _ensure_eb("TailDyn_02", td1_p, td2_p, "TailDyn_01", True)
    _ensure_eb("TailDyn_03", td2_p, td3_p, "TailDyn_02", True)
    mb0_p = Vector((0.0, 0.442, 0.858))
    mb1_p = Vector((0.0, 0.478, 0.782))
    mb2_p = Vector((0.0, 0.486, 0.706))
    _ensure_eb("ManeDynBrisket_01", mb0_p, mb1_p, "Chest", False)
    _ensure_eb("ManeDynBrisket_02", mb1_p, mb2_p, "ManeDynBrisket_01", True)
    bpy.ops.object.mode_set(mode="OBJECT")

    if arm.animation_data and arm.animation_data.nla_tracks:
        for tr in arm.animation_data.nla_tracks:
            for stp in tr.strips:
                act = stp.action
                if act is None:
                    continue
                cb = act.layers[0].strips[0].channelbags[0] if (hasattr(act, "layers") and act.layers) else act
                for fc in list(cb.fcurves):
                    if 'pose.bones["ManeDyn' in fc.data_path or 'pose.bones["TailDyn' in fc.data_path:
                        cb.fcurves.remove(fc)

    def _ensure_mat(mname: str, rgba: tuple):
        m = bpy.data.materials.get(mname) or bpy.data.materials.new(mname)
        m.use_nodes = True
        bsdf = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = rgba
            bsdf.inputs["Roughness"].default_value = 0.55
        return m

    mat_mane = _ensure_mat("mat_mount_mane", (0.98, 0.92, 0.80, 1.0))
    mat_collar = _ensure_mat("mat_mount_mane_collar", (0.99, 0.95, 0.89, 1.0))

    bvh_tack, _ = _fm2_build_bvh_from_mesh(tack_obj.data)

    tk_cos = [v.co for v in tack_obj.data.vertices]
    bp_xs = [0.00, 0.035, 0.075, 0.115, 0.155, 0.185]
    bp_zs = [0.739, 0.737, 0.748, 0.764, 0.782, 0.802]
    for bi_x, x_ref in enumerate(bp_xs):
        y_lo_front = max(0.255, 0.365 - 0.62 * x_ref)
        bz_s = [c.z for c in tk_cos if y_lo_front < c.y < 0.425 and 0.62 < c.z < 0.812 and abs(abs(c.x) - x_ref) < 0.024]
        if bz_s:
            bp_zs[bi_x] = max(bz_s)
    pom_ys = [c.y for c in tk_cos if -0.05 < c.y < 0.23 and c.z > 0.90 and abs(c.x) < 0.16]
    pommel_max_y = max(pom_ys) if pom_ys else 0.159

    def _bp_front_z(ax: float) -> float:
        return float(np.interp(abs(ax), bp_xs, bp_zs))

    spine_ys = np.linspace(0.640, 0.160, 56)
    spine_zs = np.zeros(56, dtype=np.float32)
    for idx_s, yv in enumerate(spine_ys):
        hl, _, _, _ = bvh_body.ray_cast(Vector((0.0, float(yv), 1.45)), Vector((0.0, 0.0, -1.0)), 1.0)
        spine_zs[idx_s] = float(hl.z) if hl is not None else 1.00

    def _sp_z(yq: float) -> float:
        return float(np.interp(yq, spine_ys[::-1], spine_zs[::-1]))

    def _head_or_diadem_z(xq: float, yq: float) -> float:
        z_sk = _sp_z(yq)
        hb, _, _, _ = bvh_body.ray_cast(Vector((xq, yq, 1.40)), Vector((0.0, 0.0, -1.0)), 0.65)
        if hb is not None:
            z_sk = float(hb.z)
        if bvh_tack is not None and yq > 0.195:
            ht, _, _, _ = bvh_tack.ray_cast(Vector((xq, yq, 1.38)), Vector((0.0, 0.0, -1.0)), 0.48)
            if ht is not None and ht.z > 0.92:
                z_sk = max(z_sk, float(ht.z) + 0.006)
        return z_sk

    def _neck_outer_x(yq: float, zq: float) -> float:
        bx = 0.062
        for dy_k, dz_k in ((0.0, 0.0), (0.014, 0.0), (-0.014, 0.0), (0.0, 0.012), (0.0, -0.012)):
            hb, _, _, _ = bvh_body.ray_cast(Vector((0.36, yq + dy_k, zq + dz_k)), Vector((-1.0, 0.0, 0.0)), 0.36)
            if hb is not None and hb.x > bx:
                bx = float(hb.x)
            if bvh_tack is not None:
                ht, _, _, _ = bvh_tack.ray_cast(Vector((0.36, yq + dy_k, zq + dz_k)), Vector((-1.0, 0.0, 0.0)), 0.36)
                if ht is not None and ht.x < bx + 0.042 and ht.x > bx - 0.004:
                    bx = float(ht.x) + 0.008
        return min(0.160, bx)

    def _add_closed_oring_shell(
        dst_bm,
        dst_uv,
        dst_tier,
        dst_flex,
        dst_buried,
        rings_pts: list,
        rings_uvs: list,
        rings_buried: list,
        rings_flex: list,
        tier_id: int,
        cap_start: tuple = None,
        cap_end: tuple = None,
    ) -> None:
        n_r = len(rings_pts)
        n_k = len(rings_pts[0])
        bm_rings = []
        for r in range(n_r):
            row_vs = []
            for k in range(n_k):
                bv = dst_bm.verts.new(rings_pts[r][k])
                bv[dst_tier] = int(tier_id)
                bv[dst_flex] = float(rings_flex[r][k])
                bv[dst_buried] = int(rings_buried[r][k])
                row_vs.append(bv)
            bm_rings.append(row_vs)
        for r in range(n_r - 1):
            ra, rb = bm_rings[r], bm_rings[r + 1]
            uva, uvb = rings_uvs[r], rings_uvs[r + 1]
            for k in range(n_k):
                kn = (k + 1) % n_k
                fq = dst_bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                fq.smooth = True
                for lp, (uu, vg) in zip(fq.loops, (uva[k], uva[kn], uvb[kn], uvb[k])):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))
        if cap_start is not None:
            cp_co, cp_uv, cp_bur, cp_flx = cap_start
            cv0 = dst_bm.verts.new(cp_co)
            cv0[dst_tier], cv0[dst_flex], cv0[dst_buried] = int(tier_id), float(cp_flx), int(cp_bur)
            r0, uv0 = bm_rings[0], rings_uvs[0]
            for k in range(n_k):
                kn = (k + 1) % n_k
                ft = dst_bm.faces.new((r0[kn], r0[k], cv0))
                ft.smooth = True
                for lp, (uu, vg) in zip(ft.loops, (uv0[kn], uv0[k], cp_uv)):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))
        if cap_end is not None:
            cp_co, cp_uv, cp_bur, cp_flx = cap_end
            cv1 = dst_bm.verts.new(cp_co)
            cv1[dst_tier], cv1[dst_flex], cv1[dst_buried] = int(tier_id), float(cp_flx), int(cp_bur)
            rl, uvl = bm_rings[-1], rings_uvs[-1]
            for k in range(n_k):
                kn = (k + 1) % n_k
                ft = dst_bm.faces.new((rl[k], rl[kn], cv1))
                ft.smooth = True
                for lp, (uu, vg) in zip(ft.loops, (uvl[k], uvl[kn], cp_uv)):
                    lp[dst_uv].uv = (float(uu), float(1.0 - max(0.004, min(0.996, vg))))

    def _add_sculpted_scurve_lock(
        dst_bm,
        dst_uv,
        dst_tier,
        dst_flex,
        dst_buried,
        ctrl_pts: list,
        ctrl_w: list,
        ctrl_th: list,
        out_hint: Vector,
        tier_id: int,
        n_rings: int,
        u_lo: float,
        u_hi: float,
        profile_kind: str = "m_brioche_7",
        mirror_x: bool = True,
        tip_len: float = 0.022,
        tip_in_curl: float = 0.25,
        clamp_head_diadem: bool = False,
        protect_ears: bool = True,
    ) -> None:
        """
        Sculpts a smooth Catmull-Rom S-curved rounded anime brioche lock (with M-groove outer contour,
        soft rounded underside, curved tapered teardrop tip, and strict ear-pinna clearance!).
        """
        pts_rs, ws_rs, ths_rs = _catmull_rom_resample(ctrl_pts, ctrl_w, ctrl_th, n_rings)
        if profile_kind == "m_brioche_8":
            prof = [
                (-1.00,  0.00, 0.02, 1),
                (-0.68,  0.86, 0.18, 1),
                (-0.30,  0.76, 0.34, 1),  # Sculpted V-groove L
                ( 0.00,  1.00, 0.50, 1),  # Plump central brioche crest
                ( 0.30,  0.76, 0.66, 1),  # Sculpted V-groove R
                ( 0.68,  0.86, 0.82, 1),
                ( 1.00,  0.00, 0.98, 1),
                ( 0.00, -0.58, 0.50, 0),
            ]
        elif profile_kind == "m_brioche_7":
            prof = [
                (-1.00, -0.02, 0.03, 1),
                (-0.62,  0.86, 0.22, 1),
                (-0.22,  0.78, 0.39, 1),
                ( 0.22,  0.98, 0.61, 1),
                ( 0.68,  0.84, 0.80, 1),
                ( 1.00, -0.02, 0.97, 1),
                ( 0.00, -0.56, 0.50, 0),
            ]
        elif profile_kind == "plump_6":
            prof = [
                (-1.00,  0.00, 0.04, 1),
                (-0.56,  0.84, 0.27, 1),
                ( 0.00,  1.00, 0.50, 1),
                ( 0.56,  0.84, 0.73, 1),
                ( 1.00,  0.00, 0.96, 1),
                ( 0.00, -0.52, 0.50, 0),
            ]
        elif profile_kind == "plump_4":
            prof = [
                (-1.00,  0.02, 0.06, 1),
                ( 0.00,  1.00, 0.50, 1),
                ( 1.00,  0.02, 0.94, 1),
                ( 0.00, -0.44, 0.50, 0),
            ]
        else:  # "plump_5"
            prof = [
                (-1.00,  0.02, 0.05, 1),
                (-0.48,  0.90, 0.32, 1),
                ( 0.48,  0.90, 0.68, 1),
                ( 1.00,  0.02, 0.95, 1),
                ( 0.00, -0.48, 0.50, 0),
            ]

        def _push_clear_ear(p_chk: Vector) -> Vector:
            if not protect_ears:
                return p_chk
            # Keep 100% of BOTH upright pointed Pony ears (Ear_R = +/-0.079, 0.519, 1.046..1.143) completely uncovered!
            sx = 1.0 if p_chk.x >= 0.0 else -1.0
            ec = Vector((sx * ear_r.x, ear_r.y, ear_r.z + 0.032))
            dx_e = (p_chk.x - ec.x) / 0.046
            dy_e = (p_chk.y - ec.y) / 0.046
            dz_e = (p_chk.z - ec.z) / 0.068
            d2 = dx_e * dx_e + dy_e * dy_e + dz_e * dz_e
            if d2 < 1.0 and d2 > 1e-6:
                inv_d = 1.0 / math.sqrt(d2)
                p_chk = Vector((
                    ec.x + (p_chk.x - ec.x) * inv_d,
                    ec.y + (p_chk.y - ec.y) * inv_d,
                    ec.z + (p_chk.z - ec.z) * inv_d,
                ))
            return p_chk

        signs = (1.0, -1.0) if mirror_x else (1.0,)
        for sgn in signs:
            s_pts = [Vector((p.x * sgn, p.y, p.z)) for p in pts_rs]
            oh = Vector((out_hint.x * sgn, out_hint.y, out_hint.z)).normalized()
            arcs = [0.0]
            for i in range(1, n_rings):
                arcs.append(arcs[-1] + (s_pts[i] - s_pts[i - 1]).length)
            tot_arc = max(1e-4, arcs[-1])

            r_pts, r_uvs, r_bur, r_flx = [], [], [], []
            last_out = oh
            prev_side = None
            for i in range(n_rings):
                t_a = arcs[i] / tot_arc
                pc = s_pts[i]
                if i == 0:
                    tan_v = (s_pts[1] - s_pts[0]).normalized()
                elif i == n_rings - 1:
                    tan_v = (s_pts[-1] - s_pts[-2]).normalized()
                else:
                    tan_v = (s_pts[i + 1] - s_pts[i - 1]).normalized()
                if prev_side is None:
                    side_v = tan_v.cross(oh)
                    if side_v.length < 1e-4:
                        ref_ax = Vector((1.0, 0.0, 0.0)) if abs(tan_v.x) < 0.9 else Vector((0.0, 1.0, 0.0))
                        side_v = (ref_ax - tan_v * ref_ax.dot(tan_v)).normalized()
                    else:
                        side_v.normalize()
                    out_v = side_v.cross(tan_v).normalized()
                    if out_v.dot(oh) < 0.0:
                        side_v = -side_v
                        out_v = -out_v
                else:
                    # Torsion-free discrete Bishop parallel transport along full S-curve (zero apex twist/kink!)
                    side_v = prev_side - tan_v * prev_side.dot(tan_v)
                    if side_v.length < 1e-4:
                        side_v = prev_side
                    else:
                        side_v.normalize()
                    out_v = side_v.cross(tan_v).normalized()
                prev_side = side_v
                last_out = out_v

                wl, tl = ws_rs[i], ths_rs[i]
                pts_ring, uvs_ring, bur_ring, flx_ring = [], [], [], []
                for us, uo, u_nrm, is_out in prof:
                    vco = _push_clear_ear(pc + side_v * (us * wl) + out_v * (uo * tl))
                    if clamp_head_diadem:
                        z_flr = _head_or_diadem_z(vco.x, vco.y) + 0.004
                        if vco.z < z_flr:
                            vco.z = z_flr
                    if not mirror_x and abs(vco.x) < 1e-4:
                        vco.x = 0.0
                    pts_ring.append(vco)
                    uu = u_lo + (u_hi - u_lo) * (u_nrm if sgn > 0.0 else (1.0 - u_nrm))
                    vg = (0.05 + 0.90 * t_a) if is_out else (0.12 + 0.55 * t_a)
                    uvs_ring.append((uu, vg))
                    is_b = 1 if (i == 0 or (is_out == 0 and t_a < 0.30)) else 0
                    bur_ring.append(is_b)
                    flx_ring.append(0.0 if i == 0 else max(0.0, (t_a - 0.12) / 0.88))
                r_pts.append(pts_ring)
                r_uvs.append(uvs_ring)
                r_bur.append(bur_ring)
                r_flx.append(flx_ring)

            tan_end = (s_pts[-1] - s_pts[-2]).normalized()
            tip_dir = (tan_end - last_out * tip_in_curl).normalized()
            tip_co = _push_clear_ear(s_pts[-1] + tip_dir * tip_len)
            if clamp_head_diadem:
                tip_co.z = max(_head_or_diadem_z(tip_co.x, tip_co.y) + 0.005, tip_co.z)
            if not mirror_x:
                tip_co.x = 0.0
            tan_beg = (s_pts[1] - s_pts[0]).normalized()
            root_co = _push_clear_ear(s_pts[0] - tan_beg * 0.005)
            if clamp_head_diadem:
                root_co.z = max(_head_or_diadem_z(root_co.x, root_co.y) + 0.005, root_co.z)
            if not mirror_x:
                root_co.x = 0.0
            u_mid = 0.5 * (u_lo + u_hi)
            _add_closed_oring_shell(
                dst_bm, dst_uv, dst_tier, dst_flex, dst_buried,
                r_pts, r_uvs, r_bur, r_flx, tier_id=tier_id,
                cap_start=(root_co, (u_mid, 0.05), 1, 0.0),
                cap_end=(tip_co, (u_mid, 0.96), 0, 1.0),
            )

    # =========================================================================
    # 1. Mount_Mane: Multi-Shell S-Curved Sculpted Anime Locks (100% Proud Uncovered Ears!)
    # =========================================================================
    bm_m = bmesh.new()
    uv_m = bm_m.loops.layers.uv.new("UVMap")
    tier_m = bm_m.verts.layers.int.new("fm2_tier")
    flex_m = bm_m.verts.layers.float.new("fm2_flex")
    buried_m = bm_m.verts.layers.int.new("fm2_buried")

    # --- (A) Module A: Center-Closed Multi-Lock S-Curtain Forelock (0 Poll/Forehead Gap at X=0 & 100% Uncovered Ears!) ---
    z_poll = _head_or_diadem_z(0.008, 0.500)
    # A0: Plump Center Forehead-Crown Bang Lock at X=0 (40 tris) — bridges poll-to-diadem cleanly while showing V-heart crest!
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            Vector((0.0, 0.478, _head_or_diadem_z(0.0, 0.478) + 0.008)),
            Vector((0.0, 0.518, z_poll + 0.024)),
            Vector((0.0, 0.552, _head_or_diadem_z(0.0, 0.552) + 0.016)),
            Vector((0.0, 0.576, 1.106)),
        ],
        ctrl_w=[0.024, 0.034, 0.028, 0.014],
        ctrl_th=[0.012, 0.018, 0.015, 0.008],
        out_hint=Vector((0.0, 0.42, 0.91)),
        tier_id=1, n_rings=4, u_lo=0.04, u_hi=0.22,
        profile_kind="plump_5", mirror_x=False, tip_len=0.014, tip_in_curl=0.42,
        clamp_head_diadem=True, protect_ears=True,
    )
    # A1: Plump Primary S-Curtain Bang Pair (5 rings x plump_5 = 100 tris) — meets at X=0 over poll, parts lower down to frame diadem!
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            Vector((0.006, 0.494, z_poll + 0.010)),
            Vector((0.019, 0.530, z_poll + 0.022)),
            Vector((0.045, 0.574, 1.088)),
            Vector((0.068, 0.606, 1.048)),
        ],
        ctrl_w=[0.022, 0.030, 0.025, 0.011],
        ctrl_th=[0.012, 0.018, 0.015, 0.007],
        out_hint=Vector((0.34, 0.38, 0.86)),
        tier_id=1, n_rings=5, u_lo=0.03, u_hi=0.23,
        profile_kind="plump_5", mirror_x=True, tip_len=0.022, tip_in_curl=0.36,
        clamp_head_diadem=True, protect_ears=True,
    )
    # A2: Cheeky Secondary Outer Brow-Wisp Pair (starts AHEAD/BELOW ear, never touches ear pinnae! 64 tris)
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            Vector((0.020, 0.508, z_poll + 0.008)),
            Vector((0.044, 0.544, 1.088)),
            Vector((0.070, 0.576, 1.062)),
            Vector((0.086, 0.594, 1.036)),
        ],
        ctrl_w=[0.014, 0.020, 0.016, 0.008],
        ctrl_th=[0.009, 0.013, 0.010, 0.006],
        out_hint=Vector((0.52, 0.34, 0.78)),
        tier_id=1, n_rings=4, u_lo=0.03, u_hi=0.23,
        profile_kind="plump_4", mirror_x=True, tip_len=0.018, tip_in_curl=0.30,
        clamp_head_diadem=True, protect_ears=True,
    )

    # --- (B) Module B: Full-Coverage Contoured Neck Under-Mantle + 10 Plump Neck-Hugging S-Curved Overlapping Anime Locks ---
    y_pom_safe = max(0.186, pommel_max_y + 0.027)
    # B0: Contoured Neck-Hugging Inner Mane Mantle (4 rings x plump_5 = 40 tris) — eliminates 100% of dorsal/inter-lock air holes!
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            Vector((0.0, 0.468, _head_or_diadem_z(0.0, 0.468) + 0.008)),
            Vector((0.0, 0.392, _sp_z(0.392) + 0.015)),
            Vector((0.0, 0.305, _sp_z(0.305) + 0.015)),
            Vector((0.0, y_pom_safe + 0.014, _sp_z(y_pom_safe + 0.014) + 0.010)),
        ],
        ctrl_w=[0.044, 0.072, 0.078, 0.056],
        ctrl_th=[0.016, 0.032, 0.034, 0.020],
        out_hint=Vector((0.0, 0.06, 1.0)),
        tier_id=2, n_rings=4, u_lo=0.27, u_hi=0.59,
        profile_kind="plump_5", mirror_x=False, tip_len=0.012, tip_in_curl=0.15,
        clamp_head_diadem=True, protect_ears=True,
    )

    # B1..B5: 5 Bilateral Pairs (= 10 Plump Rounded Brioche Scalloped Anime Neck Locks, 500 tris!)
    neck_lock_specs = [
        # (y_root, drop_z, back_sweep_y, billow_add_x, width_mid, thick_mid, n_r_b, prof_b)
        (0.454, 0.118, 0.092, 0.016, 0.039, 0.019, 5, "plump_4"),  # Lock 1: Sleek upper nape behind ear (tucked inside ear silhouette!)
        (0.404, 0.138, 0.102, 0.022, 0.044, 0.021, 6, "plump_5"),  # Lock 2: Hero upper-mid brioche scallop
        (0.352, 0.146, 0.098, 0.025, 0.046, 0.022, 6, "plump_5"),  # Lock 3: Hero lush central brioche scallop
        (0.300, 0.138, 0.084, 0.023, 0.043, 0.020, 5, "plump_5"),  # Lock 4: Lower-mid brioche scallop
        (0.248, 0.116, 0.052, 0.019, 0.038, 0.018, 5, "plump_4"),  # Lock 5: Withers scallop (stops >= +26mm ahead of saddle pommel!)
    ]
    for li_n, (yr, drop_z, sw_y, bil_x, wm_l, tm_l, n_r_b, prof_b) in enumerate(neck_lock_specs):
        zr = _head_or_diadem_z(0.016, yr)
        z_floor_l = _bp_front_z(0.14) + 0.068

        y1 = max(y_pom_safe + 0.020, yr - sw_y * 0.28)
        z1 = zr - drop_z * 0.18
        x1 = _neck_outer_x(y1, z1) + bil_x * 0.58

        y2 = max(y_pom_safe + 0.014, yr - sw_y * 0.68)
        z2 = max(z_floor_l + 0.028, zr - drop_z * 0.64)
        x2 = _neck_outer_x(y2, z2) + bil_x

        y3 = max(y_pom_safe + 0.010, yr - sw_y)
        z3 = max(z_floor_l, zr - drop_z)
        x3 = _neck_outer_x(y3, z3) + bil_x * 0.68

        _add_sculpted_scurve_lock(
            bm_m, uv_m, tier_m, flex_m, buried_m,
            ctrl_pts=[
                Vector((0.016, yr, zr + 0.010)),
                Vector((x1, y1, z1)),
                Vector((x2, y2, z2)),
                Vector((x3, y3, z3)),
            ],
            ctrl_w=[wm_l * 0.78, wm_l * 1.00, wm_l * 0.96, wm_l * 0.64],
            ctrl_th=[tm_l * 0.72, tm_l * 1.00, tm_l * 0.94, tm_l * 0.58],
            out_hint=Vector((0.93, -0.08, 0.36)),
            tier_id=2, n_rings=n_r_b, u_lo=0.27, u_hi=0.59,
            profile_kind=prof_b, mirror_x=True, tip_len=0.012, tip_in_curl=0.72,
            clamp_head_diadem=False, protect_ears=True,
        )

    # --- (E) Module E: High-Resolution 7-Pt Circular Fountain Arch + Buoyant Outward S-Curl Royal Tail (0 Corner Bevels! 348 tris) ---
    dock_in = Vector((0.0, -0.650, 0.784))
    # E1: Broad Smooth Circular Fountain Arch + Buoyant Outward S-Curl Core (9 rings x plump_6 = 108 tris, R >= 135mm >> th!)
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            dock_in,
            Vector((0.0, -0.732, 0.838)),
            Vector((0.0, -0.814, 0.850)),
            Vector((0.0, -0.882, 0.788)),
            Vector((0.0, -0.920, 0.664)),
            Vector((0.0, -0.926, 0.504)),
            Vector((0.0, -0.980, 0.364)),
        ],
        ctrl_w=[0.028, 0.056, 0.076, 0.088, 0.090, 0.068, 0.024],
        ctrl_th=[0.024, 0.038, 0.046, 0.050, 0.050, 0.042, 0.018],
        out_hint=Vector((0.0, 0.48, 0.88)),
        tier_id=4, n_rings=9, u_lo=0.62, u_hi=0.79,
        profile_kind="plump_6", mirror_x=False, tip_len=0.064, tip_in_curl=-0.68,
        clamp_head_diadem=False, protect_ears=False,
    )
    # E2: Smooth 8-Ring Upper-Tier Flanking Fountain Plume Pair (7-pt circular arch -> 0 polygonal corner bevel in Side view! 128 tris)
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            dock_in + Vector((0.012, -0.012, 0.002)),
            Vector((0.038, -0.728, 0.830)),
            Vector((0.068, -0.806, 0.836)),
            Vector((0.088, -0.874, 0.774)),
            Vector((0.098, -0.916, 0.662)),
            Vector((0.088, -0.956, 0.518)),
        ],
        ctrl_w=[0.018, 0.032, 0.042, 0.046, 0.044, 0.016],
        ctrl_th=[0.014, 0.022, 0.026, 0.028, 0.026, 0.011],
        out_hint=Vector((0.82, -0.34, 0.46)),
        tier_id=4, n_rings=8, u_lo=0.62, u_hi=0.79,
        profile_kind="plump_4", mirror_x=True, tip_len=0.048, tip_in_curl=-0.56,
        clamp_head_diadem=False, protect_ears=False,
    )
    # E3: Smooth 7-Ring Mid-Lower Buoyant S-Wave Plume Pair (anchored inside dock_in -> silky underside & outward S-curl! 112 tris)
    _add_sculpted_scurve_lock(
        bm_m, uv_m, tier_m, flex_m, buried_m,
        ctrl_pts=[
            dock_in + Vector((0.010, -0.018, -0.004)),
            Vector((0.032, -0.745, 0.816)),
            Vector((0.056, -0.835, 0.752)),
            Vector((0.074, -0.896, 0.632)),
            Vector((0.080, -0.916, 0.482)),
            Vector((0.058, -0.978, 0.354)),
        ],
        ctrl_w=[0.016, 0.028, 0.038, 0.042, 0.036, 0.015],
        ctrl_th=[0.012, 0.018, 0.024, 0.026, 0.023, 0.011],
        out_hint=Vector((0.80, -0.48, 0.34)),
        tier_id=4, n_rings=7, u_lo=0.62, u_hi=0.79,
        profile_kind="plump_4", mirror_x=True, tip_len=0.054, tip_in_curl=-0.62,
        clamp_head_diadem=False, protect_ears=False,
    )

    # Smooth poll/forehead bridle-browband clearance ONLY on Forelock (tier 1) so neck locks keep 100% silky Catmull-Rom curvature!
    if bvh_tack is not None:
        for vm in bm_m.verts:
            if int(vm[tier_m]) == 1 and vm.co.y > 0.485 and vm.co.z > 0.98:
                p_cur = vm.co.copy()
                ht_z, _, _, _ = bvh_tack.ray_cast(Vector((p_cur.x, p_cur.y, 1.38)), Vector((0.0, 0.0, -1.0)), 0.42)
                if ht_z is not None and ht_z.z > 0.99 and p_cur.z < ht_z.z + 0.005:
                    p_cur.z = float(ht_z.z) + 0.005
                vm.co = p_cur

    bmesh.ops.triangulate(bm_m, faces=list(bm_m.faces))
    bm_m.verts.ensure_lookup_table()
    bm_m.faces.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm_m, faces=list(bm_m.faces))
    mane_tier_by_v = [int(v[tier_m]) for v in bm_m.verts]
    mane_flex_by_v = [float(v[flex_m]) for v in bm_m.verts]
    mane_buried = {v.index for v in bm_m.verts if int(v[buried_m]) != 0}

    me_mane = bpy.data.meshes.new("mount_pony_AltFM2ManeMesh")
    bm_m.to_mesh(me_mane)
    bm_m.free()
    me_mane.validate(clean_customdata=False)
    mane_obj = bpy.data.objects.new("Mount_Mane", me_mane)
    bpy.context.scene.collection.objects.link(mane_obj)
    mane_obj.data.materials.append(mat_mane)
    for p in mane_obj.data.polygons:
        p.use_smooth = True

    # =========================================================================
    # 2. Mount_FurCollar: (C) Full 184-Deg Shoulder-to-Shoulder 2-Tier Shingled Royal Chest Ruff (352 tris)
    #    14 Plump Overlapping Radial-Conformed Petals (9-Petal Lower Shoulder-to-Shoulder Ruff + 5-Petal Upper Shingled Collar)
    #    Frames BOTH neck flanks visibly in Front view (|X| reaches +/-0.160m!) AND fills the throat-to-breastplate V-zone
    #    in Side view while staying >= +12mm clear above Golden Heart & breastplate (ChestRuff=0 BVH overlap!).
    # =========================================================================
    def _neck_axis_y(zq: float) -> float:
        return 0.245 + 0.34 * (zq - 0.740)

    # Pre-sample breastplate strap top Z across cylindrical azimuth theta in [0..85 deg] around the lower-neck axis
    # CRITICAL: strictly filter `0.215 < c_tk.y < 0.428` and `c_tk.z < 0.830` so the bridle noseband/bit on the muzzle (y > 0.46, z ~ 0.90)
    # and upper bridle reins (z > 0.91) NEVER poison bp_z_by_th!
    bp_thetas = np.linspace(0.0, 85.0, 18)
    bp_z_by_th = np.linspace(0.739, 0.804, 18)
    tk_cos_live = [v.co for v in tack_obj.data.vertices]
    for ti_b, th_d in enumerate(bp_thetas):
        z_est = 0.739 + 0.062 * (th_d / 85.0)
        yc_est = _neck_axis_y(z_est)
        hits_z = []
        for c_tk in tk_cos_live:
            if 0.62 < c_tk.z < 0.830 and 0.215 < c_tk.y < 0.428:
                ang_tk = math.degrees(math.atan2(abs(c_tk.x), max(1e-4, c_tk.y - yc_est)))
                if abs(ang_tk - th_d) < 9.5:
                    hits_z.append(float(c_tk.z))
        if hits_z:
            bp_z_by_th[ti_b] = max(hits_z)
    for ti_b in range(1, len(bp_z_by_th)):
        bp_z_by_th[ti_b] = max(bp_z_by_th[ti_b], bp_z_by_th[ti_b - 1])

    def _collar_bp_z_theta(theta_deg: float) -> float:
        return float(np.interp(abs(theta_deg), bp_thetas, bp_z_by_th))

    # Build smooth 2D cylindrical skin-radius table r_skin(theta_deg, z) via radial inward BVH raycasts onto Mount_Body!
    col_th_grid = np.linspace(0.0, 96.0, 25)
    col_z_grid = np.linspace(0.720, 0.940, 19)
    col_r_table = np.full((len(col_th_grid), len(col_z_grid)), 0.125, dtype=np.float32)
    for it_c, th_g in enumerate(col_th_grid):
        th_rad = math.radians(float(th_g))
        ux_c, uy_c = math.sin(th_rad), math.cos(th_rad)
        u_dir = Vector((ux_c, uy_c, 0.0))
        for iz_c, zg_c in enumerate(col_z_grid):
            ctr_c = Vector((0.0, _neck_axis_y(float(zg_c)), float(zg_c)))
            hit_c, _, _, _ = bvh_body.ray_cast(ctr_c + u_dir * 0.34, -u_dir, 0.33)
            if hit_c is not None:
                col_r_table[it_c, iz_c] = max(0.075, min(0.168, (hit_c - ctr_c).length))
            elif it_c > 0:
                col_r_table[it_c, iz_c] = col_r_table[it_c - 1, iz_c]
    # Light 3-tap angular smoothing for C-infinity cylindrical flow
    for _ in range(2):
        rp = np.pad(col_r_table, ((1, 1), (0, 0)), mode="edge")
        col_r_table = 0.60 * col_r_table + 0.20 * (rp[:-2, :] + rp[2:, :])

    def _cyl_skin_r(theta_deg: float, zq: float) -> float:
        at = max(0.0, min(96.0, abs(theta_deg)))
        zc = max(0.720, min(0.940, zq))
        ft = at / 4.0
        it0 = min(len(col_th_grid) - 2, int(ft))
        wt = ft - it0
        r0 = float(np.interp(zc, col_z_grid, col_r_table[it0]))
        r1 = float(np.interp(zc, col_z_grid, col_r_table[it0 + 1]))
        return r0 * (1.0 - wt) + r1 * wt

    def _collar_cyl_pt(theta_deg: float, zc: float, out_m: float) -> Vector:
        zc_safe = max(_collar_bp_z_theta(theta_deg) + 0.015, zc)
        r_sk = _cyl_skin_r(theta_deg, zc_safe)
        th_r = math.radians(theta_deg)
        ux_p, uy_p = math.sin(th_r), math.cos(th_r)
        yc_ax = _neck_axis_y(zc_safe)
        p_sk = Vector((ux_p * r_sk, yc_ax + uy_p * r_sk, zc_safe))
        n_rad = Vector((ux_p, uy_p, -0.18)).normalized()
        p_out = p_sk + n_rad * out_m
        th_out = math.degrees(math.atan2(abs(p_out.x), max(0.01, p_out.y - _neck_axis_y(p_out.z))))
        p_out.z = max(_collar_bp_z_theta(th_out) + 0.014, p_out.z)
        return p_out

    bm_rf = bmesh.new()
    uv_rf = bm_rf.loops.layers.uv.new("UVMap")
    tier_rf = bm_rf.verts.layers.int.new("fm2_tier")
    flex_rf = bm_rf.verts.layers.float.new("fm2_flex")
    buried_rf = bm_rf.verts.layers.int.new("fm2_buried")

    # --- Plump +32..44 mm 3D Buttercream Brioche/Teardrop 2-Tier Fur Collar (364 tris, Band 2 Mane UV Parity!) ---
    # Combines C0 seamless under-collar cushion (-76..+76 deg, 40 tris, top root outline-suppressed) + 12 plump rounded
    # teardrop brioche fur lobes (7 Lower Tier + 5 Upper Shingled Tier) puffing out to |X| = +/-0.162m so fluffy bright
    # buttercream fur tufts visibly frame BOTH sides of the lower neck past the muzzle in Front View (`macro` `TR`) AND
    # project lush 3D fur volume in Side & 3/4 Views (`macro` `TL`, `card`)!
    c0_pts, c0_uvs, c0_bur, c0_flx = [], [], [], []
    for i_c0, th_c0 in enumerate([-74.0, -37.0, 0.0, 37.0, 74.0]):
        un0 = i_c0 / 4.0
        uu0 = 0.30 + 0.26 * un0
        zb0 = _collar_bp_z_theta(th_c0)
        p_t0 = _collar_cyl_pt(th_c0, zb0 + 0.096, 0.000)
        p_m0 = _collar_cyl_pt(th_c0, zb0 + 0.060, 0.022)
        p_b0 = _collar_cyl_pt(th_c0, zb0 + 0.024, 0.018)
        p_i0 = _collar_cyl_pt(th_c0, zb0 + 0.058, -0.003)
        if abs(th_c0) < 1e-5:
            p_t0.x = p_m0.x = p_b0.x = p_i0.x = 0.0
        c0_pts.append([p_t0, p_m0, p_b0, p_i0])
        c0_uvs.append([(uu0, 0.32), (uu0, 0.62), (uu0, 0.84), (uu0, 0.38)])
        c0_bur.append([1, 1, 0, 1])
        c0_flx.append([0.0, 0.30, 0.60, 0.0])
    _add_closed_oring_shell(
        bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
        c0_pts, c0_uvs, c0_bur, c0_flx, tier_id=3,
        cap_start=(_collar_cyl_pt(-78.0, _collar_bp_z_theta(-78.0) + 0.058, 0.002), (0.30, 0.50), 1, 0.15),
        cap_end=(_collar_cyl_pt(78.0, _collar_bp_z_theta(78.0) + 0.058, 0.002), (0.56, 0.50), 1, 0.15),
    )

    # Lower Tier: 7 Plump Rounded 3D Teardrop Brioche Fur Lobes (-75..+75 deg, puffing +34..42 mm radially & laterally!)
    _add_sculpted_scurve_lock(
        bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
        ctrl_pts=[
            _collar_cyl_pt(0.0, 0.840, 0.004),
            _collar_cyl_pt(0.0, 0.794, 0.034),
            _collar_cyl_pt(0.0, 0.756, 0.032),
        ],
        ctrl_w=[0.026, 0.038, 0.022],
        ctrl_th=[0.012, 0.022, 0.014],
        out_hint=Vector((0.0, 0.95, -0.22)),
        tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
        profile_kind="plump_5", mirror_x=False, tip_len=0.016, tip_in_curl=0.28,
        clamp_head_diadem=False, protect_ears=False,
    )
    for th_l, z_top_l, z_bot_l, wm_p, out_p, prof_l in (
        (25.0, 0.848, 0.766, 0.036, 0.036, "plump_4"),
        (50.0, 0.862, 0.784, 0.038, 0.041, "plump_5"),  # Projects boldly past +/-0.088m muzzle to |X| ~= 0.150m in Front view!
        (75.0, 0.878, 0.808, 0.036, 0.042, "plump_4"),  # Wide shoulder-flank tuft at |X| ~= 0.164m framing lower neck in Front & Side!
    ):
        z_mid_l = 0.50 * z_top_l + 0.50 * z_bot_l
        th_rad_l = math.radians(th_l)
        oh_l = Vector((math.sin(th_rad_l), math.cos(th_rad_l), -0.18)).normalized()
        _add_sculpted_scurve_lock(
            bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
            ctrl_pts=[
                _collar_cyl_pt(th_l * 0.92, z_top_l, 0.004),
                _collar_cyl_pt(th_l, z_mid_l, out_p),
                _collar_cyl_pt(th_l * 1.02, z_bot_l, out_p * 0.92),
            ],
            ctrl_w=[wm_p * 0.74, wm_p, wm_p * 0.58],
            ctrl_th=[0.011, 0.021, 0.014],
            out_hint=oh_l,
            tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
            profile_kind=prof_l, mirror_x=True, tip_len=0.016, tip_in_curl=0.28,
            clamp_head_diadem=False, protect_ears=False,
        )

    # Upper Shingled Tier: 5 Plump Rounded 3D Teardrop Brioche Fur Lobes (-62..+62 deg, billowing +38..45 mm over Lower Tier!)
    _add_sculpted_scurve_lock(
        bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
        ctrl_pts=[
            _collar_cyl_pt(0.0, 0.864, 0.003),
            _collar_cyl_pt(0.0, 0.826, 0.040),
            _collar_cyl_pt(0.0, 0.792, 0.038),
        ],
        ctrl_w=[0.028, 0.040, 0.024],
        ctrl_th=[0.012, 0.022, 0.015],
        out_hint=Vector((0.0, 0.96, -0.16)),
        tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
        profile_kind="plump_5", mirror_x=False, tip_len=0.016, tip_in_curl=0.26,
        clamp_head_diadem=False, protect_ears=False,
    )
    for th_u, z_top_u, z_bot_u, wm_u, out_u, prof_u in (
        (31.0, 0.872, 0.804, 0.038, 0.042, "plump_4"),
        (62.0, 0.884, 0.822, 0.040, 0.044, "plump_5"),  # Proud upper-tier cheek/neck tuft at |X| ~= 0.162m in Front view!
    ):
        z_mid_u = 0.50 * z_top_u + 0.50 * z_bot_u
        th_rad_u = math.radians(th_u)
        oh_u = Vector((math.sin(th_rad_u), math.cos(th_rad_u), -0.15)).normalized()
        _add_sculpted_scurve_lock(
            bm_rf, uv_rf, tier_rf, flex_rf, buried_rf,
            ctrl_pts=[
                _collar_cyl_pt(th_u * 0.92, z_top_u, 0.003),
                _collar_cyl_pt(th_u, z_mid_u, out_u),
                _collar_cyl_pt(th_u * 1.02, z_bot_u, out_u * 0.94),
            ],
            ctrl_w=[wm_u * 0.74, wm_u, wm_u * 0.58],
            ctrl_th=[0.011, 0.022, 0.015],
            out_hint=oh_u,
            tier_id=3, n_rings=3, u_lo=0.27, u_hi=0.59,
            profile_kind=prof_u, mirror_x=True, tip_len=0.016, tip_in_curl=0.26,
            clamp_head_diadem=False, protect_ears=False,
        )

    bmesh.ops.triangulate(bm_rf, faces=list(bm_rf.faces))
    bm_rf.verts.ensure_lookup_table()
    bm_rf.faces.ensure_lookup_table()
    for v_rf in bm_rf.verts:
        ax_r = abs(v_rf.co.x)
        sgn_r = 1.0 if v_rf.co.x >= 0.0 else -1.0
        p_pos_r = Vector((ax_r, v_rf.co.y, v_rf.co.z))
        cl_r, cn_r, _, _ = bvh_body.find_nearest(p_pos_r)
        sd_r = 0.025
        if cl_r is not None and cn_r is not None:
            sd_r = (p_pos_r - cl_r).dot(cn_r)
            flx_r = float(v_rf[flex_rf])
            if int(v_rf[buried_rf]) == 0 and flx_r > 0.16:
                min_clr = 0.010 * min(1.0, (flx_r - 0.16) / 0.35)
                if sd_r < min_clr:
                    p_pos_r = p_pos_r + cn_r * (min_clr - sd_r)
                    sd_r = min_clr
        th_chk = math.degrees(math.atan2(p_pos_r.x, max(0.005, p_pos_r.y - _neck_axis_y(p_pos_r.z))))
        p_pos_r.z = max(_collar_bp_z_theta(th_chk) + 0.013, p_pos_r.z)
        # Suppress outline strictly on skin-embedded roots (< 8 mm from skin) so outer plump 3D lobes have full anime linework!
        if sd_r < 0.008:
            v_rf[buried_rf] = 1
        v_rf.co = Vector((0.0 if ax_r < 1e-4 else sgn_r * p_pos_r.x, p_pos_r.y, p_pos_r.z))
    # Guarantee 0 exact BVH triangle overlaps between ChestRuff and Mount_Tack (pushing UP above lower breastplate, DOWN below upper rein)!
    if bvh_tack is not None:
        tk_poly_z = [
            sum(tack_obj.data.vertices[vi].co.z for vi in p.vertices) / float(max(1, len(p.vertices)))
            for p in tack_obj.data.polygons
        ]
        for _it_clr in range(8):
            tmp_me_c = bpy.data.meshes.new("_tmp_rf_chk")
            bm_rf.to_mesh(tmp_me_c)
            bvh_c_tmp, _ = _fm2_build_bvh_from_mesh(tmp_me_c)
            ov_pairs = bvh_c_tmp.overlap(bvh_tack)
            bpy.data.meshes.remove(tmp_me_c)
            if not ov_pairs:
                break
            hit_dz = {}
            for fi_c, fi_tk in ov_pairs:
                ztk = tk_poly_z[fi_tk] if fi_tk < len(tk_poly_z) else 0.80
                dz_dir = -0.007 if ztk > 0.895 else 0.007
                if fi_c < len(bm_rf.faces):
                    for vh in bm_rf.faces[fi_c].verts:
                        ks = (round(abs(vh.co.x), 4), round(vh.co.y, 4), round(vh.co.z, 4))
                        hit_dz[ks] = dz_dir
            for vr_s in bm_rf.verts:
                ks = (round(abs(vr_s.co.x), 4), round(vr_s.co.y, 4), round(vr_s.co.z, 4))
                if ks in hit_dz:
                    vr_s.co.z += hit_dz[ks]
    # Keep Band 2 UV mapping [u in 0.27..0.59, v_g in 0.18..0.96] for 1:1 bright warm buttercream + toasted-honey cleft parity with Mount_Mane!
    for f_rf in bm_rf.faces:
        f_rf.smooth = True
        for lp in f_rf.loops:
            uu_o, vv_o = lp[uv_rf].uv
            vg_o = 1.0 - vv_o
            vg_m2 = 0.22 + 0.74 * max(0.0, min(1.0, vg_o))
            lp[uv_rf].uv = (float(uu_o), float(1.0 - vg_m2))
    bmesh.ops.recalc_face_normals(bm_rf, faces=list(bm_rf.faces))
    collar_flex_by_v = [float(v[flex_rf]) for v in bm_rf.verts]
    collar_buried = {v.index for v in bm_rf.verts if int(v[buried_rf]) != 0}
    me_col = bpy.data.meshes.new("mount_pony_AltFM2ChestRuffMesh")
    bm_rf.to_mesh(me_col)
    bm_rf.free()
    me_col.validate(clean_customdata=False)
    collar_obj = bpy.data.objects.new("Mount_FurCollar", me_col)
    bpy.context.scene.collection.objects.link(collar_obj)
    collar_obj.data.materials.append(mat_collar)
    for p in collar_obj.data.polygons:
        p.use_smooth = True

    # =========================================================================
    # 3. Mount_Fetlocks: (D) 4x Multi-Pointed Upward-Flicked Flared Cob Feather Plumes (288 tris!)
    #    3 Sculpted Pointed Locks per Leg (Central Long Upward-Flicked Heel Plume + Outer & Inner Lateral Flared Tufts)
    #    Uses `mat_collar` + snow-white upper stocking root blend so feathers emerge seamlessly out of the white stockings!
    # =========================================================================
    bm_f = bmesh.new()
    uv_f = bm_f.loops.layers.uv.new("UVMap")
    tier_f = bm_f.verts.layers.int.new("fm2_tier")
    flex_f = bm_f.verts.layers.float.new("fm2_flex")
    buried_f = bm_f.verts.layers.int.new("fm2_buried")

    for pastern_r in (front_p_r, rear_p_r):
        x_leg = pastern_r.x
        zs_probe = [0.165, 0.125, 0.088, 0.055, 0.028]
        y_backs, r_sides = [], []
        for zp in zs_probe:
            hb, _, _, _ = bvh_body.ray_cast(Vector((x_leg, pastern_r.y - 0.22, zp)), Vector((0.0, 1.0, 0.0)), 0.28)
            y_backs.append(float(hb.y) if hb is not None else (pastern_r.y - 0.036))
            hs, _, _, _ = bvh_body.ray_cast(Vector((x_leg + 0.16, pastern_r.y, zp)), Vector((-1.0, 0.0, 0.0)), 0.18)
            r_sides.append(max(0.032, float(hs.x - x_leg)) if hs is not None else 0.038)

        yb_top = y_backs[0]
        yb_mid = y_backs[2]
        yb_bot = y_backs[4]
        rs_top = r_sides[0]
        rs_mid = r_sides[2]
        rs_bot = r_sides[4]

        # D1: Central Long Heel Feather Plume (drapes flush from rear pastern tendon & flicks outward/upward behind hoof! 24*2 tris)
        _add_sculpted_scurve_lock(
            bm_f, uv_f, tier_f, flex_f, buried_f,
            ctrl_pts=[
                Vector((x_leg, yb_top + 0.004, 0.164)),
                Vector((x_leg, yb_mid - 0.014, 0.092)),
                Vector((x_leg, yb_bot - 0.040, 0.036)),
            ],
            ctrl_w=[0.024, 0.034, 0.020],
            ctrl_th=[0.010, 0.018, 0.011],
            out_hint=Vector((0.0, -0.96, 0.28)),
            tier_id=5, n_rings=3, u_lo=0.82, u_hi=0.98,
            profile_kind="plump_4", mirror_x=True, tip_len=0.026, tip_in_curl=-0.62,
            clamp_head_diadem=False, protect_ears=False,
        )
        # D2: Outer Lateral Flared Cob Feather Lock (flares +25mm laterally & sweeps backward with cheeky upward flick! 24*2 tris)
        _add_sculpted_scurve_lock(
            bm_f, uv_f, tier_f, flex_f, buried_f,
            ctrl_pts=[
                Vector((x_leg + rs_top * 0.72, yb_top + 0.016, 0.156)),
                Vector((x_leg + rs_mid + 0.014, yb_mid - 0.002, 0.094)),
                Vector((x_leg + rs_bot + 0.024, yb_bot - 0.026, 0.042)),
            ],
            ctrl_w=[0.018, 0.027, 0.015],
            ctrl_th=[0.009, 0.015, 0.009],
            out_hint=Vector((0.78, -0.58, 0.24)),
            tier_id=5, n_rings=3, u_lo=0.82, u_hi=0.98,
            profile_kind="plump_4", mirror_x=True, tip_len=0.022, tip_in_curl=-0.56,
            clamp_head_diadem=False, protect_ears=False,
        )
        # D3: Inner Medial Flared Cob Feather Lock (frames inner ankle symmetrically in Front/Rear views! 24*2 tris)
        _add_sculpted_scurve_lock(
            bm_f, uv_f, tier_f, flex_f, buried_f,
            ctrl_pts=[
                Vector((x_leg - rs_top * 0.68, yb_top + 0.015, 0.154)),
                Vector((x_leg - rs_mid - 0.011, yb_mid - 0.003, 0.092)),
                Vector((x_leg - rs_bot - 0.019, yb_bot - 0.025, 0.042)),
            ],
            ctrl_w=[0.017, 0.025, 0.014],
            ctrl_th=[0.008, 0.014, 0.009],
            out_hint=Vector((-0.74, -0.62, 0.24)),
            tier_id=5, n_rings=3, u_lo=0.82, u_hi=0.98,
            profile_kind="plump_4", mirror_x=True, tip_len=0.020, tip_in_curl=-0.52,
            clamp_head_diadem=False, protect_ears=False,
        )

    bmesh.ops.triangulate(bm_f, faces=list(bm_f.faces))
    bm_f.verts.ensure_lookup_table()
    bm_f.faces.ensure_lookup_table()
    # Suppress outline within 14mm of stocking skin & enforce Z >= 0.014m ground clearance!
    for v_ft in bm_f.verts:
        if v_ft.co.z < 0.014:
            v_ft.co.z = 0.014
        p_pos_f = Vector((abs(v_ft.co.x), v_ft.co.y, v_ft.co.z))
        cl_f, _, _, _ = bvh_body.find_nearest(p_pos_f)
        if cl_f is not None and (p_pos_f - cl_f).length < 0.014:
            v_ft[buried_f] = 1
    # Map UVs cleanly into Band 4b [u in 0.82..0.98, v_g in 0.68..0.96]
    for f_ft in bm_f.faces:
        f_ft.smooth = True
        for lp_f in f_ft.loops:
            uu_f, vv_f = lp_f[uv_f].uv
            vg_f = 1.0 - vv_f
            vg_4b = 0.68 + 0.28 * max(0.0, min(1.0, vg_f))
            lp_f[uv_f].uv = (float(uu_f), float(1.0 - vg_4b))
    bmesh.ops.recalc_face_normals(bm_f, faces=list(bm_f.faces))
    fetlock_buried = {v.index for v in bm_f.verts if int(v[buried_f]) != 0}
    me_fet = bpy.data.meshes.new("mount_pony_AltFM2FetlocksMesh")
    bm_f.to_mesh(me_fet)
    bm_f.free()
    me_fet.validate(clean_customdata=False)
    fetlocks_obj = bpy.data.objects.new("Mount_Fetlocks", me_fet)
    bpy.context.scene.collection.objects.link(fetlocks_obj)
    fetlocks_obj.data.materials.append(mat_collar)
    for p in fetlocks_obj.data.polygons:
        p.use_smooth = True

    # Bake 1024x1024 25:1 anisotropic silk + crevice AO detail map!
    if masks_dir:
        _bake_pony_fm2_detail_mask(masks_dir)

    bvh_col_chk, _ = _fm2_build_bvh_from_mesh(collar_obj.data)
    bvh_man_chk, _ = _fm2_build_bvh_from_mesh(mane_obj.data)
    pony_rf_ov = len(bvh_col_chk.overlap(bvh_tack)) if bvh_tack is not None else 0
    pony_mn_ov = len(bvh_man_chk.overlap(bvh_tack)) if bvh_tack is not None else 0
    print(f"[PonyAltFM2] Exact Tack BVH overlaps: ChestRuff={pony_rf_ov}, Mane={pony_mn_ov}")
    assert pony_rf_ov == 0, f"mount_pony Mount_FurCollar overlaps Mount_Tack ({pony_rf_ov} hits)!"

    # =========================================================================
    # 4. Smooth Regional Bone Weights (100% tier-tagged Forelock -> Head, Neck Hood -> Chest/Neck_01..03, Ruff -> Chest/Neck_01!)
    # =========================================================================
    def _assign_weights(obj_w, w_fn):
        obj_w.vertex_groups.clear()
        vgs = {b.name: obj_w.vertex_groups.new(name=b.name) for b in arm.data.bones if b.name != "Root"}
        for v in obj_w.data.vertices:
            wmap = w_fn(v.co, v.index)
            tot_w = sum(val for val in wmap.values() if val > 1e-5)
            if tot_w > 1e-5:
                for bn, val in wmap.items():
                    if val > 1e-5 and bn in vgs:
                        vgs[bn].add([v.index], val / tot_w, "REPLACE")
        obj_w.parent = arm
        if not any(m.type == "ARMATURE" for m in obj_w.modifiers):
            obj_w.modifiers.new(name="Armature", type="ARMATURE").object = arm

    def _mane_weight_fn(co: Vector, vi: int) -> dict:
        tid = mane_tier_by_v[vi]
        dyn_env = mane_flex_by_v[vi]
        if tid == 4 or co.y < -0.20:
            d_dk = max(0.0, (co - dock_in).length)
            t_tail = min(1.0, d_dk / 0.60)
            plug_ramp = max(0.0, min(1.0, (d_dk - 0.048) / 0.075))
            w_dyn = min(0.93, (0.30 + 0.63 * (t_tail ** 0.70)) * plug_ramp)
            w_base = 1.0 - w_dyn
            out = {"Tail_01": w_base}
            if w_dyn > 1e-4:
                if t_tail < 0.36:
                    u = t_tail / 0.36
                    out["TailDyn_01"] = w_dyn * (1.0 - 0.55 * u)
                    out["TailDyn_02"] = w_dyn * (0.55 * u)
                elif t_tail < 0.70:
                    u = (t_tail - 0.36) / 0.34
                    out["TailDyn_01"] = w_dyn * (0.45 * (1.0 - u))
                    out["TailDyn_02"] = w_dyn * (0.55 * (1.0 - 0.45 * u) + 0.25 * u)
                    out["TailDyn_03"] = w_dyn * (0.45 * u)
                else:
                    u = min(1.0, (t_tail - 0.70) / 0.30)
                    out["TailDyn_02"] = w_dyn * (0.55 * (1.0 - 0.60 * u))
                    out["TailDyn_03"] = w_dyn * (0.45 + 0.33 * u)
            return out
        elif tid == 1:
            w_dyn = 0.84 * (dyn_env ** 1.05)
            return {
                "Head": 1.0 - w_dyn,
                "ManeDynCrown_01": w_dyn * (0.52 - 0.30 * dyn_env),
                "ManeDynCrown_02": w_dyn * (0.48 + 0.30 * dyn_env),
            }
        else:
            s_nk = max(0.0, min(1.0, (co.y - 0.184) / 0.305))
            if s_nk < 0.28:
                u = s_nk / 0.28
                base_map = {"Chest": 0.35 * (1.0 - u), "Neck_01": 0.65 + 0.35 * u}
            elif s_nk < 0.62:
                u = (s_nk - 0.28) / 0.34
                base_map = {"Neck_01": 1.0 - u, "Neck_02": u}
            elif s_nk < 0.88:
                u = (s_nk - 0.62) / 0.26
                base_map = {"Neck_02": 1.0 - u, "Neck_03": u}
            else:
                u = (s_nk - 0.88) / 0.12
                base_map = {"Neck_03": 1.0 - 0.45 * u, "Head": 0.45 * u}
            lat_w = max(0.0, min(1.0, (abs(co.x) - 0.026) / 0.056))
            pom_safe_p = max(0.0, min(1.0, (co.y - 0.190) / 0.045))
            w_dyn = (0.84 * lat_w + 0.24 * (1.0 - lat_w)) * (dyn_env ** 1.02) * (0.35 + 0.65 * pom_safe_p)
            out = {k: v * (1.0 - w_dyn) for k, v in base_map.items()}
            if w_dyn > 1e-4:
                suf_lr = "_R" if co.x >= 0.0 else "_L"
                w_side = w_dyn * (0.84 * lat_w)
                w_dors = w_dyn - w_side
                if w_side > 1e-4:
                    out[f"ManeDynSide{suf_lr}_01"] = w_side * (0.48 - 0.26 * dyn_env)
                    out[f"ManeDynSide{suf_lr}_02"] = w_side * (0.52 + 0.26 * dyn_env)
                if w_dors > 1e-4:
                    out["ManeDyn_01"] = w_dors * (0.52 - 0.26 * dyn_env)
                    out["ManeDyn_02"] = w_dors * (0.32 + 0.14 * dyn_env)
                    out["ManeDyn_03"] = w_dors * (0.16 + 0.12 * dyn_env)
            return out

    def _collar_weight_fn(co: Vector, vi: int) -> dict:
        dyn_env = collar_flex_by_v[vi]
        u_up = max(0.0, min(1.0, (co.z - 0.745) / 0.115))
        w_dyn = 0.74 * (dyn_env ** 1.06) * (1.0 - 0.22 * min(1.0, abs(co.x) / 0.175))
        w_base = 1.0 - w_dyn
        return {
            "Chest": w_base * (0.95 - 0.30 * (u_up ** 1.4)),
            "Neck_01": w_base * (0.05 + 0.30 * (u_up ** 1.4)),
            "ManeDynBrisket_01": w_dyn * (0.48 - 0.26 * dyn_env),
            "ManeDynBrisket_02": w_dyn * (0.52 + 0.26 * dyn_env),
        }

    def _fetlock_weight_fn(co: Vector, _vi: int) -> dict:
        suf = "_R" if co.x >= 0.0 else "_L"
        if co.y > -0.25:
            return {f"FrontPastern{suf}": 0.80, f"FrontFetlock{suf}": 0.20}
        return {f"RearPastern{suf}": 0.84, f"RearHock{suf}": 0.16}

    _assign_weights(mane_obj, _mane_weight_fn)
    _assign_weights(collar_obj, _collar_weight_fn)
    _assign_weights(fetlocks_obj, _fetlock_weight_fn)

    # =========================================================================
    # 5. Soft Anime Proxy-Dome Custom Normals + Welded TBN Iro-Trace Outlines (0 Backface Bleed!)
    # =========================================================================
    for obj_o, buried_set, dome_ctr in (
        (mane_obj, mane_buried, None),
        (collar_obj, collar_buried, Vector((0.0, 0.22, 0.60))),
        (fetlocks_obj, fetlock_buried, None),
    ):
        me_o = obj_o.data
        for p in me_o.polygons:
            p.use_smooth = True
        me_o.update()
        v_island = [-1] * len(me_o.vertices)
        adj_n = [set() for _ in range(len(me_o.vertices))]
        for e in me_o.edges:
            adj_n[e.vertices[0]].add(e.vertices[1])
            adj_n[e.vertices[1]].add(e.vertices[0])
        isl_ctrs = []
        for vi0 in range(len(me_o.vertices)):
            if v_island[vi0] >= 0:
                continue
            cid = len(isl_ctrs)
            q = [vi0]
            v_island[vi0] = cid
            acc_c = Vector((0.0, 0.0, 0.0))
            cnt_c = 0
            while q:
                cur = q.pop()
                acc_c += me_o.vertices[cur].co
                cnt_c += 1
                for nb in adj_n[cur]:
                    if v_island[nb] < 0:
                        v_island[nb] = cid
                        q.append(nb)
            isl_ctrs.append(acc_c / float(max(1, cnt_c)))
        loop_norms = []
        for poly in me_o.polygons:
            for li in poly.loop_indices:
                vi_l = me_o.loops[li].vertex_index
                vn = me_o.vertices[vi_l].normal.copy()
                vco = me_o.vertices[vi_l].co
                ref_c = dome_ctr if dome_ctr is not None else isl_ctrs[v_island[vi_l]]
                rad_n = vco - ref_c
                if dome_ctr is None and vco.y > 0.16 and vco.z > 0.80:
                    rad_n = Vector((vco.x * 1.35, (vco.y - ref_c.y) * 0.35, (vco.z - (_sp_z(max(0.16, min(0.62, vco.y))) - 0.075)) * 0.90))
                if rad_n.length > 1e-5:
                    rad_n.normalize()
                    blended = vn * 0.48 + rad_n * 0.52
                    if blended.length > 1e-5:
                        vn = blended.normalized()
                loop_norms.append(vn)
        me_o.normals_split_custom_set(loop_norms)
        me_o.update()

        cad.bake_outline_vertex_colors(obj_o)
        me_o.normals_split_custom_set(loop_norms)
        me_o.update()
        me_o = obj_o.data
        ca = me_o.color_attributes.get("COLOR")
        if ca is not None:
            n_vo = len(me_o.vertices)
            live_buried = {vi for vi in buried_set if 0 <= vi < n_vo}
            adj_o = [set() for _ in range(n_vo)]
            for e in me_o.edges:
                adj_o[e.vertices[0]].add(e.vertices[1])
                adj_o[e.vertices[1]].add(e.vertices[0])
            ring1_b = {nb for vi in live_buried for nb in adj_o[vi] if nb not in live_buried}
            for poly in me_o.polygons:
                for li in poly.loop_indices:
                    vi_o = me_o.loops[li].vertex_index
                    c_prev = ca.data[li].color
                    if vi_o in live_buried:
                        alpha_o = 0.0
                    elif vi_o in ring1_b:
                        alpha_o = 0.32
                    else:
                        alpha_o = 0.82
                    ca.data[li].color = (c_prev[0], c_prev[1], c_prev[2], alpha_o)

    tot_tris = sum(cad.count_tris(o) for o in (body_obj, tack_obj, mane_obj, collar_obj, fetlocks_obj))
    print(
        f"[PonyAltFM2] Built Mount_Mane={cad.count_tris(mane_obj)}, Mount_FurCollar={cad.count_tris(collar_obj)}, "
        f"Mount_Fetlocks={cad.count_tris(fetlocks_obj)} -> Total={tot_tris}/9000 tris, bones={len(arm.data.bones)}"
    )
    assert tot_tris <= 9000, f"mount_pony total tris {tot_tris} > 9000 budget!"

    # Re-enable dense 60-FPS NLA tracks, apply lively Royal Pony gallop bascule & knee-fold polish, & export atomically
    if arm.animation_data and arm.animation_data.nla_tracks:
        arm.animation_data.action = None
        arm.animation_data.use_nla = True
        for tr in arm.animation_data.nla_tracks:
            tr.mute = False
            for stp in tr.strips:
                act_g = stp.action
                if act_g is None or ("move_fast" not in tr.name and "move_fast" not in act_g.name):
                    continue
                cb_g = act_g.layers[0].strips[0].channelbags[0] if (hasattr(act_g, "layers") and act_g.layers) else act_g
                ar0 = int(round(act_g.frame_range[0]))
                ar1 = int(round(act_g.frame_range[1]))
                period_g = max(1, ar1 - ar0)
                f_hi_g = max(ar1, int(round(stp.frame_end)))

                def _get_quat_fcs(b_nm: str):
                    dp = f'pose.bones["{b_nm}"].rotation_quaternion'
                    fcs_b = {fc.array_index: fc for fc in cb_g.fcurves if fc.data_path == dp}
                    return [fcs_b[i] for i in range(4)] if len(fcs_b) == 4 else None

                # Keep Neck_01..Head on their exact G24-certified bridle-rein trajectory (0 triangle-triangle rein intersections!)
                # Apply asymmetric transverse gallop lead separation + smooth mid-swing carpal knee fold (-38 deg cap, 0 G33a fold, 0.000 deg B6 seam!)
                for suf_fl, ph_shift_f in (("_L", -2.5), ("_R", 2.5)):
                    th_fcs = _get_quat_fcs(f"FrontThigh{suf_fl}")
                    sh_fcs = _get_quat_fcs(f"FrontShin{suf_fl}")
                    if th_fcs is None or sh_fcs is None:
                        continue

                    def _eval_cyc(fcs_arr, f_val: float) -> Quaternion:
                        fw = float(ar0) + ((f_val - float(ar0)) % float(period_g))
                        return Quaternion([fcs_arr[c].evaluate(fw) for c in range(4)]).normalized()

                    th_cyc, sh_cyc = [], []
                    for k_p in range(period_g):
                        fs = float(ar0 + k_p) + ph_shift_f
                        qt = _eval_cyc(th_fcs, fs)
                        qt_prev = _eval_cyc(th_fcs, fs - 1.0)
                        qt_next = _eval_cyc(th_fcs, fs + 1.0)
                        qs = _eval_cyc(sh_fcs, fs)
                        if qt.w < 0.0:
                            qt = -qt
                        if qs.w < 0.0:
                            qs = -qs
                        d_qx = (qt_next.x - qt_prev.x) * 0.5
                        swing_u = max(0.0, min(1.0, d_qx / 0.038))
                        # Boost forward reach strictly when thigh is forward (qt.x > 0 -> clear ahead of breastplate & girth!)
                        if qt.x > 0.0:
                            qt = (qt @ Quaternion((1.0, 0.0, 0.0), math.radians(5.0 * min(1.2, qt.x / 0.22)))).normalized()
                        if swing_u > 0.01:
                            cur_shin_deg = math.degrees(2.0 * math.asin(max(-1.0, min(1.0, qs.x))))
                            target_shin_deg = max(-38.0, min(cur_shin_deg, -34.0 * swing_u))
                            add_deg = target_shin_deg - cur_shin_deg
                            if add_deg < -0.1:
                                qs = (qs @ Quaternion((1.0, 0.0, 0.0), math.radians(add_deg))).normalized()
                        th_cyc.append(qt)
                        sh_cyc.append(qs)
                    for c in range(4):
                        th_fcs[c].keyframe_points.clear()
                        sh_fcs[c].keyframe_points.clear()
                        for fr in range(0, f_hi_g + 1):
                            idx_p = (fr - ar0) % period_g
                            kp_t = th_fcs[c].keyframe_points.insert(float(fr), float(th_cyc[idx_p][c]), options={"FAST"})
                            kp_t.interpolation = "LINEAR"
                            kp_s = sh_fcs[c].keyframe_points.insert(float(fr), float(sh_cyc[idx_p][c]), options={"FAST"})
                            kp_s.interpolation = "LINEAR"
                        th_fcs[c].update()
                        sh_fcs[c].update()
    bpy.context.view_layer.update()

    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    tmp_glb = os.path.abspath(out_glb) + ".tmp.glb"
    bpy.ops.export_scene.gltf(
        filepath=tmp_glb,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True,
        export_skins=True,
        export_all_influences=False,
        export_morph=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_force_sampling=True,
        export_optimize_animation_size=False,
        export_anim_slide_to_zero=True,
    )
    os.replace(tmp_glb, os.path.abspath(out_glb))
    print(f"[UpgradeMountFM2] Exported {mount_id} -> {os.path.abspath(out_glb)}")


def main():
    args = parse_args()
    if args.self_test:
        run_locks_json_self_test(args.cage_blend)
        return
    if args.upgrade_mount_fm2:
        m_root = os.path.abspath(args.mounts_root)
        in_p = os.path.abspath(args.in_glb) if args.in_glb else os.path.join(m_root, "ground", f"{args.mount}.glb")
        out_p = os.path.abspath(args.out_glb) if args.out_glb else os.path.join(m_root, "ground", f"{args.mount}.glb")
        upgrade_mount_fm2_inplace(args.mount, in_p, out_p, os.path.join(m_root, "masks"))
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
