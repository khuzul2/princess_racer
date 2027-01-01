"""Movements of the lion: standing, trot, rotary gallop and the pounce with its roar.

Works like `ground_gaits.py`, but a cat walks on its toes and bends its back: under the shoulder and the hip two long bones
follow the wrist or the hock, whose place comes from the paw on the ground and from how far the heel has risen above it.
"""
import math

import numpy as np

import ground_gaits as gg
from ground_gaits import DEG, Curve, Pose, angle, ease, flat, pulse, turn, wave

FRONT = ("FrontThigh_", "FrontShin_", "FrontFetlock_", "FrontPastern_")
REAR = ("RearThigh_", "RearShin_", "RearHock_", "RearPastern_")
BACK = (("Spine_01", 0.46), ("Spine_02", 0.16), ("Spine_03", 0.08), ("Spine_04", 0.07), ("Spine_05", 0.09), ("Chest", 0.14))  # shares of the bend of the back
LAND = dict(a=0.45, lean=0.5, fold=0.25, ankle=0.35, sole=0.3)
OFF = dict(a=0.8, lean=0.5, fold=0.7, ankle=0.6, sole=0.4)


class Skeleton:
    """Rest places and parents of all bones; parents come first."""

    def __init__(self, heads, parents):
        self.head = {n: np.array(q, float) for n, q in heads.items()}
        self.parent, self.order, self.scale = parents, list(heads), 1.0


