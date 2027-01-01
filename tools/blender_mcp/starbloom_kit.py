#!/usr/bin/env python3
"""
Cloth, petals, ribbons and star crystals of the Starbloom set (platinum, set Aurora), for the Blender builders.

Everything is added to a `GarmentBuilder` of fit_garment_to_princess.py. Colours are places in the band of light (UV2, see
shaders/anime_aurora_band.gdshaderinc): x = 0 night blue, 1 mint, 1.5 blue, 2 pink; the second number is the trim (1) or, below
zero, how far the light bleaches the cloth. Texture places come from starbloom_shapes.py.
"""
import math

from mathutils import Vector

import starbloom_shapes as shapes

NIGHT = (0.0, 0.0)
TRIM = (0.0, 1.0)

PART_CLOTH = 1
PART_ORNAMENT = 5
PART_TRIM = 6


def light(place: float, pale: float = 0.0):
    """A colour in the band of light. `pale` = 0..1 towards white."""
    return max(0.0, min(2.0, place)), -max(0.0, min(1.0, pale))


def smoothstep(a: float, b: float, x: float) -> float:
    if a == b:
        return 0.0 if x < a else 1.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def gauss(x: float, width: float) -> float:
    return math.exp(-((x / width) ** 2))


def face(gb, verts, uvs, zones, mat: str = "mat_cloth", flip: bool = False, flat: bool = False):
    """One face with its own texture place and colour at every corner."""
    corners = []
    for corner in zip(verts, uvs, zones):
        if all(corner[0] is not other[0] for other in corners):
            corners.append(corner)
    if len(corners) < 3:
        return
    if flip:
        corners = [corners[0]] + corners[:0:-1]
    try:
        f = gb.bm.faces.new([c[0] for c in corners])
    except ValueError:
        return
    f.material_index = gb.mat_idx(mat)
    f.smooth = not flat
    for loop, (_v, uv, zone) in zip(f.loops, corners):
        loop[gb.uv0].uv = uv
        loop[gb.uv1].uv = zone


def new_vert(gb, p, tag: int, part: int):
    bv = gb.bm.verts.new(p)
    bv[gb.wtag] = tag
    bv[gb.slayer] = part
    return bv


def grid(gb, rows, uv, zone, tag: int, part: int = PART_CLOTH, mat: str = "mat_cloth", closed: bool = False, outward=None,
         inside: bool = False, skip=None, flat: bool = False, bulge: float = 0.0):
    """
    A cloth from rows of points (or of vertices that already exist). `uv(r, c)` and `zone(r, c)` give the texture place and the
    colour of a point. Either may take a third value, the face (row, column), where a colour must end at an edge.
    `outward(p)` = direction in which the cloth faces. `inside` turns it over. `skip(r, c)` leaves out a face. With `bulge` every
    face is cut in two along the diagonal that lies farther out (1) or in (-1), so that a cloth and its lining never cross.
    """
    made = [[p if not isinstance(p, Vector) else new_vert(gb, p, tag, part) for p in row] for row in rows]
    n_r, n_c = len(made), len(made[0])
    last = n_c if closed else n_c - 1

    def ring(r, c):
        return (r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1)

    flip = inside
    if outward is not None:
        facing = 0.0
        for r in range(n_r - 1):
            for c in range(last):
                a, b, d, e = (made[i][j % n_c].co for i, j in ring(r, c))
                facing += (d - a).cross(e - b).dot(outward((a + b + d + e) * 0.25))
        flip = (facing < 0.0) != inside
    for r in range(n_r - 1):
        for c in range(last):
            if skip is not None and skip(r, c):
                continue
            cells = ring(r, c)
            if bulge:
                a, b, d, e = (made[i][j % n_c].co for i, j in cells)
                first = ((a + d) - (b + e)).dot(outward((a + b + d + e) * 0.25)) * bulge > 0.0
                parts = ((0, 1, 2), (0, 2, 3)) if first else ((0, 1, 3), (1, 2, 3))
            else:
                parts = ((0, 1, 2, 3),)
            for part_of in parts:
                at = [cells[k] for k in part_of]
                face(gb, [made[i][j % n_c] for i, j in at], [uv(i, j, (r, c)) for i, j in at],
                     [zone(i, j, (r, c)) for i, j in at], mat, flip, flat)
    return made


