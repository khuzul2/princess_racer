"""Movements of the ground mounts pony, horse, unicorn and kirin: standing, trot, gallop and rearing.

The trunk moves first: height of croup and withers, bend of the back, neck and head. While a hoof is on the ground its
sole is fixed to the ground, which runs backward at riding speed, and the leg above it follows from the joint lengths.
In the air every joint moves on one smooth curve that starts and ends with the speed it has on the ground.

Everything is worked out as turns about the world's axes at rest: x points right, y forward, z up. A positive turn about x
swings a hanging leg forward and lifts the nose. Only `bake` needs Blender.
"""
import math

import numpy as np

FPS = 60
DEG = math.pi / 180.0


# --------------------------------------------------------------------------------------------------
# Curves and turns
# --------------------------------------------------------------------------------------------------


class Curve:
    """Smooth curve through (x, y) points. Without `slopes` it closes with period 1, else these hold at its two ends."""

    def __init__(self, points, slopes=None):
        x, y = np.array(points, float).T
        self.closed = slopes is None
        if self.closed:
            x, y = np.append(x, x[0] + 1.0), np.append(y, y[0])
        n, h, d = len(x), np.diff(x), np.diff(y) / np.diff(x)
        a, b = np.zeros((n, n)), np.zeros(n)
        for i in range(1, n - 1):
            a[i, i - 1 : i + 2] = h[i - 1], 2 * (h[i - 1] + h[i]), h[i]
            b[i] = 6 * (d[i] - d[i - 1])
        if self.closed:
            a[0, 0], a[0, -1] = 1.0, -1.0
            a[-1, 0], a[-1, 1], a[-1, -2], a[-1, -1] = 2 * h[0], h[0], h[-1], 2 * h[-1]
            b[-1] = 6 * (d[0] - d[-1])
        else:
            a[0, 0], a[0, 1], b[0] = 2 * h[0], h[0], 6 * (d[0] - slopes[0])
            a[-1, -1], a[-1, -2], b[-1] = 2 * h[-1], h[-1], 6 * (slopes[1] - d[-1])
        self.x, self.y, self.m, self.h = x, y, np.linalg.solve(a, b), h

    def __call__(self, t):
        x, y, m = self.x, self.y, self.m
        t = np.asarray(t, float)
        if self.closed:
            t = x[0] + np.mod(t - x[0], 1.0)
        i = np.clip(np.searchsorted(x, t, side="right") - 1, 0, len(x) - 2)
        h, u, v = self.h[i], x[i + 1] - t, t - x[i]
        return (m[i] * u**3 + m[i + 1] * v**3) / (6 * h) + (y[i] / h - m[i] * h / 6) * u + (y[i + 1] / h - m[i + 1] * h / 6) * v


def wave(phase, amount, peak, second=0.0, peak2=0.0):
    """Swing of one cycle, highest at `peak`, with an optional part of twice the pace."""
    phase = np.asarray(phase, float)
    return amount * np.cos(2 * np.pi * (phase - peak)) + second * np.cos(4 * np.pi * (phase - peak2))


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def turn(axis, a):
    """Matrices (n, 3, 3) for turns by the angles `a` about a world axis."""
    a = np.atleast_1d(np.asarray(a, float))
    c, s, m = np.cos(a), np.sin(a), np.zeros((len(a), 3, 3))
    i, j, k = {"x": (0, 1, 2), "y": (1, 2, 0), "z": (2, 0, 1)}[axis]
    m[:, i, i] = 1.0
    m[:, j, j], m[:, j, k], m[:, k, j], m[:, k, k] = c, -s, s, c
    return m


def flat(v, a):
    """Vectors (y, z) `v` turned by the angles `a` in the side view."""
    c, s = np.cos(a), np.sin(a)
    return np.stack([v[..., 0] * c - v[..., 1] * s, v[..., 0] * s + v[..., 1] * c], -1)


def angle(v):
    return np.arctan2(v[..., 1], v[..., 0])


# --------------------------------------------------------------------------------------------------
# Skeleton and pose
# --------------------------------------------------------------------------------------------------


