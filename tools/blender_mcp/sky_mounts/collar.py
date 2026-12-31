"""Feathers that lie in rows: neck and golden collar of the griffin (sheet gate_a_ref_08, panel B, and option GB1), its fluffy cheeks and its ears.

A row is one closed sheet whose free edge runs around its feathers. The picture draws every feather into its own part of the sheet, and in a ring around the
neck a second row above it, whose points lie between those of the first. Three numbers make up the picture (plumes.picture): where the colour lies between
the two colours of the hair (0 pale gold, 1 white), light, and shade.
"""
import numpy as np
from .parts import Part
from .shapes import unit
from .uvpaint import smoothstep, hash01

KMAX = 1.03                                          # the picture of a row ends a little below its points


class Row:
    """Feathers side by side: c = their middles, b = the borders between them (0 .. 1 along the row); on the middle line of the body, at both ends of the row,
    lies half a feather. notch = where two of them part, tip = their points (across, down), both from 0 at the root of the sheet to 1. shoulder = how far down from
    there a feather begins to narrow, and how wide it still is; vary = how much they differ."""

    def __init__(self, n, notch=.55, seed=0, vary=1.0, shoulder=(.52, .80)):
        r = lambda k, m: np.array([hash01(j, seed, k) for j in range(m)]) - .5
        self.n, self.shoulder, w = n, shoulder, 1.0 / (n - 1)
        self.c = np.arange(n) * w
        self.b = (np.arange(1, n) - .5) * w + .26 * vary * w * r(1, n - 1)
        self.notch = notch * (1 + .18 * vary * r(2, n - 1))
        self.tip = np.stack([self.c + .30 * vary * w * r(3, n), 1 - .16 * vary * (r(4, n) + .5)], 1)
        self.tip[[0, -1], 0] = 0, 1

    def sides(self, j):
        """Border and notch on the left and on the right of a feather (None on the middle line)."""
        return [(self.b[i], self.notch[i]) if 0 <= i < self.n - 1 else None for i in (j - 1, j)]


def mesh(row, belly=.55, drop=.013):
    """Corners (across, down, how high) and triangles of a row. The height is a share of the full one; the hidden side of the edge lies `drop` metres lower,
    enough to stay below the upper side of a broad feather that bends around the neck."""
    U = np.concatenate([[0], row.b, [1]])
    k = np.concatenate([row.notch[:1], row.notch, row.notch[-1:]])
    m = len(U)
    co = [(u, 0.0, None, 0) for u in U]
    if belly:
        co += [(u, belly * q, .62 * belly / .55, 0) for u, q in zip(U, k)]
    rows = len(co) // m
    a, low = (rows) * m, (rows + 1) * m
    co += [(u, q, .86, 0) for u, q in zip(U, k)] + [(u, q, .86, drop) for u, q in zip(U, k)]
    up = [[i * m + j, i * m + j + 1, (i + 1) * m + j + 1] for i in range(rows) for j in range(m - 1)] + [[i * m + j, (i + 1) * m + j + 1, (i + 1) * m + j] for i in range(rows) for j in range(m - 1)]
    down = []
    f, s = row.shoulder
    for j in range(row.n):
        t, q = row.tip[j]
        tip = len(co)
        co.append((t, q, 1.0, 0))
        end = []
        for side in row.sides(j):
            if side is not None:
                b, nk = side
                end.append(len(co))
                co.append((t + (b - t) * s, nk + (q - nk) * f, .96, 0))
        l, r = a + j, a + j + 1
        if len(end) == 2:
            up += [[l, r, end[1]], [l, end[1], end[0]], [end[0], end[1], tip]]
            down += [[low + j, end[0], tip], [low + j, tip, low + j + 1], [low + j + 1, tip, end[1]]]         # not the same triangles as above, or the two sides flicker
        elif j == 0:                                 # the right half of a feather
            up += [[l, r, end[0]], [l, end[0], tip]]
            down += [[low + j, tip, end[0]], [low + j, end[0], low + j + 1]]
        else:
            up += [[l, r, end[0]], [r, tip, end[0]]]
            down += [[low + j, end[0], low + j + 1], [end[0], tip, low + j + 1]]
    return co, np.array(up), np.array(down)


