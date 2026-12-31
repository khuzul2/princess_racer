"""Joints and skin weights for the pony. Its approved shape stays as it is. Used by `build_ground_mounts.py`.

The old joints lay up to 20 cm away from the drawn knees and hocks, and every bone pulled at the skin far around it.
Coordinates are Blender's: +Y forward, +Z up, right side +X.
"""
import bmesh
import bpy
import numpy as np
from mathutils import Vector

import ground_rig as gr

LINES = (  # across the body where Chest, Neck_01, Neck_02, Neck_03 and Head take over: top and bottom as (y, z)
    ((0.125, 0.905), (0.235, 0.520)), ((0.205, 0.955), (0.315, 0.640)), ((0.275, 0.995), (0.375, 0.745)),
    ((0.340, 1.035), (0.420, 0.800)), ((0.400, 1.078), (0.455, 0.815)),
)
HEAD = (0.470, 0.985)
SPINE = ((-0.404, 0.771), (-0.244, 0.785), (-0.084, 0.799), (0.075, 0.813))
LEGS = {  # x, then the joints from the top
    "front": (0.128, dict(knee=(0.100, 0.315), fetlock=(0.110, 0.122), hoof=(0.148, 0.0))),
    "rear": (0.134, dict(hock=(-0.658, 0.322), fetlock=(-0.695, 0.107), hoof=(-0.668, 0.0))),
}
EAR = ((0.082, 0.475, 1.062), (0.090, 0.562, 1.142))  # middle of the base and tip of the right ear
TURNED = (  # edges beside the right knee; turned the other way they form a row that can bend
    ((0.096, 0.110, 0.270), (0.093, 0.110, 0.359)), ((0.093, 0.110, 0.359), (0.095, 0.097, 0.292)), ((0.164, 0.096, 0.367), (0.157, 0.100, 0.252)),
    ((0.102, 0.081, 0.483), (0.099, 0.088, 0.307)), ((0.156, 0.086, 0.357), (0.149, 0.091, 0.226)),
)


class PonyRig(gr.Rig):
    """The rig of the shared body with the pony's numbers."""

    ELBOW = (0.46, -0.27, -0.10, 0.55)

    def __init__(self):
        a = lambda q: np.array(q, float)
        self.id, self.t, self.tail = "mount_pony", None, []
        self.spine = [a(q) for q in SPINE]
        self.spine_y = [q[0] for q in self.spine]
        self.lines = [(a(p), a(q)) for p, q in LINES]
        self.neck = [p + (q - p) * gr.NECK_DEPTH for p, q in self.lines[1:4]]
        self.chest = self.lines[0][0] + (self.lines[0][1] - self.lines[0][0]) * 0.36
        self.hip, self.stifle, self.shoulder, self.withers = a((-0.530, 0.745)), a((-0.478, 0.565)), a((0.190, 0.650)), a((0.100, 0.890))
        self.legs = {(side, sgn): {n: a((x * sgn, *q)) for n, q in joints.items()} for side, (x, joints) in LEGS.items() for sgn in (1, -1)}
        self.scale = self.legs["front", 1]["knee"][2] / 0.476
        self.belly = 0.478

    def body(self, co):
        """Weights of the skin, with the head rigid, the ears on their own bones and the feet in the hooves."""
        co = np.asarray(co, float)
        out = self.skin(co)
        base, tip = (np.array(q) for q in EAR)
        for i, q in enumerate(co):
            m = q * (np.sign(q[0]) or 1.0, 1, 1)
            t = (m - base) @ (tip - base) / float((tip - base) @ (tip - base))
            off = np.linalg.norm(m - base - (tip - base) * np.clip(t, 0, 1))
            ear = float(gr.smooth(0.0, 0.30, t) * (off < 0.034))
            if ear > 0:
                out[i] = {b: x * (1 - ear) for b, x in out[i].items() if x * (1 - ear) > 1e-3}
                out[i]["Ear_R" if q[0] > 0 else "Ear_L"] = ear
            elif q[2] < 0.032:
                out[i] = {("Front" if q[1] > -0.2 else "Rear") + "Foot_" + ("R" if q[0] > 0 else "L"): 1.0}
        return out


