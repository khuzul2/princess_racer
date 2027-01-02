"""Coat of the ground mounts: texture layout, colour zones and drawn muscle shading.

All three share one skin template, so there is one layout and one drawing, traced from the approved Gate A sheets in
pixels of sheet 6. Every texel knows its place on that sheet: the side view is painted onto everything that faces the
side, the front and back views onto what faces forward and backward. The right half fills u 0-0.5, the left half is its
mirror image.

Writes `mount_<id>_body_mask.png` (R belly, G muzzle, B socks and star, A dark or light trim),
`mount_<id>_ilm_rgba.png` (R ambient occlusion, G highlights, B material class, A ink), and `mount_<id>_accent_detail.png`,
the drawing on hooves, horn and antlers.
"""
import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import ground_template as gt
from ground_tack_paint import write_png

SIZE, GRID = 2048, 1024  # pixels of the pictures, and of the coarser grid that places the islands
DENSITY = {"trunk": 1.0, "leg_f": 1.12, "leg_r": 1.12, "head": 1.75, "ear": 1.35, "ear_in": 1.35, "mouth": 0.7, "pit": 0.7, "sole": 0.5}


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def polygons(shape, w, h):
    """Filled polygons as a picture of booleans. A pixel belongs to them when its middle does."""
    turns = np.zeros((h, w + 1), np.int32)
    for q in shape:
        q = np.asarray(q, float)
        for (x0, y0), (x1, y1) in zip(q, np.roll(q, -1, 0)):
            rows = np.arange(max(0, math.ceil(min(y0, y1) - 0.5)), min(h, math.ceil(max(y0, y1) - 0.5)))
            if len(rows):
                x = x0 + (rows + 0.5 - y0) * (x1 - x0) / (y1 - y0)
                turns[rows, np.clip(np.ceil(x - 0.5), 0, w).astype(int)] += 1 if y1 > y0 else -1
    return np.cumsum(turns, 1)[:, :w] != 0


def blurred(a, sigma):
    """Gaussian blur; the picture is empty outside its borders."""
    r = int(3.0 * sigma + 1.0)
    g = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    for axis in (0, 1):
        n = a.shape[axis] + 2 * r
        way = (slice(None), None) if axis == 0 else (None, slice(None))
        a = np.fft.irfft(np.fft.rfft(a, n, axis) * np.fft.rfft(g / g.sum(), n)[way], n, axis).take(range(r, n - r), axis)
    return a


# --------------------------------------------------------------------------------------------------
# Texture layout
# --------------------------------------------------------------------------------------------------


def regions(t):
    """Name of the texture island of every face."""
    inner = set(t.head_base + v for v in t.head.inner)
    crown = {s: set(t.rows["sole_" + s]) for s in ("front", "rear")}
    out = []
    for f in t.faces:
        tags = [t.tag[v] for v in f]
        if "mouth" in tags:
            out.append("mouth")
        elif "pit" in tags:
            out.append("pit")
        elif tags[0].startswith("ear"):
            out.append("ear_in" if any(v in inner for v in f) and not t.is_base(f) else "ear")
        elif all(v in crown["front"] or v in crown["rear"] for v in f):
            out.append("sole")
        elif any(x in ("head", "chin", "nostril", "lid", "fold") for x in tags):
            out.append("head" if all(x in ("head", "chin", "nostril", "lid", "fold") for x in tags) else "trunk")
        elif "leg_f" in tags:
            out.append("leg_f")
        elif "leg_r" in tags:
            out.append("leg_r")
        else:
            out.append("trunk")
    return out


def leg_seams(t):
    """Edges along the inner side of the legs where their skin is cut open."""
    co, seam = np.array(t.co), set()
    for side in ("front", "rear"):
        line = [t.rows[f"{side}{i}"][6] for i in range(12)]
        seam |= {frozenset(p) for p in zip(line[:-1], line[1:])}
        near = {frozenset((a, b)) for f in t.faces for a, b in zip(f, f[1:] + f[:1])}
        rim = [v for n in (gt.FORE if side == "front" else gt.HIND) for v in t.rows[n][8:10]]
        for end, others in ((line[0], rim), (line[-1], t.rows["crown_" + side])):
            links = [v for v in others if frozenset((end, v)) in near]
            v = min(links, key=lambda v: np.linalg.norm(co[v] - co[end]))
            seam.add(frozenset((end, v)))
            if end == line[-1]:
                w = min((w for w in t.rows["sole_" + side] if frozenset((v, w)) in near), key=lambda w: np.linalg.norm(co[w] - co[v]))
                seam.add(frozenset((v, w)))
    return seam


def unwrap(t, part, seam):
    """Flattens the islands with Blender, cut at the edges `seam`; returns (faces, 3, 2) in metres."""
    co = np.array(t.co)
    me = bpy.data.meshes.new("layout")
    me.from_pydata([tuple(q) for q in co], [], [tuple(f) for f in t.faces])
    me.uv_layers.new(name="UVMap")
    owner = {}
    for f, p in zip(t.faces, part):
        chin = any(t.tag[v] == "chin" for v in f)  # an island of its own: joined at the corners of the mouth it would lie over the upper lip
        for a, b in zip(f, f[1:] + f[:1]):
            owner.setdefault(frozenset((a, b)), set()).add((p, chin))
    for e in me.edges:
        k = frozenset(e.vertices)
        e.use_seam = k in seam or len(owner.get(k, ())) > 1
    ob = bpy.data.objects.new("layout", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.array([[me.uv_layers[0].data[l].uv[:] for l in p.loop_indices] for p in me.polygons])
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me)
    return uv


def islands(t, uv, part):
    """Groups of faces joined in the layout, with their points scaled to metres and turned upright."""
    link = {}
    for i, f in enumerate(t.faces):
        for k in range(3):
            a, b = (f[k], tuple(np.round(uv[i][k], 5))), (f[(k + 1) % 3], tuple(np.round(uv[i][(k + 1) % 3], 5)))
            link.setdefault(frozenset((a, b)), []).append(i)
    root = list(range(len(t.faces)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for g in link.values():
        for j in g[1:]:
            root[find(j)] = find(g[0])
    co, out = np.array(t.co), {}
    for i in range(len(t.faces)):
        out.setdefault(find(i), []).append(i)
    res = []
    for ids in out.values():
        q, p = uv[ids], co[np.array([t.faces[i] for i in ids])]
        d, e = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
        a2 = np.abs(d[:, 0] * e[:, 1] - d[:, 1] * e[:, 0]).sum()
        a3 = np.linalg.norm(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]), axis=1).sum()
        pts = q * math.sqrt(a3 / max(a2, 1e-12)) * DENSITY[part[ids[0]]]
        flat = pts.reshape(-1, 2) - pts.reshape(-1, 2).mean(0)
        axis = np.linalg.svd(flat, full_matrices=False)[2][0]
        axis = axis * np.sign(axis[np.abs(axis).argmax()])  # numpy leaves the direction open
        c, s = axis[1], axis[0]  # long side along v
        pts = pts @ np.array([[c, s], [-s, c]])
        res.append((ids, pts - pts.reshape(-1, 2).min(0)))
    return sorted(res, key=lambda r: -np.prod(r[1].reshape(-1, 2).max(0)))


def pack(items, cell=4):
    """Places the islands in the right half of the texture as large as they fit; returns (faces, 3, 2) of all."""
    W, H = GRID // 2 // cell, GRID // cell

    def attempt(scale):
        used, place = np.zeros((H, W), bool), []
        for ids, pts in items:
            best = None
            for turn in range(4):
                a = turn * math.pi / 2
                r = np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]]).round()
                q = pts @ r
                q = (q - q.reshape(-1, 2).min(0)) * scale / cell
                w, h = (np.ceil(q.reshape(-1, 2).max(0)).astype(int) + 3)
                if w > W or h > H:
                    continue
                tri = q + 1.5
                e, g = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
                m = polygons([x if turned > 0 else x[::-1] for x, turned in zip(tri, e[:, 0] * g[:, 1] - e[:, 1] * g[:, 0])], w, h)
                f = np.linspace(0.0, 1.0, 2 * int(np.abs(tri - np.roll(tri, 1, 1)).max()) + 2)[:, None, None, None]
                edge = (tri * f + np.roll(tri, 1, 1) * (1.0 - f)).reshape(-1, 2).astype(int)
                m[edge[:, 1], edge[:, 0]] = True
                m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
                hit = np.fft.irfft2(np.fft.rfft2(used, (2 * H, 2 * W)) * np.conj(np.fft.rfft2(m, (2 * H, 2 * W))), (2 * H, 2 * W))
                free = np.argwhere(hit[: H - h + 1, : W - w + 1] < 0.5)
                if len(free):
                    y, x = free[0]
                    if best is None or y + h < best[0]:
                        best = (y + h, y, x, m, q)
            if best is None:
                return None
            _, y, x, m, q = best
            used[y : y + m.shape[0], x : x + m.shape[1]] |= m
            place.append((ids, (q + 1.5 + (x, y)) * cell / GRID))
        return place

    lo, hi, best = 100.0, 1200.0, None
    for _ in range(11):
        mid = 0.5 * (lo + hi)
        got = attempt(mid)
        if got:
            lo, best = mid, got
        else:
            hi = mid
    uv = np.zeros((sum(len(i) for i, _ in items), 3, 2))
    for ids, q in best:
        uv[ids] = q
    print(f"[coat] {len(items)} islands per side, {lo * SIZE / GRID:.0f} pixels per metre on the trunk")
    return uv


