"""Builds the princess's living face: her own face with shapes for blinking, laughing, wincing and speaking.

Her locked model stays as it is. This script reads the face out of base_princess.glb, carries the face shapes of the CC0
seed model (raw_seed/seed_vroid_v1.vrm), from which her face was made, over to it, and writes princess_living_face.glb.
The game puts that face on her when she is built (scripts/character/princess_living_face.gd).

    <python with numpy> build_living_face.py            (Blender's own Python has numpy)

What is added to the 42 shapes that the sliders use:
    Expr_*                 eyes and mouth, one shape for each movement (SHAPES, and the two rows of teeth that meet)
    mat_mouth_line         a thin line along the lips. It has no width while the mouth is shut and grows as it opens.
    mat_sweat              a drop of sweat on her left cheek. It is a mere point until Expr_Sweat lets it grow, and
                           Expr_Sweat_Run lets it run down.
    second UV of mat_face  1 where the lips turn inwards: her shader paints these places dark while the mouth is open
"""
import json
import os
import struct
import sys
from collections import Counter, defaultdict

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "characters", "princess_base"))
OUT = os.path.join(ROOT, "princess_living_face.glb")

# Name in the game -> shape of the seed
SHAPES = {
    "Expr_Blink_L": "EYE_Close_L", "Expr_Blink_R": "EYE_Close_R",
    "Expr_Joy_L": "EYE_Joy_L", "Expr_Joy_R": "EYE_Joy_R",
    "Expr_Eye_Wide": "EYE_Surprised", "Expr_Eye_Angry": "EYE_Angry", "Expr_Eye_Sorrow": "EYE_Sorrow",
    "Expr_Mouth_A": "MTH_A", "Expr_Mouth_I": "MTH_I", "Expr_Mouth_U": "MTH_U", "Expr_Mouth_E": "MTH_E", "Expr_Mouth_O": "MTH_O",
    "Expr_Mouth_Joy": "MTH_Joy", "Expr_Mouth_Fun": "MTH_Fun", "Expr_Mouth_Angry": "MTH_Angry", "Expr_Mouth_Sorrow": "MTH_Sorrow",
}
# Two more mouths, mixed from the shapes above, in which the rows of teeth meet
TEETH_SHUT = {
    "Expr_Mouth_Grit": {"MTH_E": 1.15, "MTH_A": 0.24, "MTH_Angry": 0.30},
    "Expr_Mouth_Grin": {"MTH_Fun": 1.0, "MTH_E": 0.62},
}
TEETH_GAP = 0.0006
# The wide mouth of a battle cry. It is one shape of its own, because open mouths that add up to more than 1 bring the lower
# teeth out again, upside down.
WIDE_OPEN = {"Expr_Mouth_Shout": {"MTH_A": 0.9, "MTH_E": 0.2, "MTH_Joy": 0.45}}
# What shows in the open mouth: how far the upper teeth reach below the upper lip in the middle of the mouth (metres), and up
# to which share of the opening the tongue reaches
INSIDE = {
    "Expr_Mouth_A": (0.0040, 0.42), "Expr_Mouth_I": (0.0010, 0.10), "Expr_Mouth_U": (0.0010, 0.20), "Expr_Mouth_E": (0.0030, 0.35),
    "Expr_Mouth_O": (0.0025, 0.36), "Expr_Mouth_Joy": (0.0062, 0.46), "Expr_Mouth_Sorrow": (0.0015, 0.30),
    "Expr_Mouth_Shout": (0.0060, 0.42),
}

# From the seed to her: size in x, y and z, then the shift in height. Her face is the seed's face, a little larger.
SEED_TO_HER = np.array([[1.02409, 0.0, 0.0], [0.0, 1.02689, 0.0], [0.0, 0.00114, 1.0242], [0.0, -0.04244, 0.0]])

PAIRS = {  # her surface -> surface of the seed
    "mat_face_mouth": "FaceMouth", "mat_eye_white": "EyeWhite", "mat_face_eyeline": "FaceEyeline", "mat_face_eyelash": "FaceEyelash",
    "mat_face_brow": "FaceBrow", "mat_eye_iris": "EyeIris", "mat_eye_highlight": "EyeHighlight", "mat_face": "Face_00", "mat_eye_extra": "EyeExtra",
}

# The line along the lips: widest width of each half and least width in metres, how far it stands before the skin, and the opening at which it is full
LINE_UP, LINE_DOWN, LINE_CORNER, LINE_BEFORE, LINE_FULL_AT = 0.0020, 0.0014, 0.0006, 0.0004, 0.005
LINE_SHUT_CORNER = 0.0020  # so much wider at corners that hardly open, as with clenched teeth: there a fold of skin would show
LINE_POINTS = 28

