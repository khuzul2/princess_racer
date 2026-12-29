#!/usr/bin/env python3
"""
tools/blender_mcp/bake_canonical_uv_masks.py

Deterministic Canonical Linear UV Mask & Undergarment Atlas Baker.
Reads assets/characters/princess_base/base_princess_cage.blend READ-ONLY and writes
lossless 8-bit linear PNGs into --out-dir (assets/characters/princess_base/masks):

  1. tex_face_sdf.png            (2048x2048 RGB)  Bilaterally symmetric Face Shadow SDF
  2. tex_face_makeup_rgba.png    (2048x2048 RGBA) R: Cheek blush (zero mouth bleed),
                                                  G: Eyeshadow, B: Confined inner-vermilion lip,
                                                  A: Micro-freckles + 2 beauty marks
  3. tex_lip_detail_rgba.png     (2048x2048 RGBA) R: Crisp anime mouth-slit genga ink line,
                                                  G: Lower-lip specular gloss pill,
                                                  B: Subtle under-lip shadow tick,
                                                  A: Upper Cupid's-bow rim highlight
  4. tex_body_zones_mask.png     (2048x2048 RGB)  Quantized 7-zone body occlusion ID*32
  5. tex_body_skin_mask.png      (2048x2048 RGB)  Legacy modesty mask (kept for compatibility)
  6. tex_body_clean_skin.png     (2048x2048 RGB)  Seamless ivory skin base + subtle anatomy shading
  7. tex_iris_mask_rgba.png      (1024x1024 RGBA) glTF V-aligned centered anime jewel iris mask
  8. tex_brow_styles_rgba.png    (2048x2048 RGBA) 4 crisp anime eyebrow styles
  9. tex_under_tops_atlas.png    (4096x2048 RGBA) 4x2 (1024^2) 4 Tanktops + 4 Tops
 10. tex_under_bottoms_atlas.png (4096x2048 RGBA) 4x2 (1024^2) 4 Shorts + 4 Panties

Usage:
  blender --background assets/characters/princess_base/base_princess_cage.blend \
    --python tools/blender_mcp/bake_canonical_uv_masks.py -- \
    --out-dir assets/characters/princess_base/masks --resolution 2048
"""

import sys
sys.dont_write_bytecode = True

import argparse
import json
import math
import os
import struct
import zlib

import bpy
import numpy as np
from mathutils import Vector

# ---------------------------------------------------------------------------
# Bit-exact 8-bit Linear PNG Writer (zero color-management distortion)
# ---------------------------------------------------------------------------

def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    chunk = chunk_type + data
    crc = zlib.crc32(chunk) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", crc)