def layout(t):
    part = regions(t)
    return pack(islands(t, unwrap(t, part, leg_seams(t)), part)), part


# --------------------------------------------------------------------------------------------------
# Drawing, in pixels of sheet 6
# --------------------------------------------------------------------------------------------------


def spline(points, closed=False, step=6):
    p = np.array(points, float)
    n = len(p)
    if n < 3:
        return p
    out = []
    for i in range(n if closed else n - 1):
        a, b, c, d = (p[(i + k) % n] if closed else p[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2))
        for s in np.linspace(0, 1, step, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * s + (2 * a - 5 * b + 4 * c - d) * s * s + (3 * b - a - 3 * c + d) * s ** 3))
    return np.array(out if closed else out + [p[-1]])


class Canvas:
    """Grey picture over a window of the sheet."""

    RES, SS = 4, 2

    def __init__(self, x0, y0, x1, y1):
        self.o, self.size = (x0, y0), ((x1 - x0) * self.RES, (y1 - y0) * self.RES)
        self.a = np.zeros(self.size[::-1], np.float32)

    def _put(self, shape, strength, blur):
        k = self.RES * self.SS
        w, h, n = *self.size, self.SS
        q = [(np.asarray(poly, float) - self.o) * k for poly in shape]
        r = 3 * blur * self.RES + 2
        (x0, y0), (x1, y1) = (np.concatenate(q).min(0) / n - r).astype(int), (np.concatenate(q).max(0) / n + r).astype(int) + 1
        x0, y0, x1, y1 = max(0, x0), max(0, y0), min(w, x1), min(h, y1)  # the part of the picture that changes
        if x1 <= x0 or y1 <= y0:
            return
        a = polygons([p - (x0 * n, y0 * n) for p in q], (x1 - x0) * n, (y1 - y0) * n).reshape(y1 - y0, n, x1 - x0, n).mean((1, 3))
        if blur:
            a = blurred(a, blur * self.RES)
        self.a[y0:y1, x0:x1] = np.maximum(self.a[y0:y1, x0:x1], a.astype(np.float32) * strength)

    def area(self, strength, blur, *points):
        self._put([spline(points, closed=True)], strength, blur)

    def line(self, width, strength, *points, blur=0.0):
        """Brush line that swells in the middle and ends in points."""
        q = spline(points)
        d = np.gradient(q, axis=0)
        n = np.stack([-d[:, 1], d[:, 0]], 1) / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-9)
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        s = s / s[-1]
        r = 0.5 * width * np.minimum(1.0, 0.25 + 1.9 * np.minimum(s / 0.75, (1 - s))) * np.minimum(1, 8 * np.minimum(s, 1 - s) + 0.1)
        self._put([np.concatenate([q + n * r[:, None], (q - n * r[:, None])[::-1]])], strength, blur)

    def at(self, x, y):
        """Bilinear samples; 0 outside."""
        u, v = (x - self.o[0]) * self.RES - 0.5, (y - self.o[1]) * self.RES - 0.5
        w, h = self.size
        ok = (u >= 0) & (v >= 0) & (u < w - 1) & (v < h - 1)
        u, v = np.clip(u, 0, w - 1.001), np.clip(v, 0, h - 1.001)
        i, j = u.astype(int), v.astype(int)
        f, g = u - i, v - j
        a = self.a
        return ((a[j, i] * (1 - f) + a[j, i + 1] * f) * (1 - g) + (a[j + 1, i] * (1 - f) + a[j + 1, i + 1] * f) * g) * ok


SIDE, FRONT, BACK = (295, 215, 725, 680), (-4, 215, 76, 680), (-4, 355, 76, 680)