class Gait(gg.Gait):
    """One gait. Lengths are metres of the lion, angles degrees, times shares of the cycle. For a leg they are

    a     turn of the upper leg against the trunk   fold   turn of the lower leg against the upper one
    ankle turn of the middle foot against that      sole   turn of the toes against the middle foot
    lean  turn toward the middle of the body        rise   way of the shoulder blade up along the ribs, by the time since landing

    On the ground `heel` is the turn of the middle foot in the world: positive while the heel sinks, negative as it lifts.
    """

    def trunk(self, pose, ph):
        """Set the bones from the pelvis to the head for the phases `ph`. Returns the pitch of chest and pelvis."""
        g, h, still = self.g, self.sk.head, lambda ph: np.zeros(len(ph))
        hip, sh = h["RearThigh_R"] * (0, 1, 1), h["FrontThigh_R"] * (0, 1, 1)
        sway, surge, croup, withers = (g.get(n, still)(ph) for n in ("sway", "surge", "croup", "withers"))
        bend, rock, yaw, turned = (g.get(n, still)(ph) * DEG for n in ("bend", "roll", "yaw", "look"))
        pitch = g["pitch"](ph) * DEG if "pitch" in g else np.arctan2(sh[2] + withers - hip[2] - croup, sh[1] - hip[1]) - math.atan2(sh[2] - hip[2], sh[1] - hip[1])
        pelvis = pitch + 0.62 * bend
        chest = pelvis - bend
        pose.set("Pelvis", turn("z", yaw) @ turn("y", rock) @ turn("x", pelvis), np.zeros((pose.n, 3)))
        for b, part in BACK:
            pose.set(b, turn("x", -part * bend) @ turn("y", -1.35 * part * rock) @ turn("z", -1.8 * part * yaw))
        neck, head = g["neck"](ph) * DEG, g["head"](ph) * DEG
        for b, part, throat in (("Neck_01", 0.45, 0.0), ("Neck_02", 0.35, 0.10), ("Neck_03", 0.20, 0.25)):
            pose.set(b, turn("x", part * (neck - chest) + throat * (head - neck)) @ turn("y", -0.2 * rock) @ turn("z", 0.22 * turned - 0.15 * yaw))
        pose.set("Head", turn("x", 0.65 * (head - neck)) @ turn("z", 0.45 * turned))
        d, p = pose.solve()
        ends = [p[b] + np.einsum("nij,j->ni", d[b], q - h[b]) for b, q in (("Pelvis", hip), ("Chest", sh))]
        if "pitch" in g:
            pose.set("Pelvis", move=hip + np.stack([sway, surge, croup], -1) - ends[0])
        else:
            pose.set("Pelvis", move=0.5 * (hip + sh) + np.stack([sway, surge, 0.5 * (croup + withers)], -1) - 0.5 * (ends[0] + ends[1]))
        return chest, pelvis

    def paw(self, leg, side, u):
        """The paw at the share `u` of its time on the ground: place of wrist or hock, turn of the middle foot and of the toes."""
        h = self.sk.head
        foot, knuckle, ankle = (h[side + n + "_R"][1:] for n in ("Foot", "Pastern", "Fetlock" if side == "Front" else "Hock"))
        toe, off = leg["toe"], leg["off"]
        y = foot[0] + leg["reach"] - leg["length"] * u + toe
        roll = -leg["roll"] * DEG * np.clip((u - off) / max(1e-6, 1.0 - off), 0.0, None) ** 2
        heel = leg["heel"](u) * DEG
        c = np.stack([y, np.zeros_like(y)], -1) + flat(np.array([-toe, 0.0]) + knuckle - foot, roll)
        return c + flat(ankle - knuckle, heel), heel, roll

    def grounded(self, leg, side, s, start, duty, u):
        """Joint angles of a leg while its paw is on the ground."""
        sk, sgn = self.sk, 1.0 if s == "R" else -1.0
        pose, tau = Pose(sk, len(u)), u * duty
        chest, pelvis = self.trunk(pose, np.mod(start + tau, 1.0))
        d, p = pose.solve()
        f, heel, roll = self.paw(leg, side, u)
        names = FRONT if side == "Front" else REAR
        track = sk.head[names[2] + "R"][0] if leg["track"] is None else leg["track"]
        goal = np.column_stack([np.full(len(u), sgn * track), f])
        q = [sk.head[n + s] * (0, 1, 1) for n in names[:3]]
        upper, lower = ((b - a)[1:] for a, b in zip(q, q[1:]))
        if side == "Front":
            turned, slide = self.blade(leg, s, d["Chest"], tau)
            base, root = chest, p["Scapula_" + s] + np.einsum("nij,j->ni", turned, sk.head["FrontThigh_" + s] - sk.head["Scapula_" + s]) + slide
        else:
            base, root = pelvis, p["RearThigh_" + s]
        r = goal - root
        far, a, b = np.linalg.norm(r, axis=1), np.linalg.norm(upper), np.linalg.norm(lower)
        self.short[side, s] = max(self.short.get((side, s), -9.0), float((far - a - b).max()))
        inside = np.arccos(np.clip((a * a + b * b - far * far) / (2 * a * b), -1.0, 1.0))  # angle in the elbow or stifle
        rest = math.acos(np.clip(-(upper @ lower) / (a * b), -1.0, 1.0))
        fold = (rest - inside) * (1.0 if side == "Front" else -1.0)  # an elbow closes forward, a stifle backward
        line = upper + flat(lower, fold)
        whole = np.stack([r[:, 1], -np.hypot(r[:, 0], r[:, 2])], -1)
        first = (angle(whole) - angle(line) - base + np.pi) % (2 * np.pi) - np.pi
        return dict(a=first, fold=fold, ankle=heel - base - first - fold, sole=roll - heel, lean=-np.arctan2(r[:, 0], -r[:, 2]))

    def blade(self, leg, s, chest, tau):
        """Turn of the shoulder blade in the world and its way along the ribs."""
        h = self.sk.head
        w = h["Scapula_" + s] - h["FrontThigh_" + s]
        w = w * (0, 1, 1) / np.linalg.norm(w[1:])
        return chest @ turn("x", leg["blade"](tau) * DEG), np.einsum("nij,j->ni", chest, w) * leg["rise"](tau)[:, None]

    def leg(self, pose, ph, side, s, start, duty):
        """Set all bones of one leg for the phases `ph`. Its paw lands at `start` and stays down for `duty`."""
        leg, eps = self.g[side.lower()], 1e-3
        tau = np.mod(ph - start, 1.0)
        if duty >= 1.0:
            val, on = self.grounded(leg, side, s, start, 1.0, tau), tau >= 0.0
        else:
            on = tau < duty
            first, last, now = (self.grounded(leg, side, s, start, duty, u) for u in (np.array([0.0, eps]), np.array([1.0 - eps, 1.0]), tau[on] / duty))
            val, air = {}, leg["air"][s] if s in leg["air"] else leg["air"]
            for n in first:
                unit = -DEG if n == "lean" and s == "L" else DEG
                keys = [(duty, last[n][1])] + [(duty + (1 - duty) * a, x * unit) for a, x in air.get(n, ())] + [(1.0, first[n][0])]
                ends = [np.diff(e[n])[0] / (eps * duty) * soft for e, soft in ((last, OFF[n]), (first, LAND[n]))]
                val[n] = Curve(keys, ends)(np.maximum(tau, duty))
                val[n][on] = now[n]
        self.place(pose, side, s, leg, tau, val)
        return dict(val, on=on, tau=tau)

    def place(self, pose, side, s, leg, tau, val):
        """Turn joint angles into turns of the bones."""
        sk, (d, _) = self.sk, pose.solve()
        if side == "Front":
            up, slide = self.blade(leg, s, d["Chest"], tau)
            pose.set("Scapula_" + s, turn("x", leg["blade"](tau) * DEG), np.einsum("nji,nj->ni", d["Chest"], slide))
            trunk, names = d["Chest"], FRONT
        else:
            up = trunk = d["Pelvis"]
            names = REAR
        total = np.arctan2(trunk[:, 2, 1], trunk[:, 1, 1])
        for bone, step in zip(names, ("a", "fold", "ankle", "sole")):
            total = total + val[step]
            world = turn("x", total) if step == "sole" else turn("y", val["lean"]) @ turn("x", total)
            pose.set(bone + s, np.swapaxes(up, 1, 2) @ world)
            up = world