def part(V, N, uv, up, down, soft=.94, tag='ruff', hidden=()):
    """The sheet as a part of the mane. N = ways out of the skin; soft = how far the light follows them instead of the flat faces. Only its upper side has an outline."""
    F = np.vstack([up, down])
    top = np.arange(len(F)) < len(up)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if (fn[top] * N[F[top]].mean(1)).sum() < 0:
        F = F[:, ::-1]
    p = Part('mane', V, F, uv=uv, crease=62, tag=tag)
    src = np.argmin(((p.V[:, None] - V[None]) ** 2).sum(-1), 1)
    fn = unit(np.cross(p.V[p.F[:, 1]] - p.V[p.F[:, 0]], p.V[p.F[:, 2]] - p.V[p.F[:, 0]]))
    face = np.zeros(len(p.V))
    np.maximum.at(face, p.F.ravel(), np.repeat((fn * N[src][p.F].mean(1)).sum(1) > .1, 3).astype(float))
    p.N = unit(p.N * (1 - soft * face[:, None]) + unit(N)[src] * soft * face[:, None])
    edge = np.zeros(len(V), bool)
    edge[np.setdiff1d(down.ravel(), np.asarray(hidden, int))] = True
    p.ol = np.where((face > 0) | edge[src], 1.0, 0.0)
    return p, src


def ring(skin, line, row, root, end, lift, strip, belly=.55, soft=.94, tag='ruff'):
    """A row around the neck, made as its +X half. line = the loft of the body; root(t), end(t) = places along it where the row begins and where its points lie
    (t = angle in degrees, 0 = nape, 180 = throat); lift(t) = height of the points above the skin; strip = its part of the texture.
    Returns it with the angle, the place between root (0) and point (1) and the foot on the skin of every corner."""
    co, up, down = mesh(row, belly)
    T = np.array([c[0] for c in co]) * 180.0
    K = np.array([c[1] for c in co])
    H = np.array([-.004 if c[2] is None else c[2] * lift(t) - c[3] for c, t in zip(co, T)])
    s = root(T) + (end(T) - root(T)) * K
    i = np.clip(np.interp(s, line.arc, np.arange(len(line.arc))), 0, len(line.arc) - 1)
    at = lambda A: np.stack([np.interp(i, np.arange(len(A)), A[:, k]) for k in range(3)], 1)
    q = np.radians(T)
    P, N = skin.cast(at(line.C), np.sin(q)[:, None] * [1.0, 0, 0] + np.cos(q)[:, None] * unit(at(line.U)))
    mid = (T < 1e-9) | (T > 180 - 1e-9)
    N[mid, 0] = P[mid, 0] = 0
    N = unit(N)
    V = P + N * H[:, None]
    u0, v0, u1, v1 = strip
    uv = np.stack([u0 + (u1 - u0) * T / 180, v0 + (v1 - v0) * K / KMAX], 1)
    p, src = part(V, N, uv, up, down, soft, tag, hidden=[i for i, c in enumerate(co) if c[3]])
    return p, T[src], np.clip(K[src], 0, 1), P[src]


# ---------------------------------------------------------------- the picture of a ring
GOLD = dict(tone=(.34, .02), tip=.26, side=.13, ink=.66, line=.0017, cast=.34, light=.34, quill=.10, root=.30, streak=.05, border=.34)
WHITE = dict(tone=(1.0, 1.0), tip=.05, side=.15, ink=.40, line=.0014, cast=.24, light=0.0, quill=0.0, root=.12, streak=.07, border=.10)


def feather(U, K, left, right, tip, size, shoulder=None):
    """Place in a feather: q across it (-1 .. 1), s down to its point (0 = where it parts from its neighbours), d = metres inside its edge.
    left, right = border and notch on both sides; size = metres across the whole row and from its root to its points; shoulder: the corner of the mesh in its side (Row), else it is a curve."""
    t, e = tip
    on = U < t
    half = np.where(on, t - left[0], right[0] - t)
    nk = np.where(on, left[1], right[1])
    a = np.abs(U - t) / half
    s = (K - nk) / (e - nk)
    if shoulder is None:
        w, dw = 1 - np.clip(s, 0, None) ** 2.3, -2.3 * np.clip(s, 0, 1) ** 1.3
    else:
        a0, b0 = shoulder
        w, dw = np.interp(s, [0, a0, 1], [1, b0, 0]), np.where(s < 0, 0, np.where(s < a0, (b0 - 1) / a0, -b0 / (1 - a0)))
    hw, ln = half * size[0], np.maximum(e - nk, .05) * size[1]
    return np.where(on, -a, a), s, (w - a) * hw / np.sqrt(1 + (dw * hw / ln) ** 2)


