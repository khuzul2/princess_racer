#!/usr/bin/env python3
"""
Accessories of the Starbloom set (platinum, set Aurora): crown with halo rings, veil cap, round glasses, earrings, necklace,
cuff bracelet and ring, all in white gold with cut star crystals.

bake_socket_transforms.py takes them in with `specs += starbloom_jewels.specs()`. Its rules hold here too: +X is her right, +Y the
front, +Z up, every piece hangs on the bone `SocketAttachRoot` and may have up to 8 spring bones. Colours are places in the band
of light as on the clothes (see starbloom_kit.py). For jewellery the first colour is the metal, for the veil cap the cloth.
"""
import math
from contextlib import contextmanager

from mathutils import Vector

import starbloom_kit as sk
import starbloom_shapes as shapes
from starbloom_kit import TRIM, face, lerp, light, new_vert, smoothstep

METAL = (0.0, 0.0)                # white gold of the jewellery: the first colour of its palette
THIN = 1.0                        # UV.y of fine parts: the outline shader draws a hair line around them
PALETTE = ["#F1EBDD", "#58D6CC", "#F1EBDD"]


SLOPE = 0.05                      # UV per metre on parts without a pattern: with none at all the engine shades some spots black


def rad(x: float) -> float:
    return math.radians(x)


class Bench:
    """Lets the functions of starbloom_kit build into a SocketMeshBuilder, and remembers which part hangs on which spring bones."""

    def __init__(self, b):
        self.b, self.bm, self.uv0, self.uv1 = b, b.bm, b.uv0_layer, b.uv2_layer
        self.wtag = b.bm.verts.layers.int.new("bind")
        self.slayer = b.bm.verts.layers.int.new("part")
        self.binds = [(None, 0.0)]

    @staticmethod
    def mat_idx(name: str) -> int:
        return ("mat_cloth", "mat_metal", "mat_sheer", "mat_plume").index(name)

    def on(self, chain: str, t: float = 1.0) -> int:
        """Tag for parts that hang on a chain of spring bones, t = 0 at its root, 1 at its end."""
        self.binds.append((chain, t))
        return len(self.binds) - 1

    @contextmanager
    def outlined(self, amount: float):
        """Thickness of the outline of everything that is built inside: 0 full, 1 hair line."""
        before = set(self.bm.faces)
        yield
        for f in self.bm.faces:
            if f not in before:
                for loop in f.loops:
                    loop[self.uv0].uv = (0.5, 0.9 + 0.1 * amount)

    def finish(self):
        """Goes over to the texture directions of the accessories, where UV.y is the flutter itself."""
        for f in self.bm.faces:
            for loop in f.loops:
                u, y = loop[self.uv0].uv
                loop[self.uv0].uv = (u, 1.0 - y if y > 0.0 else 2.0 + y)
                place, trim = loop[self.uv1].uv
                loop[self.uv1].uv = (place, 1.0 - trim)
        for v in self.bm.verts:
            if v not in self.b.vert_bind:
                self.b.vert_bind[v] = self.binds[v[self.wtag]]


def curve(points, n: int, closed: bool = False):
    """A smooth line through the points, in n even steps."""
    pts = [Vector(p) for p in points]
    m = len(pts)
    fine = []
    for k in range(m if closed else m - 1):
        p1, p2 = pts[k], pts[(k + 1) % m]
        p0 = pts[(k - 1) % m] if closed or k > 0 else p1 * 2.0 - p2
        p3 = pts[(k + 2) % m] if closed or k + 2 < m else p2 * 2.0 - p1
        for i in range(12):
            t = i / 12.0
            fine.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
                               + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t ** 3))
    fine.append(pts[0] if closed else pts[-1])
    along = [0.0]
    for a, b in zip(fine[:-1], fine[1:]):
        along.append(along[-1] + (b - a).length)
    out, at = [], 0
    for i in range(n if closed else n + 1):
        want = along[-1] * i / n
        while at < len(fine) - 2 and along[at + 1] < want:
            at += 1
        out.append(fine[at].lerp(fine[at + 1], (want - along[at]) / max(along[at + 1] - along[at], 1e-9)))
    return out


def sweep(gb, centres, frames, profile, zone=METAL, tag: int = 0, outline: float = THIN, mat: str = "mat_metal", closed: bool = False,
          hard: bool = False, ends=(True, True)):
    """
    A bar along `centres`. `frames` = two directions across it at every centre, `profile(i)` = corners of its section in these
    directions. `zone` = colour, or a function of (step, corner). `hard` keeps its edges sharp. `ends` = which ends are closed.
    """
    n = len(centres)
    pts = [[c + x * px + y * py for px, py in profile(i)] for i, (c, (x, y)) in enumerate(zip(centres, frames))]
    m = len(pts[0])
    colour = zone if callable(zone) else (lambda i, k: zone)

    def uv(i, k):
        return 0.5 + 0.001 * i, outline - 0.0005 * k
    sides = [[k, k + 1] for k in range(m)] if hard else [list(range(m + 1))]
    for cols in sides:
        made = []
        for i in range(n):
            row = [new_vert(gb, pts[i][k % m], tag, 0) for k in cols[:-1]]
            row.append(new_vert(gb, pts[i][cols[-1] % m], tag, 0) if hard else row[0])
            made.append(row)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            for c in range(len(cols) - 1):
                quad = [made[i][c], made[j][c], made[j][c + 1], made[i][c + 1]]
                mid = (quad[0].co + quad[1].co + quad[2].co + quad[3].co) * 0.25
                nrm = (quad[2].co - quad[0].co).cross(quad[3].co - quad[1].co)
                a, b = cols[c], cols[c + 1]
                face(gb, quad, [uv(i, a), uv(i + 1, a), uv(i + 1, b), uv(i, b)], [colour(i, a % m), colour(j, a % m), colour(j, b % m), colour(i, b % m)], mat,
                     flip=nrm.dot(mid - (centres[i] + centres[j]) * 0.5) < 0.0)
    if not closed:
        for i, k, use in ((0, 1, ends[0]), (n - 1, n - 2, ends[1])):
            if use:
                out = centres[i] - centres[k]
                for c in range(1, m - 1):
                    facet(gb, [pts[i][0], pts[i][c], pts[i][c + 1]], colour(i, c), out, tag, outline, mat)