def keep_outside(rows, tree, room: float, outward, reach: float = 0.045, rounds: int = 14, closed: bool = True, fixed: int = 1):
    """
    Moves the points of a grid out until the flat faces between them, too, lie `room` outside of the cloth in `tree`, and
    takes the points around them along, so that no dents remain. `outward(p)` = the direction away from the body. Cloth that lies
    farther than `reach` above a point is not meant. The first rows, `fixed` of them, stay where they are.
    """
    steps = [i / 4.0 for i in range(5)]
    weights = [((1 - a) * (1 - b), a * (1 - b), a * b, (1 - a) * b) for a in steps for b in steps]
    n_r, n_c = len(rows), len(rows[0])
    way = [[outward(p).normalized() for p in row] for row in rows]
    rise = [[0.0] * n_c for _ in range(n_r)]
    at = lambda r, c: rows[r][c] + way[r][c] * rise[r][c]
    ring = lambda r, c: ((r, c), (r + 1, c), (r + 1, (c + 1) % n_c), (r, (c + 1) % n_c))
    busy = [(r, c) for r in range(n_r - 1) for c in range(n_c if closed else n_c - 1)]
    beside = lambda c: (c - 1, (c + 1) % n_c) if closed else (max(0, c - 1), min(n_c - 1, c + 1))
    for _ in range(rounds):
        need = {}
        for r, c in busy:
            keys = ring(r, c)
            corner = [at(i, j) for i, j in keys]
            for w in weights:
                p = corner[0] * w[0] + corner[1] * w[1] + corner[2] * w[2] + corner[3] * w[3]
                out = outward(p).normalized()
                loc, _n, _i, dist = tree.ray_cast(p + out * reach, -out, reach + room)
                if loc is None or reach + room - dist < 2e-5:
                    continue
                total = sum(x * x for x in w)
                for key, x in zip(keys, w):
                    need[key] = max(need.get(key, 0.0), (reach + room - dist) * x / total)
        if not need:
            break
        for (r, c), up in need.items():
            rise[r][c] += 0.85 * up if r >= fixed else 0.0
        busy = [(r, c) for r, c in busy if any(k in need for k in ring(r, c))]
    least = [row[:] for row in rise]
    for _ in range(10):
        rise = rise[:fixed] + [[max(least[r][c], 0.25 * (rise[r][beside(c)[0]] + rise[r][beside(c)[1]] + rise[max(r - 1, 0)][c] + rise[min(r + 1, n_r - 1)][c]))
                                for c in range(n_c)] for r in range(fixed, n_r)]
    for r in range(n_r):
        for c in range(n_c):
            rows[r][c] = at(r, c)


def plain_uv(share_u: float = 0.5, share_v: float = 0.5, still: bool = True):
    return shapes.small_uv(shapes.PLAIN_V, share_u, share_v, still)


def ribbon_uv(across: float, along: float, still: bool = False):
    """Texture place on shimmering cloth: share of the width and metres along it (negative = no flutter)."""
    return shapes.strip_u(shapes.RIBBON, across), (along / 0.64 if not still else -1.0 + (along / 0.64) % 1.0)


class Profile:
    """Length of the cloth along a falling line `point(z)`, so that a petal keeps its true measures on a slanting skirt."""

    def __init__(self, point, z_top: float, z_low: float, n: int = 48):
        self.z = [lerp(z_top, z_low, i / n) for i in range(n + 1)]
        pts = [point(z) for z in self.z]
        self.s = [0.0]
        for a, b in zip(pts[:-1], pts[1:]):
            self.s.append(self.s[-1] + (b - a).length)

    def length(self, z: float) -> float:
        """Metres of cloth from the top down to this height. Above the top it goes on straight up."""
        if z >= self.z[0]:
            return self.z[0] - z
        for i in range(len(self.z) - 1):
            if z >= self.z[i + 1]:
                return lerp(self.s[i], self.s[i + 1], (self.z[i] - z) / (self.z[i] - self.z[i + 1]))
        return self.s[-1] + self.z[-1] - z

    def height(self, s: float) -> float:
        """Height of the point that lies this many metres of cloth below the top."""
        if s <= 0.0:
            return self.z[0] - s
        for i in range(len(self.s) - 1):
            if s <= self.s[i + 1]:
                return lerp(self.z[i], self.z[i + 1], (s - self.s[i]) / max(self.s[i + 1] - self.s[i], 1e-9))
        return self.z[-1] - (s - self.s[-1])


