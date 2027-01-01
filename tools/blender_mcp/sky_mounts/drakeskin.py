"""Painting of dragon and wyvern after the approved sheets: large scales with a lit half on neck, shoulders, thighs and tail,
quiet skin between them, a smooth face with a few folds and warts, a pale lower jaw and a crimson mouth.

Everything is drawn in greys first. A ramp then turns them into colours, from a purple shade over the red (or blue) of the
skin to an orange (or pale) light. The colour of the palette is the brightest one, so the skin follows every colour the
player picks.
"""
import numpy as np
from .strokes import pen, patch, to_line, Brush
from .drakehead import SHEET
from .shapes import unit
from .surface import Nearest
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


def paint_skin(c, shape, half, head, toes, feet, legs, trunk, zone, flow, spacing, plates, wing, bold, hint=lambda P: np.full(len(P), .15), main=RED, pale=CREAM, sharp=(1.25, .25), size=(1.95, 1.50), facet=.115, tone=.86, line=.0026, ink=.74, hip=None):
    """toes, feet, legs, trunk: the shapes they consist of; hip: those of the thigh, and those of the trunk beside it; zone, flow, spacing: colour, direction and distance of the scales; bold: how
    firmly they are drawn; plates(c, side): draws the broad plates of the belly, side tells what belongs to the trunk; wing: where it grows out
    of the shoulder there is no shade, and its last scales are kept for it, so that nobody sees where one ends and the other begins."""
    P = c.P
    z = P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_trunk, d_toe, d_hand = D(*legs), D(*trunk), D(*toes), D(*feet)
    open_ = c.occlusion(shape, lo=.72)
    f, u, x = head.hq(c.P1)                              # the skin folds where the closed jaw meets the neck: no hard shade there
    throat = smoothstep(.120, .065, np.hypot(f - .03, u + .150)) * smoothstep(.125, .090, x)
    fold = np.maximum(c.coarse(lambda Q, _: head.gives(Q)), throat)
    open_ = open_ * (1 - fold) + np.maximum(open_, .92) * fold
    # nor on the front of the chin, where the texels are drawn out long and every small change shows as a stripe
    seam = np.maximum(wing.joint(c.P1), smoothstep(.20, .55, c.N1 @ head.f) * smoothstep(head.tip[0] - .105, head.tip[0] - .065, f) * smoothstep(.030, .005, u))
    open_ = open_ * (1 - seam) + seam
    fold = np.maximum(fold, seam)
    c.ilm[:, 0] = c.ilm[:, 0] * (1 - fold) + np.maximum(c.ilm[:, 0], .97) * fold
    c.ilm[:, 2] = .45
    c.mask[:] = c.coarse(lambda Q, _: zone(Q))
    c.tone[:] = tone
    skin = lambda R: zone(R) * [1, 0, 1, 1]
    keep = lambda R, M: (head.bare(R) < .5) & (np.min([t.dist(R) for t in toes], 0) > .004)
    wing.scales = lambda c, **more: scales.lay(c, half, spacing, flow, keep, skin, bold=bold, hint=hint, sharp=sharp, size=size, turn=5, facet=facet, tone=tone + .005, firm=ink, dark=.24, shadow=.007, line=line, **more)
    wing.flow = flow
    wing.scales(c)
    crown(c, half, head)
    plates(c, d_trunk - d_leg < .014)
    jaw(c, head, throat)
    face(c, head)
    # --- shade at the foot of horns and spikes, soft hollows, light on the ridges
    c.draw(head.contact(c.P1) ** 1.5 * .60, .52 ** (1 + hue(head)))
    c.draw(smoothstep(.95, .25, open_) * .52, (.60, .60, .60))
    if hip:                                              # the fold between thigh, flank and tail; in the dark of the light map the game shows no light on the edges (painted_shade)
        k = c.coarse(lambda Q, _: crease(Q, *hip))
        c.draw(k * .45, (.62, .56, .60))
        c.shade(k, .30)
    c.tone *= 1 + ((.085 * smoothstep(.25, .75, c.ridges(shape)) - .02) * (1 - seam))[:, None]
    # --- feet: plates across the toes, dark between them
    at = np.flatnonzero((d_toe < .012) & (z < .13))
    dist = np.array([t.dist(P[at]) for t in toes])
    for n, t in enumerate(toes):
        i = at[(dist.argmin(0) == n)]
        ta, tb, _, tR, tarc, _ = t.local(P[i])
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .034, 1), (np.abs(g) < 72) & (tarc > .004)           # the first plate has no line behind it, where the toe leaves the foot
        k = np.zeros(len(P))
        k[i] = np.where(top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 72)) * .6), 0) * .55
        low = np.mod(tarc / .026 + .5 * (np.abs(g) > 101), 1)                        # two rows of small scales at the sides, drawn more softly
        k[i] = np.maximum(k[i], (np.abs(g) > 72) * (tarc > .004) * np.maximum(smoothstep(.13, .03, low) * smoothstep(132, 118, np.abs(g)), .7 * np.maximum(smoothstep(8, 2, np.abs(np.abs(g) - 101)), smoothstep(8, 2, np.abs(np.abs(g) - 130)))) * .34)
        c.draw(k, DARK)
        c.tone[i] *= 1 + np.where(top, .12 * smoothstep(.15, .5, pl) * smoothstep(1.0, .7, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
    foot = np.minimum(d_toe, d_hand) < .02
    c.draw(np.where(foot & (z < .12), smoothstep(.85, .30, open_), 0) * .55, (.45, .45, .45))
    grade(c, main, pale)
    inside(c, shape, head)
    c.tone[:] = np.clip(c.tone, 0, 1)


def crease(Q, one, two, near=.085, h=.004):
    """Where two groups of shapes meet at an angle: 1 in the fold, 0 from `near` on."""
    dist = [lambda R, k=k: np.min([s.dist(R) for s in k], 0) for k in (one, two)]
    k = np.zeros(len(Q))
    d = np.maximum(*(f(Q) for f in dist))
    i = np.flatnonzero(d < near)
    way = [unit(np.stack([f(Q[i] + h * e) - f(Q[i] - h * e) for e in np.eye(3)], 1)) for f in dist]
    k[i] = smoothstep(near, .020, d[i]) * smoothstep(.85, .35, (way[0] * way[1]).sum(1))
    return k


def crown(c, half, head):
    """Plates on the forehead: a row along the middle from the bridge of the nose to the nape and two more on either side, each over the one behind it."""
    f, u, x = head.hq(half.worn)
    top = np.flatnonzero((half.N @ head.u > .15) & (f > -.14) & (f < .36) & (u > .05) & (x > -.002))
    P, D, S, beside, ways = [], [], [], [], head.look['crown']
    for x0, shift in ways['rows']:
        q = ways['from'] - shift
        while q > ways['to']:
            s = np.interp(q, *ways['size'])
            j = top[np.argmin((f[top] - q) ** 2 + (x[top] - x0 * s) ** 2)]
            n = half.N[j]
            p = head.hp(q, u[j], x0 * s)
            P.append((p - n * ((p - half.worn[j]) @ n), n)); S.append(s); beside.append(x0 > 0)
            D.append(head.hd(-1, .1, .30 * np.sign(x0)))
            q -= s * .74
    P, N, D, S = np.array([p[0] for p in P]), np.array([p[1] for p in P]), np.array(D), np.array(S)
    fade = smoothstep(ways['from'] + .01, ways['from'] - .05, (P - head.o) @ head.f)

    def style(j):
        k = fade[j]
        return dict(tone=.86 + .05 * hash01(j, 51), tip=.14 * k, sharp=1.25, ink=.80 * k, inkc=DARK, dark=.26 * k, line=.0026, shadow=.007, melt=(.04, .40), turn=3, warm=.03, facet=.15 * k * beside[j])          # a plate on the middle line is the same on both sides
    old, top = c.tone.copy(), smoothstep(.25, .45, c.N1 @ head.u)[:, None]                 # not on the side, where their points would look out below the brow
    Brush(Worn(c), .022).lay(P, N, D, 1.55 * S, 1.12 * S, None, (P - head.o) @ head.f, style, seed=9)
    c.tone[:] = old * (1 - top) + c.tone * top


def seen(c, head):
    """Where the drawing shows the face: how squarely it looks at a place, and the place in its pixels."""
    a, b = np.radians(SHEET[0]), np.radians(SHEET[1])
    look = np.array([np.sin(a) * np.cos(b), -np.cos(a) * np.cos(b), np.sin(b)])
    f, u, x = head.hq(c.P1)
    k = smoothstep(.02, .20, c.N1 @ look) * smoothstep(-.10, -.05, f) * (np.linalg.norm(c.P1 - head.hp(.17, .02), axis=1) < .46)
    return k, *head.drawn(c.P1)


def hue(head):
    """Powers that turn lines and shades on the pale jaw brown or blue the darker they are."""
    return head.look['lines'].get('tint', 0) * np.array([-1, 0, 1])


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
    edge = k * (1 - pale * smoothstep(.035, .055, head.hq(c.P1[i])[0]))                # on the open jaw the end of this line would be a stain
    for (line, wide, a), w in [(q, red) for q in S['ink']] + [(q, k * pale * .85) for q in S['jaw']] + [(q, edge) for q in S['edge']]:
        T *= 1 - a * w * pen(line, X, Y, wide, 1.3) * (1 - np.mean(DARK))
    c.tone[i], c.mask[i] = T[:, None] ** (1 + pale[:, None] * hue(head)), M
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
    c.tone[i] = T[:, None] ** (1 + pale[:, None] * hue(head))


def inside(c, shape, head):
    """Lips, gums with a crease above them, palate with its ridges, the floor below the tongue, the soft skin between the jaws, nostrils and the rim of the eye, in colours of their own."""
    P, N, S = c.P, c.N, head.look
    near = np.linalg.norm(P - head.hp(.17, 0), axis=1) < .46
    a, f, u, x = head.mouth(P)
    lay = lambda k, colour: paint(c, np.clip(k, 0, 1) * near, colour, S['muzzle'])
    gum, roof, deep, web = (np.array(S[k]) for k in ('gums', 'palate', 'throat', 'web'))
    back = smoothstep(.22, .09, f)[:, None]
    # the skin between the jaws, in soft folds that run from one jaw to the other
    lip = np.interp(f, *head.lip)
    r = np.hypot(f, u)
    fold = .5 + .5 * np.cos(2 * np.pi * (r + .004 * (a / 20) ** 2) / .0185)
    outer = smoothstep(lip - .035, lip - .022, x)                # on the cheek the two lips run on beside it and meet when the mouth closes: no rose thread is left between them
    half = np.radians(head.open) / 2 * r * 1000                  # millimetres from the middle line of this skin to where it ends
    d = np.abs(np.radians(a + head.open / 2)) * r * 1000
    shuts = smoothstep(.86, .97, head.shuts(f, u))
    k = smoothstep(-24, -19, a) * smoothstep(4, -1, a) * (1 - outer) + outer * smoothstep(half - 3.6, half - 4.8, d) * shuts
    k = k * smoothstep(lip + .024, lip + .018, x) * smoothstep(.150, .110, f) * smoothstep(-.004, .010, f)
    shade = (.88 * smoothstep(.084, .058, f))[:, None]           # dark in the corner: what is left of it in the closed mouth belongs to the line between the lips
    lay(k, (web * (1 - shade) + deep * shade) * (1 - .20 * smoothstep(.45, 1.0, fold))[:, None] * (1 - .45 * (1 - outer) * smoothstep(.090, .040, x))[:, None])
    c.draw(near * outer * smoothstep(half + .4, half - 1.0, d) * smoothstep(half - 5.2, half - 4.0, d) * shuts * smoothstep(.135, .120, f) * .90, head.lips)
    wall = smoothstep(-24, -19, a) * smoothstep(26, 16, a) * smoothstep(lip - .012, lip - .024, x) * smoothstep(.150, .120, f) * smoothstep(.0, .012, f)
    lay(wall, deep)                                          # the wall of the throat between both hollows; no gums there, or they would meet on its middle line
    # the hollows: how far around them a place lies, 0 = the middle of the palate or of the floor, 1 = the height of the lips
    for hollow, floor in ((head.roof, False), (head.floor, True)):
        i = np.flatnonzero(near & (hollow.bounds()[0] - .02 < P).all(1) & (P < hollow.bounds()[1] + .02).all(1))
        q, _, _, R, arc, _ = hollow.local(P[i])
        b = (P[i] - np.stack([np.interp(arc, hollow.arc, hollow.C[:, j]) for j in range(3)], 1)) @ (head.u if not floor else head.hd(np.sin(np.radians(head.open)), np.cos(np.radians(head.open))))
        h = np.degrees(np.arctan2(np.abs(q) / R[:, 0], (-b if floor else b) / (R[:, 2] if floor else R[:, 1]))) / 90
        n = np.stack([(hollow.dist(P[i] + e * .002) - hollow.dist(P[i] - e * .002)) / .004 for e in np.eye(3)], 1)
        k = smoothstep(.0085, .0045, hollow.dist(P[i])) * smoothstep(.15, -.25, (N[i] * n).sum(1)) * smoothstep(1.55, 1.40, h)
        t = back[i]
        ground = (roof if not floor else S['floor'] * np.ones(3)) * (1 - t) + deep * t
        if not floor:                                        # ridges across the palate, bent backwards at the sides
            g = np.mod((arc - .020 * h) / .031, 1)
            ground = ground * (1 - .13 * (smoothstep(.0, .12, g) * smoothstep(.46, .10, g) * smoothstep(.72, .55, h))[:, None])
        tone = ground + (gum * (1 - .35 * t) - ground) * (smoothstep(.62, .70, h) * (1 - wall[i]))[:, None]
        tone = tone * (1 - .34 * (smoothstep(.045, .012, np.abs(h - .655)) * (1 - t[:, 0]))[:, None])          # the crease where the gum begins
        K = np.zeros(len(P)); K[i] = k
        T = np.zeros((len(P), 3)); T[i] = tone
        lay(K, T)
    # the edge of the upper lip is a dark line; the lower lip lies in its shade where the closed mouth hides it
    up_, low_ = -(N @ head.u), N @ head.hd(np.sin(np.radians(head.open)), np.cos(np.radians(head.open)))
    tip = smoothstep(head.tip[0] + .010, head.tip[0] - .004, f)
    line = head.rim_lines()[0]
    d = u - np.interp(f, line[:, 0], line[:, 1])
    on = smoothstep(-8, -5, a) * smoothstep(line[0, 0] - .02, line[0, 0] + .01, f) * (np.abs(d) < .03)
    out = np.maximum(smoothstep(.004, .010, head.roof.dist(P)), 0)
    c.draw(near * on * out * smoothstep(.0075, .0035, d) * smoothstep(.10, .45, up_) * .85, head.lips)
    edge = head.rims()[1]
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(edge, axis=0), axis=1))])
    edge = np.stack([np.interp(np.arange(0, run[-1], .0008), run, edge[:, k]) for k in range(3)], 1)
    i = np.flatnonzero(near & (head.jaw.dist(P) < .02))
    d, at = Nearest(edge).query(P[i] * np.where(P[i, :1] < 0, -1, 1) ** [1, 0, 0])
    f1 = head.hq(c.P1[i])[0]
    out = head.floor.dist(P[i]) - head.floor.dist(edge)[at]                       # on which side of the edge: negative in the mouth
    k = smoothstep(-.0006, .0008, out) * smoothstep(line[0, 0] - .03, line[0, 0] + .02, f1) * smoothstep(.0068, .0050, d)
    c.draw(np.bincount(i, k * .80, len(P)), head.lips)
    # nostril: the drop of the drawing, dark to its bottom
    k, X, Y = seen(c, head)
    k = np.maximum(k, smoothstep(.070, .050, np.linalg.norm(c.P1 - head.nose.c, axis=1)))
    hole = patch(head.look['lines']['nostril'], X, Y, 2.0) * k
    c.tone[:] = c.tone * (1 - .92 * hole[:, None]) + np.array([.20, .10, .13]) * .92 * hole[:, None]
    # the wall of the hole for the eye below the lids; its edge, which looks out beside them, stays skin
    q = P - head.eye
    wall = np.linalg.norm(q, axis=1) - head.r_eye + .008 * smoothstep(.008, .024, -(q @ head.f)) * smoothstep(.016, .006, q @ head.u)          # at the rear corner more of it stays skin, for one looks past the end of the lower lid there
    c.draw(near * smoothstep(.0045, .0015, np.abs(head.socket.dist(P))) * smoothstep(-.003, -.008, wall) * .9, (.28, .14, .16))


