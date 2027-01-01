"""Drawn strands for manes that lie as one mass: many fine lines that follow the flow, soft broad strokes between them and pointed streaks of light."""
import numpy as np
from ground_hair import OVER, UNDER, TAIL, DEEP, PLAIN, SCROLL
from .uvpaint import smoothstep


def paint(*, tones, light, shade, line, seed, size=1024, strands=7, seam=.8, glow=0.0, crown=0.0):
    """The cells of `ground_hair.paint_silk` with the same meaning of the three channels: red the tone from the root to the tips, green above red the light,
    blue below red the shade. tones: first, middle and last tone of the kinds of cells; strands: number of fine lines on a lock; seam: how
    dark the line between two locks is; crown: how strong the light is on the roots of the upper locks, which lie over the crest."""
    k = 2                                                         # drawn at twice the size, so that fine lines stay smooth
    w, h = size * k // 8, size * k // 2
    img = np.zeros((size, size, 3))
    v, x = np.meshgrid((np.arange(h) + .5) / h, np.clip(((np.arange(w) + .5) / w - .02) / .96, 0, 1), indexing='ij')
    for cell in range(16):
        rng = np.random.default_rng(seed * 100 + cell)
        kind = next((i for i, cells in enumerate((OVER + (SCROLL,), UNDER, TAIL, DEEP)) if cell in cells), 0)
        a, b = rng.uniform(0, 1, 2)
        sway = .050 * np.sin(2 * np.pi * (.8 * v + a)) + .018 * np.sin(2 * np.pi * (1.9 * v + b))      # all strands of a lock swing together
        mid = np.clip(4 * x * (1 - x), 0, 1)                      # its edges stay where they are
        u = x - sway * mid

        def stroke(at, top, end, half, soft, lean=0.0, blunt=.8):
            """A pointed stroke along the lock; soft: from a crisp line, 0, to a smear, 1."""
            s = np.clip((v - top) / (end - top), 0, 1)
            wide = half * np.sin(np.pi * s ** .8) ** blunt + 1e-5
            d = np.abs(u - at - lean * (v - top))
            return np.where((s > 0) & (s < 1), smoothstep(wide * (1 + soft) + .004, wide * (1 - soft), d), 0)

        first, body, last = tones[kind]
        turn = (.50, 1.0) if kind == 0 else (.40, .95)
        t = np.where(v < .4, first + (body - first) * smoothstep(0, .28, v), body + (last - body) * smoothstep(*turn, v + .10 * (u - .5)))
        dark, lit = np.zeros_like(t), np.zeros_like(t)
        if cell == PLAIN:
            dark = dark + .8 * shade
        else:
            # broad soft strokes: the hollows between the strands
            hollows = np.linspace(.12, .88, 4) + rng.uniform(-.07, .07, 4)
            for at in hollows:
                top = rng.uniform(-.15, .35)
                dark = np.maximum(dark, rng.uniform(.30, .62) * stroke(at, top, top + rng.uniform(.55, .95), rng.uniform(.045, .085), .85, rng.uniform(-.05, .05)))
            if kind == 1:                                         # locks that come out from under the others
                dark = np.maximum(dark, smoothstep(.55, .12, v + .10 * np.sin(2 * np.pi * (1.3 * u + b))))
            if kind == 3:
                dark = np.maximum(dark, .75 - .35 * smoothstep(.35, .95, v))
            dark = dark * shade
            # streaks of light in groups: long ones on the bulge, short ones further down
            lifts = [(rng.uniform(.18, .82), rng.uniform(.05, .22), rng.uniform(.28, .46), rng.uniform(.030, .060), 1.0) for _ in range(4)]
            lifts += [(rng.uniform(.15, .85), rng.uniform(.42, .62), rng.uniform(.16, .30), rng.uniform(.018, .036), .60) for _ in range(3)]
            for at, top, long, half, much in lifts:
                much = much * {0: 1.0, 1: .45, 2: .95, 3: .35}[kind]
                lit = np.maximum(lit, much * rng.uniform(.65, 1.0) * stroke(at, top, top + long, half, .55, rng.uniform(-.06, .06)))
                lit = np.maximum(lit, .8 * much * stroke(at + half * 1.6 * rng.choice((-1, 1)), top + .06, top + long * .75, half * .28, .4, 0))      # a hair beside it
            if kind == 0 and crown:
                own = np.random.default_rng(seed * 100 + cell + 5000)
                for at in (np.arange(3) + own.uniform(.2, .8, 3)) / 3:
                    lit = np.maximum(lit, crown * own.uniform(.7, 1) * stroke(at, own.uniform(-.20, -.08), own.uniform(.14, .26), own.uniform(.045, .085), .7, 0))
            # fine lines, some through the whole lock, most of them short
            for i in range(strands):
                at, whole = (i + .5 + rng.uniform(-.32, .32)) / strands, rng.uniform() < .30
                top = rng.uniform(-.08, .05) if whole or i % 3 == 0 else rng.uniform(.10, .60)
                much, half = rng.uniform(.30, .95), rng.uniform(.005, .013)
                one = much * stroke(at, top, top + (rng.uniform(.8, 1.1) if whole else rng.uniform(.28, .55)), half, .45, rng.uniform(-.07, .07))
                dark = np.maximum(dark, line * one)
                lit = lit * (1 - .9 * one)
            edge = np.minimum(x, 1 - x) if kind >= 2 else np.minimum(x, 1 - x + .35 * smoothstep(.70, .40, v))      # where two locks meet
            dark = np.maximum(dark, seam * smoothstep(.032, .008, edge))
        lit = lit * (1 - .6 * np.clip(dark, 0, 1))
        t = np.clip(t + np.maximum(.62 - t, 0) * glow * lit, .12, .90)
        out = np.stack([t, t + (1 - t) * np.clip(light * lit, 0, 1), t * (1 - np.clip(dark, 0, .96))], 2)
        out = out.reshape(h // k, k, w // k, k, 3).mean((1, 3))
        r, c = cell // 8, cell % 8
        img[r * (h // k):(r + 1) * (h // k), c * (w // k):(c + 1) * (w // k)] = out
    img = np.clip(img, .004, 1)                                   # the game reads the picture as sRGB
    img = np.where(img <= .0031308, img * 12.92, 1.055 * img ** (1 / 2.4) - .055)
    return np.round(np.dstack([img, np.ones((size, size))]) * 255).astype(np.uint8)
