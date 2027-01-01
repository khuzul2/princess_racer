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


def add_sculpted_feather_or_tuft(
    bm: bmesh.types.BMesh,
    ctrl_pts,
    width_profile,
    thick_profile,
    up_hint: Vector,
    mat_idx: int,
    tag_layer,
    tag_val: int,
    tip_layer=None,
    var_layer=None,
    var_val: float = 0.5,
    n_len: int = 3,
    cup: float = 0.0,
    n_sides: int = 4,
):
    """Build a watertight, quad-capped curved 3D feather paddle or shaggy fur tuft.
    With n_len=3 and n_sides=4, produces 10 quads pre-subsurf (= 80 tris after Subsurf L1)
    with silky Catmull-Clark rounded silhouette and smooth root->tip shading gradient!
    """
    rings = []
    ring_ts = []
    for i in range(n_len):
        t = i / float(n_len - 1)
        p = eval_catmull_rom(ctrl_pts, t)
        dp = eval_catmull_rom(ctrl_pts, min(1.0, t + 0.05)) - eval_catmull_rom(ctrl_pts, max(0.0, t - 0.05))
        if dp.length < 1e-6:
            dp = ctrl_pts[-1] - ctrl_pts[0]
        rt, up, _ = build_frame(dp, up_hint)
        w = width_profile(t)
        th = thick_profile(t)
        ring = []
        if n_sides == 3:
            # Bilaterally symmetric convex dome feather/tuft cross-section (CCW in rt/up):
            # full width 2*w, subtle central feather rachis / fur lock ridge, 60 tris post-subsurf!
            c_off = -cup * math.sin(t * math.pi)
            ring.append(p + rt * w + up * (-0.18 * th + c_off))
            ring.append(p + up * (1.05 * th))
            ring.append(p - rt * w + up * (-0.18 * th + c_off))
        else:
            for j in range(n_sides):
                ang = 2.0 * math.pi * j / float(n_sides)
                ca = math.cos(ang)
                sa = math.sin(ang)
                cup_off = -cup * (ca * ca) * math.sin(t * math.pi)
                ring.append(p + rt * (ca * w) + up * (sa * th + cup_off))
        rings.append(ring)
        ring_ts.append(t)

    v_rings = []
    for ri, r in enumerate(rings):
        vr = []
        t_cur = ring_ts[ri]
        for pt in r:
            v = bm.verts.new(pt)
            if tag_layer is not None:
                v[tag_layer] = tag_val
            if tip_layer is not None:
                v[tip_layer] = t_cur
            if var_layer is not None:
                v[var_layer] = var_val
            vr.append(v)
        v_rings.append(vr)

    faces = []
    for i in range(n_len - 1):
        r0 = v_rings[i]
        r1 = v_rings[i + 1]
        for j in range(n_sides):
            jn = (j + 1) % n_sides
            try:
                f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                f.material_index = mat_idx
                f.smooth = True
                faces.append(f)
            except ValueError:
                pass

    # Clean quad/ngon caps (for n_sides=4, 1 quad each end -> watertight & ultra-low tris!)
    for vr, flip in ((v_rings[0], True), (v_rings[-1], False)):
        seq = list(reversed(vr)) if flip else list(vr)
        try:
            f = bm.faces.new(seq)
            f.material_index = mat_idx
            f.smooth = True
            faces.append(f)
        except ValueError:
            pass
    return v_rings, faces


def ensure_outward_normals_per_shell(bm: bmesh.types.BMesh):
    """Guarantee every closed connected face shell has positive signed volume (outward normals)."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.faces.ensure_lookup_table()
    visited = set()
    flipped_shells = 0
    for f0 in bm.faces:
        if f0.index in visited:
            continue
        stack = [f0]
        island = []
        visited.add(f0.index)
        while stack:
            cur = stack.pop()
            island.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        # Compute signed volume relative to island centroid (robust for off-origin shells)
        c_sum = Vector((0.0, 0.0, 0.0))
        for f in island:
            c_sum += f.calc_center_median()
        c_ref = c_sum / float(max(1, len(island)))
        vol6 = 0.0
        for f in island:
            vs = f.verts
            v0 = vs[0].co - c_ref
            for k in range(1, len(vs) - 1):
                v1 = vs[k].co - c_ref
                v2 = vs[k + 1].co - c_ref
                vol6 += v0.dot(v1.cross(v2))
        if vol6 < -1e-9:
            bmesh.ops.reverse_faces(bm, faces=island)
            flipped_shells += 1
    return flipped_shells


def create_mesh_object_from_bmesh(name: str, bm: bmesh.types.BMesh, materials, subsurf_levels: int = 1,
                                  tag_layer=None, tag_group_names: dict = None,
                                  float_layers: dict = None):
    """Convert BMesh -> Blender Object, preserving exact pre-subsurf part tags and
    optional continuous float attributes via temporary vertex groups (which Catmull-Clark
    Subsurf interpolates cleanly!) so wings, limbs, ears, feathers & tufts stay crisp!
    """
    ensure_outward_normals_per_shell(bm)
    pre_tags = None
    pre_floats = {}
    if (tag_layer is not None and tag_group_names) or float_layers:
        bm.verts.ensure_lookup_table()
    if tag_layer is not None and tag_group_names:
        pre_tags = [v[tag_layer] for v in bm.verts]
    if float_layers:
        for fname, flayer in float_layers.items():
            pre_floats[fname] = [float(v[flayer]) for v in bm.verts]

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for m in materials:
        obj.data.materials.append(m)

    if pre_tags is not None and tag_group_names:
        marker_vgs = {tid: obj.vertex_groups.new(name=f"__tag_{tname}") for tid, tname in tag_group_names.items()}
        for vi, tid in enumerate(pre_tags):
            if tid in marker_vgs:
                marker_vgs[tid].add([vi], 1.0, "REPLACE")

    for fname, vals in pre_floats.items():
        fvg = obj.vertex_groups.new(name=f"__fv_{fname}")
        for vi, fv in enumerate(vals):
            w_clamped = clamp(fv, 0.0, 1.0)
            if w_clamped > 1e-5:
                fvg.add([vi], w_clamped, "REPLACE")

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


def extract_and_clear_float_groups(obj: bpy.types.Object):
    """Read interpolated post-subsurf float attributes from __fv_* vertex groups, then remove temp groups."""
    f_groups = [vg for vg in obj.vertex_groups if vg.name.startswith("__fv_")]
    idx_to_name = {vg.index: vg.name[5:] for vg in f_groups}
    n_verts = len(obj.data.vertices)
    out = {name: [0.0] * n_verts for name in idx_to_name.values()}
    for vi, v in enumerate(obj.data.vertices):
        for g in v.groups:
            if g.group in idx_to_name:
                out[idx_to_name[g.group]][vi] = g.weight
    for vg in f_groups:
        obj.vertex_groups.remove(vg)
    return out


def clamp_feet_to_ground(obj: bpy.types.Object, z_eps: float = 0.002):
    min_z = min(v.co.z for v in obj.data.vertices)
    if abs(min_z) > 1e-5:
        for v in obj.data.vertices:
            v.co.z -= min_z
    for v in obj.data.vertices:
        if v.co.z < z_eps:
            v.co.z = 0.0
    obj.data.update()


def paint_vertex_colors(obj: bpy.types.Object, color_fn, pass_index: bool = False):
    mesh = obj.data
    if "Color" in mesh.color_attributes:
        mesh.color_attributes.remove(mesh.color_attributes["Color"])
    ca = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    verts = mesh.vertices
    mats = [m.name for m in mesh.materials]
    for poly in mesh.polygons:
        mname = mats[poly.material_index] if poly.material_index < len(mats) else ""
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            v = verts[vi]
            ca.data[li].color = color_fn(v.co, v.normal, mname, vi) if pass_index else color_fn(v.co, v.normal, mname)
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


def set_bone_world_matrix_rot(arm_obj, bone_name: str, loc_world_offset: Vector, w_rot_4x4: Matrix, world_mats: dict):
    """Apply an explicit world-space rotation matrix around the bone's head (no Euler gimbal twist!)."""
    bone = arm_obj.data.bones[bone_name]
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "QUATERNION"

    parent_world = world_mats[bone.parent.name] if bone.parent else Matrix.Identity(4)
    rest_local = (bone.parent.matrix_local.inverted() @ bone.matrix_local) if bone.parent else bone.matrix_local.copy()
    rest_world = parent_world @ rest_local

    head_pos = rest_world.to_translation() + loc_world_offset
    des_world = Matrix.Translation(head_pos) @ w_rot_4x4 @ rest_world.to_3x3().to_4x4()

    pose_mat = rest_world.inverted() @ des_world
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
    w_rot = Euler(world_euler_xyz, "XYZ").to_matrix().to_4x4()
    set_bone_world_matrix_rot(arm_obj, bone_name, loc_world_offset, w_rot, world_mats)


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
# 5. SPECIES A — COTTAGE GOAT (goat.glb) — Round 2 Overhaul (v5)
# =============================================================================

