#!/usr/bin/env python3
"""
Body sliders and layers of the Starbloom skirts (platinum, set Aurora).

Every point of a dress takes over the movement of the skin nearest to it. In a skirt of many petals that differs a little from
layer to layer, so on a heavy figure the petals would cut into each other. `even_sliders` gives all cloth at one height and
angle the same smooth movement, which keeps the layers in their order on every figure. The bow moves as one piece, and its
ribbons hang from it. `keep_order` corrects what is left between the rows of the cloth, and `lift_collar` keeps the collar of the
gown outside of the sleeves and the bodice.

`add_corset_tuck` adds the key `Tuck_Corset`: the top of the separate skirt lies down under corsets and vests that were not made
for it. `settle_collar` lays the star collar of the blouse flat for vests and coats, and lifts it over the edge of a corset on a
full figure (`Lift_Collar`). Both measure the finished files, so build skirt and blouse again when a corset changes its cut.
"""
import json
import math
import os
import struct

import numpy as np

import dress_coat_tucks as tucks
import tailoring

Z_LOW, Z_STEP, N_Z = 0.05, 0.01, 126
N_ANG = 72
NEAR_SKIN = 0.025                      # cloth this close to her may not lose any of its movement, or the skin comes through
OWN = (1.262, 1.225)                   # above this height the bodice keeps its own movement

CORSET_GAP = 0.0022                    # between the skirt and the inside of a corset
FLARE, EASE = 1.25, 0.035              # how fast the skirt may spread below the hem of a corset, metres per metre, and how soon
TUCK_Z = (0.600, 0.700)                # the key ends here at the latest
LAYER_GAP = 0.0014                     # between two layers of the skirt under a corset
LAYER_GAP_WORN = 0.0055                # and on a full figure without one, where the cloth simulation moves the layers a little apart
LEAST_OVER_SKIN = 0.0015               # no layer goes down further than this
HEAVY = ("Body_Fat_Mass", "Body_Bust_Size"), ("Body_Fat_Mass", "Body_Bust_Size", "Body_Muscle_Mass", "Body_Frame_Stocky", "Body_Hip_Width",
                                              "Body_Glute_Volume", "Body_Thigh_Fullness"), ("Height_Tall", "Body_Frame_Slender")

# Figures on which the collar is tried on over the corsets, and how far `Lift_Collar` is on for each of them. The game works it
# out in the same way, see `_collar_lift` in princess_character.gd.
FULL = {"Body_Bust_Size": 0.60, "Body_Fat_Mass": 0.60, "Body_Muscle_Mass": 0.10, "Body_Frame_Stocky": 0.10}
OVER_CORSET = 0.0032                   # least distance of the collar to a corset
OVER_SILK = 0.0010                     # and to the blouse, when it lies flat
OVER_SLEEVE = 0.0048                   # of the collar of the gown to its sleeves, which turn below it when she moves her arms
ORNAMENT = 0.0110                      # what stands off further than this is a bow or a pendant and no cloth of a corset
STRONGEST = [dict.fromkeys(names, 1.0) for names in (               # further than the test figures of the kit: strong and tall, and all at once
    ("Height_Tall", "Body_Muscle_Mass", "Body_Frame_Stocky", "Body_Shoulder_Width", "Body_Arm_Tone"),
    ("Body_Fat_Mass", "Body_Muscle_Mass", "Body_Frame_Stocky", "Body_Bust_Size", "Body_Waist_Fullness", "Body_Hip_Width", "Body_Glute_Volume",
     "Body_Thigh_Fullness", "Body_Shoulder_Width", "Body_Arm_Tone"))]
SHOULDER = (0.122, 0.136)              # from here on the points of the collar lie on the sleeves


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Field:
    """A value for every height and angle around her."""

    def __init__(self, z, phi):
        row = np.clip((z - Z_LOW) / Z_STEP, 0.0, N_Z - 1.001)
        col = np.mod(phi / (2.0 * math.pi) * N_ANG, N_ANG)
        r0, c0 = np.floor(row).astype(int), np.floor(col).astype(int) % N_ANG
        fr, fc = row - r0, col - np.floor(col)
        self.cells = [(r0, c0), (r0, (c0 + 1) % N_ANG), (r0 + 1, c0), (r0 + 1, (c0 + 1) % N_ANG)]
        self.shares = [(1 - fr) * (1 - fc), (1 - fr) * fc, fr * (1 - fc), fr * fc]

    def spread(self, value):
        table = np.zeros((N_Z, N_ANG))
        for cell, share in zip(self.cells, self.shares):
            np.add.at(table, cell, share * value)
        return table

    def highest(self, value):
        table = np.zeros((N_Z, N_ANG))
        for cell in self.cells:
            np.maximum.at(table, cell, value)
        return table

    def read(self, table):
        return sum(share * table[cell] for cell, share in zip(self.cells, self.shares))


