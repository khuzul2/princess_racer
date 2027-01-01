"""Saddle, straps and metal of the flying mounts, made with the saddler of the ground mounts (ground_tack.py).

Their drawing of the saddle is laid on another back here. `Place` keeps its size, moves the columns ahead of the rider
together, so that the wings have room, lets the seat follow the mount's own back line and ends the pad at its own lower
edge. Straps run along points on the skin that the species module names. Needs Blender's Python (bpy, mathutils).
"""
import contextlib
import math
import numpy as np
import ground_tack as gt                     # brings Blender's modules along, so it comes before mathutils
import ground_tack_paint as gp
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from ground_hair import smoothstep
from .parts import Part
from .shapes import unit

SIDE = np.array([-1.0, 1, 1])
BACK = ((470, 478, 492, 508, 528, 548, 568, 587, 604), (336, 349.5, 362, 369.5, 373.6, 374, 371.5, 367.6, 364))  # back line of sheet 6
HOLLOW = (540.0, 362.0)                      # deepest place of the drawn seat
PAD_LOW = 442.5                              # lower edge of the drawn pad
SEAT = {n: list(r) for n, r in gt.SEAT.items()}   # the drawn seat with a rounder pommel: seen from the front the drawn one shows three teeth
SEAT['roll'][:4] = (494.3, 349.3, 0), (495.6, 349.6, 8), (499.8, 350.6, 14.5), (507.5, 352.4, 17.5)
SEAT['top'][:4] = (496.8, 344.7, 0), (498.2, 345.1, 6.5), (501.8, 346.4, 11.5), (509, 349.2, 12)
SEAT['middle'][:2] = (503.5, 343.6, 0), (509.5, 346.6, 0)


class Coat(gt.Coat):
    """The resting skin the way the saddler wants it. Tack does not follow limbs and wings."""
    SKIP = ('Ear_', 'Front', 'Rear', 'Wing')

    def __init__(self, halves, rig):
        o, tri, nrm = 0, [], []
        for p in halves:
            tri += [tuple(int(v) + o for v in f) for f in p.F]
            nrm += [[p.N[v] for v in f] for f in p.F]
            o += len(p.V)
        self.co, W = np.vstack([p.V for p in halves]), np.vstack([p.W for p in halves])
        name = [rig.names[j] for j in rig.joints]
        self.w = [{name[j]: float(r[j]) for j in np.flatnonzero(r > 1e-4)} for r in W]
        self.tri, self.nrm = tri, nrm
        self.tree = self.whole = BVHTree.FromPolygons([tuple(c) for c in self.co], tri)

    def weights(self, q, skip=SKIP):
        return super().weights(q, skip) or {'Spine_02': 1.0}


class Place:
    """Stands in for the template of a ground mount: where a pixel of the drawing lies on this mount."""

    def __init__(self, mount_id, coat, hollow, low, k=.0048, columns=((478, 478), (600, 600)), follow=.5, slant=0.0, wide=1.0):
        self.id, self.k, self.spec, self.coat = mount_id, k, {'saddle': (537.0,)}, coat
        (self.y, self.z), self.low, self.slant, self.wide, self.follow = hollow, low, slant, wide, follow
        self.drawn, self.used = np.array(columns, float).T
        c = np.arange(self.used[0] - 6, self.used[-1] + 6.5)
        top = [coat.ray((1e-4, self.at(x, 0)[1], 4.0), (0, 0, -1))[2] for x in c]
        self.top = c, HOLLOW[1] - (np.array(top) - self.z) / k                 # own back line, in pixels

    def at(self, sx, sy, w=0.0):
        return np.array([w * self.k, self.y + (HOLLOW[0] - sx) * self.k, self.z + (HOLLOW[1] - sy) * self.k])

    def column(self, y):
        return HOLLOW[0] - (y - self.y) / self.k

    def row(self, z):
        return HOLLOW[1] - (z - self.z) / self.k

    def pixel(self, q):
        """Place on the drawing for points of the seat; undoes `ring`."""
        q = np.atleast_2d(q)
        used = self.column(q[:, 1])
        sx = np.interp(used, self.used, self.drawn)
        return np.stack([sx, self.row(q[:, 2]) - self.follow * self.sag(sx), q[:, 0] / self.k / self.wide], 1)

    def x(self, sx):
        return np.interp(sx, self.drawn, self.used)

    def back(self, sx):
        """Own back line at a drawn column."""
        return np.interp(self.x(sx), *self.top)

    def sag(self, sx):
        """How much more the own back falls away from the hollow of the seat than the drawn one, in pixels."""
        return self.back(sx) - self.back(HOLLOW[0]) - (np.interp(sx, *BACK) - np.interp(HOLLOW[0], *BACK))

    def ring(self, points):
        return tuple((float(self.x(sx)), float(sy + self.follow * self.sag(sx)), w * self.wide) for sx, sy, w in points)

    def skirt(self, points):
        """The edge of the skirt goes with the seat."""
        return tuple((float(self.x(sx)), None if sy is None else float(sy + self.follow * self.sag(sx))) for sx, sy in points)

    def line(self, points, slant=0.0):
        """A line of the drawing on the own barrel: high up it goes with the seat, further down with the lower edge."""
        out, low = [], self.row(self.low)
        for sx, sy in points:
            if sy is None:
                out.append((float(self.x(sx)), None))
                continue
            hb = np.interp(sx, *BACK)
            s = np.clip((sy - hb) / (PAD_LOW - hb), 0.0, 1.02)
            out.append((float(self.x(sx) + slant * s), float(sy + self.follow * self.sag(sx) * (1 - s) + (low - PAD_LOW) * s ** 1.5)))
        return tuple(out)