def facet(gb, pts, zone, out, tag: int = 0, outline: float = 0.95, mat: str = "mat_metal"):
    """A flat face that looks in the direction `out`."""
    nrm = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    x = (pts[1] - pts[0]).normalized()
    y = nrm.normalized().cross(x)
    uvs = [(0.5 + SLOPE * (p - pts[0]).dot(x), outline - SLOPE * abs((p - pts[0]).dot(y))) for p in pts]
    face(gb, [new_vert(gb, p, tag, 0) for p in pts], uvs, [zone] * len(pts), mat, flip=nrm.dot(out) < 0.0, flat=True)


def wire(gb, path, radius, zone=METAL, sides: int = 4, closed: bool = False, tag: int = 0, outline: float = THIN, facing=None, wide: float = 1.0,
         ends=(True, True), mat: str = "mat_metal"):
    """A wire along the path. `radius` = a number or a function of 0..1. `facing(i)` = direction of its first corner."""
    n = len(path)
    thick = radius if callable(radius) else (lambda t: radius)
    frames, last = [], None
    for i in range(n):
        ahead = path[(i + 1) % n] if closed else path[min(n - 1, i + 1)]
        behind = path[(i - 1) % n] if closed else path[max(0, i - 1)]
        along = (ahead - behind).normalized()
        want = facing(i) if facing is not None else (last if last is not None else along.orthogonal())
        x = (want - along * want.dot(along)).normalized()
        last = x
        frames.append((x, along.cross(x)))

    def profile(i):
        r = thick(i / max(1, n - 1))
        return [(r * math.cos(2.0 * math.pi * k / sides), r * wide * math.sin(2.0 * math.pi * k / sides)) for k in range(sides)]
    sweep(gb, path, frames, profile, zone, tag, outline, mat, closed, False, ends)


def axes(forward, up=Vector((0.0, 0.0, 1.0))):
    """Right, up and forward of a part that looks to `forward`."""
    f = forward.normalized()
    r = f.cross(up).normalized()
    return r, r.cross(f).normalized(), f


def crystal_light(nrm, right, up, fwd, hue: float, pale: float):
    """Colour of a facet: bright towards the upper left, deep towards the lower right, with another hue on every side."""
    lit = nrm.normalized().dot((fwd * 0.55 + up * 0.55 - right * 0.62).normalized())
    turn = nrm.normalized().dot(right)
    return light(max(1.0, hue + 0.26 * turn - 0.10 * lit), pale + 0.34 * lit)


def prism(gb, centre, up, forward, above: float, below: float, radius: float, tag: int = 0, sides: int = 6, hue: float = 1.28,
          pale: float = 0.46, outline: float = 0.96, deep: float = 1.0):
    """A long cut crystal with a point above and below. `deep` = its depth compared with its width."""
    right, upward, fwd = axes(forward, up)
    ring = []
    for k in range(sides):
        a = 2.0 * math.pi * k / sides + (0.5 * math.pi if sides % 4 == 2 else 0.25 * math.pi * (sides == 8))
        ring.append(centre + right * (radius * math.cos(a)) + fwd * (radius * deep * math.sin(a)))
    for end in (centre + upward * above, centre - upward * below):
        for k in range(sides):
            a, b = ring[k], ring[(k + 1) % sides]
            out = (a + b) * 0.5 - centre + (end - centre) * 0.15
            nrm = (a - end).cross(b - end)
            nrm = nrm if nrm.dot(out) > 0.0 else -nrm
            facet(gb, [end, a, b], crystal_light(nrm, right, upward, fwd, hue, pale), out, tag, outline)


def cut_star(gb, centre, forward, size: float, up=Vector((0.0, 0.0, 1.0)), wide: float = 0.76, waist: float = 0.30, tag: int = 0, hue: float = 1.28,
             pale: float = 0.42, both: bool = False, setting: bool = True, short: float = 0.50, thick: float = 0.30, frame=METAL,
             outline: float = 0.97, grow: float = 1.22):
    """
    The star of the set: a cut crystal with four rays, in a white-gold star that also has four short rays between them.
    `size` = length of the upper ray of the crystal, `both` = the same on its back.
    """
    right, upward, fwd = axes(forward, up)
    reach = (1.0, waist, wide, waist, 1.16, waist, wide, waist)

    def ring(pts, scale, lift):
        return [centre + (upward * math.cos(2.0 * math.pi * k / len(pts)) + right * math.sin(2.0 * math.pi * k / len(pts))) * (size * scale * r)
                + fwd * lift for k, r in enumerate(pts)]
    for side in ((1.0, -1.0) if both else (1.0,)):
        rim = ring(reach, 1.0, 0.11 * size * side if setting else 0.0)
        top = centre + fwd * (thick * size * side)
        for k in range(8):
            a, b = rim[k], rim[(k + 1) % 8]
            nrm = (a - top).cross(b - top)
            nrm = nrm if nrm.dot(fwd) * side > 0.0 else -nrm
            facet(gb, [top, a, b], crystal_light(nrm, right, upward, fwd * side, hue, pale), fwd * side, tag, outline)
        if setting:
            w = waist * 1.06
            rays = (1.0, w, short, w, wide, w, short, w, 1.16, w, short, w, wide, w, short, w)
            rim = ring(rays, grow, 0.0)
            top = centre + fwd * (0.20 * size * side)
            for k in range(16):
                facet(gb, [top, rim[k], rim[(k + 1) % 16]], frame, fwd * side, tag, outline)