class Skeleton:
    """Rest places and parents of all bones; parents come first."""

    def __init__(self, heads, parents):
        self.head = h = {n: np.array(q, float) for n, q in heads.items()}
        self.parent, self.order = parents, list(heads)
        self.scale = h["FrontShin_R"][2] / 0.531  # 1 for the horse
        self.crown = {"Front": h["FrontPastern_R"], "Rear": h["RearPastern_R"] + 0.55 * (h["RearFoot_R"] - h["RearPastern_R"])}


class Pose:
    """Turns and shifts of the bones over `n` frames, relative to their parents, in the world's axes at rest."""

    def __init__(self, sk, n):
        self.sk, self.n, self.rot, self.move = sk, n, {}, {}

    def set(self, bone, rot=None, move=None):
        if bone in self.sk.head:
            if rot is not None:
                self.rot[bone] = rot
            if move is not None:
                self.move[bone] = move

    def solve(self):
        """World turns (n, 3, 3) and joint places (n, 3) of all bones."""
        d, p, one, zero = {}, {}, np.repeat(np.eye(3)[None], self.n, 0), np.zeros((self.n, 3))
        for b in self.sk.order:
            up, h = self.sk.parent[b], self.sk.head[b]
            r, m = self.rot.get(b, one), self.move.get(b, zero)
            if up is None:
                d[b], p[b] = r, h + m
            else:
                d[b] = d[up] @ r
                p[b] = p[up] + np.einsum("nij,nj->ni", d[up], h - self.sk.head[up] + m)
        return d, p


# --------------------------------------------------------------------------------------------------
# Gait
# --------------------------------------------------------------------------------------------------

FRONT = ("FrontThigh_", "FrontShin_", "FrontFetlock_", "FrontPastern_", "FrontFoot_")
REAR = ("RearThigh_", "RearShin_", "RearHock_", "RearPastern_", "RearFoot_")


# How much of its speed on the ground a joint already has when the hoof lands, and keeps when it leaves. The upper leg
# sweeps on without a break, but the impact makes the other joints give way all at once.
LAND = dict(a=1.0, lean=0.5, fold=0.25, ankle=0.35, sole=0.35, slide=0.1)
OFF = dict(a=0.7, lean=0.5, fold=0.7, ankle=0.6, sole=0.3, slide=0.1)


