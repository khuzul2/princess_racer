"""Painting of dragon and wyvern after the approved sheets: large scales with a lit half on neck, shoulders, thighs and tail,
quiet skin between them, a smooth face with a few folds and warts, a pale lower jaw and a crimson mouth.

Everything is drawn in greys first. A ramp then turns them into colours, from a purple shade over the red (or blue) of the
skin to an orange (or pale) light. The colour of the palette is the brightest one, so the skin follows every colour the
player picks.
"""
import numpy as np
from .shapes import unit
from .strokes import pen, patch, to_line, Brush
from .drakehead import SHEET
from .uvpaint import smoothstep, hash01, ramp
from . import scales
from .scales import DARK, Worn

#        grey, then what it leaves of the palette's red, green and blue (the shader darkens low values further, so the steps look larger in the game)
RED = ((.25, .33, .30, .46), (.50, .52, .50, .69), (.72, .67, .65, .76), (.87, .80, .775, .81), (.95, .91, .89, .90), (1.0, 1.0, 1.0, 1.0))
CREAM = ((.25, .41, .365, .42), (.55, .685, .665, .72), (.86, .95, .945, .94), (1.0, 1.0, 1.0, 1.0))


def grade(c, main, pale):
    """Greys to colours: `main` for the first and the dark colour of the skin, `pale` for belly and jaw."""
    g = np.clip(c.tone.mean(1), 0, 1)
    k = np.clip(c.mask[:, 0] + c.mask[:, 1], 0, 1)[:, None]
    c.tone[:] = ramp(g, main) * (1 - k) + ramp(g, pale) * k
    c.mask[:, 0] = np.clip(1 - (1 - k[:, 0]) / np.maximum(1 - c.mask[:, 1], 1e-3), 0, 1)        # the game lays the jaw's colour over the belly's: without this the first colour shines through where they meet


def paint_skin(c, shape, half, head, toes, feet, legs, trunk, zone, flow, spacing, plates, joint, bold, hint=lambda P: np.full(len(P), .15), main=RED, pale=CREAM, sharp=(1.25, .25), size=(1.95, 1.50), facet=.115, tone=.86):
    """toes, feet, legs, trunk: the shapes they consist of; zone, flow, spacing: colour, direction and distance of the scales; bold: how
    firmly they are drawn; plates(c, side): draws the broad plates of the belly, side tells what belongs to the trunk; joint(P): where the wings grow out
    of the shoulder; there is no shade there, so that nobody sees where one ends and the other begins."""
    P = c.P
    z = P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_trunk, d_toe, d_hand = D(*legs), D(*trunk), D(*toes), D(*feet)
    open_ = c.occlusion(shape, lo=.72)
    f, u, x = head.hq(c.P1)                              # the skin folds where the closed jaw meets the neck: no hard shade there
    throat = smoothstep(.120, .065, np.hypot(f - .03, u + .150)) * smoothstep(.125, .090, x)
    fold = np.maximum(c.coarse(lambda Q, _: head.gives(Q)), throat)
    open_ = open_ * (1 - fold) + np.maximum(open_, .92) * fold
    seam = joint(c.P1)
    open_ = open_ * (1 - seam) + seam
    fold = np.maximum(fold, seam)
    c.ilm[:, 0] = c.ilm[:, 0] * (1 - fold) + np.maximum(c.ilm[:, 0], .97) * fold
    c.ilm[:, 2] = .45
    c.mask[:] = c.coarse(lambda Q, _: zone(Q))
    c.tone[:] = tone
    skin = lambda R: zone(R) * [1, 0, 1, 1]
    keep = lambda R, M: (head.bare(R) < .5) & (np.min([t.dist(R) for t in toes], 0) > .004)
    scales.lay(c, half, spacing, flow, keep, skin, bold=bold, hint=hint, sharp=sharp, size=size, turn=5, facet=facet, tone=tone + .005, firm=.74, dark=.24, shadow=.007)
    crown(c, half, head)
    plates(c, d_trunk - d_leg < .014)
    jaw(c, head, throat)
    face(c, head)
    # --- soft hollows, light on the ridges
    c.draw(smoothstep(.95, .25, open_) * .52, (.60, .60, .60))
    c.tone *= 1 + ((.085 * smoothstep(.25, .75, c.ridges(shape)) - .02) * (1 - seam))[:, None]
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


