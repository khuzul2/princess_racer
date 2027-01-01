"""
body_shapes.py: the princess in the shapes and poses the game gives her, for tailoring.py.

The body morphs are only a part of a shape: princess_appearance.gd (apply_body_proportions) also moves the
bones, and princess_character.gd (_apply_pose_and_idle) lowers the arms. Cloth that fits the morphed body in
the rest pose can still sink into it after that. A Shape carries points through the same steps.
"""

import json
import math
import os
import struct

import numpy as np

CANONICAL_HEIGHT = 1.63
SPINE = ("Spine", "Chest", "UpperChest", "Neck", "Head")
LEGS = ("LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot")
ARMS = ("LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand")
TO_BLENDER = np.array([[1.0, 0.0, 0.0], [0.0, 0.0, -1.0], [0.0, 1.0, 0.0]])


def _turn(axis, angle):
    """Rotation about one of Godot's axes."""
    x, y, z = np.asarray(axis, dtype=float)
    c, s = math.cos(angle), math.sin(angle)
    k = np.array([[0.0, -z, y], [z, 0.0, -x], [-y, x, 0.0]])
    return np.eye(3) + s * k + (1.0 - c) * k @ k


def _from_quaternion(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


class Bones:
    """Rest pose of the skeleton in base_princess.glb, in the axes of the game: basis, origin, parent."""

    def __init__(self, path):
        with open(path, "rb") as f:
            data = f.read()
        nodes = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])["nodes"]
        up = {c: i for i, x in enumerate(nodes) for c in x.get("children", [])}
        self.basis, self.origin, self.parent, self.order = {}, {}, {}, []

        def place(i):
            name = nodes[i].get("name", str(i))
            if name in self.basis:
                return self.basis[name], self.origin[name]
            b, o = (np.eye(3), np.zeros(3)) if i not in up else place(up[i])
            r = _from_quaternion(nodes[i].get("rotation", (0.0, 0.0, 0.0, 1.0)))
            self.basis[name], self.origin[name] = b @ r, o + b @ np.array(nodes[i].get("translation", (0.0, 0.0, 0.0)), dtype=float)
            self.parent[name] = nodes[up[i]].get("name", str(up[i])) if i in up else None
            self.order.append(name)
            return self.basis[name], self.origin[name]
        for i in range(len(nodes)):
            place(i)


class Shape:
    """One look: height in metres, frame -1 slender .. 1 stocky, inseam -1 .. 1, more morphs, arms lowered or not."""

    def __init__(self, name, height=CANONICAL_HEIGHT, frame=0.0, inseam=0.0, morphs=None, idle=False):
        self.name, self.frame, self.inseam, self.idle = name, frame, inseam, idle
        self.mix = dict(morphs or {})
        for key, x in (("Body_Frame_Stocky", max(0.0, frame)), ("Body_Frame_Slender", max(0.0, -frame)),
                       ("Height_Short", min(1.0, max(0.0, (CANONICAL_HEIGHT - height) / 0.15))),
                       ("Height_Tall", min(1.0, max(0.0, (height - CANONICAL_HEIGHT) / 0.15)))):
            if x > 0.0:
                self.mix[key] = x

    def matrices(self, bones, names):
        """Rotation and shift of each named bone from its rest pose, in Blender's axes."""
        o, new = bones.origin, {}
        s, inseam = self.frame, self.inseam
        leg = min(1.16, max(0.84, 1.0 - 0.095 * s + 0.095 * inseam))
        arm = min(1.14, max(0.85, 1.0 - 0.090 * s + 0.040 * inseam))
        rise = (leg - 1.0) * max(0.1, o["Hips"][1] - o["LeftFoot"][1])
        trunk = 1.0 - rise / max(0.1, o["Head"][1] - o["Hips"][1])
        turn = {}
        for b in bones.order:
            parent = bones.parent[b]
            if parent is None:
                new[b], turn[b] = o[b].copy(), np.eye(3)
                continue
            d = o[b] - o[parent]
            side = 1.0 if o[b][0] >= 0.0 else -1.0
            if b == "Hips":
                d = d + np.array([0.0, rise, 0.0])
            elif b in SPINE:
                d = d * np.array([1.0, trunk, 1.0])
            elif b in ("LeftUpperLeg", "RightUpperLeg"):
                d = d * np.array([1.0, leg, 1.0]) + np.array([side * 0.007 * s, 0.0, 0.0])
            elif b in LEGS:
                d = d * leg
            elif b in ("LeftShoulder", "RightShoulder"):
                d = d + np.array([side * 0.010 * s, 0.0, 0.0])
            elif b in ("LeftUpperArm", "RightUpperArm"):
                d = d + np.array([side * 0.008 * s, 0.0, 0.0])
            elif b in ARMS:
                d = d * arm
            own = np.eye(3)
            if self.idle:
                front, up, m = np.array([0.0, 0.0, -1.0]), np.array([0.0, 1.0, 0.0]), -1.0 if b.startswith("Left") else 1.0
                if b.endswith("UpperArm"):
                    own = _turn(front, m * math.radians(26.0)) @ _turn(up, -m * math.radians(2.0))
                elif b.endswith("LowerArm"):
                    own = _turn(up, -m * math.radians(11.0))
                elif b in ("LeftHand", "RightHand"):
                    own = _turn(front, -m * math.radians(8.0))
            new[b] = new[parent] + turn[parent] @ d
            turn[b] = turn[parent] @ bones.basis[b] @ own @ bones.basis[b].T
        c = TO_BLENDER
        r = np.stack([c @ turn[b] @ c.T for b in names])
        t = np.stack([c @ (new[b] - turn[b] @ o[b]) for b in names])
        return r, t


def carry(points, weights, matrices):
    """Points (n, 3) with bone weights (n, bones) in a shape: positions and the local turn of each (n, 3, 3)."""
    r, t = matrices
    a = np.einsum("nb,bij->nij", weights, r)
    return np.einsum("nij,nj->ni", a, points) + weights @ t, a


def looks(extreme, athletic):
    """The shapes in which the wardrobe check of the game looks at the clothes, and the lowered arms."""
    full = {k: v for k, v in extreme.items() if k != "Body_Frame_Stocky"}
    fit = {k: v for k, v in athletic.items() if not k.startswith("Height") and k != "Body_Frame_Stocky"}
    fat = {"Body_Fat_Mass": 1.0, "Body_Bust_Size": 1.0}
    slim = {"Body_Bust_Size": -0.50, "Body_Waist_Taper": 1.0, "Body_Hip_Width": -0.40, "Body_Glute_Volume": -0.30,
            "Body_Thigh_Fullness": -0.35, "Body_Shoulder_Width": -0.40, "Body_Arm_Tone": -0.35}
    return [
        Shape("idle", 1.62, idle=True),
        Shape("stacked", 1.62, 1.0, morphs=full), Shape("stacked idle", 1.62, 1.0, morphs=full, idle=True),
        Shape("fat", 1.62, morphs=fat), Shape("fat idle", 1.62, morphs=fat, idle=True),
        Shape("tall", 1.78, -1.0), Shape("tall idle", 1.78, -1.0, idle=True),
        Shape("petite", 1.48, -0.8), Shape("athletic idle", 1.66, 0.35, morphs=fit, idle=True),
        Shape("slim", 1.63, 0.0, 0.65, morphs=slim),
    ]


def base_glb(ref_path):
    return os.path.join(os.path.dirname(ref_path), "base_princess.glb")
