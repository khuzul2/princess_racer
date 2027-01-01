"""Build the princess's English countryside cottage castle and export to GLB.

Builds everything procedurally from scratch in Blender 5.3 with painterly base
colours + vertex-colour variation (zero image textures, zero baked directional
sun/shadow shading) and exports ``assets/castles/cottage/castle_cottage.glb``.

Usage:
    & 'C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe' ^
        --background --factory-startup --python-exit-code 1 ^
        --python .\\tools\\build_castle_cottage.py -- "$PWD"
"""

import math
import os
import random
import sys
import time

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


# ---------------------------------------------------------------------------
# Helpers: colours, deterministic noise, transforms
# ---------------------------------------------------------------------------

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


def smoothstep(e0: float, e1: float, x: float) -> float:
    if e1 == e0:
        return 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def fbm2(x: float, y: float, seed: float = 0.0) -> float:
    """Fast smooth deterministic 2D pseudo-noise in [-1, 1]."""
    v = 0.0
    amp = 0.52
    freq = 1.0
    for i in range(4):
        p = x * freq + seed * (1.7 + i * 2.3)
        q = y * freq - seed * (2.1 - i * 1.3)
        v += amp * (math.sin(p * 1.13 + math.cos(q * 0.87 + i)) * math.cos(q * 1.07 - math.sin(p * 0.79 - i)))
        freq *= 2.07
        amp *= 0.48
    return max(-1.0, min(1.0, v))


def fbm3(x: float, y: float, z: float, seed: float = 0.0) -> float:
    v = (
        math.sin(x * 1.7 + z * 0.9 + seed) * math.cos(y * 1.5 - x * 0.6 + seed * 1.3) * 0.55
        + math.sin(x * 3.3 - y * 2.9 + z * 2.1 + seed * 2.1) * 0.30
        + math.cos(y * 5.1 + z * 4.7 - x * 3.7) * 0.15
    )
    return max(-1.0, min(1.0, v))


# ---------------------------------------------------------------------------
# Terrain height function (shared by ground, walls, fences, trees, flowers)
# ---------------------------------------------------------------------------

COMPOUND_CX = 0.0
COMPOUND_CY = -0.5
WALL_RX = 14.5
WALL_RY = 13.0


def dirt_lane_center_x(y: float) -> float:
    """Winding country dirt lane across the left background hillside."""
    return -25.0 - 0.50 * (y - 6.0) + 5.2 * math.sin((y - 6.0) * 0.082)


def terrain_z(x: float, y: float) -> float:
    """Continuous gently rolling English countryside elevation in meters.
    Shaped so the distant rolling hills sit gracefully at ~35-40% from top of frame
    with ~35-40% open sky above and no ground edge ever visible from any camera.
    """
    ex = (x - COMPOUND_CX) / (WALL_RX + 1.8)
    ey = (y - COMPOUND_CY) / (WALL_RY + 1.8)
    r_ell = math.sqrt(ex * ex + ey * ey)

    if r_ell <= 1.0:
        return 0.0

    blend = smoothstep(1.0, 1.62, r_ell)
    dist = math.sqrt((x - COMPOUND_CX) ** 2 + (y - COMPOUND_CY) ** 2)

    # Gentle rolling meadow swells
    h = (
        0.55 * math.sin(x * 0.042 + 0.6) * math.cos(y * 0.038 - 0.3)
        + 0.35 * fbm2(x * 0.030, y * 0.030, 3.1)
    )

    # Left rolling sunlit hillside (concept left midground, gently curving up!)
    if x < -11.0 and y > -16.0:
        lx = smoothstep(-14.0, -72.0, x)
        ly = smoothstep(-16.0, 22.0, y) * (1.0 - 0.45 * smoothstep(68.0, 155.0, y))
        h += (6.8 * lx * ly) * (0.86 + 0.22 * math.sin(y * 0.048 + 0.5))

    # Right sweeping emerald pasture hill (concept right midground!)
    if x > 11.0 and y > -16.0:
        rx = smoothstep(14.0, 76.0, x)
        ry = smoothstep(-16.0, 24.0, y) * (1.0 - 0.42 * smoothstep(72.0, 160.0, y))
        h += (7.6 * rx * ry) * (0.86 + 0.20 * math.cos(y * 0.044 - 0.4))

    # Soft low Cotswold horizon ridges across the back (opens ~32-38% sky above!)
    back_far = smoothstep(58.0, 168.0, y)
    flank_lift = 0.55 + 0.65 * smoothstep(20.0, 98.0, abs(x))
    ridge1 = (2.2 + 2.0 * math.sin(x * 0.028 + 1.0) + 1.2 * math.cos(x * 0.056 - 0.7)) * back_far * flank_lift
    back_very_far = smoothstep(128.0, 248.0, y)
    ridge2 = (3.2 + 2.4 * math.cos(x * 0.020 - 0.6) + 1.4 * math.sin(x * 0.044 + 1.9)) * back_very_far * flank_lift

    # Subtle continuous outer horizon rim far beyond all cameras (zero terrain edge ever seen!)
    far_rim = smoothstep(182.0, 278.0, dist) * (2.0 + 1.2 * math.sin(math.atan2(y, x) * 3.0 + 0.7))

    # Gentle foreground downward roll below the entry lane
    fg_dip = smoothstep(-18.0, -58.0, y) * (-1.35) * (1.0 - smoothstep(48.0, 115.0, abs(x)))

    return blend * (h + ridge1 + ridge2 + far_rim + fg_dip)


# ---------------------------------------------------------------------------
# Material library (Principled BSDF: baseColorFactor * Vertex Color)
# ---------------------------------------------------------------------------

MAT_SPECS = {
    # Required special materials for evening/night glow
    "mat_window_glass":  {"base": hex_lin("#587390"), "roughness": 0.16, "metallic": 0.08},
    "mat_lantern_glass": {"base": hex_lin("#FCE29F"), "roughness": 0.20, "metallic": 0.00},
    # Mirror glass
    "mat_mirror_glass":  {"base": hex_lin("#D8EAF5"), "roughness": 0.08, "metallic": 0.62},
    # Warm Cotswold storybook architectural & natural materials
    "mat_thatch":        {"base": hex_lin("#DFBA63"), "roughness": 0.93, "metallic": 0.00},
    "mat_plaster":       {"base": hex_lin("#F5EAD4"), "roughness": 0.87, "metallic": 0.00},
    "mat_timber":        {"base": hex_lin("#996F49"), "roughness": 0.83, "metallic": 0.00},
    "mat_stone":         {"base": hex_lin("#DDD0B6"), "roughness": 0.89, "metallic": 0.00},
    "mat_cobble":        {"base": hex_lin("#DFCCA9"), "roughness": 0.87, "metallic": 0.00},
    "mat_slate":         {"base": hex_lin("#556E87"), "roughness": 0.62, "metallic": 0.04},
    "mat_shingles":      {"base": hex_lin("#B5754C"), "roughness": 0.83, "metallic": 0.00},
    "mat_iron":          {"base": hex_lin("#3E434A"), "roughness": 0.44, "metallic": 0.55},
    "mat_terracotta":    {"base": hex_lin("#CF7D56"), "roughness": 0.74, "metallic": 0.00},
    "mat_rope":          {"base": hex_lin("#CBA973"), "roughness": 0.90, "metallic": 0.00},
    "mat_earth":         {"base": hex_lin("#CBA672"), "roughness": 0.94, "metallic": 0.00},
    "mat_parchment":     {"base": hex_lin("#F4E4BE"), "roughness": 0.86, "metallic": 0.00},
    "mat_bark":          {"base": hex_lin("#7E6146"), "roughness": 0.91, "metallic": 0.00},
    # Full-palette vertex-coloured organic materials
    "mat_meadow":        {"base": (1.0, 1.0, 1.0, 1.0), "roughness": 0.93, "metallic": 0.00},
    "mat_foliage":       {"base": (1.0, 1.0, 1.0, 1.0), "roughness": 0.85, "metallic": 0.00},
    "mat_flowers":       {"base": (1.0, 1.0, 1.0, 1.0), "roughness": 0.76, "metallic": 0.00},
}


def build_materials():
    mats = {}
    for name, spec in MAT_SPECS.items():
        mat = bpy.data.materials.new(name=name)
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        bsdf.inputs["Roughness"].default_value = spec["roughness"]
        bsdf.inputs["Metallic"].default_value = spec["metallic"]
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.24 if spec["roughness"] > 0.6 else 0.55

        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"

        base = spec["base"]
        if base == (1.0, 1.0, 1.0, 1.0):
            bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
            nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[6].default_value = base
            nt.links.new(vc.outputs["Color"], mix.inputs[7])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        mats[name] = mat
    return mats


# ---------------------------------------------------------------------------
# SceneBuilder: joins static geometry per (parent_name, mat_name)
# ---------------------------------------------------------------------------

