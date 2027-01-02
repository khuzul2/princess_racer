"""Builds one flying mount from its species module: model, textures and animation."""
import copy
import hashlib
import os
import pickle
import numpy as np
from . import surface, skin, glb, paint, tack, shoulder, parts as pt


def cached(folder, key, make):
    if folder is None:
        return make()
    f = os.path.join(folder, key + '.pkl')
    if os.path.exists(f):
        with open(f, 'rb') as h:
            return pickle.load(h)
    r = make()
    os.makedirs(folder, exist_ok=True)
    with open(f, 'wb') as h:
        pickle.dump(r, h)
    return r


def body_mesh(sp, cache=None, log=None):
    s = sp.body()
    m = sp.MESH
    h = hashlib.md5()
    for op, p, k in s.parts:
        h.update(repr((op, k)).encode())
        for v in sorted(p.__dict__):
            h.update(np.asarray(p.__dict__[v], dtype=object if p.__dict__[v] is None else float).tobytes() if p.__dict__[v] is not None else b'-')
    g = np.random.default_rng(1).random((500, 3)) * [.4, 3, 1.8] - [0, 1.2, 0]
    h.update(np.round(sp.detail(g), 6).tobytes() + repr(sorted(m.items())).encode())
    with open(surface.__file__, 'rb') as f:
        h.update(f.read())

    def make():
        half = surface.remesh(s, m['h0'], m['chord'], m['lo'], m['hi'], sp.detail, m.get('iters', 8), log=log, pins=m.get('pins', ()), lines=m.get('lines', ()), held=m.get('held', ()))
        return surface.retubed(half, s, sp.TAIL, *m['tail']) if 'tail' in m else half
    return s, cached(cache, sp.ID + '_' + h.hexdigest()[:12], make)


def rigid(rig, p, bone):
    p.W = rig.one(bone, len(p.V))
    return p


def by_material(ps):
    """One surface per material, in a fixed order."""
    order = ['body', 'wings', 'accents', 'oral', 'teeth', 'eye_sclera', 'eye_iris', 'eyelash', 'mane', 'tack']
    out = []
    for m in order:
        q = [p for p in ps if p.mat == m]
        if q:
            j = pt.join(q)
            j.mat = m
            out.append(j)
    return out


def tidy(p):
    """Weights per vertex: at most four, summing up to one."""
    from .rig import limit
    assert len(p.W) == len(p.V), p.mat
    p.W = limit(p.W)
    return p