class Gait:
    """One gait of one mount. `g` holds its numbers, see GAITS: angles in degrees, lengths in metres of the horse, times
    as shares of the cycle. For a leg they are

    a     turn of the upper leg against the trunk        fold   bend of the knee, or of stifle and hock together
    ankle turn of the pastern against the cannon bone    sole   turn of the hoof against the pastern
    lean  turn toward the middle of the body             slide  way of the shoulder blade up along the ribs

    `air` holds the points of a joint's curve while the hoof is in the air, as shares of that time.
    """

    def __init__(self, sk, g):
        self.sk, self.g, self.k = sk, g, sk.scale

    def trunk(self, pose, ph):
        """Set the bones from the pelvis to the head for the phases `ph`. Returns the pitch of chest and pelvis."""
        g, k, h, still = self.g, self.k, self.sk.head, lambda ph: np.zeros(len(ph))
        hip, sh = h["RearThigh_R"] * (0, 1, 1), h["FrontThigh_R"] * (0, 1, 1)
        sway, surge, croup, withers = (g.get(n, still)(ph) * k for n in ("sway", "surge", "croup", "withers"))
        bend, rock, yaw, turned = (g.get(n, still)(ph) * DEG for n in ("bend", "roll", "yaw", "look"))
        pitch = g["pitch"](ph) * DEG if "pitch" in g else np.arctan2(withers - croup, sh[1] - hip[1])
        pelvis = pitch + 0.55 * bend  # it tucks under when the back is round
        chest = pelvis - bend
        pose.set("Pelvis", turn("z", yaw) @ turn("y", rock) @ turn("x", pelvis), np.zeros((pose.n, 3)))
        for b, part in (("Spine_01", 0.45), ("Spine_02", 0.30), ("Spine_03", 0.25)):
            pose.set(b, turn("x", -part * bend) @ turn("y", -0.45 * rock) @ turn("z", -0.6 * yaw))
        neck, head = g["neck"](ph) * DEG, g["head"](ph) * DEG
        for b, part, throat in (("Neck_01", 0.50, 0.0), ("Neck_02", 0.35, 0.08), ("Neck_03", 0.15, 0.30)):
            pose.set(b, turn("x", part * (neck - chest) + throat * (head - neck)) @ turn("y", -0.2 * rock) @ turn("z", 0.25 * turned - 0.15 * yaw))
        pose.set("Head", turn("x", 0.62 * (head - neck)) @ turn("z", 0.4 * turned))
        # the hip, or the point halfway between hip and shoulder, gets the wanted place
        d, p = pose.solve()
        ends = [p[b] + np.einsum("nij,j->ni", d[b], q - h[b]) for b, q in (("Pelvis", hip), ("Chest", sh))]
        if "pitch" in g:
            pose.set("Pelvis", move=hip + np.stack([sway, surge, croup], -1) - ends[0])
        else:
            pose.set("Pelvis", move=0.5 * (hip + sh) + np.stack([sway, surge, 0.5 * (croup + withers)], -1) - 0.5 * (ends[0] + ends[1]))
        return chest, pelvis

    def sole(self, leg, side, u):
        """The hoof at the share `u` of its time on the ground: fetlock in side view, turn of the hoof, drop of the pastern.

        The toe stays on the ground; toward the end the hoof rolls over it."""
        h, k = self.sk.head, self.k
        foot, crown = h[side + "Foot_R"][1:], self.sk.crown[side][1:]
        fetlock = h["FrontFetlock_R" if side == "Front" else "RearPastern_R"][1:]
        toe, off = leg["toe"] * k, leg["off"]
        y = foot[0] + (leg["reach"] - leg["length"] * u) * k + toe
        roll = -leg["roll"] * DEG * np.clip((u - off) / (1.0 - off), 0.0, None) ** 2
        drop = leg["drop"](u) * DEG
        c = np.stack([y, np.zeros_like(y)], -1) + flat(np.array([-toe, 0.0]), roll) + flat(crown - foot, roll)
        return c + flat(fetlock - crown, roll + drop), roll, drop

    def grounded(self, leg, side, s, start, duty, u):
        """Joint angles of a leg while its hoof is on the ground."""
        sk, sgn = self.sk, 1.0 if s == "R" else -1.0
        pose = Pose(sk, len(u))
        tau = u * duty
        chest, pelvis = self.trunk(pose, np.mod(start + tau, 1.0))
        d, p = pose.solve()
        f, roll, drop = self.sole(leg, side, u)
        track = sk.head[side + "Foot_R"][0] if leg["track"] is None else leg["track"] * self.k
        goal = np.column_stack([np.full(len(u), sgn * track), f])
        q = [sk.head[n + s] * (0, 1, 1) for n in (FRONT[:3] if side == "Front" else REAR[:4])]
        bones, out = [(b - a)[1:] for a, b in zip(q, q[1:])], {}
        if side == "Front":
            base, fold = chest, leg["knee"](u) * -DEG
            line = bones[0] + flat(bones[1], fold)
            turned, up = self.blade(leg, s, d["Chest"], tau)
            root = p["Scapula_" + s] + np.einsum("nij,j->ni", turned, sk.head["FrontThigh_" + s] - sk.head["Scapula_" + s])
            b, r = np.einsum("ni,ni->n", up, root - goal), root - goal
            out["slide"] = np.sqrt(np.maximum(b * b - np.einsum("ni,ni->n", r, r) + (line**2).sum(-1), 0.0)) - b
            root = root + out["slide"][:, None] * up
        else:
            base, root = pelvis, p["RearThigh_" + s]
            want = np.linalg.norm(goal - root, axis=1)
            line_of = lambda x: bones[0] + flat(bones[1], -x) + bones[2]
            lo, hi = np.full(len(u), -27.0 * DEG), np.full(len(u), 95.0 * DEG)
            for _ in range(40):
                mid = 0.5 * (lo + hi)
                far = np.linalg.norm(line_of(mid), axis=-1) > want
                lo, hi = np.where(far, mid, lo), np.where(far, hi, mid)
            fold = 0.5 * (lo + hi)
            line = line_of(fold)
            self.short[side, s] = max(self.short.get((side, s), 0.0), float((want - np.linalg.norm(line, axis=-1)).max()))
        r = goal - root
        out["lean"] = -np.arctan2(r[:, 0], -r[:, 2])
        whole = np.stack([r[:, 1], -np.hypot(r[:, 0], r[:, 2])], -1)
        a = (angle(whole) - angle(line) - base + np.pi) % (2 * np.pi) - np.pi
        cannon = base + a + (fold if side == "Front" else 0.0)
        return dict(out, a=a, fold=fold, ankle=roll + drop - cannon, sole=-drop)

    def blade(self, leg, s, chest, tau):
        """Turn of the shoulder blade in the world and the direction in which it slides."""
        h = self.sk.head
        w = h["Scapula_" + s] - h["FrontThigh_" + s]
        return chest @ turn("x", leg["blade"](tau) * DEG), np.einsum("nij,j->ni", chest, w / np.linalg.norm(w))

    def leg(self, pose, ph, side, s, start, duty):
        """Set all bones of one leg for the phases `ph`. Its hoof lands at `start` and stays down for `duty`."""
        leg, eps = self.g[side.lower()], 1e-3
        tau = np.mod(ph - start, 1.0)
        if duty >= 1.0:
            val, on = self.grounded(leg, side, s, start, 1.0, tau), tau >= 0.0
        else:
            on = tau < duty
            first, last, now = (self.grounded(leg, side, s, start, duty, u) for u in (np.array([0.0, eps]), np.array([1.0 - eps, 1.0]), tau[on] / duty))
            val, air = {}, leg["air"][s] if s in leg["air"] else leg["air"]
            for n in first:
                unit = self.k if n == "slide" else (-DEG if n == "lean" and s == "L" else DEG)
                keys = [(duty, last[n][1])] + [(duty + (1 - duty) * a, x * unit) for a, x in air.get(n, ())] + [(1.0, first[n][0])]
                ends = [np.diff(e[n])[0] / (eps * duty) * soft for e, soft in ((last, OFF[n]), (first, LAND[n]))]
                val[n] = Curve(keys, ends)(np.maximum(tau, duty))
                val[n][on] = now[n]
        self.place(pose, side, s, leg, tau, val)
        return dict(val, on=on, tau=tau)

    def place(self, pose, side, s, leg, tau, val):
        """Turn joint angles into turns of the bones."""
        sk, (d, p) = self.sk, pose.solve()
        if side == "Front":
            up, _ = self.blade(leg, s, d["Chest"], tau)
            w = sk.head["Scapula_" + s] - sk.head["FrontThigh_" + s]
            pose.set("Scapula_" + s, turn("x", leg["blade"](tau) * DEG), val["slide"][:, None] * w / np.linalg.norm(w))
            trunk, names, steps = d["Chest"], FRONT[:4], ("a", "fold", "ankle", "sole")
        else:
            up = trunk = d["Pelvis"]
            names, steps = REAR, ("a", "-fold", "fold", "ankle", "sole")
        total = np.arctan2(trunk[:, 2, 1], trunk[:, 1, 1])
        for bone, step in zip(names, steps):
            total = total + (-val["fold"] if step == "-fold" else val[step])
            world = turn("x", total) if step == "sole" else turn("y", val["lean"]) @ turn("x", total)
            rel = np.swapaxes(up, 1, 2) @ world
            pose.set(bone + s, rel)
            if bone == "RearFoot_":  # this bone stands on the ground, but the hoof turns about its crown
                c = sk.crown["Rear"] * (1.0 if s == "R" else -1.0, 1, 1) - sk.head["RearFoot_" + s]
                pose.set(bone + s, move=c - np.einsum("nij,j->ni", rel, c))
            up = world

    def frames(self, n):
        """The whole cycle in `n` frames, and the joint angles of every leg."""
        ph, pose, self.short = np.arange(n) / n, Pose(self.sk, n), {}
        self.trunk(pose, ph)
        legs = {(side, s): self.leg(pose, ph, side, s, *when) for (side, s), when in self.g["steps"].items()}
        for bone, (axis, f) in self.g.get("extra", {}).items():
            for name in [bone] if bone in self.sk.head else [bone + "_R", bone + "_L"]:
                pose.set(name, turn(axis, f(ph) * DEG))
        return pose, legs