class SceneBuilder:
    def __init__(self, mats):
        self.mats = mats
        self.parents = {}
        self.buckets = {}

    def ensure_parent(self, name: str, location=(0.0, 0.0, 0.0)):
        if name not in self.parents:
            emp = bpy.data.objects.new(name, None)
            emp.location = Vector(location)
            bpy.context.scene.collection.objects.link(emp)
            self.parents[name] = emp
        return self.parents[name]

    def bucket(self, parent_name: str, mat_name: str):
        self.ensure_parent(parent_name)
        key = (parent_name, mat_name)
        if key not in self.buckets:
            bm = bmesh.new()
            col_layer = bm.loops.layers.float_color.new("Color")
            self.buckets[key] = (bm, col_layer)
        return self.buckets[key]

    def add_beveled_box(
        self,
        parent: str,
        mat: str,
        size,
        xform: Matrix,
        bevel: float = 0.03,
        bevel_segs: int = 1,
        color=(0.85, 0.85, 0.85, 1.0),
        color_fn=None,
        jitter: float = 0.0,
        seed: int = 0,
        smooth: bool = True,
    ):
        bm, col_layer = self.bucket(parent, mat)
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        sx, sy, sz = size
        for v in tmp.verts:
            v.co.x *= sx
            v.co.y *= sy
            v.co.z *= sz
        if bevel > 0.0:
            max_b = min(sx, sy, sz) * 0.42
            b = min(bevel, max_b)
            if b > 1e-4:
                bmesh.ops.bevel(
                    tmp,
                    geom=tmp.edges[:],
                    offset=b,
                    segments=bevel_segs,
                    profile=0.5,
                    affect="EDGES",
                    clamp_overlap=True,
                )
        if jitter > 0.0:
            for v in tmp.verts:
                v.co.x += fbm3(v.co.x * 3.1, v.co.y * 3.1, v.co.z * 3.1, seed) * jitter
                v.co.y += fbm3(v.co.y * 3.1, v.co.z * 3.1, v.co.x * 3.1, seed + 7.1) * jitter
                v.co.z += fbm3(v.co.z * 3.1, v.co.x * 3.1, v.co.y * 3.1, seed + 13.7) * jitter
        bmesh.ops.transform(tmp, matrix=xform, verts=tmp.verts[:])
        self._merge_tmp(bm, col_layer, tmp, color, color_fn, smooth)

    def add_cylinder(
        self,
        parent: str,
        mat: str,
        radius_bottom: float,
        radius_top: float,
        depth: float,
        segs: int,
        xform: Matrix,
        color=(0.85, 0.85, 0.85, 1.0),
        color_fn=None,
        cap_ends: bool = True,
        bevel_caps: float = 0.0,
        jitter: float = 0.0,
        seed: int = 0,
        smooth: bool = True,
    ):
        bm, col_layer = self.bucket(parent, mat)
        tmp = bmesh.new()
        bmesh.ops.create_cone(
            tmp,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segs,
            radius1=radius_bottom,
            radius2=radius_top,
            depth=depth,
        )
        if bevel_caps > 0.0 and cap_ends:
            cap_edges = [e for e in tmp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4]
            if cap_edges:
                bmesh.ops.bevel(
                    tmp,
                    geom=cap_edges,
                    offset=min(bevel_caps, depth * 0.25, max(radius_bottom, radius_top) * 0.3),
                    segments=1,
                    profile=0.5,
                    affect="EDGES",
                    clamp_overlap=True,
                )
        if jitter > 0.0:
            for v in tmp.verts:
                v.co.x += fbm3(v.co.x * 2.5, v.co.y * 2.5, v.co.z * 2.5, seed) * jitter
                v.co.y += fbm3(v.co.y * 2.5, v.co.z * 2.5, v.co.x * 2.5, seed + 5.3) * jitter
                v.co.z += fbm3(v.co.z * 2.5, v.co.x * 2.5, v.co.y * 2.5, seed + 11.7) * jitter
        bmesh.ops.transform(tmp, matrix=xform, verts=tmp.verts[:])
        self._merge_tmp(bm, col_layer, tmp, color, color_fn, smooth)

    def add_organic_blob(
        self,
        parent: str,
        mat: str,
        radii,
        xform: Matrix,
        subdivisions: int = 2,
        noise_amp: float = 0.16,
        noise_freq: float = 1.9,
        seed: float = 0.0,
        color=(0.85, 0.85, 0.85, 1.0),
        color_fn=None,
        flatten_bottom: float = 0.0,
        smooth: bool = True,
    ):
        bm, col_layer = self.bucket(parent, mat)
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdivisions, radius=1.0)
        rx, ry, rz = radii
        for v in tmp.verts:
            d = v.co.normalized()
            n = fbm3(d.x * noise_freq, d.y * noise_freq, d.z * noise_freq, seed)
            s = 1.0 + n * noise_amp
            v.co = Vector((d.x * rx * s, d.y * ry * s, d.z * rz * s))
            if flatten_bottom > 0.0 and v.co.z < -rz * (1.0 - flatten_bottom):
                v.co.z = -rz * (1.0 - flatten_bottom) + (v.co.z + rz * (1.0 - flatten_bottom)) * 0.25
        bmesh.ops.transform(tmp, matrix=xform, verts=tmp.verts[:])
        self._merge_tmp(bm, col_layer, tmp, color, color_fn, smooth)

    def add_tube_along_points(
        self,
        parent: str,
        mat: str,
        points,
        radii,
        segs: int = 8,
        color=(0.85, 0.85, 0.85, 1.0),
        color_fn=None,
        cap_ends: bool = True,
        smooth: bool = True,
    ):
        """Parallel-transport framed tube along polyline (never flips or pinches!)."""
        if len(points) < 2:
            return
        bm, col_layer = self.bucket(parent, mat)
        tmp = bmesh.new()
        rings = []
        pts = [Vector(pt) for pt in points]
        tangents = []
        for i, p in enumerate(pts):
            if i == 0:
                t = (pts[1] - p).normalized()
            elif i == len(pts) - 1:
                t = (p - pts[-2]).normalized()
            else:
                t = (pts[i + 1] - pts[i - 1]).normalized()
            if t.length < 1e-6:
                t = Vector((0.0, 0.0, 1.0))
            tangents.append(t)

        # Initial frame
        t0 = tangents[0]
        ref = Vector((0.0, 0.0, 1.0)) if abs(t0.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        u = t0.cross(ref).normalized()
        v = t0.cross(u).normalized()

        for i, p in enumerate(pts):
            ti = tangents[i]
            if i > 0:
                # Parallel-transport u to stay orthogonal to ti (zero sudden flip!)
                u = u - ti * u.dot(ti)
                if u.length < 1e-5:
                    ref = Vector((0.0, 0.0, 1.0)) if abs(ti.z) < 0.92 else Vector((1.0, 0.0, 0.0))
                    u = ti.cross(ref).normalized()
                else:
                    u.normalize()
                v = ti.cross(u).normalized()
            r = radii[i] if isinstance(radii, (list, tuple)) else radii
            ring = []
            for k in range(segs):
                ang = (2.0 * math.pi * k) / segs
                co = p + (u * math.cos(ang) + v * math.sin(ang)) * r
                ring.append(tmp.verts.new(co))
            rings.append(ring)

        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(segs):
                kn = (k + 1) % segs
                try:
                    tmp.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                except ValueError:
                    pass
        if cap_ends:
            try:
                tmp.faces.new(list(reversed(rings[0])))
            except ValueError:
                pass
            try:
                tmp.faces.new(rings[-1])
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        self._merge_tmp(bm, col_layer, tmp, color, color_fn, smooth)

    def _merge_tmp(self, bm, col_layer, tmp, color, color_fn, smooth):
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        vmap = {}
        for v in tmp.verts:
            vmap[v] = bm.verts.new(v.co)
        for f in tmp.faces:
            try:
                nf = bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.smooth = smooth
            for loop in nf.loops:
                loop[col_layer] = color_fn(loop.vert.co) if color_fn is not None else color
        tmp.free()

    def finalize_meshes(self):
        created = []
        total_tris = 0
        for (parent_name, mat_name), (bm, _col_layer) in sorted(self.buckets.items()):
            if len(bm.faces) == 0:
                bm.free()
                continue
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            mesh_name = f"{parent_name}_{mat_name}"
            mesh = bpy.data.meshes.new(mesh_name)
            bm.to_mesh(mesh)
            bm.free()
            mesh.materials.append(self.mats[mat_name])
            if "Color" in mesh.color_attributes:
                mesh.color_attributes.active_color = mesh.color_attributes["Color"]
                mesh.color_attributes.render_color_index = mesh.color_attributes.find("Color")
            mesh.update()
            obj = bpy.data.objects.new(mesh_name, mesh)
            obj.parent = self.parents[parent_name]
            bpy.context.scene.collection.objects.link(obj)
            tris = len(mesh.polygons)
            total_tris += tris
            created.append((mesh_name, tris))
        return created, total_tris


# ---------------------------------------------------------------------------
# Painterly color helpers (omnidirectional ONLY — zero sun direction baked!)
# ---------------------------------------------------------------------------

def stone_block_color(rng: random.Random, z_base: float = 0.5):
    palette = [
        (0.95, 0.87, 0.72, 1.0),  # warm Cotswold honey limestone
        (0.88, 0.76, 0.58, 1.0),  # golden sandstone
        (0.76, 0.73, 0.67, 1.0),  # warm weathered grey
        (0.98, 0.92, 0.80, 1.0),  # pale cream limestone
        (0.82, 0.69, 0.52, 1.0),  # deep ochre stone
        (0.70, 0.67, 0.62, 1.0),  # slate-taupe stone
    ]
    c = palette[rng.randrange(len(palette))]
    if z_base < 0.34:
        moss = (1.0 - z_base / 0.34) * rng.uniform(0.14, 0.32)
        c = lerp_col(c, (0.56, 0.66, 0.42, 1.0), moss)
    return mul_col(c, rng.uniform(0.86, 1.0))


def timber_color(rng: random.Random, tone: str = "oak"):
    if tone == "dark":
        base = (0.52, 0.44, 0.38, 1.0)
    elif tone == "warm":
        base = (0.86, 0.75, 0.62, 1.0)
    elif tone == "weathered":
        base = (0.78, 0.72, 0.62, 1.0)
    elif tone == "frame":
        base = (0.64, 0.54, 0.45, 1.0)
    else:
        base = (0.74, 0.64, 0.54, 1.0)
    return mul_col(base, rng.uniform(0.88, 1.0))


def shingle_color(rng: random.Random):
    palette = [
        (0.94, 0.76, 0.62, 1.0),
        (0.82, 0.63, 0.50, 1.0),
        (0.99, 0.84, 0.68, 1.0),
        (0.72, 0.56, 0.45, 1.0),
        (0.88, 0.70, 0.55, 1.0),
    ]
    return mul_col(palette[rng.randrange(len(palette))], rng.uniform(0.89, 1.0))


def cobble_color(rng: random.Random):
    palette = [
        (0.96, 0.89, 0.77, 1.0),  # warm cream flagstone
        (0.88, 0.77, 0.62, 1.0),  # golden biscuit stone
        (0.80, 0.76, 0.69, 1.0),  # soft Cotswold grey
        (0.92, 0.80, 0.69, 1.0),  # rosy sandstone
        (0.76, 0.67, 0.54, 1.0),  # weathered ochre
    ]
    return mul_col(palette[rng.randrange(len(palette))], rng.uniform(0.88, 1.0))


# ---------------------------------------------------------------------------
# Reusable architectural & natural prop builders
# ---------------------------------------------------------------------------

def add_lantern(sb: SceneBuilder, parent: str, world_pos: Vector, hang_dir: Vector, bracket_len: float = 0.36):
    """Add a wrought-iron hanging lantern with mat_lantern_glass."""
    p0 = world_pos
    p1 = world_pos + hang_dir * (bracket_len * 0.55) + Vector((0.0, 0.0, 0.14))
    p2 = world_pos + hang_dir * bracket_len + Vector((0.0, 0.0, 0.06))
    sb.add_tube_along_points(parent, "mat_iron", [p0, p1, p2], [0.022, 0.018, 0.016], segs=6, color=(0.75, 0.75, 0.78, 1.0))
    b0 = world_pos + Vector((0.0, 0.0, -0.18))
    b1 = world_pos + hang_dir * (bracket_len * 0.45) + Vector((0.0, 0.0, -0.02))
    sb.add_tube_along_points(parent, "mat_iron", [b0, b1, p1], [0.016, 0.015, 0.014], segs=6, color=(0.72, 0.72, 0.75, 1.0))

    top_z = p2.z - 0.06
    c = Vector((p2.x, p2.y, top_z - 0.18))
    sb.add_cylinder(
        parent, "mat_iron", 0.15, 0.028, 0.12, 6,
        Matrix.Translation((c.x, c.y, top_z)),
        color=(0.70, 0.72, 0.76, 1.0), bevel_caps=0.01,
    )
    sb.add_cylinder(
        parent, "mat_iron", 0.085, 0.115, 0.055, 6,
        Matrix.Translation((c.x, c.y, c.z - 0.15)),
        color=(0.68, 0.70, 0.74, 1.0), bevel_caps=0.008,
    )
    sb.add_cylinder(
        parent, "mat_lantern_glass", 0.095, 0.118, 0.25, 6,
        Matrix.Translation(c),
        color_fn=lambda p: lerp_col((0.92, 0.78, 0.58, 1.0), (1.0, 0.96, 0.86, 1.0), smoothstep(c.z - 0.12, c.z + 0.08, p.z)),
    )
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        bx = c.x + math.cos(ang) * 0.110
        by = c.y + math.sin(ang) * 0.110
        sb.add_cylinder(
            parent, "mat_iron", 0.011, 0.011, 0.27, 5,
            Matrix.Translation((bx, by, c.z)),
            color=(0.65, 0.67, 0.70, 1.0),
        )


def add_leaded_window(
    sb: SceneBuilder,
    parent: str,
    xform: Matrix,
    width: float,
    height: float,
    arched: bool = False,
    shutters: bool = False,
    flower_box: bool = False,
    rng: random.Random = None,
):
    """Build a storybook leaded cottage window in local XY (glass facing -Y)."""
    if rng is None:
        rng = random.Random(42)

    frame_t = 0.088
    depth = 0.18

    def glass_col(p):
        lp = xform.inverted() @ p
        u = (lp.z + height * 0.5) / max(0.01, height)
        return lerp_col((0.72, 0.80, 0.90, 1.0), (0.98, 1.0, 1.0, 1.0), smoothstep(0.0, 1.0, u))

    if arched:
        rect_h = max(0.15, height - width * 0.5)
        arch_r = width * 0.5
        bm, col_layer = sb.bucket(parent, "mat_window_glass")
        tmp = bmesh.new()
        segs = 12
        pts = [
            Vector((-arch_r + 0.03, 0.0, -height * 0.5 + 0.03)),
            Vector((arch_r - 0.03, 0.0, -height * 0.5 + 0.03)),
        ]
        cz = -height * 0.5 + rect_h
        for i in range(segs + 1):
            ang = (math.pi * i) / segs
            pts.append(Vector((math.cos(ang) * (arch_r - 0.03), 0.0, cz + math.sin(ang) * (arch_r - 0.03))))
        front_vs = [tmp.verts.new(p + Vector((0.0, -0.025, 0.0))) for p in pts]
        back_vs = [tmp.verts.new(p + Vector((0.0, 0.06, 0.0))) for p in pts]
        tmp.faces.new(front_vs)
        tmp.faces.new(list(reversed(back_vs)))
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((front_vs[i], back_vs[i], back_vs[j], front_vs[j]))
        bmesh.ops.transform(tmp, matrix=xform, verts=tmp.verts[:])
        sb._merge_tmp(bm, col_layer, tmp, (0.9, 0.92, 0.96, 1.0), glass_col, smooth=False)

        # Arched timber frame
        arch_pts = []
        for i in range(segs + 1):
            ang = math.pi * (1.0 - i / segs)
            arch_pts.append(xform @ Vector((math.cos(ang) * arch_r, -0.04, cz + math.sin(ang) * arch_r)))
        sb.add_tube_along_points(parent, "mat_timber", arch_pts, 0.058, segs=6, color=timber_color(rng, "dark"))
        for sx in (-1.0, 1.0):
            sb.add_beveled_box(
                parent, "mat_timber", (frame_t, depth, rect_h + 0.05),
                xform @ Matrix.Translation((sx * arch_r, -0.02, -height * 0.5 + rect_h * 0.5)),
                bevel=0.015, color=timber_color(rng, "dark"),
            )
    else:
        sb.add_beveled_box(
            parent, "mat_window_glass", (width - 0.06, 0.06, height - 0.06),
            xform @ Matrix.Translation((0.0, 0.01, 0.0)),
            bevel=0.005, color_fn=glass_col, smooth=False,
        )
        for sx in (-1.0, 1.0):
            sb.add_beveled_box(
                parent, "mat_timber", (frame_t, depth, height + frame_t),
                xform @ Matrix.Translation((sx * (width * 0.5), -0.02, 0.0)),
                bevel=0.015, color=timber_color(rng, "dark"),
            )
        sb.add_beveled_box(
            parent, "mat_timber", (width + frame_t * 1.6, depth * 1.15, frame_t * 1.1),
            xform @ Matrix.Translation((0.0, -0.03, height * 0.5 + frame_t * 0.25)),
            bevel=0.018, color=timber_color(rng, "dark"),
        )

    # Projecting window sill
    sb.add_beveled_box(
        parent, "mat_timber", (width + frame_t * 2.5, depth * 1.45, frame_t * 1.15),
        xform @ Matrix.Translation((0.0, -0.07, -height * 0.5 - frame_t * 0.25)),
        bevel=0.018, color=timber_color(rng, "frame"),
    )

    # Crisp dark lead mullions
    cols = max(2, int(round(width / 0.40)))
    rows = max(2, int(round(height / 0.40)))
    for c in range(1, cols):
        gx = -width * 0.5 + (width * c) / cols
        bar_h = height - 0.08
        if arched:
            arch_r = width * 0.5
            top_extra = math.sqrt(max(0.0, arch_r * arch_r - gx * gx))
            bar_h = max(0.2, (height - arch_r) + top_extra - 0.06)
            gz = -height * 0.5 + bar_h * 0.5 + 0.02
        else:
            gz = 0.0
        sb.add_beveled_box(
            parent, "mat_iron", (0.028, 0.055, bar_h),
            xform @ Matrix.Translation((gx, -0.028, gz)),
            bevel=0.004, color=(0.75, 0.77, 0.80, 1.0),
        )
    for r in range(1, rows):
        gz = -height * 0.5 + (height * r) / rows
        bar_w = width - 0.08
        if arched and gz > (height * 0.5 - width * 0.5):
            dz = gz - (height * 0.5 - width * 0.5)
            arch_r = width * 0.5
            if dz < arch_r - 0.05:
                bar_w = 2.0 * math.sqrt(max(0.0, arch_r * arch_r - dz * dz)) - 0.06
            else:
                continue
        sb.add_beveled_box(
            parent, "mat_iron", (bar_w, 0.055, 0.028),
            xform @ Matrix.Translation((0.0, -0.028, gz)),
            bevel=0.004, color=(0.75, 0.77, 0.80, 1.0),
        )

    # Rustic open plank shutters
    if shutters:
        sh_w = width * 0.38
        for side in (-1.0, 1.0):
            hinge_x = side * (width * 0.5 + frame_t * 0.5)
            sh_xf = (
                xform
                @ Matrix.Translation((hinge_x + side * sh_w * 0.52, -0.10, 0.0))
                @ Matrix.Rotation(side * math.radians(-12.0), 4, "Z")
            )
            n_pl = 3
            pw = sh_w / n_pl
            for ip in range(n_pl):
                px = -sh_w * 0.5 + (ip + 0.5) * pw
                sb.add_beveled_box(
                    parent, "mat_timber", (pw - 0.008, 0.048, height),
                    sh_xf @ Matrix.Translation((px, 0.0, 0.0)),
                    bevel=0.008, color=timber_color(rng, "warm"),
                )
            for bz in (-height * 0.32, height * 0.32):
                sb.add_beveled_box(
                    parent, "mat_timber", (sh_w * 0.92, 0.036, 0.072),
                    sh_xf @ Matrix.Translation((0.0, -0.026, bz)),
                    bevel=0.008, color=timber_color(rng, "frame"),
                )

    # Overflowing wooden flower box
    if flower_box:
        bw = width + 0.18
        bh = 0.25
        bd = 0.28
        box_xf = xform @ Matrix.Translation((0.0, -0.20, -height * 0.5 - bh * 0.65))
        sb.add_beveled_box(
            parent, "mat_timber", (bw, bd, bh), box_xf,
            bevel=0.018, color=timber_color(rng, "warm"),
        )
        sb.add_beveled_box(
            parent, "mat_timber", (bw + 0.05, bd + 0.05, 0.045),
            box_xf @ Matrix.Translation((0.0, 0.0, bh * 0.48)),
            bevel=0.01, color=timber_color(rng, "dark"),
        )
        for sx in (-bw * 0.34, bw * 0.34):
            sb.add_beveled_box(
                parent, "mat_timber", (0.06, 0.20, 0.18),
                box_xf @ Matrix.Translation((sx, 0.05, -bh * 0.72)),
                bevel=0.012, color=timber_color(rng, "dark"),
            )
        n_puffs = max(6, int(round(bw * 5.0)))
        flower_palette = [
            hex_lin("#F295A8"),
            hex_lin("#FCF0D4"),
            hex_lin("#F7D663"),
            hex_lin("#E46E8C"),
        ]
        for i in range(n_puffs):
            u = (i + 0.5) / n_puffs - 0.5
            px = u * (bw - 0.12) + rng.uniform(-0.04, 0.04)
            py = rng.uniform(-0.12, 0.04)
            pz = bh * 0.58 + rng.uniform(0.02, 0.12)
            r = rng.uniform(0.12, 0.18)
            sb.add_organic_blob(
                parent, "mat_foliage", (r * 1.15, r * 0.95, r * 0.85),
                box_xf @ Matrix.Translation((px, py, pz)),
                subdivisions=1, noise_amp=0.22, seed=i * 3.7,
                color=lerp_col(hex_lin("#4B7B37"), hex_lin("#88B44B"), rng.uniform(0.2, 0.95)),
            )
            for fb in range(2):
                fc = flower_palette[rng.randrange(len(flower_palette))]
                fx = px + rng.uniform(-0.09, 0.09)
                fy = py - rng.uniform(0.04, 0.13)
                fz = pz + rng.uniform(0.03, 0.11)
                fr = rng.uniform(0.042, 0.064)
                sb.add_organic_blob(
                    parent, "mat_flowers", (fr, fr * 0.85, fr * 0.78),
                    box_xf @ Matrix.Translation((fx, fy, fz)),
                    subdivisions=1, noise_amp=0.18, seed=i * 11.3 + fb,
                    color=fc,
                )


def add_flower_bush(
    sb: SceneBuilder,
    parent: str,
    pos: Vector,
    radius: float,
    rng: random.Random,
    flower_colors=None,
    n_flowers: int = 10,
    lavender: bool = False,
):
    """Add a lush rounded storybook bush with flowers or rich lavender spikes."""
    if flower_colors is None:
        flower_colors = [hex_lin("#F495A9"), hex_lin("#FCF0D6"), hex_lin("#E66E8B"), hex_lin("#F7D463")]

    n_lobes = 5 if radius > 0.45 else 4
    for i in range(n_lobes):
        ang = (2.0 * math.pi * i) / n_lobes + rng.uniform(-0.32, 0.32)
        off = radius * (0.38 if i > 0 else 0.0)
        cx = pos.x + math.cos(ang) * off
        cy = pos.y + math.sin(ang) * off
        rr = radius * (rng.uniform(0.55, 0.76) if i > 0 else 0.80)
        cz = pos.z + rr * 0.58
        top_c = hex_lin("#8EB84D") if not lavender else hex_lin("#6B9458")
        bot_c = hex_lin("#426A31") if not lavender else hex_lin("#446540")
        sb.add_organic_blob(
            parent, "mat_foliage", (rr * 1.14, rr * 1.06, rr * 0.84),
            Matrix.Translation((cx, cy, cz)),
            subdivisions=2 if radius > 0.52 else 1,
            noise_amp=0.22, noise_freq=2.4, seed=rng.uniform(0.0, 99.0),
            color_fn=lambda p, z0=pos.z, h=rr * 1.55, bc=bot_c, tc=top_c: lerp_col(bc, tc, smoothstep(z0, z0 + h, p.z)),
        )

    if lavender:
        lav_cols = [hex_lin("#8F78C4"), hex_lin("#A892DC"), hex_lin("#7A62B2")]
        for i in range(n_flowers):
            ang = rng.uniform(0.0, 2.0 * math.pi)
            d = rng.uniform(0.06, radius * 0.84)
            bx = pos.x + math.cos(ang) * d
            by = pos.y + math.sin(ang) * d
            bz = pos.z + radius * 0.48
            h = rng.uniform(0.38, 0.62) * (radius / 0.55)
            tilt_x = math.cos(ang) * rng.uniform(0.14, 0.38)
            tilt_y = math.sin(ang) * rng.uniform(0.14, 0.38)
            tip = Vector((bx + tilt_x * h, by + tilt_y * h, bz + h))
            sb.add_tube_along_points(
                parent, "mat_flowers",
                [Vector((bx, by, bz + h * 0.18)), Vector((bx + tilt_x * h * 0.62, by + tilt_y * h * 0.62, bz + h * 0.66)), tip],
                [0.036, 0.048, 0.018], segs=5,
                color=lav_cols[rng.randrange(len(lav_cols))],
            )
    else:
        for i in range(n_flowers):
            ang = rng.uniform(0.0, 2.0 * math.pi)
            elev = rng.uniform(0.20, 1.18)
            rr = radius * rng.uniform(0.76, 1.08)
            fx = pos.x + math.cos(ang) * math.cos(elev) * rr
            fy = pos.y + math.sin(ang) * math.cos(elev) * rr
            fz = pos.z + radius * 0.44 + math.sin(elev) * rr * 0.72
            fr = rng.uniform(0.055, 0.095) * max(0.78, min(1.38, radius / 0.55))
            sb.add_organic_blob(
                parent, "mat_flowers", (fr, fr, fr * 0.76),
                Matrix.Translation((fx, fy, fz)),
                subdivisions=1, noise_amp=0.18, seed=rng.uniform(0, 99),
                color=flower_colors[rng.randrange(len(flower_colors))],
            )


def add_storybook_tree(
    sb: SceneBuilder,
    parent: str,
    base_pos: Vector,
    height: float,
    crown_radius: float,
    rng: random.Random,
    distant: bool = False,
):
    """Build a lush Ghibli-inspired round oak tree with flared roots, branches & layered foliage."""
    trunk_h = height * 0.40
    r_bot = height * 0.058
    r_top = height * 0.032

    lean_x = rng.uniform(-0.22, 0.22) * (height / 8.0)
    lean_y = rng.uniform(-0.22, 0.22) * (height / 8.0)
    pts = [
        base_pos + Vector((0.0, 0.0, -0.45)),
        base_pos + Vector((lean_x * 0.12, lean_y * 0.12, trunk_h * 0.22)),
        base_pos + Vector((lean_x * 0.55, lean_y * 0.55, trunk_h * 0.65)),
        base_pos + Vector((lean_x, lean_y, trunk_h * 1.08)),
    ]
    radii = [r_bot * 1.55, r_bot * 0.96, r_bot * 0.74, r_top]
    bark_c = (0.76, 0.70, 0.62, 1.0) if not distant else (0.72, 0.74, 0.69, 1.0)
    sb.add_tube_along_points(
        parent, "mat_bark", pts, radii, segs=7 if not distant else 5,
        color_fn=lambda p, z0=base_pos.z: mul_col(bark_c, 0.74 + 0.26 * smoothstep(z0, z0 + trunk_h, p.z)),
    )

    # Flared root buttresses & crooked boughs for close hero trees
    if not distant:
        for r_i in range(4):
            ang = r_i * (math.pi * 0.5) + rng.uniform(-0.3, 0.3)
            r0 = base_pos + Vector((math.cos(ang) * r_bot * 0.5, math.sin(ang) * r_bot * 0.5, 0.45))
            r1 = base_pos + Vector((math.cos(ang) * r_bot * 1.9, math.sin(ang) * r_bot * 1.9, -0.15))
            sb.add_tube_along_points(parent, "mat_bark", [r0, r1], [r_bot * 0.55, r_bot * 0.28], segs=5, color=mul_col(bark_c, 0.80))
        top_pt = pts[-1]
        for b in range(4):
            ang = b * (math.pi * 0.5) + rng.uniform(-0.35, 0.35)
            br_len = crown_radius * rng.uniform(0.58, 0.78)
            b_mid = top_pt + Vector((math.cos(ang) * br_len * 0.48, math.sin(ang) * br_len * 0.48, br_len * 0.34))
            b_end = top_pt + Vector((math.cos(ang) * br_len, math.sin(ang) * br_len, br_len * 0.70))
            sb.add_tube_along_points(
                parent, "mat_bark", [top_pt + Vector((0, 0, -0.32)), b_mid, b_end],
                [r_top * 0.88, r_top * 0.52, r_top * 0.24], segs=5,
                color=mul_col(bark_c, 0.86),
            )

    # Rich multi-tiered organic oak canopy (more varied sub-clusters so it reads feathery, not balloon-like!)
    crown_center = base_pos + Vector((lean_x, lean_y, trunk_h + crown_radius * 0.62))
    if distant:
        top_col = hex_lin("#8CB45E")
        mid_col = hex_lin("#679150")
        bot_col = hex_lin("#467042")
        dist = math.sqrt(base_pos.x ** 2 + base_pos.y ** 2)
        mist = smoothstep(55.0, 155.0, dist) * 0.44
        mist_c = hex_lin("#8DB6BA")
        top_col = lerp_col(top_col, mist_c, mist)
        mid_col = lerp_col(mid_col, mist_c, mist)
        bot_col = lerp_col(bot_col, mist_c, mist)
    else:
        top_col = hex_lin("#A4CA58")
        mid_col = hex_lin("#6E9E44")
        bot_col = hex_lin("#406A33")

    z_min = crown_center.z - crown_radius * 0.92
    z_max = crown_center.z + crown_radius * 1.15

    def leaf_col(p):
        t = smoothstep(z_min, z_max, p.z)
        n = fbm3(p.x * 1.1, p.y * 1.1, p.z * 1.1, base_pos.x) * 0.16
        t = max(0.0, min(1.0, t + n))
        d_rad = (p - crown_center).length / max(0.1, crown_radius)
        cavity = 0.78 + 0.22 * smoothstep(0.32, 1.18, d_rad)
        c = lerp_col(bot_col, mid_col, min(1.0, t * 2.0)) if t < 0.5 else lerp_col(mid_col, top_col, (t - 0.5) * 2.0)
        return mul_col(c, cavity)

    lobes = [(Vector((0.0, 0.0, 0.08)), 0.76, 0.70)]
    # Lower broad oak bough ring
    n_low = 8 if not distant else 5
    for i in range(n_low):
        ang = (2.0 * math.pi * i) / n_low + rng.uniform(-0.25, 0.25)
        dist_r = rng.uniform(0.46, 0.72)
        dz = rng.uniform(-0.28, 0.12)
        rad = rng.uniform(0.42, 0.58)
        lobes.append((Vector((math.cos(ang) * dist_r, math.sin(ang) * dist_r, dz)), rad, rad * rng.uniform(0.70, 0.88)))
    # Upper mid-ring & crown domes
    n_up = 6 if not distant else 3
    for i in range(n_up):
        ang = (2.0 * math.pi * i) / n_up + rng.uniform(-0.3, 0.3)
        dist_r = rng.uniform(0.20, 0.48)
        dz = rng.uniform(0.26, 0.58)
        rad = rng.uniform(0.38, 0.52)
        lobes.append((Vector((math.cos(ang) * dist_r, math.sin(ang) * dist_r, dz)), rad, rad * rng.uniform(0.76, 0.92)))
    # Soft crown apex puff
    lobes.append((Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 0.68)), 0.44, 0.36))

    subdiv = 2
    for off, rxy, rz in lobes:
        pos = crown_center + off * crown_radius
        sb.add_organic_blob(
            parent, "mat_foliage",
            (rxy * crown_radius, rxy * crown_radius * rng.uniform(0.90, 1.10), rz * crown_radius),
            Matrix.Translation(pos),
            subdivisions=subdiv,
            noise_amp=0.20, noise_freq=2.5, seed=rng.uniform(0, 99),
            color_fn=leaf_col,
        )


def add_hedgerow(sb: SceneBuilder, parent: str, pts_xy, height: float, width: float, rng: random.Random):
    """Add irregular organic countryside bush copses tucked beneath distant hillside trees."""
    for i in range(len(pts_xy) - 1):
        a = Vector((pts_xy[i][0], pts_xy[i][1], 0.0))
        b = Vector((pts_xy[i + 1][0], pts_xy[i + 1][1], 0.0))
        n_puffs = max(2, int(round((b - a).length / (width * 1.45))))
        for s in range(n_puffs):
            p = a.lerp(b, (s + 0.5) / n_puffs) + Vector((rng.uniform(-1.1, 1.1), rng.uniform(-1.1, 1.1), 0.0))
            pz = terrain_z(p.x, p.y)
            r = width * rng.uniform(0.65, 1.35)
            h = height * rng.uniform(0.55, 1.25)
            dist = math.hypot(p.x, p.y)
            mist = smoothstep(55.0, 155.0, dist) * 0.46
            top_c = lerp_col(hex_lin("#86B156"), hex_lin("#8DB6BA"), mist)
            bot_c = lerp_col(hex_lin("#48733D"), hex_lin("#8DB6BA"), mist)
            sb.add_organic_blob(
                parent, "mat_foliage", (r * 1.18, r * rng.uniform(0.78, 1.08), h),
                Matrix.Translation((p.x, p.y, pz + h * 0.34)),
                subdivisions=2, noise_amp=0.22, seed=rng.uniform(0, 99),
                color_fn=lambda q, z0=pz, hh=h * 1.35, bc=bot_c, tc=top_c: lerp_col(bc, tc, smoothstep(z0, z0 + hh, q.z)),
            )