# --------------------------------------------------------------------------------------------------
# Numbers
# --------------------------------------------------------------------------------------------------


def gallop():
    """Rotary gallop: both hind paws, a stretched flight, both fore paws, a longer flight with a round back."""
    n = 24
    f = 1.0 / n
    return dict(
        frames=n,
        steps={("Rear", "L"): (0, 3.5 * f), ("Rear", "R"): (2 * f, 3.5 * f), ("Front", "R"): (9 * f, 3.35 * f), ("Front", "L"): (12 * f, 3.35 * f)},
        croup=lambda ph: wave(ph, 0.085, 0.62) - 0.060,
        withers=Curve([(0.04, -0.010), (0.16, 0.0), (0.27, -0.030), (0.35, -0.072), (0.42, -0.080), (0.50, -0.052), (0.60, -0.042), (0.75, -0.022), (0.88, -0.014)]),
        bend=lambda ph: wave(ph, 31.0, 0.845, 7.0, 0.845) + 7.0,
        sway=lambda ph: wave(ph, 0.006, 0.10), roll=lambda ph: wave(ph, 1.2, 0.60), yaw=lambda ph: wave(ph, 1.4, 0.85),
        neck=lambda ph: wave(ph, 4.0, 0.02) - 38.0, head=lambda ph: wave(ph, 1.5, 0.10) - 4.0,
        front=dict(
            reach=0.44, length=0.94, track=0.115, toe=0.060, off=0.72, roll=46.0, heel=Curve([(0, 16), (0.40, 12), (0.75, -18), (1, -58)], (0, -200)),
            blade=Curve([(0.0, 13), (0.15, 0), (0.36, -5), (0.62, 4), (0.86, 15)]), rise=Curve([(0.0, 0.0), (0.09, 0.030), (0.25, 0.0), (0.6, -0.010)]),
            air=dict(a=((0.16, -18), (0.40, -2), (0.66, 33), (0.84, 46), (0.93, 46)), fold=((0.14, 38), (0.38, 68), (0.64, 50), (0.84, 8), (0.93, -10)),
                     ankle=((0.08, -64), (0.20, -72), (0.42, -83), (0.66, -70), (0.84, -50), (0.93, -28)), sole=((0.08, 4), (0.2, -8), (0.5, -36), (0.78, -34), (0.92, -20)), lean=((0.14, 5), (0.36, 9), (0.72, 4)))),
        rear=dict(
            reach=0.53, length=0.98, track=0.155, toe=0.060, off=0.72, roll=46.0, heel=Curve([(0, 24), (0.40, 20), (0.75, -6), (1, -34)], (0, -150)),
            air=dict(a=((0.12, -42), (0.28, -17), (0.46, 20), (0.66, 38), (0.84, 38)), fold=((0.11, 10), (0.27, -44), (0.44, -60), (0.62, -48), (0.82, -18)),
                     ankle=((0.11, -28), (0.28, 34), (0.44, 42), (0.62, 24), (0.82, 0)), sole=((0.18, -30), (0.44, -36), (0.66, -34), (0.85, -12)), lean=((0.30, -4), (0.50, -14), (0.70, -18), (0.88, -13)))),  # the hind paws pass outside the forelegs
        extra={"Tail_01": [("x", lambda ph: wave(ph, 8.0, 0.70) - 46.0)], "Tail_02": [("x", lambda ph: wave(ph, 9.0, 0.82) - 14.0)], "Tail_03": [("x", lambda ph: wave(ph, 9.0, 0.94) + 4.0)],
               "Tail_04": [("x", lambda ph: wave(ph, 9.0, 0.06) + 10.0)], "Tail_05": [("x", lambda ph: wave(ph, 8.0, 0.18) + 8.0)], "Tail_06": [("x", lambda ph: wave(ph, 7.0, 0.30))],
               "Ear": [("x", lambda ph: wave(ph, 2.0, 0.2) + 12.0)], "Jaw": [("x", lambda ph: wave(ph, 1.5, 0.3) - 5.0)]},
    )


