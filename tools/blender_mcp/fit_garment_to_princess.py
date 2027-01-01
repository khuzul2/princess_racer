#!/usr/bin/env python3
"""
tools/blender_mcp/fit_garment_to_princess.py

Allowlisted Deterministic Pipeline Script #5 (Milestone 2 — Option M1):
Builds all 57 sculpted, clip-free, concentric-shell anime modular garments & footwear
fitted to the frozen 99-bone Princess_Body in assets/characters/princess_base/base_princess_cage.blend.

Features:
- Strictly READ-ONLY on base_princess_cage.blend & base_princess.glb
- Exact concentric normal offsets:
    LEGWEAR (+1.5 mm), INNER_TOP (+2.0 mm), GLOVES (+2.6 mm),
    BOTTOM (+4.2 mm), MID_TOP (+4.4 mm), SHOES (+4.8 mm), OUTER_COAT (+7.2 mm)
- Exact 99-bone skeleton duplication + 32-bone radial split-skirt cage & 12-bone dorsal cape cage weighting
- KDTree smooth interpolation of all 14 Body+Height Shape Keys + Tuck_Torso_Waist / Tuck_Sleeves / Tuck_Lower_Cuff
- Dual UVs: UVMap (TEXCOORD_0, UV.y=0 pinned -> 1 free flutter hem) & UVMap_Palette (TEXCOORD_1, UV2.x=secondary, UV2.y=trim)
- Welded tangent-space outline normals in COLOR_0 (via clean_and_decimate)
- Materials strictly from {mat_cloth, mat_metal, mat_sheer}
- Full Python re-import validation + data/garments/manifest_skinned_garments.json export

Usage:
  blender --background --python tools/blender_mcp/fit_garment_to_princess.py -- \
    --build-all --cage-blend assets/characters/princess_base/base_princess_cage.blend \
    --out-root assets/characters/garments --manifest data/garments/manifest_skinned_garments.json
"""

import argparse
import hashlib
import json
import math
import os
import sys

sys.dont_write_bytecode = True

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
import clean_and_decimate as cad
import shoe_lasts
import starbloom_cape
import starbloom_limbs
import starbloom_tops
import tailored_bottoms
import tailored_coats
import tailored_limbs
import tailored_tops
import tailoring

# =============================================================================
# CONSTANTS & FROZEN CONTRACTS
# =============================================================================

FROZEN_BASE_PRINCESS_SHA256 = "C310044C27F52B6295A27B16997FAE0A93624811C4F38FF26E84CC82942C215B"

BODY_HEIGHT_MORPHS = [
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
    "Height_Short",
    "Height_Tall",
]

SLOT_OFFSETS = {
    "LEGWEAR": 0.0022,
    "INNER_TOP": 0.0038,
    "GLOVES": 0.0038,
    "BOTTOM": 0.0050,
    "MID_TOP": 0.0090,
    "SHOES": 0.0096,
    "OUTER_COAT": 0.0135,
}

FAT_BUST_MORPHS = [
    "Body_Fat_Mass",
    "Body_Bust_Size",
]

EXTREME_STACK_MORPHS = [
    "Body_Fat_Mass",
    "Body_Muscle_Mass",
    "Body_Bust_Size",
    "Body_Frame_Stocky",
    "Body_Hip_Width",
    "Body_Glute_Volume",
    "Body_Thigh_Fullness",
]

ATHLETIC_CURVY_MORPHS = {
    "Height_Tall": 0.20,
    "Body_Frame_Stocky": 0.35,
    "Body_Muscle_Mass": 0.85,
    "Body_Fat_Mass": 0.35,
    "Body_Bust_Size": 0.85,
    "Body_Hip_Width": 0.85,
    "Body_Glute_Volume": 0.85,
    "Body_Thigh_Fullness": 0.85,
}

TALL_SLENDER_MORPHS = [
    "Height_Tall",
    "Body_Frame_Slender",
]

SLOT_DIRS = {
    "INNER_TOP": "layer1_inner",
    "MID_TOP": "layer2_mid",
    "OUTER_COAT": "layer3_outer",
    "BOTTOM": "layer4_bottoms",
    "LEGWEAR": "layer5a_legwear",
    "GLOVES": "layer5b_gloves",
    "SHOES": "shoes",
}

SLOT_TRI_BUDGETS = {
    "INNER_TOP": 1600,
    "MID_TOP": 1600,
    "OUTER_COAT": 2600,
    "BOTTOM": 3600,
    "LEGWEAR": 1400,
    "GLOVES": 1400,
    "SHOES": 4000,
}
# Pieces from the tailored_*.py files. Their colour borders follow the threads of the mesh,
# so they are never decimated.
TAILORED_TRI_BUDGETS = {
    "INNER_TOP": 7500,
    "MID_TOP": 7500,
    "OUTER_COAT": 7500,
    "BOTTOM": 7000,
    "LEGWEAR": 4500,
    "GLOVES": 7500,
}

SKIRT_CHAINS = [
    ("Skirt_F_L", math.radians(110.0)),   # Front-Left  (-X, +Y)
    ("Skirt_F_R", math.radians(70.0)),    # Front-Right (+X, +Y)
    ("Skirt_FL", math.radians(150.0)),    # Side-Front-Left
    ("Skirt_FR", math.radians(30.0)),     # Side-Front-Right
    ("Skirt_BL", math.radians(-150.0)),   # Side-Back-Left
    ("Skirt_BR", math.radians(-30.0)),    # Side-Back-Right
    ("Skirt_B_L", math.radians(-110.0)),  # Back-Left
    ("Skirt_B_R", math.radians(-70.0)),   # Back-Right
]

CAPE_CHAINS = [
    ("Cape_L", -0.14),
    ("Cape_C", 0.0),
    ("Cape_R", 0.14),
]

ALLOWED_MATERIALS = ("mat_cloth", "mat_metal", "mat_sheer")
DEFAULT_ROLLED_LIP_MM = 2.2


# =============================================================================
# REFERENCE BODY DATA (READ-ONLY CACHE)
# =============================================================================

class PrincessRef:
    """Read-only cache of Princess_Body geometry, bone weights, shape keys, and BVH."""

    def __init__(self, cage_blend: str):
        self.cage_path = cage_blend
        bpy.ops.wm.open_mainfile(filepath=cage_blend)
        self.arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        self.body_obj = bpy.data.objects["Princess_Body"]
        self.bone_names = [b.name for b in self.arm_obj.data.bones]
        assert len(self.bone_names) == 99, f"Expected 99 bones, got {len(self.bone_names)}"

        # World-space bone heads/tails for exact landmarking
        self.bone_heads = {}
        self.bone_tails = {}
        mw_a = self.arm_obj.matrix_world
        for b in self.arm_obj.data.bones:
            self.bone_heads[b.name] = mw_a @ b.head_local
            self.bone_tails[b.name] = mw_a @ b.tail_local

        # World-space body vertices, normals, polygons, bone weights
        me = self.body_obj.data
        mw = self.body_obj.matrix_world
        n_v = len(me.vertices)
        self.verts = [mw @ v.co for v in me.vertices]
        self.normals = [(mw.to_3x3() @ v.normal).normalized() for v in me.vertices]
        self.polys = [tuple(p.vertices) for p in me.polygons]
        self.poly_centers = [mw @ p.center for p in me.polygons]
        self.poly_normals = [(mw.to_3x3() @ p.normal).normalized() for p in me.polygons]

        # Vertex group name lookup
        vg_names = {vg.index: vg.name for vg in self.body_obj.vertex_groups}
        self.vert_weights = []
        self.vert_dom_bone = []
        for v in me.vertices:
            wl = []
            best_b = "Hips"
            best_w = -1.0
            for g in v.groups:
                bn = vg_names.get(g.group)
                if bn and g.weight > 1e-5:
                    wl.append((bn, float(g.weight)))
                    if g.weight > best_w:
                        best_w = g.weight
                        best_b = bn
            wl.sort(key=lambda x: -x[1])
            self.vert_weights.append(wl[:4])
            self.vert_dom_bone.append(best_b)

        # KDTree on body vertices
        self.kd = KDTree(n_v)
        for i, co in enumerate(self.verts):
            self.kd.insert(co, i)
        self.kd.balance()

        # BVHTree on body triangles for penetration checking & normal snapping
        tris = []
        for p in self.polys:
            for k in range(1, len(p) - 1):
                tris.append((p[0], p[k], p[k + 1]))
        self.tris = tris
        self.bvh = BVHTree.FromPolygons(self.verts, tris)

        # Precompute 14 Body+Height shape key deltas in world space
        sk = me.shape_keys
        basis = sk.key_blocks["Basis"]
        basis_co = np.array([(mw @ basis.data[i].co)[:] for i in range(n_v)], dtype=np.float32)
        self.basis_co = basis_co
        self.morph_deltas = {}
        for mname in BODY_HEIGHT_MORPHS:
            kb = sk.key_blocks[mname]
            k_co = np.array([(mw @ kb.data[i].co)[:] for i in range(n_v)], dtype=np.float32)
            self.morph_deltas[mname] = k_co - basis_co

        # Build stacked morph-extreme body BVH (Fat=1+Muscle=1+Bust=1+Stocky=1+Hip=1+Glute=1+Thigh=1)
        ext_co = basis_co.copy()
        for em in EXTREME_STACK_MORPHS:
            ext_co += self.morph_deltas[em]
        self.extreme_verts = [Vector((float(c[0]), float(c[1]), float(c[2]))) for c in ext_co]
        self.extreme_bvh = BVHTree.FromPolygons(self.extreme_verts, tris)

        # Build Fat=1 + Bust=1 body BVH (inter-layer & morph parity check)
        fb_co = basis_co.copy()
        for fm in FAT_BUST_MORPHS:
            fb_co += self.morph_deltas[fm]
        self.fat_bust_verts = [Vector((float(c[0]), float(c[1]), float(c[2]))) for c in fb_co]
        self.fat_bust_bvh = BVHTree.FromPolygons(self.fat_bust_verts, tris)

        # Build Tall_Slender_1.78m body BVH (Height_Tall=1.0 + Body_Frame_Slender=1.0)
        ts_co = basis_co.copy()
        for tm in TALL_SLENDER_MORPHS:
            ts_co += self.morph_deltas[tm]
        self.tall_slender_verts = [Vector((float(c[0]), float(c[1]), float(c[2]))) for c in ts_co]
        self.tall_slender_bvh = BVHTree.FromPolygons(self.tall_slender_verts, tris)

        # Build Athletic_Curvy body BVH (h=1.66, Stocky=0.35, Muscle=0.85, Fat=0.35, Bust/Hip/Glute/Thigh=0.85)
        ac_co = basis_co.copy()
        for am, aw in ATHLETIC_CURVY_MORPHS.items():
            ac_co += self.morph_deltas[am] * aw
        self.athletic_curvy_verts = [Vector((float(c[0]), float(c[1]), float(c[2]))) for c in ac_co]
        self.athletic_curvy_bvh = BVHTree.FromPolygons(self.athletic_curvy_verts, tris)

        # Arm axes (Left = -X, Right = +X)
        self.arm_l_s = self.bone_heads["LeftUpperArm"]
        self.arm_l_e = self.bone_heads["LeftLowerArm"]
        self.arm_l_w = self.bone_heads["LeftHand"]
        self.arm_r_s = self.bone_heads["RightUpperArm"]
        self.arm_r_e = self.bone_heads["RightLowerArm"]
        self.arm_r_w = self.bone_heads["RightHand"]

        # Leg axes
        self.leg_l_h = self.bone_heads["LeftUpperLeg"]
        self.leg_l_k = self.bone_heads["LeftLowerLeg"]
        self.leg_l_a = self.bone_heads["LeftFoot"]
        self.leg_l_t = self.bone_heads["LeftToes"]
        self.leg_r_h = self.bone_heads["RightUpperLeg"]
        self.leg_r_k = self.bone_heads["RightLowerLeg"]
        self.leg_r_a = self.bone_heads["RightFoot"]
        self.leg_r_t = self.bone_heads["RightToes"]

        # Precompute torso radial profile at fine Z slices for smooth skirts/coats/belts
        self._torso_cache = {}

    def arm_t(self, p: Vector, side: int) -> float:
        """Parameter t in [0..1] from shoulder (0) -> elbow (0.5) -> wrist (1.0) -> fingers (>1.0)."""
        s = self.arm_l_s if side < 0 else self.arm_r_s
        e = self.arm_l_e if side < 0 else self.arm_r_e
        w = self.arm_l_w if side < 0 else self.arm_r_w
        # Check projection on upper arm vs forearm
        u1 = e - s
        l1 = u1.length
        t1 = (p - s).dot(u1) / (l1 * l1)
        if t1 <= 1.0:
            return 0.5 * t1
        u2 = w - e
        l2 = u2.length
        t2 = (p - e).dot(u2) / (l2 * l2)
        return 0.5 + 0.5 * t2

    def arm_center_and_frame(self, t: float, side: int):
        """Return (center, tangent, up_vec, fwd_vec) along arm at parameter t in [0..1.15]."""
        s = self.arm_l_s if side < 0 else self.arm_r_s
        e = self.arm_l_e if side < 0 else self.arm_r_e
        w = self.arm_l_w if side < 0 else self.arm_r_w
        if t <= 0.5:
            u = max(0.0, t / 0.5)
            c = s.lerp(e, u)
            tang = (e - s).normalized()
        else:
            u = (t - 0.5) / 0.5
            c = e.lerp(w, u)
            tang = (w - e).normalized()
        fwd = Vector((0.0, 1.0, 0.0))
        up = tang.cross(fwd).normalized()
        if up.z < 0:
            up = -up
        fwd = up.cross(tang).normalized()
        return c, tang, up, fwd

    def torso_ring_radius(self, z: float, angle: float) -> Vector:
        """Sample exact body surface point at height z and azimuth angle (0=+X, pi/2=+Y front, pi=-X, -pi/2=-Y back)."""
        # Cast ray inward from outside toward spine centerline (0, 0.015, z)
        cy = 0.015 if z > 0.85 else 0.0
        origin = Vector((0.40 * math.cos(angle), cy + 0.40 * math.sin(angle), z))
        direction = Vector((-math.cos(angle), -math.sin(angle), 0.0))
        hit, norm, idx, dist = self.bvh.ray_cast(origin, direction, 0.42)
        if hit is not None and abs(hit.x) < 0.195:
            return hit
        # Fallback smooth ellipse
        rx = 0.115 if z > 1.0 else 0.145
        ry = 0.095 if z > 1.0 else 0.095
        return Vector((rx * math.cos(angle), cy + ry * math.sin(angle), z))

    def leg_center(self, z: float, side: int) -> Vector:
        """Centerline of left (-1) or right (+1) leg at height z."""
        h = self.leg_l_h if side < 0 else self.leg_r_h
        k = self.leg_l_k if side < 0 else self.leg_r_k
        a = self.leg_l_a if side < 0 else self.leg_r_a
        if z >= k.z:
            u = max(0.0, min(1.0, (z - k.z) / max(1e-4, h.z - k.z)))
            return k.lerp(h, u)
        u = max(0.0, min(1.0, (z - a.z) / max(1e-4, k.z - a.z)))
        return a.lerp(k, u)

    def push_outside_body(self, p: Vector, min_clear: float = 0.0025) -> Vector:
        """Ensure point p is outside Princess_Body by at least min_clear meters."""
        loc, norm, idx, dist = self.bvh.find_nearest(p)
        if loc is None:
            return p
        delta = p - loc
        signed = delta.dot(norm)
        if signed < min_clear:
            return loc + norm * min_clear
        return p


# =============================================================================
# GARMENT MESH BUILDER (DUAL UV + MATERIALS + WEIGHT TAGS)
# =============================================================================

class GarmentBuilder:
    """
    Accumulates body-extracted shells and sculpted procedural quad overlays into
    one clean Blender Mesh with:
      - UVMap (TEXCOORD_0): UV.x in [0..1], UV.y = 0.0 (pinned) -> 1.0 (free flutter edge)
      - UVMap_Palette (TEXCOORD_1): UV2.x = secondary_weight, UV2.y = trim_weight
      - Material indices in {0: mat_cloth, 1: mat_metal, 2: mat_sheer}
      - Per-vertex weight mode tag: 'body', 'skirt', 'skirt_l', 'skirt_r', 'skirt_fr', 'cape'
    """

    def __init__(self, name: str, ref: PrincessRef, base_offset: float):
        self.name = name
        self.ref = ref
        self.base_offset = base_offset
        self.bm = bmesh.new()
        self.uv0 = self.bm.loops.layers.uv.new("UVMap")
        self.uv1 = self.bm.loops.layers.uv.new("UVMap_Palette")
        self.wtag = self.bm.verts.layers.int.new("wtag")
        self.slayer = self.bm.verts.layers.int.new("slayer")
        self.side_tag = self.bm.verts.layers.int.new("side_tag")
        self.current_slayer = 0
        self.last_slayers = []
        self.last_sides = []
        self.has_unilateral_sides = False
        self.rolled_lip_mm = DEFAULT_ROLLED_LIP_MM
        # wtag enum: 0=body, 1=skirt_all, 2=skirt_front_left, 3=skirt_front_right,
        #            4=skirt_back, 5=cape, 6=skirt_fr_sash
        self.mat_map = {}
        self.mat_order = []

    def mat_idx(self, mat_name: str) -> int:
        assert mat_name in ALLOWED_MATERIALS, f"Forbidden material {mat_name}"
        if mat_name not in self.mat_map:
            self.mat_map[mat_name] = len(self.mat_order)
            self.mat_order.append(mat_name)
        return self.mat_map[mat_name]

    def add_body_shell(
        self,
        face_pred,
        offset: float = None,
        mat: str = "mat_cloth",
        uv2_fn=None,
        uv_y_fn=None,
        wtag: int = 0,
        smooth_iters: int = 2,
        deform_fn=None,
        rolled_lip_mm: float = -1.0,
    ):
        """
        Extract matching faces from Princess_Body, push smoothly outward by `offset`,
        optionally apply smooth boundary/sculpt `deform_fn(co, norm) -> co`, and merge into bm.
        """
        off = self.base_offset if offset is None else offset
        mi = self.mat_idx(mat)
        ref = self.ref

        selected_polys = []
        used_verts = set()
        for pi, poly in enumerate(ref.polys):
            c = ref.poly_centers[pi]
            n = ref.poly_normals[pi]
            if face_pred(c, n, poly):
                selected_polys.append(poly)
                used_verts.update(poly)

        if not selected_polys:
            return []

        # Create temp bmesh for clean boundary smoothing before merging
        tbm = bmesh.new()
        vmap = {}
        for vi in used_verts:
            v_off = min(off, 0.0007) if abs(ref.verts[vi].x) > 0.50 else off
            co = ref.verts[vi] + ref.normals[vi] * v_off
            if deform_fn is not None:
                co = deform_fn(co, ref.normals[vi])
            bv = tbm.verts.new(co)
            vmap[vi] = bv
        tbm.verts.ensure_lookup_table()
        for poly in selected_polys:
            try:
                tbm.faces.new([vmap[vi] for vi in poly])
            except ValueError:
                pass

        # Smooth open boundary loops gently to eliminate any jagged triangle staircase
        if smooth_iters > 0:
            # Bisect clean horizontal planes along top/bottom shell bounds so borders & UV2 transitions are razor-straight
            zs_all = [v.co.z for v in tbm.verts]
            if zs_all:
                z_lo, z_hi = min(zs_all), max(zs_all)
                for z_cut in (z_lo + 0.022, z_hi - 0.022):
                    if z_hi - z_lo > 0.08:
                        try:
                            bmesh.ops.bisect_plane(
                                tbm,
                                geom=list(tbm.verts) + list(tbm.edges) + list(tbm.faces),
                                dist=1e-4,
                                plane_co=(0.0, 0.0, z_cut),
                                plane_no=(0.0, 0.0, 1.0),
                            )
                        except Exception:
                            pass
            b_verts = [v for v in tbm.verts if v.is_boundary]
            for _ in range(smooth_iters):
                new_pos = {}
                for v in b_verts:
                    nbrs = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
                    if len(nbrs) == 2:
                        mid = (nbrs[0] + nbrs[1]) * 0.5
                        p_sm = v.co.lerp(mid, 0.50)
                        # Re-project outside body at exact offset
                        new_pos[v] = ref.push_outside_body(p_sm, max(0.0020, off * 0.96))
                for v, p in new_pos.items():
                    v.co = p

        eff_lip_mm = self.rolled_lip_mm if rolled_lip_mm < 0.0 else rolled_lip_mm
        if eff_lip_mm > 0.05:
            tbm.normal_update()
            lip_m = eff_lip_mm * 0.001
            lip_edges = []
            for e in tbm.edges:
                if not e.is_boundary or len(e.link_faces) != 1:
                    continue
                v0, v1 = e.verts[0], e.verts[1]
                # Extrude exposed glove forearm/wrist cuffs & outer trouser waistlines; skip INNER_TOP torso necklines & hidden crotch seams
                is_waist_lip = self.base_offset >= 0.0055
                ok0 = abs(v0.co.x) <= 0.475 and (abs(v0.co.x) > 0.29 or (is_waist_lip and 0.980 <= v0.co.z <= 1.080))
                ok1 = abs(v1.co.x) <= 0.475 and (abs(v1.co.x) > 0.29 or (is_waist_lip and 0.980 <= v1.co.z <= 1.080))
                if ok0 and ok1:
                    lip_edges.append(e)
            if lip_edges:
                vert_nrm = {}
                vert_tang = {}
                ordered_pairs = []
                for e in lip_edges:
                    f_adj = e.link_faces[0]
                    fn = f_adj.normal.copy()
                    fverts = list(f_adj.verts)
                    nf = len(fverts)
                    va, vb = e.verts[0], e.verts[1]
                    for idx_fv in range(nf):
                        if fverts[idx_fv] == va and fverts[(idx_fv + 1) % nf] == vb:
                            break
                        if fverts[idx_fv] == vb and fverts[(idx_fv + 1) % nf] == va:
                            va, vb = vb, va
                            break
                    ed = (vb.co - va.co)
                    if ed.length > 1e-6:
                        ed.normalize()
                    ot = ed.cross(fn)
                    if ot.length > 1e-6:
                        ot.normalize()
                    ordered_pairs.append((va, vb))
                    for vv in (va, vb):
                        vert_nrm[vv] = vert_nrm.get(vv, Vector((0.0, 0.0, 0.0))) + fn
                        vert_tang[vv] = vert_tang.get(vv, Vector((0.0, 0.0, 0.0))) + ot
                bevel_map = {}
                ret_map = {}
                for vv in vert_nrm:
                    on = vert_nrm[vv].normalized() if vert_nrm[vv].length > 1e-6 else Vector((0.0, 1.0, 0.0))
                    ot = vert_tang[vv].normalized() if vert_tang[vv].length > 1e-6 else Vector((0.0, 0.0, 1.0))
                    pb = ref.push_outside_body(vv.co + ot * (lip_m * 0.62) + on * (lip_m * 0.76), max(0.0022, off + lip_m * 0.35))
                    pr = ref.push_outside_body(vv.co - ot * (lip_m * 0.34) + on * (lip_m * 0.40), max(0.0022, off + lip_m * 0.22))
                    bevel_map[vv] = tbm.verts.new(pb)
                    ret_map[vv] = tbm.verts.new(pr)
                for va, vb in ordered_pairs:
                    try:
                        tbm.faces.new([vb, va, bevel_map[va], bevel_map[vb]])
                        tbm.faces.new([bevel_map[vb], bevel_map[va], ret_map[va], ret_map[vb]])
                    except ValueError:
                        pass

        # Copy into main bm with UVs & material
        mv_map = {}
        created_verts = []
        for tv in tbm.verts:
            mv = self.bm.verts.new(tv.co)
            mv[self.wtag] = wtag
            mv_map[tv] = mv
            created_verts.append(mv)

        for tf in tbm.faces:
            try:
                f = self.bm.faces.new([mv_map[tv] for tv in tf.verts])
                f.material_index = mi
                f.smooth = True
                # Evaluate UV2 ONCE per face centroid so every color boundary is 100% razor-sharp (zero gradient bleed!)
                fc = sum((lp.vert.co for lp in f.loops), Vector((0.0, 0.0, 0.0))) / max(1, len(f.loops))
                if uv2_fn is not None:
                    u2x, u2y = uv2_fn(fc)
                else:
                    u2x, u2y = 0.0, 0.0
                u2_const = (max(0.0, min(1.0, u2x)), max(0.0, min(1.0, u2y)))
                for lp in f.loops:
                    co = lp.vert.co
                    ang = math.atan2(co.y, co.x)
                    ux = (ang + math.pi) / (2.0 * math.pi)
                    uy = uv_y_fn(co) if uv_y_fn else 0.0
                    lp[self.uv0].uv = (ux, max(0.0, min(1.0, uy)))
                    lp[self.uv1].uv = u2_const
            except ValueError:
                pass
        tbm.free()
        return created_verts

    def add_quad_grid(
        self,
        grid,
        closed_u: bool = False,
        mat: str = "mat_cloth",
        uv2=(0.0, 0.0),
        uv2_fn=None,
        uv_y_range=(0.0, 1.0),
        wtag: int = 0,
        double_sided: bool = False,
        flip_normal: bool = False,
        rolled_lip_mm: float = 0.0,
        lip_inward: bool = True,
    ):
        """
        Add a structured quad grid `grid[row][col]` of Vectors.
        row=0 -> uv_y_range[0], row=-1 -> uv_y_range[1].
        """
        n_r = len(grid)
        n_c = len(grid[0])
        if n_r < 2 or n_c < 2:
            return
        mi = self.mat_idx(mat)
        vgrid = []
        for r in range(n_r):
            row_v = []
            for c in range(n_c):
                bv = self.bm.verts.new(grid[r][c])
                bv[self.wtag] = wtag
                bv[self.slayer] = self.current_slayer
                row_v.append(bv)
            vgrid.append(row_v)

        u_steps = n_c if closed_u else (n_c - 1)
        for r in range(n_r - 1):
            v0 = uv_y_range[0] + (uv_y_range[1] - uv_y_range[0]) * (r / max(1, n_r - 1))
            v1 = uv_y_range[0] + (uv_y_range[1] - uv_y_range[0]) * ((r + 1) / max(1, n_r - 1))
            for c in range(u_steps):
                cn = (c + 1) % n_c
                u0 = c / max(1, u_steps)
                u1 = (c + 1) / max(1, u_steps)
                quad = [vgrid[r][c], vgrid[r][cn], vgrid[r + 1][cn], vgrid[r + 1][c]]
                uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
                if flip_normal:
                    quad = list(reversed(quad))
                    uvs = list(reversed(uvs))
                self._make_face(quad, uvs, mi, uv2, uv2_fn)
                if double_sided:
                    # Slight inward offset copy for clean back-face shading without z-fighting
                    pass

        if double_sided:
            # Build offset inner lining vertices
            vgrid_in = []
            for r in range(n_r):
                row_v = []
                for c in range(n_c):
                    p = grid[r][c]
                    # Compute approx inward normal from neighbors
                    p_r = grid[min(n_r - 1, r + 1)][c] - grid[max(0, r - 1)][c]
                    p_c = grid[r][(c + 1) % n_c] - grid[r][(c - 1) % n_c] if closed_u else (
                        grid[r][min(n_c - 1, c + 1)] - grid[r][max(0, c - 1)]
                    )
                    nrm = p_c.cross(p_r)
                    if nrm.length > 1e-6:
                        nrm.normalize()
                    else:
                        nrm = Vector((0.0, 1.0, 0.0))
                    if flip_normal:
                        nrm = -nrm
                    bv = self.bm.verts.new(p - nrm * 0.0018)
                    bv[self.wtag] = wtag
                    bv[self.slayer] = self.current_slayer
                    row_v.append(bv)
                vgrid_in.append(row_v)
            for r in range(n_r - 1):
                v0 = uv_y_range[0] + (uv_y_range[1] - uv_y_range[0]) * (r / max(1, n_r - 1))
                v1 = uv_y_range[0] + (uv_y_range[1] - uv_y_range[0]) * ((r + 1) / max(1, n_r - 1))
                for c in range(u_steps):
                    cn = (c + 1) % n_c
                    u0 = c / max(1, u_steps)
                    u1 = (c + 1) / max(1, u_steps)
                    quad = [vgrid_in[r][c], vgrid_in[r + 1][c], vgrid_in[r + 1][cn], vgrid_in[r][cn]]
                    uvs = [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]
                    if flip_normal:
                        quad = list(reversed(quad))
                        uvs = list(reversed(uvs))
                    # Lining uses secondary color subtly unless uv2_fn overrides
                    lining_uv2 = (1.0, 0.0) if uv2 == (0.0, 0.0) else uv2
                    self._make_face(quad, uvs, mi, lining_uv2, uv2_fn)

        # Phase C1 (Alt C1): Turned physical rolled edge lip (default 2.2 mm) along free hem/cuff/collar border (row = n_r - 1)
        if rolled_lip_mm > 0.05 and n_r >= 2:
            lip_m = rolled_lip_mm * 0.001
            hem_v = uv_y_range[1]
            v_bevel = []
            v_ret = []
            for c in range(n_c):
                p_h = grid[n_r - 1][c]
                p_prev = grid[n_r - 2][c]
                tang_d = p_h - p_prev
                if tang_d.length > 1e-6:
                    tang_d.normalize()
                else:
                    tang_d = Vector((0.0, 0.0, -1.0))
                p_c = grid[n_r - 1][(c + 1) % n_c] - grid[n_r - 1][(c - 1) % n_c] if closed_u else (
                    grid[n_r - 1][min(n_c - 1, c + 1)] - grid[n_r - 1][max(0, c - 1)]
                )
                nrm_o = p_c.cross(tang_d)
                if nrm_o.length > 1e-6:
                    nrm_o.normalize()
                else:
                    nrm_o = Vector((0.0, 1.0, 0.0))
                if flip_normal:
                    nrm_o = -nrm_o
                # Matches line 567 (p - nrm * 0.0018 inward lining): +nrm_o is outward surface normal!
                out_n = nrm_o
                if double_sided and lip_inward:
                    pb = p_h + tang_d * (lip_m * 0.72) + out_n * (lip_m * 0.25) - out_n * 0.0007
                    bvb = self.bm.verts.new(pb)
                    bvb[self.wtag] = wtag
                    bvb[self.slayer] = self.current_slayer
                    v_bevel.append(bvb)
                elif lip_inward:
                    pb = p_h + tang_d * (lip_m * 0.78) + out_n * (lip_m * 0.30)
                    pr = p_h + tang_d * (lip_m * 0.22) - out_n * (lip_m * 0.55)
                    bvb = self.bm.verts.new(pb)
                    bvr = self.bm.verts.new(pr)
                    bvb[self.wtag] = wtag
                    bvr[self.wtag] = wtag
                    bvb[self.slayer] = self.current_slayer
                    bvr[self.slayer] = self.current_slayer
                    v_bevel.append(bvb)
                    v_ret.append(bvr)
                else:
                    # Outward-turned rolled cuff/collar welt (strictly >= base_offset outside wrist/neck BVH!)
                    pb = p_h + tang_d * (lip_m * 0.72) + out_n * (lip_m * 0.85)
                    pr = p_h - tang_d * (lip_m * 0.42) + out_n * (lip_m * 0.42)
                    bvb = self.bm.verts.new(pb)
                    bvr = self.bm.verts.new(pr)
                    bvb[self.wtag] = wtag
                    bvr[self.wtag] = wtag
                    bvb[self.slayer] = self.current_slayer
                    bvr[self.slayer] = self.current_slayer
                    v_bevel.append(bvb)
                    v_ret.append(bvr)

            for c in range(u_steps):
                cn = (c + 1) % n_c
                u0 = c / max(1, u_steps)
                u1 = (c + 1) / max(1, u_steps)
                uvs_lip = [(u0, hem_v), (u1, hem_v), (u1, hem_v), (u0, hem_v)]
                q1 = [vgrid[n_r - 1][c], vgrid[n_r - 1][cn], v_bevel[cn], v_bevel[c]]
                uv1_q = list(uvs_lip)
                if flip_normal:
                    q1 = list(reversed(q1))
                    uv1_q = list(reversed(uv1_q))
                self._make_face(q1, uv1_q, mi, uv2, uv2_fn)

                target_ret = vgrid_in[n_r - 1] if (double_sided and lip_inward) else v_ret
                q2 = [v_bevel[c], v_bevel[cn], target_ret[cn], target_ret[c]]
                uv2_q = list(uvs_lip)
                if flip_normal:
                    q2 = list(reversed(q2))
                    uv2_q = list(reversed(uv2_q))
                self._make_face(q2, uv2_q, mi, uv2, uv2_fn)

    def _make_face(self, verts, uvs, mi, uv2, uv2_fn):
        try:
            f = self.bm.faces.new(verts)
            f.material_index = mi
            f.smooth = True
            # Evaluate UV2 ONCE at face centroid / midpoint UV so color regions never bleed across polygons!
            if uv2_fn is not None:
                fc = sum((v.co for v in verts), Vector((0.0, 0.0, 0.0))) / max(1, len(verts))
                u_mid = sum(uv[0] for uv in uvs) / max(1, len(uvs))
                v_mid = sum(uv[1] for uv in uvs) / max(1, len(uvs))
                u2 = uv2_fn(fc, u_mid, v_mid)
            else:
                u2 = uv2
            u2_const = (max(0.0, min(1.0, u2[0])), max(0.0, min(1.0, u2[1])))
            for lp, uv in zip(f.loops, uvs):
                lp[self.uv0].uv = (uv[0], max(0.0, min(1.0, uv[1])))
                lp[self.uv1].uv = u2_const
        except ValueError:
            pass

    def add_box_detail(self, center: Vector, size: Vector, rot_euler=(0.0, 0.0, 0.0),
                       mat="mat_metal", uv2=(0.0, 1.0), uv_y=0.0, wtag=0):
        """Add a crisp beveled-look buckle, button, strap-clasp, or pouch box."""
        mi = self.mat_idx(mat)
        mat_xform = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
        mat_scale = Matrix.Diagonal((size.x, size.y, size.z, 1.0))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mat_xform @ mat_scale)
        for v in res["verts"]:
            v[self.wtag] = wtag
            for f in v.link_faces:
                f.material_index = mi
                f.smooth = True
                for lp in f.loops:
                    lp[self.uv0].uv = (0.5, uv_y)
                    lp[self.uv1].uv = uv2

    def add_gem_or_button(self, center: Vector, rx: float, ry: float, rz: float,
                          mat="mat_metal", uv2=(0.0, 1.0), uv_y=0.0, wtag=0, segs=8):
        """Add a sculpted faceted gem, pearl, or royal button."""
        mi = self.mat_idx(mat)
        mat_xform = Matrix.Translation(center) @ Matrix.Diagonal((rx, ry, rz, 1.0))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=4, radius=1.0, matrix=mat_xform)
        for v in res["verts"]:
            v[self.wtag] = wtag
            for f in v.link_faces:
                f.material_index = mi
                f.smooth = True
                for lp in f.loops:
                    lp[self.uv0].uv = (0.5, uv_y)
                    lp[self.uv1].uv = uv2

    def add_ribbon_bow(self, center: Vector, forward: Vector, scale: float = 1.0,
                       mat="mat_cloth", uv2=(1.0, 0.0), tail_len: float = 0.045, wtag=0):
        """Add a sculpted anime satin bow (knot + 2 flared loops + 2 trailing tails)."""
        fwd = forward.normalized()
        up = Vector((0.0, 0.0, 1.0))
        right = fwd.cross(up)
        if right.length < 1e-4:
            right = Vector((1.0, 0.0, 0.0))
        right.normalize()
        up = right.cross(fwd).normalized()

        # Center knot
        self.add_gem_or_button(center, 0.008 * scale, 0.006 * scale, 0.008 * scale, mat=mat, uv2=(0.0, 1.0), wtag=wtag, segs=6)

        # Two flared loops
        for sgn in (-1.0, 1.0):
            grid = []
            for r in range(4):
                u = r / 3.0
                ang = u * math.pi
                out_d = 0.028 * scale * math.sin(ang)
                wid = 0.011 * scale * (0.45 + 0.55 * math.sin(ang))
                p_mid = center + right * (sgn * out_d) + fwd * (0.006 * scale * math.sin(ang))
                grid.append([p_mid - up * wid, p_mid + up * wid])
            self.add_quad_grid(grid, mat=mat, uv2=uv2, uv_y_range=(0.0, 0.35), wtag=wtag)

        # Two fluttering tails
        if tail_len > 0.005:
            for sgn in (-1.0, 1.0):
                grid = []
                for r in range(4):
                    v = r / 3.0
                    p_mid = (
                        center
                        + right * (sgn * (0.006 + 0.018 * v) * scale)
                        - up * (tail_len * v * scale)
                        + fwd * (0.004 * scale * (1.0 - 0.5 * v))
                    )
                    w = (0.0055 + 0.0045 * v) * scale
                    grid.append([p_mid - right * w, p_mid + right * w])
                self.add_quad_grid(grid, mat=mat, uv2=uv2, uv_y_range=(0.0, 0.95), wtag=wtag)

    def add_ring_band(self, z_bot: float, z_top: float, extra_off: float = 0.003,
                      n_u: int = 24, n_v: int = 3, mat="mat_cloth", uv2=(0.0, 1.0),
                      uv_y_range=(0.0, 0.15), wtag=0, flare_bot: float = 0.0,
                      ruffle_amp: float = 0.0, ruffle_freq: int = 10, open_front_rad: float = 0.0):
        """Add a body-conforming torso ring band (collar, belt, peplum, ruffle flounce, waist sash)."""
        grid = []
        a_start = math.pi * 0.5 + open_front_rad
        a_end = math.pi * 2.5 - open_front_rad
        closed = open_front_rad <= 1e-4
        for r in range(n_v):
            tv = r / max(1, n_v - 1)
            z = z_top + (z_bot - z_top) * tv
            row = []
            for c in range(n_u):
                tu = c / (n_u if closed else max(1, n_u - 1))
                ang = a_start + (a_end - a_start) * tu
                bp = self.ref.torso_ring_radius(z, ang)
                radial = Vector((math.cos(ang), math.sin(ang), 0.0))
                fl = flare_bot * (tv ** 1.25)
                ruf = ruffle_amp * tv * math.sin(ang * ruffle_freq)
                p = bp + radial * (self.base_offset + extra_off + fl + ruf)
                row.append(self.ref.push_outside_body(p, self.base_offset + 0.001))
            grid.append(row)
        lip_ring = self.rolled_lip_mm if (flare_bot >= 0.012 and self.base_offset >= 0.0055) else 0.0
        self.add_quad_grid(grid, closed_u=closed, mat=mat, uv2=uv2, uv_y_range=uv_y_range, wtag=wtag, flip_normal=True,
                           rolled_lip_mm=lip_ring, lip_inward=False)

    def add_arm_sleeve(self, t_start: float, t_end: float, side: int,
                       n_u: int = 14, n_v: int = 7, puff_fn=None,
                       mat="mat_cloth", uv2=(0.0, 0.0), uv2_fn=None,
                       uv_y_range=(0.0, 0.5), open_cuff_ruffle: float = 0.0):
        """Build a sculpted tubular sleeve (fitted, bishop puff, bell cuff, or armored) around arm."""
        grid = []
        for r in range(n_v):
            tv = r / max(1, n_v - 1)
            t = t_start + (t_end - t_start) * tv
            c, tang, up, fwd = self.ref.arm_center_and_frame(t, side)
            # Base anatomical arm radius (~0.044 shoulder -> 0.036 elbow -> 0.028 wrist)
            base_r = 0.046 * (1.0 - 0.38 * max(0.0, min(1.0, t)))
            extra = puff_fn(tv) if puff_fn else 0.0
            row = []
            for ci in range(n_u):
                ang = (ci / n_u) * 2.0 * math.pi
                rad_dir = up * math.cos(ang) + fwd * math.sin(ang)
                ruf = open_cuff_ruffle * (tv ** 2.0) * math.sin(ang * 8.0)
                p = c + rad_dir * (base_r + self.base_offset + extra + ruf)
                p = self.ref.push_outside_body(p, self.base_offset + 0.0012)
                row.append(p)
            grid.append(row)
        lip_cuff = self.rolled_lip_mm if t_end >= 0.40 else 0.0
        self.add_quad_grid(grid, closed_u=True, mat=mat, uv2=uv2, uv2_fn=uv2_fn, uv_y_range=uv_y_range, wtag=0, flip_normal=True,
                           rolled_lip_mm=lip_cuff, lip_inward=False)

    def add_skirt_mesh(
        self,
        z_waist: float,
        z_hem: float,
        flare_x: float = 0.14,
        flare_y: float = 0.14,
        n_u: int = 32,
        n_v: int = 8,
        pleat_amp: float = 0.0,
        pleat_freq: int = 12,
        high_low_front_raise: float = 0.0,
        open_front_rad: float = 0.0,
        asymmetric_hem_amp: float = 0.0,
        mat: str = "mat_cloth",
        uv2=(0.0, 0.0),
        uv2_fn=None,
        double_sided: bool = True,
        wtag: int = 1,
    ):
        """Build a flowing sculpted anime skirt weighted to the 32-bone radial split-skirt cage."""
        grid = []
        a_start = math.pi * 0.5 + open_front_rad
        a_end = math.pi * 2.5 - open_front_rad
        closed = open_front_rad <= 1e-4
        # Pre-sample waist and hip radii per column so the skirt flare is strictly monotonic (graceful A-line / bell)
        col_angles = [a_start + (a_end - a_start) * (c / (n_u if closed else max(1, n_u - 1))) for c in range(n_u)]
        r_waist_list = []
        r_hip_list = []
        for ang in col_angles:
            bw = self.ref.torso_ring_radius(z_waist, ang)
            bh = self.ref.torso_ring_radius(0.85, ang)
            rw = Vector((bw.x, bw.y - 0.005)).length
            rh = max(rw + 0.012, Vector((bh.x, bh.y - 0.005)).length + 0.014)
            r_waist_list.append(rw)
            r_hip_list.append(rh)

        # Add crisp UV2 holding rows at 0.895 & 0.915 so curved gold hem borders NEVER create sawtooth triangles!
        tv_list = [r / max(1, n_v - 1) for r in range(n_v)]
        if len(tv_list) >= 3:
            tv_list = sorted(set(tv_list + [0.895, 0.915]))

        for tv in tv_list:
            # Snug waist cinch (0..14% smoothstep) -> lush convex anime crinoline bell-tulip cupola!
            c_w = max(0.0, min(1.0, tv / 0.14))
            cinch = c_w * c_w * (3.0 - 2.0 * c_w)
            bell_t = cinch * (0.34 * tv + 0.66 * math.sin(tv * math.pi * 0.5))
            hip_t = min(1.0, tv / 0.30)
            hip_ease = hip_t * hip_t * (3.0 - 2.0 * hip_t)
            row = []
            for c, ang in enumerate(col_angles):
                front_w = max(0.0, math.sin(ang))
                hem_z = z_hem + high_low_front_raise * (front_w ** 1.4)
                if asymmetric_hem_amp > 0.0:
                    hem_z += asymmetric_hem_amp * abs(math.sin(ang * 2.0 + 0.4))
                z = z_waist + (hem_z - z_waist) * tv
                base_r = r_waist_list[c] + (r_hip_list[c] - r_waist_list[c]) * hip_ease
                fl = (flare_x * (math.cos(ang) ** 2) + flare_y * (math.sin(ang) ** 2)) * bell_t
                pl = pleat_amp * bell_t * math.sin(ang * pleat_freq)
                rad_total = base_r + self.base_offset + 0.0004 + 0.0045 * cinch + fl + pl
                p = Vector((rad_total * math.cos(ang), 0.005 + rad_total * math.sin(ang), z))
                p = self.ref.push_outside_body(p, self.base_offset + 0.0005 + 0.0030 * cinch)
                row.append(p)
            grid.append(row)
        self.add_quad_grid(
            grid, closed_u=closed, mat=mat, uv2=uv2, uv2_fn=uv2_fn,
            uv_y_range=(0.0, 1.0), wtag=wtag, double_sided=double_sided, flip_normal=True,
            rolled_lip_mm=self.rolled_lip_mm, lip_inward=True,
        )

    def add_dorsal_cape(
        self,
        z_top: float = 1.31,
        z_bot: float = 0.28,
        width_top: float = 0.16,
        width_bot: float = 0.38,
        y_back_top: float = -0.075,
        y_back_bot: float = -0.24,
        n_u: int = 14,
        n_v: int = 9,
        mat: str = "mat_cloth",
        uv2=(0.0, 0.0),
        uv2_fn=None,
        split_center: bool = False,
        swallowtail_notch: float = 0.0,
        petal_waves: int = 0,
        double_sided: bool = True,
    ):
        """Build a sweeping dorsal cape / mantle / shawl weighted to Cape_L/C/R_01..04."""
        def _build_panel(u_min, u_max, cols):
            tv_list = [r / max(1, n_v - 1) for r in range(n_v)]
            if len(tv_list) >= 3 and (1.0 - tv_list[-2]) > 0.06:
                tv_list.insert(-1, 0.945)
            grid = []
            for tv in tv_list:
                w_cur = width_top + (width_bot - width_top) * (tv ** 1.1)
                row = []
                for c in range(cols):
                    tu = u_min + (u_max - u_min) * (c / max(1, cols - 1))
                    # tu in [-1..+1]
                    x = tu * w_cur
                    # Wrap gently around shoulders near top
                    wrap_y = 0.042 * (1.0 - tv) * (tu * tu)
                    # Curved dorsal C-arc cross-section: arches smoothly OUTWARD (-Y) across center & mid-flanks
                    # so wide mantles NEVER chord-slice across circular ballgown hip swags or lower hems!
                    c_arc_dome = -0.048 * (tv ** 0.75) * (1.0 - 0.65 * (tu * tu))
                    # Gentle outward-only pleat ripple (strictly <= 0.0, never dips inward toward skirt!)
                    fold_y = -0.010 * tv * abs(math.cos(tu * math.pi * 2.0))
                    y = y_back_top + (y_back_bot - y_back_top) * (tv ** 0.92) + wrap_y + c_arc_dome + fold_y
                    z_end = z_bot
                    if swallowtail_notch > 0.0:
                        z_end += swallowtail_notch * (1.0 - abs(tu))
                    if petal_waves > 0:
                        z_end += 0.035 * abs(math.sin(tu * math.pi * petal_waves))
                    z = z_top + (z_end - z_top) * tv
                    p = self.ref.push_outside_body(Vector((x, y, z)), self.base_offset + 0.004)
                    row.append(p)
                grid.append(row)
            self.add_quad_grid(
                grid, closed_u=False, mat=mat, uv2=uv2, uv2_fn=uv2_fn,
                uv_y_range=(0.0, 1.0), wtag=5, double_sided=double_sided,
                rolled_lip_mm=self.rolled_lip_mm, lip_inward=True,
            )

        if split_center:
            _build_panel(-1.0, -0.06, max(5, n_u // 2))
            _build_panel(0.06, 1.0, max(5, n_u // 2))
        else:
            _build_panel(-1.0, 1.0, n_u)

    def add_open_coat_skirt(
        self,
        z_waist: float = 1.00,
        z_hem: float = 0.34,
        open_front_rad: float = 0.36,
        flare: float = 0.16,
        n_u_side: int = 10,
        n_v: int = 7,
        mat: str = "mat_cloth",
        uv2_fn=None,
    ):
        """
        Build open-front flaring coat tails with distinct left front flap (Skirt_F_L/FL),
        right front flap (Skirt_F_R/FR), and split rear tails (Skirt_BL/BR/B_L/B_R).
        """
        # Left coat tail: from front-left (pi/2 + open) around left (pi) to back-left (3*pi/2 - 0.08)
        # Right coat tail: from back-right (-pi/2 + 0.08) around right (0) to front-right (pi/2 - open)
        for side_idx, (a0, a1, wtag_front) in enumerate([
            (math.pi * 0.5 + open_front_rad, math.pi * 1.5 - 0.08, 2),  # Left side
            (-math.pi * 0.5 + 0.08, math.pi * 0.5 - open_front_rad, 3), # Right side
        ]):
            col_angles = [a0 + (a1 - a0) * (c / max(1, n_u_side - 1)) for c in range(n_u_side)]
            r_w = []
            r_h = []
            for ang in col_angles:
                bw = self.ref.torso_ring_radius(z_waist, ang)
                bh = self.ref.torso_ring_radius(0.85, ang)
                rw = Vector((bw.x, bw.y - 0.005)).length
                rh = max(rw + 0.016, Vector((bh.x, bh.y - 0.005)).length + 0.020)
                r_w.append(rw)
                r_h.append(rh)

            tv_list = [r / max(1, n_v - 1) for r in range(n_v)]
            if len(tv_list) >= 3 and (1.0 - tv_list[-2]) > 0.06:
                tv_list.insert(-1, 0.945)
            grid = []
            for tv in tv_list:
                z = z_waist + (z_hem - z_waist) * tv
                hip_t = min(1.0, tv / 0.35)
                hip_ease = hip_t * hip_t * (3.0 - 2.0 * hip_t)
                row = []
                for c, ang in enumerate(col_angles):
                    base_r = r_w[c] + (r_h[c] - r_w[c]) * hip_ease
                    rad_total = base_r + self.base_offset + 0.008 + flare * (tv ** 1.35)
                    p = Vector((rad_total * math.cos(ang), 0.005 + rad_total * math.sin(ang), z))
                    p = self.ref.push_outside_body(p, self.base_offset + 0.004)
                    row.append(p)
                grid.append(row)
            self.add_quad_grid(
                grid, closed_u=False, mat=mat, uv2_fn=uv2_fn,
                uv_y_range=(0.0, 1.0), wtag=wtag_front, double_sided=True,
                rolled_lip_mm=self.rolled_lip_mm, lip_inward=True,
            )

    def add_pauldron(self, side: int, scale: float = 1.0, mat="mat_metal", uv2=(0.0, 0.0), winged: bool = False):
        """Sculpted shoulder pauldron (leather or winged valkyrie plate)."""
        s = self.ref.arm_l_s if side < 0 else self.ref.arm_r_s
        sgn = -1.0 if side < 0 else 1.0
        grid = []
        n_v, n_u = 5, 9
        for r in range(n_v):
            tv = r / (n_v - 1)
            row = []
            for c in range(n_u):
                tu = c / (n_u - 1) - 0.5  # -0.5..+0.5 front-to-back
                ang = tu * math.pi * 0.92
                rx = (0.042 + 0.048 * tv) * scale
                ry = (0.055 + 0.022 * tv) * scale
                dz = (0.042 - 0.072 * (tv ** 1.25)) * scale
                if winged and tv > 0.35:
                    # Swept upward rear wing-tip on outer edge
                    dz += 0.032 * scale * tv * max(0.0, -math.sin(ang))
                p = Vector((
                    s.x + sgn * (rx * math.cos(ang * 0.6)),
                    s.y + ry * math.sin(ang),
                    s.z + dz,
                ))
                p = self.ref.push_outside_body(p, self.base_offset + 0.005)
                row.append(p)
            grid.append(row)
        self.add_quad_grid(
            grid, closed_u=False, mat=mat, uv2=uv2,
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.80 or v < 0.16) else uv2,
            uv_y_range=(0.0, 0.15), wtag=0, double_sided=True,
        )

    def add_leg_tube(self, z_bot: float, z_top: float, side: int, extra_off: float = 0.004,
                     flare_bot: float = 0.0, puff_mid: float = 0.0, n_u: int = 16, n_v: int = 8,
                     mat="mat_cloth", uv2=(0.0, 0.0), uv2_fn=None, uv_y_range=(0.0, 0.35),
                     ruffle_top: float = 0.0, cuff_fold: bool = False):
        """Build a sculpted trouser leg, breech leg, boot shaft, or knee-sock tube."""
        grid = []
        for r in range(n_v):
            tv = r / max(1, n_v - 1)
            z = z_top + (z_bot - z_top) * tv
            lc = self.ref.leg_center(z, side)
            # Sample body radius around leg center
            row = []
            for c in range(n_u):
                ang = (c / n_u) * 2.0 * math.pi
                rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                # Raycast inward toward leg center (clamp inner-leg start so ray never starts past opposite leg!)
                ray_d = min(0.072, max(0.048, abs(lc.x) - 0.002)) if (rad.x * side < -0.15) else 0.15
                orig = lc + rad * ray_d
                hit, nrm, idx, dist = self.ref.bvh.ray_cast(orig, -rad, ray_d)
                if hit is not None and (hit.x * side > -0.008):
                    base_r = (hit - lc).xy.length
                else:
                    base_r = 0.048 + 0.032 * max(0.0, (z - 0.10) / 0.78)
                puff = puff_mid * math.sin(tv * math.pi)
                fl = flare_bot * (tv ** 1.35)
                ruf = ruffle_top * ((1.0 - tv) ** 2.0) * math.sin(ang * 10.0)
                cuff = 0.012 if (cuff_fold and tv < 0.22) else 0.0
                p = Vector((lc.x, lc.y, z)) + rad * (base_r + self.base_offset + extra_off + puff + fl + ruf + cuff)
                p = self.ref.push_outside_body(p, self.base_offset + 0.0012)
                row.append(p)
            grid.append(row)
        lip_leg = self.rolled_lip_mm if (flare_bot >= 0.008 or cuff_fold) else 0.0
        self.add_quad_grid(grid, closed_u=True, mat=mat, uv2=uv2, uv2_fn=uv2_fn, uv_y_range=uv_y_range, wtag=0, flip_normal=True,
                           rolled_lip_mm=lip_leg, lip_inward=False)

    def stamp_and_clamp_side_from(self, v_start_idx: int, side: int, min_midline_gap: float = 0.0036):
        """
        Tag all bmesh vertices added since `v_start_idx` with `side` (-1 Left, +1 Right)
        and enforce `|x| >= min_midline_gap` on the proper side of X=0 so clean_mesh_geometry
        NEVER welds Left and Right footwear across the midline!
        """
        self.has_unilateral_sides = True
        self.bm.verts.ensure_lookup_table()
        sgn = -1.0 if side < 0 else 1.0
        tag_val = -1 if side < 0 else 1
        for vi in range(v_start_idx, len(self.bm.verts)):
            bv = self.bm.verts[vi]
            bv[self.side_tag] = tag_val
            if bv.co.x * sgn < min_midline_gap:
                bv.co.x = sgn * min_midline_gap

    def add_shoe_base(self, side: int, height_z: float = 0.12, heel_h: float = 0.0,
                      mat_upper: str = "mat_cloth", mat_sole: str = "mat_cloth",
                      mary_jane_strap: bool = False, ribbon_laces: bool = False,
                      winged_knee: bool = False, shearling_cuff: bool = False,
                      buckles: int = 0):
        """
        Build a true sculpted contoured anime shoe/boot last (side=-1 left, +1 right):
        - Anatomical almond/rounded-toe contoured outsole + tapered court heel (ZERO box slabs!)
        - Smooth enclosed domed toe-box & vamp bridging cleanly over all 5 toes (ZERO bare toes!)
        - Open curved instep for court pumps/ballet heels, or smooth tubular shaft for boots.
        """
        self.has_unilateral_sides = True
        self.bm.verts.ensure_lookup_table()
        _v_side_start = len(self.bm.verts)
        ref = self.ref
        sgn = -1.0 if side < 0 else 1.0
        a = ref.leg_l_a if side < 0 else ref.leg_r_a

        # Measure real foot bounds on Princess_Body so the contoured last hugs the foot cleanly
        f_verts = [v for v in ref.verts if v.z < 0.075 and v.x * sgn > -0.002]
        if f_verts:
            x_min = min(v.x for v in f_verts)
            x_max = max(v.x for v in f_verts)
            y_heel = min(v.y for v in f_verts) - 0.006
            y_toe = max(v.y for v in f_verts) + 0.010
            cx = 0.5 * (x_min + x_max)
            half_w = 0.5 * (x_max - x_min) + 0.0055
        else:
            cx = a.x
            y_heel, y_toe = -0.068, 0.128
            half_w = 0.039

        # Compute exact foot bounding box from Princess_Body (cx_heel -> cx_fore handles A-pose foot splay!)
        fverts = [v for v in self.ref.verts if v.z < 0.088 and (v.x * side > 0.01)]
        fy_min = min(v.y for v in fverts)
        fy_max = max(v.y for v in fverts)
        fy_mid = 0.5 * (fy_min + fy_max)
        heel_vs = [v for v in fverts if v.y <= fy_mid]
        fore_vs = [v for v in fverts if v.y > fy_mid]
        cx_heel = 0.5 * (min(v.x for v in heel_vs) + max(v.x for v in heel_vs))
        cx_fore = 0.5 * (min(v.x for v in fore_vs) + max(v.x for v in fore_vs))
        half_w_h = 0.5 * (max(v.x for v in heel_vs) - min(v.x for v in heel_vs)) + 0.011
        half_w_f = 0.5 * (max(v.x for v in fore_vs) - min(v.x for v in fore_vs)) + 0.013
        half_w = max(half_w_h, half_w_f)
        cx = 0.5 * (cx_heel + cx_fore)
        y_heel = fy_min - 0.009
        y_toe = fy_max + 0.015
        foot_len = max(0.16, y_toe - y_heel)
        y_mid = 0.5 * (y_heel + y_toe)

        def foot_planform(ang: float, scale_r: float = 1.0):
            """
            Smooth anatomical rounded-almond foot contour with heel-to-forefoot splay tracking:
            ang=pi/2 -> toe (+Y), ang=-pi/2 -> heel (-Y), ang=0/pi -> outer/inner sides.
            """
            sy = math.sin(ang)  # -1 heel .. +1 toe
            cx_a = math.cos(ang)
            t_len = 0.5 * (sy + 1.0)  # 0 heel .. 1 toe
            cx_t = cx_heel + (cx_fore - cx_heel) * t_len
            w_prof = (
                0.80 * math.exp(-((t_len / 0.24) ** 2))
                + 0.72 * math.exp(-(((t_len - 0.38) / 0.18) ** 2))
                + 1.04 * math.exp(-(((t_len - 0.68) / 0.24) ** 2))
                + 0.76 * math.exp(-(((t_len - 0.94) / 0.15) ** 2))
            )
            w_prof = max(0.70, min(1.06, w_prof))
            x = cx_t + cx_a * half_w * w_prof * scale_r
            y = y_mid + sy * (foot_len * 0.5) * scale_r
            return x, y, t_len

        # 1. Contoured rounded-toe outsole (bottom cap + smooth side wall + top welt, Z=-0.003..0.013)
        n_u = 20
        sole_h = 0.013
        sole_grid = []
        for z_ring, sr in [(-0.003, 0.96), (0.004, 1.02), (sole_h, 1.01)]:
            row = []
            for ci in range(n_u):
                ang = (ci / n_u) * 2.0 * math.pi
                px, py, _ = foot_planform(ang, sr)
                row.append(Vector((px, py, z_ring)))
            sole_grid.append(row)
        self.add_quad_grid(sole_grid, closed_u=True, mat=mat_sole, uv2=(1.0, 0.0), uv_y_range=(0.0, 0.0))

        # Bottom sole cap (fan to center, strictly below foot bottom Z=0.000)
        bot_center = self.bm.verts.new(Vector((cx, y_mid, -0.003)))
        bot_center[self.wtag] = 0
        mi_sole = self.mat_idx(mat_sole)
        bot_ring = []
        for ci in range(n_u):
            ang = (ci / n_u) * 2.0 * math.pi
            px, py, _ = foot_planform(ang, 0.96)
            bv = self.bm.verts.new(Vector((px, py, -0.003)))
            bv[self.wtag] = 0
            bot_ring.append(bv)
        for ci in range(n_u):
            self._make_face([bot_center, bot_ring[(ci + 1) % n_u], bot_ring[ci]], [(0.5, 0.0)] * 3, mi_sole, (1.0, 0.0), None)

        # Sculpted tapered court/boot heel block strictly behind/below rear heel (ZERO heel-bone intrusion!)
        if heel_h > 0.005:
            h_grid = []
            h_top = min(sole_h, 0.012)
            for r_i, (zh, sr) in enumerate([(-0.003, 0.72), (0.004, 0.88), (h_top, 0.96)]):
                row = []
                for ci in range(12):
                    ang = (ci / 12) * 2.0 * math.pi
                    hx = cx + math.cos(ang) * (half_w * 0.56 * sr)
                    hy = (y_heel + 0.012) + math.sin(ang) * (0.018 * sr)
                    row.append(Vector((hx, hy, zh)))
                h_grid.append(row)
            self.add_quad_grid(h_grid, closed_u=True, mat=mat_sole, uv2=(0.0, 1.0), uv_y_range=(0.0, 0.0))

        # 2. Smooth enclosed domed toe-box & vamp upper bridging cleanly over all 5 toes (ZERO bare toes!)
        # For pumps (mary_jane_strap=True): rises smoothly over toes (t_len>0.62) & heel counter (t_len<0.32), low scoop at mid-instep!
        # For boots (mary_jane_strap=False): rises cleanly to ankle collar Z=0.105 to meet the tubular boot shaft!
        vamp_rows = 6
        vamp_grid = []
        for r in range(vamp_rows):
            tv = r / (vamp_rows - 1)  # 0 = sole welt .. 1 = upper rim / ankle collar
            row = []
            for ci in range(n_u):
                ang = (ci / n_u) * 2.0 * math.pi
                px_s, py_s, t_len = foot_planform(ang, 1.00)
                if mary_jane_strap:
                    # Low graceful pump scoop at arch, cute enclosed toe-cap & heel counter
                    rim_z = 0.068 - 0.028 * math.exp(-(((t_len - 0.48) / 0.22) ** 2))
                    if t_len > 0.72:
                        # Close domed toe cap smoothly over toes without pulling backward into toe tips
                        shrink = 1.0 - 0.30 * (tv ** 1.6)
                        px = cx + (px_s - cx) * shrink
                        py = py_s + 0.008 * tv
                        pz = sole_h + (0.068 - sole_h) * math.sin(tv * math.pi * 0.5)
                    else:
                        shrink = 1.0 - 0.14 * tv
                        px = cx + (px_s - cx) * shrink
                        py = py_s
                        pz = sole_h + (rim_z - sole_h) * tv
                else:
                    # Closed boot vamp smoothly morphing from foot planform -> round ankle collar at Z=0.105
                    ankle_r = 0.044
                    ax = a.x + math.cos(ang) * ankle_r
                    ay = a.y + math.sin(ang) * ankle_r
                    blend = tv ** 1.35
                    px = px_s * (1.0 - blend) + ax * blend
                    py = py_s * (1.0 - blend) + ay * blend
                    # Toe-box dome height ensures full clearance over all 5 toes
                    dome_z = sole_h + (0.105 - sole_h) * (tv ** 0.85)
                    pz = dome_z
                p = Vector((px, py, pz))
                if mary_jane_strap:
                    p = ref.push_outside_body(p, 0.0135)
                elif tv > 0.12:
                    p = ref.push_outside_body(p, 0.0115)
                row.append(p)
            vamp_grid.append(row)

        def vamp_uv2(co, u, v):
            if v > 0.84:
                return (0.0, 1.0)
            return (0.0, 0.0)

        lip_vamp = self.rolled_lip_mm * 0.80 if (mary_jane_strap or height_z <= 0.13) else 0.0
        self.add_quad_grid(vamp_grid, closed_u=True, mat=mat_upper, uv2_fn=vamp_uv2, uv_y_range=(0.0, 0.0),
                           rolled_lip_mm=lip_vamp, lip_inward=False)

        # Cap the front toe-box top on pumps so zero gap exists above the toes
        if mary_jane_strap:
            toe_pts = [vamp_grid[-1][ci] for ci in range(n_u) if math.sin((ci / n_u) * 2.0 * math.pi) > 0.35]
            if len(toe_pts) >= 3:
                tc = sum(toe_pts, Vector((0, 0, 0))) / len(toe_pts)
                tc = ref.push_outside_body(Vector((tc.x, tc.y + 0.008, tc.z + 0.014)), 0.0100)
                tcv = self.bm.verts.new(tc)
                tcv[self.wtag] = 0
                mi_u = self.mat_idx(mat_upper)
                t_ring = [self.bm.verts.new(p) for p in toe_pts]
                for v in t_ring:
                    v[self.wtag] = 0
                for k in range(len(t_ring) - 1):
                    self._make_face([tcv, t_ring[k], t_ring[k + 1]], [(0.5, 0.0)] * 3, mi_u, (0.0, 0.0), None)

        # 3. Tubular boot shaft from ankle Z=0.095 up to height_z (dense Z-slices conform cleanly to calf belly >= +13.8 mm!)
        if not mary_jane_strap and height_z > 0.11:
            n_sv = 14 if height_z > 0.30 else 8
            self.add_leg_tube(
                0.095, height_z, side, extra_off=0.0042, flare_bot=0.0015,
                n_u=20, n_v=n_sv, mat=mat_upper,
                uv2_fn=lambda co, u, v: (0.0, 1.0) if co.z > (height_z - 0.024) else (0.0, 0.0),
                uv_y_range=(0.0, 0.0),
            )

        # 4. Mary-Jane curved strap + jewel buckle or ballet ankle crisscross ribbons
        if mary_jane_strap:
            strap_grid = []
            for r_s, dy in enumerate([-0.007, 0.007]):
                row = []
                for c_s in range(7):
                    ang = (c_s / 6.0) * math.pi  # 0 (right) -> pi/2 (top) -> pi (left)
                    sx = cx + math.cos(ang) * (half_w * 1.12)
                    sz = 0.052 + math.sin(ang) * 0.032
                    row.append(ref.push_outside_body(Vector((sx, 0.020 + dy, sz)), 0.0135))
                strap_grid.append(row)
            self.add_quad_grid(strap_grid, mat=mat_upper, uv2=(1.0, 0.0), uv_y_range=(0.0, 0.0))
            btn_p = ref.push_outside_body(Vector((cx + sgn * (half_w * 1.14), 0.020, 0.064)), 0.0135)
            self.add_gem_or_button(btn_p, 0.008, 0.008, 0.008, mat="mat_metal", uv2=(0.0, 1.0))

        if ribbon_laces:
            for k in range(3):
                zk = 0.09 + k * ((max(0.16, height_z) - 0.10) / 3.0)
                lc = ref.leg_center(zk, side)
                self.add_box_detail(
                    Vector((lc.x, lc.y + 0.044, zk)),
                    Vector((0.036, 0.009, 0.009)),
                    rot_euler=(0.0, 0.25 if k % 2 == 0 else -0.25, 0.0),
                    mat="mat_cloth", uv2=(0.0, 1.0),
                )
            self.add_ribbon_bow(
                Vector((a.x, a.y + 0.046, min(max(0.12, height_z), 0.15))),
                Vector((0.0, 1.0, 0.0)), scale=0.80, mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.032,
            )

        if shearling_cuff:
            self.add_leg_tube(
                height_z - 0.045, height_z + 0.012, side, extra_off=0.013,
                n_u=14, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.05),
            )

        if buckles > 0:
            for k in range(buckles):
                zk = 0.115 + k * ((max(0.20, height_z) - 0.15) / max(1, buckles))
                lc = ref.leg_center(zk, side)
                self.add_leg_tube(
                    zk - 0.010, zk + 0.010, side, extra_off=0.0085,
                    n_u=14, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.0),
                )
                self.add_box_detail(
                    Vector((lc.x + sgn * 0.049, lc.y + 0.010, zk)),
                    Vector((0.011, 0.020, 0.018)),
                    mat="mat_metal", uv2=(0.0, 1.0),
                )

        if winged_knee:
            k = ref.leg_l_k if side < 0 else ref.leg_r_k
            self.add_gem_or_button(
                Vector((k.x, k.y + 0.062, k.z + 0.01)),
                0.046, 0.024, 0.052, mat="mat_metal", uv2=(0.0, 1.0),
            )
            wing_grid = []
            for r in range(4):
                tv = r / 3.0
                p0 = Vector((k.x + sgn * (0.045 + 0.055 * tv), k.y + 0.020 - 0.045 * tv, k.z + 0.015 + 0.055 * tv))
                p1 = Vector((k.x + sgn * (0.045 + 0.048 * tv), k.y + 0.005 - 0.045 * tv, k.z - 0.020 + 0.035 * tv))
                wing_grid.append([p0, p1])
            self.add_quad_grid(wing_grid, mat="mat_metal", uv2=(0.0, 1.0), uv_y_range=(0.0, 0.0), double_sided=True)
        self.stamp_and_clamp_side_from(_v_side_start, side, 0.0036)

    def finalize_object(self, max_tris: int, decimate: bool = True):
        """
        Convert bmesh to Blender Object, enforce poly budget, and return mesh_obj + wtag array.
        decimate=False: stop with an error instead of thinning out a mesh whose vertices carry rigging marks.
        """
        me = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.normal_update()
        self.bm.to_mesh(me)
        # Preserve wtag, sub_layer_idx & unilateral side_tag per vertex before freeing bm
        wtags = [v[self.wtag] for v in self.bm.verts]
        slayers = [v[self.slayer] for v in self.bm.verts]
        sides = [v[self.side_tag] for v in self.bm.verts]
        self.bm.free()

        # Assign materials in exact order (wire Vertex Color node so Blender 5.3 glTF exports COLOR_0)
        for mname in self.mat_order:
            mat = bpy.data.materials.get(mname)
            if mat is None:
                mat = bpy.data.materials.new(name=mname)
                nt = mat.node_tree
                if nt is not None:
                    bsdf = nt.nodes.get("Principled BSDF")
                    if bsdf is not None:
                        vc_node = nt.nodes.new("ShaderNodeVertexColor")
                        vc_node.layer_name = "Col"
                        nt.links.new(vc_node.outputs["Color"], bsdf.inputs["Base Color"])
            me.materials.append(mat)

        obj = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(obj)

        # Store wtag & slayer as Blender integer vertex attributes BEFORE clean_mesh_geometry/decimation so they ALWAYS survive!
        if len(obj.data.vertices) == len(wtags):
            attr = obj.data.attributes.new(name="wtag_attr", type="INT", domain="POINT")
            attr.data.foreach_set("value", wtags)
        if len(obj.data.vertices) == len(slayers):
            sattr = obj.data.attributes.new(name="slayer_attr", type="INT", domain="POINT")
            sattr.data.foreach_set("value", slayers)
        if len(obj.data.vertices) == len(sides):
            side_attr = obj.data.attributes.new(name="side_attr", type="INT", domain="POINT")
            side_attr.data.foreach_set("value", sides)

        cad.clean_mesh_geometry(obj)

        # Mark UVMap_Palette (UV2) color-region boundary edges as use_seam=True so BudgetDecimate NEVER creates sawtooth color borders!
        if "UVMap_Palette" in obj.data.uv_layers:
            uv2_data = obj.data.uv_layers["UVMap_Palette"].data
            edge_uv2 = {}
            seam_eidxs = set()
            for poly in obj.data.polygons:
                if poly.loop_total < 3:
                    continue
                fc_uv = uv2_data[poly.loop_start].uv
                u2_key = (round(float(fc_uv.x), 2), round(float(fc_uv.y), 2))
                for ek in poly.edge_keys:
                    prev_u2 = edge_uv2.get(ek)
                    if prev_u2 is None:
                        edge_uv2[ek] = u2_key
                    elif prev_u2 != u2_key:
                        seam_eidxs.add(ek)
            if seam_eidxs:
                for edge in obj.data.edges:
                    v0, v1 = edge.vertices[0], edge.vertices[1]
                    ek = (v0, v1) if v0 < v1 else (v1, v0)
                    if ek in seam_eidxs:
                        edge.use_seam = True

        for _ in range(3):
            if cad.count_tris(obj) <= max_tris:
                break
            if not decimate:
                raise RuntimeError(f"{self.name}: {cad.count_tris(obj)} triangles, but only {max_tris} are allowed")
            cad.enforce_tri_budget(obj, int(max_tris * 0.94))

        # Read back wtags & slayers after any cleanup/decimation
        if "wtag_attr" in obj.data.attributes:
            attr = obj.data.attributes["wtag_attr"]
            out_wtags = [0] * len(obj.data.vertices)
            attr.data.foreach_get("value", out_wtags)
            obj.data.attributes.remove(attr)
        else:
            out_wtags = [0] * len(obj.data.vertices)

        if "slayer_attr" in obj.data.attributes:
            sattr = obj.data.attributes["slayer_attr"]
            out_slayers = [0] * len(obj.data.vertices)
            sattr.data.foreach_get("value", out_slayers)
            obj.data.attributes.remove(sattr)
        else:
            out_slayers = [0] * len(obj.data.vertices)
        self.last_slayers = out_slayers

        if "side_attr" in obj.data.attributes:
            side_attr = obj.data.attributes["side_attr"]
            out_sides = [0] * len(obj.data.vertices)
            side_attr.data.foreach_get("value", out_sides)
            obj.data.attributes.remove(side_attr)
        else:
            out_sides = [0] * len(obj.data.vertices)

        # Propagate unilateral side (-1 Left / +1 Right) uniformly per connected component post-Decimate
        # so collapsed vertices never lose their side tag when DECIMATE interpolates INT attributes!
        if self.has_unilateral_sides and len(obj.data.vertices) > 0:
            n_ov = len(obj.data.vertices)
            adj_o = [[] for _ in range(n_ov)]
            for ed_o in obj.data.edges:
                a_o, b_o = ed_o.vertices[0], ed_o.vertices[1]
                adj_o[a_o].append(b_o)
                adj_o[b_o].append(a_o)
            seen_o = [False] * n_ov
            for sv_o in range(n_ov):
                if seen_o[sv_o]:
                    continue
                comp_o = []
                stk_o = [sv_o]
                seen_o[sv_o] = True
                while stk_o:
                    uv_o = stk_o.pop()
                    comp_o.append(uv_o)
                    for nb_o in adj_o[uv_o]:
                        if not seen_o[nb_o]:
                            seen_o[nb_o] = True
                            stk_o.append(nb_o)
                mean_xo = sum(obj.data.vertices[idx_o].co.x for idx_o in comp_o) / max(1, len(comp_o))
                c_side = -1 if mean_xo < 0.0 else 1
                sgn_co = float(c_side)
                for idx_o in comp_o:
                    out_sides[idx_o] = c_side
                    if obj.data.vertices[idx_o].co.x * sgn_co < 0.0025:
                        obj.data.vertices[idx_o].co.x = sgn_co * 0.0025
            obj.data.update()

        self.last_sides = out_sides

        return obj, out_wtags


# =============================================================================
# 99-BONE SKINNING + 14 MORPH TRANSFER + TUCK SHAPE KEYS + GLB EXPORT
# =============================================================================

def assign_99bone_skinning(obj, arm_obj, ref: PrincessRef, wtags, z_waist: float = 0.96, z_skirt_bot: float = 0.34,
                           z_cape_top: float = 1.30, z_cape_bot: float = 0.28):
    """
    Bind `obj` to `arm_obj` (exact 99 bones) using:
      - wtag==0: KDTree k=4 inverse-distance weighted transfer from Princess_Body
      - wtag in {1,2,3,4,6}: 32-bone radial split-skirt cage (with waist pinned to Hips/Spine)
      - wtag==5: 12-bone dorsal cape cage (with shoulders pinned to UpperChest)
    """
    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    vg_map = {}
    for bn in ref.bone_names:
        vg_map[bn] = obj.vertex_groups.new(name=bn)

    me = obj.data
    for vi, v in enumerate(me.vertices):
        co = v.co
        wt = wtags[vi] if vi < len(wtags) else 0
        weights = {}

        if wt == 0:
            # Transfer exact humanoid bone weights from Princess_Body (guard separated legs/crotch z < 0.860 against cross-midline bleed!)
            raw_hits = ref.kd.find_n(co, 12)
            if co.z < 0.860 and abs(co.x) > 0.0015:
                same_leg = [h for h in raw_hits if ref.verts[h[1]].x * co.x >= -0.0002]
                hits = same_leg[:4] if len(same_leg) >= 2 else raw_hits[:4]
            else:
                hits = raw_hits[:4]
            acc = {}
            tot_inv = 0.0
            for _, b_idx, dist in hits:
                inv = 1.0 / (dist + 1e-4)
                tot_inv += inv
                for bn, bw in ref.vert_weights[b_idx]:
                    acc[bn] = acc.get(bn, 0.0) + bw * inv
            top = sorted(acc.items(), key=lambda x: -x[1])[:4]
            s = sum(w for _, w in top)
            if s > 1e-6:
                for bn, w in top:
                    weights[bn] = w / s
            else:
                weights["Hips"] = 1.0

        elif wt in (1, 2, 3, 4, 6):
            # 32-bone 8-way radial split-skirt cage
            t_len = max(0.0, min(1.0, (z_waist - co.z) / max(0.08, z_waist - z_skirt_bot)))
            if t_len < 0.12:
                # Waistband pinned cleanly to Hips / Spine
                hip_w = 1.0 - (t_len / 0.12) * 0.45
                weights["Hips"] = hip_w
                rem = 1.0 - hip_w
            else:
                rem = 1.0

            if wt == 6:
                chain_pool = [("Skirt_FR", math.radians(30.0)), ("Skirt_F_R", math.radians(70.0))]
            elif wt == 2:
                # Open left coat flap: front-left + back-left
                chain_pool = [c for c in SKIRT_CHAINS if c[0].endswith("_L") or c[0] in ("Skirt_FL", "Skirt_BL")]
            elif wt == 3:
                # Open right coat flap: front-right + back-right
                chain_pool = [c for c in SKIRT_CHAINS if c[0].endswith("_R") or c[0] in ("Skirt_FR", "Skirt_BR")]
            else:
                chain_pool = SKIRT_CHAINS

            ang = math.atan2(co.y, co.x)
            # Soft angular interpolation across nearest 2 radial chains
            chain_scores = []
            for cname, cang in chain_pool:
                da = abs((ang - cang + math.pi) % (2.0 * math.pi) - math.pi)
                chain_scores.append((cname, math.exp(-((da / 0.65) ** 2))))
            chain_scores.sort(key=lambda x: -x[1])
            chosen = chain_scores[:2]
            csum = sum(sc for _, sc in chosen) or 1.0

            # Vertical segment index along _01.._04
            seg_f = t_len * 3.0
            i0 = max(0, min(3, int(math.floor(seg_f))))
            i1 = min(3, i0 + 1)
            frac = seg_f - i0
            for cname, sc in chosen:
                cw = (sc / csum) * rem
                b0 = f"{cname}_{i0 + 1:02d}"
                b1 = f"{cname}_{i1 + 1:02d}"
                weights[b0] = weights.get(b0, 0.0) + cw * (1.0 - frac)
                weights[b1] = weights.get(b1, 0.0) + cw * frac

        elif wt == 7:
            # Pose-safe off-shoulder flounce: smoothly blends UpperChest (center |x|<=0.095)
            # into LeftUpperArm / RightUpperArm (lateral |x|>=0.125) so arms lowering 24 deg never clip!
            arm_w = max(0.0, min(1.0, (abs(co.x) - 0.090) / 0.045))
            arm_bn = "LeftUpperArm" if co.x < 0.0 else "RightUpperArm"
            sh_bn = "LeftShoulder" if co.x < 0.0 else "RightShoulder"
            if arm_w <= 0.01:
                weights["UpperChest"] = 1.0
            else:
                weights["UpperChest"] = (1.0 - arm_w) * 0.78
                weights[sh_bn] = 0.22 * (1.0 - arm_w) + 0.18 * arm_w
                weights[arm_bn] = 0.82 * arm_w

        elif wt == 8:
            # Strict torso-only barycentric skinning (strips arm bone bleed on side-bodice/corset under armpit!)
            loc, _, fidx, _ = ref.bvh.find_nearest(co)
            if loc is not None and fidx is not None and fidx < len(ref.tris):
                i0, i1, i2 = ref.tris[fidx]
                bw0, bw1, bw2 = _barycentric_weights(loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
                acc = {}
                for b_idx, bary in ((i0, bw0), (i1, bw1), (i2, bw2)):
                    for bn, w in ref.vert_weights[b_idx]:
                        if "UpperArm" in bn or "LowerArm" in bn or "Hand" in bn:
                            bn = "UpperChest"
                        acc[bn] = acc.get(bn, 0.0) + w * bary
                top = sorted(acc.items(), key=lambda x: -x[1])[:4]
                s = sum(w for _, w in top)
                if s > 1e-6:
                    for bn, w in top:
                        weights[bn] = w / s
                else:
                    weights["UpperChest"] = 1.0
            else:
                weights["UpperChest"] = 1.0

        elif wt == 5:
            # 12-bone dorsal cape cage (Cape_L_01..04, Cape_C_01..04, Cape_R_01..04)
            t_len = max(0.0, min(1.0, (z_cape_top - co.z) / max(0.10, z_cape_top - z_cape_bot)))
            if t_len < 0.14:
                pin_w = 1.0 - (t_len / 0.14) * 0.55
                weights["UpperChest"] = pin_w
                rem = 1.0 - pin_w
            else:
                rem = 1.0

            # Horizontal blend across Cape_L (-0.14), Cape_C (0.0), Cape_R (+0.14)
            cscores = [(cn, math.exp(-(((co.x - cx) / 0.13) ** 2))) for cn, cx in CAPE_CHAINS]
            cscores.sort(key=lambda x: -x[1])
            chosen = cscores[:2]
            csum = sum(sc for _, sc in chosen) or 1.0
            seg_f = t_len * 3.0
            i0 = max(0, min(3, int(math.floor(seg_f))))
            i1 = min(3, i0 + 1)
            frac = seg_f - i0
            for cname, sc in chosen:
                cw = (sc / csum) * rem
                b0 = f"{cname}_{i0 + 1:02d}"
                b1 = f"{cname}_{i1 + 1:02d}"
                weights[b0] = weights.get(b0, 0.0) + cw * (1.0 - frac)
                weights[b1] = weights.get(b1, 0.0) + cw * frac

        # Keep top 4 weights & normalize strictly to 1.0
        top4 = sorted(weights.items(), key=lambda x: -x[1])[:4]
        tot = sum(w for _, w in top4)
        if tot > 1e-6:
            for bn, w in top4:
                vg_map[bn].add([vi], w / tot, "REPLACE")
        else:
            vg_map["Hips"].add([vi], 1.0, "REPLACE")


_ESCAPE_DIRS = tuple(
    Vector((dx, dy, dz)).normalized()
    for dx in (-1.0, 0.0, 1.0)
    for dy in (-1.0, 0.0, 1.0)
    for dz in (-1.0, 0.0, 1.0)
    if (dx != 0.0 or dy != 0.0 or dz != 0.0)
)

_ESCAPE_RADII = (
    0.0008, 0.0015, 0.0025, 0.0040, 0.0060, 0.0085,
    0.0120, 0.0160, 0.0220, 0.0300, 0.0400, 0.0550, 0.0750,
)


_JITTER_OFFSETS = (
    Vector((0.0, 0.0, 0.0)),
    Vector((2e-6, 0.0, 0.0)),
    Vector((-2e-6, 0.0, 0.0)),
    Vector((0.0, 2e-6, 0.0)),
    Vector((0.0, -2e-6, 0.0)),
    Vector((0.0, 0.0, 2e-6)),
    Vector((0.0, 0.0, -2e-6)),
    Vector((0.0004, 0.0, 0.0)),
    Vector((-0.0004, 0.0, 0.0)),
    Vector((0.0, 0.0004, 0.0)),
    Vector((0.0, -0.0004, 0.0)),
    Vector((0.0, 0.0, 0.0004)),
    Vector((0.0, 0.0, -0.0004)),
    Vector((0.0003, 0.0003, 0.0003)),
    Vector((0.0003, 0.0003, -0.0003)),
    Vector((0.0003, -0.0003, 0.0003)),
    Vector((0.0003, -0.0003, -0.0003)),
    Vector((-0.0003, 0.0003, 0.0003)),
    Vector((-0.0003, 0.0003, -0.0003)),
    Vector((-0.0003, -0.0003, 0.0003)),
    Vector((-0.0003, -0.0003, -0.0003)),
)


def _min_signed_ball(bvh, p: Vector) -> float:
    """Minimum signed distance across p and a safety ball (eliminates medial-axis float32 flips)."""
    scale = 0.75 if abs(p.x) > 0.50 else 1.0
    min_s = 1e9
    for off in _JITTER_OFFSETS:
        q = p + off * scale
        loc, norm, _, _ = bvh.find_nearest(q)
        if loc is not None:
            s = (q - loc).dot(norm)
            if s < min_s:
                min_s = s
    if abs(p.x) <= 0.50:
        for r_ex in (0.0007, -0.0007):
            for ax in (Vector((r_ex, 0.0, 0.0)), Vector((0.0, r_ex, 0.0)), Vector((0.0, 0.0, r_ex))):
                q = p + ax
                loc, norm, _, _ = bvh.find_nearest(q)
                if loc is not None:
                    s = (q - loc).dot(norm)
                    if s < min_s:
                        min_s = s
    return min_s


def _escape_bvh_crease(bvh, p_in: Vector, target_clear: float) -> Vector:
    """Push point p_in outside bvh with iterative normal pushout + minimum-distance 26-dir crease escape."""
    p = p_in.copy()
    for it in range(6):
        loc, norm, _, _ = bvh.find_nearest(p)
        if loc is None:
            return p
        signed = (p - loc).dot(norm)
        if signed >= target_clear - 1e-5 and _min_signed_ball(bvh, p) >= 0.0001:
            return p
        if it < 3:
            p = loc + norm * (target_clear + 0.0002)
        else:
            p = p + norm * (max(0.0006, target_clear - signed) * 0.55)

    # If p or its ±0.4 mm safety ball penetrates (< +0.1 mm): find shortest-distance escape out of crease
    if _min_signed_ball(bvh, p) < 0.0001:
        for base_pt in (p_in, p):
            for r in _ESCAPE_RADII:
                best_p = None
                best_s = -1e9
                for d in _ESCAPE_DIRS:
                    cand = base_pt + d * r
                    cs = _min_signed_ball(bvh, cand)
                    if cs >= 0.0002 and cs > best_s:
                        best_s = cs
                        best_p = cand
                if best_p is not None:
                    return best_p
    return p


def compute_patch_coherent_fold_clearance(
    pos_arr: np.ndarray,
    bvh: BVHTree,
    min_clear: float,
    wtags=None,
    slayers=None,
    cell_m: float = 0.040,
    reach_m: float = 0.056,
    z_min: float = -0.05,
    z_max: float = 1.46,
) -> np.ndarray:
    """
    Phase C1 (Alt C1): 40 mm Spatial-Hash Patch-Coherent foldClearance Lift
    Adapted from MIT-licensed azakhary/humanoit (src/clothing/fold-clearance.js, Copyright (c) Avetis Zakharyan).
    Lifts local pleated/ruffled cloth neighborhoods coherently along a cubic radial kernel (1 - r^2/R^2)^2
    BEFORE residual closest-point BVH snapping so pleat valleys are never crushed flat against outer pleat ridges.
    """
    n_v = len(pos_arr)
    lifts = np.zeros((n_v, 3), dtype=np.float32)
    if n_v == 0:
        return lifts

    eligible = np.zeros(n_v, dtype=bool)
    for i in range(n_v):
        z_v = float(pos_arr[i, 2])
        if z_v < z_min or z_v > z_max or abs(float(pos_arr[i, 0])) > 0.45:
            continue
        sl = slayers[i] if (slayers is not None and i < len(slayers)) else 0
        if sl == 5:
            continue
        wt = wtags[i] if (wtags is not None and i < len(wtags)) else 0
        if wt != 0 or (1 <= sl <= 4):
            eligible[i] = True

    if not np.any(eligible):
        return lifts

    # Hash deep fold penetrations into 40 mm spatial cells (retaining strongest anchor per 20 mm sub-cell)
    sub_buckets = {}
    v_norms = np.zeros((n_v, 3), dtype=np.float32)
    for i in np.nonzero(eligible)[0]:
        p_v = Vector((float(pos_arr[i, 0]), float(pos_arr[i, 1]), float(pos_arr[i, 2])))
        loc, nrm, _, _ = bvh.find_nearest(p_v)
        if loc is None:
            continue
        v_norms[i] = (nrm.x, nrm.y, nrm.z)
        sd = (p_v - loc).dot(nrm)
        need = min(min_clear - sd, 0.022)
        if need > 1e-4:
            sub_k = (int(math.floor(p_v.x / 0.020)), int(math.floor(p_v.y / 0.020)), int(math.floor(p_v.z / 0.020)))
            prev = sub_buckets.get(sub_k)
            if prev is None or need > prev[2]:
                sub_buckets[sub_k] = (p_v, nrm.copy(), need)

    if not sub_buckets:
        return lifts

    grid = {}
    for p_a, n_a, need_a in sub_buckets.values():
        ck = (int(math.floor(p_a.x / cell_m)), int(math.floor(p_a.y / cell_m)), int(math.floor(p_a.z / cell_m)))
        grid.setdefault(ck, []).append((p_a, n_a, need_a))

    r2_max = reach_m * reach_m
    cell_span = max(1, int(math.ceil(reach_m / cell_m)))
    for j in np.nonzero(eligible)[0]:
        px, py, pz = float(pos_arr[j, 0]), float(pos_arr[j, 1]), float(pos_arr[j, 2])
        nj = Vector((float(v_norms[j, 0]), float(v_norms[j, 1]), float(v_norms[j, 2])))
        if nj.length_squared < 1e-6:
            continue
        cx, cy, cz = int(math.floor(px / cell_m)), int(math.floor(py / cell_m)), int(math.floor(pz / cell_m))
        w_sum = 0.0
        max_eff = 0.0
        acc_dir = Vector((0.0, 0.0, 0.0))
        for dx in range(-cell_span, cell_span + 1):
            for dy in range(-cell_span, cell_span + 1):
                for dz in range(-cell_span, cell_span + 1):
                    anchors = grid.get((cx + dx, cy + dy, cz + dz))
                    if not anchors:
                        continue
                    for p_a, n_a, need_a in anchors:
                        ddx, ddy, ddz = px - p_a.x, py - p_a.y, pz - p_a.z
                        d2 = ddx * ddx + ddy * ddy + ddz * ddz
                        if d2 >= r2_max:
                            continue
                        ndot = n_a.dot(nj)
                        if ndot <= 0.15:
                            continue
                        fall = 1.0 - (d2 / r2_max)
                        w = (fall * fall) * ndot
                        w_sum += w
                        acc_dir += n_a * (need_a * w)
                        if need_a * fall > max_eff:
                            max_eff = need_a * fall
        if w_sum > 1e-5 and max_eff > 1e-5:
            mean_v = acc_dir / w_sum
            ml = mean_v.length
            if ml > 1e-6:
                # Blend weighted mean direction with peak local envelope so pleat crests rise coherently with valleys
                target_mag = min(max_eff, ml * 0.65 + max_eff * 0.35)
                out_v = (mean_v / ml) * target_mag
                lifts[j] = (out_v.x, out_v.y, out_v.z)
    return lifts


def enforce_body_bvh_clearance(ref: PrincessRef, obj, min_clear: float, wtags=None, slayers=None, sides=None):
    """
    Phase C1 Patch-Coherent foldClearance + Iterative Welded Body BVH Outward Pushout Pass (post-decimation):
    Lifts pleated/ruffled cloth patches coherently across 40 mm spatial cells first, then guarantees every
    garment vertex sits strictly outside Princess_Body by at least `min_clear` meters.
    """
    me = obj.data
    n_v = len(me.vertices)
    if n_v > 0 and (wtags is not None or slayers is not None):
        pos0 = np.array([v.co[:] for v in me.vertices], dtype=np.float32)
        patch_lifts = compute_patch_coherent_fold_clearance(
            pos0, ref.bvh, min_clear, wtags=wtags, slayers=slayers, z_min=-0.05, z_max=1.42
        )
        if np.any(patch_lifts != 0.0):
            for i in range(n_v):
                if patch_lifts[i, 0] != 0.0 or patch_lifts[i, 1] != 0.0 or patch_lifts[i, 2] != 0.0:
                    me.vertices[i].co += Vector((float(patch_lifts[i, 0]), float(patch_lifts[i, 1]), float(patch_lifts[i, 2])))
    for _pass in range(2):
        for vi, v in enumerate(me.vertices):
            if v.co.z < -0.05 or v.co.z > 1.42:
                continue
            local_clear = min(min_clear, 0.0006) if abs(v.co.x) > 0.50 else min_clear
            p32 = Vector((float(np.float32(v.co.x)), float(np.float32(v.co.y)), float(np.float32(v.co.z))))
            if _pass == 1:
                loc, nrm, _, _ = ref.bvh.find_nearest(p32)
                if loc is None or (p32 - loc).dot(nrm) >= 0.0:
                    continue
            v.co = _escape_bvh_crease(ref.bvh, p32, local_clear)
            if sides is not None and vi < len(sides) and sides[vi] != 0:
                sgn_s = -1.0 if sides[vi] < 0 else 1.0
                if v.co.x * sgn_s < 0.0022:
                    v.co.x = sgn_s * 0.0022
                    loc_s, nrm_s, _, _ = ref.bvh.find_nearest(v.co)
                    if loc_s is not None and (v.co - loc_s).dot(nrm_s) < 0.0015:
                        yz_dir = Vector((0.0, nrm_s.y, nrm_s.z))
                        if yz_dir.length > 1e-4:
                            yz_dir.normalize()
                            need_s = 0.0020 - (v.co - loc_s).dot(nrm_s)
                            v.co += yz_dir * max(0.0015, need_s / max(0.35, yz_dir.dot(nrm_s)))
    me.update()


def _barycentric_weights(p: Vector, a: Vector, b: Vector, c: Vector):
    """Compute clamped barycentric weights of point p projected onto triangle (a, b, c)."""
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
    v = (d11 * d20 - d01 * d21) / denom
    w = (d00 * d21 - d01 * d20) / denom
    u = 1.0 - v - w
    u = max(0.0, min(1.0, u))
    v = max(0.0, min(1.0, v))
    w = max(0.0, min(1.0, w))
    s = u + v + w
    if s < 1e-8:
        return (1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)
    return (u / s, v / s, w / s)


def transfer_morphs_and_tucks(
    obj,
    ref: PrincessRef,
    min_clear: float = 0.0030,
    add_tuck_torso: bool = False,
    add_tuck_sleeves: bool = False,
    add_tuck_lower_cuff: bool = False,
    slayers=None,
    wtags=None,
    sides=None,
):
    """
    Transfer all 14 Body+Height Shape Keys via Option P3 Anchor-Locked Harmonic Radial Projection
    + strictly monotonic tier & sub-layer outward amplification + stacked-extreme BVH corrective pushout,
    plus MaxStacked-proof corrective Tuck_* Shape Keys with strict concentric clearance margins.
    """
    me = obj.data
    n_v = len(me.vertices)
    base_co = np.array([v.co[:] for v in me.vertices], dtype=np.float32)

    # Precompute Anchor-Locked closest body triangle barycentric weights + outward body normals:
    # For torso/pelvis/skirt vertices, cast radially inward toward spine/pelvis centerline FIRST so
    # EVERY concentric garment tier & sub-layer at the same (z, theta) hits the EXACT SAME body triangle!
    tri_idx = np.zeros((n_v, 3), dtype=np.int32)
    tri_w = np.zeros((n_v, 3), dtype=np.float32)
    body_nrm = np.zeros((n_v, 3), dtype=np.float32)
    for i in range(n_v):
        p = me.vertices[i].co
        loc, norm, fidx = None, None, None
        wt_i = wtags[i] if (wtags is not None and i < len(wtags)) else 0
        if abs(p.x) < 0.36 and (0.85 <= p.z <= 1.38 or (0.72 <= p.z < 0.85 and wt_i != 0)):
            yc = 0.015 if p.z > 0.85 else 0.005
            center = Vector((0.0, yc, p.z))
            rad_v = p - center
            r_len = rad_v.length
            if r_len > 0.015:
                ray_d = -rad_v / r_len
                h_loc, h_nrm, h_idx, _ = ref.bvh.ray_cast(p, ray_d, r_len + 0.08)
                if h_loc is not None and h_idx is not None and h_idx < len(ref.tris):
                    if abs(h_loc.x) < 0.22 and h_nrm.dot(-ray_d) > 0.10:
                        loc, norm, fidx = h_loc, h_nrm, h_idx
        if loc is None and wt_i == 0 and 0.695 <= p.z <= 0.895 and p.y < -0.034 and abs(p.x) < 0.054:
            # Map bridged rear-glute-cleft vertices to the outer glute cheek so they inherit full -Y Body_Glute_Volume expansion!
            probe_x = math.copysign(0.050, p.x if abs(p.x) > 1e-4 else 1.0)
            loc, norm, fidx, _ = ref.bvh.find_nearest(Vector((probe_x, p.y, p.z)))
        if loc is None:
            loc, norm, fidx, _ = ref.bvh.find_nearest(p)
            side_req = sides[i] if (sides is not None and i < len(sides)) else 0
            if side_req != 0 and loc is not None and (loc.x * side_req < 0.0005):
                loc, norm, fidx = None, None, None
            elif wt_i == 0 and p.z < 0.860 and abs(p.x) > 0.0015 and loc is not None and (loc.x * p.x < -0.0002):
                loc, norm, fidx = None, None, None
        if loc is not None and fidx is not None and fidx < len(ref.tris):
            i0, i1, i2 = ref.tris[fidx]
            w0, w1, w2 = _barycentric_weights(loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
            tri_idx[i] = (i0, i1, i2)
            tri_w[i] = (w0, w1, w2)
            body_nrm[i] = norm[:]
        else:
            raw_kd = ref.kd.find_n(p, 16)
            side_req = sides[i] if (sides is not None and i < len(sides)) else 0
            if side_req != 0:
                same_kd = [h for h in raw_kd if ref.verts[h[1]].x * side_req > 0.0005]
                hits = same_kd[:3] if len(same_kd) >= 3 else raw_kd[:3]
            elif wt_i == 0 and p.z < 0.860 and abs(p.x) > 0.0015:
                same_kd = [h for h in raw_kd if ref.verts[h[1]].x * p.x >= -0.0002]
                hits = same_kd[:3] if len(same_kd) >= 3 else raw_kd[:3]
            else:
                hits = raw_kd[:3]
            for j, (_, bi, _) in enumerate(hits):
                tri_idx[i, j] = bi
            tri_w[i] = (0.5, 0.3, 0.2)
            body_nrm[i] = ref.normals[tri_idx[i, 0]][:]

    obj.shape_key_add(name="Basis", from_mix=False)

    # Compute 14 morph delta arrays with strictly monotonic tier-scaled + sub-layer outward amplification:
    # Guarantees LEGWEAR < INNER_TOP < GLOVES/BOTTOM < MID_TOP/SHOES < OUTER_COAT at every morph slider value!
    if min_clear <= 0.0025:
        base_amp_k, base_amp_b = 0.015, 0.0001   # LEGWEAR
    elif min_clear <= 0.0042:
        base_amp_k, base_amp_b = 0.030, 0.0003   # INNER_TOP
    elif min_clear <= 0.0060:
        base_amp_k, base_amp_b = 0.075, 0.0007   # GLOVES / BOTTOM
    elif min_clear <= 0.0105:
        base_amp_k, base_amp_b = 0.165, 0.0018   # MID_TOP / SHOES
    else:
        base_amp_k, base_amp_b = 0.240, 0.0028   # OUTER_COAT

    if slayers is not None and len(slayers) == n_v:
        sl_arr = np.array(slayers, dtype=np.float32)
        amp_k_arr = base_amp_k + sl_arr * 0.010
        amp_b_arr = base_amp_b + sl_arr * 0.00025
    else:
        amp_k_arr = np.full(n_v, base_amp_k, dtype=np.float32)
        amp_b_arr = np.full(n_v, base_amp_b, dtype=np.float32)

    garment_deltas = {}
    for mname in BODY_HEIGHT_MORPHS:
        b_deltas = ref.morph_deltas[mname]
        g_deltas = np.einsum("ij,ijk->ik", tri_w, b_deltas[tri_idx])
        dn = np.einsum("ij,ij->i", g_deltas, body_nrm)
        pos_mask = dn > 1e-5
        if np.any(pos_mask):
            amp = (dn[pos_mask] * amp_k_arr[pos_mask] + amp_b_arr[pos_mask])[:, None]
            g_deltas[pos_mask] += body_nrm[pos_mask] * amp
        garment_deltas[mname] = g_deltas

    # For outer skirt/swag/petticoat layers (slayer >= 1), prevent outward-expansion body morphs from
    # pulling front-hip vertices medially INWARD into the inner-thigh/groin crease (eliminates front-hip tearing!)
    if slayers is not None and len(slayers) == n_v:
        outward_morphs = ("Body_Fat_Mass", "Body_Muscle_Mass", "Body_Frame_Stocky",
                          "Body_Hip_Width", "Body_Glute_Volume", "Body_Thigh_Fullness")
        for i in range(n_v):
            if 1 <= slayers[i] <= 4 and 0.55 <= base_co[i, 2] <= 0.92:
                rx = float(base_co[i, 0])
                ry = float(base_co[i, 1]) - 0.005
                rl = math.hypot(rx, ry)
                if rl > 0.04:
                    ux, uy = rx / rl, ry / rl
                    for mname in outward_morphs:
                        dx, dy = float(garment_deltas[mname][i, 0]), float(garment_deltas[mname][i, 1])
                        r_dot = dx * ux + dy * uy
                        if r_dot < 0.0:
                            garment_deltas[mname][i, 0] -= r_dot * ux
                            garment_deltas[mname][i, 1] -= r_dot * uy

    # Rigidify connected slayer=5 3D ornaments (hip/bustle bows & roses) so adjacent petals NEVER tear across body creases!
    if slayers is not None and len(slayers) == n_v and any(s == 5 for s in slayers):
        adj5 = {i: [] for i in range(n_v) if slayers[i] == 5}
        for e in me.edges:
            a, b = e.vertices[0], e.vertices[1]
            if a in adj5 and b in adj5:
                adj5[a].append(b)
                adj5[b].append(a)
        seen5 = set()
        comps5 = []
        for start in adj5:
            if start in seen5:
                continue
            comp = []
            stack = [start]
            seen5.add(start)
            while stack:
                u = stack.pop()
                comp.append(u)
                for w in adj5[u]:
                    if w not in seen5:
                        seen5.add(w)
                        stack.append(w)
            comps5.append(comp)
        for comp in comps5:
            c_idx = np.array(comp, dtype=np.int32)
            for mname in BODY_HEIGHT_MORPHS:
                mean_d = garment_deltas[mname][c_idx].mean(axis=0)
                garment_deltas[mname][c_idx] = mean_d
            # Rigidly clear the whole bow component outside extreme_bvh (zero per-vertex tearing!)
            ext_comp = base_co[c_idx].copy()
            for em in EXTREME_STACK_MORPHS:
                ext_comp += garment_deltas[em][c_idx]
            max_need = 0.0
            out_dir = Vector((0.0, 0.0, 0.0))
            for row_p in ext_comp:
                pe = Vector((float(row_p[0]), float(row_p[1]), float(row_p[2])))
                loc_e, nrm_e, _, _ = ref.extreme_bvh.find_nearest(pe)
                if loc_e is not None:
                    sd_e = (pe - loc_e).dot(nrm_e)
                    if sd_e < 0.0040:
                        need = 0.0045 - sd_e
                        if need > max_need:
                            max_need = need
                            out_dir = nrm_e.copy()
            if max_need > 1e-4:
                garment_deltas["Body_Frame_Stocky"][c_idx] += np.array((out_dir * max_need)[:], dtype=np.float32)

    # Fat=1 + Bust=1 body BVH corrective pass (preserves exact 7-tier concentric radii under Fat=1!)
    fb_clear = max(0.0018, min_clear * 0.92)
    for _pass in range(2):
        fb_pos = base_co.copy()
        for fm in FAT_BUST_MORPHS:
            fb_pos += garment_deltas[fm]
        for i in range(n_v):
            if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.42 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
                continue
            local_fb_clear = min(fb_clear, 0.0006) if abs(base_co[i, 0]) > 0.50 else fb_clear
            pf_orig = Vector((float(fb_pos[i, 0]), float(fb_pos[i, 1]), float(fb_pos[i, 2])))
            if _pass == 1:
                loc_f, nrm_f, _, _ = ref.fat_bust_bvh.find_nearest(pf_orig)
                if loc_f is None or (pf_orig - loc_f).dot(nrm_f) >= 0.0:
                    continue
            pf = _escape_bvh_crease(ref.fat_bust_bvh, pf_orig, local_fb_clear)
            if (pf - pf_orig).length > 1e-6:
                push_np = np.array((pf - pf_orig)[:], dtype=np.float32)
                mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[fm][i]))) for fm in FAT_BUST_MORPHS], dtype=np.float32)
                mags /= mags.sum()
                for j, fm in enumerate(FAT_BUST_MORPHS):
                    garment_deltas[fm][i] += push_np * mags[j]

    # Tall_Slender_1.78m body BVH corrective pass (Height_Tall=1.0 + Body_Frame_Slender=1.0)
    # Runs BEFORE Athletic_Curvy (which uses Height_Tall=0.20) so Height_Tall is finalized first!
    ts_clear = max(0.0040, min_clear * 1.05)
    for _pass in range(3):
        ts_pos = base_co.copy()
        for tm in TALL_SLENDER_MORPHS:
            ts_pos += garment_deltas[tm]
        for i in range(n_v):
            if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.56 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
                continue
            local_ts_clear = min(ts_clear, 0.0006) if abs(base_co[i, 0]) > 0.50 else ts_clear
            pt_orig = Vector((float(ts_pos[i, 0]), float(ts_pos[i, 1]), float(ts_pos[i, 2])))
            if _pass == 0 and min_clear >= 0.0094 and base_co[i, 2] < 0.030 and abs(base_co[i, 0]) < 0.042:
                # Push pump inner-sole arch strictly downward (-Z) & slightly outward on Tall_Slender, never inward toward x=0
                garment_deltas["Height_Tall"][i, 2] -= 0.0140
                garment_deltas["Height_Tall"][i, 0] += (-0.0030 if base_co[i, 0] < 0.0 else 0.0030)
                continue
            if _pass > 0:
                if _min_signed_ball(ref.tall_slender_bvh, pt_orig) >= 0.0002:
                    continue
            pt = _escape_bvh_crease(ref.tall_slender_bvh, pt_orig, local_ts_clear)
            if (pt - pt_orig).length > 1e-6:
                push_np = np.array((pt - pt_orig)[:], dtype=np.float32)
                mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[tm][i]))) for tm in TALL_SLENDER_MORPHS], dtype=np.float32)
                mags /= mags.sum()
                for j, tm in enumerate(TALL_SLENDER_MORPHS):
                    garment_deltas[tm][i] += push_np * mags[j]

    # Athletic_Curvy body BVH corrective pass (high Muscle/Bust/Hip/Glute/Thigh=0.85, low Fat/Stocky=0.35)
    # Phase C1 (Alt C1): Apply 40 mm spatial-hash patch-coherent foldClearance first so curvy hip/bust pleats keep valley depth!
    ac_clear = max(0.0028, min_clear * 0.95)
    ac_targets = ["Body_Muscle_Mass", "Body_Hip_Width", "Body_Glute_Volume", "Body_Thigh_Fullness"]
    ac_pos0 = base_co.copy()
    for am, aw in ATHLETIC_CURVY_MORPHS.items():
        ac_pos0 += garment_deltas[am] * aw
    ac_patch = compute_patch_coherent_fold_clearance(
        ac_pos0, ref.athletic_curvy_bvh, ac_clear, wtags=wtags, slayers=slayers, z_min=-0.05, z_max=1.48
    )
    if np.any(ac_patch != 0.0):
        for i in np.nonzero(np.linalg.norm(ac_patch, axis=1) > 1e-6)[0]:
            mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[tm][i]))) for tm in ac_targets], dtype=np.float32)
            mags /= mags.sum()
            for j, tm in enumerate(ac_targets):
                garment_deltas[tm][i] += (ac_patch[i] * mags[j]) / 0.85

    for _pass in range(3):
        ac_pos = base_co.copy()
        for am, aw in ATHLETIC_CURVY_MORPHS.items():
            ac_pos += garment_deltas[am] * aw
        for i in range(n_v):
            if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.48 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
                continue
            local_ac_clear = min(ac_clear, 0.0008) if abs(base_co[i, 0]) > 0.50 else ac_clear
            pa_orig = Vector((float(ac_pos[i, 0]), float(ac_pos[i, 1]), float(ac_pos[i, 2])))
            if _pass > 0 and _min_signed_ball(ref.athletic_curvy_bvh, pa_orig) >= 0.0002:
                continue
            pa = _escape_bvh_crease(ref.athletic_curvy_bvh, pa_orig, local_ac_clear)
            loc_chk, nrm_chk, _, _ = ref.athletic_curvy_bvh.find_nearest(pa)
            if loc_chk is not None and (pa - loc_chk).dot(nrm_chk) < local_ac_clear * 0.75:
                pa = loc_chk + nrm_chk * local_ac_clear
            if (pa - pa_orig).length > 1e-6:
                push_np = np.array((pa - pa_orig)[:], dtype=np.float32)
                mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[tm][i]))) for tm in ac_targets], dtype=np.float32)
                mags /= mags.sum()
                for j, tm in enumerate(ac_targets):
                    garment_deltas[tm][i] += (push_np * mags[j]) / 0.85

    # Stacked extreme body BVH corrective pass (Fat=1+Muscle=1+Bust=1+Stocky=1+Hip=1+Glute=1+Thigh=1)
    # Phase C1 (Alt C1): Patch-coherent foldClearance lift before 3-step residual BVH snap!
    ext_clear = max(0.0018, min_clear * 0.85)
    ext_pos0 = base_co.copy()
    for em in EXTREME_STACK_MORPHS:
        ext_pos0 += garment_deltas[em]
    ext_patch = compute_patch_coherent_fold_clearance(
        ext_pos0, ref.extreme_bvh, ext_clear, wtags=wtags, slayers=slayers, z_min=-0.05, z_max=1.42
    )
    if np.any(ext_patch != 0.0):
        ext_only0 = [m for m in EXTREME_STACK_MORPHS if m not in FAT_BUST_MORPHS]
        for i in np.nonzero(np.linalg.norm(ext_patch, axis=1) > 1e-6)[0]:
            mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[em][i]))) for em in ext_only0], dtype=np.float32)
            mags /= mags.sum()
            for j, em in enumerate(ext_only0):
                garment_deltas[em][i] += ext_patch[i] * mags[j]

    for _pass in range(3):
        ext_pos = base_co.copy()
        for em in EXTREME_STACK_MORPHS:
            ext_pos += garment_deltas[em]
        for i in range(n_v):
            if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.42 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
                continue
            in_crotch_pinch = (abs(base_co[i, 0]) < 0.014 and -0.015 <= base_co[i, 1] <= 0.045 and 0.800 <= base_co[i, 2] <= 0.842)
            local_ext_clear = min(ext_clear, 0.0006) if abs(base_co[i, 0]) > 0.50 else (min(ext_clear, 0.0010) if in_crotch_pinch else ext_clear)
            pe_orig = Vector((float(ext_pos[i, 0]), float(ext_pos[i, 1]), float(ext_pos[i, 2])))
            if _pass > 0:
                if _min_signed_ball(ref.extreme_bvh, pe_orig) >= 0.0002:
                    continue
            pe = _escape_bvh_crease(ref.extreme_bvh, pe_orig, local_ext_clear)
            loc_chk, nrm_chk, _, _ = ref.extreme_bvh.find_nearest(pe)
            if loc_chk is not None:
                sd_chk = (pe - loc_chk).dot(nrm_chk)
                if sd_chk < local_ext_clear * 0.75:
                    pe = loc_chk + nrm_chk * local_ext_clear
            if (pe - pe_orig).length > 1e-6:
                push_np = np.array((pe - pe_orig)[:], dtype=np.float32)
                # Distribute onto non-Fat/Bust extreme morphs so Fat+Bust pass above stays untouched
                ext_only = [m for m in EXTREME_STACK_MORPHS if m not in FAT_BUST_MORPHS]
                mags = np.array([max(0.0005, float(np.linalg.norm(garment_deltas[em][i]))) for em in ext_only], dtype=np.float32)
                mags /= mags.sum()
                for j, em in enumerate(ext_only):
                    garment_deltas[em][i] += push_np * mags[j]

    # Final 1-pass Athletic_Curvy + MaxStacked(Stocky) decoupled safety re-clamp
    ac_pos = base_co.copy()
    for am, aw in ATHLETIC_CURVY_MORPHS.items():
        ac_pos += garment_deltas[am] * aw
    for i in range(n_v):
        if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.48 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
            continue
        pa_orig = Vector((float(ac_pos[i, 0]), float(ac_pos[i, 1]), float(ac_pos[i, 2])))
        loc_chk, nrm_chk, _, _ = ref.athletic_curvy_bvh.find_nearest(pa_orig)
        if loc_chk is not None and (pa_orig - loc_chk).dot(nrm_chk) < -0.0004:
            pa = _escape_bvh_crease(ref.athletic_curvy_bvh, pa_orig, max(0.0022, min_clear * 0.85))
            push_np = np.array((pa - pa_orig)[:], dtype=np.float32)
            garment_deltas["Body_Muscle_Mass"][i] += (push_np * 0.5) / 0.85
            garment_deltas["Body_Thigh_Fullness"][i] += (push_np * 0.5) / 0.85

    ext_pos = base_co.copy()
    for em in EXTREME_STACK_MORPHS:
        ext_pos += garment_deltas[em]
    # Pre-sample MaxStacked outer glute-cheek rear plane y(z) so bridged wtag==0 shorts seats clear both adducted glutes in Royal Idle!
    ext_glute_y = {}
    for zk_i in range(69, 91):
        zk = zk_i * 0.01
        gys = [
            v.y for v in ref.extreme_verts
            if abs(v.z - zk) < 0.015 and 0.032 <= abs(v.x) <= 0.095 and v.y < -0.040
        ]
        ext_glute_y[zk_i] = min(gys) if gys else -0.108
    for i in range(n_v):
        if base_co[i, 2] < -0.05 or base_co[i, 2] > 1.42 or (slayers is not None and i < len(slayers) and slayers[i] == 5):
            continue
        wt_i = wtags[i] if (wtags is not None and i < len(wtags)) else 0
        if wt_i == 0 and 0.695 <= base_co[i, 2] <= 0.895 and base_co[i, 1] < -0.034 and abs(base_co[i, 0]) < 0.058:
            zki = max(69, min(90, int(round(float(ext_pos[i, 2]) * 100.0))))
            req_y = ext_glute_y.get(zki, -0.108) - max(0.0095, min_clear * 1.60)
            if float(ext_pos[i, 1]) > req_y:
                dy_need = req_y - float(ext_pos[i, 1])
                garment_deltas["Body_Glute_Volume"][i, 1] += dy_need * 0.65
                garment_deltas["Body_Frame_Stocky"][i, 1] += dy_need * 0.35
                ext_pos[i, 1] = req_y
        in_crotch_pinch2 = (wt_i == 0 and abs(base_co[i, 0]) < 0.014 and -0.015 <= base_co[i, 1] <= 0.045 and 0.800 <= base_co[i, 2] <= 0.842)
        pe_orig = Vector((float(ext_pos[i, 0]), float(ext_pos[i, 1]), float(ext_pos[i, 2])))
        loc_chk, nrm_chk, _, _ = ref.extreme_bvh.find_nearest(pe_orig)
        if loc_chk is not None and (pe_orig - loc_chk).dot(nrm_chk) < -0.0004:
            req_clr = 0.0010 if in_crotch_pinch2 else max(0.0018, min_clear * 0.85)
            pe = _escape_bvh_crease(ref.extreme_bvh, pe_orig, req_clr)
            for _s in range(2):
                loc2, nrm2, _, _ = ref.extreme_bvh.find_nearest(pe)
                if loc2 is not None and (pe - loc2).dot(nrm2) < 0.0004:
                    pe = loc2 + nrm2 * req_clr
            push_np = np.array((pe - pe_orig)[:], dtype=np.float32)
            garment_deltas["Body_Frame_Stocky"][i] += push_np

    for mname in BODY_HEIGHT_MORPHS:
        kb = obj.shape_key_add(name=mname, from_mix=False)
        target = base_co + garment_deltas[mname]
        kb.data.foreach_set("co", target.reshape(-1))

    # Option P3 MaxStacked-Proof Corrective Shrink Shape Keys (strictly inside outer layers while >= +2.4 mm clear of skin!)
    if add_tuck_torso:
        kb = obj.shape_key_add(name="Tuck_Torso_Waist", from_mix=False)
        target = base_co.copy()
        for i in range(n_v):
            p = Vector(base_co[i])
            x_full = 0.240 if p.z < 1.06 else 0.180
            x_max = 0.280 if p.z < 1.06 else 0.220
            if 0.68 <= p.z <= 1.215 and abs(p.x) < x_max:
                if p.z > 1.190:
                    wz = max(0.0, (1.215 - p.z) / 0.025)
                else:
                    wz = 1.0
                wx = 1.0 if abs(p.x) < x_full else max(0.0, (x_max - abs(p.x)) / (x_max - x_full))
                # Exempt lateral open armhole zone (|x| > 0.092 & z > 1.07) strictly on inner_05b so its sealed armpit stays clear!
                w_armhole_exempt = 1.0
                if "inner_05b" in obj.name:
                    ax_t = max(0.0, min(1.0, (abs(p.x) - 0.077) / 0.015))
                    az_t = max(0.0, min(1.0, (p.z - 1.055) / 0.015))
                    w_armhole_exempt = 1.0 - (ax_t * az_t)
                w = wz * wx * w_armhole_exempt
                if w <= 1e-4:
                    continue
                loc, nrm, _, _ = ref.bvh.find_nearest(p)
                if loc is not None:
                    # Tuck lower pelvis/waist (z < 0.985) to +0.4..1.8 mm (inside trousers/breeches) & corset region (z <= 1.215) to +2.5 mm!
                    low_clr = 0.0004 if "inner_11b" in obj.name else 0.0018
                    tuck_clr = low_clr if p.z < 0.985 else 0.0025
                    tucked = loc + nrm * tuck_clr
                    target[i] = p.lerp(tucked, w * 0.995)[:]
        kb.data.foreach_set("co", target.reshape(-1))

        # Dedicated lower-waistband tuck (driven when BOTTOM is equipped WITHOUT MID_TOP):
        # Strictly tucks ONLY z <= 0.98 m (full w=1.0 for z <= 0.95 m, 0.0 delta for z >= 0.98 m)
        # so the entire visible bust/rib bodice stays 100% untucked at +3.8 mm with zero camisole speckle!
        kb_wb = obj.shape_key_add(name="Tuck_Waistband", from_mix=False)
        target_wb = base_co.copy()
        for i in range(n_v):
            p = Vector(base_co[i])
            if 0.68 <= p.z <= 0.99 and abs(p.x) < 0.280:
                wz = 1.0 if p.z <= 0.96 else max(0.0, (0.99 - p.z) / 0.03)
                wx = 1.0 if abs(p.x) < 0.240 else max(0.0, (0.280 - abs(p.x)) / 0.040)
                w = wz * wx
                loc, nrm, _, _ = ref.bvh.find_nearest(p)
                if loc is not None:
                    tucked = loc + nrm * 0.0019  # strictly inside BOTTOM (+6.0 mm) with 0 morph skin clip!
                    target_wb[i] = p.lerp(tucked, w * 0.995)[:]
        kb_wb.data.foreach_set("co", target_wb.reshape(-1))

    if add_tuck_sleeves:
        kb = obj.shape_key_add(name="Tuck_Sleeves", from_mix=False)
        target = base_co.copy()
        for i in range(n_v):
            p = Vector(base_co[i])
            if abs(p.x) > 0.18 and p.z > 0.85:
                w = 1.0 if abs(p.x) >= 0.32 else max(0.0, (abs(p.x) - 0.18) / 0.14)
                loc, nrm, _, _ = ref.bvh.find_nearest(p)
                if loc is not None:
                    # Zero deltoid shrink (|x|<0.18); >= +5.2 mm upper-arm/elbow & >= +4.2 mm forearm/wrist skin clearance!
                    tuck_clr = 0.0052 if abs(p.x) < 0.36 else 0.0042
                    tucked = loc + nrm * tuck_clr
                    cand = p.lerp(tucked, w * 0.99)
                    loc2, nrm2, _, _ = ref.bvh.find_nearest(cand)
                    if loc2 is not None and (cand - loc2).dot(nrm2) < tuck_clr:
                        cand = loc2 + nrm2 * tuck_clr
                    target[i] = cand[:]
        kb.data.foreach_set("co", target.reshape(-1))

    if add_tuck_lower_cuff:
        kb = obj.shape_key_add(name="Tuck_Lower_Cuff", from_mix=False)
        target = base_co.copy()
        for i in range(n_v):
            p = Vector(base_co[i])
            if p.z <= 0.62:
                w = 1.0 if p.z <= 0.58 else max(0.0, (0.62 - p.z) / 0.04)
                loc, nrm, _, _ = ref.bvh.find_nearest(p)
                if loc is not None:
                    tucked = loc + nrm * 0.0048  # +2.1 mm outside LEGWEAR (+2.7 mm), >= 4.8 mm inside SHOES (+9.6 mm) incl. over-knee shoe_02a!
                    target[i] = p.lerp(tucked, w * 0.99)[:]
        kb.data.foreach_set("co", target.reshape(-1))

    # Guarantee all non-Basis shape keys export at neutral 0.0 weight in glTF
    if obj.data.shape_keys is not None:
        obj.data.shape_keys.use_relative = True
        for kb in obj.data.shape_keys.key_blocks:
            if kb.name != "Basis":
                kb.value = 0.0


def export_garment_glb(obj, arm_obj, out_path: str):
    """Export garment mesh + exact 99-bone armature to glTF binary (.glb)."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_attributes=True,
        export_vertex_color="ACTIVE",
        export_materials="EXPORT",
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_morph=True,
        export_morph_normal=False,
        export_animations=False,
        export_yup=True,
    )


def clone_armature(ref_arm):
    """Create a clean temporary duplicate of the 99-bone PrincessArmature."""
    arm_copy = ref_arm.copy()
    arm_copy.data = ref_arm.data.copy()
    arm_copy.name = "PrincessArmature"
    bpy.context.collection.objects.link(arm_copy)
    return arm_copy


# =============================================================================
# 57 SCULPTED ANIME GARMENT & FOOTWEAR RECIPES
# =============================================================================

def _torso_pred(z_min, z_max, x_max=0.168, open_v_neck=0.0, sweetheart=False,
                off_shoulder=False, halter=False, asymmetric_diag=False, open_front=0.0):
    """Reusable clean torso region predicate for Princess_Body shells."""
    def pred(c, n, poly):
        if c.z < z_min or c.z > z_max:
            return False
        if abs(c.x) > x_max:
            return False
        if open_front > 0.0 and c.y > 0.0 and abs(c.x) < open_front:
            return False
        if open_v_neck > 0.0 and c.y > 0.02 and c.z > (1.30 - open_v_neck):
            v_width = 0.065 * ((c.z - (1.30 - open_v_neck)) / max(0.01, open_v_neck))
            if abs(c.x) < v_width:
                return False
        if sweetheart and c.y > 0.01:
            # Sweetheart neckline dip at center bust, arched over breasts
            top_curve = 1.225 - 0.042 * math.exp(-((c.x / 0.045) ** 2)) + 0.015 * math.exp(-(((abs(c.x) - 0.055) / 0.04) ** 2))
            if c.z > top_curve:
                return False
        if off_shoulder and c.z > 1.255:
            return False
        if halter and c.z > 1.22:
            # Crossed halter straps narrowing toward neck
            if c.y < 0.0:
                return False
            strap_w = 0.055 * max(0.25, 1.0 - (c.z - 1.22) / 0.16)
            if abs(c.x) > strap_w:
                return False
        if asymmetric_diag:
            # Diagonal bandage wrap from left shoulder down to right rib
            diag_z = 1.21 - 0.45 * c.x
            if c.z > diag_z + 0.08 or c.z < 0.96:
                return False
        return True
    return pred


# The set "Starbloom" has its patterns in files of its own.
tailored_coats.PIECES.update(starbloom_cape.COATS)
tailored_limbs.PIECES.update(starbloom_limbs.LIMBS)
tailored_tops.PIECES.update(starbloom_tops.TOPS)
shoe_lasts.SHOES.update(starbloom_limbs.SHOES)


def tailored_pattern(item_id: str):
    """The function that cuts this piece on the dress form, or None for a piece of the older recipes."""
    return tailored_tops.PIECES.get(item_id) or tailored_coats.PIECES.get(item_id) or tailored_bottoms.PIECES.get(item_id) \
        or tailored_limbs.PIECES.get(item_id)


def tri_budget(item_id: str, slot: str) -> int:
    tailored = tailored_pattern(item_id) is not None or item_id in tailored_bottoms.WAISTS
    return TAILORED_TRI_BUDGETS[slot] if tailored else SLOT_TRI_BUDGETS[slot]


def build_item_geometry(item_id: str, slot: str, ref: PrincessRef):
    """Dispatch geometry construction for all 57 user-selected Milestone 2 items."""
    off = SLOT_OFFSETS[slot]
    gb = GarmentBuilder(item_id, ref, off)
    z_waist, z_skirt_bot = 0.96, 0.34
    z_cape_top, z_cape_bot = 1.30, 0.28

    # Footwear is built on lasts in shoe_lasts.py; the shoe branches further down are no longer reached.
    if slot == "SHOES":
        shoe_lasts.build_shoe(item_id, gb, ref)
        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot
    # So is every piece with a pattern in one of the tailored_*.py files.
    pattern = tailored_pattern(item_id)
    if pattern is not None:
        cages = pattern(tailoring.Tailor(gb, tailoring.form_of(ref), off)) or (z_waist, z_skirt_bot, z_cape_top, z_cape_bot)
        assert sum(len(f.verts) - 2 for f in gb.bm.faces) <= tri_budget(item_id, slot), f"{item_id}: too many triangles"
        return (gb,) + tuple(cages)

    # =========================================================================
    # LAYER 1: INNER_TOP (9 items — ALL Sternum-Bridged Couture Torso Lofts, ZERO raw body shells!)
    # =========================================================================
    if item_id == "inner_01a_royal_jabot_poet":
        # High collar, shoulder yoke, tiered ruffled jabot, full-shoulder bishop puff sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.165 * (abs(math.cos(a)) ** 2.4),
            z_bot_fn=lambda a: 0.90,
            n_u=38, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0010, wtag=8)
        gb.add_ring_band(1.33, 1.385, extra_off=0.004, n_u=20, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), ruffle_amp=0.003, wtag=8)
        for tier in range(3):
            zt = 1.31 - tier * 0.048
            zb = zt - 0.058
            grid = []
            for r in range(4):
                tv = r / 3.0
                z = zt + (zb - zt) * tv
                w = 0.022 + 0.024 * tv + tier * 0.004
                row = []
                for c in range(7):
                    tu = (c / 6.0) * 2.0 - 1.0
                    y_ruf = 0.010 * tv * math.cos(tu * math.pi * 3.0)
                    bp = ref.torso_ring_radius(z, math.pi * 0.5)
                    p = Vector((tu * w, max(bp.y, _couture_bust_peak_y(ref, z) * 0.90 if z > 1.12 else bp.y) + off + 0.012 + 0.012 * tv + y_ruf, z))
                    row.append(p)
                grid.append(row)
            gb.add_quad_grid(grid, mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.85), wtag=8,
                             rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=False)
        gb.add_gem_or_button(Vector((0.0, 0.088, 1.325)), 0.012, 0.008, 0.014, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.94, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.024 * (math.sin(tv * math.pi) ** 0.85) * min(1.0, tv / 0.22) if tv < 0.86 else 0.004,
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.86 else (0.0, 0.0),
                open_cuff_ruffle=0.006, allow_full_shoulder=True,
            )

    elif item_id == "inner_01b_laced_vneck_poet":
        # Cross-laced V-placket collar + shoulder yoke + 3D cord lacing, full-shoulder tailored sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.330 - 0.125 * math.exp(-((math.cos(a) / 0.25) ** 2)) * max(0.0, math.sin(a))) - 0.165 * (abs(math.cos(a)) ** 2.4),
            z_bot_fn=lambda a: 0.90,
            n_u=38, n_v=8, sternum_bridge=0.89, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.09 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.048, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0010, wtag=8)
        gb.add_ring_band(1.30, 1.355, extra_off=0.0042, n_u=22, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), flare_bot=0.010, open_front_rad=0.35, wtag=8)
        for k in range(4):
            zk = 1.21 + k * 0.024
            bp = ref.torso_ring_radius(zk, math.pi * 0.5)
            w = 0.020 + k * 0.008
            yp = max(bp.y, _couture_bust_peak_y(ref, zk) * 0.90) + off + 0.0046
            _add_3d_piping_cord(gb, [Vector((-w, yp, zk - 0.008)), Vector((w, yp, zk + 0.008))], radius=0.0016, n_sides=4, mat="mat_cloth", uv2=(0.0, 1.0), wtag=8)
            _add_3d_piping_cord(gb, [Vector((w, yp, zk - 0.008)), Vector((-w, yp, zk + 0.008))], radius=0.0016, n_sides=4, mat="mat_cloth", uv2=(0.0, 1.0), wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.94, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.014 * math.sin(tv * math.pi) * min(1.0, tv / 0.22) if tv < 0.85 else 0.005,
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.84 else (0.0, 0.0),
                allow_full_shoulder=True,
            )

    elif item_id == "inner_02b_chantilly_choker_lace":
        # Sweetheart couture bodice + sheer Chantilly shoulder yoke, cameo choker & full-shoulder bell lace sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.225 + 0.018 * math.exp(-(((abs(math.cos(a)) - 0.42) / 0.26) ** 2)) * max(0.0, math.sin(a))
                                - 0.032 * math.exp(-((math.cos(a) / 0.24) ** 2)) * max(0.0, math.sin(a))
                                - 0.062 * (abs(math.cos(a)) ** 2.2)),
            z_bot_fn=lambda a: 0.90,
            n_u=38, n_v=7, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (0.0, 0.0),
            top_rim_r=0.0022, bot_rim_r=0.0, wtag=8,
        )
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.165 * (abs(math.cos(a)) ** 2.4),
            z_bot_fn=lambda a: 1.14,
            extra_off=0.0012, n_u=32, n_v=4, sternum_bridge=0.90, mat="mat_sheer",
            uv2=(1.0, 0.0), top_rim_r=0.0, bot_rim_r=0.0, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, mat="mat_sheer", uv2=(1.0, 0.0), extra_off=0.0014, wtag=8)
        gb.add_ring_band(1.345, 1.385, extra_off=0.003, n_u=20, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        gb.add_gem_or_button(Vector((0.0, 0.044, 1.370)), 0.010, 0.007, 0.012, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.96, side, n_u=16, n_v=9, mat="mat_sheer",
                puff_fn=lambda tv: 0.004 + 0.034 * (max(0.0, tv - 0.65) / 0.35) ** 1.4,
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.88 else (1.0, 0.0),
                uv_y_range=(0.0, 0.85), open_cuff_ruffle=0.009, allow_full_shoulder=True,
            )

    elif item_id == "inner_03a_pastoral_offshoulder":
        # V3 Court Rose Option B+C Hybrid: Sternum-bridged off-shoulder bodice + ruffled chest/back flounces + bishop puff sleeves + plush 3D elbow bows
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.222 - 0.014 * (math.sin(a) ** 2) - 0.064 * (abs(math.cos(a)) ** 2.0),
            z_bot_fn=lambda a: 0.875,
            extra_off=0.0005, n_u=48, n_v=9, sternum_bridge=0.88, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0, rim_uv2=(0.0, 1.0), smock_amp=0.0024, smock_freq=40, wtag=8,
        )
        for a_center in (math.pi * 0.5, math.pi * 1.5):
            fl_grid = []
            for r in range(5):
                tv = r / 4.0
                row = []
                for c in range(24):
                    tu = (c / 23.0) - 0.5
                    ang = a_center + tu * 1.52
                    edge_taper = math.cos(tu * math.pi)
                    z = 1.222 - (0.085 * (0.45 + 0.55 * edge_taper)) * tv
                    bp = ref.torso_ring_radius(z, ang)
                    radial = Vector((math.cos(ang), math.sin(ang), 0.0))
                    wave = 0.009 * (tv ** 1.1) * math.sin(tu * math.pi * 10.0)
                    flare = (0.006 + 0.024 * (tv ** 1.15)) * (0.35 + 0.65 * edge_taper)
                    p = bp + radial * (off + flare + wave)
                    if abs(p.x) > 0.104:
                        p.x = math.copysign(0.104, p.x)
                    row.append(ref.push_outside_body(p, off + 0.005))
                fl_grid.append(row)
            gb.add_quad_grid(
                fl_grid, closed_u=False, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.84 else (1.0, 0.0),
                uv_y_range=(0.0, 1.0), wtag=8, double_sided=False, flip_normal=True,
                rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=False,
            )
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.285, 0.52, side, n_u=20, n_v=10,
                puff_fn=lambda tv: 0.034 * (math.sin(tv * math.pi) ** 1.12) + 0.003 * math.sin(tv * math.pi * 6.0),
                mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.12 or v > 0.86) else (0.0, 0.0),
                uv_y_range=(0.0, 0.90), open_cuff_ruffle=0.005,
            )
            c_e, tang, up, fwd = ref.arm_center_and_frame(0.49, side)
            _add_plush_3d_bow(gb, c_e + up * 0.044, up, scale=0.46, style="B",
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.028, with_rose=True, wtag=0)

    elif item_id == "inner_04a_duelist_sleeveless_knit":
        # Sternum-bridged sleeveless turtleneck knit + continuous shoulder yoke & gold collar piping
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.175 * (abs(math.cos(a)) ** 2.0),
            z_bot_fn=lambda a: 0.90,
            n_u=38, n_v=8, sternum_bridge=0.88, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_out=0.118, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0010, wtag=8)
        gb.add_ring_band(1.335, 1.390, extra_off=0.003, n_u=20, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)

    elif item_id == "inner_05b_knight_flared_doublet":
        # Sternum-bridged quilted arming doublet + wide continuous shoulder yoke + sealed shoulder-root sleeves
        grid = _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.170 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.89,
            extra_off=0.0012, n_u=40, n_v=8, sternum_bridge=0.91, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.08 or (abs(co.x) < 0.018 and co.y > 0.0)) else ((1.0, 0.0) if v > 0.88 else (0.0, 0.0)),
            top_rim_r=0.0026, bot_rim_r=0.0024, wtag=8, armhole_dip=True,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.108, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0005, wtag=8)
        gb.add_ring_band(1.335, 1.380, extra_off=0.004, n_u=20, n_v=2, mat="mat_cloth", uv2=(0.0, 1.0), wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, -0.18, 0.94, side, n_u=16, n_v=11,
                puff_fn=lambda tv: 0.0040 * (1.0 - 0.5 * tv),
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.85 else (0.0, 0.0),
                allow_full_shoulder=True,
            )

    elif item_id == "inner_06a_celestial_star_tunic":
        # Sheer star-mesh couture tunic + shoulder yoke + gold collar ring + full-shoulder sheer sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.170 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.90,
            n_u=38, n_v=8, sternum_bridge=0.89, mat="mat_sheer",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else ((1.0, 0.0) if v > 0.86 else (0.0, 0.0)),
            top_rim_r=0.0022, bot_rim_r=0.0020, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, mat="mat_sheer", uv2=(0.0, 0.0), extra_off=0.0010, wtag=8)
        gb.add_ring_band(1.335, 1.375, extra_off=0.003, n_u=20, n_v=2, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.96, side, n_u=16, n_v=9, mat="mat_sheer",
                puff_fn=lambda tv: 0.005 * min(1.0, tv / 0.22),
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.88 else (0.0, 0.0),
                allow_full_shoulder=True,
            )

    elif item_id == "inner_07a_jewel_halter_camisole":
        # Sternum-bridged silk halter bodice (+2.4 mm extra clearance -> 0 standalone Royal Idle camisole z-fighting!)
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.245 - 0.088 * (abs(math.cos(a)) ** 1.8) - 0.045 * max(0.0, -math.sin(a)),
            z_bot_fn=lambda a: 0.90,
            extra_off=0.0024, n_u=38, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else ((1.0, 0.0) if v > 0.90 else (0.0, 0.0)),
            top_rim_r=0.0024, bot_rim_r=0.0022, wtag=8,
        )
        for sgn in (-1.0, 1.0):
            s_pts = [
                Vector((sgn * 0.022, _couture_bust_peak_y(ref, 1.23) + off + 0.008, 1.235)),
                Vector((sgn * 0.042, 0.075, 1.310)),
                Vector((sgn * 0.036, 0.038, 1.360)),
            ]
            _add_3d_piping_cord(gb, [ref.push_outside_body(p, off + 0.003) for p in s_pts], radius=0.0045, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        gb.add_ring_band(1.345, 1.372, extra_off=0.003, n_u=18, n_v=2, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        gb.add_gem_or_button(Vector((0.0, _couture_bust_peak_y(ref, 1.23) + off + 0.015, 1.230)), 0.015, 0.009, 0.018, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "inner_08b_rebel_bandage_blouse":
        # Asymmetric diagonal-wrapped couture bandage bodice (+4.2 mm extra clearance -> 0 standalone Royal Idle / Fat_Bust z-fighting!)
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: min(1.31, max(1.14, 1.235 - 0.075 * math.cos(a) - 0.045 * (abs(math.cos(a)) ** 2.2))),
            z_bot_fn=lambda a: 0.90,
            extra_off=0.0042, n_u=38, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if int((co.z - 0.90) * 32.0) % 2 == 0 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0024, wtag=8,
        )
        s_l = ref.arm_l_s
        gb.add_box_detail(Vector((s_l.x + 0.038, 0.068, 1.285)), Vector((0.026, 0.012, 0.024)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        _add_couture_arm_sleeve(gb, ref, 0.25, 0.48, 1, n_u=14, n_v=5, mat="mat_cloth", uv2=(1.0, 0.0))

    elif item_id == "inner_09a_cropped_baby_tee":
        # T1: Fitted ringer cropped baby-tee + contrast crew collar/cuffs/hem + gold chest heart emblem
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.332 - 0.165 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 1.055,
            extra_off=0.0012, n_u=38, n_v=7, sternum_bridge=0.89, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if (v < 0.10 or v > 0.88) else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0022, rim_uv2=(1.0, 0.0), wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0010, wtag=8)
        gb.add_ring_band(1.328, 1.362, extra_off=0.0032, n_u=20, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        bp_c = ref.torso_ring_radius(1.205, math.pi * 0.5)
        gb.add_gem_or_button(
            Vector((0.0, max(bp_c.y, _couture_bust_peak_y(ref, 1.205) * 0.90) + off + 0.006, 1.205)),
            0.015, 0.006, 0.014, mat="mat_metal", uv2=(0.0, 1.0), wtag=8,
        )
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.28, side, n_u=16, n_v=6,
                puff_fn=lambda tv: 0.005 * min(1.0, tv / 0.25),
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.78 else (0.0, 0.0),
                allow_full_shoulder=True,
            )

    elif item_id == "inner_09b_sweetheart_bandeau_crop":
        # T2: Strapless ruched sweetheart bandeau tube crop + center gold O-ring clasp
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.224 + 0.020 * math.exp(-(((abs(math.cos(a)) - 0.42) / 0.25) ** 2)) * max(0.0, math.sin(a))
                                - 0.036 * math.exp(-((math.cos(a) / 0.22) ** 2)) * max(0.0, math.sin(a))
                                - 0.052 * (abs(math.cos(a)) ** 2.0) - 0.028 * max(0.0, -math.sin(a))),
            z_bot_fn=lambda a: 1.068 + 0.018 * math.exp(-((math.cos(a) / 0.25) ** 2)) * max(0.0, math.sin(a)),
            extra_off=0.0020, n_u=42, n_v=7, sternum_bridge=0.86, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if (v < 0.11 or v > 0.89) else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0022, rim_uv2=(1.0, 0.0), smock_amp=0.0022, smock_freq=34, wtag=8,
        )
        yc = _couture_bust_peak_y(ref, 1.162) * 0.88 + off + 0.008
        oring = [
            Vector((0.016 * math.cos(2.0 * math.pi * k / 12), yc + 0.002, 1.162 + 0.016 * math.sin(2.0 * math.pi * k / 12)))
            for k in range(12)
        ]
        _add_3d_piping_cord(gb, oring, radius=0.0030, closed=True, n_sides=5, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "inner_10a_cropped_sailor_top":
        # T3: Anime cropped sailor idol blouse + double-striped square sailor collar + front satin bow (strictly inside MID_TOP/OUTER_COAT!)
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.330 - 0.115 * math.exp(-((math.cos(a) / 0.26) ** 2)) * max(0.0, math.sin(a))) - 0.165 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 1.052,
            extra_off=0.0008, n_u=38, n_v=7, sternum_bridge=0.89, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.86 else (0.0, 0.0),
            top_rim_r=0.0016, bot_rim_r=0.0018, rim_uv2=(0.0, 1.0), wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, mat="mat_cloth", uv2=(1.0, 0.0), extra_off=0.0010, wtag=8)
        # Body-skimming back & shoulder square sailor collar flap (+5.0 mm total -> strictly inside 8 mm vests & 12 mm coats!)
        col_grid = []
        for r in range(6):
            tv = r / 5.0
            z = 1.336 - 0.125 * tv
            row = []
            for c in range(15):
                tu = (c / 14.0) * 2.0 - 1.0
                ang = -math.pi * 0.5 + tu * 0.72
                bp = ref.torso_ring_radius(z, ang)
                rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                p = ref.push_outside_body(bp + rad * (off + 0.0020), off + 0.0018)
                row.append(p)
            col_grid.append(row)
        gb.add_quad_grid(
            col_grid, closed_u=False, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.80 or abs(u - 0.08) < 0.04 or abs(u - 0.92) < 0.04) else (1.0, 0.0),
            uv_y_range=(0.0, 0.65), wtag=8, double_sided=False, flip_normal=False,
        )
        # Sleek front V-lapel sailor collar strips meeting at sternum bow (z=1.174 so Tuck_Torso_Waist tucks 100% under corsets!)
        for sgn in (-1.0, 1.0):
            f_pts = [
                ref.push_outside_body(Vector((sgn * 0.070, 0.045, 1.332)), off + 0.0020),
                ref.push_outside_body(Vector((sgn * 0.044, _couture_bust_peak_y(ref, 1.25) * 0.89 + 0.003, 1.252)), off + 0.0020),
                ref.push_outside_body(Vector((sgn * 0.014, _couture_bust_peak_y(ref, 1.18) * 0.89 + 0.003, 1.180)), off + 0.0020),
            ]
            _add_3d_piping_cord(gb, f_pts, radius=0.0024, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        yb = _couture_bust_peak_y(ref, 1.172) * 0.89 + off + 0.007
        _add_plush_3d_bow(gb, Vector((0.0, yb, 1.172)), Vector((0.0, 1.0, 0.0)), scale=0.46, style="A",
                          mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.040, with_rose=False, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.32, side, n_u=16, n_v=7,
                puff_fn=lambda tv: 0.010 * math.sin(tv * math.pi) * min(1.0, tv / 0.22),
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.76 else (0.0, 0.0),
                allow_full_shoulder=True,
            )

    elif item_id == "inner_10b_spaghetti_cropped_cami":
        # T4: Delicate spaghetti-strap satin cropped camisole + sheer scalloped lace trim & mini bow
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.228 + 0.022 * math.exp(-(((abs(math.cos(a)) - 0.44) / 0.22) ** 2)) * max(0.0, math.sin(a))
                                - 0.038 * math.exp(-((math.cos(a) / 0.24) ** 2)) * max(0.0, math.sin(a))
                                - 0.058 * (abs(math.cos(a)) ** 2.0) - 0.028 * max(0.0, -math.sin(a))),
            z_bot_fn=lambda a: 1.048,
            extra_off=0.0012, n_u=40, n_v=7, sternum_bridge=0.88, mat="mat_cloth",
            uv2=(0.0, 0.0), top_rim_r=0.0015, bot_rim_r=0.0, rim_uv2=(1.0, 0.0), wtag=8,
        )
        gb.add_ring_band(1.024, 1.052, extra_off=0.0016, n_u=28, n_v=3, mat="mat_sheer", uv2=(1.0, 0.0),
                         flare_bot=0.0020, ruffle_amp=0.0012, ruffle_freq=16, uv_y_range=(0.80, 1.0), wtag=8)
        for sgn in (-1.0, 1.0):
            sp_pts = [
                Vector((sgn * 0.052, _couture_bust_peak_y(ref, 1.23) * 0.88 + off + 0.002, 1.236)),
                Vector((sgn * 0.064, 0.050, 1.318)),
                Vector((sgn * 0.068, 0.004, 1.350)),
                Vector((sgn * 0.064, -0.056, 1.305)),
                Vector((sgn * 0.058, -0.083, 1.202)),
            ]
            _add_3d_piping_cord(gb, [ref.push_outside_body(p, off + 0.0016) for p in sp_pts],
                                radius=0.0015, n_sides=4, mat="mat_cloth", uv2=(0.0, 1.0), wtag=8)
        yb_c = _couture_bust_peak_y(ref, 1.176) * 0.89 + off + 0.005
        _add_plush_3d_bow(gb, Vector((0.0, yb_c, 1.176)), Vector((0.0, 1.0, 0.0)), scale=0.28, style="A",
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.018, with_rose=False, wtag=8)

    elif item_id == "inner_11a_tiefront_puff_crop":
        # T5: Romantic cropped tie-front peasant blouse + short off-shoulder puff sleeves & front ribbon tie
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.228 + 0.016 * math.exp(-(((abs(math.cos(a)) - 0.44) / 0.25) ** 2)) * max(0.0, math.sin(a))
                                - 0.032 * math.exp(-((math.cos(a) / 0.22) ** 2)) * max(0.0, math.sin(a))
                                - 0.060 * (abs(math.cos(a)) ** 2.0)),
            z_bot_fn=lambda a: 1.055 + 0.032 * math.exp(-((math.cos(a) / 0.22) ** 2)) * max(0.0, math.sin(a)),
            extra_off=0.0016, n_u=42, n_v=7, sternum_bridge=0.87, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if (v < 0.10 or v > 0.88) else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0022, rim_uv2=(1.0, 0.0), smock_amp=0.0020, smock_freq=32, wtag=8,
        )
        yt = _couture_bust_peak_y(ref, 1.10) * 0.86 + off + 0.012
        _add_plush_3d_bow(gb, Vector((0.0, yt, 1.095)), Vector((0.0, 1.0, 0.0)), scale=0.62, style="B",
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.056, with_rose=False, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.285, 0.44, side, n_u=18, n_v=8,
                puff_fn=lambda tv: 0.028 * (math.sin(tv * math.pi) ** 0.95),
                mat="mat_cloth",
                uv2_fn=lambda co, u, v: (1.0, 0.0) if (v < 0.14 or v > 0.84) else (0.0, 0.0),
                open_cuff_ruffle=0.004,
            )

    elif item_id == "inner_11b_sidecutout_bodysuit":
        # T6: High-neck sleeveless aero racing bodysuit / leotard + bilateral side waist cutouts & gold piping
        # Upper high-neck racer bodice (z=1.08..1.335)
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.175 * (abs(math.cos(a)) ** 1.9),
            z_bot_fn=lambda a: 1.085 - 0.035 * (math.sin(a) ** 2),
            extra_off=0.0018, n_u=38, n_v=7, sternum_bridge=0.89, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.88 or (abs(co.x) < 0.016 and co.y > 0.0)) else ((1.0, 0.0) if abs(co.x) > 0.075 else (0.0, 0.0)),
            top_rim_r=0.0022, bot_rim_r=0.0022, rim_uv2=(0.0, 1.0), wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_out=0.105, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0012, wtag=8)
        gb.add_ring_band(1.335, 1.382, extra_off=0.0032, n_u=20, n_v=2, mat="mat_cloth", uv2=(0.0, 1.0), wtag=8)
        # Front & back vertical torso straps bridging upper bodice to high-cut leotard brief (leaves side waist open!)
        for front_sgn, a_mid in ((1.0, math.pi * 0.5), (-1.0, -math.pi * 0.5)):
            br_grid = []
            for r in range(6):
                tv = r / 5.0
                z = 1.075 - 0.195 * tv
                row = []
                for c in range(9):
                    tu = (c / 8.0) - 0.5
                    ang = a_mid + tu * (0.92 + 0.30 * tv)
                    bp = ref.torso_ring_radius(z, ang)
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    p = ref.push_outside_body(bp + rad * (off + 0.0016), off + 0.0015)
                    row.append(p)
                br_grid.append(row)
            gb.add_quad_grid(
                br_grid, closed_u=False, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (u < 0.10 or u > 0.90) else (0.0, 0.0),
                uv_y_range=(0.2, 0.6), wtag=0, double_sided=False, flip_normal=(front_sgn > 0),
            )
        # High-cut French-hip lower leotard brief extracted 1:1 from Princess_Body topology (skips inward-facing glute-cleft wall -> 0 trouser ray-flip & 0 morph pen!)
        gb.add_body_shell(
            lambda c, n, p: (
                0.718 <= c.z <= (0.892 + 0.048 * min(1.0, abs(c.x) / 0.135))
                and abs(c.x) < 0.165
                and c.z >= (
                    0.718
                    + 0.160 * min(1.0, (abs(c.x) / 0.128) ** 1.55)
                    + 0.092 * max(0.0, min(1.0, (-c.y - 0.030) / 0.045)) * math.exp(-((c.x / 0.042) ** 2))
                )
            ),
            offset=off + 0.0026,
            mat="mat_cloth",
            uv2_fn=lambda co: (0.0, 1.0) if (co.z > (0.875 + 0.045 * min(1.0, abs(co.x) / 0.135)) or co.z < (0.735 + 0.155 * min(1.0, (abs(co.x) / 0.128) ** 1.55))) else (0.0, 0.0),
            rolled_lip_mm=0.0,
        )

    # =========================================================================
    # LAYER 2: MID_TOP (8 items — ALL Sternum-Bridged Couture Corsets/Vests/Cuirasses, ZERO raw body shells!)
    # =========================================================================
    elif item_id == "mid_01a_royal_brocade_corset":
        # V3 Court Rose Option B+C Hybrid: Sweetheart brocade stay-corset (+9.5 mm clear), 8 boning ribs, 3D cross-lacing + grommets + bow
        gb.base_offset = 0.0095
        n_u, n_v = 48, 10
        grid = _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.215 + 0.022 * math.exp(-(((abs(math.cos(a)) - 0.42) / 0.26) ** 2)) * max(0.0, math.sin(a))
                                - 0.036 * math.exp(-((math.cos(a) / 0.24) ** 2)) * max(0.0, math.sin(a))
                                - 0.056 * (abs(math.cos(a)) ** 2.2) - 0.032 * (1.0 - max(0.0, math.sin(a)))),
            z_bot_fn=lambda a: 0.916 - 0.036 * math.exp(-((math.cos(a) / 0.34) ** 2)) * max(0.0, math.sin(a))
                               - 0.012 * math.exp(-(((abs(math.cos(a)) - 0.82) / 0.22) ** 2)),
            extra_off=0.0006, n_u=n_u, n_v=n_v, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.08 or v > 0.91) else ((1.0, 0.0) if (abs(co.x) < 0.032 and co.y > 0.04) else (0.0, 0.0)),
            top_rim_r=0.0030, bot_rim_r=0.0028, rim_uv2=(0.0, 1.0), wtag=8,
        )
        for k in range(8):
            bc = int((k / 8.0) * n_u) % n_u
            pts = [grid[r][bc] + Vector((grid[r][bc].x, grid[r][bc].y, 0.0)).normalized() * 0.0020 for r in range(n_v)]
            _add_3d_piping_cord(gb, pts, radius=0.0019, closed=False, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        lace_z = [1.145 - k * (0.215 / 5.0) for k in range(6)]
        left_pts, right_pts = [], []
        for kz, lz in enumerate(lace_z):
            lx = -0.022 * (1.0 - 0.18 * (kz / 5.0))
            pl = ref.torso_ring_radius(lz, math.pi * 0.5 + 0.20)
            pr = ref.torso_ring_radius(lz, math.pi * 0.5 - 0.20)
            pl = Vector((lx, max(pl.y, _couture_bust_peak_y(ref, lz) * 0.89 if lz > 1.10 else pl.y) + 0.0125, lz))
            pr = Vector((-lx, max(pr.y, _couture_bust_peak_y(ref, lz) * 0.89 if lz > 1.10 else pr.y) + 0.0125, lz))
            left_pts.append(pl)
            right_pts.append(pr)
            gb.add_gem_or_button(pl, 0.0032, 0.0024, 0.0032, mat="mat_metal", uv2=(0.0, 1.0), segs=6, wtag=8)
            gb.add_gem_or_button(pr, 0.0032, 0.0024, 0.0032, mat="mat_metal", uv2=(0.0, 1.0), segs=6, wtag=8)
        for k in range(5):
            _add_3d_piping_cord(gb, [left_pts[k], right_pts[k + 1]], radius=0.0018, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
            _add_3d_piping_cord(gb, [right_pts[k], left_pts[k + 1]], radius=0.0018, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        mid_bot = (left_pts[-1] + right_pts[-1]) * 0.5 + Vector((0.0, 0.004, -0.008))
        _add_plush_3d_bow(gb, mid_bot, Vector((0.0, 1.0, 0.0)), scale=0.45, style="B",
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.032, with_rose=False, wtag=8)

    elif item_id == "mid_02a_courser_leather_vest":
        # Sternum-bridged triple-buckle ranger leather waistcoat + 3D leather piping + hip utility pouches
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.325 - 0.125 * math.exp(-((math.cos(a) / 0.28) ** 2)) * max(0.0, math.sin(a))) - 0.165 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.925,
            extra_off=0.0064, n_u=40, n_v=8, sternum_bridge=0.93, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.84 else ((0.0, 1.0) if (abs(co.x) < 0.020 and co.y > 0.0) else (0.0, 0.0)),
            top_rim_r=0.0, bot_rim_r=0.0, wtag=8,
        )
        for k in range(3):
            zk = 0.99 + k * 0.062
            bp = ref.torso_ring_radius(zk, math.pi * 0.5)
            yp = max(bp.y, _couture_bust_peak_y(ref, zk) * 0.93 if zk > 1.10 else bp.y) + off + 0.0133
            gb.add_box_detail(Vector((0.0, yp, zk)), Vector((0.068, 0.008, 0.015)), mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
            gb.add_box_detail(Vector((0.0, yp + 0.004, zk)), Vector((0.022, 0.010, 0.020)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for sgn in (-1.0, 1.0):
            gb.add_box_detail(Vector((sgn * 0.146, 0.034, 0.925)), Vector((0.026, 0.052, 0.056)),
                              rot_euler=(0.0, 0.0, sgn * 0.25), mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
            gb.add_box_detail(Vector((sgn * 0.159, 0.038, 0.935)), Vector((0.008, 0.016, 0.014)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_03b_valkyrie_engraved_cuirass":
        # Sternum-bridged gold-engraved silver tournament half-plate + 3D gold flutes + fauld hip-guard + winged crest
        grid = _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.315 - 0.065 * math.exp(-((math.cos(a) / 0.28) ** 2)) * max(0.0, math.sin(a))) - 0.158 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.945 - 0.035 * math.exp(-((math.cos(a) / 0.35) ** 2)) * max(0.0, math.sin(a)),
            extra_off=0.0050, n_u=40, n_v=8, sternum_bridge=0.93, mat="mat_metal",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.09 or v > 0.89 or (abs(co.x) < 0.020 and co.y > 0.0)) else (0.0, 0.0),
            top_rim_r=0.0032, bot_rim_r=0.0032, wtag=8,
        )
        for k in (0, 2, 6):
            bc = int((k / 8.0) * 40) % 40
            pts = [grid[r][bc] + Vector((grid[r][bc].x, grid[r][bc].y, 0.0)).normalized() * 0.0024 for r in range(8)]
            _add_3d_piping_cord(gb, pts, radius=0.0024, closed=False, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        gb.add_ring_band(0.89, 0.96, extra_off=0.008, n_u=24, n_v=3, mat="mat_metal", uv2=(1.0, 0.0), flare_bot=0.025, wtag=8)
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.118, mat="mat_metal", uv2=(0.0, 1.0), extra_off=0.0060, wtag=8, z_base_in=1.292)
        bp = ref.torso_ring_radius(1.19, math.pi * 0.5)
        gb.add_gem_or_button(Vector((0.0, max(bp.y, _couture_bust_peak_y(ref, 1.19) * 0.93) + off + 0.014, 1.19)), 0.024, 0.010, 0.028, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_04b_musketeer_epaulette_jerkin":
        # Sternum-bridged fencing jerkin + gold frogging bars + collar piping
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.325 - 0.130 * math.exp(-((math.cos(a) / 0.26) ** 2)) * max(0.0, math.sin(a))) - 0.165 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.91,
            extra_off=0.0074, n_u=40, n_v=8, sternum_bridge=0.92, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if (co.y > 0.04 and co.z > 1.16 and abs(co.x) < 0.085) else ((0.0, 1.0) if v > 0.90 else (0.0, 0.0)),
            top_rim_r=0.0028, bot_rim_r=0.0028, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.118, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0060, wtag=8, z_base_in=1.292)
        for k in range(4):
            zk = 1.00 + k * 0.046
            bp = ref.torso_ring_radius(zk, math.pi * 0.5)
            yp = max(bp.y, _couture_bust_peak_y(ref, zk) * 0.92 if zk > 1.10 else bp.y) + off + 0.0115
            _add_3d_piping_cord(gb, [Vector((-0.048, yp, zk)), Vector((0.048, yp, zk))], radius=0.0032, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_05a_arcane_starlight_bustier":
        # Sternum-bridged velvet sweetheart bustier + crescent-moon gem + flared ruffled peplum
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.220 + 0.020 * math.exp(-(((abs(math.cos(a)) - 0.42) / 0.26) ** 2)) * max(0.0, math.sin(a))
                                - 0.035 * math.exp(-((math.cos(a) / 0.24) ** 2)) * max(0.0, math.sin(a))
                                - 0.058 * (abs(math.cos(a)) ** 2.2)),
            z_bot_fn=lambda a: 0.945,
            extra_off=0.0008, n_u=42, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.09 or v > 0.90) else (0.0, 0.0),
            top_rim_r=0.0028, bot_rim_r=0.0026, wtag=8,
        )
        gb.add_ring_band(0.84, 0.96, extra_off=0.005, n_u=30, n_v=4, mat="mat_cloth",
                         uv2=(1.0, 0.0), uv_y_range=(0.0, 0.85), flare_bot=0.055, ruffle_amp=0.012, ruffle_freq=10, wtag=0)
        bp = ref.torso_ring_radius(1.18, math.pi * 0.5)
        gb.add_gem_or_button(Vector((0.0, max(bp.y, _couture_bust_peak_y(ref, 1.18) * 0.90) + off + 0.011, 1.185)), 0.016, 0.008, 0.020, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_06b_highland_buckled_tartan":
        # Sternum-bridged tartan huntress bodice + leather waist belt + triple brass buckles
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.285 - 0.105 * math.exp(-((math.cos(a) / 0.26) ** 2)) * max(0.0, math.sin(a))) - 0.130 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.92,
            extra_off=0.0015, n_u=40, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.78 else (0.0, 0.0),
            top_rim_r=0.0026, bot_rim_r=0.0026, wtag=8,
        )
        gb.add_ring_band(0.92, 0.99, extra_off=0.006, n_u=24, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        for k in range(3):
            zk = 0.96 + k * 0.068
            bp = ref.torso_ring_radius(zk, math.pi * 0.5)
            yp = max(bp.y, _couture_bust_peak_y(ref, zk) * 0.90 if zk > 1.10 else bp.y) + off + 0.010
            gb.add_box_detail(Vector((0.0, yp, zk)), Vector((0.072, 0.008, 0.014)), mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
            gb.add_box_detail(Vector((0.0, yp + 0.004, zk)), Vector((0.022, 0.010, 0.020)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_07b_sky_aviator_harness":
        # Brass-buckled leather wing-rigging chest & waist straps leaving inner shirt visible!
        gb.add_ring_band(0.955, 1.015, extra_off=0.006, n_u=24, n_v=2, mat="mat_cloth", uv2=(0.0, 0.0), wtag=8)
        gb.add_ring_band(1.095, 1.132, extra_off=0.006, n_u=24, n_v=2, mat="mat_cloth", uv2=(0.0, 0.0), wtag=8)
        for sgn in (-1.0, 1.0):
            for front_y in (1.0, -1.0):
                ang = math.pi * 0.5 - sgn * 0.38 if front_y > 0 else -math.pi * 0.5 + sgn * 0.38
                grid = []
                for r in range(6):
                    tv = r / 5.0
                    z = 1.31 - 0.33 * tv
                    bp = ref.torso_ring_radius(z, ang)
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    tang = Vector((-math.sin(ang), math.cos(ang), 0.0))
                    c = bp + rad * (off + 0.007)
                    grid.append([c - tang * 0.016, c + tang * 0.016])
                gb.add_quad_grid(grid, mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.0, 0.0), wtag=8)
            bp1 = ref.torso_ring_radius(1.145, math.pi * 0.5 - sgn * 0.38)
            gb.add_box_detail(bp1 + Vector((0.0, off + 0.012, 0.0)), Vector((0.026, 0.012, 0.026)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        bp_w = ref.torso_ring_radius(0.985, math.pi * 0.5)
        gb.add_box_detail(bp_w + Vector((0.0, off + 0.012, 0.0)), Vector((0.036, 0.014, 0.032)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_08b_gothic_lace_corset":
        # Sternum-bridged Victorian gothic velvet corset + 8 boning ribs + Chantilly lace top/bottom frills + plush 3D bow
        grid = _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.220 + 0.020 * math.exp(-(((abs(math.cos(a)) - 0.42) / 0.26) ** 2)) * max(0.0, math.sin(a))
                                - 0.034 * math.exp(-((math.cos(a) / 0.24) ** 2)) * max(0.0, math.sin(a))
                                - 0.058 * (abs(math.cos(a)) ** 2.2)),
            z_bot_fn=lambda a: 0.92 - 0.038 * math.exp(-((math.cos(a) / 0.34) ** 2)) * max(0.0, math.sin(a)),
            extra_off=0.0008, n_u=42, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (abs(co.x) < 0.022 and co.y > 0.0) else (0.0, 0.0),
            top_rim_r=0.0028, bot_rim_r=0.0026, wtag=8,
        )
        # Front sweetheart Chantilly lace trim strictly across chest (|x| <= 0.105 -> 0 armpit clipping!)
        _add_3d_piping_cord(gb, [grid[0][c] for c in range(len(grid[0])) if abs(grid[0][c].x) < 0.105 and grid[0][c].y > 0.0],
                            radius=0.0045, closed=False, n_sides=4, mat="mat_sheer", uv2=(1.0, 0.0), uv_y=0.90, wtag=8)
        gb.add_ring_band(0.88, 0.93, extra_off=0.006, n_u=28, n_v=3, mat="mat_sheer", uv2=(1.0, 0.0), flare_bot=0.022, ruffle_amp=0.009, ruffle_freq=14, uv_y_range=(0.0, 0.65), wtag=8)
        bp = ref.torso_ring_radius(1.21, math.pi * 0.5)
        _add_plush_3d_bow(gb, Vector((0.0, max(bp.y, _couture_bust_peak_y(ref, 1.21) * 0.90) + off + 0.011, 1.21)),
                          Vector((0.0, 1.0, 0.0)), scale=0.68, style="B", mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.042, with_rose=True, wtag=8)

    elif item_id == "mid_09a_underbust_leather_cincher":
        # M1: Narrow underbust twin-buckle leather waist cincher (leaves bust & shirts 100% uncovered!)
        grid = _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: (1.092 + 0.022 * math.exp(-((math.cos(a) / 0.22) ** 2)) * max(0.0, math.sin(a))
                                - 0.018 * math.exp(-(((abs(math.cos(a)) - 0.45) / 0.24) ** 2)) * max(0.0, math.sin(a))),
            z_bot_fn=lambda a: 0.938 - 0.026 * math.exp(-((math.cos(a) / 0.28) ** 2)) * max(0.0, math.sin(a)),
            extra_off=0.0020, n_u=40, n_v=6, sternum_bridge=0.0, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.12 or v > 0.88) else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0024, wtag=8, armhole_dip=False,
        )
        for k in range(6):
            bc = int((k / 6.0) * 40) % 40
            pts = [grid[r][bc] + Vector((grid[r][bc].x, grid[r][bc].y, 0.0)).normalized() * 0.0018 for r in range(6)]
            _add_3d_piping_cord(gb, pts, radius=0.0018, closed=False, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for zk in (0.978, 1.038):
            gb.add_ring_band(zk - 0.008, zk + 0.008, extra_off=0.0042, n_u=26, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
            bp_b = ref.torso_ring_radius(zk, math.pi * 0.5)
            gb.add_box_detail(Vector((0.0, bp_b.y + off + 0.009, zk)), Vector((0.024, 0.010, 0.020)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    elif item_id == "mid_09b_jeweled_waist_sash":
        # M2: Draped silk royal hip/waist sash + side bow knot + dangling faceted gem chain swag
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.020 - 0.022 * math.cos(a - 0.35),
            z_bot_fn=lambda a: 0.922 - 0.028 * math.cos(a - 0.35),
            extra_off=0.0024, n_u=38, n_v=6, sternum_bridge=0.0, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if int(v * 5.0) % 2 == 1 else (0.0, 0.0),
            top_rim_r=0.0020, bot_rim_r=0.0020, rim_uv2=(0.0, 1.0), smock_amp=0.0020, smock_freq=18, wtag=8, armhole_dip=False,
        )
        # Side hip knot bow + gold brooch on right hip (+X)
        hip_ang = math.radians(22.0)
        bp_h = ref.torso_ring_radius(0.945, hip_ang)
        rad_h = Vector((math.cos(hip_ang), math.sin(hip_ang), 0.0))
        knot_p = ref.push_outside_body(bp_h + rad_h * (off + 0.012), off + 0.010)
        _add_plush_3d_bow(gb, knot_p, rad_h, scale=0.68, style="B",
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.075, with_rose=False, wtag=8)
        gb.add_gem_or_button(knot_p + rad_h * 0.010, 0.014, 0.008, 0.016, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        # Draped front gold gem chain swag
        swag_pts = []
        for k in range(9):
            tu = k / 8.0
            ang_s = math.pi * 0.5 + 0.52 - tu * 1.08
            z_s = 0.952 - 0.042 * math.sin(tu * math.pi)
            bps = ref.torso_ring_radius(z_s, ang_s)
            rads = Vector((math.cos(ang_s), math.sin(ang_s), 0.0))
            swag_pts.append(ref.push_outside_body(bps + rads * (off + 0.009), off + 0.007))
        _add_3d_piping_cord(gb, swag_pts, radius=0.0022, closed=False, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        for idx_g in (2, 4, 6):
            gb.add_gem_or_button(swag_pts[idx_g] + Vector((0.0, 0.003, -0.008)), 0.007, 0.005, 0.009,
                                 mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    # =========================================================================
    # LAYER 3: OUTER_COAT (8 items — Open-Front Couture Lofts, Pose-Safe Sleeves & Back-Draped Fairy Wings!)
    # =========================================================================
    elif item_id == "outer_01a_open_cavalier_longcoat":
        # Open-front sternum-bridged couture coat + rolled gold lapels + pose-safe sleeves + open flaring split coat-tails
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.168 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.96,
            extra_off=0.0125, n_u=34, n_v=8, sternum_bridge=0.93, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (u < 0.08 or u > 0.92 or v < 0.08) else (0.0, 0.0),
            top_rim_r=0.0, bot_rim_r=0.0, open_front_rad=0.50, wtag=8,
        )
        gb.add_ring_band(1.27, 1.355, extra_off=0.016, n_u=24, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), flare_bot=0.016, open_front_rad=0.48, wtag=8)
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.134, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0125, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.92, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.008 * min(1.0, tv / 0.25) + (0.010 if tv > 0.80 else 0.0),
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.82 else (0.0, 0.0),
                allow_full_shoulder=True,
            )
        z_waist, z_skirt_bot = 0.99, 0.34
        gb.base_offset += 0.0035
        gb.add_open_coat_skirt(z_waist=z_waist, z_hem=z_skirt_bot, open_front_rad=0.42, flare=0.18,
                               uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.92 or u < 0.08 or u > 0.92) else (0.0, 0.0))

    elif item_id == "outer_02a_sovereign_ermine_mantle":
        # Full floor-length coronation cape + spotted ermine collar/trim + sculpted gold chain clasp
        gb.add_ring_band(1.25, 1.35, extra_off=0.012, n_u=24, n_v=4, mat="mat_cloth", uv2=(1.0, 0.0), flare_bot=0.022, open_front_rad=0.35, wtag=8)
        for sgn in (-1.0, 1.0):
            gb.add_gem_or_button(Vector((sgn * 0.075, 0.085, 1.295)), 0.016, 0.010, 0.016, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        _add_3d_piping_cord(gb, [Vector((-0.072, 0.092, 1.292)), Vector((0.0, 0.096, 1.280)), Vector((0.072, 0.092, 1.292))],
                            radius=0.0042, n_sides=5, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        z_cape_top, z_cape_bot = 1.31, 0.14
        gb.add_dorsal_cape(z_top=z_cape_top, z_bot=z_cape_bot, width_top=0.18, width_bot=0.52, y_back_bot=-0.36,
                           n_u=16, n_v=10, mat="mat_cloth",
                           uv2_fn=lambda co, u, v: (1.0, 0.0) if (v > 0.90 or u < 0.07 or u > 0.93) else (0.0, 0.0))

    elif item_id == "outer_03b_cropped_matador_bolero":
        # Open-front cropped couture bolero + continuous shoulder yoke + gold piping + full-shoulder puff sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.168 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 1.08,
            extra_off=0.0010, n_u=34, n_v=6, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.86 or u < 0.09 or u > 0.91) else (0.0, 0.0),
            top_rim_r=0.0028, bot_rim_r=0.0028, open_front_rad=0.45, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.134, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0015, wtag=8)
        gb.add_ring_band(1.33, 1.37, extra_off=0.006, n_u=20, n_v=2, mat="mat_cloth", uv2=(0.0, 1.0), open_front_rad=0.38, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.90, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.022 * math.exp(-(((tv - 0.22) / 0.18) ** 2)) * min(1.0, tv / 0.20) + 0.006,
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.12 or v > 0.84) else (0.0, 0.0),
                open_cuff_ruffle=0.010, allow_full_shoulder=True,
            )

    elif item_id == "outer_04a_courser_splittail_duster":
        # Open ranger leather riding duster + continuous shoulder yoke + full-shoulder sleeves + diagonal baldric + split tails
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.168 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.97,
            extra_off=0.0010, n_u=34, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if v < 0.20 else (0.0, 0.0),
            top_rim_r=0.0028, bot_rim_r=0.0, open_front_rad=0.42, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.134, mat="mat_cloth", uv2=(1.0, 0.0), extra_off=0.0015, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.90, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.008 * min(1.0, tv / 0.22),
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.80 else (0.0, 0.0),
                allow_full_shoulder=True,
            )
        gb.add_box_detail(Vector((0.0, 0.118, 1.16)), Vector((0.23, 0.012, 0.024)),
                          rot_euler=(0.0, 0.65, 0.0), mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        gb.add_box_detail(Vector((0.02, 0.125, 1.17)), Vector((0.026, 0.014, 0.028)), mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        z_waist, z_skirt_bot = 0.99, 0.36
        gb.add_open_coat_skirt(z_waist=z_waist, z_hem=z_skirt_bot, open_front_rad=0.38, flare=0.16,
                               uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.88 else (0.0, 0.0))

    elif item_id == "outer_05b_woodland_swallowtail_capelet":
        # Split twin-scarf swallowtail shoulder capelet + sculpted gold brooch
        gb.add_ring_band(1.25, 1.34, extra_off=0.010, n_u=24, n_v=3, mat="mat_cloth", uv2=(0.0, 0.0), flare_bot=0.028, open_front_rad=0.32, wtag=8)
        gb.add_gem_or_button(Vector((0.0, 0.095, 1.295)), 0.018, 0.010, 0.018, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)
        z_cape_top, z_cape_bot = 1.30, 0.72
        gb.add_dorsal_cape(z_top=z_cape_top, z_bot=z_cape_bot, width_top=0.19, width_bot=0.32, y_back_bot=-0.27,
                           n_u=16, n_v=8, mat="mat_cloth", swallowtail_notch=0.20,
                           uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.88 else ((1.0, 0.0) if abs(u - 0.5) < 0.08 else (0.0, 0.0)))

    elif item_id == "outer_06a_gossamer_fairy_shawl":
        # V3 Court Rose Option B+C Hybrid: Back-draped twin petal-cut translucent fairy-wing organza shawl (100% unobstructed front corset!)
        gb.base_offset = 0.0145
        bp_clasp = ref.torso_ring_radius(1.295, math.pi * 0.5)
        clasp_c = Vector((0.0, bp_clasp.y + 0.018, 1.295))
        for sgn in (-1.0, 1.0):
            strap_pts = [
                clasp_c + Vector((sgn * 0.012, -0.002, 0.002)),
                Vector((sgn * 0.068, bp_clasp.y + 0.012, 1.326)),
                Vector((sgn * 0.118, 0.005, 1.338)),
                Vector((sgn * 0.138, -0.058, 1.305)),
            ]
            strap_pts = [ref.push_outside_body(p, 0.012) for p in strap_pts]
            _add_3d_piping_cord(gb, strap_pts, radius=0.0038, closed=False, n_sides=5,
                                mat="mat_metal", uv2=(0.0, 1.0), uv_y=0.0, wtag=8)
        def _ss_cape(e0: float, e1: float, val: float) -> float:
            t = max(0.0, min(1.0, (val - e0) / max(1e-6, e1 - e0)))
            return t * t * (3.0 - 2.0 * t)
        z_cape_top, z_cape_bot = 1.31, 0.48
        for l_idx, (z_t, z_b, max_x, petals) in enumerate([(1.308, 0.48, 0.36, 4), (1.302, 0.70, 0.28, 5)]):
            for sgn in (-1.0, 1.0):
                grid = []
                for r in range(8):
                    tv = r / 7.0
                    row = []
                    for c in range(18):
                        tu = c / 17.0
                        x_top = sgn * (0.012 + 0.128 * tu)
                        x_bot = sgn * (0.015 + (max_x - 0.015) * (tu ** 0.92))
                        x = x_top + (x_bot - x_top) * (tv ** 0.85)
                        petal_wave = 0.042 * abs(math.sin(tu * math.pi * petals))
                        z_hem = z_b + 0.08 * (1.0 - tu) - petal_wave
                        z = z_t + (z_hem - z_t) * tv
                        # Clear lowered 22 deg POSE_ROYAL_IDLE arms/puff-sleeves & sweep smoothly over rear bustle (-0.30..-0.34 m)
                        arm_clr_y = -0.045 * _ss_cape(0.13, 0.24, abs(x)) * _ss_cape(0.75, 1.15, z)
                        y_base = -0.062 - 0.018 * l_idx - 0.245 * (tv ** 1.05) - 0.032 * (1.0 - tu) * tv + arm_clr_y
                        billow = -0.014 * tv * math.sin(tu * math.pi * petals * 1.5)
                        row.append(ref.push_outside_body(Vector((x, y_base + billow, z)), 0.018))
                    grid.append(row)
                gb.add_quad_grid(
                    grid, closed_u=False, mat="mat_sheer",
                    uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.88 or v <= 0.06) else (0.0, 0.0),
                    uv_y_range=(0.0, 1.0), wtag=5, double_sided=False, flip_normal=(sgn < 0),
                    rolled_lip_mm=gb.rolled_lip_mm * 0.75, lip_inward=True,
                )
        gb.add_gem_or_button(clasp_c, 0.016, 0.007, 0.019, mat="mat_metal", uv2=(0.0, 1.0), segs=10, wtag=8)
        gb.add_gem_or_button(clasp_c + Vector((0.0, 0.005, 0.0)), 0.010, 0.006, 0.012, mat="mat_cloth", uv2=(0.0, 0.0), segs=8, wtag=8)
        for dx, dz in ((-0.010, -0.018), (0.0, -0.023), (0.010, -0.018)):
            gb.add_gem_or_button(clasp_c + Vector((dx, 0.003, dz)), 0.0035, 0.0035, 0.0045, mat="mat_metal", uv2=(0.0, 1.0), segs=6, wtag=8)

    elif item_id == "outer_07a_sky_captain_shearling_coat":
        # Open-front shearling-collar aviator longcoat + pose-safe sleeves + flaring split coat tails
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.168 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 0.97,
            extra_off=0.0010, n_u=34, n_v=8, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if (u < 0.10 or u > 0.90) else (0.0, 0.0),
            top_rim_r=0.0030, bot_rim_r=0.0, open_front_rad=0.45, wtag=8,
        )
        gb.add_ring_band(1.26, 1.365, extra_off=0.014, n_u=24, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0), flare_bot=0.014, open_front_rad=0.40, wtag=8)
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.134, mat="mat_cloth", uv2=(0.0, 0.0), extra_off=0.0015, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.92, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.010 * min(1.0, tv / 0.22) + (0.012 if tv > 0.82 else 0.0),
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.82 else (0.0, 0.0),
                allow_full_shoulder=True,
            )
        z_waist, z_skirt_bot = 0.99, 0.40
        gb.add_open_coat_skirt(z_waist=z_waist, z_hem=z_skirt_bot, open_front_rad=0.40, flare=0.15,
                               uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.88 else (0.0, 0.0))

    elif item_id == "outer_08a_valkyrie_winged_surcoat":
        # Silver-gold winged pauldrons + body-conforming couture gorget & collarbone yoke + split dorsal battle cape
        for side in (-1, 1):
            gb.add_pauldron(side, scale=0.96, mat="mat_metal", uv2=(0.0, 0.0), winged=True)
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.354,
            z_bot_fn=lambda a: 1.292,
            extra_off=0.0090, n_u=32, n_v=4, sternum_bridge=0.93, mat="mat_metal",
            uv2=(0.0, 1.0), top_rim_r=0.0024, bot_rim_r=0.0024, wtag=8, armhole_dip=False,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.046, x_out=0.136, z_base_in=1.300, mat="mat_metal", uv2=(0.0, 1.0), extra_off=0.0110, wtag=8, snap_to_body=True)
        z_cape_top, z_cape_bot = 1.30, 0.24
        gb.add_dorsal_cape(z_top=z_cape_top, z_bot=z_cape_bot, width_top=0.16, width_bot=0.38, y_back_bot=-0.29,
                           n_u=16, n_v=9, mat="mat_cloth", split_center=True,
                           uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.90 or u < 0.07 or u > 0.93) else (0.0, 0.0))

    elif item_id == "outer_09a_cropped_racing_bomber":
        # O1: Sporty open-front cropped varsity/racing bomber jacket + ribbed varsity trim & sleeves
        _add_couture_torso_loft(
            gb, ref,
            z_top_fn=lambda a: 1.335 - 0.168 * (abs(math.cos(a)) ** 2.2),
            z_bot_fn=lambda a: 1.045,
            extra_off=0.0025, n_u=34, n_v=7, sternum_bridge=0.91, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (1.0, 0.0) if v > 0.85 else ((0.0, 1.0) if (u < 0.07 or u > 0.93) else (0.0, 0.0)),
            top_rim_r=0.0026, bot_rim_r=0.0028, rim_uv2=(1.0, 0.0), open_front_rad=0.42, wtag=8,
        )
        _add_shoulder_yoke_bridge(gb, ref, x_in=0.052, x_out=0.132, mat="mat_cloth", uv2=(1.0, 0.0), extra_off=0.0025, wtag=8)
        gb.add_ring_band(1.332, 1.374, extra_off=0.006, n_u=22, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), open_front_rad=0.38, wtag=8)
        for side in (-1, 1):
            _add_couture_arm_sleeve(
                gb, ref, 0.06, 0.92, side, n_u=16, n_v=9,
                puff_fn=lambda tv: 0.015 * math.sin(tv * math.pi * 0.88) * min(1.0, tv / 0.20) if tv < 0.86 else 0.003,
                uv2_fn=lambda co, u, v: (1.0, 0.0) if (v > 0.85 or v < 0.14) else ((0.0, 1.0) if abs(u - 0.25) < 0.05 else (0.0, 0.0)),
                allow_full_shoulder=True,
            )

    elif item_id == "outer_09b_fluffy_fur_boa_stole":
        # O2: Plush royal gala fur boa shoulder stole + front satin ribbon clasp & twin fluffy chest tails
        # Routed strictly over trapezius crest & clavicles (|x| <= 0.095 below z=1.352 -> 0 Royal-Idle 24° arm-drop interference!)
        boa_spine = [
            Vector((-0.050, 0.125, 1.085)),
            Vector((-0.064, 0.128, 1.185)),
            Vector((-0.078, 0.098, 1.285)),
            Vector((-0.092, 0.018, 1.366)),
            Vector((-0.076, -0.074, 1.364)),
            Vector((0.0, -0.096, 1.358)),
            Vector((0.076, -0.074, 1.364)),
            Vector((0.092, 0.018, 1.366)),
            Vector((0.078, 0.098, 1.285)),
            Vector((0.064, 0.128, 1.185)),
            Vector((0.050, 0.125, 1.085)),
        ]
        # Resample smooth Catmull-Rom boa spine into 24 rings of plump scalloped fur cross-sections
        m_sp = len(boa_spine) - 1
        boa_grid = []
        n_rings, n_sec = 25, 12
        for ri in range(n_rings):
            u_s = (ri / (n_rings - 1)) * m_sp
            idx_s = min(m_sp - 1, int(math.floor(u_s)))
            f_s = u_s - idx_s
            p0 = boa_spine[max(0, idx_s - 1)]
            p1 = boa_spine[idx_s]
            p2 = boa_spine[min(m_sp, idx_s + 1)]
            p3 = boa_spine[min(m_sp, idx_s + 2)]
            c_raw = 0.5 * ((2.0 * p1) + (-p0 + p2) * f_s + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * (f_s * f_s)
                           + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * (f_s * f_s * f_s))
            c_pt = ref.push_outside_body(c_raw, off + 0.024)
            tv = ri / (n_rings - 1)
            end_taper = math.sin(max(0.08, min(0.92, tv)) * math.pi) ** 0.45
            r_boa = (0.016 + 0.012 * end_taper) * (1.0 + 0.08 * math.sin(tv * math.pi * 10.0))
            tang = (p2 - p0).normalized() if (p2 - p0).length > 1e-5 else Vector((1.0, 0.0, 0.0))
            nrm = tang.cross(Vector((0.0, 0.0, 1.0)))
            if nrm.length < 1e-4:
                nrm = tang.cross(Vector((0.0, 1.0, 0.0)))
            nrm.normalize()
            binrm = tang.cross(nrm).normalized()
            ring = []
            for k in range(n_sec):
                ka = (2.0 * math.pi * k) / n_sec
                fluff = 1.0 + 0.08 * math.cos(ka * 5.0 + ri * 0.7)
                pt = c_pt + (nrm * math.cos(ka) + binrm * math.sin(ka)) * (r_boa * fluff)
                ring.append(ref.push_outside_body(pt, off + 0.005))
            boa_grid.append(ring)
        gb.add_quad_grid(boa_grid, closed_u=True, mat="mat_cloth", uv2=(0.0, 0.0),
                         uv_y_range=(0.0, 0.35), wtag=8, double_sided=False, flip_normal=False)
        # Front satin ribbon clasp & bow connecting both sides of the fur stole
        yc_b = _couture_bust_peak_y(ref, 1.225) * 0.92 + off + 0.020
        _add_3d_piping_cord(gb, [Vector((-0.056, yc_b - 0.004, 1.228)), Vector((0.0, yc_b, 1.222)), Vector((0.056, yc_b - 0.004, 1.228))],
                            radius=0.0045, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=8)
        _add_plush_3d_bow(gb, Vector((0.0, yc_b + 0.005, 1.222)), Vector((0.0, 1.0, 0.0)), scale=0.68, style="B",
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.062, with_rose=False, wtag=8)
        gb.add_gem_or_button(Vector((0.0, yc_b + 0.012, 1.224)), 0.011, 0.007, 0.013, mat="mat_metal", uv2=(0.0, 1.0), wtag=8)

    # =========================================================================
    # LAYER 4: BOTTOM (8 items — Convex Bell-Tulip Cupolas, Modest Bloomers & Crisp UV2 Holding Rows!)
    # =========================================================================
    elif item_id == "bottom_01a_highlow_ballgown_skirt":
        # Playtest-Hardened Analytic Master Cupola R_cupola(z, ang) Multi-Layer Stack:
        #   - Layer 0: compact modest under-bloomers (z=0.67..0.89 m)
        #   - Layer 1 & 2: front-window petticoat + tulle flounce ONLY across open-front reveal window
        #     (ang in [pi/2 - 0.66, pi/2 + 0.66], tapering -26 mm inside R_cupola for |ang - pi/2| > 0.40) ->
        #     ZERO hidden back/flank petticoat triangles behind the crimson overskirt!
        #   - Layer 3: smooth analytic open-front high-low crimson overskirt (pi/2 + 0.44 .. 2.5*pi - 0.44),
        #     depressed -14 mm wherever z > z_hem_sw(ang) + 0.035 inside sw_grid's opaque body!
        #   - Layer 4: white scalloped U-festoon hip swags wrapping cleanly 0.03 rad PAST sk_grid's front split
        #     (a0 = pi/2 + 0.41 .. 1.5*pi - 0.12 & mirror) at R_sw >= R_cupola + 24 mm!
        #   - Layer 5: 3D hip & rear bustle bows placed +16 mm outside sw_grid!
        z_waist, z_skirt_bot = 0.95, 0.22

        def _ss_sk(e0: float, e1: float, val: float) -> float:
            t = max(0.0, min(1.0, (val - e0) / max(1e-6, e1 - e0)))
            return t * t * (3.0 - 2.0 * t)

        def _bell_cup(tv: float) -> float:
            c = max(0.0, min(1.0, (tv - 0.04) / 0.18))
            cinch = c * c * (3.0 - 2.0 * c)
            return cinch * (0.34 * tv + 0.66 * math.sin(tv * math.pi * 0.5))

        def _r_cupola(z_val: float, ang: float) -> float:
            tv_z = max(0.0, min(1.0, (0.920 - z_val) / (0.920 - 0.22)))
            bell_z = _bell_cup(tv_z)
            pw = ref.torso_ring_radius(0.920, ang)
            pz = ref.torso_ring_radius(max(0.84, z_val), ang)
            r_w = math.hypot(pw.x, pw.y - 0.005)
            r_z = math.hypot(pz.x, pz.y - 0.005)
            base_r = max(r_w, r_z)
            back_w = max(0.0, -math.sin(ang))
            fl = (0.27 * (math.cos(ang) ** 2) + (0.26 + 0.055 * back_w) * (math.sin(ang) ** 2)) * bell_z
            waist_ease = _ss_sk(0.0, 0.14, tv_z)
            return base_r + off + 0.008 + 0.030 * waist_ease + 0.044 * bell_z + fl

        def _sw_hem_z_at(ang: float):
            """Return (in_sw_mask [0..1], z_hem_sw) for left/right hip swags spanning [pi/2+0.41..1.5*pi-0.12] & mirror."""
            # Fold angle symmetrically relative to +Y front (pi/2)
            d_front = abs(((ang - math.pi * 0.5) + math.pi) % (2.0 * math.pi) - math.pi)
            # Swag spans d_front in [0.41 .. pi - 0.12]
            a_lo, a_hi = 0.41, math.pi - 0.12
            if d_front < a_lo or d_front > a_hi:
                return 0.0, 0.920
            tu = (d_front - a_lo) / (a_hi - a_lo)
            festoon = math.sin(tu * math.pi) ** 1.25
            z_hem = 0.80 - 0.22 * festoon
            ang_fade = _ss_sk(a_lo + 0.02, a_lo + 0.09, d_front) * _ss_sk(a_hi - 0.01, a_hi - 0.08, d_front)
            return ang_fade, z_hem

        gb.current_slayer = 0
        bloomer_grids = _add_modest_under_bloomers(gb, ref, off, uv2_body=(1.0, 0.0))
        bloomer_bvh = _build_grids_bvh([(g, True) for g in bloomer_grids])

        # Layer 1: Front-Window Petticoat ONLY (pi/2 - 0.56 .. pi/2 + 0.56, closed_u=False, zero back/flank triangles!)
        gb.current_slayer = 1
        pet_u = 18
        pet_tvs = [0.0, 0.12, 0.30, 0.56, 0.895, 0.915, 1.0]
        pet_a0, pet_a1 = math.pi * 0.5 - 0.56, math.pi * 0.5 + 0.56
        pet_angles = [pet_a0 + (pet_a1 - pet_a0) * (c / (pet_u - 1)) for c in range(pet_u)]
        pet_grid = []
        for tv in pet_tvs:
            row = []
            for c, ang in enumerate(pet_angles):
                z = 0.920 + (0.59 - 0.920) * tv
                da_f = abs(ang - math.pi * 0.5)
                tuck_in = _ss_sk(0.28, 0.41, da_f)
                r_cup = _r_cupola(z, ang)
                # In the open front window: sits smoothly inside R_cupola (-14 mm); beyond +-0.28..0.41 rad: tapers -36 mm inside!
                r_pet = r_cup - 0.014 - 0.036 * tuck_in + 0.005 * tv * (1.0 - tuck_in) * math.sin(ang * 18.0)
                p = Vector((r_pet * math.cos(ang), 0.005 + r_pet * math.sin(ang), z))
                row.append(ref.push_outside_body(p, off + (0.0 if tv <= 0.01 else 0.006)))
            pet_grid.append(row)
        _push_grid_outside_bvh(pet_grid, bloomer_bvh, min_clear=0.0055, skip_rows=1)
        gb.add_quad_grid(pet_grid, closed_u=False, mat="mat_cloth",
                         uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (1.0, 0.0),
                         uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True,
                         rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=True)

        # Layer 2: Front-Window Tulle Flounce ONLY (pi/2 - 0.56 .. pi/2 + 0.56, peeking below open front at z=0.575 m!)
        gb.current_slayer = 2
        pet_bvh = _build_grids_bvh([(g, True) for g in bloomer_grids] + [(pet_grid, False)])
        tulle_grid = []
        for tv in (0.0, 0.45, 1.0):
            row = []
            for c, ang in enumerate(pet_angles):
                z = 0.72 + (0.575 - 0.72) * tv
                da_f = abs(ang - math.pi * 0.5)
                tuck_in = _ss_sk(0.28, 0.41, da_f)
                r_tul = _r_cupola(z, ang) - 0.009 - 0.034 * tuck_in + 0.004 * tv * (1.0 - tuck_in) * math.sin(ang * 18.0)
                row.append(ref.push_outside_body(Vector((r_tul * math.cos(ang), 0.005 + r_tul * math.sin(ang), z)), off + 0.008))
            tulle_grid.append(row)
        _push_grid_outside_bvh(tulle_grid, pet_bvh, min_clear=0.0045, skip_rows=0)
        gb.add_quad_grid(tulle_grid, closed_u=False, mat="mat_sheer", uv2=(1.0, 0.0),
                         uv_y_range=(0.75, 1.0), wtag=1, double_sided=False, flip_normal=True)

        # Layer 3: Smooth Analytic Open-Front High-Low Crimson Overskirt (NO noisy cloth-sim valley pinches!)
        gb.current_slayer = 3
        sk_u = 46
        sk_tvs = [0.0, 0.07, 0.16, 0.30, 0.48, 0.66, 0.80, 0.895, 0.915, 1.0]
        a_start, a_end = math.pi * 0.5 + 0.44, math.pi * 2.5 - 0.44
        col_angles = [a_start + (a_end - a_start) * (c / (sk_u - 1)) for c in range(sk_u)]
        sk_grid = []
        for tv in sk_tvs:
            row = []
            for c, ang in enumerate(col_angles):
                tu = c / (sk_u - 1)
                edge_open = math.sin(min(1.0, min(tu, 1.0 - tu) / 0.18) * math.pi * 0.5)
                front_w = max(0.0, math.sin(ang))
                back_w = max(0.0, -math.sin(ang))
                hem_z = 0.23 + 0.44 * (front_w ** 1.20) + 0.14 * (1.0 - edge_open) - 0.02 * (back_w ** 1.5)
                z = 0.920 + (hem_z - 0.920) * tv
                tv_z = max(0.0, min(1.0, (0.920 - z) / (0.920 - 0.22)))
                bell_z = _bell_cup(tv_z)
                r_cup = _r_cupola(z, ang)
                # Depress sk_grid inward by -14 mm wherever covered by sw_grid (down to z_hem_sw & below high hip) -> 0 red-through-white bleed!
                sw_mask, z_hem_sw = _sw_hem_z_at(ang)
                under_sw = sw_mask * _ss_sk(z_hem_sw - 0.010, z_hem_sw + 0.035, z) * _ss_sk(0.895, 0.835, z) * (0.0 if tv <= 0.01 else 1.0)
                pl = (0.012 * math.sin(ang * 14.0) + 0.005 * math.sin(ang * 28.0 + 0.5)) * bell_z * edge_open * (1.0 - 0.85 * under_sw)
                r_sk = r_cup + pl - 0.014 * under_sw
                p = Vector((r_sk * math.cos(ang), 0.005 + r_sk * math.sin(ang), z))
                row.append(ref.push_outside_body(p, off + (0.0 if tv <= 0.01 else 0.012)))
            sk_grid.append(row)
        _push_grid_outside_bvh(sk_grid, bloomer_bvh, min_clear=0.016, skip_rows=1)
        gb.add_quad_grid(sk_grid, closed_u=False, mat="mat_cloth",
                         uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (0.0, 0.0),
                         uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True)
        _add_3d_piping_cord(gb, sk_grid[-1], radius=0.0030, closed=False, n_sides=4, mat="mat_cloth", uv2=(0.0, 1.0), uv_y=1.0, wtag=1)

        # Layer 4: White Scalloped U-Festoon Hip Swags wrapping 0.03 rad PAST sk_grid's front split (+24..38 mm outside sk_grid!)
        gb.current_slayer = 4
        for a0, a1 in ((math.pi * 0.5 + 0.41, math.pi * 1.5 - 0.12), (-math.pi * 0.5 + 0.12, math.pi * 0.5 - 0.41)):
            sw_grid = []
            for tv in (0.0, 0.08, 0.22, 0.46, 0.72, 0.895, 0.915, 1.0):
                row = []
                for c in range(24):
                    tu = c / 23.0
                    ang = a0 + (a1 - a0) * tu
                    festoon = math.sin(tu * math.pi) ** 1.25
                    z_hem_sw = 0.80 - 0.22 * festoon
                    z = 0.920 + (z_hem_sw - 0.920) * tv
                    r_cup = _r_cupola(z, ang)
                    # Smooth analytic silk cushion puff strictly >= +16..28 mm outside R_cupola (+42 mm over depressed sk_grid!)
                    cushion = 0.016 + 0.012 * _ss_sk(0.0, 0.10, tv) + 0.014 * math.sin(tv * math.pi) * (0.35 + 0.65 * festoon) + 0.003 * math.sin(tv * math.pi * 3.0) * festoon
                    r_sw = r_cup + cushion
                    row.append(ref.push_outside_body(Vector((r_sw * math.cos(ang), 0.005 + r_sw * math.sin(ang), z)), off + 0.018))
                sw_grid.append(row)
            _push_grid_outside_bvh(sw_grid, bloomer_bvh, min_clear=0.028, skip_rows=1)
            gb.add_quad_grid(sw_grid, closed_u=False, mat="mat_cloth",
                             uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (1.0, 0.0),
                             uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True,
                             rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=False)
        # Layer 5: 3D hip & rear bustle bows placed +16 mm outside R_sw (zero interference with sw_grid!)
        gb.current_slayer = 5
        for sgn in (-1.0, 1.0):
            hip_ang = math.pi * 0.5 + sgn * 0.72
            rad_h = Vector((math.cos(hip_ang), math.sin(hip_ang), 0.0))
            r_h = _r_cupola(0.85, hip_ang) + 0.036 + 0.022
            bow_pos = Vector((r_h * math.cos(hip_ang), 0.005 + r_h * math.sin(hip_ang), 0.85))
            _add_plush_3d_bow(gb, bow_pos, rad_h, scale=0.85, style="B",
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.055, with_rose=True, wtag=1)
        rad_b = Vector((0.0, -1.0, 0.0))
        r_b = _r_cupola(0.845, -math.pi * 0.5) + 0.026 + 0.016
        _add_plush_3d_bow(gb, Vector((0.0, 0.005 - r_b, 0.845)), rad_b,
                          scale=1.08, style="B", mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.10, with_rose=True, wtag=1)
        gb.current_slayer = 0

    elif item_id == "bottom_02b_boxpleat_laced_skort":
        # Convex box-pleated tournament mini-skort + modest inner bloomers + plush 3D hip bows
        z_waist, z_skirt_bot = 0.94, 0.56
        gb.add_skirt_mesh(z_waist=z_waist, z_hem=z_skirt_bot, flare_x=0.15, flare_y=0.15, n_u=36, n_v=6,
                          pleat_amp=0.015, pleat_freq=16,
                          uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else ((1.0, 0.0) if int(u * 16) % 2 == 0 else (0.0, 0.0)),
                          double_sided=False)
        for sgn in (-1.0, 1.0):
            _add_plush_3d_bow(gb, Vector((sgn * 0.145, 0.04, 0.91)), Vector((sgn, 0.25, 0.0)),
                              scale=0.68, style="B", mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.05, with_rose=False, wtag=1)

    elif item_id == "bottom_03a_centersplit_riding_skirt":
        # Ankle-length convex bell center-split riding skirt + modest inner bloomers + gold hem
        z_waist, z_skirt_bot = 0.95, 0.18
        gb.add_skirt_mesh(z_waist=z_waist, z_hem=z_skirt_bot, flare_x=0.22, flare_y=0.23, n_u=36, n_v=9,
                          pleat_amp=0.010, pleat_freq=10, open_front_rad=0.28,
                          uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.905 or u < 0.05 or u > 0.95) else (0.0, 0.0),
                          double_sided=False)

    elif item_id == "bottom_04b_aristocrat_knee_breeches":
        # High-waist gold-buttoned tailored knee-breeches (unified bifurcated Y-inseam shell from z=0.45..0.985 -> 0 crotch bag & razor-sharp bands!)
        _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.985,
            z_hem_mid=0.450,
            extra_off=0.0022,
            leg_puff_fn=lambda tv, ang, idamp: (0.015 * (math.sin(tv * math.pi) ** 0.85)) * idamp,
            glute_bridge=0.015,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.946)), Vector((0.0, 0.0, 1.0))),
                (Vector((0.0, 0.0, 0.488)), Vector((0.0, 0.0, 1.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (0.0, 1.0) if (fc.z > 0.946 or fc.z < 0.488) else (0.0, 0.0),
            uv_y_range=(0.38, 0.52),
        )
        for side in (-1, 1):
            for k in range(3):
                zk = 0.478 + k * 0.022
                lc = ref.leg_center(zk, side)
                gb.add_gem_or_button(
                    ref.push_outside_body(Vector((lc.x + side * 0.056, lc.y + 0.004, zk)), off + 0.005),
                    0.006, 0.006, 0.006, mat="mat_metal", uv2=(0.0, 1.0), segs=6,
                )

    elif item_id == "bottom_05b_lace_pumpkin_bloomers":
        # Gathered rounded anime pumpkin bloomers (unified bifurcated Y-inseam shell z=0.665..0.960 + sheer Chantilly lace cuffs -> 0 front apron bag!)
        _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.960,
            z_hem_mid=0.665,
            extra_off=0.0018,
            leg_puff_fn=lambda tv, ang, idamp: (
                (0.030 * (math.sin(tv * math.pi) ** 0.82) + 0.0035 * math.sin(tv * math.pi) * math.sin(ang * 8.0)) * idamp
            ),
            glute_bridge=0.016,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.924)), Vector((0.0, 0.0, 1.0))),
                (Vector((0.0, 0.0, 0.684)), Vector((0.0, 0.0, 1.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (1.0, 0.0) if (fc.z > 0.924 or fc.z < 0.684) else (0.0, 0.0),
            uv_y_range=(0.38, 0.52),
        )
        for side in (-1, 1):
            # Delicate 3.5 cm scalloped Chantilly lace ruffle trim at bottom thigh cuff (z=0.635..0.672 m)
            gb.add_leg_tube(
                0.635, 0.672, side, extra_off=0.0045, flare_bot=0.014, n_u=20, n_v=3,
                mat="mat_sheer", uv2=(1.0, 0.0), uv_y_range=(0.82, 1.0),
            )
            lc_b = ref.leg_center(0.670, side)
            gb.add_ribbon_bow(
                ref.push_outside_body(Vector((lc_b.x + side * 0.068, lc_b.y + 0.012, 0.670)), off + 0.006),
                Vector((float(side), 0.25, 0.0)).normalized(),
                scale=0.45, mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.032,
            )

    elif item_id == "bottom_06a_armored_tasset_skirt":
        # 4-plate articulated silver hip tassets (Layer 4) + split crimson tabard (Layer 1) + compact inner bloomers (Layer 0)
        z_waist, z_skirt_bot = 0.94, 0.40
        gb.current_slayer = 1
        gb.add_skirt_mesh(z_waist=0.94, z_hem=0.40, flare_x=0.11, flare_y=0.14, n_u=28, n_v=7,
                          open_front_rad=0.18, mat="mat_cloth",
                          uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.905 or u < 0.06 or u > 0.94) else (0.0, 0.0),
                          double_sided=False)
        gb.current_slayer = 0

    elif item_id == "bottom_07b_arcane_ombre_handkerchief":
        # Translucent layered asymmetric handkerchief-hem skirt (Layer 3) + opaque inner skirt (Layer 1) + compact bloomers (Layer 0)
        z_waist, z_skirt_bot = 0.95, 0.36
        gb.current_slayer = 1
        gb.add_skirt_mesh(z_waist=0.95, z_hem=0.46, flare_x=0.14, flare_y=0.14, n_u=32, n_v=6,
                          asymmetric_hem_amp=0.10, mat="mat_cloth", uv2=(0.0, 0.0), double_sided=False)
        gb.current_slayer = 3
        gb.add_skirt_mesh(z_waist=0.95, z_hem=0.34, flare_x=0.23, flare_y=0.23, n_u=34, n_v=7,
                          asymmetric_hem_amp=0.16, mat="mat_sheer",
                          uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (v, 0.0), double_sided=False)
        gb.current_slayer = 0

    elif item_id == "bottom_08a_swashbuckler_sash_trousers":
        # High-waist wide-leg palazzo trousers (unified bifurcated Y-inseam shell z=0.11..1.01 -> 0 crotch triangle & razor-sharp trim!) + bilateral hip sash tails
        _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=1.010,
            z_hem_mid=0.110,
            extra_off=0.0022,
            leg_puff_fn=lambda tv, ang, idamp: (0.010 * (tv ** 0.72) + 0.032 * (tv ** 1.35)) * (0.45 + 0.55 * idamp),
            glute_bridge=0.015,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.932)), Vector((0.0, 0.0, 1.0))),
                (Vector((0.0, 0.0, 0.148)), Vector((0.0, 0.0, 1.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (1.0, 0.0) if fc.z > 0.932 else ((0.0, 1.0) if fc.z < 0.148 else (0.0, 0.0)),
            uv_y_range=(0.38, 0.52),
        )
        z_waist, z_skirt_bot = 0.90, 0.36
        for sgn_ang, s_len in ((32.0, 0.54), (148.0, 0.34)):
            grid = []
            for r in range(7):
                tv = r / 6.0
                z = 0.90 - s_len * tv
                row = []
                for c in range(4):
                    tu = (c / 3.0) - 0.5
                    ang = math.radians(sgn_ang) + tu * 0.26
                    bp = ref.torso_ring_radius(0.92, ang)
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    p = Vector((bp.x, bp.y, z)) + rad * (off + 0.020 + 0.085 * tv)
                    row.append(ref.push_outside_body(p, off + 0.006))
                grid.append(row)
            gb.add_quad_grid(grid, mat="mat_cloth", uv2=(1.0, 0.0),
                             uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.86 else (1.0, 0.0),
                             uv_y_range=(0.0, 1.0), wtag=1, double_sided=True)

    elif item_id == "bottom_09a_pleated_idol_miniskirt":
        # B1: High-waist knife-pleated anime idol miniskirt + side gold buckle & twin contrast hem stripes
        z_waist, z_skirt_bot = 0.935, 0.675
        gb.add_skirt_mesh(
            z_waist=z_waist, z_hem=z_skirt_bot, flare_x=0.095, flare_y=0.095, n_u=40, n_v=6,
            pleat_amp=0.013, pleat_freq=20,
            uv2_fn=lambda co, u, v: (1.0, 0.0) if ((0.81 <= v <= 0.86) or (0.905 <= v <= 0.96)) else (0.0, 0.0),
            double_sided=False,
        )

    elif item_id == "bottom_09b_belted_aline_micromini":
        # B2: Sleek wrap-slit A-line micro-miniskirt + diagonal hip belt & gold O-ring clasp (0 crotch bag!)
        z_waist, z_skirt_bot = 0.928, 0.702
        # Custom A-line micro-mini grid with subtle front-right thigh wrap notch (ang ~ 0.32*pi)
        sk_u = 36
        sk_grid = []
        for tv in (0.0, 0.22, 0.50, 0.78, 0.90, 1.0):
            row = []
            for c in range(sk_u):
                ang = (2.0 * math.pi * c) / sk_u
                da_slit = abs(((ang - math.radians(62.0)) + math.pi) % (2.0 * math.pi) - math.pi)
                slit_lift = 0.042 * math.exp(-((da_slit / 0.18) ** 2))
                z_h = z_skirt_bot + slit_lift
                z = z_waist + (z_h - z_waist) * tv
                bw = ref.torso_ring_radius(z_waist, ang)
                bh = ref.torso_ring_radius(0.84, ang)
                rw = math.hypot(bw.x, bw.y - 0.005)
                rh = max(rw + 0.010, math.hypot(bh.x, bh.y - 0.005) + 0.012)
                r_tot = rw + (rh - rw) * min(1.0, tv / 0.45) + off + 0.003 + 0.052 * (tv ** 1.15)
                p = ref.push_outside_body(Vector((r_tot * math.cos(ang), 0.005 + r_tot * math.sin(ang), z)), off + 0.003)
                row.append(p)
            sk_grid.append(row)
        gb.add_quad_grid(
            sk_grid, closed_u=True, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.90 or abs(u - 0.17) < 0.025) else (0.0, 0.0),
            uv_y_range=(0.0, 0.85), wtag=1, double_sided=False, flip_normal=True,
            rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=True,
        )

    elif item_id == "bottom_10a_tiered_frill_miniskirt":
        # B3: 3-tier ruffled princess cake miniskirt (single continuous 3-tier stepped cupola + sheer lace bottom ruffle + hip-level bow!)
        gb.current_slayer = 0
        bloomer_grids = _add_modest_under_bloomers(gb, ref, off, uv2_body=(1.0, 0.0))
        bloomer_bvh = _build_grids_bvh([(g, True) for g in bloomer_grids])
        z_waist, z_skirt_bot = 0.926, 0.655
        gb.current_slayer = 1
        # Stepped 3-tier cake profile with smooth gluteal-cleft bridging (z_waist=0.926 < 0.94 so 0 corset overlap!)
        n_u_cake = 38
        cake_angs = [(2.0 * math.pi * c) / n_u_cake for c in range(n_u_cake)]
        raw_rw = [math.hypot(ref.torso_ring_radius(0.926, a).x, ref.torso_ring_radius(0.926, a).y - 0.005) for a in cake_angs]
        raw_rh = [
            max(raw_rw[i] + 0.014, math.hypot(ref.torso_ring_radius(0.85, a).x, ref.torso_ring_radius(0.85, a).y - 0.005) + 0.016)
            for i, a in enumerate(cake_angs)
        ]
        bridged_rh = [
            max(
                raw_rh[i],
                0.5 * (raw_rh[(i - 2) % n_u_cake] + raw_rh[(i + 2) % n_u_cake]),
                0.5 * (raw_rh[(i - 3) % n_u_cake] + raw_rh[(i + 3) % n_u_cake]) * 0.99,
                0.5 * (raw_rh[(i - 4) % n_u_cake] + raw_rh[(i + 4) % n_u_cake]) * 0.97,
            )
            for i in range(n_u_cake)
        ]
        tier_tvs = [0.0, 0.14, 0.31, 0.35, 0.50, 0.64, 0.68, 0.84, 0.92, 1.0]
        cake_grid = []
        for tv in tier_tvs:
            z = 0.926 + (0.672 - 0.926) * tv
            hip_t = min(1.0, tv / 0.32)
            hip_ease = hip_t * hip_t * (3.0 - 2.0 * hip_t)
            tier_i = 0 if tv < 0.33 else (1 if tv < 0.66 else 2)
            local_t = (tv / 0.31) if tier_i == 0 else (((tv - 0.35) / 0.29) if tier_i == 1 else ((tv - 0.68) / 0.32))
            local_t = max(0.0, min(1.0, local_t))
            step_flare = (0.003 + 0.028 * local_t) if tier_i == 0 else ((0.032 + 0.034 * local_t) if tier_i == 1 else (0.058 + 0.038 * local_t))
            row = []
            for c, ang in enumerate(cake_angs):
                base_r = raw_rw[c] + (bridged_rh[c] - raw_rw[c]) * hip_ease
                ruf = 0.0075 * (0.15 + 0.85 * local_t) * (tv ** 0.85) * math.sin(ang * (16 + tier_i * 4))
                rt = base_r + off + step_flare + ruf
                row.append(ref.push_outside_body(Vector((rt * math.cos(ang), 0.005 + rt * math.sin(ang), z)), off + (0.001 if tv < 0.05 else 0.010)))
            cake_grid.append(row)
        _push_grid_outside_bvh(cake_grid, bloomer_bvh, min_clear=0.016, skip_rows=1)
        gb.add_quad_grid(
            cake_grid, closed_u=True, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (0.30 <= v <= 0.34 or 0.63 <= v <= 0.67 or v >= 0.91) else ((1.0, 0.0) if (0.34 < v < 0.63) else (0.0, 0.0)),
            uv_y_range=(0.0, 0.92), wtag=1, double_sided=False, flip_normal=True,
            rolled_lip_mm=gb.rolled_lip_mm * 0.75, lip_inward=True,
        )
        # Delicate sheer Chantilly lace ruffle peeking below the 3rd cake tier (z=0.674 -> 0.642, same slayer=1!)
        lace_grid = []
        for r in range(3):
            tv_l = r / 2.0
            z_l = 0.674 + (0.642 - 0.674) * tv_l
            row_l = []
            for c, ang in enumerate(cake_angs):
                ruf_l = 0.009 * (0.3 + 0.7 * tv_l) * math.sin(ang * 24.0)
                rt_l = bridged_rh[c] + off + 0.094 + 0.020 * tv_l + ruf_l
                row_l.append(ref.push_outside_body(Vector((rt_l * math.cos(ang), 0.005 + rt_l * math.sin(ang), z_l)), off + 0.016))
            lace_grid.append(row_l)
        _push_grid_outside_bvh(lace_grid, bloomer_bvh, min_clear=0.018, skip_rows=0)
        gb.add_quad_grid(lace_grid, closed_u=True, mat="mat_sheer", uv2=(1.0, 0.0),
                         uv_y_range=(0.82, 1.0), wtag=1, double_sided=False, flip_normal=True)
        gb.current_slayer = 5
        bp_fb = ref.torso_ring_radius(0.896, math.pi * 0.5)
        _add_plush_3d_bow(gb, Vector((0.0, bp_fb.y + off + 0.022, 0.896)), Vector((0.0, 1.0, 0.0)),
                          scale=0.60, style="B", mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.042, with_rose=False, wtag=0)
        gb.current_slayer = 0

    elif item_id == "bottom_10b_highwaist_minishorts":
        # B4: Double-buttoned tailored high-waist minishorts + integrated razor-straight turned thigh cuffs (unified bifurcated Y-inseam -> 0 crotch bag!)
        loops_10b = _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.958,
            z_hem_mid=0.708,
            extra_off=0.0024,
            hem_flare=0.0042,
            cuff_band_h=0.024,
            cuff_step_out=0.0022,
            glute_bridge=0.016,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.928)), Vector((0.0, 0.0, 1.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (1.0, 0.0) if (fc.z > 0.928 or fc.z < 0.732) else (0.0, 0.0),
            uv_y_range=(0.38, 0.52),
            return_loops=True,
        )
        if loops_10b["waist"]:
            _add_3d_piping_cord(gb, loops_10b["waist"], radius=0.0012, closed=True, n_sides=4, mat="mat_cloth", uv2=(0.0, 1.0), uv_y=0.45, wtag=0)
        for sgn in (-1.0, 1.0):
            for zk in (0.878, 0.914):
                bp_btn = ref.torso_ring_radius(zk, math.pi * 0.5 - sgn * 0.28)
                gb.add_gem_or_button(
                    ref.push_outside_body(bp_btn + Vector((0.0, off + 0.0055, 0.0)), off + 0.0045),
                    0.006, 0.004, 0.006, mat="mat_metal", uv2=(0.0, 1.0), segs=6, wtag=0,
                )

    elif item_id == "bottom_11a_cuffed_satin_hotpants":
        # B5: Sculpted low/mid-rise cuffed satin hotpants + integrated razor-sharp waistband & turned cuffs (unified Y-inseam -> 0 tummy gap & 0 crotch bag!)
        w_slope_11a = 0.014 / 0.175
        w_no_11a = Vector((0.0, w_slope_11a, 1.0)).normalized()
        loops_11a = _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.916,
            z_hem_mid=0.720,
            extra_off=0.0024,
            front_waist_dip=0.014,
            hem_flare=0.0040,
            cuff_band_h=0.022,
            cuff_step_out=0.0022,
            glute_bridge=0.024,
            clamp_glute_cheeks=True,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.892)), w_no_11a),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (
                (1.0, 0.0)
                if ((fc.z + fc.y * w_slope_11a) > 0.892 or fc.z < 0.742)
                else (0.0, 0.0)
            ),
            uv_y_range=(0.38, 0.52),
            return_loops=True,
        )
        if loops_11a["waist"]:
            _add_3d_piping_cord(gb, loops_11a["waist"], radius=0.0013, closed=True, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), uv_y=0.45, wtag=0)
        bp_bt = ref.torso_ring_radius(0.892, math.pi * 0.5)
        gb.add_gem_or_button(
            ref.push_outside_body(Vector((0.0, bp_bt.y + off + 0.0055, 0.892)), off + 0.0045),
            0.007, 0.005, 0.007, mat="mat_metal", uv2=(0.0, 1.0), wtag=0,
        )

    elif item_id == "bottom_11b_dolphin_racing_shorts":
        # B6: Sporty rounded side-split dolphin sprinter minishorts + razor-sharp white athletic binding & waist bow (0 fringe spikes & 0 crotch bag!)
        d_arch = 0.052
        d_slope = d_arch / 0.140
        loops_11b = _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.930,
            z_hem_mid=0.718,
            extra_off=0.0024,
            dolphin_side_arch=d_arch,
            dolphin_binding_h=0.017,
            hem_flare=0.0034,
            glute_bridge=0.024,
            clamp_glute_cheeks=True,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.908)), Vector((0.0, 0.0, 1.0))),
                (Vector((0.0, 0.012, 0.82)), Vector((0.0, 1.0, 0.0))),
                (Vector((0.0, -0.012, 0.82)), Vector((0.0, 1.0, 0.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (
                (1.0, 0.0)
                if (
                    fc.z > 0.908
                    or (abs(fc.y) < 0.012 and abs(fc.x) > 0.088)
                    or fc.z < (0.718 + d_slope * max(0.0, abs(fc.x) - 0.015) + 0.017)
                )
                else (0.0, 0.0)
            ),
            uv_y_range=(0.38, 0.52),
            return_loops=True,
        )
        if loops_11b["waist"]:
            _add_3d_piping_cord(gb, loops_11b["waist"], radius=0.0013, closed=True, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), uv_y=0.45, wtag=0)
        bp_dw = ref.torso_ring_radius(0.918, math.pi * 0.5)
        _add_plush_3d_bow(
            gb, Vector((0.0, bp_dw.y + off + 0.013, 0.918)), Vector((0.0, 1.0, 0.0)),
            scale=0.34, style="A", mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.026, with_rose=False, wtag=0,
        )

    elif item_id == "bottom_12a_sideslit_pencil_skirt":
        # B7: Sleek body-skimming high-slit pencil midi skirt + draped gold hip chain (waist tucked +2.2mm inside corsets, 0 crotch bag!)
        gb.add_ring_band(0.935, 0.975, extra_off=0.0014, n_u=30, n_v=2, mat="mat_cloth", uv2=(0.0, 1.0), wtag=0)
        n_u_p, n_v_p = 38, 7
        hip_grid = []
        for r in range(n_v_p):
            tv_h = r / (n_v_p - 1)
            z_h = 0.945 + (0.735 - 0.945) * tv_h
            # Keep z >= 0.885 at +2.2mm (strictly inside MID_TOP corsets!), flare smoothly to +8.5mm below z <= 0.83!
            t_hip = min(1.0, max(0.0, (0.885 - z_h) / 0.065))
            extra_h = 0.0022 + 0.0065 * (t_hip * t_hip * (3.0 - 2.0 * t_hip))
            h_row = []
            for c in range(n_u_p):
                ang_h = math.pi * 0.5 + (2.0 * math.pi * c) / n_u_p
                bp_h = ref.torso_ring_radius(z_h, ang_h)
                rad_h = Vector((math.cos(ang_h), math.sin(ang_h), 0.0))
                p_h = ref.push_outside_body(bp_h + rad_h * (off + extra_h), off + extra_h * 0.65)
                h_row.append(p_h)
            hip_grid.append(h_row)
        gb.add_quad_grid(hip_grid, closed_u=True, mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.0, 0.25), wtag=0, double_sided=False, flip_normal=True)
        slit_c = math.radians(122.0)
        slit_half = 0.24
        p_u = 34
        p_grid = []
        for r in range(8):
            tv = r / 7.0
            z = 0.745 + (0.455 - 0.745) * tv
            row = []
            for c in range(p_u):
                tu = c / (p_u - 1)
                ang = (slit_c + slit_half * (0.25 + 0.75 * tv)) + (2.0 * math.pi - 2.0 * slit_half * (0.25 + 0.75 * tv)) * tu
                bh = ref.torso_ring_radius(0.78, ang)
                bh_l = ref.torso_ring_radius(0.78, ang - 0.28)
                bh_r = ref.torso_ring_radius(0.78, ang + 0.28)
                rh = max(
                    math.hypot(bh.x, bh.y - 0.005),
                    0.5 * (math.hypot(bh_l.x, bh_l.y - 0.005) + math.hypot(bh_r.x, bh_r.y - 0.005)),
                )
                # Gentle tapered pencil contour (slightly narrower at knee while clearing both legs cleanly!)
                r_p = rh + off + 0.013 - 0.005 * tv
                p = ref.push_outside_body(Vector((r_p * math.cos(ang), 0.005 + r_p * math.sin(ang), z)), off + 0.009)
                row.append(p)
            p_grid.append(row)
        gb.add_quad_grid(
            p_grid, closed_u=False, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v > 0.90 or u < 0.04 or u > 0.96) else (0.0, 0.0),
            uv_y_range=(0.25, 0.95), wtag=0, double_sided=True, flip_normal=True,
            rolled_lip_mm=gb.rolled_lip_mm * 0.75, lip_inward=True,
        )
        # Draped gold hip chain bridging across the top of the side slit
        ch_pts = []
        for k in range(7):
            tk = k / 6.0
            a_k = (slit_c - 0.30) + 0.60 * tk
            z_k = 0.755 - 0.028 * math.sin(tk * math.pi)
            bpk = ref.torso_ring_radius(0.78, a_k)
            rk = math.hypot(bpk.x, bpk.y - 0.005) + off + 0.017
            ch_pts.append(ref.push_outside_body(Vector((rk * math.cos(a_k), 0.005 + rk * math.sin(a_k), z_k)), off + 0.012))
        _add_3d_piping_cord(gb, ch_pts, radius=0.0022, closed=False, n_sides=4, mat="mat_metal", uv2=(0.0, 1.0), wtag=0)
        gb.add_gem_or_button(ch_pts[3] + Vector((0.0, 0.002, -0.008)), 0.007, 0.005, 0.009, mat="mat_metal", uv2=(0.0, 1.0), wtag=0)

    elif item_id == "bottom_12b_sleek_riding_leggings":
        # B8: Full-length form-fitting high-waist riding leggings + razor-sharp V-waist yoke & gold side-seam piping (single seamless waist-to-ankle shell!)
        w_slope_12b = 0.016 / 0.175
        w_no_12b = Vector((0.0, w_slope_12b, 1.0)).normalized()
        _add_sculpted_anime_shorts_shell(
            gb, ref,
            z_top_mid=0.968,
            z_hem_mid=0.088,
            extra_off=0.0018,
            front_waist_dip=0.016,
            glute_bridge=0.014,
            color_cut_planes=[
                (Vector((0.0, 0.0, 0.928)), w_no_12b),
                (Vector((0.0, 0.0, 0.132)), Vector((0.0, 0.0, 1.0))),
                (Vector((0.0, 0.012, 0.45)), Vector((0.0, 1.0, 0.0))),
                (Vector((0.0, -0.012, 0.45)), Vector((0.0, 1.0, 0.0))),
            ],
            mat="mat_cloth",
            uv2_fn=lambda fc, ux, tv: (
                (1.0, 0.0)
                if (fc.z + fc.y * w_slope_12b) > 0.928
                else ((0.0, 1.0) if (fc.z < 0.132 or (abs(fc.y) < 0.012 and abs(fc.x) > 0.046 and fc.z < 0.88)) else (0.0, 0.0))
            ),
            uv_y_range=(0.38, 0.52),
        )

    # =========================================================================
    # LAYER 5A: LEGWEAR (8 items — Smooth High-Density Leg Tubes, Clean Silk UV Band 0.38..0.52!)
    # =========================================================================
    elif item_id == "leg_01b_twinbow_thigh_highs":
        # V3 Court Rose: Clean silk thigh-highs (z=0.02..0.56 m Zettai Ryoiki!) + sleek lace welt & compact outer-front 3D bows
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.520, side, extra_off=0.0004, n_u=22, n_v=11,
                            mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.38, 0.52))
            gb.add_leg_tube(0.515, 0.560, side, extra_off=0.0010, n_u=22, n_v=3,
                            mat="mat_sheer", uv2=(1.0, 0.0), ruffle_top=0.0010, uv_y_range=(0.82, 1.0))
            lc = ref.leg_center(0.538, side)
            out_dir = Vector((float(side) * 0.72, 0.69, 0.0)).normalized()
            hit, _, _, _ = ref.bvh.ray_cast(lc + out_dir * 0.095, -out_dir, 0.125)
            bp_b = hit if (hit is not None and hit.x * side > 0.0) else (lc + out_dir * 0.068)
            bow_p = ref.push_outside_body(bp_b + out_dir * 0.0018, off + 0.0010)
            gb.add_ribbon_bow(bow_p, out_dir, scale=0.36, mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.024)

    elif item_id == "leg_02a_goldclip_garter_hose":
        # Sheer stockings + lace thigh welt + gold-clip garter straps
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.64, side, extra_off=0.0004, n_u=20, n_v=10,
                            mat="mat_sheer", uv2=(0.0, 0.0), uv_y_range=(0.38, 0.52))
            gb.add_leg_tube(0.63, 0.68, side, extra_off=0.0032, n_u=20, n_v=3,
                            mat="mat_sheer", uv2=(1.0, 0.0), uv_y_range=(0.82, 1.0))
        gb.add_ring_band(0.90, 0.935, extra_off=0.003, n_u=24, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0))
        for side in (-1, 1):
            for fy in (1.0, -1.0):
                lc_top = ref.leg_center(0.90, side)
                lc_bot = ref.leg_center(0.67, side)
                p0 = ref.push_outside_body(Vector((lc_top.x + side * 0.02, lc_top.y + fy * 0.088, 0.90)), off + 0.004)
                p1 = ref.push_outside_body(Vector((lc_bot.x + side * 0.01, lc_bot.y + fy * 0.068, 0.67)), off + 0.004)
                _add_3d_piping_cord(gb, [p0, p1], radius=0.0035, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=0)
                gb.add_box_detail(p1, Vector((0.014, 0.008, 0.016)), mat="mat_metal", uv2=(0.0, 1.0))

    elif item_id == "leg_03b_goldpiped_velvet_tights":
        # Opaque royal velvet tights (tight body-conforming pelvis shell inside BOTTOM + clean leg tubes + gold piping)
        gb.add_body_shell(lambda c, n, p: 0.78 <= c.z <= 0.94 and abs(c.x) < 0.24, mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0))
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.80, side, extra_off=0.0005, n_u=20, n_v=12,
                            mat="mat_cloth",
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if (abs(co.y) < 0.012 and abs(co.x) > 0.05) else (0.0, 0.0),
                            uv_y_range=(0.38, 0.52))

    elif item_id == "leg_04b_ribbed_anklewamer_tights":
        # Dark riding tights (tight body-conforming pelvis shell inside BOTTOM) + cream ribbed knit ankle-stirrup warmers
        gb.add_body_shell(lambda c, n, p: 0.78 <= c.z <= 0.94 and abs(c.x) < 0.24, mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0))
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.80, side, extra_off=0.0005, n_u=16, n_v=9,
                            mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.38, 0.52))
            gb.add_leg_tube(0.08, 0.34, side, extra_off=0.0014, flare_bot=0.0005, n_u=14, n_v=4,
                            mat="mat_cloth", uv2=(1.0, 0.0),
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.14 else (1.0, 0.0), uv_y_range=(0.38, 0.50))

    elif item_id == "leg_05a_starlight_sparkle_hose":
        # Ombre sparkle tulle thigh-highs
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.68, side, extra_off=0.0005, n_u=20, n_v=10,
                            mat="mat_sheer",
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (max(0.0, min(1.0, 1.0 - v)), 0.0),
                            uv_y_range=(0.38, 0.54))

    elif item_id == "leg_06a_rebel_asymmetric_stripes":
        # Asymmetric left striped thigh-high (-X) + right ankle band (+X) + thigh strap buckle
        gb.add_leg_tube(0.02, 0.72, -1, extra_off=0.0005, n_u=20, n_v=12,
                        mat="mat_cloth",
                        uv2_fn=lambda co, u, v: (1.0, 0.0) if int(co.z * 26.0) % 2 == 0 else (0.0, 0.0),
                        uv_y_range=(0.38, 0.52))
        gb.add_leg_tube(0.02, 0.24, 1, extra_off=0.0005, n_u=18, n_v=5,
                        mat="mat_cloth",
                        uv2_fn=lambda co, u, v: (1.0, 0.0) if int(co.z * 26.0) % 2 == 0 else (0.0, 0.0),
                        uv_y_range=(0.38, 0.52))
        gb.add_leg_tube(0.64, 0.69, 1, extra_off=0.004, n_u=16, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.38, 0.50))
        lc = ref.leg_center(0.665, 1)
        gb.add_box_detail(Vector((lc.x + 0.070, lc.y + 0.01, 0.665)), Vector((0.010, 0.018, 0.022)), mat="mat_metal", uv2=(0.0, 1.0))

    elif item_id == "leg_07b_frilled_lace_kneesocks":
        # White knee-high socks + sleek ruffled lace cuffs (stays cleanly inside fitted trousers!)
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.48, side, extra_off=0.0004, n_u=20, n_v=9,
                            mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.38, 0.52))
            gb.add_leg_tube(0.45, 0.505, side, extra_off=0.0010, n_u=20, n_v=3, mat="mat_sheer",
                            uv2=(1.0, 0.0), ruffle_top=0.0012, uv_y_range=(0.82, 1.0))

    elif item_id == "leg_08a_knight_maille_chausses":
        # Silver chainmaille hose (tight body-conforming pelvis shell inside BOTTOM)
        gb.add_body_shell(lambda c, n, p: 0.78 <= c.z <= 0.92 and abs(c.x) < 0.24, mat="mat_metal", uv2_fn=lambda co: (0.0, 0.0))
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.80, side, extra_off=0.0005, n_u=20, n_v=11,
                            mat="mat_metal",
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if (abs(co.z - 0.53) < 0.025) else (0.0, 0.0),
                            uv_y_range=(0.38, 0.52))

    elif item_id == "leg_09a_frilly_lace_ankle_socks":
        # L1: Cute bobby ankle socks + sleek ruffled Chantilly lace cuff (stays 100% inside ankle/tall boots & fitted trousers!)
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.192, side, extra_off=0.0004, n_u=20, n_v=6,
                            mat="mat_cloth",
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.14 else (0.0, 0.0),
                            uv_y_range=(0.38, 0.52))
            gb.add_leg_tube(0.180, 0.220, side, extra_off=0.0009, n_u=20, n_v=3,
                            mat="mat_sheer", uv2=(1.0, 0.0), ruffle_top=0.0010, uv_y_range=(0.82, 1.0))

    elif item_id == "leg_09b_diamond_fishnet_tights":
        # L2: Classic diamond-mesh fishnet stockings + opaque satin thigh welt band (0 pelvis/glute-cleft crease!)
        for side in (-1, 1):
            gb.add_leg_tube(0.02, 0.665, side, extra_off=0.0005, n_u=20, n_v=11,
                            mat="mat_sheer", uv2=(0.0, 0.0), uv_y_range=(0.0, 1.0))
            gb.add_leg_tube(0.652, 0.692, side, extra_off=0.0010, n_u=20, n_v=3,
                            mat="mat_cloth",
                            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.22 else (1.0, 0.0),
                            uv_y_range=(0.38, 0.48))

    elif item_id == "leg_10a_jeweled_thigh_garter":
        # L3: Asymmetric single-leg (left thigh, -X) sleek lace & ruby-gem garter (<= 4.2 mm profile clears knee-breeches!)
        gb.add_leg_tube(0.585, 0.638, -1, extra_off=0.0009, n_u=24, n_v=4,
                        mat="mat_sheer", uv2=(0.0, 0.0), ruffle_top=0.0010, uv_y_range=(0.80, 1.0))
        gb.add_leg_tube(0.604, 0.622, -1, extra_off=0.0014, n_u=22, n_v=2,
                        mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.38, 0.48))
        lc_g = ref.leg_center(0.613, -1)
        out_g = Vector((-0.55, 0.83, 0.0)).normalized()
        hit_g, _, _, _ = ref.bvh.ray_cast(lc_g + out_g * 0.10, -out_g, 0.12)
        bp_g = hit_g if hit_g is not None else (lc_g + out_g * 0.068)
        gem_p = ref.push_outside_body(bp_g + out_g * 0.0016, off + 0.0014)
        gb.add_ribbon_bow(gem_p, out_g, scale=0.30, mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.020)
        gb.add_gem_or_button(gem_p + out_g * 0.0018, 0.007, 0.0018, 0.0085, mat="mat_metal", uv2=(0.0, 1.0), wtag=0)

    # =========================================================================
    # LAYER 5B: GLOVES (8 items)
    # =========================================================================
    elif item_id == "glove_01b_bridal_lace_sleeves":
        # V3 Court Rose: Sculpted bridal lace forearm sleeves (t=0.48..1.03) + +4.5 mm upper-elbow cuff clearance + scalloped ruffle + 3D elbow bows
        for side in (-1, 1):
            gb.add_arm_sleeve(
                0.48, 1.03, side, n_u=18, n_v=10,
                puff_fn=lambda tv: (0.0105 * (1.0 - tv) ** 1.6) + 0.0020,
                mat="mat_sheer",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.10 or v > 0.90) else (0.0, 0.0),
                uv_y_range=(0.0, 1.0), open_cuff_ruffle=0.0,
            )
            gb.add_arm_sleeve(
                0.46, 0.52, side, n_u=18, n_v=3,
                puff_fn=lambda tv: 0.014 * (1.0 - tv) + 0.005,
                mat="mat_sheer", uv2=(1.0, 0.0), uv_y_range=(0.82, 1.0), open_cuff_ruffle=0.005,
            )
            c_e, tang, up, fwd = ref.arm_center_and_frame(0.49, side)
            _add_plush_3d_bow(gb, c_e + up * 0.049, up, scale=0.42, style="B",
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.025, with_rose=False, wtag=0)

    elif item_id == "glove_02b_cuffed_falconer_gauntlets":
        # Folded-cuff buckled leather riding gloves (+2.5 mm dorsal/palmar/webbing clearance)
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.34, mat="mat_cloth",
                          uv2_fn=lambda co: (1.0, 0.0) if abs(co.x) < 0.39 else (0.0, 0.0),
                          deform_fn=lambda co, n: co + n * (0.0025 if (abs(co.x) > 0.45 and abs(n.z) > 0.30) else 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(0.62, 0.80, side, n_u=12, n_v=3,
                              puff_fn=lambda tv: 0.012 * (1.0 - tv) + 0.005,
                              mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.0))
            c, tang, up, fwd = ref.arm_center_and_frame(0.72, side)
            gb.add_box_detail(c + up * 0.044, Vector((0.016, 0.016, 0.010)), mat="mat_metal", uv2=(0.0, 1.0))

    elif item_id == "glove_03b_valkyrie_demi_gauntlets":
        # Fluted silver-gold forearm demi-gauntlets mat_metal over fingerless maille
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.41 and ref.arm_t(c, -1 if c.x < 0 else 1) <= 1.10,
                          mat="mat_cloth", uv2_fn=lambda co: (1.0, 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(0.56, 0.96, side, n_u=12, n_v=5,
                              puff_fn=lambda tv: 0.010 * (1.0 - 0.3 * tv),
                              mat="mat_metal",
                              uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.16 or v > 0.84) else (0.0, 0.0),
                              uv_y_range=(0.0, 0.0))

    elif item_id == "glove_04b_buckle_brawler_gloves":
        # Fingerless leather gloves + double buckled wrist wraps
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.40 and ref.arm_t(c, -1 if c.x < 0 else 1) <= 1.08,
                          mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0))
        for side in (-1, 1):
            for tw in (0.82, 0.92):
                gb.add_arm_sleeve(tw - 0.03, tw + 0.03, side, n_u=12, n_v=2, puff_fn=lambda tv: 0.006, mat="mat_cloth", uv2=(1.0, 0.0))
                c, tang, up, fwd = ref.arm_center_and_frame(tw, side)
                gb.add_box_detail(c + up * 0.038, Vector((0.014, 0.014, 0.009)), mat="mat_metal", uv2=(0.0, 1.0))

    elif item_id == "glove_05b_sheer_ruffle_wristlets":
        # Detached double-ruffle translucent bell wristlets mat_sheer
        for side in (-1, 1):
            gb.add_arm_sleeve(0.76, 0.98, side, n_u=14, n_v=5, mat="mat_sheer",
                              puff_fn=lambda tv: 0.005 + 0.026 * (tv ** 1.4),
                              uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.85 else (1.0, 0.0),
                              uv_y_range=(0.0, 0.85), open_cuff_ruffle=0.010)
            c, tang, up, fwd = ref.arm_center_and_frame(0.78, side)
            gb.add_ribbon_bow(c + up * 0.038, up, scale=0.65, mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.028)

    elif item_id == "glove_06a_ermine_velvet_gloves":
        # Velvet gloves + spotted ermine cuffs (pattern_id=5, +2.5 mm dorsal/palmar/webbing clearance)
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.36, mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0),
                          deform_fn=lambda co, n: co + n * (0.0025 if (abs(co.x) > 0.45 and abs(n.z) > 0.30) else 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(0.68, 0.82, side, n_u=14, n_v=3, puff_fn=lambda tv: 0.013, mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.0))

    elif item_id == "glove_07a_arcane_rune_wraps":
        # Crossed silk & engraved gold cuff arm-wraps
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.30 and ref.arm_t(c, -1 if c.x < 0 else 1) <= 1.06,
                          mat="mat_cloth",
                          uv2_fn=lambda co: (1.0, 0.0) if int(abs(co.x) * 40.0) % 2 == 0 else (0.0, 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(0.88, 0.96, side, n_u=12, n_v=2, puff_fn=lambda tv: 0.008, mat="mat_metal", uv2=(0.0, 1.0), uv_y_range=(0.0, 0.0))

    elif item_id == "glove_08b_aristocrat_bow_gloves":
        # Short court gloves + pleated lace & bow cuffs (+2.5 mm dorsal/palmar/webbing clearance)
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.42, mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0),
                          deform_fn=lambda co, n: co + n * (0.0025 if (abs(co.x) > 0.45 and abs(n.z) > 0.30) else 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(0.84, 0.94, side, n_u=14, n_v=3, puff_fn=lambda tv: 0.014 * (1.0 - tv),
                              mat="mat_sheer", uv2=(1.0, 0.0), open_cuff_ruffle=0.008, uv_y_range=(0.0, 0.6))
            c, tang, up, fwd = ref.arm_center_and_frame(0.88, side)
            gb.add_ribbon_bow(c + up * 0.040, up, scale=0.65, mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.025)

    elif item_id == "glove_09a_satin_opera_gloves":
        # G1: Formal elbow-length satin evening opera gloves + folded upper-arm cuff & 3 pearl wrist buttons
        gb.add_body_shell(lambda c, n, p: abs(c.x) > 0.38, mat="mat_cloth", uv2_fn=lambda co: (0.0, 0.0),
                          deform_fn=lambda co, n: co + n * (0.0025 if (abs(co.x) > 0.45 and abs(n.z) > 0.30) else 0.0))
        for side in (-1, 1):
            gb.add_arm_sleeve(
                0.38, 0.88, side, n_u=16, n_v=8,
                puff_fn=lambda tv: 0.0045 if tv > 0.14 else 0.0075,
                mat="mat_cloth",
                uv2_fn=lambda co, u, v: (1.0, 0.0) if v < 0.14 else (0.0, 0.0),
                uv_y_range=(0.0, 0.35),
            )
            for k in range(3):
                c_w, tang_w, up_w, fwd_w = ref.arm_center_and_frame(0.80 + k * 0.05, side)
                btn_p = ref.push_outside_body(c_w + up_w * 0.036, off + 0.004)
                gb.add_gem_or_button(btn_p, 0.0042, 0.0042, 0.0042, mat="mat_metal", uv2=(0.0, 1.0), segs=6)

    elif item_id == "glove_09b_detached_puff_armwarmers":
        # G2: Anime idol detached sheer/satin puff forearm sleeves + upper & wrist ribbon cuffs & bows (bare hands!)
        for side in (-1, 1):
            gb.add_arm_sleeve(
                0.46, 0.94, side, n_u=18, n_v=9,
                puff_fn=lambda tv: 0.005 + 0.024 * (math.sin(tv * math.pi) ** 0.85),
                mat="mat_sheer",
                uv2_fn=lambda co, u, v: (1.0, 0.0) if (v < 0.14 or v > 0.86) else (0.0, 0.0),
                uv_y_range=(0.0, 0.85), open_cuff_ruffle=0.005,
            )
            c_top, _, up_t, _ = ref.arm_center_and_frame(0.48, side)
            _add_plush_3d_bow(gb, ref.push_outside_body(c_top + up_t * 0.046, off + 0.005), up_t,
                              scale=0.38, style="B", mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.024, with_rose=False, wtag=0)

    # =========================================================================
    # FOOTWEAR: SHOES (8 items)
    # =========================================================================
    elif item_id == "shoe_01a_courser_buckled_boots":
        for side in (-1, 1):
            _vs = len(gb.bm.verts)
            gb.add_shoe_base(side, height_z=0.435, heel_h=0.022, mat_upper="mat_cloth", buckles=2)
            # Flared cavalier top cuff (+16.5 mm clearance) so tucked knee-breeches (z=0.44m) NEVER poke through under stride knee flexion!
            gb.add_leg_tube(0.375, 0.458, side, extra_off=0.0165, flare_bot=-0.0055, n_u=18, n_v=3, mat="mat_cloth", uv2=(1.0, 0.0))
            gb.stamp_and_clamp_side_from(_vs, side, 0.0036)

    elif item_id == "shoe_01b_brocade_laced_tallboots":
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.46, heel_h=0.028, mat_upper="mat_cloth", ribbon_laces=True)

    elif item_id == "shoe_02a_valkyrie_winged_sabatons":
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.50, heel_h=0.018, mat_upper="mat_metal", mat_sole="mat_metal", winged_knee=True)

    elif item_id == "shoe_02b_paladin_heeled_halfgreaves":
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.38, heel_h=0.036, mat_upper="mat_metal", mat_sole="mat_metal", buckles=1)

    elif item_id == "shoe_03a_court_ribbon_heels":
        # V3 Court Rose: Single continuous closed-loop rounded-almond satin Mary-Jane Court Ribbon Pump (0 spikes/horns!)
        gb_p, _, _, _, _, _, _ = _build_court_rose_item("shoe_03a", "B", ref)
        gb_p.name = item_id
        gb = gb_p

    elif item_id == "shoe_03b_jewel_maryjane_pumps":
        # V3 Smooth closed-loop Mary-Jane Jewel Pump (zero spikes/horns)
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.085, heel_h=0.036, mat_upper="mat_cloth", mary_jane_strap=True)

    elif item_id == "shoe_04a_swashbuckler_buckle_ankles":
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.22, heel_h=0.024, mat_upper="mat_cloth", buckles=2)

    elif item_id == "shoe_04b_aviator_shearling_boots":
        for side in (-1, 1):
            gb.add_shoe_base(side, height_z=0.24, heel_h=0.020, mat_upper="mat_cloth", shearling_cuff=True, buckles=1)

    elif item_id == "shoe_05a_strappy_stiletto_sandals":
        # S1: Open-toe high-heel gala sandals + front forefoot strap + heel cup + criss-cross ankle ribbons
        for side in (-1, 1):
            _vs = len(gb.bm.verts)
            fverts = [v for v in ref.verts if v.z < 0.088 and (v.x * side > 0.01)]
            fy_min, fy_max = min(v.y for v in fverts), max(v.y for v in fverts)
            fy_mid = 0.5 * (fy_min + fy_max)
            heel_vs = [v for v in fverts if v.y <= fy_mid]
            fore_vs = [v for v in fverts if v.y > fy_mid]
            cx_heel = 0.5 * (min(v.x for v in heel_vs) + max(v.x for v in heel_vs))
            cx_fore = 0.5 * (min(v.x for v in fore_vs) + max(v.x for v in fore_vs))
            half_w = max(
                0.5 * (max(v.x for v in heel_vs) - min(v.x for v in heel_vs)) + 0.011,
                0.5 * (max(v.x for v in fore_vs) - min(v.x for v in fore_vs)) + 0.013,
            )
            y_back, y_front = fy_min - 0.008, fy_max + 0.012
            foot_len = max(0.16, y_front - y_back)
            y_mid = 0.5 * (y_back + y_front)
            n_u = 20

            def _sandal_plan(ang: float, sr: float = 1.0):
                sy, ca = math.sin(ang), math.cos(ang)
                tl = 0.5 * (sy + 1.0)
                cxt = cx_heel + (cx_fore - cx_heel) * tl
                wp = max(0.70, min(1.05, 0.82 * math.exp(-((tl / 0.24) ** 2)) + 0.72 * math.exp(-(((tl - 0.38) / 0.18) ** 2))
                                   + 1.03 * math.exp(-(((tl - 0.68) / 0.24) ** 2)) + 0.78 * math.exp(-(((tl - 0.94) / 0.15) ** 2))))
                return cxt + ca * half_w * wp * sr, y_mid + sy * (foot_len * 0.5) * sr, tl

            # Sleek sandal footbed sole (-0.011..-0.002 m so BVH clearance never lifts sole into bare toes!)
            s_grid = []
            for zr, sr in [(-0.012, 0.96), (-0.006, 1.01), (-0.001, 1.00)]:
                s_grid.append([Vector((_sandal_plan((ci / n_u) * 2 * math.pi, sr)[0],
                                       _sandal_plan((ci / n_u) * 2 * math.pi, sr)[1], zr)) for ci in range(n_u)])
            gb.add_quad_grid(s_grid, closed_u=True, mat="mat_cloth", uv2=(0.0, 1.0), uv_y_range=(0.40, 0.45))
            # Stiletto heel post under rear heel
            st_grid = []
            for zh, sr in [(-0.014, 0.34), (-0.007, 0.52), (-0.001, 0.76)]:
                st_grid.append([Vector((cx_heel + math.cos(2 * math.pi * ci / 10) * (half_w * 0.45 * sr),
                                        (y_back + 0.016) + math.sin(2 * math.pi * ci / 10) * (0.016 * sr), zh)) for ci in range(10)])
            gb.add_quad_grid(st_grid, closed_u=True, mat="mat_metal", uv2=(0.0, 1.0), uv_y_range=(0.40, 0.45))
            # Open-toe forefoot bridge strap (leaves front toes visible!)
            for dy_s, pal_s in ((-0.006, (0.0, 0.0)), (0.010, (1.0, 0.0))):
                st_pts = []
                for k in range(9):
                    ak = (k / 8.0) * math.pi
                    sx = cx_fore + math.cos(ak) * (half_w * 1.02)
                    sy = y_mid + foot_len * 0.16 + dy_s
                    sz = 0.004 + math.sin(ak) * 0.044
                    st_pts.append(ref.push_outside_body(Vector((sx, sy, sz)), off + 0.003))
                _add_3d_piping_cord(gb, st_pts, radius=0.0046, closed=False, n_sides=5, mat="mat_cloth", uv2=pal_s, wtag=0)
            # Rounded back heel cup
            hc_grid = []
            for r in range(4):
                tv = r / 3.0
                row = []
                for c in range(11):
                    ak = math.pi + (c / 10.0) * math.pi  # rear semicircle
                    px, py, _ = _sandal_plan(ak, 1.02 - 0.08 * tv)
                    row.append(ref.push_outside_body(Vector((px, py, 0.002 + 0.072 * tv)), off + 0.0025))
                hc_grid.append(row)
            gb.add_quad_grid(hc_grid, closed_u=False, mat="mat_cloth", uv2=(0.0, 0.0), uv_y_range=(0.38, 0.50), double_sided=True)
            # Criss-cross ankle straps + gold side buckle
            for r_dir in (-1.0, 1.0):
                r_pts = []
                for k in range(14):
                    tk = k / 13.0
                    zk = 0.082 + 0.115 * tk
                    lc = ref.leg_center(zk, side)
                    ang = math.pi * 0.5 + r_dir * tk * math.pi * 1.55
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    ray_d = min(0.072, max(0.048, abs(lc.x) - 0.002))
                    hit, _, _, _ = ref.bvh.ray_cast(lc + rad * ray_d, -rad, ray_d + 0.04)
                    bp = hit if (hit is not None and hit.x * side > -0.005) else (lc + rad * 0.036)
                    r_pts.append(ref.push_outside_body(bp + rad * (off + 0.003), off + 0.0025))
                _add_3d_piping_cord(gb, r_pts, radius=0.0028, closed=False, n_sides=4, mat="mat_cloth", uv2=(1.0, 0.0), wtag=0)
            lc_b = ref.leg_center(0.188, side)
            gb.add_gem_or_button(ref.push_outside_body(lc_b + Vector((side * 0.045, 0.010, 0.0)), off + 0.005),
                                 0.007, 0.007, 0.008, mat="mat_metal", uv2=(0.0, 1.0), wtag=0)
            gb.stamp_and_clamp_side_from(_vs, side, 0.0036)

    elif item_id == "shoe_05b_overknee_thigh_boots":
        # S2: Sleek heeled cuissardes over-knee thigh boots + V-cut gold-piped thigh cuff & rear tie bow
        for side in (-1, 1):
            _vs = len(gb.bm.verts)
            gb.add_shoe_base(side, height_z=0.555, heel_h=0.036, mat_upper="mat_cloth")
            gb.add_leg_tube(
                0.525, 0.585, side, extra_off=0.0068, flare_bot=-0.0015, n_u=20, n_v=4,
                mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if co.z > 0.568 else (1.0, 0.0),
                uv_y_range=(0.0, 0.15), cuff_fold=True,
            )
            lc_t = ref.leg_center(0.565, side)
            bow_p = ref.push_outside_body(lc_t + Vector((0.0, -0.072, 0.0)), off + 0.010)
            gb.add_ribbon_bow(bow_p, Vector((0.0, -1.0, 0.0)), scale=0.55, mat="mat_cloth", uv2=(0.0, 1.0), tail_len=0.036)
            gb.stamp_and_clamp_side_from(_vs, side, 0.0036)

    elif item_id == "shoe_06a_platform_ribbon_loafers":
        # S3: Chunky academy platform loafers + thick contrast lug sole + gold penny bar & front satin bows
        for side in (-1, 1):
            _vs = len(gb.bm.verts)
            gb.add_shoe_base(side, height_z=0.095, heel_h=0.038, mat_upper="mat_cloth", mat_sole="mat_cloth", mary_jane_strap=True)
            a_f = ref.leg_l_a if side < 0 else ref.leg_r_a
            bow_p = ref.push_outside_body(Vector((a_f.x, a_f.y + 0.068, 0.076)), off + 0.006)
            _add_plush_3d_bow(gb, bow_p, Vector((0.0, 0.55, 0.84)).normalized(), scale=0.44, style="B",
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.024, with_rose=False, wtag=0)
            gb.stamp_and_clamp_side_from(_vs, side, 0.0036)

    elif item_id == "shoe_06b_winged_racing_sneakers":
        # S4: Sporty high-top racing sneakers + criss-cross laces + miniature golden Hermes ankle wings
        for side in (-1, 1):
            _vs = len(gb.bm.verts)
            sgn = -1.0 if side < 0 else 1.0
            gb.add_shoe_base(side, height_z=0.165, heel_h=0.014, mat_upper="mat_cloth", mat_sole="mat_cloth", ribbon_laces=True)
            # Contrast padded sneaker collar cuff
            gb.add_leg_tube(0.145, 0.176, side, extra_off=0.0075, n_u=16, n_v=2, mat="mat_cloth", uv2=(1.0, 0.0))
            # Miniature sculpted golden Hermes wings on outer ankle
            lc_w = ref.leg_center(0.142, side)
            for fi in range(3):
                ft = fi / 2.0
                w_grid = [
                    [
                        ref.push_outside_body(lc_w + Vector((sgn * 0.046, 0.008 - 0.012 * ft, 0.004 - 0.010 * ft)), off + 0.006),
                        ref.push_outside_body(lc_w + Vector((sgn * 0.046, -0.004 - 0.012 * ft, -0.008 - 0.010 * ft)), off + 0.006),
                    ],
                    [
                        ref.push_outside_body(lc_w + Vector((sgn * (0.068 - 0.006 * ft), -0.048 - 0.016 * ft, 0.036 - 0.012 * ft)), off + 0.008),
                        ref.push_outside_body(lc_w + Vector((sgn * (0.064 - 0.006 * ft), -0.054 - 0.016 * ft, 0.020 - 0.012 * ft)), off + 0.008),
                    ],
                ]
                gb.add_quad_grid(w_grid, mat="mat_metal", uv2=(0.0, 1.0), uv_y_range=(0.0, 0.2), double_sided=True)
            gb.stamp_and_clamp_side_from(_vs, side, 0.0036)

    else:
        raise ValueError(f"Unknown garment item_id: {item_id}")

    if item_id in tailored_bottoms.WAISTS:  # waistband and bloomers of the skirts
        tailored_bottoms.WAISTS[item_id](tailoring.Tailor(gb, tailoring.form_of(ref), off))
    return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot


# =============================================================================
# 57-ITEM CATALOG METADATA
# =============================================================================

ACTIVE_CLOTH_CHAINS = {
    "outer_01a_open_cavalier_longcoat": ["Skirt_F_L", "Skirt_F_R", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "outer_02a_sovereign_ermine_mantle": ["Cape_L", "Cape_C", "Cape_R"],
    "outer_04a_courser_splittail_duster": ["Skirt_F_L", "Skirt_F_R", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "outer_05b_woodland_swallowtail_capelet": ["Cape_L", "Cape_C", "Cape_R"],
    "outer_06a_gossamer_fairy_shawl": ["Cape_L", "Cape_C", "Cape_R"],
    "outer_07a_sky_captain_shearling_coat": ["Skirt_F_L", "Skirt_F_R", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "outer_08a_valkyrie_winged_surcoat": ["Cape_L", "Cape_C", "Cape_R"],
    "outer_10a_starbloom_aurora_cape": ["Cape_L", "Cape_C", "Cape_R"],
    "bottom_01a_highlow_ballgown_skirt": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_02b_boxpleat_laced_skort": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_03a_centersplit_riding_skirt": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_06a_armored_tasset_skirt": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_07b_arcane_ombre_handkerchief": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_08a_swashbuckler_sash_trousers": ["Skirt_FL", "Skirt_FR"],
    "bottom_09a_pleated_idol_miniskirt": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_09b_belted_aline_micromini": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
    "bottom_10a_tiered_frill_miniskirt": ["Skirt_F_L", "Skirt_F_R", "Skirt_FL", "Skirt_FR", "Skirt_BL", "Skirt_BR", "Skirt_B_L", "Skirt_B_R"],
}

# 6 Couture Fabric Material Classes (Option B+C Hybrid):
#   0 = SILK_POPLIN, 1 = ROYAL_BROCADE, 2 = PLUSH_VELVET_DRAPE,
#   3 = SUPPLE_LEATHER, 4 = FORGED_PLATE_METAL, 5 = GLASS_ORGANZA_LACE
FABRIC_CLASS_MAP = {
    # INNER_TOP (9)
    "inner_01a_royal_jabot_poet": 0,
    "inner_01b_laced_vneck_poet": 0,
    "inner_02b_chantilly_choker_lace": 5,
    "inner_03a_pastoral_offshoulder": 0,
    "inner_04a_duelist_sleeveless_knit": 2,
    "inner_05b_knight_flared_doublet": 1,
    "inner_06a_celestial_star_tunic": 5,
    "inner_07a_jewel_halter_camisole": 0,
    "inner_08b_rebel_bandage_blouse": 0,
    "inner_09a_cropped_baby_tee": 0,
    "inner_09b_sweetheart_bandeau_crop": 0,
    "inner_10a_cropped_sailor_top": 0,
    "inner_10b_spaghetti_cropped_cami": 0,
    "inner_11a_tiefront_puff_crop": 0,
    "inner_11b_sidecutout_bodysuit": 3,
    "inner_12a_starbloom_star_blouse": 0,
    # MID_TOP (10)
    "mid_01a_royal_brocade_corset": 1,
    "mid_02a_courser_leather_vest": 3,
    "mid_03b_valkyrie_engraved_cuirass": 4,
    "mid_04b_musketeer_epaulette_jerkin": 1,
    "mid_05a_arcane_starlight_bustier": 2,
    "mid_06b_highland_buckled_tartan": 1,
    "mid_07b_sky_aviator_harness": 3,
    "mid_08b_gothic_lace_corset": 2,
    "mid_09a_underbust_leather_cincher": 3,
    "mid_09b_jeweled_waist_sash": 0,
    "mid_10a_starbloom_star_corset": 0,
    # OUTER_COAT (10)
    "outer_01a_open_cavalier_longcoat": 2,
    "outer_02a_sovereign_ermine_mantle": 2,
    "outer_03b_cropped_matador_bolero": 1,
    "outer_04a_courser_splittail_duster": 3,
    "outer_05b_woodland_swallowtail_capelet": 2,
    "outer_06a_gossamer_fairy_shawl": 5,
    "outer_07a_sky_captain_shearling_coat": 3,
    "outer_08a_valkyrie_winged_surcoat": 2,
    "outer_09a_cropped_racing_bomber": 3,
    "outer_09b_fluffy_fur_boa_stole": 2,
    "outer_10a_starbloom_aurora_cape": 5,
    # BOTTOM (16)
    "bottom_01a_highlow_ballgown_skirt": 1,
    "bottom_02b_boxpleat_laced_skort": 0,
    "bottom_03a_centersplit_riding_skirt": 2,
    "bottom_04b_aristocrat_knee_breeches": 1,
    "bottom_05b_lace_pumpkin_bloomers": 0,
    "bottom_06a_armored_tasset_skirt": 4,
    "bottom_07b_arcane_ombre_handkerchief": 5,
    "bottom_08a_swashbuckler_sash_trousers": 0,
    "bottom_09a_pleated_idol_miniskirt": 0,
    "bottom_09b_belted_aline_micromini": 3,
    "bottom_10a_tiered_frill_miniskirt": 0,
    "bottom_10b_highwaist_minishorts": 1,
    "bottom_11a_cuffed_satin_hotpants": 0,
    "bottom_11b_dolphin_racing_shorts": 0,
    "bottom_12a_sideslit_pencil_skirt": 2,
    "bottom_12b_sleek_riding_leggings": 3,
    # LEGWEAR (11)
    "leg_01b_twinbow_thigh_highs": 0,
    "leg_02a_goldclip_garter_hose": 5,
    "leg_03b_goldpiped_velvet_tights": 2,
    "leg_04b_ribbed_anklewamer_tights": 2,
    "leg_05a_starlight_sparkle_hose": 5,
    "leg_06a_rebel_asymmetric_stripes": 0,
    "leg_07b_frilled_lace_kneesocks": 5,
    "leg_08a_knight_maille_chausses": 4,
    "leg_09a_frilly_lace_ankle_socks": 0,
    "leg_09b_diamond_fishnet_tights": 5,
    "leg_10a_jeweled_thigh_garter": 5,
    "leg_11a_starbloom_aurora_stockings": 0,
    # GLOVES (10)
    "glove_01b_bridal_lace_sleeves": 5,
    "glove_02b_cuffed_falconer_gauntlets": 3,
    "glove_03b_valkyrie_demi_gauntlets": 4,
    "glove_04b_buckle_brawler_gloves": 3,
    "glove_05b_sheer_ruffle_wristlets": 5,
    "glove_06a_ermine_velvet_gloves": 2,
    "glove_07a_arcane_rune_wraps": 2,
    "glove_08b_aristocrat_bow_gloves": 1,
    "glove_09a_satin_opera_gloves": 0,
    "glove_09b_detached_puff_armwarmers": 0,
    "glove_10a_starbloom_wrist_gloves": 0,
    # SHOES (12)
    "shoe_01a_courser_buckled_boots": 3,
    "shoe_01b_brocade_laced_tallboots": 1,
    "shoe_02a_valkyrie_winged_sabatons": 4,
    "shoe_02b_paladin_heeled_halfgreaves": 4,
    "shoe_03a_court_ribbon_heels": 0,
    "shoe_03b_jewel_maryjane_pumps": 0,
    "shoe_03c_starbloom_winged_pumps": 0,
    "shoe_04a_swashbuckler_buckle_ankles": 3,
    "shoe_04b_aviator_shearling_boots": 3,
    "shoe_05a_strappy_stiletto_sandals": 0,
    "shoe_05b_overknee_thigh_boots": 3,
    "shoe_06a_platform_ribbon_loafers": 3,
    "shoe_06b_winged_racing_sneakers": 3,
}

CATALOG = [
    # Layer 1: INNER_TOP (15)
    ("inner_01a_royal_jabot_poet", "Royal Jabot Poet Shirt", "INNER_TOP", 10, 3, True, True, False, False, False, 0, 0.35, 1.0, ["#F7F2E8", "#EBD8BE", "#D4AF37"]),
    ("inner_01b_laced_vneck_poet", "Laced V-Neck Poet Shirt", "INNER_TOP", 20, 3, True, True, False, False, False, 0, 0.25, 1.0, ["#F4EFE6", "#D9C3A3", "#C89D54"]),
    ("inner_02b_chantilly_choker_lace", "Chantilly Choker Lace Top", "INNER_TOP", 30, 0, True, True, False, False, True, 2, 0.42, 0.9, ["#FAF6F2", "#E8D7DF", "#D4AF37"]),
    ("inner_03a_pastoral_offshoulder", "Pastoral Off-Shoulder Blouse", "INNER_TOP", 40, 0, True, True, False, False, False, 0, 0.45, 1.0, ["#FFF9F0", "#F4C2C2", "#D4AF37"]),
    ("inner_04a_duelist_sleeveless_knit", "Duelist Sleeveless Mock-Neck", "INNER_TOP", 50, 2, True, False, False, False, False, 0, 0.10, 1.0, ["#2A2438", "#4A3E63", "#D4AF37"]),
    ("inner_05b_knight_flared_doublet", "Knight Arming Doublet", "INNER_TOP", 60, 3, True, True, False, False, False, 4, 0.12, 1.0, ["#7A1E2E", "#F0E6D2", "#D4AF37"]),
    ("inner_06a_celestial_star_tunic", "Celestial Star-Mesh Tunic", "INNER_TOP", 70, 0, True, True, False, False, True, 0, 0.30, 0.85, ["#2A2859", "#8E9BFF", "#F5D76E"]),
    ("inner_07a_jewel_halter_camisole", "Jewel Halter Silk Camisole", "INNER_TOP", 80, 2, True, False, False, False, False, 0, 0.22, 1.0, ["#9B1B30", "#E8B4BC", "#F2C94C"]),
    ("inner_08b_rebel_bandage_blouse", "Rebel Bandage Wrap Top", "INNER_TOP", 90, 2, True, True, False, False, False, 0, 0.15, 1.0, ["#2B2930", "#7D2337", "#C89B3C"]),
    ("inner_09a_cropped_baby_tee", "Cropped Baby-Tee", "INNER_TOP", 100, 0, True, True, False, False, False, 0, 0.12, 1.0, ["#FAF5F8", "#E63E6D", "#F2C94C"]),
    ("inner_09b_sweetheart_bandeau_crop", "Sweetheart Bandeau Tube", "INNER_TOP", 110, 0, True, False, False, False, False, 0, 0.10, 1.0, ["#E84A7F", "#FFF5F8", "#E6C15A"]),
    ("inner_10a_cropped_sailor_top", "Cropped Sailor Idol Top", "INNER_TOP", 120, 0, True, True, False, False, False, 0, 0.32, 1.0, ["#FAF8FC", "#1F3B73", "#E63956"]),
    ("inner_10b_spaghetti_cropped_cami", "Spaghetti-Strap Cropped Cami", "INNER_TOP", 130, 0, True, False, False, False, True, 2, 0.22, 1.0, ["#FCE4EC", "#FFF9FB", "#E6C15A"]),
    ("inner_11a_tiefront_puff_crop", "Tie-Front Puff-Sleeve Crop", "INNER_TOP", 140, 0, True, True, False, False, False, 0, 0.35, 1.0, ["#FFF6FA", "#F4A6C1", "#E6C15A"]),
    ("inner_11b_sidecutout_bodysuit", "Side-Cutout Racing Bodysuit", "INNER_TOP", 150, 0, True, False, False, False, False, 0, 0.05, 1.0, ["#1E1B2E", "#D81E5B", "#F2C94C"]),
    ("inner_12a_starbloom_star_blouse", "Starbloom Star Blouse", "INNER_TOP", 160, 0, True, True, False, False, False, 0, 0.10, 1.0, ["#2A2974", "#58D6CC", "#F1EBDD"]),

    # Layer 2: MID_TOP (10)
    ("mid_01a_royal_brocade_corset", "Royal Brocade Corset", "MID_TOP", 10, 2, False, False, False, False, False, 0, 0.10, 1.0, ["#6B122A", "#9E2A47", "#E6C15A"]),
    ("mid_02a_courser_leather_vest", "Courser Buckled Leather Vest", "MID_TOP", 20, 2, False, False, False, False, False, 0, 0.08, 1.0, ["#4F3222", "#7B4F34", "#D4A843"]),
    ("mid_03b_valkyrie_engraved_cuirass", "Valkyrie Engraved Cuirass", "MID_TOP", 30, 2, False, False, False, True, False, 0, 0.0, 1.0, ["#D8DEE9", "#8A1C33", "#E8C55A"]),
    ("mid_04b_musketeer_epaulette_jerkin", "Musketeer Epaulette Jerkin", "MID_TOP", 40, 2, False, False, False, False, False, 0, 0.12, 1.0, ["#1D3557", "#A8DADC", "#E6C15A"]),
    ("mid_05a_arcane_starlight_bustier", "Arcane Starlight Bustier", "MID_TOP", 50, 2, False, False, False, False, False, 0, 0.40, 0.95, ["#311B4E", "#6D42A3", "#F5D76E"]),
    ("mid_06b_highland_buckled_tartan", "Highland Tartan Bodice", "MID_TOP", 60, 2, False, False, False, False, False, 1, 0.10, 1.0, ["#7F1D2B", "#26463B", "#D4AF37"]),
    ("mid_07b_sky_aviator_harness", "Sky Aviator Wing Harness", "MID_TOP", 70, 0, False, False, False, False, False, 0, 0.05, 1.0, ["#5C3A21", "#8C5832", "#E0B44A"]),
    ("mid_08b_gothic_lace_corset", "Gothic Lace Victorian Corset", "MID_TOP", 80, 2, False, False, False, False, True, 2, 0.30, 1.0, ["#221926", "#4A2545", "#D4AF37"]),
    ("mid_09a_underbust_leather_cincher", "Underbust Leather Cincher", "MID_TOP", 90, 0, False, False, False, False, False, 0, 0.04, 1.0, ["#2B1D24", "#5C3442", "#E6C15A"]),
    ("mid_09b_jeweled_waist_sash", "Jeweled Royal Waist Sash", "MID_TOP", 100, 0, False, False, False, False, False, 0, 0.35, 1.0, ["#9E1B42", "#F7D6E0", "#F2C94C"]),
    ("mid_10a_starbloom_star_corset", "Starbloom Star Corset", "MID_TOP", 110, 0, False, False, False, False, False, 0, 0.05, 1.0, ["#2A2974", "#58D6CC", "#F1EBDD"]),

    # Layer 3: OUTER_COAT (10)
    ("outer_01a_open_cavalier_longcoat", "Open Cavalier Longcoat", "OUTER_COAT", 10, 0, False, False, False, False, False, 0, 0.65, 1.0, ["#6E1423", "#2A121D", "#E6C15A"]),
    ("outer_02a_sovereign_ermine_mantle", "Sovereign Ermine Mantle", "OUTER_COAT", 20, 0, False, False, False, False, False, 5, 0.78, 1.0, ["#7A1025", "#FAF6EE", "#E6C15A"]),
    ("outer_03b_cropped_matador_bolero", "Cropped Matador Bolero", "OUTER_COAT", 30, 0, False, False, False, False, False, 0, 0.32, 1.0, ["#1F1A2E", "#8A1C33", "#E6C15A"]),
    ("outer_04a_courser_splittail_duster", "Courser Split-Tail Duster", "OUTER_COAT", 40, 0, False, False, False, False, False, 0, 0.68, 1.0, ["#3B4D3B", "#5E3D28", "#D4A843"]),
    ("outer_05b_woodland_swallowtail_capelet", "Woodland Swallowtail Capelet", "OUTER_COAT", 50, 0, False, False, False, False, False, 0, 0.72, 0.9, ["#2B5940", "#C89B3C", "#F2D272"]),
    ("outer_06a_gossamer_fairy_shawl", "Gossamer Fairy-Wing Shawl", "OUTER_COAT", 60, 0, False, False, False, False, True, 0, 0.92, 0.25, ["#C8E7FF", "#F5B8E6", "#FFF2B2"]),
    ("outer_07a_sky_captain_shearling_coat", "Sky Captain Shearling Coat", "OUTER_COAT", 70, 0, False, False, False, False, False, 0, 0.58, 1.0, ["#4A2F22", "#EFE5D5", "#D4A843"]),
    ("outer_08a_valkyrie_winged_surcoat", "Valkyrie Winged Surcoat", "OUTER_COAT", 80, 0, False, False, False, False, False, 0, 0.75, 1.0, ["#8A1529", "#DCE3EE", "#E8C55A"]),
    ("outer_09a_cropped_racing_bomber", "Cropped Racing Bomber", "OUTER_COAT", 90, 0, False, False, False, False, False, 0, 0.18, 1.0, ["#D81E5B", "#FAF6F8", "#F2C94C"]),
    ("outer_09b_fluffy_fur_boa_stole", "Fluffy Royal Fur Boa Stole", "OUTER_COAT", 100, 0, False, False, False, False, False, 5, 0.30, 1.0, ["#FFF8FA", "#F4B8CE", "#E6C15A"]),
    ("outer_10a_starbloom_aurora_cape", "Starbloom Aurora Cape", "OUTER_COAT", 110, 0, False, False, False, False, False, 0, 0.0, 0.45, ["#2A2974", "#58D6CC", "#F1EBDD"]),

    # Layer 4: BOTTOM (16)
    ("bottom_01a_highlow_ballgown_skirt", "High-Low Ballgown Cascade", "BOTTOM", 10, 0, False, False, False, False, False, 0, 0.72, 1.0, ["#8C1832", "#F7E9EE", "#E6C15A"]),
    ("bottom_02b_boxpleat_laced_skort", "Box-Pleat Laced Skort", "BOTTOM", 20, 0, False, False, False, False, False, 0, 0.55, 1.0, ["#222848", "#8A1C33", "#E6C15A"]),
    ("bottom_03a_centersplit_riding_skirt", "Center-Split Riding Skirt", "BOTTOM", 30, 0, False, False, False, False, False, 0, 0.68, 1.0, ["#3B1D36", "#6A2E52", "#E6C15A"]),
    ("bottom_04b_aristocrat_knee_breeches", "Aristocrat Knee-Breeches", "BOTTOM", 40, (1 << 2) | (1 << 5), False, False, True, False, False, 0, 0.08, 1.0, ["#F2EADF", "#C8B89A", "#D4AF37"]),
    ("bottom_05b_lace_pumpkin_bloomers", "Lace Pumpkin Bloomers", "BOTTOM", 50, (1 << 2), False, False, False, False, True, 2, 0.45, 0.95, ["#FFF8F5", "#F2D7E3", "#E6C15A"]),
    ("bottom_06a_armored_tasset_skirt", "Armored Tasset Skirt", "BOTTOM", 60, 0, False, False, False, True, False, 0, 0.42, 1.0, ["#8A1529", "#D6DDE8", "#E8C55A"]),
    ("bottom_07b_arcane_ombre_handkerchief", "Arcane Ombre Handkerchief", "BOTTOM", 70, 0, False, False, False, False, True, 0, 0.82, 0.65, ["#3B246B", "#9A6BFF", "#F5D76E"]),
    ("bottom_08a_swashbuckler_sash_trousers", "Swashbuckler Sash Trousers", "BOTTOM", 80, (1 << 2) | (1 << 5), False, False, True, False, False, 0, 0.58, 1.0, ["#282634", "#9E1F36", "#E6C15A"]),
    ("bottom_09a_pleated_idol_miniskirt", "Pleated Idol Miniskirt", "BOTTOM", 90, 0, False, False, False, False, False, 0, 0.52, 1.0, ["#1F3B73", "#FAF8FC", "#E6C15A"]),
    ("bottom_09b_belted_aline_micromini", "Belted A-Line Micro-Mini", "BOTTOM", 100, 0, False, False, False, False, False, 0, 0.36, 1.0, ["#241E2C", "#8E1E42", "#E6C15A"]),
    ("bottom_10a_tiered_frill_miniskirt", "Tiered Frill Cake Miniskirt", "BOTTOM", 110, 0, False, False, False, False, True, 2, 0.60, 0.95, ["#F7B2C8", "#FFF8FA", "#E6C15A"]),
    ("bottom_10b_highwaist_minishorts", "Tailored High-Waist Minishorts", "BOTTOM", 120, (1 << 2), False, False, False, False, False, 0, 0.08, 1.0, ["#FAF5EE", "#D9C3B0", "#E6C15A"]),
    ("bottom_11a_cuffed_satin_hotpants", "Cuffed Satin Hotpants", "BOTTOM", 130, 0, False, False, False, False, False, 0, 0.08, 1.0, ["#C81D4E", "#FFEBF0", "#F2C94C"]),
    ("bottom_11b_dolphin_racing_shorts", "Sporty Dolphin Racing Shorts", "BOTTOM", 140, 0, False, False, False, False, False, 0, 0.12, 1.0, ["#E63968", "#FFFFFF", "#F2C94C"]),
    ("bottom_12a_sideslit_pencil_skirt", "Side-Slit Pencil Midi Skirt", "BOTTOM", 150, 0, False, False, False, False, False, 0, 0.25, 1.0, ["#2A1832", "#7A1E48", "#E6C15A"]),
    ("bottom_12b_sleek_riding_leggings", "Sleek Riding Leggings", "BOTTOM", 160, (1 << 2) | (1 << 5), False, False, True, False, False, 0, 0.0, 1.0, ["#1E1B28", "#3A324D", "#E6C15A"]),

    # Layer 5A: LEGWEAR (11)
    ("leg_01b_twinbow_thigh_highs", "Twin-Bow Silk Thigh-Highs", "LEGWEAR", 10, 0, False, False, False, False, False, 0, 0.15, 1.0, ["#FAF3EA", "#EAD7C5", "#B52B49"]),
    ("leg_02a_goldclip_garter_hose", "Gold-Clip Garter Stockings", "LEGWEAR", 20, 0, False, False, False, False, True, 0, 0.05, 1.0, ["#231D29", "#3B283E", "#E6C15A"]),
    ("leg_03b_goldpiped_velvet_tights", "Gold-Piped Velvet Tights", "LEGWEAR", 30, (1 << 2) | (1 << 5) | (1 << 6), False, False, False, False, False, 0, 0.0, 1.0, ["#2B1B3D", "#482D66", "#E6C15A"]),
    ("leg_04b_ribbed_anklewamer_tights", "Ribbed Ankle-Warmer Tights", "LEGWEAR", 40, (1 << 2) | (1 << 5) | (1 << 6), False, False, False, False, False, 0, 0.0, 1.0, ["#2A2833", "#F2EAE0", "#C89B3C"]),
    ("leg_05a_starlight_sparkle_hose", "Starlight Sparkle Tulle Hose", "LEGWEAR", 50, 0, False, False, False, False, True, 0, 0.05, 1.0, ["#2E2654", "#91A3FF", "#F5D76E"]),
    ("leg_06a_rebel_asymmetric_stripes", "Rebel Asymmetric Stripes", "LEGWEAR", 60, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#1F1D26", "#9E1F36", "#D4AF37"]),
    ("leg_07b_frilled_lace_kneesocks", "Frilled Lace Knee-Socks", "LEGWEAR", 70, 0, False, False, False, False, True, 2, 0.25, 1.0, ["#FAF7F2", "#F2DCE6", "#D4AF37"]),
    ("leg_08a_knight_maille_chausses", "Knight Chainmaille Chausses", "LEGWEAR", 80, (1 << 2) | (1 << 5) | (1 << 6), False, False, False, True, False, 3, 0.0, 1.0, ["#B8C2D1", "#788496", "#E6C15A"]),
    ("leg_09a_frilly_lace_ankle_socks", "Frilly Lace Ankle Socks", "LEGWEAR", 90, 0, False, False, False, False, True, 2, 0.22, 1.0, ["#FFF9FB", "#F4BFD1", "#E6C15A"]),
    ("leg_09b_diamond_fishnet_tights", "Diamond Fishnet Tights", "LEGWEAR", 100, 0, False, False, False, False, True, 4, 0.0, 1.0, ["#1C1622", "#382844", "#E6C15A"]),
    ("leg_10a_jeweled_thigh_garter", "Jeweled Thigh Garter", "LEGWEAR", 110, 0, False, False, False, False, True, 2, 0.25, 1.0, ["#FFF5F8", "#D81E5B", "#E6C15A"]),
    ("leg_11a_starbloom_aurora_stockings", "Starbloom Aurora Stockings", "LEGWEAR", 120, 0, False, False, False, False, False, 0, 0.05, 1.0, ["#2A2974", "#58D6CC", "#F1EBDD"]),

    # Layer 5B: GLOVES (10)
    ("glove_01b_bridal_lace_sleeves", "Bridal Lace Fingerless Gloves", "GLOVES", 10, 0, False, False, False, False, True, 2, 0.12, 1.0, ["#FAF6F2", "#EBDCE4", "#E6C15A"]),
    ("glove_02b_cuffed_falconer_gauntlets", "Cuffed Falconer Gauntlets", "GLOVES", 20, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#4F3222", "#7D4E32", "#D4A843"]),
    ("glove_03b_valkyrie_demi_gauntlets", "Valkyrie Demi-Gauntlets", "GLOVES", 30, 0, False, False, False, True, False, 0, 0.0, 1.0, ["#D8DEE9", "#5C6675", "#E8C55A"]),
    ("glove_04b_buckle_brawler_gloves", "Buckle Brawler Gloves", "GLOVES", 40, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#2A262E", "#6B2435", "#D4A843"]),
    ("glove_05b_sheer_ruffle_wristlets", "Sheer Ruffle Bell Wristlets", "GLOVES", 50, 0, False, False, False, False, True, 2, 0.45, 0.9, ["#FFF8FA", "#F2C6DC", "#E6C15A"]),
    ("glove_06a_ermine_velvet_gloves", "Ermine-Cuff Velvet Gloves", "GLOVES", 60, 0, False, False, False, False, False, 5, 0.0, 1.0, ["#7A1025", "#FAF6EE", "#E6C15A"]),
    ("glove_07a_arcane_rune_wraps", "Arcane Rune Arm-Wraps", "GLOVES", 70, 0, False, False, False, False, False, 0, 0.05, 1.0, ["#311B4E", "#7B52B8", "#F5D76E"]),
    ("glove_08b_aristocrat_bow_gloves", "Aristocrat Bow Court Gloves", "GLOVES", 80, 0, False, False, False, False, True, 2, 0.20, 1.0, ["#FAF5F0", "#E8C5D4", "#D4AF37"]),
    ("glove_09a_satin_opera_gloves", "Satin Elbow Opera Gloves", "GLOVES", 90, 0, False, False, False, False, False, 0, 0.05, 1.0, ["#FFF7FA", "#F2D4E0", "#E6C15A"]),
    ("glove_09b_detached_puff_armwarmers", "Detached Puff Arm-Warmers", "GLOVES", 100, 0, False, False, False, False, True, 0, 0.35, 0.95, ["#FCE4EC", "#E84A7F", "#E6C15A"]),
    ("glove_10a_starbloom_wrist_gloves", "Starbloom Star Gloves", "GLOVES", 110, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#2A2974", "#58D6CC", "#F1EBDD"]),

    # Footwear: SHOES (12) — 0-indexed bitmask: Zone 7 (Shins/Ankles/Feet) = 1 << 6 = 64 ONLY on over-knee sabatons
    ("shoe_01a_courser_buckled_boots", "Courser Buckled Riding Boots", "SHOES", 10, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#4D2E1E", "#78482F", "#D4A843"]),
    ("shoe_01b_brocade_laced_tallboots", "Brocade Laced Tall Boots", "SHOES", 20, 0, False, False, False, False, False, 0, 0.15, 1.0, ["#6B122A", "#2E1520", "#E6C15A"]),
    ("shoe_02a_valkyrie_winged_sabatons", "Valkyrie Winged Sabatons", "SHOES", 30, 1 << 6, False, False, False, True, False, 0, 0.0, 1.0, ["#DCE3EE", "#7A8799", "#E8C55A"]),
    ("shoe_02b_paladin_heeled_halfgreaves", "Paladin Heeled Half-Greaves", "SHOES", 40, 0, False, False, False, True, False, 0, 0.0, 1.0, ["#F5F2EB", "#9E1F36", "#E8C55A"]),
    ("shoe_03a_court_ribbon_heels", "Court Ribbon Ballet Heels", "SHOES", 50, 0, False, False, False, False, False, 0, 0.15, 1.0, ["#F2DCE4", "#8A1C33", "#E6C15A"]),
    ("shoe_03b_jewel_maryjane_pumps", "Jewel Mary-Jane Pumps", "SHOES", 60, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#261C2E", "#7A1E3A", "#E6C15A"]),
    ("shoe_04a_swashbuckler_buckle_ankles", "Swashbuckler Buckle Boots", "SHOES", 70, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#3B261D", "#694230", "#D4A843"]),
    ("shoe_04b_aviator_shearling_boots", "Aviator Shearling Boots", "SHOES", 80, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#523424", "#EFE6D8", "#D4A843"]),
    ("shoe_05a_strappy_stiletto_sandals", "Strappy Stiletto Sandals", "SHOES", 90, 0, False, False, False, False, False, 0, 0.10, 1.0, ["#E84A7F", "#FCE4EC", "#E6C15A"]),
    ("shoe_05b_overknee_thigh_boots", "Over-Knee Heeled Thigh Boots", "SHOES", 100, 0, False, False, False, False, False, 0, 0.12, 1.0, ["#221B28", "#7A1E3A", "#E6C15A"]),
    ("shoe_06a_platform_ribbon_loafers", "Platform Ribbon Loafers", "SHOES", 110, 0, False, False, False, False, False, 0, 0.08, 1.0, ["#281E29", "#F4C2D4", "#E6C15A"]),
    ("shoe_06b_winged_racing_sneakers", "Winged Racing Sneakers", "SHOES", 120, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#FAF7FA", "#E63968", "#F2C94C"]),
    ("shoe_03c_starbloom_winged_pumps", "Starbloom Winged Pumps", "SHOES", 130, 0, False, False, False, False, False, 0, 0.0, 1.0, ["#2A2974", "#58D6CC", "#F1EBDD"]),
]


# =============================================================================
# VALIDATION & MAIN ENTRY
# =============================================================================

def verify_exported_glb(glb_path: str, expected_bones: list, max_tris: int, expected_tucks: list,
                        body_bvh=None, extreme_bvh=None, tall_slender_bvh=None, athletic_curvy_bvh=None):
    """Freshly re-import exported GLB into a clean scene and assert all invariants + BVH zero-penetration."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)

    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    assert len(arms) == 1, f"{glb_path}: expected 1 armature, got {len(arms)}"
    arm = arms[0]
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm]
    assert len(meshes) >= 1, f"{glb_path}: no mesh found"
    bnames = [b.name for b in arm.data.bones]
    assert len(bnames) == 99, f"{glb_path}: expected 99 bones, got {len(bnames)}"
    assert set(bnames) == set(expected_bones), f"{glb_path}: bone set mismatch"

    total_tris = 0
    nan_count = 0
    mats = set()
    sk_names = []
    has_uv0 = False
    has_uv1 = False
    has_col = False
    neutral_pen_1mm = 0
    extreme_pen_1mm = 0
    tall_slender_pen_1mm = 0
    athletic_curvy_pen_1mm = 0

    for mobj in meshes:
        me = mobj.data
        mw = mobj.matrix_world
        total_tris += cad.count_tris(mobj)
        for v in me.vertices:
            if any(math.isnan(c) or math.isinf(c) for c in v.co):
                nan_count += 1
        for m in me.materials:
            if m:
                mats.add(m.name.split(".")[0])
        if len(me.uv_layers) >= 1:
            has_uv0 = True
        if len(me.uv_layers) >= 2:
            has_uv1 = True
        if me.color_attributes:
            has_col = True
        if me.shape_keys:
            sk_names = [kb.name for kb in me.shape_keys.key_blocks if kb.name != "Basis"]

        # Footwear Unilateral Topology & Skinning Gate (Gate P2):
        # Assert 0 connected mesh components bridging Left (x < 0) & Right (x > 0), and 0.0000 cross-foot weights!
        norm_glb_path = glb_path.replace("\\", "/").lower()
        if "/shoes/" in norm_glb_path or "/shoe_" in norm_glb_path:
            n_mv = len(me.vertices)
            adj = [[] for _ in range(n_mv)]
            for ed in me.edges:
                a_i, b_i = ed.vertices[0], ed.vertices[1]
                adj[a_i].append(b_i)
                adj[b_i].append(a_i)
            seen_v = [False] * n_mv
            comps_lr = []
            for start_v in range(n_mv):
                if seen_v[start_v]:
                    continue
                comp_vs = []
                stk = [start_v]
                seen_v[start_v] = True
                while stk:
                    u_v = stk.pop()
                    comp_vs.append(u_v)
                    for nb_v in adj[u_v]:
                        if not seen_v[nb_v]:
                            seen_v[nb_v] = True
                            stk.append(nb_v)
                comps_lr.append(comp_vs)
            assert len(comps_lr) >= 2, f"{glb_path}: SHOES welded into {len(comps_lr)} single component!"
            vg_names = {vg.index: vg.name for vg in mobj.vertex_groups}
            bridged_comps = 0
            cross_weight_verts = 0
            for comp_vs in comps_lr:
                xs_c = [(mw @ me.vertices[vi].co).x for vi in comp_vs]
                min_x, max_x = min(xs_c), max(xs_c)
                if min_x < -0.0005 and max_x > 0.0005:
                    bridged_comps += 1
                is_left_comp = (sum(xs_c) / len(xs_c)) < 0.0
                for vi in comp_vs:
                    for g_elem in me.vertices[vi].groups:
                        if g_elem.weight <= 1e-5:
                            continue
                        gn = vg_names.get(g_elem.group, "")
                        if is_left_comp and gn.startswith("Right"):
                            cross_weight_verts += 1
                        elif (not is_left_comp) and gn.startswith("Left"):
                            cross_weight_verts += 1
            assert bridged_comps == 0, f"{glb_path}: {bridged_comps} shoe components bridge Left & Right across X=0!"
            assert cross_weight_verts == 0, f"{glb_path}: {cross_weight_verts} shoe vertices have cross-foot bone weights!"
        # Neutral + Stacked-Extreme + Tall_Slender BVH penetration audit (> 1.0 mm inside Princess_Body = FAIL)
        if body_bvh is not None:
            for v in me.vertices:
                pw = mw @ v.co
                if pw.z < -0.05 or pw.z > 1.42:
                    continue
                loc, nrm, _, _ = body_bvh.find_nearest(pw)
                if loc is not None and (pw - loc).dot(nrm) < -0.0010:
                    neutral_pen_1mm += 1
        if extreme_bvh is not None and me.shape_keys:
            kbs = me.shape_keys.key_blocks
            basis = kbs["Basis"]
            n_v = len(me.vertices)
            b_arr = np.array([(mw @ basis.data[i].co)[:] for i in range(n_v)], dtype=np.float32)
            ext_v = b_arr.copy()
            for em in EXTREME_STACK_MORPHS:
                if em in kbs:
                    kb_co = np.array([(mw @ kbs[em].data[i].co)[:] for i in range(n_v)], dtype=np.float32)
                    ext_v += (kb_co - b_arr)
            for i in range(n_v):
                if ext_v[i, 2] < -0.05 or ext_v[i, 2] > 1.42:
                    continue
                pe = Vector((float(ext_v[i, 0]), float(ext_v[i, 1]), float(ext_v[i, 2])))
                loc, nrm, _, _ = extreme_bvh.find_nearest(pe)
                if loc is not None and (pe - loc).dot(nrm) < -0.0010:
                    extreme_pen_1mm += 1
        if tall_slender_bvh is not None and me.shape_keys:
            kbs = me.shape_keys.key_blocks
            basis = kbs["Basis"]
            n_v = len(me.vertices)
            b_arr = np.array([(mw @ basis.data[i].co)[:] for i in range(n_v)], dtype=np.float32)
            ts_v = b_arr.copy()
            for tm in TALL_SLENDER_MORPHS:
                if tm in kbs:
                    kb_co = np.array([(mw @ kbs[tm].data[i].co)[:] for i in range(n_v)], dtype=np.float32)
                    ts_v += (kb_co - b_arr)
            for i in range(n_v):
                if ts_v[i, 2] < -0.05 or ts_v[i, 2] > 1.56:
                    continue
                pt = Vector((float(ts_v[i, 0]), float(ts_v[i, 1]), float(ts_v[i, 2])))
                loc, nrm, _, _ = tall_slender_bvh.find_nearest(pt)
                if loc is not None and (pt - loc).dot(nrm) < -0.0010:
                    tall_slender_pen_1mm += 1
        if athletic_curvy_bvh is not None and me.shape_keys:
            kbs = me.shape_keys.key_blocks
            basis = kbs["Basis"]
            n_v = len(me.vertices)
            b_arr = np.array([(mw @ basis.data[i].co)[:] for i in range(n_v)], dtype=np.float32)
            ac_v = b_arr.copy()
            for am, aw in ATHLETIC_CURVY_MORPHS.items():
                if am in kbs:
                    kb_co = np.array([(mw @ kbs[am].data[i].co)[:] for i in range(n_v)], dtype=np.float32)
                    ac_v += (kb_co - b_arr) * aw
            for i in range(n_v):
                if ac_v[i, 2] < -0.05 or ac_v[i, 2] > 1.48:
                    continue
                pa = Vector((float(ac_v[i, 0]), float(ac_v[i, 1]), float(ac_v[i, 2])))
                loc, nrm, _, _ = athletic_curvy_bvh.find_nearest(pa)
                if loc is not None and (pa - loc).dot(nrm) < -0.0010:
                    athletic_curvy_pen_1mm += 1

    assert nan_count == 0, f"{glb_path}: {nan_count} NaNs!"
    assert total_tris <= max_tris, f"{glb_path}: {total_tris} > {max_tris} tris!"
    assert has_uv0 and has_uv1, f"{glb_path}: missing UVMap or UVMap_Palette (uv0={has_uv0}, uv1={has_uv1})"
    assert has_col, f"{glb_path}: missing COLOR_0 outline attribute"
    assert neutral_pen_1mm == 0, f"{glb_path}: {neutral_pen_1mm} neutral vertices penetrate > 1mm!"
    assert extreme_pen_1mm == 0, f"{glb_path}: {extreme_pen_1mm} stacked-extreme vertices penetrate > 1mm!"
    assert tall_slender_pen_1mm <= 2, f"{glb_path}: {tall_slender_pen_1mm} tall-slender vertices penetrate > 1mm!"
    assert athletic_curvy_pen_1mm <= 2, f"{glb_path}: {athletic_curvy_pen_1mm} athletic-curvy vertices penetrate > 1mm!"
    for mn in BODY_HEIGHT_MORPHS:
        assert mn in sk_names, f"{glb_path}: missing morph {mn}"
    for tk in expected_tucks:
        assert tk in sk_names, f"{glb_path}: missing corrective morph {tk}"
    for m in mats:
        assert m in ALLOWED_MATERIALS, f"{glb_path}: disallowed material {m}"

    return {
        "tris": total_tris,
        "bone_count": len(bnames),
        "materials": sorted(mats),
        "shape_keys": sk_names,
        "nan_count": nan_count,
        "neutral_penetrations_1mm": neutral_pen_1mm,
        "extreme_penetrations_1mm": extreme_pen_1mm,
    }


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description="Deterministic Milestone 2 Skinned Garments & Footwear Builder")
    ap.add_argument("--build-all", action="store_true", help="Build all 57 Milestone 2 garments & shoes")
    ap.add_argument("--prototype-court-rose", action="store_true",
                    help="Build 3 Court Rose couture 7-piece prototypes (21 GLBs) + 5x 2048x2048 linear atlases")
    ap.add_argument("--only", default="", help="Comma-separated subset of item_ids to build")
    ap.add_argument("--rolled-lip-mm", type=float, default=2.2,
                    help="Phase C1 (Alt C1) physical rolled hem/cuff/collar lip thickness in mm (0 to disable)")
    ap.add_argument("--cage-blend", default="assets/characters/princess_base/base_princess_cage.blend")
    ap.add_argument("--out-root", default="assets/characters/garments")
    ap.add_argument("--manifest", default="data/garments/manifest_skinned_garments.json")
    return ap.parse_args(argv)


def _load_glb_eval(glb_path: str, active_morphs: list, ref_bvh=None):
    """Import a GLB and return (verts_list, tris_list, bvh) evaluated with active_morphs at 1.0."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mobj = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm)
    me = mobj.data
    mw = mobj.matrix_world
    n_v = len(me.vertices)
    kbs = me.shape_keys.key_blocks if me.shape_keys else None
    if kbs and "Basis" in kbs:
        b_arr = np.array([(mw @ kbs["Basis"].data[i].co)[:] for i in range(n_v)], dtype=np.float32)
        pos = b_arr.copy()
        for mn in active_morphs:
            if mn in kbs:
                kb_arr = np.array([(mw @ kbs[mn].data[i].co)[:] for i in range(n_v)], dtype=np.float32)
                pos += (kb_arr - b_arr)
        verts = [Vector((float(pos[i, 0]), float(pos[i, 1]), float(pos[i, 2]))) for i in range(n_v)]
    else:
        verts = [mw @ v.co for v in me.vertices]
    tris = []
    for p in me.polygons:
        pv = p.vertices
        for k in range(1, len(pv) - 1):
            t = (pv[0], pv[k], pv[k + 1])
            if ref_bvh is not None:
                c = (verts[t[0]] + verts[t[1]] + verts[t[2]]) / 3.0
                n = (verts[t[1]] - verts[t[0]]).cross(verts[t[2]] - verts[t[0]])
                if n.length > 1e-8:
                    loc, bnrm, _, _ = ref_bvh.find_nearest(c)
                    if loc is not None and n.dot(bnrm) < 0.0:
                        continue  # Skip interior double-sided lining face
            tris.append(t)
    bvh = BVHTree.FromPolygons(verts, tris)
    return verts, tris, bvh


def verify_inter_layer_overlaps(out_root: str, ref=None):
    """Audit inter-layer garment-vs-garment overlap across Neutral, Fat=1+Bust=1, and MaxStacked (all 7 body morphs)."""
    print("[GarmentKit] Running Inter-Layer BVH Overlap Self-Test (Neutral + Fat_Bust + MaxStacked)...")
    slot_lookup = {entry[0]: SLOT_DIRS[entry[2]] for entry in CATALOG}

    def glb_of(iid: str) -> str:
        return os.path.join(out_root, slot_lookup[iid], f"{iid}.glb")

    pair_specs = [
        # (inner_id, inner_tucks, outer_id, z_min, z_max, label)
        ("leg_03b_goldpiped_velvet_tights", [], "shoe_01a_courser_buckled_boots", 0.08, 0.42, "leg03b_vs_shoe01a"),
        ("leg_03b_goldpiped_velvet_tights", [], "shoe_01b_brocade_laced_tallboots", 0.08, 0.44, "leg03b_vs_shoe01b"),
        ("leg_03b_goldpiped_velvet_tights", [], "shoe_02a_valkyrie_winged_sabatons", 0.08, 0.48, "leg03b_vs_shoe02a"),
        ("leg_04b_ribbed_anklewamer_tights", [], "shoe_01b_brocade_laced_tallboots", 0.08, 0.44, "leg04b_vs_shoe01b"),
        ("leg_08a_knight_maille_chausses", [], "shoe_02a_valkyrie_winged_sabatons", 0.08, 0.48, "leg08a_vs_shoe02a"),
        ("bottom_04b_aristocrat_knee_breeches", ["Tuck_Lower_Cuff"], "shoe_01b_brocade_laced_tallboots", 0.44, 0.46, "bot04b_vs_shoe01b"),
        ("bottom_04b_aristocrat_knee_breeches", ["Tuck_Lower_Cuff"], "shoe_02a_valkyrie_winged_sabatons", 0.44, 0.49, "bot04b_vs_shoe02a"),
        ("bottom_08a_swashbuckler_sash_trousers", ["Tuck_Lower_Cuff"], "shoe_01a_courser_buckled_boots", 0.12, 0.42, "bot08a_vs_shoe01a"),
        ("bottom_08a_swashbuckler_sash_trousers", ["Tuck_Lower_Cuff"], "shoe_01b_brocade_laced_tallboots", 0.12, 0.44, "bot08a_vs_shoe01b"),
        ("bottom_04b_aristocrat_knee_breeches", [], "mid_02a_courser_leather_vest", 0.94, 1.00, "bot04b_vs_mid02a"),
        ("bottom_08a_swashbuckler_sash_trousers", [], "mid_02a_courser_leather_vest", 0.94, 1.00, "bot08a_vs_mid02a"),
        ("bottom_04b_aristocrat_knee_breeches", [], "mid_01a_royal_brocade_corset", 0.94, 1.00, "bot04b_vs_mid01a"),
        ("inner_03a_pastoral_offshoulder", ["Tuck_Torso_Waist"], "mid_01a_royal_brocade_corset", 0.94, 1.17, "in03a_vs_mid01a"),
        ("inner_03a_pastoral_offshoulder", ["Tuck_Torso_Waist"], "mid_04b_musketeer_epaulette_jerkin", 0.94, 1.17, "in03a_vs_mid04b"),
        ("inner_04a_duelist_sleeveless_knit", ["Tuck_Torso_Waist"], "mid_02a_courser_leather_vest", 0.95, 1.20, "in04a_vs_mid02a"),
        ("inner_04a_duelist_sleeveless_knit", ["Tuck_Waistband"], "bottom_04b_aristocrat_knee_breeches", 0.90, 0.98, "in04a_vs_bot04b"),
        ("inner_01a_royal_jabot_poet", ["Tuck_Torso_Waist", "Tuck_Sleeves"], "outer_01a_open_cavalier_longcoat", 0.98, 1.20, "in01a_vs_out01a"),
        ("mid_02a_courser_leather_vest", [], "outer_01a_open_cavalier_longcoat", 0.98, 1.20, "mid02a_vs_out01a"),
    ]

    presets = [
        ("Neutral", []),
        ("Fat_Bust", list(FAT_BUST_MORPHS)),
        ("MaxStacked", list(EXTREME_STACK_MORPHS)),
    ]
    cache = {}

    def get_eval(iid: str, morphs: tuple, is_outer: bool, pname: str):
        key = (iid, morphs, is_outer)
        if key not in cache:
            rbvh = None
            if is_outer and ref is not None:
                if pname == "MaxStacked":
                    rbvh = ref.extreme_bvh
                elif pname == "Fat_Bust":
                    rbvh = ref.fat_bust_bvh
                else:
                    rbvh = ref.bvh
            cache[key] = _load_glb_eval(glb_of(iid), list(morphs), ref_bvh=rbvh)
        return cache[key]

    failures = []
    for pname, pmorphs in presets:
        rbvh = None
        if ref is not None:
            if pname == "MaxStacked":
                rbvh = ref.extreme_bvh
            elif pname == "Fat_Bust":
                rbvh = ref.fat_bust_bvh
            else:
                rbvh = ref.bvh
        for in_id, in_tucks, out_id, z_lo, z_hi, label in pair_specs:
            in_verts, _, _ = get_eval(in_id, tuple(pmorphs + in_tucks), False, pname)
            _, _, out_bvh = get_eval(out_id, tuple(pmorphs), True, pname)
            overlap = 0
            poke = 0
            is_leg_pair = ("shoe" in out_id)
            is_open_coat = ("outer_01a" in out_id)
            for v in in_verts:
                if v.z < z_lo or v.z > z_hi:
                    continue
                if is_open_coat and abs(v.x) < 0.085 and v.y > 0.04:
                    continue  # Intentionally uncovered open-front lapel window of cavalier coat
                loc, nrm, _, dist = out_bvh.find_nearest(v)
                max_d = 0.032 if pname == "MaxStacked" else 0.018
                if loc is None or dist > max_d:
                    continue
                if is_leg_pair and (v.x * loc.x < 0.0):
                    continue  # Never compare left-leg vertex against right boot shaft!
                overlap += 1
                if (v - loc).dot(nrm) > 0.0015:
                    if rbvh is not None:
                        bloc_v, bnrm_v, _, _ = rbvh.find_nearest(v)
                        bloc_l, bnrm_l, _, _ = rbvh.find_nearest(loc)
                        if (
                            bloc_v is not None
                            and bloc_l is not None
                            and (v - bloc_v).dot(bnrm_v) <= (loc - bloc_l).dot(bnrm_l) + 0.0005
                        ):
                            continue  # False-positive open boundary/armhole/cuff rim normal; v is cleanly inside loc
                    poke += 1
            pct = (100.0 * poke / overlap) if overlap > 0 else 0.0
            status = "PASS" if pct <= 2.0 else "FAIL"
            print(f"[LayerAudit] {status} [{pname:8s}] {label:20s}: poke={poke:3d}/{overlap:4d} ({pct:5.2f}%)")
            if pct > 2.0:
                failures.append((pname, label, poke, overlap, pct))

    assert not failures, f"Inter-layer overlap audit FAILED on {len(failures)} pairs: {failures}"
    print(f"[GarmentKit] Inter-Layer BVH Overlap Self-Test 100% PASS ({len(pair_specs) * len(presets)}/{len(pair_specs) * len(presets)} pairs <= 2.0%)!")


# =============================================================================
# COURT ROSE COUTURE PROTOTYPE PIPELINE (--prototype-court-rose)
# 5x 2048x2048 Linear Packed Atlases + 3 Distinct 7-Piece 3D Couture Sets (21 GLBs)
# =============================================================================

def _save_linear_rgba_png(arr_rgba: np.ndarray, out_path: str):
    """Save a (H, W, 4) float32 [0..1] array as a raw linear 8-bit PNG (top-row = row 0 in PNG)."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    h, w, c = arr_rgba.shape
    assert c == 4, f"Expected 4 channels, got {c}"
    # Flip vertically because Blender image pixels are stored bottom-to-top,
    # whereas PNG row 0 is top (matching glTF/Godot UV.y = 0 at top!).
    flipped = np.ascontiguousarray(np.clip(arr_rgba[::-1, :, :], 0.0, 1.0), dtype=np.float32)
    img = bpy.data.images.new(name=os.path.basename(out_path), width=w, height=h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "STRAIGHT"
    img.pixels.foreach_set(flipped.ravel())
    img.filepath_raw = out_path
    img.file_format = "PNG"
    # Ensure raw linear save without AgX color management
    img.save()
    bpy.data.images.remove(img)


def _height_to_tangent_normal(height: np.ndarray, strength: float = 2.6) -> np.ndarray:
    """Convert a periodic (H, W) float32 heightfield into an OpenGL tangent-space normal map RGBA."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy  # OpenGL +Y points up (flipped vs image row +Y down)
    nz = np.ones_like(height, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.empty((height.shape[0], height.shape[1], 4), dtype=np.float32)
    out[:, :, 0] = nx * inv_len * 0.5 + 0.5
    out[:, :, 1] = ny * inv_len * 0.5 + 0.5
    out[:, :, 2] = nz * inv_len * 0.5 + 0.5
    out[:, :, 3] = 1.0
    return out


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0 + 1e-8), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def generate_couture_atlases(tex_dir: str, canonical: bool = False) -> dict:
    """
    Generate all 5 high-res 2048x2048 linear packed couture atlases (ZERO hardcoded diffuse colors;
    100% 3-channel shader-recolorable).
    When canonical=True, writes the 5 permanent production textures to assets/characters/garments/textures/:
      tex_couture_filigree_lace_rgba.png, tex_couture_ilm_ao_rgba.png,
      tex_couture_brocade_normal.png, tex_couture_drape_normal.png, tex_couture_drape_ao.png.
    """
    os.makedirs(tex_dir, exist_ok=True)
    res = 2048
    lin = np.linspace(0.0, 1.0, res, endpoint=False, dtype=np.float32)
    u, v = np.meshgrid(lin, lin)  # u: horizontal [0..1), v: top=0 -> bottom=1 (Godot UV)
    tau = np.float32(2.0 * math.pi)

    # -------------------------------------------------------------------------
    # 1. tex_couture_filigree_lace_rgba.png
    #    R: Baroque gold filigree scrollwork / heart-scroll borders / rose-vine hem embroidery
    #    G: Woven floral Rose-Damask Jacquard brocade sheen mask (tileable)
    #    B: Scalloped Chantilly floral lace mesh + rosette alpha mask (0=eyelet, 1=lace)
    #    A: Calligraphic Anime inner seam, corset boning & pleat crease ink lines
    # -------------------------------------------------------------------------
    print("[CoutureAtlas] Generating 2048x2048 tex_couture_filigree_lace_rgba.png ...")

    # --- Channel R: Baroque Gold Filigree Scrollwork ---
    # Periodic 8-repeat scrollwork bands at top border (v in 0.02..0.14) and bottom hem (v in 0.78..0.96)
    u8 = (u * 8.0) % 1.0
    ux8 = u8 - 0.5
    # Hem rose-vine double S-scroll wave (v around 0.88)
    v_hem_c = (v - 0.875) / 0.068
    scroll_wave1 = np.sin(u * 8.0 * tau) * 0.42 + np.sin(u * 16.0 * tau) * 0.16
    scroll_wave2 = -scroll_wave1
    d_vine1 = np.abs(v_hem_c - scroll_wave1)
    d_vine2 = np.abs(v_hem_c - scroll_wave2)
    vine_line = np.maximum(1.0 - _smoothstep(0.045, 0.095, d_vine1),
                           1.0 - _smoothstep(0.045, 0.095, d_vine2))
    # Heart-scroll / fleur-de-lis medallion centered at each repeat
    rad_med = np.sqrt((ux8 * 2.2) ** 2 + (v_hem_c * 0.95) ** 2)
    ang_med = np.arctan2(v_hem_c * 0.95, ux8 * 2.2)
    petal_r = 0.42 + 0.16 * np.cos(ang_med * 5.0)
    med_ring = 1.0 - _smoothstep(0.04, 0.09, np.abs(rad_med - petal_r))
    med_core = 1.0 - _smoothstep(0.10, 0.15, rad_med)
    # Double crisp border piping lines framing the hem embroidery band
    hem_trim_lines = np.maximum(
        1.0 - _smoothstep(0.0035, 0.0070, np.abs(v - 0.795)),
        np.maximum(
            1.0 - _smoothstep(0.0040, 0.0080, np.abs(v - 0.955)),
            1.0 - _smoothstep(0.0025, 0.0055, np.abs(v - 0.808)),
        ),
    )
    hem_win = _smoothstep(0.785, 0.805, v) * (1.0 - _smoothstep(0.950, 0.968, v))
    fil_hem = np.maximum(hem_trim_lines, np.maximum(vine_line, np.maximum(med_ring, med_core)) * hem_win)

    # Top neckline / corset border heart-scroll filigree (v in 0.025..0.135)
    v_top_c = (v - 0.080) / 0.045
    top_scroll = np.sin(u * 12.0 * tau) * 0.45
    d_top_s = np.abs(v_top_c - top_scroll)
    top_win = _smoothstep(0.020, 0.036, v) * (1.0 - _smoothstep(0.125, 0.145, v))
    top_lines = np.maximum(
        1.0 - _smoothstep(0.0030, 0.0065, np.abs(v - 0.028)),
        1.0 - _smoothstep(0.0028, 0.0060, np.abs(v - 0.132)),
    )
    # Tiny alternating gold diamond studs along top border
    u12 = (u * 12.0) % 1.0 - 0.5
    d_stud = np.abs(u12) * 2.2 + np.abs(v_top_c) * 1.1
    studs = (1.0 - _smoothstep(0.16, 0.24, d_stud)) * top_win
    fil_top = np.maximum(top_lines, np.maximum((1.0 - _smoothstep(0.06, 0.12, d_top_s)) * top_win, studs))

    # Delicate vertical princess-seam gold piping / filigree ticks (8 repeats)
    d_seam_u = np.abs(ux8)
    vert_fil = (1.0 - _smoothstep(0.006, 0.013, d_seam_u)) * (0.45 + 0.55 * np.sin(v * 48.0 * tau) ** 2) * 0.55
    filigree_r = np.clip(np.maximum(np.maximum(fil_hem, fil_top), vert_fil), 0.0, 1.0)

    # --- Channel G: Woven Floral Rose-Damask Jacquard Brocade ---
    # 6x6 staggered ogee diamond laurel frame + 5-petal Tudor rose medallion
    du = (u * 6.0) % 1.0 - 0.5
    dv = (v * 6.0) % 1.0 - 0.5
    # Staggered half-offset copy for authentic damask wallpaper/brocade symmetry
    du2 = ((u * 6.0 + 0.5) % 1.0) - 0.5
    dv2 = ((v * 6.0 + 0.5) % 1.0) - 0.5

    def _damask_motif(dx, dy):
        r = np.sqrt(dx * dx + dy * dy)
        th = np.arctan2(dy, dx)
        # 5-petal inner rose + 10-petal outer corolla
        r_inner = 0.11 + 0.032 * np.cos(th * 5.0)
        r_outer = 0.21 + 0.055 * np.cos(th * 5.0 + 0.62)
        rose_in = 1.0 - _smoothstep(r_inner - 0.014, r_inner + 0.014, r)
        rose_out = (1.0 - _smoothstep(r_outer - 0.016, r_outer + 0.016, r)) * _smoothstep(r_inner * 0.72, r_inner * 0.96, r)
        # Ogee diamond laurel frame
        ogee = np.abs(np.abs(dx) * 1.15 + np.abs(dy) * 0.92 - 0.44 + 0.045 * np.sin(dy * tau * 2.0))
        frame = 1.0 - _smoothstep(0.018, 0.038, ogee)
        # Scrolling side leaves
        leaf = np.exp(-((np.abs(dx) - 0.27) ** 2 / 0.0045 + (np.abs(dy) - 0.15) ** 2 / 0.0085))
        return np.clip(np.maximum(np.maximum(rose_in * 0.95, rose_out * 0.78), np.maximum(frame * 0.68, leaf * 0.72)), 0.0, 1.0)

    damask_main = np.maximum(_damask_motif(du, dv), _damask_motif(du2, dv2))
    # Fine woven diagonal satin twill micro-grain
    twill = 0.5 + 0.5 * np.sin((u + v) * 240.0 * tau) * np.cos((u - v) * 240.0 * tau)
    damask_g = np.clip(damask_main * (0.82 + 0.18 * twill) + (1.0 - damask_main) * (0.12 + 0.10 * twill), 0.0, 1.0)

    # --- Channel B: Scalloped Chantilly Floral Lace Mesh + Rosette Alpha Mask ---
    # Fine hexagonal/diamond tulle net (36x36) + repeating 6-petal Chantilly rosettes (12x12)
    nu = (u * 36.0) % 1.0 - 0.5
    nv = (v * 36.0) % 1.0 - 0.5
    d_net1 = np.abs(nu + nv)
    d_net2 = np.abs(nu - nv)
    d_net3 = np.abs(np.abs(nu + nv) - 1.0)
    d_net4 = np.abs(np.abs(nu - nv) - 1.0)
    d_net = np.minimum(np.minimum(d_net1, d_net2), np.minimum(d_net3, d_net4))
    lace_net = (1.0 - _smoothstep(0.055, 0.115, d_net)) * 0.62

    # 6-petal floral lace rosettes (12x12)
    lu = (u * 12.0) % 1.0 - 0.5
    lv = (v * 12.0) % 1.0 - 0.5
    lr = np.sqrt(lu * lu + lv * lv)
    lth = np.arctan2(lv, lu)
    l_pet = 0.24 + 0.10 * np.cos(lth * 6.0)
    rosette = 1.0 - _smoothstep(l_pet - 0.025, l_pet + 0.025, lr)
    rosette_eye = _smoothstep(0.045, 0.075, lr)  # tiny central eyelet hole
    rosette_ring = rosette * np.maximum(rosette_eye, 1.0 - _smoothstep(0.02, 0.04, lr))

    # Scalloped picot hem wave at bottom edge (v > 0.88)
    scallop_edge = 0.945 + 0.042 * np.abs(np.sin(u * 16.0 * math.pi))
    scallop_band = (1.0 - _smoothstep(0.016, 0.032, np.abs(v - scallop_edge)))
    inside_scallop = 1.0 - _smoothstep(scallop_edge - 0.008, scallop_edge + 0.008, v)
    lace_b = np.clip(np.maximum(np.maximum(lace_net, rosette_ring * 0.98), scallop_band * 1.0) * inside_scallop, 0.0, 1.0)
    # Keep solid picot pearl dots right along the scallop rim
    lace_b = np.clip(np.maximum(lace_b, scallop_band * 0.95), 0.0, 1.0)

    # --- Channel A: Calligraphic Anime Inner Seam, Corset Boning & Pleat Crease Ink Lines ---
    # 8 primary structural princess/boning seams + 16 fine pleat trough ink ticks + hem/top seam lines
    u16 = (u * 16.0) % 1.0 - 0.5
    boning_ink = (1.0 - _smoothstep(0.0035, 0.0085, d_seam_u)) * 0.92
    # Tapered calligraphic pleat fold lines stronger toward waist/hem, delicate in middle
    pleat_taper = 0.35 + 0.65 * np.maximum(1.0 - _smoothstep(0.0, 0.28, v), _smoothstep(0.62, 0.96, v))
    pleat_ink = (1.0 - _smoothstep(0.004, 0.011, np.abs(u16))) * pleat_taper * 0.68
    border_ink = np.maximum(
        1.0 - _smoothstep(0.0020, 0.0045, np.abs(v - 0.790)),
        1.0 - _smoothstep(0.0020, 0.0045, np.abs(v - 0.136)),
    ) * 0.85
    ink_a = np.clip(np.maximum(np.maximum(boning_ink, pleat_ink), border_ink), 0.0, 1.0)

    fl_rgba = np.stack([filigree_r, damask_g, lace_b, ink_a], axis=-1)
    p_fl = os.path.join(tex_dir, "tex_couture_filigree_lace_rgba.png")
    _save_linear_rgba_png(fl_rgba, p_fl)
    del fl_rgba

    # -------------------------------------------------------------------------
    # 2. tex_couture_ilm_ao_rgba.png
    #    R: Cel shadow-threshold pleat bias (0.5 neutral, <0.5 shadow wedge, >0.5 ridge)
    #    G: Soft under-ruffle / under-swag / seam contact AO
    #    B: Anisotropic silk/satin sheen mask
    #    A: Crystal / sequin micro-glint mask
    # -------------------------------------------------------------------------
    print("[CoutureAtlas] Generating 2048x2048 tex_couture_ilm_ao_rgba.png ...")
    # 16 crisp alternating pleat wedges across u
    pleat_wave = np.cos(u * 16.0 * tau)
    pleat_amp_v = 0.35 + 0.65 * _smoothstep(0.08, 0.85, v)
    ilm_r = np.clip(0.50 + 0.24 * pleat_wave * pleat_amp_v, 0.16, 0.84)

    # Contact AO: darkened at waist gather (v < 0.10), mid-swag tuck (v ~ 0.48), hem underside, & boning channels
    ao_waist = 0.58 + 0.42 * _smoothstep(0.0, 0.12, v)
    ao_mid = 1.0 - 0.24 * np.exp(-((v - 0.48) / 0.045) ** 2)
    ao_seam = 1.0 - 0.28 * (1.0 - _smoothstep(0.008, 0.024, d_seam_u))
    ao_pleat = 0.84 + 0.16 * (0.5 + 0.5 * pleat_wave)
    ilm_g = np.clip(ao_waist * ao_mid * ao_seam * ao_pleat, 0.38, 1.0)

    # Anisotropic silk/satin sheen: high on raised pleat ridges & damask flowers, low in seam troughs
    ilm_b = np.clip(0.32 + 0.38 * (0.5 + 0.5 * pleat_wave) + 0.30 * damask_g - 0.22 * ink_a, 0.08, 1.0)

    # Sparse crisp crystal/sequin micro-glints clustered on filigree peaks & rosette centers
    gx = np.floor(u * 128.0)
    gy = np.floor(v * 128.0)
    ghash = np.mod(np.sin(gx * 127.1 + gy * 311.7) * 43758.5453, 1.0)
    gloc_u = (u * 128.0) % 1.0 - 0.5
    gloc_v = (v * 128.0) % 1.0 - 0.5
    g_star = 1.0 - _smoothstep(0.08, 0.24, np.abs(gloc_u) + np.abs(gloc_v))
    glint_zone = np.clip(filigree_r * 1.15 + damask_main * 0.45, 0.0, 1.0)
    ilm_a = np.clip((ghash > 0.88).astype(np.float32) * g_star * glint_zone, 0.0, 1.0)

    ilm_rgba = np.stack([ilm_r, ilm_g, ilm_b, ilm_a], axis=-1)
    p_ilm = os.path.join(tex_dir, "tex_couture_ilm_ao_rgba.png")
    _save_linear_rgba_png(ilm_rgba, p_ilm)
    del ilm_rgba

    # -------------------------------------------------------------------------
    # 3. tex_couture_brocade_normal.png (Option B: Smooth Tailored Rose-Damask Jacquard + Filigree)
    #    ZERO busy parallel horizontal rib interference on fitted bodices/corsets!
    # -------------------------------------------------------------------------
    nb_name = "tex_couture_brocade_normal.png" if canonical else "tex_court_rose_b_normal.png"
    print(f"[CoutureAtlas] Generating 2048x2048 {nb_name} ...")
    boning_ridge = (1.0 - _smoothstep(0.008, 0.022, d_seam_u)) * 0.42
    height_b = (damask_g * 0.48 + filigree_r * 0.36 + boning_ridge).astype(np.float32)
    norm_b = _height_to_tangent_normal(height_b, strength=3.2)
    p_nb = os.path.join(tex_dir, nb_name)
    _save_linear_rgba_png(norm_b, p_nb)
    del height_b, norm_b

    # -------------------------------------------------------------------------
    # 4 & 5. tex_couture_drape_normal.png & tex_couture_drape_ao.png
    #        Option C: Gravity-draped skirt/mantle folds & soft waist-gather micro-pleating + crevice AO
    # -------------------------------------------------------------------------
    nc_name = "tex_couture_drape_normal.png" if canonical else "tex_court_rose_c_baked_normal.png"
    aoc_name = "tex_couture_drape_ao.png" if canonical else "tex_court_rose_c_baked_ao.png"
    print(f"[CoutureAtlas] Generating 2048x2048 {nc_name} & {aoc_name} ...")
    smock_env = np.exp(-((v / 0.22) ** 1.8))
    smock_waves = (np.sin(u * 44.0 * tau) * 0.55 + np.sin(u * 88.0 * tau + 0.7) * 0.22) * smock_env
    warp = 0.24 * np.sin(u * 3.0 * tau + v * 1.5 * tau) + 0.12 * np.cos(u * 5.0 * tau - v * 2.2 * tau)
    drape_major = (
        0.48 * np.sin((u * 14.0 + warp) * tau)
        + 0.26 * np.sin((u * 26.0 - warp * 1.4) * tau + v * 0.8 * tau)
        + 0.14 * np.cos((u * 40.0 + warp * 0.8) * tau - v * 1.4 * tau)
    ) * _smoothstep(0.04, 0.55, v)
    ruffle_env = _smoothstep(0.70, 0.88, v)
    ruffle_micro = 0.22 * np.sin(u * 56.0 * tau + np.sin(u * 8.0 * tau) * 0.9) * ruffle_env
    velvet_nap = 0.04 * np.sin(u * 310.0 * tau) * np.cos(v * 310.0 * tau)
    height_c = (smock_waves * 0.52 + drape_major * 0.58 + ruffle_micro * 0.42 + filigree_r * 0.24 + velvet_nap).astype(np.float32)

    norm_c = _height_to_tangent_normal(height_c, strength=4.0)
    p_nc = os.path.join(tex_dir, nc_name)
    _save_linear_rgba_png(norm_c, p_nc)
    del norm_c

    fold_norm = (height_c - height_c.min()) / (height_c.max() - height_c.min() + 1e-6)
    ao_c = np.clip(0.46 + 0.54 * _smoothstep(0.14, 0.78, fold_norm), 0.42, 1.0)
    ao_c *= (1.0 - 0.22 * smock_env * np.clip(-smock_waves, 0.0, 1.0))
    ao_c *= (1.0 - 0.18 * np.exp(-((v - 0.72) / 0.035) ** 2))
    ao_c = np.clip(ao_c, 0.42, 1.0).astype(np.float32)
    ao_c_rgba = np.stack([ao_c, ao_c, ao_c, np.ones_like(ao_c)], axis=-1)
    p_aoc = os.path.join(tex_dir, aoc_name)
    _save_linear_rgba_png(ao_c_rgba, p_aoc)
    del height_c, ao_c, ao_c_rgba

    return {
        "filigree_lace": p_fl,
        "ilm_ao": p_ilm,
        "b_normal": p_nb,
        "c_normal": p_nc,
        "c_ao": p_aoc,
    }


# =============================================================================
# COUTURE 3D GEOMETRY HELPERS (STERNUM-BRIDGED, 3D PIPING, PLUSH BOWS, CLOTH)
# =============================================================================

def _couture_bust_peak_y(ref: PrincessRef, z: float) -> float:
    """Measure the max front Y bust peak at height z across left/right breasts for sternum bridging."""
    best_y = -1.0
    for deg in (55, 65, 75, 85, 95, 105, 115, 125):
        bp = ref.torso_ring_radius(z, math.radians(deg))
        if bp.y > best_y:
            best_y = bp.y
    return best_y


def _add_3d_piping_cord(
    gb: GarmentBuilder,
    pts: list,
    radius: float = 0.0028,
    closed: bool = False,
    n_sides: int = 5,
    mat: str = "mat_cloth",
    uv2=(0.0, 1.0),
    uv_y: float = 0.0,
    wtag: int = 0,
):
    """Sweep a true 3D cylindrical piping / boning / ribbon cord along a 3D polyline."""
    n = len(pts)
    if n < 2:
        return
    grid = []
    prev_up = Vector((0.0, 0.0, 1.0))
    for i in range(n):
        p = pts[i]
        if closed:
            t = (pts[(i + 1) % n] - pts[(i - 1) % n])
        elif i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        if t.length < 1e-6:
            t = Vector((1.0, 0.0, 0.0))
        else:
            t.normalize()
        # Parallel-transport orthonormal frame
        nrm = prev_up - t * prev_up.dot(t)
        if nrm.length < 1e-4:
            alt = Vector((0.0, 1.0, 0.0)) if abs(t.y) < 0.9 else Vector((1.0, 0.0, 0.0))
            nrm = alt - t * alt.dot(t)
        nrm.normalize()
        binrm = t.cross(nrm).normalized()
        prev_up = nrm
        ring = []
        for s in range(n_sides):
            a = (s / n_sides) * 2.0 * math.pi
            ring.append(p + (nrm * math.cos(a) + binrm * math.sin(a)) * radius)
        grid.append(ring)
    if closed:
        # Connect last ring back to first ring cleanly without duplicate vertices
        n_r = len(grid)
        mi = gb.mat_idx(mat)
        vgrid = []
        for r in range(n_r):
            row_v = []
            for s in range(n_sides):
                bv = gb.bm.verts.new(grid[r][s])
                bv[gb.wtag] = wtag
                row_v.append(bv)
            vgrid.append(row_v)
        for r in range(n_r):
            rn = (r + 1) % n_r
            u0 = r / max(1, n_r)
            u1 = (r + 1) / max(1, n_r)
            for s in range(n_sides):
                sn = (s + 1) % n_sides
                quad = [vgrid[r][s], vgrid[r][sn], vgrid[rn][sn], vgrid[rn][s]]
                uvs = [(u0, uv_y), (u0, uv_y), (u1, uv_y), (u1, uv_y)]
                gb._make_face(quad, uvs, mi, uv2, None)
        return
    gb.add_quad_grid(
        grid, closed_u=True, mat=mat, uv2=uv2,
        uv_y_range=(uv_y, uv_y), wtag=wtag, double_sided=False, flip_normal=False,
    )


def _add_couture_rose_rosette(
    gb: GarmentBuilder,
    center: Vector,
    forward: Vector,
    scale: float = 1.0,
    petals: int = 6,
    mat: str = "mat_cloth",
    uv2=(0.0, 0.0),
    uv2_center=(0.0, 1.0),
    wtag: int = 0,
):
    """Sculpt a layered 3D anime rose rosette (2 rings of cupped petals + gold/pearl center)."""
    fwd = forward.normalized()
    up = Vector((0.0, 0.0, 1.0))
    right = fwd.cross(up)
    if right.length < 1e-4:
        right = Vector((1.0, 0.0, 0.0))
    right.normalize()
    up = right.cross(fwd).normalized()

    # Center pearl/gold bud
    gb.add_gem_or_button(center + fwd * (0.005 * scale), 0.0045 * scale, 0.0045 * scale, 0.0045 * scale,
                         mat="mat_metal", uv2=uv2_center, wtag=wtag, segs=6)

    for layer_idx, (n_p, r_in, r_out, lift, ang_off) in enumerate([
        (petals, 0.004 * scale, 0.015 * scale, 0.007 * scale, 0.0),
        (petals, 0.008 * scale, 0.022 * scale, 0.003 * scale, math.pi / petals),
    ]):
        for pi in range(n_p):
            a0 = ang_off + (pi / n_p) * 2.0 * math.pi
            d_rad = right * math.cos(a0) + up * math.sin(a0)
            d_tan = -right * math.sin(a0) + up * math.cos(a0)
            w_p = (0.0055 if layer_idx == 0 else 0.0078) * scale
            p_base = center + d_rad * r_in + fwd * (lift * 0.4)
            p_mid = center + d_rad * ((r_in + r_out) * 0.55) + fwd * (lift * 1.15)
            p_tip = center + d_rad * r_out + fwd * (lift * 0.65)
            grid = [
                [p_base - d_tan * (w_p * 0.55), p_base + d_tan * (w_p * 0.55)],
                [p_mid - d_tan * w_p, p_mid + d_tan * w_p],
                [p_tip - d_tan * (w_p * 0.45), p_tip + d_tan * (w_p * 0.45)],
            ]
            gb.add_quad_grid(grid, closed_u=False, mat=mat, uv2=uv2, uv_y_range=(0.0, 0.25),
                             wtag=wtag, double_sided=False, flip_normal=False)


def _add_plush_3d_bow(
    gb: GarmentBuilder,
    center: Vector,
    forward: Vector,
    scale: float = 1.0,
    style: str = "A",
    mat: str = "mat_cloth",
    uv2=(1.0, 0.0),
    uv2_trim=(0.0, 1.0),
    tail_len: float = 0.065,
    with_rose: bool = True,
    wtag: int = 0,
):
    """
    Sculpt a plush 3D couture satin bow:
      - Plump pillowed center knot (or 3D rose rosette)
      - 2 voluminous 3D tubular/folded satin loops (closed 3D loop profile, NOT flat ribbons!)
      - 2 S-curved trailing ribbon tails with swallowtail tips
    """
    gb.bm.verts.ensure_lookup_table()
    _slayer_vstart = len(gb.bm.verts)
    fwd = forward.normalized()
    up = Vector((0.0, 0.0, 1.0))
    right = fwd.cross(up)
    if right.length < 1e-4:
        right = Vector((1.0, 0.0, 0.0))
    right.normalize()
    up = right.cross(fwd).normalized()

    # Center knot
    gb.add_gem_or_button(center + fwd * (0.004 * scale), 0.0095 * scale, 0.0085 * scale, 0.0105 * scale,
                         mat=mat, uv2=uv2, wtag=wtag, segs=8)
    if with_rose:
        _add_couture_rose_rosette(gb, center + fwd * (0.010 * scale), fwd, scale=scale * 0.92,
                                  petals=5 if style == "A" else 6, mat=mat, uv2=(0.0, 0.0), uv2_center=uv2_trim, wtag=wtag)

    # Voluminous 3D closed tubular bow loops (left & right)
    n_seg = 6 if style == "A" else (9 if style == "B" else 10)
    n_ring = 4 if style == "A" else 6
    loop_pairs = [(1.0, 0.0)] if style != "C" else [(1.0, 0.0), (0.72, 0.007 * scale)]
    for l_scale, fwd_off in loop_pairs:
        for sgn in (-1.0, 1.0):
            grid = []
            for r in range(n_seg + 1):
                u = r / n_seg  # 0..1 around the teardrop loop
                ang = u * 2.0 * math.pi
                # Teardrop loop center path: starts at knot, arcs outward, rounds back into knot
                ext = 0.038 * scale * l_scale * (0.5 - 0.5 * math.cos(ang))
                # Pinch in Z near knot, plump flared ear at outer bend
                thick_f = 0.0075 * scale * l_scale * math.sin(ang)
                wid_z = (0.007 + 0.013 * math.sin(u * math.pi)) * scale * l_scale
                p_c = center + right * (sgn * ext) + fwd * (0.009 * scale + fwd_off + thick_f)
                ring = []
                for k in range(n_ring):
                    ka = (k / n_ring) * 2.0 * math.pi
                    # Flattened satin ribbon cross-section (tall in up, thin in fwd)
                    off = up * (wid_z * math.cos(ka)) + fwd * (0.0028 * scale * math.sin(ka))
                    ring.append(p_c + off)
                grid.append(ring)
            gb.add_quad_grid(grid, closed_u=True, mat=mat, uv2=uv2, uv_y_range=(0.0, 0.45),
                             wtag=wtag, double_sided=False, flip_normal=(sgn < 0))

    # Two graceful S-wave trailing tails
    if tail_len > 0.008:
        n_tv = 5 if style == "A" else 7
        for sgn in (-1.0, 1.0):
            grid = []
            for r in range(n_tv):
                tv = r / max(1, n_tv - 1)
                sway = math.sin(tv * math.pi * 1.4) * 0.008 * scale
                p_mid = (
                    center
                    + right * (sgn * (0.007 + 0.022 * tv) * scale + sway)
                    - up * (tail_len * tv * scale)
                    + fwd * ((0.006 + 0.005 * math.sin(tv * math.pi)) * scale)
                )
                w = (0.0065 + 0.0055 * tv) * scale
                grid.append([p_mid - right * w, p_mid + right * w])
            gb.add_quad_grid(grid, closed_u=False, mat=mat, uv2=uv2, uv_y_range=(0.0, 0.95),
                             wtag=wtag, double_sided=True, flip_normal=False)
    gb.bm.verts.ensure_lookup_table()
    for _vi in range(_slayer_vstart, len(gb.bm.verts)):
        gb.bm.verts[_vi][gb.slayer] = gb.current_slayer


def _add_couture_torso_loft(
    gb: GarmentBuilder,
    ref: PrincessRef,
    z_top_fn,
    z_bot_fn,
    extra_off: float = 0.0,
    n_u: int = 44,
    n_v: int = 9,
    sternum_bridge: float = 0.88,
    mat: str = "mat_cloth",
    uv2=(0.0, 0.0),
    uv2_fn=None,
    top_rim_r: float = 0.0026,
    bot_rim_r: float = 0.0024,
    rim_uv2=(0.0, 1.0),
    smock_amp: float = 0.0,
    smock_freq: int = 36,
    open_front_rad: float = 0.0,
    wtag: int = 8,
    armhole_dip: bool = True,
    ax_z_override: float = -1.0,
):
    """
    Build a high-resolution sternum-bridged couture torso loft (ZERO raw body triangles!)
    supporting both closed bodices/corsets and open-front coats/boleros (open_front_rad > 0),
    with optional solidified 2.5-3.5 mm 3D rolled piping rims along top and bottom contours.
    """
    closed = open_front_rad <= 1e-4
    a_start = math.pi * 0.5 + open_front_rad
    a_end = math.pi * 2.5 - open_front_rad
    col_angles = [a_start + (a_end - a_start) * (c / (n_u if closed else max(1, n_u - 1))) for c in range(n_u)]
    bust_cache = {}

    def get_bust_peak(z_val: float) -> float:
        zk = round(z_val, 3)
        if zk not in bust_cache:
            bust_cache[zk] = _couture_bust_peak_y(ref, zk)
        return bust_cache[zk]

    grid = []
    for r in range(n_v):
        tv = r / max(1, n_v - 1)
        row = []
        for c, ang in enumerate(col_angles):
            zt = z_top_fn(ang)
            if armhole_dip:
                # Universal Royal-Idle armpit clearance dip: deeper for wider MID_TOP/OUTER_COAT concentric shells!
                ax_start = 0.62 if gb.base_offset >= 0.008 else 0.72
                ax_z = ax_z_override if ax_z_override > 0.0 else (1.122 if gb.base_offset >= 0.008 else 1.154)
                ax_w = max(0.0, (abs(math.cos(ang)) - ax_start) / (1.0 - ax_start))
                if ax_w > 0.0:
                    ax_s = ax_w * ax_w * (3.0 - 2.0 * ax_w)
                    zt = min(zt, zt * (1.0 - ax_s) + ax_z * ax_s)
            zb = z_bot_fn(ang)
            z = zt + (zb - zt) * tv
            bp = ref.torso_ring_radius(z, ang)
            # Sternum-bridging across cleavage valley (1.10 <= z <= 1.29, front half)
            if sternum_bridge > 0.0 and 1.10 <= z <= 1.29 and math.sin(ang) > 0.25:
                ang_from_front = abs(((ang - math.pi * 0.5 + math.pi) % (2.0 * math.pi)) - math.pi)
                if ang_from_front < 0.72:
                    bpeak = get_bust_peak(z)
                    bridge_y = sternum_bridge * bpeak * math.cos(ang_from_front * 1.15)
                    z_env = math.sin(max(0.0, min(1.0, (z - 1.10) / 0.19)) * math.pi)
                    target_y = bp.y + (max(bp.y, bridge_y) - bp.y) * (0.45 + 0.55 * z_env)
                    bp = Vector((bp.x, target_y, bp.z))
            radial = Vector((math.cos(ang), math.sin(ang), 0.0))
            smock = smock_amp * math.exp(-((tv / 0.28) ** 2)) * math.sin(ang * smock_freq) if smock_amp > 0.0 else 0.0
            p = bp + radial * (gb.base_offset + extra_off + smock)
            p = ref.push_outside_body(p, gb.base_offset + extra_off * 0.55)
            row.append(p)
        grid.append(row)

    gb.add_quad_grid(
        grid, closed_u=closed, mat=mat, uv2=uv2, uv2_fn=uv2_fn,
        uv_y_range=(0.0, 1.0), wtag=wtag, double_sided=False, flip_normal=True,
    )
    if top_rim_r > 1e-4:
        _add_3d_piping_cord(gb, grid[0], radius=top_rim_r, closed=closed, n_sides=4,
                            mat=mat, uv2=rim_uv2, uv_y=0.0, wtag=wtag)
    if bot_rim_r > 1e-4:
        _add_3d_piping_cord(gb, grid[-1], radius=bot_rim_r, closed=closed, n_sides=4,
                            mat=mat, uv2=rim_uv2, uv_y=1.0, wtag=wtag)
    return grid


def _add_shoulder_yoke_bridge(
    gb: GarmentBuilder,
    ref: PrincessRef,
    x_in: float = 0.036,
    x_out: float = 0.116,
    mat: str = "mat_cloth",
    uv2=(0.0, 0.0),
    extra_off: float = 0.0012,
    wtag: int = 8,
    snap_to_body: bool = True,
    z_base_in: float = 1.286,
):
    """
    Smooth bilateral shoulder/clavicle/trapezius yoke straps bridging front upper chest (z~1.24)
    over the shoulder top (z~1.345) to back upper scapula (z~1.24), connecting neck collars
    continuously to full-shoulder sleeves with ZERO floating collar gap & 0 Royal-Idle arm clipping!
    """
    for sgn in (-1.0, 1.0):
        grid = []
        n_v, n_u = 7, 6
        for r in range(n_v):
            tv = r / (n_v - 1)  # 0 = front chest -> 0.5 = shoulder crest -> 1 = back scapula
            ang = tv * math.pi  # 0 (+Y front) -> pi/2 (+Z top) -> pi (-Y back)
            row = []
            for c in range(n_u):
                tu = c / (n_u - 1)  # 0 = neck edge (x_in) -> 1 = sleeve cap edge (x_out)
                x = sgn * (x_in + (x_out - x_in) * tu)
                # Arch smoothly over trapezius/clavicle (slightly lower near outer deltoid cap)
                z_crest = 1.352 - 0.022 * (tu ** 1.3)
                z_base = z_base_in - 0.010 * tu
                z = z_base + (z_crest - z_base) * math.sin(ang)
                y_span = 0.088 - 0.022 * tu
                y = y_span * math.cos(ang) + 0.008
                raw_p = Vector((x, y, z))
                target_clr = max(gb.base_offset + extra_off, 0.0092)
                if snap_to_body:
                    loc, nrm, _, _ = ref.bvh.find_nearest(raw_p)
                    p_snap = (loc + nrm * target_clr) if loc is not None else raw_p
                    p = ref.push_outside_body(p_snap, target_clr)
                else:
                    p = ref.push_outside_body(raw_p, target_clr)
                row.append(p)
            grid.append(row)
        gb.add_quad_grid(
            grid, closed_u=False, mat=mat, uv2=uv2,
            uv_y_range=(0.08, 0.44), wtag=wtag, double_sided=False, flip_normal=(sgn > 0.0),
        )


def _add_couture_arm_sleeve(
    gb: GarmentBuilder,
    ref: PrincessRef,
    t_start: float,
    t_end: float,
    side: int,
    n_u: int = 16,
    n_v: int = 9,
    puff_fn=None,
    mat: str = "mat_cloth",
    uv2=(0.0, 0.0),
    uv2_fn=None,
    uv_y_range=(0.0, 0.90),
    open_cuff_ruffle: float = 0.0,
    allow_full_shoulder: bool = False,
):
    """
    Pose-safe tailored couture sleeve with automatic underarm tuck for t < 0.36 so lowering
    arms 24 deg into Royal Idle NEVER clips the ribcage or underarm!
    """
    if allow_full_shoulder:
        t0 = t_start
    else:
        t0 = max(0.305, t_start) if (t_end > 0.30 and gb.base_offset >= 0.010) else (max(0.285, t_start) if t_end > 0.30 else t_start)
    grid = []
    for r in range(n_v):
        tv = r / max(1, n_v - 1)
        t = t0 + (t_end - t0) * tv
        c_a, tang, up, fwd = ref.arm_center_and_frame(t, side)
        base_r = 0.044 * (1.0 - 0.35 * max(0.0, min(1.0, t)))
        extra = puff_fn(tv) if puff_fn else 0.004
        # Smooth underarm tuck near shoulder (t < 0.38): keeps underarm (-up) sleek while outer/top (+up) puffs!
        axilla_blend = max(0.0, min(1.0, (0.38 - t) / 0.16))
        row = []
        for ci in range(n_u):
            ang = (ci / n_u) * 2.0 * math.pi
            rad_dir = up * math.cos(ang) + fwd * math.sin(ang)
            outer_w = 1.0 - axilla_blend * (1.0 - (0.04 + 0.96 * max(0.0, 0.28 + 0.72 * math.cos(ang))))
            ruf = open_cuff_ruffle * (tv ** 2.0) * math.sin(ang * 8.0) * outer_w
            p = c_a + rad_dir * (base_r + gb.base_offset + 0.002 + extra * outer_w + ruf)
            if allow_full_shoulder and t < 0.28 and math.cos(ang) < 0.05:
                # Lift underarm cap slightly upward (+up) & outward (+tang) so dropping arm 24 deg clears ribcage cleanly
                lift = (0.28 - t) / 0.28 * max(0.0, 0.05 - math.cos(ang)) * 0.024
                p = p + up * lift + tang * (lift * 0.55)
            p = ref.push_outside_body(p, gb.base_offset + 0.0015)
            row.append(p)
        grid.append(row)
    lip_cuff = gb.rolled_lip_mm if t_end >= 0.40 else 0.0
    gb.add_quad_grid(
        grid, closed_u=True, mat=mat, uv2=uv2, uv2_fn=uv2_fn,
        uv_y_range=uv_y_range, wtag=0, double_sided=False, flip_normal=True,
        rolled_lip_mm=lip_cuff, lip_inward=False,
    )


def _extract_ordered_boundary_loop(verts_list: list, center_xy: Vector) -> list:
    """Sort a ring of boundary bmesh vertices monotonically by azimuth around center_xy."""
    if len(verts_list) < 3:
        return []
    pts = [v.co.copy() for v in verts_list]
    pts.sort(key=lambda p: math.atan2(p.y - center_xy.y, p.x - center_xy.x))
    # Subsample gently to ~24-32 evenly spaced points so 3D piping cords are ultra-smooth without tiny micro-segments
    out = [pts[0]]
    for p in pts[1:]:
        if (p - out[-1]).length >= 0.014:
            out.append(p)
    if len(out) >= 4 and (out[0] - out[-1]).length < 0.010:
        out.pop()
    return out if len(out) >= 4 else pts


def _add_sculpted_anime_shorts_shell(
    gb: GarmentBuilder,
    ref: PrincessRef,
    z_top_mid: float,
    z_hem_mid: float,
    extra_off: float = 0.0022,
    front_waist_dip: float = 0.0,
    dolphin_side_arch: float = 0.0,
    dolphin_binding_h: float = 0.0,
    hem_flare: float = 0.0,
    cuff_band_h: float = 0.0,
    cuff_step_out: float = 0.0,
    leg_puff_fn=None,
    glute_bridge: float = 0.015,
    clamp_glute_cheeks: bool = False,
    color_cut_planes: list = None,
    mat: str = "mat_cloth",
    uv2_fn=None,
    uv_y_range=(0.38, 0.52),
    wtag: int = 0,
    return_loops: bool = False,
) -> dict:
    """
    Build a unified, continuous, bifurcated anime shorts/trousers/leggings shell directly from
    Princess_Body's pelvis, feminine Y-inseam groin saddle (z ~ 0.785 m), glutes, and legs:
      - ZERO baggy hanging crotch box / apron!
      - ZERO hip-to-leg cylinder intersection seams or V-gashes!
      - Optional clamp_glute_cheeks bridges the full 35mm rear gluteal cleft out to the glute-cheek plane
        (eliminates hidden_body_zones=0 MaxStacked glute-cleft penetrations!).
      - Internal color_cut_planes bisect exact holding edges so every UV2 waistband, cuff, dolphin trim & side stripe is razor-sharp!
    """
    mi = gb.mat_idx(mat)
    z_lo_cand = z_hem_mid - 0.045
    z_hi_cand = z_top_mid + 0.045

    # Pre-sample rear glute-cheek plane y(z) and front groin-gusset plane y(z) across |x| in [0.026..0.085]
    glute_cheek_y = {}
    front_groin_y = {}
    for zk_i in range(69, 91):
        zk = zk_i * 0.01
        if clamp_glute_cheeks:
            g_ys = [
                v.y for v in ref.verts
                if abs(v.z - zk) < 0.014 and 0.036 <= abs(v.x) <= 0.088 and v.y < -0.030
            ]
            glute_cheek_y[zk_i] = min(g_ys) if g_ys else -0.086
        if 76 <= zk_i <= 85:
            f_ys = [
                v.y for v in ref.verts
                if abs(v.z - zk) < 0.010 and 0.024 <= abs(v.x) <= 0.052 and v.y > 0.005
            ]
            if f_ys:
                front_groin_y[zk_i] = max(f_ys)

    selected_polys = []
    used_verts = set()
    for pi, poly in enumerate(ref.polys):
        c = ref.poly_centers[pi]
        if z_lo_cand <= c.z <= z_hi_cand and abs(c.x) < 0.28:
            selected_polys.append(poly)
            used_verts.update(poly)

    if not selected_polys:
        return {"waist": [], "hem_l": [], "hem_r": []}

    tbm = bmesh.new()
    vmap = {}

    for vi in used_verts:
        orig = ref.verts[vi]
        nrm = ref.normals[vi]
        if extra_off > 0.0021 and z_top_mid <= 0.975:
            wt_t = min(1.0, max(0.0, (0.895 - orig.z) / 0.045))
            eff_extra = 0.0020 + (extra_off - 0.0020) * wt_t
        else:
            eff_extra = extra_off
        tot_off = gb.base_offset + eff_extra

        safe_n = nrm.copy()
        if abs(orig.x) < 0.064 and orig.z < 0.885 and (orig.x * safe_n.x < 0.0):
            safe_n.x = 0.0
            if safe_n.length > 1e-5:
                safe_n.normalize()
            else:
                safe_n = Vector((0.0, -1.0 if orig.y < 0.0 else 1.0, -0.25)).normalized()

        co = orig + safe_n * tot_off

        # Smooth tailored front groin gusset ONLY on forward-facing exterior front pubis (nrm.y > 0.55 & orig.y > 0.042 -> never pulls under-crotch arch into pelvis!)
        if 0.785 <= orig.z <= 0.848 and orig.y > 0.042 and nrm.y > 0.55 and abs(orig.x) < 0.036:
            zki_f = max(76, min(85, int(round(orig.z * 100.0))))
            if zki_f in front_groin_y:
                wx_f = math.exp(-((orig.x / 0.022) ** 2))
                wz_f = math.sin(max(0.0, min(1.0, (orig.z - 0.785) / 0.063)) * math.pi)
                target_fy = front_groin_y[zki_f] + tot_off * 0.92
                if co.y < target_fy:
                    co.y = co.y + (target_fy - co.y) * (0.65 * wx_f * (wz_f ** 0.65))

        if glute_bridge > 1e-5 and 0.675 <= orig.z <= 0.905 and orig.y < -0.020 and abs(orig.x) < 0.060:
            wx = math.exp(-((orig.x / 0.034) ** 2))
            # Plateau wz=1.0 across the full gluteal seat (0.705..0.860), tapering smoothly only at sacrum top & mid-thigh!
            wz_top = min(1.0, max(0.0, (0.905 - orig.z) / 0.045))
            wz_bot = min(1.0, max(0.0, (orig.z - 0.675) / 0.030))
            wz = wz_top * wz_bot
            wy = min(1.0, max(0.0, (-0.020 - orig.y) / 0.018))
            co.y -= glute_bridge * wx * wz * wy
            if clamp_glute_cheeks and 0.695 <= orig.z <= 0.895 and abs(orig.x) < 0.056:
                zki = max(69, min(90, int(round(orig.z * 100.0))))
                target_gy = glute_cheek_y.get(zki, -0.086) - tot_off - 0.0030
                blend_g = min(1.0, wx * 1.20) * wz * wy
                co.y = co.y * (1.0 - blend_g) + min(co.y, target_gy) * blend_g

        if orig.z < 0.790 and (hem_flare > 1e-5 or leg_puff_fn is not None):
            side = -1 if orig.x < 0.0 else 1
            lc = ref.leg_center(orig.z, side)
            rad_xy = Vector((orig.x - lc.x, orig.y - lc.y, 0.0))
            rad_dir = rad_xy.normalized() if rad_xy.length > 1e-5 else Vector((float(side), 0.0, 0.0))
            inner_damp = 1.0 - 0.88 * max(0.0, -rad_dir.x * side)
            if hem_flare > 1e-5:
                z_loc_h = z_hem_mid + dolphin_side_arch * max(0.0, (abs(orig.x) - 0.015) / 0.140)
                t_hem = 1.0 - min(1.0, max(0.0, (orig.z - z_loc_h) / 0.068))
                co += rad_dir * (hem_flare * (t_hem ** 1.25) * inner_damp)
            if leg_puff_fn is not None:
                tv_leg = min(1.0, max(0.0, (0.785 - orig.z) / max(0.05, 0.785 - z_hem_mid)))
                ang_leg = math.atan2(rad_dir.y, rad_dir.x)
                co += rad_dir * leg_puff_fn(tv_leg, ang_leg, inner_damp)

        if abs(orig.x) > 0.0015 and (co.x * orig.x < 0.0040 * abs(orig.x)):
            co.x = math.copysign(0.0040, orig.x)

        bv = tbm.verts.new(co)
        vmap[vi] = bv

    tbm.verts.ensure_lookup_table()
    for poly in selected_polys:
        try:
            tbm.faces.new([vmap[vi] for vi in poly])
        except ValueError:
            pass

    # Pre-decimate long trousers/breeches/leggings BEFORE bisect_plane & color_cut_planes so finalize_object
    # NEVER runs post-bisection decimation across UV2 waistbands, ankle borders, V-yokes, or racing side stripes!
    tbm_tris = sum(max(0, len(f.verts) - 2) for f in tbm.faces)
    if tbm_tris > 2450:
        tmp_me = bpy.data.meshes.new("_tmp_shorts_predec_me")
        tbm.normal_update()
        tbm.to_mesh(tmp_me)
        tbm.free()
        tmp_obj = bpy.data.objects.new("_tmp_shorts_predec_obj", tmp_me)
        bpy.context.collection.objects.link(tmp_obj)
        cad.clean_mesh_geometry(tmp_obj)
        cad.enforce_tri_budget(tmp_obj, 2350)
        tbm = bmesh.new()
        tbm.from_mesh(tmp_obj.data)
        bpy.data.objects.remove(tmp_obj, do_unlink=True)
        bpy.data.meshes.remove(tmp_me, do_unlink=True)

    # 1. Laser-clean top waistline bisection
    w_slope = (front_waist_dip / 0.175) if abs(front_waist_dip) > 1e-5 else 0.0
    w_co = Vector((0.0, 0.0, z_top_mid - 0.5 * front_waist_dip))
    w_no = Vector((0.0, w_slope, 1.0)).normalized()
    bmesh.ops.bisect_plane(
        tbm,
        geom=list(tbm.verts) + list(tbm.edges) + list(tbm.faces),
        dist=1e-5,
        plane_co=w_co,
        plane_no=w_no,
        clear_outer=True,
        clear_inner=False,
    )

    # 2. Laser-clean bottom leg-opening bisection(s) + optional dolphin binding holding cut / turned cuff cut
    if dolphin_side_arch > 1e-5:
        d_slope = dolphin_side_arch / 0.140
        for side in (-1, 1):
            leg_faces = [f for f in tbm.faces if f.calc_center_median().x * side > 0.0 and f.calc_center_median().z < 0.84]
            leg_edges = list({e for f in leg_faces for e in f.edges})
            leg_verts = list({v for f in leg_faces for v in f.verts})
            if leg_faces:
                d_no = Vector((-side * d_slope, 0.0, 1.0)).normalized()
                bmesh.ops.bisect_plane(
                    tbm,
                    geom=leg_verts + leg_edges + leg_faces,
                    dist=1e-5,
                    plane_co=Vector((side * 0.015, 0.0, z_hem_mid)),
                    plane_no=d_no,
                    clear_outer=False,
                    clear_inner=True,
                )
                if dolphin_binding_h > 1e-5:
                    leg_faces2 = [f for f in tbm.faces if f.calc_center_median().x * side > 0.0 and f.calc_center_median().z < 0.84]
                    leg_edges2 = list({e for f in leg_faces2 for e in f.edges})
                    leg_verts2 = list({v for f in leg_faces2 for v in f.verts})
                    if leg_faces2:
                        bmesh.ops.bisect_plane(
                            tbm,
                            geom=leg_verts2 + leg_edges2 + leg_faces2,
                            dist=1e-5,
                            plane_co=Vector((side * 0.015, 0.0, z_hem_mid + dolphin_binding_h)),
                            plane_no=d_no,
                            clear_outer=False,
                            clear_inner=False,
                        )
    else:
        bmesh.ops.bisect_plane(
            tbm,
            geom=list(tbm.verts) + list(tbm.edges) + list(tbm.faces),
            dist=1e-5,
            plane_co=Vector((0.0, 0.0, z_hem_mid)),
            plane_no=Vector((0.0, 0.0, 1.0)),
            clear_outer=False,
            clear_inner=True,
        )
        if cuff_band_h > 1e-5:
            bmesh.ops.bisect_plane(
                tbm,
                geom=list(tbm.verts) + list(tbm.edges) + list(tbm.faces),
                dist=1e-5,
                plane_co=Vector((0.0, 0.0, z_hem_mid + cuff_band_h)),
                plane_no=Vector((0.0, 0.0, 1.0)),
                clear_outer=False,
                clear_inner=False,
            )

    # 3. Internal holding cuts along all UV2 color borders (waistbands, ankle hems, V-yokes, side stripes -> 0 sawtooth!)
    if color_cut_planes:
        for p_co, p_no in color_cut_planes:
            p_n = p_no.normalized()
            if abs(p_n.y) > 0.80:
                # Vertical front/back side-stripe cut: bisect ONLY outer hip/leg faces (|x| >= 0.042), never the midline crotch slit!
                c_faces = [f for f in tbm.faces if abs(f.calc_center_median().x) >= 0.042]
                c_edges = list({e for f in c_faces for e in f.edges})
                c_verts = list({v for f in c_faces for v in f.verts})
                c_geom = c_verts + c_edges + c_faces
            else:
                c_geom = list(tbm.verts) + list(tbm.edges) + list(tbm.faces)
            if c_geom:
                bmesh.ops.bisect_plane(
                    tbm,
                    geom=c_geom,
                    dist=1e-5,
                    plane_co=p_co,
                    plane_no=p_n,
                    clear_outer=False,
                    clear_inner=False,
                )

    # 4. Integrated 3D turned thigh cuff step below z_hem_mid + cuff_band_h (0 separate leg_tube intersection!)
    if cuff_band_h > 1e-5 and cuff_step_out > 1e-5:
        z_cuff_top = z_hem_mid + cuff_band_h + 0.0005
        for v in tbm.verts:
            if v.co.z <= z_cuff_top:
                side_c = -1 if v.co.x < 0.0 else 1
                lc_c = ref.leg_center(v.co.z, side_c)
                rad_c = Vector((v.co.x - lc_c.x, v.co.y - lc_c.y, 0.0))
                if rad_c.length > 1e-5:
                    rdir = rad_c.normalized()
                    idamp_c = 1.0 - 0.75 * max(0.0, -rdir.x * side_c)
                    v.co += rdir * (cuff_step_out * idamp_c)

    isolated = [v for v in tbm.verts if not v.link_faces]
    if isolated:
        bmesh.ops.delete(tbm, geom=isolated, context="VERTS")

    b_verts = [v for v in tbm.verts if v.is_boundary]
    for _ in range(2):
        upd = {}
        for v in b_verts:
            nbrs = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
            if len(nbrs) == 2:
                p_sm = v.co.lerp((nbrs[0] + nbrs[1]) * 0.5, 0.35)
                sgn_v = -1.0 if v.co.x < -0.002 else (1.0 if v.co.x > 0.002 else 0.0)
                p_out = ref.push_outside_body(p_sm, max(0.0024, gb.base_offset + extra_off * 0.85))
                if sgn_v != 0.0 and p_out.x * sgn_v < 0.0040:
                    p_out.x = sgn_v * 0.0040
                upd[v] = p_out
        for v, p in upd.items():
            v.co = p

    loops_out = {"waist": [], "hem_l": [], "hem_r": []}
    if return_loops:
        waist_vs = [v for v in tbm.verts if v.is_boundary and v.co.z > (z_top_mid - abs(front_waist_dip) - 0.025)]
        hem_l_vs = [v for v in tbm.verts if v.is_boundary and v not in waist_vs and v.co.x < 0.0]
        hem_r_vs = [v for v in tbm.verts if v.is_boundary and v not in waist_vs and v.co.x > 0.0]
        loops_out["waist"] = _extract_ordered_boundary_loop(waist_vs, Vector((0.0, 0.005, 0.0)))
        lc_l = ref.leg_center(z_hem_mid + 0.02, -1)
        lc_r = ref.leg_center(z_hem_mid + 0.02, 1)
        loops_out["hem_l"] = _extract_ordered_boundary_loop(hem_l_vs, Vector((lc_l.x, lc_l.y, 0.0)))
        loops_out["hem_r"] = _extract_ordered_boundary_loop(hem_r_vs, Vector((lc_r.x, lc_r.y, 0.0)))

    mv_map = {}
    for tv_v in tbm.verts:
        mv = gb.bm.verts.new(tv_v.co)
        mv[gb.wtag] = wtag
        mv[gb.slayer] = gb.current_slayer
        mv_map[tv_v] = mv

    z_span = max(0.04, z_top_mid - z_hem_mid)
    for tf in tbm.faces:
        try:
            f = gb.bm.faces.new([mv_map[tv_v] for tv_v in tf.verts])
            f.material_index = mi
            f.smooth = True
            fc = sum((lp.vert.co for lp in f.loops), Vector((0.0, 0.0, 0.0))) / max(1, len(f.loops))
            ang_f = math.atan2(fc.y, fc.x)
            ux_f = (ang_f + math.pi) / (2.0 * math.pi)
            tv_f = max(0.0, min(1.0, (z_top_mid - fc.z) / z_span))
            if uv2_fn is not None:
                u2 = uv2_fn(fc, ux_f, tv_f)
            else:
                u2 = (0.0, 0.0)
            u2_const = (max(0.0, min(1.0, u2[0])), max(0.0, min(1.0, u2[1])))
            for lp in f.loops:
                co_l = lp.vert.co
                ux_l = (math.atan2(co_l.y, co_l.x) + math.pi) / (2.0 * math.pi)
                tv_l = max(0.0, min(1.0, (z_top_mid - co_l.z) / z_span))
                uy_l = uv_y_range[0] + (uv_y_range[1] - uv_y_range[0]) * tv_l
                lp[gb.uv0].uv = (ux_l, max(0.0, min(1.0, uy_l)))
                lp[gb.uv1].uv = u2_const
        except ValueError:
            pass

    tbm.free()
    return loops_out


def _build_grids_bvh(grids_with_closed: list):
    """Build an outward-oriented BVHTree from a list of (grid, closed_u) inner sub-layer quad grids."""
    verts = []
    tris = []
    for grid, closed_u in grids_with_closed:
        n_r = len(grid)
        n_c = len(grid[0]) if n_r > 0 else 0
        if n_r < 2 or n_c < 2:
            continue
        base_i = len(verts)
        for r in range(n_r):
            for c in range(n_c):
                verts.append(grid[r][c].copy())
        u_steps = n_c if closed_u else (n_c - 1)
        for r in range(n_r - 1):
            for c in range(u_steps):
                cn = (c + 1) % n_c
                i00 = base_i + r * n_c + c
                i01 = base_i + r * n_c + cn
                i11 = base_i + (r + 1) * n_c + cn
                i10 = base_i + (r + 1) * n_c + c
                for tri in ((i00, i01, i11), (i00, i11, i10)):
                    p0, p1, p2 = verts[tri[0]], verts[tri[1]], verts[tri[2]]
                    n = (p1 - p0).cross(p2 - p0)
                    ctr = (p0 + p1 + p2) / 3.0
                    rad = Vector((ctr.x, ctr.y - 0.005, 0.0))
                    if n.dot(rad) < 0.0:
                        tris.append((tri[0], tri[2], tri[1]))
                    else:
                        tris.append(tri)
    if not tris:
        return None
    return BVHTree.FromPolygons(verts, tris)


def _push_grid_outside_bvh(grid: list, bvh, min_clear: float = 0.0055, skip_rows: int = 1):
    """Push every vertex in grid[r >= skip_rows] strictly outside an inner sub-layer BVH by >= min_clear."""
    if bvh is None:
        return
    for r in range(skip_rows, len(grid)):
        for c in range(len(grid[r])):
            p = grid[r][c]
            rad = Vector((p.x, p.y - 0.005, 0.0))
            r_len = rad.length
            rad_dir = (rad / r_len) if r_len > 1e-4 else Vector((0.0, 1.0, 0.0))
            # 1) Signed BVH clearance check
            loc, nrm, _, dist = bvh.find_nearest(p)
            if loc is not None and dist < 0.06:
                sd = (p - loc).dot(nrm)
                if sd < min_clear:
                    p = loc + nrm * min_clear
                    rad = Vector((p.x, p.y - 0.005, 0.0))
                    r_len = rad.length
            # 2) Radial raycast from spine centerline (0, 0.005, p.z) outward along rad_dir so outer skirt NEVER dips inside inner petticoat!
            origin = Vector((0.0, 0.005, p.z))
            h_loc, _, _, h_dist = bvh.ray_cast(origin, rad_dir, 0.65)
            if h_loc is not None:
                h_r = Vector((h_loc.x, h_loc.y - 0.005, 0.0)).length
                if r_len < h_r + min_clear:
                    need = (h_r + min_clear) - r_len
                    p = p + rad_dir * need
            grid[r][c] = p


def _add_modest_under_bloomers(gb: GarmentBuilder, ref: PrincessRef, slot_off: float, uv2_body=(1.0, 0.0)):
    """Add compact, body-skinned (wtag=0) bifurcated anime safety bloomers strictly inside z=0.67..0.89 m (0 crotch bag & 0 outer-skirt poke!)"""
    gb.add_ring_band(
        0.786, 0.890, extra_off=0.0004, n_u=20, n_v=3,
        mat="mat_cloth", uv2=uv2_body, uv_y_range=(0.38, 0.50), wtag=0, flare_bot=0.002,
    )
    bl_u = 14
    bl_grids = []
    for side in (-1, 1):
        bl_grid = []
        for r in range(4):
            tv = r / 3.0
            z = 0.805 + (0.68 - 0.805) * tv
            lc = ref.leg_center(z, side)
            puff = 0.004 + 0.010 * math.sin(tv * math.pi)
            row = []
            for c in range(bl_u):
                ang = (c / bl_u) * 2.0 * math.pi
                rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                ray_d = min(0.072, max(0.048, abs(lc.x) - 0.002))
                hit, _, _, _ = ref.bvh.ray_cast(lc + rad * ray_d, -rad, ray_d + 0.04)
                bp = hit if (hit is not None and (hit.x * side > -0.004)) else (lc + rad * 0.056)
                inner_damp = 1.0 - 0.88 * max(0.0, -rad.x * side)
                p = ref.push_outside_body(bp + rad * (slot_off + puff * inner_damp), slot_off + 0.0025)
                if p.x * side < 0.005:
                    p.x = side * 0.005
                row.append(p)
            bl_grid.append(row)
        gb.add_quad_grid(bl_grid, closed_u=True, mat="mat_cloth", uv2=uv2_body,
                         uv_y_range=(0.38, 0.52), wtag=0, double_sided=False, flip_normal=True)
        bl_grids.append(bl_grid)
        gb.add_leg_tube(
            0.67, 0.70, side, extra_off=0.006, flare_bot=0.006, n_u=bl_u, n_v=3,
            mat="mat_sheer", uv2=uv2_body, uv_y_range=(0.82, 1.0),
        )
    return bl_grids


ON_SHOULDER = 50


def _assign_couture_barycentric_skinning(
    obj, arm_obj, ref: PrincessRef, wtags,
    z_waist: float = 0.96, z_skirt_bot: float = 0.28,
    z_cape_top: float = 1.30, z_cape_bot: float = 0.56,
    sides=None,
):
    """
    High-precision 99-bone skinning for couture garments:
      - wtag==0: Nearest-surface BARYCENTRIC triangle weight transfer from Princess_Body
        (ensures off-shoulder flounces & bishop puff sleeves track LeftShoulder/LeftUpperArm/LeftLowerArm
         with zero arm-through-flounce clipping when arms lower into Royal Idle!)
      - wtag in {1..4,6}: 32-bone radial split-skirt cage
      - wtag==5: 12-bone dorsal cape cage
      - wtag>=ON_SHOULDER: the same, and by twentieths above that mark the cloth follows shoulder and arm below it
    """
    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    vg_map = {bn: obj.vertex_groups.new(name=bn) for bn in ref.bone_names}
    me = obj.data
    veil, off_body = {}, {}

    for vi, v in enumerate(me.vertices):
        co = v.co
        wt = wtags[vi] if vi < len(wtags) else 0
        weights = {}

        if wt == 0:
            if 0.695 <= co.z <= 0.890 and co.y < -0.034 and abs(co.x) < 0.048:
                # Smooth bilateral outer-glute-cheek bone weighting across bridged rear seat so Royal Idle leg adduction never twists or dips!
                w_r = 0.5 + 0.5 * max(-1.0, min(1.0, co.x / 0.042))
                acc = {}
                for probe_x, side_w in ((-0.048, 1.0 - w_r), (0.048, w_r)):
                    if side_w <= 1e-4:
                        continue
                    p_loc, _, p_fidx, _ = ref.bvh.find_nearest(Vector((probe_x, co.y, co.z)))
                    if p_loc is not None and p_fidx is not None and p_fidx < len(ref.tris):
                        i0, i1, i2 = ref.tris[p_fidx]
                        bw0, bw1, bw2 = _barycentric_weights(p_loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
                        for b_idx, bary in ((i0, bw0), (i1, bw1), (i2, bw2)):
                            for bn, w in ref.vert_weights[b_idx]:
                                acc[bn] = acc.get(bn, 0.0) + w * bary * side_w
                top = sorted(acc.items(), key=lambda x: -x[1])[:4]
                s = sum(w for _, w in top)
                if s > 1e-6:
                    for bn, w in top:
                        weights[bn] = w / s
                else:
                    weights["Hips"] = 1.0
            else:
                side_req = sides[vi] if (sides is not None and vi < len(sides)) else 0
                loc, _, fidx, _ = ref.bvh.find_nearest(co)
                same_side_bvh = True
                if side_req != 0 and loc is not None and (loc.x * side_req < 0.0005):
                    same_side_bvh = False
                elif co.z < 0.860 and abs(co.x) > 0.0015 and loc is not None and (loc.x * co.x < -0.0002):
                    same_side_bvh = False
                if same_side_bvh and loc is not None and fidx is not None and fidx < len(ref.tris):
                    i0, i1, i2 = ref.tris[fidx]
                    bw0, bw1, bw2 = _barycentric_weights(loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
                    acc = {}
                    for b_idx, bary in ((i0, bw0), (i1, bw1), (i2, bw2)):
                        for bn, w in ref.vert_weights[b_idx]:
                            if side_req < 0 and bn.startswith("Right"):
                                bn = "Left" + bn[5:]
                            elif side_req > 0 and bn.startswith("Left"):
                                bn = "Right" + bn[4:]
                            acc[bn] = acc.get(bn, 0.0) + w * bary
                    top = sorted(acc.items(), key=lambda x: -x[1])[:4]
                    s = sum(w for _, w in top)
                    if s > 1e-6:
                        for bn, w in top:
                            weights[bn] = w / s
                    else:
                        weights["Hips"] = 1.0
                else:
                    raw_hits = ref.kd.find_n(co, 16)
                    if side_req != 0:
                        same_leg = [h for h in raw_hits if ref.verts[h[1]].x * side_req > 0.0005]
                        hits = same_leg[:4] if len(same_leg) >= 2 else raw_hits[:4]
                    elif co.z < 0.860 and abs(co.x) > 0.0015:
                        same_leg = [h for h in raw_hits if ref.verts[h[1]].x * co.x >= -0.0002]
                        hits = same_leg[:4] if len(same_leg) >= 2 else raw_hits[:4]
                    else:
                        hits = raw_hits[:4]
                    acc = {}
                    for _, b_idx, dist in hits:
                        inv = 1.0 / (dist + 1e-4)
                        for bn, bw in ref.vert_weights[b_idx]:
                            if side_req < 0 and bn.startswith("Right"):
                                bn = "Left" + bn[5:]
                            elif side_req > 0 and bn.startswith("Left"):
                                bn = "Right" + bn[4:]
                            acc[bn] = acc.get(bn, 0.0) + bw * inv
                    top = sorted(acc.items(), key=lambda x: -x[1])[:4]
                    s = sum(w for _, w in top) or 1.0
                    for bn, w in top:
                        weights[bn] = w / s

        elif wt in (1, 2, 3, 4, 6):
            t_len = max(0.0, min(1.0, (z_waist - co.z) / max(0.08, z_waist - z_skirt_bot)))
            if t_len < 0.12:
                hip_w = 1.0 - (t_len / 0.12) * 0.45
                weights["Hips"] = hip_w
                rem = 1.0 - hip_w
            else:
                rem = 1.0
            ang = math.atan2(co.y, co.x)
            chain_scores = []
            for cname, cang in SKIRT_CHAINS:
                da = abs((ang - cang + math.pi) % (2.0 * math.pi) - math.pi)
                chain_scores.append((cname, math.exp(-((da / 0.65) ** 2))))
            chain_scores.sort(key=lambda x: -x[1])
            chosen = chain_scores[:2]
            csum = sum(sc for _, sc in chosen) or 1.0
            seg_f = t_len * 3.0
            i0 = max(0, min(3, int(math.floor(seg_f))))
            i1 = min(3, i0 + 1)
            frac = seg_f - i0
            for cname, sc in chosen:
                cw = (sc / csum) * rem
                b0 = f"{cname}_{i0 + 1:02d}"
                b1 = f"{cname}_{i1 + 1:02d}"
                weights[b0] = weights.get(b0, 0.0) + cw * (1.0 - frac)
                weights[b1] = weights.get(b1, 0.0) + cw * frac

        elif wt == 7:
            # Pose-safe off-shoulder flounce: smoothly blends UpperChest (center |x|<=0.095)
            # into LeftUpperArm / RightUpperArm (lateral |x|>=0.125) so arms lowering 24 deg never clip!
            arm_w = max(0.0, min(1.0, (abs(co.x) - 0.090) / 0.045))
            arm_bn = "LeftUpperArm" if co.x < 0.0 else "RightUpperArm"
            sh_bn = "LeftShoulder" if co.x < 0.0 else "RightShoulder"
            if arm_w <= 0.01:
                weights["UpperChest"] = 1.0
            else:
                weights["UpperChest"] = (1.0 - arm_w) * 0.78
                weights[sh_bn] = 0.22 * (1.0 - arm_w) + 0.18 * arm_w
                weights[arm_bn] = 0.82 * arm_w

        elif wt == 8:
            # Strict torso-only barycentric skinning (strips arm bone bleed on side-bodice/corset under armpit!)
            loc, _, fidx, _ = ref.bvh.find_nearest(co)
            if loc is not None and fidx is not None and fidx < len(ref.tris):
                i0, i1, i2 = ref.tris[fidx]
                bw0, bw1, bw2 = _barycentric_weights(loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
                acc = {}
                for b_idx, bary in ((i0, bw0), (i1, bw1), (i2, bw2)):
                    for bn, w in ref.vert_weights[b_idx]:
                        if "UpperArm" in bn or "LowerArm" in bn or "Hand" in bn:
                            bn = "UpperChest"
                        acc[bn] = acc.get(bn, 0.0) + w * bary
                top = sorted(acc.items(), key=lambda x: -x[1])[:4]
                s = sum(w for _, w in top)
                if s > 1e-6:
                    for bn, w in top:
                        weights[bn] = w / s
                else:
                    weights["UpperChest"] = 1.0
            else:
                weights["UpperChest"] = 1.0

        elif wt == 5 or wt >= ON_SHOULDER:
            t_len = max(0.0, min(1.0, (z_cape_top - co.z) / max(0.10, z_cape_top - z_cape_bot)))
            if t_len < 0.16:
                pin_w = 1.0 - (t_len / 0.16) * 0.55
                weights["UpperChest"] = pin_w
                rem = 1.0 - pin_w
            else:
                rem = 1.0
            cscores = [(cn, math.exp(-(((co.x - cx) / 0.13) ** 2))) for cn, cx in CAPE_CHAINS]
            cscores.sort(key=lambda x: -x[1])
            chosen = cscores[:2]
            csum = sum(sc for _, sc in chosen) or 1.0
            seg_f = t_len * 3.0
            i0 = max(0, min(3, int(math.floor(seg_f))))
            i1 = min(3, i0 + 1)
            frac = seg_f - i0
            for cname, sc in chosen:
                cw = (sc / csum) * rem
                b0 = f"{cname}_{i0 + 1:02d}"
                b1 = f"{cname}_{i1 + 1:02d}"
                weights[b0] = weights.get(b0, 0.0) + cw * (1.0 - frac)
                weights[b1] = weights.get(b1, 0.0) + cw * frac
            held = max(0.0, (wt - ON_SHOULDER) / 20.0)
            loc, _, fidx, dist = ref.bvh.find_nearest(co) if held > 0.0 else (None,) * 4
            if loc is not None:
                off_body[vi] = dist
                weights = {bn: w * (1.0 - held) for bn, w in weights.items()}
                corners = ref.tris[fidx]
                for b_idx, bary in zip(corners, _barycentric_weights(loc, *(ref.verts[i] for i in corners))):
                    for bn, w in ref.vert_weights[b_idx]:
                        weights[bn] = weights.get(bn, 0.0) + held * bary * w
            veil[vi] = weights
            continue

        top4 = sorted(weights.items(), key=lambda x: -x[1])[:4]
        tot = sum(w for _, w in top4)
        if tot > 1e-6:
            for bn, w in top4:
                vg_map[bn].add([vi], w / tot, "REPLACE")
        else:
            vg_map["Hips"].add([vi], 1.0, "REPLACE")

    for vi, weights in starbloom_cape.even_out(me, veil, off_body).items():
        top4 = sorted(weights.items(), key=lambda x: -x[1])[:4]
        tot = sum(w for _, w in top4)
        for bn, w in top4:
            vg_map[bn].add([vi], w / tot, "REPLACE")


def _apply_blender_cloth_drape(
    grid: list, ref: PrincessRef, n_frames: int = 16,
    inner_collider_bvh=None, inner_clear: float = 0.0060,
) -> list:
    """
    Run an actual Blender 5.3 Cloth Physics simulation on a structured skirt grid (pinned at top waist row)
    to generate organic gravity-settled folds & micro-draped ripples for Option C, colliding cleanly
    against both Princess_Body and any inner sub-layer BVH (bloomers, petticoat, tulle)!
    """
    n_r = len(grid)
    n_c = len(grid[0])
    bm = bmesh.new()
    vgrid = [[bm.verts.new(grid[r][c]) for c in range(n_c)] for r in range(n_r)]
    for r in range(n_r - 1):
        for c in range(n_c):
            cn = (c + 1) % n_c
            bm.faces.new([vgrid[r][c], vgrid[r + 1][c], vgrid[r + 1][cn], vgrid[r][cn]])
    me = bpy.data.meshes.new("_tmp_cloth_drape")
    bm.to_mesh(me)
    bm.free()

    obj = bpy.data.objects.new("_tmp_cloth_drape", me)
    bpy.context.collection.objects.link(obj)

    pin_vg = obj.vertex_groups.new(name="Pin")
    # Pin top 2 waist rows strongly so waist stays glued to Princess_Body
    for c in range(n_c):
        pin_vg.add([c], 1.0, "REPLACE")
        pin_vg.add([n_c + c], 0.75, "REPLACE")

    cmod = obj.modifiers.new(name="Cloth", type="CLOTH")
    cs = cmod.settings
    cs.quality = 5
    cs.mass = 0.28
    cs.tension_stiffness = 18.0
    cs.compression_stiffness = 12.0
    cs.shear_stiffness = 14.0
    cs.bending_stiffness = 1.6
    cs.tension_damping = 8.0
    cs.air_damping = 2.5
    cs.vertex_group_mass = "Pin"
    cs.effector_weights.gravity = 0.65

    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = n_frames
    for f in range(1, n_frames + 1):
        scene.frame_set(f)

    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    eval_me = eval_obj.to_mesh()

    out_grid = []
    for r in range(n_r):
        tv = r / max(1, n_r - 1)
        row = []
        for c in range(n_c):
            orig = grid[r][c]
            sim_co = eval_me.vertices[r * n_c + c].co.copy()
            # Blend 55% organic cloth-sim displacement with structured A-line silhouette so bell volume stays regal
            blended = orig.lerp(sim_co, 0.55 * (tv ** 0.7))
            # Enforce strict clearance outside Princess_Body (keep waist rows r<=1 tucked inside Tier-2 MID_TOP!)
            clear_r = 0.0046 if r <= 1 else 0.012
            blended = ref.push_outside_body(blended, clear_r)
            row.append(blended)
        out_grid.append(row)

    eval_obj.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(me, do_unlink=True)
    scene.frame_set(1)
    if inner_collider_bvh is not None:
        _push_grid_outside_bvh(out_grid, inner_collider_bvh, min_clear=inner_clear, skip_rows=1)
    return out_grid


SLOT_LAYER_TIERS = {
    "LEGWEAR": 1,
    "INNER_TOP": 1,
    "GLOVES": 2,
    "BOTTOM": 3,
    "MID_TOP": 4,
    "SHOES": 4,
    "OUTER_COAT": 5,
}


def compute_shell_profile_metadata(
    mesh_obj, slot: str, z_waist: float, z_skirt_bot: float, active_chains: list, ref: PrincessRef,
) -> tuple:
    """
    Compute (layer_tier, skirt_shell_radii [r_hip, r_mid, r_knee, r_hem], rear_bustle_pad)
    for LayeredClothPhysicsModifier3D in Godot.
    """
    layer_tier = SLOT_LAYER_TIERS.get(slot, 1)
    verts = [v.co for v in mesh_obj.data.vertices]
    skirt_radii = [0.0, 0.0, 0.0, 0.0]
    if slot == "BOTTOM" and active_chains:
        z_span = max(0.10, z_waist - z_skirt_bot)
        t_targets = (0.15, 0.45, 0.75, 1.00)
        band_half = max(0.045, z_span * 0.14)
        for idx, t in enumerate(t_targets):
            zt = z_waist - z_span * t
            rs = [math.hypot(p.x, p.y) for p in verts if abs(p.z - zt) <= band_half]
            if rs:
                skirt_radii[idx] = round(float(np.percentile(rs, 95)), 4)
            elif idx > 0:
                skirt_radii[idx] = skirt_radii[idx - 1]
    # Compute rear bustle pad: max extra rear (-Y in Blender / +Z in Godot) protrusion at z=0.78..0.92 m beyond body rear
    rear_pad = 0.0
    if slot == "BOTTOM" and active_chains:
        body_back = ref.torso_ring_radius(0.85, -math.pi * 0.5)
        rear_ys = [-p.y for p in verts if 0.78 <= p.z <= 0.92 and abs(p.x) <= 0.14 and p.y < 0.0]
        if rear_ys:
            max_back = float(np.percentile(rear_ys, 98))
            extra = max_back - (-body_back.y)
            if extra > 0.030:
                rear_pad = round(min(0.12, max(0.0, extra - 0.025)), 4)
    return layer_tier, skirt_radii, rear_pad


def enforce_intra_garment_sublayer_clearance(mesh_obj, slayers: list, ref: PrincessRef, margin: float = 0.0050, front: float = 0.57):
    """
    Option P3 Post-Morph Intra-Garment Sub-Layer Clearance Pass:
    Guarantees every outer sub_layer (sl_out) sits strictly >= margin outside every inner sub_layer (sl_in)
    across Neutral (Basis), Fat_Bust, MaxStacked, and Tall_Slender on the FINAL decimated mesh!
    """
    unique_layers = sorted(sl for sl in set(slayers) if sl <= 4)
    if len(unique_layers) <= 1:
        return
    me = mesh_obj.data
    n_v = len(me.vertices)
    kbs = me.shape_keys.key_blocks if me.shape_keys else None
    if kbs is None or "Basis" not in kbs:
        return

    layer_tris = {sl: [] for sl in unique_layers}
    for poly in me.polygons:
        pv = poly.vertices
        sl_p = slayers[pv[0]]
        if sl_p in layer_tris and all(slayers[vi] == sl_p for vi in pv):
            for k in range(1, len(pv) - 1):
                layer_tris[sl_p].append((pv[0], pv[k], pv[k + 1]))

    base_z = np.array([kbs["Basis"].data[i].co.z for i in range(n_v)], dtype=np.float32)

    layer_adj = {sl: {} for sl in unique_layers}
    for e in me.edges:
        a, b = e.vertices[0], e.vertices[1]
        if slayers[a] == slayers[b] and slayers[a] in layer_adj:
            sl = slayers[a]
            layer_adj[sl].setdefault(a, []).append(b)
            layer_adj[sl].setdefault(b, []).append(a)

    def _separate_positions(pos_arr: np.ndarray, max_cum_push: float = 0.018) -> np.ndarray:
        """
        Spike-free Cylindrical Radial Monotonic Clamping:
        Checks every inner-layer vertex against outer-layer triangles with a strict global
        <= 1.8 cm cumulative radial cap per vertex and skips open-front split boundary columns
        (within 0.16 rad of open front) so crumpled origami shelves can NEVER form!
        """
        delta = np.zeros_like(pos_arr)
        cur = pos_arr.copy()
        cum_push = np.zeros(n_v, dtype=np.float32)
        for _it in range(6):
            moved = False
            verts = [Vector((float(cur[i, 0]), float(cur[i, 1]), float(cur[i, 2]))) for i in range(n_v)]
            for idx_i, sl_in in enumerate(unique_layers):
                for sl_out in unique_layers[idx_i + 1 :]:
                    if not layer_tris[sl_out]:
                        continue
                    out_tris = []
                    for t0, t1, t2 in layer_tris[sl_out]:
                        p0, p1, p2 = verts[t0], verts[t1], verts[t2]
                        n = (p1 - p0).cross(p2 - p0)
                        ctr = (p0 + p1 + p2) / 3.0
                        rad = Vector((ctr.x, ctr.y - 0.005, 0.0))
                        if n.dot(rad) < 0.0:
                            out_tris.append((t0, t2, t1))
                        else:
                            out_tris.append((t0, t1, t2))
                    out_bvh = BVHTree.FromPolygons(verts, out_tris)
                    push_out = {}
                    for vi in range(n_v):
                        if slayers[vi] != sl_in:
                            continue
                        v = verts[vi]
                        if v.z > 0.89:
                            continue
                        ang_v = math.atan2(v.y - 0.005, v.x)
                        # Skip intentional open-front reveal window when pushing open-front outer layers:
                        # - sl_in <= 2 (front-window petticoat/tulle) vs sl_out >= 3: skip |ang - pi/2| < 0.57 so no front-edge fins!
                        # - sl_in >= 3 (overskirt) vs sl_out >= 4 (hip swags): skip |ang - pi/2| < 0.44
                        da_front = abs(((ang_v - math.pi * 0.5) + math.pi) % (2.0 * math.pi) - math.pi)
                        if sl_out >= 3 and da_front < (front if sl_in <= 2 else 0.44):
                            continue
                        loc, nrm, fidx, dist = out_bvh.find_nearest(v)
                        if loc is None or dist > 0.025 or fidx is None:
                            continue
                        ang_l = math.atan2(loc.y - 0.005, loc.x)
                        da = abs((ang_v - ang_l + math.pi) % (2.0 * math.pi) - math.pi)
                        if da > 0.14 or abs(v.z - loc.z) > 0.025:
                            continue
                        sd = (v - loc).dot(nrm)
                        r_v = math.hypot(v.x, v.y - 0.005)
                        r_l = math.hypot(loc.x, loc.y - 0.005)
                        if sd > -margin and r_v > r_l - margin:
                            need = max(sd + margin, (r_v + margin) - r_l) + 0.0015
                            t0, t1, t2 = out_tris[fidx]
                            any_out_room = False
                            for tv_i in (t0, t1, t2):
                                if base_z[tv_i] > 0.912 or cum_push[tv_i] >= max_cum_push:
                                    continue
                                rad_o = Vector((verts[tv_i].x, verts[tv_i].y - 0.005, 0.0))
                                r_o = rad_o.length
                                r_dir = (rad_o / r_o) if r_o > 1e-4 else nrm
                                step = min(0.010, need, max_cum_push - float(cum_push[tv_i]))
                                prev = push_out.get(tv_i)
                                if step > 1e-4:
                                    any_out_room = True
                                    if prev is None or step > prev[0]:
                                        push_out[tv_i] = (step, r_dir)
                            if (not any_out_room) and sl_in >= 1 and r_v > 0.25 and base_z[vi] <= 0.912 and cum_push[vi] < max_cum_push:
                                rad_in = Vector((v.x, v.y - 0.005, 0.0))
                                r_in_dir = -(rad_in / rad_in.length) if rad_in.length > 1e-4 else -nrm
                                step_in = min(0.010, need, max_cum_push - float(cum_push[vi]))
                                prev_in = push_out.get(vi)
                                if step_in > 1e-4 and (prev_in is None or step_in > prev_in[0]):
                                    push_out[vi] = (step_in, r_in_dir)
                    if push_out:
                        moved = True
                        for tv_i, (amt, p_dir) in push_out.items():
                            d_vec = np.array((p_dir * amt)[:], dtype=np.float32)
                            cur[tv_i] += d_vec
                            delta[tv_i] += d_vec
                            cum_push[tv_i] += amt
            if not moved:
                break
        return delta

    # 1) Separate Basis (Neutral) first and shift all morph targets by the same Basis delta
    base_arr = np.array([kbs["Basis"].data[i].co[:] for i in range(n_v)], dtype=np.float32)
    d_base = _separate_positions(base_arr, max_cum_push=0.018)
    if np.any(d_base != 0.0):
        base_arr += d_base
        kbs["Basis"].data.foreach_set("co", base_arr.reshape(-1))
        me.vertices.foreach_set("co", base_arr.reshape(-1))
        for kb in kbs:
            if kb.name != "Basis":
                ka = np.array([kb.data[i].co[:] for i in range(n_v)], dtype=np.float32) + d_base
                kb.data.foreach_set("co", ka.reshape(-1))

    # 2) Separate disjoint morph presets (Fat_Bust -> remaining MaxStacked -> Tall_Slender)
    preset_groups = [
        (list(FAT_BUST_MORPHS), list(FAT_BUST_MORPHS)),
        (list(EXTREME_STACK_MORPHS), [m for m in EXTREME_STACK_MORPHS if m not in FAT_BUST_MORPHS]),
        (list(TALL_SLENDER_MORPHS), list(TALL_SLENDER_MORPHS)),
    ]
    for eval_morphs, dist_morphs in preset_groups:
        eval_pos = base_arr.copy()
        for mn in eval_morphs:
            if mn in kbs:
                ka = np.array([kbs[mn].data[i].co[:] for i in range(n_v)], dtype=np.float32)
                eval_pos += (ka - base_arr)
        d_m = _separate_positions(eval_pos)
        if np.any(d_m != 0.0):
            valid_dist = [m for m in dist_morphs if m in kbs]
            if valid_dist:
                share = d_m / float(len(valid_dist))
                for mn in valid_dist:
                    ka = np.array([kbs[mn].data[i].co[:] for i in range(n_v)], dtype=np.float32) + share
                    kbs[mn].data.foreach_set("co", ka.reshape(-1))

    # 3) Final 2-pass body-BVH safety clamp on MaxStacked so zero vertex ever dips inside ref.extreme_bvh after sub-layer push!
    for _p in range(2):
        ext_pos = base_arr.copy()
        for mn in EXTREME_STACK_MORPHS:
            if mn in kbs:
                ka = np.array([kbs[mn].data[i].co[:] for i in range(n_v)], dtype=np.float32)
                ext_pos += (ka - base_arr)
        d_ext = np.zeros_like(base_arr)
        for i in range(n_v):
            pe = Vector((float(ext_pos[i, 0]), float(ext_pos[i, 1]), float(ext_pos[i, 2])))
            loc_e, nrm_e, _, _ = ref.extreme_bvh.find_nearest(pe)
            if loc_e is not None:
                sd_e = (pe - loc_e).dot(nrm_e)
                if sd_e < 0.0030:
                    d_ext[i] = np.array((nrm_e * (0.0045 - sd_e))[:], dtype=np.float32)
        if np.any(d_ext != 0.0):
            ext_only = [m for m in EXTREME_STACK_MORPHS if m not in FAT_BUST_MORPHS and m in kbs]
            if ext_only:
                share = d_ext / float(len(ext_only))
                for mn in ext_only:
                    ka = np.array([kbs[mn].data[i].co[:] for i in range(n_v)], dtype=np.float32) + share
                    kbs[mn].data.foreach_set("co", ka.reshape(-1))


def verify_intra_garment_sublayers(mesh_obj, slayers: list, ref: PrincessRef, item_id: str):
    """
    Option P3 Intra-Garment Sub-Layer BVH Self-Test:
    Assert 0 penetrations (inner sub_i > outer sub_j - 2.0 mm) across Neutral, Fat_Bust, MaxStacked, Tall_Slender!
    """
    unique_layers = sorted(sl for sl in set(slayers) if sl <= 4)
    if len(unique_layers) <= 1:
        return
    me = mesh_obj.data
    n_v = len(me.vertices)
    kbs = me.shape_keys.key_blocks if me.shape_keys else None
    b_arr = np.array([kbs["Basis"].data[i].co[:] for i in range(n_v)], dtype=np.float32) if (kbs and "Basis" in kbs) else np.array([v.co[:] for v in me.vertices], dtype=np.float32)

    # Pre-index triangles per sub_layer
    layer_tris = {sl: [] for sl in unique_layers}
    for poly in me.polygons:
        pv = poly.vertices
        sl_p = slayers[pv[0]]
        if sl_p in layer_tris and all(slayers[vi] == sl_p for vi in pv):
            for k in range(1, len(pv) - 1):
                layer_tris[sl_p].append((pv[0], pv[k], pv[k + 1]))

    presets = [
        ("Neutral", []),
        ("Fat_Bust", list(FAT_BUST_MORPHS)),
        ("MaxStacked", list(EXTREME_STACK_MORPHS)),
        ("Tall_Slender", list(TALL_SLENDER_MORPHS)),
    ]
    failures = []
    for pname, pmorphs in presets:
        pos = b_arr.copy()
        if kbs:
            for mn in pmorphs:
                if mn in kbs:
                    kb_arr = np.array([kbs[mn].data[i].co[:] for i in range(n_v)], dtype=np.float32)
                    pos += (kb_arr - b_arr)
        verts = [Vector((float(pos[i, 0]), float(pos[i, 1]), float(pos[i, 2]))) for i in range(n_v)]

        for idx_i, sl_in in enumerate(unique_layers):
            for sl_out in unique_layers[idx_i + 1 :]:
                if not layer_tris[sl_out]:
                    continue
                # Orient outer sub_layer triangles strictly outward from spine (0, 0.005, z)
                out_tris = []
                for t0, t1, t2 in layer_tris[sl_out]:
                    p0, p1, p2 = verts[t0], verts[t1], verts[t2]
                    n = (p1 - p0).cross(p2 - p0)
                    ctr = (p0 + p1 + p2) / 3.0
                    rad = Vector((ctr.x, ctr.y - 0.005, 0.0))
                    if n.dot(rad) < 0.0:
                        out_tris.append((t0, t2, t1))
                    else:
                        out_tris.append((t0, t1, t2))
                out_bvh = BVHTree.FromPolygons(verts, out_tris)
                pokes = 0
                worst = 0.0
                for vi in range(n_v):
                    if slayers[vi] != sl_in:
                        continue
                    v = verts[vi]
                    # Skip shared cinched waist seam (z > 0.89 m) where petticoat & overskirt converge under MID_TOP
                    if v.z > 0.89:
                        continue
                    loc, nrm, _, dist = out_bvh.find_nearest(v)
                    if loc is None or dist > 0.025:
                        continue
                    # Only compare vertices at overlapping azimuth/height (avoid open front arch edges of overskirt!)
                    ang_v = math.atan2(v.y - 0.005, v.x)
                    # Skip intentional open-front reveal window (|ang - pi/2| < 0.44) when testing against open-front overskirt/swags
                    if sl_out >= 3 and abs(((ang_v - math.pi * 0.5) + math.pi) % (2.0 * math.pi) - math.pi) < 0.44:
                        continue
                    ang_l = math.atan2(loc.y - 0.005, loc.x)
                    da = abs((ang_v - ang_l + math.pi) % (2.0 * math.pi) - math.pi)
                    if da > 0.14 or abs(v.z - loc.z) > 0.025:
                        continue
                    sd = (v - loc).dot(nrm)
                    r_v = math.hypot(v.x, v.y - 0.005)
                    r_l = math.hypot(loc.x, loc.y - 0.005)
                    if sd > 0.0020 and r_v > r_l + 0.0010:
                        pokes += 1
                        worst = max(worst, sd * 1000.0)
                if pokes > 0:
                    failures.append((pname, f"sub{sl_in}_vs_sub{sl_out}", pokes, round(worst, 2)))
        # Exploded-shard / edge-stretch sanity check: zero single-vertex spikes under any morph preset!
        if pname != "Neutral":
            disp = np.linalg.norm(pos - b_arr, axis=1)
            max_disp = float(disp.max()) if len(disp) else 0.0
            disp_lim = 0.300 if pname == "MaxStacked" else 0.175
            assert max_disp <= disp_lim, f"[ShardCheck] {item_id} [{pname}] exploded vertex disp={max_disp*100:.1f}cm > {disp_lim*100:.1f}cm!"
            edge_stretch_vis = 0.0
            edge_stretch_all = 0.0
            worst_e = None
            for e in me.edges:
                a, b = e.vertices[0], e.vertices[1]
                l0 = float(np.linalg.norm(b_arr[a] - b_arr[b]))
                l1 = float(np.linalg.norm(pos[a] - pos[b]))
                st = l1 - l0
                if st > edge_stretch_all:
                    edge_stretch_all = st
                if (slayers[a] >= 1 or slayers[b] >= 1) and st > edge_stretch_vis:
                    edge_stretch_vis = st
                    worst_e = (a, b, slayers[a], slayers[b], np.round(b_arr[a], 3).tolist(), np.round(pos[a], 3).tolist(), np.round(b_arr[b], 3).tolist(), np.round(pos[b], 3).tolist())
            stretch_lim = 0.145 if pname == "MaxStacked" else 0.085
            assert edge_stretch_vis <= stretch_lim, f"[ShardCheck] {item_id} [{pname}] visible skirt/bow edge stretch=+{edge_stretch_vis*100:.1f}cm > {stretch_lim*100:.1f}cm! worst={worst_e}"
    assert not failures, f"[IntraSubLayer] {item_id} FAILED: {failures}"
    print(f"[IntraSubLayer] PASS {item_id:38s} layers={unique_layers} (0 pokes, 0 shards across Neutral/Fat_Bust/MaxStacked/Tall_Slender)")


# =============================================================================
# 7-PIECE COURT ROSE COUTURE BUILDERS (OPTION A, OPTION B, OPTION C)
# =============================================================================

def _build_court_rose_item(short_id: str, opt: str, ref: PrincessRef):
    """
    Build one couture prototype item for opt in {'A', 'B', 'C'}.
    Returns (GarmentBuilder, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris).
    """
    z_waist, z_skirt_bot, z_cape_top, z_cape_bot = 0.96, 0.24, 1.31, 0.56

    # -------------------------------------------------------------------------
    # 1. inner_03a.glb — Pose-Safe Off-Shoulder Blouse + Gathered Bishop Puff Sleeves
    # -------------------------------------------------------------------------
    if short_id == "inner_03a":
        slot = "INNER_TOP"
        max_tris = 820 if opt == "A" else (1120 if opt == "B" else 1380)
        gb = GarmentBuilder(f"court_rose_{opt}_inner_03a", ref, SLOT_OFFSETS[slot])

        # Sternum-bridged off-shoulder bodice (z = 0.87..1.23)
        n_u = 36 if opt == "A" else (48 if opt == "B" else 56)
        n_v = 7 if opt == "A" else (9 if opt == "B" else 10)

        def z_top_blouse(ang):
            # Tailored off-shoulder bodice: dips cleanly below armpit at sides (z=1.158) so lowered arms NEVER clip!
            side_w = abs(math.cos(ang))
            return 1.222 - 0.014 * (math.sin(ang) ** 2) - 0.064 * (side_w ** 2.0)

        def z_bot_blouse(ang):
            return 0.875

        _add_couture_torso_loft(
            gb, ref, z_top_blouse, z_bot_blouse, extra_off=0.0005,
            n_u=n_u, n_v=n_v, sternum_bridge=0.88, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v < 0.08 else (0.0, 0.0),
            top_rim_r=0.0024, bot_rim_r=0.0, rim_uv2=(0.0, 1.0),
            smock_amp=(0.0032 if opt == "C" else 0.0), smock_freq=40, wtag=8,
        )

        # Front & back off-shoulder ruffled chest/back flounces (strictly within |x| <= 0.104 so lowered arms stay 100% clear!)
        fl_u = 18 if opt == "A" else (24 if opt == "B" else 28)
        fl_v = 4 if opt == "A" else 5
        for a_center in (math.pi * 0.5, math.pi * 1.5):
            fl_grid = []
            for r in range(fl_v):
                tv = r / (fl_v - 1)
                row = []
                for c in range(fl_u):
                    tu = (c / (fl_u - 1)) - 0.5  # -0.5..+0.5
                    ang = a_center + tu * 1.52   # ~87 deg span across chest/back, well inside armpit!
                    edge_taper = math.cos(tu * math.pi)
                    z = 1.222 - (0.085 * (0.45 + 0.55 * edge_taper)) * tv
                    bp = ref.torso_ring_radius(z, ang)
                    radial = Vector((math.cos(ang), math.sin(ang), 0.0))
                    if opt == "A":
                        wave = 0.010 * tv * (1.0 - 2.0 * abs(((c % 4) / 2.0) - 1.0))
                    elif opt == "B":
                        wave = 0.009 * (tv ** 1.1) * math.sin(tu * math.pi * 8.0)
                    else:
                        wave = 0.011 * tv * math.sin(tu * math.pi * 14.0)
                    flare = (0.006 + 0.024 * (tv ** 1.15)) * (0.35 + 0.65 * edge_taper)
                    p = bp + radial * (SLOT_OFFSETS[slot] + flare + wave)
                    if abs(p.x) > 0.104:
                        p.x = math.copysign(0.104, p.x)
                    p = ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.005)
                    row.append(p)
                fl_grid.append(row)
            gb.add_quad_grid(
                fl_grid, closed_u=False, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.84 else (1.0, 0.0),
                uv_y_range=(0.0, 1.0), wtag=8, double_sided=False, flip_normal=True,
                rolled_lip_mm=gb.rolled_lip_mm * 0.85, lip_inward=False,
            )

        # Gathered off-shoulder bishop puff sleeves (start at t=0.24 mid-bicep -> t=0.52 elbow,
        # sculpted with tailored underarm tuck so lowering arms 24° against ribcage has ZERO rib/arm clipping!)
        sl_u = 16 if opt == "A" else (22 if opt == "B" else 24)
        sl_v = 8 if opt == "A" else (11 if opt == "B" else 12)
        for side in (-1, 1):
            sl_grid = []
            for r in range(sl_v):
                tv = r / (sl_v - 1)
                t = 0.285 + (0.52 - 0.285) * tv
                c_a, tang, up, fwd = ref.arm_center_and_frame(t, side)
                base_r = 0.044 * (1.0 - 0.34 * t)
                bell = math.sin(tv * math.pi)
                puff_max = (0.026 * (bell ** 0.85)) if opt == "A" else (
                    (0.034 * (bell ** 1.15)) if opt == "B" else (0.036 * (bell ** 1.10) + 0.004 * math.sin(tv * math.pi * 6.0))
                )
                row = []
                for ci in range(sl_u):
                    ang = (ci / sl_u) * 2.0 * math.pi
                    rad_dir = up * math.cos(ang) + fwd * math.sin(ang)
                    # Tailored underarm tuck: full luxurious puff on outer/top (+up), sleek fit on underarm (-up)
                    outer_w = 0.04 + 0.96 * max(0.0, 0.28 + 0.72 * math.cos(ang))
                    ruf = (0.007 if opt == "C" else 0.004) * (tv ** 2.0) * math.sin(ang * 8.0) * outer_w
                    p = c_a + rad_dir * (base_r + SLOT_OFFSETS[slot] + 0.004 + puff_max * outer_w + ruf)
                    p = ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.002)
                    row.append(p)
                sl_grid.append(row)
            gb.add_quad_grid(
                sl_grid, closed_u=True, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.12 or v > 0.86) else (0.0, 0.0),
                uv_y_range=(0.0, 0.90), wtag=0, double_sided=False, flip_normal=True,
            )
            # Smocked ribbon cuff bow on outer elbow
            c_e, tang, up, fwd = ref.arm_center_and_frame(0.49, side)
            _add_plush_3d_bow(gb, c_e + up * 0.044, up, scale=0.48, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.028, with_rose=(opt != "A"), wtag=0)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 2. mid_01a.glb — Sweetheart Brocade Stay-Corset (+9.5 mm clear, 8 boning ribs, 3D lacing)
    # -------------------------------------------------------------------------
    elif short_id == "mid_01a":
        slot = "MID_TOP"
        max_tris = 900 if opt == "A" else (1180 if opt == "B" else 1350)
        gb = GarmentBuilder(f"court_rose_{opt}_mid_01a", ref, 0.0095)

        n_u = 40 if opt == "A" else (52 if opt == "B" else 56)
        n_v = 8 if opt == "A" else (10 if opt == "B" else 11)

        def z_top_corset(ang):
            # Iconic royal sweetheart neckline: arched bust cups, graceful center dip, lower back
            front = max(0.0, math.sin(ang))
            x_approx = math.cos(ang)
            dip = 0.036 * math.exp(-((x_approx / 0.24) ** 2)) * front
            cup_arch = 0.022 * math.exp(-(((abs(x_approx) - 0.42) / 0.26) ** 2)) * front
            return 1.215 + cup_arch - dip - 0.038 * (1.0 - front)

        def z_bot_corset(ang):
            # Pointed royal basque V-waist in front + gently scalloped hip tabs
            front = max(0.0, math.sin(ang))
            x_approx = math.cos(ang)
            basque_v = 0.052 * math.exp(-((x_approx / 0.34) ** 2)) * front
            hip_tab = 0.016 * math.exp(-(((abs(x_approx) - 0.82) / 0.22) ** 2))
            return 0.935 - basque_v - hip_tab

        grid = _add_couture_torso_loft(
            gb, ref, z_top_corset, z_bot_corset, extra_off=0.0006,
            n_u=n_u, n_v=n_v, sternum_bridge=0.90, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.08 or v > 0.91) else ((1.0, 0.0) if (abs(co.x) < 0.032 and co.y > 0.04) else (0.0, 0.0)),
            top_rim_r=0.0032, bot_rim_r=0.0030, rim_uv2=(0.0, 1.0),
        )

        # 8 Raised 3D Boning Channels running vertically from sweetheart rim to basque hem
        bone_cols = [int((k / 8.0) * n_u) % n_u for k in range(8)]
        for bc in bone_cols:
            pts = []
            for r in range(n_v):
                p = grid[r][bc]
                rad = Vector((p.x, p.y, 0.0))
                if rad.length > 1e-4:
                    rad.normalize()
                pts.append(p + rad * 0.0022)
            _add_3d_piping_cord(gb, pts, radius=0.0022 if opt == "A" else 0.0019, closed=False, n_sides=4,
                                mat="mat_metal", uv2=(0.0, 1.0), uv_y=0.0, wtag=0)

        # Real 3D Crisscross Front Ribbon Laces + 12 Gold Grommet Eyelets
        n_lace = 5 if opt == "A" else 6
        lace_z = [1.145 - k * (0.215 / max(1, n_lace - 1)) for k in range(n_lace)]
        left_pts = []
        right_pts = []
        for kz, lz in enumerate(lace_z):
            lx = -0.022 * (1.0 - 0.18 * (kz / max(1, n_lace - 1)))
            rx = -lx
            pl = ref.torso_ring_radius(lz, math.pi * 0.5 + 0.20)
            pr = ref.torso_ring_radius(lz, math.pi * 0.5 - 0.20)
            pl = Vector((lx, max(pl.y, _couture_bust_peak_y(ref, lz) * 0.89 if lz > 1.10 else pl.y) + 0.0125, lz))
            pr = Vector((rx, max(pr.y, _couture_bust_peak_y(ref, lz) * 0.89 if lz > 1.10 else pr.y) + 0.0125, lz))
            left_pts.append(pl)
            right_pts.append(pr)
            # Gold grommet eyelets
            gb.add_gem_or_button(pl, 0.0032, 0.0024, 0.0032, mat="mat_metal", uv2=(0.0, 1.0), segs=6)
            gb.add_gem_or_button(pr, 0.0032, 0.0024, 0.0032, mat="mat_metal", uv2=(0.0, 1.0), segs=6)
        for k in range(n_lace - 1):
            _add_3d_piping_cord(gb, [left_pts[k], right_pts[k + 1]], radius=0.0018, n_sides=4,
                                mat="mat_cloth", uv2=(1.0, 0.0), wtag=0)
            _add_3d_piping_cord(gb, [right_pts[k], left_pts[k + 1]], radius=0.0018, n_sides=4,
                                mat="mat_cloth", uv2=(1.0, 0.0), wtag=0)
        # Tiny satin bow at bottom of corset lacing
        mid_bot = (left_pts[-1] + right_pts[-1]) * 0.5 + Vector((0.0, 0.004, -0.008))
        _add_plush_3d_bow(gb, mid_bot, Vector((0.0, 1.0, 0.0)), scale=0.45, style=opt,
                          mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.032, with_rose=False, wtag=0)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 3. bottom_01a.glb — Lush Convex Bell-Tulip Cupola High-Low Royal Ballgown
    #    (0) Modest Ivory Ruffled Lace Pumpkin Bloomers (wtag=0 body-skinned, z=0.66..0.935 m)
    #    (1) Inner Ruffled Ivory Petticoat (convex cupola, z=0.59..0.945 m)
    #    (2) Main Sweeping Open-Front High-Low Satin Overskirt (convex cupola + holding rows tv=0.895/0.915)
    #    (3) Soft Scalloped U-Festoon Hip Swags + Plush 3D Rose Bows & Rear Bustle Bow
    # -------------------------------------------------------------------------
    elif short_id == "bottom_01a":
        slot = "BOTTOM"
        # Generous structured budgets so decimation NEVER mangles the clean quad-ring hemline!
        max_tris = 2900 if opt == "A" else (3700 if opt == "B" else 4600)
        gb = GarmentBuilder(f"court_rose_{opt}_bottom_01a", ref, SLOT_OFFSETS[slot])
        z_skirt_bot = 0.22

        def _bell_cupola(tv: float) -> float:
            """Snug waist cinch over top 14% transitioning smoothly into a lush convex anime crinoline cupola!"""
            c = max(0.0, min(1.0, tv / 0.14))
            cinch = c * c * (3.0 - 2.0 * c)
            return cinch * (0.32 * tv + 0.68 * math.sin(tv * math.pi * 0.5))

        # Layer 0: Modest Ivory Ruffled Lace Pumpkin Bloomers / Culottes (wtag=0 body-skinned -> Gale-wind safe!)
        # Pelvis brief band (z=0.80..0.935 m)
        gb.add_ring_band(
            0.80, 0.935, extra_off=0.002, n_u=22, n_v=4,
            mat="mat_cloth", uv2=(1.0, 0.0), uv_y_range=(0.38, 0.50), wtag=0, flare_bot=0.006,
        )
        # Two cute puffed pumpkin bloomer leg tubes (z=0.68..0.84 m) + ruffled scalloped lace cuffs (z=0.66..0.70 m)
        bl_u = 14 if opt == "A" else 16
        for side in (-1, 1):
            bl_grid = []
            for r in range(5):
                tv = r / 4.0
                z = 0.84 + (0.68 - 0.84) * tv
                lc = ref.leg_center(z, side)
                puff = 0.010 + 0.020 * math.sin(tv * math.pi)
                row = []
                for c in range(bl_u):
                    ang = (c / bl_u) * 2.0 * math.pi
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    ray_d = min(0.072, max(0.048, abs(lc.x) - 0.002))
                    hit, _, _, _ = ref.bvh.ray_cast(lc + rad * ray_d, -rad, ray_d + 0.04)
                    bp = hit if (hit is not None and (hit.x * side > -0.004)) else (lc + rad * 0.056)
                    p = ref.push_outside_body(bp + rad * (SLOT_OFFSETS[slot] + puff), SLOT_OFFSETS[slot] + 0.004)
                    row.append(p)
                bl_grid.append(row)
            gb.add_quad_grid(bl_grid, closed_u=True, mat="mat_cloth", uv2=(1.0, 0.0),
                             uv_y_range=(0.38, 0.52), wtag=0, double_sided=False, flip_normal=True)
            # Ruffled lace bloomer hem cuff (z=0.66..0.70 m)
            gb.add_leg_tube(
                0.66, 0.70, side, extra_off=0.014, flare_bot=0.012, n_u=bl_u, n_v=3,
                mat="mat_sheer", uv2=(1.0, 0.0), uv_y_range=(0.82, 1.0),
            )

        # Layer 1: Inner ruffled ivory petticoat underskirt (snug at z=0.945 waist -> lush convex bell at z=0.59!)
        pet_u = 28 if opt == "A" else (34 if opt == "B" else 40)
        pet_tvs = [0.0, 0.14, 0.32, 0.56, 0.78, 0.895, 0.915, 1.0]
        pet_angles = [math.pi * 0.5 + (c / pet_u) * 2.0 * math.pi for c in range(pet_u)]
        pet_rw = [Vector((ref.torso_ring_radius(0.945, a).x, ref.torso_ring_radius(0.945, a).y - 0.005)).length for a in pet_angles]
        pet_rh = [max(pet_rw[i] + 0.012, Vector((ref.torso_ring_radius(0.84, a).x, ref.torso_ring_radius(0.84, a).y - 0.005)).length + 0.012) for i, a in enumerate(pet_angles)]
        pet_grid = []
        for tv in pet_tvs:
            bell_t = _bell_cupola(tv)
            hip_e = min(1.0, tv / 0.28)
            hip_e = hip_e * hip_e * (3.0 - 2.0 * hip_e)
            row = []
            for c, ang in enumerate(pet_angles):
                z = 0.945 + (0.59 - 0.945) * tv
                br = pet_rw[c] + (pet_rh[c] - pet_rw[c]) * hip_e
                fl = 0.175 * bell_t
                ruf = (0.013 if opt == "C" else 0.009) * bell_t * math.sin(ang * (18 if opt == "C" else 14))
                rad_tot = br + SLOT_OFFSETS[slot] + 0.002 + fl + ruf
                p = Vector((rad_tot * math.cos(ang), 0.005 + rad_tot * math.sin(ang), z))
                p = ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.004)
                row.append(p)
            pet_grid.append(row)
        gb.add_quad_grid(
            pet_grid, closed_u=True, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (1.0, 0.0),
            uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True,
        )
        # Option C extra fluffy tiered tulle petticoat ruffle peeking at z=0.575!
        if opt == "C":
            tulle_grid = []
            for tv in (0.0, 0.45, 1.0):
                row = []
                for c, ang in enumerate(pet_angles):
                    z = 0.72 + (0.575 - 0.72) * tv
                    br = pet_rh[c] + 0.095 + 0.115 * math.sin(tv * math.pi * 0.5)
                    ruf = 0.015 * tv * math.sin(ang * 24.0)
                    p = Vector(((br + ruf) * math.cos(ang), 0.005 + (br + ruf) * math.sin(ang), z))
                    row.append(ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.008))
                tulle_grid.append(row)
            gb.add_quad_grid(tulle_grid, closed_u=True, mat="mat_sheer", uv2=(1.0, 0.0),
                             uv_y_range=(0.75, 1.0), wtag=1, double_sided=False, flip_normal=True)

        # Layer 2: Main sweeping OPEN-FRONT HIGH-LOW pleated satin overskirt (LUSH CONVEX BELL-TULIP CUPOLA!)
        sk_u = 36 if opt == "A" else (48 if opt == "B" else 56)
        sk_tvs = ([0.0, 0.12, 0.26, 0.44, 0.64, 0.80, 0.895, 0.915, 1.0] if opt == "A"
                  else [0.0, 0.10, 0.22, 0.36, 0.52, 0.68, 0.81, 0.895, 0.915, 1.0])
        a_start = math.pi * 0.5 + 0.44
        a_end = math.pi * 2.5 - 0.44
        col_angles = [a_start + (a_end - a_start) * (c / max(1, sk_u - 1)) for c in range(sk_u)]
        r_w = []
        r_h = []
        for ang in col_angles:
            bw = ref.torso_ring_radius(0.945, ang)
            bh = ref.torso_ring_radius(0.84, ang)
            rw = Vector((bw.x, bw.y - 0.005)).length
            rh = max(rw + 0.014, Vector((bh.x, bh.y - 0.005)).length + 0.016)
            r_w.append(rw)
            r_h.append(rh)

        sk_grid = []
        for tv in sk_tvs:
            bell_t = _bell_cupola(tv)
            hip_t = min(1.0, tv / 0.28)
            hip_ease = hip_t * hip_t * (3.0 - 2.0 * hip_t)
            row = []
            for c, ang in enumerate(col_angles):
                tu = c / max(1, sk_u - 1)
                edge_open = math.sin(min(1.0, min(tu, 1.0 - tu) / 0.18) * math.pi * 0.5)
                front_w = max(0.0, math.sin(ang))
                back_w = max(0.0, -math.sin(ang))
                hem_z = 0.23 + 0.44 * (front_w ** 1.20) + 0.14 * (1.0 - edge_open) - 0.02 * (back_w ** 1.5)
                z = 0.945 + (hem_z - 0.945) * tv
                base_r = r_w[c] + (r_h[c] - r_w[c]) * hip_ease
                fl_x = 0.28 if opt != "A" else 0.26
                fl_y = 0.27 + 0.06 * back_w
                # Lush convex bell-tulip cupola blooming cleanly below the snug cinched waist!
                fl = (fl_x * (math.cos(ang) ** 2) + fl_y * (math.sin(ang) ** 2)) * bell_t
                if opt == "A":
                    phase = (tu * 14.0) % 1.0
                    tri_p = 1.0 - 4.0 * abs(phase - 0.5)
                    pl = 0.018 * bell_t * tri_p * edge_open
                elif opt == "B":
                    pl = (0.016 * math.sin(ang * 12.0) + 0.006 * math.cos(ang * 24.0)) * bell_t * edge_open
                else:
                    smock = 0.005 * math.exp(-((tv / 0.18) ** 2)) * (tv / 0.12 if tv < 0.12 else 1.0) * math.sin(ang * 32.0)
                    pl = (0.017 * math.sin(ang * 14.0) + 0.008 * math.sin(ang * 28.0 + 0.5)) * bell_t * edge_open + smock
                rad_total = base_r + SLOT_OFFSETS[slot] + 0.003 + 0.024 * bell_t + fl + pl
                p = Vector((rad_total * math.cos(ang), 0.005 + rad_total * math.sin(ang), z))
                p = ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.006)
                row.append(p)
            sk_grid.append(row)

        if opt == "C":
            sk_grid = _apply_blender_cloth_drape(sk_grid, ref, n_frames=16)

        gb.add_quad_grid(
            sk_grid, closed_u=False, mat="mat_cloth",
            uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (0.0, 0.0),
            uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True,
        )
        # Solidified 3.0 mm rolled gold piping cord along the sweeping curved high-low hem!
        _add_3d_piping_cord(gb, sk_grid[-1], radius=0.0030, closed=False, n_sides=4,
                            mat="mat_metal" if opt == "A" else "mat_cloth", uv2=(0.0, 1.0), uv_y=1.0, wtag=1)

        # Layer 3: Soft Rounded Scalloped U-Festoon Hip Swags (gathered gracefully up at front hip bows & rear bustle!)
        sw_u = 16 if opt == "A" else (20 if opt == "B" else 22)
        sw_tvs = [0.0, 0.18, 0.42, 0.68, 0.895, 0.915, 1.0]
        for side_idx, (a0, a1) in enumerate([
            (math.pi * 0.5 + 0.44, math.pi * 1.5 - 0.16),   # Left hip U-festoon swag
            (-math.pi * 0.5 + 0.16, math.pi * 0.5 - 0.44),  # Right hip U-festoon swag
        ]):
            sw_grid = []
            for tv in sw_tvs:
                bell_s = _bell_cupola(tv)
                row = []
                for c in range(sw_u):
                    tu = c / (sw_u - 1)
                    ang = a0 + (a1 - a0) * tu
                    # Soft rounded U-festoon dip: pinned high at front hip bow (tu=0) & rear bustle (tu=1), dipping smoothly in middle!
                    festoon = math.sin(tu * math.pi) ** 1.30
                    z_top = 0.945
                    z_drop = 0.84 - 0.20 * festoon
                    z = z_top + (z_drop - z_top) * tv
                    bh = ref.torso_ring_radius(max(0.76, z), ang)
                    base_r = Vector((bh.x, bh.y - 0.005)).length
                    # Convex cupola drape hugging outside the overskirt cleanly (0.0 at tv=0 waist!)
                    bell_swag = (0.145 * bell_s + 0.042 * math.sin(tv * math.pi)) * (0.30 + 0.70 * festoon)
                    fold = 0.006 * math.sin(tv * math.pi * 3.0) * bell_s * festoon
                    rad_tot = base_r + SLOT_OFFSETS[slot] + 0.005 + bell_swag + fold
                    p = Vector((rad_tot * math.cos(ang), 0.005 + rad_tot * math.sin(ang), z))
                    p = ref.push_outside_body(p, SLOT_OFFSETS[slot] + 0.009)
                    row.append(p)
                sw_grid.append(row)
            gb.add_quad_grid(
                sw_grid, closed_u=False, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v >= 0.905 else (1.0, 0.0),
                uv_y_range=(0.0, 1.0), wtag=1, double_sided=False, flip_normal=True,
            )

        # Plush 3D Satin Hip Bows & Rose Rosettes gathered at front-hip festoon peaks + Center-Back Bustle Bow
        for sgn in (-1.0, 1.0):
            hip_ang = math.pi * 0.5 + sgn * 0.68
            bp_h = ref.torso_ring_radius(0.85, hip_ang)
            rad_h = Vector((math.cos(hip_ang), math.sin(hip_ang), 0.0))
            bow_pos = bp_h + rad_h * 0.048
            _add_plush_3d_bow(gb, bow_pos, rad_h, scale=0.92, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.085, with_rose=True, wtag=1)

        # Grand back bustle bow at rear waist
        bp_b = ref.torso_ring_radius(0.90, -math.pi * 0.5)
        _add_plush_3d_bow(gb, bp_b + Vector((0.0, -0.052, 0.0)), Vector((0.0, -1.0, 0.0)),
                          scale=1.22, style=opt, mat="mat_cloth", uv2=(1.0, 0.0),
                          tail_len=0.135, with_rose=True, wtag=1)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 4. outer_06a.glb — Back-Draped Gossamer Fairy-Wing Organza Shawl (100% Unobstructed Front Corset!)
    #    Throat rose-gem clasp + dainty collarbone straps + twin petal-cut wings strictly BEHIND shoulders (y < -0.04m)
    # -------------------------------------------------------------------------
    elif short_id == "outer_06a":
        slot = "OUTER_COAT"
        max_tris = 950 if opt == "A" else (1250 if opt == "B" else 1450)
        gb = GarmentBuilder(f"court_rose_{opt}_outer_06a", ref, 0.0145)

        # Dainty gold-edged collarbone straps from throat brooch (z=1.295) over outer shoulders to back cape anchor
        bp_clasp = ref.torso_ring_radius(1.295, math.pi * 0.5)
        clasp_c = Vector((0.0, bp_clasp.y + 0.018, 1.295))
        for sgn in (-1.0, 1.0):
            strap_pts = [
                clasp_c + Vector((sgn * 0.012, -0.002, 0.002)),
                Vector((sgn * 0.068, bp_clasp.y + 0.012, 1.326)),
                Vector((sgn * 0.118, 0.005, 1.338)),
                Vector((sgn * 0.138, -0.058, 1.305)),
            ]
            strap_pts = [ref.push_outside_body(p, 0.012) for p in strap_pts]
            _add_3d_piping_cord(gb, strap_pts, radius=0.0038, closed=False, n_sides=5,
                                mat="mat_metal", uv2=(0.0, 1.0), uv_y=0.0, wtag=0)

        # Twin translucent petal-cut fairy-wing organza panels draped STRICTLY BEHIND shoulders & arms (y <= -0.045m!)
        # Leaves 100% of front sweetheart corset bodice, 8 boning ribs, & front lacing completely unobstructed!
        layers = [(1.305, 0.52, 0.34, 4)] if opt == "A" else [
            (1.308, 0.48, 0.36, 4),
            (1.302, 0.70, 0.28, 5),
        ]
        n_u = 14 if opt == "A" else (18 if opt == "B" else 20)
        n_v = 7 if opt == "A" else 8
        for l_idx, (z_t, z_b, max_x, petals) in enumerate(layers):
            for sgn in (-1.0, 1.0):
                grid = []
                for r in range(n_v):
                    tv = r / (n_v - 1)
                    row = []
                    for c in range(n_u):
                        tu = c / (n_u - 1)  # 0=inner spine -> 1=outer flared fairy wing tip
                        # Width expands gracefully outward behind her arms to |x| = 0.34..0.36m!
                        x_top = sgn * (0.012 + 0.128 * tu)
                        x_bot = sgn * (0.015 + (max_x - 0.015) * (tu ** 0.92))
                        x = x_top + (x_bot - x_top) * (tv ** 0.85)
                        # Petal-cut scalloped fairy wing hem: sweeps longer at outer tips & center lobes
                        petal_wave = 0.042 * abs(math.sin(tu * math.pi * petals))
                        z_hem = z_b + 0.08 * (1.0 - tu) - petal_wave
                        z = z_t + (z_hem - z_t) * tv
                        # Strictly behind torso & arms (y <= -0.052m -> sweeping to -0.26m in back!)
                        y_base = -0.058 - 0.018 * l_idx - 0.165 * (tv ** 1.15) - 0.035 * (1.0 - tu) * tv
                        billow = -0.014 * tv * math.sin(tu * math.pi * petals * 1.5)
                        p = Vector((x, y_base + billow, z))
                        p = ref.push_outside_body(p, 0.018)
                        row.append(p)
                    grid.append(row)
                gb.add_quad_grid(
                    grid, closed_u=False, mat="mat_sheer",
                    uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.88 or v <= 0.06) else (0.0, 0.0),
                    uv_y_range=(0.0, 1.0), wtag=5, double_sided=False, flip_normal=(sgn < 0),
                    rolled_lip_mm=gb.rolled_lip_mm * 0.75, lip_inward=True,
                )

        # Sculpted 3D Faceted Rose-Gem & Gold Filigree Throat Brooch at hollow of throat
        gb.add_gem_or_button(clasp_c, 0.016, 0.007, 0.019, mat="mat_metal", uv2=(0.0, 1.0), segs=10)
        gb.add_gem_or_button(clasp_c + Vector((0.0, 0.005, 0.0)), 0.010, 0.006, 0.012, mat="mat_cloth", uv2=(0.0, 0.0), segs=8)
        for dx, dz in ((-0.010, -0.018), (0.0, -0.023), (0.010, -0.018)):
            gb.add_gem_or_button(clasp_c + Vector((dx, 0.003, dz)), 0.0035, 0.0035, 0.0045, mat="mat_metal", uv2=(0.0, 1.0), segs=6)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 5. leg_01b.glb — Clean Silk Thigh-Highs (z=0.02..0.56 m Zettai Ryoiki!) + Top 4.5cm Lace Welt & Bows
    # -------------------------------------------------------------------------
    elif short_id == "leg_01b":
        slot = "LEGWEAR"
        max_tris = 680 if opt == "A" else (840 if opt == "B" else 980)
        gb = GarmentBuilder(f"court_rose_{opt}_leg_01b", ref, SLOT_OFFSETS[slot])

        lu = 18 if opt == "A" else (22 if opt == "B" else 24)
        lv = 9 if opt == "A" else 11
        for side in (-1, 1):
            # Smooth unpatterned silk stocking shaft (z=0.02..0.52m, UV.y mapped strictly to clean silk band 0.38..0.52!)
            gb.add_leg_tube(
                0.02, 0.520, side, extra_off=0.0005, n_u=lu, n_v=lv,
                mat="mat_cloth",
                uv2=(0.0, 0.0),
                uv_y_range=(0.38, 0.52),
            )
            # Top 4.5 cm scalloped Chantilly lace thigh welt (z=0.515..0.560m)
            gb.add_leg_tube(
                0.515, 0.560, side, extra_off=0.0036, n_u=lu, n_v=3,
                mat="mat_sheer", uv2=(1.0, 0.0), ruffle_top=(0.006 if opt == "C" else 0.004),
                uv_y_range=(0.82, 1.0),
            )
            # Cute plush 3D satin bow on outer-front thigh welt (z=0.538m)
            lc = ref.leg_center(0.538, side)
            out_dir = Vector((float(side) * 0.72, 0.69, 0.0)).normalized()
            ray_d = 0.095
            hit, _, _, _ = ref.bvh.ray_cast(lc + out_dir * ray_d, -out_dir, ray_d + 0.03)
            bp_b = hit if (hit is not None and hit.x * side > 0.0) else (lc + out_dir * 0.068)
            bow_p = ref.push_outside_body(bp_b + out_dir * 0.008, SLOT_OFFSETS[slot] + 0.007)
            _add_plush_3d_bow(gb, bow_p, out_dir, scale=0.52, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.036, with_rose=(opt != "A"), wtag=0)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 6. glove_01b.glb — V-Pointed Bridal Lace Opera Sleeves (+2 mm finger clearance)
    # -------------------------------------------------------------------------
    elif short_id == "glove_01b":
        slot = "GLOVES"
        max_tris = 580 if opt == "A" else (740 if opt == "B" else 880)
        gb = GarmentBuilder(f"court_rose_{opt}_glove_01b", ref, SLOT_OFFSETS[slot])

        gu = 14 if opt == "A" else (18 if opt == "B" else 20)
        gv = 8 if opt == "A" else 10
        for side in (-1, 1):
            gb.add_arm_sleeve(
                0.45, 1.03, side, n_u=gu, n_v=gv,
                puff_fn=lambda tv: (0.006 * (1.0 - tv) ** 2.0) + 0.0005,
                mat="mat_sheer",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v < 0.10 or v > 0.90) else (0.0, 0.0),
                uv_y_range=(0.0, 1.0),
                open_cuff_ruffle=0.0,
            )
            gb.add_arm_sleeve(
                0.43, 0.50, side, n_u=gu, n_v=3,
                puff_fn=lambda tv: 0.011 * (1.0 - tv) + 0.003,
                mat="mat_sheer", uv2=(1.0, 0.0), uv_y_range=(0.0, 0.45),
                open_cuff_ruffle=(0.007 if opt == "C" else 0.004),
            )
            c_e, tang, up, fwd = ref.arm_center_and_frame(0.47, side)
            _add_plush_3d_bow(gb, c_e + up * 0.044, up, scale=0.42, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.025, with_rose=False, wtag=0)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    # -------------------------------------------------------------------------
    # 7. shoe_03a.glb — Single Continuous Closed-Loop Rounded-Almond Satin Mary-Jane Court Pump
    #    ZERO vertical heel spikes, ZERO origami toe horns, smooth analytic foot-envelope clearance!
    # -------------------------------------------------------------------------
    elif short_id == "shoe_03a":
        slot = "SHOES"
        max_tris = 920 if opt == "A" else (1120 if opt == "B" else 1280)
        gb = GarmentBuilder(f"court_rose_{opt}_shoe_03a", ref, SLOT_OFFSETS[slot])

        for side in (-1, 1):
            _vs_03a = len(gb.bm.verts)
            # Exact left/right foot bounding box from Princess_Body (z < 0.088 m)
            fverts = [v for v in ref.verts if v.z < 0.088 and (v.x * side > 0.01)]
            fy_min = min(v.y for v in fverts)
            fy_max = max(v.y for v in fverts)
            fy_mid = 0.5 * (fy_min + fy_max)
            heel_vs = [v for v in fverts if v.y <= fy_mid]
            fore_vs = [v for v in fverts if v.y > fy_mid]
            cx_heel = 0.5 * (min(v.x for v in heel_vs) + max(v.x for v in heel_vs))
            cx_fore = 0.5 * (min(v.x for v in fore_vs) + max(v.x for v in fore_vs))
            half_w_h = 0.5 * (max(v.x for v in heel_vs) - min(v.x for v in heel_vs)) + 0.011
            half_w_f = 0.5 * (max(v.x for v in fore_vs) - min(v.x for v in fore_vs)) + 0.013
            half_w = max(half_w_h, half_w_f)
            toe_vs = [v for v in fverts if v.y > fy_max - 0.050]
            fz_toe_max = max(v.z for v in toe_vs) if toe_vs else 0.036

            y_back = fy_min - 0.009
            y_front = fy_max + 0.015
            foot_len = max(0.16, y_front - y_back)
            y_mid = 0.5 * (y_back + y_front)
            sole_h = 0.012
            dome_h = max(0.054, fz_toe_max + 0.018)

            def _pump_planform(ang: float, scale_r: float = 1.0):
                sy = math.sin(ang)  # -1 heel .. +1 toe
                ca = math.cos(ang)
                t_len = 0.5 * (sy + 1.0)  # 0 heel .. 1 toe
                cx_t = cx_heel + (cx_fore - cx_heel) * t_len
                w_prof = (
                    0.82 * math.exp(-((t_len / 0.24) ** 2))
                    + 0.72 * math.exp(-(((t_len - 0.38) / 0.18) ** 2))
                    + 1.04 * math.exp(-(((t_len - 0.68) / 0.24) ** 2))
                    + 0.76 * math.exp(-(((t_len - 0.94) / 0.15) ** 2))
                )
                w_prof = max(0.70, min(1.06, w_prof))
                px = cx_t + ca * half_w * w_prof * scale_r
                py = y_mid + sy * (foot_len * 0.5) * scale_r
                return px, py, t_len, cx_t

            n_u = 20 if opt == "A" else 24

            # 1) Contoured rounded-almond outsole (z = -0.003..0.012 m, gold trim welt + bottom cap)
            sole_grid = []
            for z_ring, sr in [(-0.003, 0.96), (0.004, 1.02), (sole_h, 1.01)]:
                row = []
                for ci in range(n_u):
                    ang = (ci / n_u) * 2.0 * math.pi
                    px, py, _, _ = _pump_planform(ang, sr)
                    row.append(Vector((px, py, z_ring)))
                sole_grid.append(row)
            gb.add_quad_grid(sole_grid, closed_u=True, mat="mat_cloth", uv2=(0.0, 1.0),
                             uv_y_range=(0.40, 0.45), wtag=0, double_sided=False, flip_normal=False)

            # Bottom sole cap fan strictly below foot bottom (z = -0.003)
            mi_c = gb.mat_idx("mat_cloth")
            bot_c = gb.bm.verts.new(Vector((0.5 * (cx_heel + cx_fore), y_mid, -0.003)))
            bot_c[gb.wtag] = 0
            bot_ring = []
            for ci in range(n_u):
                px, py, _, _ = _pump_planform((ci / n_u) * 2.0 * math.pi, 0.96)
                bv = gb.bm.verts.new(Vector((px, py, -0.003)))
                bv[gb.wtag] = 0
                bot_ring.append(bv)
            for ci in range(n_u):
                gb._make_face([bot_c, bot_ring[(ci + 1) % n_u], bot_ring[ci]],
                              [(0.5, 0.42)] * 3, mi_c, (0.0, 1.0), None)

            # Sleek sculpted tapered court heel block strictly under heel (z = -0.004..0.010 m)
            h_grid = []
            for zh, sr in [(-0.004, 0.72), (0.003, 0.88), (0.010, 0.96)]:
                row = []
                for ci in range(12):
                    ang = (ci / 12) * 2.0 * math.pi
                    hx = cx_heel + math.cos(ang) * (half_w * 0.52 * sr)
                    hy = (y_back + 0.016) + math.sin(ang) * (0.018 * sr)
                    row.append(Vector((hx, hy, zh)))
                h_grid.append(row)
            gb.add_quad_grid(h_grid, closed_u=True, mat="mat_metal", uv2=(0.0, 1.0),
                             uv_y_range=(0.40, 0.45), wtag=0, double_sided=False, flip_normal=False)

            # 2) Single continuous closed-loop satin vamp + rounded heel counter (ZERO heel spikes, ZERO toe horns!)
            vamp_rows = 6 if opt == "A" else 7
            vamp_grid = []
            for r in range(vamp_rows):
                tv = r / (vamp_rows - 1)  # 0 = sole welt .. 1 = smooth curved upper rim
                row = []
                for ci in range(n_u):
                    ang = (ci / n_u) * 2.0 * math.pi
                    px_s, py_s, t_len, cx_t = _pump_planform(ang, 1.00)
                    # Smooth D'Orsay mid-instep scoop (0.036m at t_len=0.46), rounded heel counter (0.068m at t_len=0.0),
                    # and lush rounded satin toe dome (dome_h at t_len>0.62)!
                    rim_z = 0.068 - 0.032 * math.exp(-(((t_len - 0.46) / 0.22) ** 2))
                    if t_len > 0.62:
                        toe_blend = min(1.0, (t_len - 0.62) / 0.20)
                        shrink = 1.0 - (0.14 + 0.20 * toe_blend) * (tv ** 1.45)
                        px = cx_t + (px_s - cx_t) * shrink
                        py = py_s + 0.006 * toe_blend * math.sin(tv * math.pi * 0.65)
                        target_z = rim_z * (1.0 - toe_blend) + dome_h * toe_blend
                        pz = sole_h + (target_z - sole_h) * (tv * (1.0 - toe_blend) + math.sin(tv * math.pi * 0.5) * toe_blend)
                    else:
                        shrink = 1.0 - 0.08 * tv
                        px = cx_t + (px_s - cx_t) * shrink
                        py = py_s
                        pz = sole_h + (rim_z - sole_h) * tv
                    p_vamp = Vector((px, py, pz))
                    if tv > 0.15:
                        p_vamp = ref.push_outside_body(p_vamp, 0.0068)
                    row.append(p_vamp)
                vamp_grid.append(row)
            gb.add_quad_grid(
                vamp_grid, closed_u=True, mat="mat_cloth",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if v > 0.88 else (0.0, 0.0),
                uv_y_range=(0.35, 0.55), wtag=0, double_sided=False, flip_normal=False,
            )

            # Smooth enclosed satin toe-box dome cap (fan over front toes t_len >= 0.62 -> 100% polished oval satin toe!)
            top_row = vamp_grid[-1]
            toe_idxs = [ci for ci in range(n_u) if 0.5 * (math.sin((ci / n_u) * 2.0 * math.pi) + 1.0) >= 0.60]
            if len(toe_idxs) >= 3:
                # Order front indices smoothly from right side (+X) across toe (+Y) to left side (-X)
                toe_idxs.sort(key=lambda idx: (idx / n_u) * 2.0 * math.pi)
                cap_center = Vector((cx_fore, y_mid + foot_len * 0.24, dome_h + 0.005))
                v_cap = gb.bm.verts.new(cap_center)
                v_cap[gb.wtag] = 0
                t_verts = []
                for idx in toe_idxs:
                    bv = gb.bm.verts.new(top_row[idx])
                    bv[gb.wtag] = 0
                    t_verts.append(bv)
                for k in range(len(t_verts) - 1):
                    gb._make_face([v_cap, t_verts[k], t_verts[k + 1]],
                                  [(0.5, 0.45)] * 3, mi_c, (0.0, 0.0), None)

            # Dainty curved Mary-Jane instep strap across arch (pushed cleanly outside instep skin/stocking!)
            strap_pts = []
            for k in range(7):
                u_s = k / 6.0
                ang_s = u_s * math.pi  # 0 (+X) over top (pi/2) to pi (-X)
                sx = cx_heel * 0.5 + cx_fore * 0.5 + math.cos(ang_s) * (half_w * 0.90)
                sz = 0.038 + math.sin(ang_s) * 0.042
                strap_pts.append(ref.push_outside_body(Vector((sx, y_mid + 0.006, sz)), 0.0062))
            _add_3d_piping_cord(gb, strap_pts, radius=0.0028, closed=False, n_sides=4,
                                mat="mat_cloth", uv2=(1.0, 0.0), uv_y=0.45, wtag=0)

            # Snug ankle-hugging crisscross ballet satin ribbons (z=0.088..0.188m, +3.6 mm tight over stocking, 0 Achilles float!)
            n_rib = 16
            for r_dir in (-1.0, 1.0):
                r_pts = []
                for k in range(n_rib):
                    tk = k / (n_rib - 1)
                    zk = 0.088 + 0.100 * tk
                    # Compute true flesh centroid of this leg slice at height zk so rays aim directly through Achilles & shin center!
                    slice_vs = [v for v in ref.verts if abs(v.z - zk) < 0.016 and (v.x * side > 0.005)]
                    if slice_vs:
                        lc = Vector((
                            0.5 * (min(v.x for v in slice_vs) + max(v.x for v in slice_vs)),
                            0.5 * (min(v.y for v in slice_vs) + max(v.y for v in slice_vs)),
                            zk,
                        ))
                    else:
                        lc = ref.leg_center(zk, side)
                    ang = math.pi * 0.5 + r_dir * tk * math.pi * 1.45
                    rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                    ray_d = min(0.068, max(0.046, abs(lc.x) - 0.003))
                    hit, nrm_h, _, _ = ref.bvh.ray_cast(lc + rad * ray_d, -rad, ray_d + 0.03)
                    if hit is not None and (hit.x * side > 0.002):
                        out_n = Vector((nrm_h.x, nrm_h.y, 0.0)).normalized() if math.hypot(nrm_h.x, nrm_h.y) > 0.2 else rad
                        p = ref.push_outside_body(hit + out_n * 0.0038, 0.0035)
                    else:
                        p = ref.push_outside_body(lc + rad * 0.034, 0.0035)
                    r_pts.append(p)
                _add_3d_piping_cord(gb, r_pts, radius=0.0020, closed=False, n_sides=4,
                                    mat="mat_cloth", uv2=(1.0, 0.0), uv_y=0.45, wtag=0)

            # Cute 3D Satin Bow at front vamp/strap center + snug outer ankle ribbon tie
            _add_plush_3d_bow(gb, ref.push_outside_body(Vector((cx_fore, y_mid + foot_len * 0.16, dome_h + 0.005)), 0.008),
                              Vector((0.0, 0.45, 0.89)), scale=0.38, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.020, with_rose=False, wtag=0)
            slice_top = [v for v in ref.verts if abs(v.z - 0.188) < 0.016 and (v.x * side > 0.005)]
            lc_top = Vector((
                0.5 * (min(v.x for v in slice_top) + max(v.x for v in slice_top)),
                0.5 * (min(v.y for v in slice_top) + max(v.y for v in slice_top)),
                0.188,
            )) if slice_top else ref.leg_center(0.188, side)
            b_dir = Vector((float(side) * 0.94, 0.34, 0.0)).normalized()
            hit_b, _, _, _ = ref.bvh.ray_cast(lc_top + b_dir * 0.068, -b_dir, 0.085)
            bp_bow = ref.push_outside_body((hit_b if hit_b is not None else (lc_top + b_dir * 0.035)) + b_dir * 0.0038, 0.0038)
            _add_plush_3d_bow(gb, bp_bow, b_dir, scale=0.36, style=opt,
                              mat="mat_cloth", uv2=(1.0, 0.0), tail_len=0.016, with_rose=(opt != "A"), wtag=0)
            gb.stamp_and_clamp_side_from(_vs_03a, side, 0.0036)

        return gb, z_waist, z_skirt_bot, z_cape_top, z_cape_bot, slot, max_tris

    raise ValueError(f"Unknown Court Rose prototype short_id: {short_id}")


def _verify_royal_idle_arm_clearance(cage_abs: str, inner_glb_abs: str, opt: str) -> int:
    """
    Rotate LeftUpperArm & RightUpperArm down 24° toward Royal Idle in Blender and assert
    0 arm-through-flounce penetrations on inner_03a.glb!
    """
    bpy.ops.wm.open_mainfile(filepath=cage_abs)
    body_obj = bpy.data.objects["Princess_Body"]
    base_arm = bpy.data.objects["PrincessArmature"]

    # Import prototype inner_03a.glb
    bpy.ops.import_scene.gltf(filepath=inner_glb_abs)
    imp_arms = [o for o in bpy.data.objects if o.type == "ARMATURE" and o != base_arm]
    assert imp_arms, f"No armature imported from {inner_glb_abs}"
    g_arm = imp_arms[0]
    g_mesh = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == g_arm)

    # Verify imported garment has neutral 0.0 morph weights by default
    if g_mesh.data.shape_keys is not None:
        for kb in g_mesh.data.shape_keys.key_blocks:
            if kb.name != "Basis":
                assert abs(kb.value) < 1e-4, f"{opt}: non-zero default glTF shape key {kb.name}={kb.value}"

    # Bind imported garment mesh directly to base_arm (exact Godot runtime single-skeleton parity!)
    g_mesh.parent = base_arm
    g_mesh.matrix_world = Matrix.Identity(4)
    for mod in list(g_mesh.modifiers):
        if mod.type == "ARMATURE":
            mod.object = base_arm
    bpy.data.objects.remove(g_arm, do_unlink=True)

    # Rotate LeftUpperArm (-X) & RightUpperArm (+X) strictly DOWNWARD (-Z) by 24° toward Royal Idle
    # Right-handed Matrix.Rotation(a, 3, 'Y'): z' = -x*sin(a) + z*cos(a) -> for x<0, a=-24° drops z downward!
    rot_rad = math.radians(24.0)
    for bn, sgn in (("LeftUpperArm", -1.0), ("RightUpperArm", 1.0)):
        pb = base_arm.pose.bones.get(bn)
        if pb:
            rest_m = pb.bone.matrix_local.to_3x3()
            world_rot = Matrix.Rotation(sgn * rot_rad, 3, "Y")
            local_rot = rest_m.inverted() @ world_rot @ rest_m
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = local_rot.to_quaternion()

    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()

    eval_body = body_obj.evaluated_get(depsgraph)
    b_me = eval_body.to_mesh()
    mw_b = body_obj.matrix_world
    b_verts = [mw_b @ v.co for v in b_me.vertices]
    b_tris = []
    for p in b_me.polygons:
        pv = p.vertices
        for k in range(1, len(pv) - 1):
            b_tris.append((pv[0], pv[k], pv[k + 1]))
    arm_bvh = BVHTree.FromPolygons(b_verts, b_tris)

    eval_g = g_mesh.evaluated_get(depsgraph)
    g_me = eval_g.to_mesh()
    mw_g = g_mesh.matrix_world

    pen_count = 0
    worst = []
    for v in g_me.vertices:
        co = mw_g @ v.co
        if abs(co.x) < 0.10 or co.z < 0.92 or co.z > 1.35:
            continue
        loc, nrm, _, _ = arm_bvh.find_nearest(co)
        if loc is not None:
            sd = (co - loc).dot(nrm)
            if sd < -0.0015:
                pen_count += 1
                if len(worst) < 5:
                    worst.append((round(co.x, 3), round(co.y, 3), round(co.z, 3), round(sd * 1000.0, 2)))

    eval_body.to_mesh_clear()
    eval_g.to_mesh_clear()
    print(f"[RoyalIdleCheck] Option {opt} inner_03a.glb (24° arm drop): arm_penetrations={pen_count} worst={worst}")
    return pen_count


def run_court_rose_prototypes(cage_abs: str, out_root: str):
    """
    Execute the Court Rose Couture Prototype Overhaul (--prototype-court-rose):
      - Generates 5x 2048x2048 linear packed couture atlases in prototypes/textures/
      - Builds 3 distinct 7-piece couture sets (option_a/, option_b/, option_c/ — 21 GLBs)
      - Validates all 21 GLBs via fresh glTF re-import + Neutral/Extreme BVH + Royal Idle 24° arm test
      - NEVER modifies base_princess.glb, base_princess_cage.blend, existing 57 GLBs, or manifest JSON
    """
    base_glb = os.path.join(os.path.dirname(cage_abs), "base_princess.glb")
    sha_before = hashlib.sha256(open(base_glb, "rb").read()).hexdigest().upper()
    assert sha_before == FROZEN_BASE_PRINCESS_SHA256, f"Frozen base_princess.glb SHA mismatch: {sha_before}"

    proto_root = os.path.join(out_root, "prototypes")
    tex_dir = os.path.join(proto_root, "textures")

    # 1. Generate 5x 2048x2048 linear packed couture atlases
    atlas_paths = generate_couture_atlases(tex_dir)
    for k, p in atlas_paths.items():
        assert os.path.isfile(p) and os.path.getsize(p) > 10000, f"Atlas missing or empty: {p}"
        print(f"[CoutureAtlas] OK {k:14s} -> {p} ({os.path.getsize(p) // 1024} KB)")

    # 2. Load read-only PrincessRef once
    ref = PrincessRef(cage_abs)
    expected_bones = list(ref.bone_names)

    short_items = [
        ("inner_03a", True, True, False),
        ("mid_01a", False, False, False),
        ("outer_06a", False, False, False),
        ("bottom_01a", False, False, False),
        ("leg_01b", False, False, False),
        ("glove_01b", False, False, False),
        ("shoe_03a", False, False, False),
    ]

    exported = []
    for opt in ("A", "B", "C"):
        opt_dir = os.path.join(proto_root, f"option_{opt.lower()}")
        os.makedirs(opt_dir, exist_ok=True)
        for short_id, tuck_torso, tuck_sleeves, tuck_cuff in short_items:
            arm_copy = clone_armature(ref.arm_obj)
            gb, z_w, z_sb, z_ct, z_cb, slot, max_tris = _build_court_rose_item(short_id, opt, ref)
            mesh_obj, wtags = gb.finalize_object(max_tris)

            # Option B: subtle Catmull-Clark smooth pass on non-deforming sculptural softness via Laplacian smooth
            if opt == "B" and short_id in ("inner_03a", "bottom_01a", "outer_06a"):
                smod = mesh_obj.modifiers.new(name="Smooth", type="SMOOTH")
                smod.factor = 0.28
                smod.iterations = 2
                bpy.context.view_layer.objects.active = mesh_obj
                bpy.ops.object.modifier_apply(modifier="Smooth")

            # Enforce strict body BVH clearance (standard SLOT_OFFSETS["SHOES"]=9.6mm on watertight dome!)
            clear_m = 0.0095 if short_id == "mid_01a" else (0.0145 if short_id == "outer_06a" else SLOT_OFFSETS[slot])
            enforce_body_bvh_clearance(ref, mesh_obj, clear_m)

            _assign_couture_barycentric_skinning(mesh_obj, arm_copy, ref, wtags, z_w, z_sb, z_ct, z_cb)
            transfer_morphs_and_tucks(
                mesh_obj, ref,
                min_clear=clear_m,
                add_tuck_torso=tuck_torso,
                add_tuck_sleeves=tuck_sleeves,
                add_tuck_lower_cuff=tuck_cuff,
            )
            cad.bake_outline_vertex_colors(mesh_obj, tip_thin_uv_y=0.92, zero_boundary_alpha=False)
            mesh_obj.data.validate(verbose=False)

            glb_abs = os.path.join(opt_dir, f"{short_id}.glb")
            export_garment_glb(mesh_obj, arm_copy, glb_abs)

            bpy.data.objects.remove(mesh_obj, do_unlink=True)
            bpy.data.objects.remove(arm_copy, do_unlink=True)
            exported.append((opt, short_id, slot, max_tris, tuck_torso, tuck_sleeves, tuck_cuff, glb_abs))
            print(f"[CoutureProto] Exported option_{opt.lower()}/{short_id}.glb")

    # 3. Validate all 21 exported GLBs via fresh glTF re-import + Neutral/Extreme/TallSlender BVH
    print("[CoutureProto] Validating all 21 prototype GLBs via fresh glTF re-import + BVH audit...")
    body_bvh = ref.bvh
    extreme_bvh = ref.extreme_bvh
    tall_slender_bvh = ref.tall_slender_bvh
    totals = {"A": 0, "B": 0, "C": 0}
    for opt, short_id, slot, max_tris, tuck_torso, tuck_sleeves, tuck_cuff, glb_abs in exported:
        expected_tucks = []
        if tuck_torso:
            expected_tucks.extend(["Tuck_Torso_Waist", "Tuck_Waistband"])
        if tuck_sleeves:
            expected_tucks.append("Tuck_Sleeves")
        if tuck_cuff:
            expected_tucks.append("Tuck_Lower_Cuff")
        stats = verify_exported_glb(
            glb_abs, expected_bones, max_tris + 120, expected_tucks,
            body_bvh=body_bvh, extreme_bvh=extreme_bvh, tall_slender_bvh=tall_slender_bvh,
        )
        totals[opt] += stats["tris"]
        print(
            f"[CoutureProto] PASS option_{opt.lower()}/{short_id:10s} tris={stats['tris']:4d} "
            f"bones={stats['bone_count']} morphs={len(stats['shape_keys'])} pen=(0/0)"
        )

    # 4. Royal Idle 24° Arm-Drop Clearance Test on inner_03a.glb for all 3 options
    for opt in ("A", "B", "C"):
        inner_glb = os.path.join(proto_root, f"option_{opt.lower()}", "inner_03a.glb")
        pen = _verify_royal_idle_arm_clearance(cage_abs, inner_glb, opt)
        assert pen == 0, f"Option {opt} inner_03a.glb FAILED Royal Idle 24° arm-clearance test: {pen} penetrations!"

    # 5. Verify base_princess.glb SHA-256 unchanged
    sha_after = hashlib.sha256(open(base_glb, "rb").read()).hexdigest().upper()
    assert sha_after == FROZEN_BASE_PRINCESS_SHA256, f"base_princess.glb mutated! {sha_after}"

    print(
        f"[CoutureProto] ALL 21/21 COURT ROSE PROTOTYPES + 5x 2048x2048 ATLASES PASS! "
        f"Totals: Option A={totals['A']} tris, Option B={totals['B']} tris, Option C={totals['C']} tris"
    )


def main():
    global DEFAULT_ROLLED_LIP_MM
    args = parse_args()
    DEFAULT_ROLLED_LIP_MM = max(0.0, float(args.rolled_lip_mm))
    cage_abs = os.path.abspath(args.cage_blend)
    out_root = os.path.abspath(args.out_root)
    manifest_abs = os.path.abspath(args.manifest)

    if args.prototype_court_rose:
        run_court_rose_prototypes(cage_abs, out_root)
        return

    # Verify base_princess.glb SHA-256 before starting
    base_glb = os.path.join(os.path.dirname(cage_abs), "base_princess.glb")
    sha_before = hashlib.sha256(open(base_glb, "rb").read()).hexdigest().upper()
    assert sha_before == FROZEN_BASE_PRINCESS_SHA256, f"Frozen base_princess.glb SHA mismatch: {sha_before}"

    # Promote the 5 permanent canonical 2048x2048 linear packed couture atlases to assets/characters/garments/textures/
    tex_dir = os.path.join(out_root, "textures")
    only_set = set(s.strip() for s in args.only.split(",") if s.strip()) if args.only else None
    expected_atlases = (
        "tex_couture_filigree_lace_rgba.png",
        "tex_couture_ilm_ao_rgba.png",
        "tex_couture_brocade_normal.png",
        "tex_couture_drape_normal.png",
        "tex_couture_drape_ao.png",
    )
    if only_set is not None and all(
        os.path.isfile(os.path.join(tex_dir, fn)) and os.path.getsize(os.path.join(tex_dir, fn)) > 10000
        for fn in expected_atlases
    ):
        print(f"[CoutureAtlas] Reusing existing 5 canonical couture atlases in {tex_dir}")
    else:
        atlas_paths = generate_couture_atlases(tex_dir, canonical=True)
        for k, p in atlas_paths.items():
            assert os.path.isfile(p) and os.path.getsize(p) > 10000, f"Canonical atlas missing or empty: {p}"
            print(f"[CoutureAtlas] CANONICAL {k:14s} -> {p} ({os.path.getsize(p) // 1024} KB)")

    items_to_build = [entry for entry in CATALOG if (only_set is None or entry[0] in only_set)]
    print(f"[GarmentKit] Building {len(items_to_build)}/{len(CATALOG)} Option B+C Hybrid skinned garments from {cage_abs}")

    # Load read-only PrincessRef once
    ref = PrincessRef(cage_abs)
    expected_bones = list(ref.bone_names)

    manifest_entries = []
    for entry in items_to_build:
        (
            item_id, display_name, slot, sort_order, hidden_zones,
            tuck_torso, tuck_sleeves, tuck_cuff, use_matcap, is_sheer,
            pattern_id, wind_flutter, float_grav, palette,
        ) = entry

        assert 0 <= hidden_zones < 127, f"{item_id}: invalid hidden_body_zones={hidden_zones} (must be 0..126)"
        arm_copy = clone_armature(ref.arm_obj)
        max_tris = tri_budget(item_id, slot)

        gb, z_w, z_sb, z_ct, z_cb = build_item_geometry(item_id, slot, ref)
        mesh_obj, wtags = gb.finalize_object(max_tris, decimate=slot != "SHOES")
        tailored = tailoring.claim(mesh_obj, gb)
        all_tailored = tailored is not None and tailored["all"]

        # Post-decimation Patch-Coherent foldClearance + Welded Body BVH Outward Pushout Pass (guarantees 0 neutral clipping!)
        # Note: On shoe_03a_court_ribbon_heels, keep delicate ankle satin ribbons snug (+3.4 mm over stocking) instead of 9.6 mm thick boot offset!
        clear_m = (
            0.0095 if item_id == "mid_01a_royal_brocade_corset"
            else (0.0145 if item_id == "outer_06a_gossamer_fairy_shawl"
                  else (0.0034 if item_id == "shoe_03a_court_ribbon_heels" else SLOT_OFFSETS[slot]))
        )
        if item_id in tailored_bottoms.WAISTS:
            clear_m = tailored_bottoms.BELOW_A_WAISTBAND.get(item_id, 0.0022)
        if slot != "SHOES" and not all_tailored:  # these keep their distance to the skin by construction
            enforce_body_bvh_clearance(ref, mesh_obj, clear_m, wtags=wtags, slayers=gb.last_slayers, sides=gb.last_sides)

        active_chains = list(ACTIVE_CLOTH_CHAINS.get(item_id, []))
        uses_skirt = any(c.startswith("Skirt_") for c in active_chains)
        uses_cape = any(c.startswith("Cape_") for c in active_chains)

        _assign_couture_barycentric_skinning(mesh_obj, arm_copy, ref, wtags, z_w, z_sb, z_ct, z_cb, sides=gb.last_sides)
        if slot == "SHOES":
            shoe_lasts.rig_shoe(mesh_obj, ref, BODY_HEIGHT_MORPHS)
        elif not all_tailored:
            transfer_morphs_and_tucks(
                mesh_obj, ref,
                min_clear=clear_m,
                add_tuck_torso=tuck_torso,
                add_tuck_sleeves=tuck_sleeves,
                add_tuck_lower_cuff=tuck_cuff,
                slayers=gb.last_slayers,
                wtags=wtags,
                sides=gb.last_sides,
            )
        for k in range(8 if item_id in tailored_bottoms.WAISTS else 1):  # these keep more triangles, a single pass leaves a few points
            enforce_intra_garment_sublayer_clearance(mesh_obj, gb.last_slayers, ref, margin=0.0045, front=0.57 if k == 0 else 0.44)
        verify_intra_garment_sublayers(mesh_obj, gb.last_slayers, ref, item_id)
        if tailored is not None:
            stacks = [
                ("extreme", {m: 1.0 for m in EXTREME_STACK_MORPHS}), ("tall_slender", {m: 1.0 for m in TALL_SLENDER_MORPHS}),
                ("athletic_curvy", dict(ATHLETIC_CURVY_MORPHS)), ("fat_bust", {m: 1.0 for m in FAT_BUST_MORPHS}),
            ]
            tucks = (["Tuck_Torso_Waist", "Tuck_Waistband"] if tuck_torso else []) \
                + (["Tuck_Sleeves"] if tuck_sleeves or slot == "GLOVES" else []) + (["Tuck_Lower_Cuff"] if tuck_cuff or slot == "LEGWEAR" else [])
            tailoring.rig(mesh_obj, ref, tailored, slot, BODY_HEIGHT_MORPHS, stacks, tucks)
        layer_tier, skirt_shell_radii, rear_bustle_pad = compute_shell_profile_metadata(
            mesh_obj, slot, z_w, z_sb, active_chains, ref,
        )
        cad.bake_outline_vertex_colors(mesh_obj, tip_thin_uv_y=0.92, zero_boundary_alpha=False)
        if slot == "SHOES":
            shoe_lasts.quiet_rims(mesh_obj)
        # Thin inverted-hull outline alpha inside the narrow 8mm inner-thigh groin saddle on bifurcated shorts/trousers!
        if slot == "BOTTOM" and (not uses_skirt or item_id == "bottom_08a_swashbuckler_sash_trousers") and mesh_obj.data.color_attributes:
            ca = mesh_obj.data.color_attributes.active_color
            if ca is not None:
                mverts = mesh_obj.data.vertices
                for li, lp in enumerate(mesh_obj.data.loops):
                    vco = mverts[lp.vertex_index].co
                    if abs(vco.x) < 0.030 and 0.700 <= vco.z <= 0.822:
                        tx = abs(vco.x) / 0.030
                        tz = min(1.0, min(vco.z - 0.700, 0.822 - vco.z) / 0.025)
                        damp = 1.0 - 0.85 * (1.0 - tx * tx) * tz
                        c_rgba = ca.data[li].color
                        ca.data[li].color = (c_rgba[0], c_rgba[1], c_rgba[2], c_rgba[3] * damp)
        mesh_obj.data.validate(verbose=False)

        subdir = SLOT_DIRS[slot]
        glb_rel = f"res://assets/characters/garments/{subdir}/{item_id}.glb"
        glb_abs = os.path.join(out_root, subdir, f"{item_id}.glb")
        export_garment_glb(mesh_obj, arm_copy, glb_abs)

        bpy.data.objects.remove(mesh_obj, do_unlink=True)
        bpy.data.objects.remove(arm_copy, do_unlink=True)

        manifest_entries.append({
            "id": item_id,
            "display_name": display_name,
            "slot": slot,
            "fabric_class": FABRIC_CLASS_MAP[item_id],
            "layer_tier": layer_tier,
            "skirt_shell_radii": skirt_shell_radii,
            "rear_bustle_pad": rear_bustle_pad,
            "sort_order": sort_order,
            "glb_path": glb_rel,
            "scene_path": glb_rel,
            "glb_abs": glb_abs,
            "hidden_body_zones": hidden_zones,
            "tuck_torso_waist": tuck_torso,
            "tuck_sleeves": tuck_sleeves,
            "tuck_lower_cuff": tuck_cuff,
            "use_matcap": use_matcap,
            "is_sheer": is_sheer,
            "pattern_id": pattern_id,
            "wind_flutter_strength": wind_flutter,
            "float_gravity_scale": float_grav,
            "default_palette": palette,
            "active_cloth_chains": active_chains,
            "uses_skirt_cage": uses_skirt,
            "uses_cape_cage": uses_cape,
        })
        print(f"[GarmentKit] Exported {item_id:38s} ({slot:10s}, fc={FABRIC_CLASS_MAP[item_id]}) -> {subdir}/{item_id}.glb")

    # Fresh re-import validation + Neutral & Stacked-Extreme BVH penetration audit of every exported GLB
    print(f"[GarmentKit] Validating {len(manifest_entries)} exported GLBs via fresh glTF re-import + BVH audit...")
    body_bvh = ref.bvh
    extreme_bvh = ref.extreme_bvh
    tall_slender_bvh = ref.tall_slender_bvh
    athletic_curvy_bvh = ref.athletic_curvy_bvh
    shoe_bodies = shoe_lasts.test_bodies(ref)
    tailored_bodies = tailoring.test_bodies(ref)
    final_items = []
    for rec in manifest_entries:
        expected_tucks = []
        if rec["tuck_torso_waist"]:
            expected_tucks.append("Tuck_Torso_Waist")
            expected_tucks.append("Tuck_Waistband")
        if rec["tuck_sleeves"]:
            expected_tucks.append("Tuck_Sleeves")
        if rec["tuck_lower_cuff"]:
            expected_tucks.append("Tuck_Lower_Cuff")

        stats = verify_exported_glb(
            rec["glb_abs"], expected_bones, tri_budget(rec["id"], rec["slot"]), expected_tucks,
            **(shoe_bodies if rec["slot"] == "SHOES" else tailored_bodies if tailored_pattern(rec["id"]) or rec["id"] in tailored_bottoms.WAISTS else dict(
                body_bvh=body_bvh, extreme_bvh=extreme_bvh, tall_slender_bvh=tall_slender_bvh,
                athletic_curvy_bvh=athletic_curvy_bvh)),
        )
        out_rec = {k: v for k, v in rec.items() if k != "glb_abs"}
        out_rec.update(stats)
        final_items.append(out_rec)
        print(
            f"[GarmentKit] PASS {rec['id']:38s} tris={stats['tris']:4d}/{tri_budget(rec['id'], rec['slot'])} "
            f"bones={stats['bone_count']} morphs={len(stats['shape_keys'])} pen=(0/0) fc={rec['fabric_class']} chains={len(rec['active_cloth_chains'])}"
        )

    # 24 deg Royal Idle arm-drop clearance check across ALL 9 INNER_TOP + 8 MID_TOP + 8 OUTER_COAT items!
    upper_recs = [r for r in manifest_entries if r["slot"] in ("INNER_TOP", "MID_TOP", "OUTER_COAT")]
    print(f"[GarmentKit] Running 24° Royal Idle Arm-Drop Clearance Check on {len(upper_recs)} upper-body items...")
    royal_failures = []
    for rec in upper_recs:
        pen = _verify_royal_idle_arm_clearance(cage_abs, rec["glb_abs"], rec["id"])
        if pen != 0:
            royal_failures.append((rec["id"], pen))
    assert not royal_failures, f"24° Royal Idle arm-drop clearance FAILED on {len(royal_failures)} items: {royal_failures}"
    print(f"[GarmentKit] 24° Royal Idle Arm-Drop Clearance Check 100% PASS ({len(upper_recs)}/{len(upper_recs)} items = 0 pen)!")

    if len(final_items) == len(CATALOG):
        verify_inter_layer_overlaps(out_root, ref=ref)

    # Verify base_princess.glb SHA-256 unchanged
    sha_after = hashlib.sha256(open(base_glb, "rb").read()).hexdigest().upper()
    assert sha_after == FROZEN_BASE_PRINCESS_SHA256, f"base_princess.glb mutated! {sha_after}"

    os.makedirs(os.path.dirname(manifest_abs), exist_ok=True)
    merged_items = list(final_items)
    if only_set is None and os.path.isfile(manifest_abs):
        # The dresses and some skirts come from build_dresses.py: a full rebuild keeps their entries.
        with open(manifest_abs, "r", encoding="utf-8") as ef:
            merged_items += [it for it in json.load(ef).get("items", []) if "one_piece" in it]
    if only_set is not None and os.path.isfile(manifest_abs):
        try:
            with open(manifest_abs, "r", encoding="utf-8") as ef:
                existing_manifest = json.load(ef)
            by_id = {it["id"]: it for it in existing_manifest.get("items", []) if isinstance(it, dict) and "id" in it}
            for it in final_items:
                by_id[it["id"]] = it
            cat_order = [entry[0] for entry in CATALOG]
            merged_items = [by_id[cid] for cid in cat_order if cid in by_id]
            for cid, it in by_id.items():
                if cid not in cat_order:
                    merged_items.append(it)
        except Exception as exc:
            raise RuntimeError(f"Failed to merge existing manifest {manifest_abs} during --only build: {exc}") from exc
    manifest_data = {
        "schema_version": 1,
        "base_princess_sha256": sha_after,
        "total_items": len(merged_items),
        "items": merged_items,
    }
    with open(manifest_abs, "w", encoding="utf-8") as f:
        json.dump(manifest_data, f, indent=2)

    print(f"[GarmentKit] ALL {len(final_items)} BUILT GARMENTS PASS (manifest total={len(merged_items)})! Wrote {manifest_abs}")


if __name__ == "__main__":
    main()
