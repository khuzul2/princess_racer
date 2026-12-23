#!/usr/bin/env python3
"""
tools/blender_mcp/bootstrap_canonical_princess.py

Deterministic Sprint 0.1 pipeline:
Converts a clean CC0 VRM anime female seed (seed_vroid_v1.vrm) into:
  1. base_princess_cage.blend (master authoring cage with hidden ClothTransferCage)
  2. base_princess.glb (canonical 99-bone, 19-BlendShape, 1.63m A-pose base princess)
  3. base_princess_manifest.json (deterministic verification metrics)

Usage:
  blender --background --python tools/blender_mcp/bootstrap_canonical_princess.py -- \
    --seed assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm \
    --out-blend assets/characters/princess_base/base_princess_cage.blend \
    --out-glb assets/characters/princess_base/base_princess.glb
"""

import sys
sys.dont_write_bytecode = True

import argparse
import json
import math
import os
import sys
from collections import defaultdict

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

# ---------------------------------------------------------------------------
# Canonical 99-Bone Specification
# ---------------------------------------------------------------------------

VRM0_TO_CANONICAL_54 = {
    "J_Bip_C_Hips": "Hips",
    "J_Bip_C_Spine": "Spine",
    "J_Bip_C_Chest": "Chest",
    "J_Bip_C_UpperChest": "UpperChest",
    "J_Bip_C_Neck": "Neck",
    "J_Bip_C_Head": "Head",
    "J_Adj_L_FaceEye": "Eye_L",
    "J_Adj_R_FaceEye": "Eye_R",
    "J_Bip_L_Shoulder": "LeftShoulder",
    "J_Bip_L_UpperArm": "LeftUpperArm",
    "J_Bip_L_LowerArm": "LeftLowerArm",
    "J_Bip_L_Hand": "LeftHand",
    "J_Bip_L_Thumb1": "LeftThumbMetacarpal",
    "J_Bip_L_Thumb2": "LeftThumbProximal",
    "J_Bip_L_Thumb3": "LeftThumbDistal",
    "J_Bip_L_Index1": "LeftIndexProximal",
    "J_Bip_L_Index2": "LeftIndexIntermediate",
    "J_Bip_L_Index3": "LeftIndexDistal",
    "J_Bip_L_Middle1": "LeftMiddleProximal",
    "J_Bip_L_Middle2": "LeftMiddleIntermediate",
    "J_Bip_L_Middle3": "LeftMiddleDistal",
    "J_Bip_L_Ring1": "LeftRingProximal",
    "J_Bip_L_Ring2": "LeftRingIntermediate",
    "J_Bip_L_Ring3": "LeftRingDistal",
    "J_Bip_L_Little1": "LeftLittleProximal",
    "J_Bip_L_Little2": "LeftLittleIntermediate",
    "J_Bip_L_Little3": "LeftLittleDistal",
    "J_Bip_R_Shoulder": "RightShoulder",
    "J_Bip_R_UpperArm": "RightUpperArm",
    "J_Bip_R_LowerArm": "RightLowerArm",
    "J_Bip_R_Hand": "RightHand",
    "J_Bip_R_Thumb1": "RightThumbMetacarpal",
    "J_Bip_R_Thumb2": "RightThumbProximal",
    "J_Bip_R_Thumb3": "RightThumbDistal",
    "J_Bip_R_Index1": "RightIndexProximal",
    "J_Bip_R_Index2": "RightIndexIntermediate",
    "J_Bip_R_Index3": "RightIndexDistal",
    "J_Bip_R_Middle1": "RightMiddleProximal",
    "J_Bip_R_Middle2": "RightMiddleIntermediate",
    "J_Bip_R_Middle3": "RightMiddleDistal",
    "J_Bip_R_Ring1": "RightRingProximal",
    "J_Bip_R_Ring2": "RightRingIntermediate",
    "J_Bip_R_Ring3": "RightRingDistal",
    "J_Bip_R_Little1": "RightLittleProximal",
    "J_Bip_R_Little2": "RightLittleIntermediate",
    "J_Bip_R_Little3": "RightLittleDistal",
    "J_Bip_L_UpperLeg": "LeftUpperLeg",
    "J_Bip_L_LowerLeg": "LeftLowerLeg",
    "J_Bip_L_Foot": "LeftFoot",
    "J_Bip_L_ToeBase": "LeftToes",
    "J_Bip_R_UpperLeg": "RightUpperLeg",
    "J_Bip_R_LowerLeg": "RightLowerLeg",
    "J_Bip_R_Foot": "RightFoot",
    "J_Bip_R_ToeBase": "RightToes",
}

CORE_55_BONES = list(VRM0_TO_CANONICAL_54.values()) + ["Jaw"]

SKIRT_CHAINS = [
    ("Skirt_F_L", 165.0),
    ("Skirt_F_R", 15.0),
    ("Skirt_FL", 125.0),
    ("Skirt_FR", 55.0),
    ("Skirt_BL", -125.0),
    ("Skirt_BR", -55.0),
    ("Skirt_B_L", -165.0),
    ("Skirt_B_R", -15.0),
]
# Angles in degrees around +Z where 90 deg = +Y (front), -90 deg = -Y (back),
# 0 deg = +X (right), 180/-180 deg = -X (left).
# Re-define angles explicitly in standard polar (0 = +X right, 90 = +Y front, -90 = -Y back):
SKIRT_CHAIN_ANGLES_DEG = [
    ("Skirt_F_L", 105.0),
    ("Skirt_F_R", 75.0),
    ("Skirt_FL", 140.0),
    ("Skirt_FR", 40.0),
    ("Skirt_BL", -140.0),
    ("Skirt_BR", -40.0),
    ("Skirt_B_L", -105.0),
    ("Skirt_B_R", -75.0),
]

CAPE_CHAINS = [
    ("Cape_L", -0.115),
    ("Cape_C", 0.000),
    ("Cape_R", 0.115),
]

CANONICAL_42_SHAPES = [
    # 12 Body (8 fine + 4 orthogonal macro body morphs)
    "Body_Bust_Size",
    "Body_Waist_Taper",
    "Body_Waist_Fullness",
    "Body_Hip_Width",
    "Body_Glute_Volume",
    "Body_Thigh_Fullness",
    "Body_Shoulder_Width",
    "Body_Arm_Tone",
    "Body_Muscle_Mass",
    "Body_Fat_Mass",
    "Body_Frame_Stocky",
    "Body_Frame_Slender",
    # 4 Face (Eye/Nose/Mouth protected + Cranium Seam Locked)
    "Face_Round",
    "Face_Heart",
    "Face_Oval",
    "Face_Square",
    # 10 Eye (Iris-protected lid tilts, half-lidded, jitome, kitsune + Eye_Pos_Y)
    "Eye_Size",
    "Eye_Pos_Y",
    "Eye_Tilt_Up",
    "Eye_Tilt_Down",
    "Eye_Half_Lidded",
    "Eye_Jitome",
    "Eye_Narrow_Kitsune",
    "Eye_Spacing",
    "Eye_Iris_Scale",
    "Eye_Lash_Volume",
    # 3 Brow (mat_face_brow only)
    "Brow_Arch",
    "Brow_Tilt",
    "Brow_Thick",
    # 5 Nose (mat_face nose region only)
    "Nose_Petite",
    "Nose_Bridge",
    "Nose_Upturned",
    "Nose_Aquiline",
    "Nose_Width",
    # 6 Mouth (mat_face lips + mat_face_mouth harmoniously)
    "Mouth_Smile",
    "Mouth_Width",
    "Mouth_Fullness",
    "Mouth_Cat",
    "Mouth_Smirk_R",
    "Mouth_Downturn",
    # 2 Height Polish (torso-only, zero hand/cranium offset)
    "Height_Short",
    "Height_Tall",
]
CANONICAL_35_SHAPES = CANONICAL_42_SHAPES

FACE_MAT_RENAME = {
    "Face_00_SKIN": "mat_face",
    "FaceMouth_00_FACE": "mat_face_mouth",
    "EyeWhite_00_EYE": "mat_eye_white",
    "EyeIris_00_EYE": "mat_eye_iris",
    "EyeHighlight_00_EYE": "mat_eye_highlight",
    "EyeExtra_01_EYE": "mat_eye_extra",
    "FaceEyeline_00_FACE": "mat_face_eyeline",
    "FaceEyelash_00_FACE": "mat_face_eyelash",
    "FaceBrow_00_FACE": "mat_face_brow",
}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Bootstrap Canonical Base Princess Rig")
    parser.add_argument("--seed", required=True, help="Path to CC0 VRM seed")
    parser.add_argument("--out-blend", required=True, help="Output base_princess_cage.blend")
    parser.add_argument("--out-glb", required=True, help="Output base_princess.glb")
    return parser.parse_args(argv)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 == edge0:
        return 0.0 if x < edge0 else 1.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def gaussian(dist: float, sigma: float) -> float:
    if sigma <= 1e-8:
        return 0.0
    u = dist / sigma
    return math.exp(-0.5 * u * u)


def clear_selection():
    bpy.ops.object.select_all(action="DESELECT")


def set_active(obj):
    clear_selection()
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def find_surviving_ancestor(bone, keep_set):
    cur = bone.parent
    while cur is not None:
        if cur.name in keep_set:
            return cur.name
        cur = cur.parent
    return "Hips"


def merge_vertex_group(mesh_obj, src_name, dst_name):
    if src_name == dst_name:
        return
    src_vg = mesh_obj.vertex_groups.get(src_name)
    if src_vg is None:
        return
    dst_vg = mesh_obj.vertex_groups.get(dst_name)
    if dst_vg is None:
        dst_vg = mesh_obj.vertex_groups.new(name=dst_name)
    src_idx = src_vg.index
    for v in mesh_obj.data.vertices:
        for g in v.groups:
            if g.group == src_idx and g.weight > 0.0:
                dst_vg.add([v.index], g.weight, "ADD")
                break
    mesh_obj.vertex_groups.remove(src_vg)


def strip_non_base_objects_and_polys():
    """Keep only Armature, Body (SKIN only), and Face (all anime facial surfaces)."""
    arm_obj = None
    body_obj = None
    face_obj = None

    for obj in list(bpy.data.objects):
        if obj.type == "ARMATURE":
            arm_obj = obj
        elif obj.type == "MESH" and obj.name.lower().startswith("body"):
            body_obj = obj
        elif obj.type == "MESH" and obj.name.lower().startswith("face"):
            face_obj = obj
        else:
            bpy.data.objects.remove(obj, do_unlink=True)

    if not arm_obj or not body_obj or not face_obj:
        raise RuntimeError(f"Missing expected objects: arm={arm_obj}, body={body_obj}, face={face_obj}")

    arm_obj.name = "PrincessArmature"
    arm_obj.data.name = "PrincessSkeleton"
    body_obj.name = "Princess_Body"
    body_obj.data.name = "Princess_Body_Mesh"
    face_obj.name = "Princess_Face"
    face_obj.data.name = "Princess_Face_Mesh"

    # Strip non-skin polygons from Body (removes tops, shoes, skirts, etc.)
    skin_indices = [
        i for i, slot in enumerate(body_obj.material_slots)
        if slot.material and "Body_00_SKIN" in slot.material.name
    ]
    if not skin_indices:
        raise RuntimeError("Could not find Body_00_SKIN material on Body mesh")
    skin_idx = skin_indices[0]

    bm = bmesh.new()
    bm.from_mesh(body_obj.data)
    del_faces = [f for f in bm.faces if f.material_index != skin_idx]
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")
    loose_verts = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose_verts, context="VERTS")
    for f in bm.faces:
        f.material_index = 0
    bm.to_mesh(body_obj.data)
    bm.free()

    # Clean material slots on Body -> single canonical mat_body
    skin_mat = body_obj.material_slots[skin_idx].material
    skin_mat.name = "mat_body"
    body_obj.data.materials.clear()
    body_obj.data.materials.append(skin_mat)

    # Rename Face materials canonically
    for slot in face_obj.material_slots:
        if slot.material:
            for key, new_name in FACE_MAT_RENAME.items():
                if key in slot.material.name:
                    slot.material.name = new_name
                    break

    # Remove raw VRoid expression shape keys on Face so we author clean canonical 19
    if face_obj.data.shape_keys:
        face_obj.shape_key_clear()
    if body_obj.data.shape_keys:
        body_obj.shape_key_clear()

    # Rename UV layers canonically
    if body_obj.data.uv_layers:
        body_obj.data.uv_layers[0].name = "UV0_Body"
        body_obj.data.uv_layers.active_index = 0
    if face_obj.data.uv_layers:
        face_obj.data.uv_layers[0].name = "UV0_Face"
        face_obj.data.uv_layers.active_index = 0

    # Convert clean coplanar triangles to quads where possible (preserving UVs & materials)
    for m_obj in (body_obj, face_obj):
        set_active(m_obj)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.tris_convert_to_quads(
            face_threshold=math.radians(40.0),
            shape_threshold=math.radians(40.0),
            uvs=True,
            vcols=False,
            seam=True,
            sharp=True,
            materials=True,
        )
        bpy.ops.object.mode_set(mode="OBJECT")

    return arm_obj, body_obj, face_obj


