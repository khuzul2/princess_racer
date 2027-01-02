"""
tailored_coats.py - The patterns of the coats, jackets, capelets and the boa, on the dress form of tailoring.py.

`PIECES` names one function per item. fit_garment_to_princess.py calls it with a Tailor. Tails and capes that
hang free are still cut by the garment builder there (t.gb): the cloth physics of the game carries them.
"""

import math

import numpy as np
from mathutils import Vector

import tailored_tops as tops
from tailoring import PLAIN, PLAIN_SIZE, PRIMARY, SECONDARY, TRIM, Cut, Edge, Rest, arc, resample, smooth, unit

OPEN = dict(neck_f=[(0.050, 1.318), (0.056, 1.334), (0.062, 1.35)], neck_b=[(0.0, 1.338), (0.035, 1.341), (0.062, 1.35)])
ROOM = lambda w, top: 0.0090 * smooth(0.02, 0.12, w) * smooth(0.62, 0.34, w) * smooth(0.08, 0.50, top)      # for puff sleeves under the coat
GOLD, PLAIN_CLOTH, LINING = (0.0, 1.0), (0.0, 0.0), (1.0, 0.0)        # the three colours for the garment builder


# =============================================================================
# SHARED PARTS
# =============================================================================

def _coat(t, hem, opening, wrist, puff=None, folds=None, off=0.0, pal=PRIMARY, sleeve_pal=PRIMARY, hips=0.0, under=1.192, snug=0.0, bodice_off=0.0):
    """
    Bodice and sleeves of an open coat in one piece. hem: height, opening: x of the front edges at the hem and
    over the chest, wrist: where the sleeves end. Returns the cut, the edge round the whole opening and the ends of the sleeves.
    """
    lengths = (0.105, 0.150, 0.200, 0.250, 0.300, 0.345, 0.385, wrist)
    low, high = opening
    cut = Cut(t.form, hem=[(0, hem), (90, hem), (180, hem)], **OPEN, tip=0.118, under=under, nc=10, nr=17,
              open_f=[(low, hem), (0.5 * (low + high), 1.08), (high, 1.20), (0.5 * (high + 0.050), 1.27), (0.050, 1.318)], sleeves=lengths)
    pit = lambda q: np.exp(-((np.linalg.norm(np.stack([np.abs(q[:, 0]) - 0.124, q[:, 1] - 0.020, q[:, 2] - 1.210], 1), axis=1)) / 0.022) ** 2)
    cut.ease(lambda q: t.off + off + bodice_off * (smooth(1.275, 1.310, q[:, 2]) + smooth(1.165, 1.125, q[:, 2])) + hips * smooth(1.055, 0.995, q[:, 2]) - snug * pit(q)
             + 0.0040 * np.exp(-(q[:, 0] / 0.040) ** 2 - ((q[:, 2] - 1.178) / 0.050) ** 2) * (q[:, 1] < 0.0)).taut(0.012)
    t.top(cut, pal)
    ends = []
    for s in (1, -1):
        p, n, q = t.sleeve(s, cut, t.off + off - 0.0025, puff, folds)
        t.laid.append(np.concatenate([p, p[:, :1]], axis=1))
        ends.append(t.tube(p, n, q, turns=0.5, pal=sleeve_pal)[1])
    t.lie_on_cloth()
    parts = [cut.edge("front"), cut.edge("neck"), cut.edge("front-")]
    glue = lambda k: np.vstack([getattr(parts[0], k)[:-1], getattr(parts[1], k), getattr(parts[2], k)[::-1][1:]])
    p, n, way = glue("p"), unit(glue("n")), glue("way")
    line, turn = p.copy(), n.copy()
    for _ in range(3):                                                # at right angles to the line, without a jump at the corners
        line[1:-1], turn[1:-1] = 0.25 * (line[:-2] + 2.0 * line[1:-1] + line[2:]), unit(turn[:-2] + 2.0 * turn[1:-1] + turn[2:])
    square = np.cross(unit(np.gradient(line, axis=0)), turn)
    square = unit(square * np.sign((square * way).sum(1, keepdims=True)))
    square[:3], square[-3:] = way[:3], way[-3:]
    return cut, Edge(p, p - 0.01 * square, n, glue("q"), False), ends