# ---------------------------------------------------------------------------
# 1. Landscape: Rolling meadow, hills, dirt lane, fences, trees, hedges, flowers
# ---------------------------------------------------------------------------

def build_landscape(sb: SceneBuilder):
    parent = "env_landscape"
    rng = random.Random(101)

    # Polar-grid rolling meadow extending out to R = 280m (no edge ever visible!)
    bm, col_layer = sb.bucket(parent, "mat_meadow")
    ring_radii = [
        0.0, 2.5, 5.5, 8.5, 11.5, 14.5, 16.5, 19.2, 23.0, 28.0,
        34.0, 42.0, 54.0, 68.0, 86.0, 110.0, 140.0, 178.0, 224.0, 280.0,
    ]
    n_ang = 76
    center_v = bm.verts.new((COMPOUND_CX, COMPOUND_CY, terrain_z(COMPOUND_CX, COMPOUND_CY)))
    rings = []
    for r in ring_radii[1:]:
        ring = []
        ell_mix = 1.0 - smoothstep(14.5, 38.0, r)
        sx = 1.0 + 0.052 * ell_mix
        sy = 1.0 - 0.052 * ell_mix
        for k in range(n_ang):
            ang = (2.0 * math.pi * k) / n_ang
            x = COMPOUND_CX + math.cos(ang) * r * sx
            y = COMPOUND_CY + math.sin(ang) * r * sy
            z = terrain_z(x, y)
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)

    for k in range(n_ang):
        kn = (k + 1) % n_ang
        f = bm.faces.new((center_v, rings[0][k], rings[0][kn]))
        f.smooth = True

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for k in range(n_ang):
            kn = (k + 1) % n_ang
            f = bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
            f.smooth = True

    meadow_sun = hex_lin("#ACC85B")
    meadow_mid = hex_lin("#82AC47")
    meadow_deep = hex_lin("#5E8A39")
    dirt_col = hex_lin("#CFB586")
    hill_sage = hex_lin("#7CA77F")
    far_mist = hex_lin("#8DB8BC")

    for f in bm.faces:
        for loop in f.loops:
            p = loop.vert.co
            dist = math.sqrt((p.x - COMPOUND_CX) ** 2 + (p.y - COMPOUND_CY) ** 2)
            n1 = fbm2(p.x * 0.075, p.y * 0.075, 1.3) * 0.5 + 0.5
            n2 = fbm2(p.x * 0.21, p.y * 0.21, 4.7) * 0.5 + 0.5
            c = lerp_col(meadow_deep, meadow_mid, smoothstep(0.16, 0.72, n1))
            c = lerp_col(c, meadow_sun, smoothstep(0.42, 0.90, n2) * 0.68)
            c = lerp_col(c, meadow_sun, smoothstep(2.0, 9.5, p.z) * 0.28)

            # Winding sandy country lane across the left background hillside (matches concept!)
            if 5.0 < p.y < 76.0 and p.x < -14.0:
                lane_x = dirt_lane_center_x(p.y)
                lane_w = 1.65 + 0.45 * smoothstep(10.0, 48.0, p.y)
                d_lane = abs(p.x - lane_x)
                t_lane = 1.0 - smoothstep(lane_w * 0.50, lane_w * 1.45, d_lane)
                fade_y = smoothstep(5.0, 11.0, p.y) * (1.0 - smoothstep(56.0, 76.0, p.y))
                c = lerp_col(c, dirt_col, t_lane * fade_y * 0.92)

            # Subtle mossy ring right along stone wall footprint
            ex = (p.x - COMPOUND_CX) / WALL_RX
            ey = (p.y - COMPOUND_CY) / WALL_RY
            r_wall = math.sqrt(ex * ex + ey * ey)
            wall_band = 1.0 - smoothstep(0.0, 0.07, abs(r_wall - 1.0))
            c = lerp_col(c, meadow_deep, wall_band * 0.45)

            # Radial atmospheric depth on distant hills (strictly radial, non-directional!)
            c = lerp_col(c, hill_sage, smoothstep(52.0, 125.0, dist) * 0.66)
            c = lerp_col(c, far_mist, smoothstep(112.0, 235.0, dist) * 0.78)
            loop[col_layer] = c

    # --- Wooden Post-and-Rail Fences ---
    def add_rail_fence(waypoints, post_spacing: float = 2.4):
        pts = []
        for i in range(len(waypoints) - 1):
            a = Vector((waypoints[i][0], waypoints[i][1], 0.0))
            b = Vector((waypoints[i + 1][0], waypoints[i + 1][1], 0.0))
            n_steps = max(1, int(round((b - a).length / post_spacing)))
            for s in range(n_steps):
                p = a.lerp(b, s / n_steps)
                pts.append(Vector((p.x, p.y, terrain_z(p.x, p.y))))
        last = waypoints[-1]
        pts.append(Vector((last[0], last[1], terrain_z(last[0], last[1]))))

        for i, p in enumerate(pts):
            tilt = Euler((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), rng.uniform(0, 6.28)))
            ph = rng.uniform(1.08, 1.24)
            sb.add_beveled_box(
                parent, "mat_timber", (0.125, 0.125, ph + 0.28),
                Matrix.Translation((p.x, p.y, p.z + ph * 0.5 - 0.14)) @ tilt.to_matrix().to_4x4(),
                bevel=0.018, color=timber_color(rng, "weathered"), jitter=0.008, seed=i * 3,
            )
            if i < len(pts) - 1:
                q = pts[i + 1]
                d = q - p
                d_len = d.length
                yaw = math.atan2(d.y, d.x)
                pitch = -math.atan2(d.z, math.hypot(d.x, d.y))
                mid = (p + q) * 0.5
                for rz in (0.40, 0.84):
                    rxf = (
                        Matrix.Translation((mid.x, mid.y, mid.z + rz))
                        @ Matrix.Rotation(yaw, 4, "Z")
                        @ Matrix.Rotation(pitch, 4, "Y")
                    )
                    sb.add_beveled_box(
                        parent, "mat_timber", (d_len + 0.06, 0.058, 0.105), rxf,
                        bevel=0.012, color=timber_color(rng, "weathered"), jitter=0.006, seed=i * 11 + int(rz * 10),
                    )

    # Left & right pasture rail fences (matching concept!)
    add_rail_fence([(-42.0, -5.0), (-30.0, -2.5), (-21.0, 0.2), (-15.8, 3.2)])
    add_rail_fence([(14.6, 3.6), (21.5, 4.5), (30.5, 6.0), (41.0, 7.8), (54.0, 10.5)])

    # Tiny rustic wooden garden picket fence tucked between cottage annex & stables (matches concept!)
    add_rail_fence([(4.8, 4.8), (6.4, 4.8)], post_spacing=0.65)

    # --- Hero & Distant Storybook Round Oak Trees ---
    hero_trees = [
        # Left behind cottage & eyrie (concept hero tree left of cottage)
        (-8.2, 8.8, 7.6, 2.75, False),
        (-12.4, 10.4, 5.2, 1.95, False),
        # Right behind turret / between cottage and stables (concept hero tree right of turret)
        (5.5, 9.2, 8.9, 3.05, False),
        (2.0, 12.2, 6.4, 2.25, False),
        # Behind right of stables
        (14.8, 7.8, 5.2, 1.95, False),
    ]
    for tx, ty, th, tr, dist_flag in hero_trees:
        add_storybook_tree(sb, parent, Vector((tx, ty, terrain_z(tx, ty))), th, tr, rng, distant=dist_flag)

    # Midground & distant hillside oak groves (matching concept left & right hills!)
    distant_trees = [
        # Left hillside oak grove
        (-36.0, 34.0, 10.8, 4.1, True),
        (-46.0, 27.0, 8.6, 3.4, True),
        (-28.0, 31.0, 6.8, 2.7, True),
        (-20.0, 26.0, 4.9, 2.0, True),
        (-54.0, 38.0, 9.4, 3.7, True),
        # Right hillside oak grove
        (36.0, 38.0, 11.2, 4.3, True),
        (46.0, 33.0, 9.0, 3.5, True),
        (29.0, 35.0, 6.8, 2.6, True),
        (43.0, 16.0, 8.6, 3.3, True),
        (52.0, 19.0, 7.2, 2.8, True),
        (58.0, 44.0, 11.4, 4.5, True),
        # Distant horizon valley trees (framing left & right without cluttering directly behind turret spire)
        (-18.0, 52.0, 7.4, 3.1, True),
        (19.0, 54.0, 7.8, 3.2, True),
        (-42.0, 58.0, 9.5, 3.9, True),
        (42.0, 62.0, 9.8, 4.0, True),
    ]
    for tx, ty, th, tr, dist_flag in distant_trees:
        add_storybook_tree(sb, parent, Vector((tx, ty, terrain_z(tx, ty))), th, tr, rng, distant=dist_flag)

    # Soft low English hedgerows tucked organically beneath distant oak groves (not stiff lines!)
    add_hedgerow(sb, parent, [(-50.0, 26.0), (-36.0, 31.0), (-25.0, 30.0)], 1.35, 1.75, rng)
    add_hedgerow(sb, parent, [(28.0, 33.0), (40.0, 35.0), (52.0, 32.0)], 1.40, 1.85, rng)
    add_hedgerow(sb, parent, [(40.0, 15.0), (49.0, 18.0)], 1.25, 1.65, rng)

    # --- Rich Foreground & Midground Wildflower Meadow Clumps & Grass Tufts ---
    wildflower_pal = [
        hex_lin("#FCF6E0"),  # daisy white
        hex_lin("#F9DA60"),  # buttercup yellow
        hex_lin("#F495AB"),  # wild rose pink
        hex_lin("#A792DC"),  # meadow lavender
        hex_lin("#8FBCEB"),  # forget-me-not blue
    ]
    fg_spots = [
        (-22.5, -15.5), (-20.0, -14.5), (-18.2, -17.5), (-16.0, -13.2), (-14.8, -16.8),
        (-13.2, -19.8), (-11.8, -15.4), (-10.2, -18.5), (-8.6, -15.8), (-7.2, -19.2),
        (-5.8, -16.2), (-4.8, -20.5), (-16.5, -9.2), (-18.8, -11.4), (-14.0, -22.5),
        (-9.6, -22.2), (-6.2, -23.4), (-11.5, -25.2), (-17.2, -22.0), (-20.5, -20.0),
        (-7.5, -25.8), (-15.0, -26.0),
        (1.6, -18.5), (3.4, -21.8), (4.8, -16.4), (6.4, -19.2), (8.2, -15.8),
        (9.8, -18.8), (11.6, -15.4), (13.4, -18.2), (15.2, -14.8), (17.2, -17.4),
        (18.8, -13.2), (14.2, -21.8), (9.0, -22.4), (5.8, -23.8), (12.0, -25.0),
        (16.8, -9.6), (19.6, -10.5), (21.5, -14.8), (18.5, -21.5), (7.5, -26.0),
        (15.2, -25.5), (2.2, -25.0), (-21.0, -10.2), (-16.2, -4.8), (17.5, -4.6),
    ]
    for fx, fy in fg_spots:
        fz = terrain_z(fx, fy)
        # Painterly grass tuft blades
        for _ in range(rng.randint(5, 8)):
            ang = rng.uniform(0, 6.28)
            bx = fx + rng.uniform(-0.48, 0.48)
            by = fy + rng.uniform(-0.48, 0.48)
            bz = terrain_z(bx, by)
            bh = rng.uniform(0.24, 0.44)
            tip = Vector((bx + math.cos(ang) * 0.16, by + math.sin(ang) * 0.16, bz + bh))
            sb.add_tube_along_points(
                parent, "mat_foliage",
                [Vector((bx, by, bz - 0.02)), Vector((bx + math.cos(ang) * 0.06, by + math.sin(ang) * 0.06, bz + bh * 0.55)), tip],
                [0.036, 0.026, 0.008], segs=4,
                color=lerp_col(hex_lin("#568436"), hex_lin("#9AC050"), rng.uniform(0.2, 0.95)),
            )
        # Vivid storybook wildflower blooms
        for _ in range(rng.randint(6, 10)):
            wx = fx + rng.uniform(-0.78, 0.78)
            wy = fy + rng.uniform(-0.78, 0.78)
            wz = terrain_z(wx, wy) + rng.uniform(0.12, 0.28)
            wr = rng.uniform(0.065, 0.110)
            sb.add_organic_blob(
                parent, "mat_flowers", (wr, wr, wr * 0.65),
                Matrix.Translation((wx, wy, wz)),
                subdivisions=1, noise_amp=0.18, seed=rng.uniform(0, 99),
                color=wildflower_pal[rng.randrange(len(wildflower_pal))],
            )


# ---------------------------------------------------------------------------
# 2. Low Round Dry-Stone Perimeter Wall (env_wall)
# ---------------------------------------------------------------------------

def wall_point(theta: float, r_offset: float = 0.0):
    rx = WALL_RX + r_offset
    ry = WALL_RY + r_offset
    x = COMPOUND_CX + math.cos(theta) * rx
    y = COMPOUND_CY + math.sin(theta) * ry
    return Vector((x, y, terrain_z(x, y)))


def wall_tangent_yaw(theta: float) -> float:
    dx = -math.sin(theta) * WALL_RX
    dy = math.cos(theta) * WALL_RY
    return math.atan2(dy, dx)


GATE_THETA = math.radians(-97.5)
GATE_HALF_SPAN_RAD = 0.120


def build_stone_wall(sb: SceneBuilder):
    parent = "env_wall"
    rng = random.Random(202)

    start_ang = GATE_THETA + GATE_HALF_SPAN_RAD
    end_ang = GATE_THETA + 2.0 * math.pi - GATE_HALF_SPAN_RAD
    arc_len = end_ang - start_ang

    # Recessed darker warm-taupe mortar core so stone courses pop with crisp storybook joints!
    core_segs = 96
    bm, col_layer = sb.bucket(parent, "mat_stone")
    wall_h = 0.90
    half_t = 0.23
    rings_in, rings_out = [], []
    for i in range(core_segs + 1):
        th = start_ang + (arc_len * i) / core_segs
        p_in = wall_point(th, -half_t)
        p_out = wall_point(th, half_t)
        rings_in.append((bm.verts.new((p_in.x, p_in.y, p_in.z - 0.12)), bm.verts.new((p_in.x, p_in.y, p_in.z + wall_h))))
        rings_out.append((bm.verts.new((p_out.x, p_out.y, p_out.z - 0.12)), bm.verts.new((p_out.x, p_out.y, p_out.z + wall_h))))

    mortar_col = (0.58, 0.54, 0.46, 1.0)
    for i in range(core_segs):
        ib0, it0 = rings_in[i]
        ib1, it1 = rings_in[i + 1]
        ob0, ot0 = rings_out[i]
        ob1, ot1 = rings_out[i + 1]
        for quad in [(ob0, ob1, ot1, ot0), (ib1, ib0, it0, it1), (ot0, ot1, it1, it0)]:
            f = bm.faces.new(quad)
            f.smooth = False
            for lp in f.loops:
                lp[col_layer] = mul_col(mortar_col, 0.85 + 0.15 * smoothstep(0.0, wall_h, lp.vert.co.z))

    # 3 staggered courses of chunky warm Cotswold dry-stone blocks + flat coping stones
    courses = [
        (0.15, 0.28, 0.66, 0.0),
        (0.44, 0.27, 0.62, 0.5),
        (0.70, 0.24, 0.59, 0.25),
    ]
    for z_mid, ch, thickness, phase in courses:
        n_stones = 88
        d_ang = arc_len / n_stones
        for i in range(n_stones):
            th = start_ang + (i + 0.5 + (phase - 0.5) * 0.6) * d_ang
            if th < start_ang + 0.008 or th > end_ang - 0.008:
                continue
            p = wall_point(th, rng.uniform(-0.025, 0.025))
            yaw = wall_tangent_yaw(th)
            seg_m = math.hypot(-math.sin(th) * WALL_RX, math.cos(th) * WALL_RY) * d_ang
            bw = seg_m * rng.uniform(0.88, 1.02)
            bt = thickness * rng.uniform(0.94, 1.06)
            bh = ch * rng.uniform(0.90, 1.06)
            xf = (
                Matrix.Translation((p.x, p.y, p.z + z_mid + rng.uniform(-0.015, 0.015)))
                @ Matrix.Rotation(yaw + rng.uniform(-0.04, 0.04), 4, "Z")
            )
            sb.add_beveled_box(
                parent, "mat_stone", (bw, bt, bh), xf,
                bevel=0.055, bevel_segs=1,
                color=stone_block_color(rng, z_mid),
                jitter=0.020, seed=i * 7 + int(z_mid * 50),
            )

    n_cap = 78
    d_ang = arc_len / n_cap
    for i in range(n_cap):
        th = start_ang + (i + 0.5) * d_ang
        p = wall_point(th, 0.0)
        yaw = wall_tangent_yaw(th)
        seg_m = math.hypot(-math.sin(th) * WALL_RX, math.cos(th) * WALL_RY) * d_ang
        xf = (
            Matrix.Translation((p.x, p.y, p.z + 0.95 + rng.uniform(-0.012, 0.012)))
            @ Matrix.Rotation(yaw, 4, "Z")
        )
        sb.add_beveled_box(
            parent, "mat_stone", (seg_m * 0.94, 0.70, 0.14), xf,
            bevel=0.044, bevel_segs=1,
            color=stone_block_color(rng, 0.95),
            jitter=0.014, seed=i * 13 + 99,
        )

    # Lush flowering rose bushes & lavender clumps spilling along the wall (matching concept!)
    wall_florals = [
        (math.radians(-113.0), 0.76, 0.72, False, 14),   # vivid pink/white flowers left of gate!
        (math.radians(-128.0), 0.72, 0.52, False, 8),
        (math.radians(-76.0), 0.78, 0.62, True, 12),     # lavender right of notice board!
        (math.radians(-68.0), 0.74, 0.58, False, 10),
        (math.radians(-58.0), -0.58, 0.76, False, 16),   # climbing pink roses inside front-right wall!
        (math.radians(-56.0), 0.20, 0.54, False, 12),    # roses spilling OVER the top of the front-right wall!
        (math.radians(-46.0), 0.80, 0.66, False, 10),
        (math.radians(-28.0), 0.68, 0.56, False, 7),
        (math.radians(-20.0), -0.66, 0.62, False, 7),
        (math.radians(-152.0), -0.64, 0.62, False, 7),
        (math.radians(162.0), -0.60, 0.66, False, 5),
        (math.radians(18.0), -0.58, 0.62, False, 5),
    ]
    for th, roff, rad, is_lav, n_fl in wall_florals:
        wp = wall_point(th, roff)
        if abs(roff) < 0.30:
            wp.z += 0.62  # spilling over the stone wall coping!
        add_flower_bush(sb, parent, wp, rad, rng, n_flowers=n_fl, lavender=is_lav)


# ---------------------------------------------------------------------------
# 3. Main Thatched Half-Timbered Cottage (cottage_house)
# ---------------------------------------------------------------------------

COTTAGE_POS = Vector((-1.15, 4.45, 0.0))
COTTAGE_YAW = math.radians(30.0)


def cottage_xform() -> Matrix:
    return Matrix.Translation(COTTAGE_POS) @ Matrix.Rotation(COTTAGE_YAW, 4, "Z")