INK = {
    "side": (
        # head: cheek, jaw muscle, cheekbone, brow, tear line, nostril, lips
        (1.7, 0.95, (385.8, 282), (388.4, 291), (388.8, 302), (387.2, 313), (383.2, 324), (377.5, 331)),
        (1.4, 0.80, (378, 331), (370, 332.3), (361, 330), (355.5, 324.5), (352.5, 317)),
        (1.2, 0.65, (337.5, 317), (342, 320.2), (347, 319.8), (351, 316)),
        (1.4, 0.80, (315.5, 339.5), (318.8, 345), (317.6, 352), (312.5, 355.8)),
        # neck: windpipe groove, second line, base of the neck
        (1.9, 0.95, (383, 276), (387.7, 291.7), (393.9, 306.5), (398.9, 321.4), (402.6, 338.7), (405, 357.3), (408.3, 375), (411.8, 393), (414, 409)),
        (1.2, 0.60, (394.6, 330), (397.4, 345), (401, 363), (405, 384), (407.5, 398)),
        (1.6, 0.85, (425.5, 396), (419.5, 404.5), (415.6, 414), (414.5, 423)),
        (1.4, 0.75, (411.5, 402), (409.4, 412), (409.6, 422), (411.4, 430)),
        # breast, shoulder, triceps, elbow
        (1.8, 0.95, (411, 437), (413.8, 451), (418.2, 464), (425.6, 476.5), (435.6, 487.5), (440, 497)),
        (1.4, 0.55, (447, 466), (443.4, 452), (446.6, 436), (455, 420), (464, 405), (470, 390)),
        (1.8, 0.95, (443, 472.5), (448.4, 479.2), (456, 487), (464, 493.2), (472, 495), (479.5, 491)),
        (1.4, 0.80, (443, 472.5), (439.8, 478.5), (438.6, 487)),
        (1.9, 0.95, (482.4, 438), (483.4, 449), (485.6, 460.5), (485.4, 471), (482.4, 480), (479, 492)),
        # foreleg
        (1.3, 0.65, (448.6, 499), (451.6, 514), (454, 530), (455.2, 544)),
        (1.2, 0.55, (462.6, 504), (463.8, 519), (464.4, 534)),
        (1.3, 0.65, (452.6, 556.5), (457, 552.8), (463.4, 553), (468, 557)),
        (1.2, 0.60, (453.6, 571.5), (459, 574), (465.6, 572.6)),
        (1.1, 0.75, (465.8, 584), (467.0, 598), (468.4, 612), (469.0, 623)),
        (1.0, 0.55, (469.8, 600), (471.0, 612), (472.8, 624)),
        (1.2, 0.85, (460.8, 632.6), (462.4, 635.4), (464.8, 637.2), (467.6, 637.2), (470.4, 635.2), (472.6, 631.6), (473.6, 627)),  # under the ball of the fetlock
        # flank, hip hollow, thigh, buttock
        (2.0, 0.95, (602.8, 423), (604.4, 437.5), (607.4, 451), (611.4, 463), (615.4, 477)),
        (1.4, 0.75, (611.6, 430), (613.2, 446), (611, 460.4)),
        (1.7, 0.90, (684.4, 431), (680.4, 441), (674.6, 451.6), (666.8, 462.4), (658.4, 472.4), (651, 480)),
        (1.3, 0.55, (621.4, 468), (627, 478), (635.4, 487), (646, 494)),
        # gaskin, hock, hind cannon
        (1.4, 0.75, (647.6, 510), (657, 519), (667, 528), (678.6, 537)),
        (1.4, 0.70, (674.8, 546), (682, 549), (688.6, 543)),
        (1.2, 0.60, (671.6, 561), (678, 565.4), (685, 563)),
        (1.1, 0.75, (687.6, 580), (688.8, 596), (690.0, 611), (691.2, 622)),
        (1.2, 0.85, (684.6, 632), (686.6, 634.6), (689.4, 635.6), (692.2, 634.4), (694.6, 631.4), (696.2, 627)),
        (1.2, 0.35, (641, 372.5), (655, 380), (667, 391)),
    ),
    "front": (
        (1.3, 0.60, (15.6, 279), (13.2, 288), (12.2, 298), (13, 309), (14.4, 319)),
        (1.5, 0.70, (13.6, 454.6), (19.4, 461), (24.6, 468.6), (25.8, 476), (24.6, 484), (21.4, 493), (17, 502)),  # breast
        (1.6, 0.75, (45, 466), (39.4, 476), (32.4, 484.4), (25.6, 489.6), (21.6, 493.4)),  # upper arm
        (1.5, 0.60, (17, 378), (14.4, 390), (11, 403), (8, 414), (5, 425)),
        (1.3, 0.45, (30, 391), (26, 400), (21.6, 409)),
        (1.2, 0.50, (-1, 442), (0, 460), (0, 480), (-1, 500)),
        (1.4, 0.65, (27.4, 480), (33, 487), (38, 499), (37.6, 512)),
        (1.2, 0.60, (23.6, 555), (28.6, 552.6), (34, 555)),
        (1.2, 0.60, (24, 573), (28.8, 575.6), (33.6, 573)),
        (1.3, 0.80, (20.4, 630.6), (22.0, 634.6), (22.8, 639.6)),
        (1.3, 0.80, (31.8, 631.4), (30.4, 635.4), (29.8, 640)),
    ),
    "back": (
        (1.7, 0.75, (42, 429), (40.2, 443), (40.8, 457), (45.6, 473)),
        (1.6, 0.90, (-1, 398), (0, 430), (0, 460), (-1, 486)),
        (1.5, 0.70, (17, 486), (26, 492.6), (37, 495), (47, 491)),
        (1.4, 0.75, (32.6, 510), (32, 524), (30.6, 537)),
        (1.4, 0.70, (24.6, 548), (32.4, 545), (40, 548)),
        (1.1, 0.55, (28.6, 582), (29.4, 604), (30.6, 622)),
        (1.1, 0.55, (36.4, 582), (35.8, 604), (35.4, 622)),
        (1.2, 0.85, (26.8, 634), (27.8, 639), (30.2, 643.4), (33.6, 645.6), (37.0, 643.4), (39.6, 639), (40.8, 634)),
    ),
}
SHADE = {  # strength, softness, outline
    "side": (
        # belly, and the hollow under the upper arm
        (0.62, 0.9, (485, 502), (488, 488), (505, 481.6), (525, 480), (545, 476), (563, 469), (576, 459.5), (586, 453.4), (593, 458), (598, 464), (602, 472), (590, 484), (566, 494), (540, 501), (510, 503)),
        (0.62, 0.8, (446, 467), (452, 474.4), (461, 479), (471, 479.6), (479.6, 473), (483.4, 461), (485.8, 468), (483.4, 482), (479.8, 492), (475, 498.6), (467, 495), (458, 488.8), (449.6, 480.8), (444, 474)),
        # where shoulder, breast and upper arm meet, and the groove along the breast
        (0.50, 1.1, (430, 460.6), (437.6, 463.6), (444.6, 456), (453, 450), (449.4, 457.6), (446.2, 466), (444.4, 472.6), (440.4, 477), (437.6, 483.6), (434.2, 480), (433.6, 470)),
        (0.46, 0.9, (402, 432), (411, 438), (414.6, 452), (419.4, 465.6), (428, 478.6), (439, 489), (439, 503), (420, 496), (402, 464)),
        # throat, foot of the neck, two short strokes above the breastplate
        (0.50, 1.2, (381, 334), (389, 331), (395, 340), (400, 354), (404, 369), (408.4, 387), (411, 398), (409, 414), (404, 428), (396, 428), (390, 384), (381, 346)),
        (0.52, 0.8, (409.6, 393), (415, 397.6), (424.4, 397.4), (420, 407), (413.6, 420), (406, 430), (404, 414)),
        (0.44, 0.8, (433, 399.4), (440.4, 392), (449.4, 387.4), (442.6, 393.8), (436, 399.4)),
        (0.38, 0.8, (461.6, 381), (467.6, 377.4), (474, 375.2), (468, 380.2)),
        # groove behind the thigh, and the buttock behind it
        (0.62, 0.8, (677.8, 416), (680.4, 430), (677.8, 444), (671.4, 457), (663, 468), (653.4, 478), (658.4, 468.4), (666.8, 455), (672.8, 440), (675.4, 428)),
        (0.50, 1.4, (684, 436), (692, 438), (690, 456), (684, 472), (678.6, 490), (674, 502), (662, 497.4), (650, 491.6), (660, 490.4), (667, 482), (671, 470), (677.4, 456)),
        # flank, front of the stifle, under the jaw
        (0.46, 1.0, (589, 452.6), (598, 445), (604.8, 447), (608.6, 457), (615, 477), (604, 471.4), (597, 464)),
        (0.40, 0.9, (613.6, 477.6), (622, 478), (629, 483), (631.6, 488.6), (624, 487), (617.6, 483)),
        (0.55, 0.8, (353, 322), (358, 329), (368, 333), (377.6, 332), (384, 323.6), (388.4, 312), (392.4, 319), (389.6, 332), (380, 339), (364, 339), (350, 346), (346, 340)),
        # forearm, gaskin, hock and cannons
        (0.45, 1.0, (465.6, 499), (479, 498), (476, 520), (474.6, 541), (468, 541), (466.6, 520)),
        (0.42, 1.1, (627, 495), (636, 501), (648, 516), (660, 534), (668, 553), (660, 549), (642, 520)),
        (0.45, 0.9, (683, 540), (695, 545), (695.6, 562), (688, 557)),
        (0.40, 0.9, (466.4, 586), (474, 582), (476, 624), (472.6, 626), (469, 624)),
        (0.40, 0.9, (688.4, 580), (697, 578), (699, 622), (694.6, 626), (691, 622)),
        # hollow of the pastern, below the ball of the fetlock
        (0.80, 0.9, (461.4, 635.2), (464.6, 638), (468, 638), (471.4, 635.4), (474.4, 630.6), (477, 632), (474, 638), (470, 642.6), (467.6, 648), (465.6, 651), (464, 647), (463.4, 642), (462.2, 638)),
        (0.80, 0.9, (685.4, 634.4), (688.4, 636.4), (691.6, 636), (694.8, 633), (697.2, 628.6), (699.6, 630), (697, 636), (693.4, 641), (691.4, 646.4), (689.6, 649), (688, 645), (687.2, 640)),
        # behind the elbow, and the hollow above the eye
        (0.48, 0.9, (483, 440), (489, 452), (493.6, 466), (499, 476), (498, 498), (484, 500), (482.6, 482), (486, 470), (485.8, 460)),
        (0.55, 0.9, (356, 284.6), (363, 280.6), (371, 279.6), (369, 284.4), (362, 288.4)),
    ),
    "front": (
        (0.62, 0.9, (-3, 478), (3.6, 479.6), (10.6, 486.4), (20.6, 489.6), (26, 487), (31, 492), (30, 503), (20, 510), (-3, 508)),
        (0.60, 1.0, (-3, 336), (15.6, 338), (18, 360), (14, 377), (9, 389), (3.4, 398), (-3, 399.4)),
        (0.40, 0.9, (44, 440), (58, 440), (56, 486), (48, 492), (46, 470)),
    ),
    "back": (
        (0.55, 1.0, (-3, 392), (11, 400), (17, 428), (20, 458), (24, 484), (14, 506), (-3, 506)),
        (0.45, 1.2, (54, 436), (66, 436), (64, 472), (56, 496), (47, 494), (53, 472)),
        (0.45, 0.9, (22, 500), (28, 504), (29, 526), (25, 545), (19, 540)),
        (0.80, 0.9, (27.6, 641), (30.2, 645), (33.6, 647.2), (37, 645), (39.8, 641), (40.6, 646), (38.6, 651), (36.4, 656), (31.4, 656), (29, 651), (26.8, 646)),
    ),
}
LIGHT = {  # long soft streaks along the muscles
    "side": (
        # croup: a band from the hip over the haunch and down along the tail, and one beside the hollow of the hip
        (0.78, 1.5, (600, 385.6), (612, 383), (626, 383.6), (640, 388.4), (652, 395.6), (663, 402), (674, 404), (681, 409), (684.4, 421), (683.4, 438), (680.6, 440), (679.2, 426), (675.4, 415.4), (670, 411.8), (664, 415.4), (656, 409.4), (644, 401.6), (631, 395), (617, 391), (607, 389.4)),
        (0.60, 1.4, (609.6, 391.4), (614.8, 392), (618, 399.6), (616.6, 410), (613.6, 422), (610.6, 433), (610.4, 418), (612, 405)),
        # thigh and gaskin
        (0.62, 2.6, (630, 417), (636, 423), (644, 435), (649.4, 448), (647, 460), (641, 456), (637, 444), (632, 431)),
        (0.78, 1.7, (636, 499.6), (647, 500.6), (660, 502), (667.6, 508.6), (669.6, 520), (665, 531), (656.6, 526), (648, 515.6), (640, 507)),
        (0.45, 1.0, (671.4, 463), (674.4, 461.6), (672.4, 474), (668, 486.6), (665.4, 488.4), (668.6, 476)),
        # shoulder: three streaks that run with the blade
        (0.70, 1.3, (421, 446.4), (421.6, 436), (429, 429.4), (437, 420.4), (446, 413.4), (444.8, 423.4), (437.8, 436.4), (430.8, 444)),
        (0.58, 1.9, (440.6, 437.4), (448.6, 424.4), (458.6, 413.4), (470, 408.6), (476.4, 411.6), (471.4, 422.4), (461.6, 428.6), (452.4, 438.6), (445.4, 444.6)),
        (0.50, 0.9, (456.4, 448), (460.4, 439), (465.8, 434.4), (463.6, 443.2), (459.4, 448.6)),
        (0.45, 1.2, (416, 443), (421.4, 452), (427.6, 464), (433.4, 474), (434, 480.4), (427, 474), (420, 463), (415.4, 452)),
        # forearm
        (0.75, 1.2, (440.8, 487), (445, 480), (450, 481.4), (452.8, 492), (452.2, 508), (449.2, 521), (445.8, 508), (442.4, 498)),
        (0.35, 1.0, (468.4, 503.6), (472.4, 507.6), (473.4, 528), (471.8, 543), (469.2, 528)),
        # neck, behind the jaw, along the bone of the face, under the eye
        (0.55, 2.0, (411.6, 334), (420, 337), (426, 352), (429.4, 372), (428.6, 387), (422.4, 386), (418.6, 370), (414.6, 351)),
        (0.60, 1.1, (381, 264), (388, 262), (392.4, 272), (393.6, 283), (388, 285), (383.4, 276)),
        (0.60, 1.0, (327, 298), (333.6, 293), (331, 307), (322, 323), (314.4, 334), (311.6, 332), (318.6, 316)),
        (0.50, 1.2, (350.6, 301.6), (354.6, 304.6), (351, 312.6), (345, 318), (341, 314.6), (345.4, 307)),
        (0.55, 2.4, (358, 306), (366, 299), (375, 301), (379, 309), (374, 316), (365, 316)),
        # belly and fold of the flank, point of the hock, cannons
        (0.55, 0.9, (570, 438), (577, 442), (591, 456), (587, 458.6), (574, 447)),
        (0.80, 0.7, (596.4, 462.8), (602, 461.2), (608, 465.8), (613.2, 473.8), (609, 473.2), (603, 467.6)),
        (0.50, 0.7, (684, 540.4), (689, 543), (691.8, 549), (687, 549.8)),
        (0.45, 0.9, (454, 582), (459, 584), (460.4, 606), (460, 624), (457, 612)),
        (0.45, 0.9, (679.6, 584), (684, 586), (684.6, 606), (683, 624), (680.4, 610)),
    ),
    "front": (
        (0.60, 1.2, (6.4, 462), (10.4, 459.6), (14.4, 464), (14.6, 471), (11, 474), (7.6, 469.6)),  # breast
        (0.58, 1.6, (37, 423), (39.4, 432), (35.4, 444.6), (30, 453), (25.8, 446.6), (28.8, 435.6)),
        (0.50, 1.4, (22, 377), (19.4, 391), (18.8, 404), (22.8, 406.6), (25.2, 394), (25.6, 381)),  # neck
        (0.60, 1.1, (39, 489), (35, 493.6), (33.4, 508), (34.4, 526), (38, 520), (40, 503)),
        (0.45, 0.9, (26, 584), (31, 584), (31, 626), (27, 626)),
    ),
    "back": (
        (0.72, 1.6, (19, 400.6), (28, 397.4), (38, 402.6), (48, 400), (56.4, 405), (55.4, 417.4), (48, 418.4), (42, 411.6), (34, 416.4), (24, 412.4)),
        (0.60, 1.2, (35, 500), (42, 502), (43.4, 524), (39.6, 553), (35.4, 540), (34, 516)),
        (0.45, 0.9, (30.6, 584), (35, 584), (34.6, 622), (31.4, 622)),
    ),
}