def _wrist(t, a0, a1, off, thick=0.0034, pal=SECONDARY, flare=0.0, cords=TRIM, buttons=0):
    """Turned-back cuffs with a cord on both edges."""
    for s in (1, -1):
        t.cuff(s, a0, a1, off, thick, pal=pal, flare=flare, n=18, rows=1)
        for a, h in ((a0, off + thick * 0.8), (a1, off + thick * 0.8 + flare)):
            if cords is not None:
                ring, out = t.form.arm_ring(s, a, 15)
                with t.on("shirt"):
                    t.rope(ring + out * h, out, 0.0017, cords, closed=True, foot=ring, sides=4)
        for k in range(buttons):
            ring, out = t.form.arm_ring(s, a0 + (a1 - a0) * (k + 1.0) / (buttons + 1.0), [math.radians(178)])
            t.button(ring[0] + out[0] * (off + thick), out[0], 0.0052)


def _plain_weave(t, first):
    """
    UVs of a tail or cape: the embroidered band of the atlas would be drawn out to several times its height.
    The clean cloth of the atlas covers it instead, and the wave band keeps to the hem.
    """
    bm = t.gb.bm
    bm.faces.ensure_lookup_table()
    layer = bm.loops.layers.uv[0]
    for face in bm.faces[first:]:
        for loop in face.loops:
            v = loop[layer].uv.y
            loop[layer].uv.y = float(np.interp(v, (0.0, 0.10, 0.90, 1.0), (0.0, 0.25, 0.83, 1.0)))


def _tails(t, z_hem, angle, flare, pal):
    """Coat tails of the garment builder, from under the waistband down. Returns the heights for the cloth cage."""
    gb = t.gb
    first = len(gb.bm.faces)
    before, gb.base_offset = gb.base_offset, t.off - 0.0060
    gb.add_open_coat_skirt(z_waist=0.985, z_hem=z_hem, open_front_rad=angle, flare=flare, n_u_side=14, n_v=9, uv2_fn=lambda co, u, v: pal(u, v))
    gb.base_offset = before
    _plain_weave(t, first)
    return 0.985, z_hem, 1.30, 0.14


def _waistband(t, cut, width, pal, buckle=False):
    """Belt over the seam between bodice and tails."""
    e = cut.edge("hem")
    p = resample(e.p + e.way * 0.0, 64)
    t.strap(np.array([t.base.project(x + np.array([0.0, 0.0, width * 0.42]))[0] for x in p]), width, 0.0030, pal=pal, keep=36)
    return e


def _strip(t, rings, outs, feet, pal, tips, seed=1, mat="mat_cloth"):
    """
    Fur: rings of pointed tufts that overlap like the feathers of a bird. rings [(points at the root, points at
    the tips)], outs the directions away from the middle, feet the points of the body that each ring follows.
    """
    rnd = np.random.default_rng(seed)
    for (root, tip), out, foot in zip(rings, outs, feet):
        m, k = len(root), 2 * tips + 1
        share = np.cumsum(np.concatenate([[0.0], 1.0 + 0.45 * rnd.uniform(-1, 1, k - 1)]))
        share = (share / share[-1] + rnd.uniform()) * m
        pick = lambda x: np.stack([np.interp(share % m, np.arange(m + 1), np.append(x[:, j], x[0, j])) for j in range(3)], 1)
        a, b, o, f = pick(root), pick(tip), unit(pick(out)), pick(foot)
        long = np.where(np.arange(k) % 2 == 1, 1.0 + 0.40 * rnd.uniform(-1, 1, k), 0.30 + 0.15 * rnd.uniform(-1, 1, k))
        long[-1] = long[0]
        end = a + (b - a) * long[:, None]
        mid = 0.5 * (a + end) + o * 0.10 * np.linalg.norm(end - a, axis=1)[:, None]
        p = np.stack([a, mid, end])
        q, n, _, _ = t.form.whole.near(p.reshape(-1, 3))              # no tip sinks into the body
        p = p + (n * np.maximum(0.0035 - ((p.reshape(-1, 3) - q) * n).sum(1, keepdims=True), 0.0)).reshape(p.shape)
        p[:, -1] = p[:, 0]
        uv = np.stack(np.broadcast_arrays(PLAIN[0] + np.linspace(0, PLAIN_SIZE, k)[None], PLAIN[1] + np.array([0.0, 0.002, 0.004])[:, None]), axis=-1)
        t._loop(p, uv, np.stack([o] * 3), pal, mat, np.stack([f] * 3))


