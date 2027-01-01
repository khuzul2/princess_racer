"""What dragon and wyvern share: spikes and back plates, limbs with toes, the ridge of the back and the places on their hide."""
import numpy as np
from .shapes import Loft, rot, unit
from .parts import Part, claw

UP = np.array([0, 0, 1.0])
#           texture of the hard parts: columns for horns, plates and claws; along the piece from the root (top) to the tip (bottom)
HORN_BOX, PLATE_BOX, CLAW_BOX, BAND_BOX, SPIKE_BOX, TILE_BOX = (.52, .02, .74, .98), (.76, .02, .86, .48), (.88, .02, .98, .48), (.88, .52, .98, .98), (.02, .02, .22, .98), (.30, .02, .62, .50)
JAW_BOX = .76, .52, .86, .98                             # spikes that grow out of the pale jaw and have its colour at their root


def open_base(p, c):
    """Without the triangles of the hidden root."""
    k = (np.linalg.norm(p.V - np.asarray(c, float), axis=1) < 1e-6)
    f = ~k[p.F].any(1)
    use, inv = np.unique(p.F[f], return_inverse=True)
    return Part(p.mat, p.V[use], inv.reshape(-1, 3), uv=p.uv[use], crease=p.crease, tag=p.tag)


def spike(root, d, length, r, back=(0, 0, 1), curve=.25, flat=1.0, segs=4, rings=2, box=PLATE_BOX, mat='accents', tag='spike'):
    """A pointed cone, bent towards `back`, that starts inside the skin. On horn plates the texture goes by height: 1 on the side of `back`, 0 on the
    other one, so that both halves have shades of their own and meet in a ridge."""
    p = open_base(claw(mat, root, d, length, r, curve, back, segs, rings, box, flat, tag), root)
    if box in (PLATE_BOX, JAW_BOX):
        d = unit(d)
        n = unit(np.asarray(back, float) - (np.asarray(back, float) @ d) * d)
        q = p.V - np.asarray(root, float)
        t = np.clip(q @ d / length, 0, 1)
        h = (q @ n - curve * length * t ** 2) / np.maximum(r * (1 - t ** 1.6), 1e-4)
        p.uv = np.stack([.5 + .5 * np.clip(h, -1, 1), t], 1) * np.subtract(box[2:], box[:2]) + box[:2]
        p.ol = np.clip(t / .3, 0, 1)                      # the ink line begins above the skin, or it would lie around the root as a ring
    return p


def raised(V, N, F, q, above, clear=.0015, front=.42):
    """Moves the corners V of a plate along their ways N, except those of its first row, until it lies over the surface from the share `front` of its length on."""
    g = np.linspace(.04, .92, 7)
    B = np.array([(a, b, 1 - a - b) for a in g for b in g if a + b < .97])
    T, w = np.repeat(F, len(B), 0), np.tile(B, (len(F), 1))
    keep = (w * q[T]).sum(1) > front * q.max()
    T, w = T[keep], w[keep]
    m = w * (T >= 5)
    m /= (m * m).sum(1, keepdims=True) + 1e-9
    for _ in range(14):
        P, D = np.einsum('ij,ijk->ik', w, np.array(V)[T]), unit(np.einsum('ij,ijk->ik', w, np.array(N)[T]))
        lack = np.maximum(np.array([above(a, b) for a, b in zip(P, D)]) + clear, 0)
        if lack.max() < 5e-4:
            break
        up = np.zeros(len(N))
        np.maximum.at(up, T, .6 * lack[:, None] * m)
        for i in range(5, len(N)):
            V[i] = V[i] + N[i] * up[i]


