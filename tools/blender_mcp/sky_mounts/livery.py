"""Painting of the winged horses: coat with small feathers at the shoulder, hooves, fetlock wings and worked gold.

Zones and light of the coat are the drawing of the ground mounts (`ground_coat.paint`). A colour map of their own adds
what the horses there don't have: the plumage that leads from the shoulder onto the wing.
"""
import contextlib
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import ground_coat as gc
import ground_tack_paint as gp
from . import paint, saddlery
from .batwing import noise
from .mantle import Mantle
from .shapes import unit
from .surface import Nearest
from .uvpaint import smoothstep, hash01

LINE, SOFT = np.array([.66, .63, .68]), np.array([.87, .86, .92])       # drawn line and soft shade on white
HOLLOW = np.array([.75, .72, .80])                # brushed shade of the coat
# ---------------------------------------------------------------- coat
@contextlib.contextmanager
def caught(pictures):
    """`ground_coat` writes its pictures into the list instead of into files."""
    kept, gc.write_png = gc.write_png, lambda path, a: pictures.append(np.asarray(a))
    try:
        yield
    finally:
        gc.write_png = kept


@contextlib.contextmanager
def calmer(share=.45):
    """The drawn lines of the muscles, which look like cracks on a white coat, at this share of their strength; those of the head stay,
    except the line from the eye to the nose, which looks like the track of a tear from the front. Nothing is drawn on the shoulder under the wing,
    where only loose ends of the strokes would show."""
    def under(view, line):
        return view == 'side' and all(425 < x < 500 and y < 470 for x, y in line)

    def strength(view, line):
        if under(view, line) or view == 'front' and max(p[1] for p in line) < 330:
            return 0.0
        return 1.0 if view == 'side' and min(p[0] for p in line) < 382 else share

    kept = gc.INK, gc.SHADE
    gc.INK = {view: tuple((q[0], q[1] * strength(view, q[2:]), *q[2:]) for q in lines) for view, lines in kept[0].items()}
    gc.SHADE = {view: tuple(q for q in areas if not under(view, q[2:])) for view, areas in kept[1].items()}
    try:
        yield
    finally:
        gc.INK, gc.SHADE = kept


def layout(paper, part):
    """Places on the texture, (faces, 3, 2), v upwards."""
    return gc.pack(gc.islands(paper, gc.unwrap(paper, part), part))


def coat(h, res=2048, body=None, wings=None):
    """Zones, light and colour map of the horse `h`. body(canvas, h): what this mount adds to the colour map; wings: painting of the wings, whose first
    feathers stand on the skin around their roots."""
    pictures = []
    with caught(pictures), calmer():
        gc.paint('mount_unicorn', h.t, h.paper, h.uv, h.regions, 'mask', 'ilm')
    F = np.array(h.t.faces)
    V, S = np.array(h.t.co), h.shape
    N = np.zeros_like(V)
    for f in F:
        n = np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]])
        for v in f:
            N[v] += n
    N = unit(N)
    uv = np.stack([1 - h.uv[..., 0], 1 - h.uv[..., 1]], -1).reshape(-1, 2)      # this canvas has the +X side on the right and v downwards
    c = paint.Canvas(uv, np.arange(3 * len(F)).reshape(-1, 3), V[F].reshape(-1, 3), N[F].reshape(-1, 3), res)
    c.tone[:] = 1.0
    hollows(c, V, F, N)
    if body:
        body(c, h)
    h.wing.skin = c.P, c.tone.copy()                          # the feathers of the wing begin on the coat
    if wings and 'mantle' in wings:
        side = np.where(c.P[:, :1] < 0, -1.0, 1.0) * [1, 0, 0] + [0, 1, 1]
        h.wing.mantle = Mantle(h.wing, c.P * side, c.N * side, **wings['mantle'])
        h.wing.mantle.on_skin(c, wings['white'])
    calm_nose(h.t.head, c, pictures[1])
    return dict(body_mask=pictures[0], ilm_rgba=pictures[1], body_detail=c.images()[2])