def blur(table, rows: float, cols: float):
    for axis, sigma in ((0, rows), (1, cols)):
        reach = int(math.ceil(3.0 * sigma))
        k = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
        k /= k.sum()
        pad = [(0, 0), (0, 0)]
        pad[axis] = (reach, reach)
        wide = np.pad(table, pad, mode="wrap" if axis else "constant")
        n = table.shape[axis]
        table = sum(w * np.take(wide, range(i, i + n), axis=axis) for i, w in enumerate(k))
    return table


def around(form, base):
    """Angle of each point around the axis of the form, and the three directions out, around and up."""
    middle = np.array([form.axis(float(z))[:] for z in base[:, 2]])
    v = base - middle
    phi = np.arctan2(-v[:, 0], v[:, 1])
    zero, one = np.zeros(len(base)), np.ones(len(base))
    out = np.stack([-np.sin(phi), np.cos(phi), zero], 1)
    side = np.stack([-np.cos(phi), -np.sin(phi), zero], 1)
    return phi, np.hypot(v[:, 0], v[:, 1]), np.stack([out, side, np.stack([zero, zero, one], 1)], 1)


def pieces(obj):
    """Number of the connected piece that each point belongs to."""
    n = len(obj.data.vertices)
    root = list(range(n))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for e in obj.data.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            root[a] = b
    return np.array([find(i) for i in range(n)])


def read_moves(obj, names):
    keys = obj.data.shape_keys.key_blocks
    base = np.empty(len(obj.data.vertices) * 3)
    keys["Basis"].data.foreach_get("co", base)
    moves = {}
    for name in names:
        co = np.empty(base.size)
        keys[name].data.foreach_get("co", co)
        moves[name] = (co - base).reshape(-1, 3)
    return base.reshape(-1, 3), moves


def ribbons(obj, sewn, bow_at: float):
    """True for the points of the ribbons that start behind the knot of the bow."""
    base = np.array([v.co[:] for v in obj.data.vertices])
    piece, hangs = pieces(obj), []
    for p in np.unique(piece[sewn]):
        at = base[piece == p]
        top = at[at[:, 2].argmax()]
        wide, _deep, long = np.ptp(at, axis=0)
        if abs(top[2] - bow_at + 0.010) < 0.012 and abs(top[0]) < 0.040 and top[1] < 0.0 and long > 0.10 and 0.01 < abs(at[:, 0].mean()) and wide < 0.33:
            hangs.append(p)
    assert len(hangs) in (2, 4), f"{obj.name}: {len(hangs)} ribbons at the bow"
    return np.isin(piece, hangs) & sewn


def even_sliders(obj, ref, form, names, sewn, bow_at, bow):
    """
    `sewn` = True for the cloth of skirt and bodice, False for sleeves and collars, which keep their movement.
    `bow` = True for the points of the bow, `bow_at` = the height of its knot.
    """
    base, moves = read_moves(obj, names)
    z = base[:, 2]
    phi, reach, axes = around(form, base)
    cloth = sewn & ~bow
    height = np.ones(len(base))
    for i, v in enumerate(obj.data.vertices):
        skin, normal, _i, _d = ref.bvh.find_nearest(v.co)
        if skin is not None:
            height[i] = (v.co - skin).dot(normal)
    near = cloth & (height < NEAR_SKIN) & (z > 0.70)
    field, skin = Field(z[cloth], phi[cloth]), Field(z[near], phi[near])
    everywhere, knot = Field(z, phi), Field(np.array([bow_at]), np.array([math.pi]))
    fine, wide = (1.3, 1.6), (3.0, 2.6)
    amount = {size: np.maximum(blur(field.spread(np.ones(cloth.sum())), *size), 1e-9) for size in (fine, wide)}

    from_bow = smoothstep(bow_at - 0.16, bow_at - 0.02, z) * ribbons(obj, cloth, bow_at)
    own = smoothstep(OWN[1], OWN[0], z)
    behind = np.maximum(-np.cos(phi[bow]), 0.62)                       # cosine of the angle from the middle of her back
    for name, move in moves.items():
        out, side, up = np.einsum("ijk,ik->ij", axes, move).T
        tables = []
        for value, size in ((out, fine), (side, wide), (up, wide)):
            tables.append(blur(field.spread(value[cloth]), *size) / amount[size])
        low = np.repeat(smoothstep(0.90, 0.80, Z_LOW + Z_STEP * np.arange(N_Z))[:, None], N_ANG, 1)
        tables[0] = tables[0] * (1.0 - low) + low * blur(field.spread(out[cloth]), *wide) / amount[wide]
        for _ in range(8):                                             # nowhere less than what the skin below needs
            short = np.maximum(out[near] - skin.read(tables[0]), 0.0)
            if not len(short) or short.max() < 1e-4:
                break
            tables[0] += np.maximum(blur(skin.highest(short), 0.8, 0.8), 0.7 * skin.highest(short))
        even = np.einsum("ijk,ij->ik", axes, np.stack([everywhere.read(t) for t in tables], 1))
        new = np.where(cloth[:, None], own[:, None] * move + (1.0 - own)[:, None] * even, move)
        if bow.any():
            back = float((everywhere.read(tables[0])[bow] / behind).max())
            together = np.array([0.0, -back, float(knot.read(tables[2])[0])])
            new[bow] = together
            new = new + from_bow[:, None] * (together - new)
        obj.data.shape_keys.key_blocks[name].data.foreach_set("co", (base + new).reshape(-1))
    print(f"[Starbloom] {obj.name}: even sliders for {int(cloth.sum())} points and {int(bow.sum())} points of the bow")


