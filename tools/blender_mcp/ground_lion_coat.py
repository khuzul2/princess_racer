"""Coat of the lion: texture layout, colour zones and drawing, traced from the approved Gate A sheet 3 in its pixels.

Every texel knows its place on the sheet. The side view is painted onto everything that faces the side, the front and back
views onto what faces forward and backward: `ground_lion_drawn.py` reads them from the drawing itself. What has to sit on the
model's own edges is drawn here: lids, lips, nostrils, whisker dots, toes and pads. The right half fills u 0-0.5, the left half is its mirror image. Brushes,
layout and pictures work as in `ground_coat.py`.

Writes `mount_lion_body_mask.png` (R cream, G muzzle, B toes, A dark brown), `mount_lion_ilm_rgba.png` (R painted shade,
G light, B material class, A ink), and `mount_lion_accent_detail.png` with `mount_lion_accent_mask.png` for the nose, the
inside of the mouth and the teeth, which are painted in their own colours.
"""
import math
from types import SimpleNamespace

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import ground_coat as gc
import ground_lion as gl
import ground_lion_drawn as drawn
from ground_coat import Canvas, smooth
from ground_hair import curve
from ground_lion_hair import HOOD, ear_frame
from ground_tack_paint import write_png

gc.DENSITY.update(haunch=1.0, tail=1.0, nose=1.0, teeth=1.0)
OWN = ("nose", "mouth", "teeth")  # regions of the accents, with colours of their own
SIDE, FRONT = (296, 285, 720, 630), (-4, 285, 82, 630)

MUZZLE = {
    "side": ((312, 376), (322, 371.6), (329, 368.4), (337, 369.6), (345, 372.6), (350, 378), (352.4, 385), (350, 391), (348.6, 397), (346, 402), (338, 412), (318, 412), (310, 390)),
    "front": ((-3, 378.4), (3, 377), (8, 373.4), (12.6, 370.6), (18, 371.4), (24, 375.6), (28, 384), (25, 396), (20, 412), (-3, 414)),
}
WHISKERS = {  # row, first and last place, strength
    "side": ((371.6, 333.5, 339.5, 0.5), (376.4, 328.0, 342.5, 1.0), (380.7, 331.0, 341.5, 1.0)),
    "front": ((374.6, 13.5, 17.5, 0.5), (378.6, 11.5, 22.0, 0.6), (382.8, 12.0, 21.0, 0.6), (386.6, 13.0, 21.0, 0.6)),
}
NOSTRIL = ((321.4, 366.6), (324.5, 366.2), (327.2, 366.6), (327.6, 367.4), (325.6, 369.4), (323.8, 370.7), (322.4, 371.0), (321.2, 369.6))  # behind the nose, from the side
CURL = ((323.5, 370.4, 1.1), (325.6, 369.2, 1.0), (327.4, 367.4, 0.85), (328.8, 365.2, 0.6), (329.3, 363.2, 0.2))  # its wing: place from the side and half width


def regions(t):
    """Name of the texture island of every face."""
    inner = {t.head_base + v for v in t.head.inner}
    under = {v for s in ("front", "rear") for v in t.rows[f"paw_{s}3"]}
    feet = {v: "leg_" + s[0] for s in ("front", "rear") for j in range(4) for v in t.rows[f"paw_{s}{j}"]}
    face = ("head", "chin", "nose", "lid", "fold")
    out = []
    for f in t.faces:
        tags = [t.tag[v] for v in f]
        if "teeth" in tags:
            out.append("teeth")
        elif "mouth" in tags:
            out.append("mouth")
        elif "pit" in tags:
            out.append("pit")
        elif all(x == "nose" for x in tags):
            out.append("nose")
        elif tags[0] == "ear_R":
            out.append("ear_in" if any(v in inner for v in f) and not t.is_base(f) else "ear")
        elif all(v in under for v in f):
            out.append("sole")
        elif any(x in face for x in tags):
            out.append("head" if all(x in face for x in tags) else "trunk")
        elif "paw" in tags:
            out.append(next(feet[v] for v in f if v in feet))
        elif "leg_f" in tags or "leg_r" in tags:
            out.append("leg_f" if "leg_f" in tags else "leg_r")
        else:
            out.append("tail" if all(x == "tail" for x in tags) else "trunk")
    return out


def seams(t):
    """Edges along the inner side of the legs and paws where their skin is cut open."""
    co, seam = np.array(t.co), set()
    near = {frozenset((a, b)) for f in t.faces for a, b in zip(f, f[1:] + f[:1])}
    for side, names, n in (("front", gl.FORE, len(gl.FRONT)), ("rear", gl.HIND, len(gl.REAR))):
        line = [t.rows[f"{side}{i}"][6] for i in range(n)]
        closest = lambda end, others: min((v for v in others if frozenset((end, v)) in near), key=lambda v: np.linalg.norm(co[v] - co[end]))
        line.insert(0, closest(line[0], [v for r in names for v in t.rows[r][8:10]]))
        for j in range(4):
            line.append(closest(line[-1], t.rows[f"paw_{side}{j}"]))
        seam |= {frozenset(p) for p in zip(line[:-1], line[1:])}
    return seam