def crown(c, half, head):
    """Plates on the forehead: a row along the middle from the bridge of the nose to the nape and two more on either side, each over the one behind it."""
    f, u, x = head.hq(half.worn)
    top = np.flatnonzero((half.N @ head.u > .15) & (f > -.14) & (f < .36) & (u > .05) & (x > -.002))
    P, D, S, ways = [], [], [], head.look['crown']
    for x0, shift in ways['rows']:
        q = ways['from'] - shift
        while q > ways['to']:
            s = np.interp(q, *ways['size'])
            j = top[np.argmin((f[top] - q) ** 2 + (x[top] - x0 * s) ** 2)]
            n = half.N[j]
            p = head.hp(q, u[j], x0 * s)
            P.append((p - n * ((p - half.worn[j]) @ n), n)); S.append(s)
            D.append(head.hd(-1, .1, .30 * np.sign(x0)))
            q -= s * .74
    P, N, D, S = np.array([p[0] for p in P]), np.array([p[1] for p in P]), np.array(D), np.array(S)
    fade = smoothstep(ways['from'] + .01, ways['from'] - .05, (P - head.o) @ head.f)

    def style(j):
        k = fade[j]
        return dict(tone=.86 + .05 * hash01(j, 51), tip=.14 * k, sharp=1.25, ink=.80 * k, inkc=DARK, dark=.26 * k, line=.0026, shadow=.007, melt=(.04, .40), turn=3, warm=.03, facet=.15 * k)
    Brush(Worn(c), .022).lay(P, N, D, 1.55 * S, 1.12 * S, None, (P - head.o) @ head.f, style, seed=9)


def seen(c, head):
    """Where the drawing shows the face: how squarely it looks at a place, and the place in its pixels."""
    a, b = np.radians(SHEET[0]), np.radians(SHEET[1])
    look = np.array([np.sin(a) * np.cos(b), -np.cos(a) * np.cos(b), np.sin(b)])
    f, u, x = head.hq(c.P1)
    k = smoothstep(.02, .20, c.N1 @ look) * smoothstep(-.10, -.05, f) * (np.linalg.norm(c.P1 - head.hp(.17, .02), axis=1) < .46)
    return k, *head.drawn(c.P1)


def cells(S, X, Y):
    """A cluster of small rounded scales (x, y, half width, half height, strength): how much of its outline and of its light lies on every pixel."""
    C = np.array(S, float)
    d = np.hypot((X[:, None] - C[:, 0]) / C[:, 2], (Y[:, None] - C[:, 1]) / C[:, 3])
    n = np.argsort(d, 1)[:, :2]
    d1, d2 = np.take_along_axis(d, n, 1).T
    x, y, a, b, k = C[n[:, 0]].T
    r, side = np.sqrt(a * b), ((X - x) / a + (Y - y) / b) / np.maximum(1.4 * d1, .3)
    e = np.abs(np.where(d2 < 1, np.minimum(.5 * (d2 - d1), 1 - d1), 1 - d1)) * r
    ink = k * smoothstep(3.0, .8, e) * (d1 < 1.4) * (.35 + .65 * smoothstep(-.6, .5, side))               # firm below and in front, open towards the light
    return ink, k * smoothstep(.95, .25, np.hypot((X - x) / a + .22, (Y - y) / b + .28))


def jaw(c, head, throat):
    """The pale jaw behind the corner of the mouth: it ends where the drawing ends it, at the roots of its spikes and at the line that runs on from the lips."""
    S, (k, X, Y) = head.look['lines'], seen(c, head)
    a, f, _, x = head.mouth(c.P)
    k = np.maximum(k, smoothstep(.05, .06, x) * smoothstep(-.06, -.05, f) * smoothstep(*head.look['corner'][::-1], f) * smoothstep(16, 12, np.abs(a + 9)))        # also the fold between the jaws, whose skin looks elsewhere
    i = np.flatnonzero((k > .01) & (X < S['corner'] + 30))
    k, X, Y = k[i] * smoothstep(S['corner'] + 30, S['corner'], X[i]), X[i], Y[i]
    on = patch(S['rear'], X, Y, 1.4)
    d, _ = to_line(np.vstack([S['rear'], S['rear'][:1]]), X, Y)
    pale = k * on
    c.tone[i] = c.tone[i] * (1 - pale[:, None]) + (.89 - .10 * smoothstep(S['low'] - 70, S['low'], Y))[:, None] * pale[:, None]
    c.mask[i] = c.mask[i] * (1 - pale[:, None]) + pale[:, None] * [0, 1.0, 0, 0]
    c.tone[i] *= 1 - .36 * (k * (1 - on) * smoothstep(26, 2, d) * (1 - throat[i]))[:, None]                # its shade on the neck, not where the skin folds below it