def trot():
    """Prowling trot on two diagonal legs. The shoulder blades rise in turn, the head stays level."""
    n = 40
    f, half = 1.0 / n, 20
    down = 12.5
    two = lambda ph, amount, peak: amount * np.cos(4 * np.pi * (ph - peak))
    return dict(
        frames=n,
        steps={("Front", "L"): (0, down * f), ("Rear", "R"): (1 * f, down * f), ("Front", "R"): (half * f, down * f), ("Rear", "L"): ((half + 1) * f, down * f)},
        croup=lambda ph: two(ph, 0.020, 0.43) - 0.035, withers=lambda ph: two(ph, 0.028, 0.35) - 0.020,
        bend=lambda ph: two(ph, 1.6, 0.40) + 1.0,
        sway=lambda ph: wave(ph, 0.012, 0.22), roll=lambda ph: wave(ph, 2.0, 0.72), yaw=lambda ph: wave(ph, 3.0, 0.95),
        neck=lambda ph: two(ph, 2.6, 0.03) - 45.0, head=lambda ph: two(ph, 1.0, 0.08) - 5.0,
        front=dict(
            reach=0.36, length=0.72, track=0.120, toe=0.060, off=0.70, roll=30.0, heel=Curve([(0, 10), (0.40, 8), (0.75, -10), (1, -34)], (0, -100)),
            blade=Curve([(0.0, 12), (0.16, 1), (0.34, -1), (0.45, -2), (0.70, 2), (0.90, 12)]), rise=Curve([(0.0, 0.004), (0.22, 0.040), (0.50, 0.006), (0.75, -0.012)]),
            air=dict(a=((0.18, -11), (0.45, 11), (0.74, 30), (0.90, 39)), fold=((0.18, 26), (0.45, 54), (0.74, 34), (0.90, -4)),
                     ankle=((0.18, -50), (0.42, -76), (0.72, -62), (0.90, -32)), sole=((0.25, -10), (0.5, -32), (0.78, -32), (0.92, -18)), lean=((0.3, 6), (0.7, 5)))),
        rear=dict(
            reach=0.40, length=0.72, track=0.140, toe=0.060, off=0.70, roll=40.0, heel=Curve([(0, 14), (0.40, 12), (0.75, -4), (1, -28)], (0, -110)),
            air=dict(a=((0.18, -18), (0.48, 14), (0.78, 28)), fold=((0.18, -20), (0.46, -40), (0.76, -18)),
                     ankle=((0.18, 0), (0.44, 34), (0.76, 14)), sole=((0.25, -14), (0.5, -20), (0.8, 2)), lean=((0.35, 0), (0.7, -3)))),
        extra={"Tail_01": [("x", lambda ph: two(ph, 1.5, 0.45) - 30.0), ("z", lambda ph: wave(ph, 5.0, 0.2))], "Tail_02": [("x", lambda ph: 0 * ph - 12.0), ("z", lambda ph: wave(ph, 6.0, 0.3))],
               "Tail_03": [("y", lambda ph: wave(ph, 7.0, 0.4))], "Tail_04": [("y", lambda ph: wave(ph, 7.0, 0.5))], "Tail_05": [("x", lambda ph: 0 * ph + 18.0), ("y", lambda ph: wave(ph, 6.0, 0.6)), ("z", lambda ph: wave(ph, 10.0, 0.58))],
               "Tail_06": [("z", lambda ph: wave(ph, 13.0, 0.66))], "Tail_07": [("z", lambda ph: wave(ph, 13.0, 0.74))],
               "Ear": [("x", lambda ph: two(ph, 1.5, 0.5))]},
    )


