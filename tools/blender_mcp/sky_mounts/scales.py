"""Skin of dragon and wyvern: overlapping scales, belly plates, horn, claws and spikes, drawn texel by texel.

The scales use the same brush as the feathers (strokes.py): each one has a place, a direction and a size of its own,
its root lies in the shade of the scale above and its free end catches the light. Many are only hinted at, so that the
skin does not turn into a pattern.
"""
import numpy as np
from .shapes import unit
from .strokes import Brush, scatter
from .surface import Nearest
from .uvpaint import smoothstep, hash01

DARK = (.46, .32, .34)                       # ink on red and blue skin: neutral, or it turns orange in the shader


def flow(P, lines, snout, head, reach, blend=.022):
    """Direction in which the scales lie: along the lines towards tail, toes and wing, away from the snout on the head."""
    d = np.array([k.dist(P) for k, _, _ in lines])
    w = np.exp(-np.maximum(d, -.02) / blend)
    f = sum(a[:, None] * (sg * k.T[np.round(k.local(P)[5]).astype(int)] + np.asarray(add, float)) for a, (k, sg, add) in zip(w, lines))
    h = smoothstep(reach[1], reach[0], np.linalg.norm(P - head, axis=1))[:, None]
    return unit(unit(f) * (1 - h) + unit(P - snout) * h)


def lay(c, half, spacing, direction, keep, weights, seed=4, hint=.34, tone=.88, bold=1.0, ink=DARK, cell=.022, sharp=(2.3, .8), size=(1.95, 1.36), turn=8, facet=0.0, firm=.62, dark=.34, shadow=.012, line=.0026):
    """Scales all over the skin. spacing(P): their distance; weights(P): colour zones; keep(P, N): where they grow;
    hint: part of them that is hardly drawn; bold(P) or a number: strength of the drawing; sharp: 1 = lozenges with straight sides,
    2 and more = round ends; size: length and width in distances; facet: light on the upper half of each one; firm: strength of its
    outline; dark, shadow: how dark and how wide its shadow on the next ones is; line: width of the outline."""
    # laid on the skin as it is worn, chosen by the place on the shape
    R1, N, R = scatter(half.worn, half.F, spacing, seed=seed, rest=half.V)
    ok = keep(R, N)
    R1, N, R = R1[ok], N[ok], R[ok]
    F = direction(R)
    F = unit(F - N * (F * N).sum(1, keepdims=True))
    s = spacing(R)
    i = np.arange(len(R))
    r1, r2, r3 = (hash01(i, k) for k in (21, 22, 23))
    W = weights(R + F * (s * .5)[:, None])
    b = bold(R) if callable(bold) else np.full(len(R), float(bold))
    hint = hint(R) if callable(hint) else np.full(len(R), float(hint))

    def style(j):
        k = b[j] * (.28 if r3[j] < hint[j] else 1.0)
        return dict(tone=tone + .085 * (r1[j] - .5), tip=.05 + .10 * k, sharp=sharp[0] + sharp[1] * r2[j], ink=firm * k, dark=dark * k, line=line, shadow=min(shadow, .28 * s[j]),
                    melt=(.02, .42), turn=turn, warm=.03, inkc=ink, facet=facet * k)
    Brush(Worn(c), cell).lay(R1, N, F, size[0] * s, size[1] * s, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=seed)
    return len(R)


def fringe(c, half, spacing, direction, smooth, weights, head=None, **look):
    """The last scales before smooth skin or broad plates, painted once more so that they lie over that edge. smooth(P, N): above .5 where no scales grow.
    head: none on the face, where the jaw and its chin have edges of their own."""
    def last(R, N):
        F = direction(R)
        F = unit(F - N * (F * N).sum(1, keepdims=True))
        S, d = np.cross(N, F), spacing(R)[:, None]
        on = lambda a, b=0.0: smooth(R + F * d * a + S * d * b, N) < .5
        return on(0) & on(1.05) & on(.6, .28) & on(.6, -.28) & ~(on(1.9) & on(1.1, .62) & on(1.1, -.62)) & (True if head is None else head.hq(R)[0] < .02)
    lay(c, half, spacing, direction, last, weights, **look)


