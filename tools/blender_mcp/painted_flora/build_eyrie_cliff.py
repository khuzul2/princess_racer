"""Builds the cliff below the platform of the flying mounts: big rocks in steps with green ledges, around its steep hill.

The rocks stand on the ground as the game draws it, so its heights come out of the game first. Build the cliff again
after a change of the hill:

  godot --headless --script res://tools/export_ground_heights.gd
  python build_eyrie_cliff.py      Blender 5.3 as the Python module bpy, or
  blender --background --factory-startup --python-exit-code 1 --python build_eyrie_cliff.py

It writes kit_eyrie_cliff.glb to assets/tracks/kit/, with two parts:
  kit_eyrie_cliff                  the rocks for shaders/painted_stone.gdshader, as in build_rocks.py (COLOR, UV2.y);
                                   UV2.x says where no grass grows. Its value "plants" lists what PaintedLandscape
                                   plants on the ledges and around the rocks, see eyrie_cliff_plants.py.
  kit_eyrie_cliff_body-colonly     the same rocks without worn edges. Godot makes the body from it that one bumps into.
Z is up, the middle of the platform is at 0, 0 and the height is that of the track.
"""

import math
import sys
from pathlib import Path

import bpy  # noqa: F401  outside Blender it brings bmesh
import bmesh
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from building_parts import open_sky
from eyrie_cliff_plants import plants
from plant_mesh import Mesh, save_glb, unit

ROOT = Path(__file__).resolve().parents[3]
HEIGHTS = ROOT / "test_output" / "ground_heights.csv"
OUT = ROOT / "assets" / "tracks" / "kit" / "kit_eyrie_cliff.glb"
SEED = 7

# The hill, as royal_proving_grounds.gd shapes it. Places are x and z of the track.
EXTENT_M = 760.0
PLATFORM, PLATFORM_R = np.array([64.0, -58.0]), 19.9
RAMP_A, RAMP_B, RAMP_HALF = np.array([17.0, -13.0]), np.array([47.0, -42.0]), 7.0
COURT, COURT_R = np.array([0.0, 0.0]), 31.0
LEDGE_Y = 10.4  # on the side of the river the hill has a ledge at this height: the upper wall ends there
WATER_Y = -1.48
STEP = 0.5  # metres between the points of an outline


def turned(v, degrees):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return np.array([v[0] * c - v[1] * s, v[0] * s + v[1] * c])


class Ground:
    """The drawn ground: flat triangles between the corners of a grid."""

    def __init__(self, path):
        self.h = np.loadtxt(path, delimiter=",")
        self.n = len(self.h) - 1

    def many(self, x, z):
        fx, fz = (np.asarray(x, float) / EXTENT_M + 0.5) * self.n, (np.asarray(z, float) / EXTENT_M + 0.5) * self.n
        i, j = np.floor(fx).astype(int), np.floor(fz).astype(int)
        fx, fz, h = fx - i, fz - j, self.h
        near, right, down, across = h[i, j], h[i + 1, j], h[i, j + 1], h[i + 1, j + 1]
        return np.where(fx >= fz, near + (right - near) * fx + (across - right) * fz, near + (down - near) * fz + (across - down) * fx)

    def at(self, p):
        return float(self.many(p[0], p[1]))

    def slope(self, p, out, e=0.35):
        return (self.at(p - out * e) - self.at(p + out * e)) / (2 * e)


def ramp_far(p):
    way = RAMP_B - RAMP_A
    t = np.clip((p - RAMP_A) @ way / (way @ way), 0, 1)
    return np.linalg.norm(p - RAMP_A - way * t)


def ramp_way(p):
    way = RAMP_B - RAMP_A
    return float((p - RAMP_A) @ way / (way @ way))


def rim(p):
    """Below 0 on the platform and on its ramp."""
    a, b, k = np.linalg.norm(p - PLATFORM) - PLATFORM_R, ramp_far(p) - RAMP_HALF, 4.0
    t = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * t - k * t * (1 - t)


def brook_z(x):
    """The middle of the brook."""
    t = np.clip((x - 8.0) / 31.0, 0, 1)
    return -54.0 + x * 0.24 + math.sin(x * 0.045) * 9.5 - 22.5 * t * t * (3 - 2 * t)


