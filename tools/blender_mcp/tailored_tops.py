"""
tailored_tops.py - The patterns of the shirts, corsets and coats, laid on the dress form of tailoring.py.

`PIECES` names one function per item. fit_garment_to_princess.py calls it with a Tailor.
"""

import math

import numpy as np

from tailoring import PRIMARY, SECONDARY, TRIM, Cut, Panel, Rest, Tube, arc, curve, fair, smooth, unit

CREW = dict(neck_f=[(0.0, 1.306), (0.017, 1.3065), (0.036, 1.315), (0.052, 1.334), (0.060, 1.35)], neck_b=[(0.0, 1.340), (0.035, 1.343), (0.060, 1.35)])
HIGH = dict(neck_f=[(0.0, 1.318), (0.030, 1.327), (0.046, 1.35)], neck_b=[(0.0, 1.343), (0.030, 1.347), (0.046, 1.35)])


# =============================================================================
# SHARED PARTS
# =============================================================================

def _collar(t, cut, height, off, lean=0.0, rows=3, pal=PRIMARY, mat="mat_cloth", v=(-0.76, -0.17), dip=0.020):
    """Standing collar from the neckline up the neck. lean: how far its top stands off, dip: lower in front."""
    e = cut.edge("neck")
    form = t.form
    mid = e.q.mean(0)
    ang = np.arctan2(e.q[:, 0], e.q[:, 1] - mid[1])
    p, n, q = [], [], []
    for k in range(rows + 1):
        f = k / float(rows)
        ring, out = [], []
        for i, a in enumerate(ang):
            z = e.q[i, 2] + (height - dip * 0.5 * (1.0 + math.cos(a)) - e.q[i, 2]) * f
            c = np.array([0.0, float(np.interp(z, (1.32, 1.36, 1.40), (-0.004, -0.010, -0.010))), z])
            d = np.array([math.sin(a), math.cos(a), 0.0])
            ring.append(form._cast(form.whole, c + 0.12 * d, -d))
            out.append(d)
        ring, out = np.array(ring), np.array(out)
        if k == 0:
            ring = e.q
        q.append(ring)
        n.append(unit(e.n * (1.0 - f) + out * f) if k else e.n)
    q, n = np.array(q), np.array(n)
    f = np.linspace(0.0, 1.0, rows + 1)[:, None, None]
    start = ((e.p - e.q) * e.n).sum(1)[None, :, None]
    p = q + n * (start * (1.0 - f) + off * f + lean * f ** 1.5)
    p[0] = e.p
    return t.tube(p, n, q, pal, mat, v=v, crisp=True)[1]


def _front(t, x, z):
    """Point on the cloth and its normal, seen from the front."""
    return t.base.project(t.form.front(x, z))


def _sleeves(t, cut, off, puff=None, folds=None, **more):
    """Both sleeves of a Cut. Returns their lower edges."""
    ends = []
    for s in (1, -1):
        p, n, q = t.sleeve(s, cut, off, puff, folds)
        t.laid.append(np.concatenate([p, p[:, :1]], axis=1))
        ends.append(t.tube(p, n, q, turns=0.5, **more)[1])
    return ends


def _shoulder_strap(t, s, pts, width, off, thick=0.0016, pal=PRIMARY, keep=14):
    """Flat strap over the shoulder. pts: ("f", x, z) from the front, ("r", x) on the shoulder, ("b", x, z) from behind."""
    form = t.form
    at = {"f": lambda x, z: form.front(s * x, z), "b": lambda x, z: form.back(s * x, z), "r": lambda x: form.ridge(s * x)}
    line = form.lay([at[k[0]](*k[1:]) for k in pts], 40)
    t.strap(line, width, thick, pal=pal, surface=Rest(form.whole, off), keep=keep)
    return line


def _wrist_frill(t, s, a, off, length, waves, depth, **more):
    """Ruffle that falls over the hand from the end of a sleeve."""
    ring, out = t.form.arm_ring(s, a, 24)
    before, t.base = t.base, Rest(t.form.whole, 0.0020)
    with t.on("shirt"):
        t.frill(ring + out * off, out, t.form.limb(s, a)[1], length, waves, depth, closed=True, foot=ring, rest=True, **more)
    t.base = before


def _arm_cord(t, s, a, off, radius, pal=TRIM, n=16, **more):
    ring, out = t.form.arm_ring(s, a, n)
    with t.on("shirt"):
        t.rope(ring + out * off, out, radius, pal, closed=True, foot=ring, **more)


def _neck_ring(t, z, n=28, dip=0.006):
    """Points around the neck and their directions, lower in front by `dip`."""
    ang = np.linspace(0.0, 2.0 * math.pi, n, endpoint=False)
    out = np.stack([np.sin(ang), np.cos(ang), np.zeros(n)], axis=1)
    c = np.stack([np.zeros(n), np.full(n, -0.010), z - dip * np.cos(ang)], axis=1)
    return np.array([t.form._cast(t.form.whole, a + 0.2 * d, -d) for a, d in zip(c, out)]), out


# =============================================================================
# INNER TOPS
# =============================================================================

def _jabot_poet(t):
    cut = Cut(t.form, hem=[(0, 0.900), (90, 0.905), (180, 0.900)], **HIGH, tip=0.118, under=1.192,
              sleeves=(0.105, 0.150, 0.200, 0.250, 0.300, 0.345, 0.380, 0.402, 0.416))
    cut.ease(t.off)
    t.top(cut)
    _sleeves(t, cut, 0.0050, lambda w, top: (0.004 + 0.018 * top) * smooth(0.0, 0.16, w) * smooth(0.96, 0.86, w) + 0.010 * smooth(0.45, 0.80, w) * smooth(0.96, 0.88, w),
             (5, lambda w: 0.0028 * smooth(0.02, 0.12, w) * smooth(0.96, 0.88, w)))
    t.lie_on_cloth()
    top = _collar(t, cut, 1.388, 0.0046, lean=0.001)
    t.lip(top, thick=0.0018, depth=0.006, pal=PRIMARY)
    t.piping(top, 0.0018)
    t.lip(cut.edge("hem"), pal=PRIMARY, fold=True)
    for s in (1, -1):
        t.cuff(s, 0.404, 0.430, 0.0046, 0.0022, pal=TRIM)
        _wrist_frill(t, s, 0.428, 0.0050, 0.030, 9, 0.0060, rows=2, per_wave=4, pal=SECONDARY, edge_pal=TRIM, flare=0.25)
    for k, (z, half, long) in enumerate(((1.236, 0.050, 0.078), (1.277, 0.040, 0.070), (1.316, 0.028, 0.060))):
        xs = np.linspace(-half, half, 9)
        line = np.array([_front(t, x, z + 0.16 * abs(x))[0] for x in xs])
        nn = np.array([_front(t, x, z)[1] for x in xs])
        t.frill(line + nn * (0.0020 + 0.0022 * k), nn, None, lambda f, long=long: long * (1.0 - 0.45 * abs(2.0 * f - 1.0) ** 1.6), 3.5, 0.0120,
                rows=3, per_wave=6, pal=SECONDARY, edge_pal=TRIM, flare=0.16, phase=math.pi, u=0.35)
    at, n = _front(t, 0.0, 1.318)
    t.gem(at + n * 0.0100, n, (0.0, 0.0, 1.0), 0.0095, 0.0120, 0.0065, pal=SECONDARY)


def _vneck_poet(t):
    cut = Cut(t.form, hem=[(0, 0.900), (90, 0.905), (180, 0.900)],
              neck_f=[(0.0, 1.205), (0.020, 1.250), (0.040, 1.305), (0.056, 1.35)], neck_b=[(0.0, 1.336), (0.035, 1.340), (0.056, 1.35)],
              vee=True, tip=0.118, under=1.192, sleeves=(0.105, 0.150, 0.200, 0.250, 0.300, 0.345, 0.378, 0.398))
    cut.ease(t.off)
    t.top(cut)
    ends = _sleeves(t, cut, 0.0050, lambda w, top: (0.003 + 0.011 * top) * smooth(0.0, 0.16, w) * smooth(0.96, 0.84, w) + 0.006 * smooth(0.45, 0.80, w) * smooth(0.96, 0.86, w),
                    (5, lambda w: 0.0022 * smooth(0.02, 0.12, w) * smooth(0.96, 0.86, w)))
    t.lie_on_cloth()
    t.lip(cut.edge("hem"), pal=PRIMARY, fold=True)
    for s in (1, -1):
        t.cuff(s, 0.388, 0.432, 0.0046, 0.0022, pal=SECONDARY)
        _arm_cord(t, s, 0.3895, 0.0070, 0.0016)
        _arm_cord(t, s, 0.4305, 0.0070, 0.0016)
    e = cut.edge("neck")
    t.lip(e, pal=PRIMARY)
    t.band(e, 0.017, SECONDARY, flower=0.044)
    t.piping(e, 0.0018)
    row = lambda s: [_front(t, s * (0.012 + 0.36 * (z - 1.212)), z)[0] for z in (1.222, 1.244, 1.266, 1.288)]
    t.laces(row(-1), row(1), 0.0013)
    at, n = _front(t, 0.0, 1.214)
    t.bow(at + n * 0.0035, n, (0.0, 0.0, 1.0), 0.0165, pal=TRIM, tails=1.5)


