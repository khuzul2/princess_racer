"""Feathers on the shoulder. They begin small on the skin around the root of a wing and run on over its sleeve to the rows of coverts. Each one has its
place in space, so that body and wing, which have pictures of their own, show the same feathers."""
import numpy as np
from .feathers import COAT, OVAL, Sheet
from .shapes import unit
from .surface import Nearest
from .uvpaint import hash01, smoothstep

WHITE, GROUND = (.98, .02, 0), (.62, .38, 0)
STYLE = dict(line=.0015, shaft=.10, splits=0, root_dark=.10, tone=.965, dark=.50, vary=.02, barbs=.010, rim=.05, blend=(.15, .80), warm=0.0)      # how they are drawn (feathers.Sheet.plume)


class Places(Sheet):
    """The same painting as on a sheet, for a list of places."""
    def __init__(self, tone, C=None):
        self.T = np.array(tone, np.float32)
        self.C = np.zeros((len(self.T), 4), np.float32) if C is None else np.array(C, np.float32)


def to_next(y, x, P, res):
    """The way in space from every texel to the one beside it and to the one below it; 0 where the patch ends."""
    G = np.full((res + 1, res + 1, 3), np.nan)
    G[y, x] = P
    out = []
    for dy, dx in ((0, 1), (1, 0)):
        D = np.zeros_like(P)
        for A in (P - G[y - dy, x - dx], G[y + dy, x + dx] - P):
            good = np.linalg.norm(A, axis=1) < .02                # false for a gap too
            D[good] = A[good]
        out.append(D)
    return out