def build_cottage(sb: SceneBuilder):
    parent = "cottage_house"
    rng = random.Random(303)
    cxf = cottage_xform()

    x0, x1 = -3.95, 3.25   # stops cleanly into left flank of round turret!
    y0, y1 = -2.75, 2.75
    cx_mid = (x0 + x1) * 0.5
    body_len = x1 - x0
    body_dep = y1 - y0
    z_ground_top = 2.65
    z_eave = 4.65
    z_ridge = 7.45

    # --- Ground Floor: Rough Warm Limestone Wall Core + Sculpted Blocks & Quoins ---
    sb.add_beveled_box(
        parent, "mat_stone", (body_len, body_dep, z_ground_top + 0.20),
        cxf @ Matrix.Translation((cx_mid, 0.0, z_ground_top * 0.5 - 0.10)),
        bevel=0.06, color=(0.74, 0.69, 0.60, 1.0),  # deeper warm mortar tone so raised stones pop!
    )
    sb.add_beveled_box(
        parent, "mat_stone", (body_len + 0.22, body_dep + 0.22, 0.42),
        cxf @ Matrix.Translation((cx_mid, 0.0, 0.18)),
        bevel=0.06, color=(0.74, 0.70, 0.61, 1.0), jitter=0.015, seed=12,
    )
    # Corner quoins
    for sx_pos in (x0, x1):
        for sy_pos in (y0, y1):
            for ic in range(6):
                qz = 0.28 + ic * 0.40
                qw = 0.42 if ic % 2 == 0 else 0.30
                qd = 0.30 if ic % 2 == 0 else 0.42
                sb.add_beveled_box(
                    parent, "mat_stone", (qw, qd, 0.35),
                    cxf @ Matrix.Translation((sx_pos + (-0.06 if sx_pos < 0 else 0.06), sy_pos + (-0.06 if sy_pos < 0 else 0.06), qz)),
                    bevel=0.04, color=stone_block_color(rng, qz), jitter=0.012, seed=ic * 9,
                )
    # Sculpted fieldstone blocks (cleanly avoiding ALL window & door openings!)
    for wall_side in ("left", "front", "back"):
        for r_idx in range(6):
            bz = 0.30 + r_idx * 0.39
            if wall_side == "left":
                for c_idx in range(8):
                    by = y0 + 0.45 + c_idx * 0.64 + (0.22 if r_idx % 2 else 0.0)
                    if by > y1 - 0.40:
                        continue
                    if abs(by) < 1.05 and 0.85 < bz < 2.25:
                        continue
                    sb.add_beveled_box(
                        parent, "mat_stone", (0.14, rng.uniform(0.42, 0.58), rng.uniform(0.28, 0.35)),
                        cxf @ Matrix.Translation((x0 - 0.04, by, bz)),
                        bevel=0.038, color=stone_block_color(rng, bz), jitter=0.012, seed=r_idx * 31 + c_idx,
                    )
            elif wall_side == "front":
                for c_idx in range(9):
                    bx = x0 + 0.48 + c_idx * 0.70 + (0.24 if r_idx % 2 else 0.0)
                    if bx > x1 - 0.40:
                        continue
                    # Skip front arched door AND porch arched window cleanly!
                    if -1.35 < bx < 0.15 and bz < 2.40:
                        continue
                    if 0.05 < bx < 1.25 and 0.85 < bz < 2.35:
                        continue
                    sb.add_beveled_box(
                        parent, "mat_stone", (rng.uniform(0.46, 0.64), 0.14, rng.uniform(0.28, 0.35)),
                        cxf @ Matrix.Translation((bx, y0 - 0.04, bz)),
                        bevel=0.038, color=stone_block_color(rng, bz), jitter=0.012, seed=r_idx * 41 + c_idx,
                    )
            else:
                for c_idx in range(8):
                    bx = x0 + 0.55 + c_idx * 0.76 + (0.26 if r_idx % 2 else 0.0)
                    if bx > x1 - 0.45:
                        continue
                    if -2.05 < bx < -0.35 and 0.90 < bz < 2.20:
                        continue
                    sb.add_beveled_box(
                        parent, "mat_stone", (rng.uniform(0.50, 0.66), 0.14, rng.uniform(0.28, 0.35)),
                        cxf @ Matrix.Translation((bx, y1 + 0.04, bz)),
                        bevel=0.038, color=stone_block_color(rng, bz), jitter=0.012, seed=r_idx * 53 + c_idx,
                    )

    # --- Upper Floor: Warm Cream Plaster + Half-Timbering ---
    jetty = 0.10
    ux0, ux1 = x0 - jetty, x1 + jetty * 0.4
    uy0, uy1 = y0 - jetty, y1 + jetty
    u_len = ux1 - ux0
    u_dep = uy1 - uy0
    ucx = (ux0 + ux1) * 0.5

    def plaster_col(p):
        n = fbm3(p.x * 1.1, p.y * 1.1, p.z * 1.1, 2.3)
        c = lerp_col((0.89, 0.84, 0.74, 1.0), (1.0, 0.97, 0.90, 1.0), n * 0.5 + 0.5)
        return mul_col(c, 0.93 + 0.07 * smoothstep(2.6, 6.8, p.z))

    sb.add_beveled_box(
        parent, "mat_plaster", (u_len, u_dep, z_eave - z_ground_top + 0.15),
        cxf @ Matrix.Translation((ucx, 0.0, (z_ground_top + z_eave) * 0.5)),
        bevel=0.04, color_fn=plaster_col,
    )
    bm_p, col_p = sb.bucket(parent, "mat_plaster")
    tmp = bmesh.new()
    v_fl = tmp.verts.new((ux0, uy0, z_eave))
    v_bl = tmp.verts.new((ux0, uy1, z_eave))
    v_tl = tmp.verts.new((ux0, 0.0, z_ridge - 0.18))
    v_fr = tmp.verts.new((ux1, uy0, z_eave))
    v_br = tmp.verts.new((ux1, uy1, z_eave))
    v_tr = tmp.verts.new((ux1, 0.0, z_ridge - 0.18))
    tmp.faces.new((v_fl, v_tl, v_bl))
    tmp.faces.new((v_fr, v_br, v_tr))
    tmp.faces.new((v_fl, v_fr, v_tr, v_tl))
    tmp.faces.new((v_bl, v_tl, v_tr, v_br))
    tmp.faces.new((v_fl, v_bl, v_br, v_fr))
    bmesh.ops.transform(tmp, matrix=cxf, verts=tmp.verts[:])
    sb._merge_tmp(bm_p, col_p, tmp, (0.96, 0.93, 0.87, 1.0), plaster_col, smooth=False)

    # Half-Timbering Beams
    beam_d = 0.16
    beam_w = 0.17
    for bz in (z_ground_top + 0.06, z_eave - 0.06):
        sb.add_beveled_box(
            parent, "mat_timber", (beam_d, u_dep + 0.12, beam_w),
            cxf @ Matrix.Translation((ux0 - 0.04, 0.0, bz)),
            bevel=0.022, color=timber_color(rng, "dark"), jitter=0.006, seed=int(bz * 10),
        )
        for sy in (uy0 - 0.04, uy1 + 0.04):
            sb.add_beveled_box(
                parent, "mat_timber", (u_len + 0.12, beam_d, beam_w),
                cxf @ Matrix.Translation((ucx, sy, bz)),
                bevel=0.022, color=timber_color(rng, "dark"), jitter=0.006, seed=int(bz * 17),
            )

    for gy in [uy0, -1.78, -0.78, 0.78, 1.78, uy1]:
        sb.add_beveled_box(
            parent, "mat_timber", (beam_d, beam_w, z_eave - z_ground_top),
            cxf @ Matrix.Translation((ux0 - 0.04, gy, (z_ground_top + z_eave) * 0.5)),
            bevel=0.02, color=timber_color(rng, "dark"),
        )
    sb.add_beveled_box(
        parent, "mat_timber", (beam_d, u_dep, 0.14),
        cxf @ Matrix.Translation((ux0 - 0.04, 0.0, 3.68)),
        bevel=0.018, color=timber_color(rng, "dark"),
    )

    collar_z = 5.45
    collar_half_y = uy1 * (1.0 - (collar_z - z_eave) / (z_ridge - 0.18 - z_eave))
    sb.add_beveled_box(
        parent, "mat_timber", (beam_d, collar_half_y * 2.0 + 0.12, 0.16),
        cxf @ Matrix.Translation((ux0 - 0.04, 0.0, collar_z)),
        bevel=0.02, color=timber_color(rng, "dark"),
    )
    for py in (-0.68, 0.68):
        sb.add_beveled_box(
            parent, "mat_timber", (beam_d, 0.15, collar_z - z_eave),
            cxf @ Matrix.Translation((ux0 - 0.04, py, (z_eave + collar_z) * 0.5)),
            bevel=0.018, color=timber_color(rng, "dark"),
        )
    sb.add_beveled_box(
        parent, "mat_timber", (beam_d, 0.16, (z_ridge - 0.25) - collar_z),
        cxf @ Matrix.Translation((ux0 - 0.04, 0.0, (collar_z + z_ridge - 0.25) * 0.5)),
        bevel=0.018, color=timber_color(rng, "dark"),
    )
    for side in (-1.0, 1.0):
        p0 = cxf @ Vector((ux0 - 0.04, side * (uy1 - 0.25), z_eave + 0.04))
        p1 = cxf @ Vector((ux0 - 0.04, side * (uy1 * 0.56), z_eave + 0.68))
        p2 = cxf @ Vector((ux0 - 0.04, side * 0.72, collar_z - 0.05))
        sb.add_tube_along_points(parent, "mat_timber", [p0, p1, p2], [0.075, 0.072, 0.068], segs=6, color=timber_color(rng, "dark"))
        q0 = cxf @ Vector((ux0 - 0.04, side * (collar_half_y * 0.80), collar_z))
        q1 = cxf @ Vector((ux0 - 0.04, side * 0.08, z_ridge - 0.55))
        sb.add_tube_along_points(parent, "mat_timber", [q0, q1], [0.068, 0.065], segs=6, color=timber_color(rng, "dark"))
        r0 = cxf @ Vector((ux0 - 0.04, side * uy1, z_eave))
        r1 = cxf @ Vector((ux0 - 0.04, 0.0, z_ridge - 0.16))
        sb.add_tube_along_points(parent, "mat_timber", [r0, r1], [0.085, 0.085], segs=6, color=timber_color(rng, "dark"))

    # Front & back upper-story vertical studs (skipping directly below the front dormer window!)
    for bx in (-3.85, -2.55, -1.25, 0.95, 2.25):
        for sy in (uy0 - 0.04, uy1 + 0.04):
            sb.add_beveled_box(
                parent, "mat_timber", (0.16, beam_d, z_eave - z_ground_top),
                cxf @ Matrix.Translation((bx, sy, (z_ground_top + z_eave) * 0.5)),
                bevel=0.02, color=timber_color(rng, "dark"),
            )

    # --- Hero Feature: Thick Sculpted Golden Thatch Roof (stops cleanly at turret flank!) ---
    build_thatch_roof(sb, parent, cxf, ux0, x1 - 0.10, uy0, uy1, z_eave, z_ridge, rng)

    # --- Right Annex behind Turret (peeks out right of the round tower, matching concept!) ---
    ax0, ax1 = 3.10, 5.95
    ay0, ay1 = -0.35, 2.55
    acx = (ax0 + ax1) * 0.5
    acy = (ay0 + ay1) * 0.5
    az_wall = 3.15
    sb.add_beveled_box(
        parent, "mat_stone", (ax1 - ax0, ay1 - ay0, az_wall * 0.62),
        cxf @ Matrix.Translation((acx, acy, az_wall * 0.31)),
        bevel=0.05, color=(0.82, 0.77, 0.67, 1.0),
    )
    sb.add_beveled_box(
        parent, "mat_plaster", (ax1 - ax0 + 0.08, ay1 - ay0 + 0.08, az_wall * 0.44),
        cxf @ Matrix.Translation((acx, acy, az_wall * 0.80)),
        bevel=0.04, color_fn=plaster_col,
    )
    sb.add_beveled_box(
        parent, "mat_timber", (ax1 - ax0 + 0.16, ay1 - ay0 + 0.16, 0.15),
        cxf @ Matrix.Translation((acx, acy, az_wall * 0.62)),
        bevel=0.018, color=timber_color(rng, "dark"),
    )
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((5.00, ay0 - 0.05, 1.72)),
        width=0.72, height=1.05, arched=True, shutters=False, flower_box=False, rng=rng,
    )
    build_annex_thatch(sb, parent, cxf, ax0, ax1, ay0, ay1, az_wall, rng)

    # --- Stone Chimney with 2 Terracotta Chimney Pots ---
    ch_x, ch_y = -1.75, 0.25
    ch_base_z = 5.4
    ch_top_z = 9.05
    sb.add_beveled_box(
        parent, "mat_stone", (1.14, 0.94, ch_top_z - ch_base_z),
        cxf @ Matrix.Translation((ch_x, ch_y, (ch_base_z + ch_top_z) * 0.5)),
        bevel=0.045, color=(0.84, 0.78, 0.67, 1.0), jitter=0.016, seed=71,
    )
    for iz in range(5):
        cz = 6.80 + iz * 0.43
        sb.add_beveled_box(
            parent, "mat_stone", (1.20, 1.00, 0.34),
            cxf @ Matrix.Translation((ch_x, ch_y, cz)),
            bevel=0.04, color=stone_block_color(rng, 1.2), jitter=0.014, seed=80 + iz,
        )
    sb.add_beveled_box(
        parent, "mat_stone", (1.38, 1.16, 0.24),
        cxf @ Matrix.Translation((ch_x, ch_y, ch_top_z + 0.06)),
        bevel=0.045, color=stone_block_color(rng, 1.5),
    )
    for px in (-0.26, 0.26):
        sb.add_cylinder(
            parent, "mat_terracotta", 0.16, 0.13, 0.60, 10,
            cxf @ Matrix.Translation((ch_x + px, ch_y, ch_top_z + 0.44)),
            color=(0.95, 0.86, 0.76, 1.0), bevel_caps=0.015,
        )
        sb.add_cylinder(
            parent, "mat_terracotta", 0.168, 0.168, 0.08, 10,
            cxf @ Matrix.Translation((ch_x + px, ch_y, ch_top_z + 0.72)),
            color=(0.88, 0.76, 0.68, 1.0), bevel_caps=0.015,
        )

    # --- Cottage Windows & Flower Boxes ---
    left_face_rot = Matrix.Rotation(math.radians(-90.0), 4, "Z")
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((x0 - 0.08, 0.0, 1.55)) @ left_face_rot,
        width=1.55, height=1.08, arched=False, shutters=True, flower_box=True, rng=rng,
    )
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((ux0 - 0.06, 0.0, 4.30)) @ left_face_rot,
        width=1.18, height=1.02, arched=False, shutters=False, flower_box=True, rng=rng,
    )
    # Front upper dormer window: clean, fully visible under the eyebrow thatch arch!
    dormer_x = -0.15
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((dormer_x, uy0 - 0.14, 4.58)),
        width=1.12, height=0.96, arched=True, shutters=False, flower_box=False, rng=rng,
    )
    sb.add_beveled_box(
        parent, "mat_plaster", (1.30, 0.88, 1.12),
        cxf @ Matrix.Translation((dormer_x, uy0 + 0.28, 4.58)),
        bevel=0.04, color_fn=plaster_col,
    )
    back_face_rot = Matrix.Rotation(math.radians(180.0), 4, "Z")
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((-1.2, y1 + 0.08, 1.55)) @ back_face_rot,
        width=1.25, height=1.00, arched=False, shutters=True, flower_box=False, rng=rng,
    )

    # --- Front Porch, Arched Door, Bench, Steps & Lush Climbing Roses ---
    build_cottage_porch(sb, parent, cxf, y0, rng)

    # --- Lush Cottage Garden Beds ---
    garden_spots = [
        (x0 - 0.58, -1.75, 0.68, False, 14),
        (x0 - 0.45, -2.62, 0.64, False, 12),
        (x0 + 0.55, y0 - 0.62, 0.68, True, 16),   # lush purple lavender bed left of porch!
        (x0 + 1.48, y0 - 0.68, 0.62, False, 14),  # cottage roses right beside porch steps!
        (x0 - 0.72, 1.55, 0.76, False, 8),
        (x0 - 0.60, 2.60, 0.84, False, 6),
    ]
    for gx, gy, grad, is_lav, nfl in garden_spots:
        gp = cxf @ Vector((gx, gy, 0.0))
        gp.z = terrain_z(gp.x, gp.y)
        add_flower_bush(sb, parent, gp, grad, rng, n_flowers=nfl, lavender=is_lav)


def build_thatch_roof(sb: SceneBuilder, parent: str, cxf: Matrix, ux0, ux1_end, uy0, uy1, z_eave, z_ridge, rng: random.Random):
    """Plush sculpted English thatch roof with deep golden fibrous ribs, scalloped eave tufts,
    generous eyebrow arch over the dormer, and bound straw ridge roll with hazel spars!
    """
    bm, col_layer = sb.bucket(parent, "mat_thatch")
    tmp = bmesh.new()

    x_start = ux0 - 0.74
    x_end = ux1_end  # tucks cleanly into the left flank of the round turret (zero front clipping!)
    half_y_eave = abs(uy0) + 0.72
    thick = 0.64

    nx = 54
    nu = 28
    dormer_x = -0.15

    def roof_surface(u_slope: float, x: float, outer: bool) -> Vector:
        s = abs(u_slope)
        sign_y = -1.0 if u_slope < 0.0 else 1.0

        y = sign_y * (s * half_y_eave)
        z = z_ridge - (s ** 1.15) * (z_ridge - (z_eave - 0.56))

        tx = (x - x_start) / max(0.01, x_end - x_start)
        sag = -0.16 * math.sin(tx * math.pi) * (1.0 - s * 0.45)
        z += sag

        ridge_round = 0.25 * math.exp(-((s / 0.14) ** 2))
        z += ridge_round if outer else -0.08

        # Pronounced cozy EYEBROW arch cleanly lifting over the front dormer window!
        if u_slope < 0.0:
            dx = (x - dormer_x) / 1.12
            eyebrow_x = math.exp(-(dx * dx))
            eyebrow_s = smoothstep(0.28, 0.95, s)
            z += 1.08 * eyebrow_x * eyebrow_s
            y -= 0.26 * eyebrow_x * smoothstep(0.42, 1.0, s)

        # Wavy scalloped straw eaves + sculpted thatch bundles running down the slope
        wave = 0.10 * math.sin(x * 1.65 + 0.5) * smoothstep(0.55, 1.0, s)
        z += wave

        if outer:
            fiber = (
                0.085 * math.sin(x * 9.5 + fbm2(x * 1.4, s * 3.2, 2.1) * 2.8) * smoothstep(0.04, 0.35, s)
                + 0.060 * math.sin(s * 24.0 + math.sin(x * 2.4) * 0.9) * smoothstep(0.18, 0.96, s)
            )
            nz = 0.74
            ny = sign_y * 0.67
            eave_curl = smoothstep(0.82, 1.0, s)
            y += ny * (thick + fiber) - sign_y * 0.15 * (eave_curl ** 2)
            z += nz * (thick + fiber) - 0.18 * (eave_curl ** 2)
            verge_l = smoothstep(0.11, 0.0, tx)
            z -= 0.20 * (verge_l ** 2)
            x_out = x - 0.12 * verge_l * (1.0 - verge_l)
        else:
            y = y * 0.97
            z = z - 0.04
            x_out = x

        # Clean architectural wrap around the round stone turret cylinder (zero overhang across front of turret!)
        tur_cx, tur_cy = TURRET_LOCAL.x, TURRET_LOCAL.y
        tur_r = 1.72
        if y < tur_cy + tur_r:
            dy_clamped = max(0.0, y - tur_cy)  # for front eave (y <= tur_cy), stop cleanly at left tangent of turret!
            x_clip = tur_cx - math.sqrt(max(0.0, tur_r * tur_r - dy_clamped * dy_clamped)) + 0.28
            if x_out > x_clip:
                x_out = x_clip
        return Vector((x_out, y, z))

    outer_grid, inner_grid = [], []
    for ix in range(nx + 1):
        tx = ix / nx
        x = x_start + tx * (x_end - x_start)
        row_o, row_i = [], []
        for iu in range(nu + 1):
            u = -1.0 + 2.0 * (iu / nu)
            row_o.append(tmp.verts.new(roof_surface(u, x, True)))
            row_i.append(tmp.verts.new(roof_surface(u, x, False)))
        outer_grid.append(row_o)
        inner_grid.append(row_i)

    for ix in range(nx):
        for iu in range(nu):
            tmp.faces.new((outer_grid[ix][iu], outer_grid[ix + 1][iu], outer_grid[ix + 1][iu + 1], outer_grid[ix][iu + 1]))
            tmp.faces.new((inner_grid[ix][iu], inner_grid[ix][iu + 1], inner_grid[ix + 1][iu + 1], inner_grid[ix + 1][iu]))

    for iu_end, flip in ((0, False), (nu, True)):
        mid_ring = []
        for ix in range(nx + 1):
            po = outer_grid[ix][iu_end].co
            pi = inner_grid[ix][iu_end].co
            out_dir = Vector((0.0, -1.0 if iu_end == 0 else 1.0, -0.35)).normalized()
            pm = (po + pi) * 0.5 + out_dir * 0.22
            mid_ring.append(tmp.verts.new(pm))
        for ix in range(nx):
            o0, o1 = outer_grid[ix][iu_end], outer_grid[ix + 1][iu_end]
            m0, m1 = mid_ring[ix], mid_ring[ix + 1]
            i0, i1 = inner_grid[ix][iu_end], inner_grid[ix + 1][iu_end]
            if not flip:
                tmp.faces.new((o0, m0, m1, o1))
                tmp.faces.new((m0, i0, i1, m1))
            else:
                tmp.faces.new((o0, o1, m1, m0))
                tmp.faces.new((m0, m1, i1, i0))

    for ix_end, sign_x in ((0, -1.0), (nx, 1.0)):
        mid_ring = []
        for iu in range(nu + 1):
            po = outer_grid[ix_end][iu].co
            pi = inner_grid[ix_end][iu].co
            pm = (po + pi) * 0.5 + Vector((sign_x * 0.22, 0.0, 0.05))
            mid_ring.append(tmp.verts.new(pm))
        for iu in range(nu):
            o0, o1 = outer_grid[ix_end][iu], outer_grid[ix_end][iu + 1]
            m0, m1 = mid_ring[iu], mid_ring[iu + 1]
            i0, i1 = inner_grid[ix_end][iu], inner_grid[ix_end][iu + 1]
            if sign_x < 0:
                tmp.faces.new((o0, o1, m1, m0))
                tmp.faces.new((m0, m1, i1, i0))
            else:
                tmp.faces.new((o0, m0, m1, o1))
                tmp.faces.new((m0, i0, i1, m1))

    # Rich painterly golden-ochre to deep honey-umber straw vertex variation (non-directional!)
    straw_light = (1.00, 0.94, 0.74, 1.0)
    straw_mid = (0.84, 0.71, 0.46, 1.0)
    straw_deep = (0.52, 0.40, 0.24, 1.0)

    def thatch_col(p_world):
        lp = cxf.inverted() @ p_world
        h_t = smoothstep(z_eave - 0.55, z_ridge + 0.85, lp.z)
        fiber_n = math.sin(lp.x * 9.5 + fbm2(lp.x * 1.5, lp.y * 1.5, 5.2) * 3.0) * 0.5 + 0.5
        grain = fbm3(lp.x * 2.4, lp.y * 2.4, lp.z * 2.4, 8.4) * 0.5 + 0.5
        t = max(0.0, min(1.0, 0.16 + h_t * 0.56 + (fiber_n - 0.5) * 0.30 + (grain - 0.5) * 0.18))
        if t < 0.5:
            return lerp_col(straw_deep, straw_mid, t * 2.0)
        return lerp_col(straw_mid, straw_light, (t - 0.5) * 2.0)

    bmesh.ops.transform(tmp, matrix=cxf, verts=tmp.verts[:])
    sb._merge_tmp(bm, col_layer, tmp, straw_mid, thatch_col, smooth=True)

    # Bound straw ridge roll along the crown + traditional English hazel cross-spars!
    ridge_pts, ridge_rads = [], []
    for i in range(19):
        tx = i / 18.0
        x = x_start + 0.12 + tx * (x_end - x_start - 0.22)
        sag = -0.16 * math.sin(tx * math.pi)
        ridge_pts.append(cxf @ Vector((x, 0.0, z_ridge + 0.72 + sag)))
        ridge_rads.append(0.34 + 0.045 * math.sin(i * 2.1))
    sb.add_tube_along_points(parent, "mat_thatch", ridge_pts, ridge_rads, segs=10, color_fn=thatch_col)

    # Subtle traditional hazel ridge ties strapping the straw crest
    for i in range(1, 17, 2):
        tx = i / 18.0
        x = x_start + 0.12 + tx * (x_end - x_start - 0.22)
        sag = -0.16 * math.sin(tx * math.pi)
        z_top = z_ridge + 1.04 + sag
        spar = [
            cxf @ Vector((x, -0.48, z_top - 0.42)),
            cxf @ Vector((x, -0.24, z_top - 0.06)),
            cxf @ Vector((x, 0.0, z_top + 0.03)),
            cxf @ Vector((x, 0.24, z_top - 0.06)),
            cxf @ Vector((x, 0.48, z_top - 0.42)),
        ]
        sb.add_tube_along_points(parent, "mat_timber", spar, 0.032, segs=5, color=timber_color(rng, "frame"))