def _chantilly(t):
    form = t.form
    bodice = Tube(form, low=lambda d: 0.900 + 0.004 * smooth(0, 90, abs(d)),
                  high=lambda d: float(curve([(0, 1.200), (14, 1.222), (32, 1.232), (60, 1.205), (90, 1.172), (180, 1.180)], abs(d))), nc=44, nr=12)
    bodice.ease(t.off + 0.0012)
    cut = Cut(form, hem=[(0, 1.178), (30, 1.206), (60, 1.182), (90, 1.152), (180, 1.158)], **HIGH, tip=0.116, under=1.190, nr=10,
              sleeves=(0.105, 0.150, 0.200, 0.250, 0.300, 0.350, 0.390, 0.420, 0.445))
    cut.ease(lambda q: 0.0020 + 0.0014 * smooth(1.20, 1.26, q[:, 2]), sag=0.0010)
    t.top(cut, SECONDARY, "mat_sheer")
    ends = _sleeves(t, cut, 0.0038, lambda w, top: 0.002 * top * smooth(0.0, 0.2, w) + 0.030 * smooth(0.62, 1.0, w) ** 1.4,
                    (6, lambda w: 0.0045 * smooth(0.70, 1.0, w)), pal=SECONDARY, mat="mat_sheer")
    t.lie_on_cloth()
    for e in ends:
        t.finish(e, radius=0.0017)
    t.top(bodice, hem_band=0.045)
    t.lie_on_cloth()
    e = bodice.edge("top")
    t.lip(e, pal=PRIMARY)
    t.band(e, 0.020, SECONDARY, flower=0.044)
    t.piping(e, 0.0019)
    t.lip(bodice.edge("hem"), pal=PRIMARY, fold=True)
    for d in (-24, 24):
        c = int(np.abs(bodice.deg - d).argmin())
        p, n = bodice.points("all")[:-2, c], bodice.n["all"][:-2, c]
        t.rope(p, n, 0.0012, TRIM, sides=4)
    top = _collar(t, cut, 1.386, 0.0042, pal=SECONDARY)
    t.finish(top, radius=0.0017, depth=0.005)
    t.piping(cut.edge("neck"), 0.0015)
    at = form._cast(form.whole, (0.0, 0.2, 1.348), (0.0, -1.0, 0.0))
    t.gem(at + np.array([0.0, 0.0062, 0.0]), (0.0, 1.0, 0.12), (0.0, 0.0, 1.0), 0.0085, 0.0110, 0.0050, pal=SECONDARY)


def _off_shoulder_line(t, front, back, a, n=72):
    """Closed line of a neckline that lies below the shoulders, around the chest and both upper arms."""
    f = t.form
    side = lambda s: [f.arm_ring(s, a, [math.radians(x)])[0][0] for x in (95, 140, 185, 225, 262)]
    pts = [f._cast(f.shirt, (0.0, 0.6, front), (0, -1, 0)), f._cast(f.shirt, (0.055, 0.6, front + 0.006), (0, -1, 0))] + side(1) \
        + [f._cast(f.shirt, (x, -0.6, back), (0, 1, 0)) for x in (0.055, 0.0, -0.055)] + side(-1)[::-1] \
        + [f._cast(f.shirt, (-0.055, 0.6, front + 0.006), (0, -1, 0))]
    line = f.lay(pts, n, f.shirt, closed=True, ease=6)
    return line, f.shirt.near(line)[1]


def _pastoral(t):
    form = t.form
    lengths = (0.105, 0.130, 0.155, 0.180, 0.200, 0.214, 0.224)
    cut = Cut(form, hem=[(0, 0.900), (90, 0.905), (180, 0.900)], **CREW, tip=0.120, under=1.192, nc=12, nr=21, sleeves=lengths)
    cut.ease(lambda q: np.interp(q[:, 2], (1.085, 1.150), (t.off, 0.0022)))      # thin where the flounce hides it
    bare = lambda k: lambda r, c: None if cut.q[k][r:r + 2, c:c + 2, 2].mean() > (1.176 if k[0] == "f" else 1.190) else "mat_cloth"
    t.top(cut, mat=lambda k, r, c: bare(k)(r, c))
    for s in (1, -1):
        p, n, q = t.sleeve(s, cut, 0.0050, lambda w, top: (0.008 + 0.022 * top) * smooth(0.22, 0.62, w) * smooth(0.95, 0.70, w) ** 0.8, (6, lambda w: 0.0024 * smooth(0.25, 0.6, w) * smooth(0.95, 0.8, w)))
        m = q.shape[1]
        t.tube(p, n, q, mat=lambda r, c: None if r < 3 and 0.16 < c / m < 0.84 else "mat_cloth", turns=0.5, v=(-0.76, -0.40), crisp=False)
        t.cuff(s, 0.216, 0.233, 0.0046, 0.0022, pal=TRIM)
        _wrist_frill(t, s, 0.232, 0.0050, 0.018, 9, 0.0045, rows=2, per_wave=4, edge_pal=SECONDARY, flare=0.35)
        p, o = form.arm_ring(s, 0.225, [math.radians(165)])
        with t.on("shirt"):
            t.bow(p[0] + o[0] * 0.0085, o[0], -form.limb(s, 0.225)[1], 0.024, pal=SECONDARY, knot=TRIM, tails=1.1)
    t.lip(cut.edge("hem"), pal=PRIMARY, fold=True)
    t.lie_on_cloth()
    line = _off_shoulder_line(t, 1.236, 1.244, 0.066)[0]
    _, _, c, w = form.shirt.near(line)                              # it falls down the chest, but along the arms
    arm = smooth(0.25, 0.75, (form.arm_share[c] * w).sum(1))[:, None]
    line, n, _, _ = t.base.skin.near(line)
    fall = np.array([t.base.project(x + np.array([0.0, 0.0, -0.072]))[0] - x for x in line]) * (1.0 - arm)
    along = np.array([form.limb(1 if x[0] > 0 else -1, 0.10)[1] for x in line]) * 0.072 * arm
    with t.hanging():                                               # also over the edge of a corset
        t.frill(line + n * 0.0022, n, unit(fall + along), 0.066, 24, 0.0100, rows=5, per_wave=6, closed=True, foot=line, edge_pal=SECONDARY,
                pal=PRIMARY, flare=0.10, u=3.0, v=(-0.72, -0.30), rest=True, away=(form.shirt, 0.0150))
    t.rope(line + n * 0.0036, n, 0.0030, SECONDARY, closed=True, foot=line)
    t.bow(line[0] + n[0] * 0.0060, n[0], (0.0, 0.0, 1.0), 0.024, pal=SECONDARY, knot=TRIM, tails=1.2)


def _duelist_knit(t):
    cut = Cut(t.form, hem=[(0, 0.900), (90, 0.905), (180, 0.900)], **HIGH, tip=0.099, under=1.190, nc=14, nr=28)
    cut.ease(t.off)
    low = {"f": cut.cr - 4, "b": cut.cr - 3}                # saddle shoulders with a cord around them
    t.top(cut, lambda k, r, c: SECONDARY if r >= low[k[0]] and c >= cut.cs else PRIMARY, hem_band=0.045)
    t.lie_on_cloth()
    top = _collar(t, cut, 1.388, 0.0040, lean=0.001)
    t.lip(top, thick=0.0018, depth=0.006)
    t.piping(top, 0.0017)
    for h in ("hole+", "hole-"):
        t.finish(cut.edge(h))
    t.lip(cut.edge("hem"))
    for k in cut.names:
        r, c = low[k[0]], cut.cs
        p, n = (np.vstack([x[:r:-1, c], x[r, c:]]) for x in (cut.points(k), cut.n[k]))
        t.rope(p + n * 0.0006, n, 0.0013, TRIM)