HIP = (0.46, 1.6, (597, 392), (601, 386.6), (607, 388), (610.4, 396), (609.6, 405), (605.4, 411), (602.4, 404), (601.4, 396))  # hollow ahead of the hip, horse only
BLAZE = ((-3, 262), (4, 264), (9, 275), (12.6, 286), (12.6, 297), (10, 309), (7.6, 321), (6, 333), (3.6, 343), (0, 347), (-3, 347))  # of the pony, front view of the head
STAR = ((-3, 271), (3, 272), (8.8, 279), (9.4, 282), (8.0, 286.5), (5.2, 291), (2.9, 295.5), (1.5, 300), (0, 304), (-3, 304))  # of the horse, below its diadem
CHIN = ((337.6, 341), (336.7, 342.6), (334.3, 347.2), (331.7, 351.4), (327.5, 357.3), (323.3, 361.9), (319, 365.2), (314, 367), (318, 374), (332, 372), (342, 360), (343, 346))
CREAM = (  # throat, breast below the medallion and belly of the kirin, side view
    ((380, 334), (392, 334), (404, 348), (411, 362), (416, 378), (419, 392), (417, 402), (400, 404), (384, 384), (376, 350)),
    ((400, 468), (409, 464), (417, 470), (427, 480), (437, 491), (440, 506), (396, 506), (398, 474)),
    ((474, 486), (486, 485), (500, 487), (516, 488.4), (534, 487.6), (550, 485), (562, 481.6), (574, 477.6), (584, 474), (593, 472), (602, 474), (607, 483), (604, 512), (472, 512)),
)
SCALES = (  # fields of drawn scales of the kirin, in pixels of its own sheet: the line along their middle, half width of the field,
    # half width and length of a scale, strength of the light faces and of the dark lines
    (((378, 291), (387, 308), (397, 325), (407, 342), (418, 357), (430, 369), (446, 377)), 12.5, 3.5, 8.2, 1.0, 0.50),
    (((456, 384), (443, 394), (431, 404), (419, 415)), 7.5, 3.0, 6.4, 0.85, 0.45),
    (((443, 426), (443, 447), (446, 468)), 13.0, 4.2, 8.0, 0.60, 0.95),
    (((431, 491), (434, 507), (437, 524)), 5.5, 2.7, 6.8, 0.90, 0.70),
    (((580, 371), (596, 378), (611, 386), (628, 396)), 10.5, 3.5, 8.6, 1.0, 0.50),
    (((604, 448), (605, 463), (607, 479)), 12.5, 4.2, 7.8, 0.14, 1.0),
    (((620, 500), (623, 510), (626, 520)), 8.5, 3.3, 6.4, 0.62, 0.90),
    (((560, 443), (559, 452), (557, 461)), 14.0, 4.2, 7.2, 0.10, 0.70),
)
SCALED = (370, 283, 645, 531)  # the part of that sheet with scales


def draw(kind, fine=1.0):
    """The three views of one kind of brush work: ink lines, their width times `fine`, shade or light."""
    out = {}
    for view, box in (("side", SIDE), ("front", FRONT), ("back", BACK)):
        c = Canvas(*box)
        for item in {"ink": INK, "shade": SHADE, "light": LIGHT}[kind][view]:
            if kind == "ink":
                c.line(item[0] * fine, item[1], *item[2:])
            else:
                c.area(item[0], item[1], *item[2:])
        out[view] = c
    return out