def in_water(p, more=0.15):
    """In front of the two waterfalls and their pool."""
    t = np.clip((45.5 - p[0]) / 9.0, 0, 1)
    return p[0] <= 50 and -64.9 - 0.8 * t - more < p[1] < -52.6 + 1.3 * t + more


def beside(line, i, reach):
    """The numbers of the points around point i. Only a line that comes back to its start goes on from there."""
    near = range(i - reach, i + reach + 1)
    if np.linalg.norm(line[-1] - line[0]) < 2 * STEP:
        return [j % len(line) for j in near]
    return [j for j in near if 0 <= j < len(line)]


def outline(f, start, smooth=5):
    """Points every STEP metres along the line where f is 0, each with the direction that leads down."""

    def rise(p, e=0.25):
        return np.array([f(p + [e, 0]) - f(p - [e, 0]), f(p + [0, e]) - f(p - [0, e])]) / (2 * e)

    p, line, outs = np.array(start, float), [], []
    for _ in range(900):
        for _ in range(5):
            d = rise(p)
            if d @ d < 1e-3:
                break
            p = p - d * np.clip(f(p) / (d @ d), -1.0, 1.0)
        d = rise(p)
        d = d / np.linalg.norm(d)
        line.append(p.copy())
        outs.append(d)
        p = p + np.array([-d[1], d[0]]) * STEP
        if len(line) > 12 and np.linalg.norm(p - line[0]) < 0.9 * STEP:
            break
    outs = unit(np.array([np.mean([outs[j] for j in beside(line, i, smooth)], axis=0) for i in range(len(line))]))
    return np.array(line), outs