def _knight_doublet(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.890), (90, 0.895), (180, 0.890)], **HIGH, tip=0.118, under=1.190,
              sleeves=(0.105, 0.150, 0.200, 0.250, 0.300, 0.350, 0.392, 0.425))
    cut.ease(t.off + 0.0008)
    t.top(cut)
    ends = _sleeves(t, cut, lambda w: 0.0048, lambda w, top: 0.0035 * top * smooth(0.0, 0.2, w) * smooth(0.9, 0.4, w))
    t.lie_on_cloth()
    top = _collar(t, cut, 1.386, 0.0050, lean=0.001, pal=SECONDARY)
    t.finish(top, radius=0.0019, depth=0.006)
    t.piping(cut.edge("neck"), 0.0019)
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.024, SECONDARY, flower=0.050)
    t.piping(e, 0.0021)
    for s, end in zip((1, -1), ends):
        t.cuff(s, 0.404, 0.428, 0.0046, 0.0024, pal=TRIM)
        hole = cut.edge("hole+" if s > 0 else "hole-")            # padded roll over the shoulder
        k = len(hole.p)
        i = np.arange(int(k * 0.24), int(k * 0.80))
        p, n, q = fair(hole.p[i], False, 2, hole.n[i], hole.q[i])
        fat = 0.0016 + 0.0056 * np.sin(math.pi * np.linspace(0.0, 1.0, len(p))) ** 0.7
        t.rope(p + n * fat[:, None] * 0.5, n, fat, SECONDARY, sides=6, foot=q)
    line = np.array([form.front(0.0, z) for z in np.linspace(0.893, 1.316, 60)])
    t.strap(line, 0.026, 0.0018, pal=TRIM, keep=18)
    t.lie_on_cloth()
    for z in np.linspace(0.925, 1.295, 9):
        at, n = t.base.project(form.front(0.0, z))
        t.button(at + n * 0.0024, n, 0.0056, pal=SECONDARY)


def _star_tunic(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.900), (90, 0.905), (180, 0.900)], **HIGH, tip=0.118, under=1.190,
              sleeves=(0.105, 0.150, 0.200, 0.250, 0.300, 0.350, 0.392, 0.425))
    cut.ease(t.off)
    t.top(cut, mat="mat_sheer")
    ends = _sleeves(t, cut, 0.0050, lambda w, top: 0.004 * smooth(0.0, 0.2, w) + 0.006 * smooth(0.5, 0.8, w) * smooth(1.0, 0.88, w),
                    (5, lambda w: 0.0015 * smooth(0.1, 0.3, w)), mat="mat_sheer")
    t.lie_on_cloth()
    top = _collar(t, cut, 1.378, 0.0046, rows=2, pal=TRIM, mat="mat_metal")
    t.finish(top, radius=0.0019, depth=0.005)
    t.band(cut.edge("neck"), 0.020, SECONDARY, flower=0.044)
    t.piping(cut.edge("neck"), 0.0019)
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.026, SECONDARY, flower=0.050)
    t.piping(e, 0.0019)
    for s in (1, -1):
        t.cuff(s, 0.398, 0.428, 0.0050, 0.0022, pal=TRIM)
    for x, z, r in ((0.0, 1.262, 0.0135), (0.052, 1.236, 0.0085), (-0.058, 1.246, 0.0070), (0.034, 1.128, 0.0070), (-0.040, 1.142, 0.0090),
                    (0.000, 1.060, 0.0100), (0.062, 1.040, 0.0065), (-0.060, 1.020, 0.0070), (0.030, 0.975, 0.0075), (-0.026, 0.985, 0.0055)):
        at, n = _front(t, x, z)
        t.star(at, n, (0.0, 0.0, 1.0), r, r * 1.35, 0.0030, out=0.0010)


def _jewel_halter(t):
    form = t.form
    top_line = lambda d: float(curve([(0, 1.268), (14, 1.292), (30, 1.270), (56, 1.212), (90, 1.170), (130, 1.140), (180, 1.132)], abs(d)))
    body = Tube(form, low=lambda d: 0.900 + 0.004 * smooth(0, 90, abs(d)), high=top_line, nc=48, nr=18, skin=form.chest)
    body.ease(t.off + 0.0006)
    t.top(body)
    t.lie_on_cloth()
    e = body.edge("hem")
    t.lip(e)
    t.band(e, 0.016, SECONDARY)
    e = body.edge("top")
    t.lip(e)
    t.band(e, 0.019, TRIM, flower=0.044)
    t.piping(e, 0.0021)
    ring = _neck_ring(t, 1.366)[0]
    t.belt(_neck_ring(t, 1.359), _neck_ring(t, 1.375), 0.0030, 0.0022, TRIM, "mat_metal")
    for s in (1, -1):
        a = body.points("all")[-1, int(np.abs(body.deg - s * 14).argmin())]
        line = form.lay([form.chest.near(a - np.array([0.0, 0.0, 0.006]))[0][0], form.front(s * 0.024, 1.322), ring[2 if s > 0 else 26]], 30)
        t.strap(line, 0.010, 0.0020, pal=SECONDARY, surface=Rest(form.whole, 0.0036), keep=9)
    at, n = _front(t, 0.0, 1.258)
    t.gem(at + n * 0.0020, n, (0.0, 0.0, 1.0), 0.0120, 0.0155, 0.0080, pal=SECONDARY)
    for s in (1, -1):
        at, n = _front(t, s * 0.026, 1.262)
        t.gem(at + n * 0.0012, n, (0.0, 0.0, 1.0), 0.0048, 0.0060, 0.0036, pal=SECONDARY, segs=8)


def _bandage_wrap(t):
    form = t.form
    slope = lambda d: math.sin(math.radians(d))                    # lower on the right side, higher on the left
    top_line = lambda d: float(curve([(-180, 1.215), (-120, 1.205), (-88, 1.190), (-58, 1.235), (-34, 1.262), (0, 1.238), (40, 1.205), (90, 1.160), (140, 1.170), (180, 1.215)], d))
    body = Tube(form, low=lambda d: 0.908 - 0.008 * slope(d), high=top_line, nc=44, nr=22, skin=form.chest)
    turns = 11.0
    q = body.q["all"]
    f = np.concatenate([[0.0], np.linspace(0.0, 1.0, body.nr + 1)[1:-1], [1.0]])
    f = np.concatenate([[0.0], [0.004], f[1:-1], [0.996], [1.0]])
    body.ease(t.off + 0.0010)
    step = (f * turns) % 1.0
    body.off["all"] += (0.0024 * step)[:, None]
    t.top(body, lambda k, r, c: SECONDARY if int(f[r] * turns + 0.02) % 2 else PRIMARY)
    t.lie_on_cloth()
    t.finish(body.edge("hem"), lip=PRIMARY)
    t.finish(body.edge("top"), lip=PRIMARY)
    _shoulder_strap(t, -1, [("f", 0.058, 1.252), ("f", 0.070, 1.292), ("r", 0.076), ("b", 0.066, 1.290), ("b", 0.046, 1.205)], 0.030, t.off, 0.0020, SECONDARY, keep=16)
    at, n = form.whole.near(form.front(-0.066, 1.276))[:2]
    t.buckle(at[0], (0.0, 0.3, 1.0), 0.026, 0.040, 0.0040, 0.0030, surface=Rest(form.whole, t.off + 0.0020))
    for k in range(4):
        a, b = 0.118 + 0.020 * k, 0.142 + 0.020 * k
        t.cuff(1, a, b, 0.0040, 0.0016 + 0.0010 * (k % 2), n=20, pal=SECONDARY if k % 2 else PRIMARY, tilt=0.012)
    p, o = form.arm_ring(1, 0.160, [math.radians(150)])
    with t.on("shirt"):
        t.buckle(p[0], form.limb(1, 0.16)[1], 0.022, 0.026, 0.0034, 0.0026, surface=Rest(form.arm[1], 0.0070))


HEART = [(0.0, -1.0), (0.45, -0.52), (0.88, 0.0), (1.0, 0.42), (0.80, 0.80), (0.45, 0.88), (0.15, 0.70), (0.0, 0.42),
         (-0.15, 0.70), (-0.45, 0.88), (-0.80, 0.80), (-1.0, 0.42), (-0.88, 0.0), (-0.45, -0.52)]