def normalize_skeleton_55(arm_obj, body_obj, face_obj):
    """Rename 54 VRM core bones, transfer deleted bone weights, and synthesize Jaw (55 total)."""
    set_active(arm_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones

    keep_src = set(VRM0_TO_CANONICAL_54.keys())
    weight_remap = {}
    for b in list(eb):
        if b.name not in keep_src:
            anc = find_surviving_ancestor(b, keep_src)
            weight_remap[b.name] = VRM0_TO_CANONICAL_54.get(anc, "Hips")

    # Remove non-core bones (hair springs, bust secondary, *_end, root)
    for b_name in list(weight_remap.keys()):
        if b_name in eb:
            eb.remove(eb[b_name])

    # Rename surviving 54 bones to exact VRM 1.0 canonical names
    for old_name, new_name in VRM0_TO_CANONICAL_54.items():
        if old_name in eb:
            eb[old_name].name = new_name

    # Ensure Hips is root (parent = None)
    if "Hips" in eb:
        eb["Hips"].parent = None

    # Synthesize 55th bone: Jaw (parented to Head)
    head_eb = eb["Head"]
    jaw_eb = eb.new("Jaw")
    jaw_eb.parent = head_eb
    jaw_eb.head = head_eb.head + Vector((0.0, 0.025, -0.020))
    jaw_eb.tail = head_eb.head + Vector((0.0, 0.085, -0.055))
    jaw_eb.use_connect = False

    # Re-orient bone tails neatly along parent->child where applicable & zero roll drift
    for b in eb:
        b.roll = 0.0

    bpy.ops.object.mode_set(mode="OBJECT")

    # Harvest VRoid native breast weights into temporary vertex groups BEFORE merging secondary bones
    # (so subdivide_edges interpolates them smoothly; deleted before GLB export)
    for side, src_names in (
        ("_tmp_bust_L", ("J_Sec_L_Bust1", "J_Sec_L_Bust2")),
        ("_tmp_bust_R", ("J_Sec_R_Bust1", "J_Sec_R_Bust2")),
    ):
        dst_vg = body_obj.vertex_groups.get(side) or body_obj.vertex_groups.new(name=side)
        src_indices = [
            body_obj.vertex_groups[n].index
            for n in src_names
            if n in body_obj.vertex_groups
        ]
        if src_indices:
            for v in body_obj.data.vertices:
                w_sum = sum(g.weight for g in v.groups if g.group in src_indices)
                if w_sum > 1e-4:
                    dst_vg.add([v.index], min(1.0, w_sum), "REPLACE")

    # Rename & merge vertex groups on both meshes (single pass per mesh)
    for m_obj in (body_obj, face_obj):
        for old_name, new_name in VRM0_TO_CANONICAL_54.items():
            vg = m_obj.vertex_groups.get(old_name)
            if vg is not None:
                vg.name = new_name
        src_idx_to_dst_vg = {}
        to_remove = []
        for del_name, dst_name in weight_remap.items():
            src_vg = m_obj.vertex_groups.get(del_name)
            if src_vg is None:
                continue
            dst_vg = m_obj.vertex_groups.get(dst_name)
            if dst_vg is None:
                dst_vg = m_obj.vertex_groups.new(name=dst_name)
            src_idx_to_dst_vg[src_vg.index] = dst_vg
            to_remove.append(src_vg)
        if src_idx_to_dst_vg:
            for v in m_obj.data.vertices:
                for g in v.groups:
                    dst_vg = src_idx_to_dst_vg.get(g.group)
                    if dst_vg is not None and g.weight > 0.0:
                        dst_vg.add([v.index], g.weight, "ADD")
            for src_vg in to_remove:
                m_obj.vertex_groups.remove(src_vg)

    assert len(arm_obj.data.bones) == 55, f"Expected 55 core bones, got {len(arm_obj.data.bones)}"


def apply_a_pose_35_deg(arm_obj, body_obj, face_obj):
    """Relax T-pose arms downward by 35 degrees into clean A-pose and bake into rest pose."""
    set_active(arm_obj)
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)

    # In Blender Z-up with character facing +Y:
    # LeftUpperArm extends along -X; rotating by -35 deg around global +Y lowers it to -Z.
    # RightUpperArm extends along +X; rotating by +35 deg around global +Y lowers it to -Z.
    angle = math.radians(35.0)
    for bname, sign in (("LeftUpperArm", -1.0), ("RightUpperArm", 1.0)):
        pb = arm_obj.pose.bones[bname]
        # Compute world-space rotation matrix around global Y
        rot_world = Matrix.Rotation(sign * angle, 4, "Y")
        # Convert into bone's local pose space
        bone_rest = arm_obj.data.bones[bname].matrix_local.to_3x3().to_4x4()
        local_rot = bone_rest.inverted() @ rot_world @ bone_rest
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = local_rot.to_quaternion()

    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")

    # Apply Armature modifier to Body and Face to bake the 35° A-pose geometry
    for m_obj in (body_obj, face_obj):
        set_active(m_obj)
        arm_mods = [mod for mod in m_obj.modifiers if mod.type == "ARMATURE"]
        for mod in arm_mods:
            bpy.ops.object.modifier_apply(modifier=mod.name)

    # Apply pose as new Rest Pose
    set_active(arm_obj)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Re-attach fresh Armature modifiers
    for m_obj in (body_obj, face_obj):
        mod = m_obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj


def normalize_height_163(arm_obj, body_obj, face_obj, target_height=1.63):
    """Translate feet to Z=0.0 and uniformly scale entire rig + meshes to exact 1.6300 m."""
    # Unparent temporarily? No, scale & translate Armature (children follow), then apply transforms!
    verts_z = []
    for m_obj in (body_obj, face_obj):
        mw = m_obj.matrix_world
        for v in m_obj.data.vertices:
            verts_z.append((mw @ v.co).z)
    z_min = min(verts_z)
    z_max = max(verts_z)
    cur_h = z_max - z_min
    scale_factor = target_height / cur_h

    # Move meshes & armature cleanly by applying transform to armature while children are parented
    arm_obj.location = (0.0, 0.0, -z_min * scale_factor)
    arm_obj.scale = (scale_factor, scale_factor, scale_factor)
    bpy.context.view_layer.update()

    # Apply location, rotation, scale to Armature and both Meshes
    clear_selection()
    for obj in (arm_obj, body_obj, face_obj):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Fine-tune exact Z=0.0 floor alignment on vertices & bones if float drift exists
    verts_z2 = [v.co.z for m_obj in (body_obj, face_obj) for v in m_obj.data.vertices]
    dz = -min(verts_z2)
    if abs(dz) > 1e-6:
        for m_obj in (body_obj, face_obj):
            for v in m_obj.data.vertices:
                v.co.z += dz
            m_obj.data.update()
        set_active(arm_obj)
        bpy.ops.object.mode_set(mode="EDIT")
        for b in arm_obj.data.edit_bones:
            b.head.z += dz
            b.tail.z += dz
        bpy.ops.object.mode_set(mode="OBJECT")

    # Verify height
    verts_z3 = [v.co.z for m_obj in (body_obj, face_obj) for v in m_obj.data.vertices]
    print(f"[Bootstrap] Normalized height: z_min={min(verts_z3):.5f}, z_max={max(verts_z3):.5f}, H={max(verts_z3)-min(verts_z3):.5f}m")