def scales():
    """Fields of rounded scales that lie over each other like tiles: their light faces and the dark lines of their ends."""
    rng, faces, lines = np.random.default_rng(17), Canvas(*SCALED), Canvas(*SCALED)
    y, x = (np.mgrid[0 : faces.size[1], 0 : faces.size[0]] + 0.5) / Canvas.RES
    x, y = x + SCALED[0], y + SCALED[1]
    for path, wide, half, length, light, dark in SCALES:
        way = spline(path)
        along = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(way, axis=0), axis=1))]
        rows, side = int(along[-1] / (0.86 * length)), int(wide / half / 2) + 2
        for j in range(rows + 1, -2, -1):  # from the last row back: every row lies on the one after it
            at = along[-1] * j / rows
            on = np.clip(at, 0.0, along[-1])
            mid, before, after = (np.array([np.interp(on + d, along, way[:, i]) for i in (0, 1)]) for d in (0.0, -3.0, 3.0))
            down = (after - before) / np.linalg.norm(after - before)
            mid = mid + down * (at - on)
            over = np.array([down[1], -down[0]])
            for i in range(-side, side + 1):
                off = (2 * i + j % 2) * half
                m = mid + over * off + rng.uniform(-0.35, 0.35, 2)
                share = float(smooth(1.10, 0.70, abs(off) / wide + rng.uniform(-0.14, 0.14)) * smooth(-0.10, 0.12, at / along[-1]) * smooth(1.10, 0.88, at / along[-1]))
                if share < 0.05:
                    continue
                shine = light * share * rng.uniform(0.62, 1.0)  # not all of them alike
                r = int((half + length + 3.0) * Canvas.RES)
                px, py = (int((q - o) * Canvas.RES) for q, o in zip(m, SCALED[:2]))
                box = (slice(max(0, py - r), max(0, py + r)), slice(max(0, px - r), max(0, px + r)))
                dx, dy = x[box] - m[0], y[box] - m[1]
                p, q = (dx * over[0] + dy * over[1]) / (half * rng.uniform(0.95, 1.05)), (dx * down[0] + dy * down[1]) / (0.62 * length)
                edge = np.maximum(np.hypot(p, np.clip(q, 0.0, None)), 1e-6)  # 1 on the outline
                gap = (edge - 1.0) * half  # pixels outside the outline
                inside = smooth(0.35, -0.35, gap) * smooth(-1.3, -0.3, q)  # the row above lies over it, and the first row fades out
                below = smooth(0.0, 0.35, q)  # only the free end has a line
                f, l = faces.a[box], lines.a[box]
                line = below * np.exp(-(((gap + 0.1) / 0.62) ** 2)) * dark * share
                cast = below * smooth(1.7, 0.0, gap) * (gap > 0) * 0.35 * dark * share
                f[:] = f * (1.0 - inside) + inside * shine * (0.60 + 0.40 * smooth(-0.9, 0.7, q)) * smooth(-0.15, -1.0, gap)
                l[:] = np.maximum(l * (1.0 - inside), np.maximum(line, cast))
    return faces, lines


# --------------------------------------------------------------------------------------------------
# Texels
# --------------------------------------------------------------------------------------------------


class Texels:
    """All texels of the right half that lie on the skin, with interpolated values of the corners."""

    def __init__(self, uv):
        n = SIZE // 2
        self.face, self.bary = np.full((SIZE, n), -1), np.zeros((SIZE, n, 3))
        for i, tri in enumerate(uv * SIZE):
            lo = np.maximum(np.floor(tri.min(0) - 1.0).astype(int), 0)
            hi = np.minimum(np.ceil(tri.max(0) + 1.0).astype(int), (n, SIZE))
            if (hi <= lo).any():
                continue
            x, y = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
            a, b, c = tri
            det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(det) < 1e-9:
                continue
            w1 = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det
            w2 = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
            w0 = 1 - w1 - w2
            inside = np.minimum(np.minimum(w0, w1), w2) >= -1e-6
            sub, bs = self.face[lo[1] : hi[1], lo[0] : hi[0]], self.bary[lo[1] : hi[1], lo[0] : hi[0]]
            sub[inside] = i
            bs[inside] = np.stack([w0, w1, w2], -1)[inside]
        self.mask = self.face >= 0
        self.f, self.b = self.face[self.mask], self.bary[self.mask]

    def lerp(self, corner_values):
        """Corner values (faces, 3, ...) at every texel."""
        v = corner_values[self.f]
        return (v * self.b.reshape(self.b.shape + (1,) * (v.ndim - 2))).sum(1)

    def picture(self, channels):
        """Full RGBA picture: right half as computed, borders grown outward, left half mirrored."""
        n = SIZE // 2
        a = np.zeros((SIZE, n, len(channels)), np.float32)
        a[self.mask] = np.stack(channels, -1)
        a = grow(a, self.mask)
        a = np.concatenate([a, a[:, ::-1]], 1)[::-1]  # v runs up, rows run down
        return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)


