#!/usr/bin/env python3
"""
tools/blender_mcp/bake_socket_transforms.py

Allowlisted Deterministic Pipeline Script #7:
1. Opens assets/characters/princess_base/base_princess_cage.blend strictly READ-ONLY,
   measures exact bone & anatomical landmark frames (Head/HairRoot, Nose Bridge,
   Forehead Perch, Earlobes, Wrists @ 88% forearm, Ring Finger Proximals @ 45%),
   and bakes exact Godot bone-local transforms into:
     assets/characters/princess_base/socket_transforms.json
2. Builds, rigs (SocketAttachRoot + <=8 deterministic *Dyn_* spring bones),
   bakes UV (flutter), UV2 (3-channel palette), and COLOR_0 (smoothed TBN outline),
   exports, and validates all 50 user-selected Milestone 2 socket items:
     - 10 Layer 6 Hats (assets/characters/garments/layer6_hats/*.glb, <=1400 tris)
     - 8 Crowns & Tiaras (assets/characters/accessories/crowns/*.glb, <=750 tris)
     - 8 Eyewear (assets/characters/accessories/eyewear/*.glb, <=750 tris)
     - 8 Earrings (assets/characters/accessories/earrings/*.glb, <=750 tris)
     - 8 Bracelets (assets/characters/accessories/bracelets/*.glb, <=750 tris)
     - 8 Rings (assets/characters/accessories/rings/*.glb, <=750 tris)
3. Writes data/accessories/manifest_socket_items.json and verifies base_princess.glb
   SHA-256 is untouched.

Usage:
  blender --background --python tools/blender_mcp/bake_socket_transforms.py -- --build-all
"""

import argparse
import hashlib
import json
import math
import os
import struct
import sys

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
import rig_accessory_chain as rac  # noqa: E402
import starbloom_jewels  # noqa: E402

HAT_MAX_TRIS = 1400
ACC_MAX_TRIS = 750
MAX_DYN_BONES = 8
ALLOWED_MATS = ("mat_cloth", "mat_metal", "mat_sheer", "mat_plume")

# Blender (X right, Y front, Z up) -> glTF/Godot (X right, Y up, Z back)
C_BL_TO_GL = Matrix((
    (1.0, 0.0, 0.0, 0.0),
    (0.0, 0.0, 1.0, 0.0),
    (0.0, -1.0, 0.0, 0.0),
    (0.0, 0.0, 0.0, 1.0),
))
C_GL_TO_BL = C_BL_TO_GL.transposed()


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Bake socket transforms & build socket headwear/accessory GLBs")
    parser.add_argument("--build-all", action="store_true", help="Bake socket transforms & build all socket GLBs")
    parser.add_argument("--build-wooden-weapons", action="store_true", help="Bake 16 sockets + build 6 Royal Wooden Training Weapons, Quiver & Armory Rack GLBs")
    parser.add_argument("--bake-only", action="store_true", help="Only bake socket_transforms.json")
    parser.add_argument("--filter", default="", help="Optional comma-separated substring filter on item id for targeted rebuild")
    parser.add_argument("--merge-manifest", action="store_true", help="Merge filtered items into existing manifest_socket_items.json")
    parser.add_argument("--cage-blend", default="assets/characters/princess_base/base_princess_cage.blend")
    parser.add_argument("--project-root", default="")
    return parser.parse_args(argv)


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest().upper()


# ---------------------------------------------------------------------------
# 1. Read-Only Landmark Extraction & Socket Transform Baking
# ---------------------------------------------------------------------------

def _make_frame_from_z_and_y(origin: Vector, z_dir: Vector, y_hint: Vector) -> Matrix:
    """Build right-handed Blender 4x4 matrix with +Z along z_dir and +Y near y_hint."""
    z = z_dir.normalized()
    x = y_hint.cross(z)
    if x.length < 1e-6:
        x = Vector((1.0, 0.0, 0.0)).cross(z)
    x.normalize()
    y = z.cross(x).normalized()
    m = Matrix.Identity(4)
    m[0][0], m[1][0], m[2][0] = x.x, x.y, x.z
    m[0][1], m[1][1], m[2][1] = y.x, y.y, y.z
    m[0][2], m[1][2], m[2][2] = z.x, z.y, z.z
    m.translation = origin
    return m


def _bone_relative_gltf_transform(arm_obj, bone_name: str, target_world_bl: Matrix) -> dict:
    """
    Compute exact Godot bone-local Transform3D for a socket item authored in Blender
    (+X right, +Y front, +Z up) and exported with export_yup=True (+X right, +Y up, -Z front).
    Formula verified against base_princess.glb:
      M_B_gl = C @ M_B_bl
      T_sock_gl = M_B_gl^{-1} @ (C @ M_target_bl @ C^T) = M_B_bl^{-1} @ M_target_bl @ C^T
    Wait: for translation, M_B_bl^{-1} @ t_target_bl is already in bone-local coords!
    Let's verify: (C @ M_B_bl)^{-1} @ (C @ t_target_bl) = M_B_bl^{-1} @ C^{-1} @ C @ t_target_bl = M_B_bl^{-1} @ t_target_bl.
    """
    bone = arm_obj.data.bones.get(bone_name)
    if bone is None:
        raise RuntimeError(f"Missing bone '{bone_name}' in PrincessArmature")
    m_b_bl = arm_obj.matrix_world @ bone.matrix_local
    t_sock_gl = m_b_bl.inverted() @ target_world_bl @ C_GL_TO_BL

    pos = t_sock_gl.translation
    rot3 = t_sock_gl.to_3x3().normalized()
    q = rot3.to_quaternion().normalized()
    eul = rot3.to_euler("YXZ")
    return {
        "bone": bone_name,
        "position": [round(float(pos.x), 6), round(float(pos.y), 6), round(float(pos.z), 6)],
        "quaternion": [round(float(q.x), 6), round(float(q.y), 6), round(float(q.z), 6), round(float(q.w), 6)],
        "euler_deg": [round(math.degrees(eul.x), 3), round(math.degrees(eul.y), 3), round(math.degrees(eul.z), 3)],
        "basis_rows": [
            [round(float(rot3[r][c]), 6) for c in range(3)]
            for r in range(3)
        ],
    }


def extract_landmarks_and_bake_sockets(cage_blend_path: str, out_json_path: str):
    """
    Opens base_princess_cage.blend strictly READ-ONLY, builds the welded cranium BVH
    (reusing rac.load_cranium_reference), measures exact ear/eye/nose/wrist/ring
    landmarks, writes socket_transforms.json, and returns (bvh, center, landmarks).
    """
    bvh, center, head_verts_np = rac.load_cranium_reference(cage_blend_path)

    arm = bpy.data.objects.get("PrincessArmature")
    face = bpy.data.objects.get("Princess_Face")
    body = bpy.data.objects.get("Princess_Body")
    hr = bpy.data.objects.get("HairRoot")
    if not (arm and face and body and hr):
        raise RuntimeError("base_princess_cage.blend missing required objects")

    f_w = np.array([list(face.matrix_world @ v.co) for v in face.data.vertices], dtype=np.float32)
    b_w = np.array([list(body.matrix_world @ v.co) for v in body.data.vertices], dtype=np.float32)

    # 1. Headpiece socket: exact HairRoot frame (aligned with cranium BVH!)
    m_headpiece = hr.matrix_world.copy()
    head_x_center = float(hr.matrix_world.translation.x)

    # 2. Eyewear sockets from Eye_L/Eye_R + Princess_Face nose bridge
    eye_l = arm.matrix_world @ arm.data.bones["Eye_L"].head_local
    eye_r = arm.matrix_world @ arm.data.bones["Eye_R"].head_local
    eye_z = 0.5 * (eye_l.z + eye_r.z)
    eye_half_ipd = 0.5 * abs(eye_r.x - eye_l.x)

    bridge_band = f_w[(np.abs(f_w[:, 0] - head_x_center) < 0.008) & (np.abs(f_w[:, 2] - (eye_z + 0.004)) < 0.008)]
    bridge_y = float(bridge_band[:, 1].max()) if len(bridge_band) else 0.090
    eyewear_origin = Vector((head_x_center, bridge_y + 0.005, eye_z + 0.002))
    m_eyewear_eyes = Matrix.Translation(eyewear_origin)

    # Forehead perch (rests on brow/forehead tilted back -28 deg around X)
    forehead_band = f_w[(np.abs(f_w[:, 0] - head_x_center) < 0.012) & (np.abs(f_w[:, 2] - (eye_z + 0.082)) < 0.010)]
    forehead_y = float(forehead_band[:, 1].max()) if len(forehead_band) else 0.088
    m_eyewear_perched = Matrix.Translation(Vector((head_x_center, forehead_y - 0.004, eye_z + 0.080))) @ Euler(
        (math.radians(-28.0), 0.0, 0.0), "XYZ"
    ).to_matrix().to_4x4()
    m_eyewear_perched_hat = Matrix.Translation(Vector((head_x_center, forehead_y + 0.016, eye_z + 0.098))) @ Euler(
        (math.radians(-22.0), 0.0, 0.0), "XYZ"
    ).to_matrix().to_4x4()

    # 3. Earlobes from Princess_Face (+X = Right, -X = Left)
    ear_r_pts = f_w[(f_w[:, 0] > 0.088) & (f_w[:, 1] < 0.03)]
    if len(ear_r_pts):
        lobe_idx = int(np.argmin(ear_r_pts[:, 2]))
        lobe_r_pt = ear_r_pts[lobe_idx]
        lobe_x = float(lobe_r_pt[0]) + 0.0025
        lobe_y = float(lobe_r_pt[1])
        lobe_z = float(lobe_r_pt[2]) + 0.002
    else:
        lobe_x, lobe_y, lobe_z = 0.092, -0.017, 1.444
    m_ear_r = Matrix.Translation(Vector((head_x_center + abs(lobe_x - head_x_center), lobe_y, lobe_z)))
    m_ear_l = Matrix.Translation(Vector((head_x_center - abs(lobe_x - head_x_center), lobe_y, lobe_z)))

    # 4. Wrists @ 88% down LeftLowerArm->LeftHand and RightLowerArm->RightHand
    def _measure_limb_socket(bn_a: str, bn_b: str, t: float, max_r_probe: float, clear_x: float, clear_y: float):
        pa = arm.matrix_world @ arm.data.bones[bn_a].head_local
        pb = arm.matrix_world @ arm.data.bones[bn_b].head_local
        axis = (pb - pa).normalized()
        ax = np.array([axis.x, axis.y, axis.z], dtype=np.float32)
        pm = pa.lerp(pb, t)
        pm_np = np.array([pm.x, pm.y, pm.z], dtype=np.float32)
        diffs = b_w - pm_np
        proj = diffs @ ax
        perp = diffs - np.outer(proj, ax)
        rad = np.linalg.norm(perp, axis=1)
        mask = (np.abs(proj) < 0.006) & (rad < max_r_probe)
        if mask.any():
            pts = b_w[mask]
            # Exact cross-section flesh centroid projected onto slab plane at pm
            c_raw = pts.mean(axis=0)
            c_plane = c_raw - ((c_raw - pm_np) @ ax) * ax
            origin = Vector((float(c_plane[0]), float(c_plane[1]), float(c_plane[2])))
            diffs_c = pts - c_plane
            proj_c = diffs_c @ ax
            perp_c = diffs_c - np.outer(proj_c, ax)
            rad_c = np.linalg.norm(perp_c, axis=1)
            r_med = float(np.median(rad_c))
            r_p80 = float(np.percentile(rad_c, 80))
            frame = _make_frame_from_z_and_y(origin, axis, Vector((0.0, 0.35, 0.94)).normalized())
            x_dir = np.array([frame[0][0], frame[1][0], frame[2][0]], dtype=np.float32)
            y_dir = np.array([frame[0][1], frame[1][1], frame[2][1]], dtype=np.float32)
            rx_p85 = float(np.percentile(np.abs(perp_c @ x_dir), 85))
            ry_p85 = float(np.percentile(np.abs(perp_c @ y_dir), 85))
            return frame, r_med, r_p80, rx_p85 + clear_x, ry_p85 + clear_y
        frame = _make_frame_from_z_and_y(pm, axis, Vector((0.0, 0.35, 0.94)).normalized())
        fallback = max_r_probe * 0.45
        return frame, fallback, fallback, fallback + clear_x, fallback + clear_y

    m_wrist_l, wrist_r_med, wrist_r_p80, wrist_rx, wrist_ry = _measure_limb_socket(
        "LeftLowerArm", "LeftHand", 0.88, 0.032, 0.0016, 0.0018
    )
    m_wrist_r, _, _, _, _ = _measure_limb_socket(
        "RightLowerArm", "RightHand", 0.88, 0.032, 0.0016, 0.0018
    )
    wrist_inner_r = 0.5 * (wrist_rx + wrist_ry)

    # 5. Ring Finger Proximals @ 45% toward RingIntermediate
    m_ring_l, ring_r_med, ring_r_p80, ring_rx, ring_ry = _measure_limb_socket(
        "LeftRingProximal", "LeftRingIntermediate", 0.45, 0.0115, 0.0010, 0.0010
    )
    m_ring_r, _, _, _, _ = _measure_limb_socket(
        "RightRingProximal", "RightRingIntermediate", 0.45, 0.0115, 0.0010, 0.0010
    )
    ring_inner_r = ring_r_p80 + 0.0010

    # 6. Neck Choker ("Neck" bone) & Collarbone Pendant ("UpperChest" bone) + Full Body BVH for 0-clip necklaces!
    body_verts_bl = [body.matrix_world @ v.co for v in body.data.vertices]
    body_tris_bl = []
    for poly in body.data.polygons:
        pv = poly.vertices
        for k in range(1, len(pv) - 1):
            body_tris_bl.append((pv[0], pv[k], pv[k + 1]))
    body_bvh = BVHTree.FromPolygons(body_verts_bl, body_tris_bl)

    neck_head = arm.matrix_world @ arm.data.bones["Neck"].head_local
    head_head = arm.matrix_world @ arm.data.bones["Head"].head_local
    z_choker = float(0.54 * neck_head.z + 0.46 * head_head.z)
    neck_slice = b_w[(np.abs(b_w[:, 2] - z_choker) < 0.014) & (np.abs(b_w[:, 0] - head_x_center) < 0.075) & (np.abs(b_w[:, 1]) < 0.085)]
    neck_cy = float(neck_slice[:, 1].mean()) if len(neck_slice) else -0.016
    choker_origin = Vector((head_x_center, neck_cy, z_choker))
    m_neck_choker = Matrix.Translation(choker_origin)

    pendant_origin = Vector((head_x_center, 0.0, 1.300))
    m_neck_pendant = Matrix.Translation(pendant_origin)

    def _choker_ring_pt(ang: float, dz: float = 0.0, clear: float = 0.0030) -> Vector:
        """Sample exact neck skin surface at azimuth ang (pi/2 = +Y front, -pi/2 = -Y back) + clear in m_neck_choker local space."""
        zc = z_choker + dz
        rad = Vector((math.cos(ang), math.sin(ang), 0.0))
        orig = Vector((head_x_center, neck_cy, zc)) + rad * 0.14
        hit, nrm, _, _ = body_bvh.ray_cast(orig, -rad, 0.14)
        if hit is not None:
            pw = hit + rad * clear
        else:
            pw = Vector((head_x_center, neck_cy, zc)) + rad * (0.048 + clear)
        return pw - choker_origin

    def _pendant_drape_pt(ang: float, front_drop: float = 0.052, clear: float = 0.0038) -> Vector:
        """
        Sample an anatomical collarbone-draped necklace point at azimuth ang (pi/2 = +Y sternum front,
        0/pi = right/left clavicle shoulder slope, -pi/2 = -Y nape of neck) in m_neck_pendant local space.
        """
        sa = math.sin(ang)  # +1 front sternum .. -1 back nape
        ca = abs(math.cos(ang))  # 1 at left/right clavicles
        front_w = max(0.0, sa)
        back_w = max(0.0, -sa)
        # Smooth anatomical drape height: nape ~1.352, over inner clavicle ~1.338, dipping to 1.302 - front_drop at sternum!
        z_target = 1.340 + 0.012 * (back_w ** 1.2) - (0.038 + front_drop) * (front_w ** 1.45) - 0.004 * (ca ** 2)
        rad = Vector((math.cos(ang), math.sin(ang), 0.0))
        # Cast inward & slightly downward onto trapezius/clavicle/sternum surface
        ray_orig = Vector((head_x_center, neck_cy * (1.0 - 0.5 * front_w), z_target + 0.045 * ca)) + rad * 0.22
        ray_dir = (-rad * 0.22 - Vector((0.0, 0.0, 0.045 * ca))).normalized()
        hit, nrm, _, _ = body_bvh.ray_cast(ray_orig, ray_dir, 0.26)
        eff_clear = clear + 0.0052 * (front_w ** 1.15)
        if hit is not None:
            out_dir = (nrm + rad * 0.65).normalized()
            pw = hit + out_dir * eff_clear
            # Ensure front V-chain bridges smoothly across cleavage hollow & clears Royal Idle chest arch
            if front_w > 0.60 and pw.y < 0.081:
                pw.y = max(pw.y, 0.081)
        else:
            r_fb = 0.056 + 0.036 * front_w
            pw = Vector((head_x_center + math.cos(ang) * r_fb, neck_cy + math.sin(ang) * r_fb, z_target))
        # Push strictly outside body_bvh by >= eff_clear
        loc, bnrm, _, _ = body_bvh.find_nearest(pw)
        if loc is not None and (pw - loc).dot(bnrm) < eff_clear:
            pw = loc + bnrm * eff_clear
        return pw - pendant_origin

    def _measure_palm_weapon_socket(prefix: str) -> Matrix:
        p_hand = arm.matrix_world @ arm.data.bones[f"{prefix}Hand"].head_local
        p_mid = arm.matrix_world @ arm.data.bones[f"{prefix}MiddleProximal"].head_local
        p_idx = arm.matrix_world @ arm.data.bones[f"{prefix}IndexProximal"].head_local
        lit_name = f"{prefix}LittleProximal" if f"{prefix}LittleProximal" in arm.data.bones else f"{prefix}PinkyProximal"
        p_lit = arm.matrix_world @ arm.data.bones[lit_name].head_local
        v_along = (p_mid - p_hand).normalized()
        v_radial = (p_idx - p_lit).normalized()
        cand_n = v_along.cross(v_radial).normalized()
        # In A-pose, palms face downward (-Z in Blender) and dorsal knuckles face upward (+Z)
        v_palmar = cand_n if cand_n.z < 0.0 else -cand_n
        palm_center_probe = (0.5 * (p_idx + p_lit)).lerp(p_hand, 0.24)
        hit_p, _, _, _ = body_bvh.ray_cast(palm_center_probe + v_palmar * 0.045, -v_palmar, 0.065)
        skin_pt = hit_p if hit_p is not None else (palm_center_probe + v_palmar * 0.008)
        grip_origin = skin_pt + v_palmar * 0.0170  # Exact center of 16.5 mm radius wooden grip flush on palm skin!
        z_ax = v_radial
        x_ax = (v_along - z_ax * v_along.dot(z_ax)).normalized()
        y_ax = z_ax.cross(x_ax).normalized()
        x_ax = y_ax.cross(z_ax).normalized()
        m_w = Matrix.Identity(4)
        m_w[0][0], m_w[1][0], m_w[2][0] = x_ax.x, x_ax.y, x_ax.z
        m_w[0][1], m_w[1][1], m_w[2][1] = y_ax.x, y_ax.y, y_ax.z
        m_w[0][2], m_w[1][2], m_w[2][2] = z_ax.x, z_ax.y, z_ax.z
        m_w.translation = grip_origin
        return m_w

    m_weapon_grip_r = _measure_palm_weapon_socket("Right")
    m_weapon_grip_l = _measure_palm_weapon_socket("Left")

    sign_right = 1.0 if (arm.matrix_world @ arm.data.bones["RightHand"].head_local).x >= 0.0 else -1.0
    hips_head = arm.matrix_world @ arm.data.bones["Hips"].head_local
    quiver_probe = Vector((head_x_center + sign_right * 0.214, -0.176, hips_head.z + 0.015))
    loc_q, nrm_q, _, _ = body_bvh.find_nearest(quiver_probe)
    if loc_q is not None and (quiver_probe - loc_q).dot(nrm_q) < 0.095:
        quiver_probe = loc_q + Vector((sign_right * 0.76, -0.65, 0.0)).normalized() * 0.102
    # Cant quiver 28 deg backward (-Y_bl) & 22 deg outward so quiver base & feathered arrows clear flared pleated skirts!
    m_quiver_hip_r = Matrix.Translation(quiver_probe) @ Euler(
        (math.radians(28.0), math.radians(sign_right * 22.0), 0.0), "XYZ"
    ).to_matrix().to_4x4()

    uchest_head = arm.matrix_world @ arm.data.bones["UpperChest"].head_local
    back_probe = Vector((head_x_center, -0.138, uchest_head.z + 0.045))
    loc_b, nrm_b, _, _ = body_bvh.find_nearest(back_probe)
    if loc_b is not None and (back_probe - loc_b).dot(nrm_b) < 0.048:
        back_probe = loc_b + Vector((0.0, -1.0, 0.0)) * 0.052
    m_back_holster = Matrix.Translation(back_probe) @ Euler(
        (math.radians(8.0), math.radians(-26.0 * sign_right), 0.0), "XYZ"
    ).to_matrix().to_4x4()

    sockets = {
        "headpiece": _bone_relative_gltf_transform(arm, "Head", m_headpiece),
        "eyewear_eyes": _bone_relative_gltf_transform(arm, "Head", m_eyewear_eyes),
        "eyewear_perched": _bone_relative_gltf_transform(arm, "Head", m_eyewear_perched),
        "eyewear_perched_hat": _bone_relative_gltf_transform(arm, "Head", m_eyewear_perched_hat),
        "earring_l": _bone_relative_gltf_transform(arm, "Head", m_ear_l),
        "earring_r": _bone_relative_gltf_transform(arm, "Head", m_ear_r),
        "wrist_l": _bone_relative_gltf_transform(arm, "LeftLowerArm", m_wrist_l),
        "wrist_r": _bone_relative_gltf_transform(arm, "RightLowerArm", m_wrist_r),
        "ring_l": _bone_relative_gltf_transform(arm, "LeftRingProximal", m_ring_l),
        "ring_r": _bone_relative_gltf_transform(arm, "RightRingProximal", m_ring_r),
        "neck_choker": _bone_relative_gltf_transform(arm, "Neck", m_neck_choker),
        "neck_pendant": _bone_relative_gltf_transform(arm, "UpperChest", m_neck_pendant),
        "weapon_grip_r": _bone_relative_gltf_transform(arm, "RightHand", m_weapon_grip_r),
        "weapon_grip_l": _bone_relative_gltf_transform(arm, "LeftHand", m_weapon_grip_l),
        "quiver_hip_r": _bone_relative_gltf_transform(arm, "Hips", m_quiver_hip_r),
        "back_holster": _bone_relative_gltf_transform(arm, "UpperChest", m_back_holster),
    }
    sockets["wrist_l"]["inner_radius_m"] = round(wrist_inner_r, 5)
    sockets["wrist_r"]["inner_radius_m"] = round(wrist_inner_r, 5)
    sockets["ring_l"]["inner_radius_m"] = round(ring_inner_r, 5)
    sockets["ring_r"]["inner_radius_m"] = round(ring_inner_r, 5)
    sockets["ring_l"]["midi_offset"] = [0.0, 0.012, 0.0]
    sockets["ring_r"]["midi_offset"] = [0.0, 0.012, 0.0]

    payload = {
        "version": 1,
        "source_cage": "assets/characters/princess_base/base_princess_cage.blend",
        "coordinate_space": "godot_bone_local_yup",
        "measurements": {
            "eye_half_ipd_m": round(eye_half_ipd, 5),
            "wrist_median_radius_m": round(wrist_r_med, 5),
            "wrist_clear_radius_m": round(wrist_inner_r, 5),
            "ring_median_radius_m": round(ring_r_med, 5),
            "ring_clear_radius_m": round(ring_inner_r, 5),
        },
        "sockets": sockets,
    }
    os.makedirs(os.path.dirname(out_json_path), exist_ok=True)
    with open(out_json_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)
    print(f"[Sockets] Baked {len(sockets)} bone-relative sockets -> {out_json_path}")

    landmarks = {
        "eye_half_ipd": max(0.028, eye_half_ipd + 0.008),
        "wrist_r": max(0.016, wrist_inner_r),
        "wrist_rx": max(0.017, wrist_rx),
        "wrist_ry": max(0.015, wrist_ry),
        "ring_r": max(0.0085, ring_inner_r),
        "body_bvh": body_bvh,
        "choker_origin": choker_origin,
        "pendant_origin": pendant_origin,
        "choker_ring_pt": _choker_ring_pt,
        "pendant_drape_pt": _pendant_drape_pt,
    }
    return bvh, center, head_verts_np, landmarks


# ---------------------------------------------------------------------------
# 2. Shared Materials & Mesh Builder / Sculpting Primitives
# ---------------------------------------------------------------------------

def create_canonical_materials():
    """Return tuple of the 4 strictly allowed materials: mat_cloth, mat_metal, mat_sheer, mat_plume."""
    def _mk(name, col, rough, metallic=0.0):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = col
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metallic
        return m

    return (
        _mk("mat_cloth", (0.80, 0.78, 0.78, 1.0), 0.72, 0.0),   # 0
        _mk("mat_metal", (0.92, 0.80, 0.42, 1.0), 0.24, 0.88),  # 1
        _mk("mat_sheer", (0.88, 0.84, 0.94, 1.0), 0.30, 0.05),  # 2
        _mk("mat_plume", (0.95, 0.93, 0.90, 1.0), 0.58, 0.0),   # 3
    )


MAT_CLOTH = 0
MAT_METAL = 1
MAT_SHEER = 2
MAT_PLUME = 3

PAL_PRIMARY = (0.0, 0.0)
PAL_SECONDARY = (1.0, 0.0)
PAL_TRIM = (0.0, 1.0)
PAL_MIX_SEC = (0.5, 0.0)
PAL_MIX_TRIM = (0.5, 0.75)