# The drop of sweat: where it hangs (x from the middle of the face, height), how far it runs down, half its width, its height
SWEAT_AT, SWEAT_RUN, SWEAT_WIDE, SWEAT_HIGH = (0.047, 1.4335), 0.013, 0.0040, 0.0125
SWEAT_NAMES = ["Expr_Sweat", "Expr_Sweat_Run"]
SWEAT_RINGS = [  # how large, how far before the skin (metres), colour
    (1.0, 0.0006, (0.30, 0.47, 0.66)), (0.80, 0.0012, (0.30, 0.47, 0.66)), (0.80, 0.0012, (0.66, 0.87, 0.98)),
    (0.42, 0.0021, (0.86, 0.96, 1.0)), (0.0, 0.0023, (0.97, 1.0, 1.0)),
]
SWEAT_POINTS = 18

KIND = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# =====================================================================================================================
# Reading
# =====================================================================================================================
class Glb:
    def __init__(self, path):
        with open(path, "rb") as f:
            raw = f.read()
        size = struct.unpack("<I", raw[12:16])[0]
        self.j = json.loads(raw[20 : 20 + size])
        self.bin = raw[28 + size :]

    def get(self, i):
        a = self.j["accessors"][i]
        wide, kind = WIDE[a["type"]], np.dtype(KIND[a["componentType"]])
        if "bufferView" in a:
            v = self.j["bufferViews"][a["bufferView"]]
            at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or wide * kind.itemsize
            raw = np.frombuffer(self.bin, "u1", count=step * (a["count"] - 1) + wide * kind.itemsize, offset=at)
            out = np.lib.stride_tricks.as_strided(raw, (a["count"], wide * kind.itemsize), (step, 1)).copy().view(kind).reshape(a["count"], wide)
        else:
            out = np.zeros((a["count"], wide), kind)
        if "sparse" in a:
            s = a["sparse"]
            vi, vv = s["indices"], s["values"]
            bi, bv = self.j["bufferViews"][vi["bufferView"]], self.j["bufferViews"][vv["bufferView"]]
            idx = np.frombuffer(self.bin, KIND[vi["componentType"]], s["count"], bi.get("byteOffset", 0) + vi.get("byteOffset", 0))
            val = np.frombuffer(self.bin, kind, s["count"] * wide, bv.get("byteOffset", 0) + vv.get("byteOffset", 0)).reshape(-1, wide)
            out[idx] = val
        return out

    def surfaces(self, mesh_name):
        """The names of the shapes, and every surface: its arrays, its triangles and how each shape moves it."""
        m = next(m for m in self.j["meshes"] if m["name"] == mesh_name)
        names = m.get("extras", {}).get("targetNames") or m["primitives"][0]["extras"]["targetNames"]
        out = []
        for p in m["primitives"]:
            out.append({
                "mat": self.j["materials"][p["material"]]["name"],
                "arrays": {k: self.get(i) for k, i in p["attributes"].items()},
                "faces": self.get(p["indices"]).reshape(-1, 3).astype(int),
                "moves": [self.get(t["POSITION"]) for t in p.get("targets", [])],
                "turns": [self.get(t["NORMAL"]) for t in p.get("targets", [])],
            })
        return names, out


# =====================================================================================================================
# Carrying the shapes over
# =====================================================================================================================
def closest(points, tri):
    """For every point the closest place on the triangles (any number of dimensions): which triangle, and its weights."""
    a, ab, ac, bc = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0], tri[:, 2] - tri[:, 1]
    d00, d01, d11, d22 = (ab * ab).sum(1), (ab * ac).sum(1), (ac * ac).sum(1), (bc * bc).sum(1)
    flat = np.maximum(d00 * d11 - d01 * d01, 1e-24)
    which, weights = np.zeros(len(points), int), np.zeros((len(points), 3))
    for i, p in enumerate(points):
        ap = p - a
        d20, d21 = (ap * ab).sum(1), (ap * ac).sum(1)
        v, w = (d11 * d20 - d01 * d21) / flat, (d00 * d21 - d01 * d20) / flat
        inside = (v >= 0.0) & (w >= 0.0) & (v + w <= 1.0)
        t1 = np.clip(d20 / np.maximum(d00, 1e-24), 0.0, 1.0)
        t2 = np.clip(d21 / np.maximum(d11, 1e-24), 0.0, 1.0)
        t3 = np.clip(((p - tri[:, 1]) * bc).sum(1) / np.maximum(d22, 1e-24), 0.0, 1.0)
        zero = np.zeros_like(v)
        tries = np.stack([
            np.where(inside[:, None], np.stack([1.0 - v - w, v, w], 1), np.stack([1.0 - t1, t1, zero], 1)),
            np.stack([1.0 - t1, t1, zero], 1), np.stack([1.0 - t2, zero, t2], 1), np.stack([zero, 1.0 - t3, t3], 1),
        ], 1)
        off = ((np.einsum("nkj,njd->nkd", tries, tri) - p) ** 2).sum(2)
        n, k = np.unravel_index(np.argmin(off), off.shape)
        which[i], weights[i] = n, tries[n, k]
    return which, weights