def write_png_u8(path: str, arr: np.ndarray) -> None:
    """Write HxWxC uint8 array (C=3 RGB or C=4 RGBA) as lossless linear 8-bit PNG."""
    assert arr.dtype == np.uint8 and arr.ndim == 3 and arr.shape[2] in (3, 4)
    h, w, c = arr.shape
    color_type = 2 if c == 3 else 6  # 2=RGB, 6=RGBA
    ihdr = struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    raw = np.concatenate([np.zeros((h, 1), dtype=np.uint8), arr.reshape(h, w * c)], axis=1).tobytes()
    idat = zlib.compress(raw, level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Bake Canonical Linear UV Masks & Undergarment Atlases")
    parser.add_argument("--out-dir", required=True, help="Output masks directory")
    parser.add_argument("--resolution", type=int, default=2048, help="Square texture resolution")
    parser.add_argument("--bake-string-bikini-only", action="store_true", help="Only bake 2048x1024 tex_under_string_bikini_rgba.png")
    return parser.parse_args(argv)


def ss(edge0, edge1, x):
    """Vectorized GLSL smoothstep."""
    t = np.clip((x - edge0) / np.maximum(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------
# Fast Vectorized UV Triangle Rasterization & Nearest-Neighbor Dilation
# ---------------------------------------------------------------------------

def extract_mesh_triangles(mesh_obj, uv_name=None, mat_filter=None):
    """Extract triangulated UV coords, 3D positions, and polygon indices."""
    me = mesh_obj.data
    uv_layer = me.uv_layers.get(uv_name) if uv_name else me.uv_layers.active
    if uv_layer is None:
        uv_layer = me.uv_layers[0]
    mat_names = [s.material.name if s.material else "" for s in mesh_obj.material_slots]
    verts = me.vertices

    tris = []
    for poly in me.polygons:
        mn = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        if mat_filter is not None and mn not in mat_filter:
            continue
        l_indices = list(poly.loop_indices)
        v_indices = list(poly.vertices)
        for i in range(1, len(l_indices) - 1):
            l0, l1, l2 = l_indices[0], l_indices[i], l_indices[i + 1]
            v0, v1, v2 = v_indices[0], v_indices[i], v_indices[i + 1]
            uv0 = uv_layer.data[l0].uv
            uv1 = uv_layer.data[l1].uv
            uv2 = uv_layer.data[l2].uv
            p0 = verts[v0].co
            p1 = verts[v1].co
            p2 = verts[v2].co
            tris.append((
                (uv0.x, uv0.y), (uv1.x, uv1.y), (uv2.x, uv2.y),
                (p0.x, p0.y, p0.z), (p1.x, p1.y, p1.z), (p2.x, p2.y, p2.z),
                (v0, v1, v2), mn,
            ))
    return tris


def rasterize_uv_positions_window(tris, w: int, h: int, u0: float, u1: float, v0_gltf: float, v1_gltf: float):
    """
    Rasterize triangles into a cropped glTF UV window [u0..u1] x [v0_gltf..v1_gltf]
    at resolution (h, w), where row 0 = v0_gltf (top) and row h-1 = v1_gltf (bottom).
    """
    valid = np.zeros((h, w), dtype=bool)
    pos3d = np.zeros((h, w, 3), dtype=np.float32)

    inv_du = 1.0 / max(u1 - u0, 1e-6)
    inv_dv = 1.0 / max(v1_gltf - v0_gltf, 1e-6)
    sx = float(w - 1)
    sy = float(h - 1)

    for (bu0, bv0), (bu1, bv1), (bu2, bv2), p0, p1, p2, _, _ in tris:
        x0, y0 = (bu0 - u0) * inv_du * sx, ((1.0 - bv0) - v0_gltf) * inv_dv * sy
        x1, y1 = (bu1 - u0) * inv_du * sx, ((1.0 - bv1) - v0_gltf) * inv_dv * sy
        x2, y2 = (bu2 - u0) * inv_du * sx, ((1.0 - bv2) - v0_gltf) * inv_dv * sy

        min_x = max(0, int(math.floor(min(x0, x1, x2))))
        max_x = min(w - 1, int(math.ceil(max(x0, x1, x2))))
        min_y = max(0, int(math.floor(min(y0, y1, y2))))
        max_y = min(h - 1, int(math.ceil(max(y0, y1, y2))))
        if max_x < min_x or max_y < min_y:
            continue

        denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(denom) < 1e-8:
            continue
        inv_d = 1.0 / denom

        xs = np.arange(min_x, max_x + 1, dtype=np.float32)
        ys = np.arange(min_y, max_y + 1, dtype=np.float32)
        gx, gy = np.meshgrid(xs, ys)

        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) * inv_d
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) * inv_d
        w2 = 1.0 - w0 - w1

        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(inside):
            continue

        sub_v = valid[min_y : max_y + 1, min_x : max_x + 1]
        sub_p = pos3d[min_y : max_y + 1, min_x : max_x + 1]
        sub_v[inside] = True
        w0i, w1i, w2i = w0[inside], w1[inside], w2[inside]
        sub_p[inside, 0] = w0i * p0[0] + w1i * p1[0] + w2i * p2[0]
        sub_p[inside, 1] = w0i * p0[1] + w1i * p1[1] + w2i * p2[1]
        sub_p[inside, 2] = w0i * p0[2] + w1i * p1[2] + w2i * p2[2]

    return valid, pos3d


def rasterize_uv_positions(tris, res: int):
    """
    Rasterize triangles into PNG top-down glTF image space:
      row 0 = glTF UV.y = 0.0 (bl_v = 1.0)
      row res-1 = glTF UV.y = 1.0 (bl_v = 0.0)
    Returns valid (H,W bool) and pos3d (H,W,3 float32).
    """
    return rasterize_uv_positions_window(tris, res, res, 0.0, 1.0, 0.0, 1.0)


def dilate_nearest(data: np.ndarray, valid: np.ndarray, radius_px: int) -> np.ndarray:
    """Iterative 4-neighbor nearest-neighbor dilation (zero blur!)."""
    out = data.copy()
    mask = valid.copy()
    h, w = mask.shape
    for _ in range(radius_px):
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            src_y0 = max(0, -dy)
            src_y1 = min(h, h - dy)
            src_x0 = max(0, -dx)
            src_x1 = min(w, w - dx)
            dst_y0 = max(0, dy)
            dst_y1 = min(h, h + dy)
            dst_x0 = max(0, dx)
            dst_x1 = min(w, w + dx)

            src_m = mask[src_y0:src_y1, src_x0:src_x1]
            dst_m = mask[dst_y0:dst_y1, dst_x0:dst_x1]
            fill = src_m & (~dst_m)
            if np.any(fill):
                out[dst_y0:dst_y1, dst_x0:dst_x1][fill] = out[src_y0:src_y1, src_x0:src_x1][fill]
                dst_m[fill] = True
    return out


# ---------------------------------------------------------------------------
# Exact Jump-Flood Euclidean Distance Transform (pure NumPy)
# ---------------------------------------------------------------------------

def jfa_edt(binary_mask: np.ndarray) -> np.ndarray:
    """Compute Euclidean distance (in pixels) from False pixels to nearest True pixel."""
    h, w = binary_mask.shape
    inf = 1e9
    yy, xx = np.indices((h, w), dtype=np.int32)
    seed_y = np.where(binary_mask, yy, -100000).astype(np.int32)
    seed_x = np.where(binary_mask, xx, -100000).astype(np.int32)

    step = 1
    while step < max(h, w):
        step <<= 1
    step >>= 1

    steps = []
    while step >= 1:
        steps.append(step)
        step >>= 1
    steps.append(1)

    for s in steps:
        best_d2 = (seed_y - yy).astype(np.float32) ** 2 + (seed_x - xx).astype(np.float32) ** 2
        best_d2 = np.where(seed_y < -50000, inf, best_d2)
        best_y = seed_y.copy()
        best_x = seed_x.copy()

        for dy in (-s, 0, s):
            for dx in (-s, 0, s):
                if dy == 0 and dx == 0:
                    continue
                ny = np.clip(yy + dy, 0, h - 1)
                nx = np.clip(xx + dx, 0, w - 1)
                cy = seed_y[ny, nx]
                cx = seed_x[ny, nx]
                d2 = (cy - yy).astype(np.float32) ** 2 + (cx - xx).astype(np.float32) ** 2
                d2 = np.where(cy < -50000, inf, d2)
                better = d2 < best_d2
                best_d2 = np.where(better, d2, best_d2)
                best_y = np.where(better, cy, best_y)
                best_x = np.where(better, cx, best_x)

        seed_y = best_y
        seed_x = best_x

    dist2 = (seed_y - yy).astype(np.float32) ** 2 + (seed_x - xx).astype(np.float32) ** 2
    dist2 = np.where(seed_y < -50000, float(h * h + w * w), dist2)
    return np.sqrt(dist2)


def upsample_bilinear(img: np.ndarray, target_res: int) -> np.ndarray:
    """Fast vectorized bilinear upsampling of 2D float32 array to (target_res, target_res)."""
    sh, sw = img.shape
    if sh == target_res and sw == target_res:
        return img
    ys = np.linspace(0.0, sh - 1.0, target_res, dtype=np.float32)
    xs = np.linspace(0.0, sw - 1.0, target_res, dtype=np.float32)
    y0 = np.floor(ys).astype(np.int32)
    x0 = np.floor(xs).astype(np.int32)
    y1 = np.minimum(y0 + 1, sh - 1)
    x1 = np.minimum(x0 + 1, sw - 1)
    wy = (ys - y0)[:, None]
    wx = (xs - x0)[None, :]

    top = img[y0[:, None], x0[None, :]] * (1.0 - wx) + img[y0[:, None], x1[None, :]] * wx
    bot = img[y1[:, None], x0[None, :]] * (1.0 - wx) + img[y1[:, None], x1[None, :]] * wx
    return top * (1.0 - wy) + bot * wy


# ---------------------------------------------------------------------------
# 1. Bake tex_face_sdf.png
# ---------------------------------------------------------------------------

def bake_face_sdf(arm_obj, face_obj, face_valid, face_pos, res: int, out_path: str):
    """
    Sweeps 32 directional light yaw angles [0..180 deg] over a curved anime
    virtual-spheroid + nose-bridge wedge + cheekbone/brow relief normal proxy.
    """
    sdf_work_res = 512
    tris = extract_mesh_triangles(face_obj, uv_name="UV0_Face", mat_filter={"mat_face"})
    valid_lo, pos_lo = rasterize_uv_positions(tris, sdf_work_res)
    valid_hi = face_valid

    bones = arm_obj.data.bones
    eye_l = bones["Eye_L"].head_local
    eye_r = bones["Eye_R"].head_local
    head_p = bones["Head"].head_local
    eye_z = 0.5 * (eye_l.z + eye_r.z)

    pts = pos_lo[valid_lo]
    cy = float(np.percentile(pts[:, 1], 15))
    cz = float(eye_z - 0.010)
    rx, ry, rz = 0.072, 0.084, 0.096

    px = pos_lo[:, :, 0]
    py = pos_lo[:, :, 1] - cy
    pz = pos_lo[:, :, 2] - cz
    ax = np.abs(px)
    front_w = np.clip((py - 0.020) / 0.045, 0.0, 1.0)

    nx = px / (rx * rx)
    ny = py / (ry * ry)
    nz = pz / (rz * rz)

    # Gentle lower-nose-tip-only relief (eliminates giant 3 cm nose-bridge shadow streak!)
    nose_cands = pts[(np.abs(pts[:, 0]) < 0.012) & (pts[:, 2] < eye_z - 0.008) & (pts[:, 2] > eye_z - 0.050)]
    nose_tip_z = float(nose_cands[np.argmax(nose_cands[:, 1]), 2]) if len(nose_cands) > 0 else (eye_z - 0.034)
    nose_z_center = nose_tip_z + 0.002
    nose_w = (
        np.exp(-0.5 * ((pos_lo[:, :, 2] - nose_z_center) / 0.008) ** 2)
        * np.exp(-0.5 * (px / 0.009) ** 2)
        * front_w
    )
    nx = nx + np.sign(px) * nose_w * 9.0
    ny = ny + nose_w * 5.0

    cheek_w = (
        np.exp(-0.5 * ((pos_lo[:, :, 2] - (eye_z - 0.026)) / 0.022) ** 2)
        * np.exp(-0.5 * ((ax - 0.036) / 0.022) ** 2)
        * front_w
    )
    brow_w = (
        np.exp(-0.5 * ((pos_lo[:, :, 2] - (eye_z + 0.024)) / 0.024) ** 2)
        * np.exp(-0.5 * (ax / 0.058) ** 2)
        * front_w
    )
    chin_w = (
        np.exp(-0.5 * ((pos_lo[:, :, 2] - (head_p.z - 0.022)) / 0.018) ** 2)
        * np.exp(-0.5 * (ax / 0.028) ** 2)
        * front_w
    )
    ny = ny + cheek_w * 28.0 + brow_w * 12.0 + chin_w * 18.0
    nx = nx + np.sign(px) * cheek_w * 16.0

    n_len = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    nx /= n_len
    ny /= n_len
    nz /= n_len

    n_steps = 32
    accum = np.zeros((sdf_work_res, sdf_work_res), dtype=np.float32)
    soft_px = 12.0

    for k in range(n_steps):
        theta = math.pi * (k + 0.5) / n_steps
        lx = math.sin(theta)
        ly = math.cos(theta)
        lz = 0.14
        ll = math.sqrt(lx * lx + ly * ly + lz * lz)
        lx, ly, lz = lx / ll, ly / ll, lz / ll

        ndotl = nx * lx + ny * ly + nz * lz
        lit = (ndotl >= 0.0) & valid_lo
        shadow = (ndotl < 0.0) & valid_lo
        if not bool(np.any(lit)):
            continue
        if not bool(np.any(shadow)):
            accum += 1.0
            continue

        d_to_lit = jfa_edt(lit)
        d_to_shd = jfa_edt(shadow)
        sd = d_to_shd - d_to_lit
        frame = np.clip(0.5 + sd / (2.0 * soft_px), 0.0, 1.0)
        accum += frame

    sdf_lo = accum / float(n_steps)
    sdf_lo_pad = dilate_nearest(sdf_lo, valid_lo, radius_px=10)
    sdf_hi = upsample_bilinear(sdf_lo_pad, res)

    sdf_hi_pad = dilate_nearest(sdf_hi, valid_hi, radius_px=16)
    valid_padded = dilate_nearest(valid_hi.astype(np.uint8), valid_hi, radius_px=16) > 0
    sdf_hi_pad = np.where(valid_padded, sdf_hi_pad, 0.5)

    sdf_sym = 0.5 * (sdf_hi_pad + (1.0 - sdf_hi_pad[:, ::-1]))
    sdf_u8 = np.clip(np.round(sdf_sym * 255.0), 0, 255).astype(np.uint8)
    rgb = np.stack([sdf_u8, sdf_u8, sdf_u8], axis=-1)
    write_png_u8(out_path, rgb)

    f = sdf_u8.astype(np.float32) / 255.0
    comp_err = float(np.mean(np.abs((f + f[:, ::-1]) - 1.0)))
    print(f"[UV Bake] Wrote {out_path} ({res}x{res}), bilateral_comp_asym_err={comp_err:.6f}")
    return {"path": out_path, "bilateral_asym_err": round(comp_err, 6)}


# ---------------------------------------------------------------------------
# 2. Bake tex_face_makeup_rgba.png & tex_lip_detail_rgba.png
# ---------------------------------------------------------------------------

def _measure_face_landmarks(arm_obj, face_obj):
    bones = arm_obj.data.bones
    eye_l = bones["Eye_L"].head_local
    eye_r = bones["Eye_R"].head_local
    head_p = bones["Head"].head_local

    me = face_obj.data
    mat_names = [s.material.name if s.material else "" for s in face_obj.material_slots]
    iris_l_pts, iris_r_pts, mouth_pts, face_pts = [], [], [], []
    for poly in me.polygons:
        mn = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        if mn == "mat_eye_iris":
            for vi in poly.vertices:
                co = me.vertices[vi].co
                (iris_l_pts if co.x < 0.0 else iris_r_pts).append(co)
        elif mn == "mat_face_mouth":
            for vi in poly.vertices:
                mouth_pts.append(me.vertices[vi].co)
        elif mn == "mat_face":
            for vi in poly.vertices:
                face_pts.append(me.vertices[vi].co)

    el_c = sum(iris_l_pts, Vector()) / len(iris_l_pts) if iris_l_pts else eye_l
    er_c = sum(iris_r_pts, Vector()) / len(iris_r_pts) if iris_r_pts else eye_r
    eye_x = 0.5 * (abs(el_c.x) + abs(er_c.x))
    eye_z = 0.5 * (el_c.z + er_c.z)
    eye_y = 0.5 * (el_c.y + er_c.y)

    if mouth_pts:
        mp = np.array([(p.x, p.y, p.z) for p in mouth_pts], dtype=np.float32)
        front_m = mp[mp[:, 1] >= np.percentile(mp[:, 1], 80)]
        lip_z = float(np.mean(front_m[:, 2]))
        mouth_half_w = float(0.5 * (front_m[:, 0].max() - front_m[:, 0].min()))
    else:
        lip_z = eye_z - 0.059
        mouth_half_w = 0.0148

    if face_pts:
        fp = np.array([(p.x, p.y, p.z) for p in face_pts], dtype=np.float32)
        nose_tip_z = float(fp[np.argmax(fp[:, 1]), 2])
    else:
        nose_tip_z = eye_z - 0.034

    return {
        "head_p": head_p,
        "eye_x": float(eye_x),
        "eye_y": float(eye_y),
        "eye_z": float(eye_z),
        "nose_tip_z": float(nose_tip_z),
        "lip_z": float(lip_z),
        "mouth_half_w": float(mouth_half_w),
    }


def _eval_mouth_slit_z(ax: np.ndarray, lip_z: float, mouth_half_w: float) -> np.ndarray:
    """Gentle anime smile parting line: subtle Cupid dip at center, softly upturned tips."""
    u = np.clip(ax / max(mouth_half_w, 1e-4), 0.0, 1.0)
    return lip_z - 0.00050 * np.cos(math.pi * u) + 0.00115 * np.power(u, 2.2)


def _compute_lip_sdf_field(ax, dz, lip_half_w, max_up_h, max_lo_h, cupid_depth=0.28):
    """
    Smooth Signed-Distance Lip Cushion Field:
      1.0 at lip parting seam (dz = 0)
      0.50 at default petite lip border
      0.0 outside max plump lip bounds (max_up_h upper / max_lo_h lower)
    """
    h_u = np.clip(ax / max(lip_half_w, 1e-4), 0.0, 1.0)
    arch = (1.0 - cupid_depth) + cupid_depth * np.sin(math.pi * np.clip(ax / (lip_half_w * 0.62), 0.0, 1.0))
    lat_curve = np.sqrt(np.maximum(1.0 - h_u * h_u, 0.0))
    up_lim = np.maximum(max_up_h * arch * lat_curve, 1e-5)
    lo_lim = np.maximum(max_lo_h * lat_curve, 1e-5)
    d_v = np.where(dz >= 0.0, dz / up_lim, (-dz) / lo_lim)
    # Elliptical radial blend with horizontal taper so corners stay smooth and never square off
    d_norm = np.sqrt(d_v * d_v + np.power(h_u, 4.0) * 0.65)
    return np.clip(1.0 - d_norm, 0.0, 1.0)


def bake_face_makeup_and_lips(arm_obj, face_obj, face_tris, valid, pos, res: int, makeup_path: str, lip_detail_path: str):
    """
    Bakes TWO crisp linear RGBA masks on UV0_Face:
      1) tex_face_makeup_rgba.png (2048x2048 full UV0_Face):
         R: Rosy Apple blush (upper malar, 0 mouth bleed)
         G: Widened outer-wing anime upper-lid eyeshadow band (up to 8 mm above/outer of lash line)
         B: Smooth Signed-Distance Lip Cushion Field (0.0 outside max plump 4.8/6.2 mm, 0.50 default border, 1.0 slit)
         A: ~260 organic clustered anime sun-freckles in 3 alpha tiers (0.16..0.86) + 4 discrete beauty marks (0.98)
      2) tex_lip_detail_rgba.png (2048x1024 4x2 cropped Mouth-Window Atlas, 512x512/tile, gltf_u [0.36..0.64], gltf_v [0.66..0.86]):
         8 Base Mouth Styles (0: Classic Line, 1: Sweet Smile, 2: Playful Cat :3, 3: Ojou Rosebud,
                              4: Rival Smirk, 5: Soft Pout, 6: Cute Fang [Yaeba], 7: Glossy Plump):
         R: Crisp anime genga mouth-slit & fang-border ink (0..1)
         G: Style-specific SDF lip cushion (0..1, 0.5 = neutral border)
         B: 0.5 neutral; 0.0..0.42 = under-lip cel shadow tick; 0.58..1.0 = subtle Cupid's-bow upper rim highlight
         A: Crisp white Yaeba Canine Fang interior fill (1.0 on Style 6, 0.0 on all others)
    """
    lm = _measure_face_landmarks(arm_obj, face_obj)
    head_p = lm["head_p"]
    eye_x, eye_z = lm["eye_x"], lm["eye_z"]
    nose_tip_z = lm["nose_tip_z"]
    lip_z, mouth_half_w = lm["lip_z"], lm["mouth_half_w"]

    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    front_mask = np.clip((py - (head_p.y + 0.025)) / 0.038, 0.0, 1.0)
    mouth_front = np.clip((py - (head_p.y + 0.055)) / 0.022, 0.0, 1.0)

    # --- R: Soft wide circular anime cheek blush glow (strictly upper malar, ZERO mouth/chin bleed!) ---
    cheek_z = eye_z - 0.0235
    cheek_x = eye_x + 0.0040
    upper_malar_gate = ss(nose_tip_z + 0.002, nose_tip_z + 0.0085, pz)
    blush_cheek = np.exp(-0.5 * (((ax - cheek_x) / 0.0210) ** 2 + ((pz - cheek_z) / 0.0115) ** 2))
    blush_bridge = 0.22 * np.exp(-0.5 * ((px / 0.016) ** 2 + ((pz - (cheek_z + 0.004)) / 0.0075) ** 2))
    ch_r = np.clip((blush_cheek + blush_bridge) * upper_malar_gate * front_mask, 0.0, 1.0)

    # --- G: Soft upper + lower eyelid warm peach-rose eyeshadow wash ---
    outer_lift = 0.0048 * ss(eye_x - 0.004, eye_x + 0.020, ax)
    lid_z_curve = eye_z + 0.0120 + outer_lift
    eye_shadow_main = np.exp(-0.5 * (((ax - (eye_x + 0.0045)) / 0.0220) ** 2 + ((pz - lid_z_curve) / 0.0085) ** 2))
    eye_shadow_wing = 0.90 * np.exp(-0.5 * (((ax - (eye_x + 0.0165)) / 0.0115) ** 2 + ((pz - (eye_z + 0.0145)) / 0.0070) ** 2))
    lower_lid_wash = 0.52 * np.exp(-0.5 * (((ax - (eye_x + 0.002)) / 0.0175) ** 2 + ((pz - (eye_z - 0.0135)) / 0.0052) ** 2))
    ch_g = np.clip(np.maximum(np.maximum(eye_shadow_main, eye_shadow_wing) * 1.12, lower_lid_wash) * front_mask, 0.0, 1.0)

    # --- B: Smooth SDF lip cushion + soft upper-forehead/temple bangs cast-shadow band (strictly above eye_z + 0.030!) ---
    slit_z = _eval_mouth_slit_z(ax, lip_z, mouth_half_w)
    dz = pz - slit_z
    lip_sdf_b = _compute_lip_sdf_field(ax, dz, mouth_half_w * 0.94, 0.0048, 0.0062, cupid_depth=0.28) * mouth_front
    bangs_scallop = 0.0045 * np.sin(ax * 140.0)
    forehead_sh = (
        ss(eye_z + 0.030 + bangs_scallop, eye_z + 0.056 + bangs_scallop, pz)
        * (1.0 - ss(eye_z + 0.095, eye_z + 0.118, pz))
        * front_mask
    )
    ch_b = np.clip(np.maximum(lip_sdf_b, forehead_sh), 0.0, 1.0)

    # --- A: Crisp Flat-Topped Organic Clustered Anime Sun-Freckles (rad=2.2..4.0 px, 3 tiers) + 4 Beauty Marks (0.98) ---
    ch_a = np.zeros((res, res), dtype=np.float32)
    rng = np.random.default_rng(seed=20260415)
    scale_res = res / 2048.0

    def stamp_freckle_cluster_pool(zone_mask, target_count, alpha_lo, alpha_hi):
        zy, zx = np.where(zone_mask)
        if len(zy) == 0:
            return 0
        placed = 0
        centers = []
        min_cluster_sep2 = (18.0 * scale_res) ** 2
        perm = rng.permutation(len(zy))
        ptr = 0
        while placed < target_count and ptr < len(perm):
            idx_p = perm[ptr]
            ptr += 1
            cy0, cx0 = int(zy[idx_p]), int(zx[idx_p])
            if any((cy0 - oy) ** 2 + (cx0 - ox) ** 2 < min_cluster_sep2 for oy, ox in centers):
                continue
            centers.append((cy0, cx0))
            k_specks = int(rng.integers(2, 5))
            for s_i in range(k_specks):
                if placed >= target_count:
                    break
                ang_s = float(rng.uniform(0.0, 2.0 * math.pi))
                dist_s = 0.0 if s_i == 0 else float(rng.uniform(4.2, 10.5)) * scale_res
                cy_s = cy0 + math.sin(ang_s) * dist_s
                cx_s = cx0 + math.cos(ang_s) * dist_s
                rad_px = float(rng.uniform(2.2, 4.0)) * scale_res
                ecc = float(rng.uniform(0.80, 1.25))
                rot = float(rng.uniform(0.0, math.pi))
                peak = float(rng.uniform(alpha_lo, alpha_hi))
                r_int = int(math.ceil(rad_px * 1.45)) + 2
                y0, y1 = max(0, int(cy_s) - r_int), min(res, int(cy_s) + r_int + 1)
                x0, x1 = max(0, int(cx_s) - r_int), min(res, int(cx_s) + r_int + 1)
                yy, xx = np.ogrid[y0:y1, x0:x1]
                dy_s = yy - cy_s
                dx_s = xx - cx_s
                cr, sr = math.cos(rot), math.sin(rot)
                rx_s = (dx_s * cr + dy_s * sr) / max(rad_px * ecc, 1.0)
                ry_s = (-dx_s * sr + dy_s * cr) / max(rad_px / ecc, 1.0)
                d_norm = np.sqrt(rx_s * rx_s + ry_s * ry_s)
                # Flat-topped SDF core (100% plateau in inner 48% radius -> never washes out under GPU filter_linear!)
                core = 1.0 - ss(0.48, 1.0, d_norm)
                ch_a[y0:y1, x0:x1] = np.maximum(ch_a[y0:y1, x0:x1], np.clip(peak * core, 0.0, 0.87))
                placed += 1
        return placed

    # Curved nose-bridge saddle + upper malar cheek arcs
    saddle_z = nose_tip_z + 0.011 + 0.004 * np.exp(-((ax / 0.016) ** 2)) - 0.007 * ss(0.018, 0.062, ax)
    tier1_mask = valid & (front_mask > 0.55) & (ax < 0.032) & (np.abs(pz - saddle_z) < 0.009)
    tier2_mask = valid & (front_mask > 0.50) & (ax >= 0.018) & (ax < 0.056) & (np.abs(pz - (cheek_z + 0.001)) < 0.010)
    tier3_mask = valid & (front_mask > 0.42) & (ax >= 0.038) & (ax < 0.072) & (np.abs(pz - (cheek_z - 0.001)) < 0.013)

    n_t1 = stamp_freckle_cluster_pool(tier1_mask, 55, 0.82, 0.87)
    n_t2 = stamp_freckle_cluster_pool(tier2_mask, 85, 0.60, 0.66)
    n_t3 = stamp_freckle_cluster_pool(tier3_mask, 95, 0.37, 0.43)

    # 4 discrete beauty marks (0.98, flat-topped rad = 3.2 px) in distinct UV zones
    mole_specs = [
        ("under_left_eye", -eye_x - 0.008, eye_z - 0.017),
        ("under_right_eye", eye_x + 0.008, eye_z - 0.017),
        ("right_lower_lip", 0.017, lip_z - 0.010),
        ("left_cheekbone", -eye_x - 0.016, eye_z - 0.028),
    ]
    beauty_mark_uvs = {}
    valid_front = valid & (front_mask > 0.45)
    vfy, vfx = np.where(valid_front)
    if len(vfy) > 0:
        vf_px = px[vfy, vfx]
        vf_pz = pz[vfy, vfx]
        for m_name, mx_c, mz_c in mole_specs:
            best_i = int(np.argmin((vf_px - mx_c) ** 2 + (vf_pz - mz_c) ** 2))
            cy_m, cx_m = int(vfy[best_i]), int(vfx[best_i])
            beauty_mark_uvs[m_name] = {
                "gltf_u": round(float(cx_m) / float(res - 1), 5),
                "gltf_v": round(float(cy_m) / float(res - 1), 5),
            }
            m_rad_px = 3.2 * scale_res
            r_int = int(math.ceil(m_rad_px + 2.0))
            y0, y1 = max(0, cy_m - r_int), min(res, cy_m + r_int + 1)
            x0, x1 = max(0, cx_m - r_int), min(res, cx_m + r_int + 1)
            yy, xx = np.ogrid[y0:y1, x0:x1]
            dist = np.sqrt((yy - cy_m) ** 2 + (xx - cx_m) ** 2)
            m_val = 0.98 * (1.0 - ss(m_rad_px * 0.62, m_rad_px + 0.85, dist))
            ch_a[y0:y1, x0:x1] = np.maximum(ch_a[y0:y1, x0:x1], m_val)

    ch_r = np.where(valid, ch_r, 0.0)
    ch_g = np.where(valid, ch_g, 0.0)
    ch_b = np.where(valid, ch_b, 0.0)
    ch_a = np.where(valid, ch_a, 0.0)

    rgb_pad = dilate_nearest(np.stack([ch_r, ch_g, ch_b], axis=-1), valid, radius_px=16)
    rgba = np.zeros((res, res, 4), dtype=np.uint8)
    rgba[:, :, :3] = np.clip(np.round(rgb_pad * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 3] = np.clip(np.round(ch_a * 255.0), 0, 255).astype(np.uint8)
    write_png_u8(makeup_path, rgba)

    blush_below_nose_px = int(np.sum(valid & (pz < nose_tip_z + 0.0018) & (rgba[:, :, 0] > 2)))
    freckle_px = int(np.sum((rgba[:, :, 3] >= 38) & (rgba[:, :, 3] <= 220)))
    mole_px = int(np.sum(rgba[:, :, 3] >= 240))
    print(
        f"[UV Bake] Wrote {makeup_path} ({res}x{res}), freckles={n_t1+n_t2+n_t3} ({freckle_px}px), "
        f"moles=4 ({mole_px}px), blush_below_nose={blush_below_nose_px}"
    )

    # =========================================================================
    # 2) UPGRADED 4K tex_lip_detail_rgba.png (4096x2048 4x2 Cropped Mouth-Window Atlas)
    #    1024x1024 per tile covering gltf_u in [0.36..0.64], gltf_v in [0.66..0.86]
    # =========================================================================
    lip_u0, lip_u1 = 0.36, 0.64
    lip_v0, lip_v1 = 0.66, 0.86
    tw, th = 1024, 1024
    m_valid, m_pos = rasterize_uv_positions_window(face_tris, tw, th, lip_u0, lip_u1, lip_v0, lip_v1)
    mpx, mpy, mpz = m_pos[:, :, 0], m_pos[:, :, 1], m_pos[:, :, 2]
    max_x = np.abs(mpx)
    m_front = np.clip((mpy - (head_p.y + 0.055)) / 0.020, 0.0, 1.0)

    lip_atlas = np.zeros((th * 2, tw * 4, 4), dtype=np.uint8)
    mouth_style_names = [
        "classic_line",
        "sweet_smile",
        "playful_cat",
        "ojou_rosebud",
        "rival_smirk",
        "soft_pout",
        "cute_fang",
        "glossy_plump",
    ]
    lip_tile_stats = {}

    for idx in range(8):
        mw = mouth_half_w * 0.96
        u_abs = np.clip(max_x / max(mw, 1e-4), 0.0, 1.0)

        # Style-specific parting slit curve, width, SDF lip cushion, under-lip shadow, Cupid rim, and fang
        fang_ink = np.zeros((th, tw), dtype=np.float32)
        fang_fill = np.zeros((th, tw), dtype=np.float32)
        corner_ticks = np.zeros((th, tw), dtype=np.float32)
        shadow_depth = 0.38
        shadow_dz_off = -0.0046
        cupid_amp = 0.34

        if idx == 0:  # Classic Line
            slit = lip_z - 0.00045 * np.cos(math.pi * u_abs) + 0.00105 * np.power(u_abs, 2.2)
            mdz = mpz - slit
            lhh = 0.00050 * (0.52 + 0.48 * np.exp(-((max_x / 0.0032) ** 2)) + 0.38 * np.exp(-(((max_x - mw * 0.86) / 0.0020) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.86, 1.0, u_abs))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.92, 0.0046, 0.0060, 0.28)
        elif idx == 1:  # Sweet Smile
            slit = lip_z - 0.00080 * np.cos(math.pi * u_abs) + 0.00240 * np.power(u_abs, 2.0)
            mdz = mpz - slit
            lhh = 0.00052 * (0.58 + 0.42 * np.exp(-((max_x / 0.0035) ** 2)) + 0.42 * np.exp(-(((max_x - mw * 0.88) / 0.0022) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.90, 1.02, u_abs))
            # Cute outer dimple ticks
            dimp_d = np.sqrt(((max_x - mw * 1.03) / 0.00075) ** 2 + ((mpz - (lip_z + 0.0024)) / 0.00145) ** 2)
            corner_ticks = 0.72 * (1.0 - ss(0.65, 1.05, dimp_d))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.96, 0.0045, 0.0060, 0.26)
        elif idx == 2:  # Playful Cat :3 (crisp omega double-lobe genga line)
            slit = (
                lip_z
                + 0.00155 * np.exp(-((max_x / 0.0032) ** 2))
                - 0.00145 * np.exp(-(((max_x - 0.0056) / 0.0034) ** 2))
                + 0.00255 * np.power(u_abs, 2.6)
            )
            mdz = mpz - slit
            lhh = 0.00056 * (0.72 + 0.32 * np.exp(-((max_x / 0.0028) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.88, 1.0, u_abs))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.92, 0.0042, 0.0056, 0.34)
        elif idx == 3:  # Ojou Rosebud (petite narrow Cupid's-bow slit + plush center SDF)
            mw_r = mouth_half_w * 0.68
            u_r = np.clip(max_x / max(mw_r, 1e-4), 0.0, 1.0)
            slit = lip_z - 0.00055 * np.cos(math.pi * u_r) + 0.00075 * np.power(u_r, 2.0)
            mdz = mpz - slit
            lhh = 0.00052 * (0.62 + 0.40 * np.exp(-((max_x / 0.0025) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.82, 1.0, u_r))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw_r * 1.06, 0.0050, 0.0064, 0.36)
            cupid_amp = 0.42
        elif idx == 4:  # Rival Smirk (asymmetric right-lifted smirk x > 0)
            r_lift = 0.0030 * np.power(np.clip(mpx / max(mw, 1e-4), 0.0, 1.0), 1.8)
            l_flat = -0.0003 * np.power(np.clip(-mpx / max(mw, 1e-4), 0.0, 1.0), 1.8)
            slit = lip_z + r_lift + l_flat
            mdz = mpz - slit
            lhh = 0.00052 * (0.58 + 0.45 * ss(0.004, mw * 0.95, mpx))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.88, 1.02, u_abs))
            # Sharp smirk corner tick on right side (x > 0)
            sm_tick = np.sqrt(((mpx - mw * 0.96) / 0.0009) ** 2 + ((mpz - (lip_z + 0.0030)) / 0.0014) ** 2)
            corner_ticks = 0.78 * (1.0 - ss(0.65, 1.05, sm_tick))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.94, 0.0044, 0.0058, 0.25)
        elif idx == 5:  # Soft Pout (slightly downturned corners + pronounced under-lip pout shadow)
            slit = lip_z + 0.00065 * np.cos(math.pi * u_abs) - 0.00190 * np.power(u_abs, 2.0)
            mdz = mpz - slit
            lhh = 0.00054 * (0.68 + 0.35 * np.exp(-((max_x / 0.0032) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.84, 0.98, u_abs))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.88, 0.0048, 0.0066, 0.30)
            shadow_depth = 0.46
            shadow_dz_off = -0.0052
        elif idx == 6:  # Cute Fang (cheerful arc + crisp Yaeba Canine Fang at upper-right x ~ +0.0054)
            slit = lip_z - 0.00065 * np.cos(math.pi * u_abs) + 0.00210 * np.power(u_abs, 2.0)
            mdz = mpz - slit
            lhh = 0.00052 * (0.58 + 0.42 * np.exp(-((max_x / 0.0032) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.88, 1.0, u_abs))
            # Yaeba fang triangle hanging downward from upper lip slit at x_c = +0.0054
            fx_c = 0.0054
            f_slit_z = lip_z - 0.00065 * math.cos(math.pi * (fx_c / mw)) + 0.00210 * ((fx_c / mw) ** 2.0)
            f_h = 0.0029
            f_hw = 0.00145
            fy_rel = (f_slit_z - mpz) / f_h  # 0 at slit top -> 1 at fang tip
            fx_lim = f_hw * np.clip(1.0 - fy_rel, 0.0, 1.0)
            # Signed distance inside triangle
            d_side = np.abs(mpx - fx_c) - fx_lim
            d_top = -fy_rel * f_h
            d_bot = (fy_rel - 1.0) * f_h
            d_tri = np.maximum(np.maximum(d_side, d_top), d_bot)
            fang_fill = (1.0 - ss(-0.00016, 0.00016, d_tri)) * m_front
            # Crisp genga ink outline around the 2 lower edges of the fang
            fang_border = (1.0 - ss(0.00012, 0.00038, np.abs(d_tri))) * ss(-0.0002, 0.0004, f_slit_z - mpz)
            fang_ink = fang_border * m_front
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.94, 0.0044, 0.0058, 0.26)
        else:  # idx == 7: Glossy Plump (defined Cupid's M-arch + full plush lower cushion)
            slit = lip_z - 0.00060 * np.cos(math.pi * u_abs) + 0.00120 * np.power(u_abs, 2.2)
            mdz = mpz - slit
            lhh = 0.00054 * (0.60 + 0.45 * np.exp(-((max_x / 0.0034) ** 2)))
            slit_ink = (1.0 - ss(lhh - 0.00018, lhh + 0.00018, np.abs(mdz))) * (1.0 - ss(0.88, 1.0, u_abs))
            sdf = _compute_lip_sdf_field(max_x, mdz, mw * 0.98, 0.0052, 0.0068, 0.36)
            shadow_depth = 0.42
            shadow_dz_off = -0.0050
            cupid_amp = 0.44

        t_r = np.clip(np.maximum(np.maximum(slit_ink, corner_ticks), fang_ink) * m_front, 0.0, 1.0)
        t_g = np.clip(sdf * m_front, 0.0, 1.0)
        # B: 0.5 neutral; <0.46 under-lip cel shadow tick; >0.54 (up to 0.98) style-locked twin anime wet-lip gloss highlight!
        tick_d = np.sqrt((mpx / 0.0020) ** 2 + ((mpz - (lip_z + shadow_dz_off)) / 0.00055) ** 2)
        under_tick = (1.0 - ss(0.35, 1.15, tick_d)) * m_front
        # Style-locked primary glossy anime pill (width ~3.6 mm, height ~1.2 mm) nestled 1.7 mm below each style's exact slit(x)
        pill_cx = 0.0022 if idx == 3 else (0.0042 if idx == 2 else (0.0036 if idx == 4 else 0.0031))
        pill_rx = 0.0014 if idx == 3 else 0.0018
        pill_d = np.sqrt(((mpx - pill_cx) / pill_rx) ** 2 + ((mdz + 0.00175) / 0.00060) ** 2)
        gloss_pill = 1.0 - ss(0.55, 1.05, pill_d)
        # Companion crisp pinpoint sparkle dot (rad ~0.65 mm) on opposite side of lower lip
        dot_cx = -0.0019 if idx == 3 else -0.0026
        dot_d = np.sqrt(((mpx - dot_cx) / 0.00065) ** 2 + ((mdz + 0.00160) / 0.00055) ** 2)
        gloss_dot = 0.95 * (1.0 - ss(0.52, 1.04, dot_d))
        # Subtle 0.22 Cupid's upper-rim glint
        cupid_rim_z = slit + 0.0024 * (0.72 + 0.28 * np.sin(math.pi * np.clip(max_x / 0.0062, 0.0, 1.0)))
        cupid_rim = 0.22 * (1.0 - ss(0.00016, 0.00036, np.abs(mpz - cupid_rim_z))) * (1.0 - ss(0.0038, 0.0062, max_x))
        # Strictly zero gloss where slit_ink > 0.25 or fang_fill > 0.1
        gloss_clear = np.where((slit_ink <= 0.25) & (fang_fill <= 0.10), 1.0, 0.0)
        gloss_hi = np.clip(np.maximum(np.maximum(gloss_pill, gloss_dot), cupid_rim) * gloss_clear * m_front, 0.0, 1.0)
        t_b = np.clip(0.5 - shadow_depth * under_tick + 0.48 * gloss_hi, 0.0, 1.0)
        t_a = np.clip(fang_fill, 0.0, 1.0)

        tile_u8 = _finalize_tile(m_valid, t_r, t_g, t_b, t_a, dilate_px=6)
        col, row = idx % 4, idx // 4
        lip_atlas[row * th : (row + 1) * th, col * tw : (col + 1) * tw] = tile_u8
        lip_tile_stats[mouth_style_names[idx]] = {
            "tile": idx,
            "slit_ink_px": int(np.sum(tile_u8[:, :, 0] > 64)),
            "sdf_core_px": int(np.sum(tile_u8[:, :, 1] > 128)),
            "fang_px": int(np.sum(tile_u8[:, :, 3] > 128)),
        }

    write_png_u8(lip_detail_path, lip_atlas)
    print(f"[UV Bake] Wrote {lip_detail_path} ({tw*4}x{th*2}, 4x2 cropped mouth-window atlas)")

    makeup_metrics = {
        "path": makeup_path,
        "freckle_count": n_t1 + n_t2 + n_t3,
        "freckle_px": freckle_px,
        "mole_px": mole_px,
        "blush_below_nose_px": blush_below_nose_px,
        "beauty_mark_uvs": beauty_mark_uvs,
    }
    lip_metrics = {
        "path": lip_detail_path,
        "width": tw * 4,
        "height": th * 2,
        "tile_w": tw,
        "tile_h": th,
        "gltf_uv_window": {"u_min": lip_u0, "u_max": lip_u1, "v_min": lip_v0, "v_max": lip_v1},
        "styles": lip_tile_stats,
    }
    return makeup_metrics, lip_metrics


