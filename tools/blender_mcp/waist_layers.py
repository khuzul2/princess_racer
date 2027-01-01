"""
waist_layers.py - Keeps the layers at a waistband in their order while she sits in the saddle.

Her waist folds sharply there. Two layers whose bone weights differ by two hundredths then shift against each other by
about two millimetres, which is more than lies between them: cloth, lining and skirt panels come through the band. So
everything at a waistband follows the band itself, and the coarse cloth of trousers ends a little above its lower border.
"""

import bmesh
import numpy as np

OVERLAP = 0.007          # how far the cloth reaches up under the band
SUNK = 0.0012            # and how much deeper its edge lies there
NEAR = 0.012             # what lies closer to the band than this belongs to it


def _smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def end_cloth(cut, width):
    """
    Move one row of the trousers `cut` to where the cloth ends under its waistband. width: height of the band, or a
    function of the share of the way round from the front. Returns the number of that row, counted from the waist.
    """
    chosen = 0
    for k in cut.names:
        q, n = cut.q[k][::-1], cut.n[k][::-1]                            # from the waist down
        way = np.concatenate([np.zeros((1, q.shape[1])), np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=2), axis=0)])
        want = np.array([(width(f) if callable(width) else width) - OVERLAP for f in np.linspace(0.0, 0.5, q.shape[1])])
        chosen = chosen or 2 + int(np.abs(way[2:-2] - want).mean(1).argmin())
        at, up = (np.array([[np.interp(w, way[:, c], x[:, c, j]) for j in range(3)] for c, w in enumerate(want)]) for x in (q, n))
        q[chosen], n[chosen] = cut.form.whole.near(at)[0], up / np.linalg.norm(up, axis=1, keepdims=True)
        q[chosen, [0, -1], 0] = 0.0                                       # the middle seams
    return chosen


def sink(row, normals):
    """Lower the edge of the cloth under the band, after the band has been laid out over the cloth as it was."""
    for v, n in zip(row, normals):
        for j in range(3):
            v.co[j] -= float(n[j]) * SUNK


def panels(gb, other):
    """The points of an older skirt that belong to cloth round the hips, not to a bow. other: the layer that marks newer parts."""
    seen, out = set(), set()
    for start in gb.bm.verts:
        if start in seen or start[other]:
            continue
        piece, todo = {start}, [start]
        while todo:
            for e in todo.pop().link_edges:
                new = [v for v in e.verts if v not in piece]
                piece.update(new)
                todo.extend(new)
        seen |= piece
        x = [v.co.x for v in piece]
        if max(x) - min(x) > 0.15:
            out |= piece
    return out


def cut_row(gb, cloth, z, room=0.015):
    """
    Put a row of points into the panels with the points `cloth` at the height z, and add it to them. Returns False, and does
    nothing, if they have a row of their own less than `room` below.
    """
    bm = gb.bm
    if any(z - room < v.co.z < z + 0.002 for v in cloth):
        return False
    faces = [f for f in bm.faces if f.verts[0] in cloth and min(v.co.z for v in f.verts) < z - 0.002 and max(v.co.z for v in f.verts) > z + 0.002]
    old = set(bm.verts)
    bmesh.ops.bisect_plane(bm, geom=list({x for f in faces for x in (f, *f.edges, *f.verts)}), dist=1e-5, plane_co=(0.0, 0.0, z), plane_no=(0.0, 0.0, 1.0))
    for v in set(bm.verts) - old:                                        # whole numbers are not carried over
        near = min((e.other_vert(v) for e in v.link_edges if e.other_vert(v) in old), key=lambda x: (x.co - v.co).length)
        for tag in (gb.wtag, gb.slayer, gb.side_tag):
            v[tag] = near[tag]
        cloth.add(v)
    return True


def above(rest, body, p):
    """
    Which of the points p lie above the upper edge of the panels `rest`, and how far that edge stands off the `body`. Where
    the belly recedes towards the waist, the distance to the plane of the panels would push them far out.
    """
    q, n, _, _ = rest.skin.near(p)
    way = p - q
    beside = np.linalg.norm(way - n * (way * n).sum(1, keepdims=True), axis=1)
    s, m, _, _ = body.near(q)
    return (beside > 0.003) & (way[:, 2] > 0.0), ((q - s) * m).sum(1)


