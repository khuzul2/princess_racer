"""Paints saddle, straps and metal of one mount into the fields that `ground_tack.Paper` reserved for them.

Two textures come out. In `<mount>_tack_mask.png` red places take the leather colour of the stable, green ones the cloth and
blue ones the metal. Black places are plain leather, which the game tints to go with the metal, or, by a quarter of alpha,
keep a colour of their own. `<mount>_tack_detail.png` is multiplied with these colours, and is the colour itself in the last
case: ink lines, seams, quilting, worked metal and soft shade.

Everything is drawn from distances in metres, so that a line has the same width in every part. Tones are painted like on a
layer that multiplies in a paint program: 1 leaves the colour as it is.
"""
import math
import os
import struct
import zlib

import numpy as np

SIZE = 2048
SLOT = {"leather": 0, "cloth": 1, "metal": 2, "plain": 3}
INK, LINE, SEAM = 0.30, 0.44, 0.60  # tones of outlines, of drawn lines and of seams


def smooth(lo, hi, x):
    s = np.clip((np.asarray(x, float) - lo) / (hi - lo), 0.0, 1.0)
    return s * s * (3.0 - 2.0 * s)


def bump(x, width):
    """1 at 0, fading to both sides."""
    return np.exp(-np.square(np.asarray(x, float) / width))