def bake_face_features_atlas(arm_obj, face_obj, face_tris, out_path: str):
    """
    Bakes UPGRADED 4K tex_face_features_atlas.png (4096x4096 4x2 cropped Front-Face Atlas,
    1024x2048 per tile, covering gltf_u in [0.18..0.82], gltf_v in [0.34..0.82]):
      R (Tiles 0..5): 6 Petite 3.0..5.5 mm Anime Nose-Tip Drop-Shadows (+X side; shader mirrors u -> 1-u)
      G (Tiles 0..5): 6 Dainty 1.8..6.0 mm Anime Nose Calligraphy Ticks (<0.45) & 1.6 mm Tip Luster Dot (>0.55; 0.5 neutral)
      B (Tiles 0..7): 8 Eye Styles — Iconic 0.75 mm Curved Futa-e Double-Eyelid Fold + Tapered Outer/Lower Lash Flicks
      A (Tiles 0..3): 4 Blush Styles (0: Rosy Apples, 1: Igari Across-Nose, 2: Royal Cheekbone, 3: Anime Slash-Lines)
    """
    lm = _measure_face_landmarks(arm_obj, face_obj)
    head_p = lm["head_p"]
    eye_x, eye_z = lm["eye_x"], lm["eye_z"]
    nose_tip_z = lm["nose_tip_z"]
    lip_z = lm["lip_z"]

    ff_u0, ff_u1 = 0.18, 0.82
    ff_v0, ff_v1 = 0.34, 0.82
    tw, th = 1024, 2048
    valid, pos = rasterize_uv_positions_window(face_tris, tw, th, ff_u0, ff_u1, ff_v0, ff_v1)
    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    front_mask = np.clip((py - (head_p.y + 0.032)) / 0.032, 0.0, 1.0)
    nose_front = np.clip((py - (head_p.y + 0.068)) / 0.020, 0.0, 1.0)

    eye_outer_x = eye_x + 0.0175
    eye_inner_x = eye_x - 0.0165
    eye_top_z = eye_z + 0.0115
    eye_bot_z = eye_z - 0.0110
    cheek_z = eye_z - 0.0235
    cheek_x = eye_x + 0.0045
    upper_malar_gate = ss(nose_tip_z + 0.002, nose_tip_z + 0.0085, pz)

    # =========================================================================
    # Precompute Watercolor Sun-Kissed Butterfly Freckle Envelopes & Blue-Noise Tiles (4, 5, 6, 7)
    # =========================================================================
    # Exclusion masks: strictly 0.0 inside eye sockets, nostrils, lips, and eyebrows
    d_eye_l = np.sqrt(((px + eye_x) / 0.022) ** 2 + ((pz - eye_z) / 0.0145) ** 2)
    d_eye_r = np.sqrt(((px - eye_x) / 0.022) ** 2 + ((pz - eye_z) / 0.0145) ** 2)
    eye_clear = ss(0.96, 1.22, np.minimum(d_eye_l, d_eye_r))
    nostril_clear = ss(0.0038, 0.0075, np.sqrt(((ax - 0.0045) / 1.25) ** 2 + (pz - (nose_tip_z - 0.0022)) ** 2))
    lip_clear = ss(0.0095, 0.0155, np.sqrt((px / 1.6) ** 2 + (pz - lip_z) ** 2))
    brow_clear = 1.0 - (ss(0.012, 0.018, ax) * (1.0 - ss(0.056, 0.064, ax)) * np.exp(-0.5 * ((pz - (eye_z + 0.031)) / 0.0065) ** 2))
    feature_clear = eye_clear * nostril_clear * lip_clear * brow_clear

    # Continuous curved butterfly saddle peaking on nose bridge & sweeping 3.5..5 mm below lower lids across cheekbones
    bridge_band = np.exp(-0.5 * ((px / 0.0165) ** 2 + ((pz - (nose_tip_z + 0.0145)) / 0.0105) ** 2))
    tip_apex_dip = 1.0 - 0.35 * np.exp(-0.5 * ((px / 0.0075) ** 2 + ((pz - (nose_tip_z + 0.0010)) / 0.0065) ** 2))
    # Cheek wing center follows curved arc below lower lid, sweeping smoothly out to |px| ~ 0.062
    cheek_arc_z = (eye_bot_z - 0.0115) - 0.0045 * np.clip((ax - 0.022) / 0.040, 0.0, 1.0)
    under_lid_guard = 1.0 - ss(eye_bot_z - 0.0050, eye_bot_z - 0.0025, pz) * ss(0.015, 0.026, ax)
    cheek_wings = np.exp(-0.5 * (((ax - 0.038) / 0.0245) ** 2 + ((pz - cheek_arc_z) / 0.0145) ** 2)) * under_lid_guard
    # Gentle smooth Gaussian tail downward toward mid-cheek & outward toward temples (ZERO hard cutoff!)
    butterfly_env = np.clip(np.maximum(bridge_band * 0.96, cheek_wings * 1.0) * tip_apex_dip * feature_clear * front_mask, 0.0, 1.0)

    # Pattern-specific envelopes:
    # Tile 4 (Pattern 1: Light Bridge & Inner Cheek Dusting)
    env_p1 = np.clip(butterfly_env * np.exp(-0.5 * (ax / 0.038) ** 2) * np.exp(-0.5 * ((pz - (nose_tip_z + 0.011)) / 0.015) ** 2), 0.0, 1.0)
    # Tile 5 (Pattern 2: Classic Sun-Kissed Butterfly)
    env_p2 = butterfly_env
    # Tile 6 (Pattern 3: Lush Meadow Freckles — wider cheeks + outer temples)
    meadow_wings = np.exp(-0.5 * (((ax - 0.046) / 0.030) ** 2 + ((pz - (cheek_arc_z - 0.003)) / 0.020) ** 2)) * under_lid_guard
    env_p3 = np.clip(np.maximum(butterfly_env, meadow_wings * 0.85) * tip_apex_dip * feature_clear * front_mask, 0.0, 1.0)

    # Tile 7 (A): Smooth airbrushed Sun-Kissed Peach/Apricot Saddle Veil
    saddle_veil = np.clip(
        (0.85 * bridge_band + 0.92 * np.exp(-0.5 * (((ax - 0.036) / 0.025) ** 2 + ((pz - cheek_arc_z) / 0.015) ** 2)) * under_lid_guard)
        * feature_clear * front_mask,
        0.0, 1.0,
    )

    def _bake_watercolor_freckle_tile(env_map, target_n, min_dist_m, seed_val, stray_n=0, write_hue_map=False):
        rng_f = np.random.default_rng(seed=seed_val)
        alpha_out = np.zeros((th, tw), dtype=np.float32)
        hue_num = np.zeros((th, tw), dtype=np.float32) if write_hue_map else None
        hue_den = np.zeros((th, tw), dtype=np.float32) if write_hue_map else None

        # Candidate valid pixels weighted by env_map
        cand_mask = valid & (env_map > 0.06)
        cy_arr, cx_arr = np.where(cand_mask)
        if len(cy_arr) == 0:
            return alpha_out, np.full((th, tw), 0.5, dtype=np.float32)

        weights = env_map[cy_arr, cx_arr].astype(np.float64)
        weights /= weights.sum()

        # Spatial hash grid in 3D (px, pz) for O(1) Blue-Noise minimum-distance enforcement
        cell = max(min_dist_m, 1e-4)
        min_d2 = min_dist_m * min_dist_m
        grid = {}
        accepted = []  # (iy, ix, fx, fz, env_val, is_stray)

        # Draw oversampled candidates and accept via Blue-Noise spatial hash
        n_draws = min(len(cy_arr), target_n * 24)
        picks = rng_f.choice(len(cy_arr), size=n_draws, replace=True, p=weights)
        for p_idx in picks:
            if len(accepted) >= target_n:
                break
            iy = int(cy_arr[p_idx])
            ix = int(cx_arr[p_idx])
            fx = float(px[iy, ix])
            fz = float(pz[iy, ix])
            gx = int(math.floor(fx / cell))
            gz = int(math.floor(fz / cell))
            too_close = False
            for dx_g in (-1, 0, 1):
                for dz_g in (-1, 0, 1):
                    bucket = grid.get((gx + dx_g, gz + dz_g))
                    if bucket:
                        for ox, oz in bucket:
                            if (fx - ox) * (fx - ox) + (fz - oz) * (fz - oz) < min_d2:
                                too_close = True
                                break
                    if too_close:
                        break
                if too_close:
                    break
            if too_close:
                continue
            grid.setdefault((gx, gz), []).append((fx, fz))
            accepted.append((iy, ix, fx, fz, float(env_map[iy, ix]), False))

        # Optional faint stray specks drifting onto upper forehead & chin (Tile 6 Lush Meadow)
        if stray_n > 0:
            stray_mask = (
                valid & (front_mask > 0.55) & (feature_clear > 0.85) & (ax < 0.055)
                & (((pz > eye_z + 0.036) & (pz < eye_z + 0.068)) | ((pz < lip_z - 0.012) & (pz > lip_z - 0.032) & (ax < 0.028)))
            )
            sy_arr, sx_arr = np.where(stray_mask)
            if len(sy_arr) > 0:
                s_picks = rng_f.choice(len(sy_arr), size=min(len(sy_arr), stray_n * 8), replace=False)
                s_added = 0
                for s_idx in s_picks:
                    if s_added >= stray_n:
                        break
                    iy, ix = int(sy_arr[s_idx]), int(sx_arr[s_idx])
                    fx, fz = float(px[iy, ix]), float(pz[iy, ix])
                    gx, gz = int(math.floor(fx / cell)), int(math.floor(fz / cell))
                    if any(
                        (fx - ox) ** 2 + (fz - oz) ** 2 < (0.0035 ** 2)
                        for dx_g in (-1, 0, 1) for dz_g in (-1, 0, 1)
                        for ox, oz in grid.get((gx + dx_g, gz + dz_g), ())
                    ):
                        continue
                    grid.setdefault((gx, gz), []).append((fx, fz))
                    accepted.append((iy, ix, fx, fz, 0.65, True))
                    s_added += 1

        # Stamp each organic pebble watercolor freckle directly in 3D (px, pz) metric space
        # Local UV pixel patch radius ~16 px (covers > 3.5 mm in 1024x2048 front-face window!)
        patch_r = 16
        for iy, ix, fx, fz, ev, is_stray in accepted:
            if is_stray:
                r_3d = float(rng_f.uniform(0.00050, 0.00090))
                peak = float(rng_f.uniform(0.15, 0.28))
            else:
                u_tier = float(rng_f.random())
                if u_tier < 0.72:
                    r_3d = float(rng_f.uniform(0.00045, 0.00080))
                    peak = float(rng_f.uniform(0.14, 0.34))
                elif u_tier < 0.94:
                    r_3d = float(rng_f.uniform(0.00080, 0.00125))
                    peak = float(rng_f.uniform(0.36, 0.62))
                else:
                    r_3d = float(rng_f.uniform(0.00115, 0.00155))
                    peak = float(rng_f.uniform(0.64, 0.86))
                # Modulate gently by butterfly saddle envelope (preserve visibility in outer feather)
                peak *= (0.35 + 0.65 * ev)

            p1 = float(rng_f.uniform(0.0, 2.0 * math.pi))
            p2 = float(rng_f.uniform(0.0, 2.0 * math.pi))
            hue_v = float(rng_f.uniform(0.20, 0.80))

            y0, y1 = max(0, iy - patch_r), min(th, iy + patch_r + 1)
            x0, x1 = max(0, ix - patch_r), min(tw, ix + patch_r + 1)
            dx_p = px[y0:y1, x0:x1] - fx
            dz_p = pz[y0:y1, x0:x1] - fz
            d_p = np.sqrt(dx_p * dx_p + dz_p * dz_p)
            theta_p = np.arctan2(dz_p, dx_p)
            r_theta = r_3d * (1.0 + 0.16 * np.cos(2.0 * theta_p + p1) + 0.10 * np.cos(3.0 * theta_p + p2))
            # Soft watercolor Gaussian/bell falloff (NO hard-edged binary disc!)
            val = peak * np.exp(-1.75 * np.power(d_p / np.maximum(r_theta, 1e-5), 1.75))
            val = np.where((d_p <= r_theta * 2.2) & valid[y0:y1, x0:x1], val, 0.0)
            alpha_out[y0:y1, x0:x1] = np.maximum(alpha_out[y0:y1, x0:x1], val)
            if write_hue_map:
                w_h = np.exp(-0.5 * (d_p / max(r_3d * 2.4, 0.0015)) ** 2)
                hue_num[y0:y1, x0:x1] += hue_v * w_h
                hue_den[y0:y1, x0:x1] += w_h

        alpha_out = np.clip(alpha_out * feature_clear * front_mask, 0.0, 0.92)
        if write_hue_map:
            hue_out = np.where(hue_den > 1e-4, hue_num / np.maximum(hue_den, 1e-4), 0.5)
            hue_out = np.clip(hue_out, 0.20, 0.80)
        else:
            hue_out = None
        return alpha_out, hue_out, len(accepted)

    freckle_t4, _, n_f4 = _bake_watercolor_freckle_tile(env_p1, 340, 0.00240, 20260501)
    freckle_t5, _, n_f5 = _bake_watercolor_freckle_tile(env_p2, 720, 0.00155, 20260502)
    freckle_t6, freckle_hue_t6, n_f6 = _bake_watercolor_freckle_tile(env_p3, 1150, 0.00115, 20260503, stray_n=25, write_hue_map=True)
    print(f"[UV Bake] Watercolor Blue-Noise Freckles baked: T4={n_f4}, T5={n_f5}, T6={n_f6} (+25 strays)")

    atlas = np.zeros((th * 2, tw * 4, 4), dtype=np.uint8)
    tile_stats = {}

    # Helper for iconic 0.75 mm curved anime futa-e double-eyelid crease line above upper lash
    u_eye = np.clip((ax - eye_inner_x) / max(eye_outer_x - eye_inner_x, 1e-4), 0.0, 1.0)
    futa_h_env = ss(0.02, 0.16, u_eye) * (1.0 - ss(0.84, 0.99, u_eye))

    def eval_futae(z_off=0.0036, arch_h=0.0022, tilt=0.0, hh=0.00038):
        z_f = eye_top_z + z_off + arch_h * np.sin(math.pi * np.power(u_eye, 0.92)) + tilt * (u_eye - 0.5)
        taper = hh * (0.45 + 0.55 * np.sin(math.pi * u_eye))
        return (1.0 - ss(taper * 0.55, taper * 1.25, np.abs(pz - z_f))) * futa_h_env

    for idx in range(8):
        r = np.zeros((th, tw), dtype=np.float32)
        g = np.full((th, tw), 0.5, dtype=np.float32)
        b = np.zeros((th, tw), dtype=np.float32)
        a = np.zeros((th, tw), dtype=np.float32)

        # --- R & G (Tiles 0..5): Dainty Benchmark Anime Noses (NO 25 mm tall bridge triangles!) ---
        if idx < 6:
            side_pos = ss(-0.0004, 0.0004, px)
            dz_n = pz - nose_tip_z
            # Crisp 1.6 mm nose-tip luster dot (common subtle catchlight in G > 0.55)
            hi_dot = 1.0 - ss(0.00045, 0.00095, np.sqrt(((px + 0.0005) / 1.05) ** 2 + ((dz_n - 0.0014) / 0.85) ** 2))
            if idx == 0:  # 0: Shojo Minimal Dot (1.8 mm pinpoint dot + petite 3.0 mm drop-shadow)
                d_sh = np.sqrt(((px - 0.0014) / 0.0018) ** 2 + ((dz_n + 0.0006) / 0.0018) ** 2)
                r = (1.0 - ss(0.55, 1.05, d_sh)) * side_pos * nose_front
                ink = 1.0 - ss(0.00038, 0.00088, np.sqrt((px - 0.0005) ** 2 + (dz_n + 0.0005) ** 2))
                g = np.clip(0.5 - 0.42 * ink * nose_front + 0.42 * hi_dot * nose_front, 0.0, 1.0)
            elif idx == 1:  # 1: Classic 3.2 mm Angled Tip Tick + petite 4.2 mm drop-shadow triangle
                t_s = np.clip((dz_n + 0.0018) / 0.0052, 0.0, 1.0)
                w_s = 0.0036 * (1.0 - t_s)
                r = ss(-0.0018, -0.0008, dz_n) * (1.0 - ss(0.0028, 0.0038, dz_n)) * (1.0 - ss(w_s - 0.0004, w_s + 0.0004, px)) * side_pos * nose_front
                # 3.2 mm angled calligraphy tip tick
                x_tick = 0.0008 - 0.0006 * np.clip((dz_n + 0.0014) / 0.0032, 0.0, 1.0)
                ink = (1.0 - ss(0.00024, 0.00052, np.abs(px - x_tick))) * ss(-0.0015, -0.0008, dz_n) * (1.0 - ss(0.0014, 0.0021, dz_n))
                g = np.clip(0.5 - 0.42 * ink * nose_front + 0.42 * hi_dot * nose_front, 0.0, 1.0)
            elif idx == 2:  # 2: Pixie Cute 2.6 mm Upturned Comma Tick + soft 3.6 mm rounded button shadow
                d_btn = np.sqrt(((px - 0.0018) / 0.0026) ** 2 + ((dz_n + 0.0004) / 0.0024) ** 2)
                r = (1.0 - ss(0.50, 1.05, d_btn)) * side_pos * nose_front
                # Upturned comma curve
                x_com = 0.0010 + 0.0007 * np.sin(math.pi * np.clip((dz_n + 0.0012) / 0.0026, 0.0, 1.0))
                ink = (1.0 - ss(0.00024, 0.00052, np.abs(px - x_com))) * ss(-0.0012, -0.0006, dz_n) * (1.0 - ss(0.0011, 0.0017, dz_n))
                g = np.clip(0.5 - 0.40 * ink * nose_front + 0.44 * hi_dot * nose_front, 0.0, 1.0)
            elif idx == 3:  # 3: Noble Refined 5.5 mm Slender Lower-Bridge + Tip Tick + 5.2 mm drop-shadow
                t_s = np.clip((dz_n + 0.0016) / 0.0064, 0.0, 1.0)
                w_s = 0.0038 * (1.0 - 0.80 * t_s)
                r = ss(-0.0016, -0.0006, dz_n) * (1.0 - ss(0.0040, 0.0052, dz_n)) * (1.0 - ss(w_s - 0.0004, w_s + 0.0004, px)) * side_pos * nose_front
                ink = (1.0 - ss(0.00022, 0.00048, np.abs(px - 0.0007))) * ss(-0.0014, -0.0006, dz_n) * (1.0 - ss(0.0036, 0.0044, dz_n))
                g = np.clip(0.5 - 0.40 * ink * nose_front + 0.40 * hi_dot * nose_front, 0.0, 1.0)
            elif idx == 4:  # 4: Valkyrie Sculpted 6.0 mm Angled Tip-and-Crest Tick + 5.5 mm sculpted shadow
                t_s = np.clip((dz_n + 0.0020) / 0.0068, 0.0, 1.0)
                w_s = 0.0042 * (1.0 - 0.72 * t_s) + 0.0010 * np.exp(-(((t_s - 0.55) / 0.25) ** 2))
                r = ss(-0.0020, -0.0008, dz_n) * (1.0 - ss(0.0042, 0.0054, dz_n)) * (1.0 - ss(w_s - 0.0004, w_s + 0.0004, px)) * side_pos * nose_front
                x_aq = 0.0009 + 0.0006 * np.exp(-(((dz_n - 0.0018) / 0.0018) ** 2))
                ink = (1.0 - ss(0.00024, 0.00050, np.abs(px - x_aq))) * ss(-0.0016, -0.0008, dz_n) * (1.0 - ss(0.0038, 0.0046, dz_n))
                g = np.clip(0.5 - 0.42 * ink * nose_front + 0.42 * hi_dot * nose_front, 0.0, 1.0)
            elif idx == 5:  # 5: Soft Natural Dainty Bilateral Nostril Dots + 4.0 mm soft tip-wing shadow
                d_wing = np.sqrt(((px - 0.0028) / 0.0032) ** 2 + ((dz_n + 0.0008) / 0.0025) ** 2)
                r = (1.0 - ss(0.45, 1.05, d_wing)) * side_pos * nose_front
                n_dot = 1.0 - ss(0.00032, 0.00072, np.sqrt(((ax - 0.0036) / 1.35) ** 2 + (dz_n + 0.0018) ** 2))
                g = np.clip(0.5 - 0.38 * n_dot * nose_front + 0.42 * hi_dot * nose_front, 0.0, 1.0)

        # --- B (Tiles 0..7): Iconic 0.75 mm Curved Futa-e Double-Eyelid Fold + Tapered Outer/Lower Lash Flicks ---
        ox = ax - eye_outer_x
        oz = pz - eye_z
        if idx == 0:  # 0: Classic Wing + gentle classic futa-e
            futae = eval_futae(0.0036, 0.0022, 0.0002, 0.00038)
            t_w = np.clip((ox + 0.003) / 0.0085, 0.0, 1.0)
            z_w = 0.0035 + 0.0038 * np.power(t_w, 1.4)
            hw = 0.00120 * (1.0 - 0.78 * t_w)
            wing = (1.0 - ss(hw - 0.00022, hw + 0.00022, np.abs(oz - z_w))) * ss(-0.0035, -0.0015, ox) * (1.0 - ss(0.0045, 0.0062, ox))
            b = np.clip(np.maximum(0.82 * futae, wing) * front_mask, 0.0, 1.0)
        elif idx == 1:  # 1: Shoujo Curled Lower Lash Dots + wide cute futa-e
            futae = eval_futae(0.0042, 0.0026, 0.0, 0.00036)
            t_w = np.clip((ox + 0.003) / 0.0075, 0.0, 1.0)
            z_w = 0.0030 + 0.0030 * t_w
            wing = (1.0 - ss(0.00065, 0.00110, np.abs(oz - z_w))) * ss(-0.003, -0.001, ox) * (1.0 - ss(0.0035, 0.0052, ox))
            dots = np.zeros((th, tw), dtype=np.float32)
            for dx_d, dz_d in ((-0.0095, -0.0112), (-0.0048, -0.0108), (-0.0005, -0.0096), (0.0032, -0.0076)):
                dd = np.sqrt(((ox - dx_d) / 0.00072) ** 2 + ((oz - dz_d) / 0.00130) ** 2)
                dots = np.maximum(dots, 1.0 - ss(0.60, 1.02, dd))
            b = np.clip(np.maximum(np.maximum(0.80 * futae, wing), dots) * front_mask, 0.0, 1.0)
        elif idx == 2:  # 2: Sharp Tsurime Cat-Wing + upturned sleek futa-e
            futae = eval_futae(0.0034, 0.0018, 0.0022, 0.00038)
            t_w = np.clip((ox + 0.004) / 0.0115, 0.0, 1.0)
            z_w = 0.0025 + 0.0072 * np.power(t_w, 1.25)
            hw = 0.00165 * (1.0 - 0.82 * t_w)
            wing = (1.0 - ss(hw - 0.00022, hw + 0.00022, np.abs(oz - z_w))) * ss(-0.0042, -0.0015, ox) * (1.0 - ss(0.0065, 0.0085, ox))
            b = np.clip(np.maximum(0.84 * futae, wing) * front_mask, 0.0, 1.0)
        elif idx == 3:  # 3: Sweet Tareme Droopy Outer Lashes + soft downward-curving futa-e
            futae = eval_futae(0.0038, 0.0022, -0.0018, 0.00036)
            t_w = np.clip((ox + 0.003) / 0.0085, 0.0, 1.0)
            z_w = 0.0020 - 0.0048 * np.power(t_w, 1.35)
            hw = 0.00130 * (1.0 - 0.72 * t_w)
            wing = (1.0 - ss(hw - 0.00022, hw + 0.00022, np.abs(oz - z_w))) * ss(-0.0035, -0.0015, ox) * (1.0 - ss(0.0042, 0.0060, ox))
            lashes = np.zeros((th, tw), dtype=np.float32)
            for dx_l, dz_l in ((-0.0045, -0.0108), (-0.0010, -0.0098), (0.0022, -0.0082)):
                dl = np.sqrt(((ox - dx_l) / 0.00065) ** 2 + ((oz - dz_l) / 0.00185) ** 2)
                lashes = np.maximum(lashes, 1.0 - ss(0.60, 1.02, dl))
            b = np.clip(np.maximum(np.maximum(0.80 * futae, wing), lashes) * front_mask, 0.0, 1.0)
        elif idx == 4:  # 4: Cool Jitome Horizontal Extended Liner + crisp straight horizontal futa-e
            futae = eval_futae(0.0030, 0.0005, 0.0, 0.00040)
            t_w = np.clip((ox + 0.006) / 0.0135, 0.0, 1.0)
            z_bar = 0.0042 + 0.0006 * t_w
            hw = 0.00150 * (1.0 - 0.72 * t_w)
            bar = (1.0 - ss(hw - 0.00022, hw + 0.00022, np.abs(oz - z_bar))) * ss(-0.006, -0.003, ox) * (1.0 - ss(0.0062, 0.0082, ox))
            b = np.clip(np.maximum(0.85 * futae, bar) * front_mask, 0.0, 1.0)
        elif idx == 5:  # 5: Fox Kitsune Sharp Inner+Outer Wing + sleek almond futa-e
            futae = eval_futae(0.0032, 0.0014, 0.0020, 0.00038)
            t_w = np.clip((ox + 0.004) / 0.0125, 0.0, 1.0)
            z_w = 0.0028 + 0.0056 * np.power(t_w, 1.2)
            hw = 0.00150 * (1.0 - 0.84 * t_w)
            out_w = (1.0 - ss(hw - 0.00022, hw + 0.00022, np.abs(oz - z_w))) * ss(-0.004, -0.0015, ox) * (1.0 - ss(0.0075, 0.0095, ox))
            ix = eye_inner_x - ax
            t_in = np.clip((ix + 0.001) / 0.0055, 0.0, 1.0)
            z_in = -0.0012 - 0.0022 * t_in
            in_w = (1.0 - ss(0.00032, 0.00078, np.abs(oz - z_in))) * ss(-0.0015, 0.0002, ix) * (1.0 - ss(0.0032, 0.0048, ix))
            b = np.clip(np.maximum(np.maximum(0.84 * futae, out_w), in_w) * front_mask, 0.0, 1.0)
        elif idx == 6:  # 6: Gyaru Spiky Lower Eyelashes + high glam futa-e
            futae = eval_futae(0.0044, 0.0024, 0.0008, 0.00040)
            t_w = np.clip((ox + 0.003) / 0.0105, 0.0, 1.0)
            z_w = 0.0032 + 0.0052 * t_w
            wing = (1.0 - ss(0.00085, 0.00140, np.abs(oz - z_w))) * ss(-0.0035, -0.001, ox) * (1.0 - ss(0.0055, 0.0075, ox))
            spikes = np.zeros((th, tw), dtype=np.float32)
            for sx_b, sz_b, ang_s in (
                (-0.0110, -0.0108, -1.65),
                (-0.0070, -0.0112, -1.45),
                (-0.0030, -0.0108, -1.25),
                (0.0008, -0.0095, -1.00),
                (0.0042, -0.0075, -0.75),
            ):
                dx_k, dz_k = ox - sx_b, oz - sz_b
                ca, sa = math.cos(ang_s), math.sin(ang_s)
                along = dx_k * ca + dz_k * sa
                perp = np.abs(-dx_k * sa + dz_k * ca)
                t_sp = np.clip(along / 0.0048, 0.0, 1.0)
                w_sp = 0.00100 * (1.0 - 0.88 * t_sp)
                sp = (1.0 - ss(w_sp - 0.00020, w_sp + 0.00020, perp)) * ss(-0.0004, 0.0004, along) * (1.0 - ss(0.0040, 0.0052, along))
                spikes = np.maximum(spikes, sp)
            b = np.clip(np.maximum(np.maximum(0.84 * futae, wing), spikes) * front_mask, 0.0, 1.0)
        else:  # 7: Fierce Sanpaku Sharp Double-Lid Crease & Wing
            futae = eval_futae(0.0038, 0.0025, 0.0014, 0.00044)
            t_w = np.clip((ox + 0.003) / 0.0100, 0.0, 1.0)
            z_w = 0.0032 + 0.0055 * t_w
            wing = (1.0 - ss(0.00080, 0.00135, np.abs(oz - z_w))) * ss(-0.0035, -0.001, ox) * (1.0 - ss(0.0052, 0.0070, ox))
            low_tick = (1.0 - ss(0.00042, 0.00085, np.abs(oz - (-0.0085 + 0.0025 * np.clip((ox + 0.004) / 0.008, 0.0, 1.0))))) * ss(-0.004, -0.001, ox) * (1.0 - ss(0.0025, 0.0045, ox))
            b = np.clip(np.maximum(np.maximum(0.92 * futae, wing), 0.80 * low_tick) * front_mask, 0.0, 1.0)

        # --- A (Tiles 0..3): 4 Blush Styles; (Tiles 4..6): 3 Watercolor Freckle Patterns; (Tile 7): Saddle Veil ---
        if idx == 0:  # 0: Rosy Cheek Apples
            a = np.exp(-0.5 * (((ax - cheek_x) / 0.0175) ** 2 + ((pz - cheek_z) / 0.0095) ** 2)) * upper_malar_gate * front_mask
        elif idx == 1:  # 1: Across-Nose Cute Igari Blush
            band_ig = np.exp(-0.5 * ((pz - (cheek_z + 0.0025)) / 0.0088) ** 2) * (1.0 - ss(eye_x + 0.014, eye_x + 0.028, ax))
            a = np.clip(band_ig * upper_malar_gate * front_mask, 0.0, 1.0)
        elif idx == 2:  # 2: Royal Cheekbone Sculpt (high diagonal aristocratic sweep toward temples)
            z_diag = cheek_z - 0.003 + 0.015 * np.clip((ax - (eye_x - 0.006)) / 0.036, 0.0, 1.0)
            sculpt = np.exp(-0.5 * ((pz - z_diag) / 0.0072) ** 2) * ss(eye_x - 0.010, eye_x + 0.002, ax) * (1.0 - ss(eye_x + 0.024, eye_x + 0.036, ax))
            a = np.clip(sculpt * upper_malar_gate * front_mask, 0.0, 1.0)
        elif idx == 3:  # 3: Anime Diagonal Blush Slash-Lines (soft base + 5 crisp /// lines)
            base_bl = 0.48 * np.exp(-0.5 * (((ax - cheek_x) / 0.0185) ** 2 + ((pz - cheek_z) / 0.0095) ** 2))
            dx_c = ax - cheek_x
            dz_c = pz - cheek_z
            sl_coord = dx_c * 0.82 - dz_c * 0.57
            sl_along = dx_c * 0.57 + dz_c * 0.82
            slashes = np.zeros((th, tw), dtype=np.float32)
            for off_s in (-0.0100, -0.0050, 0.0, 0.0050, 0.0100):
                d_line = np.abs(sl_coord - off_s)
                line_m = (1.0 - ss(0.00055, 0.00105, d_line)) * (1.0 - ss(0.0042, 0.0065, np.abs(sl_along)))
                slashes = np.maximum(slashes, line_m)
            a = np.clip((base_bl + 0.82 * slashes) * upper_malar_gate * front_mask, 0.0, 1.0)
        elif idx == 4:  # 4: Watercolor Freckles Pattern 1 — Light Bridge & Inner Cheek Dusting
            a = freckle_t4
        elif idx == 5:  # 5: Watercolor Freckles Pattern 2 — Classic Sun-Kissed Butterfly
            a = freckle_t5
        elif idx == 6:  # 6: Watercolor Freckles Pattern 3 — Lush Meadow + R = Per-Speck Hue Variation (0.2..0.8)
            a = freckle_t6
            r = freckle_hue_t6
        elif idx == 7:  # 7: Smooth Airbrushed Sun-Kissed Peach/Apricot Saddle Veil
            a = saddle_veil

        # For tex_face_features_atlas: G is 0.5-neutral; R is 0.5-neutral on Tile 6 (hue map) else 0.0; B, A default to 0.0!
        r_def = 0.5 if idx == 6 else 0.0
        tile_stack = np.stack([
            np.where(valid, np.clip(r, 0.0, 1.0), r_def),
            np.where(valid, np.clip(g, 0.0, 1.0), 0.5),
            np.where(valid, np.clip(b, 0.0, 1.0), 0.0),
            np.where(valid, np.clip(a, 0.0, 1.0), 0.0),
        ], axis=-1).astype(np.float32)
        tile_pad = dilate_nearest(tile_stack, valid, radius_px=6)
        tile_u8 = np.clip(np.round(tile_pad * 255.0), 0, 255).astype(np.uint8)
        col, row = idx % 4, idx // 4
        atlas[row * th : (row + 1) * th, col * tw : (col + 1) * tw] = tile_u8
        tile_stats[f"tile_{idx}"] = {
            "nose_shadow_px": int(np.sum(tile_u8[:, :, 0] > 64)),
            "nose_ink_px": int(np.sum(tile_u8[:, :, 1] < 108)),
            "lash_liner_px": int(np.sum(tile_u8[:, :, 2] > 64)),
            "blush_px": int(np.sum(tile_u8[:, :, 3] > 64)),
        }

    write_png_u8(out_path, atlas)
    print(f"[UV Bake] Wrote {out_path} ({tw*4}x{th*2}, 4x2 cropped front-face features atlas)")
    return {
        "path": out_path,
        "width": tw * 4,
        "height": th * 2,
        "tile_w": tw,
        "tile_h": th,
        "gltf_uv_window": {"u_min": ff_u0, "u_max": ff_u1, "v_min": ff_v0, "v_max": ff_v1},
        "tiles": tile_stats,
    }