def draw(shape, row, look, size, seed=0):
    """Picture of a ring: (tone, light, shade). The row on the edge of the sheet lies below, a drawn one covers its upper half; its points lie over the borders of the first."""
    h, w = shape
    Y, X = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    K = Y * KMAX
    r = lambda k, z: hash01(int(k), seed, z) - .5
    T = np.full(shape, look['tone'][0], float)
    L, D = np.zeros(shape), np.full(shape, look['root'])
    first = [(j, *[q or (2 * row.tip[j][0] - row.sides(j)[1 - i][0], row.sides(j)[1 - i][1]) for i, q in enumerate(row.sides(j))], row.tip[j], row.shoulder) for j in range(row.n)]
    # the drawn row: a feather over every border; it parts from its neighbours above the middles of the first row
    mids = np.concatenate([[-row.c[1]], row.c, [1 + row.c[1]]])
    second = []
    for j in range(row.n - 1):
        b, nk = row.b[j], row.notch[j]
        top = nk - .40 + .04 * r(j, 41)
        second.append((50 + j, (row.c[j] + .10 * r(j, 42) / row.n, top), (row.c[j + 1] + .10 * r(j + 1, 42) / row.n, top + .03 * r(j, 43)), (b + .20 * r(j, 44) / row.n, nk - .015 + .05 * r(j, 45)), None))
    for k, left, right, tip, corner in first + second:
        x0, x1 = max(int((left[0] - .02) * w), 0), min(int((right[0] + .02) * w) + 1, w)
        y0, y1 = 0, min(int((tip[1] + .10) / KMAX * h) + 1, h)
        if x1 <= x0 or y1 <= y0:
            continue
        s_ = (slice(y0, y1), slice(x0, x1))
        q, s, d = feather(X[s_], K[s_], left, right, tip, size, corner)
        on = smoothstep(-.0006, .0006, d)
        turn = 1 if r(k, 5) > -.36 else -1
        cast = (smoothstep(-.0105, -.0005, d) * smoothstep(-.35, .15, s) * smoothstep(1.35, 1.05, s) * (1 - on)) * np.where(turn * q > 0, 1, .7)
        D[s_] = np.maximum(D[s_], look['cast'] * cast)
        L[s_] *= 1 - cast
        f = s - .22 * np.abs(q)
        hair = .5 + .5 * np.sin(q * 13 + 2.2 * np.sin(s * 2.4 + k) + 1.7 * k)
        tone = look['tone'][0] + (look['tone'][1] - look['tone'][0]) * smoothstep(-.25, .70, f) + .05 * r(k, 6)
        shade = look['tip'] * smoothstep(.25, 1.0, f) + look['side'] * smoothstep(-.10, .95, turn * q) * smoothstep(-.35, .15, s) + look['streak'] * smoothstep(.55, .95, hair) * smoothstep(-.3, .2, s)
        shade = shade + .5 * look['cast'] * smoothstep(-.10, -.55, s) + .04 * r(k, 7)
        fine = look['ink'] * smoothstep(look['line'] + .0007, look['line'] - .0004, d) * np.where(s > 0, 1, look['border'] * smoothstep(-.50, -.05, s)) * (.62 + .38 * smoothstep(-.9, .4, turn * q))
        fine = np.maximum(fine, look['quill'] * smoothstep(.0012, .0004, np.abs(q) * .5 * (right[0] - left[0]) * size[0]) * smoothstep(-.3, .0, s) * smoothstep(.85, .6, s))
        for m in range(2):                                 # a short split in the edge
            at, sg = .18 + .45 * hash01(int(k), seed, 11 + m), np.sign(r(k, 13 + m))
            fine = np.maximum(fine, .55 * look['ink'] * smoothstep(.030, .008, np.abs(f - at + .08)) * (np.sign(q) == sg) * smoothstep(.0085, .0020, d) * (hash01(int(k), seed, 15 + m) > .45))
        shine = look['light'] * smoothstep(-.12, -.45, turn * q) * smoothstep(-.92, -.70, turn * q) * smoothstep(-.35, -.05, s) * smoothstep(.75, .35, s)
        T[s_] = T[s_] * (1 - on) + tone * on
        D[s_] = D[s_] * (1 - on) + np.maximum(shade, fine) * on
        L[s_] = L[s_] * (1 - on) + shine * (1 - fine) * on
    return np.clip(T, 0, 1), L, np.clip(D, 0, 1)