def layout(t):
    """Texture place of every face as (faces, 3, 2), and the names of their islands. Accents have a layout of their own."""
    part = regions(t)
    keep = [i for i, p in enumerate(part) if p not in OWN]
    skin = SimpleNamespace(co=t.co, tag=t.tag, faces=[t.faces[i] for i in keep])
    middle = t.pixel(np.array([np.mean([t.co[v] for v in f], axis=0) for f in skin.faces]))
    names = ["haunch" if part[i] == "trunk" and x > 596.0 and y > 456.0 else part[i] for i, (x, y, _) in zip(keep, middle)]  # an island of its own, or it gets too little room at the end of the trunk
    uv = np.zeros((len(part), 3, 2))
    uv[keep] = gc.pack(gc.islands(skin, gc.unwrap(skin, names, seams(t)), names))
    own = accent_uv(t)
    for i, p in enumerate(part):
        if p in OWN:
            uv[i] = [own[v][p if all(p in own[c] for c in t.faces[i]) else "lower"] for v in t.faces[i]]
    return uv, part


# --------------------------------------------------------------------------------------------------
# Coat
# --------------------------------------------------------------------------------------------------


def field(table, blur):
    """Filled outlines with soft edges, one for each view in the table."""
    out = {view: Canvas(*{"side": SIDE, "front": FRONT}[view]) for view in table}
    for view, shape in table.items():
        out[view].area(1.0, blur, *shape)
    return out


def pads(px):
    """How much points on the soles lie on a pad: a broad one with three lobes behind, and one for each of the four toes."""
    rear = px[:, 0] > 540.0
    a = np.where(rear, (px[:, 0] - 633.0) / 38.7, (px[:, 0] - 412.0) / 42.0)  # from the front of the toes to the heel
    b = np.where(rear, (px[:, 2] - 41.9) / 16.5, (px[:, 2] - 38.4) / 20.1)  # from the inner edge to the outer one
    out = np.zeros(len(px))
    for a0, b0, ra, rb in ((0.24, -0.52, 0.10, 0.19), (0.16, 0.03, 0.10, 0.19), (0.23, 0.50, 0.10, 0.17), (0.41, 0.79, 0.11, 0.13),
                           (0.55, 0.02, 0.14, 0.30), (0.70, -0.34, 0.15, 0.26), (0.73, 0.05, 0.14, 0.30), (0.69, 0.42, 0.14, 0.25)):
        out = np.maximum(out, smooth(1.10, 0.92, np.hypot((a - a0) / ra, (b - b0) / rb)))
    return out


