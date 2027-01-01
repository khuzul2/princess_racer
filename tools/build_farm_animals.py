"""Build charming anime-film farm animals (goat, sheep, hen) from scratch in Blender 5.3
and export rigged, animated, vertex-colored GLBs to:
    assets/creatures/farm/goat.glb
    assets/creatures/farm/sheep.glb
    assets/creatures/farm/hen.glb

Coordinate convention:
    Blender: +Y forward, +X right, +Z up, feet resting on Z = 0.0.
    glTF/Godot (export_yup=True): -Z forward (project forward axis), +X right, +Y up, feet on Y = 0.0.

Stated zero-slide walk speeds (matching exact IK stance sweep in Blender):
    goat:  0.72 m/s (T = 1.00 s, 30 frames @ 30 fps)
    sheep: 0.56 m/s (T = 1.20 s, 36 frames @ 30 fps)
    hen:   0.40 m/s (T = 0.80 s, 24 frames @ 30 fps)

Usage:
    & 'C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe' ^
        --background --factory-startup --python-exit-code 1 ^
        --python .\\tools\\build_farm_animals.py -- "$PWD"
"""

import math
import os
import sys
import time
from collections import defaultdict

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30
MAX_TRIS = 12000


# =============================================================================
# 1. Color, Noise & Math Utilities
# =============================================================================

def srgb_ch(c: float) -> float:
    c = max(0.0, min(1.0, c))
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_lin(hex_str: str, mul: float = 1.0):
    s = hex_str.lstrip("#")
    r = srgb_ch(int(s[0:2], 16) / 255.0) * mul
    g = srgb_ch(int(s[2:4], 16) / 255.0) * mul
    b = srgb_ch(int(s[4:6], 16) / 255.0) * mul
    return (min(1.0, r), min(1.0, g), min(1.0, b), 1.0)


def lerp_col(a, b, t: float):
    t = max(0.0, min(1.0, t))
    return (
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
        1.0,
    )


def mul_col(a, factor: float, tint=(1.0, 1.0, 1.0)):
    return (
        max(0.0, min(1.0, a[0] * factor * tint[0])),
        max(0.0, min(1.0, a[1] * factor * tint[1])),
        max(0.0, min(1.0, a[2] * factor * tint[2])),
        1.0,
    )


def clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(e0: float, e1: float, x: float) -> float:
    if e1 == e0:
        return 0.0
    t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def fbm3(x: float, y: float, z: float, seed: float = 0.0) -> float:
    v = (
        math.sin(x * 3.1 + z * 1.9 + seed) * math.cos(y * 2.7 - x * 1.3 + seed * 1.4) * 0.55
        + math.sin(x * 6.3 - y * 5.7 + z * 4.3 + seed * 2.1) * 0.30
        + math.cos(y * 10.7 + z * 9.3 - x * 7.9 + seed * 0.7) * 0.15
    )
    return clamp(v, -1.0, 1.0)


def eval_catmull_rom(pts, t: float) -> Vector:
    n = len(pts)
    if n == 1:
        return pts[0].copy()
    u = clamp(t, 0.0, 1.0) * (n - 1)
    i = min(n - 2, int(math.floor(u)))
    f = u - i
    p0 = pts[max(0, i - 1)]
    p1 = pts[i]
    p2 = pts[i + 1]
    p3 = pts[min(n - 1, i + 2)]
    f2 = f * f
    f3 = f2 * f
    return 0.5 * (
        (2.0 * p1)
        + (-p0 + p2) * f
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f3
    )


def build_frame(tangent: Vector, up_hint: Vector = Vector((0.0, 0.0, 1.0))):
    t = tangent.normalized()
    if abs(t.dot(up_hint)) > 0.96:
        up_hint = Vector((0.0, 1.0, 0.0)) if abs(t.y) < 0.9 else Vector((1.0, 0.0, 0.0))
    right = t.cross(up_hint).normalized()
    up = right.cross(t).normalized()
    return right, up, t


# =============================================================================
# 2. Material Library (Principled BSDF * Vertex Color for glTF + Godot Toon)
# =============================================================================