# ---------------------------------------------------------------- pieces with a drawn outline: ears, cheeks
def cutout(edge, inner, flat, N, uv, thick=.0045, soft=.85, tag='ear', quiet=()):
    """A thin piece with two sides. edge = places of its outline in turn, inner = places that lift its front out of the plane of the outline; flat = both in the plane of
    the drawing, where they are cut into triangles. The back lies `thick` metres behind the front and meets it in the sharp points. N = ways out of the front;
    quiet = corners of the outline without a line."""
    from mathutils.geometry import delaunay_2d_cdt
    n = len(edge)
    flat, N = np.asarray(flat, float), unit(np.broadcast_to(np.asarray(N, float), (n + len(inner), 3)))
    loop = [list(range(n))]
    co, _, F, at, _, _ = delaunay_2d_cdt([tuple(q) for q in flat], [], loop, 1, 1e-6)
    _, _, B, bt, _, _ = delaunay_2d_cdt([tuple(q) for q in flat[:n]], [], loop, 1, 1e-6)
    assert len(co) == len(flat) and all(len(q) == 1 for q in at), 'the outline crosses itself'
    F, B = (np.array([[o[i][0] for i in f] for f in G]) for G, o in ((F, at), (B, bt)))
    a, b = unit(np.roll(flat[:n], 1, 0) - flat[:n]), unit(np.roll(flat[:n], -1, 0) - flat[:n])
    blunt = (a * b).sum(1) < np.cos(np.radians(75))
    V = np.vstack([edge, inner, np.asarray(edge, float) - N[:n] * thick * blunt[:, None]])
    p, src = part(V, np.vstack([N, N[:n]]), np.vstack([uv, np.asarray(uv, float)[:n]]), F, B[:, ::-1] + len(flat), soft, tag)
    p.ol = np.where(np.isin(src, [*quiet, *(np.asarray(quiet, int) + len(flat))]), 0.0, 1.0)
    return p, src


def feathers_of(shape, box, pieces, tone, look):
    """Picture of a piece in the pixels of its drawing. box = X0, Y0, X1, Y1; pieces = outlines of its feathers, the later ones lie on top, each with the
    direction in which it grows; tone(X, Y) = where the colour lies between pale gold (0) and white (1)."""
    from .strokes import to_line, patch
    h, w = shape
    Y, X = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    X, Y = box[0] + X * (box[2] - box[0]), box[1] + Y * (box[3] - box[1])
    T = tone(X, Y)
    L, D = np.zeros(shape), np.full(shape, look.get('root', 0.0))
    for k, (line, way, free) in enumerate(pieces):
        P = np.asarray(line, float)
        on = patch(P, X, Y, .8)
        far, along = to_line(np.vstack([P, P[:1]]), X, Y)
        a, z = P[free[0]:free[1] + 1], unit(np.asarray(way, float))
        d, _ = to_line(a, X, Y)
        cast = smoothstep(look.get('reach', 13), 0, d) * (1 - on) * smoothstep(-.6, .5, ((X - P[:, 0].mean()) * -z[1] + (Y - P[:, 1].mean()) * z[0]) / (np.ptp(P @ [-z[1], z[0]]) + 1e-6))
        D = np.maximum(D, look['cast'] * cast)
        L = L * (1 - cast)
        s = X * z[0] + Y * z[1]
        q = X * -z[1] + Y * z[0]
        r = P @ z
        s = np.clip((s - r.min()) / np.ptp(r), 0, 1)
        side = P @ [-z[1], z[0]]
        q = (q - side.min()) / np.ptp(side) * 2 - 1
        hair = .5 + .5 * np.sin(q * 9 + 1.8 * np.sin(s * 3 + k) + 1.9 * k)
        shade = look['tip'] * smoothstep(.45, 1, s) + look['side'] * smoothstep(-.1, 1.0, q) * smoothstep(.1, .5, s) + look['streak'] * smoothstep(.6, .95, hair) * smoothstep(.15, .5, s)
        shade = shade + look['edge'] * smoothstep(9, 1, d) * smoothstep(-.2, .6, q)
        fine = look['ink'] * smoothstep(look['line'] + .7, look['line'] - .7, d)
        shine = look['light'] * smoothstep(-.15, -.5, q) * smoothstep(-.95, -.7, q) * smoothstep(.25, .5, s) * smoothstep(.95, .75, s)
        D = D * (1 - on) + np.maximum(shade, fine) * on
        L = L * (1 - on) + shine * (1 - fine) * on
    return np.clip(T, 0, 1), L, np.clip(D, 0, 1)