def _fur_roll(t, path, normal, radius, step=0.0135, pal=SECONDARY, tips=9, sides=14, feet=None, flip=None, seed=1):
    """Roll of fur along a line of points in its middle. radius: of the share of the line; flip: share where the hair turns round."""
    run = arc(path)
    n = max(4, int(round(run[-1] / step)))
    at = np.linspace(0.0, run[-1], n + 1)
    pick = lambda x: np.stack([np.interp(at, run, np.asarray(x, dtype=float)[:, j]) for j in range(3)], 1)
    p, nn = pick(path), pick(normal)
    f = p if feet is None else pick(feet)
    way = unit(np.gradient(p, axis=0))
    nn = unit(nn - way * (nn * way).sum(1, keepdims=True))
    side = np.cross(way, nn)
    ang = 2.0 * math.pi * np.arange(sides) / sides
    rings, outs, foot = [], [], []
    for i in range(n + 1):
        x = at[i] / run[-1]
        r = radius(x) if callable(radius) else radius
        o = np.cos(ang)[:, None] * nn[i] + np.sin(ang)[:, None] * side[i]
        d = way[i] * (-1.0 if flip is not None and x < flip else 1.0)
        rings.append((p[i] + o * r * 0.62, p[i] + o * r * 1.10 + d * 0.5 * (step + 0.0165) * 2.1))
        outs.append(o)
        foot.append(np.repeat(f[i][None], sides, 0))
    _strip(t, rings, outs, foot, pal, tips, seed)
    core = np.stack([p + (np.cos(a) * nn + np.sin(a) * side) * (0.66 * np.array([radius(x / run[-1]) if callable(radius) else radius for x in at]))[:, None] for a in 2.0 * math.pi * np.arange(9) / 8.0])
    o = np.stack([np.cos(a) * nn + np.sin(a) * side for a in 2.0 * math.pi * np.arange(9) / 8.0])
    uv = np.stack(np.broadcast_arrays(PLAIN[0] + np.linspace(0, PLAIN_SIZE, n + 1)[None], PLAIN[1] + np.linspace(0, 0.004, 9)[:, None]), axis=-1)
    t._loop(core, uv, o, pal, "mat_cloth", np.stack([f] * 9))


def _fur_cuff(t, s, a0, a1, off, pal=SECONDARY, tips=7, seed=3, loft=0.0115, core=0.0060):
    rings, outs, feet = [], [], []
    for a in np.linspace(a0, a1, 3):
        q, o = t.form.arm_ring(s, a, 16)
        d = t.form.limb(s, a)[1]
        rings.append((q + o * off, q + o * (off + loft) + d * 0.022))
        outs.append(o)
        feet.append(q)
    t.cuff(s, a0, a1 + 0.012, off, core, n=14, pal=pal, rows=0)
    with t.on("shirt"):
        _strip(t, rings, outs, feet, pal, tips, seed)


def _yoke(t, front, back, a, off, lift=0.0, rows=5, pal=PRIMARY, mat="mat_cloth", neck=1.338, n=64, v=(-0.95, -0.20)):
    """Shoulder cape closed all round, from the neck over both shoulders. lift: how far its edge stands off. Returns its lower edge."""
    line = tops._off_shoulder_line(t, front, back, a, n)[0]
    form, inner = t.form, []
    for _ in range(25):                                               # an even line without corners at the arms
        line = form.shirt.near(0.25 * (np.roll(line, 1, 0) + 2.0 * line + np.roll(line, -1, 0)))[0]
    for p in line:                                                    # the same directions round the neck
        d = unit(np.array([p[0], p[1] + 0.008, 0.0]))
        dip = 0.5 * (1.0 + d[1])
        inner.append(form._cast(form.whole, np.array([0.0, -0.008, neck + 0.010 - 0.022 * dip]) + 0.12 * d, -d))
    inner = np.array(inner)
    grid = []
    for k in range(rows + 1):
        f = k / float(rows)
        grid.append(form.shirt.near(inner + (line - inner) * f)[0] if k else inner)
    q = np.array(grid)
    for _ in range(4):                                                # without folds of its own
        q[1:-1] = form.shirt.near(0.25 * (np.roll(q, 1, 1) + np.roll(q, -1, 1) + np.concatenate([q[:1], q[:-1]]) + np.concatenate([q[1:], q[-1:]]))[1:-1].reshape(-1, 3))[0].reshape(rows - 1, n, 3)
    m = form.shirt.near(q.reshape(-1, 3))[1].reshape(q.shape)
    f = np.linspace(0.0, 1.0, rows + 1)[:, None]
    from tailoring import cover
    high = off + lift * f ** 1.6 + np.zeros(q.shape[:2])
    p = q + m * high[..., None]
    wrap = lambda x: np.concatenate([x, x[:, :1]], axis=1)
    p = p + m * wrap(np.zeros(q.shape[:2]))[:, :-1, None]
    up = cover([wrap(p)], [wrap(m)], form.shirt, [wrap(high - 0.0020)])[0][:, :-1]
    p = p + m * up[..., None]
    with t.on("shirt"):
        u = np.linspace(0.0, 1.0, n + 1)
        uv = np.stack(np.broadcast_arrays(u[None], np.linspace(v[1], v[0], rows + 1)[:, None]), axis=-1)
        t._loop(wrap(p), uv, wrap(m), pal, mat, wrap(q))
    t.laid.append(wrap(p))
    return Edge(p[-1], p[-2], m[-1], q[-1], True), Edge(p[0], p[1], m[0], q[0], True)