def carry_over(hers, seed):
    """Where each vertex of her surface lies on the seed. The painted picture (UV) counts more than the place, because her lips
    were pressed together and moved forward by up to 3 mm. A vertex on the edge of the shut lips finds the lip that it belongs to
    through its triangles: both edges lie on the same line, but one goes up with the upper lip and the other one down."""
    def aim(place, uv):
        return np.hstack([0.2 * place, 0.3 * uv])

    tri, corners, at = [], [], 0
    for s in seed:
        place = np.hstack([s["arrays"]["POSITION"], np.ones((len(s["arrays"]["POSITION"]), 1))]) @ SEED_TO_HER
        tri.append(aim(place, s["arrays"]["TEXCOORD_0"])[s["faces"]])
        corners.append(s["faces"] + at)
        at += len(place)
    tri, corners = np.concatenate(tri), np.concatenate(corners)
    around = defaultdict(set)
    for t, c in enumerate(corners):
        for v in c:
            around[v].add(t)
    points = aim(hers["arrays"]["POSITION"].astype(float), hers["arrays"]["TEXCOORD_0"].astype(float))
    middles = points[hers["faces"]].mean(1)
    hit, _ = closest(middles, tri)
    mine = defaultdict(list)
    for t, c in enumerate(hers["faces"]):
        for v in c:
            mine[v].append(t)
    which, weights = np.zeros(len(points), int), np.tile([1.0, 0.0, 0.0], (len(points), 1))
    for v, ts in mine.items():
        near = np.array(sorted({q for t in ts for c in corners[hit[t]] for q in around[c]}))
        n, _ = closest((points[v] + 0.2 * (middles[ts].mean(0) - points[v]))[None], tri[near])
        which[v] = near[n[0]]
        _, w = closest(points[v][None], tri[[which[v]]])
        weights[v] = w[0]
    off = np.linalg.norm(np.einsum("nj,njd->nd", weights, tri[which]) - points, axis=1)
    return which, weights, off


def seed_moves(seed, names, shape, which, weights):
    k = next(i for i, n in enumerate(names) if n.endswith("Fcl_" + shape))
    raw = np.concatenate([s["moves"][k][s["faces"]] for s in seed]).astype(float)
    return np.einsum("nj,njd->nd", weights, raw[which]) @ SEED_TO_HER[:3]


# =====================================================================================================================
# Lips and teeth
# =====================================================================================================================
def rims_of_the_mouth(skin, wide_open):
    """The edges of the upper and of the lower lip, each from her right corner of the mouth to her left one, as vertex numbers,
    and all vertices at the edge of the opening."""
    p, faces = skin["arrays"]["POSITION"], skin["faces"]
    places = {}
    same = np.array([places.setdefault(tuple(np.round(x * 1e5).astype(int)), len(places)) for x in p])
    count = Counter(tuple(sorted((t[a], t[b]))) for t in same[faces] for a, b in ((0, 1), (1, 2), (2, 0)) if t[a] != t[b])
    edge = {v for e, n in count.items() if n == 1 for v in e}
    lips = [v for v in range(len(p)) if same[v] in edge and abs(p[v][0]) < 0.018 and 1.41 < p[v][1] < 1.42 and p[v][2] < -0.08]
    up = sorted((v for v in lips if wide_open[v][1] > 0.004), key=lambda v: p[v][0])
    down = sorted((v for v in lips if wide_open[v][1] < -0.004), key=lambda v: p[v][0])
    return up, down, lips


def along(values, xs, at):
    return np.stack([np.interp(at, xs, values[:, i]) for i in range(values.shape[1])], 1)


def smooth(v):
    w = np.vstack([v[:1], v, v[-1:]])
    return np.stack([np.convolve(w[:, i], [0.25, 0.5, 0.25], "valid") for i in range(v.shape[1])], 1)