def build_goat():
    mats = [
        make_material("mat_coat_primary",   (1.0, 1.0, 1.0, 1.0), roughness=0.90),  # 0 body/head/legs (patches + face/leg markings)
        make_material("mat_coat_secondary", (1.0, 1.0, 1.0, 1.0), roughness=0.92),  # 1 tufted mane/chest/rump/beard/tail/outer-ears
        make_material("mat_horn_hoof",      (1.0, 1.0, 1.0, 1.0), roughness=0.58),  # 2 ribbed horns & cloven hooves
        make_material("mat_skin_nose",      (1.0, 1.0, 1.0, 1.0), roughness=0.76),  # 3 soft muzzle & inner ears
        make_material("mat_eye",            (1.0, 1.0, 1.0, 1.0), roughness=0.12),  # 4 golden-amber anime goat eyes
    ]

    bm = bmesh.new()
    tag_l = bm.verts.layers.int.new("part_tag")
    tip_l = bm.verts.layers.float.new("fv_tip")
    var_l = bm.verts.layers.float.new("fv_var")
    tag_names = {
        0: "body", 1: "neck", 2: "head", 3: "tail",
        4: "fl", 5: "fr", 6: "hl", 7: "hr",
        8: "ear_l", 9: "ear_r", 10: "horn", 11: "beard", 12: "eye",
        13: "mane_1", 14: "mane_2", 15: "mane_3",
        16: "chest_tuft", 17: "rump_l", 18: "rump_r",
    }

    # --- 1. Sturdy Torso (Distinct Chest/Withers, Full Cozy Belly, Broad Muscular Haunches)
    #        -> Thicker Sturdy Neck -> Friendly Expressive Goat Head ---
    M = 16
    # (cy, cz, rx, rz, pitch, top_pinch, bot_flat, side_bulge, tag)
    profile = [
        (-0.365, 0.545, 0.082, 0.084, -0.34, 0.05, 0.00, 0.02, 0),  # 0 sloped rump tip
        (-0.305, 0.558, 0.148, 0.146, -0.10, 0.06, 0.02, 0.06, 0),  # 1 croup back (rounded goat rump)
        (-0.210, 0.554, 0.174, 0.174,  0.02, 0.07, 0.03, 0.08, 0),  # 2 broad muscular haunches / hip center
        (-0.105, 0.534, 0.168, 0.180,  0.04, 0.09, 0.02, 0.06, 0),  # 3 flank / slight topline dip
        ( 0.005, 0.518, 0.178, 0.194,  0.01, 0.09, 0.02, 0.07, 0),  # 4 full cozy rounded belly / barrel
        ( 0.110, 0.526, 0.174, 0.194, -0.03, 0.08, 0.03, 0.06, 0),  # 5 deep ribcage front
        ( 0.208, 0.544, 0.166, 0.190, -0.09, 0.07, 0.04, 0.05, 0),  # 6 strong shoulders / withers / deep brisket
        ( 0.285, 0.568, 0.148, 0.172, -0.25, 0.06, 0.05, 0.03, 0),  # 7 sturdy protruding chest brisket
        # Thicker, sturdier, muscular 3-bone neck (never looks thin or pinched!)
        ( 0.332, 0.625, 0.120, 0.142, -0.56, 0.06, 0.00, 0.04, 1),  # 8 neck lower (broad muscular base)
        ( 0.378, 0.692, 0.108, 0.126, -0.64, 0.05, 0.00, 0.04, 1),  # 9 neck mid
        ( 0.418, 0.758, 0.098, 0.112, -0.46, 0.04, 0.00, 0.04, 1),  # 10 neck upper
        # Charming, sturdy, full-cheeked anime-film goat head
        ( 0.438, 0.802, 0.094, 0.095, -0.14, 0.03, 0.00, 0.06, 2),  # 11 skull occiput / ear root
        ( 0.480, 0.804, 0.098, 0.095,  0.14, 0.03, 0.02, 0.07, 2),  # 12 broad forehead / brow / eye sockets
        ( 0.525, 0.778, 0.084, 0.084,  0.26, 0.04, 0.04, 0.08, 2),  # 13 plump cheeks & sturdy jaw
        ( 0.566, 0.748, 0.066, 0.070,  0.28, 0.04, 0.06, 0.05, 2),  # 14 mid muzzle (slightly convex bridge)
        ( 0.598, 0.728, 0.052, 0.054,  0.24, 0.02, 0.10, 0.04, 2),  # 15 cozy blunt muzzle
        ( 0.614, 0.722, 0.030, 0.032,  0.20, 0.00, 0.08, 0.02, 2),  # 16 soft nose pad
    ]

    body_rings, ring_tags = [], []
    for idx, (cy, cz, rx, rz, pitch, tp, bf, sb, tg) in enumerate(profile):
        up_r = Vector((0.0, -math.sin(pitch), math.cos(pitch))).normalized()
        pts = make_ellipse_ring(Vector((0.0, cy, cz)), Vector((1, 0, 0)), up_r, rx, rz, M, top_pinch=tp, bot_flat=bf, side_bulge=sb)
        if idx == 2:
            # Sculpt fuller haunch/hip muscle width & gentle croup crest
            for j in range(M):
                if j in (3, 4, 5, 11, 12, 13):
                    pts[j].x *= 1.06
        elif idx == 4:
            # Full cozy rounded belly dip ventrally, subtle saddle hollow dorsally
            for j in range(M):
                if j == 0:
                    pts[j].z -= 0.012
                elif j in (7, 8, 9):
                    pts[j].z -= 0.016
        elif idx == 6:
            # Subtle prominent withers ridge + deep chest brisket
            for j in range(M):
                if j in (0, 1, 15):
                    pts[j].z += 0.014
                elif j in (7, 8, 9):
                    pts[j].z -= 0.012
        elif idx == 12:
            # Sculpt subtle orbital recesses + expressive brow ridge
            for j in range(M):
                if j in (2, 3, 13, 14):
                    pts[j].x *= 0.88
                    pts[j].y -= 0.007
                elif j in (1, 15):
                    pts[j].z += 0.012
        elif idx == 13:
            for j in range(M):
                if j in (4, 5, 11, 12):
                    pts[j].x *= 1.08
        elif idx == 14:
            # Gentle convex goat nose bridge
            pts[0].z += 0.007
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
            v[tip_l] = 0.5
            v[var_l] = 0.5

    # --- 2. Thicker, Sturdier Jointed Legs with Distinct Knees, Hocks, Fetlocks & Cloven Hooves ---
    def make_quad_leg_rings(waypoints, radii_xz, k=8):
        rings_out = []
        for pt, (rx, ry, front_bulge, back_bulge) in zip(waypoints, radii_xz):
            ring = []
            for j in range(k):
                ang = 2.0 * math.pi * j / float(k)
                ca = math.cos(ang)
                sa = math.sin(ang)
                dy = sa * ry
                if sa > 0.0:
                    dy += front_bulge * (sa ** 1.5)
                else:
                    dy -= back_bulge * ((-sa) ** 1.5)
                ring.append(Vector((pt[0] + ca * rx, pt[1] + dy, pt[2])))
            rings_out.append(ring)
        return rings_out

    for side, j_s, f_tag, h_tag in ((1.0, 5, 5, 7), (-1.0, 9, 4, 6)):
        # Foreleg: muscular shoulder -> distinct elbow sweep -> forearm -> prominent carpal knee -> sturdy cannon -> fetlock -> pastern -> sturdy cloven hoof
        fl_pts = [
            (0.130 * side, 0.205, 0.430),  # 0 upper shoulder
            (0.118 * side, 0.174, 0.352),  # 1 elbow back
            (0.105 * side, 0.198, 0.278),  # 2 forearm taper above knee
            (0.100 * side, 0.220, 0.222),  # 3 CARPAL KNEE JOINT (forward knob!)
            (0.096 * side, 0.204, 0.184),  # 4 just below knee (crisp step)
            (0.094 * side, 0.200, 0.132),  # 5 sturdy cannon
            (0.094 * side, 0.188, 0.078),  # 6 FETLOCK JOINT (rear bulb!)
            (0.094 * side, 0.208, 0.046),  # 7 angled pastern
            (0.094 * side, 0.222, 0.022),  # 8 hoof coronet
            (0.094 * side, 0.226, 0.000),  # 9 cloven hoof sole
        ]
        # (rx, ry, front_bulge, back_bulge)
        fl_rad = [
            (0.068, 0.080, 0.006, 0.008),
            (0.054, 0.064, 0.002, 0.012),
            (0.038, 0.042, 0.002, 0.003),
            (0.042, 0.046, 0.013, 0.003),  # pronounced forward carpal knee
            (0.032, 0.035, 0.000, 0.002),
            (0.030, 0.034, 0.000, 0.002),  # sturdy cannon
            (0.034, 0.038, 0.002, 0.012),  # prominent rear fetlock
            (0.028, 0.031, 0.002, 0.002),
            (0.035, 0.040, 0.004, 0.002),
            (0.037, 0.044, 0.006, 0.002),
        ]
        vr_fl, _ = bridge_limb_from_patch(
            bm, v_rings, i_start=5, i_count=2, j_start=j_s, j_count=2,
            limb_rings=make_quad_leg_rings(fl_pts, fl_rad, 8), mat_idx=0, cap_end=True, tag_layer=tag_l, tag_val=f_tag,
        )
        add_cloven_hoof_shaping(vr_fl, 0.094 * side, 0.224, 0.038, 2, bm)

        # Hindleg: broad haunch -> forward stifle -> muscular gaskin -> sharp angular point of hock -> sturdy cannon -> fetlock -> pastern -> sturdy cloven hoof
        hl_pts = [
            (0.136 * side, -0.210, 0.440),  # 0 broad haunch/thigh
            (0.126 * side, -0.172, 0.370),  # 1 forward stifle
            (0.114 * side, -0.246, 0.304),  # 2 muscular gaskin
            (0.106 * side, -0.326, 0.244),  # 3 SHARP POINT OF HOCK!
            (0.102 * side, -0.304, 0.194),  # 4 clean below-hock taper
            (0.100 * side, -0.296, 0.134),  # 5 sturdy hind cannon
            (0.100 * side, -0.304, 0.078),  # 6 FETLOCK JOINT (rear bulb!)
            (0.100 * side, -0.280, 0.046),  # 7 angled pastern
            (0.100 * side, -0.266, 0.022),  # 8 hoof coronet
            (0.100 * side, -0.262, 0.000),  # 9 cloven hoof sole
        ]
        hl_rad = [
            (0.078, 0.094, 0.010, 0.012),
            (0.064, 0.078, 0.012, 0.006),
            (0.046, 0.056, 0.004, 0.008),
            (0.039, 0.046, 0.002, 0.018),  # crisp backward-pointing hock!
            (0.032, 0.036, 0.000, 0.004),
            (0.031, 0.035, 0.000, 0.003),  # sturdy hind cannon
            (0.034, 0.038, 0.002, 0.011),  # prominent rear fetlock
            (0.028, 0.031, 0.002, 0.002),
            (0.035, 0.040, 0.004, 0.002),
            (0.037, 0.044, 0.006, 0.002),
        ]
        vr_hl, _ = bridge_limb_from_patch(
            bm, v_rings, i_start=1, i_count=2, j_start=j_s, j_count=2,
            limb_rings=make_quad_leg_rings(hl_pts, hl_rad, 8), mat_idx=0, cap_end=True, tag_layer=tag_l, tag_val=h_tag,
        )
        add_cloven_hoof_shaping(vr_hl, 0.100 * side, -0.264, 0.038, 2, bm)

        # Rooted delicate fetlock feathering tufts tucked flush into rear ankle bulbs (ZERO gap!)
        add_sculpted_feather_or_tuft(
            bm,
            [Vector((0.094 * side, 0.194, 0.104)), Vector((0.094 * side, 0.168, 0.074)), Vector((0.094 * side, 0.172, 0.048))],
            lambda t: 0.017 * (1.0 - 0.72 * (t ** 1.3)),
            lambda t: 0.012 * (1.0 - 0.70 * t),
            Vector((0.0, -1.0, 0.0)), mat_idx=1, tag_layer=tag_l, tag_val=f_tag, tip_layer=tip_l, var_layer=var_l, var_val=0.35, n_len=3, n_sides=3,
        )
        add_sculpted_feather_or_tuft(
            bm,
            [Vector((0.100 * side, -0.300, 0.104)), Vector((0.100 * side, -0.326, 0.074)), Vector((0.100 * side, -0.322, 0.048))],
            lambda t: 0.017 * (1.0 - 0.72 * (t ** 1.3)),
            lambda t: 0.012 * (1.0 - 0.70 * t),
            Vector((0.0, -1.0, 0.0)), mat_idx=1, tag_layer=tag_l, tag_val=h_tag, tip_layer=tip_l, var_layer=var_l, var_val=0.40, n_len=3, n_sides=3,
        )

    # --- 3. COHESIVE, SCULPTED, DEEPLY-ROOTED Tufted Coat Silhouette (ZERO pasted-on ovals or floating spikes!) ---
    # Helper to build a continuous undulating shaggy fur ridge embedded deep inside the body contour!
    def add_shaggy_fur_ridge(ctrl_pts, up_dir_fn, n_rings: int, w_base_fn, h_crest_fn, embed_depth: float,
                             mat_idx: int, tag_val: int, n_waves: float = 5.5, wave_amp: float = 0.36):
        r_list = []
        for i in range(n_rings):
            t = i / float(n_rings - 1)
            base_p = eval_catmull_rom(ctrl_pts, t)
            dp = eval_catmull_rom(ctrl_pts, min(1.0, t + 0.04)) - eval_catmull_rom(ctrl_pts, max(0.0, t - 0.04))
            uh = up_dir_fn(t)
            rt, up, _ = build_frame(dp, uh)
            if up.dot(uh) < 0.0:
                up = -up
                rt = -rt
            env = math.sin(t * math.pi) ** 0.42
            w_wave = (1.0 - wave_amp) + wave_amp * (0.5 + 0.5 * math.sin(t * math.pi * n_waves))
            h_c = (0.010 + h_crest_fn(t) * env) * w_wave
            w_b = 0.014 + w_base_fn(t) * env
            p_mid = base_p + up * (h_c * 0.34 - embed_depth)
            # 4-sided diamond ridge -> Catmull-Clark subdivides into silky plush 8-sided fur ridge at 42% lower tri cost!
            ring = [
                p_mid + rt * w_b - up * (h_c * 0.20),
                p_mid + up * (h_c * 0.88),
                p_mid - rt * w_b - up * (h_c * 0.20),
                p_mid - up * (h_c * 0.62),
            ]
            r_list.append(ring)
        v_r = []
        for ri, r in enumerate(r_list):
            vr = []
            for j, pt in enumerate(r):
                v = bm.verts.new(pt)
                v[tag_l] = tag_val
                v[tip_l] = 0.94 if j == 1 else (0.48 if j in (0, 2) else 0.08)
                v[var_l] = ((ri * 31 + tag_val * 17) % 100) / 100.0
                vr.append(v)
            v_r.append(vr)
        for ri in range(n_rings - 1):
            r0, r1 = v_r[ri], v_r[ri + 1]
            for j in range(4):
                jn = (j + 1) % 4
                try:
                    f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
                    f.material_index = mat_idx
                    f.smooth = True
                except ValueError:
                    pass
        for vr, flip in ((v_r[0], True), (v_r[-1], False)):
            try:
                f = bm.faces.new(list(reversed(vr)) if flip else list(vr))
                f.material_index = mat_idx
                f.smooth = True
            except ValueError:
                pass
        return v_r

    # 3a. Plush Undulating Shaggy Neck Mane Ridge (runs seamlessly along poll -> neck crest -> withers!)
    mane_ctrl = [
        Vector((0.0, 0.432, 0.858)),
        Vector((0.0, 0.388, 0.818)),
        Vector((0.0, 0.342, 0.770)),
        Vector((0.0, 0.292, 0.728)),
        Vector((0.0, 0.232, 0.715)),
        Vector((0.0, 0.155, 0.706)),
        Vector((0.0, 0.088, 0.688)),
    ]
    add_shaggy_fur_ridge(
        mane_ctrl, lambda t: Vector((0.0, -0.35, 0.94)).normalized(),
        n_rings=13, w_base_fn=lambda t: 0.036, h_crest_fn=lambda t: 0.054,
        embed_depth=0.016, mat_idx=1, tag_val=1, n_waves=7.5, wave_amp=0.42,
    )
    # Soft side-drape neck scruff locks tucked cleanly behind ears along upper neck sides
    for side_m in (1.0, -1.0):
        for k_m, (y0, z0, y1, z1, y2, z2, wm, vs) in enumerate((
            (0.360, 0.775, 0.320, 0.725, 0.280, 0.678, 0.028, 0.35),
            (0.310, 0.720, 0.265, 0.672, 0.222, 0.625, 0.032, 0.65),
        )):
            x_r = (0.048 + 0.014 * k_m) * side_m
            add_sculpted_feather_or_tuft(
                bm,
                [Vector((x_r, y0, z0)), Vector((x_r * 1.48, y1, z1)), Vector((x_r * 1.56, y2, z2))],
                lambda t, w=wm: w * (0.78 + 0.28 * math.sin(t * math.pi * 0.85)) * (1.0 - 0.72 * (t ** 1.5)),
                lambda t: 0.016 * (1.0 - 0.68 * t),
                Vector((side_m, -0.15, 0.35)).normalized(),
                mat_idx=1, tag_layer=tag_l, tag_val=1, tip_layer=tip_l, var_layer=var_l, var_val=vs, n_len=3, n_sides=3,
            )

    # 3b. Sculpted Shaggy Chest / Brisket Fringe Tufts (roots buried 2cm INSIDE chest — ZERO daylight gap in walk/graze!)
    chest_fringe_specs = [
        # (x0, y0, z0, x1, y1, z1, x2, y2, z2, w, th, mi, vs)
        ( 0.000, 0.296, 0.562,  0.000, 0.332, 0.496,  0.000, 0.314, 0.432, 0.036, 0.018, 0, 0.45),
        ( 0.044, 0.282, 0.544,  0.054, 0.316, 0.480,  0.048, 0.298, 0.418, 0.032, 0.016, 0, 0.35),
        (-0.044, 0.282, 0.544, -0.054, 0.316, 0.480, -0.048, 0.298, 0.418, 0.032, 0.016, 0, 0.62),
        ( 0.000, 0.268, 0.465,  0.000, 0.304, 0.402,  0.000, 0.274, 0.348, 0.042, 0.020, 0, 0.52),
        ( 0.052, 0.254, 0.450,  0.060, 0.284, 0.392,  0.052, 0.258, 0.348, 0.034, 0.016, 1, 0.70),
        (-0.052, 0.254, 0.450, -0.060, 0.284, 0.392, -0.052, 0.258, 0.348, 0.034, 0.016, 1, 0.30),
    ]
    for x0, y0, z0, x1, y1, z1, x2, y2, z2, wc, thc, mic, vs in chest_fringe_specs:
        add_sculpted_feather_or_tuft(
            bm,
            [Vector((x0, y0, z0)), Vector((x1, y1, z1)), Vector((x2, y2, z2))],
            lambda t, w=wc: w * (0.78 + 0.30 * math.sin(t * math.pi * 0.80)) * (1.0 - 0.76 * (t ** 1.5)),
            lambda t, th=thc: th * (1.0 - 0.70 * t),
            Vector((x0 * 4.5, 1.0, -0.15)).normalized(),
            mat_idx=mic, tag_layer=tag_l, tag_val=0, tip_layer=tip_l, var_layer=var_l, var_val=vs, n_len=3, n_sides=3,
        )

    # 3c. Sculpted Shaggy Rump / Haunch "Breeches" Fringe (roots buried 2cm inside haunch — ZERO gap in walk/graze!)
    for side, rtag in ((1.0, 18), (-1.0, 17)):
        breech_fringe = [
            (0.086 * side, -0.295, 0.562, 0.098 * side, -0.344, 0.494, 0.092 * side, -0.342, 0.422, 0.036, 0.018, 0, 0.38),
            (0.126 * side, -0.264, 0.522, 0.142 * side, -0.312, 0.452, 0.132 * side, -0.314, 0.382, 0.036, 0.018, 0, 0.58),
            (0.114 * side, -0.278, 0.450, 0.124 * side, -0.326, 0.384, 0.112 * side, -0.330, 0.324, 0.032, 0.016, 1, 0.70),
        ]
        for x0, y0, z0, x1, y1, z1, x2, y2, z2, wr, thr, mir, vs in breech_fringe:
            add_sculpted_feather_or_tuft(
                bm,
                [Vector((x0, y0, z0)), Vector((x1, y1, z1)), Vector((x2, y2, z2))],
                lambda t, w=wr: w * (0.76 + 0.30 * math.sin(t * math.pi * 0.80)) * (1.0 - 0.76 * (t ** 1.5)),
                lambda t, th=thr: th * (1.0 - 0.70 * t),
                Vector((0.45 * side, -0.88, -0.10)).normalized(),
                mat_idx=mir, tag_layer=tag_l, tag_val=rtag, tip_layer=tip_l, var_layer=var_l, var_val=vs, n_len=3, n_sides=3,
            )

    # --- 4. Jaunty Plush Tufted Upright Short Goat Tail (~12 cm tall, cohesive furry brush!) ---
    tail_core = [
        (Vector((0.0, -0.334, 0.602)), 0.040, 0.036),
        (Vector((0.0, -0.364, 0.642)), 0.038, 0.034),
        (Vector((0.0, -0.382, 0.688)), 0.030, 0.026),
        (Vector((0.0, -0.386, 0.722)), 0.014, 0.014),
    ]
    t_rings = []
    for i, (pt, rx, rz) in enumerate(tail_core):
        nxt, prv = tail_core[min(len(tail_core) - 1, i + 1)][0], tail_core[max(0, i - 1)][0]
        rt, up, _ = build_frame(nxt - prv, Vector((0.0, 0.0, 1.0)))
        t_rings.append(make_ellipse_ring(pt, rt, up, rx, rz, 6))
    v_tail_c, _ = add_lofted_tube(bm, t_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=3, simple_caps=True)
    for ri, vr in enumerate(v_tail_c):
        for v in vr:
            v[tip_l] = ri / float(max(1, len(v_tail_c) - 1))
            v[var_l] = 0.50
    tail_tufts = [
        ( 0.000, -0.360, 0.650, -0.388, 0.706, -0.388, 0.742, 0.034, 0.022, 0.34),
        ( 0.015, -0.352, 0.626, -0.382, 0.678, -0.390, 0.716, 0.028, 0.018, 0.62),
        (-0.015, -0.352, 0.626, -0.382, 0.678, -0.390, 0.716, 0.028, 0.018, 0.46),
    ]
    for tx, y0, z0, y1, z1, y2, z2, wt, tht, vs in tail_tufts:
        add_sculpted_feather_or_tuft(
            bm,
            [Vector((tx, y0, z0)), Vector((tx * 1.05, y1, z1)), Vector((tx * 0.70, y2, z2))],
            lambda t, w=wt: w * (0.84 + 0.22 * math.sin(t * math.pi)) * (1.0 - 0.72 * (t ** 1.5)),
            lambda t, th=tht: th * (1.0 - 0.70 * t),
            Vector((0.0, -1.0, 0.2)).normalized(),
            mat_idx=1, tag_layer=tag_l, tag_val=3, tip_layer=tip_l, var_layer=var_l, var_val=vs, n_len=3, n_sides=3,
        )

    # --- 5. Sturdy Curved Ribbed Scimitar Goat Horns + Plush Fluffy Crown Forelock ---
    for side in (1.0, -1.0):
        horn_ctrl = [
            Vector((0.038 * side, 0.465, 0.858)),
            Vector((0.058 * side, 0.418, 0.924)),
            Vector((0.084 * side, 0.348, 0.972)),
            Vector((0.106 * side, 0.272, 0.980)),
        ]
        h_rings = []
        for i in range(9):
            t = i / 8.0
            p = eval_catmull_rom(horn_ctrl, t)
            dp = eval_catmull_rom(horn_ctrl, min(1.0, t + 0.04)) - eval_catmull_rom(horn_ctrl, max(0.0, t - 0.04))
            rt, up, _ = build_frame(dp, Vector((0.0, 0.0, 1.0)))
            ridge = 1.0 + 0.11 * math.sin(t * 28.0) * (1.0 - t)
            rx = (0.022 * (1.0 - 0.76 * (t ** 1.15))) * ridge
            rz = (0.028 * (1.0 - 0.76 * (t ** 1.15))) * ridge
            h_rings.append(make_ellipse_ring(p, rt, up, max(0.004, rx), max(0.0045, rz), 6))
        add_lofted_tube(bm, h_rings, mat_idx=2, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=10, simple_caps=True)

    # One cozy plush fluffy forehead forelock cushion nestled smoothly between the horns!
    forelock_pts = [
        (Vector((0.0, 0.440, 0.862)), 0.046, 0.026),
        (Vector((0.0, 0.478, 0.880)), 0.052, 0.032),
        (Vector((0.0, 0.514, 0.866)), 0.038, 0.022),
        (Vector((0.0, 0.538, 0.844)), 0.014, 0.010),
    ]
    flk_rings = [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz, 6) for p, rx, rz in forelock_pts]
    v_flk, _ = add_lofted_tube(bm, flk_rings, mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=11, simple_caps=True)
    for ri, vr in enumerate(v_flk):
        for v in vr:
            v[tip_l] = 0.25 + 0.70 * (ri / float(len(v_flk) - 1))
            v[var_l] = 0.52

    # --- 6. Cupped Expressive Goat Ears (swept cleanly back-outward so side profile keeps cheek crisp!) ---
    for side, etag in ((1.0, 9), (-1.0, 8)):
        add_sculpted_ear(
            bm,
            root_pos=Vector((0.078 * side, 0.446, 0.816)),
            tip_pos=Vector((0.205 * side, 0.466, 0.786)),
            side=side, width_max=0.040, thickness=0.013, cup_depth=0.012,
            mat_outer_idx=1, mat_inner_idx=3, tag_layer=tag_l, tag_val=etag,
            droop_z=-0.018, forward_curve=0.016,
        )

    # --- 7. Lush Cohesive Fluffy Goat Chin Beard (one plump iconic goatee, ZERO separated tusks!) ---
    beard_core = [
        (Vector((0.0, 0.556, 0.742)), 0.034, 0.032),
        (Vector((0.0, 0.560, 0.700)), 0.030, 0.028),
        (Vector((0.0, 0.555, 0.654)), 0.022, 0.021),
        (Vector((0.0, 0.546, 0.614)), 0.008, 0.008),
    ]
    v_bc, _ = add_lofted_tube(
        bm, [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), rx, ry, 6) for p, rx, ry in beard_core],
        mat_idx=1, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=11, simple_caps=True,
    )
    for ri, vr in enumerate(v_bc):
        for v in vr:
            v[tip_l] = 0.15 + 0.85 * (ri / float(len(v_bc) - 1))
            v[var_l] = 0.48
    for side_b, vs_b in ((1.0, 0.36), (-1.0, 0.64)):
        add_sculpted_feather_or_tuft(
            bm,
            [Vector((0.012 * side_b, 0.546, 0.742)), Vector((0.014 * side_b, 0.548, 0.692)), Vector((0.006 * side_b, 0.538, 0.642))],
            lambda t: 0.024 * (0.85 + 0.20 * math.sin(t * math.pi)) * (1.0 - 0.76 * (t ** 1.4)),
            lambda t: 0.018 * (1.0 - 0.72 * t),
            Vector((0.35 * side_b, 0.94, 0.0)).normalized(),
            mat_idx=1, tag_layer=tag_l, tag_val=11, tip_layer=tip_l, var_layer=var_l, var_val=vs_b, n_len=3, n_sides=3,
        )

    # --- 8. Expressive Warm Golden-Amber Anime Goat Eyes ---
    eye_specs = []
    add_sculpted_eye_pair(
        bm,
        center_r=Vector((0.072, 0.502, 0.800)),
        radius=0.0224,
        gaze_dir_r=Vector((0.76, 0.64, 0.05)),
        mat_eye_idx=4, mat_lid_idx=0, tag_layer=tag_l, tag_val=12,
        eye_specs_out=eye_specs,
        iris_col=hex_lin("#E4A836"), pupil_col=hex_lin("#1A1412"), sclera_col=hex_lin("#F6F1E6"),
        horizontal_pupil=True,
    )

    # --- 9. Clean Material Regions (NO hard horizontal sock-ring on legs! Markings are smooth painterly vertex colors!) ---
    for f in bm.faces:
        if f.material_index != 0:
            continue
        fc = f.calc_center_median()
        if fc.y > 0.602 and fc.z < 0.746:
            f.material_index = 3

    obj = create_mesh_object_from_bmesh(
        "GoatMesh", bm, mats, subsurf_levels=1,
        tag_layer=tag_l, tag_group_names=tag_names,
        float_layers={"tip": tip_l, "var": var_l},
    )
    vert_tags = extract_and_clear_tag_groups(obj)
    fv_data = extract_and_clear_float_groups(obj)
    fv_tip = fv_data.get("tip", [0.5] * len(obj.data.vertices))
    fv_var = fv_data.get("var", [0.5] * len(obj.data.vertices))

    # Subtle directional shaggy fur-coat relief on torso/chest/haunches (breaks smooth CG silhouette naturally!)
    gmesh = obj.data
    coat_v = set()
    bare_v = set()
    for poly in gmesh.polygons:
        tset = coat_v if poly.material_index == 0 else bare_v
        for vi in poly.vertices:
            tset.add(vi)
    for vi in (coat_v - bare_v):
        v = gmesh.vertices[vi]
        p = v.co
        if p.y < 0.42 and p.z > 0.30:
            relief_env = smoothstep(0.30, 0.40, p.z) * smoothstep(0.42, 0.32, p.y)
            # Stronger shaggy directional fur-tuft relief on chest brisket (y>0.20) & rear haunches (y<-0.18)!
            chest_haunch_boost = 1.0 + 1.35 * max(smoothstep(0.18, 0.30, p.y), smoothstep(-0.16, -0.28, p.y))
            fur_grain = fbm3(p.x * 12.5, p.y * 9.0, p.z * 14.5, seed=2.9)
            v.co = p + v.normal * (fur_grain * 0.0068 * relief_env * chest_haunch_boost)
    gmesh.update()
    clamp_feet_to_ground(obj)

    # --- 10. Rich Painterly Coat Colour Patches + Darker Face & Leg Markings ---
    def goat_vcol(co: Vector, nrm: Vector, mname: str, vi: int):
        n1 = fbm3(co.x * 4.5, co.y * 4.5, co.z * 4.5, seed=1.7) * 0.5 + 0.5
        n2 = fbm3(co.x * 10.0, co.y * 10.0, co.z * 10.0, seed=4.2) * 0.5 + 0.5
        nw = fbm3(co.x * 5.8, co.y * 5.2, co.z * 5.8, seed=7.3)
        if mname == "mat_eye":
            return eval_analytical_eye_color(co, eye_specs)
        elif mname == "mat_horn_hoof":
            if co.z < 0.12:
                t_h = smoothstep(0.0, 0.044, co.z)
                return lerp_col(hex_lin("#221C18"), hex_lin("#4C4138"), t_h * (0.75 + 0.25 * n1))
            else:
                t_tip = smoothstep(0.86, 0.985, co.z)
                ridge = 0.5 + 0.5 * math.sin(co.y * 125.0 + co.z * 88.0)
                base_h = lerp_col(hex_lin("#C8B498"), hex_lin("#5E4E42"), t_tip)
                return mul_col(base_h, 0.88 + 0.16 * ridge)
        elif mname == "mat_skin_nose":
            if co.y > 0.55:
                base_n = lerp_col(hex_lin("#9A7872"), hex_lin("#7E5E58"), 0.45 * n1)
                nostril = math.exp(-(((abs(co.x) - 0.017) / 0.008) ** 2 + ((co.z - 0.734) / 0.007) ** 2))
                mouth = math.exp(-(((co.z - 0.703) / 0.006) ** 2)) * smoothstep(0.034, 0.005, abs(co.x))
                return lerp_col(base_n, hex_lin("#3A2A26"), clamp(nostril * 0.78 + mouth * 0.65, 0.0, 0.90))
            else:
                return lerp_col(hex_lin("#D8AAA0"), hex_lin("#C48A80"), 0.4 * n1)
        elif mname == "mat_coat_secondary":
            # Sculpted cohesive shaggy tufts (mane, chest bib, rump breeches, beard, crown, upright tail, outer ears):
            t_tip = fv_tip[vi]
            t_var = fv_var[vi]
            root_ao = 0.74 + 0.26 * smoothstep(0.0, 0.52, t_tip)
            up_w = smoothstep(-0.35, 0.85, nrm.z)
            # Subtle darker dorsal crest along upper mane & tail tip for iconic goat character!
            dorsal_crest = smoothstep(0.055, 0.012, abs(co.x)) * (smoothstep(0.68, 0.84, co.z) * smoothstep(0.45, 0.20, co.y) + smoothstep(-0.34, -0.39, co.y))
            c = lerp_col((0.76, 0.72, 0.69, 1.0), (1.00, 0.98, 0.94, 1.0), up_w * 0.55 + t_tip * 0.45)
            c = lerp_col(c, (0.44, 0.37, 0.33, 1.0), clamp(dorsal_crest, 0.0, 1.0) * 0.54)
            tone_v = 0.92 + 0.14 * t_var
            return mul_col(c, root_ao * tone_v * (0.94 + 0.08 * n1))
        else:
            # Base coat shading + bold organic pied coat colour patches + authentic darker face & leg markings!
            up_w = smoothstep(-0.35, 0.85, nrm.z)
            belly_w = smoothstep(0.42, 0.31, co.z) * smoothstep(0.28, -0.26, abs(co.y))
            c = lerp_col((0.84, 0.81, 0.78, 1.0), (1.00, 0.99, 0.96, 1.0), up_w)
            c = lerp_col(c, (1.00, 0.98, 0.93, 1.0), belly_w * 0.36)

            # 1) Bold Organic Pied Coat Colour Patches (warped 3D ellipsoids with crisp painterly fur edges!)
            pw = Vector((co.x + nw * 0.042, co.y + nw * 0.050, co.z + nw * 0.036))
            d_p1 = math.sqrt(((pw.x - 0.085) / 0.19) ** 2 + ((pw.y + 0.02) / 0.21) ** 2 + ((pw.z - 0.61) / 0.19) ** 2)
            d_p2 = math.sqrt(((pw.x + 0.145) / 0.16) ** 2 + ((pw.y - 0.07) / 0.16) ** 2 + ((pw.z - 0.52) / 0.15) ** 2)
            d_p3 = math.sqrt(((pw.x + 0.105) / 0.17) ** 2 + ((pw.y + 0.24) / 0.17) ** 2 + ((pw.z - 0.56) / 0.16) ** 2)
            d_p4 = math.sqrt(((pw.x - 0.115) / 0.14) ** 2 + ((pw.y - 0.23) / 0.14) ** 2 + ((pw.z - 0.57) / 0.16) ** 2)
            patch_w = max(
                smoothstep(1.00, 0.74, d_p1),
                smoothstep(0.98, 0.72, d_p2),
                smoothstep(1.00, 0.74, d_p3),
                smoothstep(0.98, 0.72, d_p4),
            ) * smoothstep(0.28, 0.38, co.z) * smoothstep(0.42, 0.32, co.y)
            c = lerp_col(c, (0.49, 0.39, 0.33, 1.0), patch_w * 0.90)

            # 2) Subtle dark dorsal spine stripe running down the back from neck to tail
            dorsal_s = smoothstep(0.058, 0.012, abs(co.x)) * smoothstep(0.58, 0.68, co.z) * smoothstep(0.44, 0.34, co.y)
            c = lerp_col(c, (0.34, 0.28, 0.25, 1.0), dorsal_s * 0.66)

            # 3) Authentic Charming Darker Goat Face Markings (continuous bridge + muzzle + crisp Alpine stripes, ZERO detached spot!)
            if co.y > 0.42:
                face_gate = smoothstep(0.42, 0.47, co.y)
                # Broad classic dorsal crown-to-nose bridge stripe
                bridge_w = 0.048 - 0.010 * clamp((co.y - 0.47) / 0.14, 0.0, 1.0)
                bridge = smoothstep(bridge_w + 0.014, bridge_w - 0.012, abs(co.x + nw * 0.004)) * smoothstep(0.71, 0.76, co.z)
                # Rich darker muzzle & chin tip wrapping smoothly around nose
                muzzle_dark = smoothstep(0.535, 0.582, co.y) * smoothstep(0.790, 0.720, co.z)
                # Soft darker cheek/under-muzzle contour connected continuously to the muzzle (never detached behind eye!)
                lower_muzzle_cheek = smoothstep(0.505, 0.555, co.y) * smoothstep(0.770, 0.715, co.z)
                # Crisp pale Alpine brow-to-muzzle facial stripes sweeping from above eyes down sides of nose bridge!
                t_fs = clamp((co.y - 0.48) / 0.11, 0.0, 1.0)
                fs_x = 0.056 - 0.020 * t_fs
                fs_z = 0.816 - 0.072 * t_fs
                pale_stripe = math.exp(-(((abs(co.x) - fs_x) / 0.016) ** 2 + ((co.z - fs_z) / 0.024) ** 2)) * smoothstep(0.46, 0.50, co.y) * smoothstep(0.605, 0.568, co.y)
                face_dark = clamp(max(bridge * 0.86, max(muzzle_dark * 0.84, lower_muzzle_cheek * 0.58)) * face_gate, 0.0, 0.88)
                c = lerp_col(c, (0.30, 0.24, 0.21, 1.0), face_dark)
                c = lerp_col(c, (1.00, 0.98, 0.94, 1.0), pale_stripe * face_gate * 0.78)

            # 4) Rich Darker Leg Markings: smoothly fur-feathered from knees & hocks down to hooves!
            if co.z < 0.35:
                is_front_l = co.y > 0.0
                knee_h = (0.285 if co.y > 0.195 else 0.230) if is_front_l else (0.290 if co.y < -0.275 else 0.235)
                leg_dark = smoothstep(knee_h + 0.048 + nw * 0.026, knee_h - 0.052 + nw * 0.018, co.z)
                ankle_dark = smoothstep(0.17, 0.05, co.z)
                c = lerp_col(c, (0.28, 0.23, 0.21, 1.0), clamp(leg_dark * 0.80 + ankle_dark * 0.18, 0.0, 0.90))

            return mul_col(c, 0.92 + 0.10 * n1 + 0.04 * n2)

    paint_vertex_colors(obj, goat_vcol, pass_index=True)

    # --- 11. Armature (EXACT 24 bones preserved for full game compatibility!) ---
    bone_defs = [
        ("Root",       None,         (0.0, 0.0, 0.0),          (0.0, 0.12, 0.0),       0.0),
        ("Pelvis",     "Root",       (0.0, -0.18, 0.545),      (0.0, -0.02, 0.535),    0.0),
        ("Spine",      "Pelvis",     (0.0, -0.02, 0.535),      (0.0,  0.14, 0.540),    0.0),
        ("Chest",      "Spine",      (0.0,  0.14, 0.540),      (0.0,  0.29, 0.578),    0.0),
        ("Neck_01",    "Chest",      (0.0,  0.29, 0.578),      (0.0,  0.340, 0.648),   0.0),
        ("Neck_02",    "Neck_01",    (0.0,  0.340, 0.648),     (0.0,  0.388, 0.718),   0.0),
        ("Neck_03",    "Neck_02",    (0.0,  0.388, 0.718),     (0.0,  0.438, 0.794),   0.0),
        ("Head",       "Neck_03",    (0.0,  0.438, 0.794),     (0.0,  0.598, 0.734),   0.0),
        ("Ear_L",      "Head",       (-0.078, 0.448, 0.816),   (-0.208, 0.486, 0.786), 0.0),
        ("Ear_R",      "Head",       ( 0.078, 0.448, 0.816),   ( 0.208, 0.486, 0.786), 0.0),
        ("Tail_01",    "Pelvis",     (0.0, -0.340, 0.605),     (0.0, -0.375, 0.665),   0.0),
        ("Tail_02",    "Tail_01",    (0.0, -0.375, 0.665),     (0.0, -0.392, 0.732),   0.0),
        ("UpperArm_L", "Chest",      (-0.115, 0.202, 0.450),   (-0.100, 0.220, 0.222), 0.0),
        ("Forearm_L",  "UpperArm_L", (-0.100, 0.220, 0.222),   (-0.094, 0.220, 0.022), 0.0),
        ("Hand_L",     "Forearm_L",  (-0.094, 0.220, 0.022),   (-0.094, 0.258, 0.010), 0.0),
        ("UpperArm_R", "Chest",      ( 0.115, 0.202, 0.450),   ( 0.100, 0.220, 0.222), 0.0),
        ("Forearm_R",  "UpperArm_R", ( 0.100, 0.220, 0.222),   ( 0.094, 0.220, 0.022), 0.0),
        ("Hand_R",     "Forearm_R",  ( 0.094, 0.220, 0.022),   ( 0.094, 0.258, 0.010), 0.0),
        ("Thigh_L",    "Pelvis",     (-0.122, -0.210, 0.475),  (-0.106, -0.326, 0.244), 0.0),
        ("Shin_L",     "Thigh_L",    (-0.106, -0.326, 0.244),  (-0.100, -0.266, 0.022), 0.0),
        ("Foot_L",     "Shin_L",     (-0.100, -0.266, 0.022),  (-0.100, -0.228, 0.010), 0.0),
        ("Thigh_R",    "Pelvis",     ( 0.122, -0.210, 0.475),  ( 0.106, -0.326, 0.244), 0.0),
        ("Shin_R",     "Thigh_R",    ( 0.106, -0.326, 0.244),  ( 0.100, -0.266, 0.022), 0.0),
        ("Foot_R",     "Shin_R",     ( 0.100, -0.266, 0.022),  ( 0.100, -0.228, 0.010), 0.0),
    ]
    arm_obj = build_armature("Goat", bone_defs)

    def goat_weight_fn(co: Vector, mname: str, tg: str):
        x, y, z = co.x, co.y, co.z
        if tg in ("eye", "horn", "beard") or mname == "mat_eye" or (mname == "mat_horn_hoof" and z > 0.50):
            return {"Head": 1.0}
        if tg == "ear_l":
            t = smoothstep(0.074, 0.112, abs(x))
            return {"Ear_L": t, "Head": 1.0 - t}
        if tg == "ear_r":
            t = smoothstep(0.074, 0.112, abs(x))
            return {"Ear_R": t, "Head": 1.0 - t}
        if tg == "tail" or (y < -0.335 and z > 0.57):
            t1 = smoothstep(-0.335, -0.365, y)
            t2 = smoothstep(0.645, 0.695, z)
            return {"Pelvis": 1.0 - t1, "Tail_01": t1 * (1.0 - t2), "Tail_02": t1 * t2}
        if tg == "chest_tuft":
            return {"Chest": 1.0}
        if tg in ("rump_l", "rump_r"):
            sfx = "R" if tg == "rump_r" else "L"
            w_th = smoothstep(0.51, 0.35, z)
            return {"Pelvis": 1.0 - w_th * 0.72, f"Thigh_{sfx}": w_th * 0.72}
        if tg in ("fl", "fr", "hl", "hr") or (z < 0.46 and (y > 0.04 or y < -0.06) and abs(x) > 0.036):
            is_front = tg in ("fl", "fr") or (tg not in ("hl", "hr") and y > 0.0)
            sfx = "R" if (tg in ("fr", "hr") or (tg not in ("fl", "hl") and x > 0)) else "L"
            if is_front:
                w_torso = smoothstep(0.38, 0.470, z) * smoothstep(0.125, 0.050, abs(x))
                w_leg = 1.0 - w_torso
                if z > 0.222:
                    t_k = smoothstep(0.262, 0.200, z)
                    return {"Chest": w_torso, f"UpperArm_{sfx}": w_leg * (1.0 - t_k), f"Forearm_{sfx}": w_leg * t_k}
                else:
                    t_h = smoothstep(0.048, 0.018, z)
                    return {f"Forearm_{sfx}": 1.0 - t_h, f"Hand_{sfx}": t_h}
            else:
                w_torso = smoothstep(0.40, 0.490, z) * smoothstep(0.135, 0.055, abs(x))
                w_leg = 1.0 - w_torso
                if z > 0.244:
                    t_k = smoothstep(0.288, 0.218, z)
                    return {"Pelvis": w_torso, f"Thigh_{sfx}": w_leg * (1.0 - t_k), f"Shin_{sfx}": w_leg * t_k}
                else:
                    t_h = smoothstep(0.048, 0.018, z)
                    return {f"Shin_{sfx}": 1.0 - t_h, f"Foot_{sfx}": t_h}
        if y > 0.425 and z > 0.69:
            t_hd = smoothstep(0.415, 0.470, y)
            return {"Neck_03": 1.0 - t_hd, "Head": t_hd}
        if y > 0.25 and z > 0.55:
            t_n = clamp((z - 0.57) / 0.22, 0.0, 1.0)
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

    assign_smooth_weights(
        obj, arm_obj, goat_weight_fn, smooth_iters=4,
        rigid_mats=("mat_eye", "mat_horn_hoof"),
        vert_tags=vert_tags,
        isolated_tags=("ear_l", "ear_r", "tail", "beard"),
    )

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
            set_bone_world_direction(arm_obj, f"Hand_{sfx}", end_f, end_f + Vector((0.0, 0.038, -0.012 - 0.018 * math.sin(math.pi * sw_f))), wm, Vector((1.0, 0.0, 0.0)))

            hp_w = pelvis_delta @ rest_heads[f"Thigh_{sfx}"]
            mid_h, end_h = solve_two_bone_ik(hp_w, foot_targets[f"H{sfx}"], l_h1, l_h2, Vector((0.0, -1.0, 0.10)))
            set_bone_world_direction(arm_obj, f"Thigh_{sfx}", hp_w, mid_h, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Shin_{sfx}", mid_h, end_h, wm, Vector((1.0, 0.0, 0.0)))
            sw_h = foot_swings.get(f"H{sfx}", 0.0) if foot_swings else 0.0
            set_bone_world_direction(arm_obj, f"Foot_{sfx}", end_h, end_h + Vector((0.0, 0.038, -0.012 - 0.016 * math.sin(math.pi * sw_h))), wm, Vector((1.0, 0.0, 0.0)))

    rest_feet = {
        "FL": rest_heads["Hand_L"].copy(), "FR": rest_heads["Hand_R"].copy(),
        "HL": rest_heads["Foot_L"].copy(), "HR": rest_heads["Foot_R"].copy(),
    }

    # 11a. idle (3.0 s = 90 frames)
    def eval_goat_idle(u: float):
        ang = 2.0 * math.pi * u
        breath = math.sin(ang)
        look = math.sin(ang + 0.4) * 0.16
        flick = math.exp(-(((u - 0.62) / 0.055) ** 2)) * math.sin((u - 0.62) * 85.0) * 0.22
        tail_w = math.sin(ang * 3.0) * 0.18
        pose_goat(
            pelvis_off=Vector((0.004 * math.sin(ang), 0.0, 0.004 * breath)),
            pelvis_rot=(0.006 * breath, 0.0, 0.0), spine_rot=(-0.005 * breath, 0.0, 0.0), chest_rot=(0.008 * breath, 0.0, 0.0),
            neck1_rot=(-0.012 * breath, 0.0, look * 0.28), neck2_rot=(0.005 * breath, 0.0, look * 0.28),
            neck3_rot=(0.008 * breath, 0.0, look * 0.24), head_rot=(0.025 * math.sin(ang * 2.0), look * 0.12, look * 0.50),
            ear_l_rot=(0.0, flick, 0.06 * math.sin(ang * 2.0)), ear_r_rot=(0.0, -flick * 0.6, -0.06 * math.sin(ang * 2.0)),
            tail1_rot=(0.06 * math.sin(ang * 2.0), 0.0, tail_w), tail2_rot=(0.05 * math.sin(ang * 2.0 - 0.5), 0.0, tail_w * 1.3),
            foot_targets=rest_feet,
        )

    bake_action(arm_obj, "idle", 90, eval_goat_idle)

    # 11b. walk (1.0 s = 30 frames, v_walk = 0.72 m/s, zero foot-slide!)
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
            tail1_rot=(0.09 * bob, 0.0, 0.24 * sway), tail2_rot=(0.08 * math.sin(ang * 2.0 - 0.6), 0.0, 0.28 * math.sin(ang - 0.5)),
            foot_targets=feet, foot_swings=swings,
        )

    bake_action(arm_obj, "walk", 30, eval_goat_walk)

    # 11c. graze (3.2 s = 96 frames): tall sturdy legs + graceful 3-bone neck arc reaching grass cleanly!
    def eval_goat_graze(u: float):
        down = smoothstep(0.04, 0.26, u) * (1.0 - smoothstep(0.74, 0.96, u))
        nibble = math.sin(2.0 * math.pi * u * 7.0) * down
        sweep = math.sin(2.0 * math.pi * (u - 0.24) * 1.6) * down
        step_out = smoothstep(0.02, 0.18, u) * (1.0 - smoothstep(0.82, 0.98, u))
        step_lift = math.sin(math.pi * clamp((u - 0.02) / 0.16, 0.0, 1.0)) if (0.02 < u < 0.18) else (
            math.sin(math.pi * clamp((u - 0.82) / 0.16, 0.0, 1.0)) if (0.82 < u < 0.98) else 0.0
        )
        g_feet = {
            "FL": rest_feet["FL"] + Vector((-0.020 * step_out, 0.092 * step_out, 0.042 * step_lift)),
            "FR": rest_feet["FR"] + Vector(( 0.015 * step_out, -0.042 * step_out, 0.0)),
            "HL": rest_feet["HL"].copy(),
            "HR": rest_feet["HR"].copy(),
        }
        pose_goat(
            pelvis_off=Vector((0.0, 0.022 * down, 0.014 * down)),
            pelvis_rot=(-0.015 * down, 0.0, 0.0),
            spine_rot=(-0.020 * down, 0.0, 0.0),
            chest_rot=(-0.035 * down, 0.0, 0.0),
            neck_stretch=Vector((0.0, 0.036 * down, -0.072 * down)),
            neck1_rot=(-0.72 * down + 0.02 * nibble, 0.0, 0.07 * sweep),
            neck2_rot=(-0.52 * down + 0.03 * nibble, 0.0, 0.08 * sweep),
            neck3_rot=(-0.38 * down + 0.03 * nibble, 0.0, 0.08 * sweep),
            head_rot=(-0.08 * down + 0.09 * nibble, 0.04 * sweep, 0.08 * sweep),
            ear_l_rot=(0.0, -0.14 * down, 0.06 * down),
            ear_r_rot=(0.0,  0.14 * down, -0.06 * down),
            tail1_rot=(0.06 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.16 * math.sin(2.0 * math.pi * u * 3.0)),
            tail2_rot=(0.05 * math.sin(2.0 * math.pi * u * 2.0), 0.0, 0.20 * math.sin(2.0 * math.pi * u * 3.0 - 0.4)),
            foot_targets=g_feet,
        )

    bake_action(arm_obj, "graze", 96, eval_goat_graze)

    # 11d. head_shake (1.6 s = 48 frames)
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
            tail1_rot=(0.08 * env, 0.0, 0.26 * osc_lag), tail2_rot=(0.08 * env, 0.0, 0.32 * osc_lag),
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
# 7. SPECIES C — FARMHOUSE HEN (hen.glb) — Continuous Lofted Silhouette Overhaul
# =============================================================================