def _baby_tee(t):
    cut = Cut(t.form, hem=[(0, 1.052), (90, 1.054), (180, 1.050)], **CREW, tip=0.122, under=1.192, nr=18, sleeves=(0.105, 0.128, 0.150, 0.170))
    cut.ease(t.off)
    t.top(cut)
    ends = _sleeves(t, cut, lambda w: 0.0044 + 0.0045 * w, v=(-0.76, -0.40))
    t.lie_on_cloth()
    for e in ends + [cut.edge("hem"), cut.edge("neck")]:
        t.lip(e)
        t.band(e, 0.016, SECONDARY)
        t.piping(e, 0.0019, SECONDARY)
    at, n = _front(t, 0.0, 1.222)
    t.badge(at + n * 0.0006, n, (0.0, 0.0, 1.0), np.array(HEART) * 0.0150, 0.0040)


def _bandeau(t):
    form = t.form
    high = lambda d: float(curve([(0, 1.196), (12, 1.216), (30, 1.236), (58, 1.208), (90, 1.172), (180, 1.166)], abs(d)))
    low = lambda d: 1.068 + 0.012 * float(smooth(40.0, 0.0, abs(d)))
    body = Tube(form, low, high, nc=56, nr=10)
    d, zz = body.deg[None, :], body.q["all"][..., 2]
    body.ease(t.off + 0.0010)
    body.off["all"] += 0.0014 * np.cos(np.radians(d * 14.0)) * np.sin(math.pi * np.clip((zz - 1.07) / 0.12, 0, 1)) ** 0.5
    pinch = np.exp(-(d / 13.0) ** 2)                               # gathered into the ring in the middle
    body.off["all"] += 0.0020 * pinch
    body.move["all"][..., 2] += (1.150 - zz) * np.where(zz > 1.150, 0.40, 0.20) * pinch
    t.top(body)
    t.lie_on_cloth()
    for w in ("top", "hem"):
        e = body.edge(w)
        t.lip(e)
        t.band(e, 0.017, SECONDARY)
        t.piping(e, 0.0019, SECONDARY)
    at, n = _front(t, 0.0, 1.150)
    y = unit(np.array([0.0, 0.0, 1.0]) - n * n[2])
    x = np.cross(y, n)
    ang = np.linspace(0.0, 2.0 * math.pi, 18, endpoint=False)
    ring = np.array([at + (x * math.cos(a) + y * math.sin(a)) * 0.0165 + n * 0.0042 for a in ang])
    t._hold = at
    t.rope(ring, n, 0.0030, TRIM, "mat_metal", sides=6, closed=True)
    t._hold = None


def _sailor(t):
    form = t.form
    cut = Cut(form, hem=[(0, 1.052), (90, 1.054), (180, 1.050)],
              neck_f=[(0.0, 1.212), (0.018, 1.250), (0.038, 1.302), (0.054, 1.35)], neck_b=[(0.0, 1.338), (0.034, 1.341), (0.054, 1.35)],
              vee=True, tip=0.120, under=1.192, nr=15, sleeves=(0.105, 0.128, 0.155, 0.180, 0.196))
    cut.ease(t.off)
    t.top(cut)
    ends = _sleeves(t, cut, 0.0050, lambda w, top: (0.002 + 0.010 * top) * smooth(0.0, 0.2, w) * smooth(0.90, 0.70, w), (5, lambda w: 0.0016 * smooth(0.0, 0.2, w) * smooth(0.90, 0.70, w)), v=(-0.76, -0.40))
    t.lie_on_cloth()
    for s in (1, -1):
        t.cuff(s, 0.186, 0.212, 0.0048, 0.0022, pal=SECONDARY)
        for a in (0.1925, 0.2045):
            _arm_cord(t, s, a, 0.0074, 0.0012, PRIMARY, sides=4)
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.022, SECONDARY)
    t.piping(e, 0.0017, TRIM)
    # the collar: from the point of the neckline over the shoulders into a square at the back
    e = cut.edge("neck")
    t.lip(e, pal=SECONDARY)
    k = len(e.p) // 2                                              # order: point, right shoulder, back, left shoulder
    inner, nn = fair(np.vstack([e.p, e.p[:1]]), False, 2, np.vstack([e.n, e.n[:1]]))
    share = arc(inner) / arc(inner)[-1]
    f, b = (lambda x, z: _front(t, x, z)[0]), (lambda x, z: t.base.project(form.back(x, z))[0])
    r = lambda x: t.base.project(form.ridge(x))[0]
    rim = [f(0.004, 1.200), f(0.040, 1.232), f(0.075, 1.285), r(0.094), b(0.088, 1.295), b(0.080, 1.222), b(0.040, 1.219),
           b(0.0, 1.218), b(-0.040, 1.219), b(-0.080, 1.222), b(-0.088, 1.295), r(-0.094), f(-0.075, 1.285), f(-0.040, 1.232), f(-0.004, 1.200)]
    at = np.array([0.0, 0.08, 0.17, 0.262, 0.33, 0.395, 0.45, 0.5, 0.55, 0.605, 0.67, 0.738, 0.83, 0.92, 1.0])
    outer = np.stack([np.interp(share, at, np.array(rim)[:, j]) for j in range(3)], axis=1)
    fs = [0.0, 0.25, 0.50, 0.72, 0.80, 0.92, 1.0]
    rows, out = [], []
    for g in fs:
        p, n, _, _ = t.base.skin.near(inner * (1.0 - g) + outer * g)
        rows.append(p + n * (0.0014 + 0.0022 * g))
        out.append(n)
    rows[0] = inner + nn * 0.0012
    rows.append(rows[-1] - out[-1] * 0.0030)
    out.append(out[-1])
    rows, out = np.array(rows), np.array(out)
    rows[1:-1] = t.clear(rows[1:-1], out[1:-1], 0.0012)
    uv = np.stack(np.broadcast_arrays(np.linspace(0.0, 1.0, rows.shape[1])[None], np.linspace(-0.44, -0.24, len(rows))[:, None]), axis=-1)
    t._loop(rows, uv, out, lambda r, c: PRIMARY if r == 3 else SECONDARY, "mat_cloth", rows)
    at, n = _front(t, 0.0, 1.196)
    t.bow(at + n * 0.0065, n, (0.0, 0.0, 1.0), 0.030, pal=TRIM, tails=1.3)


def _cami(t):
    form = t.form
    high = lambda d: float(curve([(0, 1.196), (12, 1.216), (30, 1.236), (58, 1.205), (90, 1.170), (180, 1.168)], abs(d)))
    body = Tube(form, lambda d: 1.046, high, nc=52, nr=10)
    body.ease(t.off)
    t.top(body)
    e = body.edge("hem")
    t.lip(e)
    t.frill(e.p + e.n * 0.0004, e.n, None, 0.026, 26, 0.0042, rows=2, per_wave=4, pal=SECONDARY, mat="mat_sheer", closed=True, foot=e.q,
            flare=0.10, u=2.0, v=(-0.75, -0.45))
    t.lie_on_cloth()
    t.piping(e, 0.0015, SECONDARY)
    e = body.edge("top")
    t.lip(e)
    t.band(e, 0.014, SECONDARY, flower=0.040)
    t.piping(e, 0.0014, SECONDARY)
    for s in (1, -1):
        _shoulder_strap(t, s, [("f", 0.056, 1.226), ("f", 0.062, 1.285), ("r", 0.064), ("b", 0.060, 1.285), ("b", 0.052, 1.160)], 0.0060, 0.0026, 0.0015, TRIM, keep=18)
        at, n = _front(t, s * 0.055, 1.230)
        t.gem(at + n * 0.0018, n, (0.0, 0.0, 1.0), 0.0042, 0.0042, 0.0022, pal=TRIM, segs=8, bezel=None, facet=False)
    at, n = _front(t, 0.0, 1.190)
    t.bow(at + n * 0.0022, n, (0.0, 0.0, 1.0), 0.0165, pal=SECONDARY, knot=TRIM, tails=1.0)


def _tie_front(t):
    form = t.form
    cut = Cut(form, hem=[(0, 1.086), (14, 1.080), (40, 1.056), (90, 1.052), (180, 1.050)],
              neck_f=[(0.0, 1.204), (0.030, 1.224), (0.062, 1.262), (0.090, 1.32), (0.096, 1.335)], neck_b=[(0.0, 1.270), (0.045, 1.278), (0.080, 1.305), (0.096, 1.335)],
              tip=0.124, under=1.192, nr=14, sleeves=(0.105, 0.125, 0.150, 0.175, 0.196, 0.206))
    cut.ease(t.off)
    t.top(cut)
    ends = _sleeves(t, cut, 0.0050, lambda w, top: (0.006 + 0.020 * top) * math.sin(math.pi * min(1.0, w / 0.95)) ** 0.75,
                    (6, lambda w: 0.0026 * math.sin(math.pi * min(1.0, w / 0.95))), v=(-0.76, -0.40))
    t.lie_on_cloth()
    for s in (1, -1):
        t.cuff(s, 0.200, 0.216, 0.0046, 0.0022, pal=SECONDARY)
        _wrist_frill(t, s, 0.215, 0.0050, 0.016, 9, 0.0040, rows=2, per_wave=4, edge_pal=SECONDARY, flare=0.35)
    for w in ("neck", "hem"):
        e = cut.edge(w)
        t.lip(e)
        t.band(e, 0.015, SECONDARY)
        t.piping(e, 0.0018, TRIM if w == "neck" else SECONDARY)
    at, n = _front(t, 0.0, 1.094)
    t.bow(at + n * 0.0040, n, (0.0, 0.0, 1.0), 0.038, pal=SECONDARY, tails=1.7)