# --------------------------------------------------------------------------------------------------
# Numbers
# --------------------------------------------------------------------------------------------------

# What sets the mounts apart. Pairs hold a number for the gallop and one for the trot: mean pitch of neck and head, extra
# lift of knees and hocks and of the tail in degrees, height of the bounce and bend of the back as shares of the horse's.
# `strap` keeps the forelegs of the gallop clear of a belly strap close behind them: it opens the folded knee by so many
# degrees, and the forearm swings back less.
# `frames` is the length of a cycle, `down` how long and over how many metres (of a horse) a hoof stays on the ground,
# `pair` the time between the two hind and the two fore hooves in the gallop.
MANNERS = {
    "mount_pony": dict(neck=(-19, 0), head=(-5, -5), lift=(5, 10), tail=(6, 8), bounce=(1.18, 1.25), bend=(1.0, 1.0),
                       frames=(20, 30), down=((4, 1.30), (8, 0.92)), pair=(2, 3), strap=14),
    "mount_horse": dict(neck=(-31, -6), head=(-1, -1), lift=(0, 0), tail=(0, 0), bounce=(1.0, 1.0), bend=(1.0, 1.0),
                        frames=(24, 40), down=((5, 1.26), (11, 0.90)), pair=(3, 4)),
    "mount_unicorn": dict(neck=(-22, 2), head=(-6, -7), lift=(5, 13), tail=(6, 8), bounce=(1.05, 1.35), bend=(1.0, 1.0),
                          frames=(24, 40), down=((5, 1.26), (11, 0.90)), pair=(3, 4)),
    "mount_kirin": dict(neck=(-15, 3), head=(-1, -3), lift=(3, 7), tail=(8, 8), bounce=(1.10, 1.20), bend=(1.45, 1.5),
                        frames=(24, 40), down=((4, 1.14), (11, 0.90)), pair=(2, 3)),
}