def beside(px, line):
    """Place along the curve `line` (n, 3) of the nearest point to every texel `px`, the offset from it, and the number of the
    nearest corner."""
    way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    along = np.gradient(line, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    at, off, near = np.zeros(len(px)), np.zeros((len(px), 3)), np.zeros(len(px), int)
    for i in range(0, len(px), 20000):
        q = px[i : i + 20000]
        j = ((q * q).sum(1)[:, None] + (line * line).sum(1)[None] - 2.0 * q @ line.T).argmin(axis=1)
        d = q - line[j]
        x = (d * along[j]).sum(axis=1)
        at[i : i + 20000], off[i : i + 20000], near[i : i + 20000] = way[j] + x, d - x[:, None] * along[j], j
    return at, off, near


def wisps(at, far, strands):
    """Drawn wisps of hair beyond an edge, for texels at the place `at` along it and `far` from it. Every strand is given by its
    root on the edge, how far it reaches out, how far it runs along the edge on the way, its half width and its strength."""
    out = np.zeros(len(at))
    for root, reach, run, half, strength in strands:
        near = np.flatnonzero((far < reach) & (far > -0.5) & (at > root + min(0.0, run) - 3.0) & (at < root + max(0.0, run) + 3.0))
        s = np.clip(far[near] / reach, 0.0, 1.0)
        steep = reach / math.hypot(reach, run)
        one = smooth(0.35, -0.25, np.abs(at[near] - root - run * s ** 1.2) * steep - half * (1.0 - s) ** 0.7) * smooth(1.0, 0.85, s)
        out[near] = np.maximum(out[near], one * strength)
    return out


ELBOW_FUR = (  # outline of the dark fur on the skin from which the tuft of the elbow grows
    (476.8, 484.0), (479.6, 488.0), (482.0, 494.0), (485.0, 500.0), (486.0, 512.0), (484.0, 528.0), (477.0, 537.0),
    (474.6, 534.0), (473.8, 526.0), (473.6, 518.0), (474.0, 511.0), (475.2, 505.0), (476.6, 500.0), (477.2, 493.0),
)
ELBOW_STRANDS = (  # strands with which its upper half reaches into the coat: width and way
    (2.4, (476.0, 477.0), (477.0, 487.0), (480.5, 500.0)), (1.8, (472.4, 495.2), (475.2, 499.4), (480.0, 505.0)), (1.5, (473.4, 499.4), (475.8, 503.4), (480.0, 508.0)),
    (1.9, (471.4, 505.2), (475.0, 508.0), (480.0, 511.5)), (1.5, (471.0, 508.4), (473.6, 511.8), (477.5, 517.5)),
)


def below_mane(t, px, pos, nrm, leg):
    """How dark the coat is under the mane for texels of trunk and forelegs: gaps between its tips show hair instead of pale
    skin. On the withers strands reach a little beyond them, elsewhere they end below the hair. Also the soft shadow of its hem."""
    places = 61
    way = np.array([curve(np.array(row, float), np.linspace(0.0, 1.0, 25)) for row in HOOD])
    grid = np.array([curve(way[:, j], np.linspace(0.0, 1.0, places)) for j in range(25)])  # (share of the way down, place, 3)
    flat, n = np.array([t.at(sx, sy, max(w, 0.0)) for sx, sy, w in grid.reshape(-1, 3)]), 25 * places
    quads = [(j * places + i, j * places + i + 1, (j + 1) * places + i + 1, (j + 1) * places + i) for j in range(24) for i in range(places - 1)]
    hood = BVHTree.FromPolygons([Vector(q) for q in np.concatenate([flat, flat * (-1, 1, 1)])], quads + [tuple(v + n for v in f) for f in quads])
    skin = BVHTree.FromPolygons([Vector(q) for q in t.co], [tuple(f) for f in t.faces])
    def fringe(j, a, b, rng, *reach):
        """Strands from row `j` of the hood, between its places `a` and `b`, out over the coat."""
        rim = t.pixel(np.array([skin.find_nearest(Vector(q))[0] for q in flat[j * places + a : j * places + b]]))
        rim, fall = (curve(p, np.linspace(0.0, 1.0, 2 * (b - a) - 1)) for p in (rim, (grid[j] - grid[j - 3])[a:b]))
        at, off, _ = beside(px, rim)
        along = np.gradient(rim, axis=0)
        along /= np.linalg.norm(along, axis=1, keepdims=True)
        down = (fall * along).sum(axis=1)  # the way the hair leaves the rim
        lean = np.clip(down / np.maximum(np.linalg.norm(fall - down[:, None] * along, axis=1), 1e-6), -0.8, 0.8)
        way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(rim, axis=0), axis=1))]
        strands = []
        for x in np.arange(-2.0, way[-1], 1.5):
            far = rng.uniform(*reach)
            strands.append((x, far, far * float(np.interp(x, way, lean)), rng.uniform(1.3, 2.0), 1.0))
        return wisps(at, np.linalg.norm(off, axis=1), strands)

    rng = np.random.default_rng(11)
    hem = np.random.default_rng(13).uniform(((0.5, 484.0), (0.5, 489.0)) * 15, ((2.4, 488.0), (2.4, 495.0)) * 15)  # points and gaps of uneven width and length
    tips = np.interp(px[:, 2], np.cumsum(hem[:, 0]), hem[:, 1])
    flank = np.random.default_rng(14).uniform(((1.0, 27.0), (1.0, 32.0)) * 12, ((3.0, 31.0), (3.0, 39.0)) * 12)  # and the same down both sides of the withers
    wide = np.interp(px[:, 0], 458.0 + np.cumsum(flank[:, 0]), flank[:, 1])
    rim = t.pixel(np.array([skin.find_nearest(Vector(q))[0] for q in flat[24 * places :]]))
    soft = np.exp(-0.5 * (np.linalg.norm(beside(px, rim)[1], axis=1) / 5.0) ** 2)
    out = np.maximum(fringe(24, 0, 6, rng, 1.0, 3.5), smooth(0.6, -0.6, px[:, 2] - wide) * (px[:, 0] > 458.0) * (px[:, 1] < 420.0) * smooth(0.5, -0.5, px[:, 0] - tips) * (1.0 - 0.45 * smooth(470.0, 488.0, px[:, 0])))  # up to the saddle, where it gets lighter
    out = np.maximum(out, fringe(19, 29, places, np.random.default_rng(12), 6.0, 14.0) * smooth(427.0, 420.0, px[:, 0])) * ~leg  # and on the breast
    lines = np.stack([curve(np.array(row, float), np.linspace(0.0, 1.0, 33)) for row in HOOD])  # strands follow the nearest lines of the hood
    place = np.zeros(len(px))
    for i in range(0, len(px), 20000):
        q = px[i : i + 20000]
        gap = ((q * q).sum(1)[:, None, None] + (lines * lines).sum(2)[None] - 2.0 * np.einsum("ij,abj->iab", q, lines)).min(axis=2)
        pull = 1.0 / (np.maximum(gap, 0.0) + 4.0) ** 1.5
        place[i : i + 20000] = pull @ np.arange(len(HOOD)) / pull.sum(axis=1)
    ends, tones = rng.uniform(0.56, 0.70, 200), rng.uniform(0.0, 1.0, 260)
    for i in np.flatnonzero((px[:, 1] < 520.0) & (out < 1.0)):
        hit = hood.ray_cast(Vector(pos[i]), Vector(nrm[i] + (0.0, 0.0, 0.25)), 0.32)
        if hit[0] is None:
            continue
        soft[i] = 1.0
        j, n = divmod(hit[2] % len(quads), places - 1)
        a, c = flat[quads[j * (places - 1) + n][0]], flat[quads[j * (places - 1) + n][3]]
        down = (j + np.clip((np.array((abs(hit[0][0]), *hit[0][1:])) - a) @ (c - a) / ((c - a) @ (c - a)), 0, 1)) / 24.0
        end = np.interp(place[i] * 16.0, np.arange(200), ends) if leg[i] or n >= 5 else 1.1  # beside the saddle down to the strands
        if not leg[i]:  # the strands on the breast
            end += (0.80 - end) * float(smooth(4.7, 5.0, place[i]))
        out[i] = max(out[i], min(1.0, 8.0 * down) * float(smooth(0.03, -0.03, down - end)))
    out[(px[:, 0] > 430.0) & (px[:, 1] > np.interp(px[:, 0], (430.0, 438.0, 450.0, 462.0), (454.5, 450.5, 444.5, 437.0)))] = 0.0  # none below the breast strap
    return out * (0.95 + 0.05 * np.interp(place * 22.0, np.arange(260), tones)) * np.where(leg, smooth(492.0, 468.0, px[:, 1]), 1.0), soft