def _cape(t, tuck, off, **shape):
    """Cape of the garment builder whose upper edge lies under the shoulder piece, from the height tuck on."""
    bm = t.gb.bm
    first, faces = len(bm.verts), len(bm.faces)
    t.gb.add_dorsal_cape(y_back_bot=-0.27 if "swallowtail_notch" in shape else -0.29, **shape)
    _plain_weave(t, faces)
    bm.verts.ensure_lookup_table()
    for vert in bm.verts[first:]:
        f = float(smooth(tuck - 0.062, tuck - 0.018, vert.co.z))
        if f > 0.0:
            q, n, _, _ = t.form.shirt.near([tuple(vert.co)])
            depth = 0.0012 * (vert.co.y > q[0][1])
            vert.co = vert.co.lerp(type(vert.co)(q[0] + n[0] * (off - depth)), f)


# =============================================================================
# COATS
# =============================================================================

def _cavalier_longcoat(t):
    puff = lambda w, top: (0.002 + 0.006 * top) * smooth(0.0, 0.2, w) * smooth(1.0, 0.7, w) + ROOM(w, top)
    cut, e, ends = _coat(t, 0.962, (0.060, 0.072), 0.400, puff, hips=0.0080)
    cage = _tails(t, 0.34, 0.42, 0.18, lambda u, v: GOLD if v > 0.92 or u < 0.05 or u > 0.95 else PLAIN_CLOTH)
    t.lip(e)
    t.band(e, lambda f: 0.016 + 0.034 * math.exp(-((min(f, 1.0 - f) - 0.36) / 0.060) ** 2), SECONDARY, lift=0.0023, steps=4, fine=1)
    t.piping(e, 0.0026, fine=1)
    t.lie_on_cloth()
    _waistband(t, cut, 0.026, TRIM)
    _wrist(t, 0.335, 0.418, t.off + 0.0035, 0.0036, SECONDARY, 0.002, buttons=1)
    for s in (1, -1):                                                 # gold buttons down both fronts
        for z in (1.01, 1.065, 1.12):
            at, n = t.base.project(t.form.front(s * (0.084 + 0.05 * (z - 1.0)), z))
            t.button(at + n * 0.0008, n, 0.0066)
        tops._epaulette(t, s, t.off + 0.0045, pal=SECONDARY)
    return cage


def _matador_bolero(t):
    puff = lambda w, top: (0.001 + 0.022 * top) * smooth(0.0, 0.14, w) * smooth(0.62, 0.34, w)
    cut, e, ends = _coat(t, 1.070, (0.072, 0.072), 0.392, puff, (5, lambda w: 0.0024 * smooth(0.10, 0.20, w) * smooth(0.55, 0.35, w)), under=1.196, snug=0.008, bodice_off=0.0032)
    hem = cut.edge("hem")
    t.lip(hem)
    t.lip(e)
    t.band(hem, 0.024, TRIM, flower=0.050)
    t.band(e, 0.026, TRIM, flower=0.050, fine=1, lift=0.0022)
    t.piping(hem, 0.0024, fine=1)
    t.piping(e, 0.0024, fine=1)
    _wrist(t, 0.345, 0.400, t.off - 0.0005, 0.0026, TRIM)
    for s in (1, -1):
        tops._wrist_frill(t, s, 0.398, t.off - 0.0005, 0.024, 9, 0.0060, rows=2, per_wave=4, pal=SECONDARY, flare=0.3)
        tops._epaulette(t, s, t.off + 0.0085, pal=TRIM, fringe=TRIM)
        for z in (1.125, 1.165, 1.205):                               # buttons on both fronts
            at, n = t.base.project(t.form.front(s * 0.104, z))
            t.button(at + n * 0.0006, n, 0.0056)