def inset(points, width: float, limit: float = 2.4):
    """A line that runs `width` to the left of a flat line of (x, y) points, with its corners mitred."""
    out = []
    n = len(points)
    for i, (x, y) in enumerate(points):
        normals = []
        for j, k in ((i - 1, i), (i, i + 1)):
            if j < 0 or k >= n:
                continue
            dx, dy = points[k][0] - points[j][0], points[k][1] - points[j][1]
            length = math.hypot(dx, dy)
            if length > 1e-9:
                normals.append((-dy / length, dx / length))
        mx, my = sum(v[0] for v in normals), sum(v[1] for v in normals)
        size = max(math.hypot(mx, my), 1e-9)
        mx, my = mx / size, my / size
        share = max(1.0 / limit, mx * normals[0][0] + my * normals[0][1])
        out.append((x + mx * width / share, y + my * width / share))
    return out


def fold_back(a: float, half: float) -> float:
    """Distance from the middle of a motif that is `half` wide on each side and mirrored beyond that."""
    a = abs(a) % (2.0 * half)
    return 2.0 * half - a if a > half else a


def waterfall(side: float, back: float, main: float, middle: float, front: float, radius: float, gaps=(0.010, 0.015), fade=(0.76, 0.60)):
    """
    The way of a cloth that hangs in one deep fold at its front edge, so that its lining shows. Lengths in metres of cloth, from
    the edge at the angle `back` forward: `main`, then `middle` runs back over it, then `front` runs forward again, outermost.
    Between the heights `fade` the cloth goes over into an even one. Gives route(x, z) for `petal` and half of the cloth's width.
    """
    total = main + middle + front

    def run(c: float) -> float:
        c = max(0.0, min(total, c))
        return c if c < main else (2.0 * main - c if c < main + middle else c - 2.0 * middle)

    def route(x: float, z: float):
        c = (1.0 - x * side) * 0.5 * total
        even = c * (total - 2.0 * middle) / total
        folded = sum(run(c + 0.026 * (i / 8.0 - 0.5)) for i in range(9)) / 9.0
        low = smoothstep(fade[0], fade[1], z)
        out = (gaps[0] * smoothstep(main - 0.022, main + 0.5 * middle, c) + gaps[1] * smoothstep(main + 0.5 * middle, main + middle + 0.022, c))
        return side * (back - lerp(even, folded, low) / radius), out * low
    return route, 0.5 * total