def steps(uv, corners):
    """How far a place on the sheet moves from one texel of the picture to the next, for every face: (faces, along u and v, 3)."""
    d, e = (uv[:, 1:] - uv[:, :1]) * gc.SIZE, corners[:, 1:] - corners[:, :1]
    flat = np.abs(np.linalg.det(d)) < 1e-9
    d[flat] = np.eye(2)
    return np.where(flat[:, None, None], 0.0, np.linalg.inv(d) @ e)


def paint(t, uv, part, body_path, ilm_path):
    """Writes both pictures of the coat."""
    keep = np.array([i for i, p in enumerate(part) if p not in OWN])
    faces, names, k = np.array(t.faces)[keep], np.array(part)[keep], t.k
    tx = gc.Texels(uv[keep])
    co = np.array(t.co)
    corners = t.pixel(co)[faces]
    px = tx.lerp(corners)
    sx, sy, w = px.T
    every, nv = np.array(t.faces), np.zeros_like(co)
    p = co[every]
    fn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    for j in range(3):
        np.add.at(nv, every[:, j], fn)
    nv[np.abs(co[:, 0]) < 1e-9, 0] = 0.0
    nv /= np.linalg.norm(nv, axis=1, keepdims=True) + 1e-12
    pos, nrm = tx.lerp(co[faces]), tx.lerp(nv[faces])
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    region = names[tx.f]
    is_head, is_trunk, is_tail = region == "head", region == "trunk", region == "tail"
    leg = np.isin(region, ("leg_f", "leg_r"))
    body = is_trunk | is_tail | leg

    out = np.abs(nrm[:, 0])
    hidden, below = np.zeros_like(sx), np.zeros_like(sx)
    front = is_trunk & (sx < 506.0) | (region == "leg_f") & (sy < 548.0)
    hidden[front], below[front] = below_mane(t, px[front], pos[front], nrm[front], leg[front]) * np.where(leg[front], smooth(547.0, 527.0, sy[front]), 1.0)

    # the body as drawn: brightness and how pale it is. The inner sides of the legs, the groin and the skin between the thighs
    # are one tone darker and greyer, and so is the belly seen from below
    tone, pale = np.full_like(sx, 180.0), np.zeros_like(sx)
    step = steps(uv[keep], corners)[tx.f]
    sight, cup = drawn.Face(), region == "ear_in"
    fur = np.flatnonzero(hidden > 0.02)  # where the mane opens, the skin shows its drawn strands, in the shade
    hidden[fur] *= 1.0 - 0.5 * smooth(95.0, 185.0, sight.throat(px[fur], step[fur], nrm[fur])[0])
    tuft = Canvas(*SIDE)
    tuft.area(1.0, 0.4, *ELBOW_FUR)
    for wide, *way in ELBOW_STRANDS:
        tuft.line(wide, 0.9, *way, blur=0.2)
    hidden = np.maximum(hidden, 0.85 * tuft.at(sx, sy) * (is_trunk | leg) * smooth(-0.55, -0.2, nrm[:, 0]) * (w > 28.0))
    tone[is_head], pale[is_head] = sight.outside(px[is_head], step[is_head], nrm[is_head])
    tone[cup], pale[cup] = sight.cup(px[cup], step[cup])
    foot, axis, across, _ = ear_frame(*(t.at(*gl.EAR[q]) for q in ("base", "tip")))  # the cup is dark in its depth and has a light rim
    deep = smooth(1.0, 0.45, np.hypot((pos[cup] - foot) @ across / (0.95 * gl.EAR["width"] * k), np.maximum((pos[cup] - foot) @ axis / (axis @ axis) - 0.35, 0.0) / 0.65))
    bright = smooth(2.2, 1.2, gc.edge_distance(pos[cup], co, t.faces, part, "ear", "ear_in") / k)
    tone[cup] = np.minimum(tone[cup], 210.0 - 150.0 * deep)
    tone[cup], pale[cup] = tone[cup] + (206.0 - tone[cup]) * bright, np.maximum(pale[cup] * (1.0 - deep), 0.5 * bright)
    coat, fine = drawn.Coat(), np.zeros_like(sx)
    tone[body], pale[body] = coat.outside(px[body], step[body], nrm[body], is_tail[body])
    fine[body] = coat.lines(px[body], nrm[body], is_tail[body]) * np.clip(1.0 - 1.5 * hidden[body], 0.0, 1.0)
    jaw = is_head * smooth(349.0, 353.0, sx) * smooth(389.0, 392.0, sy)  # behind the corner of the mouth its underside lies in the dark
    tone, pale = tone + (122.0 - tone) * jaw, pale * (1.0 - jaw)
    groin = is_trunk * smooth(596.0, 606.0, sx) * smooth(34.0, 22.0, np.abs(w)) * smooth(0.10, 0.35, -nrm[:, 2])
    facing = np.where(sx < 540.0, smooth(0.42, 0.72, nrm[:, 1]), smooth(0.42, 0.72, -nrm[:, 1]))
    within = np.maximum(smooth(0.02, -0.34, nrm[:, 0]) * np.where(leg, 1.0, is_trunk * (sx > 600) * smooth(418.0, 436.0, sy)) * (1.0 - facing), groin)  # not beside the root of the tail
    under = smooth(0.45, 0.70, -nrm[:, 2]) * is_trunk * smooth(470.0, 486.0, sy) * smooth(608.0, 596.0, sx)
    for name, reach in (("leg_f", 16.0), ("leg_r", 10.0)):  # it fades out before the legs begin
        under[is_trunk] *= smooth(0.5, reach, gc.edge_distance(pos[is_trunk], co, t.faces, part, "trunk", name) / k)
    for much, to, cream in ((under, 186.0, 1.0), (within, np.interp(sy, *np.array(drawn.INNER).T), 0.8)):
        tone, pale = tone + (to - tone) * much, pale + (cream - pale) * much
    throat = is_trunk & (sx < 404.0)
    share_hair = smooth(404.0, 394.0, sx[throat]) * np.maximum(smooth(14.0, 24.0, np.abs(w[throat])), smooth(394.0, 384.0, sy[throat]))  # below the chin it lies in the dark
    for whole, seen in zip((tone, pale), sight.throat(px[throat], step[throat], nrm[throat])):
        whole[throat] += (seen - whole[throat]) * share_hair
    belly, brown, drawn_shade, drawn_light = drawn.channels(tone - 18.0 * below, pale) * (body | is_head | cup)
    cream = pale * is_head

    # toes: lines between them, claws, and their pale colour
    line, claw, toe, dark = np.zeros((4, len(sx)))
    for name, foot in (("leg_f", "front"), ("leg_r", "rear")):
        low = (region == name) & (sy > gl.GROUND - 34.0)
        line[low], claw[low], toe[low], dark[low] = drawn.toes(t, foot, px[low], beside)
    brown, belly, drawn_light = brown + (0.55 * dark - brown) * toe, belly * (1.0 - toe), drawn_light * (1.0 - toe)

    # lips, the line around the nose and the one below it, drawn along the edges of the model
    lip = np.full(len(sx), 9.0)
    lip[is_head] = gc.edge_distance(pos[is_head], co, [t.faces[i] for i in range(len(t.faces))], part, "head", "mouth") / k
    nose = np.full(len(sx), 9.0)
    nose[is_head] = gc.edge_distance(pos[is_head], co, t.faces, part, "head", "nose") / k
    wide = np.interp(sx, (322.0, 334.0, 344.0, 351.0), (0.95, 1.05, 1.5, 3.2))
    lips = smooth(1.0, 0.55, lip / wide) * is_head
    philtrum = Canvas(*FRONT)
    philtrum.area(1.0, 0.25, (-3.0, 375.0), (1.8, 377.4), (0.9, 380.4), (0.75, 383.4), (1.1, 385.4), (3.2, 387.0), (-3.0, 388.6))
    over = np.where(sy < 367.6, np.interp(np.abs(w), (4.0, 8.0), (0.45, 0.95)), 0.95)  # the edge above the nose is fine in the middle
    wing = Canvas(*SIDE)
    wing.area(1.0, 0.25, *NOSTRIL)
    face = np.flatnonzero(is_head & (nrm[:, 0] > 0.1))
    curl = curve(np.array([(*px[face[np.argmin(np.hypot(sx[face] - x, sy[face] - y))]], half) for x, y, half in CURL]), np.linspace(0.0, 1.0, 40))
    _, gap, j = beside(px[face], curl[:, :3])
    wings = wing.at(sx, sy) * is_head
    wings[face] = np.maximum(wings[face], smooth(0.25, -0.25, np.linalg.norm(gap, axis=1) - curl[j, 3]))
    black = np.maximum.reduce([lips, over * smooth(1.35, 0.75, nose) * is_head, wings, philtrum.at(np.abs(w), sy) * is_head * smooth(0.3, 0.6, nrm[:, 1])])

    # skin around the eye: pale, with a dark edge at the lids
    ex, ey = t.head.look["at"]
    rim = np.array(t.head.look["rim"])
    along = np.roll(rim, -1, axis=0) - np.roll(rim, 1, axis=0)
    away = np.stack([-along[:, 1], along[:, 0]], 1) / np.linalg.norm(along, axis=1, keepdims=True)
    away *= np.sign((away * rim).sum())
    around = lambda above, below: [tuple(q) for q in (ex, ey) + rim + away * np.interp(away[:, 1], (-0.3, 0.5), (above, below))[:, None]]
    pale, dark_lid, fold = Canvas(*SIDE), Canvas(*SIDE), Canvas(*SIDE)
    pale.area(0.55, 0.35, *around(1.3, 1.3))
    pale.area(1.0, 0.3, *around(0.0, 2.2))
    fold.line(0.9, 0.5, *around(1.3, 2.7)[:-6:-1])
    dark_lid.area(1.0, 0.3, *around(0.35, 0.35))
    dark_lid.line(1.6, 1.0, (ex + rim[0][0] + 1.2, ey + rim[0][1] - 1.2), (ex + rim[0][0] - 1.0, ey + rim[0][1] + 1.6), (ex + rim[0][0] - 1.6, ey + rim[0][1] + 4.0))
    pale, dark_lid = pale.at(sx, sy) * is_head * (out > 0.2), dark_lid.at(sx, sy) * is_head * (out > 0.2)
    black = np.maximum(black, dark_lid)
    brown = np.maximum(brown, fold.at(sx, sy) * is_head)

    # whiskers grow from rows of short soft strokes
    dots, turn = np.zeros_like(sx), smooth(0.40, 0.62, out)
    for view, along, share in (("side", sx, turn), ("front", np.abs(w), 1.0 - turn)):
        for j, (row, first, last, much) in enumerate(WHISKERS[view]):
            place = (along - first) / 4.0 + 0.3 * j
            gap = np.hypot((place - np.round(place)) * 4.0 / 1.35, (sy - row) / 0.52)
            dots = np.maximum(dots, much * share * smooth(1.25, 0.45, gap) * (along > first - 1) * (along < last + 1))
    dots *= is_head * (nrm[:, 0] > 0.0)
    cream, belly = cream * (1.0 - 0.75 * dots), np.where(is_head, belly * (1.0 - 0.75 * dots), belly)
    brown = np.maximum(brown, 0.36 * dots)

    muzzle = field(MUZZLE, 1.3)
    mouth = np.maximum(muzzle["side"].at(sx, sy) * smooth(0.30, 0.55, out), muzzle["front"].at(np.abs(w), sy) * smooth(0.62, 0.42, out)) * is_head
    mouth = np.maximum(mouth, is_head * smooth(386.0, 392.0, sy) * smooth(350.0, 345.0, sx))

    cut = 0.7184  # 1 - 0.88 x default stocking height: where the picture has more than that, the paw has the colour of its tips
    share = toe * (1.0 - 0.65 * dark) * (1.0 - np.maximum(line, claw))
    socks = cut + 0.03 * np.where(share > 0.004, -2.0 * np.sin(np.arcsin(np.clip(1.0 - 2.0 * share, -1.0, 1.0)) / 3.0), -1.1 - 0.15 * np.maximum(gl.GROUND - sy - 26.0, 0.0))
    socks = np.clip(socks, 0.02, 1.0) * leg

    sole = region == "sole"
    pad = np.zeros_like(sx)
    pad[sole] = pads(px[sole])
    wrist = smooth(1.2, 0.85, np.hypot((sy - 595.0) / 5.0, (np.abs(w) - 33.2) / 4.2)) * (region == "leg_f") * smooth(0.25, 0.6, -nrm[:, 1])  # the bare pad behind it
    # muzzle and chin: pale with their own colour, which leaves as much room as their dark strokes need
    mouth = np.maximum(cream * mouth * (1.0 - np.sqrt(np.clip(brown, 0.0, 1.0))), 0.80 * pale)
    brown = np.where(is_head, np.minimum(brown / np.maximum(1.0 - mouth, 0.05) ** 2, 1.0), brown)
    muzzle_w = mouth * (1.0 - black)
    trim = np.maximum.reduce([0.94 * hidden, brown, 0.92 * fine, 0.34 * (region == "ear"), (0.34 + 0.52 * pad) * sole, 0.35 * wrist, 0.80 * line, 0.90 * claw, smooth(0.0, 0.25, black), np.where(region == "pit", 1.0, 0.0)])
    belly = belly * (1.0 - black)

    verts, polys = [], []
    for sgn in (1, -1):
        at = len(verts)
        verts += [q * (sgn, 1, 1) for q in co]
        polys += [tuple(at + v for v in f) for f in t.faces]
    ao = gc.occlusion(tx, pos, nrm, (verts, polys), 0.45)
    ao = np.where(body | is_head, np.minimum(np.clip(0.30 + 0.90 * ao, 0.12, 1.0), drawn_shade + (0.72 - 0.35 * dark - drawn_shade) * toe), np.clip(0.12 + 1.02 * ao, 0.12, 1.0))
    ao = np.where(cup, drawn_shade, ao)
    ao[throat] += (drawn_shade[throat] - ao[throat]) * share_hair
    ao = np.minimum(ao, 1.0 - np.maximum(smooth(0.35, 0.80, black), region == "pit"))  # 0 is drawn in black, see `drawn_black` in anime_toon_uber.gdshader
    klass = np.where(muzzle_w > 0.5, 25 / 255, 56 / 255)
    lines = np.clip(np.maximum.reduce([line, claw, fine]), 0, 1)
    write_png(body_path, tx.picture([belly, muzzle_w, socks, trim]))
    write_png(ilm_path, tx.picture([ao, 0.502 + 0.36 * drawn_light * (1 - lines), klass, lines]))


