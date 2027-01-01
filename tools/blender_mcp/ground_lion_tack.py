"""Saddle, girth, stirrups and breast strap of the lion, after its approved sheet, with the tools of `ground_tack.py`.

He wears no bridle: the reins run from the rings of the breast strap to her hands. Lines are drawn in pixels of his sheet.
"""
import math

import numpy as np
from mathutils import Vector

import ground_tack as gk
import ground_tack_paint as gp
from ground_hair import unit

PAD = ((483.5, None), (484, 372), (485.2, 388), (486.2, 408), (486.8, 428), (487, 441), (487.6, 446.4), (492, 448), (501, 449.8), (514, 451.2), (531, 451.5), (550, 450), (571, 447), (587, 445.2),
       (592.6, 444.2), (594, 439), (594.2, 427), (593.2, 408), (591, 392), (589.4, 382), (590, None))
FLAP = ((500, 380), (497.2, 391), (496, 404), (496.6, 417), (500.3, 428.5), (507, 437.3), (516.5, 442.3), (528, 443), (539.5, 438.3), (547.8, 428.5), (551.6, 415.5), (552, 402), (551.2, 390), (553.5, 382))
CUSHION = ((550.8, 391), (552, 398.8), (560.5, 399.8), (569.5, 398), (576.5, 393), (581.3, 386), (583.3, 378), (584.2, None))
SKIRT = ((491.5, None), (492.3, 368), (494.8, 377), (498.5, 386), (504, 392), (511, 396), (518, 400.5), (525.5, 402.8), (533, 401.6), (540, 397), (547, 392.8), (555, 391), (563, 388.3),
         (570.5, 382), (576, 374.5), (580.5, 367.5), (582.5, None))
SEAT = {  # rings of the seat from its seam to the middle line: (sx, sy, w)
    "seam": ((493.5, 367, 0), (494.3, 368.5, 8), (496.5, 371.5, 14.5), (504, 374.5, 19), (513, 379.5, 22.5), (525, 383.5, 26.5), (538, 386.3, 29.5), (550, 387, 32), (560, 385, 33.5), (568.5, 380, 32.5),
             (575.5, 373.5, 27), (579.5, 369, 15), (580.7, 367.5, 0)),
    "roll": ((493.2, 363, 0), (494.2, 363, 8), (497.2, 364.5, 14), (505, 367.5, 18), (514, 373, 21.5), (525.5, 377.5, 26), (538, 380, 30), (550, 379.5, 33), (559.5, 376.5, 34.5), (568, 370.5, 32.5),
             (575.5, 364, 26), (580, 359.5, 14), (581.5, 358, 0)),
    "top": ((494.8, 359, 0), (495.8, 359, 5.5), (498.8, 359.5, 9.5), (506.5, 362, 11.5), (515.5, 369, 13), (526, 373.5, 15.5), (538, 374.8, 18), (549.5, 373, 20.5), (559.5, 367.5, 21.5), (567.5, 362, 20),
            (573.8, 358, 15), (577.3, 355.9, 8), (578.3, 355.2, 0)),
    "middle": ((498.5, 356.5, 0), (503.5, 357, 0), (509.5, 363.5, 0), (519, 369.5, 0), (534, 373.3, 0), (547, 371.8, 0), (557.5, 366.5, 0), (566, 360, 0), (572.5, 355.8, 0)),
}
HORN = ((499.5, 361.0, 6.6, 6.2), (499.4, 354.6, 3.9, 4.2), (497.4, 350.9, 5.4, 5.2), (495.8, 348.4, 8.0, 7.0), (495.3, 345.6, 8.7, 7.5), (495.3, 343.4, 7.0, 6.0))  # sx, sy, half length, half width
STYLE = {
    "seat": SEAT, "core": 392.0, "seat row": 372.0, "leathers": 522.0, "stirrup": (0.322, -0.590), "rim": 4.6,
    "skirt lift": ((490, 500, 520, 540, 555, 568, 582), (0.030, 0.030, 0.029, 0.030, 0.034, 0.039, 0.042)),
    "breast": ("flank", (502.0, 399.4), (496.4, 405), (490, 411), (481, 419.5), (472, 428.5), (462, 437), (450, 444.5), (438, 450.5), (430, 454.5), "front", (45.5, 459.5), (40.5, 463)),  # it ends under the mane, far enough in for the pounce, which swings the hair forward
}