def petal(gb, surface, span, z_top, z_tip: float, strip, colour, tag: int, relief=None, tip: float = 0.0, n_col: int = 8,
          rows=(0.0, 0.16, 0.34, 0.52, 0.68, 0.82), edge: float = 0.008, depth: float = shapes.PETAL_DEPTH, sweep=None, borders=(True, True),
          lining=None, lining_from: float = 0.0, outward=None, shift: float = 0.0, thick: float = 0.0042, route=None, half=None, columns=None,
          high=(), tuck=None, room=None):
    """
    One star petal of a skirt: a gore of cloth that ends in a point, with a raised white-gold edge.
    `surface(z, phi, extra)` = point on the skirt. `span(z)` = its angles at x = -1 and x = 1. `z_top(phi)` = its upper edge.
    The hem has its point at x = `tip` (-1 or 1 makes half a petal) in the height `z_tip`. Its sides run up by `depth` and
    `sweep(x)` lifts it further. `relief(x, z)` = height of folds and overlaps above the surface. `borders` = which sides have
    an edge. `colour(x, s)` and `lining(x, s)` = places in the band of light, s = 0..1 from top to hem. The lining starts at the
    row `lining_from`. `shift` moves the embroidery away from the point, in metres.
    `route(x, z)` = (angle, height above the surface) replaces `span` for a cloth in folds, which is 2 * `half` metres wide.
    `columns` = own places of the columns. `high` = rows at these metres above the tip, for a petal longer than the texture.
    `tuck(z, phi)` = point of a hidden strip at the top, which runs on under the bodice. `room(x)` = how much deeper than at the
    edges the lining lies, in metres.
    """
    relief = relief or (lambda x, z: 0.0)
    sweep = sweep or (lambda x: 0.0)
    outward = outward or (lambda p: Vector((p.x, p.y, 0.0)))
    way = route or (lambda x, z: (lerp(*span(z), (x + 1.0) * 0.5), 0.0))
    if half is None:
        near = surface(z_tip + 0.05, way(tip, z_tip + 0.05)[0], 0.0)
        half = 0.5 * math.hypot(near.x, near.y) * abs(way(1.0, z_tip + 0.05)[0] - way(-1.0, z_tip + 0.05)[0])
    top_z = max(z_top(way(x, 1.0)[0]) for x in (-1.0, tip, 1.0)) + 0.02
    line = Profile(lambda z: surface(z, way(tip, z)[0], 0.0), top_z, z_tip - 0.03)
    tip_s = line.length(z_tip)

    step = edge / half
    lo, hi = -1.0 + (step if borders[0] else 0.0), 1.0 - (step if borders[1] else 0.0)
    if columns is not None:
        inner = [max(lo, min(hi, x)) for x in columns]
    else:
        # More columns near the point of the petal
        n_l = round(n_col * (tip + 1.0) / 2.0)
        n_r = n_col - n_l
        inner = [tip - (tip - lo) * (1.0 - i / n_l) ** 1.25 for i in range(n_l)] if n_l else []
        inner += [min(hi, tip)] if not n_l or not n_r else [tip]
        inner += [tip + (hi - tip) * (i / n_r) ** 1.25 for i in range(1, n_r + 1)] if n_r else []
        if n_l == 0:
            inner[0] = lo
    xs = ([-1.0] if borders[0] else []) + inner + ([1.0] if borders[1] else [])
    n_x = len(xs)

    def hem(x: float) -> float:
        side = half * (1.0 - tip if x > tip else 1.0 + tip)
        return tip_s - shapes.petal_hem((x - tip) * half, max(side, 1e-3), depth) - sweep(x)

    def motif(x: float) -> float:
        """Metres from the middle of the embroidery, which repeats across a wide cloth."""
        return fold_back((x - tip) * half + math.copysign(shift, x - tip), shapes.PETAL_HALF)

    def place(x: float, at: float, extra: float = 0.0):
        z = line.height(at)
        phi, out = way(x, z)
        return surface(z, phi, relief(x, z) + out + extra)

    def top_s(x: float) -> float:
        return line.length(z_top(way(x, top_z - 0.02)[0]))

    def at_height(x: float, h: float) -> float:
        return hem(x) + shapes.petal_hem(motif(x)) - h

    hem_line = [(x * half, -hem(x)) for x in xs]
    inner_line = inset(hem_line, edge)
    spots = []                                                                     # (x, metres from the top) of every point
    if high:
        spots = [[(x, top_s(x)) for x in xs]] + [[(x, at_height(x, h)) for x in xs] for h in high]
        spots += [[(x, lerp(at_height(x, high[-1]), hem(x), s)) for x in xs] for s in rows if s > 0.0]
    else:
        spots = [[(x, lerp(top_s(x), hem(x), s)) for x in xs] for s in rows]
    low = [(a / half, -h) for a, h in inner_line]
    for c in range(n_x):
        if (c == 0 and borders[0]) or (c == n_x - 1 and borders[1]) or xs[c] in (-1.0, 1.0):
            low[c] = (xs[c], hem(xs[c]) - edge)
    spots.append(low)
    spots.append([(x, hem(x)) for x in xs])
    last = len(spots) - 1

    def on_border(r, c) -> bool:
        return r == last or (c == 0 and borders[0]) or (c == n_x - 1 and borders[1])

    def is_edge(cell) -> bool:
        r, c = cell
        return r == last - 1 or (c == 0 and borders[0]) or (c == n_x - 2 and borders[1])

    def above(r, c) -> float:
        """Metres above the hem, as the embroidery counts them."""
        x, at = spots[r][c]
        return hem(x) - at + shapes.petal_hem(motif(x))

    def v_of(h: float) -> float:
        # Above the embroidery the star dust repeats, back and forth
        if high and h > high[-1]:
            q = (h - high[-1]) % 0.20
            h = high[-1] - (q if q < 0.10 else 0.20 - q)
        most = 0.985 * shapes.PETAL_LENGTH
        return 1.0 - (h if h < most else 2.0 * most - h) / shapes.PETAL_LENGTH

    def share(r, c) -> float:
        x, at = spots[r][c]
        return max(0.0, min(1.0, (at - top_s(x)) / max(hem(x) - top_s(x), 1e-6)))

    edge_u = plain_uv(0.3)[0]

    def uv(r, c, cell):
        v = v_of(above(r, c))
        if is_edge(cell):
            return edge_u, v
        return shapes.strip_u(strip, motif(spots[r][c][0]) / shapes.PETAL_HALF), v

    flat = [[place(*spot) for spot in row] for row in spots]
    # The true direction in which the cloth faces at every point, also in a deep fold
    facing = []
    total = 0.0
    for r in range(last + 1):
        facing.append([])
        for c in range(n_x):
            n = ((flat[r][min(n_x - 1, c + 1)] - flat[r][max(0, c - 1)]).cross(flat[min(last, r + 1)][c] - flat[max(0, r - 1)][c])).normalized()
            total += n.dot(outward(flat[r][c]))
            facing[-1].append(n)
    if total < 0.0:
        facing = [[-n for n in row] for row in facing]
    points = [[p + facing[r][c] * 0.0014 if on_border(r, c) else p for c, p in enumerate(row)] for r, row in enumerate(flat)]
    made = grid(gb, points, uv, lambda r, c, cell: TRIM if is_edge(cell) else colour(spots[r][c][0], share(r, c)), tag, outward=outward)
    if tuck is not None:
        angles = [way(x, top_z)[0] for x in xs]
        hidden = [[tuck(z_top(phi) + up, phi) for phi in angles] for up in (0.018, 0.003)]
        grid(gb, hidden + [made[0]], lambda r, c, cell: plain_uv(), lambda r, c, cell: NIGHT, tag, outward=outward)

    # The edge goes round to the inside, which makes it look solid
    path = [(r, 0) for r in range(last)] if borders[0] else []
    path += [(last, c) for c in range(n_x)]
    path += [(r, n_x - 1) for r in range(last - 1, -1, -1)] if borders[1] else []
    back = []
    for r, c in path:
        back.append(new_vert(gb, made[r][c].co - facing[r][c] * thick + Vector((0.0, 0.0, 0.0022 if r == last else 0.0)), tag, PART_CLOTH))
    for k in range(len(path) - 1):
        (r0, c0), (r1, c1) = path[k], path[k + 1]
        va, vb = (v_of(above(r, c)) for r, c in (path[k], path[k + 1]))
        a, b = made[r0][c0], made[r1][c1]
        face(gb, [a, back[k], back[k + 1], b], [(edge_u, va), (edge_u, va), (edge_u, vb), (edge_u, vb)],
             [TRIM, light(1.4, 0.8), light(1.4, 0.8), TRIM], flip=True)

    if lining is not None:
        # Pale cloth on the inside. It has all columns but only half of the rows. Away from the edges it lies deeper, so that it
        # never comes through the outer cloth when that swings.
        use = [r for r in range(last) if share(r, n_x // 2) >= lining_from and (r % 2 == 0 or r == last - 1)]

        def deep(r, c) -> float:
            x, at = spots[r][c]
            aside = min((x + 1.0) * half if borders[0] else 1.0, (1.0 - x) * half if borders[1] else 1.0, hem(x) - at)
            return thick + 0.0012 + (0.0070 if room is None else room(x)) * smoothstep(edge, 0.045, aside)
        inner_rows = [[points[r][c] - facing[r][c] * deep(r, c) for c in range(n_x)] for r in use]
        grid(gb, inner_rows, lambda r, c, cell: ribbon_uv(0.5 + 0.5 * spots[use[r]][c][0], max(0.02, 0.62 - 0.9 * above(use[r], c))),
             lambda r, c, cell: lining(spots[use[r]][c][0], share(use[r], c)), tag, outward=outward, inside=True)
    return made


def ribbon(gb, path, facing, widths, colour, tag: int, part: int = PART_TRIM, cup: float = 0.004, point: float = 0.03, edge: float = 0.0,
           v: tuple = (0.02, 0.98), back=None, n_across: int = 4, mat: str = "mat_cloth", slant: float = 0.0):
    """
    A wide ribbon along `path`, curved across its width (`cup`). Its end is cut to a point of the length `point`, or aslant:
    `slant` = how much longer its side x = 1 is.
    `colour(x, t)` = place in the band of light, x = -1..1 across, t = 0..1 along. `back` = colour of a second cloth behind it.
    `v` = UV.y at both ends, within one length of the texture.
    """
    n = len(path)
    along = [0.0]
    for a, b in zip(path[:-1], path[1:]):
        along.append(along[-1] + (b - a).length)
    rows, sides = [], []
    for i in range(n):
        tangent = (path[min(n - 1, i + 1)] - path[max(0, i - 1)]).normalized()
        out = facing[i].normalized()
        across = out.cross(tangent).normalized()
        row = []
        for k in range(n_across + 1):
            x = 2.0 * k / n_across - 1.0
            longer = (point * (1.0 - abs(x)) + 0.5 * slant * x) * smoothstep(0.70, 1.0, along[i] / max(along[-1], 1e-6))
            row.append(path[i] + across * (x * widths[i]) + out * (cup * (1.0 - x * x)) + tangent * longer)
        rows.append(row)
        sides.append(out)
    total = max(along[-1], 1e-6)

    def uv(r, c, cell):
        return shapes.strip_u(shapes.RIBBON, c / n_across), lerp(v[0], v[1], along[r] / total)

    def zone(r, c, cell):
        return colour(2.0 * c / n_across - 1.0, along[r] / total)

    outward = lambda p: min(zip(path, sides), key=lambda q: (q[0] - p).length_squared)[1]
    made = grid(gb, rows, uv, zone, tag, part, mat, outward=outward)
    if back is not None:
        behind = [[p - sides[i] * 0.0022 for p in row[::2]] for i, row in enumerate(rows)]
        grid(gb, behind, lambda r, c, cell: uv(r, min(n_across, 2 * c), cell),
             lambda r, c, cell: back(2.0 * min(n_across, 2 * c) / n_across - 1.0, along[r] / total), tag, part, mat,
             outward=outward, inside=True)
    return made


def bow(gb, centre, forward, size: float, colour, tag: int, droop: float = 0.10, up_hint=Vector((0.0, 0.0, 1.0)), n_len: int = 6,
        n_up: int = 5, full: bool = True, part: int = PART_ORNAMENT, knot=None, angle: float = 0.0):
    """
    A full satin bow. `size` = half its width. Its two loops are pillows with creases that run into the knot.
    `colour(x, y)` = place in the band of light, x = 0 at the knot .. 1 at the end of a loop, y = -1..1 up. `angle` lifts the loops.
    """
    fwd = forward.normalized()
    right = fwd.cross(up_hint).normalized()
    up = right.cross(fwd).normalized()
    out = lambda p: p - (centre - fwd * (0.10 * size))
    for side in (-1.0, 1.0):
        for face_side in ((1.0, -1.0) if full else (1.0,)):
            rows = []
            for i in range(n_len + 1):
                t = i / n_len
                half = size * (0.15 + 0.43 * smoothstep(-0.05, 0.72, t) - 0.03 * smoothstep(0.80, 1.0, t))
                depth = size * (0.05 + 0.18 * math.sin(math.pi * min(1.0, 0.12 + 0.80 * t)) ** 0.9) * (1.0 - 0.60 * smoothstep(0.60, 1.0, t))
                row = []
                for j in range(n_up + 1):
                    y = 2.0 * j / n_up - 1.0
                    rim = j in (0, n_up) or i == n_len
                    bulge = math.sqrt(max(0.0, 1.0 - abs(y) ** 2.6))
                    crease = 0.55 * math.cos(y * math.pi * 2.0) * (1.0 - t) ** 1.5 if face_side > 0.0 else 0.0
                    # Front and back do not share the points of the rim: lit as one round edge, it would end in a dark stripe
                    lift = min(0.0, 0.0006 * face_side) if rim else depth * (bulge * (1.0 if face_side > 0.0 else -0.45) - crease)
                    row.append(centre + right * (side * size * (0.05 + 0.95 * t * (1.0 + 0.07 * t * (abs(y) - 0.5))))
                               + up * (y * half - droop * size * t * t + angle * size * t + 0.05 * size * math.sin(t * math.pi))
                               + fwd * (lift + size * 0.06))
                rows.append(row)
            outward = (lambda p: fwd) if face_side > 0.0 else (lambda p: -fwd)
            grid(gb, rows, lambda r, c, cell: ribbon_uv(c / n_up, 0.06 + 0.05 * r, True),
                 lambda r, c, cell: colour(r / n_len, 2.0 * c / n_up - 1.0), tag, part, outward=outward)
    # The knot: a small pillow
    ring_n = 8
    rings = []
    for h, rad in ((-0.19, 0.085), (-0.07, 0.135), (0.07, 0.135), (0.19, 0.085)):
        rings.append([centre + up * (h * size) + right * (math.cos(2.0 * math.pi * k / ring_n) * rad * size)
                      + fwd * (size * 0.10 + math.sin(2.0 * math.pi * k / ring_n) * rad * size * 1.35) for k in range(ring_n)])
    knot = knot if knot is not None else light(1.0, 0.35)
    grid(gb, rings, lambda r, c, cell: ribbon_uv(0.2 + 0.6 * c / ring_n, 0.05 + 0.02 * r, True), lambda r, c, cell: knot, tag, part,
         closed=True, outward=out)


def star_crystal(gb, centre, forward, size: float, tag: int, up_hint=Vector((0.0, 0.0, 1.0)), wide: float = 0.62, short: float = 0.36,
                 setting: bool = True, part: int = PART_ORNAMENT, hue: float = 1.0, mat: str = "mat_metal", thick: float = 0.26,
                 both_sides: bool = False, turn: float = 0.0, pale: float = 0.45, waist: float = 0.24, place=None):
    """
    A cut crystal star with four long and four short rays. Its facets lie at different places of the band of light.
    `size` = length of its upper ray, `waist` = how full it is between the rays. `setting` = a white-gold star with slightly longer
    rays behind it. `hue` = its main colour, and the facets differ from it a little. `place` = a smooth spot of the texture.
    """
    fwd = forward.normalized()
    right = fwd.cross(up_hint).normalized()
    up = right.cross(fwd).normalized()
    if turn:
        right, up = right * math.cos(turn) + up * math.sin(turn), up * math.cos(turn) - right * math.sin(turn)
    reach = [1.0, short, wide, short, 1.08, short, wide, short]

    def ring(scale: float, waist: float, lift: float):
        pts = []
        for k in range(16):
            a = math.pi * k / 8.0
            r = size * scale * (reach[k // 2] if k % 2 == 0 else waist)
            pts.append(centre + (up * math.cos(a) + right * math.sin(a)) * r + fwd * lift)
        return pts

    hues = [hue + d for d in (-0.10, 0.12, 0.34, 0.02, 0.20, 0.44, 0.06, 0.26)]
    u, v = place or plain_uv(0.5, 0.5)
    spot = [(u, v), (u + 0.002, v), (u, v + 0.002)]                                # a facet without a slope in its texture place is lit wrong
    first = len(gb.bm.verts)
    for side in ((1.0, -1.0) if both_sides else (1.0,)):
        rim = [new_vert(gb, p, tag, part) for p in ring(0.84 if setting else 1.0, waist * 0.92, 0.10 * size * side if setting else 0.0)]
        for k in range(16):
            tip = new_vert(gb, centre + fwd * (thick * size * side), tag, part)
            a, b = rim[k], rim[(k + 1) % 16]
            bright = k % 2 == 0
            zone = light(1.0 + (hues[k // 2] - 1.0) % 1.0, pale + (0.28 if bright else -0.10))
            face(gb, [new_vert(gb, a.co, tag, part), new_vert(gb, b.co, tag, part), tip], spot, [zone] * 3, mat,
                 flip=side < 0.0, flat=True)
        for bv in rim:
            gb.bm.verts.remove(bv)
    if setting:
        rim = ring(1.0, waist * 1.16, 0.0)
        for k in range(16):
            tri = [new_vert(gb, p, tag, part) for p in (rim[k], rim[(k + 1) % 16], centre + fwd * (0.15 * size))]
            face(gb, tri, spot, [TRIM] * 3, mat, flat=True)
            if both_sides:
                tri = [new_vert(gb, p, tag, part) for p in (rim[k], rim[(k + 1) % 16], centre - fwd * (0.15 * size))]
                face(gb, tri, spot, [TRIM] * 3, mat, flip=True, flat=True)
    return first


def long_crystal(gb, centre, forward, above: float, below: float, half: float, thick: float, tag: int, part: int = PART_ORNAMENT, hue: float = 1.16,
                 pale: float = 0.40, setting: float = 0.0020, mat: str = "mat_metal"):
    """
    A long cut crystal that hangs with its point down, in a narrow white-gold setting. `above` and `below` = its height over and
    under `centre`, `half` = half of its width.
    """
    fwd = forward.normalized()
    right = fwd.cross(Vector((0.0, 0.0, 1.0))).normalized()
    up = right.cross(fwd).normalized()
    at = lambda x, y, z: centre + right * x + up * y + fwd * z
    u, v = plain_uv(0.5, 0.5)
    spot = [(u, v), (u + 0.002, v), (u, v + 0.002)]

    def outline(more: float, lift: float):
        return [at(x, y, lift) for x, y in ((0.0, above + 1.7 * more), (half + more, 0.16 * above), (0.90 * (half + more), -0.14 * below),
                                            (0.0, -below - 2.2 * more), (-0.90 * (half + more), -0.14 * below), (-half - more, 0.16 * above))]
    rim, ridge = outline(0.0, 0.42 * thick), (at(0.0, 0.36 * above, thick), at(0.0, -0.30 * below, thick))
    tones = ((0.02, 0.24), (-0.05, -0.02), (-0.05, -0.02), (0.10, 0.10), (0.16, -0.12), (0.06, 0.34), (0.06, 0.34), (0.20, 0.02))
    cuts = ((0, 1, "a"), (1, 2, "a"), ("a", 2, "b"), (2, 3, "b"), (3, 4, "b"), (4, 5, "b"), ("b", 5, "a"), (5, 0, "a"))
    place = lambda k: ridge[0] if k == "a" else ridge[1] if k == "b" else rim[k]
    for corners, (turn, light_) in zip(cuts, tones):
        tri = [place(k) for k in corners]
        nrm = (tri[1] - tri[0]).cross(tri[2] - tri[0])
        face(gb, [new_vert(gb, p, tag, part) for p in tri], spot, [light(hue + turn, pale + light_)] * 3, mat, flip=nrm.dot(fwd) < 0.0, flat=True)
    if setting:
        rim = outline(setting, 0.0)
        for k in range(6):
            tri = [rim[k], rim[(k + 1) % 6], at(0.0, 0.0, 0.5 * thick)]
            nrm = (tri[1] - tri[0]).cross(tri[2] - tri[0])
            face(gb, [new_vert(gb, p, tag, part) for p in tri], spot, [TRIM] * 3, mat, flip=nrm.dot(fwd) < 0.0, flat=True)


def small_star(gb, surface, z: float, phi: float, size: float, tag: int, wide: float = 0.62, waist: float = 0.20, lift: float = 0.0045):
    """A flat white-gold star with four rays that is sewn onto a cloth. `surface(z, phi, extra)` = point on the cloth."""
    at = surface(z, phi, 0.0)
    r = max(0.05, math.hypot(at.x, at.y))
    ring = []
    for k in range(8):
        a = math.pi * k / 4.0
        rad = size * ((1.0, waist * 1.4, wide, waist * 1.4, 1.0, waist * 1.4, wide, waist * 1.4)[k])
        ring.append(new_vert(gb, surface(z + rad * math.cos(a), phi + rad * math.sin(a) / r, lift), tag, PART_TRIM))
    top = new_vert(gb, surface(z, phi, lift + 0.16 * size), tag, PART_TRIM)
    out = Vector((top.co.x, top.co.y, 0.0))
    u, v = plain_uv(0.5, 0.5)
    for k in range(8):
        a, b = ring[k], ring[(k + 1) % 8]
        flip = (a.co - top.co).cross(b.co - top.co).dot(out) < 0.0
        face(gb, [top, a, b], [(u, v), (u + 0.002, v), (u, v + 0.002)], [TRIM] * 3, flip=flip)