# --------------------------------------------------------------------------------------------------
# Nose, mouth and teeth: one picture in their own colours
# --------------------------------------------------------------------------------------------------

NOSE, TEETH, UPPER, LOWER = (0.03, 0.33, 0.52, 0.97), (0.03, 0.33, 0.04, 0.40), (0.38, 0.66, 0.03, 0.97), (0.70, 0.98, 0.03, 0.97)  # u0, u1, v0, v1
NOSE_BOX = (0.0, 15.0, 361.0, 379.0)  # window of the front view: half widths and rows


def accent_uv(t):
    """Places of the vertices of nose, mouth and teeth in the picture of the accents, by the name of the part."""
    place, base = {}, t.head_base
    spot = lambda box, x, y: (box[0] + (box[1] - box[0]) * x, box[2] + (box[3] - box[2]) * y)
    px = t.pixel(np.array(t.co))
    for v, tag in enumerate(t.tag):
        if tag == "nose":
            w0, w1, y0, y1 = NOSE_BOX
            place.setdefault(v, {})["nose"] = spot(NOSE, (px[v][2] - w0) / (w1 - w0), 1.0 - (px[v][1] - y0) / (y1 - y0))
    for jaw, box, (edge, gums, middle, end) in (("mouth", UPPER, t.head.jaws["up"]), ("lower", LOWER, t.head.jaws["low"])):  # both meet in the corner of the mouth and in its depth
        for x, row in ((0.0, edge), (0.36, gums), (1.0, middle)):
            for i, v in enumerate(row):
                place.setdefault(base + v, {})[jaw] = spot(box, x, 0.08 + 0.92 * i / (len(edge) - 1))
        place.setdefault(base + end, {})[jaw] = spot(box, 0.6, 0.0)
    for ring, tip in t.head.fangs:
        for i, v in enumerate(ring):
            place.setdefault(base + v, {})["teeth"] = spot(TEETH, i / 3.0, 0.0)
        place.setdefault(base + tip, {})["teeth"] = spot(TEETH, 0.5, 1.0)
    return place