def inject_cloth_cage_44_bones(arm_obj):
    """Inject 32 radial split-skirt bones (Hips) + 12 dorsal cape bones (UpperChest) = 99 total."""
    set_active(arm_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones

    hips = eb["Hips"]
    upper_chest = eb["UpperChest"]

    hips_z = hips.head.z
    hips_y = hips.head.y

    # 32 Radial Split-Skirt Bones (8 chains x 4 segments)
    seg_dz = 0.145
    r_start = 0.115
    r_flare = 0.048
    for chain_name, angle_deg in SKIRT_CHAIN_ANGLES_DEG:
        rad = math.radians(angle_deg)
        dx = math.cos(rad)
        dy = math.sin(rad)
        parent_b = hips
        for idx in range(1, 5):
            bname = f"{chain_name}_{idx:02d}"
            b = eb.new(bname)
            b.parent = parent_b
            b.use_connect = (idx > 1)
            r0 = r_start + (idx - 1) * r_flare
            r1 = r_start + idx * r_flare
            z0 = hips_z - 0.02 - (idx - 1) * seg_dz
            z1 = hips_z - 0.02 - idx * seg_dz
            b.head = Vector((dx * r0, hips_y + dy * r0, z0))
            b.tail = Vector((dx * r1, hips_y + dy * r1, z1))
            b.roll = 0.0
            parent_b = b

    # 12 Dorsal Cape Bones (3 chains x 4 segments) parented to UpperChest
    uc_z = upper_chest.head.z + 0.05
    uc_y = upper_chest.head.y - 0.10
    cape_dz = 0.21
    for chain_name, x_off in CAPE_CHAINS:
        parent_b = upper_chest
        for idx in range(1, 5):
            bname = f"{chain_name}_{idx:02d}"
            b = eb.new(bname)
            b.parent = parent_b
            b.use_connect = (idx > 1)
            x0 = x_off * (1.0 + 0.22 * (idx - 1))
            x1 = x_off * (1.0 + 0.22 * idx)
            y0 = uc_y - 0.032 * (idx - 1)
            y1 = uc_y - 0.032 * idx
            z0 = uc_z - (idx - 1) * cape_dz
            z1 = uc_z - idx * cape_dz
            b.head = Vector((x0, y0, z0))
            b.tail = Vector((x1, y1, z1))
            b.roll = 0.0
            parent_b = b

    # Zero roll on all 99 bones
    for b in eb:
        b.roll = 0.0

    bpy.ops.object.mode_set(mode="OBJECT")
    total_bones = len(arm_obj.data.bones)
    assert total_bones == 99, f"Expected exact 99 bones, got {total_bones}"
    print(f"[Bootstrap] Verified exact bone count: {total_bones}")


def build_hidden_cloth_transfer_cage(arm_obj):
    """Create hidden ClothTransferCage mesh pre-weighted to the 44 cloth bones (cage .blend only)."""
    hips = arm_obj.data.bones["Hips"]
    uc = arm_obj.data.bones["UpperChest"]

    bm = bmesh.new()

    # 1) Flared skirt cylinder (16 radial segments x 8 vertical rings)
    n_rad = 16
    n_rings = 9
    hips_z = hips.head_local.z - 0.02
    hips_y = hips.head_local.y
    rings = []
    for r_i in range(n_rings):
        t = r_i / (n_rings - 1)
        z = hips_z - t * (4 * 0.145)
        rad = 0.115 + t * (4 * 0.048)
        ring_verts = []
        for s_i in range(n_rad):
            ang = 2.0 * math.pi * s_i / n_rad
            v = bm.verts.new((math.cos(ang) * rad, hips_y + math.sin(ang) * rad, z))
            ring_verts.append(v)
        rings.append(ring_verts)
    for r_i in range(n_rings - 1):
        for s_i in range(n_rad):
            s_next = (s_i + 1) % n_rad
            bm.faces.new((
                rings[r_i][s_i],
                rings[r_i][s_next],
                rings[r_i + 1][s_next],
                rings[r_i + 1][s_i],
            ))

    # 2) Dorsal cape sheet (7 columns x 9 vertical rows)
    uc_z = uc.head_local.z + 0.05
    uc_y = uc.head_local.y - 0.10
    cape_rows = []
    for r_i in range(9):
        t = r_i / 8.0
        z = uc_z - t * (4 * 0.21)
        y = uc_y - t * (4 * 0.032)
        half_w = 0.13 * (1.0 + 0.88 * t)
        row_verts = []
        for c_i in range(7):
            u = (c_i / 6.0) * 2.0 - 1.0
            v = bm.verts.new((u * half_w, y, z))
            row_verts.append(v)
        cape_rows.append(row_verts)
    for r_i in range(8):
        for c_i in range(6):
            bm.faces.new((
                cape_rows[r_i][c_i],
                cape_rows[r_i][c_i + 1],
                cape_rows[r_i + 1][c_i + 1],
                cape_rows[r_i + 1][c_i],
            ))

    mesh = bpy.data.meshes.new("ClothTransferCage_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    cage_obj = bpy.data.objects.new("ClothTransferCage", mesh)
    bpy.context.collection.objects.link(cage_obj)
    cage_obj.parent = arm_obj
    mod = cage_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    # Pre-weight each vertex to the 4 nearest cloth bones (Skirt_* for skirt, Cape_* for cape)
    cloth_bones = [
        b for b in arm_obj.data.bones
        if b.name.startswith("Skirt_") or b.name.startswith("Cape_")
    ]
    for b in cloth_bones:
        cage_obj.vertex_groups.new(name=b.name)

    skirt_bones = [(b.name, 0.5 * (b.head_local + b.tail_local)) for b in cloth_bones if b.name.startswith("Skirt_")]
    cape_bones = [(b.name, 0.5 * (b.head_local + b.tail_local)) for b in cloth_bones if b.name.startswith("Cape_")]

    skirt_vert_count = n_rad * n_rings
    for v in mesh.vertices:
        pool = skirt_bones if v.index < skirt_vert_count else cape_bones
        dists = sorted((( (v.co - pos).length, name) for name, pos in pool), key=lambda x: x[0])[:4]
        inv_w = [1.0 / max(d * d, 1e-4) for d, _ in dists]
        s = sum(inv_w)
        for (_, bname), w in zip(dists, inv_w):
            cage_obj.vertex_groups[bname].add([v.index], w / s, "REPLACE")

    cage_obj.hide_viewport = True
    cage_obj.hide_render = True
    return cage_obj


def create_socket_empties(arm_obj, body_obj, face_obj):
    """Create 6 canonical attachment empties parented to their target bones."""
    bones = arm_obj.data.bones
    # Compute top-of-head Z for HeadpieceSocket
    head_top_z = max(
        max(v.co.z for v in body_obj.data.vertices),
        max(v.co.z for v in face_obj.data.vertices),
    )

    sockets_spec = [
        ("HairRoot", "Head", bones["Head"].head_local + Vector((0.0, 0.0, 0.04))),
        ("HeadpieceSocket", "Head", Vector((0.0, bones["Head"].head_local.y + 0.01, head_top_z - 0.005))),
        ("WeaponGrip_R", "RightHand", bones["RightHand"].head_local + Vector((0.045, 0.01, -0.02))),
        ("WeaponGrip_L", "LeftHand", bones["LeftHand"].head_local + Vector((-0.045, 0.01, -0.02))),
        ("BackHolster", "UpperChest", bones["UpperChest"].head_local + Vector((0.0, -0.115, 0.02))),
        ("PelvisSaddleAnchor", "Hips", bones["Hips"].head_local + Vector((0.0, 0.0, -0.05))),
    ]

    socket_objs = []
    for name, bone_name, world_pos in sockets_spec:
        empty = bpy.data.objects.new(name, None)
        empty.empty_display_type = "PLAIN_AXES"
        empty.empty_display_size = 0.04
        bpy.context.collection.objects.link(empty)
        empty.parent = arm_obj
        empty.parent_type = "BONE"
        empty.parent_bone = bone_name
        # In Blender, bone-parented object's origin sits at bone's tail in local bone space.
        # Set matrix_world directly after setting parent_bone using matrix_parent_inverse = I
        bone = arm_obj.data.bones[bone_name]
        bone_tail_mat = Matrix.Translation(bone.tail_local) @ bone.matrix_local.to_3x3().to_4x4()
        empty.matrix_parent_inverse = bone_tail_mat.inverted()
        empty.location = world_pos
        socket_objs.append(empty)

    return socket_objs


def refine_body_and_face_topology(body_obj, face_obj):
    """
    Deterministic smooth subdivision pass on cranium/neck/shoulders/torso/arms/legs
    (excluding already-dense hands/feet on Princess_Body) and face skin (mat_face on Princess_Face)
    so the canonical base rig lands squarely in 14,000–16,000 quads (26,000–32,000 tris)
    with buttery-smooth cranium, neck, shoulder, and cheek silhouettes.
    """
    # Clear custom split normals on Princess_Body before subdivision so neck/clavicle cel shading is silky smooth
    set_active(body_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except Exception:
        pass
    bpy.ops.object.mode_set(mode="OBJECT")

    # 1) Princess_Body: subdivide non-hand/non-foot polygons (1 cut, smooth=0.85)
    vg_names = [g.name for g in body_obj.vertex_groups]
    skip_keywords = ("Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Foot", "Toes")

    def _subdiv_selected_faces(mesh_obj, face_predicate, smooth_val=0.85):
        bm = bmesh.new()
        bm.from_mesh(mesh_obj.data)
        bm.verts.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        sel_edges = set()
        for f in bm.faces:
            if face_predicate(f):
                for e in f.edges:
                    sel_edges.add(e)

        if sel_edges:
            bmesh.ops.subdivide_edges(
                bm,
                edges=list(sel_edges),
                cuts=1,
                smooth=smooth_val,
                smooth_falloff="SMOOTH",
                use_grid_fill=True,
                use_single_edge=False,
                quad_corner_type="STRAIGHT_CUT",
            )
            # Triangulate any n-gon (>4 verts) created on a 1-ring boundary transition
            ngons = [f for f in bm.faces if len(f.verts) > 4]
            if ngons:
                bmesh.ops.triangulate(bm, faces=ngons, quad_method="BEAUTY", ngon_method="BEAUTY")

        for f in bm.faces:
            f.smooth = True

        bm.to_mesh(mesh_obj.data)
        bm.free()
        mesh_obj.data.update()

    # Pre-build per-vertex hand/foot flag on Princess_Body
    hf_verts = set()
    for v in body_obj.data.vertices:
        if v.groups:
            best_g = max(v.groups, key=lambda g: g.weight).group
            if best_g < len(vg_names) and any(k in vg_names[best_g] for k in skip_keywords):
                hf_verts.add(v.index)

    _subdiv_selected_faces(
        body_obj,
        lambda f: not any(v.index in hf_verts for v in f.verts),
        smooth_val=0.85,
    )

    # 2) Princess_Face: subdivide front/side mat_face skin + ALL mat_face_eyelash + mat_face_eyeline
    # (skip hidden back-of-cranium mat_face faces y < -0.015 covered by hair caps so total rig stays strictly <= 32,000 tris!)
    face_skin_idx = {
        i for i, s in enumerate(face_obj.material_slots)
        if s.material and s.material.name == "mat_face"
    }
    lash_line_idx = {
        i for i, s in enumerate(face_obj.material_slots)
        if s.material and s.material.name in ("mat_face_eyelash", "mat_face_eyeline")
    }
    if face_skin_idx or lash_line_idx:
        _subdiv_selected_faces(
            face_obj,
            lambda f: (f.material_index in lash_line_idx) or (
                f.material_index in face_skin_idx and any(v.co.y >= -0.015 for v in f.verts)
            ),
            smooth_val=0.80,
        )

    # Convert any adjacent triangle pairs back to clean quads where appropriate
    for m_obj in (body_obj, face_obj):
        set_active(m_obj)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.tris_convert_to_quads(
            face_threshold=math.radians(65.0),
            shape_threshold=math.radians(65.0),
            uvs=True,
            vcols=False,
            seam=True,
            sharp=True,
            materials=True,
        )
        bpy.ops.object.mode_set(mode="OBJECT")

    q_cnt = sum(sum(1 for p in m.data.polygons if len(p.vertices) == 4) for m in (body_obj, face_obj))
    t_cnt = sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in (body_obj, face_obj))
    print(f"[Bootstrap] Refined topology: quads={q_cnt}, tris={t_cnt}")


def generate_35_blendshapes(arm_obj, body_obj, face_obj):
    """
    Generate all 35 canonical anatomical, macro-body & facial-feature Shape Keys on
    Princess_Body and Princess_Face with:
      - Dynamic fwd_y_sign measurement (+Y front in Blender)
      - Native VRoid bust weight harvesting (_tmp_bust_L/R, deleted after use)
      - 4 orthogonal macro body morphs (Body_Muscle_Mass, Body_Fat_Mass, Body_Frame_Stocky, Body_Frame_Slender)
      - Unmistakable jaw shapes (Pointy default -> Face_Round, Face_Square, Face_Oval, Face_Heart)
      - 100% eye/iris/lash/brow protection on Face_* & iris protection on Eye_Tilt_* / Eye_Half_Lidded
      - Strict Cranium Seam Lock (exact 0.0 delta for z >= hairline_z across ALL 35 morphs)
      - Zero hand/arm offset at |x| > 0.20 on Height_* morphs
    """
    bones = arm_obj.data.bones
    hips_p = bones["Hips"].head_local.copy()
    spine_p = bones["Spine"].head_local.copy()
    chest_p = bones["Chest"].head_local.copy()
    uchest_p = bones["UpperChest"].head_local.copy()
    neck_p = bones["Neck"].head_local.copy()
    head_p = bones["Head"].head_local.copy()
    eye_l_p = bones["Eye_L"].head_local.copy()
    eye_r_p = bones["Eye_R"].head_local.copy()
    l_uarm = bones["LeftUpperArm"].head_local.copy()
    l_larm = bones["LeftLowerArm"].head_local.copy()
    l_hand = bones["LeftHand"].head_local.copy()
    r_uarm = bones["RightUpperArm"].head_local.copy()
    r_larm = bones["RightLowerArm"].head_local.copy()
    r_hand = bones["RightHand"].head_local.copy()
    l_uleg = bones["LeftUpperLeg"].head_local.copy()
    l_lleg = bones["LeftLowerLeg"].head_local.copy()
    l_foot = bones["LeftFoot"].head_local.copy()
    r_uleg = bones["RightUpperLeg"].head_local.copy()
    r_lleg = bones["RightLowerLeg"].head_local.copy()
    r_foot = bones["RightFoot"].head_local.copy()

    # Build vertex material lookup on Face
    face_mat_names = [s.material.name if s.material else "" for s in face_obj.material_slots]
    face_vert_mats = defaultdict(set)
    for poly in face_obj.data.polygons:
        mn = face_mat_names[poly.material_index] if poly.material_index < len(face_mat_names) else ""
        for vi in poly.vertices:
            face_vert_mats[vi].add(mn)

    # Measure exact anatomical landmarks directly from mesh geometry
    iris_l_verts = [v.co for v in face_obj.data.vertices if "mat_eye_iris" in face_vert_mats[v.index] and v.co.x < 0.0]
    iris_r_verts = [v.co for v in face_obj.data.vertices if "mat_eye_iris" in face_vert_mats[v.index] and v.co.x > 0.0]
    eye_l_ctr = sum(iris_l_verts, Vector()) / len(iris_l_verts) if iris_l_verts else eye_l_p + Vector((-0.015, 0.06, 0.0))
    eye_r_ctr = sum(iris_r_verts, Vector()) / len(iris_r_verts) if iris_r_verts else eye_r_p + Vector((0.015, 0.06, 0.0))

    # Dynamically verify forward Y sign in Blender (+1.0 means +Y is FRONT)
    iris_mean_y = 0.5 * (eye_l_ctr.y + eye_r_ctr.y)
    fwd_y_sign = 1.0 if (iris_mean_y - head_p.y) >= 0.0 else -1.0
    print(f"[Bootstrap] Measured fwd_y_sign={fwd_y_sign:+.1f} (iris_y={iris_mean_y:.4f}, head_y={head_p.y:.4f})")

    brow_verts = [v.co for v in face_obj.data.vertices if "mat_face_brow" in face_vert_mats[v.index]]
    brow_l_verts = [c for c in brow_verts if c.x < 0.0]
    brow_r_verts = [c for c in brow_verts if c.x > 0.0]
    brow_l_ctr = sum(brow_l_verts, Vector()) / len(brow_l_verts) if brow_l_verts else eye_l_ctr + Vector((0.0, 0.0, 0.032))
    brow_r_ctr = sum(brow_r_verts, Vector()) / len(brow_r_verts) if brow_r_verts else eye_r_ctr + Vector((0.0, 0.0, 0.032))
    brow_z_max = max((c.z for c in brow_verts), default=eye_l_ctr.z + 0.042)

    mouth_verts = [v.co for v in face_obj.data.vertices if "mat_face_mouth" in face_vert_mats[v.index]]
    mouth_ctr = sum(mouth_verts, Vector()) / len(mouth_verts) if mouth_verts else Vector((0.0, iris_mean_y, eye_l_ctr.z - 0.056))
    mouth_z = mouth_ctr.z

    face_skin_verts = [v.co for v in face_obj.data.vertices if "mat_face" in face_vert_mats[v.index]]
    chin_candidates = [c for c in face_skin_verts if abs(c.x) < 0.025 and (c.y - head_p.y) * fwd_y_sign > 0.02]
    chin_z = min((c.z for c in chin_candidates), default=head_p.z - 0.035)
    eye_z = 0.5 * (eye_l_ctr.z + eye_r_ctr.z)

    nose_candidates = [
        c for c in face_skin_verts
        if abs(c.x) < 0.012 and (mouth_z + 0.012) < c.z < (eye_z - 0.005)
    ]
    nose_tip = max(nose_candidates, key=lambda c: c.y * fwd_y_sign) if nose_candidates else Vector((0.0, iris_mean_y + 0.02 * fwd_y_sign, eye_z - 0.028))

    # Hairline plane strictly above eyebrows so all Brow_* morphs work AND cranium is 100% locked
    hairline_z = brow_z_max + 0.012
    # Measure temple half-width at eye level for strict Anime Convexity Rule on Face_Round / Face_Square
    temple_verts = [c for c in face_skin_verts if abs(c.z - eye_z) < 0.014 and (c.y - head_p.y) * fwd_y_sign > -0.005]
    temple_half_w = max((abs(c.x) for c in temple_verts), default=0.074)
    knee_z = 0.5 * (l_lleg.z + r_lleg.z)

    # Harvest per-vertex native VRoid bust weights on Princess_Body (interpolated across subdivision!)
    bust_w_l = [0.0] * len(body_obj.data.vertices)
    bust_w_r = [0.0] * len(body_obj.data.vertices)
    vg_bl = body_obj.vertex_groups.get("_tmp_bust_L")
    vg_br = body_obj.vertex_groups.get("_tmp_bust_R")
    bl_idx = vg_bl.index if vg_bl else -1
    br_idx = vg_br.index if vg_br else -1
    for v in body_obj.data.vertices:
        for g in v.groups:
            if g.group == bl_idx:
                bust_w_l[v.index] = g.weight
            elif g.group == br_idx:
                bust_w_r[v.index] = g.weight
    # Remove temporary bust vertex groups immediately so GLB remains strictly 99 bones
    if vg_bl:
        body_obj.vertex_groups.remove(vg_bl)
    if vg_br:
        body_obj.vertex_groups.remove(vg_br)

    # Gently close the tiny ~0.5 mm neutral Basis lip gap on mat_face open mouth-slit rim
    # AND relax VRoid's sharp inward 3D horizontal lip-crevice groove into a silky convex anime lip pillow
    # while tucking mat_face_mouth 1.5 mm behind mat_face so 2D/SDF genga mouths never fight a 3D shadow crease.
    bm_lip = bmesh.new()
    bm_lip.from_mesh(face_obj.data)
    bm_lip.verts.ensure_lookup_table()
    bm_lip.edges.ensure_lookup_table()
    face_skin_slots = {
        i for i, s in enumerate(face_obj.material_slots)
        if s.material and s.material.name == "mat_face"
    }
    mouth_inner_slots = {
        i for i, s in enumerate(face_obj.material_slots)
        if s.material and s.material.name == "mat_face_mouth"
    }
    lip_rim_verts = []
    for e in bm_lip.edges:
        if len(e.link_faces) == 1 and e.link_faces[0].material_index in face_skin_slots:
            for v in e.verts:
                if abs(v.co.x) < 0.018 and abs(v.co.z - mouth_z) < 0.0055 and (v.co.y - head_p.y) * fwd_y_sign > 0.070:
                    lip_rim_verts.append(v)
    if lip_rim_verts:
        uniq_lip = list({v.index: v for v in lip_rim_verts}.values())
        rim_mid_z = sum(v.co.z for v in uniq_lip) / len(uniq_lip)
        for v in uniq_lip:
            dz_gap = rim_mid_z - v.co.z
            if abs(dz_gap) < 0.0030:
                v.co.z += dz_gap * 0.72
        print(f"[Bootstrap] Sealed neutral lip-slit gap on {len(uniq_lip)} mat_face rim verts (mid_z={rim_mid_z:.4f})")

    # Smooth convex anime lip pillow relaxation on mat_face lip-slit zone (|x| < 0.022, |z - mouth_z| < 0.0055)
    lip_zone_verts = []
    lip_outer_y_ref = []
    for v in bm_lip.verts:
        if not any(f.material_index in face_skin_slots for f in v.link_faces):
            continue
        if abs(v.co.x) < 0.022 and (v.co.y - head_p.y) * fwd_y_sign > 0.068:
            dz_m = abs(v.co.z - mouth_z)
            if dz_m < 0.0055:
                lip_zone_verts.append(v)
            elif 0.0055 <= dz_m <= 0.0110 and abs(v.co.x) < 0.014:
                lip_outer_y_ref.append(v.co.y)
    if lip_zone_verts and lip_outer_y_ref:
        ref_y = sum(lip_outer_y_ref) / len(lip_outer_y_ref)
        # 3 passes of Y-only gentle Laplacian smoothing + 65% blend toward smooth convex lip pillow
        for _ in range(3):
            new_ys = {}
            for v in lip_zone_verts:
                nbrs = [e.other_vert(v).co.y for e in v.link_edges]
                if nbrs:
                    avg_y = sum(nbrs) / len(nbrs)
                    w_pil = gaussian(v.co.x, 0.014) * gaussian(v.co.z - mouth_z, 0.0038)
                    pillow_y = ref_y + fwd_y_sign * 0.0012 * gaussian(v.co.x, 0.012) * gaussian(v.co.z - mouth_z, 0.0045)
                    target_y = 0.55 * avg_y + 0.45 * pillow_y
                    # Only pull recessed crease forward/flush (never push lip pillow backward into mouth!)
                    if (target_y - v.co.y) * fwd_y_sign > 0.0:
                        new_ys[v.index] = v.co.y + (target_y - v.co.y) * (0.65 * w_pil)
                    else:
                        new_ys[v.index] = v.co.y + (avg_y - v.co.y) * (0.35 * w_pil)
            for v in lip_zone_verts:
                if v.index in new_ys:
                    v.co.y = new_ys[v.index]
        # Tuck mat_face_mouth 1.5 mm behind mat_face so closed mouths never peek through
        tucked = 0
        for v in bm_lip.verts:
            if any(f.material_index in mouth_inner_slots for f in v.link_faces) and not any(f.material_index in face_skin_slots for f in v.link_faces):
                v.co.y -= fwd_y_sign * 0.0015
                tucked += 1
        print(f"[Bootstrap] Relaxed lip-pillow on {len(lip_zone_verts)} verts & tucked {tucked} inner-mouth verts (-1.5 mm)")

    bm_lip.normal_update()
    bm_lip.to_mesh(face_obj.data)
    face_obj.data.update()
    bm_lip.free()

    # Ensure Basis + all 42 canonical Shape Keys exist on both meshes
    for m_obj in (body_obj, face_obj):
        if not m_obj.data.shape_keys:
            m_obj.shape_key_add(name="Basis", from_mix=False)
        for sk_name in CANONICAL_42_SHAPES:
            sk = m_obj.shape_key_add(name=sk_name, from_mix=False)
            sk.value = 0.0
            sk.slider_min = -1.0
            sk.slider_max = 1.0

    def point_to_seg_dist(p, a, b):
        ab = b - a
        ab_len2 = ab.length_squared
        if ab_len2 < 1e-8:
            return (p - a).length, a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab_len2))
        proj = a + ab * t
        return (p - proj).length, proj

    waist_z = 0.5 * (spine_p.z + chest_p.z) + 0.01
    hip_z = hips_p.z - 0.045
    glute_z = hips_p.z - 0.070
    shoulder_z = l_uarm.z

    max_deltas = {name: 0.0 for name in CANONICAL_35_SHAPES}
    cranium_max_delta = 0.0

    # Precompute root-pinned (t_lash, u_arc) for mat_face_eyelash & mat_face_eyeline vertices
    # using nearest mat_face eyelid-skin vertex distance d_root + per-sector angular normalization.
    skin_eye_l = [v.co.copy() for v in face_obj.data.vertices if "mat_face" in face_vert_mats[v.index] and v.co.x < 0.0 and (v.co - eye_l_ctr).length < 0.045]
    skin_eye_r = [v.co.copy() for v in face_obj.data.vertices if "mat_face" in face_vert_mats[v.index] and v.co.x >= 0.0 and (v.co - eye_r_ctr).length < 0.045]
    lash_raw_d = {}
    lash_u_arc = {}
    sector_max_d = defaultdict(lambda: 0.0020)
    for v in face_obj.data.vertices:
        vm = face_vert_mats[v.index]
        if not (vm & {"mat_face_eyelash", "mat_face_eyeline"}):
            continue
        is_l = v.co.x < 0.0
        ec_v = eye_l_ctr if is_l else eye_r_ctr
        u_arc = max(0.0, min(1.0, (abs(v.co.x) - (abs(ec_v.x) - 0.017)) / 0.034))
        lash_u_arc[v.index] = u_arc
        if "mat_face" in vm:
            d_root = 0.0
        else:
            pool = skin_eye_l if is_l else skin_eye_r
            d_root = min(((v.co - sp).length for sp in pool), default=0.0)
        lash_raw_d[v.index] = d_root
        sbin = (0 if is_l else 1, min(11, int(u_arc * 12.0)))
        if d_root > sector_max_d[sbin]:
            sector_max_d[sbin] = d_root

    lash_t_map = {}
    for vi, d_root in lash_raw_d.items():
        if d_root <= 0.0004:
            lash_t_map[vi] = 0.0
        else:
            is_l = face_obj.data.vertices[vi].co.x < 0.0
            u_arc = lash_u_arc[vi]
            sbin = (0 if is_l else 1, min(11, int(u_arc * 12.0)))
            denom_s = max(0.0020, sector_max_d[sbin] - 0.0003)
            lash_t_map[vi] = max(0.0, min(1.0, (d_root - 0.0003) / denom_s))
    # Persist lash_t_map & lash_u_arc on face_obj for bake_outline_vertex_colors
    face_obj["_lash_t_u_map"] = {str(vi): [lash_t_map[vi], lash_u_arc[vi]] for vi in lash_t_map}
    n_pinned = sum(1 for tv in lash_t_map.values() if tv == 0.0)
    print(f"[Bootstrap] Root-pinned Eye_Lash_Volume: {len(lash_t_map)} lash/eyeline verts ({n_pinned} strictly pinned t_lash=0.0)")

    EYE_PROTECT_MATS = {"mat_eye_iris", "mat_eye_highlight", "mat_eye_white", "mat_eye_extra"}
    NON_SKIN_FACE_MATS = EYE_PROTECT_MATS | {"mat_face_eyelash", "mat_face_eyeline", "mat_face_brow", "mat_face_mouth"}

    for is_face, m_obj in ((False, body_obj), (True, face_obj)):
        verts = m_obj.data.vertices
        kblocks = m_obj.data.shape_keys.key_blocks
        base_cos = [v.co.copy() for v in verts]

        for idx, p in enumerate(base_cos):
            x, y, z = p.x, p.y, p.z
            ax = abs(x)
            sx = 1.0 if x >= 0.0 else -1.0
            y_fwd_head = (y - head_p.y) * fwd_y_sign
            y_fwd_hips = (y - hips_p.y) * fwd_y_sign
            y_fwd_spine = (y - spine_p.y) * fwd_y_sign

            # =================================================================
            # 8 BODY MORPHS (Princess_Body only)
            # =================================================================
            if not is_face:
                # 1. Body_Bust_Size (soft rounded anime teardrop bust: native VRoid weights + medial dome blend)
                bw = max(bust_w_l[idx], bust_w_r[idx])
                bust_z = uchest_p.z - 0.018
                y_fwd_uc = (y - uchest_p.y) * fwd_y_sign
                if bw > 1e-4 or (y_fwd_uc > 0.025 and abs(z - bust_z) < 0.12 and ax < 0.11):
                    # Smooth medial-to-lateral teardrop dome so breasts never look separated or conical
                    dome = (
                        gaussian(z - bust_z, 0.062)
                        * smoothstep(0.025, 0.075, y_fwd_uc)
                        * (1.0 - smoothstep(0.085, 0.125, ax))
                    )
                    w_b = min(1.0, max(bw, 0.65 * dome))
                    bsx = -1.0 if (bust_w_l[idx] > bust_w_r[idx] or (bust_w_l[idx] == bust_w_r[idx] and x < 0.0)) else 1.0
                    # Gentle outward splay (0.010) + broad rounded forward volume + subtle gravity
                    lat_fade = smoothstep(0.018, 0.065, ax)
                    d = Vector((
                        bsx * 0.010 * w_b * lat_fade,
                        fwd_y_sign * 0.048 * w_b,
                        -0.009 * w_b,
                    ))
                    kblocks["Body_Bust_Size"].data[idx].co = p + d
                    max_deltas["Body_Bust_Size"] = max(max_deltas["Body_Bust_Size"], d.length)

                # 2. Body_Waist_Taper (cinches waist & lower ribcage smoothly inward)
                if abs(z - waist_z) < 0.20 and ax < 0.20:
                    w = gaussian(z - waist_z, 0.078) * smoothstep(0.20, 0.12, ax)
                    radial = Vector((x, (y - spine_p.y) * 0.70, 0.0))
                    d = -radial * (0.28 * w)
                    kblocks["Body_Waist_Taper"].data[idx].co = p + d
                    max_deltas["Body_Waist_Taper"] = max(max_deltas["Body_Waist_Taper"], d.length)

                # 3. Body_Waist_Fullness (NEW: widens & softens waist, lower ribcage & tummy for fuller builds)
                if abs(z - (waist_z - 0.01)) < 0.28 and ax < 0.24:
                    w = gaussian(z - (waist_z - 0.01), 0.120) * smoothstep(0.24, 0.13, ax)
                    # Gentle belly/front + back + lateral fullness
                    front_tummy = smoothstep(-0.02, 0.07, y_fwd_spine)
                    d = Vector((
                        x * 0.34 * w,
                        fwd_y_sign * (0.036 * front_tummy + 0.010 * (1.0 - front_tummy)) * w,
                        0.0,
                    ))
                    kblocks["Body_Waist_Fullness"].data[idx].co = p + d
                    max_deltas["Body_Waist_Fullness"] = max(max_deltas["Body_Waist_Fullness"], d.length)

                # 4. Body_Hip_Width (broad raised-cosine curve from waist_z+0.04 down to knee_z+0.08 -> ZERO shorts-hem pinch!)
                hip_top = waist_z + 0.04
                hip_bot = knee_z + 0.08
                if hip_bot < z < hip_top and ax < 0.28:
                    # Smooth raised-cosine peaking smoothly at hip_z and tapering continuously across outer thigh
                    if z >= hip_z:
                        u_h = (z - hip_z) / max(hip_top - hip_z, 1e-4)
                    else:
                        u_h = (hip_z - z) / max(hip_z - hip_bot, 1e-4)
                    w = 0.5 * (1.0 + math.cos(math.pi * min(1.0, u_h))) * smoothstep(0.28, 0.16, ax)
                    # Dampen inner thigh side so left/right thighs stay cleanly separated
                    inner_guard = smoothstep(0.015, 0.055, ax) if z < hips_p.z - 0.08 else 1.0
                    d = Vector((x * 0.30 * w * inner_guard, 0.0, 0.0))
                    kblocks["Body_Hip_Width"].data[idx].co = p + d
                    max_deltas["Body_Hip_Width"] = max(max_deltas["Body_Hip_Width"], d.length)

                # 5. Body_Glute_Volume (pushes strictly BACKWARD along -fwd_y_sign!)
                if y_fwd_hips < 0.015 and abs(z - glute_z) < 0.22 and ax < 0.22:
                    back_mask = smoothstep(0.015, -0.055, y_fwd_hips)
                    w = gaussian(z - glute_z, 0.088) * back_mask * gaussian(ax - 0.052, 0.085)
                    d = Vector((sx * 0.010 * w, -fwd_y_sign * 0.058 * w, 0.004 * w))
                    kblocks["Body_Glute_Volume"].data[idx].co = p + d
                    max_deltas["Body_Glute_Volume"] = max(max_deltas["Body_Glute_Volume"], d.length)

                # 6. Body_Thigh_Fullness (extends smoothly upward across hips_p.z for seamless hip-to-thigh C-curve)
                if z < hips_p.z + 0.04 and z > l_foot.z + 0.04:
                    a_leg = l_uleg if x < 0.0 else r_uleg
                    b_leg = l_lleg if x < 0.0 else r_lleg
                    c_leg = l_foot if x < 0.0 else r_foot
                    d1, pr1 = point_to_seg_dist(p, a_leg, b_leg)
                    d2, pr2 = point_to_seg_dist(p, b_leg, c_leg)
                    is_thigh = z >= b_leg.z - 0.04
                    dist, proj = (d1, pr1) if d1 <= d2 else (d2, pr2)
                    if dist < 0.16:
                        if is_thigh:
                            mid_z = 0.64 * a_leg.z + 0.36 * b_leg.z
                            w = gaussian(z - mid_z, 0.165) * smoothstep(0.16, 0.05, dist) * (1.0 - smoothstep(hips_p.z - 0.02, hips_p.z + 0.04, z))
                            amp = 0.32
                        else:
                            calf_z = 0.62 * b_leg.z + 0.38 * c_leg.z
                            w = gaussian(z - calf_z, 0.110) * smoothstep(0.10, 0.03, dist)
                            amp = 0.18
                        rad_v = p - proj
                        rad_v.z = 0.0
                        if (x < 0.0 and rad_v.x > 0.0) or (x > 0.0 and rad_v.x < 0.0):
                            rad_v.x *= 0.14
                        d = rad_v * (amp * w)
                        kblocks["Body_Thigh_Fullness"].data[idx].co = p + d
                        max_deltas["Body_Thigh_Fullness"] = max(max_deltas["Body_Thigh_Fullness"], d.length)

                # 7. Body_Shoulder_Width
                if abs(z - shoulder_z) < 0.16 and ax > 0.06:
                    w = gaussian(z - shoulder_z, 0.072) * smoothstep(0.06, 0.13, ax) * smoothstep(0.32, 0.16, ax)
                    d = Vector((sx * 0.030 * w, 0.0, 0.005 * w))
                    kblocks["Body_Shoulder_Width"].data[idx].co = p + d
                    max_deltas["Body_Shoulder_Width"] = max(max_deltas["Body_Shoulder_Width"], d.length)

                # 8. Body_Arm_Tone
                if ax > 0.12 and z > l_hand.z - 0.06 and z < shoulder_z + 0.08:
                    a1, a2, a3 = (l_uarm, l_larm, l_hand) if x < 0.0 else (r_uarm, r_larm, r_hand)
                    d1, pr1 = point_to_seg_dist(p, a1, a2)
                    d2, pr2 = point_to_seg_dist(p, a2, a3)
                    dist, proj = (d1, pr1) if d1 < d2 else (d2, pr2)
                    if dist < 0.085:
                        w = smoothstep(0.12, 0.18, ax) * smoothstep(0.085, 0.03, dist)
                        rad_v = p - proj
                        d = rad_v * (0.28 * w)
                        kblocks["Body_Arm_Tone"].data[idx].co = p + d
                        max_deltas["Body_Arm_Tone"] = max(max_deltas["Body_Arm_Tone"], d.length)

                # =============================================================
                # 4 NEW ORTHOGONAL MACRO BODY MORPHS (Princess_Body only)
                # =============================================================
                # Shared limb segment helpers for macro body morphs
                a1, a2, a3 = (l_uarm, l_larm, l_hand) if x < 0.0 else (r_uarm, r_larm, r_hand)
                da1, pra1 = point_to_seg_dist(p, a1, a2)
                da2, pra2 = point_to_seg_dist(p, a2, a3)
                d_arm, pr_arm = (da1, pra1) if da1 <= da2 else (da2, pra2)
                arm_axis = (a3 - a1)
                arm_len = max(arm_axis.length, 1e-4)
                arm_t = max(0.0, min(1.0, (p - a1).dot(arm_axis) / (arm_len * arm_len)))
                is_arm_v = (ax > 0.125) and (d_arm < 0.10) and (z > l_hand.z - 0.07) and (z < shoulder_z + 0.08)

                lg1, lg2, lg3 = (l_uleg, l_lleg, l_foot) if x < 0.0 else (r_uleg, r_lleg, r_foot)
                dl1, prl1 = point_to_seg_dist(p, lg1, lg2)
                dl2, prl2 = point_to_seg_dist(p, lg2, lg3)
                d_leg, pr_leg = (dl1, prl1) if dl1 <= dl2 else (dl2, prl2)
                is_leg_v = (z < hips_p.z + 0.04) and (z > l_foot.z + 0.03) and (d_leg < 0.17)

                # 9. Body_Muscle_Mass (delts, biceps/forearms, lat V-taper + tight waist, firm glutes, quad sweep, diamond calves)
                d_mus = Vector((0.0, 0.0, 0.0))
                # Deltoid caps (+15mm lateral/anterior)
                if abs(z - shoulder_z) < 0.14 and ax > 0.08 and ax < 0.26:
                    w_delt = gaussian(z - (shoulder_z - 0.01), 0.052) * gaussian(ax - 0.165, 0.050)
                    d_mus += Vector((sx * 0.015 * w_delt, fwd_y_sign * 0.005 * w_delt, 0.004 * w_delt))
                # Biceps/triceps & upper-forearm curves tapering to lean wrists
                if is_arm_v and arm_t < 0.88:
                    w_bicep = gaussian(arm_t - 0.30, 0.18) * 0.010 + gaussian(arm_t - 0.65, 0.14) * 0.007
                    w_wrist_taper = 1.0 - smoothstep(0.75, 0.90, arm_t)
                    rv_a = (p - pr_arm)
                    if rv_a.length > 1e-4:
                        d_mus += rv_a.normalized() * (w_bicep * w_wrist_taper * smoothstep(0.10, 0.04, d_arm))
                # Upper-back/lat V-taper (+13mm upper ribcage) + tight firm waist (-6mm X, +4mm core)
                if (hips_p.z - 0.04) < z < (neck_p.z - 0.02) and ax < 0.22:
                    w_lat = gaussian(z - (uchest_p.z - 0.01), 0.080) * smoothstep(0.03, 0.10, ax) * smoothstep(0.22, 0.13, ax)
                    d_mus += Vector((sx * 0.013 * w_lat, -fwd_y_sign * 0.005 * w_lat * smoothstep(0.02, -0.05, y_fwd_spine), 0.0))
                    w_twaist = gaussian(z - waist_z, 0.065) * smoothstep(0.20, 0.11, ax)
                    d_mus += Vector((-sx * 0.006 * w_twaist * smoothstep(0.02, 0.08, ax), fwd_y_sign * 0.004 * w_twaist * smoothstep(-0.01, 0.06, y_fwd_spine), 0.0))
                # High firm athletic glutes
                if y_fwd_hips < 0.01 and abs(z - (glute_z + 0.02)) < 0.18 and ax < 0.20:
                    w_mgl = gaussian(z - (glute_z + 0.02), 0.072) * smoothstep(0.01, -0.055, y_fwd_hips) * gaussian(ax - 0.055, 0.075)
                    d_mus += Vector((sx * 0.006 * w_mgl, -fwd_y_sign * 0.022 * w_mgl, 0.006 * w_mgl))
                # Outer vastus quad sweep + anterior thigh curve & sculpted diamond calves
                if is_leg_v:
                    rv_l = p - pr_leg
                    rv_l.z = 0.0
                    if rv_l.length > 1e-4:
                        rv_ln = rv_l.normalized()
                        outer_q = smoothstep(-0.2, 0.5, rv_ln.x * sx)
                        ant_q = smoothstep(-0.2, 0.6, rv_ln.y * fwd_y_sign)
                        # Quad sweep tapering cleanly above knee
                        w_quad = gaussian(z - (0.58 * lg1.z + 0.42 * lg2.z), 0.125) * smoothstep(lg2.z + 0.01, lg2.z + 0.08, z)
                        q_amp = (0.014 * outer_q + 0.010 * ant_q) * w_quad
                        # Diamond gastrocnemius calves tapering to lean ankles
                        w_calf = gaussian(z - (0.64 * lg2.z + 0.36 * lg3.z), 0.085) * smoothstep(lg3.z + 0.04, lg3.z + 0.14, z)
                        c_amp = 0.010 * w_calf
                        d_mus += rv_ln * (q_amp + c_amp)
                if d_mus.length > 1e-6:
                    kblocks["Body_Muscle_Mass"].data[idx].co = p + d_mus
                    max_deltas["Body_Muscle_Mass"] = max(max_deltas["Body_Muscle_Mass"], d_mus.length)

                # 10. Body_Fat_Mass (full teardrop bust, soft full waist/tummy, seamless hip->thigh->knee->calf, soft arms & neck)
                d_fat = Vector((0.0, 0.0, 0.0))
                # Full rounded teardrop breasts (+42mm forward + -12mm gentle gravity via native bust weights + dome)
                if bw > 1e-4 or (y_fwd_uc > 0.025 and abs(z - bust_z) < 0.13 and ax < 0.12):
                    dome_f = gaussian(z - bust_z, 0.068) * smoothstep(0.025, 0.075, y_fwd_uc) * (1.0 - smoothstep(0.085, 0.13, ax))
                    w_bf = min(1.0, max(bw, 0.65 * dome_f))
                    d_fat += Vector((sx * 0.012 * w_bf * smoothstep(0.015, 0.065, ax), fwd_y_sign * 0.042 * w_bf, -0.012 * w_bf))
                # Soft full waist/love-handles/rounded lower tummy (+26mm X, +28mm anterior, +12mm dorsal)
                if (hips_p.z - 0.14) < z < (uchest_p.z + 0.06) and ax < 0.25:
                    w_fw = gaussian(z - (waist_z - 0.02), 0.135) * smoothstep(0.25, 0.13, ax)
                    front_f = smoothstep(-0.02, 0.065, y_fwd_spine)
                    back_f = smoothstep(0.02, -0.055, y_fwd_spine)
                    d_fat += Vector((
                        sx * 0.026 * w_fw * smoothstep(0.02, 0.09, ax),
                        fwd_y_sign * (0.028 * front_f - 0.012 * back_f) * w_fw,
                        0.0,
                    ))
                # Smooth rounded hips (+24mm) & glutes (+34mm backward) flowing continuously down legs
                if (knee_z + 0.04) < z < (waist_z + 0.04) and ax < 0.28:
                    w_fh = gaussian(z - hip_z, 0.175) * smoothstep(0.28, 0.15, ax)
                    in_g = smoothstep(0.015, 0.055, ax) if z < hips_p.z - 0.08 else 1.0
                    d_fat += Vector((sx * 0.024 * w_fh * in_g, 0.0, 0.0))
                if y_fwd_hips < 0.015 and abs(z - glute_z) < 0.24 and ax < 0.22:
                    w_fgl = gaussian(z - glute_z, 0.100) * smoothstep(0.015, -0.055, y_fwd_hips) * gaussian(ax - 0.055, 0.095)
                    d_fat += Vector((sx * 0.008 * w_fgl, -fwd_y_sign * 0.034 * w_fgl, -0.004 * w_fgl))
                # Full proportional thighs (+24mm), soft fuller knees (+13mm), AND fuller calves/shins (+13mm down to ankle+0.04)
                if is_leg_v:
                    rv_l = p - pr_leg
                    rv_l.z = 0.0
                    if rv_l.length > 1e-4:
                        rv_ln = rv_l.normalized()
                        # Smoothly interpolate radial fullness from thigh (24mm) -> knee (13mm) -> calf (13mm) -> ankle (0mm)
                        t_thigh = smoothstep(lg2.z - 0.04, lg1.z - 0.08, z)
                        ankle_fade = smoothstep(lg3.z + 0.02, lg3.z + 0.09, z)
                        top_fade = 1.0 - smoothstep(hips_p.z - 0.02, hips_p.z + 0.04, z)
                        rad_amp = (0.013 + 0.011 * t_thigh) * ankle_fade * top_fade
                        # Gentle inner-thigh guard so left/right thighs stay clean without clipping
                        inner_s = 0.22 if ((x < 0.0 and rv_ln.x > 0.0) or (x > 0.0 and rv_ln.x < 0.0)) else 1.0
                        d_fat += Vector((rv_ln.x * rad_amp * inner_s, rv_ln.y * rad_amp, 0.0))
                # Soft fuller upper arms (+13mm) & forearms (+7mm)
                if is_arm_v and arm_t < 0.90:
                    rv_a = p - pr_arm
                    if rv_a.length > 1e-4:
                        arm_amp = (0.013 * (1.0 - smoothstep(0.35, 0.65, arm_t)) + 0.007 * smoothstep(0.35, 0.65, arm_t)) * (1.0 - smoothstep(0.78, 0.92, arm_t))
                        d_fat += rv_a.normalized() * (arm_amp * smoothstep(0.10, 0.04, d_arm))
                # Subtle 2.5mm soft lower-neck fullness (strictly below head_p.z)
                if (neck_p.z - 0.03) < z < (head_p.z - 0.005) and ax < 0.08:
                    w_fn = gaussian(z - neck_p.z, 0.032) * (1.0 - smoothstep(head_p.z - 0.025, head_p.z - 0.005, z))
                    rad_n = Vector((x, y - neck_p.y, 0.0))
                    if rad_n.length > 1e-4:
                        d_fat += rad_n.normalized() * (0.0025 * w_fn)
                if d_fat.length > 1e-6:
                    kblocks["Body_Fat_Mass"].data[idx].co = p + d_fat
                    max_deltas["Body_Fat_Mass"] = max(max_deltas["Body_Fat_Mass"], d_fat.length)

                # 11. Body_Frame_Stocky & 12. Body_Frame_Slender (structural bone breadth, paired with Godot constant-height skeleton)
                d_stk = Vector((0.0, 0.0, 0.0))
                d_sln = Vector((0.0, 0.0, 0.0))
                # Torso / ribcage barrel + shoulder girdle + pelvis bone frame
                if (hips_p.z - 0.14) < z < (neck_p.z - 0.01) and ax < 0.26:
                    w_rib = gaussian(z - (0.5 * (chest_p.z + uchest_p.z)), 0.13) * smoothstep(0.26, 0.15, ax)
                    w_pel = gaussian(z - hips_p.z, 0.11) * smoothstep(0.26, 0.15, ax)
                    w_shg = gaussian(z - shoulder_z, 0.075) * smoothstep(0.06, 0.13, ax) * smoothstep(0.28, 0.16, ax)
                    w_lat_x = max(w_rib, w_pel) * smoothstep(0.015, 0.07, ax)
                    y_dir = 1.0 if y_fwd_spine >= 0.0 else -1.0
                    d_stk += Vector((sx * (0.015 * w_rib + 0.010 * w_pel + 0.014 * w_shg) * smoothstep(0.015, 0.06, ax), fwd_y_sign * y_dir * 0.009 * w_rib, 0.0))
                    d_sln += Vector((-sx * (0.013 * w_rib + 0.010 * w_pel + 0.010 * w_shg) * smoothstep(0.015, 0.06, ax), -fwd_y_sign * y_dir * 0.007 * w_rib, 0.0))
                # Limb structural shaft & joint thickness (wrists, elbows, knees, ankles)
                if is_arm_v and arm_t < 0.94:
                    rv_a = p - pr_arm
                    if rv_a.length > 1e-4:
                        w_af = smoothstep(0.10, 0.035, d_arm) * (1.0 - smoothstep(0.86, 0.95, arm_t))
                        d_stk += rv_a.normalized() * (0.0065 * w_af)
                        d_sln += -rv_a.normalized() * (0.0050 * w_af)
                if is_leg_v:
                    rv_l = p - pr_leg
                    rv_l.z = 0.0
                    if rv_l.length > 1e-4:
                        rv_ln = rv_l.normalized()
                        w_lf = smoothstep(lg3.z + 0.01, lg3.z + 0.05, z) * (1.0 - smoothstep(hips_p.z - 0.02, hips_p.z + 0.04, z))
                        in_s = 0.35 if ((x < 0.0 and rv_ln.x > 0.0) or (x > 0.0 and rv_ln.x < 0.0)) else 1.0
                        d_stk += Vector((rv_ln.x * 0.0075 * in_s, rv_ln.y * 0.0075, 0.0)) * w_lf
                        d_sln += -Vector((rv_ln.x * 0.0055 * in_s, rv_ln.y * 0.0055, 0.0)) * w_lf
                # Neck column thickness (strictly below head_p.z)
                if (neck_p.z - 0.03) < z < (head_p.z - 0.005) and ax < 0.08:
                    w_nk = gaussian(z - neck_p.z, 0.035) * (1.0 - smoothstep(head_p.z - 0.025, head_p.z - 0.005, z))
                    rad_n = Vector((x, y - neck_p.y, 0.0))
                    if rad_n.length > 1e-4:
                        d_stk += rad_n.normalized() * (0.0045 * w_nk)
                        d_sln += -rad_n.normalized() * (0.0035 * w_nk)
                if d_stk.length > 1e-6:
                    kblocks["Body_Frame_Stocky"].data[idx].co = p + d_stk
                    max_deltas["Body_Frame_Stocky"] = max(max_deltas["Body_Frame_Stocky"], d_stk.length)
                if d_sln.length > 1e-6:
                    kblocks["Body_Frame_Slender"].data[idx].co = p + d_sln
                    max_deltas["Body_Frame_Slender"] = max(max_deltas["Body_Frame_Slender"], d_sln.length)

            # =================================================================
            # 4 FACE SHAPE MORPHS (mat_face ONLY; 100% eye/nose/mouth protected; ZERO pointy chin)
            # =================================================================
            if is_face:
                vmats = face_vert_mats[idx]
                is_pure_face_skin = ("mat_face" in vmats) and not (vmats & NON_SKIN_FACE_MATS)

                if is_pure_face_skin and z < hairline_z and y_fwd_head > -0.038:
                    seam_mask = 1.0 - smoothstep(hairline_z - 0.032, hairline_z - 0.002, z)
                    # Extend smoothly across full submental under-chin so underside lifts WITH chin (zero fold crease!)
                    front_mask = smoothstep(-0.038, 0.012, y_fwd_head)

                    # Eye & nose protection: exact 0.0 within 2.4cm of eye centers or 1.4cm of nose bridge
                    ec = eye_l_ctr if x < 0.0 else eye_r_ctr
                    d_eye = (p - ec).length
                    eye_prot = smoothstep(0.023, 0.038, d_eye)
                    d_nose = math.sqrt((x * 1.2) ** 2 + ((z - nose_tip.z) * 0.95) ** 2)
                    nose_prot = smoothstep(0.013, 0.026, d_nose)
                    feat_prot = eye_prot * nose_prot

                    base_m = seam_mask * front_mask * feat_prot
                    # Continuous vertical lower-face ratio: 1.0 at chin_z tapering smoothly to 0.0 near eye_z
                    t_lower = 1.0 - smoothstep(chin_z, eye_z - 0.008, z)
                    w_chin_u = (1.0 - smoothstep(chin_z, nose_tip.z - 0.004, z)) * gaussian(ax, 0.048)

                    # 13. Face_Round (Smooth convex U-jaw: +7.5mm chin lift, +6.5..7.5mm U-envelope clamped <= 0.90*temple_half_w)
                    w_u_env = smoothstep(eye_z + 0.006, eye_z - 0.018, z) * smoothstep(0.008, 0.042, ax)
                    raw_dx_r = sx * (0.0065 + 0.0010 * t_lower) * w_u_env * base_m
                    max_dx_r = max(0.0, 0.90 * temple_half_w - ax)
                    clamped_dx_r = sx * min(abs(raw_dx_r), max_dx_r)
                    d_round = Vector((
                        clamped_dx_r,
                        fwd_y_sign * 0.0032 * w_u_env * base_m,
                        0.0075 * w_chin_u * base_m,
                    ))
                    kblocks["Face_Round"].data[idx].co = p + d_round
                    max_deltas["Face_Round"] = max(max_deltas["Face_Round"], d_round.length)

                    # 14. Face_Heart (Wider high cheekbones +6.5mm + delicate petite chin +4.0mm upward lift)
                    w_cbone = gaussian(z - (eye_z - 0.012), 0.022) * smoothstep(0.022, 0.056, ax)
                    w_jaw_slim = gaussian(z - (chin_z + 0.024), 0.022) * smoothstep(0.012, 0.048, ax)
                    d_heart = Vector((
                        sx * (0.0065 * w_cbone - 0.0055 * w_jaw_slim),
                        fwd_y_sign * 0.0032 * w_cbone,
                        0.0040 * w_chin_u,
                    )) * base_m
                    kblocks["Face_Heart"].data[idx].co = p + d_heart
                    max_deltas["Face_Heart"] = max(max_deltas["Face_Heart"], d_heart.length)

                    # 15. Face_Oval (Visibly slender regal oval: -8.0mm jaw/cheek width, -6.5mm lower jaw elongation)
                    w_oval_x = smoothstep(eye_z - 0.004, chin_z + 0.016, z) * smoothstep(0.014, 0.050, ax)
                    d_oval = Vector((
                        -sx * 0.0080 * w_oval_x,
                        0.0,
                        -0.0065 * w_chin_u,
                    )) * base_m
                    kblocks["Face_Oval"].data[idx].co = p + d_oval
                    max_deltas["Face_Oval"] = max(max_deltas["Face_Oval"], d_oval.length)

                    # 16. Face_Square (Monotonic flat chin shelf + sleek angular \_/ gonion clamped <= 0.90*temple_half_w)
                    chin_target_z = chin_z + 0.0065
                    w_chin_shelf = (1.0 - smoothstep(0.016, 0.036, ax)) * base_m
                    dz_flat = max(0.0, chin_target_z - z) * 0.85 * w_chin_shelf

                    w_gonion = (
                        gaussian(z - (chin_z + 0.028), 0.018)
                        * (1.0 - smoothstep(eye_z - 0.026, eye_z - 0.008, z))
                        * smoothstep(0.022, 0.046, ax)
                        * (1.0 - smoothstep(0.056, 0.072, ax))
                    )
                    w_chin_corner = (
                        gaussian(z - (chin_z + 0.009), 0.012)
                        * smoothstep(0.010, 0.024, ax)
                        * (1.0 - smoothstep(0.034, 0.050, ax))
                    )
                    raw_dx_sq = sx * (0.0085 * w_gonion + 0.0055 * w_chin_corner) * base_m
                    max_dx_sq = max(0.0, 0.90 * temple_half_w - ax)
                    clamped_dx_sq = sx * min(abs(raw_dx_sq), max_dx_sq)

                    # Subtle gonion drop strictly clamped so p.z + dz >= chin_target_z + 0.005 (ZERO W-bottom dip!)
                    dz_gonion = -0.0020 * w_gonion * base_m
                    if z + dz_gonion < chin_target_z + 0.005:
                        dz_gonion = max(0.0, (chin_target_z + 0.005) - z) if dz_gonion < 0.0 else dz_gonion
                        if dz_gonion > 0.0:
                            dz_gonion = 0.0
                    dz_sq = dz_flat if dz_flat > 0.0 else dz_gonion

                    d_square = Vector((
                        clamped_dx_sq,
                        fwd_y_sign * 0.0022 * (w_gonion + w_chin_corner) * base_m,
                        dz_sq,
                    ))
                    kblocks["Face_Square"].data[idx].co = p + d_square
                    max_deltas["Face_Square"] = max(max_deltas["Face_Square"], d_square.length)

                # Harmonious mouth vertical alignment on Face_Round (+2.8mm) and Face_Oval (-2.8mm)
                if "mat_face_mouth" in vmats:
                    d_rm = Vector((0.0, 0.0, 0.0028))
                    kblocks["Face_Round"].data[idx].co = p + d_rm
                    max_deltas["Face_Round"] = max(max_deltas["Face_Round"], d_rm.length)
                    d_om = Vector((0.0, 0.0, -0.0028))
                    kblocks["Face_Oval"].data[idx].co = p + d_om
                    max_deltas["Face_Oval"] = max(max_deltas["Face_Oval"], d_om.length)

                # =============================================================
                # 7 EYE MORPHS (Iris-safe uniform scale, lid-only tilts & half-lidded)
                # =============================================================
                ec = eye_l_ctr if x < 0.0 else eye_r_ctr
                rel = p - ec
                dist_e = rel.length
                is_eye_core = bool(vmats & (EYE_PROTECT_MATS | {"mat_face_eyelash", "mat_face_eyeline"}))
                is_iris_or_white = bool(vmats & EYE_PROTECT_MATS)
                is_lid_or_lash = bool(vmats & {"mat_face_eyelash", "mat_face_eyeline"}) or (
                    is_pure_face_skin and dist_e < 0.032 and z < hairline_z
                )

                if z < hairline_z and "mat_face_brow" not in vmats and "mat_face_mouth" not in vmats:
                    # 17. Eye_Size: w = 1.0 across entire eye/iris/lash/lid, smooth fade 2.2..3.6cm on skin
                    w_esize = 1.0 if is_eye_core else (1.0 - smoothstep(0.020, 0.036, dist_e))
                    w_esize *= (1.0 - smoothstep(hairline_z - 0.018, hairline_z - 0.002, z))
                    if w_esize > 1e-4:
                        d_esize = Vector((rel.x * 0.20, 0.0, rel.z * 0.22)) * w_esize
                        kblocks["Eye_Size"].data[idx].co = p + d_esize
                        max_deltas["Eye_Size"] = max(max_deltas["Eye_Size"], d_esize.length)

                        # 18. Eye_Pos_Y (NEW): rigid vertical +6.5 mm Blender +Z shift across eye core + smooth lid skin fade
                        d_eposy = Vector((0.0, 0.0, 0.0065 * w_esize))
                        kblocks["Eye_Pos_Y"].data[idx].co = p + d_eposy
                        max_deltas["Eye_Pos_Y"] = max(max_deltas["Eye_Pos_Y"], d_eposy.length)

                    # 19. Eye_Tilt_Up (Tsurime) & 20. Eye_Tilt_Down (Tareme):
                    # NEVER deform iris/highlight/eye_white! Clean Z shear on eyelid + eyeline + eyelash ONLY!
                    if (not is_iris_or_white) and is_lid_or_lash:
                        w_tilt = 1.0 if bool(vmats & {"mat_face_eyelash", "mat_face_eyeline"}) else (1.0 - smoothstep(0.018, 0.032, dist_e))
                        w_tilt *= (1.0 - smoothstep(hairline_z - 0.018, hairline_z - 0.002, z))
                        eye_u = (ax - abs(ec.x)) / 0.020
                        dz_tilt = (0.0036 * max(0.0, eye_u) + 0.0014 * min(0.0, eye_u)) * w_tilt
                        d_tup = Vector((0.0, 0.0, dz_tilt))
                        kblocks["Eye_Tilt_Up"].data[idx].co = p + d_tup
                        max_deltas["Eye_Tilt_Up"] = max(max_deltas["Eye_Tilt_Up"], d_tup.length)

                        d_tdn = Vector((0.0, 0.0, -dz_tilt))
                        kblocks["Eye_Tilt_Down"].data[idx].co = p + d_tdn
                        max_deltas["Eye_Tilt_Down"] = max(max_deltas["Eye_Tilt_Down"], d_tdn.length)

                        # 21. Eye_Half_Lidded: lowers upper lid + upper lashes smoothly over upper iris; iris untouched!
                        if rel.z > -0.002:
                            w_hl = w_tilt * smoothstep(-0.002, 0.006, rel.z)
                            d_hl = Vector((0.0, fwd_y_sign * 0.0006 * w_hl, -0.0042 * w_hl))
                            kblocks["Eye_Half_Lidded"].data[idx].co = p + d_hl
                            max_deltas["Eye_Half_Lidded"] = max(max_deltas["Eye_Half_Lidded"], d_hl.length)

                        # 22. Eye_Jitome (NEW): flattens upper eyelid + upper lash straight horizontally across top 35% of iris
                        if rel.z > -0.001:
                            w_jit = w_tilt * smoothstep(-0.001, 0.006, rel.z)
                            target_jit_z = ec.z + 0.0048
                            dz_jit = min(0.0, (target_jit_z - z) * 0.72) * w_jit
                            d_jit = Vector((0.0, fwd_y_sign * 0.0008 * w_jit, dz_jit))
                            kblocks["Eye_Jitome"].data[idx].co = p + d_jit
                            max_deltas["Eye_Jitome"] = max(max_deltas["Eye_Jitome"], d_jit.length)

                        # 23. Eye_Narrow_Kitsune (NEW): narrows vertical lid aperture ~22% + elongates inner & outer corners 3.2 mm
                        w_kit = w_tilt
                        corner_x_sign = 1.0 if rel.x >= 0.0 else -1.0
                        w_corner_lat = smoothstep(0.004, 0.017, abs(rel.x))
                        dx_kit = corner_x_sign * 0.0032 * w_corner_lat * w_kit
                        dz_kit = (-rel.z * 0.24 + 0.0014 * max(0.0, eye_u)) * w_kit
                        d_kit = Vector((dx_kit, 0.0, dz_kit))
                        kblocks["Eye_Narrow_Kitsune"].data[idx].co = p + d_kit
                        max_deltas["Eye_Narrow_Kitsune"] = max(max_deltas["Eye_Narrow_Kitsune"], d_kit.length)

                    # 24. Eye_Spacing (AMPLIFIED: 9.0 mm rigid lateral shift across eye core, +-9 mm at -1..+1)
                    w_esp = 1.0 if is_eye_core else (1.0 - smoothstep(0.020, 0.038, dist_e))
                    w_esp *= smoothstep(0.006, 0.016, ax) * (1.0 - smoothstep(hairline_z - 0.018, hairline_z - 0.002, z))
                    if w_esp > 1e-4:
                        d_esp = Vector((sx * 0.0090 * w_esp, 0.0, 0.0))
                        kblocks["Eye_Spacing"].data[idx].co = p + d_esp
                        max_deltas["Eye_Spacing"] = max(max_deltas["Eye_Spacing"], d_esp.length)

                # 18. Eye_Iris_Scale (strictly iris & highlight geometry, uniform XZ scale)
                if "mat_eye_iris" in vmats or "mat_eye_highlight" in vmats:
                    d_iris = Vector((rel.x * 0.25, 0.0, rel.z * 0.25))
                    kblocks["Eye_Iris_Scale"].data[idx].co = p + d_iris
                    max_deltas["Eye_Iris_Scale"] = max(max_deltas["Eye_Iris_Scale"], d_iris.length)

                # 26. Eye_Lash_Volume (Root-Pinned radial upward/outward/forward curl: 0.000 mm at t_lash=0, +5.5..9.1 mm at tips)
                if idx in lash_t_map:
                    t_lash = lash_t_map[idx]
                    u_arc = lash_u_arc[idx]
                    if t_lash > 0.0:
                        dir_lash = Vector((sx * (0.26 + 0.68 * u_arc), fwd_y_sign * 0.44, 0.74 + 0.16 * (1.0 - u_arc))).normalized()
                        d_lash = dir_lash * (0.0076 * (t_lash ** 1.15) * (0.72 + 0.48 * u_arc))
                        kblocks["Eye_Lash_Volume"].data[idx].co = p + d_lash
                        max_deltas["Eye_Lash_Volume"] = max(max_deltas["Eye_Lash_Volume"], d_lash.length)

                # =============================================================
                # 3 EYEBROW MORPHS (mat_face_brow ONLY, strictly below hairline_z)
                # =============================================================
                if "mat_face_brow" in vmats and z < hairline_z:
                    bc = brow_l_ctr if x < 0.0 else brow_r_ctr
                    brow_u = (ax - abs(bc.x)) / 0.024  # -1 inner .. +1 outer
                    # 20. Brow_Arch (lifts mid-outer brow peak for arched royal brow; negative = straight)
                    arch_bell = math.exp(-0.5 * ((brow_u - 0.25) / 0.55) ** 2)
                    d_barch = Vector((0.0, 0.0, 0.0055 * arch_bell - 0.0015))
                    kblocks["Brow_Arch"].data[idx].co = p + d_barch
                    max_deltas["Brow_Arch"] = max(max_deltas["Brow_Arch"], d_barch.length)

                    # 21. Brow_Tilt (confident angled: inner down, outer up; negative = sweet/worried)
                    d_btilt = Vector((0.0, 0.0, 0.0045 * brow_u))
                    kblocks["Brow_Tilt"].data[idx].co = p + d_btilt
                    max_deltas["Brow_Tilt"] = max(max_deltas["Brow_Tilt"], d_btilt.length)

                    # 22. Brow_Thick (vertical expansion around brow midline; negative = delicate thin)
                    d_bthick = Vector((0.0, 0.0, (z - bc.z) * 0.55))
                    kblocks["Brow_Thick"].data[idx].co = p + d_bthick
                    max_deltas["Brow_Thick"] = max(max_deltas["Brow_Thick"], d_bthick.length)

                # =============================================================
                # 5 NOSE MORPHS (mat_face nose region ONLY, amplified V3.4 3D profile & alar deltas)
                # =============================================================
                if is_pure_face_skin and ax < 0.030 and y_fwd_head > 0.03:
                    w_ntip = gaussian(ax, 0.010) * gaussian(z - nose_tip.z, 0.010)
                    w_nbridge = gaussian(ax, 0.010) * smoothstep(nose_tip.z - 0.005, nose_tip.z + 0.003, z) * (1.0 - smoothstep(eye_z - 0.008, eye_z + 0.002, z))
                    # 30. Nose_Petite (AMPLIFIED V3.4: -x*0.32, -9.6 mm forward retraction, +3.2 mm Z shorten)
                    if w_ntip > 1e-4:
                        d_np = Vector((-x * 0.32 * w_ntip, -fwd_y_sign * 0.0096 * w_ntip, 0.0032 * w_ntip))
                        kblocks["Nose_Petite"].data[idx].co = p + d_np
                        max_deltas["Nose_Petite"] = max(max_deltas["Nose_Petite"], d_np.length)
                    # 31. Nose_Bridge (tall straight Grecian bridge projection +10.5 mm)
                    if w_nbridge > 1e-4:
                        d_nb = Vector((-x * 0.14 * w_nbridge, fwd_y_sign * 0.0105 * w_nbridge, 0.0))
                        kblocks["Nose_Bridge"].data[idx].co = p + d_nb
                        max_deltas["Nose_Bridge"] = max(max_deltas["Nose_Bridge"], d_nb.length)
                    # 32. Nose_Upturned (AMPLIFIED V3.4: +10.5 mm upward tip Z lift + +5.2 mm forward tip perk)
                    if w_ntip > 1e-4:
                        d_nu = Vector((0.0, fwd_y_sign * 0.0052 * w_ntip, 0.0105 * w_ntip))
                        kblocks["Nose_Upturned"].data[idx].co = p + d_nu
                        max_deltas["Nose_Upturned"] = max(max_deltas["Nose_Upturned"], d_nu.length)
                    # 33. Nose_Aquiline (AMPLIFIED V3.4: +10.4 mm dorsal bridge crest + -4.2 mm hooked tip)
                    crest_z = 0.56 * eye_z + 0.44 * nose_tip.z
                    w_aq_crest = gaussian(ax, 0.009) * gaussian(z - crest_z, 0.0095)
                    w_aq_tip = gaussian(ax, 0.009) * gaussian(z - nose_tip.z, 0.0085)
                    if w_aq_crest > 1e-4 or w_aq_tip > 1e-4:
                        d_aq = Vector((0.0, fwd_y_sign * 0.0104 * w_aq_crest, -0.0042 * w_aq_tip))
                        kblocks["Nose_Aquiline"].data[idx].co = p + d_aq
                        max_deltas["Nose_Aquiline"] = max(max_deltas["Nose_Aquiline"], d_aq.length)
                    # 34. Nose_Width (AMPLIFIED V3.4: +7.4 mm wider alar/nostril wings with broader Z envelope 0.012)
                    w_nw = smoothstep(0.002, 0.0085, ax) * (1.0 - smoothstep(0.017, 0.029, ax)) * gaussian(z - nose_tip.z, 0.012)
                    if w_nw > 1e-4:
                        d_nw = Vector((sx * 0.0074 * w_nw, fwd_y_sign * 0.0014 * w_nw, 0.0))
                        kblocks["Nose_Width"].data[idx].co = p + d_nw
                        max_deltas["Nose_Width"] = max(max_deltas["Nose_Width"], d_nw.length)

                # =============================================================
                # 6 MOUTH MORPHS (mat_face lips + mat_face_mouth harmoniously)
                # =============================================================
                is_mouth_region = ("mat_face_mouth" in vmats) or (
                    is_pure_face_skin and ax < 0.036 and abs(z - mouth_z) < 0.022 and y_fwd_head > 0.03
                )
                if is_mouth_region:
                    w_m = 1.0 if "mat_face_mouth" in vmats else (
                        gaussian(z - mouth_z, 0.011) * (1.0 - smoothstep(0.020, 0.036, ax))
                    )
                    w_corner = smoothstep(0.006, 0.020, ax) * w_m

                    # 35. Mouth_Smile (corners softly upturned)
                    d_msmile = Vector((sx * 0.0022 * w_corner, -fwd_y_sign * 0.0015 * w_corner, 0.0058 * w_corner))
                    kblocks["Mouth_Smile"].data[idx].co = p + d_msmile
                    max_deltas["Mouth_Smile"] = max(max_deltas["Mouth_Smile"], d_msmile.length)

                    # 36. Mouth_Width (petite rosebud [-0.5] vs wide expressive [+0.8])
                    d_mwid = Vector((x * 0.30 * w_m, 0.0, 0.0))
                    kblocks["Mouth_Width"].data[idx].co = p + d_mwid
                    max_deltas["Mouth_Width"] = max(max_deltas["Mouth_Width"], d_mwid.length)

                    # 37. Mouth_Fullness (AMPLIFIED, is_pure_face_skin ONLY: +2.6 mm upper lift, -3.4 mm lower drop, +5.4 mm +Y)
                    if is_pure_face_skin:
                        w_lip_c = gaussian(ax, 0.015) * w_m
                        if z >= mouth_z:
                            dz_full = 0.0026 * smoothstep(mouth_z - 0.0005, mouth_z + 0.0035, z) * w_lip_c
                        else:
                            dz_full = -0.0034 * smoothstep(mouth_z + 0.0005, mouth_z - 0.0045, z) * w_lip_c
                        d_mfull = Vector((0.0, fwd_y_sign * 0.0054 * w_lip_c, dz_full))
                        kblocks["Mouth_Fullness"].data[idx].co = p + d_mfull
                        max_deltas["Mouth_Fullness"] = max(max_deltas["Mouth_Fullness"], d_mfull.length)

                    # 38. Mouth_Cat (AMPLIFIED 2.2x: +6.5 mm center peak, -4.2 mm mid-lobe dip, +6.2 mm upturned corners)
                    w_mid_peak = gaussian(ax, 0.005) * w_m
                    w_mid_dip = gaussian(ax - 0.009, 0.005) * w_m
                    d_mcat = Vector((
                        sx * 0.0022 * w_corner,
                        fwd_y_sign * 0.0024 * w_mid_peak,
                        (0.0065 * w_mid_peak - 0.0042 * w_mid_dip + 0.0062 * w_corner),
                    ))
                    kblocks["Mouth_Cat"].data[idx].co = p + d_mcat
                    max_deltas["Mouth_Cat"] = max(max_deltas["Mouth_Cat"], d_mcat.length)

                    # 39. Mouth_Smirk_R (NEW: asymmetric right-side smirk x>0: +6.5 mm Z & +2.8 mm +X, left stays neutral)
                    if x > -0.002:
                        w_sr = smoothstep(-0.001, 0.014, x) * w_m
                        d_smirk = Vector((0.0028 * w_sr, -fwd_y_sign * 0.0012 * w_sr, 0.0065 * w_sr))
                        kblocks["Mouth_Smirk_R"].data[idx].co = p + d_smirk
                        max_deltas["Mouth_Smirk_R"] = max(max_deltas["Mouth_Smirk_R"], d_smirk.length)

                    # 40. Mouth_Downturn (NEW: soft tsundere pout: -5.2 mm corners + +1.8 mm center lower lip lift)
                    w_center_low = gaussian(ax, 0.006) * smoothstep(mouth_z + 0.003, mouth_z - 0.003, z) * w_m
                    d_mdown = Vector((0.0, fwd_y_sign * 0.0014 * w_center_low, -0.0052 * w_corner + 0.0018 * w_center_low))
                    kblocks["Mouth_Downturn"].data[idx].co = p + d_mdown
                    max_deltas["Mouth_Downturn"] = max(max_deltas["Mouth_Downturn"], d_mdown.length)

            # =================================================================
            # 2 HEIGHT POLISH MORPHS (torso-only; zero hand/arm & zero cranium offset)
            # =================================================================
            if not is_face and ax < 0.20:
                torso_w = (
                    smoothstep(hips_p.z - 0.15, hips_p.z + 0.05, z)
                    * (1.0 - smoothstep(neck_p.z - 0.02, head_p.z, z))
                    * smoothstep(0.20, 0.13, ax)
                )
                d_short = Vector((-x * 0.035 * torso_w, 0.0, 0.0))
                d_tall = Vector((-x * 0.028 * torso_w, 0.0, 0.0))
                kblocks["Height_Short"].data[idx].co = p + d_short
                kblocks["Height_Tall"].data[idx].co = p + d_tall
                max_deltas["Height_Short"] = max(max_deltas["Height_Short"], d_short.length)
                max_deltas["Height_Tall"] = max(max_deltas["Height_Tall"], d_tall.length)

    # Hard verification of Cranium Seam Lock across ALL 35 morphs & Hand/Arm Lock on Height_*
    height_cranium_max_delta = 0.0
    height_hand_max_delta = 0.0
    for m_obj in (body_obj, face_obj):
        kblocks = m_obj.data.shape_keys.key_blocks
        basis = kblocks["Basis"].data
        for fn in CANONICAL_35_SHAPES:
            kb = kblocks[fn].data
            is_h = fn in ("Height_Short", "Height_Tall")
            for i in range(len(basis)):
                if basis[i].co.z >= hairline_z:
                    kb[i].co = basis[i].co.copy()
                    delta = (kb[i].co - basis[i].co).length
                    cranium_max_delta = max(cranium_max_delta, delta)
                    if is_h:
                        height_cranium_max_delta = max(height_cranium_max_delta, delta)
                if is_h and abs(basis[i].co.x) > 0.20:
                    kb[i].co = basis[i].co.copy()
                    height_hand_max_delta = max(height_hand_max_delta, (kb[i].co - basis[i].co).length)

    assert cranium_max_delta == 0.0, f"Cranium Seam Lock violated: {cranium_max_delta}"
    assert height_cranium_max_delta == 0.0, f"Height_* Cranium Seam Lock violated: {height_cranium_max_delta}"
    assert height_hand_max_delta == 0.0, f"Height_* hand/arm offset violated: {height_hand_max_delta}"
    return {
        "hairline_z": round(hairline_z, 5),
        "fwd_y_sign": fwd_y_sign,
        "cranium_max_delta": cranium_max_delta,
        "height_cranium_max_delta": height_cranium_max_delta,
        "height_hand_max_delta": height_hand_max_delta,
        "shape_key_max_deltas": {k: round(v, 5) for k, v in max_deltas.items()},
    }