def read_worn(path: str):
    """Points and triangles of a finished garment in Blender axes, and the move of every point with each slider."""
    with open(path, "rb") as fh:
        data = fh.read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc, blob = json.loads(data[20:20 + size]), data[20 + size + 8:]
    kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}

    def raw(view: int, offset: int, kind: int, count: int):
        return np.frombuffer(blob, kinds[kind], count, doc["bufferViews"][view].get("byteOffset", 0) + offset)

    def numbers(index: int):
        acc = doc["accessors"][index]
        xyz = np.zeros((acc["count"], 3))
        if "bufferView" in acc:
            xyz[:] = raw(acc["bufferView"], acc.get("byteOffset", 0), 5126, acc["count"] * 3).reshape(-1, 3)
        if "sparse" in acc:
            at, to = acc["sparse"]["indices"], acc["sparse"]["values"]
            rows = raw(at["bufferView"], at.get("byteOffset", 0), at["componentType"], acc["sparse"]["count"])
            xyz[rows] = raw(to["bufferView"], to.get("byteOffset", 0), 5126, 3 * len(rows)).reshape(-1, 3)
        return np.stack([xyz[:, 0], -xyz[:, 2], xyz[:, 1]], 1)

    points, tris, moves, n = [], [], {}, 0
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            corner = doc["accessors"][prim["indices"]]
            tris.append(raw(corner["bufferView"], corner.get("byteOffset", 0), corner["componentType"], corner["count"]).astype(int).reshape(-1, 3) + n)
            points.append(numbers(prim["attributes"]["POSITION"]))
            n += len(points[-1])
            for name, target in zip(mesh["extras"]["targetNames"], prim["targets"]):
                moves.setdefault(name, []).append(numbers(target["POSITION"]))
    return np.concatenate(points), np.concatenate(tris), {name: np.concatenate(move) for name, move in moves.items()}


def lift_over(cloth, tris, v, out, gap, rounds: int = 16, deep: float = 0.018):
    """
    How far the points of `cloth` have to move until it covers the points `v` by `gap`, seen in their directions `out`. They may
    lie up to `deep` outside of it.
    """
    fix, before, gap = np.zeros_like(cloth), np.full(len(v), np.inf), np.broadcast_to(gap, len(v))
    for _ in range(rounds):
        now = cloth + fix
        who, miss, face, part = tailoring._peeps(v, out, now, tris, gap, 0.045, deep)
        corner = now[tris[face]]
        slope = (tailoring.unit(np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])) * out[who]).sum(1)
        fits = (np.abs(slope) > 0.50) & (miss < 0.8 * before[who])     # not where the cloth is seen edge on, or gives way to the side
        who, miss, face, part = (x[fits] for x in (who, miss, face, part))
        if not len(who) or miss.max() < 1e-4:
            break
        need = (0.9 * miss[:, None] * part / (part ** 2).sum(1, keepdims=True)).ravel()
        order = np.argsort(need)
        step = np.zeros_like(cloth)
        step[tris[face].ravel()[order]] = (np.repeat(out[who], 3, axis=0) * need[:, None])[order]
        fix += step
        v, out, before, gap = v[who], out[who], miss, gap[who]
    return fix


def outwards(co):
    """Level directions away from the middle of her trunk, which is where people look from."""
    return tailoring.unit(np.stack([co[:, 0], co[:, 1] + 0.006, np.zeros(len(co))], 1))


def soften(fix, sheet, threads, rounds: int = 8):
    """Spreads a movement of the points `sheet` to those around them."""
    a, b, degree = threads
    size = lambda x: np.linalg.norm(x, axis=1, keepdims=True)
    for _ in range(rounds):
        mean = np.stack([np.bincount(a, weights=fix[b, k], minlength=len(fix)) for k in range(3)], 1) / degree
        fix = np.where(sheet[:, None] & (size(mean) > size(fix)), mean, fix)
    return fix