def manners(mount_id, i):
    """Numbers of a mount for the gallop (0) or the trot (1), and the length of a frame as a share of the cycle."""
    m = {n: v if n in ("pair", "strap") else v[i] for n, v in MANNERS[mount_id].items()}
    return m, 1.0 / m["frames"]


def shifted(points, by, shares):
    return [(t, x + by * share) for (t, x), share in zip(points, shares)]


def gallop(mount_id):
    m, f = manners(mount_id, 0)
    up, high, (hind, fore), (down, way), free = m["lift"], m["bounce"], m["pair"], m["down"], m.get("strap", 0)
    lead = 7 * m["frames"] // 24
    return dict(
        frames=m["frames"],
        steps={("Rear", "R"): (0, down * f), ("Rear", "L"): (hind * f, down * f), ("Front", "R"): (lead * f, down * f), ("Front", "L"): ((lead + fore) * f, down * f)},
        croup=lambda ph: wave(ph, 0.100 * high, 0.655) - 0.055,
        withers=lambda ph: wave(ph, 0.055 * high, 0.935) - 0.060,
        bend=lambda ph: wave(ph, 7.0 * m["bend"], 0.93),
        sway=lambda ph: wave(ph, 0.008, 0.10), roll=lambda ph: wave(ph, 1.4, 0.60), yaw=lambda ph: wave(ph, 1.2, 0.85),
        neck=lambda ph: wave(ph, 4.5, 0.05) + m["neck"],
        head=lambda ph: wave(ph, 2.0, 0.12) + m["head"],
        front=dict(
            reach=(0.492 + 0.007 * free) * way, length=way, track=0.085, toe=0.078, off=0.55, roll=42.0,
            drop=Curve([(0, 0), (0.45, 33), (1, -6)], (60, -40)), knee=lambda u: 4.0 * np.sin(np.pi * u) ** 2,
            blade=Curve([(0.0, 12), (0.21, -11), (0.42, -9), (0.70, 6), (0.90, 14)]),
            air=dict(a=shifted(((0.22, -20 + 0.7 * free), (0.48, 20), (0.70, 48), (0.86, 50)), up, (0, 0.6, 1, 0.5)), fold=shifted(((0.20, -62), (0.45, -103 + free), (0.70, -72), (0.88, -20)), -up, (0, 0, 1, 0.7)),
                     ankle=((0.22, -50), (0.5, -40), (0.8, -20)), sole=((0.3, -5), (0.7, 0)), slide=((0.3, 0.0), (0.7, 0.0)), lean=((0.2, 7), (0.45, 7), (0.7, 3)))),
        rear=dict(
            reach=0.524 * way, length=way, track=0.125, toe=0.075, off=0.55, roll=45.0,
            drop=Curve([(0, 0), (0.45, 30), (1, -6)], (55, -40)),
            air=dict(a=((0.10, -24), (0.25, -5), (0.45, 20), (0.68, 39), (0.86, 40)), fold=((0.10, 6), (0.25, 26), (0.45, 49), (0.68, 47), (0.88, 17)),
                     ankle=((0.15, -40), (0.40, -48), (0.8, -20)), sole=((0.3, -5), (0.7, 0)), lean=((0.35, -3), (0.6, -10), (0.85, -6)))),
        extra={"Tail_01": ("x", lambda ph: wave(ph, 3.0, 0.80) - m["tail"]), "Tail_02": ("x", lambda ph: wave(ph, 3.5, 0.90))},
    )


