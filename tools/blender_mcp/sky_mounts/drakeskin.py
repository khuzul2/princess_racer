"""Painting of dragon and wyvern after the approved sheets: large scales with a lit half on neck, shoulders, thighs and tail,
quiet skin between them, a smooth face with a few folds and warts, a pale lower jaw and a crimson mouth.

Everything is drawn in greys first. A ramp then turns them into colours, from a purple shade over the red (or blue) of the
skin to an orange (or pale) light. The colour of the palette is the brightest one, so the skin follows every colour the
player picks.
"""
import numpy as np
from .shapes import unit
from .strokes import scatter
from .surface import Nearest
from .uvpaint import smoothstep, hash01
from . import scales
from .scales import DARK

#        grey, then what it leaves of the palette's red, green and blue (the shader darkens low values further, so the steps look larger in the game)
RED = ((.25, .33, .30, .46), (.50, .52, .50, .69), (.72, .67, .65, .76), (.87, .80, .775, .81), (.95, .91, .89, .90), (1.0, 1.0, 1.0, 1.0))
CREAM = ((.25, .42, .36, .42), (.55, .70, .66, .72), (.86, .95, .94, .94), (1.0, 1.0, 1.0, 1.0))


def ramp(g, rows):
    rows = np.asarray(rows, float)
    return np.stack([np.interp(g, rows[:, 0], rows[:, k]) for k in (1, 2, 3)], -1)


def grade(c, main, pale):
    """Greys to colours: `main` for the first and the dark colour of the skin, `pale` for belly and jaw."""
    g = np.clip(c.tone.mean(1), 0, 1)
    k = np.clip(c.mask[:, 0] + c.mask[:, 1], 0, 1)[:, None]
    c.tone[:] = ramp(g, main) * (1 - k) + ramp(g, pale) * k