def _racing_bodysuit(t):
    form = t.form
    cut = Cut(form, hem=[(0, 1.075), (38, 1.082), (90, 1.120), (142, 1.092), (180, 1.085)], **HIGH, tip=0.088, under=1.182,
              arm_f=[(0.090, 1.245), (0.080, 1.295)], arm_b=[(0.082, 1.245), (0.074, 1.295)], nr=15)
    cut.ease(t.off + 0.0010)
    nc = cut.cc
    t.top(cut, lambda k, r, c: SECONDARY if c >= 7 else PRIMARY)
    t.lie_on_cloth()
    top = _collar(t, cut, 1.384, 0.0044, lean=0.001)
    t.finish(top, radius=0.0018, depth=0.006)
    for h in ("hole+", "hole-", "hem"):
        t.finish(cut.edge(h), radius=0.0021)
    # brief: a low band around the hips with high-cut legs, and the strip between the legs
    low = lambda d: float(curve([(0, 0.846), (22, 0.868), (48, 0.912), (90, 0.940), (125, 0.912), (152, 0.862), (180, 0.840)], abs(d)))
    brief = Tube(form, low, lambda d: 0.966 + 0.004 * math.cos(math.radians(2 * d)), nc=36, nr=5, skin=form.whole)
    brief.ease(t.off + 0.0004)
    t.where = "whole"
    t.top(brief)
    t.finish(brief.edge("top"), radius=0.0021)
    t.finish(brief.edge("hem"), radius=0.0016)
    # panels in front and at the back between bodice and brief
    for back in (False, True):
        see = form.back if back else form.front
        zs = np.linspace(0.955, 1.095, 24)
        half = curve([(0.955, 0.056), (1.000, 0.044), (1.040, 0.044), (1.095, 0.058)], zs)
        side = [np.array([see(s * h, z) for h, z in zip(half, zs)]) for s in (-1, 1)]
        ends = [np.array([see(x, z) for x in np.linspace(-1, 1, 12) * h]) for z, h in ((zs[0], half[0]), (zs[-1], half[-1]))]
        for e, i in zip(ends, (0, -1)):
            e[0], e[-1] = side[0][i], side[1][i]
        panel = Panel(form, ends[0], ends[1], side[0], side[1], nc=6, nr=8, skin=form.torso)
        panel.ease(t.off - 0.0004)
        t.top(panel)
        t.finish(panel.edge("left"), radius=0.0019)
        t.finish(panel.edge("right"), radius=0.0019)
    under = [form.front(0.0, z) for z in (0.875, 0.850, 0.825)] + [form._cast(form.whole, (0.0, y, 0.55), (0.0, 0.0, 1.0)) for y in (0.040, 0.012, -0.020)] \
        + [form.back(0.0, z) for z in (0.815, 0.835, 0.852)]
    line = form.lay(under, 40)
    t.strap(line, lambda f: 0.046 + 0.022 * abs(2.0 * f - 1.0) ** 2, 0.0010, surface=Rest(form.whole, t.off - 0.0006), keep=14)
    # gold stripe down the front
    t.lie_on_cloth()
    stripe = np.array([form.front(0.0, z) for z in np.linspace(0.862, 1.318, 70)])
    t.strap(stripe, 0.020, 0.0012, pal=TRIM, keep=20)


# =============================================================================
# MID TOPS
# =============================================================================

def _columns(marks, n):
    """About n columns around the body, one of them exactly at each of the marked degrees on both sides."""
    m = np.array([0.0] + sorted(marks) + [180.0])
    half = np.concatenate([np.linspace(a, b, max(1, int(round((b - a) * n / 360.0))), endpoint=False) for a, b in zip(m[:-1], m[1:])] + [[180.0]])
    return np.concatenate([-half[::-1], half[1:]])


def _boning(t, body, degrees, radius=0.0016, pal=TRIM, mat="mat_metal", ends=(1, -1), lift=0.3):
    """Cords along the columns of a Tube, on both sides."""
    p, n, q = body.points("all"), body.n["all"], body.q["all"]
    for d in degrees:
        for s in ((1, -1) if d not in (0, 180) else (1,)):
            c = int(np.abs(body.deg - s * d).argmin())
            i = slice(ends[0], ends[1] if ends[1] else None)
            t.rope(p[i, c] + n[i, c] * radius * lift, n[i, c], radius, pal, mat, 4, foot=q[i, c])


def _sweetheart(centre, cup, side, back, at=26.0):
    """Upper line of a strapless top."""
    pts = [(0, centre), (at * 0.45, centre + (cup - centre) * 0.72), (at, cup), (56, side + (cup - side) * 0.52), (90, side), (140, 0.5 * (side + back)), (180, back)]
    return lambda d: float(curve(pts, abs(d)))


def _buckled_strap(t, points, width, frame=(0.024, 0.026), pal=SECONDARY, at=0.5, thick=0.0020, keep=9, metal=TRIM):
    """Leather strap on the cloth with a buckle at the share `at` of its length."""
    line = np.array(points, dtype=float)
    t.strap(line, width, thick, pal=pal, keep=keep)
    i = int(round(at * (len(line) - 1)))
    along = line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]
    t.buckle(line[i], along, frame[0], frame[1], 0.0034, 0.0026, lift=thick + 0.0004, pal=metal)


def _across(t, x0, x1, z, n=13, rise=0.0):
    """Line on the cloth in front, from x0 to x1 at the height z."""
    return [_front(t, x, z + rise * (x - x0) / (x1 - x0))[0] for x in np.linspace(x0, x1, n)]


RECT = [(1.0, 0.72), (0.86, 1.0), (0.0, 1.03), (-0.86, 1.0), (-1.0, 0.72), (-1.0, -0.62), (-0.80, -0.96), (0.0, -1.05), (0.80, -0.96), (1.0, -0.62)]


def _pouch(t, degrees, z, w, h, depth, pal=SECONDARY, flap=PRIMARY):
    """Belt pouch with a flap and a stud."""
    at, n = t.base.project(t.form.around(degrees, z))
    n = unit(n * np.array([1.0, 1.0, 0.25]))
    t.badge(at, n, (0.0, 0.0, 1.0), np.array(RECT) * (0.5 * w, 0.5 * h), depth, pal=pal, mat="mat_cloth", rim=0.84)
    top = at + np.array([0.0, 0.0, 0.24 * h]) + n * depth * 0.55
    lid = np.array([(1.06, 0.62), (0.9, 0.86), (0.0, 0.90), (-0.9, 0.86), (-1.06, 0.62), (-1.02, -0.30), (0.0, -1.05), (1.02, -0.30)])
    t.badge(top, n, (0.0, 0.0, 1.0), lid * (0.5 * w, 0.31 * h), depth * 0.62, pal=flap, mat="mat_cloth", rim=0.86)
    t.button(top + n * depth * 0.62 - np.array([0.0, 0.0, 0.14 * h]), n, 0.0048)


def _brocade_corset(t):
    form = t.form
    body = Tube(form, low=lambda d: float(curve([(0, 0.868), (22, 0.884), (60, 0.902), (90, 0.898), (180, 0.892)], abs(d))),
                high=_sweetheart(1.196, 1.236, 1.166, 1.196), nr=15, columns=_columns((14.0, 34.0, 62.0, 95.0, 130.0), 46))
    body.ease(t.off).taut()
    middle = np.abs(0.5 * (body.deg[1:] + body.deg[:-1])) < 14.0
    t.top(body, lambda k, r, c: SECONDARY if middle[c] else PRIMARY, neck_band=None)
    t.lie_on_cloth()
    for w, width in (("top", 0.024), ("hem", 0.024)):
        e = body.edge(w)
        t.lip(e)
        t.band(e, width, TRIM, flower=0.046)
        t.piping(e, 0.0024)
    _boning(t, body, (14.0, 34.0, 62.0, 95.0, 130.0, 180.0))
    row = lambda s: [_front(t, s * (0.0215 - 0.0030 * k / 5.0), z)[0] for k, z in enumerate(np.linspace(0.925, 1.140, 6))]
    t.laces(row(-1), row(1), 0.0015, SECONDARY)
    at, n = _front(t, 0.0, 0.918)
    t.bow(at + n * 0.0045, n, (0.0, 0.0, 1.0), 0.026, pal=SECONDARY, knot=TRIM, tails=1.4)