LEATHER, SHINE = (0.68, 0.57, 0.57), (0.82, 0.74, 0.72)  # the two accent colours in mount_lion.tres


def paint_accents(detail_path, mask_path, size=1024):
    """Nose, mouth and teeth. In the stables the accent colours paint the nose, its leather and the shine in its middle: the
    mask says where, and there the picture is divided by the lion's own two colours, so that with them he looks as drawn here."""
    v, u = (np.mgrid[0:size, 0:size] + 0.5) / size
    v, img = 1.0 - v, np.ones((size, size, 3))
    col = lambda *c: np.array(c, float)
    mix = lambda a, b, s: a * (1.0 - s[..., None]) + b * s[..., None]
    grow = 0.02

    def window(box):
        x, y = (u - box[0]) / (box[1] - box[0]), (v - box[2]) / (box[3] - box[2])
        return x, y, (u > box[0] - grow) & (u < box[1] + grow) & (v > box[2] - grow) & (v < box[3] + grow)

    # nose: a rose middle like a funnel between two dark nostrils, below an edge that grows toward both sides
    x, y, on = window(NOSE)
    w, row = NOSE_BOX[0] + (NOSE_BOX[1] - NOSE_BOX[0]) * x, NOSE_BOX[2] + (NOSE_BOX[3] - NOSE_BOX[2]) * (1.0 - y)
    c = mix(col(*LEATHER), col(0.60, 0.47, 0.48), smooth(371.6, 376.6, row))
    shine = smooth(1.0, 0.2, np.hypot((w - 1.9) / 2.0, (row - 370.4) / 1.3))
    mask = np.round(255.0 * np.stack([on * (1.0 - 0.5 * shine), on * 0.5 * shine, 0.0 * on], 2)) / 255.0
    c = mix(c, col(0.74, 0.65, 0.64), shine)
    c = mix(c, col(0.60, 0.48, 0.46), smooth(369.4, 368.2, row))
    inner = np.interp(row, (367.6, 368.4, 369.2, 370.0, 371.0, 372.0, 373.5, 375.0, 376.5, 378.0), (16.0, 9.6, 7.6, 6.2, 5.0, 4.4, 4.0, 3.5, 2.4, 1.0))
    top = np.interp(w, (0.0, 5.2, 8.6, 11.2), (366.6, 366.4, 366.4, 366.8))
    dark = np.maximum(smooth(-0.35, 0.35, w - inner), np.interp(w, (3.0, 8.0), (0.75, 1.0)) * smooth(0.3, -0.3, row - top - np.interp(w, (0.0, 9.0), (0.7, 1.3))))
    dark = np.maximum(dark, 0.55 * smooth(0.55, 0.15, w) * smooth(371.4, 375.0, row))
    c = mix(c, col(0.31, 0.21, 0.19), dark)
    img[on] = c[on]

    def teeth(c, x, y, x0, x1):
        """Small teeth on the gums between `x0` (their tips) and `x1`: three in front of the fang and three behind it on each side."""
        for y0, y1, n in ((0.27, 0.56, 3), (0.80, 1.0, 3)):
            along = (y - y0) / (y1 - y0) * n
            gap = np.abs(along - np.floor(along) - 0.5) * 2.0  # 0 in the middle of a tooth, 1 between two
            on = smooth(1.0, 0.86, gap) * (along > 0) * (along < n)
            on = on * smooth(x0 + 0.05 * gap ** 3 - 0.012, x0 + 0.05 * gap ** 3 + 0.012, x) * smooth(x1 + 0.012, x1 - 0.012, x)
            c = mix(c, mix(col(0.99, 0.96, 0.90), col(0.86, 0.74, 0.62), smooth(x0 + 0.4 * (x1 - x0), x1, x)), on)
        return c

    # mouth: black edge of the lips, gums, palate with folds, tongue with a groove
    x, y, on = window(UPPER)
    x, y = np.clip(x, 0.0, 1.0), np.clip(y, 0.0, 1.0)
    c = mix(col(0.24, 0.12, 0.12), col(0.80, 0.42, 0.44), smooth(0.10, 0.26, x))
    c = mix(c, col(0.72, 0.38, 0.40), smooth(0.36, 0.55, x) * (0.75 + 0.25 * np.sin(y * 46.0)))
    c = teeth(c, x, y, 0.13, 0.30)
    c = mix(c, col(0.26, 0.09, 0.11), smooth(0.55, 0.05, y))
    img[on] = c[on]
    x, y, on = window(LOWER)
    x, y = np.clip(x, 0.0, 1.0), np.clip(y, 0.0, 1.0)
    c = mix(col(0.24, 0.12, 0.12), col(0.80, 0.42, 0.44), smooth(0.10, 0.26, x))
    c = mix(c, col(0.42, 0.17, 0.19), smooth(0.36, 0.44, x) * smooth(0.60, 0.50, x))
    c = mix(c, col(0.93, 0.58, 0.58), smooth(0.48, 0.60, x) * smooth(0.98, 0.90, y))
    c = mix(c, col(0.74, 0.38, 0.40), 0.7 * smooth(0.93, 0.99, x))
    c = teeth(c, x, y, 0.13, 0.30)
    c = mix(c, col(0.26, 0.09, 0.11), smooth(0.45, 0.02, y))
    img[on] = c[on]
    x, y, on = window(TEETH)
    c = mix(col(0.86, 0.72, 0.58), col(0.99, 0.96, 0.90), smooth(0.05, 0.40, y))
    img[on] = c[on]
    linear = lambda s: np.where(s > 0.04045, ((s + 0.055) / 1.055) ** 2.4, s / 12.92)
    img = linear(np.clip(img, 0, 1)) / (1.0 - mask.sum(2, keepdims=True) + mask[..., :1] * linear(col(*LEATHER)) + mask[..., 1:2] * linear(col(*SHINE)))
    img = np.where(img > 0.0031308, 1.055 * np.maximum(img, 1e-9) ** (1 / 2.4) - 0.055, 12.92 * img)
    write_png(detail_path, (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))
    write_png(mask_path, (mask * 255 + 0.5).astype(np.uint8))