def paint_skin(c, shape, half, head, toes, feet, legs, trunk, zone, flow, spacing, plates, bold, hint=lambda P: np.full(len(P), .15), main=RED, pale=CREAM, sharp=(1.25, .25), size=(1.95, 1.50), facet=.115, tone=.86):
    """toes, feet, legs, trunk: the shapes they consist of; zone, flow, spacing: colour, direction and distance of the scales; bold: how
    firmly they are drawn; plates(c, side): draws the broad plates of the belly, side tells what belongs to the trunk."""
    P = c.P
    z = P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_trunk, d_toe, d_hand = D(*legs), D(*trunk), D(*toes), D(*feet)
    open_ = c.occlusion(shape, lo=.72)
    fold = c.coarse(lambda Q, _: head.gives(Q))
    open_ = open_ * (1 - fold) + np.maximum(open_, .92) * fold
    c.ilm[:, 0] = c.ilm[:, 0] * (1 - fold) + np.maximum(c.ilm[:, 0], .97) * fold
    c.ilm[:, 2] = .45
    c.mask[:] = c.coarse(lambda Q, _: zone(Q))
    c.tone[:] = tone
    skin = lambda R: zone(R) * [1, 0, 1, 1]
    keep = lambda R, M: (head.bare(R) < .5) & (np.min([t.dist(R) for t in toes], 0) > .004)
    scales.lay(c, half, spacing, flow, keep, skin, bold=bold, hint=hint, sharp=sharp, size=size, turn=5, facet=facet, tone=tone + .005)
    plates(c, d_trunk - d_leg < .014)
    face(c, shape, half, head, flow, skin, tone)
    # --- soft hollows, light on the ridges
    c.draw(smoothstep(.95, .25, open_) * .52, (.60, .60, .60))
    c.tone *= 1 + (.085 * smoothstep(.25, .75, c.ridges(shape)) - .02)[:, None]
    # --- feet: plates across the toes, dark between them
    at = np.flatnonzero((d_toe < .012) & (z < .13))
    dist = np.array([t.dist(P[at]) for t in toes])
    for n, t in enumerate(toes):
        i = at[(dist.argmin(0) == n)]
        ta, tb, _, tR, tarc, _ = t.local(P[i])
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .034, 1), np.abs(g) < 72
        k = np.zeros(len(P))
        k[i] = np.where(top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 72)) * .6), 0) * .55
        c.draw(k, DARK)
        c.tone[i] *= 1 + np.where(top, .12 * smoothstep(.15, .5, pl) * smoothstep(1.0, .7, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
    foot = np.minimum(d_toe, d_hand) < .02
    c.draw(np.where(foot & (z < .12), smoothstep(.85, .30, open_), 0) * .55, (.45, .45, .45))
    grade(c, main, pale)
    inside(c, shape, head)
    c.tone[:] = np.clip(c.tone, 0, 1)


def face(c, shape, half, head, flow, skin, tone):
    """The smooth face: diamonds on the forehead, warts on the cheek, folds across the nose, wrinkles over the lip, fine warts at the corner of the pale jaw."""
    P = c.P
    a, f, u, x = head.mouth(P)
    near = np.linalg.norm(P - head.hp(.17, .02), axis=1) < .50
    pale = c.coarse(lambda Q, _: head.chin(Q))
    warm = head.look
    # forehead: a few large diamonds that point back
    def crown(R, M):
        F, U, X = head.hq(R)
        return (U > np.interp(F, *warm['crown'])) & (F > -.10) & (F < warm['crown_end']) & (np.linalg.norm(R - head.hp(.1, .1), axis=1) < .3)
    scales.lay(c, half, lambda R: np.full(len(R), warm['diamond']), flow, crown, skin, seed=11, bold=.85, hint=.10, sharp=(1.12, .1), size=(1.9, 1.35), turn=3, facet=.12, tone=tone + .01)
    # warts: on the cheek behind and below the eye, along the lip, and finer ones where the jaw ends
    R, N = scatter(half.V, half.F, lambda Q: np.full(len(Q), .0142), seed=5)
    R = R[(np.linalg.norm(R - head.hp(.10, .02), axis=1) < .34) & (R[:, 0] > -1e-6)]
    k = near * smoothstep(-.075, -.02, f) * smoothstep(.235, .15, f) * smoothstep(-6, 1, a) * smoothstep(.118, .080, u - .30 * np.maximum(.06 - f, 0)) * smoothstep(.030, .050, x)
    k = k * smoothstep(head.r_eye + .008, head.r_eye + .022, np.linalg.norm(P - head.eye, axis=1)) * (.45 + .55 * smoothstep(.45, .60, np.sin(f * 41 + 1.0) * np.sin(u * 63 + f * 20) * .5 + .5))
    scales.warts(c, R, k * (1 - pale), light=.15, dark=.16)
    k = near * pale * smoothstep(.170, .06, f) * smoothstep(-.085, -.03, f) * smoothstep(-.120, -.080, u + .33 * f) * (.35 + .65 * smoothstep(.35, .6, np.sin(f * 47 + 2) * np.sin(u * 55) * .5 + .5))
    R, N = scatter(half.V, half.F, lambda Q: np.full(len(Q), .021), seed=6)
    R = R[(np.linalg.norm(R - head.hp(.06, -.05), axis=1) < .30) & (R[:, 0] > -1e-6)]
    scales.warts(c, R, k, light=.04, dark=.26, size=.0085)
    # folds across the bridge of the nose
    for f0, s0 in warm['folds']:
        w = np.abs(f - f0 - .9 * (u - .135) - .10 * x)
        c.draw(np.where(near & (pale < .3), smoothstep(.0036, .0012, w) * smoothstep(.066, .100, u) * smoothstep(-2, 0, u * 0 + 1), 0) * s0, DARK)
        c.tone *= 1 + (np.where(near, .07 * np.exp(-((f - f0 + .010 - .9 * (u - .135) - .10 * x) / .0055) ** 2) * smoothstep(.07, .11, u), 0))[:, None]
    # from the inner corner of the eye a crease runs to the nostril, a softer one below the eye along the cheekbone
    e, l = head.eye, []
    for pts, s0, wide in warm['creases']:
        Q = np.array([head.hp(*q) for q in pts])
        d = np.full(len(P), 9.0)
        for A, B in zip(Q[:-1], Q[1:]):
            t = np.clip((P - A) @ (B - A) / ((B - A) @ (B - A)), 0, 1)
            d = np.minimum(d, np.linalg.norm(P - A - t[:, None] * (B - A), axis=1))
        t = np.clip((f - pts[0][0]) / (pts[-1][0] - pts[0][0]), 0, 1)
        c.draw(np.where(near, smoothstep(wide, .3 * wide, d) * np.sin(np.pi * np.clip(t, .04, .96)) ** .5, 0) * s0, DARK)
    # short wrinkles above the lip, the lip itself catches the light
    lip = near & (a > -1.5) & (f > .06) & (f < head.tip[0] + .01)
    n = f / .0235
    wr = np.abs(np.mod(n + .35 * np.sin(np.floor(n) * 2.4), 1) - .5) * .0235
    up = u - np.interp(f, [.05, .2, .3, .4], [.010, .004, .0, -.002])
    c.draw(np.where(lip, smoothstep(.0030, .0008, wr) * smoothstep(-.004, .003, up) * smoothstep(.026 + .010 * hash01(np.floor(n), 3), .010, up), 0) * .42, DARK)
    c.tone *= 1 + np.where(lip, .09 * np.exp(-((up - .006) / .006) ** 2) * (1 - smoothstep(.004, .001, wr)), 0)[:, None]
    # the cheekbone below the eye and the bridge of the nose catch the light; the jaw is darker below
    c.tone *= 1 + np.where(near, .07 * np.exp(-((u - .068) / .016) ** 2) * smoothstep(.03, .08, f) * smoothstep(.34, .22, f) * smoothstep(.03, .06, x), 0)[:, None]
    c.tone *= (1 - np.where(near, pale * .16 * smoothstep(-34, -52, a), 0))[:, None]
    c.draw(near * smoothstep(.55, .95, 1 - np.abs(2 * pale - 1)) * smoothstep(.10, .05, f) * .55, (.55, .45, .45))       # border between the red cheek and the pale jaw


def inside(c, shape, head):
    """Gums, cheek and palate, lips, nostrils and the rim of the eye, in colours of their own."""
    P, N = c.P, c.N
    near = np.linalg.norm(P - head.hp(.17, 0), axis=1) < .46
    a, f, u, x = head.mouth(P)
    lip = np.interp(f, *head.lip)
    gap = near & (f > .0) & (f < head.tip[0])
    t = np.radians(head.open)
    up_, low_ = -(N @ head.u), N @ head.hd(np.sin(t), np.cos(t))
    k = np.where(gap & (a > -9) & (a < 12) & (x < lip), smoothstep(.40, .68, up_), 0) + np.where(gap & (a > -40) & (a <= -9) & (x < lip - .014), np.where(a > -27, smoothstep(.40, .68, low_), smoothstep(.80, .94, low_)), 0)
    k = np.maximum(k, np.where(gap & (a > -20) & (a < -1) & (f < .12) & (x < lip + .02), smoothstep(.12, .05, f), 0))       # the skin of the cheek between the jaws
    k = (np.clip(k, 0, 1) * smoothstep(head.tip[0] + .004, head.tip[0] - .018, f))[:, None]
    back = smoothstep(.30, .05, f)[:, None]
    c.mask[:] *= 1 - k
    c.tone[:] = c.tone * (1 - k) + (np.array(head.look['gums']) * (1 - back) + np.array(head.look['throat']) * back) * k
    # lips: a dark line where the halves meet
    e = np.minimum(np.abs(up_ - .40) * (a > -9), np.abs(low_ - .40) * (a <= -9) + (a > -9)) + np.where(gap & (x < np.where(a > -9, lip + .02, lip + .004)) & (a > -25) & (a < 9), 0, 9)
    c.draw(smoothstep(.30, .08, e) * .70 * smoothstep(head.tip[0] + .004, head.tip[0] - .016, f), head.lips)
    # nostril: a drop that points back and up, with a pale rim
    o, n = head.nostril(shape)
    e1 = -head.f * .90 + head.u * .44
    e1 = unit(e1 - n * (n @ e1))
    q = P - o
    s, t, m = q @ e1, q @ np.cross(n, e1), q @ n
    r = np.sqrt((s / .0200) ** 2 + (t / (.0088 - .22 * np.clip(s, -.012, .02))) ** 2 + (m / .022) ** 2)
    c.tone *= 1 + np.where(near, .16 * smoothstep(1.9, 1.5, r) * smoothstep(1.05, 1.35, r), 0)[:, None]
    c.draw(np.where(near, smoothstep(1.55, 1.05, r), 0) * .40, (.45, .30, .34))
    c.draw(np.where(near, smoothstep(1.10, .84, r), 0), (.17, .08, .11))
    scales.face(c, head.eye, head.r_eye, head.gaze, head.u, near & (x > .03) & (f > .05) & (f < .27) & (u > .02), **head.rim_)


def paint_ear(res=256, spine=(.36, .653, .90), main=RED, pale=CREAM):
    """Patch of the ear: a spine of the colour of the body along its upper edge, pale skin behind it with two more ribs. Mask, ilm and tone as pictures, u across, v from the root to the tips."""
    v, u = (np.indices((res, res)) + .5) / res
    red = smoothstep(spine[0] + .035, spine[0] - .035, u + .10 * v)
    root = smoothstep(.20, .02, v)
    red = np.maximum(red, smoothstep(.16, .05, v + .25 * np.maximum(u - .5, 0)))
    g = .88 + .10 * np.exp(-((u - .19) / .06) ** 2) - .22 * smoothstep(.12, .0, u)
    g = g * (1 - .34 * root)
    web = .93 - .16 * smoothstep(.55, .05, v) - .05 * smoothstep(.5, .95, np.abs(np.mod(u * 17 + .6 * v, 1) - .5) * 2)
    for s0 in spine[1:]:
        d = np.abs(u - s0)
        web = web * (1 - .42 * np.exp(-((d - .040) / .016) ** 2)) + .07 * np.exp(-(d / .022) ** 2)
    edge = np.exp(-((u + .10 * v - spine[0] - .01) / .022) ** 2)
    web = web * (1 - .45 * edge)
    web = web * (1 - .25 * smoothstep(.93, 1.0, v))
    T = ramp(np.clip(g, 0, 1), main) * red[..., None] + ramp(np.clip(web, 0, 1), pale) * np.array([1.0, .95, .93]) * (1 - red[..., None])
    M = np.zeros((res, res, 4))
    M[..., 0] = 1 - red
    I = np.dstack([np.full((res, res), .94), np.full((res, res), .5), np.full((res, res), .30), np.zeros((res, res))])
    return [np.round(np.clip(A, 0, 1) * 255).astype(np.uint8) for A in (M, I, np.dstack([T, np.ones((res, res))]))]