# ---------------------------------------------------------------------------
# 3. Bake tex_body_zones_mask.png (Quantized 0..7 -> ID * 32)
# ---------------------------------------------------------------------------

def bake_body_zones(arm_obj, valid, pos, res: int, out_path: str):
    """Per-UV-pixel anatomical plane classification into exact quantized ID*32."""
    bones = arm_obj.data.bones
    neck_z = bones["Neck"].head_local.z - 0.008
    chest_waist_z = 0.5 * (bones["Chest"].head_local.z + bones["Spine"].head_local.z)
    pelvis_top_z = 0.955
    thigh_top_z = 0.800
    knee_z = 0.5 * (bones["LeftLowerLeg"].head_local.z + bones["RightLowerLeg"].head_local.z) - 0.020

    r_sh = bones["RightUpperArm"].head_local
    r_el = bones["RightLowerArm"].head_local
    r_wr = bones["RightHand"].head_local
    arm_dir = (r_wr - r_sh).normalized()
    arm_len_el = (r_el - r_sh).dot(arm_dir)
    arm_len_wr = (r_wr - r_sh).dot(arm_dir)

    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)

    dx = ax - abs(r_sh.x)
    dy = py - r_sh.y
    dz = pz - r_sh.z
    t_arm = dx * arm_dir.x + dy * arm_dir.y + dz * arm_dir.z
    perp2 = (dx - t_arm * arm_dir.x) ** 2 + (dy - t_arm * arm_dir.y) ** 2 + (dz - t_arm * arm_dir.z) ** 2
    is_arm = valid & (t_arm >= 0.020) & (ax >= 0.130) & (perp2 <= 0.105 ** 2)

    zone_id = np.zeros((res, res), dtype=np.uint8)
    zone_id = np.where(valid & (pz < knee_z), 7, zone_id)
    zone_id = np.where(valid & (pz >= knee_z) & (pz < thigh_top_z), 6, zone_id)
    zone_id = np.where(valid & (pz >= thigh_top_z) & (pz < pelvis_top_z), 3, zone_id)
    zone_id = np.where(valid & (pz >= pelvis_top_z) & (pz < chest_waist_z), 2, zone_id)
    zone_id = np.where(valid & (pz >= chest_waist_z) & (pz < neck_z), 1, zone_id)
    zone_id = np.where(valid & (pz >= neck_z), 0, zone_id)

    zone_id = np.where(is_arm & (t_arm < arm_len_el), 4, zone_id)
    zone_id = np.where(is_arm & (t_arm >= arm_len_el) & (t_arm < arm_len_wr - 0.012), 5, zone_id)
    zone_id = np.where(is_arm & (t_arm >= arm_len_wr - 0.012), 0, zone_id)

    zone_img = (zone_id * 32).astype(np.uint8)
    zone_pad = dilate_nearest(zone_img, valid, radius_px=8)

    invalid_px = int(np.sum(((zone_pad & 31) != 0) | (zone_pad > 224)))
    assert invalid_px == 0, f"Found {invalid_px} non-quantized pixels in body zones mask!"

    rgb = np.stack([zone_pad, zone_pad, zone_pad], axis=-1)
    write_png_u8(out_path, rgb)

    counts = {z: int(np.sum(zone_pad == z * 32)) for z in range(8)}
    print(f"[UV Bake] Wrote {out_path} ({res}x{res}), invalid_px={invalid_px}, zone_counts={counts}")
    return {"path": out_path, "invalid_px": invalid_px, "zone_counts": counts}


