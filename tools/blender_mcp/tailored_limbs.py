"""
tailored_limbs.py - The patterns of stockings, socks, tights, garters, gloves, arm warmers and gauntlets, on the
dress form of tailoring.py.

`PIECES` names one function per item, each called with a Tailor. The hand of a glove is still the shell of the
garment builder, because it has to follow every finger; its rough end lies under the cloth of the forearm.
"""

import math

import numpy as np

from tailored_bottoms import Trousers, knee_rows, leg_axis, leg_part, leg_ring
from tailored_coats import _fur_cuff
from tailoring import PLAIN, PLAIN_SIZE, PRIMARY, SECONDARY, TRIM, Rest, Tube, cover, smooth, unit

SOCK_HEM = 0.120        # the game cuts legwear at 0.165 m and adds the foot
PLAIN_V = (-0.62, -0.48)
LACE_V = (-0.18, -0.01)


# =============================================================================
# LEGS
# =============================================================================

def _rings(form, s, heights, n):
    """Even rings round a leg: points and normals [row][column]."""
    skin = form.leg[s]
    q = np.array([leg_ring(form, s, float(z), n)[:-1] for z in heights])
    m = skin.near(q.reshape(-1, 3))[1].reshape(q.shape)
    for _ in range(3):
        m = unit(m + 0.5 * (np.roll(m, 1, 1) + np.roll(m, -1, 1)))
    return q, m


def _raise(q, m, off, skin, sag=0.0006):
    """Points `off` over the skin, and higher where a flat face would come closer."""
    off = np.zeros(q.shape[:2]) + off
    wrap = lambda x: np.concatenate([x, x[:, :1]], axis=1)
    up = cover([wrap(q + m * off[..., None])], [wrap(m)], skin, [wrap(off) - sag])[0]
    return q + m * (off + np.maximum(up[:, :-1], np.r_["1", up[:, -1:], up[:, 1:-1]]))[..., None]


def _leg(t, s, low, high, extra=0.0004, rows=14, n=24, pal=PRIMARY, mat="mat_cloth", v=PLAIN_V, ribs=None, heights=None):
    """Stocking from `low` to `high`. pal: a colour, or a function (lower, upper height) of a row. ribs: (number, depth). Returns its lower and its upper edge."""
    if heights is None:
        heights = np.linspace(low, high, rows + 1)
        if low < 0.44 and high > 0.52:
            heights[:-1] = np.interp(knee_rows(heights[:-1]), np.arange(rows), heights[:-1])      # the band at the top needs its row
    q, m = _rings(t.form, s, heights, n)
    off = t.off + extra
    if ribs:
        off = off + ribs[1] * (0.5 + 0.5 * np.cos(ribs[0] * 2.0 * math.pi * np.arange(n) / n))[None]
    shade = (lambda r, c: pal(heights[r], heights[r + 1])) if callable(pal) else pal
    with leg_part(t, s):
        return t.tube(_raise(q, m, off, t.form.leg[s]), m, q, shade, mat, 1.0, v)


def _leg_band(t, s, low, high, extra, thick=0.0016, pal=SECONDARY, mat="mat_cloth", cord=None, n=24, flare=0.0, rows=0):
    """Firm band round a leg, with a cord on both edges. rows: for a band over the knee, which has to bend with it."""
    (q0, q1), (m0, m1) = _rings(t.form, s, (low, high), n)
    off = t.off + extra
    with leg_part(t, s):
        if rows:
            q, m = _rings(t.form, s, np.linspace(low, high, rows + 1), n)
            t.tube(_raise(q, m, off + thick, t.form.leg[s]), m, q, pal, mat, PLAIN_SIZE, (PLAIN[1], PLAIN[1] + 0.2 * PLAIN_SIZE), u0=PLAIN[0])
        else:
            t.belt((q0, m0), (q1, m1), off, thick, pal, mat, flare, rows=0)
        if cord is not None:
            for q, m, h in ((q0, m0, off + thick * 0.8), (q1, m1, off + thick * 0.8 + flare)):
                t.rope(q + m * h, m, 0.0013, cord, closed=True, foot=q, sides=4)


