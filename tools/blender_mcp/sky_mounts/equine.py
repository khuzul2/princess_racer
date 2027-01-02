"""Pegasus and alicorn: the horse of the ground mounts with wings.

Skin, head, eyes, coat, hair and harness come from the ground mounts' own modules (`ground_template.py` and the others in
the folder above), which stay as they are. Here the shoulder is opened for the root of a wing, the joints get their own
names and places, and everything is turned into the parts that `build.py` writes out. Needs Blender's Python (bpy).
"""
import math
import os
import tempfile
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import ground_body as gb
import ground_coat as gc
import ground_rig as gr
import ground_tack as gk
import ground_template as gt
from ground_hair import RestSurface, chain_weight, paint_silk, paint_strands
import ground_loft
from ground_loft import PX
import ground_styles as gs
from . import feathers, livery, saddlery, shoulder, tresses
from .parts import Part
from .rig import Rig
from .shapes import unit
from .skin import body_uv2
from .uvpaint import smoothstep

MATERIALS = ('body', 'accents', 'eye_sclera', 'eye_iris', 'eyelash')
BLEND = (-.05, .10)                          # place along the arm where the skin goes over from the chest to the wing
SIDE = np.array([-1.0, 1, 1])
FAN = ((-1.3, 1.6), (-.2, 6.2), (2.2, 10.9), (5.8, 14.6), (5.1, 10.9), (8.0, 11.6), (6.3, 8.1), (9.0, 8.2), (6.8, 5.5), (8.8, 5.0), (5.6, 2.9), (1.6, .3))      # outline of a fetlock wing in cm: back, up
HUB = (2.6, 5.2)                             # sees every corner of the outline
FAN_SIZE = 1.5                               # how many times larger the wings at the fetlocks are than their drawing
SLIM = (('crown_%s', .885, .89),)             # rows of the legs: how wide and how long they stay
EAR = (                                      # rings of an ear from its foot up: place along it, how wide and deep; then across and forward: rim, flank; back; then the hollow: beside its middle, middle
    (-.20, .50, .62, (.24, 1.20), (.96, .30), -.60, (.14, 1.10), 1.02),
    (.09, .66, .86, (.20, .84), (.98, -.08), -1.0, (.12, .70), .58),
    (.36, 1.0, 1.0, (.98, .34), (.78, -.58), -1.0, (.52, -.10), -.60),
    (.62, .85, .90, (1.0, .30), (.72, -.62), -1.0, (.52, -.117), -.62),
    (.83, .48, .72, (1.0, .30), (.72, -.62), -1.0, (.52, -.117), -.62))
CELLS = {'hoof': (.02, .02, .32, .42), 'fan': (.69, .02, .97, .58), 'disc': (.70, .64, .94, .88), 'sole': (.03, .48, .33, .78)}      # places on the texture of the hard parts: u0, v0, u1, v1; the horn keeps its column
PIECES = {'iron': 'iron', 'breast': 'breastplate plate buckle chest medal hips pendant', 'bridle': 'crown throat cheek nose brow rosette bit jewel'}      # parts of the harness; the rest is the saddle
gk.PLATES['vee'] = ((0, 6.2), (6.5, 5.9), (12.8, 4.4), (12.0, -.8), (5.4, -5.8), (0, -14.5), (-5.4, -5.8), (-12.0, -.8), (-12.8, 4.4), (-6.5, 5.9))      # brow plate, as in ground_tack.PLATES


