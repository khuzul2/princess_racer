#!/usr/bin/env python3
"""
Builder for the one-piece dresses (bodice and skirt in one continuous mesh).

Every dress is one sheet that runs from the neckline to the hem, so there is no gap and no overlap at the waist.
The body data, the clearance passes, the morph transfer, the outline bake, the GLB export and the GLB checks are
the ones of `fit_garment_to_princess.py`. This file only adds what a dress needs on top of them:
a smooth tailoring form of the torso, a sheet with a free texture layout per strip, and a skinning that blends
from the torso bones into the 32-bone skirt cage.

Run it with Blender, or with the `bpy` Python package:
  blender --background --factory-startup --python-exit-code 1 --python tools/blender_mcp/build_dresses.py
  ... -- --only dress_01a_rose_court_ballgown,dress_02a_meadow_sundress
  ... -- --only dress_01a_rose_court_ballgown --out-root /tmp/dresses --skip-manifest
"""

import argparse
import hashlib
import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clean_and_decimate as cad  # noqa: E402
import dress_coat_tucks  # noqa: E402
import fit_garment_to_princess as kit  # noqa: E402
import starbloom_gown  # noqa: E402
import starbloom_skirt  # noqa: E402

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))

# A dress replaces a top and a bottom, so it may use both of their triangle budgets.
DRESS_TRI_BUDGET = kit.SLOT_TRI_BUDGETS["INNER_TOP"] + kit.SLOT_TRI_BUDGETS["BOTTOM"]
DRESS_SUBDIR = "layer4_dresses"
DRESS_CLEARANCE = kit.SLOT_OFFSETS["BOTTOM"]
ALL_SKIRT_CHAINS = [name for name, _angle in kit.SKIRT_CHAINS]

# Palette zones in UV2: x = secondary colour, y = trim colour.
PRIMARY = (0.0, 0.0)
SECONDARY = (1.0, 0.0)
TRIM = (0.0, 1.0)

# Weight tags. 0 and 8 mean the same as in the garment kit.
TAG_BODY = 0
TAG_TORSO = 8
TAG_DRESS = 20
TAG_SLEEVE = 21
TAG_FRILL = 22          # moves like TAG_BODY, and lies down flat under a coat
TAG_SLIM = 23           # a narrow skirt around both legs that moves with them
TAG_OPEN = 24           # like TAG_DRESS, for a skirt that is open at the back: `open_share` of the dress gives the angles

# Mesh parts for the morph transfer: cloth, and ornaments that must stay rigid.
PART_CLOTH = 1
PART_ORNAMENT = 5
PART_TRIM = 6           # flat ribbons and stars: sewn onto the cloth below them

# Texture rows of the couture atlas as UV.y. The atlas repeats, and UV.y at or below 0 never flutters in the wind,
# UV.y at or above 1 flutters fully. So a bodice may pick any row below 0 and a hem any row above 1.
V_BODICE_PLAIN = (-0.76, -0.16)
V_NECK_SCROLL = (-1.140, -1.018)
V_NECK_VINE = (-0.962, -0.786)
V_SKIRT_PLAIN = (0.225, 0.855)
V_HEM_SCROLL = (0.862, 0.982)
V_HEM_VINE = (1.040, 1.212)


# =============================================================================
# SMALL MATH HELPERS
# =============================================================================

def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def gauss(x: float, width: float) -> float:
    return math.exp(-((x / width) ** 2))


class Curve:
    """Monotone cubic curve through (x, y) points. It never overshoots, so a silhouette stays clean."""

    def __init__(self, points):
        pts = sorted(points)
        self.x = [float(p[0]) for p in pts]
        self.y = [float(p[1]) for p in pts]
        n = len(pts)
        slopes = [(self.y[i + 1] - self.y[i]) / (self.x[i + 1] - self.x[i]) for i in range(n - 1)]
        self.m = [slopes[0]] + [0.0] * (n - 2) + [slopes[-1]]
        for i in range(1, n - 1):
            a, b = slopes[i - 1], slopes[i]
            self.m[i] = 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)

    def __call__(self, x: float) -> float:
        if x <= self.x[0]:
            return self.y[0]
        if x >= self.x[-1]:
            return self.y[-1]
        i = 0
        while x > self.x[i + 1]:
            i += 1
        h = self.x[i + 1] - self.x[i]
        t = (x - self.x[i]) / h
        t2, t3 = t * t, t * t * t
        return (
            (2.0 * t3 - 3.0 * t2 + 1.0) * self.y[i] + (t3 - 2.0 * t2 + t) * h * self.m[i]
            + (-2.0 * t3 + 3.0 * t2) * self.y[i + 1] + (t3 - t2) * h * self.m[i + 1]
        )


# =============================================================================
# TAILORING FORM
# =============================================================================

class TailorForm:
    """
    Dressmaker's form of the princess: the torso without arms, where every height slice is a convex outline.
    Cloth cut on it spans the hollow between the breasts and along the spine, as real fabric does.
    Angles are measured from the front: 0 = front, +90 deg = her left side (-X), 180 deg = back.
    """

    N_ANG = 144
    Z_LO = 0.60
    Z_HI = 1.34
    N_Z = 75

    AXIS_Y = Curve([
        (0.60, 0.005), (0.86, 0.005), (0.90, 0.007), (0.94, 0.013), (0.98, 0.024), (1.02, 0.036),
        (1.06, 0.045), (1.14, 0.043), (1.20, 0.036), (1.24, 0.028), (1.30, 0.012), (1.34, 0.0),
    ])

    def __init__(self, ref):
        self.ref = ref
        arm_keys = ("UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")
        arm_w = [sum(w for bn, w in wl if any(k in bn for k in arm_keys)) for wl in ref.vert_weights]
        torso_tris = [t for t in ref.tris if max(arm_w[i] for i in t) < 0.5]
        self.torso_bvh = BVHTree.FromPolygons(ref.verts, torso_tris)
        angles = np.arange(self.N_ANG) * (2.0 * math.pi / self.N_ANG)
        cos_d = np.cos(angles[:, None] - angles[None, :])
        table = np.zeros((self.N_Z, self.N_ANG))
        for zi in range(self.N_Z):
            z = self._z_of(zi)
            axis = Vector((0.0, self.AXIS_Y(z), z))
            raw = np.full(self.N_ANG, np.nan)
            for ai, phi in enumerate(angles):
                d = self.direction(phi)
                hit, _n, _i, dist = self.torso_bvh.ray_cast(axis + d * 0.32, -d, 0.315)
                if hit is not None:
                    raw[ai] = 0.32 - dist
            good = ~np.isnan(raw)
            raw = np.interp(angles, angles[good], raw[good], period=2.0 * math.pi)
            # Convex outline from the support function
            support = (raw[None, :] * cos_d).max(axis=1)
            with np.errstate(divide="ignore"):
                cand = np.where(cos_d > 0.12, support[:, None] / np.maximum(cos_d, 0.12), np.inf)
            table[zi] = cand.min(axis=0)
        # Soft smoothing. Where it would cut into the body (over the bust), a smooth bump brings the form back out.
        raw = table
        table = self._soften(raw)
        for _ in range(4):
            table = table + 1.25 * self._soften(np.maximum(raw - table, 0.0), 2.0)
        self.table = np.maximum(table, raw)

    @staticmethod
    def _soften(table, angle_sigma: float = 0.0):
        """Gaussian blur over the height, and over the angle when `angle_sigma` (in samples of 2.5 degrees) is above 0."""
        kernel = np.exp(-0.5 * (np.arange(-3, 4) / 1.25) ** 2)
        kernel /= kernel.sum()
        padded = np.pad(table, ((3, 3), (0, 0)), mode="edge")
        out = np.stack([(padded[i:i + 7] * kernel[:, None]).sum(axis=0) for i in range(table.shape[0])])
        if angle_sigma > 0.0:
            weights = np.exp(-0.5 * (np.arange(-6, 7) / angle_sigma) ** 2)
            weights /= weights.sum()
            out = sum(w * np.roll(out, k - 6, axis=1) for k, w in enumerate(weights))
        return out

    @classmethod
    def _z_of(cls, zi: int) -> float:
        return cls.Z_LO + (cls.Z_HI - cls.Z_LO) * zi / (cls.N_Z - 1)

    @staticmethod
    def direction(phi: float) -> Vector:
        return Vector((-math.sin(phi), math.cos(phi), 0.0))

    def radius(self, z: float, phi: float) -> float:
        zf = max(0.0, min(self.N_Z - 1.001, (z - self.Z_LO) / (self.Z_HI - self.Z_LO) * (self.N_Z - 1)))
        af = (phi / (2.0 * math.pi) * self.N_ANG) % self.N_ANG
        if af >= self.N_ANG:                     # an angle just below zero can be rounded up to the full circle
            af = 0.0
        z0, a0 = int(zf), int(af)
        ft, fa = zf - z0, af - a0
        a1 = (a0 + 1) % self.N_ANG
        top = self.table[z0, a0] * (1.0 - fa) + self.table[z0, a1] * fa
        bot = self.table[z0 + 1, a0] * (1.0 - fa) + self.table[z0 + 1, a1] * fa
        return float(top * (1.0 - ft) + bot * ft)

    def axis(self, z: float) -> Vector:
        return Vector((0.0, self.AXIS_Y(z), z))

    def point(self, z: float, phi: float, offset: float) -> Vector:
        """Point on the cloth, `offset` outside the form. A flat facet cuts the round bust, so it gets 3.5 mm more there."""
        turn = abs(math.remainder(phi, 2.0 * math.pi)) - math.radians(35.0)
        ease = 0.0035 * gauss(z - 1.198, 0.045) * gauss(turn, math.radians(26.0))
        return self.axis(z) + self.direction(phi) * (self.radius(z, phi) + offset + ease)

    def skin(self, z: float, phi: float, offset: float) -> Vector:
        """Point on the real torso skin, in the hollows too. The edge of a bodice turns in to it, so no gap shows."""
        axis, d = self.axis(z), self.direction(phi)
        hit, _n, _i, dist = self.torso_bvh.ray_cast(axis + d * 0.32, -d, 0.315)
        r = self.radius(z, phi)
        if hit is not None:
            r = min(r, 0.32 - dist)
        return axis + d * (r + offset)


class SkirtShell:
    """
    Skirt silhouette without folds: the body outline at the waist fades into a round skirt below the hips.
    `flare` = extra radius over the height, `back` = share of extra flare at the back, `bustle` = padding over the seat,
    `hands` = how far the front sides are held in where the lowered hands hang.
    """

    HANDS_Z, HANDS_PHI = 0.84, math.radians(68.0)

    def __init__(self, form, base: float, flare: Curve, circle: float = 0.133, fade=(1.00, 0.80), back: float = 0.10,
                 bustle: float = 0.0, hands: float = 0.0):
        self.form, self.base, self.flare, self.circle = form, base, flare, circle
        self.fade, self.back, self.bustle, self.hands = fade, back, bustle, hands

    def radius(self, z: float, phi: float) -> float:
        rear = max(0.0, -math.cos(phi)) ** 1.5
        turn = abs(math.remainder(phi, 2.0 * math.pi)) - self.HANDS_PHI
        hold = 1.0 - self.hands * gauss(turn, math.radians(40.0)) * gauss(z - self.HANDS_Z, 0.10)
        body = lerp(self.form.radius(max(0.86, z), phi), self.circle, smoothstep(self.fade[0], self.fade[1], z))
        return (body + self.base + self.flare(z) * (1.0 + self.back * rear) * hold
                + self.bustle * rear * gauss(z - 0.88, 0.10))

    def point(self, z: float, phi: float, extra: float = 0.0) -> Vector:
        return self.form.axis(z) + self.form.direction(phi) * (self.radius(z, phi) + extra)


class NearBVH:
    """
    Body surface that only answers within reach. The kit decides "inside the body" by the normal of the nearest
    triangle. For cloth far away from the body, such as a wide hem next to a toe, that answer is wrong.
    """

    REACH = 0.06

    def __init__(self, bvh):
        self._bvh = bvh

    def find_nearest(self, point):
        return self._bvh.find_nearest(point, self.REACH)

    def ray_cast(self, *args):
        return self._bvh.ray_cast(*args)


# =============================================================================
# SHEETS, RUFFLES AND ORNAMENTS
# =============================================================================

class Sheet:
    """
    A cloth sheet built row by row from top to bottom. Columns run from the front to her left side, the back and
    her right side. Each strip between two rows has its own texture rows, its own texture columns and its own colours.
    A row may have twice as many columns as the row above it, which gives a skirt more folds than the bodice.
    `convex` splits every quad along its outer diagonal, so cloth that lies close on a round shoulder does not cut into it.
    """

    def __init__(self, gb, tag: int = TAG_DRESS, part: int = PART_CLOTH, closed: bool = True, inside_out: bool = False,
                 convex: bool = False):
        self.gb = gb
        self.tag = tag
        self.part = part
        self.closed = closed
        self.inside_out = inside_out
        self.convex = convex
        self.verts = None

    def _make_row(self, points):
        """New vertices for a row of points. Vertices that already exist are taken as they are, which joins two sheets."""
        if isinstance(points[0], bmesh.types.BMVert):
            return list(points)
        row = []
        for p in points:
            bv = self.gb.bm.verts.new(p)
            bv[self.gb.wtag] = self.tag
            bv[self.gb.slayer] = self.part
            row.append(bv)
        return row

    def start(self, points):
        self.verts = self._make_row(points)
        return self

    def to(self, points, v, colour=PRIMARY, u=None, repeat: float = 1.0, mat: str = "mat_cloth", fan=None):
        """
        Add the next row. `v` = (UV.y of the upper row, UV.y of the lower row).
        `colour` = a palette zone, or a function of the column index of the finer row.
        `fan` is for a row with twice the columns: a function of the upper column that returns 1 or -1 where the two lower
        columns start from the right or left upper corner alone (a godet that begins in a point), and 0 elsewhere.
        `u` = texture columns: a function that gives UV.x at both sides of a column of the finer row, or a pair of
        them (for the upper and the lower row). Without it the texture runs evenly around, `repeat` times.
        """
        upper = self.verts
        lower = self._make_row(points)
        n_up = len(upper) if self.closed else len(upper) - 1
        n_lo = len(lower) if self.closed else len(lower) - 1
        split = n_lo // n_up
        assert split in (1, 2) and n_lo == n_up * split, "A row may only keep or double the number of columns"
        if u is None:
            u = edges_u([repeat * c / n_lo for c in range(n_lo + 1)])
        u_up, u_lo = u if isinstance(u, tuple) else (u, u)
        for c in range(n_up):
            up0, up1 = upper[c], upper[(c + 1) % len(upper)]
            a0, a1 = (u_up(split * c)[0], v[0]), (u_up(split * c + split - 1)[1], v[0])
            if split == 1:
                lo0, lo1 = lower[c], lower[(c + 1) % len(lower)]
                b0, b1 = ((x, v[1]) for x in u_lo(c))
                self._face([up0, lo0, lo1, up1], [a0, b0, b1, a1], colour, c, mat)
            else:
                lo0, lom, lo1 = lower[2 * c], lower[2 * c + 1], lower[(2 * c + 2) % len(lower)]
                b0, bm, b1 = (u_lo(2 * c)[0], v[1]), (u_lo(2 * c)[1], v[1]), (u_lo(2 * c + 1)[1], v[1])
                tip = fan(c) if fan is not None else 0
                if tip > 0:
                    self._face([up0, lo0, up1], [a0, b0, a1], colour, 2 * c - 1, mat)
                    self._face([up1, lo0, lom], [a1, b0, bm], colour, 2 * c, mat)
                    self._face([up1, lom, lo1], [a1, bm, b1], colour, 2 * c + 1, mat)
                elif tip < 0:
                    self._face([up0, lo0, lom], [a0, b0, bm], colour, 2 * c, mat)
                    self._face([up0, lom, lo1], [a0, bm, b1], colour, 2 * c + 1, mat)
                    self._face([up0, lo1, up1], [a0, b1, a1], colour, 2 * c + 2, mat)
                else:
                    self._face([up0, lo0, lom], [a0, b0, bm], colour, 2 * c, mat)
                    self._face([up0, lom, up1], [a0, bm, a1], colour, 2 * c, mat)
                    self._face([up1, lom, lo1], [a1, bm, b1], colour, 2 * c + 1, mat)
        self.verts = lower
        return self

    def _face(self, verts, uvs, colour, col, mat):
        zone = colour(col) if callable(colour) else colour
        if self.convex and len(verts) == 4:
            a, b, c, d = (bv.co for bv in verts)
            outward = (c - a).cross(d - b)
            k = 0 if (a + c - b - d).dot(outward) >= 0.0 else 1
            for ring in ((k, k + 1, k + 2), (k, k + 2, (k + 3) % 4)):
                add_face(self.gb, [verts[i] for i in ring], [uvs[i] for i in ring], zone, mat, self.inside_out)
        else:
            add_face(self.gb, verts, uvs, zone, mat, self.inside_out)