class Worn:
    """A canvas whose texels lie where the skin is worn (paint.Canvas)."""
    def __init__(self, c):
        self.P, self.N, self.px, self.tone, self.mask = c.P1, c.N1, c.px, c.tone, c.mask


def warts(c, seeds, k, light=.11, dark=.20, ink=DARK, size=.0042):
    """Small round warts as on the cheek of a lizard: a light on each one and a soft line around it. seeds: their places, k: strength at every texel."""
    i = np.flatnonzero(k > .02)
    P = c.P1[i] * [1, 1, 1]
    P[:, 0] = np.abs(P[:, 0])
    d, n = Nearest(seeds).query(P, 2)
    big = size * (.75 + .5 * hash01(n[:, 0], 41))
    e = .5 * (d[:, 1] - d[:, 0])                          # about the metres to the next wart
    c.tone[i] *= (1 + light * k[i] * smoothstep(big, .35 * big, d[:, 0]))[:, None]
    ring = smoothstep(1.35 * big, 1.05 * big, d[:, 0]) * smoothstep(.80 * big, big, d[:, 0]) + smoothstep(.0014, .0003, e) * smoothstep(3.2 * big, 1.6 * big, d[:, 0])
    c.tone[i] *= 1 - (dark * k[i] * np.clip(ring, 0, 1))[:, None] * (1 - np.asarray(ink)) / .6


class Belly:
    """Broad plates on the belly side of a line. Each one lies over the next one towards the tail and has a point in the middle.

    ahead: +1 when the line runs towards the head, -1 towards the tail. wide: half width in degrees around the line, step: length
    of a plate, vee: how far its middle reaches further back than its ends, all as (arc, value) tables; zero: arc of one edge.
    down: +1 when the `up` side of the line looks to the ground; turn: middle of the plates on a leg, in degrees from its `up` side
    outwards (None: they lie across the middle of the body)."""
    def __init__(self, line, ahead, wide, step, vee, zero, down=-1, turn=None):
        self.line, self.ahead, self.down, self.turn = line, ahead, down, turn
        self.wide, self.vee, self.step = (np.array(t, float).T for t in (wide, vee, step))
        a = np.linspace(line.arc[0] - .3, line.arc[-1] + .3, 600)
        s = 1 / np.interp(a, *self.step)
        n = np.concatenate([[0], np.cumsum(.5 * (s[1:] + s[:-1]) * np.diff(a))])
        self.a, self.n = a, (n - np.interp(zero, a, n)) * ahead

    def place(self, P):
        """Across the plate (0 middle, 1 border), its number, place in it (0 free edge, 1 below the next one), its length, metres to the border."""
        a, b, _, R, arc, _ = self.line.local(P)
        t = np.degrees(np.arctan2((np.abs(a) if self.turn is None else a) / R[:, 0], self.down * b / np.where(b >= 0, R[:, 1], R[:, 2])))
        if self.turn is not None:
            t = np.abs(np.mod(t - self.turn + 180, 360) - 180)
        w = np.maximum(np.interp(arc, *self.wide), 1e-3)
        x = t / w
        s = arc - self.ahead * np.interp(arc, *self.vee) * np.clip(x, 0, 1.3) ** 1.25
        n = np.interp(s, self.a, self.n)
        k = np.floor(n)
        return x, k, n - k, np.interp(arc, *self.step), (1 - x) * np.radians(w) * R[:, 0]