def colour(code):
    return np.array([int(code[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])


def blur(z, radius):
    """Three box filters, close to a Gaussian; the border goes on outside."""
    r = max(1, int(round(radius)))
    for _ in range(3):
        for axis in (0, 1):
            pad = [(r + 1, r) if i == axis else (0, 0) for i in (0, 1)]
            c = np.cumsum(np.pad(z, pad, mode="edge"), axis=axis)
            hi, lo = (np.take(c, range(s, s + z.shape[axis]), axis=axis) for s in (2 * r + 1, 0))
            z = (hi - lo) / (2 * r + 1)
    return z


class Field:
    """One field while it is being painted: places of its texels in metres, tone, material shares and own colours."""

    def __init__(self, cell, margin=4):
        self.cell, per = cell, cell["scale"] * SIZE
        (a0, a1), (b0, b1) = cell["a"], cell["b"]
        self.x = math.floor(cell["u"] * SIZE) - margin
        self.y = math.floor(cell["v"] * SIZE) - margin
        wide, tall = math.ceil((a1 - a0) * per) + 2 * margin + 1, math.ceil((b1 - b0) * per) + 2 * margin + 1
        a = a0 + (self.x + np.arange(wide) + 0.5 - cell["u"] * SIZE) / per
        b = b0 + (self.y + np.arange(tall) + 0.5 - cell["v"] * SIZE) / per
        self.a, self.b = np.meshgrid(a, b)
        self.texel = 1.0 / per
        self.tone = np.full(self.a.shape, 0.90)
        self.kind = np.zeros(self.a.shape + (len(SLOT),))
        self.own = np.zeros(self.a.shape + (3,))
        self.dye(1.0, cell["band"])

    # ---- brushes -------------------------------------------------------------------------------------

    def cover(self, d):
        """Share of a texel that lies on the side where `d` is positive."""
        return np.clip(np.asarray(d) / self.texel + 0.5, 0.0, 1.0)

    def dye(self, share, material):
        """Give places a material of the palette, or a colour of their own such as "#8a6c50"."""
        w = np.broadcast_to(np.asarray(share, float), self.a.shape)[..., None]
        kind, own = np.zeros(len(SLOT)), np.zeros(3)
        if material in SLOT:
            kind[SLOT[material]] = 1.0
        else:
            own = colour(material)
        self.own = self.own * (1.0 - w) + own * w
        self.kind = self.kind * (1.0 - w) + kind * w

    def shade(self, tone):
        self.tone = self.tone * tone

    def light(self, share, tone=1.0):
        """Lift the tone towards a bright one."""
        self.tone += (np.maximum(tone, self.tone) - self.tone) * np.clip(share, 0.0, 1.0)

    def stroke(self, d, half, tone, soft=0.0):
        """A line where the distance `d` to its middle stays below `half`, with an optional soft fall-off."""
        d = np.abs(d)
        w = self.cover(half - d)
        if soft:
            w = np.maximum(w, bump(np.maximum(d - half, 0.0), soft) * 0.45)
        self.tone *= 1.0 - w * (1.0 - tone)

    def groove(self, d, half=0.0009, tone=SEAM):
        """A pressed seam: a dark line whose lower edge catches the light. `d` grows towards the lit side."""
        self.light(0.55 * self.cover(half * 1.5 - np.abs(d - 2.4 * half)))
        self.stroke(d, half, tone)

    # ---- distances -----------------------------------------------------------------------------------

    def to(self, line, width=None):
        """Distance to an open line and the length along it, or the distance to a line of the given half widths."""
        line = np.asarray(line, float)
        best, run, at = np.full(self.a.shape, 9.0), np.zeros(self.a.shape), 0.0
        for i, (p, q) in enumerate(zip(line[:-1], line[1:])):
            d = q - p
            ln = float(math.hypot(*d))
            f = np.clip(((self.a - p[0]) * d[0] + (self.b - p[1]) * d[1]) / max(1e-18, ln * ln), 0.0, 1.0)
            e = np.hypot(self.a - p[0] - d[0] * f, self.b - p[1] - d[1] * f)
            if width is not None:
                e = e - (width[i] + (width[i + 1] - width[i]) * f)
            near = e < best
            best, run = np.where(near, e, best), np.where(near, at + f * ln, run)
            at += ln
        return best, run

    def within(self, poly):
        """Whether the texels lie inside a closed polygon."""
        poly = np.asarray(poly, float)
        hit = np.zeros(self.a.shape, bool)
        for (x0, y0), (x1, y1) in zip(poly, np.roll(poly, -1, axis=0)):
            if y0 != y1:
                hit ^= ((y0 > self.b) != (y1 > self.b)) & (self.a < (x1 - x0) * (self.b - y0) / (y1 - y0) + x0)
        return hit

    def depth(self, line, poly=None, round_=0.0):
        """Distance to a line, positive inside of `poly`; `round_` softens the corners of lines drawn at a distance."""
        d = np.where(self.within(line if poly is None else poly), 1.0, -1.0) * self.to(line)[0]
        return blur(d, round_ / self.texel / 1.7) if round_ else d


# --------------------------------------------------------------------------------------------------
# Saddle and pad
# --------------------------------------------------------------------------------------------------

def over_spine(line):
    """A line that starts and ends on the spine, closed beyond it."""
    return np.vstack([line, [(line[-1][0], -1.0), (line[0][0], -1.0)]])


def quilt(f, style):
    """The cloth of the pad: stitched diamonds or plain, in the shade of the flap and with a line along its trim."""
    lines = f.cell["lines"]
    edge = f.depth(lines["band"], over_spine(lines["band"]))
    if "diamond" in style:
        d = style["diamond"]
        a, b = (f.a - np.mean(lines["band"][:, 0])) / d, (f.b - lines["band"][:, 1].max()) / d
        p, q = a + b, a - b
        p, q = p - np.floor(p) - 0.5, q - np.floor(q) - 0.5
        puff = np.cos(math.pi * p) * np.cos(math.pi * q)
        f.tone = 0.86 + 0.10 * np.sqrt(np.clip(puff, 0.0, 1.0)) + 0.045 * (-(p - q) * 0.9 - (p + q) * 0.35) * smooth(0.0, 0.5, puff)
        f.stroke((0.5 - np.maximum(np.abs(p), np.abs(q))) * d / math.sqrt(2.0), 0.0012, style.get("thread", 0.56), 0.0022)
    else:
        f.tone = 0.88 + 0.07 * smooth(0.0, 0.07, edge)
    if "scroll" in style:
        scroll(f, style["scroll"], *style.get("thread of scroll", ()))
    for name in ("flap", "cushion"):
        f.shade(1.0 - 0.20 * bump(f.to(lines[name])[0], 0.012))
    f.shade(1.0 - 0.10 * bump(edge, 0.008))
    f.stroke(edge, 0.0020, INK)


def curl(p, angle, length, bend, turns, count=60):
    """A stem that rolls up at its end: `bend` in radians per metre all along, then `turns` that gather towards the tip."""
    share = np.linspace(0.0, 1.0, count)
    turn = math.radians(angle) + bend * length * share + 2.0 * math.pi * turns * share ** 3
    mid = 0.5 * (turn[1:] + turn[:-1])
    line = np.vstack([p, np.asarray(p) + np.cumsum(np.stack([np.cos(mid), np.sin(mid)], 1) * (length / (count - 1)), axis=0)])
    return line, np.degrees(turn)


def scroll(f, spec, dye="metal", ink=0.50, size=1.0):
    """Gold thread in the lower rear corner of the pad. Every curl starts at the corner or grows out of an earlier one.
    `ink` is the tone of its outline."""
    band = np.asarray(f.cell["lines"]["band"])
    corner = band[np.argmax((band[:, 0] - band[:, 0].mean()) * 0.8 + band[:, 1])]
    gap, made = np.full(f.a.shape, 9.0), []
    for parent, at, angle, length, bend, turns, wide in spec:
        if parent is None:
            start = corner + np.asarray(at) * size
        else:
            line, turn = made[parent]
            i = int(round(at * (len(line) - 1)))
            start, angle = line[i], turn[i] + angle
        wide = wide * size
        made.append(curl(start, angle, length * size, bend, turns))
        line = made[-1][0]
        s = np.linspace(0.0, 1.0, len(line))
        half = wide * (0.40 + 0.60 * np.sin(math.pi * (0.15 + 0.80 * s)) ** 0.8)
        gap = np.minimum(gap, f.to(line, half)[0])
        if turns:
            gap = np.minimum(gap, np.hypot(f.a - line[-1][0], f.b - line[-1][1]) - wide * 1.2)
    f.stroke(np.maximum(gap, 0.0), 0.0010, ink, 0.0016)
    w = f.cover(-gap)
    f.dye(w, dye)
    f.tone = f.tone * (1.0 - w) + w * (0.86 + 0.14 * smooth(0.0, 0.0018, -gap))


def rim(f, style):
    """The trim of the pad: a rounded gold band between two lines, or one of the pad's own cloth. Its field runs along the edge."""
    wide = f.cell["wide"]
    f.dye(1.0, style.get("rim", "metal"))
    x = np.clip(f.a / wide, -1.0, 1.4)
    f.tone = 0.84 + 0.16 * bump(x - 0.36, 0.30) - 0.10 * smooth(0.62, 1.0, x)
    f.tone = np.where(f.a < 0.0, 0.62, f.tone)
    f.stroke(f.a, 0.0010, 0.62)
    f.stroke(f.a - wide, 0.0020, INK)
    f.dye(f.cover(0.0016 - np.abs(f.a - wide)), "#2a1a14")


def flaps(f, style):
    """Flap with its knee roll, and the cushion behind it."""
    lines = f.cell["lines"]
    skirt = f.depth(lines["skirt"], over_spine(lines["skirt"]))
    below = np.maximum(-skirt, 0.0)
    flap, line = f.depth(lines["flap"], round_=0.010), np.asarray(lines["roll"])
    end = int(np.argmin(np.linalg.norm(lines["flap"] - line[-1], axis=1)))
    ahead = f.within(np.vstack([lines["flap"][:end + 1], line[::-1]]))
    roll, along = f.to(line)
    high = lines["flap"][:, 1].max()
    f.tone = 0.78 + 0.05 * smooth(0.0, 0.30, high - f.b)
    f.light(ahead * bump(flap - 0.034, 0.018) * 0.55 * smooth(0.02, 0.14, high - f.b))
    f.light(0.9 * bump(flap - 0.0225, 0.0030) * smooth(0.0, 0.05, roll) * ahead * smooth(0.02, 0.10, high - f.b) * smooth(0.42, 0.30, high - f.b))
    f.light(0.40 * bump(flap - 0.0225, 0.0045) * ~ahead)
    f.shade(np.where(ahead, 1.0 - 0.08 * bump(roll, 0.018), 1.0 - 0.20 * bump(roll, 0.017)))
    f.stroke(roll, 0.0016 * smooth(-0.01, 0.10, along) + 0.0005, LINE)
    f.groove(0.0125 - flap)
    f.light(0.9 * f.cover(0.0034 - flap))
    # cushion: two rolls of leather with a line between them
    low = f.to(lines["cushion"])[0]
    cushion = f.within(over_spine(lines["cushion"])) & ~f.within(lines["flap"])
    share = low / np.maximum(low + below, 1e-6)
    tone = 0.70 + 0.28 * bump(share - 0.24, 0.14) + 0.18 * bump(share - 0.70, 0.11)
    tone *= 1.0 - (1.0 - LINE) * f.cover(0.0012 - np.abs(share - 0.50) * (low + below))
    f.tone = np.where(cushion, tone, f.tone)
    if "cushion" in style:
        f.dye(cushion * 1.0, style["cushion"])
    f.shade(1.0 - 0.24 * bump(below, 0.009))


def seat(f, style):
    """Skirt, seat and pommel. The field runs from the edge of the skirt to the middle of the seat."""
    rings = f.cell["rings"]
    edge, seam, roll, top, middle = (r[0] for r in rings)
    share = np.clip(f.b[:, 0] / f.cell["b"][1], 0.0, 1.0)
    drawn = [np.stack([np.interp(share, s, q[:, c]) for c in (0, 1, 2)], 1) for _, s, q in rings]
    at = np.interp(f.a[0], [r[0] for r in rings], np.arange(len(rings)))
    i = np.minimum(at.astype(int), len(rings) - 2)
    px = np.stack([drawn[j] + (drawn[j + 1] - drawn[j]) * (x - j) for j, x in zip(i, at)], 1)  # places on the drawing
    a, sx, sy = f.a, px[..., 0], px[..., 1]
    cantle, front = smooth(548.0, 580.0, sx), smooth(516.0, 503.0, sx)
    skirt = a < seam
    f.tone = np.where(skirt, 0.84 - 0.10 * smooth(0.0, seam, a), 0.78)
    f.light(0.55 * bump(a - 0.021, 0.0045) * skirt * smooth(500.0, 515.0, sx) * smooth(562.0, 540.0, sx))
    f.groove(0.0095 - a)
    f.light(0.95 * f.cover(0.0034 - a))
    side, up = np.where(skirt, 0.0, 1.0), (a - roll) / (top - roll)
    f.light(side * (0.35 + 0.55 * cantle) * (1.0 - 0.5 * front) * bump(up - 0.10, 0.45))
    f.light(side * 0.85 * (1.0 - 0.4 * front) * bump(up - 0.02, 0.10))
    f.shade(1.0 - side * 0.12 * bump((a - seam) / (roll - seam), 0.60))
    rise = sx - 567.0 + 14.0 * (px[..., 2] / 20.0) ** 2  # pixels behind the bend where the seat turns up into the cantle
    dish = side * smooth(roll, top, a)
    f.shade(1.0 - 0.10 * dish * np.where(rise < 0.0, bump(rise, 11.0), bump(rise, 3.5)))
    f.light(0.40 * dish * bump(rise - 9.0, 6.0))
    f.groove(roll - 0.0060 - a, 0.0008, 0.62)
    f.stroke(np.where(a < seam, (seam - a) * 0.9, a - seam), 0.0019, INK, 0.0025)
    line = np.asarray(style["pommel"])
    d, _ = Field.to(_Px(f, sx, sy), line)
    d = d * style["px"]
    before = sx < np.interp(sy, line[:, 1], line[:, 0])
    if "pommel dye" in style:
        f.dye(np.where(before, f.cover(d), 0.0), style["pommel dye"])
    f.light(before * 0.6 * bump(d - 0.020, 0.010))
    f.shade(np.where(before, 1.0, 1.0 - 0.18 * bump(d, 0.012)))
    f.stroke(d, 0.0017, INK if "pommel dye" in style else LINE)


class _Px:
    """Texels at other places, to measure distances on the drawing."""

    def __init__(self, f, a, b):
        self.a, self.b, self.texel = a, b, f.texel


# --------------------------------------------------------------------------------------------------
# Straps
# --------------------------------------------------------------------------------------------------

def strap(f, style, *, line=0.0030, shadow=0.0, hem=False, keepers=(), holes=()):
    """Leather strap between two border lines; its sides are dark like an outline."""
    c = f.cell
    half = np.interp(f.b, c["run"], c["half"]) if "run" in c else np.full(f.a.shape, c["half"])
    inner, length = half - np.abs(f.a), c["b"][1]
    x = f.a / half
    f.tone = 0.86 + 0.08 * bump(x + 0.25, 0.45) - 0.05 * smooth(0.2, 1.0, x)
    if line:
        f.groove(inner - line, 0.0007, 0.62)
        f.light(0.6 * f.cover(line - 0.0012 - inner))
    for at in holes:
        r = np.hypot(f.a, f.b - at * length)
        f.light(0.7 * f.cover(0.0011 - np.abs(r - 0.0026)))
        f.tone = np.where(r < 0.0018, INK, f.tone)
    if hem:
        f.groove(f.b - 0.0075, 0.0008)
        f.light(0.7 * f.cover(0.0045 - f.b))
    if shadow:
        f.shade(1.0 - 0.45 * bump(np.maximum(f.b - shadow, 0.0), 0.016))
    for at, wide in keepers:
        d = np.abs(f.b - at * length) - 0.5 * wide
        w = f.cover(-d)
        f.stroke(np.maximum(d, 0.0), 0.0016, INK)
        f.dye(w, style.get("keeper", "metal"))
        f.tone = f.tone * (1.0 - w) + w * (0.80 + 0.20 * bump((f.b - at * length) / wide + 0.12, 0.30))
    f.tone = np.where(inner < 0.0, np.minimum(f.tone, 0.50), f.tone)


def band(f, style):
    """Gold band with a raised border on both sides and two reflections that cross it at a slant, as on polished metal."""
    c = f.cell
    half = np.interp(f.b, c["run"], c["half"]) if "run" in c else np.full(f.a.shape, c["half"])
    inner, x = half - np.abs(f.a), f.a / half
    share = f.b / c["b"][1] + 0.05 * x
    glint = np.maximum(bump(share - 0.50, 0.15), 0.60 * bump(share - 0.83, 0.05))
    f.tone = 0.66 + 0.09 * bump(x + 0.20, 0.55) + 0.25 * glint * (0.55 + 0.45 * bump(x + 0.10, 0.60)) - 0.06 * smooth(0.35, 1.0, x)
    border = np.minimum(0.0050, 0.24 * half)
    f.light(f.cover(border - inner), 0.90)
    f.stroke(inner - border, 0.0008, 0.55)
    f.dye(f.cover(0.0011 - np.abs(inner - border)), "#8a6234")
    f.tone = np.where(inner < 0.0, 0.40, f.tone)


# --------------------------------------------------------------------------------------------------
# Metal
# --------------------------------------------------------------------------------------------------

def reach(f, outline):
    """Share of the way from the middle to the outline, and the direction of the outline's nearest edge."""
    angle, r = np.arctan2(f.a, f.b), np.hypot(f.a, f.b)
    pts = np.asarray(outline, float)
    far, nx, ny = np.full(f.a.shape, 9.0), np.zeros(f.a.shape), np.zeros(f.a.shape)
    dx, dy = np.sin(angle), np.cos(angle)
    for p, q in zip(pts, np.roll(pts, -1, axis=0)):
        d = q - p
        n = np.array([d[1], -d[0]]) / math.hypot(*d)
        n = n if n @ p > 0 else -n
        speed = dx * n[0] + dy * n[1]
        t = np.where(speed > 1e-6, (n @ p) / np.maximum(speed, 1e-6), 9.0)
        near = t < far
        if len(pts) > 6 and _hollow(pts):  # a star is not convex: take the edge of its own sector only
            a0, a1 = math.atan2(*p), math.atan2(*q)
            turn = lambda v: (v - a0 + math.pi) % (2 * math.pi) - math.pi
            s = turn(a1)
            near = (turn(angle) * np.sign(s) >= -1e-9) & (turn(angle) * np.sign(s) <= abs(s) + 1e-9)
        far, nx, ny = np.where(near, t, far), np.where(near, n[0], nx), np.where(near, n[1], ny)
    return r / far, nx, ny, far


def _hollow(pts):
    a, b = np.roll(pts, 1, axis=0), np.roll(pts, -1, axis=0)
    turn = (pts - a)[:, 0] * (b - pts)[:, 1] - (pts - a)[:, 1] * (b - pts)[:, 0]
    return turn.min() * turn.max() < 0.0


def rounded(points, sharp, count=10):
    """Smooth closed curve through the points; those with an index in `sharp` stay corners."""
    p = np.asarray(points, float)
    n, out = len(p), []
    way = 0.5 * (np.roll(p, -1, axis=0) - np.roll(p, 1, axis=0))
    s = np.linspace(0.0, 1.0, count, endpoint=False)[:, None]
    for i in range(n):
        j = (i + 1) % n
        t0, t1 = (0.6 * (p[j] - p[i]) if k in sharp else way[k] for k in (i, j))
        out.append((2 * s**3 - 3 * s**2 + 1) * p[i] + (s**3 - 2 * s**2 + s) * t0 + (3 * s**2 - 2 * s**3) * p[j] + (s**3 - s**2) * t1)
    return np.vstack(out)


def plate(f, style, *, border=0.74, core=None, sharp=None):
    """Worked plate: a bevelled border that is lit from above, and a field inside a line. With `sharp` the drawing is rounded."""
    outline = np.asarray(f.cell["outline"], float)
    share, nx, ny, far = reach(f, outline)
    line = rounded(outline, sharp) if sharp is not None else outline
    inner = f.depth(line * border, np.vstack([line * border, line[:1] * border]))
    if sharp is not None:
        ny, nx = (-g for g in np.gradient(blur(inner, 4.0), f.texel))
        nx, ny = nx / np.maximum(np.hypot(nx, ny), 0.3), ny / np.maximum(np.hypot(nx, ny), 0.3)
    f.tone = np.where(inner < 0.0, 0.85 + 0.15 * (nx * -0.45 + ny * 0.85), 0.88 + 0.12 * bump(np.hypot(f.a / 0.030 + 0.35, f.b / 0.034 - 0.35), 0.8))
    if core:
        core(f, inner)
    f.stroke(inner, 0.0011, 0.42)
    f.dye(f.cover(0.0015 - np.abs(inner)), "#5a3a20")
    f.tone = np.where(share > 1.0, 0.45, f.tone)


def crystal(f, inner):
    """Cut stone: two faces on every arm, light from the upper left, and a bright table in the middle."""
    inside = f.cover(inner)
    angle, r = np.degrees(np.arctan2(f.a, f.b)) % 360.0, np.hypot(f.a, f.b)
    light = np.array([0.55, 0.78, 0.34, 0.40, 0.84, 0.62, 0.95, 1.00])[(angle // 45.0).astype(int)]
    pale, deep = colour("#ffffff"), colour("#7f88ba")
    stone = deep + (pale - deep) * light[..., None]
    table = f.cover(0.0125 - np.abs(f.a) - np.abs(f.b) * 0.62)[..., None]
    stone = stone * (1.0 - table) + table * (deep + (pale - deep) * np.clip(0.90 + 16.0 * (f.b - f.a), 0.62, 1.0)[..., None])
    gap = np.minimum(angle % 45.0, 45.0 - angle % 45.0)
    line = np.maximum(f.cover(0.0004 - r * np.sin(np.radians(gap))) * (1.0 - table[..., 0]), f.cover(0.0004 - np.abs(0.0125 - np.abs(f.a) - np.abs(f.b) * 0.62)))
    stone = stone * (1.0 - 0.30 * line[..., None])
    f.own = f.own * (1.0 - inside[..., None]) + stone * inside[..., None]
    f.kind = f.kind * (1.0 - inside[..., None])
    f.tone = f.tone * (1.0 - inside) + inside


def hammered(f, inner):
    """Hammer marks: shallow round dents that catch the light on their lower side."""
    rng, dents = np.random.default_rng(5), []
    while len(dents) < 46:  # evenly spread
        q = rng.uniform(-0.062, 0.062, 2)
        if all(math.hypot(*(q - p)) > 0.0125 for p in dents[-200:]) or rng.random() < 0.02:
            dents.append(q)
    inside, relief = f.cover(inner), np.zeros(f.a.shape)
    for x, y in dents:
        a, b = (f.a - x) / 0.0085, (f.b - y) / 0.0075
        relief += (0.35 * a - 0.95 * b) * np.exp(-(a * a + b * b))
    f.tone = f.tone * (1.0 - inside) + inside * np.clip(0.86 + 0.26 * relief, 0.62, 1.0) * (1.0 - 0.16 * bump(inner, 0.004))


def facets(f, inner):
    """A cut diamond of gold: four faces that meet in a cross."""
    inside = f.cover(inner)
    face = np.where(f.b > 0.0, np.where(f.a < 0.0, 1.0, 0.90), np.where(f.a < 0.0, 0.84, 0.74))
    f.tone = f.tone * (1.0 - inside) + inside * face
    f.stroke(np.where(inner > 0.0, np.minimum(np.abs(f.a), np.abs(f.b)), 9.0), 0.0006, 0.66)


def gloss(f, inner):
    """Smooth enamel in the colour of the pad."""
    inside = f.cover(inner)
    f.dye(inside, "cloth")
    f.tone = f.tone * (1.0 - inside) + inside * (0.86 + 0.14 * bump(np.hypot(f.a / 0.020 + 0.45, f.b / 0.020 - 0.45), 0.7) - 0.10 * bump(inner, 0.003))


def button(f, inner):
    """A round button in the middle of a plate."""
    r = np.hypot(f.a, f.b - 0.006)
    f.stroke(r - 0.0085, 0.0009, 0.45)
    f.light(f.cover(0.0040 - np.hypot(f.a + 0.0022, f.b - 0.0085)))


def rosette(f, style):
    """Round button: a ring, a groove and a dome with a small dot; or of leather, the big one pressed with a spiral."""
    r = np.hypot(f.a, f.b)
    full = max(q[1] for q in f.cell["outline"])
    x = r / full
    lit = (-0.45 * f.a + 0.85 * f.b) / np.maximum(r, 1e-6)
    if "rosette" in style:
        f.dye(1.0, style["rosette"])
        f.tone = 0.90 + 0.10 * bump(np.hypot(f.a / full + 0.28, f.b / full - 0.30), 0.40) + 0.10 * lit * smooth(0.5, 1.0, x)
        if full > 0.024:
            line = curl((0.0, -0.66 * full), 0.0, 5.2 * full, 1.35 / full, 0.55, 90)[0]
            f.stroke(f.to(line)[0], 0.0010, 0.52, 0.0016)
        f.stroke(r - 0.84 * full, 0.0009, 0.55)
        f.tone = np.where(x > 1.02, 0.45, f.tone)
        return
    f.tone = np.where(x > 0.70, 0.86 + 0.14 * lit, 0.89 + 0.11 * bump(np.hypot(f.a / full + 0.25, f.b / full - 0.28), 0.42) - 0.05 * lit * x)
    for at, tone in ((0.70, 0.46), (0.24, 0.60)):
        f.stroke(r - at * full, 0.0010, tone)
        f.dye(f.cover(0.0012 - np.abs(r - at * full)), "#5a3a20")
    f.tone = np.where(x > 1.02, 0.45, f.tone)


def bar(f, style):
    """Small buckle plate that a strap is drawn through."""
    a, b = (max(q[i] for q in f.cell["outline"]) for i in (0, 1))
    d = np.minimum(a - np.abs(f.a), b - np.abs(f.b))
    f.tone = 0.86 + 0.14 * bump(f.b / b - 0.35, 0.5)
    f.stroke(d - 0.0036, 0.0008, 0.50)
    f.tone = np.where(d < 0.0, 0.48, f.tone)


def wall(f, style):
    """The step at the edge of a layer: its lower part reads as the ink line around the layer, the upper part as its cut edge."""
    f.tone = INK + 0.04 + 0.34 * smooth(0.52, 0.60, f.a / 0.05) + 0.10 * smooth(0.60, 1.0, f.a / 0.05)


def wire(f, style):
    f.tone = 0.86 + 0.14 * bump(f.a - 0.018, 0.010)


# --------------------------------------------------------------------------------------------------
# The mounts
# --------------------------------------------------------------------------------------------------

LOOKS = {
    "quilt": quilt, "rim": rim, "flaps": flaps, "seat": seat, "buckle": bar, "rosette": rosette,
    "flap wall": wall, "skirt wall": wall, "cushion wall": wall, "horn": lambda f, s: setattr(f, "tone", 0.78 + 0.22 * smooth(0.02, 0.060, f.b)),
    "girth top": lambda f, s: strap(f, s, line=0.0085, shadow=0.012), "girth": lambda f, s: strap(f, s, line=0.0060, hem=True),
    "leathers": lambda f, s: strap(f, s, line=0.0042, shadow=0.018), "billet": lambda f, s: strap(f, s, line=0.0032, shadow=0.012),
    "strap": strap, "crown": strap, "throat": lambda f, s: strap(f, s, line=0.0024, keepers=((0.20, 0.010), (0.42, 0.007))),
    "cheek": lambda f, s: strap(f, s, line=0.0028, keepers=((0.16, 0.011), (0.80, 0.007)), holes=(0.26, 0.33, 0.40, 0.47)),
    "band": lambda f, s: band(f, s) if f.cell["band"] == "metal" else strap(f, s, line=0.0042), "brow": lambda f, s: (band if f.cell["band"] == "metal" else strap)(f, s),
    "chest": lambda f, s: (band if f.cell["band"] == "metal" else strap)(f, s), "nose": lambda f, s: (band if f.cell["band"] == "metal" else strap)(f, s),
    "shield": lambda f, s: plate(f, s, sharp=(5,)), "star": lambda f, s: plate(f, s, border=0.72, core=crystal), "heart": lambda f, s: plate(f, s, border=0.75, core=gloss if s.get("rim") == "cloth" else hammered, sharp=(0, 5)),
    "diadem": lambda f, s: plate(f, s, border=0.72, core=facets), "drop": lambda f, s: plate(f, s, border=0.80, core=button),
    "stirrup": wire, "iron": wire, "bit": wire, "stud": wire,
}

HORNED_POMMEL = ((520.0, 343.0), (515.6, 348.6), (510.8, 356.4), (506.1, 363.4), (499.9, 369.7), (494.0, 374.0))
SILVER = "#c0c3ce"
GILT = {n: 0.92 for n in ("shield", "star", "heart", "diadem", "drop", "buckle")} | {"rosette": 0.80}  # beside the bands with their reflections
SCROLL = (  # stem before (or none), its share or the place beside the corner, angle, length, bend, turns, half width
    (None, (-0.008, -0.044), 90.0, 0.047, 34.0, 0.0, 0.0025),
    (None, (-0.008, -0.044), -92.0, 0.250, -1.0, -1.30, 0.0029), (None, (-0.038, -0.009), 176.5, 0.235, 0.8, 1.30, 0.0029),
    (1, 0.15, -38.0, 0.105, 1.0, -1.30, 0.0023), (2, 0.15, 38.0, 0.105, -1.0, 1.30, 0.0023),
    (1, 0.38, 26.0, 0.070, 0.0, 0.95, 0.0020), (2, 0.38, -26.0, 0.070, 0.0, -0.95, 0.0020),
    (None, (-0.034, -0.034), 225.0, 0.012, 0.0, 0.0, 0.0042), (None, (-0.056, -0.056), 0.0, 0.0002, 0.0, 0.0, 0.0044),
)

STYLES = {
    "mount_pony": dict(
        scroll=SCROLL, pommel=HORNED_POMMEL, rim="cloth", **{"thread of scroll": ("#f7e0d2", 0.84, 0.62)},
        dyes={"stirrup": SILVER, "bit": SILVER, "stud": SILVER}, tones={"rim": 0.92}, rosette="leather", keeper="leather"),
    "mount_horse": dict(
        diamond=0.064, pommel=((509.0, 343.0), (512.0, 349.0), (507.8, 354.5), (503.6, 359.0), (501.3, 364.0), (500.6, 372.0)),
        dyes={"bit": "#bfb7b3", "stud": SILVER, "stirrup": "#c0a57c"}, tones={**{n: 0.80 for n in ("girth top", "girth", "strap", "chest", "crown", "throat", "cheek", "nose")}, **GILT}),
    "mount_unicorn": dict(
        diamond=0.074, thread=0.56, pommel=HORNED_POMMEL,
        dyes={"stirrup": SILVER, "bit": "#aba3b0", "stud": SILVER, "crown": "plain", "throat": "plain", "cheek": "plain"}, tones=GILT),
    "mount_kirin": dict(
        scroll=SCROLL, pommel=HORNED_POMMEL, cushion="plain", **{"pommel dye": "plain"},
        dyes={"stirrup": SILVER, "bit": "#c6cabf", **{n: "plain" for n in ("horn", "cushion wall", "girth top", "girth", "leathers", "chest", "throat", "cheek")}},
        tones=GILT),
}


def write_png(path, pixels):
    """PNG without colour management: `pixels` holds 8-bit rows of 3 or 4 channels."""
    h, w, n = pixels.shape
    rows = np.zeros((h, w * n + 1), np.uint8)
    flat = pixels.reshape(h, w * n)
    rows[0, 0], rows[0, 1:] = 0, flat[0]
    rows[1:, 0], rows[1:, 1:] = 2, flat[1:] - flat[:-1]  # every row as the difference to the one above
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {3: 2, 4: 6}[n], 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows.tobytes(), 7)) + chunk(b"IEND", b""))


def paint(cells, mount_id, k):
    """Both textures as arrays from 0 to 1."""
    style = dict(STYLES[mount_id], px=k)
    detail, mask = np.full((SIZE, SIZE, 3), 0.55), np.zeros((SIZE, SIZE, 4))
    for band_, (lo, hi) in {"leather": (0.0, 0.335), "cloth": (0.335, 0.685), "metal": (0.685, 1.0)}.items():
        mask[:, int(lo * SIZE):int(hi * SIZE), SLOT[band_]] = 1.0
    for cell in cells.values():
        f = Field(cell)
        (style.get("looks", {}).get(cell["look"]) or LOOKS[cell["look"]])(f, style)
        f.shade(style["tones"].get(cell["look"], 1.0))
        dye = style["dyes"].get(cell["look"])
        if dye:
            slot = SLOT["leather" if cell["band"] == "leather" else "metal"]
            w = f.kind[..., slot].copy()
            f.kind[..., slot] = 0.0
            if dye in SLOT:
                f.kind[..., SLOT[dye]] += w
            else:
                f.own += colour(dye) * w[..., None]
        own = 1.0 - f.kind.sum(-1, keepdims=True)
        out = np.clip(f.tone, 0.0, 1.0)[..., None] * (f.own + (1.0 - own))
        y, x = slice(max(0, f.y), min(SIZE, f.y + f.a.shape[0])), slice(max(0, f.x), min(SIZE, f.x + f.a.shape[1]))
        part = np.s_[y.start - f.y:y.stop - f.y, x.start - f.x:x.stop - f.x]
        detail[y, x], mask[y, x, :3], mask[y, x, 3] = out[part], f.kind[part][..., :3], 0.25 * own[part][..., 0]
    return detail, mask


def save(cells, mount_id, k, folder):
    detail, mask = paint(cells, mount_id, k)
    for name, z in (("detail", detail), ("mask", mask)):
        write_png(os.path.join(folder, f"{mount_id}_tack_{name}.png"), np.round(np.clip(z, 0.0, 1.0) * 255.0).astype(np.uint8))