def bead(gb, centre, radius: float, zone=METAL, tag: int = 0, up=Vector((0.0, 0.0, 1.0)), sides: int = 6, long: float = 1.0, outline: float = THIN):
    """A small round bead."""
    right, upward, fwd = axes(up.orthogonal(), up)
    rows = []
    for h in (-0.62, 0.62):
        r = radius * math.sqrt(1.0 - h * h)
        rows.append([new_vert(gb, centre + upward * (radius * long * h) + (right * math.cos(2.0 * math.pi * k / sides)
                                                                          + fwd * math.sin(2.0 * math.pi * k / sides)) * r, tag, 0) for k in range(sides)])
    ends = [new_vert(gb, centre + upward * (radius * long * h), tag, 0) for h in (-1.0, 1.0)]
    for k in range(sides):
        j = (k + 1) % sides
        a, c = 0.5 + 0.001 * k, 0.501 + 0.001 * k
        for poly, uv in (([rows[0][k], rows[0][j], rows[1][j], rows[1][k]], [(a, outline - 0.002), (c, outline - 0.002), (c, outline - 0.001), (a, outline - 0.001)]),
                         ([ends[0], rows[0][k], rows[0][j]], [(a, outline - 0.003), (a, outline - 0.002), (c, outline - 0.002)]),
                         ([ends[1], rows[1][k], rows[1][j]], [(a, outline), (a, outline - 0.001), (c, outline - 0.001)])):
            mid = sum((v.co for v in poly), Vector()) / len(poly)
            nrm = (poly[1].co - poly[0].co).cross(poly[2].co - poly[0].co)
            face(gb, poly, uv, [zone] * len(poly), "mat_metal", flip=nrm.dot(mid - centre) < 0.0)


# --- The crown -------------------------------------------------------------------------------------------------------------------

ARC = 0.0985                      # radius of the band that lies on the hair


def crown_wall(s: float, h: float, off: float = 0.0):
    """Point on the upright wall of the crown: s metres along the band from the middle to her right, h above it, off in front of it."""
    a = s / ARC
    out = Vector((math.sin(a), math.cos(a), 0.0))
    foot = Vector((ARC * math.sin(a), ARC * math.cos(a) - 0.004, 0.140 + 0.024 * math.cos(a)))
    return foot + (Vector((0.0, 0.0, 1.0)) - out * 0.10).normalized() * h + out * off


def halo(gb, b):
    """Two rings of light behind her head: a bright one with a coloured glow, and a thin white-gold one with three star crystals."""
    tilt = rad(11.0)
    centre = Vector((0.0, -0.215, -0.060))
    across, upward = Vector((1.0, 0.0, 0.0)), Vector((0.0, math.sin(tilt), math.cos(tilt)))
    front = across.cross(upward) * -1.0
    # Plain bones in the middle of the rings, so that an animation can turn them. Spring bones would swing them through her face.
    b.register_chain("HaloRing", [centre, centre + front * 0.05], 1)
    b.register_chain("HaloOrbit", [centre, centre - front * 0.05], 1)
    tag = gb.on("HaloRing")
    n, size = 44, 0.250

    def hue(k: int) -> float:
        # mint on her right, violet on her left
        return lerp(1.80, 1.02, smoothstep(-0.75, 0.75, math.cos(2.0 * math.pi * k / n)))

    def spoke(k: int):
        a = 2.0 * math.pi * k / n
        return across * math.cos(a) + upward * math.sin(a)
    path = [centre + spoke(k) * size for k in range(n)]
    sweep(gb, path, [(spoke(k), front) for k in range(n)], lambda i: [(0.0042, 0.0), (0.0, 0.0024), (-0.0042, 0.0), (0.0, -0.0024)],
          lambda i, k: light(hue(i), 0.80), tag, 0.99, closed=True)
    for inner, outer, pale in ((-0.0105, 0.0115, 0.30), (-0.0190, 0.0215, 0.06)):
        rows = [[centre + spoke(k) * (size + r) for k in range(n)] for r in (inner, outer)]
        sk.grid(gb, rows, lambda r, c, cell: (0.5 + 0.001 * c, THIN - 0.001 * r), lambda r, c, cell, pale=pale: light(hue(c % n), pale), tag, mat="mat_sheer", closed=True,
                outward=lambda p: front)

    # The thin ring leans the other way
    tag = gb.on("HaloOrbit")
    turn = rad(-9.0)
    side = (across * math.cos(turn) + front * math.sin(turn)).normalized()
    lean = rad(7.0)
    rise = (upward * math.cos(lean) + front * math.sin(lean)).normalized()
    n2, size2 = 40, 0.271
    path = [centre + (side * math.cos(2.0 * math.pi * k / n2) + rise * math.sin(2.0 * math.pi * k / n2)) * size2 for k in range(n2)]
    wire(gb, path, 0.0013, sides=3, closed=True, tag=tag, facing=lambda i: path[i] - centre)
    for deg, star, colour in ((38.0, 0.0175, 1.10), (163.0, 0.0145, 1.60), (246.0, 0.0125, 1.72), (318.0, 0.0105, 1.25)):
        at = centre + (side * math.cos(rad(deg)) + rise * math.sin(rad(deg))) * size2
        cut_star(gb, at, front, star, wide=0.66, waist=0.24, tag=tag, hue=colour, both=True, setting=False, thick=0.26)


