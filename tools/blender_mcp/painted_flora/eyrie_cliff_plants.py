"""Chooses the plants on the ledges of the cliff from build_eyrie_cliff.py, and at the feet of its rocks.

plants() returns one row for each of them: kind (see PaintedFlora.KINDS), x, height and z of the track, size, petal colour
and height compared with the width. The rows travel in the model, and PaintedLandscape plants them.
"""

import numpy as np

CELL = 0.125  # metres
HALF = 46.0  # the map reaches this far from the middle of the platform
FROM, TO = 20.5, 40.0  # metres from there; the balustrade and its hedges stand closer
FAR = 2.4  # greater distances to an edge or a wall are not measured


class Surface:
    """How high rocks and ground reach, and for every place the way to the next edge and to the next wall."""

    def __init__(self, cliff, middle):
        line = (np.arange(int(2 * HALF / CELL)) + 0.5) * CELL - HALF
        self.x, self.z = np.meshgrid(line + middle[0], line + middle[1], indexing="ij")
        self.away = np.hypot(self.x - middle[0], self.z - middle[1])
        self.top = cliff.ground.many(self.x, self.z)
        self.rock, self.stone = np.zeros(self.top.shape, bool), np.zeros(self.top.shape, bool)  # a block, a round stone
        for k, (planes, (points, _)) in enumerate(zip(cliff.hulls, cliff.body)):
            at = np.floor((np.stack([points[:, 0], -points[:, 1]], 1) + HALF) / CELL).astype(int)
            (x0, z0), (x1, z1) = at.min(0), at.max(0) + 2
            here = np.s_[x0:x1, z0:z1]
            a, b, c, d = planes.T
            left = d - (self.x[here] - middle[0])[..., None] * a + (self.z[here] - middle[1])[..., None] * b
            up, down, side = c > 1e-3, c < -1e-3, np.abs(c) <= 1e-3
            high, low = (left[..., up] / c[up]).min(-1), (left[..., down] / c[down]).max(-1)
            better = (high > low) & (left[..., side] > 0).all(-1) & (high > self.top[here])
            self.top[here] = np.where(better, high, self.top[here])
            self.rock[here] = np.where(better, k not in cliff.round_ones, self.rock[here])
            self.stone[here] = np.where(better, k in cliff.round_ones, self.stone[here])
        self.slope = np.hypot(*np.gradient(self.top, CELL))
        self.edge, self.wall = np.full(self.top.shape, FAR), np.full(self.top.shape, FAR)
        for r in (2.0, 1.6, 1.25, 0.95, 0.7, 0.5, 0.35, 0.2):
            for turn in np.arange(16) * np.pi / 8:
                steps = -np.round(np.array([np.cos(turn), np.sin(turn)]) * r / CELL).astype(int)
                rise = np.roll(self.top, steps, (0, 1)) - self.top
                self.edge[rise < -0.30 - 0.9 * r] = r
                self.wall[rise > 0.30 + 0.9 * r] = r


