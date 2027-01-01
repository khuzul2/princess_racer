"""Joints and skin weights of the ground mounts pony, horse, unicorn and kirin, taken from their shared body.

The trunk and neck bend along one smooth parameter that runs from the pelvis to the head. Skin, tack and hair roots
take their weights from the same functions here, so that parts lying on each other move together.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math

import bpy
import numpy as np
from mathutils import Vector

import ground_template as gt

TRUNK = ("Pelvis", "Spine_01", "Spine_02", "Spine_03", "Chest", "Neck_01", "Neck_02", "Neck_03", "Head")

NECK_DEPTH = 0.50


def smooth(a, b, x):
    """0 at `a`, 1 at `b`; the two may come in either order."""
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def strongest(weights, bones):
    """The four strongest joints of a point with shares that add up to 1. On the middle line right and left pull equally:
    where the fourth place would go to one of such a pair, both stay out."""
    top = sorted(((n, x) for n, x in weights.items() if x > 1e-3 and n in bones), key=lambda t: -t[1])
    end = 4
    if len(top) > 4 and {top[3][0], top[4][0]} == {top[3][0][:-2] + "_L", top[3][0][:-2] + "_R"} and top[4][1] > 0.98 * top[3][1]:
        end = 3
    s = sum(x for _, x in top[:end])
    return [(n, x / s) for n, x in top[:end]]


class Rig:
    """Joint positions of one mount and the weight functions that belong to them."""

    TRUNK = TRUNK

    def __init__(self, arm, t):
        """`t` is the template of the mount."""
        self.id, self.t = t.id, t
        yz = lambda name: t.joint(gt.RIG[name])[1:]
        self.spine = [yz(n) for n in TRUNK[:4]]
        self.spine_y = [q[0] for q in self.spine]
        self.lines = [(t.co[t.rows[r][0]][1:], t.co[t.rows[r][-1]][1:]) for r in gt.LINES]
        self.neck = [p + (q - p) * NECK_DEPTH for p, q in self.lines[1:4]]
        self.chest = self.lines[0][0] + (self.lines[0][1] - self.lines[0][0]) * 0.36
        self.hip, self.stifle, self.shoulder, self.withers = (yz(k) for k in ("hip", "stifle", "shoulder", "withers"))
        self.legs = {}
        for side, joints in (("front", ("knee", "front_fetlock")), ("rear", ("hock", "rear_fetlock"))):
            hoof = t.at(*gt.HOOF[side][t.seven])
            for sgn in (1, -1):
                x = np.array([hoof[0] * sgn, 0.0, 0.0])
                d = {n.split("_")[-1]: x + t.joint(gt.JOINTS[n]) * (0, 1, 1) for n in joints}
                self.legs[side, sgn] = dict(d, hoof=x + hoof * (0, 1, 1))
        self.scale = self.legs["front", 1]["knee"][2] / 0.476
        self.belly = t.co[t.rows["B4"][-1]][2]  # lowest point of the trunk
        self.tail = [t.joint(q) * (0, 1, 1) for q in gt.TAIL]

    # ---- weights ------------------------------------------------------------------------------------

    def station(self, q):
        """Parameter along the trunk and neck of points (n, 3): 0 at the pelvis joint, 4 at the chest, 8 at the head's."""
        q = np.atleast_2d(q)
        y, p = q[:, 1], q[:, 1:]
        s = np.interp(y, self.spine_y, range(4))
        s = np.where(y < self.spine_y[0], (y - self.spine_y[0]) / (self.spine_y[1] - self.spine_y[0]), s)
        # distance ahead of every line; the first one is the plane of Spine_03
        dist = [y - self.spine_y[3]]
        for a, c in self.lines:
            d = (c - a) / np.linalg.norm(c - a)
            n = np.array([-d[1], d[0]])
            n = n if n[0] > 0 else -n
            dist.append((p - a) @ n)
        a, c = self.lines[-1]
        dist.append(dist[-1] - 0.12 * self.scale)
        for i in range(len(dist) - 1):
            t = dist[i] / np.maximum(dist[i] - dist[i + 1], 1e-6)
            s = np.where((dist[i] > 0) & (dist[i + 1] <= 0), 3 + i + np.clip(t, 0, 1), s)
        s = np.where(dist[-1] > 0, 12.0, s)  # the head stays rigid
        return s

    def torso(self, q):
        """Weights of trunk and neck, (n, 9) in the order of TRUNK. The underside of the neck, which has the longest way
        to go when the head nods, bends over a longer stretch than the crest."""
        q = np.atleast_2d(q)
        s = self.station(q)
        share = [np.clip(((q[:, 1:] - a) @ (c - a)) / float((c - a) @ (c - a)), 0.0, 1.0) for a, c in self.lines]
        i = np.clip(s - 4.0, 0.0, len(share) - 1.0)
        j, rows = np.minimum(i.astype(int), len(share) - 2), np.arange(len(q))
        share = np.array(share)
        deep = share[j, rows] * (1 - (i - j)) + share[j + 1, rows] * (i - j)
        wide = 1.15 * smooth(0.25, 0.95, deep) * smooth(4.6, 6.4, s)
        w = np.zeros((len(s), len(TRUNK)))
        for off in (-1.0, -0.5, 0.0, 0.5, 1.0):
            x = np.clip(s + off * wide, 0.5, 8.5)
            k = np.clip(np.floor(x - 0.5).astype(int), 0, 7)
            t = x - 0.5 - k
            t = t * t * (3 - 2 * t)
            w[rows, k] += 0.2 * (1 - t)
            w[rows, k + 1] += 0.2 * t
        return w

    ELBOW = (0.95, -0.18, -0.05, 0.05)  # where the leg takes over all the skin, the free belly behind the elbow, share at the breastbone

    def front_leg(self, q):
        """Share of the fore legs and of the shoulder blade."""
        q, k = np.atleast_2d(q), self.scale
        S, C = self.shoulder, np.array(self.legs["front", 1]["knee"][1:])
        d = C - S
        u = ((q[:, 1:] - S) @ d) / float(d @ d)
        axis = S[0] + (C[0] - S[0]) * np.clip(u, 0, 1)
        off = q[:, 1] - axis
        ax = np.abs(q[:, 0])
        belly = smooth(self.belly - 0.004, self.belly - 0.05, q[:, 2])  # below the trunk everything belongs to the leg
        full, free, held, middle = self.ELBOW  # the breastbone stays with the trunk, and so does the belly where the girth lies
        ribs = (middle + (1 - middle) * smooth(0.02 * k, 0.10 * k, ax)) * (1 - smooth(0.07 * k, 0.34 * k, off)) * smooth(free * k, held * k, off)
        leg = smooth(0.0, full, u) * np.maximum(belly, ribs)
        c = 0.52 * S + 0.48 * self.withers
        r2 = ((q[:, 1] - c[0]) / (0.23 * k)) ** 2 + ((q[:, 2] - c[1]) / (0.33 * k)) ** 2
        blade = 0.85 * np.clip(1 - r2, 0, 1) ** 1.2 * smooth(0.04 * k, 0.14 * k, ax)
        near = (np.abs(off) < 0.42 * k) & (q[:, 2] < self.withers[1])
        return leg * near, blade * (1 - leg)

    # Where the hind leg takes over the skin; lengths are for a horse and scale with the mount. Around the thigh: `ahead` of
    # the stifle and `low`, how much farther that reaches on the belly; `buttock`, in degrees about the hip; `hip`, above and
    # below that joint; `inner`, the share between the thighs; `below`, the way from the belly to the free leg; `stifle`, the
    # half width of that bend. The hamstrings: `ham`, where they start and end behind the thigh bone; `web`, from above the
    # hip to below the stifle; `full`, their greatest share. Fitted so that the skin stretches and folds least in all gaits.
    FETLOCK = 0.070  # over how many metres above and below the joint the skin bends, like the other numbers here for the horse
    HAUNCH = dict(
        ahead=(-0.10, 0.25), low=0.08, buttock=(-135.0, -60.0), hip=(-0.20, 0.12), inner=0.93, below=0.14, stifle=0.10,
        ham=(-0.12, 0.10), web=(0.15, -0.32), full=0.82,
    )

    def rear_leg(self, q):
        """Share of the hind legs."""
        q, k, h = np.atleast_2d(q), self.scale, self.HAUNCH
        y, down, ax = q[:, 1] - self.hip[0], self.hip[1] - q[:, 2], np.abs(q[:, 0])
        ahead = (h["ahead"][1] + h["low"] * smooth(self.stifle[1] + 0.16 * k, self.stifle[1], q[:, 2])) * k  # farther on the belly than under the pad
        flank = 1 - smooth(self.stifle[0] + h["ahead"][0] * k, self.stifle[0] + ahead, q[:, 1])
        behind = smooth(*h["buttock"], np.degrees(np.arctan2(y, np.maximum(down, 1e-4))))  # the buttock stretches
        z0 = min(self.stifle[1] - 0.04 * k, self.belly - 0.004)
        below = smooth(z0, z0 - h["below"] * k, q[:, 2]) * (q[:, 1] < self.stifle[0] + 0.40 * k)
        w = smooth(h["hip"][0] * k, h["hip"][1] * k, down) * np.maximum(flank * behind * (h["inner"] + (1 - h["inner"]) * smooth(0.02 * k, 0.09 * k, ax)), below)
        ham, low = self.hamstring(q)
        return w * (1 - ham) + low * ham

    def hamstring(self, q):
        """How much of the skin at the back of the thigh hangs between buttock and gaskin instead of following the thigh
        bone, and how far down it is: 0 at the buttock, 1 at the gaskin."""
        k, h, hock = self.scale, self.HAUNCH, self.legs["rear", 1]["hock"]
        back = np.interp(q[:, 2], (hock[2], self.stifle[1], self.hip[1]), (hock[1], self.stifle[0], self.hip[0])) - q[:, 1]
        return h["full"] * smooth(h["ham"][0] * k, h["ham"][1] * k, back), smooth(self.hip[1] + h["web"][0] * k, self.stifle[1] + h["web"][1] * k, q[:, 2])

    def right(self, q):
        """Share of the right one of two legs; skin in the middle follows both."""
        return smooth(-0.075 * self.scale, 0.075 * self.scale, np.atleast_2d(q)[:, 0])

    def along(self, side, q):
        """Weights of the bones of one leg for points on it."""
        k, j = self.scale, self.legs[side, 1]
        if side == "front":
            chain = [self.shoulder, np.array(j["knee"][1:]), np.array(j["fetlock"][1:]), np.array(j["hoof"][1:])]
            bones, widths = ("FrontThigh", "FrontShin", "FrontFetlock"), (0.090 * k, self.FETLOCK * k)
        else:
            chain = [self.hip, self.stifle, np.array(j["hock"][1:]), np.array(j["fetlock"][1:]), np.array(j["hoof"][1:])]
            bones, widths = ("RearThigh", "RearShin", "RearHock", "RearPastern"), (self.HAUNCH["stifle"] * k, 0.078 * k, self.FETLOCK * k)
        rest, out = np.ones(len(q)), {}
        for i, (name, wd) in enumerate(zip(bones[:-1], widths)):
            a, b, c = chain[i], chain[i + 1], chain[i + 2]
            n = (b - a) / np.linalg.norm(b - a) + (c - b) / np.linalg.norm(c - b)
            n /= np.linalg.norm(n)
            past = smooth(-wd, wd, (q[:, 1:] - b) @ n)
            if name == "RearThigh":
                past = past + (1 - past) * self.hamstring(q)[0]
            out[name] = rest * (1 - past)
            rest = rest * past
        out[bones[-1]] = rest
        return out

    def skin(self, q):
        """Weights of the skin at points (n, 3) as a list of dicts."""
        q = np.atleast_2d(np.asarray(q, float))
        front, blade = self.front_leg(q)
        rear = self.rear_leg(q)
        body, right = 1 - front - rear, self.right(q)
        torso, fr, re = self.torso(q), self.along("front", q), self.along("rear", q)
        out = []
        for i in range(len(q)):
            w = {n: float(x * body[i] * (1 - blade[i])) for n, x in zip(self.TRUNK, torso[i]) if x > 1e-3}
            if blade[i] > 1e-3:
                w["Scapula_R" if q[i, 0] > 0 else "Scapula_L"] = float(blade[i] * body[i])
            for side, half in (("_R", right[i]), ("_L", 1.0 - right[i])):
                for part, share in ((fr, front[i] * half), (re, rear[i] * half)):
                    for n, x in part.items():
                        if x[i] * share > 1e-3:
                            w[n + side] = w.get(n + side, 0.0) + float(x[i] * share)
            out.append(w)
        return out

    def cover(self, q):
        """Weights for straps and pads lying on the trunk: like the skin, but never of a leg."""
        q = np.atleast_2d(np.asarray(q, float))
        _, blade = self.front_leg(q)
        torso, out = self.torso(q), []
        for i in range(len(q)):
            w = {n: float(x * (1 - blade[i])) for n, x in zip(self.TRUNK, torso[i]) if x > 1e-3}
            if blade[i] > 1e-3:
                w["Scapula" + ("_R" if q[i, 0] > 0 else "_L")] = float(blade[i])
            out.append(w)
        return out

    # ---- bones --------------------------------------------------------------------------------------

    def place_bones(self, arm):
        """Move all joints to the template. The sideways axis of the bones stays the world's."""
        k, where, bones = self.scale, {}, arm.data.bones
        flat = lambda q: np.array([0.0, *q])
        chain = self.spine + [self.chest] + self.neck + [np.array(bones["Head"].head_local[1:])]
        for name, a, b in zip(TRUNK, chain[:-1], chain[1:]):
            where[name] = (flat(a), flat(b))
        for i in range(len(self.tail) - 1):
            where[f"Tail_{i + 1:02d}"] = (self.tail[i], self.tail[i + 1])
        for s, sgn in (("R", 1.0), ("L", -1.0)):
            f, r = self.legs["front", int(sgn)], self.legs["rear", int(sgn)]
            fx, rx = f["knee"][0], r["hock"][0]
            S = np.array([fx, *self.shoulder])
            knee, fet, hoof = (np.array(f[n], float) for n in ("knee", "fetlock", "hoof"))
            crown = fet + (hoof - fet) * 0.55
            where["Scapula_" + s] = (np.array([fx * 0.82, *self.withers]), S)
            where["FrontThigh_" + s], where["FrontShin_" + s] = (S, knee), (knee, fet)
            where["FrontFetlock_" + s], where["FrontPastern_" + s] = (fet, crown), (crown, hoof)
            where["FrontFoot_" + s] = (hoof, hoof + np.array([0, 0.09 * k, 0]))
            hip, stifle = np.array([rx, *self.hip]), np.array([rx, *self.stifle])
            hock, rfet, rhoof = (np.array(r[n], float) for n in ("hock", "fetlock", "hoof"))
            where["RearThigh_" + s], where["RearShin_" + s] = (hip, stifle), (stifle, hock)
            where["RearHock_" + s], where["RearPastern_" + s] = (hock, rfet), (rfet, rhoof)
            where["RearFoot_" + s] = (rhoof, rhoof + np.array([0, 0.09 * k, 0]))
            for side, foot in (("Front", hoof), ("Rear", rhoof)):
                for toe, dx in (("ToeInner_", -0.035), ("ToeOuter_", 0.035)):
                    where[side + toe + s] = (foot, foot + np.array([dx * sgn, 0.09 * k, 0.0]))
            tuft = bones.get("FetlockTuft_" + s)
            if tuft and tuft.parent:
                at = rfet if tuft.parent.name.startswith("Rear") else fet
                where["FetlockTuft_" + s] = (at + np.array([0, -0.05 * k, 0.0]), at + np.array([0, -0.07 * k, -0.035 * k]))
        where = {n: q for n, q in where.items() if n in bones}
        for b in arm.data.bones:  # the head has its place already; the rest keeps its place next to its parent, parents come first
            if b.name not in where and b.parent and b.parent.name in where and b.name != "Head" and "Dyn" not in b.name and b.parent.name != "Head" and not b.name.startswith("Whisker"):
                d = where[b.parent.name][0] - np.array(b.parent.head_local[:])
                where[b.name] = (np.array(b.head_local[:]) + d, np.array(b.tail_local[:]) + d)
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
            z = np.cross(x - y * float(x @ y), y)
            e.align_roll(Vector(z))
        bpy.ops.object.mode_set(mode="OBJECT")