class Lips:
    """The two edges of the open mouth as one sees them from the front, at LINE_POINTS places from her right corner of the
    mouth to her left one. The upper lip is thick: its edge is where its underside turns into its front."""

    def __init__(self, skin, wide_open):
        p, normals = skin["arrays"]["POSITION"].astype(float), skin["arrays"]["NORMAL"].astype(float)
        up, down, whole = rims_of_the_mouth(skin, wide_open)
        places = {}
        same = np.array([places.setdefault(tuple(np.round(x * 1e5).astype(int)), len(places)) for x in p])
        first, near = {}, defaultdict(set)
        for v, k in enumerate(same):
            first.setdefault(k, v)
        for t in same[skin["faces"]]:
            for i in range(3):
                near[t[i]] |= {t[(i + 1) % 3], t[(i + 2) % 3]}
        rim = {same[v] for v in up}

        def front_of(v):
            """Three rings of points from the rim: there the underside of the upper lip turns into its front."""
            k, seen = same[v], set(rim)
            for _ in range(3):
                ways = [q for q in near[k] if q not in seen]
                seen |= near[k]
                k = min(ways, key=lambda q: np.linalg.norm(p[first[q]] - p[first[k]]) + np.linalg.norm((p + wide_open)[first[q]] - (p + wide_open)[first[k]]))
            return first[k]

        def is_front(v):
            """The lower lip has two edges, one behind the other. Open wide, the front one hangs down like a bow, the other lies above it."""
            (x, y), q = (p + wide_open)[v, :2], (p + wide_open)[down][:, :2]
            a, b = q[q[:, 0] < x - 1e-5], q[q[:, 0] > x + 1e-5]
            if not len(a) or not len(b):
                return True
            way = (b[None, :, 1] - a[:, None, 1]) / (b[None, :, 0] - a[:, None, 0])
            return y < (a[:, None, 1] + (x - a[:, None, 0]) * way).min() + 0.0003

        behind = [v for v in down if not is_front(v)]  # only near the corners
        near_middle = min(abs(p[v][0]) for v in behind)
        self.rim = up, [v for v in down if v in behind or abs(p[v][0]) < near_middle]
        down = [v for v in down if is_front(v)]
        self.up, self.down = sorted({front_of(v) for v in up}, key=lambda v: p[v][0]), down
        left = max(p[self.up][:, 0].min(), p[down][:, 0].min())
        right = min(p[self.up][:, 0].max(), p[down][:, 0].max())
        self.s = np.linspace(0.0, 1.0, LINE_POINTS)
        self.x, self.p = left + (right - left) * self.s, p
        self.facing = {}
        for side, vs in (("up", self.up), ("down", down)):
            n = smooth(smooth(along(normals[vs], p[vs][:, 0], self.x)))
            n[:, 1] = 0.0
            self.facing[side] = n / np.linalg.norm(n, axis=1, keepdims=True)
        # From the last of these places the edges run on to the two corners of the mouth, over one more vertex each.
        upper = sorted((v for v in whole if wide_open[v][1] > 0.0), key=lambda v: p[v][0])
        a, d = upper[0], upper[-1]
        b, c = (min((v for v in whole if lo < p[v][0] < hi), key=lambda v: wide_open[v][1]) for lo, hi in ((p[a][0], left), (right, p[d][0])))
        beyond = [v for v in self.up if p[a][0] < p[v][0] < left], [v for v in self.up if right < p[v][0] < p[d][0]]
        self.ends = {"up": ([a] + beyond[0], beyond[1] + [d]), "down": ([a, b], [c, d])}

    def edge(self, side, move=None):
        """Where the edge of this lip lies after the move."""
        vs = self.up if side == "up" else self.down
        q = self.p[vs] + (0.0 if move is None else move[vs])
        return smooth(smooth(along(q, self.p[vs][:, 0], self.x)))

    def near(self, side):
        vs = self.up if side == "up" else self.down
        return [vs[int(np.abs(self.p[vs][:, 0] - x).argmin())] for x in self.x]

    def around(self, side, move=None):
        """The edge of this lip from one corner of the mouth to the other."""
        q, (first, last) = self.p + (0.0 if move is None else move), self.ends[side]
        return np.vstack([q[first], self.edge(side, move), q[last]])

    def hole(self, move=None):
        """How high the hole between the lips is at each place."""
        q = self.p + (0.0 if move is None else move)
        above, below = (along(q[vs], self.p[vs][:, 0], self.x)[:, 1] for vs in self.rim)
        return smooth((above - below)[:, None])[:, 0]

    def turned_in(self, faces, wide_open):
        """1 for each vertex of the skin inside the edge of the open mouth, where the lips turn inwards, 0 for all others."""
        q, inside, outside = self.p + wide_open, np.zeros(len(self.p), bool), np.ones(len(self.p), bool)
        edges = [self.around(side, wide_open)[:, :2] for side in ("up", "down")]
        front = self.p[self.up + self.down + [v for side in self.ends.values() for end in side for v in end]]
        low, high = np.vstack(edges).min(0) - 0.001, np.vstack(edges).max(0) + 0.001
        for v in np.nonzero((q[:, 2] < 0.7 * self.p[self.up][:, 2].mean()) & (q[:, :2] > low).all(1) & (q[:, :2] < high).all(1))[0]:
            (x, y), far = q[v, :2], []
            for edge in edges:
                a, way = edge[:-1], np.diff(edge, axis=0)
                t = np.clip(((q[v, :2] - a) * way).sum(1) / (way ** 2).sum(1), 0.0, 1.0)[:, None]
                far.append(np.linalg.norm(a + t * way - q[v, :2], axis=1).min())
            between = np.interp(x, edges[1][:, 0], edges[1][:, 1]) < y < np.interp(x, edges[0][:, 0], edges[0][:, 1])
            on_edge = np.linalg.norm(front - self.p[v], axis=1).min() < 0.0002
            inside[v] = between and min(far) > (0.00025 if on_edge else 0.00002)
            outside[v] = not between and min(far) > 0.0005
        for t in faces[outside[faces].any(1)]:  # one inner vertex belongs to the skin of the chin, too
            inside[t] = False
        return inside.astype(float)