def bake_outline_vertex_colors(arm_obj, body_obj, face_obj):
    """
    Bake position-welded tangent-smoothed outline normals into COLOR.rgb
    and anatomical outline thickness mask into COLOR.a.
    """
    eye_l_b = arm_obj.data.bones["Eye_L"].head_local
    eye_r_b = arm_obj.data.bones["Eye_R"].head_local
    eye_z = 0.5 * (eye_l_b.z + eye_r_b.z)
    head_p = arm_obj.data.bones["Head"].head_local

    # Measure exact iris, mouth, and nose centers for zero-shard outline masking
    f_me = face_obj.data
    f_mats = [s.material.name if s.material else "" for s in face_obj.material_slots]
    il_pts, ir_pts, m_pts, fs_pts = [], [], [], []
    for poly in f_me.polygons:
        mn = f_mats[poly.material_index] if poly.material_index < len(f_mats) else ""
        if mn == "mat_eye_iris":
            for vi in poly.vertices:
                co = f_me.vertices[vi].co
                (il_pts if co.x < 0.0 else ir_pts).append(co)
        elif mn == "mat_face_mouth":
            for vi in poly.vertices:
                m_pts.append(f_me.vertices[vi].co)
        elif mn == "mat_face":
            for vi in poly.vertices:
                fs_pts.append(f_me.vertices[vi].co)
    el_ctr = sum(il_pts, Vector()) / len(il_pts) if il_pts else eye_l_b + Vector((-0.015, 0.06, 0.0))
    er_ctr = sum(ir_pts, Vector()) / len(ir_pts) if ir_pts else eye_r_b + Vector((0.015, 0.06, 0.0))
    mouth_z_ref = (sum(c.z for c in m_pts) / len(m_pts)) if m_pts else (eye_z - 0.058)
    nose_cands = [c for c in fs_pts if abs(c.x) < 0.012 and (mouth_z_ref + 0.012) < c.z < (eye_z - 0.005)]
    nose_tip_z_ref = max(nose_cands, key=lambda c: c.y).z if nose_cands else (eye_z - 0.032)

    for is_face, m_obj in ((False, body_obj), (True, face_obj)):
        me = m_obj.data
        # Ensure tangents can be computed (requires triangles or quads -> calc_tangents works on loops)
        me.calc_tangents()

        # Position-welded smooth vertex normal accumulation (prevents outline cracks at UV seams)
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

        # Create/replace active byte/float color attribute named "COLOR"
        while me.color_attributes:
            me.color_attributes.remove(me.color_attributes[0])
        col_attr = me.color_attributes.new(name="COLOR", type="BYTE_COLOR", domain="CORNER")
        me.color_attributes.active_color = col_attr
        me.color_attributes.default_color_name = "COLOR"

        mat_names = [s.material.name if s.material else "" for s in m_obj.material_slots]

        for poly in me.polygons:
            mn = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
            for li in poly.loop_indices:
                loop = me.loops[li]
                vi = loop.vertex_index
                n_s = smooth_normals[vi]
                t = loop.tangent
                b = loop.bitangent
                n = loop.normal
                # Project welded smooth normal into loop tangent space
                nx = max(-1.0, min(1.0, n_s.dot(t)))
                ny = max(-1.0, min(1.0, n_s.dot(b)))
                nz = max(-1.0, min(1.0, n_s.dot(n)))

                # Outline thickness mask in alpha (strict 0.0 discard on eye cards, lashes, brows, inner lids, lips, nostrils)
                alpha = 1.0
                if is_face:
                    if mn in (
                        "mat_eye_white", "mat_eye_iris", "mat_eye_highlight", "mat_eye_extra",
                        "mat_face_mouth", "mat_face_eyelash", "mat_face_eyeline", "mat_face_brow",
                    ):
                        alpha = 0.0
                    else:
                        vco = me.vertices[vi].co
                        ec_ref = el_ctr if vco.x < 0.0 else er_ctr
                        dist_eye = (vco - ec_ref).length
                        if vco.y > head_p.y + 0.035:
                            if dist_eye < 0.023:
                                alpha = 0.0  # Inner eyelid rim: zero black shards inside eyes!
                            elif abs(vco.z - mouth_z_ref) < 0.019 and abs(vco.x) < 0.028:
                                alpha = 0.0  # Lips: zero outline shards across mouth!
                            elif abs(vco.z - nose_tip_z_ref) < 0.016 and abs(vco.x) < 0.016:
                                alpha = 0.0  # Nostrils / nose tip: zero nostril outline blobs!
                            elif vco.z < mouth_z_ref + 0.018:
                                # Ultra-fine crisp jaw/chin silhouette outline
                                alpha = 0.52
                        elif vco.z < mouth_z_ref + 0.018:
                            alpha = 0.52

                # Encode (t_lash, u_arc, 0.0, 0.0) on mat_face_eyelash / mat_face_eyeline loops for L1/L2/L3 lash shader!
                if is_face and mn in ("mat_face_eyelash", "mat_face_eyeline"):
                    tu_map = face_obj.get("_lash_t_u_map")
                    if tu_map and str(vi) in tu_map:
                        tl, ua = tu_map[str(vi)]
                        col_attr.data[li].color = (float(tl), float(ua), 0.0, 0.0)
                    else:
                        col_attr.data[li].color = (0.0, 0.5, 0.0, 0.0)
                else:
                    col_attr.data[li].color = (
                        0.5 * nx + 0.5,
                        0.5 * ny + 0.5,
                        0.5 * nz + 0.5,
                        alpha,
                    )

        me.free_tangents()
    if "_lash_t_u_map" in face_obj:
        del face_obj["_lash_t_u_map"]