# ---------------------------------------------------------------------------
# 4. Bake tex_body_skin_mask.png (legacy compatibility) & tex_body_clean_skin.png
# ---------------------------------------------------------------------------

def bake_body_skin_mask(valid, pos, res: int, out_path: str):
    """Legacy modesty mask kept for backward compatibility with headless audits."""
    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    aa = 0.0025

    front_neck_z = 1.240 + 0.048 * np.clip(ax / 0.082, 0.0, 1.0) ** 2
    back_neck_z = 1.268 + 0.028 * np.clip(ax / 0.082, 0.0, 1.0) ** 2
    neck_z = np.where(py >= 0.0, front_neck_z, back_neck_z)
    armhole_x = np.where(pz < 1.18, 0.145, 0.145 - 0.052 * np.clip((pz - 1.18) / 0.11, 0.0, 1.0))

    bodice_f = (
        ss(0.952 - aa, 0.952 + aa, pz)
        * (1.0 - ss(neck_z - aa, neck_z + aa, pz))
        * (1.0 - ss(armhole_x - aa, armhole_x + aa, ax))
    )
    straps_f = (
        ss(1.235 - aa, 1.235 + aa, pz)
        * (1.0 - ss(1.385 - aa, 1.385 + aa, pz))
        * ss(0.058 - aa, 0.058 + aa, ax)
        * (1.0 - ss(0.086 - aa, 0.086 + aa, ax))
        * (1.0 - ss(0.080 - aa, 0.080 + aa, np.abs(py)))
    )
    shorts_f = (
        ss(0.785 - aa, 0.785 + aa, pz)
        * (1.0 - ss(0.955 - aa, 0.955 + aa, pz))
        * (1.0 - ss(0.22 - aa, 0.22 + aa, ax))
    )
    garment_f = np.where(valid, np.maximum(np.maximum(bodice_f, straps_f), shorts_f), 0.0).astype(np.float32)

    skin_u8 = np.clip(np.round((1.0 - garment_f) * 255.0), 0, 255).astype(np.uint8)
    skin_pad = dilate_nearest(skin_u8, valid, radius_px=8)
    write_png_u8(out_path, np.stack([skin_pad, skin_pad, skin_pad], axis=-1))

    garment_px = int(np.sum(skin_pad == 0))
    skin_px = int(np.sum(skin_pad == 255))
    print(f"[UV Bake] Wrote {out_path} ({res}x{res}), skin_px={skin_px}, garment_px={garment_px}")
    return {"path": out_path, "skin_px": skin_px, "garment_px": garment_px}


def bake_body_clean_skin(arm_obj, valid, pos, res: int, out_path: str):
    """
    Bakes pure, seamless neutral ivory-skin base (0.96, 0.93, 0.91) across 100% of UV0_Body
    matching mat_face neck seam identically, with subtle 3-4% anatomical collarbone, sternum,
    navel, scapula, and knee shading and ZERO white camisole or shorts.
    """
    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    front_w = ss(0.015, 0.055, py)
    back_w = ss(-0.010, -0.045, py)

    base_r = np.full((res, res), 0.96, dtype=np.float32)
    base_g = np.full((res, res), 0.93, dtype=np.float32)
    base_b = np.full((res, res), 0.91, dtype=np.float32)

    # 1) Collarbone (clavicle) gentle shadow hollow & soft ridge lift
    clav_z = 1.308 + 0.014 * np.clip((ax - 0.018) / 0.075, 0.0, 1.0)
    clav_x = ss(0.014, 0.028, ax) * (1.0 - ss(0.082, 0.102, ax))
    clav_dip = np.exp(-0.5 * ((pz - (clav_z + 0.008)) / 0.0075) ** 2) * clav_x * front_w
    clav_under = 0.65 * np.exp(-0.5 * ((pz - (clav_z - 0.009)) / 0.0085) ** 2) * clav_x * front_w
    clav_ridge = np.exp(-0.5 * ((pz - clav_z) / 0.0045) ** 2) * clav_x * front_w

    # 2) Subtle sternum / upper-bust contour
    sternum_sh = (
        np.exp(-0.5 * (px / 0.016) ** 2)
        * np.exp(-0.5 * ((pz - 1.210) / 0.036) ** 2)
        * front_w
    )

    # 3) Delicate navel dimple (x=0, z=0.998)
    navel_sh = (
        np.exp(-0.5 * ((px / 0.0038) ** 2 + ((pz - 0.998) / 0.0062) ** 2))
        * ss(0.065, 0.095, py)
    )

    # 4) Subtle dorsal spine groove & scapula hollows
    spine_sh = (
        np.exp(-0.5 * (px / 0.013) ** 2)
        * ss(0.96, 1.04, pz) * (1.0 - ss(1.26, 1.32, pz))
        * back_w
    )
    scap_sh = (
        np.exp(-0.5 * (((ax - 0.056) / 0.022) ** 2 + ((pz - 1.225) / 0.035) ** 2))
        * back_w
    )

    # 5) Subtle knee warmth / patella contour
    knee_z = 0.5 * (
        arm_obj.data.bones["LeftLowerLeg"].head_local.z
        + arm_obj.data.bones["RightLowerLeg"].head_local.z
    )
    knee_warm = (
        np.exp(-0.5 * (((ax - 0.060) / 0.028) ** 2 + ((pz - (knee_z + 0.010)) / 0.022) ** 2))
        * front_w
    )

    # Warm-rose anatomical shading (max 3.8% attenuation so skin stays seamless & luminous)
    ao = np.clip(
        0.036 * clav_dip
        + 0.022 * clav_under
        + 0.026 * sternum_sh
        + 0.040 * navel_sh
        + 0.028 * spine_sh
        + 0.020 * scap_sh,
        0.0, 0.045,
    )
    lift = 0.014 * clav_ridge
    warm = 0.024 * knee_warm

    # Fade anatomical shading to 0 right at the neck seam (z >= 1.335) for an invisible face/neck join
    neck_fade = 1.0 - ss(1.325, 1.345, pz)
    ao *= neck_fade
    lift *= neck_fade

    r = np.clip(base_r * (1.0 - ao * 0.72) + lift + warm * 0.15, 0.0, 1.0)
    g = np.clip(base_g * (1.0 - ao * 1.02) + lift - warm * 0.35, 0.0, 1.0)
    b = np.clip(base_b * (1.0 - ao * 1.06) + lift - warm * 0.30, 0.0, 1.0)

    rgb = np.stack([r, g, b], axis=-1).astype(np.float32)
    # Fill outside valid UV islands with exact neutral skin base, then 16px nearest dilation
    bg = np.array([0.96, 0.93, 0.91], dtype=np.float32)
    rgb = np.where(valid[:, :, None], rgb, bg[None, None, :])
    rgb_pad = dilate_nearest(rgb, valid, radius_px=16)

    rgb_u8 = np.clip(np.round(rgb_pad * 255.0), 0, 255).astype(np.uint8)
    write_png_u8(out_path, rgb_u8)
    print(f"[UV Bake] Wrote {out_path} ({res}x{res}), seamless clean ivory skin")
    return {
        "path": out_path,
        "resolution": res,
        "base_rgb_u8": [int(round(0.96 * 255)), int(round(0.93 * 255)), int(round(0.91 * 255))],
    }


# ---------------------------------------------------------------------------
# 5. Bake tex_iris_mask_rgba.png (1024x1024 linear RGBA in exact glTF UV space)
# ---------------------------------------------------------------------------