def trot(mount_id):
    m, f = manners(mount_id, 1)
    up, high, (down, way), half = m["lift"], m["bounce"], m["down"], m["frames"] // 2
    two = lambda ph, amount, peak: amount * np.cos(4 * np.pi * (ph - peak))
    return dict(
        frames=m["frames"],
        steps={("Front", "L"): (0, down * f), ("Rear", "R"): (f, down * f), ("Front", "R"): (half * f, down * f), ("Rear", "L"): ((half + 1) * f, down * f)},
        croup=lambda ph: two(ph, 0.036 * high, 0.350) - 0.054,
        withers=lambda ph: two(ph, 0.034 * high, 0.425) - 0.036,
        bend=lambda ph: two(ph, 1.6 * m["bend"], 0.40),
        sway=lambda ph: wave(ph, 0.008, 0.10), roll=lambda ph: wave(ph, 1.8, 0.60), yaw=lambda ph: wave(ph, 1.6, 0.85),
        neck=lambda ph: two(ph, 2.2, 0.03) + m["neck"],
        head=lambda ph: two(ph, 1.0, 0.08) + m["head"],
        front=dict(
            reach=0.511 * way, length=way, track=0.088, toe=0.078, off=0.60, roll=38.0,
            drop=Curve([(0, 0), (0.5, 22), (1, -4)], (30, -25)), knee=lambda u: 2.0 * np.sin(np.pi * u) ** 2,
            blade=Curve([(0.0, 9), (0.275, -8), (0.45, -7), (0.70, 3), (0.90, 10)]),
            air=dict(a=shifted(((0.12, -13), (0.25, 2), (0.48, 24), (0.70, 39), (0.86, 37)), up, (0, 0.2, 0.8, 1, 0.5)),
                     fold=shifted(((0.12, -34), (0.25, -66), (0.45, -90), (0.68, -64), (0.86, -14)), -up, (0, 0.2, 0.3, 1.2, 0.8)),
                     ankle=((0.22, -45), (0.5, -40), (0.8, -16)), sole=((0.3, -5), (0.7, 0)), slide=((0.3, 0.0), (0.7, 0.0)), lean=((0.12, 8), (0.6, 4)))),
        rear=dict(
            reach=0.467 * way, length=way, track=0.150, toe=0.075, off=0.60, roll=48.0,
            drop=Curve([(0, 0), (0.5, 20), (1, -4)], (30, -25)),
            air=dict(a=shifted(((0.15, -16), (0.42, 10), (0.66, 25), (0.84, 27)), up, (0, 0.4, 0.6, 0.3)), fold=shifted(((0.15, 14), (0.40, 45), (0.66, 44), (0.88, 14)), up, (0, 0.3, 0.4, 0.4)),
                     ankle=((0.2, -36), (0.45, -42), (0.8, -16)), sole=((0.3, -5), (0.7, 0)), lean=((0.45, 0), (0.75, -3)))),
        extra={"Tail_01": ("x", lambda ph: two(ph, 1.5, 0.45) - m["tail"]), "Tail_02": ("x", lambda ph: two(ph, 2.0, 0.55))},
    )