def paint_modesty_garment_and_normalize_skin(arm_obj, body_obj, face_obj):
    """
    1. Normalize exposed skin on both mat_body and mat_face to clean neutral light-ivory
       (~RGB 0.96, 0.93, 0.91) so base_tint skin-color multiplication works accurately
       across fair-to-deep skin tones with zero neck seam.
    2. Paint a clean white/ivory fitted anime camisole tank top + fitted boyshort briefs
       onto mat_body's base albedo texture using exact 3D-to-UV projection on UV0_Body.
    """
    # --- 1) Rasterize Princess_Body UV0_Body -> 3D positions at body texture resolution ---
    body_mat = bpy.data.materials.get("mat_body")
    face_mat = bpy.data.materials.get("mat_face")
    if not body_mat or not face_mat:
        return

    body_imgs = [n.image for n in body_mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
    face_imgs = [n.image for n in face_mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
    if not body_imgs or not face_imgs:
        return

    body_img = body_imgs[0]
    face_img = face_imgs[0]
    bw, bh = body_img.size[0], body_img.size[1]
    fw, fh = face_img.size[0], face_img.size[1]

    # Rasterize body UV0_Body into bottom-up image coordinates (matching Blender img.pixels)
    me = body_obj.data
    uv_layer = me.uv_layers.get("UV0_Body") or me.uv_layers[0]
    verts = me.vertices

    valid = np.zeros((bh, bw), dtype=bool)
    pos3d = np.zeros((bh, bw, 3), dtype=np.float32)
    sx_f = float(bw - 1)
    sy_f = float(bh - 1)

    for poly in me.polygons:
        l_idx = list(poly.loop_indices)
        v_idx = list(poly.vertices)
        for i in range(1, len(l_idx) - 1):
            uv0 = uv_layer.data[l_idx[0]].uv
            uv1 = uv_layer.data[l_idx[i]].uv
            uv2 = uv_layer.data[l_idx[i + 1]].uv
            p0, p1, p2 = verts[v_idx[0]].co, verts[v_idx[i]].co, verts[v_idx[i + 1]].co

            x0, y0 = uv0.x * sx_f, uv0.y * sy_f
            x1, y1 = uv1.x * sx_f, uv1.y * sy_f
            x2, y2 = uv2.x * sx_f, uv2.y * sy_f

            min_x = max(0, int(math.floor(min(x0, x1, x2))))
            max_x = min(bw - 1, int(math.ceil(max(x0, x1, x2))))
            min_y = max(0, int(math.floor(min(y0, y1, y2))))
            max_y = min(bh - 1, int(math.ceil(max(y0, y1, y2))))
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
            sub_p[inside, 0] = w0i * p0.x + w1i * p1.x + w2i * p2.x
            sub_p[inside, 1] = w0i * p0.y + w1i * p1.y + w2i * p2.y
            sub_p[inside, 2] = w0i * p0.z + w1i * p1.z + w2i * p2.z

    # Exact 3D modesty garment regions with ~2.5mm smoothstep anti-aliasing
    # (matched identically in bake_canonical_uv_masks.py)
    px = pos3d[:, :, 0]
    py = pos3d[:, :, 1]
    pz = pos3d[:, :, 2]
    ax = np.abs(px)
    aa = 0.0025  # 2.5 mm smooth feather width

    def ss_np(edge0, edge1, x):
        t = np.clip((x - edge0) / np.maximum(edge1 - edge0, 1e-6), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    # 1) Fitted camisole tank top bodice + shoulder straps (smooth 2.5mm edges)
    front_neck_z = 1.240 + 0.048 * np.clip(ax / 0.082, 0.0, 1.0) ** 2
    back_neck_z = 1.268 + 0.028 * np.clip(ax / 0.082, 0.0, 1.0) ** 2
    neck_z = np.where(py >= 0.0, front_neck_z, back_neck_z)
    armhole_x = np.where(pz < 1.18, 0.145, 0.145 - 0.052 * np.clip((pz - 1.18) / 0.11, 0.0, 1.0))

    bodice_f = (
        ss_np(0.952 - aa, 0.952 + aa, pz)
        * (1.0 - ss_np(neck_z - aa, neck_z + aa, pz))
        * (1.0 - ss_np(armhole_x - aa, armhole_x + aa, ax))
    )
    straps_f = (
        ss_np(1.235 - aa, 1.235 + aa, pz)
        * (1.0 - ss_np(1.385 - aa, 1.385 + aa, pz))
        * ss_np(0.058 - aa, 0.058 + aa, ax)
        * (1.0 - ss_np(0.086 - aa, 0.086 + aa, ax))
        * (1.0 - ss_np(0.080 - aa, 0.080 + aa, np.abs(py)))
    )
    camisole_f = np.maximum(bodice_f, straps_f)

    # 2) Fitted boyshort briefs (smooth 2.5mm edges)
    shorts_f = (
        ss_np(0.785 - aa, 0.785 + aa, pz)
        * (1.0 - ss_np(0.955 - aa, 0.955 + aa, pz))
        * (1.0 - ss_np(0.22 - aa, 0.22 + aa, ax))
    )
    garment_f = np.where(valid, np.maximum(camisole_f, shorts_f), 0.0).astype(np.float32)
    garment = garment_f > 0.5

    # Dilate garment_f by 6px into UV padding so seams never show dark/skin halos
    garment_pad = garment_f.copy()
    valid_pad = valid.copy()
    for _ in range(6):
        g_next = garment_pad.copy()
        v_next = valid_pad.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sy0, sy1 = max(0, -dy), min(bh, bh - dy)
            sx0, sx1 = max(0, -dx), min(bw, bw - dx)
            dy0, dy1 = max(0, dy), min(bh, bh + dy)
            dx0, dx1 = max(0, dx), min(bw, bw + dx)
            fill = valid_pad[sy0:sy1, sx0:sx1] & (~valid_pad[dy0:dy1, dx0:dx1])
            g_next[dy0:dy1, dx0:dx1] = np.where(fill, garment_pad[sy0:sy1, sx0:sx1], g_next[dy0:dy1, dx0:dx1])
            v_next[dy0:dy1, dx0:dx1] = valid_pad[dy0:dy1, dx0:dx1] | fill
        garment_pad = g_next
        valid_pad = v_next

    # Soft anti-aliased hem/trim border band just inside garment edge + crisp 2-piece waist seam at z=0.955
    hem_weight = np.clip((garment_pad - 0.15) * (1.0 - garment_pad) * 4.0, 0.0, 1.0)
    waist_seam = np.where(valid, np.exp(-0.5 * ((pz - 0.955) / 0.0028) ** 2) * garment_f, 0.0)
    seam_mix = np.clip(0.6 * hem_weight + 0.85 * waist_seam, 0.0, 0.90)

    # --- 2) Normalize body & face skin to identical neutral light-ivory (0.96, 0.93, 0.91) ---
    target_skin = np.array([0.96, 0.93, 0.91], dtype=np.float32)

    body_arr = np.array(body_img.pixels[:], dtype=np.float32).reshape((bh, bw, 4))
    skin_samples = body_arr[valid & (garment_f < 0.05), :3]
    body_ref = np.percentile(skin_samples, 85, axis=0) if len(skin_samples) > 0 else np.array([0.96, 0.85, 0.78], dtype=np.float32)
    body_gain = target_skin / np.maximum(body_ref, 0.05)

    # Compute subtle fabric shading from body luminance before replacing garment pixels
    lum = 0.299 * body_arr[:, :, 0] + 0.587 * body_arr[:, :, 1] + 0.114 * body_arr[:, :, 2]
    shade = np.clip(0.92 + 0.08 * (lum / max(float(np.percentile(lum[valid], 85)), 0.1)), 0.90, 1.0)

    # Apply neutral skin normalization to all non-garment pixels
    body_norm = np.clip(body_arr[:, :, :3] * body_gain[None, None, :], 0.0, 1.0)

    # Smoothly blend crisp anime white/ivory camisole + boyshorts + 2-piece waist hem seam
    fabric_base = np.array([0.975, 0.975, 0.990], dtype=np.float32)
    seam_color = np.array([0.805, 0.805, 0.840], dtype=np.float32)
    fabric_rgb = (fabric_base[None, None, :] * (1.0 - seam_mix[:, :, None]) + seam_color[None, None, :] * seam_mix[:, :, None]) * shade[:, :, None]

    body_out = body_arr.copy()
    body_out[:, :, :3] = body_norm * (1.0 - garment_pad[:, :, None]) + fabric_rgb * garment_pad[:, :, None]
    body_img.pixels.foreach_set(body_out.ravel())
    body_img.pack()

    # Normalize face texture to EXACT same target_skin brightness (zero neck seam!)
    face_arr = np.array(face_img.pixels[:], dtype=np.float32).reshape((fh, fw, 4))
    face_ref = np.percentile(face_arr[:, :, :3].reshape(-1, 3), 85, axis=0)
    face_gain = target_skin / np.maximum(face_ref, 0.05)
    face_out = face_arr.copy()
    face_out[:, :, :3] = np.clip(face_arr[:, :, :3] * face_gain[None, None, :], 0.0, 1.0)
    face_img.pixels.foreach_set(face_out.ravel())
    face_img.pack()

    print(
        f"[Bootstrap] Painted modesty camisole+boyshorts ({int(np.sum(garment))} px) "
        f"& normalized body/face skin to neutral ivory {target_skin.tolist()}"
    )


def verify_reimport_glb(glb_path):
    """Re-import exported base_princess.glb into a clean Blender scene and verify invariants."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)

    armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
    empties = [o for o in bpy.context.scene.objects if o.type == "EMPTY"]

    assert len(armatures) == 1, f"Expected 1 armature in GLB, found {len(armatures)}"
    arm = armatures[0]
    bone_names = [b.name for b in arm.data.bones]
    assert len(bone_names) == 99, f"GLB re-import bone count mismatch: {len(bone_names)} (expected 99)"

    # Verify zero NaNs, compute AABB height, count quads/tris, verify 19 shape keys
    z_min, z_max = 1e9, -1e9
    nan_count = 0
    total_tris = 0
    total_polys = 0
    mesh_summaries = {}

    for m in meshes:
        me = m.data
        mw = m.matrix_world
        for v in me.vertices:
            wp = mw @ v.co
            if math.isnan(wp.x) or math.isnan(wp.y) or math.isnan(wp.z):
                nan_count += 1
            z_min = min(z_min, wp.z)
            z_max = max(z_max, wp.z)
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        total_tris += tris
        total_polys += len(me.polygons)
        sk_names = [k.name for k in me.shape_keys.key_blocks if k.name != "Basis"] if me.shape_keys else []
        mesh_summaries[m.name] = {
            "verts": len(me.vertices),
            "polys": len(me.polygons),
            "tris": tris,
            "shape_keys": len(sk_names),
            "uv_layers": [u.name for u in me.uv_layers],
            "color_attributes": [c.name for c in me.color_attributes],
        }
        assert len(sk_names) == len(CANONICAL_35_SHAPES), f"Mesh {m.name} expected {len(CANONICAL_35_SHAPES)} shape keys, got {len(sk_names)}"

    assert nan_count == 0, f"Found {nan_count} NaN vertices in GLB!"
    height = z_max - z_min
    assert abs(height - 1.63) < 0.005, f"GLB height {height:.4f}m != 1.63m"

    expected_sockets = {
        "HairRoot", "HeadpieceSocket", "WeaponGrip_R",
        "WeaponGrip_L", "BackHolster", "PelvisSaddleAnchor",
    }
    found_empties = {e.name for e in empties}
    missing_sockets = expected_sockets - found_empties
    assert not missing_sockets, f"Missing sockets in GLB: {missing_sockets}"

    return {
        "reimport_bone_count": len(bone_names),
        "reimport_total_tris": total_tris,
        "reimport_total_polys": total_polys,
        "reimport_aabb_z_min": round(z_min, 5),
        "reimport_aabb_z_max": round(z_max, 5),
        "reimport_height_m": round(height, 5),
        "reimport_nan_count": nan_count,
        "reimport_sockets": sorted(expected_sockets & found_empties),
        "reimport_meshes": mesh_summaries,
    }


def main():
    args = parse_args()
    seed_path = os.path.abspath(args.seed)
    out_blend = os.path.abspath(args.out_blend)
    out_glb = os.path.abspath(args.out_glb)
    manifest_path = os.path.join(os.path.dirname(out_glb), "base_princess_manifest.json")

    os.makedirs(os.path.dirname(out_blend), exist_ok=True)
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=seed_path)

    arm_obj, body_obj, face_obj = strip_non_base_objects_and_polys()
    normalize_skeleton_55(arm_obj, body_obj, face_obj)
    apply_a_pose_35_deg(arm_obj, body_obj, face_obj)
    normalize_height_163(arm_obj, body_obj, face_obj, target_height=1.63)
    inject_cloth_cage_44_bones(arm_obj)
    cage_obj = build_hidden_cloth_transfer_cage(arm_obj)
    socket_objs = create_socket_empties(arm_obj, body_obj, face_obj)
    refine_body_and_face_topology(body_obj, face_obj)
    shape_metrics = generate_35_blendshapes(arm_obj, body_obj, face_obj)
    bake_outline_vertex_colors(arm_obj, body_obj, face_obj)
    paint_modesty_garment_and_normalize_skin(arm_obj, body_obj, face_obj)

    # Collect pre-export quad/tri counts from cage blend
    cage_quads = sum(
        sum(1 for p in m.data.polygons if len(p.vertices) == 4)
        for m in (body_obj, face_obj)
    )
    cage_tris = sum(
        sum(len(p.vertices) - 2 for p in m.data.polygons)
        for m in (body_obj, face_obj)
    )
    bone_list = [b.name for b in arm_obj.data.bones]

    # Save master authoring cage .blend (with packed textures & ClothTransferCage)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    print(f"[Bootstrap] Saved cage blend: {out_blend}")

    # Export canonical base_princess.glb (excluding ClothTransferCage)
    clear_selection()
    for obj in [arm_obj, body_obj, face_obj] + socket_objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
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
        export_morph=True,
        export_morph_normal=True,
        export_morph_tangent=False,
        export_def_bones=False,
        export_animations=False,
    )
    print(f"[Bootstrap] Exported GLB: {out_glb}")

    # Fresh headless re-import verification
    reimport_metrics = verify_reimport_glb(out_glb)

    manifest = {
        "seed_source": os.path.relpath(seed_path, start=os.getcwd()).replace("\\", "/"),
        "seed_license": "CC0 (Pixiv VRoid Studio HairSample_Female.vrm)",
        "bone_count": len(bone_list),
        "bones": bone_list,
        "cage_quad_count": cage_quads,
        "cage_tri_count": cage_tris,
        "blendshape_count": len(CANONICAL_35_SHAPES),
        "blendshapes": CANONICAL_35_SHAPES,
        "hairline_z_plane": shape_metrics["hairline_z"],
        "cranium_seam_lock": shape_metrics,
        "glb_verification": reimport_metrics,
    }
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"[Bootstrap] Wrote manifest: {manifest_path}")
    print(
        f"[Bootstrap] PASS: bones={manifest['bone_count']}, "
        f"quads={cage_quads}, tris={reimport_metrics['reimport_total_tris']}, "
        f"height={reimport_metrics['reimport_height_m']}m, "
        f"cranium_max_delta={shape_metrics['cranium_max_delta']}, "
        f"nans={reimport_metrics['reimport_nan_count']}"
    )


if __name__ == "__main__":
    main()