def stand():
    """Two seconds of rest: one deep breath, a look around, a flick of each ear, and the end of the tail swings from side to side as a cat's does."""
    still = lambda t: 0.0 * t
    flick = lambda at, back: lambda ph: back * pulse(ph, at, 0.035, 0.02, 0.085)
    swish = Curve([(0, 0), (0.12, 4), (0.30, -4), (0.46, -16), (0.60, 17), (0.78, -6)])
    late = lambda share, lag: lambda ph: share * (swish(ph - lag) - swish(-lag))  # the tail hangs as drawn at the start
    swing = Curve([(0, 0), (0.12, 0.72), (0.24, 1.0), (0.36, 0.72), (0.52, -0.35), (0.66, -1.0), (0.80, -0.95), (0.92, -0.42)])
    side = lambda much, lag: lambda ph: much * (swing(ph - lag) - swing(-lag) * np.cos(np.pi * ph) ** 6)  # its tuft comes into view from behind
    return dict(
        frames=120,
        steps={(side, s): (0.0, 1.0) for side in ("Front", "Rear") for s in "RL"},
        croup=lambda ph: wave(ph, 0.0035, 0.55) - 0.0045, withers=lambda ph: wave(ph, 0.0060, 0.50) - 0.0070,
        bend=lambda ph: wave(ph, 0.8, 0.05), sway=lambda ph: wave(ph, 0.009, 0.25), roll=lambda ph: wave(ph, 0.8, 0.25),
        neck=Curve([(0, 0), (0.16, -1.2), (0.36, -2.6), (0.54, 1.4), (0.74, 0.8)]), head=Curve([(0, 0), (0.14, -1.0), (0.34, -2.8), (0.50, 3.0), (0.62, -1.0), (0.80, 0.8)]),
        look=lambda ph: 6.0 * np.sin(2 * np.pi * ph) + 1.2 * np.sin(4 * np.pi * ph),
        front=dict(reach=0.0, length=0.0, track=None, toe=0.060, off=0.9, roll=0.0, heel=still, blade=still, rise=lambda t: wave(t, 0.0015, 0.5) - 0.0015),
        rear=dict(reach=0.0, length=0.0, track=None, toe=0.060, off=0.9, roll=0.0, heel=still),
        extra={"Tail_01": [("x", lambda ph: wave(ph, 1.2, 0.3) - 1.2)], "Tail_02": [("z", late(0.25, 0.0))], "Tail_03": [("y", late(0.5, 0.0))], "Tail_04": [("y", late(0.5, 0.02)), ("z", side(8.0, 0.02))],
               "Tail_05": [("y", late(0.5, 0.045)), ("z", side(18.0, 0.045))], "Tail_06": [("y", late(0.5, 0.07)), ("z", side(21.0, 0.07))], "Tail_07": [("y", late(0.5, 0.10)), ("z", side(21.0, 0.10))],
               "Ear_R": [("x", flick(0.28, 16.0)), ("z", flick(0.28, -14.0))], "Ear_L": [("x", flick(0.66, 16.0)), ("z", flick(0.66, 14.0))]},
    )


