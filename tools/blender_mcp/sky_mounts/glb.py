"""Writes the finished mount as a .glb with the same node names as before."""
import json
import struct
import numpy as np
from .shapes import unit

C = np.array([[1.0, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0], [0, 0, 0, 1]])  # Blender -> glTF axes

BASE = {  # colour, metallic, roughness: only seen before the game sets its own materials
    'body': ([.86, .72, .48, 1], 0, .55), 'wings': ([.89, .75, .50, 1], 0, .45), 'accents': ([.94, .72, .18, 1], .25, .35),
    'oral': ([.46, .11, .16, 1], 0, .35), 'teeth': ([.98, .95, .88, 1], 0, .4), 'eye_sclera': ([.98, .98, .99, 1], 0, .15),
    'eye_iris': ([.24, .52, .88, 1], 0, .1), 'eyelash': ([.09, .05, .07, 1], 0, .8), 'mane': ([.76, .48, .2, 1], 0, .6),
    'tack': ([.42, .2, .14, 1], 0, .5)}


def quat(R):
    """Unit quaternions x, y, z, w from rotation matrices (n, 3, 3)."""
    R = np.asarray(R, float).reshape(-1, 3, 3)
    m00, m11, m22 = R[:, 0, 0], R[:, 1, 1], R[:, 2, 2]
    q = np.empty((len(R), 4))
    c = np.stack([1 + m00 - m11 - m22, 1 - m00 + m11 - m22, 1 - m00 - m11 + m22, 1 + m00 + m11 + m22], 1)
    k = np.argmax(c, 1)
    for i in range(4):
        s = k == i
        if not s.any():
            continue
        A = R[s]
        r = np.sqrt(np.maximum(c[s, i], 1e-12))
        if i == 3:
            q[s] = np.stack([A[:, 2, 1] - A[:, 1, 2], A[:, 0, 2] - A[:, 2, 0], A[:, 1, 0] - A[:, 0, 1], r * r], 1) / (2 * r)[:, None]
        else:
            j, l = (i + 1) % 3, (i + 2) % 3
            o = np.empty((len(A), 4))
            o[:, i] = r * r
            o[:, j] = A[:, j, i] + A[:, i, j]
            o[:, l] = A[:, l, i] + A[:, i, l]
            o[:, 3] = A[:, l, j] - A[:, j, l]
            q[s] = o / (2 * r)[:, None]
    return q / np.linalg.norm(q, axis=1, keepdims=True)