def grow(a, have):
    """Fills the texels outside of `have` with the average of their surroundings, from coarser and coarser copies."""
    if have.all():
        return a
    if min(have.shape) < 2:
        return np.where(have[..., None], a, a[have].mean(0) if have.any() else 0.0)
    h, w = have.shape
    s = (a * have[..., None]).reshape(h // 2, 2, w // 2, 2, -1).sum((1, 3))
    c = have.reshape(h // 2, 2, w // 2, 2).sum((1, 3))
    low = grow(s / np.maximum(c, 1)[..., None], c > 0)
    return np.where(have[..., None], a, low.repeat(2, 0).repeat(2, 1))


def occlusion(tx, pos, nrm, solid, reach):
    """Ambient occlusion on a coarse grid of texels, spread smoothly over the rest."""
    tree = BVHTree.FromPolygons([Vector(q) for q in solid[0]], solid[1])
    step = 14
    ys, xs = np.nonzero(tx.mask)
    pick = np.flatnonzero((ys % step == step // 2) & (xs % step == step // 2))
    k = 40
    i = np.arange(k) + 0.5
    z, a = np.sqrt(1 - i / k), i * math.pi * (3 - math.sqrt(5))
    rays = np.stack([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z], 1)
    val = np.zeros(len(pick))
    for m, j in enumerate(pick):
        n = nrm[j]
        h = np.array([1.0, 0, 0]) if abs(n[0]) < 0.7 else np.array([0, 1.0, 0])
        u = np.cross(n, h)
        u /= np.linalg.norm(u)
        v = np.cross(n, u)
        o, dirs, s = Vector(pos[j] + n * 0.006), rays @ np.stack([u, v, n]), 0.0
        for d in dirs:
            hit = tree.ray_cast(o, Vector(d), reach)
            if hit[0] is not None:
                s += 1.0 - (hit[3] / reach) ** 0.7
        val[m] = 1.0 - s / k
    n = SIZE // 2
    num, den = np.zeros((SIZE, n)), np.zeros((SIZE, n))
    num[ys[pick], xs[pick]], den[ys[pick], xs[pick]] = val, 1.0
    r = np.exp(-0.5 * (np.arange(-28, 29) / 9.2) ** 2)
    for axis in (0, 1):
        num = np.apply_along_axis(lambda q: np.convolve(q, r, "same"), axis, num)
        den = np.apply_along_axis(lambda q: np.convolve(q, r, "same"), axis, den)
    ok = den > 1e-6
    full = np.where(ok, num / np.maximum(den, 1e-9), 1.0)
    return full[tx.mask]


# --------------------------------------------------------------------------------------------------
# One mount
# --------------------------------------------------------------------------------------------------


def edge_distance(points, co, faces, part, a, b):
    """Distance of every point to the edges where the regions `a` and `b` meet."""
    seen = {}
    for f, p in zip(faces, part):
        for i, j in zip(f, f[1:] + f[:1]):
            seen.setdefault(frozenset((i, j)), set()).add(p)
    best = np.full(len(points), 9.0)
    for e, names in seen.items():
        if names == {a, b}:
            p, q = (co[v] for v in e)
            s = np.clip((points - p) @ (q - p) / max(1e-12, float((q - p) @ (q - p))), 0.0, 1.0)
            best = np.minimum(best, np.linalg.norm(points - p - s[:, None] * (q - p), axis=1))
    return best


def paint(mount_id, t, paper, uv, part, body_path, ilm_path):
    """Writes both pictures of one mount. `t` is its template, `paper` the horse's with the pixels of sheet 6."""
    tx = Texels(uv)
    faces = np.array(paper.faces)
    px = paper.pixel(np.array(paper.co))
    head = np.array([p in ("head", "ear", "ear_in", "mouth", "pit") for p in part])
    hx, hy, hw = t.head.pixel(np.array(t.co))
    px2 = np.stack([hx, hy, hw], 1)
    corner = np.where(head[:, None, None], px2[faces], px[faces])
    sx, sy, w = tx.lerp(corner).T
    co = np.array(t.co)
    nv = np.zeros_like(co)
    p = co[faces]
    fn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    for k in range(3):
        np.add.at(nv, faces[:, k], fn)
    mid = np.abs(co[:, 0]) < 1e-9
    nv[mid, 0] = 0.0
    nv /= np.linalg.norm(nv, axis=1, keepdims=True) + 1e-12
    pos, nrm = tx.lerp(co[faces]), tx.lerp(nv[faces])
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    region = np.array(part)[tx.f]
    is_head, is_trunk = np.isin(region, ("head",)), region == "trunk"
    leg = np.isin(region, ("leg_f", "leg_r"))
    skin = is_head | is_trunk | leg

    side = smooth(0.28, 0.58, np.abs(nrm[:, 0]))
    ahead, behind = smooth(0.42, 0.72, nrm[:, 1]), smooth(0.42, 0.72, -nrm[:, 1])
    inner = nrm[:, 0] < 0

    def views(kind):
        c = draw(kind, 0.75 if mount_id == "mount_horse" else 1.0)
        a = c["side"].at(sx, sy) * (smooth(0.44, 0.70, np.abs(nrm[:, 0])) if kind == "ink" else side) * np.where(inner & leg, 0.6, 1.0)
        seen = ahead * (sx < 480) * (1.0 if kind == "ink" else 1.0 - is_head)  # shade and light of the front view lie on neck and chest, behind the head
        return np.maximum(np.maximum(a, c["front"].at(np.abs(w), sy) * seen), c["back"].at(np.abs(w), sy) * behind * (sx > 560)) * skin

    ink, shade, light = views("ink"), views("shade"), views("light")
    if mount_id == "mount_horse":
        hip = Canvas(*SIDE)
        hip.area(*HIP)
        shade = np.maximum(shade, hip.at(sx, sy) * side * is_trunk)
    # the inner side of the legs and the groin are one flat tone darker, as on all three sheets (low red in the ILM picture)
    groin = is_trunk * smooth(602.0, 608.0, sx) * smooth(30.0, 18.0, np.abs(w)) * smooth(0.10, 0.35, -nrm[:, 2])
    # and so are the buttocks beside the tail: there the far leg shows its back while the near one swings forward
    half = np.interp(sy, (396.0, 408.0, 428.0, 452.0, 480.0), (0.0, 9.0, 18.0, 24.0, 28.0))
    cleft = (leg | is_trunk) * (sx > 600) * smooth(5.0, -5.0, np.abs(w) - half) * smooth(0.45, 0.80, -nrm[:, 1]) * smooth(396.0, 408.0, sy)
    within = np.maximum.reduce([smooth(0.06, -0.26, nrm[:, 0]) * (leg | (is_trunk & (sx > 600))), groin, cleft])
    # lips: dark line on both sides of the gap
    lip = Canvas(*SIDE)
    lip.line(3.4, 1.0, *(t.head.lip(*q) for q in ((337.6, 340.0), (336.7, 341.6), (334.3, 346.2), (331.7, 350.4), (327.5, 356.3), (323.3, 360.9), (319, 364.2), (314, 365.8), (309, 366.2), (304, 366))), blur=0.5)
    lips = lip.at(sx, sy) * is_head
    ink = np.maximum(ink, lips)
    chin = Canvas(*SIDE)
    chin.area({"mount_horse": 0.8, "mount_unicorn": 0.55}.get(mount_id, 0.0), 1.2, *(t.head.lip(*q) for q in CHIN))
    shade = np.maximum(shade, chin.at(sx, sy) * is_head)  # the lower lip lies in the shade of the upper one
    # skin around the eye: a soft dark rim, the fold of the lid above it and the tear line toward the nose
    ex, ey = t.head.look["at"]
    rim = np.array(t.head.look["rim"]) + (ex, ey)
    lids = Canvas(*SIDE)
    lids.area(1.0, 1.1, *[(ex + 1.12 * (x - ex), ey + 1.14 * (y - ey)) for x, y in rim])
    shade = np.maximum(shade, 0.62 * lids.at(sx, sy) * is_head)
    fold = Canvas(*SIDE)
    top = [tuple(rim[i]) for i in (1, 2, 3, 4, 5)]
    fold.line(1.1, 0.75, *[(x + 0.10 * (x - ex), y - d) for (x, y), d in zip(top, (0.6, 2.2, 2.7, 2.6, 2.2))], (rim[6][0] + 1.5, rim[6][1] - 2.6))
    fold.line(1.0, 0.70, tuple(rim[0]), (rim[0][0] - 1.8, rim[0][1] + 2.2), (rim[0][0] - 2.6, rim[0][1] + 5.0))
    ink = np.maximum(ink, fold.at(sx, sy) * is_head)
    ink = np.maximum(ink, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))

    hollow = np.zeros_like(sx)
    inside = region == "ear_in"
    tip = co[t.ear_tip]
    gap = edge_distance(pos[inside], co, t.faces, part, "ear", "ear_in") / t.head.s / 0.00473
    along = np.linalg.norm(pos[inside] - tip, axis=1) / t.head.s / 0.00473
    fringe = 0.32 * np.abs(np.sin(0.55 * along + 0.4)) + 0.20 * np.abs(np.sin(1.27 * along))  # short hair at its edge
    foot = along / np.linalg.norm(np.subtract(t.spec["ear"]["tip"], t.spec["ear"]["base"]))  # the coat closes over it where the ear grows out
    hollow[inside] = smooth(1.0, 2.4, gap - fringe) * smooth(2.0, 9.0, along) * smooth(0.96, 0.80, foot)
    ink[inside] = np.maximum(ink[inside], 0.8 * smooth(0.9, 0.0, np.abs(gap - fringe - 1.6)))

    # nostrils: a dark comma, a raised light rim, and the fold behind it
    centre, up, back, out, unit = t.head.nose
    rel = (pos - centre) / unit
    a, b, c = rel @ up, rel @ back, rel @ out
    r = np.hypot(a / 6.1, (b - 0.012 * a * a) / 3.7)
    near = is_head * smooth(-5.0, -2.5, c)
    nostril = near * smooth(1.08, 0.94, r)
    pale = near * smooth(1.10, 1.22, r) * smooth(1.66, 1.34, r)
    light = np.maximum(light, (0.45 if mount_id == "mount_horse" else 0.85) * pale)
    ink = np.maximum(ink * (1.0 - near * smooth(1.7, 1.4, r)), nostril)
    shade = np.maximum(shade * (1.0 - near * smooth(1.7, 1.4, r)), 0.42 * near * smooth(1.45, 1.62, r) * smooth(2.1, 1.7, r) * (b > 0))

    # where the horn or an antler leaves the skin: a drawn line around its foot and a soft shade beside it
    rooted = np.zeros((2, len(sx)))
    for a, b, ra, rb in t.roots:
        way = b - a
        s = np.clip((pos - a) @ way / (way @ way), 0.0, 1.0)
        off = (np.linalg.norm(pos - (a + s[:, None] * way), axis=1) - ra - (rb - ra) * s) / t.k
        rooted = np.maximum(rooted, np.stack([smooth(1.3, 0.5, off), smooth(6.0, 0.8, off)]) * is_head)
    ink, shade = np.maximum(ink, 0.85 * rooted[0]), np.maximum(shade, 0.42 * rooted[1])
    # and where the ear grows out of it, on both sides of the line
    foot = np.zeros((2, len(sx)))
    ears = np.isin(region, ("ear", "ear_in"))
    for own, other in ((ears, ("head", "trunk")), (is_head | is_trunk, ("ear", "ear_in"))):
        near = np.flatnonzero(own & (np.linalg.norm(pos - t.head.p(*t.spec["ear"]["base"]), axis=1) < 26.0 * t.k))
        tree = BVHTree.FromPolygons([Vector(q) for q in t.co], [f for f, p in zip(t.faces, part) if p in other])
        off = np.array([tree.find_nearest(Vector(q))[3] for q in pos[near]]) / t.k
        foot[:, near] = smooth(1.0, 0.3, off), smooth(5.0, 0.5, off)
    ink, shade = np.maximum(ink, 0.6 * foot[0]), np.maximum(shade, 0.35 * foot[1])

    # brush strokes at the edge of the stockings: one long tongue, at the fore leg in front and at the hind leg behind, and small ones
    turn = np.arctan2(nrm[:, 0], nrm[:, 1])
    tongue = 0.5 + 0.5 * np.cos(turn - np.where(region == "leg_f", 0.5, 2.5))
    tufts = 4.0 - 11.0 * tongue ** 2.5 - 2.6 * np.sin(5.0 * turn + 0.8) - 1.5 * np.abs(np.sin(8.5 * turn + 0.4)) - 0.8 * np.abs(np.sin(21.0 * turn))
    ground = np.where(leg, 667.0 - sy, 400.0)

    muzzle, belly, trim = np.zeros_like(sx), np.zeros_like(sx), np.zeros_like(sx)
    lower = leg * smooth(488.0, 556.0, sy)  # the coat gets darker toward knee and hock
    snout = (sy - 334.0) + 0.18 * (318.0 - sx)
    cut = {"mount_pony": 0.6656, "mount_horse": 0.6304, "mount_unicorn": 0.7008, "mount_kirin": 0.6832}[mount_id]  # 1 - 0.88 x default stocking height
    edge = {"mount_pony": 80.0, "mount_horse": 76.0, "mount_unicorn": 104.0, "mount_kirin": 75.0}[mount_id]
    soft = {"mount_pony": 14.0, "mount_horse": 2.6, "mount_unicorn": 16.0, "mount_kirin": 13.0}[mount_id]
    above = ground - edge - {"mount_horse": 1.0, "mount_kirin": 0.20}.get(mount_id, 0.0) * tufts
    slope = np.where(np.abs(above) < soft, above / soft * 0.034, np.sign(above) * (0.034 + (np.abs(above) - soft) * 0.0045))
    socks = np.clip(cut - slope, 0.02, 1.0) * leg

    if mount_id == "mount_horse":
        muzzle = 0.92 * smooth(-4.0, 12.0, snout) * is_head
        dark = np.maximum(smooth(538.0, 574.0, sy) * leg, 0.42 * lower)
        trim = np.maximum(dark, 0.62 * ink * skin)
        trim = np.maximum(trim, 0.86 * hollow)
        trim = np.maximum(trim, 0.7 * (region == "ear") * smooth(240.0, 226.0, sy))
        trim = np.maximum(trim, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))
        belly = 0.55 * smooth(470.0, 500.0, sy) * smooth(0.55, 0.15, nrm[:, 0]) * is_trunk
        star = Canvas(*FRONT)
        star.area(1.0, 1.3, *STAR)
        star.line(3.4, 0.46, (0, 297), (0, 304), (0, 312), (0, 320), blur=0.5)
        star.area(0.42, 0.8, (-3, 323), (2.8, 324), (1.5, 330), (0, 337), (-3, 337))
        inside = star.at(np.abs(w), sy) * is_head * smooth(0.0, 0.12, nrm[:, 1]) * (sx < 356)
        socks = np.maximum(socks, np.where(inside > 0.02, cut - 0.034 + 0.068 * inside, 0.0))  # soft edges: half white where the picture is half full
        shade, ink = shade * (1 - 0.35 * inside), ink * (1 - inside * 0.6)
    elif mount_id == "mount_pony":
        muzzle = 0.95 * smooth(-8.0, 13.0, snout) * is_head
        knee = smooth(540.0, 566.0, sy) * smooth(592.0, 574.0, sy) * leg  # golden shade on knees and hocks, under the belly and in the hollows
        belly = np.maximum.reduce([0.70 * smooth(474.0, 500.0, sy) * is_trunk, 0.85 * np.maximum(shade, 0.9 * within), 0.55 * knee])
        muzzle = np.maximum(muzzle, 0.85 * hollow)
        trim = np.maximum(0.34 * ink * skin, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))
        blaze = Canvas(*FRONT)
        blaze.area(1.0, 1.0, *BLAZE)
        inside = blaze.at(np.abs(w), sy) * is_head * smooth(0.0, 0.12, nrm[:, 1]) * (sx < 356)
        socks = np.maximum(np.minimum(socks, cut), inside)  # pale only by half, or to the full where the player sets the stockings higher
        muzzle, belly = muzzle * (1.0 - 0.55 * inside), belly * (1.0 - inside)
        shade, ink = shade * (1.0 - 0.35 * inside), ink * (1.0 - 0.6 * inside)
    elif mount_id == "mount_unicorn":
        muzzle = 0.95 * smooth(-20.0, 16.0, snout) * is_head
        muzzle = np.maximum(muzzle, 0.85 * hollow)
        below = smooth(478.0, 500.0, sy) * is_trunk * (1.0 - side * smooth(592.0, 606.0, sx))  # under the belly, not on the thigh
        belly = np.maximum(0.85 * np.maximum(below, np.maximum(shade, 0.8 * within)), 0.34 * lower)
        trim = np.maximum(0.34 * ink * skin, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))
    else:
        cream = Canvas(*SIDE)
        for poly in CREAM:
            cream.area(1.0, 1.0, *poly)
        brush = lambda v: 0.9 * np.abs(np.sin(0.42 * v + 0.6)) + 0.6 * np.abs(np.sin(1.13 * v)) - 0.8  # strokes at its edge
        belly = cream.at(sx + brush(sy), sy + brush(sx)) * (is_trunk | is_head)
        front = Canvas(*FRONT)
        front.area(1.0, 0.8, (-6, 330), (13, 334), (17, 360), (16, 384), (12, 402), (6, 416), (-1, 424), (-6, 422))
        front.area(1.0, 0.6, (-6, 471), (3, 469), (9, 465.5), (15, 465.5), (21, 469), (25.4, 476), (26.4, 484), (23.4, 493), (17, 500), (8, 505), (-6, 506))
        belly = np.maximum(belly, front.at(np.abs(w), sy) * ahead * is_trunk)
        belly = np.maximum(belly, smooth(0.62, 0.86, -nrm[:, 2]) * is_trunk * smooth(470.0, 486.0, sy)) * (1.0 - groin)
        brow = Canvas(*SIDE)
        brow.area(0.62, 1.1, (338.4, 288.4), (339.4, 283.4), (343.4, 280.0), (349.6, 278.8), (353.6, 280.0), (348.4, 281.8), (343.8, 284.8), (341.0, 289.0))
        brow.line(1.5, 0.40, (343.5, 300.4), (349.6, 300.6), (355.6, 297.6), (359.0, 293.6), blur=0.5)
        belly = np.maximum(belly, brow.at(sx, sy) * is_head * side)
        own = t.pixel(pos)
        sign = Canvas(*FRONT)  # golden point on the forehead, below the browband
        sign.area(1.0, 0.7, (-3, 303.0), (4, 302.5), (7.6, 304.0), (6.4, 308.5), (4.0, 313.6), (1.8, 318.6), (0.0, 322.6), (-1.8, 318.6))
        point = sign.at(np.abs(own[:, 2]), own[:, 1]) * is_head * ahead * (own[:, 0] < 350)
        belly = np.maximum(belly, point)
        socks = np.maximum(socks, (cut + 0.004) * smooth(0.3, 0.9, point))  # half cream, half gold
        # pale muzzle: it reaches up around the nostrils and ends at the ring of the bit
        flare = np.exp(-(np.linalg.norm(pos - centre, axis=1) / (8.5 * t.k)) ** 2)
        muzzle = 0.95 * smooth(-3.5, 5.0, own[:, 1] - 360.0 + 8.0 * flare) * smooth(329.0, 322.0, own[:, 0]) * is_head
        lower = lower * (1.0 - smooth(-2.0, 6.0, -above))  # the golden stockings stay bright
        plates, ends = (c.at(own[:, 0], own[:, 1]) * smooth(0.10, 0.40, np.abs(nrm[:, 0])) * (is_trunk | leg) * (1.0 - belly) for c in scales())
        belly, light = np.maximum(belly, 0.30 * plates), np.maximum(light, plates)
        shade = np.maximum(shade, np.maximum(ends, 0.40 * lower))
        belly = np.maximum(belly, hollow)
        under = belly * is_trunk * smooth(476.0, 492.0, sy) * smooth(440.0, 470.0, sx)  # the belly lies in the shade of the trunk
        trim = np.where(np.isin(region, ("mouth", "pit")), 1.0, np.maximum.reduce([0.62 * hollow, 0.40 * under, 0.5 * rooted[0]]))

    black = np.maximum(nostril, 0.85 * lips)  # the shader puts muzzle and belly over the dark colour
    trim = np.maximum(trim, smooth(0.0, 0.25, black))  # full where the muzzle fades, or the coat's colour would show between them
    muzzle, belly = muzzle * (1.0 - black) * (1.0 - (0.75 if mount_id == "mount_unicorn" else 0.0) * pale), belly * (1.0 - black)
    verts, polys = [], []
    for sgn in (1, -1):
        at = len(verts)
        verts += [q * (sgn, 1, 1) for q in co]
        polys += [tuple(at + v for v in f) for f in t.faces]
    for _, lf in t.hooves:
        for sgn in (1, -1):
            at = len(verts)
            verts += [q * (sgn, 1, 1) for q in lf.co]
            polys += [tuple(at + v for v in f) for f in lf.faces]
    ao = occlusion(tx, pos, nrm, (verts, polys), 0.55 * t.k / 0.00506)
    clear = 0.10 + (0.14 * side if mount_id == "mount_unicorn" else 0.0)  # small hollows on the outside would be brown spots on white
    ao = np.minimum(np.clip(clear + 1.02 * ao, 0.12, 1.0), 1.0 - 0.85 * within)
    ao = np.minimum(ao, 1.0 - 0.6 * rooted[1])
    if mount_id == "mount_kirin":
        ao = np.minimum(ao, 1.0 - 0.44 * lower)
    ao = np.minimum(ao, 1.0 - leg * smooth(588.0, 604.0, sy) * np.maximum(0.80 * ink, 0.95 * shade))  # on the pale stockings the drawing alone would be too faint
    ao = np.where(np.isin(region, ("mouth", "pit")), 0.2, np.where(region == "ear_in", np.minimum(ao, 0.62), ao))
    if mount_id == "mount_horse":  # nostrils and mouth line are drawn in black: 0 in the red channel, see `drawn_black` in anime_toon_uber.gdshader
        ao = np.minimum(ao, 1.0 - np.maximum.reduce([smooth(0.25, 0.75, nostril), smooth(0.62, 0.92, lips), np.isin(region, ("mouth", "pit"))]))

    klass = np.where((muzzle > 0.5) & (mount_id != "mount_unicorn"), 25 / 255, 56 / 255)  # on white the change of class shows as an edge
    lines = np.clip(np.maximum(ink, 0.0), 0, 1)
    dark = np.clip(np.maximum(lines, shade), 0, 1)
    write_png(body_path, tx.picture([belly, muzzle, socks, trim]))
    write_png(ilm_path, tx.picture([ao, 0.502 + 0.36 * light * (1 - lines), klass, dark]))