def skull():
    """Small armature with the bones that `ground_body.new_eyes` puts in place."""
    data = bpy.data.armatures.new('skull')
    arm = bpy.data.objects.new('skull', data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for n in ('Head', 'Jaw', 'Ear_L', 'Ear_R', 'Eye_L', 'Eye_R', 'EyelidUpper_L', 'EyelidUpper_R', 'EyelidLower_L', 'EyelidLower_R'):
        b = data.edit_bones.new(n)
        b.head, b.tail = (0, 0, 0), (0, .1, 0)
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def rest_surface(shape):
    """The resting skin for the hair, from what `ground_hair.RestSurface` reads of a Blender object."""
    one = lambda **k: SimpleNamespace(**k)
    at = {n: i for i, n in enumerate(sorted({n for w in shape.w for n in w}))}
    body = one(vertices=[one(co=c, groups=[one(group=at[n], weight=x) for n, x in w.items()]) for c, w in zip(shape.co, shape.w)],
               polygons=[one(material_index=m, vertices=f) for f, m in zip(shape.faces, shape.mat)], materials=shape.materials)
    return RestSurface(one(data=body, vertex_groups=[one(index=i, name=n) for n, i in at.items()]), one(data=one(bones=[])))


def corner_normals(V, faces):
    """Smooth normals of a mesh of triangles and quads, weighted by the angle at every corner."""
    out = np.zeros_like(V)
    for f in faces:
        for k, v in enumerate(f):
            a, b = V[f[(k + 1) % len(f)]] - V[v], V[f[k - 1]] - V[v]
            n = np.cross(a, b)
            d = np.linalg.norm(n)
            if d > 1e-14:
                out[v] += n / d * np.arctan2(d, a @ b)
    return unit(out)


class Coat(gk.Coat):
    """The skin as the saddler sees it. Tack does not follow the wings."""

    def weights(self, q, skip=()):
        return super().weights(q, ('Ear_', 'Wing') + tuple(skip)) or {'Chest': 1.0}


class Paper(saddlery.Paper):
    """There are more straps here than on the ground mounts, so each gets a little less of the texture."""

    def cell(self, name, band, a, b, look, scale=.5, **more):
        return super().cell(name, band, a, b, look, scale * (.86 if band == 'leather' and look not in ('flaps', 'seat') else 1), **more)


class Saddle(gk.Saddle):
    def seat(self, rim):
        """With a rounder back: seen from behind its sides went up straight to a corner."""
        rings = self.style.get('seat', gk.SEAT)
        usual = {n: rings[n] for n in ('roll', 'top')}
        rings.update({n: tuple((x, y, w * (1 + more * float(smoothstep(538, 556, x)))) for x, y, w in usual[n]) for n, more in (('roll', -.075), ('top', .145))})
        try:
            super().seat(rim)
        finally:
            rings.update(usual)

    def pad_lift(self, q):
        """`pad room` in the style of the harness lifts the pad off a back that is uneven beside the root of the wing."""
        return super().pad_lift(q) + self.style.get('pad room', 0.0)

    def lines(self):
        """`pad steps back` in the harness (rows of the drawing, pixels) keeps the front edge of the pad clear of the root of the wing."""
        back, key = self.style.get('pad steps back'), 6 if self.t.id == 'mount_horse' else 7
        usual = gk.PADS[key]
        if back:
            gk.PADS[key] = tuple((x + (float(np.interp(y, *back)) if y is not None and x < 520 else 0.0), y) for x, y in usual)
        try:
            super().lines()
        finally:
            gk.PADS[key] = usual

    def horn(self):
        """The knob on the pommel, in a shape of its own if the harness gives one: rings (sx, sy, half length, half width, how much the front is higher)."""
        if 'horn' not in self.style:
            return super().horn()
        tack, n, rows = self.tack, 12, self.style['horn']
        w, turn = tack.coat.weights(self.px(503.0, 365.0)), 2 * np.pi * np.arange(n) / n
        rings = [[tack.put(self.px(sx - a * np.cos(t), sy - tilt * np.cos(t), b * np.sin(t)), w) for t in turn] for sx, sy, a, b, tilt in rows]
        tip, cell = tack.put(self.px(rows[-1][0], rows[-1][1] - 1.2), w), tack.plain('leather', 'horn')
        low = np.mean([tack.co[v][2] for v in rings[0]])
        flat = lambda f: tack.paper.uv(cell, *((.025 + .6 * tack.co[v][0], .02 + .5 * (tack.co[v][2] - low)) for v in f))
        for r, q in zip(rings[:-1], rings[1:]):
            mid = np.mean([tack.co[v] for v in r + q], axis=0)
            for i in range(n):
                f = (r[i], r[(i + 1) % n], q[(i + 1) % n], q[i])
                tack.face(f, flat(f), np.mean([tack.co[v] for v in f], axis=0) - mid, 60.0)
        for i in range(n):
            f = (rings[-1][i], rings[-1][(i + 1) % n], tip)
            tack.face(f, flat(f), (0, 0, 1), 60.0)


class Harness(gk.Harness):
    """The harness of the ground mounts. With `plate` in its style a large worked plate lies over the breast, held by two straps."""
    AXIS = .60                                   # the plate is laid around an upright line in the chest, this far ahead
    TURNS = (0, 15, 31, 48, 66, 84)              # its columns, in degrees from the front
    ROWS = 3

    def stirrups(self):
        """Leathers over the flaps, then hanging free, and irons that stand across the foot. Returns the place of the right tread."""
        k, s, t = self.k, self.saddle, self.t
        out, drop = self.style['stirrup']
        tread = np.array([out, s.px(517.0, 0)[1], t.at(t.spec['saddle'][0], 357.0)[2] + drop])

        def make():
            rows = self.tack.lay(s.path((517, 'skirt'), (517, 410), (517, 442)), 4.0 * k, ts=(0.0, .33, .66, 1.0), over=s.flat)
            saddlery.hang(self.tack, rows, tread, 4.0 * k, lambda f: {'Leather_R': 1.0})
            saddlery.stirrup(self.tack, tread, {'Iron_R': 1.0})
        self.pair(make)
        return tread

    def billets(self):
        """Without the small stud below the pommel, which would lie under the wing."""
        self.stud = lambda *a: None
        if self.style.get('billet'):
            super().billets()

    def bridle(self):
        ring, k = self.tack.ring, self.k

        def wire(middle, out, radius, wire, weights, count=8, **more):
            """The ring of the bit is a round wire, with a flat one its edges are so sharp that they count as folded leather. It has more corners, too."""
            ring(middle, out, radius, (1.25 * k, 1.15 * k) if isinstance(wire, tuple) else wire, weights, count=14 if more.get('look') == 'bit' else count, **more)
        strap = self.strap

        def hang(line, half, band, look, count, *more, **given):
            """The throat strap has most of its rows where it goes round under the throat, or it hangs there as a V."""
            if look == 'throat':
                given.setdefault('ts', self.style.get('throat rows', (0, .30, .55, .72, .83, .92, 1)))
            return strap(line, half, band, look, count, *more, **given)
        self.tack.ring, self.strap = wire, hang
        try:
            super().bridle()
        finally:
            del self.tack.ring, self.strap

    def breastplate(self):
        style, k, tack = self.style, self.k, self.tack
        if 'plate' not in style:
            return self.breast_band() if 'climb' in style else super().breastplate()
        spec = style['plate']
        height = lambda sy: self.t.at(0, sy)[2]
        for (pad, corner, half), n in zip(spec['straps'], 'ab'):
            tack.now = 'breastplate ' + n
            path = [q for x in pad for q in (self.saddle.path(x, (x[0] - 5, x[1] + 2))[:1] if x[0] > 480 else [self.spot('flank', *x)])]
            path.append(self.around(math.radians(corner[0]), height(corner[1])))
            rows = []
            self.pair(lambda: rows.extend(self.over_pad(path, half * k, box=n == 'a')))
            tack.now = 'buckle'
            r = rows[spec.get('buckle', 3)]
            self.pair(lambda: tack.badge(r['mid'] + r['out'] * .0035, r['out'], unit(np.cross(r['side'], r['out'])), [(x * k * half / 2.8, y * k) for x, y in ((3.9, 2.9), (3.9, -2.9), (-3.9, -2.9), (-3.9, 2.9))],
                                         .0050, self.coat.weights(r['base']), lift=0.0, bend=0.0, bevel=False, look='buckle'))
        tack.now = 'plate'
        self.pair(lambda: self.plate(spec, height))
        tack.now = 'chest strap'
        material, sy = style['chest']
        self.pair(lambda: self.chest_strap(sy, 503 + self.saddle.shift, 4.2 * k, material))

    def over_pad(self, path, half, box, thick=.004):
        """A strap that comes out below the flap and lies with its whole thickness on the pad, until it goes down to the coat."""
        rows = self.tack.lay(path, half, rows=5, floor=((0.0, .12, .26, .46), (.018, .015, .009, .003)), over=self.saddle.pads)
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff([r['mid'] for r in rows], axis=0), axis=1))])
        for r, t in zip(rows, run / run[-1]):
            r['mid'] = r['mid'] + r['out'] * (thick * (1 - smoothstep(.34, .60, t)))
        self.tack.ribbon(rows, thick, 'leather', 'breast strap', box=box, slope=.0012)
        return rows

    def breast_band(self):
        """The band climbs over the edge of the pad and ends there under a rosette. `climb` in the style: heights of the band above the coat
        (shares of its length, metres); `end`: radius of the rosette in pixels."""
        style, k, tack, usual, rows = self.style, self.k, self.tack, self.strap, []

        def strap(line, half, band, look, count, *more, **given):
            if look == 'band':
                given.update(floor=style['climb'], over=self.saddle.pads)
            laid = usual(line, half, band, look, count, *more, **given)
            if look == 'band':
                rows[:] = laid
            return laid
        self.strap = strap
        try:
            super().breastplate()
        finally:
            del self.strap
        tack.now = 'band end'
        r = rows[0]
        n = 8
        shape = [(style['end'] * k * math.sin(2 * math.pi * (i + .5) / n), style['end'] * k * math.cos(2 * math.pi * (i + .5) / n)) for i in range(n)]
        self.pair(lambda: tack.badge(r['mid'] + r['out'] * .0040, r['out'], (0, 0, 1), shape, .0070, self.coat.weights(r['base']), lift=0.0, bend=0.0, bevel=False, look='rosette'))

    def hips(self):
        """A broad band from the edge of the pad round the hip to below the tail, as one ring over the cleft of the thighs, with pendants.
        `hips` in the style: `line` as (degrees from the front, height on the sheet), seen from an upright line in the pelvis at `axis`."""
        spec, k, tack = self.style['hips'], self.k, self.tack
        axis, half = np.array([0, self.t.at(spec['axis'], 0)[1], 0]), spec['half'] * k
        rows, fine, z, low = saddlery.around_hips(self, axis, [(a, self.t.at(0, sy)[2]) for a, sy in spec['line']], half, spec.get('rows', 8))
        tack.now = 'hips'
        self.pair(lambda: tack.ribbon(rows, .0050, 'metal', 'hip band', box=False, ends=(False, False), slope=.0012))
        tack.now = 'pendant'
        for a in spec.get('drops', ()):
            a = math.radians(a)
            h, r0 = np.interp(a, fine, z) - half * .8, np.interp(a, fine, low)
            q = axis + (0, 0, h) + np.array([np.sin(a), np.cos(a), 0]) * r0
            n = self.coat.near(q)[1]
            self.pair(lambda: tack.badge(q, unit((n[0], n[1], 0)), (0, 0, 1), [(x * k, y * k) for x, y in ((-2.6, 1.0), (2.6, 1.0), (3.0, -8.5), (0, -14.0), (-3.0, -8.5))], .0045, self.coat.weights(q), lift=.0045, bend=0.0, bevel=False, look='pendant'))

    def around(self, a, z):
        """Point of the skin seen from the line in the chest, `a` in radians from the front, at the height z."""
        return self.coat.ray((0, self.AXIS, z), (np.sin(a), np.cos(a), 0))

    def plate(self, spec, height):
        """Right half of the plate: a smooth shield over the skin with a ridge in the middle, closed behind.
        spec: `top` and `low` edge as (degrees, height on the sheet)."""
        turns = np.radians(self.TURNS)
        edge = [np.interp(np.degrees(turns), *zip(*[(a, height(sy)) for a, sy in spec[n]])) for n in ('top', 'low')]
        fine, share = np.linspace(0, turns[-1], 41), np.linspace(-.12, 1.12, 32)
        lo, hi = (np.interp(fine, turns, e) for e in edge[::-1])
        radius = np.array([[np.linalg.norm(self.around(a, h + (l - h) * s) - [0, self.AXIS, h + (l - h) * s]) for s in share] for a, h, l in zip(fine, hi, lo)])
        smooth = np.vstack([radius[:0:-1], radius])                # its own mirror image goes on beyond the middle
        for _ in range(3):                                          # the plate bridges the hollows of the breast
            soft = smooth
            for axis, n in ((0, 9), (1, 7)):
                soft = np.apply_along_axis(lambda r: np.convolve(np.pad(r, n // 2, mode='edge'), np.full(n, 1 / n), 'valid'), axis, soft)
            smooth = np.maximum(smooth, soft)
        smooth = smooth[len(radius) - 1:]
        r0 = float(smooth[:, 5:-5].mean())
        out = [(r0 * a, -h) for a, h in zip(turns, edge[0])] + [(r0 * a, -l) for a, l in zip(turns[::-1], edge[1][::-1])]
        b0, b1 = min(q[1] for q in out), max(q[1] for q in out)
        cell = self.tack.paper.cell('plate', 'metal', (-.008, max(q[0] for q in out) + .004), (b0 - .004, b1 + .004), 'breastplate', spec.get('scale', .8), outline=out)
        thick, lean = spec.get('thick', .0085), .0045

        def point(i, j, front):
            """Corner of the plate: column, row, front or back."""
            a, s = turns[i], j / self.ROWS
            z0, z1 = edge[0][i], edge[1][i]
            if front:                                               # the front is drawn in a little, so that the edge can be seen
                a -= lean / r0 * (i == len(turns) - 1)
                z0, z1 = z0 - lean, z1 + lean
            z = z0 + (z1 - z0) * s
            r = np.interp(np.interp(z, (edge[1][i], edge[0][i]), (1, 0)), share, [np.interp(a, fine, smooth[:, m]) for m in range(len(share))])
            u = i / (len(turns) - 1)
            r += .0045 + .0035 * u + .0065 * smoothstep(.45, 1, s) * (1 - smoothstep(0, .5, u))      # room for the straps below
            if front:
                rim = min(u and 1 - u, s, 1 - s) if u else min(s, 1 - s)
                r += thick + .0035 * smoothstep(0, .3, rim) + .0060 * (i == 0)
            return self.tack.put([np.sin(a) * r, self.AXIS + np.cos(a) * r, z]), self.tack.paper.uv(cell, (r0 * a, -z))[0]

        n, m = len(turns), self.ROWS + 1
        top, back = ([[point(i, j, f) for j in range(m)] for i in range(n)] for f in (True, False))
        face = lambda q, way, crease: self.tack.face([p[0] for p in q], [p[1] for p in q], way, crease)
        for i in range(n - 1):
            mid = turns[i:i + 2].mean()
            way = np.array([np.sin(mid), np.cos(mid), 0])
            for j in range(m - 1):
                face([top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]], way, 50)
                face([back[i][j], back[i + 1][j], back[i + 1][j + 1], back[i][j + 1]], -way, 50)
            face([top[i][0], top[i + 1][0], back[i + 1][0], back[i][0]], (0, 0, 1), 50)
            face([top[i][-1], top[i + 1][-1], back[i + 1][-1], back[i][-1]], (0, 0, -1), 50)
        for j in range(m - 1):
            face([top[-1][j], top[-1][j + 1], back[-1][j + 1], back[-1][j]], (np.cos(turns[-1]), -np.sin(turns[-1]), 0), 50)


class Comb(gs.Comb):
    def beside(self, line, d, stretch=1.0):
        """As on the ground mounts, also for lines whose points have the half width as third number."""
        return tuple((*q, *p[2:]) for q, p in zip(super().beside(tuple(p[:2] for p in line), d, stretch), line))

    def drape(self, side, line, near=2.4, far=6.0, cross=2.0, roots=True, flick=0.0, height=0.0, roll=0.0, tuck=0.0, dive=None):
        """As on the ground mounts, but the roll over the crest lies down on the narrow neck on its far side, where it stood off like an awning."""
        pts = super().drape(side, line, near, far, cross, roots, flick, height, roll, tuck, dive)
        if roots and tuck:
            pts[0][2] -= 3.0 * self.k                                   # its root stays below the roll
        if roots and roll:
            k = self.k * (1.0 - .6 * float(smoothstep(436, 456, line[0][0])))
            for i, deep, off in ((0, 11.0, -.8), (1, 4.5, 2.6)):
                y, top = pts[i][1], self._crest(pts[i][1])[1]
                pts[i] = np.array([-side * min(roll * k, self.surf.side(y, top - deep * k, -side) + off * k), y, top - deep * k])
        return pts

    def mane(self, mesh, side, tiers, below=.0035, **look):
        """As on the ground mounts, but the lower tier stays `below` metres under the upper one, through which its ridges came where the upper locks part."""
        low, high = ([t for t in tiers if (t[0] == 'under') == u] for u in (True, False))
        v0, f0 = len(mesh.verts), len(mesh.faces)
        super().mane(mesh, side, low, **look)
        v1, f1 = len(mesh.verts), len(mesh.faces)
        super().mane(mesh, side, high, **look)
        if v1 == v0 or len(mesh.faces) == f1:
            return
        tree = BVHTree.FromPolygons([Vector(v) for v in mesh.verts], [tuple(f) for f in mesh.faces[f1:]])

        def sink(p):
            N = self.out(p)
            hit = tree.ray_cast(Vector(p + N * .06), Vector(-N), .085)[0]
            return 0.0 if hit is None else max(0.0, below - float((np.array(hit) - p) @ N))
        V = np.array(mesh.verts[v0:v1])
        groups = [[i - v0 for i in f] for f in mesh.faces[f0:f1]]
        groups = [[i] for i in range(len(V))] + [list(e) for e in {tuple(sorted((f[i - 1], f[i]))) for f in groups for i in range(len(f))}] + groups
        for _ in range(5):
            move = np.zeros(len(V))
            for g in groups:
                move[g] = np.maximum(move[g], sink(V[g].mean(0)))
            V -= np.array([self.out(p) for p in V]) * np.minimum(move, .012)[:, None]
            if move.max() < 3e-4:
                break
        mesh.verts[v0:v1] = list(V)

    def fringe(self, mesh, locks, *, lines=(0, 0), v=(.06, .76), middle=None, **sheet):
        """As on the ground mounts, but one smooth mass at first: the drawn lines between the locks begin at lines[0] of their length and are complete at
        lines[1]. middle: place on the sheet around which the mass arches, else that of the ground mounts."""
        cell = mesh.uv
        mesh.uv = lambda stamp, u, y: cell(stamp, .5 + (u - .5) * (.60 + .40 * float(smoothstep(lines[0], max(lines[1], 1e-6), (y - v[0]) / (v[1] - v[0])))), y)
        if middle:
            _, y0, z0 = self.t.at(*middle)
            self.head = lambda p, *_: unit(np.array([p[0], 2.2 * max(0.0, p[1] - y0), max(p[2] - z0, 6 * self.k)]))
        try:
            super().fringe(mesh, locks, v=v, **sheet)
        finally:
            del mesh.uv
            self.__dict__.pop('head', None)

    def ridge(self, mesh, *given, **look):
        """As on the ground mounts, but it comes out from under the locks before it with a narrow root, where it began like a band that is cut off."""
        lock = mesh.lock
        mesh.lock = lambda path, *a, **k: lock([path[0] - self.out(path[0]) * 5.0 * self.k, *path[1:]], *a, **dict(k, root=.15))
        try:
            super().ridge(mesh, *given, **look)
        finally:
            del mesh.lock

    def curls(self, mesh, locks, gap=2.0, high=3.4, head=None, v=(.10, .90)):
        """Locks that rise out of the finished mane and leave it with a tip that curls up. locks: half width, line of (sx, sy, w), share of its length
        that hugs the mane. The front one lies on the root of the one behind it. head: as `wrap` of `forelock`, for strands on the forehead."""
        ts = (0, .11, .23, .36, .49, .62, .75, .88, 1)
        out = (lambda p: self.head(p, head)) if head else self.out
        weight = chain_weight(lambda p: {'Head': 1.0}, 'ManeDynCrown', 2, start=.20, gain=.65) if head else lambda t, p: self.skin(p)
        for i, (width, line, on) in reversed(list(enumerate(locks))):
            below, first = _Above(mesh, out), len(mesh.verts)
            mesh.lock(self.free(line), width * self.k, high * self.k, out, weight, ts=ts, sides=3, stamp=gs.OVER[1 + i % 3], v0=v[0], v1=v[1], root=.12, belly=.38, power=1.12, cup=.25, soft=.8)
            rows = np.array(mesh.verts[first:first + 3 * (len(ts) - 1)]).reshape(-1, 3, 3)
            outs = np.array([[out(q) for q in row] for row in rows])
            slim = smoothstep(.10, .50, np.array(ts[:-1])) / (.12 + .88 * smoothstep(0, .32, np.array(ts[:-1])))                         # and out of the mane with a point
            rows[:, ::2] = rows[:, 1:2] + (rows[:, ::2] - rows[:, 1:2]) * np.minimum(slim, 1)[:, None, None]
            rise = smoothstep(.02, .40, np.array(ts[:-1]))                                                                              # it comes up slowly, without a step
            move = np.array([[((gap + high * (k == 1)) * r - 3.0 * (1 - r)) * self.k - below.depth(q) for k, q in enumerate(row)] for r, row in zip(rise, rows)])      # onto the mane
            move = np.where(move > 0, move, move * smoothstep(on + .28, on, np.array(ts[:-1]))[:, None])
            way = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rows[:, 1], axis=0), axis=1))]
            stiff = (move[None] - .16 * np.abs(way[:, None] - way[None])[..., None])[:, 1:].max(1)                                     # a lock bridges the gaps between those below it
            stiff[:, ::2] = np.maximum(stiff[:, ::2], stiff[:, 1:2] - .20 * width * self.k)
            stiff[0] = move[0].max() - 7 * self.k                                                                                      # its root is hidden in the mane
            mesh.verts[first:first + 3 * (len(ts) - 1)] = list((rows + outs * stiff[..., None]).reshape(-1, 3))
            mesh.verts[-1] = mesh.verts[-1] + outs[-1, 1] * stiff[-1, 1]


    def temples(self, mesh, locks, high=3.0, v=(.05, .62)):
        """Small locks beside the ears that fall from the crest over the upper ends of the headstall; without them one looks there under the edge of the mane.
        locks: side, half width, line of (sx, sy, w) and cell."""
        for side, width, line, cell in locks:
            mesh.lock(self.free([(x, y, -side * w) for x, y, w in line]), width * self.k, high * self.k, self.out, lambda t, p: self.skin(p), ts=(0, .16, .34, .54, .76, 1), sides=3,
                      stamp=gs.OVER[cell], v0=v[0], v1=v[1], root=.55, belly=.40, power=1.25, cup=.45, soft=.8)

    def tufts(self, mesh, feathers, cells=(1, 3, 2, 4), v=(.08, .96), turn=None):
        """A small wing of single curved feathers on the outer side of every fetlock, swept back and up. feathers: half width, height of the ridge, line
        of (back, up, out) in cm from the skin there, from the upper one down. turn: by how many degrees each of them faces the rear: with different ones
        the tuft has body from every side."""
        for foot, next_ in (('front', 'knee'), ('rear', 'hock')):
            j = self.rig.legs[foot, 1]
            up = unit(j[next_] - j['fetlock'])
            back = unit(np.array([.20, -.98, 0]) - up * (np.array([.20, -.98, 0]) @ up))
            out = np.cross(back, up) * np.sign(np.cross(back, up)[0])
            skin = np.array(self.surf.skin.ray_cast(Vector(j['fetlock'] + out * .3), Vector(-out))[0])
            for side in (1, -1):
                def weight(_, p):
                    w = self.rig.along(foot, np.array([[abs(p[0]), p[1], p[2]]]))
                    return {n + ('_R' if side > 0 else '_L'): float(x[0]) for n, x in w.items()}
                for (wide, high, line), cell, a in zip(feathers, cells, turn or [None] * len(feathers)):
                    look = unit((out - .30 * back if a is None else out * np.cos(np.radians(a)) - back * np.sin(np.radians(a))) + .15 * up) * [side, 1, 1]
                    stamp = gs.OVER[cell] if cell < len(gs.OVER) else cell
                    path = [(skin + (back * b + up * h + out * o) * .01) * [side, 1, 1] for b, h, o in line]
                    mesh.lock(path, wide * .01, high * .01, lambda p, look=look: look, weight, ts=(0, .30, .58, .82, 1), sides=3, stamp=stamp, lining=stamp, v0=v[0], v1=v[1], root=.45, belly=.40, power=1.35,
                              cup=.22, soft=.6, surf=self.surf, gap=.002, free=.25)