class SocketMeshBuilder:
    """
    Deterministic procedural anime sculpting builder.
    Tracks per-vertex:
      - uv0 (u, flutter_v)  -> stored as (u, 1.0 - flutter_v) in Blender UVMap so glTF V = flutter_v!
      - uv2 (sec_w, trim_w) -> stored as (sec_w, 1.0 - trim_w) in Blender UVMap_Palette so glTF UV2 = (sec_w, trim_w)!
      - bone binding (chain_name, t in [0..1]) for deterministic spring-bone skinning!
    """

    def __init__(self):
        self.bm = bmesh.new()
        self.uv0_layer = self.bm.loops.layers.uv.new("UVMap")
        self.uv2_layer = self.bm.loops.layers.uv.new("UVMap_Palette")
        self.vert_bind = {}   # BMVert -> (chain_name or None, t)
        self.chains = {}      # chain_name -> {"points": [Vector...], "bones": int}

    def register_chain(self, name: str, points: list, n_bones: int, parent_bone: str = None):
        self.chains[name] = {
            "points": [Vector(p) for p in points],
            "bones": int(n_bones),
            "parent_bone": parent_bone,
        }

    def _set_loop_uvs(self, face, u_list, flutter_list, pal_uv2):
        sec_w, trim_w = pal_uv2
        for loop, u, fl in zip(face.loops, u_list, flutter_list):
            loop[self.uv0_layer].uv = (float(u), 1.0 - max(0.0, min(1.0, float(fl))))
            loop[self.uv2_layer].uv = (max(0.0, min(1.0, float(sec_w))), 1.0 - max(0.0, min(1.0, float(trim_w))))

    def add_grid(self, rings_pts, closed_u=True, closed_v=False, mat_idx=0, pal_uv2=PAL_PRIMARY,
                 flutter_fn=None, chain_name=None, chain_t_fn=None, flip_normal=False, cap_ends=False):
        """Build a clean quad surface from a list of rings (each ring has identical vertex count)."""
        n_v = len(rings_pts)
        n_u = len(rings_pts[0])
        verts = []
        for iv, ring in enumerate(rings_pts):
            tv = iv / max(1, n_v - 1)
            row = []
            for iu, p in enumerate(ring):
                v = self.bm.verts.new(Vector(p))
                if chain_name is not None:
                    ct = chain_t_fn(tv, iu / max(1, n_u)) if chain_t_fn else tv
                    self.vert_bind[v] = (chain_name, max(0.0, min(1.0, float(ct))))
                else:
                    self.vert_bind[v] = (None, 0.0)
                row.append(v)
            verts.append(row)

        u_steps = n_u if closed_u else (n_u - 1)
        v_steps = n_v if closed_v else (n_v - 1)
        for iv in range(v_steps):
            iv2 = (iv + 1) % n_v
            tv0 = iv / max(1, n_v - 1)
            tv1 = iv2 / max(1, n_v - 1)
            fl0 = flutter_fn(tv0) if flutter_fn else 0.0
            fl1 = flutter_fn(tv1) if flutter_fn else 0.0
            for iu in range(u_steps):
                iu2 = (iu + 1) % n_u
                u0 = iu / max(1, u_steps)
                u1 = (iu + 1) / max(1, u_steps)
                quad = [verts[iv][iu], verts[iv][iu2], verts[iv2][iu2], verts[iv2][iu]]
                u_l = [u0, u1, u1, u0]
                f_l = [fl0, fl0, fl1, fl1]
                if flip_normal:
                    quad.reverse()
                    u_l.reverse()
                    f_l.reverse()
                try:
                    face = self.bm.faces.new(quad)
                    face.material_index = mat_idx
                    face.smooth = True
                    self._set_loop_uvs(face, u_l, f_l, pal_uv2)
                except ValueError:
                    pass

        if cap_ends and closed_u and n_u >= 3:
            for end_idx, rev in ((0, not flip_normal), (n_v - 1, flip_normal)):
                ring_v = list(verts[end_idx])
                if rev:
                    ring_v.reverse()
                fl = flutter_fn(0.0 if end_idx == 0 else 1.0) if flutter_fn else 0.0
                # Fan around center to keep clean tris/quads
                ctr = sum((v.co for v in ring_v), Vector()) / len(ring_v)
                vc = self.bm.verts.new(ctr)
                self.vert_bind[vc] = self.vert_bind[ring_v[0]]
                for k in range(len(ring_v)):
                    a = ring_v[k]
                    b = ring_v[(k + 1) % len(ring_v)]
                    try:
                        f = self.bm.faces.new([vc, a, b])
                        f.material_index = mat_idx
                        f.smooth = True
                        self._set_loop_uvs(f, [0.5, k / len(ring_v), (k + 1) / len(ring_v)], [fl, fl, fl], pal_uv2)
                    except ValueError:
                        pass

    def add_lathe(self, profile_rz, segs=16, center=Vector((0, 0, 0)), rx_scale=1.0, ry_scale=1.0,
                  tilt_euler=(0.0, 0.0, 0.0), mat_idx=0, pal_uv2=PAL_PRIMARY, flutter_fn=None,
                  chain_name=None, chain_t_fn=None, wave_fn=None, cap_ends=False, flip_normal=False):
        """Revolve (r, z) profile around local Z axis, then apply optional wave modulation & tilt."""
        rot = Euler(tilt_euler, "XYZ").to_matrix()
        rings = []
        n_p = len(profile_rz)
        for iv, (r, z) in enumerate(profile_rz):
            tv = iv / max(1, n_p - 1)
            ring = []
            for iu in range(segs):
                ang = (2.0 * math.pi * iu) / segs
                dr, dz = (wave_fn(ang, tv) if wave_fn else (0.0, 0.0))
                rr = max(0.0005, r + dr)
                p_loc = Vector((rr * rx_scale * math.cos(ang), rr * ry_scale * math.sin(ang), z + dz))
                ring.append(center + (rot @ p_loc))
            rings.append(ring)
        self.add_grid(rings, closed_u=True, closed_v=False, mat_idx=mat_idx, pal_uv2=pal_uv2,
                      flutter_fn=flutter_fn, chain_name=chain_name, chain_t_fn=chain_t_fn,
                      flip_normal=flip_normal, cap_ends=cap_ends)

    def add_tube(self, path_pts, radii, segs=8, closed_path=False, mat_idx=1, pal_uv2=PAL_TRIM,
                 flutter_fn=None, chain_name=None, chain_t_fn=None, cap_ends=True, aspect_y=1.0):
        """Sweep a circular/elliptical cross-section along a 3D path."""
        pts = [Vector(p) for p in path_pts]
        n = len(pts)
        if isinstance(radii, (int, float)):
            rads = [float(radii)] * n
        else:
            rads = [float(r) for r in radii]
        rings = []
        prev_n = None
        for i in range(n):
            if closed_path:
                tang = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
            elif i == 0:
                tang = (pts[1] - pts[0]).normalized()
            elif i == n - 1:
                tang = (pts[-1] - pts[-2]).normalized()
            else:
                tang = (pts[i + 1] - pts[i - 1]).normalized()
            if tang.length < 1e-6:
                tang = Vector((0, 0, 1))
            if prev_n is None:
                ref = Vector((0, 0, 1)) if abs(tang.z) < 0.85 else Vector((1, 0, 0))
                nrm = tang.cross(ref).normalized()
            else:
                nrm = (prev_n - tang * prev_n.dot(tang))
                nrm = nrm.normalized() if nrm.length > 1e-6 else tang.cross(Vector((0, 1, 0))).normalized()
            prev_n = nrm
            binrm = tang.cross(nrm).normalized()
            r = max(0.0004, rads[i])
            ring = []
            for k in range(segs):
                a = 2.0 * math.pi * k / segs
                ring.append(pts[i] + nrm * (r * math.cos(a)) + binrm * (r * aspect_y * math.sin(a)))
            rings.append(ring)
        self.add_grid(rings, closed_u=True, closed_v=closed_path, mat_idx=mat_idx, pal_uv2=pal_uv2,
                      flutter_fn=flutter_fn, chain_name=chain_name, chain_t_fn=chain_t_fn,
                      cap_ends=(cap_ends and not closed_path))

    def add_ribbon_strip(self, path_pts, widths, thickness=0.0018, up_hint=Vector((0, 1, 0)),
                         mat_idx=0, pal_uv2=PAL_SECONDARY, chain_name=None, n_bones=3,
                         flutter_start=0.0, flutter_end=1.0, notch_tip=True):
        """Swept volumetric ribbon/streamer/strap with UV.y flutter & optional spring bone chain."""
        pts = [Vector(p) for p in path_pts]
        n = len(pts)
        if chain_name is not None and n_bones > 0:
            self.register_chain(chain_name, pts, n_bones)
        if isinstance(widths, (int, float)):
            ws = [float(widths)] * n
        else:
            ws = [float(w) for w in widths]
        rings = []
        for i in range(n):
            tang = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
            tang = tang.normalized() if tang.length > 1e-6 else Vector((0, 0, -1))
            side = tang.cross(up_hint)
            if side.length < 1e-5:
                side = tang.cross(Vector((1, 0, 0)))
            side.normalize()
            nrm = side.cross(tang).normalized()
            hw = ws[i] * 0.5
            ht = thickness * 0.5
            # 4-point diamond/flat-box cross-section for crisp double-sided anime silhouette
            ring = [
                pts[i] - side * hw,
                pts[i] + nrm * ht,
                pts[i] + side * hw,
                pts[i] - nrm * ht,
            ]
            rings.append(ring)
        self.add_grid(
            rings, closed_u=True, closed_v=False, mat_idx=mat_idx, pal_uv2=pal_uv2,
            flutter_fn=lambda t: flutter_start + (flutter_end - flutter_start) * t,
            chain_name=chain_name, cap_ends=True
        )

    def add_plume(self, path_pts, max_width=0.036, mat_idx=MAT_PLUME, pal_uv2=PAL_SECONDARY,
                  quill_pal=PAL_TRIM, chain_name="PlumeDyn_01", n_bones=3, up_hint=Vector((0, 0, 1)),
                  smooth_samples=11):
        """Sculpted smooth curved anime feather plume: central rachis quill + cambered layered barb vane."""
        raw_pts = [Vector(p) for p in path_pts]
        # Catmull-Rom spline resampling so plumes curve fluidly with zero angular origami facets
        if len(raw_pts) >= 3 and smooth_samples > len(raw_pts):
            pts = []
            m = len(raw_pts) - 1
            for k in range(smooth_samples):
                u = (k / (smooth_samples - 1)) * m
                i = min(m - 1, int(math.floor(u)))
                t = u - i
                p0 = raw_pts[max(0, i - 1)]
                p1 = raw_pts[i]
                p2 = raw_pts[min(m, i + 1)]
                p3 = raw_pts[min(m, i + 2)]
                t2, t3 = t * t, t * t * t
                p = 0.5 * (
                    (2.0 * p1)
                    + (-p0 + p2) * t
                    + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                    + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
                )
                pts.append(p)
        else:
            pts = raw_pts
        n = len(pts)
        if chain_name is not None and n_bones > 0:
            self.register_chain(chain_name, pts, n_bones)

        # Central tapered quill spine
        q_rads = [0.0022 * (1.0 - 0.68 * (i / max(1, n - 1))) for i in range(n)]
        self.add_tube(pts, q_rads, segs=5, mat_idx=mat_idx, pal_uv2=quill_pal,
                      flutter_fn=lambda t: 0.85 * t, chain_name=chain_name, cap_ends=True)

        # Cambered anime feather vane (6-point cross-section with soft arch & serrated width)
        rings = []
        for i in range(n):
            t = i / max(1, n - 1)
            tang = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
            tang = tang.normalized() if tang.length > 1e-6 else Vector((0, -1, 0))
            side = tang.cross(up_hint)
            if side.length < 1e-5:
                side = tang.cross(Vector((1, 0, 0)))
            side.normalize()
            nrm = side.cross(tang).normalized()
            # Natural plume envelope: narrow quill base -> full mid-plume -> curled pointed tip
            env = math.sin(math.pi * (t ** 0.72)) * (1.0 - 0.15 * math.sin(t * 14.0))
            hw = max(0.0018, max_width * 0.5 * env)
            arch = hw * 0.22
            thick = 0.0016 * (1.0 - 0.5 * t)
            ring = [
                pts[i] - side * hw - nrm * arch,
                pts[i] - side * (hw * 0.45) + nrm * (thick + arch * 0.35),
                pts[i] + nrm * (thick * 1.2 + arch * 0.5),
                pts[i] + side * (hw * 0.45) + nrm * (thick + arch * 0.35),
                pts[i] + side * hw - nrm * arch,
                pts[i] - nrm * thick,
            ]
            rings.append(ring)
        self.add_grid(rings, closed_u=True, closed_v=False, mat_idx=mat_idx, pal_uv2=pal_uv2,
                      flutter_fn=lambda t: t, chain_name=chain_name, cap_ends=True)

    def add_wing(self, root_pos: Vector, side_sign: float, span: float = 0.10, chord: float = 0.042,
                 sweep_back: float = 0.055, lift_z: float = 0.048, n_feathers: int = 5,
                 mat_idx=MAT_PLUME, pal_uv2=PAL_PRIMARY, trim_pal=PAL_TRIM,
                 chain_name=None, n_bones=2):
        """Sculpted layered anime angel/valkyrie wing with fanned primary feather blades."""
        # Register spring chain along wing span if requested
        if chain_name is not None and n_bones > 0:
            c_pts = [
                root_pos + Vector((side_sign * span * t, -sweep_back * (t ** 1.2), lift_z * (t ** 0.85)))
                for t in (0.0, 0.35, 0.7, 1.0)
            ]
            self.register_chain(chain_name, c_pts, n_bones)

        # Leading-edge gold/metal wing-rib
        rib_pts = [
            root_pos + Vector((side_sign * span * 0.78 * t, -sweep_back * 0.55 * (t ** 1.3), lift_z * 0.92 * (t ** 0.8)))
            for t in (0.0, 0.33, 0.66, 1.0)
        ]
        self.add_tube(rib_pts, [0.0038, 0.0030, 0.0022, 0.0014], segs=5, mat_idx=MAT_METAL, pal_uv2=trim_pal,
                      flutter_fn=lambda t: 0.45 * t, chain_name=chain_name, cap_ends=True)

        # Fanned feather blades
        for fi in range(n_feathers):
            ft = fi / max(1, n_feathers - 1)
            f_len = span * (0.58 + 0.45 * (1.0 - abs(ft - 0.25)))
            f_ang_z = lift_z * (1.05 - 0.78 * ft)
            f_back = -sweep_back * (0.45 + 0.85 * ft)
            f_base = root_pos + Vector((side_sign * 0.008 * (1.0 - ft), -0.008 * ft, 0.004 * (1.0 - ft)))
            f_pts = []
            for k in range(5):
                s = k / 4.0
                p = f_base + Vector((
                    side_sign * f_len * (s ** 0.95),
                    f_back * (s ** 1.15),
                    f_ang_z * (s ** 0.85) - 0.006 * (s ** 2),
                ))
                f_pts.append(p)
            w = chord * (0.38 - 0.08 * ft)
            self.add_ribbon_strip(
                f_pts,
                [w * 0.55, w, w * 0.92, w * 0.65, w * 0.14],
                thickness=0.0022,
                up_hint=Vector((-side_sign * 0.4, 0.75, 0.52)).normalized(),
                mat_idx=mat_idx,
                pal_uv2=pal_uv2,
                chain_name=chain_name,
                n_bones=0,
                flutter_start=0.1,
                flutter_end=1.0,
            )

    def add_gem(self, pos: Vector, rx=0.008, ry=0.006, rz=0.011, rot_euler=(0, 0, 0),
                mat_idx=MAT_METAL, gem_pal=PAL_TRIM, bezel_pal=PAL_SECONDARY, with_bezel=True,
                chain_name=None, chain_t=1.0):
        """Faceted diamond/ruby/sapphire gem with optional sculpted gold bezel."""
        rot = Euler(rot_euler, "XYZ").to_matrix()
        segs = 6
        profile = [
            (0.0004, -rz * 0.7),
            (1.0, 0.0),
            (0.62, rz * 0.55),
            (0.0004, rz * 0.62),
        ]
        rings = []
        for r_s, z in profile:
            ring = []
            for k in range(segs):
                a = 2.0 * math.pi * k / segs
                p = Vector((r_s * rx * math.cos(a), r_s * ry * math.sin(a), z))
                ring.append(pos + rot @ p)
            rings.append(ring)
        ct_fn = (lambda tv, u: chain_t) if chain_name else None
        self.add_grid(rings, closed_u=True, closed_v=False, mat_idx=mat_idx, pal_uv2=gem_pal,
                      chain_name=chain_name, chain_t_fn=ct_fn)
        if with_bezel:
            b_pts = [pos + rot @ Vector((rx * 1.12 * math.cos(2 * math.pi * k / 10),
                                         ry * 1.12 * math.sin(2 * math.pi * k / 10), -rz * 0.08))
                     for k in range(10)]
            self.add_tube(b_pts, min(rx, ry) * 0.24, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=bezel_pal,
                          chain_name=chain_name, chain_t_fn=ct_fn)

    def add_pearl(self, pos: Vector, radius=0.0045, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY,
                  chain_name=None, chain_t=1.0):
        """Smooth low-poly pearl sphere."""
        prof = [
            (radius * 0.15, -radius),
            (radius * 0.82, -radius * 0.58),
            (radius, 0.0),
            (radius * 0.82, radius * 0.58),
            (radius * 0.15, radius),
        ]
        self.add_lathe(prof, segs=8, center=pos, mat_idx=mat_idx, pal_uv2=pal_uv2,
                       chain_name=chain_name, chain_t_fn=(lambda tv, u: chain_t) if chain_name else None,
                       cap_ends=True)

    def add_rose(self, pos: Vector, radius=0.014, normal_dir=Vector((0, 1, 0)),
                 mat_idx=MAT_CLOTH, petal_pal=PAL_SECONDARY, core_pal=PAL_TRIM):
        """Multi-petal sculpted anime rose bloom."""
        frame = _make_frame_from_z_and_y(pos, normal_dir.normalized(), Vector((0, 0, 1)))
        rot = frame.to_3x3()
        # Inner bud
        self.add_pearl(pos + rot @ Vector((0, 0, radius * 0.25)), radius * 0.34, mat_idx=mat_idx, pal_uv2=core_pal)
        # Two spiraling rings of curved petals
        for ring_i, (n_pet, r_rad, h_z, tilt) in enumerate([(4, radius * 0.55, radius * 0.38, 0.45),
                                                           (5, radius * 0.92, radius * 0.24, 0.82)]):
            for k in range(n_pet):
                a = 2.0 * math.pi * (k + 0.35 * ring_i) / n_pet
                ca, sa = math.cos(a), math.sin(a)
                p0 = pos + rot @ Vector((ca * r_rad * 0.25, sa * r_rad * 0.25, h_z * 0.2))
                p1 = pos + rot @ Vector((ca * r_rad * 0.72, sa * r_rad * 0.72, h_z * 0.95))
                p2 = pos + rot @ Vector((ca * r_rad * 1.05, sa * r_rad * 1.05, h_z * (1.0 - 0.5 * tilt)))
                self.add_ribbon_strip([p0, p1, p2], [radius * 0.48, radius * 0.72, radius * 0.42],
                                      thickness=0.0014, up_hint=rot @ Vector((ca, sa, 0.4)).normalized(),
                                      mat_idx=mat_idx, pal_uv2=petal_pal, flutter_start=0.0, flutter_end=0.15)

    def add_leaf(self, base_pos: Vector, tip_dir: Vector, length=0.018, width=0.007,
                 up_dir=Vector((0, 0, 1)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM):
        """Sculpted olive/laurel leaf blade."""
        d = tip_dir.normalized()
        pts = [base_pos + d * (length * t) + up_dir.normalized() * (0.002 * math.sin(math.pi * t)) for t in (0.0, 0.35, 0.7, 1.0)]
        self.add_ribbon_strip(pts, [width * 0.22, width, width * 0.72, width * 0.08],
                              thickness=0.0012, up_hint=up_dir, mat_idx=mat_idx, pal_uv2=pal_uv2,
                              flutter_start=0.0, flutter_end=0.1)

    def add_buckle(self, pos: Vector, normal_dir: Vector, up_dir=Vector((0, 0, 1)),
                   w=0.014, h=0.011, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name=None, chain_t=0.5):
        """Sculpted miniature belt buckle frame + center pin."""
        frame = _make_frame_from_z_and_y(pos, normal_dir.normalized(), up_dir)
        rot = frame.to_3x3()
        hw, hh = w * 0.5, h * 0.5
        loop = [
            pos + rot @ Vector((-hw, -hh, 0)),
            pos + rot @ Vector((hw, -hh, 0)),
            pos + rot @ Vector((hw, hh, 0)),
            pos + rot @ Vector((-hw, hh, 0)),
        ]
        ct_fn = (lambda tv, u: chain_t) if chain_name else None
        self.add_tube(loop, min(w, h) * 0.14, segs=4, closed_path=True, mat_idx=mat_idx, pal_uv2=pal_uv2,
                      chain_name=chain_name, chain_t_fn=ct_fn)
        self.add_tube([pos + rot @ Vector((-hw, 0, 0.0005)), pos + rot @ Vector((hw * 0.85, 0, 0.0005))],
                      min(w, h) * 0.10, segs=4, closed_path=False, mat_idx=mat_idx, pal_uv2=pal_uv2,
                      chain_name=chain_name, chain_t_fn=ct_fn)

    def add_bow(self, pos: Vector, forward_dir=Vector((0, 1, 0)), up_dir=Vector((0, 0, 1)),
                span=0.036, height=0.016, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, knot_pal=PAL_TRIM):
        """Sculpted anime ribbon bow (center knot + twin puffed loops)."""
        frame = _make_frame_from_z_and_y(pos, forward_dir.normalized(), up_dir)
        rot = frame.to_3x3()
        self.add_pearl(pos, height * 0.34, mat_idx=mat_idx, pal_uv2=knot_pal)
        for s in (-1.0, 1.0):
            pts = []
            for k in range(7):
                t = k / 6.0
                ang = math.pi * t
                lx = s * span * 0.5 * math.sin(ang)
                ly = height * 0.55 * math.cos(ang)
                lz = 0.005 * math.sin(ang)
                pts.append(pos + rot @ Vector((lx, ly, lz)))
            self.add_ribbon_strip(pts, [height * 0.36, height * 0.72, height * 0.85, height * 0.82, height * 0.78, height * 0.65, height * 0.36],
                                  thickness=0.0018, up_hint=rot @ Vector((0, 0, 1)),
                                  mat_idx=mat_idx, pal_uv2=pal_uv2, flutter_start=0.0, flutter_end=0.18)

    def add_star(self, pos: Vector, radius=0.010, rot_euler=(0, 0, 0), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
                 chain_name=None, chain_t=1.0):
        """5-pointed sculpted faceted anime star charm."""
        rot = Euler(rot_euler, "XYZ").to_matrix()
        v_front = self.bm.verts.new(pos + rot @ Vector((0, radius * 0.28, 0)))
        v_back = self.bm.verts.new(pos + rot @ Vector((0, -radius * 0.28, 0)))
        self.vert_bind[v_front] = (chain_name, chain_t) if chain_name else (None, 0.0)
        self.vert_bind[v_back] = (chain_name, chain_t) if chain_name else (None, 0.0)
        rim = []
        for k in range(10):
            a = math.pi * 0.5 + 2.0 * math.pi * k / 10.0
            r = radius if (k % 2 == 0) else (radius * 0.42)
            v = self.bm.verts.new(pos + rot @ Vector((r * math.cos(a), 0.0, r * math.sin(a))))
            self.vert_bind[v] = (chain_name, chain_t) if chain_name else (None, 0.0)
            rim.append(v)
        for k in range(10):
            a, b = rim[k], rim[(k + 1) % 10]
            for apex, tri in ((v_front, [v_front, a, b]), (v_back, [v_back, b, a])):
                try:
                    f = self.bm.faces.new(tri)
                    f.material_index = mat_idx
                    f.smooth = True
                    self._set_loop_uvs(f, [0.5, 0.0, 1.0], [0.0, 0.0, 0.0], pal_uv2)
                except ValueError:
                    pass

    def add_heart(self, pos: Vector, scale=0.010, rot_euler=(0, 0, 0), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
                  chain_name=None, chain_t=1.0):
        """Puffed sculpted anime heart charm/gem."""
        rot = Euler(rot_euler, "XYZ").to_matrix()
        v_f = self.bm.verts.new(pos + rot @ Vector((0, scale * 0.35, 0)))
        v_b = self.bm.verts.new(pos + rot @ Vector((0, -scale * 0.35, 0)))
        self.vert_bind[v_f] = (chain_name, chain_t) if chain_name else (None, 0.0)
        self.vert_bind[v_b] = (chain_name, chain_t) if chain_name else (None, 0.0)
        rim = []
        for k in range(12):
            t = 2.0 * math.pi * k / 12.0
            hx = 16.0 * (math.sin(t) ** 3) / 16.0 * scale
            hz = (13.0 * math.cos(t) - 5.0 * math.cos(2 * t) - 2.0 * math.cos(3 * t) - math.cos(4 * t)) / 16.0 * scale
            v = self.bm.verts.new(pos + rot @ Vector((hx, 0.0, hz)))
            self.vert_bind[v] = (chain_name, chain_t) if chain_name else (None, 0.0)
            rim.append(v)
        for k in range(12):
            a, b = rim[k], rim[(k + 1) % 12]
            for tri in ([v_f, a, b], [v_b, b, a]):
                try:
                    f = self.bm.faces.new(tri)
                    f.material_index = mat_idx
                    f.smooth = True
                    self._set_loop_uvs(f, [0.5, 0.0, 1.0], [0.0, 0.0, 0.0], pal_uv2)
                except ValueError:
                    pass


# ---------------------------------------------------------------------------
# 3. LAYER 6 HATS (10 Items in HairRoot space: +X right, +Y front, +Z up)
#    Cranium dome spans ~r=0.095..0.105 around (0, 0.002, 0.075), top ~z=0.167
# ---------------------------------------------------------------------------

def build_hat_01b_cavalier_tricorne(b: SocketMeshBuilder):
    """Plumed Cavalier Tricorne: gold-edged 3-cornered brim + twin trailing plumes."""
    # Crown dome
    crown_prof = [(0.102, 0.115), (0.104, 0.140), (0.096, 0.175), (0.078, 0.205), (0.045, 0.214), (0.005, 0.216)]
    b.add_lathe(crown_prof, segs=18, rx_scale=0.98, ry_scale=1.06, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Hatband
    b.add_lathe([(0.105, 0.122), (0.107, 0.134), (0.105, 0.146)], segs=18, rx_scale=0.98, ry_scale=1.06,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Iconic 3-cornered upturned tricorne brim (front point at +Y, rear left/right points)
    def tri_wave(ang, tv):
        c3 = math.cos(3.0 * (ang - math.pi * 0.5))
        dr = 0.032 * (tv ** 1.1) * (0.5 + 0.5 * c3)
        dz = 0.056 * (tv ** 1.4) * (0.52 - 0.48 * c3)
        return dr, dz
    brim_prof = [(0.102, 0.122), (0.138, 0.124), (0.182, 0.132), (0.190, 0.138), (0.136, 0.118), (0.100, 0.116)]
    b.add_lathe(brim_prof, segs=24, rx_scale=1.0, ry_scale=1.05, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, wave_fn=tri_wave)
    # Gold braided brim edge
    edge_pts = []
    for k in range(24):
        ang = 2.0 * math.pi * k / 24.0
        dr, dz = tri_wave(ang, 0.85)
        r = 0.186 + dr
        edge_pts.append(Vector((r * math.cos(ang), r * 1.05 * math.sin(ang), 0.135 + dz)))
    b.add_tube(edge_pts, 0.0042, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Gold cockade brooch on left side
    b.add_gem(Vector((-0.112, 0.015, 0.152)), rx=0.009, ry=0.006, rz=0.012, rot_euler=(0, 0, math.pi * 0.5),
              mat_idx=MAT_METAL, gem_pal=PAL_TRIM, bezel_pal=PAL_SECONDARY)
    # Twin prominent arching ostrich plumes (28-30 cm long, rising 12-14 cm ABOVE hat brim!)
    plume_a = [
        Vector((-0.106, 0.020, 0.160)),
        Vector((-0.132, 0.008, 0.242)),
        Vector((-0.154, -0.048, 0.302)),
        Vector((-0.158, -0.132, 0.320)),
        Vector((-0.148, -0.222, 0.292)),
        Vector((-0.132, -0.305, 0.242)),
    ]
    plume_b = [
        Vector((-0.098, 0.006, 0.154)),
        Vector((-0.118, -0.022, 0.218)),
        Vector((-0.130, -0.088, 0.262)),
        Vector((-0.126, -0.172, 0.260)),
        Vector((-0.110, -0.252, 0.218)),
    ]
    b.add_plume(plume_a, max_width=0.068, pal_uv2=PAL_SECONDARY, quill_pal=PAL_TRIM, chain_name="PlumeDyn_A", n_bones=4)
    b.add_plume(plume_b, max_width=0.056, pal_uv2=PAL_TRIM, quill_pal=PAL_SECONDARY, chain_name="PlumeDyn_B", n_bones=4)


def build_hat_02a_starlight_witch_spire(b: SocketMeshBuilder):
    """Starlight Witch Spire Hat: wide brim + curved soft spire + ribbon bow + dangling star charm."""
    # Wide softly waving witch brim
    def brim_wave(ang, tv):
        dz = 0.014 * (tv ** 1.3) * math.cos(2.0 * ang + 0.4) - 0.018 * (tv ** 1.6)
        return 0.0, dz
    brim_prof = [(0.102, 0.118), (0.150, 0.116), (0.215, 0.114), (0.220, 0.119), (0.148, 0.121), (0.102, 0.123)]
    b.add_lathe(brim_prof, segs=22, rx_scale=1.0, ry_scale=1.05, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, wave_fn=brim_wave)
    # Gold brim piping
    edge = [Vector((0.218 * math.cos(2 * math.pi * k / 22), 0.228 * math.sin(2 * math.pi * k / 22),
                    0.116 + brim_wave(2 * math.pi * k / 22, 1.0)[1])) for k in range(22)]
    b.add_tube(edge, 0.0032, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Hatband & gold buckle
    b.add_lathe([(0.104, 0.123), (0.106, 0.138), (0.102, 0.152)], segs=18, rx_scale=0.98, ry_scale=1.04,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_buckle(Vector((0.0, 0.112, 0.138)), Vector((0, 1, 0)), w=0.024, h=0.020)
    # Curved flexible witch spire cone bound to SpireDyn_01..03
    spire_spine = [
        Vector((0.0, 0.0, 0.148)),
        Vector((0.008, -0.012, 0.215)),
        Vector((0.028, -0.042, 0.285)),
        Vector((0.062, -0.088, 0.348)),
        Vector((0.102, -0.138, 0.378)),
        Vector((0.132, -0.172, 0.365)),
    ]
    b.register_chain("SpireDyn", spire_spine, 3)
    spire_rads = [0.100, 0.078, 0.056, 0.034, 0.016, 0.003]
    b.add_tube(spire_spine, spire_rads, segs=14, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
               flutter_fn=lambda t: 0.45 * (t ** 1.4), chain_name="SpireDyn", cap_ends=True)
    # Dangling star charm from spire tip (CharmDyn_01..02 parented to SpireDyn_03 so it NEVER detaches!)
    charm_pts = [spire_spine[-1], spire_spine[-1] + Vector((0.004, -0.008, -0.032)), spire_spine[-1] + Vector((0.006, -0.012, -0.062))]
    b.register_chain("CharmDyn", charm_pts, 2, parent_bone="SpireDyn_03")
    b.add_tube(charm_pts, 0.0014, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="CharmDyn")
    b.add_star(charm_pts[-1] + Vector((0, 0, -0.012)), radius=0.018, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
               chain_name="CharmDyn", chain_t=1.0)
    # Rear ribbon bow + twin trailing streamers (RibbonDyn_L/R_01..01 -> total 3+2+2=7 <= 8!)
    b.add_bow(Vector((0.0, -0.108, 0.138)), Vector((0, -1, 0)), span=0.062, height=0.024)
    for side, cname in ((-1.0, "RibbonDyn_L"), (1.0, "RibbonDyn_R")):
        r_pts = [
            Vector((side * 0.018, -0.112, 0.134)),
            Vector((side * 0.036, -0.145, 0.095)),
            Vector((side * 0.048, -0.175, 0.035)),
            Vector((side * 0.054, -0.195, -0.035)),
        ]
        b.add_ribbon_strip(r_pts, [0.016, 0.020, 0.024, 0.020], mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           up_hint=Vector((0, -1, 0.3)), chain_name=cname, n_bones=1)


def build_hat_03b_renaissance_slashed_tam(b: SocketMeshBuilder):
    """Renaissance Noble Tam: puffed slashed velvet-and-silk beret-tam + gold cord + angled quill plume."""
    # Headband ring tilted jauntily
    tilt = (math.radians(-10.0), math.radians(14.0), 0.0)
    ctr = Vector((0.014, -0.004, 0.128))
    b.add_lathe([(0.102, -0.010), (0.106, 0.006), (0.104, 0.018)], segs=18, center=ctr, tilt_euler=tilt,
                rx_scale=0.98, ry_scale=1.04, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Puffed scalloped velvet tam body
    def slash_wave(ang, tv):
        lobe = 0.010 * math.sin(8.0 * ang) * math.sin(math.pi * tv)
        return lobe, 0.004 * math.cos(8.0 * ang) * math.sin(math.pi * tv)
    tam_prof = [(0.104, 0.016), (0.148, 0.038), (0.162, 0.068), (0.134, 0.092), (0.075, 0.098), (0.006, 0.100)]
    b.add_lathe(tam_prof, segs=24, center=ctr, tilt_euler=tilt, rx_scale=1.02, ry_scale=1.06,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, wave_fn=slash_wave, cap_ends=True)
    # Silk slash puffs peeking through velvet lobes
    rot = Euler(tilt, "XYZ").to_matrix()
    for k in range(8):
        a = (2.0 * math.pi * k + math.pi * 0.5) / 8.0
        p = ctr + rot @ Vector((0.142 * math.cos(a), 0.148 * math.sin(a), 0.056))
        b.add_pearl(p, 0.014, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Gold braided cord around base
    cord = [ctr + rot @ Vector((0.109 * math.cos(2 * math.pi * k / 20), 0.114 * math.sin(2 * math.pi * k / 20), 0.012))
            for k in range(20)]
    b.add_tube(cord, 0.0038, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Jeweled pin + bold arching noble quill plume rising 12 cm above tam (PlumeDyn_01..03)
    pin_p = ctr + rot @ Vector((-0.115, 0.035, 0.026))
    b.add_gem(pin_p, rx=0.009, ry=0.006, rz=0.012, mat_idx=MAT_METAL, gem_pal=PAL_TRIM, bezel_pal=PAL_SECONDARY)
    q_pts = [
        pin_p,
        pin_p + Vector((-0.032, -0.008, 0.082)),
        pin_p + Vector((-0.062, -0.068, 0.148)),
        pin_p + Vector((-0.078, -0.156, 0.168)),
        pin_p + Vector((-0.074, -0.242, 0.142)),
    ]
    b.add_plume(q_pts, max_width=0.060, pal_uv2=PAL_SECONDARY, quill_pal=PAL_TRIM, chain_name="PlumeDyn", n_bones=3)


def build_hat_04a_pastoral_ribbon_boater(b: SocketMeshBuilder):
    """Pastoral Ribbon Sunhat: wide flat woven boater brim + ribbon band + twin long satin streamers."""
    # Flat-topped cylindrical boater crown
    crown = [(0.104, 0.118), (0.105, 0.142), (0.103, 0.184), (0.096, 0.194), (0.048, 0.196), (0.004, 0.196)]
    b.add_lathe(crown, segs=20, rx_scale=0.98, ry_scale=1.04, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Wide sunhat boater brim
    brim = [(0.104, 0.122), (0.165, 0.120), (0.232, 0.114), (0.236, 0.119), (0.164, 0.125), (0.104, 0.127)]
    b.add_lathe(brim, segs=24, rx_scale=1.0, ry_scale=1.04, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    # Contrasting trim edge on brim
    edge = [Vector((0.235 * math.cos(2 * math.pi * k / 24), 0.244 * math.sin(2 * math.pi * k / 24), 0.116)) for k in range(24)]
    b.add_tube(edge, 0.0030, segs=4, closed_path=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_TRIM)
    # Wide satin ribbon band + rear bow
    b.add_lathe([(0.106, 0.127), (0.108, 0.144), (0.106, 0.160)], segs=20, rx_scale=0.98, ry_scale=1.04,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_bow(Vector((0.0, -0.112, 0.144)), Vector((0, -1, 0)), span=0.068, height=0.026, pal_uv2=PAL_SECONDARY, knot_pal=PAL_TRIM)
    # Twin long fluttering satin streamers (RibbonDyn_L/R_01..04)
    for side, cname in ((-1.0, "RibbonDyn_L"), (1.0, "RibbonDyn_R")):
        pts = [
            Vector((side * 0.020, -0.115, 0.140)),
            Vector((side * 0.042, -0.158, 0.092)),
            Vector((side * 0.056, -0.188, 0.025)),
            Vector((side * 0.062, -0.205, -0.055)),
            Vector((side * 0.068, -0.215, -0.135)),
        ]
        b.add_ribbon_strip(pts, [0.018, 0.022, 0.026, 0.028, 0.024], mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           up_hint=Vector((0, -1, 0.2)), chain_name=cname, n_bones=4)


def build_hat_05a_sky_aviator_pilot_cap(b: SocketMeshBuilder):
    """Sky-Regatta Aviator Cap: shearling-lined leather flight helmet + brow mini-goggles + ear-flap straps."""
    # Close-fitting leather dome
    dome = [(0.104, 0.098), (0.110, 0.128), (0.104, 0.158), (0.082, 0.182), (0.044, 0.194), (0.004, 0.197)]
    b.add_lathe(dome, segs=18, rx_scale=0.99, ry_scale=1.05, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Center stitched leather ridge seam
    seam = [Vector((0.0, 0.108 * math.sin(a), 0.098 + 0.102 * math.cos(a))) for a in np.linspace(-1.35, 1.35, 10)]
    b.add_tube(seam, 0.0045, segs=5, mat_idx=MAT_CLOTH, pal_uv2=PAL_TRIM)
    # Plush shearling forehead cuff trim
    cuff = [Vector((0.110 * math.cos(a), 0.114 * math.sin(a), 0.118 + 0.008 * math.sin(a)))
            for a in np.linspace(math.radians(15), math.radians(165), 14)]
    b.add_tube(cuff, 0.011, segs=6, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Perched brow mini-goggles (opaque brass frames + polished amber mat_metal lenses so helmet stays 100% opaque!)
    for s in (-1.0, 1.0):
        gc = Vector((s * 0.040, 0.112, 0.144))
        rot = (math.radians(-26.0), 0.0, math.radians(-s * 16.0))
        b.add_lathe([(0.022, -0.006), (0.024, 0.004), (0.020, 0.008)], segs=12, center=gc, tilt_euler=rot,
                    mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
        b.add_lathe([(0.002, 0.006), (0.020, 0.004)], segs=12, center=gc, tilt_euler=rot,
                    mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    b.add_tube([Vector((-0.020, 0.118, 0.146)), Vector((0.020, 0.118, 0.146))], 0.0032, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Swinging ear-flaps & buckled chin straps (StrapDyn_L/R_01..02)
    for side, cname in ((-1.0, "StrapDyn_L"), (1.0, "StrapDyn_R")):
        pts = [
            Vector((side * 0.106, 0.004, 0.102)),
            Vector((side * 0.112, 0.006, 0.052)),
            Vector((side * 0.108, 0.010, -0.002)),
            Vector((side * 0.102, 0.014, -0.048)),
        ]
        b.add_ribbon_strip(pts, [0.036, 0.030, 0.018, 0.014], thickness=0.0032,
                           up_hint=Vector((side, 0, 0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
                           chain_name=cname, n_bones=2)
        b.add_buckle(Vector((side * 0.110, 0.010, 0.025)), Vector((side, 0, 0)), w=0.014, h=0.014,
                     chain_name=cname, chain_t=0.48)


def build_hat_05b_sky_captain_peaked_cap(b: SocketMeshBuilder):
    """Sky-Captain Officer Cap: peaked officer visor cap + gold braid + winged crest + side feather cockade."""
    # Rigid band + flared saucer officer crown
    cap = [(0.103, 0.118), (0.105, 0.142), (0.130, 0.175), (0.136, 0.194), (0.118, 0.204), (0.055, 0.208), (0.004, 0.208)]
    b.add_lathe(cap, segs=20, rx_scale=0.98, ry_scale=1.08, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Navy/secondary band + gold chin-cord braid
    b.add_lathe([(0.106, 0.120), (0.107, 0.144)], segs=20, rx_scale=0.98, ry_scale=1.08, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    cord = [Vector((0.108 * math.cos(a), 0.118 * math.sin(a), 0.128)) for a in np.linspace(math.radians(10), math.radians(170), 14)]
    b.add_tube(cord, 0.0038, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Glossy peaked front visor bill (+Y front)
    v_rings = []
    for t in (0.0, 0.45, 0.85, 1.0):
        ring = []
        for k in range(11):
            a = math.radians(15.0 + 150.0 * k / 10.0)
            r = 0.106 + 0.068 * t * math.sin(a)
            z = 0.122 - 0.022 * (t ** 1.3) * math.sin(a)
            ring.append(Vector((r * math.cos(a), r * 1.06 * math.sin(a), z)))
        v_rings.append(ring)
    b.add_grid(v_rings, closed_u=False, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    # Gold winged officer crest on front
    b.add_gem(Vector((0.0, 0.122, 0.162)), rx=0.010, ry=0.006, rz=0.014, mat_idx=MAT_METAL, gem_pal=PAL_TRIM)
    for s in (-1.0, 1.0):
        b.add_wing(Vector((s * 0.010, 0.122, 0.160)), s, span=0.042, chord=0.018, sweep_back=0.014, lift_z=0.016,
                   n_feathers=3, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, trim_pal=PAL_TRIM)
    # Bold tall officer feather cockade rising 11 cm above cap (PlumeDyn_01..03)
    p_pts = [
        Vector((-0.110, 0.025, 0.150)),
        Vector((-0.136, 0.002, 0.224)),
        Vector((-0.148, -0.068, 0.278)),
        Vector((-0.142, -0.154, 0.282)),
        Vector((-0.128, -0.236, 0.248)),
    ]
    b.add_plume(p_pts, max_width=0.056, pal_uv2=PAL_SECONDARY, quill_pal=PAL_TRIM, chain_name="PlumeDyn", n_bones=3)


def build_hat_06a_winged_valkyrie_casque(b: SocketMeshBuilder):
    """Winged Valkyrie Casque: open-face silver-gold Valkyrie crest helm + articulated feathered side-wings."""
    # Fluted open-face helm dome
    helm = [(0.104, 0.102), (0.109, 0.134), (0.102, 0.166), (0.078, 0.192), (0.040, 0.205), (0.004, 0.208)]
    b.add_lathe(helm, segs=18, rx_scale=0.98, ry_scale=1.05, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Gold brow diadem band with V-shaped nasal guard
    brow = []
    for k in range(20):
        a = 2.0 * math.pi * k / 20.0
        front = max(0.0, math.sin(a)) ** 4
        brow.append(Vector((0.108 * math.cos(a), 0.114 * math.sin(a), 0.108 - 0.024 * front)))
    b.add_tube(brow, 0.0052, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # High dorsal crest comb
    crest = [Vector((0.0, 0.106 * math.sin(a), 0.118 + 0.108 * math.cos(a))) for a in np.linspace(-1.1, 1.0, 8)]
    b.add_ribbon_strip(crest, [0.006, 0.016, 0.022, 0.024, 0.022, 0.018, 0.012, 0.005],
                       thickness=0.006, up_hint=Vector((1, 0, 0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
                       flutter_start=0.0, flutter_end=0.0)
    b.add_gem(Vector((0.0, 0.115, 0.106)), rx=0.008, ry=0.005, rz=0.012, mat_idx=MAT_METAL, gem_pal=PAL_SECONDARY)
    # Articulated feathered side-wings (WingDyn_L/R_01..02)
    for side, cname in ((-1.0, "WingDyn_L"), (1.0, "WingDyn_R")):
        b.add_wing(Vector((side * 0.106, -0.005, 0.132)), side, span=0.115, chord=0.044,
                   sweep_back=0.072, lift_z=0.078, n_feathers=5, mat_idx=MAT_PLUME,
                   pal_uv2=PAL_SECONDARY, trim_pal=PAL_TRIM, chain_name=cname, n_bones=2)


def build_hat_07a_velvet_equestrian_derby(b: SocketMeshBuilder):
    """Velvet Equestrian Cap: domed dressage riding derby + front visor + chin bow + jaunty side feather."""
    dome = [(0.103, 0.112), (0.108, 0.142), (0.102, 0.172), (0.078, 0.194), (0.042, 0.204), (0.004, 0.206)]
    b.add_lathe(dome, segs=20, rx_scale=0.98, ry_scale=1.05, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Satin ribbon band
    b.add_lathe([(0.106, 0.114), (0.108, 0.128)], segs=20, rx_scale=0.98, ry_scale=1.05, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Curved dressage front visor
    v_rings = []
    for t in (0.0, 0.5, 1.0):
        ring = []
        for k in range(11):
            a = math.radians(20.0 + 140.0 * k / 10.0)
            r = 0.105 + 0.052 * t * math.sin(a)
            z = 0.114 - 0.018 * (t ** 1.2) * math.sin(a)
            ring.append(Vector((r * math.cos(a), r * 1.05 * math.sin(a), z)))
        v_rings.append(ring)
    b.add_grid(v_rings, closed_u=False, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    # Chin ribbon straps + decorative satin bow at left cheek
    for s in (-1.0, 1.0):
        strap = [Vector((s * 0.102, 0.010, 0.110)), Vector((s * 0.098, 0.024, 0.055)), Vector((s * 0.068, 0.042, -0.002))]
        b.add_ribbon_strip(strap, 0.008, thickness=0.0014, up_hint=Vector((s, 0.3, 0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_bow(Vector((-0.072, 0.042, 0.002)), Vector((-0.7, 0.7, 0)), span=0.036, height=0.016)
    # Bold jaunty equestrian side plume rising 11 cm above derby (PlumeDyn_01..03)
    p_pts = [
        Vector((0.108, 0.012, 0.130)),
        Vector((0.134, -0.008, 0.206)),
        Vector((0.148, -0.072, 0.264)),
        Vector((0.142, -0.156, 0.270)),
        Vector((0.128, -0.232, 0.240)),
    ]
    b.add_plume(p_pts, max_width=0.056, pal_uv2=PAL_TRIM, quill_pal=PAL_SECONDARY, chain_name="PlumeDyn", n_bones=3)


def build_hat_08a_gothic_rose_bonnet(b: SocketMeshBuilder):
    """Gothic Rose Half-Bonnet: frilled dark lace headdress half-bonnet + roses + twin ear-ribbons."""
    # Arched half-bonnet crescent band over top of head (z ~ 0.168, x from -0.105 to +0.105)
    n_arc = 15
    band_rings = []
    for k in range(n_arc):
        a = math.radians(-78.0 + 156.0 * k / (n_arc - 1))
        cx = 0.108 * math.sin(a)
        cz = 0.076 + 0.096 * math.cos(a)
        # Front-to-back cross section
        row = [
            Vector((cx, -0.032, cz)),
            Vector((cx * 1.03, 0.002, cz + 0.008)),
            Vector((cx, 0.036, cz + 0.002)),
            Vector((cx * 0.99, 0.002, cz - 0.004)),
        ]
        band_rings.append(row)
    b.add_grid(band_rings, closed_u=True, closed_v=False, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Pleated Gothic lace frill halo along front edge (mat_sheer!)
    frill_rings = []
    for t in (0.0, 0.55, 1.0):
        row = []
        for k in range(21):
            a = math.radians(-80.0 + 160.0 * k / 20.0)
            pleat = 0.006 * math.sin(k * 2.4) * t
            r = 0.108 + 0.036 * t
            row.append(Vector((r * math.sin(a), 0.034 + 0.012 * t + pleat, 0.076 + (0.096 + 0.036 * t) * math.cos(a))))
        frill_rings.append(row)
    b.add_grid(frill_rings, closed_u=False, mat_idx=MAT_SHEER, pal_uv2=PAL_TRIM, flutter_fn=lambda t: 0.55 * t)
    # Trio of sculpted Gothic roses along the left & right temple
    for s in (-1.0, 1.0):
        b.add_rose(Vector((s * 0.094, 0.026, 0.136)), radius=0.017, normal_dir=Vector((s * 0.7, 0.5, 0.5)),
                   petal_pal=PAL_SECONDARY, core_pal=PAL_TRIM)
        b.add_rose(Vector((s * 0.108, 0.018, 0.108)), radius=0.013, normal_dir=Vector((s * 0.85, 0.4, 0.2)),
                   petal_pal=PAL_SECONDARY, core_pal=PAL_TRIM)
    # Cascading twin ear-ribbons (RibbonDyn_L/R_01..03)
    for side, cname in ((-1.0, "RibbonDyn_L"), (1.0, "RibbonDyn_R")):
        pts = [
            Vector((side * 0.108, 0.006, 0.088)),
            Vector((side * 0.114, 0.002, 0.032)),
            Vector((side * 0.118, -0.006, -0.032)),
            Vector((side * 0.120, -0.012, -0.098)),
        ]
        b.add_ribbon_strip(pts, [0.016, 0.020, 0.022, 0.018], mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           up_hint=Vector((side, 0, 0)), chain_name=cname, n_bones=3)


def build_hat_08b_rebel_buckle_cadet_cap(b: SocketMeshBuilder):
    """Rebel Buckle Cadet Cap: structured leather cadet cap + metal rings + trailing buckle straps."""
    # Structured flat-top cadet crown
    crown = [(0.103, 0.114), (0.106, 0.145), (0.102, 0.180), (0.090, 0.192), (0.046, 0.194), (0.004, 0.194)]
    b.add_lathe(crown, segs=18, rx_scale=0.98, ry_scale=1.06, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    # Leather strap band + front buckle
    b.add_lathe([(0.107, 0.120), (0.109, 0.136)], segs=18, rx_scale=0.98, ry_scale=1.06, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_buckle(Vector((0.0, 0.117, 0.128)), Vector((0, 1, 0)), w=0.024, h=0.018)
    # Short angled cadet visor + 3 metal piercing rings on visor edge!
    v_rings = []
    for t in (0.0, 0.5, 1.0):
        ring = []
        for k in range(11):
            a = math.radians(22.0 + 136.0 * k / 10.0)
            r = 0.106 + 0.056 * t * math.sin(a)
            z = 0.118 - 0.016 * t * math.sin(a)
            ring.append(Vector((r * math.cos(a), r * 1.06 * math.sin(a), z)))
        v_rings.append(ring)
    b.add_grid(v_rings, closed_u=False, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    for off_x in (-0.046, -0.028, -0.010):
        ring_pts = [Vector((off_x, 0.166 + 0.008 * math.cos(a), 0.102 + 0.008 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 9)[:-1]]
        b.add_tube(ring_pts, 0.0018, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Trailing rear-side rebel buckle straps (StrapDyn_L/R_01..03)
    for side, cname in ((-1.0, "StrapDyn_L"), (1.0, "StrapDyn_R")):
        pts = [
            Vector((side * 0.072, -0.088, 0.124)),
            Vector((side * 0.082, -0.118, 0.076)),
            Vector((side * 0.086, -0.136, 0.018)),
            Vector((side * 0.088, -0.148, -0.042)),
        ]
        b.add_ribbon_strip(pts, [0.014, 0.014, 0.013, 0.011], thickness=0.0024,
                           up_hint=Vector((0, -1, 0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           chain_name=cname, n_bones=3)
        b.add_buckle(Vector((side * 0.078, -0.106, 0.098)), Vector((0, -1, 0)), w=0.016, h=0.014,
                     chain_name=cname, chain_t=0.28)


def build_hat_09a_french_ribbon_beret(b: SocketMeshBuilder):
    """H1: French Ribbon Beret — jauntily tilted wool/velvet beret + gold star badge & fluttering back ribbon bow."""
    tilt = (math.radians(-7.0), math.radians(14.0), 0.0)
    ctr = Vector((0.014, -0.004, 0.128))
    rot = Euler(tilt, "XYZ").to_matrix()
    # Snug contrast beret headband
    b.add_lathe([(0.103, -0.008), (0.106, 0.008), (0.105, 0.016)], segs=20, center=ctr, tilt_euler=tilt,
                rx_scale=0.98, ry_scale=1.04, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    # Smooth puffed Parisian beret disc + classic little top stem pip
    beret_prof = [
        (0.105, 0.014),
        (0.146, 0.030),
        (0.156, 0.052),
        (0.132, 0.072),
        (0.082, 0.084),
        (0.024, 0.088),
        (0.004, 0.089),
    ]
    b.add_lathe(beret_prof, segs=24, center=ctr, tilt_euler=tilt, rx_scale=1.02, ry_scale=1.05,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)
    stem_p = ctr + rot @ Vector((0.0, 0.0, 0.088))
    b.add_tube([stem_p, stem_p + rot @ Vector((0.004, -0.003, 0.016))], [0.0032, 0.0020], segs=5,
               mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    # Gleaming gold star emblem on front-left beret brow
    star_p = ctr + rot @ Vector((-0.098, 0.088, 0.034))
    b.add_star(star_p, radius=0.016, rot_euler=(0.0, 0.0, math.radians(-35.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Rear-side satin bow + twin fluttering ribbon streamers
    bow_p = ctr + rot @ Vector((-0.018, -0.114, 0.012))
    b.add_bow(bow_p, rot @ Vector((0, -1, 0)), span=0.054, height=0.022, pal_uv2=PAL_SECONDARY, knot_pal=PAL_TRIM)
    for side, cname in ((-1.0, "RibbonDyn_L"), (1.0, "RibbonDyn_R")):
        r_pts = [
            bow_p + Vector((side * 0.014, -0.004, -0.004)),
            bow_p + Vector((side * 0.028, -0.026, -0.045)),
            bow_p + Vector((side * 0.038, -0.040, -0.095)),
        ]
        b.add_ribbon_strip(r_pts, [0.013, 0.016, 0.013], mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           up_hint=Vector((0, -1, 0.25)), chain_name=cname, n_bones=2)


def build_hat_09b_catear_velvet_headband(b: SocketMeshBuilder):
    """H2: Cat-Ear Velvet Headband — plush anime neko-ear headband + satin bows & jingling golden bells (0 hair squash!)."""
    # Velvet headband arch sitting snugly on upper hair dome
    hb_pts = [
        Vector((0.106 * math.sin(a), -0.006 + 0.012 * math.cos(a), 0.108 + 0.068 * math.cos(a)))
        for a in np.linspace(-math.radians(82.0), math.radians(82.0), 17)
    ]
    b.add_ribbon_strip(hb_pts, 0.015, thickness=0.0045, up_hint=Vector((0, 1, 0)),
                       mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, flutter_start=0.0, flutter_end=0.0)
    # Twin 3D plush neko ears + inner pink ear fluff + side bows & swinging golden bells
    for s, cname in ((-1.0, "BellDyn_L"), (1.0, "BellDyn_R")):
        ang_e = s * math.radians(38.0)
        eb = Vector((0.108 * math.sin(ang_e), 0.004, 0.108 + 0.068 * math.cos(ang_e)))
        out_u = Vector((math.sin(ang_e), 0.08, math.cos(ang_e))).normalized()
        lat_u = Vector((math.cos(ang_e) * s, 0.0, -math.sin(ang_e) * s)).normalized()
        fwd_u = Vector((0.0, 1.0, 0.0))
        # Outer velvet cat ear cone (4 cross-section rings tapering to cute pointed ear tip)
        ear_rings = []
        for tv, w_s, d_s in ((0.0, 0.028, 0.014), (0.35, 0.025, 0.013), (0.72, 0.015, 0.009), (1.0, 0.0025, 0.0025)):
            ec = eb + out_u * (0.056 * tv) + fwd_u * (0.004 * math.sin(tv * math.pi))
            ring = [
                ec - lat_u * w_s - fwd_u * (d_s * 0.6),
                ec - lat_u * (w_s * 0.65) + fwd_u * d_s,
                ec + fwd_u * (d_s * 0.35),
                ec + lat_u * (w_s * 0.65) + fwd_u * d_s,
                ec + lat_u * w_s - fwd_u * (d_s * 0.6),
                ec - fwd_u * d_s,
            ]
            ear_rings.append(ring)
        b.add_grid(ear_rings, closed_u=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True, flip_normal=(s < 0))
        # Inner pink/secondary ear triangle hollow on front face
        in_pts = [eb + out_u * 0.008 + fwd_u * 0.010, eb + out_u * 0.044 + fwd_u * 0.008]
        b.add_ribbon_strip(in_pts, [0.026, 0.005], thickness=0.0035, up_hint=fwd_u,
                           mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, flutter_start=0.0, flutter_end=0.0)
        # Cute side ribbon bow + dangling golden neko bell
        bow_c = eb + lat_u * 0.020 + fwd_u * 0.013
        b.add_bow(bow_c, fwd_u, up_dir=out_u, span=0.030, height=0.014, pal_uv2=PAL_SECONDARY, knot_pal=PAL_TRIM)
        b_p0 = bow_c + Vector((0.0, 0.002, -0.003))
        b_p1 = bow_c + Vector((s * 0.004, 0.003, -0.014))
        b.register_chain(cname, [b_p0, b_p1], 1)
        b.add_pearl(b_p1, radius=0.0072, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name=cname, chain_t=1.0)


# ---------------------------------------------------------------------------
# 4. CROWNS & TIARAS (8 Items in HairRoot space)
# ---------------------------------------------------------------------------

def build_crown_01a_sovereign_imperial(b: SocketMeshBuilder):
    """Sovereign Imperial Crown: velvet cap + gold circlet + 4 pearl arches + orb & cross."""
    # Base gold circlet band
    b.add_lathe([(0.072, 0.156), (0.078, 0.172), (0.074, 0.184)], segs=18, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Velvet inner cap
    b.add_lathe([(0.070, 0.164), (0.072, 0.194), (0.056, 0.218), (0.004, 0.224)], segs=14,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True)
    # 4 pearl-studded imperial arches meeting at top orb
    for k in range(4):
        a = k * math.pi * 0.5
        arch = [Vector((0.076 * math.cos(t) * math.cos(a), 0.076 * math.cos(t) * math.sin(a),
                        0.178 + 0.060 * math.sin(t))) for t in np.linspace(0.0, math.pi * 0.5, 6)]
        b.add_tube(arch, 0.0042, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        for p in arch[1:-1]:
            b.add_pearl(p + Vector((0, 0, 0.0045)), 0.0036, pal_uv2=PAL_TRIM)
    # Front/cardinal gems + top monde orb & cross
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        b.add_gem(Vector((0.078 * math.cos(a), 0.078 * math.sin(a), 0.170)), rx=0.006, ry=0.005, rz=0.008,
                  rot_euler=(0, 0, a), gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    b.add_pearl(Vector((0, 0, 0.242)), 0.010, pal_uv2=PAL_PRIMARY)
    b.add_tube([Vector((0, 0, 0.248)), Vector((0, 0, 0.274))], 0.0026, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    b.add_tube([Vector((-0.011, 0, 0.264)), Vector((0.011, 0, 0.264))], 0.0024, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)


def build_crown_01b_gothic_high_spire(b: SocketMeshBuilder):
    """Gothic High-Spire Crown: open high-spire gold & ruby crown."""
    b.add_lathe([(0.074, 0.156), (0.078, 0.172), (0.075, 0.180)], segs=18, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # 8 alternating tall gothic spires & trefoil points
    for k in range(8):
        a = 2.0 * math.pi * k / 8.0
        tall = (k % 2 == 0)
        h = 0.068 if tall else 0.040
        r_base = 0.076
        r_tip = 0.088 if tall else 0.080
        pts = [
            Vector((r_base * math.cos(a), r_base * math.sin(a), 0.176)),
            Vector(((r_base + r_tip) * 0.5 * math.cos(a), (r_base + r_tip) * 0.5 * math.sin(a), 0.176 + h * 0.55)),
            Vector((r_tip * math.cos(a), r_tip * math.sin(a), 0.176 + h)),
        ]
        b.add_tube(pts, [0.0055, 0.0038, 0.0012], segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        if tall:
            b.add_gem(pts[1] + Vector((0.004 * math.cos(a), 0.004 * math.sin(a), 0)),
                      rx=0.005, ry=0.004, rz=0.008, rot_euler=(0, 0, a), gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
            b.add_pearl(pts[-1], 0.0035, pal_uv2=PAL_TRIM)


def build_crown_02a_filigree_amethyst_tiara(b: SocketMeshBuilder):
    """Filigree Amethyst Tiara: heart-scroll gold & amethyst gem tiara."""
    # Curved open-back tiara headband
    arc = [Vector((0.098 * math.sin(a), 0.098 * math.cos(a) - 0.004, 0.140 + 0.024 * math.cos(a)))
           for a in np.linspace(-math.radians(105), math.radians(105), 16)]
    b.add_tube(arc, 0.0036, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Center peaked filigree heart-scroll arch
    for s in (-1.0, 1.0):
        scroll = [
            Vector((0.0, 0.096, 0.214)),
            Vector((s * 0.022, 0.094, 0.200)),
            Vector((s * 0.044, 0.084, 0.174)),
            Vector((s * 0.068, 0.062, 0.166)),
            Vector((s * 0.088, 0.032, 0.152)),
        ]
        b.add_tube(scroll, [0.0034, 0.0038, 0.0034, 0.0028, 0.0022], segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        b.add_gem(Vector((s * 0.038, 0.088, 0.176)), rx=0.005, ry=0.004, rz=0.007, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
    # Center large amethyst teardrop gem + pearl finial
    b.add_gem(Vector((0.0, 0.098, 0.188)), rx=0.009, ry=0.006, rz=0.014, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
    b.add_pearl(Vector((0.0, 0.096, 0.218)), 0.0045, pal_uv2=PAL_TRIM)


def build_crown_02b_winged_swan_tiara(b: SocketMeshBuilder):
    """Winged Swan Tiara: silver-white winged diamond tiara."""
    arc = [Vector((0.098 * math.sin(a), 0.098 * math.cos(a) - 0.004, 0.142 + 0.022 * math.cos(a)))
           for a in np.linspace(-math.radians(105), math.radians(105), 16)]
    b.add_tube(arc, 0.0036, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Center diamond star
    b.add_gem(Vector((0.0, 0.098, 0.184)), rx=0.009, ry=0.005, rz=0.014, gem_pal=PAL_TRIM, bezel_pal=PAL_PRIMARY)
    # Twin sculpted swan wings arching back from forehead
    for s in (-1.0, 1.0):
        b.add_wing(Vector((s * 0.014, 0.094, 0.172)), s, span=0.086, chord=0.028,
                   sweep_back=0.068, lift_z=0.044, n_feathers=4, mat_idx=MAT_METAL,
                   pal_uv2=PAL_SECONDARY, trim_pal=PAL_TRIM)


def build_crown_03a_elven_laurel_circlet(b: SocketMeshBuilder):
    """Elven Laurel Circlet: gilded olive-laurel brow circlet + emerald drop."""
    # Delicate brow band wrapping full cranium
    band = [Vector((0.100 * math.cos(a), 0.105 * math.sin(a), 0.128 + 0.014 * (1.0 - math.sin(a))))
            for a in np.linspace(0.0, 2.0 * math.pi, 24)[:-1]]
    b.add_tube(band, 0.0028, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Alternating gilded laurel leaves sweeping back along both temples
    for s in (-1.0, 1.0):
        for k in range(6):
            a = math.radians(82.0 - k * 20.0) if s > 0 else math.radians(98.0 + k * 20.0)
            p = Vector((0.102 * math.cos(a), 0.107 * math.sin(a), 0.130 + 0.012 * (1.0 - math.sin(a))))
            tang = Vector((-math.sin(a), math.cos(a), 0.25)) * (-s)
            b.add_leaf(p, tang + Vector((0, 0, 0.45)), length=0.024, width=0.009,
                       up_dir=Vector((math.cos(a), math.sin(a), 0.2)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Forehead emerald teardrop pendant
    b.add_gem(Vector((0.0, 0.108, 0.120)), rx=0.008, ry=0.005, rz=0.012, gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)


def build_crown_03b_floral_ribbon_wreath(b: SocketMeshBuilder):
    """Floral Ribbon Wreath: woven pastel roses + leaves + trailing physics ribbons."""
    # Woven vine ring
    ring = [Vector((0.102 * math.cos(a), 0.106 * math.sin(a), 0.140)) for a in np.linspace(0, 2 * math.pi, 22)[:-1]]
    b.add_tube(ring, 0.0052, segs=5, closed_path=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    # 7 blooming pastel roses around the wreath
    for k in range(7):
        a = math.pi * 0.5 + 2.0 * math.pi * k / 7.0
        nrm = Vector((math.cos(a), math.sin(a), 0.45)).normalized()
        p = Vector((0.104 * math.cos(a), 0.108 * math.sin(a), 0.144))
        b.add_rose(p, radius=0.016, normal_dir=nrm, petal_pal=(PAL_SECONDARY if k % 2 == 0 else PAL_TRIM), core_pal=PAL_TRIM)
    # Trailing rear physics ribbons (RibbonDyn_L/R_01..03)
    for side, cname in ((-1.0, "RibbonDyn_L"), (1.0, "RibbonDyn_R")):
        pts = [
            Vector((side * 0.018, -0.108, 0.136)),
            Vector((side * 0.036, -0.140, 0.088)),
            Vector((side * 0.048, -0.165, 0.024)),
            Vector((side * 0.056, -0.180, -0.046)),
        ]
        b.add_ribbon_strip(pts, [0.014, 0.018, 0.020, 0.016], mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
                           up_hint=Vector((0, -1, 0.2)), chain_name=cname, n_bones=3)


def build_crown_04a_mini_tilted_coronet(b: SocketMeshBuilder):
    """Mini Tilted Coronet: jaunty side-tilted mini gold idol crown + ribbon bow."""
    ctr = Vector((-0.056, 0.014, 0.168))
    tilt = (math.radians(10.0), math.radians(-26.0), 0.0)
    rot = Euler(tilt, "XYZ").to_matrix()
    b.add_lathe([(0.030, 0.0), (0.034, 0.014), (0.038, 0.026)], segs=14, center=ctr, tilt_euler=tilt,
                mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # 6 mini fleur points + pearl tips
    for k in range(6):
        a = 2.0 * math.pi * k / 6.0
        p0 = ctr + rot @ Vector((0.035 * math.cos(a), 0.035 * math.sin(a), 0.022))
        p1 = ctr + rot @ Vector((0.042 * math.cos(a), 0.042 * math.sin(a), 0.048))
        b.add_tube([p0, p1], [0.0042, 0.0018], segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        b.add_pearl(p1, 0.0038, pal_uv2=PAL_TRIM)
    # Cushion velvet top + satin side bow
    b.add_lathe([(0.028, 0.012), (0.026, 0.032), (0.004, 0.038)], segs=10, center=ctr, tilt_euler=tilt,
                mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True)
    b.add_bow(ctr + rot @ Vector((-0.036, 0.010, 0.008)), rot @ Vector((-1, 0.3, 0)), span=0.038, height=0.016,
              pal_uv2=PAL_SECONDARY, knot_pal=PAL_TRIM)


def build_crown_04b_winged_ruby_diadem(b: SocketMeshBuilder):
    """Winged Ruby Diadem: winged ruby heart forehead diadem."""
    # Delicate gold brow chain
    arc = [Vector((0.100 * math.sin(a), 0.104 * math.cos(a), 0.132 + 0.018 * (1.0 - math.cos(a))))
           for a in np.linspace(-math.radians(95), math.radians(95), 16)]
    b.add_tube(arc, 0.0026, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Center sculpted ruby heart gem
    b.add_heart(Vector((0.0, 0.108, 0.136)), scale=0.016, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    # Twin filigree gold angel wings sweeping out from heart
    for s in (-1.0, 1.0):
        b.add_wing(Vector((s * 0.016, 0.105, 0.138)), s, span=0.068, chord=0.022,
                   sweep_back=0.044, lift_z=0.032, n_feathers=4, mat_idx=MAT_METAL,
                   pal_uv2=PAL_PRIMARY, trim_pal=PAL_TRIM)


# ---------------------------------------------------------------------------
# 5. EYEWEAR (8 Items in eyewear_eyes space: origin=nose bridge, +X right, +Y front, +Z up)
# ---------------------------------------------------------------------------

def _add_temple_arms(b: SocketMeshBuilder, x_outer=0.064, y_front=0.004, z_level=0.004,
                     mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, radius=0.0018):
    """Standard contoured temple arms hooking cleanly over ears."""
    for s in (-1.0, 1.0):
        pts = [
            Vector((s * x_outer, y_front, z_level)),
            Vector((s * (x_outer + 0.014), -0.028, z_level + 0.002)),
            Vector((s * (x_outer + 0.022), -0.078, z_level + 0.003)),
            Vector((s * (x_outer + 0.020), -0.106, z_level - 0.012)),
            Vector((s * (x_outer + 0.016), -0.114, z_level - 0.028)),
        ]
        b.add_tube(pts, radius, segs=4, mat_idx=mat_idx, pal_uv2=pal_uv2)


def _add_lens_disc(b: SocketMeshBuilder, cx, cy, cz, rx, rz, segs=12, pal_uv2=PAL_SECONDARY):
    """Flat/slightly cambered translucent eyewear lens using mat_sheer."""
    v_ctr = b.bm.verts.new(Vector((cx, cy + 0.0012, cz)))
    b.vert_bind[v_ctr] = (None, 0.0)
    rim = []
    for k in range(segs):
        a = 2.0 * math.pi * k / segs
        v = b.bm.verts.new(Vector((cx + rx * math.cos(a), cy, cz + rz * math.sin(a))))
        b.vert_bind[v] = (None, 0.0)
        rim.append(v)
    for k in range(segs):
        a, c = rim[k], rim[(k + 1) % segs]
        for tri in ([v_ctr, a, c], [v_ctr, c, a]):
            try:
                f = b.bm.faces.new(tri)
                f.material_index = MAT_SHEER
                f.smooth = True
                b._set_loop_uvs(f, [0.5, 0.0, 1.0], [0.0, 0.0, 0.0], pal_uv2)
            except ValueError:
                pass


def build_eyewear_01a_scholar_halfrim(b: SocketMeshBuilder):
    """Scholar Half-Rim Spectacles: delicate gold upper-rim oval frames + nose bridge + sheer lenses."""
    # Arched nose bridge
    b.add_tube([Vector((-0.012, 0.006, 0.002)), Vector((0.0, 0.008, 0.006)), Vector((0.012, 0.006, 0.002))],
               0.0016, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for s in (-1.0, 1.0):
        cx = s * 0.036
        # Upper half-rim brow bar
        top_arc = [Vector((cx + 0.025 * math.cos(a), 0.006, -0.002 + 0.017 * math.sin(a)))
                   for a in np.linspace(math.radians(-10), math.radians(190), 12)]
        b.add_tube(top_arc, 0.0022, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        # Ultra-fine lower wire rim
        bot_arc = [Vector((cx + 0.025 * math.cos(a), 0.006, -0.002 + 0.017 * math.sin(a)))
                   for a in np.linspace(math.radians(190), math.radians(350), 10)]
        b.add_tube(bot_arc, 0.0010, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
        _add_lens_disc(b, cx, 0.0055, -0.002, 0.024, 0.016, pal_uv2=PAL_SECONDARY)
    _add_temple_arms(b, x_outer=0.061, y_front=0.006, z_level=0.002, pal_uv2=PAL_PRIMARY)


def build_eyewear_01b_alchemist_round_chains(b: SocketMeshBuilder):
    """Alchemist Round Glasses: full round gold wire frames + side temple chains (ChainDyn_L/R_01..02)."""
    b.add_tube([Vector((-0.013, 0.006, 0.003)), Vector((0.0, 0.008, 0.007)), Vector((0.013, 0.006, 0.003))],
               0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for s, cname in ((-1.0, "ChainDyn_L"), (1.0, "ChainDyn_R")):
        cx = s * 0.036
        rim = [Vector((cx + 0.022 * math.cos(a), 0.006, -0.002 + 0.022 * math.sin(a)))
               for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
        b.add_tube(rim, 0.0020, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        _add_lens_disc(b, cx, 0.0055, -0.002, 0.021, 0.021, pal_uv2=PAL_SECONDARY)
        # Hanging decorative temple chain
        c_pts = [
            Vector((s * 0.060, 0.004, 0.002)),
            Vector((s * 0.074, -0.026, -0.028)),
            Vector((s * 0.084, -0.062, -0.042)),
            Vector((s * 0.086, -0.092, -0.018)),
        ]
        b.register_chain(cname, c_pts, 2)
        b.add_tube(c_pts, 0.0014, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
                   flutter_fn=lambda t: 0.6 * math.sin(math.pi * t), chain_name=cname)
        b.add_pearl(c_pts[2], 0.0032, pal_uv2=PAL_TRIM, chain_name=cname, chain_t=0.65)
    _add_temple_arms(b, x_outer=0.058, y_front=0.006, z_level=0.002, pal_uv2=PAL_PRIMARY)


def build_eyewear_02a_brass_aviator_goggles(b: SocketMeshBuilder):
    """Brass Aviator Goggles: stitched leather cushion + thick brass cups + amber lenses + head strap."""
    # Center leather bridge
    b.add_tube([Vector((-0.014, 0.008, 0.002)), Vector((0.014, 0.008, 0.002))], 0.0045, segs=5,
               mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    for s in (-1.0, 1.0):
        cx = s * 0.036
        # Leather cushion backing + brass cup bezel
        b.add_lathe([(0.024, -0.008), (0.028, -0.002), (0.026, 0.005)], segs=14,
                    center=Vector((cx, 0.004, -0.001)), tilt_euler=(math.radians(90), 0, math.radians(-s * 8)),
                    mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
        b.add_lathe([(0.024, 0.004), (0.027, 0.012), (0.023, 0.015)], segs=14,
                    center=Vector((cx, 0.004, -0.001)), tilt_euler=(math.radians(90), 0, math.radians(-s * 8)),
                    mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
        _add_lens_disc(b, cx, 0.014, -0.001, 0.022, 0.022, pal_uv2=PAL_SECONDARY)
    # Wrapping elastic leather strap around head
    strap = [Vector((0.098 * math.cos(a), -0.095 + 0.105 * math.sin(a), 0.004))
             for a in np.linspace(math.radians(-16), math.radians(196), 18)]
    b.add_ribbon_strip(strap, 0.016, thickness=0.003, up_hint=Vector((0, 0, 1)),
                       mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, flutter_start=0.0, flutter_end=0.0)


def build_eyewear_02b_winged_crystal_visor(b: SocketMeshBuilder):
    """Winged Crystal Visor: sleek curved cyan crystal wind-visor + gold-winged side temples."""
    # Curved wrap-around crystal visor shield (mat_sheer)
    rings = []
    for z_off, w_scale in ((-0.018, 0.86), (-0.004, 1.0), (0.012, 0.96), (0.018, 0.78)):
        row = []
        for k in range(13):
            a = math.radians(-62.0 + 124.0 * k / 12.0) * w_scale
            r = 0.088
            row.append(Vector((r * math.sin(a), -0.074 + r * math.cos(a), z_off)))
        rings.append(row)
    b.add_grid(rings, closed_u=False, mat_idx=MAT_SHEER, pal_uv2=PAL_SECONDARY)
    # Gold brow crest bar + swept miniature wings at temples
    brow = [Vector((0.090 * math.sin(a), -0.073 + 0.090 * math.cos(a), 0.017))
            for a in np.linspace(math.radians(-58), math.radians(58), 13)]
    b.add_tube(brow, 0.0032, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for s in (-1.0, 1.0):
        b.add_wing(Vector((s * 0.072, -0.014, 0.008)), s, span=0.044, chord=0.018,
                   sweep_back=0.048, lift_z=0.020, n_feathers=3, mat_idx=MAT_METAL,
                   pal_uv2=PAL_TRIM, trim_pal=PAL_PRIMARY)
    _add_temple_arms(b, x_outer=0.072, y_front=-0.016, z_level=0.006, pal_uv2=PAL_PRIMARY)


def build_eyewear_03a_noble_chain_monocle(b: SocketMeshBuilder):
    """Noble Chain Monocle: right-eye fine gold monocle + 3-bone draping ear-chain (ChainDyn_01..03)."""
    cx = 0.036
    rim = [Vector((cx + 0.021 * math.cos(a), 0.006, -0.002 + 0.021 * math.sin(a)))
           for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
    b.add_tube(rim, 0.0022, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Filigree gallery loop at outer edge
    b.add_pearl(Vector((cx + 0.023, 0.006, -0.002)), 0.0030, pal_uv2=PAL_TRIM)
    _add_lens_disc(b, cx, 0.0055, -0.002, 0.020, 0.020, pal_uv2=PAL_SECONDARY)
    # 3-bone draping gold chain sweeping down cheek toward ear
    c_pts = [
        Vector((cx + 0.023, 0.005, -0.003)),
        Vector((0.074, -0.012, -0.034)),
        Vector((0.088, -0.044, -0.056)),
        Vector((0.092, -0.078, -0.044)),
        Vector((0.090, -0.104, -0.016)),
    ]
    b.register_chain("ChainDyn", c_pts, 3)
    b.add_tube(c_pts, 0.0014, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
               flutter_fn=lambda t: 0.75 * math.sin(math.pi * t), chain_name="ChainDyn")


def build_eyewear_03b_clockwork_loupe_monocle(b: SocketMeshBuilder):
    """Clockwork Loupe Monocle: ornate brass multi-lens gear monocle + leather headband."""
    cx = 0.036
    # Main stepped brass loupe barrel
    b.add_lathe([(0.021, -0.004), (0.024, 0.004), (0.022, 0.016), (0.018, 0.018)], segs=14,
                center=Vector((cx, 0.004, -0.002)), tilt_euler=(math.radians(90), 0, 0),
                mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    _add_lens_disc(b, cx, 0.016, -0.002, 0.017, 0.017, pal_uv2=PAL_SECONDARY)
    # Flip-out secondary precision magnifier lens on outer pivot
    b.add_lathe([(0.011, -0.002), (0.013, 0.002), (0.011, 0.004)], segs=10,
                center=Vector((cx + 0.022, 0.018, 0.012)), tilt_euler=(math.radians(82), 0, math.radians(-22)),
                mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    _add_lens_disc(b, cx + 0.022, 0.021, 0.012, 0.010, 0.010, pal_uv2=PAL_SECONDARY)
    # Mini brass gear teeth accents
    for k in range(6):
        a = 2.0 * math.pi * k / 6.0
        b.add_pearl(Vector((cx + 0.026 * math.cos(a), 0.008, -0.002 + 0.026 * math.sin(a))), 0.0026, pal_uv2=PAL_TRIM)
    _add_temple_arms(b, x_outer=0.060, y_front=0.004, z_level=0.002, pal_uv2=PAL_PRIMARY)


def build_eyewear_04a_butterfly_masquerade(b: SocketMeshBuilder):
    """Butterfly Masquerade Mask: filigree gold butterfly domino mask + tinted wing-mesh."""
    # Sculpted domino bridge + upper/lower butterfly wing scrolls
    b.add_gem(Vector((0.0, 0.009, 0.006)), rx=0.006, ry=0.004, rz=0.009, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
    for s in (-1.0, 1.0):
        # Upper flared butterfly wing rim
        u_rim = [
            Vector((0.0, 0.008, 0.006)),
            Vector((s * 0.026, 0.009, 0.022)),
            Vector((s * 0.056, 0.004, 0.036)),
            Vector((s * 0.078, -0.008, 0.026)),
            Vector((s * 0.068, -0.004, 0.004)),
            Vector((s * 0.052, 0.004, -0.018)),
            Vector((s * 0.022, 0.008, -0.016)),
            Vector((0.0, 0.008, -0.004)),
        ]
        b.add_tube(u_rim, 0.0028, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        # Inner gold scroll filigree
        scroll = [Vector((s * 0.038, 0.008, 0.020)), Vector((s * 0.064, 0.001, 0.022)), Vector((s * 0.056, 0.002, 0.006))]
        b.add_tube(scroll, 0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
        # Translucent lace/sheer wing corner fill (keeps eye cutout open!)
        b.add_ribbon_strip(
            [Vector((s * 0.050, 0.004, 0.026)), Vector((s * 0.072, -0.006, 0.024)), Vector((s * 0.064, -0.002, 0.008))],
            [0.012, 0.018, 0.010], thickness=0.0012, up_hint=Vector((0, 1, 0)),
            mat_idx=MAT_SHEER, pal_uv2=PAL_SECONDARY
        )
    _add_temple_arms(b, x_outer=0.068, y_front=-0.004, z_level=0.006, pal_uv2=PAL_PRIMARY)


def build_eyewear_04b_rose_heart_shades(b: SocketMeshBuilder):
    """Rose Heart Shades: rimless rose-gradient heart salon sunglasses w/ pearl studs."""
    b.add_tube([Vector((-0.012, 0.007, 0.003)), Vector((0.0, 0.009, 0.006)), Vector((0.012, 0.007, 0.003))],
               0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    for s in (-1.0, 1.0):
        cx = s * 0.037
        # Heart lens perimeter (mat_sheer + delicate gold wire border)
        h_pts = []
        for k in range(14):
            t = 2.0 * math.pi * k / 14.0
            hx = cx + (16.0 * (math.sin(t) ** 3) / 16.0) * 0.025
            hz = -0.002 + ((13.0 * math.cos(t) - 5.0 * math.cos(2 * t) - 2.0 * math.cos(3 * t) - math.cos(4 * t)) / 16.0) * 0.024
            h_pts.append(Vector((hx, 0.007, hz)))
        b.add_tube(h_pts, 0.0016, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        # Heart sheer lens fill
        vc = b.bm.verts.new(Vector((cx, 0.0075, -0.002)))
        b.vert_bind[vc] = (None, 0.0)
        rv = [b.bm.verts.new(p) for p in h_pts]
        for v in rv:
            b.vert_bind[v] = (None, 0.0)
        for k in range(len(rv)):
            for tri in ([vc, rv[k], rv[(k + 1) % len(rv)]], [vc, rv[(k + 1) % len(rv)], rv[k]]):
                try:
                    f = b.bm.faces.new(tri)
                    f.material_index = MAT_SHEER
                    f.smooth = True
                    b._set_loop_uvs(f, [0.5, 0.0, 1.0], [0.0, 0.0, 0.0], PAL_SECONDARY)
                except ValueError:
                    pass
        # Pearl stud on outer heart lobe
        b.add_pearl(Vector((cx + s * 0.022, 0.009, 0.008)), 0.0036, pal_uv2=PAL_TRIM)
    _add_temple_arms(b, x_outer=0.062, y_front=0.007, z_level=0.004, pal_uv2=PAL_PRIMARY)


def build_eyewear_05a_cateye_idol_sunglasses(b: SocketMeshBuilder):
    """E1: Cat-Eye Idol Sunglasses — upswept glossy cat-eye frames + gold star wing-tips & crystal-clear tinted lenses."""
    b.add_tube([Vector((-0.012, 0.007, 0.002)), Vector((0.0, 0.009, 0.006)), Vector((0.012, 0.007, 0.002))],
               0.0020, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    for s in (-1.0, 1.0):
        cx = s * 0.037
        cat_pts = []
        for k in range(16):
            a = 2.0 * math.pi * k / 16.0
            ca, sa = math.cos(a), math.sin(a)
            outer_wing = max(0.0, ca * s) * max(0.0, sa + 0.15)
            px = cx + 0.025 * ca + s * 0.010 * (outer_wing ** 1.3)
            pz = -0.003 + 0.016 * sa + 0.013 * (outer_wing ** 1.4)
            cat_pts.append(Vector((px, 0.007, pz)))
        b.add_tube(cat_pts, 0.0028, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
        # Sheer crystal-clear tinted cat-eye lens fill
        vc = b.bm.verts.new(Vector((cx, 0.0072, -0.002)))
        b.vert_bind[vc] = (None, 0.0)
        rv = [b.bm.verts.new(p) for p in cat_pts]
        for v in rv:
            b.vert_bind[v] = (None, 0.0)
        for k in range(len(rv)):
            for tri in ([vc, rv[k], rv[(k + 1) % len(rv)]], [vc, rv[(k + 1) % len(rv)], rv[k]]):
                try:
                    f = b.bm.faces.new(tri)
                    f.material_index = MAT_SHEER
                    f.smooth = True
                    b._set_loop_uvs(f, [0.5, 0.0, 1.0], [0.0, 0.0, 0.0], PAL_SECONDARY)
                except ValueError:
                    pass
        # Tiny gold star charm on upswept outer cat-eye wing corner
        b.add_star(Vector((cx + s * 0.030, 0.0095, 0.013)), radius=0.0046, pal_uv2=PAL_TRIM)
    _add_temple_arms(b, x_outer=0.068, y_front=0.006, z_level=0.009, pal_uv2=PAL_PRIMARY, radius=0.0020)


# ---------------------------------------------------------------------------
# 6. EARRINGS (8 Canonical Units in right-earlobe space: origin=(0,0,0), dangle -Z, helix +Z/+X)
# ---------------------------------------------------------------------------

def build_earring_01a_bow_pearl_teardrop(b: SocketMeshBuilder):
    """Bow Pearl Teardrop: gold bow stud + baroque pearl drop (DropDyn_01)."""
    b.add_bow(Vector((0.002, 0.0, 0.0)), forward_dir=Vector((1, 0, 0)), span=0.016, height=0.008,
              mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, knot_pal=PAL_TRIM)
    pts = [Vector((0.002, 0.0, -0.002)), Vector((0.002, 0.0, -0.014)), Vector((0.002, 0.0, -0.026))]
    b.register_chain("DropDyn", pts, 1)
    b.add_tube(pts[:2], 0.0010, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, chain_name="DropDyn")
    # Baroque teardrop pearl
    prof = [(0.001, -0.010), (0.0065, -0.005), (0.0072, 0.0), (0.0048, 0.006), (0.0015, 0.010)]
    b.add_lathe(prof, segs=10, center=Vector((0.002, 0.0, -0.022)), mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY,
                chain_name="DropDyn", chain_t_fn=lambda tv, u: 1.0, cap_ends=True)


def build_earring_01b_twin_pearl_hook(b: SocketMeshBuilder):
    """Twin Pearl Hook: filigree shepherd hook + twin cascading pearls (DropDyn_01..02)."""
    hook = [Vector((-0.004, 0, 0.004)), Vector((0.002, 0, 0.007)), Vector((0.005, 0, 0.001)), Vector((0.003, 0, -0.006))]
    b.add_tube(hook, 0.0011, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    pts = [Vector((0.003, 0, -0.006)), Vector((0.003, 0, -0.020)), Vector((0.003, 0, -0.036))]
    b.register_chain("DropDyn", pts, 2)
    b.add_tube(pts, 0.0009, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="DropDyn")
    b.add_pearl(Vector((0.003, 0.004, -0.018)), 0.0048, pal_uv2=PAL_SECONDARY, chain_name="DropDyn", chain_t=0.5)
    b.add_pearl(Vector((0.003, -0.003, -0.034)), 0.0062, pal_uv2=PAL_SECONDARY, chain_name="DropDyn", chain_t=1.0)


def build_earring_02a_starlight_chandelier(b: SocketMeshBuilder):
    """Starlight Chandelier: 3-tier crystal & crescent-moon chandelier (DropDyn_01..03)."""
    b.add_gem(Vector((0.002, 0, 0.0)), rx=0.004, ry=0.004, rz=0.005, gem_pal=PAL_TRIM, bezel_pal=PAL_PRIMARY)
    pts = [Vector((0.002, 0, -0.004)), Vector((0.002, 0, -0.018)), Vector((0.002, 0, -0.034)), Vector((0.002, 0, -0.050))]
    b.register_chain("DropDyn", pts, 3)
    # Tier 1 crescent arc
    cres = [Vector((0.002, 0.010 * math.cos(a), -0.018 + 0.008 * math.sin(a))) for a in np.linspace(math.pi, 2 * math.pi, 9)]
    b.add_tube(cres, 0.0015, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, chain_name="DropDyn", chain_t_fn=lambda tv, u: 0.35)
    # Tier 2 center star + flanking crystal drops
    b.add_star(Vector((0.002, 0, -0.032)), radius=0.0085, rot_euler=(0, 0, math.pi * 0.5),
               pal_uv2=PAL_TRIM, chain_name="DropDyn", chain_t=0.72)
    for dy in (-0.009, 0.009):
        b.add_pearl(Vector((0.002, dy, -0.030)), 0.0030, pal_uv2=PAL_SECONDARY, chain_name="DropDyn", chain_t=0.7)
    # Tier 3 bottom crystal drop
    b.add_pearl(Vector((0.002, 0, -0.048)), 0.0045, pal_uv2=PAL_SECONDARY, chain_name="DropDyn", chain_t=1.0)


def build_earring_02b_ruby_gold_tassel(b: SocketMeshBuilder):
    """Ruby Gold Tassel: ruby prism stud + long swinging gold tassel (DropDyn_01..03)."""
    b.add_gem(Vector((0.003, 0, 0.0)), rx=0.005, ry=0.005, rz=0.007, gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    # Gold tassel bell cap
    b.add_lathe([(0.0025, 0.0), (0.0055, -0.008)], segs=8, center=Vector((0.003, 0, -0.007)),
                mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    pts = [Vector((0.003, 0, -0.013)), Vector((0.003, 0, -0.028)), Vector((0.003, 0, -0.044)), Vector((0.003, 0, -0.058))]
    b.register_chain("DropDyn", pts, 3)
    # Sculpted multi-strand tassel skirt
    tassel = [(0.0048, -0.014), (0.0062, -0.030), (0.0074, -0.046), (0.0080, -0.058)]
    b.add_lathe(tassel, segs=10, center=Vector((0.003, 0, 0.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
                flutter_fn=lambda t: t, chain_name="DropDyn", cap_ends=True)


def build_earring_03a_valkyrie_wing_cuff(b: SocketMeshBuilder):
    """Valkyrie Wing Cuff: full-helix feathered gold wing ear-cuff."""
    # Ear-helix hugger arch
    arch = [Vector((0.002 + 0.004 * math.sin(a), -0.006 + 0.010 * math.sin(a), 0.022 * a / math.pi))
            for a in np.linspace(0, math.pi, 9)]
    b.add_tube(arch, 0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Feathered golden wing sweeping upward & backward along the ear helix
    b.add_wing(Vector((0.004, -0.002, 0.012)), 1.0, span=0.024, chord=0.014,
               sweep_back=0.026, lift_z=0.032, n_feathers=4, mat_idx=MAT_METAL,
               pal_uv2=PAL_TRIM, trim_pal=PAL_PRIMARY)
    b.add_gem(Vector((0.004, 0.002, 0.002)), rx=0.0035, ry=0.0035, rz=0.005, gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)


def build_earring_03b_sword_rose_climber(b: SocketMeshBuilder):
    """Sword Rose Climber: silver rapier-sword & thorny rose helix climber."""
    # Silver rapier blade climbing diagonally up the ear
    blade = [Vector((0.004, 0.006, -0.016)), Vector((0.005, 0.000, 0.008)), Vector((0.006, -0.010, 0.036))]
    b.add_ribbon_strip(blade, [0.0028, 0.0036, 0.0008], thickness=0.0014, up_hint=Vector((1, 0, 0)),
                       mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, flutter_start=0.0, flutter_end=0.0)
    # Ornate rapier crossguard & pommel
    b.add_tube([Vector((0.004, -0.005, -0.006)), Vector((0.004, 0.012, -0.002))], 0.0016, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    b.add_pearl(Vector((0.004, 0.007, -0.018)), 0.0026, pal_uv2=PAL_TRIM)
    # Crimson rose blooming on the hilt
    b.add_rose(Vector((0.006, 0.002, 0.004)), radius=0.0075, normal_dir=Vector((1, 0, 0)),
               mat_idx=MAT_CLOTH, petal_pal=PAL_SECONDARY, core_pal=PAL_TRIM)


def build_earring_04a_twisted_hoop_heart(b: SocketMeshBuilder):
    """Twisted Hoop Heart: twisted gold rope hoop + swinging ruby heart (DropDyn_01)."""
    hoop = [Vector((0.003 + 0.0012 * math.sin(6 * a), 0.014 * math.cos(a), -0.014 + 0.014 * math.sin(a)))
            for a in np.linspace(0, 2 * math.pi, 18)[:-1]]
    b.add_tube(hoop, 0.0022, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    pts = [Vector((0.003, 0, -0.028)), Vector((0.003, 0, -0.040))]
    b.register_chain("DropDyn", pts, 1)
    b.add_heart(Vector((0.003, 0, -0.036)), scale=0.0085, rot_euler=(0, 0, math.pi * 0.5),
                mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY, chain_name="DropDyn", chain_t=1.0)


def build_earring_04b_heraldic_enamel_huggie(b: SocketMeshBuilder):
    """Heraldic Enamel Huggie: wide royal enamel & gold-star huggie hoop."""
    # Thick wide huggie cuff band around earlobe
    rings = []
    for x_off in (-0.0035, 0.0035):
        row = [Vector((0.003 + x_off, 0.010 * math.cos(a), -0.008 + 0.010 * math.sin(a)))
               for a in np.linspace(0, 2 * math.pi, 14)[:-1]]
        rings.append(row)
    b.add_grid(rings, closed_u=True, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    # Twin gold border rims
    for x_off in (-0.0038, 0.0038):
        rim = [Vector((0.003 + x_off, 0.0105 * math.cos(a), -0.008 + 0.0105 * math.sin(a)))
               for a in np.linspace(0, 2 * math.pi, 14)[:-1]]
        b.add_tube(rim, 0.0014, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    b.add_star(Vector((0.003, 0.0115, -0.008)), radius=0.0045, pal_uv2=PAL_TRIM)


def build_earring_05a_classic_gem_studs(b: SocketMeshBuilder):
    """J1a: Classic Gem Studs — faceted solitaire gem stud in sculpted 4-prong royal gold basket."""
    # Gold crown basket + 4 prongs gripping the faceted solitaire gem
    b.add_lathe([(0.0020, -0.002), (0.0056, 0.001), (0.0052, 0.0035)], segs=10,
                center=Vector((0.002, 0.0, 0.0)), tilt_euler=(0.0, math.radians(90.0), 0.0),
                mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    b.add_gem(Vector((0.0055, 0.0, 0.0)), rx=0.0058, ry=0.0058, rz=0.0048,
              rot_euler=(0.0, math.radians(90.0), 0.0), gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    for k in range(4):
        ang = math.pi * 0.25 + k * math.pi * 0.5
        p_pr = Vector((0.0062, 0.0056 * math.cos(ang), 0.0056 * math.sin(ang)))
        b.add_pearl(p_pr, radius=0.0013, pal_uv2=PAL_TRIM)


def build_earring_05b_classic_big_hoops(b: SocketMeshBuilder):
    """J1b: Classic Big Hoops — sleek oversized polished 38mm anime idol hoops + pavé gem hinge."""
    # Earlobe pavé gem clasp hinge
    b.add_gem(Vector((0.003, 0.001, 0.0)), rx=0.0034, ry=0.0034, rz=0.0042, gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    pts_dyn = [Vector((0.003, 0.0, -0.002)), Vector((0.003, 0.0, -0.038))]
    b.register_chain("DropDyn", pts_dyn, 1)
    r_hoop = 0.019
    hoop = [
        Vector((0.0035, r_hoop * math.cos(a), -r_hoop + r_hoop * math.sin(a)))
        for a in np.linspace(0.0, 2.0 * math.pi, 22)[:-1]
    ]
    b.add_tube(hoop, 0.0021, segs=6, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY,
               chain_name="DropDyn", chain_t_fn=lambda tv, u: max(0.0, min(1.0, (0.002 - (-r_hoop + r_hoop * math.sin(2.0 * math.pi * tv))) / 0.038)))
    # Subtle inner bevel accent arc at bottom of hoop
    bot_arc = [
        Vector((0.0035, (r_hoop - 0.0018) * math.cos(a), -r_hoop + (r_hoop - 0.0018) * math.sin(a)))
        for a in np.linspace(math.radians(215.0), math.radians(325.0), 8)
    ]
    b.add_tube(bot_arc, 0.0010, segs=4, closed_path=False, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
               chain_name="DropDyn", chain_t_fn=lambda tv, u: 1.0)


# ---------------------------------------------------------------------------
# 7. BRACELETS (8 Canonical Units around wrist axis +Z, dorsal +Y, inner radius >= wrist_r)
# ---------------------------------------------------------------------------

def build_bracelet_01a_triple_gold_bangles(b: SocketMeshBuilder, rx: float, ry: float):
    """Triple Gold Bangles: 3 stacked engraved gold hoops."""
    for dz, tilt_x, pal in ((-0.011, 0.06, PAL_PRIMARY), (0.0, -0.04, PAL_TRIM), (0.011, 0.05, PAL_SECONDARY)):
        pts = [Vector(((rx + 0.0018) * math.cos(a), (ry + 0.0018) * math.sin(a),
                       dz + 0.003 * math.sin(a) * tilt_x * 10.0)) for a in np.linspace(0, 2 * math.pi, 18)[:-1]]
        b.add_tube(pts, 0.0022, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=pal)


def build_bracelet_01b_coiled_laurel_armlet(b: SocketMeshBuilder, rx: float, ry: float):
    """Coiled Laurel Armlet: coiled golden olive-leaf wrist/forearm armlet."""
    n_pts = 26
    spiral = []
    for k in range(n_pts):
        t = k / (n_pts - 1)
        a = 2.0 * math.pi * 2.2 * t
        s_taper = 1.0 + 0.14 * (1.0 - t)
        z = -0.034 + 0.048 * t
        spiral.append(Vector(((rx + 0.0012) * s_taper * math.cos(a), (ry + 0.0012) * s_taper * math.sin(a), z)))
    b.add_tube(spiral, 0.0020, segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for k in range(2, n_pts - 1, 3):
        p = spiral[k]
        tang = (spiral[k + 1] - spiral[k - 1]).normalized()
        out = Vector((p.x, p.y, 0)).normalized()
        b.add_leaf(p, (tang + Vector((0, 0, 0.35))).normalized(), length=0.015, width=0.006,
                   up_dir=out, mat_idx=MAT_METAL, pal_uv2=(PAL_TRIM if k % 2 == 0 else PAL_SECONDARY))


def build_bracelet_02a_royal_charm_chain(b: SocketMeshBuilder, rx: float, ry: float):
    """Royal Charm Chain: gold link chain + dangling crown/star/gem charms (CharmDyn_A/B/C_01)."""
    ring = [Vector(((rx + 0.0016) * math.cos(a), (ry + 0.0016) * math.sin(a), 0.0))
            for a in np.linspace(0, 2 * math.pi, 18)[:-1]]
    b.add_tube(ring, 0.0020, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for ang_deg, cname, kind in ((-55, "CharmDyn_A", "star"), (0, "CharmDyn_B", "gem"), (55, "CharmDyn_C", "heart")):
        a = math.radians(ang_deg + 90.0)
        p0 = Vector(((rx + 0.0022) * math.cos(a), (ry + 0.0022) * math.sin(a), 0.0))
        out = Vector((math.cos(a), math.sin(a), 0.0))
        p1 = p0 + out * 0.014
        b.register_chain(cname, [p0, p1], 1)
        b.add_tube([p0, p1], 0.0010, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY, chain_name=cname)
        if kind == "star":
            b.add_star(p1, radius=0.0068, pal_uv2=PAL_TRIM, chain_name=cname, chain_t=1.0)
        elif kind == "gem":
            b.add_gem(p1, rx=0.0050, ry=0.0040, rz=0.0068, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM,
                      chain_name=cname, chain_t=1.0)
        else:
            b.add_heart(p1, scale=0.0068, pal_uv2=PAL_SECONDARY, chain_name=cname, chain_t=1.0)


def build_bracelet_02b_pearl_heart_locket(b: SocketMeshBuilder, rx: float, ry: float):
    """Pearl Heart Locket: pearl bead strand + swinging ruby-heart locket (CharmDyn_01)."""
    n_pearls = 14
    for k in range(n_pearls):
        a = 2.0 * math.pi * k / n_pearls
        p = Vector(((rx + 0.0030) * math.cos(a), (ry + 0.0030) * math.sin(a), 0.0))
        b.add_pearl(p, 0.0044, pal_uv2=PAL_PRIMARY)
    p0 = Vector((0.0, ry + 0.0045, 0.0))
    p1 = Vector((0.0, ry + 0.018, 0.0))
    b.register_chain("CharmDyn", [p0, p1], 1)
    b.add_tube([p0, p1], 0.0011, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="CharmDyn")
    b.add_heart(p1, scale=0.009, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY, chain_name="CharmDyn", chain_t=1.0)


def build_bracelet_03a_heraldic_ruby_cuff(b: SocketMeshBuilder, rx: float, ry: float):
    """Heraldic Ruby Cuff: wide hinged gold tournament cuff w/ rubies."""
    r_avg = 0.5 * (rx + ry)
    sx, sy = rx / r_avg, ry / r_avg
    prof = [(r_avg + 0.0012, -0.020), (r_avg + 0.0036, -0.010), (r_avg + 0.0044, 0.0),
            (r_avg + 0.0036, 0.010), (r_avg + 0.0012, 0.020)]
    b.add_lathe(prof, segs=18, rx_scale=sx, ry_scale=sy, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    for dz in (-0.019, 0.019):
        rim = [Vector(((rx + 0.0028) * math.cos(a), (ry + 0.0028) * math.sin(a), dz))
               for a in np.linspace(0, 2 * math.pi, 18)[:-1]]
        b.add_tube(rim, 0.0018, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    for k in range(4):
        a = k * math.pi * 0.5
        b.add_gem(Vector(((rx + 0.0050) * math.cos(a), (ry + 0.0050) * math.sin(a), 0.0)),
                  rx=0.0050, ry=0.0038, rz=0.0072, rot_euler=(0, 0, a), gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)


def build_bracelet_03b_duelist_buckle_band(b: SocketMeshBuilder, rx: float, ry: float):
    """Duelist Buckle Band: twin-buckle embossed leather wristband."""
    r_avg = 0.5 * (rx + ry)
    sx, sy = rx / r_avg, ry / r_avg
    prof = [(r_avg + 0.0010, -0.022), (r_avg + 0.0026, -0.011), (r_avg + 0.0026, 0.011), (r_avg + 0.0010, 0.022)]
    b.add_lathe(prof, segs=16, rx_scale=sx, ry_scale=sy, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    for dz in (-0.010, 0.010):
        strap = [Vector(((rx + 0.0036) * math.cos(a), (ry + 0.0036) * math.sin(a), dz))
                 for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
        b.add_tube(strap, 0.0020, segs=4, closed_path=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
        b.add_buckle(Vector((0.0, ry + 0.0055, dz)), Vector((0, 1, 0)), up_dir=Vector((0, 0, 1)), w=0.011, h=0.0085)


def build_bracelet_04a_silk_rose_corsage(b: SocketMeshBuilder, rx: float, ry: float):
    """Silk Rose Corsage: blooming rose + satin band + fluttering ribbon tails (RibbonDyn_A/B_01..02)."""
    r_avg = 0.5 * (rx + ry)
    sx, sy = rx / r_avg, ry / r_avg
    b.add_lathe([(r_avg + 0.0008, -0.007), (r_avg + 0.0022, 0.0), (r_avg + 0.0008, 0.007)], segs=16,
                rx_scale=sx, ry_scale=sy, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    b.add_rose(Vector((0.0, ry + 0.0040, 0.0)), radius=0.014, normal_dir=Vector((0, 1, 0)),
               mat_idx=MAT_CLOTH, petal_pal=PAL_SECONDARY, core_pal=PAL_TRIM)
    for s, cname in ((-1.0, "RibbonDyn_A"), (1.0, "RibbonDyn_B")):
        pts = [
            Vector((s * 0.007, ry + 0.005, -0.004)),
            Vector((s * 0.014, ry + 0.012, -0.024)),
            Vector((s * 0.019, ry + 0.016, -0.048)),
        ]
        b.add_ribbon_strip(pts, [0.007, 0.009, 0.007], mat_idx=MAT_CLOTH, pal_uv2=PAL_TRIM,
                           up_hint=Vector((0, 1, 0)), chain_name=cname, n_bones=2)


def build_bracelet_04b_chantilly_cameo_wristlet(b: SocketMeshBuilder, rx: float, ry: float):
    """Chantilly Cameo Wristlet: ruffled lace wristlet (mat_sheer) + cameo gem brooch."""
    r_avg = 0.5 * (rx + ry)
    sx, sy = rx / r_avg, ry / r_avg
    def frill_wave(ang, tv):
        return 0.0045 * math.sin(10.0 * ang) * math.sin(math.pi * tv), 0.0018 * math.cos(10.0 * ang)
    prof = [(r_avg + 0.0008, -0.016), (r_avg + 0.0055, -0.009), (r_avg + 0.0022, 0.0),
            (r_avg + 0.0055, 0.009), (r_avg + 0.0008, 0.016)]
    b.add_lathe(prof, segs=22, rx_scale=sx, ry_scale=sy, mat_idx=MAT_SHEER, pal_uv2=PAL_PRIMARY, wave_fn=frill_wave,
                flutter_fn=lambda t: 0.4 * abs(2.0 * t - 1.0))
    b.add_lathe([(r_avg + 0.0026, -0.0035), (r_avg + 0.0030, 0.0035)], segs=16,
                rx_scale=sx, ry_scale=sy, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_gem(Vector((0.0, ry + 0.0055, 0.0)), rx=0.0072, ry=0.0036, rz=0.0098,
              gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)


# ---------------------------------------------------------------------------
# 8. RINGS (8 Canonical Units around finger axis +Z, dorsal +Y, inner radius >= ring_r)
# ---------------------------------------------------------------------------

def build_ring_01a_wax_seal_signet(b: SocketMeshBuilder, r_in: float):
    """Wax Seal Signet: engraved gold shield signet."""
    prof = [(r_in + 0.0008, -0.0038), (r_in + 0.0022, 0.0), (r_in + 0.0008, 0.0038)]
    b.add_lathe(prof, segs=14, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Sculpted dorsal shield face
    b.add_gem(Vector((0.0, r_in + 0.0030, 0.0)), rx=0.0065, ry=0.0026, rz=0.0078,
              gem_pal=PAL_TRIM, bezel_pal=PAL_PRIMARY)
    b.add_star(Vector((0.0, r_in + 0.0048, 0.0)), radius=0.0035, pal_uv2=PAL_SECONDARY)


def build_ring_01b_enamel_crown_signet(b: SocketMeshBuilder, r_in: float):
    """Enamel Crown Signet: crimson enamel winged-crown signet."""
    b.add_lathe([(r_in + 0.0008, -0.0040), (r_in + 0.0024, 0.0), (r_in + 0.0008, 0.0040)], segs=14,
                mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    b.add_gem(Vector((0.0, r_in + 0.0032, 0.0)), rx=0.0065, ry=0.0026, rz=0.0075,
              gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    # Mini gold crown emblem atop enamel face
    for dx in (-0.0032, 0.0, 0.0032):
        b.add_pearl(Vector((dx, r_in + 0.0052, 0.0028)), 0.0014, pal_uv2=PAL_TRIM)


def build_ring_02a_star_sapphire_halo(b: SocketMeshBuilder, r_in: float):
    """Star Sapphire Halo: oval star-sapphire cabochon in diamond halo."""
    band = [Vector(((r_in + 0.0014) * math.cos(a), (r_in + 0.0014) * math.sin(a), 0.0))
            for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
    b.add_tube(band, 0.0016, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Center oval sapphire cabochon
    b.add_gem(Vector((0.0, r_in + 0.0042, 0.0)), rx=0.0055, ry=0.0035, rz=0.0072,
              gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    # 8 diamond halo pearls around cabochon
    for k in range(8):
        a = 2.0 * math.pi * k / 8.0
        b.add_pearl(Vector((0.0072 * math.cos(a), r_in + 0.0036, 0.0088 * math.sin(a))), 0.0015, pal_uv2=PAL_TRIM)


def build_ring_02b_diamond_tiara_band(b: SocketMeshBuilder, r_in: float):
    """Diamond Tiara Band: princess-cut diamond in mini gold tiara band."""
    # Chevron V-band pointing along finger
    band = [Vector(((r_in + 0.0015) * math.cos(a), (r_in + 0.0015) * math.sin(a),
                    0.0032 * max(0.0, math.sin(a)))) for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
    b.add_tube(band, 0.0016, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Center princess-cut diamond + 2 flanking mini diamonds
    b.add_gem(Vector((0.0, r_in + 0.0042, 0.0035)), rx=0.0048, ry=0.0036, rz=0.0048,
              gem_pal=PAL_TRIM, bezel_pal=PAL_PRIMARY)
    for sx in (-0.0058, 0.0058):
        b.add_gem(Vector((sx, r_in + 0.0030, 0.0018)), rx=0.0026, ry=0.0022, rz=0.0026,
                  gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY, with_bezel=False)


def build_ring_03a_valkyrie_claw_armor(b: SocketMeshBuilder, r_in: float):
    """Valkyrie Claw Armor: articulated 3-segment silver-gold claw armor ring."""
    # 3 overlapping tapered armor plates along the finger (+Z toward tip)
    for idx, (z0, z1, r_s) in enumerate(((-0.008, 0.002, 1.04), (0.001, 0.012, 0.96), (0.011, 0.024, 0.84))):
        r0 = r_in * r_s + 0.0016
        prof = [(r0, z0), (r0 + 0.0018, 0.5 * (z0 + z1)), (r0 * 0.92, z1)]
        b.add_lathe(prof, segs=12, mat_idx=MAT_METAL, pal_uv2=(PAL_PRIMARY if idx != 1 else PAL_SECONDARY))
    # Dorsal gold ridge crest + pointed claw tip
    ridge = [Vector((0.0, r_in + 0.0036, -0.006)), Vector((0.0, r_in + 0.0042, 0.010)), Vector((0.0, r_in + 0.0015, 0.028))]
    b.add_tube(ridge, [0.0018, 0.0022, 0.0006], segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)


def build_ring_03b_twin_chain_ring_harness(b: SocketMeshBuilder, r_in: float):
    """Twin Chain Ring Harness: double-ring gold bands (proximal + midi) + draping micro-chain."""
    for dz, r_s in ((-0.003, 1.0), (0.012, 0.92)):
        pts = [Vector(((r_in * r_s + 0.0015) * math.cos(a), (r_in * r_s + 0.0015) * math.sin(a), dz))
               for a in np.linspace(0, 2 * math.pi, 14)[:-1]]
        b.add_tube(pts, 0.0015, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Draping dorsal micro-chain connecting the two bands
    for s in (-1.0, 1.0):
        ch = [
            Vector((s * 0.004, r_in + 0.0022, -0.003)),
            Vector((s * 0.007, r_in + 0.0045, 0.0045)),
            Vector((s * 0.003, r_in * 0.92 + 0.0022, 0.012)),
        ]
        b.add_tube(ch, 0.0009, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    b.add_gem(Vector((0.0, r_in + 0.0036, -0.003)), rx=0.0035, ry=0.0024, rz=0.0035, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)


def build_ring_04a_rose_vine_midi_stack(b: SocketMeshBuilder, r_in: float):
    """Rose Vine Midi Stack: entwined rose-gold leaf & ruby midi-ring stack."""
    # Entwined twin vine bands
    for phase, dz_off in ((0.0, 0.0), (math.pi, 0.009)):
        pts = [Vector(((r_in + 0.0015) * math.cos(a), (r_in + 0.0015) * math.sin(a),
                       dz_off + 0.0016 * math.sin(2 * a + phase))) for a in np.linspace(0, 2 * math.pi, 16)[:-1]]
        b.add_tube(pts, 0.0013, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Tiny sculpted rosebud + flanking gold leaves on dorsal top
    b.add_pearl(Vector((0.0, r_in + 0.0038, 0.004)), 0.0030, pal_uv2=PAL_SECONDARY)
    for s in (-1.0, 1.0):
        b.add_leaf(Vector((s * 0.003, r_in + 0.0028, 0.004)), Vector((s * 0.8, 0.1, 0.45)),
                   length=0.0075, width=0.0032, up_dir=Vector((0, 1, 0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)


def build_ring_04b_celestial_moon_star_bands(b: SocketMeshBuilder, r_in: float):
    """Celestial Moon Star Bands: crescent-moon & star twin gold bands."""
    for dz, pal in ((-0.0025, PAL_PRIMARY), (0.0045, PAL_SECONDARY)):
        pts = [Vector(((r_in + 0.0015) * math.cos(a), (r_in + 0.0015) * math.sin(a), dz))
               for a in np.linspace(0, 2 * math.pi, 14)[:-1]]
        b.add_tube(pts, 0.0014, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=pal)
    # Dorsal crescent moon on lower band + star on upper band
    cres = [Vector((0.0055 * math.cos(a), r_in + 0.0032, -0.0025 + 0.0045 * math.sin(a)))
            for a in np.linspace(math.radians(200), math.radians(340), 7)]
    b.add_tube(cres, 0.0013, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    b.add_star(Vector((0.0, r_in + 0.0036, 0.0048)), radius=0.0042, pal_uv2=PAL_TRIM)


# ---------------------------------------------------------------------------
# 9. Armature + Spring-Bone Rigging, Export & Binary GLB Validation
# ---------------------------------------------------------------------------

def rig_socket_mesh(mesh_obj, idx_bind: dict, chains: dict):
    """
    Create Armature with root bone `SocketAttachRoot` at (0,0,0) and deterministic
    child spring-bone chains (`*Dyn_*_01..N`), keeping total dynamic bones <= 8.
    """
    arm_data = bpy.data.armatures.new(f"{mesh_obj.name}_Armature")
    arm_obj = bpy.data.objects.new(f"{mesh_obj.name}_Rig", arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    root = eb.new("SocketAttachRoot")
    root.head = Vector((0.0, 0.0, 0.0))
    root.tail = Vector((0.0, 0.0, 0.025))
    root.use_deform = True

    chain_bone_names = {}
    chain_parent_name = {}
    total_dyn = 0
    for cname, spec in chains.items():
        pts = spec["points"]
        n_b = int(spec["bones"])
        if n_b <= 0 or len(pts) < 2:
            continue
        # Resample polyline into n_b evenly spaced segments
        cum = [0.0]
        for i in range(1, len(pts)):
            cum.append(cum[-1] + (pts[i] - pts[i - 1]).length)
        total_len = max(1e-5, cum[-1])

        def _sample(t_val):
            target = t_val * total_len
            for i in range(1, len(cum)):
                if cum[i] >= target or i == len(cum) - 1:
                    seg = max(1e-6, cum[i] - cum[i - 1])
                    f = max(0.0, min(1.0, (target - cum[i - 1]) / seg))
                    return pts[i - 1].lerp(pts[i], f)
            return pts[-1]

        req_parent = spec.get("parent_bone")
        if req_parent and req_parent in eb:
            parent_b = eb[req_parent]
            chain_parent_name[cname] = req_parent
        else:
            parent_b = root
            chain_parent_name[cname] = "SocketAttachRoot"

        bnames = []
        for bi in range(n_b):
            t0 = bi / n_b
            t1 = (bi + 1) / n_b
            bname = f"{cname}_{bi + 1:02d}"
            bn = eb.new(bname)
            bn.head = _sample(t0)
            bn.tail = _sample(t1)
            if (bn.tail - bn.head).length < 0.004:
                bn.tail = bn.head + Vector((0.0, 0.0, -0.012))
            bn.parent = parent_b
            bn.use_connect = (bi > 0) or (req_parent is not None and (bn.head - parent_b.tail).length < 0.003)
            bn.use_deform = True
            parent_b = bn
            bnames.append(bname)
            total_dyn += 1 if "Dyn" in cname else 0  # others are plain bones, for an animation
        chain_bone_names[cname] = bnames

    bpy.ops.object.mode_set(mode="OBJECT")
    assert total_dyn <= MAX_DYN_BONES, f"{mesh_obj.name} has {total_dyn} dynamic bones > {MAX_DYN_BONES}!"

    # Create vertex groups & assign smooth weights (root of child chains binds to parent_bone!)
    vg_root = mesh_obj.vertex_groups.new(name="SocketAttachRoot")
    vg_map = {"SocketAttachRoot": vg_root}
    for bnames in chain_bone_names.values():
        for bn in bnames:
            vg_map[bn] = mesh_obj.vertex_groups.new(name=bn)

    for v in mesh_obj.data.vertices:
        entry = idx_bind.get(v.index, (None, 0.0))
        # A wide cloth shares a vertex between chains: a list of (chain, t, share)
        for cname, t, share in (entry if isinstance(entry, list) else [(*entry, 1.0)]):
            if share <= 0.0:
                continue
            if cname is None or cname not in chain_bone_names:
                vg_root.add([v.index], share, "ADD")
                continue
            bnames = chain_bone_names[cname]
            p_vg = vg_map[chain_parent_name[cname]]
            n_b = len(bnames)
            if t <= 0.02:
                p_vg.add([v.index], share, "ADD")
            elif t < 0.14:
                w_dyn = (t - 0.02) / 0.12
                p_vg.add([v.index], (1.0 - w_dyn) * share, "ADD")
                vg_map[bnames[0]].add([v.index], w_dyn * share, "ADD")
            else:
                u = max(0.0, min(1.0, (t - 0.14) / 0.86)) * (n_b - 1)
                i0 = int(math.floor(u))
                i1 = min(n_b - 1, i0 + 1)
                frac = u - i0
                if i0 == i1:
                    vg_map[bnames[i0]].add([v.index], share, "ADD")
                else:
                    vg_map[bnames[i0]].add([v.index], (1.0 - frac) * share, "ADD")
                    vg_map[bnames[i1]].add([v.index], frac * share, "ADD")

    # Verify 100% of vertices are strictly weighted (zero orphaned/unweighted vertices!)
    for v in mesh_obj.data.vertices:
        w_sum = sum(g.weight for g in v.groups)
        assert w_sum > 0.99, f"{mesh_obj.name} vertex {v.index} unweighted (sum={w_sum})!"

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return arm_obj, total_dyn


def inspect_glb_binary(glb_path: str) -> dict:
    """Parse binary GLB JSON header to verify TEXCOORD_0, TEXCOORD_1, COLOR_0, materials & joints."""
    with open(glb_path, "rb") as f:
        magic, ver, length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67, f"Invalid GLB magic in {glb_path}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    has_uv0 = False
    has_uv1 = False
    has_col0 = False
    for m in gltf.get("meshes", []):
        for prim in m.get("primitives", []):
            attrs = prim.get("attributes", {})
            if "TEXCOORD_0" in attrs:
                has_uv0 = True
            if "TEXCOORD_1" in attrs:
                has_uv1 = True
            if "COLOR_0" in attrs:
                has_col0 = True
    mat_names = sorted({m.get("name", "") for m in gltf.get("materials", [])})
    return {
        "has_uv0": has_uv0,
        "has_uv1": has_uv1,
        "has_col0": has_col0,
        "gltf_materials": mat_names,
    }


def build_and_export_item(item_spec: dict, bvh: BVHTree, center: Vector, landmarks: dict, project_root: str) -> dict:
    """Build, clean, rig, bake outline colors, export, and validate one socket item .glb."""
    item_id = item_spec["id"]
    slot = item_spec["slot"]
    max_tris = item_spec.get("max_tris", HAT_MAX_TRIS if slot == "HAT" else ACC_MAX_TRIS)
    rel_dir = item_spec["rel_dir"]
    out_dir = os.path.join(project_root, rel_dir)
    os.makedirs(out_dir, exist_ok=True)
    out_glb = os.path.join(out_dir, f"{item_id}.glb")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    all_mats = create_canonical_materials()

    builder = SocketMeshBuilder()
    fn = item_spec["builder"]
    if slot == "BRACELETS":
        fn(builder, landmarks["wrist_rx"], landmarks["wrist_ry"])
    elif slot == "RINGS":
        fn(builder, landmarks["ring_r"])
    elif slot == "NECKLACE":
        fn(builder, landmarks)
    else:
        fn(builder)

    # Nestle crowns 1.2 cm deeper into the hair crown (while clearing cranium BVH by +3 mm!)
    if slot == "CROWN":
        for v in builder.bm.verts:
            v.co.z -= 0.012
        for spec in builder.chains.values():
            for p in spec["points"]:
                p.z -= 0.012

    builder.bm.verts.index_update()
    builder.bm.verts.ensure_lookup_table()
    idx_bind = {v.index: builder.vert_bind.get(v, (None, 0.0)) for v in builder.bm.verts}

    me = bpy.data.meshes.new(f"{item_id}_Mesh")
    builder.bm.to_mesh(me)
    builder.bm.free()

    mesh_obj = bpy.data.objects.new(item_id, me)
    bpy.context.collection.objects.link(mesh_obj)

    # Compactly attach ONLY used materials
    used_mat_ids = sorted({p.material_index for p in me.polygons})
    if not used_mat_ids:
        used_mat_ids = [0]
    remap = {}
    for new_i, old_i in enumerate(used_mat_ids):
        mesh_obj.data.materials.append(all_mats[old_i])
        remap[old_i] = new_i
    for p in me.polygons:
        p.material_index = remap.get(p.material_index, 0)

    # Ensure UVMap is active for tangent/outline bake while preserving UVMap_Palette
    if "UVMap" in me.uv_layers:
        me.uv_layers.active = me.uv_layers["UVMap"]

    # Clean geometry, enforce cranium clearance, rig BEFORE decimation so vertex weights survive decimation 100%
    if not item_spec.get("ready", False):  # a ready mesh keeps its sharp facets
        cad.clean_mesh_geometry(mesh_obj)
    penetrations = 0
    if slot in ("HAT", "CROWN"):
        rac.enforce_cranium_clearance(bvh, center, mesh_obj, min_offset_m=0.0030)
        penetrations = rac.check_cranium_penetrations(bvh, center, mesh_obj)
        assert penetrations == 0, f"{item_id} has {penetrations} cranium penetrations!"
    elif slot == "NECKLACE":
        body_bvh = landmarks["body_bvh"]
        sock_orig = landmarks["choker_origin"] if item_spec["socket_id"] == "neck_choker" else landmarks["pendant_origin"]
        for v in mesh_obj.data.vertices:
            pw = sock_orig + v.co
            loc, nrm, _, _ = body_bvh.find_nearest(pw)
            if loc is not None:
                sd = (pw - loc).dot(nrm)
                if sd < 0.0022:
                    v.co = (loc + nrm * 0.0024) - sock_orig
        mesh_obj.data.update()
        for v in mesh_obj.data.vertices:
            pw = sock_orig + v.co
            loc, nrm, _, _ = body_bvh.find_nearest(pw)
            if loc is not None and (pw - loc).dot(nrm) < -0.0005:
                penetrations += 1
        assert penetrations == 0, f"{item_id} has {penetrations} neck/chest body penetrations!"

    if len(mesh_obj.data.vertices) != len(idx_bind):
        idx_bind = {v.index: idx_bind.get(v.index, (None, 0.0)) for v in mesh_obj.data.vertices}

    arm_obj, dyn_count = rig_socket_mesh(mesh_obj, idx_bind, builder.chains)
    tri_cnt = cad.enforce_tri_budget(mesh_obj, max_tris)
    cad.bake_outline_vertex_colors(mesh_obj, tip_thin_uv_y=0.90, zero_boundary_alpha=False)

    assert not mesh_obj.data.shape_keys, f"{item_id} must have ZERO BlendShapes!"
    assert tri_cnt <= max_tris, f"{item_id} tris {tri_cnt} > {max_tris}"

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

    # Binary GLB header verification
    glb_info = inspect_glb_binary(out_glb)
    assert glb_info["has_uv0"], f"{item_id} missing TEXCOORD_0 in GLB!"
    assert glb_info["has_uv1"], f"{item_id} missing TEXCOORD_1 (UV2 palette) in GLB!"
    assert glb_info["has_col0"], f"{item_id} missing COLOR_0 (outline normals) in GLB!"
    for mn in glb_info["gltf_materials"]:
        assert mn in ALLOWED_MATS, f"{item_id} uses forbidden material '{mn}'!"

    # Fresh headless re-import verification
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=out_glb)
    re_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    re_arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    re_tris = sum(cad.count_tris(m) for m in re_meshes)
    re_nans = sum(cad.check_nan_vertices(m) for m in re_meshes)
    re_bones = [bn.name for bn in re_arms[0].data.bones] if re_arms else []
    re_dyn = [bn for bn in re_bones if "Dyn_" in bn]

    assert re_nans == 0, f"{item_id} re-import NaNs={re_nans}"
    assert re_tris <= max_tris, f"{item_id} re-import tris={re_tris} > {max_tris}"
    assert "SocketAttachRoot" in re_bones, f"{item_id} missing SocketAttachRoot bone!"
    assert len(re_dyn) == dyn_count and len(re_dyn) <= MAX_DYN_BONES, (
        f"{item_id} dynamic bones mismatch: got {len(re_dyn)}, expected {dyn_count}"
    )
    if item_id == "hat_02a_starlight_witch_spire":
        charm_b = re_arms[0].data.bones.get("CharmDyn_01")
        assert charm_b and charm_b.parent and charm_b.parent.name == "SpireDyn_03", (
            f"hat_02a CharmDyn_01 must be parented to SpireDyn_03, got {charm_b.parent.name if charm_b and charm_b.parent else None}"
        )

    print(
        f"[Sockets] PASS {item_id:34s}: tris={re_tris:4d}/{max_tris:4d}, "
        f"dyn={len(re_dyn):1d}/{MAX_DYN_BONES}, mats={glb_info['gltf_materials']}, pen={penetrations}"
    )

    scene_path = "res://" + rel_dir.replace("\\", "/") + f"/{item_id}.glb"
    return {
        "id": item_id,
        "display_name": item_spec["display_name"],
        "slot": slot,
        "sort_order": item_spec["sort_order"],
        "scene_path": scene_path,
        "socket_id": item_spec["socket_id"],
        "bilateral": item_spec.get("bilateral", False),
        "hat_crown_compress": item_spec.get("hat_crown_compress", 0.0),
        "hat_brim_y": item_spec.get("hat_brim_y", 0.085),
        "use_matcap": item_spec.get("use_matcap", "mat_metal" in glb_info["gltf_materials"]),
        "is_sheer": item_spec.get("is_sheer", "mat_sheer" in glb_info["gltf_materials"]),
        "pattern_id": item_spec.get("pattern_id", 0),
        "wind_flutter_strength": item_spec.get("wind_flutter_strength", 0.0),
        "float_gravity_scale": item_spec.get("float_gravity_scale", 1.0),
        "default_palette": item_spec["default_palette"],
        "tris": re_tris,
        "total_bones": len(re_bones),
        "spring_bone_count": len(re_dyn),
        "spring_bones": re_dyn,
        "materials": glb_info["gltf_materials"],
        "has_uv": glb_info["has_uv0"],
        "has_uv2": glb_info["has_uv1"],
        "has_color_outline": glb_info["has_col0"],
        "nan_count": re_nans,
        "cranium_penetrations": penetrations,
    }


# ---------------------------------------------------------------------------
# 9B. NECKLACES & CHOKERS (6 Items in neck_choker / neck_pendant space)
# ---------------------------------------------------------------------------

def _project_pendant_drop(lm: dict, local_pt: Vector, min_clear: float = 0.0110) -> Vector:
    """Project a hanging pendant drop strictly outside the upper-chest slope so it rests on top of skin in Royal Idle."""
    pw = local_pt + lm["pendant_origin"]
    loc, bnrm, _, _ = lm["body_bvh"].find_nearest(pw)
    if loc is not None and (pw - loc).dot(bnrm) < min_clear:
        pw = loc + bnrm * min_clear
    if pw.y < 0.086:
        pw.y = 0.086
    return pw - lm["pendant_origin"]


def build_neck_01a_teardrop_gem_pendant(b: SocketMeshBuilder, lm: dict):
    """N1: Royal Teardrop Gem Pendant — fine collarbone chain + diamond halo + faceted teardrop ruby/sapphire."""
    drape = lm["pendant_drape_pt"]
    chain_pts = [drape(2.0 * math.pi * k / 28.0, front_drop=0.044, clear=0.0042) for k in range(28)]
    b.add_tube(chain_pts, 0.0016, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Front bail + swinging diamond-halo teardrop gem pendant resting cleanly on upper-chest slope
    front_v = drape(math.pi * 0.5, front_drop=0.044, clear=0.0048)
    p_drop = _project_pendant_drop(lm, front_v + Vector((0.0, 0.009, -0.018)), min_clear=0.0115)
    b.register_chain("PendantDyn", [front_v, p_drop], 1)
    b.add_tube([front_v, p_drop + Vector((0.0, -0.001, 0.010))], 0.0015, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
               chain_name="PendantDyn")
    # 10-stone diamond halo ring around faceted teardrop center gem
    for k in range(10):
        a = 2.0 * math.pi * k / 10.0
        hp = p_drop + Vector((0.011 * math.cos(a), 0.002, 0.014 * math.sin(a) - 0.002 * abs(math.cos(a))))
        b.add_pearl(hp, radius=0.0022, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="PendantDyn", chain_t=1.0)
    b.add_gem(p_drop + Vector((0.0, 0.003, 0.0)), rx=0.0085, ry=0.0052, rz=0.0125,
              gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY, chain_name="PendantDyn", chain_t=1.0)


def build_neck_01b_triplestrand_pearl_choker(b: SocketMeshBuilder, lm: dict):
    """N2: Triple-Strand Pearl Choker — 3 stacked rows of smooth pearls + oval gem-and-gold center clasp."""
    ring_fn = lm["choker_ring_pt"]
    for dz in (-0.0085, 0.0, 0.0085):
        n_p = 26
        for k in range(n_p):
            ang = 2.0 * math.pi * k / n_p
            # Leave front +/-16 deg clear for the oval sapphire-gold centerpiece clasp
            da_f = abs(((ang - math.pi * 0.5) + math.pi) % (2.0 * math.pi) - math.pi)
            if da_f < math.radians(15.0):
                continue
            pt = ring_fn(ang, dz=dz, clear=0.0042)
            b.add_pearl(pt, radius=0.0042, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Gold side spacer bars
    for s in (-1.0, 1.0):
        a_sp = math.pi * 0.5 + s * math.radians(52.0)
        b.add_tube([ring_fn(a_sp, dz=-0.010, clear=0.0046), ring_fn(a_sp, dz=0.010, clear=0.0046)],
                   0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Center oval gem clasp + pearl/gold halo
    fc = ring_fn(math.pi * 0.5, dz=0.0, clear=0.0058)
    b.add_gem(fc, rx=0.011, ry=0.0055, rz=0.014, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
    for k in range(8):
        ak = 2.0 * math.pi * k / 8.0
        b.add_pearl(fc + Vector((0.013 * math.cos(ak), 0.001, 0.016 * math.sin(ak))),
                    radius=0.0024, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)


def build_neck_02a_velvet_cameo_choker(b: SocketMeshBuilder, lm: dict):
    """N3: Velvet Cameo Ribbon Choker — velvet neck ribbon + gold-framed oval cameo brooch + pearl drop & rear bow."""
    ring_fn = lm["choker_ring_pt"]
    n_u = 28
    band_rings = []
    for dz in (-0.008, 0.0, 0.008):
        band_rings.append([ring_fn(2.0 * math.pi * k / n_u, dz=dz, clear=0.0032) for k in range(n_u)])
    b.add_grid(band_rings, closed_u=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    for dz in (-0.0082, 0.0082):
        trim_pts = [ring_fn(2.0 * math.pi * k / n_u, dz=dz, clear=0.0038) for k in range(n_u)]
        b.add_tube(trim_pts, 0.0012, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Front oval cameo brooch + dangling teardrop pearl
    fc = ring_fn(math.pi * 0.5, dz=0.0, clear=0.0055)
    b.add_gem(fc, rx=0.0095, ry=0.0048, rz=0.013, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)
    p_drop = fc + Vector((0.0, 0.002, -0.019))
    b.register_chain("DropDyn", [fc, p_drop], 1)
    b.add_pearl(p_drop, radius=0.0044, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="DropDyn", chain_t=1.0)
    # Cute rear ribbon bow at nape
    bc = ring_fn(-math.pi * 0.5, dz=0.0, clear=0.0050)
    b.add_bow(bc, Vector((0, -1, 0)), span=0.034, height=0.015, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, knot_pal=PAL_TRIM)


def build_neck_02b_layered_sunburst_chains(b: SocketMeshBuilder, lm: dict):
    """N4: Layered Sunburst Gold Chains — 3-tier collarbone gold chains + crescent moon & 8-ray sunburst medallion."""
    drape = lm["pendant_drape_pt"]
    for drop_m, r_c in ((0.014, 0.0014), (0.040, 0.0015), (0.070, 0.0017)):
        pts = [drape(2.0 * math.pi * k / 28.0, front_drop=drop_m, clear=0.0038) for k in range(28)]
        b.add_tube(pts, r_c, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # Tier 1 crescent moon charm
    p_t1 = drape(math.pi * 0.5, front_drop=0.014, clear=0.0055) + Vector((0.0, 0.002, -0.006))
    cres = [
        p_t1 + Vector((0.009 * math.cos(a), 0.002, 0.008 * math.sin(a)))
        for a in np.linspace(math.radians(195.0), math.radians(345.0), 9)
    ]
    b.add_tube(cres, [0.0009, 0.0018, 0.0024, 0.0028, 0.0030, 0.0028, 0.0024, 0.0018, 0.0009],
               segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Tier 2 dainty star & side pearl beads
    p_t2 = drape(math.pi * 0.5, front_drop=0.040, clear=0.0055) + Vector((0.0, 0.002, -0.006))
    b.add_star(p_t2, radius=0.0065, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    # Tier 3 swinging sunburst medallion + faceted center gem
    p_t3_top = drape(math.pi * 0.5, front_drop=0.070, clear=0.0055)
    p_sun = p_t3_top + Vector((0.0, 0.004, -0.015))
    b.register_chain("CharmDyn", [p_t3_top, p_sun], 1)
    b.add_star(p_sun, radius=0.0125, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name="CharmDyn", chain_t=1.0)
    b.add_gem(p_sun + Vector((0.0, 0.003, 0.0)), rx=0.0055, ry=0.0038, rz=0.0055,
              gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM, chain_name="CharmDyn", chain_t=1.0)


def build_neck_03a_winged_heart_choker(b: SocketMeshBuilder, lm: dict):
    """N5: Winged Heart Collar Choker — sleek satin/leather collar + gold angel wings & faceted ruby heart."""
    ring_fn = lm["choker_ring_pt"]
    n_u = 28
    band_rings = [
        [ring_fn(2.0 * math.pi * k / n_u, dz=dz, clear=0.0034) for k in range(n_u)]
        for dz in (-0.0075, 0.0, 0.0075)
    ]
    b.add_grid(band_rings, closed_u=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
    for dz in (-0.0076, 0.0076):
        b.add_tube([ring_fn(2.0 * math.pi * k / n_u, dz=dz, clear=0.0040) for k in range(n_u)],
                   0.0013, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # 4 gold side studs
    for s in (-1.0, 1.0):
        for deg in (38.0, 62.0):
            sp = ring_fn(math.pi * 0.5 + s * math.radians(deg), dz=0.0, clear=0.0048)
            b.add_pearl(sp, radius=0.0024, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Front center puffed heart gem + twin sculpted golden angel wings
    fc = ring_fn(math.pi * 0.5, dz=0.0, clear=0.0062)
    b.add_heart(fc + Vector((0.0, 0.003, 0.0)), scale=0.0125, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)
    for s in (-1.0, 1.0):
        b.add_wing(fc + Vector((s * 0.010, -0.001, 0.001)), s, span=0.032, chord=0.014,
                   sweep_back=0.014, lift_z=0.015, n_feathers=4, mat_idx=MAT_METAL,
                   pal_uv2=PAL_TRIM, trim_pal=PAL_TRIM)


def build_neck_03b_diamond_riviere_necklace(b: SocketMeshBuilder, lm: dict):
    """N6: Diamond Rivière Necklace — graduated faceted gala gemstone tennis necklace + center pear drop."""
    drape = lm["pendant_drape_pt"]
    base_ring = [drape(2.0 * math.pi * k / 30.0, front_drop=0.036, clear=0.0038) for k in range(30)]
    b.add_tube(base_ring, 0.0018, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_PRIMARY)
    # 20 graduated faceted gala stones around the collarbone contour
    n_gems = 20
    for k in range(n_gems):
        ang = 2.0 * math.pi * k / n_gems
        front_w = 0.5 + 0.5 * math.sin(ang)
        gp = drape(ang, front_drop=0.036, clear=0.0050)
        sz = 0.0032 + 0.0036 * (front_w ** 1.4)
        nrm_xy = math.atan2(gp.y, gp.x) - math.pi * 0.5
        b.add_gem(gp, rx=sz, ry=sz * 0.68, rz=sz * 1.18, rot_euler=(0.0, 0.0, nrm_xy),
                  gem_pal=PAL_SECONDARY, bezel_pal=PAL_PRIMARY)
    # Center suspended faceted pear drop finale
    fc = drape(math.pi * 0.5, front_drop=0.036, clear=0.0055)
    p_drop = _project_pendant_drop(lm, fc + Vector((0.0, 0.008, -0.017)), min_clear=0.0110)
    b.register_chain("DropDyn", [fc, p_drop], 1)
    b.add_gem(p_drop, rx=0.0072, ry=0.0048, rz=0.0110, gem_pal=PAL_TRIM, bezel_pal=PAL_PRIMARY,
              chain_name="DropDyn", chain_t=1.0)


# ---------------------------------------------------------------------------
# 10. Canonical 61-Item Registry & Entrypoint
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# 10B. ROYAL WOODEN TRAINING WEAPONS, BLUNT ARROW, HIP QUIVER & ARMORY RACK
#      (Gate B — Sculpted Anime Tournament Kit matching Gate A Sheets #2 & #3)
#      Blender Authoring Convention (exported with export_yup=True):
#        +Z_bl -> +Y_gl (blade/shaft/upper-limb vertical axis)
#        +X_bl -> +X_gl (sword cutting-edge & crossguard width / bow target dir)
#        +Y_bl -> -Z_gl (flat face normal / lateral thickness)
# ---------------------------------------------------------------------------

def _transform_builder_verts_from(b: SocketMeshBuilder, v_start: int, mat4: Matrix):
    b.bm.verts.ensure_lookup_table()
    for vi in range(v_start, len(b.bm.verts)):
        b.bm.verts[vi].co = mat4 @ b.bm.verts[vi].co


def _add_chamfered_beam(
    b: SocketMeshBuilder,
    p0: Vector,
    p1: Vector,
    hx: float,
    hy: float,
    up_hint: Vector = Vector((0.0, 1.0, 0.0)),
    mat_idx: int = MAT_CLOTH,
    pal_uv2=PAL_PRIMARY,
    chamfer: float = 0.22,
):
    """Watertight 8-sided chamfered oak timber beam between p0 and p1 with end caps."""
    axis = p1 - p0
    length = axis.length
    if length < 1e-5:
        return
    tang = axis / length
    side = tang.cross(up_hint)
    if side.length < 1e-4:
        side = tang.cross(Vector((1.0, 0.0, 0.0)))
    side.normalize()
    up = side.cross(tang).normalized()

    c = max(0.05, min(0.45, chamfer))
    prof8 = [
        (hx, hy * (1.0 - c)),
        (hx * (1.0 - c), hy),
        (-hx * (1.0 - c), hy),
        (-hx, hy * (1.0 - c)),
        (-hx, -hy * (1.0 - c)),
        (-hx * (1.0 - c), -hy),
        (hx * (1.0 - c), -hy),
        (hx, -hy * (1.0 - c)),
    ]
    rings = []
    for t_s, sc in ((0.0, 0.94), (0.02, 1.0), (0.98, 1.0), (1.0, 0.94)):
        ctr = p0.lerp(p1, t_s)
        rings.append([ctr + side * (px * sc) + up * (py * sc) for px, py in prof8])
    b.add_grid(rings, closed_u=True, closed_v=False, mat_idx=mat_idx, pal_uv2=pal_uv2, cap_ends=True)


def build_weapon_wooden_practice_sword(b: SocketMeshBuilder, include_tassel_dyn: bool = True):
    """
    Royal Wooden Practice Sword (0.94 m total: z = -0.142 m pommel .. +0.798 m safe rounded tip).
    Palm grip centered at z = 0.000 m (-0.084..+0.082 m) so knuckles & thumb sit +26 mm clear below the gilded crossguard!
    """
    dz_s = 0.038  # Center palm grip at z = 0.000 m!
    # 1. Faceted Gilded-Brass Royal Rose Pommel (z = -0.140 .. -0.086 m)
    pom_prof = [
        (0.004, -0.178 + dz_s),
        (0.020, -0.170 + dz_s),
        (0.027, -0.154 + dz_s),
        (0.025, -0.138 + dz_s),
        (0.017, -0.124 + dz_s),
    ]
    b.add_lathe(pom_prof, segs=10, rx_scale=1.12, ry_scale=0.78, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True)
    for sy in (-1.0, 1.0):
        b.add_gem(
            Vector((0.0, sy * 0.018, -0.152 + dz_s)),
            rx=0.010, ry=0.009, rz=0.005,
            rot_euler=(math.radians(-90.0 * sy), 0.0, 0.0),
            mat_idx=MAT_METAL, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM,
        )

    # Short crimson-and-gold silk pommel tassel (2 dynamic bones)
    ring_pts = [
        Vector((0.009 * math.cos(2.0 * math.pi * k / 10), 0.0, (-0.183 + dz_s) + 0.009 * math.sin(2.0 * math.pi * k / 10)))
        for k in range(10)
    ]
    b.add_tube(ring_pts, 0.0022, segs=4, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    tas_pts = [
        Vector((0.0, 0.0, -0.190 + dz_s)),
        Vector((-0.010, -0.006, -0.232 + dz_s)),
        Vector((-0.018, -0.010, -0.278 + dz_s)),
    ]
    cname_t = "TasselDyn" if include_tassel_dyn else None
    if cname_t:
        b.register_chain(cname_t, tas_pts, 2)
    b.add_tube(tas_pts, [0.0038, 0.0075, 0.0095], segs=7, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
               flutter_fn=lambda t: 0.75 * t, chain_name=cname_t, cap_ends=True)

    # 2. Ergonomic Oval Crimson-Leather Hilt Grip (z = -0.086 .. +0.086 m, palm centered at z = 0.000 m!)
    grip_prof = [
        (0.0165, -0.124 + dz_s),
        (0.0178, -0.085 + dz_s),
        (0.0190, -0.038 + dz_s),
        (0.0186, 0.008 + dz_s),
        (0.0172, 0.048 + dz_s),
    ]
    b.add_lathe(grip_prof, segs=14, rx_scale=1.14, ry_scale=0.86, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True)
    spiral_pts = []
    for k in range(25):
        tk = k / 24.0
        ang = tk * 4.5 * 2.0 * math.pi
        zk = (-0.114 + dz_s) + 0.152 * tk
        r_b = 0.0182 + 0.0014 * math.sin(tk * math.pi)
        spiral_pts.append(Vector((r_b * 1.15 * math.cos(ang), r_b * 0.88 * math.sin(ang), zk)))
    b.add_tube(spiral_pts, 0.0018, segs=4, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)

    # 3. Swept S-Curved Gilded-Brass Crossguard + Central Heraldic Escutcheon (z = +0.084 .. +0.122 m)
    q_pts = []
    q_rads = []
    for k in range(15):
        u = (k / 14.0) * 2.0 - 1.0
        qx = u * 0.106
        qz = (0.064 + dz_s) + 0.018 * (abs(u) ** 1.65)
        q_pts.append(Vector((qx, 0.0, qz)))
        r_q = 0.0125 * (1.0 - 0.42 * abs(u)) + (0.0045 if abs(u) > 0.86 else 0.0)
        q_rads.append(r_q)
    b.add_tube(q_pts, q_rads, segs=8, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, aspect_y=0.72)
    for sx in (-1.0, 1.0):
        b.add_pearl(Vector((sx * 0.110, 0.0, 0.084 + dz_s)), radius=0.0105, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    esc_prof = [(0.022, 0.046 + dz_s), (0.032, 0.062 + dz_s), (0.026, 0.084 + dz_s), (0.023, 0.098 + dz_s)]
    b.add_lathe(esc_prof, segs=8, rx_scale=1.18, ry_scale=0.66, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True)
    for sy in (-1.0, 1.0):
        b.add_gem(
            Vector((0.0, sy * 0.019, 0.066 + dz_s)),
            rx=0.011, ry=0.013, rz=0.006,
            rot_euler=(math.radians(-90.0 * sy), 0.0, 0.0),
            mat_idx=MAT_METAL, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM,
        )

    # 4. Sculpted Honey-Oak Tournament Practice Blade (z = +0.124 .. +0.798 m)
    fer_rings = []
    for zf, wf, tf in ((0.086 + dz_s, 0.0275, 0.0096), (0.097 + dz_s, 0.0280, 0.0098), (0.108 + dz_s, 0.0270, 0.0092)):
        fer_rings.append([
            Vector((wf, 0.0, zf)),
            Vector((wf * 0.52, tf, zf)),
            Vector((-wf * 0.52, tf, zf)),
            Vector((-wf, 0.0, zf)),
            Vector((-wf * 0.52, -tf, zf)),
            Vector((wf * 0.52, -tf, zf)),
        ])
    b.add_grid(fer_rings, closed_u=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True)

    z_stations = [z0 + dz_s for z0 in (0.106, 0.180, 0.280, 0.390, 0.500, 0.600, 0.675, 0.722, 0.748, 0.760)]
    blade_rings = []
    for zs in z_stations:
        u_b = (zs - (0.106 + dz_s)) / (0.760 - 0.106)
        if u_b < 0.80:
            taper = 1.0 - 0.16 * (u_b / 0.80)
        else:
            tip_t = (u_b - 0.80) / 0.20
            taper = 0.84 * math.sqrt(max(0.02, 1.0 - (tip_t ** 1.85)))
        hw = 0.0265 * taper
        ht = 0.0084 * (0.62 + 0.38 * taper)
        fuller_w = math.sin(max(0.0, min(1.0, (zs - (0.115 + dz_s)) / 0.48)) * math.pi) if zs < (0.595 + dz_s) else 0.0
        hf = ht * (1.0 - 0.26 * fuller_w)
        he = max(0.0026, ht * 0.36)
        ring = [
            Vector((hw, 0.0, zs)),
            Vector((hw * 0.92, he, zs)),
            Vector((hw * 0.38, ht, zs)),
            Vector((0.0, hf, zs)),
            Vector((-hw * 0.38, ht, zs)),
            Vector((-hw * 0.92, he, zs)),
            Vector((-hw, 0.0, zs)),
            Vector((-hw * 0.92, -he, zs)),
            Vector((-hw * 0.38, -ht, zs)),
            Vector((0.0, -hf, zs)),
            Vector((hw * 0.38, -ht, zs)),
            Vector((hw * 0.92, -he, zs)),
        ]
        blade_rings.append(ring)
    b.add_grid(blade_rings, closed_u=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)

    for sy in (-1.0, 1.0):
        f_pts = [Vector((0.0, sy * (0.0066 - 0.0008 * (k / 6.0)), (0.125 + dz_s) + 0.445 * (k / 6.0))) for k in range(7)]
        b.add_tube(f_pts, [0.0046, 0.0054, 0.0054, 0.0052, 0.0048, 0.0040, 0.0022],
                   segs=5, mat_idx=MAT_CLOTH, pal_uv2=PAL_MIX_SEC, aspect_y=0.30)


def build_weapon_wooden_jousting_lance(b: SocketMeshBuilder, include_pennant_dyn: bool = True):
    """
    Royal Wooden Jousting Lance (2.55 m total: z = -0.580 m counterweight butt .. +1.970 m blunted coronel tip).
    Recessed crimson-leather palm grip centered at (0,0,0), +14 cm aft of the concave-flared gilded vamplate!
    """
    # 1. Brass Butt End-Cap + Heavy Turned-Oak Counterweight Cone (z = -0.580 .. -0.095 m)
    b.add_lathe(
        [(0.004, -0.580), (0.022, -0.568), (0.027, -0.535), (0.025, -0.510)],
        segs=12, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )
    butt_prof = [
        (0.024, -0.512),
        (0.036, -0.420),
        (0.046, -0.290),
        (0.043, -0.175),
        (0.028, -0.112),
        (0.018, -0.095),
    ]
    b.add_lathe(butt_prof, segs=14, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)

    # 2. Recessed Crimson-Leather Hand-Grip + Twin Gilded Grip-Stop Collars (z = -0.095 .. +0.095 m, center z = 0.000!)
    for zc in (-0.094, 0.094):
        b.add_lathe(
            [(0.018, zc - 0.012), (0.026, zc), (0.019, zc + 0.012)],
            segs=12, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
        )
    b.add_lathe(
        [(0.0168, -0.088), (0.0182, -0.040), (0.0186, 0.0), (0.0182, 0.040), (0.0168, 0.088)],
        segs=12, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True,
    )

    # 3. Graceful Concave-Flared Gilded Vamplate Hand-Shield (z = +0.100 .. +0.265 m, max r = 0.128 m at rear skirt!)
    # Wait: on a real tournament jousting lance, the wide skirt of the vamplate flares BACKWARD toward the fist
    # (wide base at z=+0.115 m shielding the knuckles, tapering forward like a trumpet cone into the shaft at z=+0.275 m)!
    vamp_outer = [
        (0.020, 0.096),
        (0.026, 0.110),
        (0.126, 0.122),
        (0.104, 0.155),
        (0.074, 0.198),
        (0.054, 0.242),
        (0.046, 0.278),
    ]
    b.add_lathe(vamp_outer, segs=16, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True)
    # Rolled brass rim + crimson heraldic enamel band around the flared vamplate bell
    rim_pts = [Vector((0.127 * math.cos(2.0 * math.pi * k / 18), 0.127 * math.sin(2.0 * math.pi * k / 18), 0.123)) for k in range(18)]
    b.add_tube(rim_pts, 0.0048, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    b.add_lathe([(0.114, 0.136), (0.098, 0.162)], segs=16, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)

    # 4. 8-Fluted Tapered Ash Jousting Shaft (z = +0.274 .. +1.855 m)
    def flute_wave(ang, tv):
        depth = 0.0024 * (1.0 - 0.55 * tv) * math.cos(8.0 * ang)
        return depth, 0.0

    shaft_prof = []
    for k in range(11):
        tv = k / 10.0
        zs = 0.274 + (1.855 - 0.274) * tv
        rs = 0.044 * ((1.0 - tv) ** 0.78) + 0.019 * tv
        shaft_prof.append((rs, zs))
    b.add_lathe(shaft_prof, segs=16, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, wave_fn=flute_wave, cap_ends=True)

    # Spiral crimson tournament barber-pole ribbon wrap along mid-shaft (z = 0.36 .. 1.48 m)
    rib_pts = []
    for k in range(29):
        tk = k / 28.0
        zk = 0.36 + 1.12 * tk
        tv_s = (zk - 0.274) / (1.855 - 0.274)
        rs = (0.044 * ((1.0 - tv_s) ** 0.78) + 0.019 * tv_s) + 0.0022
        ang = tk * 3.0 * 2.0 * math.pi
        rib_pts.append(Vector((rs * math.cos(ang), rs * math.sin(ang), zk)))
    b.add_ribbon_strip(rib_pts, 0.022, thickness=0.0022, up_hint=Vector((0.0, 0.0, 1.0)),
                       mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, chain_name=None, n_bones=0,
                       flutter_start=0.0, flutter_end=0.0)

    # 5. Blunted Brass-Ringed Practice Coronel Tip + Padded Safety Crown (z = +1.852 .. +1.970 m)
    b.add_lathe(
        [(0.020, 1.852), (0.027, 1.878), (0.023, 1.902), (0.030, 1.928), (0.025, 1.946)],
        segs=12, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )
    # Padded crimson leather blunt practice bumper crown at tip
    b.add_lathe(
        [(0.024, 1.942), (0.027, 1.955), (0.018, 1.966), (0.004, 1.970)],
        segs=12, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True,
    )

    # 6. Crimson & Gold Swallowtail Tournament Pennant below Coronel (z = +1.79 m, 3 dynamic bones, broadside in X-Z plane!)
    for zp in (1.745, 1.842):
        b.add_lathe([(0.022, zp - 0.006), (0.026, zp), (0.022, zp + 0.006)], segs=10, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    pen_pts = [
        Vector((-0.024, 0.0, 1.794)),
        Vector((-0.155, 0.014, 1.735)),
        Vector((-0.295, -0.012, 1.665)),
        Vector((-0.415, 0.008, 1.602)),
    ]
    cname_p = "PennantDyn" if include_pennant_dyn else None
    b.add_ribbon_strip(
        pen_pts, [0.096, 0.104, 0.088, 0.068], thickness=0.0032,
        up_hint=Vector((0.0, 1.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
        chain_name=cname_p, n_bones=(3 if include_pennant_dyn else 0),
        flutter_start=0.05, flutter_end=1.0,
    )
    # Crisp gilded swallowtail twin fork tails in the X-Z banner plane
    for s_fork, dz_f in ((1.0, 0.032), (-1.0, -0.032)):
        fk_pts = [
            pen_pts[-1] + Vector((0.015, 0.0, dz_f * 0.55)),
            pen_pts[-1] + Vector((-0.105, s_fork * 0.006, dz_f * 1.15)),
        ]
        b.add_ribbon_strip(
            fk_pts, [0.032, 0.006], thickness=0.0028, up_hint=Vector((0.0, 1.0, 0.0)),
            mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, chain_name=cname_p, n_bones=0,
            flutter_start=0.75, flutter_end=1.0,
        )


def build_weapon_wooden_practice_bow(b: SocketMeshBuilder):
    """
    Royal Wooden Practice Recurve Bow (1.18 m vertical span: z = -0.590 m .. +0.590 m).
    Riser grip at (0,0,0); front belly toward +X (target); taut bowstring at x = -0.158 m (archer draw side).
    Returns custom bone-binding metadata for 5-bone articulated BowDraw IK rig!
    """
    # 1. Sculpted Contoured Riser + Crimson Leather Grip + Brass Arrow-Rest Shelf (z = -0.165 .. +0.175 m)
    riser_pts = [
        Vector((0.018, 0.0, -0.165)),
        Vector((0.010, 0.0, -0.105)),
        Vector((0.000, 0.0, -0.048)),
        Vector((0.000, 0.0, 0.048)),
        Vector((0.010, 0.004, 0.092)),  # Sight window curve above grip & shelf!
        Vector((0.016, 0.0, 0.132)),
        Vector((0.024, 0.0, 0.165)),
    ]
    b.add_tube(riser_pts, [0.018, 0.019, 0.0175, 0.0175, 0.018, 0.019, 0.018],
               segs=10, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, aspect_y=1.18)
    # Wrapped crimson leather palm grip centered squarely at SocketAttachRoot z = 0.000 m (z = -0.050 .. +0.050 m)
    grip_pts = [Vector((0.0, 0.0, -0.050 + 0.100 * (k / 5.0))) for k in range(6)]
    b.add_tube(grip_pts, [0.0182, 0.0192, 0.0195, 0.0192, 0.0185, 0.0180],
               segs=10, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, aspect_y=1.16)
    for zg in (-0.050, 0.050):
        b.add_lathe([(0.017, zg - 0.006), (0.021, zg), (0.017, zg + 0.006)],
                    segs=10, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
    # Gilded brass arrow-rest shelf protruding on the arrow-pass side (+Y_bl = -Z_gl dorsal/sight side, z = +0.062 m cleanly ABOVE index knuckle!)
    shelf_pts = [
        Vector((0.004, 0.014, 0.062)),
        Vector((0.008, 0.030, 0.061)),
        Vector((0.012, 0.034, 0.069)),
    ]
    b.add_tube(shelf_pts, [0.0055, 0.0048, 0.0036], segs=6, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)

    # 2. Symmetric Laminated S-Recurve Yew & Ivory Limbs + Gilded Siyah Tips (Upper +Z, Lower -Z)
    for sgn_z in (1.0, -1.0):
        # Graceful S-recurve curve: sweeps forward (+X = +0.052 m) at mid-limb, curves back (-X = -0.118 m),
        # then flicks forward at the stiff gilded recurve siyah ear to nock groove (-0.148, 0, +/-0.575)!
        limb_ctrl = [
            (0.024, 0.162, 0.0155, 0.0072),
            (0.048, 0.245, 0.0148, 0.0066),
            (0.042, 0.335, 0.0138, 0.0060),
            (-0.008, 0.422, 0.0125, 0.0054),
            (-0.088, 0.498, 0.0108, 0.0048),
            (-0.140, 0.548, 0.0092, 0.0045),
        ]
        rings_l = []
        for lx, lz_abs, hw_y, ht_x in limb_ctrl:
            lz = sgn_z * lz_abs
            # Rectangular-oval laminated limb cross section (wide in Y_bl, thin flex thickness in X_bl)
            ring = [
                Vector((lx + ht_x, 0.0, lz)),
                Vector((lx + ht_x * 0.72, hw_y * 0.82, lz)),
                Vector((lx, hw_y, lz)),
                Vector((lx - ht_x * 0.72, hw_y * 0.82, lz)),
                Vector((lx - ht_x, 0.0, lz)),
                Vector((lx - ht_x * 0.72, -hw_y * 0.82, lz)),
                Vector((lx, -hw_y, lz)),
                Vector((lx + ht_x * 0.72, -hw_y * 0.82, lz)),
            ]
            rings_l.append(ring)
        if sgn_z < 0.0:
            rings_l.reverse()
        b.add_grid(rings_l, closed_u=True, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True)

        # Gilded brass filigree backing strip along front belly of limb
        gold_strip = [Vector((lx + ht_x + 0.0014, 0.0, sgn_z * lz_abs)) for lx, lz_abs, _, ht_x in limb_ctrl]
        b.add_tube(gold_strip, [0.0038, 0.0035, 0.0032, 0.0028, 0.0025, 0.0022],
                   segs=5, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)

        # Stiff gilded recurve siyah tip & string-nock ear (z = +/-0.545 .. +/-0.590 m)
        siyah_pts = [
            Vector((-0.138, 0.0, sgn_z * 0.545)),
            Vector((-0.152, 0.0, sgn_z * 0.574)),  # String nock groove!
            Vector((-0.136, 0.0, sgn_z * 0.590)),  # Flicked recurve horn tip!
        ]
        b.add_tube(siyah_pts, [0.0090, 0.0074, 0.0042], segs=7, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)
        b.add_pearl(Vector((-0.150, 0.0, sgn_z * 0.574)), radius=0.0068, mat_idx=MAT_METAL, pal_uv2=PAL_SECONDARY)

    # 3. Taut Braided Bowstring + Crimson/Brass Center Serving & Nocking Bead
    nock_up = Vector((-0.150, 0.0, 0.574))
    nock_mid = Vector((-0.158, 0.016, 0.064))  # Aligned with raised arrow-rest shelf z=+0.064!
    nock_dn = Vector((-0.150, 0.0, -0.574))
    str_pts = []
    for k in range(9):
        str_pts.append(nock_dn.lerp(nock_mid, k / 8.0))
    for k in range(1, 9):
        str_pts.append(nock_mid.lerp(nock_up, k / 8.0))
    b.add_tube(str_pts, 0.0019, segs=5, mat_idx=MAT_CLOTH, pal_uv2=PAL_TRIM)
    # Center crimson serving wrap + brass nocking bead
    b.add_tube([nock_mid + Vector((0.0, 0.0, -0.035)), nock_mid + Vector((0.0, 0.0, 0.035))],
               0.0030, segs=6, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_pearl(nock_mid, radius=0.0046, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)


def build_weapon_wooden_blunt_arrow(b: SocketMeshBuilder, z_offset: float = 0.0):
    """
    Royal Wooden Blunt Practice Arrow (0.78 m total: z = 0.000 m brass nock -> z = +0.780 m padded leather blunt head).
    """
    # 1. Carved Brass-Collared Nock (z = 0.000 .. 0.024 m)
    b.add_lathe(
        [(0.0032, z_offset + 0.000), (0.0056, z_offset + 0.008), (0.0052, z_offset + 0.024)],
        segs=8, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )
    # 2. Turned Straight Ash Arrow Shaft (z = 0.022 .. 0.720 m)
    b.add_tube(
        [Vector((0.0, 0.0, z_offset + 0.022)), Vector((0.0, 0.0, z_offset + 0.370)), Vector((0.0, 0.0, z_offset + 0.720))],
        [0.0046, 0.0048, 0.0046], segs=7, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    # Cresting paint bands ahead of fletching
    b.add_lathe([(0.0050, z_offset + 0.172), (0.0050, z_offset + 0.196)], segs=8, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY)
    b.add_lathe([(0.0051, z_offset + 0.196), (0.0051, z_offset + 0.208)], segs=8, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)

    # 3. Three Parabolic Goose-Feather Fletching Vanes spaced 120 deg (z = 0.036 .. 0.164 m)
    for vi_f in range(3):
        ang = math.radians(30.0 + 120.0 * vi_f)
        rad = Vector((math.cos(ang), math.sin(ang), 0.0))
        tang = Vector((-math.sin(ang), math.cos(ang), 0.0))
        v_pts = [
            rad * 0.0045 + Vector((0.0, 0.0, z_offset + 0.036)),
            rad * 0.0115 + Vector((0.0, 0.0, z_offset + 0.072)),
            rad * 0.0135 + Vector((0.0, 0.0, z_offset + 0.118)),
            rad * 0.0075 + Vector((0.0, 0.0, z_offset + 0.152)),
            rad * 0.0045 + Vector((0.0, 0.0, z_offset + 0.166)),
        ]
        pal_v = PAL_TRIM if vi_f == 0 else PAL_SECONDARY  # Gold cock-feather + twin crimson hen-feathers!
        b.add_ribbon_strip(
            v_pts, [0.003, 0.014, 0.017, 0.010, 0.002], thickness=0.0014,
            up_hint=tang, mat_idx=MAT_PLUME, pal_uv2=pal_v,
            chain_name=None, n_bones=0, flutter_start=0.0, flutter_end=0.0,
        )

    # 4. Brass Neck Ferrule + Bulbous Stitched Crimson-Leather Padded Blunt Head (z = 0.718 .. 0.780 m)
    b.add_lathe(
        [(0.0048, z_offset + 0.718), (0.0085, z_offset + 0.730), (0.0098, z_offset + 0.738)],
        segs=10, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )
    b.add_lathe(
        [
            (0.0096, z_offset + 0.736),
            (0.0156, z_offset + 0.748),
            (0.0168, z_offset + 0.762),
            (0.0132, z_offset + 0.774),
            (0.0035, z_offset + 0.780),
        ],
        segs=10, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True,
    )


def build_acc_leather_practice_quiver(b: SocketMeshBuilder):
    """
    Royal Crimson-Leather Hip Practice Quiver (0.56 m body: z = -0.340 m base .. +0.220 m mouth, stocked with 4 blunt arrows!).
    """
    # 1. Oval Stitched Saddle-Leather Quiver Body + Gilded Base Cup & Flared Mouth Trim
    b.add_lathe(
        [(0.005, -0.345), (0.036, -0.336), (0.042, -0.295)],
        segs=14, rx_scale=1.18, ry_scale=0.84, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )
    b.add_lathe(
        [(0.041, -0.296), (0.045, -0.150), (0.049, 0.020), (0.054, 0.185)],
        segs=14, rx_scale=1.18, ry_scale=0.84, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True,
    )
    # Decorative crimson velvet heraldic cuff + twin gilded belt-ring bands
    b.add_lathe(
        [(0.051, 0.055), (0.055, 0.175), (0.060, 0.218)],
        segs=14, rx_scale=1.19, ry_scale=0.85, mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, cap_ends=True,
    )
    for zb, rb in ((-0.165, 0.046), (0.025, 0.050), (0.216, 0.061)):
        ring = [Vector((rb * 1.20 * math.cos(2.0 * math.pi * k / 16), rb * 0.86 * math.sin(2.0 * math.pi * k / 16), zb)) for k in range(16)]
        b.add_tube(ring, 0.0038, segs=5, closed_path=True, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM)

    # Belt hanger strap & gold buckle at SocketAttachRoot (0,0,0) + royal gem crest on outer flank
    strap_pts = [
        Vector((-0.056, 0.0, 0.025)),
        Vector((-0.068, 0.014, 0.005)),
        Vector((-0.056, 0.0, -0.165)),
    ]
    b.add_ribbon_strip(strap_pts, 0.022, thickness=0.0035, up_hint=Vector((1.0, 0.0, 0.0)),
                       mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY, chain_name=None, n_bones=0,
                       flutter_start=0.0, flutter_end=0.0)
    b.add_buckle(Vector((-0.069, 0.016, 0.005)), Vector((-1.0, 0.2, 0.0)), w=0.026, h=0.022)
    b.add_gem(Vector((0.064, 0.0, 0.115)), rx=0.014, ry=0.018, rz=0.007,
              rot_euler=(0.0, math.radians(90.0), 0.0), mat_idx=MAT_METAL, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)

    # 4 Stocked Blunt Practice Arrows protruding cleanly from quiver mouth (nocks & fletchings at top z = +0.24..+0.42 m!)
    # The third angle is applied last: it also turns the direction in which the other two lean the arrow.
    arrow_slots = [
        (-0.026, -0.010, 0.415, (math.radians(3.5), math.radians(-4.0), 0.2)),
        (-0.006, 0.014, 0.435, (math.radians(-2.5), math.radians(-1.5), 1.1)),
        (0.016, -0.008, 0.425, (math.radians(2.0), math.radians(3.0), 2.2)),
        (0.032, 0.010, 0.402, (math.radians(3.0), math.radians(-4.5), 3.0)),
    ]
    for ax, ay, top_z, rot_e in arrow_slots:
        vs = len(b.bm.verts)
        # Build exposed upper half of arrow (nock at top_z pointing UP, shaft diving 26 cm down into quiver!)
        b.add_lathe(
            [(0.0030, 0.000), (0.0054, -0.008), (0.0050, -0.022)],
            segs=7, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
        )
        b.add_tube([Vector((0.0, 0.0, -0.020)), Vector((0.0, 0.0, -0.270))], 0.0045, segs=6, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
        for vf in range(3):
            ang_f = math.radians(120.0 * vf)
            rad_f = Vector((math.cos(ang_f), math.sin(ang_f), 0.0))
            tang_f = Vector((-math.sin(ang_f), math.cos(ang_f), 0.0))
            f_pts = [
                rad_f * 0.0044 + Vector((0.0, 0.0, -0.032)),
                rad_f * 0.0125 + Vector((0.0, 0.0, -0.088)),
                rad_f * 0.0044 + Vector((0.0, 0.0, -0.155)),
            ]
            b.add_ribbon_strip(
                f_pts, [0.003, 0.015, 0.003], thickness=0.0014, up_hint=tang_f,
                mat_idx=MAT_PLUME, pal_uv2=(PAL_TRIM if vf == 0 else PAL_SECONDARY),
                chain_name=None, n_bones=0, flutter_start=0.0, flutter_end=0.0,
            )
        xf = Matrix.Translation(Vector((ax, ay, top_z))) @ Euler(rot_e, "XYZ").to_matrix().to_4x4()
        _transform_builder_verts_from(b, vs, xf)


def build_kit_royal_wooden_armory_rack(b: SocketMeshBuilder):
    """
    Royal Wooden Armory Rack Environment Prop (grounded at Z_bl = 0.000 m -> Godot Y = 0.000 m, 1.84 m wide x 0.74 m deep x 1.76 m tall).
    Watertight chamfered Tudor-oak A-frame trestle rack with gilded brass fittings, crimson velvet weapon rests,
    and racked display copies of the Wooden Practice Sword, Wooden Jousting Lance, Recurve Bow, and Stocked Quiver!
    """
    # 1. Heavy Mortised Oak Base Sleepers & Bottom Tie-Beam (grounded cleanly at Z = 0.000 m)
    for sx in (-0.76, 0.76):
        # Foot sleeper (Y = -0.34 .. +0.34 m, Z = 0.00 .. 0.09 m)
        _add_chamfered_beam(
            b, Vector((sx, -0.35, 0.045)), Vector((sx, 0.35, 0.045)),
            hx=0.058, hy=0.045, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
        )
        # Brass foot end-caps
        for sy in (-0.35, 0.35):
            _add_chamfered_beam(
                b, Vector((sx, sy - 0.018, 0.046)), Vector((sx, sy + 0.018, 0.046)),
                hx=0.062, hy=0.048, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
            )
        # A-frame front & rear inclined oak posts converging at apex Z = 1.24 m
        _add_chamfered_beam(
            b, Vector((sx, 0.25, 0.075)), Vector((sx, 0.035, 1.24)),
            hx=0.044, hy=0.042, up_hint=Vector((1.0, 0.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
        )
        _add_chamfered_beam(
            b, Vector((sx, -0.25, 0.075)), Vector((sx, -0.035, 1.24)),
            hx=0.044, hy=0.042, up_hint=Vector((1.0, 0.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
        )
        # Mid-height gothic cross-tie & gilded Tudor rose finial atop each post
        _add_chamfered_beam(
            b, Vector((sx, -0.16, 0.58)), Vector((sx, 0.16, 0.58)),
            hx=0.036, hy=0.034, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
        )
        b.add_lathe(
            [(0.056, 1.22), (0.066, 1.26), (0.038, 1.31), (0.052, 1.36), (0.006, 1.42)],
            segs=10, center=Vector((sx, 0.0, 0.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
        )

    # 2. Lower Plinth Shelf & Upper Crimson-Velvet Padded Weapon Crossbars (spanning X = -0.84 .. +0.84 m)
    _add_chamfered_beam(
        b, Vector((-0.84, 0.02, 0.22)), Vector((0.84, 0.02, 0.22)),
        hx=0.18, hy=0.032, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    # Wide crimson-velvet butt-rest runner on lower shelf (Y = -0.06 .. +0.18 m, Z = 0.258 m)
    _add_chamfered_beam(
        b, Vector((-0.74, 0.06, 0.256)), Vector((0.74, 0.06, 0.256)),
        hx=0.125, hy=0.012, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_SECONDARY,
    )
    # Upper notched display crossbar (Z = 0.98 m, Y = -0.02 m) + extended forward brass J-hooks (reaching Y = +0.24 m!)
    _add_chamfered_beam(
        b, Vector((-0.84, -0.02, 0.98)), Vector((0.84, -0.02, 0.98)),
        hx=0.042, hy=0.044, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    for px in (-0.61, -0.51, -0.24, 0.12, 0.30, 0.56):
        b.add_tube(
            [Vector((px, 0.01, 0.98)), Vector((px, 0.21, 0.97)), Vector((px, 0.24, 1.03))],
            [0.013, 0.011, 0.009], segs=6, mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
        )

    # Raised Gothic Header Arch & Royal Heraldic Shield Medallion at Z = 1.34 m (100% ABOVE & CLEAR of all 4 racked weapons!)
    _add_chamfered_beam(
        b, Vector((-0.78, -0.03, 1.20)), Vector((0.78, -0.03, 1.20)),
        hx=0.032, hy=0.034, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    _add_chamfered_beam(
        b, Vector((-0.24, -0.03, 1.21)), Vector((0.0, -0.03, 1.38)),
        hx=0.028, hy=0.030, up_hint=Vector((0.0, 1.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    _add_chamfered_beam(
        b, Vector((0.24, -0.03, 1.21)), Vector((0.0, -0.03, 1.38)),
        hx=0.028, hy=0.030, up_hint=Vector((0.0, 1.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    b.add_gem(Vector((0.0, 0.025, 1.33)), rx=0.075, ry=0.092, rz=0.022,
              rot_euler=(math.radians(-90.0), 0.0, 0.0), mat_idx=MAT_METAL, gem_pal=PAL_SECONDARY, bezel_pal=PAL_TRIM)

    # 3. Four Generously Separated Racked Display Weapons in Front Plane (Y = +0.16..+0.21 m -> 0 beam/medallion intersections!)
    # (a) Slot 1 (X = -0.56 m): Wooden Practice Sword mounted HILT-UP (rounded tip seated in lower velvet runner at Z=0.27m,
    #     210 mm gilded crossguard resting atop twin brass J-hooks (-0.61, -0.51) at Z=0.98m, crimson grip & rose pommel up!)
    vs_sw = len(b.bm.verts)
    build_weapon_wooden_practice_sword(b, include_tassel_dyn=False)
    xf_sw = Matrix.Translation(Vector((-0.56, 0.165, 1.055))) @ Euler((math.radians(-2.5), math.radians(180.0), 0.0), "XYZ").to_matrix().to_4x4()
    _transform_builder_verts_from(b, vs_sw, xf_sw)

    # (b) Slot 2 (X = -0.24 m): Wooden Jousting Lance seated butt-down on velvet plinth, shaft resting in front J-hook (0 beam clip!)
    vs_ln = len(b.bm.verts)
    build_weapon_wooden_jousting_lance(b, include_pennant_dyn=False)
    xf_ln = Matrix.Translation(Vector((-0.24, 0.165, 0.695))) @ Euler((math.radians(-2.5), math.radians(-5.0), 0.0), "XYZ").to_matrix().to_4x4() @ Matrix.Scale(0.75, 4)
    _transform_builder_verts_from(b, vs_ln, xf_ln)

    # (c) Slot 3 (X = +0.21 m): Wooden Practice Recurve Bow hung diagonally across twin front J-hooks (+0.12, +0.30) at Y=+0.205m (0 rail touch!)
    vs_bw = len(b.bm.verts)
    build_weapon_wooden_practice_bow(b)
    xf_bw = Matrix.Translation(Vector((0.21, 0.205, 0.725))) @ Euler((math.radians(-2.0), math.radians(-34.0), math.radians(-4.0)), "XYZ").to_matrix().to_4x4() @ Matrix.Scale(0.76, 4)
    _transform_builder_verts_from(b, vs_bw, xf_bw)

    # (d) Slot 4 (X = +0.56 m): Stocked Crimson-Leather Quiver seated base-down on velvet runner at Y=+0.175 m (fletchings top Z=0.92m, +16 cm clear in front of crossbar!)
    vs_qv = len(b.bm.verts)
    build_acc_leather_practice_quiver(b)
    xf_qv = Matrix.Translation(Vector((0.56, 0.175, 0.595))) @ Euler((math.radians(-2.5), math.radians(-4.0), 0.0), "XYZ").to_matrix().to_4x4() @ Matrix.Scale(0.92, 4)
    _transform_builder_verts_from(b, vs_qv, xf_qv)


def build_kit_royal_archery_bullseye(b: SocketMeshBuilder):
    """
    Royal Tournament Archery Bullseye Target Stand (grounded at Z_bl = 0.000 m -> Godot Y = 0.000 m, 1.82 m tall).
    Watertight chamfered Tudor-oak A-frame easel tripod + braided straw target roundel (center Z = 1.24 m, radius = 0.52 m)
    with raised 3D concentric UV2 heraldic scoring rings (Gold Bullseye, Crimson Inner, Ivory Outer, Oak Rim) & pennant finial!
    """
    # 1. Three Mortised Oak Easel Legs grounded cleanly at Z = 0.000 m converging to apex Z = 1.72 m
    leg_bases = [
        (Vector((-0.52, 0.24, 0.02)), Vector((-0.06, 0.05, 1.72))),
        (Vector((0.52, 0.24, 0.02)), Vector((0.06, 0.05, 1.72))),
        (Vector((0.00, -0.58, 0.02)), Vector((0.00, -0.04, 1.68))),
    ]
    for p0, p1 in leg_bases:
        _add_chamfered_beam(b, p0, p1, hx=0.040, hy=0.038, up_hint=Vector((0.0, 1.0, 0.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY)
        # Brass ground-shoe cap at Z = 0.000..0.055 m
        _add_chamfered_beam(
            b, Vector((p0.x, p0.y, 0.000)), Vector((p0.x, p0.y, 0.058)),
            hx=0.046, hy=0.046, up_hint=Vector((0.0, 1.0, 0.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM,
        )
    # Horizontal oak target-support ledger shelf at Z = 0.68 m + gilded apex finial crown at Z = 1.72..1.84 m
    _add_chamfered_beam(
        b, Vector((-0.54, 0.16, 0.68)), Vector((0.54, 0.16, 0.68)),
        hx=0.042, hy=0.038, up_hint=Vector((0.0, 0.0, 1.0)), mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY,
    )
    b.add_lathe(
        [(0.045, 1.70), (0.058, 1.74), (0.034, 1.79), (0.005, 1.84)],
        segs=10, center=Vector((0.0, 0.02, 0.0)), mat_idx=MAT_METAL, pal_uv2=PAL_TRIM, cap_ends=True,
    )

    # 2. ONE Single Closed Watertight Manifold Straw Roundel + 8mm Bevel-Stepped Concentric Scoring Rings!
    #    Zero overlapping surfaces (0 Z-fighting flicker) AND zero open boundary edges (100% outward normals!).
    vs_rd = len(b.bm.verts)
    fs_rd = len(b.bm.faces)
    b.add_lathe(
        [
            (0.004, 0.000), (0.510, 0.000), (0.525, 0.020), (0.525, 0.095), (0.505, 0.115),
            (0.490, 0.115), (0.484, 0.123), (0.380, 0.123),
            (0.374, 0.131), (0.250, 0.131),
            (0.244, 0.139), (0.120, 0.139),
            (0.114, 0.148), (0.058, 0.154), (0.004, 0.156),
        ],
        segs=24, mat_idx=MAT_CLOTH, pal_uv2=PAL_PRIMARY, cap_ends=True,
    )
    b.bm.faces.ensure_lookup_table()
    # Assign crisp concentric UV2 heraldic ring palettes by radial distance on the front face (z >= 0.114)
    for fi_r in range(fs_rd, len(b.bm.faces)):
        face_r = b.bm.faces[fi_r]
        fc_r = face_r.calc_center_median()
        if fc_r.z < 0.114:
            continue
        r_m = math.hypot(fc_r.x, fc_r.y)
        if r_m < 0.118:
            face_r.material_index = MAT_METAL
            pal_r = PAL_TRIM        # Gleaming Gold Royal Bullseye (+50)
        elif r_m < 0.247:
            face_r.material_index = MAT_CLOTH
            pal_r = PAL_SECONDARY   # Royal Tournament Crimson Inner Ring (+30)
        elif r_m < 0.377:
            face_r.material_index = MAT_CLOTH
            pal_r = PAL_PRIMARY     # Warm Ivory/Straw Middle Ring (+15)
        elif r_m < 0.487:
            face_r.material_index = MAT_CLOTH
            pal_r = PAL_SECONDARY   # Royal Tournament Crimson Outer Ring (+15)
        else:
            face_r.material_index = MAT_CLOTH
            pal_r = PAL_PRIMARY     # Braided Straw Outer Rim
        sec_w, trim_w = pal_r
        for lp in face_r.loops:
            lp[b.uv2_layer].uv = (float(sec_w), 1.0 - float(trim_w))
    # Rotate roundel so local +Z faces forward (+Y_bl, tilted -7 deg upward) centered at (0, 0.15, 1.22)
    xf_rd = Matrix.Translation(Vector((0.0, 0.15, 1.22))) @ Euler((math.radians(-83.0), 0.0, 0.0), "XYZ").to_matrix().to_4x4()
    _transform_builder_verts_from(b, vs_rd, xf_rd)


def _rig_custom_recurve_bow(mesh_obj) -> tuple:
    """
    Create 6-bone articulated draw skeleton on weapon_wooden_practice_bow:
      SocketAttachRoot (0,0,0)
        ├── BowLimb_Upper -> BowTip_Upper
        ├── BowLimb_Lower -> BowTip_Lower
        └── BowStringNock (-0.158, 0.016, 0.038)
    No 'Dyn_' substring so passive SpringBoneSimulator3D never flops the taut bowstring,
    while PrincessCharacter.set_bow_draw_state() pulls BowStringNock directly to RightHand
    and flexes BowLimb_Upper / BowLimb_Lower smoothly!
    """
    arm_data = bpy.data.armatures.new(f"{mesh_obj.name}_Armature")
    arm_obj = bpy.data.objects.new(f"{mesh_obj.name}_Rig", arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    b_root = eb.new("SocketAttachRoot")
    b_root.head = Vector((0.0, 0.0, 0.0))
    b_root.tail = Vector((0.0, 0.0, 0.08))
    b_root.use_deform = True

    b_lu = eb.new("BowLimb_Upper")
    b_lu.head = Vector((0.024, 0.0, 0.165))
    b_lu.tail = Vector((-0.020, 0.0, 0.420))
    b_lu.parent = b_root
    b_lu.use_deform = True

    b_tu = eb.new("BowTip_Upper")
    b_tu.head = b_lu.tail.copy()
    b_tu.tail = Vector((-0.150, 0.0, 0.574))
    b_tu.parent = b_lu
    b_tu.use_connect = True
    b_tu.use_deform = True

    b_ll = eb.new("BowLimb_Lower")
    b_ll.head = Vector((0.024, 0.0, -0.165))
    b_ll.tail = Vector((-0.020, 0.0, -0.420))
    b_ll.parent = b_root
    b_ll.use_deform = True

    b_tl = eb.new("BowTip_Lower")
    b_tl.head = b_ll.tail.copy()
    b_tl.tail = Vector((-0.150, 0.0, -0.574))
    b_tl.parent = b_ll
    b_tl.use_connect = True
    b_tl.use_deform = True

    b_nock = eb.new("BowStringNock")
    b_nock.head = Vector((-0.158, 0.016, 0.064))
    b_nock.tail = Vector((-0.208, 0.016, 0.064))
    b_nock.parent = b_root
    b_nock.use_deform = True

    bpy.ops.object.mode_set(mode="OBJECT")

    vgs = {bn: mesh_obj.vertex_groups.new(name=bn) for bn in ("SocketAttachRoot", "BowLimb_Upper", "BowTip_Upper", "BowLimb_Lower", "BowTip_Lower", "BowStringNock")}
    for v in mesh_obj.data.vertices:
        co = v.co
        # Bowstring vertices live behind x < -0.144 across |z| < 0.576
        if co.x < -0.144 and abs(co.z) < 0.565 and abs(co.y) < 0.028:
            t_mid = max(0.0, 1.0 - abs(co.z - 0.064) / 0.536)
            w_nock = t_mid ** 0.85
            tip_bn = "BowTip_Upper" if co.z >= 0.064 else "BowTip_Lower"
            vgs["BowStringNock"].add([v.index], w_nock, "REPLACE")
            if 1.0 - w_nock > 1e-4:
                vgs[tip_bn].add([v.index], 1.0 - w_nock, "REPLACE")
        elif abs(co.z) <= 0.165:
            vgs["SocketAttachRoot"].add([v.index], 1.0, "REPLACE")
        elif co.z > 0.165:
            u = min(1.0, (co.z - 0.165) / (0.580 - 0.165))
            if u < 0.55:
                w_l = min(1.0, u / 0.18)
                vgs["SocketAttachRoot"].add([v.index], 1.0 - w_l, "REPLACE")
                vgs["BowLimb_Upper"].add([v.index], w_l, "REPLACE")
            else:
                w_t = (u - 0.55) / 0.45
                vgs["BowLimb_Upper"].add([v.index], 1.0 - w_t, "REPLACE")
                vgs["BowTip_Upper"].add([v.index], w_t, "REPLACE")
        else:
            u = min(1.0, (-co.z - 0.165) / (0.580 - 0.165))
            if u < 0.55:
                w_l = min(1.0, u / 0.18)
                vgs["SocketAttachRoot"].add([v.index], 1.0 - w_l, "REPLACE")
                vgs["BowLimb_Lower"].add([v.index], w_l, "REPLACE")
            else:
                w_t = (u - 0.55) / 0.45
                vgs["BowLimb_Lower"].add([v.index], 1.0 - w_t, "REPLACE")
                vgs["BowTip_Lower"].add([v.index], w_t, "REPLACE")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return arm_obj, 0


def build_and_export_wooden_weapons(project_root: str) -> list:
    """Build, clean, rig, bake COLOR_0 outlines, export, and validate all 6 V10 wooden weapons & armory rack GLBs."""
    weapon_specs = [
        {
            "id": "weapon_wooden_practice_sword",
            "display_name": "Royal Wooden Practice Sword",
            "rel_dir": "assets/weapons",
            "socket_id": "weapon_grip_r",
            "max_tris": 1400,
            "static_prop": False,
            "custom_bow_rig": False,
            "builder": build_weapon_wooden_practice_sword,
            "default_palette": ["#C68E53", "#8E1D34", "#E6BE5A"],
        },
        {
            "id": "weapon_wooden_jousting_lance",
            "display_name": "Royal Wooden Jousting Lance",
            "rel_dir": "assets/weapons",
            "socket_id": "weapon_grip_r",
            "max_tris": 1600,
            "static_prop": False,
            "custom_bow_rig": False,
            "builder": build_weapon_wooden_jousting_lance,
            "default_palette": ["#CCA068", "#A41C38", "#E8C25E"],
        },
        {
            "id": "weapon_wooden_practice_bow",
            "display_name": "Royal Wooden Practice Recurve Bow",
            "rel_dir": "assets/weapons",
            "socket_id": "weapon_grip_l",
            "max_tris": 1400,
            "static_prop": False,
            "custom_bow_rig": True,
            "builder": build_weapon_wooden_practice_bow,
            "default_palette": ["#A86E3B", "#8C1C34", "#EAC462"],
        },
        {
            "id": "weapon_wooden_blunt_arrow",
            "display_name": "Wooden Blunt Practice Arrow",
            "rel_dir": "assets/weapons",
            "socket_id": "weapon_grip_r",
            "max_tris": 420,
            "static_prop": False,
            "custom_bow_rig": False,
            "builder": build_weapon_wooden_blunt_arrow,
            "default_palette": ["#D6AE78", "#A81E3A", "#E8C25E"],
        },
        {
            "id": "acc_leather_practice_quiver",
            "display_name": "Royal Leather Practice Quiver",
            "rel_dir": "assets/weapons",
            "socket_id": "quiver_hip_r",
            "max_tris": 900,
            "static_prop": False,
            "custom_bow_rig": False,
            "builder": build_acc_leather_practice_quiver,
            "default_palette": ["#5E3522", "#9A1C36", "#E6BE5A"],
        },
        {
            "id": "kit_royal_wooden_armory_rack",
            "display_name": "Royal Wooden Armory Rack",
            "rel_dir": "assets/tracks/kit",
            "socket_id": "world_grounded",
            "max_tris": 2400,
            "static_prop": True,
            "custom_bow_rig": False,
            "builder": build_kit_royal_wooden_armory_rack,
            "default_palette": ["#9C6B3C", "#941C34", "#E6BE5A"],
        },
        {
            "id": "kit_royal_archery_bullseye",
            "display_name": "Royal Tournament Archery Bullseye",
            "rel_dir": "assets/tracks/kit",
            "socket_id": "world_grounded",
            "max_tris": 1400,
            "static_prop": True,
            "custom_bow_rig": False,
            "builder": build_kit_royal_archery_bullseye,
            "default_palette": ["#D8B878", "#A61C38", "#EAC462"],
        },
    ]

    results = []
    for sp in weapon_specs:
        item_id = sp["id"]
        max_tris = sp["max_tris"]
        rel_dir = sp["rel_dir"]
        out_dir = os.path.join(project_root, rel_dir)
        os.makedirs(out_dir, exist_ok=True)
        out_glb = os.path.join(out_dir, f"{item_id}.glb")

        bpy.ops.wm.read_factory_settings(use_empty=True)
        all_mats = create_canonical_materials()

        builder = SocketMeshBuilder()
        sp["builder"](builder)

        builder.bm.verts.index_update()
        builder.bm.verts.ensure_lookup_table()
        idx_bind = {v.index: builder.vert_bind.get(v, (None, 0.0)) for v in builder.bm.verts}

        me = bpy.data.meshes.new(f"{item_id}_Mesh")
        builder.bm.to_mesh(me)
        builder.bm.free()

        mesh_obj = bpy.data.objects.new(item_id, me)
        bpy.context.collection.objects.link(mesh_obj)

        used_mat_ids = sorted({p.material_index for p in me.polygons}) or [0]
        remap = {}
        for new_i, old_i in enumerate(used_mat_ids):
            mesh_obj.data.materials.append(all_mats[old_i])
            remap[old_i] = new_i
        for p in me.polygons:
            p.material_index = remap.get(p.material_index, 0)

        if "UVMap" in me.uv_layers:
            me.uv_layers.active = me.uv_layers["UVMap"]

        cad.clean_mesh_geometry(mesh_obj)
        if len(mesh_obj.data.vertices) != len(idx_bind):
            idx_bind = {v.index: idx_bind.get(v.index, (None, 0.0)) for v in mesh_obj.data.vertices}

        arm_obj = None
        dyn_count = 0
        if sp["custom_bow_rig"]:
            arm_obj, dyn_count = _rig_custom_recurve_bow(mesh_obj)
        elif not sp["static_prop"]:
            arm_obj, dyn_count = rig_socket_mesh(mesh_obj, idx_bind, builder.chains)

        tri_cnt = cad.enforce_tri_budget(mesh_obj, max_tris)
        mesh_obj.data.validate(verbose=False)
        cad.bake_outline_vertex_colors(mesh_obj, tip_thin_uv_y=0.90, zero_boundary_alpha=False)
        mesh_obj.data.validate(verbose=False)
        assert tri_cnt <= max_tris, f"{item_id} tris {tri_cnt} > {max_tris}"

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
            export_skins=(not sp["static_prop"]),
            export_all_influences=False,
            export_def_bones=False,
            export_animations=False,
        )

        glb_info = inspect_glb_binary(out_glb)
        assert glb_info["has_uv0"], f"{item_id} missing TEXCOORD_0!"
        assert glb_info["has_uv1"], f"{item_id} missing TEXCOORD_1 (UV2 palette)!"
        assert glb_info["has_col0"], f"{item_id} missing COLOR_0 (outline TBN normals)!"
        for mn in glb_info["gltf_materials"]:
            assert mn in ALLOWED_MATS, f"{item_id} uses forbidden material '{mn}'!"

        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=out_glb)
        re_meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
        re_arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
        re_tris = sum(cad.count_tris(m) for m in re_meshes)
        re_nans = sum(cad.check_nan_vertices(m) for m in re_meshes)
        re_bones = [bn.name for bn in re_arms[0].data.bones] if re_arms else []
        assert re_nans == 0, f"{item_id} re-import NaNs={re_nans}"
        assert re_tris <= max_tris, f"{item_id} re-import tris={re_tris} > {max_tris}"
        if not sp["static_prop"]:
            assert "SocketAttachRoot" in re_bones, f"{item_id} missing SocketAttachRoot!"
        if sp["custom_bow_rig"]:
            for req_b in ("BowLimb_Upper", "BowLimb_Lower", "BowStringNock"):
                assert req_b in re_bones, f"{item_id} missing articulated bow bone {req_b}!"
        if sp["static_prop"]:
            min_z_re = min((m.matrix_world @ v.co).z for m in re_meshes for v in m.data.vertices)
            assert abs(min_z_re) <= 0.015, f"{item_id} not grounded at Z=0 (min_z={min_z_re:.4f})!"

        print(
            f"[WoodenWeapons] PASS {item_id:34s}: tris={re_tris:4d}/{max_tris:4d}, "
            f"bones={len(re_bones):2d}, mats={glb_info['gltf_materials']}"
        )
        results.append({
            "id": item_id,
            "display_name": sp["display_name"],
            "scene_path": "res://" + rel_dir.replace("\\", "/") + f"/{item_id}.glb",
            "socket_id": sp["socket_id"],
            "static_prop": sp["static_prop"],
            "default_palette": sp["default_palette"],
            "tris": re_tris,
            "bones": re_bones,
            "materials": glb_info["gltf_materials"],
        })

    manifest_w = os.path.join(project_root, "data", "weapons", "manifest_training_weapons.json")
    os.makedirs(os.path.dirname(manifest_w), exist_ok=True)
    with open(manifest_w, "w", encoding="utf-8") as wf:
        json.dump({"version": 1, "item_count": len(results), "items": results}, wf, indent=2)
    print(f"[WoodenWeapons] Wrote manifest ({len(results)} items) -> {manifest_w}")
    return results


def get_50_item_specs() -> list:
    specs = [
        # --- Layer 6 Hats (10) ---
        {"id": "hat_01b_cavalier_tricorne", "display_name": "Plumed Cavalier Tricorne", "slot": "HAT", "sort_order": 10,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_01b_cavalier_tricorne,
         "hat_crown_compress": 0.65, "hat_brim_y": 0.115, "wind_flutter_strength": 0.65,
         "default_palette": ["#23283B", "#C4233C", "#E2BC60"]},
        {"id": "hat_02a_starlight_witch_spire", "display_name": "Starlight Witch Spire Hat", "slot": "HAT", "sort_order": 20,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_02a_starlight_witch_spire,
         "hat_crown_compress": 0.70, "hat_brim_y": 0.115, "wind_flutter_strength": 0.72,
         "default_palette": ["#292045", "#5C3D99", "#F0CF72"]},
        {"id": "hat_03b_renaissance_slashed_tam", "display_name": "Renaissance Noble Tam", "slot": "HAT", "sort_order": 30,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_03b_renaissance_slashed_tam,
         "hat_crown_compress": 0.55, "hat_brim_y": 0.118, "wind_flutter_strength": 0.55,
         "default_palette": ["#78182C", "#F2E6D0", "#DFBA5C"]},
        {"id": "hat_04a_pastoral_ribbon_boater", "display_name": "Pastoral Ribbon Sunhat", "slot": "HAT", "sort_order": 40,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_04a_pastoral_ribbon_boater,
         "hat_crown_compress": 0.60, "hat_brim_y": 0.118, "wind_flutter_strength": 0.85,
         "default_palette": ["#E8D2A6", "#3B70B8", "#D9A84E"]},
        {"id": "hat_05a_sky_aviator_pilot_cap", "display_name": "Sky-Regatta Aviator Cap", "slot": "HAT", "sort_order": 50,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_05a_sky_aviator_pilot_cap,
         "hat_crown_compress": 0.85, "hat_brim_y": 0.098, "is_sheer": False, "wind_flutter_strength": 0.50,
         "default_palette": ["#5E3824", "#F2E5CF", "#C99A48"]},
        {"id": "hat_05b_sky_captain_peaked_cap", "display_name": "Sky-Captain Officer Cap", "slot": "HAT", "sort_order": 60,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_05b_sky_captain_peaked_cap,
         "hat_crown_compress": 0.70, "hat_brim_y": 0.116, "wind_flutter_strength": 0.55,
         "default_palette": ["#F4F2F0", "#1E2B4D", "#E6C05E"]},
        {"id": "hat_06a_winged_valkyrie_casque", "display_name": "Winged Valkyrie Casque", "slot": "HAT", "sort_order": 70,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_06a_winged_valkyrie_casque,
         "hat_crown_compress": 0.75, "hat_brim_y": 0.102, "wind_flutter_strength": 0.45,
         "default_palette": ["#D8DEE8", "#FAF8F5", "#E5BD58"]},
        {"id": "hat_07a_velvet_equestrian_derby", "display_name": "Velvet Equestrian Cap", "slot": "HAT", "sort_order": 80,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_07a_velvet_equestrian_derby,
         "hat_crown_compress": 0.78, "hat_brim_y": 0.110, "wind_flutter_strength": 0.50,
         "default_palette": ["#1E1C26", "#9E1F3A", "#E2BA5C"]},
        {"id": "hat_08a_gothic_rose_bonnet", "display_name": "Gothic Rose Half-Bonnet", "slot": "HAT", "sort_order": 90,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_08a_gothic_rose_bonnet,
         "hat_crown_compress": 0.25, "hat_brim_y": 0.128, "pattern_id": 2, "wind_flutter_strength": 0.75,
         "default_palette": ["#1E1824", "#A81C38", "#F0E8EC"]},
        {"id": "hat_08b_rebel_buckle_cadet_cap", "display_name": "Rebel Buckle Cadet Cap", "slot": "HAT", "sort_order": 100,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_08b_rebel_buckle_cadet_cap,
         "hat_crown_compress": 0.72, "hat_brim_y": 0.112, "wind_flutter_strength": 0.55,
         "default_palette": ["#222026", "#8C1E32", "#D4D8E0"]},
        {"id": "hat_09a_french_ribbon_beret", "display_name": "French Ribbon Beret", "slot": "HAT", "sort_order": 110,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_09a_french_ribbon_beret,
         "hat_crown_compress": 0.55, "hat_brim_y": 0.118, "wind_flutter_strength": 0.60,
         "default_palette": ["#C81D4E", "#FAF5F8", "#F2C94C"]},
        {"id": "hat_09b_catear_velvet_headband", "display_name": "Cat-Ear Velvet Headband", "slot": "HAT", "sort_order": 120,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat_09b_catear_velvet_headband,
         "hat_crown_compress": 0.0, "hat_brim_y": 0.155, "wind_flutter_strength": 0.35,
         "default_palette": ["#221B28", "#F4A6C1", "#F2C94C"]},

        # --- Crowns & Tiaras (8) ---
        {"id": "crown_01a_sovereign_imperial", "display_name": "Sovereign Imperial Crown", "slot": "CROWN", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_01a_sovereign_imperial,
         "default_palette": ["#E6BF5C", "#9E1832", "#FAF6F0"]},
        {"id": "crown_01b_gothic_high_spire", "display_name": "Gothic High-Spire Crown", "slot": "CROWN", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_01b_gothic_high_spire,
         "default_palette": ["#DFB856", "#B81A38", "#F4EEF4"]},
        {"id": "crown_02a_filigree_amethyst_tiara", "display_name": "Filigree Amethyst Tiara", "slot": "CROWN", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_02a_filigree_amethyst_tiara,
         "default_palette": ["#E8C466", "#8B42C4", "#FAF6FF"]},
        {"id": "crown_02b_winged_swan_tiara", "display_name": "Winged Swan Tiara", "slot": "CROWN", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_02b_winged_swan_tiara,
         "default_palette": ["#DDE4F0", "#FAFBFD", "#AEE4FF"]},
        {"id": "crown_03a_elven_laurel_circlet", "display_name": "Elven Laurel Circlet", "slot": "CROWN", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_03a_elven_laurel_circlet,
         "default_palette": ["#E2BC5A", "#229E62", "#F2D479"]},
        {"id": "crown_03b_floral_ribbon_wreath", "display_name": "Floral Ribbon Wreath", "slot": "CROWN", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_03b_floral_ribbon_wreath,
         "wind_flutter_strength": 0.78, "default_palette": ["#4E8254", "#F29CB8", "#FFF0D6"]},
        {"id": "crown_04a_mini_tilted_coronet", "display_name": "Mini Tilted Coronet", "slot": "CROWN", "sort_order": 70,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_04a_mini_tilted_coronet,
         "default_palette": ["#EAC460", "#C8244A", "#FAF6F0"]},
        {"id": "crown_04b_winged_ruby_diadem", "display_name": "Winged Ruby Diadem", "slot": "CROWN", "sort_order": 80,
         "rel_dir": "assets/characters/accessories/crowns", "socket_id": "headpiece", "builder": build_crown_04b_winged_ruby_diadem,
         "default_palette": ["#E6BE58", "#C81C3E", "#FFF2C8"]},

        # --- Eyewear (8) ---
        {"id": "eyewear_01a_scholar_halfrim", "display_name": "Scholar Half-Rim Spectacles", "slot": "EYEWEAR", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_01a_scholar_halfrim,
         "default_palette": ["#DFB858", "#D6EEFF", "#F4E2A8"]},
        {"id": "eyewear_01b_alchemist_round_chains", "display_name": "Alchemist Round Glasses", "slot": "EYEWEAR", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_01b_alchemist_round_chains,
         "wind_flutter_strength": 0.35, "default_palette": ["#D8AE4E", "#CDE8F8", "#F4D47A"]},
        {"id": "eyewear_02a_brass_aviator_goggles", "display_name": "Brass Aviator Goggles", "slot": "EYEWEAR", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_02a_brass_aviator_goggles,
         "default_palette": ["#5C3622", "#E8A638", "#D6A84E"]},
        {"id": "eyewear_02b_winged_crystal_visor", "display_name": "Winged Crystal Visor", "slot": "EYEWEAR", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_02b_winged_crystal_visor,
         "default_palette": ["#E5BF5C", "#5CE2FA", "#FFF6DC"]},
        {"id": "eyewear_03a_noble_chain_monocle", "display_name": "Noble Chain Monocle", "slot": "EYEWEAR", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_03a_noble_chain_monocle,
         "wind_flutter_strength": 0.40, "default_palette": ["#E2BC5A", "#DCF0FF", "#F5D984"]},
        {"id": "eyewear_03b_clockwork_loupe_monocle", "display_name": "Clockwork Loupe Monocle", "slot": "EYEWEAR", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_03b_clockwork_loupe_monocle,
         "default_palette": ["#C49642", "#9EE8C8", "#E8C468"]},
        {"id": "eyewear_04a_butterfly_masquerade", "display_name": "Butterfly Masquerade Mask", "slot": "EYEWEAR", "sort_order": 70,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_04a_butterfly_masquerade,
         "default_palette": ["#E5BE5C", "#A4244E", "#FFF2CC"]},
        {"id": "eyewear_04b_rose_heart_shades", "display_name": "Rose Heart Shades", "slot": "EYEWEAR", "sort_order": 80,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_04b_rose_heart_shades,
         "default_palette": ["#E8C26A", "#E85888", "#FAF5F0"]},
        {"id": "eyewear_05a_cateye_idol_sunglasses", "display_name": "Cat-Eye Idol Sunglasses", "slot": "EYEWEAR", "sort_order": 90,
         "rel_dir": "assets/characters/accessories/eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear_05a_cateye_idol_sunglasses,
         "default_palette": ["#FFF5F8", "#E84A7F", "#F2C94C"]},

        # --- Earrings (8, bilateral) ---
        {"id": "earring_01a_bow_pearl_teardrop", "display_name": "Bow Pearl Teardrop", "slot": "EARRINGS", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_01a_bow_pearl_teardrop, "default_palette": ["#E5BE5C", "#FAF6F0", "#F4D47A"]},
        {"id": "earring_01b_twin_pearl_hook", "display_name": "Twin Pearl Hook", "slot": "EARRINGS", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_01b_twin_pearl_hook, "default_palette": ["#E5BE5C", "#FAF6F0", "#F0D27C"]},
        {"id": "earring_02a_starlight_chandelier", "display_name": "Starlight Chandelier", "slot": "EARRINGS", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_02a_starlight_chandelier, "default_palette": ["#E6C262", "#9CE4FF", "#FFF2B2"]},
        {"id": "earring_02b_ruby_gold_tassel", "display_name": "Ruby Gold Tassel", "slot": "EARRINGS", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_02b_ruby_gold_tassel, "wind_flutter_strength": 0.45,
         "default_palette": ["#E2B854", "#C41C3C", "#F2D276"]},
        {"id": "earring_03a_valkyrie_wing_cuff", "display_name": "Valkyrie Wing Cuff", "slot": "EARRINGS", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_03a_valkyrie_wing_cuff, "default_palette": ["#E6C05E", "#C82042", "#FFF4CC"]},
        {"id": "earring_03b_sword_rose_climber", "display_name": "Sword Rose Climber", "slot": "EARRINGS", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_03b_sword_rose_climber, "default_palette": ["#DCE4F0", "#BE1E40", "#E8C460"]},
        {"id": "earring_04a_twisted_hoop_heart", "display_name": "Twisted Hoop Heart", "slot": "EARRINGS", "sort_order": 70,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_04a_twisted_hoop_heart, "default_palette": ["#E5BE5A", "#D02248", "#F6DA86"]},
        {"id": "earring_04b_heraldic_enamel_huggie", "display_name": "Heraldic Enamel Huggie", "slot": "EARRINGS", "sort_order": 80,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_04b_heraldic_enamel_huggie, "default_palette": ["#E5BE5A", "#223678", "#F6DA84"]},
        {"id": "earring_05a_classic_gem_studs", "display_name": "Classic Gem Studs", "slot": "EARRINGS", "sort_order": 90,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_05a_classic_gem_studs, "default_palette": ["#E8C460", "#E6F4FF", "#FFFFFF"]},
        {"id": "earring_05b_classic_big_hoops", "display_name": "Classic Big Hoops", "slot": "EARRINGS", "sort_order": 100,
         "rel_dir": "assets/characters/accessories/earrings", "socket_id": "earring_r", "bilateral": True,
         "builder": build_earring_05b_classic_big_hoops, "wind_flutter_strength": 0.25,
         "default_palette": ["#EAC460", "#FAF6FF", "#FFF2B2"]},

        # --- Bracelets (8, bilateral) ---
        {"id": "bracelet_01a_triple_gold_bangles", "display_name": "Triple Gold Bangles", "slot": "BRACELETS", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_01a_triple_gold_bangles, "default_palette": ["#E6BE5A", "#F0D284", "#D8A448"]},
        {"id": "bracelet_01b_coiled_laurel_armlet", "display_name": "Coiled Laurel Armlet", "slot": "BRACELETS", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_01b_coiled_laurel_armlet, "default_palette": ["#E2BA56", "#C89E44", "#F4D67C"]},
        {"id": "bracelet_02a_royal_charm_chain", "display_name": "Royal Charm Chain", "slot": "BRACELETS", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_02a_royal_charm_chain, "default_palette": ["#E5BE5A", "#C42044", "#F6DC88"]},
        {"id": "bracelet_02b_pearl_heart_locket", "display_name": "Pearl Heart Locket", "slot": "BRACELETS", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_02b_pearl_heart_locket, "default_palette": ["#FAF6F0", "#CC2046", "#E8C260"]},
        {"id": "bracelet_03a_heraldic_ruby_cuff", "display_name": "Heraldic Ruby Cuff", "slot": "BRACELETS", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_03a_heraldic_ruby_cuff, "default_palette": ["#E4BC58", "#B81A38", "#F4D47A"]},
        {"id": "bracelet_03b_duelist_buckle_band", "display_name": "Duelist Buckle Band", "slot": "BRACELETS", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_03b_duelist_buckle_band, "default_palette": ["#4E2C1E", "#7A2032", "#E2BC5C"]},
        {"id": "bracelet_04a_silk_rose_corsage", "display_name": "Silk Rose Corsage", "slot": "BRACELETS", "sort_order": 70,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_04a_silk_rose_corsage, "wind_flutter_strength": 0.65,
         "default_palette": ["#F4EEF2", "#D42A54", "#E6C060"]},
        {"id": "bracelet_04b_chantilly_cameo_wristlet", "display_name": "Chantilly Cameo Wristlet", "slot": "BRACELETS", "sort_order": 80,
         "rel_dir": "assets/characters/accessories/bracelets", "socket_id": "wrist_r", "bilateral": True,
         "builder": build_bracelet_04b_chantilly_cameo_wristlet, "pattern_id": 2, "wind_flutter_strength": 0.40,
         "default_palette": ["#FAF4F6", "#8E1E3C", "#E4BE5C"]},

        # --- Rings (8, bilateral) ---
        {"id": "ring_01a_wax_seal_signet", "display_name": "Wax Seal Signet", "slot": "RINGS", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_01a_wax_seal_signet, "default_palette": ["#E4BC58", "#A81C38", "#F6DA84"]},
        {"id": "ring_01b_enamel_crown_signet", "display_name": "Enamel Crown Signet", "slot": "RINGS", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_01b_enamel_crown_signet, "default_palette": ["#E4BC58", "#B81A38", "#FFF2BE"]},
        {"id": "ring_02a_star_sapphire_halo", "display_name": "Star Sapphire Halo", "slot": "RINGS", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_02a_star_sapphire_halo, "default_palette": ["#DDE4F0", "#2258C8", "#F4FAFF"]},
        {"id": "ring_02b_diamond_tiara_band", "display_name": "Diamond Tiara Band", "slot": "RINGS", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_02b_diamond_tiara_band, "default_palette": ["#E8C262", "#DCEEFF", "#FFFFFF"]},
        {"id": "ring_03a_valkyrie_claw_armor", "display_name": "Valkyrie Claw Armor", "slot": "RINGS", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_03a_valkyrie_claw_armor, "default_palette": ["#D8E0EC", "#B8C4D8", "#E6BE5A"]},
        {"id": "ring_03b_twin_chain_ring_harness", "display_name": "Twin Chain Ring Harness", "slot": "RINGS", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_03b_twin_chain_ring_harness, "default_palette": ["#E6BE5A", "#C42044", "#F4D680"]},
        {"id": "ring_04a_rose_vine_midi_stack", "display_name": "Rose Vine Midi Stack", "slot": "RINGS", "sort_order": 70,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_04a_rose_vine_midi_stack, "default_palette": ["#E2A898", "#CC2048", "#E8C466"]},
        {"id": "ring_04b_celestial_moon_star_bands", "display_name": "Celestial Moon Star Bands", "slot": "RINGS", "sort_order": 80,
         "rel_dir": "assets/characters/accessories/rings", "socket_id": "ring_r", "bilateral": True,
         "builder": build_ring_04b_celestial_moon_star_bands, "default_palette": ["#E6C05C", "#DCE4F2", "#FFF2B2"]},

        # --- Necklaces & Chokers (6, NEW NECKLACE Slot) ---
        {"id": "neck_01a_teardrop_gem_pendant", "display_name": "Royal Teardrop Gem Pendant", "slot": "NECKLACE", "sort_order": 10,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_pendant",
         "builder": build_neck_01a_teardrop_gem_pendant, "wind_flutter_strength": 0.22,
         "default_palette": ["#EAC460", "#D01C42", "#F4FAFF"]},
        {"id": "neck_01b_triplestrand_pearl_choker", "display_name": "Triple-Strand Pearl Choker", "slot": "NECKLACE", "sort_order": 20,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_choker",
         "builder": build_neck_01b_triplestrand_pearl_choker,
         "default_palette": ["#FAF6F0", "#2258C8", "#EAC460"]},
        {"id": "neck_02a_velvet_cameo_choker", "display_name": "Velvet Cameo Ribbon Choker", "slot": "NECKLACE", "sort_order": 30,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_choker",
         "builder": build_neck_02a_velvet_cameo_choker, "wind_flutter_strength": 0.20,
         "default_palette": ["#241829", "#C82048", "#EAC460"]},
        {"id": "neck_02b_layered_sunburst_chains", "display_name": "Layered Sunburst Gold Chains", "slot": "NECKLACE", "sort_order": 40,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_pendant",
         "builder": build_neck_02b_layered_sunburst_chains, "wind_flutter_strength": 0.25,
         "default_palette": ["#EAC460", "#FFF2B2", "#F6D878"]},
        {"id": "neck_03a_winged_heart_choker", "display_name": "Winged Heart Collar Choker", "slot": "NECKLACE", "sort_order": 50,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_choker",
         "builder": build_neck_03a_winged_heart_choker,
         "default_palette": ["#FCE4EC", "#E62E5C", "#EAC460"]},
        {"id": "neck_03b_diamond_riviere_necklace", "display_name": "Diamond Rivière Necklace", "slot": "NECKLACE", "sort_order": 60,
         "rel_dir": "assets/characters/accessories/necklaces", "socket_id": "neck_pendant",
         "builder": build_neck_03b_diamond_riviere_necklace, "wind_flutter_strength": 0.20,
         "default_palette": ["#E2E8F4", "#F4FAFF", "#AEE4FF"]},
    ]
    specs += starbloom_jewels.specs()
    return specs


def main():
    args = parse_args()
    project_root = os.path.abspath(args.project_root) if args.project_root else os.path.abspath(
        os.path.join(SCRIPT_DIR, "..", "..")
    )
    cage_blend = os.path.abspath(os.path.join(project_root, args.cage_blend)) if not os.path.isabs(args.cage_blend) else args.cage_blend
    base_glb = os.path.join(project_root, "assets", "characters", "princess_base", "base_princess.glb")
    sha_before = sha256_file(base_glb) if os.path.exists(base_glb) else ""

    socket_json_path = os.path.join(project_root, "assets", "characters", "princess_base", "socket_transforms.json")
    bvh, center, _, landmarks = extract_landmarks_and_bake_sockets(cage_blend, socket_json_path)

    if args.build_wooden_weapons:
        w_res = build_and_export_wooden_weapons(project_root)
        sha_after_w = sha256_file(base_glb) if os.path.exists(base_glb) else ""
        assert sha_before == sha_after_w, f"base_princess.glb SHA-256 CHANGED! {sha_before} != {sha_after_w}"
        print(f"[WoodenWeapons] ALL {len(w_res)} WOODEN WEAPONS & ARMORY RACK PASS! base_princess.glb SHA-256 unchanged: {sha_after_w}")
        if not args.build_all:
            return

    if args.bake_only and not args.build_all:
        print("[Sockets] --bake-only complete.")
        return

    if not args.build_all:
        print("Pass --build-all (or --bake-only) to execute.")
        return

    all_specs = get_50_item_specs()
    specs = all_specs
    if args.filter:
        tokens = [t.strip() for t in args.filter.split(",") if t.strip()]
        specs = [s for s in all_specs if any(tok in s["id"] for tok in tokens)]

    results = []
    for sp in specs:
        results.append(build_and_export_item(sp, bvh, center, landmarks, project_root))

    manifest_path = os.path.join(project_root, "data", "accessories", "manifest_socket_items.json")
    if not args.filter or args.merge_manifest:
        final_results = list(results)
        if args.filter and args.merge_manifest and os.path.isfile(manifest_path):
            with open(manifest_path, "r", encoding="utf-8") as ef:
                existing = json.load(ef)
            by_id = {it["id"]: it for it in existing.get("items", []) if isinstance(it, dict) and "id" in it}
            for it in results:
                by_id[it["id"]] = it
            spec_order = [s["id"] for s in all_specs]
            final_results = [by_id[sid] for sid in spec_order if sid in by_id]
        if not args.filter:
            assert len(final_results) == len(all_specs), f"Expected {len(all_specs)} socket items, built {len(final_results)}"
        os.makedirs(os.path.dirname(manifest_path), exist_ok=True)
        slot_counts = {}
        for r in final_results:
            slot_counts[r["slot"]] = slot_counts.get(r["slot"], 0) + 1
        manifest = {
            "version": 1,
            "item_count": len(final_results),
            "slot_counts": slot_counts,
            "socket_transforms_path": "res://assets/characters/princess_base/socket_transforms.json",
            "max_hat_tris": HAT_MAX_TRIS,
            "max_accessory_tris": ACC_MAX_TRIS,
            "max_dynamic_bones": MAX_DYN_BONES,
            "items": final_results,
        }
        with open(manifest_path, "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2)
        print(f"[Sockets] Wrote manifest ({len(final_results)} items) -> {manifest_path}")

    sha_after = sha256_file(base_glb) if os.path.exists(base_glb) else ""
    assert sha_before == sha_after, f"base_princess.glb SHA-256 CHANGED! {sha_before} != {sha_after}"
    print(f"[Sockets] ALL {len(results)} ITEMS PASS! base_princess.glb SHA-256 unchanged: {sha_after}")


if __name__ == "__main__":
    main()