def _leather_vest(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.906), (26, 0.926), (90, 0.922), (180, 0.916)],
              neck_f=[(0.0, 1.214), (0.022, 1.252), (0.044, 1.306), (0.058, 1.35)], neck_b=[(0.0, 1.334), (0.035, 1.338), (0.058, 1.35)],
              vee=True, tip=0.101, under=1.170, nc=13, nr=22)
    cut.ease(lambda q: t.off + 0.0022 + 0.0065 * smooth(0.985, 0.915, q[:, 2])).taut()
    t.top(cut)
    t.lie_on_cloth()
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.030, SECONDARY)
    t.piping(e, 0.0019, SECONDARY)
    e = cut.edge("neck")
    t.lip(e)
    t.band(e, 0.020, SECONDARY)
    t.piping(e, 0.0019, SECONDARY)
    for h in ("hole+", "hole-"):
        t.finish(cut.edge(h), SECONDARY, 0.0021)
    for c in (0.0045, -0.0045):                                    # the two front edges meet in the middle
        t.rope([_front(t, c, z)[0] for z in np.linspace(0.912, 1.200, 22)], (0.0, 1.0, 0.0), 0.0015, SECONDARY, sides=4)
    for z in (0.985, 1.045, 1.105):
        _buckled_strap(t, _across(t, -0.050, 0.050, z), 0.015, (0.023, 0.024))
    t.lie_on_cloth()
    for s in (1, -1):
        _pouch(t, s * 68.0, 0.950, 0.050, 0.052, 0.017)


def _wing_crest(t, z, x0=0.013, span=0.070, width=0.0115, pal=TRIM, back=False):
    """Pair of wings of three feathers each that lie on the plate, from the middle outwards and up."""
    form = t.form
    at = (lambda x, z: form.back(x, z)) if back else (lambda x, z: form.front(x, z))
    for s in (1, -1):
        for k, (long, rise, sag) in enumerate(((1.0, 0.056, 0.010), (0.90, 0.030, 0.007), (0.70, 0.008, 0.004))):
            x1, z0 = x0 + span * long, z - 0.0070 * k
            line = [at(s * (x0 + (x1 - x0) * f), z0 + rise * (span / 0.070) * f ** 1.5 - sag * math.sin(math.pi * f)) for f in np.linspace(0.0, 1.0, 13)]
            t.strap(line, lambda f: width * (0.42 + 0.58 * math.sin(math.pi * min(1.0, 0.18 + 0.60 * f))) * (1.0 - f ** 5) + 0.0006,
                    0.0024 - 0.0004 * k, pal=pal, keep=11 - k, mat="mat_metal")


def _cuirass(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.930), (90, 0.940), (180, 0.934)],
              neck_f=[(0.0, 1.262), (0.030, 1.270), (0.052, 1.305), (0.062, 1.35)], neck_b=[(0.0, 1.322), (0.036, 1.328), (0.062, 1.35)],
              tip=0.099, under=1.172, nc=10, nr=19)
    cut.ease(lambda q: t.off + 0.0026 + 0.0016 * np.exp(-(q[:, 0] / 0.012) ** 2) * (q[:, 1] > 0.0)).taut()
    low = {k: cut.q[k][..., 2] for k in cut.names}
    t.top(cut, mat=lambda k, r, c: "mat_metal" if low[k][r + 1, c:c + 2].max() > 1.035 else None)       # the rest is below the belly plate
    t.lie_on_cloth()
    for w, width in (("neck", 0.016), ("hole+", 0.013), ("hole-", 0.013)):
        e = cut.edge(w)
        t.lip(e, pal=TRIM, mat="mat_metal")
        t.band(e, width, TRIM, "mat_metal", lift=0.0012 if w == "neck" else 0.0018)
        if w == "neck":
            t.piping(e, 0.0022, TRIM, "mat_metal")
    at, n = _front(t, 0.0, 1.192)
    _wing_crest(t, 1.200)
    t.gem(at + n * 0.0014, n, (0.0, 0.0, 1.0), 0.0135, 0.0180, 0.0085, pal=SECONDARY)
    # belly plate, pointed towards the stone
    plate = Tube(form, low=lambda d: float(curve([(0, 0.912), (26, 0.930), (90, 0.936), (180, 0.930)], abs(d))),
                 high=lambda d: float(curve([(0, 1.150), (14, 1.128), (40, 1.094), (90, 1.066), (180, 1.060)], abs(d))), nc=40, nr=7)
    plate.ease(lambda q: t.off + 0.0054 + 0.0065 * smooth(0.960, 0.912, q[:, 2]) + 0.0016 * np.exp(-(q[:, 0] / 0.012) ** 2) * (q[:, 1] > 0.0)).taut(0.0095, edges=1.0).over(t.base)
    t.laid = []
    t.top(plate, mat="mat_metal")
    t.lie_on_cloth()
    for w, width in (("top", 0.012), ("hem", 0.020)):
        e = plate.edge(w)
        t.lip(e, pal=TRIM, mat="mat_metal")
        t.band(e, width, TRIM, "mat_metal", lift=0.0012)
        t.piping(e, 0.0022, TRIM, "mat_metal")
    for z, r in ((1.090, 0.0062), (1.040, 0.0052), (0.990, 0.0044)):
        at, n = _front(t, 0.0, z)
        t.star(at + n * 0.0006, n, (0.0, 0.0, 1.0), r * 0.8, r * 1.5, 0.0034, pal=TRIM)
    # hip guard: a skirt of cloth under one plate, flared to clear riding skirts at the hip
    ring = lambda z, m=32: (np.array([form.around(d, z) for d in np.linspace(-180, 180, m, endpoint=False)]),
                            np.array([(math.sin(math.radians(d)), math.cos(math.radians(d)), 0.0) for d in np.linspace(-180, 180, m, endpoint=False)]))
    t.belt(ring(0.938), ring(0.866), t.off + 0.0085, 0.0016, SECONDARY, "mat_cloth", flare=0.026)
    t.belt(ring(0.934), ring(0.894), t.off + 0.0110, 0.0018, PRIMARY, "mat_metal", flare=0.016)
    q, out = ring(0.894)
    t.rope(q + out * (t.off + 0.0288), out, 0.0021, TRIM, "mat_metal", sides=4, closed=True, foot=q)


def _epaulette(t, s, off, pal=SECONDARY, fringe=TRIM, x=(0.074, 0.132), wide=0.031, fall=0.030):
    """Shoulder board with a cord around it and a fringe over the arm."""
    form, skin = t.form, t.form.shirt
    xs = np.linspace(x[0], x[1], 7)
    half = wide * np.array([0.62, 0.80, 0.93, 1.0, 0.98, 0.80, 0.42])
    rows, out = [], []
    for a, h in zip(xs, half):
        c = form.ridge(s * a)
        q, n, _, _ = skin.near([c + np.array([0.0, y * h, 0.004 - 0.0045 * y * y]) for y in np.linspace(-1.0, 1.0, 7)])
        rows.append(q + n * off)
        out.append(n)
    rows, out = np.array(rows), np.array(out)
    with t.on("shirt"):
        lid = rows + out * 0.0034
        t.grid(np.concatenate([rows[:, :1], lid, rows[:, -1:]], axis=1) if s > 0 else np.concatenate([rows[:, :1], lid, rows[:, -1:]], axis=1)[::-1], pal=pal)
        rim = np.concatenate([lid[:, 0], lid[-1, 1:-1], lid[::-1, -1], lid[0, 1:-1][::-1]])
        nn = np.concatenate([out[:, 0], out[-1, 1:-1], out[::-1, -1], out[0, 1:-1][::-1]])
        t.rope(rim, nn, 0.0028, TRIM, sides=5, closed=True)
        edge = np.concatenate([lid[3:, 0], lid[-1, 1:-1], lid[3:][::-1, -1]])
        en = np.concatenate([out[3:, 0], out[-1, 1:-1], out[3:][::-1, -1]])
        d = form.limb(s, 0.05)[1]
        aim = edge + (unit(np.array([d] * len(edge)) + 0.30 * unit(edge - edge.mean(0)) - np.array([0.0, 0.0, 0.25]))) * fall
        q, m, _, _ = skin.near(aim)
        before, t.base = t.base, Rest(skin, 0.0)
        t.frill(edge, en, unit(q + m * 0.0045 - edge), fall, 13, 0.0036, rows=2, per_wave=4, pal=fringe, flare=0.0, rest=True)
        t.base = before