def bake_iris_mask_rgba(face_obj, out_path: str, iris_res: int = 1024):
    """
    Bakes 1024x1024 linear RGBA anime iris mask strictly aligned to glTF UVs:
      glTF UV = (bl_u, 1.0 - bl_v), row 0 = glTF V=0.0 (top), row H-1 = glTF V=1.0 (bottom).
    Channels:
      R: Smooth top-to-bottom crescent gradient (0.0 deep upper hood -> 0.45 mid -> 1.0 glowing lower U-crescent)
      G: Crisp dark center pupil (r < 0.28) + thick dark outer limbal ring (r in [0.83..1.0], thickened at top v<cv to [0.74..1.0])
      B: Crisp fine radial anime iris fibers + bright inner pupil-collar jewel ring (r in [0.29..0.38])
      A: Razor-sharp anime cornea catchlights (large upper-left glossy oval + small crisp lower-right counter-dot)
    """
    me = face_obj.data
    uv_layer = me.uv_layers.get("UV0_Face") or me.uv_layers[0]
    mat_names = [s.material.name if s.material else "" for s in face_obj.material_slots]
    iris_idx = [i for i, mn in enumerate(mat_names) if mn == "mat_eye_iris"]
    if not iris_idx:
        raise RuntimeError("mat_eye_iris not found on Princess_Face")
    mi = iris_idx[0]

    # Measure exact Left & Right iris glTF UV bounding boxes: (u, v_gltf) = (bl_u, 1.0 - bl_v)
    uvs_l, uvs_r = [], []
    for poly in me.polygons:
        if poly.material_index != mi:
            continue
        cx = sum(me.vertices[vi].co.x for vi in poly.vertices) / len(poly.vertices)
        for li in poly.loop_indices:
            uv = uv_layer.data[li].uv
            gltf_uv = (float(uv.x), float(1.0 - uv.y))
            (uvs_l if cx < 0.0 else uvs_r).append(gltf_uv)

    uvs_l = np.array(uvs_l, dtype=np.float32)
    uvs_r = np.array(uvs_r, dtype=np.float32)

    # PNG top-down glTF UV grid: row 0 = gltf_v 0.0 (TOP), row iris_res-1 = gltf_v 1.0 (BOTTOM)
    us = np.linspace(0.0, 1.0, iris_res, dtype=np.float32)
    vs = np.linspace(0.0, 1.0, iris_res, dtype=np.float32)
    gu, gv = np.meshgrid(us, vs)

    ch_r = np.zeros((iris_res, iris_res), dtype=np.float32)
    ch_g = np.zeros((iris_res, iris_res), dtype=np.float32)
    ch_b = np.zeros((iris_res, iris_res), dtype=np.float32)
    ch_a = np.zeros((iris_res, iris_res), dtype=np.float32)

    bounds_report = {}

    for side_name, uvs in (("left", uvs_l), ("right", uvs_r)):
        if len(uvs) == 0:
            continue
        u_min, u_max = float(uvs[:, 0].min()), float(uvs[:, 0].max())
        v_min, v_max = float(uvs[:, 1].min()), float(uvs[:, 1].max())
        cu = 0.5 * (u_min + u_max)
        cv = 0.5 * (v_min + v_max)
        ru = max(0.5 * (u_max - u_min), 1e-4)
        rv = max(0.5 * (v_max - v_min), 1e-4)

        bounds_report[side_name] = {
            "u_min": round(u_min, 5),
            "u_max": round(u_max, 5),
            "v_min": round(v_min, 5),
            "v_max": round(v_max, 5),
            "cu": round(cu, 5),
            "cv": round(cv, 5),
            "ru": round(ru, 5),
            "rv": round(rv, 5),
        }

        # Normalized iris coords: nu in [-1..1], nv in [-1..1] (-1 = TOP of eye, +1 = BOTTOM of eye)
        nu = (gu - cu) / ru
        nv = (gv - cv) / rv
        r = np.sqrt(nu * nu + nv * nv)
        ang = np.arctan2(nv, nu)
        in_iris = r <= 1.22

        # R: Smooth top-to-bottom crescent gradient (0.0 deep upper hood -> 0.45 mid -> 1.0 bright lower U-crescent)
        vert_grad = np.clip(0.45 + 0.50 * nv, 0.0, 1.0)
        lower_u = np.exp(-0.5 * (((r - 0.58) / 0.17) ** 2)) * ss(0.05, 0.58, nv)
        r_val = np.clip(vert_grad * 0.78 + lower_u * 0.62, 0.0, 1.0)

        # G: Crisp dark center pupil (r < 0.28) + thick dark outer limbal ring (0.83..1.0, top v<cv thickened to 0.74..1.0)
        pupil = 1.0 - ss(0.255, 0.285, r)
        top_weight = ss(0.10, -0.60, nv)  # 1.0 at top of iris (v < cv)
        limbal_inner = 0.83 - 0.09 * top_weight  # 0.74 at top, 0.83 at sides/bottom
        limbal = ss(limbal_inner - 0.025, limbal_inner + 0.025, r)
        g_val = np.clip(np.maximum(pupil, limbal), 0.0, 1.0)

        # B: Crisp fine radial anime iris fibers + bright inner pupil-collar jewel ring (r in [0.29..0.38])
        fibers = (
            0.50
            + 0.30 * np.cos(ang * 24.0)
            + 0.20 * np.cos(ang * 48.0 + 0.6)
        )
        mid_ring = ss(0.29, 0.34, r) * (1.0 - ss(0.76, 0.84, r))
        collar_ring = ss(0.275, 0.305, r) * (1.0 - ss(0.365, 0.405, r))
        b_val = np.clip(np.maximum(fibers * mid_ring * 0.82, collar_ring * 0.96), 0.0, 1.0)

        # A: Razor-sharp anime cornea catchlights (large upper-left oval + small crisp lower-right counter-dot)
        # Upper-left: nu < 0, nv < 0 (top-left in glTF UV!)
        hl_main_d = np.sqrt(((nu + 0.33) / 0.22) ** 2 + ((nv + 0.34) / 0.17) ** 2)
        hl_main = 1.0 - ss(0.86, 1.04, hl_main_d)
        # Lower-right counter-dot: nu > 0, nv > 0 (bottom-right in glTF UV!)
        hl_sub_d = np.sqrt(((nu - 0.34) / 0.085) ** 2 + ((nv - 0.29) / 0.085) ** 2)
        hl_sub = 1.0 - ss(0.82, 1.04, hl_sub_d)
        a_val = np.clip(np.maximum(hl_main, hl_sub), 0.0, 1.0)

        ch_r = np.where(in_iris, np.maximum(ch_r, r_val), ch_r)
        ch_g = np.where(in_iris, np.maximum(ch_g, g_val), ch_g)
        ch_b = np.where(in_iris, np.maximum(ch_b, b_val), ch_b)
        ch_a = np.where(in_iris, np.maximum(ch_a, a_val), ch_a)

    rgba = np.zeros((iris_res, iris_res, 4), dtype=np.uint8)
    rgba[:, :, 0] = np.clip(np.round(ch_r * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 1] = np.clip(np.round(ch_g * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 2] = np.clip(np.round(ch_b * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 3] = np.clip(np.round(ch_a * 255.0), 0, 255).astype(np.uint8)
    write_png_u8(out_path, rgba)

    active_px = int(np.sum(rgba[:, :, 0] > 10))
    print(f"[UV Bake] Wrote {out_path} ({iris_res}x{iris_res}), active_iris_px={active_px}, bounds={bounds_report}")
    return {
        "path": out_path,
        "resolution": iris_res,
        "active_iris_px": active_px,
        "gltf_uv_bounds": bounds_report,
    }


# ---------------------------------------------------------------------------
# 6. Bake tex_brow_styles_rgba.png (2048x2048 linear RGBA on UV0_Face)
# ---------------------------------------------------------------------------

def bake_brow_styles_rgba(arm_obj, face_obj, valid, pos, res: int, out_path: str):
    """4 crisp, vector-clean bilaterally symmetric anime eyebrow styles on UV0_Face."""
    bones = arm_obj.data.bones
    head_p = bones["Head"].head_local

    me = face_obj.data
    mat_names = [s.material.name if s.material else "" for s in face_obj.material_slots]
    iris_pts, brow_pts = [], []
    for poly in me.polygons:
        mn = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        if mn == "mat_eye_iris":
            for vi in poly.vertices:
                iris_pts.append(me.vertices[vi].co)
        elif mn == "mat_face_brow":
            for vi in poly.vertices:
                brow_pts.append(me.vertices[vi].co)

    eye_z = float(np.mean([c.z for c in iris_pts])) if iris_pts else bones["Eye_L"].head_local.z
    brow_base_z = float(np.mean([c.z for c in brow_pts])) if brow_pts else (eye_z + 0.030)

    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    front_mask = np.clip((py - (head_p.y + 0.035)) / 0.025, 0.0, 1.0)
    aa = 0.00075

    def eval_brow_curve(x_in, x_out, z_curve_fn, half_h_fn):
        u = np.clip((ax - x_in) / max(x_out - x_in, 1e-5), 0.0, 1.0)
        # Soft airbrushed inner brow head (alpha ramping 0.35 -> 1.0 over inner 25%) + razor-sharp tapered outer calligraphy tip
        inner_airbrush = 0.35 + 0.65 * ss(0.0, 0.25, u)
        h_mask = ss(x_in - aa * 2.4, x_in + aa * 2.2, ax) * (1.0 - ss(x_out - aa * 0.9, x_out + aa * 0.6, ax))
        zc = z_curve_fn(u)
        hh = half_h_fn(u)
        v_mask = 1.0 - ss(hh - aa * 0.85, hh + aa * 0.85, np.abs(pz - zc))
        return np.where(valid, h_mask * v_mask * inner_airbrush * front_mask, 0.0).astype(np.float32)


    ch_r = eval_brow_curve(
        x_in=0.015, x_out=0.056,
        z_curve_fn=lambda u: brow_base_z + 0.0038 * np.sin(math.pi * np.power(u, 0.85)) - 0.0018 * u * u,
        half_h_fn=lambda u: 0.0025 * (1.0 - 0.72 * np.power(u, 1.6)) * ss(0.0, 0.10, u) + 0.0005,
    )
    ch_g = eval_brow_curve(
        x_in=0.016, x_out=0.049,
        z_curve_fn=lambda u: brow_base_z + 0.0018 * np.sin(math.pi * u) - 0.0012 * u,
        half_h_fn=lambda u: 0.0056 * (1.0 - 0.48 * np.power(u, 1.8)) * (0.45 + 0.55 * ss(0.0, 0.14, u)) + 0.0008,
    )
    ch_b = eval_brow_curve(
        x_in=0.014, x_out=0.058,
        z_curve_fn=lambda u: brow_base_z + 0.0015 + 0.0068 * np.sin(math.pi * np.power(u, 0.78)) - 0.0045 * np.power(u, 2.2),
        half_h_fn=lambda u: 0.0016 * (1.0 - 0.72 * np.power(u, 1.5)) + 0.00045,
    )
    ch_a = eval_brow_curve(
        x_in=0.013, x_out=0.057,
        z_curve_fn=lambda u: brow_base_z - 0.0024 + 0.0076 * u,
        half_h_fn=lambda u: 0.0031 * (1.0 - 0.75 * np.power(u, 1.5)) + 0.00055,
    )

    rgba = np.zeros((res, res, 4), dtype=np.uint8)
    rgba[:, :, 0] = np.clip(np.round(ch_r * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 1] = np.clip(np.round(ch_g * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 2] = np.clip(np.round(ch_b * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 3] = np.clip(np.round(ch_a * 255.0), 0, 255).astype(np.uint8)
    write_png_u8(out_path, rgba)

    # Measure exact gltf_uv bounding boxes of Left (u >= 0.5, px < 0) and Right (u < 0.5, px > 0) eyebrows
    any_brow = np.any(rgba > 32, axis=-1)
    by_all, bx_all = np.where(any_brow)
    brow_uv_bounds = {}
    if len(by_all) > 0:
        bu_all = bx_all.astype(np.float32) / float(res - 1)
        bv_all = by_all.astype(np.float32) / float(res - 1)
        for side_name, mask_s in (("left", bu_all >= 0.5), ("right", bu_all < 0.5)):
            if np.any(mask_s):
                u_min, u_max = float(bu_all[mask_s].min()), float(bu_all[mask_s].max())
                v_min, v_max = float(bv_all[mask_s].min()), float(bv_all[mask_s].max())
                brow_uv_bounds[side_name] = {
                    "u_min": round(u_min, 5),
                    "u_max": round(u_max, 5),
                    "v_min": round(v_min, 5),
                    "v_max": round(v_max, 5),
                    "u_center": round(0.5 * (u_min + u_max), 5),
                    "v_center": round(0.5 * (v_min + v_max), 5),
                    "u_half_w": round(0.5 * (u_max - u_min), 5),
                    "v_half_h": round(0.5 * (v_max - v_min), 5),
                }

    counts = {
        "style0_royal_px": int(np.sum(rgba[:, :, 0] > 32)),
        "style1_thick_cute_px": int(np.sum(rgba[:, :, 1] > 32)),
        "style2_high_arch_px": int(np.sum(rgba[:, :, 2] > 32)),
        "style3_straight_confident_px": int(np.sum(rgba[:, :, 3] > 32)),
    }
    print(f"[UV Bake] Wrote {out_path} ({res}x{res}), {counts}, brow_uv_bounds={brow_uv_bounds}")
    return {"path": out_path, "resolution": res, "gltf_uv_bounds": brow_uv_bounds, **counts}


def bake_hair_strand_flow_rgba(out_path: str, flow_res: int = 1024):
    """
    Bakes NEW 1024x1024 lossless linear anime hair strand flow map (glTF UV: v=0 root -> v=1 tip):
      R: Multi-scale longitudinal strand ridge shading (0.68..1.0 across ~9 sub-clumps)
      G: Crisp per-clump stepped phase offset + chevron tilt (0..1 -> stepped zig-zag anime angel-ring!)
      B: Root ambient occlusion (0.55 at v=0 -> 0.90 at v=0.22) & warm tip translucency (0.90 -> 1.0 for v>0.78)
      A: ~7 razor-crisp anti-aliased root-to-tip inner strand ink lines (fading out cleanly at root & tip)
    """
    us = np.linspace(0.0, 1.0, flow_res, dtype=np.float32)
    vs = np.linspace(0.0, 1.0, flow_res, dtype=np.float32)  # row 0 = v=0 root, row H-1 = v=1 tip
    gu, gv = np.meshgrid(us, vs)

    clump_phase = gu * 9.0
    clump_frac = clump_phase - np.floor(clump_phase)
    ridge_major = np.power(np.sin(math.pi * clump_frac), 0.55)
    ridge_fine = 0.5 + 0.5 * np.cos(gu * 27.0 * 2.0 * math.pi)
    root_fade = ss(0.0, 0.08, gv)
    ch_r = np.clip(0.68 + 0.32 * (0.82 * ridge_major + 0.18 * ridge_fine) * (0.45 + 0.55 * root_fade), 0.68, 1.0)

    step_heights = np.array([0.22, 0.78, 0.40, 0.92, 0.28, 0.84, 0.36, 0.72, 0.48], dtype=np.float32)
    clump_idx = np.clip(np.floor(clump_phase).astype(np.int32), 0, 8)
    step_val = step_heights[clump_idx]
    chevron = 1.0 - 2.0 * np.abs(clump_frac - 0.5)
    ch_g = np.clip(0.68 * step_val + 0.32 * chevron, 0.0, 1.0)

    root_ao = 0.55 + 0.35 * ss(0.0, 0.22, gv)
    tip_trans = 0.10 * ss(0.78, 1.0, gv)
    ch_b = np.clip(root_ao + tip_trans, 0.0, 1.0)

    ink_lines = np.zeros((flow_res, flow_res), dtype=np.float32)
    v_env = ss(0.04, 0.12, gv) * (1.0 - ss(0.88, 0.96, gv))
    for u_line, w_line, wobble in (
        (0.111, 0.0028, 0.003),
        (0.222, 0.0034, -0.002),
        (0.333, 0.0038, 0.002),
        (0.444, 0.0026, -0.003),
        (0.556, 0.0030, 0.003),
        (0.667, 0.0038, -0.002),
        (0.889, 0.0030, 0.002),
    ):
        u_curve = u_line + wobble * np.sin(gv * math.pi * 2.0)
        d_u = np.abs(gu - u_curve)
        line_w = w_line * (0.45 + 0.55 * np.sin(math.pi * gv))
        ink_lines = np.maximum(ink_lines, (1.0 - ss(line_w * 0.45, line_w * 1.25, d_u)) * v_env)
    ch_a = np.clip(ink_lines, 0.0, 1.0)

    rgba = np.zeros((flow_res, flow_res, 4), dtype=np.uint8)
    rgba[:, :, 0] = np.clip(np.round(ch_r * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 1] = np.clip(np.round(ch_g * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 2] = np.clip(np.round(ch_b * 255.0), 0, 255).astype(np.uint8)
    rgba[:, :, 3] = np.clip(np.round(ch_a * 255.0), 0, 255).astype(np.uint8)
    write_png_u8(out_path, rgba)
    ink_px = int(np.sum(rgba[:, :, 3] > 64))
    print(f"[UV Bake] Wrote {out_path} ({flow_res}x{flow_res}), strand_ink_px={ink_px}")
    return {"path": out_path, "resolution": flow_res, "strand_ink_px": ink_px}


# ---------------------------------------------------------------------------
# 7. Bake 16 Styled Undergarments (2x 4096x2048 4x2 Linear RGBA Atlases)
# ---------------------------------------------------------------------------

def _bow_motif(u, v, scale_u=0.014, scale_v=0.008):
    """Crisp anime ribbon bow mask (2 loops + center knot + 2 dainty tails) in local (u, v)."""
    au = np.abs(u)
    knot = 1.0 - ss(0.0022, 0.0034, np.sqrt((u / 1.0) ** 2 + (v / 0.85) ** 2))
    loop_d = np.sqrt(((au - scale_u * 0.58) / (scale_u * 0.56)) ** 2 + ((v - 0.0005) / (scale_v * 0.72)) ** 2)
    loops = (1.0 - ss(0.80, 1.05, loop_d)) * ss(0.0012, 0.0032, au)
    tail_u = au - (0.0025 + np.maximum(-v, 0.0) * 0.42)
    tails = (
        (1.0 - ss(0.0016, 0.0026, np.abs(tail_u)))
        * ss(-scale_v * 1.9, -scale_v * 1.5, v)
        * (1.0 - ss(-0.001, 0.001, v))
    )
    return np.clip(np.maximum(np.maximum(knot, loops), tails), 0.0, 1.0)


def _lace_pattern(coord_a, coord_b, freq_a=360.0, freq_b=360.0):
    """Delicate eyelet/diamond sheer lace pattern returning alpha in [0.45..0.72]."""
    w1 = np.abs(np.sin(coord_a * freq_a + coord_b * freq_b))
    w2 = np.abs(np.sin(coord_a * freq_a - coord_b * freq_b))
    mesh = np.maximum(1.0 - ss(0.15, 0.35, w1), 1.0 - ss(0.15, 0.35, w2))
    return 0.44 + 0.30 * mesh


def _finalize_tile(valid, ch_r, ch_g, ch_b, ch_a, dilate_px: int = 6) -> np.ndarray:
    """Pack tile channels cleanly, dilate 6px inside tile bounds, return 1024x1024x4 uint8."""
    # Ensure detail channel B defaults to 0.5 neutral outside fabric
    r = np.where(valid, np.clip(ch_r, 0.0, 1.0), 0.0).astype(np.float32)
    g = np.where(valid, np.clip(ch_g, 0.0, 1.0), 0.0).astype(np.float32)
    b = np.where(valid, np.clip(ch_b, 0.0, 1.0), 0.5).astype(np.float32)
    a = np.where(valid, np.clip(ch_a, 0.0, 1.0), 0.0).astype(np.float32)
    stack = np.stack([r, g, b, a], axis=-1)
    padded = dilate_nearest(stack, valid, radius_px=dilate_px)
    return np.clip(np.round(padded * 255.0), 0, 255).astype(np.uint8)


def bake_undergarment_atlases(body_tris, tops_path: str, bottoms_path: str, tile_res: int = 1024):
    """
    Bakes two 4096x2048 (4 cols x 2 rows of 1024x1024 tiles) linear RGBA undergarment atlases:
      - tex_under_tops_atlas.png    (Row 0: 4 Tanktops, Row 1: 4 Tops)
      - tex_under_bottoms_atlas.png (Row 0: 4 Shorts,   Row 1: 4 Panties)
    Tile idx in [0..7] maps to col = idx % 4, row = idx // 4 (top row = 0, bottom row = 1).
    """
    valid, pos = rasterize_uv_positions(body_tris, tile_res)
    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    ang = np.arctan2(py, px)
    is_front = py >= 0.0
    aa = 0.0015  # Crisp 1.5 mm 3D anti-aliased fabric edge

    # Torso armhole boundary (keeps tops strictly on torso, zero arm bleed!)
    armhole_x = np.where(
        pz < 1.185,
        0.142,
        0.142 - 0.050 * np.clip((pz - 1.185) / 0.110, 0.0, 1.0),
    )
    in_torso = 1.0 - ss(armhole_x - aa, armhole_x + aa, ax)
    in_lower = (1.0 - ss(0.215 - aa, 0.215 + aa, ax)) * (1.0 - ss(1.085, 1.105, pz))

    def band(val, lo, hi):
        return ss(lo - aa, lo + aa, val) * (1.0 - ss(hi - aa, hi + aa, val))

    def seam_line(dist, half_w=0.0014):
        return 1.0 - ss(half_w * 0.45, half_w, np.abs(dist))

    # =========================================================================
    # ATLAS 1: TOPS (8 Styles: Row 0 = 4 Tanktops, Row 1 = 4 Tops)
    # =========================================================================
    tops_atlas = np.zeros((tile_res * 2, tile_res * 4, 4), dtype=np.uint8)
    top_names = [
        "royal_ribbed_camisole",
        "athletic_racerback_tank",
        "corset_bodice_tank",
        "ruffled_empire_slip_tank",
        "classic_lace_bralette",
        "sporty_cross_strap_crop",
        "royal_bandeau_wrap",
        "halter_lace_bustier",
    ]
    top_stats = {}

    for idx in range(8):
        r = np.zeros((tile_res, tile_res), dtype=np.float32)
        g = np.zeros((tile_res, tile_res), dtype=np.float32)
        b = np.full((tile_res, tile_res), 0.5, dtype=np.float32)
        a = np.zeros((tile_res, tile_res), dtype=np.float32)

        if idx == 0:
            # Tile 0 (0,0): Royal Ribbed Camisole
            sw_front = 1.228 + 0.022 * np.sin(math.pi * np.clip(ax / 0.076, 0.0, 1.0)) - 0.014 * np.exp(-((ax / 0.020) ** 2))
            sw_back = 1.242 + 0.010 * np.clip(ax / 0.080, 0.0, 1.0)
            neck_z = np.where(is_front, sw_front, sw_back)
            hem_z = 0.955
            bodice = ss(hem_z - aa, hem_z + aa, pz) * (1.0 - ss(neck_z - aa, neck_z + aa, pz)) * in_torso
            straps = band(pz, 1.222, 1.358) * band(ax, 0.060, 0.072) * (1.0 - ss(0.078 - aa, 0.078 + aa, np.abs(py)))
            # Scalloped sheer lace above sweetheart neckline
            scallop = 0.0045 * np.abs(np.sin(ax * 260.0))
            lace_band = (
                ss(neck_z - 0.003 - aa, neck_z - 0.003 + aa, pz)
                * (1.0 - ss(neck_z + 0.009 + scallop - aa, neck_z + 0.009 + scallop + aa, pz))
                * in_torso
            )
            lace_a = lace_band * _lace_pattern(px, pz, 420.0, 420.0)
            hem_trim = band(pz, hem_z, hem_z + 0.007) * bodice
            r = np.maximum(bodice, straps)
            g = np.clip(np.maximum(lace_band, np.maximum(straps * 0.85, hem_trim)), 0.0, 1.0)
            a = np.clip(np.maximum(r, lace_a), 0.0, 1.0)
            # Vertical rib-knit + dark ink seams
            rib = 0.13 * np.sin(ang * 96.0) * bodice
            ink = np.maximum(seam_line(pz - neck_z, 0.0018) * in_torso, seam_line(pz - (hem_z + 0.007), 0.0015) * bodice)
            b = np.clip(0.5 + rib - 0.30 * ink, 0.0, 1.0)

        elif idx == 1:
            # Tile 1 (1,0): Athletic Racerback Tank
            front_neck = 1.292 + 0.016 * (np.clip(ax / 0.075, 0.0, 1.0) ** 2)
            back_neck = 1.305 + 0.010 * (np.clip(ax / 0.075, 0.0, 1.0) ** 2)
            neck_z = np.where(is_front, front_neck, back_neck)
            # Cutaway racerback on back!
            racer_x = 0.036 + 0.088 * ss(1.295, 1.165, pz)
            arm_lim = np.where(is_front, armhole_x, np.minimum(armhole_x, racer_x))
            in_racer = 1.0 - ss(arm_lim - aa, arm_lim + aa, ax)
            hem_z = 0.960
            bodice = ss(hem_z - aa, hem_z + aa, pz) * (1.0 - ss(neck_z - aa, neck_z + aa, pz)) * in_racer
            shoulder_cap = band(pz, 1.288, 1.358) * band(ax, 0.048, 0.082) * (1.0 - ss(0.080 - aa, 0.080 + aa, np.abs(py)))
            base = np.maximum(bodice, shoulder_cap)
            # Sporty contrast piping around neck, armholes, and hem
            pipe_neck = band(pz, neck_z - 0.008, neck_z) * base
            pipe_arm = band(ax, arm_lim - 0.008, arm_lim) * bodice
            pipe_hem = band(pz, hem_z, hem_z + 0.012) * bodice
            g = np.clip(np.maximum(np.maximum(pipe_neck, pipe_arm), pipe_hem), 0.0, 1.0)
            r = base
            a = base
            ink = np.maximum(
                seam_line(pz - (hem_z + 0.012), 0.0015),
                np.maximum(seam_line(pz - (neck_z - 0.008), 0.0014), seam_line(ax - (arm_lim - 0.008), 0.0014)),
            ) * base
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 2:
            # Tile 2 (2,0): Corset Bodice Tank
            front_neck = 1.238 - 0.012 * np.exp(-((ax / 0.024) ** 2))
            back_neck = 1.250
            neck_z = np.where(is_front, front_neck, back_neck)
            hem_z = np.where(is_front, 0.966 - 0.036 * np.exp(-((ax / 0.048) ** 2)), 0.966)
            bodice = ss(hem_z - aa, hem_z + aa, pz) * (1.0 - ss(neck_z - aa, neck_z + aa, pz)) * in_torso
            straps = band(pz, 1.230, 1.358) * band(ax, 0.056, 0.082) * (1.0 - ss(0.080 - aa, 0.080 + aa, np.abs(py)))
            base = np.maximum(bodice, straps)
            # Front criss-cross ribbon lacing panel (|x| < 0.022, z in [0.985..1.215])
            in_panel = np.where(is_front, band(ax, 0.0, 0.022) * band(pz, 0.985, 1.215), 0.0)
            lace_x1 = 1.0 - ss(0.18, 0.38, np.abs(np.sin((pz - 0.985) * 95.0 + px * 115.0)))
            lace_x2 = 1.0 - ss(0.18, 0.38, np.abs(np.sin((pz - 0.985) * 95.0 - px * 115.0)))
            lacing = np.maximum(lace_x1, lace_x2) * in_panel
            panel_edge = seam_line(ax - 0.022, 0.0018) * np.where(is_front, band(pz, 0.980, 1.222), 0.0)
            # Structured princess seams & boning highlights
            p_seam = seam_line(ax - 0.054, 0.0017) * bodice
            boning_hi = seam_line(ax - 0.058, 0.0022) * bodice
            hem_trim = band(pz, hem_z, hem_z + 0.007) * bodice
            r = base
            g = np.clip(np.maximum(lacing, np.maximum(hem_trim, band(pz, neck_z - 0.006, neck_z) * bodice)), 0.0, 1.0)
            a = base
            ink = np.maximum(np.maximum(p_seam, panel_edge), seam_line(pz - (hem_z + 0.007), 0.0014) * bodice)
            b = np.clip(0.5 + 0.16 * boning_hi - 0.32 * ink, 0.0, 1.0)

        elif idx == 3:
            # Tile 3 (3,0): Ruffled Empire Slip Tank
            neck_z = np.where(is_front, 1.238 + 0.016 * (np.clip(ax / 0.075, 0.0, 1.0) ** 2), 1.248)
            hem_z = 0.955
            bodice = ss(hem_z - aa, hem_z + aa, pz) * (1.0 - ss(neck_z - aa, neck_z + aa, pz)) * in_torso
            straps = band(pz, 1.232, 1.358) * band(ax, 0.060, 0.073) * (1.0 - ss(0.078 - aa, 0.078 + aa, np.abs(py)))
            base = np.maximum(bodice, straps)
            # Empire underbust ribbon band (z=1.128) + dainty center front bow
            emp_band = band(pz, 1.122, 1.136) * bodice
            bow = np.where(is_front, _bow_motif(px, pz - 1.129, 0.016, 0.009), 0.0)
            # Scalloped eyelet lace hem
            scallop = 0.0045 * np.abs(np.sin(ang * 44.0))
            lace_hem = (
                ss(hem_z - 0.012 - scallop - aa, hem_z - 0.012 - scallop + aa, pz)
                * (1.0 - ss(hem_z + 0.004 - aa, hem_z + 0.004 + aa, pz))
                * in_torso
            )
            lace_a = lace_hem * _lace_pattern(px, pz, 380.0, 380.0)
            r = base
            g = np.clip(np.maximum(np.maximum(emp_band, bow), lace_hem), 0.0, 1.0)
            a = np.clip(np.maximum(base, lace_a), 0.0, 1.0)
            # Soft vertical gather folds below empire seam
            gathers = 0.16 * np.sin(ang * 42.0) * (1.0 - ss(1.115, 1.128, pz)) * bodice
            ink = np.maximum(seam_line(pz - 1.122, 0.0014), seam_line(pz - 1.136, 0.0014)) * bodice
            b = np.clip(0.5 + gathers - 0.28 * ink, 0.0, 1.0)

        elif idx == 4:
            # Tile 4 (0,1): Classic Lace Bralette (Top — bare midriff!)
            sw_front = 1.212 + 0.024 * np.sin(math.pi * np.clip(ax / 0.082, 0.0, 1.0)) - 0.018 * np.exp(-((ax / 0.020) ** 2))
            top_z = np.where(is_front, sw_front, 1.186)
            bot_z = np.where(is_front, 1.126, 1.134)
            cups = ss(bot_z - aa, bot_z + aa, pz) * (1.0 - ss(top_z - aa, top_z + aa, pz)) * in_torso
            straps = band(pz, 1.180, 1.358) * band(ax, 0.062, 0.072) * (1.0 - ss(0.078 - aa, 0.078 + aa, np.abs(py)))
            base = np.maximum(cups, straps)
            # Scalloped sheer lace upper cup trim + underbust band + center bow
            scallop = 0.0045 * np.abs(np.sin(ax * 250.0))
            lace_top = np.where(
                is_front,
                ss(top_z - 0.004 - aa, top_z - 0.004 + aa, pz)
                * (1.0 - ss(top_z + 0.010 + scallop - aa, top_z + 0.010 + scallop + aa, pz))
                * in_torso,
                0.0,
            )
            lace_a = lace_top * _lace_pattern(px, pz, 440.0, 440.0)
            under_band = band(pz, bot_z, bot_z + 0.010) * cups
            bow = np.where(is_front, _bow_motif(px, pz - 1.188, 0.014, 0.008), 0.0)
            r = base
            g = np.clip(np.maximum(np.maximum(lace_top, under_band), bow), 0.0, 1.0)
            a = np.clip(np.maximum(base, lace_a), 0.0, 1.0)
            ink = np.maximum(seam_line(pz - top_z, 0.0015), seam_line(pz - (bot_z + 0.010), 0.0014)) * cups
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 5:
            # Tile 5 (1,1): Sporty Cross-Strap Crop Top (Top — bare midriff!)
            front_top = 1.264 + 0.016 * (np.clip(ax / 0.075, 0.0, 1.0) ** 2)
            top_z = np.where(is_front, front_top, 1.185)
            bot_z = 1.116
            body_band = ss(bot_z - aa, bot_z + aa, pz) * (1.0 - ss(top_z - aa, top_z + aa, pz)) * in_torso
            front_straps = np.where(is_front, band(pz, 1.258, 1.358) * band(ax, 0.056, 0.078), 0.0)
            # X-cross back straps from shoulders (+-0.067, 1.345) crossing at (0, 1.245) to back band (-+0.052, 1.175)
            t_back = np.clip((pz - 1.175) / (1.345 - 1.175), 0.0, 1.0)
            x_diag1 = -0.052 + (0.067 + 0.052) * t_back
            x_diag2 = -x_diag1
            x_straps = np.where(
                (~is_front) & (pz >= 1.172) & (pz <= 1.355),
                np.maximum(
                    1.0 - ss(0.007 - aa, 0.007 + aa, np.abs(px - x_diag1)),
                    1.0 - ss(0.007 - aa, 0.007 + aa, np.abs(px - x_diag2)),
                ),
                0.0,
            )
            base = np.maximum(body_band, np.maximum(front_straps, x_straps))
            elastic = band(pz, bot_z, bot_z + 0.026) * body_band
            neck_pipe = np.where(is_front, band(pz, front_top - 0.007, front_top) * body_band, 0.0)
            r = base
            g = np.clip(np.maximum(np.maximum(elastic, neck_pipe), x_straps), 0.0, 1.0)
            a = base
            ink = np.maximum(seam_line(pz - (bot_z + 0.026), 0.0016), seam_line(pz - (bot_z + 0.013), 0.0012)) * body_band
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 6:
            # Tile 6 (2,1): Royal Bandeau Wrap (Strapless Top — bare midriff!)
            top_z = np.where(is_front, 1.238 - 0.008 * np.exp(-((ax / 0.026) ** 2)), 1.218)
            bot_z = np.where(is_front, 1.134, 1.142)
            wrap = ss(bot_z - aa, bot_z + aa, pz) * (1.0 - ss(top_z - aa, top_z + aa, pz)) * in_torso
            top_pipe = band(pz, top_z - 0.008, top_z) * wrap
            bot_pipe = band(pz, bot_z, bot_z + 0.008) * wrap
            r = wrap
            g = np.clip(np.maximum(top_pipe, bot_pipe), 0.0, 1.0)
            a = wrap
            # Center horizontal silk gather pleats + vertical center cinch seam
            pleats = np.where(
                is_front,
                0.18 * np.sin((pz - 1.186) * 460.0) * np.exp(-((ax / 0.055) ** 2)) * wrap,
                0.0,
            )
            cinch = np.where(is_front, seam_line(px, 0.0018) * wrap, 0.0)
            pipe_ink = np.maximum(seam_line(pz - (top_z - 0.008), 0.0014), seam_line(pz - (bot_z + 0.008), 0.0014)) * wrap
            b = np.clip(0.5 + pleats - 0.30 * np.maximum(cinch, pipe_ink), 0.0, 1.0)

        elif idx == 7:
            # Tile 7 (3,1): Halter Lace Bustier (Top — bare midriff!)
            top_z = np.where(is_front, 1.232 - 0.010 * np.exp(-((ax / 0.024) ** 2)), 1.184)
            bot_z = np.where(is_front, 1.112, 1.122)
            bustier = ss(bot_z - aa, bot_z + aa, pz) * (1.0 - ss(top_z - aa, top_z + aa, pz)) * in_torso
            # High halter straps angling inward from (+-0.056, 1.225) to collar (+-0.024, 1.326) + neck collar
            t_hal = np.clip((pz - 1.225) / (1.326 - 1.225), 0.0, 1.0)
            x_hal = 0.056 - 0.032 * t_hal
            halter_front = np.where(
                is_front & (pz >= 1.220) & (pz <= 1.334),
                1.0 - ss(0.008 - aa, 0.008 + aa, np.abs(ax - x_hal)),
                0.0,
            )
            collar = band(pz, 1.318, 1.336) * (1.0 - ss(0.068 - aa, 0.068 + aa, ax))
            base = np.maximum(bustier, np.maximum(halter_front, collar))
            # Sheer diamond-lace center keyhole/inset (|x| < 0.021, z in [1.158..1.218])
            key_d = np.abs(px) / 0.020 + np.abs(pz - 1.188) / 0.030
            keyhole = np.where(is_front, 1.0 - ss(0.88, 1.04, key_d), 0.0) * bustier
            lace_a = _lace_pattern(px, pz, 480.0, 480.0)
            under_band = band(pz, bot_z, bot_z + 0.013) * bustier
            r = np.clip(base * (1.0 - keyhole), 0.0, 1.0)
            g = np.clip(np.maximum(np.maximum(under_band, collar), keyhole), 0.0, 1.0)
            a = np.clip(np.where(keyhole > 0.5, lace_a * base, base), 0.0, 1.0)
            ink = np.maximum(seam_line(key_d - 0.96, 0.06) * np.where(is_front, bustier, 0.0), seam_line(pz - (bot_z + 0.013), 0.0015) * bustier)
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        tile_u8 = _finalize_tile(valid, r, g, b, a, dilate_px=6)
        col, row = idx % 4, idx // 4
        tops_atlas[row * tile_res : (row + 1) * tile_res, col * tile_res : (col + 1) * tile_res] = tile_u8
        top_stats[top_names[idx]] = {
            "tile": idx,
            "opaque_px": int(np.sum(tile_u8[:, :, 3] > 200)),
            "lace_px": int(np.sum((tile_u8[:, :, 3] > 60) & (tile_u8[:, :, 3] <= 200))),
            "trim_px": int(np.sum(tile_u8[:, :, 1] > 128)),
        }

    write_png_u8(tops_path, tops_atlas)
    print(f"[UV Bake] Wrote {tops_path} ({tile_res*4}x{tile_res*2}), 8 upper styles")

    # =========================================================================
    # ATLAS 2: BOTTOMS (8 Styles: Row 0 = 4 Shorts, Row 1 = 4 Panties)
    # =========================================================================
    bottoms_atlas = np.zeros((tile_res * 2, tile_res * 4, 4), dtype=np.uint8)
    bot_names = [
        "tailored_boyshorts",
        "royal_lace_bloomers",
        "high_waist_bike_shorts",
        "split_hem_dolphin_shorts",
        "classic_royal_bikini_briefs",
        "scalloped_lace_hipster",
        "side_tie_ribbon_briefs",
        "high_waist_vintage_culotte",
    ]
    bot_stats = {}

    for idx in range(8):
        r = np.zeros((tile_res, tile_res), dtype=np.float32)
        g = np.zeros((tile_res, tile_res), dtype=np.float32)
        b = np.full((tile_res, tile_res), 0.5, dtype=np.float32)
        a = np.zeros((tile_res, tile_res), dtype=np.float32)

        if idx == 0:
            # Tile 0 (0,0): Tailored Boyshorts
            waist_z, hem_z = 0.955, 0.765
            shorts = band(pz, hem_z, waist_z) * in_lower
            wb = band(pz, waist_z - 0.018, waist_z) * shorts
            cuff = band(pz, hem_z, hem_z + 0.014) * shorts
            r = shorts
            g = np.clip(np.maximum(wb, cuff), 0.0, 1.0)
            a = shorts
            ink = np.maximum(
                seam_line(px, 0.0018) * shorts,
                np.maximum(seam_line(pz - (waist_z - 0.018), 0.0015), seam_line(pz - (hem_z + 0.014), 0.0015)) * shorts,
            )
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 1:
            # Tile 1 (1,0): Royal Lace Bloomers
            waist_z, hem_z = 0.958, 0.722
            bloomers = band(pz, hem_z, waist_z) * in_lower
            wb = band(pz, waist_z - 0.015, waist_z) * bloomers
            # Scalloped sheer lace leg cuffs
            scallop = 0.0045 * np.abs(np.sin(ang * 40.0))
            lace_cuff = (
                ss(hem_z - 0.014 - scallop - aa, hem_z - 0.014 - scallop + aa, pz)
                * (1.0 - ss(hem_z + 0.005 - aa, hem_z + 0.005 + aa, pz))
                * in_lower
            )
            lace_a = lace_cuff * _lace_pattern(ang * 0.14, pz, 360.0, 360.0)
            # Side hip bows at left & right outer hips (py near 0, ax > 0.105, z ~ 0.930)
            side_bows = np.where(ax > 0.095, _bow_motif(py, pz - 0.930, 0.015, 0.009), 0.0) * bloomers
            r = bloomers
            g = np.clip(np.maximum(np.maximum(wb, lace_cuff), side_bows), 0.0, 1.0)
            a = np.clip(np.maximum(bloomers, lace_a), 0.0, 1.0)
            gathers = 0.16 * np.sin(ang * 36.0) * bloomers
            ink = seam_line(pz - (hem_z + 0.005), 0.0016) * bloomers
            b = np.clip(0.5 + gathers - 0.28 * ink, 0.0, 1.0)

        elif idx == 2:
            # Tile 2 (2,0): High-Waist Athletic Bike Shorts
            waist_z, hem_z = 1.032, 0.695
            shorts = band(pz, hem_z, waist_z) * in_lower
            wb = band(pz, waist_z - 0.028, waist_z) * shorts
            # Curved sporty side-panel contrast stripes on outer thighs
            stripe_curve = 0.008 * np.sin((pz - hem_z) * 14.0)
            side_stripe = (1.0 - ss(0.016 - aa, 0.016 + aa, np.abs(py - stripe_curve))) * ss(0.088, 0.108, ax) * shorts
            r = shorts
            g = np.clip(np.maximum(wb, side_stripe), 0.0, 1.0)
            a = shorts
            ink = np.maximum(
                seam_line(pz - (waist_z - 0.028), 0.0016),
                seam_line(np.abs(py - stripe_curve) - 0.016, 0.0015) * ss(0.088, 0.108, ax),
            ) * shorts
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 3:
            # Tile 3 (3,0): Split-Hem Dolphin Shorts
            waist_z = 0.960
            # Upward curved dolphin side-split notch on outer hips (py near 0, ax > 0.09)
            side_notch = 0.056 * np.exp(-((py / 0.032) ** 2)) * ss(0.082, 0.132, ax)
            hem_z = 0.762 + side_notch
            shorts = ss(hem_z - aa, hem_z + aa, pz) * (1.0 - ss(waist_z - aa, waist_z + aa, pz)) * in_lower
            wb = band(pz, waist_z - 0.016, waist_z) * shorts
            # Wrap-around contrast bias binding along curved dolphin hem + side splits
            hem_bind = (1.0 - ss(hem_z + 0.009 - aa, hem_z + 0.009 + aa, pz)) * shorts
            side_bind = (1.0 - ss(0.005 - aa, 0.005 + aa, np.abs(py))) * ss(0.095, 0.120, ax) * shorts
            r = shorts
            g = np.clip(np.maximum(np.maximum(wb, hem_bind), side_bind), 0.0, 1.0)
            a = shorts
            ink = np.maximum(
                seam_line(pz - (hem_z + 0.009), 0.0015),
                seam_line(pz - (waist_z - 0.016), 0.0015),
            ) * shorts
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 4:
            # Tile 4 (0,1): Classic Royal Bikini Briefs (Panties)
            waist_z = np.where(is_front, 0.935 - 0.012 * np.exp(-((ax / 0.055) ** 2)), 0.938)
            leg_front = 0.790 + 0.112 * (np.clip((ax - 0.024) / 0.118, 0.0, 1.0) ** 1.55)
            leg_back = 0.785 + 0.072 * (np.clip((ax - 0.028) / 0.125, 0.0, 1.0) ** 1.65)
            leg_z = np.where(is_front, leg_front, leg_back)
            briefs = ss(leg_z - aa, leg_z + aa, pz) * (1.0 - ss(waist_z - aa, waist_z + aa, pz)) * in_lower
            # Contrast picot trim border along waist & leg openings
            picot = 0.002 * np.abs(np.sin(ax * 420.0))
            trim_w = ss(waist_z - 0.007 - picot - aa, waist_z - 0.007 - picot + aa, pz) * briefs
            trim_l = (1.0 - ss(leg_z + 0.007 + picot - aa, leg_z + 0.007 + picot + aa, pz)) * briefs
            r = briefs
            g = np.clip(np.maximum(trim_w, trim_l), 0.0, 1.0)
            a = briefs
            ink = np.maximum(seam_line(pz - (waist_z - 0.007), 0.0014), seam_line(pz - (leg_z + 0.007), 0.0014)) * briefs
            b = np.clip(0.5 - 0.28 * ink, 0.0, 1.0)

        elif idx == 5:
            # Tile 5 (1,1): Scalloped Lace Hipster (Panties)
            waist_z = 0.916
            leg_front = 0.788 + 0.088 * (np.clip((ax - 0.024) / 0.122, 0.0, 1.0) ** 1.70)
            leg_back = 0.784 + 0.062 * (np.clip((ax - 0.028) / 0.128, 0.0, 1.0) ** 1.75)
            leg_z = np.where(is_front, leg_front, leg_back)
            hipster = ss(leg_z - aa, leg_z + aa, pz) * (1.0 - ss(waist_z - aa, waist_z + aa, pz)) * in_lower
            scallop = 0.004 * np.abs(np.sin(ang * 44.0))
            lace_w = (
                ss(waist_z - 0.006 - aa, waist_z - 0.006 + aa, pz)
                * (1.0 - ss(waist_z + 0.009 + scallop - aa, waist_z + 0.009 + scallop + aa, pz))
                * in_lower
            )
            lace_l = (
                ss(leg_z - 0.008 - scallop - aa, leg_z - 0.008 - scallop + aa, pz)
                * (1.0 - ss(leg_z + 0.005 - aa, leg_z + 0.005 + aa, pz))
                * in_lower
            )
            lace_all = np.maximum(lace_w, lace_l)
            lace_a = lace_all * _lace_pattern(ang * 0.14, pz, 420.0, 420.0)
            bow = np.where(is_front, _bow_motif(px, pz - 0.903, 0.014, 0.008), 0.0) * hipster
            r = hipster
            g = np.clip(np.maximum(lace_all, bow), 0.0, 1.0)
            a = np.clip(np.maximum(hipster, lace_a), 0.0, 1.0)
            ink = np.maximum(seam_line(pz - waist_z, 0.0014), seam_line(pz - leg_z, 0.0014)) * in_lower
            b = np.clip(0.5 - 0.28 * ink, 0.0, 1.0)

        elif idx == 6:
            # Tile 6 (2,1): Side-Tie Ribbon Briefs (Panties)
            waist_z = np.where(is_front, 0.928 - 0.015 * np.exp(-((ax / 0.052) ** 2)), 0.930)
            # High-cut leg opening rising cleanly to narrow side straps
            leg_front = 0.790 + 0.122 * (np.clip((ax - 0.022) / 0.102, 0.0, 1.0) ** 1.40)
            leg_back = 0.786 + 0.095 * (np.clip((ax - 0.026) / 0.115, 0.0, 1.0) ** 1.50)
            leg_z = np.where(is_front, leg_front, leg_back)
            core = ss(leg_z - aa, leg_z + aa, pz) * (1.0 - ss(waist_z - aa, waist_z + aa, pz)) * in_lower
            # Narrow hip straps wrapping cleanly at sides (z in [0.910..0.928])
            hip_strap = band(pz, 0.910, 0.928) * ss(0.080, 0.098, ax) * in_lower
            # Sculpted ribbon bows at left & right hips
            side_bows = np.where(ax > 0.100, _bow_motif(py, pz - 0.918, 0.018, 0.011), 0.0) * in_lower
            base = np.maximum(np.maximum(core, hip_strap), side_bows)
            r = core
            g = np.clip(np.maximum(hip_strap, side_bows), 0.0, 1.0)
            a = base
            ink = np.maximum(seam_line(pz - waist_z, 0.0014) * core, seam_line(pz - leg_z, 0.0014) * core)
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        elif idx == 7:
            # Tile 7 (3,1): High-Waist Vintage Culotte (Panties)
            waist_z = 1.015
            leg_front = 0.788 + 0.088 * (np.clip((ax - 0.025) / 0.124, 0.0, 1.0) ** 1.60)
            leg_back = 0.784 + 0.068 * (np.clip((ax - 0.028) / 0.128, 0.0, 1.0) ** 1.65)
            leg_z = np.where(is_front, leg_front, leg_back)
            culotte = ss(leg_z - aa, leg_z + aa, pz) * (1.0 - ss(waist_z - aa, waist_z + aa, pz)) * in_lower
            wb = band(pz, waist_z - 0.018, waist_z) * culotte
            leg_trim = (1.0 - ss(leg_z + 0.007 - aa, leg_z + 0.007 + aa, pz)) * culotte
            # Vertical front princess-seam piping
            p_pipe = np.where(is_front, 1.0 - ss(0.0032 - aa, 0.0032 + aa, np.abs(ax - 0.048)), 0.0) * culotte
            r = culotte
            g = np.clip(np.maximum(np.maximum(wb, leg_trim), p_pipe), 0.0, 1.0)
            a = culotte
            ink = np.maximum(
                seam_line(pz - (waist_z - 0.018), 0.0015),
                np.where(is_front, seam_line(ax - 0.048, 0.0014), 0.0),
            ) * culotte
            b = np.clip(0.5 - 0.30 * ink, 0.0, 1.0)

        tile_u8 = _finalize_tile(valid, r, g, b, a, dilate_px=6)
        col, row = idx % 4, idx // 4
        bottoms_atlas[row * tile_res : (row + 1) * tile_res, col * tile_res : (col + 1) * tile_res] = tile_u8
        bot_stats[bot_names[idx]] = {
            "tile": idx,
            "opaque_px": int(np.sum(tile_u8[:, :, 3] > 200)),
            "lace_px": int(np.sum((tile_u8[:, :, 3] > 60) & (tile_u8[:, :, 3] <= 200))),
            "trim_px": int(np.sum(tile_u8[:, :, 1] > 128)),
        }

    write_png_u8(bottoms_path, bottoms_atlas)
    print(f"[UV Bake] Wrote {bottoms_path} ({tile_res*4}x{tile_res*2}), 8 lower styles")
    return (
        {"path": tops_path, "width": tile_res * 4, "height": tile_res * 2, "styles": top_stats},
        {"path": bottoms_path, "width": tile_res * 4, "height": tile_res * 2, "styles": bot_stats},
    )


def bake_string_bikini_atlas(body_tris, out_path: str, tile_res: int = 1024) -> dict:
    """
    Bake U1 Triangle String Bikini Set (2048x1024 linear RGBA: Tile 0 = Upper Bikini, Tile 1 = Lower Bikini)
    onto Princess_Body's exact UV0_Body layout so all 42 BlendShapes deform 1:1 without touching the
    existing 4096x2048 tex_under_tops_atlas.png / tex_under_bottoms_atlas.png!
    """
    valid, pos = rasterize_uv_positions(body_tris, tile_res)
    px, py, pz = pos[:, :, 0], pos[:, :, 1], pos[:, :, 2]
    ax = np.abs(px)
    ang = np.arctan2(py, px)
    is_front = py >= 0.0
    aa = 0.0014

    armhole_x = np.where(
        pz < 1.185,
        0.142,
        0.142 - 0.050 * np.clip((pz - 1.185) / 0.110, 0.0, 1.0),
    )
    in_torso = 1.0 - ss(armhole_x - aa, armhole_x + aa, ax)
    in_lower = (1.0 - ss(0.215 - aa, 0.215 + aa, ax)) * (1.0 - ss(1.085, 1.105, pz))

    def band(val, lo, hi):
        return ss(lo - aa, lo + aa, val) * (1.0 - ss(hi - aa, hi + aa, val))

    def seam_line(dist, half_w=0.0014):
        return 1.0 - ss(half_w * 0.45, half_w, np.abs(dist))

    atlas = np.zeros((tile_res, tile_res * 2, 4), dtype=np.uint8)

    # --- Tile 0 (Left 1024x1024): Sliding Triangle String Bikini Top ---
    z_base, z_apex = 1.136, 1.248
    t_cup = np.clip((pz - z_base) / (z_apex - z_base), 0.0, 1.0)
    cx_cup = 0.057 - 0.006 * t_cup
    hw_cup = (0.044 * (1.0 - t_cup ** 0.90)) + 0.0042
    d_cup_x = np.abs(ax - cx_cup)
    cups = (
        np.where(is_front, 1.0, 0.0)
        * (1.0 - ss(hw_cup - aa, hw_cup + aa, d_cup_x))
        * band(pz, z_base, z_apex)
        * in_torso
    )
    # Contrast picot trim along triangle cup borders
    cup_trim = np.maximum(
        ss(hw_cup - 0.0058 - aa, hw_cup - 0.0058 + aa, d_cup_x),
        1.0 - ss(z_base + 0.0055 - aa, z_base + 0.0055 + aa, pz),
    ) * cups
    # Thin sliding underbust tie string + center sternum ring/bow + back tie bow
    ub_str = band(pz, 1.131, 1.139) * in_torso
    front_knot = np.where(is_front, _bow_motif(px, pz - 1.136, 0.014, 0.009), 0.0) * in_torso
    back_bow = np.where(~is_front, _bow_motif(px, pz - 1.135, 0.020, 0.012), 0.0) * in_torso
    # Thin halter neck ties rising from cup apex (ax=0.051, z=1.248) over neck sides (ax=0.044, z=1.356)
    t_halt = np.clip((pz - 1.245) / (1.358 - 1.245), 0.0, 1.0)
    halt_x = 0.051 - 0.008 * t_halt
    halter_front = (
        band(pz, 1.244, 1.360)
        * (1.0 - ss(0.0040 - aa, 0.0040 + aa, np.abs(ax - halt_x)))
        * np.where(py >= -0.045, 1.0, 0.0)
    )
    nape_tie = np.where(~is_front, band(pz, 1.344, 1.354) * (1.0 - ss(0.048, 0.052, ax)), 0.0)
    nape_bow = np.where(~is_front, _bow_motif(px, pz - 1.348, 0.018, 0.011), 0.0)

    r_top = np.clip(np.maximum.reduce([cups, ub_str, front_knot, back_bow, halter_front, nape_tie, nape_bow]), 0.0, 1.0)
    g_top = np.clip(np.maximum.reduce([cup_trim, ub_str * 0.92, front_knot, back_bow, halter_front * 0.92, nape_tie, nape_bow]), 0.0, 1.0)
    gather_top = 0.14 * np.sin((ax - 0.055) * 320.0) * band(pz, z_base, z_base + 0.025) * cups
    ink_top = np.maximum(seam_line(d_cup_x - (hw_cup - 0.0058), 0.0013), seam_line(pz - (z_base + 0.0055), 0.0013)) * cups
    b_top = np.clip(0.5 + gather_top - 0.28 * ink_top, 0.0, 1.0)
    atlas[:, :tile_res, :] = _finalize_tile(valid, r_top, g_top, b_top, r_top)

    # --- Tile 1 (Right 1024x1024): Low-Rise Tie-Side Triangle String Bikini Bottom ---
    waist_f = 0.896 - 0.008 * np.exp(-((ax / 0.046) ** 2))
    waist_b = 0.902
    waist_z = np.where(is_front, waist_f, waist_b)
    z_crotch = 0.786
    t_tri = np.clip((pz - z_crotch) / np.maximum(waist_z - z_crotch, 0.02), 0.0, 1.0)
    hw_tri = np.where(is_front, 0.022 + 0.058 * (t_tri ** 0.88), 0.024 + 0.064 * (t_tri ** 0.95))
    tri_panel = (
        (1.0 - ss(hw_tri - aa, hw_tri + aa, ax))
        * band(pz, z_crotch, waist_z)
        * in_lower
    )
    core_bot = tri_panel
    tri_trim = np.maximum(
        ss(hw_tri - 0.0058 - aa, hw_tri - 0.0058 + aa, ax) * tri_panel,
        band(pz, waist_z - 0.0058, waist_z) * tri_panel,
    )
    # Thin hip tie strings + cute side hip ribbon bows on left & right hips
    str_z = 0.892 + 0.006 * (1.0 - np.sin(ang))
    hip_strings = band(pz, str_z - 0.0042, str_z + 0.0042) * in_lower
    side_bows = np.where(ax > 0.092, _bow_motif(py, pz - 0.896, 0.022, 0.014), 0.0) * in_lower

    r_bot = np.clip(np.maximum.reduce([core_bot, hip_strings, side_bows]), 0.0, 1.0)
    g_bot = np.clip(np.maximum.reduce([tri_trim, hip_strings * 0.95, side_bows]), 0.0, 1.0)
    ink_bot = np.maximum(seam_line(ax - (hw_tri - 0.0058), 0.0013), seam_line(pz - (waist_z - 0.0058), 0.0013)) * tri_panel
    b_bot = np.clip(0.5 - 0.28 * ink_bot, 0.0, 1.0)
    atlas[:, tile_res:, :] = _finalize_tile(valid, r_bot, g_bot, b_bot, r_bot)

    write_png_u8(out_path, atlas)
    cov_top = int(np.sum(atlas[:, :tile_res, 3] > 32))
    cov_bot = int(np.sum(atlas[:, tile_res:, 3] > 32))
    print(f"[UV Bake] Wrote {out_path} ({tile_res * 2}x{tile_res}), top_px={cov_top}, bot_px={cov_bot}")
    return {"path": out_path, "width": tile_res * 2, "height": tile_res, "top_px": cov_top, "bot_px": cov_bot}


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    res = int(args.resolution)
    os.makedirs(out_dir, exist_ok=True)

    arm_obj = bpy.data.objects.get("PrincessArmature")
    body_obj = bpy.data.objects.get("Princess_Body")
    face_obj = bpy.data.objects.get("Princess_Face")
    if not arm_obj or not body_obj or not face_obj:
        raise RuntimeError("base_princess_cage.blend missing PrincessArmature / Princess_Body / Princess_Face")

    body_tris = extract_mesh_triangles(body_obj, uv_name="UV0_Body", mat_filter=None)
    bikini_metrics = bake_string_bikini_atlas(
        body_tris,
        os.path.join(out_dir, "tex_under_string_bikini_rgba.png"),
        tile_res=1024,
    )
    if args.bake_string_bikini_only:
        print("[UV Bake] PASS (--bake-string-bikini-only).")
        return

    # Pre-rasterize Face & Body UV positions once at target resolution (fast & deterministic!)
    face_tris = extract_mesh_triangles(face_obj, uv_name="UV0_Face", mat_filter={"mat_face"})
    face_valid, face_pos = rasterize_uv_positions(face_tris, res)

    body_valid, body_pos = rasterize_uv_positions(body_tris, res)

    sdf_metrics = bake_face_sdf(arm_obj, face_obj, face_valid, face_pos, res, os.path.join(out_dir, "tex_face_sdf.png"))
    makeup_metrics, lip_metrics = bake_face_makeup_and_lips(
        arm_obj, face_obj, face_tris, face_valid, face_pos, res,
        os.path.join(out_dir, "tex_face_makeup_rgba.png"),
        os.path.join(out_dir, "tex_lip_detail_rgba.png"),
    )
    face_features_metrics = bake_face_features_atlas(
        arm_obj, face_obj, face_tris, os.path.join(out_dir, "tex_face_features_atlas.png"),
    )
    zones_metrics = bake_body_zones(arm_obj, body_valid, body_pos, res, os.path.join(out_dir, "tex_body_zones_mask.png"))
    skin_mask_metrics = bake_body_skin_mask(body_valid, body_pos, res, os.path.join(out_dir, "tex_body_skin_mask.png"))
    clean_skin_metrics = bake_body_clean_skin(arm_obj, body_valid, body_pos, res, os.path.join(out_dir, "tex_body_clean_skin.png"))
    iris_mask_metrics = bake_iris_mask_rgba(face_obj, os.path.join(out_dir, "tex_iris_mask_rgba.png"), iris_res=1024)
    brow_styles_metrics = bake_brow_styles_rgba(arm_obj, face_obj, face_valid, face_pos, res, os.path.join(out_dir, "tex_brow_styles_rgba.png"))
    hair_flow_metrics = bake_hair_strand_flow_rgba(os.path.join(out_dir, "tex_hair_strand_flow_rgba.png"), flow_res=1024)
    tops_metrics, bottoms_metrics = bake_undergarment_atlases(
        body_tris,
        os.path.join(out_dir, "tex_under_tops_atlas.png"),
        os.path.join(out_dir, "tex_under_bottoms_atlas.png"),
        tile_res=1024,
    )

    report = {
        "resolution": res,
        "tex_face_sdf": sdf_metrics,
        "tex_face_makeup_rgba": makeup_metrics,
        "tex_lip_detail_rgba": lip_metrics,
        "tex_face_features_atlas": face_features_metrics,
        "tex_body_zones_mask": zones_metrics,
        "tex_body_skin_mask": skin_mask_metrics,
        "tex_body_clean_skin": clean_skin_metrics,
        "tex_iris_mask_rgba": iris_mask_metrics,
        "tex_brow_styles_rgba": brow_styles_metrics,
        "tex_hair_strand_flow_rgba": hair_flow_metrics,
        "tex_under_tops_atlas": tops_metrics,
        "tex_under_bottoms_atlas": bottoms_metrics,
    }
    report_path = os.path.join(out_dir, "uv_masks_bake_report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"[UV Bake] PASS: all 12 canonical linear UV masks & V3 4K feature/strand/undergarment atlases baked.")


if __name__ == "__main__":
    main()