def stand(mount_id):
    flatfoot = dict(reach=0.0, length=0.0, toe=0.078, off=0.9, roll=0.0, drop=lambda u: 0.0 * u)
    return dict(
        frames=120,
        steps={(side, s): (0.0, 1.0) for side in ("Front", "Rear") for s in "RL"},
        croup=lambda ph: wave(ph, 0.0035, 0.55) - 0.004,
        withers=lambda ph: wave(ph, 0.0045, 0.50) - 0.005,
        bend=lambda ph: wave(ph, 0.5, 0.05), sway=lambda ph: wave(ph, 0.006, 0.25), roll=lambda ph: wave(ph, 0.5, 0.25),
        neck=lambda ph: wave(ph, 1.2, 0.58, 0.35, 0.10) - 0.5, head=lambda ph: wave(ph, 1.8, 0.68, 0.6, 0.30) - 0.5,
        look=lambda ph: 2.6 * np.sin(2 * np.pi * ph) + 0.6 * np.sin(4 * np.pi * ph),
        front=dict(flatfoot, track=None, knee=lambda u: 0.0 * u, blade=lambda t: 0.0 * t),
        rear=dict(flatfoot, track=None),
        extra={"Tail_01": ("x", lambda ph: wave(ph, 1.5, 0.3)), "Tail_02": ("z", lambda ph: 2.8 * np.sin(2 * np.pi * ph) + 0.8 * np.sin(4 * np.pi * ph))},
    )


def rearing(mount_id):
    """Crouch, lift the forehand and paw, come down and settle. Both hind hooves stay where they are."""
    path = lambda *points: Curve(points, (0.0, 0.0))
    return dict(
        frames=120,
        steps={("Rear", "R"): (0.0, 1.0), ("Rear", "L"): (0.0, 1.0), ("Front", "R"): (0.795, 0.425), ("Front", "L"): (0.775, 0.425)},
        pitch=path((0, 0), (0.09, 0.3), (0.18, 4.5), (0.30, 21), (0.42, 37), (0.52, 39), (0.62, 32), (0.72, 13), (0.80, 0.8), (0.86, -1.6), (0.93, -0.4), (1, 0)),
        croup=path((0, 0), (0.09, -0.035), (0.19, -0.105), (0.32, -0.155), (0.45, -0.150), (0.60, -0.140), (0.72, -0.10), (0.82, -0.055), (0.90, -0.020), (1, 0)),
        surge=path((0, 0), (0.12, -0.015), (0.22, -0.045), (0.40, -0.13), (0.55, -0.14), (0.70, -0.09), (0.82, -0.02), (0.92, 0.0), (1, 0)),
        bend=path((0, 0), (0.18, 5), (0.32, 2), (0.45, -4), (0.60, 0), (0.75, 5), (0.86, 3), (1, 0)),
        neck=path((0, 0), (0.12, -6), (0.20, -9), (0.32, 12), (0.44, 26), (0.56, 25), (0.68, 14), (0.80, -4), (0.88, -9), (0.95, -2), (1, 0)),
        head=path((0, 0), (0.12, -8), (0.20, -10), (0.33, 3), (0.46, 12), (0.58, 6), (0.70, -3), (0.82, -8), (0.90, -7), (1, 0)),
        roll=path((0, 0), (0.35, 1.5), (0.55, -1.5), (0.75, 0.5), (1, 0)), look=path((0, 0), (0.3, 3), (0.5, 7), (0.7, 2), (1, 0)),
        front=dict(
            reach=0.0, length=0.0, track=None, toe=0.078, off=0.80, roll=22.0,
            drop=Curve([(0, 0), (0.12, 16), (0.35, 2), (0.6, 0), (1, 0)], (20, 0)), knee=Curve([(0, 0), (0.12, 5), (0.35, 0), (0.7, 0), (1, 2)], (0, 0)),
            blade=Curve([(0.0, 3), (0.2, 0), (0.42, 0), (0.6, 8), (0.8, 10)]),
            air=dict(R=dict(a=((0.20, 16), (0.40, 38), (0.55, 48), (0.72, 40), (0.88, 14)), fold=((0.16, -50), (0.38, -96), (0.55, -80), (0.70, -98), (0.86, -36)),
                            ankle=((0.2, -40), (0.5, -45), (0.8, -30)), sole=((0.5, 0),), slide=((0.5, 0.0),), lean=((0.5, 1.5),)),
                     L=dict(a=((0.18, 14), (0.38, 46), (0.52, 38), (0.70, 47), (0.88, 16)), fold=((0.16, -48), (0.36, -82), (0.52, -101), (0.70, -78), (0.86, -36)),
                            ankle=((0.2, -40), (0.5, -45), (0.8, -30)), sole=((0.5, 0),), slide=((0.5, 0.0),), lean=((0.5, 1.5),)))),
        rear=dict(reach=0.0, length=0.0, track=None, toe=0.078, off=0.9, roll=0.0, drop=path((0, 0), (0.2, 4), (0.45, 9), (0.65, 6), (0.85, 1), (1, 0))),
        extra={"Tail_01": ("x", path((0, 0), (0.25, -8), (0.45, -26), (0.65, -14), (0.85, -4), (1, 0)))},
    )