def paint(c, k, colour, base):
    """Lay a colour of its own over the skin where k is 1. The skin always takes a colour of the palette; the pale one of the jaw, base, changes it least."""
    k = k[:, None]
    c.mask[:] = c.mask * (1 - k) + k * [0, 1.0, 0, 0]
    c.tone[:] = c.tone * (1 - k) + np.minimum(colour / np.asarray(base, float), 1) * k


def lid_look(k, v, u, main=RED, ink=(.17, .08, .11), ring=(1.0, .97, .90), deep=.36):
    """Mask and shades of the upper (k = 0) or the lower lid on its patch, v from its rim (.3) to the back, u from the front to the rear corner of the eye: a
    dark line along the rim, on the lower lid a pale one behind it that begins below the pupil, then the skin of the face; the upper lid lies in the shade of the brow."""
    u, v = np.meshgrid(u, v)
    d, ink, ring = (v - .3) * 44, np.array(ink), np.array(ring)                  # millimetres from the rim
    lay = lambda A, B, w: A + (B - A) * w[..., None]
    if k == 0:
        end = smoothstep(.84, .94, u)                        # the last of it looks out behind the lower lid, as skin
        g, pale = (deep + (.80 - deep) * smoothstep(9, 26, d)) * (1 - end) + .66 * end, 0 * d
        t = lay(ramp(g, main), ink, smoothstep(7.0, 4.6, d) * (1 - end))
    else:
        wide = 3.4 * smoothstep(.30, .55, u) * smoothstep(.93, .86, u)          # breadth of the pale line
        g = .86 - .26 * smoothstep(9.5, 5.0, d) - .13 * smoothstep(5.0, 2.0, np.abs(d - 15)) * smoothstep(.15, .4, u) * smoothstep(.95, .75, u)
        t = lay(ramp(g, main), ink, smoothstep(3.6 + wide, 2.7 + wide, d))
        pale = smoothstep(1.4, 2.0, d) * smoothstep(2.2 + wide, 1.6 + wide, d) * smoothstep(.4, 1.2, wide)
        t = lay(t, ring, pale)
    return np.stack([pale, 0 * pale, 0 * pale, 0 * pale], -1), t


def paint_tongue(res=256, base=(.77, .51, .52), light=(.89, .64, .63), dark=(.47, .27, .30)):
    """The tongue from above: x across, y from its root to its tip. Two soft halves with a light on each and a dark furrow between them."""
    v, u = (np.indices((res, res)) + .5) / res
    x = np.abs(u - .5) * 2 / np.interp(v, [0, .6, .85, 1.0], [.86, .80, .55, .30])          # across the tongue, whose width falls towards the tip
    L = lambda A, B, k: A + (np.asarray(B, float) - A) * k[..., None]
    T = np.tile(np.asarray(base, float), (res, res, 1))
    T = L(T, light, .85 * smoothstep(.16, .34, x) * smoothstep(.78, .50, x) * smoothstep(.10, .35, v))
    T = L(T, dark, .80 * smoothstep(.13, .02, x) * smoothstep(1.0, .80, v))
    T = L(T, dark, .55 * smoothstep(.80, 1.05, x))
    T = T * (1 - .42 * smoothstep(.34, .02, v))[..., None]
    return np.round(np.clip(np.dstack([T, np.ones((res, res))]), 0, 1) * 255).astype(np.uint8)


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