class Cliff:
    """All rocks: what shows of them, their plain bodies, and the planes of each body."""

    def __init__(self, ground, seed):
        self.ground, self.rng = ground, np.random.default_rng(seed)
        self.u = self.rng.uniform
        self.mesh, self.body, self.hulls = Mesh(), [], []
        self.round_ones = set()  # which of them are round stones

    # --- one rock

    def rock(self, front, out, wide, deep, y0, y1, drop=1.0, lean=0.0, least=-99.0):
        """A block with six sides. front: the middle of its front, out: where it looks, y0 and y1: foot and top, lean:
        how much its top falls towards the front, least: no rock if it would stand out less than this. Returns 1 or 0."""
        u = self.u
        side, w, d = np.array([-out[1], out[0]]), wide / 2, deep / 2
        middle = front - out * d
        flank = np.minimum(u(0.10, 0.36, 2) * wide, 0.7 * deep)  # a front that bulges more would end in a long point on a slope
        plan = np.array([
            (-w * u(0.8, 1), -d), (w * u(0.8, 1), -d), (w * u(0.92, 1.05), d - flank[0]),
            (w * u(0.25, 0.6), d + u(-0.03, 0.05) * wide), (-w * u(0.0, 0.45), d + u(-0.02, 0.05) * wide), (-w * u(0.92, 1.05), d - flank[1]),
        ])  # fmt: skip
        top = plan * u(0.84, 0.96) - [u(-0.09, 0.09) * wide, u(0.25, 0.9)]
        sunk = np.array([0, 0, u(0, 0.16), u(0.02, 0.22), u(0.02, 0.22), u(0, 0.16)]) * min(y1 - y0, 7.0) * drop
        if u(0, 1) < 0.3:
            sunk *= 0.25
        sunk += lean * (plan[:, 1] + d)
        bm = bmesh.new()
        for ring, heights in ((plan * [1.05, 1.0], np.full(6, y0)), (top, y1 - sunk)):
            for (a, b), y in zip(ring, heights):
                x, z = middle + side * a + out * b - PLATFORM
                bm.verts.new((x, -z, y))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        heart = Vector((middle[0] - PLATFORM[0], PLATFORM[1] - middle[1], (y0 + y1) / 2))
        for _ in range(int(self.rng.integers(2, 5))):  # corners that broke off
            x, z = side * u(-1, 1) + out * u(0.2, 1.0)
            tilt = Vector((x, -z, u(-0.15, 0.9))).normalized()
            far = max(tilt.dot(v.co - heart) for v in bm.verts)
            parts = bm.verts[:] + bm.edges[:] + bm.faces[:]
            cut = bmesh.ops.bisect_plane(bm, geom=parts, plane_co=heart + tilt * far * u(0.80, 0.95), plane_no=tilt, clear_outer=True)
            edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
            if edges:
                bmesh.ops.holes_fill(bm, edges=edges, sides=0)
        p = np.array([v.co for v in bm.verts])
        if np.sort(p[:, 2] - self.ground.many(p[:, 0] + PLATFORM[0], PLATFORM[1] - p[:, 1]))[-4] < least:
            bm.free()
            return 0
        self._finish(bm, 7, y0 + 0.7, min(0.11, 0.022 * wide), 2)
        return 1

    def boulder(self, middle, wide, high):
        """A round stone that lies in the meadow. high: how far it looks out."""
        u, count = self.u, 15
        z = 1 - (2 * np.arange(count) + 1) / count
        turn = np.arange(count) * 2.39996 + u(0, math.tau)
        p = np.stack([np.cos(turn) * np.sqrt(1 - z * z), np.sin(turn) * np.sqrt(1 - z * z), z], -1)
        p = p * u(0.80, 1.06, (count, 1)) * [wide * u(0.50, 0.62), wide * u(0.38, 0.50), 0.8 * high]
        p[:, 2] = np.minimum(p[:, 2], 0.8 * high * u(0.74, 0.92)) + p @ [u(-0.2, 0.2), u(-0.2, 0.2), 0]
        c, s = math.cos(turn[0]), math.sin(turn[0])
        ground = self.ground.at(middle)
        bm = bmesh.new()
        for x, y, h in p:
            bm.verts.new((middle[0] - PLATFORM[0] + x * c - y * s, PLATFORM[1] - middle[1] + x * s + y * c, ground + 0.3 * high + h))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        self.round_ones.add(len(self.hulls))
        self._finish(bm, 14, ground - 0.4 * high, 0.05 * wide, 1, 0.05 * wide * wide, u(0.4, 1.0))

    def lay(self, p, wide):
        """A round stone, if nothing else is there and it would not roll away."""
        at = np.array([p[0] - PLATFORM[0], PLATFORM[1] - p[1], self.ground.at(p) + 0.3 * wide])
        taken = any((planes[:, :3] @ at - planes[:, 3]).max() < 0.1 * wide for planes in self.hulls)
        steep = max(abs(self.ground.slope(p, np.array(way), 0.3)) for way in ((1, 0), (0, 1), (0.7, 0.7), (0.7, -0.7)))
        if taken or steep > 1.25 or in_water(p, 0.5) or ramp_far(p) < 6.6 or np.linalg.norm(p - COURT) < COURT_R + 1.0:
            return 0
        self.boulder(p, wide, wide * self.u(0.34, 0.62))
        return 1

    def _finish(self, bm, flat, worn_above, edge, rows, clear=0.25, bare=0.0):
        """Worn edges, shade and colour. flat: degrees between two sides that become one, clear: square metres from
        which on a side is no worn edge, bare: 1 keeps moss away."""
        u = self.u
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(flat), verts=bm.verts, edges=bm.edges)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._keep_plain(bm)
        edges = [e for e in bm.edges if max(v.co.z for v in e.verts) > worn_above]
        bmesh.ops.bevel(bm, geom=edges, offset=edge, segments=rows, profile=0.5, affect="EDGES", clamp_overlap=True)
        for _ in range(2):  # so that the shade between two rocks has corners to lie on
            long = [e for e in bm.edges if e.calc_length() > 2.6]
            if long:
                bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.normal_update()
        bm.verts.index_update()
        p = np.array([v.co for v in bm.verts])
        n, worn, faces = np.zeros_like(p), np.ones(len(p)), []
        for f in bm.faces:
            corners = [v.index for v in f.verts]
            area = f.calc_area()
            faces.append(corners)
            n[corners] += np.array(f.normal) * area * area  # the clear sides stay flat
            if area > clear:
                worn[corners] = 0.0
        bm.free()
        tone = u(0.90, 1.05) * u(0.985, 1.015, 3) * (1 + 0.15 * worn[:, None]) / 1.25
        n = unit(n)
        broken = np.where(worn > 0, n[:, 2] < 0.60, (n[:, 2] > 0.33) & (n[:, 2] < 0.78))  # too steep for grass: clean stone
        flags = np.stack([np.where(broken, 1.0, bare), np.ones(len(p))], 1)
        self.mesh.add(p, n, np.zeros((len(p), 2)), faces, tone, flags)

    def _keep_plain(self, bm):
        plain = bm.copy()
        bmesh.ops.triangulate(plain, faces=plain.faces)
        plain.verts.index_update()
        plain.normal_update()
        self.hulls.append(np.array([(*f.normal, f.normal.dot(f.verts[0].co)) for f in plain.faces]))
        self.body.append((np.array([v.co for v in plain.verts]), np.array([[v.index for v in f.verts] for f in plain.faces])))
        plain.free()

    def pile(self, front, out, wide, deep, ground, foot, top):
        """A high rock is two or three, one upon the other. Each stands farther back, so that a ledge stays free."""
        u, high = self.u, top - ground
        parts = 1 if high < 4.6 else (2 if high < 9.5 else int(self.rng.integers(2, 4)))
        if high >= 4.6 and u(0, 1) < 0.16:
            parts = 1  # some stand in one piece
        cuts = [ground + high * (k + u(-0.16, 0.16)) / parts for k in range(1, parts)] + [top]
        side = np.array([-out[1], out[0]])
        below, back, aside = foot, 0.0, 0.0
        for k, cut in enumerate(cuts):
            w = wide * (1.0 if k == 0 else u(0.80, 1.2))
            self.rock(front - out * back + side * aside, turned(out, self.rng.normal(0, 7.0 * min(k, 1))), w, max(deep - back, 2.4), below, cut)
            aside += u(-0.16, 0.16) * wide
            # the next one stands back, but still before the hill, or the slope would show between the rocks
            into = [self.into_hill(front + side * (aside + s * w / 2), out, cut + 0.6) for s in (-0.8, 0, 0.8)]
            below, back = cut - 1.6, float(np.clip(back + u(0.7, 2.4), back + 0.1, max(min(into) - 0.5, back + 0.1)))

    # --- rows of rocks

    def into_hill(self, p, out, y):
        """How far behind this place the hill reaches the height."""
        way = 0.0
        while way < 12.0 and self.ground.at(p - out * way) < y:
            way += 0.2
        return way

    def stands_free(self, front, out, wide, deep):
        side = np.array([-out[1], out[0]])
        corners = [front + side * s * wide / 2 - out * d for s in (-1, 1) for d in (0.2, deep * 0.5, deep)]
        if any(in_water(c) or ramp_far(c) < 5.9 or np.linalg.norm(c - COURT) < COURT_R for c in corners):
            return False
        return not (ramp_far(front) < 12.0 and ramp_way(front) < 0.40)

    def foot_of(self, front, out, wide):
        side = np.array([-out[1], out[0]])
        return min(self.ground.at(front + side * s * wide) for s in (-0.5, 0, 0.5))