def _eval_scalar_catmull_rom(vals, t: float) -> float:
    n = len(vals)
    if n == 1:
        return float(vals[0])
    u = clamp(t, 0.0, 1.0) * (n - 1)
    i = min(n - 2, int(math.floor(u)))
    f = u - i
    v0 = vals[max(0, i - 1)]
    v1 = vals[i]
    v2 = vals[i + 1]
    v3 = vals[min(n - 1, i + 2)]
    f2 = f * f
    f3 = f2 * f
    return 0.5 * (
        (2.0 * v1)
        + (-v0 + v2) * f
        + (2.0 * v0 - 5.0 * v1 + 4.0 * v2 - v3) * f2
        + (-v0 + 3.0 * v1 - 3.0 * v2 + v3) * f3
    )


def _add_hen_recessed_eyes(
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
):
    """Build charming recessed anime hen eyes with exact latitude rings aligned to the
    pupil and iris circles so vertex-colored pupils stay 100% smooth circular (zero star spikes!)
    and the cornea sits gently flush inside the cheek (zero googly bulge!).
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
            "horizontal_pupil": False,
        })

        phis = (0.36, 0.65, 0.90, 1.14, 1.65)
        n_lon = 10
        rings = []
        for phi in phis:
            sp, cp = math.sin(phi), math.cos(phi)
            cp_s = cp * 0.82 if cp >= 0.0 else cp * 0.35
            r_xy = radius * (1.0 if cp >= 0.0 else 0.82)
            ring = []
            for jl in range(n_lon):
                th = 2.0 * math.pi * jl / n_lon
                local = fwd_e * (cp_s * radius) + right_e * (sp * math.cos(th) * r_xy) + up_e * (sp * math.sin(th) * r_xy)
                v = bm.verts.new(ec + local)
                v[tag_layer] = tag_val
                ring.append(v)
            rings.append(ring)

        v_front = bm.verts.new(ec + fwd_e * (radius * 0.82))
        v_back = bm.verts.new(ec - fwd_e * (radius * 0.35))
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
            ang_arc = (u - 0.5) * math.pi * 1.18
            arc_dir = (fwd_e * 0.34 + right_e * (math.sin(ang_arc) * 0.88) + up_e * (math.cos(ang_arc) * 0.72 + 0.14)).normalized()
            c_arc = ec + arc_dir * (radius * 0.98)
            thick = radius * (0.18 * math.sin(u * math.pi) + 0.05)
            r_lid = [
                c_arc
                + fwd_e * (math.cos(2.0 * math.pi * k / 4.0) * thick * 0.75)
                + arc_dir * (math.sin(2.0 * math.pi * k / 4.0) * thick * 0.55)
                for k in range(4)
            ]
            lid_rings.append(r_lid)
        add_lofted_tube(
            bm, lid_rings, mat_idx=mat_lid_idx, cap_start=True, cap_end=True,
            smooth=True, tag_layer=tag_layer, tag_val=tag_val, simple_caps=True,
        )


def _eval_hen_eye_color(co: Vector, eye_specs: list):
    """Warm, glossy storybook anime hen eye: smooth dark pupil, warm amber-chestnut iris,
    soft cream rim, single crisp upper-front catchlight.
    """
    best = min(eye_specs, key=lambda es: (co - es["center"]).length_squared)
    rel = co - best["center"]
    df_raw = rel.dot(best["fwd"]) / 0.82
    du_raw = rel.dot(best["right"])
    dv_raw = rel.dot(best["up"])
    d = (best["fwd"] * df_raw + best["right"] * du_raw + best["up"] * dv_raw).normalized()
    df = d.dot(best["fwd"])
    dv = d.dot(best["up"])
    side = best["side"]

    hl_dir = (best["fwd"] * 0.84 + best["up"] * 0.42 - best["right"] * (0.32 * side)).normalized()
    hl = smoothstep(0.968, 0.984, d.dot(hl_dir))

    pupil_m = smoothstep(0.76, 0.82, df)
    iris_m = smoothstep(0.42, 0.50, df)
    t_grad = clamp(0.54 - dv * 0.90, 0.0, 1.0)
    iris_c = lerp_col(mul_col(best["iris_col"], 0.62), mul_col(best["iris_col"], 1.24), t_grad)
    limbal = smoothstep(0.54, 0.43, df)
    iris_c = lerp_col(iris_c, best["pupil_col"], limbal * 0.52)

    col = lerp_col(best["sclera_col"], iris_c, iris_m)
    col = lerp_col(col, best["pupil_col"], pupil_m)
    col = lerp_col(col, (1.0, 1.0, 1.0, 1.0), hl)
    return col


def build_hen():
    mats = [
        make_material("mat_plumage_main",    (1.0, 1.0, 1.0, 1.0), roughness=0.90),  # 0 continuous body/neck/head/upper wing
        make_material("mat_plumage_ruff",    (1.0, 1.0, 1.0, 1.0), roughness=0.88),  # 1 neck hackle cape & mid wing covert layer
        make_material("mat_plumage_accent",  (1.0, 1.0, 1.0, 1.0), roughness=0.86),  # 2 outer wing flight layer & compact fan tail
        make_material("mat_plumage_speckle", (1.0, 1.0, 1.0, 1.0), roughness=0.89),  # 3 painted/scattered speckle accents on continuous mesh
        make_material("mat_comb_wattle",     (1.0, 1.0, 1.0, 1.0), roughness=0.58),  # 4 charming coral comb & small twin wattles
        make_material("mat_beak_legs",       (1.0, 1.0, 1.0, 1.0), roughness=0.66),  # 5 cozy curved beak & sturdy scaly legs/feet
        make_material("mat_eye",             (1.0, 1.0, 1.0, 1.0), roughness=0.12),  # 6 warm glossy recessed anime bird eyes
    ]

    bm = bmesh.new()
    tag_l = bm.verts.layers.int.new("part_tag")
    s_l = bm.verts.layers.float.new("fv_s")
    ca_l = bm.verts.layers.float.new("fv_ca")
    sa_l = bm.verts.layers.float.new("fv_sa")
    tip_l = bm.verts.layers.float.new("fv_tip")
    var_l = bm.verts.layers.float.new("fv_var")
    tag_names = {
        0: "body", 1: "neck", 2: "head", 3: "tail",
        4: "wing_l", 5: "wing_r", 6: "leg_l", 7: "leg_r",
        8: "comb", 9: "beak", 10: "eye",
    }

    # --- 1. Classic Hen Side Silhouette Profile Curves (Tail-Base -> Saddle Dip -> Shoulders
    #        -> Short Plump Flaring Neck -> Small Round Head Held High, Deep Round Breast,
    #        Plush Fluffy Soft Underside Tapering to the Legs) ---
    dorsal_pts = [
        Vector((0.0, -0.162, 0.268)),  # 0 rising tail cushion meeting upright fan tail cleanly!
        Vector((0.0, -0.116, 0.242)),  # 1 rising fluffy rump cushion
        Vector((0.0, -0.040, 0.214)),  # 2 classic concave hen back / saddle dip
        Vector((0.0,  0.036, 0.232)),  # 3 rounded shoulders rising from back
        Vector((0.0,  0.082, 0.260)),  # 4 short neck flaring generously into shoulders
        Vector((0.0,  0.104, 0.296)),  # 5 short proud upright nape
        Vector((0.0,  0.126, 0.340)),  # 6 small round crown held high
        Vector((0.0,  0.158, 0.335)),  # 7 gentle rounded anime forehead
        Vector((0.0,  0.180, 0.312)),  # 8 upper beak root
    ]
    ventral_pts = [
        Vector((0.0, -0.168, 0.198)),  # 0 lush fluffy under-tail cushion
        Vector((0.0, -0.114, 0.120)),  # 1 full soft fluffy rear underside ("fluff")
        Vector((0.0, -0.022, 0.090)),  # 2 deepest soft fluffy belly tapering into legs
        Vector((0.0,  0.084, 0.100)),  # 3 deep round lower breast keel
        Vector((0.0,  0.160, 0.172)),  # 4 deep full round farmhouse-hen breast!
        Vector((0.0,  0.154, 0.236)),  # 5 short neck flaring cleanly into breast
        Vector((0.0,  0.142, 0.284)),  # 6 crisp soft chin tuck under small round head
        Vector((0.0,  0.165, 0.290)),  # 7 soft lower cheek / jaw
        Vector((0.0,  0.180, 0.306)),  # 8 lower beak root
    ]
    half_widths = [
        0.044,  # 0 plush tail cushion base
        0.094,  # 1 plump fluffy rump
        0.118,  # 2 cozy round hen torso
        0.120,  # 3 broad full breast & shoulders
        0.092,  # 4 generous neck-to-shoulder flare
        0.050,  # 5 short trim-plump neck
        0.039,  # 6 small round skull
        0.033,  # 7 soft rounded cheeks (non-bulging recessed eyes!)
        0.015,  # 8 beak base
    ]

    N_RINGS = 26
    M_RAD = 24

    def eval_body_section(s: float):
        p_top = eval_catmull_rom(dorsal_pts, s)
        p_bot = eval_catmull_rom(ventral_pts, s)
        w = max(0.010, _eval_scalar_catmull_rom(half_widths, s))
        c = (p_top + p_bot) * 0.5
        u_vec = (p_top - p_bot) * 0.5
        return c, u_vec, w

    def eval_body_point(s: float, ang: float):
        c, u_vec, w = eval_body_section(s)
        sx = math.sin(ang)
        sz = math.cos(ang)
        body_w = smoothstep(0.05, 0.22, s) * smoothstep(0.72, 0.52, s)
        head_w = smoothstep(0.68, 0.84, s)
        x_scale = 1.0 - 0.08 * max(0.0, sz) * body_w + 0.08 * max(0.0, -sz) * body_w
        z_scale = 1.0 - 0.04 * (max(0.0, sz) ** 2) * smoothstep(0.15, 0.30, s) * smoothstep(0.55, 0.40, s)
        eye_prox = math.exp(-(((s - 0.835) / 0.055) ** 2)) * math.exp(-(((abs(abs(ang) - 1.38)) / 0.48) ** 2))
        x_scale *= (1.0 - 0.08 * eye_prox * head_w)
        cheek_prox = math.exp(-(((s - 0.82) / 0.075) ** 2)) * math.exp(-(((abs(abs(ang) - 2.05)) / 0.55) ** 2))
        x_scale *= (1.0 + 0.08 * cheek_prox * head_w)
        return c + Vector((sx * w * x_scale, 0.0, 0.0)) + u_vec * (sz * z_scale)

    s_samples = [i / float(N_RINGS - 1) for i in range(N_RINGS)]
    b_rings = []
    b_ring_s = []
    for s_val in s_samples:
        pts = [eval_body_point(s_val, (2.0 * math.pi * j) / M_RAD) for j in range(M_RAD)]
        b_rings.append(pts)
        b_ring_s.append(s_val)

    v_body, _ = add_lofted_tube(
        bm, b_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True,
        tag_layer=tag_l, tag_val=0, simple_caps=True,
    )

    for ri, vr in enumerate(v_body):
        s_cur = b_ring_s[ri]
        tg_cur = 2 if s_cur >= 0.74 else (1 if s_cur >= 0.54 else 0)
        for j, v in enumerate(vr):
            ang = (2.0 * math.pi * j) / M_RAD
            v[tag_l] = tg_cur
            v[s_l] = max(0.002, s_cur)
            v[ca_l] = 0.5 + 0.49 * math.cos(ang)
            v[sa_l] = 0.5 + 0.49 * math.sin(ang)
            v[tip_l] = 0.5
            v[var_l] = 0.5

    for v in bm.verts:
        if v[s_l] < 1e-4:
            if v.co.y < 0.0:
                v[tag_l] = 0
                v[s_l] = 0.002
            else:
                v[tag_l] = 2
                v[s_l] = 0.998
            v[ca_l] = 0.5
            v[sa_l] = 0.5
            v[tip_l] = 0.5
            v[var_l] = 0.5

    # --- 1b. Bridge Fluffy Feathered Upper Drumsticks Directly Out of the Underside ---
    for side, j_start, ltag in ((1.0, 8, 7), (-1.0, 14, 6)):
        cx = 0.049 * side
        drum_specs = [
            (Vector((cx * 1.12, -0.016, 0.095)), 0.043, 0.048),
            (Vector((cx * 1.05, -0.022, 0.079)), 0.029, 0.032),
            (Vector((cx,        -0.024, 0.065)), 0.016, 0.018),
        ]
        drum_rings = [
            make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), rx, ry, 8)
            for p, rx, ry in drum_specs
        ]
        vr_drum, _ = bridge_limb_from_patch(
            bm, v_body, i_start=5, i_count=2, j_start=j_start, j_count=2,
            limb_rings=drum_rings, mat_idx=0, cap_end=True, tag_layer=tag_l, tag_val=ltag,
        )
        for ri_d, vr in enumerate(vr_drum[1:]):
            s_d = 0.25 - 0.03 * ri_d
            for v in vr:
                v[s_l] = max(0.05, s_d)
                v[ca_l] = 0.04
                v[sa_l] = 0.5 + 0.35 * side
                v[tip_l] = 0.5
                v[var_l] = 0.5

    def body_flank_x(y_q: float, z_q: float) -> float:
        best_s = 0.3
        best_d = 1e9
        for k in range(49):
            sk = k / 48.0
            c, _, _ = eval_body_section(sk)
            d = abs(c.y - y_q)
            if d < best_d:
                best_d = d
                best_s = sk
        c, u_vec, w = eval_body_section(best_s)
        uz = max(0.015, abs(u_vec.z))
        nz = clamp((z_q - c.z) / uz, -0.95, 0.95)
        sx = math.sqrt(max(0.04, 1.0 - nz * nz))
        body_w = smoothstep(0.05, 0.22, best_s) * smoothstep(0.72, 0.52, best_s)
        x_scale = 1.0 - 0.08 * max(0.0, nz) * body_w + 0.08 * max(0.0, -nz) * body_w
        return w * sx * x_scale

    # --- 2. Neat Short Gently Curved Storybook Hen Beak ---
    ub_rings = []
    for i in range(4):
        t = i / 3.0
        p = Vector((0.0, 0.174 + 0.032 * t, 0.312 + 0.0025 * math.sin(t * math.pi) - 0.0090 * (t ** 1.65)))
        rx = 0.0124 * (1.0 - 0.86 * (t ** 1.12))
        rz = 0.0094 * (1.0 - 0.82 * (t ** 1.12))
        ub_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), max(0.0016, rx), max(0.0016, rz), 6, bot_flat=0.45))
    add_lofted_tube(bm, ub_rings, mat_idx=5, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=9, simple_caps=True)

    lb_rings = []
    for i in range(4):
        t = i / 3.0
        p = Vector((0.0, 0.174 + 0.025 * t, 0.305 - 0.0042 * (t ** 1.35)))
        rx = 0.0098 * (1.0 - 0.84 * (t ** 1.15))
        rz = 0.0060 * (1.0 - 0.80 * (t ** 1.15))
        lb_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 0, 1)), max(0.0014, rx), max(0.0013, rz), 4, top_pinch=0.35))
    add_lofted_tube(bm, lb_rings, mat_idx=5, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=9, simple_caps=True)

    # --- 3. Charming Anime Farm Hen Comb (4 distinct soft rounded coral scallops!) + Small Twin Wattles ---
    comb_profile = [
        (0.174, 0.328, 0.007, 0.0044),
        (0.167, 0.334, 0.018, 0.0058),
        (0.159, 0.336, 0.009, 0.0048),
        (0.150, 0.340, 0.024, 0.0064),
        (0.141, 0.339, 0.010, 0.0050),
        (0.132, 0.340, 0.022, 0.0062),
        (0.123, 0.336, 0.009, 0.0048),
        (0.114, 0.333, 0.017, 0.0054),
        (0.106, 0.327, 0.006, 0.0040),
    ]
    comb_rings = []
    for y_c, z_base, h_top, rx_c in comb_profile:
        z_mid = z_base + h_top * 0.45
        rz_c = max(0.0030, h_top * 0.52)
        comb_rings.append(make_ellipse_ring(Vector((0.0, y_c, z_mid)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx_c, rz_c, 4))
    add_lofted_tube(bm, comb_rings, mat_idx=4, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=8, simple_caps=True)

    for side in (1.0, -1.0):
        w_rings = []
        for i in range(4):
            t = i / 3.0
            p = Vector((0.0072 * side + 0.0024 * side * t, 0.170 - 0.005 * t, 0.300 - 0.014 * t))
            r = 0.0052 * math.sin((0.18 + 0.78 * t) * math.pi) + 0.0016
            w_rings.append(make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), r * 0.68, r * 1.05, 4))
        add_lofted_tube(bm, w_rings, mat_idx=4, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=8, simple_caps=True)

    # --- 4. Charming Non-Bulging Recessed Anime Bird Eyes ---
    eye_specs = []
    _add_hen_recessed_eyes(
        bm,
        center_r=Vector((0.0285, 0.156, 0.317)),
        radius=0.0086,
        gaze_dir_r=Vector((0.80, 0.59, 0.06)),
        mat_eye_idx=6, mat_lid_idx=0, tag_layer=tag_l, tag_val=10,
        eye_specs_out=eye_specs,
        iris_col=hex_lin("#C87A24"), pupil_col=hex_lin("#141010"), sclera_col=hex_lin("#F6EFE2"),
    )

    # --- 5. Smooth Teardrop Wings Lying Close on Flanks with 3 Sculpted Scalloped Layers ---
    # ONE smooth sleek teardrop per flank with 3 unmistakable diagonally-sweeping scalloped
    # feather layers sculpted right into its shell. Layer 1 & 2 share mat_plumage_main so
    # there is ZERO harsh bright-orange traffic-cone band on brown; sculpted creases + painted
    # scallop rims define all 3 layers cleanly across brown, speckled_white, and black!
    wing_angles = (
        0.00 * math.pi,  # 0 top rim
        0.17 * math.pi,  # 1 outer scallop 1 peak
        0.33 * math.pi,  # 2 outer notch 1-2
        0.50 * math.pi,  # 3 outer scallop 2 peak
        0.67 * math.pi,  # 4 outer notch 2-3
        0.83 * math.pi,  # 5 outer scallop 3 peak
        1.00 * math.pi,  # 6 bottom rim
        1.25 * math.pi,  # 7 inner flank
        1.50 * math.pi,  # 8 inner flank center
        1.75 * math.pi,  # 9 inner flank
    )
    # Bold, unmistakable overlapping scalloped feather arcs sculpted onto each layer lip!
    sc_l1 = (0.0,  0.056, -0.032,  0.062, -0.032,  0.050, 0.0, 0.0, 0.0, 0.0)
    sc_l2 = (0.0, -0.024,  0.058, -0.034,  0.058, -0.024, 0.0, 0.0, 0.0, 0.0)
    sc_l3 = (0.0,  0.022, -0.014,  0.026, -0.014,  0.020, 0.0, 0.0, 0.0, 0.0)

    for side, wtag in ((1.0, 5), (-1.0, 4)):
        w_top_pts = [
            Vector((0.0,  0.072, 0.204)),
            Vector((0.0,  0.024, 0.218)),
            Vector((0.0, -0.044, 0.208)),
            Vector((0.0, -0.104, 0.199)),
            Vector((0.0, -0.136, 0.194)),
        ]
        w_bot_pts = [
            Vector((0.0,  0.068, 0.168)),
            Vector((0.0,  0.016, 0.130)),
            Vector((0.0, -0.050, 0.134)),
            Vector((0.0, -0.106, 0.164)),
            Vector((0.0, -0.136, 0.188)),
        ]

        # (u_base, layer_id, step_relief, tip_shade, sc_pattern)
        wing_stations = [
            (0.00, 0,  0.0000, 0.36, None),   # 0 shoulder front cap
            (0.15, 0,  0.0016, 0.56, None),   # 1 Layer 1 upper coverts
            (0.35, 0,  0.0054, 0.92, sc_l1),  # 2 Layer 1 sculpted scalloped lip!
            (0.39, 1, -0.0028, 0.08, sc_l1),  # 3 Layer 2 crisp shadowed tuck crease!
            (0.54, 1,  0.0020, 0.58, sc_l2),  # 4 Layer 2 mid coverts
            (0.68, 1,  0.0048, 0.92, sc_l2),  # 5 Layer 2 sculpted scalloped lip!
            (0.72, 2, -0.0026, 0.10, sc_l2),  # 6 Layer 3 crisp shadowed tuck crease!
            (0.83, 2,  0.0018, 0.60, sc_l3),  # 7 Layer 3 primary flights
            (0.93, 2,  0.0008, 0.86, sc_l3),  # 8 Layer 3 outer tips
            (1.00, 2,  0.0000, 0.96, None),   # 9 smooth teardrop tip
        ]
        w_rings = []
        w_meta = []
        for iu, (u_base, lid, step_rel, t_sh, sc_pat) in enumerate(wing_stations):
            ring = []
            meta_r = []
            for jv, ang in enumerate(wing_angles):
                sx_s = math.sin(ang)
                v_down = 0.5 * (1.0 - math.cos(ang))

                # Graceful diagonal slant so the 3 scalloped covert/flight tiers sweep back-and-down!
                diag_shift = -0.22 * (v_down - 0.5) * math.sin(clamp(u_base, 0.0, 1.0) * math.pi)
                sc_off = sc_pat[jv] if sc_pat is not None else 0.0
                if iu == 4:
                    sc_off *= 0.40
                u_eff = clamp(u_base + diag_shift + sc_off, 0.0, 1.0)

                pt_t = eval_catmull_rom(w_top_pts, u_eff)
                pt_b = eval_catmull_rom(w_bot_pts, u_eff)
                cz = 0.5 * (pt_t.z + pt_b.z)
                cy = 0.5 * (pt_t.y + pt_b.y)
                hz = max(0.0032, 0.5 * (pt_t.z - pt_b.z))
                z_cur = cz + math.cos(ang) * hz
                y_cur = cy + 0.5 * (pt_t.y - pt_b.y) * math.cos(ang)

                env_u = math.sin(clamp(u_eff, 0.02, 0.98) * math.pi) ** 0.58
                # Sleek, flank-hugging teardrop (smooth front silhouette + tucked rear tip in back view!)
                thick_out = 0.0108 * (0.38 + 0.62 * env_u) * (1.0 - 0.64 * (u_eff ** 1.15))
                flank_x = body_flank_x(y_cur, z_cur)
                rear_tuck = -0.0115 * smoothstep(0.55, 1.00, u_eff)
                base_off = -0.0040 + 0.0025 * math.sin(u_eff * math.pi) + rear_tuck

                if sx_s > 0.0:
                    outer_env = (sx_s ** 0.72) * (0.35 + 0.65 * env_u)
                    sc_dome = (0.0018 if (sc_pat is not None and sc_pat[jv] > 0.0) else -0.0008 if (sc_pat is not None and sc_pat[jv] < 0.0) else 0.0)
                    out_x = flank_x + base_off + (thick_out + step_rel + sc_dome) * outer_env
                else:
                    in_env = abs(sx_s)
                    out_x = flank_x + base_off - 0.0036 * in_env * (0.4 + 0.6 * env_u)

                ring.append(Vector((out_x * side, y_cur, z_cur)))
                meta_r.append((lid, t_sh, u_eff, v_down, sc_off))
            w_rings.append(ring)
            w_meta.append(meta_r)

        v_wing, faces_wing = add_lofted_tube(
            bm, w_rings, mat_idx=0, cap_start=True, cap_end=True, smooth=True,
            tag_layer=tag_l, tag_val=wtag, simple_caps=True,
        )
        for iu, vr in enumerate(v_wing):
            for jv, v in enumerate(vr):
                lid, t_sh, u_w, v_d, sc_o = w_meta[iu][jv]
                v[s_l] = clamp(lid / 2.0, 0.002, 0.998)
                v[tip_l] = clamp(t_sh, 0.02, 0.98)
                v[var_l] = clamp(0.5 + sc_o * 7.0, 0.05, 0.95)
                v[ca_l] = clamp(u_w, 0.01, 0.99)
                v[sa_l] = clamp(v_d, 0.01, 0.99)

        # Layer 1 & Layer 2 share mat_plumage_main (harmonious seamless sculpted wing layers!),
        # Layer 3 (outer scalloped primary flight tips) uses mat_plumage_accent!
        ring_to_mat = {}
        for iu, vr in enumerate(v_wing):
            mi = 0 if iu <= 5 else 2
            for v in vr:
                ring_to_mat[v] = mi
        for f in faces_wing:
            m_vals = [ring_to_mat.get(v, 2 if v.co.y < -0.05 else 0) for v in f.verts]
            f.material_index = max(m_vals)

    # --- 6. Compact Upright Fan Tail of 7 Broad Smooth Blended Feathers Rooted Inside Body ---
    # Tightly overlapped, smoothly rounded fan arch (ZERO daylight slits, ZERO spread rake spikes,
    # plumper rounded blade edges so backlight rim stays silky smooth in back view!)
    tail_feather_specs = [
        # (tip_x, tip_y, tip_z, root_x, root_y, root_z, half_w, thick, roll_ang, var_seed)
        ( 0.000, -0.228, 0.342,  0.000, -0.118, 0.244, 0.035, 0.0086,  0.00, 0.50),  # center broad plume
        ( 0.016, -0.226, 0.334,  0.007, -0.120, 0.240, 0.033, 0.0082,  0.14, 0.38),  # upper pair R
        (-0.016, -0.226, 0.334, -0.007, -0.120, 0.240, 0.033, 0.0082, -0.14, 0.62),  # upper pair L
        ( 0.028, -0.232, 0.316,  0.013, -0.122, 0.232, 0.031, 0.0078,  0.26, 0.30),  # mid pair R
        (-0.028, -0.232, 0.316, -0.013, -0.122, 0.232, 0.031, 0.0078, -0.26, 0.70),  # mid pair L
        ( 0.034, -0.230, 0.292,  0.017, -0.124, 0.222, 0.029, 0.0074,  0.36, 0.44),  # lower pair R
        (-0.034, -0.230, 0.292, -0.017, -0.124, 0.222, 0.029, 0.0074, -0.36, 0.56),  # lower pair L
    ]
    for fx, ty, tz, rx_r, ry_r, rz_r, hw, th_t, roll_ang, vs in tail_feather_specs:
        p0 = Vector((rx_r, ry_r, rz_r))
        p3 = Vector((fx, ty, tz))
        p1 = p0.lerp(p3, 0.34) + Vector((0.0, 0.006, 0.010))
        p2 = p0.lerp(p3, 0.68) + Vector((0.0, 0.004, 0.007))
        ctrl = [p0, p1, p2, p3]
        up_hint = Vector((math.sin(roll_ang) * 0.80, 0.55, math.cos(roll_ang) * 0.52)).normalized()
        t_rings = []
        t_ts = []
        n_tl = 4
        n_ts = 4
        for it in range(n_tl):
            t = it / float(n_tl - 1)
            p = eval_catmull_rom(ctrl, t)
            dp = eval_catmull_rom(ctrl, min(1.0, t + 0.04)) - eval_catmull_rom(ctrl, max(0.0, t - 0.04))
            rt, up, _ = build_frame(dp, up_hint)
            w_cur = hw * (0.82 + 0.30 * math.sin(t * math.pi * 0.78)) * (1.0 - 0.42 * (t ** 3.0))
            th_cur = th_t * (1.0 - 0.38 * t)
            ring = []
            for j in range(n_ts):
                ang = (2.0 * math.pi * j) / float(n_ts)
                ca = math.cos(ang)
                sa = math.sin(ang)
                cup_z = -0.0018 * (ca * ca) * math.sin(t * math.pi)
                ring.append(p + rt * (ca * w_cur) + up * (sa * th_cur + cup_z))
            t_rings.append(ring)
            t_ts.append(t)
        v_tf, _ = add_lofted_tube(
            bm, t_rings, mat_idx=2, cap_start=True, cap_end=True, smooth=True,
            tag_layer=tag_l, tag_val=3, simple_caps=True,
        )
        for ri_t, vr in enumerate(v_tf):
            t_cur = t_ts[ri_t]
            for j, v in enumerate(vr):
                v[s_l] = clamp(t_cur, 0.01, 0.99)
                v[tip_l] = clamp(t_cur, 0.01, 0.99)
                v[var_l] = vs
                v[ca_l] = 0.5 + 0.45 * math.cos(2.0 * math.pi * j / n_ts)
                v[sa_l] = 0.5

    # --- 7. Sturdy Scaly Shanks & Grounded 4-Toed Farmhouse Hen Feet ---
    for side, ltag in ((1.0, 7), (-1.0, 6)):
        cx = 0.049 * side
        sh_pts = [
            (Vector((cx, -0.024, 0.072)), 0.0132, 0.0142),
            (Vector((cx, -0.015, 0.048)), 0.0108, 0.0118),
            (Vector((cx, -0.003, 0.025)), 0.0106, 0.0116),
            (Vector((cx,  0.005, 0.010)), 0.0124, 0.0134),
        ]
        add_lofted_tube(
            bm,
            [make_ellipse_ring(p, Vector((1, 0, 0)), Vector((0, 1, 0)), rx, ry, 5) for p, rx, ry in sh_pts],
            mat_idx=5, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=ltag, simple_caps=True,
        )

        foot_hub = Vector((cx, 0.005, 0.009))
        for yaw_t, tlen, trad in (
            (0.0, 0.052, 0.0066),
            (0.45 * side, 0.040, 0.0058),
            (-0.43 * side, 0.038, 0.0058),
            (math.pi, 0.024, 0.0054),
        ):
            dir_t = Vector((math.sin(yaw_t), math.cos(yaw_t), 0.0))
            rt_t = Vector((dir_t.y, -dir_t.x, 0.0))
            trings = []
            for si in range(3):
                st = si / 2.0
                r_cur = trad * (1.0 - 0.54 * st)
                pz = max(r_cur * 0.84, 0.009 * (1.0 - 0.42 * st))
                trings.append(make_ellipse_ring(
                    Vector((foot_hub.x + dir_t.x * tlen * st, foot_hub.y + dir_t.y * tlen * st, pz)),
                    rt_t, Vector((0, 0, 1)), r_cur, r_cur * 0.80, 4,
                ))
            add_lofted_tube(bm, trings, mat_idx=5, cap_start=True, cap_end=True, smooth=True, tag_layer=tag_l, tag_val=ltag, simple_caps=True)

    obj = create_mesh_object_from_bmesh(
        "HenMesh", bm, mats, subsurf_levels=1,
        tag_layer=tag_l, tag_group_names=tag_names,
        float_layers={"s": s_l, "ca": ca_l, "sa": sa_l, "tip": tip_l, "var": var_l},
    )
    vert_tags = extract_and_clear_tag_groups(obj)
    fv_data = extract_and_clear_float_groups(obj)
    n_verts = len(obj.data.vertices)
    fv_s = fv_data.get("s", [0.5] * n_verts)
    fv_ca = fv_data.get("ca", [0.5] * n_verts)
    fv_sa = fv_data.get("sa", [0.5] * n_verts)
    fv_tip = fv_data.get("tip", [0.5] * n_verts)
    fv_var = fv_data.get("var", [0.5] * n_verts)
    clamp_feet_to_ground(obj)

    # --- 8. True Continuous Scalloped Feather-Row Evaluator (NO leopard spots!) ---
    def eval_body_scallop(s: float, ang: float):
        dorsal = 0.5 + 0.5 * math.cos(ang)  # 1=back, 0=breast/belly
        neck_w = smoothstep(0.46, 0.72, s)
        # Clearly larger broader scallops on back (~6.5 rows), smaller finer scallops on breast & neck (~11.5 rows)!
        r_f = s * 6.8 + 5.2 * (s ** 2.2) + (1.0 - dorsal) * (2.6 * smoothstep(0.22, 0.70, s))

        a_abs = abs(ang)
        n_cols_half = 3.6 + 2.0 * (1.0 - dorsal) + 1.8 * neck_w
        c_f = (a_abs / math.pi) * n_cols_half

        r0 = int(math.floor(r_f))
        best_d = 1.0
        best_r = r0
        best_c = 0
        for ri in (r0 + 1, r0, r0 - 1):
            stagger = 0.5 if (ri & 1) else 0.0
            ci = int(math.floor(c_f - stagger + 0.5))
            dx = clamp(c_f - (ci + stagger), -0.5, 0.5)
            y_arch = -0.30 * math.cos(math.pi * dx)
            d_e = r_f - (ri + y_arch)
            if d_e >= 0.0 and d_e < best_d:
                best_d = d_e
                best_r = ri
                best_c = ci
        h = math.sin(best_r * 12.9898 + abs(best_c) * 78.233) * 43758.5453
        h = h - math.floor(h)
        return clamp(best_d, 0.0, 1.0), h, best_r, best_c

    # --- 9. Painterly Vertex Colors: Crisp Soft Scalloped Rows + Subtle Golden Neck Hackle ---
    def hen_vcol(co: Vector, nrm: Vector, mname: str, vi: int):
        n1 = fbm3(co.x * 9.0, co.y * 9.0, co.z * 9.0, seed=6.3) * 0.5 + 0.5
        tg = vert_tags[vi]
        t_tip = fv_tip[vi]
        t_var = fv_var[vi]

        if mname == "mat_eye":
            return _eval_hen_eye_color(co, eye_specs)
        elif mname == "mat_comb_wattle":
            tip_w = smoothstep(0.335, 0.364, co.z)
            wattle_w = smoothstep(0.305, 0.286, co.z)
            return lerp_col(hex_lin("#B82B26"), hex_lin("#E84E3E"), clamp(tip_w * 0.72 + wattle_w * 0.36 + 0.14 * n1, 0.0, 1.0))
        elif mname == "mat_beak_legs":
            if co.z > 0.22:
                t_b = smoothstep(0.174, 0.208, co.y)
                ridge = smoothstep(0.305, 0.316, co.z)
                base_b = lerp_col(hex_lin("#E8B044"), hex_lin("#C07F24"), t_b * 0.76)
                return mul_col(base_b, 0.94 + 0.10 * ridge)
            else:
                scale_band = 0.5 + 0.5 * math.sin(co.z * 320.0)
                return mul_col(hex_lin("#E0A43A"), 0.86 + 0.10 * scale_band + 0.07 * n1)

        up_w = smoothstep(-0.35, 0.85, nrm.z)

        if tg in ("body", "neck", "head", "leg_l", "leg_r"):
            s_v = fv_s[vi]
            ang = math.atan2(fv_sa[vi] - 0.5, fv_ca[vi] - 0.5)
            dorsal = 0.5 + 0.5 * math.cos(ang)
            d_edge, f_hash, f_r, f_c = eval_body_scallop(s_v, ang)

            head_fade = smoothstep(0.83, 0.72, s_v)
            fluff_fade = smoothstep(0.03, 0.12, s_v) * (0.35 + 0.65 * smoothstep(-0.35, 0.25, dorsal))
            leg_fade = 0.18 if tg in ("leg_l", "leg_r") else 1.0
            scallop_amp = head_fade * fluff_fade * leg_fade

            # Soft unmistakable scalloped rows:
            # - Darker lower scalloped edge (tracing the entire continuous wave!)
            # - Lighter sunlit feather tip just above the darker lower edge
            dark_lower_edge = smoothstep(0.32, 0.03, d_edge)
            light_tip = smoothstep(0.18, 0.42, d_edge) * smoothstep(0.82, 0.46, d_edge)
            upper_tuck = smoothstep(0.80, 1.00, d_edge)

            feather_val = 1.0 - 0.30 * dark_lower_edge + 0.15 * light_tip - 0.08 * upper_tuck
            feather_shade = 1.0 + (feather_val - 1.0) * scallop_amp
            feather_var = 1.0 + (f_hash - 0.5) * 0.08 * scallop_amp

            # Delicate scalloped tip accent along neck-shoulder fringe (enhances speckled_white softly!)
            collar_band = smoothstep(0.42, 0.52, s_v) * smoothstep(0.66, 0.54, s_v)
            lacing_accent = 1.0 - 0.14 * collar_band * dark_lower_edge * (1.0 if ((f_r + abs(f_c)) % 2 == 0) else 0.35)

            belly_soft = smoothstep(0.145, 0.086, co.z) * smoothstep(0.10, -0.10, co.y)
            c = lerp_col((0.77, 0.75, 0.75, 1.0), (0.96, 0.94, 0.92, 1.0), up_w * 0.74 + 0.18)
            c = lerp_col(c, (0.97, 0.94, 0.89, 1.0), belly_soft * 0.30)

            # Subtle golden hackle on the neck (warmer luminous honey-gold draping softly onto shoulders!)
            hackle_lo = 0.44 - 0.07 * dorsal + 0.022 * math.cos(ang * 7.0)
            hackle_zone = smoothstep(hackle_lo, hackle_lo + 0.10, s_v) * smoothstep(0.83, 0.69, s_v)
            golden_lift = 1.0 + 0.16 * hackle_zone * (0.55 + 0.45 * light_tip)
            golden_tint = (
                1.0 + 0.14 * hackle_zone,
                1.0 + 0.12 * hackle_zone,
                1.0 - 0.13 * hackle_zone,
            )
            body_depth = 1.0 - 0.07 * (1.0 - hackle_zone) * smoothstep(0.75, 0.45, s_v)
            if s_v > 0.74:
                face_soft = smoothstep(0.74, 0.88, s_v)
                c = lerp_col(c, (0.98, 0.95, 0.90, 1.0), face_soft * 0.20)

            return mul_col(c, clamp(feather_shade * feather_var * lacing_accent * golden_lift * body_depth * (0.94 + 0.07 * n1), 0.54, 1.22), golden_tint)

        # Smooth teardrop wings with 3 sculpted scalloped layers (harmonious tone, crisp sculpted scallops!):
        elif tg in ("wing_l", "wing_r"):
            lid_norm = fv_s[vi]  # 0.0=Layer 1, 0.5=Layer 2, 1.0=Layer 3
            # Strong soft shadow tucked inside each sculpted scallop crease + bright sunlit scalloped lip!
            step_ao = 0.68 + 0.32 * smoothstep(0.06, 0.44, t_tip)
            lip_lift = 1.0 + 0.14 * smoothstep(0.56, 0.88, t_tip)
            # Crisp darker scalloped lower edge right along the lip of each layer!
            edge_rim = 1.0 - 0.26 * smoothstep(0.84, 0.99, t_tip)
            # Highlight each individual sculpted scallop dome softly!
            sc_mod = 0.94 + 0.12 * t_var
            c = lerp_col((0.76, 0.74, 0.75, 1.0), (0.97, 0.95, 0.93, 1.0), up_w * 0.52 + t_tip * 0.48)
            if 0.25 < lid_norm < 0.75:
                # Subtle warm honey-chestnut richness on Layer 2 coverts (zero harsh neon stripe!)
                layer_bal = 1.04
                warm_t = (1.03, 1.02, 0.95)
            elif lid_norm >= 0.75:
                layer_bal = 1.14
                warm_t = (1.02, 1.00, 0.98)
            else:
                layer_bal = 0.96
                warm_t = (1.00, 0.99, 0.97)
            return mul_col(c, clamp(step_ao * lip_lift * edge_rim * sc_mod * layer_bal * (0.94 + 0.06 * n1), 0.50, 1.18), warm_t)

        # Compact fan tail (7 broad smooth blended feathers):
        else:
            root_ao = 0.86 + 0.14 * smoothstep(0.0, 0.40, t_tip)
            tip_sheen = 1.0 + 0.15 * smoothstep(0.55, 0.98, t_tip)
            vane_mid = 1.0 - 0.08 * abs(fv_ca[vi] - 0.5) * 2.0
            tone_v = 0.94 + 0.14 * t_var
            c = lerp_col((0.84, 0.80, 0.80, 1.0), (1.00, 0.99, 0.96, 1.0), t_tip * 0.58 + up_w * 0.42)
            return mul_col(c, clamp(root_ao * tip_sheen * vane_mid * tone_v * (0.94 + 0.08 * n1), 0.66, 1.20))

    paint_vertex_colors(obj, hen_vcol, pass_index=True)

    # --- 10. Armature (EXACT 17 bones preserved for full game compatibility!) ---
    bone_defs = [
        ("Root",      None,      (0.0, 0.0, 0.0),           (0.0, 0.08, 0.0),        0.0),
        ("Pelvis",    "Root",    (0.0, -0.025, 0.166),      (0.0,  0.045, 0.176),    0.0),
        ("Chest",     "Pelvis",  (0.0,  0.045, 0.176),      (0.0,  0.106, 0.222),    0.0),
        ("Neck_01",   "Chest",   (0.0,  0.106, 0.222),      (0.0,  0.124, 0.266),    0.0),
        ("Neck_02",   "Neck_01", (0.0,  0.124, 0.266),      (0.0,  0.140, 0.308),    0.0),
        ("Head",      "Neck_02", (0.0,  0.140, 0.308),      (0.0,  0.204, 0.308),    0.0),
        ("Tail",      "Pelvis",  (0.0, -0.128, 0.222),      (0.0, -0.236, 0.316),    0.0),
        ("Wing_L",    "Chest",   (-0.102, 0.056, 0.196),    (-0.116, -0.032, 0.184), 0.0),
        ("WingTip_L", "Wing_L",  (-0.116, -0.032, 0.184),   (-0.092, -0.132, 0.186), 0.0),
        ("Wing_R",    "Chest",   ( 0.102, 0.056, 0.196),    ( 0.116, -0.032, 0.184), 0.0),
        ("WingTip_R", "Wing_R",  ( 0.116, -0.032, 0.184),   ( 0.092, -0.132, 0.186), 0.0),
        ("Thigh_L",   "Pelvis",  (-0.049, -0.015, 0.128),   (-0.049, -0.024, 0.072), 0.0),
        ("Shin_L",    "Thigh_L", (-0.049, -0.024, 0.072),   (-0.049,  0.005, 0.010), 0.0),
        ("Foot_L",    "Shin_L",  (-0.049,  0.005, 0.010),   (-0.049,  0.052, 0.008), 0.0),
        ("Thigh_R",   "Pelvis",  ( 0.049, -0.015, 0.128),   ( 0.049, -0.024, 0.072), 0.0),
        ("Shin_R",    "Thigh_R", ( 0.049, -0.024, 0.072),   ( 0.049,  0.005, 0.010), 0.0),
        ("Foot_R",    "Shin_R",  ( 0.049,  0.005, 0.010),   ( 0.049,  0.052, 0.008), 0.0),
    ]
    arm_obj = build_armature("Hen", bone_defs)

    def hen_weight_fn(co: Vector, mname: str, tg: str):
        x, y, z = co.x, co.y, co.z
        if tg in ("eye", "comb", "beak") or mname in ("mat_eye", "mat_comb_wattle"):
            return {"Head": 1.0}
        if tg == "wing_l":
            t_tip = smoothstep(-0.008, -0.088, y)
            return {"Wing_L": 1.0 - t_tip, "WingTip_L": t_tip}
        if tg == "wing_r":
            t_tip = smoothstep(-0.008, -0.088, y)
            return {"Wing_R": 1.0 - t_tip, "WingTip_R": t_tip}
        if tg == "tail":
            t_t = smoothstep(-0.118, -0.158, y)
            return {"Pelvis": 1.0 - t_t, "Tail": t_t}
        if tg in ("leg_l", "leg_r"):
            sfx = "R" if tg == "leg_r" else "L"
            if z > 0.072:
                t_u = smoothstep(0.078, 0.116, z)
                return {"Pelvis": t_u * 0.65, f"Thigh_{sfx}": 1.0 - t_u * 0.65}
            elif z > 0.018:
                t_k = smoothstep(0.078, 0.064, z)
                return {f"Thigh_{sfx}": 1.0 - t_k, f"Shin_{sfx}": t_k}
            t_f = smoothstep(0.022, 0.010, z)
            return {f"Shin_{sfx}": 1.0 - t_f, f"Foot_{sfx}": t_f}
        if z > 0.288 and y > 0.090:
            t_hd = smoothstep(0.286, 0.314, z)
            return {"Neck_02": 1.0 - t_hd, "Head": t_hd}
        if z > 0.220 and y > 0.060:
            t_n = smoothstep(0.218, 0.294, z)
            if t_n < 0.5:
                f = t_n * 2.0
                return {"Chest": 1.0 - f, "Neck_01": f}
            f = (t_n - 0.5) * 2.0
            return {"Neck_01": 1.0 - f, "Neck_02": f}
        if y < -0.115 and z > 0.195:
            t_t = smoothstep(-0.115, -0.168, y) * 0.55
            return {"Pelvis": 1.0 - t_t, "Tail": t_t}
        t_c = smoothstep(-0.025, 0.075, y)
        return {"Pelvis": 1.0 - t_c, "Chest": t_c}

    assign_smooth_weights(
        obj, arm_obj, hen_weight_fn, smooth_iters=3,
        rigid_mats=("mat_eye", "mat_comb_wattle"),
        vert_tags=vert_tags,
        isolated_tags=("wing_l", "wing_r", "tail"),
    )

    rest_heads = {b.name: b.head_local.copy() for b in arm_obj.data.bones}
    rest_tails = {b.name: b.tail_local.copy() for b in arm_obj.data.bones}
    l_leg1 = (rest_tails["Thigh_L"] - rest_heads["Thigh_L"]).length
    l_leg2 = (rest_tails["Shin_L"] - rest_heads["Shin_L"]).length

    def pose_hen(
        pelvis_off: Vector, pelvis_rot, chest_rot, neck1_rot, neck2_rot, head_rot,
        tail_rot,
        wing_spread_rad: float, wing_elev_rad: float, wing_tip_lag_rad: float,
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

        for sfx, x_sign in (("L", -1.0), ("R", 1.0)):
            if abs(wing_spread_rad) < 1e-4 and abs(wing_elev_rad) < 1e-4:
                set_bone_world_rotation(arm_obj, f"Wing_{sfx}", Vector(), (0.0, 0.0, 0.0), wm)
                set_bone_world_rotation(arm_obj, f"WingTip_{sfx}", Vector(), (0.0, 0.0, 0.0), wm)
            else:
                rz_open = Matrix.Rotation(x_sign * wing_spread_rad, 4, "Z")
                rx_pitch = Matrix.Rotation(0.14 * clamp(wing_spread_rad, 0.0, 1.0), 4, "X")
                ry_lift = Matrix.Rotation(-x_sign * wing_elev_rad, 4, "Y")
                w1_rot = ry_lift @ rx_pitch @ rz_open
                set_bone_world_matrix_rot(
                    arm_obj, f"Wing_{sfx}",
                    Vector((0.014 * x_sign * clamp(wing_spread_rad, 0.0, 1.0), 0.0, 0.004 * clamp(wing_spread_rad, 0.0, 1.0))),
                    w1_rot, wm,
                )
                rz_tip = Matrix.Rotation(x_sign * (0.20 * clamp(wing_spread_rad, 0.0, 1.0)), 4, "Z")
                ry_tip = Matrix.Rotation(-x_sign * wing_tip_lag_rad, 4, "Y")
                w2_rot = ry_tip @ rz_tip
                set_bone_world_matrix_rot(arm_obj, f"WingTip_{sfx}", Vector(), w2_rot, wm)

        pelvis_delta = wm["Pelvis"] @ arm_obj.data.bones["Pelvis"].matrix_local.inverted()
        for sfx, tgt, sw in (("L", foot_l_tgt, swing_l), ("R", foot_r_tgt, swing_r)):
            hp_w = pelvis_delta @ rest_heads[f"Thigh_{sfx}"]
            mid_l, end_l = solve_two_bone_ik(hp_w, tgt, l_leg1, l_leg2, Vector((0.0, -1.0, 0.05)))
            set_bone_world_direction(arm_obj, f"Thigh_{sfx}", hp_w, mid_l, wm, Vector((1.0, 0.0, 0.0)))
            set_bone_world_direction(arm_obj, f"Shin_{sfx}", mid_l, end_l, wm, Vector((1.0, 0.0, 0.0)))
            toe_z = -0.002 - 0.016 * math.sin(math.pi * sw)
            set_bone_world_direction(arm_obj, f"Foot_{sfx}", end_l, end_l + Vector((0.0, 0.046, toe_z)), wm, Vector((1.0, 0.0, 0.0)))

    rf_l = rest_heads["Foot_L"].copy()
    rf_r = rest_heads["Foot_R"].copy()

    # 11a. idle (2.4 s = 72 frames)
    def eval_hen_idle(u: float):
        ang = 2.0 * math.pi * u
        breath = math.sin(ang * 2.0)
        glance = math.sin(ang) * 0.28 + 0.10 * math.sin(ang * 3.0)
        tilt = math.sin(ang * 2.0 + 0.6) * 0.10
        pose_hen(
            pelvis_off=Vector((0.0, 0.0, 0.003 * breath)),
            pelvis_rot=(0.014 * breath, 0.0, 0.0), chest_rot=(0.016 * breath, 0.0, 0.0),
            neck1_rot=(0.024 * math.sin(ang), 0.0, glance * 0.30), neck2_rot=(-0.016 * math.sin(ang), 0.0, glance * 0.30),
            head_rot=(0.032 * math.sin(ang * 2.0), tilt, glance * 0.48), tail_rot=(0.06 * breath, 0.0, 0.04 * math.sin(ang)),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_lag_rad=0.0,
            foot_l_tgt=rf_l, foot_r_tgt=rf_r,
        )

    bake_action(arm_obj, "idle", 72, eval_hen_idle)

    # 11b. walk (0.80 s = 24 frames, v_walk = 0.40 m/s, zero foot-slide!)
    HEN_WALK_SPEED = 0.40
    HEN_WALK_T = 0.80
    HEN_DUTY = 0.60
    HEN_STANCE_LEN = HEN_WALK_SPEED * HEN_WALK_T * HEN_DUTY

    def eval_hen_walk(u: float):
        ang = 2.0 * math.pi * u
        bob = math.sin(ang * 2.0)
        sway = math.sin(ang)
        hbob = math.sin(ang * 2.0 - 0.55) + 0.22 * math.sin(ang * 4.0)
        fl, _, sw_l = foot_walk_trajectory(u, 0.00, rf_l, HEN_STANCE_LEN, HEN_DUTY, 0.034)
        fr, _, sw_r = foot_walk_trajectory(u, 0.50, rf_r, HEN_STANCE_LEN, HEN_DUTY, 0.034)
        pose_hen(
            pelvis_off=Vector((0.010 * sway, 0.0, 0.007 * bob - 0.006)),
            pelvis_rot=(0.034 * bob, 0.074 * sway, -0.052 * sway),
            chest_rot=(-0.022 * bob, -0.040 * sway, 0.032 * sway),
            neck1_rot=(-0.13 * hbob, 0.0, -0.03 * sway), neck2_rot=(0.11 * hbob, 0.0, -0.02 * sway),
            head_rot=(0.04 * hbob, 0.0, -0.03 * sway), tail_rot=(0.08 * bob, 0.0, 0.07 * sway),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_lag_rad=0.0,
            foot_l_tgt=fl, foot_r_tgt=fr, swing_l=sw_l, swing_r=sw_r,
        )

    bake_action(arm_obj, "walk", 24, eval_hen_walk)

    # 11c. peck (1.6 s = 48 frames): classic double-peck reaching cleanly down to the grass!
    def eval_hen_peck(u: float):
        p1 = math.exp(-(((u - 0.30) / 0.10) ** 2))
        p2 = math.exp(-(((u - 0.66) / 0.10) ** 2))
        env = smoothstep(0.03, 0.18, u) * (1.0 - smoothstep(0.80, 0.97, u))
        dip = clamp(0.42 * env + 0.68 * max(p1, p2), 0.0, 1.0)
        side_aim = 0.10 * p1 - 0.12 * p2
        pose_hen(
            pelvis_off=Vector((0.0, 0.014 * dip, -0.020 * dip)),
            pelvis_rot=(-0.54 * dip, 0.0, side_aim * 0.4), chest_rot=(-0.22 * dip, 0.0, side_aim * 0.3),
            neck1_rot=(-0.40 * dip, 0.0, side_aim * 0.4), neck2_rot=(-0.34 * dip, 0.0, side_aim * 0.3),
            head_rot=(-0.28 * dip, 0.0, side_aim * 0.3), tail_rot=(0.30 * dip, 0.0, 0.0),
            wing_spread_rad=0.0, wing_elev_rad=0.0, wing_tip_lag_rad=0.0,
            foot_l_tgt=rf_l, foot_r_tgt=rf_r,
        )

    bake_action(arm_obj, "peck", 48, eval_hen_peck)

    # 11d. flap (1.4 s = 42 frames): joyful smooth teardrop wing flap with zero flank clipping!
    def eval_hen_flap(u: float):
        env = smoothstep(0.05, 0.22, u) * (1.0 - smoothstep(0.76, 0.95, u))
        beat = math.sin(2.0 * math.pi * (u - 0.16) * 3.5) * env
        beat_lag = math.sin(2.0 * math.pi * (u - 0.16) * 3.5 - 0.55) * env
        puff = env * (0.012 + 0.006 * beat)
        spread = env * 0.86
        elev = 0.80 * env + 0.52 * beat
        tip_lag = 0.20 * (beat_lag - beat)
        pose_hen(
            pelvis_off=Vector((0.0, 0.0, puff)),
            pelvis_rot=(0.14 * env + 0.04 * beat, 0.0, 0.0), chest_rot=(0.12 * env + 0.04 * beat, 0.0, 0.0),
            neck1_rot=(0.06 * env - 0.03 * beat, 0.0, 0.0), neck2_rot=(0.04 * env, 0.0, 0.0),
            head_rot=(-0.08 * env - 0.03 * beat, 0.0, 0.0), tail_rot=(-0.18 * env - 0.10 * beat, 0.0, 0.0),
            wing_spread_rad=spread, wing_elev_rad=elev, wing_tip_lag_rad=tip_lag,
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
