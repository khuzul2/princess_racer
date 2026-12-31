"""One shared body for pony, horse, unicorn and kirin, traced from the approved Gate A sheets.

Trunk, neck and legs are rows of points in pixels of the sheets' side view: `sx` runs from head to tail, `sy` down,
`w` is the distance from the middle. The horse follows sheet 6; pony, unicorn and kirin follow sheets 1, 7 and 8, which
share one drawing. All four get the same points in the same order, so that the coat drawing, the texture layout, the skin
weights and the tack fit all of them. Only the right half is built; `ground_body.py` mirrors it.
"""
import numpy as np

from ground_loft import Head, Loft

# --------------------------------------------------------------------------------------------------
# Trunk and neck: rows from tail to head. Every row runs along a straight line from its top to its bottom point; its
# points are (share of the way, half width, shift toward the tail). Points 8 and 9 of the rows R1-R5 and S1-S4 are the
# outer and inner rim of the leg.
# --------------------------------------------------------------------------------------------------

SHARES = (0.0, 0.04, 0.12, 0.23, 0.36, 0.50, 0.64, 0.77, 0.885, 0.96, 1.0)


def row(name, top, bottom, *widths, shares=None, shift=None, top7=None, bottom7=None):
    shares = shares or SHARES
    widths = (0.0,) + widths + (0.0,)
    shift = shift or (0.0,) * len(widths)
    assert len(widths) == len(shares) == len(shift) == 11, name
    return dict(name=name, top=(top, top7), bottom=(bottom, bottom7), points=tuple(zip(shares, widths, shift)))