class Wall:
    """The high wall below the rim of the platform and of its ramp."""

    def __init__(self, cliff):
        self.cliff, ground = cliff, cliff.ground
        self.line, self.outs = outline(rim, PLATFORM + [PLATFORM_R, 0], 4)
        ways = [self._way_down(ground, p, out) for p, out in zip(self.line, self.outs)]
        k = len(ways)
        self.ways = np.array([np.median([ways[(i + j) % k] for j in range(-4, 5)]) for i in range(k)])

    @staticmethod
    def _way_down(ground, p, out):
        """How far out the steep part ends."""
        way, steep = 0.0, False
        while way < 11.0:
            slope = ground.slope(p + out * way, out)
            steep = steep or slope > 1.0
            if ground.at(p + out * way) < LEDGE_Y or (steep and slope < 0.7):
                break
            way += 0.25
        return way

    def stand(self, i, wide, beyond, top, most=14.0, piled=True):
        cliff, k = self.cliff, len(self.line)
        near = [(i + j) % k for j in range(-int(wide), int(wide) + 1)]
        p = self.line[i % k]
        out = self.outs[near].mean(0)
        out = turned(out / np.linalg.norm(out), cliff.rng.normal(0, 8.0))
        far = max((self.line[j] + self.outs[j] * self.ways[j] - p) @ out for j in near) + beyond
        front, deep = p + out * far, min(far + 0.5, most)
        if not cliff.stands_free(front, out, wide, deep):
            return False
        ground = cliff.foot_of(front, out, wide)
        top = top(cliff.ground.at(p - out * 0.5), ground)
        if top - ground < 1.2:
            return False
        if piled:
            cliff.pile(front, out, wide, deep, ground, ground - 1.3, top)
        else:
            cliff.rock(front, out, wide, deep, ground - 1.3, top)
        return True

    def row(self, widths, step, chance, beyond, top, **more):
        u, count, i = self.cliff.u, 0, self.cliff.u(0, 6)
        while i < len(self.line):
            wide = u(*widths)
            if u(0, 1) < chance:
                count += self.stand(int(i), wide, u(*beyond), top, **more)
            i += wide * u(*step) / STEP
        return count

    def beside_the_water(self, widths, beyond, top, **more):
        """The rocks at both sides of the waterfalls, as close as they can stand."""
        wet = [i for i, p in enumerate(self.line) if p[0] < 53 and p[1] < -30 and in_water(p + self.outs[i] * self.ways[i])]
        count = 0
        for first, way in ((min(wet), -1), (max(wet), 1)):
            wide = self.cliff.u(*widths)
            count += next((1 for j in range(24) if self.stand(first + way * j, wide, self.cliff.u(*beyond), top, **more)), 0)
        return count