def build_annex_thatch(sb: SceneBuilder, parent: str, cxf: Matrix, ax0, ax1, ay0, ay1, az_wall, rng: random.Random):
    cx = (ax0 + ax1) * 0.5 - 0.10
    cy = (ay0 + ay1) * 0.5
    rx = (ax1 - ax0) * 0.68
    ry = (ay1 - ay0) * 0.72
    rz = 2.05

    def annex_col(p_world):
        lp = cxf.inverted() @ p_world
        t = smoothstep(az_wall - 0.4, az_wall + rz, lp.z)
        n = fbm3(lp.x * 2.5, lp.y * 2.5, lp.z * 2.5, 4.4) * 0.16
        return lerp_col((0.58, 0.45, 0.28, 1.0), (0.98, 0.90, 0.70, 1.0), max(0.0, min(1.0, t + n)))

    sb.add_organic_blob(
        parent, "mat_thatch", (rx, ry, rz),
        cxf @ Matrix.Translation((cx, cy, az_wall + 0.15)),
        subdivisions=3, noise_amp=0.075, noise_freq=3.4, seed=29.1,
        color_fn=annex_col, flatten_bottom=0.88,
    )


def build_cottage_porch(sb: SceneBuilder, parent: str, cxf: Matrix, y0: float, rng: random.Random):
    px0, px1 = -2.05, 1.25
    pcx = (px0 + px1) * 0.5
    pw = px1 - px0
    py_front = y0 - 1.88
    p_dep = y0 - py_front

    # Raised stone porch floor & 2 broad bevelled entrance steps
    sb.add_beveled_box(
        parent, "mat_stone", (pw + 0.25, p_dep + 0.15, 0.32),
        cxf @ Matrix.Translation((pcx, (y0 + py_front) * 0.5, 0.16)),
        bevel=0.04, color=stone_block_color(rng, 0.2),
    )
    for ist in range(2):
        sw = 1.72 + ist * 0.28
        sy = py_front - 0.28 - ist * 0.34
        sz = 0.22 - ist * 0.10
        sb.add_beveled_box(
            parent, "mat_stone", (sw, 0.40, sz + 0.08),
            cxf @ Matrix.Translation((-0.45, sy, sz * 0.5)),
            bevel=0.038, color=stone_block_color(rng, sz), jitter=0.012, seed=40 + ist,
        )

    # Low wooden porch rails & right-side wooden bench
    sb.add_beveled_box(
        parent, "mat_timber", (0.14, p_dep * 0.85, 0.78),
        cxf @ Matrix.Translation((px0 + 0.08, (y0 + py_front) * 0.5, 0.68)),
        bevel=0.02, color=timber_color(rng, "warm"),
    )
    sb.add_beveled_box(
        parent, "mat_timber", (1.25, 0.12, 0.72),
        cxf @ Matrix.Translation((px1 - 0.62, py_front + 0.06, 0.66)),
        bevel=0.018, color=timber_color(rng, "warm"),
    )
    sb.add_beveled_box(
        parent, "mat_timber", (1.10, 0.44, 0.08),
        cxf @ Matrix.Translation((px1 - 0.65, y0 - 0.34, 0.66)),
        bevel=0.018, color=timber_color(rng, "warm"),
    )
    for leg_x in (px1 - 1.05, px1 - 0.25):
        sb.add_beveled_box(
            parent, "mat_timber", (0.09, 0.36, 0.44),
            cxf @ Matrix.Translation((leg_x, y0 - 0.34, 0.44)),
            bevel=0.014, color=timber_color(rng, "dark"),
        )

    eave_z = 2.48
    post_xs = [px0 + 0.08, 0.10, px1 - 0.08]
    for idx, pos_x in enumerate(post_xs):
        sb.add_beveled_box(
            parent, "mat_timber", (0.17, 0.17, eave_z - 0.24),
            cxf @ Matrix.Translation((pos_x, py_front + 0.08, 0.24 + (eave_z - 0.24) * 0.5)),
            bevel=0.024, color=timber_color(rng, "dark"), jitter=0.008, seed=idx * 17,
        )
        for sx in (-1.0, 1.0):
            if (idx == 0 and sx < 0) or (idx == 2 and sx > 0):
                continue
            b0 = cxf @ Vector((pos_x, py_front + 0.08, eave_z - 0.56))
            b1 = cxf @ Vector((pos_x + sx * 0.22, py_front + 0.08, eave_z - 0.24))
            b2 = cxf @ Vector((pos_x + sx * 0.48, py_front + 0.08, eave_z - 0.05))
            sb.add_tube_along_points(parent, "mat_timber", [b0, b1, b2], [0.055, 0.052, 0.050], segs=6, color=timber_color(rng, "dark"))

    sb.add_beveled_box(
        parent, "mat_timber", (pw + 0.22, 0.18, 0.18),
        cxf @ Matrix.Translation((pcx, py_front + 0.08, eave_z)),
        bevel=0.022, color=timber_color(rng, "dark"),
    )

    # Sloped porch lean-to shingle roof
    wall_roof_z = 3.52
    front_roof_z = 2.40
    slope_dy = (y0 + 0.10) - (py_front - 0.36)
    slope_dz = wall_roof_z - front_roof_z
    slope_len = math.hypot(slope_dy, slope_dz)
    slope_pitch = math.atan2(slope_dz, slope_dy)
    roof_mid_y = (y0 + 0.10 + py_front - 0.36) * 0.5
    roof_mid_z = (wall_roof_z + front_roof_z) * 0.5
    roof_xf = cxf @ Matrix.Translation((pcx, roof_mid_y, roof_mid_z)) @ Matrix.Rotation(slope_pitch, 4, "X")

    sb.add_beveled_box(
        parent, "mat_timber", (pw + 0.54, slope_len, 0.11),
        roof_xf @ Matrix.Translation((0.0, 0.0, -0.02)),
        bevel=0.02, color=timber_color(rng, "dark"),
    )
    n_rows = 7
    row_step = slope_len / n_rows
    for r in range(n_rows):
        ry = -slope_len * 0.5 + (r + 0.5) * row_step
        n_sh = 13
        sw = (pw + 0.56) / n_sh
        for c in range(n_sh):
            rx = -(pw + 0.56) * 0.5 + (c + 0.5) * sw
            sb.add_beveled_box(
                parent, "mat_shingles", (sw * 0.94, row_step * 1.18, 0.055),
                roof_xf @ Matrix.Translation((rx, ry, 0.065 + (r % 2) * 0.008)) @ Matrix.Rotation(math.radians(-4.0), 4, "X"),
                bevel=0.012, color=shingle_color(rng),
            )

    # Arched Oak Front Door + Stone Arch Surround
    door_cx = -0.62
    door_w = 1.12
    door_h = 2.08
    arch_r = door_w * 0.5
    rect_h = door_h - arch_r
    for k in range(9):
        ang = math.pi * (k / 8.0)
        sx = door_cx + math.cos(ang) * (arch_r + 0.10)
        sz = 0.28 + rect_h + math.sin(ang) * (arch_r + 0.10)
        sb.add_beveled_box(
            parent, "mat_stone", (0.24, 0.24, 0.22),
            cxf @ Matrix.Translation((sx, y0 - 0.06, sz)) @ Matrix.Rotation(ang - math.pi * 0.5, 4, "Y"),
            bevel=0.032, color=stone_block_color(rng, sz),
        )
    n_pl = 5
    pl_w = door_w / n_pl
    for ip in range(n_pl):
        px = door_cx - door_w * 0.5 + (ip + 0.5) * pl_w
        dx = px - door_cx
        ph = rect_h + math.sqrt(max(0.0, arch_r * arch_r - dx * dx))
        sb.add_beveled_box(
            parent, "mat_timber", (pl_w - 0.01, 0.09, ph),
            cxf @ Matrix.Translation((px, y0 - 0.05, 0.28 + ph * 0.5)),
            bevel=0.012, color=timber_color(rng, "warm"),
        )
    for hz in (0.76, 1.54):
        sb.add_beveled_box(
            parent, "mat_iron", (0.48, 0.03, 0.055),
            cxf @ Matrix.Translation((door_cx - door_w * 0.28, y0 - 0.105, hz)),
            bevel=0.006, color=(0.74, 0.76, 0.80, 1.0),
        )
    sb.add_cylinder(
        parent, "mat_iron", 0.06, 0.06, 0.035, 10,
        cxf @ Matrix.Translation((door_cx + door_w * 0.34, y0 - 0.115, 1.18)) @ Matrix.Rotation(math.pi * 0.5, 4, "X"),
        color=(0.75, 0.77, 0.80, 1.0),
    )

    # Small arched porch window right of door (set cleanly proud of stone wall — zero clipping!)
    add_leaded_window(
        sb, parent,
        cxf @ Matrix.Translation((0.64, y0 - 0.09, 1.58)),
        width=0.68, height=0.96, arched=True, shutters=False, flower_box=False, rng=rng,
    )

    # Hanging Porch Lantern (mat_lantern_glass)
    lan_world = cxf @ Vector((0.10, py_front + 0.04, 2.24))
    hang_dir = (cxf.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
    add_lantern(sb, parent, lan_world, hang_dir, bracket_len=0.34)

    # Lush Climbing Rose Garland spiraling up the left porch post & cascading cleanly along front fascia!
    vine_pts = [
        cxf @ Vector((px0 - 0.06, py_front + 0.06, 0.05)),
        cxf @ Vector((px0 + 0.14, py_front - 0.06, 0.62)),
        cxf @ Vector((px0 - 0.06, py_front + 0.04, 1.28)),
        cxf @ Vector((px0 + 0.13, py_front - 0.08, 1.94)),
        cxf @ Vector((px0 + 0.10, py_front - 0.18, 2.38)),
        cxf @ Vector((px0 + 0.65, py_front - 0.24, 2.40)),
        cxf @ Vector((px0 + 1.28, py_front - 0.24, 2.37)),
        cxf @ Vector((px0 + 1.82, py_front - 0.20, 2.39)),
    ]
    sb.add_tube_along_points(parent, "mat_bark", vine_pts, [0.044, 0.036, 0.032, 0.030, 0.028, 0.024, 0.020, 0.016], segs=6, color=(0.48, 0.56, 0.36, 1.0))
    rose_cols = [hex_lin("#F592A8"), hex_lin("#FCECD5"), hex_lin("#E86A88"), hex_lin("#FABBC8")]
    for i in range(len(vine_pts) - 1):
        a, b = vine_pts[i], vine_pts[i + 1]
        for sub in range(4):
            p = a.lerp(b, (sub + 0.5) / 4.0) + Vector((rng.uniform(-0.11, 0.11), rng.uniform(-0.11, 0.11), rng.uniform(-0.08, 0.07)))
            r = rng.uniform(0.11, 0.19)
            sb.add_organic_blob(
                parent, "mat_foliage", (r, r, r * 0.85),
                Matrix.Translation(p), subdivisions=2, noise_amp=0.22, seed=i * 17 + sub,
                color=lerp_col(hex_lin("#467834"), hex_lin("#88B44B"), rng.uniform(0.2, 0.95)),
            )
            if rng.random() < 0.86:
                fr = rng.uniform(0.052, 0.082)
                fp = p + (cxf.to_3x3() @ Vector((rng.uniform(-0.08, 0.08), -r * 0.84, rng.uniform(-0.06, 0.06))))
                sb.add_organic_blob(
                    parent, "mat_flowers", (fr, fr, fr * 0.80),
                    Matrix.Translation(fp), subdivisions=2, noise_amp=0.18, seed=i * 23 + sub,
                    color=rose_cols[rng.randrange(len(rose_cols))],
                )


# ---------------------------------------------------------------------------
# 4. Wardrobe Tower: Round Stone Turret with Pointed Slate Roof (place_wardrobe)
# ---------------------------------------------------------------------------

TURRET_LOCAL = Vector((3.45, -1.55, 0.0))


def build_wardrobe_turret(sb: SceneBuilder):
    parent = "place_wardrobe"
    rng = random.Random(404)
    cxf = cottage_xform()

    # Proudly positioned at front-right corner of cottage (zero thatch clipping on front face!)
    t_pos = cxf @ TURRET_LOCAL
    t_pos.z = terrain_z(t_pos.x, t_pos.y)
    txf = Matrix.Translation(t_pos) @ Matrix.Rotation(COTTAGE_YAW, 4, "Z")

    r_bot = 1.74
    r_top = 1.64
    h_tower = 7.55

    # Warm limestone drum core
    sb.add_cylinder(
        parent, "mat_stone", r_bot, r_top, h_tower, 28,
        txf @ Matrix.Translation((0.0, 0.0, h_tower * 0.5)),
        color_fn=lambda p: lerp_col(
            (0.75, 0.70, 0.61, 1.0), (0.91, 0.85, 0.74, 1.0),
            smoothstep(0.0, h_tower, p.z) * 0.72 + (fbm3(p.x * 1.4, p.y * 1.4, p.z * 1.4, 3.3) * 0.5 + 0.5) * 0.28,
        ),
    )
    sb.add_cylinder(
        parent, "mat_stone", r_bot + 0.14, r_bot + 0.05, 0.62, 24,
        txf @ Matrix.Translation((0.0, 0.0, 0.30)),
        color=(0.74, 0.70, 0.61, 1.0), bevel_caps=0.05,
    )
    sb.add_cylinder(
        parent, "mat_stone", r_top + 0.04, r_top + 0.19, 0.34, 24,
        txf @ Matrix.Translation((0.0, 0.0, h_tower - 0.12)),
        color=(0.82, 0.77, 0.67, 1.0), bevel_caps=0.04,
    )

    # Tactile sculpted irregular limestone blocks wrapping the drum
    n_courses = 16
    course_h = (h_tower - 0.95) / n_courses
    for ic in range(n_courses):
        cz = 0.62 + (ic + 0.5) * course_h
        r_curr = r_bot + (r_top - r_bot) * (cz / h_tower)
        n_blocks = 14
        phase = 0.5 if ic % 2 else 0.0
        for ib in range(n_blocks):
            ang = (2.0 * math.pi * (ib + phase)) / n_blocks
            if 5.75 < cz < 7.05 and any(abs((ang - wa + math.pi) % (2 * math.pi) - math.pi) < 0.42 for wa in (-2.05, -0.75, 0.85, 2.35)):
                continue
            if 3.65 < cz < 5.15 and abs((ang - (-0.82) + math.pi) % (2 * math.pi) - math.pi) < 0.36:
                continue
            if rng.random() < 0.22:
                continue
            arc_w = (2.0 * math.pi * r_curr / n_blocks) * rng.uniform(0.84, 0.96)
            bh = course_h * rng.uniform(0.84, 0.96)
            bx = math.cos(ang) * (r_curr - 0.01)
            by = math.sin(ang) * (r_curr - 0.01)
            bxf = txf @ Matrix.Translation((bx, by, cz)) @ Matrix.Rotation(ang + math.pi * 0.5, 4, "Z")
            sb.add_beveled_box(
                parent, "mat_stone", (arc_w, 0.14, bh), bxf,
                bevel=0.035, color=stone_block_color(rng, cz), jitter=0.010, seed=ic * 23 + ib,
            )

    def add_turret_window(angle_rad: float, z_mid: float, w: float, h: float):
        r_curr = r_bot + (r_top - r_bot) * (z_mid / h_tower)
        wx = math.cos(angle_rad) * (r_curr + 0.04)
        wy = math.sin(angle_rad) * (r_curr + 0.04)
        wxf = txf @ Matrix.Translation((wx, wy, z_mid)) @ Matrix.Rotation(angle_rad + math.pi * 0.5, 4, "Z")
        add_leaded_window(sb, parent, wxf, width=w, height=h, arched=True, shutters=False, flower_box=False, rng=rng)
        arch_r = w * 0.5 + 0.08
        cz_rel = h * 0.5 - w * 0.5
        for k in range(5):
            a = math.pi * (k / 4.0)
            sb.add_beveled_box(
                parent, "mat_stone", (0.19, 0.18, 0.16),
                wxf @ Matrix.Translation((math.cos(a) * arch_r, -0.05, cz_rel + math.sin(a) * arch_r)) @ Matrix.Rotation(a - math.pi * 0.5, 4, "Y"),
                bevel=0.026, color=stone_block_color(rng, z_mid),
            )
        sb.add_beveled_box(
            parent, "mat_stone", (w + 0.24, 0.26, 0.12),
            wxf @ Matrix.Translation((0.0, -0.09, -h * 0.5 - 0.05)),
            bevel=0.025, color=stone_block_color(rng, z_mid),
        )

    for wang in (-2.05, -0.75, 0.85, 2.35):
        add_turret_window(wang, 6.40, 0.64, 0.98)
    add_turret_window(-0.82, 4.40, 0.56, 1.28)

    # --- Pointed Conical Slate Roof with Layered 3D Overlapping Slate Shingle Courses! ---
    roof_z0 = h_tower - 0.02
    roof_h = 4.25
    r_eave = 2.22

    # Inner dark slate cone core (guarantees zero light gaps)
    bm_s, col_s = sb.bucket(parent, "mat_slate")
    tmp = bmesh.new()
    n_rings_core = 12
    n_segs = 28
    ring_verts = []
    for ir in range(n_rings_core):
        t = ir / float(n_rings_core)
        rad = (r_eave - 0.06) * ((1.0 - t) ** 1.14)
        z = roof_z0 + roof_h * t
        ring_verts.append([tmp.verts.new((math.cos(2.0 * math.pi * k / n_segs) * rad, math.sin(2.0 * math.pi * k / n_segs) * rad, z)) for k in range(n_segs)])
    apex = tmp.verts.new((0.0, 0.0, roof_z0 + roof_h))
    under_ring = [tmp.verts.new((math.cos(2.0 * math.pi * k / n_segs) * (r_top - 0.05), math.sin(2.0 * math.pi * k / n_segs) * (r_top - 0.05), roof_z0 - 0.04)) for k in range(n_segs)]
    for k in range(n_segs):
        kn = (k + 1) % n_segs
        tmp.faces.new((under_ring[k], ring_verts[0][k], ring_verts[0][kn], under_ring[kn]))
    for ir in range(n_rings_core - 1):
        for k in range(n_segs):
            kn = (k + 1) % n_segs
            tmp.faces.new((ring_verts[ir][k], ring_verts[ir][kn], ring_verts[ir + 1][kn], ring_verts[ir + 1][k]))
    for k in range(n_segs):
        kn = (k + 1) % n_segs
        tmp.faces.new((ring_verts[-1][k], ring_verts[-1][kn], apex))
    bmesh.ops.transform(tmp, matrix=txf, verts=tmp.verts[:])
    sb._merge_tmp(bm_s, col_s, tmp, (0.64, 0.72, 0.82, 1.0), None, smooth=True)

    # 11 overlapping concentric courses of individual sculpted slate shingles!
    n_courses_slate = 11
    slate_pal = [
        (0.86, 0.91, 0.98, 1.0),
        (0.74, 0.81, 0.90, 1.0),
        (0.94, 0.97, 1.00, 1.0),
        (0.66, 0.74, 0.84, 1.0),
    ]
    for ic in range(n_courses_slate):
        t0 = ic / float(n_courses_slate + 0.5)
        t1 = (ic + 1.15) / float(n_courses_slate + 0.5)
        t_mid = (t0 + t1) * 0.5
        r0 = r_eave * ((1.0 - t0) ** 1.14) + 0.025
        r1 = r_eave * ((1.0 - t1) ** 1.14)
        z0 = roof_z0 + roof_h * t0
        z1 = roof_z0 + roof_h * t1
        r_mid = (r0 + r1) * 0.5
        z_mid = (z0 + z1) * 0.5
        sl_len = math.hypot(r0 - r1, z1 - z0)
        slope_ang = math.atan2(r0 - r1, z1 - z0)
        n_tiles = max(8, int(round((2.0 * math.pi * r_mid) / 0.42)))
        tile_w = (2.0 * math.pi * r_mid / n_tiles) * 0.94
        phase = 0.5 if (ic % 2) else 0.0
        for it in range(n_tiles):
            ang = (2.0 * math.pi * (it + phase)) / n_tiles
            tx_loc = math.cos(ang) * r_mid
            ty_loc = math.sin(ang) * r_mid
            sh_xf = (
                txf
                @ Matrix.Translation((tx_loc, ty_loc, z_mid))
                @ Matrix.Rotation(ang + math.pi * 0.5, 4, "Z")
                @ Matrix.Rotation(-slope_ang - math.radians(2.5), 4, "X")
            )
            sc = mul_col(slate_pal[rng.randrange(len(slate_pal))], 0.84 + 0.16 * t_mid)
            sb.add_beveled_box(
                parent, "mat_slate", (tile_w, 0.055, sl_len), sh_xf,
                bevel=0.010, color=sc, smooth=False,
            )

    # Dark iron eave drip collar + slender turret spire finial
    sb.add_cylinder(
        parent, "mat_iron", r_eave + 0.04, r_eave - 0.04, 0.11, 28,
        txf @ Matrix.Translation((0.0, 0.0, roof_z0 + 0.02)),
        color=(0.74, 0.78, 0.84, 1.0), bevel_caps=0.02,
    )
    fin_z = roof_z0 + roof_h
    sb.add_organic_blob(
        parent, "mat_iron", (0.12, 0.12, 0.12),
        txf @ Matrix.Translation((0.0, 0.0, fin_z + 0.06)),
        subdivisions=2, noise_amp=0.0, color=(0.78, 0.82, 0.88, 1.0),
    )
    sb.add_cylinder(
        parent, "mat_iron", 0.072, 0.010, 0.98, 10,
        txf @ Matrix.Translation((0.0, 0.0, fin_z + 0.54)),
        color=(0.76, 0.80, 0.86, 1.0),
    )


# ---------------------------------------------------------------------------
# 5. Standing Oval Mirror (place_mirror) — True Twist-Free Carved Oval Frame!
# ---------------------------------------------------------------------------

def add_oval_ring_lathe(
    sb: SceneBuilder,
    parent: str,
    mat: str,
    xform: Matrix,
    rx: float,
    rz: float,
    prof_r_radial: float,
    prof_r_depth: float,
    segs_ring: int = 32,
    segs_prof: int = 10,
    color=(0.85, 0.80, 0.72, 1.0),
):
    """Build a perfectly smooth, twist-free closed oval torus/molding in local XZ (facing -Y)."""
    bm, col_layer = sb.bucket(parent, mat)
    tmp = bmesh.new()
    rings = []
    for i in range(segs_ring):
        a = (2.0 * math.pi * i) / segs_ring
        ca, sa = math.cos(a), math.sin(a)
        center = Vector((ca * rx, 0.0, sa * rz))
        # Exact outward normal in XZ plane (perpendicular to tangent (-rx*sa, 0, rz*ca))
        out_n = Vector((rz * ca, 0.0, rx * sa)).normalized()
        y_ax = Vector((0.0, 1.0, 0.0))
        ring = []
        for j in range(segs_prof):
            b = (2.0 * math.pi * j) / segs_prof
            # Soft bevelled molding profile
            co = center + out_n * (math.cos(b) * prof_r_radial) + y_ax * (math.sin(b) * prof_r_depth)
            ring.append(tmp.verts.new(co))
        rings.append(ring)

    for i in range(segs_ring):
        inext = (i + 1) % segs_ring
        r0, r1 = rings[i], rings[inext]
        for j in range(segs_prof):
            jn = (j + 1) % segs_prof
            tmp.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    bmesh.ops.transform(tmp, matrix=xform, verts=tmp.verts[:])
    sb._merge_tmp(bm, col_layer, tmp, color, None, smooth=True)


def build_mirror(sb: SceneBuilder):
    parent = "place_mirror"
    rng = random.Random(505)

    m_pos = Vector((2.95, 0.65, terrain_z(2.95, 0.65)))
    m_yaw = math.radians(-18.0)
    mxf = Matrix.Translation(m_pos) @ Matrix.Rotation(m_yaw, 4, "Z")

    rx = 0.56
    rz = 1.06
    center_z = 1.48
    tilt = math.radians(-8.0)
    frame_xf = mxf @ Matrix.Translation((0.0, 0.0, center_z)) @ Matrix.Rotation(tilt, 4, "X")

    # Silky smooth, zero-twist carved oval wood outer frame + inner gilt trim bead!
    add_oval_ring_lathe(
        sb, parent, "mat_timber", frame_xf, rx, rz,
        prof_r_radial=0.088, prof_r_depth=0.068, segs_ring=36, segs_prof=10,
        color=timber_color(rng, "warm"),
    )
    add_oval_ring_lathe(
        sb, parent, "mat_timber", frame_xf @ Matrix.Translation((0.0, -0.032, 0.0)),
        rx - 0.072, rz - 0.072,
        prof_r_radial=0.028, prof_r_depth=0.024, segs_ring=32, segs_prof=8,
        color=(0.98, 0.88, 0.64, 1.0),
    )
    # Carved wooden crown crest at top of oval frame
    sb.add_organic_blob(
        parent, "mat_timber", (0.16, 0.055, 0.11),
        frame_xf @ Matrix.Translation((0.0, 0.0, rz + 0.10)),
        subdivisions=2, noise_amp=0.08, seed=5.5, color=timber_color(rng, "warm"),
    )
    for sx in (-0.14, 0.14):
        sb.add_organic_blob(
            parent, "mat_timber", (0.075, 0.045, 0.065),
            frame_xf @ Matrix.Translation((sx, 0.0, rz + 0.06)),
            subdivisions=1, noise_amp=0.06, seed=7.1, color=timber_color(rng, "warm"),
        )

    # Oval Mirror Glass Pane (mat_mirror_glass)
    segs = 32
    bm_g, col_g = sb.bucket(parent, "mat_mirror_glass")
    tmp = bmesh.new()
    vc = tmp.verts.new((0.0, -0.015, 0.0))
    rim = [tmp.verts.new((math.cos(2.0 * math.pi * i / segs) * (rx - 0.05), -0.015, math.sin(2.0 * math.pi * i / segs) * (rz - 0.05))) for i in range(segs)]
    for i in range(segs):
        tmp.faces.new((vc, rim[(i + 1) % segs], rim[i]))

    def mirror_col(p_world):
        lp = frame_xf.inverted() @ p_world
        u = smoothstep(-rz, rz, lp.z)
        return lerp_col((0.84, 0.90, 0.95, 1.0), (1.0, 1.0, 1.0, 1.0), u)

    bmesh.ops.transform(tmp, matrix=frame_xf, verts=tmp.verts[:])
    sb._merge_tmp(bm_g, col_g, tmp, (0.95, 0.97, 1.0, 1.0), mirror_col, smooth=True)

    # Solid wooden backing panel
    bm_b, col_b = sb.bucket(parent, "mat_timber")
    tmp = bmesh.new()
    vc_b = tmp.verts.new((0.0, 0.045, 0.0))
    rim_b = [tmp.verts.new((math.cos(2.0 * math.pi * i / segs) * (rx - 0.02), 0.045, math.sin(2.0 * math.pi * i / segs) * (rz - 0.02))) for i in range(segs)]
    for i in range(segs):
        tmp.faces.new((vc_b, rim_b[i], rim_b[(i + 1) % segs]))
    bmesh.ops.transform(tmp, matrix=frame_xf, verts=tmp.verts[:])
    sb._merge_tmp(bm_b, col_b, tmp, timber_color(rng, "dark"), None, smooth=False)

    # Sturdy Cheval Stand (uprights, splayed curved feet seated on ground, stretcher, rear easel leg)
    stand_x = rx + 0.13
    for side in (-1.0, 1.0):
        sb.add_cylinder(
            parent, "mat_timber", 0.048, 0.040, 1.50, 8,
            mxf @ Matrix.Translation((side * stand_x, 0.0, 0.90)),
            color=timber_color(rng, "dark"), bevel_caps=0.01,
        )
        sb.add_organic_blob(
            parent, "mat_timber", (0.060, 0.060, 0.080),
            mxf @ Matrix.Translation((side * stand_x, 0.0, 1.69)),
            subdivisions=2, noise_amp=0.0, color=timber_color(rng, "warm"),
        )
        sb.add_cylinder(
            parent, "mat_iron", 0.036, 0.036, 0.15, 8,
            mxf @ Matrix.Translation((side * (rx + 0.08), 0.0, center_z)) @ Matrix.Rotation(math.pi * 0.5, 4, "Y"),
            color=(0.76, 0.78, 0.82, 1.0),
        )
        foot_pts = [
            mxf @ Vector((side * stand_x, -0.46, 0.04)),
            mxf @ Vector((side * stand_x, -0.23, 0.14)),
            mxf @ Vector((side * stand_x, 0.0, 0.21)),
            mxf @ Vector((side * stand_x, 0.26, 0.14)),
            mxf @ Vector((side * stand_x, 0.52, 0.04)),
        ]
        sb.add_tube_along_points(parent, "mat_timber", foot_pts, [0.044, 0.050, 0.056, 0.050, 0.044], segs=6, color=timber_color(rng, "dark"))

    sb.add_beveled_box(
        parent, "mat_timber", (stand_x * 2.0, 0.068, 0.078),
        mxf @ Matrix.Translation((0.0, 0.0, 0.25)),
        bevel=0.014, color=timber_color(rng, "dark"),
    )
    sb.add_tube_along_points(
        parent, "mat_timber",
        [mxf @ Vector((0.0, 0.14, 1.76)), mxf @ Vector((0.0, 0.78, 0.04))],
        [0.036, 0.040], segs=6, color=timber_color(rng, "dark"),
    )


# ---------------------------------------------------------------------------
# 6. Wooden Open Stable with Shingle Roof (place_stables) + spot_ground_mount
# ---------------------------------------------------------------------------

STABLE_POS = Vector((8.85, 2.55, 0.0))
STABLE_YAW = math.radians(-26.0)


def build_stables(sb: SceneBuilder):
    parent = "place_stables"
    rng = random.Random(606)

    s_pos = Vector((STABLE_POS.x, STABLE_POS.y, terrain_z(STABLE_POS.x, STABLE_POS.y)))
    sxf = Matrix.Translation(s_pos) @ Matrix.Rotation(STABLE_YAW, 4, "Z")

    hw = 2.90
    hd = 2.05
    h_eave = 2.92
    h_ridge = 4.78

    # Packed-earth & golden straw floor pad
    sb.add_beveled_box(
        parent, "mat_earth", (hw * 2.02, hd * 2.02, 0.12),
        sxf @ Matrix.Translation((0.0, 0.0, 0.02)),
        bevel=0.04,
        color_fn=lambda p: lerp_col((0.86, 0.74, 0.52, 1.0), (1.0, 0.89, 0.58, 1.0), fbm2(p.x * 1.4, p.y * 1.4, 9.1) * 0.5 + 0.5),
    )

    front_post_xs = [-hw + 0.12, -1.28, 1.28, hw - 0.12]
    back_post_xs = [-hw + 0.12, 0.0, hw - 0.12]

    def add_stable_post(lx, ly):
        sb.add_beveled_box(
            parent, "mat_stone", (0.30, 0.30, 0.24),
            sxf @ Matrix.Translation((lx, ly, 0.12)),
            bevel=0.032, color=stone_block_color(rng, 0.12),
        )
        sb.add_beveled_box(
            parent, "mat_timber", (0.21, 0.21, h_eave - 0.18),
            sxf @ Matrix.Translation((lx, ly, 0.18 + (h_eave - 0.18) * 0.5)),
            bevel=0.026, color=timber_color(rng, "dark"), jitter=0.008, seed=int((lx + 10) * 13 + (ly + 10) * 7),
        )

    for lx in front_post_xs:
        add_stable_post(lx, -hd + 0.12)
    for lx in back_post_xs:
        add_stable_post(lx, hd - 0.12)
    add_stable_post(-hw + 0.12, 0.0)
    add_stable_post(hw - 0.12, 0.0)

    # Curved knee braces along the open front eave header
    for idx, lx in enumerate(front_post_xs):
        for sx in (-1.0, 1.0):
            if (idx == 0 and sx < 0) or (idx == len(front_post_xs) - 1 and sx > 0):
                continue
            b0 = sxf @ Vector((lx, -hd + 0.12, h_eave - 0.64))
            b1 = sxf @ Vector((lx + sx * 0.26, -hd + 0.12, h_eave - 0.28))
            b2 = sxf @ Vector((lx + sx * 0.56, -hd + 0.12, h_eave - 0.05))
            sb.add_tube_along_points(parent, "mat_timber", [b0, b1, b2], [0.068, 0.064, 0.062], segs=6, color=timber_color(rng, "dark"))

    # Horizontal wall-plate beams & overhead tie beams
    for sy in (-hd + 0.12, hd - 0.12):
        sb.add_beveled_box(
            parent, "mat_timber", (hw * 2.0 + 0.30, 0.22, 0.22),
            sxf @ Matrix.Translation((0.0, sy, h_eave)),
            bevel=0.025, color=timber_color(rng, "dark"),
        )
    for sx in (-hw + 0.12, hw - 0.12):
        sb.add_beveled_box(
            parent, "mat_timber", (0.22, hd * 2.0 + 0.24, 0.22),
            sxf @ Matrix.Translation((sx, 0.0, h_eave)),
            bevel=0.025, color=timber_color(rng, "dark"),
        )
    for bx in (-1.28, 1.28):
        sb.add_beveled_box(
            parent, "mat_timber", (0.16, hd * 2.0 - 0.24, 0.18),
            sxf @ Matrix.Translation((bx, 0.0, h_eave)),
            bevel=0.02, color=timber_color(rng, "dark"),
        )

    # Back wall vertical planking
    n_back_planks = 20
    bpw = (hw * 2.0 - 0.20) / n_back_planks
    for i in range(n_back_planks):
        px = -(hw - 0.10) + (i + 0.5) * bpw
        sb.add_beveled_box(
            parent, "mat_timber", (bpw - 0.012, 0.08, h_eave - 0.14),
            sxf @ Matrix.Translation((px, hd - 0.10, 0.08 + (h_eave - 0.14) * 0.5)),
            bevel=0.010, color=timber_color(rng, "warm"),
        )

    # Side stall half-walls
    half_h = 1.28
    for side in (-1.0, 1.0):
        lx = side * (hw - 0.10)
        n_sp = 12
        spw = (hd * 2.0 - 0.30) / n_sp
        for i in range(n_sp):
            py = -(hd - 0.15) + (i + 0.5) * spw
            sb.add_beveled_box(
                parent, "mat_timber", (0.08, spw - 0.012, half_h),
                sxf @ Matrix.Translation((lx, py, half_h * 0.5 + 0.04)),
                bevel=0.010, color=timber_color(rng, "warm"),
            )
        for rz in (0.14, half_h + 0.06):
            sb.add_beveled_box(
                parent, "mat_timber", (0.14, hd * 2.0 - 0.20, 0.11),
                sxf @ Matrix.Translation((lx, 0.0, rz)),
                bevel=0.016, color=timber_color(rng, "dark"),
            )
        for by_pair in ((-hd + 0.22, -0.08), (0.08, hd - 0.22)):
            p0 = sxf @ Vector((lx + side * 0.05, by_pair[0], 0.16))
            p1 = sxf @ Vector((lx + side * 0.05, by_pair[1], half_h))
            sb.add_tube_along_points(parent, "mat_timber", [p0, p1], [0.045, 0.045], segs=5, color=timber_color(rng, "dark"))

    # Front left & right flanking half-walls (2.56m center bay wide open!)
    for (fx0, fx1) in ((-hw + 0.22, -1.38), (1.38, hw - 0.22)):
        fw = fx1 - fx0
        fcx = (fx0 + fx1) * 0.5
        n_fp = 5
        fpw = fw / n_fp
        for i in range(n_fp):
            px = fx0 + (i + 0.5) * fpw
            sb.add_beveled_box(
                parent, "mat_timber", (fpw - 0.012, 0.08, half_h),
                sxf @ Matrix.Translation((px, -hd + 0.12, half_h * 0.5 + 0.04)),
                bevel=0.010, color=timber_color(rng, "warm"),
            )
        sb.add_beveled_box(
            parent, "mat_timber", (fw + 0.06, 0.14, 0.11),
            sxf @ Matrix.Translation((fcx, -hd + 0.12, half_h + 0.06)),
            bevel=0.016, color=timber_color(rng, "dark"),
        )
        p0 = sxf @ Vector((fx0 + 0.06, -hd + 0.06, 0.16))
        p1 = sxf @ Vector((fx1 - 0.06, -hd + 0.06, half_h))
        sb.add_tube_along_points(parent, "mat_timber", [p0, p1], [0.042, 0.042], segs=5, color=timber_color(rng, "dark"))

    # Feed trough + wall brackets + cozy golden hay mound against back wall (leaves center bay 100% clear!)
    sb.add_beveled_box(
        parent, "mat_timber", (1.65, 0.45, 0.36),
        sxf @ Matrix.Translation((0.0, hd - 0.44, 0.88)),
        bevel=0.025, color=timber_color(rng, "frame"),
    )
    for tx_b in (-0.64, 0.64):
        sb.add_beveled_box(
            parent, "mat_timber", (0.10, 0.36, 0.34),
            sxf @ Matrix.Translation((tx_b, hd - 0.32, 0.56)) @ Matrix.Rotation(math.radians(-22.0), 4, "X"),
            bevel=0.014, color=timber_color(rng, "dark"),
        )
    sb.add_organic_blob(
        parent, "mat_thatch", (0.72, 0.22, 0.22),
        sxf @ Matrix.Translation((0.0, hd - 0.44, 1.09)),
        subdivisions=2, noise_amp=0.22, seed=61.3,
        color=(0.94, 0.84, 0.52, 1.0),
    )
    # Small wooden water bucket & hay bundle tucked neatly in far-left side stall corner
    sb.add_cylinder(
        parent, "mat_timber", 0.20, 0.24, 0.38, 10,
        sxf @ Matrix.Translation((-hw + 0.65, hd - 0.68, 0.26)),
        color=timber_color(rng, "frame"), bevel_caps=0.015,
    )
    sb.add_beveled_box(
        parent, "mat_thatch", (0.85, 0.55, 0.44),
        sxf @ Matrix.Translation((hw - 0.72, hd - 0.65, 0.29)) @ Matrix.Rotation(math.radians(12.0), 4, "Z"),
        bevel=0.07, color=(0.92, 0.80, 0.48, 1.0), jitter=0.025, seed=64,
    )

    # Timber Gable Triangles + Exposed Rafter Tails under eaves!
    for side in (-1.0, 1.0):
        lx = side * (hw - 0.10)
        n_gb = 11
        gstep = (hd * 2.0 - 0.20) / n_gb
        for i in range(n_gb):
            py = -(hd - 0.10) + (i + 0.5) * gstep
            h_tri = (h_ridge - h_eave) * max(0.05, 1.0 - abs(py) / hd)
            sb.add_beveled_box(
                parent, "mat_timber", (0.09, gstep - 0.012, h_tri),
                sxf @ Matrix.Translation((lx, py, h_eave + h_tri * 0.5)),
                bevel=0.010, color=timber_color(rng, "frame"),
            )
        for sy in (-1.0, 1.0):
            r0 = sxf @ Vector((lx + side * 0.06, sy * (hd + 0.50), h_eave - 0.28))
            r1 = sxf @ Vector((lx + side * 0.06, 0.0, h_ridge + 0.08))
            sb.add_tube_along_points(parent, "mat_timber", [r0, r1], [0.075, 0.075], segs=6, color=timber_color(rng, "dark"))

    # --- Pitched Russet Wooden Shingle Roof ---
    roof_w = hw * 2.0 + 0.96
    eave_y = hd + 0.60
    eave_z = h_eave - 0.34
    slope_dy = eave_y
    slope_dz = (h_ridge + 0.14) - eave_z
    slope_len = math.hypot(slope_dy, slope_dz)
    slope_pitch = math.atan2(slope_dz, slope_dy)

    for side_y in (-1.0, 1.0):
        mid_y = side_y * (eave_y * 0.5)
        mid_z = (eave_z + h_ridge + 0.14) * 0.5
        rxf = sxf @ Matrix.Translation((0.0, mid_y, mid_z)) @ Matrix.Rotation(-side_y * slope_pitch, 4, "X")
        sb.add_beveled_box(
            parent, "mat_timber", (roof_w - 0.08, slope_len, 0.12),
            rxf @ Matrix.Translation((0.0, 0.0, -0.02)),
            bevel=0.02, color=timber_color(rng, "dark"),
        )
        # Exposed rafter tails peeking beneath the eaves
        for ir in range(9):
            rx = -roof_w * 0.44 + (ir / 8.0) * (roof_w * 0.88)
            sb.add_beveled_box(
                parent, "mat_timber", (0.09, 0.68, 0.11),
                rxf @ Matrix.Translation((rx, side_y * (slope_len * 0.5 - 0.25), -0.10)),
                bevel=0.014, color=timber_color(rng, "dark"),
            )
        # 8 overlapping courses of warm russet wooden shingles
        n_rows = 8
        row_step = slope_len / n_rows
        n_cols = 18
        col_step = roof_w / n_cols
        for r in range(n_rows):
            u = (r + 0.5) / n_rows
            ly = side_y * (slope_len * 0.5 - u * slope_len)
            phase = 0.35 if (r % 2) else 0.0
            for c in range(n_cols):
                lx = -roof_w * 0.5 + (c + 0.5) * col_step
                sw = col_step * rng.uniform(0.88, 0.96)
                sb.add_beveled_box(
                    parent, "mat_shingles", (sw, row_step * 1.18, 0.06),
                    rxf
                    @ Matrix.Translation((lx + (phase * 0.12 if 0 < c < n_cols - 1 else 0.0), ly, 0.07 + rng.uniform(-0.006, 0.008)))
                    @ Matrix.Rotation(side_y * math.radians(4.5), 4, "X"),
                    bevel=0.012, color=shingle_color(rng),
                )

    sb.add_beveled_box(
        parent, "mat_timber", (roof_w + 0.12, 0.28, 0.20),
        sxf @ Matrix.Translation((0.0, 0.0, h_ridge + 0.22)),
        bevel=0.04, color=timber_color(rng, "dark"),
    )

    # Hanging Stable Lantern (mat_lantern_glass)
    lan_world = sxf @ Vector((-1.28, -hd + 0.04, h_eave - 0.34))
    hang_dir = (sxf.to_3x3() @ Vector((0.0, -1.0, 0.0))).normalized()
    add_lantern(sb, parent, lan_world, hang_dir, bracket_len=0.34)

    spot_pos = sxf @ Vector((0.0, -0.45, 0.08))
    return spot_pos


# ---------------------------------------------------------------------------
# 7. Wooden Eyrie Platform on Rocks (place_eyrie) + spot_flying_mount
# ---------------------------------------------------------------------------

EYRIE_POS = Vector((-9.65, 1.35, 0.0))
EYRIE_YAW = math.radians(20.0)


def build_eyrie(sb: SceneBuilder):
    parent = "place_eyrie"
    rng = random.Random(707)

    e_pos = Vector((EYRIE_POS.x, EYRIE_POS.y, terrain_z(EYRIE_POS.x, EYRIE_POS.y)))
    exf = Matrix.Translation(e_pos) @ Matrix.Rotation(EYRIE_YAW, 4, "Z")

    # Sculptural Cluster of Warm Mossy Cotswold Boulders (shaped so front-right stairs stay 100% clear!)
    boulders = [
        (0.0, 0.10, 0.48, 1.48, 1.38, 0.90, 1.1),
        (-1.18, 0.35, 0.38, 1.05, 0.95, 0.78, 2.3),
        (1.06, 0.62, 0.34, 0.96, 0.90, 0.72, 3.7),
        (-0.88, -0.92, 0.30, 0.92, 0.85, 0.65, 4.9),
        (0.05, 1.18, 0.38, 1.02, 0.88, 0.72, 6.8),
        (-1.58, -0.42, 0.22, 0.74, 0.68, 0.52, 7.2),
        (1.42, 0.05, 0.24, 0.68, 0.64, 0.50, 8.6),
    ]
    for bx, by, bz, rx, ry, rz, sd in boulders:
        base_c = stone_block_color(rng, 0.45)
        sb.add_organic_blob(
            parent, "mat_stone", (rx, ry, rz),
            exf @ Matrix.Translation((bx, by, bz)),
            subdivisions=2, noise_amp=0.18, noise_freq=2.1, seed=sd,
            flatten_bottom=0.35,
            color_fn=lambda p, c=base_c: lerp_col(
                mul_col(c, 0.74, (0.82, 0.94, 0.72)),
                mul_col(c, 1.0),
                smoothstep(0.05, 1.05, p.z),
            ),
        )

    # 4 Clean Hewn Stone Steps stepping gracefully out in front-right toward the cobbled path (zero clipping!)
    for i in range(4):
        st_y = -1.96 + i * 0.36
        st_x = 1.05 - i * 0.14
        st_z = 0.14 + i * 0.24
        sb.add_beveled_box(
            parent, "mat_stone", (1.32 - i * 0.06, 0.46, 0.24),
            exf @ Matrix.Translation((st_x, st_y, st_z)) @ Matrix.Rotation(math.radians(22.0), 4, "Z"),
            bevel=0.045, color=stone_block_color(rng, st_z), jitter=0.015, seed=70 + i,
        )

    # Sturdy Timber Trestle Tower & Wooden Deck Platform
    z_foot = 0.88
    z_deck = 3.24
    bot_r = 1.04
    top_r = 0.90

    corners_bot = [
        Vector((-bot_r, -bot_r, z_foot)),
        Vector((bot_r, -bot_r, z_foot)),
        Vector((bot_r, bot_r, z_foot)),
        Vector((-bot_r, bot_r, z_foot)),
    ]
    corners_top = [
        Vector((-top_r, -top_r, z_deck - 0.16)),
        Vector((top_r, -top_r, z_deck - 0.16)),
        Vector((top_r, top_r, z_deck - 0.16)),
        Vector((-top_r, top_r, z_deck - 0.16)),
    ]

    for i in range(4):
        p0 = exf @ (corners_bot[i] + Vector((0, 0, -0.35)))
        p1 = exf @ corners_top[i]
        sb.add_tube_along_points(parent, "mat_timber", [p0, p1], [0.118, 0.098], segs=8, color=timber_color(rng, "dark"))

    for i in range(4):
        j = (i + 1) % 4
        b0, b1 = corners_bot[i], corners_bot[j]
        t0, t1 = corners_top[i], corners_top[j]
        for frac in (0.18, 0.96):
            sb.add_tube_along_points(
                parent, "mat_timber",
                [exf @ b0.lerp(t0, frac), exf @ b1.lerp(t1, frac)],
                [0.084, 0.084], segs=6, color=timber_color(rng, "dark"),
            )
        sb.add_tube_along_points(
            parent, "mat_timber",
            [exf @ b0.lerp(t0, 0.18), exf @ b1.lerp(t1, 0.92)],
            [0.064, 0.064], segs=6, color=timber_color(rng, "frame"),
        )
        sb.add_tube_along_points(
            parent, "mat_timber",
            [exf @ b1.lerp(t1, 0.18), exf @ b0.lerp(t0, 0.92)],
            [0.064, 0.064], segs=6, color=timber_color(rng, "frame"),
        )

    deck_w = 2.68
    for jy in (-0.92, -0.30, 0.30, 0.92):
        sb.add_beveled_box(
            parent, "mat_timber", (deck_w - 0.08, 0.13, 0.16),
            exf @ Matrix.Translation((0.0, jy, z_deck - 0.14)),
            bevel=0.018, color=timber_color(rng, "dark"),
        )

    n_planks = 9
    pw = deck_w / n_planks
    for i in range(n_planks):
        py = -deck_w * 0.5 + (i + 0.5) * pw
        sb.add_beveled_box(
            parent, "mat_timber", (deck_w, pw - 0.016, 0.09),
            exf @ Matrix.Translation((0.0, py, z_deck - 0.045)),
            bevel=0.014, color=timber_color(rng, "warm"), jitter=0.005, seed=90 + i,
        )
    for side in (-1.0, 1.0):
        sb.add_beveled_box(
            parent, "mat_timber", (deck_w + 0.10, 0.14, 0.13),
            exf @ Matrix.Translation((0.0, side * (deck_w * 0.5), z_deck + 0.015)),
            bevel=0.02, color=timber_color(rng, "dark"),
        )
        sb.add_beveled_box(
            parent, "mat_timber", (0.14, deck_w + 0.10, 0.13),
            exf @ Matrix.Translation((side * (deck_w * 0.5), 0.0, z_deck + 0.015)),
            bevel=0.02, color=timber_color(rng, "dark"),
        )

    # Slanted Rustic Wooden Ladder resting solidly on a flat stone landing rock at its base!
    lad_bot_c = Vector((1.54, -0.52, 0.42))
    lad_top_c = Vector((1.28, -0.24, z_deck - 0.02))
    sb.add_organic_blob(
        parent, "mat_stone", (0.58, 0.62, 0.42),
        exf @ Matrix.Translation((1.56, -0.52, 0.24)),
        subdivisions=2, noise_amp=0.14, seed=79.1, flatten_bottom=0.45,
        color=stone_block_color(rng, 0.25),
    )
    lad_side = Vector((0.0, 1.0, 0.0))
    lad_hw = 0.28
    for s in (-1.0, 1.0):
        sb.add_tube_along_points(
            parent, "mat_timber",
            [exf @ (lad_bot_c + lad_side * (s * lad_hw)), exf @ (lad_top_c + lad_side * (s * lad_hw))],
            [0.048, 0.044], segs=6, color=timber_color(rng, "dark"),
        )
    for r in range(6):
        t = (r + 0.7) / 6.5
        c = lad_bot_c.lerp(lad_top_c, t)
        sb.add_tube_along_points(
            parent, "mat_timber",
            [exf @ (c - lad_side * lad_hw), exf @ (c + lad_side * lad_hw)],
            [0.030, 0.030], segs=6, color=timber_color(rng, "warm"),
        )

    # Small hanging lantern below deck height
    lan_world = exf @ Vector((0.94, -0.94, 2.42))
    hang_dir = (exf.to_3x3() @ Vector((0.7, -0.7, 0.0))).normalized()
    add_lantern(sb, parent, lan_world, hang_dir, bracket_len=0.30)

    return exf @ Vector((0.0, 0.0, z_deck))


# ---------------------------------------------------------------------------
# 8. Wooden Arched Gate, Stone Piers, Lantern & Notice Board (place_gate)
# ---------------------------------------------------------------------------

def build_gate_and_notice_board(sb: SceneBuilder):
    parent = "place_gate"
    rng = random.Random(808)

    g_pos = wall_point(GATE_THETA, 0.0)
    g_yaw = wall_tangent_yaw(GATE_THETA)
    gxf = Matrix.Translation(g_pos) @ Matrix.Rotation(g_yaw, 4, "Z")

    gate_w = 2.28
    pier_w = 0.70
    pier_h = 1.42
    pier_x = gate_w * 0.5 + pier_w * 0.5 + 0.04

    for side in (-1.0, 1.0):
        px = side * pier_x
        sb.add_beveled_box(
            parent, "mat_stone", (pier_w, pier_w, pier_h),
            gxf @ Matrix.Translation((px, 0.0, pier_h * 0.5)),
            bevel=0.045, color=(0.66, 0.62, 0.53, 1.0),
        )
        for ic in range(4):
            cz = 0.19 + ic * 0.31
            sb.add_beveled_box(
                parent, "mat_stone", (pier_w + 0.06, pier_w + 0.06, 0.27),
                gxf @ Matrix.Translation((px, 0.0, cz)),
                bevel=0.038, color=stone_block_color(rng, cz), jitter=0.012, seed=ic * 19 + int(side * 5),
            )
        sb.add_beveled_box(
            parent, "mat_stone", (pier_w + 0.20, pier_w + 0.20, 0.15),
            gxf @ Matrix.Translation((px, 0.0, pier_h + 0.075)),
            bevel=0.038, color=stone_block_color(rng, pier_h),
        )

    # Double-Leaf Arched Wooden Gate
    n_planks_half = 6
    leaf_w = gate_w * 0.5 - 0.02
    pw = leaf_w / n_planks_half

    for side in (-1.0, 1.0):
        for ip in range(n_planks_half):
            lx = (-gate_w * 0.5 + (ip + 0.5) * pw) if side < 0 else (0.02 + (ip + 0.5) * pw)
            u = abs(lx) / (gate_w * 0.5)
            h_pl = 1.46 - 0.32 * (u ** 1.85)
            sb.add_beveled_box(
                parent, "mat_timber", (pw - 0.012, 0.095, h_pl - 0.06),
                gxf @ Matrix.Translation((lx, 0.0, 0.06 + (h_pl - 0.06) * 0.5)),
                bevel=0.014, color=timber_color(rng, "warm"),
            )
        for bz in (0.36, 0.92):
            sb.add_beveled_box(
                parent, "mat_timber", (leaf_w - 0.06, 0.065, 0.11),
                gxf @ Matrix.Translation((side * (leaf_w * 0.5 + 0.01), 0.065, bz)),
                bevel=0.012, color=timber_color(rng, "dark"),
            )
        for hz in (0.36, 0.94):
            sb.add_beveled_box(
                parent, "mat_iron", (0.48, 0.035, 0.065),
                gxf @ Matrix.Translation((side * (gate_w * 0.5 - 0.24), -0.055, hz)),
                bevel=0.008, color=(0.74, 0.76, 0.80, 1.0),
            )
        sb.add_cylinder(
            parent, "mat_iron", 0.055, 0.055, 0.035, 10,
            gxf @ Matrix.Translation((side * 0.11, -0.068, 0.88)) @ Matrix.Rotation(math.pi * 0.5, 4, "X"),
            color=(0.74, 0.76, 0.80, 1.0),
        )

    arch_pts = []
    for i in range(15):
        u = -1.0 + 2.0 * (i / 14.0)
        lx = u * (gate_w * 0.5)
        lz = 1.47 - 0.32 * (abs(u) ** 1.85)
        arch_pts.append(gxf @ Vector((lx, 0.0, lz)))
    sb.add_tube_along_points(parent, "mat_timber", arch_pts, 0.064, segs=6, color=timber_color(rng, "dark"))

    # Gate Pier Lantern (mat_lantern_glass)
    post_base = gxf @ Vector((-pier_x, 0.0, pier_h + 0.14))
    post_top = post_base + Vector((0.0, 0.0, 0.88))
    sb.add_tube_along_points(parent, "mat_iron", [post_base, post_top], [0.038, 0.028], segs=8, color=(0.74, 0.76, 0.80, 1.0))
    out_dir = (gxf.to_3x3() @ Vector((0.25, -0.96, 0.0))).normalized()
    add_lantern(sb, parent, post_top + Vector((0.0, 0.0, -0.08)), out_dir, bracket_len=0.30)

    # Wooden Notice Board beside gate (with detailed pinned parchment notices!)
    nb_th = GATE_THETA + 0.215
    nb_pos = wall_point(nb_th, 0.56)
    nb_yaw = math.radians(4.0)
    nxf = Matrix.Translation(nb_pos) @ Matrix.Rotation(nb_yaw, 4, "Z")

    nb_w = 1.66
    nb_h = 1.08
    nb_z = 1.20
    for sx in (-nb_w * 0.44, nb_w * 0.44):
        sb.add_beveled_box(
            parent, "mat_timber", (0.14, 0.14, 1.86),
            nxf @ Matrix.Translation((sx, 0.0, 0.84)),
            bevel=0.020, color=timber_color(rng, "dark"),
        )
    n_bp = 6
    bh_p = nb_h / n_bp
    for i in range(n_bp):
        pz = nb_z - nb_h * 0.5 + (i + 0.5) * bh_p
        sb.add_beveled_box(
            parent, "mat_timber", (nb_w - 0.12, 0.065, bh_p - 0.008),
            nxf @ Matrix.Translation((0.0, 0.0, pz)),
            bevel=0.008, color=timber_color(rng, "warm"),
        )
    for sx in (-nb_w * 0.5 + 0.05, nb_w * 0.5 - 0.05):
        sb.add_beveled_box(
            parent, "mat_timber", (0.11, 0.14, nb_h + 0.08),
            nxf @ Matrix.Translation((sx, -0.01, nb_z)),
            bevel=0.018, color=timber_color(rng, "dark"),
        )
    sb.add_beveled_box(
        parent, "mat_timber", (nb_w + 0.12, 0.16, 0.12),
        nxf @ Matrix.Translation((0.0, -0.01, nb_z - nb_h * 0.5 - 0.02)),
        bevel=0.018, color=timber_color(rng, "dark"),
    )
    crest_pts = []
    for i in range(13):
        u = -1.0 + 2.0 * (i / 12.0)
        lx = u * (nb_w * 0.5 + 0.14)
        lz = nb_z + nb_h * 0.5 + 0.05 + 0.23 * (1.0 - u * u)
        crest_pts.append(nxf @ Vector((lx, -0.02, lz)))
    sb.add_tube_along_points(parent, "mat_timber", crest_pts, 0.078, segs=6, color=timber_color(rng, "dark"))

    notices = [
        (-0.34, nb_z + 0.02, 0.46, 0.58, 0.04),
        (0.28, nb_z - 0.04, 0.42, 0.48, -0.06),
    ]
    for nx, nz, nw, nh, rot_y in notices:
        pxf = nxf @ Matrix.Translation((nx, -0.054, nz)) @ Matrix.Rotation(rot_y, 4, "Y")
        sb.add_beveled_box(
            parent, "mat_parchment", (nw, 0.018, nh), pxf,
            bevel=0.005, color=(0.98, 0.94, 0.85, 1.0),
        )
        # Subtle painted ink lines & tiny red wax seal dot on parchment for close-up storytelling!
        for il in range(3):
            ly = nh * (0.14 - il * 0.18)
            lw = nw * (0.68 if il < 2 else 0.46)
            sb.add_beveled_box(
                parent, "mat_timber", (lw, 0.008, 0.018),
                pxf @ Matrix.Translation((0.0, -0.010, ly)),
                bevel=0.002, color=(0.56, 0.48, 0.40, 1.0),
            )
        sb.add_organic_blob(
            parent, "mat_terracotta", (0.032, 0.014, 0.032),
            pxf @ Matrix.Translation((nw * 0.22, -0.012, -nh * 0.28)),
            subdivisions=1, noise_amp=0.0, color=(0.92, 0.42, 0.36, 1.0),
        )
        sb.add_organic_blob(
            parent, "mat_iron", (0.024, 0.022, 0.024),
            pxf @ Matrix.Translation((0.0, -0.015, nh * 0.38)),
            subdivisions=1, noise_amp=0.0, color=(0.75, 0.72, 0.70, 1.0),
        )


# ---------------------------------------------------------------------------
# 9. Tightly-Fitted Warm Cobbled Paths & Central Courtyard (place_courtyard)
# ---------------------------------------------------------------------------

def build_courtyard(sb: SceneBuilder):
    parent = "place_courtyard"
    rng = random.Random(909)

    gate_p = wall_point(GATE_THETA, 0.0)
    plaza_center = Vector((0.35, -1.75, 0.0))

    placed_cobbles = []

    def add_cobble_at(x: float, y: float, rx: float, ry: float, yaw: float, tight: float = 0.68):
        r_chk = min(rx, ry) * tight
        for ox, oy, orad in placed_cobbles:
            if (x - ox) ** 2 + (y - oy) ** 2 < (r_chk + orad) ** 2:
                return False
        placed_cobbles.append((x, y, r_chk))
        z = terrain_z(x, y)
        h = rng.uniform(0.068, 0.098)
        xf = Matrix.Translation((x, y, z + h * 0.38)) @ Matrix.Rotation(yaw, 4, "Z")
        bm, col_layer = sb.bucket(parent, "mat_cobble")
        tmp = bmesh.new()
        n_v = rng.choice([6, 7])
        bot_vs, top_vs = [], []
        for k in range(n_v):
            ang = (2.0 * math.pi * k) / n_v + rng.uniform(-0.14, 0.14)
            rr_j = rng.uniform(0.86, 1.08)
            vx = math.cos(ang) * rx * rr_j
            vy = math.sin(ang) * ry * rr_j
            bot_vs.append(tmp.verts.new((vx * 1.05, vy * 1.05, -h * 0.45)))
            top_vs.append(tmp.verts.new((vx * 0.91, vy * 0.91, h * 0.55)))
        tmp.faces.new(top_vs)
        for k in range(n_v):
            kn = (k + 1) % n_v
            tmp.faces.new((bot_vs[k], bot_vs[kn], top_vs[kn], top_vs[k]))
        bmesh.ops.transform(tmp, matrix=xf, verts=tmp.verts[:])
        c = cobble_color(rng)
        sb._merge_tmp(
            bm, col_layer, tmp, c,
            lambda p, z0=z, cc=c: mul_col(cc, 0.80 + 0.20 * smoothstep(z0, z0 + 0.065, p.z)),
            smooth=False,
        )
        return True

    def add_path_bed(samples, widths):
        """Organic scalloped warm sandy-earth bedding slightly tucked below the cobbles."""
        bm, col_layer = sb.bucket(parent, "mat_earth")
        tmp = bmesh.new()
        left_vs, right_vs = [], []
        for i, p in enumerate(samples):
            if i == 0:
                t = (samples[1] - p).normalized()
            elif i == len(samples) - 1:
                t = (p - samples[-2]).normalized()
            else:
                t = (samples[i + 1] - samples[i - 1]).normalized()
            n = Vector((-t.y, t.x, 0.0)).normalized()
            w = widths[i] * (0.94 + 0.12 * math.sin(i * 1.7 + p.x))
            pl = p + n * w
            pr = p - n * w
            left_vs.append(tmp.verts.new((pl.x, pl.y, terrain_z(pl.x, pl.y) + 0.015)))
            right_vs.append(tmp.verts.new((pr.x, pr.y, terrain_z(pr.x, pr.y) + 0.015)))
        for i in range(len(samples) - 1):
            tmp.faces.new((left_vs[i], right_vs[i], right_vs[i + 1], left_vs[i + 1]))
        sb._merge_tmp(
            bm, col_layer, tmp, (0.78, 0.68, 0.52, 1.0),
            lambda p: mul_col((0.80, 0.70, 0.54, 1.0), 0.88 + 0.12 * fbm2(p.x * 0.8, p.y * 0.8, 3.1)),
            smooth=True,
        )

    def pave_polyline(ctrl_pts, step_m: float = 0.42):
        samples, widths = [], []
        for i in range(len(ctrl_pts) - 1):
            x0, y0, w0 = ctrl_pts[i]
            x1, y1, w1 = ctrl_pts[i + 1]
            n = max(2, int(round(math.hypot(x1 - x0, y1 - y0) / step_m)))
            for s in range(n):
                t = s / n
                samples.append(Vector((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 0.0)))
                widths.append(w0 + (w1 - w0) * t)
        samples.append(Vector((ctrl_pts[-1][0], ctrl_pts[-1][1], 0.0)))
        widths.append(ctrl_pts[-1][2])

        add_path_bed(samples, [w * 0.96 for w in widths])

        # Pass 1: main tightly-fitted flagstones
        for i, p in enumerate(samples):
            t = (samples[1] - p).normalized() if i == 0 else (p - samples[i - 1]).normalized()
            n = Vector((-t.y, t.x, 0.0)).normalized()
            yaw = math.atan2(t.y, t.x)
            hw = widths[i]
            n_across = max(3, int(round((hw * 2.0) / 0.48)))
            for k in range(n_across):
                u = ((k + 0.5) / n_across - 0.5) * 2.0
                lat = u * hw * 0.88 + rng.uniform(-0.10, 0.10)
                along = rng.uniform(-0.14, 0.14)
                cp = p + n * lat + t * along
                if cp.y < -19.5 and rng.random() < smoothstep(-19.5, -24.5, cp.y) * 0.65:
                    continue
                add_cobble_at(
                    cp.x, cp.y,
                    rng.uniform(0.28, 0.40), rng.uniform(0.22, 0.34),
                    yaw + rng.uniform(-0.35, 0.35),
                )
        # Pass 2: smaller filler cobbles closing gaps so path reads like genuine cottage paving!
        for i, p in enumerate(samples):
            t = (samples[1] - p).normalized() if i == 0 else (p - samples[i - 1]).normalized()
            n = Vector((-t.y, t.x, 0.0)).normalized()
            hw = widths[i]
            for _ in range(3):
                cp = p + n * rng.uniform(-hw * 0.86, hw * 0.86) + t * rng.uniform(-0.22, 0.22)
                if cp.y < -19.5 and rng.random() < smoothstep(-19.5, -24.5, cp.y) * 0.70:
                    continue
                add_cobble_at(cp.x, cp.y, rng.uniform(0.16, 0.24), rng.uniform(0.14, 0.22), rng.uniform(0, 6.28), tight=0.66)

    # 1. Foreground entry lane -> through arched gate -> central courtyard plaza
    pave_polyline([
        (-3.8, -26.5, 1.72),
        (-2.6, -19.0, 1.52),
        (gate_p.x, gate_p.y - 0.8, 1.20),
        (gate_p.x + 0.15, gate_p.y + 1.2, 1.22),
        (-1.15, -8.8, 1.32),
        (-0.50, -5.5, 1.44),
        (plaza_center.x, plaza_center.y, 1.92),
    ])
    # 2. Left spur to eyrie stone steps
    pave_polyline([
        (plaza_center.x - 1.2, plaza_center.y + 0.1, 1.22),
        (-3.6, -1.8, 0.98),
        (-6.2, -1.3, 0.92),
        (-8.2, -0.4, 0.96),
    ])
    # 3. Right spur to open stable front
    pave_polyline([
        (plaza_center.x + 1.4, plaza_center.y + 0.2, 1.24),
        (4.0, -1.0, 1.04),
        (6.4, -0.2, 1.06),
        (7.8, 0.65, 1.30),
    ])

    # 4. Central cobbled plaza in front of cottage porch & mirror
    plaza_rx, plaza_ry = 3.55, 2.45
    sb.add_cylinder(
        parent, "mat_earth", 1.0, 1.0, 0.036, 28,
        Matrix.Translation((plaza_center.x, plaza_center.y + 0.55, 0.004)) @ Matrix.Diagonal((plaza_rx, plaza_ry, 1.0, 1.0)),
        color=(0.79, 0.69, 0.53, 1.0),
    )
    for r_ring in (0.0, 0.58, 1.16, 1.74, 2.32, 2.90, 3.38):
        n_st = 1 if r_ring == 0.0 else int(round((2.0 * math.pi * r_ring) / 0.50))
        for k in range(n_st):
            ang = (2.0 * math.pi * k) / max(1, n_st) + rng.uniform(-0.14, 0.14)
            cx = plaza_center.x + math.cos(ang) * r_ring * 1.04 + rng.uniform(-0.08, 0.08)
            cy = plaza_center.y + 0.55 + math.sin(ang) * r_ring * (plaza_ry / plaza_rx) + rng.uniform(-0.08, 0.08)
            add_cobble_at(cx, cy, rng.uniform(0.30, 0.44), rng.uniform(0.24, 0.36), ang + rng.uniform(-0.4, 0.4))
    # Plaza filler cobbles
    for _ in range(95):
        a = rng.uniform(0.0, 6.28)
        rr = math.sqrt(rng.random()) * 0.94
        cx = plaza_center.x + math.cos(a) * plaza_rx * rr
        cy = plaza_center.y + 0.55 + math.sin(a) * plaza_ry * rr
        add_cobble_at(cx, cy, rng.uniform(0.16, 0.25), rng.uniform(0.14, 0.22), rng.uniform(0, 6.28), tight=0.65)


# ---------------------------------------------------------------------------
# 10. Four Roped Empty Building Plots (plot_1, plot_2, plot_3, plot_4)
# ---------------------------------------------------------------------------

PLOT_SPECS = [
    # Generously spaced so zero stakes/ropes/planks ever touch each other or paths!
    # (name, center_x, center_y, w, d, yaw_deg, planks_side, stones_corner)
    ("plot_1", -5.55, -8.05, 3.15, 2.55, -14.0, "none",  "front_left"),
    ("plot_2", -9.25, -4.15, 3.10, 2.50, -18.0, "left",  "front_left"),
    ("plot_3",  4.65, -7.95, 3.25, 2.55,  12.0, "right", "front_right"),
    ("plot_4",  9.05, -4.15, 3.15, 2.50,  18.0, "right", "front_right"),
]


def build_plots(sb: SceneBuilder):
    for idx, (name, cx, cy, pw, pd, yaw_deg, planks_side, stones_corner) in enumerate(PLOT_SPECS):
        rng = random.Random(1000 + idx * 37)
        pz = terrain_z(cx, cy)
        pxf = Matrix.Translation((cx, cy, pz)) @ Matrix.Rotation(math.radians(yaw_deg), 4, "Z")

        hw, hd = pw * 0.5, pd * 0.5
        bm_e, col_e = sb.bucket(name, "mat_earth")
        tmp = bmesh.new()
        nx, ny = 8, 8
        grid = []
        for ix in range(nx + 1):
            ux = -1.0 + 2.0 * (ix / nx)
            row = []
            for iy in range(ny + 1):
                uy = -1.0 + 2.0 * (iy / ny)
                lx = ux * (hw + 0.12)
                ly = uy * (hd + 0.12)
                edge_d = max(abs(ux), abs(uy))
                lz = 0.055 * (1.0 - smoothstep(0.70, 1.0, edge_d)) + fbm2(lx * 1.4, ly * 1.4, idx * 3.1) * 0.018
                if edge_d > 0.98:
                    lz = -0.025
                row.append(tmp.verts.new((lx, ly, lz)))
            grid.append(row)
        for ix in range(nx):
            for iy in range(ny):
                tmp.faces.new((grid[ix][iy], grid[ix + 1][iy], grid[ix + 1][iy + 1], grid[ix][iy + 1]))

        def pad_col(p_world):
            lp = pxf.inverted() @ p_world
            n = fbm2(lp.x * 1.2, lp.y * 1.2, idx * 5.7) * 0.5 + 0.5
            edge = max(abs(lp.x) / (hw + 0.12), abs(lp.y) / (hd + 0.12))
            c = lerp_col((0.78, 0.66, 0.48, 1.0), (0.98, 0.88, 0.70, 1.0), n)
            return lerp_col(c, (0.58, 0.64, 0.40, 1.0), smoothstep(0.84, 1.0, edge) * 0.58)

        bmesh.ops.transform(tmp, matrix=pxf, verts=tmp.verts[:])
        sb._merge_tmp(bm_e, col_e, tmp, (0.88, 0.78, 0.60, 1.0), pad_col, smooth=True)

        corners = [
            Vector((-hw, -hd, 0.0)),
            Vector((hw, -hd, 0.0)),
            Vector((hw, hd, 0.0)),
            Vector((-hw, hd, 0.0)),
        ]
        rope_anchors = []
        for ci, c_loc in enumerate(corners):
            stake_h = rng.uniform(0.76, 0.86)
            tilt = Euler((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), rng.uniform(0, 6.28)))
            sb.add_cylinder(
                name, "mat_timber", 0.068, 0.056, stake_h + 0.22, 7,
                pxf @ Matrix.Translation((c_loc.x, c_loc.y, stake_h * 0.5 - 0.10)) @ tilt.to_matrix().to_4x4(),
                color=timber_color(rng, "weathered"), bevel_caps=0.014, jitter=0.006, seed=idx * 19 + ci,
            )
            knot_z = stake_h - 0.12
            sb.add_cylinder(
                name, "mat_rope", 0.074, 0.074, 0.075, 8,
                pxf @ Matrix.Translation((c_loc.x, c_loc.y, knot_z)),
                color=(0.94, 0.88, 0.76, 1.0), bevel_caps=0.012,
            )
            rope_anchors.append(pxf @ Vector((c_loc.x, c_loc.y, knot_z)))

        for ci in range(4):
            a = rope_anchors[ci]
            b = rope_anchors[(ci + 1) % 4]
            sag = rng.uniform(0.18, 0.25)
            pts = []
            for k in range(11):
                t = k / 10.0
                p = a.lerp(b, t)
                p.z -= sag * 4.0 * t * (1.0 - t)
                pts.append(p)
            sb.add_tube_along_points(name, "mat_rope", pts, 0.024, segs=6, color=(0.94, 0.88, 0.75, 1.0))

        # Stacked timber planks positioned cleanly OUTSIDE the ropes (zero rope/stake intersection!)
        if planks_side != "none":
            sign_x = -1.0 if planks_side == "left" else 1.0
            stack_x = sign_x * (hw + 0.74)
            stack_y = -0.10
            stack_xf = pxf @ Matrix.Translation((stack_x, stack_y, 0.0)) @ Matrix.Rotation(rng.uniform(-0.07, 0.07), 4, "Z")
            for sy in (-0.48, 0.48):
                sb.add_beveled_box(
                    name, "mat_timber", (0.56, 0.09, 0.07),
                    stack_xf @ Matrix.Translation((0.0, sy, 0.035)),
                    bevel=0.012, color=timber_color(rng, "dark"),
                )
            for layer in range(3):
                n_p = 4 if layer < 2 else 3
                for ip in range(n_p):
                    ox = (ip - (n_p - 1) * 0.5) * 0.145 + rng.uniform(-0.01, 0.01)
                    oz = 0.105 + layer * 0.085
                    sb.add_beveled_box(
                        name, "mat_timber", (0.13, rng.uniform(1.42, 1.56), 0.075),
                        stack_xf @ Matrix.Translation((ox, rng.uniform(-0.04, 0.04), oz)),
                        bevel=0.012, color=timber_color(rng, "warm"),
                    )

        # Small heap of warm rounded foundation stones cleanly beside the front corner
        sc_x = (-hw - 0.18) if stones_corner == "front_left" else (hw + 0.12)
        sc_y = -hd - 0.54
        stone_offsets = [
            (0.0, 0.0, 0.13, 0.24, 0.20, 0.15),
            (0.32, 0.08, 0.11, 0.21, 0.18, 0.13),
            (-0.26, 0.12, 0.10, 0.19, 0.17, 0.13),
            (0.10, -0.24, 0.10, 0.20, 0.16, 0.12),
            (0.10, 0.04, 0.26, 0.18, 0.16, 0.13),
            (-0.14, -0.16, 0.22, 0.16, 0.14, 0.11),
        ]
        for si, (ox, oy, oz, rx, ry, rz) in enumerate(stone_offsets):
            sb.add_organic_blob(
                name, "mat_stone", (rx, ry, rz),
                pxf @ Matrix.Translation((sc_x + ox, sc_y + oy, oz)),
                subdivisions=1, noise_amp=0.18, seed=idx * 41 + si,
                color=stone_block_color(rng, oz),
            )