ROWS = (
    row("R0", (680.5, 403), (680, 456), 5, 10, 14.5, 18, 20, 20.5, 19, 14, 7,
        shares=(0, 0.05, 0.13, 0.24, 0.37, 0.51, 0.66, 0.80, 0.91, 0.975, 1), shift=(0, 0, 1.5, 4, 6, 7, 6.5, 4.5, 2, 0, 0)),
    row("R1", (675.5, 389), (676, 470), 7, 15, 23.5, 30, 34, 36.5, 38, 34, 22,
        shares=(0, 0.05, 0.13, 0.24, 0.37, 0.51, 0.67, 0.85, 1.20, 1.165, 1), shift=(0, 1, 4, 7.5, 10, 11, 10.3, 7.5, 0.5, 0, 0)),
    row("R2", (666, 378), (669, 480), 16, 28.5, 39, 45.5, 49, 51, 51, 45.5, 14,
        shares=(0, 0.04, 0.12, 0.235, 0.365, 0.50, 0.65, 0.81, 1.08, 1.03, 1), shift=(0, 0, 0.5, 2, 3.5, 4.5, 4.5, 3, 0, 0, 0)),
    row("R3", (652, 370), (655, 480), 25, 38, 48.5, 54.8, 58, 59, 58.5, 54.5, 9,
        shares=(0, 0.04, 0.115, 0.225, 0.355, 0.50, 0.66, 0.83, 1.08, 1.03, 1)),
    row("R4", (636, 364), (638, 478), 28, 41.5, 51.5, 57.5, 60.5, 61.5, 61, 56, 9,
        shares=(0, 0.037, 0.11, 0.22, 0.35, 0.50, 0.66, 0.83, 1.075, 1.03, 1)),
    row("R5", (620, 362.2), (620, 473.5), 27, 41, 51, 57, 59.8, 60.3, 57.5, 47.5, 20,
        shares=(0, 0.036, 0.11, 0.22, 0.35, 0.50, 0.66, 0.84, 1.09, 1.045, 1)),
    row("R6", (604, 364), (603, 471), 24, 38, 48.5, 54.5, 57.3, 56.8, 51.5, 39.5, 23),
    row("R7", (587, 367.6), (587, 481), 22, 36, 46.8, 53, 55.6, 54.8, 49.5, 39, 23),
    row("B1", (568, 371.5), (568, 490), 22, 36.5, 47.6, 53.6, 55.6, 54.4, 48.5, 37.5, 22),
    row("B2", (548, 374), (548, 496), 22, 36.5, 47.8, 53.8, 55.8, 54.2, 47.8, 36.5, 21),
    row("B3", (528, 373.6), (528, 499), 21.5, 36, 47.3, 53.3, 55.2, 53.4, 46.6, 35, 20),
    row("B4", (508, 369.5), (508, 500), 20.5, 34.5, 45.8, 52, 54, 52, 45, 33.5, 19),
    row("S0", (492, 362), (492, 500.5), 17, 30.5, 42.5, 49.8, 52.6, 51.4, 45.6, 35, 20, top7=(474.8, 362), bottom7=(474.8, 500.3)),
    row("S1", (481, 352.5), (478, 501), 12.5, 25, 37.5, 46.5, 51.2, 51.8, 49, 42, 19,
        shares=(0, 0.04, 0.12, 0.23, 0.36, 0.50, 0.64, 0.77, 0.885, 0.945, 1), top7=(465.5, 356.5), bottom7=(461, 500.5)),
    row("S2", (473.5, 341), (462, 500), 9, 20, 32.5, 43, 49.5, 52, 51.5, 48.5, 13,
        shares=(0, 0.04, 0.12, 0.23, 0.36, 0.50, 0.64, 0.77, 0.915, 0.968, 1), shift=(0,) * 8 + (1, 1, 0), top7=(458.5, 347.5), bottom7=(446, 500)),
    row("S3", (466, 328), (445, 498), 7.5, 16.5, 28, 38.8, 46, 49.5, 50, 47, 13,
        shares=(0, 0.04, 0.12, 0.23, 0.36, 0.50, 0.64, 0.77, 0.925, 0.973, 1), shift=(0,) * 8 + (2.5, 2.5, 0), top7=(451.5, 335.5), bottom7=(430, 500)),
    row("S4", (458, 315), (428, 492), 6.5, 14, 23.5, 33, 40.8, 45.2, 45.5, 38, 17,
        shares=(0, 0.04, 0.12, 0.23, 0.36, 0.50, 0.64, 0.77, 0.94, 0.977, 1), shift=(0,) * 8 + (7.5, 8.5, 0), top7=(443.5, 324), bottom7=(412, 495)),
    row("S5", (448.5, 302), (413, 476), 6, 12.2, 19.5, 27, 34, 39, 39.5, 33.5, 19.5, top7=(434.5, 311.5), bottom7=(397, 478)),
    row("S6", (439.5, 290.5), (405.5, 452), 5.6, 11.4, 17.6, 23.6, 29, 33.4, 34.5, 28.5, 16.5, top7=(425, 299.5), bottom7=(388.5, 455)),
    row("S7", (430, 279.5), (403, 428), 5.5, 11.2, 16.8, 21.8, 26, 28.8, 28.6, 22.8, 13, top7=(414.5, 289.5), bottom7=(387, 430)),
    row("S8", (419.5, 270.5), (402, 406), 5.5, 11.2, 16.4, 20.6, 23.6, 24.8, 23.4, 18, 10.4, top7=(404, 281.5), bottom7=(387, 408)),
    row("S9", (408, 263), (396.5, 386), 5.5, 11.2, 16.2, 20, 22, 22.2, 20.2, 15, 8.6, top7=(394, 275.7), bottom7=(384, 388)),
    row("S10", (396.5, 257), (390.6, 366.5), 5.5, 11.2, 16.2, 19.6, 21, 20.6, 18.6, 13.6, 7.6, top7=(384.5, 270.8), bottom7=(382, 372)),
    row("N", (386.5, 252.4), (386, 349), 5.6, 11.8, 17, 20, 21, 20.2, 17.8, 12.8, 7.2, top7=(374, 268.3), bottom7=(377.6, 359.5)),
)
POLE = (682.0, 428.0)
HIND = ("R1", "R2", "R3", "R4", "R5")
FORE = ("S1", "S2", "S3", "S4")