def calm_nose(head, c, light, share=.96):
    """Takes the light from the raised rim around the nostril, which shines like a white ring on a white coat."""
    centre, up, back, out, size = head.nose
    side = np.array([np.sign(centre[0]) or 1.0, 1, 1])
    a, b, d = ((c.P * side - centre) @ q / size for q in (up, back, out))
    r = np.hypot(a / 6.1, (b - .012 * a * a) / 3.7)
    ring = np.zeros((c.res, c.res), np.float32)
    ring[c.has] = smoothstep(-5, -2.5, d) * smoothstep(1.0, 1.06, r) * smoothstep(1.95, 1.70, r)
    n = c.res // light.shape[0]
    ring = ring.reshape(light.shape[0], n, light.shape[1], n).mean((1, 3))
    ring = np.maximum(ring, ring[:, ::-1])
    g = light[..., 1].astype(np.float32)
    light[..., 1] = np.round(g - share * ring * np.maximum(g - 128, 0)).astype(light.dtype)


def hollows(c, V, F, N, reach=.45, rays=72):
    """Soft shade where the body hides itself from the sky and on what looks down, in brush strokes along the hair."""
    side = np.array([-1.0, 1, 1])
    both = BVHTree.FromPolygons([tuple(p) for p in np.vstack([V, V * side])], F.tolist() + (F[:, ::-1] + len(V)).tolist())
    i = np.arange(rays) + .5
    turn, z = np.pi * (1 + 5 ** .5) * i, np.sqrt(1 - i / rays)                       # evenly spread, more of them straight up
    dome = np.stack([np.cos(turn) * np.sqrt(1 - z * z), np.sin(turn) * np.sqrt(1 - z * z), z], 1)
    shut = np.zeros(len(V))
    for v, n in enumerate(N):
        a = unit(np.cross(n, (0, 0, 1) if abs(n[2]) < .9 else (0, 1, 0)))
        for d in dome @ np.array([a, np.cross(n, a), n]):
            shut[v] += both.ray_cast(Vector(V[v] + n * .006), Vector(d), reach)[0] is not None
    shut /= rays
    d, near = Nearest(V).query(c.P[c.sub], 8)
    w = np.exp(-(d / .045) ** 2) * np.maximum(np.einsum('ijk,ik->ij', N[near], c.N[c.sub]), .05) + 1e-9
    shut = ((shut[near] * w).sum(1) / w.sum(1))[c.rep]
    brush = noise(c.P[:, 2] * 9 + c.P[:, 1] * 5, c.P[:, 1] * 34 - c.P[:, 2] * 7, 5) - .5
    k = 1.15 * smoothstep(.10, .62, shut + .10 * brush) + .42 * smoothstep(-.15, -.95, c.N[:, 2] + .25 * brush)
    c.draw(.85 * np.clip(k, 0, 1), HOLLOW)


# ---------------------------------------------------------------- hooves, fetlock wings, horn
FEATHERS = (((1.7, 1.7), (9.2, 5.0), 2.5, .10), ((1.4, 2.3), (9.3, 8.3), 2.7, .14), ((1.0, 2.9), (8.2, 11.8), 2.9, .14), ((.5, 3.2), (5.9, 14.8), 3.2, .10))      # root, tip, width, bend; cm behind and above the disc
LEAF = ((-1.9, .2), (-1.7, 2.6), (-.8, 6.0), (.7, 8.7), (2.4, 11.0), (2.0, 8.2), (1.5, 5.4), (1.2, 2.6), (1.0, .4))      # the gold along the front edge