def edges_u(values):
    """Texture columns from one UV.x value per column edge."""
    return lambda c: (values[c], values[c + 1])


def mirror_u(half_fn, n: int):
    """Texture columns for all `n` columns from a function for the columns on her left side. The right side mirrors them."""
    return lambda c: half_fn(c) if c < n // 2 else tuple(reversed(half_fn(n - 1 - c)))


def arc_u(points, per_metre: float):
    """Texture columns by true length along a closed row, mirrored at the front, so that motifs keep their shape."""
    n = len(points)
    acc = [0.0]
    for c in range(n // 2):
        acc.append(acc[-1] + (points[c + 1] - points[c]).length * per_metre)
    return edges_u([acc[min(c, n - c)] for c in range(n + 1)])


def gore_u(x0: float, x1: float, gore: int = 0):
    """
    Texture columns inside one gore of cloth, x = 0..1 from seam to seam. The atlas has a gold seam every 1/8.
    A gore uses the cloth between two of them, so no gold line crosses the skirt and patterns run on without a mirror.
    """
    lo, hi = 1.0 / 16.0 + 0.012, 3.0 / 16.0 - 0.012
    return gore / 8.0 + lerp(lo, hi, x0), gore / 8.0 + lerp(lo, hi, x1)


def one_gore_u(c: int):
    """Texture columns for small parts: one whole gore per column. The weave gets so fine there that it reads as smooth cloth."""
    return gore_u(0.0, 1.0, c)


def fold_u(f: float, width: float):
    """One gore per gathered fold. `f` = position in folds with the ridges at whole numbers, `width` = column width in folds."""
    gore = math.floor(f + 0.5 + 1e-6)
    x = f + 0.5 - gore
    return gore_u(x, x + width, gore)


def add_face(gb, verts, uvs, zone, mat: str = "mat_cloth", inside_out: bool = False):
    if inside_out:
        # The first corner stays first: a quad is split from there, so a lining gets the same diagonals as the cloth outside
        verts, uvs = [verts[0]] + list(reversed(verts[1:])), [uvs[0]] + list(reversed(uvs[1:]))
    if len(set(verts)) < 3:
        return
    try:
        face = gb.bm.faces.new(verts)
    except ValueError:
        return
    face.material_index = gb.mat_idx(mat)
    face.smooth = True
    for loop, uv in zip(face.loops, uvs):
        loop[gb.uv0].uv = uv
        loop[gb.uv1].uv = zone


def tag_new_verts(gb, first_index: int, tag: int, part: int):
    """Give all vertices that were added since `first_index` the same weight tag and mesh part."""
    gb.bm.verts.ensure_lookup_table()
    for i in range(first_index, len(gb.bm.verts)):
        gb.bm.verts[i][gb.wtag] = tag
        gb.bm.verts[i][gb.slayer] = part


def frame_for(forward: Vector, up_hint: Vector = Vector((0.0, 0.0, 1.0))):
    fwd = forward.normalized()
    right = fwd.cross(up_hint)
    if right.length < 1e-4:
        right = Vector((1.0, 0.0, 0.0))
    right.normalize()
    return right, right.cross(fwd).normalized(), fwd


def add_bow(gb, center: Vector, forward: Vector, size: float, zone=SECONDARY, knot_zone=TRIM, tag: int = TAG_TORSO,
            droop: float = 0.10, up_hint: Vector = Vector((0.0, 0.0, 1.0)), n_len: int = 5, n_up: int = 4,
            with_back: bool = True, part: int = PART_ORNAMENT, tails: float = 0.0):
    """
    A full satin bow: two pillowed loops with creases that run into the knot. `size` = half its width.
    `with_back=False` leaves out the hidden rear of the loops, for small bows that sit flat on the cloth.
    `tails` adds two short pointed ends of that length (in sizes).
    """
    gb.bm.verts.ensure_lookup_table()
    first = len(gb.bm.verts)
    right, up, fwd = frame_for(forward, up_hint)
    sides = (1.0, -1.0) if with_back else (1.0,)
    for sgn in (-1.0, 1.0):
        verts = {}
        for side in sides:
            for i in range(n_len + 1):
                t = i / n_len
                # Loop outline: narrow at the knot, full near the outer third, rounded end
                half_h = size * (0.12 + 0.44 * math.sin(math.pi * min(1.0, t * 0.80 + 0.02)) ** 0.9 + 0.06 * t)
                if i == n_len:
                    half_h *= 0.80
                depth = size * 0.19 * math.sin(math.pi * (0.10 + 0.84 * t)) ** 0.8
                for j in range(n_up + 1):
                    if side < 0.0 and (j in (0, n_up) or i == n_len):
                        verts[(side, i, j)] = verts[(1.0, i, j)]
                        continue
                    s = 2.0 * j / n_up - 1.0
                    bulge = math.sqrt(max(0.0, 1.0 - (abs(s) ** 2.4)))
                    crease = 0.22 * math.cos(s * math.pi * 1.5) * (1.0 - t) if side > 0.0 else 0.0
                    verts[(side, i, j)] = gb.bm.verts.new(
                        center
                        + right * (sgn * size * (0.06 + 0.94 * t * (1.0 - 0.24 * t * s * s)))
                        + up * (s * half_h - droop * size * t * t + 0.05 * size * math.sin(t * math.pi))
                        + fwd * (depth * (bulge * (1.0 if side > 0.0 else -0.55) + crease * 0.6) + size * 0.06)
                    )
        for side in sides:
            for i in range(n_len):
                for j in range(n_up):
                    ring = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
                    quad = [verts[(side, ii, jj)] for ii, jj in ring]
                    uv = [(0.20 + 0.05 * jj, -0.60 + 0.06 * ii) for ii, jj in ring]
                    add_face(gb, quad, uv, zone, inside_out=(sgn * side > 0.0))
    # Knot: a small pillow
    ring_n = 6 if with_back else 4
    rings = []
    for h, rad in ((-0.17, 0.080), (-0.06, 0.125), (0.06, 0.125), (0.17, 0.080)) if with_back else ((-0.15, 0.11), (0.15, 0.11)):
        ring = []
        for k in range(ring_n):
            a = 2.0 * math.pi * (k + 0.5) / ring_n if with_back else math.pi * k / (ring_n - 1)
            ring.append(gb.bm.verts.new(
                center + up * (h * size) + right * (math.cos(a) * rad * size)
                + fwd * (size * 0.10 + math.sin(a) * rad * size * 1.35)))
        rings.append(ring)
    n_seg = ring_n if with_back else ring_n - 1
    for r in range(len(rings) - 1):
        for k in range(n_seg):
            kn = (k + 1) % ring_n
            add_face(gb, [rings[r][k], rings[r + 1][k], rings[r + 1][kn], rings[r][kn]],
                     [(0.30, -0.50), (0.30, -0.48), (0.32, -0.48), (0.32, -0.50)], knot_zone, inside_out=True)
    # Short tails that leave the knot downwards
    if tails > 0.0:
        for sgn in (-1.0, 1.0):
            prev = None
            for t, wid in ((0.0, 0.07), (0.55, 0.15), (1.0, 0.20)):
                mid = center + right * (sgn * size * (0.10 + 0.52 * t)) - up * (size * tails * t) + fwd * (size * 0.05)
                pair = [gb.bm.verts.new(mid - right * (wid * size) - up * (sgn * 0.10 * t * size)),
                        gb.bm.verts.new(mid + right * (wid * size) + up * (sgn * 0.10 * t * size))]
                if prev is not None:
                    add_face(gb, [prev[0], pair[0], pair[1], prev[1]],
                             [(0.20, -0.60), (0.20, -0.52), (0.26, -0.52), (0.26, -0.60)], zone, inside_out=True)
                prev = pair
    tag_new_verts(gb, first, tag, part)


def add_ribbon(gb, path, facing, widths, zone=SECONDARY, v=(-0.70, -0.30), tag: int = TAG_DRESS,
               part: int = PART_TRIM, cup: float = 0.0, swallow: float = 0.0, mat: str = "mat_cloth"):
    """
    A ribbon along `path`. `facing` gives the outward direction at every point, `widths` the half widths.
    It has a middle ridge (`cup`), and a swallow-tail end when `swallow` is above 0.
    """
    n = len(path)
    rows = []
    for i in range(n):
        if i == 0:
            along = path[1] - path[0]
        elif i == n - 1:
            along = path[-1] - path[-2]
        else:
            along = path[i + 1] - path[i - 1]
        along.normalize()
        across = facing[i].cross(along)
        across.normalize()
        end = swallow if i == n - 1 else 0.0
        rows.append([
            path[i] - across * widths[i] + along * end,
            path[i] + facing[i].normalized() * cup - along * end * 0.6,
            path[i] + across * widths[i] + along * end,
        ])
    verts = []
    for row in rows:
        vr = []
        for p in row:
            bv = gb.bm.verts.new(p)
            bv[gb.wtag] = tag
            bv[gb.slayer] = part
            vr.append(bv)
        verts.append(vr)
    for i in range(n - 1):
        v0, v1 = lerp(v[0], v[1], i / (n - 1)), lerp(v[0], v[1], (i + 1) / (n - 1))
        for j in range(2):
            quad = [verts[i][j], verts[i][j + 1], verts[i + 1][j + 1], verts[i + 1][j]]
            u0, u1 = one_gore_u(j)
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            # Point the face along `facing`
            nrm = (rows[i][j + 1] - rows[i][j]).cross(rows[i + 1][j] - rows[i][j])
            add_face(gb, quad, uvs, zone, mat, inside_out=nrm.dot(facing[i]) < 0.0)


def add_rosette(gb, center: Vector, forward: Vector, size: float, zone=SECONDARY, heart=TRIM, tag: int = TAG_DRESS,
                petals: int = 5):
    """A small satin rose: two rings of overlapping petals and a bud. `size` = radius."""
    gb.bm.verts.ensure_lookup_table()
    first = len(gb.bm.verts)
    right, up, fwd = frame_for(forward)
    for r_in, r_out, lift_in, lift_out, offset in ((0.30, 1.00, 0.10, 0.10, 0.0), (0.10, 0.66, 0.34, 0.42, 0.5)):
        for k in range(petals):
            a = 2.0 * math.pi * (k + offset) / petals
            w = math.pi / petals * 1.18
            mid = right * math.cos(a) + up * math.sin(a)
            lft = right * math.cos(a - w) + up * math.sin(a - w)
            rgt = right * math.cos(a + w) + up * math.sin(a + w)
            pts = [
                center + mid * (r_in * size) + fwd * (lift_in * size * 0.6),
                center + lft * (r_out * size * 0.80) + fwd * (lift_out * size),
                center + mid * (r_out * size) + fwd * (lift_out * size * 1.55),
                center + rgt * (r_out * size * 0.80) + fwd * (lift_out * size * 1.25),
            ]
            vs = [gb.bm.verts.new(p) for p in pts]
            add_face(gb, vs, [(0.30, -0.50), (0.28, -0.46), (0.30, -0.44), (0.32, -0.46)], zone, inside_out=True)
    bud = [gb.bm.verts.new(center + (right * math.cos(2.0 * math.pi * k / 5) + up * math.sin(2.0 * math.pi * k / 5))
                           * (0.22 * size) + fwd * (0.46 * size)) for k in range(5)]
    tip = gb.bm.verts.new(center + fwd * (0.74 * size))
    for k in range(5):
        add_face(gb, [bud[k], bud[(k + 1) % 5], tip], [(0.30, -0.50), (0.31, -0.50), (0.305, -0.48)], heart, inside_out=True)
    tag_new_verts(gb, first, tag, PART_ORNAMENT)


def add_star(gb, surface, z: float, phi: float, size: float, points: int = 5, turn: float = 0.0, zone=TRIM,
             lift: float = 0.0035, waist: float = 0.42, tag: int = TAG_DRESS):
    """A star that is sewn onto the skirt. `surface(z, phi, extra)` gives a point on the cloth. `size` = radius."""
    centre = surface(z, phi, 0.0)
    r = max(0.05, (centre - Vector((0.0, centre.y * 0.0, centre.z))).length)
    ring = []
    for k in range(2 * points):
        a = turn + math.pi * k / points
        rad = size if k % 2 == 0 else size * waist
        ring.append(gb.bm.verts.new(surface(z + rad * math.cos(a), phi + rad * math.sin(a) / r, lift)))
    tip = gb.bm.verts.new(surface(z, phi, lift + 0.12 * size))
    for bv in ring + [tip]:
        bv[gb.wtag] = tag
        bv[gb.slayer] = PART_TRIM
    outward = (tip.co - Vector((0.0, 0.0, tip.co.z))).normalized()
    for k in range(2 * points):
        tri = [tip, ring[k], ring[(k + 1) % (2 * points)]]
        nrm = (tri[1].co - tri[0].co).cross(tri[2].co - tri[0].co)
        add_face(gb, tri, [(0.12, -0.50), (0.11, -0.47), (0.13, -0.47)], zone, inside_out=nrm.dot(outward) < 0.0)


def add_button(gb, centre: Vector, radius: float, zone=TRIM, mat: str = "mat_cloth", tag: int = TAG_TORSO,
               depth: float = 0.55, segs: int = 6):
    """A small domed button. It faces the front or the back, so its short axis is Y."""
    gb.bm.verts.ensure_lookup_table()
    first = len(gb.bm.verts)
    gb.add_gem_or_button(centre, radius, radius * depth, radius, mat=mat, uv2=zone, uv_y=-0.50, wtag=tag, segs=segs)
    tag_new_verts(gb, first, tag, PART_ORNAMENT)


# =============================================================================
# CLOTH THAT LIES ON THE SKIN: STRAPS AND FRILLS
# =============================================================================

def skin_path(bvh, controls, offset: float, n: int):
    """A smooth path on the skin through the control points. Returns n + 1 positions `offset` above it and the normals."""
    pts = [controls[0]] + list(controls) + [controls[-1]]
    spans = len(controls) - 1
    path, facing = [], []
    for i in range(n + 1):
        x = spans * i / n
        k = min(spans - 1, int(x))
        t = x - k
        p0, p1, p2, p3 = pts[k], pts[k + 1], pts[k + 2], pts[k + 3]
        p = 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
                   + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
        loc, nrm, _i, _d = bvh.find_nearest(p)
        path.append(loc + nrm * offset)
        facing.append(nrm.copy())
    # Skin normals jump from triangle to triangle, cloth does not
    for _ in range(2):
        facing = [facing[0]] + [(facing[i - 1] + facing[i] * 2.0 + facing[i + 1]).normalized()
                                for i in range(1, n)] + [facing[-1]]
    return path, facing


def add_skin_strip(gb, bvh, path, facing, reach, lift, colour=PRIMARY, v=(-0.70, -0.30), side: int = 0,
                   tag: int = TAG_BODY, part: int = PART_CLOTH, u=(0.080, 0.170), smooth: int = 0):
    """
    A strip of cloth along a skin path. `reach(i)` = distances of its edges from the path, `lift(i)` = their height above
    the skin. With `side` = -1 or 1 a positive distance points away from the neck on that side of the body.
    `u` = UV.x at both edges of the strip, or a function that gives it at both sides of a column.
    """
    n = len(path) - 1
    points = []
    for i in range(n + 1):
        along = (path[min(n, i + 1)] - path[max(0, i - 1)]).normalized()
        across = facing[i].cross(along).normalized()
        if side and across.x * side < 0.0:
            across = -across
        row = []
        for dist, height in zip(reach(i), lift(i)):
            loc, nrm, _i, _d = bvh.find_nearest(path[i] + across * dist)
            row.append(loc + nrm.lerp(facing[i], 0.5).normalized() * height)
        points.append(row)
    m = len(points[0]) - 1
    # Even out small jumps of the skin along the strip, and stay clear of it
    for _ in range(smooth):
        points = [points[0]] + [[points[i][j].lerp((points[i - 1][j] + points[i + 1][j]) * 0.5, 0.6) for j in range(m + 1)]
                                for i in range(1, n)] + [points[-1]]
    rows = []
    for i in range(n + 1):
        row = []
        for j, height in enumerate(lift(i)):
            p = points[i][j]
            loc, nrm, _i, _d = bvh.find_nearest(p)
            short = 0.85 * height - (p - loc).dot(nrm)
            bv = gb.bm.verts.new(p + nrm * max(0.0, short))
            bv[gb.wtag] = tag
            bv[gb.slayer] = part
            row.append(bv)
        rows.append(row)
    for i in range(n):
        v0, v1 = lerp(v[0], v[1], i / n), lerp(v[0], v[1], (i + 1) / n)
        for j in range(m):
            u0, u1 = u(j) if callable(u) else (lerp(u[0], u[1], j / m), lerp(u[0], u[1], (j + 1) / m))
            quad = [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
            nrm = (quad[1].co - quad[0].co).cross(quad[3].co - quad[0].co)
            zone = colour(j) if callable(colour) else colour
            add_face(gb, quad, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], zone, inside_out=nrm.dot(facing[i]) < 0.0)


# =============================================================================
# SLEEVES
# =============================================================================

class ArmForm:
    """Measured arm radius around the upper arm, so a sleeve follows the arm and not a fixed tube."""

    def __init__(self, ref):
        self.ref = ref

    def frame(self, t: float, side: int):
        """
        Centre, tangent, outward direction (up and away from the body) and its cross vector at t (0 = shoulder,
        0.5 = elbow). The cross vector points to the front on her right side and to the back on her left side.
        """
        return self.ref.arm_center_and_frame(t, side)

    def skin_radius(self, t: float, side: int, ang: float) -> float:
        c, _tang, up, fwd = self.frame(t, side)
        d = up * math.cos(ang) + fwd * math.sin(ang)
        hit, _n, _i, dist = self.ref.bvh.ray_cast(c, d, 0.075)
        return dist if hit is not None else 0.050


def add_sleeve(gb, arm: ArmForm, side: int, rows, n_col: int = 16):
    """
    A sleeve from the shoulder down. Each row is a dict:
      t = position on the arm, slant = how much further up the outer side starts, off = distance to the skin,
      puff = extra fullness on the outer side, gather = depth of the small folds,
      and for the strip above the row: v, colour, repeat.
    The outer side is full and the underarm stays slim, so a lowered arm does not cut into the bodice.
    """
    sheet = Sheet(gb, tag=TAG_SLEEVE, closed=True)
    for ri, row in enumerate(rows):
        pts = []
        for i in range(n_col):
            ang = 2.0 * math.pi * i / n_col
            t = row["t"] - row.get("slant", 0.0) * math.cos(ang)
            c, _tang, up, fwd = arm.frame(t, side)
            outer = 0.22 + 0.78 * (0.5 + 0.5 * math.cos(ang)) ** 0.8
            r = arm.skin_radius(t, side, ang) + row["off"] + row.get("puff", 0.0) * outer
            r += row.get("gather", 0.0) * (1.0 if i % 2 else -1.0) * outer
            pts.append(c + (up * math.cos(ang) + fwd * math.sin(ang)) * r)
        if ri == 0:
            sheet.start(pts)
        else:
            sheet.to(pts, row["v"], row.get("colour", PRIMARY), repeat=row.get("repeat", 1.0))


# =============================================================================
# BREECHES UNDER AN OPEN SKIRT
# =============================================================================

def add_breeches(gb, ref, form, z_waist: float, z_rows, colour=SECONDARY, band=TRIM, frill: bool = False):
    """
    Fitted breeches as one piece: a ring around the hips that divides at the crotch into two legs. `z_rows` = heights of
    the leg rows down to the hem, which gets a band at the knee, or with `frill` a narrow band and a lace frill.
    """
    n_hip, inner = 24, 3
    half = n_hip // 2
    n_leg = half + 1 + inner
    z_fork = 0.862

    def room(z: float) -> float:
        """Height above the skin. Thick tights fit under the cloth, and at the knee it lies close, for tall boots."""
        return 0.0066 + 0.0034 * smoothstep(0.62, 0.68, z)

    def cloth_u(c: int):
        return gore_u((c % 2) / 2.0, (c % 2 + 1) / 2.0, c // 2)

    def v_of(z: float) -> float:
        return -0.74 + (z_waist - z) * 1.35

    hips = Sheet(gb, tag=TAG_BODY, convex=True)
    hip_rows = [z_waist, 0.5 * (z_waist + z_fork), z_fork]
    for zi, z in enumerate(hip_rows):
        row = [form.point(z, 2.0 * math.pi * c / n_hip, room(z) - 0.0012) for c in range(n_hip)]
        if zi == 0:
            hips.start(row)
        else:
            hips.to(row, (v_of(hip_rows[zi - 1]), v_of(z)), colour, u=cloth_u)
    fork = hips.verts
    crotch = hips._make_row([Vector((0.0, 0.044, 0.8300)), Vector((0.0, -0.006, 0.8330)), Vector((0.0, -0.052, 0.8450))])

    def leg_row(z: float, side: int, offset: float, wave: float = 0.0):
        """The ring starts at the front seam. It runs over the outer side to the back seam, and back along the inner side."""
        centre = ref.leg_center(z, side)
        pts = []
        for k in range(n_leg):
            deg = -40.0 + 255.0 * k / half if k <= half else 215.0 + 105.0 * (k - half) / (inner + 1)
            d = Vector((side * math.sin(math.radians(deg)), math.cos(math.radians(deg)), 0.0))
            hit, _n, _i, dist = ref.bvh.ray_cast(centre, d, 0.12)
            p = centre + d * ((dist if hit is not None else 0.075) + offset + (wave if k % 2 else -wave))
            pts.append(Vector((side * max(0.0014, side * p.x), p.y, z)))
        return pts

    for side in (-1, 1):
        # Rings run from the front to her left side, so the ring of the right leg is turned round
        def turned(ring):
            return ring if side < 0 else [ring[0]] + ring[:0:-1]
        outer = [fork[(c if side < 0 else -c) % n_hip] for c in range(half + 1)]
        leg = Sheet(gb, tag=TAG_BODY, convex=True)
        leg.start(turned(outer + crotch[::-1]))
        zs = [z_fork] + list(z_rows)
        for za, zb in zip(zs[:-1], zs[1:]):
            leg.to(turned(leg_row(zb, side, room(zb))), (v_of(za), v_of(zb)), colour, u=cloth_u)
        if frill:
            leg.to(turned(leg_row(zs[-1] - 0.008, side, room(zs[-1]) + 0.0010)), (-0.52, -0.50), band)
            leg.to(turned(leg_row(zs[-1] - 0.036, side, 0.0190, 0.0045)), (-0.30, -0.18), colour, u=one_gore_u)
        else:
            for dz, wide, v in ((0.002, 0.0100, -0.50), (-0.022, 0.0100, -0.46), (-0.020, 0.0050, -0.45)):
                leg.to(turned(leg_row(zs[-1] + dz, side, wide)), (v - 0.02, v), band)


# =============================================================================
# SKINNING
# =============================================================================

SKIRT_SEGMENT_Z = (0.86, 0.70, 0.55, 0.40)
_CHAINS_BY_ANGLE = sorted((ang % (2.0 * math.pi), name) for name, ang in kit.SKIRT_CHAINS)


def _add_weight(acc: dict, bone: str, w: float):
    if w > 1e-6:
        acc[bone] = acc.get(bone, 0.0) + w


def _triangle_weights(ref, loc: Vector, tri_index: int, rename) -> dict:
    i0, i1, i2 = ref.tris[tri_index]
    bary = kit._barycentric_weights(loc, ref.verts[i0], ref.verts[i1], ref.verts[i2])
    acc = {}
    for vi, bw in zip((i0, i1, i2), bary):
        for bn, w in ref.vert_weights[vi]:
            _add_weight(acc, rename(bn), w * bw)
    return acc


def _no_arms(bone: str) -> str:
    return "Hips" if any(k in bone for k in ("Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")) else bone


def _torso_only(bone: str) -> str:
    """The bodice follows the spine and the shoulders. Arms and thighs must not drag it along."""
    if any(k in bone for k in ("UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")):
        return "UpperChest"
    if any(k in bone for k in ("UpperLeg", "LowerLeg", "Foot", "Toes")):
        return "Hips"
    return bone


# In the saddle the game lets the side-front chain of the skirt cage (60 degrees from the front) fall in front of the
# thigh and the side-back chain (120 degrees) behind it. These tables give every angle of the cloth its angle in the
# cage, in degrees. A closed skirt changes from one chain to the other behind the leg.
CLOSED_SHARE = ((0.0, 0.0), (20.0, 20.0), (44.0, 60.0), (100.0, 60.0), (130.0, 120.0), (160.0, 160.0), (180.0, 180.0))
# With side slits the front panels belong to the first chain alone and the back panel to the second one.
SIDE_SLIT = math.radians(70.0)
SLIT_SHARE = ((0.0, 0.0), (20.0, 20.0), (44.0, 60.0), (69.8, 60.0), (70.2, 120.0), (130.0, 120.0), (160.0, 160.0), (180.0, 180.0))


def _saddle_angle(phi: float, share) -> float:
    a = abs(math.degrees(phi))
    for (a0, b0), (a1, b1) in zip(share[:-1], share[1:]):
        if a <= a1:
            return math.copysign(math.radians(lerp(b0, b1, (a - a0) / (a1 - a0))), phi)
    return phi


def _cage_weights(co: Vector, single_segment: bool, share) -> dict:
    """Weights in the 32-bone skirt cage, linear between the two neighbouring chains and along the chain."""
    phi = _saddle_angle(math.atan2(-co.x, co.y), share)
    ang = (0.5 * math.pi + phi) % (2.0 * math.pi)
    n = len(_CHAINS_BY_ANGLE)
    pair = None
    for i in range(n):
        a0, name0 = _CHAINS_BY_ANGLE[i]
        a1, name1 = _CHAINS_BY_ANGLE[(i + 1) % n]
        span = (a1 - a0) % (2.0 * math.pi)
        d = (ang - a0) % (2.0 * math.pi)
        if d <= span:
            pair = ((name0, 1.0 - d / span), (name1, d / span))
            break
    if single_segment or co.z >= SKIRT_SEGMENT_Z[0]:
        segments = ((1, 1.0),)
    elif co.z <= SKIRT_SEGMENT_Z[3]:
        segments = ((4, 1.0),)
    else:
        k = next(i for i in range(3) if co.z >= SKIRT_SEGMENT_Z[i + 1])
        f = (SKIRT_SEGMENT_Z[k] - co.z) / (SKIRT_SEGMENT_Z[k] - SKIRT_SEGMENT_Z[k + 1])
        segments = ((k + 1, 1.0 - f), (k + 2, f))
    acc = {}
    for chain, cw in pair:
        for seg, sw in segments:
            _add_weight(acc, f"{chain}_{seg:02d}", cw * sw)
    return acc


def _dress_weights(ref, co: Vector, cloth_from, share) -> dict:
    """Torso above the hips, skirt cage below, with a soft change between the two heights of `cloth_from`."""
    skirt = smoothstep(cloth_from[0], cloth_from[1], co.z)
    acc = {}
    if skirt < 1.0:
        loc, _n, tri, _d = ref.bvh.find_nearest(co)
        torso = _triangle_weights(ref, loc, tri, _torso_only)
        if skirt > 0.0:
            top = sorted(torso.items(), key=lambda x: -x[1])[:2]
            total = sum(w for _b, w in top)
            torso = {b: w / total for b, w in top}
        for bn, w in torso.items():
            _add_weight(acc, bn, w * (1.0 - skirt))
    if skirt > 0.0:
        for bn, w in _cage_weights(co, skirt < 1.0, share).items():
            _add_weight(acc, bn, w * skirt)
    return acc


def _slim_weights(ref, co: Vector) -> dict:
    """A narrow skirt follows the leg under it. In front of the gap between the legs it follows both."""
    right = smoothstep(-0.040, 0.040, co.x)
    acc = {}
    for side, share in ((-1, 1.0 - right), (1, right)):
        if share > 0.0:
            loc, _n, tri, _d = ref.bvh.find_nearest(Vector((side * max(abs(co.x), 0.045), co.y, co.z)))
            for bn, w in _triangle_weights(ref, loc, tri, _no_arms).items():
                _add_weight(acc, bn, w * share)
    return acc


def _sleeve_weights(ref, co: Vector) -> dict:
    """Weights of the arm skin straight below the sleeve vertex. The torso side of the armpit is never used."""
    side = -1 if co.x < 0.0 else 1
    prefix = "Left" if side < 0 else "Right"
    t = max(0.02, min(0.98, ref.arm_t(co, side)))
    c, tang, _up, _fwd = ref.arm_center_and_frame(t, side)
    d = co - c
    d -= tang * d.dot(tang)
    if d.length > 1e-5:
        d.normalize()
        hit, _n, tri, _dist = ref.bvh.ray_cast(c, d, 0.085)
        if hit is not None:
            acc = _triangle_weights(ref, hit, tri, lambda b: b)
            arm = {b: w for b, w in acc.items() if b.startswith(prefix) and ("Arm" in b or "Shoulder" in b)}
            total = sum(arm.values())
            if total > 0.55:
                return {b: w / total for b, w in arm.items()}
    return {f"{prefix}UpperArm": 1.0}


def skin_dress(obj, arm_obj, ref, wtags, slayers, cloth_from, share, open_share=CLOSED_SHARE):
    """Bind the dress to the 99-bone skeleton. Rigid ornaments take one set of weights from their centre."""
    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    groups = {bn: obj.vertex_groups.new(name=bn) for bn in ref.bone_names}
    me = obj.data
    anchors = {}
    neighbours = {}
    for edge in me.edges:
        a, b = edge.vertices
        neighbours.setdefault(a, []).append(b)
        neighbours.setdefault(b, []).append(a)
    for start in range(len(me.vertices)):
        if slayers[start] != PART_ORNAMENT or start in anchors:
            continue
        comp, stack = [], [start]
        anchors[start] = None
        while stack:
            vi = stack.pop()
            comp.append(vi)
            for nb in neighbours.get(vi, ()):
                if nb not in anchors and slayers[nb] == PART_ORNAMENT:
                    anchors[nb] = None
                    stack.append(nb)
        centre = sum((me.vertices[vi].co for vi in comp), Vector()) / len(comp)
        for vi in comp:
            anchors[vi] = centre
    for vi, v in enumerate(me.vertices):
        tag = wtags[vi]
        rigid = anchors.get(vi)
        # Ornaments on the skirt move with the cloth grid, so they keep weights per vertex
        co = rigid if (rigid is not None and rigid.z > 0.95) else v.co
        if tag in (TAG_DRESS, TAG_OPEN):
            acc = _dress_weights(ref, co, cloth_from, open_share if tag == TAG_OPEN else share)
        elif tag == TAG_SLEEVE:
            acc = _sleeve_weights(ref, co)
        elif tag == TAG_SLIM:
            acc = _slim_weights(ref, co)
        else:
            loc, _n, tri, _d = ref.bvh.find_nearest(co)
            acc = _triangle_weights(ref, loc, tri, _torso_only if tag == TAG_TORSO else (lambda b: b))
        top = sorted(acc.items(), key=lambda x: -x[1])[:4]
        total = sum(w for _b, w in top)
        for bn, w in top:
            groups[bn].add([vi], w / total, "REPLACE")


# =============================================================================
# DRESS 1: ROSE COURT BALLGOWN
# =============================================================================

def fold(x: float) -> float:
    """One soft gathered fold per turn: a broad round ridge and a narrow valley. x in radians, 0 = ridge."""
    return math.cos(x) - 0.22 * math.cos(2.0 * x)


def armhole_cut(z: float, phi: float, z_side: float = 1.152) -> float:
    """Lower the upper edge under the arm, so that a lowered arm never cuts into the bodice."""
    side = abs(math.sin(phi))
    k = smoothstep(0.70, 1.0, side)
    return min(z, lerp(z, z_side, k))


def signed_col(c: int, n: int) -> int:
    """Column index counted from the front: positive on her left side, negative on her right side."""
    return c if c <= n // 2 else c - n


def build_court_ballgown(ref, form):
    """
    Court ballgown: pointed sweetheart bodice, ivory stomacher that runs on into a ruffled front panel, a full rose
    overskirt to the floor with gold edges and embroidered hem, a petticoat ruffle, off-shoulder puff sleeves and a back bow.
    """
    gb = kit.GarmentBuilder("dress_01a", ref, 0.0065)
    base = gb.base_offset
    n_bod, n_sk = 48, 96
    half = n_sk // 2
    panel, edge, border = 6, 7, 8          # skirt columns: end of the ivory panel, fold of the overskirt, end of its gold edge
    folds_side = 10                        # gathered folds of the overskirt on each side
    fold_cols = (half - border) // folds_side
    band_w = 0.062                         # angle of the gold edge at the waist

    # Texture columns of the bodice: the gold seams of the atlas become the boning of the corset
    bodice_u = mirror_u(edges_u([0.25 * a / 3.0 for a in range(4)]
                                + [0.25 + 0.0625 + (a - 4) / 20.0 for a in range(4, 25)]), n_bod)

    def z_top(phi: float) -> float:
        front = max(0.0, math.cos(phi))
        x = abs(math.sin(phi))
        z = 1.222 + 0.022 * gauss(x - 0.42, 0.26) * front - 0.036 * gauss(x, 0.22) * front
        z -= 0.056 * x ** 2.4 + 0.024 * max(0.0, -math.cos(phi))
        return armhole_cut(z, phi)

    def z_waist(phi: float) -> float:
        return 1.036 - 0.062 * gauss(phi, 0.44) - 0.012 * gauss(abs(phi) - math.pi, 0.5)

    def bodice_phi(k: int, s: float) -> float:
        alpha = lerp(0.40, 0.17, max(0.0, min(1.0, s)) ** 0.8)
        a, p = abs(k), panel // 2
        if a <= p:
            phi = alpha * a / p
        else:
            phi = alpha + band_w + (math.pi - alpha - band_w) * (a - p - 1) / (n_bod // 2 - p - 1)
        return math.copysign(phi, k)

    def bodice_row(s: float, offset: float, dz: float = 0.0):
        pts = []
        for c in range(n_bod):
            phi = bodice_phi(signed_col(c, n_bod), s)
            pts.append(form.point(lerp(z_top(phi), z_waist(phi), s) + dz, phi, offset))
        return pts

    def bodice_colour(c: int):
        a = min(c, n_bod - 1 - c)
        return SECONDARY if a < panel // 2 else (TRIM if a == panel // 2 else PRIMARY)

    sheet = Sheet(gb)
    # The upper edge turns in to the skin, with a rolled gold piping on top
    sheet.start([form.skin(z_top(phi) - 0.012, phi, 0.0050)
                 for phi in (bodice_phi(signed_col(c, n_bod), 0.0) for c in range(n_bod))])
    sheet.to(bodice_row(0.0, base + 0.0022, 0.0020), V_BODICE_PLAIN, TRIM)
    sheet.to(bodice_row(0.0, base + 0.0034, -0.0060), V_BODICE_PLAIN, TRIM)
    # Embroidered border, then the plain bodice
    sheet.to(bodice_row(0.17, base), V_NECK_SCROLL, bodice_colour, u=bodice_u)
    s_rows = [0.17, 0.38, 0.60, 0.82, 1.0]
    for a, b in zip(s_rows[:-1], s_rows[1:]):
        va, vb = (lerp(*V_BODICE_PLAIN, (x - 0.17) / 0.83) for x in (a, b))
        sheet.to(bodice_row(b, base), (va, vb), bodice_colour, u=bodice_u)
    # Raised gold waistband that follows the pointed waist
    sheet.to(bodice_row(1.0, base + 0.0040, -0.0010), (0.0, 0.03), TRIM)
    sheet.to(bodice_row(1.0, base + 0.0048, -0.0150), (0.03, 0.19), TRIM)

    # Skirt silhouette: a round start below the waist that swings out into a bell
    shell = SkirtShell(form, base, Curve([
        (0.02, 0.402), (0.10, 0.384), (0.20, 0.358), (0.30, 0.329), (0.40, 0.297), (0.50, 0.262), (0.60, 0.223),
        (0.70, 0.180), (0.78, 0.142), (0.85, 0.104), (0.90, 0.073), (0.94, 0.045), (0.97, 0.024), (1.00, 0.0105),
        (1.03, 0.0050),
    ]), bustle=0.016, hands=0.48)
    fold_depth = Curve([(0.02, 0.030), (0.30, 0.023), (0.60, 0.015), (0.85, 0.008), (0.95, 0.0045), (1.03, 0.0018)])
    panel_angle = Curve([(0.0, 0.17), (0.10, 0.20), (0.35, 0.33), (0.70, 0.49), (1.0, 0.58)])
    z_first, z_last = 1.021, 0.06

    def skirt_t(z: float) -> float:
        return max(0.0, min(1.0, (z_first - z) / (z_first - z_last)))

    def waist_drop(phi: float, z: float) -> float:
        """The pointed waist is eased out over the upper half of the skirt."""
        return (z_waist(phi) - 1.036) * max(0.0, 1.0 - skirt_t(z) / 0.55) ** 1.5

    def skirt_row(z_side: float, d_radius: float = 0.0, n: int = n_sk, wave=None):
        t = skirt_t(z_side)
        alpha = panel_angle(t)
        band = lerp(band_w, 0.085, t)
        pts = []
        for c in range(n):
            k = signed_col(c, n) * n_sk / n
            a = abs(k)
            if a < edge:
                # The last panel column tucks under the overskirt
                phi = alpha * min(a, panel - 1) / panel if a <= panel - 1 else lerp(
                    alpha * (panel - 1) / panel, alpha + 0.055 * smoothstep(0.0, 0.25, t), a - (panel - 1))
                r_add = -0.020 * smoothstep(0.0, 0.30, t) + fold_depth(z_side) * 0.35 * fold(2.0 * math.pi * a / 3.0)
            elif a <= border:
                phi = alpha + band * (a - edge)
                r_add = 0.006 * smoothstep(0.0, 0.30, t)
            else:
                phi = alpha + band + (math.pi - alpha - band) * (a - border) / (half - border)
                f = (a - border) / fold_cols
                gain = 1.0 + 0.16 * math.sin(2.4 * f + 0.7)
                r_add = fold_depth(z_side) * fold(2.0 * math.pi * f) * gain + 0.004 * smoothstep(0.0, 0.3, t)
            z = z_side + waist_drop(phi, z_side)
            if wave is not None:
                r_add += wave * math.cos(2.0 * math.pi * c / 6.0)
            pts.append(shell.point(z, math.copysign(phi, k), r_add + d_radius))
        return pts

    def skirt_colour(c: int):
        a = min(c, n_sk - 1 - c)
        return SECONDARY if a < panel else (TRIM if a == edge else PRIMARY)

    skirt_u = mirror_u(lambda a: (0.25 * a / panel, 0.25 * (a + 1) / panel) if a < panel else (
        (0.25, 0.3125) if a < border else fold_u((a - border) / fold_cols, 1.0 / fold_cols)), n_sk)

    z_rows = [1.018, 0.982, 0.940, 0.885, 0.805, 0.690, 0.545, 0.390, 0.245]
    sheet.to(skirt_row(z_rows[0]), (0.19, 0.225), TRIM)
    for a, b in zip(z_rows[:-1], z_rows[1:]):
        fa, fb = ((z_rows[0] - z) / (z_rows[0] - z_rows[-1]) for z in (a, b))
        sheet.to(skirt_row(b), (lerp(*V_SKIRT_PLAIN, fa), lerp(*V_SKIRT_PLAIN, fb)), skirt_colour, u=skirt_u)
    row = skirt_row(0.180)
    sheet.to(row, V_HEM_SCROLL, skirt_colour, u=arc_u(row, 1.95))
    row = skirt_row(0.092)
    sheet.to(row, V_HEM_VINE, skirt_colour, u=arc_u(row, 1.95))
    # Turned-in hem, then the ivory petticoat ruffle below it
    sheet.to(skirt_row(0.112, d_radius=-0.018), (1.23, 1.25), TRIM)
    sheet.to(skirt_row(0.032, d_radius=-0.002, n=2 * n_sk, wave=0.012), (1.25, 1.77), SECONDARY, repeat=8.0)

    # Three ruffle tiers with rose edges on the ivory panel
    n_tier = 18
    for z_t, drop in ((0.745, 0.092), (0.545, 0.108), (0.345, 0.116)):
        def tier_row(z: float, out: float, wave: float):
            pts = []
            for i in range(n_tier + 1):
                phi = panel_angle(skirt_t(z)) * 1.02 * (2.0 * i / n_tier - 1.0)
                ripple = math.cos(2.0 * math.pi * i / 3.0)
                zz = z + 0.45 * wave * ripple
                pts.append(shell.point(zz, phi, out + wave * ripple - 0.020 * smoothstep(0.0, 0.30, skirt_t(zz))))
            return pts
        tier = Sheet(gb, closed=False)
        tier.start(tier_row(z_t, 0.006, 0.0))
        tier.to(tier_row(z_t - drop * 0.42, 0.026, 0.004), (0.42, 0.60), SECONDARY)
        tier.to(tier_row(z_t - drop * 0.88, 0.036, 0.010), (0.60, 0.80), SECONDARY)
        tier.to(tier_row(z_t - drop, 0.037, 0.011), (0.80, 0.84), PRIMARY)

    # Stomacher bows, smaller towards the waist
    for z_b, size in ((1.150, 0.030), (1.098, 0.025), (1.050, 0.020)):
        p = form.point(z_b, 0.0, base + 0.001)
        add_bow(gb, p, Vector((0.0, 1.0, 0.10)), size, zone=PRIMARY, knot_zone=TRIM, n_len=4, n_up=2, with_back=False,
                tails=0.85)

    # Big bow at the back waist with two long tails that lie on the skirt
    back_p = form.point(1.018, math.pi, base + 0.019)
    for sgn in (-1.0, 1.0):
        path, facing = [], []
        # At the heights of the skirt rows, so that ribbon and skirt bend at the same places
        for z, spread in ((1.005, 0.02), (0.982, 0.06), (0.940, 0.12), (0.885, 0.17), (0.805, 0.205), (0.690, 0.235)):
            phi = math.pi + sgn * spread
            path.append(shell.point(z, phi, fold_depth(z) * 1.35 + 0.006))
            facing.append((form.direction(phi) + Vector((0.0, 0.0, 0.35))).normalized())
        add_ribbon(gb, path, facing, [0.012, 0.022, 0.028, 0.031, 0.033, 0.034], zone=SECONDARY, cup=0.004, swallow=0.020)
    # It leans forward by the slope of the skirt, so the loops lie on the cloth
    add_bow(gb, back_p, Vector((0.0, -1.0, 0.72)), 0.110, zone=SECONDARY, knot_zone=TRIM, droop=0.16)

    # Off-shoulder puff sleeves with ivory frills
    arm = ArmForm(ref)
    for side in (-1, 1):
        add_sleeve(gb, arm, side, [
            {"t": 0.205, "slant": 0.070, "off": 0.013, "gather": 0.0030},
            {"t": 0.240, "slant": 0.070, "off": 0.0065, "v": (-0.70, -0.66), "colour": SECONDARY},
            {"t": 0.262, "slant": 0.062, "off": 0.0070, "v": (-0.66, -0.62), "colour": TRIM},
            {"t": 0.300, "slant": 0.045, "off": 0.0100, "puff": 0.024, "gather": 0.0022, "v": (-0.62, -0.52)},
            {"t": 0.350, "slant": 0.025, "off": 0.0110, "puff": 0.034, "gather": 0.0030, "v": (-0.52, -0.38)},
            {"t": 0.400, "slant": 0.010, "off": 0.0100, "puff": 0.024, "gather": 0.0022, "v": (-0.38, -0.26)},
            {"t": 0.428, "slant": 0.0, "off": 0.0065, "v": (-0.26, -0.20)},
            {"t": 0.446, "slant": 0.0, "off": 0.0068, "v": (-0.20, -0.17), "colour": TRIM},
            {"t": 0.500, "slant": 0.0, "off": 0.0200, "gather": 0.0050, "v": (-0.17, -0.10), "colour": SECONDARY},
        ])

    # Roses where the overskirt opens
    for sgn in (-1.0, 1.0):
        for z, size in ((0.500, 0.030), (0.262, 0.036)):
            phi = sgn * (panel_angle(skirt_t(z)) + 0.045)
            add_rosette(gb, shell.point(z, phi, 0.012), form.direction(phi) + Vector((0.0, 0.0, 0.25)), size,
                        zone=SECONDARY, heart=TRIM)
    return gb


# =============================================================================
# DRESS 2: MEADOW SUNDRESS
# =============================================================================

def flower_u(c: int):
    """Texture columns that show whole flowers of pattern 2, two per pair of columns, and no gold seam."""
    tri = (0, 1, 2, 1, 0)
    return (8 + tri[c % 4]) / 18.0, (8 + tri[c % 4 + 1]) / 18.0


def build_meadow_sundress(ref, form):
    """
    Summer sundress to the knee: flowered bodice with a soft square neckline, frilled shoulder straps, a button band,
    a coral sash with a bow at the back, a light skirt in two gathered tiers with embroidered white borders, and white
    shorts with a lace frill underneath.
    """
    gb = kit.GarmentBuilder("dress_02a", ref, 0.0065)
    base = gb.base_offset
    n_bod, n_sk = 48, 96

    def z_top(phi: float) -> float:
        x = abs(math.sin(phi))
        front = 1.202 + 0.034 * smoothstep(0.08, 0.50, x) - 0.006 * gauss(x, 0.10)
        rear = 1.166 + 0.018 * smoothstep(0.10, 0.50, x)
        return armhole_cut(lerp(rear, front, smoothstep(-0.25, 0.25, math.cos(phi))), phi, 1.150)

    def z_waist(phi: float) -> float:
        return 1.041 - 0.006 * gauss(phi, 0.6)

    def bodice_row(s: float, offset: float, dz: float = 0.0):
        return [form.point(lerp(z_top(phi), z_waist(phi), s) + dz, phi, offset)
                for phi in (2.0 * math.pi * signed_col(c, n_bod) / n_bod for c in range(n_bod))]

    def bodice_colour(c: int):
        return SECONDARY if c in (0, n_bod - 1) else PRIMARY

    sheet = Sheet(gb)
    sheet.start([form.skin(z_top(phi) - 0.012, phi, 0.0050)
                 for phi in (2.0 * math.pi * signed_col(c, n_bod) / n_bod for c in range(n_bod))])
    sheet.to(bodice_row(0.0, base + 0.0020, 0.0015), V_BODICE_PLAIN, SECONDARY)
    sheet.to(bodice_row(0.0, base + 0.0030, -0.0070), V_BODICE_PLAIN, SECONDARY)
    s_rows = [0.0, 0.20, 0.42, 0.62, 0.82, 1.0]
    for i, (a, b) in enumerate(zip(s_rows[:-1], s_rows[1:])):
        sheet.to(bodice_row(b, base), (-0.72 + 0.53 * a, -0.72 + 0.53 * b), bodice_colour, u=flower_u)

    # Sash with two soft folds
    for z_off, bulge in ((0.0, 0.0045), (-0.0125, 0.0066), (-0.0240, 0.0050), (-0.0380, 0.0070)):
        sheet.to(bodice_row(1.0, base + bulge, z_off), (-0.40, -0.36), TRIM, u=one_gore_u)

    shell = SkirtShell(form, base, Curve([
        (0.47, 0.236), (0.53, 0.212), (0.60, 0.184), (0.70, 0.142), (0.80, 0.097), (0.85, 0.073), (0.90, 0.049),
        (0.95, 0.024), (0.98, 0.012), (1.01, 0.0055),
    ]), back=0.06, bustle=0.008, hands=0.35)
    fold_depth = Curve([(0.47, 0.024), (0.74, 0.013), (0.90, 0.006), (1.00, 0.0015)])

    def skirt_row(z: float, extra: float = 0.0, gather: float = 1.0, n: int = n_sk, wave: float = 0.0):
        pts = []
        for c in range(n):
            k = signed_col(c, n) * n_sk / n
            f = abs(k) / 4.0
            gain = 1.0 + 0.18 * math.sin(2.4 * f + 0.7)
            r_add = fold_depth(z) * fold(2.0 * math.pi * f) * gain * gather + extra
            r_add += wave * math.cos(2.0 * math.pi * c / 6.0)
            pts.append(shell.point(z, 2.0 * math.pi * k / n_sk, r_add))
        return pts

    # Upper tier with an embroidered white border
    sheet.to(skirt_row(0.996), (-0.10, 0.0), TRIM)
    z_rows = [0.996, 0.962, 0.915, 0.852, 0.774]
    for a, b in zip(z_rows[:-1], z_rows[1:]):
        fa, fb = ((z_rows[0] - z) / (z_rows[0] - z_rows[-1]) for z in (a, b))
        sheet.to(skirt_row(b), (lerp(*V_SKIRT_PLAIN, fa), lerp(*V_SKIRT_PLAIN, fb)), PRIMARY, u=flower_u)
    row = skirt_row(0.736, 0.002)
    sheet.to(row, V_HEM_SCROLL, SECONDARY, u=arc_u(row, 3.2))
    # The lower tier starts behind the edge of the upper one and is gathered more
    sheet.to(skirt_row(0.746, -0.013), (0.985, 1.0), SECONDARY)
    sheet.to(skirt_row(0.722, -0.006, 1.25), (1.235, 1.27), PRIMARY, u=flower_u)
    sheet.to(skirt_row(0.670, 0.004, 1.25), (1.27, 1.40), PRIMARY, u=flower_u)
    sheet.to(skirt_row(0.618, 0.006, 1.20), (1.40, 1.53), PRIMARY, u=flower_u)
    row = skirt_row(0.550, 0.008, 1.15)
    sheet.to(row, V_HEM_VINE, SECONDARY, u=arc_u(row, 2.4))
    sheet.to(skirt_row(0.561, -0.010, 1.1), (1.23, 1.25), SECONDARY)
    # In the saddle the game drapes a skirt with the simple skirt bones only when its cloth is less than 0.42 m long
    sheet.to(skirt_row(0.506, 0.006, 1.0, 2 * n_sk, 0.009), (1.25, 1.60), SECONDARY, repeat=6.0)

    # White shorts with a lace frill. In the saddle and at a run the thighs come out over the skirt.
    add_breeches(gb, ref, form, z_waist=0.940, z_rows=(0.800, 0.735, 0.670), frill=True)

    # Shoulder straps with white frills
    for side in (-1, 1):
        phi_f, phi_b = -side * math.radians(33.0), -side * math.radians(147.0)
        controls = [
            form.point(z_top(phi_f) - 0.010, phi_f, 0.0),
            Vector((side * 0.080, 0.086, 1.278)), Vector((side * 0.083, 0.044, 1.320)),
            Vector((side * 0.083, -0.008, 1.337)), Vector((side * 0.079, -0.045, 1.318)),
            Vector((side * 0.074, -0.062, 1.258)),
            form.point(z_top(phi_b) - 0.010, phi_b, 0.0),
        ]
        path, facing = skin_path(ref.bvh, controls, 0.007, 16)
        add_skin_strip(gb, ref.bvh, path, facing, lambda i: (-0.015, 0.0, 0.015), lambda i: (0.0072, 0.0092, 0.0072),
                       PRIMARY, side=side, smooth=1, u=one_gore_u)
        n_fr = 27
        path, facing = skin_path(ref.bvh, controls, 0.006, n_fr)

        def frill_reach(i: int):
            # It falls over the round of the shoulder like a small sleeve
            w = 0.066 * max(0.0, math.sin(math.pi * (0.03 + 0.94 * i / n_fr))) ** 0.8
            return 0.012, 0.012 + 0.45 * w, 0.012 + 0.93 * w, 0.012 + w

        def frill_lift(i: int):
            full = max(0.0, math.sin(math.pi * i / n_fr)) ** 0.7
            ripple = full * math.cos(2.0 * math.pi * i / 3.0)
            return (0.0084, 0.0100 + 0.0030 * full + 0.0022 * ripple, 0.0100 + 0.0045 * full + 0.0052 * ripple,
                    0.0100 + 0.0045 * full + 0.0054 * ripple)

        add_skin_strip(gb, ref.bvh, path, facing, frill_reach, frill_lift, lambda j: TRIM if j == 2 else SECONDARY,
                       side=side, tag=TAG_FRILL, u=one_gore_u)

    # Buttons, a small bow at the neckline and the big bow of the sash
    for z in (1.168, 1.137, 1.106, 1.075):
        add_button(gb, form.point(z, 0.0, base + 0.0010), 0.0062, TRIM)
    add_bow(gb, form.point(1.194, 0.0, base + 0.003), Vector((0.0, 1.0, 0.15)), 0.024, zone=TRIM, knot_zone=TRIM,
            n_len=4, n_up=2, with_back=False, tails=0.9)
    for sgn in (-1.0, 1.0):
        path, facing = [], []
        for z, spread in ((1.012, 0.03), (0.962, 0.12), (0.915, 0.17), (0.852, 0.195), (0.774, 0.20), (0.705, 0.195),
                          (0.640, 0.20)):
            phi = math.pi + sgn * spread
            path.append(shell.point(z, phi, fold_depth(z) * 1.05 + (0.005 if z > 0.75 else 0.010)))
            facing.append((form.direction(phi) + Vector((0.0, 0.0, 0.35))).normalized())
        add_ribbon(gb, path, facing, [0.010, 0.018, 0.022, 0.025, 0.026, 0.027, 0.028], zone=TRIM, cup=0.004, swallow=0.016)
    add_bow(gb, form.point(1.022, math.pi, base + 0.017), Vector((0.0, -1.0, 0.50)), 0.090, zone=TRIM, knot_zone=TRIM,
            droop=0.14)
    return gb


# =============================================================================
# DRESS 3: MIDNIGHT STAR GOWN
# =============================================================================

def build_midnight_gown(ref, form):
    """
    Evening gown: halter neck with a gold collar, low back, and one slim line from the bust to the knee that moves with
    the legs. From under a draped sash falls a flared train, open in front, with pale godets and a gold border.
    """
    gb = kit.GarmentBuilder("dress_03a", ref, 0.0060)
    base = gb.base_offset
    n_bod = 48
    corner = math.radians(37.5)
    brooch_phi = math.radians(58.0)

    def z_top(phi: float) -> float:
        a = abs(phi)
        if a <= corner:
            return lerp(1.172, 1.262, (a / corner) ** 1.15)
        z = lerp(1.262, 1.142, smoothstep(corner, math.radians(82.0), a) ** 0.8)
        return z - 0.052 * smoothstep(math.radians(90.0), math.radians(165.0), a)

    def body_phi(c: int) -> float:
        return 2.0 * math.pi * signed_col(c, n_bod) / n_bod

    def body_row(s: float, z_end: float, offset: float, dz: float = 0.0):
        return [form.point(lerp(z_top(body_phi(c)), z_end, s) + dz, body_phi(c), offset) for c in range(n_bod)]

    # ---- The slim part. Below the hips it falls straight and leaves the thighs a little room.
    def slim_radius(z: float, phi: float) -> float:
        r = form.radius(max(z, 0.60), phi)
        if z < 0.90:
            r = max(r, lerp(r, form.radius(0.90, phi), 0.55 * smoothstep(0.90, 0.80, z)))
        return r + base + 0.003 * smoothstep(0.90, 0.75, z)

    def slim_point(z: float, phi: float, extra: float = 0.0) -> Vector:
        return form.axis(z) + form.direction(phi) * (slim_radius(z, phi) + extra)

    slit_phi = math.radians(30.0)

    def slim_hem(phi: float) -> float:
        """The hem lies at the knee and rises to a point under the brooch, like a wrapped skirt."""
        turn = math.remainder(phi - slit_phi, 2.0 * math.pi)
        return 0.488 + 0.128 * math.exp(-abs(turn) / (0.42 if turn > 0.0 else 0.62))

    def slim_row(t: float, extra: float = 0.0, dz: float = 0.0):
        pts = []
        for c in range(n_bod):
            phi = body_phi(c)
            pts.append(slim_point(lerp(0.985, slim_hem(phi), t) + dz, phi, extra))
        return pts

    def v_of(z: float) -> float:
        # Two lengths of cloth. They meet under the sash.
        return -0.775 + 0.60 * ((1.262 - z) / 0.277 if z > 0.985 else (0.985 - z) / 0.520)

    body_u = mirror_u(one_gore_u, n_bod)
    sheet = Sheet(gb)
    sheet.start([form.skin(z_top(body_phi(c)) - 0.010, body_phi(c), 0.0050) for c in range(n_bod)])
    sheet.to(body_row(0.0, 1.0, base + 0.0018, 0.0015), V_BODICE_PLAIN, TRIM)
    sheet.to(body_row(0.0, 1.0, base + 0.0028, -0.0055), V_BODICE_PLAIN, TRIM)
    prev = 0.0
    for s in (0.13, 0.27, 0.43, 0.62, 0.81, 1.0):
        sheet.to(body_row(s, 1.035, base), (v_of(lerp(1.21, 1.035, prev)), v_of(lerp(1.21, 1.035, s))), PRIMARY, u=body_u)
        prev = s
    # The same sheet goes on over the hips. From here on it follows the legs.
    sheet.tag = TAG_SLIM
    sheet.to(slim_row(0.0), (v_of(1.035), v_of(0.9851)), PRIMARY, u=body_u)
    t_rows = [0.0, 0.09, 0.17, 0.25, 0.33, 0.42, 0.54, 0.68, 0.82]
    for a, b in zip(t_rows[:-1], t_rows[1:]):
        sheet.to(slim_row(b), (v_of(lerp(0.985, 0.505, a) - 1e-4), v_of(lerp(0.985, 0.505, b))), PRIMARY, u=body_u)
    row = slim_row(0.955, 0.0005)
    sheet.to(row, V_NECK_VINE, PRIMARY, u=arc_u(row, 2.3))
    sheet.to(slim_row(1.0, 0.0016), (-0.30, -0.28), TRIM)
    sheet.to(slim_row(1.0, -0.0040, 0.006), (-0.28, -0.26), TRIM)

    # ---- Gold collar and the two halter bands that run up to it
    ring = 20
    collar = Sheet(gb, tag=TAG_BODY)

    def collar_row(z: float, off: float):
        pts = []
        for c in range(ring):
            phi = 2.0 * math.pi * signed_col(c, ring) / ring
            axis = Vector((0.0, -0.004, z - 0.010 * math.cos(phi)))
            hit, _n, _i, dist = ref.bvh.ray_cast(axis + form.direction(phi) * 0.075, -form.direction(phi), 0.075)
            pts.append(axis + form.direction(phi) * ((0.075 - dist if hit is not None else 0.036) + off))
        return pts

    collar.start(collar_row(1.3740, 0.0030))
    for dz, off in ((0.0175, 0.0062), (0.0130, 0.0076), (0.0045, 0.0076), (0.0, 0.0062), (0.0, 0.0030)):
        collar.to(collar_row(1.3565 + dz, off), (-0.50, -0.47), TRIM)
    for side in (-1, 1):
        phi = -side * corner
        controls = [
            form.point(z_top(phi) - 0.024, phi, 0.0), form.point(z_top(phi), phi, 0.0),
            Vector((side * 0.064, 0.077, 1.297)), Vector((side * 0.050, 0.047, 1.329)), Vector((side * 0.035, 0.030, 1.352)),
        ]
        path, facing = skin_path(ref.bvh, controls, 0.006, 10)
        width = lambda i: 0.016 + 0.003 * math.sin(math.pi * i / 10.0) - 0.006 * i / 10.0
        add_skin_strip(gb, ref.bvh, path, facing,
                       lambda i: (-width(i), -0.80 * width(i), 0.0, 0.80 * width(i), width(i)),
                       lambda i: (0.0052, 0.0058, 0.0054, 0.0058, 0.0052) if i < 2 else (0.0060, 0.0072, 0.0064, 0.0072, 0.0060),
                       lambda j: TRIM if j in (0, 3) else PRIMARY, side=side, smooth=3)

    # ---- Train: from hip to hip around the back, open in front, so that it falls behind the legs in the saddle.
    # The game keeps moving cloth 4 cm away from the seat, so the train starts with a small bustle there.
    shell = SkirtShell(form, base, Curve([
        (0.02, 0.290), (0.10, 0.262), (0.20, 0.224), (0.30, 0.188), (0.40, 0.154), (0.50, 0.123), (0.60, 0.095),
        (0.70, 0.070), (0.80, 0.047), (0.88, 0.027), (0.94, 0.0125), (1.00, 0.0045), (1.05, 0.0030),
    ]), circle=0.134, fade=(0.98, 0.70), back=0.22, bustle=0.030, hands=0.30)
    flute = Curve([(0.0, 0.034), (0.15, 0.026), (0.30, 0.016), (0.45, 0.008), (0.62, 0.0030), (0.80, 0.0)])
    edge = Curve([(0.0, 86.0), (0.30, 84.0), (0.60, 80.0), (0.80, 75.0), (0.95, 68.0)])      # degrees from the front
    # Dark gores with a pale godet between them. A godet is a point above the knee and opens to the hem.
    godet_share = Curve([(0.0, 0.50), (0.12, 0.46), (0.25, 0.39), (0.38, 0.29), (0.50, 0.18), (0.58, 0.11), (0.66, 1.0 / 3.0)])

    def train_phi(k: int, z: float) -> float:
        """Angle of column line k = 0 (front edge) .. 30 (centre of the back)."""
        start, hem_w = edge(z), math.degrees(0.0065 / shell.radius(z, math.radians(edge(z))))
        if k <= 2:
            return math.radians(start + hem_w * k)
        share = godet_share(z)
        period = (180.0 - start - 2.0 * hem_w) / (2.5 - 0.5 * share)
        i, q = divmod(k - 2, 12)
        gore, godet = period * (1.0 - share), period * share
        return math.radians(start + 2.0 * hem_w + period * i + (q / 8.0 * gore if q <= 8 else gore + (q - 8) / 4.0 * godet))

    def train_point(z: float, phi: float, extra: float = 0.0) -> Vector:
        a = abs(math.remainder(phi, 2.0 * math.pi))
        r = shell.radius(z, phi) + max(0.0, -math.cos(phi)) ** 2.0 * 0.115 * smoothstep(0.42, 0.0, z) ** 1.2
        # At the hips the front edge lies down on the slim skirt
        near = (1.0 - smoothstep(0.0, math.radians(30.0), a - math.radians(edge(z)))) * smoothstep(0.72, 0.92, z)
        r = lerp(r, slim_radius(z, phi) + 0.0060, near)
        return form.axis(z) + form.direction(phi) * (r + extra)

    def round_corner(z: float, phi: float) -> float:
        """Below the thigh the rows rise towards the front edge, which cuts the lower corners of the train round."""
        if z >= 0.54:
            return z
        rise = 0.200 * (1.0 - smoothstep(0.0, math.radians(56.0), abs(phi) - math.radians(edge(z)))) ** 1.5
        return z + rise * (1.0 - (z - 0.022) / 0.518)

    def sash_mid(phi: float) -> float:
        return 0.992 - 0.046 * math.sin(phi) - 0.006 * math.cos(phi - brooch_phi)

    def train_row(z: float, half: int, extra: float = 0.0, under_sash: bool = False):
        """One row from her left front edge to her right front edge. `half` = 15 or 30 columns on each side."""
        pts = []
        for c in range(2 * half + 1):
            k = c if c <= half else 2 * half - c
            k = k * 30 // half
            sign = 1.0 if c <= half else -1.0
            phi = sign * train_phi(k, z)
            zc = sash_mid(phi) - 0.006 if under_sash else round_corner(z, phi)
            q = (k - 2) % 12
            r_add = 0.0
            if k > 2:
                r_add = flute(z) * (-0.35 * math.sin(math.pi * q / 8.0) if q <= 8 else 1.10 * math.sin(math.pi * (q - 8) / 4.0))
            pts.append(train_point(zc, phi, r_add + extra))
        return pts

    def half_col(c: int, half: int) -> int:
        """Column of a row counted from the nearer front edge, in the fine columns 0..29."""
        return (c if c < half else 2 * half - 1 - c) * 30 // half

    def train_colour(c: int):
        k = half_col(c, 30)
        return TRIM if k < 2 else (SECONDARY if (k - 2) % 12 >= 8 else PRIMARY)

    def border_colour(c: int):
        return TRIM if half_col(c, 30) < 2 else train_colour(c)

    def train_u_half(k: int):
        # The gold seams of the atlas run along both edges of every godet
        q, gore = (k - 2) % 12, k // 2
        u0, u1 = gore_u((k % 2) / 2.0, (k % 2 + 1) / 2.0, gore)
        if q == 0:
            u0 = 1.0 / 16.0 + gore / 8.0
        elif q == 7:
            u1 = 3.0 / 16.0 + gore / 8.0
        return u0, u1

    def v_train(z: float) -> float:
        return -0.775 + 0.60 * (1.0 - z) / 0.948

    train = Sheet(gb, closed=False)
    train.start(train_row(0.955, 15, under_sash=True))
    z_prev = 0.955
    for z in (0.905, 0.850, 0.780, 0.690):
        train.to(train_row(z, 15), (v_train(z_prev), v_train(z)), lambda c: TRIM if half_col(c, 15) < 2 else PRIMARY,
                 u=mirror_u(one_gore_u, 30))
        z_prev = z

    def godet_tip(c: int) -> int:
        k = half_col(c, 15) // 2
        tip = {4: 1, 5: -1}.get((k - 1) % 6, 0) if k >= 1 else 0
        return tip if c < 15 else -tip

    for z in (0.595, 0.505, 0.415, 0.325, 0.235, 0.145):
        train.to(train_row(z, 30), (v_train(z_prev), v_train(z)), train_colour, u=mirror_u(train_u_half, 60),
                 fan=godet_tip if z == 0.595 else None)
        z_prev = z
    row = train_row(0.052, 30)
    acc = [0.0]
    for c in range(60):
        acc.append(acc[-1] + (row[c + 1] - row[c]).length * 2.3)
    train.to(row, V_NECK_VINE, border_colour, u=edges_u(acc))
    train.to(train_row(0.022, 30, 0.004), (-0.30, -0.28), TRIM)
    train.to(train_row(0.040, 30, -0.014), (-0.28, -0.26), TRIM)
    # Pale lining, seen from the front behind the legs. It takes every second column of the cloth outside.
    # Above the knee it lies at the sides only: in the saddle the back folds sharply over the end of the seat.
    def add_lining(first_row, zs, part):
        sheet = Sheet(gb, closed=False, inside_out=True)
        sheet.start(first_row)
        for a, b in zip(zs[:-1], zs[1:]):
            row = train_row(b, 15, -0.0100 if b > 0.05 else -0.0135)[part]
            sheet.to(row, (v_train(a), v_train(b)), SECONDARY, u=lambda c: one_gore_u(c))
        return sheet

    low = Sheet(gb, closed=False)._make_row(train_row(0.595, 15, -0.0100))
    add_lining(low, (0.595, 0.505, 0.415, 0.325, 0.235, 0.145, 0.048), slice(None))
    for part in (slice(0, 6), slice(25, 31)):
        side = add_lining(train_row(0.780, 15, -0.0050)[part], (0.780, 0.690), part)
        side.to(low[part], (v_train(0.690), v_train(0.595)), SECONDARY, u=lambda c: one_gore_u(c))

    # ---- Draped sash: from the right side of the waist down to the brooch on the left hip
    def hip_point(z: float, phi: float, extra: float = 0.0) -> Vector:
        """On top of the slim skirt in front and of the train at the sides and behind."""
        a = abs(math.remainder(phi, 2.0 * math.pi))
        r = lerp(slim_radius(z, phi) + 0.0035, shell.radius(z, phi), smoothstep(math.radians(48.0), math.radians(80.0), a))
        return form.axis(z) + form.direction(phi) * (max(r, slim_radius(z, phi) + 0.0035) + extra)

    sash = Sheet(gb, tag=TAG_TORSO)
    n_sash = 48
    folds = ((1.0, 0.0010), (0.62, 0.0085), (0.28, 0.0048), (-0.08, 0.0098), (-0.45, 0.0052), (-0.78, 0.0090), (-1.0, 0.0012))

    def sash_row(across: float, height: float):
        pts = []
        for c in range(n_sash):
            phi = 2.0 * math.pi * signed_col(c, n_sash) / n_sash
            near = gauss(math.remainder(phi - brooch_phi, 2.0 * math.pi), 0.42)
            half_w = lerp(0.036, 0.016, near)
            pts.append(hip_point(sash_mid(phi) + across * half_w, phi, height + 0.0012))
        return pts

    sash.start(sash_row(*folds[0]))
    for i in range(1, len(folds)):
        sash.to(sash_row(*folds[i]), (-0.74 + 0.05 * i, -0.69 + 0.05 * i), SECONDARY, repeat=2.0)
    # Two tails fall from the brooch. They lie on the thigh and move with it.
    for turn, z_end, wid, height in ((-0.17, 0.640, 0.024, 0.0100), (0.12, 0.735, 0.022, 0.0065)):
        path, facing = [], []
        z0 = sash_mid(brooch_phi) - 0.004
        for i in range(8):
            t = i / 7.0
            phi = brooch_phi + turn * (t ** 0.7) + 0.030 * math.sin(5.0 * t)
            path.append(slim_point(lerp(z0, z_end, t), phi, height + 0.004 * t))
            facing.append(form.direction(phi))
        add_ribbon(gb, path, facing, [lerp(0.010, wid, min(1.0, (i / 7.0) * 1.6) ** 0.7) for i in range(8)], zone=SECONDARY,
                   v=V_SKIRT_PLAIN, tag=TAG_SLIM, cup=0.005, swallow=0.018)
    # Star brooch
    p = hip_point(sash_mid(brooch_phi), brooch_phi, 0.013)
    add_star(gb, lambda z, phi, extra: hip_point(z, phi, 0.011 + extra), sash_mid(brooch_phi), brooch_phi, 0.030, 5, zone=TRIM,
             lift=0.004, tag=TAG_TORSO)
    gb.bm.verts.ensure_lookup_table()
    first = len(gb.bm.verts)
    gb.add_gem_or_button(p + form.direction(brooch_phi) * 0.005, 0.0070, 0.0070, 0.0070, mat="mat_metal", uv2=SECONDARY,
                         uv_y=-0.5, segs=6)
    tag_new_verts(gb, first, TAG_TORSO, PART_ORNAMENT)
    # The wrapped edge runs from the brooch to the highest point of the hem
    path, facing = [], []
    for i in range(9):
        t = i / 8.0
        phi = lerp(math.radians(54.0), slit_phi, t ** 0.75)
        path.append(slim_point(lerp(0.935, slim_hem(slit_phi) - 0.001, t), phi, 0.0016))
        facing.append(form.direction(phi))
    add_ribbon(gb, path, facing, [0.0034] * 9, zone=TRIM, tag=TAG_SLIM, cup=0.0016)

    # ---- A trail of stars from the brooch over the slim skirt and the train, denser towards the floor
    rng = np.random.default_rng(3)
    placed = []
    for _ in range(6000):
        if len(placed) >= 46:
            break
        z = 0.10 + 0.80 * rng.random() ** 1.15
        phi = math.remainder(brooch_phi + rng.normal(0.0, 0.55 + 1.6 * (0.93 - z) ** 1.1), 2.0 * math.pi)
        size = lerp(0.0065, 0.0150, rng.random() ** 1.6) * (1.25 if z < 0.35 else 1.0)
        room = math.degrees(size / 0.2)
        a = abs(math.degrees(phi))
        if a > edge(z) + 3.0 + room:
            surface, tag = train_point, TAG_DRESS
            lines = [math.degrees(train_phi(k, z)) for k in (2, 10, 14, 22, 26, 30)]
            if z < 0.60 and not any(lines[i] + room < a < lines[i + 1] - (room if i < 4 else 0.0) for i in (0, 2, 4)):
                continue        # only on the dark gores
        elif a < edge(z) - 6.0 and z > slim_hem(phi) + 0.075:
            surface, tag = slim_point, TAG_SLIM
        else:
            continue
        if surface is train_point:
            surface = lambda zz, ph, extra=0.0: train_point(round_corner(zz, ph), ph, extra)
        p = surface(z, phi)
        if any((p - q).length < 0.045 + 2.2 * (size + sz) for q, sz in placed):
            continue
        placed.append((p, size))
        add_star(gb, surface, z, phi, size, 4, turn=0.0, zone=TRIM, lift=0.0042, waist=0.34, tag=tag)
    return gb


# =============================================================================
# DRESS 4: RANGER RIDING DRESS
# =============================================================================

class YokeForm:
    """
    Skin of the shoulders and the upper chest, seen from a point inside the chest: direction = angle around the body
    (0 = front) and elevation. It covers what a stack of horizontal rings cannot: the top of the shoulders.
    """

    CENTRE = Vector((0.0, -0.005, 1.215))

    def __init__(self, ref):
        def arm_t(v):
            return ref.arm_t(v, -1 if v.x < 0.0 else 1) if abs(v.x) > 0.09 else 0.0
        keep = [t for t in ref.tris if all(1.02 < ref.verts[i].z < 1.375 for i in t)
                and max(arm_t(ref.verts[i]) for i in t) < 0.24]
        self.bvh = BVHTree.FromPolygons(ref.verts, keep)

    def point(self, phi: float, elevation: float, offset: float) -> Vector:
        d = (TailorForm.direction(phi) * math.cos(elevation) + Vector((0.0, 0.0, math.sin(elevation)))).normalized()
        hit, nrm, _i, _dist = self.bvh.ray_cast(self.CENTRE + d * 0.40, -d, 0.40)
        if hit is None:
            hit, nrm = self.CENTRE + d * 0.10, d
        return hit + nrm.lerp(d, 0.4).normalized() * offset


def build_ranger_dress(ref, form):
    """
    Riding dress for the saddle: cream blouse with a collar and puffed sleeves, and a laced green jerkin that runs on into
    a knee-length skirt, open in front, longer behind and slit at both sides. A belt with a buckle, and riding breeches.
    """
    gb = kit.GarmentBuilder("dress_04a", ref, 0.0055)
    vest = 0.0092
    n_bod = 48

    def col_phi(c: int, n: int = n_bod) -> float:
        return 2.0 * math.pi * signed_col(c, n) / n

    def z_top(phi: float) -> float:
        """Upper edge of the jerkin."""
        x = abs(math.sin(phi))
        front = 1.176 + 0.046 * smoothstep(0.12, 0.56, x)
        rear = 1.205 + 0.012 * smoothstep(0.10, 0.50, x)
        return armhole_cut(lerp(rear, front, smoothstep(-0.25, 0.25, math.cos(phi))), phi, 1.163)

    def form_phi(p: Vector) -> float:
        """Angle of a point around the axis of the tailoring form. The yoke has another centre."""
        return math.atan2(-p.x, p.y - form.AXIS_Y(p.z))

    # ---- Blouse: a yoke from the collar to the bust, over the shoulders and into the sleeves
    yoke_form = YokeForm(ref)
    n_yoke = 40
    neck = Curve([(0.0, 62.0), (40.0, 63.0), (90.0, 72.0), (140.0, 74.0), (180.0, 73.0)])
    armhole = Curve([(45.0, -16.0), (60.0, -14.0), (72.0, -8.0), (81.0, 14.0), (99.0, 14.0), (108.0, -3.0), (117.0, -7.0)])

    def yoke_edge(phi: float) -> float:
        """Elevation of the lower edge: 14 mm under the edge of the jerkin, and around the armhole at the sides."""
        a = abs(math.degrees(phi))
        if 46.0 < a < 116.0:
            return armhole(a)
        lo, hi = -40.0, 30.0
        for _ in range(24):
            mid = 0.5 * (lo + hi)
            p = yoke_form.point(phi, math.radians(mid), 0.0050)
            if p.z < z_top(form_phi(p)) - 0.014:
                lo = mid
            else:
                hi = mid
        return hi

    edges = [yoke_edge(col_phi(c, n_yoke)) for c in range(n_yoke)]

    def yoke_row(t: float):
        pts = []
        for c in range(n_yoke):
            phi = col_phi(c, n_yoke)
            a = abs(math.degrees(phi))
            # The top of the shoulder swells when the arm is lowered, so the cloth lies higher there
            on_top = gauss(a - 90.0, 32.0) * gauss(t - 0.74, 0.27)
            on_bust = gauss(a - 50.0, 26.0) * gauss(t - 0.76, 0.17)
            pts.append(yoke_form.point(phi, math.radians(lerp(neck(a), edges[c], t)),
                                       0.0050 + 0.0055 * on_top + 0.0024 * on_bust))
        return pts

    yoke = Sheet(gb, tag=TAG_BODY, convex=True)
    yoke.start(yoke_row(0.0))
    t_rows = [0.0, 0.15, 0.30, 0.45, 0.61, 0.79, 1.0]
    for a, b in zip(t_rows[:-1], t_rows[1:]):
        yoke.to(yoke_row(b), (-0.74 + 0.5 * a, -0.74 + 0.5 * b), SECONDARY,
                u=mirror_u(lambda c: gore_u((c % 3) / 3.0, (c % 3 + 1) / 3.0, c // 3), n_yoke))
    # The blouse goes on under the arms: from the armhole down to the edge of the jerkin
    for first in (5, 27):
        under = Sheet(gb, tag=TAG_TORSO, closed=False, convex=True)
        under.verts = yoke.verts[first:first + 9]
        top = [bv.co.copy() for bv in under.verts]
        turn = [form_phi(p) for p in top]
        for share, v in ((0.5, (-0.30, -0.24)), (1.0, (-0.24, -0.18))):
            row = []
            for k in range(9):
                # Points on the arm come back to the chest, evenly spread between the two ends
                phi = lerp(turn[k], lerp(turn[0], turn[8], k / 8.0), min(1.0, 1.4 * share))
                z_low = min(z_top(phi) - 0.016, top[k].z - 0.004)
                row.append(form.point(lerp(min(top[k].z, 1.225), z_low, share), phi, 0.0062))
            under.to(row, v, SECONDARY, u=lambda c: gore_u((c % 2) / 2.0, (c % 2 + 1) / 2.0, c // 2))

    # Collar, open in front: it stands at the neck and folds down onto the yoke in two points
    n_col = 22
    fall = Curve([(12.0, 36.0), (30.0, 41.0), (52.0, 56.0), (88.0, 65.0), (125.0, 63.0), (180.0, 59.0)])

    def collar_phi(i: int) -> float:
        return math.radians(lerp(12.0, 348.0, i / n_col))

    def collar_row(z: float, off: float):
        pts = []
        for i in range(n_col + 1):
            phi = collar_phi(i)
            axis = Vector((0.0, -0.006, z - 0.012 * max(0.0, math.cos(phi)) ** 2))
            d = form.direction(phi)
            hit, _n, _i, dist = ref.bvh.ray_cast(axis + d * 0.085, -d, 0.085)
            pts.append(axis + d * (min(0.085 - dist if hit is not None else 0.040, 0.050) + off))
        return pts

    def collar_fall(shorter: float, off: float):
        return [yoke_form.point(phi, math.radians(fall(abs(math.degrees(math.remainder(phi, 2.0 * math.pi)))) + shorter), off)
                for phi in (collar_phi(i) for i in range(n_col + 1))]

    collar = Sheet(gb, tag=TAG_BODY, closed=False)
    collar.start(collar_row(1.360, 0.0045))
    collar.to(collar_row(1.3735, 0.0075), (-0.50, -0.48), SECONDARY)
    collar.to(collar_row(1.3650, 0.0125), (-0.48, -0.46), SECONDARY)
    collar.to(collar_fall(3.5, 0.0115), (-0.46, -0.40), SECONDARY)
    collar.to(collar_fall(0.0, 0.0105), (-0.40, -0.39), TRIM)
    add_bow(gb, yoke_form.point(0.0, math.radians(44.0), 0.016), Vector((0.0, 1.0, 0.35)), 0.033, zone=TRIM, knot_zone=TRIM,
            tag=TAG_BODY, n_len=4, n_up=2, with_back=False, tails=1.2)

    # Sleeves: full above the elbow, with a turned-back green cuff
    arm = ArmForm(ref)
    for side in (-1, 1):
        add_sleeve(gb, arm, side, [
            {"t": 0.045, "slant": 0.030, "off": 0.0080, "colour": SECONDARY},
            {"t": 0.098, "slant": 0.014, "off": 0.0120, "puff": 0.010, "gather": 0.0020, "v": (-0.74, -0.70),
             "colour": SECONDARY},
            {"t": 0.160, "slant": 0.004, "off": 0.0150, "puff": 0.022, "gather": 0.0028, "v": (-0.70, -0.60),
             "colour": SECONDARY},
            {"t": 0.240, "slant": 0.0, "off": 0.0160, "puff": 0.024, "gather": 0.0030, "v": (-0.60, -0.46), "colour": SECONDARY},
            {"t": 0.330, "slant": 0.0, "off": 0.0150, "puff": 0.020, "gather": 0.0030, "v": (-0.46, -0.30), "colour": SECONDARY},
            {"t": 0.402, "slant": 0.0, "off": 0.0065, "v": (-0.30, -0.18), "colour": SECONDARY},
            {"t": 0.398, "slant": 0.0, "off": 0.0110, "v": (-0.50, -0.49), "colour": TRIM},
            {"t": 0.408, "slant": 0.0, "off": 0.0116, "v": (-0.49, -0.48), "colour": TRIM},
            {"t": 0.455, "slant": 0.0, "off": 0.0100, "v": (-0.48, -0.40)},
            {"t": 0.464, "slant": 0.0, "off": 0.0104, "v": (-0.40, -0.39), "colour": TRIM},
            {"t": 0.462, "slant": 0.0, "off": 0.0055, "v": (-0.39, -0.38), "colour": TRIM},
        ], n_col=14)

    # ---- Jerkin: laced in front, square neckline, shoulder straps
    def z_belt(phi: float) -> float:
        """Upper edge of the belt. It sits a little lower in front."""
        return 0.988 - 0.010 * math.cos(phi)

    def vest_row(s: float, offset: float, dz: float = 0.0):
        return [form.point(lerp(z_top(col_phi(c)), z_belt(col_phi(c)) + 0.003, s) + dz, col_phi(c), offset)
                for c in range(n_bod)]

    def vest_colour(c: int):
        a = min(c, n_bod - 1 - c)
        return SECONDARY if a < 1 else (TRIM if a < 2 else PRIMARY)

    vest_u = mirror_u(lambda a: gore_u((a % 2) / 2.0, (a % 2 + 1) / 2.0, a // 2), n_bod)
    sheet = Sheet(gb)
    sheet.start([form.skin(z_top(col_phi(c)) - 0.010, col_phi(c), 0.0060) for c in range(n_bod)])
    sheet.to(vest_row(0.0, vest + 0.0015, 0.0015), V_BODICE_PLAIN, TRIM)
    sheet.to(vest_row(0.0, vest + 0.0025, -0.0060), V_BODICE_PLAIN, TRIM)
    s_rows = [0.0, 0.17, 0.35, 0.55, 0.78, 1.0]
    for a, b in zip(s_rows[:-1], s_rows[1:]):
        sheet.to(vest_row(b, vest), (-0.74 + 0.5 * a, -0.74 + 0.5 * b), vest_colour, u=vest_u)
    for side in (-1, 1):
        phi_f, phi_b = -side * math.radians(35.0), -side * math.radians(146.0)
        controls = [
            form.point(z_top(phi_f) - 0.018, phi_f, 0.0),
            Vector((side * 0.084, 0.084, 1.275)), Vector((side * 0.087, 0.044, 1.318)),
            Vector((side * 0.087, -0.008, 1.337)), Vector((side * 0.083, -0.045, 1.318)),
            Vector((side * 0.077, -0.062, 1.262)),
            form.point(z_top(phi_b) - 0.018, phi_b, 0.0),
        ]
        path, facing = skin_path(ref.bvh, controls, 0.010, 13)
        add_skin_strip(gb, ref.bvh, path, facing, lambda i: (-0.022, -0.017, 0.0, 0.017, 0.022),
                       lambda i: ((0.0045, 0.0050, 0.0050, 0.0050, 0.0045) if i in (0, 13)
                                  else (0.0100, 0.0122, 0.0126, 0.0122, 0.0100)),
                       lambda j: TRIM if j in (0, 3) else PRIMARY, side=side, smooth=1, v=(-0.76, -0.16),
                       u=lambda j: gore_u((j + 1) % 2 / 2.0, ((j + 1) % 2 + 1) / 2.0))
    # Laces over the cream gap
    lace_z = [1.160, 1.126, 1.092, 1.058, 1.024]
    for z0, z1 in zip(lace_z[:-1], lace_z[1:]):
        for sgn in (-1.0, 1.0):
            path = [form.point(lerp(z0, z1, t), sgn * lerp(-0.135, 0.135, t), vest + 0.0030 + 0.0016 * math.sin(math.pi * t)
                               + (0.0012 if sgn > 0 else 0.0)) for t in (0.0, 0.5, 1.0)]
            add_ribbon(gb, path, [Vector((0.0, 1.0, 0.0))] * 3, [0.0026] * 3, zone=TRIM, tag=TAG_TORSO, cup=0.0008)

    # ---- Belt
    def belt_row(dz: float, offset: float):
        return [form.point(z_belt(col_phi(c)) + dz, col_phi(c), offset) for c in range(n_bod)]

    for dz, out, v in ((0.0, 0.0046, (-0.50, -0.49)), (-0.007, 0.0064, (-0.49, -0.47)), (-0.034, 0.0066, (-0.47, -0.42)),
                       (-0.042, 0.0020, (-0.42, -0.40))):
        sheet.to(belt_row(dz, vest + out), v, TRIM, u=one_gore_u)
    gb.bm.verts.ensure_lookup_table()
    first = len(gb.bm.verts)
    p = form.point(z_belt(0.0) - 0.0205, 0.0, vest + 0.0085)
    for dx, dz, sx, sz in ((-0.019, 0.0, 0.006, 0.044), (0.019, 0.0, 0.006, 0.044), (0.0, 0.020, 0.040, 0.006),
                           (0.0, -0.020, 0.040, 0.006), (0.004, 0.0, 0.030, 0.0045)):
        gb.add_box_detail(p + Vector((dx, 0.0, dz)), Vector((sx, 0.007, sz)), mat="mat_metal", uv2=TRIM, uv_y=-0.5)
    tag_new_verts(gb, first, TAG_TORSO, PART_ORNAMENT)

    # ---- Skirt: starts under the belt, open in front, longer behind. A slit on each side lets the legs come free in the saddle.
    shell = SkirtShell(form, 0.0078, Curve([
        (0.36, 0.232), (0.45, 0.205), (0.55, 0.168), (0.65, 0.130), (0.75, 0.094), (0.82, 0.067), (0.88, 0.044),
        (0.92, 0.026), (0.95, 0.012), (0.99, 0.0030),
    ]), back=0.08, bustle=0.008, hands=0.25)
    fold_depth = Curve([(0.36, 0.024), (0.60, 0.015), (0.80, 0.008), (0.96, 0.0018)])
    t_slit = 0.27
    n_front, n_back = 12, 24        # pleated columns of a front panel, and of half the back panel

    def opening(t: float) -> float:
        return math.radians(lerp(6.0, 33.0, smoothstep(-0.10, 1.05, t) ** 0.70))

    def z_hem(phi: float) -> float:
        # The moving cloth stays shorter than 0.42 m, for the same reason as at the sundress
        return lerp(0.615, 0.505, smoothstep(math.radians(40.0), math.radians(172.0), abs(phi)))

    def skirt_side(t: float, extra: float):
        """Points of her left half: the front panel from its edge to the slit, and the back panel from there to the middle."""
        def point(phi: float, f=None) -> Vector:
            z = lerp(z_belt(phi) - 0.026, z_hem(phi), t)
            r_add = 0.002
            if f is not None:
                r_add = fold_depth(z) * fold(2.0 * math.pi * (f + 0.25)) * (1.0 + 0.16 * math.sin(2.4 * f + 0.7))
            return shell.point(z, phi, r_add + extra)

        gap = math.radians(3.4) * max(0.0, t - t_slit) / (1.0 - t_slit)
        band = 0.0125 / shell.radius(lerp(0.95, 0.56, t), SIDE_SLIT)
        a0, a1 = opening(t), SIDE_SLIT - gap
        front = [point(a0)] + [point(lerp(a0 + band, a1 - band, i / n_front), i / 4.0 if 0 < i < n_front else None)
                               for i in range(n_front + 1)] + [point(a1)]
        b0 = SIDE_SLIT + gap
        back = [point(b0)] + [point(lerp(b0 + band, math.pi, i / n_back), i / 4.0 if i else None) for i in range(n_back + 1)]
        return front, back

    def skirt_rows(t: float, extra: float = 0.0):
        """Rows of the three panels (left front, back, right front), all from her left to her right."""
        front, back = skirt_side(t, extra)
        flip = lambda pts: [Vector((-p.x, p.y, p.z)) for p in reversed(pts)]
        return front, back + flip(back)[1:], flip(front)

    def edged(n: int, inner):
        return lambda c: TRIM if c in (0, n - 1) else inner

    def panel_u(n: int):
        return lambda c: gore_u(((c + 1) % 2) / 2.0, ((c + 1) % 2 + 1) / 2.0, (c + 1) // 2)

    n_f, n_b = n_front + 2, 2 * (n_back + 1)
    n_all = 2 * n_f + n_b
    v_skirt = lambda t: lerp(*V_SKIRT_PLAIN, t / 0.90)

    def whole_row(t: float):
        left, back, right = skirt_rows(t)
        return left + back[1:] + right[1:]

    top = Sheet(gb, closed=False)
    top.start(whole_row(0.0))
    for a, b in ((0.0, 0.11), (0.11, t_slit)):
        top.to(whole_row(b), (v_skirt(a), v_skirt(b)), edged(n_all, PRIMARY), u=panel_u(n_all))
    starts = top.verts[:n_f + 1], top.verts[n_f:n_f + n_b + 1], top.verts[n_f + n_b:]
    for side, (first_row, n) in enumerate(zip(starts, (n_f, n_b, n_f))):
        panel = Sheet(gb, closed=False)
        panel.start(first_row)
        for a, b in ((t_slit, 0.46), (0.46, 0.68), (0.68, 0.90)):
            panel.to(skirt_rows(b)[side], (v_skirt(a), v_skirt(b)), edged(n, PRIMARY), u=panel_u(n))
        row = skirt_rows(0.975)[side]
        acc = [0.0]
        for c in range(n):
            acc.append(acc[-1] + (row[c + 1] - row[c]).length * 3.0)
        panel.to(row, V_HEM_SCROLL, edged(n, SECONDARY), u=edges_u(acc))
        panel.to(skirt_rows(1.0, 0.002)[side], (1.30, 1.32), TRIM)
    # A stud holds the end of each slit
    for sign in (-1.0, 1.0):
        z = lerp(z_belt(SIDE_SLIT) - 0.026, z_hem(SIDE_SLIT), t_slit)
        gb.bm.verts.ensure_lookup_table()
        first = len(gb.bm.verts)
        gb.add_gem_or_button(shell.point(z + 0.002, sign * SIDE_SLIT, 0.004), 0.0075, 0.0075, 0.0075, mat="mat_metal",
                             uv2=TRIM, uv_y=-0.5, segs=6)
        tag_new_verts(gb, first, TAG_DRESS, PART_TRIM)

    # ---- Breeches to the knee, seen where the skirt opens
    add_breeches(gb, ref, form, z_waist=0.948, z_rows=(0.808, 0.755, 0.700, 0.645, 0.590))
    return gb


# =============================================================================
# CATALOG AND BUILD
# =============================================================================

# `cloth_from` = the two heights between which the cloth changes from the hips to the moving skirt.
# `chain_share` = how the cloth is shared among the chains of the skirt cage, CLOSED_SHARE unless the skirt has slits.
# `tuck_cape` = gets the key `Tuck_Cape` of dress_coat_tucks.py, with "shoulders" only for sleeves and frills. The ballgown's
# puffs lie below the edge of every cape.
# `more_keys` = a function that adds further shape keys, `after_sliders` = one that reworks the body sliders.
DRESSES = {
    "dress_01a_rose_court_ballgown": {
        "display_name": "Rose Court Ballgown",
        "build": build_court_ballgown,
        "sort_order": 210,
        "fabric_class": 1,
        "pattern_id": 0,
        "hidden_body_zones": 2,
        "wind_flutter_strength": 0.60,
        "float_gravity_scale": 1.0,
        "cloth_from": (0.955, 0.865),
        "tuck_sleeves": True,
        "default_palette": ["#D8437F", "#FFF1EA", "#E6C15A"],
    },
    "dress_02a_meadow_sundress": {
        "display_name": "Meadow Sundress",
        "build": build_meadow_sundress,
        "sort_order": 220,
        "fabric_class": 0,
        "pattern_id": 2,
        "hidden_body_zones": 2,
        "wind_flutter_strength": 0.85,
        "float_gravity_scale": 1.0,
        "cloth_from": (0.935, 0.870),
        "tuck_sleeves": True,
        "tuck_cape": True,
        "default_palette": ["#FFD04F", "#FFFDF6", "#F2705E"],
    },
    "dress_03a_midnight_star_gown": {
        "display_name": "Midnight Star Gown",
        "build": build_midnight_gown,
        "sort_order": 230,
        "fabric_class": 2,
        "pattern_id": 0,
        "hidden_body_zones": 2,
        "wind_flutter_strength": 0.30,
        "float_gravity_scale": 1.0,
        "cloth_from": (0.935, 0.870),
        "tuck_sleeves": False,
        # The train widens the skirt shell, but she is slim where the quiver hangs.
        "quiver_skirt_radius": 0.39,
        "default_palette": ["#2E3480", "#BDB6F2", "#F3DE9B"],
    },
    "dress_04a_ranger_riding_dress": {
        "display_name": "Ranger Riding Dress",
        "build": build_ranger_dress,
        "sort_order": 240,
        "fabric_class": 3,
        "pattern_id": 0,
        "hidden_body_zones": 3,
        "wind_flutter_strength": 0.60,
        "float_gravity_scale": 1.0,
        "cloth_from": (0.935, 0.870),
        "chain_share": SLIT_SHARE,
        "tuck_sleeves": True,
        "tuck_cape": True,
        "default_palette": ["#2F6B4F", "#FFFCF4", "#A8733F"],
    },
}


DRESSES.update(starbloom_gown.dresses(sys.modules[__name__]))
DRESSES.update(starbloom_skirt.skirts(sys.modules[__name__]))


def clear_body(obj, ref, wtags, slayers):
    """
    The clearance pass of the kit lifts whole patches of cloth and throws points out of skin creases by up to 3 cm.
    So it only applies where the cloth really lies too close to the skin. Everything else keeps its designed shape.
    """
    designed = [v.co.copy() for v in obj.data.vertices]
    exact_bvh = ref.bvh
    ref.bvh = NearBVH(exact_bvh)
    kit.enforce_body_bvh_clearance(ref, obj, DRESS_CLEARANCE, wtags=wtags, slayers=slayers)
    for v, co in zip(obj.data.vertices, designed):
        loc, nrm, _i, _d = ref.bvh.find_nearest(co)
        if loc is None or (co - loc).dot(nrm) >= 0.0020:
            v.co = co
    ref.bvh = exact_bvh
    obj.data.update()


def settle_sliders(obj, ref, wtags, slayers):
    """
    Second pass over the body sliders. The kit looks from the cloth towards the spine for the skin that a point follows,
    which ties the underside of a sleeve to the waist. Here a sleeve follows the arm. After that, no face may cut into the
    skin: not with a single slider at its end, and not with the stacked body shapes of the kit.
    """
    keys = obj.data.shape_keys.key_blocks
    base = np.array([v.co[:] for v in obj.data.vertices])
    delta = {}
    for name in kit.BODY_HEIGHT_MORPHS:
        co = np.empty(base.size)
        keys[name].data.foreach_get("co", co)
        delta[name] = co.reshape(base.shape) - base

    for vi in (i for i, tag in enumerate(wtags) if tag == TAG_SLEEVE):
        loc, nrm, tri, _d = ref.bvh.find_nearest(Vector(base[vi]))
        corners = ref.tris[tri]
        share = np.array(kit._barycentric_weights(loc, *(ref.verts[i] for i in corners)))
        for name in kit.BODY_HEIGHT_MORPHS:
            move = share @ ref.morph_deltas[name][list(corners)]
            swell = float(move @ np.array(nrm))
            delta[name][vi] = move + np.array(nrm) * (0.085 * swell + 0.0010 if swell > 1e-5 else 0.0)

    def between_legs(p) -> bool:
        """The thighs grow into each other there. No cloth can lie between them."""
        return abs(p[0]) < 0.03 and p[2] < 0.90

    obj.data.calc_loop_triangles()
    faces = [tuple(t.vertices) for t in obj.data.loop_triangles if all(slayers[i] != PART_TRIM for i in t.vertices)]
    fixed = [slayers[i] in (PART_ORNAMENT, PART_TRIM) or between_legs(p) for i, p in enumerate(base)]
    cloth = BVHTree.FromPolygons([Vector(p) for p in base], faces)
    near = [t for t in ref.tris if 0.55 < ref.verts[t[0]].z < 1.40 and not between_legs(ref.verts[t[0]])
            and cloth.find_nearest((ref.verts[t[0]] + ref.verts[t[1]] + ref.verts[t[2]]) / 3.0, 0.03)[0] is not None]
    near = np.array(near)
    spots = np.array([(1 / 3, 1 / 3, 1 / 3), (0.7, 0.15, 0.15), (0.15, 0.7, 0.15), (0.15, 0.15, 0.7)])
    shapes = [{name: 1.0} for name in kit.BODY_HEIGHT_MORPHS]
    shapes += [{name: 1.0 for name in kit.FAT_BUST_MORPHS}, {name: 1.0 for name in kit.TALL_SLENDER_MORPHS},
               dict(kit.ATHLETIC_CURVY_MORPHS), {name: 1.0 for name in kit.EXTREME_STACK_MORPHS}]
    for shape in shapes:
        body = ref.basis_co + sum(w * ref.morph_deltas[name] for name, w in shape.items())
        skin = NearBVH(BVHTree.FromPolygons([Vector(p) for p in body], ref.tris))
        corners = body[near]
        normals = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
        normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
        samples = [(Vector(p), Vector(n)) for spot in spots for p, n in zip(np.einsum("j,ijk->ik", spot, corners), normals)]
        for _ in range(8):
            points = [Vector(p) for p in base + sum(w * delta[name] for name, w in shape.items())]
            cloth = BVHTree.FromPolygons(points, faces)
            push = {}
            for p, n in samples:
                hit, _n, face, depth = cloth.ray_cast(p, -n, 0.014)
                if hit is None or cloth.ray_cast(p + n * 0.0003, n, 0.30)[0] is not None:
                    continue
                share = kit._barycentric_weights(hit, *(points[i] for i in faces[face]))
                lift = (depth + 0.0010) / sum(b * b for b in share)
                for i, b in zip(faces[face], share):
                    if lift * b > push.get(i, (0.0, None))[0]:
                        push[i] = (lift * b, n)
            for i, p in enumerate(points):
                loc, n, _t, _d = skin.find_nearest(p)
                height = (p - loc).dot(n) if loc is not None else 1.0
                if -0.020 < height < 0.0004 and i not in push:
                    push[i] = (0.0012 - height, n)
            push = {i: lift for i, lift in push.items() if not fixed[i]}
            if not push:
                break
            for i, (amount, n) in push.items():
                size = {name: max(0.0005, float(np.linalg.norm(delta[name][i]))) for name in shape}
                for name, w in shape.items():
                    delta[name][i] += np.array(n) * amount * size[name] / sum(size.values()) / w

    # Ribbons and stars take over the movement of the cloth on which they lie, so they never sink into it
    faces = [f for f in faces if all(slayers[i] != PART_ORNAMENT for i in f)]
    cloth = BVHTree.FromPolygons([Vector(p) for p in base], faces)
    for vi in (i for i, part in enumerate(slayers) if part == PART_TRIM):
        loc, _n, face, _d = cloth.find_nearest(Vector(base[vi]))
        corners = list(faces[face])
        share = np.array(kit._barycentric_weights(loc, *(Vector(base[i]) for i in corners)))
        for move in delta.values():
            move[vi] = share @ move[corners]
    for name, move in delta.items():
        keys[name].data.foreach_set("co", (base + move).reshape(-1))


def add_tuck_sleeves(obj, ref, wtags):
    """
    `Tuck_Sleeves` for a coat over the dress: sleeves lie down on the arm, shoulder frills on the shoulder.
    The key of the kit works by height and would pull the skirt in as well.
    """
    kb = obj.shape_key_add(name="Tuck_Sleeves", from_mix=False)
    basis = [v.co.copy() for v in obj.data.vertices]
    for vi, co in enumerate(basis):
        target = co
        if wtags[vi] == TAG_SLEEVE:
            side = -1 if co.x < 0.0 else 1
            t = max(0.02, min(0.98, ref.arm_t(co, side)))
            centre, tangent, _up, _fwd = ref.arm_center_and_frame(t, side)
            along = tangent * (co - centre).dot(tangent)
            d = co - centre - along
            reach = d.length
            d.normalize()
            hit, _n, _i, dist = ref.bvh.ray_cast(centre + along, d, 0.085)
            if hit is not None:
                target = centre + along + d * min(reach, dist + 0.0054)
        elif wtags[vi] != TAG_FRILL:
            continue
        loc, nrm, _i, _d = ref.bvh.find_nearest(target)
        height = (target - loc).dot(nrm)
        if wtags[vi] == TAG_FRILL:
            target = loc + nrm * min(height, 0.0060)
        elif height < 0.0045:
            target = loc + nrm * 0.0045
        kb.data[vi].co = target
    kb.value = 0.0


def long_coats():
    """Files of the finished coats that hang over a skirt. They have the chains of the skirt, capes have their own."""
    with open(os.path.join(REPO_ROOT, "data/garments/manifest_skinned_garments.json"), "r", encoding="utf-8") as fh:
        items = json.load(fh)["items"]
    return [os.path.join(REPO_ROOT, item["glb_path"].removeprefix("res://")) for item in items
            if item["slot"] == "OUTER_COAT" and any(name.startswith("Skirt_") for name in item["active_cloth_chains"])]


def folder_of(dress_id: str) -> str:
    """Folder of the finished file. A separate skirt that is made here (`one_piece` False) lies with the other skirts."""
    return DRESSES[dress_id].get("subdir", DRESS_SUBDIR)


def build_dress(dress_id: str, ref, form, glb_abs: str) -> dict:
    spec = DRESSES[dress_id]
    arm_copy = kit.clone_armature(ref.arm_obj)
    gb = spec["build"](ref, form)
    raw_tris = sum(len(f.verts) - 2 for f in gb.bm.faces)
    budget = spec.get("tri_budget", DRESS_TRI_BUDGET)
    assert raw_tris <= budget, f"{dress_id}: {raw_tris} triangles are over the budget of {budget}"
    obj, wtags = gb.finalize_object(budget)
    slayers = list(gb.last_slayers)
    kit_slayers = [PART_CLOTH if part == PART_TRIM else part for part in slayers]

    clear_body(obj, ref, wtags, kit_slayers)
    skin_dress(obj, arm_copy, ref, wtags, slayers, spec["cloth_from"], spec.get("chain_share", CLOSED_SHARE),
               spec.get("open_share", CLOSED_SHARE))
    kit.transfer_morphs_and_tucks(obj, ref, min_clear=DRESS_CLEARANCE, slayers=kit_slayers, wtags=wtags)
    settle_sliders(obj, ref, wtags, slayers)
    if spec.get("after_sliders"):
        spec["after_sliders"](obj, ref, form, wtags)
    if spec["tuck_sleeves"]:
        add_tuck_sleeves(obj, ref, wtags)
    if spec.get("tuck_cape"):
        dress_coat_tucks.add_cape_tuck(obj, ref, form, [tag == TAG_SLEEVE for tag in wtags], [tag == TAG_FRILL for tag in wtags], spec["tuck_cape"] != "shoulders")
    if spec.get("more_keys"):
        spec["more_keys"](obj, wtags, ref, form)
    if spec.get("one_piece", True):
        dress_coat_tucks.add_coat_tucks(obj, ref, form, [tag not in (TAG_SLEEVE, TAG_FRILL) for tag in wtags], long_coats())
    layer_tier, radii, bustle = kit.compute_shell_profile_metadata(
        obj, "BOTTOM", 0.96, min(v.co.z for v in obj.data.vertices), ALL_SKIRT_CHAINS, ref)
    # The bodice uses texture rows below 0, so the outline must not be thinned by UV.y
    cad.bake_outline_vertex_colors(obj, tip_thin_uv_y=1000.0, zero_boundary_alpha=False)
    obj.data.validate(verbose=False)
    kit.export_garment_glb(obj, arm_copy, glb_abs)
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.objects.remove(arm_copy, do_unlink=True)
    print(f"[Dresses] Exported {dress_id} with {raw_tris} triangles -> {glb_abs}")
    return {
        "id": dress_id,
        "display_name": spec["display_name"],
        "slot": "BOTTOM",
        "one_piece": spec.get("one_piece", True),
        "quiver_skirt_radius": spec.get("quiver_skirt_radius", 0.0),
        "fabric_class": spec["fabric_class"],
        "layer_tier": layer_tier,
        "skirt_shell_radii": radii,
        "rear_bustle_pad": bustle,
        "sort_order": spec["sort_order"],
        "glb_path": f"res://assets/characters/garments/{folder_of(dress_id)}/{dress_id}.glb",
        "scene_path": f"res://assets/characters/garments/{folder_of(dress_id)}/{dress_id}.glb",
        "hidden_body_zones": spec["hidden_body_zones"],
        "tuck_torso_waist": False,
        "tuck_sleeves": spec["tuck_sleeves"],
        "tuck_lower_cuff": False,
        "use_matcap": False,
        "is_sheer": False,
        "pattern_id": spec["pattern_id"],
        "wind_flutter_strength": spec["wind_flutter_strength"],
        "float_gravity_scale": spec["float_gravity_scale"],
        "default_palette": spec["default_palette"],
        "active_cloth_chains": list(ALL_SKIRT_CHAINS),
        "uses_skirt_cage": True,
        "uses_cape_cage": False,
    }


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description="Builds the one-piece dresses")
    ap.add_argument("--only", default="", help="Comma-separated dress ids")
    ap.add_argument("--cage-blend", default=os.path.join(REPO_ROOT, "assets/characters/princess_base/base_princess_cage.blend"))
    ap.add_argument("--out-root", default=os.path.join(REPO_ROOT, "assets/characters/garments"))
    ap.add_argument("--manifest", default=os.path.join(REPO_ROOT, "data/garments/manifest_skinned_garments.json"))
    ap.add_argument("--skip-manifest", action="store_true", help="Do not write the manifest (for trial builds)")
    ap.add_argument("--skip-checks", action="store_true", help="Do not re-import and check the GLBs (for trial builds)")
    return ap.parse_args(argv)


def file_sha256(path: str) -> str:
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest().upper()


def check_dress(record: dict, glb_abs: str, bones, body_bvhs: dict, cage_abs: str):
    """
    Import the finished GLB again and check it like every other garment: 99 bones, budget, texture layers, morphs, and no
    point inside the body. That holds for the neutral body, for three extreme body shapes and with lowered arms.
    """
    spec = DRESSES[record["id"]]
    tucks = ["Tuck_Coat", "Tuck_Coat_Skirt"] if spec.get("one_piece", True) else []
    tucks += [name for name in ("Tuck_Sleeves", "Tuck_Cape") if spec.get(name.lower())]
    budget = spec.get("tri_budget", DRESS_TRI_BUDGET)
    record.update(kit.verify_exported_glb(glb_abs, bones, budget, tucks, **body_bvhs))
    inside = kit._verify_royal_idle_arm_clearance(cage_abs, glb_abs, record["id"])
    assert inside == 0, f"{record['id']}: {inside} points of the dress are inside the lowered arms"
    print(f"[Dresses] PASS {record['id']} tris={record['tris']}/{budget} bones={record['bone_count']} "
          f"morphs={len(record['shape_keys'])}")


def write_manifest(path: str, records):
    """Add the dresses to the manifest, or renew their entries. All other entries stay as they are."""
    with open(path, "r", encoding="utf-8") as fh:
        manifest = json.load(fh)
    items = manifest["items"]
    place = {item["id"]: i for i, item in enumerate(items)}
    for record in records:
        if record["id"] in place:
            items[place[record["id"]]] = record
        else:
            items.append(record)
    manifest["total_items"] = len(items)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(manifest, fh, indent=2)
    print(f"[Dresses] Wrote {len(records)} dresses to {path} ({len(items)} garments in all)")


def main():
    args = parse_args()
    ids = [s.strip() for s in args.only.split(",") if s.strip()] or list(DRESSES)
    cage_abs = os.path.abspath(args.cage_blend)
    base_glb = os.path.join(os.path.dirname(cage_abs), "base_princess.glb")
    assert file_sha256(base_glb) == kit.FROZEN_BASE_PRINCESS_SHA256, "base_princess.glb is not the frozen file"
    ref = kit.PrincessRef(cage_abs)
    for name in ("extreme_bvh", "fat_bust_bvh", "tall_slender_bvh", "athletic_curvy_bvh"):
        setattr(ref, name, NearBVH(getattr(ref, name)))
    form = TailorForm(ref)
    path_of = lambda dress_id: os.path.join(os.path.abspath(args.out_root), folder_of(dress_id), f"{dress_id}.glb")
    records = [build_dress(dress_id, ref, form, path_of(dress_id)) for dress_id in ids]

    if not args.skip_checks:
        # The checks load new scenes, which removes everything that was built here. So they run at the end.
        bones = list(ref.bone_names)
        bvhs = {"body_bvh": NearBVH(ref.bvh), "extreme_bvh": ref.extreme_bvh, "tall_slender_bvh": ref.tall_slender_bvh,
                "athletic_curvy_bvh": ref.athletic_curvy_bvh}
        for record in records:
            check_dress(record, path_of(record["id"]), bones, bvhs, cage_abs)
        assert file_sha256(base_glb) == kit.FROZEN_BASE_PRINCESS_SHA256, "base_princess.glb was changed"
    if args.skip_manifest:
        print(json.dumps(records, indent=1))
    else:
        assert not args.skip_checks, "The manifest needs the results of the checks"
        write_manifest(os.path.abspath(args.manifest), records)


if __name__ == "__main__":
    main()