class Saddle(gt.Saddle):
    """The drawn saddle on a `Place`."""

    def lines(self):
        t, s = self.t, self.style
        sx = np.arange(484.0, 596.0)
        lift = np.interp(sx, *gt.SKIRT_LIFT) + ((1 - t.follow) * t.sag(sx) + t.back(HOLLOW[0]) - np.interp(HOLLOW[0], *BACK)) * self.k
        self.high = t.x(sx), np.maximum(lift, s.get('least', .0275))
        self.pad = self.line(t.line(s.get('pad line', gt.PADS[7])), s.get('pad', 17), .014)
        self.flap = self.line(t.line(gt.FLAP, t.slant), s.get('flap', 11), .024)
        self.roll = self.line(t.line(gt.ROLL, t.slant), 4, .024)
        self.cushion = self.line(t.line(gt.CUSHION), 5, .026)
        self.skirt = self.line(t.skirt(gt.SKIRT), s.get('skirt', 11), self.skirt_lift)
        d = np.gradient(self.pad, axis=0)
        n = np.stack([-d[:, 1], d[:, 0]], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        mid = np.array([self.pad[:, 0].mean(), .5 * self.pad[:, 1].max()])
        n *= np.sign(np.einsum('ij,ij->i', n, mid - self.pad))[:, None]
        rim = s.get('rim', 4.5) * self.k
        self.band = self.pad + n * rim
        for i in (0, -1):                                # the rim meets the spine at a right angle
            self.band[i] = (self.pad[i][0] + math.copysign(rim, mid[0] - self.pad[i][0]), 0.0)

    def skirt_lift(self, sx):
        return float(np.interp(sx, *self.high))

    def flap_lift(self, q):
        edge = float(smoothstep(0.0, .05, gt.distance(q, self.flap)[0]))
        h = self.pad_lift(q) + .0085 + .0025 * edge
        if gt.inside(q, self.front):                     # the padded roll in front of the knee
            h += .0055 * float(smoothstep(0.0, .018, gt.distance(q, self.roll)[0])) * edge
        return h


class Paper(gt.Paper):
    """The gold edge of the pad gets a column of its own: in the metal column the checks take it for a stirrup iron."""
    BANDS = dict(gt.Paper.BANDS, edge=(.646, .698))

    def cell(self, name, band, a, b, look, scale=.5, **more):
        edge = look == 'rim'
        scale = 1.6 if look.startswith('gem') else scale      # small pieces that the eye goes to
        lo, hi = self.BANDS['edge' if edge else band]
        wide, tall = (a[1] - a[0]) * scale + .005, (b[1] - b[0]) * scale + .006
        top = self.pen['edge' if edge else band]         # the free upper end of the column, as steps: from, height; the field goes where it comes to lie lowest
        if not isinstance(top[0], tuple):
            top[:] = [(lo, .010)]
        best = None
        for x in [x for x, _ in top] + [max(lo, hi + .005 - wide)]:
            if x + wide <= hi + .005 + 1e-6:
                y = max(h for i, (q, h) in enumerate(top) if q < x + wide - 1e-9 and (top[i + 1][0] if i + 1 < len(top) else hi + .005) > x + 1e-9)
                best = min(best or (9, 9), (y, x))
        if best is None or best[0] + tall > 1.001:
            raise ValueError('no room for %s: %.3f x %.3f' % (name, wide, tall))
        y, x = best
        after = [h for q, h in top if q <= x + wide + 1e-9][-1]
        top[:] = sorted([t for t in top if t[0] < x - 1e-9 or t[0] > x + wide + 1e-9] + [(x, y + tall), (x + wide, after)])
        self.cells[name] = dict(more, band=band, look=look, u=x, v=y, a=a, b=b, scale=scale)
        return name


#           half of a stirrup iron (out, up) above its tread
IRON = ((0.0, .150), (.020, .146), (.045, .118), (.0595, .074), (.0660, .030), (.0672, .002), (.0545, -.0022))
TURN = 6.0                                                # degrees by which its outer branch is turned to the rear: it stands across the foot


def hang(tack, rows, tread, half, weights):
    """The stirrup leather from the last of its `rows` on the flap down to the iron, where its clasp takes up the bow. weights(f): bones on that way."""
    last, end, way = rows[-1], tread + np.array([0, 0, .135]), np.array([0.0, math.copysign(1.0, rows[-1]['side'][1]), 0.0])
    for f in (.34, 1.0):
        rows.append(dict(mid=last['mid'] + (end - last['mid']) * f, side=unit(last['side'] * (1 - f) + way * f), out=unit(last['out'] * (1 - f) + np.array([1.0, 0, 0]) * f),
                         half=half * (1 - .12 * f), base=last['base'], w=weights(f)))
    tack.ribbon(rows, .0055, 'leather', 'leathers', slope=.0035)


def stirrup(tack, tread, weights, turn=TURN):
    """An iron for the right foot: a narrow bow that stands across the foot, so that the boot goes through it, on a broad flat tread."""
    a = math.radians(turn)
    wide, ahead, up = np.array([math.cos(a), -math.sin(a), 0.0]), np.array([math.sin(a), math.cos(a), 0.0]), np.array([0.0, 0, 1])
    loop = [*IRON, *((-x, y) for x, y in IRON[:0:-1])]
    n, points, away, size = len(loop), [], [], []
    for i, (x, y) in enumerate(loop):
        d = np.array(loop[(i + 1) % n]) - np.array(loop[i - 1])
        d = unit(np.array([-d[1], d[0]]))
        d = -d if d @ np.array([x, y - .06]) < 0 else d
        points.append(tread + wide * x + up * y)
        away.append(wide * d[0] + up * d[1])
        size.append((.0030, .0185) if y < .01 else (.0045, .0058))
    rings, cell = [], tack.plain('metal', 'stirrup')
    for p, d, (r, h) in zip(points, away, size):         # the bow has a ridge outside, the tread is a plate: a ridge under it would be a knife's edge in front and behind
        low = (ahead * h * .90, ahead * -h * .90) if h > .01 else (ahead * 0,)
        ids = [tack.put(q, weights) for q in (p - d * r * .6 + ahead * h, p - d * r * .6 - ahead * h, *(p + d * r * 1.2 + q for q in low))]
        rings.append([*ids[:2], ids[-1], ids[2]])
    for i in range(n):
        j, a, b = (i + 1) % n, rings[i], rings[(i + 1) % n]
        step, mid = min(.07, float(np.linalg.norm(points[j] - points[i]))), .5 * (points[i] + points[j])
        paper = tack.paper.uv(cell, (.01, .005), (.03, .005), (.03, .005 + step), (.01, .005 + step))
        for k in range(4):
            l = (k + 1) % 4
            f = [(a[k], 0), (a[l], 1), (b[l], 2), (b[k], 3)]
            f = [q for q, e in zip(f, (True, a[l] != a[k], True, b[l] != b[k])) if e]
            if len(f) > 2:
                tack.face(tuple(q for q, _ in f), [paper[e] for _, e in f], np.mean([tack.co[q] for q, _ in f], axis=0) - mid, 100.0)


class Saddler(gt.Harness):
    """All tack of one mount. Every part is made on the right side and mirrored."""

    def __init__(self, fit, mount_id, hollow, low, style=None, **place):
        self.rig, self.id = fit.rig, mount_id
        self.coat = Coat(fit.halves, fit.rig)
        self.t = Place(mount_id, self.coat, hollow, low, **place)
        self.k, self.style = self.t.k, dict(style or {})
        self.style['seat'] = {n: self.t.ring(r) for n, r in SEAT.items()}
        self.tack, self.saddle = gt.Tack(self.coat, self.k), None
        self.tack.paper = Paper()
        fit.saddler = self

    # ---------------------------------------------------------- saddle
    def seat(self):
        kept = {k: list(v) if isinstance(v, list) else dict(v) if isinstance(v, dict) else v for k, v in vars(self.tack).items() if k != 'paper'}
        for more in range(6):                            # where the skin is uneven, the pad must be thicker or its edge would lie below the skin
            try:
                self.saddle = Saddle(self.t, self.coat, self.tack, dict(self.style, pad=self.style.get('pad', 17) + more))
                break
            except StopIteration:
                vars(self.tack).update({k: list(v) if isinstance(v, list) else dict(v) if isinstance(v, dict) else v for k, v in kept.items()})
                self.tack.paper = Paper()
        else:
            raise ValueError('the saddle pad does not lie on this back')
        self.tack.paper.cells['seat']['look'] = 'dyed seat'

    def nudge(self, place, by, reach=.004):
        """Moves the corners of the tack that lie at this place, on both sides."""
        hit = 0
        for i, q in enumerate(self.tack.co):
            q = np.asarray(q, float)
            side = 1.0 if q[0] >= -1e-6 else -1.0
            if np.linalg.norm(q * [side, 1, 1] - place) < reach:
                self.tack.co[i] = q + np.array(by, float) * [side, 1, 1]
                hit += 1
        assert hit, 'no corner of the tack at %s' % (place,)

    def _way(self, y0, *arcs, y1=None):
        """Points on the barrel at the distances `arcs` from the spine, from place y0 to place y1."""
        a, b = (self.t.column(y) * self.k for y in (y0, y0 if y1 is None else y1))
        out = []
        for i, s in enumerate(np.linspace(0, 1, 33)):
            q = np.interp(s, np.linspace(0, 1, len(arcs)), arcs)
            out.append(self.saddle.barrel.at((a + (b - a) * s, q))[0])
        return out

    def _edge(self, y, line):
        """Distance from the spine at which a line of the saddle is crossed lowest at the place y."""
        a, line = self.t.column(y) * self.k, np.asarray(line)
        hit = [p[1] + (q[1] - p[1]) * (a - p[0]) / (q[0] - p[0]) for p, q in zip(line[:-1], line[1:]) if min(p[0], q[0]) <= a <= max(p[0], q[0]) and p[0] != q[0]]
        return max(hit)

    def girth(self, y, wide=1.0, rows=7, off=0.0):
        """Comes out below the flap, passes over the edge of the pad and widens below the belly."""
        self.tack.now = 'girth'
        k, s, b = self.k, self.saddle, self.saddle.barrel
        edge, end = self._edge(y, s.pad), b.arc[int(round(self.t.column(y) - b.sx[0]))][-1]
        stiff = lambda r: self.coat.weights(r['base'])

        def make():
            top = self.tack.lay(self._way(y, edge - .055, edge + .100), 4.6 * k * wide, ts=(0.0, .30, .46, 1.0), over=s.pads,
                                floor=((0.0, .30, .46, 1.0), (.0180, .0170, .0160, .0042)))
            self.tack.ribbon(top, .0045, 'leather', 'girth top', slope=.003, weights=stiff)
            path = self._way(y, edge + .072, end)
            path[-1][0] = 0.0
            low = self.tack.lay(path, ((0.0, .15, .6, 1.0), tuple(w * k * wide for w in (4.7, 5.6, 7.6, 8.2))), rows=rows, floor=((0, .10, .3), (.0055, .0045, .002 + off)), lift=.0022 + off)
            self.tack.ribbon(low, .0052, 'leather', 'girth', slope=.004, ends=(True, False), weights=stiff)
        self.pair(make)

    def stirrups(self, sock, top, low=None, turn=TURN):
        """Leathers over the flaps, then hanging free, and the irons with their treads at `sock`. top: place under the skirt."""
        s, tread, up = self.saddle, np.asarray(sock, float), np.array([0.0, 0, 1])
        iron, low = {'Spine_02': 1.0}, tread[1] if low is None else low

        def make():
            self.tack.now = 'leathers'
            a0, a1 = self._edge(top, s.skirt) + .0025, self._edge(low, s.flap) - .012
            rows = self.tack.lay(self._way(top, a0, .5 * (a0 + a1), a1, y1=low), 3.8 * self.k, ts=(0.0, .5, 1.0), over=s.flat)
            skin = self.coat.weights(rows[-1]['base'])
            hang(self.tack, rows, tread, 3.8 * self.k, lambda f: {b: skin.get(b, 0.0) * (1 - f) + iron.get(b, 0.0) * f for b in set(skin) | set(iron)})
            self.tack.now = 'iron'
            stirrup(self.tack, tread, iron, turn)
        self.pair(make)

    def billet(self, y0, y1, share=(.42, .80)):
        """The short strap with a buckle across the flap."""
        self.tack.now, k, s = 'billets', self.k, self.saddle

        def make():
            a0, a1, a2 = self._edge(y0, s.skirt), self._edge(y0, s.flap), self._edge(y1, s.flap)
            rows = self.tack.lay(self._way(y0, a0 + .004, a0 + (a2 - a0) * share[1], y1=y1), 2.4 * k, ts=(0.0, .5, 1.0), floor=((0.0, .1), (.026, 0.0)), over=s.flat)
            self.tack.ribbon(rows, .0050, 'leather', 'billet', slope=.0030)
            r = rows[1]
            self.tack.badge(r['mid'] + r['out'] * .0035, r['out'], unit(np.cross(r['side'], r['out'])), [(x * k, y * k) for x, y in ((3.6, 2.4), (3.6, -2.4), (-3.6, -2.4), (-3.6, 2.4))], .0045,
                            self.coat.weights(r['base']), lift=0.0, bend=0.0, bevel=False, look='buckle')
        self.pair(make)

    # ---------------------------------------------------------- straps along points on the skin
    @contextlib.contextmanager
    def broadly(self, half):
        """Straps laid in here bank as the skin does across their whole width. The smooth normal of a coarse skin can lean twice as much, then one edge stands off."""
        near, ray = self.coat.near, self.coat.ray

        def bank(p):
            q, n = near(p)
            a = unit(np.cross(n, (0.0, 1, 0) if abs(n[1]) < .8 else (1.0, 0, 0)))
            across = []
            for d in (a, np.cross(n, a)):
                ends = [ray(q + d * s * half + n * .05, -n) for s in (1, -1)]
                across.append(ends[0] - ends[1] if all(e is not None for e in ends) else d)
            m = unit(np.cross(*across))
            return q, m * (1.0 if m @ n > 0 else -1.0)
        self.coat.near = bank
        yield
        del self.coat.near

    def belt(self, name, points, half, band='leather', look='strap', rows=6, thick=.0042, ends=(True, True), box=True, middle=(False, False), bone=None, scale=.5, cut=None, tied=None, drawn=None, hug=None, **more):
        """A strap through `points` of the right side; `middle` says which ends go on in the mirrored half. half in metres.
        cut: two places; the last end follows the line between them instead of being square. tied: a ring (middle, way out,
        radius) around whose wire the first end goes. drawn: what its look needs to know. hug: gap in which its hidden corners follow
        the coat, so that no daylight shows below it where it runs over the back."""
        self.tack.now = name
        P = np.array(points, float)
        for i, m in zip((0, -1), middle):
            if m:
                P[i][0] = 0.0
        w = (lambda r: {bone: 1.0}) if bone else None
        ends = tuple(e and not m for e, m in zip(ends, middle))

        def strap():
            way = self.tack.lay(P, half, rows=rows, **more)
            if tied is not None:
                c, n, r = (np.asarray(k, float) for k in tied)
                d = unit((way[0]['mid'] - c) - n * ((way[0]['mid'] - c) @ n))
                way.insert(0, dict(way[0], mid=c + d * (r - .0045) - n * (.5 * thick + .0010), out=n, side=unit(np.cross(d, n)) * np.sign(np.cross(d, n) @ way[0]['side'])))
            if cut is not None:
                r, (a, b) = way[-1], np.array(cut, float)
                m, s = (a + b) / 2, (b - a) - r['out'] * ((b - a) @ r['out'])
                r['mid'] = m + r['out'] * ((r['mid'] - m) @ r['out'])
                r['half'] = .5 * float(np.linalg.norm(s))
                r['side'] = s / np.linalg.norm(s) * np.sign(s @ r['side'])
            first = len(self.tack.co)
            self.tack.ribbon(way, thick, band, look, ends=ends, box=box, slope=.0012, weights=w, scale=scale, **(drawn or {}))
            if hug is not None:
                self._hug(way, first, hug)
        self.pair(strap)

    def _hug(self, way, first, gap):
        """Brings the two hidden corners of every row of a strap down to the coat; `gap` stays, also between the rows."""
        def room(p, n):
            hit = self.coat.tree.ray_cast(Vector(p + n * .004), Vector(-n), .06)
            return hit[3] - .004 - gap if hit[0] is not None else 0.0
        at = lambda i, j: np.asarray(self.tack.co[first + 4 * i + 2 + j], float)
        low = np.array([[np.clip(room(at(i, j), r['out']), 0, .012) for j in (0, 1)] for i, r in enumerate(way)])
        for _ in range(4):
            for i in range(len(way) - 1):
                n = unit(way[i]['out'] + way[i + 1]['out'])
                for j in (0, 1):
                    a, b = at(i, j) - way[i]['out'] * low[i, j], at(i + 1, j) - way[i + 1]['out'] * low[i + 1, j]
                    short = max(-room(a + (b - a) * f, n) for f in (.15, .3, .5, .7, .85))
                    if short > 0:
                        low[i, j], low[i + 1, j] = max(low[i, j] - short, 0), max(low[i + 1, j] - short, 0)
        for i, r in enumerate(way):
            for j in (0, 1):
                self.tack.co[first + 4 * i + 2 + j] = at(i, j) - r['out'] * low[i, j]

    def keel(self, name, points, half, look='strap', thick=.0042, scale=.5, ahead=0.0, **more):
        """A strap along the middle line of the body, from the breast down and back between the forelegs. It gets one
        row below every corner of the skin (or a little `ahead` of it), so that it follows the belly without a gap."""
        self.tack.now = name
        P = np.array(points, float)
        P[:, 0] = 0.0
        run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        t = np.linspace(0, run[-1], 400)
        line = np.stack([np.interp(t, run, P[:, k]) for k in range(3)], 1)
        C = np.array([q[:] for q in self.coat.co], float)
        C = np.unique(C[np.abs(C[:, 0]) < 1e-5].round(5), axis=0)
        d = np.linalg.norm(C[:, None] - line[None], axis=2)
        at = t[d.argmin(1)]
        k = np.flatnonzero((d.min(1) < .03) & (at > .035) & (at < run[-1] - .035))
        P = np.vstack([P[:1], C[k[np.argsort(at[k])]] + [0, ahead, 0], P[-1:]])
        self.tack.ribbon(self.tack.lay(P, half, ts='corners', across=False, **more), thick, 'leather', look, slope=.0012, scale=scale)

    def disc(self, name, p, r, thick=.0075, n=8, look='rosette', lift=.0035, bone=None, **more):
        """Round plate on the skin at the point p, on both sides."""
        self.tack.now = name
        q, m = self.coat.near(p)
        w = {bone: 1.0} if bone else self.coat.weights(q)
        self.pair(lambda: self.tack.badge(q, m, (0, 0, 1), gt.circle(r, n), thick, w, lift=lift, bevel=False, look=look, **more))

    def plate(self, name, p, kind, size, thick=.0085, up=(0, 0, 1), lift=.0045, bone=None, look=None, flush=None, **more):
        """Worked plate on the middle line at the point p. size: metres per unit of its outline (PLATES). flush: its rim is bent down until
        it stands so far off the skin, on the middle line and at the sides; flat, its ends stick up from a round skull."""
        self.tack.now = name
        q, n = self.coat.near(p)
        q[0] = n[0] = 0.0
        t, faces, low = self.tack, len(self.tack.faces), len(self.tack.co)
        t.badge(q, unit(n), up, [(x * size, y * size) for x, y in gt.PLATES[kind]], thick, {bone: 1.0} if bone else None, lift=lift, look=look or kind, **more)
        for i in range(faces, len(t.faces)):                 # where the body rises towards a corner of the plate, its upper side was laid with the face down
            f = t.faces[i]
            a, b, c = (np.asarray(t.co[v], float) for v in f[:3])
            if min(f) >= low + len(gt.PLATES[kind]) and np.cross(b - a, c - a) @ n < 0:
                t.faces[i], t.uv[i] = f[::-1], t.uv[i][::-1]
        if flush is not None:
            n, rim, count = unit(n), gt.PLATES[kind], len(gt.PLATES[kind])
            rings = ((low, 1.0), (len(t.co) - 2 * count - 1, 1.0), (len(t.co) - count - 1, .6))        # underside, edge, face
            for i, (x, _) in enumerate(rim):
                q = np.asarray(t.co[low + i], float)
                skin = self.coat.ray(q + n * .05, -n)
                down = 0.0 if skin is None else max(0.0, (q - skin) @ n - float(np.interp(abs(x), (0, max(abs(c[0]) for c in rim)), flush)))
                for first, share in rings:
                    t.co[first + i] = np.asarray(t.co[first + i], float) - n * down * share

    def hoop(self, name, p, r, wire=.0036, off=.008, bone=None, count=8, out=None):
        """Ring that lies on the skin at the point p, on both sides."""
        self.tack.now = name
        q, m = self.coat.near(p)
        m = m if out is None else unit(np.asarray(out, float))
        self.pair(lambda: self.tack.ring(q + m * off, m, r, wire, {bone: 1.0} if bone else self.coat.weights(q), count=count))
        return q + m * off, m, r

    # ---------------------------------------------------------- result
    @contextlib.contextmanager
    def on_thighs(self):
        """Tack made in here follows the thighs too: where they swing far they would come through a strap that stays with the pelvis."""
        self.coat.weights = lambda q, skip=(): Coat.weights(self.coat, q, tuple(n for n in Coat.SKIP if n != 'Rear'))
        yield
        del self.coat.weights

    def parts(self, groups=None):
        """The finished pieces. groups: name of a part -> name of the piece it belongs to; the rest goes to the saddle."""
        t, groups = self.tack, groups or {}
        joint = {self.rig.names[j]: i for i, j in enumerate(self.rig.joints)}
        where = lambda n: 'iron' if n == 'iron' else groups.get(n, 'saddle')
        out = []
        for g in sorted({where(n) for n in t.part}, key=lambda g: (g != 'saddle', g)):
            pick = [i for i, n in enumerate(t.part) if where(n) == g]
            out.append(_piece(t, pick, joint, g))
        return out

    def paint(self):
        """Colour and mask of the tack, drawn from the fields of all parts."""
        gp.STYLES[self.id] = dict(dict(tones={}, dyes={}, pommel=POMMEL), **STYLES[self.id])
        for n, f in LOOKS.items():
            gp.LOOKS[n] = f
        detail, mask = lines_of_gold(*gp.paint(self.tack.paper.cells, self.id, self.k))
        return [np.round(np.clip(a, 0, 1) * 255).astype(np.uint8) for a in (detail, mask)]


def around_hips(h, axis, line, half, rows=8, flat=None, hold=()):
    """Rows of a band round the hip to below the tail, one ring over the cleft of the thighs, for the tack of `h`. line: degrees from the front and heights, seen
    from an upright line in the pelvis at `axis`. rows: their number or their angles. flat: from this angle on the band runs straight across behind both thighs,
    below the root of the tail. hold: degrees and the share of the thigh bone there, for the rows from the first of them on: with the skin's own share the band would be
    lifted off for the poses in which the thighs swing back.
    Also the angles at which the skin was measured, the height there and how far the lower edge lies from the line."""
    fine = np.radians(np.arange(40, 181, 2.0))
    z = np.interp(np.degrees(fine), *zip(*line))
    ring = lambda dz: np.array([np.linalg.norm(h.coat.ray(axis + (0, 0, q + dz), (np.sin(a), np.cos(a), 0)) - axis - (0, 0, q + dz)) for a, q in zip(fine, z)])
    low, high = ring(-half), ring(half)
    if flat:
        chord = np.cos(np.radians(flat)) / np.cos(fine)
        low, high = (np.where(fine > np.radians(flat), np.minimum(q, np.interp(np.radians(flat), fine, q) * chord), q) for q in (low, high))
    bare = low, high
    for _ in range(3):                                          # bridges the hollows
        low, high = (np.maximum(q, np.convolve(np.concatenate([q[8:0:-1], q, q[-2:-10:-1]]), np.full(17, 1 / 17), 'valid')) for q in (low, high))
    if flat:                                                    # behind the thighs it stays as close as it was
        low, high = (np.where(fine > np.radians(flat - 12), b + (q - b) * smoothstep(np.radians(flat), np.radians(flat - 12), fine), q) for q, b in zip((low, high), bare))
    turns = np.radians(np.linspace(line[0][0], 180, rows) if np.ndim(rows) == 0 else rows)
    inside = fine[(fine > turns[0]) & (fine < turns[-1])]
    lifted, out = [], []
    for q in (low, high):                                       # the straight pieces between two rows clear the round of the thigh
        r = np.interp(turns, fine, q)
        for _ in range(12):
            x, y = (np.interp(inside, turns, r * f(turns)) for f in (np.sin, np.cos))
            short = np.interp(inside, fine, q) + .0010 - (x * np.sin(inside) + y * np.cos(inside))
            i = np.searchsorted(turns, inside) - 1
            need = np.zeros(len(turns))
            np.maximum.at(need, i, short), np.maximum.at(need, i + 1, short)
            r = r + need * .7
        lifted.append(r)
    for q, skin in zip(lifted, bare):
        q[0] = np.interp(turns[0], fine, skin) - .0045          # its front end lies on the skin, under the edge of the pad
    for a, r0, r1 in zip(turns, *lifted):
        q0 = axis + (0, 0, np.interp(a, fine, z))
        way = np.array([np.sin(a), np.cos(a), 0])
        p, q = (q0 + (0, 0, d) + way * (r + .0045) for d, r in ((-half, r0), (half, r1)))
        along = np.array([np.cos(a), -np.sin(a), 0])
        side = unit(q - p)
        base = h.coat.near(.5 * (p + q))[0]
        w = h.coat.weights(base)
        if hold and np.degrees(a) > hold[0][0] - .5:
            share, rest = np.interp(np.degrees(a), *zip(*hold)), {k: v for k, v in w.items() if 'Thigh' not in k}
            w = {k: v * (1 - share) / sum(rest.values()) for k, v in rest.items()}
            w |= {'RearThigh_R': share} if a < np.pi - .01 else {'RearThigh_R': share / 2, 'RearThigh_L': share / 2}
        out.append(dict(mid=.5 * (p + q), side=side, out=unit(np.cross(along, side)) * np.sign(np.cross(along, side) @ way), half=half, base=base, w=w))
    return out, fine, z, low


def lines_of_gold(detail, mask, reach=3):
    """Dark lines on gold have a brown of their own there and no material. Seen from afar they mix with the gold, which then lacks
    a part of its colour and looks white. Here they become dark gold instead."""
    metal = mask[..., 2].copy()
    for _ in range(reach):
        metal = np.maximum.reduce([metal, np.roll(metal, 1, 0), np.roll(metal, -1, 0), np.roll(metal, 1, 1), np.roll(metal, -1, 1)])
    own = np.clip(1 - mask[..., :3].sum(-1), 0, 1)
    k = own * (metal > .5) * smoothstep(.55, .40, detail.max(-1))
    detail = detail * (1 - k[..., None]) + k[..., None] * .30
    mask = mask.copy()
    mask[..., 2] += k
    mask[..., 3] *= 1 - k
    return detail, mask


LEGS = ('Front', 'Rear', 'Scapula', 'Talon')


def _piece(t, pick, joint, tag):
    """Some faces of the collected tack as one part: normals by area within the crease, corners split where they differ."""
    co = np.array(t.co)
    nrm, area, fans, edges = {}, {}, {}, {}
    for i in pick:
        f = t.faces[i]
        a, b, c = (co[v] for v in f[:3])
        n = np.cross(b - a, c - a) if len(f) == 3 else np.cross(c - a, co[f[3]] - b)
        area[i] = .5 * float(np.linalg.norm(n))
        nrm[i] = n / max(1e-15, 2 * area[i])
        for j, v in enumerate(f):
            fans.setdefault(v, []).append(i)
            edges.setdefault(frozenset((v, f[(j + 1) % len(f)])), []).append(i)
    hard = {e for e, g in edges.items() if len(g) != 2 or math.degrees(math.acos(float(np.clip(nrm[g[0]] @ nrm[g[1]], -1, 1)))) > min(t.crease[i] for i in g)}
    sides = {i: {frozenset((f[j], f[(j + 1) % len(f)])) for j in range(len(f))} for i, f in ((i, t.faces[i]) for i in pick)}
    normal = {}
    for v, faces in fans.items():
        left = set(faces)
        while left:
            fan, wait = set(), [left.pop()]
            while wait:
                f = wait.pop()
                fan.add(f)
                near = {g for g in left if any(v in e and e not in hard for e in sides[f] & sides[g])}
                left -= near
                wait += near
            n = unit(sum(nrm[f] * area[f] for f in fan))
            for f in fan:
                normal[v, f] = n
    index, V, N, U, W, F = {}, [], [], [], [], []
    for i in pick:
        f, ids = t.faces[i], []
        for v, u in zip(f, t.uv[i]):
            n = normal[v, i]
            if t.part[i] == 'seat':                      # the steep sides of the seat are shaded like a rounder one
                n = unit(n + np.array([0.0, 0, .45]))
            key = (v, round(u[0], 5), round(u[1], 5), *np.round(n, 3))
            if key not in index:
                index[key] = len(V)
                w = np.zeros(len(joint))
                on = t.w[v] if all(b in joint for b in t.w[v]) else {'Spine_02': 1.0}      # the leathers have no bones of their own here
                still = {b: x for b, x in on.items() if not b.startswith(LEGS)}
                for name, x in (still if tag == 'saddle' and sum(still.values()) > .05 else on).items():      # saddle and girth lie on the trunk, no leg pulls at them
                    w[joint[name]] += x
                V.append(co[v]); N.append(n); U.append(u); W.append(w / w.sum())
            ids.append(index[key])
        if len(f) == 3:
            F.append(ids)
        else:
            a, b, c, d = (co[v] for v in f)
            F += [[ids[0], ids[1], ids[2]], [ids[0], ids[2], ids[3]]] if np.linalg.norm(a - c) <= np.linalg.norm(b - d) else [[ids[0], ids[1], ids[3]], [ids[1], ids[2], ids[3]]]
    V, F = np.array(V), np.array(F)
    keep = np.linalg.norm(np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]), axis=1) > 1e-10
    return Part('tack', V, F[keep], N=np.array(N), uv=np.array(U), W=np.array(W), ol=.80, tag=tag)


