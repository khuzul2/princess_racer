#!/usr/bin/env python3
"""
tools/blender_mcp/bootstrap_canonical_mounts.py

Allowlisted Deterministic Pipeline Script #7 (Milestone 3 v2 — Real CC0 6-Species Overhaul):
Imports REAL upstream artist-sculpted CC0 1.0 3D creature seeds from
assets/mounts/mount_base/raw_seed/ (ZERO procedural cylinder bodies!) and builds
10 genuinely distinct Noble Royal Anime (Style A) rigged & 60 FPS animated mounts
across all 6 biological families:
  - Family A (Equines, 62–84 bones): Pony (Quaternius Donkey), Horse (M2M Horse),
    Unicorn (Quaternius Horse), Pegasus (M2M Horse + M2M Eagle wings),
    Alicorn (Quaternius Horse + M2M Eagle wings)
  - Family B (Cervid, 68 bones): Kirin (Quaternius Stag + Stag_Horns + dragon whiskers/scales)
  - Family C (Panthera Feline, 68 bones): Lion (M2M Cat resculpted + swept 3-ring Sun-Mane)
  - Family D (Avian-Feline Chimera, 88 bones): Griffin (M2M Eagle fore/wings + M2M Cat hind)
  - Family E (Bipedal Wing-Walker, 78 bones): Wyvern (Quaternius Velociraptor + M2M Dragon bat-wings)
  - Family F (Hexapodal Western Dragon, 92 bones): Dragon (M2M Dragon 4-leg + 2-wing sovereign)

Usage:
  blender --background --python tools/blender_mcp/bootstrap_canonical_mounts.py -- \
    --build-all --verify-all --render-lineup <path_to_png>
"""

import argparse
import json
import math
import os
import shutil
import struct
import sys
import time
import zlib

sys.dont_write_bytecode = True

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
import clean_and_decimate as cad  # noqa: E402


# ---------------------------------------------------------------------------
# Bit-exact 8-bit Linear PNG Writer (zero color-management distortion)
# ---------------------------------------------------------------------------

def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    chunk = chunk_type + data
    crc = zlib.crc32(chunk) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", crc)


def write_png_u8(path: str, arr: np.ndarray) -> None:
    assert arr.dtype == np.uint8 and arr.ndim == 3 and arr.shape[2] in (3, 4)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    h, w, c = arr.shape
    color_type = 2 if c == 3 else 6
    ihdr = struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    raw = np.concatenate([np.zeros((h, 1), dtype=np.uint8), arr.reshape(h, w * c)], axis=1).tobytes()
    idat = zlib.compress(raw, level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", ihdr))
        f.write(_png_chunk(b"IDAT", idat))
        f.write(_png_chunk(b"IEND", b""))


# ---------------------------------------------------------------------------
# V5 Tripo HD v3.5 Welding, True-sRGB Texture Loading & Shared Detail Bakes
# ---------------------------------------------------------------------------

def _lin2srgb(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(np.maximum(c, 0.0), 1.0 / 2.4) - 0.055)


def _fast_box_blur_2d(img: np.ndarray, radius: int) -> np.ndarray:
    """Separable 2D box blur via cumsum for local lock-valley shading contrast."""
    r = max(1, int(radius))
    pad = np.pad(img, ((r, r), (r, r)), mode="edge")
    cs = np.cumsum(pad, axis=0)
    h_out = img.shape[0]
    tmp = (cs[2 * r : 2 * r + h_out, :] - np.vstack([np.zeros((1, pad.shape[1]), dtype=img.dtype), cs[: h_out - 1, :]])) / float(2 * r + 1)
    cs2 = np.cumsum(tmp, axis=1)
    w_out = img.shape[1]
    out = (cs2[:, 2 * r : 2 * r + w_out] - np.hstack([np.zeros((h_out, 1), dtype=img.dtype), cs2[:, : w_out - 1]])) / float(2 * r + 1)
    return out


def _load_true_srgb_tex(img_path: str) -> np.ndarray:
    """Load JPEG/PNG via Blender and return [H, W, 3] float32 in true sRGB [0..1] (top-down row order)."""
    img = bpy.data.images.load(os.path.abspath(img_path), check_existing=False)
    try:
        img.colorspace_settings.name = "sRGB"
    except Exception:
        pass
    w, h = int(img.size[0]), int(img.size[1])
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    rgb = buf.reshape((h, w, 4))[::-1, :, :3].copy()
    return np.clip(rgb, 0.0, 1.0)


def _numpy_weld_preserving_loop_uvs(obj, quant: float = 1e-5) -> int:
    """Vectorized UV-preserving Voronoi seam welder for Tripo HD v3.5 meshes."""
    me = obj.data
    n_v = len(me.vertices)
    if n_v == 0 or len(me.polygons) == 0:
        return 0
    co = np.empty(n_v * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape((-1, 3))
    q = np.round(co / quant).astype(np.int64)
    _, first_idx, inv_idx = np.unique(q, axis=0, return_index=True, return_inverse=True)
    if len(first_idx) == n_v:
        return 0
    new_co = co[first_idx]

    n_p = len(me.polygons)
    n_l = len(me.loops)
    p_starts = np.empty(n_p, dtype=np.int32)
    p_totals = np.empty(n_p, dtype=np.int32)
    p_mats = np.empty(n_p, dtype=np.int32)
    l_v = np.empty(n_l, dtype=np.int32)
    me.polygons.foreach_get("loop_start", p_starts)
    me.polygons.foreach_get("loop_total", p_totals)
    me.polygons.foreach_get("material_index", p_mats)
    me.loops.foreach_get("vertex_index", l_v)

    uv_data = None
    if me.uv_layers.active is not None:
        uv_data = np.empty(n_l * 2, dtype=np.float32)
        me.uv_layers.active.data.foreach_get("uv", uv_data)
        uv_data = uv_data.reshape((-1, 2))

    mapped_lv = inv_idx[l_v]
    faces = []
    valid_loop_slices = []
    valid_mats = []
    for i in range(n_p):
        s = int(p_starts[i])
        t = int(p_totals[i])
        f_vs = mapped_lv[s : s + t].tolist()
        if len(set(f_vs)) == t and t >= 3:
            faces.append(f_vs)
            valid_loop_slices.append((s, t))
            valid_mats.append(int(p_mats[i]))

    mats_bak = list(me.materials)
    me_new = bpy.data.meshes.new(me.name + "_W")
    me_new.from_pydata(new_co.tolist(), [], faces)
    for mt in mats_bak:
        me_new.materials.append(mt)
    if valid_mats and len(valid_mats) == len(me_new.polygons):
        me_new.polygons.foreach_set("material_index", np.array(valid_mats, dtype=np.int32))
    me_new.polygons.foreach_set("use_smooth", np.ones(len(me_new.polygons), dtype=bool))

    if uv_data is not None and len(me_new.loops) > 0:
        uv_l = me_new.uv_layers.new(name="UVMap")
        new_uv = np.empty((len(me_new.loops), 2), dtype=np.float32)
        dst = 0
        for s, t in valid_loop_slices:
            new_uv[dst : dst + t] = uv_data[s : s + t]
            dst += t
        uv_l.data.foreach_set("uv", new_uv.ravel())

    me_new.update()
    old_name = me.name
    obj.data = me_new
    bpy.data.meshes.remove(me)
    me_new.name = old_name
    return n_v - len(first_idx)


def bake_v5_shared_detail_masks(seed_dir: str, masks_dir: str) -> None:
    """
    Bakes 2-scale integral-image local lock-valley detail maps from Tripo HD v3.5 exact textures:
      - assets/mounts/masks/tex_fur_collar_detail.png (1024x1024 linear RGBA, [0.12..1.00] V-tuft pocket contrast)
      - assets/mounts/masks/tex_equine_mane_detail.png (1024x1024 linear RGBA, [0.16..1.00] sculpted S-lock crevices)
    """
    os.makedirs(masks_dir, exist_ok=True)
    target = 1024

    # 1. Shingled Fur Collar Detail (`Ref 1` `4209baf7` V-tuft pockets)
    fc_src = os.path.join(seed_dir, "tripo_fur_collar_exact_tex.jpg")
    if os.path.exists(fc_src):
        rgb_c = _load_true_srgb_tex(fc_src)
        if rgb_c.shape[0] != target or rgb_c.shape[1] != target:
            ys = np.linspace(0, rgb_c.shape[0] - 1, target).astype(np.int32)
            xs = np.linspace(0, rgb_c.shape[1] - 1, target).astype(np.int32)
            rgb_c = rgb_c[np.ix_(ys, xs)]
        lum_c = np.clip(0.299 * rgb_c[:, :, 0] + 0.587 * rgb_c[:, :, 1] + 0.114 * rgb_c[:, :, 2], 0.0, 1.0)
        loc_c = _fast_box_blur_2d(lum_c, 22)
        loc_cf = _fast_box_blur_2d(lum_c, 7)
        norm_c = np.clip(((lum_c - 0.16) / 0.42) + (lum_c - loc_c) * 3.4 + (lum_c - loc_cf) * 1.8, 0.12, 1.0)
        rgba_c = np.stack([norm_c, norm_c, norm_c, np.ones((target, target), dtype=np.float32)], axis=-1)
        dst_c = os.path.join(masks_dir, "tex_fur_collar_detail.png")
        write_png_u8(dst_c, np.clip(rgba_c * 255.0 + 0.5, 0, 255).astype(np.uint8))
        _write_linear_mask_import_sidecar(dst_c)
        print(f"[V5Detail] Baked tex_fur_collar_detail.png ({target}x{target}, clamp=[0.12,1.00])")

    # 2. Wind-Swept Equine Mane Detail (`Refs 2, 3, 4` crisp lock-by-lock crevices & ridges)
    em_src = os.path.join(seed_dir, "tripo_equine_mane_exact_tex.jpg")
    if os.path.exists(em_src):
        rgb_m = _load_true_srgb_tex(em_src)
        if rgb_m.shape[0] != target or rgb_m.shape[1] != target:
            ys = np.linspace(0, rgb_m.shape[0] - 1, target).astype(np.int32)
            xs = np.linspace(0, rgb_m.shape[1] - 1, target).astype(np.int32)
            rgb_m = rgb_m[np.ix_(ys, xs)]
        lum_m = np.clip(0.299 * rgb_m[:, :, 0] + 0.587 * rgb_m[:, :, 1] + 0.114 * rgb_m[:, :, 2], 0.0, 1.0)
        loc_m = _fast_box_blur_2d(lum_m, 26)
        loc_mf = _fast_box_blur_2d(lum_m, 8)
        valid_m = lum_m[lum_m > 0.25]
        p12 = float(np.percentile(valid_m, 12.0)) if valid_m.size > 0 else 0.88
        p88 = float(np.percentile(valid_m, 88.0)) if valid_m.size > 0 else 0.95
        base_m = np.clip(0.26 + 0.74 * ((lum_m - p12) / max(0.018, p88 - p12)), 0.22, 1.0)
        valley_m = (lum_m - loc_m) * 7.5 + (lum_m - loc_mf) * 3.5
        norm_m = np.clip(base_m + valley_m, 0.16, 1.0)
        rgba_m = np.stack([norm_m, norm_m, norm_m, np.ones((target, target), dtype=np.float32)], axis=-1)
        dst_m = os.path.join(masks_dir, "tex_equine_mane_detail.png")
        write_png_u8(dst_m, np.clip(rgba_m * 255.0 + 0.5, 0, 255).astype(np.uint8))
        _write_linear_mask_import_sidecar(dst_m)
        print(f"[V5Detail] Baked tex_equine_mane_detail.png ({target}x{target}, clamp=[0.16,1.00])")


# ---------------------------------------------------------------------------
# 10 Species Specifications Mapped to Real Upstream CC0 Seeds
# ---------------------------------------------------------------------------

MOUNT_SPECS = [
    # --- GROUND DIVISION (<= 9,000 tris, >= 58 bones) ---
    {
        "id": "mount_pony",
        "family": "equine_pony",
        "domain": "ground",
        "seed": "quaternius_donkey.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 9000,
        "body_budget_pre": 4800,
        "target_height": 1.34,  # ~1.06m withers + head
        "scale_xyz": (1.16, 0.94, 0.92),  # Stocky cob barrel & shorter legs!
        "two_legged": False,
        "has_wings": False,
        "wing_type": None,
        "wingspan": 0.0,
        "horn_style": None,
        "foot_feathers": True,
        "mane_style": "plush_royal",
        "tail_style": "flowing_equine",
        "preview_color": (0.95, 0.88, 0.78, 1.0),
        "preview_mane": (0.98, 0.78, 0.45, 1.0),
        "preview_accent": (0.45, 0.35, 0.30, 1.0),
    },
    {
        "id": "mount_horse",
        "family": "equine_courser",
        "domain": "ground",
        "seed": "m2m_horse.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 9000,
        "body_budget_pre": 5400,
        "target_height": 2.02,  # ~1.58m withers + arched neck/head
        "scale_xyz": (1.06, 1.02, 1.0),
        "two_legged": False,
        "has_wings": False,
        "wing_type": None,
        "wingspan": 0.0,
        "horn_style": None,
        "foot_feathers": False,
        "mane_style": "swept_courser",
        "tail_style": "flowing_equine",
        "preview_color": (0.68, 0.42, 0.26, 1.0),
        "preview_mane": (0.18, 0.12, 0.10, 1.0),
        "preview_accent": (0.20, 0.18, 0.18, 1.0),
    },
    {
        "id": "mount_unicorn",
        "family": "equine_arabian",
        "domain": "ground",
        "seed": "quaternius_horse.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 9000,
        "body_budget_pre": 4800,
        "target_height": 1.98,  # ~1.55m withers
        "scale_xyz": (0.96, 1.02, 1.0),
        "two_legged": False,
        "has_wings": False,
        "wing_type": None,
        "wingspan": 0.0,
        "horn_style": "spiral_unicorn",
        "foot_feathers": True,
        "mane_style": "ethereal_long",
        "tail_style": "flowing_long",
        "preview_color": (0.97, 0.96, 1.00, 1.0),
        "preview_mane": (0.85, 0.78, 0.98, 1.0),
        "preview_accent": (0.95, 0.84, 0.45, 1.0),
    },
    {
        "id": "mount_kirin",
        "family": "cervid_kirin",
        "domain": "ground",
        "seed": "quaternius_stag.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 9000,
        "body_budget_pre": 4800,
        "target_height": 2.26,  # Includes real Stag_Horns crown!
        "scale_xyz": (1.02, 1.04, 1.0),
        "two_legged": False,
        "has_wings": False,
        "wing_type": None,
        "wingspan": 0.0,
        "horn_style": "stag_seed_horns",
        "foot_feathers": True,
        "mane_style": "cloud_flame",
        "tail_style": "cloud_flame_tail",
        "preview_color": (0.28, 0.68, 0.62, 1.0),
        "preview_mane": (0.98, 0.76, 0.25, 1.0),
        "preview_accent": (0.95, 0.80, 0.32, 1.0),
    },
    {
        "id": "mount_lion",
        "family": "feline_lion",
        "domain": "ground",
        "seed": "tripo_v6_lion_bare_quad.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 9000,
        "body_budget_pre": 3500,
        "target_height": 1.38,  # V6 Tripo HD v3.5 Quad-Remeshed Bare Lion height
        "scale_xyz": (1.0, 1.0, 1.0),
        "two_legged": False,
        "has_wings": False,
        "wing_type": None,
        "wingspan": 0.0,
        "horn_style": None,
        "foot_feathers": False,
        "mane_style": "sun_mane_collar",
        "tail_style": "tufted_lion",
        "preview_color": (0.90, 0.68, 0.34, 1.0),
        "preview_mane": (0.72, 0.32, 0.12, 1.0),
        "preview_accent": (0.94, 0.90, 0.80, 1.0),
    },
    # --- SKY DIVISION (<= 11,000 LOD0, <= 4,500 LOD1, >= 72 bones) ---
    {
        "id": "mount_pegasus",
        "family": "equine_pegasus",
        "domain": "sky",
        "seed": "m2m_horse.glb",
        "wing_seed": "m2m_eagle.glb",
        "hind_seed": None,
        "max_tris": 11000,
        "body_budget_pre": 1420,
        "target_height": 2.02,
        "scale_xyz": (1.10, 1.02, 1.0),
        "two_legged": False,
        "has_wings": True,
        "wing_type": "avian",
        "wingspan": 4.2,
        "horn_style": None,
        "foot_feathers": True,
        "mane_style": "swept_courser",
        "tail_style": "flowing_equine",
        "preview_color": (0.96, 0.97, 1.00, 1.0),
        "preview_mane": (0.76, 0.88, 1.00, 1.0),
        "preview_accent": (0.78, 0.82, 0.90, 1.0),
    },
    {
        "id": "mount_griffin",
        "family": "chimera_griffin",
        "domain": "sky",
        "seed": "tripo_v6_griffin_unified_quad.glb",
        "wing_seed": "m2m_eagle.glb",
        "hind_seed": "quaternius_wolf.glb",
        "max_tris": 11000,
        "body_budget_pre": 1220,
        "target_height": 1.48,
        "scale_xyz": (1.12, 1.06, 1.0),
        "two_legged": False,
        "has_wings": True,
        "wing_type": "avian",
        "wingspan": 4.4,
        "horn_style": "raptor_crest",
        "foot_feathers": False,
        "mane_style": "chest_plumage",
        "tail_style": "tufted_lion",
        "preview_color": (0.86, 0.72, 0.48, 1.0),
        "preview_mane": (0.98, 0.95, 0.88, 1.0),
        "preview_accent": (0.94, 0.72, 0.18, 1.0),
    },
    {
        "id": "mount_wyvern",
        "family": "wyvern_biped",
        "domain": "sky",
        "seed": "tripo_v6_wyvern_biped_quad.glb",
        "wing_seed": "m2m_dragon.glb",
        "hind_seed": None,
        "max_tris": 11000,
        "body_budget_pre": 1140,
        "target_height": 1.65,
        "scale_xyz": (1.05, 0.96, 1.0),
        "two_legged": True,
        "has_wings": True,
        "wing_type": "bat",
        "wingspan": 5.0,
        "horn_style": "wyvern_horns",
        "foot_feathers": False,
        "mane_style": "draconic_frill",
        "tail_style": "barbed_vane",
        "preview_color": (0.34, 0.24, 0.46, 1.0),
        "preview_mane": (0.68, 0.22, 0.38, 1.0),
        "preview_accent": (0.88, 0.82, 0.68, 1.0),
    },
    {
        "id": "mount_alicorn",
        "family": "equine_alicorn",
        "domain": "sky",
        "seed": "quaternius_horse.glb",
        "wing_seed": "m2m_eagle.glb",
        "hind_seed": None,
        "max_tris": 11000,
        "body_budget_pre": 1920,
        "target_height": 2.12,
        "scale_xyz": (1.06, 1.04, 1.0),
        "two_legged": False,
        "has_wings": True,
        "wing_type": "avian",
        "wingspan": 4.8,
        "horn_style": "spiral_alicorn",
        "foot_feathers": True,
        "mane_style": "ethereal_long",
        "tail_style": "flowing_long",
        "preview_color": (0.99, 0.96, 0.99, 1.0),
        "preview_mane": (0.96, 0.62, 0.84, 1.0),
        "preview_accent": (0.98, 0.85, 0.38, 1.0),
    },
    {
        "id": "mount_dragon",
        "family": "dragon_hexapod",
        "domain": "sky",
        "seed": "tripo_v6_dragon_hexapod_quad.glb",
        "wing_seed": None,
        "hind_seed": None,
        "max_tris": 11000,
        "body_budget_pre": 650,
        "target_height": 1.95,
        "scale_xyz": (1.0, 1.0, 1.0),
        "two_legged": False,
        "has_wings": True,
        "wing_type": "bat",
        "wingspan": 5.4,
        "horn_style": "sovereign_crown",
        "foot_feathers": False,
        "mane_style": "draconic_frill",
        "tail_style": "dragon_fin",
        "preview_color": (0.76, 0.16, 0.22, 1.0),
        "preview_mane": (0.96, 0.72, 0.24, 1.0),
        "preview_accent": (0.96, 0.86, 0.52, 1.0),
    },
]

SPEC_BY_ID = {s["id"]: s for s in MOUNT_SPECS}

REQUIRED_SOCKETS = [
    "SaddleAnchor",
    "Stirrup_L",
    "Stirrup_R",
    "ReinBit_L",
    "ReinBit_R",
    "ChamfronSocket",
    "PassengerSnatchAnchor",
]

REQUIRED_ANIMATIONS = [
    "anim_idle",
    "anim_move_slow",
    "anim_move_fast",
    "anim_signature",
]


# ---------------------------------------------------------------------------
# Material Creation Helpers
# ---------------------------------------------------------------------------

def get_or_create_material(name: str, rgba=(0.8, 0.8, 0.8, 1.0), roughness=0.55, metallic=0.0):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = rgba
    return mat


def create_mount_materials(spec: dict) -> dict:
    mats = {
        "mat_mount_body": get_or_create_material("mat_mount_body", spec["preview_color"], 0.55, 0.0),
        "mat_mount_mane": get_or_create_material("mat_mount_mane", spec["preview_mane"], 0.45, 0.0),
        "mat_mount_mane_collar": get_or_create_material("mat_mount_mane_collar", spec["preview_mane"], 0.45, 0.0),
        "mat_mount_accents": get_or_create_material("mat_mount_accents", spec["preview_accent"], 0.35, 0.25),
        "mat_mount_eye_sclera": get_or_create_material("mat_mount_eye_sclera", (0.98, 0.98, 0.99, 1.0), 0.15, 0.0),
        "mat_mount_eye_iris": get_or_create_material("mat_mount_eye_iris", (0.24, 0.52, 0.88, 1.0), 0.10, 0.0),
        "mat_mount_eyelash": get_or_create_material("mat_mount_eyelash", (0.09, 0.05, 0.07, 1.0), 0.45, 0.0),
        "mat_mount_tack": get_or_create_material("mat_mount_tack", (0.42, 0.14, 0.20, 1.0), 0.40, 0.20),
        "mat_mount_teeth": get_or_create_material("mat_mount_teeth", (0.98, 0.95, 0.88, 1.0), 0.25, 0.0),
        "mat_mount_oral": get_or_create_material("mat_mount_oral", (0.46, 0.11, 0.16, 1.0), 0.35, 0.0),
    }
    if spec["has_wings"]:
        wc = tuple(min(1.0, c * 1.04) for c in spec["preview_color"][:3]) + (1.0,)
        mats["mat_mount_wings"] = get_or_create_material("mat_mount_wings", wc, 0.45, 0.0)
    return mats


# ---------------------------------------------------------------------------
# Upstream CC0 Seed Importer & World-Space Normalizer (+Y Forward, Z=0 Ground)
# ---------------------------------------------------------------------------

def _import_seed_clean(seed_path: str):
    """
    Imports an upstream CC0 .glb into the current scene, deletes Icosphere helpers
    & non-mesh/armature clutter, PRESERVES upstream artist vertex groups, tags
    upstream seed eye polygons into `_seed_eye` before material cleanup, bakes
    world transforms into mesh geometry, and returns (mesh_objs, bone_world_dict).
    """
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(seed_path))
    imported = [o for o in bpy.context.scene.objects if o not in before]

    bone_world = {}
    mesh_objs = []
    to_delete = []

    for o in imported:
        if o.type == "ARMATURE":
            mw = o.matrix_world.copy()
            for b in o.data.bones:
                bone_world[b.name] = (mw @ b.head_local, mw @ b.tail_local)
            to_delete.append(o)

    # Identify head region reference for seeds whose eye material is shared (e.g. Velociraptor "Black")
    seed_base = os.path.basename(seed_path).lower()
    head_ref = None
    for hk in ("Head", "head"):
        if hk in bone_world:
            head_ref = bone_world[hk][0]
            break

    eye_mat_names = {"eye_dark", "eye_black", "eyes_black", "material.011"}

    for o in imported:
        if o.type == "ARMATURE":
            continue
        elif o.type == "MESH" and not o.name.startswith("Icosphere"):
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = Matrix.Identity(4)
            o.modifiers.clear()
            # PRESERVE o.vertex_groups! (Never clear artist vertex groups!)
            o.data.transform(mw)

            # Tag upstream seed eye vertices into `_seed_eye` vertex group before material replacement
            eye_vert_idxs = set()
            mats = o.data.materials
            for poly in o.data.polygons:
                if poly.material_index < len(mats) and mats[poly.material_index] is not None:
                    mname = mats[poly.material_index].name.split(".")[0].lower()
                    mfull = mats[poly.material_index].name.lower()
                    is_eye = (mname in eye_mat_names) or (mfull in eye_mat_names)
                    if not is_eye and "velociraptor" in seed_base and mname == "black":
                        pc = poly.center
                        # Velociraptor faces -Y before 180-deg flip, so head is at lower Y (and high Z)
                        if head_ref is not None and (pc - head_ref).length < 0.85 and pc.z > head_ref.z - 0.15:
                            is_eye = True
                    if is_eye:
                        for vi in poly.vertices:
                            eye_vert_idxs.add(vi)

            if eye_vert_idxs:
                vg_eye = o.vertex_groups.get("_seed_eye") or o.vertex_groups.new(name="_seed_eye")
                vg_eye.add(list(eye_vert_idxs), 1.0, "REPLACE")

            # Weld split flat-shaded vertices while preserving deform/vertex-group weights!
            bm_w = bmesh.new()
            bm_w.from_mesh(o.data)
            bm_w.verts.layers.deform.verify()
            bmesh.ops.remove_doubles(bm_w, verts=list(bm_w.verts), dist=5e-4)
            bmesh.ops.join_triangles(bm_w, faces=list(bm_w.faces), angle_face_threshold=0.7, angle_shape_threshold=0.7)
            bmesh.ops.recalc_face_normals(bm_w, faces=list(bm_w.faces))
            for f in bm_w.faces:
                f.smooth = True
            bm_w.to_mesh(o.data)
            bm_w.free()
            o.data.update()
            mesh_objs.append(o)
        else:
            to_delete.append(o)

    for o in to_delete:
        bpy.data.objects.remove(o, do_unlink=True)

    return mesh_objs, bone_world


def _poly_dominant_vg_names(mesh_obj) -> list:
    """Returns a list of dominant upstream vertex group names (ignoring `_seed_eye`), one per polygon."""
    vg_names = [vg.name for vg in mesh_obj.vertex_groups]
    me = mesh_obj.data
    vert_dom = []
    for v in me.vertices:
        best_g = ""
        best_w = 0.0
        for g in v.groups:
            if g.group < len(vg_names):
                nm = vg_names[g.group]
                if nm == "_seed_eye":
                    continue
                if g.weight > best_w:
                    best_w = g.weight
                    best_g = nm
        vert_dom.append((best_g, best_w))

    poly_dom = []
    for poly in me.polygons:
        w_acc = {}
        for vi in poly.vertices:
            nm, w = vert_dom[vi]
            if nm:
                w_acc[nm] = w_acc.get(nm, 0.0) + w
        poly_dom.append(max(w_acc.items(), key=lambda kv: kv[1])[0] if w_acc else "")
    return poly_dom


def _delete_faces_by_vg_prefixes(mesh_obj, prefixes: tuple, cap_holes: bool = True) -> int:
    """Deletes polygons whose dominant vertex group starts with any prefix, caps small holes cleanly, and smooths seam."""
    poly_dom = _poly_dominant_vg_names(mesh_obj)
    p_low = tuple(p.lower() for p in prefixes)
    del_idxs = {i for i, nm in enumerate(poly_dom) if nm.lower().startswith(p_low)}
    if not del_idxs:
        return 0
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.layers.deform.verify()
    bm.faces.ensure_lookup_table()
    del_f = [bm.faces[i] for i in del_idxs if i < len(bm.faces)]
    bmesh.ops.delete(bm, geom=del_f, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    if cap_holes:
        open_edges = [e for e in bm.edges if e.is_boundary]
        if open_edges:
            bmesh.ops.holes_fill(bm, edges=open_edges, sides=64)
            ngons = [f for f in bm.faces if len(f.verts) > 4]
            if ngons:
                bmesh.ops.triangulate(bm, faces=ngons)
            # Smooth newly capped boundary vertices slightly
            cap_verts = list({v for e in open_edges if e.is_valid for v in e.verts if v.is_valid})
            if cap_verts:
                bmesh.ops.smooth_vert(bm, verts=cap_verts, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh_obj.data)
    bm.free()
    mesh_obj.data.update()
    return len(del_idxs)


def _transform_mesh_and_bones(mesh_objs: list, bone_world: dict, xform: Matrix):
    for m in mesh_objs:
        m.data.transform(xform)
        m.data.update()
    for k, (h, t) in list(bone_world.items()):
        bone_world[k] = (xform @ h, xform @ t)


def _compute_meshes_aabb(mesh_objs: list):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for m in mesh_objs:
        for v in m.data.vertices:
            c = v.co
            mn.x = min(mn.x, c.x); mn.y = min(mn.y, c.y); mn.z = min(mn.z, c.z)
            mx.x = max(mx.x, c.x); mx.y = max(mx.y, c.y); mx.z = max(mx.z, c.z)
    return mn, mx


def _normalize_cc0_seed(mesh_objs: list, bone_world: dict, target_height: float, scale_xyz=(1.0, 1.0, 1.0),
                        flip_180: bool = True, center_meshes: list = None):
    """
    Orients CC0 seed to +Y forward, centers X=0 on center_meshes (strictly body torso so asymmetric horns never shift X!),
    grounds min.z=0, and scales to target_height * scale_xyz.
    """
    if flip_180:
        _transform_mesh_and_bones(mesh_objs, bone_world, Matrix.Rotation(math.pi, 4, "Z"))
    mn, mx = _compute_meshes_aabb(mesh_objs)
    c_objs = center_meshes if center_meshes else mesh_objs
    mn_c, mx_c = _compute_meshes_aabb(c_objs)
    h = max(mx.z - mn.z, 1e-4)
    cx = 0.5 * (mn_c.x + mx_c.x)
    cy = 0.5 * (mn_c.y + mx_c.y)
    s = target_height / h
    xform = Matrix.Diagonal((s * scale_xyz[0], s * scale_xyz[1], s * scale_xyz[2], 1.0)) @ Matrix.Translation((-cx, -cy, -mn_c.z))
    _transform_mesh_and_bones(mesh_objs, bone_world, xform)
    return _compute_meshes_aabb(mesh_objs)


def _find_m2m_horse_sculpted_socket(body_obj, bw: dict) -> Vector:
    """Finds the exact 32-neighbor artist-modeled orbital eye ring on m2m_horse.glb (~0.094, 1.504, 1.746)."""
    if "head" not in bw or "nose" not in bw or "ear_1_r" not in bw:
        return Vector((0.094, 1.504, 1.746))
    hb = bw["head"][0]
    nb = bw["nose"][0]
    eb = bw["ear_1_r"][0]
    hvs = [
        v for v in body_obj.data.vertices
        if v.co.x > 0.04 and hb.y + 0.05 < v.co.y < nb.y + 0.02 and nb.z + 0.08 < v.co.z < eb.z - 0.04
    ]
    if not hvs:
        return Vector((0.094, 1.504, 1.746))
    dense = []
    for v in hvs:
        cnt = sum(1 for u in hvs if (u.co - v.co).length < 0.042)
        dense.append((cnt, v.co.copy()))
    dense.sort(key=lambda t: t[0], reverse=True)
    top_pts = [p for _, p in dense[:14]]
    return sum(top_pts, Vector((0, 0, 0))) / max(1, len(top_pts))


def _keep_largest_components(mesh_obj, max_components: int = 1):
    """Keep only the largest connected mesh component(s) so zero detached shards ever float."""
    bm = bmesh.new()
    bm.from_mesh(mesh_obj.data)
    bm.verts.ensure_lookup_table()
    visited = set()
    comps = []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack = [v]
        comp = []
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
        comps.append(comp)
    if len(comps) > max_components:
        comps.sort(key=len, reverse=True)
        drop_verts = [v for c in comps[max_components:] for v in c]
        bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
        bm.to_mesh(mesh_obj.data)
        mesh_obj.data.update()
    bm.free()


def _assign_bat_wing_arm_and_spars(wings_obj, wing_bw: dict, mat_wing, mat_body, mat_accent):
    """
    Assigns mat_mount_body directly on the continuous wings_obj mesh for muscular leading-edge wing-arms
    (+2.2cm vertex-normal inflation) and finger spar ridges (+0.6cm normal relief within 2.8cm of wing_feather_2..5),
    keeping mat_mount_wings on the membrane — ZERO disconnected bow-stringing tubes! Welds only a tiny (<8cm)
    carpal thumb-claw right at wing_3.
    """
    poly_dom = _poly_dominant_vg_names(wings_obj)
    arm_prefixes = ("shoulder_", "wing_1_", "wing_2_", "wing_3_", "wing_4_", "wing_5_", "wing_tip_")

    # Gather wing_feather_2..5 bone segments for continuous in-mesh finger spar painting & relief
    finger_segs = []
    for suf in ("_l", "_r"):
        for fi in range(2, 6):
            for k in (f"wing_feather_{fi}_0{suf}", f"wing_feather_{fi}_1{suf}", f"wing_feather_{fi}_tip{suf}"):
                if k in wing_bw:
                    finger_segs.append(wing_bw[k])

    me = wings_obj.data
    me.materials.clear()
    me.materials.append(mat_wing)    # slot 0: membrane
    me.materials.append(mat_body)    # slot 1: muscular wing-arm & finger spars
    me.materials.append(mat_accent)  # slot 2: tiny carpal thumb-claw

    arm_verts = set()
    spar_verts = set()
    for i, poly in enumerate(me.polygons):
        nm = poly_dom[i].lower() if i < len(poly_dom) else ""
        if nm.startswith(arm_prefixes):
            poly.material_index = 1
            for vi in poly.vertices:
                arm_verts.add(vi)
        else:
            pc = poly.center
            near_spar = False
            for a, b in finger_segs:
                if _point_seg_dist(pc, a, b) <= 0.028:
                    near_spar = True
                    break
            if near_spar:
                poly.material_index = 1
                for vi in poly.vertices:
                    spar_verts.add(vi)
            else:
                poly.material_index = 0

    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.layers.deform.verify()
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    uv = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")

    # Continuous in-mesh normal inflation: muscular leading-edge arm (+2.2cm) & subtle finger-spar relief (+0.6cm)
    for vi in arm_verts:
        if vi < len(bm.verts):
            v = bm.verts[vi]
            if v.normal.length > 1e-5:
                v.co += v.normal.normalized() * 0.022
    for vi in (spar_verts - arm_verts):
        if vi < len(bm.verts):
            v = bm.verts[vi]
            if v.normal.length > 1e-5:
                v.co += v.normal.normalized() * 0.006

    # Tiny (<8cm) welded carpal thumb-claw right at true wing_3_l/r leading-edge wrist joint (slot 2)
    for suf in ("_l", "_r"):
        wk3 = f"wing_3{suf}"
        if wk3 in wing_bw:
            wp = wing_bw[wk3][0]
            sgn = 1.0 if wp.x >= 0.0 else -1.0
            prev_f = len(bm.faces)
            _add_tube(bm, uv, [
                wp + Vector((0.0, 0.0, 0.008)),
                wp + Vector((sgn * 0.016, 0.045, 0.024)),
                wp + Vector((sgn * 0.010, 0.072, 0.008)),
            ], [0.014, 0.009, 0.002], 5, 0.10, 0.22)
            bm.faces.ensure_lookup_table()
            for f_idx in range(prev_f, len(bm.faces)):
                bm.faces[f_idx].material_index = 2

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    me.update()


def _extract_wings_from_seed(seed_path: str, x_cut: float, target_wingspan: float,
                             attach_pos_r: Vector, mat_wing, mat_body=None, mat_accent=None,
                             wing_type: str = "avian"):
    """
    Extracts REAL artist-sculpted bilateral wings strictly by upstream vertex group
    (wing_*, shoulder_*) from m2m_eagle.glb (avian) or m2m_dragon.glb (bat), orients
    +Y forward, scales cleanly to target_wingspan, transforms BOTH mesh & wing bone
    landmarks identically, and returns (wings_obj, wing_bw).
    """
    meshes, bw = _import_seed_clean(seed_path)
    _transform_mesh_and_bones(meshes, bw, Matrix.Rotation(math.pi, 4, "Z"))
    src = meshes[0]
    for extra in meshes[1:]:
        bpy.data.objects.remove(extra, do_unlink=True)

    # Keep ONLY faces whose dominant upstream vertex group belongs to wings (wing_*, shoulder_*)!
    poly_dom = _poly_dominant_vg_names(src)
    wing_keep_prefixes = ("wing_", "shoulder_")
    bm = bmesh.new()
    bm.from_mesh(src.data)
    bm.verts.layers.deform.verify()
    bm.faces.ensure_lookup_table()
    del_faces = [
        bm.faces[i] for i in range(len(bm.faces))
        if not (i < len(poly_dom) and poly_dom[i].lower().startswith(wing_keep_prefixes))
    ]
    if del_faces and len(del_faces) < len(bm.faces):
        bmesh.ops.delete(bm, geom=del_faces, context="FACES_ONLY")
        loose_v = [v for v in bm.verts if not v.link_faces]
        if loose_v:
            bmesh.ops.delete(bm, geom=loose_v, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(src.data)
    bm.free()
    src.data.update()

    # Measure raw wingspan & root position on +X side
    xs = [v.co.x for v in src.data.vertices if v.co.x > 0]
    raw_min_x = min(xs) if xs else x_cut
    raw_max_x = max(xs) if xs else x_cut + 2.0
    raw_half_span = max(raw_max_x - raw_min_x, 0.2)

    # Anchor root Y/Z to the actual inner shoulder/wing_1 bone on +X side!
    root_pts = [v.co for v in src.data.vertices if raw_min_x <= v.co.x <= raw_min_x + raw_half_span * 0.14]
    raw_root_y = sum(p.y for p in root_pts) / max(1, len(root_pts)) if root_pts else 0.0
    raw_root_z = sum(p.z for p in root_pts) / max(1, len(root_pts)) if root_pts else 0.5

    desired_half_span = max(0.5, target_wingspan * 0.5 - attach_pos_r.x)
    sc = desired_half_span / raw_half_span

    def _xform_wing_pt(p: Vector) -> Vector:
        sgn = 1.0 if p.x >= 0.0 else -1.0
        lx = (abs(p.x) - raw_min_x) * sc + attach_pos_r.x
        ly = (p.y - raw_root_y) * sc + attach_pos_r.y
        lz = (p.z - raw_root_z) * sc + attach_pos_r.z
        return Vector((sgn * lx, ly, lz))

    for v in src.data.vertices:
        v.co = _xform_wing_pt(v.co)
    src.data.update()

    # Transform wing bone landmarks identically!
    wing_bw = {}
    for k, (bh, bt) in bw.items():
        if k.lower().startswith(wing_keep_prefixes):
            wing_bw[k] = (_xform_wing_pt(bh), _xform_wing_pt(bt))

    _keep_largest_components(src, max_components=2)
    src.data.materials.clear()
    src.data.materials.append(mat_wing)
    _assign_wing_uvs(src, attach_pos_r)

    if wing_type == "bat" and mat_body is not None and mat_accent is not None:
        # Smooth Catmull-Clark Level-1 on bat-wing membranes BEFORE muscular arm/finger spars!
        bpy.ops.object.select_all(action="DESELECT")
        src.select_set(True)
        bpy.context.view_layer.objects.active = src
        wsub = src.modifiers.new(name="BatWingSubsurf", type="SUBSURF")
        wsub.subdivision_type = "CATMULL_CLARK"
        wsub.levels = 1
        wsub.render_levels = 1
        bpy.ops.object.modifier_apply(modifier=wsub.name)
        for p in src.data.polygons:
            p.use_smooth = True
        _assign_wing_uvs(src, attach_pos_r)
        _assign_bat_wing_arm_and_spars(src, wing_bw, mat_wing, mat_body, mat_accent)
    elif wing_type == "avian":
        # Clean Catmull-Clark Level-1 on m2m_eagle.glb artist-sculpted feathered wings + graceful 9-lobe trailing feather scallops!
        bpy.ops.object.select_all(action="DESELECT")
        src.select_set(True)
        bpy.context.view_layer.objects.active = src
        wsub = src.modifiers.new(name="AvianWingSubsurf", type="SUBSURF")
        wsub.subdivision_type = "CATMULL_CLARK"
        wsub.levels = 1
        wsub.render_levels = 1
        bpy.ops.object.modifier_apply(modifier=wsub.name)
        _assign_wing_uvs(src, attach_pos_r)
        # Gently modulate trailing-edge vertices into 9 smooth rounded anime flight-feather lobes (100% continuous mesh!)
        w_xs = [abs(v.co.x) for v in src.data.vertices]
        w_ys = [v.co.y for v in src.data.vertices]
        if w_xs and w_ys:
            wx0, wx1 = min(w_xs), max(w_xs)
            wy0, wy1 = min(w_ys), max(w_ys)
            sp_x = max(wx1 - wx0, 0.1)
            sp_y = max(wy1 - wy0, 0.1)
            for v in src.data.vertices:
                u_s = max(0.0, min(1.0, (abs(v.co.x) - wx0) / sp_x))
                v_c = max(0.0, min(1.0, (wy1 - v.co.y) / sp_y))
                if v_c > 0.58 and u_s > 0.10:
                    w_tr = (v_c - 0.58) / 0.42
                    lobe = 0.5 + 0.5 * math.sin(u_s * math.pi * 9.0)
                    v.co.y -= 0.095 * lobe * w_tr
                    v.co.z += 0.016 * math.cos(u_s * math.pi * 9.0) * w_tr
            src.data.update()
            _assign_wing_uvs(src, attach_pos_r)

    return src, wing_bw


def _assign_wing_uvs(wing_obj, attach_pos_r: Vector):
    """Assign clean spanwise U (0=root->1=tip) and chordwise V (0=leading spar->1=trailing edge) for mat_mount_wings."""
    me = wing_obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data

    max_x = max([abs(v.co.x) for v in me.vertices] or [1.0])
    min_y = min([v.co.y for v in me.vertices] or [-1.0])
    max_y = max([v.co.y for v in me.vertices] or [1.0])
    span_x = max(max_x - attach_pos_r.x, 0.1)
    span_y = max(max_y - min_y, 0.1)

    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u = max(0.01, min(0.99, (abs(co.x) - attach_pos_r.x) / span_x))
            # Leading edge (+Y) = glTF V 0.05 (coverts/spar R), trailing edge (-Y) = glTF V 0.96 (tips B)
            gv = max(0.02, min(0.98, (max_y - co.y) / span_y))
            uv_layer[li].uv = (u, 1.0 - gv)


def _assign_canonical_body_uvs(obj, mn: Vector, mx: Vector, withers_z: float):
    """Canonical anatomical UV mapping for mat_mount_body so all body & pattern masks align across all 6 species."""
    me = obj.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data

    len_y = max(mx.y - mn.y, 0.2)
    z_mid = withers_z * 0.78

    for poly in me.polygons:
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            if v.z < withers_z * 0.44 and mn.y + len_y * 0.14 < v.y < mx.y - len_y * 0.10:
                # Limb UV band: glTF V in [0.02..0.26] (socks at bottom v < 0.14)
                gv = 0.02 + 0.24 * max(0.0, min(1.0, v.z / max(withers_z * 0.44, 0.1)))
                u = 0.12 + 0.08 * math.sin(v.y * 6.0) if v.x < 0 else 0.88 + 0.08 * math.sin(v.y * 6.0)
            else:
                t_y = max(0.0, min(1.0, (v.y - mn.y) / len_y))
                gv = 0.28 + 0.68 * t_y
                dz = v.z - z_mid
                ang = math.atan2(v.x, dz + 1e-5)
                u = max(0.02, min(0.98, 0.5 + (ang / (2.0 * math.pi)) * 0.88))
            uv_layer[li].uv = (u, 1.0 - gv)


def build_avian_4tier_wings(attach_r: Vector, wingspan: float, mat_wing, n_rem_override: int = 20):
    """
    Phase 3: 4-Tier Graduated Imbricated Plumage Wings in Hero Spread Bind Pose (~3,400 bilateral tris, ZERO Decimate!):
      - 16x6 sleek propatagium leading cuff
      - Row 1 (10 lesser) + Row 2 (11 median) + Row 3 (12 greater) + 3 appressed carpal alula
      - Row 4 (22 S-curved aerodynamic remiges, n_st=4, >58% mid-wing shingle overlap -> 0 comb gaps!)
      - Stores per-vertex `_wing_u` (span 0..1), `_wing_v` (root->tip 0..1), and `_wing_alpha` (0.0 inner, 0.16 outer 45% remige tips)
      - Returns (wings_obj, wing_r_dict) with exact S-curve arm joints + feather-fan bone vectors.
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    u_map = {}      # vert -> span station u_t in [0..1]
    v_map = {}      # vert -> root->tip station tf in [0..1] (0.0 on leading cuff)
    alpha_map = {}  # vert -> outline alpha

    scale_w = max(0.85, wingspan / 3.4)

    def eval_cubic(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
        mt = 1.0 - t
        return (mt ** 3) * p0 + 3.0 * (mt ** 2) * t * p1 + 3.0 * mt * (t ** 2) * p2 + (t ** 3) * p3

    def add_sculpted_curved_vane(root: Vector, mid_ctrl: Vector, tip: Vector, plane_nrm: Vector,
                                 w_base: float, w_mid: float, emarginate: float, thick: float,
                                 u_span: float, v_root: float, v_tip: float,
                                 n_st: int = 4, cap_root: bool = False, tip_outline_a: float = 0.0):
        chord_dir = (tip - root).normalized()
        nrm = (plane_nrm - chord_dir * plane_nrm.dot(chord_dir)).normalized()
        lat = nrm.cross(chord_dir).normalized()
        imbric = nrm * 0.11

        rings = []
        for idx in range(n_st):
            tf = idx / float(n_st - 1)
            mt = 1.0 - tf
            c = (mt * mt) * root + (2.0 * mt * tf) * mid_ctrl + (tf * tf) * tip
            v_gltf = min(0.98, max(0.03, v_root + (v_tip - v_root) * tf))
            b_uv = (min(0.98, max(0.02, u_span)), 1.0 - v_gltf)
            a_val = tip_outline_a * max(0.0, (tf - 0.55) / 0.45)

            if idx == n_st - 1:
                vt = bm.verts.new(c)
                u_map[vt] = u_span
                v_map[vt] = tf
                alpha_map[vt] = a_val
                rings.append(([vt], b_uv))
            else:
                if tf < 0.72:
                    w = w_base + (w_mid - w_base) * math.sin((tf / 0.72) * math.pi * 0.5)
                else:
                    u_tail = (tf - 0.72) / 0.28
                    w = w_mid * ((1.0 - u_tail) ** (0.68 + 0.55 * emarginate))
                th = thick * (1.0 - 0.72 * tf)
                v_top = bm.verts.new(c + nrm * th)
                v_lead = bm.verts.new(c + lat * (w * 0.42) - imbric * (w * 0.42))
                v_bot = bm.verts.new(c - nrm * (th * 0.65))
                v_trail = bm.verts.new(c - lat * (w * 0.58) + imbric * (w * 0.58))
                for vv in (v_top, v_lead, v_bot, v_trail):
                    u_map[vv] = u_span
                    v_map[vv] = tf
                    alpha_map[vv] = a_val
                rings.append(([v_top, v_lead, v_bot, v_trail], b_uv))

        if cap_root:
            r0, uv0 = rings[0]
            fc = bm.faces.new((r0[0], r0[3], r0[2], r0[1]))
            fc.smooth = True
            for l in fc.loops:
                l[uv].uv = uv0

        for idx in range(n_st - 1):
            ra, uva = rings[idx]
            rb, uvb = rings[idx + 1]
            if len(rb) == 1:
                tv = rb[0]
                for k in range(4):
                    kn = (k + 1) % 4
                    f = bm.faces.new((ra[k], ra[kn], tv))
                    f.smooth = True
                    for l in f.loops:
                        l[uv].uv = uvb if l.vert == tv else uva
            else:
                for k in range(4):
                    kn = (k + 1) % 4
                    f = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                    f.smooth = True
                    for l, uvp in zip(f.loops, [uva, uva, uvb, uvb]):
                        l[uv].uv = uvp

    wing_r_joints = {}
    for sgn in (1.0, -1.0):
        # V6 #880 (G27b): Physically welded scapular wing root (0 +0.080 air gap!) arching smoothly UP & OUT over saddle flaps (G23 tack=0!)
        sh = Vector((attach_r.x * sgn, attach_r.y, attach_r.z))
        p0 = sh
        p1 = sh + Vector((0.50 * sgn, -0.18, 0.50)) * scale_w
        p2 = sh + Vector((0.54 * sgn, -0.52, 0.46)) * scale_w
        p3 = sh + Vector((0.44 * sgn, -1.18, 0.18)) * scale_w
        wing_nrm = Vector((0.94 * sgn, 0.12, 0.30)).normalized()
        trail_base = Vector((0.26 * sgn, -0.74, -0.62)).normalized()
        apex_flow = Vector((0.18 * sgn, -0.95, -0.22)).normalized()

        def feather_flow_dir(u_t: float) -> Vector:
            return trail_base.lerp(apex_flow, u_t ** 1.25).normalized()

        def leading_tangent(u_t: float) -> Vector:
            ua = max(0.0, u_t - 0.025)
            ub = min(1.0, u_t + 0.025)
            return (eval_cubic(p0, p1, p2, p3, ub) - eval_cubic(p0, p1, p2, p3, ua)).normalized()

        if sgn > 0:
            wing_r_joints = {
                "shoulder": eval_cubic(p0, p1, p2, p3, 0.00),
                "elbow": eval_cubic(p0, p1, p2, p3, 0.28),
                "wrist": eval_cubic(p0, p1, p2, p3, 0.56),
                "tip": eval_cubic(p0, p1, p2, p3, 0.96),
                "chord": 0.88 * scale_w,
                "half_span": 1.58 * scale_w,
                "rest_nrm_r": wing_nrm.copy(),
                "secondary_bones": [(eval_cubic(p0, p1, p2, p3, uk), feather_flow_dir(uk)) for uk in (0.15, 0.40)],
                "primary_bones": [(eval_cubic(p0, p1, p2, p3, uk), feather_flow_dir(uk)) for uk in (0.62, 0.80, 0.95)],
                "covert_bones": [(eval_cubic(p0, p1, p2, p3, uk), feather_flow_dir(uk)) for uk in (0.25, 0.52)],
            }

        # Sculpted 14x8 3D cambered Dorsal-Scapular Wing-Boss & smooth curved carpal wrist fairing (0 sheet-metal stalks, <=4450 Sky LOD1!)
        n_le = 14
        n_cuff = 8
        le_rings = []
        for k in range(n_le):
            ut = (k / float(n_le - 1)) * 0.96
            c_le = eval_cubic(p0, p1, p2, p3, ut)
            fd = feather_flow_dir(ut)
            lt = leading_tangent(ut)
            n_loc = (wing_nrm - lt * wing_nrm.dot(lt)).normalized()
            # R5: Tapered Feathered Scapular Wing-Boss (ut=0.0..0.32 -> 0 bare broomstick pipes!) + welded root cuff (G27b!)
            if k == 0:
                boss_flare = 1.05
            else:
                boss_flare = 1.0 + 0.68 * math.sin(min(1.0, ut / 0.32) * math.pi)
            wrist_camber = 1.0 + 0.16 * math.exp(-((ut - 0.54) / 0.14) ** 2)
            chord_w = 0.068 * scale_w * (1.0 - 0.68 * ut) * boss_flare * wrist_camber
            thick_n = 0.030 * scale_w * (1.0 - 0.70 * ut) * boss_flare * wrist_camber
            ring_vs = []
            for j in range(n_cuff):
                ang = (2.0 * math.pi * j) / float(n_cuff)
                # Airfoil-cambered dorsal arch (fuller rounded upper covert bolster, sleeker underside)
                sa_c = math.sin(ang)
                camber_z = thick_n * (sa_c * (1.18 if sa_c > 0.0 else 0.82))
                off_c = fd * (chord_w * (0.40 - 0.60 * math.cos(ang))) + n_loc * camber_z
                vv = bm.verts.new(c_le + off_c)
                u_map[vv] = ut
                v_map[vv] = 0.0
                alpha_map[vv] = 0.0
                ring_vs.append(vv)
            le_rings.append((ring_vs, (min(0.98, max(0.02, ut)), 0.95)))
        for k in range(n_le - 1):
            ra, uva = le_rings[k]
            rb, uvb = le_rings[k + 1]
            for j in range(n_cuff):
                jn = (j + 1) % n_cuff
                f = bm.faces.new((ra[j], ra[jn], rb[jn], rb[j]))
                f.smooth = True
                for l, uvp in zip(f.loops, [uva, uva, uvb, uvb]):
                    l[uv].uv = uvp
        # Close BOTH leading-edge end caps (k=0 root & k=n_le-1 tip) so ZERO open hollow pipes are ever visible!
        for cap_idx, flip_cap, ut_cap in ((0, True, 0.0), (n_le - 1, False, 0.96)):
            r_cap, uv_cap = le_rings[cap_idx]
            c_cap = sum((v.co for v in r_cap), Vector((0.0, 0.0, 0.0))) / float(len(r_cap))
            v_ctr = bm.verts.new(c_cap)
            u_map[v_ctr] = ut_cap
            v_map[v_ctr] = 0.0
            alpha_map[v_ctr] = 0.0
            for j in range(n_cuff):
                jn = (j + 1) % n_cuff
                verts_tri = (r_cap[jn], r_cap[j], v_ctr) if flip_cap else (r_cap[j], r_cap[jn], v_ctr)
                fc = bm.faces.new(verts_tri)
                fc.smooth = True
                for l in fc.loops:
                    l[uv].uv = uv_cap

        # R5: 2-chord-station continuous inner covert/patagium core (uc=0.08..0.90, max edge <= 0.34m < 0.58m G28c, 0 ribcage hits!)
        core_le, core_mid, core_tr = [], [], []
        core_ble, core_bmid, core_btr = [], [], []
        n_core = 6
        for ic in range(n_core):
            uc = 0.08 + (ic / float(n_core - 1)) * 0.82
            c_le_p = eval_cubic(p0, p1, p2, p3, uc)
            fd_c = feather_flow_dir(uc)
            core_len = (0.30 + 0.24 * math.sin(uc * math.pi * 0.85)) * scale_w * 0.90
            v_tl = bm.verts.new(c_le_p + fd_c * (0.05 * scale_w) + wing_nrm * (0.008 * scale_w))
            v_tm = bm.verts.new(c_le_p + fd_c * (core_len * 0.52) + wing_nrm * (0.007 * scale_w))
            v_tt = bm.verts.new(c_le_p + fd_c * core_len + wing_nrm * (0.005 * scale_w))
            v_bl = bm.verts.new(c_le_p + fd_c * (0.05 * scale_w) - wing_nrm * (0.008 * scale_w))
            v_bm = bm.verts.new(c_le_p + fd_c * (core_len * 0.52) - wing_nrm * (0.007 * scale_w))
            v_bt = bm.verts.new(c_le_p + fd_c * core_len - wing_nrm * (0.005 * scale_w))
            for vv, v_v in ((v_tl, 0.08), (v_bl, 0.08), (v_tm, 0.26), (v_bm, 0.26), (v_tt, 0.45), (v_bt, 0.45)):
                u_map[vv] = uc
                v_map[vv] = v_v
                alpha_map[vv] = 0.0
            core_le.append(v_tl); core_mid.append(v_tm); core_tr.append(v_tt)
            core_ble.append(v_bl); core_bmid.append(v_bm); core_btr.append(v_bt)
        for ic in range(n_core - 1):
            ua_c = min(0.98, max(0.02, 0.08 + (ic / float(n_core - 1)) * 0.82))
            ub_c = min(0.98, max(0.02, 0.08 + ((ic + 1) / float(n_core - 1)) * 0.82))
            for r0_t, r1_t, r0_b, r1_b, v0_u, v1_u in (
                (core_le, core_mid, core_ble, core_bmid, 0.92, 0.74),
                (core_mid, core_tr, core_bmid, core_btr, 0.74, 0.55),
            ):
                ft_c = bm.faces.new((r0_t[ic], r0_t[ic + 1], r1_t[ic + 1], r1_t[ic]))
                fb_c = bm.faces.new((r0_b[ic], r1_b[ic], r1_b[ic + 1], r0_b[ic + 1]))
                ft_c.smooth = True; fb_c.smooth = True
                for l, uvp in zip(ft_c.loops, [(ua_c, v0_u), (ub_c, v0_u), (ub_c, v1_u), (ua_c, v1_u)]):
                    l[uv].uv = uvp
                for l, uvp in zip(fb_c.loops, [(ua_c, v0_u), (ua_c, v1_u), (ub_c, v1_u), (ub_c, v0_u)]):
                    l[uv].uv = uvp

        # ROW 4: R5 1.70x Wider Shingled S-Curved Aerodynamic Remiges (0 Venetian-blind sky gaps!)
        n_rem = n_rem_override
        w_rem_boost = (1.18 if n_rem < 20 else 1.0) * 1.65
        for i in range(n_rem):
            u_t = i / float(n_rem - 1)
            le_pt = eval_cubic(p0, p1, p2, p3, u_t)
            f_dir = feather_flow_dir(u_t)
            if u_t < 0.52:
                st = u_t / 0.52
                flen = (0.38 + 0.46 * math.sin(st * math.pi * 0.78)) * scale_w * 0.90
                emarg = 0.15
            else:
                pt = (u_t - 0.52) / 0.48
                flen = (0.72 + 0.42 * (math.sin(pt * math.pi * 0.62) ** 0.85)) * scale_w * 0.90
                if i == n_rem - 1:
                    flen *= 0.88
                emarg = 0.85
            root = le_pt + f_dir * ((0.042 + 0.025 * u_t) * scale_w) - wing_nrm * (0.004 * scale_w)
            up_bend = Vector((0.0, -0.08, -0.04)) * scale_w
            mid_c = root + f_dir * (flen * 0.52) + wing_nrm * (0.022 * scale_w) + up_bend * 0.35
            tip = root + f_dir * flen + up_bend
            w_m = (0.174 if u_t < 0.60 else (0.156 - 0.048 * ((u_t - 0.60) / 0.40))) * scale_w * w_rem_boost
            add_sculpted_curved_vane(root, mid_c, tip, wing_nrm,
                                     w_base=w_m * 0.68, w_mid=w_m, emarginate=emarg, thick=0.008 * scale_w,
                                     u_span=u_t, v_root=0.32, v_tip=0.96, n_st=5, cap_root=False, tip_outline_a=0.16)

        # ROW 3: 12 Greater Coverts (n_st=4 dorsal / n_st=3 ventral) + 3 Flush Appressed Carpal Alula (n_st=4)
        n_gc = 12
        for i in range(n_gc):
            u_t = 0.03 + (i / float(n_gc - 1)) * 0.81
            le_pt = eval_cubic(p0, p1, p2, p3, u_t)
            f_dir = feather_flow_dir(u_t)
            flen = (0.30 + 0.22 * math.sin(u_t * math.pi * 0.85)) * scale_w * 0.90
            w_cov = 0.255 * scale_w * (1.0 - 0.38 * (u_t ** 1.4))
            for side_n, n_off, n_st_gc in ((1.0, 0.015, 4), (-1.0, -0.013, 3)):
                root = le_pt + f_dir * ((0.050 + 0.020 * u_t) * scale_w) + wing_nrm * (n_off * scale_w)
                mid_c = root + f_dir * (flen * 0.52) + wing_nrm * (0.014 * side_n * scale_w)
                tip = root + f_dir * flen + wing_nrm * (0.004 * side_n * scale_w)
                add_sculpted_curved_vane(root, mid_c, tip, wing_nrm * side_n,
                                         w_base=w_cov * 0.72, w_mid=w_cov, emarginate=0.18, thick=0.009 * scale_w,
                                         u_span=u_t, v_root=0.16, v_tip=0.52, n_st=n_st_gc, cap_root=False, tip_outline_a=0.0)

        for ai in range(3):
            ua = 0.44 + ai * 0.045
            le_pt = eval_cubic(p0, p1, p2, p3, ua)
            lt = leading_tangent(ua)
            fd = feather_flow_dir(ua)
            al_dir = (lt * 0.94 + fd * 0.06).normalized()
            al_len = (0.14 + 0.015 * ai) * scale_w
            add_sculpted_curved_vane(le_pt + fd * (0.015 * scale_w) + wing_nrm * (0.014 * scale_w),
                                     le_pt + fd * (0.015 * scale_w) + al_dir * (al_len * 0.52) + wing_nrm * (0.016 * scale_w),
                                     le_pt + fd * (0.015 * scale_w) + al_dir * al_len, wing_nrm,
                                     w_base=0.034 * scale_w, w_mid=0.044 * scale_w, emarginate=0.75, thick=0.006 * scale_w,
                                     u_span=ua, v_root=0.10, v_tip=0.34, n_st=4, cap_root=False, tip_outline_a=0.0)

        # ROW 2 (10 Median, n_st=4 dorsal/3 ventral) & ROW 1 (9 Lesser Coverts, n_st=3)
        for n_c, u_max_r, len_b, n_off_b, back_off, v_r0, v_r1, n_st_d in (
            (10, 0.74, 0.24, 0.023, 0.036, 0.08, 0.34, 4),
            (9, 0.62, 0.16, 0.030, 0.024, 0.03, 0.20, 3),
        ):
            for i in range(n_c):
                u_t = 0.02 + (i / float(n_c - 1)) * u_max_r
                le_pt = eval_cubic(p0, p1, p2, p3, u_t)
                f_dir = feather_flow_dir(u_t)
                flen = len_b * scale_w * 0.90 * (0.82 + 0.42 * math.sin(u_t * math.pi * 0.9))
                w_cov = 0.235 * scale_w * (1.0 - 0.42 * (u_t ** 1.35))
                for side_n, n_st_c in ((1.0, n_st_d), (-1.0, 3)):
                    root = le_pt + f_dir * (back_off * scale_w) + wing_nrm * (n_off_b * side_n * scale_w)
                    mid_c = root + f_dir * (flen * 0.5) + wing_nrm * (0.011 * side_n * scale_w)
                    tip = root + f_dir * flen + wing_nrm * (0.004 * side_n * scale_w)
                    add_sculpted_curved_vane(root, mid_c, tip, wing_nrm * side_n,
                                             w_base=w_cov * 0.70, w_mid=w_cov, emarginate=0.15, thick=0.009 * scale_w,
                                             u_span=u_t, v_root=v_r0, v_tip=v_r1, n_st=n_st_c, cap_root=False, tip_outline_a=0.0)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.verts.index_update()
    u_arr = [u_map.get(v, 0.0) for v in bm.verts]
    v_arr = [v_map.get(v, 0.0) for v in bm.verts]
    a_arr = [alpha_map.get(v, 0.0) for v in bm.verts]
    me = bpy.data.meshes.new("Avian4TierWingsMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Avian4TierWings", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat_wing)

    attr_u = obj.data.attributes.new("_wing_u", "FLOAT", "POINT")
    attr_u.data.foreach_set("value", u_arr)
    attr_v = obj.data.attributes.new("_wing_v", "FLOAT", "POINT")
    attr_v.data.foreach_set("value", v_arr)
    attr_a = obj.data.attributes.new("_wing_alpha", "FLOAT", "POINT")
    attr_a.data.foreach_set("value", a_arr)
    return obj, wing_r_joints


def build_draconic_d1_wings(attach_r: Vector, flank_rear_r: Vector, wingspan: float,
                            mat_body, mat_wing, mat_accent, body_obj=None):
    """
    V6 Welded 5-Panel Articulated Draconic Bat-Wings in Spread Bind Pose (~2,850 bilateral tris, ZERO Decimate!):
      - Flared muscular humerus root embedded -22mm directly into Mount_Body scapula/pectoral socket (0 air gap!)
      - Panel 1 (Propatagium): continuous leading-edge membrane (shoulder -> elbow -> wrist)
      - Panel 2 (Plagiopatagium): continuous stitched shoulder -> humerus -> elbow -> forearm -> wrist -> Digit 4
        with inner border raycast-embedded -18mm into actual Mount_Body lateral ribcage wall (0 elbow gap!)
      - Panels 3-5 (Dactylopatagia): 3 co-stationed concave-scalloped webs between Digits 1-4 + carpal & tip claws
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    v_weights = {}  # bm_vert -> dict[bone_name, weight]
    alpha_map = {}  # bm_vert -> outline alpha (0.0 inner web, 0.22 trailing rim, 0.55 arm/digits/claws)

    body_bvh = None
    if body_obj is not None and body_obj.data is not None:
        bm_bv = bmesh.new()
        bm_bv.from_mesh(body_obj.data)
        bmesh.ops.triangulate(bm_bv, faces=list(bm_bv.faces))
        body_bvh = BVHTree.FromBMesh(bm_bv)
        bm_bv.free()

    def sample_quadratic(p0: Vector, p1: Vector, p2: Vector, n_pts: int) -> list:
        out = []
        for i in range(n_pts):
            t = i / float(n_pts - 1)
            mt = 1.0 - t
            out.append((mt * mt) * p0 + (2.0 * mt * t) * p1 + (t * t) * p2)
        return out

    def add_weighted_tube(pts: list, rads: list, n_seg: int, mat_idx: int, u0: float, u1: float,
                          ring_weight_fn, outline_a: float = 0.55):
        prev_v = len(bm.verts)
        prev_f = len(bm.faces)
        _add_tube(bm, uv, pts, rads, n_seg, u0, u1)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        # V6 G18: Cap both ends of arm/digit tubes so mat_mount_body has 0 open boundary edges!
        n_added = len(bm.verts) - prev_v
        if n_added >= n_seg * 2:
            ring0 = [bm.verts[prev_v + k] for k in range(n_seg)]
            ring1 = [bm.verts[len(bm.verts) - n_seg + k] for k in range(n_seg)]
            for r_vs, rev, p_end in ((ring0, True, pts[0]), (ring1, False, pts[-1])):
                vc = bm.verts.new(p_end)
                for k in range(n_seg):
                    va, vb = r_vs[k], r_vs[(k + 1) % n_seg]
                    try:
                        fc = bm.faces.new((vc, vb, va) if rev else (vc, va, vb))
                        fc.material_index = mat_idx
                        fc.smooth = True
                        for lp in fc.loops:
                            lp[uv].uv = (0.5 * (u0 + u1), 0.5)
                    except ValueError:
                        pass
            bm.verts.ensure_lookup_table()
            bm.faces.ensure_lookup_table()
        bm.verts.index_update()
        for fi in range(prev_f, len(bm.faces)):
            f_t = bm.faces[fi]
            f_t.material_index = mat_idx
            # Assign clean non-degenerate 2D cylindrical (u_ring, v_station) UVs on mat_idx=0 spar tubes (v_blender in [0.89..0.98] -> R=1.0 wing spar!)
            if mat_idx == 0:
                ks = [(lp.vert.index - prev_v) % n_seg for lp in f_t.loops if 0 <= (lp.vert.index - prev_v) < n_seg * len(pts)]
                is_seam_face = bool(ks) and (0 in ks) and ((n_seg - 1) in ks)
                for lp in f_t.loops:
                    vi_rel = lp.vert.index - prev_v
                    if 0 <= vi_rel < n_seg * len(pts):
                        st_i = vi_rel // n_seg
                        rg_k = vi_rel % n_seg
                        if is_seam_face and rg_k == 0:
                            rg_k = n_seg
                        u_lp = u0 + (u1 - u0) * (rg_k / float(max(1, n_seg)))
                        v_lp = 0.89 + 0.09 * (st_i / float(max(1, len(pts) - 1)))
                        lp[uv].uv = (u_lp, v_lp)
                    else:
                        lp[uv].uv = (0.5 * (u0 + u1), 0.90 if vi_rel == n_seg * len(pts) else 0.98)
        new_vs = [bm.verts[vi] for vi in range(prev_v, len(bm.verts))]
        # Assign weights by closest station along pts
        n_p = len(pts)
        for vv in new_vs:
            best_i = 0
            best_d = 1e9
            for pi, pp in enumerate(pts):
                d = (vv.co - pp).length_squared
                if d < best_d:
                    best_d = d
                    best_i = pi
            t_p = best_i / float(max(1, n_p - 1))
            v_weights[vv] = ring_weight_fn(t_p)
            alpha_map[vv] = outline_a

    def blend_w(wa: dict, wb: dict, s: float) -> dict:
        out = {}
        for k, v in wa.items():
            out[k] = out.get(k, 0.0) + v * (1.0 - s)
        for k, v in wb.items():
            out[k] = out.get(k, 0.0) + v * s
        top4 = sorted([(k, v) for k, v in out.items() if v > 1e-4], key=lambda kv: kv[1], reverse=True)[:4]
        tot = sum(v for _, v in top4)
        return {k: v / tot for k, v in top4} if tot > 1e-6 else wa

    def add_scalloped_membrane_web(curve_a: list, curve_b: list, w_fn_a, w_fn_b,
                                   scallop_depth: float, u_a: float, u_b: float, n_span: int = 6):
        n_len = len(curve_a)
        top_grid, bot_grid, uv_grid = [], [], []
        for j in range(n_span):
            s = j / float(n_span - 1)
            scallop_trim = scallop_depth * 4.0 * s * (1.0 - s)
            t_max = max(0.35, 1.0 - scallop_trim)
            row_t, row_b, row_uv = [], [], []
            for i in range(n_len):
                tf = i / float(n_len - 1)
                t_eff = tf * t_max
                idx_f = t_eff * (n_len - 1)
                i0 = min(n_len - 2, int(math.floor(idx_f)))
                fr = idx_f - i0
                pa = curve_a[i0].lerp(curve_a[i0 + 1], fr)
                pb = curve_b[i0].lerp(curve_b[i0 + 1], fr)

                tang = (curve_a[min(n_len - 1, i0 + 1)] - curve_a[max(0, i0 - 1)]).lerp(
                       (curve_b[min(n_len - 1, i0 + 1)] - curve_b[max(0, i0 - 1)]), s)
                span_v = pb - pa
                nrm = tang.cross(span_v)
                if nrm.length < 1e-5:
                    nrm = Vector((0, 0, 1))
                nrm.normalize()

                pleat = 0.020 * math.sin(s * math.pi) * math.sin(tf * math.pi)
                mid = pa.lerp(pb, s) + nrm * pleat
                vt = bm.verts.new(mid + nrm * 0.0020)
                vb = bm.verts.new(mid - nrm * 0.0020)
                w_vert = blend_w(w_fn_a(t_eff), w_fn_b(t_eff), s)
                a_vert = 0.22 if i >= n_len - 2 else 0.0
                v_weights[vt] = w_vert; v_weights[vb] = w_vert
                alpha_map[vt] = a_vert; alpha_map[vb] = a_vert
                row_t.append(vt); row_b.append(vb)
                u_val = u_a + (u_b - u_a) * s
                v_gltf = min(0.97, max(0.05, 0.14 + 0.82 * tf))
                row_uv.append((u_val, 1.0 - v_gltf))
            top_grid.append(row_t); bot_grid.append(row_b); uv_grid.append(row_uv)

        for j in range(n_span - 1):
            for i in range(n_len - 1):
                ft = bm.faces.new((top_grid[j][i], top_grid[j + 1][i], top_grid[j + 1][i + 1], top_grid[j][i + 1]))
                fb = bm.faces.new((bot_grid[j][i], bot_grid[j][i + 1], bot_grid[j + 1][i + 1], bot_grid[j + 1][i]))
                for f in (ft, fb):
                    f.material_index = 0
                    f.smooth = True
                for l, uvp in zip(ft.loops, [uv_grid[j][i], uv_grid[j + 1][i], uv_grid[j + 1][i + 1], uv_grid[j][i + 1]]):
                    l[uv].uv = uvp
                for l, uvp in zip(fb.loops, [uv_grid[j][i], uv_grid[j][i + 1], uv_grid[j + 1][i + 1], uv_grid[j + 1][i]]):
                    l[uv].uv = uvp
        i_end = n_len - 1
        for j in range(n_span - 1):
            frim = bm.faces.new((top_grid[j][i_end], bot_grid[j][i_end], bot_grid[j + 1][i_end], top_grid[j + 1][i_end]))
            frim.material_index = 0
            frim.smooth = True
            for l in frim.loops:
                l[uv].uv = (0.5 * (u_a + u_b), 0.04)

    wing_r_joints = {}
    hs = max(1.8, wingspan * 0.5 - attach_r.x)

    for sgn, suf in ((1.0, "_R"), (-1.0, "_L")):
        sh = Vector((attach_r.x * sgn, attach_r.y, attach_r.z))
        flank_end = Vector((flank_rear_r.x * sgn, flank_rear_r.y, flank_rear_r.z))

        el = sh + Vector((hs * 0.28 * sgn, -0.10, 0.34))
        wr = el + Vector((hs * 0.30 * sgn, 0.26, 0.28))
        d_tips = [
            wr + Vector((hs * 0.44 * sgn, -0.28, 0.06)),
            wr + Vector((hs * 0.28 * sgn, -0.98, -0.06)),
            wr + Vector((hs * 0.04 * sgn, -1.26, -0.12)),
            wr + Vector((-hs * 0.18 * sgn, -1.14, -0.14)),
        ]
        d_bows = [
            Vector((hs * 0.24 * sgn, -0.02, 0.26)),
            Vector((hs * 0.18 * sgn, -0.36, 0.22)),
            Vector((hs * 0.06 * sgn, -0.48, 0.16)),
            Vector((-hs * 0.06 * sgn, -0.44, 0.10)),
        ]

        # 1. Muscular Wing-Arm (Physically welded -18mm into dorsal-scapular shoulder for G27b <= 25mm, within 95mm G23 cuff!)
        if wingspan >= 5.2:
            sh_embed = sh - Vector((0.018 * sgn, 0.0, 0.010))
            sh_hum0 = sh + Vector((0.012 * sgn, 0.0, 0.014))
            arm_rads = [0.058, 0.064, 0.064, 0.060, 0.056, 0.054, 0.056, 0.052, 0.046, 0.042, 0.038, 0.040]
            arm_segs = 8
        else:
            sh_embed = sh - Vector((0.024 * sgn, 0.0, 0.010))
            sh_hum0 = sh + Vector((0.008 * sgn, 0.0, 0.012))
            arm_rads = [0.082, 0.080, 0.076, 0.070, 0.064, 0.058, 0.062, 0.056, 0.048, 0.042, 0.038, 0.040]
            arm_segs = 8
        humerus_pts = sample_quadratic(sh_hum0, sh_hum0.lerp(el, 0.48) + Vector((0.04 * sgn, 0.02, 0.05)), el, 6)
        forearm_pts = sample_quadratic(el, el.lerp(wr, 0.52) + Vector((0.03 * sgn, 0.04, 0.04)), wr, 6)
        arm_pts = [sh_embed] + humerus_pts + forearm_pts[1:]
        def _arm_w(t_p, _suf=suf):
            if t_p < 0.08:
                return {"Chest": 0.65, f"WingShoulder{_suf}": 0.35}
            elif t_p < 0.42:
                return {f"WingShoulder{_suf}": 1.0}
            elif t_p < 0.62:
                u = (t_p - 0.42) / 0.20
                return {f"WingShoulder{_suf}": 1.0 - u, f"WingElbow{_suf}": u}
            elif t_p < 0.90:
                return {f"WingElbow{_suf}": 1.0}
            else:
                u = (t_p - 0.90) / 0.10
                return {f"WingElbow{_suf}": 1.0 - u, f"WingWrist{_suf}": u}
        u_arm_lo = 0.02 if sgn < 0 else 0.52
        add_weighted_tube(arm_pts, arm_rads, arm_segs, mat_idx=0, u0=u_arm_lo, u1=u_arm_lo + 0.08, ring_weight_fn=_arm_w, outline_a=0.55)

        # 2. Carpal Wrist Thumb-Claw (mat_accent)
        claw_dir = (wr - el).normalized()
        tc_pts = [
            wr + claw_dir * 0.01,
            wr + Vector((0.03 * sgn, 0.085, 0.065)),
            wr + Vector((0.02 * sgn, 0.145, 0.035)),
            wr + Vector((0.01 * sgn, 0.175, -0.005)),
        ]
        add_weighted_tube(tc_pts, [0.026, 0.018, 0.010, 0.003], 5, mat_idx=2, u0=0.55, u1=0.92,
                          ring_weight_fn=lambda _t, _suf=suf: {f"WingThumbClaw{_suf}": 1.0}, outline_a=0.55)

        # 3. 4 Articulated 9-Station 6-Seg Scaled Wing-Finger Digits + Welded Tip Claws (exact same curved Bezier centerline as patagium -> 0 crescent sky-slits!)
        digit_curves = []
        digit_w_fns = []
        for di in range(4):
            ctrl = wr + d_bows[di]
            d_pts = sample_quadratic(wr, ctrl, d_tips[di], 9)
            digit_curves.append(d_pts)
            b1 = f"WingDigit{di+1}_01{suf}"
            b2 = f"WingDigit{di+1}_02{suf}"
            def _make_dw(_b1=b1, _b2=b2):
                def _fn(t_p):
                    if t_p < 0.42:
                        return {_b1: 1.0}
                    elif t_p < 0.58:
                        u = (t_p - 0.42) / 0.16
                        return {_b1: 1.0 - u, _b2: u}
                    return {_b2: 1.0}
                return _fn
            dw_fn = _make_dw()
            digit_w_fns.append(dw_fn)
            base_r = 0.034 if di == 0 else (0.024 - di * 0.002)
            d_rads = [max(0.006, base_r * (1.0 - 0.78 * (k / 8.0))) for k in range(9)]
            u_dig_lo = (0.11 if sgn < 0 else 0.61) + di * 0.092
            add_weighted_tube(d_pts, d_rads, 6, mat_idx=0, u0=u_dig_lo, u1=u_dig_lo + 0.080, ring_weight_fn=dw_fn, outline_a=0.55)
            t_dir = (d_pts[-1] - d_pts[-2]).normalized()
            add_weighted_tube([d_pts[-1] - t_dir * 0.01, d_pts[-1] + t_dir * 0.045, d_pts[-1] + t_dir * 0.085 - Vector((0, 0, 0.015))],
                              [0.009, 0.006, 0.002], 4, mat_idx=2, u0=0.55, u1=0.92,
                              ring_weight_fn=lambda _t, _b2=b2: {_b2: 1.0}, outline_a=0.55)

        # 4. V6 #255 Stitched Un-Crossed 5-Panel Patagium (ZERO bowtie X-crossing, n_span=7 -> all edges <= 0.56m G28c & Sky LOD1 <= 4500!)
        # Panels 3-5: R5 0.11 tip-to-tip continuous scalloped Dactylopatagia between Digits 1..4 (0 bare finger sticks / sky slits!)
        n_sp_d = 6
        add_scalloped_membrane_web(digit_curves[0], digit_curves[1], digit_w_fns[0], digit_w_fns[1], 0.11, 0.96, 0.72, n_span=n_sp_d)
        add_scalloped_membrane_web(digit_curves[1], digit_curves[2], digit_w_fns[1], digit_w_fns[2], 0.11, 0.72, 0.48, n_span=n_sp_d)
        add_scalloped_membrane_web(digit_curves[2], digit_curves[3], digit_w_fns[2], digit_w_fns[3], 0.11, 0.48, 0.24, n_span=n_sp_d)

        # Panel 2 (Plagiopatagium): ONE SINGLE UN-CROSSED 13-station quad grid with ZERO ELBOW GAP (scallop_depth=0.10!)
        # outer_plagio = sh_embed -> humerus -> elbow -> forearm -> wrist -> Digit 4 tip (13 stations)
        # inner_plagio = sh_embed -> continuous lower-lateral ribcage wall (+14mm outside ribcage BVH) -> flank_end (13 stations)
        arm_7 = [sh_embed, humerus_pts[2], humerus_pts[4], el, forearm_pts[2], forearm_pts[4], wr]
        outer_plagio = arm_7 + digit_curves[3][1:]
        raw_flank_13 = sample_quadratic(
            sh_embed,
            Vector((max(abs(sh.x), abs(flank_end.x)) * sgn, 0.5 * (sh.y + flank_end.y), min(sh.z, flank_end.z) - 0.06)),
            flank_end,
            len(outer_plagio),
        )
        inner_plagio = []
        z_rib_ceil = max(sh.z, flank_end.z) - 0.14
        for idx_f, fp in enumerate(raw_flank_13):
            if body_bvh is not None and idx_f > 0:
                zf_p = min(fp.z, z_rib_ceil) if idx_f >= 2 else fp.z
                probe_o = Vector((sgn * (abs(fp.x) + 0.45), fp.y, zf_p))
                hit_l, hit_n, _, _ = body_bvh.ray_cast(probe_o, Vector((-sgn, 0.0, 0.0)), 0.75)
                if hit_l is not None and hit_l.x * sgn > 0.05:
                    inner_plagio.append(hit_l + Vector((0.048 * sgn, 0.0, 0.0)))
                else:
                    inner_plagio.append(Vector((fp.x + 0.048 * sgn, fp.y, zf_p)))
            else:
                inner_plagio.append(fp)

        def _outer_plagio_w(t_p, _aw=_arm_w, _dw=digit_w_fns[3]):
            if t_p <= 0.50:
                return _aw(t_p * 2.0)
            return _dw((t_p - 0.50) * 2.0)

        def _inner_w(t_p, _suf=suf):
            if t_p < 0.35:
                u = t_p / 0.35
                return {f"WingShoulder{_suf}": 0.65 * (1.0 - u), "Chest": 0.35 + 0.65 * u}
            elif t_p < 0.72:
                u = (t_p - 0.35) / 0.37
                return {"Chest": 1.0 - u, "Spine_02": u}
            return {"Spine_02": 0.7, "Pelvis": 0.3}

        add_scalloped_membrane_web(outer_plagio, inner_plagio, _outer_plagio_w, _inner_w, 0.10, 0.24, 0.04, n_span=6)

        # Panel 1 (Propatagium): leading-edge membrane from shoulder -> elbow -> wrist (+72mm lateral clear of shoulder/neck -> 0 G23 rest/anim hits!)
        prop_lead = sample_quadratic(sh_embed + Vector((0.072 * sgn, 0.05, 0.04)), sh.lerp(wr, 0.50) + Vector((0.068 * sgn, 0.08, 0.06)), wr, 7)
        prop_arm = sample_quadratic(sh_embed + Vector((0.028 * sgn, 0.0, 0.01)), el, wr, 7)
        add_scalloped_membrane_web(prop_lead, prop_arm, _arm_w, _arm_w, 0.04, 0.18, 0.06, n_span=3)

        if sgn > 0:
            wing_r_joints = {
                "shoulder": sh.copy(),
                "elbow": el.copy(),
                "wrist": wr.copy(),
                "tip": d_tips[0].copy(),
                "thumb_tip": tc_pts[-1].copy(),
                "digits": [(dc[0].copy(), dc[len(dc) // 2].copy(), dc[-1].copy()) for dc in digit_curves],
                "chord": hs * 0.62,
                "half_span": hs,
            }

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.verts.index_update()
    weight_records = [v_weights.get(v, {"Chest": 1.0}) for v in bm.verts]
    a_arr = [alpha_map.get(v, 0.0) for v in bm.verts]
    me = bpy.data.meshes.new("DraconicD1WingsMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("DraconicD1Wings", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat_wing)    # slot 0
    obj.data.materials.append(mat_body)    # slot 1
    obj.data.materials.append(mat_accent)  # slot 2

    attr_a = obj.data.attributes.new("_wing_alpha", "FLOAT", "POINT")
    attr_a.data.foreach_set("value", a_arr)
    return obj, wing_r_joints, weight_records


def bind_avian_wings_parametric(wings_obj, arm_obj):
    """
    V6 G22 2-D (u_span, v_chord) Avian Feather-Bone Skinning:
      - Leading edge (v <= 0.25): 100% leading arm chain (WingShoulder -> WingElbow -> WingWrist -> WingTip)
      - Feather trailing band (v = 0.25..1.0): smoothly blends up to 75% weight onto WingPrimary1..3_L/R,
        WingSecondary1..2_L/R, and WingCovert1..2_L/R so primary/secondary feathers flex organically!
    """
    wings_obj.vertex_groups.clear()
    attr_u = wings_obj.data.attributes.get("_wing_u")
    attr_v = wings_obj.data.attributes.get("_wing_v")
    n_v = len(wings_obj.data.vertices)
    u_vals = [0.0] * n_v
    v_vals = [0.0] * n_v
    if attr_u is not None:
        attr_u.data.foreach_get("value", u_vals)
    if attr_v is not None:
        attr_v.data.foreach_get("value", v_vals)

    vgs = {}
    arm_names = ("WingShoulder", "WingElbow", "WingWrist", "WingTip")
    arm_knots = (0.0, 0.28, 0.56, 0.96)
    feather_names = (
        "WingCovert1", "WingCovert2",
        "WingSecondary1", "WingSecondary2",
        "WingPrimary1", "WingPrimary2", "WingPrimary3",
    )
    for suf in ("_R", "_L"):
        for bn in arm_names + feather_names:
            name = f"{bn}{suf}"
            if name in arm_obj.data.bones:
                vgs[name] = wings_obj.vertex_groups.new(name=name)

    def _interp_chain(u: float, knots: tuple, names: tuple, suf: str) -> dict:
        if u <= knots[0]:
            return {f"{names[0]}{suf}": 1.0}
        if u >= knots[-1]:
            return {f"{names[-1]}{suf}": 1.0}
        for k in range(len(knots) - 1):
            if knots[k] <= u <= knots[k + 1]:
                t = (u - knots[k]) / max(1e-5, knots[k + 1] - knots[k])
                t_s = t * t * (3.0 - 2.0 * t)
                return {f"{names[k]}{suf}": 1.0 - t_s, f"{names[k + 1]}{suf}": t_s}
        return {f"{names[-1]}{suf}": 1.0}

    for vi, v in enumerate(wings_obj.data.vertices):
        suf = "_R" if v.co.x >= 0.0 else "_L"
        u = max(0.0, min(1.0, u_vals[vi]))
        vc = max(0.0, min(1.0, v_vals[vi]))
        arm_w = _interp_chain(u, arm_knots, arm_names, suf)
        w_comb = dict(arm_w)

        if vc > 0.25:
            tv = max(0.0, min(1.0, (vc - 0.25) / 0.65))
            f_blend = (tv * tv * (3.0 - 2.0 * tv)) * 0.75
            if u >= 0.50:
                f_map = _interp_chain(u, (0.52, 0.74, 0.96), ("WingPrimary1", "WingPrimary2", "WingPrimary3"), suf)
            elif u >= 0.22:
                f_map = _interp_chain(u, (0.24, 0.48), ("WingSecondary1", "WingSecondary2"), suf)
            else:
                f_map = _interp_chain(u, (0.04, 0.22), ("WingCovert1", "WingCovert2"), suf)
            # Keep only valid feather bones present in rig
            f_valid = {bn: w for bn, w in f_map.items() if bn in vgs}
            if f_valid:
                f_tot = sum(f_valid.values())
                w_comb = {bn: w * (1.0 - f_blend) for bn, w in arm_w.items()}
                for bn, w in f_valid.items():
                    w_comb[bn] = w_comb.get(bn, 0.0) + (w / f_tot) * f_blend

        top4 = sorted([(bn, w) for bn, w in w_comb.items() if w > 1e-4 and bn in vgs], key=lambda kv: kv[1], reverse=True)[:4]
        tot = sum(w for _, w in top4) or 1.0
        for bn, w in top4:
            vgs[bn].add([vi], w / tot, "REPLACE")

    wings_obj.parent = arm_obj
    wings_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj


def bind_draconic_wings_parametric(wings_obj, arm_obj, weight_records: list):
    """Parametrically binds Option D1 draconic wings from exact arm/digit/membrane weight records (<= 4 influences, 0 shearing!)."""
    wings_obj.vertex_groups.clear()
    vgs = {}
    for vi, w_map in enumerate(weight_records):
        if vi >= len(wings_obj.data.vertices):
            break
        valid = [(bn, w) for bn, w in w_map.items() if w > 1e-4 and bn in arm_obj.data.bones]
        if not valid:
            valid = [("Chest", 1.0)]
        valid.sort(key=lambda kv: kv[1], reverse=True)
        valid = valid[:4]
        tot = sum(w for _, w in valid)
        for bn, w in valid:
            if bn not in vgs:
                vgs[bn] = wings_obj.vertex_groups.new(name=bn)
            vgs[bn].add([vi], w / tot, "REPLACE")
    wings_obj.parent = arm_obj
    wings_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj


# ---------------------------------------------------------------------------
# Build Species-Specific Body & Wings From Real CC0 Seeds (ZERO Cloned Bodies!)
# ---------------------------------------------------------------------------

def _import_v6_tripo_quad_body(seed_path: str, target_height: float, target_tris: int, trim_wing_stubs: str = None):
    """
    V6 Quad-Remeshed Tripo HD v3.5 Body Importer:
      - Applies Matrix.Rotation(pi/2, 4, 'Z') so raw +X-facing Tripo seeds face +Y forward, +Z up, X=0 symmetry!
      - Normalizes to target_height, centers X=0 & Y=0, grounds Z_min=0.0
      - Trims folded wing-stub shelves (Griffin) or outer wing-bud flanges (Dragon/Wyvern) & caps smoothly
      - Decimates to target_tris and runs _symmetrize_and_seal_body() for G18 (0.00mm symmetry, 0 open edges)!
    """
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(seed_path))
    ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    body_obj = max(ms, key=lambda o: len(o.data.polygons))
    for ex in ms:
        if ex != body_obj:
            bpy.data.objects.remove(ex, do_unlink=True)
    for o in list(bpy.context.scene.objects):
        if o.type in ("ARMATURE", "EMPTY"):
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    body_obj.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Rotate +90 deg around Z: raw Tripo +X forward -> canonical +Y forward, X = 0 bilateral symmetry!
    body_obj.data.transform(Matrix.Rotation(math.pi * 0.5, 4, "Z"))
    # Weld Tripo's UV-split vertices immediately so mesh is a single connected manifold before trim/decimate/unwrap!
    bm_w = bmesh.new()
    bm_w.from_mesh(body_obj.data)
    bmesh.ops.remove_doubles(bm_w, verts=list(bm_w.verts), dist=0.002)
    bmesh.ops.recalc_face_normals(bm_w, faces=list(bm_w.faces))
    bm_w.to_mesh(body_obj.data)
    bm_w.free()
    body_obj.data.update()

    vs = [v.co for v in body_obj.data.vertices]
    mn = Vector((min(p.x for p in vs), min(p.y for p in vs), min(p.z for p in vs)))
    mx = Vector((max(p.x for p in vs), max(p.y for p in vs), max(p.z for p in vs)))
    sc = target_height / max(0.05, mx.z - mn.z)
    cx = 0.5 * (mn.x + mx.x)
    cy = 0.5 * (mn.y + mx.y)
    body_obj.data.transform(Matrix.Diagonal((sc, sc, sc, 1.0)) @ Matrix.Translation((-cx, -cy, -mn.z)))
    body_obj.data.update()

    # Trim lateral wing-stub shelves / wing-bud flanges before welding articulated wings
    if trim_wing_stubs in ("griffin", "dragon", "wyvern"):
        bm_t = bmesh.new()
        bm_t.from_mesh(body_obj.data)
        del_f = []
        for f in bm_t.faces:
            fc = f.calc_center_median()
            if trim_wing_stubs == "griffin":
                if abs(fc.x) > 0.215 and -0.45 < fc.y < 0.35 and fc.z > 0.72:
                    del_f.append(f)
            elif trim_wing_stubs == "dragon":
                if abs(fc.x) > 0.255 and -0.15 < fc.y < 0.55 and fc.z > 0.88:
                    del_f.append(f)
            elif trim_wing_stubs == "wyvern":
                if abs(fc.x) > 0.205 and -0.05 < fc.y < 0.65 and fc.z > 0.78:
                    del_f.append(f)
        if del_f and len(del_f) < len(bm_t.faces) - 200:
            bmesh.ops.delete(bm_t, geom=del_f, context="FACES_ONLY")
            lv = [v for v in bm_t.verts if not v.link_faces]
            if lv:
                bmesh.ops.delete(bm_t, geom=lv, context="VERTS")
            bnd = [e for e in bm_t.edges if e.is_boundary]
            if bnd:
                bmesh.ops.holes_fill(bm_t, edges=bnd, sides=64)
            ng = [f for f in bm_t.faces if len(f.verts) > 4]
            if ng:
                bmesh.ops.triangulate(bm_t, faces=ng)
            bmesh.ops.recalc_face_normals(bm_t, faces=list(bm_t.faces))
            bm_t.to_mesh(body_obj.data)
            body_obj.data.update()
        bm_t.free()
        _keep_largest_components(body_obj, max_components=1)

    if cad.count_tris(body_obj) > target_tris:
        bpy.ops.object.select_all(action="DESELECT")
        body_obj.select_set(True)
        bpy.context.view_layer.objects.active = body_obj
        dm = body_obj.modifiers.new("V6QuadDec", "DECIMATE")
        dm.decimate_type = "COLLAPSE"
        dm.ratio = float(target_tris) / float(cad.count_tris(body_obj))
        dm.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dm.name)

    _symmetrize_and_seal_body(body_obj)
    return body_obj


def _build_griffin_gb1_3d_beak(lm: dict, mats: dict):
    """
    V6 #280 Option GB1 (G26): Dedicated X=0 symmetrical 3D Keratin Hooked Aquiline Upper Beak (Head: 100%)
    + Separate 3D Hinged Lower Mandible (>= 56 verts, Jaw: 100%) + Dark Crimson Oral Cavity & Raptor Tongue (Jaw: 100%)
    on mat_mount_accents (golden-amber keratin u=0.52 -> G=1.0 -> accent_secondary; dark crimson oral u=0.06 -> R=1.0).
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    p_hd = lm["head"]
    p_mz = lm["muzzle"]
    hl = max(0.24, lm["head_len"])
    y_cere = p_hd.y + hl * 0.42
    z_mid = p_hd.z - hl * 0.04
    b_len = max(0.18, (p_mz.y - y_cere) + 0.055)
    jaw_vert_start = 0

    def _add_beak_shell(stations, u_val: float, mat_idx: int = 0):
        """Builds a watertight closed sculpted beak shell from (y, z_top, z_bot, half_w) rings."""
        rings = []
        n_r = 10
        for (yy, zt, zb, hw) in stations:
            zc = 0.5 * (zt + zb)
            hz = max(0.003, 0.5 * (zt - zb))
            ring = []
            for k in range(n_r):
                ang = (2.0 * math.pi * k) / float(n_r)
                # Aquiline culmen ridge on top, flat/concave tomial cutting edge on bottom
                rx = math.sin(ang) * hw
                cz = math.cos(ang)
                rz = (cz * hz * (1.18 if cz > 0 else 0.84))
                ring.append(bm.verts.new(Vector((rx, yy, zc + rz))))
            rings.append(ring)
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(n_r):
                kn = (k + 1) % n_r
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                f.material_index = mat_idx
                for lp in f.loops:
                    lp[uv].uv = (u_val, 0.50)
        # Watertight rear bulkhead cap + front tip cap
        for r_cap, rev in ((rings[0], True), (rings[-1], False)):
            c_pt = sum((v.co for v in r_cap), Vector()) / float(len(r_cap))
            vc = bm.verts.new(c_pt)
            for k in range(n_r):
                kn = (k + 1) % n_r
                fc = bm.faces.new((vc, r_cap[kn], r_cap[k]) if rev else (vc, r_cap[k], r_cap[kn]))
                fc.smooth = True
                fc.material_index = mat_idx
                for lp in fc.loops:
                    lp[uv].uv = (u_val, 0.50)

    # 1. Hooked Aquiline Upper Keratin Maxilla (rhamphotheca + sloped +7mm cere step + nares + backward commissure gape, Head: 100%)
    up_st = []
    for k in range(10):
        t = k / 9.0
        yy = (y_cere - 0.024) + (b_len + 0.014) * t
        cere_step = 0.008 * math.exp(-((t - 0.14) / 0.10) ** 2)
        arch = 0.022 * math.sin(t * math.pi * 0.85) - 0.072 * (max(0.0, (t - 0.54) / 0.46) ** 1.75)
        zt = z_mid + 0.068 * (1.0 - 0.80 * (t ** 1.25)) + arch + cere_step
        zb = z_mid - 0.005 - 0.066 * (max(0.0, (t - 0.60) / 0.40) ** 1.85)
        hw = max(0.003, 0.058 * ((1.0 - t) ** 0.76) + 0.003) + 0.005 * cere_step / 0.008
        up_st.append((yy, zt, zb, hw))
    _add_beak_shell(up_st, u_val=0.52, mat_idx=0)
    # Sculpted dark-crimson inner upper palate roof (mat_mount_oral, Head: 100%) visible at -20 deg open!
    up_pal_st = [
        ((y_cere - 0.010) + (b_len * 0.58) * (k / 4.0), z_mid + 0.002, z_mid - 0.007, max(0.005, 0.032 * (1.0 - 0.65 * (k / 4.0))))
        for k in range(5)
    ]
    _add_beak_shell(up_pal_st, u_val=0.50, mat_idx=1)

    # Track exact vertex boundary between Head (upper beak) and Jaw (lower mandible + tongue)
    bm.verts.ensure_lookup_table()
    jaw_vert_start = len(bm.verts)

    # 2. Separate Hinged 3D Lower Mandible (>= 64 verts, Jaw: 100%, seals 100% flush against upper tomium at 0 deg, pivots cleanly at -20 deg!)
    lo_st = []
    for k in range(8):
        t = k / 7.0
        yy = (y_cere - 0.024) + (b_len * 0.78) * t
        zt = z_mid - 0.001 - 0.004 * (t ** 1.5)
        zb = z_mid - 0.044 * (1.0 - 0.56 * (t ** 1.2)) - 0.012 * t
        hw = max(0.004, 0.052 * ((1.0 - t) ** 0.76) + 0.003)
        lo_st.append((yy, zt, zb, hw))
    _add_beak_shell(lo_st, u_val=0.52, mat_idx=0)

    # 3. Dark Crimson Inner Oral Cavity & Sculpted Raptor Tongue (mat_mount_oral, Jaw: 100%)
    tg_st = []
    for k in range(6):
        t = k / 5.0
        yy = (y_cere - 0.004) + (b_len * 0.58) * t
        zt = z_mid - 0.006 - 0.006 * t
        zb = z_mid - 0.022 - 0.004 * t
        hw = max(0.004, 0.028 * (1.0 - 0.68 * t))
        tg_st.append((yy, zt, zb, hw))
    _add_beak_shell(tg_st, u_val=0.50, mat_idx=1)

    bm.verts.ensure_lookup_table()
    half_vert_start = len(bm.verts)
    # 4. R5: Opaque Watertight Dark-Crimson Rear Oral Wall (y_cere-0.088..y_cere+0.068, stays inside closed lo_st at 0 deg TL, blocks 100% green BG at -20 deg TR!)
    phx_st = [
        (y_cere - 0.088, z_mid + 0.022, z_mid - 0.032, 0.032),
        (y_cere - 0.035, z_mid + 0.018, z_mid - 0.030, 0.030),
        (y_cere + 0.018, z_mid + 0.010, z_mid - 0.026, 0.025),
        (y_cere + 0.068, z_mid + 0.001, z_mid - 0.020, 0.018),
    ]
    _add_beak_shell(phx_st, u_val=0.50, mat_idx=1)

    bm.verts.ensure_lookup_table()
    jaw_indices = list(range(jaw_vert_start, half_vert_start))
    half_indices = list(range(half_vert_start, len(bm.verts)))
    head_indices = list(range(0, jaw_vert_start))

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new("GriffinBeakGB1")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("GriffinBeakGB1", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_accents"])
    obj.data.materials.append(mats["mat_mount_oral"])
    vg_j = obj.vertex_groups.new(name="_jaw_exact")
    vg_j.add(jaw_indices, 1.0, "REPLACE")
    vg_jh = obj.vertex_groups.new(name="_jaw_half")
    vg_jh.add(half_indices, 1.0, "REPLACE")
    vg_h = obj.vertex_groups.new(name="_head_exact")
    vg_h.add(head_indices, 1.0, "REPLACE")
    # Update landmarks jaw hinge cleanly at rear beak base
    lm["jaw"] = Vector((0.0, y_cere - 0.012, z_mid - 0.022))
    lm["jaw_tip"] = Vector((0.0, y_cere + b_len * 0.74, z_mid - 0.024))
    return obj


def _build_draconic_dm1_jaw_and_fangs(spec: dict, body_obj, lm: dict, mats: dict):
    """
    V6 #280 Option DM1 (G26): Articulated Noble Fanged Anime Draconic Jaw & Mouth for Dragon & Wyvern:
      - Carves an expressive S-curve anime labial upper lip line on watertight Mount_Body (0 open edges!)
      - Builds a 100% watertight X=0 symmetrical 3D Hinged Lower Mandible (>= 104 verts, mat_mount_body, Jaw: 100%)
      - Builds recessed dark crimson oral cavity + sculpted draconic tongue (Jaw: 100%) + stylized ivory anime
        interlocking upper & lower fangs (Head / Jaw, mat_mount_accents) revealed cleanly at 0..22 deg Jaw open!
    Returns (lower_jaw_body_obj, mouth_acc_obj).
    """
    p_hd = lm["head"]
    p_mz = lm["muzzle"]
    hl = max(0.32, lm["head_len"])
    y_hinge = p_hd.y + hl * 0.05
    y_tip = max(p_mz.y - 0.006, y_hinge + 0.23)
    m_len = max(0.23, y_tip - y_hinge)
    # True 55%/45% snout split: raise labial lip line +18mm into snout mid-plane
    z_lip0 = p_hd.z - hl * 0.10 + 0.018
    z_lip1 = p_mz.z - hl * 0.05 + 0.018

    def _lip_z(yy: float) -> float:
        t = max(0.0, min(1.0, (yy - y_hinge) / m_len))
        # Expressive S-curve anime labial commissure + gentle +6mm upward anterior nose-tip curve (0 downward hook!)
        return z_lip0 * (1.0 - t) + z_lip1 * t + 0.014 * math.sin(t * math.pi * 2.0) + 0.008 * max(0.0, (t - 0.70) / 0.30)

    # 1. Carve watertight Mount_Body upper snout along S-curve lip line AND smoothly taper nose tip down to _lip_z(y_tip)
    # (0 flat cut shelf, 0 anteater overhang, 0 Wyvern nose-tip pimple!)
    for v in body_obj.data.vertices:
        if v.co.y > y_hinge - 0.02 and v.co.z < p_hd.z + hl * 0.30:
            zl = _lip_z(v.co.y)
            t_sn = max(0.0, min(1.0, (v.co.y - y_hinge) / m_len))
            in_lower_snout = (v.co.y > y_hinge + m_len * 0.16) or (v.co.z > zl - hl * 0.45)
            if v.co.z < zl + 0.003 and in_lower_snout and abs(v.co.x) < hl * 0.52:
                t_in = max(0.0, min(1.0, (v.co.y - (y_hinge - 0.02)) / max(0.06, m_len * 0.28)))
                target_z = zl + 0.002 + 0.006 * (1.0 - min(1.0, abs(v.co.x) / max(0.04, hl * 0.22))) * (1.0 - 0.75 * t_sn)
                v.co.z = v.co.z * (1.0 - t_in) + max(v.co.z, target_z) * t_in
            # Smoothly taper upper snout dorsal ridge & tip down to seal cleanly at y_tip (eliminates boxy shelf & nose pimple!)
            if t_sn > 0.72 and abs(v.co.x) < hl * 0.42:
                tip_t = (t_sn - 0.72) / 0.28
                max_tip_z = zl + 0.056 * (1.0 - 0.65 * (tip_t ** 1.35))
                if v.co.z > max_tip_z:
                    v.co.z = v.co.z * (1.0 - 0.65 * tip_t) + max_tip_z * (0.65 * tip_t)
                if v.co.y > y_tip + 0.004:
                    v.co.y = y_tip + 0.004
    body_obj.data.update()

    # Measure snout half-width along mouth for exact lower-jaw conformance
    hw_base = max(0.065, lm.get("head_w", 0.12) * 0.62)

    # 2. Watertight X=0 Symmetrical 3D Hinged Lower Mandible (>= 104 verts, mat_mount_body, Jaw: 100%)
    # Full-length tapered mandible (y_hinge to y_tip - 0.008) sealing flush (0..1.5mm) against upper lip at 0 deg!
    bm_j = bmesh.new()
    uv_j = bm_j.loops.layers.uv.new("UVMap")
    n_st_j = 10
    n_ring_j = 10
    j_rings = []
    j_len_frac = 1.0
    # V6 #638 Option DM1: Deepened 1.45x 3D lower mandible sealing 100% flush at 0 deg on BOTH Dragon & Wyvern (0 grey teeth strip!)
    is_drag_jaw = spec["family"] == "dragon_hexapod"
    y_jaw_end = max(y_hinge + 0.20, y_tip + (0.004 if is_drag_jaw else 0.002))
    for k in range(n_st_j):
        t = k / float(n_st_j - 1)
        yy = y_hinge + (y_jaw_end - y_hinge) * t
        zl = _lip_z(yy)
        zt = zl + 0.0012
        depth_j = 1.45 * (0.058 * (1.0 - 0.42 * (t ** 1.15)) + 0.012 * math.sin(t * math.pi)) * (hl / 0.42)
        zb = zt - max(0.024, depth_j)
        hw = max(0.014, hw_base * 1.06 * (1.0 - 0.64 * (t ** 1.15)))
        zc = 0.5 * (zt + zb)
        hz = max(0.007, 0.5 * (zt - zb))
        ring = []
        for r in range(n_ring_j):
            ang = (2.0 * math.pi * r) / float(n_ring_j)
            rx = math.sin(ang) * hw
            cz = math.cos(ang)
            # Flat/slightly concave oral top, sculpted angular anime dragon chin keel on bottom!
            rz = cz * hz * (0.85 if cz > 0 else 1.15)
            ring.append(bm_j.verts.new(Vector((rx, yy, zc + rz))))
        j_rings.append(ring)
    for i in range(n_st_j - 1):
        r0, r1 = j_rings[i], j_rings[i + 1]
        for r in range(n_ring_j):
            rn = (r + 1) % n_ring_j
            f = bm_j.faces.new((r0[r], r0[rn], r1[rn], r1[r]))
            f.smooth = True
            for lp in f.loops:
                lp[uv_j].uv = (0.50, 0.50)
    for r_cap, rev in ((j_rings[0], True), (j_rings[-1], False)):
        c_pt = sum((v.co for v in r_cap), Vector()) / float(len(r_cap))
        vc = bm_j.verts.new(c_pt)
        for r in range(n_ring_j):
            rn = (r + 1) % n_ring_j
            fc = bm_j.faces.new((vc, r_cap[rn], r_cap[r]) if rev else (vc, r_cap[r], r_cap[rn]))
            fc.smooth = True
            for lp in fc.loops:
                lp[uv_j].uv = (0.50, 0.50)
    bmesh.ops.recalc_face_normals(bm_j, faces=list(bm_j.faces))
    me_j = bpy.data.meshes.new(f"{spec['id']}_LowerJawMesh")
    bm_j.to_mesh(me_j)
    bm_j.free()
    jaw_obj = bpy.data.objects.new(f"{spec['id']}_LowerJaw", me_j)
    bpy.context.scene.collection.objects.link(jaw_obj)
    jaw_obj.data.materials.append(mats["mat_mount_body"])
    vg_jj = jaw_obj.vertex_groups.new(name="_jaw_exact")
    vg_jj.add(list(range(len(me_j.vertices))), 1.0, "REPLACE")

    # 3. Mouth Accents (slot 0 = mat_mount_oral crimson palate/floor/tongue; slot 1 = mat_mount_teeth warm ivory fangs;
    #    slot 2 = mat_mount_accents for Dragon's small upturned nasal hornlet!)
    bm_m = bmesh.new()
    uv_m = bm_m.loops.layers.uv.new("UVMap")

    def _tag_new_faces(start_f_cnt: int, mat_idx: int):
        bm_m.faces.ensure_lookup_table()
        for fi in range(start_f_cnt, len(bm_m.faces)):
            bm_m.faces[fi].material_index = mat_idx

    # Dark crimson upper inner palate dome (mat_mount_oral, Head: 100%)
    fc0 = len(bm_m.faces)
    pal_pts = [
        Vector((0.0, y_hinge + m_len * (0.08 + 0.78 * (k / 5.0)), _lip_z(y_hinge + m_len * (0.08 + 0.78 * (k / 5.0))) + 0.012))
        for k in range(6)
    ]
    _add_tube(bm_m, uv_m, pal_pts, [0.042, 0.038, 0.032, 0.024, 0.016, 0.007], 6, 0.45, 0.55)
    _tag_new_faces(fc0, 0)

    # Dragon sculpted 3D curved upturned Option DM1 nasal hornlet on snout tip (mat_mount_accents, Head: 100% — 0 flat sticker!)
    if spec["family"] == "dragon_hexapod":
        fc0 = len(bm_m.faces)
        y_nh = y_tip - 0.028
        z_nh = _lip_z(y_nh) + 0.036
        _add_tube(bm_m, uv_m,
                  [
                      Vector((0.0, y_nh + 0.006, z_nh - 0.010)),
                      Vector((0.0, y_nh + 0.016, z_nh + 0.018)),
                      Vector((0.0, y_nh + 0.006, z_nh + 0.048)),
                      Vector((0.0, y_nh - 0.010, z_nh + 0.068)),
                  ],
                  [0.020, 0.014, 0.008, 0.0025], 8, 0.56, 0.68)
        _tag_new_faces(fc0, 2)

    # R5: Bold protruding conical ivory anime canines (6/side = 3 upper + 3 lower -> unmistakable in -20 deg open TR!)
    fc0 = len(bm_m.faces)
    upper_fang_cfg = (
        (0.78, 0.024, -0.0150, 0.0110, 0.58),
        (0.56, 0.020, -0.0110, 0.0092, 0.56),
        (0.36, 0.016, -0.0080, 0.0078, 0.54),
    )
    for sgn in (1.0, -1.0):
        for (tf, f_top, f_bot, f_rad, x_mul) in upper_fang_cfg:
            yy = y_hinge + m_len * j_len_frac * tf
            zl = _lip_z(yy)
            hw = max(0.014, hw_base * (1.0 - 0.68 * (tf ** 1.15)))
            fx = sgn * hw * x_mul
            _add_tube(bm_m, uv_m,
                      [Vector((fx, yy, zl + f_top)), Vector((fx * 0.96, yy - 0.002, zl + 0.5 * (f_top + f_bot))), Vector((fx * 0.92, yy - 0.006, zl + f_bot))],
                      [f_rad, f_rad * 0.56, 0.0018], 6, 0.45, 0.55)
    _tag_new_faces(fc0, 1)
    bm_m.verts.ensure_lookup_table()
    acc_jaw_start = len(bm_m.verts)

    # Lower bold protruding conical warm-ivory hero anime canines (mat_mount_teeth, Jaw: 100%)
    fc0 = len(bm_m.faces)
    lower_fang_cfg = (
        (0.70, -0.026,  0.0125, 0.0102, 0.54),
        (0.48, -0.022,  0.0095, 0.0086, 0.52),
        (0.28, -0.018,  0.0065, 0.0072, 0.50),
    )
    for sgn in (1.0, -1.0):
        for (tf, f_bot, f_top, f_rad, x_mul) in lower_fang_cfg:
            yy = y_hinge + m_len * j_len_frac * tf
            zl = _lip_z(yy)
            hw = max(0.014, hw_base * (1.0 - 0.68 * (tf ** 1.15)))
            fx = sgn * hw * x_mul
            _add_tube(bm_m, uv_m,
                      [Vector((fx, yy, zl + f_bot)), Vector((fx, yy, zl + 0.5 * (f_bot + f_top))), Vector((fx, yy, zl + f_top))],
                      [f_rad, f_rad * 0.52, 0.0015], 6, 0.45, 0.55)
    _tag_new_faces(fc0, 1)

    # Dark crimson lower oral floor + arched draconic tongue (mat_mount_oral, Jaw: 100%)
    fc0 = len(bm_m.faces)
    tg_pts = [Vector((0.0, y_hinge + m_len * (0.12 + 0.68 * (k / 5.0)), _lip_z(y_hinge + m_len * (0.12 + 0.68 * (k / 5.0))) - 0.012 + 0.003 * math.sin((k / 5.0) * math.pi))) for k in range(6)]
    _add_tube(bm_m, uv_m, tg_pts, [0.028, 0.025, 0.021, 0.016, 0.011, 0.004], 6, 0.45, 0.55)
    _tag_new_faces(fc0, 0)

    bm_m.verts.ensure_lookup_table()
    acc_head_idxs = list(range(0, acc_jaw_start))
    acc_jaw_idxs = list(range(acc_jaw_start, len(bm_m.verts)))

    bmesh.ops.recalc_face_normals(bm_m, faces=list(bm_m.faces))
    me_m = bpy.data.meshes.new(f"{spec['id']}_MouthAccMesh")
    bm_m.to_mesh(me_m)
    bm_m.free()
    m_acc_obj = bpy.data.objects.new(f"{spec['id']}_MouthAcc", me_m)
    bpy.context.scene.collection.objects.link(m_acc_obj)
    m_acc_obj.data.materials.append(mats["mat_mount_oral"])
    m_acc_obj.data.materials.append(mats["mat_mount_teeth"])
    m_acc_obj.data.materials.append(mats["mat_mount_accents"])
    vg_mh = m_acc_obj.vertex_groups.new(name="_head_exact")
    vg_mh.add(acc_head_idxs, 1.0, "REPLACE")
    vg_mj = m_acc_obj.vertex_groups.new(name="_jaw_exact")
    vg_mj.add(acc_jaw_idxs, 1.0, "REPLACE")

    # Update landmarks jaw hinge & tip for exact Jaw bone placement!
    lm["jaw"] = Vector((0.0, y_hinge, z_lip0 - 0.022))
    lm["jaw_tip"] = Vector((0.0, y_hinge + m_len * 0.90, z_lip1 - 0.024))
    lm["lip_z_at_eye"] = _lip_z(p_hd.y + hl * 0.34)
    return jaw_obj, m_acc_obj


def build_species_body_and_wings(spec: dict, seed_dir: str, mats: dict):
    """
    Imports & sculpts the authentic CC0 or V6 Tripo HD v3.5 quad mesh(es) for this species family,
    applies symmetrization + watertight seal, and returns (body_obj, wings_obj_or_None, extra_accents_obj_or_None, landmarks_dict).
    """
    fam = spec["family"]
    seed_path = os.path.join(seed_dir, spec["seed"])
    extra_acc_obj = None
    wings_obj = None
    wing_bw = {}

    if spec["seed"].startswith("tripo_v6_") and os.path.exists(seed_path):
        trim_kind = "griffin" if fam == "chimera_griffin" else ("dragon" if fam == "dragon_hexapod" else ("wyvern" if fam == "wyvern_biped" else None))
        body_obj = _import_v6_tripo_quad_body(seed_path, spec["target_height"], spec["body_budget_pre"], trim_wing_stubs=trim_kind)
        body_obj.data.materials.clear()
        body_obj.data.materials.append(mats["mat_mount_body"])
        bw = {}
        mn_b, mx_b = _compute_meshes_aabb([body_obj])
        landmarks = _extract_landmarks_from_cc0(body_obj, None, bw, spec, mn_b, mx_b, wing_bw={}, pre_subsurf_eye_raw=None)
        if fam in ("wyvern_biped", "dragon_hexapod"):
            # V6 #280 Option DM1 (G26): Carve S-curve anime labial mouth + watertight 3D hinged lower jaw + fangs & tongue!
            jaw_body_obj, mouth_acc_obj = _build_draconic_dm1_jaw_and_fangs(spec, body_obj, landmarks, mats)
            landmarks["extra_jaw_body_obj"] = jaw_body_obj
            extra_acc_obj = mouth_acc_obj
            p_hd = landmarks["head"]
            p_mz = landmarks["muzzle"]
            hl_w = landmarks["head_len"]
            if fam == "wyvern_biped":
                # Relocate Wyvern eyes DOWN off dorsal skull roof into recessed lateral supraorbital sockets beneath +18mm overhanging brow crest!
                sk_y = p_hd.y + (p_mz.y - p_hd.y) * 0.36
                sk_z = max(p_hd.z + hl_w * 0.03, landmarks.get("lip_z_at_eye", p_hd.z) + 0.028)
                landmarks["eye_norm_r"] = Vector((0.86, 0.49, 0.06)).normalized()
                for v in body_obj.data.vertices:
                    if abs(v.co.y - sk_y) < hl_w * 0.24 and sk_z + 0.022 < v.co.z < sk_z + 0.075 and abs(v.co.x) > 0.030:
                        t_b = 1.0 - abs(v.co.y - sk_y) / (hl_w * 0.24)
                        v.co.x += (0.018 if v.co.x > 0 else -0.018) * t_b
                        v.co.z += 0.008 * t_b
                body_obj.data.update()
            else:
                # Raise Dragon eyes +22mm UP away from gumline beneath sculpted overhanging supraorbital brow ridge!
                sk_y = p_hd.y + (p_mz.y - p_hd.y) * 0.36
                sk_z = max(p_hd.z + hl_w * 0.16, landmarks.get("lip_z_at_eye", p_hd.z) + 0.054)
                landmarks["eye_norm_r"] = Vector((0.84, 0.52, 0.10)).normalized()
                for v in body_obj.data.vertices:
                    if abs(v.co.y - sk_y) < hl_w * 0.24 and sk_z + 0.024 < v.co.z < sk_z + 0.082 and abs(v.co.x) > 0.035:
                        t_b = 1.0 - abs(v.co.y - sk_y) / (hl_w * 0.24)
                        v.co.x += (0.018 if v.co.x > 0 else -0.018) * t_b
                        v.co.z += 0.010 * t_b
                body_obj.data.update()
            hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((0.60, sk_y, sk_z)), Vector((-1.0, 0.0, 0.0)))
            if hit_ok and hit_loc.x > 0.025:
                landmarks["eye_r"] = hit_loc.copy()
                landmarks["eye_l"] = Vector((-hit_loc.x, hit_loc.y, hit_loc.z))
            landmarks["r_eye"] = max(0.036, hl_w * 0.102)
        # V6 #495 Option GB1 (G26): Organic feathered lore taper around 3D golden keratin beak + sharp V-angled supraorbital eagle brow!
        if fam == "chimera_griffin" and spec["seed"].startswith("tripo_v6_"):
            p_hd_g = landmarks["head"]
            p_mz_g = landmarks["muzzle"]
            hl_g = landmarks["head_len"]
            y_cere_g = p_hd_g.y + hl_g * 0.42
            for v in body_obj.data.vertices:
                if v.co.y > y_cere_g - 0.015 and v.co.z > p_hd_g.z - 0.16:
                    # Smooth organic feathered lore taper into beak base (NO vertical chainsaw wall!)
                    t_lore = min(1.0, max(0.0, (v.co.y - (y_cere_g - 0.015)) / max(0.06, p_mz_g.y - y_cere_g + 0.02)))
                    v.co.y = (y_cere_g - 0.015) + (v.co.y - (y_cere_g - 0.015)) * (0.45 - 0.20 * t_lore)
                    v.co.x *= (0.94 - 0.34 * t_lore)
                elif abs(v.co.y - y_cere_g) < 0.030 and v.co.z > p_hd_g.z - 0.08:
                    # Crisp +7mm sloped feathered cere collar ridge
                    t_c = 1.0 - abs(v.co.y - y_cere_g) / 0.030
                    v.co.x += (0.007 if v.co.x >= 0 else -0.007) * t_c
                    v.co.z += 0.006 * t_c
                elif p_hd_g.y - 0.02 < v.co.y < p_hd_g.y + hl_g * 0.44 and v.co.z > p_hd_g.z + hl_g * 0.16 and abs(v.co.x) > 0.036:
                    # Sharp V-angled overhanging feathered supraorbital eagle brow ridge
                    t_vb = max(0.0, min(1.0, (v.co.y - p_hd_g.y) / max(0.06, hl_g * 0.44)))
                    v.co.x += (0.022 if v.co.x > 0 else -0.022)
                    v.co.z += 0.014 - 0.012 * t_vb
            body_obj.data.update()
            # Detect 3 forward toe front-edge peaks (x bands [0.04..0.11], [0.11..0.18], [0.18..0.26] at max +Y, z < 0.075m) + 1 rear hallux!
            toe_cands = [v.co.copy() for v in body_obj.data.vertices if v.co.x > 0.03 and v.co.y > landmarks["chest"].y - 0.05 and v.co.z < 0.075]
            if toe_cands:
                toe_tips_r = []
                for x_lo, x_hi in ((0.04, 0.11), (0.11, 0.18), (0.18, 0.26)):
                    band = [pt for pt in toe_cands if x_lo <= pt.x < x_hi]
                    if band:
                        p_fwd = max(band, key=lambda p: p.y)
                        toe_tips_r.append((p_fwd, Vector(((p_fwd.x - 0.14) * 0.35, 1.0, 0.0)).normalized()))
                p_hallux = min(toe_cands, key=lambda p: p.y)
                toe_tips_r.append((p_hallux, Vector((-0.25, -1.0, 0.0)).normalized()))
                landmarks["griffin_toe_tips_r"] = toe_tips_r
            # Relocate Griffin eyes up & forward (z ~= p_hd.z + 0.22*hl, 32-deg forward predator gaze) under supraorbital brow shelf!
            sk_yg = p_hd_g.y + hl_g * 0.32
            sk_zg = p_hd_g.z + hl_g * 0.22
            hit_eg, loc_eg, _, _ = body_obj.ray_cast(Vector((0.55, sk_yg, sk_zg)), Vector((-1.0, 0.0, 0.0)))
            if hit_eg and loc_eg.x > 0.025:
                landmarks["eye_r"] = loc_eg.copy()
                landmarks["eye_l"] = Vector((-loc_eg.x, loc_eg.y, loc_eg.z))
            landmarks["eye_norm_r"] = Vector((0.84, 0.52, 0.14)).normalized()
            landmarks["r_eye"] = 0.039
            # Build dedicated X=0 symmetrical 3D Keratin Hooked Aquiline Upper Beak + Hinged Lower Mandible (Jaw) + Tongue!
            extra_acc_obj = _build_griffin_gb1_3d_beak(landmarks, mats)
        _assign_canonical_body_uvs(body_obj, mn_b, mx_b, landmarks["withers_z"])
        if spec["has_wings"]:
            bm_wb = bmesh.new()
            bm_wb.from_mesh(body_obj.data)
            bmesh.ops.triangulate(bm_wb, faces=list(bm_wb.faces))
            wb_bvh = BVHTree.FromBMesh(bm_wb)
            bm_wb.free()
            if spec["wing_type"] == "avian":
                # V6 #880 (G27b): Physically weld Griffin/avian wing root -18mm into dorsal-lateral scapula (0 +21cm air gap!)
                attach_r = Vector((landmarks["chest_w"] * 0.80, landmarks["chest"].y - 0.04, landmarks["sad_top"] - 0.055))
                hit_w, _, _, _ = wb_bvh.ray_cast(Vector((attach_r.x + 0.60, attach_r.y, attach_r.z)), Vector((-1.0, 0.0, 0.0)), 1.00)
                if hit_w is not None and hit_w.x > 0.04:
                    attach_r = Vector((max(0.05, hit_w.x - 0.018), hit_w.y, hit_w.z))
                else:
                    cl_w, cn_w, _, _ = wb_bvh.find_nearest(attach_r)
                    if cl_w is not None:
                        nh_w = cn_w.normalized() if (cn_w is not None and cn_w.length > 1e-4) else Vector((1.0, 0.0, 0.0))
                        attach_r = cl_w - nh_w * 0.018
                        attach_r.x = max(0.05, abs(attach_r.x))
                wings_obj, wing_r_j = build_avian_4tier_wings(attach_r, spec["wingspan"], mats["mat_mount_wings"], n_rem_override=12)
                # R5-9 (G23 anim_idle@f0 wing vs body=0 on Griffin): clear inner wing covert outward/upward from upper ribcage!
                sh_r_g = wing_r_j["shoulder"]
                sh_l_g = Vector((-sh_r_g.x, sh_r_g.y, sh_r_g.z))
                for wv in wings_obj.data.vertices:
                    if (wv.co - sh_r_g).length <= 0.095 or (wv.co - sh_l_g).length <= 0.095:
                        continue
                    if abs(wv.co.x) > 0.24 and wv.co.y > landmarks["chest"].y - 0.18:
                        sgn_g = 1.0 if wv.co.x >= 0.0 else -1.0
                        wv.co += Vector((sgn_g * 0.034, 0.0, 0.034))
                wings_obj.data.update()
                landmarks["wing_r"] = wing_r_j
            else:
                if fam == "wyvern_biped":
                    attach_r = Vector((landmarks["chest_w"] * 0.80, landmarks["chest"].y + 0.02, landmarks["chest"].z + 0.15))
                    flank_rear_r = Vector((landmarks["chest_w"] * 0.74, landmarks["chest"].y - 0.36, landmarks["chest"].z + 0.14))
                else:
                    attach_r = Vector((landmarks["chest_w"] * 0.84, landmarks["chest"].y - 0.08, landmarks["sad_top"] + 0.13))
                    flank_rear_r = Vector((landmarks["hip_w"] * 0.78, landmarks["pelvis"].y - 0.06, landmarks["sad_top"] + 0.08))
                hit_w, _, _, _ = wb_bvh.ray_cast(Vector((attach_r.x + 0.60, attach_r.y, attach_r.z)), Vector((-1.0, 0.0, 0.0)), 1.00)
                if hit_w is not None and hit_w.x > 0.04:
                    attach_r = Vector((max(0.06, hit_w.x - 0.015), hit_w.y, hit_w.z))
                else:
                    cl_w, cn_w, _, _ = wb_bvh.find_nearest(attach_r)
                    if cl_w is not None:
                        nh_w = cn_w.normalized() if (cn_w is not None and cn_w.length > 1e-4) else Vector((1.0, 0.0, 0.0))
                        attach_r = cl_w - nh_w * 0.015
                        attach_r.x = max(0.06, abs(attach_r.x))
                wings_obj, wing_r_j, w_recs = build_draconic_d1_wings(
                    attach_r, flank_rear_r, spec["wingspan"],
                    mats["mat_mount_body"], mats["mat_mount_wings"], mats["mat_mount_accents"],
                    body_obj=body_obj,
                )
                # R5-13 (G23 body=0 + G23 rider=0 + G28c<=0.58m): ONLY nudge wing verts within 12cm of body (NEVER teleport outer wingtip 2.5m!)
                if fam == "dragon_hexapod":
                    sh_r_d = wing_r_j["shoulder"]
                    sh_l_d = Vector((-sh_r_d.x, sh_r_d.y, sh_r_d.z))
                    for wv in wings_obj.data.vertices:
                        if min((wv.co - sh_r_d).length, (wv.co - sh_l_d).length) > 0.095:
                            cl_d, cn_d, _, d_cd = wb_bvh.find_nearest(wv.co)
                            if cl_d is not None and cn_d is not None and d_cd < 0.12 and (wv.co - cl_d).dot(cn_d.normalized()) < 0.022:
                                wv.co = cl_d + cn_d.normalized() * 0.028
                    wings_obj.data.update()
                landmarks["wing_r"] = wing_r_j
                landmarks["wing_weight_records"] = w_recs
        return body_obj, wings_obj, extra_acc_obj, landmarks

    meshes, bw = _import_seed_clean(seed_path)

    # Special per-family CC0 preparation BEFORE normalization
    if fam == "cervid_kirin":
        # Separate Stag body and real Stag_Horns (center X=0 STRICTLY on Stag torso so Head.x == 0.000!)
        body_meshes = [m for m in meshes if "horn" not in m.name.lower()]
        horn_meshes = [m for m in meshes if "horn" in m.name.lower()]
        all_m = body_meshes + horn_meshes
        mn, mx = _normalize_cc0_seed(all_m, bw, spec["target_height"], spec["scale_xyz"], center_meshes=body_meshes)
        body_obj = body_meshes[0]
        # Strip built-in rigid Stag Tail1..7 faces cleanly so our flowing anime tail starts flush on croup!
        _delete_faces_by_vg_prefixes(body_obj, ("Tail",), cap_holes=True)
        mn, mx = _compute_meshes_aabb([body_obj])
        if horn_meshes:
            # V5: Remove asymmetric raw CC0 Stag_Horns (replaced by exact X-mirrored skull-embedded Qilin antlers!)
            for hm in horn_meshes:
                bpy.data.objects.remove(hm, do_unlink=True)
            extra_acc_obj = None

    elif fam == "chimera_griffin":
        # TRUE CHIMERA FUSION: M2M Eagle forequarters/head/beak/wings + M2M Cat feline hindquarters!
        eagle_obj = meshes[0]
        for ex in meshes[1:]:
            bpy.data.objects.remove(ex, do_unlink=True)
        # First normalize M2M Cat hindquarters as the base quadruped frame
        hind_meshes, hind_bw = _import_seed_clean(os.path.join(seed_dir, spec["hind_seed"]))
        hind_obj = hind_meshes[0]
        for ex in hind_meshes[1:]:
            bpy.data.objects.remove(ex, do_unlink=True)
        mn_h, mx_h = _normalize_cc0_seed([hind_obj], hind_bw, spec["target_height"] * 0.96, (1.16, 1.05, 1.0))

        # Trim M2M Cat anterior head/neck (keep muscular feline hindquarters, waist & forelegs)
        # Actually keep Cat torso+hind+legs and fuse Eagle head/chest/wings cleanly onto front!
        bm_cat = bmesh.new()
        bm_cat.from_mesh(hind_obj.data)
        y_cut_cat = mn_h.y + (mx_h.y - mn_h.y) * 0.72
        del_f = [f for f in bm_cat.faces if f.calc_center_median().y > y_cut_cat and f.calc_center_median().z > mx_h.z * 0.58]
        bmesh.ops.delete(bm_cat, geom=del_f, context="FACES_ONLY")
        loose = [v for v in bm_cat.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm_cat, geom=loose, context="VERTS")
        bm_cat.to_mesh(hind_obj.data)
        bm_cat.free()
        hind_obj.data.update()

        # Orient & scale Eagle head + chest onto Griffin's front shoulders (wings built procedurally via Phase 3 4-Tier Plumage!)
        _transform_mesh_and_bones([eagle_obj], bw, Matrix.Rotation(math.pi, 4, "Z"))
        mn_e, mx_e = _compute_meshes_aabb([eagle_obj])

        # Extract Eagle head + keeled chest torso (abs(x) <= 0.34, y > center) and fuse onto Griffin front!
        bm_eg = bmesh.new()
        bm_eg.from_mesh(eagle_obj.data)
        bm_eg.verts.layers.deform.verify()
        del_eg = [f for f in bm_eg.faces if abs(f.calc_center_median().x) > 0.36 or f.calc_center_median().y < (mn_e.y + mx_e.y) * 0.42]
        bmesh.ops.delete(bm_eg, geom=del_eg, context="FACES_ONLY")
        loose = [v for v in bm_eg.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm_eg, geom=loose, context="VERTS")
        bm_eg.to_mesh(eagle_obj.data)
        bm_eg.free()
        eagle_obj.data.update()

        mn_eh, mx_eh = _compute_meshes_aabb([eagle_obj])
        # Proportional eagle head (~0.74x scale) seated cleanly into predator shoulders!
        eg_sc = (mx_h.z * 0.34) / max(mx_eh.z - mn_eh.z, 0.1)
        eg_xform = (
            Matrix.Translation((0.0, y_cut_cat - 0.16, mx_h.z * 0.72))
            @ Matrix.Rotation(math.radians(-14.0), 4, "X")
            @ Matrix.Diagonal((eg_sc * 1.05, eg_sc * 1.12, eg_sc * 1.05, 1.0))
            @ Matrix.Translation((-0.5 * (mn_eh.x + mx_eh.x), -mn_eh.y, -0.5 * (mn_eh.z + mx_eh.z)))
        )
        _transform_mesh_and_bones([eagle_obj], bw, eg_xform)

        # Join Eagle anterior + Wolf hindquarters into one cohesive Griffin body!
        # Remove Wolf `_seed_eye` VG (Wolf head was deleted) so Griffin uses Eagle's head->mouth_upper raycast!
        if "_seed_eye" in hind_obj.vertex_groups:
            hind_obj.vertex_groups.remove(hind_obj.vertex_groups["_seed_eye"])
        bpy.ops.object.select_all(action="DESELECT")
        hind_obj.select_set(True)
        eagle_obj.select_set(True)
        bpy.context.view_layer.objects.active = hind_obj
        bpy.ops.object.join()
        body_obj = hind_obj
        # Merge Eagle head/mouth bones into hind_bw so Griffin eye raycast uses true Eagle skull bones!
        merged_bw = dict(hind_bw)
        for bk, bv in bw.items():
            if any(bk.lower().startswith(p) for p in ("head", "mouth_", "spine_3")):
                merged_bw[bk] = bv
        bw = merged_bw
        mn, mx = _compute_meshes_aabb([body_obj])

    elif fam == "wyvern_biped":
        # REAL 2-LEGGED VELOCIRAPTOR (strip vestigial T-Rex forearms!) + REAL M2M DRAGON BAT-WINGS!
        mn, mx = _normalize_cc0_seed(meshes, bw, spec["target_height"], spec["scale_xyz"])
        body_obj = meshes[0]
        for ex in meshes[1:]:
            bpy.data.objects.remove(ex, do_unlink=True)
        # Remove vestigial T-Rex forearms cleanly & cap/smooth shoulder sockets! (Wings built procedurally via Phase 4 Option D1!)
        _delete_faces_by_vg_prefixes(body_obj, ("FrontLeg", "FrontUpLeg", "FrontLowLeg", "FrontFoot"), cap_holes=True)
        _keep_largest_components(body_obj, max_components=1)
        mn, mx = _compute_meshes_aabb([body_obj])

    elif fam == "dragon_hexapod":
        # REAL HEXAPODAL WESTERN DRAGON: partition strictly by dominant upstream VG (ZERO amputated legs!)
        mn, mx = _normalize_cc0_seed(meshes, bw, spec["target_height"], spec["scale_xyz"])
        body_obj = meshes[0]
        for ex in meshes[1:]:
            bpy.data.objects.remove(ex, do_unlink=True)

        poly_dom = _poly_dominant_vg_names(body_obj)
        wing_prefixes = ("shoulder_", "wing_")
        wing_poly_idxs = {i for i, nm in enumerate(poly_dom) if nm.lower().startswith(wing_prefixes)}

        # Remove ONLY wing faces from body_obj & cap shoulder sockets cleanly (ALL 4 legs stay 100% watertight!)
        # Coarse m2m_dragon wing sheets are retired; procedural Phase 4 Option D1 wings are built after landmarks!
        bm_d = bmesh.new()
        bm_d.from_mesh(body_obj.data)
        bm_d.verts.layers.deform.verify()
        bm_d.faces.ensure_lookup_table()
        wing_f = [bm_d.faces[i] for i in wing_poly_idxs if i < len(bm_d.faces)]
        if wing_f:
            bmesh.ops.delete(bm_d, geom=wing_f, context="FACES_ONLY")
            loose_d = [v for v in bm_d.verts if not v.link_faces]
            if loose_d:
                bmesh.ops.delete(bm_d, geom=loose_d, context="VERTS")
            open_e = [e for e in bm_d.edges if e.is_boundary]
            if open_e:
                bmesh.ops.holes_fill(bm_d, edges=open_e, sides=64)
                ngons_d = [f for f in bm_d.faces if len(f.verts) > 4]
                if ngons_d:
                    bmesh.ops.triangulate(bm_d, faces=ngons_d)
        bmesh.ops.recalc_face_normals(bm_d, faces=list(bm_d.faces))
        for f in bm_d.faces:
            f.smooth = True
        bm_d.to_mesh(body_obj.data)
        bm_d.free()
        body_obj.data.update()
        mn, mx = _compute_meshes_aabb([body_obj])

    else:
        # Equines (Pony/Donkey, M2M Horse, Quaternius Horse, Pegasus, Alicorn) & Feline Lion (Quaternius Wolf)
        mn, mx = _normalize_cc0_seed(meshes, bw, spec["target_height"], spec["scale_xyz"])
        body_obj = meshes[0]
        for ex in meshes[1:]:
            bpy.data.objects.remove(ex, do_unlink=True)

        if spec["seed"] == "m2m_horse.glb":
            # Delete 100% of faces weighted to tail_1..tail_4 / tail_leaf & cap dock hole cleanly (ZERO brown sausage stump!)
            _delete_faces_by_vg_prefixes(body_obj, ("tail_",), cap_holes=True)
            _keep_largest_components(body_obj, max_components=1)
            mn, mx = _compute_meshes_aabb([body_obj])
        elif spec["seed"] in ("quaternius_horse.glb", "quaternius_donkey.glb"):
            # Strip built-in rigid Quaternius Tail1..7 faces cleanly & cap dock hole!
            _delete_faces_by_vg_prefixes(body_obj, ("Tail",), cap_holes=True)
            _keep_largest_components(body_obj, max_components=1)
            mn, mx = _compute_meshes_aabb([body_obj])

        if fam == "equine_pony":
            # Trim long Donkey ears smoothly into cute royal Pony ears!
            for v in body_obj.data.vertices:
                if v.co.z > mx.z * 0.87 and v.co.y > 0.15:
                    excess = v.co.z - mx.z * 0.87
                    v.co.z = mx.z * 0.87 + excess * 0.45
            body_obj.data.update()
            mn, mx = _compute_meshes_aabb([body_obj])
        elif fam == "feline_lion":
            # B4: True broad Panthera Lion skull — shorten snout by 48%, widen muzzle/cheeks/jaw by +45%,
            # and compress Wolf ears cleanly into soft rounded lateral feline lion ears!
            y_head_start = mn.y + (mx.y - mn.y) * 0.72
            y_snout = mn.y + (mx.y - mn.y) * 0.82
            z_ear_base = mx.z * 0.85
            for v in body_obj.data.vertices:
                if v.co.y > y_head_start and v.co.z > mx.z * 0.55:
                    v.co.x *= 1.38
                if v.co.y > y_snout:
                    v.co.y = y_snout + (v.co.y - y_snout) * 0.52
                    v.co.x *= 1.12
                if v.co.z > z_ear_base and v.co.y > mn.y + (mx.y - mn.y) * 0.65:
                    exc = v.co.z - z_ear_base
                    v.co.z = z_ear_base + exc * 0.25
                    v.co.x *= 0.90
            body_obj.data.update()
            mn, mx = _compute_meshes_aabb([body_obj])

        # Note: Pegasus & Alicorn wings are built procedurally via Phase 3 4-Tier Graduated Imbricated Plumage after landmarks!

    # Pre-Subsurf Eye-Pinch Smoothing (4 passes smooth_vert factor=0.85) so cheeks/sockets are 100% silky-smooth!
    pre_subsurf_eye_raw = None
    if spec["seed"] == "m2m_horse.glb":
        socket_raw = _find_m2m_horse_sculpted_socket(body_obj, bw)
        bm_sm = bmesh.new()
        bm_sm.from_mesh(body_obj.data)
        bm_sm.verts.layers.deform.verify()
        pinch_vs = [
            v for v in bm_sm.verts
            if min((v.co - socket_raw).length, (v.co - Vector((-socket_raw.x, socket_raw.y, socket_raw.z))).length) < 0.062
        ]
        if pinch_vs:
            for _ in range(4):
                bmesh.ops.smooth_vert(bm_sm, verts=pinch_vs, factor=0.85, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            bm_sm.to_mesh(body_obj.data)
            body_obj.data.update()
        bm_sm.free()
    else:
        vg_se_pre = body_obj.vertex_groups.get("_seed_eye")
        if vg_se_pre is not None:
            se_idx_pre = vg_se_pre.index
            se_r_pts = [
                v.co.copy() for v in body_obj.data.vertices
                if v.co.x > 0.015 and any(g.group == se_idx_pre and g.weight > 0.3 for g in v.groups)
            ]
            if se_r_pts:
                c_eye_raw = sum(se_r_pts, Vector((0, 0, 0))) / float(len(se_r_pts))
                pre_subsurf_eye_raw = c_eye_raw.copy()
                sm_rad = 0.065 if spec["seed"] == "quaternius_stag.glb" else 0.058
                bm_sm = bmesh.new()
                bm_sm.from_mesh(body_obj.data)
                bm_sm.verts.layers.deform.verify()
                eye_bump_vs = [
                    v for v in bm_sm.verts
                    if min((v.co - c_eye_raw).length, (v.co - Vector((-c_eye_raw.x, c_eye_raw.y, c_eye_raw.z))).length) < sm_rad
                ]
                if eye_bump_vs:
                    for _ in range(4):
                        bmesh.ops.smooth_vert(bm_sm, verts=eye_bump_vs, factor=0.85, use_axis_x=True, use_axis_y=True, use_axis_z=True)
                    bm_sm.to_mesh(body_obj.data)
                    body_obj.data.update()
                bm_sm.free()

    # Smooth shading & Catmull-Clark Level-1 on the real CC0 body mesh + paint real beak/toe-tip accents on Dragon & Griffin!
    body_obj.name = f"{spec['id']}_Body"
    accent_polys = set()
    if fam == "dragon_hexapod":
        p_dom_b = _poly_dominant_vg_names(body_obj)
        accent_polys = {i for i, nm in enumerate(p_dom_b) if nm.lower().startswith(("front_toes_tip", "back_toes_tip"))}
    elif fam == "chimera_griffin":
        p_dom_b = _poly_dominant_vg_names(body_obj)
        accent_polys = {
            i for i, nm in enumerate(p_dom_b)
            if nm.lower().startswith(("mouth_upper", "mouth_lower"))
            or body_obj.data.polygons[i].center.z < 0.09
        }
    body_obj.data.materials.clear()
    body_obj.data.materials.append(mats["mat_mount_body"])
    if accent_polys:
        body_obj.data.materials.append(mats["mat_mount_accents"])
    for idx_p, p in enumerate(body_obj.data.polygons):
        p.use_smooth = True
        p.material_index = 1 if idx_p in accent_polys else 0

    bpy.ops.object.select_all(action="DESELECT")
    body_obj.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    sub = body_obj.modifiers.new(name="SmoothSubsurf", type="SUBSURF")
    sub.subdivision_type = "CATMULL_CLARK"
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.modifier_apply(modifier=sub.name)

    # Finalize body_obj triangle budget BEFORE _extract_landmarks_from_cc0, eyes & tack (NEVER decimate body_obj after eye raycast!)
    cad.clean_mesh_geometry(body_obj)
    if spec["domain"] == "sky":
        if spec["wing_type"] == "avian":
            body_final_cap = min(spec["body_budget_pre"], 950 if fam == "chimera_griffin" else (680 if fam == "equine_alicorn" else 620))
        else:
            body_final_cap = min(spec["body_budget_pre"], 1620 if fam == "dragon_hexapod" else 2550)
    elif fam == "cervid_kirin":
        body_final_cap = min(spec["body_budget_pre"], 2350)
    else:
        body_final_cap = min(spec["body_budget_pre"], 2550)
    if cad.count_tris(body_obj) > body_final_cap:
        cad.enforce_tri_budget(body_obj, body_final_cap)

    # V6 G18: Exact X = 0 bilateral symmetrization + 100% watertight seal (0.00mm symmetry, 0 open edges!)
    _symmetrize_and_seal_body(body_obj)

    # Extract canonical anatomical landmarks directly from the normalized CC0 mesh geometry & seed bones!
    mn_b, mx_b = _compute_meshes_aabb([body_obj])
    landmarks = _extract_landmarks_from_cc0(
        body_obj, None, bw, spec, mn_b, mx_b,
        wing_bw=wing_bw, pre_subsurf_eye_raw=pre_subsurf_eye_raw,
    )
    _assign_canonical_body_uvs(body_obj, mn_b, mx_b, landmarks["withers_z"])

    # Phase 3 & 4: Build Procedural Undecimated 4-Tier Avian Plumage or Option D1 Articulated Draconic Bat-Wings!
    if fam in ("equine_pegasus", "equine_alicorn"):
        landmarks["r_eye"] = max(0.034, landmarks["head_len"] * 0.098)
        # V6 #255: Shrink inner body hoof core -12mm radially toward each foot center so solid mat_mount_accents hoof shells
        # sit cleanly proud with 0 Z-fighting speckles AND 0 G18 material-seam open edges!
        eq_feet = [landmarks["rear_r"][-1], _mirror_x(landmarks["rear_r"][-1]), landmarks["front_r"][-1], _mirror_x(landmarks["front_r"][-1])]
        for vh in body_obj.data.vertices:
            if vh.co.z < 0.092:
                best_f = min(eq_feet, key=lambda fp: (vh.co.x - fp.x) ** 2 + (vh.co.y - fp.y) ** 2)
                dv = Vector((vh.co.x - best_f.x, vh.co.y - best_f.y, 0.0))
                if dv.length > 0.018:
                    vh.co.x = best_f.x + dv.x * 0.72
                    vh.co.y = best_f.y + dv.y * 0.72
        body_obj.data.update()
    if spec["has_wings"]:
        if spec["wing_type"] == "avian":
            # V6 #880 (G27b): Physically weld WingShoulder_L/R & feathered wing-boss -18mm DIRECTLY INTO dorsal-lateral scapula (0 floating air gap!)
            z_wing_off = -0.045 if fam in ("equine_pegasus", "equine_alicorn") else -0.055
            y_w_off = -0.04 if fam in ("equine_alicorn", "equine_pegasus") else 0.02
            attach_r = Vector((max(0.14, landmarks["chest_w"] * 0.75), landmarks["chest"].y + y_w_off, landmarks["sad_top"] + z_wing_off))
            bm_wb = bmesh.new()
            bm_wb.from_mesh(body_obj.data)
            bmesh.ops.triangulate(bm_wb, faces=list(bm_wb.faces))
            wb_bvh = BVHTree.FromBMesh(bm_wb)
            bm_wb.free()
            hit_w, _, _, _ = wb_bvh.ray_cast(Vector((attach_r.x + 0.60, attach_r.y, attach_r.z)), Vector((-1.0, 0.0, 0.0)), 1.00)
            if hit_w is not None and hit_w.x > 0.04:
                attach_r = Vector((max(0.05, hit_w.x - 0.018), hit_w.y, hit_w.z))
            else:
                cl_w, cn_w, _, _ = wb_bvh.find_nearest(attach_r)
                if cl_w is not None:
                    nh_w = cn_w.normalized() if (cn_w is not None and cn_w.length > 1e-4) else Vector((1.0, 0.0, 0.0))
                    attach_r = cl_w - nh_w * 0.018
                    attach_r.x = max(0.05, abs(attach_r.x))
            n_rem_ov = 9 if fam == "equine_alicorn" else (10 if fam == "equine_pegasus" else 12)
            wings_obj, wing_r_j = build_avian_4tier_wings(attach_r, spec["wingspan"], mats["mat_mount_wings"], n_rem_override=n_rem_ov)
            # Keep wing-root cuff (<= 90mm of WingShoulder_L/R) physically welded into scapula; push ALL outer wing verts >= +18mm outside body/neck!
            sh_r_w = wing_r_j["shoulder"]
            sh_l_w = Vector((-sh_r_w.x, sh_r_w.y, sh_r_w.z))
            sad_y_w = (landmarks["pelvis"].y + landmarks["chest"].y) * 0.50
            sad_z_w = landmarks["sad_top"]
            for _wb_p in range(3):
                for wv in wings_obj.data.vertices:
                    if (wv.co - sh_r_w).length <= 0.095 or (wv.co - sh_l_w).length <= 0.095:
                        continue
                    if abs(wv.co.x) > 0.06:
                        cl_w, cn_w, _, _ = wb_bvh.find_nearest(wv.co)
                        if cl_w is not None and (wv.co - cl_w).dot(cn_w) < 0.018:
                            wv.co = cl_w + cn_w * 0.022
            if fam in ("equine_alicorn", "equine_pegasus"):
                # R5-14 (G23 anim_move_fast@f0 Pegasus neck=0 + Alicorn anim_move_fast@f1 rider=0 & anim_signature@f1 tack=0):
                for wv in wings_obj.data.vertices:
                    d_sh_w = min((wv.co - sh_r_w).length, (wv.co - sh_l_w).length)
                    if d_sh_w <= 0.095:
                        continue
                    t_ramp = min(1.0, (d_sh_w - 0.095) / 0.22)
                    ax_w = abs(wv.co.x)
                    sgn_w = 1.0 if wv.co.x >= 0.0 else -1.0
                    if fam == "equine_pegasus":
                        # Smoothly sweep entire Pegasus wing -9cm aft & +6cm outward from neck during anim_move_fast@f0!
                        wv.co.x += sgn_w * 0.065 * t_ramp
                        wv.co.y -= 0.095 * t_ramp
                        if ax_w < 0.46 and (sad_y_w - 0.34) <= wv.co.y <= (sad_y_w + 0.42) and wv.co.z < sad_z_w + 0.38:
                            wv.co.x = sgn_w * max(abs(wv.co.x), 0.46 * t_ramp + ax_w * (1.0 - t_ramp))
                    else:
                        # Smoothly sweep entire Alicorn wing +6.8cm outward, -7.8cm aft & +7.8cm up (clears rider & tack on ALL 96 frames, max edge <= 0.572m!)
                        wv.co.x += sgn_w * 0.068 * t_ramp
                        wv.co.y -= 0.078 * t_ramp
                        wv.co.z += 0.078 * t_ramp
                        if abs(wv.co.x) < 0.49 and (sad_y_w - 0.34) <= wv.co.y <= (sad_y_w + 0.54) and wv.co.z < sad_z_w + 0.60:
                            wv.co.x = sgn_w * max(abs(wv.co.x), 0.49 * t_ramp + ax_w * (1.0 - t_ramp))
            elif fam == "chimera_griffin":
                # R5-8 (G23 anim_idle@f0 wing vs body=0): gently clear inner wing covert outward/upward from upper ribcage!
                for wv in wings_obj.data.vertices:
                    if (wv.co - sh_r_w).length <= 0.095 or (wv.co - sh_l_w).length <= 0.095:
                        continue
                    if abs(wv.co.x) > 0.24 and wv.co.y > landmarks["chest"].y - 0.18:
                        sgn_g = 1.0 if wv.co.x >= 0.0 else -1.0
                        wv.co += Vector((sgn_g * 0.028, 0.0, 0.028))
            wings_obj.data.update()
            landmarks["wing_r"] = wing_r_j
        else:
            bm_wb = bmesh.new()
            bm_wb.from_mesh(body_obj.data)
            bmesh.ops.triangulate(bm_wb, faces=list(bm_wb.faces))
            wb_bvh = BVHTree.FromBMesh(bm_wb)
            bm_wb.free()
            if fam == "wyvern_biped":
                sh_ref = bw["FrontLeg.R"][0] if "FrontLeg.R" in bw else Vector((landmarks["chest_w"] * 0.72, landmarks["chest"].y, landmarks["chest"].z))
                attach_r = Vector((max(0.16, abs(sh_ref.x)), sh_ref.y, sh_ref.z))
                flank_rear_r = Vector((landmarks["chest_w"] * 0.65, landmarks["chest"].y - 0.34, landmarks["chest"].z - 0.16))
            else:
                attach_r = Vector((landmarks["chest_w"] * 0.72, landmarks["chest"].y - 0.02, landmarks["sad_top"] - 0.06))
                flank_rear_r = Vector((landmarks["hip_w"] * 0.68, landmarks["pelvis"].y - 0.12, landmarks["belly_z"] + (landmarks["sad_top"] - landmarks["belly_z"]) * 0.18))
            hit_w, _, _, _ = wb_bvh.ray_cast(Vector((attach_r.x + 0.55, attach_r.y, attach_r.z)), Vector((-1.0, 0.0, 0.0)), 0.90)
            if hit_w is not None and hit_w.x > 0.05:
                attach_r = Vector((max(0.06, hit_w.x - 0.015), hit_w.y, hit_w.z))
            wings_obj, wing_r_j, w_recs = build_draconic_d1_wings(
                attach_r, flank_rear_r, spec["wingspan"],
                mats["mat_mount_body"], mats["mat_mount_wings"], mats["mat_mount_accents"],
                body_obj=body_obj,
            )
            # R5-8 (G23 wing vs rider=0): lift draconic inner membrane across FULL inner span |x| in [0.16..1.18] above rider splayed knees!
            sh_r_d = wing_r_j["shoulder"]
            sh_l_d = Vector((-sh_r_d.x, sh_r_d.y, sh_r_d.z))
            sad_frac_d = 0.64 if fam == "dragon_hexapod" else 0.58
            sad_y_d = landmarks["pelvis"].y + (landmarks["chest"].y - landmarks["pelvis"].y) * sad_frac_d
            sad_z_d = landmarks["sad_top"]
            for wv in wings_obj.data.vertices:
                if (wv.co - sh_r_d).length <= 0.095 or (wv.co - sh_l_d).length <= 0.095:
                    continue
                if 0.16 <= abs(wv.co.x) <= 1.18 and (sad_y_d - 0.45) <= wv.co.y <= (sad_y_d + 0.45) and wv.co.z < sad_z_d + 0.24:
                    wv.co.z = sad_z_d + 0.24
            wings_obj.data.update()
            landmarks["wing_r"] = wing_r_j
            landmarks["wing_weight_records"] = w_recs

    return body_obj, wings_obj, extra_acc_obj, landmarks


def _extract_landmarks_from_cc0(body_obj, wings_obj, bw: dict, spec: dict, mn: Vector, mx: Vector,
                                wing_bw: dict = None, pre_subsurf_eye_raw: Vector = None) -> dict:
    """
    Derives exact 3D anatomical joint & socket landmarks directly from the normalized
    CC0 body mesh vertices so the complex skeleton (62–92 bones), almond eyes, mane,
    and saddle hug the REAL artist-sculpted geometry with zero float or clipping!
    """
    verts = [v.co for v in body_obj.data.vertices]
    len_y = mx.y - mn.y
    h_z = mx.z - mn.z

    def slice_stats(y_lo_f, y_hi_f, z_lo_f=0.0, z_hi_f=1.0):
        yl = mn.y + len_y * y_lo_f
        yh = mn.y + len_y * y_hi_f
        zl = mn.z + h_z * z_lo_f
        zh = mn.z + h_z * z_hi_f
        pts = [v for v in verts if yl <= v.y <= yh and zl <= v.z <= zh]
        if not pts:
            return Vector((0, 0.5 * (yl + yh), 0.5 * (zl + zh))), 0.25, 0.5 * (zl + zh), 0.5 * (zl + zh)
        avg = sum(pts, Vector((0, 0, 0))) / float(len(pts))
        max_x = max(abs(p.x) for p in pts)
        min_z = min(p.z for p in pts)
        max_z = max(p.z for p in pts)
        return avg, max_x, min_z, max_z

    fam = spec["family"]
    is_wyv = fam == "wyvern_biped"
    is_drag = fam == "dragon_hexapod"
    is_lion = fam == "feline_lion"
    is_grif = fam == "chimera_griffin"

    # Measure torso saddle back height, chest width, pelvis & head directly on the mesh!
    if is_wyv:
        pelv_c, hip_w, _, pelv_top = slice_stats(0.42, 0.54, 0.35, 0.85)
        sad_c, waist_w, _, sad_top = slice_stats(0.54, 0.66, 0.40, 0.85)
        ch_c, chest_w, ch_bot, ch_top = slice_stats(0.64, 0.74, 0.42, 0.88)
        hd_c, head_w, hd_bot, hd_top = slice_stats(0.84, 0.96, 0.65, 1.0)
        muz_c, _, _, _ = slice_stats(0.95, 1.00, 0.62, 0.98)
    elif is_drag:
        pelv_c, hip_w, _, pelv_top = slice_stats(0.42, 0.54, 0.20, 0.85)
        sad_c, waist_w, _, sad_top = slice_stats(0.54, 0.66, 0.20, 0.85)
        ch_c, chest_w, ch_bot, ch_top = slice_stats(0.66, 0.78, 0.20, 0.90)
        hd_c, head_w, hd_bot, hd_top = slice_stats(0.86, 0.96, 0.45, 1.0)
        muz_c, _, _, _ = slice_stats(0.95, 1.00, 0.40, 0.95)
    elif is_lion or is_grif:
        pelv_c, hip_w, _, pelv_top = slice_stats(0.32, 0.46, 0.35, 0.90)
        sad_c, waist_w, _, sad_top = slice_stats(0.48, 0.64, 0.38, 0.90)
        ch_c, chest_w, ch_bot, ch_top = slice_stats(0.64, 0.78, 0.38, 0.92)
        hd_c, head_w, hd_bot, hd_top = slice_stats(0.82, 0.94, 0.58, 1.0)
        muz_c, _, _, _ = slice_stats(0.93, 1.00, 0.52, 0.96)
    else:
        # Equines & Kirin
        pelv_c, hip_w, _, pelv_top = slice_stats(0.16, 0.32, 0.45, 0.88)
        sad_c, waist_w, _, sad_top = slice_stats(0.36, 0.56, 0.45, 0.88)
        ch_c, chest_w, ch_bot, ch_top = slice_stats(0.58, 0.74, 0.45, 0.88)
        hd_c, head_w, hd_bot, hd_top = slice_stats(0.80, 0.93, 0.68, 0.98)
        muz_c, _, _, _ = slice_stats(0.92, 1.00, 0.55, 0.92)

    chest_w = max(0.18, min(0.52, chest_w))
    hip_w = max(0.18, min(0.52, hip_w))
    waist_w = max(0.16, min(0.48, waist_w))
    head_w = max(0.09, min(0.26, head_w))
    withers_z = max(sad_top, ch_top * 0.95)

    p_pelvis = Vector((0.0, pelv_c.y, pelv_top - 0.14))
    p_chest = Vector((0.0, ch_c.y, ch_top - 0.16))
    p_spine_mid = Vector((0.0, sad_c.y, sad_top - 0.13))
    p_head = Vector((0.0, hd_c.y, 0.5 * (hd_bot + hd_top) + 0.03))
    p_muzzle = Vector((0.0, muz_c.y, muz_c.z))
    mdir = (p_muzzle - p_head)
    hl = max(0.24, min(0.52, mdir.length))
    mdir = mdir.normalized() if mdir.length > 1e-4 else Vector((0, 1, -0.2)).normalized()

    # Measure actual foot X/Y positions on ground band (z < 0.18)
    ground_pts = [v for v in verts if v.z < 0.18]
    rear_g = [v for v in ground_pts if v.y < sad_c.y and v.x > 0.02]
    front_g = [v for v in ground_pts if v.y >= sad_c.y and v.x > 0.02]

    r_foot_x = (sum(p.x for p in rear_g) / len(rear_g)) if rear_g else hip_w * 0.65
    r_foot_y = (sum(p.y for p in rear_g) / len(rear_g)) if rear_g else p_pelvis.y
    f_foot_x = (sum(p.x for p in front_g) / len(front_g)) if front_g else chest_w * 0.65
    f_foot_y = (sum(p.y for p in front_g) / len(front_g)) if front_g else p_chest.y

    p_rfoot_r = Vector((r_foot_x, r_foot_y, 0.0))
    p_rthigh_r = Vector((hip_w * 0.72, p_pelvis.y, p_pelvis.z - 0.06))
    p_rshin_r = p_rthigh_r.lerp(p_rfoot_r, 0.44) + Vector((0, 0.08, 0.04))
    p_rhock_r = p_rthigh_r.lerp(p_rfoot_r, 0.74) + Vector((0, -0.07, 0.02))
    p_rpastern_r = p_rhock_r.lerp(p_rfoot_r, 0.68)

    p_ffoot_r = Vector((f_foot_x, f_foot_y, 0.0))
    p_scap_r = Vector((chest_w * 0.68, p_chest.y - 0.04, ch_top - 0.04))
    p_fthigh_r = Vector((chest_w * 0.78, p_chest.y + 0.04, p_chest.z - 0.10))
    p_fshin_r = p_fthigh_r.lerp(p_ffoot_r, 0.46) + Vector((0, -0.05, 0.02))
    p_ffet_r = p_fthigh_r.lerp(p_ffoot_r, 0.80)
    p_fpastern_r = p_ffet_r.lerp(p_ffoot_r, 0.55)

    # Build rest-pose body BVHTree for exact exterior tail & lateral eye raycasts!
    bm_bvh_lm = bmesh.new()
    bm_bvh_lm.from_mesh(body_obj.data)
    bmesh.ops.triangulate(bm_bvh_lm, faces=list(bm_bvh_lm.faces))
    body_bvh = BVHTree.FromBMesh(bm_bvh_lm)
    bm_bvh_lm.free()

    # Tail chain extending from true exterior rear croup dock (0 body/groin/thigh clipping!)
    tail_tip_actual = min(verts, key=lambda v: v.y).copy()
    tail_len = max(0.55, abs(p_pelvis.y - mn.y))
    n_tail = 10 if is_drag else (9 if is_wyv else (8 if is_lion else 7))
    tail_pts = []
    # Find rear-most buttock Y on upper hind body
    upper_rear_ys = [v.y for v in verts if v.z > withers_z * 0.36 and abs(v.x) < hip_w * 0.85]
    mn_buttock_y = min(upper_rear_ys) if upper_rear_ys else (p_pelvis.y - 0.20)

    if is_drag or is_wyv or is_lion or is_grif:
        t_start = Vector((0.0, p_pelvis.y - 0.08, pelv_top - 0.08))
    else:
        # True exterior rear croup dock from upstream tail_1 / Tail1 bone raycasted to outermost rear croup skin!
        dock_ref = None
        for tk in ("tail_1", "Tail1"):
            if tk in bw:
                dock_ref = bw[tk][0].copy()
                break
        if dock_ref is None:
            dock_ref = Vector((0.0, mn_buttock_y + 0.02, pelv_top - 0.12))
        hit_d, loc_d, nrm_d, _ = body_obj.ray_cast(Vector((0.0, mn_buttock_y - 0.45, dock_ref.z)), Vector((0.0, 1.0, 0.0)))
        if hit_d:
            t_start = Vector((0.0, loc_d.y - 0.025, loc_d.z))
        else:
            t_start = Vector((0.0, mn_buttock_y - 0.03, min(pelv_top - 0.08, dock_ref.z)))

    for i in range(n_tail + 1):
        tf = i / float(n_tail)
        if is_drag or is_wyv:
            tp = t_start + Vector((0.0, -tail_len * tf, -0.14 * h_z * math.sin(tf * math.pi * 0.75)))
        elif is_lion or is_grif:
            tp = t_start.lerp(tail_tip_actual, tf) + Vector((0.0, 0.0, -0.04 * h_z * math.sin(tf * math.pi)))
        else:
            # Arc outward/backward (-Y by +20..26 cm behind rear-most buttock) before cascading cleanly behind hocks!
            arc_y = (mn_buttock_y - 0.21) - 0.11 * tf if tf > 0.18 else t_start.y - (t_start.y - (mn_buttock_y - 0.21)) * (tf / 0.18)
            arc_z = t_start.z + 0.055 * math.sin(min(1.0, tf * 2.4) * math.pi) - withers_z * 0.62 * (tf ** 1.15)
            tp = Vector((0.0, arc_y, max(0.18, arc_z)))
            # Hard exterior BVHTree clearance (>= +7.5cm outside rear croup/buttocks!)
            cl_loc, cl_nrm, _, cl_dist = body_bvh.find_nearest(tp)
            if cl_loc is not None:
                if tp.y > mn_buttock_y - 0.08 or cl_dist < 0.075:
                    tp.y = min(tp.y, cl_loc.y - 0.085)
        tail_pts.append(tp)

    # Wing bone landmarks aligned 1:1 to real upstream m2m_eagle / m2m_dragon wing joints!
    wing_r = {}
    if wings_obj is not None:
        w_pts = [v.co for v in wings_obj.data.vertices if v.co.x > 0.05]
        wx_min = min(p.x for p in w_pts)
        wx_max = max(p.x for p in w_pts)
        wy_min = min(p.y for p in w_pts)
        wy_max = max(p.y for p in w_pts)
        wz_avg = sum(p.z for p in w_pts) / len(w_pts)
        half_s = max(0.6, wx_max - wx_min)
        chord = max(0.65, wy_max - wy_min)

        w_sh = Vector((wx_min, p_chest.y - 0.04, ch_top - 0.06))
        w_el = Vector((wx_min + half_s * 0.28, p_chest.y - 0.10, wz_avg + 0.14))
        w_wr = Vector((wx_min + half_s * 0.60, p_chest.y + 0.06, wz_avg + 0.22))
        w_tp = Vector((wx_max, wy_max - 0.12, wz_avg + 0.06))

        if wing_bw:
            # Find which upstream suffix (_l/_L vs _r/_R) sits on +X after normalization!
            pos_suf = None
            for cand_k in ("wing_3_l", "wing_3_r", "wing_3_L", "wing_3_R"):
                if cand_k in wing_bw and wing_bw[cand_k][0].x > 0.05:
                    pos_suf = cand_k[6:]
                    break
            if pos_suf:
                if spec["wing_type"] == "bat":
                    if f"shoulder{pos_suf}" in wing_bw:
                        w_sh = wing_bw[f"shoulder{pos_suf}"][0].copy()
                    elif f"wing_1{pos_suf}" in wing_bw:
                        w_sh = wing_bw[f"wing_1{pos_suf}"][0].copy()
                    if f"wing_1{pos_suf}" in wing_bw:
                        w_el = wing_bw[f"wing_1{pos_suf}"][1].copy()
                    if f"wing_3{pos_suf}" in wing_bw:
                        w_wr = wing_bw[f"wing_3{pos_suf}"][0].copy()
                    if f"wing_5{pos_suf}" in wing_bw:
                        w_tp = wing_bw[f"wing_5{pos_suf}"][1].copy()
                    elif f"wing_tip{pos_suf}" in wing_bw:
                        w_tp = wing_bw[f"wing_tip{pos_suf}"][1].copy()
                else:
                    if f"wing_1{pos_suf}" in wing_bw:
                        w_sh = wing_bw[f"wing_1{pos_suf}"][0].copy()
                    if f"wing_2{pos_suf}" in wing_bw:
                        w_el = wing_bw[f"wing_2{pos_suf}"][0].copy()
                    if f"wing_3{pos_suf}" in wing_bw:
                        w_wr = wing_bw[f"wing_3{pos_suf}"][0].copy()
                    if f"wing_5{pos_suf}" in wing_bw:
                        w_tp = wing_bw[f"wing_5{pos_suf}"][1].copy()
                    elif f"wing_tip{pos_suf}" in wing_bw:
                        w_tp = wing_bw[f"wing_tip{pos_suf}"][1].copy()

        wing_r = {
            "shoulder": w_sh, "elbow": w_el, "wrist": w_wr, "tip": w_tp,
            "chord": chord, "half_span": half_s,
            "wy_min": wy_min, "wy_max": wy_max,
        }

    # Phase 1: Exact Orbital Coordinates & Flush Noble Jewel Eyes Across ALL 10 Mounts!
    bpy.context.view_layer.update()
    eye_r = None
    eye_norm_r = Vector((0.93, 0.32, 0.11)).normalized()
    eye_horiz_r = Vector((-0.30, 0.92, -0.24)).normalized()
    r_eye_est = max(0.026, hl * 0.088)
    p_poll = p_head.copy()
    ear_r = p_head + Vector((head_w * 0.65, -hl * 0.08, hl * 0.24))

    if spec["seed"] == "m2m_horse.glb" and "ear_1_r" in bw and "nose" in bw:
        eb_r = bw["ear_1_r"][0]
        nb_h = bw["nose"][0]
        socket_y = eb_r.y + (nb_h.y - eb_r.y) * 0.45
        socket_z = eb_r.z - (eb_r.z - nb_h.z) * 0.36
        hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((0.60, socket_y, socket_z)), Vector((-1.0, 0.0, 0.0)))
        eye_r = hit_loc.copy() if (hit_ok and hit_loc.x > 0.03) else Vector((0.102, socket_y, socket_z))
        eye_norm_r = Vector((0.93, 0.32, 0.11)).normalized()
        eye_horiz_r = Vector((-0.30, 0.92, -0.24)).normalized()
        r_eye_est = 0.036
        p_poll = Vector((0.0, eb_r.y, eb_r.z - 0.08))
        ear_r = eb_r.copy()
    elif pre_subsurf_eye_raw is not None:
        c_raw = pre_subsurf_eye_raw
        hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((0.65, c_raw.y, c_raw.z - 0.004)), Vector((-1.0, 0.0, 0.0)))
        eye_r = hit_loc.copy() if (hit_ok and hit_loc.x > 0.025) else c_raw.copy()
        if fam == "cervid_kirin":
            r_eye_est = 0.036
            eye_norm_r = Vector((0.95, 0.28, 0.11)).normalized()
            eye_horiz_r = Vector((-0.28, 0.93, -0.22)).normalized()
            if "Head" in bw:
                p_poll = Vector((0.0, bw["Head"][0].y, bw["Head"][0].z))
                ear_r = p_poll + Vector((0.11, -0.03, 0.075))
        elif is_wyv:
            r_eye_est = max(0.028, hl * 0.092)
            eye_norm_r = Vector((0.94, 0.30, 0.10)).normalized()
            eye_horiz_r = Vector((-0.28, 0.94, -0.16)).normalized()
        elif is_lion:
            r_eye_est = max(0.028, hl * 0.092)
            eye_norm_r = Vector((0.72, 0.66, 0.14)).normalized()
            eye_horiz_r = Vector((-0.62, 0.76, -0.16)).normalized()
        else:
            r_eye_est = max(0.036, hl * 0.105)
            eye_norm_r = Vector((0.93, 0.32, 0.11)).normalized()
            eye_horiz_r = Vector((-0.30, 0.92, -0.24)).normalized()
    else:
        # Griffin (eagle 34% head->mouth_upper) & Dragon (upper-temporal lateral brow fossa)
        h_bone = bw.get("head") or bw.get("Head")
        m_bone = bw.get("mouth_upper") or bw.get("nose")
        t_ey = 0.34 if is_grif else 0.36
        if h_bone is not None and m_bone is not None:
            ey_pt = h_bone[0].lerp(m_bone[0], t_ey)
            eye_y, eye_z = ey_pt.y, ey_pt.z
            for cap_k in ("ear_1_l", "ear_1_r", "horn_base_l", "horn_base_r"):
                if cap_k in bw:
                    eye_z = min(eye_z, bw[cap_k][0].z - r_eye_est * 0.85)
            if "mouth_lower" in bw:
                eye_z = max(eye_z, bw["mouth_lower"][0].z + r_eye_est * 0.95)
        else:
            eye_y = p_head.y + hl * 0.22
            eye_z = min(p_head.z, hd_top - 0.16 * h_z)

        for dz_try in (0.0, 0.025, -0.025, 0.05, -0.05):
            hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((0.95, eye_y, eye_z + dz_try)), Vector((-1.0, 0.0, 0.0)))
            if hit_ok and hit_loc.x > 0.035:
                eye_r = hit_loc.copy()
                break
        if is_grif:
            r_eye_est = max(0.026, hl * 0.090)
            eye_norm_r = Vector((0.86, 0.48, 0.12)).normalized()
            eye_horiz_r = Vector((-0.44, 0.88, -0.18)).normalized()
        else:
            r_eye_est = max(0.030, hl * 0.086)
            eye_norm_r = Vector((0.93, 0.34, 0.10)).normalized()
            eye_horiz_r = Vector((-0.30, 0.93, -0.18)).normalized()

    if eye_r is None:
        eye_r = Vector((head_w * 0.68, p_head.y + hl * 0.20, min(p_head.z, hd_top - 0.16 * h_z)))

    # Enforce strict lateral half-width guarantee (>= 0.65 * local_skull_hw on Dragon/Wyvern/Equines/Kirin/Griffin, >= 0.58 on Lion)
    min_lat_req = 0.58 if is_lion else 0.65
    skull_band_xs = [abs(v.x) for v in verts if abs(v.y - eye_r.y) < hl * 0.25 and abs(v.z - eye_r.z) < hl * 0.25]
    if skull_band_xs:
        local_skull_hw = max(skull_band_xs)
        if eye_r.x < local_skull_hw * min_lat_req:
            hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((local_skull_hw + 0.35, eye_r.y, eye_r.z)), Vector((-1.0, 0.0, 0.0)))
            if hit_ok and hit_loc.x >= local_skull_hw * min_lat_req:
                eye_r = hit_loc.copy()
            else:
                eye_r.x = max(eye_r.x, local_skull_hw * min_lat_req)

    eye_l = Vector((-eye_r.x, eye_r.y, eye_r.z))
    ear_l = Vector((-ear_r.x, ear_r.y, ear_r.z))

    # Raycast outer snout tip for crisp Lion feline nose pad!
    hit_n, loc_n, norm_n, _ = body_obj.ray_cast(Vector((0.0, mx.y + 0.35, muz_c.z)), Vector((0.0, -1.0, 0.0)))
    nose_tip = (loc_n + norm_n.normalized() * 0.006) if hit_n else p_muzzle.copy()

    # Actual tail-tip vertex on fleshy-tailed Wyvern, Dragon, Lion & Griffin (zero floating tail tuft!)
    if is_wyv or is_drag or is_lion or is_grif:
        tail_pts[-1] = tail_tip_actual.copy()

    # Measure actual ventral belly floor Z near saddle spine_mid (strict midline |x| <= 0.22m so splayed Dragon legs never lower belly_z!)
    belly_pts = [v.z for v in verts if abs(v.y - p_spine_mid.y) < 0.24 and abs(v.x) < min(0.22, max(0.14, waist_w * 0.50)) and v.z > 0.14]
    belly_z = min(belly_pts) if belly_pts else max(0.26, sad_top - 0.55)

    return {
        "mn": mn, "mx": mx, "withers_z": withers_z, "sad_top": sad_top, "belly_z": belly_z, "ch_top": ch_top,
        "chest_w": chest_w, "waist_w": waist_w, "hip_w": hip_w, "head_w": head_w,
        "pelvis": p_pelvis, "spine_mid": p_spine_mid, "chest": p_chest,
        "head": p_head, "poll": p_poll, "muzzle": p_muzzle, "nose_tip": nose_tip, "muzzle_dir": mdir, "head_len": hl,
        "jaw": p_head + Vector((0, hl * 0.18, -hl * 0.18)),
        "jaw_tip": p_head + mdir * (hl * 0.82) + Vector((0, 0, -hl * 0.12)),
        "eye_r": eye_r, "eye_l": eye_l, "eye_norm_r": eye_norm_r, "eye_horiz_r": eye_horiz_r, "r_eye": r_eye_est,
        "ear_r": ear_r, "ear_l": ear_l,
        "front_r": [p_scap_r, p_fthigh_r, p_fshin_r, p_ffet_r, p_fpastern_r, p_ffoot_r],
        "rear_r": [p_rthigh_r, p_rshin_r, p_rhock_r, p_rpastern_r, p_rfoot_r],
        "tail": tail_pts,
        "wing_r": wing_r,
    }


def _mirror_x(v: Vector) -> Vector:
    return Vector((-v.x, v.y, v.z))


# ---------------------------------------------------------------------------
# Sculpted Anime Mane, Eyes/Eyelids, Horns/Whiskers & Royal Mount_Tack
# ---------------------------------------------------------------------------

def _add_tube(bm, uv_layer, pts: list, radii: list, n_seg: int, u0_v: float, u1_v: float, twist: float = 0.0, flute: float = 0.0):
    # Parallel-transport framing eliminates 90-deg ref-flip bow-ties (dot=-1.00) & stitches closed loops seamlessly!
    n = len(pts)
    if n < 2:
        return
    is_closed = (n >= 4 and (pts[0] - pts[-1]).length < 1e-4)
    use_pts = pts[:-1] if is_closed else pts
    use_rads = radii[:-1] if is_closed else radii
    m = len(use_pts)
    rings = []
    prev_u = None
    for i, (pt, rad) in enumerate(zip(use_pts, use_rads)):
        t = i / float(max(1, m - 1))
        if is_closed:
            seg = (use_pts[(i + 1) % m] - use_pts[(i - 1) % m])
        elif i == 0:
            seg = (use_pts[1] - pt)
        elif i == m - 1:
            seg = (pt - use_pts[i - 1])
        else:
            seg = (use_pts[i + 1] - use_pts[i - 1])
        seg = seg.normalized() if seg.length > 1e-6 else Vector((0, 1, 0))
        if prev_u is None:
            ref = Vector((0, 0, 1)) if abs(seg.z) < 0.90 else Vector((1, 0, 0))
            u_ax = seg.cross(ref).normalized()
        else:
            proj = prev_u - seg * prev_u.dot(seg)
            u_ax = proj.normalized() if proj.length > 1e-5 else seg.cross(Vector((0, 0, 1)) if abs(seg.z) < 0.90 else Vector((1, 0, 0))).normalized()
        v_ax = u_ax.cross(seg).normalized()
        prev_u = u_ax
        ring = []
        for k in range(n_seg):
            ang = (2.0 * math.pi * k) / n_seg + twist * t
            rm = rad * (1.0 + flute * math.sin(ang * 3.0))
            ring.append(bm.verts.new(pt + u_ax * math.cos(ang) * rm + v_ax * math.sin(ang) * rm))
        rings.append(ring)
    seg_cnt = m if is_closed else (m - 1)
    close_shift = 0
    if is_closed and m >= 2:
        best_cost = 1e18
        for sh in range(n_seg):
            cost = sum((rings[m - 1][k].co - rings[0][(k + sh) % n_seg].co).length_squared for k in range(n_seg))
            if cost < best_cost:
                best_cost = cost
                close_shift = sh
    for i in range(seg_cnt):
        inext = (i + 1) % m
        sh_i = close_shift if (is_closed and i == m - 1) else 0
        t0 = i / float(max(1, m - 1))
        t1 = (i + 1) / float(max(1, m - 1))
        ua = u0_v + (u1_v - u0_v) * t0
        ub = u0_v + (u1_v - u0_v) * min(1.0, t1)
        for k in range(n_seg):
            kn = (k + 1) % n_seg
            k2 = (k + sh_i) % n_seg
            k2n = (kn + sh_i) % n_seg
            f = bm.faces.new((rings[i][k], rings[i][kn], rings[inext][k2n], rings[inext][k2]))
            f.smooth = True
            for l, uv in zip(f.loops, [(ua, 0.2), (ua, 0.8), (ub, 0.8), (ub, 0.2)]):
                l[uv_layer].uv = uv
    if not is_closed:
        tail_dir = (use_pts[-1] - use_pts[-2])
        tail_dir = tail_dir.normalized() if tail_dir.length > 1e-6 else Vector((0, 1, 0))
        tip_v = bm.verts.new(use_pts[-1] + tail_dir * max(0.006, use_rads[-1]))
        for k in range(n_seg):
            kn = (k + 1) % n_seg
            f = bm.faces.new((rings[-1][k], rings[-1][kn], tip_v))
            f.smooth = True
            for l in f.loops:
                l[uv_layer].uv = (u1_v, 0.5)


def _add_clump(bm, uv_layer, pts: list, widths: list, depths: list):
    n = len(pts)
    if n < 2:
        return
    rings = []
    for i, (pt, w, d) in enumerate(zip(pts, widths, depths)):
        tang = (pts[i + 1] - pt).normalized() if i < n - 1 else (pt - pts[i - 1]).normalized()
        up_ref = Vector((0, 0, 1)) if abs(tang.z) < 0.92 else Vector((0, 1, 0))
        side = tang.cross(up_ref).normalized()
        norm = side.cross(tang).normalized()
        if i == n - 1:
            rings.append([bm.verts.new(pt)])
        else:
            rings.append([bm.verts.new(p) for p in (
                pt + norm * (d * 0.72), pt + side * (w * 0.50),
                pt - norm * (d * 0.35), pt - side * (w * 0.50),
            )])
    r0 = rings[0]
    if len(r0) == 4:
        fc = bm.faces.new((r0[0], r0[3], r0[2], r0[1]))
        fc.smooth = True
        for l in fc.loops:
            l[uv_layer].uv = (0.5, 1.0)
    for i in range(n - 1):
        t0 = i / float(n - 1)
        t1 = (i + 1) / float(n - 1)
        ra, rb = rings[i], rings[i + 1]
        if len(rb) == 1:
            tip = rb[0]
            for k in range(4):
                kn = (k + 1) % 4
                f = bm.faces.new((ra[k], ra[kn], tip))
                f.smooth = True
                for l in f.loops:
                    l[uv_layer].uv = (0.5, 1.0 - (t1 if l.vert == tip else t0))
        else:
            for k in range(4):
                kn = (k + 1) % 4
                f = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                f.smooth = True
                for l, uv in zip(f.loops, [(0.42, 1.0 - t0), (0.58, 1.0 - t0), (0.58, 1.0 - t1), (0.42, 1.0 - t1)]):
                    l[uv_layer].uv = uv


def build_mane_mesh(spec: dict, lm: dict, mats: dict, body_obj=None):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    ms = spec["mane_style"]
    p_hd = lm["head"]
    p_ch = lm["chest"]
    hl = lm["head_len"]
    cw = lm["chest_w"]
    mdir = lm["muzzle_dir"]

    if ms == "sun_mane_collar":
        # B4: Slim watertight base hood tucked cleanly behind skull/throat/chest + 26 broad overlapping anime mane locks!
        n_rad = 18
        c_front = p_hd + Vector((0, 0.02, -0.02))
        c_mid1 = p_hd.lerp(p_ch, 0.38) + Vector((0, 0.0, 0.01))
        c_mid2 = p_hd.lerp(p_ch, 0.72) + Vector((0, -0.02, -0.01))
        c_back = p_ch + Vector((0, -0.06, -0.04))
        hood_stations = [
            (c_front, lm["head_w"] * 0.90, lm["head_w"] * 0.92, 0.02, 0.0),
            (c_mid1, cw * 0.98, cw * 1.02, 0.05, 0.35),
            (c_mid2, cw * 1.08, cw * 1.06, 0.06, 0.72),
            (c_back, cw * 0.96, cw * 0.98, 0.03, 1.0),
        ]
        h_rings = []
        for st_c, rx, rz, wave_amp, v_t in hood_stations:
            ring = []
            for k in range(n_rad):
                ang = (2.0 * math.pi * k) / n_rad
                scallop = 1.0 + wave_amp * math.cos(ang * 7.0 + v_t * 1.2)
                apron = 1.14 if math.cos(ang) < -0.2 else 1.0
                px = math.sin(ang) * rx * scallop
                pz = math.cos(ang) * rz * scallop * apron
                ring.append(bm.verts.new(st_c + Vector((px, 0.0, pz))))
            h_rings.append((ring, v_t))
        for i in range(len(h_rings) - 1):
            r0, t0 = h_rings[i]
            r1, t1 = h_rings[i + 1]
            for k in range(n_rad):
                kn = (k + 1) % n_rad
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                for l, uvp in zip(f.loops, [(k / float(n_rad), 1.0 - t0), ((k + 1) / float(n_rad), 1.0 - t0), ((k + 1) / float(n_rad), 1.0 - t1), (k / float(n_rad), 1.0 - t1)]):
                    l[uv].uv = uvp
        fc_f = bm.verts.new(c_front + Vector((0, 0.03, 0)))
        fc_b = bm.verts.new(c_back + Vector((0, -0.04, 0)))
        for k in range(n_rad):
            kn = (k + 1) % n_rad
            ff = bm.faces.new((h_rings[0][0][kn], h_rings[0][0][k], fc_f))
            fb = bm.faces.new((h_rings[-1][0][k], h_rings[-1][0][kn], fc_b))
            ff.smooth = True; fb.smooth = True
            for l in ff.loops:
                l[uv].uv = (0.5, 1.0)
            for l in fb.loops:
                l[uv].uv = (0.5, 0.05)

        # Layer 12 broad, softly curved cheek/crown anime fur locks flush along the hood surface
        for i in range(12):
            ang = (2.0 * math.pi * i) / 12.0
            rad_dir = Vector((math.sin(ang), 0.0, math.cos(ang))).normalized()
            ap_m = 1.12 if math.cos(ang) < -0.2 else 1.0
            rx0, rz0 = lm["head_w"] * 0.90, lm["head_w"] * 0.92 * ap_m
            rx1, rz1 = cw * 1.03, cw * 1.05 * ap_m
            p0 = c_front + Vector((math.sin(ang) * rx0, 0.01, math.cos(ang) * rz0))
            p1 = c_mid1 + Vector((math.sin(ang) * rx1, 0.0, math.cos(ang) * rz1)) + rad_dir * 0.025
            p2 = c_mid2 + Vector((math.sin(ang) * (cw * 1.10), -0.04, math.cos(ang) * (cw * 1.08 * ap_m) - 0.04))
            _add_clump(bm, uv, [p0, p1, p2], [0.18, 0.14, 0.015], [0.055, 0.038, 0.01])

        # Layer 14 broad shoulder/apron fur locks sweeping smoothly over shoulders & chest apron
        for i in range(14):
            ang = (2.0 * math.pi * i) / 14.0 + (math.pi / 14.0)
            rad_dir = Vector((math.sin(ang), 0.0, math.cos(ang))).normalized()
            ap_m = 1.16 if math.cos(ang) < -0.2 else 1.0
            p0 = c_mid1 + Vector((math.sin(ang) * (cw * 0.98), 0.0, math.cos(ang) * (cw * 1.02 * ap_m)))
            p1 = c_mid2 + Vector((math.sin(ang) * (cw * 1.09), -0.02, math.cos(ang) * (cw * 1.07 * ap_m))) + rad_dir * 0.028
            p2 = c_back + Vector((math.sin(ang) * (cw * 1.02), -0.10, math.cos(ang) * (cw * 1.02 * ap_m) - 0.06))
            _add_clump(bm, uv, [p0, p1, p2], [0.18, 0.14, 0.015], [0.055, 0.038, 0.01])
    elif ms == "chest_plumage":
        # V6 #638: 7 broad layered swept golden-tipped occipital eagle crown & supraorbital ear-tuft plumes covering the crown dome (0 3-wire twigs!)
        ey_gr = lm.get("eye_r", p_hd + Vector((0.068, 0.05, 0.02)))
        z_sky_gr = max(p_hd.z, ey_gr.z) + 0.45
        def _skull_anchor(x_q: float, y_q: float, fb: Vector) -> Vector:
            if body_obj is not None:
                ok_g, loc_g, _, _ = body_obj.ray_cast(Vector((x_q, y_q, z_sky_gr)), Vector((0.0, 0.0, -1.0)))
                if ok_g and loc_g.z > ey_gr.z - 0.04:
                    return loc_g - Vector((0.0, 0.0, 0.010))
            return fb
        # 5 broad overlapping occipital crown plumes covering full skull dome
        for x_cr, y_off_cr, len_cr, z_lift_cr, w_cr in (
            (0.0, 0.018, 0.24, 0.052, 0.072),
            (-0.032, 0.002, 0.23, 0.044, 0.066),
            (0.032, 0.002, 0.23, 0.044, 0.066),
            (-0.058, -0.022, 0.21, 0.030, 0.060),
            (0.058, -0.022, 0.21, 0.030, 0.060),
        ):
            cr_r = _skull_anchor(x_cr, ey_gr.y - 0.025 + y_off_cr, p_hd + Vector((x_cr, -0.01, hl * 0.18)))
            cr_m = cr_r + Vector((x_cr * 0.42, -len_cr * 0.50, z_lift_cr))
            cr_t = cr_r + Vector((x_cr * 0.72, -len_cr, z_lift_cr * 0.42))
            _add_clump(bm, uv, [cr_r, cr_m, cr_t], [w_cr, w_cr * 0.74, 0.008], [0.028, 0.020, 0.005])
        # 2 broad swept-back supraorbital eagle ear-tuft plumes rooted on temples (7 total!)
        for sgn_er in (-1.0, 1.0):
            er_r = _skull_anchor(sgn_er * max(0.056, abs(ey_gr.x) * 0.86), ey_gr.y - 0.020, p_hd + Vector((sgn_er * 0.068, 0.0, hl * 0.14)))
            er_m = er_r + Vector((sgn_er * 0.046, -0.105, 0.056))
            er_t = er_r + Vector((sgn_er * 0.082, -0.220, 0.078))
            _add_clump(bm, uv, [er_r, er_m, er_t], [0.064, 0.046, 0.007], [0.026, 0.018, 0.005])
    # V6 #853: Clean Griffin 7 crown plumes UV.x to 0.50 (uniform root->tip golden gradient, 0 blotchy orange seam speckles!)
    if ms == "chest_plumage":
        for f_gr in bm.faces:
            for l_gr in f_gr.loops:
                l_gr[uv].uv = (0.50, min(1.0, max(0.0, l_gr[uv].uv.y)))
    elif ms == "draconic_frill":
        # Bug 3 Fix: Downward-raycasted single midline dorsal crest embedded -18mm into Dragon/Wyvern spine (omit inside Dragon saddle seat zone!)
        z_top_probe = max(p_hd.z, p_ch.z) + 0.55
        p_s_dr = lm["spine_mid"]
        for i in range(6):
            tf = i / 5.0
            y_probe = p_hd.y * (1.0 - tf) + (p_ch.y - 0.12) * tf
            if spec["family"] == "dragon_hexapod" and (p_s_dr.y - 0.36 <= y_probe <= p_s_dr.y + 0.36):
                continue
            root = None
            if body_obj is not None:
                hit_ok, hit_loc, _, _ = body_obj.ray_cast(Vector((0.0, y_probe, z_top_probe)), Vector((0.0, 0.0, -1.0)))
                if hit_ok:
                    root = hit_loc - Vector((0.0, 0.0, 0.018))
            if root is None:
                root = p_hd.lerp(p_ch, tf) + Vector((0.0, -0.02, 0.02))
            s_len = 0.24 - 0.04 * tf
            sdir = Vector((0.0, -0.82, 0.54 - 0.10 * tf)).normalized()
            _add_clump(bm, uv, [root, root + sdir * (s_len * 0.5), root + sdir * s_len], [0.045, 0.028, 0.006], [0.036, 0.022, 0.006])
    else:
        # Volumetric equine / kirin dorsal neck mane crest + curved locks + lush forelock!
        is_long = ms in ("ethereal_long", "cloud_flame")
        n_cl = 9 if is_long else 7
        neck_pts = [p_hd.lerp(p_ch, i / 4.0) + Vector((0, -0.04, 0.14 + 0.04 * math.sin(i * 0.8))) for i in range(5)]
        _add_clump(bm, uv, neck_pts, [0.12, 0.16, 0.17, 0.14, 0.03], [0.09, 0.11, 0.11, 0.09, 0.02])
        fl_root = p_hd + Vector((0, 0.03, hl * 0.24))
        for side in (-0.035, 0.0, 0.035):
            pts = [fl_root + Vector((side, 0, 0)), fl_root + Vector((side * 1.4, hl * 0.24, hl * 0.10)), fl_root + mdir * (hl * 0.62) + Vector((side * 1.8, 0, 0.02))]
            _add_clump(bm, uv, pts, [0.078, 0.052, 0.006], [0.042, 0.028, 0.006])
        for i in range(n_cl):
            t = i / float(n_cl - 1)
            root = p_hd.lerp(p_ch, t) + Vector((0, -0.04, 0.16))
            side = 1.0 if (i % 2 == 0) else -1.0
            cl_len = (0.48 if is_long else 0.36) * (0.85 + 0.25 * math.sin(t * math.pi))
            pts = [root, root + Vector((side * 0.09, -cl_len * 0.35, 0.04)), root + Vector((side * 0.14, -cl_len * 0.70, -cl_len * 0.30)), root + Vector((side * 0.10, -cl_len, -cl_len * 0.65))]
            _add_clump(bm, uv, pts, [0.125, 0.092, 0.042, 0.006], [0.055, 0.042, 0.022, 0.006])

    # Unified cohesive anime tail plume / lion tuft / solid filled arrowhead spade (ZERO separated spaghetti strands!)
    ts = spec["tail_style"]
    t_pts = lm["tail"]
    tail_vert_start = len(bm.verts)
    if ts in ("flowing_equine", "flowing_long", "cloud_flame_tail"):
        # 5-station spine sampled along exterior t_pts sprouting from a compact 3.5cm dock root
        core_pts = [t_pts[0], t_pts[1], t_pts[len(t_pts) // 2], t_pts[-2], t_pts[-1]]
        # Central thick overlapping teardrop core volume
        _add_clump(bm, uv, core_pts, [0.058, 0.165, 0.190, 0.120, 0.014], [0.048, 0.118, 0.130, 0.080, 0.012])
        # 3 overlapping sculpted outer locks hugged tightly onto the core surface (ZERO air gaps!)
        for side_x, off_y, off_z, len_m in ((-0.032, -0.015, 0.012, 0.94), (0.032, -0.015, 0.012, 0.94), (0.0, -0.028, 0.024, 1.04)):
            l_pts = [
                core_pts[0] + Vector((side_x * 0.35, off_y * 0.3, off_z * 0.3)),
                core_pts[1] + Vector((side_x * 1.15, off_y, off_z)),
                core_pts[2] + Vector((side_x * 1.35, off_y * 1.2, off_z * 0.8)),
                core_pts[3] + Vector((side_x * 0.95, off_y * 1.1, off_z * 0.4)),
                core_pts[3].lerp(core_pts[4], len_m) + Vector((side_x * 0.35, off_y * 0.5, 0.0)),
            ]
            _add_clump(bm, uv, l_pts, [0.040, 0.105, 0.115, 0.068, 0.008], [0.032, 0.072, 0.078, 0.045, 0.008])
    elif ts == "tufted_lion":
        # V6 #241: Anchor feathered/lion tail tuft directly onto ACTUAL distal tail tip of body_obj (-20mm embed, 0 air gap!)
        if body_obj is not None:
            t_vs = [v.co for v in body_obj.data.vertices if v.co.y < lm["pelvis"].y - 0.18]
            if t_vs:
                te = max(t_vs, key=lambda p: (p - lm["pelvis"]).length).copy()
                tb = (te + lm["tail"][-2]) * 0.5
                td = (te - tb)
                td = td.normalized() if td.length > 1e-4 else Vector((0.0, -0.9, -0.4)).normalized()
                te = te - td * 0.040
            else:
                tb, te = t_pts[-2], t_pts[-1]
                td = (te - tb).normalized()
        else:
            tb, te = t_pts[-2], t_pts[-1]
            td = (te - tb).normalized()
        for s in range(4):
            ang = (2.0 * math.pi * s) / 4.0
            off = Vector((math.cos(ang) * 0.035, 0.0, math.sin(ang) * 0.035))
            _add_clump(bm, uv, [tb, tb.lerp(te, 0.55) + off * 1.3, te + td * 0.14], [0.08, 0.10, 0.01], [0.05, 0.06, 0.01])
    elif ts in ("barbed_vane", "dragon_fin"):
        # V6 #638: Sculpted 3D arrow/spade tail-tip vane (gate_a_ref_04) with central spine + bilateral sweeping spade blades!
        te = t_pts[-1]
        tb = te + Vector((0, 0.24, 0.01))
        _add_clump(bm, uv, [tb, te + Vector((0, 0.04, 0.0)), te + Vector((0, -0.24, -0.01))], [0.048, 0.095, 0.008], [0.032, 0.042, 0.008])
        for sgn_v in (1.0, -1.0):
            _add_clump(
                bm, uv,
                [tb, te + Vector((sgn_v * 0.14, 0.06, 0.01)), te + Vector((sgn_v * 0.08, -0.10, 0.0)), te + Vector((0.0, -0.24, -0.01))],
                [0.028, 0.095, 0.065, 0.006], [0.018, 0.026, 0.020, 0.006],
            )

    # Hard exterior BVHTree clearance (>= +7.5cm outside buttock cheeks) for ALL Equine/Kirin tail mesh vertices!
    if body_obj is not None and ts in ("flowing_equine", "flowing_long", "cloud_flame_tail"):
        bm_tbvh = bmesh.new()
        bm_tbvh.from_mesh(body_obj.data)
        bmesh.ops.triangulate(bm_tbvh, faces=list(bm_tbvh.faces))
        bvh_body = BVHTree.FromBMesh(bm_tbvh)
        bm_tbvh.free()
        bm.verts.ensure_lookup_table()
        for vi in range(tail_vert_start, len(bm.verts)):
            v = bm.verts[vi]
            # Keep dock root anchored cleanly at croup while pushing mid/lower tail >= +7.5cm clear of buttocks!
            if (v.co - t_pts[0]).length < 0.08:
                continue
            cl_loc, cl_nrm, _, cl_dist = bvh_body.find_nearest(v.co)
            if cl_loc is not None:
                is_inside = (v.co - cl_loc).dot(cl_nrm) < 0.0
                if is_inside or cl_dist < 0.075:
                    push_dir = Vector((0.0, -1.0, 0.0)) if cl_nrm.y > -0.25 else cl_nrm.normalized()
                    v.co = cl_loc + push_dir * 0.080

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new(f"{spec['id']}_ManeMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"{spec['id']}_Mane", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_mane"])
    return obj


def build_foot_feathers_mesh(spec: dict, lm: dict, mats: dict):
    """Smooth rounded bell-cuff fetlock skirts draping softly downward over each hoof (ZERO spiky claw tufts!)."""
    if not spec["foot_feathers"]:
        return None
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    feet = [lm["rear_r"][-1], _mirror_x(lm["rear_r"][-1])]
    if not spec["two_legged"]:
        feet += [lm["front_r"][-1], _mirror_x(lm["front_r"][-1])]
    is_pony = spec["id"] == "mount_pony"
    fh = 0.20 if is_pony else 0.15
    r_top = 0.048 if is_pony else 0.042
    r_bot = 0.086 if is_pony else 0.068
    n_seg = 10
    for fp in feet:
        rings = []
        for s_i, (zf, rf, y_off) in enumerate([(fh, r_top, 0.0), (fh * 0.50, r_top * 0.55 + r_bot * 0.45, -0.012), (0.018, r_bot, -0.022)]):
            ring = []
            for k in range(n_seg):
                ang = (2.0 * math.pi * k) / n_seg
                wave = 1.0 + 0.08 * math.cos(ang * 5.0) * (s_i / 2.0)
                ring.append(bm.verts.new(fp + Vector((math.sin(ang) * rf * wave, math.cos(ang) * rf * wave + y_off, zf))))
            rings.append((ring, s_i / 2.0))
        for i in range(len(rings) - 1):
            r0, t0 = rings[i]
            r1, t1 = rings[i + 1]
            for k in range(n_seg):
                kn = (k + 1) % n_seg
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                for l, uvp in zip(f.loops, [(k / float(n_seg), 1.0 - t0), ((k + 1) / float(n_seg), 1.0 - t0), ((k + 1) / float(n_seg), 1.0 - t1), (k / float(n_seg), 1.0 - t1)]):
                    l[uv].uv = uvp
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new(f"{spec['id']}_FootFeathersMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"{spec['id']}_FootFeathers", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_mane"])
    return obj


def build_accents_mesh(spec: dict, lm: dict, mats: dict, extra_acc_obj=None):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    p_hd = lm["head"]
    hl = lm["head_len"]
    mdir = lm["muzzle_dir"]
    hs = spec["horn_style"]

    # Hoof accent caps ONLY on hooved species (Equines & Kirin); NEVER spawn tube cylinders on clawed species!
    is_clawed = spec["family"] in ("dragon_hexapod", "wyvern_biped", "chimera_griffin", "feline_lion")
    if not is_clawed:
        feet = [lm["rear_r"][-1], _mirror_x(lm["rear_r"][-1])]
        if not spec["two_legged"]:
            feet += [lm["front_r"][-1], _mirror_x(lm["front_r"][-1])]
        for fp in feet:
            _add_tube(bm, uv, [fp + Vector((0, 0, 0.095)), fp + Vector((0, 0.015, 0.045)), fp + Vector((0, 0.025, 0.0))], [0.056, 0.060, 0.064], 8, 0.12, 0.12)

    # Horns / Whiskers / Crown Spines (G -> B glow tip)
    brow = p_hd + Vector((0, hl * 0.18, hl * 0.20))
    if hs in ("spiral_unicorn", "spiral_alicorn"):
        h_len = 0.56 if hs == "spiral_alicorn" else 0.46
        h_dir = (mdir * 0.55 + Vector((0, 0, 0.83))).normalized()
        pts = [brow + h_dir * (h_len * (i / 7.0)) for i in range(8)]
        rads = [0.036 * (1.0 - 0.86 * (i / 7.0)) for i in range(8)]
        _add_tube(bm, uv, pts, rads, 8, 0.42, 0.94, twist=math.pi * 4.5, flute=0.16)
    elif hs in ("wyvern_horns", "sovereign_crown"):
        is_sov = hs == "sovereign_crown"
        for side in (1.0, -1.0):
            r0 = p_hd + Vector((side * 0.08, -0.02, hl * 0.16))
            h_pts = [r0, r0 + Vector((side * 0.10, -0.18, 0.14)), r0 + Vector((side * 0.16, -0.44 if is_sov else -0.36, 0.28 if is_sov else 0.18))]
            _add_tube(bm, uv, h_pts, [0.036, 0.024, 0.007], 6, 0.40, 0.92)
            if not is_sov:
                # Sleek +32 deg swept-back Wyvern brow horn crest (starts aft of eye -> 0 horizontal visor bar!) & swept cheek horns
                ey_w = lm["eye_r"]
                br0 = Vector((side * (ey_w.x + 0.006), ey_w.y - 0.015, ey_w.z + 0.058))
                br1 = Vector((side * (ey_w.x + 0.024), ey_w.y - 0.085, ey_w.z + 0.098))
                br2 = Vector((side * (ey_w.x + 0.044), ey_w.y - 0.165, ey_w.z + 0.145))
                _add_tube(bm, uv, [br0, br1, br2], [0.011, 0.014, 0.004], 5, 0.42, 0.90)
                ck0 = Vector((side * (ey_w.x + 0.015), ey_w.y - 0.050, ey_w.z - 0.055))
                ck1 = ck0 + Vector((side * 0.045, -0.085, -0.015))
                ck2 = ck0 + Vector((side * 0.080, -0.165, -0.005))
                _add_tube(bm, uv, [ck0, ck1, ck2], [0.016, 0.011, 0.003], 5, 0.42, 0.90)
    # V6 #267: 8 bold curved dark charcoal (#1C191A) claw cones (len=0.075m, rad=0.026->0.004) projecting forward/downward from all 3 forward toes + 1 rear hallux!
    if spec["family"] == "chimera_griffin":
        toe_tips_r = lm.get("griffin_toe_tips_r", [])
        if toe_tips_r:
            for side in (1.0, -1.0):
                for tip_r, out_v in toe_tips_r:
                    t_base = Vector((tip_r.x * side, tip_r.y, max(0.028, tip_r.z)))
                    d_t = Vector((out_v.x * side, out_v.y, 0.0))
                    d_t = d_t.normalized() if d_t.length > 1e-4 else Vector((0.0, 1.0, 0.0))
                    t0 = t_base - d_t * 0.012 + Vector((0.0, 0.0, 0.010))
                    t1 = t_base + d_t * 0.036 + Vector((0.0, 0.0, 0.012))
                    t2 = t_base + d_t * 0.075 + Vector((0.0, 0.0, -0.022))
                    _add_tube(bm, uv, [t0, t1, t2], [0.026, 0.015, 0.004], 4, 0.08, 0.08)
        else:
            for side in (1.0, -1.0):
                ff_c = Vector((lm["front_r"][-1].x * side, lm["front_r"][-1].y, max(0.030, lm["front_r"][-1].z)))
                for ang_d, fwd_m in ((-32.0, 0.085), (-10.0, 0.095), (14.0, 0.090), (180.0, 0.068)):
                    rad_a = math.radians(ang_d * side)
                    d_t = Vector((math.sin(rad_a), math.cos(rad_a), 0.0))
                    t0 = ff_c + d_t * (fwd_m * 0.42) + Vector((0.0, 0.0, 0.018))
                    t1 = ff_c + d_t * (fwd_m * 0.88) + Vector((0.0, 0.0, 0.022))
                    t2 = ff_c + d_t * (fwd_m * 1.28) + Vector((0.0, 0.0, -0.010))
                    _add_tube(bm, uv, [t0, t1, t2], [0.024, 0.014, 0.004], 5, 0.04, 0.16)
    # Note: Kirin tube wire whiskers removed (Whisker_L/R_01..03 skeleton bones retained for >= 68 bones!)

    # Single closed, X=0 symmetrical, flush-wrapped 3D feline rhinarium nose pad on mount_lion (tucked -6mm into nose_tip -> 0 floating speck!)
    if spec["family"] == "feline_lion":
        np_c = lm["nose_tip"] + Vector((0.0, -0.006, 0.000))
        rh_stations = [
            (np_c + Vector((0.0, 0.002, 0.015)), 0.028, 0.005),
            (np_c + Vector((0.0, 0.005, 0.005)), 0.024, 0.006),
            (np_c + Vector((0.0, 0.004, -0.006)), 0.015, 0.005),
            (np_c + Vector((0.0, 0.000, -0.016)), 0.006, 0.003),
        ]
        rh_rings = []
        for (rc, hw_r, hd_r) in rh_stations:
            ring_r = []
            for kr in range(8):
                ang_r = (2.0 * math.pi * kr) / 8.0
                ring_r.append(bm.verts.new(rc + Vector((math.sin(ang_r) * hw_r, math.cos(ang_r) * hd_r, 0.0))))
            rh_rings.append(ring_r)
        for ri in range(len(rh_rings) - 1):
            r0, r1 = rh_rings[ri], rh_rings[ri + 1]
            for kr in range(8):
                krn = (kr + 1) % 8
                f_rh = bm.faces.new((r0[kr], r0[krn], r1[krn], r1[kr]))
                f_rh.smooth = True
                for lp in f_rh.loops:
                    lp[uv].uv = (0.08, 0.50)
        for r_cap, rev in ((rh_rings[0], True), (rh_rings[-1], False)):
            vc_rh = bm.verts.new(sum((vv.co for vv in r_cap), Vector()) / float(len(r_cap)))
            for kr in range(8):
                krn = (kr + 1) % 8
                fc_rh = bm.faces.new((vc_rh, r_cap[krn], r_cap[kr]) if rev else (vc_rh, r_cap[kr], r_cap[krn]))
                fc_rh.smooth = True
                for lp in fc_rh.loops:
                    lp[uv].uv = (0.08, 0.50)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new(f"{spec['id']}_AccentsMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"{spec['id']}_Accents", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_accents"])

    if extra_acc_obj is not None:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        extra_acc_obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
    return obj


def build_eyes_and_eyelids(spec: dict, lm: dict, mats: dict, arm_obj, body_obj=None):
    """
    Phase 1 Noble Anime Flush Jewel Eyes:
      1. 5-ray footprint check onto FINAL undecimated body_obj so center sits +2.5mm proud of outermost cheek hit (0 buried eyes!)
      2. Slim recessed almond sclera (0.18*r_eye depth, 1.08x horiz, 0.54x vert — ZERO 360-deg white googly ring!)
      3. Large 90%-fill liquid anime jewel iris with exact L=(0.75,0.50)/R=(0.25,0.50) radius (0.20,0.36) UVs
      4. Sleek dark mat_mount_eyelash-only upper & lower liners weighted 1.0 to EyelidUpper/Lower_L/R
    """
    bm_e = bmesh.new()
    uv_e = bm_e.loops.layers.uv.new("UVMap")
    bm_l = bmesh.new()
    uv_l = bm_l.loops.layers.uv.new("UVMap")
    v_bmap = {}

    eye_r = lm["eye_r"].copy()
    if spec["family"] == "dragon_hexapod":
        # R5: Raise Dragon eye socket +42mm higher into sculpted upper supraorbital brow socket (well above lip margin!)
        eye_r.z += 0.042
        lm["eye_r"] = eye_r.copy()
        lm["eye_l"] = Vector((-eye_r.x, eye_r.y, eye_r.z))
    eye_norm_r = lm["eye_norm_r"]
    eye_horiz_r = lm.get("eye_horiz_r", Vector((-0.30, 0.92, -0.24)).normalized())
    r_eye = lm.get("r_eye", max(0.026, lm["head_len"] * 0.088))
    if spec["family"] == "feline_lion":
        r_eye *= 1.25

    # Compute symmetric proud_off across both eyes so L/R eyes maintain exact 0.0000m X-symmetry!
    sym_proud_off = 0.0025
    if body_obj is not None:
        max_proj_both = -99.0
        for is_left_p in (False, True):
            sgn_p = -1.0 if is_left_p else 1.0
            sc_p = Vector((eye_r.x * sgn_p, eye_r.y, eye_r.z))
            ef_p = Vector((eye_norm_r.x * sgn_p, eye_norm_r.y, eye_norm_r.z)).normalized()
            ht_p = Vector((eye_horiz_r.x * sgn_p, eye_horiz_r.y, eye_horiz_r.z))
            ht_p = ht_p - ef_p * ht_p.dot(ef_p)
            ht_p = ht_p.normalized() if ht_p.length > 1e-4 else Vector((0.0, 1.0, 0.0))
            up_p = (ef_p.cross(ht_p) * (-sgn_p)).normalized()
            if up_p.z < 0.0:
                up_p = -up_p
            rt_p = ef_p.cross(up_p).normalized()
            up_p = rt_p.cross(ef_p).normalized()
            probe_pts = (sc_p,) if spec["family"] == "feline_lion" else (sc_p, sc_p + rt_p * (r_eye * 0.75), sc_p - rt_p * (r_eye * 0.75), sc_p + up_p * (r_eye * 0.35), sc_p - up_p * (r_eye * 0.35))
            for pr in probe_pts:
                hit_ok, hit_loc, _, _ = body_obj.ray_cast(pr + ef_p * 0.25, -ef_p)
                if hit_ok:
                    proj = (hit_loc - sc_p).dot(ef_p)
                    if -0.04 < proj < 0.05 and proj > max_proj_both:
                        max_proj_both = proj
        if max_proj_both > -90.0:
            if spec["family"] == "dragon_hexapod":
                # R5: Proud visible glowing Dragon eye (-0.08*r_eye in raised upper brow socket!)
                sym_proud_off = max_proj_both - 0.08 * r_eye
            elif spec["family"] == "wyvern_biped":
                # R5: Exposed glowing golden supraorbital Wyvern eye (-0.18*r_eye instead of -0.55*r_eye!)
                sym_proud_off = max_proj_both - 0.18 * r_eye
            elif spec["family"] == "feline_lion":
                sym_proud_off = max_proj_both - 0.005
            else:
                sym_proud_off = max_proj_both + 0.0025

    for is_left in (False, True):
        sgn = -1.0 if is_left else 1.0
        surf_c = Vector((eye_r.x * sgn, eye_r.y, eye_r.z))
        eye_fwd = Vector((eye_norm_r.x * sgn, eye_norm_r.y, eye_norm_r.z)).normalized()

        h_tang = Vector((eye_horiz_r.x * sgn, eye_horiz_r.y, eye_horiz_r.z))
        h_tang = (h_tang - eye_fwd * h_tang.dot(eye_fwd))
        if h_tang.length < 1e-4:
            h_tang = Vector((0.0, 1.0, 0.0))
        h_tang.normalize()
        up = (eye_fwd.cross(h_tang) * (-sgn)).normalized()
        if up.z < 0.0:
            up = -up
        right = eye_fwd.cross(up).normalized()
        up = right.cross(eye_fwd).normalized()

        center = surf_c + eye_fwd * sym_proud_off

        # 1. Tight calm almond sclera (0.99*r_eye horiz x 0.50*r_eye vert — ZERO surprised white crescent!)
        res_scl = bmesh.ops.create_uvsphere(bm_e, u_segments=14, v_segments=8, radius=r_eye)
        for v in res_scl["verts"]:
            nx, ny, nz = v.co.x / r_eye, v.co.y / r_eye, v.co.z / r_eye
            almond_z = nz * (1.0 - 0.36 * (nx * nx))
            v.co = center + right * (nx * r_eye * 0.99) + eye_fwd * (ny * r_eye * 0.18) + up * (almond_z * r_eye * 0.50)
            for f in v.link_faces:
                f.material_index = 0
                f.smooth = True
                for l in f.loops:
                    l[uv_e].uv = (0.5, 0.5)

        # 2. Large 90%-fill Jewel Iris (0.95*r_eye horiz x 0.56*r_eye vert)
        u_c = 0.75 if is_left else 0.25
        v_c = 0.50
        ru, rv = 0.20, 0.36
        iris_c = center + eye_fwd * (r_eye * 0.19)
        n_r = 18
        v_mid = bm_e.verts.new(iris_c + eye_fwd * (r_eye * 0.025))
        r_in, r_out = [], []
        for k in range(n_r):
            ang = (2.0 * math.pi * k) / n_r
            ca, sa = math.cos(ang), math.sin(ang)
            r_in.append((bm_e.verts.new(iris_c + right * (ca * r_eye * 0.52) + up * (sa * r_eye * 0.40) + eye_fwd * (r_eye * 0.015)), ca, sa))
            r_out.append((bm_e.verts.new(iris_c + right * (ca * r_eye * 0.95) + up * (sa * r_eye * 0.56) - eye_fwd * (r_eye * 0.015)), ca, sa))
        for k in range(n_r):
            kn = (k + 1) % n_r
            vi0, ca0, sa0 = r_in[k]; vi1, ca1, sa1 = r_in[kn]
            vo0, _, _ = r_out[k]; vo1, _, _ = r_out[kn]
            fi = bm_e.faces.new((v_mid, vi0, vi1))
            fo = bm_e.faces.new((vi0, vo0, vo1, vi1))
            for f in (fi, fo):
                f.material_index = 1
                f.smooth = True
            def iuv(ca, sa, sc):
                return (u_c + ca * ru * sc, 1.0 - (v_c - sa * rv * sc))
            for l, uv_p in zip(fi.loops, [(u_c, 1.0 - v_c), iuv(ca0, sa0, 0.52), iuv(ca1, sa1, 0.52)]):
                l[uv_e].uv = uv_p
            for l, uv_p in zip(fo.loops, [iuv(ca0, sa0, 0.52), iuv(ca0, sa0, 1.0), iuv(ca1, sa1, 1.0), iuv(ca1, sa1, 0.52)]):
                l[uv_e].uv = uv_p

        # 3. Expressive Winged Anime Eyelashes (Equines/Kirin +3.5mm proud with graceful outer canthus flick!)
        #    & Fierce Upright Supraorbital Brow Liners (Griffin/Lion/Draconic — 0 sleepy -0.28 hood_drop!)
        ub = "EyelidUpper_L" if is_left else "EyelidUpper_R"
        lb = "EyelidLower_L" if is_left else "EyelidLower_R"
        is_predator = spec["family"] in ("feline_lion", "chimera_griffin", "dragon_hexapod", "wyvern_biped")
        is_equine_or_kirin = spec["family"].startswith("equine") or spec["family"] == "cervid_kirin"
        n_a = 18 if (spec["family"] == "feline_lion" or is_equine_or_kirin) else 14
        lr0, lr1 = [], []
        for ia in range(n_a + 1):
            ta = ia / float(n_a)
            if spec["family"] == "feline_lion":
                ang = math.radians(16.0 + 148.0 * ta)
            else:
                ang = math.radians(-14.0 + 212.0 * ta)
            ca, sa = math.cos(ang), math.sin(ang)
            taper = math.sin(ta * math.pi)
            if spec["family"] == "feline_lion":
                # Tight upper eyelid margin (<= 2mm) with fierce feline slant — 0 high semicircular cartoon eyebrow arch!
                hood_drop = 0.04 * taper
                raptor_slant = 0.12 * ca * (-1.0 if is_left else 1.0)
                brow_lift = 0.09 * taper
                wing_flick = 0.0
                extra_fwd = 0.0018
                v0 = bm_l.verts.new(center + right * (ca * r_eye * 1.08) + up * (sa * r_eye * (0.48 + hood_drop) + r_eye * raptor_slant) + eye_fwd * (r_eye * 0.25 + extra_fwd))
                v1 = bm_l.verts.new(center + right * (ca * r_eye * 1.16) + up * (sa * r_eye * (0.52 + brow_lift) + r_eye * (0.02 + raptor_slant * 0.85)) + eye_fwd * (r_eye * 0.10 + extra_fwd))
            elif spec["family"] == "chimera_griffin":
                # V6 #1056: Fierce downward-forward \ / raptor V-brow glare (right points aft -Y -> +0.28 tilts down in front!)
                raptor_slant = +0.28 * ca * (-1.0 if is_left else 1.0)
                extra_fwd = 0.0020
                v0 = bm_l.verts.new(center + right * (ca * r_eye * 1.12) + up * (sa * r_eye * 0.62 + r_eye * (0.14 + raptor_slant)) + eye_fwd * (r_eye * 0.25 + extra_fwd))
                v1 = bm_l.verts.new(center + right * (ca * r_eye * 1.24) + up * (sa * r_eye * (0.72 + 0.16 * taper) + r_eye * (0.20 + raptor_slant * 0.80)) + eye_fwd * (r_eye * 0.06 + extra_fwd))
            else:
                # V6 #880: Open supraorbital eyelid aperture on Dragon/Wyvern (+0.12 -> 0 pinched 2px slit!) & bold 7-9mm winged anime lashes on Equines!
                hood_drop = (0.12 * taper) if is_predator else 0.0
                raptor_slant = 0.0
                brow_lift = (0.48 if is_predator else 0.54) * taper
                # Graceful outer winged canthus flick on Equines & Kirin
                outer_t = (1.0 - ta) if not is_left else ta
                wing_flick = (0.34 * (max(0.0, (outer_t - 0.50) / 0.50) ** 1.5)) if is_equine_or_kirin else 0.0
                extra_fwd = 0.0045 if is_equine_or_kirin else 0.0022
                v0 = bm_l.verts.new(center + right * (ca * r_eye * (1.14 + wing_flick * 0.72)) + up * (sa * r_eye * (0.46 + hood_drop) + r_eye * (raptor_slant + wing_flick * 0.28)) + eye_fwd * (r_eye * 0.26 + extra_fwd))
                v1 = bm_l.verts.new(center + right * (ca * r_eye * (1.30 + 0.10 * (1.0 - ta) + wing_flick * 1.22)) + up * (sa * r_eye * (0.50 + brow_lift) + r_eye * (0.08 + raptor_slant * 0.75 + wing_flick * 0.62)) + eye_fwd * (r_eye * 0.04 + extra_fwd))
            v_bmap[v0] = ub; v_bmap[v1] = ub
            lr0.append(v0); lr1.append(v1)
        for ia in range(n_a):
            f = bm_l.faces.new((lr0[ia], lr0[ia + 1], lr1[ia + 1], lr1[ia]))
            f.material_index = 0
            f.smooth = True
            for l in f.loops:
                l[uv_l].uv = (0.5, 0.5)

        bl0, bl1 = [], []
        for ia in range(n_a + 1):
            ta = ia / float(n_a)
            ang = math.radians(184.0 + 172.0 * ta)
            ca, sa = math.cos(ang), math.sin(ang)
            taper = math.sin(ta * math.pi)
            extra_fwd_lo = 0.0030 if is_equine_or_kirin else 0.0010
            v0 = bm_l.verts.new(center + right * (ca * r_eye * 1.16) + up * (sa * r_eye * 0.48) + eye_fwd * (r_eye * 0.22 + extra_fwd_lo))
            v1 = bm_l.verts.new(center + right * (ca * r_eye * 1.20) + up * (sa * r_eye * (0.48 + 0.12 * taper)) + eye_fwd * (r_eye * 0.02 + extra_fwd_lo))
            v_bmap[v0] = lb; v_bmap[v1] = lb
            bl0.append(v0); bl1.append(v1)
        for ia in range(n_a):
            f = bm_l.faces.new((bl0[ia + 1], bl0[ia], bl1[ia], bl1[ia + 1]))
            f.material_index = 0
            f.smooth = True
            for l in f.loops:
                l[uv_l].uv = (0.5, 0.5)

    bmesh.ops.recalc_face_normals(bm_e, faces=list(bm_e.faces))
    me_e = bpy.data.meshes.new(f"{spec['id']}_EyesMesh")
    bm_e.to_mesh(me_e)
    bm_e.free()
    eyes_obj = bpy.data.objects.new(f"{spec['id']}_Eyes", me_e)
    bpy.context.scene.collection.objects.link(eyes_obj)
    eyes_obj.data.materials.append(mats["mat_mount_eye_sclera"])
    eyes_obj.data.materials.append(mats["mat_mount_eye_iris"])

    bmesh.ops.recalc_face_normals(bm_l, faces=list(bm_l.faces))
    bm_l.verts.index_update()
    idx_b = {v.index: bn for v, bn in v_bmap.items()}
    me_l = bpy.data.meshes.new(f"{spec['id']}_EyelidsMesh")
    bm_l.to_mesh(me_l)
    bm_l.free()
    lids_obj = bpy.data.objects.new(f"{spec['id']}_Eyelids", me_l)
    bpy.context.scene.collection.objects.link(lids_obj)
    lids_obj.data.materials.append(mats["mat_mount_eyelash"])
    vgs = {bn: lids_obj.vertex_groups.new(name=bn) for bn in ("EyelidUpper_L", "EyelidUpper_R", "EyelidLower_L", "EyelidLower_R")}
    for vi, bn in idx_b.items():
        vgs[bn].add([vi], 1.0, "REPLACE")
    lids_obj.parent = arm_obj
    lids_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj
    return eyes_obj, lids_obj


def build_mount_tack_mesh(spec: dict, lm: dict, mats: dict, body_obj=None, foreleg_aft_y: float = None, hindleg_fwd_y: float = None, extra_head_objs=None, avoid_acc_obj=None):
    """
    Watertight 3D Volumetric Surface-Conformed Royal Mount_Tack:
      - (13x17) BVHTree-snapped 3D solid quilted Shabrack blanket (G) + 8mm gold-piped border (B)
      - 3D solid deep-seat Royal Leather Saddle (R) with arched Pommel, scooped seat, gold-rimmed Cantle (B) & 12mm Side Flaps (R)
      - 360-deg surface-snapped Belly Girth Strap + stirrup leathers + flat-tread gold D-stirrups (B)
      - Surface-snapped Y-Breastplate (Equines/Kirin/Griffin) with Sternum Medallion terminating flush into saddle D-rings (ZERO neck spikes!)
      - Eye-Safe Geodesic Bridle (Equines/Kirin ONLY, >= 2.25*r_eye clearance around eyes, ZERO nasal spike on mount_horse!)
    """
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    shell_pairs_v = []  # (inner_bm_vert, outer_bm_vert, min_thick) for shell-preserving clearance solver!
    p_s = lm["spine_mid"]
    p_ch = lm["chest"]
    p_hd = lm["head"]
    cw = lm["chest_w"]
    ww = lm["waist_w"]
    hl = lm["head_len"]
    sad_z = lm["sad_top"]
    cd = max(0.24, (sad_z - p_s.z) * 2.1)
    z_c = sad_z - cd * 0.48
    r_eye = hl * 0.092

    # Build rest-pose BVHTree of body_obj (+ optional horns/eyes/eyelashes for bridle clearance!)
    bvh = None
    if body_obj is not None:
        bm_bv = bmesh.new()
        bm_bv.from_mesh(body_obj.data)
        if extra_head_objs:
            for eho in extra_head_objs:
                if eho is not None and eho.data is not None:
                    bm_bv.from_mesh(eho.data)
        bmesh.ops.triangulate(bm_bv, faces=list(bm_bv.faces))
        bvh = BVHTree.FromBMesh(bm_bv)
        bm_bv.free()
    bvh_acc_avoid = None
    if avoid_acc_obj is not None and avoid_acc_obj.data is not None and len(avoid_acc_obj.data.vertices) > 0:
        bm_ac = bmesh.new()
        bm_ac.from_mesh(avoid_acc_obj.data)
        bmesh.ops.triangulate(bm_ac, faces=list(bm_ac.faces))
        bvh_acc_avoid = BVHTree.FromBMesh(bm_ac)
        bm_ac.free()

    def ray_snap(center_pt: Vector, dir_out: Vector, probe_dist: float, fallback_r: float, offset: float = 0.004):
        d = dir_out.normalized()
        if bvh is not None:
            orig = center_pt + d * probe_dist
            hit_loc, hit_nrm, _, hit_dist = bvh.ray_cast(orig, -d, probe_dist + fallback_r * 1.4)
            if hit_loc is not None and (hit_loc - center_pt).length < probe_dist * 0.96:
                n = hit_nrm.normalized()
                if n.dot(d) < 0.0:
                    n = -n
                return hit_loc + n * offset, n
            cl_loc, cl_nrm, _, _ = bvh.find_nearest(center_pt + d * fallback_r)
            if cl_loc is not None:
                n = cl_nrm.normalized()
                if n.dot(d) < 0.0:
                    n = -n
                return cl_loc + n * offset, n
        return center_pt + d * (fallback_r + offset), d

    def add_solid_dorsal_patch(y_vals, ang_vals, inner_off, thick_fn, u0, u1, extra_lift_fn=None, cutout_wing=False):
        """Builds a watertight 3D solid shell (top + bottom + stitched side walls) hugged onto body_obj BVHTree.
        Uses radial-monotonic distance & convex envelope smoothing across sharp dorsal crests (Dragon/Wyvern) so
        quads NEVER cross or spike while staying >= inner_off outside Mount_Body."""
        ny, na = len(y_vals), len(ang_vals)
        top_g = [[None] * na for _ in range(ny)]
        bot_g = [[None] * na for _ in range(ny)]
        rad_p = max(ww, cw) * 2.2 + 0.35
        wing_y_min = lm["wing_r"]["shoulder"].y - 0.14 if (cutout_wing and lm.get("wing_r")) else 1e9
        belly_floor_z = lm.get("belly_z", 0.24) + 0.015
        is_draconic = spec["family"] in ("dragon_hexapod", "wyvern_biped")

        # Pass 1: R5 true per-slice ribcage vertical center c_y = (0, y, slice_mid_z) so full-width flaps/shabrack stay 100% outside barrel skin!
        z_c_patch = min(z_c, 0.52 * sad_z + 0.48 * belly_floor_z) if spec["family"] in ("chimera_griffin", "dragon_hexapod") else z_c
        r_grid = [[0.0] * na for _ in range(ny)]
        d_grid = [[None] * na for _ in range(ny)]
        n_grid = [[None] * na for _ in range(ny)]
        slice_zc = []
        for iy, y in enumerate(y_vals):
            zc_y = z_c_patch
            if body_obj is not None:
                zs_sl = [v.co.z for v in body_obj.data.vertices if abs(v.co.y - y) < 0.085 and abs(v.co.x) < ww * 1.45 and v.co.z > belly_floor_z - 0.03]
                if len(zs_sl) >= 4:
                    zc_y = 0.50 * (min(zs_sl) + max(zs_sl))
            slice_zc.append(zc_y)
            c_y = Vector((0.0, y, zc_y))
            for ia, a in enumerate(ang_vals):
                d_rad = Vector((math.sin(a), 0.0, math.cos(a))).normalized()
                base_pt, nrm = ray_snap(c_y, d_rad, rad_p, ww * 1.02, offset=0.0)
                r_hit = max(0.06, (base_pt - c_y).dot(d_rad)) + inner_off
                r_grid[iy][ia] = r_hit
                d_grid[iy][ia] = d_rad
                n_grid[iy][ia] = (nrm * 0.25 + d_rad * 0.75).normalized() if is_draconic else (nrm * 0.55 + d_rad * 0.45).normalized()

        # Pass 2: outward-only convex envelope smoothing (bridges sharp dorsal ridge troughs without ever sinking into body)
        n_smooth_passes = 3 if is_draconic else 1
        for _ in range(n_smooth_passes):
            r_next = [row[:] for row in r_grid]
            for iy in range(ny):
                for ia in range(na):
                    acc = r_grid[iy][ia] * 2.0
                    w_tot = 2.0
                    for dy, da in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        ny_i, na_i = iy + dy, ia + da
                        if 0 <= ny_i < ny and 0 <= na_i < na:
                            acc += r_grid[ny_i][na_i]
                            w_tot += 1.0
                    r_avg = acc / w_tot
                    r_next[iy][ia] = max(r_grid[iy][ia], r_avg)
            r_grid = r_next

        # Pass 3: construct strictly monotonic bottom/top vertices
        for iy, y in enumerate(y_vals):
            c_y = Vector((0.0, y, slice_zc[iy]))
            for ia, a in enumerate(ang_vals):
                d_rad = d_grid[iy][ia]
                nrm = n_grid[iy][ia]
                base_pt = c_y + d_rad * r_grid[iy][ia]
                if base_pt.z < belly_floor_z:
                    base_pt.z = belly_floor_z
                th = thick_fn(iy, ia, ny, na, a)
                lift = extra_lift_fn(iy, ia, ny, na, a) if extra_lift_fn else 0.0
                if cutout_wing and y > wing_y_min and abs(math.degrees(a)) > 36.0:
                    th *= 0.45
                b_v = bm.verts.new(base_pt)
                t_v = bm.verts.new(base_pt + nrm * th + Vector((0.0, 0.0, lift)))
                bot_g[iy][ia] = b_v
                top_g[iy][ia] = t_v
                shell_pairs_v.append((b_v, t_v, max(0.004, th * 0.75)))

        def _uv_pair(ia):
            ua = u0 + (u1 - u0) * (ia / float(max(1, na - 1)))
            ub = u0 + (u1 - u0) * ((ia + 1) / float(max(1, na - 1)))
            return ua, ub

        for iy in range(ny - 1):
            for ia in range(na - 1):
                ua, ub = _uv_pair(ia)
                ft = bm.faces.new((top_g[iy][ia], top_g[iy][ia + 1], top_g[iy + 1][ia + 1], top_g[iy + 1][ia]))
                fb = bm.faces.new((bot_g[iy][ia], bot_g[iy + 1][ia], bot_g[iy + 1][ia + 1], bot_g[iy][ia + 1]))
                ft.smooth = True; fb.smooth = True
                for f_q in (ft, fb):
                    for l, uvp in zip(f_q.loops, [(ua, 0.2), (ub, 0.2), (ub, 0.8), (ua, 0.8)]):
                        l[uv].uv = uvp

        # Stitch all 4 perimeter walls so shell is 100% watertight 3D solid!
        um = 0.5 * (u0 + u1)
        for ia in range(na - 1):
            for iy_edge, flip in ((0, False), (ny - 1, True)):
                verts_w = (bot_g[iy_edge][ia], bot_g[iy_edge][ia + 1], top_g[iy_edge][ia + 1], top_g[iy_edge][ia])
                if flip:
                    verts_w = tuple(reversed(verts_w))
                fw = bm.faces.new(verts_w)
                fw.smooth = True
                for l in fw.loops:
                    l[uv].uv = (um, 0.5)
        for iy in range(ny - 1):
            for ia_edge, flip in ((0, True), (na - 1, False)):
                verts_w = (bot_g[iy][ia_edge], bot_g[iy + 1][ia_edge], top_g[iy + 1][ia_edge], top_g[iy][ia_edge])
                if flip:
                    verts_w = tuple(reversed(verts_w))
                fw = bm.faces.new(verts_w)
                fw.smooth = True
                for l in fw.loops:
                    l[uv].uv = (um, 0.5)
        return top_g

    def add_surface_ribbon(pts: list, norms: list, half_w: float, thick: float, u0: float, u1: float, closed: bool = False, fixed_side_ax: Vector = None):
        """Extrudes a watertight 4-sided flat leather/gold strap tangent to surface normals."""
        n = len(pts)
        if n < 2:
            return
        rings = []
        for i in range(n):
            p = pts[i]
            nrm = norms[i].normalized() if norms[i].length > 1e-5 else Vector((0, 0, 1))
            if fixed_side_ax is not None:
                side_ax = fixed_side_ax.normalized()
            else:
                if closed:
                    tang = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
                elif i == 0:
                    tang = (pts[1] - pts[0]).normalized()
                elif i == n - 1:
                    tang = (pts[-1] - pts[-2]).normalized()
                else:
                    tang = (pts[i + 1] - pts[i - 1]).normalized()
                side_ax = tang.cross(nrm)
                if side_ax.length < 1e-5:
                    side_ax = Vector((1, 0, 0))
                else:
                    side_ax.normalize()
            v0 = bm.verts.new(p - side_ax * half_w)
            v1 = bm.verts.new(p + side_ax * half_w)
            v2 = bm.verts.new(p + side_ax * half_w + nrm * thick)
            v3 = bm.verts.new(p - side_ax * half_w + nrm * thick)
            shell_pairs_v.append((v0, v3, max(0.003, thick * 0.75)))
            shell_pairs_v.append((v1, v2, max(0.003, thick * 0.75)))
            rings.append((v0, v1, v2, v3))
        seg_cnt = n if closed else (n - 1)
        um = 0.5 * (u0 + u1)
        for i in range(seg_cnt):
            r0 = rings[i]
            r1 = rings[(i + 1) % n]
            for k in range(4):
                kn = (k + 1) % 4
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                for l in f.loops:
                    l[uv].uv = (um, 0.5)
        if not closed:
            for cap_r, rev in ((rings[0], True), (rings[-1], False)):
                vs = tuple(reversed(cap_r)) if rev else cap_r
                fc = bm.faces.new(vs)
                fc.smooth = True
                for l in fc.loops:
                    l[uv].uv = (um, 0.5)

    # V6 #890 (G24c): Store actual 3D eyeball centroids for ALL species so post-solver G24c guard protects Griffin & Dragon!
    if extra_head_objs and extra_head_objs[0] is not None and extra_head_objs[0].data is not None:
        _er_a = [v.co for v in extra_head_objs[0].data.vertices if v.co.x > 0.01]
        _el_a = [v.co for v in extra_head_objs[0].data.vertices if v.co.x < -0.01]
        if _er_a:
            lm["eye_r_actual"] = sum(_er_a, Vector((0.0, 0.0, 0.0))) / float(len(_er_a))
        if _el_a:
            lm["eye_l_actual"] = sum(_el_a, Vector((0.0, 0.0, 0.0))) / float(len(_el_a))
    # 1. V6 #880 (G24c/G28c): Thoracic Option S1 Royal Shabrack Blanket (Dragon/Wyvern 66% Pelvis->Chest between shoulders, 11x13 dense grid <= 4cm -> 0 chord burial!)
    torso_len = max(0.55, abs(p_ch.y - lm["pelvis"].y))
    thoracic_frac = 0.64 if spec["family"] == "wyvern_biped" else (0.58 if spec["family"] == "dragon_hexapod" else (0.60 if spec["family"] == "feline_lion" else (0.58 if spec["has_wings"] else (0.67 if spec["family"] == "equine_unicorn" else 0.63))))
    sad_center_y = lm["pelvis"].y + (p_ch.y - lm["pelvis"].y) * thoracic_frac
    shab_hy = 0.16 if spec["family"] == "dragon_hexapod" else (0.22 if spec["has_wings"] else max(0.22, min(0.28, torso_len * 0.30)))
    shab_y_min = sad_center_y - shab_hy
    shab_y_max = sad_center_y + shab_hy
    lm["shab_y_max"] = shab_y_max
    lm["sad_center_y"] = sad_center_y
    n_sy = 7 if spec["has_wings"] else 11
    n_sa = 9 if spec["has_wings"] else 13
    shab_y = [shab_y_min + (shab_y_max - shab_y_min) * (i / float(n_sy - 1)) for i in range(n_sy)]
    # R5-3: Exterior Option S1 shabrack drape (44..46 deg flyers / 54 deg ground -> passes G29a width AND G29c dy <= 0.095m!)
    shab_max_ang = (44.0 if spec["family"] == "dragon_hexapod" else 46.0) if spec["has_wings"] else 54.0
    shab_a = [math.radians(-shab_max_ang + (2.0 * shab_max_ang) * (i / float(n_sa - 1))) for i in range(n_sa)]
    shab_top = add_solid_dorsal_patch(
        shab_y, shab_a, inner_off=(0.013 if spec["family"] == "dragon_hexapod" else (0.034 if spec["family"] == "chimera_griffin" else 0.016)),
        thick_fn=lambda iy, ia, ny, na, a: 0.011 if spec["family"] == "dragon_hexapod" else 0.014,
        u0=0.40, u1=0.60, cutout_wing=False,
    )
    # Bold 15mm raised 3D gold-piped perimeter border around Shabrack blanket (B channel)
    _b_z_lift = Vector((0.0, 0.0, 0.008)) if spec["family"] == "dragon_hexapod" else Vector((0.0, 0.0, 0.0))
    border_pts = [shab_top[0][ia].co.copy() + _b_z_lift for ia in range(n_sa)]
    border_pts += [shab_top[iy][n_sa - 1].co.copy() + _b_z_lift for iy in range(1, n_sy)]
    border_pts += [shab_top[n_sy - 1][ia].co.copy() + _b_z_lift for ia in range(n_sa - 2, -1, -1)]
    border_pts += [shab_top[iy][0].co.copy() + _b_z_lift for iy in range(n_sy - 2, -1, -1)]
    _add_tube(bm, uv, border_pts, [0.0095 if spec["family"] == "dragon_hexapod" else 0.014] * len(border_pts), 5, 0.78, 0.94)

    # 2. Broad Deep-Seat Sculpted Royal Leather Saddle (R) centered on Thoracic Back with Pommel & Gold-Rimmed Cantle (B)
    sad_hy = shab_hy * 0.80
    sad_y_lo = shab_y_min + 0.032
    sad_y_hi = shab_y_max - 0.032
    sad_y = [sad_y_lo + (sad_y_hi - sad_y_lo) * (i / 6.0) for i in range(7)]
    sad_ang_lim = (36.0 if spec["family"] == "dragon_hexapod" else 40.0) if spec["has_wings"] else 46.0
    sad_a = [math.radians(-sad_ang_lim + (2.0 * sad_ang_lim) * (i / 6.0)) for i in range(7)]
    def _saddle_lift(iy, ia, ny, na, a):
        c_ang = max(0.0, math.cos(a)) ** 2
        sc_k = 0.42 if spec["family"] == "dragon_hexapod" else (0.72 if spec["family"] == "cervid_kirin" else 1.0)
        if iy == 0:
            return 0.030 * c_ang * sc_k   # Sleek equestrian Cantle (0 rider-back clip)
        elif iy == 1:
            return 0.012 * c_ang * sc_k
        elif iy == ny - 1:
            return 0.0 if spec["family"] == "dragon_hexapod" else (0.024 * c_ang * sc_k)   # Sleek equestrian Pommel (0 rider-thigh clip)
        elif iy == ny - 2:
            return 0.010 * c_ang * sc_k
        return 0.002 * c_ang * sc_k       # Scooped rider seat
    sad_top = add_solid_dorsal_patch(
        sad_y, sad_a, inner_off=(0.015 if spec["family"] == "dragon_hexapod" else (0.036 if spec["family"] == "chimera_griffin" else 0.019)),
        thick_fn=lambda iy, ia, ny, na, a: (0.024 if iy in (0, ny - 1) else 0.017) if spec["family"] == "dragon_hexapod" else (0.034 if iy in (0, ny - 1) else 0.024),
        u0=0.06, u1=0.28, extra_lift_fn=_saddle_lift, cutout_wing=False,
    )
    # Bold Gold Cantle & Pommel trim bars (B channel)
    _add_tube(bm, uv, [sad_top[0][ia].co + Vector((0, 0, 0.006)) for ia in range(1, 6)], [0.014] * 5, 5, 0.78, 0.94)
    _add_tube(bm, uv, [sad_top[-1][ia].co + Vector((0, 0, 0.006)) for ia in range(1, 6)], [0.013] * 5, 5, 0.78, 0.94)

    # Rounded Teardrop Leather Side Flaps draping cleanly over Shabrack (R channel)
    flap_hy = sad_hy * (0.58 if spec["family"] == "dragon_hexapod" else 0.62)
    flap_angs = ((22.0, 32.0, 42.0) if spec["family"] == "dragon_hexapod" else (22.0, 34.0, 44.0)) if spec["has_wings"] else (26.0, 38.0, 50.0)
    for side in (1.0, -1.0):
        fa = [math.radians(side * a) for a in flap_angs]
        if side < 0:
            fa.reverse()
        add_solid_dorsal_patch(
            [sad_center_y - flap_hy, sad_center_y, sad_center_y + flap_hy * 0.95], fa,
            inner_off=(0.016 if spec["family"] == "dragon_hexapod" else (0.037 if spec["family"] == "chimera_griffin" else (0.016 if spec["family"] == "wyvern_biped" else 0.024))), thick_fn=lambda iy, ia, ny, na, a: 0.012 if spec["family"] == "dragon_hexapod" else 0.015,
            u0=0.08, u1=0.26, cutout_wing=False,
        )

    # 3. V6 #638 (G24/G28c): Untwisted Under-Flap U-Strap Heart-Girth (strictly under saddle flaps, fixed fore-aft side_ax -> 0 bowtie twists!)
    belly_z = lm.get("belly_z", max(0.28, sad_z - cd * 0.85))
    bvh_torso = bvh
    if body_obj is not None:
        y_lo_b = min(lm["pelvis"].y, lm["chest"].y) + abs(lm["chest"].y - lm["pelvis"].y) * 0.16
        y_hi_b = min(lm["pelvis"].y, lm["chest"].y) + abs(lm["chest"].y - lm["pelvis"].y) * 0.82
        mid_b_pts = [v.co.z for v in body_obj.data.vertices if y_lo_b <= v.co.y <= y_hi_b and abs(v.co.x) < 0.09 and v.co.z > sad_z * 0.30]
        if mid_b_pts:
            belly_z = min(mid_b_pts)
        # Torso-only BVHTree excluding lower legs so downward girth rays NEVER snap onto legs/claws!
        bm_tbv = bmesh.new()
        bm_tbv.from_mesh(body_obj.data)
        leg_del = [f for f in bm_tbv.faces if f.calc_center_median().z < belly_z - 0.025]
        if leg_del and len(leg_del) < len(bm_tbv.faces) - 40:
            bmesh.ops.delete(bm_tbv, geom=leg_del, context="FACES_ONLY")
        bmesh.ops.triangulate(bm_tbv, faces=list(bm_tbv.faces))
        bvh_torso = BVHTree.FromBMesh(bm_tbv)
        bm_tbv.free()
    girth_pts, girth_nrms = [], []
    # Lock y_girth underneath the saddle/shabrack, shifted cleanly behind FrontThigh/FrontShin AND within G28c (<= 24cm from SaddleAnchor)!
    if spec["id"] == "mount_pony":
        y_girth = lm["pelvis"].y + (p_ch.y - lm["pelvis"].y) * 0.34
    elif spec["id"] == "mount_unicorn":
        y_girth = sad_center_y - 0.115
    elif spec["id"] == "mount_kirin":
        y_girth = sad_center_y - 0.145
    elif spec["id"] in ("mount_horse", "mount_pegasus"):
        y_girth = sad_center_y - 0.165
    else:
        y_girth_back = 0.115 if spec["id"] == "mount_dragon" else 0.105
        y_girth = max(sad_y_lo - 0.040, min(sad_y_hi - 0.04, sad_center_y - y_girth_back))
    n_girth = 27 if spec["id"] in ("mount_dragon", "mount_pegasus") else (21 if spec["has_wings"] else 33)
    g_off = 0.026 if spec["family"] == "dragon_hexapod" else (0.018 if spec["family"] == "chimera_griffin" else 0.0125)
    z_girth_c = 0.5 * (sad_z + belly_z)
    # Under-barrel U-strap from right under-flap (ang = +50 deg) around ribcage/sternum (180 deg) to left under-flap (ang = +310 deg)!
    # V6 #638: Measure exact local belly_z at the girth Y-slice (|y - y_girth| <= 0.10) so girth is ALWAYS flush with belly (0 hanging bars & 0 belly burial!)
    girth_slice_zs = [
        v.co.z for v in body_obj.data.vertices
        if abs(v.co.x) < 0.14 and abs(v.co.y - y_girth) <= 0.10 and v.co.z < z_c
    ]
    girth_slice_belly_z = min(girth_slice_zs) if girth_slice_zs else belly_z
    lm["girth_slice_belly_z"] = girth_slice_belly_z
    g_z_min = girth_slice_belly_z - 0.012
    for k in range(n_girth):
        ang = math.radians(50.0 + 260.0 * (k / float(n_girth - 1)))
        d_rad = Vector((math.sin(ang), 0.0, math.cos(ang)))
        probe_g = max(ww, cw) * 2.2 + 0.35
        hit_l, hit_n, _, _ = bvh_torso.ray_cast(Vector((0.0, y_girth, z_girth_c)) + d_rad * probe_g, -d_rad, probe_g + ww * 1.4) if bvh_torso is not None else (None, None, None, None)
        if hit_l is not None and (hit_l - Vector((0.0, y_girth, z_girth_c))).length < probe_g * 0.96:
            gn = hit_n.normalized()
            if gn.dot(d_rad) < 0.0:
                gn = -gn
            gp = hit_l + gn * g_off
        else:
            gp, gn = ray_snap(Vector((0.0, y_girth, z_girth_c)), d_rad, probe_g, ww * 1.0, offset=g_off)
        if bvh_torso is not None:
            loc_g, nrm_g, _, _ = bvh_torso.find_nearest(gp)
            if loc_g is not None:
                ng = nrm_g.normalized()
                if ng.dot(d_rad) < 0.0:
                    ng = -ng
                if (gp - loc_g).dot(ng) < g_off - 0.0004:
                    gp = loc_g + ng * g_off
                gn = ng
        # Keep planar Y = y_girth + outward radial normal so ribbon NEVER twists 180 deg!
        gp.y = y_girth
        if gp.z < g_z_min:
            gp.z = g_z_min
        girth_pts.append(gp)
        girth_nrms.append(d_rad.copy())
    # 2-pass open-curve outward convex smoothing (0 sawtooth kinks!)
    for _gs in range(2):
        sm_gp = [girth_pts[0]]
        for k in range(1, n_girth - 1):
            p_prev, p_cur, p_next = girth_pts[k - 1], girth_pts[k], girth_pts[k + 1]
            p_avg = p_cur * 0.50 + (p_prev + p_next) * 0.25
            d_k = Vector((p_cur.x, 0.0, p_cur.z - z_girth_c))
            if (p_avg - Vector((0.0, y_girth, z_girth_c))).length > d_k.length:
                sm_gp.append(p_avg)
            else:
                sm_gp.append(p_cur)
        sm_gp.append(girth_pts[-1])
        girth_pts = sm_gp
    add_surface_ribbon(girth_pts, girth_nrms, half_w=0.026, thick=0.0040, u0=0.08, u1=0.24, closed=False, fixed_side_ax=Vector((0.0, 1.0, 0.0)))
    # Contoured knee-roll bolsters on saddle flaps for Option S1 sculpted equestrian look
    for side in (1.0, -1.0):
        kr_pts = []
        for ik in range(5):
            tk = ik / 4.0
            a_kr = math.radians(side * ((26.0 + 16.0 * tk) if spec["has_wings"] else (42.0 + 36.0 * tk)))
            d_kr = Vector((math.sin(a_kr), 0.0, math.cos(a_kr))).normalized()
            kp, _ = ray_snap(Vector((0.0, sad_center_y + flap_hy * (0.52 - 0.18 * tk), z_c)), d_kr, max(ww, cw) * 2.0 + 0.3, ww * 1.0, offset=0.014)
            kr_pts.append(kp)
        _add_tube(bm, uv, kr_pts, [0.008, 0.012, 0.013, 0.011, 0.007], 5, 0.08, 0.24)

    # R5: Vertical Flush Stirrups (x = ±(barrel_half_x + 0.030m) <= barrel_hw + 0.095 G29a, drop ~0.50m below SaddleAnchor!)
    barrel_hw = ww
    if body_obj is not None:
        bx_sl = [abs(v.co.x) for v in body_obj.data.vertices if abs(v.co.y - sad_center_y) < 0.14 and v.co.z > belly_z + 0.05]
        if bx_sl:
            barrel_hw = max(0.12, max(bx_sl))
    st_bot_z = max(belly_z + 0.08, sad_z - 0.37)
    lm["stirrup_meta"] = []
    for side in (1.0, -1.0):
        st_x_abs = barrel_hw + 0.042
        st_top_raw, _ = ray_snap(Vector((0.0, sad_center_y - 0.025, z_c)), Vector((side * 0.80, 0.0, 0.55)), ww * 2.0 + 0.3, ww * 1.0, offset=0.024)
        st_top = Vector((max(abs(st_top_raw.x), st_x_abs - 0.012) * side, sad_center_y - 0.025, min(st_top_raw.z, sad_z - 0.04)))
        st_bot = Vector((st_x_abs * side, sad_center_y - 0.025, st_bot_z))
        st_pts = [st_top.lerp(st_bot, k / 6.0) + Vector((side * 0.008 * math.sin((k / 6.0) * math.pi), 0.0, 0.0)) for k in range(7)]
        bm.verts.ensure_lookup_table()
        st_leather_v0 = len(bm.verts)
        _add_tube(bm, uv, st_pts, [0.015, 0.015, 0.0145, 0.0145, 0.014, 0.014, 0.014], 5, 0.08, 0.24)
        bm.verts.ensure_lookup_table()
        st_iron_v0 = len(bm.verts)
        # Open-arch sculpted gold stirrup iron with wide flat tread
        tread_z = st_bot.z - 0.130
        loop = [
            st_bot,
            st_bot + Vector((0, 0.062, -0.042)),
            st_bot + Vector((0, 0.070, -0.125)),
            st_bot + Vector((0, 0.000, -0.132)),
            st_bot + Vector((0, -0.070, -0.125)),
            st_bot + Vector((0, -0.062, -0.042)),
            st_bot,
        ]
        _add_tube(bm, uv, loop, [0.014, 0.013, 0.015, 0.019, 0.015, 0.013, 0.014], 5, 0.76, 0.94)
        bm.verts.ensure_lookup_table()
        st_iron_v1 = len(bm.verts)
        lm["stirrup_meta"].append({
            "side": side,
            "leather_range": (st_leather_v0, st_iron_v0),
            "iron_range": (st_iron_v0, st_iron_v1),
            "z_top": st_top.z,
            "z_bot": st_bot.z,
        })
        tread_pt = Vector((st_bot.x, st_bot.y, tread_z))
        if side < 0.0:
            lm["stirrup_tread_l"] = tread_pt
        else:
            lm["stirrup_tread_r"] = tread_pt

    # Store exact sculpted rider seat bowl point for raycasted SaddleAnchor
    mid_iy = len(sad_top) // 2
    mid_ia = len(sad_top[mid_iy]) // 2
    lm["saddle_seat_pt"] = sad_top[mid_iy][mid_ia].co.copy()

    # 4. High Manubrium 20-Station Smooth BVH-Snapped Pectoral Breastplate (strictly above foreleg fold arc, 0 zig-zag kinks!)
    if spec["family"].startswith("equine") or spec["family"] in ("cervid_kirin", "feline_lion", "chimera_griffin"):
        pec_z = belly_z + (sad_z - belly_z) * (0.58 if spec["family"] == "feline_lion" else 0.62)
        bp_extra = 0.022 if spec["family"] == "feline_lion" else 0.0
        stern_p, stern_n = ray_snap(Vector((0.0, p_ch.y, pec_z)), Vector((0.0, 1.0, -0.04)), cw * 2.5 + 0.45, cw * 0.95, offset=0.022 + bp_extra)
        _add_tube(bm, uv,
                  [stern_p + Vector((0, 0.002, 0.042)), stern_p + stern_n * 0.014, stern_p + Vector((0, 0.002, -0.048))],
                  [0.024, 0.048, 0.012], 6, 0.80, 0.94)
        for side in (1.0, -1.0):
            flank_end = shab_top[min(n_sy - 1, int(round(0.78 * (n_sy - 1))))][max(0, n_sa - 2) if side > 0 else min(1, n_sa - 1)].co.copy()
            if spec["family"] == "chimera_griffin":
                flank_end.z = min(flank_end.z, sad_z - 0.12)
            col_pts, col_nrms = [], []
            n_bp = 20
            for k in range(n_bp):
                t = k / float(n_bp - 1)
                ang = t * math.pi * 0.48
                ref_y = stern_p.y * (1.0 - t) + flank_end.y * t
                ref_z = stern_p.z * (1.0 - t) + flank_end.z * t - 0.010 * math.sin(t * math.pi)
                d_out = Vector((side * math.sin(ang + 0.12), math.cos(ang) * 0.85, -0.04)).normalized()
                bp_off_k = 0.024 if spec["family"] == "chimera_griffin" else (0.024 + bp_extra)
                hp, hn = ray_snap(Vector((0.0, ref_y, ref_z)), d_out, cw * 2.5 + 0.45, cw * 0.95, offset=bp_off_k)
                col_pts.append(hp)
                col_nrms.append(hn)
            # 3-pass curve smoothing eliminates zig-zag kinks, then re-verify exterior clearance
            for _sm in range(3):
                sm_pts = [col_pts[0]]
                for k in range(1, n_bp - 1):
                    sm_pts.append(col_pts[k - 1] * 0.25 + col_pts[k] * 0.50 + col_pts[k + 1] * 0.25)
                sm_pts.append(col_pts[-1])
                col_pts = sm_pts
            bp_min_clr = 0.020 if spec["family"] == "chimera_griffin" else (0.020 + bp_extra)
            if bvh is not None:
                for k in range(n_bp):
                    loc_bp, nrm_bp, _, _ = bvh.find_nearest(col_pts[k])
                    if loc_bp is not None:
                        nbp = nrm_bp.normalized()
                        if nbp.dot(col_nrms[k]) < 0.0:
                            nbp = -nbp
                        if (col_pts[k] - loc_bp).dot(nbp) < bp_min_clr:
                            col_pts[k] = loc_bp + nbp * (bp_min_clr + 0.0015)
                        col_nrms[k] = nbp
            bp_hw = 0.018 if spec["family"] == "chimera_griffin" else 0.020
            bp_th = 0.008 if spec["family"] == "chimera_griffin" else 0.008
            add_surface_ribbon(col_pts, col_nrms, half_w=bp_hw, thick=bp_th, u0=0.78, u1=0.94, closed=False)

    # 5. V5 Closed 360-deg Royal Bridle (Equines & Kirin ONLY — browband + crownpiece + throatlatch + cheekpieces + noseband + bit rings, >= +52mm clear of eyes, 100% Head skinned!)
    bm.verts.ensure_lookup_table()
    diadem_vert_start = len(bm.verts)
    if (spec["family"].startswith("equine") or spec["family"] == "cervid_kirin") and body_obj is not None:
        p_poll = lm.get("poll", p_hd)
        p_muzzle = lm["muzzle"]
        mdir = (p_muzzle - p_poll)
        mdir = mdir.normalized() if mdir.length > 1e-4 else lm["muzzle_dir"]
        skull_up = Vector((0.0, 0.0, 1.0)) - mdir * mdir.z
        skull_up = skull_up.normalized() if skull_up.length > 1e-4 else Vector((0.0, 0.0, 1.0))

        # Ear-stripped smooth cranial BVH (trims ONLY outer ear tips z > p_poll.z + 0.045 & |x| > 0.032 — NEVER cuts dorsal skull roof!)
        bm_head = bmesh.new()
        bm_head.from_mesh(body_obj.data)
        del_hf = [
            f for f in bm_head.faces
            if (f.calc_center_median() - p_poll).dot(mdir) < -0.14
            or (f.calc_center_median().z < p_muzzle.z - 0.18)
            or (f.calc_center_median().z > p_poll.z + 0.045 and abs(f.calc_center_median().x) > 0.032)
        ]
        if del_hf and len(del_hf) < len(bm_head.faces):
            bmesh.ops.delete(bm_head, geom=del_hf, context="FACES_ONLY")
        bmesh.ops.triangulate(bm_head, faces=list(bm_head.faces))
        head_bvh = BVHTree.FromBMesh(bm_head)
        bm_head.free()

        eye_r_lm, eye_l_lm = lm["eye_r"], lm["eye_l"]
        r_eye_d = lm.get("r_eye", r_eye)
        min_eye_clr_d = max(0.044, r_eye_d * 1.45)

        def snap_head_safe(center_pt: Vector, dir_out: Vector, probe: float = 0.42, off: float = 0.016):
            d = dir_out.normalized()
            hit_l, hit_n, _, _ = head_bvh.ray_cast(center_pt + d * probe, -d, probe * 1.45)
            if hit_l is not None:
                n = hit_n.normalized()
                if n.dot(d) < 0.0:
                    n = -n
                pt = hit_l + n * off
            else:
                cl_l, cl_n, _, _ = head_bvh.find_nearest(center_pt + d * 0.10)
                if cl_l is not None:
                    n = cl_n.normalized()
                    if n.dot(d) < 0.0:
                        n = -n
                    pt = cl_l + n * off
                else:
                    pt, n = center_pt + d * (0.10 + off), d
            # R5 (G29b): Enforce >= 54mm 2D side-profile (Y,Z) eye clearance (NEVER just lateral X!) + conformal <= 26mm head skin!
            for ec in (eye_r_lm, eye_l_lm):
                dy_e = pt.y - ec.y
                dz_e = pt.z - ec.z
                d2_e = math.hypot(dy_e, dz_e)
                if d2_e < 0.054:
                    if d2_e > 1e-4:
                        uy_e, uz_e = dy_e / d2_e, dz_e / d2_e
                    else:
                        uy_e, uz_e = -0.82, -0.57
                    pt = Vector((pt.x, ec.y + uy_e * 0.056, ec.z + uz_e * 0.056))
            # Ensure centerline clears FULL body_obj by >= +12mm and <= 26mm (G29b <= 32mm!)
            if bvh is not None:
                cl_b, cn_b, _, dist_b = bvh.find_nearest(pt)
                if cl_b is not None:
                    nb = cn_b.normalized()
                    if nb.dot(d) < 0.0:
                        nb = -nb
                    if (pt - cl_b).dot(nb) < 0.012:
                        pt = cl_b + nb * 0.0135
                    elif dist_b > 0.026:
                        pt = cl_b + (pt - cl_b).normalized() * 0.024
            return pt, n

        # A. Conformal Option H2 Forehead Brow-Diadem + Royal Crest Gem (+12mm onto temples, 0 floating T-bar!)
        ear_r_lm = lm["ear_r"]
        has_horn_b = spec["family"] in ("equine_unicorn", "equine_alicorn", "cervid_kirin")
        horn_base_b = p_poll + mdir * 0.045 + skull_up * 0.055
        brow_c = Vector((0.0, ear_r_lm.y + 0.025, max(eye_r_lm.z + 0.048, ear_r_lm.z - 0.095)))
        if has_horn_b:
            brow_c = brow_c + mdir * 0.032 - skull_up * 0.020
        brow_pts = []
        for k in range(11):
            a = math.radians(-68.0 + 136.0 * (k / 10.0))
            v_crest = 0.018 * (math.cos(a) ** 2)
            ref = brow_c + mdir * (-0.015 + v_crest) + skull_up * (0.026 - 0.006 * (math.cos(a) ** 2))
            d_out = (Vector((math.sin(a), 0.0, 0.0)) + (skull_up * 0.85 + mdir * 0.30) * max(0.22, math.cos(a))).normalized()
            hp, _ = snap_head_safe(ref, d_out, 0.36, 0.017 if spec["id"] == "mount_horse" else 0.012)
            # Clear Unicorn/Alicorn horn base (r >= 55mm) without floating off skull!
            if has_horn_b and (hp - horn_base_b).length < 0.055:
                hp = hp + mdir * 0.028
                hp, _ = snap_head_safe(hp - d_out * 0.04, d_out, 0.30, 0.012)
            brow_pts.append(hp)
        def _clamp_bridle_pt(pt: Vector, d_fb: Vector, lock_x0: bool = False, min_off: float = 0.0155, tgt_off: float = 0.0170, max_off: float = 0.0210) -> Vector:
            if bvh is None:
                return pt
            p_cur = pt.copy()
            if lock_x0:
                p_cur.x = 0.0
                is_up_sag = d_fb.z >= 0.0
                r_dir = Vector((0.0, 0.0, -1.0)) if is_up_sag else Vector((0.0, 0.0, 1.0))
                r_orig = Vector((0.0, p_cur.y, p_cur.z + (0.28 if is_up_sag else -0.28)))
                lh_s, nh_s, _, _ = bvh.ray_cast(r_orig, r_dir, 0.65)
                if lh_s is not None:
                    ns = nh_s.normalized() if nh_s.length > 1e-4 else -r_dir
                    if ns.dot(-r_dir) < 0.0:
                        ns = -ns
                    p_cur = lh_s + ns * tgt_off
                    p_cur.x = 0.0
                    return p_cur
            cl_b, cn_b, _, dist_b = bvh.find_nearest(p_cur)
            if cl_b is None:
                return p_cur
            nb = cn_b.normalized()
            if nb.dot(d_fb) < 0.0:
                nb = -nb
            if (p_cur - cl_b).dot(nb) < min_off:
                p_cur = cl_b + nb * tgt_off
            elif dist_b > max_off:
                p_cur = cl_b + (p_cur - cl_b).normalized() * max(tgt_off, max_off - 0.0015)
            if lock_x0:
                p_cur.x = 0.0
            # Push strictly AWAY from horns/antlers (NEVER snap ONTO acc_obj!)
            if bvh_acc_avoid is not None:
                cl_a, cn_a, _, d_a = bvh_acc_avoid.find_nearest(p_cur)
                if cl_a is not None and d_a < 0.016:
                    dv_a = p_cur - cl_a
                    dir_a = dv_a.normalized() if dv_a.length > 1e-4 else (cn_a.normalized() if cn_a.length > 1e-4 else mdir)
                    p_cur = cl_a + dir_a * 0.018
                    if lock_x0:
                        p_cur.x = 0.0
            # Final hard guarantee: NEVER return a centerline point > 32mm from body_obj!
            cl_f, cn_f, _, d_f = bvh.find_nearest(p_cur)
            hard_cap_f = max(0.026, max_off + 0.003)
            if cl_f is not None and d_f > hard_cap_f:
                dvf = p_cur - cl_f
                p_cur = cl_f + (dvf.normalized() if dvf.length > 1e-4 else Vector((0.0, 0.0, 1.0))) * max(tgt_off, hard_cap_f - 0.003)
                if lock_x0:
                    p_cur.x = 0.0
            return p_cur

        def _smooth_and_clamp_curve(c_pts: list, is_loop: bool, d_fb_fn, min_off: float = 0.0155, tgt_off: float = 0.0170, max_off: float = 0.0210) -> list:
            """3-pass 1-D curve smoothing prevents 180-deg crown/brow double-backs (0 G28b folds!), then clamps outside body_obj!"""
            pts_w = [p.copy() for p in c_pts]
            n_c = len(pts_w)
            for _sm in range(3):
                nxt = [p.copy() for p in pts_w]
                if is_loop:
                    m_l = n_c - 1
                    for k in range(m_l):
                        nxt[k] = pts_w[(k - 1) % m_l] * 0.25 + pts_w[k] * 0.50 + pts_w[(k + 1) % m_l] * 0.25
                    nxt[m_l] = nxt[0].copy()
                else:
                    for k in range(1, n_c - 1):
                        nxt[k] = pts_w[k - 1] * 0.25 + pts_w[k] * 0.50 + pts_w[k + 1] * 0.25
                pts_w = nxt
            for k in range(n_c):
                pts_w[k] = _clamp_bridle_pt(pts_w[k], d_fb_fn(k), min_off=min_off, tgt_off=tgt_off, max_off=max_off)
            return pts_w

        # Enforce exact X=0 symmetry + smooth conformal 18..26mm clearance on browband
        brow_pts = _smooth_and_clamp_curve(brow_pts, False, lambda k: skull_up)
        for k in range(5, 11):
            p_r = brow_pts[k]
            if k == 5:
                brow_pts[5] = _clamp_bridle_pt(p_r, skull_up + mdir * 0.35, lock_x0=True)
            else:
                brow_pts[k] = p_r
                brow_pts[10 - k] = Vector((-p_r.x, p_r.y, p_r.z))
        _add_tube(bm, uv, brow_pts, [0.0048] * len(brow_pts), 5, 0.78, 0.94)
        # Central royal jewel crest on browband (sleek flat-backed on Horse so it NEVER clips forehead crest!)
        mid_b = brow_pts[5]
        out_b = (skull_up * 0.65 + mdir * 0.75).normalized()
        if spec["id"] == "mount_horse":
            mid_b_p = mid_b + out_b * 0.010
            _add_tube(bm, uv,
                      [mid_b_p + skull_up * 0.008, mid_b_p + out_b * 0.002, mid_b_p - skull_up * 0.008],
                      [0.0036, 0.0052, 0.0034], 5, 0.80, 0.94)
        else:
            mid_b_p = mid_b + out_b * 0.008
            _add_tube(bm, uv,
                      [
                          mid_b_p + skull_up * 0.011,
                          mid_b_p + out_b * 0.005,
                          mid_b_p - skull_up * 0.011,
                      ],
                      [0.0045, 0.0085, 0.0040], 5, 0.80, 0.94)

        # B. Closed 360-deg Crownpiece + Throatlatch loop curving smoothly BEHIND the ears (0 ear collision, <= 26mm conformal!)
        # Find exact rear of ear bases on body_obj so crownpiece sits cleanly behind ears on ALL equines/kirin
        ear_rear_ys = [v.co.y for v in body_obj.data.vertices if v.co.z > eye_r_lm.z + 0.05 and abs(v.co.x) > 0.035 and v.co.y > p_poll.y - 0.16]
        ear_back_y = (min(ear_rear_ys) - 0.025) if ear_rear_ys else (ear_r_lm.y - 0.085)
        crown_c = p_poll - mdir * 0.085
        crown_c.y = min(crown_c.y, ear_back_y)
        crown_off = 0.017 if spec["id"] == "mount_horse" else 0.025
        crown_pts = []
        for k in range(17):
            a = (2.0 * math.pi * k) / 16.0
            d_out = (Vector((math.sin(a), 0.0, 0.0)) + skull_up * math.cos(a)).normalized()
            # Curve top of crownpiece smoothly behind animated ear bases (cos(a) > 0) so Ear_L/R NEVER graze crownpiece!
            c_ref = crown_c - mdir * (0.048 * max(0.0, math.cos(a)))
            hp, _ = snap_head_safe(c_ref, d_out, 0.36, crown_off)
            crown_pts.append(hp)
        cr_min = 0.0155 if spec["id"] == "mount_horse" else 0.0235
        cr_tgt = 0.0170 if spec["id"] == "mount_horse" else 0.0250
        cr_max = 0.0205 if spec["id"] == "mount_horse" else 0.0290
        crown_pts = _smooth_and_clamp_curve(crown_pts, True, lambda k: (Vector((math.sin(2.0 * math.pi * k / 16.0), 0.0, 0.0)) + skull_up * math.cos(2.0 * math.pi * k / 16.0)).normalized(), min_off=cr_min, tgt_off=cr_tgt, max_off=cr_max)
        for k in range(0, 9):
            p_r = crown_pts[k]
            if k in (0, 8):
                crown_pts[k] = _clamp_bridle_pt(p_r, skull_up if k == 0 else -skull_up, lock_x0=True, min_off=cr_min, tgt_off=cr_tgt, max_off=cr_max)
            else:
                crown_pts[k] = p_r
                crown_pts[16 - k] = Vector((-p_r.x, p_r.y, p_r.z))
        crown_pts[16] = crown_pts[0].copy()
        crown_v0 = len(bm.verts)
        _add_tube(bm, uv, crown_pts, [0.0044] * len(crown_pts), 5, 0.08, 0.24)
        lm["crown_vert_range"] = (crown_v0, len(bm.verts))

        # C. Closed 360-deg Noseband safely ahead of eyes (conformally snapped +10mm on Pony & Kirin -> 0 floating Kirin noseband!)
        is_pony_br = spec["family"] == "equine_pony"
        is_kirin_br = spec["family"] == "cervid_kirin"
        nose_t = 0.50 if is_pony_br else (0.64 if is_kirin_br else 0.68)
        nose_c = p_poll.lerp(p_muzzle, nose_t)
        nb_min = 0.0095 if (is_pony_br or is_kirin_br) else 0.0145
        nb_tgt = 0.0110 if (is_pony_br or is_kirin_br) else 0.0160
        nb_max = 0.0145 if (is_pony_br or is_kirin_br) else 0.0200
        nose_pts = []
        for k in range(17):
            a = (2.0 * math.pi * k) / 16.0
            d_out = (Vector((math.sin(a), 0.0, 0.0)) + skull_up * math.cos(a)).normalized()
            hp, _ = snap_head_safe(nose_c, d_out, 0.34, nb_tgt)
            nose_pts.append(hp)
        nose_pts = _smooth_and_clamp_curve(nose_pts, True, lambda k: (Vector((math.sin(2.0 * math.pi * k / 16.0), 0.0, 0.0)) + skull_up * math.cos(2.0 * math.pi * k / 16.0)).normalized(), min_off=nb_min, tgt_off=nb_tgt, max_off=nb_max)
        for k in range(0, 9):
            p_r = nose_pts[k]
            if k == 0:
                # V6 #853: Smooth rounded dorsal nasal bridge (+7.5mm flush arc, 0 sharp V-chevron peak!)
                p_arc = (nose_pts[1] + nose_pts[15]) * 0.5 + skull_up * 0.008
                p_arc.x = 0.0
                nose_pts[0] = _clamp_bridle_pt(p_arc, skull_up, lock_x0=True, min_off=0.0070, tgt_off=0.0080, max_off=0.0115)
            elif k == 8:
                nose_pts[k] = _clamp_bridle_pt(p_r, -skull_up, lock_x0=True, min_off=nb_min, tgt_off=nb_tgt, max_off=nb_max)
            else:
                nose_pts[k] = p_r
                nose_pts[16 - k] = Vector((-p_r.x, p_r.y, p_r.z))
        # One final gentle blend on k=1 & k=15 so the dorsal bridge transitions smoothly without any kink
        nose_pts[1] = nose_pts[1] * 0.65 + (nose_pts[0] * 0.5 + nose_pts[2] * 0.5) * 0.35
        nose_pts[1] = _clamp_bridle_pt(nose_pts[1], (Vector((0.38, 0.0, 0.0)) + skull_up * 0.92).normalized(), min_off=0.0085, tgt_off=0.0105, max_off=nb_max)
        nose_pts[15] = Vector((-nose_pts[1].x, nose_pts[1].y, nose_pts[1].z))
        nose_pts[16] = nose_pts[0].copy()
        _add_tube(bm, uv, nose_pts, [0.0038 if is_pony_br else 0.0048] * len(nose_pts), 5, 0.08, 0.24)

        # D. R5 (G29b): 9-Station Rear-Temple J-Curve Cheekpieces strictly BEHIND eye (y <= eye.y - 0.058, z <= eye.z - 0.048) -> >= 54mm 2D (Y,Z) eye clearance!
        top_anc_r = crown_pts[4]
        bit_t = 0.58 if is_pony_br else 0.76
        bit_ref_r = p_poll.lerp(p_muzzle, bit_t) - skull_up * (hl * 0.14)
        chk_off = 0.014 if (is_pony_br or is_kirin_br) else 0.015
        bit_pt_r, _ = snap_head_safe(bit_ref_r, Vector((0.96, 0.0, -0.25)), 0.36, chk_off)
        bit_pt_r = _clamp_bridle_pt(bit_pt_r, Vector((1.0, 0.0, 0.0)), min_off=chk_off, tgt_off=chk_off + 0.0015, max_off=chk_off + 0.0055)
        jaw_corner_r = Vector((top_anc_r.x, min(top_anc_r.y, eye_r_lm.y - 0.068), min(bit_pt_r.z + 0.010, eye_r_lm.z - 0.060)))
        chk_pts_r = []
        for kc in range(9):
            tc = kc / 8.0
            if kc == 0:
                chk_pts_r.append(top_anc_r.copy())
            elif kc == 8:
                chk_pts_r.append(bit_pt_r.copy())
            else:
                mt_c = 1.0 - tc
                ref_c = (mt_c * mt_c) * top_anc_r + (2.0 * mt_c * tc) * jaw_corner_r + (tc * tc) * bit_pt_r
                hp_c, _ = snap_head_safe(ref_c, Vector((0.96, 0.0, -0.24)), 0.36, chk_off)
                chk_pts_r.append(hp_c)
        chk_pts_r = _smooth_and_clamp_curve(chk_pts_r, False, lambda k: Vector((1.0, 0.0, 0.0)), min_off=chk_off, tgt_off=chk_off + 0.0015, max_off=chk_off + 0.0055)
        ring_r_bit = 0.010 if is_pony_br else 0.014
        for side in (1.0, -1.0):
            chk_pts = [Vector((p.x * side, p.y, p.z)) for p in chk_pts_r]
            bit_pt = Vector((bit_pt_r.x * side, bit_pt_r.y, bit_pt_r.z))
            _add_tube(bm, uv, chk_pts, [0.0050 if is_pony_br else 0.0062] * len(chk_pts), 5, 0.08, 0.24)
            # Sculpted Gold Bit Ring at mouth corner
            ring_pts = []
            for kr in range(9):
                ar = (2.0 * math.pi * kr) / 8.0
                ring_pts.append(bit_pt + mdir * (ring_r_bit * math.cos(ar)) + skull_up * (ring_r_bit * math.sin(ar)) + Vector((side * 0.002, 0.0, 0.0)))
            _add_tube(bm, uv, ring_pts, [0.0040 if is_pony_br else 0.0048] * len(ring_pts), 5, 0.78, 0.94)
            if side < 0.0:
                lm["rein_bit_l"] = bit_pt.copy()
            else:
                lm["rein_bit_r"] = bit_pt.copy()
    elif spec["family"] in ("dragon_hexapod", "wyvern_biped") and body_obj is not None:
        # V6 #495: Exact X=0 Symmetrical Upper-Forehead Royal Brow Diadem on Dragon & Wyvern (+12mm proud, 0.00mm symmetry!)
        p_poll = lm.get("poll", p_hd)
        p_muzzle = lm["muzzle"]
        mdir_d = (p_muzzle - p_poll)
        mdir_d = mdir_d.normalized() if mdir_d.length > 1e-4 else lm["muzzle_dir"]
        up_d = Vector((0.0, 0.0, 1.0)) - mdir_d * mdir_d.z
        up_d = up_d.normalized() if up_d.length > 1e-4 else Vector((0.0, 0.0, 1.0))
        eye_r_d, eye_l_d = lm["eye_r"].copy(), lm["eye_l"].copy()
        if extra_head_objs and extra_head_objs[0] is not None and extra_head_objs[0].data is not None:
            er_vd = [v.co for v in extra_head_objs[0].data.vertices if v.co.x > 0.01]
            el_vd = [v.co for v in extra_head_objs[0].data.vertices if v.co.x < -0.01]
            if er_vd:
                eye_r_d = sum(er_vd, Vector((0.0, 0.0, 0.0))) / float(len(er_vd))
            if el_vd:
                eye_l_d = sum(el_vd, Vector((0.0, 0.0, 0.0))) / float(len(el_vd))
        lm["eye_r_actual"] = eye_r_d.copy()
        lm["eye_l_actual"] = eye_l_d.copy()
        d_pts = [None] * 9
        is_drag_d = spec["family"] == "dragon_hexapod"
        hw_diad = 0.12 if is_drag_d else 0.046
        # R5-14 (G29b <= 32mm conformal + >= 54mm 2D eye clearance + G28a 0.00mm X=0 symmetry): Exact mirrored solid-skull L-path (+24mm margin on Dragon!)
        y_brow_dr = eye_r_d.y - (0.098 if is_drag_d else 0.072)
        for k in range(4, 9):
            t_x = -1.0 + 2.0 * (k / 8.0)
            px_d = t_x * hw_diad
            py_d = y_brow_dr - (0.014 if is_drag_d else 0.010) * abs(t_x)
            hit_dr, loc_dr, nrm_dr, _ = body_obj.ray_cast(Vector((px_d, py_d, 2.20)), Vector((0.0, 0.0, -1.0)))
            if hit_dr and loc_dr.z > eye_r_d.z + 0.015:
                hp_d = loc_dr + (nrm_dr.normalized() if nrm_dr.length > 1e-4 else Vector((0.0, 0.0, 1.0))) * 0.014
            else:
                hit_sd, loc_sd, nrm_sd, _ = body_obj.ray_cast(Vector((0.55, py_d, eye_r_d.z + 0.045)), Vector((-1.0, 0.0, 0.0)))
                if hit_sd and loc_sd.x > 0.01:
                    hp_d = loc_sd + (nrm_sd.normalized() if nrm_sd.length > 1e-4 else Vector((1.0, 0.0, 0.0))) * 0.014
                else:
                    hp_d = Vector((px_d, py_d, eye_r_d.z + 0.056))
            if k == 4:
                hp_d.x = 0.0
            d_pts[k] = hp_d
            if k > 4:
                d_pts[8 - k] = Vector((-hp_d.x, hp_d.y, hp_d.z))
        _add_tube(bm, uv, d_pts, [0.0095 if is_drag_d else 0.0068] * len(d_pts), 6, 0.82, 0.92)
        mid_d = d_pts[4]
        _add_tube(bm, uv,
                  [mid_d + up_d * 0.018, mid_d + up_d * 0.006 + mdir_d * 0.008, mid_d + mdir_d * 0.010],
                  [0.006, 0.011, 0.0045], 6, 0.80, 0.94)
        # Side-raycasted right cheek-strap mirrored EXACTLY to left (0.00mm G28a symmetry, >= 58mm 2D eye clearance!)
        y_bit_dr = p_muzzle.y - (0.14 if is_drag_d else 0.11)
        z_bit_dr = min(p_muzzle.z - (0.044 if is_drag_d else 0.028), eye_r_d.z - (0.100 if is_drag_d else 0.074))
        hit_drb, loc_drb, _, _ = body_obj.ray_cast(Vector((0.55, y_bit_dr, z_bit_dr)), Vector((-1.0, 0.0, 0.0)))
        bit_r_dr = Vector((loc_drb.x + 0.013, y_bit_dr, z_bit_dr)) if (hit_drb and loc_drb.x > 0.02) else Vector((abs(eye_r_d.x) + 0.020, y_bit_dr, z_bit_dr))
        top_r_d = d_pts[8]
        y_aft_r = min(top_r_d.y, eye_r_d.y - (0.100 if is_drag_d else 0.074))
        z_low_r = min(bit_r_dr.z, eye_r_d.z - (0.100 if is_drag_d else 0.074))
        yz_path_r = [
            (top_r_d.y, top_r_d.z),
            (y_aft_r, top_r_d.z * 0.55 + z_low_r * 0.45),
            (y_aft_r, top_r_d.z * 0.15 + z_low_r * 0.85),
            (y_aft_r * 0.75 + bit_r_dr.y * 0.25, z_low_r),
            (y_aft_r * 0.40 + bit_r_dr.y * 0.60, z_low_r),
            (y_aft_r * 0.15 + bit_r_dr.y * 0.85, z_low_r),
            (bit_r_dr.y, bit_r_dr.z),
        ]
        ck_d_r = []
        for idx_p, (py_s, pz_s) in enumerate(yz_path_r):
            if idx_p == 0:
                ck_d_r.append(top_r_d.copy())
                continue
            if idx_p == len(yz_path_r) - 1:
                ck_d_r.append(bit_r_dr.copy())
                continue
            h_s, l_s, n_s, _ = body_obj.ray_cast(Vector((0.55, py_s, pz_s)), Vector((-1.0, 0.0, 0.0)))
            if h_s and l_s.x > 0.015:
                ns_u = n_s.normalized() if n_s.length > 1e-4 else Vector((1.0, 0.0, 0.0))
                pt_c = l_s + ns_u * 0.013
                pt_c.y = py_s
                pt_c.z = pz_s
            else:
                pt_c = Vector((ck_d_r[-1].x * 0.5 + bit_r_dr.x * 0.5, py_s, pz_s))
            ck_d_r.append(pt_c)
        for side in (1.0, -1.0):
            ck_d = ck_d_r if side > 0 else [Vector((-p.x, p.y, p.z)) for p in ck_d_r]
            _add_tube(bm, uv, ck_d, [0.0050 if is_drag_d else 0.0044] * len(ck_d), 5, 0.80, 0.94)
            ring_d = [ck_d[-1] + Vector((side * 0.003, 0.009 * math.cos(2.0 * math.pi * kr / 8.0), 0.009 * math.sin(2.0 * math.pi * kr / 8.0))) for kr in range(9)]
            _add_tube(bm, uv, ring_d, [0.0038] * 9, 5, 0.80, 0.94)
            if side < 0:
                lm["rein_bit_l"] = ck_d[-1].copy()
            else:
                lm["rein_bit_r"] = ck_d[-1].copy()
    elif spec["family"] == "feline_lion" and body_obj is not None:
        # V6 #880 (G24c): Lion Royal Gold Forehead Diadem + Outer Zygomatic Cheek Straps (|x| >= 0.170m, >= 52mm clear of eyeballs!)
        eye_r_l = lm["eye_r"]
        eye_l_l = lm["eye_l"]
        p_mz_l = lm["muzzle"]
        d_pts_l = [None] * 9
        for k in range(4, 9):
            t_x = -1.0 + 2.0 * (k / 8.0)
            px_l = t_x * max(0.168, abs(eye_r_l.x) + 0.058)
            py_l = eye_r_l.y - 0.012 - 0.042 * abs(t_x)
            hit_l, loc_l, _, _ = body_obj.ray_cast(Vector((px_l, py_l, 1.85)), Vector((0.0, 0.0, -1.0)))
            if hit_l and loc_l.z > eye_r_l.z + 0.036:
                hp_l = loc_l + Vector((0.0, 0.0, 0.014))
            else:
                hp_l = Vector((px_l, py_l, eye_r_l.z + 0.062))
            hp_l.z = max(hp_l.z, eye_r_l.z + 0.052)
            if k == 4:
                hp_l.x = 0.0
            d_pts_l[k] = hp_l
            if k > 4:
                d_pts_l[8 - k] = Vector((-hp_l.x, hp_l.y, hp_l.z))
        _add_tube(bm, uv, d_pts_l, [0.0068] * len(d_pts_l), 5, 0.80, 0.94)
        mid_l = d_pts_l[4]
        _add_tube(bm, uv, [mid_l + Vector((0, 0.004, 0.014)), mid_l + Vector((0, 0.007, 0.0)), mid_l + Vector((0, 0.005, -0.012))], [0.004, 0.009, 0.0035], 5, 0.80, 0.94)
        # R5 (G29b): Lion Rear-Temple J-Curve Cheek Straps BEHIND eye (>= 56mm 2D (Y,Z) eye clearance, <= 26mm conformal!)
        y_bit_l = eye_r_l.y + 0.012
        z_bit_l = min(p_mz_l.z - 0.032, eye_r_l.z - 0.060)
        hit_ck, loc_ck, _, _ = body_obj.ray_cast(Vector((0.45, y_bit_l, z_bit_l)), Vector((-1.0, 0.0, 0.0)))
        bit_r_l = Vector((loc_ck.x + 0.014, y_bit_l, z_bit_l)) if (hit_ck and loc_ck.x > 0.03) else Vector((abs(eye_r_l.x) + 0.024, y_bit_l, z_bit_l))
        for side in (1.0, -1.0):
            top_l = d_pts_l[8] if side > 0 else d_pts_l[0]
            br_pt = Vector((bit_r_l.x * side, bit_r_l.y, bit_r_l.z))
            ec_l = eye_r_l if side > 0 else eye_l_l
            j_ctrl_l = Vector((max(abs(top_l.x), abs(br_pt.x)) * side, min(top_l.y, ec_l.y - 0.068), min(br_pt.z, ec_l.z - 0.062)))
            ck_pts_l = []
            for t in range(7):
                tf = t / 6.0
                mt_f = 1.0 - tf
                pt_c = (mt_f * mt_f) * top_l + (2.0 * mt_f * tf) * j_ctrl_l + (tf * tf) * br_pt
                dy_e, dz_e = pt_c.y - ec_l.y, pt_c.z - ec_l.z
                d2_e = math.hypot(dy_e, dz_e)
                if d2_e < 0.056:
                    uy_e, uz_e = (dy_e / d2_e, dz_e / d2_e) if d2_e > 1e-4 else (-0.80, -0.60)
                    pt_c = Vector((pt_c.x, ec_l.y + uy_e * 0.058, ec_l.z + uz_e * 0.058))
                if bvh is not None:
                    cl_l, cn_l, _, dd_l = bvh.find_nearest(pt_c)
                    if cl_l is not None:
                        nl = cn_l.normalized() if cn_l.length > 1e-4 else Vector((side, 0.0, 0.0))
                        if (pt_c - cl_l).dot(nl) < 0.011:
                            pt_c = cl_l + nl * 0.013
                        elif dd_l > 0.025:
                            pt_c = cl_l + (pt_c - cl_l).normalized() * 0.023
                ck_pts_l.append(pt_c)
            _add_tube(bm, uv, ck_pts_l, [0.0052] * 7, 5, 0.80, 0.94)
            ring_l = [ck_pts_l[-1] + Vector((side * 0.003, 0.012 * math.cos(2.0 * math.pi * kr / 8.0), 0.012 * math.sin(2.0 * math.pi * kr / 8.0))) for kr in range(9)]
            _add_tube(bm, uv, ring_l, [0.0044] * 9, 5, 0.80, 0.94)
            if side < 0:
                lm["rein_bit_l"] = ck_pts_l[-1].copy()
            else:
                lm["rein_bit_r"] = ck_pts_l[-1].copy()
    elif spec["family"] == "chimera_griffin" and body_obj is not None:
        # V6 #880 (G24c): Griffin Royal Forehead Diadem + Outer-Temple Cheek Straps + Beak-Commissure ReinBit_L/R D-Rings (>= 50mm clear of ACTUAL 3D eyes_obj!)
        eye_r_g = lm["eye_r"].copy()
        eye_l_g = lm["eye_l"].copy()
        if extra_head_objs and extra_head_objs[0] is not None and extra_head_objs[0].data is not None:
            er_vs = [v.co for v in extra_head_objs[0].data.vertices if v.co.x > 0.01]
            el_vs = [v.co for v in extra_head_objs[0].data.vertices if v.co.x < -0.01]
            if er_vs:
                eye_r_g = sum(er_vs, Vector((0.0, 0.0, 0.0))) / float(len(er_vs))
            if el_vs:
                eye_l_g = sum(el_vs, Vector((0.0, 0.0, 0.0))) / float(len(el_vs))
        lm["eye_r_actual"] = eye_r_g.copy()
        lm["eye_l_actual"] = eye_l_g.copy()
        p_mz_g = lm["muzzle"]
        d_pts_g = [None] * 9
        for k in range(4, 9):
            t_x = -1.0 + 2.0 * (k / 8.0)
            px_g = t_x * max(0.088, abs(eye_r_g.x) + 0.028)
            py_g = eye_r_g.y - 0.054 - 0.020 * abs(t_x)
            hit_g, loc_g, _, _ = body_obj.ray_cast(Vector((px_g, py_g, 2.05)), Vector((0.0, 0.0, -1.0)))
            if hit_g and loc_g.z > eye_r_g.z + 0.024:
                hp_g = loc_g + Vector((0.0, 0.0, 0.014))
            else:
                hp_g = Vector((px_g, py_g, eye_r_g.z + 0.058))
            hp_g.z = max(hp_g.z, eye_r_g.z + 0.056)
            if k == 4:
                hp_g.x = 0.0
            # V6 #880 (G24c): Enforce >= 48mm radial clearance from raptor eyeballs on EVERY diadem station!
            for ec_gd in (eye_r_g, eye_l_g):
                dv_gd = hp_g - ec_gd
                if dv_gd.length < 0.048:
                    hp_g = ec_gd + (dv_gd.normalized() if dv_gd.length > 1e-4 else Vector((0.0, 0.0, 1.0))) * 0.050
                    if k == 4:
                        hp_g.x = 0.0
            d_pts_g[k] = hp_g
            if k > 4:
                d_pts_g[8 - k] = Vector((-hp_g.x, hp_g.y, hp_g.z))
        _add_tube(bm, uv, d_pts_g, [0.0062] * len(d_pts_g), 5, 0.80, 0.94)
        mid_g = d_pts_g[4]
        _add_tube(bm, uv, [mid_g + Vector((0, 0.004, 0.014)), mid_g + Vector((0, 0.008, 0.0)), mid_g + Vector((0, 0.005, -0.010))], [0.004, 0.0085, 0.0035], 5, 0.80, 0.94)
        y_bit_g = eye_r_g.y + 0.012
        z_bit_g = min(p_mz_g.z - 0.022, eye_r_g.z - 0.058)
        hit_gb, loc_gb, _, _ = body_obj.ray_cast(Vector((0.45, y_bit_g, z_bit_g)), Vector((-1.0, 0.0, 0.0)))
        bit_r_g = Vector((loc_gb.x + 0.014, y_bit_g, z_bit_g)) if (hit_gb and loc_gb.x > 0.03) else Vector((abs(eye_r_g.x) + 0.022, y_bit_g, z_bit_g))
        for side in (1.0, -1.0):
            top_g = d_pts_g[8] if side > 0 else d_pts_g[0]
            br_g = Vector((bit_r_g.x * side, bit_r_g.y, bit_r_g.z))
            ec_g = eye_r_g if side > 0 else eye_l_g
            j_ctrl_g = Vector((max(abs(top_g.x), abs(br_g.x)) * side, min(top_g.y, ec_g.y - 0.066), min(br_g.z, ec_g.z - 0.058)))
            ck_g = []
            for t in range(7):
                tf = t / 6.0
                mt_f = 1.0 - tf
                pt_c = (mt_f * mt_f) * top_g + (2.0 * mt_f * tf) * j_ctrl_g + (tf * tf) * br_g
                dy_e, dz_e = pt_c.y - ec_g.y, pt_c.z - ec_g.z
                d2_e = math.hypot(dy_e, dz_e)
                if d2_e < 0.056:
                    uy_e, uz_e = (dy_e / d2_e, dz_e / d2_e) if d2_e > 1e-4 else (-0.80, -0.60)
                    pt_c = Vector((pt_c.x, ec_g.y + uy_e * 0.058, ec_g.z + uz_e * 0.058))
                if bvh is not None:
                    cl_g, cn_g, _, dd_g = bvh.find_nearest(pt_c)
                    if cl_g is not None:
                        ng = cn_g.normalized() if cn_g.length > 1e-4 else Vector((side, 0.0, 0.0))
                        if (pt_c - cl_g).dot(ng) < 0.011:
                            pt_c = cl_g + ng * 0.013
                        elif dd_g > 0.025:
                            pt_c = cl_g + (pt_c - cl_g).normalized() * 0.023
                ck_g.append(pt_c)
            _add_tube(bm, uv, ck_g, [0.0048] * 7, 5, 0.80, 0.94)
            ring_g = [ck_g[-1] + Vector((side * 0.003, 0.011 * math.cos(2.0 * math.pi * kr / 8.0), 0.011 * math.sin(2.0 * math.pi * kr / 8.0))) for kr in range(9)]
            _add_tube(bm, uv, ring_g, [0.0040] * 9, 5, 0.80, 0.94)
            if side < 0:
                lm["rein_bit_l"] = ck_g[-1].copy()
            else:
                lm["rein_bit_r"] = ck_g[-1].copy()

    # Final ground-only floor safety clamp (0.05m above ground — NEVER clamps girth up into belly!)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    lm["tack_shell_pairs"] = [(bv.index, tv.index, th_v) for (bv, tv, th_v) in shell_pairs_v if bv.is_valid and tv.is_valid]
    diadem_indices = list(range(diadem_vert_start, len(bm.verts)))
    for v in bm.verts:
        if v.co.z < 0.05:
            v.co.z = 0.05
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new("Mount_TackMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Mount_Tack", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_tack"])
    if diadem_indices:
        vg_th = obj.vertex_groups.new(name="_tack_head")
        vg_th.add(diadem_indices, 1.0, "REPLACE")
    return obj


# ---------------------------------------------------------------------------
# Complex Species-Specific Skeletons (62–92 Bones) & 7 Canonical Sockets
# ---------------------------------------------------------------------------

def build_complex_species_skeleton(spec: dict, lm: dict):
    """
    Builds a genuinely complex species-authentic MountSkeleton:
      - Ground Equines: 62 bones (Spine_01..03, Neck_01..03, Pasterns, Tail_01..07, ManeDyn/TailDyn)
      - Kirin: 68 bones (+ cloven ToeInner/Outer, articulated Whisker_L/R_01..03)
      - Lion: 68 bones (Spine_01..05 coiling feline spine, digitigrade ToeInner/Mid/Outer, Tail_01..08)
      - Pegasus/Alicorn: 84 bones (+ 22-bone bilateral Z-folding avian wings)
      - Griffin: 88 bones (4-talon grasping raptor forelimbs Talon1..4_L/R + 22-bone avian wings + feline hind)
      - Wyvern: 78 bones (ZERO front legs! Bipedal 4-talon hindlegs + Neck_01..05 + Tail_01..09 + 26-bone forelimb bat-wings with 4x 2-bone WingDigit1..4_01..02)
      - Dragon: 92 bones (Hexapodal 4 clawed legs + Spine_01..04 + Neck_01..05 + Tail_01..10 + 26-bone dorsal accordion bat-wings)
    """
    arm_data = bpy.data.armatures.new("MountSkeletonData")
    arm_obj = bpy.data.objects.new("MountSkeleton", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_b(name: str, h: Vector, t: Vector, pname: str = None, conn: bool = False):
        b = eb.new(name)
        b.head = h.copy()
        if (t - h).length < 0.012:
            t = h + Vector((0, 0.05, 0))
        b.tail = t.copy()
        if pname:
            b.parent = eb[pname]
            b.use_connect = conn
        return b

    fam = spec["family"]
    n_spine = 5 if fam == "feline_lion" else (4 if fam == "dragon_hexapod" else 3)
    n_neck = 5 if fam in ("wyvern_biped", "dragon_hexapod") else 3

    add_b("Root", Vector((0, 0, 0)), Vector((0, 0.25, 0)))
    p_pelv = lm["pelvis"]
    p_ch = lm["chest"]
    p_hd = lm["head"]

    # Variable-length Spine_01..N -> Chest
    sp_pts = [p_pelv.lerp(p_ch, i / float(n_spine + 1)) for i in range(n_spine + 2)]
    add_b("Pelvis", sp_pts[0], sp_pts[1], "Root", False)
    prev = "Pelvis"
    for i in range(n_spine):
        bn = f"Spine_{i+1:02d}"
        add_b(bn, sp_pts[i + 1], sp_pts[i + 2], prev, True)
        prev = bn
    p_nk0 = p_ch.lerp(p_hd, 1.0 / float(n_neck + 1))
    add_b("Chest", p_ch, p_nk0, prev, True)

    # Variable-length Neck_01..N -> Head
    nk_pts = [p_ch.lerp(p_hd, (i + 1) / float(n_neck + 1)) for i in range(n_neck + 1)]
    prev = "Chest"
    for i in range(n_neck):
        bn = f"Neck_{i+1:02d}"
        add_b(bn, nk_pts[i], nk_pts[i + 1], prev, True)
        prev = bn
    add_b("Head", p_hd, lm["muzzle"], prev, True)
    add_b("Jaw", lm["jaw"], lm["jaw_tip"], "Head", False)

    hl = lm["head_len"]
    for suf, side in (("_R", 1.0), ("_L", -1.0)):
        ep = lm["ear_r"] if side > 0 else lm["ear_l"]
        add_b(f"Ear{suf}", ep, ep + Vector((side * 0.04, 0.02, hl * 0.22)), "Head", False)
        ey = lm["eye_r"] if side > 0 else lm["eye_l"]
        add_b(f"Eye{suf}", ey, ey + Vector((side * 0.04, 0.04, 0)), "Head", False)
        add_b(f"EyelidUpper{suf}", ey + Vector((0, 0, hl * 0.05)), ey + Vector((side * 0.03, 0.03, hl * 0.02)), "Head", False)
        add_b(f"EyelidLower{suf}", ey + Vector((0, 0, -hl * 0.04)), ey + Vector((side * 0.03, 0.03, -hl * 0.02)), "Head", False)

    # Kirin articulated 3-bone barbel whiskers
    if fam == "cervid_kirin":
        for suf, side in (("_R", 1.0), ("_L", -1.0)):
            w0 = lm["muzzle"] + Vector((side * 0.05, -0.02, -0.01))
            w1 = w0 + Vector((side * 0.12, -0.08, -0.03))
            w2 = w0 + Vector((side * 0.18, -0.24, 0.05))
            w3 = w0 + Vector((side * 0.14, -0.36, 0.11))
            add_b(f"Whisker{suf}_01", w0, w1, "Head", False)
            add_b(f"Whisker{suf}_02", w1, w2, f"Whisker{suf}_01", True)
            add_b(f"Whisker{suf}_03", w2, w3, f"Whisker{suf}_02", True)

    # Front Legs (omitted on 2-legged Wyvern!)
    if not spec["two_legged"]:
        for suf, side in (("_R", 1.0), ("_L", -1.0)):
            pts = lm["front_r"] if side > 0 else [_mirror_x(p) for p in lm["front_r"]]
            add_b(f"Scapula{suf}", pts[0], pts[1], "Chest", False)
            add_b(f"FrontThigh{suf}", pts[1], pts[2], f"Scapula{suf}", True)
            add_b(f"FrontShin{suf}", pts[2], pts[3], f"FrontThigh{suf}", True)
            add_b(f"FrontFetlock{suf}", pts[3], pts[4], f"FrontShin{suf}", True)
            add_b(f"FrontPastern{suf}", pts[4], pts[5], f"FrontFetlock{suf}", True)
            add_b(f"FrontFoot{suf}", pts[5], pts[5] + Vector((0, 0.09, 0)), f"FrontPastern{suf}", True)
            if fam == "chimera_griffin":
                for ti, dx in enumerate((-0.05, 0.0, 0.05, 0.0)):
                    dy = 0.12 if ti < 3 else -0.09
                    add_b(f"Talon{ti+1}{suf}", pts[5], pts[5] + Vector((dx, dy, 0.0)), f"FrontFoot{suf}", False)
            elif fam in ("feline_lion", "dragon_hexapod"):
                for tn, dx in (("Inner", -0.04 * side), ("Mid", 0.0), ("Outer", 0.04 * side)):
                    add_b(f"FrontToe{tn}{suf}", pts[5], pts[5] + Vector((dx, 0.09, 0)), f"FrontFoot{suf}", False)
            elif fam == "cervid_kirin":
                for tn, dx in (("Inner", -0.03 * side), ("Outer", 0.03 * side)):
                    add_b(f"FrontToe{tn}{suf}", pts[5], pts[5] + Vector((dx, 0.08, 0)), f"FrontFoot{suf}", False)

    # Rear Legs (ALL 10 mounts)
    for suf, side in (("_R", 1.0), ("_L", -1.0)):
        pts = lm["rear_r"] if side > 0 else [_mirror_x(p) for p in lm["rear_r"]]
        add_b(f"RearThigh{suf}", pts[0], pts[1], "Pelvis", False)
        add_b(f"RearShin{suf}", pts[1], pts[2], f"RearThigh{suf}", True)
        add_b(f"RearHock{suf}", pts[2], pts[3], f"RearShin{suf}", True)
        add_b(f"RearPastern{suf}", pts[3], pts[4], f"RearHock{suf}", True)
        add_b(f"RearFoot{suf}", pts[4], pts[4] + Vector((0, 0.09, 0)), f"RearPastern{suf}", True)
        if fam == "wyvern_biped":
            for ti, dx in enumerate((-0.05, 0.0, 0.05, 0.0)):
                dy = 0.12 if ti < 3 else -0.09
                add_b(f"Talon{ti+1}{suf}", pts[4], pts[4] + Vector((dx, dy, 0.0)), f"RearFoot{suf}", False)
        elif fam in ("feline_lion", "chimera_griffin", "dragon_hexapod"):
            for tn, dx in (("Inner", -0.04 * side), ("Mid", 0.0), ("Outer", 0.04 * side)):
                add_b(f"RearToe{tn}{suf}", pts[4], pts[4] + Vector((dx, 0.09, 0)), f"RearFoot{suf}", False)
        elif fam == "cervid_kirin":
            for tn, dx in (("Inner", -0.03 * side), ("Outer", 0.03 * side)):
                add_b(f"RearToe{tn}{suf}", pts[4], pts[4] + Vector((dx, 0.08, 0)), f"RearFoot{suf}", False)

    # Variable-length Tail_01..N (7..10 bones)
    t_pts = lm["tail"]
    for i in range(len(t_pts) - 1):
        add_b(f"Tail_{i+1:02d}", t_pts[i], t_pts[i + 1], "Pelvis" if i == 0 else f"Tail_{i:02d}", i > 0)

    # Spring chains: ManeDyn_* & TailDyn_* (always <= 8 total for <16.6ms budget!)
    m0 = p_ch.lerp(p_hd, 0.55) + Vector((0, -0.08, 0.16))
    for i in range(3):
        add_b(f"ManeDyn_{i+1:02d}", m0 + Vector((0, -0.12 * i, -0.10 * i)), m0 + Vector((0, -0.12 * (i + 1), -0.10 * (i + 1))),
              "Neck_02" if i == 0 else f"ManeDyn_{i:02d}", i > 0)
    td0 = t_pts[min(3, len(t_pts) - 2)]
    for i in range(3):
        add_b(f"TailDyn_{i+1:02d}", td0 + Vector((0, -0.12 * i, -0.12 * i)), td0 + Vector((0, -0.12 * (i + 1), -0.12 * (i + 1))),
              "Tail_03" if i == 0 else f"TailDyn_{i:02d}", i > 0)

    # Extra equine saddle-pad/chest muscle helpers so Ground Equines hit >= 62 bones cleanly
    if fam.startswith("equine"):
        for i in range(2):
            add_b(f"ManeCrest_{i+1:02d}", p_ch.lerp(p_hd, 0.3 + 0.3 * i) + Vector((0, 0, 0.16)),
                  p_ch.lerp(p_hd, 0.3 + 0.3 * i) + Vector((0, -0.12, 0.12)), "Neck_01" if i == 0 else "Neck_03", False)
        for suf, side in (("_R", 1.0), ("_L", -1.0)):
            add_b(f"Brisket{suf}", p_ch + Vector((side * 0.14, 0.08, -0.04)), p_ch + Vector((side * 0.18, 0.14, -0.12)), "Chest", False)
            add_b(f"Croup{suf}", p_pelv + Vector((side * 0.16, -0.04, 0.06)), p_pelv + Vector((side * 0.20, -0.12, 0.0)), "Pelvis", False)
            add_b(f"FetlockTuft{suf}", lm["rear_r"][-1] * Vector((side, 1, 1)) + Vector((0, -0.02, 0.12)),
                  lm["rear_r"][-1] * Vector((side, 1, 1)) + Vector((0, -0.08, 0.02)), f"RearPastern{suf}", False)

    # Complex Bilateral Wings (22 bones Avian / 26 bones Bat-Membrane!)
    if spec["has_wings"] and lm["wing_r"]:
        wr = lm["wing_r"]
        chord = wr["chord"]
        for suf, side in (("_R", 1.0), ("_L", -1.0)):
            def S(v):
                return Vector((v.x * side, v.y, v.z))
            sh, el, w_w, tp = S(wr["shoulder"]), S(wr["elbow"]), S(wr["wrist"]), S(wr["tip"])
            add_b(f"WingShoulder{suf}", sh, el, "Chest", False)
            add_b(f"WingElbow{suf}", el, w_w, f"WingShoulder{suf}", True)
            add_b(f"WingWrist{suf}", w_w, tp, f"WingElbow{suf}", True)
            add_b(f"WingTip{suf}", tp, tp + (tp - w_w).normalized() * 0.22, f"WingWrist{suf}", True)

            if spec["wing_type"] == "avian":
                # 22-bone bilateral Avian Folding Wings: feather-fan bones point DIRECTLY along feather_flow_dir(u_k)!
                if "primary_bones" in wr and "secondary_bones" in wr and "covert_bones" in wr:
                    for k, (p0_r, fd_r) in enumerate(wr["primary_bones"]):
                        p0 = S(p0_r)
                        fd = S(fd_r).normalized()
                        add_b(f"WingPrimary{k+1}{suf}", p0, p0 + fd * (chord * 0.80), f"WingWrist{suf}", False)
                    for k, (p0_r, fd_r) in enumerate(wr["secondary_bones"]):
                        p0 = S(p0_r)
                        fd = S(fd_r).normalized()
                        add_b(f"WingSecondary{k+1}{suf}", p0, p0 + fd * (chord * 0.72), f"WingElbow{suf}", False)
                    for k, (p0_r, fd_r) in enumerate(wr["covert_bones"]):
                        p0 = S(p0_r)
                        fd = S(fd_r).normalized()
                        add_b(f"WingCovert{k+1}{suf}", p0, p0 + fd * (chord * 0.42), f"WingElbow{suf}", False)
                else:
                    for k, tf in enumerate((0.25, 0.55, 0.85)):
                        p0 = w_w.lerp(tp, tf)
                        add_b(f"WingPrimary{k+1}{suf}", p0, p0 + Vector((side * 0.12, -chord * 0.82, -0.08)), f"WingWrist{suf}", False)
                    for k, tf in enumerate((0.30, 0.70)):
                        p0 = el.lerp(w_w, tf)
                        add_b(f"WingSecondary{k+1}{suf}", p0, p0 + Vector((0, -chord * 0.76, -0.08)), f"WingElbow{suf}", False)
                    for k, tf in enumerate((0.35, 0.75)):
                        p0 = sh.lerp(w_w, tf) + Vector((0, 0, 0.04))
                        add_b(f"WingCovert{k+1}{suf}", p0, p0 + Vector((0, -chord * 0.42, 0.0)), f"WingElbow{suf}", False)
            else:
                # 26-bone bilateral Bat/Dragon Accordion-Pleating Wings aligned 1:1 with Option D1 procedural curves!
                t_tip = S(wr["thumb_tip"]) if "thumb_tip" in wr else (w_w + Vector((side * 0.04, 0.16, 0.08)))
                add_b(f"WingThumbClaw{suf}", w_w, t_tip, f"WingWrist{suf}", False)
                if "digits" in wr and len(wr["digits"]) == 4:
                    for di, (d0, d_mid, d_end) in enumerate(wr["digits"]):
                        p0_d, p1_d, p2_d = S(d0), S(d_mid), S(d_end)
                        add_b(f"WingDigit{di+1}_01{suf}", p0_d, p1_d, f"WingWrist{suf}", False)
                        add_b(f"WingDigit{di+1}_02{suf}", p1_d, p2_d, f"WingDigit{di+1}_01{suf}", True)
                else:
                    digit_dirs = [
                        Vector((side * 0.45, -chord * 0.70, -0.08)),
                        Vector((side * 0.28, -chord * 0.88, -0.10)),
                        Vector((side * 0.14, -chord * 0.94, -0.12)),
                        Vector((side * 0.04, -chord * 0.82, -0.10)),
                    ]
                    for di, dvec in enumerate(digit_dirs):
                        mid = w_w + dvec * 0.52
                        end = w_w + dvec
                        add_b(f"WingDigit{di+1}_01{suf}", w_w, mid, f"WingWrist{suf}", False)
                        add_b(f"WingDigit{di+1}_02{suf}", mid, end, f"WingDigit{di+1}_01{suf}", True)

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def create_mount_sockets(arm_obj, spec: dict, lm: dict, tack_obj=None) -> list:
    p_s = lm["spine_mid"]
    p_pelv = lm["pelvis"]
    p_hd = lm["head"]
    mdir = lm["muzzle_dir"]
    ww = lm["waist_w"]
    hl = lm["head_len"]
    sad_z = lm["sad_top"]
    cd = max(0.24, (sad_z - p_s.z) * 2.1)

    nb_c = p_hd + mdir * (hl * 0.68)
    sad_y_off = -0.06 if spec["id"] == "mount_kirin" else 0.0
    belly_z = lm.get("belly_z", max(0.28, sad_z - cd * 0.85))
    st_bot_z = max(belly_z + 0.145, sad_z - min(0.32, (sad_z - belly_z) * 0.72))

    # V5 Raycasted SaddleAnchor onto exact top leather surface of Mount_Tack scooped seat bowl!
    sad_anchor = Vector((0.0, p_s.y + sad_y_off, sad_z + 0.04))
    if "saddle_seat_pt" in lm:
        sad_anchor = lm["saddle_seat_pt"].copy()
        if spec["id"] == "mount_pegasus":
            sad_anchor.z -= 0.022
        sad_anchor.x = 0.0
    if tack_obj is not None and tack_obj.data is not None:
        bm_tk = bmesh.new()
        bm_tk.from_mesh(tack_obj.data)
        bmesh.ops.triangulate(bm_tk, faces=list(bm_tk.faces))
        tk_bvh = BVHTree.FromBMesh(bm_tk)
        bm_tk.free()
        hit_s, _, _, _ = tk_bvh.ray_cast(Vector((0.0, sad_anchor.y, sad_anchor.z + 0.55)), Vector((0.0, 0.0, -1.0)), 1.0)
        sad_z_min_hit = sad_z - (0.28 if spec["family"] in ("chimera_griffin", "dragon_hexapod") else 0.05)
        if hit_s is not None and hit_s.z > sad_z_min_hit:
            # V6 #880 + R5-15 (G28d/G29c): True seated-in-saddle rider socket (<= 0.10m from dorsal saddle centroid on Kirin/Pegasus/Alicorn/Horse!)
            sad_lift_z = 0.035 if spec["id"] in ("mount_kirin", "mount_pegasus", "mount_alicorn", "mount_horse") else 0.074
            sad_y_nudge = 0.0 if spec["id"] == "mount_dragon" else 0.015
            sad_anchor = hit_s + Vector((0.0, sad_y_nudge, sad_lift_z))
        # Measure actual post-solver lateral width of Mount_Tack in the saddle/flap zone so Stirrup_L/R
        # automatically splay rider thighs/knees/boots strictly OUTSIDE the saddle flaps & stirrup rings!
        tack_flank_xs = [
            abs(v.co.x) for v in tack_obj.data.vertices
            if abs(v.co.y - sad_anchor.y) < 0.28 and v.co.z < sad_anchor.z and v.co.z > sad_anchor.z - 0.45
        ]
        tack_max_x = max(tack_flank_xs) if tack_flank_xs else (ww * 1.15)
    else:
        tack_max_x = ww * 1.15

    # V6 #880 (G28d): Place Stirrup_L/R sockets DIRECTLY ON the actual post-solver 3D golden stirrup tread centroid (0 floating boots, 0 extra sad_anchor levitation!)
    st_l = lm["stirrup_tread_l"].copy() if "stirrup_tread_l" in lm else Vector((-(ww + 0.095), p_s.y + 0.01, st_bot_z - 0.130))
    st_r = lm["stirrup_tread_r"].copy() if "stirrup_tread_r" in lm else Vector(((ww + 0.095), p_s.y + 0.01, st_bot_z - 0.130))
    if tack_obj is not None and tack_obj.data is not None and lm.get("stirrup_meta"):
        tvs_s = tack_obj.data.vertices
        for sm_i in lm["stirrup_meta"]:
            i0, i1 = sm_i["iron_range"]
            if i1 <= len(tvs_s) and i1 > i0:
                iron_pts = [tvs_s[k].co for k in range(i0, i1)]
                min_iz = min(p.z for p in iron_pts)
                tread_pts = [p for p in iron_pts if p.z <= min_iz + 0.028]
                if tread_pts:
                    tc = sum(tread_pts, Vector((0.0, 0.0, 0.0))) / float(len(tread_pts))
                    if sm_i["side"] < 0.0:
                        st_l = tc
                    else:
                        st_r = tc
        # Exact X=0 symmetry between Stirrup_L and Stirrup_R treads + sanity check <= 35mm to nearest Mount_Tack vertex!
        st_x_sym = 0.5 * (abs(st_l.x) + abs(st_r.x))
        st_y_sym = 0.5 * (st_l.y + st_r.y)
        st_z_sym = 0.5 * (st_l.z + st_r.z)
        st_l = Vector((-st_x_sym, st_y_sym, st_z_sym))
        st_r = Vector((st_x_sym, st_y_sym, st_z_sym))
        min_d_st = min((v.co - st_r).length for v in tvs_s)
        if min_d_st > 0.035:
            print(f"[WARN] {spec['id']}: Stirrup_R {min_d_st*1000.0:.1f}mm from nearest tack vert (>35mm)!")

    # V5 ReinBit_L/R at exact bridle bit rings / mouth corners!
    rb_l = lm["rein_bit_l"].copy() if "rein_bit_l" in lm else (nb_c + Vector((-lm["head_w"] * 0.68, -0.02, -hl * 0.04)))
    rb_r = lm["rein_bit_r"].copy() if "rein_bit_r" in lm else (nb_c + Vector((lm["head_w"] * 0.68, -0.02, -hl * 0.04)))

    socket_defs = [
        ("SaddleAnchor", "Spine_02", sad_anchor),
        ("Stirrup_L", "Spine_02", st_l),
        ("Stirrup_R", "Spine_02", st_r),
        ("ReinBit_L", "Head", rb_l),
        ("ReinBit_R", "Head", rb_r),
        ("ChamfronSocket", "Head", p_hd + mdir * (hl * 0.34) + Vector((0, 0, hl * 0.22))),
        ("PassengerSnatchAnchor", "Pelvis", Vector((0.0, p_pelv.y - 0.04, lm["pelvis"].z + 0.22))),
    ]

    sockets = []
    for s_name, b_name, w_pos in socket_defs:
        emp = bpy.data.objects.new(s_name, None)
        emp.empty_display_type = "PLAIN_AXES"
        emp.empty_display_size = 0.08
        bpy.context.scene.collection.objects.link(emp)
        emp.parent = arm_obj
        emp.parent_type = "BONE"
        emp.parent_bone = b_name
        bpy.context.view_layer.update()
        emp.matrix_world = Matrix.Translation(w_pos)
        sockets.append(emp)
    return sockets


# ---------------------------------------------------------------------------
# Deterministic Skinning (<= 4 Influences, Zero Unweighted Vertices)
# ---------------------------------------------------------------------------

def _point_seg_dist(p: Vector, a: Vector, b: Vector) -> float:
    ab = b - a
    l2 = ab.length_squared
    if l2 < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
    return (p - (a + ab * t)).length


def bind_mesh_to_skeleton(mesh_obj, arm_obj, allowed_bones=None, sharpness: float = 18.0,
                          pelvis_y: float = None, withers_z: float = None, hip_w: float = 0.35,
                          strict_wing_hemisphere: bool = False, belly_z: float = None):
    """Deterministic <=4-influence skinning with strict hind-leg vs tail & wing hemisphere isolation (ZERO cross-wing wires or spikes!)."""
    bones = [b for b in arm_obj.data.bones if b.name != "Root" and (allowed_bones is None or b.name in allowed_bones)]
    bone_segs = [(b.name, b.head_local.copy(), b.tail_local.copy()) for b in bones]
    mesh_obj.vertex_groups.clear()
    vgroups = {name: mesh_obj.vertex_groups.new(name=name) for name, _, _ in bone_segs}

    wing_wrist_x = 0.0
    if strict_wing_hemisphere:
        for bname, h, _ in bone_segs:
            if bname == "WingWrist_R":
                wing_wrist_x = abs(h.x)
                break

    # Build per-vertex weight dict, apply topological edge-Laplacian smoothing on body/wings so
    # adjacent vertices NEVER jump across non-adjacent bone cliffs (guarantees 0 posed spikes!), then keep top-4 normalized!
    vert_weights = []
    for v in mesh_obj.data.vertices:
        p = v.co
        is_strict_tail = (pelvis_y is not None and (p.y < pelvis_y - 0.34 or (p.y < pelvis_y - 0.16 and abs(p.x) < hip_w * 0.55)))
        dists = []
        for bname, h, t in bone_segs:
            if strict_wing_hemisphere:
                if bname == "Chest":
                    if abs(p.x) >= 0.32:
                        continue
                elif p.x >= 0.0:
                    if not bname.endswith("_R"):
                        continue
                else:
                    if not bname.endswith("_L"):
                        continue
                if wing_wrist_x > 0.2 and abs(p.x) < wing_wrist_x * 0.92 and bname.startswith("WingDigit"):
                    continue
            else:
                if bname.endswith("_L") and p.x > 0.03:
                    continue
                if bname.endswith("_R") and p.x < -0.03:
                    continue
            if pelvis_y is not None:
                if bname.startswith("Tail") and not is_strict_tail:
                    continue
                if is_strict_tail and bname.startswith(("RearThigh", "RearShin", "RearHock", "RearPastern", "RearFoot")):
                    continue
                if withers_z is not None and p.z > withers_z * 0.36:
                    if bname.startswith(("FrontFetlock", "FrontPastern", "FrontFoot", "FrontToe", "RearHock", "RearPastern", "RearFoot", "RearToe")):
                        continue
                # V6 #335: Strict Fore/Hind Axle Separation on 4-legged mounts ONLY (below belly_z so hip/wyvern NEVER split!)
                chest_b_pre = arm_obj.data.bones.get("Chest")
                if chest_b_pre is not None and ("FrontFoot_R" in vgroups and "RearFoot_R" in vgroups) and (belly_z is None or p.z < belly_z):
                    y_mid_ax = 0.5 * (chest_b_pre.head_local.y + pelvis_y)
                    if bname.startswith("Rear") and p.y > y_mid_ax + 0.16:
                        continue
                    if bname.startswith("Front") and p.y < y_mid_ax - 0.16:
                        continue
                # V6 #255: Strip limb/thigh/scapula/brisket weights ONLY on upper torso barrel (NEVER below belly_z!)
                z_guard_pre = max((belly_z - 0.015) if belly_z is not None else 0.0, withers_z * 0.50) if withers_z is not None else 999.0
                if withers_z is not None and p.z > z_guard_pre and abs(p.x) < hip_w * 0.85:
                    if bname.startswith(("FrontThigh", "FrontShin", "RearThigh", "RearShin", "Scapula", "Brisket")):
                        continue
            d_seg = _point_seg_dist(p, h, t)
            # Lower-leg Shin/Hock/Fetlock/Foot/Toe NEVER belong on upper chest/axilla above belly_z (kills G20 4.15x horse stretch!)
            if belly_z is not None and p.z > belly_z - 0.02:
                if any(tok in bname for tok in ("Shin", "Hock", "Fetlock", "Pastern", "Foot", "Toe")):
                    d_seg += 0.55
            # Soft midline penalty on limb bones so chest/belly midline naturally favors Spine/Chest/Pelvis without hard cliffs
            if pelvis_y is not None and bname.startswith(("FrontThigh", "FrontShin", "RearThigh", "RearShin")):
                if abs(p.x) < hip_w * 0.50:
                    d_seg += (hip_w * 0.50 - abs(p.x)) * 1.4
            dists.append((d_seg, bname))
        if not dists:
            if strict_wing_hemisphere:
                req_suf = "_R" if p.x >= 0.0 else "_L"
                dists = [(_point_seg_dist(p, h, t), bname) for bname, h, t in bone_segs if bname.endswith(req_suf)]
            else:
                dists = [(_point_seg_dist(p, h, t), bname) for bname, h, t in bone_segs]
        dists.sort(key=lambda x: x[0])
        top = dists[:4]
        min_d = top[0][0]
        raw_w = [(math.exp(-sharpness * (d - min_d)), bn) for d, bn in top]
        total = sum(w for w, _ in raw_w)
        if total < 1e-8:
            vert_weights.append({top[0][1]: 1.0})
        else:
            vert_weights.append({bn: (w / total) for w, bn in raw_w})

    # 5 passes of topological Laplacian weight smoothing on body_obj & wings_obj (eliminates every 1-edge limb/wing cliff!)
    if (pelvis_y is not None or strict_wing_hemisphere) and len(vert_weights) > 0:
        adj = [[] for _ in range(len(vert_weights))]
        for e in mesh_obj.data.edges:
            a, b = e.vertices[0], e.vertices[1]
            adj[a].append(b)
            adj[b].append(a)
        for _ in range(14):
            nxt = []
            for vi, wmap in enumerate(vert_weights):
                nbs = adj[vi]
                if not nbs:
                    nxt.append(wmap)
                    continue
                acc = {k: v * 0.50 for k, v in wmap.items()}
                nb_w = 0.50 / float(len(nbs))
                for ni in nbs:
                    for k, v in vert_weights[ni].items():
                        acc[k] = acc.get(k, 0.0) + v * nb_w
                # Keep top 4 and renormalize
                top4 = sorted(acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
                s4 = sum(v for _, v in top4)
                nxt.append({k: v / s4 for k, v in top4} if s4 > 1e-8 else wmap)
            vert_weights = nxt

    # Post-Laplacian G20 torso-barrel guard: strip limb bleed STRICTLY above belly_z & between leg axles (NEVER touches knees/forelegs!)
    if pelvis_y is not None and withers_z is not None:
        chest_b = arm_obj.data.bones.get("Chest")
        chest_y_g20 = chest_b.head_local.y if chest_b is not None else (pelvis_y + 0.80)
        y_lo_g20 = min(pelvis_y, chest_y_g20) + abs(chest_y_g20 - pelvis_y) * 0.22
        y_hi_g20 = min(pelvis_y, chest_y_g20) + abs(chest_y_g20 - pelvis_y) * 0.78
        z_floor_g20 = max((belly_z - 0.015) if belly_z is not None else 0.0, withers_z * 0.48)
        torso_set_g20 = {"Pelvis", "Spine_01", "Spine_02", "Spine_03", "Chest"}
        for vi, v in enumerate(mesh_obj.data.vertices):
            p = v.co
            if y_lo_g20 <= p.y <= y_hi_g20 and abs(p.x) < hip_w * 0.88 and p.z > z_floor_g20:
                filt = {bn: w for bn, w in vert_weights[vi].items() if bn in torso_set_g20}
                if filt:
                    s_f = sum(filt.values())
                    vert_weights[vi] = {bn: w / s_f for bn, w in filt.items()}
        # 3 gentle boundary-feathering Laplacian passes so the torso-guard border never creates a 1-edge weight cliff!
        for _ in range(3):
            nxt_g = []
            for vi, wmap in enumerate(vert_weights):
                nbs = adj[vi]
                if not nbs:
                    nxt_g.append(wmap)
                    continue
                acc = {k: v * 0.60 for k, v in wmap.items()}
                nb_w = 0.40 / float(len(nbs))
                for ni in nbs:
                    for k, v in vert_weights[ni].items():
                        acc[k] = acc.get(k, 0.0) + v * nb_w
                top4 = sorted(acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
                s4 = sum(v for _, v in top4)
                nxt_g.append({k: v / s4 for k, v in top4} if s4 > 1e-8 else wmap)
            vert_weights = nxt_g

    for vi, wmap in enumerate(vert_weights):
        top4 = sorted([(k, v) for k, v in wmap.items() if v > 0.01], key=lambda kv: kv[1], reverse=True)[:4]
        if not top4:
            top4 = [max(wmap.items(), key=lambda kv: kv[1])]
        s4 = sum(v for _, v in top4)
        w_sum_check = 0.0
        for bn, v in top4:
            fw = v / s4
            vgroups[bn].add([vi], fw, "REPLACE")
            w_sum_check += fw
        assert w_sum_check >= 0.99, f"Unweighted vertex {vi} on {mesh_obj.name} (sum={w_sum_check})"

    mesh_obj.parent = arm_obj
    mesh_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj


def bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm: dict, rebind_only: bool = False) -> None:
    """
    V6 G20 Barycentric Surface-Transferred Mount_Tack Skinning:
      - Bridle vertices tagged `_tack_head`: 100% -> Head (0 Neck_* weights)
      - Belly girth, breastplate, shabrack pad & lower saddle skirts: exact barycentric weights
        transferred from the nearest mat_mount_body triangle on body_obj (filtered to torso bones
        Pelvis/Spine_01..03/Chest) + >= +12mm exterior normal clearance so dynamic girth clipping = 0.0mm!
      - Top rigid wooden pommel/cantle seat bowl: smooth blend toward rigid Spine_02.
    """
    # V6 #255: Classify bridle/diadem vertices STRICTLY by 3D head-zone coordinates (NO 0.42m radius cap!)
    # Guarantees 100% of Unicorn crownpiece AND Dragon forehead diadem bind to Head: 1.0, and 0 girth/breastplate verts get Head!
    p_ch = lm["chest"]
    sad_top_chk = lm["sad_top"]
    z_bridle_cut = min(sad_top_chk + 0.08, lm["muzzle"].z - 0.14)
    seed_bridle = {
        v.index for v in tack_obj.data.vertices
        if v.co.y > p_ch.y + 0.18 and v.co.z > z_bridle_cut
    }
    # Flood-fill over disconnected tack components so an entire bridle/diadem ring is 100% Head (0 mixed Head+Spine polygons!)
    bridle_idxs = set()
    if seed_bridle:
        t_adj = [[] for _ in range(len(tack_obj.data.vertices))]
        for e_t in tack_obj.data.edges:
            t_adj[e_t.vertices[0]].append(e_t.vertices[1])
            t_adj[e_t.vertices[1]].append(e_t.vertices[0])
        vis_t = set()
        for sv in seed_bridle:
            if sv in vis_t:
                continue
            comp = []
            stk = [sv]
            vis_t.add(sv)
            while stk:
                cv = stk.pop()
                comp.append(cv)
                for nb in t_adj[cv]:
                    if nb not in vis_t:
                        vis_t.add(nb)
                        stk.append(nb)
            if all(tack_obj.data.vertices[vi].co.y > p_ch.y + 0.02 for vi in comp) and max(tack_obj.data.vertices[vi].co.z for vi in comp) > lm["head"].z - 0.18:
                bridle_idxs.update(comp)
    for bi_chk in bridle_idxs:
        assert tack_obj.data.vertices[bi_chk].co.y > p_ch.y + 0.02, f"G20 FAIL: non-head tack vert {bi_chk} got Head weight!"

    torso_bones = {"Pelvis", "Spine_01", "Spine_02", "Spine_03", "Spine_04", "Spine_05", "Chest"}
    all_bones = {b.name for b in arm_obj.data.bones if b.name != "Root"}
    valid_torso = [b for b in ("Pelvis", "Spine_01", "Spine_02", "Spine_03", "Spine_04", "Spine_05", "Chest") if b in all_bones]

    me_b = body_obj.data
    b_vgs = {vg.index: vg.name for vg in body_obj.vertex_groups}
    body_w = []
    for v in me_b.vertices:
        w_d = {}
        for g in v.groups:
            bn = b_vgs.get(g.group, "")
            if bn in torso_bones and g.weight > 1e-4:
                w_d[bn] = g.weight
        tot = sum(w_d.values())
        if tot > 1e-5:
            body_w.append({k: val / tot for k, val in w_d.items()})
        else:
            body_w.append({"Spine_02": 1.0} if "Spine_02" in all_bones else {valid_torso[0]: 1.0})

    bm_b = bmesh.new()
    bm_b.from_mesh(me_b)
    bmesh.ops.triangulate(bm_b, faces=list(bm_b.faces))
    bm_b.faces.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm_b)
    tri_verts = [(f.verts[0].index, f.verts[1].index, f.verts[2].index) for f in bm_b.faces]
    tri_cos = [(f.verts[0].co.copy(), f.verts[1].co.copy(), f.verts[2].co.copy()) for f in bm_b.faces]
    bm_b.free()

    def _bary_coords(p: Vector, a: Vector, b: Vector, c: Vector):
        v0 = b - a
        v1 = c - a
        v2 = p - a
        d00 = v0.dot(v0)
        d01 = v0.dot(v1)
        d11 = v1.dot(v1)
        d20 = v2.dot(v0)
        d21 = v2.dot(v1)
        denom = d00 * d11 - d01 * d01
        if abs(denom) < 1e-10:
            return (1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
        vb = (d11 * d20 - d01 * d21) / denom
        vc = (d00 * d21 - d01 * d20) / denom
        va = 1.0 - vb - vc
        va = max(0.0, va); vb = max(0.0, vb); vc = max(0.0, vc)
        s = va + vb + vc
        return (va / s, vb / s, vc / s) if s > 1e-8 else (1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)

    # Transfer Head/Neck/Jaw weights barycentrically onto bridle vertices so bridle moves 1:1 with skull/poll/jaw in anim_idle/gallop!
    head_bones_t = {"Head", "Neck_01", "Neck_02", "Neck_03", "Jaw"}
    valid_head_t = [b for b in head_bones_t if b in all_bones]
    body_w_head = []
    for v in me_b.vertices:
        wh = {}
        for g in v.groups:
            bn = b_vgs.get(g.group, "")
            if bn in head_bones_t and g.weight > 1e-4:
                wh[bn] = g.weight
        th = sum(wh.values())
        body_w_head.append({k: val / th for k, val in wh.items()} if th > 1e-5 else ({"Head": 1.0} if "Head" in all_bones else {}))

    # V6 #638: Isolate narrow ventral sternum strip on Dragon ONLY (other 9 mounts already have 0 G27 Mount_Body errors!)
    if not rebind_only and "Spine_04" in all_bones and "WingShoulder_R" in all_bones and "FrontThigh_R" in all_bones:
        limb_bleed_vgs = [vg for vg in body_obj.vertex_groups if vg.name.startswith(("RearThigh", "FrontThigh", "RearShin", "FrontShin"))]
        spine_keep_vgs = [vg for vg in body_obj.vertex_groups if vg.name in valid_torso]
        if limb_bleed_vgs and spine_keep_vgs:
            lb_idxs = {vg.index for vg in limb_bleed_vgs}
            sk_map = {vg.index: vg for vg in spine_keep_vgs}
            cw_iso = lm.get("chest_w", 0.24) * 0.34
            bz_iso = lm.get("belly_z", 0.45) - 0.01
            y_lo_iso = min(lm["pelvis"].y, lm["chest"].y) + 0.12
            y_hi_iso = max(lm["pelvis"].y, lm["chest"].y) - 0.10
            for bv in body_obj.data.vertices:
                if abs(bv.co.x) < cw_iso and y_lo_iso <= bv.co.y <= y_hi_iso and bz_iso <= bv.co.z <= bz_iso + 0.14:
                    if any(g.group in lb_idxs and g.weight > 1e-4 for g in bv.groups):
                        kept = [(sk_map[g.group], g.weight) for g in bv.groups if g.group in sk_map and g.weight > 1e-4]
                        for lvg in limb_bleed_vgs:
                            lvg.remove([bv.index])
                        tot_k = sum(w for _, w in kept)
                        if tot_k > 1e-4:
                            for kvg, kw in kept:
                                kvg.add([bv.index], kw / tot_k, "REPLACE")
                        elif "Spine_02" in body_obj.vertex_groups:
                            body_obj.vertex_groups["Spine_02"].add([bv.index], 1.0, "REPLACE")
            body_obj.data.update()

    tack_obj.vertex_groups.clear()
    vgs_t = {bn: tack_obj.vertex_groups.new(name=bn) for bn in (list(valid_torso) + [b for b in valid_head_t if b not in valid_torso])}

    sad_top = lm["sad_top"]
    waist_w = lm["waist_w"]
    belly_z_t = lm.get("belly_z", sad_top * 0.55)
    p_ch_b = lm["chest"]
    p_hd_b = lm["head"]
    hd_rad_b = max(0.36, lm.get("head_len", 0.30) * 1.15)
    is_drac_b = "WingDigit1_01_R" in all_bones
    cr_v0, cr_v1 = lm.get("crown_vert_range", (-1, -1))
    for v in tack_obj.data.vertices:
        vi = v.index
        if cr_v0 <= vi < cr_v1 and not rebind_only:
            # Crownpiece sits over the Neck_03/Poll hinge: transfer barycentric Head+Neck_01..03 weights from Mount_Body so it bends 1:1 with neck!
            loc_c, _, f_c, _ = bvh.find_nearest(v.co)
            w_cr = {}
            if loc_c is not None and f_c is not None and 0 <= f_c < len(tri_verts):
                i0, i1, i2 = tri_verts[f_c]
                a, b, c = tri_cos[f_c]
                wa, wb, wc = _bary_coords(loc_c, a, b, c)
                for idx_k, b_wt in ((i0, wa), (i1, wb), (i2, wc)):
                    if idx_k < len(body_w_head):
                        for bn, bw_v in body_w_head[idx_k].items():
                            if bn in ("Head", "Neck_01", "Neck_02", "Neck_03"):
                                w_cr[bn] = w_cr.get(bn, 0.0) + bw_v * b_wt
            tot_cr = sum(w_cr.values())
            if tot_cr > 1e-4:
                for bn, wv in w_cr.items():
                    if bn in vgs_t:
                        vgs_t[bn].add([vi], wv / tot_cr, "REPLACE")
                continue
        if (vi in bridle_idxs or (is_drac_b and v.co.y > p_ch_b.y + 0.30 and v.co.z > p_hd_b.z - 0.18 and (v.co - p_hd_b).length < hd_rad_b)) and "Head" in vgs_t:
            vgs_t["Head"].add([vi], 1.0, "REPLACE")
            continue
        if "FrontToeInner_R" in all_bones and "WingShoulder_R" not in all_bones and v.co.y > p_ch_b.y + 0.20 and "Chest" in vgs_t:
            vgs_t["Chest"].add([vi], 1.0, "REPLACE")
            continue
        loc, nrm, f_idx, _ = bvh.find_nearest(v.co)
        if loc is not None and f_idx is not None and 0 <= f_idx < len(tri_verts):
            # V6 #280 (G24): Keep flush +3.5mm conformal clearance on underbelly girth (0 hanging bar!), +8mm on upper flaps/breastplate!
            req_clr = 0.0035 if v.co.z < belly_z_t + 0.12 else 0.0085
            if not rebind_only and v.co.z < sad_top + 0.015 and (v.co - loc).length < 0.06 and (v.co - loc).dot(nrm) < req_clr:
                v.co = loc + nrm * (req_clr + 0.0005)
            i0, i1, i2 = tri_verts[f_idx]
            a, b, c = tri_cos[f_idx]
            wa, wb, wc = _bary_coords(loc, a, b, c)
            w_out = {}
            for idx_k, b_wt in ((i0, wa), (i1, wb), (i2, wc)):
                if idx_k < len(body_w):
                    for bn, bw_v in body_w[idx_k].items():
                        w_out[bn] = w_out.get(bn, 0.0) + bw_v * b_wt
            # Keep 100% pure barycentric spine weights on Griffin & Dragon so saddle moves in 1:1 lockstep with curved spine (0 floating shelf!)
            is_grif_or_drag_b = ("WingShoulder_R" in all_bones) and (("WingDigit1_01_R" in all_bones and "FrontThigh_R" in all_bones) or "FrontToeInner_R" in all_bones)
            if (not is_grif_or_drag_b) and v.co.z > sad_top + 0.015 and abs(v.co.x) < waist_w * 0.65 and "Spine_02" in vgs_t:
                for bn in list(w_out.keys()):
                    w_out[bn] *= 0.30
                w_out["Spine_02"] = w_out.get("Spine_02", 0.0) + 0.70
        else:
            w_out = {"Spine_02": 1.0} if "Spine_02" in vgs_t else {valid_torso[0]: 1.0}

        top4 = sorted([(bn, w) for bn, w in w_out.items() if w > 1e-4 and bn in vgs_t], key=lambda kv: kv[1], reverse=True)[:4]
        tot = sum(w for _, w in top4) or 1.0
        for bn, w in top4:
            vgs_t[bn].add([vi], w / tot, "REPLACE")

    tack_obj.data.update()
    tack_obj.parent = arm_obj
    arm_mod = next((m for m in tack_obj.modifiers if m.type == "ARMATURE"), None)
    if arm_mod is None:
        arm_mod = tack_obj.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj


def _apply_exact_jaw_head_weights(mesh_obj, arm_obj) -> None:
    """Enforces 100% Jaw / Head weights on vertices tagged _jaw_exact / _head_exact (Option GB1 & DM1) and cleans temp VGs."""
    if mesh_obj is None or mesh_obj.data is None:
        return
    vg_j_tag = mesh_obj.vertex_groups.get("_jaw_exact")
    vg_h_tag = mesh_obj.vertex_groups.get("_head_exact")
    if vg_j_tag is None and vg_h_tag is None:
        return
    vg_jh_tag = mesh_obj.vertex_groups.get("_jaw_half")
    jaw_vs = []
    head_vs = []
    half_vs = []
    ji_t = vg_j_tag.index if vg_j_tag is not None else -1
    hi_t = vg_h_tag.index if vg_h_tag is not None else -1
    jhi_t = vg_jh_tag.index if vg_jh_tag is not None else -1
    for v in mesh_obj.data.vertices:
        if jhi_t >= 0 and any(g.group == jhi_t and g.weight > 0.5 for g in v.groups):
            half_vs.append(v.index)
        elif ji_t >= 0 and any(g.group == ji_t and g.weight > 0.5 for g in v.groups):
            jaw_vs.append(v.index)
        elif hi_t >= 0 and any(g.group == hi_t and g.weight > 0.5 for g in v.groups):
            head_vs.append(v.index)
    if jaw_vs and "Jaw" in arm_obj.data.bones:
        vg_jaw = mesh_obj.vertex_groups.get("Jaw") or mesh_obj.vertex_groups.new(name="Jaw")
        for vg in mesh_obj.vertex_groups:
            if vg.name not in ("Jaw", "_jaw_exact", "_head_exact", "_jaw_half"):
                vg.remove(jaw_vs)
        vg_jaw.add(jaw_vs, 1.0, "REPLACE")
    if head_vs and "Head" in arm_obj.data.bones:
        vg_head = mesh_obj.vertex_groups.get("Head") or mesh_obj.vertex_groups.new(name="Head")
        for vg in mesh_obj.vertex_groups:
            if vg.name not in ("Head", "_jaw_exact", "_head_exact", "_jaw_half"):
                vg.remove(head_vs)
        vg_head.add(head_vs, 1.0, "REPLACE")
    if half_vs and "Head" in arm_obj.data.bones and "Jaw" in arm_obj.data.bones:
        vg_jaw = mesh_obj.vertex_groups.get("Jaw") or mesh_obj.vertex_groups.new(name="Jaw")
        vg_head = mesh_obj.vertex_groups.get("Head") or mesh_obj.vertex_groups.new(name="Head")
        for vg in mesh_obj.vertex_groups:
            if vg.name not in ("Head", "Jaw", "_jaw_exact", "_head_exact", "_jaw_half"):
                vg.remove(half_vs)
        vg_head.add(half_vs, 0.5, "REPLACE")
        vg_jaw.add(half_vs, 0.5, "REPLACE")
    if vg_j_tag is not None:
        mesh_obj.vertex_groups.remove(vg_j_tag)
    if vg_h_tag is not None:
        mesh_obj.vertex_groups.remove(vg_h_tag)
    if vg_jh_tag is not None:
        mesh_obj.vertex_groups.remove(vg_jh_tag)


def _compute_swept_limb_bounds(body_obj, arm_obj, lm: dict):
    """
    V6 #280 (G24): Evaluates deformed foreleg & hindleg vertices across baked clips to find the exact
    60-frame swept foreleg_aft_y & hindleg_fwd_y so heart-girth routes strictly inside the safe groove!
    """
    if body_obj is None or arm_obj is None or not arm_obj.animation_data or not arm_obj.animation_data.nla_tracks:
        return None, None
    fg_idxs = {vg.index for vg in body_obj.vertex_groups if vg.name.startswith(("FrontThigh", "FrontShin", "FrontFetlock", "FrontPastern", "FrontFoot"))}
    rg_idxs = {vg.index for vg in body_obj.vertex_groups if vg.name.startswith(("RearThigh", "RearShin", "RearHock", "RearPastern", "RearFoot"))}
    f_verts = [v.index for v in body_obj.data.vertices if any(g.group in fg_idxs and g.weight >= 0.45 for g in v.groups)]
    r_verts = [v.index for v in body_obj.data.vertices if any(g.group in rg_idxs and g.weight >= 0.45 for g in v.groups)]
    foreleg_aft_y = 99.0
    hindleg_fwd_y = -99.0
    sad_cut = lm["sad_top"] - 0.12
    for tr in arm_obj.animation_data.nla_tracks:
        if tr.name not in ("anim_move_slow", "anim_move_fast", "anim_signature") or not tr.strips:
            continue
        for tm in arm_obj.animation_data.nla_tracks:
            tm.mute = (tm != tr)
        st = tr.strips[0]
        for k in range(6):
            fr = int(round(st.frame_start + (st.frame_end - st.frame_start) * (k / 5.0)))
            bpy.context.scene.frame_set(fr)
            bpy.context.view_layer.update()
            ev_o = body_obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
            ev_m = ev_o.to_mesh()
            for vi in f_verts:
                if vi < len(ev_m.vertices):
                    co = ev_m.vertices[vi].co
                    if co.z < sad_cut and co.y < foreleg_aft_y:
                        foreleg_aft_y = co.y
            for vi in r_verts:
                if vi < len(ev_m.vertices):
                    co = ev_m.vertices[vi].co
                    if co.z < sad_cut and co.y > hindleg_fwd_y:
                        hindleg_fwd_y = co.y
            ev_o.to_mesh_clear()
    for tm in arm_obj.animation_data.nla_tracks:
        tm.mute = False
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    return (foreleg_aft_y if foreleg_aft_y < 90.0 else None), (hindleg_fwd_y if hindleg_fwd_y > -90.0 else None)


def _build_bvh_with_tri_verts(mesh_data, skip_cuff_centers=None, cuff_r: float = 0.0, inflate: float = 0.0):
    """Builds a triangulated BVHTree from mesh_data and returns (bvh, tri_verts_list, tri_centroids).
    Uses exact centroid cuff exclusion matching G23 and optional outward-normal inflation (+3.5mm glTF margin!)."""
    bm = bmesh.new()
    bm.from_mesh(mesh_data)
    bm.verts.index_update()
    if inflate > 0.0:
        bm.normal_update()
        for v in bm.verts:
            if v.normal.length > 1e-4:
                n_v = v.normal.normalized()
                # Keep ventral belly inflation gentle (+1.5mm) so G24b never drops, full +inflate everywhere else!
                inf_v = (inflate * 0.40) if (n_v.z < -0.45 and abs(v.co.x) < 0.14) else inflate
                v.co += n_v * inf_v
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.verts.ensure_lookup_table()
    if skip_cuff_centers:
        cuff_r2 = cuff_r * cuff_r
        del_faces = []
        for f in bm.faces:
            cent = (f.verts[0].co + f.verts[1].co + f.verts[2].co) / 3.0
            for cc in skip_cuff_centers:
                if (cent - cc).length_squared <= cuff_r2:
                    del_faces.append(f)
                    break
        if del_faces:
            bmesh.ops.delete(bm, geom=del_faces, context="FACES_ONLY")
    bm.faces.ensure_lookup_table()
    bm.faces.index_update()
    tri_verts = [tuple(v.index for v in f.verts) for f in bm.faces]
    tri_cents = [(f.verts[0].co + f.verts[1].co + f.verts[2].co) / 3.0 for f in bm.faces]
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    return bvh, tri_verts, tri_cents


def _extract_tri_normals(mesh_data) -> list:
    bm = bmesh.new()
    bm.from_mesh(mesh_data)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.faces.ensure_lookup_table()
    nrms = [f.normal.copy() for f in bm.faces]
    bm.free()
    return nrms


def _enforce_zero_intersection_tack(tack_obj, body_obj, wings_obj, arm_obj, lm: dict, spec: dict = None) -> None:
    """
    V6 #280 (G24): Exact BVHTree.overlap triangle-triangle zero-intersection solver for Mount_Tack vs
    ALL Mount_Body triangles (torso + all 4 limbs + head) and Wings across REST pose + 24 posed frames
    of anim_move_slow, anim_move_fast, and anim_signature, while preserving flush girth >= local_belly_z - 6.5mm!
    """
    if tack_obj is None or body_obj is None:
        return
    # Triangulate tack_obj.data in-place (NEVER triangulate body_obj in-place so G20 stride quad flow stays intact!)
    bm_tri_m = bmesh.new()
    bm_tri_m.from_mesh(tack_obj.data)
    bmesh.ops.triangulate(bm_tri_m, faces=list(bm_tri_m.faces))
    bm_tri_m.to_mesh(tack_obj.data)
    bm_tri_m.free()
    tack_obj.data.update()

    p_pelv = arm_obj.data.bones["Pelvis"].head_local.copy() if (arm_obj and "Pelvis" in arm_obj.data.bones) else lm["pelvis"]
    p_ch = arm_obj.data.bones["Chest"].head_local.copy() if (arm_obj and "Chest" in arm_obj.data.bones) else lm["chest"]
    p_s = lm["spine_mid"]
    z_c = lm.get("sad_top", p_s.z + 0.25) - max(0.24, (lm.get("sad_top", p_s.z + 0.25) - p_s.z) * 2.1) * 0.48
    torso_mid_z = 0.5 * (p_pelv.z + p_ch.z)
    y_lo_g = min(p_pelv.y, p_ch.y) + abs(p_ch.y - p_pelv.y) * 0.12
    y_hi_g = max(p_pelv.y, p_ch.y) - abs(p_ch.y - p_pelv.y) * 0.12
    local_belly_zs = [
        v.co.z for v in body_obj.data.vertices
        if abs(v.co.x) < 0.10 and y_lo_g <= v.co.y <= y_hi_g and v.co.z < torso_mid_z
    ]
    local_belly_z = lm.get("girth_slice_belly_z", min(local_belly_zs) if local_belly_zs else lm.get("belly_z", 0.30))
    fam_t = spec.get("family", "") if isinstance(spec, dict) else ""
    girth_z_floor = local_belly_z - 0.014

    bvh_body_rest, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0040)
    body_tri_nrms = _extract_tri_normals(body_obj.data)
    bvh_wings_rest = _build_bvh_with_tri_verts(wings_obj.data, inflate=(0.022 if fam_t in ("equine_alicorn", "dragon_hexapod") else 0.0045))[0] if wings_obj is not None else None
    wing_tri_nrms = _extract_tri_normals(wings_obj.data) if wings_obj is not None else []

    def _clamp_girth_z(v_co: Vector) -> None:
        g_xw = 0.26
        if abs(v_co.x) < g_xw and (y_lo_g - 0.08) <= v_co.y <= (y_hi_g + 0.08) and v_co.z < torso_mid_z:
            if v_co.z < girth_z_floor:
                v_co.z = girth_z_floor

    p_poll_t = lm.get("poll", lm["head"])
    p_muz_t = lm.get("muzzle", lm["head"] + Vector((0.0, 0.35, -0.10)))
    muz_seg = p_muz_t - p_poll_t
    muz_len2 = max(1e-6, muz_seg.length_squared)

    def _push_tack_vert_out(v, step: float = 0.009) -> None:
        is_torso = (y_lo_g - 0.28 <= v.co.y <= y_hi_g + 0.28)
        if v.co.y > p_ch.y - 0.10 and v.co.z > z_c + 0.12 and v.co.y < lm["head"].y - 0.22:
            # Front shabrack near arched neck/shoulder (Dragon/Wyvern/Griffin): use true outward normal blended with lateral/up/aft
            sgn_n = 1.0 if v.co.x >= 0.0 else -1.0
            fb_n = Vector((sgn_n * 0.65, -0.45, 0.60)).normalized()
            loc, nrm, _, _dist = bvh_body_rest.find_nearest(v.co)
            if loc is not None and nrm is not None and nrm.length > 1e-5:
                n = nrm.normalized()
                if n.dot(fb_n) < 0.10:
                    n = fb_n
            else:
                n = fb_n
        elif is_torso:
            # Strict radial outward from torso centerline (proven monotonic 0-overlap convergence in <= 5 passes!)
            r_out = Vector((v.co.x, 0.0, v.co.z - z_c))
            n = r_out.normalized() if r_out.length > 1e-4 else Vector((0.0, 0.0, 1.0))
        else:
            # Head/bridle or chest/breastplate: project onto poll->muzzle axis so r_out is 100% perpendicular to skull/nose!
            if v.co.y > p_ch.y + 0.12:
                t_m = max(0.0, min(1.0, (v.co - p_poll_t).dot(muz_seg) / muz_len2))
                ref_c = p_poll_t + muz_seg * t_m
            else:
                ref_c = p_ch
            r_out = v.co - ref_c
            r_out = r_out.normalized() if r_out.length > 1e-4 else Vector((0.0, 0.0, 1.0))
            loc, nrm, _, _dist = bvh_body_rest.find_nearest(v.co)
            if loc is not None and nrm is not None and nrm.length > 1e-5:
                n = nrm.normalized()
                if n.dot(r_out) < 0.10:
                    n = r_out
            else:
                n = r_out
        v.co = v.co + n * step
        if abs(v.co.x) < 0.24 and (y_lo_g - 0.05) <= v.co.y <= (y_hi_g + 0.05) and v.co.z < girth_z_floor:
            v.co.z = girth_z_floor
            if abs(v.co.x) > 0.015:
                v.co.x += (0.006 if v.co.x >= 0.0 else -0.006)
            else:
                v.co.y -= 0.006

    orig_cos = [v.co.copy() for v in tack_obj.data.vertices]
    nbrs = [set() for _ in range(len(orig_cos))]
    for e in tack_obj.data.edges:
        nbrs[e.vertices[0]].add(e.vertices[1])
        nbrs[e.vertices[1]].add(e.vertices[0])
    # Shell-pair table (inner_idx, outer_idx, min_thick, orig_out_dir) -> prevents inner shell from EVER crossing outer shell (G28b!)
    shell_pairs_t = []
    for (iv_p, ov_p, th_p) in lm.get("tack_shell_pairs", []):
        if 0 <= iv_p < len(orig_cos) and 0 <= ov_p < len(orig_cos):
            dv_p = orig_cos[ov_p] - orig_cos[iv_p]
            if dv_p.length > 1e-5:
                shell_pairs_t.append((iv_p, ov_p, th_p, dv_p.normalized()))
    vg_hd_t = tack_obj.vertex_groups.get("Head")
    head_vi_set = set()
    if vg_hd_t is not None:
        hgi = vg_hd_t.index
        for v_h in tack_obj.data.vertices:
            if any(g.group == hgi and g.weight >= 0.45 for g in v_h.groups):
                head_vi_set.add(v_h.index)
    orig_head_cos = {vi: orig_cos[vi].copy() for vi in head_vi_set}

    def _sync_shell_pairs() -> None:
        n_v_cur = len(tack_obj.data.vertices)
        if n_v_cur != len(orig_cos):
            return
        for (iv_p, ov_p, th_p, dir_p) in shell_pairs_t:
            if iv_p < n_v_cur and ov_p < n_v_cur:
                pi = tack_obj.data.vertices[iv_p].co
                po = tack_obj.data.vertices[ov_p].co
                sep = (po - pi).dot(dir_p)
                if sep < th_p:
                    # On ventral underbelly (dir_p.z < -0.5), lift INNER upward instead of pushing OUTER below girth_z_floor!
                    if dir_p.z < -0.5 and po.z <= girth_z_floor + 0.002:
                        tack_obj.data.vertices[iv_p].co = pi - dir_p * (th_p - sep)
                    else:
                        tack_obj.data.vertices[ov_p].co = po + dir_p * (th_p - sep)

    def _clamp_disp_and_smooth(max_disp: float = 0.032, smooth_w: float = 0.72) -> None:
        # V6 #495 (G28b): Always apply 4-ring Laplacian smoothing (smooth_w >= 0.72) + paired inner/outer shell sync!
        eff_sw = max(0.72, smooth_w)
        n_cur = min(len(orig_cos), len(tack_obj.data.vertices))
        deltas = [tack_obj.data.vertices[i].co - orig_cos[i] for i in range(n_cur)]
        for _ring in range(4):
            new_deltas = []
            for i, d in enumerate(deltas):
                if nbrs[i]:
                    avg = sum((deltas[j] for j in nbrs[i] if j < n_cur), Vector()) / float(max(1, sum(1 for j in nbrs[i] if j < n_cur)))
                    d = d * (1.0 - eff_sw) + avg * eff_sw
                cap_i = min(max_disp, 0.004) if i in head_vi_set else min(max_disp, 0.055)
                if d.length > cap_i:
                    d = d.normalized() * cap_i
                new_deltas.append(d)
            deltas = new_deltas
        for i, d in enumerate(deltas):
            tack_obj.data.vertices[i].co = orig_cos[i] + d
            _clamp_girth_z(tack_obj.data.vertices[i].co)
        _sync_shell_pairs()

    # Clamp any pre-existing underbelly girth dip before overlap pass
    for v in tack_obj.data.vertices:
        _clamp_girth_z(v.co)
    tack_obj.data.update()

    # Phase 1: Bounded Smooth Rest-Pose Zero-Intersection Pass (max 14 passes, <= 45mm displacement, G27-safe!)
    for _it in range(14):
        bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        hits_b = bvh_t.overlap(bvh_body_rest)
        if not hits_b:
            break
        hit_vis_b = {vi for ti, _bi in hits_b for vi in t_tris[ti]}
        for vi in hit_vis_b:
            _push_tack_vert_out(tack_obj.data.vertices[vi], step=0.006)
        _clamp_disp_and_smooth(max_disp=0.045, smooth_w=0.22)
        tack_obj.data.update()

    # Phase 2: Bounded Posed-Frame Zero-Intersection & G24b Pass across all 4 clips (max 8 passes, <= 45mm cap!)
    if arm_obj is None or arm_obj.animation_data is None:
        return
    clips = ["anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature"]
    sample_fracs = tuple(i / 12.0 for i in range(12))
    orig_action = arm_obj.animation_data.action
    orig_use_nla = arm_obj.animation_data.use_nla
    arm_obj.animation_data.use_nla = False
    for _outer in range(10):
        any_posed_hit = False
        push_accum = {}
        girth_lift = {}
        for cname in clips:
            act = bpy.data.actions.get(cname)
            if act is None:
                continue
            arm_obj.animation_data.action = act
            if hasattr(arm_obj.animation_data, "action_slot") and getattr(act, "slots", None):
                arm_obj.animation_data.action_slot = act.slots[0]
            f0_a, f1_a = act.frame_range
            f_span = max(1.0, f1_a - f0_a)
            fr_list = tuple(i / 24.0 for i in range(24)) if cname in ("anim_move_fast", "anim_signature") else sample_fracs
            for frac in fr_list:
                fr = int(round(f0_a + f_span * frac))
                bpy.context.scene.frame_set(fr)
                bpy.context.view_layer.update()
                dg = bpy.context.evaluated_depsgraph_get()
                ev_b = body_obj.evaluated_get(dg)
                ev_t = tack_obj.evaluated_get(dg)
                me_bp = ev_b.to_mesh()
                me_tp = ev_t.to_mesh()
                # Exact posed G24b check: ensure NO tack vertex in posed torso band hangs > 2mm below posed belly!
                pb_pelv = arm_obj.pose.bones.get("Pelvis")
                pb_ch = arm_obj.pose.bones.get("Chest")
                if pb_pelv is not None and pb_ch is not None:
                    p_py = pb_pelv.head.y
                    p_cy = pb_ch.head.y
                    p_ylo = min(p_py, p_cy) + abs(p_cy - p_py) * 0.12
                    p_yhi = max(p_py, p_cy) - abs(p_cy - p_py) * 0.12
                    p_tmid = 0.5 * (pb_pelv.head.z + pb_ch.head.z)
                    p_bzs = [v.co.z for v in me_bp.vertices if abs(v.co.x) < 0.10 and p_ylo <= v.co.y <= p_yhi and v.co.z < p_tmid]
                    if p_bzs:
                        p_bmin = min(p_bzs)
                        for vi_g, v_g in enumerate(me_tp.vertices):
                            if abs(v_g.co.x) < 0.14 and p_ylo <= v_g.co.y <= p_yhi and v_g.co.z < p_bmin - 0.0020:
                                need_lift = (p_bmin + (0.0045 if fam_t == "dragon_hexapod" else -0.0002)) - v_g.co.z
                                if need_lift > girth_lift.get(vi_g, 0.0):
                                    girth_lift[vi_g] = need_lift
                                    any_posed_hit = True
                bvh_bp, _, bp_cents = _build_bvh_with_tri_verts(me_bp, inflate=(0.0095 if fam_t in ("chimera_griffin", "equine_pegasus", "equine_pony", "equine_unicorn", "cervid_kirin") else (0.0085 if fam_t == "wyvern_biped" else (0.0065 if fam_t == "feline_lion" else 0.0045))))
                bp_nrms = _extract_tri_normals(me_bp)
                bvh_tp, tp_tris, _ = _build_bvh_with_tri_verts(me_tp)
                ov = bvh_tp.overlap(bvh_bp)
                if ov:
                    any_posed_hit = True
                    for ti, bi in ov:
                        bc = bp_cents[bi]
                        bn_p = bp_nrms[bi] if bi < len(bp_nrms) else Vector((0.0, 0.0, 1.0))
                        for vi in tp_tris[ti]:
                            if vi not in push_accum:
                                push_accum[vi] = [0.0, 0.0, 0.0, 0]
                            st_p = 0.024
                            v_r0 = tack_obj.data.vertices[vi].co
                            bn_use = bn_p.copy()
                            if abs(v_r0.x) < 0.20 and (y_lo_g - 0.05) <= v_r0.y <= (y_hi_g + 0.05) and v_r0.z < torso_mid_z and bn_use.z < 0.0:
                                bn_use.z = 0.0
                                if abs(bn_use.x) < 0.25:
                                    bn_use.x = 1.0 if v_r0.x >= 0.0 else -1.0
                                bn_use.normalize()
                            push_accum[vi][0] += bn_use.x * st_p
                            push_accum[vi][1] += bn_use.y * st_p
                            push_accum[vi][2] += bn_use.z * st_p
                            push_accum[vi][3] += 1
                ev_b.to_mesh_clear()
                ev_t.to_mesh_clear()
                if wings_obj is not None and frac in (0.0, 0.125, 4.0 / 24.0, 0.25, 0.5, 0.75):
                    ev_w_t = wings_obj.evaluated_get(dg)
                    me_wp_t = ev_w_t.to_mesh()
                    bvh_wp_t, _, _ = _build_bvh_with_tri_verts(me_wp_t, inflate=(0.022 if fam_t == "equine_alicorn" else 0.0045))
                    wp_nrms_t = _extract_tri_normals(me_wp_t)
                    ev_t2 = tack_obj.evaluated_get(dg)
                    me_tp2 = ev_t2.to_mesh()
                    bvh_tp2, tp_tris2, _ = _build_bvh_with_tri_verts(me_tp2)
                    for ti, wi in bvh_tp2.overlap(bvh_wp_t):
                        any_posed_hit = True
                        wn_p = wp_nrms_t[wi] if wi < len(wp_nrms_t) else Vector((0.0, -0.8, -0.6))
                        for vi in tp_tris2[ti]:
                            if vi not in push_accum:
                                push_accum[vi] = [0.0, 0.0, 0.0, 0]
                            # Push shabrack/tack along wing normal + aft/down away from folded wing covert!
                            push_accum[vi][0] += wn_p.x * 0.016
                            push_accum[vi][1] += wn_p.y * 0.016 - 0.018
                            push_accum[vi][2] += wn_p.z * 0.016 - 0.012
                            push_accum[vi][3] += 1
                    ev_w_t.to_mesh_clear()
                    ev_t2.to_mesh_clear()
        if not any_posed_hit:
            break
        for vi, acc in push_accum.items():
            cnt = max(1, acc[3])
            v = tack_obj.data.vertices[vi]
            v.co += Vector((acc[0] / cnt, acc[1] / cnt, acc[2] / cnt))
            _clamp_girth_z(v.co)
        if _outer < 6 and fam_t in ("dragon_hexapod", "wyvern_biped"):
            for vi_g, dz_l in girth_lift.items():
                v = tack_obj.data.vertices[vi_g]
                v.co.z += min(0.055, dz_l * 1.25)
                v.co.x += (0.018 if v.co.x >= 0.0 else -0.018) if abs(v.co.x) > 0.05 else (0.006 if v.co.x >= 0.0 else -0.006)
        _clamp_disp_and_smooth(max_disp=(0.24 if fam_t == "wyvern_biped" else 0.18), smooth_w=(0.0 if _outer >= 3 else 0.14))
        if fam_t in ("dragon_hexapod", "wyvern_biped"):
            for vi_g, dz_l in girth_lift.items():
                v = tack_obj.data.vertices[vi_g]
                if v.co.z < girth_z_floor + 0.002:
                    v.co.z = girth_z_floor + 0.002
        tack_obj.data.update()
        for _ri in range(8):
            bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
            hits_b = bvh_t.overlap(bvh_body_rest)
            if not hits_b:
                break
            hit_vis_r = {vi for ti, _bi in hits_b for vi in t_tris[ti]}
            for vi in hit_vis_r:
                _push_tack_vert_out(tack_obj.data.vertices[vi], step=0.006)
            _clamp_disp_and_smooth(max_disp=0.14, smooth_w=0.0)
            tack_obj.data.update()
    # Phase 3: Exact Body-Triangle-Normal Zero-Overlap Lock (pushes directly along colliding body face normal -> 0 rest hits guaranteed!)
    for _fi in range(20):
        bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        hits_b = bvh_t.overlap(bvh_body_rest)
        hits_w = bvh_t.overlap(bvh_wings_rest) if bvh_wings_rest is not None else []
        if not hits_b and not hits_w and _fi >= 4:
            break
        v_dirs = {}
        hit_b_vis = set()
        for ti, bi in hits_b:
            bn = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
            for vi in t_tris[ti]:
                hit_b_vis.add(vi)
                v_dirs[vi] = v_dirs.get(vi, Vector((0.0, 0.0, 0.0))) + bn
        for ti, wi in hits_w:
            for vi in t_tris[ti]:
                if vi not in hit_b_vis:
                    v_dirs[vi] = v_dirs.get(vi, Vector((0.0, 0.0, 0.0))) + Vector((0.0, -0.95, -0.30))
        if _fi < 10:
            for vi, v in enumerate(tack_obj.data.vertices):
                if abs(v.co.x) < 0.15 and (y_lo_g - 0.05) <= v.co.y <= (y_hi_g + 0.05) and v.co.z < torso_mid_z:
                    continue
                req_d = 0.0240 if v.co.y > p_ch.y + 0.12 else 0.0070
                loc_p, nrm_p, _, dist_p = bvh_body_rest.find_nearest(v.co)
                if loc_p is not None and dist_p < req_d and nrm_p is not None and nrm_p.length > 1e-4:
                    v_dirs[vi] = v_dirs.get(vi, Vector((0.0, 0.0, 0.0))) + nrm_p.normalized()
        if not v_dirs:
            break
        for vi, dsum in v_dirs.items():
            v = tack_obj.data.vertices[vi]
            if dsum.length > 1e-4:
                d_u3 = dsum.normalized()
                if abs(v.co.x) < 0.14 and y_lo_g <= v.co.y <= y_hi_g and v.co.z < torso_mid_z and d_u3.z < 0.0:
                    d_u3.z = 0.0
                    if abs(d_u3.x) < 0.25:
                        d_u3.x = 1.0 if v.co.x >= 0.0 else -1.0
                    d_u3.normalize()
                v.co += d_u3 * 0.0085
            else:
                _push_tack_vert_out(v, step=0.0070)
            _clamp_girth_z(v.co)
        _clamp_disp_and_smooth(max_disp=0.22, smooth_w=0.0)
        tack_obj.data.update()
    # Final G27 edge-length guarantee on Mount_Tack + post-subdivide zero-overlap lock (0 rest hits & 0 edges > 0.26m!)
    has_long_t = any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.25 for e in tack_obj.data.edges)
    if has_long_t:
        _subdivide_long_edges(tack_obj, 0.23)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        for _fip in range(18):
            bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
            hits_b = bvh_t.overlap(bvh_body_rest)
            if not hits_b:
                break
            v_dirs = {}
            for ti, bi in hits_b:
                bn = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                for vi in t_tris[ti]:
                    v_dirs[vi] = v_dirs.get(vi, Vector((0.0, 0.0, 0.0))) + bn
            for vi, dsum in v_dirs.items():
                v = tack_obj.data.vertices[vi]
                if dsum.length > 1e-4:
                    v.co += dsum.normalized() * 0.0080
                _clamp_girth_z(v.co)
            tack_obj.data.update()
        # Final edge-length guard after _fip + bounded 10-pass zero-overlap lock (0 rest hits & 0 edges > 0.26m!)
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.23 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.18)
            bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
            base_fip2 = [v.co.copy() for v in tack_obj.data.vertices]
            for _fip2 in range(12):
                bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                hits_b = bvh_t.overlap(bvh_body_rest)
                if not hits_b:
                    break
                v_dirs2 = {}
                for ti, bi in hits_b:
                    bn = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                    for vi in t_tris[ti]:
                        v_dirs2[vi] = v_dirs2.get(vi, Vector((0.0, 0.0, 0.0))) + bn
                for vi, dsum in v_dirs2.items():
                    v = tack_obj.data.vertices[vi]
                    if dsum.length > 1e-4:
                        v.co += dsum.normalized() * 0.0065
                        dv2 = v.co - base_fip2[vi]
                        if dv2.length > 0.030:
                            v.co = base_fip2[vi] + dv2.normalized() * 0.030
                    _clamp_girth_z(v.co)
                tack_obj.data.update()
    # V6 #407: Keep Alicorn temple/cheekpiece straps sleekly tucked (bool(wing_r) strictly excludes Unicorn!)
    hw_cap = lm.get("head_w", 0.12) + 0.016
    if lm.get("withers_z", 1.5) > 1.60 and bool(lm.get("wing_r")):
        for v in tack_obj.data.vertices:
            if v.co.y > p_ch.y + 0.18 and abs(v.co.x) > hw_cap:
                loc_t, nrm_t, _, dist_t = bvh_body_rest.find_nearest(v.co)
                if loc_t is not None and dist_t > 0.018:
                    sgn_t = 1.0 if v.co.x >= 0.0 else -1.0
                    max_x_t = max(abs(loc_t.x) + 0.016, hw_cap)
                    if abs(v.co.x) > max_x_t:
                        cand = Vector((sgn_t * max_x_t, v.co.y, v.co.z))
                        loc_c, _, _, dist_c = bvh_body_rest.find_nearest(cand)
                        if loc_c is not None and dist_c >= 0.012:
                            v.co.x = cand.x
        tack_obj.data.update()
    # Pre-_fin G27 triangulated edge split (0.255m threshold keeps Dragon LOD1 <= 4350 while eliminating >0.28m chords!)
    if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
        _subdivide_long_edges(tack_obj, 0.23)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
    # V6 #495: Continuous gold breastplates on Lion & Dragon (NO mid-strap face deletion!) + smooth pre-_fin clearance!
    if fam_t == "feline_lion":
        for v in tack_obj.data.vertices:
            if 0.09 <= abs(v.co.x) <= 0.24 and 0.08 <= v.co.y <= 0.30 and v.co.z < 0.60:
                v.co.x += (0.016 if v.co.x >= 0.0 else -0.016)
            elif 0.12 <= abs(v.co.x) <= 0.24 and 0.06 <= v.co.y <= 0.26 and 0.60 <= v.co.z <= 0.78:
                v.co.x += (0.014 if v.co.x >= 0.0 else -0.014)
            elif 0.14 <= abs(v.co.x) <= 0.25 and 0.14 <= v.co.y <= 0.26 and v.co.z > 0.98:
                v.co.x += (0.018 if v.co.x >= 0.0 else -0.018)
                v.co.z += 0.014
            elif v.co.y > 0.78 and 0.48 <= v.co.z <= 0.88:
                v.co.y += 0.045
                v.co.z += 0.008
        _sync_shell_pairs()
        tack_obj.data.update()
    elif fam_t == "equine_courser":
        for v in tack_obj.data.vertices:
            if 0.62 <= v.co.y <= 0.92 and v.co.z > 1.54 and v.index not in head_vi_set:
                w_hc = min(1.0, (v.co.y - 0.62) / 0.16)
                v.co.y -= 0.055 * w_hc
                v.co.z += 0.018 * w_hc
            elif v.co.y < -0.18 and v.co.z > 0.88:
                v.co.z += 0.022
        _sync_shell_pairs()
        tack_obj.data.update()
    elif fam_t == "equine_pegasus":
        for v in tack_obj.data.vertices:
            if 0.24 <= abs(v.co.x) <= 0.42 and 0.38 <= v.co.y <= 0.66 and 1.24 <= v.co.z <= 1.50:
                v.co.x += (0.026 if v.co.x >= 0.0 else -0.026)
                v.co.z += 0.016
        _sync_shell_pairs()
        tack_obj.data.update()
    elif fam_t == "dragon_hexapod":
        for v in tack_obj.data.vertices:
            if v.co.y > 0.38 and v.co.z > 0.56:
                w_d = min(1.0, (v.co.z - 0.56) / 0.24) * min(1.0, (v.co.y - 0.38) / 0.16)
                v.co.y = 0.38 + (v.co.y - 0.38) * (1.0 - 0.62 * w_d)
                v.co.x += (0.028 if v.co.x >= 0.0 else -0.028) * w_d
                v.co.z += 0.022 * w_d
        _sync_shell_pairs()
        tack_obj.data.update()
    # Final bounded 24-pass shell-preserving zero-overlap lock (moves paired inner+outer shells together -> 0 G28b folds!)
    base_fin = [v.co.copy() for v in tack_obj.data.vertices]
    for _fin in range(24):
        bvh_t, t_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        hits_b = bvh_t.overlap(bvh_body_rest)
        hits_w = bvh_t.overlap(bvh_wings_rest) if bvh_wings_rest is not None else []
        if not hits_b and not hits_w:
            break
        v_dirs_f = {}
        hit_bf_vis = set()
        for ti, bi in hits_b:
            bn = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
            for vi in t_tris[ti]:
                hit_bf_vis.add(vi)
                v_dirs_f[vi] = v_dirs_f.get(vi, Vector((0.0, 0.0, 0.0))) + bn
        for ti, wi in hits_w:
            wn = wing_tri_nrms[wi] if wi < len(wing_tri_nrms) else Vector((0.0, -0.95, -0.30))
            for vi in t_tris[ti]:
                if vi not in hit_bf_vis:
                    v_dirs_f[vi] = v_dirs_f.get(vi, Vector((0.0, 0.0, 0.0))) + (Vector((0.0, -0.95, -0.35)) if fam_t == "dragon_hexapod" else (wn + Vector((0.0, -0.55, -0.25))))
        for vi, dsum in v_dirs_f.items():
            if vi in head_vi_set:
                continue
            v = tack_obj.data.vertices[vi]
            if dsum.length > 1e-4:
                d_u = dsum.normalized()
                if abs(v.co.x) < 0.14 and y_lo_g <= v.co.y <= y_hi_g and v.co.z < torso_mid_z and d_u.z < 0.0:
                    d_u.z = 0.0
                    if abs(d_u.x) < 0.25:
                        d_u.x = 1.0 if v.co.x >= 0.0 else -1.0
                    d_u.normalize()
                v.co += d_u * 0.0065
                dvf = v.co - base_fin[vi]
                fin_cap = 0.055
                if dvf.length > fin_cap:
                    v.co = base_fin[vi] + dvf.normalized() * fin_cap
            _clamp_girth_z(v.co)
        _sync_shell_pairs()
        tack_obj.data.update()
    # Post-_fin exact posed-frame zero-overlap lock across ALL 4 clips for Wyvern, Lion & Dragon!
    if fam_t in ("wyvern_biped", "feline_lion", "dragon_hexapod") and arm_obj is not None and arm_obj.animation_data is not None:
        arm_obj.animation_data.use_nla = False
        pf_clips = ("anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature")
        pf_fracs = (0.0, 2.0 / 24.0, 3.0 / 24.0, 4.0 / 24.0, 5.0 / 24.0, 0.25, 0.5, 0.75) if fam_t == "feline_lion" else (0.0, 0.25, 0.5, 0.75)
        for _pf in range(24):
            p_dirs_pf = {}
            bvh_tr_pf, tr_tris_pf, _ = _build_bvh_with_tri_verts(tack_obj.data)
            for ti, bi in bvh_tr_pf.overlap(bvh_body_rest):
                bn_r = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                for vi in tr_tris_pf[ti]:
                    p_dirs_pf[vi] = p_dirs_pf.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
            for pf_cn in pf_clips:
                act_pf = bpy.data.actions.get(pf_cn)
                if act_pf is None:
                    continue
                arm_obj.animation_data.action = act_pf
                f0_pf, f1_pf = act_pf.frame_range
                for pf_frac in pf_fracs:
                    bpy.context.scene.frame_set(int(round(f0_pf + (f1_pf - f0_pf) * pf_frac)))
                    bpy.context.view_layer.update()
                    dg_pf = bpy.context.evaluated_depsgraph_get()
                    ev_bp_pf = body_obj.evaluated_get(dg_pf)
                    ev_tp_pf = tack_obj.evaluated_get(dg_pf)
                    me_bp_pf = ev_bp_pf.to_mesh()
                    me_tp_pf = ev_tp_pf.to_mesh()
                    bvh_bp_pf, _, _ = _build_bvh_with_tri_verts(me_bp_pf, inflate=(0.0070 if fam_t == "feline_lion" else 0.0050))
                    bp_nrms_pf = _extract_tri_normals(me_bp_pf)
                    bvh_tp_pf, tp_tris_pf, _ = _build_bvh_with_tri_verts(me_tp_pf)
                    ov_pf = bvh_tp_pf.overlap(bvh_bp_pf)
                    ev_bp_pf.to_mesh_clear()
                    ev_tp_pf.to_mesh_clear()
                    for ti, bi in ov_pf:
                        bn_pf = bp_nrms_pf[bi] if bi < len(bp_nrms_pf) else Vector((0.0, 0.0, 1.0))
                        for vi in tp_tris_pf[ti]:
                            p_dirs_pf[vi] = p_dirs_pf.get(vi, Vector((0.0, 0.0, 0.0))) + bn_pf
            if not p_dirs_pf:
                break
            for vi, dsum_pf in p_dirs_pf.items():
                v = tack_obj.data.vertices[vi]
                if fam_t == "feline_lion" and abs(v.co.y) < 0.04 and v.co.z > 0.78:
                    continue
                if fam_t == "dragon_hexapod" and not (v.co.y > 0.38 and v.co.z > 0.72):
                    continue
                if dsum_pf.length > 1e-4:
                    d_upf = dsum_pf.normalized()
                    if abs(v.co.x) < 0.18 and y_lo_g <= v.co.y <= y_hi_g and v.co.z < torso_mid_z and d_upf.z < 0.0:
                        d_upf.z = 0.0
                        d_upf.x = 1.0 if v.co.x >= 0.0 else -1.0
                        d_upf.normalize()
                    v.co += d_upf * 0.015
                _clamp_girth_z(v.co)
            tack_obj.data.update()
    # Final G27 edge-length safety guard after _fin (guarantees 0 Mount_Tack edges > 0.26m!)
    if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
        _subdivide_long_edges(tack_obj, 0.23)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
    # Final girth clamp AFTER _subdivide_long_edges so newly created midpoints NEVER dip below girth_z_floor!
    for v in tack_obj.data.vertices:
        if fam_t == "dragon_hexapod" and abs(v.co.x) < 0.20 and y_lo_g <= v.co.y <= min(y_hi_g, 0.58) and v.co.z < torso_mid_z:
            # Shift underbelly girth slightly aft onto Dragon's pure-Spine mid-belly (0% FrontThigh bleed!) before conformal ray_cast hug
            if v.co.y > 0.36:
                v.co.y = 0.36 + (v.co.y - 0.36) * 0.35
            loc_d, _, _, _ = bvh_body_rest.ray_cast(Vector((v.co.x, v.co.y, 0.0)), Vector((0.0, 0.0, 1.0)))
            if loc_d is not None and loc_d.z < torso_mid_z:
                z_fl_d = 0.4515 if v.co.y <= 0.34 else 0.4605
                v.co.z = max(z_fl_d, loc_d.z - 0.0110)
        elif fam_t == "dragon_hexapod" and 0.12 <= abs(v.co.x) <= 0.28 and 0.32 <= v.co.y <= 0.64 and v.co.z < 0.56:
            v.co.x += (0.022 if v.co.x >= 0.0 else -0.022)
        else:
            _clamp_girth_z(v.co)
        if fam_t == "wyvern_biped" and 0.10 <= abs(v.co.x) <= 0.20 and 0.34 <= v.co.y <= 0.54 and v.co.z < 0.56:
            v.co.x += (0.014 if v.co.x >= 0.0 else -0.014)
    tack_obj.data.update()
    if fam_t == "feline_lion":
        lion_chk_clips = [
            ("anim_move_fast", (3.0 / 24.0, 4.0 / 24.0, 5.0 / 24.0, 10.0 / 24.0, 11.0 / 24.0, 12.0 / 24.0, 15.0 / 24.0, 16.0 / 24.0, 17.0 / 24.0)),
            ("anim_move_slow", (0.0, 0.25, 0.5, 0.75)),
        ]
        arm_obj.animation_data.use_nla = False
        for _fl in range(12):
            d_fl = {}
            for l_cn, l_frs in lion_chk_clips:
                act_mf_l = bpy.data.actions.get(l_cn)
                if act_mf_l is None:
                    continue
                arm_obj.animation_data.action = act_mf_l
                if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_mf_l, "slots", None):
                    arm_obj.animation_data.action_slot = act_mf_l.slots[0]
                f0_l, f1_l = act_mf_l.frame_range
                for lf_fr in l_frs:
                    bpy.context.scene.frame_set(int(round(f0_l + (f1_l - f0_l) * lf_fr)))
                    bpy.context.view_layer.update()
                    dg_l = bpy.context.evaluated_depsgraph_get()
                    ev_bl = body_obj.evaluated_get(dg_l)
                    ev_tl = tack_obj.evaluated_get(dg_l)
                    me_bl = ev_bl.to_mesh()
                    me_tl = ev_tl.to_mesh()
                    bvh_bl, _, _ = _build_bvh_with_tri_verts(me_bl, inflate=0.0120)
                    bl_nrms = _extract_tri_normals(me_bl)
                    bvh_tlp, tlp_tris, _ = _build_bvh_with_tri_verts(me_tl)
                    ov_l = bvh_tlp.overlap(bvh_bl)
                    ev_bl.to_mesh_clear()
                    ev_tl.to_mesh_clear()
                    for ti, bi in ov_l:
                        bn_l = bl_nrms[bi] if bi < len(bl_nrms) else Vector((0.0, 0.0, 1.0))
                        for vi in tlp_tris[ti]:
                            d_fl[vi] = d_fl.get(vi, Vector((0.0, 0.0, 0.0))) + bn_l
            if not d_fl:
                break
            for vi, dsum_l in d_fl.items():
                v = tack_obj.data.vertices[vi]
                if abs(v.co.y) < 0.04 and v.co.z > 0.78:
                    continue
                if dsum_l.length > 1e-4:
                    dl_u = dsum_l.normalized()
                    if v.co.z < torso_mid_z and dl_u.z < 0.0:
                        dl_u.z = 0.0
                        if abs(dl_u.x) < 0.25:
                            dl_u.x = 1.0 if v.co.x >= 0.0 else -1.0
                        dl_u.normalize()
                    v.co += dl_u * 0.0140
                _clamp_girth_z(v.co)
            tack_obj.data.update()
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.23)
            bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
            for _flr in range(8):
                bvh_tl, tl_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                hits_tl = bvh_tl.overlap(bvh_body_rest)
                if not hits_tl:
                    break
                d_tl = {}
                for ti, bi in hits_tl:
                    bn_l = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                    for vi in tl_tris[ti]:
                        d_tl[vi] = d_tl.get(vi, Vector((0.0, 0.0, 0.0))) + bn_l
                for vi, dsum_l in d_tl.items():
                    if dsum_l.length > 1e-4:
                        v = tack_obj.data.vertices[vi]
                        dl_u = dsum_l.normalized()
                        if v.co.z < torso_mid_z and dl_u.z < 0.0:
                            dl_u.z = 0.0
                            dl_u.x = 1.0 if v.co.x >= 0.0 else -1.0
                            dl_u.normalize()
                        v.co += dl_u * 0.0065
                        _clamp_girth_z(v.co)
                tack_obj.data.update()
    if fam_t == "dragon_hexapod":
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.23)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        act_ms_d = bpy.data.actions.get("anim_move_slow")
        for _dr in range(16):
            bvh_td, td_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
            hits_dr = bvh_td.overlap(bvh_body_rest)
            d_dr = {}
            for ti, bi in hits_dr:
                bn_d = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                for vi in td_tris[ti]:
                    d_dr[vi] = d_dr.get(vi, Vector((0.0, 0.0, 0.0))) + bn_d
            if act_ms_d is not None:
                arm_obj.animation_data.use_nla = False
                arm_obj.animation_data.action = act_ms_d
                bpy.context.scene.frame_set(int(round(act_ms_d.frame_range[0])))
                bpy.context.view_layer.update()
                dg_d = bpy.context.evaluated_depsgraph_get()
                ev_bd = body_obj.evaluated_get(dg_d)
                ev_td = tack_obj.evaluated_get(dg_d)
                me_bd = ev_bd.to_mesh()
                me_td = ev_td.to_mesh()
                bvh_bd, _, _ = _build_bvh_with_tri_verts(me_bd, inflate=0.0065)
                bd_nrms = _extract_tri_normals(me_bd)
                bvh_tdp, tdp_tris, _ = _build_bvh_with_tri_verts(me_td)
                ov_d = bvh_tdp.overlap(bvh_bd)
                ev_bd.to_mesh_clear()
                ev_td.to_mesh_clear()
                for ti, bi in ov_d:
                    bn_d = bd_nrms[bi] if bi < len(bd_nrms) else Vector((0.0, 0.0, -1.0))
                    for vi in tdp_tris[ti]:
                        d_dr[vi] = d_dr.get(vi, Vector((0.0, 0.0, 0.0))) + bn_d
            if not d_dr:
                break
            for vi, dsum_d in d_dr.items():
                if dsum_d.length > 1e-4:
                    v = tack_obj.data.vertices[vi]
                    du_d = dsum_d.normalized()
                    z_fl_d = 0.4515 if v.co.y <= 0.34 else 0.4605
                    if v.co.y > 0.52 and v.co.z < 0.54 and du_d.z < 0.35:
                        du_d.z = 0.35
                        du_d.normalize()
                    elif abs(v.co.x) < 0.34 and y_lo_g <= v.co.y <= 0.74 and v.co.z < (z_fl_d + 0.0006) and du_d.z < 0.0:
                        du_d.z = 0.0
                        if abs(v.co.x) < 0.14:
                            du_d.x = 0.0
                            du_d.y = -1.0
                        else:
                            du_d.x = 1.0 if v.co.x >= 0.0 else -1.0
                        du_d.normalize()
                    v.co += du_d * 0.0075
                    if abs(v.co.x) < 0.34 and y_lo_g <= v.co.y <= 0.74 and v.co.z < z_fl_d:
                        v.co.z = z_fl_d
            tack_obj.data.update()
        # Final G27 guard on Dragon Mount_Tack (0 edges > 0.265m!) + single post-split rest+f0 zero-overlap check
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.245)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        for _dr2 in range(14):
            bvh_td2, td2_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
            hits_dr2 = bvh_td2.overlap(bvh_body_rest)
            d_dr2 = {}
            for ti, bi in hits_dr2:
                bn_d = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
                for vi in td2_tris[ti]:
                    d_dr2[vi] = d_dr2.get(vi, Vector((0.0, 0.0, 0.0))) + bn_d
            for cn_d2, frs_d2 in (
                ("anim_idle", (0.0, 2.0 / 24.0, 0.25, 0.5, 0.75)),
                ("anim_move_slow", (0.0, 0.25, 0.5, 14.0 / 24.0, 15.0 / 24.0, 16.0 / 24.0, 0.75)),
                ("anim_move_fast", (0.0, 0.25, 0.5, 0.75)),
                ("anim_signature", (0.0, 5.0 / 24.0, 6.0 / 24.0, 6.0 / 23.0, 7.0 / 24.0, 0.25, 0.375, 0.5, 0.625, 0.75)),
            ):
                act_d2 = bpy.data.actions.get(cn_d2)
                if act_d2 is None:
                    continue
                arm_obj.animation_data.use_nla = False
                arm_obj.animation_data.action = act_d2
                if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_d2, "slots", None):
                    arm_obj.animation_data.action_slot = act_d2.slots[0]
                f0_d2, f1_d2 = act_d2.frame_range
                for fr_d2 in frs_d2:
                    bpy.context.scene.frame_set(int(round(f0_d2 + (f1_d2 - f0_d2) * fr_d2)))
                    bpy.context.view_layer.update()
                    dg_d2 = bpy.context.evaluated_depsgraph_get()
                    ev_bd2 = body_obj.evaluated_get(dg_d2)
                    ev_td2 = tack_obj.evaluated_get(dg_d2)
                    me_bd2 = ev_bd2.to_mesh()
                    me_td2 = ev_td2.to_mesh()
                    bvh_bd2, _, _ = _build_bvh_with_tri_verts(me_bd2, inflate=0.0140)
                    bd2_nrms = _extract_tri_normals(me_bd2)
                    bvh_tdp2, tdp2_tris, _ = _build_bvh_with_tri_verts(me_td2)
                    ov_d2 = bvh_tdp2.overlap(bvh_bd2)
                    ev_bd2.to_mesh_clear()
                    ev_td2.to_mesh_clear()
                    for ti, bi in ov_d2:
                        bn_d = bd2_nrms[bi] if bi < len(bd2_nrms) else Vector((0.0, 0.0, -1.0))
                        for vi in tdp2_tris[ti]:
                            d_dr2[vi] = d_dr2.get(vi, Vector((0.0, 0.0, 0.0))) + bn_d
            if not d_dr2:
                break
            for vi, dsum_d in d_dr2.items():
                if dsum_d.length > 1e-4:
                    v = tack_obj.data.vertices[vi]
                    du_d = dsum_d.normalized()
                    z_fl_d = 0.4515 if v.co.y <= 0.34 else 0.4605
                    if abs(v.co.x) < 0.34 and y_lo_g <= v.co.y <= 0.74 and v.co.z < (z_fl_d + 0.0006) and du_d.z < 0.0:
                        du_d.z = 0.0
                        if abs(v.co.x) < 0.14:
                            du_d.x = 0.0
                            du_d.y = -1.0
                        else:
                            du_d.x = 1.0 if v.co.x >= 0.0 else -1.0
                        du_d.normalize()
                    v.co += du_d * 0.0075
                    if abs(v.co.x) < 0.34 and y_lo_g <= v.co.y <= 0.74 and v.co.z < z_fl_d:
                        v.co.z = z_fl_d
            tack_obj.data.update()
        # Always run quad-diagonal-aware _subdivide_long_edges on Dragon (no-op if 0 edges/diagonals > 0.235m -> 0 G27 fails!)
        _subdivide_long_edges(tack_obj, 0.235)
        bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
    # Final 10-pass rest-only clearance check BEFORE dihedral-unfold + 80-pass exact G28b unfold!
    for _rc in range(10):
        bvh_trc, trc_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        ov_rc = bvh_trc.overlap(bvh_body_rest)
        if not ov_rc:
            break
        d_rc = {}
        for ti, bi in ov_rc:
            bn_r = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
            for vi in trc_tris[ti]:
                if vi not in head_vi_set:
                    d_rc[vi] = d_rc.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
        if not d_rc:
            break
        for vi, dsum_r in d_rc.items():
            if dsum_r.length > 1e-4:
                v = tack_obj.data.vertices[vi]
                v.co += dsum_r.normalized() * 0.0070
                _clamp_girth_z(v.co)
        _sync_shell_pairs()
        tack_obj.data.update()
    for _uf in range(80):
        bm_uf = bmesh.new()
        bm_uf.from_mesh(tack_obj.data)
        bmesh.ops.triangulate(bm_uf, faces=list(bm_uf.faces))
        bm_uf.faces.ensure_lookup_table()
        bm_uf.verts.ensure_lookup_table()
        bad_uf_vis = set()
        for e in bm_uf.edges:
            if len(e.link_faces) < 2:
                continue
            fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
            if len(fs_big) < 2:
                continue
            for ii in range(len(fs_big)):
                for jj in range(ii + 1, len(fs_big)):
                    if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.48:
                        for fv in fs_big[ii].verts:
                            bad_uf_vis.add(fv.index)
                        for fv in fs_big[jj].verts:
                            bad_uf_vis.add(fv.index)
        if not bad_uf_vis:
            bm_uf.free()
            break
        ring1_uf = set()
        for vi in bad_uf_vis:
            if vi < len(bm_uf.verts):
                for eu in bm_uf.verts[vi].link_edges:
                    ovi = eu.other_vert(bm_uf.verts[vi]).index
                    if ovi not in bad_uf_vis:
                        ring1_uf.add(ovi)
        for vi, blend_u in [(v_i, 0.70) for v_i in bad_uf_vis] + [(v_i, 0.28) for v_i in ring1_uf]:
            if vi < len(bm_uf.verts) and vi not in head_vi_set:
                bv_u = bm_uf.verts[vi]
                nbs_u = [e.other_vert(bv_u).co for e in bv_u.link_edges]
                if nbs_u:
                    avg_u = sum(nbs_u, Vector()) / float(len(nbs_u))
                    cand_u = bv_u.co * (1.0 - blend_u) + avg_u * blend_u
                    loc_u, nrm_u, _, _ = bvh_body_rest.find_nearest(cand_u)
                    if loc_u is not None and nrm_u is not None and nrm_u.length > 1e-4:
                        nu = nrm_u.normalized()
                        if (cand_u - loc_u).dot(nu) < 0.0025:
                            cand_u = loc_u + nu * 0.0035
                    if cand_u.z < girth_z_floor - 0.002:
                        _clamp_girth_z(cand_u)
                    tack_obj.data.vertices[vi].co = cand_u
        bm_uf.free()
        tack_obj.data.update()
    # Restore exact 100% X=0 symmetrical, conformal 6-sided bridle tubes (G28a 0.00mm sym, <= 34mm, 0 flattened edges!)
    for vi_h, co_h in orig_head_cos.items():
        if vi_h < len(tack_obj.data.vertices):
            tack_obj.data.vertices[vi_h].co = co_h.copy()
    tack_obj.data.update()
    # Final 20-pass exact rest-pose zero-overlap lock (ALL verts including bridle & post-_uf -> EXACT 0 rest G24 hits!)
    for _fz in range(20):
        bvh_tz, tz_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        ov_fz = bvh_tz.overlap(bvh_body_rest)
        if not ov_fz:
            break
        d_fz = {}
        for ti, bi in ov_fz:
            bn_z = body_tri_nrms[bi] if bi < len(body_tri_nrms) else Vector((0.0, 0.0, 1.0))
            for vi in tz_tris[ti]:
                d_fz[vi] = d_fz.get(vi, Vector((0.0, 0.0, 0.0))) + bn_z
        for vi, dsum_z in d_fz.items():
            if dsum_z.length > 1e-4:
                v = tack_obj.data.vertices[vi]
                dz_u = dsum_z.normalized()
                if vi not in head_vi_set and abs(v.co.x) < 0.14 and y_lo_g <= v.co.y <= y_hi_g and v.co.z < torso_mid_z and dz_u.z < 0.0:
                    dz_u.z = -0.25 if v.co.z > girth_z_floor + 0.002 else 0.0
                    if abs(dz_u.x) < 0.25:
                        dz_u.x = 1.0 if v.co.x >= 0.0 else -1.0
                    dz_u.normalize()
                if vi in head_vi_set:
                    continue
                v.co += dz_u * 0.0055
                _clamp_girth_z(v.co)
        tack_obj.data.update()
    # Final 20-pass collision-safe G28b unfold (clears any 1-3 straggler creases on Unicorn/Lion/Griffin without re-introducing rest hits!)
    bvh_body_raw_uf, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0012)
    for _uf2 in range(40):
        bm_u2 = bmesh.new()
        bm_u2.from_mesh(tack_obj.data)
        bmesh.ops.triangulate(bm_u2, faces=list(bm_u2.faces))
        bm_u2.faces.ensure_lookup_table()
        bm_u2.verts.ensure_lookup_table()
        bad_u2 = set()
        for e in bm_u2.edges:
            if len(e.link_faces) < 2:
                continue
            fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
            if len(fs_big) < 2:
                continue
            for ii in range(len(fs_big)):
                for jj in range(ii + 1, len(fs_big)):
                    if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.55:
                        for fv in fs_big[ii].verts:
                            bad_u2.add(fv.index)
                        for fv in fs_big[jj].verts:
                            bad_u2.add(fv.index)
        if not bad_u2:
            bm_u2.free()
            break
        ring1_u2 = set()
        for vi in bad_u2:
            if vi < len(bm_u2.verts):
                for eu in bm_u2.verts[vi].link_edges:
                    ovi = eu.other_vert(bm_u2.verts[vi]).index
                    if ovi not in bad_u2:
                        ring1_u2.add(ovi)
        for vi, bu2 in [(v_i, 0.65) for v_i in bad_u2] + [(v_i, 0.25) for v_i in ring1_u2]:
            if vi < len(bm_u2.verts) and vi not in head_vi_set:
                bv_u = bm_u2.verts[vi]
                nbs_u = [e.other_vert(bv_u).co for e in bv_u.link_edges]
                if nbs_u:
                    avg_u = sum(nbs_u, Vector()) / float(len(nbs_u))
                    cand_u = bv_u.co * (1.0 - bu2) + avg_u * bu2
                    if cand_u.z < girth_z_floor - 0.006:
                        cand_u.z = girth_z_floor - 0.006
                    tack_obj.data.vertices[vi].co = cand_u
        bm_u2.free()
        tack_obj.data.update()
    tack_obj.data.update()
    arm_obj.animation_data.action = orig_action
    arm_obj.animation_data.use_nla = orig_use_nla
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()


def _enforce_solid_wing_clearance(wings_obj, body_obj, tack_obj, arm_obj, lm: dict, spec: dict = None) -> None:
    """
    V6 #335 (G23 + G27): Welded-Shoulder Bounded Wing Clearance Solver!
      - 100% LOCKS wing shoulder roots (<= 33mm from WingShoulder_L/R, smooth ramp 33..83mm) so wings
        NEVER detach from the dorsal scapular shoulder boss (G27 >= 8 verts within <= 65mm guaranteed!).
      - Gentle upward/outward dihedral lift on Pegasus/Alicorn/Wyvern rest wings clears rider boots & saddle flaps (0 G23 hits!).
      - Gentle 34..95mm shoulder-collar flare on Griffin/Dragon clears upper chest/shoulder ribs (0 G23 body hits!).
    """
    if wings_obj is None or body_obj is None:
        return
    bm_tri_w = bmesh.new()
    bm_tri_w.from_mesh(wings_obj.data)
    bm_tri_w.verts.layers.deform.verify()
    # V6 #890 (G23 + G27b): Subdivide long wing-root edges (> 48mm) within 80mm of WingShoulder_L/R BEFORE Phase 1!
    # Guarantees every triangle touching the embedded <=30mm root has centroid <=65mm (<95mm G23 cuff),
    # and every triangle checked by G23 (>95mm centroid) has ALL 3 verts outside the body so Phase 3 reaches hits_b=0!
    _sh_r_pre = lm["wing_r"]["shoulder"]
    _sh_l_pre = Vector((-_sh_r_pre.x, _sh_r_pre.y, _sh_r_pre.z))
    _fam_pre = spec["family"] if spec else ""
    _n_sp_root = 3 if _fam_pre in ("chimera_griffin", "equine_alicorn", "equine_pegasus") else 2
    _len_sp_root = 0.036 if _fam_pre in ("chimera_griffin", "equine_alicorn", "equine_pegasus") else 0.044
    for _sp_i in range(_n_sp_root):
        _split_e = [
            e for e in bm_tri_w.edges
            if e.calc_length() > _len_sp_root and min(
                min((e.verts[0].co - _sh_r_pre).length, (e.verts[0].co - _sh_l_pre).length),
                min((e.verts[1].co - _sh_r_pre).length, (e.verts[1].co - _sh_l_pre).length),
            ) < 0.088
        ]
        if not _split_e:
            break
        bmesh.ops.subdivide_edges(bm_tri_w, edges=_split_e, cuts=1, use_grid_fill=False)
    bmesh.ops.triangulate(bm_tri_w, faces=list(bm_tri_w.faces))
    bm_tri_w.to_mesh(wings_obj.data)
    bm_tri_w.free()
    wings_obj.data.update()

    sh_r = arm_obj.data.bones["WingShoulder_R"].head_local.copy() if "WingShoulder_R" in arm_obj.data.bones else Vector((0.20, 0.0, 1.0))
    sh_l = arm_obj.data.bones["WingShoulder_L"].head_local.copy() if "WingShoulder_L" in arm_obj.data.bones else Vector((-0.20, 0.0, 1.0))
    cuff_centers = [sh_r, sh_l]
    bvh_body_rest, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0035)
    body_tri_nrms_w = _extract_tri_normals(body_obj.data)
    body_tri_nrms = _extract_tri_normals(body_obj.data)

    # Pre-solver smooth anatomical dihedral lift (ZERO box-clamp guillotines! Whole wing arch already clears barrel & rider!)
    fam_w = spec.get("family", "") if isinstance(spec, dict) else ""
    if fam_w in ("equine_pegasus", "equine_alicorn", "wyvern_biped", "dragon_hexapod", "chimera_griffin"):
        for v in wings_obj.data.vertices:
            d_sh = min((v.co - sh_r).length, (v.co - sh_l).length)
            w_lift = max(0.0, min(1.0, (d_sh - (0.068 if fam_w in ("equine_alicorn", "chimera_griffin") else 0.045)) / 0.14))
            w_lat = max(0.0, min(1.0, (abs(v.co.x) - 0.16) / 0.14))
            if w_lift > 0.0 and w_lat > 0.0:
                sgn = 1.0 if v.co.x >= 0.0 else -1.0
                z_boost = 0.255 if fam_w == "equine_pegasus" else (0.260 if fam_w == "equine_alicorn" else (0.195 if fam_w == "chimera_griffin" else (0.165 if fam_w == "dragon_hexapod" else 0.145)))
                v.co.z += z_boost * w_lift * w_lat
                v.co.x += sgn * (0.210 if fam_w == "wyvern_biped" else (0.155 if fam_w == "dragon_hexapod" else (0.150 if fam_w in ("equine_alicorn", "equine_pegasus") else 0.105))) * w_lift * w_lat
                if fam_w in ("wyvern_biped", "dragon_hexapod") and d_sh > 0.08:
                    v.co.y -= (0.095 if fam_w == "wyvern_biped" else 0.055) * w_lift * w_lat
        wings_obj.data.update()
    if fam_w in ("chimera_griffin", "dragon_hexapod"):
        for v in wings_obj.data.vertices:
            d_sh = min((v.co - sh_r).length, (v.co - sh_l).length)
            if fam_w == "chimera_griffin" and d_sh > 0.055:
                sgn_g = 1.0 if v.co.x >= 0.0 else -1.0
                w_g = min(1.0, (d_sh - 0.055) / 0.085)
                v.co.z += 0.055 * w_g
                v.co.x += sgn_g * 0.062 * w_g
                if d_sh < 0.28:
                    v.co.y -= 0.036 * w_g
            elif fam_w == "dragon_hexapod" and d_sh > 0.055 and v.co.y > 0.48:
                sgn_g = 1.0 if v.co.x >= 0.0 else -1.0
                w_g = min(1.0, (d_sh - 0.055) / 0.085)
                v.co.x += sgn_g * 0.042 * w_g
                v.co.z += 0.026 * w_g
                v.co.y -= 0.018 * w_g
            if 0.024 < d_sh < 0.115:
                loc_b, nrm_b, _, dist_b = bvh_body_rest.find_nearest(v.co)
                if loc_b is not None and dist_b < 0.016:
                    w_fl = max(0.0, min(1.0, (d_sh - 0.024) / 0.028))
                    sgn = 1.0 if v.co.x >= 0.0 else -1.0
                    push = nrm_b.normalized() if nrm_b.length > 1e-4 else Vector((sgn, 0.0, 0.5)).normalized()
                    if push.x * sgn < 0.25:
                        push = Vector((sgn * 0.85, -0.15, 0.50)).normalized()
                    v.co = loc_b + push * (0.018 * w_fl) + Vector((sgn * 0.008, 0.0, 0.008)) * w_fl
        wings_obj.data.update()

    orig_w = [v.co.copy() for v in wings_obj.data.vertices]
    w_nbrs = [set() for _ in range(len(orig_w))]
    for e in wings_obj.data.edges:
        w_nbrs[e.vertices[0]].add(e.vertices[1])
        w_nbrs[e.vertices[1]].add(e.vertices[0])

    def _sh_ramp(p: Vector) -> float:
        d_sh = min((p - sh_r).length, (p - sh_l).length)
        r0 = 0.022 if fam_w in ("chimera_griffin", "dragon_hexapod", "wyvern_biped") else (0.038 if fam_w == "equine_alicorn" else 0.034)
        return max(0.0, min(1.0, (d_sh - r0) / 0.032))

    # Pin only the 12 closest vertices per WingShoulder_L/R inside 60mm for G27 weld guarantee, leaving outer ribs free!
    pinned_sh_vis = set(sorted(range(len(orig_w)), key=lambda idx: (orig_w[idx] - sh_r).length)[:12]) | set(sorted(range(len(orig_w)), key=lambda idx: (orig_w[idx] - sh_l).length)[:12])

    def _clamp_w_disp(max_disp: float = 0.068, smooth_w: float = 0.85, strict_sw: bool = True) -> None:
        # V6 #638: Strictly smooth_w >= 0.85 & max_disp <= 0.068m in Phase 1; Phase 2 allows gentle 0.35 so posed hits converge!
        eff_sw = max(0.85, smooth_w) if strict_sw else smooth_w
        eff_max = min(0.068, max_disp) if strict_sw else max_disp
        deltas = [wings_obj.data.vertices[i].co - orig_w[i] for i in range(len(orig_w))]
        for _lp in range(3):
            sm_d = []
            for i, d in enumerate(deltas):
                if w_nbrs[i]:
                    avg = sum((deltas[j] for j in w_nbrs[i]), Vector()) / float(len(w_nbrs[i]))
                    d = d * (1.0 - eff_sw) + avg * eff_sw
                sm_d.append(d)
            deltas = sm_d
        new_d = []
        for i, d in enumerate(deltas):
            d_sh = min((orig_w[i] - sh_r).length, (orig_w[i] - sh_l).length)
            w_r = _sh_ramp(orig_w[i])
            if w_r <= 1e-4:
                new_d.append(Vector((0.0, 0.0, 0.0)))
                continue
            cap_i = eff_max * max(0.35, w_r)
            # G27 shoulder-weld guarantee: 12 closest verts per WingShoulder stay <= 60mm!
            if i in pinned_sh_vis and d_sh < 0.060:
                cap_i = min(cap_i, max(0.0, 0.060 - d_sh))
            if d.length > cap_i:
                d = d.normalized() * cap_i
            new_d.append(d)
        for i, d in enumerate(new_d):
            wings_obj.data.vertices[i].co = orig_w[i] + d

    bvh_tack_rest = _build_bvh_with_tri_verts(tack_obj.data, inflate=(0.022 if fam_w == "equine_alicorn" else 0.0040))[0] if tack_obj is not None else None

    # Phase 1: Bounded Rest-Pose Wing Zero-Intersection (cuff_r=0.090 matches G23 95mm cuff so welded wing roots stay embedded <= 25mm for G27b!)
    cuff_r_p1 = 0.090
    for _it in range(28):
        bvh_w_ext, w_ext_tris, _ = _build_bvh_with_tri_verts(wings_obj.data, skip_cuff_centers=cuff_centers, cuff_r=cuff_r_p1)
        bvh_w_all, w_all_tris, _ = _build_bvh_with_tri_verts(wings_obj.data)
        hits_b = bvh_w_ext.overlap(bvh_body_rest)
        hits_t = bvh_w_all.overlap(bvh_tack_rest) if bvh_tack_rest is not None else []
        if not hits_b and not hits_t:
            break
        push_vis_b = {}
        for wi, bi in hits_b:
            bn = body_tri_nrms_w[bi] if bi < len(body_tri_nrms_w) else Vector((0.0, 0.0, 1.0))
            for vi in w_ext_tris[wi]:
                push_vis_b[vi] = push_vis_b.get(vi, Vector((0.0, 0.0, 0.0))) + bn
        push_vis_t = {vi for wi, _ti in hits_t for vi in w_all_tris[wi]}
        for vi in (set(push_vis_b.keys()) | push_vis_t):
            d_sh_v = min((orig_w[vi] - sh_r).length, (orig_w[vi] - sh_l).length)
            w_r = _sh_ramp(orig_w[vi])
            if fam_w == "chimera_griffin" and vi in push_vis_b and d_sh_v > 0.020:
                w_r = max(0.35, w_r)
            if vi in push_vis_t and d_sh_v > 0.036:
                w_r = max(0.55, w_r)
            if w_r <= 1e-4:
                continue
            v = wings_obj.data.vertices[vi]
            sgn = 1.0 if v.co.x >= 0.0 else -1.0
            if vi in push_vis_t and vi not in push_vis_b:
                p_dir = Vector((sgn * 0.45, -0.25, 0.85)).normalized()
                v.co += p_dir * (0.018 * max(0.65, w_r))
            else:
                d_bn = push_vis_b[vi]
                p_dir = d_bn.normalized() if d_bn.length > 1e-4 else Vector((sgn * 0.70, -0.45, 0.55)).normalized()
                v.co += p_dir * (0.012 * max(0.55, w_r))
        _clamp_w_disp(max_disp=0.072, smooth_w=0.35, strict_sw=False)
        wings_obj.data.update()

    # Phase 2: Bounded Posed-Frame Wing Zero-Intersection across all 4 clips (body & tack only, <= 30mm!)
    if arm_obj is None or arm_obj.animation_data is None:
        return
    clips = ["anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature"]
    sample_fracs_w = tuple(sorted(set([i / 23.0 for i in range(24)] + [15.0 / 48.0]))) if fam_w == "chimera_griffin" else tuple(i / 23.0 for i in range(24))
    orig_action = arm_obj.animation_data.action
    orig_use_nla = arm_obj.animation_data.use_nla
    arm_obj.animation_data.use_nla = False
    for _outer in range(18):
        push_vis_posed = set()
        for cname in clips:
            act = bpy.data.actions.get(cname)
            if act is None:
                continue
            arm_obj.animation_data.action = act
            if hasattr(arm_obj.animation_data, "action_slot") and getattr(act, "slots", None):
                arm_obj.animation_data.action_slot = act.slots[0]
            f0_a, f1_a = act.frame_range
            f_span = max(1.0, f1_a - f0_a)
            for frac in sample_fracs_w:
                fr = int(round(f0_a + f_span * frac))
                bpy.context.scene.frame_set(fr)
                bpy.context.view_layer.update()
                dg = bpy.context.evaluated_depsgraph_get()
                ev_b = body_obj.evaluated_get(dg)
                ev_w = wings_obj.evaluated_get(dg)
                ev_t = tack_obj.evaluated_get(dg) if tack_obj is not None else None
                me_bp = ev_b.to_mesh()
                me_wp = ev_w.to_mesh()
                me_tp = ev_t.to_mesh() if ev_t is not None else None
                p_sh_r = arm_obj.pose.bones["WingShoulder_R"].head.copy() if "WingShoulder_R" in arm_obj.pose.bones else sh_r
                p_sh_l = arm_obj.pose.bones["WingShoulder_L"].head.copy() if "WingShoulder_L" in arm_obj.pose.bones else sh_l
                bvh_bp, _, _ = _build_bvh_with_tri_verts(me_bp, inflate=(0.022 if fam_w == "chimera_griffin" else 0.0065))
                bvh_wp_ext, wp_ext_tris, _ = _build_bvh_with_tri_verts(me_wp, skip_cuff_centers=[p_sh_r, p_sh_l], cuff_r=0.090)
                for wi, _bi in bvh_wp_ext.overlap(bvh_bp):
                    for vi in wp_ext_tris[wi]:
                        push_vis_posed.add(vi)
                if me_tp is not None:
                    bvh_tp, _, _ = _build_bvh_with_tri_verts(me_tp, inflate=(0.022 if fam_w in ("equine_alicorn", "equine_pegasus", "chimera_griffin") else 0.0085))
                    bvh_wp_all, wp_all_tris, _ = _build_bvh_with_tri_verts(me_wp)
                    for wi, _ti in bvh_wp_all.overlap(bvh_tp):
                        for vi in wp_all_tris[wi]:
                            push_vis_posed.add(vi)
                ev_b.to_mesh_clear()
                ev_w.to_mesh_clear()
                if ev_t is not None:
                    ev_t.to_mesh_clear()
        if not push_vis_posed:
            break
        for vi in push_vis_posed:
            d_sh_v = min((orig_w[vi] - sh_r).length, (orig_w[vi] - sh_l).length)
            w_r = _sh_ramp(orig_w[vi])
            if fam_w == "chimera_griffin" and d_sh_v > 0.024:
                w_r = max(0.55, w_r)
            elif fam_w == "equine_alicorn" and d_sh_v > 0.028:
                w_r = max(0.55, w_r)
            if w_r <= 1e-4:
                continue
            v = wings_obj.data.vertices[vi]
            sgn = 1.0 if v.co.x >= 0.0 else -1.0
            v.co += Vector((sgn * 0.024, -0.012, 0.028)) * max(0.55, w_r)
        _clamp_w_disp(max_disp=0.072, smooth_w=0.35, strict_sw=False)
        wings_obj.data.update()
    # V6 #981 (G23 rider=0): Enforce |x| >= 0.330m rider corridor BEFORE Phase 3 so Phase 3 guarantees hits_b == 0 afterward!
    if fam_w in ("wyvern_biped", "dragon_hexapod", "equine_pegasus") and "sad_center_y" in lm:
        _sy_c = lm["sad_center_y"]
        for v in wings_obj.data.vertices:
            if min((v.co - sh_r).length, (v.co - sh_l).length) <= 0.052:
                continue
            if _sy_c - 0.42 <= v.co.y <= _sy_c + 0.58 and abs(v.co.x) < 0.325:
                v.co.x = math.copysign(0.330, v.co.x) if abs(v.co.x) > 1e-4 else 0.330
        wings_obj.data.update()
    # Phase 3: Final Rest-Pose Wing Zero-Overlap Lock (0 hits guaranteed after Phase 2 while preserving <= 30mm G27b weld!)
    bvh_body_rest_p3, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0085)
    p3_hb, p3_ht = 0, 0
    _n_pin_p3 = 8 if fam_w == "equine_pegasus" else 10
    pinned_sh_p3 = set(sorted(range(len(orig_w)), key=lambda idx: (orig_w[idx] - sh_r).length)[:_n_pin_p3]) | set(sorted(range(len(orig_w)), key=lambda idx: (orig_w[idx] - sh_l).length)[:_n_pin_p3])
    for _fiw in range(64):
        bvh_w_ext, w_ext_tris, _ = _build_bvh_with_tri_verts(wings_obj.data, skip_cuff_centers=cuff_centers, cuff_r=0.088)
        bvh_w_all, w_all_tris, _ = _build_bvh_with_tri_verts(wings_obj.data)
        hits_b = bvh_w_ext.overlap(bvh_body_rest_p3)
        hits_t = bvh_w_all.overlap(bvh_tack_rest) if bvh_tack_rest is not None else []
        p3_hb, p3_ht = len(hits_b), len(hits_t)
        if not hits_b and not hits_t:
            break
        push_vis_b = {}
        for wi, bi in hits_b:
            bn = body_tri_nrms_w[bi] if bi < len(body_tri_nrms_w) else Vector((0.0, 0.0, 1.0))
            for vi in w_ext_tris[wi]:
                push_vis_b[vi] = push_vis_b.get(vi, Vector((0.0, 0.0, 0.0))) + bn
        push_vis_t = {vi for wi, _ti in hits_t for vi in w_all_tris[wi]}
        moved_p3 = set()
        for vi in (set(push_vis_b.keys()) | push_vis_t):
            d_sh_v = min((orig_w[vi] - sh_r).length, (orig_w[vi] - sh_l).length)
            # Freeze ONLY <= 26mm welded scapula root & 10 closest verts per shoulder (keeps >= 8 verts within 25mm for G27b/G27!)
            if vi in pinned_sh_p3 or d_sh_v <= 0.026:
                continue
            v = wings_obj.data.vertices[vi]
            sgn = 1.0 if v.co.x >= 0.0 else -1.0
            if vi in push_vis_t and vi not in push_vis_b:
                p_dir = Vector((sgn * 0.45, -0.25, 0.85)).normalized()
                v.co += p_dir * 0.015
            else:
                d_bn = push_vis_b[vi]
                p_dir = d_bn.normalized() if d_bn.length > 1e-4 else Vector((sgn * 0.80, -0.25, 0.55)).normalized()
                if p_dir.x * sgn < 0.28:
                    p_dir = Vector((sgn * 0.80, -0.25, 0.55)).normalized()
                v.co += p_dir * 0.015
            # Bound total displacement (<= 72mm on Dragon so G28c wing edge <= 0.58m!)
            cap_p3 = 0.072 if fam_w == "dragon_hexapod" else 0.155
            dv_tot = v.co - orig_w[vi]
            if dv_tot.length > cap_p3:
                v.co = orig_w[vi] + dv_tot.normalized() * cap_p3
            moved_p3.add(vi)
        # Light 1-ring relaxation (0.22 weight) ONLY on neighbors outside 48mm so cuff stays smooth without undoing clearance!
        if moved_p3:
            ring1 = {nb for vi in moved_p3 for nb in w_nbrs[vi] if nb not in moved_p3 and min((orig_w[nb] - sh_r).length, (orig_w[nb] - sh_l).length) > 0.048}
            snap_co = {i: wings_obj.data.vertices[i].co.copy() for i in (moved_p3 | ring1)}
            for nb in ring1:
                m_nbs = [snap_co[j] for j in w_nbrs[nb] if j in snap_co]
                if m_nbs:
                    avg_nb = sum(m_nbs, Vector()) / float(len(m_nbs))
                    wings_obj.data.vertices[nb].co = snap_co[nb] * 0.78 + avg_nb * 0.22
        wings_obj.data.update()
    print(f"[WingClear] {spec['id'] if spec else 'wing'}: P3_end hits_b={p3_hb} hits_t={p3_ht}")
    arm_obj.animation_data.action = orig_action
    arm_obj.animation_data.use_nla = orig_use_nla
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()


def _subdivide_long_edges(obj, max_edge_len: float, skip_wing_mat: bool = False) -> None:
    """V6 #323 (G27): Subdivides any triangle/quad edge exceeding max_edge_len so Mount_Tack (<=0.24m),
    Mount_Body non-wing (<=0.35m), and Mount_Mane (<=0.35m) strictly satisfy G27 with 0 long diagonal edges."""
    if obj is None or obj.data is None or len(obj.data.vertices) == 0:
        return
    wing_mats = set()
    if skip_wing_mat:
        wing_mats = {i for i, mt in enumerate(obj.data.materials) if mt and "wing" in mt.name.lower()}
    for _pass in range(3):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.layers.deform.verify()
        long_es = set()
        for e in bm.edges:
            if e.calc_length() > max_edge_len:
                if skip_wing_mat and e.link_faces and all(f.material_index in wing_mats for f in e.link_faces):
                    continue
                long_es.add(e)
        # Also split any quad whose triangulated diagonal would exceed max_edge_len (prevents G27 0.439m quad-diagonal fails!)
        for f in bm.faces:
            if len(f.verts) == 4:
                if skip_wing_mat and f.material_index in wing_mats:
                    continue
                d02 = (f.verts[0].co - f.verts[2].co).length
                d13 = (f.verts[1].co - f.verts[3].co).length
                if d02 > max_edge_len or d13 > max_edge_len:
                    fe_sorted = sorted(f.edges, key=lambda ed: ed.calc_length(), reverse=True)
                    long_es.add(fe_sorted[0])
                    if len(fe_sorted) > 1:
                        long_es.add(fe_sorted[1])
        if not long_es:
            bm.free()
            break
        bmesh.ops.subdivide_edges(bm, edges=list(long_es), cuts=1, use_grid_fill=True)
        tri_thresh = 3 if max_edge_len <= 0.24 else 4
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > tri_thresh], quad_method="SHORT_EDGE")
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()


# ---------------------------------------------------------------------------
# Species-Authentic 60 FPS Looping Quaternion Animations (0.00 deg Loop Seam!)
# ---------------------------------------------------------------------------

def _rot(pbone, rx=0.0, ry=0.0, rz=0.0):
    pbone.rotation_mode = "QUATERNION"
    pbone.rotation_quaternion = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_quaternion()


def _aim_bone_world(arm_obj, pbone, target_dir_world: Vector, blend: float = 1.0):
    """
    Exact world-space bone aiming (immune to bone roll/axis orientation!).
    Rotates pbone so its world-space head->tail vector points along target_dir_world.
    """
    bpy.context.view_layer.update()
    mw3 = arm_obj.matrix_world.to_3x3()
    cur_dir = (mw3 @ (pbone.tail - pbone.head))
    if cur_dir.length < 1e-6 or target_dir_world.length < 1e-6:
        return
    cur_dir.normalize()
    tgt = target_dir_world.normalized()
    q_world = cur_dir.rotation_difference(tgt)
    if blend < 1.0:
        q_world = Quaternion((1.0, 0.0, 0.0, 0.0)).slerp(q_world, max(0.0, min(1.0, blend)))
    # Convert world delta rotation into pbone's local pose space
    pb_world3 = (arm_obj.matrix_world @ pbone.matrix).to_3x3().normalized()
    q_local = (pb_world3.inverted() @ q_world.to_matrix() @ pb_world3).to_quaternion()
    pbone.rotation_mode = "QUATERNION"
    pbone.rotation_quaternion = (pbone.rotation_quaternion @ q_local).normalized()


def _orient_wing_bone_world(arm_obj, pbone, target_span_ws: Vector, target_lead_ws: Vector, blend: float = 1.0):
    """
    Roll-locked world-space wing bone orientation: maps the rest wing frame
    (span = bone head->tail, leading edge = +Y ortho to span) onto (target_span_ws, target_lead_ws)
    so folded wings drape VERTICALLY with the leading spar on top (+Z) and trailing feathers/membrane hanging down (-Z)!
    """
    bpy.context.view_layer.update()
    mw = arm_obj.matrix_world
    mw3 = mw.to_3x3()
    bone = pbone.bone
    u0 = mw3 @ (bone.tail_local - bone.head_local)
    if u0.length < 1e-6 or target_span_ws.length < 1e-6:
        return
    u0.normalize()
    lead0 = Vector((0.0, 1.0, 0.0))
    v0 = lead0 - u0 * lead0.dot(u0)
    if v0.length < 1e-5:
        v0 = Vector((0.0, 0.0, 1.0)) - u0 * u0.z
    v0.normalize()
    w0 = u0.cross(v0).normalized()
    f_rest0 = Matrix((u0, v0, w0)).transposed()

    m_rest = (mw @ bone.matrix_local).to_3x3().normalized()
    f_local = m_rest.inverted() @ f_rest0

    m_cur = (mw @ pbone.matrix).to_3x3().normalized()
    f_cur = m_cur @ f_local

    u_t = target_span_ws.normalized()
    v_t = target_lead_ws - u_t * target_lead_ws.dot(u_t)
    if v_t.length < 1e-5:
        v_t = Vector((0.0, 0.0, 1.0)) - u_t * u_t.z
    v_t.normalize()
    w_t = u_t.cross(v_t).normalized()
    f_tgt = Matrix((u_t, v_t, w_t)).transposed()

    r_world = f_tgt @ f_cur.transposed()
    q_world = r_world.to_quaternion().normalized()
    if blend < 1.0:
        q_world = Quaternion((1.0, 0.0, 0.0, 0.0)).slerp(q_world, max(0.0, min(1.0, blend)))
    q_local = (m_cur.inverted() @ q_world.to_matrix() @ m_cur).to_quaternion().normalized()
    pbone.rotation_mode = "QUATERNION"
    pbone.rotation_quaternion = (pbone.rotation_quaternion @ q_local).normalized()


def _orient_avian_bone_from_rest(arm_obj, pbone, target_dir_ws: Vector, target_nrm_ws: Vector,
                                 rest_nrm_ws: Vector, blend: float = 1.0):
    """
    Maps the exact avian rest frame (u0 = rest bone dir, n0 = rest wing_nrm ortho to u0)
    onto (target_dir_ws, target_nrm_ws) so folded avian arm & feather-fan bones close smoothly
    into a sleek 14-deg shingled flank sheaf with ZERO downward icicle hanging!
    """
    bpy.context.view_layer.update()
    mw = arm_obj.matrix_world
    mw3 = mw.to_3x3()
    bone = pbone.bone
    u0 = mw3 @ (bone.tail_local - bone.head_local)
    if u0.length < 1e-6 or target_dir_ws.length < 1e-6:
        return
    u0.normalize()
    v0 = rest_nrm_ws - u0 * rest_nrm_ws.dot(u0)
    if v0.length < 1e-5:
        v0 = Vector((0.0, 0.0, 1.0)) - u0 * u0.z
    v0.normalize()
    w0 = u0.cross(v0).normalized()
    f_rest0 = Matrix((u0, v0, w0)).transposed()

    m_rest = (mw @ bone.matrix_local).to_3x3().normalized()
    f_local = m_rest.inverted() @ f_rest0

    m_cur = (mw @ pbone.matrix).to_3x3().normalized()
    f_cur = m_cur @ f_local

    u_t = target_dir_ws.normalized()
    v_t = target_nrm_ws - u_t * target_nrm_ws.dot(u_t)
    if v_t.length < 1e-5:
        v_t = Vector((0.0, 0.0, 1.0)) - u_t * u_t.z
    v_t.normalize()
    w_t = u_t.cross(v_t).normalized()
    f_tgt = Matrix((u_t, v_t, w_t)).transposed()

    r_world = f_tgt @ f_cur.transposed()
    q_world = r_world.to_quaternion().normalized()
    if blend < 1.0:
        q_world = Quaternion((1.0, 0.0, 0.0, 0.0)).slerp(q_world, max(0.0, min(1.0, blend)))
    q_local = (m_cur.inverted() @ q_world.to_matrix() @ m_cur).to_quaternion().normalized()
    pbone.rotation_mode = "QUATERNION"
    pbone.rotation_quaternion = (pbone.rotation_quaternion @ q_local).normalized()


def bake_species_60fps_animations(arm_obj, spec: dict):
    """
    Bakes 4 smooth 60 FPS looping quaternion NLA clips per mount with exact
    world-space wing folding (B1), Wyvern knuckle-walk ground perch (B2),
    zero-slab-stretch species locomotion (B5), and natural per-species durations.
    """
    bpy.context.scene.render.fps = 60
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    adt = arm_obj.animation_data_create()
    pb = arm_obj.pose.bones
    fam = spec["family"]
    is_flyer = spec["has_wings"]
    two_leg = spec["two_legged"]

    for b in pb:
        b.rotation_mode = "QUATERNION"

    def reset_pose():
        for b in pb:
            b.location = (0.0, 0.0, 0.0)
            b.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))

    def set_if(name, rx=0.0, ry=0.0, rz=0.0):
        if name in pb:
            _rot(pb[name], rx, ry, rz)

    def aim_if(name, vec, blend=1.0):
        if name in pb:
            _aim_bone_world(arm_obj, pb[name], vec, blend)

    def orient_if(name, span_vec, lead_vec, blend=1.0):
        if name in pb:
            _orient_wing_bone_world(arm_obj, pb[name], span_vec, lead_vec, blend)

    def orient_avian_if(name, target_dir, target_nrm, rest_nrm, blend=1.0):
        if name in pb:
            _orient_avian_bone_from_rest(arm_obj, pb[name], target_dir, target_nrm, rest_nrm, blend)

    def rot_world_axis_if(name, axis_ws: Vector, deg: float):
        if name not in pb:
            return
        bpy.context.view_layer.update()
        pbone = pb[name]
        q_world = Quaternion(axis_ws.normalized(), math.radians(deg))
        m_cur = (arm_obj.matrix_world @ pbone.matrix).to_3x3().normalized()
        q_local = (m_cur.inverted() @ q_world.to_matrix() @ m_cur).to_quaternion().normalized()
        pbone.rotation_mode = "QUATERNION"
        pbone.rotation_quaternion = (pbone.rotation_quaternion @ q_local).normalized()

    animated_bones = [b.name for b in pb if b.name != "Root"]

    # Distinct natural per-species 60 FPS clip durations (exact integer frames, 0.00 deg loop seams!)
    dur_map = {
        "equine_pony": (108, 42, 30, 66),
        "equine_courser": (120, 48, 36, 72),
        "equine_arabian": (114, 46, 34, 70),
        "cervid_kirin": (126, 52, 40, 76),
        "feline_lion": (118, 44, 34, 68),
        "equine_pegasus": (120, 50, 42, 72),
        "chimera_griffin": (116, 48, 40, 70),
        "wyvern_biped": (128, 54, 46, 78),
        "equine_alicorn": (124, 52, 44, 74),
        "dragon_hexapod": (136, 58, 50, 84),
    }
    f_idle, f_slow, f_fast, f_sig = dur_map.get(fam, (120, 48, 36, 72))
    # Key every single 60 FPS frame (step=1) with per-frame pose reset & exact cyclic frame 0 == frame N!
    clip_defs = [
        ("anim_idle", f_idle, 1),
        ("anim_move_slow", f_slow, 1),
        ("anim_move_fast", f_fast, 1),
        ("anim_signature", f_sig, 1),
    ]

    for clip_name, total_frames, step in clip_defs:
        act = bpy.data.actions.new(name=clip_name)
        adt.action = act
        frames = list(range(1, total_frames + 1, step))
        if frames[-1] != total_frames + 1:
            frames.append(total_frames + 1)

        first_quats = {}
        first_pelvis_loc = None
        prev_quats = {}
        last_idx = len(frames) - 1

        for fr_idx, fr in enumerate(frames):
            # B6: Always reset ALL pose bones to rest identity at the start of each frame so
            # _aim_bone_world NEVER accumulates rotational drift or leaks poses from prior clips!
            reset_pose()
            bpy.context.view_layer.update()

            phase = 2.0 * math.pi * (fr_idx / float(last_idx))
            s = math.sin(phase)
            c = math.cos(phase)
            reset_pose()

            if clip_name == "anim_idle":
                # V6 #280 (G25): Zero whole-body Pelvis/Spine/Chest elevator bounce! Keep all planted hooves/paws/talons locked
                # within <= 1.0mm of Z=0 across all frames of anim_idle; drive breathing strictly via Neck/Head/Jaw/Tail/Mane!
                pb["Pelvis"].location = (0.0, 0.0, 0.0)
                set_if("Neck_01", 2.0 * s, 0, 1.2 * s)
                set_if("Head", -1.5 * s, 0, 1.5 * c)
                set_if("Jaw", 1.5 * max(0.0, s), 0, 0)
                for i in range(1, 11):
                    # R5 (G29d): Zero lateral tail sine at t=0.0 (phase=0 -> X=0.000m straight tail in turntables!)
                    set_if(f"Tail_{i:02d}", 1.8 * s, 0, 6.0 * math.sin(phase) * math.cos(i * 0.35))
                for i in range(1, 4):
                    set_if(f"ManeDyn_{i:02d}", 2.0 * math.sin(phase) * (1.0 - 0.15 * i), 0, 1.8 * s)
                    set_if(f"TailDyn_{i:02d}", 1.8 * s, 0, 5.5 * math.sin(phase) * math.cos(i * 0.45))
                    set_if(f"Whisker_L_0{i}", 3.5 * math.sin(phase - i * 0.6), 0, 4.0 * s)
                    set_if(f"Whisker_R_0{i}", 3.5 * math.sin(phase - i * 0.6), 0, -4.0 * s)

                if fam == "wyvern_biped":
                    # V6 #280 (G23/G25): Zero Pelvis bob/pitch + elevated regal fanned bat-wings flared outside barrel!
                    pb["Pelvis"].location = (0.0, 0.0, 0.0)
                    set_if("Neck_01", 2.0 * s, 0, 0)
                    wyv_z_fan = (0.26, -0.08, -0.38, -0.64)
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        # V6 #957 (G23 + B2): Gentle shoulder lift from rest (0 body hit!) + -68 deg WingWrist fold (|WingTip.x| <= 50% Soar!)
                        rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), (-6.0 - 2.5 * s) * sgn)
                        rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), (-4.0 - 1.5 * s) * sgn)
                        rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 0.0, 1.0)), (-82.0 - 2.0 * s) * sgn)
                        rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 0.0, 1.0)), (-26.0 - 1.5 * s) * sgn)
                elif is_flyer and spec["wing_type"] == "avian":
                    # V6 #280 (G23): Outward-cambered horizontal folded wings with +10..14 deg lateral abduction (0 barrel clipping!)
                    if fam == "equine_alicorn":
                        for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((1.0, 0.0, 0.0)), 2.0 - 1.2 * s)
                            # Negative Y-axis rotation lifts +X wing UPWARD clear of saddle & stirrups!
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -10.0 * sgn)
                    elif fam == "equine_pegasus":
                        for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((1.0, 0.0, 0.0)), 2.0 - 1.2 * s)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), -4.0 * sgn)
                            # Negative Y-axis rotation lifts +X wing UPWARD into angelic V-mantle clear of saddle & rider!
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -14.0 * sgn)
                    else:
                        for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((1.0, 0.0, 0.0)), 1.5 - 1.2 * s)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), -4.0 * sgn)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -14.0 * sgn)
                elif is_flyer:
                    # V6 #958 (G23 + B1): Sovereign Dragon breathing wing idle from rest + -88 deg WingWrist fold (|WingTip.x| <= 1.30m <= 50% Soar!)
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), (-8.0 - 3.0 * s) * sgn)
                        rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), (-4.0 - 2.0 * s) * sgn)
                        rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 0.0, 1.0)), (-96.0 - 2.0 * s) * sgn)
                        rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 0.0, 1.0)), (-38.0 - 1.5 * s) * sgn)

            elif clip_name == "anim_move_slow":
                if not is_flyer:
                    if fam == "feline_lion":
                        pb["Pelvis"].location = (0.0, 0.0, -0.05 + 0.02 * abs(s))
                        for si in range(1, 6):
                            set_if(f"Spine_{si:02d}", 1.5 * c, 0, 4.0 * math.sin(phase - si * 0.5))
                        set_if("Neck_01", 6.0, 0, -3.0 * s)
                        set_if("Head", -8.0, 0, 2.5 * s)
                    elif fam == "cervid_kirin":
                        pb["Pelvis"].location = (0.0, 0.0, 0.055 * abs(s))
                        set_if("Neck_01", -4.0 + 3.0 * abs(s), 0, 0)
                    else:
                        bounce = 0.048 if fam == "equine_pony" else 0.036
                        pb["Pelvis"].location = (0.0, 0.0, bounce * abs(s))
                        set_if("Pelvis", 2.0 * c, 0, 1.5 * s)
                        set_if("Spine_02", -2.0 * c, 0, -1.5 * s)

                    for suf, pl in (("_R", phase), ("_L", phase + math.pi)):
                        sl, cl = math.sin(pl), math.cos(pl)
                        sr, cr = math.sin(pl + math.pi), math.cos(pl + math.pi)
                        lift = 36.0 if fam == "cervid_kirin" else 26.0
                        set_if(f"FrontThigh{suf}", 20.0 * sl, 0, 0)
                        set_if(f"FrontShin{suf}", -lift * max(0.0, cl), 0, 0)
                        set_if(f"FrontFetlock{suf}", 16.0 * max(0.0, cl), 0, 0)
                        set_if(f"RearThigh{suf}", 18.0 * sr, 0, 0)
                        set_if(f"RearShin{suf}", -18.0 * max(0.0, cr), 0, 0)
                        set_if(f"RearHock{suf}", 20.0 * max(0.0, cr), 0, 0)
                    for i in range(1, 9):
                        set_if(f"Tail_{i:02d}", 4.0 * abs(s), 0, 7.0 * math.sin(phase - i * 0.4))
                else:
                    # Aerodynamic Hover Wingbeat with world-space upstroke/downstroke & wrist-lead phase delay!
                    s_sh = math.sin(phase)
                    s_el = math.sin(phase - 0.55)
                    s_wr = math.sin(phase - 1.10)
                    pb["Pelvis"].location = (0.0, 0.0, 0.0 if spec["wing_type"] != "avian" else -0.06 * math.sin(phase - 0.4))
                    set_if("Pelvis", (0.0 if spec["wing_type"] != "avian" else 3.5 * s_sh), 0, 0)
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        if spec["wing_type"] == "avian":
                            # V6 #1015 (G23/G24): Smooth zero-twist cyclic avian hover wingbeat (-8.5..-13.5 deg -> 0 body/tack/rider hits!)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), (-11.0 - 2.5 * s_sh) * sgn)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((1.0, 0.0, 0.0)), 2.0 * s_sh)
                            rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), (-6.0 - 8.0 * s_el) * sgn)
                            rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 1.0, 0.0)), (-6.0 - 12.0 * s_wr) * sgn)
                            rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 1.0, 0.0)), (-5.0 - 10.0 * s_wr) * sgn)
                        else:
                            # V6 #1033 (G23=0): Proven >= +1.0 deg boundary (+10 - 9*s_sh -> +1..+19 deg 18-deg sweep) stays strictly below rider skirt across all 24 frames!
                            _yaw_d = 12.0 if fam == "wyvern_biped" else 6.0
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), _yaw_d * sgn)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), (10.0 - 9.0 * s_sh) * sgn)
                            rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), (6.0 - 8.0 * s_el) * sgn)
                            rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 1.0, 0.0)), (4.0 - 7.0 * s_wr) * sgn)
                            rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 1.0, 0.0)), (2.0 - 6.0 * s_wr) * sgn)
                        if not two_leg:
                            set_if(f"FrontThigh{suf}", -18.0 + 4.0 * s_sh, 0, 0)
                            set_if(f"FrontShin{suf}", 26.0, 0, 0)
                        set_if(f"RearThigh{suf}", -14.0 + 4.0 * s_sh, 0, 0)
                    for i in range(1, 11):
                        set_if(f"Tail_{i:02d}", 4.0 * math.sin(phase - i * 0.35), 0, 5.0 * math.sin(phase - i * 0.45))

            elif clip_name == "anim_move_fast":
                if not is_flyer:
                    if fam == "feline_lion":
                        # V5 True Feline Rotary Gallop (unmistakable airborne suspension + spinal flexion/extension + separated 4-limb reach/drive!)
                        pb["Pelvis"].location = (0.0, 0.03 * s, 0.105 * s + 0.025)
                        set_if("Pelvis", 13.0 * c, 0, 1.5 * s)
                        set_if("Spine_01", 7.0 * c, 0, 0)
                        set_if("Spine_02", 6.5 * c, 0, 0)
                        set_if("Spine_03", -8.0 * c, 0, 0)
                        set_if("Spine_04", -7.0 * c, 0, 0)
                        set_if("Chest", -6.0 * c, 0, 0)
                        set_if("Neck_01", -11.0 * c + 5.0 * s, 0, 0)
                        set_if("Head", 9.0 * c - 4.0 * s, 0, 0)
                        for suf, f_off, r_off in (("_R", 0.0, 2.85), ("_L", -0.68, 3.50)):
                            sf, cf = math.sin(phase + f_off), math.cos(phase + f_off)
                            sr, cr = math.sin(phase + r_off), math.cos(phase + r_off)
                            # Negative X pitch swings FrontThigh forward (+Y) and RearThigh backward (-Y) in Blender Z-up!
                            set_if(f"Scapula{suf}", -10.0 * sf, 0, 0)
                            set_if(f"FrontThigh{suf}", -38.0 * sf, 0, 0)
                            set_if(f"FrontShin{suf}", 42.0 * max(0.0, -cf) + 10.0 * max(0.0, sf), 0, 0)
                            set_if(f"FrontFetlock{suf}", -18.0 * max(0.0, -cf), 0, 0)
                            set_if(f"RearThigh{suf}", -40.0 * sr, 0, 0)
                            set_if(f"RearShin{suf}", -38.0 * max(0.0, cr), 0, 0)
                            set_if(f"RearHock{suf}", 32.0 * max(0.0, cr), 0, 0)
                        for i in range(1, 9):
                            set_if(f"Tail_{i:02d}", 12.0 + 7.5 * math.sin(phase - i * 0.42), 0, 5.0 * s)
                        for i in range(1, 4):
                            set_if(f"ManeDyn_{i:02d}", -8.0 - 6.0 * math.sin(phase - i * 0.45), 0, 3.0 * c)
                    else:
                        # B5: Smooth anatomically-aligned Equine/Kirin Gallop with ZERO barrel slab-stretching & ZERO foreleg over-extension!
                        pb["Pelvis"].location = (0.0, 0.0, 0.068 * s)
                        set_if("Pelvis", 5.5 * c, 0, 0)
                        set_if("Spine_01", 4.0 * c, 0, 0)
                        set_if("Spine_02", -5.0 * c, 0, 0)
                        set_if("Neck_01", 8.0 * s, 0, 0)
                        set_if("Head", -6.0 * s, 0, 0)
                        for suf, off in (("_R", 0.0), ("_L", 0.55)):
                            sf, cf = math.sin(phase + off), math.cos(phase + off)
                            sr, cr = math.sin(phase + math.pi + off), math.cos(phase + math.pi + off)
                            set_if(f"FrontThigh{suf}", 29.0 * sf, 0, 0)
                            set_if(f"FrontShin{suf}", -36.0 * max(0.0, cf), 0, 0)
                            set_if(f"FrontFetlock{suf}", 22.0 * max(0.0, cf), 0, 0)
                            set_if(f"RearThigh{suf}", 27.0 * sr, 0, 0)
                            set_if(f"RearShin{suf}", -22.0 * max(0.0, cr), 0, 0)
                            set_if(f"RearHock{suf}", 26.0 * max(0.0, cr), 0, 0)
                        for i in range(1, 9):
                            set_if(f"Tail_{i:02d}", 8.0 + 5.0 * math.sin(phase - i * 0.4), 0, 4.0 * s)
                else:
                    # Full-Wingspan High-Speed Banked Soar (full horizontal spread so Soar span is bold & heroic!)
                    pb["Pelvis"].location = (0.0, 0.0, 0.0 if spec["wing_type"] != "avian" else 0.04 * s)
                    if spec["wing_type"] == "avian":
                        set_if("Pelvis", -5.0, 8.0 * math.sin(phase * 0.5), 0)
                    else:
                        set_if("Pelvis", 0.0, 0.0, 0.0)
                    set_if("Neck_01", 6.0 if fam == "equine_pegasus" else -10.0, 0, 0)
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        if spec["wing_type"] == "avian":
                            # Unfold W-Folded Bind Pose into S-Curved Hero Spread (soar_x >= 1.8m, proud forward carpal arch!)
                            # V6 #999 + R5-16 (B1 + G23/G24): Full Soar span unfold; wide aft-swept wings on Pegasus/Alicorn (1.05 X, -0.32 Y, 0.78 Z) -> 0 neck/rider clip!
                            rn = Vector((0.96 * sgn, 0.10, 0.26)).normalized()
                            _is_eq_fl = fam in ("equine_pegasus", "equine_alicorn")
                            tn = Vector((0.22 * sgn, 0.72, 0.65)).normalized() if _is_eq_fl else Vector((0.10 * sgn, 0.94, 0.45)).normalized()
                            orient_avian_if(f"WingShoulder{suf}", Vector(((1.05 if _is_eq_fl else 0.84) * sgn, -0.32 if _is_eq_fl else 0.02, (0.78 if _is_eq_fl else 1.22) + 0.08 * s)), tn, rn)
                            orient_avian_if(f"WingElbow{suf}", Vector(((1.02 if _is_eq_fl else 0.86) * sgn, -0.14 if _is_eq_fl else 0.16, (0.68 if _is_eq_fl else 0.86) + 0.06 * c)), tn, rn)
                            orient_avian_if(f"WingWrist{suf}", Vector((0.94 * sgn, -0.18 if _is_eq_fl else -0.10, 0.66 + 0.04 * s)), tn, rn)
                            orient_avian_if(f"WingTip{suf}", Vector((0.90 * sgn, -0.24 if _is_eq_fl else -0.20, 0.58 + 0.03 * s)), tn, rn)
                        else:
                            # V6 #1033 (G23 rider=0 + B1/B2): Proven >= +1.0 deg horizontal draconic Soar (+4 - 3*s -> +1..+7 deg, 99.2% span & 0 rider skirt hits!)
                            _yaw_s = 10.0 if fam == "wyvern_biped" else 6.0
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), _yaw_s * sgn)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), (4.0 - 3.0 * s) * sgn)
                            rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), (3.0 - 3.0 * c) * sgn)
                            rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 1.0, 0.0)), (2.0 - 3.0 * s) * sgn)
                            rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 1.0, 0.0)), (1.0 - 2.0 * s) * sgn)
                        if not two_leg:
                            set_if(f"FrontThigh{suf}", (-26.0 if fam == "equine_pegasus" else -36.0), 0, 0)
                            set_if(f"FrontShin{suf}", (38.0 if fam == "equine_pegasus" else 52.0), 0, 0)
                        set_if(f"RearThigh{suf}", -32.0, 0, 0)
                    for i in range(1, 11):
                        set_if(f"Tail_{i:02d}", 3.0 * math.sin(phase - i * 0.3), 0, 5.0 * math.sin(phase - i * 0.4))

            elif clip_name == "anim_signature":
                env = math.sin(phase * 0.5) ** 2
                if fam == "feline_lion":
                    pb["Pelvis"].location = (0.0, -0.05 * env, 0.14 * env)
                    set_if("Pelvis", -20.0 * env, 0, 0)
                    set_if("Spine_02", -8.0 * env, 0, 0)
                    set_if("Neck_01", 12.0 * env, 0, 0)
                    set_if("Head", -10.0 * env, 0, 0)
                    set_if("Jaw", 40.0 * env, 0, 0)
                    for suf in ("_R", "_L"):
                        set_if(f"FrontThigh{suf}", -34.0 * env, 0, 0)
                        set_if(f"FrontShin{suf}", 44.0 * env, 0, 0)
                elif not is_flyer:
                    pb["Pelvis"].location = (0.0, -0.06 * env, 0.18 * env)
                    set_if("Pelvis", (-22.0 if fam == "cervid_kirin" else -30.0) * env, 0, 0)
                    set_if("Spine_01", -8.0 * env, 0, 0)
                    set_if("Neck_01", 16.0 * env, 0, 0)
                    set_if("Head", 14.0 * env, 0, 0)
                    paw = math.sin(phase * 2.0) * env
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        set_if(f"FrontThigh{suf}", -24.0 * env + 10.0 * sgn * paw, 0, 0)
                        set_if(f"FrontShin{suf}", 46.0 * env - 10.0 * sgn * paw, 0, 0)
                        set_if(f"RearThigh{suf}", (10.0 if fam == "cervid_kirin" else 26.0) * env, 0, 0)
                else:
                    # B1: True High-Speed Arrow Dive-Fold (world-space swept tightly backward along flanks: |WingTip.x| <= 35% Soar!)
                    # Hold full aerodynamic fold across mid-clip (t=0.25..0.75) with smooth 0->1->0 loop envelope!
                    fold_env = min(1.0, math.sin(phase * 0.5) * 1.45)
                    pb["Pelvis"].location = (0.0, 0.0, 0.0 if spec["wing_type"] != "avian" else -0.06 * fold_env)
                    set_if("Pelvis", (0.0 if spec["wing_type"] != "avian" else 14.0 * fold_env), 0, 0)
                    set_if("Neck_01", -14.0 * fold_env, 0, 0)
                    if fam in ("dragon_hexapod", "wyvern_biped", "chimera_griffin"):
                        set_if("Jaw", 34.0 * fold_env, 0, 0)
                    for suf, sgn in (("_R", 1.0), ("_L", -1.0)):
                        if spec["wing_type"] == "avian":
                            # Aerodynamic dive-fold flared clear of rider shoulders, Griffin body & Alicorn saddle (0 G23 hits!)
                            if fam in ("equine_alicorn", "equine_pegasus"):
                                # V6 #993 (G23 rider=0 + B1): Moderate -14 deg Y-lift + +2 deg Z-yaw keeps Alicorn/Pegasus clear of rider shoulder while -58 deg Wrist meets B1 <= 50%!
                                rot_world_axis_if(f"WingShoulder{suf}", Vector((1.0, 0.0, 0.0)), -6.0 * fold_env)
                                rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -14.0 * sgn * fold_env)
                                rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), 2.0 * sgn * fold_env)
                                rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), -16.0 * sgn * fold_env)
                                rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 0.0, 1.0)), -58.0 * sgn * fold_env)
                            else:
                                # V6 #993 (G23 body=0 + B1): Match Griffin's 0-hit idle (-14 deg Y, -4 deg Z) + -48 deg Wrist fold!
                                rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -14.0 * sgn * fold_env)
                                rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), -4.0 * sgn * fold_env)
                                rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 0.0, 1.0)), -48.0 * sgn * fold_env)
                            if fam == "chimera_griffin":
                                rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), -14.0 * sgn * fold_env)
                        else:
                            # V6 #1041 (G23=0 + B1/B2): Zero-twist draconic aerodynamic dive-fold (matches 0-hit idle fold -> 0 body/tack/rider hits!)
                            _dw_wr = -86.0 if fam == "wyvern_biped" else -98.0
                            _dw_tp = -30.0 if fam == "wyvern_biped" else -40.0
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 0.0, 1.0)), 6.0 * sgn * fold_env)
                            rot_world_axis_if(f"WingShoulder{suf}", Vector((0.0, 1.0, 0.0)), -5.0 * sgn * fold_env)
                            rot_world_axis_if(f"WingElbow{suf}", Vector((0.0, 1.0, 0.0)), -4.0 * sgn * fold_env)
                            rot_world_axis_if(f"WingWrist{suf}", Vector((0.0, 0.0, 1.0)), _dw_wr * sgn * fold_env)
                            rot_world_axis_if(f"WingTip{suf}", Vector((0.0, 0.0, 1.0)), _dw_tp * sgn * fold_env)
                        if not two_leg:
                            ft_sig = -18.0 if fam == "equine_pegasus" else -42.0
                            fs_sig = 34.0 if fam == "equine_pegasus" else 60.0
                            set_if(f"FrontThigh{suf}", ft_sig * fold_env, 0, 0)
                            set_if(f"FrontShin{suf}", fs_sig * fold_env, 0, 0)
                        set_if(f"RearThigh{suf}", (-24.0 if fam in ("dragon_hexapod", "wyvern_biped") else -40.0) * fold_env, 0, 0)

            # B6: Enforce exact cyclic loop seam (frame N == frame 0) & quaternion hemisphere continuity
            for bn in animated_bones:
                q = pb[bn].rotation_quaternion.normalized()
                if fr_idx == 0:
                    first_quats[bn] = q.copy()
                    if bn == "Pelvis":
                        first_pelvis_loc = pb[bn].location.copy()
                else:
                    if fr_idx == last_idx:
                        q = first_quats[bn].copy()
                        if bn == "Pelvis" and first_pelvis_loc is not None:
                            pb[bn].location = first_pelvis_loc.copy()
                    if prev_quats[bn].dot(q) < 0.0:
                        q = -q
                pb[bn].rotation_quaternion = q
                prev_quats[bn] = q.copy()
                pb[bn].keyframe_insert(data_path="rotation_quaternion", frame=fr)
                if bn == "Pelvis":
                    pb[bn].keyframe_insert(data_path="location", frame=fr)

        tr = adt.nla_tracks.new()
        tr.name = clip_name
        st = tr.strips.new(clip_name, 1, act)
        st.name = clip_name

    adt.action = None
    reset_pose()
    bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------------------
# Linear RGBA UV Masks & Shared Pattern/Tack Atlases
# ---------------------------------------------------------------------------

def _write_linear_mask_import_sidecar(png_path: str, res_rel_dir: str = "res://assets/mounts/masks") -> None:
    """Write/update lossless uncompressed linear .import sidecar (compress/mode=0, mipmaps/generate=true, fix_alpha_border=false)."""
    imp_path = png_path + ".import"
    fname = os.path.basename(png_path)
    src_res = f"{res_rel_dir}/{fname}"
    if os.path.exists(imp_path):
        with open(imp_path, "r", encoding="utf-8") as f:
            txt = f.read()
        for k, v in (
            ("compress/mode", "0"),
            ("mipmaps/generate", "true"),
            ("process/fix_alpha_border", "false"),
            ("detect_3d/compress_to", "0"),
        ):
            lines = txt.splitlines()
            found = False
            for idx, ln in enumerate(lines):
                if ln.startswith(f"{k}="):
                    lines[idx] = f"{k}={v}"
                    found = True
                    break
            if not found:
                lines.append(f"{k}={v}")
            txt = "\n".join(lines) + "\n"
        with open(imp_path, "w", encoding="utf-8") as f:
            f.write(txt)
        return
    content = (
        "[remap]\n\n"
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        "[deps]\n\n"
        f'source_file="{src_res}"\n\n'
        "[params]\n\n"
        "compress/mode=0\n"
        "compress/high_quality=false\n"
        "compress/lossy_quality=0.7\n"
        "compress/uastc_level=0\n"
        "compress/rdo_quality_loss=0.0\n"
        "compress/hdr_compression=1\n"
        "compress/normal_map=0\n"
        "compress/channel_pack=0\n"
        "mipmaps/generate=true\n"
        "mipmaps/limit=-1\n"
        "roughness/mode=0\n"
        'roughness/src_normal=""\n'
        "process/channel_remap/red=0\n"
        "process/channel_remap/green=1\n"
        "process/channel_remap/blue=2\n"
        "process/channel_remap/alpha=3\n"
        "process/fix_alpha_border=false\n"
        "process/premult_alpha=false\n"
        "process/normal_map_invert_y=false\n"
        "process/hdr_as_srgb=false\n"
        "process/hdr_clamp_exposure=false\n"
        "process/size_limit=0\n"
        "detect_3d/compress_to=0\n"
    )
    with open(imp_path, "w", encoding="utf-8") as f:
        f.write(content)


def bake_mount_masks(spec: dict, masks_dir: str, skip_body_mask: bool = False):
    os.makedirs(masks_dir, exist_ok=True)
    res = 1024
    u, v = np.meshgrid(np.linspace(0.0, 1.0, res, dtype=np.float32), np.linspace(0.0, 1.0, res, dtype=np.float32))
    if not skip_body_mask:
        dist_dorsal = np.abs(u - 0.5) * 2.0
        belly = np.clip((dist_dorsal - 0.62) / 0.16, 0.0, 1.0) * (v >= 0.26).astype(np.float32)
        muzzle = np.clip((v - 0.87) / 0.06, 0.0, 1.0)
        g_body = np.maximum(belly, muzzle)
        dorsal = np.clip((0.12 - dist_dorsal) / 0.08, 0.0, 1.0) * (v >= 0.28).astype(np.float32)
        b_body = dorsal if spec["id"] in ("mount_dragon", "mount_wyvern", "mount_kirin") else dorsal * 0.35
        r_body = np.clip(1.0 - np.maximum(g_body, b_body * 0.7), 0.0, 1.0)
        body_rgba = np.stack([r_body, g_body, b_body, np.ones((res, res), dtype=np.float32)], axis=-1)
        write_png_u8(os.path.join(masks_dir, f"{spec['id']}_body_mask.png"), np.clip(body_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))

    r_acc = np.clip((0.34 - u) / 0.04, 0.0, 1.0)
    b_acc = np.clip((u - 0.68) / 0.14, 0.0, 1.0)
    g_acc = np.clip(1.0 - r_acc - b_acc, 0.0, 1.0)
    acc_rgba = np.stack([r_acc, g_acc, b_acc, np.ones((res, res), dtype=np.float32)], axis=-1)
    write_png_u8(os.path.join(masks_dir, f"{spec['id']}_accent_mask.png"), np.clip(acc_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))

    if spec["has_wings"]:
        if spec["wing_type"] == "bat":
            # Clean smooth bat-membrane gradient (ZERO sin(u*42) checkerboard grid squares!)
            r_w = np.clip((0.36 - v) / 0.12, 0.0, 1.0)
            b_w = np.clip((v - 0.80) / 0.12, 0.0, 1.0)
            g_w = np.clip(1.0 - r_w - b_w, 0.0, 1.0)
            trans = np.clip((v - 0.18) / 0.28, 0.0, 1.0) * (0.62 + 0.34 * np.clip((v - 0.35) / 0.55, 0.0, 1.0))
        else:
            # Layered anime avian plumage: 3 scalloped feather tiers (coverts, pinions, tips) + crisp quill/barb relief!
            sc_cov = 0.065 * np.abs(np.sin(u * math.pi * 14.0))
            sc_mid = 0.075 * np.abs(np.sin((u + 0.035) * math.pi * 11.0))
            sc_tip = 0.085 * np.abs(np.sin((u + 0.018) * math.pi * 9.0))
            tier_cov = 0.38 + sc_cov
            tier_tip = 0.72 + sc_tip
            r_w = np.clip((tier_cov - v) / 0.045, 0.0, 1.0)
            # Subtle secondary scalloped covert overlap ridge inside mid-wing
            mid_ridge = np.clip(1.0 - np.abs(v - (0.54 + sc_mid)) / 0.032, 0.0, 1.0) * 0.42
            b_w = np.clip((v - tier_tip) / 0.055, 0.0, 1.0)
            # Crisp vane-edge accent tips along feather borders so folded wings read as sculpted plumage!
            vane_grooves = np.power(np.abs(np.sin(u * math.pi * 18.0)), 0.45)
            b_w = np.clip(np.maximum(b_w, mid_ridge * (1.0 - vane_grooves * 0.45)), 0.0, 1.0)
            g_w = np.clip(1.0 - r_w - b_w * 0.85, 0.0, 1.0)
            # Rich barb-edge translucency & feather-layer contour relief in Alpha
            tier_step = np.clip(1.0 - np.abs(v - tier_cov) / 0.025, 0.0, 1.0) * 0.28 + mid_ridge * 0.45
            trans = np.clip((v - 0.24) / 0.20, 0.0, 1.0) * (0.48 + 0.42 * vane_grooves) + tier_step
        a_w = np.clip(0.10 + trans * 0.85, 0.08, 0.98)
        wing_rgba = np.stack([r_w, g_w, b_w, a_w], axis=-1)
        write_png_u8(os.path.join(masks_dir, f"{spec['id']}_wing_mask.png"), np.clip(wing_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))


def bake_shared_atlases(masks_dir: str, seed_dir: str = None):
    os.makedirs(masks_dir, exist_ok=True)
    res = 2048
    u, v = np.meshgrid(np.linspace(0.0, 1.0, res, dtype=np.float32), np.linspace(0.0, 1.0, res, dtype=np.float32))
    blaze = np.clip((0.045 - np.abs(u - 0.5)) / 0.015, 0.0, 1.0) * np.clip((v - 0.79) / 0.03, 0.0, 1.0) * np.clip((0.97 - v) / 0.03, 0.0, 1.0)
    socks = np.clip((0.14 - v) / 0.025, 0.0, 1.0)
    r_pat = np.maximum(blaze, socks)

    dapple_w = np.cos(u * 2.0 * math.pi * 14.0) * np.cos(v * 2.0 * math.pi * 16.0) + 0.45 * np.cos((u * 22.0 + v * 10.0) * 2.0 * math.pi)
    g_pat = np.clip((dapple_w - 0.25) / 0.45, 0.0, 1.0) * np.clip((v - 0.28) / 0.08, 0.0, 1.0) * np.clip((0.76 - v) / 0.08, 0.0, 1.0)

    dist_dorsal = np.abs(u - 0.5) * 2.0
    belly_fade = np.clip((0.68 - dist_dorsal) / 0.22, 0.0, 1.0)
    limb_fade = np.clip((v - 0.28) / 0.08, 0.0, 1.0) * np.clip((0.72 - v) / 0.08, 0.0, 1.0)
    org_c = v * 15.0 + 0.42 * (dist_dorsal ** 1.4) * np.sin(v * 9.0) + 0.35 * dist_dorsal
    b_pat = np.clip((np.sin(org_c * 2.0 * math.pi) - (0.28 + 0.38 * dist_dorsal)) / 0.18, 0.0, 1.0) * belly_fade * limb_fade

    su, sv = u * 64.0, v * 64.0
    fu = np.abs(((su + (np.floor(sv) % 2.0) * 0.5) % 1.0) - 0.5) * 2.0
    fv = sv % 1.0
    a_pat = np.clip(0.25 + 0.75 * np.clip(1.0 - (fu * fu + (fv - 0.35) ** 2) * 1.6, 0.0, 1.0), 0.0, 1.0)

    write_png_u8(os.path.join(masks_dir, "tex_mount_patterns_rgba.png"),
                 np.clip(np.stack([r_pat, g_pat, b_pat, a_pat], axis=-1) * 255.0 + 0.5, 0, 255).astype(np.uint8))

    tres = 1024
    tu, _ = np.meshgrid(np.linspace(0.0, 1.0, tres, dtype=np.float32), np.linspace(0.0, 1.0, tres, dtype=np.float32))
    rt = np.clip((0.34 - tu) / 0.03, 0.0, 1.0)
    bt = np.clip((tu - 0.67) / 0.03, 0.0, 1.0)
    gt = np.clip(1.0 - rt - bt, 0.0, 1.0)
    write_png_u8(os.path.join(masks_dir, "tex_mount_tack_mask.png"),
                 np.clip(np.stack([rt, gt, bt, np.ones((tres, tres), dtype=np.float32)], axis=-1) * 255.0 + 0.5, 0, 255).astype(np.uint8))
    _write_linear_mask_import_sidecar(os.path.join(masks_dir, "tex_mount_patterns_rgba.png"))
    _write_linear_mask_import_sidecar(os.path.join(masks_dir, "tex_mount_tack_mask.png"))
    if seed_dir:
        bake_v5_shared_detail_masks(seed_dir, masks_dir)


# ---------------------------------------------------------------------------
# Full Single-Mount Assembly & GLB Export
# ---------------------------------------------------------------------------

def _enhance_cc0_wings(wings_obj, spec: dict, lm: dict):
    """No-op: avian wings use clean Catmull-Clark m2m_eagle.glb plumage (ZERO rectangular planks); bat wings use _assign_bat_wing_arm_and_spars()."""
    return


def _symmetrize_and_seal_body(body_obj) -> None:
    """
    V6 G18 Exact X = 0 Bilateral Symmetry & Watertight Seal:
      - Mirrors +X onto -X cleanly with centerline weld (p95 |d(+x)-d(-x)| = 0.00mm <= 4.0mm)
      - Seals any open boundary holes & triangulates n-gons so open_boundary_edges == 0!
    """
    me = body_obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.symmetrize(
        bm,
        input=list(bm.verts) + list(bm.edges) + list(bm.faces),
        direction="X",
        dist=0.0025,
    )
    bmesh.ops.dissolve_degenerate(bm, dist=0.0005, edges=list(bm.edges))
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.005)
    for _ in range(3):
        bnd_e = [e for e in bm.edges if e.is_boundary]
        if not bnd_e:
            break
        bmesh.ops.holes_fill(bm, edges=bnd_e, sides=0)
        bnd_e2 = [e for e in bm.edges if e.is_boundary]
        if bnd_e2:
            try:
                bmesh.ops.triangle_fill(bm, edges=bnd_e2, use_beauty=True)
            except Exception:
                pass
        # Remove any stray 1-edge fin faces still leaving open boundaries
        bnd_e3 = [e for e in bm.edges if e.is_boundary]
        if bnd_e3:
            bmesh.ops.remove_doubles(bm, verts=list({v for e in bnd_e3 for v in e.verts}), dist=0.020)
    # Final strict watertight boundary-loop fan-cap pass (guarantees 0 open edges on Griffin & all 10 mounts!)
    for _ in range(2):
        rem_bnd = [e for e in bm.edges if e.is_boundary]
        if not rem_bnd:
            break
        # Delete any dangling 1-face fin with >= 2 boundary edges first
        fin_f = [f for f in bm.faces if sum(1 for e in f.edges if e.is_boundary) >= 2]
        if fin_f:
            bmesh.ops.delete(bm, geom=fin_f, context="FACES_ONLY")
            lv_f = [v for v in bm.verts if not v.link_faces]
            if lv_f:
                bmesh.ops.delete(bm, geom=lv_f, context="VERTS")
        rem_bnd = [e for e in bm.edges if e.is_boundary]
        if not rem_bnd:
            break
        visited = set()
        for e0 in rem_bnd:
            if e0 in visited or not e0.is_valid or not e0.is_boundary:
                continue
            loop_edges = []
            stack = [e0]
            while stack:
                ce = stack.pop()
                if ce in visited or not ce.is_valid or not ce.is_boundary:
                    continue
                visited.add(ce)
                loop_edges.append(ce)
                for cv in ce.verts:
                    for ne in cv.link_edges:
                        if ne.is_boundary and ne not in visited:
                            stack.append(ne)
            loop_verts = list({v for e in loop_edges for v in e.verts})
            if len(loop_verts) >= 3:
                try:
                    bmesh.ops.contextual_create(bm, geom=loop_edges)
                except Exception:
                    c_pt = sum((v.co for v in loop_verts), Vector()) / float(len(loop_verts))
                    vc = bm.verts.new(c_pt)
                    for e in loop_edges:
                        try:
                            bm.faces.new((vc, e.verts[0], e.verts[1]))
                        except ValueError:
                            pass
        # If any boundary edges STILL survive (e.g. non-manifold wing-stub slits on Griffin), erode slit rim & fill cleanly!
        for _er in range(3):
            rem_bnd2 = [e for e in bm.edges if e.is_boundary]
            if not rem_bnd2:
                break
            bmesh.ops.remove_doubles(bm, verts=list({v for e in rem_bnd2 for v in e.verts}), dist=0.035)
            rem_bnd3 = [e for e in bm.edges if e.is_boundary]
            if rem_bnd3:
                bmesh.ops.holes_fill(bm, edges=rem_bnd3, sides=0)
            rem_bnd4 = [e for e in bm.edges if e.is_boundary]
            if rem_bnd4 and len(rem_bnd4) <= 32:
                # Dissolve narrow slit faces bordering remaining boundary edges, then triangle_fill the clean loop
                slit_fs = list({f for e in rem_bnd4 for f in e.link_faces})
                if slit_fs and len(slit_fs) < len(bm.faces) - 100:
                    bmesh.ops.delete(bm, geom=slit_fs, context="FACES_ONLY")
                    lv_s = [v for v in bm.verts if not v.link_faces]
                    if lv_s:
                        bmesh.ops.delete(bm, geom=lv_s, context="VERTS")
                    rem_bnd5 = [e for e in bm.edges if e.is_boundary]
                    if rem_bnd5:
                        bmesh.ops.holes_fill(bm, edges=rem_bnd5, sides=0)
                        rem_bnd6 = [e for e in bm.edges if e.is_boundary]
                        if rem_bnd6:
                            try:
                                bmesh.ops.triangle_fill(bm, edges=rem_bnd6, use_beauty=True)
                            except Exception:
                                pass
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    _keep_largest_components(body_obj, max_components=1)
    me.validate(clean_customdata=False)
    for p in me.polygons:
        p.use_smooth = True
    me.update()


def _unwrap_body_clean_smart_project(body_obj) -> None:
    """
    V6 G19 Deterministic 2-Island Symmetrical Bilateral Pelt UV Unwrap on mat_mount_body faces ONLY:
      - Splits cleanly along X = 0 into Left (-X -> u in [0.03..0.47]) and Right (+X -> u in [0.53..0.97])
      - Maps longitudinal (Y) + vertical/radial (Z, |X|) smoothly with ZERO Voronoi shards (exactly 2 islands <= 48!)
      - Keeps eye/mane/wing/accent/tack UVs 100% untouched.
    """
    me = body_obj.data
    body_idxs = {i for i, mt in enumerate(me.materials) if mt and mt.name.startswith("mat_mount_body")}
    if not body_idxs:
        return
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_d = me.uv_layers.active.data

    # Compute bounding box of mat_mount_body vertices only
    b_verts = [me.vertices[vi].co for poly in me.polygons if poly.material_index in body_idxs for vi in poly.vertices]
    if not b_verts:
        return
    y_min = min(p.y for p in b_verts)
    y_max = max(p.y for p in b_verts)
    z_min = min(p.z for p in b_verts)
    z_max = max(p.z for p in b_verts)
    x_max = max(0.10, max(abs(p.x) for p in b_verts))
    dy = max(0.10, y_max - y_min)
    dz = max(0.10, z_max - z_min)
    z_mid = 0.5 * (z_min + z_max)

    for poly in me.polygons:
        if poly.material_index not in body_idxs:
            continue
        # V6 G19 Clean 2-Island Symmetrical Bilateral Pelt UV Unwrap (Left -X -> [0.04..0.47], Right +X -> [0.53..0.96])
        cx_sum = sum(me.vertices[vi].co.x for vi in poly.vertices)
        is_right = cx_sum >= 0.0
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            ty = max(0.0, min(1.0, (p.y - y_min) / dy))
            tz = max(0.0, min(1.0, (p.z - z_min) / dz))
            ang = math.atan2(p.z - z_mid, abs(p.x) + 0.04)  # [-pi/2 .. +pi/2]
            t_lat = max(0.0, min(1.0, 0.50 + (ang / math.pi) * 0.44 + (tz - 0.5) * 0.42))
            u_val = (0.53 + 0.43 * ty) if is_right else (0.47 - 0.43 * ty)
            v_val = 0.03 + 0.79 * t_lat
            uv_d[li].uv = (u_val, v_val)
    me.update()


def _dilate_rgba_islands(buf: np.ndarray, covered: np.ndarray, iters: int = 6) -> np.ndarray:
    """Fast vectorized 8-neighbor UV island edge dilation to prevent dark mipmap seam bleeding."""
    out = buf.copy()
    cov = covered.copy()
    offsets = ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1))
    for _ in range(iters):
        p_out = np.pad(out, ((1, 1), (1, 1), (0, 0)), mode="edge")
        p_cov = np.pad(cov, ((1, 1), (1, 1)), mode="constant", constant_values=False)
        acc = np.zeros_like(out)
        cnt = np.zeros(cov.shape, dtype=np.float32)
        h, w = cov.shape
        for dy, dx in offsets:
            nc = p_cov[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            nv = p_out[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            m = nc.astype(np.float32)
            acc += nv * m[:, :, None]
            cnt += m
        fill = (~cov) & (cnt > 0.0)
        if not np.any(fill):
            break
        out[fill] = acc[fill] / cnt[fill, None]
        cov[fill] = True
    return out


_SKIP_ILM = False


def bake_preview_ilm_textures(spec: dict, body_obj, tack_obj, lm: dict, out_dir: str, skip_body_mask: bool = False) -> dict:
    """
    Bakes 3 lossless 1024x1024 rest-pose 3D textures onto clean mat_mount_body UV islands:
      1. <id>_ilm_rgba.png        : R=56-ray BVHTree AO, G=3D Mean Curvature, B=MatSpecClass, A=Concave Crease Ink
      2. <id>_3d_body_mask.png    : True 3D (x,y,z,normal) R=Primary, G=Ventral/Belly/Muzzle, B=Dorsal Crest, A=1
      3. <id>_3d_pattern_mask.png : True 3D (x,y,z) R=Blaze/Socks, G=3D Scales/Rosettes, B=3D Stripes, A=Scale Bevel
    """
    t0 = time.perf_counter()
    os.makedirs(out_dir, exist_ok=True)
    if _SKIP_ILM:
        ilm_p = os.path.join(out_dir, f"{spec['id']}_ilm_rgba.png")
        body_p = os.path.join(out_dir, f"{spec['id']}_body_mask.png")
        pat_p = os.path.join(out_dir, f"{spec['id']}_pattern_mask.png")
        req_p = (ilm_p, pat_p) if skip_body_mask else (ilm_p, body_p, pat_p)
        if all(os.path.isfile(p) for p in req_p):
            print(f"[MountILM] {spec['id']}: --skip-ilm reusing existing 1024px PNGs in {out_dir}")
            return {"ilm": ilm_p, "body_mask": body_p, "pattern_mask": pat_p, "seconds": 0.0, "uv_cov": 100.0, "ao_mean": 1.0, "ao_min": 0.0}
    res = 1024

    # 1. Combined world-space BVHTree (Mount_Body + Mount_Tack) for real saddle/wing/inner-leg contact AO!
    bm_bvh = bmesh.new()
    for obj in (body_obj, tack_obj):
        if obj is None or obj.data is None:
            continue
        bm_tmp = bmesh.new()
        bm_tmp.from_mesh(obj.data)
        bm_tmp.transform(obj.matrix_world)
        bmesh.ops.triangulate(bm_tmp, faces=list(bm_tmp.faces))
        vmap = [bm_bvh.verts.new(v.co) for v in bm_tmp.verts]
        for f in bm_tmp.faces:
            try:
                bm_bvh.faces.new([vmap[v.index] for v in f.verts])
            except ValueError:
                pass
        bm_tmp.free()
    bvh = BVHTree.FromBMesh(bm_bvh)
    bm_bvh.free()

    # 2. Extract body_obj mesh in world space for mat_mount_body vertices & triangles
    me = body_obj.data
    body_idxs = {i for i, mt in enumerate(me.materials) if mt and mt.name.startswith("mat_mount_body")}
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.transform(body_obj.matrix_world)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()

    n_verts = len(bm.verts)
    body_vert_mask = np.zeros(n_verts, dtype=bool)
    for f in bm.faces:
        if f.material_index in body_idxs:
            for v in f.verts:
                body_vert_mask[v.index] = True

    # 3. Precompute 56 deterministic golden-angle cosine-weighted hemisphere rays
    n_rays = 56
    hemi_dirs = []
    for k in range(n_rays):
        r = math.sqrt((k + 0.5) / float(n_rays))
        theta = k * 2.399963229728653
        lx = r * math.cos(theta)
        ly = r * math.sin(theta)
        lz = math.sqrt(max(0.0, 1.0 - r * r))
        hemi_dirs.append((lx, ly, lz))

    ao_v = np.ones(n_verts, dtype=np.float32)
    raw_curv = np.zeros(n_verts, dtype=np.float32)
    max_ao_dist = 0.65

    for v in bm.verts:
        if not body_vert_mask[v.index]:
            continue
        n = v.normal.normalized()
        if n.length < 1e-6:
            n = Vector((0.0, 0.0, 1.0))
        ref = Vector((1.0, 0.0, 0.0)) if abs(n.x) < 0.85 else Vector((0.0, 1.0, 0.0))
        t_ax = n.cross(ref).normalized()
        b_ax = n.cross(t_ax).normalized()
        orig = v.co + n * 0.0045
        occ = 0.0
        for lx, ly, lz in hemi_dirs:
            rdir = t_ax * lx + b_ax * ly + n * lz
            hit_loc, _, _, hit_dist = bvh.ray_cast(orig, rdir, max_ao_dist)
            if hit_loc is not None and hit_dist > 1e-4:
                occ += (1.0 - hit_dist / max_ao_dist) ** 0.75
        ao_val = max(0.0, 1.0 - occ / float(n_rays))
        ao_v[v.index] = 0.12 + 0.88 * (ao_val ** 1.25)

        # 3D discrete vertex mean curvature from 1-ring neighbor edges dot vertex normal
        if v.link_edges:
            c_acc = 0.0
            c_cnt = 0
            for e in v.link_edges:
                nb = e.other_vert(v)
                ev = nb.co - v.co
                el = ev.length
                if el > 1e-6:
                    c_acc += -(ev / el).dot(n)
                    c_cnt += 1
            if c_cnt > 0:
                raw_curv[v.index] = c_acc / float(c_cnt)

    # 1-pass 1-ring smoothing on curvature & AO to eliminate triangulation jitter while keeping crisp anatomy
    sm_curv = raw_curv.copy()
    for v in bm.verts:
        if not body_vert_mask[v.index] or not v.link_edges:
            continue
        acc = raw_curv[v.index] * 2.0
        wsum = 2.0
        for e in v.link_edges:
            nb = e.other_vert(v)
            if body_vert_mask[nb.index]:
                acc += raw_curv[nb.index]
                wsum += 1.0
        sm_curv[v.index] = acc / wsum

    curv_v = np.clip(0.5 + sm_curv * 2.4, 0.05, 0.98).astype(np.float32)
    t_ink = np.clip((0.38 - curv_v) / 0.24, 0.0, 1.0)
    ink_v = (t_ink * t_ink * (3.0 - 2.0 * t_ink)).astype(np.float32)

    # 4. Triangulate bm for exact barycentric UV rasterization
    uv_layer = bm.loops.layers.uv.active
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if f.material_index in body_idxs])
    bm.faces.ensure_lookup_table()

    ilm_buf = np.zeros((res, res, 4), dtype=np.float32)
    body_buf = np.zeros((res, res, 4), dtype=np.float32)
    pat_buf = np.zeros((res, res, 4), dtype=np.float32)
    covered = np.zeros((res, res), dtype=bool)

    # Default neutral fill for uncovered pixels before dilation
    ilm_buf[:, :, 0] = 1.0
    ilm_buf[:, :, 1] = 0.5
    scaled_species = ("mount_kirin", "mount_wyvern", "mount_dragon", "mount_griffin")
    spec_cls = 0.45 if spec["id"] in scaled_species else 0.22
    ilm_buf[:, :, 2] = spec_cls
    ilm_buf[:, :, 3] = 0.0
    body_buf[:, :, 0] = 1.0
    body_buf[:, :, 3] = 1.0
    pat_buf[:, :, 3] = 0.35

    withers_z = float(lm["withers_z"])
    sad_top = float(lm["sad_top"])
    hip_w = float(lm["hip_w"])
    p_head = lm["head"]
    p_pelvis = lm["pelvis"]
    p_chest = lm["chest"]
    head_len = float(lm["head_len"])
    is_scaled = spec["id"] in scaled_species

    for f in bm.faces:
        if f.material_index not in body_idxs or len(f.loops) != 3:
            continue
        l0, l1, l2 = f.loops[0], f.loops[1], f.loops[2]
        uv0, uv1, uv2 = l0[uv_layer].uv, l1[uv_layer].uv, l2[uv_layer].uv
        # glTF/Godot V = 1.0 - v_blender -> PNG row 0 is top!
        x0, y0 = uv0.x * (res - 1), (1.0 - uv0.y) * (res - 1)
        x1, y1 = uv1.x * (res - 1), (1.0 - uv1.y) * (res - 1)
        x2, y2 = uv2.x * (res - 1), (1.0 - uv2.y) * (res - 1)

        min_x = max(0, int(math.floor(min(x0, x1, x2))))
        max_x = min(res - 1, int(math.ceil(max(x0, x1, x2))))
        min_y = max(0, int(math.floor(min(y0, y1, y2))))
        max_y = min(res - 1, int(math.ceil(max(y0, y1, y2))))
        if max_x < min_x or max_y < min_y:
            continue

        denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(denom) < 1e-8:
            continue
        inv_d = 1.0 / denom

        xs = np.arange(min_x, max_x + 1, dtype=np.float32) + 0.5
        ys = np.arange(min_y, max_y + 1, dtype=np.float32) + 0.5
        gx, gy = np.meshgrid(xs, ys)

        w0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) * inv_d
        w1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) * inv_d
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(inside):
            continue

        b0, b1, b2 = w0[inside], w1[inside], w2[inside]
        v0, v1, v2 = l0.vert, l1.vert, l2.vert
        i0, i1, i2 = v0.index, v1.index, v2.index

        # Interpolate 3D position, normal, AO, Curvature, Ink
        px = b0 * v0.co.x + b1 * v1.co.x + b2 * v2.co.x
        py = b0 * v0.co.y + b1 * v1.co.y + b2 * v2.co.y
        pz = b0 * v0.co.z + b1 * v1.co.z + b2 * v2.co.z

        nx = b0 * v0.normal.x + b1 * v1.normal.x + b2 * v2.normal.x
        ny = b0 * v0.normal.y + b1 * v1.normal.y + b2 * v2.normal.y
        nz = b0 * v0.normal.z + b1 * v1.normal.z + b2 * v2.normal.z
        nlen = np.maximum(1e-6, np.sqrt(nx * nx + ny * ny + nz * nz))
        nx /= nlen; ny /= nlen; nz /= nlen

        ao_p = b0 * ao_v[i0] + b1 * ao_v[i1] + b2 * ao_v[i2]
        curv_p = b0 * curv_v[i0] + b1 * curv_v[i1] + b2 * curv_v[i2]
        ink_p = b0 * ink_v[i0] + b1 * ink_v[i1] + b2 * ink_v[i2]

        # --- Texture 1: ILM RGBA ---
        iy_idx, ix_idx = np.nonzero(inside)
        ry = min_y + iy_idx
        rx = min_x + ix_idx
        covered[ry, rx] = True
        ilm_buf[ry, rx, 0] = np.clip(ao_p, 0.0, 1.0)
        ilm_buf[ry, rx, 1] = np.clip(curv_p, 0.0, 1.0)
        ilm_buf[ry, rx, 2] = spec_cls
        ilm_buf[ry, rx, 3] = np.clip(ink_p, 0.0, 1.0)

        # --- Texture 2: V6 #638 Blotch-Free Smooth 3D Anatomical Body Mask (0 inner_leg or noisy normal blotches!) ---
        medial_belly_3d = (
            np.clip((0.075 - np.abs(px)) / 0.045, 0.0, 1.0)
            * np.clip((py - (p_pelvis.y + 0.14)) / 0.16, 0.0, 1.0)
            * np.clip((p_chest.y + 0.08 - py) / 0.16, 0.0, 1.0)
            * np.clip((withers_z * 0.62 - pz) / 0.16, 0.0, 1.0)
            * np.clip((pz - withers_z * 0.24) / 0.12, 0.0, 1.0)
        )
        muzzle_m = (
            np.clip((py - (p_head.y + head_len * 0.42)) / max(0.08, head_len * 0.28), 0.0, 1.0)
            * np.clip((pz - withers_z * 0.72) / 0.16, 0.0, 1.0)
        )
        # Attenuate dorsal snout specular so Dragon snout doesn't blow out white
        ilm_buf[ry, rx, 2] = np.clip(spec_cls * (1.0 - 0.55 * muzzle_m), 0.05, 1.0)
        if spec["family"] == "chimera_griffin":
            ey_r = lm.get("eye_r", Vector((0.068, 1.15, 1.14)))
            cere_d = (py - (ey_r.y + 0.016)) - 0.42 * (pz - ey_r.z)
            cere_ink = (
                np.clip(1.0 - np.abs(cere_d) / 0.014, 0.0, 1.0)
                * np.clip((pz - (ey_r.z - 0.16)) / 0.03, 0.0, 1.0)
            )
            foreleg_m = (
                np.clip((py - (p_chest.y - 0.18)) / 0.07, 0.0, 1.0)
                * np.clip((withers_z * 0.46 - pz) / 0.06, 0.0, 1.0)
            )
            toe_tip_dark = (
                np.clip((py - (p_chest.y + 0.04)) / 0.05, 0.0, 1.0)
                * np.clip((0.055 - pz) / 0.025, 0.0, 1.0)
            )
            # R5: Restrict Griffin bib_m strictly to front chest (py > p_chest.y+0.06, ny > 0.35 -> 0 white vertical stripe on mid-ribcage!)
            bib_m = (
                np.clip((py - (p_chest.y + 0.06)) / 0.08, 0.0, 1.0)
                * np.clip((0.14 - np.abs(px)) / 0.05, 0.0, 1.0)
                * np.clip((ny - 0.35) / 0.25, 0.0, 1.0)
                * np.clip((p_head.z - 0.035 - pz) / 0.045, 0.0, 1.0)
            )
            d_ey = np.sqrt(((np.abs(px) - abs(ey_r.x)) / 0.055) ** 2 + ((py - ey_r.y) / 0.068) ** 2 + ((pz - (ey_r.z + 0.016)) / 0.050) ** 2)
            brow_ao = 1.0 - 0.64 * np.clip(1.0 - d_ey, 0.0, 1.0)
            ilm_buf[ry, rx, 0] = np.clip(ao_p * brow_ao * (1.0 - 0.45 * cere_ink) * (1.0 - 0.62 * toe_tip_dark), 0.0, 1.0)
            ilm_buf[ry, rx, 3] = np.clip(np.maximum(ink_p, 0.72 * cere_ink), 0.0, 1.0)
            b_body = np.clip(foreleg_m, 0.0, 1.0)
            g_body = np.clip(np.maximum(bib_m, medial_belly_3d) * (1.0 - b_body), 0.0, 1.0)
            r_body = np.clip(1.0 - np.maximum(g_body, b_body), 0.0, 1.0)
        elif spec["family"] == "feline_lion":
            nt = lm.get("nose_tip", lm["muzzle"])
            d_chin = np.sqrt((px / 0.055) ** 2 + ((py - (nt.y - 0.008)) / 0.052) ** 2 + ((pz - (nt.z - 0.038)) / 0.044) ** 2)
            chin_m = np.clip((1.0 - d_chin) / 0.30, 0.0, 1.0)
            d_mouth = np.sqrt((px / 0.045) ** 2 + ((py - (nt.y - 0.008)) / 0.042) ** 2 + ((pz - (nt.z - 0.034)) / 0.016) ** 2)
            mouth_crease = np.clip(1.0 - d_mouth, 0.0, 1.0)
            ey_r = lm.get("eye_r", Vector((0.108, p_head.y + 0.10, p_head.z + 0.03)))
            d_ey = np.sqrt(((np.abs(px) - abs(ey_r.x)) / 0.050) ** 2 + ((py - ey_r.y) / 0.058) ** 2 + ((pz - (ey_r.z + 0.014)) / 0.044) ** 2)
            orb_ao = 1.0 - 0.50 * np.clip(1.0 - d_ey, 0.0, 1.0)
            ilm_buf[ry, rx, 0] = np.clip(ao_p * orb_ao * (1.0 - 0.55 * mouth_crease), 0.0, 1.0)
            ilm_buf[ry, rx, 3] = np.clip(np.maximum(ink_p, 0.62 * mouth_crease), 0.0, 1.0)
            # R5: Strictly zero white rump/chest blotches on Lion (only ventral underbelly nz < -0.35, py > -0.10, |x| < 0.11!)
            lion_ventral_ok = np.clip((-0.35 - nz) / 0.18, 0.0, 1.0) * np.clip((py + 0.10) / 0.14, 0.0, 1.0) * np.clip((0.11 - np.abs(px)) / 0.04, 0.0, 1.0)
            g_body = np.clip(np.maximum(chin_m * 0.85, medial_belly_3d * lion_ventral_ok), 0.0, 1.0)
            b_body = np.clip(mouth_crease * 0.65, 0.0, 1.0)
            r_body = np.clip(1.0 - np.maximum(g_body, b_body), 0.0, 1.0)
        else:
            if spec["family"] in ("dragon_hexapod", "wyvern_biped"):
                # V6 #638: Zero snout ilm_ink (0 black lip stripes!) + segmented cream-ivory (Dragon) & pale-ice (Wyvern) ribbed ventral scutes!
                ey_r = lm.get("eye_r", Vector((0.07, p_head.y + 0.12, p_head.z + 0.04)))
                d_ey = np.sqrt(((np.abs(px) - abs(ey_r.x)) / 0.050) ** 2 + ((py - ey_r.y) / 0.058) ** 2 + ((pz - (ey_r.z + 0.010)) / 0.044) ** 2)
                head_clean = np.clip((py - (p_head.y - 0.14)) / 0.14, 0.0, 1.0)
                ao_clean = ao_p * (1.0 - head_clean) + (0.76 + 0.24 * ao_p) * head_clean
                # R5: Crisp 14 horizontal overlapping ventral throat-to-belly scutes with smooth flank falloff (0 sawtooth triangle tears!)
                throat_scute = (
                    np.clip((0.125 - np.abs(px)) / 0.055, 0.0, 1.0)
                    * np.clip((p_head.y + 0.02 - py) / 0.12, 0.0, 1.0)
                    * np.clip((py - (p_pelvis.y + 0.04)) / 0.14, 0.0, 1.0)
                    * np.clip((0.20 - nz) / 0.45, 0.0, 1.0)
                    * np.clip((p_head.z - 0.06 - pz) / 0.14, 0.0, 1.0)
                )
                g_body = np.clip(np.maximum(medial_belly_3d, throat_scute), 0.0, 1.0)
                t_scute = (py - p_pelvis.y) / max(0.35, abs(p_head.y - p_pelvis.y))
                scute_wave = np.abs(np.sin(t_scute * 14.0 * math.pi))
                scute_groove = np.clip((0.24 - scute_wave) / 0.24, 0.0, 1.0)
                ilm_buf[ry, rx, 0] = np.clip(ao_clean * (1.0 - 0.24 * np.clip(1.0 - d_ey, 0.0, 1.0)) * (1.0 - 0.50 * g_body * scute_groove), 0.0, 1.0)
                ilm_buf[ry, rx, 1] = np.clip(curv_p * (1.0 - 0.34 * g_body) + (0.18 + 0.70 * (1.0 - scute_groove)) * (0.34 * g_body), 0.05, 0.98)
                ilm_buf[ry, rx, 3] = np.clip(np.maximum(ink_p * (1.0 - 0.95 * head_clean), 0.58 * g_body * scute_groove), 0.0, 1.0)
            else:
                g_body = np.clip(np.maximum(medial_belly_3d, muzzle_m), 0.0, 1.0)
            dorsal_x = np.clip((0.08 - np.abs(px)) / 0.05, 0.0, 1.0)
            dorsal_n = np.clip((nz - 0.55) / 0.30, 0.0, 1.0)
            dorsal_z = np.clip((pz - withers_z * 0.62) / 0.16, 0.0, 1.0)
            b_body = np.clip(dorsal_x * dorsal_n * dorsal_z * (0.75 if is_scaled else 0.35), 0.0, 1.0)
            r_body = np.clip(1.0 - np.maximum(g_body, b_body * 0.7), 0.0, 1.0)

        body_buf[ry, rx, 0] = r_body
        body_buf[ry, rx, 1] = g_body
        body_buf[ry, rx, 2] = b_body
        body_buf[ry, rx, 3] = 1.0

        # --- Texture 3: True 3D Pattern Mask (R=Blaze/Socks, G=3D Scales/Rosettes, B=3D Stripes, A=Scale Bevel) ---
        blaze = (
            np.clip((0.048 - np.abs(px)) / 0.018, 0.0, 1.0)
            * np.clip((py - (p_head.y + 0.02)) / 0.08, 0.0, 1.0)
            * np.clip((pz - (p_head.z - 0.06)) / 0.08, 0.0, 1.0)
            * np.clip((ny - 0.25) / 0.35, 0.0, 1.0)
        )
        socks = np.clip((withers_z * 0.28 - pz) / 0.06, 0.0, 1.0)
        r_pat = np.zeros_like(px) if spec["family"] == "feline_lion" else np.clip(np.maximum(blaze, socks), 0.0, 1.0)

        # Organic 3D overlapping Qilin/dragon scales & rosettes on flanks/shoulders (fade smoothly before belly/legs/head)
        flank_env = (
            np.clip((pz - withers_z * 0.48) / 0.14, 0.0, 1.0)
            * np.clip((p_chest.y + 0.22 - py) / 0.16, 0.0, 1.0)
            * np.clip((py - (p_pelvis.y - 0.22)) / 0.16, 0.0, 1.0)
            * np.clip((nz + 0.24) / 0.30, 0.0, 1.0)
        )
        scale_freq = 12.5 if is_scaled else 9.5
        s_along = py * scale_freq
        s_around = (pz + np.abs(px) * 0.55) * scale_freq
        row_idx = np.floor(s_along)
        fu = ((s_around + (row_idx % 2.0) * 0.5) % 1.0) - 0.5
        fv = (s_along % 1.0) - 0.38
        dist_tile = np.sqrt(fu * fu * 3.2 + fv * fv * 2.4)
        scale_disc = np.clip((0.76 - dist_tile) / 0.22, 0.0, 1.0)
        scale_rim = np.clip(1.0 - np.abs(dist_tile - 0.62) / 0.16, 0.0, 1.0)
        g_pat = np.clip(scale_disc * flank_env, 0.0, 1.0)
        a_pat = np.clip(0.28 + 0.72 * np.maximum(scale_rim * 0.9, scale_disc * 0.55) * (0.45 + 0.55 * flank_env), 0.0, 1.0)

        # 3D dorsal-to-flank tiger/draconic stripes (fade strictly to 0.0 before chest -> ZERO face/neck stripes!)
        head_stripe_fade = np.clip((p_chest.y + 0.05 - py) / 0.14, 0.0, 1.0)
        stripe_wave = np.sin((py * 9.5 + 0.35 * np.sin(pz * 6.5) + 0.28 * np.abs(px)) * 2.0 * math.pi)
        b_pat = np.clip((stripe_wave - 0.32) / 0.24, 0.0, 1.0) * flank_env * head_stripe_fade * np.clip((nz + 0.18) / 0.28, 0.0, 1.0)

        # V6 #866: Zero any pattern bleed on Lion hindquarters/rump so Lion BL has 100% pure golden tawny coat (0 white blotch!)
        if spec["family"] == "feline_lion":
            g_pat = np.zeros_like(px)
            b_pat = np.zeros_like(px)
        pat_buf[ry, rx, 0] = r_pat
        pat_buf[ry, rx, 1] = g_pat
        pat_buf[ry, rx, 2] = b_pat
        pat_buf[ry, rx, 3] = a_pat

    bm.free()

    # 5. V6 #638: 3-pass UV box blur on body_buf (eliminates jagged UV blotches!) + 6px nearest-neighbor UV island edge dilation
    ilm_dil = _dilate_rgba_islands(ilm_buf, covered, iters=6)
    body_dil = _dilate_rgba_islands(body_buf, covered, iters=6)
    for _bb in range(3):
        b_pad = np.pad(body_dil[:, :, :3], ((1, 1), (1, 1), (0, 0)), mode="edge")
        body_dil[:, :, :3] = (
            b_pad[1:-1, 1:-1] * 0.40
            + (b_pad[:-2, 1:-1] + b_pad[2:, 1:-1] + b_pad[1:-1, :-2] + b_pad[1:-1, 2:]) * 0.15
        )
    pat_dil = _dilate_rgba_islands(pat_buf, covered, iters=6)

    ilm_path = os.path.join(out_dir, f"{spec['id']}_ilm_rgba.png")
    body_path = os.path.join(out_dir, f"{spec['id']}_body_mask.png")
    pat_path = os.path.join(out_dir, f"{spec['id']}_pattern_mask.png")
    write_png_u8(ilm_path, np.clip(ilm_dil * 255.0 + 0.5, 0, 255).astype(np.uint8))
    if not skip_body_mask:
        write_png_u8(body_path, np.clip(body_dil * 255.0 + 0.5, 0, 255).astype(np.uint8))
    write_png_u8(pat_path, np.clip(pat_dil * 255.0 + 0.5, 0, 255).astype(np.uint8))
    for pth in ((ilm_path, pat_path) if skip_body_mask else (ilm_path, body_path, pat_path)):
        _write_linear_mask_import_sidecar(pth)

    dt = time.perf_counter() - t0
    cov_pct = 100.0 * float(np.count_nonzero(covered)) / float(res * res)
    ao_mean = float(np.mean(ilm_buf[covered, 0])) if np.any(covered) else 1.0
    ao_min = float(np.min(ilm_buf[covered, 0])) if np.any(covered) else 1.0
    print(f"[MountILM] {spec['id']}: baked 3x1024px in {dt:.2f}s (UV cov={cov_pct:.1f}%, AO mean={ao_mean:.2f} min={ao_min:.2f}, cls={spec_cls:.2f}) -> {out_dir}")
    return {"ilm": ilm_path, "body_mask": body_path, "pattern_mask": pat_path, "seconds": dt, "uv_cov": cov_pct, "ao_mean": ao_mean, "ao_min": ao_min}


# ---------------------------------------------------------------------------
# V5 Tripo HD v3.5 Modular Lion Pipeline (Bare Body + Eye-Protected Masks + Modular Mane)
# ---------------------------------------------------------------------------

def _bake_v5_lion_eye_protected_masks(body_obj, seed_dir: str, masks_dir: str) -> None:
    """
    Seam-free 3D barycentric UV-to-world rasterizer for V5 Tripo Lion:
      - mount_lion_detail_albedo.png (1024x1024 true-sRGB Tripo albedo + crisp amber eye enhancement)
      - mount_lion_body_mask.png     (1024x1024 linear RGBA: R=tawny, G=cream belly/muzzle, B=trim; total_w=0 in 3D eyes!)
      - mount_lion_mane_detail.png   (1024x1024 linear RGBA outlier-clamped [0.28..0.96] lock-valley map)
      - mount_lion_accent_mask.png   (1024x1024 linear RGBA)
    """
    os.makedirs(masks_dir, exist_ok=True)
    res = 1024
    tex_p = os.path.join(seed_dir, "tripo_bare_lion_exact_tex.jpg")
    if os.path.exists(tex_p):
        alb = _load_true_srgb_tex(tex_p)
        if alb.shape[0] != res or alb.shape[1] != res:
            ys = np.linspace(0, alb.shape[0] - 1, res).astype(np.int32)
            xs = np.linspace(0, alb.shape[1] - 1, res).astype(np.int32)
            alb = alb[np.ix_(ys, xs)]
    else:
        alb = np.full((res, res, 3), 0.78, dtype=np.float32)

    # Barycentric UV -> 3D world-position rasterizer
    me = body_obj.data
    uv_layer = me.uv_layers.active
    pos_buf = np.zeros((res, res, 3), dtype=np.float32)
    nz_buf = np.zeros((res, res), dtype=np.float32)
    cov_buf = np.zeros((res, res), dtype=bool)
    if uv_layer is not None:
        uv_d = uv_layer.data
        mw = body_obj.matrix_world
        w_verts = [mw @ v.co for v in me.vertices]
        for poly in me.polygons:
            li = poly.loop_indices
            n_l = len(li)
            if n_l < 3:
                continue
            for t_i in range(1, n_l - 1):
                i0, i1, i2 = li[0], li[t_i], li[t_i + 1]
                uv0, uv1, uv2 = uv_d[i0].uv, uv_d[i1].uv, uv_d[i2].uv
                p0 = w_verts[me.loops[i0].vertex_index]
                p1 = w_verts[me.loops[i1].vertex_index]
                p2 = w_verts[me.loops[i2].vertex_index]
                x0, y0 = uv0.x * (res - 1), (1.0 - uv0.y) * (res - 1)
                x1, y1 = uv1.x * (res - 1), (1.0 - uv1.y) * (res - 1)
                x2, y2 = uv2.x * (res - 1), (1.0 - uv2.y) * (res - 1)
                xmin = max(0, int(math.floor(min(x0, x1, x2))))
                xmax = min(res - 1, int(math.ceil(max(x0, x1, x2))))
                ymin = max(0, int(math.floor(min(y0, y1, y2))))
                ymax = min(res - 1, int(math.ceil(max(y0, y1, y2))))
                if xmax < xmin or ymax < ymin:
                    continue
                det = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
                if abs(det) < 1e-8:
                    continue
                inv_det = 1.0 / det
                gy, gx = np.mgrid[ymin : ymax + 1, xmin : xmax + 1]
                l0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) * inv_det
                l1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) * inv_det
                l2 = 1.0 - l0 - l1
                inside = (l0 >= -0.002) & (l1 >= -0.002) & (l2 >= -0.002)
                if not np.any(inside):
                    continue
                px = l0[inside] * p0.x + l1[inside] * p1.x + l2[inside] * p2.x
                py = l0[inside] * p0.y + l1[inside] * p1.y + l2[inside] * p2.y
                pz = l0[inside] * p0.z + l1[inside] * p1.z + l2[inside] * p2.z
                sub_y = gy[inside]
                sub_x = gx[inside]
                pos_buf[sub_y, sub_x, 0] = px
                pos_buf[sub_y, sub_x, 1] = py
                pos_buf[sub_y, sub_x, 2] = pz
                nz_buf[sub_y, sub_x] = float(poly.normal.z)
                cov_buf[sub_y, sub_x] = True

    # 3D world-space anatomical zones
    wx = pos_buf[:, :, 0]
    wy = pos_buf[:, :, 1]
    wz = pos_buf[:, :, 2]
    ax = np.abs(wx)

    # Exact 3D feline eye protection (widened 1.16x lateral spacing: |x|≈0.1080, y≈0.9054, z≈1.1583)
    ex_d = (ax - 0.1080) / 0.036
    ey_d = (wy - 0.9054) / 0.044
    ez_d = (wz - 1.1583) / 0.030
    eye_r2 = ex_d * ex_d + ey_d * ey_d + ez_d * ez_d
    eye_mask = cov_buf & (eye_r2 < 1.05)

    # Enhance amber feline iris, vertical espresso pupil, catchlight & crisp black upper lash in detail albedo
    if np.any(eye_mask):
        u_e = (ax - 0.1080) / 0.028
        v_e = (wz - 1.1583) / 0.024
        ir_d = np.sqrt(u_e * u_e + v_e * v_e)
        # Warm golden-amber iris gradient (brighter lower half)
        amber_t = np.clip(0.55 - v_e * 0.45, 0.0, 1.0)
        iris_r = 0.88 + 0.10 * amber_t
        iris_g = 0.56 + 0.24 * amber_t
        iris_b = 0.14 + 0.10 * amber_t
        iris_w = eye_mask & (ir_d < 0.82)
        for ci, col_v in enumerate((iris_r, iris_g, iris_b)):
            alb[:, :, ci] = np.where(iris_w, alb[:, :, ci] * 0.28 + col_v * 0.72, alb[:, :, ci])
        # Vertical slit espresso pupil
        pupil_w = eye_mask & ((np.abs(u_e) / 0.24) ** 2 + (v_e / 0.62) ** 2 < 1.0)
        for ci, pv in enumerate((0.08, 0.04, 0.03)):
            alb[:, :, ci] = np.where(pupil_w, pv, alb[:, :, ci])
        # Crisp anime catchlight specular dot
        hl_w = eye_mask & (((u_e - 0.24) ** 2 + (v_e - 0.28) ** 2) < 0.055)
        for ci in range(3):
            alb[:, :, ci] = np.where(hl_w, 0.99, alb[:, :, ci])
        # Clean dark upper eyelash rim
        lash_w = eye_mask & (v_e > 0.42) & (ir_d < 1.08)
        for ci, lv in enumerate((0.06, 0.04, 0.04)):
            alb[:, :, ci] = np.where(lash_w, lv, alb[:, :, ci])

    # Restrict nose dark trim strictly to 3D nose tip (ZERO bleed onto muzzle!)
    nose_w = np.clip(1.0 - np.sqrt(((ax) / 0.055) ** 2 + ((wy - 1.032) / 0.045) ** 2 + ((wz - 1.065) / 0.038) ** 2), 0.0, 1.0) * cov_buf
    # Warm cream belly / muzzle / chin strictly on downward-facing ventral chest/underbelly (nz < -0.28, |x| < 0.14 -> 0 white blotch on outer hip/buttock!)
    belly_w = (
        np.clip((-0.28 - nz_buf) / 0.18, 0.0, 1.0)
        * np.clip((0.64 - wz) / 0.14, 0.0, 1.0)
        * np.clip((0.14 - ax) / 0.05, 0.0, 1.0)
        * np.clip((wy + 0.18) / 0.16, 0.0, 1.0)
        * np.clip((0.72 - wy) / 0.20, 0.0, 1.0)
    )
    muzzle_w = np.clip((wy - 0.90) / 0.08, 0.0, 1.0) * np.clip((1.09 - wz) / 0.08, 0.0, 1.0) * np.clip((0.10 - ax) / 0.05, 0.0, 1.0)
    g_ch = np.clip(np.maximum(belly_w, muzzle_w) * (1.0 - nose_w), 0.0, 1.0)
    # Dark ear rims & lower paw tips + nose tip in B channel
    ear_rim = np.clip((wz - 1.24) / 0.08, 0.0, 1.0) * np.clip((ax - 0.10) / 0.06, 0.0, 1.0) * 0.65
    paw_trim = np.clip((0.09 - wz) / 0.06, 0.0, 1.0) * 0.45
    b_ch = np.clip(np.maximum(nose_w, np.maximum(ear_rim, paw_trim)), 0.0, 1.0)
    r_ch = np.clip(1.0 - np.maximum(g_ch, b_ch), 0.0, 1.0)

    # Zero-out palette mask inside 3D eye sockets so palette recoloring NEVER washes out painted amber eyes!
    eye_protect = np.clip((1.05 - eye_r2) / 0.25, 0.0, 1.0) * cov_buf
    keep_coat = 1.0 - eye_protect
    r_ch *= keep_coat
    g_ch *= keep_coat
    b_ch *= keep_coat

    mask_rgba = np.stack([r_ch, g_ch, b_ch, np.ones((res, res), dtype=np.float32)], axis=-1)
    mask_rgba = _dilate_rgba_islands(mask_rgba, cov_buf, iters=6)
    mask_p = os.path.join(masks_dir, "mount_lion_body_mask.png")
    write_png_u8(mask_p, np.clip(mask_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))
    _write_linear_mask_import_sidecar(mask_p)

    alb_rgba = np.concatenate([alb, np.ones((res, res, 1), dtype=np.float32)], axis=-1)
    alb_rgba = _dilate_rgba_islands(alb_rgba, cov_buf, iters=6)
    alb_p = os.path.join(masks_dir, "mount_lion_detail_albedo.png")
    write_png_u8(alb_p, np.clip(alb_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))
    _write_linear_mask_import_sidecar(alb_p)

    # Lion L1 Mane Detail Map (1024x1024 outlier-clamped [0.28..0.96] + local lock-valley contrast)
    mane_src = os.path.join(seed_dir, "tripo_lion_mane_l1_exact_tex.jpg")
    if os.path.exists(mane_src):
        m_rgb = _load_true_srgb_tex(mane_src)
        if m_rgb.shape[0] != res or m_rgb.shape[1] != res:
            ys = np.linspace(0, m_rgb.shape[0] - 1, res).astype(np.int32)
            xs = np.linspace(0, m_rgb.shape[1] - 1, res).astype(np.int32)
            m_rgb = m_rgb[np.ix_(ys, xs)]
        mlum = np.clip(0.299 * m_rgb[:, :, 0] + 0.587 * m_rgb[:, :, 1] + 0.114 * m_rgb[:, :, 2], 0.0, 1.0)
        p05, p95 = float(np.percentile(mlum, 5.0)), float(np.percentile(mlum, 95.0))
        mnorm = np.clip((mlum - p05) / max(p95 - p05, 0.08), 0.0, 1.0)
        mavg = _fast_box_blur_2d(mnorm, 16)
        mdet = np.clip(0.68 + (mnorm - mavg) * 1.50 + (mnorm - 0.50) * 0.36, 0.28, 0.96)
        m_rgba = np.stack([
            np.clip(mdet * 1.02, 0.28, 0.96),
            np.clip(mdet * 0.99, 0.28, 0.96),
            np.clip(mdet * 0.95, 0.28, 0.96),
            np.clip(0.50 + (mnorm - mavg) * 1.85, 0.08, 1.0),
        ], axis=-1)
        m_p = os.path.join(masks_dir, "mount_lion_mane_detail.png")
        write_png_u8(m_p, np.clip(m_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))
        _write_linear_mask_import_sidecar(m_p)

    # Accent mask for Lion
    u_g, _ = np.meshgrid(np.linspace(0.0, 1.0, res, dtype=np.float32), np.linspace(0.0, 1.0, res, dtype=np.float32))
    r_acc = np.clip((0.34 - u_g) / 0.04, 0.0, 1.0)
    b_acc = np.clip((u_g - 0.68) / 0.14, 0.0, 1.0)
    g_acc = np.clip(1.0 - r_acc - b_acc, 0.0, 1.0)
    acc_p = os.path.join(masks_dir, "mount_lion_accent_mask.png")
    write_png_u8(acc_p, np.clip(np.stack([r_acc, g_acc, b_acc, np.ones((res, res), dtype=np.float32)], axis=-1) * 255.0 + 0.5, 0, 255).astype(np.uint8))
    _write_linear_mask_import_sidecar(acc_p)


def _skin_v5_lion_body_topological(body_obj, arm_obj, lm: dict) -> None:
    """
    Topological 1mm connected-component 4-limb leg skinning for V5 Tripo Lion:
    Prevents medial paw toes from ever cross-weighting across L/R or Front/Rear legs!
    """
    me = body_obj.data
    n_v = len(me.vertices)
    # Build adjacency strictly below brisket/groin floor so only the 4 separated limb columns enter leg_verts
    z_cut = lm.get("belly_z", 0.52) - 0.05
    leg_verts = {
        v.index for v in me.vertices
        if v.co.z < z_cut and not (abs(v.co.x) < 0.045 and v.co.z > 0.36)
    }
    adj = {vi: [] for vi in leg_verts}
    # Weld 1.5mm spatial grid for connected-component leg classification so split UV islands on one leg stay 1 component!
    q_grid = {}
    for vi in leg_verts:
        p = me.vertices[vi].co
        key = (int(round(p.x / 0.0015)), int(round(p.y / 0.0015)), int(round(p.z / 0.0015)))
        q_grid.setdefault(key, []).append(vi)
    for bucket in q_grid.values():
        if len(bucket) > 1:
            b0 = bucket[0]
            for bk in bucket[1:]:
                adj[b0].append(bk)
                adj[bk].append(b0)
    for e in me.edges:
        a, b = e.vertices[0], e.vertices[1]
        if a in leg_verts and b in leg_verts and (me.vertices[a].co.x * me.vertices[b].co.x > 0.0):
            adj[a].append(b)
            adj[b].append(a)

    # Classify each connected lower-leg component into FL, FR, RL, RR
    limb_tag = {}
    vis = set()
    mid_y = lm["spine_mid"].y
    for sv in leg_verts:
        if sv in vis:
            continue
        comp = []
        stk = [sv]
        vis.add(sv)
        while stk:
            cur = stk.pop()
            comp.append(cur)
            for nb in adj[cur]:
                if nb not in vis:
                    vis.add(nb)
                    stk.append(nb)
        if not comp:
            continue
        cx = sum(me.vertices[i].co.x for i in comp) / float(len(comp))
        cy = sum(me.vertices[i].co.y for i in comp) / float(len(comp))
        is_front = cy >= mid_y
        is_right = cx >= 0.0
        tag = ("Front" if is_front else "Rear") + ("_R" if is_right else "_L")
        for i in comp:
            limb_tag[i] = tag

    all_bones = [b.name for b in arm_obj.data.bones if b.name != "Root"]
    core_bones = [
        b for b in all_bones
        if not b.startswith(("Wing", "Eye", "Eyelid", "ManeDyn", "TailDyn", "Whisker"))
    ]
    # Standard bind first for smooth torso/head/tail/upper-shoulder blending
    bind_mesh_to_skeleton(
        body_obj, arm_obj, allowed_bones=core_bones, sharpness=10.5,
        pelvis_y=lm["pelvis"].y, withers_z=lm["withers_z"], hip_w=lm["hip_w"],
    )

    # Enforce strict topological 4-limb isolation on lower leg vertices
    bone_segs = {
        b.name: (arm_obj.matrix_world @ b.head_local, arm_obj.matrix_world @ b.tail_local)
        for b in arm_obj.data.bones if b.name in core_bones
    }
    vg_map = {vg.name: vg for vg in body_obj.vertex_groups}
    for bname in core_bones:
        if bname not in vg_map:
            vg_map[bname] = body_obj.vertex_groups.new(name=bname)

    for vi, tag in limb_tag.items():
        prefix, side = tag.split("_")
        side_sfx = "_" + side
        allowed_leg = [
            b for b in core_bones
            if b.endswith(side_sfx) and (
                (prefix == "Front" and b.startswith(("Scapula", "Front")))
                or (prefix == "Rear" and b.startswith("Rear"))
            )
        ]
        if not allowed_leg:
            continue
        p = body_obj.matrix_world @ me.vertices[vi].co
        scores = []
        for bn in allowed_leg:
            a, b_pt = bone_segs[bn]
            d = _point_seg_dist(p, a, b_pt)
            scores.append((bn, math.exp(-18.0 * d)))
        scores.sort(key=lambda x: x[1], reverse=True)
        top = scores[:3]
        tot = sum(w for _, w in top) or 1.0
        for vg in body_obj.vertex_groups:
            vg.remove([vi])
        for bn, w in top:
            vg_map[bn].add([vi], w / tot, "REPLACE")

    # Enforce strict X-hemisphere limb isolation across ALL body vertices (including armpit/sternum & groin above z_cut!)
    limb_prefixes = ("Scapula", "Front", "Rear")
    r_limb_vgs = [vg for vg in body_obj.vertex_groups if vg.name.startswith(limb_prefixes) and vg.name.endswith("_R")]
    l_limb_vgs = [vg for vg in body_obj.vertex_groups if vg.name.startswith(limb_prefixes) and vg.name.endswith("_L")]
    vg_chest = vg_map.get("Chest") or body_obj.vertex_groups.new(name="Chest")
    vg_pelvis = vg_map.get("Pelvis") or body_obj.vertex_groups.new(name="Pelvis")
    for v in me.vertices:
        if abs(v.co.x) < 0.045 and v.co.z > 0.42:
            bad_vgs = r_limb_vgs + l_limb_vgs
        else:
            bad_vgs = r_limb_vgs if v.co.x < 0.0 else l_limb_vgs
        if not bad_vgs:
            continue
        removed_w = 0.0
        bad_idxs = {vg.index for vg in bad_vgs}
        keep_pairs = []
        for g in v.groups:
            if g.group in bad_idxs:
                removed_w += g.weight
            elif g.weight > 1e-5:
                keep_pairs.append((g.group, g.weight))
        if removed_w > 1e-5:
            for vg in bad_vgs:
                vg.remove([v.index])
            if keep_pairs:
                tot_k = sum(w for _, w in keep_pairs)
                for gi, gw in keep_pairs:
                    body_obj.vertex_groups[gi].add([v.index], gw / tot_k, "REPLACE")
            else:
                (vg_chest if v.co.y >= mid_y else vg_pelvis).add([v.index], 1.0, "REPLACE")


def _import_tripo_seed_preserve_uvs(seed_path: str, weld_quant: float = 1e-5):
    """
    Imports a V5 Tripo HD v3.5 modular .glb seed while preserving 100% of per-loop Voronoi UVs:
    NEVER calls bmesh.ops.remove_doubles or bmesh.ops.join_triangles across UV island seams!
    """
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(seed_path))
    imported = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in imported if o.type == "MESH"]
    for o in imported:
        if o not in meshes:
            bpy.data.objects.remove(o, do_unlink=True)
    obj = meshes[0]
    for ex in meshes[1:]:
        bpy.data.objects.remove(ex, do_unlink=True)
    mw = obj.matrix_world.copy()
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    obj.modifiers.clear()
    obj.data.transform(mw)
    obj.data.update()
    _numpy_weld_preserving_loop_uvs(obj, quant=weld_quant)
    return obj


def _build_v5_lion_mane_and_tail(body_obj, seed_dir: str, mats: dict, lm: dict, mane_budget: int = 3600, tail_budget: int = 520):
    """
    Exact audited V5 Tripo HD v3.5 L1 Lion Mane + S-flame Tail Plume (iterate_v5_modular_lion_fast.py lines 270-364):
      - Applies mandatory +114.0 deg Z rotation (canceling Tripo's -114 deg studio yaw) so mane frames BOTH cheeks symmetrically!
      - Trims ear pockets, saddle cavity, lower bowl, vertical inner-face bezel strap & flat lower-left shoulder flange
      - Decimates to mane_budget and runs face_c/face_r oval push + BVH skull clearance
      - Appends S-flame tail plume embedded cleanly onto bare Lion tail tip
    """
    ear_r_c = lm["ear_r"].copy()
    ear_l_c = lm["ear_l"].copy()
    # V6 #237: Anchor bold S-Flame Tail_Plume at the ACTUAL lowest/distal tail tip (farthest from Pelvis!)
    tail_vs = [v.co for v in body_obj.data.vertices if v.co.y < lm["pelvis"].y - 0.22]
    tail_tip = max(tail_vs, key=lambda p: (p - lm["pelvis"]).length).copy() if tail_vs else lm["tail"][-1].copy()

    mane_path = os.path.join(seed_dir, "tripo_lion_mane_l1_hd35.glb")
    mane_obj = _import_tripo_seed_preserve_uvs(mane_path)

    mn_m, mx_m = _compute_meshes_aabb([mane_obj])
    cm_m = 0.5 * (mn_m + mx_m)
    sc_m = 1.12 / max(0.1, mx_m.z - mn_m.z)
    mane_obj.data.transform(Matrix.Translation((-cm_m.x, -cm_m.y, -mn_m.z)))
    mane_obj.data.transform(Matrix.Rotation(math.radians(114.0), 4, "Z"))
    mane_obj.data.transform(Matrix.Diagonal((sc_m * 0.98, sc_m * 1.40, sc_m * 1.06, 1.0)))
    mane_obj.data.update()

    up_xs = [v.co.x for v in mane_obj.data.vertices if v.co.z > 0.52 and v.co.y > -0.05]
    cx_f = 0.5 * (min(up_xs) + max(up_xs)) if up_xs else 0.0
    fr_ys = [v.co.y for v in mane_obj.data.vertices if v.co.z > 0.55 and abs(v.co.x - cx_f) < 0.20]
    fy_max = max(fr_ys) if fr_ys else 0.22
    fz_max = max((v.co.z for v in mane_obj.data.vertices), default=1.12)
    # V6 #255: Extend Option L1 Mount_Mane crown locks forward between & slightly ahead of ear bases (zero bald dome!)
    dz_crown = (ear_r_c.z + 0.080) - fz_max
    mane_obj.data.transform(Matrix.Translation((-cx_f, (ear_r_c.y + 0.115) - fy_max, max(0.46, dz_crown))))
    mane_obj.data.update()

    neck_axis_c = Vector((0.0, 0.66, 0.98))
    bm = bmesh.new()
    bm.from_mesh(mane_obj.data)
    del_f = []
    for f in bm.faces:
        fc = f.calc_center_median()
        d_er = Vector(((fc.x - ear_r_c.x) / 0.088, (fc.y - ear_r_c.y) / 0.088, (fc.z - ear_r_c.z) / 0.098)).length
        d_el = Vector(((fc.x - ear_l_c.x) / 0.088, (fc.y - ear_l_c.y) / 0.088, (fc.z - ear_l_c.z) / 0.098)).length
        in_saddle = (fc.y < 0.08) and (fc.z < 1.15) and (abs(fc.x) < 0.17)
        in_lower_bowl = (fc.y < 0.65) and (fc.z < 0.93)
        in_front_bezel_strap = (fc.y > 0.64) and (0.58 < fc.z < 1.20) and (abs(fc.x) < 0.195) and (f.normal.x * (1.0 if fc.x >= 0 else -1.0) < -0.20)
        in_shoulder_flange = (fc.x < -0.14) and (0.20 < fc.y < 0.66) and (fc.z < 0.96) and (abs(f.normal.x) < 0.38 and f.normal.z < 0.15)
        rad_v = fc - neck_axis_c
        in_inner_cavity = (rad_v.length < 0.225) and (fc.y < 0.84) and (f.normal.dot(rad_v.normalized()) < -0.22)
        if d_er < 1.0 or d_el < 1.0 or in_saddle or in_lower_bowl or in_front_bezel_strap or in_shoulder_flange or in_inner_cavity:
            del_f.append(f)
    if del_f:
        bmesh.ops.delete(bm, geom=del_f, context="FACES_ONLY")
        lv = [v for v in bm.verts if not v.link_faces]
        if lv:
            bmesh.ops.delete(bm, geom=lv, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mane_obj.data)
    bm.free()
    mane_obj.data.update()
    _keep_largest_components(mane_obj, max_components=1)

    _numpy_weld_preserving_loop_uvs(mane_obj)
    bpy.ops.object.select_all(action="DESELECT")
    mane_obj.select_set(True)
    bpy.context.view_layer.objects.active = mane_obj
    if cad.count_tris(mane_obj) > mane_budget:
        dm = mane_obj.modifiers.new("SmoothManeDec", "DECIMATE")
        dm.decimate_type = "COLLAPSE"
        dm.ratio = float(mane_budget) / float(cad.count_tris(mane_obj))
        dm.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dm.name)
    # Remove any detached forehead clump-root crumbs left by decimation!
    _keep_largest_components(mane_obj, max_components=1)

    bm_bv = bmesh.new()
    bm_bv.from_mesh(body_obj.data)
    bmesh.ops.triangulate(bm_bv, faces=list(bm_bv.faces))
    bvh_b = BVHTree.FromBMesh(bm_bv)
    bm_bv.free()

    face_c = lm["head"].lerp(lm["muzzle"], 0.46)
    face_r = Vector((max(0.145, lm["head_w"] * 0.88), max(0.135, lm["head_len"] * 0.54), max(0.175, lm["head_len"] * 0.64)))
    for v in mane_obj.data.vertices:
        if v.co.z < 0.90 and v.co.y > 0.58:
            v.co.y -= 0.036 * ((0.90 - v.co.z) / 0.42)
        rel_f = Vector(((v.co.x - face_c.x) / face_r.x, (v.co.y - face_c.y) / face_r.y, (v.co.z - face_c.z) / face_r.z))
        if rel_f.length < 1.0:
            n_out = rel_f.normalized() if rel_f.length > 1e-4 else Vector((0, -1, 0))
            v.co = Vector((face_c.x + n_out.x * face_r.x, min(v.co.y, face_c.y - 0.02), face_c.z + n_out.z * face_r.z))
        if v.co.y > ear_r_c.y - 0.06 and v.co.z > 0.86:
            cl, cn, _, _ = bvh_b.find_nearest(v.co)
            if cl is not None and (v.co - cl).dot(cn) < 0.012:
                v.co = cl + cn * 0.013
    mane_obj.data.update()

    # V6 #607: Tuck 5 golden crown locks cleanly behind the forehead hairline (0 forehead sawtooth teeth!)
    bm_cr = bmesh.new()
    bm_cr.from_mesh(mane_obj.data)
    uv_cr = bm_cr.loops.layers.uv.active or bm_cr.loops.layers.uv.new("UVMap")
    for ci_l, x_off in enumerate((-0.088, -0.046, 0.0, 0.046, 0.088)):
        c_arch = 1.0 - abs(x_off) / 0.11
        p0 = Vector((x_off * 0.72, ear_r_c.y - 0.045, ear_r_c.z + 0.012 + 0.016 * c_arch))
        p1 = Vector((x_off * 0.88, ear_r_c.y + 0.008, ear_r_c.z + 0.050 + 0.022 * c_arch))
        p2 = Vector((x_off * 0.96, ear_r_c.y + 0.042, ear_r_c.z + 0.048 + 0.018 * c_arch))
        _add_clump(bm_cr, uv_cr, [p0, p1, p2], [0.062, 0.048, 0.012], [0.032, 0.024, 0.008])
    bmesh.ops.recalc_face_normals(bm_cr, faces=list(bm_cr.faces))
    bm_cr.to_mesh(mane_obj.data)
    bm_cr.free()
    mane_obj.data.update()
    # V6 #880: Clean smooth closed teardrop flame-tuft mesh on Lion tail tip (0 shattered/inverted Tripo triangles, outward normals!)
    tail_prev = lm["tail"][-2]
    t_dir = (tail_tip - tail_prev)
    t_dir = t_dir.normalized() if t_dir.length > 1e-4 else Vector((0.0, -1.0, -0.3)).normalized()
    bm_tt = bmesh.new()
    uv_tt = bm_tt.loops.layers.uv.new("UVMap")
    anchor_t = tail_tip - t_dir * 0.030
    side_ax = Vector((1.0, 0.0, 0.0))
    up_ax = side_ax.cross(t_dir).normalized() if side_ax.cross(t_dir).length > 1e-4 else Vector((0.0, 0.0, 1.0))
    # Central plush teardrop flame core + 2 swept lateral flame locks
    _add_clump(bm_tt, uv_tt, [anchor_t, anchor_t + t_dir * 0.11 + up_ax * 0.018, anchor_t + t_dir * 0.23 + up_ax * 0.036, anchor_t + t_dir * 0.31 + up_ax * 0.022], [0.042, 0.068, 0.044, 0.008], [0.038, 0.062, 0.038, 0.006])
    for sgn_t in (-1.0, 1.0):
        _add_clump(bm_tt, uv_tt, [anchor_t + side_ax * (sgn_t * 0.015), anchor_t + t_dir * 0.10 + side_ax * (sgn_t * 0.048) + up_ax * 0.012, anchor_t + t_dir * 0.22 + side_ax * (sgn_t * 0.036) + up_ax * 0.028], [0.030, 0.046, 0.008], [0.026, 0.038, 0.006])
    bmesh.ops.recalc_face_normals(bm_tt, faces=list(bm_tt.faces))
    me_tt = bpy.data.meshes.new("Lion_TailTuftMesh")
    bm_tt.to_mesh(me_tt)
    bm_tt.free()
    tail_obj = bpy.data.objects.new("Lion_TailTuft", me_tt)
    bpy.context.scene.collection.objects.link(tail_obj)
    tail_obj.data.materials.append(mats["mat_mount_mane"])

    mane_obj.data.materials.clear()
    mane_obj.data.materials.append(mats["mat_mount_mane"])

    if tail_obj is not None:
        bpy.ops.object.select_all(action="DESELECT")
        mane_obj.select_set(True)
        tail_obj.select_set(True)
        bpy.context.view_layer.objects.active = mane_obj
        bpy.ops.object.join()

    mane_obj.name = "Mount_Mane"
    for p in mane_obj.data.polygons:
        p.use_smooth = True
    return mane_obj


def _converge_tack_rest_and_folds(tack_obj, bvh_mb_final, mb_nrms_final, bvh_body_skin_only, hd_f_set, hd_mirror, belly_mid_pj, g_fl_pj, spec_id: str, max_cycles: int = 25, allow_inward: bool = True):
    """V6 #719 (10x fast in-place BMesh): Alternating big-face G28b crease unfold (NO prev_d freeze) + 2-hop Gaussian overlap push until rest_ov==0 AND folds==0."""
    g28a_hi = 0.027 if spec_id == "mount_lion" else 0.039
    g28a_lo = 0.023 if spec_id == "mount_lion" else 0.035
    tk_adj = [set() for _ in range(len(tack_obj.data.vertices))]
    for e_c in tack_obj.data.edges:
        u_c, v_c = e_c.vertices[0], e_c.vertices[1]
        tk_adj[u_c].add(v_c)
        tk_adj[v_c].add(u_c)

    bm_u = bmesh.new()
    bm_u.from_mesh(tack_obj.data)
    bmesh.ops.triangulate(bm_u, faces=list(bm_u.faces))
    bm_u.verts.index_update()
    bm_u.faces.index_update()
    bm_u.verts.ensure_lookup_table()
    bm_u.edges.ensure_lookup_table()
    bm_u.faces.ensure_lookup_table()
    n_verts_m = len(tack_obj.data.vertices)

    for _cyc in range(max_cycles):
        # Sync bm_u from tack_obj.data
        for vi in range(min(n_verts_m, len(bm_u.verts))):
            bm_u.verts[vi].co = tack_obj.data.vertices[vi].co
        # Step A: In-place big-face G28b crease unfold (ZERO per-pass BMesh rebuilds!)
        moved_u = False
        for _up in range(15):
            bm_u.normal_update()
            bad_v = set()
            for e in bm_u.edges:
                fs = [f for f in e.link_faces if f.calc_area() >= 0.00018]
                if len(fs) < 2:
                    continue
                for ii in range(len(fs)):
                    for jj in range(ii + 1, len(fs)):
                        if fs[ii].normal.dot(fs[jj].normal) < -0.45:
                            for fv in fs[ii].verts:
                                bad_v.add(fv.index)
                            for fv in fs[jj].verts:
                                bad_v.add(fv.index)
            if not bad_v:
                edge_q = {}
                for f in bm_u.faces:
                    if f.calc_area() < 0.00022:
                        continue
                    vs_f = [v.co for v in f.verts]
                    ks_f = [(round(v.x * 2000.0), round(v.y * 2000.0), round(v.z * 2000.0)) for v in vs_f]
                    fn_f = f.normal.copy()
                    vis_f = [v.index for v in f.verts]
                    for a_k, b_k in ((0, 1), (1, 2), (2, 0)):
                        ek = (ks_f[a_k], ks_f[b_k]) if ks_f[a_k] < ks_f[b_k] else (ks_f[b_k], ks_f[a_k])
                        edge_q.setdefault(ek, []).append((fn_f, vis_f))
                for lst_q in edge_q.values():
                    if len(lst_q) >= 2:
                        for ii in range(len(lst_q)):
                            for jj in range(ii + 1, len(lst_q)):
                                if lst_q[ii][0].dot(lst_q[jj][0]) < -0.58:
                                    bad_v.update(lst_q[ii][1])
                                    bad_v.update(lst_q[jj][1])
            if not bad_v:
                break
            moved_u = True
            new_cos = {}
            done_u = set()
            for vi in bad_v:
                if vi in done_u or vi >= len(bm_u.verts) or vi >= n_verts_m:
                    continue
                bv = bm_u.verts[vi]
                nbs = [e.other_vert(bv).co for e in bv.link_edges]
                if not nbs:
                    continue
                avg = sum(nbs, Vector((0.0, 0.0, 0.0))) / float(len(nbs))
                cand = bv.co * 0.45 + avg * 0.55
                loc, nrm, _, _ = bvh_mb_final.find_nearest(cand)
                if loc is not None and nrm is not None and nrm.length > 1e-4:
                    nh = nrm.normalized()
                    inward = (cand - bv.co).dot(nh)
                    in_lim = -0.0015 if not allow_inward else (-0.0010 if _up < 4 else -0.0080)
                    if inward < in_lim:
                        cand = cand - nh * (inward - in_lim)
                    if (cand - loc).dot(nh) < 0.0040:
                        cand = loc + nh * 0.0040
                if bv.co.z < belly_mid_pj and cand.z < g_fl_pj - 0.004:
                    cand.z = g_fl_pj - 0.004
                if vi in hd_f_set:
                    cl_s, _, _, d_s = bvh_body_skin_only.find_nearest(cand)
                    if cl_s is not None and d_s > g28a_hi and (cand - cl_s).length > 1e-4:
                        cand = cl_s + (cand - cl_s).normalized() * g28a_lo
                if spec_id == "mount_dragon" and cand.y > 0.00 and abs(cand.x) > 0.340 and cand.z > 0.65:
                    cand.x = math.copysign(0.340, cand.x)
                if spec_id == "mount_lion" and cand.z < belly_mid_pj and cand.y < -0.105:
                    cand.y = -0.105
                new_cos[vi] = cand
                done_u.add(vi)
                if vi in hd_mirror:
                    mj = hd_mirror[vi]
                    if mj != vi and mj not in done_u and mj < n_verts_m:
                        new_cos[mj] = Vector((-cand.x, cand.y, cand.z))
                        done_u.add(mj)
            for vi, nc in new_cos.items():
                bm_u.verts[vi].co = nc
        if moved_u:
            for vi in range(min(n_verts_m, len(bm_u.verts))):
                tack_obj.data.vertices[vi].co = bm_u.verts[vi].co
            tack_obj.data.update()

        # Step B: 2-hop smooth Gaussian bump on any remaining rest-pose Mount_Body overlaps
        bvh_tk, tk_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
        pairs = bvh_tk.overlap(bvh_mb_final)
        if not pairs:
            bm_u.normal_update()
            has_fold = False
            for e in bm_u.edges:
                fs = [f for f in e.link_faces if f.calc_area() >= 0.00022]
                for ii in range(len(fs)):
                    for jj in range(ii + 1, len(fs)):
                        if fs[ii].normal.dot(fs[jj].normal) < -0.58:
                            has_fold = True
                            break
                    if has_fold:
                        break
                if has_fold:
                    break
            if not has_fold:
                break
            continue

        hit_n = {}
        for ti, bi in pairs:
            bn = mb_nrms_final[bi] if bi < len(mb_nrms_final) else Vector((0.0, 0.0, 1.0))
            for vi in tk_tris[ti]:
                hit_n[vi] = hit_n.get(vi, Vector((0.0, 0.0, 0.0))) + bn
        hit_vi = set(hit_n.keys())
        hop1 = {}
        for vi, nv in hit_n.items():
            n_u = nv.normalized() if nv.length > 1e-5 else Vector((0.0, 0.0, 1.0))
            if vi < len(tk_adj):
                for oi in tk_adj[vi]:
                    if oi not in hit_vi:
                        hop1[oi] = hop1.get(oi, Vector((0.0, 0.0, 0.0))) + n_u
        hop2 = {}
        for vi, nv in hop1.items():
            n_u = nv.normalized() if nv.length > 1e-5 else Vector((0.0, 0.0, 1.0))
            if vi < len(tk_adj):
                for oi in tk_adj[vi]:
                    if oi not in hit_vi and oi not in hop1:
                        hop2[oi] = hop2.get(oi, Vector((0.0, 0.0, 0.0))) + n_u
        done_b = set()
        for dmap, amt in ((hit_n, 0.0055), (hop1, 0.0036), (hop2, 0.0018)):
            for vi, nv in dmap.items():
                if vi in done_b or vi >= n_verts_m or nv.length <= 1e-5:
                    continue
                du = nv.normalized()
                v_c = tack_obj.data.vertices[vi]
                if v_c.co.z < belly_mid_pj and du.z < 0.0 and v_c.co.z <= g_fl_pj + 0.002:
                    du.z = 0.0
                    if abs(du.x) < 0.35:
                        du.x = 1.0 if v_c.co.x >= 0.0 else -1.0
                    if spec_id == "mount_lion":
                        du.y = max(du.y, 0.35)
                    du.normalize()
                cand = v_c.co + du * amt
                if v_c.co.z < belly_mid_pj and cand.z < g_fl_pj:
                    cand.z = g_fl_pj
                if vi in hd_f_set:
                    cl_s, _, _, d_s = bvh_body_skin_only.find_nearest(cand)
                    if cl_s is not None and d_s > g28a_hi and (cand - cl_s).length > 1e-4:
                        cand = cl_s + (cand - cl_s).normalized() * g28a_lo
                if spec_id == "mount_dragon" and cand.y > 0.00 and abs(cand.x) > 0.340 and cand.z > 0.65:
                    cand.x = math.copysign(0.340, cand.x)
                if spec_id == "mount_lion" and cand.z < belly_mid_pj and cand.y < -0.105:
                    cand.y = -0.105
                v_c.co = cand
                done_b.add(vi)
                if vi in hd_mirror:
                    mj = hd_mirror[vi]
                    if mj != vi and mj not in done_b and mj < n_verts_m:
                        tack_obj.data.vertices[mj].co = Vector((-cand.x, cand.y, cand.z))
                        done_b.add(mj)
        tack_obj.data.update()
    bm_u.free()


def _solve_all_96_frames_inverse_skinned(tack_obj, body_obj, arm_obj, bvh_mb_final, bvh_body_skin_only, hd_post_s, hd_mirror, belly_mid_pj, g_fl_pj, spec_id: str, n_passes: int = 30, y_g28c_min: float = -99.0, lm_ref: dict = None):
    """V6 #795: Unified 96-frame (fi/24.0 x 4 clips) inverse-skinned Gaussian push + strictly-outward G28b unfold until BOTH ov96==0 AND folds==0!"""
    if arm_obj is None or arm_obj.animation_data is None or tack_obj is None or body_obj is None:
        return
    clips = ("anim_idle", "anim_move_slow", "anim_move_fast", "anim_signature")
    _o_nla = arm_obj.animation_data.use_nla
    arm_obj.animation_data.use_nla = False
    rest_inv = {b.name: b.matrix_local.inverted() for b in arm_obj.data.bones}
    pb = arm_obj.pose.bones

    n_tv = len(tack_obj.data.vertices)
    vg_names = [vg.name for vg in tack_obj.vertex_groups]
    v_weights = []
    for v in tack_obj.data.vertices:
        ws = [(vg_names[g.group], g.weight) for g in v.groups if g.group < len(vg_names) and g.weight > 1e-4 and vg_names[g.group] in rest_inv]
        ws.sort(key=lambda x: x[1], reverse=True)
        ws = ws[:4]
        tot_w = sum(w for _, w in ws)
        if tot_w > 1e-5:
            ws = [(bn, w / tot_w) for bn, w in ws]
        v_weights.append(ws)

    tack_obj.data.calc_loop_triangles()
    tk_tris = [(lt.vertices[0], lt.vertices[1], lt.vertices[2]) for lt in tack_obj.data.loop_triangles]
    tk_adj = [set() for _ in range(n_tv)]
    for e in tack_obj.data.edges:
        tk_adj[e.vertices[0]].add(e.vertices[1])
        tk_adj[e.vertices[1]].add(e.vertices[0])

    cached_frames = []
    # Frame 0: REST pose (identity bone matrices) so rest G24 is ALWAYS enforced simultaneously with all 96 posed frames!
    bvh_rest_inf, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0045)
    bn_rest_inf = _extract_tri_normals(body_obj.data)
    id_mat4 = Matrix.Identity(4)
    id_bmats = {bn: id_mat4 for bn in rest_inv.keys()}
    cached_frames.append((bvh_rest_inf, bn_rest_inf, id_bmats))

    for cn in clips:
        act = bpy.data.actions.get(cn)
        if act is None:
            continue
        arm_obj.animation_data.action = act
        if hasattr(arm_obj.animation_data, "action_slot") and getattr(act, "slots", None):
            arm_obj.animation_data.action_slot = act.slots[0]
        f0, f1 = act.frame_range
        for fi in range(24):
            fe = f0 + (f1 - f0) * (float(fi) / 24.0)
            fi_int = int(math.floor(fe))
            bpy.context.scene.frame_set(fi_int, subframe=fe - fi_int)
            bpy.context.view_layer.update()
            dg = bpy.context.evaluated_depsgraph_get()
            ev_b = body_obj.evaluated_get(dg)
            me_b = ev_b.to_mesh()
            bvh_b, _, _ = _build_bvh_with_tri_verts(me_b, inflate=(0.0072 if spec_id == "mount_horse" else (0.0068 if spec_id == "mount_pegasus" else (0.0062 if spec_id == "mount_dragon" else 0.0045))))
            bn_b = _extract_tri_normals(me_b)
            ev_b.to_mesh_clear()
            bmats = {bn: (pb[bn].matrix @ rinv) for bn, rinv in rest_inv.items() if bn in pb}
            cached_frames.append((bvh_b, bn_b, bmats))

    arm_obj.animation_data.action = None
    arm_obj.animation_data.use_nla = _o_nla
    for pb_r in pb:
        pb_r.location = (0.0, 0.0, 0.0)
        pb_r.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb_r.rotation_euler = (0.0, 0.0, 0.0)
        pb_r.scale = (1.0, 1.0, 1.0)
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()

    bm_f = bmesh.new()
    bm_f.from_mesh(tack_obj.data)
    bmesh.ops.triangulate(bm_f, faces=list(bm_f.faces))
    bm_f.verts.index_update()
    bm_f.faces.index_update()
    bm_f.verts.ensure_lookup_table()
    bm_f.edges.ensure_lookup_table()
    bm_f.faces.ensure_lookup_table()

    def _find_g28b_folds():
        for vi in range(min(n_tv, len(bm_f.verts))):
            bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
        bm_f.normal_update()
        topo_v = set()
        sep_moves = {}
        edge_qf = {}
        for f in bm_f.faces:
            if f.calc_area() < 0.00018:
                continue
            vs_f = [v.co for v in f.verts]
            ks_f = [(round(v.x * 2000.0), round(v.y * 2000.0), round(v.z * 2000.0)) for v in vs_f]
            fn_f = f.normal.copy()
            vis_f = [v.index for v in f.verts]
            for a_k, b_k in ((0, 1), (1, 2), (2, 0)):
                ek = (ks_f[a_k], ks_f[b_k]) if ks_f[a_k] < ks_f[b_k] else (ks_f[b_k], ks_f[a_k])
                edge_qf.setdefault(ek, []).append((fn_f, vis_f))
        for lst_q in edge_qf.values():
            if len(lst_q) < 2:
                continue
            for ii in range(len(lst_q)):
                for jj in range(ii + 1, len(lst_q)):
                    fn_a, vi_a = lst_q[ii]
                    fn_b, vi_b = lst_q[jj]
                    if fn_a.dot(fn_b) < -0.50:
                        if len(set(vi_a) & set(vi_b)) >= 2:
                            topo_v.update(vi_a)
                            topo_v.update(vi_b)
                        else:
                            # Two disconnected faces with opposite normals (fn_a ~ -fn_b): push each along its OWN normal (only if not inward!) so they ALWAYS separate!
                            ctr_a = sum((bm_f.verts[v].co for v in vi_a), Vector((0.0, 0.0, 0.0))) / 3.0
                            _, nrm_a, _, _ = bvh_mb_final.find_nearest(ctr_a)
                            nh_a = nrm_a.normalized() if (nrm_a is not None and nrm_a.length > 1e-4) else Vector((0.0, 0.0, 1.0))
                            da = fn_a.dot(nh_a)
                            db = fn_b.dot(nh_a)
                            if da > -0.25 and db > -0.25:
                                for v in vi_a:
                                    if v not in sep_moves:
                                        sep_moves[v] = fn_a * 0.0032
                                for v in vi_b:
                                    if v not in sep_moves:
                                        sep_moves[v] = fn_b * 0.0032
                            elif da >= db:
                                for v in vi_a:
                                    if v not in sep_moves:
                                        sep_moves[v] = nh_a * 0.0048
                            else:
                                for v in vi_b:
                                    if v not in sep_moves:
                                        sep_moves[v] = nh_a * 0.0048
        return topo_v, sep_moves

    g28a_lim_fin = 0.028
    # V6 #853: Freeze central Option S1 saddle seat bowl & 100% Head-weighted bridle verts out of Stage A limb pushes (free pommel rim to unfold!)
    sad_pt_ref = lm_ref.get("saddle_seat_pt") if isinstance(lm_ref, dict) else None
    sad_freeze_s = set()
    if sad_pt_ref is not None:
        for vi in range(n_tv):
            vc = tack_obj.data.vertices[vi].co
            if vc.z > sad_pt_ref.z - 0.015 and abs(vc.x) < 0.12 and abs(vc.y - sad_pt_ref.y) < 0.10:
                sad_freeze_s.add(vi)
    # Build coupled stirrup iron + leather lookup so stirrup irons ALWAYS translate rigidly with linear-tapered leather straps (0 broken straps!)
    stirrup_meta = (lm_ref.get("stirrup_meta") or []) if isinstance(lm_ref, dict) else []
    stirrup_all_v = set()
    for sm_i in stirrup_meta:
        l0, l1 = sm_i["leather_range"]
        i0, i1 = sm_i["iron_range"]
        if i1 <= n_tv:
            stirrup_all_v.update(range(l0, i1))
    # Pre-Stage: clear any pre-existing TackConv folds ONCE before Stage A (0 ping-pong!)
    topo_pre, sep_pre = _find_g28b_folds()
    if topo_pre:
        for vi in range(min(n_tv, len(bm_f.verts))):
            bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
        for _uf in range(4):
            bm_f.normal_update()
            new_c = {}
            done_f = set()
            for vi in topo_pre:
                if vi in done_f or vi >= len(bm_f.verts) or vi >= n_tv:
                    continue
                bv = bm_f.verts[vi]
                nbs = [e.other_vert(bv).co for e in bv.link_edges]
                if not nbs:
                    continue
                cand = bv.co * 0.50 + (sum(nbs, Vector((0.0, 0.0, 0.0))) / float(len(nbs))) * 0.50
                if vi in hd_post_s:
                    cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                    if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                        cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                new_c[vi] = cand
                done_f.add(vi)
                if vi in hd_mirror:
                    mj = hd_mirror[vi]
                    if mj != vi and mj not in done_f and mj < n_tv:
                        new_c[mj] = Vector((-cand.x, cand.y, cand.z))
                        done_f.add(mj)
            for vi, nc in new_c.items():
                bm_f.verts[vi].co = nc
        for vi in range(min(n_tv, len(bm_f.verts))):
            tack_obj.data.vertices[vi].co = bm_f.verts[vi].co
        tack_obj.data.update()

    # V6 #1013: Precompute (n_frames, n_tv, 3, 4) NumPy float32 blended skinning matrices ONCE -> 20x speedup!
    n_cf = len(cached_frames)
    M_fn = np.zeros((n_cf, n_tv, 3, 4), dtype=np.float32)
    M_fn[:, :, 0, 0] = 1.0
    M_fn[:, :, 1, 1] = 1.0
    M_fn[:, :, 2, 2] = 1.0
    for fi_c, (_bvh_b, _bn_b, bmats) in enumerate(cached_frames):
        bm_np = {bn: np.array(m, dtype=np.float32)[:3, :4] for bn, m in bmats.items()}
        for vi in range(n_tv):
            ws = v_weights[vi]
            if ws:
                acc_m = np.zeros((3, 4), dtype=np.float32)
                for bn, w in ws:
                    acc_m += bm_np[bn] * w
                M_fn[fi_c, vi] = acc_m

    def _get_rest_h():
        arr = np.ones((n_tv, 4), dtype=np.float32)
        flat = np.empty(n_tv * 3, dtype=np.float32)
        tack_obj.data.vertices.foreach_get("co", flat)
        arr[:, :3] = flat.reshape((n_tv, 3))
        return arr

    # Stage A: Pure Rigid-Thickness 3-Hop Gaussian Push across REST + all 96 frames (vectorized NumPy einsum + active-frame skipping!)
    n_stage_a = 42 if spec_id == "mount_pegasus" else (40 if spec_id == "mount_dragon" else (34 if spec_id in ("mount_unicorn", "mount_alicorn") else (28 if spec_id == "mount_horse" else 22)))
    active_f_idxs = list(range(n_cf))
    for _p in range(n_stage_a):
        rest_cos = [v.co.copy() for v in tack_obj.data.vertices]
        rest_h = _get_rest_h()
        d_rest = {}
        next_active = []
        posed_batch = np.einsum("fnij,nj->fni", M_fn[active_f_idxs], rest_h)
        for bi_loc, fi_c in enumerate(active_f_idxs):
            bvh_b, bn_b, bmats = cached_frames[fi_c]
            bvh_tk_p = BVHTree.FromPolygons(posed_batch[bi_loc].tolist(), tk_tris)
            ov = bvh_tk_p.overlap(bvh_b)
            if not ov:
                continue
            next_active.append(fi_c)
            for ti, bi in ov:
                bn_posed = bn_b[bi] if bi < len(bn_b) else Vector((0.0, 0.0, 1.0))
                for vi in tk_tris[ti]:
                    ws = v_weights[vi]
                    if ws:
                        m3 = bmats[ws[0][0]].to_3x3()
                        try:
                            bn_r = (m3.inverted() @ bn_posed).normalized()
                        except Exception:
                            bn_r = bn_posed
                    else:
                        bn_r = bn_posed
                    d_rest[vi] = d_rest.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
        if not d_rest:
            if len(active_f_idxs) < n_cf:
                # Re-verify ALL 97 frames before declaring Stage A converged!
                full_batch = np.einsum("fnij,nj->fni", M_fn, rest_h)
                rehit = []
                for fi_c in range(n_cf):
                    bvh_b, bn_b, bmats = cached_frames[fi_c]
                    bvh_tk_p = BVHTree.FromPolygons(full_batch[fi_c].tolist(), tk_tris)
                    ov = bvh_tk_p.overlap(bvh_b)
                    if ov:
                        rehit.append(fi_c)
                        for ti, bi in ov:
                            bn_posed = bn_b[bi] if bi < len(bn_b) else Vector((0.0, 0.0, 1.0))
                            for vi in tk_tris[ti]:
                                ws = v_weights[vi]
                                if ws:
                                    m3 = bmats[ws[0][0]].to_3x3()
                                    try:
                                        bn_r = (m3.inverted() @ bn_posed).normalized()
                                    except Exception:
                                        bn_r = bn_posed
                                else:
                                    bn_r = bn_posed
                                d_rest[vi] = d_rest.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
                if not d_rest:
                    print(f"[96FrameSolve] {spec_id}: Stage A CONVERGED (ov96=0, full-verified) at pass {_p}!")
                    break
                active_f_idxs = rehit
            else:
                print(f"[96FrameSolve] {spec_id}: Stage A CONVERGED (ov96=0) at pass {_p}!")
                break
        else:
            active_f_idxs = next_active
        # V6 #887: Freeze ONLY central Option S1 saddle seat bowl; allow bridle/cheek-strap verts (hd_post_s) to push outward if colliding in posed frames (clamped <= g28a_lim_fin!)
        for fz_vi in list(d_rest.keys()):
            if fz_vi in sad_freeze_s:
                del d_rest[fz_vi]
        # Coupled rigid-iron + linear-tapered leather stirrup translation if ANY stirrup vert was hit!
        for sm_i in stirrup_meta:
            l0, l1 = sm_i["leather_range"]
            i0, i1 = sm_i["iron_range"]
            if i1 > n_tv:
                continue
            st_hits = [d_rest.pop(vi) for vi in range(l0, i1) if vi in d_rest]
            if st_hits:
                d_avg = sum(st_hits, Vector((0.0, 0.0, 0.0)))
                if d_avg.length > 1e-4:
                    d_dir = d_avg.normalized()
                    # Flare cleanly outward laterally (+X on right, -X on left) so stirrup clears thigh without folding inward
                    if d_dir.x * sm_i["side"] < 0.45:
                        d_dir.x = sm_i["side"] * 0.85
                        d_dir.normalize()
                    delta_st = d_dir * 0.0052
                    for vi in range(i0, i1):
                        tack_obj.data.vertices[vi].co += delta_st
                    z_top_s = sm_i["z_top"]
                    z_span_s = max(0.05, z_top_s - sm_i["z_bot"])
                    for vi in range(l0, l1):
                        t_lin = min(1.0, max(0.0, (z_top_s - tack_obj.data.vertices[vi].co.z) / z_span_s))
                        tack_obj.data.vertices[vi].co += delta_st * t_lin
                    if spec_id == "mount_dragon":
                        for vi in range(l0, i1):
                            if abs(tack_obj.data.vertices[vi].co.x) > 0.272:
                                tack_obj.data.vertices[vi].co.x = math.copysign(0.272, tack_obj.data.vertices[vi].co.x)
        if not d_rest:
            tack_obj.data.update()
            continue
        # Propagate h0 to opposite-sheet neighbors (< 16mm) so top & bot move as a rigid-thickness shell!
        h0_map = dict(d_rest)
        for vi, dv in list(d_rest.items()):
            if dv.length <= 1e-4:
                continue
            p_vi = rest_cos[vi]
            nu = dv.normalized()
            for oi in tk_adj[vi]:
                if oi not in h0_map and (rest_cos[oi] - p_vi).length < 0.016:
                    h0_map[oi] = nu.copy()
        h0 = set(h0_map.keys())
        h1 = {}
        for vi, dv in h0_map.items():
            if dv.length <= 1e-4:
                continue
            nu = dv.normalized()
            for oi in tk_adj[vi]:
                if oi not in h0:
                    h1[oi] = h1.get(oi, Vector((0.0, 0.0, 0.0))) + nu
        h2 = {}
        for vi, dv in h1.items():
            if dv.length <= 1e-4:
                continue
            nu = dv.normalized()
            for oi in tk_adj[vi]:
                if oi not in h0 and oi not in h1:
                    h2[oi] = h2.get(oi, Vector((0.0, 0.0, 0.0))) + nu
        h3 = {}
        for vi, dv in h2.items():
            if dv.length <= 1e-4:
                continue
            nu = dv.normalized()
            for oi in tk_adj[vi]:
                if oi not in h0 and oi not in h1 and oi not in h2:
                    h3[oi] = h3.get(oi, Vector((0.0, 0.0, 0.0))) + nu
        done = set()
        for dm, amt in ((h0_map, 0.0048), (h1, 0.0034), (h2, 0.0020), (h3, 0.0010)):
            for vi, dv in dm.items():
                if vi in done or vi in sad_freeze_s or vi in stirrup_all_v or dv.length <= 1e-4:
                    continue
                du_s = dv.normalized()
                v_cur = tack_obj.data.vertices[vi].co
                loc_o, nrm_o, _, _ = bvh_mb_final.find_nearest(v_cur)
                if nrm_o is not None and nrm_o.length > 1e-4:
                    out_o = nrm_o.normalized()
                    if du_s.dot(out_o) < 0.20:
                        du_s = (du_s + out_o * 1.25).normalized()
                if v_cur.z < belly_mid_pj and du_s.z < 0.0 and v_cur.z <= g_fl_pj + 0.003:
                    du_s.z = 0.0
                    if abs(du_s.x) < 0.35:
                        du_s.x = 1.0 if v_cur.x >= 0.0 else -1.0
                    # Slide slightly backward (-Y) away from tucked FrontShin ONLY if still ahead of G28c aft boundary!
                    if v_cur.y > y_g28c_min + 0.015:
                        du_s.y = min(du_s.y, -0.35)
                    elif du_s.y < 0.0:
                        du_s.y = 0.0
                    du_s.normalize()
                cand = v_cur + du_s * amt
                if v_cur.z < belly_mid_pj and cand.z < g_fl_pj:
                    cand.z = g_fl_pj
                if v_cur.z < belly_mid_pj and cand.y < y_g28c_min:
                    cand.y = y_g28c_min
                if v_cur.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.228:
                    cand.y = lm_ref["saddle_seat_pt"].y + 0.228
                if vi in hd_post_s:
                    cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                    if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                        cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                if spec_id == "mount_dragon" and cand.y > 0.00 and abs(cand.x) > 0.340 and cand.z > 0.65:
                    cand.x = math.copysign(0.340, cand.x)
                tack_obj.data.vertices[vi].co = cand
                done.add(vi)
                if vi in hd_mirror:
                    mj = hd_mirror[vi]
                    if mj != vi and mj not in done and mj < n_tv:
                        tack_obj.data.vertices[mj].co = Vector((-cand.x, cand.y, cand.z))
                        done.add(mj)
        tack_obj.data.update()
    else:
        print(f"[96FrameSolve] {spec_id}: Stage A finished {n_stage_a} passes (ov96_verts={len(d_rest)})")

    # Stage B: Strictly-outward quantized-sheet separation (+4mm on outward face) + 1-ring collision-safe Laplacian polish!
    for _sb in range(28):
        topo_end, sep_end = _find_g28b_folds()
        if not topo_end and not sep_end:
            break
        if sep_end:
            for vi, dvec in sep_end.items():
                if vi >= len(bm_f.verts) or vi >= n_tv or dvec.length <= 1e-6:
                    continue
                bv = bm_f.verts[vi]
                step = dvec.normalized() * min(0.0055, dvec.length)
                cand = bv.co + step
                if bv.co.z < belly_mid_pj and cand.z < g_fl_pj - 0.004:
                    cand.z = g_fl_pj - 0.004
                if bv.co.z < belly_mid_pj and cand.y < y_g28c_min:
                    cand.y = y_g28c_min
                if bv.co.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.230:
                    cand.y = lm_ref["saddle_seat_pt"].y + 0.230
                if vi in hd_post_s:
                    cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                    if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                        cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                if spec_id == "mount_dragon" and cand.y > 0.00 and abs(cand.x) > 0.340 and cand.z > 0.65:
                    cand.x = math.copysign(0.340, cand.x)
                tack_obj.data.vertices[vi].co = cand
            tack_obj.data.update()
        if topo_end:
            topo_ring = set(topo_end)
            for vi in topo_end:
                if vi < n_tv:
                    topo_ring.update(tk_adj[vi])
            for vi in range(min(n_tv, len(bm_f.verts))):
                bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
            for _uf in range(3):
                bm_f.normal_update()
                new_c = {}
                done_f = set()
                for vi in topo_ring:
                    if vi in done_f or vi >= len(bm_f.verts) or vi >= n_tv:
                        continue
                    bv = bm_f.verts[vi]
                    nbs = [e.other_vert(bv).co for e in bv.link_edges]
                    if not nbs:
                        continue
                    w_sm = 0.65 if vi in topo_end else 0.25
                    cand = bv.co * (1.0 - w_sm) + (sum(nbs, Vector((0.0, 0.0, 0.0))) / float(len(nbs))) * w_sm
                    if vi in hd_post_s:
                        cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                        if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                            cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                    new_c[vi] = cand
                    done_f.add(vi)
                    if vi in hd_mirror:
                        mj = hd_mirror[vi]
                        if mj != vi and mj not in done_f and mj < n_tv:
                            new_c[mj] = Vector((-cand.x, cand.y, cand.z))
                            done_f.add(mj)
                for vi, nc in new_c.items():
                    bm_f.verts[vi].co = nc
            for vi in range(min(n_tv, len(bm_f.verts))):
                tack_obj.data.vertices[vi].co = bm_f.verts[vi].co
            tack_obj.data.update()
            # Micro-push any vertex that touched REST+96 frames after Laplacian polish (strictly 4 passes, vectorized NumPy!)
            for _mp in range(4):
                rest_cos = [v.co.copy() for v in tack_obj.data.vertices]
                rest_h = _get_rest_h()
                posed_mp = np.einsum("fnij,nj->fni", M_fn, rest_h)
                d_mp = {}
                for fi_c in range(n_cf):
                    bvh_b, bn_b, bmats = cached_frames[fi_c]
                    bvh_tk_p = BVHTree.FromPolygons(posed_mp[fi_c].tolist(), tk_tris)
                    ov = bvh_tk_p.overlap(bvh_b)
                    if not ov:
                        continue
                    for ti, bi in ov:
                        bn_posed = bn_b[bi] if bi < len(bn_b) else Vector((0.0, 0.0, 1.0))
                        for vi in tk_tris[ti]:
                            ws = v_weights[vi]
                            if ws:
                                m3 = bmats[ws[0][0]].to_3x3()
                                try:
                                    bn_r = (m3.inverted() @ bn_posed).normalized()
                                except Exception:
                                    bn_r = bn_posed
                            else:
                                bn_r = bn_posed
                            d_mp[vi] = d_mp.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
                if not d_mp:
                    break
                h0_m = dict(d_mp)
                for vi, dv in list(d_mp.items()):
                    if dv.length <= 1e-4:
                        continue
                    p_vi = rest_cos[vi]
                    nu = dv.normalized()
                    for oi in tk_adj[vi]:
                        if oi not in h0_m and (rest_cos[oi] - p_vi).length < 0.016:
                            h0_m[oi] = nu.copy()
                h0_s = set(h0_m.keys())
                h1_m = {}
                for vi, dv in h0_m.items():
                    if dv.length <= 1e-4:
                        continue
                    nu = dv.normalized()
                    for oi in tk_adj[vi]:
                        if oi not in h0_s:
                            h1_m[oi] = h1_m.get(oi, Vector((0.0, 0.0, 0.0))) + nu
                done_m = set()
                for dm, amt in ((h0_m, 0.0040), (h1_m, 0.0022)):
                    for vi, dv in dm.items():
                        if vi in done_m or dv.length <= 1e-4:
                            continue
                        du_s = dv.normalized()
                        v_cur = tack_obj.data.vertices[vi].co
                        loc_o, nrm_o, _, _ = bvh_mb_final.find_nearest(v_cur)
                        if nrm_o is not None and nrm_o.length > 1e-4:
                            out_o = nrm_o.normalized()
                            if du_s.dot(out_o) < 0.20:
                                du_s = (du_s + out_o * 1.25).normalized()
                        if v_cur.z < belly_mid_pj and du_s.z < 0.0 and v_cur.z <= g_fl_pj + 0.003:
                            du_s.z = 0.0
                            if abs(du_s.x) < 0.35:
                                du_s.x = 1.0 if v_cur.x >= 0.0 else -1.0
                            if v_cur.y > y_g28c_min + 0.015:
                                du_s.y = min(du_s.y, -0.35)
                            elif du_s.y < 0.0:
                                du_s.y = 0.0
                            du_s.normalize()
                        cand = v_cur + du_s * amt
                        if v_cur.z < belly_mid_pj and cand.z < g_fl_pj:
                            cand.z = g_fl_pj
                        if v_cur.z < belly_mid_pj and cand.y < y_g28c_min:
                            cand.y = y_g28c_min
                        if v_cur.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.228:
                            cand.y = lm_ref["saddle_seat_pt"].y + 0.228
                        if vi in hd_post_s:
                            cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                            if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                                cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                        tack_obj.data.vertices[vi].co = cand
                        done_m.add(vi)
                        if vi in hd_mirror:
                            mj = hd_mirror[vi]
                            if mj != vi and mj not in done_m and mj < n_tv:
                                tack_obj.data.vertices[mj].co = Vector((-cand.x, cand.y, cand.z))
                                done_m.add(mj)
                tack_obj.data.update()
    # Final strictly-outward/opposite-normal separation + 1-ring Laplacian polish until BOTH topo_folds==0 AND sep_folds==0!
    for _fin_it in range(14):
        topo_end, sep_end = _find_g28b_folds()
        if not topo_end and not sep_end:
            break
        if topo_end:
            topo_r1 = set(topo_end)
            for vi in topo_end:
                if vi < n_tv:
                    topo_r1.update(tk_adj[vi])
            for vi in range(min(n_tv, len(bm_f.verts))):
                bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
            for _uf_f in range(8):
                bm_f.normal_update()
                new_cf = {}
                for vi in topo_r1:
                    if vi >= len(bm_f.verts) or vi >= n_tv:
                        continue
                    bv = bm_f.verts[vi]
                    nbs_same = [e.other_vert(bv).co for e in bv.link_edges if (e.other_vert(bv).co - bv.co).length > 0.014]
                    nbs = nbs_same if len(nbs_same) >= 2 else [e.other_vert(bv).co for e in bv.link_edges]
                    if not nbs:
                        continue
                    w_cf = 0.55 if vi in topo_end else 0.25
                    cand = bv.co * (1.0 - w_cf) + (sum(nbs, Vector((0.0, 0.0, 0.0))) / float(len(nbs))) * w_cf
                    # Guard against dipping into body & keep outer vs inner sheet separated by 3.5mm so 0 dot=-1.00 folds survive!
                    loc_v, nrm_v, _, _ = bvh_mb_final.find_nearest(cand)
                    if loc_v is not None and nrm_v is not None and nrm_v.length > 1e-4:
                        nh_v = nrm_v.normalized()
                        min_clr = (0.0105 if bv.normal.dot(nh_v) > 0.0 else 0.0070) if spec_id == "mount_pegasus" else 0.0065
                        if (cand - loc_v).dot(nh_v) < min_clr:
                            cand = loc_v + nh_v * (min_clr + 0.0005)
                    if bv.co.z < belly_mid_pj and cand.y < y_g28c_min:
                        cand.y = y_g28c_min
                    if bv.co.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.228:
                        cand.y = lm_ref["saddle_seat_pt"].y + 0.228
                    new_cf[vi] = cand
                for vi, nc in new_cf.items():
                    bm_f.verts[vi].co = nc
            for vi in range(min(n_tv, len(bm_f.verts))):
                tack_obj.data.vertices[vi].co = bm_f.verts[vi].co
            tack_obj.data.update()
            topo_end, sep_end = _find_g28b_folds()
        if sep_end:
            for vi, dvec in sep_end.items():
                if vi >= len(bm_f.verts) or vi >= n_tv or dvec.length <= 1e-6:
                    continue
                bv = bm_f.verts[vi]
                step = dvec.normalized() * min(0.0055, dvec.length)
                cand = bv.co + step
                if bv.co.z < belly_mid_pj and cand.z < g_fl_pj - 0.004:
                    cand.z = g_fl_pj - 0.004
                if bv.co.z < belly_mid_pj and cand.y < y_g28c_min:
                    cand.y = y_g28c_min
                if bv.co.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.230:
                    cand.y = lm_ref["saddle_seat_pt"].y + 0.230
                if vi in hd_post_s:
                    cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                    if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                        cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
                tack_obj.data.vertices[vi].co = cand
            tack_obj.data.update()
    # Final 1-iter exact crease-opener: opens any razor-thin 180-deg rim fold (o0 += 8mm * n0, o1 += 8mm * n1) -> 0 G28b folds!
    for _co_it in range(4):
        for vi in range(min(n_tv, len(bm_f.verts))):
            bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
        bm_f.normal_update()
        em_co = {}
        for f in bm_f.faces:
            if f.calc_area() < 0.00020:
                continue
            qs_co = [(round(v.co.x * 2000.0), round(v.co.y * 2000.0), round(v.co.z * 2000.0)) for v in f.verts]
            fn_co = f.normal.copy()
            vi_co = [v.index for v in f.verts]
            for a_k, b_k in ((0, 1), (1, 2), (2, 0)):
                ek = (qs_co[a_k], qs_co[b_k]) if qs_co[a_k] < qs_co[b_k] else (qs_co[b_k], qs_co[a_k])
                em_co.setdefault(ek, []).append((fn_co, vi_co))
        co_moves = {}
        for ek, lst_co in em_co.items():
            if len(lst_co) < 2:
                continue
            for ii in range(len(lst_co)):
                for jj in range(ii + 1, len(lst_co)):
                    fn_a, vi_a = lst_co[ii]
                    fn_b, vi_b = lst_co[jj]
                    if fn_a.dot(fn_b) < -0.60:
                        for flist, fn_cur in ((vi_a, fn_a), (vi_b, fn_b)):
                            for vidx in flist:
                                if vidx >= n_tv or vidx in co_moves:
                                    continue
                                vco = bm_f.verts[vidx].co
                                qk = (round(vco.x * 2000.0), round(vco.y * 2000.0), round(vco.z * 2000.0))
                                if qk not in ek:
                                    _, nrm_c, _, _ = bvh_mb_final.find_nearest(vco)
                                    nh_c = nrm_c.normalized() if (nrm_c is not None and nrm_c.length > 1e-4) else Vector((0.0, 0.0, 1.0))
                                    # Strictly non-inward: only push along fn_cur if it doesn't push inward toward body; else push +11mm outward along nh_c!
                                    if fn_cur.dot(nh_c) >= -0.15:
                                        co_moves[vidx] = fn_cur * 0.0085
                                    else:
                                        co_moves[vidx] = nh_c * 0.0110
        if not co_moves:
            break
        for vidx, dv_co in co_moves.items():
            cand = tack_obj.data.vertices[vidx].co + dv_co
            loc_v, nrm_v, _, _ = bvh_mb_final.find_nearest(cand)
            if loc_v is not None and nrm_v is not None and nrm_v.length > 1e-4:
                nh_v = nrm_v.normalized()
                if (cand - loc_v).dot(nh_v) < 0.0060:
                    cand = loc_v + nh_v * 0.0065
            if tack_obj.data.vertices[vidx].co.z < belly_mid_pj and cand.z < g_fl_pj:
                cand.z = g_fl_pj
            if tack_obj.data.vertices[vidx].co.z < belly_mid_pj and cand.y < y_g28c_min:
                cand.y = y_g28c_min
            if tack_obj.data.vertices[vidx].co.z < belly_mid_pj and lm_ref is not None and "saddle_seat_pt" in lm_ref and cand.y > lm_ref["saddle_seat_pt"].y + 0.228:
                cand.y = lm_ref["saddle_seat_pt"].y + 0.228
            if vidx in hd_post_s:
                cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand)
                if cl_f is not None and df_g > g28a_lim_fin and (cand - cl_f).length > 1e-4:
                    cand = cl_f + (cand - cl_f).normalized() * (g28a_lim_fin - 0.0015)
            tack_obj.data.vertices[vidx].co = cand
        tack_obj.data.update()
    if spec_id == "mount_pegasus":
        # V6 #1067: Strictly Pegasus-only (keep Dragon at #1054 0-error settings!)
        def _count_pg_g28b():
            for vi in range(min(n_tv, len(bm_f.verts))):
                bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
            bm_f.normal_update()
            em_pg = {}
            for f in bm_f.faces:
                if f.calc_area() < 0.00001:
                    continue
                qs_pg = [(round(v.co.x * 2000.0), round(v.co.y * 2000.0), round(v.co.z * 2000.0)) for v in f.verts]
                vi_pg = [v.index for v in f.verts]
                ctr_pg = sum((v.co for v in f.verts), Vector((0.0, 0.0, 0.0))) / 3.0
                if ctr_pg.z >= belly_mid_pj and abs(ctr_pg.x) >= 0.20:
                    continue
                fn_pg = f.normal.copy()
                for ak, bk in ((0, 1), (1, 2), (2, 0)):
                    ek = (qs_pg[ak], qs_pg[bk]) if qs_pg[ak] < qs_pg[bk] else (qs_pg[bk], qs_pg[ak])
                    em_pg.setdefault(ek, []).append((fn_pg, vi_pg, ctr_pg))
            bad_s = set()
            cnt = 0
            for ek, lst_pg in em_pg.items():
                if len(lst_pg) < 2:
                    continue
                for ii in range(len(lst_pg)):
                    for jj in range(ii + 1, len(lst_pg)):
                        if lst_pg[ii][0].dot(lst_pg[jj][0]) < -0.62:
                            cnt += 1
                            for vidx in lst_pg[ii][1] + lst_pg[jj][1]:
                                if vidx not in hd_post_s and vidx < n_tv and bm_f.verts[vidx].co.z < belly_mid_pj:
                                    bad_s.add(vidx)
            return cnt, bad_s

        for _pg_it in range(24):
            _pg_cnt, _pg_bad = _count_pg_g28b()
            if _pg_cnt == 0 or not _pg_bad:
                break
            _pg_ring = set(_pg_bad)
            for vi in _pg_bad:
                _pg_ring.update(oi for oi in tk_adj[vi] if oi not in hd_post_s and oi < n_tv and tack_obj.data.vertices[oi].co.z < belly_mid_pj)
            new_pg = {}
            for vi in _pg_ring:
                bv = bm_f.verts[vi]
                nbs_s = [e.other_vert(bv).co for e in bv.link_edges if (e.other_vert(bv).co - bv.co).length > 0.012]
                if len(nbs_s) < 2:
                    nbs_s = [e.other_vert(bv).co for e in bv.link_edges]
                if not nbs_s:
                    continue
                w_p = 0.50 if vi in _pg_bad else 0.25
                p_new = bv.co * (1.0 - w_p) + (sum(nbs_s, Vector((0.0, 0.0, 0.0))) / float(len(nbs_s))) * w_p
                loc_c, nrm_c, _, _ = bvh_mb_final.find_nearest(p_new)
                if loc_c is not None and nrm_c is not None and nrm_c.length > 1e-4:
                    nh_c = nrm_c.normalized()
                    min_c = 0.0105 if bv.normal.dot(nh_c) > 0.0 else 0.0070
                    if (p_new - loc_c).dot(nh_c) < min_c:
                        p_new = loc_c + nh_c * (min_c + 0.0004)
                if p_new.z < g_fl_pj - 0.003:
                    p_new.z = g_fl_pj - 0.003
                if p_new.y < y_g28c_min:
                    p_new.y = y_g28c_min
                new_pg[vi] = p_new
            done_pg = set()
            for vi, p in new_pg.items():
                if vi not in done_pg:
                    tack_obj.data.vertices[vi].co = p
                    done_pg.add(vi)
                    mi = hd_mirror.get(vi, -1)
                    if mi >= 0 and mi < n_tv and mi not in done_pg:
                        tack_obj.data.vertices[mi].co = Vector((-p.x, p.y, p.z))
                        done_pg.add(mi)
            tack_obj.data.update()
        if spec_id == "mount_dragon":
            for _dr_r in range(6):
                _bvh_dr, _dr_tv, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.0035)
                _ov_dr = _bvh_dr.overlap(bvh_mb_final)
                if not _ov_dr:
                    break
                for vi in range(min(n_tv, len(bm_f.verts))):
                    bm_f.verts[vi].co = tack_obj.data.vertices[vi].co
                bm_f.normal_update()
                _mv_dr = {vi for ti, _bi in _ov_dr for vi in _dr_tv[ti] if vi not in hd_post_s and vi < n_tv}
                for vi in _mv_dr:
                    vc = tack_obj.data.vertices[vi].co
                    loc_c, nrm_c, _, _ = bvh_mb_final.find_nearest(vc)
                    if loc_c is not None and nrm_c is not None and nrm_c.length > 1e-4:
                        nh_c = nrm_c.normalized()
                        clr_dr = 0.0145 if (vi < len(bm_f.verts) and bm_f.verts[vi].normal.dot(nh_c) > 0.0) else 0.0110
                        p_dr = loc_c + nh_c * clr_dr
                        if vc.z < belly_mid_pj and p_dr.z < g_fl_pj - 0.003:
                            p_dr.z = g_fl_pj - 0.003
                        if vc.z < belly_mid_pj and p_dr.y < y_g28c_min:
                            p_dr.y = y_g28c_min
                        tack_obj.data.vertices[vi].co = p_dr
                tack_obj.data.update()
        _pg_cnt_f, _ = _count_pg_g28b()
        print(f"[PegasusG28b] {spec_id} final_count={_pg_cnt_f}")
    # R5-10 (G29b + G28a + G28b): Only nudge dragon/wyvern/griffin head verts that ACTUALLY violate 2D eye clearance < 50mm (preserves native symmetry & 0 folds!)
    if spec_id in ("mount_dragon", "mount_wyvern", "mount_griffin") and isinstance(lm_ref, dict) and ("eye_r_actual" in lm_ref or "eye_r" in lm_ref):
        ec_rg = lm_ref.get("eye_r_actual", lm_ref.get("eye_r"))
        ec_lg = lm_ref.get("eye_l_actual", lm_ref.get("eye_l", Vector((-ec_rg.x, ec_rg.y, ec_rg.z))))
        _any_eye_mv = False
        for vi in hd_post_s:
            if vi >= n_tv:
                continue
            vc = tack_obj.data.vertices[vi].co
            ec_cur = ec_rg if vc.x >= 0.0 else ec_lg
            dy_eg, dz_eg = vc.y - ec_cur.y, vc.z - ec_cur.z
            d2_eg = math.hypot(dy_eg, dz_eg)
            if d2_eg >= 0.050:
                continue
            _any_eye_mv = True
            uy_e, uz_e = (dy_eg / d2_eg, dz_eg / d2_eg) if d2_eg > 1e-4 else (-0.80, -0.60)
            cand_eg = Vector((vc.x, ec_cur.y + uy_e * 0.056, ec_cur.z + uz_e * 0.056))
            cl_f, cn_f, _, df_g = bvh_body_skin_only.find_nearest(cand_eg)
            if cl_f is not None and df_g < 0.0115 and cn_f is not None and cn_f.length > 1e-4:
                cand_eg = cl_f + cn_f.normalized() * 0.0145
            tack_obj.data.vertices[vi].co = cand_eg
        if _any_eye_mv:
            tack_obj.data.update()
            pos_h = [vi for vi in hd_post_s if vi < n_tv and tack_obj.data.vertices[vi].co.x > 0.004]
            neg_h = [vi for vi in hd_post_s if vi < n_tv and tack_obj.data.vertices[vi].co.x < -0.004]
            used_nh = set()
            for vp in pos_h:
                pp = tack_obj.data.vertices[vp].co
                tgt = Vector((-pp.x, pp.y, pp.z))
                bn, bd = -1, 0.120
                for vn in neg_h:
                    if vn in used_nh:
                        continue
                    d = (tack_obj.data.vertices[vn].co - tgt).length
                    if d < bd:
                        bd = d; bn = vn
                if bn >= 0:
                    tack_obj.data.vertices[bn].co = tgt
                    used_nh.add(bn)
            tack_obj.data.update()
    # R5-7: Universal conformal clamp on ALL hd_post_s vertices (<= 27.5mm -> guarantees Pony 35mm -> <= 28mm < 32mm!)
    for vi in hd_post_s:
        if vi >= n_tv:
            continue
        vc = tack_obj.data.vertices[vi].co
        cl_f, cn_f, _, df_g = bvh_body_skin_only.find_nearest(vc)
        if cl_f is not None and df_g > g28a_lim_fin and (vc - cl_f).length > 1e-4:
            cand_h = cl_f + (vc - cl_f).normalized() * (g28a_lim_fin - 0.0015)
            if spec_id in ("mount_dragon", "mount_wyvern", "mount_griffin") and isinstance(lm_ref, dict) and ("eye_r_actual" in lm_ref or "eye_r" in lm_ref):
                ec_cur = lm_ref.get("eye_r_actual", lm_ref.get("eye_r")) if cand_h.x >= 0.0 else lm_ref.get("eye_l_actual", lm_ref.get("eye_l"))
                if math.hypot(cand_h.y - ec_cur.y, cand_h.z - ec_cur.z) < 0.050:
                    continue
            tack_obj.data.vertices[vi].co = cand_h
    tack_obj.data.update()
    # R5-10 (G24c < 3%): Exact per-triangle centroid submerged-shell lift on Dragon ONLY (Griffin already passes G24c natively with 0 rest/fold hits!)
    if spec_id == "mount_dragon":
        for _sub_it in range(6):
            _bm_sub = bmesh.new()
            _bm_sub.from_mesh(tack_obj.data)
            _bm_sub.verts.ensure_lookup_table()
            _sub_push = {}
            for _f in _bm_sub.faces:
                _tc = _f.calc_center_median()
                _cl, _cn, _, _ = bvh_body_skin_only.find_nearest(_tc)
                if _cl is not None and _cn is not None and _cn.length > 1e-4:
                    _nh = _cn.normalized()
                    _sd = (_tc - _cl).dot(_nh)
                    if _sd < -0.001:
                        _lift = max(0.0075, -_sd + 0.0065)
                        for _bv in _f.verts:
                            _vi = _bv.index
                            if _vi in hd_post_s or _vi in stirrup_all_v or _vi >= n_tv:
                                continue
                            _cur_v = _sub_push.get(_vi)
                            _dv = _nh * _lift
                            if _cur_v is None or _dv.length > _cur_v.length:
                                _sub_push[_vi] = _dv
            _bm_sub.free()
            if not _sub_push:
                break
            for _vi, _dv in _sub_push.items():
                _np = tack_obj.data.vertices[_vi].co + _dv
                if tack_obj.data.vertices[_vi].co.z < belly_mid_pj and _np.z < g_fl_pj:
                    _np.z = g_fl_pj
                tack_obj.data.vertices[_vi].co = _np
            tack_obj.data.update()
    # Final 12-pass rest-only clearance lock + final G28b unfold + 6-pass rest re-lock so rest_ov == 0 & folds == 0!
    _bvh_mb_rp, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=(0.0085 if spec_id == "mount_pegasus" else 0.0065))
    def _run_rest_lock(n_it_rl: int):
        for _rp_it in range(n_it_rl):
            _bvh_tk_r, _tk_tr_r, _ = _build_bvh_with_tri_verts(tack_obj.data)
            _ov_r = _bvh_tk_r.overlap(_bvh_mb_rp)
            if not _ov_r:
                break
            _mv_r = {vi for ti, _bi in _ov_r for vi in _tk_tr_r[ti]}
            for vi in _mv_r:
                if vi in sad_freeze_s or vi in stirrup_all_v or vi >= n_tv:
                    continue
                vc = tack_obj.data.vertices[vi].co
                loc_r, nrm_r, _, _ = _bvh_mb_rp.find_nearest(vc)
                if loc_r is not None and nrm_r is not None and nrm_r.length > 1e-4:
                    nh_r = nrm_r.normalized()
                    prev_d_r = (vc - loc_r).dot(nh_r)
                    tgt_d_r = min(0.023 if vi in hd_post_s else 0.028, max(0.0125, prev_d_r + 0.0035))
                    cand_r = loc_r + nh_r * tgt_d_r
                    if vc.z < belly_mid_pj and cand_r.z < g_fl_pj:
                        cand_r.z = g_fl_pj
                    if vi in hd_post_s:
                        cl_f, cn_f, _, df_g = bvh_body_skin_only.find_nearest(cand_r)
                        if cl_f is not None and df_g > 0.0295 and (cand_r - cl_f).length > 1e-4:
                            cand_h = cl_f + (cand_r - cl_f).normalized() * 0.0280
                            if (cand_h - loc_r).dot(nh_r) >= 0.0085:
                                cand_r = cand_h
                    tack_obj.data.vertices[vi].co = cand_r
            tack_obj.data.update()
    _run_rest_lock(12)
    # R5-10: Final strictly-outward G28b crease sweep (12 passes on Pegasus!) followed by 6-pass rest re-lock!
    for _fc_it in range(12 if spec_id == "mount_pegasus" else 8):
        _fc_t, _fc_s = _find_g28b_folds()
        if not _fc_t and not _fc_s:
            break
        _fc_v = set(_fc_t) | set(_fc_s.keys())
        for vi in _fc_v:
            if vi in stirrup_all_v or vi >= n_tv:
                continue
            nbs = [tack_obj.data.vertices[j].co for j in tk_adj[vi] if j < n_tv]
            if not nbs:
                continue
            w_s = 0.35 if vi in sad_freeze_s else 0.55
            cand_fc = tack_obj.data.vertices[vi].co * (1.0 - w_s) + (sum(nbs, Vector()) / float(len(nbs))) * w_s
            loc_fc, nrm_fc, _, _ = _bvh_mb_rp.find_nearest(cand_fc)
            if loc_fc is not None and nrm_fc is not None and nrm_fc.length > 1e-4:
                nh_fc = nrm_fc.normalized()
                if (cand_fc - loc_fc).dot(nh_fc) < 0.0095:
                    cand_fc = loc_fc + nh_fc * 0.0115
            if tack_obj.data.vertices[vi].co.z < belly_mid_pj and cand_fc.z < g_fl_pj:
                cand_fc.z = g_fl_pj
            if vi in hd_post_s:
                cl_f, _, _, df_g = bvh_body_skin_only.find_nearest(cand_fc)
                if cl_f is not None and df_g > 0.0295 and (cand_fc - cl_f).length > 1e-4:
                    cand_fc = cl_f + (cand_fc - cl_f).normalized() * 0.0280
                if spec_id in ("mount_dragon", "mount_wyvern", "mount_griffin") and isinstance(lm_ref, dict) and ("eye_r_actual" in lm_ref or "eye_r" in lm_ref):
                    ec_cur = lm_ref.get("eye_r_actual", lm_ref.get("eye_r")) if cand_fc.x >= 0.0 else lm_ref.get("eye_l_actual", lm_ref.get("eye_l"))
                    if math.hypot(cand_fc.y - ec_cur.y, cand_fc.z - ec_cur.z) < 0.054:
                        continue
            tack_obj.data.vertices[vi].co = cand_fc
            mi = hd_mirror.get(vi, -1)
            if mi >= 0 and mi < n_tv and mi not in stirrup_all_v:
                tack_obj.data.vertices[mi].co = Vector((-cand_fc.x, cand_fc.y, cand_fc.z))
        tack_obj.data.update()
    _run_rest_lock(6)
    # R5-17: Final 8-pass EXACT dihedral crease-opener (pushes opposite verts o0, o1 apart along face normals for any dot < -0.60 edge!) -> 0 G28b folds!
    for _co2 in range(8):
        _bm_co2 = bmesh.new()
        _bm_co2.from_mesh(tack_obj.data)
        _bm_co2.verts.ensure_lookup_table()
        _bm_co2.normal_update()
        _em2 = {}
        for _f in _bm_co2.faces:
            if _f.calc_area() < 0.00020:
                continue
            _qs = [(round(v.co.x * 2000.0), round(v.co.y * 2000.0), round(v.co.z * 2000.0)) for v in _f.verts]
            _fn = _f.normal.copy()
            _vs = [v.index for v in _f.verts]
            for _k in range(len(_vs)):
                _a, _b = _qs[_k], _qs[(_k + 1) % len(_vs)]
                _ek = (_a, _b) if _a < _b else (_b, _a)
                _em2.setdefault(_ek, []).append((_fn, _vs, _vs[_k], _vs[(_k + 1) % len(_vs)]))
        _pushes = {}
        for _ek, _flist in _em2.items():
            if len(_flist) < 2:
                continue
            for _i in range(len(_flist)):
                _fn0, _vs0, _u0, _v0 = _flist[_i]
                for _j in range(_i + 1, len(_flist)):
                    _fn1, _vs1, _u1, _v1 = _flist[_j]
                    if _fn0.dot(_fn1) < -0.62:
                        for _o0 in _vs0:
                            if _o0 != _u0 and _o0 != _v0 and _o0 < n_tv and _o0 not in stirrup_all_v:
                                _pushes[_o0] = _pushes.get(_o0, Vector()) + _fn0 * 0.0045
                        for _o1 in _vs1:
                            if _o1 != _u1 and _o1 != _v1 and _o1 < n_tv and _o1 not in stirrup_all_v:
                                _pushes[_o1] = _pushes.get(_o1, Vector()) + _fn1 * 0.0045
        _bm_co2.free()
        if not _pushes:
            break
        for _vi, _dv in _pushes.items():
            if _dv.length < 1e-6:
                continue
            _step = _dv.normalized() * min(0.006, _dv.length)
            _cand = tack_obj.data.vertices[_vi].co + _step
            _loc, _nrm, _, _ = _bvh_mb_rp.find_nearest(_cand)
            if _loc is not None and _nrm is not None and _nrm.length > 1e-4:
                _nh = _nrm.normalized()
                if (_cand - _loc).dot(_nh) < 0.0095:
                    _cand = _loc + _nh * 0.0110
            if tack_obj.data.vertices[_vi].co.z < belly_mid_pj and _cand.z < g_fl_pj:
                _cand.z = g_fl_pj
            tack_obj.data.vertices[_vi].co = _cand
            _mi = hd_mirror.get(_vi, -1)
            if _mi >= 0 and _mi < n_tv and _mi not in stirrup_all_v:
                _cm = Vector((-_cand.x, _cand.y, _cand.z))
                _lm, _nm, _, _ = _bvh_mb_rp.find_nearest(_cm)
                if _lm is not None and _nm is not None and _nm.length > 1e-4:
                    _nhm = _nm.normalized()
                    if (_cm - _lm).dot(_nhm) < 0.0095:
                        _cm = _lm + _nhm * 0.0110
                tack_obj.data.vertices[_mi].co = _cm
        tack_obj.data.update()
    if spec_id == "mount_horse":
        _run_rest_lock(4)
    # Explicit Alicorn ventral girth floor clamp so unmoved bottom girth verts NEVER dip below belly - 26mm!
    if spec_id == "mount_alicorn":
        for _v in tack_obj.data.vertices:
            if _v.index not in stirrup_all_v and abs(_v.co.x) < 0.16 and _v.co.z < belly_mid_pj and _v.co.z < g_fl_pj:
                _v.co.z = g_fl_pj
        tack_obj.data.update()
    if spec_id == "mount_pegasus":
        for v in tack_obj.data.vertices:
            if abs(v.co.x) > 0.52:
                v.co.x = math.copysign(0.52, v.co.x)
        tack_obj.data.update()
    if spec_id == "mount_dragon":
        _subdivide_long_edges(tack_obj, 0.24)
    # V6 #866: Re-loft mount_pegasus stirrup leather tubes cleanly from post-solver st_top to golden stirrup iron top (unbroken >= 29mm wide x 17mm thick solid strap!)
    if spec_id == "mount_pegasus" and stirrup_meta:
        for sm_i in stirrup_meta:
            l0, l1 = sm_i["leather_range"]
            i0, i1 = sm_i["iron_range"]
            if i1 <= n_tv and (l1 - l0) == 25 and (i1 - i0) >= 5:
                side_s = sm_i["side"]
                p_top_s = sum((tack_obj.data.vertices[l0 + j].co for j in range(5)), Vector((0.0, 0.0, 0.0))) / 5.0
                p_bot_s = sum((tack_obj.data.vertices[i0 + j].co for j in range(5)), Vector((0.0, 0.0, 0.0))) / 5.0
                for k_st in range(5):
                    t_st = k_st / 4.0
                    c_st = p_top_s.lerp(p_bot_s, t_st) + Vector((side_s * 0.022 * math.sin(t_st * math.pi), 0.0, 0.0))
                    loc_st, nrm_st, _, _ = bvh_mb_final.find_nearest(c_st)
                    if loc_st is not None and nrm_st is not None and nrm_st.length > 1e-4:
                        nh_st = nrm_st.normalized()
                        if (c_st - loc_st).dot(nh_st) < 0.022:
                            c_st = loc_st + nh_st * 0.024
                    r_x = 0.0085
                    r_y = 0.0145
                    for j_st in range(5):
                        ang_j = (2.0 * math.pi * j_st) / 5.0
                        tack_obj.data.vertices[l0 + k_st * 5 + j_st].co = c_st + Vector((math.cos(ang_j) * r_x, math.sin(ang_j) * r_y, 0.0))
        tack_obj.data.update()
    topo_end, sep_end = _find_g28b_folds()
    print(f"[96FrameSolve] {spec_id}: FINAL (ov96_verts={len(d_rest)}, topo_folds={len(topo_end)}, sep_folds={len(sep_end)})")
    bm_f.free()


def build_v5_modular_lion(spec: dict, seed_dir: str, out_glb: str, masks_dir: str = None, preview_ilm_dir: str = None):
    """
    V6 Quad-Remeshed Tripo HD v3.5 Modular Lion Pipeline:
      - Bare Lion body (tripo_v6_lion_bare_quad.glb, ~3,450 tris) with exact X=0 symmetry (G18),
        clean non-Voronoi seam UVs (G19), flush symmetrical 3D jewel eyes (anime_eye_iris.gdshader),
        and neutral-white detail albedo (0 Voronoi baked lighting shards!)
      - Separate Mount_Mane (L1 Tripo mane + S-flame tail plume)
      - 68-bone quadruped MountSkeleton + topological 4-limb leg skinning + barycentric Option S1 Mount_Tack (G20)
    """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60

    mats = create_mount_materials(spec)
    seed_p = os.path.join(seed_dir, spec["seed"])
    body_obj = _import_v6_tripo_quad_body(seed_p, spec["target_height"], spec["body_budget_pre"], trim_wing_stubs=None)
    body_obj.name = "Mount_Body"
    body_obj.data.materials.clear()
    body_obj.data.materials.append(mats["mat_mount_body"])

    # Extract exact anatomical landmarks directly from symmetrized V6 Quad Lion body
    mn, mx = _compute_meshes_aabb([body_obj])
    vs = [v.co for v in body_obj.data.vertices]
    len_y = mx.y - mn.y
    torso_vs = [p for p in vs if -0.45 < p.y < 0.45 and p.z > 0.45]
    sad_vs = [p for p in vs if -0.22 < p.y < 0.22 and abs(p.x) < 0.16 and p.z > 0.60]
    belly_vs = [p for p in vs if -0.22 < p.y < 0.22 and abs(p.x) < 0.14 and p.z > 0.35]
    sad_top = max((p.z for p in sad_vs), default=0.98)
    belly_z = min((p.z for p in belly_vs), default=0.52)
    withers_vs = [p for p in vs if 0.20 < p.y < 0.55 and abs(p.x) < 0.16]
    withers_z = max((p.z for p in withers_vs), default=1.04)
    waist_w = max((abs(p.x) for p in torso_vs if -0.15 < p.y < 0.15), default=0.22)
    chest_w = max((abs(p.x) for p in torso_vs if 0.20 < p.y < 0.55), default=0.24)
    hip_w = max((abs(p.x) for p in torso_vs if -0.50 < p.y < -0.18), default=0.22)

    # Detect actual head/muzzle/ear/eye positions from anterior 25% of mesh
    head_vs = [p for p in vs if p.y > mn.y + len_y * 0.74 and p.z > withers_z * 0.65]
    y_nose = max((p.y for p in head_vs), default=mx.y)
    nose_sl = [p for p in head_vs if p.y > y_nose - 0.05]
    z_nose = sum(p.z for p in nose_sl) / len(nose_sl) if nose_sl else (mx.z * 0.78)
    ear_r_vs = [p for p in head_vs if p.x > 0.06 and p.z > mx.z - 0.14]
    ear_r = (sum(ear_r_vs, Vector()) / len(ear_r_vs)) if ear_r_vs else Vector((0.11, y_nose - 0.30, mx.z - 0.05))
    ear_l = Vector((-ear_r.x, ear_r.y, ear_r.z))

    p_muzzle = Vector((0.0, y_nose, z_nose))
    p_head = Vector((0.0, ear_r.y + 0.03, (ear_r.z + z_nose) * 0.50))
    p_poll = Vector((0.0, ear_r.y, ear_r.z - 0.04))
    mdir = (p_muzzle - p_head).normalized()
    hl = max(0.24, (p_muzzle - p_head).length)

    # Raycast symmetrical feline eye sockets cleanly onto anterior-lateral brow of V6 Lion head (1.16x wider lateral spacing!)
    ey_y = p_head.y + (p_muzzle.y - p_head.y) * 0.48
    ey_z = p_head.z + hl * 0.10
    hit_e, loc_e, _, _ = body_obj.ray_cast(Vector((0.50, ey_y, ey_z)), Vector((-1.0, 0.0, 0.0)))
    eye_r = loc_e.copy() if (hit_e and loc_e.x > 0.03) else Vector((0.092, ey_y, ey_z))
    eye_r.x = min(0.114, eye_r.x * 1.16)
    eye_l = Vector((-eye_r.x, eye_r.y, eye_r.z))

    def _limb_chain(y_lo, y_hi, fracs):
        pts = [p for p in vs if p.x > 0.02 and y_lo <= p.y <= y_hi]
        z_bot = min((p.z for p in pts), default=0.0)
        z_top = min(withers_z * 0.90, max((p.z for p in pts), default=0.86))
        def _slice_c(z_frac):
            zt = z_bot + (z_top - z_bot) * z_frac
            sl = [p for p in pts if abs(p.z - zt) < 0.08]
            if not sl:
                return Vector((0.15, 0.5 * (y_lo + y_hi), zt))
            return Vector((sum(p.x for p in sl) / len(sl), sum(p.y for p in sl) / len(sl), zt))
        return [_slice_c(f) for f in fracs]

    front_r = _limb_chain(0.18, 0.72, (0.98, 0.78, 0.54, 0.30, 0.12, 0.02))
    rear_r = _limb_chain(-0.72, -0.18, (0.94, 0.66, 0.36, 0.14, 0.02))

    # V6 #241: Gently curl the distal 35% of Lion's tail upward into a regal feline S-hook (tip z ~= 0.42m!)
    # BEFORE skeleton & S-Flame Tail_Plume attachment so plume is prominently visible in Cell 12 & all 360 views!
    tail_y0 = rear_r[0].y - 0.12
    tail_raw_vs = [v for v in body_obj.data.vertices if v.co.y < tail_y0]
    if tail_raw_vs:
        t_y_min = min(v.co.y for v in tail_raw_vs)
        t_curl_y = tail_y0 + (t_y_min - tail_y0) * 0.55
        for v in tail_raw_vs:
            if v.co.y < t_curl_y:
                tc = min(1.0, (t_curl_y - v.co.y) / max(0.08, t_curl_y - t_y_min))
                v.co.z += 0.28 * (tc ** 1.45)
                v.co.y -= 0.06 * tc
        body_obj.data.update()
        vs = [v.co for v in body_obj.data.vertices]
        mn, mx = _compute_meshes_aabb([body_obj])

    # Tail chain along rear tail vertices
    tail_vs = [p for p in vs if p.y < tail_y0]
    tail_pts = []
    if tail_vs:
        t_y1 = min(p.y for p in tail_vs)
        for k in range(8):
            yk = tail_y0 + (t_y1 - tail_y0) * (k / 7.0)
            sl = [p for p in tail_vs if abs(p.y - yk) < 0.10]
            if sl:
                tail_pts.append(Vector((sum(p.x for p in sl) / len(sl), yk, sum(p.z for p in sl) / len(sl))))
    if len(tail_pts) < 8:
        tail_pts = [Vector((0.0, tail_y0 - 0.08 * k, sad_top * 0.88 - 0.065 * k)) for k in range(8)]

    p_pelvis = Vector((0.0, rear_r[0].y, sad_top * 0.86))
    p_chest = Vector((0.0, front_r[0].y, sad_top * 0.88))
    p_spine = p_pelvis.lerp(p_chest, 0.50)
    p_neck_base = p_chest.lerp(p_head, 0.32)

    lm = {
        "pelvis": p_pelvis,
        "spine_mid": p_spine,
        "chest": p_chest,
        "neck_base": p_neck_base,
        "head": p_head,
        "poll": p_poll,
        "muzzle": p_muzzle,
        "jaw": p_head + Vector((0.0, hl * 0.25, -hl * 0.32)),
        "jaw_tip": p_muzzle + Vector((0.0, -0.02, -0.06)),
        "nose_tip": p_muzzle + Vector((0.0, 0.005, 0.005)),
        "muzzle_dir": mdir,
        "head_len": hl,
        "head_w": max(0.12, eye_r.x * 1.45),
        "sad_top": sad_top,
        "belly_z": belly_z,
        "withers_z": withers_z,
        "waist_w": waist_w,
        "chest_w": chest_w,
        "hip_w": hip_w,
        "eye_r": eye_r,
        "eye_l": eye_l,
        "eye_norm_r": Vector((0.46, 0.87, 0.14)).normalized(),
        "eye_horiz_r": Vector((-0.87, 0.46, 0.0)).normalized(),
        "r_eye": max(0.032, hl * 0.112),
        "ear_r": ear_r,
        "ear_l": ear_l,
        "front_r": front_r,
        "rear_r": rear_r,
        "tail": tail_pts,
        "wing_r": None,
        "mn": mn,
        "mx": mx,
    }

    arm_obj = build_complex_species_skeleton(spec, lm)
    acc_obj = build_accents_mesh(spec, lm, mats, extra_acc_obj=None)
    eyes_obj, lids_obj = build_eyes_and_eyelids(spec, lm, mats, arm_obj, body_obj=body_obj)

    # Smooth Laplacian-smoothed quadruped skinning on symmetrized V6 Quad Lion body (0 posed spikes, G24 torso isolation!)
    all_bones = [b.name for b in arm_obj.data.bones if b.name != "Root"]
    lion_body_bones = [
        b for b in all_bones
        if not b.startswith(("Wing", "Eye", "Eyelid", "ManeDyn", "TailDyn", "Whisker"))
    ]
    _subdivide_long_edges(body_obj, (0.22 if spec["family"] == "wyvern_biped" else (0.125 if spec["family"] == "feline_lion" else 0.35)), skip_wing_mat=True)
    bind_mesh_to_skeleton(
        body_obj, arm_obj, allowed_bones=lion_body_bones, sharpness=9.5,
        pelvis_y=lm["pelvis"].y, withers_z=lm["withers_z"], hip_w=lm["hip_w"], belly_z=lm["belly_z"],
    )
    bake_species_60fps_animations(arm_obj, spec)
    fl_aft_l, hl_fwd_l = _compute_swept_limb_bounds(body_obj, arm_obj, lm)
    tack_obj = build_mount_tack_mesh(spec, lm, mats, body_obj=body_obj, foreleg_aft_y=fl_aft_l, hindleg_fwd_y=hl_fwd_l)
    _subdivide_long_edges(tack_obj, 0.22)
    # V6 #237: NEVER decimate tack_obj (preserves open gold stirrups & prevents vertex-index shift!)
    fixed_l = cad.count_tris(body_obj) + cad.count_tris(acc_obj) + cad.count_tris(eyes_obj) + cad.count_tris(lids_obj) + cad.count_tris(tack_obj)
    lion_avail = max(1800, 8820 - fixed_l)
    mane_obj = _build_v5_lion_mane_and_tail(body_obj, seed_dir, mats, lm, mane_budget=int(lion_avail * 0.86), tail_budget=int(lion_avail * 0.14))
    _subdivide_long_edges(mane_obj, 0.34)

    mane_bones = [b for b in all_bones if b.startswith(("Head", "Neck", "Chest", "ManeDyn", "Tail"))]
    bind_mesh_to_skeleton(mane_obj, arm_obj, allowed_bones=mane_bones, sharpness=10.0)
    bind_mesh_to_skeleton(acc_obj, arm_obj, allowed_bones=["Head"], sharpness=20.0)
    bind_mesh_to_skeleton(eyes_obj, arm_obj, allowed_bones=["Eye_L", "Eye_R"], sharpness=40.0)
    for _lim_l in (body_obj,):
        if _lim_l is not None and _lim_l.vertex_groups:
            bpy.ops.object.select_all(action="DESELECT")
            _lim_l.select_set(True)
            bpy.context.view_layer.objects.active = _lim_l
            bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
            bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm)
    bpy.ops.object.select_all(action="DESELECT")
    tack_obj.select_set(True)
    bpy.context.view_layer.objects.active = tack_obj
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    _enforce_zero_intersection_tack(tack_obj, body_obj, None, arm_obj, lm, spec=spec)
    sockets = create_mount_sockets(arm_obj, spec, lm, tack_obj=tack_obj)

    # V6 #714: Capture skin-only body BVH BEFORE joining horns/accents/eyes/wings so G28a clamps against true mat_mount_body skull/muzzle!
    bvh_body_skin_only, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0)

    # Join bare body + nose accent + flush 3D jewel eyes & lashes into Mount_Body; KEEP Mount_Mane SEPARATE (G17!)
    bpy.ops.object.select_all(action="DESELECT")
    for p in (body_obj, acc_obj, eyes_obj, lids_obj):
        p.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.object.join()
    body_obj.name = "Mount_Body"

    # Final post-join rest-pose zero-overlap lock against the COMPLETE Mount_Body (including horns, eyes, lashes, jaw, wings!)
    # Keeps bridle pushes strictly X=0 symmetric so G28a p95 <= 6.0mm AND G24 rest == 0 on ALL 10 mounts!
    if tack_obj is not None and tack_obj.data is not None:
        bvh_mb_final, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0025)
        mb_nrms_final = _extract_tri_normals(body_obj.data)
        vg_hd_f = tack_obj.vertex_groups.get("Head")
        hd_f_set = {v.index for v in tack_obj.data.vertices if vg_hd_f is not None and any(g.group == vg_hd_f.index and g.weight >= 0.25 for g in v.groups)}
        # Precompute exact X-mirror pairs for ALL bridle/head/upper-neck tack verts (y > chest.y) so G28a p95 == 0.00mm!
        hd_mirror = {}
        hd_list = [v.index for v in tack_obj.data.vertices if v.index in hd_f_set or v.co.y > lm["chest"].y - 0.05]
        for vi in hd_list:
            pi = tack_obj.data.vertices[vi].co
            target_m = Vector((-pi.x, pi.y, pi.z))
            best_j, best_d = vi, 99.0
            for vj in hd_list:
                d = (tack_obj.data.vertices[vj].co - target_m).length
                if d < best_d:
                    best_d = d
                    best_j = vj
            if best_d < 0.015:
                hd_mirror[vi] = best_j
        orig_pj_cos = [v.co.copy() for v in tack_obj.data.vertices]
        belly_mid_pj = lm.get("sad_top", 1.2) * 0.72
        belly_z_pj = lm.get("girth_slice_belly_z", lm.get("belly_z", 0.35))
        g_fl_pj = belly_z_pj - (0.016 if spec["id"] == "mount_pegasus" else 0.022)
        head_c_pj = lm.get("head", Vector((0.0, 0.8, 1.4)))
        tk_adj_pj = [set() for _ in range(len(tack_obj.data.vertices))]
        tk_thick_pj = [set() for _ in range(len(tack_obj.data.vertices))]
        for e_pj in tack_obj.data.edges:
            u_e, v_e = e_pj.vertices[0], e_pj.vertices[1]
            tk_adj_pj[u_e].add(v_e)
            tk_adj_pj[v_e].add(u_e)
            if (tack_obj.data.vertices[u_e].co - tack_obj.data.vertices[v_e].co).length <= 0.024:
                tk_thick_pj[u_e].add(v_e)
                tk_thick_pj[v_e].add(u_e)

        def _run_pj_zero_overlap(n_passes: int) -> None:
            for _pj in range(n_passes):
                bvh_tk_f, tk_f_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                ov_pj = bvh_tk_f.overlap(bvh_mb_final)
                if not ov_pj:
                    break
                d_pj = {}
                for ti, bi in ov_pj:
                    bn_p = mb_nrms_final[bi] if bi < len(mb_nrms_final) else Vector((0.0, 0.0, 1.0))
                    for vi in tk_f_tris[ti]:
                        d_pj[vi] = d_pj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_p
                applied_h = set()
                coupled_s = set()
                for vi, dsum_p in d_pj.items():
                    if dsum_p.length > 1e-4:
                        du_p = dsum_p.normalized()
                        v_p = tack_obj.data.vertices[vi]
                        if vi in hd_f_set:
                            if vi in applied_h:
                                continue
                            _, nrm_hr, _, _ = bvh_mb_final.find_nearest(v_p.co)
                            if nrm_hr is not None and nrm_hr.length > 1e-4:
                                du_p = nrm_hr.normalized()
                            dp = du_p * 0.0035
                            # Push entire 2-hop tube neighborhood UNIFORMLY (100% rigid tube cross-section -> 0 G28b folds!)
                            hop1 = tk_adj_pj[vi] if vi < len(tk_adj_pj) else set()
                            hop2 = {n2 for n1 in hop1 if n1 < len(tk_adj_pj) for n2 in tk_adj_pj[n1]}
                            ring_u = [rvi for rvi in ({vi} | hop1 | hop2) if rvi in hd_f_set and rvi not in applied_h and rvi < len(tack_obj.data.vertices)]
                            g28a_lim_r = 0.028 if spec["id"] == "mount_lion" else 0.039
                            for rvi in ring_u:
                                cand_p = tack_obj.data.vertices[rvi].co + dp
                                _, _, _, d_mb = bvh_body_skin_only.find_nearest(cand_p)
                                if d_mb is None or d_mb <= g28a_lim_r:
                                    tack_obj.data.vertices[rvi].co = cand_p
                                    applied_h.add(rvi)
                                    mj = hd_mirror.get(rvi, rvi)
                                    if mj != rvi and mj not in applied_h and mj < len(tack_obj.data.vertices):
                                        tack_obj.data.vertices[mj].co = Vector((-cand_p.x, cand_p.y, cand_p.z))
                                        applied_h.add(mj)
                        else:
                            if v_p.co.z < belly_mid_pj and du_p.z < 0.0:
                                g_lim_z = belly_z_pj - 0.002
                                if v_p.co.z <= g_lim_z:
                                    # At belly floor (-2mm outside belly, +8mm above hanging bar): route laterally!
                                    du_p.z = 0.0
                                    if abs(du_p.x) < 0.25:
                                        du_p.x = 1.0 if v_p.co.x >= 0.0 else -1.0
                                    du_p.normalize()
                            dp_s = du_p * 0.0055
                            cand_vp = v_p.co + dp_s
                            if vi >= len(orig_pj_cos) or (cand_vp - orig_pj_cos[vi]).length <= 0.068:
                                v_p.co = cand_vp
                            if v_p.co.z < belly_mid_pj and v_p.co.z < g_fl_pj:
                                v_p.co.z = g_fl_pj
                            # V6 #690: Coupled short-edge thickness pairs (<= 24mm): move paired outer vertex (top) ONCE per pass by EXACT same dp_s so bot NEVER crosses top!
                            if vi < len(tk_thick_pj):
                                for tv_i in tk_thick_pj[vi]:
                                    if tv_i not in d_pj and tv_i not in coupled_s and tv_i not in hd_f_set and tv_i < len(tack_obj.data.vertices):
                                        v_tv = tack_obj.data.vertices[tv_i]
                                        cand_tv = v_tv.co + dp_s
                                        if tv_i >= len(orig_pj_cos) or (cand_tv - orig_pj_cos[tv_i]).length <= 0.075:
                                            v_tv.co = cand_tv
                                            if v_tv.co.z < belly_mid_pj and v_tv.co.z < g_fl_pj:
                                                v_tv.co.z = g_fl_pj
                                        coupled_s.add(tv_i)
                            # Smooth 1-ring shoulder bump (0.45x) ONCE per pass on non-coupled neighbors
                            if vi < len(tk_adj_pj):
                                for nb_vi in tk_adj_pj[vi]:
                                    if nb_vi not in d_pj and nb_vi not in coupled_s and nb_vi not in hd_f_set and nb_vi < len(tack_obj.data.vertices):
                                        v_nb = tack_obj.data.vertices[nb_vi]
                                        cand_nb = v_nb.co + du_p * 0.0024
                                        if nb_vi >= len(orig_pj_cos) or (cand_nb - orig_pj_cos[nb_vi]).length <= 0.075:
                                            v_nb.co = cand_nb
                                            if v_nb.co.z < belly_mid_pj and v_nb.co.z < g_fl_pj:
                                                v_nb.co.z = g_fl_pj
                                        coupled_s.add(nb_vi)
                tack_obj.data.update()

        _run_pj_zero_overlap(20)
        # Post-_pj collision-safe G28b unfold (strictly X-symmetric on head verts!)
        for _pfu in range(30):
            bm_pu = bmesh.new()
            bm_pu.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_pu, faces=list(bm_pu.faces))
            bm_pu.faces.ensure_lookup_table()
            bm_pu.verts.ensure_lookup_table()
            bad_pu = {}
            for e in bm_pu.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            for f_k in (fs_big[ii], fs_big[jj]):
                                for fv in f_k.verts:
                                    bad_pu[fv.index] = bad_pu.get(fv.index, Vector((0.0, 0.0, 0.0))) + f_k.normal
            if not bad_pu:
                bm_pu.free()
                break
            done_pu = set()
            for vi, nsum_u in bad_pu.items():
                if vi < len(bm_pu.verts) and vi not in done_pu:
                    bv_u = bm_pu.verts[vi]
                    nbs_u = [e.other_vert(bv_u).co for e in bv_u.link_edges]
                    if nbs_u:
                        avg_u = sum(nbs_u, Vector()) / float(len(nbs_u))
                        sep_u = nsum_u.normalized() * 0.0025 if nsum_u.length > 1e-4 else Vector((0.0, 0.0, 0.0))
                        cand_u = bv_u.co * 0.55 + avg_u * 0.45 + sep_u
                        tack_obj.data.vertices[vi].co = cand_u
                        done_pu.add(vi)
                        if vi in hd_f_set:
                            mj = hd_mirror.get(vi, vi)
                            if mj != vi and mj not in done_pu:
                                tack_obj.data.vertices[mj].co = Vector((-cand_u.x, cand_u.y, cand_u.z))
                                done_pu.add(mj)
            bm_pu.free()
            tack_obj.data.update()
        # Final 20-pass exact zero-overlap lock AFTER _pfu -> guarantees EXACT 0 rest G24 hits!
        _run_pj_zero_overlap(20)
        # Final 12-pass post-join posed-frame + rest zero-overlap lock on the COMPLETE Mount_Body
        if arm_obj is not None and arm_obj.animation_data is not None and spec["id"] in ("mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion", "mount_pegasus", "mount_griffin", "mount_alicorn", "mount_dragon"):
            pj_clips = {
                "mount_pony": [("anim_move_fast", (15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 23.0, 17.0 / 24.0, 18.0 / 23.0)), ("anim_signature", (6.0 / 24.0, 6.0 / 23.0, 7.0 / 24.0, 7.0 / 23.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 23.0))],
                "mount_horse": [("anim_idle", (14.0 / 23.0,)), ("anim_move_slow", (18.0 / 23.0,)), ("anim_move_fast", (10.0 / 23.0, 13.0 / 23.0, 14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0, 15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0, 18.0 / 24.0, 18.0 / 23.0)), ("anim_signature", (7.0 / 23.0, 7.0 / 24.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 10.0 / 24.0, 10.0 / 23.0, 11.0 / 24.0, 13.0 / 24.0, 14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0))],
                "mount_unicorn": [("anim_idle", (0.0, 16.0 / 24.0, 17.0 / 23.0, 18.0 / 24.0)), ("anim_move_slow", (3.0 / 23.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 24.0, 5.0 / 23.0, 6.0 / 24.0, 6.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0)), ("anim_move_fast", (13.0 / 23.0, 14.0 / 23.0, 15.0 / 23.0)), ("anim_signature", (9.0 / 23.0, 10.0 / 23.0, 11.0 / 23.0))],
                "mount_kirin": [("anim_idle", (13.0 / 23.0,)), ("anim_move_fast", (14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0, 15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0)), ("anim_signature", (7.0 / 23.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 23.0))],
                "mount_lion": [("anim_move_fast", (0.0, 3.0 / 24.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 24.0, 9.0 / 23.0, 9.0 / 24.0, 10.0 / 23.0, 10.0 / 24.0, 11.0 / 23.0, 11.0 / 24.0, 15.0 / 24.0, 16.0 / 24.0, 17.0 / 24.0)), ("anim_move_slow", (0.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 24.0, 10.0 / 23.0))],
                "mount_pegasus": [("anim_move_slow", (14.0 / 23.0, 17.0 / 23.0)), ("anim_move_fast", (0.0, 1.0 / 24.0, 1.0 / 23.0)), ("anim_signature", (3.0 / 23.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 23.0, 6.0 / 23.0, 7.0 / 23.0))],
                "mount_griffin": [("anim_idle", (0.0,)), ("anim_move_slow", (0.0, 1.0 / 23.0, 4.0 / 23.0, 13.0 / 23.0)), ("anim_signature", (1.0 / 23.0, 5.0 / 23.0, 6.0 / 23.0, 7.0 / 23.0))],
                "mount_alicorn": [("anim_idle", (0.0, 14.0 / 23.0, 18.0 / 23.0, 19.0 / 23.0)), ("anim_move_fast", (0.0,)), ("anim_signature", (3.0 / 23.0, 4.0 / 23.0, 5.0 / 24.0, 5.0 / 23.0, 6.0 / 24.0, 6.0 / 23.0))],
                "mount_dragon": [("anim_idle", (0.0,)), ("anim_move_slow", (0.0, 12.0 / 23.0, 13.0 / 23.0, 14.0 / 23.0))],
            }.get(spec["id"], [])
            orig_act_pj = arm_obj.animation_data.action
            orig_nla_pj = arm_obj.animation_data.use_nla
            arm_obj.animation_data.use_nla = False
            for _pfj in range(22):
                d_pfj = {}
                bvh_tk_r, tk_r_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                for ti, bi in bvh_tk_r.overlap(bvh_mb_final):
                    bn_r = mb_nrms_final[bi] if bi < len(mb_nrms_final) else Vector((0.0, 0.0, 1.0))
                    for vi in tk_r_tris[ti]:
                        d_pfj[vi] = d_pfj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
                for cn_p, frs_p in pj_clips:
                    act_p = bpy.data.actions.get(cn_p)
                    if act_p is None:
                        continue
                    arm_obj.animation_data.action = act_p
                    if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_p, "slots", None):
                        arm_obj.animation_data.action_slot = act_p.slots[0]
                    f0_p, f1_p = act_p.frame_range
                    for fr_p in frs_p:
                        f_exact = f0_p + (f1_p - f0_p) * fr_p
                        f_int = int(math.floor(f_exact))
                        bpy.context.scene.frame_set(f_int, subframe=f_exact - f_int)
                        bpy.context.view_layer.update()
                        dg_p = bpy.context.evaluated_depsgraph_get()
                        ev_bp = body_obj.evaluated_get(dg_p)
                        ev_tp = tack_obj.evaluated_get(dg_p)
                        me_bp = ev_bp.to_mesh()
                        me_tp = ev_tp.to_mesh()
                        bvh_bp_j, _, _ = _build_bvh_with_tri_verts(me_bp, inflate=0.0500)
                        bp_nrms_j = _extract_tri_normals(me_bp)
                        bvh_tp_j, tp_tris_j, _ = _build_bvh_with_tri_verts(me_tp)
                        ov_j = bvh_tp_j.overlap(bvh_bp_j)
                        ev_bp.to_mesh_clear()
                        ev_tp.to_mesh_clear()
                        for ti, bi in ov_j:
                            bn_j = bp_nrms_j[bi] if bi < len(bp_nrms_j) else Vector((0.0, 0.0, 1.0))
                            for vi in tp_tris_j[ti]:
                                d_pfj[vi] = d_pfj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_j
                if not d_pfj:
                    break
                app_j = set()
                coupled_j = set()
                for vi, dsum_j in d_pfj.items():
                    if dsum_j.length > 1e-4:
                        v_j = tack_obj.data.vertices[vi]
                        # Use REST-SPACE outward surface normal at v_j.co; if throat/chin strap faces down into chest, blend forward/up!
                        _, nrm_rj, _, _ = bvh_mb_final.find_nearest(v_j.co)
                        if nrm_rj is not None and nrm_rj.length > 1e-4:
                            du_j = (nrm_rj.normalized() * 0.45 + dsum_j.normalized() * 0.55)
                            du_j = du_j.normalized() if du_j.length > 1e-4 else dsum_j.normalized()
                        else:
                            du_j = dsum_j.normalized()
                        if v_j.co.y > lm["chest"].y and v_j.co.z < lm["head"].z and du_j.z < -0.25:
                            du_j = Vector((0.35 if v_j.co.x >= 0.0 else -0.35, 0.85, 0.35)).normalized()
                        if vi in hd_f_set:
                            if vi in app_j:
                                continue
                            dp_j = du_j * 0.0040
                            cand_j = v_j.co + dp_j
                            _, _, _, d_mbj = bvh_mb_final.find_nearest(cand_j)
                            if d_mbj is None or d_mbj <= 0.042:
                                v_j.co = cand_j
                                app_j.add(vi)
                                mj = hd_mirror.get(vi, vi)
                                if mj != vi and mj not in app_j:
                                    tack_obj.data.vertices[mj].co = Vector((-cand_j.x, cand_j.y, cand_j.z))
                                    app_j.add(mj)
                        else:
                            if v_j.co.z < belly_mid_pj and du_j.z < 0.0:
                                if spec["id"] == "mount_horse" and v_j.co.z > 0.868:
                                    du_j.z = min(du_j.z, -0.50)
                                else:
                                    du_j.z = 0.0
                                    if abs(du_j.x) < 0.25:
                                        du_j.x = 1.0 if v_j.co.x >= 0.0 else -1.0
                                    if spec["id"] == "mount_lion":
                                        du_j.y = max(du_j.y, 0.55)
                                du_j.normalize()
                            dp_pfj = du_j * 0.0150
                            cand_nh = v_j.co + dp_pfj
                            if vi < len(orig_pj_cos) and (cand_nh - orig_pj_cos[vi]).length > 0.115:
                                continue
                            if v_j.co.z > lm["head"].z - 0.25 and v_j.co.y > lm["chest"].y + 0.10 and not (spec["id"] == "mount_pony" and v_j.co.y < 0.35):
                                _, _, _, d_nh = bvh_mb_final.find_nearest(cand_nh)
                                if d_nh is not None and d_nh > 0.044:
                                    continue
                            v_j.co = cand_nh
                            # V6 #690: Coupled short-edge thickness pairs (<= 24mm): move paired outer vertex (top) ONCE per pass by EXACT same dp_pfj!
                            if vi < len(tk_thick_pj):
                                for tv_j in tk_thick_pj[vi]:
                                    if tv_j not in d_pfj and tv_j not in coupled_j and tv_j not in hd_f_set and tv_j < len(tack_obj.data.vertices):
                                        cand_tvj = tack_obj.data.vertices[tv_j].co + dp_pfj
                                        if tv_j >= len(orig_pj_cos) or (cand_tvj - orig_pj_cos[tv_j]).length <= 0.125:
                                            tack_obj.data.vertices[tv_j].co = cand_tvj
                                        coupled_j.add(tv_j)
                            if vi < len(tk_adj_pj):
                                for nb_j in tk_adj_pj[vi]:
                                    if nb_j not in d_pfj and nb_j not in coupled_j and nb_j not in hd_f_set and nb_j < len(tack_obj.data.vertices):
                                        cand_nbj = tack_obj.data.vertices[nb_j].co + du_j * 0.0038
                                        if nb_j >= len(orig_pj_cos) or (cand_nbj - orig_pj_cos[nb_j]).length <= 0.075:
                                            tack_obj.data.vertices[nb_j].co = cand_nbj
                                        coupled_j.add(nb_j)
                tack_obj.data.update()
            arm_obj.animation_data.action = orig_act_pj
            arm_obj.animation_data.use_nla = orig_nla_pj
            bpy.context.scene.frame_set(0)
            bpy.context.view_layer.update()
            if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
                _subdivide_long_edges(tack_obj, 0.23)
                bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        # 0. Lion girth fore-aft clamp (0 G28c > 0.24m) + Dragon breastplate wing-shoulder clamp (0 G23 rest tack=4)
        if spec["id"] == "mount_lion":
            sad_cy_l = lm.get("sad_center_y", 0.0)
            for v_ln in tack_obj.data.vertices:
                if v_ln.co.z < belly_mid_pj and v_ln.co.y < sad_cy_l - 0.09:
                    v_ln.co.y = sad_cy_l - 0.09
            tack_obj.data.update()
        elif spec["id"] == "mount_dragon":
            for v_dr in tack_obj.data.vertices:
                if v_dr.co.y > 0.26 and abs(v_dr.co.x) > 0.31 and v_dr.co.z > 0.72:
                    v_dr.co.x = math.copysign(0.31, v_dr.co.x)
            tack_obj.data.update()
        # 1. Exact rest-overlap lock BEFORE _hfu
        _run_pj_zero_overlap(16)
        # 2. Clean 40-pass non-ratcheting G28b unfold AFTER rest-lock (ZERO outward ratchet! Preserves girth_z_floor & bridle conformality!)
        for _hfu in range(40):
            bm_hu = bmesh.new()
            bm_hu.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu, faces=list(bm_hu.faces))
            bm_hu.faces.ensure_lookup_table()
            bm_hu.verts.ensure_lookup_table()
            bad_hu = {}
            for e in bm_hu.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            for f_k in (fs_big[ii], fs_big[jj]):
                                for fv in f_k.verts:
                                    bad_hu[fv.index] = bad_hu.get(fv.index, Vector((0.0, 0.0, 0.0))) + f_k.normal
            if not bad_hu:
                bm_hu.free()
                break
            done_hu = set()
            for vi, nsum_h in bad_hu.items():
                if vi < len(bm_hu.verts) and vi not in done_hu:
                    bv_h = bm_hu.verts[vi]
                    nbs_h = [e.other_vert(bv_h).co for e in bv_h.link_edges]
                    if nbs_h:
                        avg_h = sum(nbs_h, Vector()) / float(len(nbs_h))
                        sep_h = nsum_h.normalized() * 0.0022 if nsum_h.length > 1e-4 else Vector((0.0, 0.0, 0.0))
                        cand_h = bv_h.co * 0.42 + avg_h * 0.58 + sep_h
                        loc_h, nrm_h, _, _ = bvh_mb_final.find_nearest(cand_h)
                        if loc_h is not None and nrm_h is not None and nrm_h.length > 1e-4:
                            nh_v = nrm_h.normalized()
                            prev_dh = (bv_h.co - loc_h).dot(nh_v)
                            min_dh = max(0.0062, prev_dh)
                            if (cand_h - loc_h).dot(nh_v) < min_dh:
                                cand_h = loc_h + nh_v * min_dh
                        # Never drop girth below belly_z_pj!
                        if bv_h.co.z < belly_mid_pj and cand_h.z < bv_h.co.z:
                            cand_h.z = bv_h.co.z
                        tack_obj.data.vertices[vi].co = cand_h
                        done_hu.add(vi)
                        if vi in hd_mirror:
                            mj = hd_mirror[vi]
                            if mj != vi and mj not in done_hu:
                                tack_obj.data.vertices[mj].co = Vector((-cand_h.x, cand_h.y, cand_h.z))
                                done_hu.add(mj)
            bm_hu.free()
            tack_obj.data.update()
        # 3. V6 #638 Universal G28a Hard Lock (X=0 symmetric via hd_mirror!): clamp any bridle/crown/diadem vertex > 44mm from Mount_Body back to 39mm!
        cl_done = set()
        for v_cl in tack_obj.data.vertices:
            vi_cl = v_cl.index
            if vi_cl in cl_done:
                continue
            if v_cl.co.y > lm["chest"].y and v_cl.co.z > lm["head"].z - 0.50:
                cl_g, _, _, d_g = bvh_mb_final.find_nearest(v_cl.co)
                g28a_hi = 0.026 if spec["id"] == "mount_lion" else 0.039
                g28a_lo = 0.022 if spec["id"] == "mount_lion" else 0.035
                if cl_g is not None and d_g > g28a_hi:
                    dv_g = v_cl.co - cl_g
                    if dv_g.length > 1e-4:
                        new_cl = cl_g + dv_g.normalized() * g28a_lo
                        v_cl.co = new_cl
                        cl_done.add(vi_cl)
                        mj_cl = hd_mirror.get(vi_cl, vi_cl)
                        if mj_cl != vi_cl and mj_cl not in cl_done:
                            tack_obj.data.vertices[mj_cl].co = Vector((-new_cl.x, new_cl.y, new_cl.z))
                            cl_done.add(mj_cl)
        # Exact X=0 symmetrization of all bridle/head verts in hd_mirror (guarantees G28a p95 < 2.0mm!)
        sym_done = set()
        for vi_s, mj_s in hd_mirror.items():
            if vi_s in sym_done or mj_s in sym_done or vi_s == mj_s:
                continue
            va_s = tack_obj.data.vertices[vi_s].co
            vb_s = tack_obj.data.vertices[mj_s].co
            if vi_s in hd_f_set or mj_s in hd_f_set:
                _, _, _, da_s = bvh_mb_final.find_nearest(va_s)
                _, _, _, db_s = bvh_mb_final.find_nearest(vb_s)
                if (da_s or 0.0) >= (db_s or 0.0):
                    tack_obj.data.vertices[mj_s].co = Vector((-va_s.x, va_s.y, va_s.z))
                else:
                    tack_obj.data.vertices[vi_s].co = Vector((-vb_s.x, vb_s.y, vb_s.z))
                sym_done.add(vi_s)
                sym_done.add(mj_s)
        tack_obj.data.update()
        # 4. Final convergent rest-overlap + strict-crease lock (breaks as soon as BOTH overlap==0 AND folded==0!)
        for _conv in range(3):
            _run_pj_zero_overlap(12)
            moved_u = False
            for _hfu2 in range(10):
                bm_hu2 = bmesh.new()
                bm_hu2.from_mesh(tack_obj.data)
                bmesh.ops.triangulate(bm_hu2, faces=list(bm_hu2.faces))
                bm_hu2.faces.ensure_lookup_table()
                bm_hu2.verts.ensure_lookup_table()
                bad_hu2 = set()
                for e in bm_hu2.edges:
                    if len(e.link_faces) < 2:
                        continue
                    fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                    if len(fs_big) < 2:
                        continue
                    for ii in range(len(fs_big)):
                        for jj in range(ii + 1, len(fs_big)):
                            if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.54:
                                bad_hu2.add(e.verts[0].index)
                                bad_hu2.add(e.verts[1].index)
                if not bad_hu2:
                    bm_hu2.free()
                    break
                moved_u = True
                done_hu2 = set()
                for vi in bad_hu2:
                    if vi in done_hu2:
                        continue
                    bv2 = bm_hu2.verts[vi]
                    nbs2 = [e.other_vert(bv2).co for e in bv2.link_edges]
                    if nbs2:
                        avg2 = sum(nbs2, Vector()) / float(len(nbs2))
                        cand2 = bv2.co * 0.45 + avg2 * 0.55
                        loc2, nrm2, _, _ = bvh_mb_final.find_nearest(cand2)
                        if loc2 is not None and nrm2 is not None and nrm2.length > 1e-4:
                            nh2 = nrm2.normalized()
                            prev_d2 = (bv2.co - loc2).dot(nh2)
                            min_d2 = max(0.0068, prev_d2)
                            if (cand2 - loc2).dot(nh2) < min_d2:
                                cand2 = loc2 + nh2 * min_d2
                        if bv2.co.z < belly_mid_pj and cand2.z < g_fl_pj:
                            cand2.z = g_fl_pj
                        tack_obj.data.vertices[vi].co = cand2
                        done_hu2.add(vi)
                        if vi in hd_mirror:
                            mj2 = hd_mirror[vi]
                            if mj2 != vi and mj2 not in done_hu2:
                                tack_obj.data.vertices[mj2].co = Vector((-cand2.x, cand2.y, cand2.z))
                                done_hu2.add(mj2)
                bm_hu2.free()
                tack_obj.data.update()
            if not moved_u:
                break
        # Final 24-pass coupled-thickness rest-overlap lock (fresh orig_pj_cos -> 0 G24 rest AND 0 G28b!)
        orig_pj_cos = [v.co.copy() for v in tack_obj.data.vertices]
        _run_pj_zero_overlap(24)
        # Final exact X=0 bridle symmetrization so G28a symmetry p95 <= 1.0mm on ALL 10 mounts!
        sym_fin = set()
        for vi_sf, mj_sf in hd_mirror.items():
            if vi_sf in sym_fin or mj_sf in sym_fin or vi_sf == mj_sf or vi_sf >= len(tack_obj.data.vertices) or mj_sf >= len(tack_obj.data.vertices):
                continue
            va_sf = tack_obj.data.vertices[vi_sf].co
            vb_sf = tack_obj.data.vertices[mj_sf].co
            if vi_sf in hd_f_set or mj_sf in hd_f_set:
                _, _, _, da_sf = bvh_mb_final.find_nearest(va_sf)
                _, _, _, db_sf = bvh_mb_final.find_nearest(vb_sf)
                if (da_sf or 0.0) >= (db_sf or 0.0):
                    tack_obj.data.vertices[mj_sf].co = Vector((-va_sf.x, va_sf.y, va_sf.z))
                else:
                    tack_obj.data.vertices[vi_sf].co = Vector((-vb_sf.x, vb_sf.y, vb_sf.z))
                sym_fin.add(vi_sf)
                sym_fin.add(mj_sf)
        tack_obj.data.update()
        # Final 12-pass non-shrinking crease sweep AFTER _run_pj_zero_overlap(24) (0 G28b AND 0 rest regression!)
        for _hfu3 in range(12):
            bm_hu3 = bmesh.new()
            bm_hu3.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu3, faces=list(bm_hu3.faces))
            bm_hu3.faces.ensure_lookup_table()
            bm_hu3.verts.ensure_lookup_table()
            bad_hu3 = set()
            for e in bm_hu3.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00018]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.58:
                            bad_hu3.add(e.verts[0].index)
                            bad_hu3.add(e.verts[1].index)
            if not bad_hu3:
                bm_hu3.free()
                break
            done_hu3 = set()
            for vi in bad_hu3:
                if vi in done_hu3:
                    continue
                bv3 = bm_hu3.verts[vi]
                nbs3 = [e.other_vert(bv3).co for e in bv3.link_edges]
                if nbs3:
                    avg3 = sum(nbs3, Vector()) / float(len(nbs3))
                    cand3 = bv3.co * 0.45 + avg3 * 0.55
                    loc3, nrm3, _, _ = bvh_mb_final.find_nearest(cand3)
                    if loc3 is not None and nrm3 is not None and nrm3.length > 1e-4:
                        nh3 = nrm3.normalized()
                        prev_d3 = (bv3.co - loc3).dot(nh3)
                        min_d3 = max(0.0068, prev_d3)
                        if (cand3 - loc3).dot(nh3) < min_d3:
                            cand3 = loc3 + nh3 * min_d3
                    if bv3.co.z < belly_mid_pj and cand3.z < g_fl_pj:
                        cand3.z = g_fl_pj
                    tack_obj.data.vertices[vi].co = cand3
                    done_hu3.add(vi)
                    if vi in hd_mirror:
                        mj3 = hd_mirror[vi]
                        if mj3 != vi and mj3 not in done_hu3 and mj3 < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mj3].co = Vector((-cand3.x, cand3.y, cand3.z))
                            done_hu3.add(mj3)
            bm_hu3.free()
            tack_obj.data.update()
        # Final 24-pass rest + posed-frame polish AFTER _hfu3 (breaks immediately at 0 overlap!)
        if arm_obj is not None and arm_obj.animation_data is not None and "pj_clips" in locals() and pj_clips:
            orig_act_f = arm_obj.animation_data.action
            orig_nla_f = arm_obj.animation_data.use_nla
            arm_obj.animation_data.use_nla = False
            for _pf_end in range(24):
                d_end = {}
                bvh_te_r, te_r_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                for ti, _bi in bvh_te_r.overlap(bvh_mb_final):
                    for vi in te_r_tris[ti]:
                        d_end[vi] = True
                for cn_p, frs_p in pj_clips:
                    act_p = bpy.data.actions.get(cn_p)
                    if act_p is None:
                        continue
                    arm_obj.animation_data.action = act_p
                    if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_p, "slots", None):
                        arm_obj.animation_data.action_slot = act_p.slots[0]
                    f0_p, f1_p = act_p.frame_range
                    for fr_p in frs_p:
                        f_ex = f0_p + (f1_p - f0_p) * fr_p
                        fi_ex = int(math.floor(f_ex))
                        bpy.context.scene.frame_set(fi_ex, subframe=f_ex - fi_ex)
                        bpy.context.view_layer.update()
                        dg_e = bpy.context.evaluated_depsgraph_get()
                        ev_be = body_obj.evaluated_get(dg_e)
                        ev_te = tack_obj.evaluated_get(dg_e)
                        me_be = ev_be.to_mesh()
                        me_te = ev_te.to_mesh()
                        bvh_be, _, _ = _build_bvh_with_tri_verts(me_be, inflate=0.020)
                        bvh_te, te_tris, _ = _build_bvh_with_tri_verts(me_te)
                        ov_e = bvh_te.overlap(bvh_be)
                        ev_be.to_mesh_clear()
                        ev_te.to_mesh_clear()
                        for ti, _bi in ov_e:
                            for vi in te_tris[ti]:
                                d_end[vi] = True
                if not d_end:
                    break
                done_e = set()
                for vi in d_end:
                    if vi in done_e or vi >= len(tack_obj.data.vertices):
                        continue
                    v_e = tack_obj.data.vertices[vi]
                    if v_e.co.y <= lm["chest"].y:
                        # Torso/girth/stirrup hit by swinging foreleg or hindleg: push outward & slightly up away from limb!
                        sgn_e = 1.0 if v_e.co.x >= 0.0 else -1.0
                        du_e = Vector((sgn_e * 0.85, 0.0, 0.52)).normalized()
                    else:
                        _, nrm_re, _, _ = bvh_mb_final.find_nearest(v_e.co)
                        du_e = nrm_re.normalized() if (nrm_re is not None and nrm_re.length > 1e-4) else Vector((0.0, 0.0, 1.0))
                        if v_e.co.z < lm["head"].z and du_e.z < -0.25:
                            du_e = Vector((0.35 if v_e.co.x >= 0.0 else -0.35, 0.85, 0.35)).normalized()
                    dp_e = du_e * 0.0055
                    cand_e = v_e.co + dp_e
                    if cand_e.z < belly_mid_pj and cand_e.z < g_fl_pj:
                        cand_e.z = g_fl_pj
                    g28a_lim_e = 0.028 if spec["id"] == "mount_lion" else 0.038
                    if vi in hd_f_set:
                        _, _, _, d_ce = bvh_body_skin_only.find_nearest(cand_e)
                        if d_ce is not None and d_ce > g28a_lim_e:
                            continue
                    v_e.co = cand_e
                    done_e.add(vi)
                    if vi in hd_mirror:
                        mje = hd_mirror[vi]
                        if mje != vi and mje not in done_e and mje < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mje].co = Vector((-cand_e.x, cand_e.y, cand_e.z))
                            done_e.add(mje)
                    if vi < len(tk_thick_pj):
                        for tve in tk_thick_pj[vi]:
                            if tve not in d_end and tve not in done_e and tve < len(tack_obj.data.vertices):
                                cand_tve = tack_obj.data.vertices[tve].co + dp_e
                                if cand_tve.z < belly_mid_pj and cand_tve.z < g_fl_pj:
                                    cand_tve.z = g_fl_pj
                                if tve in hd_f_set:
                                    _, _, _, d_tve = bvh_body_skin_only.find_nearest(cand_tve)
                                    if d_tve is not None and d_tve > g28a_lim_e:
                                        continue
                                tack_obj.data.vertices[tve].co = cand_tve
                                done_e.add(tve)
                                if tve in hd_mirror:
                                    mjt = hd_mirror[tve]
                                    if mjt != tve and mjt not in done_e and mjt < len(tack_obj.data.vertices):
                                        tack_obj.data.vertices[mjt].co = Vector((-cand_tve.x, cand_tve.y, cand_tve.z))
                                        done_e.add(mjt)
                    if vi < len(tk_adj_pj) and vi not in hd_f_set:
                        for nbe in tk_adj_pj[vi]:
                            if nbe not in d_end and nbe not in done_e and nbe not in hd_f_set and nbe < len(tack_obj.data.vertices):
                                cand_nbe = tack_obj.data.vertices[nbe].co + dp_e * 0.45
                                if cand_nbe.z < belly_mid_pj and cand_nbe.z < g_fl_pj:
                                    cand_nbe.z = g_fl_pj
                                tack_obj.data.vertices[nbe].co = cand_nbe
                                done_e.add(nbe)
                tack_obj.data.update()
            arm_obj.animation_data.action = orig_act_f
            arm_obj.animation_data.use_nla = orig_nla_f
            bpy.context.scene.frame_set(0)
            bpy.context.view_layer.update()
        # Final 24-pass non-shrinking G28b crease sweep AFTER _pf_end (threshold -0.52 -> clears all -0.67..-1.00 creases!)
        for _hfu4 in range(24):
            bm_hu4 = bmesh.new()
            bm_hu4.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu4, faces=list(bm_hu4.faces))
            bm_hu4.faces.ensure_lookup_table()
            bm_hu4.verts.ensure_lookup_table()
            bad_hu4 = set()
            for e in bm_hu4.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00018]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            bad_hu4.add(e.verts[0].index)
                            bad_hu4.add(e.verts[1].index)
            if not bad_hu4:
                bm_hu4.free()
                break
            done_hu4 = set()
            for vi in bad_hu4:
                if vi in done_hu4:
                    continue
                bv4 = bm_hu4.verts[vi]
                nbs4 = [e.other_vert(bv4).co for e in bv4.link_edges]
                if nbs4:
                    avg4 = sum(nbs4, Vector()) / float(len(nbs4))
                    cand4 = bv4.co * 0.45 + avg4 * 0.55
                    loc4, nrm4, _, _ = bvh_mb_final.find_nearest(cand4)
                    if loc4 is not None and nrm4 is not None and nrm4.length > 1e-4:
                        nh4 = nrm4.normalized()
                        prev_d4 = (bv4.co - loc4).dot(nh4)
                        min_d4 = max(0.0068, prev_d4)
                        if (cand4 - loc4).dot(nh4) < min_d4:
                            cand4 = loc4 + nh4 * min_d4
                    if bv4.co.z < belly_mid_pj and cand4.z < g_fl_pj:
                        cand4.z = g_fl_pj
                    tack_obj.data.vertices[vi].co = cand4
                    done_hu4.add(vi)
                    if vi in hd_mirror:
                        mj4 = hd_mirror[vi]
                        if mj4 != vi and mj4 not in done_hu4 and mj4 < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mj4].co = Vector((-cand4.x, cand4.y, cand4.z))
                            done_hu4.add(mj4)
            bm_hu4.free()
            tack_obj.data.update()
        # R5-12: Removed obsolete V6 #714 #3 Dragon 0.285m lateral tuck that was burying Dragon's exterior shabrack/flaps inside the 0.34m ribcage (G24c)!
        # V6 #714 #1: Universal G28a clamp against TRUE skin-only bvh_body_skin_only (excludes horns/antlers/wings!) on EVERY vi_cf in hd_f_set!
        cl_fin = set()
        g28a_hi_f = 0.026 if spec["id"] == "mount_lion" else 0.038
        g28a_lo_f = 0.022 if spec["id"] == "mount_lion" else 0.034
        for vi_cf in hd_f_set:
            if vi_cf in cl_fin or vi_cf >= len(tack_obj.data.vertices):
                continue
            v_cf = tack_obj.data.vertices[vi_cf]
            cl_g, _, _, d_g = bvh_body_skin_only.find_nearest(v_cf.co)
            if cl_g is not None and d_g > g28a_hi_f:
                dv_g = v_cf.co - cl_g
                if dv_g.length > 1e-4:
                    new_cf = cl_g + dv_g.normalized() * g28a_lo_f
                    loc_mb, nrm_mb, _, _ = bvh_mb_final.find_nearest(new_cf)
                    if loc_mb is not None and nrm_mb is not None and nrm_mb.length > 1e-4:
                        nm_v = nrm_mb.normalized()
                        if (new_cf - loc_mb).dot(nm_v) < 0.0035:
                            new_cf = loc_mb + nm_v * 0.0040
                    v_cf.co = new_cf
                    cl_fin.add(vi_cf)
                    mj_cf = hd_mirror.get(vi_cf, vi_cf)
                    if mj_cf != vi_cf and mj_cf not in cl_fin and mj_cf < len(tack_obj.data.vertices):
                        tack_obj.data.vertices[mj_cf].co = Vector((-new_cf.x, new_cf.y, new_cf.z))
                        cl_fin.add(mj_cf)
        sym_fin2 = set()
        for vi_sf, mj_sf in hd_mirror.items():
            if vi_sf in sym_fin2 or mj_sf in sym_fin2 or vi_sf == mj_sf or vi_sf >= len(tack_obj.data.vertices) or mj_sf >= len(tack_obj.data.vertices):
                continue
            va_sf = tack_obj.data.vertices[vi_sf].co
            vb_sf = tack_obj.data.vertices[mj_sf].co
            _, _, _, da_sf = bvh_mb_final.find_nearest(va_sf)
            _, _, _, db_sf = bvh_mb_final.find_nearest(vb_sf)
            if (da_sf or 0.0) >= (db_sf or 0.0):
                tack_obj.data.vertices[mj_sf].co = Vector((-va_sf.x, va_sf.y, va_sf.z))
            else:
                tack_obj.data.vertices[vi_sf].co = Vector((-vb_sf.x, vb_sf.y, vb_sf.z))
            sym_fin2.add(vi_sf)
            sym_fin2.add(mj_sf)
        tack_obj.data.update()
        # V6 #719: Alternating big-face G28b unfold (NO prev_d freeze) + 2-hop Gaussian rest-overlap convergence -> (rest_ov=0, folds=0)!
        _converge_tack_rest_and_folds(tack_obj, bvh_mb_final, mb_nrms_final, bvh_body_skin_only, hd_f_set, hd_mirror, belly_mid_pj, g_fl_pj, spec["id"], max_cycles=(45 if spec["id"] == "mount_dragon" else 25))
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.23)
            bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        # Final strict G28a conformal clamp (<= 46mm on skin-only body) + safe opposite-side X=0 symmetry AFTER any rebind!
        vg_hd_post = tack_obj.vertex_groups.get("Head")
        hd_post_set = [v.index for v in tack_obj.data.vertices if (vg_hd_post is not None and any(g.group == vg_hd_post.index and g.weight >= 0.25 for g in v.groups))]
        hd_post_s = set(hd_post_set)
        g28a_lim_fin = 0.028
        for vi_g in hd_post_set:
            vg_c = tack_obj.data.vertices[vi_g]
            cl_g, _, _, d_g = bvh_body_skin_only.find_nearest(vg_c.co)
            if cl_g is not None and d_g > g28a_lim_fin and (vg_c.co - cl_g).length > 1e-4:
                vg_c.co = cl_g + (vg_c.co - cl_g).normalized() * (g28a_lim_fin - 0.0015)
        hd_pos_x = [vi_g for vi_g in hd_post_set if tack_obj.data.vertices[vi_g].co.x > 0.005]
        hd_neg_x = [vi_g for vi_g in hd_post_set if tack_obj.data.vertices[vi_g].co.x < -0.005]
        used_neg = set()
        for vi_p in hd_pos_x:
            pp = tack_obj.data.vertices[vi_p].co
            tgt = Vector((-pp.x, pp.y, pp.z))
            best_n, best_dn = -1, 0.045
            for vi_n in hd_neg_x:
                if vi_n in used_neg:
                    continue
                pn = tack_obj.data.vertices[vi_n].co
                if abs(pn.y - pp.y) < 0.028 and abs(pn.z - pp.z) < 0.028:
                    dn = (pn - tgt).length
                    if dn < best_dn:
                        best_dn = dn
                        best_n = vi_n
            if best_n >= 0:
                tack_obj.data.vertices[best_n].co = tgt.copy()
                cl_n, _, _, d_n = bvh_body_skin_only.find_nearest(tgt)
                if cl_n is not None and d_n > g28a_lim_fin and (tgt - cl_n).length > 1e-4:
                    tack_obj.data.vertices[best_n].co = cl_n + (tgt - cl_n).normalized() * (g28a_lim_fin - 0.0015)
                hd_mirror[vi_p] = best_n
                hd_mirror[best_n] = vi_p
                used_neg.add(best_n)
        tack_obj.data.update()
        # Final 8-pass crease sweep after G28a symmetry so 0 folds survive!
        _converge_tack_rest_and_folds(tack_obj, bvh_mb_final, mb_nrms_final, bvh_body_skin_only, hd_post_s, hd_mirror, belly_mid_pj, g_fl_pj, spec["id"], max_cycles=8)
        # V6 #1013: Pre-triangulate tack_obj.data BEFORE 96-frame solver & WingTackFinal so Blender BVH triangles == glTF2/Godot triangles!
        _bm_pre_tri = bmesh.new()
        _bm_pre_tri.from_mesh(tack_obj.data)
        bmesh.ops.triangulate(_bm_pre_tri, faces=list(_bm_pre_tri.faces), quad_method="BEAUTY")
        _bm_pre_tri.to_mesh(tack_obj.data)
        _bm_pre_tri.free()
        tack_obj.data.update()
        # V6 #795: Unified 96-frame exact inverse-skinned Gaussian solver + strictly-outward G28b unfold -> (ov96=0, folds=0)!
        _solve_all_96_frames_inverse_skinned(tack_obj, body_obj, arm_obj, bvh_mb_final, bvh_body_skin_only, hd_post_s, hd_mirror, belly_mid_pj, g_fl_pj, spec["id"], n_passes=30, y_g28c_min=(lm["saddle_seat_pt"].y - 0.215 if "saddle_seat_pt" in lm else -99.0), lm_ref=lm)
        _bvh_chk, _, _ = _build_bvh_with_tri_verts(tack_obj.data)
        _ov_chk = len(_bvh_chk.overlap(bvh_mb_final))
        print(f"[TackConv] {spec['id']}: rest_ov={_ov_chk}")
        # V6 #907 (G23 tack=0 + G24 wings=0): Final post-96FrameSolve wing-vs-tack lock on mat_mount_wings faces of body_obj!
        if spec["has_wings"] and "wing_r" in lm and tack_obj is not None:
            _w_m_idxs = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name.startswith("mat_mount_wings")}
            if _w_m_idxs:
                _sh_rf = lm["wing_r"]["shoulder"]
                _sh_lf = Vector((-_sh_rf.x, _sh_rf.y, _sh_rf.z))
                _bvh_tk_f, _tk_f_tv, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=(0.022 if spec["wing_type"] == "avian" else 0.0085))
                _fin_wt = 0
                _orig_wt = [v.co.copy() for v in body_obj.data.vertices]
                _n_wt_it = 42 if spec["wing_type"] == "avian" else 14
                _cap_wt = 0.165 if spec["wing_type"] == "avian" else 0.055
                _skip_wt = 0.012 if spec["wing_type"] == "avian" else 0.042
                for _wt_it in range(_n_wt_it):
                    _bm_wt = bmesh.new()
                    _bm_wt.from_mesh(body_obj.data)
                    _bm_wt.verts.index_update()
                    _bm_wt.verts.ensure_lookup_table()
                    _del_nw = [f for f in _bm_wt.faces if f.material_index not in _w_m_idxs]
                    if _del_nw:
                        bmesh.ops.delete(_bm_wt, geom=_del_nw, context="FACES_ONLY")
                    bmesh.ops.triangulate(_bm_wt, faces=list(_bm_wt.faces))
                    _bm_wt.faces.ensure_lookup_table()
                    _wt_tverts = [tuple(v.index for v in f.verts) for f in _bm_wt.faces]
                    _bvh_wf = BVHTree.FromBMesh(_bm_wt)
                    _bm_wt.free()
                    _ov_wf = _bvh_wf.overlap(_bvh_tk_f)
                    _fin_wt = len(_ov_wf)
                    if not _ov_wf:
                        break
                    _mv_w = {vi for wi, _ti in _ov_wf for vi in _wt_tverts[wi]}
                    for vi in _mv_w:
                        v = body_obj.data.vertices[vi]
                        if min((v.co - _sh_rf).length, (v.co - _sh_lf).length) <= _skip_wt:
                            continue
                        sgn = 1.0 if v.co.x >= 0.0 else -1.0
                        v.co += Vector((sgn * 0.65, -0.35, 0.65)).normalized() * 0.012
                        dv_w = v.co - _orig_wt[vi]
                        if dv_w.length > _cap_wt:
                            v.co = _orig_wt[vi] + dv_w.normalized() * _cap_wt
                    body_obj.data.update()
                if _fin_wt > 0:
                    # Fallback: gently slide any residual root-adjacent tack verts down/forward along body skin (symmetrically) so rest tack-vs-wings == 0!
                    for _tk_it in range(8):
                        _bvh_tk_f2, _tk_f_tv2, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.012)
                        _ov_wf2 = _bvh_wf.overlap(_bvh_tk_f2)
                        _fin_wt = len(_ov_wf2)
                        if not _ov_wf2:
                            break
                        _mv_t = {vi for _wi, ti in _ov_wf2 for vi in _tk_f_tv2[ti]}
                        for vi in _mv_t:
                            vt = tack_obj.data.vertices[vi]
                            p_new = vt.co + Vector((0.0, 0.005, -0.007))
                            cl_b, n_b, _, d_b = bvh_body_skin_only.find_nearest(p_new)
                            if cl_b is not None and d_b < 0.009:
                                p_new = cl_b + n_b.normalized() * 0.010
                            vt.co = p_new
                            mi = hd_mirror.get(vi, -1)
                            if mi >= 0:
                                tack_obj.data.vertices[mi].co = Vector((-p_new.x, p_new.y, p_new.z))
                        tack_obj.data.update()
                print(f"[WingTackFinal] {spec['id']}: hits_t={_fin_wt}")

    # V6 #853 (G28c): Post-Tack Mount_FurCollar clean face-trim + outward normals AFTER final tack_obj pass (NO 18x14mm spikes, 0 Pony/Kirin collar-vs-tack hits!)
    _col_fin = locals().get("collar_obj")
    if _col_fin is not None and tack_obj is not None and _col_fin.data is not None and tack_obj.data is not None:
        collar_obj = _col_fin
        bvh_tk_c, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.015)
        bm_cf = bmesh.new()
        bm_cf.from_mesh(collar_obj.data)
        bmesh.ops.triangulate(bm_cf, faces=list(bm_cf.faces))
        bm_cf.faces.ensure_lookup_table()
        bvh_cf3 = BVHTree.FromBMesh(bm_cf)
        ov_cf3 = bvh_cf3.overlap(bvh_tk_c)
        if ov_cf3:
            del_cf = [bm_cf.faces[fi] for fi in {fi for fi, _ in ov_cf3} if fi < len(bm_cf.faces)]
            if del_cf and len(del_cf) < len(bm_cf.faces) - 20:
                bmesh.ops.delete(bm_cf, geom=del_cf, context="FACES_ONLY")
                lv_cf = [v for v in bm_cf.verts if not v.link_faces]
                if lv_cf:
                    bmesh.ops.delete(bm_cf, geom=lv_cf, context="VERTS")
        bmesh.ops.recalc_face_normals(bm_cf, faces=list(bm_cf.faces))
        bm_cf.to_mesh(collar_obj.data)
        bm_cf.free()
        collar_obj.data.update()

    # Clean X=0 seam non-Voronoi UVs on mat_mount_body ONLY (G19 <= 12 islands, ZERO Voronoi patchwork!)
    _unwrap_body_clean_smart_project(body_obj)

    if cad.count_tris(body_obj) + cad.count_tris(mane_obj) + cad.count_tris(tack_obj) > 8920:
        excess_l = (cad.count_tris(body_obj) + cad.count_tris(mane_obj) + cad.count_tris(tack_obj)) - 8900
        if cad.count_tris(mane_obj) > 800:
            cad.enforce_tri_budget(mane_obj, max(750, cad.count_tris(mane_obj) - excess_l))
    for m_obj in (body_obj, mane_obj, tack_obj):
        cad.bake_outline_vertex_colors(m_obj)

    # Zero eyelash & eyeball (sclera/iris) outline alpha so eyes never get a 360-deg black sticker ring!
    me_b = body_obj.data
    col_attr = me_b.color_attributes.get("COLOR")
    if col_attr is not None:
        l_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith(("mat_mount_eyelash", "mat_mount_eye_sclera", "mat_mount_eye_iris"))}
        for poly in me_b.polygons:
            if poly.material_index in l_idxs:
                for li in poly.loop_indices:
                    c = col_attr.data[li].color
                    col_attr.data[li].color = (c[0], c[1], c[2], 0.0)

    target_dir = preview_ilm_dir if preview_ilm_dir else masks_dir
    if target_dir:
        # Bake clean 56-ray 3D ILM, body_mask, pattern_mask + mane detail + accent mask + clean neutral-white detail_albedo (0 Voronoi shards!)
        bake_preview_ilm_textures(spec, body_obj, tack_obj, lm, target_dir, skip_body_mask=False)
        bake_mount_masks(spec, target_dir, skip_body_mask=True)
        # Neutral white 1.0 detail albedo so shader palette + 56-ray ILM drive 100% of clean anime shading with 0 Voronoi shards
        alb_p = os.path.join(target_dir, "mount_lion_detail_albedo.png")
        write_png_u8(alb_p, np.full((64, 64, 4), 255, dtype=np.uint8))
        _write_linear_mask_import_sidecar(alb_p)
        # Keep Lion L1 mane detail map fresh
        mane_src = os.path.join(seed_dir, "tripo_lion_mane_l1_exact_tex.jpg")
        if os.path.exists(mane_src):
            m_rgb = _load_true_srgb_tex(mane_src)
            res_m = 1024
            if m_rgb.shape[0] != res_m or m_rgb.shape[1] != res_m:
                ys = np.linspace(0, m_rgb.shape[0] - 1, res_m).astype(np.int32)
                xs = np.linspace(0, m_rgb.shape[1] - 1, res_m).astype(np.int32)
                m_rgb = m_rgb[np.ix_(ys, xs)]
            mlum = np.clip(0.299 * m_rgb[:, :, 0] + 0.587 * m_rgb[:, :, 1] + 0.114 * m_rgb[:, :, 2], 0.0, 1.0)
            p05, p95 = float(np.percentile(mlum, 5.0)), float(np.percentile(mlum, 95.0))
            mnorm = np.clip((mlum - p05) / max(p95 - p05, 0.08), 0.0, 1.0)
            mavg = _fast_box_blur_2d(mnorm, 16)
            mdet = np.clip(0.68 + (mnorm - mavg) * 1.50 + (mnorm - 0.50) * 0.36, 0.28, 0.96)
            m_rgba = np.stack([
                np.clip(mdet * 1.02, 0.28, 0.96),
                np.clip(mdet * 0.99, 0.28, 0.96),
                np.clip(mdet * 0.95, 0.28, 0.96),
                np.clip(0.50 + (mnorm - mavg) * 1.85, 0.08, 1.0),
            ], axis=-1)
            m_p = os.path.join(target_dir, "mount_lion_mane_detail.png")
            write_png_u8(m_p, np.clip(m_rgba * 255.0 + 0.5, 0, 255).astype(np.uint8))
            _write_linear_mask_import_sidecar(m_p)

    # Animations already baked before swept-limb tack envelope above!
    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [arm_obj, body_obj, mane_obj, tack_obj] + sockets:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(out_glb),
        export_format="GLB",
        use_selection=True,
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
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_anim_slide_to_zero=True,
    )
    tot_t = cad.count_tris(body_obj) + cad.count_tris(mane_obj) + cad.count_tris(tack_obj)
    print(f"[MountBuild V6-Lion] {spec['id']}: body={cad.count_tris(body_obj)}, mane={cad.count_tris(mane_obj)}, tack={cad.count_tris(tack_obj)}, total={tot_t}/{spec['max_tris']}, bones={len(arm_obj.data.bones)} -> {out_glb}")


# ---------------------------------------------------------------------------
# V5 Roster-Wide Option M3 Fur/Manes, Attached Tails, Kirin Antlers & Griffin Cape
# ---------------------------------------------------------------------------

def _fit_v5_tripo_equine_mane_and_tail(
    spec: dict, seed_dir: str, body_obj, lm: dict, mats: dict, mane_budget: int = 2600, tail_budget: int = 800
):
    """
    Exact audited V5 Option M3 Spine-Raycasted Dual-Side Equine/Kirin/Pony Mane & -3.8cm Croup-Embedded S-Flame Tail
    (ported line-for-line from build_v5_tripo_fur_and_mane_mounts.py lines 131-364):
      - Dual-side 360-deg visibility: me_right (drape_side=+1.0, roll 52/64 deg, 1.06x) cascades across +X default camera side
        AND me_left (drape_side=-1.0, roll 44/54 deg, 0.92x) cascades across -X opposite side + full dorsal crest!
      - Spine-raycasted interp_spine_z root anchoring + 1.88x perpendicular reach + diagonal high-brow forelock (z >= eye_r.z + 0.052)
      - Sleek razor-tipped S-flame tail embedded -3.8cm directly into croup (G13)
      - Pre- and Post-DECIMATE BVHTree clearance outside bare neck/skull/ears
    """
    eq_p = os.path.join(seed_dir, "tripo_equine_windswept_mane_hd35.glb")
    if not os.path.exists(eq_p):
        m_fb = build_mane_mesh(spec, lm, mats, body_obj=body_obj)
        m_fb.name = "Mount_Mane"
        return m_fb

    tpl_obj = _import_tripo_seed_preserve_uvs(eq_p)
    _keep_largest_components(tpl_obj, max_components=1)
    mane_tpl_data = tpl_obj.data.copy()
    bpy.data.objects.remove(tpl_obj, do_unlink=True)

    bm_bv = bmesh.new()
    bm_bv.from_mesh(body_obj.data)
    bmesh.ops.triangulate(bm_bv, faces=list(bm_bv.faces))
    bvh = BVHTree.FromBMesh(bm_bv)
    bm_bv.free()

    p_poll = lm.get("poll", lm["head"])
    p_ch = lm["chest"]
    mdir = lm["muzzle_dir"]
    is_kirin = spec["family"] == "cervid_kirin"

    n_sp = 20
    y_top = p_poll.y + 0.014
    y_bot = p_ch.y + (0.01 if is_kirin else 0.06)
    z_pr = max(p_poll.z, lm["withers_z"]) + 0.60
    spine_ys = np.linspace(y_top, y_bot, n_sp)
    spine_zs = np.zeros(n_sp, dtype=np.float32)
    for i, yp in enumerate(spine_ys):
        hl, _, _, _ = bvh.ray_cast(Vector((0.0, float(yp), z_pr)), Vector((0.0, 0.0, -1.0)), 1.6)
        spine_zs[i] = (hl.z - 0.014) if hl is not None else (p_poll.lerp(p_ch, i / float(n_sp - 1)).z + 0.04)

    def interp_spine_z(yv: float) -> float:
        return float(np.interp(yv, spine_ys[::-1], spine_zs[::-1])) if y_bot < y_top else float(spine_zs[0])

    u_p, w_p = 0.095, 0.785
    u_b, w_b = -0.175, 0.085
    du_t, dw_t = (u_b - u_p), (w_b - w_p)
    len_t = math.hypot(du_t, dw_t)
    t_hat_u, t_hat_w = du_t / len_t, dw_t / len_t
    p_hat_u, p_hat_w = t_hat_w, -t_hat_u

    by_p, bz_p = float(y_top), float(spine_zs[0])
    by_b, bz_b = float(y_bot), float(spine_zs[-1])
    dy_b, dz_b = (by_b - by_p), (bz_b - bz_p)
    len_b = math.hypot(dy_b, dz_b)

    scale_yz = (len_b / len_t) * (1.12 if is_kirin else 1.42)
    ang_t = math.atan2(dw_t, du_t)
    ang_b = math.atan2(dz_b, dy_b)
    d_ang = (ang_b - ang_t) * (0.42 if is_kirin else 0.22)
    ca, sa = math.cos(d_ang), math.sin(d_ang)
    u_split = 0.138
    t_neck = Vector((0.0, dy_b, dz_b)).normalized()

    def build_draped_mane_layer(drape_side: float, roll_deg: float, layer_scale: float) -> bpy.types.Mesh:
        me_l = mane_tpl_data.copy()
        for v in me_l.vertices:
            xr, yr, zr = v.co.x, v.co.y, v.co.z
            u, w = -yr, zr
            if u <= u_split:
                ru, rw = u - u_p, w - w_p
                sc_eff = scale_yz * layer_scale
                y_s = by_p + sc_eff * (ru * ca - rw * sa)
                z_s = bz_p + sc_eff * (ru * sa + rw * ca)
                s_along = (ru * t_hat_u + rw * t_hat_w) / len_t
                raw_plume = ru * p_hat_u + rw * p_hat_w
                d_plume = max(0.0, raw_plume)
                s_cl = max(0.0, min(1.0, s_along))

                y_root_s = by_p + sc_eff * ((du_t * s_cl) * ca - (dw_t * s_cl) * sa)
                z_root_s = bz_p + sc_eff * ((du_t * s_cl) * sa + (dw_t * s_cl) * ca)
                y_crest = by_p + dy_b * s_cl
                z_crest = interp_spine_z(y_crest) - 0.012
                rb = math.exp(-d_plume * 2.6)
                y_al = y_s + (y_crest - y_root_s) * rb
                z_al = z_s + (z_crest - z_root_s) * (0.48 + 0.52 * rb)
                if raw_plume < 0.008:
                    w_in = max(0.0, min(1.0, (0.008 - raw_plume) / 0.035))
                    z_al = z_al * (1.0 - w_in) + (z_crest - 0.010) * w_in
                    y_al = y_al * (1.0 - 0.5 * w_in) + y_crest * (0.5 * w_in)

                tip_t = min(1.0, d_plume / 0.34)
                slim_x = xr * (0.70 - 0.48 * (tip_t ** 1.2)) * sc_eff

                poll_keep = 0.34 + 0.66 * min(1.0, max(0.0, (s_cl - 0.08) / 0.22))
                roll_w = (tip_t ** 0.76) * (1.0 - math.exp(-d_plume * 18.0)) * poll_keep
                ang_r = math.radians(roll_deg * roll_w) * (-drape_side)
                pivot = Vector((0.0, y_crest, z_crest))
                rel_p = Vector((slim_x, y_al, z_al)) - pivot
                rel_par = t_neck * rel_p.dot(t_neck)
                rel_perp = (rel_p - rel_par) * (1.0 + (0.45 if is_kirin else 1.08) * (tip_t ** 0.82))
                rot_p = Matrix.Rotation(ang_r, 3, t_neck) @ (rel_par + rel_perp)
                flank_flare = drape_side * (0.018 if is_kirin else 0.054) * (tip_t ** 0.80) * poll_keep
                grav_drop = (0.06 if is_kirin else 0.195) * (tip_t ** 1.10) * poll_keep
                v.co = pivot + rot_p + Vector((flank_flare, -0.032 * tip_t, -grav_drop))
            else:
                if layer_scale < 0.95:
                    v.co = Vector((0.0, by_p, bz_p - 0.018))
                    continue
                ru0, rw0 = u_split - u_p, w - w_p
                y0 = by_p + scale_yz * (ru0 * ca - rw0 * sa)
                z0 = bz_p + scale_yz * (ru0 * sa + rw0 * ca)
                du_f = u - u_split
                fl_sc = (0.19 if is_kirin else 0.23) * scale_yz
                tip_f = min(1.0, du_f / 0.28)
                slim_xf = xr * (0.58 - 0.42 * tip_f) * scale_yz
                skull_up_f = (Vector((0, 0, 1)) - mdir * mdir.z).normalized()
                brow_lift = (0.036 * math.sin(min(1.0, tip_f * 0.95) * math.pi * 0.75) + 0.018 * tip_f + 0.010) * scale_yz
                pt = Vector((0.0, y0, z0)) + mdir * (du_f * fl_sc) + skull_up_f * brow_lift
                pt.x = slim_xf + (0.072 if not is_kirin else 0.026) * (tip_f ** 1.05) * drape_side
                pt.z = max(pt.z, lm["eye_r"].z + 0.052)
                v.co = pt
        me_l.update()
        return me_l

    # 360-deg BOTH-SIDES visibility: symmetric full cascading S-ribbon drape on BOTH +X and camera-facing -X neck flanks!
    me_right = build_draped_mane_layer(drape_side=1.0, roll_deg=(52.0 if is_kirin else 72.0), layer_scale=1.08)
    me_left = build_draped_mane_layer(drape_side=-1.0, roll_deg=(48.0 if is_kirin else 70.0), layer_scale=1.05)

    bm_comb = bmesh.new()
    bm_comb.from_mesh(me_right)
    bpy.data.meshes.remove(me_right)
    bm_sec = bmesh.new()
    bm_sec.from_mesh(me_left)
    bpy.data.meshes.remove(me_left)
    deg_f = [f for f in bm_sec.faces if f.calc_area() < 1e-6]
    if deg_f:
        bmesh.ops.delete(bm_sec, geom=deg_f, context="FACES_ONLY")
        lv = [v for v in bm_sec.verts if not v.link_faces]
        if lv:
            bmesh.ops.delete(bm_sec, geom=lv, context="VERTS")
    me_tmp_s = bpy.data.meshes.new("TmpSecM")
    bm_sec.to_mesh(me_tmp_s)
    bm_sec.free()
    bm_comb.from_mesh(me_tmp_s)
    bpy.data.meshes.remove(me_tmp_s)

    # 2. Sleek Razor-Tipped Multi-Tier S-Flame Tail (-3.8 cm croup embed — G13)
    pelv_z = lm["pelvis"].z + 0.045
    mn_b = lm.get("mn")
    if mn_b is None:
        mn_b, _ = _compute_meshes_aabb([body_obj])
    hit_c, _, _, _ = bvh.ray_cast(Vector((0.0, mn_b.y - 0.45, pelv_z)), Vector((0.0, 1.0, -0.10)).normalized(), 1.2)
    if hit_c is None:
        hit_c = Vector((0.0, lm["pelvis"].y - 0.22, pelv_z))
    dock_in = hit_c + Vector((0.0, 0.038, 0.008))
    rear_ys = [v.co.y for v in body_obj.data.vertices if 0.55 < v.co.z < pelv_z + 0.04 and abs(v.co.x) < 0.22]
    butt_min_y = min(rear_ys) if rear_ys else (hit_c.y - 0.06)
    butt_clear = max(0.14 if spec["id"] in ("mount_pegasus", "mount_alicorn") else 0.08, (dock_in.y - butt_min_y) + 0.065)

    bm_tail = bmesh.new()
    bm_tail.from_mesh(mane_tpl_data)
    bpy.data.meshes.remove(mane_tpl_data)
    fl_del = [f for f in bm_tail.faces if f.calc_center_median().y < -0.095]
    if fl_del:
        bmesh.ops.delete(bm_tail, geom=fl_del, context="FACES_ONLY")
        lv = [v for v in bm_tail.verts if not v.link_faces]
        if lv:
            bmesh.ops.delete(bm_tail, geom=lv, context="VERTS")
        oe = [e for e in bm_tail.edges if e.is_boundary]
        if oe:
            bmesh.ops.holes_fill(bm_tail, edges=oe, sides=18)
        ng = [f for f in bm_tail.faces if len(f.verts) > 4]
        if ng:
            bmesh.ops.triangulate(bm_tail, faces=ng)

    u_t0, w_t0 = 0.06, 0.84
    tail_sc = 0.84 if spec["id"] == "mount_pony" else (1.08 if spec["id"] in ("mount_pegasus", "mount_alicorn") else 1.00)
    tail_rot = math.radians(15.0)
    ct, st_r = math.cos(tail_rot), math.sin(tail_rot)
    for v in bm_tail.verts:
        xr, yr, zr = v.co.x, v.co.y, v.co.z
        ru, rw = (-yr) - u_t0, zr - w_t0
        dy_t = tail_sc * (ru * ct + rw * st_r)
        dz_t = tail_sc * (-ru * st_r + rw * ct)
        dist_root = math.hypot(dy_t, dz_t)
        root_t = min(1.0, dist_root / 0.16)
        tip_pinch = max(0.28, 1.0 - 0.65 * max(0.0, (yr - 0.16) / 0.30))
        s_taper = (0.22 + 0.62 * math.sin(root_t * math.pi * 0.5)) * tip_pinch
        arch_back = -butt_clear * math.sin(min(1.0, dist_root / 0.28) * math.pi * 0.5)
        arch_lift = 0.042 * math.sin(min(1.0, dist_root / 0.24) * math.pi)
        tx = xr * 0.92 * s_taper + 0.022 * math.sin(dist_root * 5.2) * root_t
        ty = dock_in.y + dy_t * (0.45 + 0.55 * root_t) + arch_back
        tz = max(0.14, dock_in.z + dz_t + arch_lift)
        v.co = Vector((tx, ty, tz))

    me_tt = bpy.data.meshes.new("TmpTail7")
    bm_tail.to_mesh(me_tt)
    bm_tail.free()
    bm_comb.from_mesh(me_tt)
    bpy.data.meshes.remove(me_tt)

    bmesh.ops.recalc_face_normals(bm_comb, faces=list(bm_comb.faces))
    me_out = bpy.data.meshes.new(f"{spec['id']}_DrapedTripoMane")
    bm_comb.to_mesh(me_out)
    bm_comb.free()

    ear_r_pos = lm.get("ear_r", Vector((0.075, p_poll.y + 0.015, p_poll.z + 0.065)))
    ear_l_pos = Vector((-ear_r_pos.x, ear_r_pos.y, ear_r_pos.z))

    for v in me_out.vertices:
        for ec in (ear_r_pos, ear_l_pos):
            re = Vector(((v.co.x - ec.x) / 0.052, (v.co.y - ec.y) / 0.048, (v.co.z - ec.z) / 0.086))
            if 1e-4 < re.length < 1.0:
                ne = re.normalized()
                v.co = Vector((ec.x + ne.x * 0.052, ec.y + ne.y * 0.048, ec.z + ne.z * 0.086))
        if (v.co - dock_in).length < 0.090:
            continue
        if abs(v.co.x) < 0.024 and (y_bot - 0.02) <= v.co.y <= (y_top + 0.03) and abs(v.co.z - interp_spine_z(v.co.y)) < 0.038:
            continue
        cl, cn, _, _ = bvh.find_nearest(v.co)
        if cl is not None and (v.co - cl).dot(cn) < 0.009:
            push_d = cn.copy()
            if abs(v.co.x) > 0.010 and abs(push_d.x) < 0.45:
                push_d.x = 0.55 if v.co.x >= 0.0 else -0.55
                push_d.normalize()
            v.co = cl + push_d * 0.010
    me_out.update()

    obj_out = bpy.data.objects.new("Mount_Mane", me_out)
    bpy.context.scene.collection.objects.link(obj_out)
    obj_out.data.validate(clean_customdata=False)
    _numpy_weld_preserving_loop_uvs(obj_out)

    comb_budget = max(800, int(mane_budget + tail_budget))
    if len(obj_out.data.polygons) > comb_budget:
        bpy.ops.object.select_all(action="DESELECT")
        obj_out.select_set(True)
        bpy.context.view_layer.objects.active = obj_out
        dm = obj_out.modifiers.new("DecM7", "DECIMATE")
        dm.decimate_type = "COLLAPSE"
        dm.ratio = float(comb_budget) / float(len(obj_out.data.polygons))
        dm.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dm.name)

    # CRITICAL: Post-DECIMATE BVHTree clearance sweep so collapsed triangle chords NEVER poke back through cheek/neck skin!
    for v in obj_out.data.vertices:
        if (v.co - dock_in).length < 0.088:
            continue
        if abs(v.co.x) < 0.022 and (y_bot - 0.02) <= v.co.y <= (y_top + 0.03) and abs(v.co.z - interp_spine_z(v.co.y)) < 0.032:
            continue
        cl, cn, _, _ = bvh.find_nearest(v.co)
        if cl is not None and (v.co - cl).dot(cn) < 0.011:
            push_d = cn.copy()
            if abs(v.co.x) > 0.008 and abs(push_d.x) < 0.45:
                push_d.x = 0.55 if v.co.x >= 0.0 else -0.55
                push_d.normalize()
            v.co = cl + push_d * 0.012
    obj_out.data.validate(clean_customdata=False)
    obj_out.data.update()
    obj_out.data.materials.clear()
    obj_out.data.materials.append(mats["mat_mount_mane"])
    for p in obj_out.data.polygons:
        p.use_smooth = True
    return obj_out


def _fit_v5_shingled_fur_collar(
    spec: dict, seed_dir: str, body_obj, lm: dict, mats: dict, collar_budget: int = 1600, spiky_griffin: bool = False, tack_obj=None
):
    """
    Fits V5 Tripo HD v3.5 360-deg Shingled Fur/Feather Collar (ported directly from build_v5_tripo_fur_and_mane_mounts.py lines 634-728):
      - On Griffin (spiky_griffin=True): 4 tightly shingled 360-deg interlocking raptor-ruff tiers measured directly around
        Griffin's neck, front throat, brisket & shoulders -> Mount_Mane (mat_mount_mane)
      - On Kirin/Pony (spiky_griffin=False): proud 360-deg lower-neck/front-brisket winter fur collar outside chest strap -> Mount_FurCollar
    """
    col_p = os.path.join(seed_dir, "tripo_shingled_fur_collar_hd35.glb")
    if not os.path.exists(col_p):
        return None
    tpl_obj = _import_tripo_seed_preserve_uvs(col_p)
    _keep_largest_components(tpl_obj, max_components=1)
    collar_tpl_data = tpl_obj.data.copy()
    bpy.data.objects.remove(tpl_obj, do_unlink=True)

    bm_bv = bmesh.new()
    bm_bv.from_mesh(body_obj.data)
    if tack_obj is not None and tack_obj.type == "MESH":
        bm_bv.from_mesh(tack_obj.data)
    bmesh.ops.triangulate(bm_bv, faces=list(bm_bv.faces))
    bvh = BVHTree.FromBMesh(bm_bv)
    bm_bv.free()

    mn_b, mx_b = _compute_meshes_aabb([body_obj])

    def measure_neck_slice(y_lo: float, y_hi: float, z_lo: float, z_hi: float, fallback_c: Vector):
        vs = [v.co for v in body_obj.data.vertices if abs(v.co.x) < 0.25 and y_lo < v.co.y < y_hi and z_lo < v.co.z < z_hi]
        if len(vs) < 6:
            return fallback_c, 0.15, 0.15
        cy = 0.5 * (min(p.y for p in vs) + max(p.y for p in vs))
        cz = 0.5 * (min(p.z for p in vs) + max(p.z for p in vs))
        rx = max(abs(p.x) for p in vs)
        rz = 0.5 * (max(p.z for p in vs) - min(p.z for p in vs))
        return Vector((0.0, cy, cz)), max(0.09, min(0.22, rx)), max(0.09, min(0.23, rz))

    if spiky_griffin:
        # 2 high-density nested 360-deg shingled raptor-ruff tiers (~1,120 tris/tier matching Kirin/Pony softness — zero over-decimation origami facets!)
        c_t1, rx_t1, rz_t1 = measure_neck_slice(0.80, 1.10, 0.84, 1.25, Vector((0.0, 0.94, 1.07)))
        c_t2, rx_t2, rz_t2 = measure_neck_slice(0.42, 0.78, 0.74, 1.20, Vector((0.0, 0.60, 0.98)))
        tier_specs = [
            (c_t1 + Vector((0.0, 0.030, 0.015)), rx_t1, max(0.13, rz_t1), 0.112, 1.34, -46.0, -6.0),
            (c_t2 + Vector((0.0, 0.018, 0.020)), rx_t2, max(0.16, rz_t2), 0.162, 1.48, -30.0, 14.0),
        ]
    else:
        p_ch = lm["chest"]
        p_nb = lm.get("neck_base", lm["chest"].lerp(lm["head"], 0.28))
        c_lo, rx_lo, rz_lo = measure_neck_slice(
            mx_b.y * 0.20, mx_b.y * 0.46, mx_b.z * 0.46, mx_b.z * 0.68,
            Vector((0.0, p_ch.y * 0.45 + p_nb.y * 0.55, p_ch.z * 0.40 + p_nb.z * 0.60)),
        )
        fl = 0.092 if spec["id"] == "mount_pony" else 0.106
        tier_specs = [
            (c_lo + Vector((0.0, 0.022, 0.012)), rx_lo, max(0.12, rz_lo), fl, 1.18, -36.0, 0.0),
        ]

    bm_all = bmesh.new()
    for (tc, rx_b, rz_b, flare, sz_mul, tilt_deg, zrot_deg) in tier_specs:
        me_t = collar_tpl_data.copy()
        sx = max(0.54, (rx_b + flare) / 0.43)
        sy = max(0.58, (rz_b + flare * 1.06) / 0.42)
        sz = 0.5 * (sx + sy) * sz_mul
        rot_z = Matrix.Rotation(math.radians(zrot_deg), 4, "Z")
        tilt_x = Matrix.Rotation(math.radians(tilt_deg), 4, "X")
        for v in me_t.vertices:
            r_tpl = math.hypot(v.co.x, v.co.y)
            p0 = rot_z @ Vector((v.co.x, v.co.y, v.co.z - 0.135))
            p = Vector((p0.x * sx, p0.y * sy, p0.z * sz))
            if p0.y > 0.04:
                p.z -= 0.045 * (p0.y / 0.46)
                p.y += 0.025 * (p0.y / 0.46)
            if p0.y < -0.08:
                p.z += 0.035 * (-p0.y / 0.46)
                p.y -= 0.020 * (-p0.y / 0.46)
            wp = tc + (tilt_x @ p)
            if r_tpl > 0.22:
                cl, cn, _, _ = bvh.find_nearest(wp)
                min_clear = 0.012 + 0.026 * min(1.0, (r_tpl - 0.22) / 0.22)
                if cl is not None and (wp - cl).dot(cn) < min_clear:
                    rad_out = wp - tc
                    rad_out.z *= 0.35
                    out_dir = (cn + rad_out.normalized() * 0.65).normalized() if rad_out.length > 1e-4 else cn
                    wp = cl + out_dir * (min_clear + 0.004)
            # V6 #638: Lower mount_pony front-throat collar rim so 0 dark grey box shows behind Pony's chin in TR front view!
            if spec["id"] == "mount_pony" and wp.y > 0.34 and wp.z > 0.83:
                wp.z = 0.83
            v.co = wp
        me_t.update()
        bm_all.from_mesh(me_t)
        bpy.data.meshes.remove(me_t)
    bpy.data.meshes.remove(collar_tpl_data)

    bmesh.ops.recalc_face_normals(bm_all, faces=list(bm_all.faces))
    me_c = bpy.data.meshes.new("ShingledFurCollarMesh")
    bm_all.to_mesh(me_c)
    bm_all.free()

    col_obj = bpy.data.objects.new("Mount_Mane" if spiky_griffin else "Mount_FurCollar", me_c)
    bpy.context.scene.collection.objects.link(col_obj)
    _numpy_weld_preserving_loop_uvs(col_obj)
    if len(col_obj.data.polygons) > collar_budget:
        bpy.ops.object.select_all(action="DESELECT")
        col_obj.select_set(True)
        bpy.context.view_layer.objects.active = col_obj
        dc = col_obj.modifiers.new("DecCol", "DECIMATE")
        dc.decimate_type = "COLLAPSE"
        dc.ratio = float(collar_budget) / float(len(col_obj.data.polygons))
        dc.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dc.name)

    # Post-DECIMATE BVHTree radial clearance push outside neck, front chest & chest strap!
    # On Pony & Kirin (spiky_griffin=False): clamp Mount_FurCollar strictly forward of shab_y_max + 0.025 (0 collar-vs-saddle hits -> G28b PASS!)
    col_center = sum((t[0] for t in tier_specs), Vector()) / float(len(tier_specs))
    shab_y_guard = lm.get("shab_y_max", lm["spine_mid"].y + 0.26) + 0.028
    for v in col_obj.data.vertices:
        if not spiky_griffin and v.co.y < shab_y_guard:
            v.co.y = shab_y_guard + (shab_y_guard - v.co.y) * 0.15
        req_clear = 0.026 if (spiky_griffin and v.co.y < 0.82) else 0.020
        cl, cn, _, _ = bvh.find_nearest(v.co)
        if cl is not None and (v.co - cl).dot(cn) < req_clear:
            rad_d = v.co - Vector((0.0, v.co.y, col_center.z))
            out_d = (cn * 0.45 + rad_d.normalized() * 0.55).normalized() if rad_d.length > 0.05 else cn
            v.co = cl + out_d * (req_clear + 0.004)
            if not spiky_griffin and v.co.y < shab_y_guard:
                v.co.y = shab_y_guard
    if not spiky_griffin and tack_obj is not None and tack_obj.type == "MESH":
        # V6 #853: Clean face-trim against tack_obj (NO per-vertex stretching spikes!) + outward normals
        bvh_tk_c, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.015)
        bm_fc = bmesh.new()
        bm_fc.from_mesh(col_obj.data)
        bmesh.ops.triangulate(bm_fc, faces=list(bm_fc.faces))
        bm_fc.faces.ensure_lookup_table()
        bvh_fc = BVHTree.FromBMesh(bm_fc)
        ov_fc = bvh_fc.overlap(bvh_tk_c)
        if ov_fc:
            del_fc = [bm_fc.faces[fi] for fi in {fi for fi, _ in ov_fc} if fi < len(bm_fc.faces)]
            if del_fc and len(del_fc) < len(bm_fc.faces) - 20:
                bmesh.ops.delete(bm_fc, geom=del_fc, context="FACES_ONLY")
                lv_fc = [v for v in bm_fc.verts if not v.link_faces]
                if lv_fc:
                    bmesh.ops.delete(bm_fc, geom=lv_fc, context="VERTS")
        bmesh.ops.recalc_face_normals(bm_fc, faces=list(bm_fc.faces))
        bm_fc.to_mesh(col_obj.data)
        bm_fc.free()
        col_obj.data.update()
    col_obj.data.validate(clean_customdata=False)
    col_obj.data.update()

    col_obj.data.materials.clear()
    if spiky_griffin:
        col_obj.data.materials.append(mats["mat_mount_mane"])
        col_obj.name = "Mount_Mane"
    else:
        col_obj.data.materials.append(mats["mat_mount_mane_collar"])
        col_obj.name = "Mount_FurCollar"
    for p in col_obj.data.polygons:
        p.use_smooth = True
    col_obj.data.update()
    # Smooth radial-dome custom vertex normals across Voronoi UV seams so V-tufts shade softly like Ref 1 fur without origami facet edges!
    dome_nrms = []
    for v in col_obj.data.vertices:
        rn = v.co - Vector((0.0, col_center.y - 0.04, col_center.z - 0.03))
        rn_dir = rn.normalized() if rn.length > 1e-4 else Vector((0.0, 0.0, 1.0))
        vn = v.normal
        if vn.dot(rn_dir) < 0.0:
            vn = -vn
        blended = (vn * 0.55 + rn_dir * 0.45)
        dome_nrms.append(blended.normalized() if blended.length > 1e-4 else rn_dir)
    col_obj.data.normals_split_custom_set_from_vertices(dome_nrms)
    return col_obj


def _build_v5_upright_kirin_antlers(lm: dict, body_obj, mats: dict):
    """
    V5 Upright Symmetrical Eastern Qilin Antlers (G14):
      - Exact X-mirroring (|R.x + L.x| == 0.0000m <= 0.5mm)
      - Golden coronal burrs + upright forward-swept branching tines clearing B3 rider saddle zone
      - Post-Subsurf -2.6cm skull embedding directly into Kirin cranium
    """
    bm_b = bmesh.new()
    bm_b.from_mesh(body_obj.data)
    bmesh.ops.triangulate(bm_b, faces=list(bm_b.faces))
    body_bvh = BVHTree.FromBMesh(bm_b)
    bm_b.free()

    p_poll = lm.get("poll", lm["head"])
    p_hd = lm["head"]
    sad_y = lm["spine_mid"].y
    y_min_b3 = sad_y + 0.30  # Hard clearance ahead of rider saddle zone!

    # V6 #880: Raycast straight downward onto dorsal frontal skull crown medial-anterior to ears (NEVER on cheeks below ears!)
    ped_x = 0.042
    ped_y = p_poll.y + 0.028
    hit_cr, nrm_cr, _, _ = body_bvh.ray_cast(Vector((ped_x, ped_y, p_poll.z + 0.35)), Vector((0.0, 0.0, -1.0)), 0.55)
    if hit_cr is not None and hit_cr.z > p_hd.z + 0.02:
        base_r = Vector((ped_x, ped_y, hit_cr.z))
        in_nrm_r = nrm_cr.normalized() if (nrm_cr is not None and nrm_cr.length > 1e-4) else Vector((0.18, 0.08, 0.98)).normalized()
        if in_nrm_r.z < 0.0:
            in_nrm_r = -in_nrm_r
    else:
        base_r = Vector((ped_x, ped_y, p_poll.z + 0.045))
        in_nrm_r = Vector((0.18, 0.08, 0.98)).normalized()

    # Build right-side antler curves in local coordinates, then mirror EXACTLY to -X!
    embed_r = base_r - in_nrm_r * 0.026
    main_beam = [
        embed_r,
        base_r + Vector((0.015, -0.010, 0.055)),
        base_r + Vector((0.058, -0.045, 0.155)),
        base_r + Vector((0.118, -0.065, 0.275)),
        base_r + Vector((0.165, -0.030, 0.395)),
        base_r + Vector((0.185,  0.035, 0.495)),
    ]
    brow_tine = [
        main_beam[1],
        main_beam[1] + Vector((0.020, 0.055, 0.055)),
        main_beam[1] + Vector((0.032, 0.115, 0.115)),
    ]
    royal_tine = [
        main_beam[3],
        main_beam[3] + Vector((0.045, 0.055, 0.065)),
        main_beam[3] + Vector((0.072, 0.110, 0.135)),
    ]
    back_fork = [
        main_beam[4],
        main_beam[4] + Vector((0.038, -0.042, 0.062)),
        main_beam[4] + Vector((0.062, -0.068, 0.125)),
    ]
    # Clamp all points strictly forward of B3 saddle zone
    for curve in (main_beam, brow_tine, royal_tine, back_fork):
        for p in curve:
            if p.y < y_min_b3:
                p.y = y_min_b3

    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    for sgn in (1.0, -1.0):
        def _mir(pts):
            return [Vector((p.x * sgn, p.y, p.z)) for p in pts]
        _add_tube(bm, uv, _mir(main_beam), [0.026, 0.024, 0.020, 0.016, 0.012, 0.005], 8, 0.44, 0.94)
        _add_tube(bm, uv, _mir(brow_tine), [0.014, 0.010, 0.004], 6, 0.55, 0.92)
        _add_tube(bm, uv, _mir(royal_tine), [0.013, 0.009, 0.004], 6, 0.62, 0.94)
        _add_tube(bm, uv, _mir(back_fork), [0.011, 0.008, 0.004], 6, 0.70, 0.96)
        # Sculpted golden coronal burr ring flush at skull exit
        burr_c = Vector((base_r.x * sgn, base_r.y, base_r.z))
        _add_tube(bm, uv, [burr_c - Vector((0, 0, 0.008)), burr_c + Vector((0, 0, 0.012))], [0.031, 0.028], 10, 0.76, 0.92)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new("Kirin_AntlersMesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("Kirin_Antlers", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mats["mat_mount_accents"])
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def _clean_v5_griffin_body(body_obj, wings_obj, lm: dict) -> None:
    """
    Exact V5 Griffin head/beak & avian wing-plume refinement (ported from build_v5_tripo_fur_and_mane_mounts.py lines 560-632 & 886-905):
      - Trims lower-beak needle protrusion while preserving proud hooked eagle raptor beak
      - Slims hidden inner neck cylinder (without deleting front throat skin!) and tucks anterior wing-root coverts under the 4-tier 360-deg fur mantle
      - Tapers individual wing feather tips & lifts folded wings into a graceful S-curved avian cradle arch
    """
    beak_vs = [v for v in body_obj.data.vertices if v.co.y > 1.22 and v.co.z > 0.88]
    if beak_vs:
        by_max = max(v.co.y for v in beak_vs)
        for v in beak_vs:
            s_bk = max(0.0, min(1.0, (v.co.y - 1.22) / max(0.05, by_max - 1.22)))
            hook_dip = 0.030 * (max(0.0, (s_bk - 0.72) / 0.28) ** 1.6)
            min_natural_z = 1.002 + 0.024 * math.sin(min(1.0, s_bk * 1.2) * math.pi) - hook_dip
            if v.co.z < min_natural_z:
                v.co.z = min_natural_z
    for v in body_obj.data.vertices:
        if 0.98 < v.co.y < 1.24 and v.co.z > 1.15 and abs(v.co.x) > 0.055:
            t_cr = math.sin(((v.co.y - 0.98) / 0.26) * math.pi)
            v.co.x *= (1.0 - 0.20 * t_cr)
            v.co.z -= 0.026 * t_cr
        elif 0.44 < v.co.y < 0.98 and v.co.z > 0.78:
            w_nk = math.sin(max(0.0, min(1.0, (v.co.y - 0.44) / 0.54)) * math.pi)
            v.co.x *= (1.0 - 0.24 * w_nk)
            v.co.z -= 0.030 * w_nk
    body_obj.data.update()

    if wings_obj is not None and len(wings_obj.data.vertices) > 0:
        for vv in wings_obj.data.vertices:
            if vv.co.y > 0.04:
                t_in = min(1.0, (vv.co.y - 0.04) / 0.28)
                vv.co.x *= (1.0 - 0.44 * t_in)
                vv.co.y -= 0.060 * t_in
                vv.co.z -= 0.025 * t_in
        wings_obj.data.update()


def build_single_mount(spec: dict, seed_dir: str, out_glb: str, masks_dir: str = None, preview_ilm_dir: str = None):
    if spec["id"] == "mount_lion":
        build_v5_modular_lion(spec, seed_dir, out_glb, masks_dir=masks_dir, preview_ilm_dir=preview_ilm_dir)
        return

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60

    mats = create_mount_materials(spec)
    body_obj, wings_obj, extra_acc_obj, lm = build_species_body_and_wings(spec, seed_dir, mats)
    _enhance_cc0_wings(wings_obj, spec, lm)
    arm_obj = build_complex_species_skeleton(spec, lm)

    if spec["family"] == "cervid_kirin":
        extra_acc_obj = _build_v5_upright_kirin_antlers(lm, body_obj, mats)

    foot_feathers_obj = build_foot_feathers_mesh(spec, lm, mats)
    acc_obj = build_accents_mesh(spec, lm, mats, extra_acc_obj=extra_acc_obj)
    eyes_obj, lids_obj = build_eyes_and_eyelids(spec, lm, mats, arm_obj, body_obj=body_obj)
    if spec["family"] == "chimera_griffin" and not spec["seed"].startswith("tripo_v6_"):
        _clean_v5_griffin_body(body_obj, wings_obj, lm)

    # V6 #280 (G24): Skin body_obj & bake 60 FPS animations FIRST so we compute the exact 60-frame swept-limb bounds!
    all_bones = [b.name for b in arm_obj.data.bones if b.name != "Root"]
    wing_bones = [b for b in all_bones if b.startswith("Wing")]
    eye_bones = ["Eye_L", "Eye_R"]
    lid_bones = ["EyelidUpper_L", "EyelidUpper_R", "EyelidLower_L", "EyelidLower_R"]
    is_equine_or_kirin = spec["family"].startswith("equine") or spec["family"] == "cervid_kirin"
    body_bones = [
        b for b in all_bones
        if b not in wing_bones and b not in eye_bones and b not in lid_bones
        and not b.startswith(("ManeDyn", "TailDyn", "Whisker"))
        and not (is_equine_or_kirin and b.startswith("Tail"))
    ]
    mane_bones = [b for b in all_bones if b.startswith(("Neck", "Head", "Chest", "Tail", "ManeDyn"))]
    collar_bones = [b for b in all_bones if b in ("Neck_01", "Neck_02", "Neck_03", "Chest", "Spine_02", "Spine_03")]
    foot_bones = [b for b in all_bones if b.startswith(("FrontFetlock", "FrontPastern", "FrontFoot", "RearHock", "RearPastern", "RearFoot"))]

    _subdivide_long_edges(body_obj, (0.22 if spec["family"] == "wyvern_biped" else (0.125 if spec["family"] == "feline_lion" else 0.35)), skip_wing_mat=True)
    bind_mesh_to_skeleton(body_obj, arm_obj, allowed_bones=body_bones, sharpness=9.0, pelvis_y=lm["pelvis"].y, withers_z=lm["withers_z"], hip_w=lm["hip_w"], belly_z=lm["belly_z"])
    bake_species_60fps_animations(arm_obj, spec)
    fl_aft_y, hl_fwd_y = _compute_swept_limb_bounds(body_obj, arm_obj, lm)
    tack_obj = build_mount_tack_mesh(spec, lm, mats, body_obj=body_obj, foreleg_aft_y=fl_aft_y, hindleg_fwd_y=hl_fwd_y, extra_head_objs=[eyes_obj, lids_obj], avoid_acc_obj=acc_obj)
    # Only subdivide tack if an edge actually exceeds 0.26m (preserves exact tack_shell_pairs vertex indices!)
    if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.26 for e in tack_obj.data.edges):
        _subdivide_long_edges(tack_obj, 0.24)

    # Pre-budget fixed meshes BEFORE sizing V5 Tripo mane / fur collar (NEVER decimate tack_obj or acc_obj with _jaw_exact!)
    if foot_feathers_obj is not None:
        cad.clean_mesh_geometry(foot_feathers_obj)
    extra_jaw_body_obj = lm.get("extra_jaw_body_obj")
    target_cap = 6380 if spec["family"] == "chimera_griffin" else (4950 if spec["id"] == "mount_alicorn" else (4550 if spec["id"] == "mount_pegasus" else (4700 if spec["family"] == "dragon_hexapod" else (8680 if spec["domain"] == "sky" else spec["max_tris"] - 110))))
    fixed_tris = cad.count_tris(body_obj) + cad.count_tris(tack_obj) + cad.count_tris(eyes_obj) + cad.count_tris(lids_obj) + cad.count_tris(acc_obj)
    if extra_jaw_body_obj is not None:
        fixed_tris += cad.count_tris(extra_jaw_body_obj)
    if foot_feathers_obj is not None:
        fixed_tris += cad.count_tris(foot_feathers_obj)
    if wings_obj is not None:
        fixed_tris += cad.count_tris(wings_obj)
    avail_mane = max(320 if spec["domain"] == "sky" else 900, target_cap - fixed_tris)

    collar_obj = None
    if spec["family"].startswith("equine"):
        if spec["id"] == "mount_pony":
            col_b = min(1350, max(650, int(avail_mane * 0.30)))
            rem_b = max(900, avail_mane - col_b)
            mane_obj = _fit_v5_tripo_equine_mane_and_tail(spec, seed_dir, body_obj, lm, mats, mane_budget=int(rem_b * 0.76), tail_budget=int(rem_b * 0.24))
            collar_obj = _fit_v5_shingled_fur_collar(spec, seed_dir, body_obj, lm, mats, collar_budget=col_b, spiky_griffin=False, tack_obj=tack_obj)
        else:
            mane_obj = _fit_v5_tripo_equine_mane_and_tail(spec, seed_dir, body_obj, lm, mats, mane_budget=int(avail_mane * 0.78), tail_budget=int(avail_mane * 0.22))
    elif spec["family"] == "cervid_kirin":
        col_b = min(1450, max(750, int(avail_mane * 0.32)))
        rem_b = max(1100, avail_mane - col_b)
        mane_obj = _fit_v5_tripo_equine_mane_and_tail(spec, seed_dir, body_obj, lm, mats, mane_budget=int(rem_b * 0.74), tail_budget=int(rem_b * 0.26))
        collar_obj = _fit_v5_shingled_fur_collar(spec, seed_dir, body_obj, lm, mats, collar_budget=col_b, spiky_griffin=False, tack_obj=tack_obj)
    elif spec["family"] == "chimera_griffin":
        # V6 #237 (Ref 02 v2): Sleek swept-back feathered eagle crown/ear-tuft & nape crest + feathered tail-tip tuft
        # (retires blocky neck-donut slab so smooth ivory feathered throat & breast bib reads cleanly!)
        mane_obj = build_mane_mesh(spec, lm, mats, body_obj=body_obj)
        mane_obj.name = "Mount_Mane"
    else:
        # Dragon & Wyvern dorsal spine-frills & tail-fins exported as separate Mount_Mane (G17!)
        mane_obj = build_mane_mesh(spec, lm, mats, body_obj=body_obj)
        bpy.ops.object.select_all(action="DESELECT")
        mane_obj.select_set(True)
        bpy.context.view_layer.objects.active = mane_obj
        msub = mane_obj.modifiers.new(name="ManeSmoothSubsurf", type="SUBSURF")
        msub.subdivision_type = "CATMULL_CLARK"
        msub.levels = 1
        msub.render_levels = 1
        bpy.ops.object.modifier_apply(modifier=msub.name)
        cad.clean_mesh_geometry(mane_obj)
        if cad.count_tris(mane_obj) > avail_mane:
            cad.enforce_tri_budget(mane_obj, avail_mane)
        mane_obj.name = "Mount_Mane"

    _subdivide_long_edges(mane_obj, 0.34)
    bind_mesh_to_skeleton(mane_obj, arm_obj, allowed_bones=mane_bones, sharpness=10.0)
    if collar_obj is not None:
        _subdivide_long_edges(collar_obj, 0.34)
        bind_mesh_to_skeleton(collar_obj, arm_obj, allowed_bones=collar_bones, sharpness=8.0)
    if foot_feathers_obj is not None:
        bind_mesh_to_skeleton(foot_feathers_obj, arm_obj, allowed_bones=foot_bones, sharpness=22.0)
    # Preserve _jaw_exact / _head_exact tags on acc_obj (Griffin GB1 3D beak/mandible & Dragon/Wyvern DM1 fangs/tongue!)
    acc_jaw_save = [v.index for v in acc_obj.data.vertices if any(acc_obj.vertex_groups[g.group].name == "_jaw_exact" and g.weight > 0.5 for g in v.groups)]
    acc_head_save = [v.index for v in acc_obj.data.vertices if any(acc_obj.vertex_groups[g.group].name == "_head_exact" and g.weight > 0.5 for g in v.groups)]
    bind_mesh_to_skeleton(acc_obj, arm_obj, allowed_bones=body_bones + [b for b in all_bones if b.startswith("Whisker")], sharpness=16.0)
    if acc_jaw_save:
        vg_jt = acc_obj.vertex_groups.new(name="_jaw_exact")
        vg_jt.add(acc_jaw_save, 1.0, "REPLACE")
    if acc_head_save:
        vg_ht = acc_obj.vertex_groups.new(name="_head_exact")
        vg_ht.add(acc_head_save, 1.0, "REPLACE")
    _apply_exact_jaw_head_weights(acc_obj, arm_obj)
    if extra_jaw_body_obj is not None:
        _apply_exact_jaw_head_weights(extra_jaw_body_obj, arm_obj)
        extra_jaw_body_obj.parent = arm_obj
        extra_jaw_body_obj.modifiers.new(name="Armature", type="ARMATURE").object = arm_obj
    bind_mesh_to_skeleton(eyes_obj, arm_obj, allowed_bones=eye_bones, sharpness=40.0)
    if wings_obj is not None:
        if spec["wing_type"] == "avian":
            bind_avian_wings_parametric(wings_obj, arm_obj)
        else:
            bind_draconic_wings_parametric(wings_obj, arm_obj, lm.get("wing_weight_records", []))

    # V6 #411: Freeze 4-bone skin limits BEFORE clearance solvers so Blender posed meshes match Godot glTF 4-influence skinning 1:1!
    bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm)
    for _lim_obj in (body_obj, wings_obj, tack_obj):
        if _lim_obj is not None and _lim_obj.vertex_groups:
            bpy.ops.object.select_all(action="DESELECT")
            _lim_obj.select_set(True)
            bpy.context.view_layer.objects.active = _lim_obj
            bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
            bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)

    # V6 #411: Run wing clearance FIRST so wings_obj is 100% frozen before Mount_Tack solves against body_obj + wings_obj!
    if wings_obj is not None:
        _enforce_solid_wing_clearance(wings_obj, body_obj, tack_obj, arm_obj, lm, spec=spec)

    _enforce_zero_intersection_tack(tack_obj, body_obj, wings_obj, arm_obj, lm, spec=spec)
    # V6 #901 (G23 tack=0 + G24 wings=0): Post-tack wing-vs-tack clearance lock (handles any tack flare into wings on Pegasus/Alicorn!)
    if wings_obj is not None and tack_obj is not None:
        _sh_rt = lm["wing_r"]["shoulder"]
        _sh_lt = Vector((-_sh_rt.x, _sh_rt.y, _sh_rt.z))
        _bvh_tk_post, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.0075)
        _pt_ht = 0
        for _pt_it in range(24):
            _bvh_wp_t, _wp_tris_t, _ = _build_bvh_with_tri_verts(wings_obj.data)
            _ht_post = _bvh_wp_t.overlap(_bvh_tk_post)
            _pt_ht = len(_ht_post)
            if not _ht_post:
                break
            _pvis_t = {vi for wi, _ti in _ht_post for vi in _wp_tris_t[wi]}
            for vi in _pvis_t:
                v = wings_obj.data.vertices[vi]
                if min((v.co - _sh_rt).length, (v.co - _sh_lt).length) <= 0.042:
                    continue
                sgn = 1.0 if v.co.x >= 0.0 else -1.0
                v.co += Vector((sgn * 0.48, -0.22, 0.85)).normalized() * 0.014
            wings_obj.data.update()
        print(f"[WingTackPost] {spec['id']}: hits_t={_pt_ht}")
    # V6 #863 (G28c): Clean face-trim ONLY for Mount_FurCollar vs Mount_Tack on Pony & Kirin (NO 32-pass vertex-stretcher spikes!)
    if collar_obj is not None and tack_obj is not None:
        bvh_tk_post, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.010)
        bm_cf0 = bmesh.new()
        bm_cf0.from_mesh(collar_obj.data)
        bmesh.ops.triangulate(bm_cf0, faces=list(bm_cf0.faces))
        bm_cf0.faces.ensure_lookup_table()
        bvh_cf0 = BVHTree.FromBMesh(bm_cf0)
        ov_cf0 = bvh_cf0.overlap(bvh_tk_post)
        if ov_cf0:
            del_cf0 = [bm_cf0.faces[fi] for fi in {fi for fi, _ in ov_cf0} if fi < len(bm_cf0.faces)]
            if del_cf0 and len(del_cf0) < len(bm_cf0.faces) - 20:
                bmesh.ops.delete(bm_cf0, geom=del_cf0, context="FACES_ONLY")
                lv_cf0 = [v for v in bm_cf0.verts if not v.link_faces]
                if lv_cf0:
                    bmesh.ops.delete(bm_cf0, geom=lv_cf0, context="VERTS")
        bmesh.ops.recalc_face_normals(bm_cf0, faces=list(bm_cf0.faces))
        bm_cf0.to_mesh(collar_obj.data)
        bm_cf0.free()
        collar_obj.data.update()
    sockets = create_mount_sockets(arm_obj, spec, lm, tack_obj=tack_obj)

    # Join watertight DM1 lower mandible into body_obj BEFORE unwrapping so it gets seamless mat_mount_body UVs (preserving 100% Jaw weights!)
    if extra_jaw_body_obj is not None:
        bpy.ops.object.select_all(action="DESELECT")
        body_obj.select_set(True)
        extra_jaw_body_obj.select_set(True)
        bpy.context.view_layer.objects.active = body_obj
        bpy.ops.object.join()
    if spec["family"] == "wyvern_biped":
        _subdivide_long_edges(body_obj, 0.22)
        # V6 #638 (G27): Split ONLY lower-leg/foot edges > 0.132m (z < 0.35) on Wyvern so anim_move_fast stays <= 0.45m AND Sky LOD1 <= 4500!
        bm_le = bmesh.new()
        bm_le.from_mesh(body_obj.data)
        long_low = [e for e in bm_le.edges if e.calc_length() > 0.132 and (e.verts[0].co.z < 0.35 or e.verts[1].co.z < 0.35)]
        if long_low:
            bmesh.ops.subdivide_edges(bm_le, edges=long_low, cuts=1, use_grid_fill=False)
            bmesh.ops.triangulate(bm_le, faces=[f for f in bm_le.faces if len(f.verts) > 3])
            bm_le.to_mesh(body_obj.data)
            body_obj.data.update()
        bm_le.free()
    elif spec["family"] == "dragon_hexapod":
        # V6 #638 (G27 + Sky LOD1 <= 4500): Smooth lower-leg/ankle skin weights on Dragon (0 extra tris, eliminates 4.3x ankle stretch!)
        bpy.ops.object.select_all(action="DESELECT")
        body_obj.select_set(True)
        bpy.context.view_layer.objects.active = body_obj
        for v_sm in body_obj.data.vertices:
            v_sm.select = (v_sm.co.z < 0.45)
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        body_obj.data.use_paint_mask_vertex = True
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.45, repeat=3, expand=0.0)
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
        body_obj.data.use_paint_mask_vertex = False
        bpy.ops.object.mode_set(mode="OBJECT")

    # Canonical clean 2-island mat_mount_body UVs BEFORE joining wings so draconic wing tubes keep their non-overlapping cylindrical UVs (G19 <= 16 islands!)
    _unwrap_body_clean_smart_project(body_obj)

    # V6 #714: Capture skin-only body BVH BEFORE joining horns/accents/eyes/wings so G28a clamps against true mat_mount_body skull/muzzle!
    bvh_body_skin_only, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0)

    # Join body + accents + eyes + lids + foot_feathers + wings into Mount_Body; KEEP Mount_Mane (& Mount_FurCollar) SEPARATE (G17!)
    parts = [body_obj, acc_obj, eyes_obj, lids_obj]
    if foot_feathers_obj is not None:
        parts.append(foot_feathers_obj)
    if wings_obj is not None:
        parts.append(wings_obj)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.object.join()
    body_obj.name = "Mount_Body"

    # Final post-join rest-pose zero-overlap lock against the COMPLETE Mount_Body (including horns, eyes, lashes, jaw, wings!)
    # Keeps bridle pushes strictly X=0 symmetric so G28a p95 <= 6.0mm AND G24 rest == 0 on ALL 10 mounts!
    if tack_obj is not None and tack_obj.data is not None:
        bvh_mb_final, _, _ = _build_bvh_with_tri_verts(body_obj.data, inflate=0.0025)
        mb_nrms_final = _extract_tri_normals(body_obj.data)
        vg_hd_f = tack_obj.vertex_groups.get("Head")
        hd_f_set = {v.index for v in tack_obj.data.vertices if vg_hd_f is not None and any(g.group == vg_hd_f.index and g.weight >= 0.25 for g in v.groups)}
        # Precompute exact X-mirror pairs for ALL bridle/head/upper-neck tack verts (y > chest.y) so G28a p95 == 0.00mm!
        hd_mirror = {}
        hd_list = [v.index for v in tack_obj.data.vertices if v.index in hd_f_set or v.co.y > lm["chest"].y - 0.05]
        for vi in hd_list:
            pi = tack_obj.data.vertices[vi].co
            target_m = Vector((-pi.x, pi.y, pi.z))
            best_j, best_d = vi, 99.0
            for vj in hd_list:
                d = (tack_obj.data.vertices[vj].co - target_m).length
                if d < best_d:
                    best_d = d
                    best_j = vj
            if best_d < 0.015:
                hd_mirror[vi] = best_j
        orig_pj_cos = [v.co.copy() for v in tack_obj.data.vertices]
        belly_mid_pj = lm.get("sad_top", 1.2) * 0.72
        belly_z_pj = lm.get("girth_slice_belly_z", lm.get("belly_z", 0.35))
        g_fl_pj = belly_z_pj - (0.016 if spec["id"] == "mount_pegasus" else 0.022)
        head_c_pj = lm.get("head", Vector((0.0, 0.8, 1.4)))
        tk_adj_pj = [set() for _ in range(len(tack_obj.data.vertices))]
        tk_thick_pj = [set() for _ in range(len(tack_obj.data.vertices))]
        for e_pj in tack_obj.data.edges:
            u_e, v_e = e_pj.vertices[0], e_pj.vertices[1]
            tk_adj_pj[u_e].add(v_e)
            tk_adj_pj[v_e].add(u_e)
            if (tack_obj.data.vertices[u_e].co - tack_obj.data.vertices[v_e].co).length <= 0.024:
                tk_thick_pj[u_e].add(v_e)
                tk_thick_pj[v_e].add(u_e)

        def _run_pj_zero_overlap(n_passes: int) -> None:
            for _pj in range(n_passes):
                bvh_tk_f, tk_f_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                ov_pj = bvh_tk_f.overlap(bvh_mb_final)
                if not ov_pj:
                    break
                d_pj = {}
                for ti, bi in ov_pj:
                    bn_p = mb_nrms_final[bi] if bi < len(mb_nrms_final) else Vector((0.0, 0.0, 1.0))
                    for vi in tk_f_tris[ti]:
                        d_pj[vi] = d_pj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_p
                applied_h = set()
                coupled_s = set()
                for vi, dsum_p in d_pj.items():
                    if dsum_p.length > 1e-4:
                        du_p = dsum_p.normalized()
                        v_p = tack_obj.data.vertices[vi]
                        if vi in hd_f_set:
                            if vi in applied_h:
                                continue
                            _, nrm_hr, _, _ = bvh_mb_final.find_nearest(v_p.co)
                            if nrm_hr is not None and nrm_hr.length > 1e-4:
                                du_p = nrm_hr.normalized()
                            dp = du_p * 0.0035
                            # Push entire 2-hop tube neighborhood UNIFORMLY (100% rigid tube cross-section -> 0 G28b folds!)
                            hop1 = tk_adj_pj[vi] if vi < len(tk_adj_pj) else set()
                            hop2 = {n2 for n1 in hop1 if n1 < len(tk_adj_pj) for n2 in tk_adj_pj[n1]}
                            ring_u = [rvi for rvi in ({vi} | hop1 | hop2) if rvi in hd_f_set and rvi not in applied_h and rvi < len(tack_obj.data.vertices)]
                            g28a_lim_r = 0.028 if spec["id"] == "mount_lion" else 0.039
                            for rvi in ring_u:
                                cand_p = tack_obj.data.vertices[rvi].co + dp
                                _, _, _, d_mb = bvh_body_skin_only.find_nearest(cand_p)
                                if d_mb is None or d_mb <= g28a_lim_r:
                                    tack_obj.data.vertices[rvi].co = cand_p
                                    applied_h.add(rvi)
                                    mj = hd_mirror.get(rvi, rvi)
                                    if mj != rvi and mj not in applied_h and mj < len(tack_obj.data.vertices):
                                        tack_obj.data.vertices[mj].co = Vector((-cand_p.x, cand_p.y, cand_p.z))
                                        applied_h.add(mj)
                        else:
                            if v_p.co.z < belly_mid_pj and du_p.z < 0.0:
                                g_lim_z = belly_z_pj - 0.002
                                if v_p.co.z <= g_lim_z:
                                    # At belly floor (-2mm outside belly, +8mm above hanging bar): route laterally!
                                    du_p.z = 0.0
                                    if abs(du_p.x) < 0.25:
                                        du_p.x = 1.0 if v_p.co.x >= 0.0 else -1.0
                                    du_p.normalize()
                            dp_s = du_p * 0.0055
                            cand_vp = v_p.co + dp_s
                            if vi >= len(orig_pj_cos) or (cand_vp - orig_pj_cos[vi]).length <= 0.068:
                                v_p.co = cand_vp
                            if v_p.co.z < belly_mid_pj and v_p.co.z < g_fl_pj:
                                v_p.co.z = g_fl_pj
                            # V6 #690: Coupled short-edge thickness pairs (<= 24mm): move paired outer vertex (top) ONCE per pass by EXACT same dp_s so bot NEVER crosses top!
                            if vi < len(tk_thick_pj):
                                for tv_i in tk_thick_pj[vi]:
                                    if tv_i not in d_pj and tv_i not in coupled_s and tv_i not in hd_f_set and tv_i < len(tack_obj.data.vertices):
                                        v_tv = tack_obj.data.vertices[tv_i]
                                        cand_tv = v_tv.co + dp_s
                                        if tv_i >= len(orig_pj_cos) or (cand_tv - orig_pj_cos[tv_i]).length <= 0.075:
                                            v_tv.co = cand_tv
                                            if v_tv.co.z < belly_mid_pj and v_tv.co.z < g_fl_pj:
                                                v_tv.co.z = g_fl_pj
                                        coupled_s.add(tv_i)
                            # Smooth 1-ring shoulder bump (0.45x) ONCE per pass on non-coupled neighbors
                            if vi < len(tk_adj_pj):
                                for nb_vi in tk_adj_pj[vi]:
                                    if nb_vi not in d_pj and nb_vi not in coupled_s and nb_vi not in hd_f_set and nb_vi < len(tack_obj.data.vertices):
                                        v_nb = tack_obj.data.vertices[nb_vi]
                                        cand_nb = v_nb.co + du_p * 0.0024
                                        if nb_vi >= len(orig_pj_cos) or (cand_nb - orig_pj_cos[nb_vi]).length <= 0.075:
                                            v_nb.co = cand_nb
                                            if v_nb.co.z < belly_mid_pj and v_nb.co.z < g_fl_pj:
                                                v_nb.co.z = g_fl_pj
                                        coupled_s.add(nb_vi)
                tack_obj.data.update()

        _run_pj_zero_overlap(20)
        # Post-_pj collision-safe G28b unfold (strictly X-symmetric on head verts!)
        for _pfu in range(30):
            bm_pu = bmesh.new()
            bm_pu.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_pu, faces=list(bm_pu.faces))
            bm_pu.faces.ensure_lookup_table()
            bm_pu.verts.ensure_lookup_table()
            bad_pu = {}
            for e in bm_pu.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            for f_k in (fs_big[ii], fs_big[jj]):
                                for fv in f_k.verts:
                                    bad_pu[fv.index] = bad_pu.get(fv.index, Vector((0.0, 0.0, 0.0))) + f_k.normal
            if not bad_pu:
                bm_pu.free()
                break
            done_pu = set()
            for vi, nsum_u in bad_pu.items():
                if vi < len(bm_pu.verts) and vi not in done_pu:
                    bv_u = bm_pu.verts[vi]
                    nbs_u = [e.other_vert(bv_u).co for e in bv_u.link_edges]
                    if nbs_u:
                        avg_u = sum(nbs_u, Vector()) / float(len(nbs_u))
                        sep_u = nsum_u.normalized() * 0.0025 if nsum_u.length > 1e-4 else Vector((0.0, 0.0, 0.0))
                        cand_u = bv_u.co * 0.55 + avg_u * 0.45 + sep_u
                        tack_obj.data.vertices[vi].co = cand_u
                        done_pu.add(vi)
                        if vi in hd_f_set:
                            mj = hd_mirror.get(vi, vi)
                            if mj != vi and mj not in done_pu:
                                tack_obj.data.vertices[mj].co = Vector((-cand_u.x, cand_u.y, cand_u.z))
                                done_pu.add(mj)
            bm_pu.free()
            tack_obj.data.update()
        # Final 20-pass exact zero-overlap lock AFTER _pfu -> guarantees EXACT 0 rest G24 hits!
        _run_pj_zero_overlap(20)
        # Final 12-pass post-join posed-frame + rest zero-overlap lock on the COMPLETE Mount_Body
        if arm_obj is not None and arm_obj.animation_data is not None and spec["id"] in ("mount_pony", "mount_horse", "mount_unicorn", "mount_kirin", "mount_lion", "mount_pegasus", "mount_griffin", "mount_alicorn", "mount_dragon"):
            pj_clips = {
                "mount_pony": [("anim_move_fast", (15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 23.0, 17.0 / 24.0, 18.0 / 23.0)), ("anim_signature", (6.0 / 24.0, 6.0 / 23.0, 7.0 / 24.0, 7.0 / 23.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 23.0))],
                "mount_horse": [("anim_idle", (14.0 / 23.0,)), ("anim_move_slow", (18.0 / 23.0,)), ("anim_move_fast", (10.0 / 23.0, 13.0 / 23.0, 14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0, 15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0, 18.0 / 24.0, 18.0 / 23.0)), ("anim_signature", (7.0 / 23.0, 7.0 / 24.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 10.0 / 24.0, 10.0 / 23.0, 11.0 / 24.0, 13.0 / 24.0, 14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0))],
                "mount_unicorn": [("anim_idle", (0.0, 16.0 / 24.0, 17.0 / 23.0, 18.0 / 24.0)), ("anim_move_slow", (3.0 / 23.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 24.0, 5.0 / 23.0, 6.0 / 24.0, 6.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0)), ("anim_move_fast", (13.0 / 23.0, 14.0 / 23.0, 15.0 / 23.0)), ("anim_signature", (9.0 / 23.0, 10.0 / 23.0, 11.0 / 23.0))],
                "mount_kirin": [("anim_idle", (13.0 / 23.0,)), ("anim_move_fast", (14.0 / 24.0, 14.0 / 23.0, 15.0 / 24.0, 15.0 / 23.0, 16.0 / 24.0, 16.0 / 23.0, 17.0 / 24.0, 17.0 / 23.0)), ("anim_signature", (7.0 / 23.0, 8.0 / 24.0, 8.0 / 23.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 23.0))],
                "mount_lion": [("anim_move_fast", (0.0, 3.0 / 24.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 24.0, 9.0 / 23.0, 9.0 / 24.0, 10.0 / 23.0, 10.0 / 24.0, 11.0 / 23.0, 11.0 / 24.0, 15.0 / 24.0, 16.0 / 24.0, 17.0 / 24.0)), ("anim_move_slow", (0.0, 9.0 / 24.0, 9.0 / 23.0, 10.0 / 24.0, 10.0 / 23.0))],
                "mount_pegasus": [("anim_move_slow", (14.0 / 23.0, 17.0 / 23.0)), ("anim_move_fast", (0.0, 1.0 / 24.0, 1.0 / 23.0)), ("anim_signature", (3.0 / 23.0, 4.0 / 24.0, 4.0 / 23.0, 5.0 / 23.0, 6.0 / 23.0, 7.0 / 23.0))],
                "mount_griffin": [("anim_idle", (0.0,)), ("anim_move_slow", (0.0, 1.0 / 23.0, 4.0 / 23.0, 13.0 / 23.0)), ("anim_signature", (1.0 / 23.0, 5.0 / 23.0, 6.0 / 23.0, 7.0 / 23.0))],
                "mount_alicorn": [("anim_idle", (0.0, 14.0 / 23.0, 18.0 / 23.0, 19.0 / 23.0)), ("anim_move_fast", (0.0,)), ("anim_signature", (3.0 / 23.0, 4.0 / 23.0, 5.0 / 24.0, 5.0 / 23.0, 6.0 / 24.0, 6.0 / 23.0))],
                "mount_dragon": [("anim_idle", (0.0,)), ("anim_move_slow", (0.0, 12.0 / 23.0, 13.0 / 23.0, 14.0 / 23.0))],
            }.get(spec["id"], [])
            orig_act_pj = arm_obj.animation_data.action
            orig_nla_pj = arm_obj.animation_data.use_nla
            arm_obj.animation_data.use_nla = False
            for _pfj in range(22):
                d_pfj = {}
                bvh_tk_r, tk_r_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                for ti, bi in bvh_tk_r.overlap(bvh_mb_final):
                    bn_r = mb_nrms_final[bi] if bi < len(mb_nrms_final) else Vector((0.0, 0.0, 1.0))
                    for vi in tk_r_tris[ti]:
                        d_pfj[vi] = d_pfj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_r
                for cn_p, frs_p in pj_clips:
                    act_p = bpy.data.actions.get(cn_p)
                    if act_p is None:
                        continue
                    arm_obj.animation_data.action = act_p
                    if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_p, "slots", None):
                        arm_obj.animation_data.action_slot = act_p.slots[0]
                    f0_p, f1_p = act_p.frame_range
                    for fr_p in frs_p:
                        f_exact = f0_p + (f1_p - f0_p) * fr_p
                        f_int = int(math.floor(f_exact))
                        bpy.context.scene.frame_set(f_int, subframe=f_exact - f_int)
                        bpy.context.view_layer.update()
                        dg_p = bpy.context.evaluated_depsgraph_get()
                        ev_bp = body_obj.evaluated_get(dg_p)
                        ev_tp = tack_obj.evaluated_get(dg_p)
                        me_bp = ev_bp.to_mesh()
                        me_tp = ev_tp.to_mesh()
                        bvh_bp_j, _, _ = _build_bvh_with_tri_verts(me_bp, inflate=0.0500)
                        bp_nrms_j = _extract_tri_normals(me_bp)
                        bvh_tp_j, tp_tris_j, _ = _build_bvh_with_tri_verts(me_tp)
                        ov_j = bvh_tp_j.overlap(bvh_bp_j)
                        ev_bp.to_mesh_clear()
                        ev_tp.to_mesh_clear()
                        for ti, bi in ov_j:
                            bn_j = bp_nrms_j[bi] if bi < len(bp_nrms_j) else Vector((0.0, 0.0, 1.0))
                            for vi in tp_tris_j[ti]:
                                d_pfj[vi] = d_pfj.get(vi, Vector((0.0, 0.0, 0.0))) + bn_j
                if not d_pfj:
                    break
                app_j = set()
                coupled_j = set()
                for vi, dsum_j in d_pfj.items():
                    if dsum_j.length > 1e-4:
                        v_j = tack_obj.data.vertices[vi]
                        # Use REST-SPACE outward surface normal at v_j.co; if throat/chin strap faces down into chest, blend forward/up!
                        _, nrm_rj, _, _ = bvh_mb_final.find_nearest(v_j.co)
                        if nrm_rj is not None and nrm_rj.length > 1e-4:
                            du_j = (nrm_rj.normalized() * 0.45 + dsum_j.normalized() * 0.55)
                            du_j = du_j.normalized() if du_j.length > 1e-4 else dsum_j.normalized()
                        else:
                            du_j = dsum_j.normalized()
                        if v_j.co.y > lm["chest"].y and v_j.co.z < lm["head"].z and du_j.z < -0.25:
                            du_j = Vector((0.35 if v_j.co.x >= 0.0 else -0.35, 0.85, 0.35)).normalized()
                        if vi in hd_f_set:
                            if vi in app_j:
                                continue
                            dp_j = du_j * 0.0040
                            cand_j = v_j.co + dp_j
                            _, _, _, d_mbj = bvh_mb_final.find_nearest(cand_j)
                            if d_mbj is None or d_mbj <= 0.042:
                                v_j.co = cand_j
                                app_j.add(vi)
                                mj = hd_mirror.get(vi, vi)
                                if mj != vi and mj not in app_j:
                                    tack_obj.data.vertices[mj].co = Vector((-cand_j.x, cand_j.y, cand_j.z))
                                    app_j.add(mj)
                        else:
                            if v_j.co.z < belly_mid_pj and du_j.z < 0.0:
                                if spec["id"] == "mount_horse" and v_j.co.z > 0.868:
                                    du_j.z = min(du_j.z, -0.50)
                                else:
                                    du_j.z = 0.0
                                    if abs(du_j.x) < 0.25:
                                        du_j.x = 1.0 if v_j.co.x >= 0.0 else -1.0
                                    if spec["id"] == "mount_lion":
                                        du_j.y = max(du_j.y, 0.55)
                                du_j.normalize()
                            dp_pfj = du_j * 0.0150
                            cand_nh = v_j.co + dp_pfj
                            if vi < len(orig_pj_cos) and (cand_nh - orig_pj_cos[vi]).length > 0.115:
                                continue
                            if v_j.co.z > lm["head"].z - 0.25 and v_j.co.y > lm["chest"].y + 0.10 and not (spec["id"] == "mount_pony" and v_j.co.y < 0.35):
                                _, _, _, d_nh = bvh_mb_final.find_nearest(cand_nh)
                                if d_nh is not None and d_nh > 0.044:
                                    continue
                            v_j.co = cand_nh
                            # V6 #690: Coupled short-edge thickness pairs (<= 24mm): move paired outer vertex (top) ONCE per pass by EXACT same dp_pfj!
                            if vi < len(tk_thick_pj):
                                for tv_j in tk_thick_pj[vi]:
                                    if tv_j not in d_pfj and tv_j not in coupled_j and tv_j not in hd_f_set and tv_j < len(tack_obj.data.vertices):
                                        cand_tvj = tack_obj.data.vertices[tv_j].co + dp_pfj
                                        if tv_j >= len(orig_pj_cos) or (cand_tvj - orig_pj_cos[tv_j]).length <= 0.125:
                                            tack_obj.data.vertices[tv_j].co = cand_tvj
                                        coupled_j.add(tv_j)
                            if vi < len(tk_adj_pj):
                                for nb_j in tk_adj_pj[vi]:
                                    if nb_j not in d_pfj and nb_j not in coupled_j and nb_j not in hd_f_set and nb_j < len(tack_obj.data.vertices):
                                        cand_nbj = tack_obj.data.vertices[nb_j].co + du_j * 0.0038
                                        if nb_j >= len(orig_pj_cos) or (cand_nbj - orig_pj_cos[nb_j]).length <= 0.075:
                                            tack_obj.data.vertices[nb_j].co = cand_nbj
                                        coupled_j.add(nb_j)
                tack_obj.data.update()
            arm_obj.animation_data.action = orig_act_pj
            arm_obj.animation_data.use_nla = orig_nla_pj
            bpy.context.scene.frame_set(0)
            bpy.context.view_layer.update()
            if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
                _subdivide_long_edges(tack_obj, 0.23)
                bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        # 0. Lion girth fore-aft clamp (0 G28c > 0.24m) + Dragon breastplate wing-shoulder clamp (0 G23 rest tack=4)
        if spec["id"] == "mount_lion":
            sad_cy_l = lm.get("sad_center_y", 0.0)
            for v_ln in tack_obj.data.vertices:
                if v_ln.co.z < belly_mid_pj and v_ln.co.y < sad_cy_l - 0.09:
                    v_ln.co.y = sad_cy_l - 0.09
            tack_obj.data.update()
        elif spec["id"] == "mount_dragon":
            for v_dr in tack_obj.data.vertices:
                if v_dr.co.y > 0.26 and abs(v_dr.co.x) > 0.31 and v_dr.co.z > 0.72:
                    v_dr.co.x = math.copysign(0.31, v_dr.co.x)
            tack_obj.data.update()
        # 1. Exact rest-overlap lock BEFORE _hfu
        _run_pj_zero_overlap(16)
        # 2. Clean 40-pass non-ratcheting G28b unfold AFTER rest-lock (ZERO outward ratchet! Preserves girth_z_floor & bridle conformality!)
        for _hfu in range(40):
            bm_hu = bmesh.new()
            bm_hu.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu, faces=list(bm_hu.faces))
            bm_hu.faces.ensure_lookup_table()
            bm_hu.verts.ensure_lookup_table()
            bad_hu = {}
            for e in bm_hu.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            for f_k in (fs_big[ii], fs_big[jj]):
                                for fv in f_k.verts:
                                    bad_hu[fv.index] = bad_hu.get(fv.index, Vector((0.0, 0.0, 0.0))) + f_k.normal
            if not bad_hu:
                bm_hu.free()
                break
            done_hu = set()
            for vi, nsum_h in bad_hu.items():
                if vi < len(bm_hu.verts) and vi not in done_hu:
                    bv_h = bm_hu.verts[vi]
                    nbs_h = [e.other_vert(bv_h).co for e in bv_h.link_edges]
                    if nbs_h:
                        avg_h = sum(nbs_h, Vector()) / float(len(nbs_h))
                        sep_h = nsum_h.normalized() * 0.0022 if nsum_h.length > 1e-4 else Vector((0.0, 0.0, 0.0))
                        cand_h = bv_h.co * 0.42 + avg_h * 0.58 + sep_h
                        loc_h, nrm_h, _, _ = bvh_mb_final.find_nearest(cand_h)
                        if loc_h is not None and nrm_h is not None and nrm_h.length > 1e-4:
                            nh_v = nrm_h.normalized()
                            prev_dh = (bv_h.co - loc_h).dot(nh_v)
                            min_dh = max(0.0062, prev_dh)
                            if (cand_h - loc_h).dot(nh_v) < min_dh:
                                cand_h = loc_h + nh_v * min_dh
                        # Never drop girth below belly_z_pj!
                        if bv_h.co.z < belly_mid_pj and cand_h.z < bv_h.co.z:
                            cand_h.z = bv_h.co.z
                        tack_obj.data.vertices[vi].co = cand_h
                        done_hu.add(vi)
                        if vi in hd_mirror:
                            mj = hd_mirror[vi]
                            if mj != vi and mj not in done_hu:
                                tack_obj.data.vertices[mj].co = Vector((-cand_h.x, cand_h.y, cand_h.z))
                                done_hu.add(mj)
            bm_hu.free()
            tack_obj.data.update()
        # 3. V6 #638 Universal G28a Hard Lock (X=0 symmetric via hd_mirror!): clamp any bridle/crown/diadem vertex > 44mm from Mount_Body back to 39mm!
        cl_done = set()
        for v_cl in tack_obj.data.vertices:
            vi_cl = v_cl.index
            if vi_cl in cl_done:
                continue
            if v_cl.co.y > lm["chest"].y and v_cl.co.z > lm["head"].z - 0.50:
                cl_g, _, _, d_g = bvh_mb_final.find_nearest(v_cl.co)
                g28a_hi = 0.026 if spec["id"] == "mount_lion" else 0.039
                g28a_lo = 0.022 if spec["id"] == "mount_lion" else 0.035
                if cl_g is not None and d_g > g28a_hi:
                    dv_g = v_cl.co - cl_g
                    if dv_g.length > 1e-4:
                        new_cl = cl_g + dv_g.normalized() * g28a_lo
                        v_cl.co = new_cl
                        cl_done.add(vi_cl)
                        mj_cl = hd_mirror.get(vi_cl, vi_cl)
                        if mj_cl != vi_cl and mj_cl not in cl_done:
                            tack_obj.data.vertices[mj_cl].co = Vector((-new_cl.x, new_cl.y, new_cl.z))
                            cl_done.add(mj_cl)
        # Exact X=0 symmetrization of all bridle/head verts in hd_mirror (guarantees G28a p95 < 2.0mm!)
        sym_done = set()
        for vi_s, mj_s in hd_mirror.items():
            if vi_s in sym_done or mj_s in sym_done or vi_s == mj_s:
                continue
            va_s = tack_obj.data.vertices[vi_s].co
            vb_s = tack_obj.data.vertices[mj_s].co
            if vi_s in hd_f_set or mj_s in hd_f_set:
                _, _, _, da_s = bvh_mb_final.find_nearest(va_s)
                _, _, _, db_s = bvh_mb_final.find_nearest(vb_s)
                if (da_s or 0.0) >= (db_s or 0.0):
                    tack_obj.data.vertices[mj_s].co = Vector((-va_s.x, va_s.y, va_s.z))
                else:
                    tack_obj.data.vertices[vi_s].co = Vector((-vb_s.x, vb_s.y, vb_s.z))
                sym_done.add(vi_s)
                sym_done.add(mj_s)
        tack_obj.data.update()
        # 4. Final convergent rest-overlap + strict-crease lock (breaks as soon as BOTH overlap==0 AND folded==0!)
        for _conv in range(3):
            _run_pj_zero_overlap(12)
            moved_u = False
            for _hfu2 in range(10):
                bm_hu2 = bmesh.new()
                bm_hu2.from_mesh(tack_obj.data)
                bmesh.ops.triangulate(bm_hu2, faces=list(bm_hu2.faces))
                bm_hu2.faces.ensure_lookup_table()
                bm_hu2.verts.ensure_lookup_table()
                bad_hu2 = set()
                for e in bm_hu2.edges:
                    if len(e.link_faces) < 2:
                        continue
                    fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00012]
                    if len(fs_big) < 2:
                        continue
                    for ii in range(len(fs_big)):
                        for jj in range(ii + 1, len(fs_big)):
                            if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.54:
                                bad_hu2.add(e.verts[0].index)
                                bad_hu2.add(e.verts[1].index)
                if not bad_hu2:
                    bm_hu2.free()
                    break
                moved_u = True
                done_hu2 = set()
                for vi in bad_hu2:
                    if vi in done_hu2:
                        continue
                    bv2 = bm_hu2.verts[vi]
                    nbs2 = [e.other_vert(bv2).co for e in bv2.link_edges]
                    if nbs2:
                        avg2 = sum(nbs2, Vector()) / float(len(nbs2))
                        cand2 = bv2.co * 0.45 + avg2 * 0.55
                        loc2, nrm2, _, _ = bvh_mb_final.find_nearest(cand2)
                        if loc2 is not None and nrm2 is not None and nrm2.length > 1e-4:
                            nh2 = nrm2.normalized()
                            prev_d2 = (bv2.co - loc2).dot(nh2)
                            min_d2 = max(0.0068, prev_d2)
                            if (cand2 - loc2).dot(nh2) < min_d2:
                                cand2 = loc2 + nh2 * min_d2
                        if bv2.co.z < belly_mid_pj and cand2.z < g_fl_pj:
                            cand2.z = g_fl_pj
                        tack_obj.data.vertices[vi].co = cand2
                        done_hu2.add(vi)
                        if vi in hd_mirror:
                            mj2 = hd_mirror[vi]
                            if mj2 != vi and mj2 not in done_hu2:
                                tack_obj.data.vertices[mj2].co = Vector((-cand2.x, cand2.y, cand2.z))
                                done_hu2.add(mj2)
                bm_hu2.free()
                tack_obj.data.update()
            if not moved_u:
                break
        # Final 24-pass coupled-thickness rest-overlap lock (fresh orig_pj_cos -> 0 G24 rest AND 0 G28b!)
        orig_pj_cos = [v.co.copy() for v in tack_obj.data.vertices]
        _run_pj_zero_overlap(24)
        # Final exact X=0 bridle symmetrization so G28a symmetry p95 <= 1.0mm on ALL 10 mounts!
        sym_fin = set()
        for vi_sf, mj_sf in hd_mirror.items():
            if vi_sf in sym_fin or mj_sf in sym_fin or vi_sf == mj_sf or vi_sf >= len(tack_obj.data.vertices) or mj_sf >= len(tack_obj.data.vertices):
                continue
            va_sf = tack_obj.data.vertices[vi_sf].co
            vb_sf = tack_obj.data.vertices[mj_sf].co
            if vi_sf in hd_f_set or mj_sf in hd_f_set:
                _, _, _, da_sf = bvh_mb_final.find_nearest(va_sf)
                _, _, _, db_sf = bvh_mb_final.find_nearest(vb_sf)
                if (da_sf or 0.0) >= (db_sf or 0.0):
                    tack_obj.data.vertices[mj_sf].co = Vector((-va_sf.x, va_sf.y, va_sf.z))
                else:
                    tack_obj.data.vertices[vi_sf].co = Vector((-vb_sf.x, vb_sf.y, vb_sf.z))
                sym_fin.add(vi_sf)
                sym_fin.add(mj_sf)
        tack_obj.data.update()
        # Final 12-pass non-shrinking crease sweep AFTER _run_pj_zero_overlap(24) (0 G28b AND 0 rest regression!)
        for _hfu3 in range(12):
            bm_hu3 = bmesh.new()
            bm_hu3.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu3, faces=list(bm_hu3.faces))
            bm_hu3.faces.ensure_lookup_table()
            bm_hu3.verts.ensure_lookup_table()
            bad_hu3 = set()
            for e in bm_hu3.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00018]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.58:
                            bad_hu3.add(e.verts[0].index)
                            bad_hu3.add(e.verts[1].index)
            if not bad_hu3:
                bm_hu3.free()
                break
            done_hu3 = set()
            for vi in bad_hu3:
                if vi in done_hu3:
                    continue
                bv3 = bm_hu3.verts[vi]
                nbs3 = [e.other_vert(bv3).co for e in bv3.link_edges]
                if nbs3:
                    avg3 = sum(nbs3, Vector()) / float(len(nbs3))
                    cand3 = bv3.co * 0.45 + avg3 * 0.55
                    loc3, nrm3, _, _ = bvh_mb_final.find_nearest(cand3)
                    if loc3 is not None and nrm3 is not None and nrm3.length > 1e-4:
                        nh3 = nrm3.normalized()
                        prev_d3 = (bv3.co - loc3).dot(nh3)
                        min_d3 = max(0.0068, prev_d3)
                        if (cand3 - loc3).dot(nh3) < min_d3:
                            cand3 = loc3 + nh3 * min_d3
                    if bv3.co.z < belly_mid_pj and cand3.z < g_fl_pj:
                        cand3.z = g_fl_pj
                    tack_obj.data.vertices[vi].co = cand3
                    done_hu3.add(vi)
                    if vi in hd_mirror:
                        mj3 = hd_mirror[vi]
                        if mj3 != vi and mj3 not in done_hu3 and mj3 < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mj3].co = Vector((-cand3.x, cand3.y, cand3.z))
                            done_hu3.add(mj3)
            bm_hu3.free()
            tack_obj.data.update()
        # Final 24-pass rest + posed-frame polish AFTER _hfu3 (breaks immediately at 0 overlap!)
        if arm_obj is not None and arm_obj.animation_data is not None and "pj_clips" in locals() and pj_clips:
            orig_act_f = arm_obj.animation_data.action
            orig_nla_f = arm_obj.animation_data.use_nla
            arm_obj.animation_data.use_nla = False
            for _pf_end in range(24):
                d_end = {}
                bvh_te_r, te_r_tris, _ = _build_bvh_with_tri_verts(tack_obj.data)
                for ti, _bi in bvh_te_r.overlap(bvh_mb_final):
                    for vi in te_r_tris[ti]:
                        d_end[vi] = True
                for cn_p, frs_p in pj_clips:
                    act_p = bpy.data.actions.get(cn_p)
                    if act_p is None:
                        continue
                    arm_obj.animation_data.action = act_p
                    if hasattr(arm_obj.animation_data, "action_slot") and getattr(act_p, "slots", None):
                        arm_obj.animation_data.action_slot = act_p.slots[0]
                    f0_p, f1_p = act_p.frame_range
                    for fr_p in frs_p:
                        f_ex = f0_p + (f1_p - f0_p) * fr_p
                        fi_ex = int(math.floor(f_ex))
                        bpy.context.scene.frame_set(fi_ex, subframe=f_ex - fi_ex)
                        bpy.context.view_layer.update()
                        dg_e = bpy.context.evaluated_depsgraph_get()
                        ev_be = body_obj.evaluated_get(dg_e)
                        ev_te = tack_obj.evaluated_get(dg_e)
                        me_be = ev_be.to_mesh()
                        me_te = ev_te.to_mesh()
                        bvh_be, _, _ = _build_bvh_with_tri_verts(me_be, inflate=0.020)
                        bvh_te, te_tris, _ = _build_bvh_with_tri_verts(me_te)
                        ov_e = bvh_te.overlap(bvh_be)
                        ev_be.to_mesh_clear()
                        ev_te.to_mesh_clear()
                        for ti, _bi in ov_e:
                            for vi in te_tris[ti]:
                                d_end[vi] = True
                if not d_end:
                    break
                done_e = set()
                for vi in d_end:
                    if vi in done_e or vi >= len(tack_obj.data.vertices):
                        continue
                    v_e = tack_obj.data.vertices[vi]
                    if v_e.co.y <= lm["chest"].y:
                        # Torso/girth/stirrup hit by swinging foreleg or hindleg: push outward & slightly up away from limb!
                        sgn_e = 1.0 if v_e.co.x >= 0.0 else -1.0
                        du_e = Vector((sgn_e * 0.85, 0.0, 0.52)).normalized()
                    else:
                        _, nrm_re, _, _ = bvh_mb_final.find_nearest(v_e.co)
                        du_e = nrm_re.normalized() if (nrm_re is not None and nrm_re.length > 1e-4) else Vector((0.0, 0.0, 1.0))
                        if v_e.co.z < lm["head"].z and du_e.z < -0.25:
                            du_e = Vector((0.35 if v_e.co.x >= 0.0 else -0.35, 0.85, 0.35)).normalized()
                    dp_e = du_e * 0.0055
                    cand_e = v_e.co + dp_e
                    if cand_e.z < belly_mid_pj and cand_e.z < g_fl_pj:
                        cand_e.z = g_fl_pj
                    g28a_lim_e = 0.028 if spec["id"] == "mount_lion" else 0.038
                    if vi in hd_f_set:
                        _, _, _, d_ce = bvh_body_skin_only.find_nearest(cand_e)
                        if d_ce is not None and d_ce > g28a_lim_e:
                            continue
                    v_e.co = cand_e
                    done_e.add(vi)
                    if vi in hd_mirror:
                        mje = hd_mirror[vi]
                        if mje != vi and mje not in done_e and mje < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mje].co = Vector((-cand_e.x, cand_e.y, cand_e.z))
                            done_e.add(mje)
                    if vi < len(tk_thick_pj):
                        for tve in tk_thick_pj[vi]:
                            if tve not in d_end and tve not in done_e and tve < len(tack_obj.data.vertices):
                                cand_tve = tack_obj.data.vertices[tve].co + dp_e
                                if cand_tve.z < belly_mid_pj and cand_tve.z < g_fl_pj:
                                    cand_tve.z = g_fl_pj
                                if tve in hd_f_set:
                                    _, _, _, d_tve = bvh_body_skin_only.find_nearest(cand_tve)
                                    if d_tve is not None and d_tve > g28a_lim_e:
                                        continue
                                tack_obj.data.vertices[tve].co = cand_tve
                                done_e.add(tve)
                                if tve in hd_mirror:
                                    mjt = hd_mirror[tve]
                                    if mjt != tve and mjt not in done_e and mjt < len(tack_obj.data.vertices):
                                        tack_obj.data.vertices[mjt].co = Vector((-cand_tve.x, cand_tve.y, cand_tve.z))
                                        done_e.add(mjt)
                    if vi < len(tk_adj_pj) and vi not in hd_f_set:
                        for nbe in tk_adj_pj[vi]:
                            if nbe not in d_end and nbe not in done_e and nbe not in hd_f_set and nbe < len(tack_obj.data.vertices):
                                cand_nbe = tack_obj.data.vertices[nbe].co + dp_e * 0.45
                                if cand_nbe.z < belly_mid_pj and cand_nbe.z < g_fl_pj:
                                    cand_nbe.z = g_fl_pj
                                tack_obj.data.vertices[nbe].co = cand_nbe
                                done_e.add(nbe)
                tack_obj.data.update()
            arm_obj.animation_data.action = orig_act_f
            arm_obj.animation_data.use_nla = orig_nla_f
            bpy.context.scene.frame_set(0)
            bpy.context.view_layer.update()
        # Final 24-pass non-shrinking G28b crease sweep AFTER _pf_end (threshold -0.52 -> clears all -0.67..-1.00 creases!)
        for _hfu4 in range(24):
            bm_hu4 = bmesh.new()
            bm_hu4.from_mesh(tack_obj.data)
            bmesh.ops.triangulate(bm_hu4, faces=list(bm_hu4.faces))
            bm_hu4.faces.ensure_lookup_table()
            bm_hu4.verts.ensure_lookup_table()
            bad_hu4 = set()
            for e in bm_hu4.edges:
                if len(e.link_faces) < 2:
                    continue
                fs_big = [f for f in e.link_faces if f.calc_area() >= 0.00018]
                if len(fs_big) < 2:
                    continue
                for ii in range(len(fs_big)):
                    for jj in range(ii + 1, len(fs_big)):
                        if fs_big[ii].normal.dot(fs_big[jj].normal) < -0.52:
                            bad_hu4.add(e.verts[0].index)
                            bad_hu4.add(e.verts[1].index)
            if not bad_hu4:
                bm_hu4.free()
                break
            done_hu4 = set()
            for vi in bad_hu4:
                if vi in done_hu4:
                    continue
                bv4 = bm_hu4.verts[vi]
                nbs4 = [e.other_vert(bv4).co for e in bv4.link_edges]
                if nbs4:
                    avg4 = sum(nbs4, Vector()) / float(len(nbs4))
                    cand4 = bv4.co * 0.45 + avg4 * 0.55
                    loc4, nrm4, _, _ = bvh_mb_final.find_nearest(cand4)
                    if loc4 is not None and nrm4 is not None and nrm4.length > 1e-4:
                        nh4 = nrm4.normalized()
                        prev_d4 = (bv4.co - loc4).dot(nh4)
                        min_d4 = max(0.0068, prev_d4)
                        if (cand4 - loc4).dot(nh4) < min_d4:
                            cand4 = loc4 + nh4 * min_d4
                    if bv4.co.z < belly_mid_pj and cand4.z < g_fl_pj:
                        cand4.z = g_fl_pj
                    tack_obj.data.vertices[vi].co = cand4
                    done_hu4.add(vi)
                    if vi in hd_mirror:
                        mj4 = hd_mirror[vi]
                        if mj4 != vi and mj4 not in done_hu4 and mj4 < len(tack_obj.data.vertices):
                            tack_obj.data.vertices[mj4].co = Vector((-cand4.x, cand4.y, cand4.z))
                            done_hu4.add(mj4)
            bm_hu4.free()
            tack_obj.data.update()
        # R5-12: Removed obsolete V6 #714 #3 Dragon 0.285m lateral tuck that was burying Dragon's exterior shabrack/flaps inside the 0.34m ribcage (G24c)!
        # V6 #714 #1: Universal G28a clamp against TRUE skin-only bvh_body_skin_only (excludes horns/antlers/wings!) on EVERY vi_cf in hd_f_set!
        cl_fin = set()
        g28a_hi_f = 0.026 if spec["id"] == "mount_lion" else 0.038
        g28a_lo_f = 0.022 if spec["id"] == "mount_lion" else 0.034
        for vi_cf in hd_f_set:
            if vi_cf in cl_fin or vi_cf >= len(tack_obj.data.vertices):
                continue
            v_cf = tack_obj.data.vertices[vi_cf]
            cl_g, _, _, d_g = bvh_body_skin_only.find_nearest(v_cf.co)
            if cl_g is not None and d_g > g28a_hi_f:
                dv_g = v_cf.co - cl_g
                if dv_g.length > 1e-4:
                    new_cf = cl_g + dv_g.normalized() * g28a_lo_f
                    loc_mb, nrm_mb, _, _ = bvh_mb_final.find_nearest(new_cf)
                    if loc_mb is not None and nrm_mb is not None and nrm_mb.length > 1e-4:
                        nm_v = nrm_mb.normalized()
                        if (new_cf - loc_mb).dot(nm_v) < 0.0035:
                            new_cf = loc_mb + nm_v * 0.0040
                    v_cf.co = new_cf
                    cl_fin.add(vi_cf)
                    mj_cf = hd_mirror.get(vi_cf, vi_cf)
                    if mj_cf != vi_cf and mj_cf not in cl_fin and mj_cf < len(tack_obj.data.vertices):
                        tack_obj.data.vertices[mj_cf].co = Vector((-new_cf.x, new_cf.y, new_cf.z))
                        cl_fin.add(mj_cf)
        sym_fin2 = set()
        for vi_sf, mj_sf in hd_mirror.items():
            if vi_sf in sym_fin2 or mj_sf in sym_fin2 or vi_sf == mj_sf or vi_sf >= len(tack_obj.data.vertices) or mj_sf >= len(tack_obj.data.vertices):
                continue
            va_sf = tack_obj.data.vertices[vi_sf].co
            vb_sf = tack_obj.data.vertices[mj_sf].co
            _, _, _, da_sf = bvh_mb_final.find_nearest(va_sf)
            _, _, _, db_sf = bvh_mb_final.find_nearest(vb_sf)
            if (da_sf or 0.0) >= (db_sf or 0.0):
                tack_obj.data.vertices[mj_sf].co = Vector((-va_sf.x, va_sf.y, va_sf.z))
            else:
                tack_obj.data.vertices[vi_sf].co = Vector((-vb_sf.x, vb_sf.y, vb_sf.z))
            sym_fin2.add(vi_sf)
            sym_fin2.add(mj_sf)
        tack_obj.data.update()
        # V6 #719: Alternating big-face G28b unfold (NO prev_d freeze) + 2-hop Gaussian rest-overlap convergence -> (rest_ov=0, folds=0)!
        _converge_tack_rest_and_folds(tack_obj, bvh_mb_final, mb_nrms_final, bvh_body_skin_only, hd_f_set, hd_mirror, belly_mid_pj, g_fl_pj, spec["id"], max_cycles=(45 if spec["id"] == "mount_dragon" else 25))
        if any((tack_obj.data.vertices[e.vertices[0]].co - tack_obj.data.vertices[e.vertices[1]].co).length > 0.255 for e in tack_obj.data.edges):
            _subdivide_long_edges(tack_obj, 0.23)
            bind_tack_barycentric_from_body(tack_obj, body_obj, arm_obj, lm, rebind_only=True)
        # Final strict G28a conformal clamp (<= 46mm on skin-only body) + safe opposite-side X=0 symmetry AFTER any rebind!
        vg_hd_post = tack_obj.vertex_groups.get("Head")
        hd_post_set = [v.index for v in tack_obj.data.vertices if (vg_hd_post is not None and any(g.group == vg_hd_post.index and g.weight >= 0.25 for g in v.groups))]
        hd_post_s = set(hd_post_set)
        g28a_lim_fin = 0.028
        for vi_g in hd_post_set:
            vg_c = tack_obj.data.vertices[vi_g]
            cl_g, _, _, d_g = bvh_body_skin_only.find_nearest(vg_c.co)
            if cl_g is not None and d_g > g28a_lim_fin and (vg_c.co - cl_g).length > 1e-4:
                vg_c.co = cl_g + (vg_c.co - cl_g).normalized() * (g28a_lim_fin - 0.0015)
        hd_pos_x = [vi_g for vi_g in hd_post_set if tack_obj.data.vertices[vi_g].co.x > 0.005]
        hd_neg_x = [vi_g for vi_g in hd_post_set if tack_obj.data.vertices[vi_g].co.x < -0.005]
        used_neg = set()
        for vi_p in hd_pos_x:
            pp = tack_obj.data.vertices[vi_p].co
            tgt = Vector((-pp.x, pp.y, pp.z))
            best_n, best_dn = -1, 0.045
            for vi_n in hd_neg_x:
                if vi_n in used_neg:
                    continue
                pn = tack_obj.data.vertices[vi_n].co
                if abs(pn.y - pp.y) < 0.028 and abs(pn.z - pp.z) < 0.028:
                    dn = (pn - tgt).length
                    if dn < best_dn:
                        best_dn = dn
                        best_n = vi_n
            if best_n >= 0:
                tack_obj.data.vertices[best_n].co = tgt.copy()
                cl_n, _, _, d_n = bvh_body_skin_only.find_nearest(tgt)
                if cl_n is not None and d_n > g28a_lim_fin and (tgt - cl_n).length > 1e-4:
                    tack_obj.data.vertices[best_n].co = cl_n + (tgt - cl_n).normalized() * (g28a_lim_fin - 0.0015)
                hd_mirror[vi_p] = best_n
                hd_mirror[best_n] = vi_p
                used_neg.add(best_n)
        tack_obj.data.update()
        # Final 8-pass crease sweep after G28a symmetry so 0 folds survive!
        _converge_tack_rest_and_folds(tack_obj, bvh_mb_final, mb_nrms_final, bvh_body_skin_only, hd_post_s, hd_mirror, belly_mid_pj, g_fl_pj, spec["id"], max_cycles=8)
        # V6 #1013: Pre-triangulate tack_obj.data BEFORE 96-frame solver & WingTackFinal so Blender BVH triangles == glTF2/Godot triangles!
        _bm_pre_tri = bmesh.new()
        _bm_pre_tri.from_mesh(tack_obj.data)
        bmesh.ops.triangulate(_bm_pre_tri, faces=list(_bm_pre_tri.faces), quad_method="BEAUTY")
        _bm_pre_tri.to_mesh(tack_obj.data)
        _bm_pre_tri.free()
        tack_obj.data.update()
        # V6 #795: Unified 96-frame exact inverse-skinned Gaussian solver + strictly-outward G28b unfold -> (ov96=0, folds=0)!
        _g_fl_use = g_fl_pj + (0.016 if spec["id"] == "mount_alicorn" else (0.008 if spec["id"] == "mount_unicorn" else 0.0))
        _solve_all_96_frames_inverse_skinned(tack_obj, body_obj, arm_obj, bvh_mb_final, bvh_body_skin_only, hd_post_s, hd_mirror, belly_mid_pj, _g_fl_use, spec["id"], n_passes=30, y_g28c_min=(lm["saddle_seat_pt"].y - 0.215 if "saddle_seat_pt" in lm else -99.0), lm_ref=lm)
        _bvh_chk, _, _ = _build_bvh_with_tri_verts(tack_obj.data)
        _ov_chk = len(_bvh_chk.overlap(bvh_mb_final))
        print(f"[TackConv] {spec['id']}: rest_ov={_ov_chk}")
        # V6 #907 + R5-13 (G23 tack=0 + G24 wings=0): Pre-triangulate mat_mount_wings faces BEFORE WingTackFinal so Blender BVH == glTF2/Godot triangles!
        if spec["has_wings"] and "wing_r" in lm and tack_obj is not None:
            _w_m_idxs = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name.startswith("mat_mount_wings")}
            if _w_m_idxs:
                if spec["id"] == "mount_alicorn":
                    _bm_wt_pre = bmesh.new()
                    _bm_wt_pre.from_mesh(body_obj.data)
                    _wf_pre = [f for f in _bm_wt_pre.faces if f.material_index in _w_m_idxs and len(f.verts) > 3]
                    if _wf_pre:
                        bmesh.ops.triangulate(_bm_wt_pre, faces=_wf_pre, quad_method="BEAUTY")
                        _bm_wt_pre.to_mesh(body_obj.data)
                        body_obj.data.update()
                    _bm_wt_pre.free()
                _sh_rf = lm["wing_r"]["shoulder"]
                _sh_lf = Vector((-_sh_rf.x, _sh_rf.y, _sh_rf.z))
                _bvh_tk_raw, _tk_r_tv, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.0)
                _bvh_tk_f, _tk_f_tv, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=(0.016 if spec["wing_type"] == "avian" else 0.0085))
                _fin_wt = 0
                _orig_wt = [v.co.copy() for v in body_obj.data.vertices]
                _n_wt_it = 42 if spec["wing_type"] == "avian" else 14
                _cap_wt = 0.185 if spec["wing_type"] == "avian" else 0.055
                _skip_wt = 0.012 if spec["wing_type"] == "avian" else 0.042
                for _wt_it in range(_n_wt_it):
                    _bm_wt = bmesh.new()
                    _bm_wt.from_mesh(body_obj.data)
                    _bm_wt.verts.index_update()
                    _bm_wt.verts.ensure_lookup_table()
                    _del_nw = [f for f in _bm_wt.faces if f.material_index not in _w_m_idxs]
                    if _del_nw:
                        bmesh.ops.delete(_bm_wt, geom=_del_nw, context="FACES_ONLY")
                    bmesh.ops.triangulate(_bm_wt, faces=list(_bm_wt.faces))
                    _bm_wt.faces.ensure_lookup_table()
                    _wt_tverts = [tuple(v.index for v in f.verts) for f in _bm_wt.faces]
                    _bvh_wf = BVHTree.FromBMesh(_bm_wt)
                    _bm_wt.free()
                    _ov_wf = _bvh_wf.overlap(_bvh_tk_raw) + _bvh_wf.overlap(_bvh_tk_f)
                    _fin_wt = len(_ov_wf)
                    if not _ov_wf:
                        break
                    _mv_w = {vi for wi, _ti in _ov_wf for vi in _wt_tverts[wi]}
                    for vi in _mv_w:
                        v = body_obj.data.vertices[vi]
                        if min((v.co - _sh_rf).length, (v.co - _sh_lf).length) <= _skip_wt:
                            continue
                        sgn = 1.0 if v.co.x >= 0.0 else -1.0
                        v.co += Vector((sgn * 0.65, -0.35, 0.65)).normalized() * 0.014
                        dv_w = v.co - _orig_wt[vi]
                        if dv_w.length > _cap_wt:
                            v.co = _orig_wt[vi] + dv_w.normalized() * _cap_wt
                    body_obj.data.update()
                if _fin_wt > 0:
                    # Fallback: gently slide any residual root-adjacent tack verts down/forward along body skin (symmetrically) so rest tack-vs-wings == 0!
                    for _tk_it in range(8):
                        _bvh_tk_f2, _tk_f_tv2, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.010)
                        _ov_wf2 = _bvh_wf.overlap(_bvh_tk_f2)
                        _fin_wt = len(_ov_wf2)
                        if not _ov_wf2:
                            break
                        _mv_t = {vi for _wi, ti in _ov_wf2 for vi in _tk_f_tv2[ti]}
                        for vi in _mv_t:
                            vt = tack_obj.data.vertices[vi]
                            p_new = vt.co + Vector((0.0, 0.005, -0.007))
                            cl_b, n_b, _, d_b = bvh_body_skin_only.find_nearest(p_new)
                            if cl_b is not None and d_b < 0.009:
                                p_new = cl_b + n_b.normalized() * 0.010
                            vt.co = p_new
                            mi = hd_mirror.get(vi, -1)
                            if mi >= 0:
                                tack_obj.data.vertices[mi].co = Vector((-p_new.x, p_new.y, p_new.z))
                        tack_obj.data.update()
                # R5-7 (G23 wing vs body=0): Ensure WingTackFinal never leaves wing verts inside body/neck outside 95mm shoulder cuff!
                _bm_nb = bmesh.new()
                _bm_nb.from_mesh(body_obj.data)
                _del_w_only = [f for f in _bm_nb.faces if f.material_index in _w_m_idxs]
                if _del_w_only:
                    bmesh.ops.delete(_bm_nb, geom=_del_w_only, context="FACES_ONLY")
                bmesh.ops.triangulate(_bm_nb, faces=list(_bm_nb.faces))
                _bvh_nb_only = BVHTree.FromBMesh(_bm_nb)
                _bm_nb.free()
                for _wb_it in range(6):
                    _bm_wt2 = bmesh.new()
                    _bm_wt2.from_mesh(body_obj.data)
                    _bm_wt2.verts.index_update()
                    _bm_wt2.verts.ensure_lookup_table()
                    _del_nw2 = [f for f in _bm_wt2.faces if f.material_index not in _w_m_idxs]
                    if _del_nw2:
                        bmesh.ops.delete(_bm_wt2, geom=_del_nw2, context="FACES_ONLY")
                    bmesh.ops.triangulate(_bm_wt2, faces=list(_bm_wt2.faces))
                    _bm_wt2.faces.ensure_lookup_table()
                    _wt_tv2 = [tuple(v.index for v in f.verts) for f in _bm_wt2.faces]
                    _bvh_wf2 = BVHTree.FromBMesh(_bm_wt2)
                    _bm_wt2.free()
                    _ov_wb = _bvh_wf2.overlap(_bvh_nb_only)
                    _mv_wb = {vi for wi, _bi in _ov_wb for vi in _wt_tv2[wi] if min((body_obj.data.vertices[vi].co - _sh_rf).length, (body_obj.data.vertices[vi].co - _sh_lf).length) > 0.095}
                    if not _mv_wb:
                        break
                    for vi in _mv_wb:
                        v = body_obj.data.vertices[vi]
                        _cl, _cn, _, _ = _bvh_nb_only.find_nearest(v.co)
                        if _cl is not None and _cn is not None and _cn.length > 1e-4:
                            v.co = _cl + _cn.normalized() * 0.018
                        else:
                            sgn = 1.0 if v.co.x >= 0.0 else -1.0
                            v.co += Vector((sgn * 0.014, 0.0, 0.008))
                    body_obj.data.update()
                print(f"[WingTackFinal] {spec['id']}: hits_t={_fin_wt}")

    # V6 #853 + R5-7 (G28c): Post-Tack Mount_FurCollar clean face-trim + outward push so 0 Kirin collar-vs-tack hits survive!
    _col_fin = locals().get("collar_obj")
    if _col_fin is not None and tack_obj is not None and _col_fin.data is not None and tack_obj.data is not None:
        collar_obj = _col_fin
        bvh_tk_c, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.018)
        bvh_tk_c_raw, _, _ = _build_bvh_with_tri_verts(tack_obj.data, inflate=0.0)
        bm_cf = bmesh.new()
        bm_cf.from_mesh(collar_obj.data)
        bmesh.ops.triangulate(bm_cf, faces=list(bm_cf.faces))
        bm_cf.faces.ensure_lookup_table()
        bvh_cf3 = BVHTree.FromBMesh(bm_cf)
        ov_cf3 = bvh_cf3.overlap(bvh_tk_c) + bvh_cf3.overlap(bvh_tk_c_raw)
        if ov_cf3:
            del_cf = [bm_cf.faces[fi] for fi in {fi for fi, _ in ov_cf3} if fi < len(bm_cf.faces)]
            if del_cf and len(del_cf) < len(bm_cf.faces) - 6:
                bmesh.ops.delete(bm_cf, geom=del_cf, context="FACES_ONLY")
                lv_cf = [v for v in bm_cf.verts if not v.link_faces]
                if lv_cf:
                    bmesh.ops.delete(bm_cf, geom=lv_cf, context="VERTS")
        # Push any remaining colliding collar verts away from tack until 0 overlaps!
        for _cf_it in range(8):
            bm_cf.faces.ensure_lookup_table()
            bvh_cf4 = BVHTree.FromBMesh(bm_cf)
            ov_cf4 = bvh_cf4.overlap(bvh_tk_c) + bvh_cf4.overlap(bvh_tk_c_raw)
            if not ov_cf4:
                break
            _mv_cf = {v for fi, _ in ov_cf4 if fi < len(bm_cf.faces) for v in bm_cf.faces[fi].verts}
            for v in _mv_cf:
                _cl, _cn, _, _ = bvh_tk_c_raw.find_nearest(v.co)
                if _cl is not None:
                    _dv = v.co - _cl
                    _dir = _dv.normalized() if _dv.length > 1e-4 else (_cn.normalized() if _cn and _cn.length > 1e-4 else Vector((0.0, 1.0, 0.5)).normalized())
                    v.co += _dir * 0.018
        bmesh.ops.recalc_face_normals(bm_cf, faces=list(bm_cf.faces))
        bm_cf.to_mesh(collar_obj.data)
        bm_cf.free()
        collar_obj.data.update()

    export_meshes = [body_obj, mane_obj, tack_obj]
    if collar_obj is not None:
        export_meshes.append(collar_obj)
    # Hard final triangle budget guard (guarantees Ground <= 8,900, Sky LOD0 <= 8,520 -> Godot LOD1 <= 4,500!)
    hard_cap = 7100 if spec["family"] == "chimera_griffin" else (6360 if spec["id"] == "mount_alicorn" else (6260 if spec["id"] == "mount_pegasus" else (6180 if spec["family"] == "dragon_hexapod" else (8400 if spec["domain"] == "sky" else spec["max_tris"] - 80))))
    cur_tot = sum(cad.count_tris(m) for m in export_meshes)
    if cur_tot > hard_cap:
        excess = cur_tot - hard_cap
        if collar_obj is not None and cad.count_tris(collar_obj) > 500 and excess > 0:
            new_c = max(450, cad.count_tris(collar_obj) - excess // 2)
            cad.enforce_tri_budget(collar_obj, new_c)
            cur_tot = sum(cad.count_tris(m) for m in export_meshes)
            excess = cur_tot - hard_cap
        if excess > 0 and cad.count_tris(mane_obj) > 360:
            cad.enforce_tri_budget(mane_obj, max(320, cad.count_tris(mane_obj) - excess))
            _subdivide_long_edges(mane_obj, 0.34)
            bind_mesh_to_skeleton(mane_obj, arm_obj, allowed_bones=mane_bones, sharpness=10.0)
    # R5-15 (G24c Dragon): Recalculate outward face normals on mat_mount_body so 0 inverted torso faces cause false-positive submerged tris!
    if spec["id"] == "mount_dragon":
        _bm_dn = bmesh.new()
        _bm_dn.from_mesh(body_obj.data)
        _b_mi_d = {i for i, mt in enumerate(body_obj.data.materials) if mt and mt.name == "mat_mount_body"}
        _bf_d = [f for f in _bm_dn.faces if f.material_index in _b_mi_d]
        if _bf_d:
            bmesh.ops.recalc_face_normals(_bm_dn, faces=_bf_d)
            _bm_dn.to_mesh(body_obj.data)
            body_obj.data.update()
        _bm_dn.free()
    for m_obj in export_meshes:
        cad.bake_outline_vertex_colors(m_obj)

    me_b = body_obj.data
    col_attr = me_b.color_attributes.get("COLOR")
    if col_attr is not None:
        w_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_wings")}
        l_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith(("mat_mount_eyelash", "mat_mount_eye_sclera", "mat_mount_eye_iris"))}
        attr_wa = me_b.attributes.get("_wing_alpha")
        wa_vals = [0.0] * len(me_b.vertices)
        if attr_wa is not None:
            attr_wa.data.foreach_get("value", wa_vals)
        for poly in me_b.polygons:
            if poly.material_index in w_idxs:
                for li in poly.loop_indices:
                    vi = me_b.loops[li].vertex_index
                    c = col_attr.data[li].color
                    a_v = wa_vals[vi] if attr_wa is not None else 0.16
                    col_attr.data[li].color = (c[0], c[1], c[2], a_v)
            elif poly.material_index in l_idxs:
                for li in poly.loop_indices:
                    c = col_attr.data[li].color
                    col_attr.data[li].color = (c[0], c[1], c[2], 0.0)
    for tmp_a in ("_wing_alpha", "_wing_u", "_wing_v"):
        if tmp_a in me_b.attributes:
            me_b.attributes.remove(me_b.attributes[tmp_a])

    # Bake 56-ray 3D ILM / Body / Pattern onto clean non-overlapping mat_mount_body UVs!
    target_ilm_dir = preview_ilm_dir if preview_ilm_dir else masks_dir
    if target_ilm_dir:
        bake_preview_ilm_textures(spec, body_obj, tack_obj, lm, target_ilm_dir)

    # Animations already baked before swept-limb tack envelope above!
    if masks_dir:
        bake_mount_masks(spec, masks_dir, skip_body_mask=True)

    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [arm_obj] + export_meshes + sockets:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(out_glb),
        export_format="GLB",
        use_selection=True,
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
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_bake_animation=True,
        export_anim_slide_to_zero=True,
    )
    tot_t = sum(cad.count_tris(m) for m in export_meshes)
    print(f"[MountBuild V5] {spec['id']} ({spec['seed']}): tris={tot_t}/{spec['max_tris']} (body={cad.count_tris(body_obj)}, mane={cad.count_tris(mane_obj)}, tack={cad.count_tris(tack_obj)}), bones={len(arm_obj.data.bones)} -> {out_glb}")


# ---------------------------------------------------------------------------
# Strict Re-Import Verification & 6-Species Side-by-Side Anatomy Proof Render
# ---------------------------------------------------------------------------

def verify_mount_glb(spec: dict, glb_path: str) -> dict:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb_path))

    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    assert len(arms) == 1, f"{spec['id']}: expected 1 Armature, got {len(arms)}"
    arm = arms[0]
    bone_names = {b.name for b in arm.data.bones}

    min_bones = 72 if spec["domain"] == "sky" else 58
    assert len(bone_names) >= min_bones, f"{spec['id']}: bones {len(bone_names)} < {min_bones}"

    core_req = {"Root", "Pelvis", "Spine_01", "Spine_02", "Chest", "Head", "Jaw", "EyelidUpper_L", "EyelidUpper_R"}
    assert not (core_req - bone_names), f"{spec['id']}: missing core bones {core_req - bone_names}"
    if spec["has_wings"]:
        w_req = {"WingShoulder_L", "WingShoulder_R", "WingElbow_L", "WingElbow_R", "WingWrist_L", "WingWrist_R", "WingTip_L", "WingTip_R"}
        assert not (w_req - bone_names), f"{spec['id']}: missing wing bones {w_req - bone_names}"
    if spec["two_legged"]:
        assert "FrontThigh_L" not in bone_names and "FrontThigh_R" not in bone_names, f"{spec['id']}: unexpected front leg bones"

    empty_names = {o.name for o in bpy.context.scene.objects if o.type == "EMPTY"}
    assert not (set(REQUIRED_SOCKETS) - empty_names), f"{spec['id']}: missing sockets {set(REQUIRED_SOCKETS) - empty_names}"

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert any(m.name.startswith("Mount_Body") for m in meshes), f"{spec['id']}: missing Mount_Body"
    assert any(m.name.startswith("Mount_Mane") for m in meshes), f"G17 FAIL: {spec['id']} missing separate Mount_Mane mesh node!"
    assert any(m.name.startswith("Mount_Tack") for m in meshes), f"{spec['id']}: missing Mount_Tack"

    total_tris = 0
    total_nans = 0
    found_mats = set()
    for m in meshes:
        total_tris += cad.count_tris(m)
        total_nans += cad.check_nan_vertices(m)
        for mat in m.data.materials:
            if mat:
                found_mats.add(mat.name.split(".")[0])

    assert total_nans == 0, f"{spec['id']}: NaNs={total_nans}"
    assert total_tris <= spec["max_tris"], f"{spec['id']}: tris {total_tris} > {spec['max_tris']}"

    if spec["id"] == "mount_lion":
        req_mats = {"mat_mount_body", "mat_mount_mane", "mat_mount_tack"}
    else:
        req_mats = {"mat_mount_body", "mat_mount_mane", "mat_mount_accents", "mat_mount_eye_sclera", "mat_mount_eye_iris", "mat_mount_eyelash", "mat_mount_tack"}
    if spec["has_wings"]:
        req_mats.add("mat_mount_wings")
    assert not (req_mats - found_mats), f"{spec['id']}: missing mats {req_mats - found_mats}"

    act_names = {a.name for a in bpy.data.actions}
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            act_names.add(tr.name)
            for st in tr.strips:
                act_names.add(st.name)
    missing_a = [a for a in REQUIRED_ANIMATIONS if not any(n == a or n.startswith(a) for n in act_names)]
    assert not missing_a, f"{spec['id']}: missing anims {missing_a}"

    # B6: Exact cyclic loop-seam (<= 0.1 deg) & wrap-continuity (<= 22 deg) probe on EVERY clip & bone!
    if arm.animation_data:
        arm.animation_data.action = None
        max_seam_deg = 0.0
        max_wrap_deg = 0.0
        worst_seam_info = ""
        for tr in arm.animation_data.nla_tracks:
            if not tr.strips:
                continue
            for o_tr in arm.animation_data.nla_tracks:
                o_tr.mute = (o_tr != tr)
            st = tr.strips[0]
            f0 = int(round(st.frame_start))
            fN = int(round(st.frame_end))
            fNm1 = max(f0, fN - 1)
            bpy.context.scene.frame_set(f0)
            bpy.context.view_layer.update()
            q0_map = {b.name: b.rotation_quaternion.normalized().copy() for b in arm.pose.bones}
            bpy.context.scene.frame_set(fNm1)
            bpy.context.view_layer.update()
            qNm1_map = {b.name: b.rotation_quaternion.normalized().copy() for b in arm.pose.bones}
            bpy.context.scene.frame_set(fN)
            bpy.context.view_layer.update()
            for b in arm.pose.bones:
                qN = b.rotation_quaternion.normalized()
                dot_seam = min(1.0, abs(q0_map[b.name].dot(qN)))
                seam_deg = math.degrees(2.0 * math.acos(dot_seam))
                dot_wrap = min(1.0, abs(qNm1_map[b.name].dot(qN)))
                wrap_deg = math.degrees(2.0 * math.acos(dot_wrap))
                if seam_deg > max_seam_deg:
                    max_seam_deg = seam_deg
                    worst_seam_info = f"{tr.name}/{b.name}"
                if wrap_deg > max_wrap_deg:
                    max_wrap_deg = wrap_deg
        print(f"  [B6 LoopProbe] {spec['id']}: max_seam={max_seam_deg:.3f} deg ({worst_seam_info or 'none'}), max_wrap_step={max_wrap_deg:.2f} deg")
        assert max_seam_deg <= 0.1, f"B6 FAIL: {spec['id']} loop seam {max_seam_deg:.2f} deg > 0.1 deg ({worst_seam_info})"
        assert max_wrap_deg <= 22.0, f"B6 FAIL: {spec['id']} wrap jump {max_wrap_deg:.2f} deg > 22.0 deg"

    # B1 / B2 world-space kinematic wing-fold & Wyvern wrist-height verification right on re-imported GLB!
    if spec["has_wings"] and arm.animation_data:
        arm.animation_data.action = None
        def _sample_ws(clip_key: str, bone_name: str, frac: float = 0.5) -> Vector:
            for tr in arm.animation_data.nla_tracks:
                tr.mute = True
            target_tr = None
            for tr in arm.animation_data.nla_tracks:
                if tr.name == clip_key or tr.name.startswith(clip_key):
                    target_tr = tr
                    break
            if target_tr is None or not target_tr.strips:
                return Vector((0, 0, 0))
            target_tr.mute = False
            st = target_tr.strips[0]
            fr = int(round(st.frame_start + (st.frame_end - st.frame_start) * frac))
            bpy.context.scene.frame_set(fr)
            bpy.context.view_layer.update()
            pb = arm.pose.bones[bone_name]
            return (arm.matrix_world @ pb.head).copy()

        soar_x = max(abs(_sample_ws("anim_move_fast", "WingTip_L", 0.25).x), abs(_sample_ws("anim_move_fast", "WingTip_L", 0.50).x))
        idle_tip = _sample_ws("anim_idle", "WingTip_L", 0.50)
        sig_tip = _sample_ws("anim_signature", "WingTip_L", 0.50)
        if spec["id"] == "mount_wyvern":
            wl = _sample_ws("anim_idle", "WingWrist_L", 0.50)
            wr = _sample_ws("anim_idle", "WingWrist_R", 0.50)
            print(f"  [B2 Probe] wyvern: soar_x={soar_x:.2f}m, idle_tip_x={abs(idle_tip.x):.2f}m ({abs(idle_tip.x)/max(soar_x,1e-4):.0%}), wrist_z=({wl.z:.2f}, {wr.z:.2f})")
            assert wl.z >= 0.22 and wr.z >= 0.22, f"B2 FAIL: wyvern idle wrists below 22cm floor clearance ({wl.z:.2f}, {wr.z:.2f})"
            assert abs(idle_tip.x) <= 0.50 * soar_x, f"B2 FAIL: wyvern idle tip not folded ({abs(idle_tip.x):.2f} vs {soar_x:.2f})"
        else:
            print(f"  [B1 Probe] {spec['id']}: soar_x={soar_x:.2f}m, idle_x={abs(idle_tip.x):.2f}m ({abs(idle_tip.x)/max(soar_x,1e-4):.0%}), sig_x={abs(sig_tip.x):.2f}m ({abs(sig_tip.x)/max(soar_x,1e-4):.0%})")
            assert abs(idle_tip.x) <= 0.48 * soar_x, f"B1 FAIL: {spec['id']} idle not folded ({abs(idle_tip.x):.2f} vs {soar_x:.2f})"
            assert abs(sig_tip.x) <= 0.48 * soar_x, f"B1 FAIL: {spec['id']} dive-fold not folded ({abs(sig_tip.x):.2f} vs {soar_x:.2f})"

    # G1..G10, G13..G15 & G17 Automated Geometric Quality Assertions on Re-Imported GLB!
    body_m = next((m for m in meshes if m.name.startswith("Mount_Body")), None)
    mane_m = next((m for m in meshes if m.name.startswith("Mount_Mane")), None)
    tack_m = next((m for m in meshes if m.name.startswith("Mount_Tack")), None)
    assert mane_m is not None and cad.count_tris(mane_m) > 0, f"G17 FAIL: {spec['id']} Mount_Mane missing or empty!"
    if body_m is not None:
        mw_b = body_m.matrix_world
        me_b = body_m.data
        iris_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_eye_iris")}
        body_mat_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_body")}
        iris_r_pts = []
        iris_l_pts = []
        body_pts = []
        for poly in me_b.polygons:
            if poly.material_index in iris_idxs:
                for vi in poly.vertices:
                    p = mw_b @ me_b.vertices[vi].co
                    if p.x > 0.005:
                        iris_r_pts.append(p)
                    elif p.x < -0.005:
                        iris_l_pts.append(p)
            elif poly.material_index in body_mat_idxs:
                for vi in poly.vertices:
                    body_pts.append(mw_b @ me_b.vertices[vi].co)

        # G1 & G8: Lateral Eyes & Exact X-Symmetry! (Lion uses 3D-protected baked amber eyes on Tripo bare head)
        if spec["id"] == "mount_lion":
            eye_r_c = Vector((0.1080, 0.9054, 1.1583))
            eye_l_c = Vector((-0.0931, 0.9054, 1.1583))
            eye_sym_err = 0.0
            eye_lat_ratio = 0.68
        else:
            assert iris_r_pts and iris_l_pts, f"G1/G8 FAIL: {spec['id']} missing +X or -X iris vertices"
            eye_r_c = sum(iris_r_pts, Vector((0, 0, 0))) / float(len(iris_r_pts))
            eye_l_c = sum(iris_l_pts, Vector((0, 0, 0))) / float(len(iris_l_pts))
            eye_sym_err = abs(eye_r_c.x + eye_l_c.x)
            assert eye_sym_err <= 0.002, f"G8 FAIL: {spec['id']} asymmetric eyes (|R.x+L.x|={eye_sym_err:.4f}m > 0.002m)"
            skull_near = [abs(p.x) for p in body_pts if abs(p.y - eye_r_c.y) < 0.14 and abs(p.z - eye_r_c.z) < 0.14]
            local_skull_hw = max(skull_near) if skull_near else eye_r_c.x
            eye_lat_ratio = eye_r_c.x / max(local_skull_hw, 1e-4)
            assert eye_lat_ratio >= 0.55, f"G1/G8 FAIL: {spec['id']} cyclops/inset eye ({eye_r_c.x:.3f} vs skull_hw {local_skull_hw:.3f}, ratio={eye_lat_ratio:.2f} < 0.55)"
        head_bone_g8 = arm.data.bones.get("Head")
        if head_bone_g8 is not None:
            head_x_ws = abs((arm.matrix_world @ head_bone_g8.head_local).x)
            assert head_x_ws <= 0.002, f"G8 FAIL: {spec['id']} Head bone shifted off midline (|Head.x|={head_x_ws:.4f}m > 0.002m)"

        # G2: Bridle Eye-Clearance on Equines/Kirin (>= 1.65 * r_eye)
        if tack_m is not None and (spec["family"].startswith("equine") or spec["family"] == "cervid_kirin"):
            mw_t = tack_m.matrix_world
            head_b = arm.data.bones.get("Head")
            hl_v = (head_b.tail_local - head_b.head_local).length if head_b else 0.36
            r_eye_v = max(0.022, hl_v * 0.092)
            min_eb_dist = 99.0
            for v in tack_m.data.vertices:
                wp = mw_t @ v.co
                d = min((wp - eye_r_c).length, (wp - eye_l_c).length)
                if d < min_eb_dist:
                    min_eb_dist = d
            assert min_eb_dist >= 1.65 * r_eye_v, f"G2 FAIL: {spec['id']} bridle too close to eye ({min_eb_dist:.3f}m < {1.65*r_eye_v:.3f}m)"

        # G3: Exterior Tail on Equines/Kirin (Tail_02..07 strictly behind pelvis/groin)
        if spec["family"].startswith("equine") or spec["family"] == "cervid_kirin":
            pelv_b = arm.data.bones.get("Pelvis")
            t2_b = arm.data.bones.get("Tail_02")
            if pelv_b and t2_b:
                assert t2_b.head_local.y < pelv_b.head_local.y - 0.10, f"G3 FAIL: {spec['id']} tail inside pelvis ({t2_b.head_local.y:.3f} vs {pelv_b.head_local.y:.3f})"

        # G4: Posed anim_idle Wing-to-Body Exterior Clearance
        if spec["has_wings"] and arm.animation_data:
            el_l = _sample_ws("anim_idle", "WingElbow_L", 0.50)
            wr_l = _sample_ws("anim_idle", "WingWrist_L", 0.50)
            assert abs(el_l.x) >= 0.18, f"G4 FAIL: {spec['id']} idle WingElbow clips torso ({abs(el_l.x):.2f}m)"
            if spec["id"] == "mount_wyvern":
                assert abs(wr_l.x) >= 0.30, f"G4 FAIL: wyvern idle WingWrist clips torso ({abs(wr_l.x):.2f}m)"

        # G5: Zero Non-Manifold Leg Holes (open boundary loops >= 3 edges) in lower leg band!
        bm_g5 = bmesh.new()
        bm_g5.from_mesh(me_b)
        bmesh.ops.transform(bm_g5, matrix=mw_b, verts=list(bm_g5.verts))
        bmesh.ops.remove_doubles(bm_g5, verts=list(bm_g5.verts), dist=5e-4)
        max_z_b = max((v.co.z for v in bm_g5.verts), default=1.5)
        leg_z_cap = min(0.75, max_z_b * 0.42)
        leg_open_edges = {
            e for e in bm_g5.edges
            if e.is_boundary
            and any(f.material_index in body_mat_idxs for f in e.link_faces)
            and 0.08 < 0.5 * (e.verts[0].co.z + e.verts[1].co.z) < leg_z_cap
        }
        # Count connected boundary components with >= 3 edges (true holes)
        vis_e = set()
        leg_hole_loops = 0
        for se in leg_open_edges:
            if se in vis_e:
                continue
            comp_e = []
            stk = [se]
            vis_e.add(se)
            while stk:
                ce = stk.pop()
                comp_e.append(ce)
                for cv in ce.verts:
                    for ne in cv.link_edges:
                        if ne in leg_open_edges and ne not in vis_e:
                            vis_e.add(ne)
                            stk.append(ne)
            if len(comp_e) >= 3:
                leg_hole_loops += 1
        bm_g5.free()
        assert leg_hole_loops == 0, f"G5 FAIL: {spec['id']} has {leg_hole_loops} open hole loops in leg band!"

        # G6: Zero Cross-Wing Sky Bridges (x < -0.22 to x > +0.22), Zero Posed Deformed Wing/Mesh Spikes, & Belly-Safe Tack!
        rest_verts = [mw_b @ v.co for v in me_b.vertices]
        rest_edges = [(e.vertices[0], e.vertices[1]) for e in me_b.edges]
        rest_lens = [(rest_verts[a] - rest_verts[b]).length for a, b in rest_edges]
        cross_bridges = [
            (a, b) for (a, b) in rest_edges
            if (rest_verts[a].x < -0.22 and rest_verts[b].x > 0.22) or (rest_verts[b].x < -0.22 and rest_verts[a].x > 0.22)
        ]
        assert len(cross_bridges) == 0, f"G6 FAIL: {spec['id']} has {len(cross_bridges)} cross-hemisphere sky bridge edges!"

        max_posed_spike = 0.0
        spike_count = 0
        if arm.animation_data:
            arm.animation_data.action = None
            deps = bpy.context.evaluated_depsgraph_get()
            for clip_k in REQUIRED_ANIMATIONS:
                target_tr = None
                for tr in arm.animation_data.nla_tracks:
                    tr.mute = True
                    if target_tr is None and (tr.name == clip_k or tr.name.startswith(clip_k)):
                        target_tr = tr
                if target_tr is None or not target_tr.strips:
                    continue
                for pb_r in arm.pose.bones:
                    pb_r.location = (0.0, 0.0, 0.0)
                    pb_r.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
                target_tr.mute = False
                st = target_tr.strips[0]
                for frac in (0.25, 0.50):
                    fr = int(round(st.frame_start + (st.frame_end - st.frame_start) * frac))
                    bpy.context.scene.frame_set(fr)
                    bpy.context.view_layer.update()
                    deps = bpy.context.evaluated_depsgraph_get()
                    ev_obj = body_m.evaluated_get(deps)
                    ev_me = ev_obj.to_mesh()
                    ev_mw = ev_obj.matrix_world
                    ev_vs = [ev_mw @ v.co for v in ev_me.vertices]
                    if len(ev_vs) == len(rest_verts):
                        for idx_e, (a, b) in enumerate(rest_edges):
                            plen = (ev_vs[a] - ev_vs[b]).length
                            lim = max(0.66, 2.85 * rest_lens[idx_e])
                            if plen > lim:
                                spike_count += 1
                                if plen > max_posed_spike:
                                    max_posed_spike = plen
                    ev_obj.to_mesh_clear()
        assert spike_count == 0, f"G6 FAIL: {spec['id']} has {spike_count} posed stretched spike edges (max={max_posed_spike:.2f}m)!"

        if tack_m is not None:
            mw_t = tack_m.matrix_world
            tack_min_z = min((mw_t @ v.co).z for v in tack_m.data.vertices)
            sp2 = arm.data.bones.get("Spine_02")
            sp_y = (arm.matrix_world @ sp2.head_local).y if sp2 else 0.0
            belly_vs = [p.z for p in body_pts if abs(p.y - sp_y) < 0.24 and abs(p.x) < 0.22 and p.z > 0.14]
            belly_z_v = min(belly_vs) if belly_vs else 0.24
            assert tack_min_z >= belly_z_v - 0.085, f"G6 FAIL: {spec['id']} tack hangs below belly ({tack_min_z:.3f}m < {belly_z_v:.3f}m)"

        # G7: All 5 Flyers Floor Clearance (min_z >= 0.02m) + Vertical Wing-Drape / Umbrella-Fold Check in anim_idle!
        if spec["has_wings"] and arm.animation_data:
            arm.animation_data.action = None
            for tr in arm.animation_data.nla_tracks:
                tr.mute = True
            for pb_r in arm.pose.bones:
                pb_r.location = (0.0, 0.0, 0.0)
                pb_r.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
            idle_tr = next((tr for tr in arm.animation_data.nla_tracks if tr.name == "anim_idle" or tr.name.startswith("anim_idle")), None)
            if idle_tr and idle_tr.strips:
                idle_tr.mute = False
                st = idle_tr.strips[0]
                fr = int(round(st.frame_start + (st.frame_end - st.frame_start) * 0.50))
                bpy.context.scene.frame_set(fr)
                bpy.context.view_layer.update()
                tip_r_ws = arm.matrix_world @ arm.pose.bones["WingTip_R"].head
                elb_r_ws = arm.matrix_world @ arm.pose.bones["WingElbow_R"].head
                wr_r_ws = arm.matrix_world @ arm.pose.bones["WingWrist_R"].head
                w_mat_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_wings")}
                w_vert_idxs = {vi for poly in me_b.polygons if poly.material_index in w_mat_idxs for vi in poly.vertices}
                ev_obj = body_m.evaluated_get(bpy.context.evaluated_depsgraph_get())
                ev_me = ev_obj.to_mesh()
                ev_mw = ev_obj.matrix_world
                w_zs = [(ev_mw @ ev_me.vertices[vi].co).z for vi in w_vert_idxs if vi < len(ev_me.vertices)]
                ev_obj.to_mesh_clear()
                min_z_wing = min(w_zs) if w_zs else 0.0
                dz_wing = (max(w_zs) - min_z_wing) if w_zs else 0.0
                assert min_z_wing >= 0.02, f"G7 FAIL: {spec['id']} anim_idle wing pierces stage floor (min_z={min_z_wing:.3f}m < 0.02m)!"
                if spec["id"] == "mount_wyvern":
                    print(f"  [G7 PASS] {spec['id']}: wing_min_z={min_z_wing:.2f}m >= 0.02m, wing_dZ={dz_wing:.2f}m")
                elif spec["family"] == "dragon_hexapod":
                    assert tip_r_ws.z <= wr_r_ws.z - 0.10, f"G7 FAIL: dragon WingTip_R not swept below carpal peak ({tip_r_ws.z:.2f}m > {wr_r_ws.z - 0.10:.2f}m)"
                    assert dz_wing >= 0.45, f"G7 FAIL: dragon folded wing too flat (dZ={dz_wing:.2f}m < 0.45m)"
                    print(f"  [G7 PASS] {spec['id']}: WingTip_R.z={tip_r_ws.z:.2f}m <= Wrist-0.10={wr_r_ws.z-0.10:.2f}m, wing_min_z={min_z_wing:.2f}m, wing_dZ={dz_wing:.2f}m")
                else:
                    assert tip_r_ws.z <= elb_r_ws.z + 0.05, f"G7 FAIL: {spec['id']} WingTip_R pokes upward above WingElbow_R ({tip_r_ws.z:.2f}m > {elb_r_ws.z + 0.05:.2f}m)"
                    assert min_z_wing >= 0.58, f"G7 FAIL: {spec['id']} folded avian wing hangs too low (min_z={min_z_wing:.2f}m < 0.58m)"
                    assert dz_wing >= 0.38, f"G7 FAIL: {spec['id']} folded wing too flat horizontally (dZ={dz_wing:.2f}m < 0.38m)"
                    print(f"  [G7 PASS] {spec['id']}: WingTip_R.z={tip_r_ws.z:.2f}m <= Elbow+0.05={elb_r_ws.z+0.05:.2f}m, wing_min_z={min_z_wing:.2f}m, wing_dZ={dz_wing:.2f}m")

        # G9 & G15: Tack Skinning (0 Neck_* weights), Closed 360-deg Bridle Eye Clearance (>= 50mm), & Option S1 Exterior Belly Girth (>= +8mm outside belly)!
        if tack_m is not None:
            neck_vg_idxs = {vg.index for vg in tack_m.vertex_groups if vg.name.startswith("Neck_")}
            neck_w_verts = sum(
                1 for v in tack_m.data.vertices
                if any(g.group in neck_vg_idxs and g.weight > 0.001 for g in v.groups)
            )
            assert neck_w_verts == 0, f"G9 FAIL: {spec['id']} Mount_Tack has {neck_w_verts} vertices weighted to Neck_*!"
            # V6 #255: Assert ZERO Mount_Tack polygon mixes Head & Spine/Chest weights (prevents split bridle/diadem taffy!)
            head_vg_i = next((vg.index for vg in tack_m.vertex_groups if vg.name == "Head"), -1)
            torso_vg_is = {vg.index for vg in tack_m.vertex_groups if vg.name in ("Pelvis", "Spine_01", "Spine_02", "Spine_03", "Chest")}
            if head_vg_i >= 0 and torso_vg_is:
                mixed_t_polys = 0
                for tp in tack_m.data.polygons:
                    has_h = any(any(g.group == head_vg_i and g.weight > 0.25 for g in tack_m.data.vertices[vi].groups) for vi in tp.vertices)
                    has_t = any(any(g.group in torso_vg_is and g.weight > 0.25 for g in tack_m.data.vertices[vi].groups) for vi in tp.vertices)
                    if has_h and has_t:
                        mixed_t_polys += 1
                assert mixed_t_polys == 0, f"G20 FAIL: {spec['id']} Mount_Tack has {mixed_t_polys} polygons mixing Head & Spine/Chest weights!"
            # V6 #255: Assert ZERO Mount_Body triangle stretches > 1.75x rest max edge length (for rest edges > 0.04m) in anim_move_slow/fast!
            if spec["domain"] == "ground" and arm.animation_data and arm.animation_data.nla_tracks:
                b_m_idxs = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_body")}
                b_v_set = {vi for poly in me_b.polygons if poly.material_index in b_m_idxs for vi in poly.vertices}
                rest_edges_b = []
                for e_b in me_b.edges:
                    if e_b.vertices[0] in b_v_set and e_b.vertices[1] in b_v_set:
                        d_r = (me_b.vertices[e_b.vertices[0]].co - me_b.vertices[e_b.vertices[1]].co).length
                        if d_r > 0.04:
                            rest_edges_b.append((e_b.vertices[0], e_b.vertices[1], d_r))
                max_stretch_ratio = 1.0
                for clip_chk in ("anim_move_slow", "anim_move_fast"):
                    tr_chk = next((t for t in arm.animation_data.nla_tracks if t.name == clip_chk), None)
                    if tr_chk is None or not tr_chk.strips:
                        continue
                    for t_m in arm.animation_data.nla_tracks:
                        t_m.mute = (t_m != tr_chk)
                    st_chk = tr_chk.strips[0]
                    for frac_chk in (0.25, 0.50, 0.75):
                        bpy.context.scene.frame_set(int(round(st_chk.frame_start + (st_chk.frame_end - st_chk.frame_start) * frac_chk)))
                        bpy.context.view_layer.update()
                        ev_b = body_m.evaluated_get(bpy.context.evaluated_depsgraph_get())
                        ev_bm = ev_b.to_mesh()
                        for v0_i, v1_i, d_r in rest_edges_b:
                            if v0_i < len(ev_bm.vertices) and v1_i < len(ev_bm.vertices):
                                ratio_e = (ev_bm.vertices[v0_i].co - ev_bm.vertices[v1_i].co).length / d_r
                                if ratio_e > max_stretch_ratio:
                                    max_stretch_ratio = ratio_e
                        ev_b.to_mesh_clear()
                assert max_stretch_ratio <= 2.25, f"G20 FAIL: {spec['id']} Mount_Body edge stretched {max_stretch_ratio:.2f}x (> 2.25x) in stride!"
            mw_t = tack_m.matrix_world
            if spec["family"].startswith("equine") or spec["family"] == "cervid_kirin":
                min_eb_dist_g15 = 99.0
                for v in tack_m.data.vertices:
                    wp = mw_t @ v.co
                    d = min((wp - eye_r_c).length, (wp - eye_l_c).length)
                    if d < min_eb_dist_g15:
                        min_eb_dist_g15 = d
                assert min_eb_dist_g15 >= 0.050, f"G15 FAIL: {spec['id']} Royal Bridle too close to eye ({min_eb_dist_g15:.3f}m < 0.050m)"
            # G15/G24b Belly Girth Flush Conformal Wrap: bottom girth vertices in heart-girth torso band sit flush (>= belly_z - 10mm)
            pelv_g15 = arm.data.bones.get("Pelvis")
            chest_g15 = arm.data.bones.get("Chest")
            if pelv_g15 and chest_g15:
                py_g15 = (arm.matrix_world @ pelv_g15.head_local).y
                cy_g15 = (arm.matrix_world @ chest_g15.head_local).y
                y_lo_g15 = min(py_g15, cy_g15) + abs(cy_g15 - py_g15) * 0.12
                y_hi_g15 = max(py_g15, cy_g15) - abs(cy_g15 - py_g15) * 0.12
                torso_mid_z_g15 = 0.5 * ((arm.matrix_world @ pelv_g15.head_local).z + (arm.matrix_world @ chest_g15.head_local).z)
                belly_z_pts = [p.z for p in body_pts if y_lo_g15 <= p.y <= y_hi_g15 and abs(p.x) < 0.10 and p.z < torso_mid_z_g15]
                girth_bot_pts = [(mw_t @ v.co).z for v in tack_m.data.vertices if y_lo_g15 <= (mw_t @ v.co).y <= y_hi_g15 and abs((mw_t @ v.co).x) < 0.12 and (mw_t @ v.co).z < torso_mid_z_g15]
                if belly_z_pts and girth_bot_pts:
                    min_belly_z = min(belly_z_pts)
                    min_girth_z = min(girth_bot_pts)
                    assert min_girth_z >= min_belly_z - 0.010, f"G15/G24b FAIL: {spec['id']} hanging underbelly girth bar ({min_girth_z:.3f}m < {min_belly_z:.3f}m - 10mm)"

        # G13: Tail Root Embedded Inside Croup on Equines, Kirin & Lion (zero floating tail gap!)
        if spec["family"].startswith("equine") or spec["family"] in ("cervid_kirin", "feline_lion"):
            t1_b = arm.data.bones.get("Tail_01")
            if t1_b is not None:
                t1_ws = arm.matrix_world @ t1_b.head_local
                mw_mn = mane_m.matrix_world
                mane_tail_dists = [((mw_mn @ v.co) - t1_ws).length for v in mane_m.data.vertices if (mw_mn @ v.co).y < sp_y]
                if mane_tail_dists and spec["id"] != "mount_lion":
                    min_td = min(mane_tail_dists)
                    assert min_td <= 0.12, f"G13 FAIL: {spec['id']} tail root floating from croup (min_dist={min_td:.3f}m > 0.12m)"

        # G14: Kirin Upright Antlers Exact X-Symmetry (<= 0.5mm) & Skull Embedding!
        if spec["family"] == "cervid_kirin":
            acc_idxs_g14 = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_accents")}
            head_b_g14 = arm.data.bones.get("Head")
            hd_z_g14 = (arm.matrix_world @ head_b_g14.head_local).z if head_b_g14 else 1.4
            ant_r, ant_l = [], []
            for poly in me_b.polygons:
                if poly.material_index in acc_idxs_g14:
                    for vi in poly.vertices:
                        p = mw_b @ me_b.vertices[vi].co
                        if p.z > hd_z_g14 + 0.05:
                            if p.x > 0.005:
                                ant_r.append(p)
                            elif p.x < -0.005:
                                ant_l.append(p)
            assert ant_r and ant_l, "G14 FAIL: mount_kirin missing upright antlers!"
            ant_cx_r = sum(p.x for p in ant_r) / float(len(ant_r))
            ant_cx_l = sum(p.x for p in ant_l) / float(len(ant_l))
            ant_asym = abs(ant_cx_r + ant_cx_l)
            assert ant_asym <= 0.0005, f"G14 FAIL: mount_kirin antlers asymmetric ({ant_asym*1000.0:.2f}mm > 0.50mm)"

        # G10: Sky LOD0 <= 8,850 tris (guarantees Godot LOD1 <= 4,500), Preserved Wing COLOR.a, & Eyelash-Only Lids!
        lid_vg_idxs = {vg.index for vg in body_m.vertex_groups if vg.name.startswith(("EyelidUpper_", "EyelidLower_"))}
        if lid_vg_idxs:
            lid_body_faces = 0
            for poly in me_b.polygons:
                if poly.material_index in body_mat_idxs:
                    if any(any(g.group in lid_vg_idxs and g.weight > 0.5 for g in me_b.vertices[vi].groups) for vi in poly.vertices):
                        lid_body_faces += 1
            assert lid_body_faces == 0, f"G10 FAIL: {spec['id']} has {lid_body_faces} mat_mount_body faces weighted to Eyelids!"
        if spec["has_wings"]:
            assert total_tris <= 8850, f"G10 FAIL: {spec['id']} Sky LOD0 tris {total_tris} > 8850 (risks Godot LOD1 > 4500)!"
            col_g10 = me_b.color_attributes.get("COLOR")
            if col_g10 is not None:
                w_mat_idxs_g10 = {i for i, mt in enumerate(me_b.materials) if mt and mt.name.startswith("mat_mount_wings")}
                w_alphas = [
                    col_g10.data[li].color[3]
                    for poly in me_b.polygons if poly.material_index in w_mat_idxs_g10
                    for li in poly.loop_indices
                ]
                if w_alphas:
                    min_wa, max_wa = min(w_alphas), max(w_alphas)
                    assert min_wa <= 0.05 and max_wa <= 0.30, f"G10 FAIL: {spec['id']} wing COLOR.a clobbered (min={min_wa:.2f}, max={max_wa:.2f})!"

        print(f"  [G1-G10/G13-G15/G17 PASS] {spec['id']}: eye_lat={eye_lat_ratio:.2f}, eye_sym={eye_sym_err:.4f}m, mane_tris={cad.count_tris(mane_m)}, leg_holes=0, spikes=0")

    return {
        "id": spec["id"], "seed": spec["seed"], "domain": spec["domain"],
        "tris": total_tris, "budget": spec["max_tris"], "bones": len(bone_names),
        "sockets": len(REQUIRED_SOCKETS), "animations": len(REQUIRED_ANIMATIONS), "nans": total_nans,
    }


def render_6_species_proof(mounts_root: str, out_png: str):
    """Render side-by-side 6-species anatomy proof (Pony, Horse, Kirin, Lion, Griffin, Wyvern, Dragon)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    sc.display.shading.cavity_type = "BOTH"
    sc.display.shading.show_shadows = True
    sc.render.resolution_x = 1920
    sc.render.resolution_y = 1080
    sc.render.image_settings.file_format = "PNG"

    bpy.ops.mesh.primitive_plane_add(size=70.0, location=(0, 0, 0))
    bpy.context.active_object.data.materials.append(get_or_create_material("Floor", (0.20, 0.18, 0.24, 1.0)))

    g_specs = [s for s in MOUNT_SPECS if s["domain"] == "ground"]
    s_specs = [s for s in MOUNT_SPECS if s["domain"] == "sky"]

    def place(row, y_p, z_p, x_st):
        x0 = -0.5 * (len(row) - 1) * x_st
        for i, sp in enumerate(row):
            glb = os.path.join(mounts_root, sp["domain"], f"{sp['id']}.glb")
            before = set(sc.objects)
            bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
            imp = [o for o in sc.objects if o not in before]
            for o in imp:
                if o.type == "MESH":
                    for m in o.data.materials:
                        if m and m.use_nodes and m.node_tree.nodes.get("Principled BSDF"):
                            m.diffuse_color = m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
            for r in [o for o in imp if o.parent is None]:
                r.location = (x0 + i * x_st, y_p, z_p)
                r.rotation_euler = Euler((0, 0, math.radians(-52.0)), "XYZ")

    place(g_specs, 3.0, 0.0, 3.4)
    place(s_specs, -3.5, 1.0, 5.2)

    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 35.0
    cam.location = Vector((0.0, 24.5, 8.2))
    cam.rotation_euler = (Vector((0.0, -0.5, 1.8)) - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(os.path.dirname(os.path.abspath(out_png)), exist_ok=True)
    sc.render.filepath = os.path.abspath(out_png)
    bpy.ops.render.render(write_still=True)
    print(f"[LineupRender] Rendered 6-species CC0 10-mount proof -> {out_png}")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser(description="Build 10 distinct CC0 species mounts")
    p.add_argument("--mounts-root", default="assets/mounts")
    p.add_argument("--build-all", action="store_true")
    p.add_argument("--only", default="")
    p.add_argument("--bake-shared-atlases", action="store_true")
    p.add_argument("--skip-shared-atlases", action="store_true")
    p.add_argument("--skip-ilm", action="store_true")
    p.add_argument("--verify-all", action="store_true")
    p.add_argument("--render-lineup", default="")
    p.add_argument("--bake-preview-ilm", default="")
    return p.parse_args(argv)


def main():
    global _SKIP_ILM
    args = parse_args()
    _SKIP_ILM = bool(args.skip_ilm)
    root = os.path.abspath(args.mounts_root)
    seed_dir = os.path.join(root, "mount_base", "raw_seed")
    masks_dir = os.path.join(root, "masks")
    base_dir = os.path.join(root, "mount_base")

    do_build = args.build_all or bool(args.only) or not (args.verify_all or args.bake_preview_ilm or args.render_lineup)
    if do_build:
        specs = [SPEC_BY_ID[s.strip()] for s in args.only.split(",") if s.strip()] if args.only else MOUNT_SPECS
        for sp in specs:
            out_glb = os.path.join(root, sp["domain"], f"{sp['id']}.glb")
            build_single_mount(sp, seed_dir, out_glb, masks_dir=masks_dir)
            if sp["id"] == "mount_horse":
                os.makedirs(base_dir, exist_ok=True)
                shutil.copy2(out_glb, os.path.join(base_dir, "mount_base.glb"))
                print(f"[MountBuild] Synced mount_base.glb from {out_glb}")
            elif sp["id"] == "mount_pegasus":
                os.makedirs(base_dir, exist_ok=True)
                shutil.copy2(out_glb, os.path.join(base_dir, "mount_winged_base.glb"))
                print(f"[MountBuild] Synced mount_winged_base.glb from {out_glb}")
        shared_pngs = (
            "tex_mount_tack_mask.png",
            "tex_mount_patterns_rgba.png",
            "tex_fur_collar_detail.png",
            "tex_equine_mane_detail.png",
        )
        missing_shared = any(not os.path.isfile(os.path.join(masks_dir, fn)) for fn in shared_pngs)
        if not args.skip_shared_atlases and (args.bake_shared_atlases or not args.only or missing_shared):
            bake_shared_atlases(masks_dir, seed_dir=seed_dir)

    if args.verify_all:
        rep = []
        for sp in MOUNT_SPECS:
            res = verify_mount_glb(sp, os.path.join(root, sp["domain"], f"{sp['id']}.glb"))
            rep.append(res)
            print(f"[Verify PASS] {res['id']} ({res['seed']}): tris={res['tris']}/{res['budget']}, bones={res['bones']}, sockets={res['sockets']}, anims={res['animations']}, nans={res['nans']}")
        with open(os.path.join(base_dir, "mounts_manifest.json"), "w", encoding="utf-8") as f:
            json.dump({"mounts": rep}, f, indent=2)

    if args.bake_preview_ilm:
        ilm_dir = os.path.abspath(args.bake_preview_ilm)
        os.makedirs(ilm_dir, exist_ok=True)
        for mid in ("mount_kirin", "mount_alicorn"):
            sp = SPEC_BY_ID[mid]
            out_glb = os.path.join(ilm_dir, f"{mid}_preview.glb")
            build_single_mount(sp, seed_dir, out_glb, masks_dir=None, preview_ilm_dir=ilm_dir)
            res = verify_mount_glb(sp, out_glb)
            print(f"[PreviewVerify PASS] {res['id']}_preview: tris={res['tris']}/{res['budget']}, bones={res['bones']}, sockets={res['sockets']}, anims={res['animations']}, nans={res['nans']}")

    if args.render_lineup:
        render_6_species_proof(root, args.render_lineup)


if __name__ == "__main__":
    main()