def turn_edges(mesh):
    """Turn the edges of TURNED on both sides. The shape at rest stays the same."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    for sgn in (1, -1):
        for a, b in TURNED:
            near = [{v for v in bm.verts if (v.co - Vector((q[0] * sgn, q[1], q[2]))).length < 0.0025} for q in (a, b)]
            edge = next(e for v in near[0] for e in v.link_edges if e.other_vert(v) in near[1] and len(e.link_faces) == 2)
            bmesh.utils.edge_rotate(edge, True)
    bm.to_mesh(mesh)
    bm.free()


def set_weights(obj, weights):
    """Replace all weights of a mesh by a list of dicts, at most four bones for every vertex."""
    obj.vertex_groups.clear()
    groups = {}
    for i, w in enumerate(weights):
        top = sorted(w.items(), key=lambda a: -a[1])[:4]
        total = sum(x for _, x in top)
        for name, x in top:
            if name not in groups:
                groups[name] = obj.vertex_groups.new(name=name)
            groups[name].add([i], x / total, "REPLACE")


def refit(arm, part):
    """New joints for the approved model, and weights that follow them for skin, tack and the roots of the hair.
    `part` finds a mesh by its name. A model that already has them stays as it is."""
    if np.allclose(arm.data.bones["Head"].head_local, (0.0, *HEAD), atol=1e-4):
        return None
    rig = PonyRig()
    sockets = {o: o.matrix_world.copy() for o in bpy.data.objects if o.type == "EMPTY"}
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, q in (("Head", (0.0, *HEAD)), ("Ear_R", EAR[0]), ("Ear_L", (-EAR[0][0], *EAR[0][1:]))):
        e = arm.data.edit_bones[name]
        for c in e.children:
            c.use_connect = False
        e.use_connect = False
        d = Vector(q) - e.head
        e.head, e.tail = e.head + d, e.tail + d
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.place_bones(arm)
    bpy.context.view_layer.update()
    for o, m in sockets.items():  # they stay where the tack is
        o.matrix_world = m

    def read(obj):
        names = {g.index: g.name for g in obj.vertex_groups}
        return np.array([v.co[:] for v in obj.data.vertices]), [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in obj.data.vertices]

    body = part("Mount_Body")
    turn_edges(body.data)
    co, old = read(body)
    skin = next(i for i, m in enumerate(body.data.materials) if m.name.startswith("mat_mount_body"))
    of_skin = {v for p in body.data.polygons if p.material_index == skin for v in p.vertices}
    new = rig.body(co)
    set_weights(body, [new[i] if i in of_skin else old[i] for i in range(len(co))])
    for name in ("Mount_Tack", "Mount_Mane", "Mount_FurCollar", "Mount_Fetlocks"):
        obj = part(name)
        co, old = read(obj)
        cover, out = rig.cover(co), []
        fore, hind = rig.along("front", co), rig.along("rear", co)
        for i, w in enumerate(old):
            free = {b: x for b, x in w.items() if "Dyn" in b or b.startswith("Tail_")}
            if name == "Mount_Fetlocks":
                leg, s = hind if co[i][1] < -0.2 else fore, "_R" if co[i][0] > 0 else "_L"
                base = {b + s: float(x[i]) for b, x in leg.items()}
            elif w.get("Head", 0.0) > 0.5 * (1.0 - sum(free.values())):
                base = {"Head": 1.0}
            else:
                base = cover[i]
            rest = max(0.0, 1.0 - sum(free.values()))
            out.append({**free, **{b: x * rest for b, x in base.items() if x * rest > 1e-3}})
        set_weights(obj, out)
    return rig