def to7(sx):
    """Column of sheet 7 for a column of sheet 6, from the saddle backward."""
    return 462.0 + (sx - 478.0) / 1.095


# --------------------------------------------------------------------------------------------------
# Legs, a row at a time: (row, front edge, back edge, half width, distance from the middle) on sheet 6, the same on
# sheet 7, sharpness behind. Knee, hock, fetlock and hoof stand out from the slim bones between them, as in the front views.
# --------------------------------------------------------------------------------------------------

FRONT = (
    ((501, 438.2, 476.6, 16.2, 31.6), (499, 420.3, 459.3, 16.2, 32.4), 0.74),
    ((517, 441.6, 474.4, 13.0, 29.8), (516, 424.0, 456.6, 14.0, 31.0), 0.73),
    ((533, 446.0, 473.4, 10.2, 27.8), (532, 428.0, 455.0, 11.0, 29.6), 0.72),
    ((548, 448.8, 472.4, 8.1, 26.6), (547, 430.1, 454.0, 9.5, 29.0), 0.70),
    ((560, 449.7, 473.2, 9.9, 26.0), (557, 430.6, 454.4, 11.2, 28.5), 0.64),
    ((571, 451.0, 472.6, 10.2, 26.0), (566, 431.8, 453.6, 10.4, 28.4), 0.64),
    ((581, 453.4, 470.6, 7.9, 26.0), (575, 434.1, 452.2, 8.2, 28.4), 0.66),
    ((603, 456.8, 471.4, 6.0, 25.8), (595, 436.0, 452.1, 7.1, 28.6), 0.66),
    ((622, 457.1, 474.0, 7.9, 25.8), (611, 435.1, 453.1, 8.9, 29.0), 0.66),
    ((632, 455.7, 475.4, 8.7, 25.9), (620, 433.0, 453.6, 9.1, 29.4), 0.66),
    ((641, 452.7, 470.2, 6.9, 26.3), (628, 429.5, 448.0, 7.9, 29.8), 0.68),
    ((648.2, 449.6, 466.5, 8.4, 27.2), (633.6, 426.3, 445.2, 9.4, 30.0), 0.70),
)
REAR = (
    ((500, 629.2, 675.0, 18.2, 34.4), (499, 595.9, 641.0, 18.2, 34.2), 0.66),
    ((516, 641.6, 677.8, 14.6, 34.8), (513, 606.2, 644.0, 14.4, 34.2), 0.58),
    ((531, 652.0, 684.2, 12.2, 34.0), (526, 615.5, 650.2, 12.2, 33.4), 0.50),
    ((545, 662.8, 692.6, 10.4, 33.2), (538, 624.6, 658.0, 11.2, 32.6), 0.44),
    ((556, 667.6, 693.2, 11.2, 32.8), (549, 630.0, 658.0, 11.6, 32.2), 0.50),
    ((568, 672.8, 693.0, 10.7, 32.7), (561, 635.0, 656.8, 10.4, 32.0), 0.62),
    ((581, 676.8, 693.4, 7.7, 32.8), (572, 637.7, 656.0, 8.2, 32.0), 0.66),
    ((603, 679.0, 695.4, 6.0, 32.8), (595, 638.0, 656.1, 7.2, 32.3), 0.66),
    ((622, 679.3, 697.4, 8.2, 33.0), (612, 637.2, 656.8, 9.3, 32.8), 0.66),
    ((632, 678.6, 698.2, 9.2, 33.2), (621, 635.8, 656.6, 9.6, 33.0), 0.66),
    ((641, 676.8, 693.6, 7.3, 33.6), (628.4, 633.4, 652.6, 8.4, 33.2), 0.68),
    ((648.2, 673.8, 690.6, 8.5, 34.2), (633.8, 630.7, 650.2, 9.6, 33.6), 0.70),
)
HOOF = {"front": ((453.0, 667.0, 28.6), (431.5, 652.0, 30.5)), "rear": ((679.0, 667.0, 35.0), (637.5, 652.0, 33.8))}  # middle of the sole
JOINTS = {  # sheet 6, sheet 7. Knee and hock sit close to the side that closes, so that the skin is not crushed there
    "knee": ((468.0, 562.0), (449.4, 559.0)), "front_fetlock": ((465.6, 632.5), (443.6, 620.5)),
    "hock": ((676.0, 555.0), (640.0, 548.0)), "rear_fetlock": ((688.4, 632.5), (646.4, 621.5)),
}