def _courser_duster(t):
    puff = lambda w, top: (0.002 + 0.004 * top) * smooth(0.0, 0.2, w) + ROOM(w, top)
    cut, e, ends = _coat(t, 0.962, (0.056, 0.070), 0.402, puff, hips=0.0080, off=0.0025)
    cage = _tails(t, 0.36, 0.38, 0.16, lambda u, v: LINING if v > 0.88 else PLAIN_CLOTH)
    t.lip(e)
    t.band(e, lambda f: 0.012 + 0.030 * math.exp(-((min(f, 1.0 - f) - 0.36) / 0.060) ** 2), SECONDARY, lift=0.0022, steps=4, fine=1)
    t.piping(e, 0.0021, TRIM, fine=1)
    t.lie_on_cloth()
    _waistband(t, cut, 0.028, SECONDARY)
    _wrist(t, 0.345, 0.414, t.off + 0.0042, 0.0030, SECONDARY, 0.003)
    for s in (1, -1):                                                 # buckled straps on chest and sleeves
        t.strap(t.form.lay([t.form.ridge(s * x) for x in (0.066, 0.085, 0.108)], 20), 0.030, 0.0026, pal=SECONDARY, keep=7)
        for z in (1.035, 1.105):
            tops._buckled_strap(t, [t.base.project(t.form.front(s * x, z))[0] for x in np.linspace(0.064, 0.064 + (0.036 if z < 1.06 else 0.026), 9)], 0.016, (0.022, 0.024), keep=6)
    return cage


def _captain_shearling(t):
    puff = lambda w, top: (0.003 + 0.005 * top) * smooth(0.0, 0.2, w) + ROOM(w, top)
    cut, e, ends = _coat(t, 0.962, (0.064, 0.080), 0.392, puff, hips=0.0080)
    cage = _tails(t, 0.40, 0.44, 0.15, lambda u, v: LINING if v > 0.88 or u < 0.05 or u > 0.95 else PLAIN_CLOTH)
    t.lip(e)
    _waistband(t, cut, 0.026, TRIM)
    fat = lambda f: 0.0125 + 0.0075 * float(smooth(0.26, 0.44, min(f, 1.0 - f)))
    k = np.linspace(0.0, 1.0, len(e.p))
    _fur_roll(t, e.p + e.n * (0.5 * np.array([fat(x) for x in k]))[:, None], e.n, fat, 0.0300, tips=6, sides=12, feet=e.q, flip=0.5)
    for s in (1, -1):
        _fur_cuff(t, s, 0.386, 0.412, t.off + 0.0015)
        for z in (1.04, 1.11):
            at, n = t.base.project(t.form.front(s * 0.100, z))
            t.button(at + n * 0.0006, n, 0.0070, pal=TRIM)
    return cage