# ---------------------------------------------------------------------------
# 11. Mount Spots & Camera Empties (exact glTF/Godot Y-up orientation!)
# ---------------------------------------------------------------------------

def create_facing_empty(name: str, pos: Vector, target_xy: Vector):
    """Create an Empty whose glTF/Godot local -Z (Blender local +Y) faces toward target_xy."""
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = "ARROWS"
    emp.empty_display_size = 1.0
    emp.location = pos
    d = Vector((target_xy.x - pos.x, target_xy.y - pos.y, 0.0))
    if d.length < 1e-5:
        d = Vector((0.0, -1.0, 0.0))
    yaw = math.atan2(d.y, d.x) - math.pi * 0.5
    emp.rotation_euler = Euler((0.0, 0.0, yaw), "XYZ")
    bpy.context.scene.collection.objects.link(emp)
    return emp


def create_camera_rig(name: str, eye: Vector, target: Vector, lens_mm: float = 40.0):
    """Create an Empty `name` whose glTF/Godot transform looks along -Z (+Y up) at `target`,
    with a child Camera object at local glTF identity carrying the exact FOV.
    """
    fwd = (target - eye).normalized()
    world_up = Vector((0.0, 0.0, 1.0))
    right = fwd.cross(world_up)
    if right.length < 1e-5:
        right = Vector((1.0, 0.0, 0.0))
    else:
        right.normalize()
    up = right.cross(fwd).normalized()

    rot = Matrix((right, fwd, up)).transposed().to_4x4()
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = "PLAIN_AXES"
    emp.empty_display_size = 0.8
    emp.matrix_world = Matrix.Translation(eye) @ rot
    bpy.context.scene.collection.objects.link(emp)

    cam_data = bpy.data.cameras.new(f"{name}_cam")
    cam_data.lens = lens_mm
    cam_data.sensor_width = 36.0
    cam_data.clip_start = 0.1
    cam_data.clip_end = 600.0
    cam_obj = bpy.data.objects.new(f"{name}_cam", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    cam_obj.parent = emp
    cam_obj.rotation_euler = Euler((math.pi * 0.5, 0.0, 0.0), "XYZ")
    return emp, cam_obj


def build_spots_and_cameras(spot_ground: Vector, spot_flying: Vector):
    # Main overview camera: gently elevated 3/4 view matching .agy_tools/cottage/concept.jpg!
    # Shows lush foreground meadow & cobbled lane below gate, full circular wall & 4 plots,
    # cottage + turret spire + stables + eyrie, rolling hills AND generous open sky!
    cam_main_eye = Vector((-0.4, -39.5, 11.4))
    cam_main_tgt = Vector((0.2, 1.5, 3.8))
    create_camera_rig("camera_main", cam_main_eye, cam_main_tgt, lens_mm=34.5)

    # Mount spots: both facing the viewer (camera_main XY)!
    create_facing_empty("spot_ground_mount", spot_ground, cam_main_eye)
    create_facing_empty("spot_flying_mount", spot_flying, cam_main_eye)

    cxf = cottage_xform()
    turret_world = cxf @ TURRET_LOCAL
    gate_world = wall_point(GATE_THETA, 0.0)

    closer_specs = [
        ("camera_mirror",    Vector((1.2, -5.8, 2.5)),   Vector((2.75, 0.75, 1.40)),   40.0),
        ("camera_wardrobe",  Vector((9.2, -14.8, 6.8)),  Vector((turret_world.x, turret_world.y, 6.75)), 32.0),
        ("camera_stables",   Vector((4.2, -7.8, 3.6)),   Vector((STABLE_POS.x, STABLE_POS.y, 2.2)),     35.0),
        ("camera_eyrie",     Vector((-4.4, -7.6, 4.4)),  Vector((EYRIE_POS.x, EYRIE_POS.y, 2.25)),      37.0),
        ("camera_gate",      Vector((-0.2, -20.8, 3.2)), Vector((gate_world.x + 1.15, gate_world.y, 1.25)), 38.0),
        ("camera_courtyard", Vector((-0.6, -12.0, 4.4)), Vector((0.2, 1.5, 2.4)),      34.0),
        ("camera_plot_1",    Vector((-3.4, -14.5, 4.0)), Vector((-5.55, -8.05, 0.35)), 40.0),
        ("camera_plot_2",    Vector((-4.5, -10.4, 4.0)), Vector((-9.25, -4.15, 0.35)), 40.0),
        ("camera_plot_3",    Vector((2.2, -14.4, 4.0)),  Vector((4.65, -7.95, 0.35)),  40.0),
        ("camera_plot_4",    Vector((4.4, -10.4, 4.0)),  Vector((9.05, -4.15, 0.35)),  40.0),
    ]
    for cname, eye, tgt, lens in closer_specs:
        create_camera_rig(cname, eye, tgt, lens_mm=lens)


# ---------------------------------------------------------------------------
# Main build & GLB export
# ---------------------------------------------------------------------------

def parse_root_dir() -> str:
    if "--" in sys.argv:
        idx = sys.argv.index("--")
        if idx + 1 < len(sys.argv) and sys.argv[idx + 1].strip():
            return os.path.abspath(sys.argv[idx + 1].strip())
    return os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def main():
    t0 = time.time()
    root_dir = parse_root_dir()
    out_glb = os.path.join(root_dir, "assets", "castles", "cottage", "castle_cottage.glb")
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)

    mats = build_materials()
    sb = SceneBuilder(mats)

    for pname in (
        "place_mirror", "place_wardrobe", "place_stables", "place_eyrie",
        "place_gate", "place_courtyard", "plot_1", "plot_2", "plot_3", "plot_4",
        "cottage_house", "env_wall", "env_landscape",
    ):
        sb.ensure_parent(pname)

    build_landscape(sb)
    build_stone_wall(sb)
    build_cottage(sb)
    build_wardrobe_turret(sb)
    build_mirror(sb)
    spot_ground = build_stables(sb)
    spot_flying = build_eyrie(sb)
    build_gate_and_notice_board(sb)
    build_courtyard(sb)
    build_plots(sb)

    created, total_tris = sb.finalize_meshes()
    build_spots_and_cameras(spot_ground, spot_flying)

    bpy.ops.object.select_all(action="SELECT")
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
        export_cameras=True,
        export_lights=False,
        export_animations=False,
        export_skins=False,
        export_morph=False,
    )

    size_bytes = os.path.getsize(out_glb)
    elapsed = time.time() - t0
    print(f"[castle_cottage] Exported: {out_glb}")
    print(f"[castle_cottage] Meshes: {len(created)} | Triangles: {total_tris:,} (budget < 200,000)")
    print(f"[castle_cottage] File size: {size_bytes / (1024 * 1024):.2f} MB (budget < 15 MB) | Build time: {elapsed:.2f}s")
    if total_tris >= 200_000:
        raise RuntimeError(f"Triangle budget exceeded: {total_tris} >= 200,000")
    if size_bytes >= 15 * 1024 * 1024:
        raise RuntimeError(f"GLB size budget exceeded: {size_bytes} bytes")


if __name__ == "__main__":
    main()
