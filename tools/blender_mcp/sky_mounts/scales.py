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


def lay(c, half, spacing, direction, keep, weights, seed=4, hint=.34, tone=.88, bold=1.0, ink=DARK, cell=.022, sharp=(2.3, .8), size=(1.95, 1.36), turn=8, facet=0.0):
    """Scales all over the skin. spacing(P): their distance; weights(P): colour zones; keep(P, N): where they grow;
    hint: part of them that is hardly drawn; bold(P) or a number: strength of the drawing; sharp: 1 = lozenges with straight sides,
    2 and more = round ends; size: length and width in distances; facet: light on the upper half of each one."""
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
        return dict(tone=tone + .085 * (r1[j] - .5), tip=.05 + .10 * k, sharp=sharp[0] + sharp[1] * r2[j], ink=.62 * k, dark=.34 * k, line=.0026, shadow=min(.012, .28 * s[j]),
                    melt=(.02, .42), turn=turn, warm=.03, inkc=ink, facet=facet * k)
    Brush(Worn(c), cell).lay(R1, N, F, size[0] * s, size[1] * s, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=seed)
    return len(R)


class Worn:
    """A canvas whose texels lie where the skin is worn (paint.Canvas)."""
    def __init__(self, c):
        self.P, self.N, self.px, self.tone, self.mask = c.P1, c.N1, c.px, c.tone, c.mask


def shields(c, seeds, inside, near, weights=None, tone=.90, vary=.09, ink=DARK, line=.0021, bold=.70, round_=.10, up=(0, 0, 1.0), rim=None):
    """Angular plates as on the head of a lizard: a texel belongs to the nearest of the places `seeds`, and a fine line runs where two of
    them meet. inside: which places are plates, the others only bound them; near: texels to look at; weights: colour zones of each plate;
    vary: how different their tones are; round_: light on the upper rim of a plate, shade at the lower one; rim: metres to a border that cuts all of them."""
    i = np.flatnonzero(near if rim is None else near & (rim > 0))
    P = c.P[i] * [1, 1, 1]
    P[:, 0] = np.abs(P[:, 0])
    d, k = Nearest(seeds).query(P, 4)
    on = inside[k[:, 0]]
    i, d, k = i[on], d[on], k[on]
    way = seeds[k[:, 1:]] - seeds[k[:, :1]]
    gap = np.linalg.norm(way, axis=2)
    e = (d[:, 1:] ** 2 - d[:, :1] ** 2) / (2 * gap)                        # metres to the plates beside it
    r = hash01(k[:, 0], 31), hash01(k[:, 0], 32)
    n, a = e.argmin(1), np.arange(len(i))
    e, h = e[a, n], ((way / gap[..., None]) @ np.asarray(up, float))[a, n]
    e = e if rim is None else np.minimum(e, rim[i])
    T = tone * (1 + vary * (r[0] - .5)) * (1 + round_ * h * smoothstep(.0085, .0020, e)) * (1 + .035 * smoothstep(.004, .012, e))
    T = T[:, None] * (1 + .03 * (r[1] - .5)[:, None] * np.array([.3, -.6, -1.4]))
    soft = np.maximum(line, 2.2 * c.px[i])
    c.tone[i] = T * (1 - (smoothstep(soft, .25 * soft, e) * bold * (.35 + .65 * c.flat[i]))[:, None] * (1 - np.asarray(ink)))
    if weights is not None:
        c.mask[i] = weights[k[:, 0]]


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


def spread(half, spacing, fixed, region, seed=7, rounds=5):
    """Places of plates all over a region of the skin: some are given, the others spread out evenly between them."""
    R, _ = scatter(half.V, half.F, lambda P: np.full(len(P), .012), seed=seed, pool=6)              # samples of the skin
    R = R[region(R)]
    Q, _ = scatter(half.V, half.F, lambda P: np.full(len(P), spacing), seed=seed)
    Q = Q[region(Q)]
    Q = Q[Nearest(fixed).query(Q)[0] > .80 * spacing]
    for _ in range(rounds):
        k = Nearest(np.vstack([fixed, Q])).query(R)[1]
        n = np.bincount(k, minlength=len(fixed) + len(Q))[len(fixed):]
        m = np.stack([np.bincount(k, R[:, j], len(fixed) + len(Q)) for j in range(3)], 1)[len(fixed):]
        Q = np.where(n[:, None] > 0, m / np.maximum(n, 1)[:, None], Q)
    return np.vstack([fixed, Q])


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


def belly(c, B, on, weights=(1.0, 0, 0, 0), tone=.93, ink=(.56, .44, .40), side=(.62, .50, .50), seed=3):
    """Draw belly plates where `on` is true. Returns how much of a texel belongs to them."""
    i = np.flatnonzero(on)
    x, k, f, step, rim = B.place(c.P1[i])
    r = hash01(k, seed)
    # where the skin folds, as below the jaw, the plates would be squeezed to thin lines: there it stays plain
    T = B.line.T[B.line.locate(c.P1[i])[0]]
    T = T - c.N1[i] * (T * c.N1[i]).sum(1, keepdims=True)
    _, k2, f2, _, _ = B.place(c.P1[i] + .003 * T / np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-6))
    flat = smoothstep(.40, .70, .003 / np.maximum(np.abs(k2 + f2 - k - f), 1e-6) / step) * c.flat[i]
    rim = rim - .010 * np.abs(2 * f - 1) ** 4            # the ends of a plate are rounded
    px = np.maximum(np.broadcast_to(c.px, on.shape)[i], .0012)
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
    T = T * (1 - line[:, None] * (1 - np.asarray(ink)))
    c.tone[i] = c.tone[i] * (1 - w[:, None]) + T * w[:, None]
    c.mask[i] = c.mask[i] * (1 - w[:, None]) + np.asarray(weights, float) * w[:, None]
    full = np.zeros(len(on))
    full[i] = smoothstep(-.012, -.001, rim) * (1 - w) * .35       # shade on the scales beside the plates
    c.draw(full, side)
    full[i] = w
    return full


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