def _racing_bomber(t):
    puff = lambda w, top: 0.014 * np.sin(math.pi * min(1.0, w * 1.02)) ** 0.8 * (0.10 + 0.90 * top + 0.45 * (1.0 - top) * smooth(0.15, 0.40, w)) + 0.5 * ROOM(w, top)
    cut, e, ends = _coat(t, 1.040, (0.060, 0.064), 0.388, puff, (4, lambda w: 0.0016 * smooth(0.6, 0.9, w)), off=0.0015, hips=0.0080, under=1.212)
    sleeves = {1: t.laid[-2], -1: t.laid[-1]}
    hem = cut.edge("hem")
    t.lip(hem)
    t.lip(e)
    t.band(hem, 0.034, SECONDARY, steps=3, lift=0.0020)
    t.band(e, 0.010, TRIM, fine=1)
    t.piping(e, 0.0022, TRIM, fine=1)
    t.lie_on_cloth()
    p = resample(hem.p, 90)
    for z in (0.006, 0.026):                                          # ribs of the knitted hem
        t.rope(np.array([t.base.project(x + np.array([0.0, 0.0, z]))[0] for x in p[1:-1:2]]), resample(hem.n, 90)[1:-1:2], 0.0016, TRIM, sides=4)
    neck = cut.edge("neck")
    k = len(neck.p)
    t.rope(resample(neck.p + neck.n * 0.0030 + np.array([0.0, 0.0, 0.0040]), 26), resample(neck.n, 26), 0.0078 * np.minimum(1.0, 0.12 + 0.5 * np.minimum(np.arange(26), np.arange(26)[::-1])) ** 0.5, SECONDARY, sides=8, foot=resample(neck.q, 26))
    _wrist(t, 0.374, 0.416, t.off + 0.0004, 0.0030, SECONDARY)
    for s in (1, -1):
        sleeve = sleeves[s]                                           # stripes down the sleeves, along their threads
        for k in (-1, 1):
            c = (sleeve.shape[1] - 1) // 2 + k
            line = resample(sleeve[2:-3, c] * 0.72 + sleeve[2:-3, c - k] * 0.28, 24)
            with t.on("shirt"):
                t.strap(line, 0.0090, 0.0013, pal=TRIM, keep=12)
    at, n = t.base.project(t.form.front(0.098, 1.165))
    t.star(at + n * 0.0010, n, (0.0, 0.0, 1.0), 0.0160, 0.0160, 0.0040, pal=TRIM)


def _swallowtail_capelet(t):
    hem, neck = _yoke(t, 1.235, 1.235, 0.060, t.off + 0.0030, 0.010, rows=7, v=(-0.90, -0.30))
    t.lie_on_cloth()
    t.lip(hem)
    t.band(hem, 0.022, TRIM, flower=0.050, lift=0.0020, steps=4)
    t.piping(hem, 0.0024)
    t.piping(neck, 0.0030)
    _cape(t, 1.250, t.off - 0.0010, z_top=1.30, z_bot=0.72, width_top=0.13, width_bot=0.32, n_u=18, n_v=12, mat="mat_cloth", swallowtail_notch=0.20,
          uv2_fn=lambda co, u, v: GOLD if v > 0.88 else (LINING if abs(u - 0.5) < 0.08 else PLAIN_CLOTH))
    at, n = t.base.project(t.form.front(0.0, 1.302))
    t.gem(at + n * 0.0020, n, (0.0, 0.0, 1.0), 0.0150, 0.0175, 0.0080, pal=SECONDARY)
    return 0.99, 0.34, 1.30, 0.72


def _winged_surcoat(t):
    form = t.form
    hem, neck = _yoke(t, 1.268, 1.268, 0.020, t.off + 0.0010, 0.0, rows=5, mat="mat_metal", v=(-0.45, -0.40))
    t.lie_on_cloth()
    t.lip(hem, pal=TRIM)
    t.piping(hem, 0.0028, mat="mat_metal")
    t.piping(neck, 0.0034, mat="mat_metal")
    for s in (1, -1):
        ang = np.linspace(math.pi - 1.75, math.pi + 1.75, 15)
        for k, (a0, a1, h0, h1) in enumerate(((0.108, 0.158, 0.0165, 0.0185), (0.066, 0.122, 0.0200, 0.0225), (0.004, 0.082, 0.0180, 0.0265))):
            rows, outs, foot = [], [], []
            reach = 1.0 - 0.10 * k
            for f in (0.0, 0.33, 0.66, 1.0):
                x = math.pi + (ang - math.pi) * reach
                a = a0 + (a1 - a0) * f
                q, o = form.arm_ring(s, a, x)
                sag = 0.010 * f * np.cos((x - math.pi) / 1.75 * math.pi * 0.5)          # the lower edge comes to a soft point
                rows.append(q + o * (h0 + (h1 - h0) * f) + form.limb(s, a)[1] * sag[:, None])
                outs.append(o)
                foot.append(q)
            rows, outs, foot = np.array(rows), np.array(outs), np.array(foot)
            with t.on("shirt"):
                uv = np.stack(np.broadcast_arrays(PLAIN[0] + np.linspace(0, PLAIN_SIZE, 15)[None], PLAIN[1] + np.linspace(0, 0.004, 4)[:, None]), axis=-1)
                t._loop(rows, uv, outs, PRIMARY, "mat_metal", foot)
                rim = np.vstack([rows[:, 0][:-1], rows[-1], rows[:, -1][::-1][1:]])
                t.rope(rim, np.vstack([outs[:, 0][:-1], outs[-1], outs[:, -1][::-1][1:]]), 0.0024, TRIM, "mat_metal", sides=5,
                       foot=np.vstack([foot[:, 0][:-1], foot[-1], foot[:, -1][::-1][1:]]))
            t.laid.append(rows)
        t.lie_on_cloth()
        with t.on("shirt"):                                           # wing that sweeps up and back from the plate
            q, o = form.arm_ring(s, 0.060, [math.pi * 1.06])
            t._hold = q[0]
            t.wing(q[0] + o[0] * 0.022, unit(np.array([s * 0.9, -0.1, 0.5])), 0.085, ((5, 1.0, 0.0, TRIM), (4, 0.62, 0.003, SECONDARY)))
            t._hold = None
    at, n = t.base.project(form.front(0.0, 1.296))
    t.gem(at + n * 0.0016, n, (0.0, 0.0, 1.0), 0.0120, 0.0150, 0.0070, pal=SECONDARY)
    _cape(t, 1.236, t.off - 0.0035, z_top=1.31, z_bot=0.24, width_top=0.12, width_bot=0.38, n_u=18, n_v=19, mat="mat_cloth", split_center=True,
          uv2_fn=lambda co, u, v: GOLD if (v > 0.90 or u < 0.07 or u > 0.93) else PLAIN_CLOTH)
    return 0.99, 0.34, 1.30, 0.24


