"""Feathers that lie on the skin itself, each with its own place, direction and size: the back of the griffin's head."""
import numpy as np
from .mantle import Mantle, Places, to_next
from .shapes import unit
from .surface import Nearest
from .uvpaint import smoothstep


class Plumage(Mantle):
    """on(P) = how far a place lies inside the plumage: -1 at its front rim, where the feathers come out of the smooth coat, 0 deep inside it, outside it below -1;
    way(P) = where the feathers point; size(k) = length and width of a feather (k: 0 at the rim, 1 deep inside)."""

    def __init__(self, P, N, on, way, size, look=None, seed=7):
        self.on, self.way, self.long = on, way, size
        self.base, self.tip, self.look, self.seed = (1, 0, 0), (0, 1, 0), dict(look or {}), seed
        rng = np.random.default_rng(seed)
        rho = on(P)
        i = rng.permutation(np.flatnonzero(rho > -1))[:14000]
        cell = np.median(Nearest(P[i]).query(P[i], 7)[0][:, -1]) ** 2 * np.pi / 6 if len(i) > 60 else 0
        self.bare = cell < 1e-9                                     # a part of the picture without these feathers
        if self.bare:
            return
        self.place(P[i], N[i], np.minimum(rho[i], -1e-3), np.full(len(i), cell), rng)

    def frame(self, P, N, rho):
        d = self.way(P)
        e = unit(d - (d * N).sum(1)[:, None] * N)
        l, w = self.long(np.clip(1 + rho, 0, 1))
        return e, np.cross(N, e), l, w

    def paint(self, c, colours, line=.0017, mask=None, keep=None):
        """Paints them on the canvas `c` of the body, both sides at once, so that none is halved at the middle line. colours: tones at their roots and at their points;
        mask: the colour of the coat that they have; keep(P): how much of their drawing stays where they are only hinted at."""
        if self.bare:
            return
        rho = self.on(c.P)
        i = np.flatnonzero(rho > -1.6)
        S = Places(np.ones((len(i), 3)))
        self.draw(S, c.P[i], c.N[i], [D[i] for D in to_next(*np.nonzero(c.has), c.P, c.res)], coat=(-3, -2), line=line)
        k = S.C[:, :2]
        on = np.clip(k.sum(1), 0, 1)[:, None]
        T = S.T if keep is None else S.T * (q := keep(c.P[i])[:, None]) + .95 * (1 - q)
        c.tone[i] = T * (k @ np.asarray(colours, float) + (1 - on) * c.tone[i])
        if mask is not None:
            c.mask[i] = c.mask[i] * (1 - on) + np.asarray(mask, float) * on