class _Above:
    """How far a point lies above the locks that `mesh` holds so far; stands for `RestSurface` when a lock has to stay off them."""

    def __init__(self, mesh, out):
        self.tree, self.out = BVHTree.FromPolygons([Vector(v) for v in mesh.verts], [tuple(f) for f in mesh.faces]), out

    def depth(self, p, far=.12):
        out = self.out(p)
        hit = self.tree.ray_cast(Vector(p + out * far), Vector(-out), 2 * far)[0]
        return 1.0 if hit is None else float((np.asarray(p) - np.array(hit)) @ out)


class Horse:
    """Template, skin, harness and joints of one mount. `body` is its entry for `ground_template.MOUNTS`, `harness` the one
    for `ground_tack.STYLES`."""

    def __init__(self, mount_id, body, wing, harness, horn=False, fetlock_wings=False):
        gt.MOUNTS[mount_id], gk.STYLES[mount_id] = body, harness
        self.id, self.wing, self.horn, self.fetlock_wings = mount_id, wing, horn, fetlock_wings
        self.t = gt.Template(mount_id)
        plain = ground_loft.EYES['horse']
        ground_loft.EYES['horse'] = dict(plain, **{k: ground_loft.EYES[body['lids']][k] for k in ('rim', 'lid')})       # its eyelids have as many corners: the texture is laid out on this template
        self.paper = gt.Template('mount_horse')
        ground_loft.EYES['horse'] = plain
        for _, wall in self.t.hooves:                             # it starts inside the skin; as wide as the skin's edge, both would cross in a ragged line
            ring = np.array(wall.co[:12])
            wall.co[:12] = list(ring.mean(0) + (ring - ring.mean(0)) * (.90, .90, 1))
        self.rims = {}
        self.ankles()
        self.ears()
        self.lips()
        self.lids()
        self.k, self.head = self.t.k, self.t.head
        self.anchor = self.t.joint(gt.SOCKETS['SaddleAnchor'])
        self.joints = gr.Rig(None, self.t)
        self.skin()
        self.saddle_up()

    # ------------------------------------------------------------ surface
    def ankles(self):
        """Slimmer cannons and pasterns than the outline of the sheet, so that the fetlock shows, and a coat that ends close to the hoof."""
        for side in ('front', 'rear'):
            for row, wide, long in SLIM:
                ids = self.t.rows[row % side]
                ring = np.array([self.t.co[v] for v in ids], float)
                mid = .5 * (ring.min(0) + ring.max(0))
                for v, q in zip(ids, mid + (ring - mid) * (wide, long, 1)):
                    self.t.co[v] = q

    def ears(self):
        """Ears that grow out of the head. On the template their open side runs down to the skull and ends there as if cut off; here both rims meet above it, and
        the foot is a round stem."""
        h, n = self.t.head, self.t.ear_base
        ear = self.t.spec['ear']
        a, b, k = h.p(*ear['base']), h.p(*ear['tip']), PX * h.s
        axis, size = unit(b - a), np.linalg.norm(b - a)
        x, y, z = ear['face']
        c, s = math.cos(h.a), math.sin(h.a)
        f = np.array([x, y * c - z * s, z * c + y * s])
        f = unit(f - axis * (f @ axis))
        side = np.cross(axis, f)
        for i, (t, wide, deep, rim, flank, back, inner, middle) in enumerate(EAR):
            o = a + axis * size * t + side * ear.get('bend', 0.0) * k * math.sin(math.pi * max(0.0, t)) - f * .10 * size * math.sin(math.pi * float(np.clip(t, 0, 1)))
            o = o - np.array([ear.get('sink', 0.0) * k, 0, 0]) * (t < 0)
            row = [(rim[0], rim[1]), (flank[0], flank[1]), (0, back), (-flank[0], flank[1]), (-rim[0], rim[1]), (-inner[0], inner[1]), (0, middle), (inner[0], inner[1])]
            for j, (u, v) in enumerate(row):
                q = o + side * u * wide * ear['width'] * k + f * v * deep * ear['depth'] * k
                self.t.co[n + 8 * i + j] = h.co[n + 8 * i + j - self.t.head_base] = q

    def lips(self):
        """A mouth that closes: on the template the lower lip ends 11 pixels behind the upper one. It reaches forward here below the edge of the upper lip, whose front corner is rounder."""
        h, base = self.t.head, self.t.head_base
        low = [i for i, g in enumerate(h.tag) if g == 'chin']
        for i in range(low[0], low[-1] + 1):                      # with the points of the hollow behind its edge
            x, y, w = (float(v[0]) for v in h.pixel(h.co[i]))
            k = float(np.clip((332.0 - x) / 13.6, 0, 1))
            h.co[i] = self.t.co[base + i] = h.p(x - 7.2 * k ** 1.2, y + (1.6 * k if h.tag[i] == 'chin' and y > 365.0 - 14.0 * (1 - k) else 0), w * (1 - .28 * k))
        i = low[0] - 1
        h.co[i] = self.t.co[base + i] = h.p(*h.lip(309.2, 365.7))
        i, (x, y, _), edge = low[-1], h.pixel(h.co[low[-1]]), h.pixel(h.co[low[-6]])                # the middle of its front edge is as high as the corners beside it
        h.co[i] = self.t.co[base + i] = h.p(float(x[0]), float(edge[1][0]) + .5)
        lip = h.lip
        h.lip = lambda x, y: (lambda q: (q[0], q[1] - 1.0 * float(np.clip((326.0 - x) / 10.0, 0, 1))))(lip(x, y))      # the painted line between them lies a little higher there

    def lids(self):
        """An outer corner of the eye that lies in the skin: on the template the rim stands some millimetres proud of it there, which drew a stray dash of ink above the lash."""
        h, base = self.t.head, self.t.head_base
        for i, g in enumerate(h.tag):
            if g == 'lid':
                x, y, w = (float(v[0]) for v in h.pixel(h.co[i]))
                k = float(smoothstep(5.5, 9.4, x - h.look['at'][0]))
                if k:
                    h.co[i] = self.t.co[base + i] = h.p(x, y, w - np.sign(w) * 1.25 * k)

    def skin(self):
        """Skin, hooves, horn and eyes with weights by the names of the joints."""
        s, t = gb.Shape(), self.t
        s.materials = [SimpleNamespace(name='mat_mount_' + m) for m in MATERIALS]
        self.shape = s
        _, _, feet = gb.add_template(s, t, self.paper)
        self.regions = gc.regions(self.paper)
        self.uv = livery.layout(self.paper, self.regions)
        gc.skin_uv(s, self.uv)                                    # before any face is dropped: it counts faces
        if self.horn:
            at = len(s.co)
            gb.new_horn(s, t)
            wall = np.array(s.co[at:])                            # `horn` is (width, length) as shares of the usual ones
            foot, tip = wall[:12].mean(0), max(wall, key=lambda p: np.linalg.norm(p - wall[0]))
            along = np.outer((wall - foot) @ unit(tip - foot), unit(tip - foot))
            axis, out = unit(tip - foot), wall - foot - along
            for i, wide, deep in ((0, 1.96, .022), (12, 1.20, .007)):      # its foot runs on into the forehead instead of rounding off above it
                out[i:i + 12] *= wide
                along[i:i + 12] -= axis * deep
            s.co[at:] = list(foot + along * self.horn[1] + out * self.horn[0])
        arm = skull()
        gb.new_eyes(s, arm, t)
        self.eye, self.lid = (np.array(arm.data.bones[n + '_R'].head_local[:]) for n in ('Eye', 'EyelidUpper'))
        data = arm.data
        bpy.data.objects.remove(arm, do_unlink=True)
        bpy.data.armatures.remove(data)
        ids = sorted(s.part)
        for v, w in zip(ids, self.joints.skin([s.co[v] for v in ids])):
            q, part, x = s.co[v], s.part[v], 'R' if s.co[v][0] > 0 else 'L'
            mirror = (1 if x == 'R' else -1, 1, 1)
            if part == 'fold':
                continue                                          # moves with the lid, see `new_eyes`
            if part == 'chin':
                far = np.linalg.norm(q * mirror - t.head.corner()) / (PX * t.head.s)
                k = float(np.clip((far - 4.0) / 9.0, 0.0, 1.0))
                w = {'Jaw': .35 + .65 * k, 'Head': .65 - .65 * k}
            elif part in ('ear_R', 'ear_L'):
                w = {'Ear_' + x: 1.0}
            elif part in ('lid', 'pit'):
                w = {'Head': 1.0}
            elif part in ('leg_f', 'leg_r') and q[2] < 1.04 * feet['front' if part == 'leg_f' else 'rear']:
                w = {('Front' if part == 'leg_f' else 'Rear') + 'Foot_' + x: 1.0}
            else:
                w = self.at_wing(q * mirror, w, x)
            s.w[v] = w
        s.smooth('mat_mount_body')
        s.smooth('mat_mount_accents')
        gb.calm_jaw(s, t)
        out = t.head.gaze()[0]
        for f, normals in zip(s.faces, s.nrm):                    # the lid is lit as when it is closed
            parts = [s.part.get(v) for v in f]
            if 'fold' in parts and 'pit' not in parts:
                normals[:] = [out * (np.sign(s.co[v][0]), 1, 1) if p == 'fold' else n for v, p, n in zip(f, parts, normals)]

    def at_wing(self, q, w, side):
        """The skin at the root of the wing goes over from the shoulder to the arm."""
        d, wing = q - self.wing.o, self.wing
        s, f, h = d @ wing.ex, d @ wing.ey, d @ wing.ez
        k = float(smoothstep(*BLEND, s) * smoothstep(.24, .14, np.hypot(f, h * 1.3)))
        out = {n: x * (1 - k) for n, x in w.items()}
        if k > 0:
            out['WingShoulder_' + side] = k
        return out

    def coat(self, rig):
        """The skin on which the wing grows."""
        s = self.shape
        T = np.array([(f[0], f[i], f[i + 1]) for f, m in zip(s.faces, s.mat) if m == 0 for i in range(1, len(f) - 1)])
        return shoulder.Coat([tuple(c) for c in s.co], T, self.matrix(rig, s.w))

    # ------------------------------------------------------------ harness
    def saddle_up(self):
        """Saddle, straps and bridle, made as `ground_tack.build` makes them."""
        t, coat, style = self.t, Coat(self.shape), gk.STYLES[self.id]
        k = self.tack = gk.Tack(coat, t.k)
        k.paper = Paper()
        saddle = Saddle(t, coat, k, style)
        h, self.stirrup = Harness(t, coat, k, saddle, style), None
        for k.now in ('girth', 'stirrups', 'billets', 'breastplate', 'bridle'):
            got = getattr(h, k.now)()
            self.stirrup = got if k.now == 'stirrups' else self.stirrup
        if 'hips' in style:
            h.hips()
        self.bit = h.bit
        for i, n in enumerate(k.part):                            # the irons hang free and move as one piece
            if n == 'stirrups' and np.mean([u for u, _ in k.uv[i]]) > .7:
                k.part[i] = 'iron'

    def harness(self, rig):
        """The tack as parts: saddle with its straps, irons, breastplate, bridle."""
        t, joint = self.tack, {n: i for n, i in rig.jidx.items()}
        where = {n: g for g, names in PIECES.items() for n in names.split()}
        return [saddlery._piece(t, [i for i, n in enumerate(t.part) if where.get(n.split()[0], 'saddle') == g], joint, g) for g in ('saddle', *PIECES)]

    # ------------------------------------------------------------ hooves and the small wings at the fetlocks
    def hoof_uv(self, p):
        """The wall of the hoof unrolled from the heel to the toe, both sides alike."""
        u0, v0, u1, v1 = CELLS['hoof']
        for k, foot in enumerate(('front', 'rear')):
            wall = np.array(self.t.hooves[k][1].co[:12], float)
            x0, y0 = .5 * (wall[:, :2].min(0) + wall[:, :2].max(0))
            round_ = lambda q: 1 - np.abs(np.arctan2(np.abs(q[:, 0]) - abs(x0), q[:, 1] - y0)) / np.pi
            on = (np.abs(p.V[:, 1] - y0) < .30) & (p.V[:, 2] < .2)
            top = p.V[on, 2].max()
            p.uv[on] = np.column_stack([u0 + (u1 - u0) * round_(p.V[on]), v1 - (v1 - v0) * (k + .04 + .92 * p.V[on, 2] / top) / 2])      # front hoof above the rear one
            by = np.argsort(round_(wall))
            self.rims[foot] = (round_(wall)[by], wall[by, 2] / top)      # the upper edge of the hoof on the texture
        # the sole as seen from below, which shows with every stride and in flight: corners of its own, the toe at the top
        u0, v0, u1, v1 = CELLS['sole']
        down = np.cross(p.V[p.F[:, 1]] - p.V[p.F[:, 0]], p.V[p.F[:, 2]] - p.V[p.F[:, 0]])
        flat = np.flatnonzero((down[:, 2] < -.85 * np.linalg.norm(down, axis=1)) & (p.V[p.F][..., 2].max(1) < .1))
        ids, new = np.unique(p.F[flat], return_inverse=True)
        n, Q = len(p.V), p.V[ids]
        uv = np.zeros((len(ids), 2))
        for k in (0, 1):                                          # one hoof, then the other
            on = (Q[:, 1] > Q[:, 1].mean()) == (k == 0)
            lo, hi = Q[on].min(0), Q[on].max(0)
            uv[on] = (Q[on, :2] - lo[:2]) / (hi - lo)[:2]
        p.F[flat] = n + new.reshape(-1, 3)
        p.V, p.N, p.W, p.ol = np.vstack([p.V, Q]), np.vstack([p.N, np.tile([0, 0, -1.0], (len(ids), 1))]), np.vstack([p.W, p.W[ids]]), np.concatenate([p.ol, p.ol[ids]])
        p.uv = np.vstack([p.uv, np.column_stack([u0 + (u1 - u0) * uv[:, 0], v1 - (v1 - v0) * uv[:, 1]])])

    def fans(self, rig):
        """A gold disc and a fan of feathers on the outer side of every fetlock of the +X side."""
        V, F, U, W = [], [], [], []
        coat = self.tack.coat
        for foot, bone in (('front', 'FrontShin_R'), ('rear', 'RearHock_R')):
            j = self.joints.legs[foot, 1]
            up = unit(j['knee' if foot == 'front' else 'hock'] - j['fetlock'])
            back = unit(np.array([.20, -.98, 0]) - up * (np.array([.20, -.98, 0]) @ up))
            out = np.cross(back, up) * np.sign(np.cross(back, up)[0])
            z = j['fetlock'] + up * .030 + back * .006
            hit = coat.ray(z + out * .3, -out)
            place = lambda b, h, o: hit + back * b + up * h + out * o
            big = lambda b, h, o: place(b * FAN_SIZE, h * FAN_SIZE, o)
            w = np.zeros(len(rig.joints))
            w[rig.jidx[bone]] = 1

            def add(points, faces, uv):
                n = len(V)
                V.extend(points), U.extend(uv), W.extend([w] * len(points)), F.extend([[n + i for i in f] for f in faces])
            # the fan: a flat lens that opens outward towards its tips
            u0, v0, u1, v1 = CELLS['fan']
            uv = lambda b, h: (u0 + (u1 - u0) * np.clip((b + .017) / .112, 0, 1), v1 - (v1 - v0) * np.clip((h + .002) / .152, 0, 1))
            rim = np.array(FAN) * .01
            flare = lambda b, h: .006 + .9 * np.clip(b, 0, 1) ** 1.35 * .32 + .05 * max(h, 0)
            n, hub = len(rim), np.array(HUB) * .01
            points = [big(b, h, flare(b * FAN_SIZE, h * FAN_SIZE)) for b, h in rim] + [big(*hub, flare(*(hub * FAN_SIZE)) + o) for o in (.0060, -.0055)]
            add(points, [f for i in range(n) for f in ((i, (i + 1) % n, n), ((i + 1) % n, i, n + 1))], [uv(b, h) for b, h in rim] + [uv(*hub)] * 2)
            # the disc: its edge sinks into the coat, a low dome with a rim
            u0, v0, u1, v1 = CELLS['disc']
            turn = 2 * np.pi * np.arange(7) / 7 + .2
            low, high = ([place(r * np.cos(a), r * np.sin(a) + .004, o) for a in turn] for r, o in ((.0280, -.006), (.0245, .0150)))
            face = [f for i in range(7) for f in ((i, (i + 1) % 7, 7 + (i + 1) % 7), (i, 7 + (i + 1) % 7, 7 + i), (7 + i, 7 + (i + 1) % 7, 14))]
            uv = lambda r, a: (u0 + (u1 - u0) * (.5 + .5 * r * np.cos(a)), v0 + (v1 - v0) * (.5 - .5 * r * np.sin(a)))
            add(low + high + [place(0, .004, .0195)], face, [uv(1, a) for a in turn] + [uv(.87, a) for a in turn] + [uv(0, 0)])
        V = np.array(V)
        F = self.outward(V, np.array(F))
        return feathers.corner_part('accents', V, F, np.array(U)[F], np.array(W), 50, 'fans')

    @staticmethod
    def outward(V, F):
        """Closed pieces, turned so that all faces look outward."""
        F = F.copy()
        piece = np.arange(len(V))
        while True:                                               # corners that hang together get the same number
            new = piece.copy()
            np.minimum.at(new, F.ravel(), np.repeat(piece[F].min(1), 3))
            if (new == piece).all():
                break
            piece = new
        for n in np.unique(piece[F[:, 0]]):
            on = piece[F[:, 0]] == n
            a, b, c = (V[F[on][:, k]] - V[F[on][0, 0]] for k in range(3))
            if np.einsum('ij,ij->', a, np.cross(b, c)) < 0:
                F[on] = F[on][:, ::-1]
        return F

    # ------------------------------------------------------------ joints
    def skeleton(self, chains=()):
        """chains: spring bones as (names, parent, points, end, pair)."""
        t, g, h, r = self.t, self.joints, self.head, Rig()
        flat = lambda q: np.array([0.0, *q])
        out, up, _ = h.gaze()
        r.bone('Root', None, [0, 0, 0])
        head = h.p(371, 294)
        r.chain(gr.TRUNK, 'Root', [flat(q) for q in g.spine + [g.chest] + g.neck] + [head], head + [0, .2, 0])
        seat = self.anchor
        r.bone('SaddleAnchor', 'Spine_02', seat, (0, 0, 1), socket=True)
        r.pair('Stirrup', 'Spine_02', self.stirrup, (0, 0, 1), socket=True)
        r.bone('PassengerSnatchAnchor', 'Pelvis', seat + [0, -.546, -.050], (0, 0, 1), socket=True)
        r.bone('ChamfronSocket', 'Head', h.p(334, 283), (0, 0, 1), socket=True)
        r.pair('ReinBit', 'Head', self.bit, (0, 0, 1), socket=True)
        r.bone('Jaw', 'Head', h.p(366, 318), (0, 1, -.06))
        ear = t.spec['ear']
        r.pair('Ear', 'Head', h.p(*ear['base']), h.p(*ear['tip']) - h.p(*ear['base']), z=(0, 1, 0))
        r.pair('Eye', 'Head', self.eye, out, z=up)
        r.pair('EyelidUpper', 'Head', self.lid, out, z=up)
        r.pair('EyelidLower', 'Head', self.eye, out, z=up)
        f, b = g.legs['front', 1], g.legs['rear', 1]
        S = np.array([f['knee'][0], *g.shoulder])
        blade = np.array([S[0] * .82, *g.withers])
        r.pair('Scapula', 'Chest', blade, S - blade)
        fet, hoof = f['fetlock'], f['hoof']
        r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [S, f['knee'], fet, fet + (hoof - fet) * .55], hoof, pair=True)
        r.pair('FrontFoot', 'FrontPastern', hoof)
        x = b['hock'][0]
        r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[x, *g.hip], [x, *g.stifle], b['hock'], b['fetlock']], b['hoof'], pair=True)
        r.pair('RearFoot', 'RearPastern', b['hoof'])
        r.chain(['Tail_%02d' % (i + 1) for i in range(7)], 'Pelvis', g.tail[:7], g.tail[7])
        for names, parent, points, end, both in chains:
            r.chain(names, parent, points, end, pair=both)
        self.wing.add_bones(r)
        return r.finish()

    # ------------------------------------------------------------ parts
    def matrix(self, rig, weights):
        W = np.zeros((len(weights), len(rig.joints)))
        for i, w in enumerate(weights):
            for n, x in w.items():
                W[i, rig.jidx[n]] += x
        return W / W.sum(1, keepdims=True)

    def parts(self, rig):
        """Skin, hooves, horn and eyes as parts: the +X side, then its mirror image."""
        s, out = self.shape, []
        for k, mat in enumerate(MATERIALS):
            ids = [i for i, m in enumerate(s.mat) if m == k]
            x = {i: np.mean([s.co[v][0] for v in s.faces[i]]) for i in ids}
            middle = [i for i in ids if mat == 'accents' and min(s.co[v][2] for v in s.faces[i]) > .5]       # the horn
            for pick in ([i for i in ids if x[i] > 0 and i not in set(middle)], middle):
                if not pick:
                    continue
                p = self.part(rig, mat, pick)
                if mat == 'accents' and pick is not middle:
                    self.hoof_uv(p)
                    if self.fetlock_wings:
                        f = self.fans(rig)
                        q = f.mirrored(rig.twin)
                        q.uv = f.uv.copy()
                        out += [f, q]
                out.append(p)
                if pick is not middle:
                    q = p.mirrored(rig.twin)
                    if mat == 'accents':
                        q.uv = p.uv.copy()
                    out.append(q)
        return out

    def part(self, rig, mat, pick):
        s, index, F = self.shape, {}, []
        for i in pick:
            f = []
            for v, uv, n, a in zip(s.faces[i], s.uv[i], s.nrm[i], s.alpha[i]):
                key = (v, round(uv[0], 6), round(uv[1], 6), *np.round(n, 4), a)
                f.append(index.setdefault(key, len(index)))
            F.append(f)
        K = list(index)
        V = np.array([s.co[c[0]] for c in K])
        return Part(mat, V, np.array(F), unit(np.array([c[3:6] for c in K])), np.array([(c[1], 1 - c[2]) for c in K]), self.matrix(rig, [s.w[c[0]] for c in K]),
                    ol=np.array([c[6] for c in K]), tag=mat)

    def comb(self, design):
        """Lays the drawn hair on the body. Returns its spring chains for `skeleton` and its meshes."""
        chains, hair = design(Comb(self.t, self.joints, rest_surface(self.shape)))
        self.tucked = {n: self.tuck(m) for n, m in hair.items() if n != 'fetlocks'}
        return [(['%s_%02d' % (n, i + 1) for i in range(len(p) - 1)], parent, p[:-1], p[-1], False) for n, parent, p in chains], hair

    def hair(self, rig, mesh, tag='mane'):
        """Locks as one part, shaded as `HairMesh.to_object` does it."""
        V, proxy = np.array(mesh.verts), np.array(mesh.proxy)
        N, index, F = corner_normals(V, mesh.faces), {}, []
        for f, (uv, soft, under) in zip(mesh.faces, mesh.uvs):
            n = unit(N[list(f)] * (1 - soft) + proxy[list(f)] * soft)
            if under:                                             # an underside with the outer normals would catch the rim light
                a, b, c = V[list(f)[:3]]
                n = unit(unit(np.cross(b - a, c - a)) - .35 * n)
            ids = [index.setdefault((v, *np.round(q, 5), *np.round(m, 4)), len(index)) for v, q, m in zip(f, uv, n)]
            if len(f) == 3:
                F.append(ids)
            else:
                i, j, k, m = ids
                F += [[i, j, k], [i, k, m]] if np.linalg.norm(V[f[0]] - V[f[2]]) <= np.linalg.norm(V[f[1]] - V[f[3]]) else [[i, j, m], [j, k, m]]
        K = np.array(list(index))
        v = K[:, 0].astype(int)
        return Part('mane', V[v], np.array(F), unit(K[:, 3:6]), K[:, 1:3], self.matrix(rig, [mesh.weights[i] for i in v]), ol=self.quiet(mesh, V, N)[v], tag=tag)

    @staticmethod
    def owners(mesh):
        """The first point of the lock that each point of the hair belongs to: locks are points that hang together by faces."""
        owner = np.arange(len(mesh.verts))
        while True:
            new = owner.copy()
            for f in mesh.faces:
                new[list(f)] = new[list(f)].min()
            if (new == owner).all():
                return owner
            owner = new

    @classmethod
    def tuck(cls, mesh, low=.004, high=.014, deep=.006):
        """Edges that run level with the surface of a neighbour cross it again and again and show as a row of dark dashes. They go below it here,
        so that one lock grows out of the other; edges that lie clearly higher stay. Returns how many points moved."""
        owner, moved = cls.owners(mesh), 0
        for base in np.unique(owner):
            ids = np.flatnonzero(owner == base)
            n = (len(ids) - 1) // 3
            if len(ids) % 3 != 1 or n < 4 or (ids != np.arange(base, base + len(ids))).any():
                continue                                          # the thick core of the tail and the cap on the crest
            tree = BVHTree.FromPolygons([tuple(v) for v in mesh.verts], [list(f) for f in mesh.faces])
            for side in (0, 2):
                line, near = [base + 3 * i + side for i in range(n)], []
                for v in line:
                    p, best = Vector(mesh.verts[v]), None
                    for at, turn, face, _ in tree.find_nearest_range(p, high):
                        if owner[mesh.faces[face][0]] == base or mesh.uvs[face][2]:
                            continue
                        d = (p - at).dot(turn)
                        if ((p - at) - turn * d).length < .5 * abs(d) + .002 and (best is None or d < best[0]):
                            best = d, np.array(at - turn * deep)
                    near.append(best)
                down = [b is not None and -deep < b[0] < low for b in near]
                hidden = [b is not None and b[0] < low for b in near]
                for i in range(1, n - 1):
                    if near[i] is not None and near[i][0] >= low and hidden[i - 1] and hidden[i + 1]:
                        down[i] = True
                for v, b, d in zip(line, near, down):
                    if d:
                        mesh.verts[v] = b[1]
                        moved += 1
        return moved

    @classmethod
    def quiet(cls, mesh, V, N, reach=.009):
        """How strong the outline of each point of the hair is. Points just below another lock get none: it would break through as a row of dashes."""
        tree, owner = BVHTree.FromPolygons(V.tolist(), [list(f) for f in mesh.faces]), cls.owners(mesh)
        out = np.array(mesh.alpha, float)
        for i, p in enumerate(V):
            for at, n, face, d in tree.find_nearest_range(Vector(p), reach):
                if owner[mesh.faces[face][0]] != owner[i] and not mesh.uvs[face][2] and (Vector(p) - at).dot(n) < 5e-4:
                    out[i] = 0.0
                    break
        return out

    # ------------------------------------------------------------ everything together
    def make(self, design, res=2048, maps=True, look=None):
        """Rig, groups of parts and painted maps, as `build.finished` wants them. `design` draws the hair, `look` says how
        wings, strands and harness are painted."""
        chains, hair = self.comb(design)
        rig = self.skeleton(chains)
        body, tack = self.parts(rig), self.harness(rig)
        self.wing.coat = self.coat(rig)
        for p in self.wing.build(rig):
            q = p.mirrored(rig.twin)
            q.uv = p.uv.copy()                                    # both wings share one painting
            body += [p, q]
        groups = {'Mount_Body': body, 'Mount_Mane': [self.hair(rig, m, n) for n, m in hair.items() if n != 'fetlocks'], 'Mount_Tack': tack}
        if 'fetlocks' in hair:
            groups['Mount_Fetlocks'] = [self.hair(rig, hair['fetlocks'], 'fetlocks')]
        B = [p for p in body if p.mat == 'body']
        lo, hi = np.min([p.V.min(0) for p in B], 0), np.max([p.V.max(0) for p in B], 0)
        for p in sum(groups.values(), []):
            p.uv2 = body_uv2(p.V, lo, hi)
        return rig, groups, self.paint(look, res) if maps else {}

    def paint(self, look, res=2048):
        """All pictures of the mount by their names."""
        out = livery.coat(self, res, look.get('coat'), look['wings'])
        out['accent_mask'], out['accent_detail'] = livery.accents(CELLS, self.horn, rims=self.rims)
        out['wing_mask'], out['wing_detail'] = self.wing.paint(look['wings'])
        out['tack_detail'], out['tack_mask'] = livery.tack(self.tack.paper, self.id, self.k, look['tack'])
        if 'tresses' in look:
            out['mane_detail'] = tresses.paint(**look['tresses'])
        else:
            with tempfile.TemporaryDirectory() as folder:             # the strands are only written to files
                path = os.path.join(folder, 'mane.png')
                paint_silk(path, **look['silk']) if 'silk' in look else paint_strands(path, **look['strands'])
                image = bpy.data.images.load(path)
                image.colorspace_settings.name = 'Non-Color'
                w, h = image.size
                a = np.empty(w * h * image.channels, np.float32)
                image.pixels.foreach_get(a)
                out['mane_detail'] = np.round(a.reshape(h, w, -1)[::-1] * 255).astype(np.uint8)
                bpy.data.images.remove(image)
        for run in look.get('fade', ()):
            livery.fade(out['mane_detail'], **run)
        for run in look.get('pale', ()):
            livery.pale(out['mane_detail'], **run)
        return out