def belly(c, B, on, weights=(1.0, 0, 0, 0), tone=.93, ink=(.56, .44, .40), side=(.62, .50, .50), seed=3, fade=None):
    """Draw belly plates where `on` is true; `fade` lets them run out softly. Returns how much of a texel belongs to them."""
    i = np.flatnonzero(on)
    along = B.line.T[B.line.locate(c.P1[i])[0]]
    along = along - c.N1[i] * (along * c.N1[i]).sum(1, keepdims=True)
    along = along / np.maximum(np.linalg.norm(along, axis=1, keepdims=True), 1e-6) * c.px[i][:, None]
    parts = [_belly(c, B, i, c.P1[i] + along * q, along, weights, tone, ink, seed) for q in (-.60, -.20, .20, .60)]      # the mean of four places in every texel: smooth edges
    T, w, near = (np.mean([p[k] for p in parts], 0) for k in range(3))
    if fade is not None:
        w, near = w * fade[i], near * fade[i]
    c.tone[i] = c.tone[i] * (1 - w[:, None]) + T * w[:, None]
    c.mask[i] = c.mask[i] * (1 - w[:, None]) + np.asarray(weights, float) * w[:, None]
    full = np.zeros(len(on))
    full[i] = near * (1 - w) * .35                       # shade on the scales beside the plates
    c.draw(full, side)
    full[i] = w
    return full


def _belly(c, B, i, P, along, weights, tone, ink, seed):
    """Shades of the plates at the places P of the texels i, how much of a texel is plate, and how near the plates are."""
    x, k, f, step, rim = B.place(P)
    r = hash01(k, seed)
    # where the skin folds, as below the jaw, the plates would be squeezed to thin lines: there it stays plain
    _, k2, f2, _, _ = B.place(P + .003 * along / np.maximum(np.linalg.norm(along, axis=1, keepdims=True), 1e-6))
    flat = smoothstep(.40, .70, .003 / np.maximum(np.abs(k2 + f2 - k - f), 1e-6) / step) * c.flat[i]
    rim = rim - .010 * np.abs(2 * f - 1) ** 4            # the ends of a plate are rounded
    px = np.maximum(c.px[i], .0012)
    w = smoothstep(-px, px, rim)
    m = f * step                                         # metres from the free edge
    T = tone * (1 + .035 * (r - .5))
    T = T * (1 + .075 * smoothstep(.55, .02, f)) * (1 - .10 * smoothstep(.45, 1.0, f))
    T = T * (1 - .10 * smoothstep(.55, 1.0, x))
    T = T * (1 + .05 * smoothstep(.0085, .0045, m) * smoothstep(.0018, .0040, m))
    T = T * (1 - .035 * smoothstep(.55, .9, np.abs(np.mod(x * 7 + 3 * r, 1) - .5) * 2) * smoothstep(.1, .5, f))
    T = T[:, None] * (1 - (smoothstep(.016, .001, step - m) * .42 * flat)[:, None] * np.array([.90, 1.0, 1.0]))      # shade of the plate before it
    soft = lambda a, b: (np.maximum(a, 3.0 * px), np.maximum(b, 1.2 * px))               # a line is never thinner than the texture can show
    line = np.maximum(smoothstep(*soft(.0030, .0010), np.minimum(m, (step - m) * 1.6)) * .85 * flat, smoothstep(*soft(.0042, .0014), rim) * .75)
    return T * (1 - line[:, None] * (1 - np.asarray(ink))), w, smoothstep(-.012, -.001, rim)


def face(c, eye, r_eye, gaze, up, near, rim=(.24, .15, .17), shade=(.50, .36, .38), wide=(1.24, 1.06), dark=.80):
    """Dark rim around the eye and the shade below the brow."""
    e = c.P - eye
    along = e @ gaze
    r = np.sqrt(np.maximum((e * e).sum(1) - along ** 2, 0)) / r_eye
    h = e @ up / r_eye
    c.draw(np.where(near, smoothstep(1.55, 1.05, r) * smoothstep(-.2, .7, h), 0) * .45, shade)
    c.draw(np.where(near, smoothstep(*wide, r), 0) * dark, rim)


# ---------------------------------------------------------------- textures of the hard parts
def _box(res, b):
    v, u = (np.indices((res, res)) + .5) / res
    x, y = (u - b[0]) / (b[2] - b[0]), (v - b[1]) / (b[3] - b[1])
    return (x > -.06) & (x < 1.06) & (y > -.02) & (y < 1.02), np.clip(x, 0, 1), np.clip(y, 0, 1)