# Joints of trunk and legs, and rows across the body where Chest, Neck_01, Neck_02, Neck_03 and Head take over
RIG = {
    "Pelvis": (636.0, 390.0), "Spine_01": (590.0, 391.0), "Spine_02": (546.0, 392.0), "Spine_03": (506.0, 390.0),
    "hip": (650.0, 412.0), "stifle": (627.0, 474.0), "withers": ((469.0, 364.0), (454.5, 368.0)), "shoulder": ((439.0, 447.0), (424.0, 449.0)),
}
LINES = ("S3", "S5", "S7", "S9", "N")
TAIL = ((663.0, 381.0), (684.0, 377.0), (703.0, 386.0), (712.0, 408.0), (716.0, 436.0), (718.0, 466.0), (719.0, 500.0), (717.0, 534.0))
SOCKETS = {"SaddleAnchor": (537.0, 357.0)}


def leg_ring(front, back, half, sharp):
    """Eight points around a leg as (w, sx) offsets from its axis, from the front over the outer side."""
    mid, d = 0.5 * (front + back), 0.5 * (back - front)
    xs = (0.0, 0.72, 1.0, sharp, 0.0, -sharp, -1.0, -0.72)
    ys = (-1.0, -0.74, 0.0, 0.76, 1.0, 0.76, 0.0, -0.74)
    return [(half * x, mid + d * y) for x, y in zip(xs, ys)]


def hoof_ring(n, ahead, behind, half, toe, heel):
    """Outline of a hoof from the toe over the outer side: (w, sx, height) around the middle of the sole."""
    out = []
    for i in range(n):
        a = 2 * np.pi * i / n
        c, s = np.cos(a), np.sin(a)
        out.append((half * np.sign(s) * abs(s) ** 0.86, -(ahead if c > 0 else behind) * np.sign(c) * abs(c) ** 0.92, heel + (toe - heel) * (c + 1) / 2))
    return out


# --------------------------------------------------------------------------------------------------
# Mounts: sheet, metres per pixel, saddle point (sheet column and place on the mount), ground row, head, and how much
# stouter than the drawing of the others: height added to the crest of the neck by column, width of the barrel
# --------------------------------------------------------------------------------------------------