def _leg_frill(t, s, z, length, waves, depth, extra=0.0010, up=False, pal=SECONDARY, mat="mat_sheer", edge_pal=None):
    """Lace ruffle that hangs from a line round the leg, or stands up from it."""
    (q,), (m,) = _rings(t.form, s, (z,), 28)
    before, t.base = t.base, Rest(t.form.leg[s], t.off + extra)
    with leg_part(t, s):
        t.frill(q + m * (t.off + extra), m, np.array([0.0, 0.0, 1.0 if up else -1.0]), length, waves, depth, rows=2, per_wave=4, pal=pal, mat=mat,
                closed=True, foot=q, rest=True, flare=0.04, v=LACE_V, edge_pal=edge_pal)
    t.base = before


def _leg_point(t, s, z, side, front, high):
    """Point on the outside of the leg and its normal, `high` metres over the skin."""
    d = unit(np.array([s * side, front, 0.0]))
    m = leg_axis(t.form, s, z)
    q, n, _, _ = t.form.leg[s].near(t.form._cast(t.form.leg[s], m + 0.14 * d, -d)[None])
    n = unit(n[0] * np.array([1.0, 1.0, 0.25]))
    return q[0] + n * (t.off + high), n


def _tights(t, mat="mat_cloth", waist=0.938, u=1.0, v=(-0.72, -0.18), taut=0.006, lower=None):
    """lower: how much closer to the skin the cloth lies at a height."""
    cut = Trousers(t.form, waist, SOCK_HEM, nc=18, up=8, down=16)
    cut.ease(t.off + 0.0002).taut(taut)
    for k in cut.names if lower else ():
        cut.off[k] = cut.off[k] - lower(cut.q[k][..., 2])
    cut.part()
    cut.sew(t, mat=mat, v=v, u=u)
    e = cut.edge("waist")
    with t.on("whole"):
        t.lip(e, thick=0.0010, pal=PRIMARY, mat=mat)
    t.lie_on_cloth()
    return cut


def _bow_stockings(t):
    for s in (1, -1):
        _, top = _leg(t, s, SOCK_HEM, 0.532, rows=15)
        with leg_part(t, s):
            t.lip(top, pal=PRIMARY)
        _leg_band(t, s, 0.517, 0.535, 0.0014, 0.0012, pal=SECONDARY)
        _leg_frill(t, s, 0.534, 0.026, 14, 0.0028, up=True)
        at, n = _leg_point(t, s, 0.526, 0.72, 0.69, 0.0022)
        with leg_part(t, s):
            t.bow(at, n, (0.0, 0.0, 1.0), 0.019, pal=TRIM, knot=TRIM, tails=1.6)


def _garter_hose(t):
    form = t.form
    for s in (1, -1):
        _leg(t, s, SOCK_HEM, 0.640, rows=13, mat="mat_sheer")
        _, top = _leg(t, s, 0.632, 0.682, 0.0010, rows=2, pal=SECONDARY)
        with leg_part(t, s):
            t.lip(top, pal=SECONDARY)
        _leg_band(t, s, 0.630, 0.636, 0.0010, 0.0008, pal=TRIM)
    belt = Tube(form, lambda d: 0.898, lambda d: 0.936, nc=40, nr=2)
    belt.ease(t.off + 0.0002).taut(0.0010, edges=1.0)
    t.top(belt, SECONDARY)
    with t.on("whole"):
        for which in ("top", "hem"):
            t.lip(belt.edge(which), thick=0.0008)
            t.piping(belt.edge(which), 0.0008, TRIM)
        over = Rest(form.whole, t.off + 0.0005)
        for s in (1, -1):
            for front in (1.0, -1.0):                                 # four straps with gold clips
                top = form.around(s * (48.0 if front > 0.0 else 134.0), 0.903, form.whole)
                d = unit(np.array([s * 0.42, front, 0.0]))
                low = form._cast(form.leg[s], leg_axis(form, s, 0.664) + 0.14 * d, -d)
                line = form.lay([top, 0.5 * (top + low), low], 26, form.whole)
                t.strap(line, 0.0085, 0.0009, pal=SECONDARY, surface=over, keep=8)
                n = form.whole.near(line[-2:-1])[1][0]
                t.gem(line[-2] + n * (t.off + 0.0018), n, (0.0, 0.0, 1.0), 0.0058, 0.0085, 0.0015, pal=TRIM, segs=8, bezel=None, facet=False)