def pounce():
    """Crouch, a wiggle of the rump, a leap with both forelegs stretched out under a roar, landing on the forepaws, and a shake of the head.

    The leap stays in place: all four paws land where they left. The neck stays low enough to keep the mane clear of the saddle."""
    path = lambda *points: Curve(points, (0.0, 0.0))
    pitch = path((0, 0), (0.06, -1.0), (0.12, -3.5), (0.17, -4.5), (0.27, -4.5), (0.32, -1.0), (0.36, 9.0), (0.40, 17.5), (0.455, 21.5), (0.51, 20.0), (0.56, 12.5), (0.60, 4.0), (0.63, -1.5), (0.67, -5.5), (0.72, -4.5), (0.78, -1.8), (0.86, -0.3), (1, 0))
    height = path((0, 0), (0.06, -0.015), (0.12, -0.085), (0.17, -0.120), (0.27, -0.125), (0.32, -0.108), (0.36, -0.020), (0.40, 0.125), (0.455, 0.275), (0.51, 0.325), (0.56, 0.275), (0.60, 0.155), (0.63, 0.045), (0.67, -0.062), (0.71, -0.122), (0.75, -0.142), (0.80, -0.122), (0.87, -0.050), (0.93, -0.008), (1, 0))
    jaw = path((0, 0), (0.20, 0), (0.33, -4), (0.39, -26), (0.45, -56), (0.52, -65), (0.59, -62), (0.66, -44), (0.73, -14), (0.80, -2), (0.90, 0), (1, 0))
    wiggle = lambda ph: np.sin(4 * np.pi * (ph - 0.145) / 0.17) * pulse(ph, 0.145, 0.04, 0.09, 0.05)
    flying = lambda ph: pulse(ph, 0.33, 0.11, 0.12, 0.16)
    swish = Curve([(0, 0), (0.14, 6), (0.30, -14), (0.46, 16), (0.62, -14), (0.78, 9), (0.90, -3)])
    return dict(
        frames=120,
        steps={("Rear", "R"): (0.690, 0.734), ("Rear", "L"): (0.702, 0.734), ("Front", "R"): (0.648, 0.700), ("Front", "L"): (0.639, 0.697)},
        pitch=pitch,
        croup=lambda ph: height(ph) - 0.53 * np.sin(pitch(ph) * DEG),  # `height` is that of the middle of the trunk
        surge=path((0, 0), (0.06, -0.006), (0.12, -0.050), (0.17, -0.070), (0.27, -0.078), (0.32, -0.060), (0.36, -0.010), (0.40, 0.055), (0.455, 0.100), (0.51, 0.105), (0.57, 0.080), (0.63, 0.035), (0.69, 0.006), (0.76, 0.0), (0.88, 0.0), (1, 0)),
        sway=lambda ph: 0.024 * wiggle(ph), yaw=lambda ph: 1.5 * wiggle(ph),
        bend=path((0, 0), (0.07, 4), (0.14, 10), (0.27, 12), (0.34, 5), (0.40, -4), (0.47, -7), (0.54, -4), (0.60, 2), (0.67, 9), (0.74, 8), (0.84, 2), (1, 0)),
        neck=path((0, 0), (0.05, -6), (0.11, -20), (0.17, -27), (0.28, -30), (0.36, -30), (0.44, -33), (0.52, -35), (0.60, -35), (0.67, -33), (0.75, -28), (0.83, -16), (0.91, -4), (1, 0)),
        head=path((0, 0), (0.05, -3), (0.11, -9), (0.17, -10), (0.28, -8), (0.36, 0), (0.44, 9), (0.52, 11), (0.60, 7), (0.67, -4), (0.75, -11), (0.83, -9), (0.91, -2), (1, 0)),
        roll=lambda ph: -3.0 * wiggle(ph) + path((0, 0), (0.34, 0), (0.44, 1.5), (0.54, -1.5), (0.66, 0.6), (0.80, 0), (1, 0))(ph),
        look=path((0, 0), (0.12, -1), (0.30, 0), (0.44, 3), (0.56, -3), (0.70, 0), (0.79, 9), (0.85, -8), (0.91, 4), (1, 0)),
        front=dict(
            reach=0.0, length=0.0, track=None, toe=0.060, off=0.86, roll=34.0, heel=Curve([(0, 14), (0.08, 12), (0.24, 3), (0.50, 0), (0.78, 5), (0.93, -10), (1, -30)], (0, -300)),
            blade=Curve([(0.0, 8), (0.12, -3), (0.30, 0), (0.52, 2), (0.70, -6), (0.86, 12)]), rise=Curve([(0.0, 0.0), (0.06, 0.030), (0.18, 0.0), (0.52, 0.030), (0.70, 0.0), (0.86, -0.010)]),
            air=dict(R=dict(a=((0.16, 12), (0.34, 24), (0.54, 42), (0.73, 41), (0.88, 27)), fold=((0.16, 40), (0.34, 48), (0.54, 9), (0.73, 2), (0.88, 4)),
                            ankle=((0.16, -50), (0.36, -66), (0.58, -48), (0.78, -36), (0.92, -12)), sole=((0.18, -14), (0.40, -34), (0.60, -36), (0.80, -28), (0.93, -12)), lean=((0.40, -2), (0.60, -5), (0.80, -3))),
                     L=dict(a=((0.16, 14), (0.34, 28), (0.56, 47), (0.75, 42), (0.89, 27)), fold=((0.16, 44), (0.34, 56), (0.56, 16), (0.75, 4), (0.89, 4)),
                            ankle=((0.16, -50), (0.36, -74), (0.60, -64), (0.80, -42), (0.93, -14)), sole=((0.18, -14), (0.40, -36), (0.62, -40), (0.82, -30), (0.94, -12)), lean=((0.40, -2), (0.60, -5), (0.80, -3))))),
        rear=dict(
            reach=0.0, length=0.0, track=None, toe=0.060, off=0.90, roll=42.0, heel=Curve([(0, 16), (0.08, 12), (0.30, 2), (0.62, 6), (0.84, 7), (0.93, -12), (1, -34)], (0, -300)),
            air=dict(R=dict(a=((0.16, -44), (0.36, -46), (0.60, -20), (0.82, 6)), fold=((0.16, 10), (0.36, 2), (0.60, -30), (0.82, -26)),
                            ankle=((0.16, -26), (0.36, -18), (0.60, 20), (0.82, 20)), sole=((0.2, -34), (0.45, -34), (0.72, -24), (0.90, -12)), lean=((0.40, 0), (0.70, -4))),
                     L=dict(a=((0.16, -46), (0.36, -52), (0.60, -24), (0.82, 5)), fold=((0.16, 12), (0.36, 8), (0.60, -28), (0.82, -26)),
                            ankle=((0.16, -28), (0.36, -24), (0.60, 16), (0.82, 20)), sole=((0.2, -34), (0.45, -36), (0.72, -24), (0.90, -12)), lean=((0.40, 0), (0.70, -4))))),
        extra={"Tail_01": [("x", lambda ph: -0.75 * pitch(ph) - 36.0 * flying(ph) + 110.0 * np.minimum(height(ph), 0.0))], "Tail_02": [("x", lambda ph: -0.45 * pitch(np.mod(ph - 0.025, 1.0)) - 14.0 * flying(ph - 0.02))], "Tail_03": [("y", swish)],
               "Tail_04": [("x", lambda ph: 9.0 * flying(ph - 0.04)), ("y", lambda ph: 0.8 * swish(ph - 0.03))], "Tail_05": [("x", lambda ph: 9.0 * flying(ph - 0.06)), ("y", lambda ph: 0.7 * swish(ph - 0.06))], "Jaw": [("x", jaw)],
               "Ear": [("x", path((0, 0), (0.08, 4), (0.24, 0), (0.36, 20), (0.46, 30), (0.60, 30), (0.70, 18), (0.82, 8), (0.92, -2), (1, 0)))]},
    )


GAITS = {"anim_move_fast": gallop, "anim_move_slow": trot, "anim_idle": stand, "anim_signature": pounce}


def bake(arm, mount_id):
    gg.bake(arm, mount_id, {name: lambda _, make=make: make() for name, make in GAITS.items()}, Gait)


def sample(sk, clip, share):
    """World turns and joint places of one frame, for the quick pictures."""
    g = GAITS[clip]()
    n = g["frames"]
    gait = Gait(Skeleton(sk.head, sk.parent), g)
    pose, legs = gait.frames(n)
    d, p = pose.solve()
    i = int(round(share * n)) % n
    sample.short = gait.short
    return {b: x[i] for b, x in d.items()}, {b: x[i] for b, x in p.items()}