def _fairy_shawl(t):
    """Two pairs of sheer wings of the garment builder that hang from a fine gold chain."""
    form, gb = t.form, t.gb
    before, gb.base_offset = gb.base_offset, 0.0145
    def _ss_cape(e0: float, e1: float, val: float) -> float:
        t = max(0.0, min(1.0, (val - e0) / max(1e-6, e1 - e0)))
        return t * t * (3.0 - 2.0 * t)
    z_cape_top, z_cape_bot = 1.31, 0.48
    for l_idx, (z_t, z_b, max_x, petals) in enumerate([(1.308, 0.48, 0.36, 4), (1.302, 0.70, 0.28, 5)]):
        for sgn in (-1.0, 1.0):
            grid = []
            for r in range(8):
                tv = r / 7.0
                row = []
                for c in range(18):
                    tu = c / 17.0
                    x_top = sgn * (0.012 + 0.128 * tu)
                    x_bot = sgn * (0.015 + (max_x - 0.015) * (tu ** 0.92))
                    x = x_top + (x_bot - x_top) * (tv ** 0.85)
                    petal_wave = 0.042 * abs(math.sin(tu * math.pi * petals))
                    z_hem = z_b + 0.08 * (1.0 - tu) - petal_wave
                    z = z_t + (z_hem - z_t) * tv
                    # Clear lowered 22 deg POSE_ROYAL_IDLE arms/puff-sleeves & sweep smoothly over rear bustle (-0.30..-0.34 m)
                    arm_clr_y = -0.045 * _ss_cape(0.13, 0.24, abs(x)) * _ss_cape(0.75, 1.15, z)
                    y_base = -0.062 - 0.018 * l_idx - 0.245 * (tv ** 1.05) - 0.032 * (1.0 - tu) * tv + arm_clr_y
                    billow = -0.014 * tv * math.sin(tu * math.pi * petals * 1.5)
                    row.append(gb.ref.push_outside_body(Vector((x, y_base + billow, z)), 0.018))
                grid.append(row)
            gb.add_quad_grid(
                grid, closed_u=False, mat="mat_sheer",
                uv2_fn=lambda co, u, v: (0.0, 1.0) if (v >= 0.88 or v <= 0.06) else (0.0, 0.0),
                uv_y_range=(0.0, 1.0), wtag=5, double_sided=False, flip_normal=(sgn < 0),
                rolled_lip_mm=gb.rolled_lip_mm * 0.75, lip_inward=True,
            )
    gb.base_offset = before
    half = lambda s: [form.ridge(s * 0.118), form.back(s * 0.118, 1.292), form.back(s * 0.060, 1.302)]
    line = form.lay([form.front(0.0, 1.286), form.front(0.045, 1.312)] + half(1) + [form.back(0.0, 1.304)] + half(-1)[::-1] + [form.front(-0.045, 1.312)],
                    72, form.shirt, closed=True, ease=8)
    n = form.shirt.near(line)[1]
    off = t.off + 0.0012 + 0.0085 * smooth(0.0, -0.050, line[:, 1])
    with t.on("shirt"):
        t.rope(line + n * off[:, None], n, 0.0025, TRIM, "mat_metal", sides=5, closed=True, foot=line)
        for s in (1, -1):                                             # a second chain that hangs lower in front
            swag = form.lay([form.front(s * 0.012, 1.280), form.front(s * 0.052, 1.262), form.front(s * 0.092, 1.290), form.ridge(s * 0.112)], 20, form.shirt, ease=6)
            m = form.shirt.near(swag)[1]
            t.rope(swag + m * (t.off + 0.0005), m, 0.0015, TRIM, "mat_metal", sides=4, foot=swag)
            for k in (4, 7, 10, 13):
                t.button(swag[k] + m[k] * (t.off + 0.0005), m[k], 0.0036, 0.0036, SECONDARY)
    at, m = form.front(0.0, 1.290), np.array([0.0, 0.92, 0.39])
    t._hold = at
    t.gem(at + m * (t.off + 0.0010), m, (0.0, 0.0, 1.0), 0.0125, 0.0155, 0.0070, pal=PRIMARY)
    for x, z in ((-0.009, -0.020), (0.0, -0.026), (0.009, -0.020)):
        t.button(at + m * (t.off + 0.0010) + np.array([x, 0.0, z]), m, 0.0034, 0.0036, TRIM)
    t._hold = None
    return 0.99, 0.34, z_cape_top, z_cape_bot