def horn_sheet(horn, plate, claw_, res=1024, rings=13, root=(.66, .52, .50), tip=(1.0, .97, .90), claw_tip=(.60, .52, .50), line=(.50, .37, .32), dark=(.60, .45, .41), wave=.22, firm=.72):
    """Mask and shading for horns, plates and claws, whose boxes lie in the right half. x runs around a piece, y from its root to its tip. line: rings of the horns; dark: roots of plates and claws."""
    A, T = np.zeros((res, res, 4)), np.full((res, res, 3), .92)
    A[..., 1], A[..., 3] = 1, 1
    mix = lambda T, k, c: T * (1 - k[..., None]) + np.asarray(c, float) * k[..., None]
    # horn: rings that stand closer towards the tip, a light along the upper side
    on, x, y = _box(res, horn)
    q = 1 - (1 - y) ** 1.35
    n = q * rings + wave * (np.sin(2 * np.pi * x) + .36 * np.sin(6 * np.pi * x + 1))
    f, fade = np.mod(n, 1), smoothstep(1.0, .70, y)
    t = .90 + .10 * smoothstep(.0, .35, f) * smoothstep(1.0, .55, f) * fade
    H = t[..., None] * (np.array(root) * (1 - smoothstep(-.05, .55, y))[..., None] + np.array(tip) * smoothstep(-.05, .55, y)[..., None])
    H = mix(H, firm * fade * np.maximum(smoothstep(.13, .02, f), smoothstep(.93, 1.0, f)) * (.75 + .25 * np.sin(2 * np.pi * x)), line)
    H = H * (1 - .07 * smoothstep(.6, .95, np.abs(np.mod(x * 9 + .3 * np.sin(y * 14), 1) - .5) * 2))[..., None]        # fine grain along the horn
    T = np.where(on[..., None], H, T)
    # plates and short spikes: lighter keel in the middle, dark root and rim
    on, x, y = _box(res, plate)
    keel = np.exp(-((np.mod(x * 2, 1) - .5) / .16) ** 2)
    H = (.88 + .10 * keel * smoothstep(.05, .4, y) - .06 * smoothstep(.35, .0, y))[..., None] * np.ones(3)
    H = mix(H, smoothstep(.42, .0, y) * .62, dark)
    H = H * (1 - .08 * smoothstep(.5, .95, np.abs(np.mod(y * 5 + .25 * np.sin(np.pi * 2 * x), 1) - .5) * 2) * smoothstep(1, .6, y))[..., None]
    H = mix(H, smoothstep(.62, 1.0, y) * .55, [1.0, .99, .94])
    T = np.where(on[..., None], H, T)
    # claws: pale at the root, darker towards the point, a soft light along the back
    on, x, y = _box(res, claw_)
    H = (.90 + .10 * np.exp(-((x - .5) / .22) ** 2))[..., None] * (np.array([1, .98, .95]) * (1 - smoothstep(.30, 1.0, y))[..., None] + np.array(claw_tip) * smoothstep(.30, 1.0, y)[..., None])
    H = mix(H, smoothstep(.16, .0, y) * .70, dark)
    H = H * (1 - .06 * smoothstep(.55, .95, np.abs(np.mod(y * 6, 1) - .5) * 2) * smoothstep(.7, .3, y))[..., None]
    T = np.where(on[..., None], H, T)
    A[on] = [1, 0, 0, 1]
    for M in (A, T):                                     # the pieces of the -X side use the other half of the sheet
        M[:, :res // 2] = M[:, ::-1][:, :res // 2]
    return np.round(A * 255).astype(np.uint8), np.round(np.clip(T, 0, 1) * 255).astype(np.uint8)


def spike_sheet(spike, fin=None, rays=None, res=1024, centre=.62, scale=1.25, root=.03, length=.94):
    """Shading of dorsal spikes (box `spike`) and of the fin behind the cheek (`fin`: its left border in u; `rays`: angle and length of its spines and notches); multiplied with the two colours of the mane."""
    v, u = (np.indices((res, res)) + .5) / res
    T = np.full((res, res, 3), .92)
    mix = lambda T, k, c: T * (1 - k[..., None]) + np.asarray(c, float) * k[..., None]
    on, x, y = _box(res, spike)
    keel = np.exp(-((np.mod(x * 2, 1) - .5) / .15) ** 2)
    H = (.86 + .12 * keel)[..., None] * np.ones(3)
    H = mix(H, smoothstep(.34, .02, y) * .60, [.60, .44, .42])
    H = mix(H, .5 * smoothstep(.10, .02, np.abs(np.mod(y * 4.2 + .5 * np.abs(np.mod(x * 2, 1) - .5), 1) - .5)) * smoothstep(.9, .5, y), [.72, .58, .54])
    H = mix(H, smoothstep(.65, 1.0, y) * .6, [1.0, .99, .95])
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