def face(c, head):
    """The face after the drawing: its lights, shades and lines are laid on the skin just as it shows them."""
    S, (k, X, Y) = head.look['lines'], seen(c, head)
    i = np.flatnonzero(k > .01)
    k, X, Y = k[i], X[i], Y[i]
    pale = c.mask[i, 1]
    red, T, M = k * (1 - pale), c.tone[i].mean(1), c.mask[i]
    for line, wide, soft, a in S['shadow']:
        T *= 1 - a * red * pen(line, X, Y, wide, soft)
    for poly, a, soft in S['shade']:
        T *= 1 - a * red * patch(poly, X, Y, soft)
    lights = [(patch(poly, X, Y, *(soft or (2.0,))), a, cream) for poly, a, cream, *soft in S['light']]
    lights += [(smoothstep(r + 1.2, r - 1.2, np.hypot(X - x, (Y - y) * 1.15)), .8, .30) for x, y, r in S['dots']]
    for q, a, cream in lights:
        q = q * red
        T += (1.0 - T) * a * q
        M *= (1 - cream * q)[:, None]
        M[:, 0] += cream * q
    for x, y, r in S['warts']:                           # a light cap and a dark sickle below it
        d = np.hypot(X - x, Y - y)
        T += red * smoothstep(r, .4 * r, np.hypot(X - x + .2 * r, Y - y + .25 * r)) * .55 * (1.0 - T)
        T *= 1 - red * .34 * smoothstep(.35 * r, .10 * r, np.abs(d - r)) * smoothstep(-.6, .5, (X - x + Y - y) / r)
    ink, light = cells(S['cells'], X, Y)
    T += k * pale * light * .75 * (1.0 - T)
    T *= 1 - .62 * k * pale * ink * (1 - np.mean(DARK))
    for (line, wide, a), w in [(q, red) for q in S['ink']] + [(q, k * pale * .85) for q in S['jaw']] + [(q, k) for q in S['edge']]:
        T *= 1 - a * w * pen(line, X, Y, wide, 1.3) * (1 - np.mean(DARK))
    c.tone[i], c.mask[i] = T[:, None], M
    # the end of the snout, which the drawing does not show: seen from the front, in millimetres
    f, u, x = head.hq(c.P1)
    k = smoothstep(.40, .75, c.N1 @ head.f) * smoothstep(head.tip[0] - .075, head.tip[0] - .055, f)
    i = np.flatnonzero(k > .01)
    k, X, Y, S = k[i], x[i] * 1000, u[i] * 1000, S['front']
    pale, T = c.mask[i, 1], c.tone[i].mean(1)
    for poly, a, soft in S['light']:
        T += (1.0 - T) * a * k * (1 - pale) * patch(poly, X, Y, soft)
    for line, wide, soft, a in S['shadow']:
        T *= 1 - a * k * (1 - pale) * pen(line, X, Y, wide, soft)
    for w, lines in ((1 - pale, S['ink']), (pale, S['chin'])):
        for line, wide, a in lines:
            T *= 1 - a * k * w * pen(line, X, Y, wide, 1.0) * (1 - np.mean(DARK))
    c.tone[i] = T[:, None]