def mouth_line(lips, moves):
    """A ribbon around the opening, one half along each lip. Each shape widens it by how far it opens the mouth there."""
    sides, wide_open = {"up": LINE_UP, "down": LINE_DOWN}, moves["Expr_Mouth_Joy"]
    more = {side: (len(lips.ends[side][0]), len(lips.ends[side][1])) for side in sides}
    facing = {side: np.pad(lips.facing[side], (more[side], (0, 0)), "edge") for side in sides}
    full, start, far = {}, {}, {}
    for side, width in sides.items():
        steps = np.linalg.norm(np.diff(lips.around(side, wide_open), axis=0), axis=1)
        far[side] = np.concatenate([[0.0], np.cumsum(steps)]) / steps.sum()
        full[side] = width * np.abs(np.sin(np.pi * far[side])) ** 0.35
        start[side] = lips.around(side) + facing[side] * LINE_BEFORE
    out = {"places": np.vstack([start["up"], start["up"], start["down"], start["down"]]), "moves": {}}
    out["normals"] = np.vstack([facing["up"]] * 2 + [facing["down"]] * 2)
    out["near"] = [v for side in sides for v in (lips.ends[side][0] + lips.near(side) + lips.ends[side][1]) * 2]
    out["uv"] = np.vstack([np.stack([far[side], np.full(len(far[side]), v)], 1) for side, v in (("up", 0.0), ("up", 0.33), ("down", 0.66), ("down", 1.0))])
    shut = lips.hole()
    for name, move in moves.items():
        open_by = np.clip((lips.hole(move) - shut - 0.0002) / LINE_FULL_AT, 0.0, 1.0)
        open_by = np.maximum(open_by, 0.8 * open_by.max())  # not much thinner where the corners stay nearly shut
        corner = LINE_CORNER + LINE_SHUT_CORNER * np.clip(1.0 - lips.hole(move)[[0, -1]].mean() / 0.005, 0.0, 1.0)
        middle = 0.5 * (lips.edge("up", move) + lips.edge("down", move))[LINE_POINTS // 2]
        rows = {}
        for side in sides:
            edge = lips.around(side, move)
            into = np.cross(np.gradient(edge, axis=0), facing[side])
            into /= np.maximum(np.linalg.norm(into, axis=1, keepdims=True), 1e-9)
            into *= np.where(((middle - edge) * into).sum(1) < 0.0, -1.0, 1.0)[:, None]
            moved = edge - lips.around(side)
            rows[side] = (moved, moved + into * (np.maximum(full[side], corner) * np.pad(open_by, more[side], "edge"))[:, None])
        out["moves"][name] = np.vstack([rows["up"][0], rows["up"][1], rows["down"][1], rows["down"][0]])
    faces, n = [], len(far["up"])
    for begin, count in ((0, n), (2 * n, len(far["down"]))):
        for i in range(begin, begin + count - 1):
            faces += [[i, i + count, i + 1], [i + 1, i + count, i + count + 1]]
    out["faces"] = np.array(faces)
    # The front of a triangle runs against the clock: look at the first one in the wide laugh.
    q = out["places"] + out["moves"]["Expr_Mouth_Joy"]
    t = out["faces"][n - 1]
    if np.dot(np.cross(q[t[1]] - q[t[0]], q[t[2]] - q[t[0]]), out["normals"][n // 2]) < 0.0:
        out["faces"] = out["faces"][:, ::-1]
    return out


def sweat_drop(skin, all_names, moves):
    """A drop as one draws it: a point at the top, round at the bottom, a dark edge. All of it moves with the skin below."""
    p, faces = skin["arrays"]["POSITION"].astype(float), skin["faces"]
    normals = skin["arrays"]["NORMAL"].astype(float)

    def on_skin(x, y):
        """The place on the front of the face at x and y, its normal and the nearest vertex."""
        t = p[faces]
        a, ab, ac = t[:, 0, :2], t[:, 1, :2] - t[:, 0, :2], t[:, 2, :2] - t[:, 0, :2]
        flat = ab[:, 0] * ac[:, 1] - ab[:, 1] * ac[:, 0]
        flat = np.where(np.abs(flat) < 1e-14, 1e-14, flat)
        d = np.array([x, y]) - a
        v, w = (d[:, 0] * ac[:, 1] - d[:, 1] * ac[:, 0]) / flat, (ab[:, 0] * d[:, 1] - ab[:, 1] * d[:, 0]) / flat
        weights = np.stack([1.0 - v - w, v, w], 1)
        z = np.where((weights > -1e-6).all(1), (weights * t[:, :, 2]).sum(1), np.inf)
        k = int(np.argmin(z))  # her face looks along -z
        assert np.isfinite(z[k]), "no skin at %.4f, %.4f" % (x, y)
        n = weights[k] @ normals[faces[k]]
        return np.array([x, y, z[k]]), n / np.linalg.norm(n), faces[k][int(np.argmax(weights[k]))]

    def put(x, y):
        middle, n, near = on_skin(x, y)
        aside = np.cross(n, [0.0, 1.0, 0.0])
        aside /= np.linalg.norm(aside)
        up = np.cross(aside, n)
        a = np.linspace(0.0, 2.0 * np.pi, SWEAT_POINTS, endpoint=False)
        # a circle whose upper half is drawn out into a point
        round_x, round_y = np.sin(a) * np.where(np.cos(a) > 0.0, (1.0 - np.cos(a)) ** 0.75, 1.0), np.cos(a)
        high = np.where(round_y > 0.0, SWEAT_HIGH - 2.0 * SWEAT_WIDE + SWEAT_WIDE, SWEAT_WIDE)
        rings = []
        for size, before, _ in SWEAT_RINGS:
            rings.append(middle + size * (np.outer(round_x * SWEAT_WIDE, aside) + np.outer(round_y * high, up)) + n * before)
        return np.concatenate(rings), middle, n, near

    side = 1.0 if p[:, 0][[i for i in range(len(p)) if skin["arrays"]["TEXCOORD_0"][i][0] > 0.6]].mean() > 0.0 else -1.0
    drop, start, normal, near = put(side * SWEAT_AT[0], SWEAT_AT[1])
    lower = put(side * SWEAT_AT[0] * 1.02, SWEAT_AT[1] - SWEAT_RUN)[0]
    count = len(drop)
    out = {"places": np.tile(start - 0.002 * normal, (count, 1)), "normals": np.tile(normal, (count, 1)), "near": [near] * count}
    out["colors"] = np.concatenate([np.tile(c, (SWEAT_POINTS, 1)) for _, _, c in SWEAT_RINGS])
    a = np.linspace(0.0, 2.0 * np.pi, SWEAT_POINTS, endpoint=False)
    out["uv"] = np.concatenate([0.5 + 0.5 * size * np.stack([np.sin(a), -np.cos(a)], 1) for size, _, _ in SWEAT_RINGS])
    out["moves"] = {name: np.tile(moves[name][near], (count, 1)) for name in all_names if name not in SWEAT_NAMES}
    out["moves"]["Expr_Sweat"], out["moves"]["Expr_Sweat_Run"] = drop - out["places"], lower - drop
    out["faces"] = []
    for r in range(len(SWEAT_RINGS) - 1):
        for i in range(SWEAT_POINTS):
            j = (i + 1) % SWEAT_POINTS
            a, b, c, d = r * SWEAT_POINTS + i, r * SWEAT_POINTS + j, (r + 1) * SWEAT_POINTS + i, (r + 1) * SWEAT_POINTS + j
            out["faces"] += [[a, c, b], [b, c, d]] if r < len(SWEAT_RINGS) - 2 else [[a, c, b]]
    out["faces"] = np.array(out["faces"])
    t = drop[out["faces"][0]]
    if np.dot(np.cross(t[1] - t[0], t[2] - t[0]), normal) < 0.0:
        out["faces"] = out["faces"][:, ::-1]
    return out


class Inside:
    """Teeth and tongue. In the picture on them, U runs along the teeth and V around each row."""

    def __init__(self, inside, lips):
        self.p, uv, self.lips = inside["arrays"]["POSITION"].astype(float), inside["arrays"]["TEXCOORD_0"], lips
        teeth = uv[:, 0] < 0.4
        self.rows = {"up": teeth & (uv[:, 1] < 0.25), "down": teeth & (uv[:, 1] >= 0.25) & (uv[:, 1] < 0.5)}
        self.bite = {"up": teeth & (np.abs(uv[:, 1] - 0.117) < 0.006), "down": teeth & (np.abs(uv[:, 1] - 0.380) < 0.006)}
        self.tongue = (uv[:, 0] > 0.5) & (uv[:, 1] < 0.5)
        self.half = 0.5 * (lips.x[-1] - lips.x[0])
        self.middle = 0.5 * (lips.x[-1] + lips.x[0])

    def put(self, moves, row, wanted):
        """Moves one row of teeth up or down until its biting edge lies at the wanted height, a function of x."""
        now, bite, row = self.p + moves, self.bite[row], self.rows[row]
        order = np.argsort(now[bite][:, 0])
        edge = np.interp(now[row][:, 0], now[bite][order, 0], now[bite][order, 1])
        moves[row, 1] += wanted(now[row][:, 0]) - edge

    def heights(self, skin_move):
        up, down = self.lips.edge("up", skin_move), self.lips.edge("down", skin_move)
        return lambda x: np.interp(x, up[:, 0], up[:, 1]), lambda x: np.interp(x, down[:, 0], down[:, 1])

    def bow(self, x):
        return np.sqrt(np.clip(1.0 - ((x - self.middle) / (self.half * 1.05)) ** 2, 0.0, 1.0))

    def open(self, skin_move, moves, teeth_up, tongue):
        up, down = self.heights(skin_move)
        moves = moves.copy()

        def edge(x):  # the last teeth stay above the lip, or one of them would show alone in the far corner of her mouth
            back = np.clip((np.abs(x - self.middle) / self.half - 1.0) / 0.2, 0.0, 1.0)
            return up(x) + back * (up(self.lips.x).max() + 0.0015 - up(x)) - teeth_up * self.bow(x)

        self.put(moves, "up", edge)
        now = self.p + moves
        floor = now[self.tongue][:, 1].min()
        # the tongue lies flat on the floor of the mouth
        x, y = np.array([self.middle]), now[self.tongue][:, 1]
        front = self.tongue & (np.abs(self.p[:, 0] - self.middle) < 0.004)
        top = now[front][:, 1].max()
        wanted = (down(x) + tongue * (up(x) - down(x)))[0]
        flat = np.clip((wanted - floor) / (top - floor), 0.05, 1.0)
        moves[self.tongue, 1] += (floor + (y - floor) * flat) - y
        # An anime mouth shows no lower teeth. They shrink to a point in the tongue: below it they would come out through a small jaw.
        low = self.rows["down"]
        moves[low] = (self.p + moves)[self.tongue].mean(0) - np.array([0.0, 0.004, 0.0]) - self.p[low]
        return moves

    def shut(self, skin_move, moves):
        up, down = self.heights(skin_move)
        moves = moves.copy()
        self.put(moves, "up", lambda x: down(x) + 0.50 * (up(x) - down(x)) + 0.5 * TEETH_GAP)
        self.put(moves, "down", lambda x: down(x) + 0.50 * (up(x) - down(x)) - 0.5 * TEETH_GAP)
        for row in self.rows.values():  # a little narrower, so that none comes out through a corner
            moves[row, 0] -= 0.06 * ((self.p + moves)[row][:, 0] - self.middle)
        moves[self.tongue, 1] -= 0.010
        return moves


# =====================================================================================================================
# Writing
# =====================================================================================================================
class Writer:
    def __init__(self):
        self.bin, self.views, self.accessors = bytearray(), [], []

    def view(self, data):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.views.append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)})
        self.bin += data
        return len(self.views) - 1

    def add(self, data, normalized=False, limits=False):
        kind = {v: k for k, v in {5126: "f4", 5123: "u2", 5125: "u4", 5121: "u1"}.items()}[data.dtype.str[1:]]
        a = {"bufferView": self.view(data.tobytes()), "componentType": kind, "count": len(data),
             "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4"}[data.shape[1]]}
        if normalized:
            a["normalized"] = True
        if limits:
            a["min"], a["max"] = [float(x) for x in data.min(0)], [float(x) for x in data.max(0)]
        self.accessors.append(a)
        return len(self.accessors) - 1

    def add_moves(self, data, smallest):
        """Only the rows that move are written."""
        data = data.astype("<f4")
        idx = np.nonzero(np.abs(data).max(1) > smallest)[0]
        a = {"componentType": 5126, "count": len(data), "type": "VEC3", "min": [0.0] * 3, "max": [0.0] * 3}
        if len(idx):
            val = data[idx]
            a["min"], a["max"] = [float(min(0.0, x)) for x in val.min(0)], [float(max(0.0, x)) for x in val.max(0)]
            a["sparse"] = {"count": len(idx), "indices": {"bufferView": self.view(idx.astype("<u2").tobytes()), "componentType": 5123},
                           "values": {"bufferView": self.view(val.tobytes())}}
        self.accessors.append(a)
        return len(self.accessors) - 1

    def save(self, path, doc):
        while len(self.bin) % 4:
            self.bin.append(0)
        doc.update({"bufferViews": self.views, "accessors": self.accessors, "buffers": [{"byteLength": len(self.bin)}]})
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(self.bin)))
            f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
            f.write(struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def main():
    own_names, hers = Glb(os.path.join(ROOT, "base_princess.glb")).surfaces("Princess_Face_Mesh")
    seed_names, seeds = Glb(os.path.join(ROOT, "raw_seed", "seed_vroid_v1.vrm")).surfaces("Face.baked")
    raw = {}
    for s in hers:
        seed = [q for q in seeds if PAIRS[s["mat"]] in q["mat"]]
        which, weights, off = carry_over(s, seed)
        assert off.max() < 0.006, "%s does not fit the seed any more: %.4f" % (s["mat"], off.max())
        used = set(SHAPES.values()) | {n for mix in (*TEETH_SHUT.values(), *WIDE_OPEN.values()) for n in mix}
        raw[s["mat"]] = {n: seed_moves(seed, seed_names, n, which, weights) for n in used}
        print("%-18s %5d vertices, found on the seed within %.1f mm" % (s["mat"], len(off), 1000 * off.max() / 0.2))
    skin = next(s for s in hers if s["mat"] == "mat_face")
    lips = Lips(skin, raw["mat_face"]["MTH_Joy"])
    inside = Inside(next(s for s in hers if s["mat"] == "mat_face_mouth"), lips)
    new = {mat: {k: r[v] for k, v in SHAPES.items()} for mat, r in raw.items()}
    for name, mix in (TEETH_SHUT | WIDE_OPEN).items():
        for mat, r in raw.items():
            new[mat][name] = sum(r[k] * w for k, w in mix.items())
    for name, shows in INSIDE.items():
        new["mat_face_mouth"][name] = inside.open(new["mat_face"][name], new["mat_face_mouth"][name], *shows)
    for name in TEETH_SHUT:
        new["mat_face_mouth"][name] = inside.shut(new["mat_face"][name], new["mat_face_mouth"][name])

    names = own_names + list(SHAPES) + list(TEETH_SHUT) + SWEAT_NAMES + list(WIDE_OPEN)
    for mat, r in raw.items():
        for name in SWEAT_NAMES:
            new[mat][name] = np.zeros_like(new[mat]["Expr_Blink_L"])
    w, materials, primitives = Writer(), [], []
    for s in hers:
        attributes = {}
        if s is skin:  # a second pair of picture coordinates: her shader paints the lips dark where they turn inwards
            s["arrays"]["TEXCOORD_1"] = np.stack([lips.turned_in(skin["faces"], raw["mat_face"]["MTH_Joy"]), np.zeros(len(lips.p))], 1).astype("<f4")
        for k, v in s["arrays"].items():
            attributes[k] = w.add(v, normalized=k == "COLOR_0" and v.dtype.kind == "u", limits=k == "POSITION")
        targets = [{"POSITION": w.add_moves(m, 1e-7), "NORMAL": w.add_moves(t, 1e-5)} for m, t in zip(s["moves"], s["turns"])]
        still = np.zeros((len(s["arrays"]["POSITION"]), 3))
        targets += [{"POSITION": w.add_moves(new[s["mat"]][n], 5e-6), "NORMAL": w.add_moves(still, 0.0)} for n in names[len(own_names):]]
        materials.append({"name": s["mat"]})
        primitives.append({"attributes": attributes, "indices": w.add(s["faces"].reshape(-1, 1).astype("<u2")), "material": len(materials) - 1, "targets": targets})

    moves = {n: m.astype(float) for n, m in zip(own_names, skin["moves"])}
    moves.update({n: new["mat_face"][n] for n in names[len(own_names):]})
    for material, part in (("mat_mouth_line", mouth_line(lips, moves)), ("mat_sweat", sweat_drop(skin, names, moves))):
        near = part["near"]
        arrays = {
            "POSITION": part["places"].astype("<f4"), "NORMAL": part["normals"].astype("<f4"),
            "JOINTS_0": skin["arrays"]["JOINTS_0"][near], "WEIGHTS_0": skin["arrays"]["WEIGHTS_0"][near],
            "TEXCOORD_0": part["uv"].astype("<f4"),
        }
        if "colors" in part:
            arrays["COLOR_0"] = part["colors"].astype("<f4")
        still = np.zeros((len(near), 3))
        materials.append({"name": material})
        primitives.append({
            "attributes": {k: w.add(v, limits=k == "POSITION") for k, v in arrays.items()},
            "indices": w.add(part["faces"].reshape(-1, 1).astype("<u2")), "material": len(materials) - 1,
            "targets": [{"POSITION": w.add_moves(part["moves"][n], 1e-7), "NORMAL": w.add_moves(still, 0.0)} for n in names],
        })
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    w.save(out, {
        "asset": {"version": "2.0", "generator": "build_living_face.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "Princess_Living_Face", "mesh": 0}], "materials": materials,
        "meshes": [{"name": "Princess_Living_Face_Mesh", "primitives": primitives, "extras": {"targetNames": names}}],
    })
    print("written: %s, %d bytes, %d shapes, %d surfaces" % (os.path.basename(out), os.path.getsize(out), len(names), len(primitives)))


if __name__ == "__main__":
    main()