MOUNTS = {
    "mount_horse": dict(sheet=6, k=0.00506, saddle=(537.0, 0.100), ground=667.0, eye=(350.0, 292.0), lids="horse",
                        head=dict(scale=1.075, muzzle=dict(rise=(0.0, 0.2, 0.7, 1.5, 1.9), wide=(1.0, 1.0, 1.03, 1.06, 1.05), chin_rise=(0.0, 0.2, 0.7, 1.5), chin_wide=(1.0, 1.02, 1.05, 1.08), bridge=(0.84, 0.94), slant=12.0)),
                        ear=dict(base=(366.0, 259, 19.0), tip=(354.5, 223.5, 24.0), width=8.8, depth=6.4, bend=1.4, face=(0.40, 0.91, 0.05), sink=5.0)),
    "mount_unicorn": dict(sheet=7, k=0.00497, saddle=(515.9, 0.031), ground=652.0, eye=(338.0, 312.0), lids="unicorn",
                          head=dict(scale=0.965, slim=0.97, muzzle=dict(rise=(0.0, 0.2, 0.7, 1.5, 1.9), wide=(1.0, 1.01, 1.05, 1.08, 1.06), chin_rise=(0.0, 0.2, 0.7, 1.5), chin_wide=(1.0, 1.02, 1.06, 1.09), bridge=(0.84, 0.94), slant=14.0)),
                          ear=dict(base=(366.0, 259, 20.0), tip=(355.5, 218.5, 26.5), width=9.2, depth=6.4, bend=1.6, face=(0.34, 0.93, 0.05), sink=10.0)),
    "mount_pony": dict(sheet=7, k=0.0035, saddle=(515.9, 0.0), ground=652.0, eye=(338.0, 309.5), head=dict(scale=0.69, slim=1.13), lids="pony",
                       ear=dict(base=(369.0, 256, 20.0), tip=(358.0, 219, 23.0), width=9.0, depth=6.6, bend=1.0, face=(0.62, 0.78, 0.05)),
                       stout=dict(crest=((374, 394, 414, 434, 452, 466), (0.0, 4.0, 7.0, 8.5, 7.0, 0.0)), barrel=1.09)),
    "mount_kirin": dict(sheet=7, k=0.00449, saddle=(515.9, 0.003), ground=652.0, eye=(341.0, 314.0), lids="kirin",
                        head=dict(scale=0.845, tilt=4.0, slim=1.12, muzzle=dict(rise=(0.0, 0.2, 0.8, 1.7, 2.1), wide=(1.0, 1.0, 1.02, 1.05, 1.14), chin_rise=(0.0, 0.2, 0.6, 1.2), chin_wide=(1.0, 1.03, 1.10, 1.18), bridge=(0.76, 0.90), slant=16.0)),
                        ear=dict(base=(384.5, 271.5, 22.5), tip=(406.3, 235.7, 54.5), width=9.4, depth=6.0, bend=1.0, face=(0.50, 0.86, -0.10))),
}