def _velvet_tights(t):
    cut = _tights(t, taut=0.0015)
    for s in (1, -1):                                                 # gold cord down the outside
        k = "r" if s > 0 else "l"
        c = cut.q[k].shape[1] // 2
        p, n, q = cut.points(k)[1:-1, c], cut.n[k][1:-1, c], cut.q[k][1:-1, c]
        with leg_part(t, s):
            t.strap(p, 0.0105, 0.0008, pal=TRIM, keep=22)


def _ankle_warmers(t):
    _tights(t, taut=0.0015)
    for s in (1, -1):
        extra = 0.0020 + 0.0010 * smooth(0.25, 0.32, np.linspace(SOCK_HEM, 0.345, 10))[:, None]      # over the calf, where the tights have few rows
        low, top = _leg(t, s, SOCK_HEM, 0.345, extra, rows=9, n=39, pal=SECONDARY, ribs=(13, 0.0016))
        with leg_part(t, s):
            t.lip(top, pal=SECONDARY)
        _leg_band(t, s, 0.332, 0.350, 0.0054, 0.0020, pal=TRIM)


def _sparkle_hose(t):
    for s in (1, -1):
        _, top = _leg(t, s, SOCK_HEM, 0.676, rows=24, mat="mat_sheer", v=(-0.70, -0.30), pal=lambda a, b: (min(1.0, max(0.0, (a - SOCK_HEM) / 0.533)), 0.0))
        _leg_band(t, s, 0.662, 0.680, 0.0006, 0.0012, pal=TRIM)


def _rebel_stripes(t):
    wide = 1.0 / 26.0
    lines = [SOCK_HEM] + [k * wide for k in range(4, 19)]
    for s, top in ((-1, 0.730), (1, 0.240)):
        z = [x for x in lines if x < top]
        rows = sorted(z + [a + x * (b - a) for a, b in zip(z, z[1:]) for x in ((0.25, 0.5, 0.75) if 0.45 < b and a < 0.60 else (0.5,))])      # more over the knee
        pal = lambda a, b: SECONDARY if int(0.5 * (a + b) * 26.0) % 2 == 0 else PRIMARY
        _, e = _leg(t, s, 0.0, 0.0, heights=rows, pal=pal)
        with leg_part(t, s):
            t.lip(e, pal=PRIMARY)
        _leg_band(t, s, rows[-1] - 0.012, rows[-1] + 0.001, 0.0006, 0.0014, pal=PRIMARY)
    _leg_band(t, 1, 0.648, 0.676, 0.0004, 0.0020, pal=SECONDARY)
    at, n = _leg_point(t, 1, 0.662, 0.80, 0.60, 0.0022)
    with leg_part(t, 1):
        before, t.base = t.base, Rest(t.form.leg[1], t.off + 0.0024)
        t.buckle(at, (-n[1], n[0], 0.0), 0.024, 0.034, 0.0032, 0.0026)
        t.base = before


def _knee_socks(t):
    for s in (1, -1):
        _, top = _leg(t, s, SOCK_HEM, 0.500, rows=14)
        with leg_part(t, s):
            t.lip(top, pal=PRIMARY)
        _leg_frill(t, s, 0.502, 0.030, 16, 0.0030)
        _leg_band(t, s, 0.494, 0.506, 0.0008, 0.0014, pal=SECONDARY)


def _maille(t):
    # the knee band has to fit into over-knee boots: the mail under it makes room
    _tights(t, "mat_metal", 0.920, 1.0, (-2.10, -0.02), 0.0030, lambda z: 0.0014 * smooth(0.482, 0.500, z) * smooth(0.578, 0.560, z))
    for s in (1, -1):
        _leg_band(t, s, 0.508, 0.552, -0.0006, 0.0016, pal=TRIM, mat="mat_metal", cord=TRIM, rows=4)


