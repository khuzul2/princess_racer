"""Joints and skin weights of the lion. It has five joints in its back, an elbow and a wrist, and walks on its toes.

Trunk and neck work as in `ground_rig.py`; legs, throat, jaw and tail are its own. Coordinates are Blender's: +Y forward,
+Z up, right side +X.
"""
import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

import ground_lion as gl
import ground_rig
from ground_rig import Rig, smooth


def from_line(p, a, b):
    """Distance of the points `p` (n, 2) from the line between `a` and `b`, and their share of the way along it."""
    d = b - a
    t = np.clip(((p - a) @ d) / float(d @ d), 0.0, 1.0)
    return np.linalg.norm(p - a - t[:, None] * d, axis=1), t


class Slack:
    """Share of one leg in the skin of the trunk around it, chosen so that the skin stretches least in the given poses.

    Every edge of the template is a spring. The leg itself goes with its bone, the skin far from it stays, and the places
    between them follow from that. `poses` holds the turn of the bone about its joint in degrees, whether the other leg
    does the same, and a weight. `hold` says for each vertex how strongly it is kept from following."""

    def __init__(self, t, joint, leg, rest, poses, hold):
        co, n = np.array(t.co, float), len(t.co)
        i, j = np.array(sorted({tuple(sorted((f[i], f[(i + 1) % len(f)]))) for f in t.faces for i in range(len(f))})).T
        k, middle = 1.0 / np.maximum(np.linalg.norm(co[i] - co[j], axis=1), 0.012), np.abs(co[:, :1]) < 1e-4
        m, ways = np.diag(np.asarray(hold, float)), [np.full((n, 1), 0.02)]  # the constant keeps the shares even close to the joint, where nothing moves
        for turn, both, w in poses:
            c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            way = (co[:, 1:] - joint) @ np.array([[c - 1.0, s], [-s, c - 1.0]]) * math.sqrt(w)
            ways.append(way if both else np.where(middle, 0.0, way))
        for way in ways:
            cross = k * (way[i] * way[j]).sum(1)
            np.add.at(m, (i, i), k * (way[i] ** 2).sum(1))
            np.add.at(m, (j, j), k * (way[j] ** 2).sum(1))
            np.add.at(m, (i, j), -cross)
            np.add.at(m, (j, i), -cross)
        free = ~(leg | rest)
        self.share = leg.astype(float)
        self.share[free] = np.clip(np.linalg.solve(m[np.ix_(free, free)], -m[np.ix_(free, leg)].sum(1)), 0.0, 1.0)
        self.co, self.faces = [Vector(p) for p in co], [tuple(f) for f in t.faces]
        self.tree = BVHTree.FromPolygons(self.co, self.faces)

    def __call__(self, q):
        out = []
        for p in np.atleast_2d(q):
            at, _, f, _ = self.tree.find_nearest(Vector((abs(float(p[0])), float(p[1]), float(p[2]))))
            a, b, c = self.faces[f][:3]
            x = barycentric_transform(at, self.co[a], self.co[b], self.co[c], Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
            out.append(x[0] * self.share[a] + x[1] * self.share[b] + x[2] * self.share[c])
        return np.array(out)


class LionRig(Rig):
    TRUNK = ("Pelvis", "Spine_01", "Spine_02", "Spine_03", "Spine_04", "Spine_05", "Chest", "Neck_01", "Neck_02", "Neck_03", "Head")
    FRONT = (("FrontThigh", "elbow", 0.060), ("FrontShin", "wrist", 0.084), ("FrontFetlock", "front_knuckle", 0.030), ("FrontPastern", None, 0.0))
    CROOK = {"wrist": -1.0, "hock": 1.0, "front_knuckle": -1.0, "rear_knuckle": -1.0}  # the side on which the skin is pressed together when the joint closes
    REAR = (("RearThigh", "stifle", 0.075), ("RearShin", "hock", 0.055), ("RearHock", "rear_knuckle", 0.030), ("RearPastern", None, 0.0))

    # Direction and upper side of the bones of the head, right side. Given here and not taken from the model the build starts
    # with, so that a second build gives the same file.
    HEAD = {
        "Head": ((0.0, 0.09540, -0.03642), (0.0, 0.35666, 0.93424)), "Jaw": ((0.0, 0.09745, -0.03049), (0.0, 0.29859, 0.95438)),
        "Ear_": ((0.04366, 0.02183, 0.08969), (-0.30942, -0.87831, 0.36445)), "Eye": ((0.07220, 0.07220, 0.0), (0.0, 0.0, 1.0)),
    }

    def __init__(self, arm, t):
        self.id, self.t, self.scale = t.id, t, 0.72
        self.at = {n: t.joint(n) for n in gl.JOINTS}
        flat = {n: q[1:] for n, q in self.at.items()}
        self.spine = [flat[n] for n in self.TRUNK[:6]]
        self.spine_y = [q[0] for q in self.spine]
        self.lines = [(t.co[t.rows[r][0]][1:], t.co[t.rows[r][-1]][1:]) for r in gl.LINES]
        self.neck = [p + (q - p) * ground_rig.NECK_DEPTH for p, q in self.lines[1:4]]
        self.chest = self.lines[0][0] + (self.lines[0][1] - self.lines[0][0]) * 0.36
        self.hip, self.stifle, self.shoulder, self.withers = (flat[n] for n in ("hip", "stifle", "shoulder", "withers"))
        self.tail = self.tail_joints()
        self.slack = {joint: self.spread(joint, *numbers) for joint, numbers in self.SLACK.items()}

    # For each joint at the edge of the trunk: the leg, the sheet's rows at which the free leg and the still part of the trunk
    # begin, as far as the skin is pulled along, and the turns of the bone below the joint.
    SLACK = {
        "shoulder": ("leg_f", lambda px, far: px[:, 1] > 516.0, lambda px, far: (px[:, 0] > 540.0) | (px[:, 1] < 396.0), ((50.0, True, 1.0), (-35.0, True, 1.0), (38.0, False, 0.5), (-20.0, False, 0.5))),
        "elbow": ("leg_f", lambda px, far: px[:, 1] > 516.0, lambda px, far: far > 50.0, ((66.0, True, 1.0), (-15.0, True, 1.0), (45.0, False, 0.5))),
        "hip": ("leg_r", lambda px, far: px[:, 1] > 516.0, lambda px, far: (px[:, 0] < 545.0) | (px[:, 1] < 392.0), ((34.0, True, 1.0), (-50.0, True, 1.0), (28.0, False, 0.5), (-28.0, False, 0.5))),
        "stifle": ("leg_r", lambda px, far: px[:, 1] > 516.0, lambda px, far: far > 50.0, ((-58.0, True, 1.0), (12.0, True, 1.0), (-35.0, False, 0.5))),
    }

    HOLD = 3.0

    def spread(self, joint, part, free, still, poses):
        t = self.t
        px, tag, at = t.pixel(np.array(t.co)), np.array(t.tag), t.pixel(self.at[joint][None])[0, :2]
        far = np.hypot(px[:, 0] - at[0], px[:, 1] - at[1])
        mine = (tag == part) | (tag == "paw") & ((px[:, 0] < 540.0) == (part == "leg_f"))
        leg = mine & free(px, far)
        rest = ~mine & ((tag != "trunk") | still(px, far))
        rest[t.rows["N"]] = rest[t.rows["S7"]] = True
        hold = self.HOLD * ((px[:, 0] > 490.0) & (px[:, 0] < 530.0)) if joint == "shoulder" else np.zeros(len(px))  # the girth lies there
        return Slack(t, self.at[joint][1:], leg, rest, poses, hold)

    def tail_joints(self):
        """Eight joints at equal steps along the drawn tail."""
        q = np.array([self.t.at(x, y) for x, y, *_ in gl.TAIL])
        way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        return [np.array([0.0, *(np.interp(s, way, q[:, i]) for i in (1, 2))]) for s in np.linspace(0.0, way[-1], 8)]

    # ---- weights ------------------------------------------------------------------------------------

    def station(self, q):
        """Parameter along the trunk and neck of points (n, 3): 0 at the pelvis joint, 6 at the chest, 10 at the head's."""
        q = np.atleast_2d(q)
        y, p, n = q[:, 1], q[:, 1:], len(self.spine) - 1
        s = np.interp(y, self.spine_y, range(n + 1))
        s = np.where(y < self.spine_y[0], (y - self.spine_y[0]) / (self.spine_y[1] - self.spine_y[0]), s)
        dist = [y - self.spine_y[n]]
        for a, c in self.lines:
            d = (c - a) / np.linalg.norm(c - a)
            across = np.array([-d[1], d[0]])
            dist.append((p - a) @ (across if across[0] > 0 else -across))
        dist.append(dist[-1] - 0.10)
        for i in range(len(dist) - 1):
            t = dist[i] / np.maximum(dist[i] - dist[i + 1], 1e-6)
            s = np.where((dist[i] > 0) & (dist[i + 1] <= 0), n + i + np.clip(t, 0, 1), s)
        return np.where(dist[-1] > 0, n + 9.0, s)  # the head stays rigid

    def torso(self, q):
        """Weights of trunk and neck, (n, 11) in the order of TRUNK."""
        q = np.atleast_2d(q)
        s, last = self.station(q), len(self.TRUNK) - 1
        low = np.clip((self.lines[2][0][1] - q[:, 2]) / 0.45, 0.0, 1.0)
        wide = 0.9 * low * smooth(6.6, 8.4, s)
        w, rows = np.zeros((len(s), last + 1)), np.arange(len(q))
        for off in (-1.0, -0.5, 0.0, 0.5, 1.0):
            x = np.clip(s + off * wide, 0.5, last + 0.5)
            k = np.clip(np.floor(x - 0.5).astype(int), 0, last - 1)
            t = x - 0.5 - k
            t = t * t * (3 - 2 * t)
            w[rows, k] += 0.2 * (1 - t)
            w[rows, k + 1] += 0.2 * t
        return w

    def front_leg(self, q):
        """Share of the fore legs and of the shoulder blade."""
        q = np.atleast_2d(q)
        leg, ax = self.slack["shoulder"](q), np.abs(q[:, 0])
        blade, _ = from_line(q[:, 1:], self.withers, self.shoulder)
        return leg, 0.85 * smooth(0.150, 0.020, blade) * smooth(0.030, 0.120, ax) * (1.0 - leg)

    def rear_leg(self, q):
        """Share of the hind legs."""
        return self.slack["hip"](np.atleast_2d(q))

    def along(self, side, q):
        """Weights of the bones of one leg for points on it. In the crook of a joint the change takes more room: the farther the
        skin lies from the joint, the longer the way by which it is pressed together."""
        table = self.FRONT if side == "front" else self.REAR
        chain = [self.at["shoulder" if side == "front" else "hip"][1:]] + [self.at[n][1:] for _, n, _ in table[:-1]] + [self.at[side + "_foot"][1:]]
        rest, out = np.ones(len(q)), {}
        whole = np.maximum(self.front_leg(q)[0] if side == "front" else self.rear_leg(q), 1e-6)
        for i, (name, joint, wide) in enumerate(table[:-1]):
            if joint in self.slack:
                past = np.minimum(self.slack[joint](q) / whole, 1.0)
            else:
                a, b, c = chain[i], chain[i + 1], chain[i + 2]
                n = (b - a) / np.linalg.norm(b - a) + (c - b) / np.linalg.norm(c - b)
                n /= np.linalg.norm(n)
                wide = wide + 0.55 * np.maximum(0.0, self.CROOK.get(joint, 0.0) * ((q[:, 1:] - b) @ np.array([-n[1], n[0]])))
                past = smooth(-1.0, 1.0, (q[:, 1:] - b) @ n / wide)
            out[name] = rest * (1 - past)
            rest = rest * past
        out[table[-1][0]] = rest
        return out

    def along_tail(self, q):
        """Weights of the skin of the tail as a list of dicts."""
        j, out = np.array(self.tail)[:, 1:], []
        for p in np.atleast_2d(q)[:, 1:]:
            far = [from_line(p[None], a, b) for a, b in zip(j[:-1], j[1:])]
            i = int(np.argmin([d[0] for d, _ in far]))
            s = i + float(far[i][1][0]) - 0.5  # whole numbers lie in the middle of a bone
            k = int(np.floor(s))
            t = float(smooth(0.0, 1.0, s - k))
            w = {}
            for n, x in ((k, 1 - t), (k + 1, t)):
                name = "Pelvis" if n < 0 else f"Tail_{min(n, 6) + 1:02d}"
                w[name] = w.get(name, 0.0) + x
            out.append(w)
        return out

    def jaw_share(self, q):
        """How much the skin of cheek and throat follows the jaw: by the angle about its hinge. All of it under the jaw, less
        on the cheeks and toward the neck, where the skin stretches."""
        q = np.atleast_2d(q)
        d = q[:, 1:] - self.at["jaw"][1:]
        far, turn = np.linalg.norm(d, axis=1), np.degrees(np.arctan2(d[:, 1], d[:, 0]))  # 0 ahead, -90 below
        turn = np.where(turn > 100.0, turn - 360.0, turn)
        cheek = smooth(10.0, 20.0, np.abs(q[:, 0]) / self.t.k)
        neck = np.maximum(smooth(0.26, 0.13, far), smooth(-70.0, -55.0, turn))
        return smooth(-14.0, -44.0 - 16.0 * cheek, turn) * smooth(-125.0, -60.0, turn) * smooth(0.02, 0.09, far) * neck

    def head_skin(self, i, q):
        """Weights of vertex `i` of the template at `q` if it belongs to head, mouth or ears, or None."""
        t = self.t
        name, side, own = t.tag[i], "_R" if q[0] > 0 else "_L", i - t.head_base
        if name == "ear_R":
            return {"Ear" + side: 1.0}
        if name in ("lid", "fold", "nose") or i in t.eye_pit:
            return {"Head": 1.0}
        if name == "teeth":
            return {"Jaw" if own in t.lower_mouth else "Head": 1.0}
        if own in t.lower_mouth or name == "chin":
            far = np.linalg.norm(np.abs(q) - t.at(*gl.CORNER)) / t.k
            x = 0.35 + 0.65 * float(smooth(1.0, 13.0, far))
            return {"Jaw": x, "Head": 1.0 - x}
        if name in ("mouth", "pit"):
            return {"Head": 1.0}
        return None

    def whole(self, co):
        """Weights of all vertices of the template at `co`, one half of the body, as a list of dicts."""
        co, tag = np.asarray(co, float), self.t.tag
        out, jaw = self.skin(co), self.jaw_share(co)
        tail = [i for i, x in enumerate(tag) if x == "tail"]
        for i, w in zip(tail, self.along_tail(co[tail])):
            out[i] = w
        for i, q in enumerate(co):
            w = self.head_skin(i, q)
            if w is None and tag[i] in ("head", "trunk") and jaw[i] > 1e-3:
                w = {n: x * (1.0 - jaw[i]) for n, x in out[i].items()}
                w["Jaw"] = float(jaw[i])
            out[i] = w or out[i]
        return out

    # ---- bones --------------------------------------------------------------------------------------

    def joints(self):
        """Head and tail of every bone that has its place in the template, right side and left side."""
        where, at = {}, self.at
        line = lambda q: np.array([0.0, *q])
        chain = [line(q) for q in self.spine + [self.chest] + self.neck] + [at["skull"]]
        for name, a, b in zip(self.TRUNK, chain[:-1], chain[1:]):
            where[name] = (a, b)
        for i in range(7):
            where[f"Tail_{i + 1:02d}"] = (self.tail[i], self.tail[i + 1])
        for s, sgn in (("_R", 1.0), ("_L", -1.0)):
            q = {n: x * (sgn, 1, 1) for n, x in at.items()}
            for name, a, b in (("Scapula", "withers", "shoulder"), ("FrontThigh", "shoulder", "elbow"), ("FrontShin", "elbow", "wrist"), ("FrontFetlock", "wrist", "front_knuckle"),
                               ("FrontPastern", "front_knuckle", "front_foot"), ("RearThigh", "hip", "stifle"), ("RearShin", "stifle", "hock"), ("RearHock", "hock", "rear_knuckle"),
                               ("RearPastern", "rear_knuckle", "rear_foot")):
                where[name + s] = (q[a], q[b])
            for side in ("Front", "Rear"):
                foot = q[side.lower() + "_foot"]
                for toe, dx in (("Foot", 0.0), ("ToeInner", -0.035), ("ToeMid", 0.0), ("ToeOuter", 0.035)):
                    where[side + toe + s] = (foot, foot + np.array([dx * sgn, 0.07, 0.0]))
        return where

    def place_bones(self, arm):
        """Move all joints to the template. The sideways axis of the bones stays the world's."""
        where = {n: q for n, q in self.joints().items() if n in arm.data.bones}
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        for e in arm.data.edit_bones:
            e.use_connect = False
        for name, (h, q) in where.items():
            e = arm.data.edit_bones[name]
            e.head, e.tail = Vector(h), Vector(q)
            y = np.asarray(q - h, float)
            y /= np.linalg.norm(y)
            x = np.array([1.0, 0.0, 0.0])
            e.align_roll(Vector(np.cross(x - y * float(x @ y), y)))
        for start, (way, up) in self.HEAD.items():  # `new_eyes` has put them in their places
            for e in [e for e in arm.data.edit_bones if e.name.startswith(start)]:
                sgn = Vector((-1.0 if e.name.endswith("_L") else 1.0, 1.0, 1.0))
                e.tail = e.head + Vector(way) * sgn
                e.align_roll(Vector(up) * sgn)
        bpy.ops.object.mode_set(mode="OBJECT")