def _jerkin(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.900), (90, 0.908), (180, 0.902)],
              neck_f=[(0.0, 1.196), (0.022, 1.240), (0.044, 1.300), (0.060, 1.35)], neck_b=[(0.0, 1.335), (0.035, 1.339), (0.060, 1.35)],
              vee=True, tip=0.106, under=1.170, nc=12, nr=19)
    cut.ease(t.off + 0.0016).taut()
    t.top(cut)
    t.lie_on_cloth()
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.030, TRIM, flower=0.050)
    t.piping(e, 0.0021)
    for h in ("hole+", "hole-"):
        t.finish(cut.edge(h), radius=0.0021)
    e = cut.edge("neck")
    t.lip(e)
    # lapels: widest over the chest, a narrow collar behind
    t.band(e, lambda f: 0.013 + 0.034 * math.exp(-((min(f, 1.0 - f) - 0.17) / 0.075) ** 2), SECONDARY, lift=0.0016, steps=4)
    t.piping(e, 0.0019)
    t.lie_on_cloth()
    for k, z in enumerate((0.965, 1.012, 1.059, 1.106, 1.153)):   # frogging
        half = 0.036 + 0.005 * k
        n = _front(t, 0.0, z)[1]
        line = np.array(_across(t, -half, half, z, 11))
        nn = np.array([_front(t, x, z)[1] for x in np.linspace(-half, half, 11)])
        t.rope(line + nn * 0.0016, nn, 0.0021, TRIM, sides=4)
        t.button(line[5] + n * 0.0024, n, 0.0060)
        for i in (0, -1):
            t.gem(line[i] + nn[i] * 0.0008, nn[i], (0.0, 0.0, 1.0), 0.0052, 0.0052, 0.0030, pal=TRIM, segs=6, bezel=None, facet=False)
    for s in (1, -1):
        _epaulette(t, s, t.off + 0.0030)


def _starlight_bustier(t):
    form = t.form
    body = Tube(form, low=lambda d: 0.938 - 0.010 * float(smooth(40.0, 0.0, abs(d))), high=_sweetheart(1.194, 1.238, 1.168, 1.206), nr=13,
                columns=_columns((30.0, 62.0, 95.0, 135.0), 46))
    body.ease(t.off).taut()
    t.top(body)
    t.lie_on_cloth()
    e = body.edge("top")
    t.lip(e)
    t.band(e, 0.024, TRIM, flower=0.046)
    t.piping(e, 0.0024)
    _boning(t, body, (30.0, 62.0, 95.0, 135.0), 0.0014, mat="mat_cloth")
    e = body.edge("hem")
    before, t.base = t.base, Rest(form.torso, t.off - 0.0010)
    t.frill(e.p + e.n * 0.0004, e.n, None, 0.112, 11, 0.0170, rows=4, per_wave=6, pal=SECONDARY, edge_pal=TRIM, closed=True, foot=e.q, gather=0.10,
            flare=0.26, u=2.0, v=(-0.76, -0.10))
    t.base = before
    t.band(e, 0.022, TRIM, flower=0.046)
    t.piping(e, 0.0026)
    at, n = _front(t, 0.0, 1.186)
    t.gem(at + n * 0.0030, n, (0.0, 0.0, 1.0), 0.0100, 0.0125, 0.0070, pal=SECONDARY)
    ang = np.radians(np.linspace(118.0, 422.0, 17))               # crescent moon around the stone
    moon = np.concatenate([np.stack([1.75 * np.cos(ang), 1.75 * np.sin(ang)], 1), np.stack([1.38 * np.cos(ang[1:-1]), 0.18 + 1.42 * np.sin(ang[1:-1])], 1)[::-1]])
    y = unit(np.array([0.0, 0.0, 1.0]) - n * n[2])
    x = np.cross(y, n)
    m = len(ang)
    outer, inner = moon[:m], np.vstack([moon[:1], moon[m:][::-1], moon[m - 1:m]])
    put = lambda ab, h: np.array([at + (x * a + y * b) * 0.0125 + n * h for a, b in ab])
    t._hold = at
    t.grid([put(outer, 0.0002), put(outer, 0.0024), put(0.5 * (outer + inner), 0.0044), put(inner, 0.0024), put(inner, 0.0002)][::-1], pal=TRIM, mat="mat_metal")
    t._hold = None


def _tartan_bodice(t):
    form = t.form
    cut = Cut(form, hem=[(0, 0.916), (28, 0.928), (90, 0.926), (180, 0.922)],
              neck_f=[(0.0, 1.204), (0.034, 1.206), (0.058, 1.226), (0.070, 1.29), (0.074, 1.338)], neck_b=[(0.0, 1.262), (0.040, 1.268), (0.066, 1.300), (0.074, 1.338)],
              tip=0.104, under=1.168, nc=13, nr=22)
    cut.ease(lambda q: t.off + 0.0006 + 0.0110 * smooth(0.985, 0.922, q[:, 2])).taut()
    t.top(cut)
    t.lie_on_cloth()
    for h in ("hole+", "hole-"):
        t.finish(cut.edge(h), radius=0.0021)
    e = cut.edge("neck")
    t.lip(e)
    t.band(e, 0.014, SECONDARY)
    t.piping(e, 0.0021)
    e = cut.edge("hem")
    t.lip(e)
    t.band(e, 0.052, SECONDARY, steps=4)
    t.piping(e, 0.0023)
    t.lie_on_cloth()
    for c in (0.0042, -0.0042):
        t.rope([_front(t, c, z)[0] for z in np.linspace(0.922, 1.196, 22)], (0.0, 1.0, 0.0), 0.0014, TRIM, sides=4)
    for z in (0.952, 1.024, 1.096):
        _buckled_strap(t, _across(t, -0.058, 0.058, z), 0.017, (0.026, 0.027))


def _harness(t):
    form = t.form
    rest = t.base = t.last = Rest(form.chest, t.off + 0.0006)
    ring = lambda z, m=72: [form.around(d, z(d) if callable(z) else z) for d in np.linspace(-180, 180, m, endpoint=False)]
    with t.on("chest"):
        for s in (1, -1):
            f, b = (lambda x, z: form.front(s * x, z)), (lambda x, z: form.back(s * x, z))
            line = form.lay([f(0.046, 0.985), f(0.047, 1.060), f(0.052, 1.120), f(0.060, 1.200), f(0.068, 1.280), form.ridge(s * 0.071), b(0.056, 1.290),
                             b(0.016, 1.215), b(-0.020, 1.140), b(-0.040, 1.060), b(-0.046, 0.990)], 90)
            t.strap(line, 0.024, 0.0024, keep=36)
            for z in (1.236, 1.160):
                x = float(np.interp(z, (1.120, 1.200, 1.280), (0.052, 0.060, 0.068)))
                p = form.front(s * x, z)
                t.buckle(p, form.front(s * x * 1.02, z + 0.012) - p, 0.021, 0.033, 0.0038, 0.0030, lift=0.0026)
        t.strap(ring(0.985), 0.046, 0.0052, closed=True)
        t.strap(ring(lambda d: float(curve([(0, 1.112), (45, 1.108), (90, 1.120), (180, 1.140)], abs(d)))), 0.026, 0.0048, closed=True, pal=SECONDARY)
        t.base = t.last = Rest(form.chest, rest.off + 0.0052)
        for dz in (0.0185, -0.0185):                                  # stitched borders of the wide belt
            q = np.array(ring(0.985 + dz, 44))
            p, n = zip(*(t.base.project(x) for x in q))
            t.rope(np.array(p), np.array(n), 0.0013, SECONDARY, sides=4, closed=True, foot=q)
        t.buckle(form.front(0.0, 0.985), (1.0, 0.0, 0.0), 0.046, 0.056, 0.0050, 0.0040)
        for s in (1, -1):
            for x, z in ((0.047, 1.109), (0.046, 0.985)):
                at, n = t.base.project(form.front(s * x, z))
                t.gem(at - n * 0.0004, n, (0.0, 0.0, 1.0), 0.0076, 0.0076, 0.0034, pal=TRIM, segs=12, bezel=None, facet=False)
            for d in (62.0, 112.0):                                   # loops for tools
                at, n = t.base.project(form.around(s * d, 0.985))
                t.badge(at, n, (0.0, 0.0, 1.0), np.array(RECT) * (0.0075, 0.0265), 0.0036, pal=SECONDARY, mat="mat_cloth")
        t.base = t.last = Rest(form.chest, rest.off + 0.0024)
        at, n = t.base.project(form.back(0.0, 1.178))                 # plate where the straps cross
        t.badge(at, n, (0.0, 0.0, 1.0), np.array([(math.cos(a), 1.15 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)]) * 0.0185, 0.0030)
        t.star(at + n * 0.0031, n, (0.0, 0.0, 1.0), 0.0100, 0.0135, 0.0016, pal=SECONDARY)