def _ankle_socks(t):
    for s in (1, -1):
        _, top = _leg(t, s, SOCK_HEM, 0.206, rows=4)
        with leg_part(t, s):
            t.lip(top, pal=PRIMARY)
        _leg_frill(t, s, 0.209, 0.030, 12, 0.0034)
        _leg_band(t, s, 0.202, 0.212, 0.0008, 0.0014, pal=TRIM)


def _fishnets(t):
    for s in (1, -1):
        _leg(t, s, SOCK_HEM, 0.662, rows=17, mat="mat_sheer", v=(-1.34, -0.01))
        _, top = _leg(t, s, 0.652, 0.692, 0.0010, rows=2, pal=SECONDARY)
        with leg_part(t, s):
            t.lip(top, pal=SECONDARY)
        _leg_band(t, s, 0.685, 0.694, 0.0010, 0.0010, pal=TRIM)


def _garter(t):
    s = -1
    _leg_frill(t, s, 0.620, 0.016, 15, 0.0026, up=True, pal=PRIMARY)
    _leg_frill(t, s, 0.606, 0.016, 15, 0.0026, pal=PRIMARY)
    _leg_band(t, s, 0.603, 0.623, 0.0010, 0.0016, pal=SECONDARY, cord=TRIM)
    at, n = _leg_point(t, s, 0.613, 0.55, 0.83, 0.0030)
    with leg_part(t, s):
        t.bow(at, n, (0.0, 0.0, 1.0), 0.017, pal=SECONDARY, knot=SECONDARY, tails=1.2)
        t.gem(at + n * 0.0036, n, (0.0, 0.0, 1.0), 0.0056, 0.0066, 0.0032, pal=TRIM)


# =============================================================================
# ARMS
# =============================================================================

def _arm(t, s, a0, a1, extra=0.0008, rows=8, n=20, pal=PRIMARY, mat="mat_cloth", v=PLAIN_V, puff=None):
    """Cloth round an arm between two lengths from the shoulder. puff(share, upper side 0..1) adds width."""
    form, skin = t.form, t.form.arm[s]
    q = np.array([form.arm_ring(s, a, n)[0] for a in np.linspace(a0, a1, rows + 1)])
    m = np.array([form.arm_ring(s, a, n)[1] for a in np.linspace(a0, a1, rows + 1)])
    off = np.full(q.shape[:2], t.off + extra)
    if puff is not None:
        top = 0.5 - 0.5 * np.cos(2.0 * math.pi * np.arange(n) / n)
        off += np.array([np.zeros(n) + puff(x, top) for x in np.linspace(0.0, 1.0, rows + 1)])
    with t.on("shirt"):
        return t.tube(_raise(q, m, off, skin), m, q, pal, mat, 1.0, v)


def _hand(t, pal=PRIMARY, start=0.446, end=9.0):
    """Shell of the hand from the garment builder, a little wider over the back of the hand."""
    ramp = lambda co, n: co + n * (0.0025 * float(smooth(0.43, 0.48, abs(co.x))) * float(smooth(0.1, 0.5, abs(n.z))))
    arm = lambda c: t.gb.ref.arm_t(c, -1 if c.x < 0 else 1)
    t.gb.add_body_shell(lambda c, n, p: abs(c.x) > start and (end > 8.0 or arm(c) <= end), mat="mat_cloth", uv2_fn=lambda co: pal, deform_fn=ramp, rolled_lip_mm=0.0)


def _arm_band(t, s, a0, a1, extra, thick=0.0018, pal=SECONDARY, mat="mat_cloth", cord=None, flare=0.0, rows=0):
    off = t.off + extra
    t.cuff(s, a0, a1, off, thick, n=18, pal=pal, mat=mat, flare=flare, rows=rows)
    if cord is not None:
        for a, h in ((a0, off + thick * 0.8), (a1, off + thick * 0.8 + flare)):
            ring, out = t.form.arm_ring(s, a, 18)
            with t.on("shirt"):
                t.rope(ring + out * h, out, 0.0014, cord, mat, closed=True, foot=ring, sides=4)