def build_crown(b):
    """A crescent moon with a tall crystal, filigree arches with small crystals on both sides, and the halo."""
    gb = Bench(b)
    up = (Vector((0.0, 0.0, 1.0)) - Vector((0.0, 0.10, 0.0))).normalized()
    fwd = Vector((0.0, 1.0, 0.10)).normalized()
    foot = crown_wall(0.0, 0.0)

    def flat(x: float, h: float, off: float = 0.0):
        return foot + Vector((x, 0.0, 0.0)) + up * h + fwd * off

    # The band
    n = 22
    angles = [rad(lerp(-94.0, 94.0, i / n)) for i in range(n + 1)]
    path = [crown_wall(a * ARC, 0.0) for a in angles]
    frames = [(Vector((math.sin(a), math.cos(a), 0.0)), Vector((0.0, 0.0, 1.0))) for a in angles]
    sweep(gb, path, frames, lambda i: [(-0.0016, -0.0036), (0.0022, -0.0024), (0.0030, 0.0), (0.0022, 0.0024), (-0.0016, 0.0036)], hard=False, outline=0.97)

    # The moon: two circles that meet in two points
    big, small, shift, low = 0.0230, 0.0175, 0.0062, 0.0270
    steps = 18
    centres, sections, across = [], [], []
    for i in range(steps + 1):
        t = 2.0 * i / steps - 1.0
        outer = rad(156.4 * t)
        inner = rad(148.2 * t)
        p = flat(big * math.sin(outer), low - big * math.cos(outer))
        q = flat(small * math.sin(inner), low + shift - small * math.cos(inner))
        half = max(0.0003, 0.5 * (p - q).length)
        centres.append((p + q) * 0.5)
        across.append(((p - q).normalized() if (p - q).length > 1e-5 else across[-1][0], fwd))
        sections.append([(half, 0.0), (0.0, 0.0011 + 0.50 * half), (-half, 0.0), (0.0, -0.0009 - 0.24 * half)])
    sweep(gb, centres, across, lambda i: sections[i], outline=0.96, hard=True)

    # The crystals in the middle
    prism(gb, flat(0.0, 0.0335, 0.001), up, fwd, 0.0185, 0.0170, 0.0068, hue=1.30)
    prism(gb, flat(0.0, 0.0665, 0.001), up, fwd, 0.0160, 0.0146, 0.0054, hue=1.22)
    prism(gb, flat(0.0, 0.0010, 0.0052), up, fwd, 0.0092, 0.0098, 0.0054, hue=1.42)

    # Filigree: on each side three arches, the first two with a scroll in them
    arches = (
        (((21.0, 9.0), (24.5, 24.0), (34.0, 32.0), (44.5, 27.0), (48.0, 14.0), (45.5, 1.0)), 10, 0.00150, 4),
        (((27.0, 1.0), (27.0, 12.0), (32.0, 21.0), (39.5, 20.0), (40.5, 12.5), (35.5, 9.5), (33.0, 13.5)), 10, 0.00110, 3),
        (((47.5, 8.0), (51.0, 18.0), (58.5, 22.0), (66.5, 17.0), (68.0, 7.0), (65.5, 0.5)), 9, 0.00135, 4),
        (((52.5, 1.0), (53.5, 9.0), (58.5, 13.5), (62.5, 9.5), (60.0, 5.5), (57.5, 7.5)), 8, 0.00105, 3),
        (((67.5, 4.0), (71.5, 11.0), (78.5, 12.5), (84.0, 7.0), (84.0, 0.5)), 7, 0.00125, 4),
    )
    for side in (-1.0, 1.0):
        for points, steps, thick, corners in arches:
            line = curve([Vector((s * 0.001, h * 0.001, 0.0)) for s, h in points], steps)
            wire(gb, [crown_wall(side * p.x, p.y) for p in line], thick, sides=corners, facing=lambda i, line=line, side=side: crown_wall(side * line[i].x, line[i].y, 0.01) - crown_wall(side * line[i].x, line[i].y),
                 ends=(False, corners == 3))
        for s, h, size in ((47.5, 31.0, 1.0), (68.0, 19.5, 0.82), (85.0, 11.0, 0.64)):
            at = crown_wall(side * s * 0.001, h * 0.001)
            out = crown_wall(side * s * 0.001, h * 0.001, 0.01) - at
            prism(gb, at, up, out, 0.0100 * size, 0.0085 * size, 0.0040 * size, sides=4, hue=1.20 + 0.16 * side, pale=0.52)
            wire(gb, [crown_wall(side * s * 0.001, 0.0), crown_wall(side * s * 0.001, h * 0.001 - 0.0070 * size)], 0.0010, sides=3, ends=(False, False))
    halo(gb, b)
    gb.finish()


# --- The veil cap ---------------------------------------------------------------------------------------------------------------

CAP_CENTRE = Vector((0.0, -0.006, 0.076))
CAP_SIZE = (0.1240, 0.1460, 0.1070)   # lies on the hair
CAP_BACK = 60.0                       # degrees from the top of the head to the edge where the veil hangs
# How far long hair reaches from the middle of the head at a height above HairRoot (straight and wavy hair, measured)
HAIR = ((0.14, 0.126), (0.10, 0.141), (0.07, 0.156), (0.04, 0.170), (0.01, 0.180), (-0.02, 0.184), (-0.05, 0.189), (-0.08, 0.194), (-0.11, 0.199),
        (-0.14, 0.204), (-0.17, 0.209), (-0.20, 0.214), (-0.26, 0.219))


def hair_reach(z: float) -> float:
    for (z0, r0), (z1, r1) in zip(HAIR[:-1], HAIR[1:]):
        if z >= z1:
            return lerp(r0, r1, max(0.0, min(1.0, (z0 - z) / (z0 - z1))))
    return HAIR[-1][1]


def cap_point(right: float, back: float, off: float = 0.0):
    """Point on the cap: degrees towards her right, degrees from the top to the back, and metres above it."""
    a, c = rad(right), rad(back)
    return CAP_CENTRE + Vector(((CAP_SIZE[0] + off) * math.sin(a), -(CAP_SIZE[1] + off) * math.cos(a) * math.sin(c),
                                (CAP_SIZE[2] + off) * math.cos(a) * math.cos(c)))


def veil_point(right: float, d: float, low: float, off: float = 0.0):
    """Point of the veil: `right` as on the cap, d = 0..1 from the edge of the cap down to the height `low`. It stays outside the hair."""
    top = cap_point(right, CAP_BACK, 0.0030)
    a = math.atan2(top.x, -top.y) * lerp(1.0, 1.10, smoothstep(0.0, 0.8, d))
    z = lerp(top.z, low, d)
    r = lerp(math.hypot(top.x, top.y), hair_reach(z) + 0.0110 + 0.016 * d * d, smoothstep(0.0, 0.16, d)) + off
    return Vector((r * math.sin(a), -r * math.cos(a), z))