def settle_collar(worn, paths):
    """
    Last changes of the blouse. Its star collar is what hangs free in it. `Tuck_Torso_Waist` lays the collar on the blouse without
    cutting into it: the silk below goes down to the skin, and the faces of the collar rise until they clear the rest of it. The
    points on her shoulders disappear in the puff sleeves, unless `Collar_Shoulders` brings them out again beside a vest.
    `Lift_Collar` takes the collar over the edges of the corsets in `paths` on a full figure.
    """
    base, tris, out = worn.base, worn.tris, worn.out
    sheet = (worn.flat == worn.flat.max()) & ~worn.rigid              # the lining lies lower
    silk = (worn.flat == 0.0) & ~worn.rigid
    over, under = tris[sheet[tris].all(1)], tris[silk[tris].all(1)]
    star = np.nonzero(worn.rigid & (worn.flat > 0.0))[0]
    around = np.nonzero(sheet)[0]

    def finish(fix):
        """Spreads a lift to the points around it, to the lining and to the star."""
        fix = soften(fix, sheet, worn.threads)
        lining, cloth = worn.mates
        fix[lining] = fix[cloth]
        if len(star):
            near = around[np.linalg.norm(base[around] - base[star].mean(0), axis=1) < 0.030]
            fix[star] = fix[near[np.linalg.norm(fix[near], axis=1).argmax()]]
        return fix

    # Flat, for vests and coats
    flat = base + worn.tucks["Tuck_Torso_Waist"]
    lower = (worn.flat > 0.0) & ~sheet & ~worn.rigid                    # the lining follows later, so that it stays under the cloth
    beside = (smoothstep(*SHOULDER, np.abs(base[:, 0]) - 0.022 * lower) * smoothstep(1.208, 1.224, base[:, 2]) * (worn.flat > 0.0))[:, None]
    lines = np.sort(np.concatenate([over[:, [0, 1]], over[:, [1, 2]], over[:, [2, 0]]]), axis=1)
    lines, often = np.unique(lines, axis=0, return_counts=True)
    edge = np.unique(lines[often == 1])
    # The sides of the long points move in, away from the armpits. The points on her shoulders fold up towards the neck, or they
    # would span the hollow in front of her arm and come out there.
    wide = np.nonzero((worn.flat > 0.0) & ~worn.rigid & (np.abs(base[:, 0]) > 0.108) & (base[:, 2] < 1.245))[0]
    near = flat[wide]
    near[:, 0] = np.sign(near[:, 0]) * np.minimum(np.abs(near[:, 0]), 0.104 + 0.35 * np.maximum(np.abs(near[:, 0]) - 0.104, 0.0))
    near, out_there, _, _ = worn.form.whole.near(near)
    flat[wide] = near + out_there * worn.flat[wide, None]
    fold = 0.9 * smoothstep(0.128, 0.146, np.abs(base[:, 0])) * smoothstep(1.205, 1.228, base[:, 2]) * ((worn.flat > 0.0) & ~worn.rigid)
    neck = edge[(base[edge, 2] > 1.262) & (np.abs(base[edge, 0]) < 0.134)]
    for i in np.nonzero(fold)[0]:
        flat[i] += fold[i] * (flat[neck[np.linalg.norm(base[neck] - base[i], axis=1).argmin()]] - flat[i])
    edge = flat[edge]
    trunk = silk & (np.abs(base[:, 0]) < 0.145)                       # not the sleeves, which a coat takes in
    under = under[trunk[under].all(1)]
    here = np.nonzero(trunk)[0]
    here = here[tailoring._covered(flat[here] - out[here] * 0.006, out[here], flat, over, 0.030)]
    inside = np.array([np.linalg.norm(edge - flat[i], axis=1).min() for i in here])
    down = worn.skin[here] + out[here] * 0.0004 - flat[here]
    flat[here] += smoothstep(0.005, 0.016, inside)[:, None] * down
    points = np.concatenate([flat[trunk], flat[under].mean(1)])
    ways = np.concatenate([out[trunk], tailoring.unit(out[under].mean(1))])
    rise = lift_over(flat, over, points, ways, OVER_SILK)
    lining = worn.mates[0]
    keep = flat[lining].copy()
    flat += finish(rise)
    flat[lining] = keep
    worn.write("Tuck_Torso_Waist", flat - base)
    worn.write("Collar_Shoulders", (base - flat) * beside)

    # Lifted, for corsets
    form, lift, source = worn.form, np.zeros_like(base), ""
    looks = [{"Body_Bust_Size": 1.0}, {"Body_Fat_Mass": 1.0}, {"Body_Bust_Size": 0.5, "Body_Fat_Mass": 0.5}] + [mix for _, mix in worn.stacks]
    below = []
    for path in paths:
        co, faces, moves = read_worn(path)
        near = np.nonzero((co[:, 2] > 1.06) & (co[:, 2] < 1.27))[0]
        q, n, _, _ = form.whole.near(co[near])
        near = near[((co[near] - q) * n).sum(1) < ORNAMENT]
        near = near[tailoring._covered(co[near], outwards(co[near]), base, over, 0.050)]
        below.append((co[near], {name: move[near] for name, move in moves.items()}))
    for mix in looks:
        share = min(1.0, sum(FULL.get(name, 0.0) * w for name, w in mix.items()))
        if share < 0.05:
            continue
        now = base + sum(worn.delta[name] * w for name, w in mix.items())
        corset = np.concatenate([co + sum(moves[name] * w for name, w in mix.items()) for co, moves in below])
        fix = lift_over(now, over, corset, outwards(corset), OVER_CORSET) / share
        if np.linalg.norm(fix, axis=1).max() > np.linalg.norm(lift, axis=1).max():
            source = " + ".join(mix)
        lift = np.where(np.linalg.norm(fix, axis=1, keepdims=True) > np.linalg.norm(lift, axis=1, keepdims=True), fix, lift)
    worn.write("Lift_Collar", finish(lift))
    for what, move in (("to lie flat", rise), ("over the corsets on a full figure", lift)):
        size = np.linalg.norm(move, axis=1) * 1000.0
        print(f"[Starbloom] star collar {what}: rises at {int((size > 0.1).sum())} points, by {np.median(size[size > 0.1]) if (size > 0.1).any() else 0.0:.1f} mm "
              f"on average and {size.max():.1f} mm at most, near {np.round(base[size.argmax()], 3)} {source if move is lift else ''}")


