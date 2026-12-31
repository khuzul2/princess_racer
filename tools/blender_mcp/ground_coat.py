"""Coat of the ground mounts: texture layout, colour zones and drawn muscle shading.

All three share one skin template, so there is one layout and one drawing, traced from the approved Gate A sheets in
pixels of sheet 6. Every texel knows its place on that sheet: the side view is painted onto everything that faces the
side, the front and back views onto what faces forward and backward. The right half fills u 0-0.5, the left half is its
mirror image.

Writes `mount_<id>_body_mask.png` (R belly, G muzzle, B socks and star, A dark or light trim) and
`mount_<id>_ilm_rgba.png` (R ambient occlusion, G highlights, B material class, A ink), and the thread of the unicorn's
horn as `mount_unicorn_accent_detail.png`.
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


def unwrap(t, part):
    """Flattens the islands with Blender; returns (faces, 3, 2) in metres."""
    co = np.array(t.co)
    me = bpy.data.meshes.new("layout")
    me.from_pydata([tuple(q) for q in co], [], [tuple(f) for f in t.faces])
    me.uv_layers.new(name="UVMap")
    seam = set()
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
    owner = {}
    for f, p in zip(t.faces, part):
        for a, b in zip(f, f[1:] + f[:1]):
            owner.setdefault(frozenset((a, b)), set()).add(p)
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
    return pack(islands(t, unwrap(t, part), part)), part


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
        (1.2, 0.60, (465.8, 584), (466.8, 600), (468.2, 615), (469.4, 626)),
        (1.2, 0.60, (459.4, 641.5), (464.6, 638.2), (470.4, 640.6)),
        # flank, hip hollow, thigh, buttock
        (2.0, 0.95, (602.8, 423), (604.4, 437.5), (607.4, 451), (611.4, 463), (615.4, 477)),
        (1.4, 0.75, (611.6, 430), (613.2, 446), (611, 460.4)),
        (1.7, 0.90, (684.4, 431), (680.4, 441), (674.6, 451.6), (666.8, 462.4), (658.4, 472.4), (651, 480)),
        (1.3, 0.55, (621.4, 468), (627, 478), (635.4, 487), (646, 494)),
        # gaskin, hock, hind cannon
        (1.4, 0.75, (647.6, 510), (657, 519), (667, 528), (678.6, 537)),
        (1.4, 0.70, (674.8, 546), (682, 549), (688.6, 543)),
        (1.2, 0.60, (671.6, 561), (678, 565.4), (685, 563)),
        (1.2, 0.60, (687.6, 580), (688.8, 596), (689.8, 612), (691.4, 624)),
        (1.2, 0.60, (683, 641.8), (688, 638.6), (693.6, 641)),
        (1.2, 0.35, (641, 372.5), (655, 380), (667, 391)),
    ),
    "front": (
        (1.3, 0.60, (15.6, 279), (13.2, 288), (12.2, 298), (13, 309), (14.4, 319)),
        (1.6, 0.62, (12, 456), (18.4, 460), (24.2, 468), (26, 478), (22, 487), (14, 494)),
        (1.4, 0.55, (13.6, 386), (11.4, 401), (8.4, 416), (5, 429)),
        (1.2, 0.50, (-1, 442), (0, 460), (0, 480), (-1, 500)),
        (1.4, 0.65, (27.4, 480), (33, 487), (38, 499), (37.6, 512)),
        (1.2, 0.60, (23.6, 555), (28.6, 552.6), (34, 555)),
        (1.2, 0.60, (24, 573), (28.8, 575.6), (33.6, 573)),
        (1.1, 0.50, (25.6, 640), (30, 637.4), (34.6, 640)),
    ),
    "back": (
        (1.6, 0.80, (24, 411), (31, 420), (36.5, 431)),  # goes on in the side view
        (1.6, 0.90, (-1, 398), (0, 430), (0, 460), (-1, 486)),
        (1.5, 0.70, (17, 486), (26, 492.6), (37, 495), (47, 491)),
        (1.4, 0.75, (32.6, 510), (32, 524), (30.6, 537)),
        (1.4, 0.70, (24.6, 548), (32.4, 545), (40, 548)),
        (1.1, 0.55, (28.6, 582), (29.4, 604), (30.6, 622)),
        (1.1, 0.55, (36.4, 582), (35.8, 604), (35.4, 622)),
        (1.2, 0.60, (27, 638), (33, 641.4), (39.4, 638)),
    ),
}
SHADE = {  # strength, softness, outline
    "side": (
        (0.62, 0.7, (485, 502), (488, 488), (505, 481.6), (525, 480), (545, 476), (563, 469), (576, 459.5), (586, 453.4), (593, 458), (598, 464), (602, 472), (590, 484), (566, 494), (540, 501), (510, 503)),
        (0.60, 0.6, (443.6, 474), (456, 488.4), (470, 495.6), (480.6, 491), (482, 504), (462, 505), (446, 500), (439, 489)),
        (0.52, 1.0, (381, 334), (389, 331), (395, 340), (400, 354), (404, 369), (408.4, 387), (412.4, 403), (411, 419), (405, 431), (396, 430), (390, 384), (381, 346)),
        (0.50, 0.8, (402, 432), (411, 438), (414.6, 452), (419.4, 465.6), (428, 478.6), (439, 489), (439, 503), (420, 496), (402, 464)),
        (0.60, 0.7, (684.8, 430), (692, 430), (690, 448), (684, 472), (678.6, 492), (674, 502), (662, 493), (651, 481), (660, 472), (668, 462), (676, 451), (681.4, 440.6)),
        (0.46, 0.8, (589, 452.6), (598, 445), (604.8, 447), (608.6, 457), (615, 477), (604, 471.4), (597, 464)),
        (0.55, 0.7, (353, 322), (358, 329), (368, 333), (377.6, 332), (384, 323.6), (388.4, 312), (392.4, 319), (389.6, 332), (380, 339), (364, 339), (350, 346), (346, 340)),
        (0.45, 0.9, (465.6, 499), (479, 498), (476, 520), (474.6, 541), (468, 541), (466.6, 520)),
        (0.42, 0.9, (627, 495), (636, 501), (648, 516), (660, 534), (668, 553), (660, 549), (642, 520)),
        (0.45, 0.8, (683, 540), (695, 545), (695.6, 562), (688, 557)),
        (0.34, 0.8, (466.4, 586), (474, 582), (476, 628), (469, 627)),
        (0.34, 0.8, (688.4, 580), (697, 578), (700, 628), (691, 624)),
        (0.45, 0.8, (482.8, 440), (490, 452), (492.4, 470), (487, 482), (483.6, 480), (486, 470), (485.8, 460)),
        (0.55, 0.9, (356, 284.6), (363, 280.6), (371, 279.6), (369, 284.4), (362, 288.4)),
    ),
    "front": (
        (0.60, 0.7, (-3, 496), (8, 498), (20, 491), (27, 484), (34, 491), (38, 505), (20, 510), (-3, 508)),
        (0.60, 0.9, (-3, 336), (13, 338), (15, 372), (12, 396), (7.4, 416), (-3, 420)),
        (0.40, 0.8, (44, 440), (58, 440), (56, 486), (48, 492), (46, 470)),
    ),
    "back": (
        (0.55, 0.9, (-3, 392), (11, 400), (17, 428), (20, 458), (24, 484), (14, 506), (-3, 506)),
        (0.55, 0.8, (54, 436), (66, 436), (64, 472), (56, 496), (47, 494), (53, 472)),
        (0.45, 0.8, (22, 500), (28, 504), (29, 526), (25, 545), (19, 540)),
    ),
}
LIGHT = {
    "side": (
        (0.85, 1.0, (604, 381.6), (620, 379), (636, 384), (650, 393), (661, 405.6), (668, 420), (662, 420.6), (651, 409), (638, 398), (622, 391), (606, 388)),
        (0.55, 1.4, (621, 424), (633, 413), (645, 420), (650, 440), (644, 457), (632, 465), (624, 452), (619, 438)),
        (0.70, 1.0, (427, 443), (438, 427), (451, 414), (459, 419), (449, 436), (438, 453), (429, 463)),
        (0.80, 1.0, (447.6, 456), (458, 448), (470, 449), (477.6, 458), (475, 470), (463, 475.6), (452, 470)),
        (0.70, 0.8, (442.6, 484), (448.6, 480), (452.4, 493), (452, 509), (447, 502)),
        (0.60, 1.2, (417, 348), (425, 351), (431, 372), (434, 394), (425, 394), (420, 373)),
        (0.60, 1.0, (391, 266), (399, 279), (405, 297), (399, 297), (392.6, 282)),
        (0.70, 1.0, (355, 302), (365, 296), (375, 303), (378, 315), (371, 324), (361, 321), (354.6, 312)),
        (0.60, 0.8, (327, 298), (333.6, 293), (331, 307), (322, 323), (314.4, 334), (311.6, 332), (318.6, 316)),
        (0.75, 0.9, (640, 499), (652, 500), (665, 514), (674, 529), (664, 526), (650, 514)),
        (0.60, 0.7, (570, 438), (577, 442), (591, 456), (587, 458.6), (574, 447)),
        (0.60, 0.7, (597.6, 462), (606, 463.4), (612.6, 471), (604, 469)),
        (0.45, 0.8, (454, 582), (459, 584), (460.4, 606), (460, 624), (457, 612)),
        (0.45, 0.8, (679.6, 584), (684, 586), (684.6, 606), (683, 624), (680.4, 610)),
    ),
    "front": (
        (0.55, 1.4, (8, 462), (15, 462.6), (21, 471), (18.4, 481), (9.4, 482), (5.6, 472)),
        (0.60, 1.0, (30, 422), (40, 427), (43, 445), (36, 456), (28.6, 441)),
        (0.60, 0.9, (30, 500), (36, 504), (35, 530), (31, 540), (28.6, 520)),
        (0.45, 0.8, (26, 584), (31, 584), (31, 626), (27, 626)),
    ),
    "back": (
        (0.80, 1.0, (16, 390), (36, 384), (51, 397), (54, 411), (44, 405), (30, 410), (17, 409)),
        (0.45, 1.2, (24, 440), (34, 432), (37, 455), (32, 475), (25, 465)),
        (0.60, 0.9, (36, 502), (42, 505), (42, 526), (37, 535), (35, 518)),
        (0.45, 0.8, (30.6, 584), (35, 584), (34.6, 622), (31.4, 622)),
    ),
}

HIP = (0.46, 1.6, (597, 392), (601, 386.6), (607, 388), (610.4, 396), (609.6, 405), (605.4, 411), (602.4, 404), (601.4, 396))  # hollow ahead of the hip, horse only
BLAZE = ((-3, 262), (4, 264), (9, 275), (12.6, 286), (12.6, 297), (10, 309), (7.6, 321), (6, 333), (3.6, 343), (0, 347), (-3, 347))  # of the pony, front view of the head
STAR = ((-3, 265), (4, 266), (9.4, 273), (9.8, 279), (7.6, 285), (4.2, 290), (1.8, 295), (1.0, 301), (0.6, 309), (-3, 310))
CREAM = (  # throat, breast below the medallion and belly of the kirin, side view
    ((380, 334), (386, 335), (392, 347), (397, 362), (401, 378), (404, 392), (402, 402), (392, 400), (384, 384), (376, 350)),
    ((400, 468), (409, 464), (417, 470), (427, 480), (437, 491), (440, 506), (396, 506), (398, 474)),
    ((478, 495), (490, 493.6), (502, 495), (514, 491.6), (526, 493), (538, 489), (550, 489.6), (562, 483), (574, 479), (584, 471.6), (593, 466.6), (602, 469), (606, 479), (604, 510), (478, 512)),
)
SCALES = (  # clusters of drawn scales of the kirin: centre, half size
    (410, 336, 15, 26), (424, 372, 13, 14), (446, 404, 22, 14), (444, 452, 17, 16), (550, 455, 15, 8), (616, 386, 22, 13), (632, 462, 17, 14), (650, 506, 8, 11), (447, 505, 6, 14), (376, 268, 7, 8), (404, 296, 10, 14),
)


def draw(kind):
    """The three views of one kind of brush work: ink lines, shade or light."""
    out = {}
    for view, box in (("side", SIDE), ("front", FRONT), ("back", BACK)):
        c = Canvas(*box)
        for item in {"ink": INK, "shade": SHADE, "light": LIGHT}[kind][view]:
            if kind == "ink":
                c.line(item[0], item[1], *item[2:])
            else:
                c.area(item[0], item[1], *item[2:])
        out[view] = c
    return out


def scales():
    """Clusters of rounded six-sided scales: their dark gaps, their lighter faces and the light on them."""
    rng, r = np.random.default_rng(17), 4.7
    gaps, faces, light = (Canvas(*SIDE) for _ in range(3))
    turn = np.linspace(0.0, 2 * math.pi, 24, endpoint=False)
    edge = np.minimum(1.0 / np.cos((turn + math.pi / 6) % (math.pi / 3) - math.pi / 6), 1.035)[:, None] * np.stack([np.sin(turn), np.cos(turn)], 1)[:, ::-1]
    x0, y0, x1, y1 = SIDE
    for j, y in enumerate(np.arange(y0, 545, r * 1.75)):
        for x in np.arange(x0 + (j % 2) * r, x1, 2 * r):
            far = min(math.hypot((x - q[0]) / q[2], (y - q[1]) / q[3]) for q in SCALES) + rng.uniform(-0.20, 0.20)
            if far < 1.05:
                m, w = np.array([x, y]) + rng.uniform(-0.55, 0.55, 2), float(smooth(1.30, 0.40, far))
                a, tilt = r * rng.uniform(0.92, 1.05), rng.uniform(-0.16, 0.16)
                shape = edge @ np.array([[math.cos(tilt), math.sin(tilt)], [-math.sin(tilt), math.cos(tilt)]]) * (0.97, 1.05) * a
                gaps._put([m + (0.10, 0.35) + shape * 1.05], w, 0.0)  # the lower edge casts a line on the next row
                faces._put([m + (0.0, -0.15) + shape * 0.89], 1.0, 0.0)
                light._put([m + (-0.9, -1.2) + shape * 0.40], w * rng.uniform(0.4, 1.0), 0.8)
    gaps.a, faces.a = np.clip(gaps.a - faces.a, 0.0, 1.0), np.minimum(gaps.a, faces.a)
    return gaps, faces, light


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
        c = draw(kind)
        a = c["side"].at(sx, sy) * (smooth(0.44, 0.70, np.abs(nrm[:, 0])) if kind == "ink" else side) * np.where(inner & leg, 0.6, 1.0)
        return np.maximum(np.maximum(a, c["front"].at(np.abs(w), sy) * ahead * (sx < 480)), c["back"].at(np.abs(w), sy) * behind * (sx > 560)) * skin

    ink, shade, light = views("ink"), views("shade"), views("light")
    if mount_id == "mount_horse":
        hip = Canvas(*SIDE)
        hip.area(*HIP)
        shade = np.maximum(shade, hip.at(sx, sy) * side * is_trunk)
    # the inner side of the legs and the groin are one flat tone darker, as on all three sheets (low red in the ILM picture)
    groin = is_trunk * smooth(602.0, 608.0, sx) * smooth(30.0, 18.0, np.abs(w)) * smooth(0.10, 0.35, -nrm[:, 2])
    within = np.maximum(smooth(0.06, -0.26, nrm[:, 0]) * (leg | (is_trunk & (sx > 600))), groin)
    # lips: dark line on both sides of the gap
    lip = Canvas(*SIDE)
    lip.line(2.2, 1.0, (341, 340), (336, 345.6), (331.7, 350.4), (327.5, 356.3), (323.3, 360.9), (319, 364.2), (314, 365.8), (309, 366.2), (304, 366))
    ink = np.maximum(ink, lip.at(sx, sy) * is_head)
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
    fringe = 0.9 * np.abs((along / 3.4) % 1.0 * 2.0 - 1.0)
    hollow[inside] = smooth(1.0, 2.4, gap - fringe) * smooth(2.0, 9.0, along)
    ink[inside] = np.maximum(ink[inside], 0.8 * smooth(0.9, 0.0, np.abs(gap - fringe - 1.6)))

    # nostrils: a dark comma, a raised light rim, and the fold behind it
    centre, up, back, out, unit = t.head.nose
    rel = (pos - centre) / unit
    a, b, c = rel @ up, rel @ back, rel @ out
    r = np.hypot(a / 6.1, (b - 0.012 * a * a) / 3.7)
    near = is_head * smooth(-5.0, -2.5, c)
    nostril = near * smooth(1.08, 0.94, r)
    pale = near * smooth(1.10, 1.22, r) * smooth(1.66, 1.34, r)
    light = np.maximum(light, 0.85 * pale)
    ink = np.maximum(ink * (1.0 - near * smooth(1.7, 1.4, r)), nostril)
    shade = np.maximum(shade * (1.0 - near * smooth(1.7, 1.4, r)), 0.42 * near * smooth(1.45, 1.62, r) * smooth(2.1, 1.7, r) * (b > 0))

    rng = np.random.default_rng(7)
    phase = rng.uniform(0, 2 * math.pi, 4)
    turn = np.arctan2(nrm[:, 0], nrm[:, 1])
    tufts = sum(a * np.abs(np.sin(turn * f + q)) for a, f, q in zip((9.0, 5.0, 3.0), (2.0, 3.5, 6.0), phase)) - 7.0
    ground = np.where(leg, 667.0 - sy, 400.0)

    muzzle, belly, trim = np.zeros_like(sx), np.zeros_like(sx), np.zeros_like(sx)
    snout = (sy - 334.0) + 0.18 * (318.0 - sx)
    cut = {"mount_pony": 0.6656, "mount_horse": 0.6304, "mount_unicorn": 0.7008, "mount_kirin": 0.6832}[mount_id]  # 1 - 0.88 x default stocking height
    edge = {"mount_pony": 80.0, "mount_horse": 76.0, "mount_unicorn": 104.0, "mount_kirin": 84.0}[mount_id]
    soft = {"mount_pony": 14.0, "mount_horse": 1.8, "mount_unicorn": 16.0, "mount_kirin": 6.0}[mount_id]
    above = ground - edge - (0.0 if soft > 10.0 else tufts)
    slope = np.where(np.abs(above) < soft, above / soft * 0.034, np.sign(above) * (0.034 + (np.abs(above) - soft) * 0.0045))
    socks = np.clip(cut - slope, 0.02, 1.0) * leg

    if mount_id == "mount_horse":
        muzzle = 0.92 * smooth(0.0, 15.0, snout) * is_head
        dark = smooth(536.0, 572.0, sy + 0.4 * tufts) * leg
        trim = np.maximum(dark, 0.62 * ink * skin)
        trim = np.maximum(trim, 0.86 * hollow)
        trim = np.maximum(trim, 0.7 * (region == "ear") * smooth(240.0, 226.0, sy))
        trim = np.maximum(trim, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))
        belly = 0.55 * smooth(470.0, 500.0, sy) * smooth(0.55, 0.15, nrm[:, 0]) * is_trunk
        star = Canvas(*FRONT)
        star.area(1.0, 0.45, *STAR)
        inside = star.at(np.abs(w), sy) * is_head * smooth(0.0, 0.12, nrm[:, 1]) * (sx < 356)
        socks = np.maximum(socks, inside)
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
        muzzle = 0.95 * smooth(-10.0, 12.0, snout) * is_head
        muzzle = np.maximum(muzzle, 0.85 * hollow)
        belly = np.maximum(0.85 * smooth(478.0, 500.0, sy) * is_trunk, 0.85 * np.maximum(shade, 0.8 * within))
        trim = np.maximum(0.34 * ink * skin, np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.0))
    else:
        cream = Canvas(*SIDE)
        for poly in CREAM:
            cream.area(1.0, 1.0, *poly)
        belly = cream.at(sx, sy) * (is_trunk | is_head)
        front = Canvas(*FRONT)
        front.area(1.0, 0.8, (-6, 330), (13, 334), (17, 360), (16, 384), (12, 402), (6, 416), (-1, 424), (-6, 422))
        front.area(1.0, 0.6, (-6, 471), (3, 469), (9, 465.5), (15, 465.5), (21, 469), (25.4, 476), (26.4, 484), (23.4, 493), (17, 500), (8, 505), (-6, 506))
        belly = np.maximum(belly, front.at(np.abs(w), sy) * ahead * is_trunk)
        belly = np.maximum(belly, smooth(0.45, 0.80, -nrm[:, 2]) * is_trunk * smooth(462.0, 482.0, sy)) * (1.0 - groin)
        brow = Canvas(*SIDE)
        brow.line(3.4, 1.0, (339.6, 291.0), (340.2, 285.6), (343.8, 281.4), (350.4, 279.2), (356.0, 279.6))
        brow.line(1.8, 0.8, (346.5, 300.8), (352.6, 299.4), (357.6, 295.6), (360.6, 290.6))
        belly = np.maximum(belly, brow.at(sx, sy) * is_head * side)
        sign = Canvas(*FRONT)
        sign.area(1.0, 0.6, (-3, 303), (0, 302.5), (3.4, 294), (6.4, 287), (9.6, 282.6), (5.6, 284.4), (2.6, 287.4), (0, 291.4), (-3, 292))
        belly = np.maximum(belly, sign.at(np.abs(w), sy) * is_head * ahead * (sx < 356))
        muzzle = 0.95 * smooth(-6.0, 9.0, snout + 0.2 * tufts) * is_head
        gaps, faces, gleam = (c.at(sx, sy) * side * (is_trunk | leg | is_head) for c in scales())
        belly = np.maximum(belly, 0.19 * faces)
        shade, light = np.maximum(shade, 0.90 * gaps), np.maximum(light, 0.80 * gleam)
        belly = np.maximum(belly, hollow)
        trim = np.where(np.isin(region, ("mouth", "pit")), 1.0, 0.62 * hollow)

    trim, muzzle, belly = np.maximum(trim, nostril), muzzle * (1.0 - nostril) * (1.0 - (0.75 if mount_id == "mount_unicorn" else 0.0) * pale), belly * (1.0 - nostril)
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
    ao = np.minimum(np.clip(0.10 + 1.02 * ao, 0.12, 1.0), 1.0 - 0.85 * within)
    ao = np.where(np.isin(region, ("mouth", "pit")), 0.2, np.where(region == "ear_in", np.minimum(ao, 0.62), ao))

    klass = np.where(muzzle > 0.5, 25 / 255, 56 / 255)
    lines = np.clip(np.maximum(ink, 0.0), 0, 1)
    dark = np.clip(np.maximum(lines, shade), 0, 1)
    write_png(body_path, tx.picture([belly, muzzle, socks, trim]))
    write_png(ilm_path, tx.picture([ao, 0.502 + 0.36 * light * (1 - lines), klass, dark]))


# --------------------------------------------------------------------------------------------------
# Horn of the unicorn
# --------------------------------------------------------------------------------------------------

HORN = (0.37, 0.66)  # columns of the accent picture that run once around the horn; its rows run from the foot up to the tip


def paint_horn(path, size=1024):
    """Thread of the horn: two thin lines that wind up side by side, and soft light on every winding. The picture is
    multiplied with the colour of the accents and stays white beside the horn."""
    v, u = (np.mgrid[0:size, 0:size] + 0.5) / size
    s, a = np.clip((0.98 - v) / 0.96, 0.0, 1.0), (u - HORN[0]) / (HORN[1] - HORN[0])
    high = 12.0 - 4.0 * s  # pixels of the sheet from line to line: 12 at the foot, 8 at the tip, on a length of 83
    f = (83.0 / 4.0 * np.log(12.0 / high) - 2.0 * a) % 1.0  # place on the winding, from the line below it to the line above it
    slope = 2.0 * high / (2 * math.pi * 7.5 * np.maximum(1.0 - s, 0.02) ** 0.82)
    off = np.minimum(f, 1.0 - f) * high / np.sqrt(1.0 + slope ** 2)  # pixels to the line
    fade = 1.0 - smooth(0.80, 0.96, s)
    low, mid, top = (np.array(c) for c in ((0.84, 0.75, 0.67), (0.95, 0.91, 0.86), (1.0, 1.0, 1.0)))
    x = smooth(0.0, 0.42, f)[..., None]
    y = smooth(0.40, 0.88, f)[..., None]
    tone = (low * (1 - x) + mid * x) * (1 - y) + top * y
    tone = tone * fade[..., None] + mid * (1 - fade[..., None])
    tone = tone * (1.0 - 0.16 * (1.0 - smooth(0.0, 0.12, s)))[..., None]
    ink = (1.0 - smooth(0.26, 0.62, off)) * fade
    tone = tone * (1 - ink[..., None]) + np.array((0.50, 0.37, 0.31)) * ink[..., None]
    beside = np.maximum(smooth(0.0, 0.02, HORN[0] - 0.03 - u), smooth(0.0, 0.02, u - HORN[1] - 0.02))[..., None]
    write_png(path, (np.clip(tone * (1 - beside) + beside, 0, 1) * 255 + 0.5).astype(np.uint8))


# --------------------------------------------------------------------------------------------------


def skin_uv(shape, uv):
    """Gives the mirrored faces of `shape` their texture coordinates."""
    for (r, l), q in zip(shape.twins, uv):
        shape.uv[r] = [tuple(c) for c in q]
        shape.uv[l] = [(1.0 - c[0], c[1]) for c in q[::-1]]