class Mantle:
    def __init__(self, wing, P, N, skin=(.075, .15), arm=.15, size=(.150, .050), grow=(.46, .80, 1.0), rear=(.80, .55), out=(.25, .95), down=.28, base=GROUND, tip=WHITE,
                 look=None, seed=7):
        """wing: a feathered wing with a sleeve; P, N: places of the skin around its root and the way out of it. skin: how far the feathers reach over the
        skin, in front and above, behind and below; arm: how far they reach up the arm; size: length and width of the largest; grow: share of it at the
        rim on the skin, at the root and on the arm; rear: share in front and how much is added behind; out: how much they lean along the arm, behind and in front;
        down: how much they hang on the skin."""
        self.w, k = wing, wing.size
        self.skin, self.arm, self.size, self.grow, self.rear, self.out, self.down = np.multiply(skin, k), arm * k, np.multiply(size, k), grow, rear, out, down
        self.base, self.tip, self.look, self.seed = base, tip, dict(look or {}), seed
        R = wing.seam[0]
        self.rim = np.vstack([R + (np.roll(R, -1, 0) - R) * t for t in np.linspace(0, 1, 9)[:-1]])
        self.mid = R.mean(0)
        self.plane = np.array([wing.ey, np.cross(wing.ex, wing.ey)])                    # across the arm
        q = (self.rim - self.mid) @ self.plane.T
        a = np.arctan2(q[:, 1], q[:, 0])
        self.turn, self.far = a[a.argsort()], np.hypot(*q.T)[a.argsort()]
        g = (R - wing.o) @ wing.ey
        self.front, self.back = g.max(), g.min()
        rng = np.random.default_rng(seed)
        # places that stand for the surface: texels of the skin, points on the sleeve
        V, M, S, A = self.sleeve(rng)
        i = np.flatnonzero(np.linalg.norm(P - wing.o, axis=1) < .5 * k)
        P, N = P[i], N[i]
        rho = self.reach(P, N)
        i = np.flatnonzero((rho > -1) & (rho < 0))
        i = rng.permutation(i)[:9000]
        cell = np.median(Nearest(P[i]).query(P[i], 7)[0][:, -1]) ** 2 * np.pi / 6       # skin that one of them stands for
        X, M, rho = np.vstack([P[i], V]), np.vstack([N[i], M]), np.append(rho[i], S)
        area = np.append(np.full(len(i), cell), A)
        self.place(X, M, rho, area, rng)

    def sleeve(self, rng, n=9000):
        """Points on the sleeve with the way out, how far up the arm they lie, and the share of the surface of each."""
        T, P, Z, sd = self.w.sleeved
        s = np.where(sd[:, None] == 0, Z[0][T][..., 0], Z[1][T][..., 0]) - self.w.edge
        size = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) * .5
        v = self.out_of(T, P)
        k = rng.choice(len(T), n, p=size / size.sum())
        b = rng.dirichlet((1, 1, 1), n)
        at = lambda X: (X[T[k]] * b[..., None]).sum(1)
        s = (s[k] * b).sum(1) / self.arm
        on = (s < 1)
        return at(P)[on], unit(at(v))[on], s[on], np.full(on.sum(), size.sum() / n)

    def out_of(self, T, P):
        """The way out of the sleeve at its corners."""
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
        c = P[T].mean(1) - self.mid
        fn = fn * np.sign((fn * (c - np.outer(c @ self.w.ex, self.w.ex))).sum())
        v = np.zeros_like(P)
        np.add.at(v, T.ravel(), np.repeat(fn, 3, 0))
        return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-12)

    def line(self, S, k):
        """A plain tone under the feathers, so that no dark skin shows where three of them leave a gap. k: how much of it at each place."""
        k = k[:, None]
        S.C[:, :3] = S.C[:, :3] * (1 - k) + (np.asarray(self.base) + self.tip) * .5 * k
        S.T[:] = S.T * (1 - k) + .93 * k

    def wear(self, C, at, P, N, s):
        """Paints them on the texels `at` of the sheet `C` of the wing. s: how far outwards on the arm they lie."""
        S = Places(C.T[at], C.C[at])
        self.line(S, smoothstep(1.05, .75, (s - self.w.edge) / self.arm))
        self.draw(S, P, N, to_next(*at, P, C.res), line=.0025)
        C.T[at], C.C[at] = S.T, S.C

    def on_skin(self, c, palette):
        """Paints them on both sides of the canvas `c` of the body. palette: the three wing colours in shares of the colour of the coat there."""
        side = np.where(c.P[:, :1] < 0, -1.0, 1.0) * [1, 0, 0] + [0, 1, 1]
        P, N = c.P * side, c.N * side
        i = np.flatnonzero(np.linalg.norm(P - self.w.o, axis=1) < .6 * self.w.size)
        S = Places(np.ones((len(i), 3)))
        self.line(S, smoothstep(-.80, -.45, self.reach(P[i], N[i])))
        self.draw(S, P[i], N[i], [(D * side)[i] for D in to_next(*np.nonzero(c.has), c.P, c.res)], line=.0023)
        k = S.C[:, :3]
        c.tone[i] = S.T * (k @ np.asarray(palette, float) + np.clip(1 - k.sum(1), 0, 1)[:, None] * c.tone[i])

    def reach(self, P, N):
        """Where a place of the skin lies between the rim of the feathers (-1) and the root of the wing (0); > 0 under the sleeve."""
        q = (P - self.mid) @ self.plane.T
        d, _ = Nearest(self.rim).query(P)
        a, r = np.arctan2(q[:, 1], q[:, 0]), np.hypot(*q.T)
        inside = r < np.interp(a, self.turn, self.far, period=2 * np.pi) - .003
        u = unit(P - self.mid)
        k = smoothstep(-.35, .75, -.75 * (u @ self.w.ey) - .55 * u[:, 2])
        far = (self.skin[0] + (self.skin[1] - self.skin[0]) * k) * (1 + .16 * np.sin(5 * a + 1.0) + .12 * np.sin(11 * a + self.seed))      # no even line
        return np.where(inside, 1.0, -d / far)

    def frame(self, P, N, rho):
        """Direction of the feathers, the way across, length and width at some places."""
        w = self.w
        c = np.clip((self.front - (P - w.o) @ w.ey) / (self.front - self.back), 0, 1)             # 0 at the front edge, 1 behind
        arm = smoothstep(-.35, .25, rho)
        d = -w.ey + ((self.out[1] + (self.out[0] - self.out[1]) * c ** .6) * arm)[:, None] * w.ex
        d = d - (self.down * smoothstep(.15, -.5, rho))[:, None] * np.array([0, 0, 1.0])
        e = unit(d - (d * N).sum(1)[:, None] * N)
        b = np.cross(N, e)
        b *= np.where(b @ (w.ex + .3 * w.ey) < 0, -1.0, 1.0)[:, None]
        z = np.where(rho < 0, self.grow[0] + (self.grow[1] - self.grow[0]) * np.clip(1 + rho, 0, 1), self.grow[1] + (self.grow[2] - self.grow[1]) * np.clip(rho, 0, 1))
        z = z * (self.rear[0] + self.rear[1] * c)
        return e, b, self.size[0] * z * (.90 + .25 * c), self.size[1] * z

    def place(self, X, M, rho, area, rng, rounds=14):
        """Spreads the feathers evenly: each one stands in the middle of the places that are nearest to it, measured in lengths and widths."""
        e, b, l, w = self.frame(X, M, rho)
        L, W = .36 * l, .68 * w
        n = int(round((area / (L * W)).sum()))
        p = area / (L * W)
        at = rng.choice(len(X), n, replace=False, p=p / p.sum())
        tree = Nearest(X)
        for _ in range(rounds):
            q = X[:, None] - X[at][None]
            m = ((q * e[at]).sum(-1) / L[at]) ** 2 + ((q * b[at]).sum(-1) / W[at]) ** 2 + ((q * M[at]).sum(-1) / W[at]) ** 2
            j = m.argmin(1)
            k = area / (L * W)
            s = np.bincount(j, k, n)
            c = np.stack([np.bincount(j, k * X[:, i], n) for i in range(3)], 1) / np.maximum(s, 1e-9)[:, None]
            at = np.where(s > 0, tree.query(c)[1], at)
        at = np.unique(at)
        here = dict(P=X, N=M, rho=rho, e=e, b=b, l=l, wide=w, flow=self.stream(X, M, e, rng))
        for name, x in here.items():
            setattr(self, name, x[at])
        # one more feather wherever the root of another one shows
        top, seen = np.full(len(X), np.inf), np.where((rho > -.75) & (rho < .9), 0.0, 1.0)
        todo = list(range(len(at)))
        for _ in range(300):
            for i in todo:
                j, t, y, _ = self.cover(i, X, M)
                on = (t >= 0) & (np.abs(y) < np.interp(t, *np.transpose(OVAL)) * self.wide[i] * .5) & (top[j] > self.flow[i])
                j, t = j[on], t[on]
                top[j], seen[j] = self.flow[i], t
            bare = np.flatnonzero(seen < .15)
            if len(bare) < .002 * len(X):
                break
            gap = Nearest(X[bare]).query(X[bare], min(12, len(bare)))[0][:, -1]      # where many such places lie together
            i, todo = bare[gap.argmin()], []
            seen[i] = 1.0
            q = self.P - X[i]
            if (((q @ e[i]) / L[i]) ** 2 + ((q @ b[i]) / W[i]) ** 2).min() > .2 or len(self.P) < 9:
                todo = [len(self.P)]
                for name, x in here.items():
                    setattr(self, name, np.concatenate([getattr(self, name), x[i:i + 1]]))

    def stream(self, X, M, e, rng, n=1400):
        """A number that grows along the feathers, wherever they point: of two that overlap, the one with the smaller number lies on top."""
        i = rng.permutation(len(X))[:n]
        Q, E = X[i], e[i]
        a, b = np.repeat(np.arange(len(i)), 8), Nearest(Q).query(Q, 9)[1][:, 1:].ravel()
        k = ((M[i][a] * M[i][b]).sum(1) > -.2) * 1.0
        g = k * ((Q[b] - Q[a]) * (E[a] + E[b])).sum(1) * .5
        A = 1e-6 * np.eye(len(i))
        for x, y, v in ((a, a, k), (b, b, k), (a, b, -k), (b, a, -k)):
            np.add.at(A, (x, y), v)
        f = np.linalg.solve(A, np.bincount(b, g, len(i)) - np.bincount(a, g, len(i)))
        j = Nearest(Q).query(X)[1]
        return f[j] + ((X - Q[j]) * E[j]).sum(1)

    def cover(self, i, P, N, step=()):
        """Which places lie where the feather can be, how far along it, and how far beside its shaft; the last two also for the places that lie `step` further."""
        r = [hash01(i, self.seed, j) for j in range(3)]
        l, w, a = self.l[i] * (1 + .30 * (r[0] - .5)), self.wide[i] * (1 + .16 * (r[1] - .5)), .30 * (r[2] - .5)
        e, b = self.e[i] * np.cos(a) + self.b[i] * np.sin(a), self.b[i] * np.cos(a) - self.e[i] * np.sin(a)

        def measure(Q):
            q = Q - self.P[i]
            x, y = q @ e, q @ b
            far = np.linalg.norm(q, axis=1) / np.maximum(np.hypot(x, y), 1e-6)        # the way along the curved skin
            return .74 + x * far / l, y * far, far
        at = np.flatnonzero((np.abs(P - self.P[i] + e * l * .2) < l * .8).all(1))
        t, y, far = measure(P[at])
        on = (N[at] @ self.N[i] > np.where(t < .5, .5, -.1)) & (np.abs(y) < .8 * w) & (far < 2)      # no root begins beyond a fold
        at = at[on]
        return at, t[on], y[on], [measure(P[at] + D[at])[:2] for D in step]

    def draw(self, S, P, N, step, coat=(0.0, 1.0), **more):
        """Paints them on the places P with normals N of `S`; step: from there to the next texels (`to_next`); coat: between which places on the arm they take
        the light like a feather, no longer like the coat."""
        for i in np.argsort(-self.flow):                     # what lies further back is drawn first
            rho, r = self.rho[i], [hash01(i, self.seed, j) for j in range(4)]
            at, t, y, near = self.cover(i, P, N, step)
            if not len(at):
                continue
            edge = smoothstep(-.55, -1.0, rho)                # the first ones come out of the coat
            k = .5 + .5 * smoothstep(-1, .3, rho)
            st = dict(STYLE, **dict(self.look, **more))
            if r[3] < .30:                                    # some are only hinted at
                st.update(fade=.65, dark=st['dark'] * .5)
            st.update(dark=st['dark'] * k, melt=.85 * edge, fade=max(st.get('fade', 0), .45 * edge), glow=COAT * float(smoothstep(coat[1], coat[0], rho)))
            base = np.asarray(self.base, float) * k + np.asarray(self.tip, float) * (1 - k)
            S.plume((at,), t, y, self.l[i] * (1 + .30 * (r[0] - .5)), self.wide[i] * (1 + .16 * (r[1] - .5)), OVAL, base, self.tip, seed=self.seed + 7 * i, steps=near, **st)