def accents(cells, horn=False, res=1024, rims=None):
    """Colours (R hooves, G gold) and drawn tone of the hard parts. `cells` as in `equine.CELLS`; rims: where the coat ends on each hoof, whose
    hair hangs over its edge there."""
    v, u = (np.indices((res, res)) + .5) / res
    A, T = np.zeros((res, res, 4)), np.ones((res, res, 3))
    A[..., 3] = 1
    A[..., 0] = 1

    def into(k, colour):
        k = np.clip(k, 0, 1)[..., None]
        T[:] = T * (1 - k) + np.asarray(colour, float) * k

    # hooves: upright strokes, darker below the coat and at the heel, worn at the edge
    u0, v0, u1, v1 = cells['hoof']
    x, y = (u - u0) / (u1 - u0), (v1 - v) / (v1 - v0) * 2      # the hoof of the foreleg, then the one of the hind leg
    part = np.clip(np.floor(y), 0, 1)
    y = (y - part - .04) / .92
    tone = np.full(x.shape, .94)
    for foot in (0, 1):
        for i in range(17):                                       # fine lines side by side, some of them short
            r = [hash01(i, 5 + foot, k) for k in range(4)]
            on = (part == foot) * smoothstep(.55 * r[3] - .12, .55 * r[3], y) * smoothstep(1.02, .75, y) * smoothstep(.80, .66, x)
            tone -= on * (.07 + .13 * r[1]) * np.exp(-((x - (i + .2 + .6 * r[0]) / 17) / (.004 + .007 * r[2])) ** 2)
    tone += .12 * np.exp(-((x - .70) / .055) ** 2) * smoothstep(.05, .3, y) * smoothstep(1, .7, y)
    tone *= 1 - .22 * smoothstep(.35, .05, x)
    tone *= 1 - .40 * smoothstep(.84, 1.0, y)
    tone += .08 * smoothstep(.09, .02, y)
    foot = (u < u1 + .01) & (v < v1 + .01)
    T[foot] = np.clip(tone, .25, 1)[foot][:, None] * (np.array([1, .985, .97]) if not horn else 1)
    if rims:
        hang = np.full(x.shape, -1.0)                             # hair of the coat over the hoof: positive on the hair, in shares of its height
        for k, name in enumerate(('front', 'rear')):
            edge = np.interp(x, *rims[name]) - y                  # how far below the coat
            h = .12 - edge
            for i in range(38):
                r = [hash01(i, 31 + k, j) for j in range(3)]
                at, wide, long = (i + .25 + .5 * r[0]) / 38, .020 + .012 * r[1], .20 + .17 * r[2]
                h = np.maximum(h, long * (1 - np.abs(x - at + .10 * np.clip(edge, 0, 1)) / wide) - edge)
            hang = np.where(part == k, h, hang)
        on = foot * smoothstep(-.004, .010, hang)
        T[:] = T * (1 - .26 * (foot * smoothstep(-.075, -.004, hang) * (1 - on))[..., None])      # its shade on the hoof
        hair = np.array([.95, .94, 1.0]) * (1 - .14 * smoothstep(.09, .0, hang))[..., None]
        T[:] = T * (1 - on[..., None]) + hair * on[..., None]
        A[..., 0] *= 1 - on
    # the sole from below, toe at the top: the wall around it, the sunken sole, and the frog with its cleft
    u0, v0, u1, v1 = cells['sole']
    x, y = (u - u0) / (u1 - u0) * 2 - 1, (v1 - v) / (v1 - v0) * 2 - 1
    on = (np.abs(x) < 1.08) & (np.abs(y) < 1.08)
    r = np.hypot(x, y)
    frog = np.interp(y, (-1.1, -.72, .10, .24), (.50, .42, .07, 0)) - np.abs(x)          # positive on it
    tone = np.where(r > .80, .90 - .10 * smoothstep(.92, 1.0, r), .66 - .10 * smoothstep(.75, .25, r))
    tone = np.where(frog > 0, .80 - .12 * smoothstep(.16, .0, frog), tone)
    tone = tone * (1 - .46 * np.maximum(smoothstep(.045, .015, np.abs(r - .80)) * (frog < .02), smoothstep(.045, .015, np.abs(frog)) * (y < .22)))
    tone = tone * (1 - .50 * smoothstep(.055, .020, np.abs(x)) * smoothstep(-.10, -.30, y))
    T[on], A[on] = tone[on][:, None] * np.array([1, .985, .97]), (1, 0, 0, 1)
    # fetlock wings
    u0, v0, u1, v1 = cells['fan']
    b, h = ((u - u0) / (u1 - u0) * .112 - .017) * 100, ((v1 - v) / (v1 - v0) * .152 - .002) * 100
    fan = (u > u0 - .012) & (v < v1 + .02)
    A[fan, :3] = 0
    T[fan] = SOFT
    for i, (root, tip, wide, bend) in enumerate(FEATHERS):
        root, tip = np.array(root), np.array(tip)
        l = np.linalg.norm(tip - root)
        e = (tip - root) / l
        t, a = ((b - root[0]) * e[0] + (h - root[1]) * e[1]) / l, (b - root[0]) * e[1] - (h - root[1]) * e[0]
        a = a + bend * l * 4 * t * (1 - t) * .5
        hw = np.interp(t, (0, .25, .55, .80, .94, 1), (.55, .92, 1, .72, .34, 0)) * wide * .5
        rim = np.where((t > 0) & (t < 1), hw - np.abs(a), -9)
        on = fan * smoothstep(0, .04, rim)
        shadow = fan * smoothstep(-.55, 0, rim) * (rim <= 0) * smoothstep(.1, .4, t) * smoothstep(1.02, .95, t)
        T *= 1 - (.35 * shadow)[..., None] * (1 - SOFT)
        tone = 1 - (1 - SOFT) * (.9 * smoothstep(.75, .15, t))[..., None]
        tone = tone * (1 - (.10 * (a < 0) * smoothstep(0, .3, np.abs(a)))[..., None])
        ink = np.maximum(smoothstep(.17, .06, rim), .55 * smoothstep(.09, .03, np.abs(a)) * smoothstep(1, .8, t))
        tone = tone * (1 - ink[..., None] * (1 - LINE))
        T[:] = T * (1 - on[..., None]) + tone * on[..., None]
    leaf = gp.rounded(np.array(LEAF), (4,))
    f = _Plane(b, h)
    d = f.depth(leaf, np.vstack([leaf, leaf[:1]]))
    k = fan * smoothstep(0, .04, d)
    ridge = f.to(np.array([(-.5, .6), (-.3, 4), (.9, 7.8), (2.3, 10.8)]))[0]
    side = b - np.interp(h, (.6, 4, 7.8, 10.8), (-.5, -.3, .9, 2.3))
    tone = (.90 + .10 * np.exp(-(ridge / .16) ** 2) + np.where(side < 0, .06, -.14) * smoothstep(.05, .3, ridge)) * (1 - .62 * smoothstep(.16, .05, d))
    T[:] = T * (1 - k[..., None]) + tone[..., None] * k[..., None]
    A[..., 1] = np.maximum(A[..., 1] * (1 - fan), k)
    # discs: rim, groove and dome
    u0, v0, u1, v1 = cells['disc']
    x, y = (u - u0) / (u1 - u0) * 2 - 1, 1 - (v - v0) / (v1 - v0) * 2
    r = np.hypot(x, y)
    disc = (u > u0 - .02) & (v > v0 - .02) & (v < v1 + .02)
    lit = (-.45 * x + .85 * y) / np.maximum(r, 1e-6)
    tone = np.where(r > .66, .84 + .15 * lit, .86 + .14 * np.exp(-((x + .20) ** 2 + (y - .25) ** 2) / .16) - .06 * lit * r)
    for at, wide, dark in ((.66, .040, .46), (.28, .030, .62), (.98, .05, .50)):
        tone = tone * (1 - (1 - dark) * smoothstep(wide * 1.6, wide * .5, np.abs(r - at)))
    T[disc] = tone[disc][:, None]
    A[disc, :3] = (0, 1, 0)
    if horn:                                                       # the horn's thread is drawn by the ground mounts' own painter
        pictures = []
        with caught(pictures):
            gc.paint_accents('horn', 'mount_unicorn', res)
        on = (u > gc.HORN[0] - .03) & (u < gc.HORN[1] + .02)
        T[on] = pictures[0][on] / 255
        A[on, :3] = (0, 1, 0)
    return [np.round(np.clip(a, 0, 1) * 255).astype(np.uint8) for a in (A, np.dstack([T, np.ones((res, res))]))]