def under(cut, rest, low, gap=0.0008, most=0.005, fine=4):
    """Lower the underwear `cut` near the height `low` of a waistband until it lies `gap` under the panels `rest`, between its points as well."""
    for k in cut.names:
        first = int(np.nonzero((cut.q[k][..., 2] > low - 0.034).any(1))[0].min())
        p, n = cut.points(k)[first:], cut.n[k][first:]
        a, b = (np.maximum(0.0, 1.0 - np.abs(np.linspace(0, m - 1, fine * (m - 1) + 1)[:, None] - np.arange(m))) for m in p.shape[:2])
        x, out = (np.einsum("ri,ijk,cj->rck", a, y, b).reshape(-1, 3) for y in (p, n))
        q, m, _, _ = rest.skin.near(x)
        way, slope = x - q, (out * m).sum(1)
        up = (way * m).sum(1)
        here = (np.linalg.norm(way - m * up[:, None], axis=1) < 0.003) & (np.abs(up) < 0.012) & (slope > 0.5) & (x[:, 2] > low - 0.030)
        need = np.where(here, np.clip((up + gap) / np.maximum(slope, 0.5), 0.0, most), 0.0).reshape(len(a), len(b))
        cut.off[k][first:] -= (need[:, :, None, None] * (a[:, None, :, None] > 0.0) * (b[None, :, None, :] > 0.0)).max((0, 1))


class Layers:
    """The points `others` that belong to a band: they take the bone weights, the shapes and the moves of the band next to them."""

    def __init__(self, skin, at, others, fade, full=0.0, also=()):
        """
        skin: the band. at: places of the points `others`. They follow it until `full` below it, then its hold fades out until
        `fade`. also: points to list even where it does not hold them.
        """
        near, n, corner, share = skin.near(at)
        up = ((at - near) * n).sum(1)
        along = np.linalg.norm(at - near - n * up[:, None], axis=1)
        much = np.where(along < 0.001, 1.0, _smooth(fade, full, along)) * (np.abs(up) < NEAR + along)
        i = np.nonzero((much > 0.001) | np.isin(others, also))[0]
        self.i, self.corner, self.share, self.much = others[i], corner[i], share[i], much[i, None]

    def mix(self, own, band):
        """Values `own` of the points, drawn towards the values `band` of the points of the band."""
        return own + (np.einsum("ij,ijk->ik", self.share, band[self.corner]) - own) * self.much


def hang(obj, skin, weights, delta, others, names, rows=(), fade=0.030, wide=0.060):
    """
    The panels of an older skirt hang from the band: points `others` of the object take over its bone weights `weights` until
    `fade` below it, and its body shapes `delta` until `wide` below it. rows: heights of the rows that cut_row() put in. They
    take nothing from the cloth bones, or the cloth grid of the game would begin higher up than before.
    """
    me = obj.data
    co = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    fixed = others[(np.abs(co[others, 2][:, None] - np.array(rows, dtype=float)[None]) < 2e-5).any(1)]
    held, shaped = (Layers(skin, co[others].astype(float), others, x, 0.006, fixed) for x in (fade, wide))
    if not len(shaped.i):
        return 0
    column = {g.index: names.index(g.name) if g.name in names else -1 for g in obj.vertex_groups}
    extra = sorted(g for g, c in column.items() if c < 0)                 # bones that the band does not know
    for c, g in enumerate(extra):
        column[g] = len(names) + c
    sway = [c for g, c in column.items() if obj.vertex_groups[g].name.startswith("Skirt_")]
    own = np.zeros((len(held.i), len(names) + len(extra)))
    for k, v in enumerate(held.i):
        for g in me.vertices[int(v)].groups:
            own[k, column[g.group]] = g.weight
    own[np.ix_(np.isin(held.i, fixed), sway)] = 0.0
    own /= np.maximum(own.sum(1, keepdims=True), 1e-9)
    own = held.mix(own, np.pad(weights, ((0, 0), (0, len(extra)))))
    groups = {c: obj.vertex_groups[g] for g, c in column.items()}
    for k, v in enumerate(held.i.tolist()):
        top = np.argsort(-own[k])[:4]
        for g in [g.group for g in me.vertices[v].groups]:
            obj.vertex_groups[g].remove([v])
        for c in top:
            if own[k, c] > 1e-4:
                group = groups.get(int(c)) or groups.setdefault(int(c), obj.vertex_groups.new(name=names[int(c)]))
                group.add([v], float(own[k, c] / own[k, top].sum()), "REPLACE")
    at = co[shaped.i].astype(float)
    out = (at - 0.5 * (at.min(0) + at.max(0))) * np.array([1.0, 1.0, 0.0])      # away from the middle of her body
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    lower = shaped.much[:, 0] < 0.999
    for name, d in delta.items():
        key = me.shape_keys.key_blocks[name]
        x = np.empty_like(co).reshape(-1)
        key.data.foreach_get("co", x)
        x = x.reshape(-1, 3)
        own = (x - co)[shaped.i].astype(float)
        new = shaped.mix(own, d)
        more = np.maximum(((new - own) * out).sum(1, keepdims=True), 0.0)
        new[lower] = (own + more * out)[lower]                            # lower down they grow with her hips, or more, never less
        x[shaped.i] = co[shaped.i] + new
        key.data.foreach_set("co", x.reshape(-1))
    return len(held.i)