def tangents(V, F, N, uv):
    e1, e2 = V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]
    d1, d2 = uv[F[:, 1]] - uv[F[:, 0]], uv[F[:, 2]] - uv[F[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    ok = np.abs(det) > 1e-12
    s = np.where(ok, np.sign(det), 1.0)
    T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * s[:, None]
    B = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * s[:, None]
    T, B = unit(T) * ok[:, None], unit(B) * ok[:, None]
    tt, bb = np.zeros_like(V), np.zeros_like(V)
    for k in range(3):
        np.add.at(tt, F[:, k], T)
        np.add.at(bb, F[:, k], B)
    tt = tt - (tt * N).sum(1, keepdims=True) * N
    bad = np.linalg.norm(tt, axis=1) < 1e-6
    if bad.any():
        a = np.where(np.abs(N[bad, :1]) < .8, [[1.0, 0, 0]], [[0, 0, 1.0]])
        tt[bad] = a - (a * N[bad]).sum(1, keepdims=True) * N[bad]
    tt = unit(tt)
    w = np.where((np.cross(N, tt) * bb).sum(1) < 0, -1.0, 1.0)
    return tt, w


def hull_normals(V, N, F):
    """One shared normal per place, so that the outline does not tear at seams and creases."""
    key = np.round(V * 20000).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.ravel()
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    S = np.zeros((inv.max() + 1, 3))
    np.add.at(S, inv, N)
    s = np.linalg.norm(S, axis=1)
    return np.where(s[inv][:, None] > 1e-6, S[inv] / np.maximum(s[inv][:, None], 1e-9), N)


class Writer:
    def __init__(self):
        self.b, self.views, self.acc = bytearray(), [], []

    def add(self, A, kind, target=None, norm=False, mm=False):
        A = np.ascontiguousarray(A)
        ct = {np.dtype(np.uint8): 5121, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125, np.dtype(np.float32): 5126}[A.dtype]
        while len(self.b) % 4:
            self.b.append(0)
        v = {'buffer': 0, 'byteOffset': len(self.b), 'byteLength': A.nbytes}
        if target:
            v['target'] = target
        self.b += A.tobytes()
        self.views.append(v)
        a = {'bufferView': len(self.views) - 1, 'componentType': ct, 'count': len(A), 'type': kind}
        if norm:
            a['normalized'] = True
        if mm:
            a['min'], a['max'] = np.atleast_1d(A.min(0)).astype(float).tolist(), np.atleast_1d(A.max(0)).astype(float).tolist()
        self.acc.append(a)
        return len(self.acc) - 1


def write(path, rig, objects, clips, fps=60):
    """objects: list of (node name, mesh name, [Part per material]); clips: {name: (local R (t, joint, 3, 3), local p (t, joint, 3), stretch along the bone (t, joint))}."""
    w = Writer()
    nodes = [{'name': 'MountSkeleton', 'children': []}]
    mats, meshes = [], []
    for node, mesh, parts in objects:
        prims = []
        for p in parts:
            nm = 'mat_mount_' + p.mat
            if nm not in [m['name'] for m in mats]:
                col, me, ro = BASE[p.mat]
                mats.append({'doubleSided': True, 'name': nm, 'pbrMetallicRoughness': {'baseColorFactor': col, 'metallicFactor': me, 'roughnessFactor': ro}})
            V, N = p.V @ C[:3, :3].T, unit(p.N @ C[:3, :3].T)
            T, s = tangents(V, p.F, N, p.uv)
            H = hull_normals(V, N, p.F)
            Bn = np.cross(N, T) * s[:, None]
            col = np.stack([(H * T).sum(1), (H * Bn).sum(1), (H * N).sum(1)], 1) * .5 + .5
            col = np.column_stack([col, p.ol])
            o = np.argsort(-p.W, 1, kind='stable')[:, :4]
            ww = np.take_along_axis(p.W, o, 1)
            ww = ww / ww.sum(1, keepdims=True)
            at = {'POSITION': w.add(V.astype(np.float32), 'VEC3', 34962, mm=True), 'NORMAL': w.add(N.astype(np.float32), 'VEC3', 34962),
                  'TANGENT': w.add(np.column_stack([T, s]).astype(np.float32), 'VEC4', 34962),
                  'COLOR_0': w.add(np.round(np.clip(col, 0, 1) * 65535).astype(np.uint16), 'VEC4', 34962, norm=True),
                  'TEXCOORD_0': w.add(p.uv.astype(np.float32), 'VEC2', 34962)}
            if p.uv2 is not None:
                at['TEXCOORD_1'] = w.add(p.uv2.astype(np.float32), 'VEC2', 34962)
            at['JOINTS_0'] = w.add(np.where(ww > 0, o, 0).astype(np.uint8), 'VEC4', 34962)
            at['WEIGHTS_0'] = w.add(ww.astype(np.float32), 'VEC4', 34962)
            it = np.uint16 if len(V) < 65535 else np.uint32
            prims.append({'attributes': at, 'indices': w.add(p.F.astype(it).ravel(), 'SCALAR', 34963), 'material': [m['name'] for m in mats].index(nm)})
        meshes.append({'name': mesh, 'primitives': prims})
        nodes.append({'name': node, 'mesh': len(meshes) - 1, 'skin': 0})
        nodes[0]['children'].append(len(nodes) - 1)
    first = len(nodes)
    G = np.array([C @ g for g in rig.G])
    local = np.array([G[i] if rig.par[i] < 0 else np.linalg.inv(G[rig.par[i]]) @ G[i] for i in range(len(G))])
    qr = quat(local[:, :3, :3])
    for i, n in enumerate(rig.names):
        d = {'name': n, 'rotation': qr[i].tolist(), 'translation': local[i, :3, 3].tolist()}
        k = [first + j for j, q in enumerate(rig.par) if q == i]
        if k:
            d['children'] = k
        nodes.append(d)
        if rig.par[i] < 0:
            nodes[0]['children'].append(first + i)
    ibm = np.linalg.inv(G[rig.joints]).transpose(0, 2, 1).astype(np.float32).reshape(-1, 16)
    skin = {'name': 'MountSkeleton', 'joints': [first + i for i in rig.joints], 'inverseBindMatrices': w.add(ibm, 'MAT4')}
    anims = []
    for name, (R, p, long) in clips.items():
        n = len(R)
        t = w.add((np.arange(n) / fps).astype(np.float32), 'SCALAR', mm=True)
        t2 = w.add(np.array([0, (n - 1) / fps], np.float32), 'SCALAR', mm=True)
        ch, sm = [], []
        for k, i in enumerate(rig.joints):
            Rk, pk = R[:, k], p[:, k]
            if rig.par[i] < 0:
                Rk, pk = C[:3, :3] @ Rk, pk @ C[:3, :3].T
            q = quat(Rk)
            for a in range(1, n):
                if q[a] @ q[a-1] < 0:
                    q[a] = -q[a]
            if q[0] @ qr[i] < 0:
                q = -q
            size = np.stack([np.ones(n), long[:, k], np.ones(n)], 1)
            for path_, A, ref in (('rotation', q, qr[i]), ('translation', pk, local[i, :3, 3]), ('scale', size, np.ones(3))):
                if np.abs(A - ref).max() < 1e-5:
                    continue
                still = np.abs(A - A[0]).max() < 1e-6
                A = (A[[0, -1]] if still else A).astype(np.float32)
                sm.append({'input': t2 if still else t, 'output': w.add(A, 'VEC4' if path_ == 'rotation' else 'VEC3'), 'interpolation': 'LINEAR'})
                ch.append({'sampler': len(sm) - 1, 'target': {'node': first + i, 'path': path_}})
        anims.append({'name': name, 'channels': ch, 'samplers': sm})
    j = {'asset': {'version': '2.0', 'generator': 'princess_racer sky_mounts'}, 'scene': 0, 'scenes': [{'name': 'Scene', 'nodes': [0]}], 'nodes': nodes,
         'materials': mats, 'meshes': meshes, 'skins': [skin], 'accessors': w.acc, 'bufferViews': w.views, 'buffers': [{'byteLength': len(w.b)}]}
    if anims:
        j['animations'] = anims
    js = json.dumps(j, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    while len(w.b) % 4:
        w.b.append(0)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(w.b)))
        f.write(struct.pack('<I4s', len(js), b'JSON') + js)
        f.write(struct.pack('<I4s', len(w.b), b'BIN\0') + bytes(w.b))