def tile(at, h, ends=((-1, .72, -.02), (-.62, .80, .26), (0, 1.0, 1.0), (.62, .80, .26), (1, .72, -.02)), first=False, mat='mane', tag='crest', mid=None, above=None):
    """Broad plate over the back that lies over the next one like a tile: its front and its sides go into the skin, its rear edge is a wide point that stands off by h.
    at(x, q): place on the skin and the way out of it, x across from -1 to 1, q along the plate; ends: for every column its place across, where it ends and how far it is lifted there;
    first: no plate lies before it, so none shades its front edge; mid: share of the length at which another row of corners follows the skin, where it isn't even enough for a flat plate;
    above(p, n): how far the surface is above a place; the plate is raised until nothing of it lies below that, except its front."""
    V, uv, ways, N = [], [], [], []
    for x, q, k in ends:
        p, n = at(x, 0.0)
        V.append(p - n * (.004 if first else .004 if abs(x) == 1 else .010)); uv.append((.5 + .5 * x, .20 * first)); ways.append(n); N.append(n)          # deep enough to stay in the skin when the neck bends
    for x, q, k in ends if mid else ():
        p, n = at(x, q * mid)
        V.append(p + n * (h * k * mid ** 1.5 + (0 if abs(x) == 1 else .004))); uv.append((.5 + .5 * x, .20 * first + (1 - .20 * first) * mid)); N.append(n)
    for x, q, k in ends:
        p, n = at(x, q)
        V.append(p + n * (h * k + (0 if abs(x) == 1 else .003))); uv.append((.5 + .5 * x, 1)); N.append(n)
    o = len(V)
    p, n = at(0.0, .62)                                   # below the point, where the hollow side meets the skin
    V.append(p - n * .003); uv.append((.5, .30))
    F = []
    for i in range(0, o - 5, 5):
        for j in range(4):
            a, b, c, d = i + j, i + j + 1, i + j + 6, i + j + 5
            F += [[a, b, c], [a, c, d]] if j < 2 else [[a, b, d], [b, c, d]]
    if above:
        raised(V, N, np.array(F), np.array([q for _, q in uv[:o]]), above)
    V += V[o - 5:o]; uv += [(.5 + .5 * x, .02) for x, _, _ in ends]; uv[o] = (.5, .02)         # the hollow side is plain and dark
    V, F = np.array(V), np.array(F)
    if np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]).sum(0) @ np.sum(ways, 0) < 0:
        F = F[:, ::-1]
        under = [[o + 1 + j, o + 2 + j, o] for j in range(4)]
    else:
        under = [[o + 2 + j, o + 1 + j, o] for j in range(4)]
    F = np.vstack([F, under])
    uv = np.array(uv) * np.subtract(TILE_BOX[2:], TILE_BOX[:2]) + TILE_BOX[:2]
    return Part(mat, V, F, uv=uv, crease=38, tag=tag)


# ---------------------------------------------------------------- body
def toe_dir(a):
    return rot([0, 0, 1], -a) @ np.array([0, 1.0, 0])


def toe(root, a, l, k=1.0):
    """Toe that points to the angle a (inwards negative) and is l long from the middle of the foot: shape, its end and its direction. k: thickness."""
    d = toe_dir(a)
    side = np.cross(d, UP) * a / 40 * .036                                    # outer toes start further apart
    at = lambda q, z: root + side * (1 - .3 * q) + d * l * q + [0, 0, z * k - root[2]]
    return Loft([[*at(q, z), w * k, h * k] for q, z, w, h in ((.18, .054, .034, .036), (.42, .062, .035, .036), (.66, .049, .031, .031), (.92, .032, .0275, .0275))], cap=(.02, .022)), at(.92, .032), d


def limb(rows, bend, cap):
    """A leg in two pieces that meet at the row `bend`. Joined softly they give a round hollow where one piece alone is folded sharply."""
    return Loft(rows[:bend + 1], cap=(cap[0], .05)), Loft(rows[bend:], cap=(.05, cap[1]))


def arc_at(line, y):
    """Length along a line up to the place y (forward)."""
    return float(np.interp(y, line.C[:, 1], line.arc)) if line.C[-1, 1] > line.C[0, 1] else float(np.interp(-y, -line.C[:, 1], line.arc))


def ridge(line, arc):
    """The upper side of trunk or tail at a length of the line: middle, direction of the line, way out and distance to the skin."""
    i = np.interp(arc, line.arc, np.arange(len(line.arc)))
    at = lambda A: np.array([np.interp(i, np.arange(len(A)), A[:, k]) for k in range(A.shape[1])])
    u, r = unit(at(line.U)), at(line.rad)
    return at(line.C), unit(at(line.T)), *((u, r[1]) if u[2] > 0 or u[1] < -.5 else (-u, r[2]))


class Hide:
    """Finds the nearest place on the body and the way out of it."""
    def __init__(self, body):
        self.make, self.shape = body, None

    def __call__(self, p):
        self.shape = self.shape or self.make()
        p = self.shape.project(np.atleast_2d(p))
        return p[0], self.shape.normal(p)[0]

    def depth(self, P):
        """Distance to the skin, negative inside."""
        self.shape = self.shape or self.make()
        return self.shape(P)