def grown(x, y, lines, fibres=60.0):
    """Shade of a horny plate that has grown line by line: fine steps parallel to its rear edge (where along it, how deep) and hair-thin fibres towards it."""
    T = 1 - .035 * smoothstep(.60, .95, .5 + .5 * np.sin(x * fibres + 2.0 * np.sin(y * 6))) * smoothstep(.15, .45, y)
    for at, k in lines:
        e = y - at - .012 * np.sin(7 * x + 9 * at)
        T = T * (1 - .15 * k * smoothstep(.017, .004, np.abs(e))) * (1 + .05 * k * np.exp(-((e - .026) / .016) ** 2))
    return T


def brow_plate(x, y, low, dark, ink=(.42, .30, .28), light=(1.0, 1.0, 1.0)):
    """One plate of the brow: x from its upper edge over the ridge (.5) to its lower edge, y from its front, which lies in the shade of the plate before it, to
    its rear edge. The light half runs out into the point above, the shaded one follows the lower edge; an ink line goes around it."""
    low, dark, ink, light = (np.asarray(k, float) for k in (low, dark, ink, light))
    L = lambda A, B, k: A + (B - A) * k[..., None]
    at = .56 - .10 * smoothstep(.35, 1.0, y) + .03 * np.sin(5 * y)               # where light meets shade
    H = L(np.ones(x.shape + (3,)) * low, light * .955, smoothstep(at + .10, at - .05, x))
    H = L(H, light, smoothstep(.40, .10, x) * smoothstep(.25, .8, y) * .9)
    H = H * (1 + .06 * np.exp(-((x - at + .10) / .05) ** 2) * smoothstep(.1, .5, y))[..., None]
    H = L(H, dark, smoothstep(.30, .04, y) * .62)
    H = L(H, low * .86, smoothstep(.80, 1.0, x) * .6)
    H = L(H, np.minimum(H * 1.08, 1), smoothstep(.84, .90, y) * smoothstep(.965, .945, y))
    H = H * grown(x, y, ((.44, .6), (.60, .8), (.75, 1.0)))[..., None]
    line = np.max([smoothstep(.962, .978, y), smoothstep(.030, .014, x) * .8, smoothstep(.962, .982, x)], 0)
    return L(H, ink, .88 * line)