# --------------------------------------------------------------------------------------------------
# Hooves, horn and antlers: one picture that is multiplied with their colours, white where nothing is drawn
# --------------------------------------------------------------------------------------------------

HOOF, HORN = (0.02, 0.28), (0.37, 0.66)  # columns that run once around a hoof from its toe, and once around horn or antler
WALL = (0.2, 0.8)  # rows of a hoof from the ground up to the crown; those of horn and antler run from the foot (0.02) up to the tip (0.98)


def _put(img, columns, tone, ragged=0.02):
    """Lays `tone` over the columns of one part and a little beside them."""
    u = (np.arange(img.shape[1]) + 0.5) / img.shape[1]
    beside = np.maximum(smooth(0.0, ragged, columns[0] - 0.03 - u), smooth(0.0, ragged, u - columns[1] - 0.02))[None, :, None]
    img[:] = img * beside + tone * (1.0 - beside)


def _hoof(v, u):
    """Wall of a hoof: upright bands of light at the toe, darker toward the heel, a line under the crown."""
    a = np.abs((u - HOOF[0]) / (HOOF[1] - HOOF[0]) * 2.0 * math.pi)
    a = np.where(a > math.pi, a - 2.0 * math.pi, a)  # from the toe, positive on the outer side
    s = np.clip((v - WALL[0]) / (WALL[1] - WALL[0]), 0.0, 1.0)
    band = lambda at, half: np.exp(-(((a - at) / half) ** 4))
    tone = 0.86 + 0.14 * band(0.34, 0.17) + 0.07 * band(0.72, 0.07) + 0.09 * band(-0.30, 0.10) - 0.13 * smooth(1.0, 2.4, np.abs(a)) + 0.012 * np.sin(23.0 * a) * np.sin(7.0 * a + 1.0)
    tone = tone * (1.0 - 0.12 * smooth(0.16, 0.0, s)) * (1.0 - 0.60 * smooth(0.84, 0.89, s))
    return tone[..., None] * np.array((1.0, 1.0, 1.0))


