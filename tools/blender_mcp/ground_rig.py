"""Joints and skin weights of the ground mounts horse, unicorn and kirin.

The trunk and neck bend along one smooth parameter that runs from the pelvis to the head. Skin, tack and hair roots
take their weights from the same functions here, so that parts lying on each other move together.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import math

import bpy
import numpy as np
from mathutils import Vector

TRUNK = ("Pelvis", "Spine_01", "Spine_02", "Spine_03", "Chest", "Neck_01", "Neck_02", "Neck_03", "Head")

# Lines across the body in side view, crest point first, where Chest, Neck_01..03 and Head take over; the pivots of the
# neck lie `NECK_DEPTH` of the way down these lines. Then hip, stifle and shoulder joint (y, z), and the scapula patch.
RIGS = {
    "mount_horse": dict(
        lines=(((0.760, 1.700), (0.900, 0.900)), ((0.880, 1.785), (1.060, 1.250)), ((1.000, 1.840), (1.130, 1.400)), ((1.120, 1.895), (1.200, 1.500)), ((1.250, 1.945), (1.275, 1.560))),
        hip=(-0.435, 1.200), stifle=(-0.320, 0.905), shoulder=(0.880, 1.130), withers=(0.690, 1.500)),
    "mount_unicorn": dict(
        lines=(((0.290, 1.580), (0.420, 0.900)), ((0.400, 1.680), (0.580, 1.240)), ((0.500, 1.760), (0.650, 1.370)), ((0.600, 1.840), (0.710, 1.460)), ((0.735, 1.935), (0.785, 1.530))),
        hip=(-0.815, 1.190), stifle=(-0.700, 0.900), shoulder=(0.440, 1.110), withers=(0.250, 1.440)),
    "mount_kirin": dict(
        lines=(((0.225, 1.330), (0.370, 0.800)), ((0.290, 1.400), (0.560, 1.050)), ((0.345, 1.485), (0.610, 1.180)), ((0.405, 1.570), (0.625, 1.260)), ((0.490, 1.680), (0.640, 1.340))),
        hip=(-0.745, 1.060), stifle=(-0.655, 0.800), shoulder=(0.330, 0.990), withers=(0.150, 1.260)),
}
NECK_DEPTH = 0.50


def smooth(a, b, x):
    """0 at `a`, 1 at `b`; the two may come in either order."""
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Rig:
    """Joint positions of one mount and the weight functions that belong to them."""

    def __init__(self, arm, mount_id, legs, belly):
        """`legs` are the joints from `ground_legs`, `belly` is the lowest point of the trunk."""
        spec = RIGS[mount_id]
        b = arm.data.bones
        self.id, self.legs, self.belly, self.scale = mount_id, legs, belly, legs["front", 1]["knee"][2] / 0.476
        self.spine_y = [b[n].head_local.y for n in TRUNK[:4]]
        self.lines = [(np.array(p), np.array(q)) for p, q in spec["lines"]]
        self.neck = [p + (q - p) * NECK_DEPTH for p, q in self.lines[1:4]]
        self.hip, self.stifle, self.shoulder, self.withers = (np.array(spec[k]) for k in ("hip", "stifle", "shoulder", "withers"))

    # ---- weights ------------------------------------------------------------------------------------

    def station(self, q):
        """Parameter along the trunk and neck of points (n, 3): 0 at the pelvis joint, 4 at the chest, 8 at the head."""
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
        s = np.where(dist[-1] > 0, 9.0, s)
        return s

    def torso(self, q):
        """Weights of trunk and neck, (n, 9) in the order of TRUNK."""
        s = np.clip(self.station(q), 0.5, 8.5)
        k = np.clip(np.floor(s - 0.5).astype(int), 0, 7)
        t = s - 0.5 - k
        t = t * t * (3 - 2 * t)
        w = np.zeros((len(s), len(TRUNK)))
        w[np.arange(len(s)), k] = 1 - t
        w[np.arange(len(s)), k + 1] += t
        return w

    def front_leg(self, q):
        """Share of the fore leg and of the shoulder blade."""
        q, k = np.atleast_2d(q), self.scale
        S, C = self.shoulder, np.array(self.legs["front", 1]["knee"][1:])
        d = C - S
        u = ((q[:, 1:] - S) @ d) / float(d @ d)
        axis = S[0] + (C[0] - S[0]) * np.clip(u, 0, 1)
        off = q[:, 1] - axis
        ax = np.abs(q[:, 0])
        belly = smooth(self.belly - 0.004, self.belly - 0.05, q[:, 2])  # below the trunk everything belongs to the leg
        leg = smooth(0.0, 0.44, u) * np.maximum(belly, smooth(0.035 * k, 0.11 * k, ax) * (1 - smooth(0.12 * k, 0.27 * k, off)) * smooth(-0.27 * k, -0.11 * k, off))
        c = 0.52 * S + 0.48 * self.withers
        r2 = ((q[:, 1] - c[0]) / (0.23 * k)) ** 2 + ((q[:, 2] - c[1]) / (0.33 * k)) ** 2
        blade = 0.85 * np.clip(1 - r2, 0, 1) ** 1.2 * smooth(0.04 * k, 0.14 * k, ax)
        near = (np.abs(off) < 0.42 * k) & (q[:, 2] < self.withers[1])
        return leg * near, blade * (1 - leg)

    def rear_leg(self, q):
        q, k = np.atleast_2d(q), self.scale
        down = (self.hip[1] - q[:, 2]) / k
        flank = 1 - smooth(self.stifle[0] + 0.05 * k, self.stifle[0] + 0.21 * k, q[:, 1])
        z0 = min(self.stifle[1] - 0.04 * k, self.belly - 0.004)
        below = smooth(z0, z0 - 0.06 * k, q[:, 2])
        w = smooth(-0.06, 0.27, down) * np.maximum(flank * smooth(0.02 * k, 0.09 * k, np.abs(q[:, 0])), below)
        return w * (q[:, 1] < self.stifle[0] + 0.40 * k)

    def along(self, side, q):
        """Weights of the bones of one leg for points on it."""
        k, j = self.scale, self.legs[side, 1]
        if side == "front":
            chain = [self.shoulder, np.array(j["knee"][1:]), np.array(j["fetlock"][1:]), np.array(j["hoof"][1:])]
            bones, widths = ("FrontThigh", "FrontShin", "FrontFetlock"), (0.072 * k, 0.050 * k)
        else:
            chain = [self.hip, self.stifle, np.array(j["hock"][1:]), np.array(j["fetlock"][1:]), np.array(j["hoof"][1:])]
            bones, widths = ("RearThigh", "RearShin", "RearHock", "RearPastern"), (0.115 * k, 0.078 * k, 0.050 * k)
        rest, out = np.ones(len(q)), {}
        for i, (name, wd) in enumerate(zip(bones[:-1], widths)):
            a, b, c = chain[i], chain[i + 1], chain[i + 2]
            n = (b - a) / np.linalg.norm(b - a) + (c - b) / np.linalg.norm(c - b)
            n /= np.linalg.norm(n)
            past = smooth(-wd, wd, (q[:, 1:] - b) @ n)
            out[name] = rest * (1 - past)
            rest = rest * past
        out[bones[-1]] = rest
        return out

    def skin(self, q):
        """Weights of the skin at points (n, 3) as a list of dicts."""
        q = np.atleast_2d(np.asarray(q, float))
        front, blade = self.front_leg(q)
        rear = self.rear_leg(q)
        body = 1 - front - rear
        torso, fr, re = self.torso(q), self.along("front", q), self.along("rear", q)
        out = []
        for i in range(len(q)):
            side = "_R" if q[i, 0] > 0 else "_L"
            w = {n: float(x * body[i] * (1 - blade[i])) for n, x in zip(TRUNK, torso[i]) if x > 1e-3}
            if blade[i] > 1e-3:
                w["Scapula" + side] = float(blade[i] * body[i])
            for part, share in ((fr, front[i]), (re, rear[i])):
                if share > 1e-3:
                    for n, x in part.items():
                        if x[i] > 1e-3:
                            w[n + side] = w.get(n + side, 0.0) + float(x[i] * share)
            out.append(w)
        return out

    def cover(self, q):
        """Weights for straps and pads lying on the trunk: like the skin, but never of a leg."""
        q = np.atleast_2d(np.asarray(q, float))
        _, blade = self.front_leg(q)
        torso, out = self.torso(q), []
        for i in range(len(q)):
            w = {n: float(x * (1 - blade[i])) for n, x in zip(TRUNK, torso[i]) if x > 1e-3}
            if blade[i] > 1e-3:
                w["Scapula" + ("_R" if q[i, 0] > 0 else "_L")] = float(blade[i])
            out.append(w)
        return out

    # ---- bones --------------------------------------------------------------------------------------

    def place_bones(self, arm):
        """Move the joints of neck and legs. The sideways axis of every bone stays the world's."""
        k, where = self.scale, {}
        n1, n2, n3 = self.neck
        hd = np.array(arm.data.bones["Head"].head_local[1:])
        for name, a, b in (("Neck_01", n1, n2), ("Neck_02", n2, n3), ("Neck_03", n3, hd)):
            where[name] = (np.array([0.0, *a]), np.array([0.0, *b]))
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
                    if side + toe + s in arm.data.bones:
                        where[side + toe + s] = (foot, foot + np.array([dx * sgn, 0.09 * k, 0.0]))
            tuft = arm.data.bones.get("FetlockTuft_" + s)
            if tuft and tuft.parent:
                at = rfet if tuft.parent.name.startswith("Rear") else fet
                where["FetlockTuft_" + s] = (at + np.array([0, -0.05 * k, 0.0]), at + np.array([0, -0.07 * k, -0.035 * k]))
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        for name in where:
            e = arm.data.edit_bones[name]
            e.use_connect = False
            for c in e.children:
                c.use_connect = False
        for name, (h, t) in where.items():
            e = arm.data.edit_bones[name]
            e.head, e.tail = Vector(h), Vector(t)
            y = np.asarray(t - h, float)
            y /= np.linalg.norm(y)
            x = np.array([1.0, 0.0, 0.0])
            z = np.cross(x - y * float(x @ y), y)
            e.align_roll(Vector(z))
        bpy.ops.object.mode_set(mode="OBJECT")