def inside(c, shape, head):
    """Gums, cheek and palate, lips, nostrils and the rim of the eye, in colours of their own."""
    P, N = c.P, c.N
    near = np.linalg.norm(P - head.hp(.17, 0), axis=1) < .46
    a, f, u, x = head.mouth(P)
    lip = np.interp(f, *head.lip)
    gap = near * smoothstep(-.004, .008, f) * smoothstep(head.tip[0] + .003, head.tip[0] - .003, f)
    t = np.radians(head.open)
    up_, low_ = -(N @ head.u), N @ head.hd(np.sin(t), np.cos(t))
    over, deep = smoothstep(-10, -8, a), smoothstep(-30, -24, a)
    k = gap * over * smoothstep(13, 11, a) * smoothstep(lip + .002, lip - .002, x) * smoothstep(.40, .68, up_)
    k = k + gap * (1 - over) * smoothstep(-42, -38, a) * smoothstep(lip - .011, lip - .016, x) * (deep * smoothstep(.40, .68, low_) + (1 - deep) * smoothstep(.80, .94, low_))
    k = np.maximum(k, gap * smoothstep(-22, -18, a) * smoothstep(1, -2, a) * smoothstep(lip + .022, lip + .017, x) * smoothstep(.12, .05, f))       # the skin of the cheek between the jaws
    corner = 1 - smoothstep(lip - .035, lip - .022, x) * smoothstep(*head.look['corner'][::-1], f)
    k = (np.clip(k, 0, 1) * corner * smoothstep(head.tip[0] - .006, head.tip[0] - .026, f))[:, None]
    back = smoothstep(.30, .05, f)[:, None]
    c.mask[:] *= 1 - k
    edge = smoothstep(lip - .024, lip - .008, x)[:, None]   # in the closed mouth only this rim shows: a dark line below the lip
    c.tone[:] = c.tone * (1 - k) + (np.array(head.look['gums']) * (1 - back) + np.array(head.look['throat']) * back) * (1 - edge * (1 - np.array([.40, .34, .42]))) * k
    # lips: a dark line below the edge of the upper one; the lower one gets darker the further it turns in under it
    rim = gap * corner * smoothstep(head.tip[0] + .004, head.tip[0] - .016, f)
    c.draw(rim * over * smoothstep(10, 8, a) * smoothstep(lip + .023, lip + .017, x) * smoothstep(.20, .05, np.abs(up_ - .56)) * .70, head.lips)
    c.draw(rim * (1 - over) * smoothstep(-28, -24, a) * smoothstep(lip + .008, lip + .001, x) * smoothstep(.22, .66, low_) * .80, head.lips)
    # nostril: the drop of the drawing, dark to its bottom
    k, X, Y = seen(c, head)
    k = np.maximum(k, smoothstep(.070, .050, np.linalg.norm(c.P1 - head.nose.c, axis=1)))
    hole = patch(head.look['lines']['nostril'], X, Y, 2.0) * k
    c.tone[:] = c.tone * (1 - .92 * hole[:, None]) + np.array([.20, .10, .13]) * .92 * hole[:, None]
    # the wall of the hole for the eye, wherever the lids leave it open
    c.draw(near * smoothstep(.0045, .0015, np.abs(head.socket.dist(P))) * (((P - head.eye) @ head.gaze) < head.r_eye * .80) * .9, (.28, .14, .16))


def lid_look(k, v, ink=(.17, .08, .11), ring=(1.0, .93, .74), fold=(.34, .20, .24), skin=(.80, .74, .77), deep=(.42, .30, .38)):
    """Mask and shades of a lid from its rim (v = 1/3) to the back: a dark line; on the lower lid a golden ring between two dark lines, on the upper one the shade of the brow."""
    v = np.asarray(v, float)[:, None]
    ink, ring, fold, skin, deep = (np.array(x) for x in (ink, ring, fold, skin, deep))
    if k == 0:
        t, gold = ink + (deep - ink) * smoothstep(.40, .46, v), 0 * v
        t = t + (skin * .86 - t) * smoothstep(.55, .95, v)
    else:
        gold = smoothstep(.365, .385, v) * smoothstep(.485, .465, v)
        t = ink + (ring - ink) * smoothstep(.365, .385, v)
        t = t + (fold - t) * smoothstep(.465, .485, v)
        t = t + (skin - t) * smoothstep(.505, .535, v)
        t = t * (1 - .12 * smoothstep(.55, .75, v) * smoothstep(.95, .80, v))
    return np.hstack([.62 * gold, 0 * v, 0 * v, 0 * v]), t


def paint_ear(res=256, spine=(.30, .667, .955), main=RED, pale=CREAM):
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