def _arm_frill(t, s, a, length, waves, depth, extra=0.0016, back=False, flare=0.35, pal=SECONDARY, mat="mat_sheer", edge_pal=None, rows=3):
    """Ruffle round an arm that falls towards the hand, or `back` towards the shoulder."""
    q, out = t.form.arm_ring(s, a, 28)
    d = t.form.limb(s, a)[1] * (-1.0 if back else 1.0)
    with t.on("shirt"):
        t.frill(q + out * (t.off + extra), out, d, length, waves, depth, rows=rows, per_wave=4, pal=pal, mat=mat, closed=True, foot=q, flare=flare,
                v=LACE_V, edge_pal=edge_pal, away=(t.form.arm[s], t.off + extra))


def _arm_point(t, s, a, degrees, high):
    """Point over the arm and its normal. degrees: 0 under the arm, 90 in front, 180 on top."""
    q, out = t.form.arm_ring(s, a, [math.radians(degrees)])
    return q[0] + out[0] * (t.off + high), out[0], t.form.limb(s, a)[1]


def _arm_bow(t, s, a, size, high, pal=TRIM, degrees=170.0, tails=1.5):
    at, n, d = _arm_point(t, s, a, degrees, high)
    with t.on("shirt"):
        t.bow(at, n, -d, size, pal=pal, knot=pal, tails=tails)


def _wrist_seam(t, s, extra=0.0008, pal=PRIMARY):
    """Flat seam over the place where the forearm of a glove meets the hand."""
    _arm_band(t, s, 0.424, 0.446, extra + 0.0022, 0.0018, pal=pal)


def _lace_sleeves(t):
    for s in (1, -1):
        up, _ = _arm(t, s, 0.222, 0.446, 0.0008, 9, mat="mat_sheer", v=(-0.95, -0.05), puff=lambda x, top: 0.0045 * (1.0 - x) ** 1.5)
        _arm_frill(t, s, 0.226, 0.026, 11, 0.0050, 0.0050, back=True, flare=0.25)
        _arm_band(t, s, 0.219, 0.233, 0.0052, 0.0016, pal=TRIM)
        _arm_band(t, s, 0.434, 0.450, 0.0010, 0.0016, pal=TRIM)
        _arm_bow(t, s, 0.226, 0.022, 0.0078, SECONDARY)


def _falconer(t):
    _hand(t)
    for s in (1, -1):
        _arm(t, s, 0.318, 0.438, 0.0010, 3, 18)
        _wrist_seam(t, s, 0.0010)
        up, low = _arm(t, s, 0.258, 0.336, 0.0024, 3, 18, pal=SECONDARY, puff=lambda x, top: 0.0120 * (1.0 - x) ** 1.2)
        with t.on("shirt"):
            for e in (up, low):
                t.lip(e, pal=SECONDARY)
                t.piping(e, 0.0017, TRIM)
        _arm_band(t, s, 0.352, 0.374, 0.0014, 0.0024, pal=SECONDARY)
        at, n, d = _arm_point(t, s, 0.363, 165.0, 0.0030)
        before, t.base = t.base, Rest(t.form.arm[s], t.off + 0.0038)
        with t.on("shirt"):
            t.buckle(at, np.cross(d, n), 0.018, 0.026, 0.0028, 0.0024)
        t.base = before