def _garments(repo: str) -> list:
    """Id, slot and file of all finished garments."""
    with open(os.path.join(repo, "data/garments/manifest_skinned_garments.json"), "r", encoding="utf-8") as fh:
        return [(item["id"], item["slot"], os.path.join(repo, item["glb_path"].removeprefix("res://"))) for item in json.load(fh)["items"]]


def corsets(repo: str, without=()):
    """Files of the finished corsets and vests."""
    return [path for name, slot, path in _garments(repo) if slot == "MID_TOP" and name not in without]


def finished(repo: str, starts):
    """The garments whose ids start like this, with their files."""
    return [(start, path) for start in starts for name, _slot, path in _garments(repo) if name.startswith(start)]


def room_under(form, paths):
    """
    How far from the axis the skirt may reach under every one of the corsets. Below its hem each of them lets it spread, in a
    soft curve, because the layers have their points at different heights.
    """
    room = np.full((tucks.N_Z, tucks.N_ANG), np.inf)
    for path in paths:
        inside = tucks.measure(form, tucks.read_glb_surface(path), False)
        inside[int(1.12 / tucks.Z_STEP):] = np.nan                     # only the part around the waist and hips
        for column in inside.T:
            have = np.nonzero(np.isfinite(column))[0]
            if not len(have):
                column[:] = np.inf
                continue
            hem = have[0]
            column[:] = np.interp(np.arange(len(column)), have, column[have])
            deep = tucks.Z_STEP * (hem - np.arange(hem))
            column[:hem] = column[hem] + FLARE * (deep - EASE * (1.0 - np.exp(-deep / EASE)))
        room = np.minimum(room, inside)
    return room - CORSET_GAP


def width_of_skirt(form, points, faces):
    """The widest cloth at every height and angle. It never gets less further down, so the edge of a petal leaves no step."""
    width = tucks.measure(form, tailoring.BVHTree.FromPolygons(points, faces), True)
    tucks.close_gaps(width, 0.3)
    width = np.maximum.accumulate(np.nan_to_num(width, nan=0.0)[::-1], axis=0)[::-1]
    width = np.max([np.roll(width, k, axis=1) for k in (-1, 0, 1)], axis=0)
    return tucks.blur(width, 0.8)


def layer_of_pieces(obj, built, layers):
    """The layer of every point. Points were merged since the cloth was built, so each connected piece asks the built points near it."""
    here = np.array([v.co[:] for v in obj.data.vertices])
    near = np.array([np.linalg.norm(built - p, axis=1).argmin() for p in here])
    piece, out = pieces(obj), np.zeros(len(here), dtype=int)
    for p in np.unique(piece):
        out[piece == p] = np.bincount(layers[near[piece == p]] + 1).argmax() - 1
    return out


def room_below(v, n, cloth, tris, reach: float):
    """How far the cloth lies over each of the points v in its direction n, and nan where there is none."""
    tree = tailoring.BVHTree.FromPolygons([tailoring.Vector(p) for p in cloth], tris.tolist())
    hits = [tree.ray_cast(tailoring.Vector(p + d * 0.0001), tailoring.Vector(d), reach)[3] for p, d in zip(v, n)]
    return np.array([np.nan if hit is None else hit for hit in hits])