GAITS = {"anim_move_fast": gallop, "anim_move_slow": trot, "anim_idle": stand, "anim_signature": rearing}


# --------------------------------------------------------------------------------------------------
# Into the model
# --------------------------------------------------------------------------------------------------


def quaternions(m):
    """Unit quaternions (w, x, y, z) of turns (n, 3, 3), each on the same side as the one before it."""
    out = np.empty((len(m), 4))
    for i, r in enumerate(m):
        k = np.array([[r[0, 0] - r[1, 1] - r[2, 2], 0, 0, 0], [r[0, 1] + r[1, 0], r[1, 1] - r[0, 0] - r[2, 2], 0, 0],
                      [r[0, 2] + r[2, 0], r[1, 2] + r[2, 1], r[2, 2] - r[0, 0] - r[1, 1], 0],
                      [r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1], r[0, 0] + r[1, 1] + r[2, 2]]]) / 3.0
        x, y, z, w = np.linalg.eigh(k)[1][:, -1]
        q = np.array([w, x, y, z])
        out[i] = -q if q @ (out[i - 1] if i else np.array([1.0, 0, 0, 0])) < 0 else q
    return out


def skeleton_of(arm):
    bones = arm.data.bones
    return Skeleton({b.name: b.head_local[:] for b in bones}, {b.name: b.parent.name if b.parent else None for b in bones})


def bake(arm, mount_id):
    """Replace all clips of the armature by the four movements of this mount, one key per frame at 60 Hz."""
    import bpy

    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    bpy.context.scene.render.fps = FPS
    anim, sk = arm.animation_data_create(), skeleton_of(arm)
    rest = {b.name: np.array(b.matrix_local.to_3x3()) for b in arm.data.bones}
    for name, make in GAITS.items():
        g = make(mount_id)
        n = g["frames"]
        pose, _ = Gait(sk, g).frames(n)
        action = bpy.data.actions.new(name)
        slot = action.slots.new(id_type="OBJECT", name=arm.name)
        bag = action.layers.new("Layer").strips.new(type="KEYFRAME").channelbag(slot, ensure=True)
        frames = np.arange(n + 1, dtype=np.float32)
        for bone in sk.order:
            b = rest[bone]
            tracks = []
            if bone in pose.rot:
                tracks.append(("rotation_quaternion", quaternions(b.T @ pose.rot[bone] @ b)))
            if bone in pose.move:
                tracks.append(("location", pose.move[bone] @ b))
            for path, values in tracks:
                values = np.vstack([values, values[:1]])
                if path == "rotation_quaternion" and values[-1] @ values[-2] < 0:
                    values[-1] *= -1
                for i in range(values.shape[1]):
                    fc = bag.fcurves.new(f'pose.bones["{bone}"].{path}', index=i)
                    fc.keyframe_points.add(n + 1)
                    fc.keyframe_points.foreach_set("co", np.stack([frames, values[:, i].astype(np.float32)], 1).ravel())
                    fc.keyframe_points.foreach_set("interpolation", [1] * (n + 1))
                    fc.update()
        track = anim.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.action_slot = slot
        strip.name = name
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