def build_hat(b):
    """A night-blue half cap with a lace band, a short aurora veil and a star flower with feathers on her left."""
    gb = Bench(b)
    rim = TRIM
    outward = lambda p: p - CAP_CENTRE
    # The cap
    n_a, backs = 14, (-16.0, 2.0, 22.0, 42.0, CAP_BACK)
    rights = [lerp(-76.0, 76.0, i / n_a) for i in range(n_a + 1)]
    sk.grid(gb, [[cap_point(a, t) for a in rights] for t in backs], lambda r, c, cell: shapes.small_uv(shapes.DUST_V, c / n_a, r / 4.0),
            lambda r, c, cell: light(0.05 + 0.04 * r), 0, outward=outward)
    # White-gold piping in front, a wider band behind, and a scalloped lace that stands on it
    for at, width, high in ((-16.0, 0.0044, 0.0020), (CAP_BACK, 0.0074, 0.0028)):
        path = [cap_point(a, at, 0.0010) for a in rights]
        frames = []
        for i, p in enumerate(path):
            along = (path[min(n_a, i + 1)] - path[max(0, i - 1)]).normalized()
            out = outward(p).normalized()
            frames.append((out, along.cross(out).normalized()))
        sweep(gb, path, frames, lambda i, width=width, high=high: [(-0.0012, -0.5 * width), (high, -0.22 * width), (high, 0.22 * width), (-0.0012, 0.5 * width)], rim,
              outline=-0.5)
    arcs, steps = 13, 4
    m = arcs * steps
    for lo, hi, colour in ((0.0, 1.0, light(1.45, 0.90)),):
        lace = [[cap_point(lerp(-71.0, 71.0, i / m), CAP_BACK - 2.0 - h * (2.5 + 7.5 * math.sqrt(math.sin(math.pi * ((i / steps) % 1.0)))), 0.0016 + 0.0026 * h)
                 for i in range(m + 1)] for h in (lo, hi)]
        sk.grid(gb, lace, lambda r, c, cell: shapes.small_uv(shapes.LACE_V, (c / steps) % 1.0 if c % steps else float(c // steps % 2), 0.12 + 0.76 * r),
                lambda r, c, cell, colour=colour: colour, 0, outward=outward)

    # The veil: a wide dark one, and pale ones that fall over its two ends
    chains = (("VeilDyn_L", -58.0), ("VeilDyn_M", 0.0), ("VeilDyn_R", 58.0))
    for name, at in chains:
        b.register_chain(name, [veil_point(at, d, -0.150) for d in (0.0, 0.3, 0.65, 1.0)], 2)

    def hang(v, right: float, d: float):
        """Shares a point of the veil between the two nearest chains."""
        x = max(-1.0, min(1.0, right / 58.0))
        k = 0 if x < 0.0 else 1
        t = smoothstep(0.0, 1.0, x + 1.0 - k)
        b.vert_bind[v] = [(chains[k][0], d, 1.0 - t), (chains[k + 1][0], d, t)]

    def cloth(lo, hi, cols, rows, low, folds, depth, out, colour, wave=0.012, hem=0.035):
        """`folds` = their number, `depth` = how far they stand out at the hem. The cloth comes to rest lowest on the fold that stands out."""
        downs = list(rows) + [1.0 - hem, 1.0]
        grid_rows = []
        for d in downs:
            row = []
            for c in range(cols + 1):
                x = c / cols
                wide = 0.5 - 0.5 * math.cos(2.0 * math.pi * folds * x)
                row.append(veil_point(lerp(lo, hi, x), d, low(x) - wave * wide, out * smoothstep(0.0, 0.2, d) + depth * smoothstep(0.02, 1.0, d) * wide))
            grid_rows.append(row)
        last = len(downs) - 1
        made = sk.grid(gb, grid_rows, lambda r, c, cell: (shapes.strip_u(shapes.PETAL_STAR, abs(2.0 * ((c / cols * 2.5) % 1.0) - 1.0)), -0.56 + 0.55 * downs[r]),
                       lambda r, c, cell: light(1.45, 0.88) if cell[0] == last - 1 else colour(c / cols, downs[r]), 0, mat="mat_sheer",
                       outward=lambda p: Vector((p.x, p.y, 0.0)))
        for d, row in zip(downs, made):
            for c, v in enumerate(row):
                hang(v, lerp(lo, hi, c / cols), d)

    def dusk(x, d):
        glow = smoothstep(0.16, 0.62, d)
        return light(0.06 + 0.74 * glow + (1.02 - 0.30 * x) * smoothstep(0.62, 1.0, d + 0.08 * math.sin(11.0 * x)), 0.10 * smoothstep(0.3, 1.0, d))

    def dawn(x, d):
        return light(1.55 - 0.45 * math.sin(math.pi * d) + 0.45 * smoothstep(0.75, 1.0, d), 0.60 - 0.34 * smoothstep(0.25, 1.0, d))
    down = (0.0, 0.10, 0.24, 0.42, 0.62, 0.82)
    cloth(-75.0, 75.0, 32, down, lambda x: -0.182 + 0.070 * abs(2.0 * x - 1.0) ** 2, 4.0, 0.0200, 0.0, dusk)
    few = (0.0, 0.14, 0.38, 0.68)
    cloth(-75.5, -38.0, 9, few, lambda x: -0.085 - 0.120 * smoothstep(0.1, 1.0, x), 1.5, 0.0160, 0.011, dawn, hem=0.05)
    cloth(-75.8, -56.0, 6, few, lambda x: -0.020 - 0.060 * x, 1.0, 0.0140, 0.024, dawn, hem=0.06)
    cloth(50.0, 75.5, 8, few, lambda x: -0.150 + 0.065 * x, 1.5, 0.0150, 0.011, dawn, hem=0.05)

    # The flower
    at = cap_point(-64.0, 36.0, 0.020)
    right, up, fwd = axes(Vector((-0.86, -0.22, 0.42)))

    def leaf(length, half, angle, lift, crease, zone, mat, base=0.006, back=0.0, flutter=-0.5, notch=0):
        """A pointed leaf with a fold in its middle, in the plane of the flower."""
        d = up * math.cos(angle) + right * math.sin(angle)
        w = d.cross(fwd)
        spine = [at + d * (base + length * s) + fwd * (back + lift * math.sin(0.5 * math.pi * s) * length) for s in (0.0, 0.42, 1.0)]
        mid = spine[1] + fwd * crease
        for side in (-1.0, 1.0):
            wing = spine[1] + w * (half * side)
            edge = [spine[0], wing] + ([wing.lerp(spine[2], 0.34) + w * (0.10 * half * side), wing.lerp(spine[2], 0.40) - w * (0.30 * half * side)] if notch else []) + [spine[2]]
            for a, c in zip(edge[:-1], edge[1:]):
                facet(gb, [mid, a, c], zone(side), fwd, 0, flutter, mat)
                facet(gb, [p - fwd * 0.0008 for p in (mid, a, c)], zone(side), -fwd, 0, flutter, mat)
    for angle, length in ((-34.0, 0.092), (14.0, 0.078), (208.0, 0.074)):
        leaf(length, 0.0150, rad(angle), -0.16, 0.0040, lambda s: light(1.55, 0.90 if s > 0 else 0.72), "mat_cloth", back=-0.005, notch=1)
    for k in range(8):
        front = k % 2 == 0
        leaf(0.0440 if front else 0.0385, 0.0120 if front else 0.0112, math.pi * k / 4.0, 0.14 if front else 0.05, -0.0026, lambda s: rim, "mat_metal", back=0.0015 if front else 0.0)
    with gb.outlined(0.4):
        cut_star(gb, at + fwd * 0.0070, fwd, 0.0150, wide=0.80, waist=0.36, hue=1.30, pale=0.36, frame=rim, short=0.62)
    gb.finish()


# --- Glasses, earrings, necklace ------------------------------------------------------------------------------------------------

def build_eyewear(b):
    """Large round glasses with thin rims, pale shimmering lenses and a small star on her left."""
    gb = Bench(b)
    size, apart, low = 0.0268, 0.0384, -0.0035
    for side in (-1.0, 1.0):
        turn = rad(2.0) * side
        right = Vector((math.cos(turn), -math.sin(turn) * side * side, 0.0))
        centre = Vector((side * apart, 0.0100, low))
        up = Vector((0.0, -0.06, 1.0)).normalized()
        fwd = right.cross(up) * -1.0

        def rim(a, r, off=0.0):
            return centre + right * (r * math.cos(a)) + up * (r * 1.02 * math.sin(a)) + fwd * off
        n = 26
        path = [rim(2.0 * math.pi * k / n, size) for k in range(n)]
        wire(gb, path, 0.0015, sides=4, closed=True, facing=lambda i: fwd, outline=0.98)
        # The lens: pink above, blue, mint below
        m = 16
        hub = new_vert(gb, rim(0.0, 0.0, 0.0022), 0, 0)
        edge = [new_vert(gb, rim(2.0 * math.pi * k / m, size - 0.0008), 0, 0) for k in range(m)]

        def glass(p):
            q = (p - centre)
            return light(1.45 + 0.50 * max(-1.0, min(1.0, (q.dot(up) - 0.5 * q.dot(right)) / size)), 0.34)
        for k in range(m):
            tri = [hub, edge[k], edge[(k + 1) % m]]
            nrm = (tri[1].co - tri[0].co).cross(tri[2].co - tri[0].co)
            face(gb, tri, [(0.5 + SLOPE * (v.co - centre).dot(right), THIN + SLOPE * ((v.co - centre).dot(up) - size)) for v in tri], [glass(v.co) for v in tri], "mat_sheer",
                 flip=nrm.dot(fwd) < 0.0)
        # Hinge and temple arm
        x = side * (apart + size)
        arm = [Vector((x, 0.0070, low + 0.007)), Vector((x + side * 0.0075, -0.008, low + 0.0085)), Vector((side * 0.0810, -0.046, 0.0055)),
               Vector((side * 0.0855, -0.090, 0.0060)), Vector((side * 0.0845, -0.108, -0.010)), Vector((side * 0.0820, -0.116, -0.026))]
        wire(gb, arm, lambda t: 0.0016 if t < 0.55 else 0.0019, sides=4, facing=lambda i: Vector((0.0, 0.0, 1.0)), outline=0.98)
        bead(gb, Vector((x + side * 0.0012, 0.0090, low + 0.007)), 0.0024, sides=4)
        # Nose pad
        wire(gb, [rim(rad(180.0 + 22.0) if side > 0.0 else rad(-22.0), size), Vector((side * (apart - size - 0.0030), 0.0030, low - 0.0085)),
                  Vector((side * (apart - size - 0.0020), 0.0010, low - 0.0140))], 0.0009, sides=3)
    # A double bridge
    inner = apart - size
    for rise, thick in ((0.0105, 0.00125), (0.0052, 0.00105)):
        path = curve([Vector((-inner - 0.0005, 0.0100, low + rise - 0.0035)), Vector((-0.5 * inner, 0.0112, low + rise + 0.0004)), Vector((0.5 * inner, 0.0112, low + rise + 0.0004)),
                      Vector((inner + 0.0005, 0.0100, low + rise - 0.0035))], 6)
        wire(gb, path, thick, sides=4, facing=lambda i: Vector((0.0, 1.0, 0.0)), ends=(False, False))
    corner = Vector((-(apart + 0.72 * size), 0.0134, low + 0.74 * size))
    cut_star(gb, corner, Vector((-0.10, 1.0, 0.05)), 0.0074, wide=0.78, waist=0.24, setting=True, short=0.30, grow=1.32, hue=1.3, pale=0.5)
    gb.finish()


def build_earring(b):
    """A hook, a moonstone bead and a star crystal that swings below them."""
    gb = Bench(b)
    path = curve([Vector((0.0, -0.0065, -0.0005)), Vector((0.0, -0.0030, 0.0042)), Vector((0.0, 0.0018, 0.0030)), Vector((0.0, 0.0022, -0.0040)), Vector((0.0, 0.0012, -0.0085))], 8)
    wire(gb, path, 0.00085, sides=3)
    b.register_chain("DropDyn", [Vector((0.0, 0.0012, -0.0080)), Vector((0.0, 0.0014, -0.0240)), Vector((0.0, 0.0014, -0.0440))], 2)
    top, low = gb.on("DropDyn", 0.20), gb.on("DropDyn", 1.0)
    bead(gb, Vector((0.0, 0.0014, -0.0125)), 0.0036, light(1.45, 0.62), top, outline=0.97)
    wire(gb, [Vector((0.0, 0.0014 + 0.0039 * math.cos(2.0 * math.pi * k / 8), -0.0125 + 0.0039 * math.sin(2.0 * math.pi * k / 8))) for k in range(8)], 0.0006, sides=3, closed=True, tag=top)
    cut_star(gb, Vector((0.0, 0.0014, -0.0325)), Vector((0.0, 1.0, 0.0)), 0.0132, wide=0.78, waist=0.30, tag=low, both=True, hue=1.34, pale=0.40)
    gb.finish()


def neck_line(lm, n: int):
    """A necklace line on the skin: n points from the nape round over her right shoulder, in world space."""
    bvh = lm["body_bvh"]
    pts = []
    for k in range(n):
        a = 2.0 * math.pi * k / n
        front = 0.5 - 0.5 * math.cos(a)
        z = 1.3640 - 0.0490 * front ** 1.35
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        start = Vector((0.0, -0.012 + 0.010 * front, z))
        hit, nrm, _i, _d = bvh.ray_cast(start + d * 0.16, -d, 0.16)
        pts.append(hit if hit is not None else start + d * 0.055)
    for i in range(40):
        pts = [(pts[k - 1] + pts[k] * 2.0 + pts[(k + 1) % n]) * 0.25 for k in range(n)]
        for k, p in enumerate(pts):
            loc, nrm, _i, _d = bvh.find_nearest(p)
            gap = (p - loc).dot(nrm) if loc is not None else 1.0
            if gap < 0.0026 or (gap > 0.0036 and i < 30):
                pts[k] = p + nrm * (0.0031 - gap) * 0.7
    return pts


def build_neck(b, lm):
    """A fine chain of cut links with a star pendant in front and a crystal drop at the nape."""
    gb = Bench(b)
    origin = lm["pendant_origin"]
    ring = [p - origin for p in neck_line(lm, 40)]
    line = curve(ring, 44, True)
    for k in range(44):
        a, c = line[k], line[(k + 1) % 44]
        middle = (a + c) * 0.5
        prism(gb, middle, (c - a).normalized(), Vector((middle.x, middle.y + 0.01, 0.2)), 0.56 * (c - a).length, 0.56 * (c - a).length, 0.0019, sides=4, hue=0.0, pale=0.0, outline=THIN)
    for f in gb.bm.faces:
        for loop in f.loops:
            loop[gb.uv1].uv = METAL
    front = line[22]
    bvh = lm["body_bvh"]

    def clear(p, room):
        q = p + origin
        loc, nrm, _i, _d = bvh.find_nearest(q)
        return (loc + nrm * room if loc is not None and (q - loc).dot(nrm) < room else q) - origin
    star = clear(front + Vector((0.0, 0.004, -0.0165)), 0.0052)
    b.register_chain("PendantDyn", [front, star], 1)
    tag = gb.on("PendantDyn")
    _loc, nrm, _i, _d = bvh.find_nearest(star + origin)
    look = (nrm * 0.75 + Vector((0.0, 0.25, 0.0))).normalized()
    prism(gb, front.lerp(star, 0.22), Vector((0.0, 0.0, 1.0)), look, 0.0036, 0.0060, 0.0019, sides=4, hue=0.0, pale=0.0, outline=THIN)
    cut_star(gb, star, look, 0.0092, wide=0.78, waist=0.30, tag=tag, hue=1.30, pale=0.40)
    # At the nape
    nape = line[0]
    bead(gb, nape + Vector((0.0, -0.0012, 0.0)), 0.0036, up=Vector((1.0, 0.0, 0.0)), long=1.8)
    drop = clear(nape + Vector((0.0, -0.004, -0.024)), 0.0045)
    b.register_chain("DropDyn", [nape, drop], 1)
    tag = gb.on("DropDyn")
    for s in (0.24, 0.42, 0.60):
        prism(gb, nape.lerp(drop, s), nape - drop, Vector((0.0, -1.0, 0.0)), 0.0026, 0.0026, 0.0012, tag, sides=4, hue=1.5, pale=0.9, outline=THIN)
    prism(gb, drop, Vector((0.0, 0.0, 1.0)), Vector((0.0, -1.0, 0.0)), 0.0060, 0.0070, 0.0034, tag, sides=4, hue=1.35, pale=0.45)
    gb.finish()


# --- Cuff and ring: +Z runs along the limb to the fingertips, +Y is the back of the hand ----------------------------------------

def build_bracelet(b, rx: float, ry: float):
    """An open cuff of white-gold filigree with a large star crystal."""
    gb = Bench(b)
    high, reach = 0.0105, 142.0

    def around(deg: float, z: float, off: float = 0.0):
        a = rad(deg)
        wider = 1.0 + 0.05 * (z / high)                          # the arm gets thicker towards the elbow
        return Vector(((rx * (2.0 - wider) + 0.0016 + off) * math.sin(a), (ry * (2.0 - wider) + 0.0016 + off) * math.cos(a), z))

    def out(deg: float):
        return Vector((math.sin(rad(deg)), math.cos(rad(deg)), 0.0))
    n = 20
    for z in (-high, high):
        degs = [lerp(-reach, reach, i / n) for i in range(n + 1)]
        wire(gb, [around(d, z * (1.0 - 0.45 * smoothstep(0.86, 1.0, abs(d) / reach))) for d in degs], 0.0013, sides=4, facing=lambda i, degs=degs: out(degs[i]), outline=0.98)
    for side in (-1.0, 1.0):
        # Lattice towards the back of the cuff, scrolls next to the star
        for lo, hi in ((58.0, 84.0), (84.0, 110.0), (110.0, 136.0)):
            for up in (-1.0, 1.0):
                wire(gb, [around(side * lerp(lo, hi, t), up * high * (1.0 - 2.0 * t) * 0.96, 0.0003 * up) for t in (0.0, 0.5, 1.0)], 0.0009, sides=3,
                     facing=lambda i, m=side * 0.5 * (lo + hi): out(m), ends=(False, False))
        for up in (-1.0, 1.0):
            pts = [(57.0, 0.95), (44.0, 0.62), (33.0, 0.18), (38.0, -0.02 + 0.04), (46.0, 0.16), (43.0, 0.34)]
            line = curve([Vector((d, h, 0.0)) for d, h in pts], 8)
            wire(gb, [around(side * p.x, up * high * p.y) for p in line], 0.0009, sides=3, facing=lambda i, line=line: out(side * line[i].x), ends=(False, True))
        wire(gb, [around(side * reach, z * high * 0.55) for z in (-1.0, 0.0, 1.0)], 0.0013, sides=4, ends=(False, False))
    star = Vector((0.0, ry + 0.0030, 0.0))
    cut_star(gb, star, Vector((0.0, 1.0, 0.0)), 0.0148, wide=0.84, waist=0.34, hue=1.34, pale=0.38, short=0.34, grow=1.20, thick=0.34)
    gb.finish()


def build_ring(b, r_in: float):
    """A band with two small stones and a star crystal."""
    gb = Bench(b)
    n = 14
    size = r_in + 0.0009
    path = [Vector((size * math.sin(2.0 * math.pi * k / n), size * math.cos(2.0 * math.pi * k / n), 0.0)) for k in range(n)]
    sweep(gb, path, [(p.normalized(), Vector((0.0, 0.0, 1.0))) for p in path],
          lambda i: [(-0.0006, -0.0015 - 0.0004 * math.cos(2.0 * math.pi * i / n)), (0.0007, 0.0), (-0.0006, 0.0015 + 0.0004 * math.cos(2.0 * math.pi * i / n))], closed=True)
    for side in (-1.0, 1.0):
        for deg, stone in ((40.0, 0.0018), (62.0, 0.0014)):
            d = Vector((side * math.sin(rad(deg)), math.cos(rad(deg)), 0.0))
            prism(gb, d * (size + 0.0009), Vector((0.0, 0.0, 1.0)), d, stone, stone, stone, sides=4, hue=1.45, pale=0.6, outline=THIN)
    cut_star(gb, Vector((0.0, size + 0.0018, 0.0)), Vector((0.0, 1.0, 0.0)), 0.0074, wide=0.90, waist=0.36, hue=1.34, pale=0.38, short=0.60, grow=1.16, thick=0.34)
    gb.finish()


def specs() -> list:
    """Entries for the list of accessories in bake_socket_transforms.py."""
    jewels = "assets/characters/accessories/"
    common = {"ready": True, "default_palette": PALETTE}
    return [dict(common, **spec) for spec in (
        {"id": "hat_10a_starbloom_veil_cap", "display_name": "Starbloom Aurora Veil", "slot": "HAT", "sort_order": 130,
         "rel_dir": "assets/characters/garments/layer6_hats", "socket_id": "headpiece", "builder": build_hat, "max_tris": 1800,
         "hat_crown_compress": 0.55, "hat_brim_y": 0.116, "wind_flutter_strength": 0.55, "float_gravity_scale": 0.15,
         "default_palette": ["#2A2974", "#58D6CC", "#F1EBDD"]},
        {"id": "crown_05a_starbloom_crystal_halo", "display_name": "Starbloom Moon Crown & Halo", "slot": "CROWN", "sort_order": 90,
         "rel_dir": jewels + "crowns", "socket_id": "headpiece", "builder": build_crown, "max_tris": 2400,
         "default_palette": ["#F1EBDD", "#2FD0C4", "#F1EBDD"]},
        {"id": "eyewear_05b_starbloom_round_glasses", "display_name": "Starbloom Round Glasses", "slot": "EYEWEAR", "sort_order": 100,
         "rel_dir": jewels + "eyewear", "socket_id": "eyewear_eyes", "builder": build_eyewear, "max_tris": 900},
        {"id": "earring_06a_starbloom_crystal_drops", "display_name": "Starbloom Crystal Drops", "slot": "EARRINGS", "sort_order": 110,
         "rel_dir": jewels + "earrings", "socket_id": "earring_r", "bilateral": True, "builder": build_earring},
        {"id": "bracelet_05a_starbloom_crystal_cuff", "display_name": "Starbloom Crystal Cuff", "slot": "BRACELETS", "sort_order": 90,
         "rel_dir": jewels + "bracelets", "socket_id": "wrist_r", "bilateral": True, "builder": build_bracelet},
        {"id": "ring_05a_starbloom_crystal_ring", "display_name": "Starbloom Crystal Ring", "slot": "RINGS", "sort_order": 90,
         "rel_dir": jewels + "rings", "socket_id": "ring_r", "bilateral": True, "builder": build_ring},
        {"id": "neck_04a_starbloom_crystal_pendant", "display_name": "Starbloom Crystal Pendant", "slot": "NECKLACE", "sort_order": 70,
         "rel_dir": jewels + "necklaces", "socket_id": "neck_pendant", "builder": build_neck, "wind_flutter_strength": 0.0},
    )]