def lines_at(ground, level):
    """All lines on the hill that have this height."""
    lines = []
    for a in np.arange(0, math.tau, math.tau / 90):  # the hill can have this height along more than one line
        r = np.arange(18.5, 47.0, 0.1)
        q = PLATFORM + np.stack([np.cos(a) * r, np.sin(a) * r], -1)
        h = ground.many(q[:, 0], q[:, 1]) - level
        for i in np.nonzero((h[:-1] > 0) & (h[1:] <= 0))[0]:
            if all(np.linalg.norm(line - q[i], axis=1).min() > 1.2 for line, _ in lines):
                found = outline(lambda p: level - ground.at(p), q[i])
                if len(found[0]) > 8:
                    lines.append(found)
    return lines


def terrace(cliff, level, tops, widths, step, chance, beyond, where, turn=7.0, drop=0.6, flat=0.0, meadow=False):
    """One row of rocks along the line where the hill has this height. tops: how high they may rise. meadow: their tops
    lean with the slope, and round stones lie beside them."""
    ground, u, rng, count = cliff.ground, cliff.u, cliff.rng, 0
    for line, outs in lines_at(ground, level):
        k, i = len(line), u(0, 5)
        while i < k:
            wide, at = u(*widths), int(i) % k
            i += wide * u(*step) / STEP
            p = line[at]
            if not where(p) or u(0, 1) > (chance(p) if callable(chance) else chance):
                continue
            near = beside(line, at, int(wide))
            out = outs[near].mean(0)
            out = turned(out / np.linalg.norm(out), np.clip(rng.normal(0, turn), -2.2 * turn, 2.2 * turn))
            front = p + out * (0.7 * max((line[j] - p) @ out for j in near) + u(*beyond))
            top = rng.choice(tops) + u(-0.35, 0.35)
            if u(0, 1) < flat:
                top = level + (top - level) * u(0.35, 0.7)
            deep = float(np.clip((front - p) @ out + cliff.into_hill(p, out, top + 0.1) + 0.9, 2.2, 9.0))  # the hill covers its back
            side = np.array([-out[1], out[0]])
            if not cliff.stands_free(front, out, wide, deep) or min(np.linalg.norm(front + side * s * wide / 2 - PLATFORM) for s in (-1, 1)) < 18.9:
                continue
            foot = max(cliff.foot_of(front, out, wide), level - 2.6)
            if top - foot < 0.9:
                continue
            if not cliff.rock(front, out, wide, deep, foot - 1.0, top, drop, *((u(0.10, 0.26), 0.6) if meadow else ())):
                continue
            count += 1
            for s in (-1, 1, -1, 1) if meadow else ():
                w = u(0.16, 0.36) * wide
                cliff.lay(front + side * s * (wide * u(0.30, 0.62) + 0.3 * w) + out * u(-0.5, 1.3), w)
    return count