# ---------------------------------------------------------------- the tuft at the end of a tail
def flame(line, high, wide, strip, sides=4, tag='tuft'):
    """A full tuft that runs out to a point. line = its middle, the last place is the point; high, wide = half its height and its width at every place but the last.
    In the texture its right half is spread from the upper side (u0) to the lower one (u1), v from the tail to the point; the left half shows the same picture."""
    from .parts import Part, outward
    C, k = np.asarray(line, float), len(line) - 1
    T = unit(np.gradient(C, axis=0))
    U = unit(np.cross(np.tile([1.0, 0, 0], (k + 1, 1)), T))
    U *= np.sign(U[0, 2]) or 1.0
    a = np.arange(2 * sides) * np.pi / sides                                     # around it from the upper side, first down the right half
    ring = lambda i: C[i] + np.outer(np.cos(a), U[i]) * high[i] + np.outer(np.sin(a), [1.0, 0, 0]) * wide[i]
    arc = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    u0, v0, u1, v1 = strip
    n, share = 2 * sides, np.minimum(np.arange(2 * sides), 2 * sides - np.arange(2 * sides)) / sides
    uv = np.vstack([np.column_stack([u0 + (u1 - u0) * share, np.full(n, v0 + (v1 - v0) * arc[i] / arc[-1])]) for i in range(k)] + [[[.5 * (u0 + u1), v1]]])
    F = [[0, j, j + 1] for j in range(1, n - 1)]
    for i in range(k - 1):
        for j in range(n):
            q, r = i * n + j, i * n + (j + 1) % n
            F += [[q, r, r + n], [q, r + n, q + n]]
    o = (k - 1) * n
    F += [[o + j, o + (j + 1) % n, k * n] for j in range(n)]
    F = np.array(F)
    F[:n - 2] = F[:n - 2, ::-1]
    return outward(Part('mane', np.vstack([ring(i) for i in range(k)] + [C[k:]]), F, uv=uv, crease=100, tag=tag))


def spike(p, way, out, long, high, wide, uv, tag='tuft'):
    """The free point of a lock: a flat pyramid whose foot lies inside the tuft. way = where it points, out = away from the tuft."""
    from .parts import Part, outward
    p, w = np.asarray(p, float), unit(np.asarray(way, float))
    o = unit(np.asarray(out, float) - w * (np.asarray(out, float) @ w))
    s = np.cross(w, o)
    V = np.array([p + o * high, p + s * wide, p - o * high, p - s * wide, p + w * long])
    return outward(Part('mane', V, np.array([[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4], [0, 2, 1], [0, 3, 2]]), uv=np.array([uv[0]] * 4 + [uv[1]], float), crease=30, tag=tag))


def draw_flame(shape, seed=0, ground=((0, .13), (.08, .30), (.18, .80), (.50, .87), (.82, .91), (1, .97))):
    """Picture of the tuft: the pale hair of the tail reaches in points into the brown of the tuft, long light and dark locks follow its form."""
    h, w = shape
    t, q = (np.indices((h, w)) + .5) / np.array([h, w])[:, None, None]
    r = lambda k, z: hash01(int(k), seed, z) - .5
    bend = q + .045 * np.sin(3.1 * t + 1.0) * np.sin(np.pi * q)
    saw = np.abs(np.mod(bend * 4.5 + .2, 1) - .5) * 2
    D = np.interp(np.clip(t - .13 * (1 - saw) * smoothstep(.45, .1, t), 0, 1), *np.array(ground, float).T) + .13 * smoothstep(.40, .90, q)
    L = np.zeros(shape)
    for k in range(7):                                      # locks: light on their upper side, a dark line below
        c, wd = (k + .5) / 7 + .06 * r(k, 1), .058 + .030 * r(k, 2)
        a, b = .08 + .30 * (r(k, 3) + .5), .70 + .26 * (r(k, 4) + .5)
        x = (bend - c) / np.maximum(wd * np.sin(np.pi * np.clip((t - a) / (b - a), 0, 1)) ** .6, 1e-4)
        on = (t > a) & (t < b)
        if k % 2:
            D = np.where(on, D - .16 * smoothstep(1.0, .60, np.abs(x)) * smoothstep(.95, .5, q), D)
        else:
            D = np.where(on, D + .13 * smoothstep(1.0, .60, np.abs(x)), D)
        s = np.clip((t - a) / (b - a), 0, 1)
        line = np.where(on, smoothstep(.0068, .0022, np.abs(bend - c - wd * .9 * np.sin(np.pi * s) ** .6) / np.sin(np.pi * np.clip(s, .06, .94))), 0) * (r(k, 5) > -.22)
        D = np.maximum(D, .70 * line)
        L = L * (1 - line)
    return np.zeros(shape), L, np.clip(D, 0, 1)