def plants(cliff, middle, kept_free, rng):
    """kept_free: says for a place whether nothing may grow there."""
    s, u = Surface(cliff, middle), rng.uniform
    rows, places, radii = [], [], []
    there = (s.away > FROM) & (s.away < TO) & ~s.stone
    level = there & (s.slope < np.where(s.rock, 0.75, 1.7)) & (s.edge > 0.2)
    bare = np.where((s.x < 54.0) & (s.z < -36.0), 33.0, 27.5)  # so far the ground is painted as rock
    flank = (s.away > bare) & (s.away < 44.5) & (s.slope > 1.4) & (s.slope < 3.5)  # mostly those of the ramp
    steep = flank & ~s.rock & ~s.stone
    sunny = s.x - middle[0] + 0.6 * (s.z - middle[1]) > 6.0  # the side of the morning
    beds = np.sin(s.x * 0.41 + 1.3 * np.sin(s.z * 0.23)) * np.cos(s.z * 0.37 - 0.6)  # where flowers grow together

    def scatter(where, most, gap, kinds, sizes, petals=(0.0, 1.0), wide=0.0, squash=(1.0, 1.0), sunk=0.03, ground=level):
        """gap: least distance between two of them; wide: half the width at size 1, which keeps later plants away."""
        mine, cells = np.zeros((0, 2)), np.argwhere(ground & where)
        for i, j in cells[rng.permutation(len(cells))]:
            p = np.array([s.x[i, j], s.z[i, j]])
            size = u(*sizes)
            if len(mine) and np.linalg.norm(mine - p, axis=1).min() < gap:
                continue
            if places and (np.linalg.norm(np.array(places) - p, axis=1) - radii).min() < 0.8 * wide * size:
                continue
            if kept_free(p):
                continue
            kind = kinds[int(rng.integers(len(kinds)))]
            row = (p[0], s.top[i, j] - sunk, p[1], size, u(*petals), u(*squash))
            rows.append([kind] + [round(float(v), 3) for v in row])
            mine = np.vstack([mine, p])
            if wide > 0:
                places.append(p)
                radii.append(0.8 * wide * size)
            if len(mine) == most:
                break
        return len(mine)

    nook = (s.wall > 0.3) & (s.wall < 1.3)  # below a wall, where earth gathers
    room = np.minimum(s.edge, s.wall)
    deep = s.top < 15.5  # the crowns stay below the platform
    scatter(s.rock & deep & (room > 1.2), 7, 7.0, ["tree_fir"], (0.36, 0.56), wide=2.6, sunk=0.12)
    scatter(s.rock & deep & (room > 1.2), 5, 9.0, ["tree_sakura_young"], (0.42, 0.55), (0.1, 0.9), wide=2.6, sunk=0.12)
    meadow = ~s.rock & (s.away > 29.0) & (s.away < 36.0) & (s.slope < 0.9) & (room > 1.6)
    scatter(meadow, 5, 9.0, ["tree_birch", "tree_sakura_young"], (0.50, 0.68), (0.1, 0.9), wide=2.6, sunk=0.25)
    scatter(nook & (s.edge > 0.7), 90, 1.7, ["bush_round"], (0.65, 1.15), wide=1.0, squash=(0.75, 1.05), sunk=0.10)
    scatter(room > 0.7, 50, 3.2, ["bush_round"], (0.5, 0.9), wide=1.0, squash=(0.7, 0.9), sunk=0.10)
    scatter(s.rock & sunny & (s.edge > 0.35) & (s.edge < 1.3), 20, 3.4, ["rose_low", "rose_wide", "rose_low"], (0.75, 1.1), wide=0.9, sunk=0.05)
    scatter(s.rock & ~sunny & (s.edge > 0.35) & (s.edge < 1.3), 12, 5.5, ["hydrangea", "rose_low"], (0.7, 1.0), wide=0.9, sunk=0.05)
    scatter(True, 52, 2.3, ["bush_round", "bush_round", "rose_low"], (0.7, 1.2), wide=1.0, squash=(0.8, 1.0), sunk=0.35, ground=steep)
    scatter(True, 600, 0.7, ["grass_tuft", "grass_tuft", "fern"], (1.0, 1.7), sunk=0.12, ground=steep)
    scatter(True, 70, 0.9, ["lupine", "daisy"], (0.7, 1.0), sunk=0.10, ground=steep)
    scatter(s.wall < 0.8, 460, 0.65, ["fern"], (0.8, 1.4))
    scatter((beds > 0.25) & (s.wall > 0.35), 560, 0.42, ["daisy", "cosmos", "daisy"], (0.75, 1.15))
    scatter((beds < -0.45) & (s.wall > 0.35) & (s.edge > 0.5), 80, 0.55, ["lupine"], (0.65, 1.0))
    scatter((s.edge < 0.6) & s.rock, 1100, 0.45, ["grass_tuft"], (0.9, 1.6))
    scatter(s.wall > 0.35, 1100, 0.75, ["grass_tuft", "grass_tuft", "grass_tuft", "fern"], (0.9, 1.5))

    # the middle of a broad ledge would still be a plain green slab
    grown, open_ledge = np.array([[row[1], row[3]] for row in rows]), np.argwhere(level & s.rock & (room > 0.35))
    for cells in np.array_split(open_ledge, 40):
        x, z = s.x[cells[:, 0], cells[:, 1]], s.z[cells[:, 0], cells[:, 1]]
        near = np.hypot(x[:, None] - grown[:, 0], z[:, None] - grown[:, 1]).min(1) < 0.7
        room[cells[near, 0], cells[near, 1]] = 0
    scatter(s.rock & (room > 0.35), 400, 0.7, ["grass_tuft", "daisy", "grass_tuft", "fern", "grass_tuft"], (0.8, 1.3))
    return rows