def stones(cliff, levels, gap, widths, where):
    """Round stones here and there, a few together."""
    u, count = cliff.u, 0
    for level in levels:
        for line, _ in lines_at(cliff.ground, level):
            i = u(0, gap[1])
            while i < len(line):
                p = line[int(i)]
                i += u(*gap) / STEP
                if where(p):
                    w = u(*widths)
                    count += cliff.lay(p, w)
                    for _ in range(int(cliff.rng.integers(0, 3))):
                        count += cliff.lay(p + np.array([u(-1, 1), u(-1, 1)]) * 1.5 * w, w * u(0.35, 0.65))
    return count


def without_teeth(cliff):
    """Leaves out rocks that lie in the ground, and those that hardly look out of the steep flank of the ramp, where the
    slope cuts them into teeth. At the end, so that all others stay where they are."""
    keep, way = [], RAMP_B - RAMP_A
    for k, (p, _) in enumerate(cliff.body):
        place = np.stack([p[:, 0] + PLATFORM[0], PLATFORM[1] - p[:, 1]], -1)
        out = p[:, 2] > cliff.ground.many(*place.T)
        if out.any():
            middle = place[out].mean(0)
            river = way[0] * (middle[1] - RAMP_A[1]) < way[1] * (middle[0] - RAMP_A[0])
            if not (river and ramp_far(middle) < 10.0 and ramp_way(middle) < 0.66):
                keep.append(k)
    cliff.round_ones = {new for new, k in enumerate(keep) if k in cliff.round_ones}
    cliff.hulls, cliff.body = [cliff.hulls[k] for k in keep], [cliff.body[k] for k in keep]
    cliff.mesh = cliff.mesh.only(keep)


def without_hidden(cliff):
    """Leaves out the triangles that lie in other rocks or below the ground all over: nobody can see them."""
    p, n, uv, f, color, flag, way = cliff.mesh.arrays()
    own, steps = np.repeat(np.arange(len(cliff.hulls)), [len(faces) for faces in cliff.mesh.faces]), 9
    spots = np.array([(a, b, steps - a - b) for a in range(steps + 1) for b in range(steps + 1 - a)]) / steps
    q = np.einsum("sk,tkc->tsc", spots, p[f])  # places all over each triangle
    hidden = q[..., 2] < cliff.ground.many(q[..., 0] + PLATFORM[0], PLATFORM[1] - q[..., 1]) - 0.35
    for k, (planes, (corners, _)) in enumerate(zip(cliff.hulls, cliff.body)):
        near = np.nonzero(((q > corners.min(0)) & (q < corners.max(0))).all(2).any(1) & (own != k))[0]
        hidden[near] |= (q[near] @ planes[:, :3].T - planes[:, 3]).max(2) < -0.04
    used, f = np.unique(f[~hidden.all(1)], return_inverse=True)
    out = Mesh()
    out.add(p[used], n[used], uv[used], f.reshape(-1, 3), color[used], flag[used])
    return out