class Template(Loft):
    """Right half of the body of one mount in metres. `rows` holds the vertices of every row, `tag` names the parts."""

    def __init__(self, mount_id):
        super().__init__()
        self.spec = MOUNTS[mount_id]
        self.id, self.k, self.seven = mount_id, self.spec["k"], int(self.spec["sheet"] == 7)
        self.rows, self.hooves = {}, []
        self.roots = []  # where horn or antlers stand in the skin: two points of the axis and the radius at each
        self.trunk()
        self.leg("front")
        self.leg("rear")
        self.add_head()

    def at(self, sx, sy, w=0.0):
        """Point of the mount for a pixel of its sheet."""
        s = self.spec
        return np.array([w * self.k, s["saddle"][1] + (s["saddle"][0] - sx) * self.k, (s["ground"] - sy) * self.k])

    def pixel(self, q):
        """Sheet pixel and half width of points (n, 3); the inverse of `at`."""
        q, s = np.atleast_2d(q), self.spec
        return np.stack([s["saddle"][0] - (q[:, 1] - s["saddle"][1]) / self.k, s["ground"] - q[:, 2] / self.k, q[:, 0] / self.k], 1)

    def joint(self, place):
        """Point of the mount for an entry of RIG or JOINTS: one pixel of sheet 6, or one for each sheet."""
        if np.ndim(place) == 2:
            return self.at(*place[self.seven])
        return self.at(to7(place[0]) if self.seven else place[0], place[1])

    def ends(self, r):
        """Top and bottom pixel of a row on this mount's sheet."""
        out = []
        for six, seven in (r["top"], r["bottom"]):
            out.append(np.array(six if not self.seven else seven or (to7(six[0]), six[1]), float))
        if "stout" in self.spec:  # a pony carries a higher crest
            out[0][1] -= float(np.interp(out[0][0], *self.spec["stout"]["crest"]))
        return out

    def is_base(self, f):
        """Whether a face closes the foot of the ear."""
        return all(self.ear_base <= v < self.ear_base + 8 for v in f)

    def trunk(self):
        pole = (to7(POLE[0]), POLE[1]) if self.seven else POLE
        prev = [self.put([self.at(*pole)], "trunk")[0]]
        for r in ROWS:
            a, b = self.ends(r)
            wide = self.spec.get("stout", {}).get("barrel", 1.0) - 1.0  # and a rounder barrel; the rims of the legs stay
            pts = [self.at(*(a + (b - a) * h + (dx, 0.0)), w * (1.0 + wide * (1.0 - ((i - 5) / 4) ** 2 if i < 8 else 0.0))) for i, (h, w, dx) in enumerate(r["points"])]
            cur = self.put(pts, "neck" if r["name"] in ("S7", "S8", "S9", "S10", "N") else "trunk")
            self.rows[r["name"]] = cur
            if len(prev) == 1:
                self.faces += [(prev[0], cur[i + 1], cur[i]) for i in range(10)]
            else:
                hole = any(r["name"] in names[1:] for names in (HIND, FORE))
                for i in range(10):
                    if not (hole and i == 8):
                        self.quad(prev[i], prev[i + 1], cur[i + 1], cur[i])
            prev = cur
        self.last = prev

    def leg(self, side):
        table, names = (FRONT, FORE) if side == "front" else (REAR, HIND)
        tag = "leg_" + side[0]
        order = names[::-1]  # from the front
        prev = [self.rows[n][8] for n in order] + [self.rows[n][9] for n in names]
        for i, (*sheets, sharp) in enumerate(table):
            sy, f, b, half, off = sheets[self.seven]
            cur = self.put([self.at(sx, sy, off + w) for w, sx in leg_ring(f, b, half, sharp)], tag)
            self.rows[f"{side}{i}"] = cur
            (self.zipper if i == 0 else self.bridge)(prev, cur)
            prev = cur
        cx, cy, off = HOOF[side][self.seven]

        def hoof(n, dx, *shape):
            return [self.at(cx + dx + sx, cy - h, off + w) for w, sx, h in hoof_ring(n, *shape)]

        crown = self.put(hoof(12, 4.5, 11.2, 11.5, 11.1, 16.6, 9.0), tag)
        inner = self.put(hoof(5, 4.5, 7.6, 7.6, 7.6, 15.0, 8.4), tag)
        self.zipper(prev, crown)
        self.zipper(crown, inner)
        self.cap(inner)
        self.rows["crown_" + side], self.rows["sole_" + side] = crown, inner
        lf = Loft()
        up = lf.put(hoof(12, 4.5, 10.2, 10.8, 10.5, 17.2, 9.6))  # all around inside the skin, or both edges cross in a ragged line
        low = lf.put(hoof(12, 0.0, 15.0, 12.8, 13.4, 0.0, 0.0))
        lf.bridge(up, low)
        lf.cap(low)
        self.hooves.append((side, lf))

    def add_head(self):
        s = self.spec
        eye = self.at(*s["eye"])
        head = Head(eye=eye[1:], **s["head"])
        first = head.build(s["ear"], s["lids"])
        self.head = head
        used = [f for f in head.faces if all(head.co[v][0] > -1e-9 for v in f)]
        base = len(self.co)
        self.co += head.co
        self.tag += head.tag
        self.head_base = base
        ear = [base + i for i, x in enumerate(head.tag) if x == "ear_R"]  # five rings of eight points, then the tip
        self.ear_base, self.ear_tip = ear[0], ear[-1]
        rim = self.pixel([head.co[v] for v in first[:9]])
        for v in self.last:  # where the cheek reaches over the neck, the neck begins under it, or a gap opens between them
            sx, sy, w = self.pixel(self.co[v])[0]
            over = float(np.clip(np.interp(sy, rim[:, 1], rim[:, 0]) - sx + 0.5, 0.0, 1.0)) if rim[0, 1] < sy < rim[-1, 1] else 0.0
            self.co[v][0] -= self.k * over * float(np.clip(w + 1.4 - np.interp(sy, rim[:, 1], rim[:, 2]), 0.0, 3.6))
        self.zip_open(self.last, [base + v for v in first[:9]])
        self.faces += [tuple(base + v for v in f) for f in used]