def _demi_gauntlets(t):
    _hand(t, SECONDARY, end=1.10)
    for s in (1, -1):
        _arm(t, s, 0.395, 0.438, 0.0006, 2, pal=SECONDARY)
        _wrist_seam(t, s, 0.0006, SECONDARY)
        edges = [(0.248, 0.330, 0.0026, 0.0040), (0.318, 0.386, 0.0042, 0.0024), (0.374, 0.420, 0.0030, 0.0022)]
        for k, (a0, a1, low, wide) in enumerate(edges):               # three plates, each over the next one
            first, last = _arm(t, s, a0, a1, low, 3, 20, mat="mat_metal", v=(-0.45, -0.38),
                               puff=(lambda x, top, w=wide: w * (1.0 - x) ** 1.2) if k == 0 else (lambda x, top, w=wide: w * x ** 1.5))
            with t.on("shirt"):
                for e in (first, last):
                    t.lip(e, pal=TRIM, mat="mat_metal", thick=0.0014)
                    if (k, e is first) != (1, True) and (k, e is first) != (2, True):
                        t.piping(e, 0.0017, TRIM, "mat_metal")
        before, t.base = t.base, Rest(t.form.arm[s], 0.0)
        at, n, d = _arm_point(t, s, 0.286, 172.0, 0.0050)
        with t.on("shirt"):
            t.gem(at, n, -d, 0.0090, 0.0120, 0.0040, pal=SECONDARY)
        t.base = before


def _brawler(t):
    _hand(t, end=1.08)
    for s in (1, -1):
        _wrist_seam(t, s, 0.0008)
        up, _ = _arm(t, s, 0.338, 0.438, 0.0008, 4)
        with t.on("shirt"):
            t.lip(up, pal=PRIMARY)
            t.piping(up, 0.0016, TRIM)
        for a in (0.364, 0.400):
            _arm_band(t, s, a - 0.010, a + 0.010, 0.0012, 0.0026, pal=SECONDARY)
            at, n, d = _arm_point(t, s, a, 168.0, 0.0030)
            before, t.base = t.base, Rest(t.form.arm[s], t.off + 0.0038)
            with t.on("shirt"):
                t.buckle(at, np.cross(d, n), 0.017, 0.025, 0.0027, 0.0024)
            t.base = before


def _wristlets(t):
    for s in (1, -1):
        _arm_frill(t, s, 0.350, 0.082, 9, 0.0085, 0.0020, flare=0.24, edge_pal=TRIM, rows=5)
        _arm_frill(t, s, 0.350, 0.050, 9, 0.0070, 0.0036, flare=0.32, pal=PRIMARY, edge_pal=TRIM, rows=4)
        _arm_band(t, s, 0.338, 0.356, 0.0010, 0.0026, pal=SECONDARY, cord=TRIM)
        _arm_bow(t, s, 0.347, 0.022, 0.0046)


def _ermine(t):
    _hand(t)
    for s in (1, -1):
        _arm(t, s, 0.312, 0.438, 0.0010, 5)
        _wrist_seam(t, s, 0.0010)
        _fur_cuff(t, s, 0.300, 0.340, t.off + 0.0010, SECONDARY, 8, 5, 0.0070, 0.0040)


def _rune_wraps(t):
    _hand(t, end=1.06)
    for s in (1, -1):
        _wrist_seam(t, s, 0.0006)
        up, _ = _arm(t, s, 0.130, 0.438, 0.0006, 12, 18)
        form = t.form
        with t.on("shirt"):
            t.lip(up, pal=PRIMARY)
            over = Rest(form.arm[s], t.off + 0.0008)
            for turn in (1.0, -1.0):                                  # ribbons wound crosswise up to the elbow
                line = []
                for x in np.linspace(0.0, 1.0, 90):
                    q, _ = form.arm_ring(s, 0.146 + 0.226 * x, [math.pi + turn * 2.0 * math.pi * 2.5 * (x - 0.5)])
                    line.append(q[0])
                t.strap(np.array(line), 0.0120, 0.0010 if turn > 0.0 else 0.0018, pal=SECONDARY, surface=over, keep=42)
        _arm_band(t, s, 0.127, 0.141, 0.0010, 0.0024, pal=TRIM, mat="mat_metal")
        _arm_band(t, s, 0.380, 0.416, 0.0016, 0.0028, pal=TRIM, mat="mat_metal", cord=TRIM)
        at, n, d = _arm_point(t, s, 0.398, 172.0, 0.0046)
        with t.on("shirt"):
            t.gem(at, n, -d, 0.0075, 0.0100, 0.0044, pal=SECONDARY)