def horn_sheet(horn, plate, claw_, res=1024, rings=13, root=(.66, .52, .50), tip=(1.0, .97, .90), claw_tip=(.60, .52, .50), line=(.50, .37, .32), dark=(.60, .45, .41), wave=.22, firm=.72, band=None, low=(.66, .55, .50), brow=None, jaw=None):
    """Mask and shading for horns, plates and claws, whose boxes lie in the right half. x runs around a piece, y from its root to its tip. On horns and
    plates x is the height: the lit half above the ridge at x = .5, the shaded one (`low`) below it. band: plates of the brow, whose upper edge has x = 0.
    line: rings of the horns; dark: roots of plates and claws. brow: its shade and its roots, where the brow has the second colour of the sheet for itself.
    jaw: box of the spikes on the jaw and their own colours at the root and at the point."""
    A, T = np.zeros((res, res, 4)), np.full((res, res, 3), .92)
    A[..., 1], A[..., 3] = 1, 1
    mix = lambda T, k, c: T * (1 - k[..., None]) + np.asarray(c, float) * k[..., None]
    low, root_ = np.asarray(low, float), dark
    # horn: a few rings that bulge towards the tip and stand closer there, long streaks, light above the ridge and shade below it
    on, x, y = _box(res, horn)
    q = 1 - (1 - y) ** 1.35
    bow = .34 * (2 * x - 1) ** 2
    n = q * rings - bow + wave * .4 * np.sin(5 * x + 1)
    f, k, fade = np.mod(n, 1), np.floor(n), smoothstep(1.0, .72, y)
    up = smoothstep(.485, .515, x)[..., None]
    H = np.array(root) * (1 - smoothstep(-.05, .50, y))[..., None] + np.array(tip) * smoothstep(-.05, .50, y)[..., None]
    streak = .5 + .5 * np.sin(x * 46 + 3 * np.sin(y * 7) + 1.9 * k) * np.sin(x * 23 + 5 * y + 2.7 * k)
    H = H * (up + low * (1 - up)) * (1 - .040 * smoothstep(.45, .95, streak) * smoothstep(1.0, .7, y))[..., None]
    H = H * (1 + (.05 * smoothstep(.02, .30, f) * smoothstep(.75, .30, f) - .13 * smoothstep(.62, 1.0, f)) * fade)[..., None]          # every ring overhangs the next one
    H = H * (1 + .10 * np.exp(-((x - .555) / .030) ** 2) * fade)[..., None]                                   # light along the ridge
    H = mix(H, firm * fade * smoothstep(.0, .02, y) * np.maximum(smoothstep(.070, .015, f), smoothstep(.965, 1.0, f)), line)
    T = np.where(on[..., None], H, T)
    # plates and short spikes: the two halves of a ridge, a dark root, a light point
    on, x, y = _box(res, plate)
    up = smoothstep(.48, .52, x)[..., None]
    H = (.97 * up + low * (1 - up)) * (1 - .018 * smoothstep(.5, .95, .5 + .5 * np.sin(x * 25 + 1.6 * np.sin(y * 5))) * smoothstep(1, .5, y))[..., None]
    H = H * (1 + .06 * np.exp(-((x - .56) / .035) ** 2))[..., None]
    H = mix(H, smoothstep(.36, .0, y) * .55, dark)
    H = mix(H, smoothstep(.62, 1.0, y) * .45, [1.0, .99, .94])
    T = np.where(on[..., None], H, T)
    if band is not None:
        on, x, y = _box(res, band)
        T = np.where(on[..., None], brow_plate(x, y, *((low, dark) if brow is None else brow)), T)
    if jaw is not None:
        on, x, y = _box(res, jaw[0])
        up, k = smoothstep(.46, .54, x)[..., None], smoothstep(.12, .80, y)[..., None]
        H = (np.asarray(jaw[1], float) * (1 - k) + np.asarray(jaw[2], float) * k) * (up + (.5 + .5 * low) * (1 - up)) * (1 + .05 * np.exp(-((x - .57) / .05) ** 2))[..., None]
        T = np.where(on[..., None], H, T)
    # claws: pale at the root, darker towards the point, a soft light along the back
    on, x, y = _box(res, claw_)
    H = (.90 + .10 * np.exp(-((x - .5) / .22) ** 2))[..., None] * (np.array([1, .98, .95]) * (1 - smoothstep(.30, 1.0, y))[..., None] + np.array(claw_tip) * smoothstep(.30, 1.0, y)[..., None])
    H = mix(H, smoothstep(.16, .0, y) * .70, root_)
    H = H * (1 - .06 * smoothstep(.55, .95, np.abs(np.mod(y * 6, 1) - .5) * 2) * smoothstep(.7, .3, y))[..., None]
    T = np.where(on[..., None], H, T)
    A[on if brow is None else ~_box(res, band)[0]] = [1, 0, 0, 1]
    if jaw is not None:
        A[_box(res, jaw[0])[0]] = [0, 0, 0, 1]
    for M in (A, T):                                     # the pieces of the -X side use the other half of the sheet
        M[:, :res // 2] = M[:, ::-1][:, :res // 2]
    return np.round(A * 255).astype(np.uint8), np.round(np.clip(T, 0, 1) * 255).astype(np.uint8)


def spike_sheet(spike, fin=None, rays=None, res=1024, centre=.62, scale=1.25, root=.03, length=.94, tile=None, arrow=False):
    """Shading of dorsal spikes (box `spike`), of broad back plates (`tile`) and of the fin behind the cheek (`fin`: its left border in u; `rays`: angle and length of its spines and notches); multiplied with the two colours of the mane."""
    v, u = (np.indices((res, res)) + .5) / res
    T = np.full((res, res, 3), .92)
    mix = lambda T, k, c: T * (1 - k[..., None]) + np.asarray(c, float) * k[..., None]
    on, x, y = _box(res, spike)
    keel = np.exp(-((np.mod(x * 2, 1) - .5) / .15) ** 2)
    H = (.86 + .12 * keel)[..., None] * np.ones(3)
    H = mix(H, smoothstep(.34, .02, y) * .60, [.60, .44, .42])
    H = mix(H, smoothstep(.65, 1.0, y) * .6, [1.0, .99, .95])
    if arrow:                                            # the arrow at the end of a tail lies there instead: ridges at .05 and .5, a valley at .25, all of which meet at the point
        t = np.clip((y - .552) / .448, 0, .999)
        a, w = (x - .5 * t) / (1 - t), .034 * (1 - .45 * y) / (1 - .8 * t)
        way = lambda c, y0, y1: smoothstep(w, .35 * w, np.abs(a - c)) * smoothstep(y0 - .05, y0 + .03, y) * smoothstep(y1, y1 - .16, y)
        H = (.80 + .16 * smoothstep(.10, .02, np.minimum(np.abs(a - .05), np.abs(a - .5))))[..., None] * np.ones(3)
        H = mix(H, smoothstep(.26, .06, y) * .50, [.46, .46, .54])
        H = mix(H, np.maximum(way(.25, .10, 1.02), .8 * np.maximum(way(.145, .16, .60), way(.375, .12, .50))) * .72, [.24, .24, .34])
        H = mix(H, smoothstep(.70, 1.0, y) * .30, [1.0, 1.0, 1.0])
    T = np.where(on[..., None], H, T)
    if tile is not None:                                 # back plate: in the shade of the plate before it, a soft light on its ridge, a light edge behind
        on, x, y = _box(res, tile)
        a = np.abs(2 * x - 1)
        H = (.90 - .12 * smoothstep(.05, .45, a) + .12 * smoothstep(.48, .57, a) - .12 * smoothstep(.66, 1.0, a) + .10 * np.exp(-(a / .050) ** 2))[..., None] * np.ones(3)
        H = mix(H, smoothstep(.66, .10, y) * .66, [.50, .50, .55])
        H = mix(H, smoothstep(.034, .012, np.abs(a - .50)) * .40, [.42, .42, .48])
        H = mix(H, smoothstep(.70, .93, y) * smoothstep(1.02, .5, a) * .50, [1.0, 1.0, 1.0])
        H = H * grown(x, y, ((.52, .6), (.66, .9), (.79, 1.0)), 90.0)[..., None]
        H = mix(H, smoothstep(.955, .99, y) * .50, [.55, .52, .56])
        H = mix(H, smoothstep(.055, .045, y), [.66, .68, .74])                                   # the hollow side, in the shade
        T = np.where(on[..., None], H, T)
    if fin is None:
        return np.dstack([np.round(np.clip(T, 0, 1) * 255).astype(np.uint8), np.full((res, res, 1), 255, np.uint8)])
    # the fin in polar coordinates around its root
    p, q = (u - centre) / scale, (v - root) / length * (max(r[1] for r in rays) + .010)
    l, a = np.hypot(p, q), np.degrees(np.arctan2(p, q))
    on = u > fin
    H = np.full((res, res, 3), .93)
    g = np.array([r[0] for r in rays if r[1] > .15] + [rays[0][0], rays[-1][0]], float)
    near = np.min(np.abs(a[..., None] - g), -1) * np.pi / 180 * l
    H = H * (1 - .16 * smoothstep(.030, .006, near))[..., None]
    H = mix(H, smoothstep(.0050, .0022, near) * .55, [1.0, .97, .90])                                     # the spines
    H = mix(H, np.exp(-((near - .0062) / .0018) ** 2) * .50, [.55, .42, .38])
    H = H * (1 - .07 * smoothstep(.5, .95, np.abs(np.mod(a / 5.5, 1) - .5) * 2) * smoothstep(.02, .10, l))[..., None]
    H = mix(H, smoothstep(.085, .02, l) * .55, [.66, .46, .44])
    T = np.where(on[..., None], H, T)
    return np.dstack([np.round(np.clip(T, 0, 1) * 255).astype(np.uint8), np.full((res, res, 1), 255, np.uint8)])