def _gothic_corset(t):
    form = t.form
    body = Tube(form, low=lambda d: float(curve([(0, 0.872), (24, 0.888), (60, 0.902), (90, 0.900), (180, 0.894)], abs(d))),
                high=_sweetheart(1.196, 1.238, 1.166, 1.196), nr=14, columns=_columns((11.0, 34.0, 62.0, 95.0, 130.0), 46))
    body.ease(t.off).taut()
    t.top(body)
    t.lie_on_cloth()
    top, hem = body.edge("top"), body.edge("hem")
    before, t.base = t.base, Rest(form.torso, t.off - 0.0020)
    t.frill(hem.p + hem.n * 0.0002, hem.n, None, 0.044, 24, 0.0070, rows=2, per_wave=4, pal=SECONDARY, mat="mat_sheer", closed=True, foot=hem.q, u=6.0, v=(-0.76, -0.36), flare=0.22)
    t.base = before
    t.frill(top.p - top.n * 0.0004, top.n, -top.way * -1.0, 0.016, 26, 0.0036, rows=2, per_wave=4, pal=SECONDARY, mat="mat_sheer", closed=True, foot=top.q, u=6.0,
            v=(-0.75, -0.60), flare=0.12)
    for e in (top, hem):
        t.lip(e)
        t.band(e, 0.022, SECONDARY, flower=0.046)
        t.piping(e, 0.0023)
    _boning(t, body, (34.0, 62.0, 95.0, 130.0, 180.0), 0.0015, mat="mat_cloth")
    line = [_front(t, 0.0, z)[0] for z in np.linspace(0.878, 1.190, 34)]
    t.strap(line, 0.024, 0.0020, pal=TRIM, keep=14)
    t.lie_on_cloth()
    for z in np.linspace(0.925, 1.135, 5):                          # busk
        at, n = _front(t, 0.0, z)
        t.badge(at + n * 0.0022, n, (0.0, 0.0, 1.0), np.array(RECT) * (0.0165, 0.0058), 0.0024, pal=SECONDARY)
        t.button(at + n * 0.0040, n, 0.0040)
    at, n = _front(t, 0.0, 1.186)
    t.bow(at + n * 0.0060, n, (0.0, 0.0, 1.0), 0.032, pal=TRIM, tails=1.2)


def _cincher(t):
    form = t.form
    body = Tube(form, low=lambda d: float(curve([(0, 0.910), (22, 0.926), (60, 0.938), (180, 0.934)], abs(d))),
                high=lambda d: float(curve([(0, 1.112), (16, 1.098), (40, 1.084), (70, 1.092), (180, 1.092)], abs(d))), nr=9, columns=_columns((30.0, 62.0, 95.0, 135.0), 44))
    body.ease(t.off + 0.0004).taut()
    t.top(body)
    t.lie_on_cloth()
    for w in ("top", "hem"):
        e = body.edge(w)
        t.lip(e)
        t.band(e, 0.017, TRIM)
        t.piping(e, 0.0023)
    _boning(t, body, (30.0, 62.0, 95.0, 135.0, 180.0), 0.0018, SECONDARY, "mat_cloth")
    for z in (0.984, 1.044):
        ring = [t.base.project(form.around(d, z))[0] for d in np.linspace(-180, 180, 64, endpoint=False)]
        t.strap(ring, 0.018, 0.0024, closed=True, pal=SECONDARY)
        t.buckle(_front(t, 0.0, z)[0], (1.0, 0.0, 0.0), 0.027, 0.029, 0.0038, 0.0032, lift=0.0026)
        for s in (1, -1):
            at, n = _front(t, s * 0.034, z)
            t.button(at + n * 0.0028, n, 0.0034, h=0.0016)


def _waist_sash(t):
    form = t.form
    tilt = lambda d: math.sin(math.radians(d) + 0.35)              # higher on the left, knotted on the right hip
    body = Tube(form, low=lambda d: 0.918 - 0.026 * tilt(d), high=lambda d: 1.022 - 0.022 * tilt(d), nc=52, nr=20)
    f = np.concatenate([[0.0, 0.01], np.linspace(0.0, 1.0, 21)[1:-1], [0.99, 1.0]])
    drift = 0.35 * np.sin(np.radians(body.deg * 1.0 + 40.0))
    body.ease(lambda q: t.off + 0.0040 + 0.0090 * smooth(0.975, 0.905, q[:, 2])).taut(0.012, edges=1.0)
    body.off["all"] += 0.0032 * (0.5 + 0.5 * np.cos(2.0 * math.pi * (f[:, None] * 5.0 + drift[None]))) * np.sin(math.pi * np.clip(f, 0.02, 0.98))[:, None] ** 0.4
    t.top(body, lambda k, r, c: SECONDARY if int(min(f[r + 1], 0.999) * 5.0) == 2 else PRIMARY)
    t.lie_on_cloth()
    for w in ("top", "hem"):
        t.finish(body.edge(w), radius=0.0021)
    at, n = t.base.project(form.around(66.0, 0.950))
    up = unit(form.around(66.0, 0.975) - form.around(66.0, 0.885))     # the ends hang along the hip
    n = unit(n - up * (n @ up))
    t.bow(at + n * 0.0110, n, up, 0.052, pal=PRIMARY, knot=SECONDARY, tails=1.35)
    t.gem(at + n * 0.0260, n, (0.0, 0.0, 1.0), 0.0105, 0.0125, 0.0070, pal=SECONDARY)
    for low, end, thick in ((0.040, -32.0, 0.0019), (0.022, -22.0, 0.0015)):       # chain swags with drops
        u = np.linspace(0.0, 1.0, 19)
        line, nn, _, _ = form.torso.near([form.around(56.0 + (end - 56.0) * x, 0.968 - low * math.sin(math.pi * x)) for x in u])
        line = line + nn * (t.off + 0.0155)
        t.rope(line, nn, thick, TRIM, "mat_metal", sides=4)
        for i in (4, 9, 14):
            t.gem(line[i] + nn[i] * 0.0006 - np.array([0.0, 0.0, 0.0085]), nn[i], (0.0, 0.0, 1.0), 0.0052, 0.0076, 0.0044, pal=SECONDARY, segs=8)


PIECES = {
    "inner_01a_royal_jabot_poet": _jabot_poet,
    "inner_01b_laced_vneck_poet": _vneck_poet,
    "inner_02b_chantilly_choker_lace": _chantilly,
    "inner_03a_pastoral_offshoulder": _pastoral,
    "inner_04a_duelist_sleeveless_knit": _duelist_knit,
    "inner_05b_knight_flared_doublet": _knight_doublet,
    "inner_06a_celestial_star_tunic": _star_tunic,
    "inner_07a_jewel_halter_camisole": _jewel_halter,
    "inner_08b_rebel_bandage_blouse": _bandage_wrap,
    "inner_09a_cropped_baby_tee": _baby_tee,
    "inner_09b_sweetheart_bandeau_crop": _bandeau,
    "inner_10a_cropped_sailor_top": _sailor,
    "inner_10b_spaghetti_cropped_cami": _cami,
    "inner_11a_tiefront_puff_crop": _tie_front,
    "inner_11b_sidecutout_bodysuit": _racing_bodysuit,
    "mid_01a_royal_brocade_corset": _brocade_corset,
    "mid_02a_courser_leather_vest": _leather_vest,
    "mid_03b_valkyrie_engraved_cuirass": _cuirass,
    "mid_04b_musketeer_epaulette_jerkin": _jerkin,
    "mid_05a_arcane_starlight_bustier": _starlight_bustier,
    "mid_06b_highland_buckled_tartan": _tartan_bodice,
    "mid_07b_sky_aviator_harness": _harness,
    "mid_08b_gothic_lace_corset": _gothic_corset,
    "mid_09a_underbust_leather_cincher": _cincher,
    "mid_09b_jeweled_waist_sash": _waist_sash,
}