def _court_gloves(t):
    _hand(t)
    for s in (1, -1):
        _wrist_seam(t, s, 0.0010)
        up, _ = _arm(t, s, 0.372, 0.438, 0.0010, 3)
        with t.on("shirt"):
            t.lip(up, pal=PRIMARY)
        _arm_frill(t, s, 0.382, 0.032, 11, 0.0060, 0.0024, flare=0.40)
        _arm_frill(t, s, 0.382, 0.018, 11, 0.0040, 0.0024, back=True, flare=0.40, rows=2)
        _arm_band(t, s, 0.375, 0.389, 0.0014, 0.0022, pal=PRIMARY, cord=TRIM)
        _arm_bow(t, s, 0.382, 0.021, 0.0046)


def _opera_gloves(t):
    _hand(t)
    for s in (1, -1):
        soft = lambda x, top: 0.0012 + 0.0011 * np.cos(2.0 * math.pi * 5.0 * x) * smooth(0.02, 0.2, x) * smooth(1.0, 0.8, x)
        _arm(t, s, 0.168, 0.438, 0.0008, 12, 16, puff=soft)
        _wrist_seam(t, s, 0.0012)
        up, low = _arm(t, s, 0.160, 0.192, 0.0030, 2, 16, pal=SECONDARY)
        with t.on("shirt"):
            for e in (up, low):
                t.lip(e, pal=SECONDARY)
                t.piping(e, 0.0013, TRIM)
            for a in (0.350, 0.368, 0.386):
                at, n, _ = _arm_point(t, s, a, 60.0, 0.0022)
                t.button(at, n, 0.0048)


def _puff_warmers(t):
    for s in (1, -1):
        gather = lambda x, top: 0.0190 * np.sin(math.pi * x) ** 0.7 * (0.55 + 0.45 * top) + 0.0026 * math.sin(math.pi * x) * np.cos(9.0 * 2.0 * math.pi * np.arange(36) / 36.0)
        _arm(t, s, 0.208, 0.420, 0.0012, 12, 36, mat="mat_sheer", v=(-0.95, -0.15), puff=gather)
        for a in (0.208, 0.420):
            _arm_band(t, s, a - 0.008, a + 0.008, 0.0010, 0.0026, pal=SECONDARY)
        _arm_frill(t, s, 0.202, 0.016, 11, 0.0040, 0.0024, back=True, flare=0.35, pal=PRIMARY, rows=2)
        _arm_frill(t, s, 0.426, 0.018, 11, 0.0040, 0.0024, flare=0.35, pal=PRIMARY, rows=2)
        _arm_bow(t, s, 0.208, 0.022, 0.0046, SECONDARY)


PIECES = {
    "leg_01b_twinbow_thigh_highs": _bow_stockings,
    "leg_02a_goldclip_garter_hose": _garter_hose,
    "leg_03b_goldpiped_velvet_tights": _velvet_tights,
    "leg_04b_ribbed_anklewamer_tights": _ankle_warmers,
    "leg_05a_starlight_sparkle_hose": _sparkle_hose,
    "leg_06a_rebel_asymmetric_stripes": _rebel_stripes,
    "leg_07b_frilled_lace_kneesocks": _knee_socks,
    "leg_08a_knight_maille_chausses": _maille,
    "leg_09a_frilly_lace_ankle_socks": _ankle_socks,
    "leg_09b_diamond_fishnet_tights": _fishnets,
    "leg_10a_jeweled_thigh_garter": _garter,
    "glove_01b_bridal_lace_sleeves": _lace_sleeves,
    "glove_02b_cuffed_falconer_gauntlets": _falconer,
    "glove_03b_valkyrie_demi_gauntlets": _demi_gauntlets,
    "glove_04b_buckle_brawler_gloves": _brawler,
    "glove_05b_sheer_ruffle_wristlets": _wristlets,
    "glove_06a_ermine_velvet_gloves": _ermine,
    "glove_07a_arcane_rune_wraps": _rune_wraps,
    "glove_08b_aristocrat_bow_gloves": _court_gloves,
    "glove_09a_satin_opera_gloves": _opera_gloves,
    "glove_09b_detached_puff_armwarmers": _puff_warmers,
}