def _fur_boa(t):
    form = t.form
    half = lambda s: [form.front(s * x, z) for x, z in ((0.050, 1.085), (0.060, 1.13), (0.068, 1.185), (0.072, 1.245), (0.072, 1.30))] + [form.ridge(s * 0.070)]
    points = half(1) + [form.back(s * x, z) for s, x, z in ((1, 0.045, 1.338), (1, 0.0, 1.330), (-1, 0.045, 1.338))] + half(-1)[::-1]
    line = form.lay(points, 160, form.whole, ease=6)
    n = form.whole.near(line)[1]
    for _ in range(40):
        n[1:-1] = unit(n[:-2] + 2.0 * n[1:-1] + n[2:])
    r = lambda f: 0.0150 + 0.0100 * math.sin(math.pi * min(1.0, max(0.0, 0.06 + 0.88 * f))) ** 0.5
    k = np.linspace(0.0, 1.0, len(line))
    path = line + n * (t.off + 0.72 * np.array([r(x) for x in k]))[:, None]
    for _ in range(12):
        path[1:-1] = 0.25 * path[:-2] + 0.5 * path[1:-1] + 0.25 * path[2:]
    _fur_roll(t, path, n, r, 0.0165, pal=PRIMARY, tips=10, sides=14, feet=line, flip=0.5)
    y = form.front(0.0, 1.222)[1] + t.off + 0.018
    ribbon = np.array([(x, y - 2.2 * x * x + 0.004, 1.222 + 1.2 * x * x) for x in np.linspace(-0.060, 0.060, 9)])
    t._hold = form.front(0.0, 1.222)
    t.rope(ribbon, (0.0, 1.0, 0.0), 0.0046, SECONDARY, sides=6)
    t._hold = None
    at = np.array([0.0, y + 0.0085, 1.222])
    t.bow(at, (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.034, pal=SECONDARY, knot=TRIM, tails=1.6)


PIECES = {
    "outer_01a_open_cavalier_longcoat": _cavalier_longcoat,
    "outer_03b_cropped_matador_bolero": _matador_bolero,
    "outer_04a_courser_splittail_duster": _courser_duster,
    "outer_05b_woodland_swallowtail_capelet": _swallowtail_capelet,
    "outer_06a_gossamer_fairy_shawl": _fairy_shawl,
    "outer_07a_sky_captain_shearling_coat": _captain_shearling,
    "outer_08a_valkyrie_winged_surcoat": _winged_surcoat,
    "outer_09a_cropped_racing_bomber": _racing_bomber,
    "outer_09b_fluffy_fur_boa_stole": _fur_boa,
}