def sink(rest, now, inner, outer, gap: float, rounds: int = 12, as_before: bool = False):
    """
    How far the points of the triangles `inner` have to move towards the middle, so that this cloth lies `gap` below the triangles
    `outer` wherever they hide it in the shape `rest`. `as_before`: no deeper below it than in that shape, and `gap` is measured
    straight through the cloth, so on the flat top of full hips the layers go further apart.
    """
    n = 4
    parts = np.array([(i, k, n - i - k) for i in range(n + 1) for k in range(n + 1 - i)]) / n      # places on a triangle
    place = lambda co: np.einsum("pk,tkx->tpx", parts, co[inner]).reshape(-1, 3)
    corners, share = np.repeat(inner, len(parts), axis=0), np.tile(parts, (len(inner), 1))
    at = place(rest)
    room = room_below(at, outwards(at), rest, outer, 0.080)
    hidden = np.nonzero(np.isfinite(room))[0]
    corners, share, fix = corners[hidden], share[hidden], np.zeros_like(now)
    if as_before:
        def steep(co):
            side = tailoring.unit(np.cross(co[inner[:, 1]] - co[inner[:, 0]], co[inner[:, 2]] - co[inner[:, 0]]))
            return np.repeat(np.maximum(np.hypot(side[:, 0], side[:, 1]), 0.30), len(parts))[hidden]
        gap = np.minimum(gap, 0.9 * room[hidden] * steep(rest)) / steep(now)
    for _ in range(rounds):
        at = place(now + fix)[hidden]
        way = outwards(at)
        who, short, _, _ = tailoring._peeps(at, way, now, outer, gap, 0.080, 0.030)
        if not len(who) or short.max() < 1e-4:
            break
        need = (0.9 * short[:, None] * share[who] / (share[who] ** 2).sum(1, keepdims=True)).ravel()
        order = np.argsort(need)
        step = np.zeros_like(now)
        step[corners[who].ravel()[order]] = (np.repeat(way[who], 3, axis=0) * need[:, None])[order]
        fix -= step
    return fix


def share_out(moves, mix, fix):
    """Adds a correction for the figure `mix` to its sliders, and more of it to those that move a point further."""
    size = {name: np.linalg.norm(moves[name], axis=1) + 0.0005 for name in mix}
    whole = sum(w * size[name] for name, w in mix.items())
    for name in mix:
        moves[name] += fix * (size[name] / whole)[:, None]


def write_moves(obj, base, moves):
    for name, move in moves.items():
        obj.data.shape_keys.key_blocks[name].data.foreach_set("co", (base + move).reshape(-1))


def height_on(ref, mix):
    """A function for the height of a point over the skin of the figure `mix`, and the direction out of it."""
    body = ref.basis_co + sum(w * ref.morph_deltas[name] for name, w in mix.items())
    skin = tailoring.BVHTree.FromPolygons([tailoring.Vector(p) for p in body], ref.tris)

    def height(p):
        loc, n, _i, _d = skin.find_nearest(p, 0.060)
        return (1.0, np.zeros(3)) if loc is None else ((tailoring.Vector(p) - loc).dot(n), np.array(n))
    return height


def keep_order(obj, ref, names, layers, figures):
    """
    The rows of a layer lie far apart, and where a full figure bends the cloth between them, an inner layer could come through the
    one above it. There it goes down, but not into the skin. `layers` as in `add_corset_tuck`, `figures` = mixtures of sliders.
    """
    base, moves = read_moves(obj, names)
    obj.data.calc_loop_triangles()
    tris = np.array([tuple(t.vertices) for t in obj.data.loop_triangles])
    tris = tris[(layers[tris] >= 0).all(1)]
    for mix in figures:
        most, count, height = 0.0, 0, height_on(ref, mix)
        for layer in range(1, layers.max() + 1):
            now = base + sum(moves[name] * w for name, w in mix.items())
            down = sink(base, now, tris[(layers[tris] == layer).all(1)], tris[(layers[tris] < layer).all(1)], LAYER_GAP_WORN, as_before=True)
            for i in np.nonzero((down != 0.0).any(1))[0]:
                over, n = height(now[i] + down[i])
                down[i] += n * max(0.0, min(LEAST_OVER_SKIN, height(now[i])[0]) - over)
            share_out(moves, mix, down)
            most, count = max(most, np.linalg.norm(down, axis=1).max()), count + int((down != 0.0).any(1).sum())
        print(f"[Starbloom] {obj.name}: {count} points go down below the next layer by up to {most * 1000:.1f} mm for {' + '.join(mix)}")
    write_moves(obj, base, moves)