# ---------------------------------------------------------------- how it is painted
POMMEL = ((509.0, 343.0), (512.0, 349.0), (507.8, 354.5), (503.6, 359.0), (501.3, 364.0), (500.6, 372.0))


def drawn_at(f):
    """Place on the drawing, front to back, of every texel of the seat, and where across the field its rings lie: seam, roll, top, middle."""
    rings = f.cell['rings']
    share = np.clip(f.b[:, 0] / f.cell['b'][1], 0, 1)
    lines = [np.interp(share, s, q[:, 0]) for _, s, q in rings]
    at = np.interp(f.a[0], [r[0] for r in rings], np.arange(len(rings)))
    i = np.minimum(at.astype(int), len(rings) - 2)
    return np.stack([lines[j] + (lines[j + 1] - lines[j]) * (x - j) for j, x in zip(i, at)], 1), [r[0] for r in rings[1:]]


def gild(f, d, tone=.84, line=.0011):
    """A raised gold piece where `d` (distance inside its edge) is positive, dark along its edge."""
    f.stroke(np.maximum(-d, 0), line, .42, .0020)
    w = f.cover(d)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * (tone + .16 * smoothstep(.0002, .0024, d) * smoothstep(.0100, .0045, d))


def dyed_seat(f, style):
    """The seat between its seams in the colour of the cloth, the skirt around it and the arch of the pommel in leather. A gold piping parts the two and widens to a band below
    the cantle; with `pommel dye` in the style the front edge of the pommel is gold."""
    gp.seat(f, style)
    sx, (seam, roll, top, middle) = drawn_at(f)
    behind = smoothstep(552.0, 574.0, sx)
    line = roll - .0060
    arch = (sx - np.interp(f.a, (roll, middle), (511.0, 518.0))) * style['px']       # how far behind the arch of the pommel
    cloth, gold = arch > 0, sx < np.interp(f.a, (roll, middle), (496.5, 500.5))
    f.dye(f.cover(f.a - line) * cloth, 'cloth')
    f.shade(np.where(f.a > line, np.where(cloth, 1.06, np.where(gold, .80, 1.0)), 1.0))        # the gold of the pommel faces the sun, which would wash it out to cream
    f.light(np.where((f.a > line) & ~cloth & ~gold, .55 * gp.bump(arch + .020, .016), 0.0))
    gild(f, np.where(f.a > line, .0026 - np.abs(arch), -1.0))
    gild(f, np.minimum(f.a - line + .0062 + .0100 * behind, line + .0012 - f.a))
    gild(f, .0058 - f.a)