class LionSaddle(gk.Saddle):
    def lines(self):
        s = self.style
        self.pad = self.line(PAD, 25, 0.014)
        self.flap = self.line(FLAP, 14, 0.024)
        self.roll = self.flap[:2]  # his flap has no knee roll
        self.cushion = self.line(CUSHION, 7, 0.026)
        self.skirt = self.line(SKIRT, 15, self.skirt_lift)
        d = np.gradient(self.pad, axis=0)
        n = np.stack([-d[:, 1], d[:, 0]], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        mid = np.array([self.pad[:, 0].mean(), 0.5 * self.pad[:, 1].max()])
        n *= np.sign(np.einsum("ij,ij->i", n, mid - self.pad))[:, None]
        self.band = self.pad + n * s["rim"] * self.k
        for i, j in ((0, 1), (-1, -2)):  # the rim meets the spine at a right angle
            self.band[i] = (self.pad[i][0] + math.copysign(s["rim"] * self.k, mid[0] - self.pad[i][0]), 0.0)

    def raise_all(self):
        super().raise_all()
        self.horn()

    def horn(self):
        """The knob on the pommel, whose head leans forward."""
        tack, n, rings = self.tack, 12, []
        w = tack.coat.weights(self.px(499.0, 380.0))
        for sx, sy, a, b in HORN:
            rings.append([tack.put(self.px(sx - a * math.cos(2 * math.pi * i / n), sy, b * math.sin(2 * math.pi * i / n)), w) for i in range(n)])
        tip, cell = tack.put(self.px(HORN[-1][0], HORN[-1][1] - 0.9), w), tack.plain("leather", "horn")
        flat = lambda f: tack.paper.uv(cell, *((0.025 + 0.6 * tack.co[v][0], 0.02 + 0.5 * (tack.co[v][2] - tack.co[rings[0][0]][2])) for v in f))
        for r, q in zip(rings[:-1], rings[1:]):
            mid = np.mean([tack.co[v] for v in r + q], axis=0)
            for i in range(n):
                f = (r[i], r[(i + 1) % n], q[(i + 1) % n], q[i])
                tack.face(f, flat(f), np.mean([tack.co[v] for v in f], axis=0) - mid, 75.0)
        for i in range(n):
            f = (rings[-1][i], rings[-1][(i + 1) % n], tip)
            tack.face(f, flat(f), (0, 0, 1), 75.0)


class LionHarness(gk.Harness):
    def girth(self):
        """The strap comes out below the flap and slants forward to the middle of the belly; a ring joins its two parts."""
        k, s, tack = self.k, self.saddle, self.tack
        skin = lambda r: self.coat.weights(r["base"])  # the girth slides a little with the skin when the elbows pass

        def make():
            top = tack.lay(s.path((514.5, 440), (514.5, 453), (513, 466)), 3.8 * k, ts=(0.0, 0.42, 0.55, 1.0), over=s.pads, floor=((0.0, 0.42, 0.55, 1.0), (0.0175, 0.0165, 0.0150, 0.004)))
            tack.ribbon(top, 0.0045, "leather", "girth top", slope=0.003, weights=skin)
            wide = ((0.0, 0.15, 0.6, 1.0), tuple(w * k for w in (4.6, 5.0, 6.6, 7.4)))
            low = tack.lay(s.path((513.2, 463), (512, 476), (509.5, 492), (507.5, None)), wide, rows=8, floor=((0, 0.10, 0.3), (0.0062, 0.0060, 0.0058)), lift=0.0058)
            tack.ribbon(low, 0.0052, "leather", "girth", slope=0.004, ends=(True, False), weights=skin)
            p = s.path((512.6, 469), (512.6, 470))[0]
            q, n = self.coat.near(p)
            tack.ring(q + n * 0.0105, n, 7.0 * k, (1.5 * k, 1.0 * k), self.coat.weights(q), look="bit")

        self.pair(make)

    def billets(self):
        """The stud on the tip of the pommel."""
        s = self.saddle

        def make():
            q = s.px(504.3, 386.5)
            hit, n, *_ = s.whole.ray_cast(Vector((1.0, q[1], q[2])), Vector((-1.0, 0.0, 0.0)))
            self.stud(np.array(hit[:]), np.array(n[:]) * (1 if n[0] > 0 else -1), 1.9 * self.k, 0.004)

        self.pair(make)

    def breastplate(self):
        """Leather strap from below the flap to the breast, where the mane hides it, with the rings for the reins."""
        k, tack, coat = self.k, self.tack, self.coat
        band = self.even(self.track(self.style["breast"]))
        self.pair(lambda: self.strap(band, 4.4, "leather", "breast", 12, 0.0048, floor=((0.0, 0.043, 0.122, 0.191), (0.0140, 0.0160, 0.0150, 0.0040)), over=self.saddle.pads, ends=(True, False), box=False))
        q, n = coat.near(self.spot("flank", 465.5, 434.5))
        self.pair(lambda: tack.ring(q + n * 0.0115, n, 7.4 * k, (1.7 * k, 1.1 * k), {"Spine_05": 1.0}, count=10, look="bit"))  # like the socket of the rein
        self.bit = q + n * 0.0125 + np.array([0.0, -5.0 * k, 5.0 * k])


# --------------------------------------------------------------------------------------------------
# Painting
# --------------------------------------------------------------------------------------------------

GOLD, INK = "metal", gp.INK
PIPING = 0.0165  # width of the gold piping in metres


def piping(f, d, wide=PIPING):
    """Gold cord along an edge; `d` is the distance from it."""
    w = f.cover(wide - d) * f.cover(d + 0.002)
    f.dye(w, GOLD)
    f.tone = f.tone * (1.0 - w) + w * (0.80 + 0.20 * gp.bump(d / wide - 0.42, 0.30))
    f.stroke(d - wide - 0.0012, 0.0012, INK, 0.0030)


def thread(f, line, half, dye="#f0c79c", tone=0.96, ink=0.72):
    """A line of thread of half width `half`; only the texels around it are looked at."""
    line = np.asarray(line, float)
    pad = half * 2 + 0.006
    x = np.flatnonzero((f.a[0] > line[:, 0].min() - pad) & (f.a[0] < line[:, 0].max() + pad))
    y = np.flatnonzero((f.b[:, 0] > line[:, 1].min() - pad) & (f.b[:, 0] < line[:, 1].max() + pad))
    if len(x) == 0 or len(y) == 0:
        return
    box = np.s_[y[0]:y[-1] + 1, x[0]:x[-1] + 1]
    gap = gp.Field.to(gp._Px(f, f.a[box], f.b[box]), line)[0] - half
    f.tone[box] *= 1.0 - (1.0 - ink) * gp.bump(np.maximum(gap, 0.0), 0.0016)
    w = np.clip(-gap / f.texel + 0.5, 0.0, 1.0)
    f.own[box] = f.own[box] * (1.0 - w[..., None]) + gp.colour(dye) * w[..., None]
    f.kind[box] = f.kind[box] * (1.0 - w[..., None])
    f.tone[box] = f.tone[box] * (1.0 - w) + w * tone


def embroidery(f, line, inside, first, last, size=0.036):
    """Small tendrils of gold thread that follow `line`, one behind the other, curling to both sides in turn."""
    run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    spots = np.arange(first * run[-1], last * run[-1], size * 0.86)
    for i, s in enumerate(spots):
        p, q = (np.array([np.interp(x, run, line[:, c]) for c in (0, 1)]) for x in (s, s + 0.004))
        d = (q - p) / max(1e-9, float(np.linalg.norm(q - p)))
        n = np.array([-d[1], d[0]])
        n = n if n @ (inside - p) > 0 else -n
        way = math.degrees(math.atan2(d[1], d[0]))
        hand = 1.0 if float(np.cross([*d, 0.0], [*n, 0.0])[2]) > 0 else -1.0
        turn = hand if i % 2 == 0 else -hand
        at = p + n * (0.0025 if i % 2 == 0 else 0.0095)
        thread(f, gp.curl(at, way, size * 1.9, turn * 8.0, turn * 0.95, 26)[0], 0.00115)


def flaps(f, style):
    lines = f.cell["lines"]
    skirt = np.maximum(-f.depth(lines["skirt"], gp.over_spine(lines["skirt"])), 0.0)
    flap = f.depth(lines["flap"], round_=0.010)
    high = lines["flap"][:, 1].max()
    f.tone = 0.80 + 0.12 * gp.bump(np.hypot((f.a - f.a.mean()) / 0.10, (high - f.b - 0.10) / 0.09), 1.0) - 0.05 * gp.smooth(0.05, 0.0, flap - PIPING)
    middle = np.array([lines["flap"][:, 0].mean(), high - 0.14])
    way = middle - lines["flap"]
    inner = lines["flap"] + way / np.linalg.norm(way, axis=1, keepdims=True) * (PIPING + 0.0075)
    for first, last in ((0.12, 0.42), (0.60, 0.88)):
        embroidery(f, inner, middle, first, last)
    piping(f, flap)
    low = f.to(lines["cushion"])[0]
    cushion = f.within(gp.over_spine(lines["cushion"])) & ~f.within(lines["flap"])
    share = low / np.maximum(low + skirt, 1e-6)
    tone = 0.74 + 0.24 * gp.bump(share - 0.20, 0.13) + 0.20 * gp.bump(share - 0.62, 0.13)
    for at in (0.38, 0.84):
        tone *= 1.0 - 0.45 * f.cover(0.0011 - np.abs(share - at) * (low + skirt))
    f.tone = np.where(cushion, tone, f.tone)
    f.dye(cushion * 1.0, GOLD)
    f.shade(1.0 - 0.30 * gp.bump(skirt, 0.010))


LEAF = ((500.6, 359.0), (503.4, 368.0), (504.2, 377.0), (504.2, 385.0))  # middle of the leaf on its side
POMMEL = ((503.4, 352.0), (504.0, 356.0), (507.2, 359.2), (510.2, 364.5), (511.2, 372.0), (510.2, 380.5), (508.0, 387.5), (504.6, 392.0))  # its rear edge, from the horn down to the tip
FRONT = ((499.0, 352.0), (496.2, 360.0), (496.4, 370.0), (498.0, 380.0), (501.0, 388.0), (504.6, 392.0))  # where it turns forward
CANTLE = ((574.6, 353.0), (574.6, 358.5), (572.4, 366.0), (567.0, 374.0), (560.0, 380.8), (552.0, 387.2), (544.0, 392.2), (536.0, 398.0))  # inner line of the gold rim around the cantle


def seat(f, style):
    """Skirt and seat of red leather, the golden pommel and the golden rim and back of the cantle."""
    rings = f.cell["rings"]
    edge, seam, roll, top, middle = (r[0] for r in rings)
    share = np.clip(f.b[:, 0] / f.cell["b"][1], 0.0, 1.0)
    drawn = [np.stack([np.interp(share, s, q[:, c]) for c in (0, 1, 2)], 1) for _, s, q in rings]
    at = np.interp(f.a[0], [r[0] for r in rings], np.arange(len(rings)))
    i = np.minimum(at.astype(int), len(rings) - 2)
    px = np.stack([drawn[j] + (drawn[j + 1] - drawn[j]) * (x - j) for j, x in zip(i, at)], 1)
    a, sx, sy, k = f.a, px[..., 0], px[..., 1], style["px"]
    skirt = a < seam
    f.tone = np.where(skirt, 0.86 - 0.10 * gp.smooth(0.3 * seam, seam, a), 0.80)
    f.light(np.where(skirt, 0.0, 0.55) * gp.bump((a - roll) / (top - roll) - 0.15, 0.40))
    f.shade(np.where(skirt, 1.0, 1.0 - 0.14 * gp.smooth(top, middle, a) * gp.bump(sx - 536.0, 16.0)))
    f.stroke(np.where(skirt, seam - a, a - seam), 0.0019, INK, 0.0030)
    piping(f, a)
    view = gp._Px(f, sx, sy)
    to = lambda line: gp.Field.to(view, np.asarray(line, float))[0] * k
    # cantle: everything outside of the inner line of its rim is gold, the back of it in the shade
    line = np.asarray(CANTLE)
    rim = to(line)
    out = (sx > np.interp(sy, line[:, 1], line[:, 0])) & (sx > 536.0)
    back = gp.smooth(576.0, 580.0, sx) * out
    w = np.where(out, f.cover(rim), 0.0)
    f.dye(w, GOLD)
    f.tone = f.tone * (1.0 - w) + w * (0.84 + 0.16 * gp.bump(rim / (4.6 * k) - 0.45, 0.35)) * (1.0 - 0.22 * back)
    f.light(back * 0.9 * gp.bump(a - top, 0.006))
    f.stroke(np.where((sx > 538.0) & (a > PIPING), rim, 9.0), 0.0013, INK, 0.0025)
    # pommel
    line, front = np.asarray(POMMEL), np.asarray(FRONT)
    d, e = to(line), to(front)
    before = (sx < np.interp(sy, line[:, 1], line[:, 0])) & (sy < 392.0)
    ahead = (sx < np.interp(sy, front[:, 1], front[:, 0])) & (sy < 392.0)
    w = np.where(before, f.cover(d), 0.0)
    f.dye(w, GOLD)
    gold = np.where(ahead, 0.74, 0.80 + 0.20 * gp.bump(to(LEAF) / (3.4 * k), 1.0))
    f.tone = f.tone * (1.0 - w) + w * gold
    f.stroke(np.where(sy < 392.5, d, 9.0), 0.0017, INK, 0.0030)
    f.stroke(np.where(ahead | before, e, 9.0), 0.0009, 0.52)
    f.shade(np.where(before, 1.0, 1.0 - 0.18 * gp.bump(d, 0.012)))


def quilt(f, style):
    """The cloth of the pad with gold thread in its lower rear corner."""
    lines = f.cell["lines"]
    edge = f.depth(lines["band"], gp.over_spine(lines["band"]))
    f.tone = 0.86 + 0.09 * gp.smooth(0.0, 0.07, edge)
    gp.scroll(f, gp.SCROLL, "#f0c79c", 0.80, 0.72)
    for name in ("flap", "cushion"):
        f.shade(1.0 - 0.24 * gp.bump(f.to(lines[name])[0], 0.012))
    f.stroke(edge, 0.0020, INK)


gp.STYLES["mount_lion"] = dict(
    looks={"flaps": flaps, "seat": seat, "quilt": quilt, "breast": lambda f, s: gp.strap(f, s, line=0.0045, shadow=0.012, keepers=((0.152, 0.008), (0.187, 0.008)))},
    dyes={"horn": GOLD, "cushion wall": GOLD}, tones={"horn": 0.95, **{n: 0.86 for n in ("girth top", "girth", "chest", "breast", "leathers")}})


def build(t, shape, mount_id="mount_lion"):
    """All tack of the lion. Returns the parts and the places of its sockets, like `ground_tack.build`."""
    coat = gk.Coat(shape)
    tack = gk.Tack(coat, t.k)
    saddle = LionSaddle(t, coat, tack, STYLE)
    parts, tread = LionHarness(t, coat, tack, saddle, STYLE), None
    for tack.now in ("girth", "stirrups", "billets", "breastplate"):
        made = getattr(parts, tack.now)()
        tread = made if tread is None else tread
    places = {"Stirrup": tread, "ReinBit": parts.bit}
    return tack, {f"{name}_{s}": q * (x, 1, 1) for name, q in places.items() for s, x in (("R", 1), ("L", -1))}