def lift_collar(obj, ref, names, collar, below, star, pairs, figures):
    """
    The collar of the gown stays outside of what it hides. `collar`, `below` and `star` are True for the points of the collar, of
    the cloth under it, and of the brooch on it. `pairs` = points of its lining, and the points of the cloth they belong to.
    """
    base, moves = read_moves(obj, names)
    obj.data.calc_loop_triangles()
    tris = np.array([tuple(t.vertices) for t in obj.data.loop_triangles])
    ends = np.array([tuple(e.vertices) for e in obj.data.edges])
    a, b = np.concatenate([ends[:, 0], ends[:, 1]]), np.concatenate([ends[:, 1], ends[:, 0]])
    threads = a, b, np.maximum(np.bincount(a, minlength=len(base)), 1)[:, None]
    nearest = lambda among, points: among[[np.linalg.norm(base[among] - p, axis=1).argmin() for p in points]]
    mine = np.nonzero(collar)[0]
    lining, cloth = (nearest(mine, np.array([p[:] for p in side])) for side in zip(*pairs))
    for move in moves.values():
        move[lining] = move[cloth]
    sheet = collar.copy()
    sheet[lining] = False
    over, under = tris[sheet[tris].all(1)], tris[below[tris].all(1)]
    under = under[base[under][:, :, 2].min(1) > 1.05]
    n = 4
    parts = np.array([(i, k, n - i - k) for i in range(n + 1) for k in range(n + 1 - i)]) / n
    place = lambda co: np.einsum("pk,tkx->tpx", parts, co[under]).reshape(-1, 3)
    at = place(base)
    way = np.array([ref.bvh.find_nearest(p)[1][:] for p in at])
    room = room_below(at, way, base, over, 0.050)
    hidden = np.isfinite(room)
    way, gap = way[hidden], np.minimum(OVER_SLEEVE, 0.8 * room[hidden])
    for mix in figures:
        now = base + sum(moves[name] * w for name, w in mix.items())
        fix = lift_over(now, over, place(now)[hidden], way, gap)
        height = height_on(ref, mix)
        for i in np.nonzero(sheet)[0]:                                 # the tests take a fold of the skin beside a point for skin over it
            high, n = height(now[i] + fix[i])
            fix[i] += n * max(0.0, 0.0006 - high)
        fix = soften(fix, sheet, threads)
        fix[lining] = fix[cloth]
        near = np.nonzero(sheet & (np.linalg.norm(base - base[star].mean(0), axis=1) < 0.030))[0]
        fix[star] = fix[near[np.linalg.norm(fix[near], axis=1).argmax()]]
        share_out(moves, mix, fix)
        size = np.linalg.norm(fix, axis=1) * 1000.0
        if size.max() > 1.0:
            print(f"[Starbloom] {obj.name}: the collar rises by up to {size.max():.1f} mm near {np.round(base[size.argmax()], 3)} for {' + '.join(mix)}")
    write_moves(obj, base, moves)


def lift_shoulders(worn, files, figures):
    """
    The shoulder piece of the cape stays outside of what it hides. `files` = the finished garments that can be worn under it, each
    with the keys that the game sets in them then. The veils of the same cape count as well. Beside the long points at the back,
    where the cloth turns away into the hollow behind her arm, it cannot rise far enough: there the veils go in.
    """
    base, form = worn.base, worn.form
    lining, over_it = worn.mates
    soft = (worn.flat == worn.flat.max()) & ~worn.rigid
    cloth, (a, b, _) = np.zeros(len(base), dtype=bool), worn.threads
    cloth[over_it], count = True, 0
    while cloth.sum() > count:                                         # all that hangs together with what has a lining
        count = cloth.sum()
        cloth[a[cloth[b] & soft[a] & soft[b]]] = True
    sheet = np.nonzero(cloth)[0]
    turned = np.nonzero(soft & ~cloth)[0]                               # the collar on it follows the cloth below, and so does the star
    star = np.nonzero(worn.rigid)[0]
    beside = lambda points: sheet[[np.linalg.norm(base[sheet] - p, axis=1).argmin() for p in points]]
    holds, clasp = beside(base[turned]), beside(base[star].mean(0)[None])[0]
    over = worn.tris[cloth[worn.tris].all(1)]
    n = 3
    parts = np.array([(i, k, n - i - k) for i in range(n + 1) for k in range(n + 1 - i)]) / n
    place = lambda co, faces: np.einsum("pk,tkx->tpx", parts, co[faces]).reshape(-1, 3)
    below = []
    for points, faces, moves, set_keys in files + [worn.others + ((),)]:
        rest = points + sum((moves[key] for key in set_keys if key in moves), np.zeros_like(points))
        faces = faces[rest[faces][:, :, 2].min(1) > 1.06]
        at = place(rest, faces)
        _q, way, _, _ = form.whole.near(at)
        room = room_below(at, way, base, over, 0.050)
        hidden = np.isfinite(room)
        below.append((at[hidden], way[hidden], np.minimum(OVER_SLEEVE, 0.8 * room[hidden]), {name: place(moves[name], faces)[hidden] for name in worn.delta}))
    at, way, gap = (np.concatenate([x[k] for x in below]) for k in range(3))
    slides = {name: np.concatenate([x[3][name] for x in below]) for name in worn.delta}
    upper, flap = np.isin(np.arange(len(base)), turned), worn.tris[np.isin(worn.tris, turned).all(1)]
    on = place(base, over)                                              # what the turned collar hides of the shoulder piece
    up = form.whole.near(on)[1]
    room = room_below(on, up, base, flap, 0.030)
    hidden = np.isfinite(room)
    for mix in figures:
        now = base + sum(worn.delta[name] * w for name, w in mix.items())
        fix = lift_over(now, over, at + sum(slides[name] * w for name, w in mix.items()), way, gap, deep=0.032)
        fix = soften(fix, cloth, worn.threads)
        fix[lining], fix[turned], fix[star] = fix[over_it], fix[holds], fix[clasp]
        fix += soften(lift_over(now + fix, flap, place(now + fix, over)[hidden], up[hidden], np.minimum(0.0016, 0.8 * room[hidden])), upper, worn.threads)
        share_out(worn.delta, mix, fix)
        size = np.linalg.norm(fix, axis=1) * 1000.0
        if size.max() > 1.0:
            print(f"[Starbloom] shoulder piece of the cape: rises by up to {size.max():.1f} mm near {np.round(base[size.argmax()], 3)} for {' + '.join(mix)}")
    for name, move in worn.delta.items():
        worn.write(name, move)
    whole, moves = read_moves(worn.obj, list(worn.delta))
    veil = worn.others[1]
    veil = veil[(whole[veil][:, :, 1].max(1) < -0.030) & (whole[veil][:, :, 2].min(1) > 1.06)]
    for mix in figures:
        down = sink(whole, whole + sum(moves[name] * w for name, w in mix.items()), veil, worn.mine[over], 0.0030)
        share_out(moves, mix, down)
        size = np.linalg.norm(down, axis=1) * 1000.0
        if size.max() > 1.0:
            print(f"[Starbloom] veils of the cape: go in by up to {size.max():.1f} mm near {np.round(whole[size.argmax()], 3)} for {' + '.join(mix)}")
    write_moves(worn.obj, whole, moves)