def hung(f, style):
    """Stirrup leather; the gold clasp at its lower end holds the iron."""
    gp.strap(f, style, line=.0042, shadow=.018)
    c = f.cell
    half, left = np.interp(f.b, c['run'], c['half']), c['b'][1] - f.b
    gild(f, np.minimum(.030 - left, half + .002 - np.abs(f.a)), .86)
    f.stroke(np.maximum(np.abs(left - .016) - .0012, np.abs(f.a) - .55 * half), .0010, .40)


def edged(f, style):
    """Leather strap between two gold borders, with gold studs along its middle and a buckle at the share `buckle` of its length."""
    c = f.cell
    half = np.interp(f.b, c['run'], c['half']) if 'run' in c else np.full(f.a.shape, c['half'])
    inner, gold = half - np.abs(f.a), np.minimum(.0052, .24 * half)
    gp.strap(f, style, line=0)
    f.stroke(inner - gold - .0060, .0006, .74)
    long, at, step = c['b'][1], c.get('buckle'), c.get('studs')
    if step:
        first = 0.0 if at is None else at * long
        b = np.abs(f.b - first)
        n = np.maximum(np.round(b / step), 0 if at is None else 1)
        gild(f, .0040 - np.hypot(f.a, b - n * step), .90, .0009)
    if at is not None:
        x, y = np.abs(f.a) - .50 * half, np.abs(f.b - at * long) - .0125
        frame = np.hypot(np.maximum(x, 0), np.maximum(y, 0)) + np.minimum(np.maximum(x, y), 0)
        f.shade(1 - .35 * f.cover(-frame))
        gild(f, .0022 - np.abs(frame - .0020), .88)
        gild(f, np.minimum(.0016 - np.abs(f.a), .0135 - np.abs(f.b - at * long + .004)), .92, .0009)
    w = f.cover(gold - inner)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * (.84 + .16 * gp.bump(inner / gold - .55, .35))
    f.stroke(inner - gold, .0011, .42)
    f.tone = np.where(inner < 0, np.minimum(f.tone, .52), f.tone)