def make_material(name: str, base_rgba, roughness: float = 0.88, metallic: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.18 if roughness > 0.5 else 0.55

    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"

    if base_rgba == (1.0, 1.0, 1.0, 1.0):
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[6].default_value = base_rgba
        nt.links.new(vc.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return mat


# =============================================================================
# 3. Clean Organic Quad-Topology Lofting & Seamless Limb-Bridging Engine
# =============================================================================

def add_lofted_tube(
    bm: bmesh.types.BMesh,
    rings,
    mat_idx: int = 0,
    cap_start: bool = True,
    cap_end: bool = True,
    smooth: bool = True,
    tag_layer=None,
    tag_val: int = 0,
    simple_caps: bool = False,
):
    n_rings = len(rings)
    m = len(rings[0])
    v_rings = []
    for r in rings:
        vr = []
        for p in r:
            v = bm.verts.new(p)
            if tag_layer is not None:
                v[tag_layer] = tag_val
            vr.append(v)
        v_rings.append(vr)

    faces = []
    for i in range(n_rings - 1):
        r0 = v_rings[i]
        r1 = v_rings[i + 1]
        for j in range(m):
            jn = (j + 1) % m
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
                f.smooth = smooth
                faces.append(f)
            except ValueError:
                pass

    def cap_ring(vr, flip: bool):
        center = sum((v.co for v in vr), Vector()) / len(vr)
        vc = bm.verts.new(center)
        if tag_layer is not None:
            vc[tag_layer] = tag_val
        if simple_caps:
            for j in range(m):
                jn = (j + 1) % m
                poly = (vr[jn], vr[j], vc) if flip else (vr[j], vr[jn], vc)
                try:
                    f = bm.faces.new(poly)
                    f.material_index = mat_idx
                    f.smooth = smooth
                    faces.append(f)
                except ValueError:
                    pass
            return
        mid_r = []
        for v in vr:
            vm = bm.verts.new(center.lerp(v.co, 0.52))
            if tag_layer is not None:
                vm[tag_layer] = tag_val
            mid_r.append(vm)
        for j in range(m):
            jn = (j + 1) % m
            q = (vr[jn], vr[j], mid_r[j], mid_r[jn]) if flip else (vr[j], vr[jn], mid_r[jn], mid_r[j])
            t = (mid_r[jn], mid_r[j], vc) if flip else (mid_r[j], mid_r[jn], vc)
            for poly in (q, t):
                try:
                    f = bm.faces.new(poly)
                    f.material_index = mat_idx
                    f.smooth = smooth
                    faces.append(f)
                except ValueError:
                    pass

    if cap_start:
        cap_ring(v_rings[0], flip=True)
    if cap_end:
        cap_ring(v_rings[-1], flip=False)

    return v_rings, faces


def bridge_limb_from_patch(
    bm: bmesh.types.BMesh,
    v_rings,
    i_start: int,
    i_count: int,
    j_start: int,
    j_count: int,
    limb_rings,
    mat_idx: int = 0,
    cap_end: bool = True,
    tag_layer=None,
    tag_val: int = 0,
):
    m = len(v_rings[0])
    patch_verts = set()
    for di in range(i_count + 1):
        for dj in range(j_count + 1):
            patch_verts.add(v_rings[i_start + di][(j_start + dj) % m])

    patch_faces = [f for f in bm.faces if all(v in patch_verts for v in f.verts)]

    boundary = []
    for dj in range(j_count):
        boundary.append(v_rings[i_start][(j_start + dj) % m])
    for di in range(i_count):
        boundary.append(v_rings[i_start + di][(j_start + j_count) % m])
    for dj in range(j_count, 0, -1):
        boundary.append(v_rings[i_start + i_count][(j_start + dj) % m])
    for di in range(i_count, 0, -1):
        boundary.append(v_rings[i_start + di][j_start % m])

    k = len(boundary)
    assert len(limb_rings[0]) == k, f"Limb ring size {len(limb_rings[0])} != patch boundary {k}"

    bset = set(boundary)
    interior_verts = [v for v in patch_verts if v not in bset]
    bmesh.ops.delete(bm, geom=patch_faces, context="FACES_ONLY")
    if interior_verts:
        bmesh.ops.delete(bm, geom=interior_verts, context="VERTS")

    best_cost = 1e18
    best_order = (False, 0)
    first_pts = limb_rings[0]
    for flip in (False, True):
        seq = list(reversed(first_pts)) if flip else list(first_pts)
        for shift in range(k):
            cost = sum((boundary[idx].co - seq[(idx + shift) % k]).length_squared for idx in range(k))
            if cost < best_cost:
                best_cost = cost
                best_order = (flip, shift)

    flip, shift = best_order
    aligned_rings = []
    for r in limb_rings:
        seq = list(reversed(r)) if flip else list(r)
        aligned_rings.append([seq[(idx + shift) % k] for idx in range(k)])

    cuff_ring = []
    for idx in range(k):
        v = bm.verts.new(boundary[idx].co.lerp(aligned_rings[0][idx], 0.45))
        if tag_layer is not None:
            v[tag_layer] = tag_val
        cuff_ring.append(v)

    limb_v_rings = [boundary, cuff_ring]
    for r in aligned_rings:
        vr = []
        for p in r:
            v = bm.verts.new(p)
            if tag_layer is not None:
                v[tag_layer] = tag_val
            vr.append(v)
        limb_v_rings.append(vr)

    faces = []
    for ri in range(len(limb_v_rings) - 1):
        r0 = limb_v_rings[ri]
        r1 = limb_v_rings[ri + 1]
        for idx in range(k):
            idxn = (idx + 1) % k
            try:
                f = bm.faces.new((r0[idx], r0[idxn], r1[idxn], r1[idx]))
                f.material_index = mat_idx
                f.smooth = True
                faces.append(f)
            except ValueError:
                pass

    if cap_end:
        vr = limb_v_rings[-1]
        center = sum((v.co for v in vr), Vector()) / len(vr)
        vc = bm.verts.new(center)
        if tag_layer is not None:
            vc[tag_layer] = tag_val
        for idx in range(k):
            idxn = (idx + 1) % k
            try:
                f = bm.faces.new((vr[idx], vr[idxn], vc))
                f.material_index = mat_idx
                f.smooth = True
                faces.append(f)
            except ValueError:
                pass

    return limb_v_rings, faces


def make_ellipse_ring(center: Vector, right: Vector, up: Vector, rx: float, rz: float, m: int,
                      top_pinch: float = 0.0, bot_flat: float = 0.0, side_bulge: float = 0.0):
    pts = []
    for j in range(m):
        ang = (2.0 * math.pi * j) / m
        sx = math.sin(ang)
        sz = math.cos(ang)
        x_mul = 1.0 - top_pinch * max(0.0, sz) + side_bulge * (1.0 - abs(sz))
        z_mul = 1.0 - bot_flat * max(0.0, -sz)
        pts.append(center + right * (sx * rx * x_mul) + up * (sz * rz * z_mul))
    return pts


def add_sculpted_eye_pair(
    bm: bmesh.types.BMesh,
    center_r: Vector,
    radius: float,
    gaze_dir_r: Vector,
    mat_eye_idx: int,
    mat_lid_idx: int,
    tag_layer,
    tag_val: int,
    eye_specs_out: list,
    iris_col,
    pupil_col,
    sclera_col,
    horizontal_pupil: bool = False,
):
    """Build smooth recessed storybook eyes (flattened rear hemisphere so eyeballs NEVER
    poke out the back of a slender skull!) + soft upper eyelid rims.
    """
    for side in (1.0, -1.0):
        ec = Vector((center_r.x * side, center_r.y, center_r.z))
        gaze = Vector((gaze_dir_r.x * side, gaze_dir_r.y, gaze_dir_r.z)).normalized()
        right_e, up_e, fwd_e = build_frame(gaze, Vector((0.0, 0.0, 1.0)))

        eye_specs_out.append({
            "center": ec.copy(),
            "fwd": fwd_e.copy(),
            "right": right_e.copy(),
            "up": up_e.copy(),
            "side": side,
            "radius": radius,
            "iris_col": iris_col,
            "pupil_col": pupil_col,
            "sclera_col": sclera_col,
            "horizontal_pupil": horizontal_pupil,
        })

        n_lat, n_lon = 7, 12
        rings = []
        for il in range(1, n_lat):
            phi = math.pi * il / n_lat
            sp, cp = math.sin(phi), math.cos(phi)
            # Compress rear hemisphere (cp < 0) to 45% depth so eyeball stays strictly inside head!
            cp_scaled = cp if cp >= 0.0 else cp * 0.45
            local_r = radius * (1.0 if cp >= 0.0 else 0.85)
            ring = []
            for jl in range(n_lon):
                th = 2.0 * math.pi * jl / n_lon
                local = fwd_e * cp_scaled + right_e * (sp * math.cos(th)) + up_e * (sp * math.sin(th))
                v = bm.verts.new(ec + local * local_r)
                v[tag_layer] = tag_val
                ring.append(v)
            rings.append(ring)

        v_front = bm.verts.new(ec + fwd_e * radius)
        v_back = bm.verts.new(ec - fwd_e * (radius * 0.40))
        v_front[tag_layer] = tag_val
        v_back[tag_layer] = tag_val

        for jl in range(n_lon):
            jn = (jl + 1) % n_lon
            for tri in ((v_front, rings[0][jl], rings[0][jn]), (v_back, rings[-1][jn], rings[-1][jl])):
                try:
                    f = bm.faces.new(tri)
                    f.material_index = mat_eye_idx
                    f.smooth = True
                except ValueError:
                    pass
        for il in range(len(rings) - 1):
            for jl in range(n_lon):
                jn = (jl + 1) % n_lon
                try:
                    f = bm.faces.new((rings[il][jl], rings[il + 1][jl], rings[il + 1][jn], rings[il][jn]))
                    f.material_index = mat_eye_idx
                    f.smooth = True
                except ValueError:
                    pass

        lid_rings = []
        for s_i in range(5):
            u = s_i / 4.0
            ang_arc = (u - 0.5) * math.pi * 1.12
            arc_dir = (fwd_e * 0.42 + right_e * (math.sin(ang_arc) * 0.84) + up_e * (math.cos(ang_arc) * 0.68 + 0.16)).normalized()
            c_arc = ec + arc_dir * (radius * 1.02)
            thick = radius * (0.20 * math.sin(u * math.pi) + 0.05)
            r_lid = [c_arc + fwd_e * (math.cos(2 * math.pi * k / 5) * thick * 0.85) + arc_dir * (math.sin(2 * math.pi * k / 5) * thick * 0.55) for k in range(5)]
            lid_rings.append(r_lid)
        add_lofted_tube(bm, lid_rings, mat_idx=mat_lid_idx, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_layer, tag_val=tag_val, simple_caps=True)


def eval_analytical_eye_color(co: Vector, eye_specs: list):
    """Crisp, clean storybook anime cornea painting: clear warm iris, dark pupil, single
    bright upper-corner catchlight (no overlapping sparkle-X!).
    """
    best = min(eye_specs, key=lambda es: (co - es["center"]).length_squared)
    d = (co - best["center"]).normalized()
    df = d.dot(best["fwd"])
    du = d.dot(best["right"])
    dv = d.dot(best["up"])
    side = best["side"]

    # Clean single anime catchlight perched on upper-front iris rim (never colliding with pupil center!)
    hl_dir = (best["fwd"] * 0.80 + best["up"] * 0.48 - best["right"] * (0.34 * side)).normalized()
    if d.dot(hl_dir) > 0.974:
        return (1.0, 1.0, 1.0, 1.0)

    if best["horizontal_pupil"]:
        in_pupil = df > 0.68 and abs(dv) < 0.15 and abs(du) < 0.36
    else:
        in_pupil = df > 0.80

    if in_pupil:
        return best["pupil_col"]
    elif df > 0.44:
        t_grad = clamp(0.52 - dv * 0.95, 0.0, 1.0)
        c = lerp_col(mul_col(best["iris_col"], 0.64), mul_col(best["iris_col"], 1.24), t_grad)
        limbal = smoothstep(0.54, 0.44, df)
        return lerp_col(c, best["pupil_col"], limbal * 0.55)
    else:
        return best["sclera_col"]


def add_sculpted_ear(
    bm: bmesh.types.BMesh,
    root_pos: Vector,
    tip_pos: Vector,
    side: float,
    width_max: float,
    thickness: float,
    cup_depth: float,
    mat_outer_idx: int,
    mat_inner_idx: int,
    tag_layer,
    tag_val: int,
    droop_z: float = -0.02,
    forward_curve: float = 0.025,
):
    axis = tip_pos - root_pos
    fwd_ear = axis.normalized()
    cup_normal = Vector((-0.20 * side, 0.92, -0.18)).normalized()
    edge_u = fwd_ear.cross(cup_normal).normalized()
    cup_n = edge_u.cross(fwd_ear).normalized()
    if cup_n.y < 0.0:
        cup_n = -cup_n
        edge_u = -edge_u

    n_len = 6
    m = 8
    rings = []
    for i in range(n_len):
        t = i / (n_len - 1)
        w = width_max * (0.48 + 0.52 * math.sin(t * math.pi * 0.88)) * (1.0 - 0.72 * (t ** 2.5))
        th = thickness * (1.0 - 0.60 * t)
        cup = cup_depth * math.sin(t * math.pi)
        c = root_pos + axis * t + Vector((0.0, forward_curve * math.sin(t * math.pi), droop_z * (t ** 1.6)))
        ring = []
        for j in range(m):
            ang = 2.0 * math.pi * j / m
            cu = math.cos(ang) * w
            sn = math.sin(ang)
            cn = (sn * th * 0.45 - cup * (1.0 - abs(math.cos(ang)))) if sn > 0.0 else (sn * th - cup * 0.35 * (1.0 - abs(math.cos(ang))))
            ring.append(c + edge_u * cu + cup_n * cn)
        rings.append(ring)

    v_rings, faces = add_lofted_tube(
        bm, rings, mat_idx=mat_outer_idx, cap_start=True, cap_end=True,
        smooth=True, tag_layer=tag_layer, tag_val=tag_val, simple_caps=True
    )
    inner_set = {v_rings[i][j] for i in range(1, n_len - 1) for j in (1, 2, 3)}
    for f in faces:
        if sum(1 for v in f.verts if v in inner_set) >= 3:
            f.material_index = mat_inner_idx
    return v_rings


def add_cloven_hoof_shaping(v_rings_limb, leg_cx: float, leg_cy: float, hoof_z_top: float, hoof_mat_idx: int, bm: bmesh.types.BMesh):
    bottom_verts = set()
    for vr in v_rings_limb[-3:]:
        for v in vr:
            bottom_verts.add(v)
            dx = v.co.x - leg_cx
            dy = v.co.y - leg_cy
            if dy > 0.004:
                cleft = math.exp(-((dx / 0.011) ** 2))
                v.co.y -= 0.011 * cleft
                v.co.x += (0.005 if dx > 0 else (-0.005 if dx < 0 else 0.0)) * (1.0 - cleft)
            if v.co.z < 0.008:
                v.co.z = 0.0
    for f in bm.faces:
        if all(v.co.z <= hoof_z_top + 0.006 for v in f.verts) and any(v in bottom_verts for v in f.verts):
            f.material_index = hoof_mat_idx


def create_mesh_object_from_bmesh(name: str, bm: bmesh.types.BMesh, materials, subsurf_levels: int = 1,
                                  tag_layer=None, tag_group_names: dict = None):
    """Convert BMesh -> Blender Object, preserving exact pre-subsurf part tags via
    temporary vertex groups (which Catmull-Clark Subsurf interpolates cleanly!) so
    wings, limbs, ears & tail NEVER bleed onto adjacent body shells!
    """
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Extract pre-subsurf vertex tags BEFORE freeing bm
    pre_tags = None
    if tag_layer is not None and tag_group_names:
        bm.verts.ensure_lookup_table()
        pre_tags = [v[tag_layer] for v in bm.verts]

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in materials:
        obj.data.materials.append(m)

    # Create temporary marker vertex groups BEFORE subsurf so subsurf preserves exact part isolation!
    if pre_tags is not None and tag_group_names:
        marker_vgs = {tid: obj.vertex_groups.new(name=f"__tag_{tname}") for tid, tname in tag_group_names.items()}
        for vi, tid in enumerate(pre_tags):
            if tid in marker_vgs:
                marker_vgs[tid].add([vi], 1.0, "REPLACE")

    if subsurf_levels > 0:
        mod = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        mod.levels = subsurf_levels
        mod.render_levels = subsurf_levels
        mod.subdivision_type = "CATMULL_CLARK"
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)

    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def extract_and_clear_tag_groups(obj: bpy.types.Object):
    """Read dominant post-subsurf part tag name per vertex from __tag_* groups, then remove temp groups."""
    tag_groups = [vg for vg in obj.vertex_groups if vg.name.startswith("__tag_")]
    idx_to_name = {vg.index: vg.name[6:] for vg in tag_groups}
    n_verts = len(obj.data.vertices)
    vert_tags = [""] * n_verts
    for vi, v in enumerate(obj.data.vertices):
        best_w = 0.0
        best_n = ""
        for g in v.groups:
            if g.group in idx_to_name and g.weight > best_w:
                best_w = g.weight
                best_n = idx_to_name[g.group]
        vert_tags[vi] = best_n
    for vg in tag_groups:
        obj.vertex_groups.remove(vg)
    return vert_tags


def clamp_feet_to_ground(obj: bpy.types.Object, z_eps: float = 0.002):
    min_z = min(v.co.z for v in obj.data.vertices)
    if abs(min_z) > 1e-5:
        for v in obj.data.vertices:
            v.co.z -= min_z
    for v in obj.data.vertices:
        if v.co.z < z_eps:
            v.co.z = 0.0
    obj.data.update()


def paint_vertex_colors(obj: bpy.types.Object, color_fn):
    mesh = obj.data
    if "Color" in mesh.color_attributes:
        mesh.color_attributes.remove(mesh.color_attributes["Color"])
    ca = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    verts = mesh.vertices
    mats = [m.name for m in mesh.materials]
    for poly in mesh.polygons:
        mname = mats[poly.material_index] if poly.material_index < len(mats) else ""
        for li in poly.loop_indices:
            v = verts[mesh.loops[li].vertex_index]
            ca.data[li].color = color_fn(v.co, v.normal, mname)
    mesh.color_attributes.active_color = ca
    mesh.color_attributes.render_color_index = 0


# =============================================================================
# 4. Armature, Smooth Region Skinning & 2-Bone Analytical IK Animation Engine
# =============================================================================

def build_armature(name: str, bone_defs):
    arm_data = bpy.data.armatures.new(f"{name}_ArmData")
    arm_obj = bpy.data.objects.new(f"{name}_Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    ebones = {}
    for bname, parent_name, head, tail, roll in bone_defs:
        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        eb.roll = roll
        eb.use_connect = False
        ebones[bname] = eb

    for bname, parent_name, _, _, _ in bone_defs:
        if parent_name is not None:
            ebones[bname].parent = ebones[parent_name]

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.select_set(False)
    return arm_obj


def assign_smooth_weights(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object, weight_fn,
                          smooth_iters: int = 3, rigid_mats=(), vert_tags=None, isolated_tags=()):
    mesh = mesh_obj.data
    bone_names = [b.name for b in arm_obj.data.bones]
    mat_names = [m.name for m in mesh.materials]

    vert_mat = [""] * len(mesh.vertices)
    for poly in mesh.polygons:
        mname = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        for vi in poly.vertices:
            if not vert_mat[vi]:
                vert_mat[vi] = mname

    w_list = []
    for vi, v in enumerate(mesh.vertices):
        tg = vert_tags[vi] if vert_tags else ""
        w = weight_fn(v.co, vert_mat[vi], tg)
        tot = sum(w.values())
        w_list.append({"Pelvis": 1.0} if tot <= 1e-8 else {k: val / tot for k, val in w.items() if val > 1e-5})

    adj = defaultdict(set)
    for e in mesh.edges:
        v0, v1 = e.vertices[0], e.vertices[1]
        # Never smooth weights across isolated part boundaries (e.g., wings vs flanks!)
        if vert_tags and isolated_tags:
            t0, t1 = vert_tags[v0], vert_tags[v1]
            if (t0 in isolated_tags or t1 in isolated_tags) and t0 != t1:
                continue
        adj[v0].add(v1)
        adj[v1].add(v0)

    for _ in range(smooth_iters):
        new_w = []
        for vi in range(len(mesh.vertices)):
            cur = w_list[vi]
            if vert_mat[vi] in rigid_mats and mesh.vertices[vi].co.z > 0.22:
                new_w.append(cur)
                continue
            nbrs = adj[vi]
            if not nbrs:
                new_w.append(cur)
                continue
            acc = defaultdict(float)
            for k, val in cur.items():
                acc[k] += val * 0.56
            inv_n = 0.44 / len(nbrs)
            for ni in nbrs:
                for k, val in w_list[ni].items():
                    acc[k] += val * inv_n
            top4 = sorted(acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
            tot = sum(val for _, val in top4)
            new_w.append({k: val / tot for k, val in top4 if val > 1e-4})
        w_list = new_w

    vgroups = {bn: mesh_obj.vertex_groups.new(name=bn) for bn in bone_names}
    for vi, wd in enumerate(w_list):
        for bn, val in wd.items():
            if bn in vgroups and val > 1e-4:
                vgroups[bn].add([vi], val, "REPLACE")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj


def solve_two_bone_ik(p_root: Vector, p_target: Vector, l1: float, l2: float, pole_dir: Vector):
    d_vec = p_target - p_root
    dist = d_vec.length
    min_d = abs(l1 - l2) + 0.004
    max_d = (l1 + l2) - 0.0025
    if dist < 1e-6:
        dir_u = Vector((0.0, 0.0, -1.0))
        dist = min_d
    else:
        dir_u = d_vec / dist
        dist = clamp(dist, min_d, max_d)

    cos_a = clamp((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
    sin_a = math.sqrt(max(0.0, 1.0 - cos_a * cos_a))

    bend = pole_dir - dir_u * pole_dir.dot(dir_u)
    if bend.length < 1e-6:
        bend = Vector((0.0, 1.0, 0.0))
    bend.normalize()

    p_mid = p_root + dir_u * (l1 * cos_a) + bend * (l1 * sin_a)
    p_end = p_root + dir_u * dist
    return p_mid, p_end


def set_bone_world_direction(arm_obj, bone_name: str, target_head: Vector, target_tail: Vector,
                             world_mats: dict, twist_hint: Vector = None):
    bone = arm_obj.data.bones[bone_name]
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "QUATERNION"

    parent_world = world_mats[bone.parent.name] if bone.parent else Matrix.Identity(4)
    rest_local = (bone.parent.matrix_local.inverted() @ bone.matrix_local) if bone.parent else bone.matrix_local.copy()
    rest_world_if_zero = parent_world @ rest_local

    cur_dir = (rest_world_if_zero.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    des_dir = (target_tail - target_head).normalized()

    dq_world = cur_dir.rotation_difference(des_dir)
    rot_world = dq_world.to_matrix().to_4x4() @ rest_world_if_zero.to_3x3().to_4x4()

    if twist_hint is not None:
        cur_x = rot_world.to_3x3() @ Vector((1.0, 0.0, 0.0))
        cur_x = cur_x - des_dir * cur_x.dot(des_dir)
        hint_p = twist_hint - des_dir * twist_hint.dot(des_dir)
        if cur_x.length > 1e-5 and hint_p.length > 1e-5:
            cur_x.normalize()
            hint_p.normalize()
            twist_q = cur_x.rotation_difference(hint_p)
            rot_world = twist_q.to_matrix().to_4x4() @ rot_world

    des_world = Matrix.Translation(target_head) @ rot_world
    pose_mat = rest_world_if_zero.inverted() @ des_world
    loc, quat, _ = pose_mat.decompose()
    pb.location = loc
    pb.rotation_quaternion = quat
    world_mats[bone_name] = des_world


def set_bone_world_rotation(arm_obj, bone_name: str, loc_world_offset: Vector, world_euler_xyz, world_mats: dict):
    """Apply intuitive WORLD-space Euler rotation around the bone's head:
      +X pitches nose UP / -X dips nose DOWN
      +Y rolls Right(+X) DOWN & Left(-X) UP / -Y rolls Right(+X) UP & Left(-X) DOWN
      +Z yaws Left / -Z yaws Right
    """
    bone = arm_obj.data.bones[bone_name]
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "QUATERNION"

    parent_world = world_mats[bone.parent.name] if bone.parent else Matrix.Identity(4)
    rest_local = (bone.parent.matrix_local.inverted() @ bone.matrix_local) if bone.parent else bone.matrix_local.copy()
    rest_world = parent_world @ rest_local

    head_pos = rest_world.to_translation() + loc_world_offset
    w_rot = Euler(world_euler_xyz, "XYZ").to_matrix().to_4x4()
    des_world = Matrix.Translation(head_pos) @ w_rot @ rest_world.to_3x3().to_4x4()

    pose_mat = rest_world.inverted() @ des_world
    loc, quat, _ = pose_mat.decompose()
    pb.location = loc
    pb.rotation_quaternion = quat
    world_mats[bone_name] = des_world


def keyframe_all_pose_bones(arm_obj, frame: int):
    for pb in arm_obj.pose.bones:
        pb.keyframe_insert(data_path="location", frame=frame)
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)


def bake_action(arm_obj, name: str, n_frames: int, eval_frame_fn):
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    arm_obj.animation_data.action = act

    for f in range(n_frames + 1):
        u = 0.0 if f == n_frames else (f / float(n_frames))
        eval_frame_fn(u)
        keyframe_all_pose_bones(arm_obj, f)

    act.use_frame_range = True
    act.frame_start = 0.0
    act.frame_end = float(n_frames)

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, act)
    strip.action_frame_start = 0.0
    strip.action_frame_end = float(n_frames)
    arm_obj.animation_data.action = None
    return act


def foot_walk_trajectory(u: float, phase: float, rest_pos: Vector, stance_len: float,
                         duty: float, step_height: float):
    s = (u - phase) % 1.0
    if s <= duty:
        t_st = s / duty
        dy = stance_len * (0.5 - t_st)
        return Vector((rest_pos.x, rest_pos.y + dy, rest_pos.z)), True, 0.0
    else:
        w = (s - duty) / (1.0 - duty)
        dy = stance_len * (-0.5 + 0.5 * (1.0 - math.cos(math.pi * w)))
        dz = step_height * (math.sin(math.pi * w) ** 1.35)
        return Vector((rest_pos.x, rest_pos.y + dy, rest_pos.z + dz)), False, w


# =============================================================================
# 5. SPECIES A — COTTAGE GOAT (goat.glb) — Iteration 3 Final Polish
# =============================================================================

def build_goat():
    mats = [
        make_material("mat_coat_primary",   (1.0, 1.0, 1.0, 1.0), roughness=0.88),  # 0
        make_material("mat_coat_secondary", (1.0, 1.0, 1.0, 1.0), roughness=0.88),  # 1
        make_material("mat_horn_hoof",      (1.0, 1.0, 1.0, 1.0), roughness=0.60),  # 2
        make_material("mat_skin_nose",      (1.0, 1.0, 1.0, 1.0), roughness=0.76),  # 3
        make_material("mat_eye",            (1.0, 1.0, 1.0, 1.0), roughness=0.14),  # 4
    ]

    bm = bmesh.new()
    tag_l = bm.verts.layers.int.new("part_tag")
    tag_names = {0: "body", 1: "neck", 2: "head", 3: "tail", 4: "fl", 5: "fr", 6: "hl", 7: "hr", 8: "ear_l", 9: "ear_r", 10: "horn", 11: "beard", 12: "eye"}

    # --- 1. Continuous Torso -> 3-Segment Plush Muscular Neck -> Friendly Storybook Goat Head ---
    M = 16
    profile = [
        (-0.36, 0.56, 0.072, 0.076, -0.32, 0.05, 0.00, 0.00, 0),  # 0 rump tip
        (-0.30, 0.57, 0.130, 0.130, -0.08, 0.06, 0.02, 0.04, 0),  # 1 croup back
        (-0.21, 0.56, 0.152, 0.152,  0.00, 0.08, 0.04, 0.06, 0),  # 2 hip center
        (-0.11, 0.55, 0.148, 0.156,  0.02, 0.09, 0.04, 0.05, 0),  # 3 flank
        ( 0.00, 0.54, 0.154, 0.168,  0.00, 0.09, 0.02, 0.06, 0),  # 4 mid barrel
        ( 0.10, 0.54, 0.156, 0.174, -0.02, 0.09, 0.04, 0.05, 0),  # 5 ribcage front
        ( 0.20, 0.55, 0.146, 0.168, -0.08, 0.08, 0.04, 0.04, 0),  # 6 shoulder center
        ( 0.28, 0.58, 0.130, 0.152, -0.26, 0.07, 0.04, 0.02, 0),  # 7 deep chest/brisket
        # Fuller, longer graceful 3-bone neck (zero LBS pinch when reaching to grass!)
        ( 0.33, 0.64, 0.106, 0.128, -0.58, 0.07, 0.00, 0.03, 1),  # 8 neck lower
        ( 0.38, 0.71, 0.098, 0.116, -0.68, 0.06, 0.00, 0.03, 1),  # 9 neck mid
        ( 0.425, 0.775, 0.090, 0.104, -0.50, 0.05, 0.00, 0.03, 1), # 10 neck upper (plump during graze!)
        # Warm, full-cheeked friendly storybook goat head
        ( 0.445, 0.815, 0.086, 0.088, -0.15, 0.03, 0.00, 0.06, 2), # 11 skull occiput / ear base
        ( 0.485, 0.815, 0.090, 0.088,  0.14, 0.04, 0.02, 0.07, 2), # 12 forehead / brow / eyes
        ( 0.530, 0.790, 0.076, 0.078,  0.26, 0.05, 0.04, 0.07, 2), # 13 fuller cheeks & jawline!
        ( 0.572, 0.760, 0.060, 0.066,  0.28, 0.05, 0.06, 0.05, 2), # 14 mid muzzle
        ( 0.604, 0.740, 0.048, 0.050,  0.24, 0.03, 0.10, 0.04, 2), # 15 blunt cozy muzzle
        ( 0.620, 0.733, 0.027, 0.029,  0.20, 0.00, 0.08, 0.02, 2), # 16 soft nose pad
    ]

    body_rings, ring_tags = [], []
    for idx, (cy, cz, rx, rz, pitch, tp, bf, sb, tg) in enumerate(profile):
        up_r = Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized()
        pts = make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), up_r, rx, rz, M, top_pinch=tp, bot_flat=bf, side_bulge=sb)
        if idx == 12:
            for j in range(M):
                if j in (2, 3, 13, 14):
                    pts[j].x *= 0.86
                    pts[j].y -= 0.007
                elif j in (1, 15):
                    pts[j].z += 0.010
        elif idx == 13:
            for j in range(M):
                if j in (4, 5, 11, 12):
                    pts[j].x *= 1.07
        elif idx == 15:
            for j in range(M):
                if j in (2, 14):
                    pts[j].y -= 0.006
                elif j in (7, 8, 9):
                    pts[j].y -= 0.008
        body_rings.append(pts)
        ring_tags.append(tg)

    v_rings, _ = add_lofted_tube(bm, body_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=0)
    for ri, tg in enumerate(ring_tags):
        for v in v_rings[ri]:
            v[tag_l] = tg

    # --- 2. Seamlessly Bridged Jointed Legs ---
    def make_quad_leg_rings(waypoints, radii_xz, k=8):
        return [
            [Vector((pt[0] + math.cos(2 * math.pi * j / k) * rx, pt[1] + math.sin(2 * math.pi * j / k) * ry, pt[2])) for j in range(k)]
            for pt, (rx, ry) in zip(waypoints, radii_xz)
        ]

    for side, j_s, f_tag, h_tag in ((1.0, 5, 5, 7), (-1.0, 9, 4, 6)):
        fl_pts = [
            (0.118 * side, 0.195, 0.435), (0.106 * side, 0.180, 0.355), (0.098 * side, 0.200, 0.280),
            (0.094 * side, 0.215, 0.215), (0.090 * side, 0.205, 0.140), (0.088 * side, 0.196, 0.072),
            (0.088 * side, 0.210, 0.042), (0.088 * side, 0.222, 0.022), (0.088 * side, 0.226, 0.000),
        ]
        fl_rad = [
            (0.054, 0.066), (0.043, 0.052), (0.033, 0.037), (0.031, 0.035),
            (0.022, 0.024), (0.025, 0.028), (0.022, 0.025), (0.028, 0.033), (0.030, 0.037),
        ]
        vr_fl, _ = bridge_limb_from_patch(
            bm, v_rings, i_start=5, i_count=2, j_start=j_s, j_count=2,
            limb_rings=make_quad_leg_rings(fl_pts, fl_rad, 8), mat_idx=0, cap_end=True, tag_layer=tag_l, tag_val=f_tag,
        )
        add_cloven_hoof_shaping(vr_fl, 0.088 * side, 0.224, 0.036, 2, bm)

        hl_pts = [
            (0.122 * side, -0.215, 0.445), (0.114 * side, -0.185, 0.375), (0.104 * side, -0.250, 0.305),
            (0.098 * side, -0.312, 0.240), (0.094 * side, -0.295, 0.145), (0.092 * side, -0.298, 0.072),
            (0.092 * side, -0.280, 0.042), (0.092 * side, -0.268, 0.022), (0.092 * side, -0.264, 0.000),
        ]
        hl_rad = [
            (0.060, 0.076), (0.050, 0.064), (0.037, 0.045), (0.029, 0.037),
            (0.022, 0.025), (0.025, 0.028), (0.022, 0.025), (0.028, 0.033), (0.030, 0.037),
        ]
        vr_hl, _ = bridge_limb_from_patch(
            bm, v_rings, i_start=1, i_count=2, j_start=j_s, j_count=2,
            limb_rings=make_quad_leg_rings(hl_pts, hl_rad, 8), mat_idx=0, cap_end=True, tag_layer=tag_l, tag_val=h_tag,
        )
        add_cloven_hoof_shaping(vr_hl, 0.092 * side, -0.266, 0.036, 2, bm)

    # --- 3. Jaunty Upturned Goat Tail ---
    tail_pts = [
        (Vector((0.0, -0.34, 0.61)), 0.032, 0.030), (Vector((0.0, -0.38, 0.64)), 0.030, 0.028),
        (Vector((0.0, -0.41, 0.69)), 0.026, 0.023), (Vector((0.0, -0.43, 0.74)), 0.018, 0.016),
        (Vector((0.0, -0.44, 0.77)), 0.007, 0.007),
    ]
    t_rings = []
    for i, (pt, rx, rz) in enumerate(tail_pts):
        nxt, prv = tail_pts[min(len(tail_pts) - 1, i + 1)][0], tail_pts[max(0, i - 1)][0]
        rt, up, _ = build_frame(nxt - prv, Vector((0.0, 0.0, 1.0)))
        t_rings.append(make_ellipse_ring(pt, rt, up, rx, rz, 8))
    add_lofted_tube(bm, t_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=3, simple_caps=True)

    # --- 4. Curved Ribbed Scimitar Goat Horns + Cute Forehead Tuft ---
    for side in (1.0, -1.0):
        horn_ctrl = [
            Vector((0.036 * side, 0.470, 0.862)),
            Vector((0.056 * side, 0.425, 0.928)),
            Vector((0.078 * side, 0.355, 0.976)),
            Vector((0.098 * side, 0.278, 0.988)),
        ]
        h_rings = []
        for i in range(11):
            t = i / 10.0
            p = eval_catmull_rom(horn_ctrl, t)
            dp = eval_catmull_rom(horn_ctrl, min(1.0, t + 0.04)) - eval_catmull_rom(horn_ctrl, max(0.0, t - 0.04))
            rt, up, _ = build_frame(dp, Vector((0.0, 0.0, 1.0)))
            ridge = 1.0 + 0.09 * math.sin(t * 28.0) * (1.0 - t)
            rx = (0.018 * (1.0 - 0.76 * (t ** 1.15))) * ridge
            rz = (0.024 * (1.0 - 0.76 * (t ** 1.15))) * ridge
            h_rings.append(make_ellipse_ring(p, rt, up, max(0.0035, rx), max(0.004, rz), 6))
        add_lofted_tube(bm, h_rings, mat_idx=2, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=10, simple_caps=True)

    # Cute soft crown hair tuft perched gently between the horns!
    tuft_pts = [
        (Vector((0.0, 0.460, 0.878)), 0.032, 0.018),
        (Vector((0.0, 0.495, 0.888)), 0.038, 0.022),
        (Vector((0.0, 0.530, 0.868)), 0.024, 0.014),
        (Vector((0.0, 0.550, 0.848)), 0.008, 0.006),
    ]
    tf_rings = [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz, 6) for p, rx, rz in tuft_pts]
    add_lofted_tube(bm, tf_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=11, simple_caps=True)

    # --- 5. Cupped Expressive Goat Ears ---
    for side, etag in ((1.0, 9), (-1.0, 8)):
        add_sculpted_ear(
            bm,
            root_pos=Vector((0.070 * side, 0.452, 0.822)),
            tip_pos=Vector((0.198 * side, 0.486, 0.790)),
            side=side, width_max=0.038, thickness=0.012, cup_depth=0.011,
            mat_outer_idx=1, mat_inner_idx=3, tag_layer=tag_l, tag_val=etag,
            droop_z=-0.024, forward_curve=0.022,
        )

    # --- 6. Rooted Cozy Goat Chin Beard ---
    beard_locks = [
        ( 0.000, 0.564, 0.742, 0.558, 0.630, 0.027),
        ( 0.020, 0.556, 0.742, 0.550, 0.652, 0.018),
        (-0.020, 0.556, 0.742, 0.550, 0.652, 0.018),
    ]
    for bx, by0, bz0, by1, bz1, rad0 in beard_locks:
        b_rings = []
        for i in range(5):
            t = i / 4.0
            p = Vector((bx * (1.0 - 0.30 * t), by0 + (by1 - by0) * t + 0.008 * math.sin(t * math.pi), bz0 + (bz1 - bz0) * t))
            r = rad0 * (1.0 - 0.82 * (t ** 1.35))
            b_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), max(0.003, r), max(0.003, r * 1.10), 6))
        add_lofted_tube(bm, b_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=11, simple_caps=True)

    # --- 7. Warm Golden-Amber Anime Goat Eyes ---
    eye_specs = []
    add_sculpted_eye_pair(
        bm,
        center_r=Vector((0.066, 0.506, 0.808)),
        radius=0.0212,
        gaze_dir_r=Vector((0.76, 0.64, 0.05)),
        mat_eye_idx=4, mat_lid_idx=0, tag_layer=tag_l, tag_val=12,
        eye_specs_out=eye_specs,
        iris_col=hex_lin("#E0A438"), pupil_col=hex_lin("#1D1614"), sclera_col=hex_lin("#F5F0E4"),
        horizontal_pupil=True,
    )

    # --- 8. Clean Material Regions (NO jagged nose blaze polygon seam — blaze is soft painterly vertex color!) ---
    for f in bm.faces:
        if f.material_index != 0:
            continue
        fc = f.calc_center_median()
        if fc.y > 0.610 and fc.z < 0.754:
            f.material_index = 3
        elif fc.z > 0.036 and fc.z < 0.215:
            f.material_index = 1

    obj = create_mesh_object_from_bmesh("GoatMesh", bm, mats, subsurf_levels=1, tag_layer=tag_l, tag_group_names=tag_names)
    vert_tags = extract_and_clear_tag_groups(obj)
    clamp_feet_to_ground(obj)

    # --- 9. Soft Storybook Painterly Vertex Colors (including smooth airbrushed face stripes & cute muzzle!) ---
    def goat_vcol(co: Vector, nrm: Vector, mname: str):
        n1 = fbm3(co.x * 4.2, co.y * 4.2, co.z * 4.2, seed=1.7) * 0.5 + 0.5
        n2 = fbm3(co.x * 9.0, co.y * 9.0, co.z * 9.0, seed=4.2) * 0.5 + 0.5
        if mname == "mat_eye":
            return eval_analytical_eye_color(co, eye_specs)
        elif mname == "mat_horn_hoof":
            if co.z < 0.12:
                t_h = smoothstep(0.0, 0.042, co.z)
                return lerp_col(hex_lin("#2A2420"), hex_lin("#564A40"), t_h * (0.75 + 0.25 * n1))
            else:
                t_tip = smoothstep(0.86, 0.99, co.z)
                ridge = 0.5 + 0.5 * math.sin(co.y * 120.0 + co.z * 85.0)
                base_h = lerp_col(hex_lin("#C8B49A"), hex_lin("#6A5B4E"), t_tip)
                return mul_col(base_h, 0.90 + 0.14 * ridge)
        elif mname == "mat_skin_nose":
            if co.y > 0.56:
                base_n = lerp_col(hex_lin("#C6A49A"), hex_lin("#B08A82"), 0.45 * n1)
                nostril = math.exp(-(((abs(co.x) - 0.017) / 0.008) ** 2 + ((co.z - 0.746) / 0.007) ** 2))
                mouth = math.exp(-(((co.z - 0.712) / 0.006) ** 2)) * smoothstep(0.032, 0.005, abs(co.x))
                return lerp_col(base_n, hex_lin("#5A4540"), clamp(nostril * 0.65 + mouth * 0.55, 0.0, 0.85))
            else:
                return lerp_col(hex_lin("#DFB5AA"), hex_lin("#D29A90"), 0.4 * n1)
        elif mname == "mat_coat_secondary":
            grad_z = smoothstep(0.04, 0.82, co.z)
            c = lerp_col((0.78, 0.75, 0.73, 1.0), (1.00, 0.99, 0.96, 1.0), grad_z * 0.65 + 0.25)
            return mul_col(c, 0.92 + 0.10 * n1 + 0.04 * n2)
        else:
            up_w = smoothstep(-0.35, 0.85, nrm.z)
            belly_w = smoothstep(0.46, 0.34, co.z) * smoothstep(0.28, -0.25, abs(co.y))
            # Soft painterly face bridge stripe (smoothly feathered — ZERO jagged polygons!)
            face_blaze = smoothstep(0.46, 0.51, co.y) * smoothstep(0.62, 0.58, co.y) * smoothstep(0.034, 0.012, abs(co.x)) * smoothstep(0.73, 0.78, co.z)
            c = lerp_col((0.83, 0.81, 0.79, 1.0), (1.00, 0.99, 0.96, 1.0), up_w)
            c = lerp_col(c, (1.00, 0.98, 0.92, 1.0), belly_w * 0.40)
            c = lerp_col(c, (0.86, 0.82, 0.78, 1.0), face_blaze * 0.55)
            return mul_col(c, 0.92 + 0.10 * n1 + 0.04 * n2)

    paint_vertex_colors(obj, goat_vcol)

    # --- 10. Armature (24 bones — smooth 3-bone neck for pinch-free grazing!) ---
    bone_defs = [
        ("Root",       None,         (0.0, 0.0, 0.0),      (0.0, 0.12, 0.0),    0.0),
        ("Pelvis",     "Root",       (0.0, -0.18, 0.55),   (0.0, -0.02, 0.55),  0.0),
        ("Spine",      "Pelvis",     (0.0, -0.02, 0.55),   (0.0,  0.14, 0.55),  0.0),
        ("Chest",      "Spine",      (0.0,  0.14, 0.55),   (0.0,  0.29, 0.59),  0.0),
        ("Neck_01",    "Chest",      (0.0,  0.29, 0.59),   (0.0,  0.34, 0.66),  0.0),
        ("Neck_02",    "Neck_01",    (0.0,  0.34, 0.66),   (0.0,  0.39, 0.73),  0.0),
        ("Neck_03",    "Neck_02",    (0.0,  0.39, 0.73),   (0.0,  0.445, 0.805), 0.0),
        ("Head",       "Neck_03",    (0.0,  0.445, 0.805), (0.0,  0.605, 0.745), 0.0),
        ("Ear_L",      "Head",       (-0.070, 0.452, 0.822), (-0.198, 0.486, 0.790), 0.0),
        ("Ear_R",      "Head",       ( 0.070, 0.452, 0.822), ( 0.198, 0.486, 0.790), 0.0),
        ("Tail_01",    "Pelvis",     (0.0, -0.34, 0.61),   (0.0, -0.40, 0.68),  0.0),
        ("Tail_02",    "Tail_01",    (0.0, -0.40, 0.68),   (0.0, -0.44, 0.77),  0.0),
        ("UpperArm_L", "Chest",      (-0.105, 0.195, 0.455), (-0.094, 0.215, 0.215), 0.0),
        ("Forearm_L",  "UpperArm_L", (-0.094, 0.215, 0.215), (-0.088, 0.220, 0.022), 0.0),
        ("Hand_L",     "Forearm_L",  (-0.088, 0.220, 0.022), (-0.088, 0.255, 0.010), 0.0),
        ("UpperArm_R", "Chest",      ( 0.105, 0.195, 0.455), ( 0.094, 0.215, 0.215), 0.0),
        ("Forearm_R",  "UpperArm_R", ( 0.094, 0.215, 0.215), ( 0.088, 0.220, 0.022), 0.0),
        ("Hand_R",     "Forearm_R",  ( 0.088, 0.220, 0.022), ( 0.088, 0.255, 0.010), 0.0),
        ("Thigh_L",    "Pelvis",     (-0.112, -0.215, 0.480), (-0.098, -0.312, 0.240), 0.0),
        ("Shin_L",     "Thigh_L",    (-0.098, -0.312, 0.240), (-0.092, -0.268, 0.022), 0.0),
        ("Foot_L",     "Shin_L",     (-0.092, -0.268, 0.022), (-0.092, -0.232, 0.010), 0.0),
        ("Thigh_R",    "Pelvis",     ( 0.112, -0.215, 0.480), ( 0.098, -0.312, 0.240), 0.0),
        ("Shin_R",     "Thigh_R",    ( 0.098, -0.312, 0.240), ( 0.092, -0.268, 0.022), 0.0),
        ("Foot_R",     "Shin_R",     ( 0.092, -0.268, 0.022), ( 0.092, -0.232, 0.010), 0.0),
    ]
    arm_obj = build_armature("Goat", bone_defs)

    def goat_weight_fn(co: Vector, mname: str, tg: str):
        x, y, z = co.x, co.y, co.z
        if tg in ("eye", "horn", "beard") or mname == "mat_eye" or (mname == "mat_horn_hoof" and z > 0.50):
            return {"Head": 1.0}
        if tg == "ear_l":
            t = smoothstep(0.068, 0.105, abs(x))
            return {"Ear_L": t, "Head": 1.0 - t}
        if tg == "ear_r":
            t = smoothstep(0.068, 0.105, abs(x))
            return {"Ear_R": t, "Head": 1.0 - t}
        if tg == "tail" or (y < -0.33 and z > 0.56):
            t1 = smoothstep(-0.33, -0.37, y)
            t2 = smoothstep(-0.39, -0.43, y)
            return {"Pelvis": 1.0 - t1, "Tail_01": t1 * (1.0 - t2), "Tail_02": t1 * t2}
        if z < 0.47 and (y > 0.04 or y < -0.06) and abs(x) > 0.032:
            is_front = y > 0.0
            sfx = "R" if x > 0 else "L"
            if is_front:
                w_torso = smoothstep(0.39, 0.475, z) * smoothstep(0.115, 0.045, abs(x))
                w_leg = 1.0 - w_torso
                if z > 0.215:
                    t_k = smoothstep(0.255, 0.195, z)
                    return {"Chest": w_torso, f"UpperArm_{sfx}": w_leg * (1.0 - t_k), f"Forearm_{sfx}": w_leg * t_k}
                else:
                    t_h = smoothstep(0.045, 0.018, z)
                    return {f"Forearm_{sfx}": 1.0 - t_h, f"Hand_{sfx}": t_h}
            else:
                w_torso = smoothstep(0.41, 0.495, z) * smoothstep(0.125, 0.050, abs(x))
                w_leg = 1.0 - w_torso
                if z > 0.240:
                    t_k = smoothstep(0.285, 0.215, z)
                    return {"Pelvis": w_torso, f"Thigh_{sfx}": w_leg * (1.0 - t_k), f"Shin_{sfx}": w_leg * t_k}
                else:
                    t_h = smoothstep(0.045, 0.018, z)
                    return {f"Shin_{sfx}": 1.0 - t_h, f"Foot_{sfx}": t_h}
        # Smooth 3-bone neck -> head transition
        if y > 0.435 and z > 0.70:
            t_hd = smoothstep(0.425, 0.480, y)
            return {"Neck_03": 1.0 - t_hd, "Head": t_hd}
        if y > 0.25 and z > 0.56:
            t_n = clamp((z - 0.58) / 0.22, 0.0, 1.0)
            if t_n < 0.333:
                f = t_n * 3.0
                return {"Chest": 1.0 - f, "Neck_01": f}
            elif t_n < 0.666:
                f = (t_n - 0.333) * 3.0
                return {"Neck_01": 1.0 - f, "Neck_02": f}
            else:
                f = (t_n - 0.666) * 3.0
                return {"Neck_02": 1.0 - f, "Neck_03": f}
        if y < -0.02:
            t = smoothstep(-0.14, 0.02, y)
            return {"Pelvis": 1.0 - t, "Spine": t}
        elif y < 0.14:
            t = smoothstep(-0.02, 0.15, y)
            return {"Spine": 1.0 - t, "Chest": t}
        else:
            return {"Chest": 1.0}

    assign_smooth_weights(obj, arm_obj, goat_weight_fn, smooth_iters=4, rigid_mats=("mat_eye", "mat_horn_hoof"), vert_tags=vert_tags)

    rest_heads = {b.name: b.head_local.copy() for b in arm_obj.data.bones}
    rest_tails = {b.name: b.tail_local.copy() for b in arm_obj.data.bones}
    l_f1 = (rest_tails["UpperArm_L"] - rest_heads["UpperArm_L"]).length
    l_f2 = (rest_tails["Forearm_L"] - rest_heads["Forearm_L"]).length
    l_h1 = (rest_tails["Thigh_L"] - rest_heads["Thigh_L"]).length
    l_h2 = (rest_tails["Shin_L"] - rest_heads["Shin_L"]).length

    def pose_goat(
        pelvis_off: Vector, pelvis_rot, spine_rot, chest_rot,
        neck1_rot, neck2_rot, neck3_rot, head_rot, ear_l_rot, ear_r_rot, tail1_rot, tail2_rot,
        foot_targets: dict, foot_swings: dict = None, neck_stretch: Vector = Vector(),
    ):
        wm = {"Root": Matrix.Identity(4)}
        set_bone_world_rotation(arm_obj, "Root", Vector(), (0.0, 0.0, 0.0), wm)
        set_bone_world_rotation(arm_obj, "Pelvis", pelvis_off, pelvis_rot, wm)
        set_bone_world_rotation(arm_obj, "Spine", Vector(), spine_rot, wm)
        set_bone_world_rotation(arm_obj, "Chest", Vector(), chest_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_01", neck_stretch, neck1_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_02", Vector(), neck2_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_03", Vector(), neck3_rot, wm)
        set_bone_world_rotation(arm_obj, "Head", Vector(), head_rot, wm)
        set_bone_world_rotation(arm_obj, "Ear_L", Vector(), ear_l_rot, wm)
        set_bone_world_rotation(arm_obj, "Ear_R", Vector(), ear_r_rot, wm)
        set_bone_world_rotation(arm_obj, "Tail_01", Vector(), tail1_rot, wm)
        set_bone_world_rotation(arm_obj, "Tail_02", Vector(), tail2_rot, wm)

        chest_delta = wm["Chest"] @ arm_obj.data.bones["Chest"].matrix_local.inverted()
        pelvis_delta = wm["Pelvis"] @ arm_obj.data.bones["Pelvis"].matrix_local.inverted()

        for sfx in ("L", "R"):
            sh_w = chest_delta @ rest_heads[f"UpperArm_{sfx}"]
            mid_f, end_f = solve_two_bone_ik(sh_w, foot_targets[f"F{sfx}"], l_f1, l_f2, Vector((0.0, 1.0, 0.10)))
            set_bone_world_direction(arm_obj, f"UpperArm_{sfx}", sh_w, mid_f, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Forearm_{sfx}", mid_f, end_f, wm, Vector((1.0, 0.0, 0.0)))
            sw_f = foot_swings.get(f"F{sfx}", 0.0) if foot_swings else 0.0
            set_bone_world_direction(arm_obj, f"Hand_{sfx}", end_f, end_f + Vector((0.0, 0.036, -0.012 - 0.018 * math.sin(math.pi * sw_f))), wm, Vector((1.0, 0.0, 0.0)))

            hp_w = pelvis_delta @ rest_heads[f"Thigh_{sfx}"]
            mid_h, end_h = solve_two_bone_ik(hp_w, foot_targets[f"H{sfx}"], l_h1, l_h2, Vector((0.0, -1.0, 0.10)))
            set_bone_world_direction(arm_obj, f"Thigh_{sfx}", hp_w, mid_h, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Shin_{sfx}", mid_h, end_h, wm, Vector((1.0, 0.0, 0.0)))
            sw_h = foot_swings.get(f"H{sfx}", 0.0) if foot_swings else 0.0
            set_bone_world_direction(arm_obj, f"Foot_{sfx}", end_h, end_h + Vector((0.0, 0.036, -0.012 - 0.016 * math.sin(math.pi * sw_h))), wm, Vector((1.0, 0.0, 0.0)))

    rest_feet = {
        "FL": rest_heads["Hand_L"].copy(), "FR": rest_heads["Hand_R"].copy(),
        "HL": rest_heads["Foot_L"].copy(), "HR": rest_heads["Foot_R"].copy(),
    }

    # 10a. idle (3.0 s = 90 frames)
    def eval_goat_idle(u: float):
        ang = 2.0 * math.pi * u
        breath = math.sin(ang)
        look = math.sin(ang + 0.4) * 0.16
        flick = math.exp(-(((u - 0.62) / 0.055) ** 2)) * math.sin((u - 0.62) * 85.0) * 0.22
        tail_w = math.sin(ang * 3.0) * 0.16
        pose_goat(
            pelvis_off=Vector((0.004 * math.sin(ang), 0.0, 0.004 * breath)),
            pelvis_rot=(0.006 * breath, 0.0, 0.0), spine_rot=(-0.005 * breath, 0.0, 0.0), chest_rot=(0.008 * breath, 0.0, 0.0),
            neck1_rot=(-0.012 * breath, 0.0, look * 0.28), neck2_rot=(0.005 * breath, 0.0, look * 0.28),
            neck3_rot=(0.008 * breath, 0.0, look * 0.24), head_rot=(0.025 * math.sin(ang * 2.0), look * 0.12, look * 0.50),
            ear_l_rot=(0.0, flick, 0.06 * math.sin(ang * 2.0)), ear_r_rot=(0.0, -flick * 0.6, -0.06 * math.sin(ang * 2.0)),
            tail1_rot=(0.05 * math.sin(ang * 2.0), 0.0, tail_w), tail2_rot=(0.04 * math.sin(ang * 2.0 - 0.5), 0.0, tail_w * 1.3),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "idle", 90, eval_goat_idle)

    # 10b. walk (1.0 s = 30 frames, v_walk = 0.72 m/s, zero foot-slide!)
    GOAT_WALK_SPEED = 0.72
    GOAT_WALK_T = 1.00
    GOAT_DUTY = 0.66
    GOAT_STANCE_LEN = GOAT_WALK_SPEED * GOAT_WALK_T * GOAT_DUTY

    def eval_goat_walk(u: float):
        ang = 2.0 * math.pi * u
        bob = math.sin(ang * 2.0)
        sway = math.sin(ang)
        feet, swings = {}, {}
        for k, ph in (("HL", 0.00), ("FL", 0.25), ("HR", 0.50), ("FR", 0.75)):
            pos, _, sw = foot_walk_trajectory(u, ph, rest_feet[k], GOAT_STANCE_LEN, GOAT_DUTY, 0.072)
            feet[k], swings[k] = pos, sw
        pose_goat(
            pelvis_off=Vector((0.013 * sway, 0.0, 0.014 * bob - 0.010)),
            pelvis_rot=(0.036 * math.cos(ang * 2.0), 0.045 * sway, -0.042 * sway),
            spine_rot=(-0.025 * math.cos(ang * 2.0), -0.028 * sway, 0.050 * sway),
            chest_rot=(0.030 * bob, -0.025 * sway, 0.036 * sway),
            neck1_rot=(0.038 * math.sin(ang * 2.0 - 0.3), 0.0, -0.022 * sway),
            neck2_rot=(-0.012 * math.sin(ang * 2.0 - 0.5), 0.0, -0.018 * sway),
            neck3_rot=(-0.024 * math.sin(ang * 2.0 - 0.7), 0.0, -0.016 * sway),
            head_rot=(-0.042 * math.sin(ang * 2.0 - 0.9), 0.0, -0.020 * sway),
            ear_l_rot=(0.0, 0.10 * bob, 0.05 * sway), ear_r_rot=(0.0, -0.10 * bob, -0.05 * sway),
            tail1_rot=(0.08 * bob, 0.0, 0.22 * sway), tail2_rot=(0.07 * math.sin(ang * 2.0 - 0.6), 0.0, 0.26 * math.sin(ang - 0.5)),
            foot_targets=feet, foot_swings=swings,
        )

    bake_action(arm_obj, "walk", 30, eval_goat_walk)

    # 10c. graze (3.2 s = 96 frames): 100% LEVEL torso -> TALL straight front legs, plush smooth 3-joint neck arc!
    def eval_goat_graze(u: float):
        down = smoothstep(0.03, 0.24, u) * (1.0 - smoothstep(0.76, 0.97, u))
        nibble = math.sin(2.0 * math.pi * u * 7.0) * down
        sweep = math.sin(2.0 * math.pi * (u - 0.24) * 1.6) * down
        # Keep torso level (pelvis_off.z slightly UP to offset the tiny -0.03 chest tilt!) so shoulders stay at exact standing height -> ZERO bent knees!
        pose_goat(
            pelvis_off=Vector((0.0, 0.012 * down, 0.008 * down)),
            pelvis_rot=(0.0, 0.0, 0.0),
            spine_rot=(-0.01 * down, 0.0, 0.0),
            chest_rot=(-0.02 * down, 0.0, 0.0),
            neck_stretch=Vector((0.0, 0.030 * down, -0.028 * down)),
            # Smooth lower-weighted 3-joint grazing curve (keeps upper neck plump & brings muzzle close to grass!)
            neck1_rot=(-0.60 * down + 0.02 * nibble, 0.0, 0.08 * sweep),
            neck2_rot=(-0.44 * down + 0.03 * nibble, 0.0, 0.08 * sweep),
            neck3_rot=(-0.30 * down + 0.03 * nibble, 0.0, 0.08 * sweep),
            head_rot=(-0.08 * down + 0.08 * nibble, 0.04 * sweep, 0.08 * sweep),
            ear_l_rot=(0.0, -0.14 * down, 0.06 * down),
            ear_r_rot=(0.0,  0.14 * down, -0.06 * down),
            tail1_rot=(0.05 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.14 * math.sin(2.0 * math.pi * u * 3.0)),
            tail2_rot=(0.04 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.18 * math.sin(2.0 * math.pi * u * 3.0 - 0.4)),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "graze", 96, eval_goat_graze)

    # 10d. head_shake (1.6 s = 48 frames)
    def eval_goat_head_shake(u: float):
        env = smoothstep(0.06, 0.22, u) * (1.0 - smoothstep(0.76, 0.96, u))
        osc = math.sin(2.0 * math.pi * u * 5.0) * env
        osc_lag = math.sin(2.0 * math.pi * u * 5.0 - 0.85) * env
        pose_goat(
            pelvis_off=Vector((0.0, 0.0, 0.004 * env)),
            pelvis_rot=(0.015 * env, 0.0, 0.0), spine_rot=(0.015 * env, 0.0, -0.025 * osc),
            chest_rot=(0.025 * env, 0.03 * osc, -0.04 * osc),
            neck1_rot=(0.06 * env, 0.08 * osc, 0.10 * osc),
            neck2_rot=(0.05 * env, 0.10 * osc, 0.12 * osc),
            neck3_rot=(0.04 * env, 0.12 * osc, 0.14 * osc),
            head_rot=(-0.06 * env, 0.32 * osc, 0.28 * osc),
            ear_l_rot=(0.04 * osc_lag, -0.26 * osc_lag, 0.16 * osc_lag),
            ear_r_rot=(-0.04 * osc_lag, -0.26 * osc_lag, 0.16 * osc_lag),
            tail1_rot=(0.08 * env, 0.0, 0.24 * osc_lag), tail2_rot=(0.08 * env, 0.0, 0.30 * osc_lag),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "head_shake", 48, eval_goat_head_shake)
    return arm_obj, obj, GOAT_WALK_SPEED


# =============================================================================
# 6. SPECIES B — ENGLISH COUNTRYSIDE SHEEP (sheep.glb) — Iteration 3 Final Polish
# =============================================================================

def _make_wool_centers(n_pts: int = 112):
    pts = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n_pts):
        y = 1.0 - (i / float(n_pts - 1)) * 2.0
        r = math.sqrt(max(0.0, 1.0 - y * y))
        th = golden * i
        pts.append(Vector((math.cos(th) * r * 0.245, y * 0.37, math.sin(th) * r * 0.215 + 0.495)))
    return pts


def build_sheep():
    mats = [
        make_material("mat_fleece",    (1.0, 1.0, 1.0, 1.0), roughness=0.95),  # 0
        make_material("mat_face_legs", (1.0, 1.0, 1.0, 1.0), roughness=0.86),  # 1
        make_material("mat_hoof",      (1.0, 1.0, 1.0, 1.0), roughness=0.58),  # 2
        make_material("mat_skin_nose", (1.0, 1.0, 1.0, 1.0), roughness=0.76),  # 3
        make_material("mat_eye",       (1.0, 1.0, 1.0, 1.0), roughness=0.14),  # 4
    ]

    bm = bmesh.new()
    tag_l = bm.verts.layers.int.new("part_tag")
    tag_names = {0: "fleece", 1: "head", 2: "tail", 3: "fl", 4: "fr", 5: "hl", 6: "hr", 7: "ear_l", 8: "ear_r", 9: "topknot", 10: "eye"}

    M = 18
    fleece_profile = [
        (-0.42, 0.50, 0.090, 0.090, -0.25), (-0.37, 0.51, 0.180, 0.170, -0.10),
        (-0.27, 0.51, 0.242, 0.218,  0.00), (-0.14, 0.50, 0.264, 0.232,  0.00),
        ( 0.00, 0.49, 0.268, 0.235,  0.00), ( 0.13, 0.50, 0.258, 0.228, -0.02),
        ( 0.24, 0.52, 0.226, 0.208, -0.08), ( 0.32, 0.55, 0.174, 0.170, -0.25),
        ( 0.36, 0.58, 0.126, 0.128, -0.45),
    ]
    f_rings = [
        make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized(), rx, rz, M, top_pinch=0.04, bot_flat=0.06, side_bulge=0.04)
        for cy, cz, rx, rz, pitch in fleece_profile
    ]
    add_lofted_tube(bm, f_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=0)

    M_h = 16
    head_profile = [
        (0.27, 0.56, 0.088, 0.094, -0.52), (0.35, 0.62, 0.080, 0.084, -0.35),
        (0.41, 0.665, 0.084, 0.084,  0.08), (0.455, 0.665, 0.086, 0.084, 0.24),
        (0.500, 0.642, 0.072, 0.074, 0.36), (0.540, 0.614, 0.058, 0.060, 0.36),
        (0.568, 0.596, 0.045, 0.045, 0.30), (0.580, 0.590, 0.025, 0.025, 0.24),
    ]
    h_rings = []
    for idx, (cy, cz, rx, rz, pitch) in enumerate(head_profile):
        up_r = Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized()
        pts = make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), up_r, rx, rz, M_h, top_pinch=0.04, bot_flat=0.08, side_bulge=0.05)
        if idx == 3:
            for j in range(M_h):
                if j in (2, 3, 13, 14):
                    pts[j].x *= 0.88
                elif j in (4, 5, 11, 12):
                    pts[j].x *= 1.06
        elif idx == 6:
            for j in range(M_h):
                if j in (7, 8, 9):
                    pts[j].y -= 0.008
        h_rings.append(pts)
    _, faces_head = add_lofted_tube(bm, h_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=1)
    for f in faces_head:
        fc = f.calc_center_median()
        if fc.y > 0.570 and fc.z < 0.608:
            f.material_index = 3

    tk_profile = [
        (0.35, 0.70, 0.070, 0.050, -0.15), (0.41, 0.744, 0.090, 0.060, 0.06),
        (0.46, 0.740, 0.082, 0.052, 0.24), (0.498, 0.710, 0.048, 0.030, 0.35),
    ]
    tk_rings = [
        make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized(), rx, rz, 12)
        for cy, cz, rx, rz, pitch in tk_profile
    ]
    add_lofted_tube(bm, tk_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=9, simple_caps=True)

    for side, etag in ((1.0, 8), (-1.0, 7)):
        add_sculpted_ear(
            bm,
            root_pos=Vector((0.074 * side, 0.415, 0.680)),
            tip_pos=Vector((0.198 * side, 0.412, 0.612)),
            side=side, width_max=0.038, thickness=0.012, cup_depth=0.011,
            mat_outer_idx=1, mat_inner_idx=3, tag_layer=tag_l, tag_val=etag,
            droop_z=-0.024, forward_curve=0.018,
        )

    eye_specs = []
    add_sculpted_eye_pair(
        bm,
        center_r=Vector((0.067, 0.472, 0.665)),
        radius=0.0205,
        gaze_dir_r=Vector((0.76, 0.64, 0.04)),
        mat_eye_idx=4, mat_lid_idx=1, tag_layer=tag_l, tag_val=10,
        eye_specs_out=eye_specs,
        iris_col=hex_lin("#7C5438"), pupil_col=hex_lin("#191412"), sclera_col=hex_lin("#F4EFE6"),
        horizontal_pupil=False,
    )

    st_pts = [
        (Vector((0.0, -0.37, 0.54)), 0.060, 0.052), (Vector((0.0, -0.425, 0.49)), 0.062, 0.054),
        (Vector((0.0, -0.445, 0.42)), 0.055, 0.046), (Vector((0.0, -0.435, 0.35)), 0.038, 0.032),
    ]
    st_rings = []
    for i, (pt, rx, rz) in enumerate(st_pts):
        nxt, prv = st_pts[min(len(st_pts) - 1, i + 1)][0], st_pts[max(0, i - 1)][0]
        rt, up, _ = build_frame(nxt - prv, Vector((0.0, 1.0, 0.0)))
        st_rings.append(make_ellipse_ring(pt, rt, up, rx, rz, 10))
    add_lofted_tube(bm, st_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=2, simple_caps=True)

    def make_leg_rings(pts, rads, k=8):
        return [
            [Vector((pt[0] + math.cos(2 * math.pi * j / k) * rx, pt[1] + math.sin(2 * math.pi * j / k) * ry, pt[2])) for j in range(k)]
            for pt, (rx, ry) in zip(pts, rads)
        ]

    for side, f_tag, h_tag in ((1.0, 4, 6), (-1.0, 3, 5)):
        fl_pts = [
            (0.112 * side, 0.190, 0.415), (0.110 * side, 0.185, 0.315), (0.106 * side, 0.195, 0.255),
            (0.104 * side, 0.205, 0.195), (0.102 * side, 0.198, 0.125), (0.102 * side, 0.192, 0.068),
            (0.102 * side, 0.204, 0.040), (0.102 * side, 0.214, 0.020), (0.102 * side, 0.218, 0.000),
        ]
        fl_rad = [
            (0.064, 0.070), (0.058, 0.064), (0.033, 0.036), (0.029, 0.032),
            (0.022, 0.024), (0.025, 0.027), (0.022, 0.024), (0.027, 0.031), (0.029, 0.035),
        ]
        vr_fl, faces_fl = add_lofted_tube(bm, make_leg_rings(fl_pts, fl_rad, 8), mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=f_tag, simple_caps=True)
        for f in faces_fl:
            if f.calc_center_median().z > 0.268:
                f.material_index = 0
        add_cloven_hoof_shaping(vr_fl, 0.102 * side, 0.216, 0.034, 2, bm)

        hl_pts = [
            (0.118 * side, -0.205, 0.430), (0.116 * side, -0.210, 0.320), (0.108 * side, -0.245, 0.260),
            (0.105 * side, -0.292, 0.212), (0.104 * side, -0.278, 0.130), (0.104 * side, -0.280, 0.068),
            (0.104 * side, -0.264, 0.040), (0.104 * side, -0.254, 0.020), (0.104 * side, -0.250, 0.000),
        ]
        hl_rad = [
            (0.070, 0.080), (0.064, 0.072), (0.036, 0.042), (0.029, 0.036),
            (0.022, 0.025), (0.025, 0.027), (0.022, 0.024), (0.027, 0.031), (0.029, 0.035),
        ]
        vr_hl, faces_hl = add_lofted_tube(bm, make_leg_rings(hl_pts, hl_rad, 8), mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=h_tag, simple_caps=True)
        for f in faces_hl:
            if f.calc_center_median().z > 0.275:
                f.material_index = 0
        add_cloven_hoof_shaping(vr_hl, 0.104 * side, -0.252, 0.034, 2, bm)

    obj = create_mesh_object_from_bmesh("SheepMesh", bm, mats, subsurf_levels=1, tag_layer=tag_l, tag_group_names=tag_names)
    vert_tags = extract_and_clear_tag_groups(obj)

    wool_centers = _make_wool_centers(112)
    for tk_c in (
        Vector((0.0, 0.43, 0.752)), Vector((0.048, 0.42, 0.740)), Vector((-0.048, 0.42, 0.740)),
        Vector((0.0, 0.47, 0.732)), Vector((0.038, 0.46, 0.720)), Vector((-0.038, 0.46, 0.720)),
        Vector((0.0, -0.43, 0.48)), Vector((0.0, -0.44, 0.40)), Vector((0.032, -0.41, 0.44)), Vector((-0.032, -0.41, 0.44)),
    ):
        wool_centers.append(tk_c)

    mesh = obj.data
    fleece_v_idx, bare_v_idx = set(), set()
    for poly in mesh.polygons:
        target_set = fleece_v_idx if poly.material_index == 0 else bare_v_idx
        for vi in poly.vertices:
            target_set.add(vi)

    for vi in (fleece_v_idx - bare_v_idx):
        v = mesh.vertices[vi]
        p = v.co
        warp = Vector((
            fbm3(p.x * 7.5, p.y * 7.5, p.z * 7.5, 2.1) * 0.015,
            fbm3(p.x * 7.5, p.y * 7.5, p.z * 7.5, 5.3) * 0.015,
            fbm3(p.x * 7.5, p.y * 7.5, p.z * 7.5, 8.7) * 0.015,
        ))
        pw = p + warp
        d1, d2 = 1e9, 1e9
        for wc in wool_centers:
            d = (pw - wc).length
            if d < d1:
                d2, d1 = d1, d
            elif d < d2:
                d2 = d
        puff = smoothstep(0.0, 0.038, d2 - d1)
        puff_dome = math.sqrt(max(0.0, puff))
        amp = 0.022 if (p.y > 0.34 or p.z < 0.33 or p.y < -0.39) else 0.038
        v.co = p + v.normal * ((puff_dome - 0.34) * amp)

    mesh.update()
    clamp_feet_to_ground(obj)

    def sheep_vcol(co: Vector, nrm: Vector, mname: str):
        n1 = fbm3(co.x * 5.2, co.y * 5.2, co.z * 5.2, seed=3.1) * 0.5 + 0.5
        if mname == "mat_eye":
            return eval_analytical_eye_color(co, eye_specs)
        elif mname == "mat_hoof":
            t_h = smoothstep(0.0, 0.038, co.z)
            return lerp_col(hex_lin("#24201E"), hex_lin("#48403A"), t_h)
        elif mname == "mat_skin_nose":
            if co.y > 0.53:
                base_n = lerp_col(hex_lin("#B8968E"), hex_lin("#A68078"), 0.4 * n1)
                nostril = math.exp(-(((abs(co.x) - 0.015) / 0.007) ** 2 + ((co.z - 0.602) / 0.006) ** 2))
                cleft = math.exp(-(((co.x) / 0.005) ** 2)) * smoothstep(0.604, 0.578, co.z)
                return lerp_col(base_n, hex_lin("#4F3C38"), clamp(nostril * 0.65 + cleft * 0.55, 0.0, 0.85))
            else:
                return lerp_col(hex_lin("#DAB0A6"), hex_lin("#CE958B"), 0.4 * n1)
        elif mname == "mat_face_legs":
            grad = smoothstep(0.04, 0.68, co.z)
            c = lerp_col((0.78, 0.76, 0.74, 1.0), (1.00, 0.98, 0.96, 1.0), grad * 0.55 + 0.35)
            return mul_col(c, 0.93 + 0.10 * n1)
        else:
            d1, d2 = 1e9, 1e9
            for wc in wool_centers:
                d = (co - wc).length
                if d < d1:
                    d2, d1 = d1, d
                elif d < d2:
                    d2 = d
            puff = smoothstep(0.0, 0.044, d2 - d1)
            up_w = smoothstep(-0.4, 0.85, nrm.z)
            crease_col = (0.76, 0.73, 0.74, 1.0)
            peak_col = (1.00, 0.99, 0.95, 1.0)
            c = lerp_col(crease_col, peak_col, puff * 0.76 + up_w * 0.24)
            return mul_col(c, 0.93 + 0.09 * n1)

    paint_vertex_colors(obj, sheep_vcol)

    bone_defs = [
        ("Root",       None,         (0.0, 0.0, 0.0),         (0.0, 0.12, 0.0),      0.0),
        ("Pelvis",     "Root",       (0.0, -0.18, 0.50),      (0.0, -0.01, 0.50),    0.0),
        ("Spine",      "Pelvis",     (0.0, -0.01, 0.50),      (0.0,  0.15, 0.50),    0.0),
        ("Chest",      "Spine",      (0.0,  0.15, 0.50),      (0.0,  0.30, 0.55),    0.0),
        ("Neck_01",    "Chest",      (0.0,  0.30, 0.55),      (0.0,  0.36, 0.62),    0.0),
        ("Neck_02",    "Neck_01",    (0.0,  0.36, 0.62),      (0.0,  0.42, 0.66),    0.0),
        ("Head",       "Neck_02",    (0.0,  0.42, 0.66),      (0.0,  0.57, 0.60),    0.0),
        ("Ear_L",      "Head",       (-0.074, 0.415, 0.680),  (-0.198, 0.412, 0.612), 0.0),
        ("Ear_R",      "Head",       ( 0.074, 0.415, 0.680),  ( 0.198, 0.412, 0.612), 0.0),
        ("Tail_01",    "Pelvis",     (0.0, -0.37, 0.54),      (0.0, -0.43, 0.45),    0.0),
        ("Tail_02",    "Tail_01",    (0.0, -0.43, 0.45),      (0.0, -0.43, 0.34),    0.0),
        ("UpperArm_L", "Chest",      (-0.110, 0.190, 0.410),  (-0.104, 0.205, 0.195), 0.0),
        ("Forearm_L",  "UpperArm_L", (-0.104, 0.205, 0.195),  (-0.102, 0.214, 0.020), 0.0),
        ("Hand_L",     "Forearm_L",  (-0.102, 0.214, 0.020),  (-0.102, 0.248, 0.010), 0.0),
        ("UpperArm_R", "Chest",      ( 0.110, 0.190, 0.410),  ( 0.104, 0.205, 0.195), 0.0),
        ("Forearm_R",  "UpperArm_R", ( 0.104, 0.205, 0.195),  ( 0.102, 0.214, 0.020), 0.0),
        ("Hand_R",     "Forearm_R",  ( 0.102, 0.214, 0.020),  ( 0.102, 0.248, 0.010), 0.0),
        ("Thigh_L",    "Pelvis",     (-0.116, -0.205, 0.425), (-0.105, -0.292, 0.212), 0.0),
        ("Shin_L",     "Thigh_L",    (-0.105, -0.292, 0.212), (-0.104, -0.254, 0.020), 0.0),
        ("Foot_L",     "Shin_L",     (-0.104, -0.254, 0.020), (-0.104, -0.220, 0.010), 0.0),
        ("Thigh_R",    "Pelvis",     ( 0.116, -0.205, 0.425), ( 0.105, -0.292, 0.212), 0.0),
        ("Shin_R",     "Thigh_R",    ( 0.105, -0.292, 0.212), ( 0.104, -0.254, 0.020), 0.0),
        ("Foot_R",     "Shin_R",     ( 0.104, -0.254, 0.020), ( 0.104, -0.220, 0.010), 0.0),
    ]
    arm_obj = build_armature("Sheep", bone_defs)

    def sheep_weight_fn(co: Vector, mname: str, tg: str):
        x, y, z = co.x, co.y, co.z
        if tg in ("eye", "topknot") or mname == "mat_eye":
            return {"Head": 1.0}
        if tg == "ear_l":
            t = smoothstep(0.070, 0.108, abs(x))
            return {"Ear_L": t, "Head": 1.0 - t}
        if tg == "ear_r":
            t = smoothstep(0.070, 0.108, abs(x))
            return {"Ear_R": t, "Head": 1.0 - t}
        if tg == "head":
            if y > 0.39:
                t_h = smoothstep(0.37, 0.43, y)
                return {"Neck_02": 1.0 - t_h, "Head": t_h}
            t_n = smoothstep(0.28, 0.40, y)
            return {"Chest": 1.0 - t_n, "Neck_01": t_n * 0.55, "Neck_02": t_n * 0.45}
        if tg == "tail":
            t1 = smoothstep(-0.37, -0.41, y)
            t2 = smoothstep(0.49, 0.41, z)
            return {"Pelvis": 1.0 - t1, "Tail_01": t1 * (1.0 - t2), "Tail_02": t1 * t2}
        if tg in ("fl", "fr", "hl", "hr"):
            is_front = tg in ("fl", "fr")
            sfx = "R" if tg in ("fr", "hr") else "L"
            if is_front:
                if z > 0.195:
                    t_k = smoothstep(0.235, 0.175, z)
                    w_up = smoothstep(0.27, 0.35, z)
                    return {"Chest": w_up, f"UpperArm_{sfx}": (1.0 - w_up) * (1.0 - t_k), f"Forearm_{sfx}": (1.0 - w_up) * t_k}
                t_h = smoothstep(0.042, 0.016, z)
                return {f"Forearm_{sfx}": 1.0 - t_h, f"Hand_{sfx}": t_h}
            else:
                if z > 0.212:
                    t_k = smoothstep(0.255, 0.190, z)
                    w_up = smoothstep(0.28, 0.36, z)
                    return {"Pelvis": w_up, f"Thigh_{sfx}": (1.0 - w_up) * (1.0 - t_k), f"Shin_{sfx}": (1.0 - w_up) * t_k}
                t_h = smoothstep(0.042, 0.016, z)
                return {f"Shin_{sfx}": 1.0 - t_h, f"Foot_{sfx}": t_h}
        if y > 0.30 and z > 0.48:
            t_n = smoothstep(0.30, 0.40, y)
            return {"Chest": 1.0 - t_n, "Neck_01": t_n * 0.7, "Neck_02": t_n * 0.3}
        if y < -0.01:
            t = smoothstep(-0.15, 0.03, y)
            return {"Pelvis": 1.0 - t, "Spine": t}
        elif y < 0.15:
            t = smoothstep(-0.01, 0.16, y)
            return {"Spine": 1.0 - t, "Chest": t}
        return {"Chest": 1.0}

    assign_smooth_weights(obj, arm_obj, sheep_weight_fn, smooth_iters=3, rigid_mats=("mat_eye",), vert_tags=vert_tags, isolated_tags=("ear_l", "ear_r"))

    rest_heads = {b.name: b.head_local.copy() for b in arm_obj.data.bones}
    rest_tails = {b.name: b.tail_local.copy() for b in arm_obj.data.bones}
    l_f1 = (rest_tails["UpperArm_L"] - rest_heads["UpperArm_L"]).length
    l_f2 = (rest_tails["Forearm_L"] - rest_heads["Forearm_L"]).length
    l_h1 = (rest_tails["Thigh_L"] - rest_heads["Thigh_L"]).length
    l_h2 = (rest_tails["Shin_L"] - rest_heads["Shin_L"]).length

    def pose_sheep(
        pelvis_off: Vector, pelvis_rot, spine_rot, chest_rot,
        neck1_rot, neck2_rot, head_rot, ear_l_rot, ear_r_rot, tail1_rot, tail2_rot,
        foot_targets: dict, foot_swings: dict = None, neck_stretch: Vector = Vector(),
    ):
        wm = {"Root": Matrix.Identity(4)}
        set_bone_world_rotation(arm_obj, "Root", Vector(), (0.0, 0.0, 0.0), wm)
        set_bone_world_rotation(arm_obj, "Pelvis", pelvis_off, pelvis_rot, wm)
        set_bone_world_rotation(arm_obj, "Spine", Vector(), spine_rot, wm)
        set_bone_world_rotation(arm_obj, "Chest", Vector(), chest_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_01", neck_stretch, neck1_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_02", Vector(), neck2_rot, wm)
        set_bone_world_rotation(arm_obj, "Head", Vector(), head_rot, wm)
        set_bone_world_rotation(arm_obj, "Ear_L", Vector(), ear_l_rot, wm)
        set_bone_world_rotation(arm_obj, "Ear_R", Vector(), ear_r_rot, wm)
        set_bone_world_rotation(arm_obj, "Tail_01", Vector(), tail1_rot, wm)
        set_bone_world_rotation(arm_obj, "Tail_02", Vector(), tail2_rot, wm)

        chest_delta = wm["Chest"] @ arm_obj.data.bones["Chest"].matrix_local.inverted()
        pelvis_delta = wm["Pelvis"] @ arm_obj.data.bones["Pelvis"].matrix_local.inverted()

        for sfx in ("L", "R"):
            sh_w = chest_delta @ rest_heads[f"UpperArm_{sfx}"]
            mid_f, end_f = solve_two_bone_ik(sh_w, foot_targets[f"F{sfx}"], l_f1, l_f2, Vector((0.0, 1.0, 0.12)))
            set_bone_world_direction(arm_obj, f"UpperArm_{sfx}", sh_w, mid_f, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Forearm_{sfx}", mid_f, end_f, wm, Vector((1.0, 0.0, 0.0)))
            sw_f = foot_swings.get(f"F{sfx}", 0.0) if foot_swings else 0.0
            set_bone_world_direction(arm_obj, f"Hand_{sfx}", end_f, end_f + Vector((0.0, 0.034, -0.010 - 0.016 * math.sin(math.pi * sw_f))), wm, Vector((1.0, 0.0, 0.0)))

            hp_w = pelvis_delta @ rest_heads[f"Thigh_{sfx}"]
            mid_h, end_h = solve_two_bone_ik(hp_w, foot_targets[f"H{sfx}"], l_h1, l_h2, Vector((0.0, -1.0, 0.12)))
            set_bone_world_direction(arm_obj, f"Thigh_{sfx}", hp_w, mid_h, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Shin_{sfx}", mid_h, end_h, wm, Vector((1.0, 0.0, 0.0)))
            sw_h = foot_swings.get(f"H{sfx}", 0.0) if foot_swings else 0.0
            set_bone_world_direction(arm_obj, f"Foot_{sfx}", end_h, end_h + Vector((0.0, 0.034, -0.010 - 0.016 * math.sin(math.pi * sw_h))), wm, Vector((1.0, 0.0, 0.0)))

    rest_feet = {
        "FL": rest_heads["Hand_L"].copy(), "FR": rest_heads["Hand_R"].copy(),
        "HL": rest_heads["Foot_L"].copy(), "HR": rest_heads["Foot_R"].copy(),
    }

    # 10a. idle (3.2 s = 96 frames)
    def eval_sheep_idle(u: float):
        ang = 2.0 * math.pi * u
        breath = math.sin(ang)
        chew = math.sin(ang * 5.0) * 0.022
        look = math.sin(ang + 0.7) * 0.10
        pose_sheep(
            pelvis_off=Vector((0.005 * math.sin(ang), 0.0, 0.005 * breath)),
            pelvis_rot=(0.006 * breath, 0.010 * math.sin(ang), 0.0),
            spine_rot=(-0.005 * breath, 0.0, 0.0), chest_rot=(0.010 * breath, 0.0, 0.0),
            neck1_rot=(-0.014 * breath, 0.0, look * 0.4), neck2_rot=(0.008 * breath, 0.0, look * 0.4),
            head_rot=(chew + 0.022 * math.sin(ang * 2.0), 0.0, look * 0.6),
            ear_l_rot=(0.0,  0.06 * math.sin(ang * 2.0), 0.05 * breath),
            ear_r_rot=(0.0, -0.06 * math.sin(ang * 2.0), -0.05 * breath),
            tail1_rot=(0.04 * math.sin(ang * 2.0), 0.0, 0.09 * math.sin(ang * 3.0)),
            tail2_rot=(0.03 * math.sin(ang * 2.0), 0.0, 0.12 * math.sin(ang * 3.0 - 0.5)),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "idle", 96, eval_sheep_idle)

    # 10b. walk (1.2 s = 36 frames, v_walk = 0.56 m/s, zero foot-slide!)
    SHEEP_WALK_SPEED = 0.56
    SHEEP_WALK_T = 1.20
    SHEEP_DUTY = 0.68
    SHEEP_STANCE_LEN = SHEEP_WALK_SPEED * SHEEP_WALK_T * SHEEP_DUTY

    def eval_sheep_walk(u: float):
        ang = 2.0 * math.pi * u
        bob = math.sin(ang * 2.0)
        sway = math.sin(ang)
        feet, swings = {}, {}
        for k, ph in (("HL", 0.00), ("FL", 0.25), ("HR", 0.50), ("FR", 0.75)):
            pos, _, sw = foot_walk_trajectory(u, ph, rest_feet[k], SHEEP_STANCE_LEN, SHEEP_DUTY, 0.056)
            feet[k], swings[k] = pos, sw
        pose_sheep(
            pelvis_off=Vector((0.016 * sway, 0.0, 0.012 * bob - 0.010)),
            pelvis_rot=(0.032 * math.cos(ang * 2.0), 0.068 * sway, -0.036 * sway),
            spine_rot=(-0.022 * math.cos(ang * 2.0), -0.035 * sway, 0.042 * sway),
            chest_rot=(0.026 * bob, -0.032 * sway, 0.032 * sway),
            neck1_rot=(0.048 * math.sin(ang * 2.0 - 0.3), 0.0, -0.028 * sway),
            neck2_rot=(-0.030 * math.sin(ang * 2.0 - 0.6), 0.0, -0.020 * sway),
            head_rot=(-0.040 * math.sin(ang * 2.0 - 0.8), -0.035 * sway, -0.024 * sway),
            ear_l_rot=(0.0,  0.14 * bob, 0.07 * sway),
            ear_r_rot=(0.0, -0.14 * bob, -0.07 * sway),
            tail1_rot=(0.05 * bob, 0.0, 0.16 * sway),
            tail2_rot=(0.05 * bob, 0.0, 0.20 * math.sin(ang - 0.4)),
            foot_targets=feet, foot_swings=swings,
        )

    bake_action(arm_obj, "walk", 36, eval_sheep_walk)

    # 10c. graze (3.2 s = 96 frames): 100% LEVEL torso -> TALL straight legs (ZERO crouched knees!)
    def eval_sheep_graze(u: float):
        down = smoothstep(0.03, 0.24, u) * (1.0 - smoothstep(0.76, 0.97, u))
        nibble = math.sin(2.0 * math.pi * u * 6.0) * down
        sweep = math.sin(2.0 * math.pi * (u - 0.24) * 1.5) * down
        pose_sheep(
            pelvis_off=Vector((0.0, 0.012 * down, 0.008 * down)),
            pelvis_rot=(0.0, 0.0, 0.0),
            spine_rot=(-0.01 * down, 0.0, 0.0),
            chest_rot=(-0.02 * down, 0.0, 0.0),
            neck_stretch=Vector((0.0, 0.032 * down, -0.056 * down)),
            neck1_rot=(-0.52 * down + 0.03 * nibble, 0.0, 0.10 * sweep),
            neck2_rot=(-0.46 * down + 0.04 * nibble, 0.0, 0.10 * sweep),
            head_rot=(-0.16 * down + 0.08 * nibble, 0.04 * sweep, 0.10 * sweep),
            # Droop ears softly downward: -Y drops Left ear, +Y drops Right ear!
            ear_l_rot=(0.0, -0.14 * down, 0.08 * down),
            ear_r_rot=(0.0,  0.14 * down, -0.08 * down),
            tail1_rot=(0.04 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.12 * math.sin(2.0 * math.pi * u * 3.0)),
            tail2_rot=(0.04 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.15 * math.sin(2.0 * math.pi * u * 3.0 - 0.4)),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "graze", 96, eval_sheep_graze)

    # 10d. look_up (2.4 s = 72 frames): alert curious gaze UP & left/right with TRUE UPWARD-PERKED ears!
    def eval_sheep_look_up(u: float):
        up_env = smoothstep(0.05, 0.24, u) * (1.0 - smoothstep(0.76, 0.96, u))
        scan = math.sin(2.0 * math.pi * (u - 0.22) * 1.4) * up_env
        pose_sheep(
            pelvis_off=Vector((0.0, -0.004 * up_env, 0.004 * up_env)),
            pelvis_rot=(0.015 * up_env, 0.0, 0.0),
            spine_rot=(0.02 * up_env, 0.0, 0.0),
            chest_rot=(0.03 * up_env, 0.0, 0.04 * scan),
            neck1_rot=(0.11 * up_env, 0.0, 0.12 * scan),
            neck2_rot=(0.11 * up_env, 0.0, 0.14 * scan),
            head_rot=(0.06 * up_env, 0.05 * scan, 0.26 * scan),
            # EXACT right-hand rule around +Y: +Y lifts Left(-X) ear UP, -Y lifts Right(+X) ear UP!
            ear_l_rot=(0.0,  0.34 * up_env, -0.10 * up_env),
            ear_r_rot=(0.0, -0.34 * up_env,  0.10 * up_env),
            tail1_rot=(-0.03 * up_env, 0.0, 0.06 * scan),
            tail2_rot=(-0.03 * up_env, 0.0, 0.08 * scan),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "look_up", 72, eval_sheep_look_up)
    return arm_obj, obj, SHEEP_WALK_SPEED


# =============================================================================
# 7. SPECIES C — FARMHOUSE HEN (hen.glb) — Iteration 3 Final Polish
# =============================================================================

def build_hen():
    mats = [
        make_material("mat_plumage_main",   (1.0, 1.0, 1.0, 1.0), roughness=0.90),  # 0
        make_material("mat_plumage_accent", (1.0, 1.0, 1.0, 1.0), roughness=0.88),  # 1
        make_material("mat_comb_wattle",    (1.0, 1.0, 1.0, 1.0), roughness=0.58),  # 2
        make_material("mat_beak_legs",      (1.0, 1.0, 1.0, 1.0), roughness=0.66),  # 3
        make_material("mat_eye",            (1.0, 1.0, 1.0, 1.0), roughness=0.12),  # 4
    ]

    bm = bmesh.new()
    tag_l = bm.verts.layers.int.new("part_tag")
    tag_names = {0: "body", 1: "neck", 2: "head", 3: "tail", 4: "wing_l", 5: "wing_r", 6: "leg_l", 7: "leg_r", 8: "comb", 9: "beak", 10: "eye"}

    # --- 1. Continuous Plump Teardrop Body -> Fuller Smooth S-Neck -> Cozy Avian Skull ---
    M = 14
    hen_profile = [
        (-0.175, 0.250, 0.056, 0.046, -0.48, 0),  # 0 lush wide tail cushion!
        (-0.120, 0.220, 0.086, 0.076, -0.20, 0),  # 1 plump rump
        (-0.055, 0.200, 0.105, 0.092, -0.02, 0),  # 2 back / pelvis
        ( 0.015, 0.194, 0.110, 0.095,  0.05, 0),  # 3 cozy round belly
        ( 0.078, 0.208, 0.098, 0.088, -0.14, 0),  # 4 full rounded breast
        ( 0.114, 0.244, 0.076, 0.074, -0.55, 1),  # 5 fluffy lower neck / hackle
        ( 0.128, 0.282, 0.058, 0.058, -0.82, 1),  # 6 fuller mid neck!
        ( 0.136, 0.316, 0.048, 0.050, -0.68, 1),  # 7 upper neck
        ( 0.148, 0.338, 0.049, 0.048, -0.16, 2),  # 8 fuller skull (100% covers eye backs!)
        ( 0.170, 0.338, 0.040, 0.038,  0.22, 2),  # 9 brow / eye sockets
        ( 0.186, 0.332, 0.023, 0.023,  0.28, 2),  # 10 beak base face
    ]
    b_rings = [
        make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized(), rx, rz, M, top_pinch=0.05, bot_flat=0.02, side_bulge=0.04)
        for cy, cz, rx, rz, pitch, _ in hen_profile
    ]
    v_body, _ = add_lofted_tube(bm, b_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=0)
    for ri, row in enumerate(hen_profile):
        for v in v_body[ri]:
            v[tag_l] = row[5]

    # --- 2. Neat Closed Curved Storybook Beak ---
    ub_rings = []
    for i in range(5):
        t = i / 4.0
        p = Vector((0.0, 0.182 + 0.044 * t, 0.334 + 0.004 * math.sin(t * math.pi) - 0.014 * (t ** 1.7)))
        rx = 0.0145 * (1.0 - 0.88 * (t ** 1.15))
        rz = 0.0115 * (1.0 - 0.84 * (t ** 1.15))
        ub_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), max(0.0018, rx), max(0.0018, rz), 6, bot_flat=0.45))
    add_lofted_tube(bm, ub_rings, mat_idx=3, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=9, simple_caps=True)

    lb_rings = []
    for i in range(4):
        t = i / 3.0
        p = Vector((0.0, 0.182 + 0.036 * t, 0.326 - 0.006 * (t ** 1.3)))
        rx = 0.0115 * (1.0 - 0.85 * (t ** 1.15))
        rz = 0.0075 * (1.0 - 0.82 * (t ** 1.15))
        lb_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), max(0.0016, rx), max(0.0015, rz), 4, top_pinch=0.35))
    add_lofted_tube(bm, lb_rings, mat_idx=3, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=9, simple_caps=True)

    # --- 3. ONE Continuous Sculpted 5-Peak Serrated Fleshy Comb (crisp charming farmyard silhouette!) ---
    n_c = 21
    comb_rings = []
    for i in range(n_c):
        t = i / (n_c - 1)
        y_c = 0.186 - 0.088 * t
        z_base = 0.352 + 0.020 * math.sin(t * math.pi)
        env_c = math.sin(t * math.pi) ** 0.55
        # Crisp 5-peak serrated scallop ridge!
        wave = 0.38 + 0.62 * (abs(math.sin(t * math.pi * 5.0)) ** 0.75)
        h_top = 0.010 + 0.034 * env_c * wave
        z_mid = z_base + h_top * 0.50
        rz_c = max(0.004, h_top * 0.52)
        rx_c = (0.0055 + 0.0035 * env_c) * (1.0 - 0.20 * (1.0 - wave))
        comb_rings.append(make_ellipse_ring(Vector((0.0, y_c, z_mid)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx_c, rz_c, 6))
    add_lofted_tube(bm, comb_rings, mat_idx=2, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=8, simple_caps=True)

    for side in (1.0, -1.0):
        w_rings = []
        for i in range(4):
            t = i / 3.0
            p = Vector((0.010 * side + 0.004 * side * t, 0.182 - 0.005 * t, 0.324 - 0.024 * t))
            r = 0.0085 * math.sin((0.18 + 0.78 * t) * math.pi) + 0.0022
            w_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), r * 0.65, r * 1.12, 4))
        add_lofted_tube(bm, w_rings, mat_idx=2, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=8, simple_caps=True)

    # --- 4. Bright Expressive Anime Bird Eyes (rear hemisphere flattened -> 0 poke-through on back of skull!) ---
    eye_specs = []
    add_sculpted_eye_pair(
        bm,
        center_r=Vector((0.036, 0.166, 0.344)),
        radius=0.0112,
        gaze_dir_r=Vector((0.78, 0.60, 0.08)),
        mat_eye_idx=4, mat_lid_idx=0, tag_layer=tag_l, tag_val=10,
        eye_specs_out=eye_specs,
        iris_col=hex_lin("#E09428"), pupil_col=hex_lin("#141110"), sclera_col=hex_lin("#F6EFE2"),
        horizontal_pupil=False,
    )

    # --- 5. Sleek Flank-Hugging Layered Sculpted Wings (100% EXACT isolated tag -> ZERO tear during flap!) ---
    for side, wtag in ((1.0, 5), (-1.0, 4)):
        wc_pts = [
            (Vector((0.088 * side,  0.072, 0.236)), 0.012, 0.036),
            (Vector((0.110 * side,  0.025, 0.222)), 0.015, 0.052),
            (Vector((0.110 * side, -0.035, 0.208)), 0.014, 0.048),
            (Vector((0.096 * side, -0.095, 0.202)), 0.011, 0.034),
            (Vector((0.072 * side, -0.145, 0.206)), 0.006, 0.016),
        ]
        wc_rings = []
        for pt, rx, rz in wc_pts:
            ring = []
            for j in range(8):
                ang = 2.0 * math.pi * j / 8
                ox = math.cos(ang) * rx
                oz = math.sin(ang) * rz
                if ox * side < 0:
                    ox *= 0.35
                curve_x = -side * (oz * oz) * 3.6
                ring.append(pt + Vector((ox + curve_x, 0.0, oz)))
            wc_rings.append(ring)
        add_lofted_tube(bm, wc_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=wtag, simple_caps=True)

        for fi in range(6):
            ft = fi / 5.0
            # Positioned cleanly along outer trailing edge so scalloped accent wing feathers show clearly folded & spread!
            root_f = Vector(((0.115 - 0.014 * ft) * side,  0.028 - 0.078 * ft, 0.194 + 0.010 * ft))
            tip_f  = Vector(((0.110 - 0.032 * ft) * side, -0.068 - 0.100 * ft, 0.172 + 0.030 * ft))
            f_rings = []
            for si in range(4):
                st = si / 3.0
                p = root_f.lerp(tip_f, st) + Vector((0.006 * side * math.sin(st * math.pi), 0.0, 0.005 * math.sin(st * math.pi)))
                w_fe = 0.020 * (1.0 - 0.56 * (st ** 1.5))
                th_fe = 0.0042 * (1.0 - 0.45 * st)
                f_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), th_fe, w_fe, 4))
            add_lofted_tube(bm, f_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=wtag, simple_caps=True)

    # --- 6. Lush Broad Overlapping Fan of Curved Hen Tail Feathers (main upright fan + plump base coverts!) ---
    tail_specs = [
        ( 0.000, -0.264, 0.356, 0.035, 1),
        ( 0.025, -0.256, 0.344, 0.033, 1),
        (-0.025, -0.256, 0.344, 0.033, 1),
        ( 0.049, -0.238, 0.318, 0.029, 0),
        (-0.049, -0.238, 0.318, 0.029, 0),
        ( 0.015, -0.238, 0.314, 0.031, 0),
        (-0.015, -0.238, 0.314, 0.031, 0),
        ( 0.040, -0.222, 0.288, 0.027, 1),
        (-0.040, -0.222, 0.288, 0.027, 1),
        # Lower base covert feathers bridging rump into tail fan seamlessly!
        ( 0.000, -0.224, 0.285, 0.032, 0),
        ( 0.030, -0.212, 0.268, 0.028, 0),
        (-0.030, -0.212, 0.268, 0.028, 0),
    ]
    for fx, ty, tz, fw, mi in tail_specs:
        p0 = Vector((fx * 0.42, -0.130, 0.238))
        p1 = Vector((fx * 0.80, (p0.y + ty) * 0.52, (p0.z + tz) * 0.55 + 0.014))
        p2 = Vector((fx, ty, tz))
        tf_rings = []
        for si in range(4):
            st = si / 3.0
            p = eval_catmull_rom([p0, p1, p2], st)
            dp = eval_catmull_rom([p0, p1, p2], min(1.0, st + 0.05)) - eval_catmull_rom([p0, p1, p2], max(0.0, st - 0.05))
            rt, up, _ = build_frame(dp, Vector((0.0, 1.0, 0.0)))
            w_cur = fw * math.sin((0.30 + 0.64 * st) * math.pi)
            th_cur = 0.0065 * (1.0 - 0.50 * st)
            tf_rings.append(make_ellipse_ring(p, rt, up, max(0.004, w_cur), max(0.0022, th_cur), 4))
        add_lofted_tube(bm, tf_rings, mat_idx=mi, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=3, simple_caps=True)

    # --- 7. Feathered Drumsticks -> Jointed Avian Shanks -> 4-Toed Bird Feet ---
    for side, ltag in ((1.0, 7), (-1.0, 6)):
        cx = 0.048 * side
        drum_pts = [
            (Vector((cx * 1.12, -0.005, 0.175)), 0.040, 0.044),
            (Vector((cx * 1.04, -0.018, 0.135)), 0.029, 0.031),
            (Vector((cx,        -0.030, 0.100)), 0.014, 0.015),
        ]
        add_lofted_tube(bm, [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), rx, ry, 6) for p, rx, ry in drum_pts], mat_idx=0, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=ltag, simple_caps=True)

        sh_pts = [
            (Vector((cx, -0.030, 0.102)), 0.010, 0.011), (Vector((cx, -0.020, 0.068)), 0.0075, 0.0085),
            (Vector((cx, -0.006, 0.035)), 0.0072, 0.0082), (Vector((cx,  0.004, 0.011)), 0.0095, 0.0105),
        ]
        add_lofted_tube(bm, [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), rx, ry, 6) for p, rx, ry in sh_pts], mat_idx=3, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=ltag, simple_caps=True)

        foot_hub = Vector((cx, 0.004, 0.008))
        for yaw_t, tlen, trad in ((0.0, 0.056, 0.0055), (0.46 * side, 0.044, 0.0050), (-0.44 * side, 0.042, 0.0050), (math.pi, 0.026, 0.0046)):
            dir_t = Vector((math.sin(yaw_t), math.cos(yaw_t), 0.0))
            rt_t = Vector((dir_t.y, -dir_t.x, 0.0))
            trings = []
            for si in range(3):
                st = si / 2.0
                r_cur = trad * (1.0 - 0.58 * st)
                pz = max(r_cur * 0.85, 0.008 * (1.0 - 0.45 * st))
                trings.append(make_ellipse_ring(Vector((foot_hub.x + dir_t.x * tlen * st, foot_hub.y + dir_t.y * tlen * st, pz)), rt_t, Vector((0, 0, 1)), r_cur, r_cur * 0.82, 4))
            add_lofted_tube(bm, trings, mat_idx=3, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=ltag, simple_caps=True)

    obj = create_mesh_object_from_bmesh("HenMesh", bm, mats, subsurf_levels=1, tag_layer=tag_l, tag_group_names=tag_names)
    vert_tags = extract_and_clear_tag_groups(obj)
    clamp_feet_to_ground(obj)

    def hen_vcol(co: Vector, nrm: Vector, mname: str):
        n1 = fbm3(co.x * 8.5, co.y * 8.5, co.z * 8.5, seed=6.3) * 0.5 + 0.5
        if mname == "mat_eye":
            return eval_analytical_eye_color(co, eye_specs)
        elif mname == "mat_comb_wattle":
            tip_w = smoothstep(0.355, 0.402, co.z)
            return lerp_col(hex_lin("#B82C2A"), hex_lin("#E0463A"), tip_w * 0.65 + 0.20 * n1)
        elif mname == "mat_beak_legs":
            if co.z > 0.25:
                t_tip = smoothstep(0.180, 0.228, co.y)
                return lerp_col(hex_lin("#E4AC42"), hex_lin("#BD8026"), t_tip)
            else:
                return mul_col(hex_lin("#DFA540"), 0.90 + 0.14 * n1)
        elif mname == "mat_plumage_accent":
            tip_g = smoothstep(0.16, 0.36, co.z)
            c = lerp_col((0.76, 0.74, 0.73, 1.0), (1.00, 0.98, 0.95, 1.0), tip_g * 0.55 + 0.30)
            return mul_col(c, 0.90 + 0.14 * n1)
        else:
            up_w = smoothstep(-0.35, 0.85, nrm.z)
            # Soft feather-scallop subtle banding along back & breast (no pale neck streak!)
            scallop = 0.5 + 0.5 * math.sin(co.y * 55.0 + math.cos(co.x * 48.0) * 1.6)
            c = lerp_col((0.80, 0.76, 0.74, 1.0), (1.00, 0.98, 0.94, 1.0), up_w)
            return mul_col(c, 0.90 + 0.08 * n1 + 0.05 * scallop)

    paint_vertex_colors(obj, hen_vcol)

    bone_defs = [
        ("Root",      None,      (0.0, 0.0, 0.0),         (0.0, 0.08, 0.0),       0.0),
        ("Pelvis",    "Root",    (0.0, -0.02, 0.195),     (0.0,  0.04, 0.205),    0.0),
        ("Chest",     "Pelvis",  (0.0,  0.04, 0.205),     (0.0,  0.11, 0.235),    0.0),
        ("Neck_01",   "Chest",   (0.0,  0.11, 0.235),     (0.0,  0.130, 0.285),   0.0),
        ("Neck_02",   "Neck_01", (0.0,  0.130, 0.285),    (0.0,  0.146, 0.335),   0.0),
        ("Head",      "Neck_02", (0.0,  0.146, 0.335),    (0.0,  0.222, 0.330),   0.0),
        ("Tail",      "Pelvis",  (0.0, -0.135, 0.238),    (0.0, -0.248, 0.338),   0.0),
        ("Wing_L",    "Chest",   (-0.088, 0.062, 0.232),  (-0.108, -0.035, 0.208), 0.0),
        ("WingTip_L", "Wing_L",  (-0.108, -0.035, 0.208), (-0.085, -0.145, 0.200), 0.0),
        ("Wing_R",    "Chest",   ( 0.088, 0.062, 0.232),  ( 0.108, -0.035, 0.208), 0.0),
        ("WingTip_R", "Wing_R",  ( 0.108, -0.035, 0.208), ( 0.085, -0.145, 0.200), 0.0),
        ("Thigh_L",   "Pelvis",  (-0.048, -0.005, 0.165), (-0.048, -0.030, 0.100), 0.0),
        ("Shin_L",    "Thigh_L", (-0.048, -0.030, 0.100), (-0.048,  0.004, 0.011), 0.0),
        ("Foot_L",    "Shin_L",  (-0.048,  0.004, 0.011), (-0.048,  0.052, 0.008), 0.0),
        ("Thigh_R",   "Pelvis",  ( 0.048, -0.005, 0.165), ( 0.048, -0.030, 0.100), 0.0),
        ("Shin_R",    "Thigh_R", ( 0.048, -0.030, 0.100), ( 0.048,  0.004, 0.011), 0.0),
        ("Foot_R",    "Shin_R",  ( 0.048,  0.004, 0.011), ( 0.048,  0.052, 0.008), 0.0),
    ]
    arm_obj = build_armature("Hen", bone_defs)

    # EXACT part-tag-driven weights -> 0.00% wing-to-body cross-bleed!!
    def hen_weight_fn(co: Vector, mname: str, tg: str):
        x, y, z = co.x, co.y, co.z
        if tg in ("eye", "comb", "beak") or mname in ("mat_eye", "mat_comb_wattle"):
            return {"Head": 1.0}
        if tg == "wing_l":
            t_tip = smoothstep(-0.02, -0.095, y)
            return {"Wing_L": 1.0 - t_tip, "WingTip_L": t_tip}
        if tg == "wing_r":
            t_tip = smoothstep(-0.02, -0.095, y)
            return {"Wing_R": 1.0 - t_tip, "WingTip_R": t_tip}
        if tg == "tail":
            t_t = smoothstep(-0.125, -0.168, y)
            return {"Pelvis": 1.0 - t_t, "Tail": t_t}
        if tg in ("leg_l", "leg_r"):
            sfx = "R" if tg == "leg_r" else "L"
            if z > 0.100:
                t_u = smoothstep(0.110, 0.160, z)
                return {"Pelvis": t_u * 0.55, f"Thigh_{sfx}": 1.0 - t_u * 0.55}
            elif z > 0.018:
                t_k = smoothstep(0.108, 0.088, z)
                return {f"Thigh_{sfx}": 1.0 - t_k, f"Shin_{sfx}": t_k}
            t_f = smoothstep(0.022, 0.010, z)
            return {f"Shin_{sfx}": 1.0 - t_f, f"Foot_{sfx}": t_f}
        if tg == "head" or (z > 0.312 and y > 0.105):
            t_hd = smoothstep(0.308, 0.338, z)
            return {"Neck_02": 1.0 - t_hd, "Head": t_hd}
        if tg == "neck" or (z > 0.235 and y > 0.075):
            t_n = smoothstep(0.235, 0.312, z)
            if t_n < 0.5:
                f = t_n * 2.0
                return {"Chest": 1.0 - f, "Neck_01": f}
            f = (t_n - 0.5) * 2.0
            return {"Neck_01": 1.0 - f, "Neck_02": f}
        if y < -0.130 and z > 0.220:
            t_t = smoothstep(-0.125, -0.170, y)
            return {"Pelvis": 1.0 - t_t, "Tail": t_t}
        t_c = smoothstep(-0.02, 0.07, y)
        return {"Pelvis": 1.0 - t_c, "Chest": t_c}

    assign_smooth_weights(
        obj, arm_obj, hen_weight_fn, smooth_iters=2,
        rigid_mats=("mat_eye", "mat_comb_wattle"),
        vert_tags=vert_tags,
        isolated_tags=("wing_l", "wing_r", "leg_l", "leg_r"),
    )

    rest_heads = {b.name: b.head_local.copy() for b in arm_obj.data.bones}
    rest_tails = {b.name: b.tail_local.copy() for b in arm_obj.data.bones}
    l_leg1 = (rest_tails["Thigh_L"] - rest_heads["Thigh_L"]).length
    l_leg2 = (rest_tails["Shin_L"] - rest_heads["Shin_L"]).length
    l_w1 = (rest_tails["Wing_L"] - rest_heads["Wing_L"]).length
    l_w2 = (rest_tails["WingTip_L"] - rest_heads["WingTip_L"]).length

    def pose_hen(
        pelvis_off: Vector, pelvis_rot, chest_rot, neck1_rot, neck2_rot, head_rot,
        tail_rot,
        wing_spread_rad: float, wing_elev_rad: float, wing_tip_elev_rad: float,
        foot_l_tgt: Vector, foot_r_tgt: Vector, swing_l: float = 0.0, swing_r: float = 0.0,
    ):
        wm = {"Root": Matrix.Identity(4)}
        set_bone_world_rotation(arm_obj, "Root", Vector(), (0.0, 0.0, 0.0), wm)
        set_bone_world_rotation(arm_obj, "Pelvis", pelvis_off, pelvis_rot, wm)
        set_bone_world_rotation(arm_obj, "Chest", Vector(), chest_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_01", Vector(), neck1_rot, wm)
        set_bone_world_rotation(arm_obj, "Neck_02", Vector(), neck2_rot, wm)
        set_bone_world_rotation(arm_obj, "Head", Vector(), head_rot, wm)
        set_bone_world_rotation(arm_obj, "Tail", Vector(), tail_rot, wm)

        chest_delta = wm["Chest"] @ arm_obj.data.bones["Chest"].matrix_local.inverted()
        chest_rot3 = chest_delta.to_3x3()
        for sfx, x_sign in (("L", -1.0), ("R", 1.0)):
            w_head = chest_delta @ rest_heads[f"Wing_{sfx}"]
            if abs(wing_spread_rad) < 1e-4 and abs(wing_elev_rad) < 1e-4:
                set_bone_world_rotation(arm_obj, f"Wing_{sfx}", Vector(), (0.0, 0.0, 0.0), wm)
                set_bone_world_rotation(arm_obj, f"WingTip_{sfx}", Vector(), (0.0, 0.0, 0.0), wm)
            else:
                sp_u = clamp(wing_spread_rad / 1.25, 0.0, 1.0)
                dir_fold = Vector((0.18 * x_sign, -0.96, -0.22)).normalized()
                dir_open = Vector((math.cos(wing_elev_rad) * x_sign, -0.15 * math.cos(wing_elev_rad), math.sin(wing_elev_rad))).normalized()
                w1_dir = chest_rot3 @ dir_fold.lerp(dir_open, sp_u).normalized()
                w_mid = w_head + w1_dir * l_w1
                twist_w = chest_rot3 @ Vector((0.0, 1.0, 0.25))
                set_bone_world_direction(arm_obj, f"Wing_{sfx}", w_head, w_mid, wm, twist_w)

                dir_tip_open = Vector((math.cos(wing_tip_elev_rad) * x_sign, -0.25 * math.cos(wing_tip_elev_rad), math.sin(wing_tip_elev_rad))).normalized()
                w2_dir = chest_rot3 @ Vector((-0.18 * x_sign, -0.98, -0.07)).normalized().lerp(dir_tip_open, sp_u).normalized()
                w_end = w_mid + w2_dir * l_w2
                set_bone_world_direction(arm_obj, f"WingTip_{sfx}", w_mid, w_end, wm, twist_w)

        pelvis_delta = wm["Pelvis"] @ arm_obj.data.bones["Pelvis"].matrix_local.inverted()
        for sfx, tgt, sw in (("L", foot_l_tgt, swing_l), ("R", foot_r_tgt, swing_r)):
            hp_w = pelvis_delta @ rest_heads[f"Thigh_{sfx}"]
            mid_l, end_l = solve_two_bone_ik(hp_w, tgt, l_leg1, l_leg2, Vector((0.0, -1.0, 0.05)))
            set_bone_world_direction(arm_obj, f"Thigh_{sfx}", hp_w, mid_l, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Shin_{sfx}", mid_l, end_l, wm, Vector((1.0, 0.0, 0.0)))
            toe_z = -0.003 - 0.018 * math.sin(math.pi * sw)
            set_bone_world_direction(arm_obj, f"Foot_{sfx}", end_l, end_l + Vector((0.0, 0.048, toe_z)), wm, Vector((1.0, 0.0, 0.0)))

    rf_l = rest_heads["Foot_L"].copy()
    rf_r = rest_heads["Foot_R"].copy()

    def eval_hen_idle(u: float):
        ang = 2.0 * math.pi * u
        breath = math.sin(ang * 2.0)
        glance = math.sin(ang) * 0.34 + 0.14 * math.sin(ang * 3.0)
        tilt = math.sin(ang * 2.0 + 0.6) * 0.14
        pose_hen(
            pelvis_off=Vector((0.0, 0.0, 0.004 * breath)),
            pelvis_rot=(0.015 * breath, 0.0, 0.0), chest_rot=(0.018 * breath, 0.0, 0.0),
            neck1_rot=(0.03 * math.sin(ang), 0.0, glance * 0.35), neck2_rot=(-0.02 * math.sin(ang), 0.0, glance * 0.35),
            head_rot=(0.04 * math.sin(ang * 2.0), tilt, glance * 0.55), tail_rot=(0.06 * breath, 0.0, 0.04 * math.sin(ang)),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_elev_rad=0.0,
            foot_l_tgt=rf_l, foot_r_tgt=rf_r,
        )

    bake_action(arm_obj, "idle", 72, eval_hen_idle)

    HEN_WALK_SPEED = 0.40
    HEN_WALK_T = 0.80
    HEN_DUTY = 0.60
    HEN_STANCE_LEN = HEN_WALK_SPEED * HEN_WALK_T * HEN_DUTY

    def eval_hen_walk(u: float):
        ang = 2.0 * math.pi * u
        bob = math.sin(ang * 2.0)
        sway = math.sin(ang)
        hbob = math.sin(ang * 2.0 - 0.55) + 0.22 * math.sin(ang * 4.0)
        fl, _, sw_l = foot_walk_trajectory(u, 0.00, rf_l, HEN_STANCE_LEN, HEN_DUTY, 0.040)
        fr, _, sw_r = foot_walk_trajectory(u, 0.50, rf_r, HEN_STANCE_LEN, HEN_DUTY, 0.040)
        pose_hen(
            pelvis_off=Vector((0.010 * sway, 0.0, 0.009 * bob - 0.008)),
            pelvis_rot=(0.040 * bob, 0.072 * sway, -0.060 * sway),
            chest_rot=(-0.028 * bob, -0.042 * sway, 0.036 * sway),
            neck1_rot=(-0.16 * hbob, 0.0, -0.03 * sway), neck2_rot=(0.12 * hbob, 0.0, -0.02 * sway),
            head_rot=(0.05 * hbob, 0.0, -0.03 * sway), tail_rot=(0.10 * bob, 0.0, 0.09 * sway),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_elev_rad=0.0,
            foot_l_tgt=fl, foot_r_tgt=fr, swing_l=sw_l, swing_r=sw_r,
        )

    bake_action(arm_obj, "walk", 24, eval_hen_walk)

    def eval_hen_peck(u: float):
        p1 = math.exp(-(((u - 0.30) / 0.10) ** 2))
        p2 = math.exp(-(((u - 0.66) / 0.10) ** 2))
        env = smoothstep(0.03, 0.18, u) * (1.0 - smoothstep(0.80, 0.97, u))
        dip = clamp(0.42 * env + 0.68 * max(p1, p2), 0.0, 1.0)
        side_aim = 0.12 * p1 - 0.14 * p2
        pose_hen(
            pelvis_off=Vector((0.0, 0.014 * dip, -0.018 * dip)),
            pelvis_rot=(-0.40 * dip, 0.0, side_aim * 0.4), chest_rot=(-0.22 * dip, 0.0, side_aim * 0.3),
            neck1_rot=(-0.50 * dip, 0.0, side_aim * 0.5), neck2_rot=(-0.44 * dip, 0.0, side_aim * 0.4),
            head_rot=(-0.36 * dip, 0.0, side_aim * 0.3), tail_rot=(0.28 * dip, 0.0, 0.0),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_elev_rad=0.0,
            foot_l_tgt=rf_l, foot_r_tgt=rf_r,
        )

    bake_action(arm_obj, "peck", 48, eval_hen_peck)

    def eval_hen_flap(u: float):
        env = smoothstep(0.05, 0.20, u) * (1.0 - smoothstep(0.78, 0.96, u))
        beat = math.sin(2.0 * math.pi * (u - 0.16) * 3.5) * env
        beat_lag = math.sin(2.0 * math.pi * (u - 0.16) * 3.5 - 0.45) * env
        puff = env * (0.016 + 0.008 * beat)
        spread = env * 1.18
        elev = 0.38 * env + 0.62 * beat
        # Keep wingtip tightly coupled to wing span with gentle fluid feather-tip flex (no narrow wrist pinch!)
        tip_elev = elev + 0.18 * (beat_lag - beat)
        pose_hen(
            pelvis_off=Vector((0.0, 0.0, puff)),
            pelvis_rot=(0.14 * env + 0.04 * beat, 0.0, 0.0), chest_rot=(0.12 * env + 0.04 * beat, 0.0, 0.0),
            neck1_rot=(0.08 * env - 0.04 * beat, 0.0, 0.0), neck2_rot=(0.05 * env, 0.0, 0.0),
            head_rot=(-0.10 * env - 0.04 * beat, 0.0, 0.0), tail_rot=(-0.18 * env - 0.10 * beat, 0.0, 0.0),
            wing_spread_rad=spread, wing_elev_rad=elev, wing_tip_elev_rad=tip_elev,
            foot_l_tgt=rf_l, foot_r_tgt=rf_r,
        )

    bake_action(arm_obj, "flap", 42, eval_hen_flap)
    return arm_obj, obj, HEN_WALK_SPEED


# =============================================================================
# 8. Export Driver & Automated Self-Audit
# =============================================================================

def count_triangles(mesh_obj: bpy.types.Object) -> int:
    mesh_obj.data.calc_loop_triangles()
    return len(mesh_obj.data.loop_triangles)


def export_species(species_name: str, builder_fn, out_dir: str):
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.context.scene.render.fps_base = 1.0

    arm_obj, mesh_obj, walk_speed = builder_fn()
    tris = count_triangles(mesh_obj)
    n_bones = len(arm_obj.data.bones)
    actions = [t.name for t in arm_obj.animation_data.nla_tracks]

    xs = [v.co.x for v in mesh_obj.data.vertices]
    ys = [v.co.y for v in mesh_obj.data.vertices]
    zs = [v.co.z for v in mesh_obj.data.vertices]
    w_m, l_m, h_m = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

    if tris >= MAX_TRIS:
        raise RuntimeError(f"[{species_name}] Triangle budget exceeded: {tris} >= {MAX_TRIS}")

    out_glb = os.path.join(out_dir, f"{species_name}.glb")
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_texcoords=False,
        export_normals=True,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_skins=True,
        export_morph=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_anim_slide_to_zero=True,
        export_optimize_animation_size=False,
        export_cameras=False,
        export_lights=False,
    )

    sz_kb = os.path.getsize(out_glb) / 1024.0
    dt = time.time() - t0
    print(
        f"[farm_animals] {species_name}.glb | tris={tris:,} (<{MAX_TRIS:,}) | bones={n_bones} | "
        f"dims={w_m:.2f}w x {l_m:.2f}l x {h_m:.2f}h m | minZ={min(zs):.4f} | "
        f"walk={walk_speed:.2f} m/s | anims={actions} | {sz_kb:.1f} KB | {dt:.2f}s"
    )
    return tris


def parse_root_dir() -> str:
    if "--" in sys.argv:
        idx = sys.argv.index("--")
        if idx + 1 < len(sys.argv) and sys.argv[idx + 1].strip():
            return os.path.abspath(sys.argv[idx + 1].strip())
    return os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def main():
    root_dir = parse_root_dir()
    out_dir = os.path.join(root_dir, "assets", "creatures", "farm")
    os.makedirs(out_dir, exist_ok=True)
    totals = {}
    for sp, fn in (("goat", build_goat), ("sheep", build_sheep), ("hen", build_hen)):
        totals[sp] = export_species(sp, fn, out_dir)
    print(f"[farm_animals] DONE: {totals}")


if __name__ == "__main__":
    main()