def ear_patch(sp, box, body_mask, ilm, tone, res):
    """The painting of the ears in their own patch of the body's texture, mirrored for the other one."""
    for I, A, r in zip((body_mask, ilm, tone), sp.paint_ear(), (res // 2, res // 2, res)):
        (px, py), (w, h) = box
        x0, x1, y0, y1 = int(px * r) - 2, int((px + w) * r) + 3, int(py * r) - 2, int((py + h) * r) + 3
        v, u = [np.clip(((np.arange(a, b) + .5) / r - o) / l, 0, 1) for a, b, o, l in ((y0, y1, py, h), (x0, x1, px, w))]
        A = A[np.round(v * (len(A) - 1)).astype(int)][:, np.round(u * (A.shape[1] - 1)).astype(int)]
        I[y0:y1, x0:x1] = A[..., :I.shape[2]]
        I[y0:y1, r - x1:r - x0] = A[:, ::-1, :I.shape[2]]


def lid_patches(sp, ex, body_mask, ilm, tone, res):
    """The lids have patches of their own in the body's texture: drawn by the species (lid_look), or in one colour with a dark rim."""
    for k, (pos, size) in enumerate(ex[:2]):
        for I, r in ((body_mask, res // 2), (ilm, res // 2), (tone, res)):
            x0, x1, y0, y1 = int(pos[0] * r) - 2, int((pos[0] + size[0]) * r) + 3, int(pos[1] * r) - 2, int((pos[1] + size[1]) * r) + 3
            if hasattr(sp, 'lid_look') and I is not ilm:
                v, u = [np.clip((np.arange(a, b) + .5 - o * r) / (l * r), 0, 1) for a, b, o, l in ((y0, y1, pos[1], size[1]), (x0, x1, pos[0], size[0]))]
                m, t = sp.lid_look(k, v, u)
                A = np.round(np.clip(m if I is body_mask else np.dstack([t, np.ones(t.shape[:2])]), 0, 1) * 255).astype(np.uint8)
                I[y0:y1, x0:x1], I[y0:y1, r - x1:r - x0] = A, A[:, ::-1]
                continue
            for xs in (slice(r - x1, r - x0), slice(x0, x1)):
                rim = slice(y0, y0 + int(round((y1 - y0) * getattr(sp, 'LID_RIM', (.38, .38))[k])))
                if I is body_mask:
                    I[y0:y1, xs] = getattr(sp, 'LIDS', ((0, 0, 0, 0), (0, 0, 0, 0)))[k]
                elif I is ilm:
                    I[y0:y1, xs] = (232, 128, 56, 0)
                else:
                    I[y0:y1, xs] = (*getattr(sp, 'LID_TONE', ((225, 220, 215),) * 2)[k], 255)
                    I[rim, xs] = (100, 74, 66, 255)


def assemble(sp, mesh, shape, rig, res=2048, maps=True):
    """All parts with weights and texture coordinates, and the painted maps (unless maps is False)."""
    Z = sp.zones()
    boxes = getattr(sp, 'LID_BOXES', [(.055, .022), (.055, .018)])
    half, left, ex, s = skin.build(shape, Z, rig, mesh, boxes, lambda V, W, g: sp.special(V, W, g, rig))
    drawn = half.V.copy(), half.N.copy()                 # the paint sees the body as it was shaped
    if hasattr(sp, 'close'):                             # a mouth that was shaped open gets closed
        half.V, half.N = sp.close(half.V, half.N, half.W, rig, half.F)
        left = half.mirrored(rig.twin)
    if hasattr(sp, 'outline'):                           # width of the ink line around the body as it was shaped, 0 where it would run across the face
        half.ol = sp.outline(drawn[0])
        left = half.mirrored(rig.twin)
    ps = [half, left]
    for p in sp.solids():
        b = sp.bone_of(p)
        if isinstance(b, tuple):
            p.W = sum(rig.one(k, len(p.V)) for k in b) / len(b)
        else:
            rigid(rig, p, b)
        if p.tag in ('lid_up', 'lid_low', 'ear'):            # skin with a patch of its own in the texture of the body
            pos, size = ex[('lid_up', 'lid_low', 'ear').index(p.tag)]
            p.uv = pos + np.clip(p.uv, .03, .97) * size
        middle = np.abs(p.V[:, 0].min() + p.V[:, 0].max()) < 1e-4
        ps += [p] if middle else [p, p.mirrored(rig.twin)]
    fit = tack.Fitter(shape, rig, [half, left], sp.ANCHOR)
    if sp.WING.cuff:                                     # the wing grows out of the skin of the shoulder
        sp.WING.coat = shoulder.Coat(half.V, half.F, half.W)
    for p in sp.WING.build(rig):
        q = p.mirrored(rig.twin)
        q.uv = p.uv.copy()                   # both wings share one painting
        ps += [p, q]
    tk = sp.tack(fit)
    B = [p for p in ps if p.mat == 'body']
    lo, hi = np.min([p.V.min(0) for p in B], 0), np.max([p.V.max(0) for p in B], 0)
    mn = sp.mane(fit, rig)
    for p in ps + tk + mn:
        p.uv2 = skin.body_uv2(p.V, lo, hi)
    groups = {'Mount_Body': ps, 'Mount_Mane': mn, 'Mount_Tack': tk}
    if not maps:
        return groups, {}
    c = paint.Canvas(half.uv, half.F, *drawn, res, worn=(half.V, half.N), jaw=half.W[:, rig.jidx['Jaw']] if 'Jaw' in rig.jidx else None)
    skin_ = copy.copy(half)
    skin_.V, skin_.N, skin_.worn = *drawn, half.V
    sp.paint_body(c, shape, skin_)
    sp.WING.skin = c.P1, c.tone                              # the arm of the wing carries the painting of the shoulder on
    body_mask, ilm, tone = c.images(getattr(sp, 'EMPTY', (0, 0, 0, 0)))
    lid_patches(sp, ex, body_mask, ilm, tone, res)
    if len(ex) > 2:
        ear_patch(sp, ex[2], body_mask, ilm, tone, res)
    maps = {'body_mask': body_mask, 'ilm_rgba': ilm, 'body_detail': tone, 'mane_detail': sp.paint_mane()}
    maps['accent_mask'], maps['accent_detail'] = sp.paint_accents()
    maps['wing_mask'], maps['wing_detail'] = sp.paint_wings()
    if hasattr(sp, 'paint_oral'):
        maps['oral_detail'] = sp.paint_oral()
    if fit.saddler:
        maps['tack_detail'], maps['tack_mask'] = fit.saddler.paint()
    return groups, maps


def finished(sp, cache=None, res=2048, maps=True, frames=24, log=None, run=map):
    """The whole mount: rig, groups of parts, painted maps and movements, with the tack clear of the moving skin."""
    from .fit import settle
    if hasattr(sp, 'make'):                              # the winged horses bring their body along
        rig, groups, maps = sp.make(res, maps)
    else:
        shape, mesh = body_mesh(sp, cache)
        rig = sp.skeleton()
        groups, maps = assemble(sp, mesh, shape, rig, res, maps)
    moves = sp.motions(rig)
    B = [p for p in groups['Mount_Body'] if p.mat == 'body']
    n = np.cumsum([0] + [len(p.V) for p in B])
    K = np.concatenate([m.skin(np.linspace(0, m.n - 1, frames + 1)[:-1].round().astype(int)) for m in moves.values()])
    up = settle(groups['Mount_Tack'], np.vstack([p.V for p in B]), np.vstack([p.F + o for p, o in zip(B, n)]), np.vstack([p.W for p in B]), K, run=run)
    if log:
        log('tack lifted (mm):', up)
    return rig, groups, maps, moves


def export(sp, out_dir, mask_dir, cache=None, res=2048, maps=True, log=print, run=map):
    rig, groups, maps, moves = finished(sp, cache, res, maps, log=log, run=run)
    objects = [(k, k, [tidy(p) for p in by_material(v)]) for k, v in groups.items()]
    glb.write(os.path.join(out_dir, sp.ID + '.glb'), rig, objects, {k: m.clip() for k, m in moves.items()})
    for k, A in maps.items():
        paint.write_png(os.path.join(mask_dir, '%s_%s.png' % (sp.ID, k)), A)
    n = {o[0]: sum(len(p.F) for p in o[2]) for o in objects}
    log(sp.ID, n, 'total', sum(n.values()))
    return rig, objects, maps