def stone(f, inner):
    """Cut stone in the colour of the cloth."""
    inside = f.cover(inner)
    share, _, _, far = gp.reach(f, np.asarray(f.cell['outline'], float))
    angle = np.degrees(np.arctan2(f.a, f.b)) % 360.0
    tone = np.array([.92, 1.0, .80, .66, .84, .60, .96, 1.0])[(angle // 45.0).astype(int)]
    table = f.cover((.42 - share) * far)
    tone = tone * (1 - table) + table * np.clip(.90 + 7.0 * (f.b - f.a), .74, 1.0)
    f.tone = f.tone * (1 - inside) + inside * tone
    f.dye(inside, 'cloth')
    f.stroke(np.where(inner > 0, (share - .42) * far, 9.0), .0005, .72)
    spark = f.cover((.16 - np.hypot(f.a / np.maximum(far, 1e-6) + .16, f.b / np.maximum(far, 1e-6) - .20)) * far)
    f.dye(spark * .9, '#fff4ea')
    f.light(spark)


def gem(border, tone=1.0):
    """Cut stone in a gold frame; its narrow sides are darker gold. tone: darker where the piece looks up into the sun, which would wash it out."""
    def look(f, style):
        gp.plate(f, style, border=border, core=stone)
        ring = np.asarray(f.cell['outline'], float)
        share = gp.reach(f, ring)[0]
        f.tone = np.where(share > 1.0, .70, f.tone)
        w = f.cover(.0012 - f.to(np.vstack([ring, ring[:1]]) * border)[0])      # the line between gold and stone, closed all around
        f.dye(w, 'metal')
        f.tone = (f.tone * (1 - w) + .32 * w) * tone
    return look


def knob(f, style):
    """Plain golden button, too small for drawn rings: a soft light on its dome and an edge of darker gold."""
    full = max(q[1] for q in f.cell['outline'])
    x = np.hypot(f.a, f.b) / full
    f.tone = .52 + .28 * smoothstep(1.02, .60, x) + .16 * smoothstep(.60, .05, np.hypot(f.a / full + .22, f.b / full - .28))


LOOKS = {'dyed seat': dyed_seat, 'leathers': hung, 'edged': edged, 'knob': knob, 'gem': gem(.68), 'gem big': gem(.56), 'gem top': gem(.68, .84)}
STRAPS = ('girth top', 'girth', 'strap', 'chest', 'crown', 'throat', 'cheek', 'nose')
STYLES = {                                   # diamond: size of the quilting; dyes and tones by the name of the look
    'mount_griffin': dict(diamond=.060, tones={n: .86 for n in STRAPS} | {'cheek': 1.06}, **{'pommel dye': 'metal'}),
    'mount_dragon': dict(diamond=.060, tones={n: .86 for n in STRAPS}, **{'pommel dye': 'metal'}),
    'mount_wyvern': dict(diamond=.060, tones={n: .86 for n in STRAPS}, **{'pommel dye': 'metal'}),
}