def add_saddle_key(obj, sewn, out=0.046, shorter=0.30, closer=0.24):
    """`Saddle_Hips`: in the saddle the cloth beside her hips spans from the chain in front of the thigh to the chain behind
    it. This key makes it round there, all layers alike, or her thigh would come through. The front of the skirt lies along
    her thighs: it is gathered a little, or it would stand out past the chest of the horse."""
    moves = np.zeros((len(obj.data.vertices), 3))
    for v, cloth in zip(obj.data.vertices, sewn):
        x, y, z = v.co
        r = math.hypot(x, y)
        side = abs(math.degrees(math.atan2(x, y)))                         # 0 in front, 180 behind
        share = smoothstep(0.970, 0.895, z) * smoothstep(0.600, 0.740, z) * smoothstep(22.0, 62.0, side) * smoothstep(174.0, 142.0, side)
        if cloth and r > 0.03:
            front = smoothstep(104.0, 58.0, side) * smoothstep(0.880, 0.620, z)
            wide = out * share - closer * front * r
            moves[v.index] = (wide * x / r, wide * y / r, shorter * front * max(0.0, 0.880 - z))
    tucks.add_key(obj, "Saddle_Hips", moves)


def add_corset_tuck(obj, ref, form, moving, layers, paths):
    """
    `moving` is False for the bow, which sits on the corset. `layers` = the number of its layer for every point, counted from the
    outside, and -1 for what belongs to none.
    """
    points = [v.co.copy() for v in obj.data.vertices]
    obj.data.calc_loop_triangles()
    faces = [tuple(t.vertices) for t in obj.data.loop_triangles if all(moving[i] for i in t.vertices)]
    width, room = width_of_skirt(form, points, faces), room_under(form, paths)

    def flat(d, skin, height, phi):
        """All layers move closer together in the same way, so that they keep their order."""
        have, may = tucks.look_up(width, height, phi) - skin, max(tucks.look_up(room, height, phi) - skin, tucks.LEAST_ROOM_M)
        return d * (1.0 - float(smoothstep(*TUCK_Z, height)) * (1.0 - may / have)) if 0.0 < may < have and d > 0.0 else d

    moves = np.array([tucks.move_over_skin(ref, form, co, flat) if moving[i] and co.z > TUCK_Z[0] else (0.0, 0.0, 0.0) for i, co in enumerate(points)])
    # The rows of a layer lie far apart, and between them it would come through the one above it
    rest = np.array([co[:] for co in points])
    tris = np.array([tuple(t.vertices) for t in obj.data.loop_triangles])
    tris = tris[(layers[tris] >= 0).all(1) & (rest[tris][:, :, 2].max(1) > TUCK_Z[1])]
    figures = [0.0] + [sum(read_moves(obj, names)[1].values()) for names in HEAVY]
    for layer in range(1, layers.max() + 1):
        down = np.zeros_like(rest)
        for figure in figures:                                         # the key is the same on every figure
            down += sink(rest, rest + figure + moves + down, tris[(layers[tris] == layer).all(1)], tris[(layers[tris] < layer).all(1)], LAYER_GAP)
        print(f"[Starbloom] {obj.name}: layer {layer} goes down by up to {np.linalg.norm(down, axis=1).max() * 1000:.1f} mm at {int((down != 0.0).any(1).sum())} points")
        moves += down
    tucks.add_key(obj, "Tuck_Corset", moves)