def _thread(v, u):
    """Thread of the horn: two thin lines that wind up side by side, and soft light on every winding."""
    s, a = np.clip((v - 0.02) / 0.96, 0.0, 1.0), (u - HORN[0]) / (HORN[1] - HORN[0])
    high = 12.0 - 4.0 * s  # pixels of the sheet from line to line: 12 at the foot, 8 at the tip, on a length of 83
    f = (83.0 / 4.0 * np.log(12.0 / high) - 2.0 * a) % 1.0  # place on the winding, from the line below it to the line above it
    slope = 2.0 * high / (2 * math.pi * 7.5 * np.maximum(1.0 - s, 0.02) ** 0.82)
    off = np.minimum(f, 1.0 - f) * high / np.sqrt(1.0 + slope ** 2)  # pixels to the line
    fade = 1.0 - smooth(0.80, 0.96, s)
    low, mid, top = (np.array(c) for c in ((0.90, 0.83, 0.77), (0.97, 0.94, 0.90), (1.0, 1.0, 1.0)))
    x, y = smooth(0.0, 0.42, f)[..., None], smooth(0.40, 0.88, f)[..., None]
    tone = (low * (1 - x) + mid * x) * (1 - y) + top * y
    tone = tone * fade[..., None] + mid * (1 - fade[..., None])
    tone = tone * (1.0 - 0.12 * (1.0 - smooth(0.0, 0.12, s)))[..., None]
    ink = 0.85 * (1.0 - smooth(0.16, 0.50, off)) * fade
    return tone * (1 - ink[..., None]) + np.array((0.66, 0.52, 0.43)) * ink[..., None]


def _antler(v, u):
    """Bark of an antler: long dark grain lines that sway along it, a pale ridge beside them, a darker foot."""
    s, a = np.clip((v - 0.02) / 0.96, 0.0, 1.0), (u - HORN[0]) / (HORN[1] - HORN[0])
    dark, pale = np.zeros_like(s), np.zeros_like(s)
    for at, first, last, half, much in ((0.08, 0.05, 0.62, 0.030, 0.9), (0.27, 0.22, 0.88, 0.022, 0.7), (0.45, 0.06, 0.50, 0.026, 0.9), (0.60, 0.34, 0.96, 0.020, 0.6), (0.80, 0.08, 0.74, 0.028, 0.8), (0.94, 0.40, 0.90, 0.020, 0.6)):
        t = np.clip((s - first) / (last - first), 0.0, 1.0)
        d = (a - at - 0.035 * np.sin(7.0 * s + 9.0 * at) + 0.5) % 1.0 - 0.5
        wide = half * np.sin(math.pi * t) ** 0.6 + 1e-4
        dark = np.maximum(dark, much * (t > 0.0) * (t < 1.0) * smooth(1.35, 0.55, np.abs(d) / wide))
        pale = np.maximum(pale, much * np.sin(math.pi * t) * smooth(0.055, 0.0, np.abs(d - 0.055)))
    foot = smooth(0.075, 0.030, s)  # the ring where it leaves the skin
    tone = (0.86 + 0.06 * smooth(0.0, 0.8, s) + 0.10 * pale)[..., None] * (1.0 - np.maximum(0.42 * dark, 0.38 * foot)[..., None] * np.array((0.80, 1.0, 1.25)))
    return np.clip(tone, 0.0, 1.0)


def paint_accents(path, mount_id, size=1024):
    """Picture of hooves, horn and antlers of one mount."""
    v, u = (np.mgrid[0:size, 0:size] + 0.5) / size
    v, img = 1.0 - v, np.ones((size, size, 3))  # v runs up, rows run down
    _put(img, HOOF, _hoof(v, u))
    if mount_id in ("mount_unicorn", "mount_kirin"):
        _put(img, HORN, (_thread if mount_id == "mount_unicorn" else _antler)(v, u))
    write_png(path, (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))


# --------------------------------------------------------------------------------------------------


def skin_uv(shape, uv):
    """Gives the mirrored faces of `shape` their texture coordinates."""
    for (r, l), q in zip(shape.twins, uv):
        shape.uv[r] = [tuple(c) for c in q]
        shape.uv[l] = [(1.0 - c[0], c[1]) for c in q[::-1]]