def linear(a):
    """The tones in a picture of strands, whose file is written for a reader that turns sRGB into light."""
    a = np.asarray(a, float) / 255.0
    return np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4)


def encoded(a):
    a = np.clip(a, 0, 1)
    return np.round(np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055) * 255).astype(np.uint8)


def fade(strands, cells, at, red, sway=0.0):
    """Another run of the colour along the strands of `cells`: `red` at the places `at` from root to tip. Light, shade and lines of the picture
    of `ground_hair.paint_strands` stay. sway: how far along the lock the colours of neighbouring strands are shifted against each other, as a share of it."""
    H, W = strands.shape[0] // 2, strands.shape[1] // 8
    v = (np.arange(H) + .5) / H
    for cell in cells:
        part = strands[cell // 8 * H:cell // 8 * H + H, cell % 8 * W:cell % 8 * W + W]
        r, g, b = np.moveaxis(linear(part[..., :3]), -1, 0)
        light, dark = np.clip((g - r) / np.maximum(1 - r, .02), 0, 1), np.clip(1 - b / np.maximum(r, .02), 0, 1)
        lean = r - np.median(r, 1)[:, None]                       # the colour runs a little further down on one side
        u = (np.arange(W) + .5) / W
        shift = sum(a * np.sin(2 * np.pi * (f * u + hash01(cell, 5, i))) for i, (a, f) in enumerate(((.50, 1.3), (.34, 2.9), (.16, 5.7))))
        new = np.clip(np.interp(v[:, None] + sway * shift * np.sqrt(np.sin(np.pi * v))[:, None], at, red) + lean, .12, .90)
        part[..., :3] = encoded(np.stack([new, new + (1 - new) * light, new * (1 - dark)], -1))


def pale(strands, cells, at, light):
    """Strands of `cells` that are nearly white: `light`, at the places `at` from root to tip, is how much of their colour goes."""
    H, W = strands.shape[0] // 2, strands.shape[1] // 8
    for cell in cells:
        part = strands[cell // 8 * H:cell // 8 * H + H, cell % 8 * W:cell % 8 * W + W]
        rgb = linear(part[..., :3])
        r = rgb[..., 0]
        now = np.clip((rgb[..., 1] - r) / np.maximum(1 - r, .02), 0, 1)
        rgb[..., 1] = r + (1 - r) * (1 - (1 - now) * (1 - np.interp((np.arange(H) + .5) / H, at, light)[:, None]))
        part[..., :3] = encoded(rgb)


class _Plane(gp.Field):
    """A plane of its own for the distances of `ground_tack_paint.Field`."""

    def __init__(self, a, b):
        self.a, self.b, self.texel = a, b, float(abs(a[0, 1] - a[0, 0]))


# ---------------------------------------------------------------- saddle and metal
def relief(f, gap, high=.0024):
    """Raised ornament where `gap`, the distance to it, is negative: a drawn line around it and light from the upper front."""
    f.stroke(np.maximum(gap, 0), .0009, .52, .0022)
    w = f.cover(-gap)
    z = gp.blur(np.clip(-gap / high, 0, 1), 1.3)
    gb, ga = np.gradient(z, f.texel * 1000)
    f.tone = f.tone * (1 - w) + w * np.clip(.93 + 1.5 * (.45 * ga + .9 * gb), .70, 1)


def stems(f, spec, origin=(0, 0)):
    """Distance to a group of curls: (stem before or None, its share or a place, angle, length, bend, turns, half width)."""
    gap, made = np.full(f.a.shape, 9.0), []
    for parent, at, angle, length, bend, turns, wide in spec:
        if parent is None:
            start = np.asarray(origin, float) + at
        else:
            line, turn = made[parent]
            i = int(round(at * (len(line) - 1)))
            start, angle = line[i], turn[i] + angle
        made.append(gp.curl(start, angle, length, bend, turns))
        line = made[-1][0]
        s = np.linspace(0, 1, len(line))
        gap = np.minimum(gap, f.to(line, wide * (.30 + .70 * np.sin(np.pi * (.12 + .80 * s)) ** .8))[0])
        if turns:
            gap = np.minimum(gap, np.hypot(f.a - line[-1][0], f.b - line[-1][1]) - wide * 1.25)
    return gap


VOLUTES = (                                        # on the right half of the plate, from the upper end of its ridge: outward, down
    (None, (.031, .208), -81.0, .509, -.3, 1.40, .0062), (0, .61, -34.0, .164, 1.3, -1.15, .0055), (0, .18, 35.0, .141, -2.3, 1.02, .0051),
    (1, .26, 51.0, .092, -1.7, 1.09, .0048), (2, .48, -32.0, .118, .9, -1.16, .0044), (0, .13, 35.0, .097, -2.0, .87, .0044),
    (0, .32, -41.0, .068, 2.8, -1.19, .0040), (1, .10, -49.0, .063, -1.8, -.99, .0037))


def breastplate(f, style):
    """The large plate over the breast: raised border, a ridge down the middle with a star, and curls that grow from the tip."""
    line = np.asarray(f.cell['outline'], float)
    inner = f.depth(line, np.vstack([line, [(-1, line[-1][1]), (-1, line[0][1])]]), round_=.004)      # the middle is no edge: the other half goes on there
    b0, end = line[0][1], line[:, 0].max()
    border, up = .0125, np.gradient(gp.blur(inner, 3.0), f.texel)[0]
    x = np.clip(inner / border, 0, 1)
    a, b = np.abs(f.a), f.b - b0
    f.tone = .84 + .15 * gp.bump(np.hypot((a - .075) / .085, (b - .030) / .050), 1.0) - .10 * smoothstep(.10, .25, b) - .07 * smoothstep(.5, 1, a / end)
    f.shade(1 - .13 * gp.bump(a - .016, .014) * (inner > border))
    relief(f, np.where(inner > border + .004, stems(f, VOLUTES, (0, b0)), 9.0))
    f.tone += .16 * gp.bump(a, .0095) * (inner > border)          # the ridge catches the light, softly
    for x0, y0, r in ((.0170, .158, .0062), (.0165, .184, .0052), (.0160, .206, .0043)):      # drops beside the ridge
        d = np.hypot((a - x0) / .72, b - y0) - r - .25 * np.clip(b - y0, -r, r)
        relief(f, np.where(inner > border + .002, d, 9.0))
    star = (a / .0250) ** .70 + (np.abs(b - .066) / .052) ** .70
    gap = (star - 1) * .012
    w = f.cover(-gap)
    f.stroke(np.where(a > .0035, np.maximum(gap, 0), 9.0), .0009, .58, .0020)
    f.tone = f.tone * (1 - w) + w * np.where(b < .066, 1.0, .82 + .16 * gp.bump(a, .004))
    k = f.cover(border - inner)
    f.tone = f.tone * (1 - k) + k * np.clip(.89 + .15 * up * np.cos(np.pi * x), 0, 1)
    f.stroke(inner - border, .0012, .42, .0020)
    f.dye(f.cover(.0014 - np.abs(inner - border)), '#5a3a20')
    f.stroke(inner, .0016, .42)
    f.tone = np.where(inner < 0, .46, f.tone)


SPRIG = ((None, (0, .012), -8.0, .030, -8.0, -1.0, .0013), (None, (0, .012), 38.0, .026, 6.0, .9, .0012), (0, .30, 40.0, .014, 0.0, .8, .0010))


def brow_plate(f, style):
    """The V above the eyes: a plate with one small sprig on each side."""
    def core(f, inner):
        side = _Plane(np.abs(f.a), -f.b)
        side.cover = f.cover
        gap = stems(side, SPRIG, (.002, -.012))
        relief(f, np.where(inner > .001, gap, 9.0), .0012)
        f.stroke(np.where(inner > 0, f.a, 9.0), .0005, .70)
    gp.plate(f, style, border=.80, core=core, sharp=(5,))


FLAP_SPRAY = tuple((None if p is None else p - 1, at if p is not None else (.84 * at[0] - .006, .84 * at[1] - .004), t, .84 * n, r / .84, c, 1.30 * w)
                   for p, at, t, n, r, c, w in gp.SCROLL[1:])      # the curls of the cloth without their corner, smaller and bolder


def gilded_flaps(f, style):
    """Flap with a gold rim and a spray of gold in its lower rear corner, where neither leg nor stirrup leather hides it."""
    gp.flaps(f, style)
    line = np.asarray(f.cell['lines']['flap'], float)
    flap = f.depth(line, round_=.010)
    wide = .0092
    low = line[np.argmax((line[:, 0] - line[:, 0].mean()) * .8 + line[:, 1])]
    gap = np.where(flap > wide + .006, stems(f, FLAP_SPRAY, low), 9.0)
    f.stroke(np.maximum(gap, 0), .0010, .50, .0018)
    w = f.cover(-gap)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * .94
    w = f.cover(wide - flap) * f.cover(flap)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * (.84 + .16 * gp.bump(flap / wide - .42, .34))
    f.stroke(flap - wide, .0012, .40, .0020)
    skirt = f.depth(f.cell['lines']['skirt'], gp.over_spine(f.cell['lines']['skirt']))
    f.shade(1 - .30 * gp.bump(np.maximum(-skirt, 0), .010) * w)


def gilded_seat(f, style):
    """Seat and skirt of leather with a gold rim."""
    gp.seat(f, style)
    wide = .0090
    w = f.cover(wide - f.a)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * (.84 + .16 * gp.bump(f.a / wide - .45, .34))
    f.stroke(f.a - wide, .0011, .42, .0018)


def boss(f, style):
    """Golden button at the temple: a rolled rim, a groove of darker gold and a dome. All of it is metal, so that it stays gold from afar."""
    full = max(q[1] for q in f.cell['outline'])
    x, y = f.a / full, f.b / full
    r = np.hypot(x, y)
    lit = (-.45 * x + .85 * y) / np.maximum(r, 1e-6)
    dome = .66 + .26 * smoothstep(.62, .05, np.hypot(x + .20, y - .24)) - .12 * smoothstep(.35, .70, r) * (lit < .2)
    rim = .80 + .14 * lit
    f.tone = np.where(r > .74, rim, dome) - .34 * np.exp(-((r - .74) / .075) ** 2) - .30 * smoothstep(.95, 1.03, r)
    f.dye(1.0, 'metal')


def gold_horn(f, style):
    """Post with a cap: the light lies on the rim and on the dome, the shade below the cap and in the waist."""
    f.tone = np.interp(f.b, (.020, .034, .046, .054, .0590, .066, .072), (.86, .82, .74, .70, .98, .96, .92))
    f.dye(1.0, 'metal')


def crowned_seat(f, style):
    """The seat with a gold rim, a gold pommel (`pommel dye` in the style) and a gold edge along the top of the cantle."""
    gilded_seat(f, style)
    rings = f.cell['rings']
    share = np.clip(f.b[:, 0] / f.cell['b'][1], 0, 1)
    lines = [np.interp(share, s, q[:, 0]) for _, s, q in rings]
    at = np.interp(f.a[0], [r[0] for r in rings], np.arange(len(rings)))
    i = np.minimum(at.astype(int), len(rings) - 2)
    sx = np.stack([lines[j] + (lines[j + 1] - lines[j]) * (x - j) for j, x in zip(i, at)], 1)
    roll, top = rings[2][0], rings[3][0]
    wide = .0130 * gp.smooth(566.0, 576.0, sx)
    d = np.abs(f.a - (.35 * roll + .65 * top)) - wide
    w = f.cover(-d) * (wide > .002)
    f.stroke(np.where(wide > .002, np.maximum(d, 0), 9.0), .0011, .42, .0018)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * (.84 + .16 * gp.bump(d / .013 + .75, .5))


def scroll_band(f, style):
    """Gold band between two raised rims, with a vine that runs along it and throws a curl into every bend."""
    gp.band(f, style)
    c = f.cell
    half = np.interp(f.b, c['run'], c['half']) if 'run' in c else np.full(f.a.shape, c['half'])
    border = np.minimum(.0050, .26 * half)
    room = float(np.median(half - border)) * .82
    n = max(2, int(round((c['b'][1] - c['b'][0]) / (room * 2.6))))
    step = (c['b'][1] - c['b'][0]) / n
    b = (f.b - c['b'][0]) / step
    gap = np.abs(f.a - .72 * room * np.sin(np.pi * b)) / np.hypot(1, .72 * room * np.pi / step * np.cos(np.pi * b)) - .0014
    for i in range(n):
        way = 1 if i % 2 == 0 else -1                             # the bend goes to this side, its curl fills the other
        x, y = (f.a + way * .30 * room) / (.50 * room), (b - i - .5) * step / (.50 * room)
        r = np.hypot(x, y)
        gap = np.minimum(gap, np.where(np.abs(b - i - .5) < .55, np.minimum(np.abs(r - 1) * .50 * room - .0011, r * .50 * room - .0026), 9.0))
    relief(f, np.where(half - np.abs(f.a) > border + .0015, gap, 9.0), .0014)


def pendant(f, style):
    """Gold tag with a border and a long drop in it."""
    def core(f, inner):
        out = np.asarray(f.cell['outline'], float)
        mid, tall = .5 * (out[:, 1].max() + out[:, 1].min()), np.ptp(out[:, 1])
        d = np.hypot(f.a, np.maximum(np.abs(f.b - mid - .06 * tall) - .16 * tall, 0)) - .0030
        relief(f, np.where(inner > .001, d, 9.0), .0012)
    gp.plate(f, style, border=.74, core=core, sharp=(3,))


PALE, DEEP = '#b9def7', '#4a80c6'                 # the sapphires of the alicorn, before the game darkens them


def polished(f, inside, x, y):
    """Fills the share `inside` with a polished stone: x and y run from -1 to 1 over it, to the right and up."""
    pale, deep = gp.colour(PALE), gp.colour(DEEP)
    t = np.clip(.20 + .45 * (.8 * y - .55 * x), 0, 1) + .50 * np.exp(-((x - .35) ** 2 + (y + .50) ** 2) / .10)      # lit from the upper left, shining through below
    stone = deep + (pale - deep) * np.clip(t, 0, 1)[..., None]
    shine = np.exp(-(((x + .34) / .24) ** 2 + ((y - .42) / .15) ** 2) ** 2)[..., None]
    w = np.asarray(inside, float)[..., None]
    f.own = f.own * (1 - w) + (stone + (1 - stone) * shine) * w
    f.kind = f.kind * (1 - w)
    f.tone = f.tone * (1 - w[..., 0]) + w[..., 0]


def gem(border, **more):
    """Plate with a large stone in a gold setting; `border` is its share of the plate."""
    def core(f, inner):
        out = np.asarray(f.cell['outline'], float) * border
        mid, half = .5 * (out.max(0) + out.min(0)), .5 * np.ptp(out, 0)
        polished(f, f.cover(inner), (f.a - mid[0]) / half[0], (f.b - mid[1]) / half[1])
        f.stroke(np.where(inner > 0, inner - .0016, 9.0), .0007, .60)
    return lambda f, style: gp.plate(f, style, border=border, core=core, **more)


def jewel_band(f, style):
    """Band of cloth between two gold borders with small stones in a row."""
    gp.band(f, style)
    c = f.cell
    half = np.interp(f.b, c['run'], c['half']) if 'run' in c else np.full(f.a.shape, c['half'])
    border = np.minimum(.0055, .30 * half)
    field = f.cover(half - np.abs(f.a) - border - .0004)
    f.dye(field, 'cloth')
    f.tone = f.tone * (1 - field) + field * (.80 + .14 * gp.bump(f.a / half + .25, .5))
    f.stroke(np.where(field > 0, half - np.abs(f.a) - border, 9.0), .0008, .50, .0022)
    b0, b1 = c['b']
    n = max(1, round((b1 - b0) / .074))
    step = (b1 - b0) / n
    b = (f.b - b0) % step - step / 2
    wide, tall = float(np.median(half - border)) * .62, float(np.median(half - border)) * .86
    r = np.abs(f.a) / wide + np.abs(b) / tall                      # a stone set on its corner
    d = (r - 1) * wide * tall / np.hypot(wide, tall)
    f.stroke(np.maximum(d - .0022, 0), .0008, .52, .0016)
    rim = f.cover(.0022 - d)
    f.dye(rim, 'metal')
    f.tone = f.tone * (1 - rim) + rim * .92
    polished(f, f.cover(-d), f.a / wide, b / tall)
    dot = np.hypot(f.a, step / 2 - np.abs(b)) - .0026               # and a small gold stud between two stones
    f.stroke(np.maximum(dot, 0), .0007, .55, .0012)
    w = f.cover(-dot)
    f.dye(w, 'metal')
    f.tone = f.tone * (1 - w) + w * .96


LOOKS = {
    'jewel band': jewel_band, 'heart gem': gem(.76, sharp=(0, 5)), 'drop gem': gem(.70),
    'breastplate': breastplate, 'vee': brow_plate, 'gilded flaps': gilded_flaps, 'gilded seat': gilded_seat, 'gold horn': gold_horn, 'boss': boss, 'crowned seat': crowned_seat, 'hip band': scroll_band, 'pendant': pendant,
    'girth': lambda f, s: gp.strap(f, s, line=.0060, hem=True, keepers=((.34, .026),)), 'leathers': saddlery.hung,
    'breast strap': lambda f, s: gp.strap(f, s, line=.0036, keepers=((.90, .009),), holes=(.42, .47, .52)),
}


def tack(paper, mount_id, k, style):
    """Colour and mask of the harness. style: entry for `ground_tack_paint.STYLES`; its `looks` rename looks of `ground_tack`."""
    kept = dict(gp.LOOKS)
    gp.LOOKS.update(LOOKS)
    gp.STYLES[mount_id] = dict(dict(tones={}, dyes={}), **style)
    new = {n: dict(c, look=style.get('looks', {}).get(c['look'], c['look'])) for n, c in paper.cells.items()}
    try:
        detail, mask = gp.paint(new, mount_id, k)
    finally:
        gp.LOOKS.clear()
        gp.LOOKS.update(kept)
    return [np.round(np.clip(a, 0, 1) * 255).astype(np.uint8) for a in (detail, mask)]