def build():
    """All rocks, and how many each row has."""
    cliff = Cliff(Ground(HEIGHTS), SEED)
    u, choice, count = cliff.u, cliff.rng.choice, []
    below = lambda *lows: lambda high, ground: high - choice(lows) - u(0, 0.22)
    share = lambda a, b: lambda high, ground: ground + (high - ground) * u(a, b)
    low = lambda a, b: lambda high, ground: ground + u(a, b)
    wall = Wall(cliff)
    count.append(wall.beside_the_water((4.2, 5.4), (0.5, 0.9), below(0.3, 0.5), piled=False))
    count.append(wall.beside_the_water((3.4, 4.6), (1.4, 2.0), share(0.34, 0.5), piled=False))
    count.append(wall.row((3.8, 10.5), (0.50, 0.70), 1.0, (-0.2, 1.9), below(0.25, 0.3, 0.5, 1.4, 3.4)))
    count.append(wall.row((2.8, 7.0), (0.56, 1.0), 0.9, (1.2, 3.0), share(0.20, 0.66), most=5.5))
    count.append(wall.row((1.4, 3.4), (0.8, 2.0), 0.75, (1.9, 3.6), low(0.8, 2.3), most=3.4))

    def river_side(q):
        return q[0] < 54 and q[1] < -30 and not (ramp_far(q) < 13.0 and ramp_way(q) < 0.45) and np.linalg.norm(q - PLATFORM) < 41.0

    def slope(q, e):
        return cliff.ground.slope(q, (q - PLATFORM) / np.linalg.norm(q - PLATFORM), e)

    def steep_meadow(q):
        return not river_side(q) and ramp_far(q) > 13.0 and np.linalg.norm(q - PLATFORM) < 41.0 and slope(q, 1.5) > 0.72

    count.append(terrace(cliff, 7.4, [9.6, 10.0, 10.3], (4.2, 9.5), (0.56, 0.76), 0.97, (-0.1, 1.0), river_side))
    count.append(terrace(cliff, 4.4, [6.9, 7.6, 7.9, 10.0], (4.2, 9.5), (0.56, 0.76), 0.97, (0.0, 1.4), river_side))
    count.append(terrace(cliff, 1.3, [3.9, 4.7, 5.0, 7.3], (3.8, 9.0), (0.56, 0.80), 0.95, (0.0, 1.4), river_side))
    count.append(terrace(cliff, -1.3, [0.6, 1.4, 1.9, 4.4], (2.6, 6.4), (0.62, 1.1), 0.85, (0.0, 1.2), river_side, turn=9.0, flat=0.3))
    often = lambda q: 0.42 if slope(q, 1.5) < 0.95 else 0.92  # single rocks where the meadow is steep, a wall where it is steeper
    for level, tops in ((6.4, [8.2, 8.9, 9.6]), (3.0, [4.8, 5.6, 6.5])):
        count.append(terrace(cliff, level, tops, (3.6, 8.4), (0.6, 1.0), often, (-0.1, 1.1), steep_meadow, turn=8.0, drop=1.3, meadow=True))

    def hillside(q):
        return np.linalg.norm(q - PLATFORM) < 41.0 and slope(q, 1.0) > 0.45

    count.append(stones(cliff, (12.5, 9.2, 5.2, 2.0, 0.4), (5.0, 15.0), (0.7, 1.9), hillside))
    without_teeth(cliff)
    return cliff, count


def main():
    cliff, count = build()
    everything = sum(len(f) for f in cliff.mesh.faces)
    mesh = open_sky(without_hidden(cliff), rays=24, reach=9.0, ground=-3.0)
    start = np.cumsum([0] + [len(p) for p, _ in cliff.body])
    body = np.concatenate([p for p, _ in cliff.body]), np.concatenate([f + s for (_, f), s in zip(cliff.body, start)])
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else str(OUT)

    def kept_free(p):
        return in_water(p, 0.6) or ramp_far(p) < 6.3 or np.linalg.norm(p - COURT) < COURT_R + 1.0

    def bare(x, y, z):
        """High on the steep bank of the brook, where the ground is painted as rock and a plant would hang on it like a picture."""
        p = np.array([x, z])
        fall = math.hypot(cliff.ground.slope(p, np.array([1, 0])), cliff.ground.slope(p, np.array([0, 1])))
        return x < 40 and abs(z - brook_z(x)) < 9.5 and abs(y - cliff.ground.at(p)) < 0.5 and fall > 1.2 and y > WATER_Y + 0.9

    growing = [row for row in plants(cliff, PLATFORM, kept_free, cliff.rng) if not bare(*row[1:4])]
    # bushes and ferns in front of the flat triangles of the ground at the foot of the small waterfall
    for kind, x, z, size in (
        ("bush_round", 34.1, -66.2, 0.80), ("fern", 34.5, -65.6, 1.25), ("bush_round", 35.2, -65.6, 0.62), ("fern", 33.6, -65.9, 1.10),
        ("fern", 35.0, -65.0, 1.05), ("grass_tuft", 33.9, -65.2, 1.20), ("grass_tuft", 34.6, -66.7, 1.15), ("fern", 35.9, -65.3, 1.20),
    ):
        growing.append([kind, x, round(cliff.ground.at(np.array([x, z])) - 0.08, 3), z, size, 0.4, 1.0])
    triangles = save_glb(out, "kit_eyrie_cliff", [mesh], "PaintedRock", body=body, extras=dict(plants=growing))
    print({kind: sum(row[0] == kind for row in growing) for kind in sorted({row[0] for row in growing})})
    print("%d rocks %s, %d of %d triangles show, %d in the body" % (len(cliff.body), count, triangles, everything, len(body[1])))


if __name__ == "__main__":
    main()
