"""Body of the Sun-Mane Royal Lion, traced from the approved Gate A sheet 3.

Everything is given in pixels of the sheet: `sx` runs from head to tail and `sy` down, as in the side view (it shows the
left side), `w` is the distance from the middle, taken from the front and back views. Only the right half is built;
`ground_body.py` mirrors it. Coordinates of the mount are Blender's: +Y forward, +Z up, right side +X.
"""
import math

import numpy as np

from ground_loft import PX, Head, Loft
from ground_template import leg_ring

K, SADDLE, GROUND = 0.0045, (537.0, 0.070), 624.0  # metres per pixel, column of the saddle and its place on the mount, row of the ground

SADDLE_ANCHOR = (537.0, 372.0)  # where she sits

# --------------------------------------------------------------------------------------------------
# Trunk and neck: rows from tail to head. The points of a row lie on a line from its top to its bottom point: half width at
# every share of the way, and shift toward the tail. Points 8 and 9 of the rows R1-R5 and S1-S4 are the rim of a leg, given
# as pixels of their own.
# --------------------------------------------------------------------------------------------------

SHARES = (0.0, 0.035, 0.11, 0.22, 0.35, 0.50, 0.65, 0.79, 0.90, 0.965, 1.0)
ROWS = (
    ("R1", (651.0, 395.4), (646.0, 481.0), (0, 15, 27, 36, 41, 43, 43.5, 42), (0, 0, 2, 5.5, 9, 12, 13.5, 14.0), ((662.0, 496.0, 40.0), (659.5, 498.5, 25.0))),
    ("R2", (640.0, 388.8), (637.0, 481.0), (0, 18, 32, 42, 46.5, 49, 50.5, 51), (0, 0, 0.5, 2, 4, 5.5, 7.0, 8.0), ((648.5, 496.0, 51.5), (649.0, 493.0, 16.5))),
    ("R3", (627.0, 383.5), (625.0, 480.0), (0, 20, 35, 44.5, 48.5, 50.5, 52.5, 54), (0,) * 6 + (1.5, 3.5), ((633.0, 497.0, 55.0), (634.0, 485.0, 14.5))),
    ("R4", (614.0, 379.0), (613.0, 479.0), (0, 21, 36, 45, 49, 50.8, 52.5, 53.5), (0,) * 7 + (1.5,), ((619.0, 496.0, 52.5), (619.0, 485.0, 16.0))),
    ("R5", (601.0, 377.4), (601.0, 478.0), (0, 21, 35.5, 44.5, 48.5, 50, 50.5, 48.5), (0,) * 8, ((607.5, 493.0, 43.5), (607.5, 485.0, 26.0))),
    ("R6", (587.0, 378.6), (587.0, 480.0), (0, 20.5, 35, 44, 48, 48.8, 46.5, 40, 29, 17), None, None),
    ("B1", (571.0, 380.8), (571.0, 489.0), (0, 20.5, 35, 44.5, 49.5, 50.5, 48, 41, 30, 17.5), None, None),
    ("B2", (553.0, 382.2), (553.0, 498.5), (0, 20.5, 35.5, 46, 51.8, 53.2, 50.8, 43.5, 32, 18.5), None, None),
    ("B3", (535.0, 382.4), (535.0, 505.5), (0, 20.5, 36, 47, 53.5, 55.4, 53.2, 46, 34, 19.5), None, None),
    ("B4", (517.0, 381.2), (516.0, 510.0), (0, 20.5, 36, 47.5, 54.5, 57, 55.5, 48.5, 36, 20.5), None, None),
    ("S0", (501.0, 378.6), (497.0, 511.5), (0, 19.5, 35, 47, 55, 58, 57.5, 52.5, 41, 23), None, None),
    ("S1", (489.0, 375.4), (480.0, 510.0), (0, 17, 32, 44.5, 53.5, 58, 59.5, 58), (0,) * 8, ((477.0, 500.0, 49.0), (476.0, 504.0, 26.0))),
    ("S2", (478.0, 371.5), (464.0, 507.0), (0, 15, 28.5, 41.5, 51.5, 57.5, 60, 60.5), (0,) * 8, ((462.0, 497.5, 58.0), (461.0, 503.5, 16.5))),
    ("S3", (467.0, 367.0), (448.0, 502.0), (0, 13.5, 26, 38.5, 48.5, 55.5, 59, 60), (0,) * 8, ((447.5, 494.0, 57.5), (447.5, 499.0, 16.5))),
    ("S4", (456.0, 361.0), (432.0, 494.0), (0, 12.5, 24, 35.5, 45, 52, 55.5, 55.5), (0,) * 8, ((434.0, 489.0, 48.0), (434.5, 492.5, 24.0))),
    ("S5", (445.0, 353.5), (415.0, 482.0), (0, 12, 23, 33.5, 42, 48, 50, 47, 38, 22), None, None),
    ("S6", (433.0, 344.0), (399.0, 463.0), (0, 12, 23, 33, 40.5, 45, 45.5, 41, 31.5, 18), None, None),
    ("S7", (420.0, 332.5), (386.0, 438.0), (0, 12.5, 24, 34, 40.5, 43.5, 42.5, 37, 27.5, 15.5), None, None),
    ("N", (407.0, 319.0), (373.0, 413.0), (0, 13.5, 26, 36, 41.5, 43, 40.5, 34, 24.5, 13.5), None, None),
)
POLE = ((652.0, 436.0), (648.0, 459.0))  # the cleft below the root of the tail
HIND, FORE = ("R1", "R2", "R3", "R4", "R5"), ("S1", "S2", "S3", "S4")

TAIL = (  # middle of the tail from its root to where the tuft covers it: column, row, half thickness, half width
    (654.0, 409.6, 8.4, 12.5), (663.6, 422.2, 7.4, 10.4), (671.9, 442.2, 6.8, 9.0), (675.2, 461.0, 6.5, 8.2), (676.6, 483.0, 6.3, 7.4),
    (678.6, 504.0, 6.0, 6.7), (683.2, 521.5, 5.6, 6.0), (690.8, 534.5, 5.1, 5.4), (701.0, 543.0, 4.6, 4.8), (714.0, 546.5, 3.9, 4.0),
)

# --------------------------------------------------------------------------------------------------
# Legs, a row at a time: row, front edge, back edge, half width, distance from the middle, sharpness behind. The last row lies
# on top of the paw.
# --------------------------------------------------------------------------------------------------

FRONT = (
    (509.0, 433.2, 479.0, 20.6, 37.4, 0.74), (521.0, 434.5, 477.0, 19.6, 37.4, 0.72), (534.0, 435.3, 474.8, 17.6, 37.0, 0.70), (547.0, 435.8, 472.0, 15.6, 36.0, 0.68),
    (560.0, 436.0, 468.8, 14.4, 34.6, 0.68), (573.0, 435.8, 466.0, 14.0, 33.4, 0.68), (584.0, 435.0, 464.2, 14.2, 32.8, 0.70), (593.6, 432.8, 466.0, 15.4, 33.2, 0.72),
    (601.0, 429.6, 460.4, 17.0, 34.4, 0.76),
)
REAR = (
    (508.0, 608.8, 663.0, 19.4, 35.6, 0.66), (520.0, 615.4, 664.4, 17.0, 35.0, 0.60), (532.0, 627.0, 667.8, 14.8, 34.7, 0.54), (543.5, 638.0, 674.2, 13.2, 34.4, 0.48), (553.0, 646.4, 681.0, 12.4, 34.0, 0.44),
    (562.0, 652.0, 682.8, 12.8, 33.8, 0.48), (572.0, 655.2, 681.8, 12.9, 33.9, 0.56), (584.0, 656.4, 680.0, 12.0, 34.8, 0.62), (594.0, 654.6, 678.2, 12.2, 36.4, 0.66),
    (602.0, 650.4, 677.0, 13.0, 38.4, 0.72),
)
PAW = {  # middle of the sole, ahead, behind, half width, turn outward in degrees
    "front": (434.2, 38.2, 24.6, 22.4, 22.6, 0.0), "rear": (653.0, 41.6, 22.2, 21.0, 18.6, 5.0),
}
# A paw from above, from the middle toe over the outer side and the heel: place across in half widths, + is outside, and ahead in
# the lengths of PAW, and the number of its toe. The places between two toes have none, the heel and its sides are 9.
PLAN = (
    (-0.01, 1.01, 1), (0.19, 0.95, 1), (0.285, 0.79, 0), (0.41, 0.89, 2), (0.60, 0.82, 2), (0.745, 0.61, 2), (0.715, 0.31, 0), (0.925, 0.33, 3), (1.02, 0.07, 3), (0.99, -0.26, 3),
    (0.79, -0.70, 9), (0.39, -1.00, 9), (-0.05, -1.08, 9), (-0.45, -1.01, 9), (-0.72, -0.79, 9), (-0.97, -0.26, 9), (-1.02, 0.25, 9),
    (-1.00, 0.58, 4), (-0.83, 0.84, 4), (-0.61, 0.92, 4), (-0.42, 0.87, 4), (-0.32, 0.76, 0), (-0.22, 0.94, 1),
)
TOES = {1: (-0.01, 0.56, 1.0), 2: (0.49, 0.47, 0.97), 3: (0.70, -0.06, 0.84), 4: (-0.69, 0.52, 0.96)}  # where the top of each toe lies and how high it is
PAW_ROWS = (  # height above the ground and size: toes, the places between them, heel and sides
    ((20.6, 0.34), (16.0, 0.86), (17.0, 0.98)), ((14.6, 0.90), (10.6, 0.96), (11.0, 1.00)), ((6.2, 1.00), (5.0, 0.98), (4.6, 0.97)), ((0.5, 0.60), (3.4, 0.90), (0.5, 0.84)),
)
JOINTS = {  # joints of the skeleton: side view and distance from the middle
    "Pelvis": (633.0, 410.0, 0.0), "Spine_01": (602.0, 404.0, 0.0), "Spine_02": (571.0, 405.0, 0.0), "Spine_03": (540.0, 406.0, 0.0), "Spine_04": (512.0, 405.0, 0.0), "Spine_05": (488.0, 402.0, 0.0),
    "hip": (641.0, 422.0, 30.0), "stifle": (613.5, 499.0, 35.0), "hock": (671.5, 560.0, 34.0), "rear_knuckle": (655.0, 612.0, 40.0), "rear_foot": (645.0, 624.0, 42.0),
    "withers": (474.0, 384.0, 20.0), "shoulder": (425.0, 442.0, 36.0), "elbow": (471.0, 497.0, 37.0), "wrist": (451.5, 584.0, 33.0), "front_knuckle": (434.0, 611.5, 37.0), "front_foot": (426.0, 624.0, 38.5),
    "skull": (381.0, 346.0, 0.0), "jaw": (374.0, 378.0, 0.0),
}
LINES = ("S3", "S5", "S6", "S7", "N")  # rows across the body where Chest, Neck_01, Neck_02, Neck_03 and Head take over

# --------------------------------------------------------------------------------------------------
# Head: half rings from the neck to the eye with twelve points from the middle of the skull to that of the throat, then the
# upper jaw with nine points down to the lip, and the lower jaw with four points from its lip to the middle of the chin
# --------------------------------------------------------------------------------------------------

SKULL = (
    ((393, 308.5, 0), (392.5, 310, 14.5), (391.5, 314.5, 27), (390, 323, 36), (388, 334.5, 40.5), (386, 347.5, 42), (382.5, 360.5, 40.5), (377.5, 373, 36), (371.5, 383.5, 29), (366.5, 390.5, 20), (363, 395.5, 10), (362, 397.5, 0)),
    ((379, 305.5, 0), (379, 307, 13.5), (378.5, 311.5, 25), (378, 320, 33), (377.5, 332, 37), (376, 345, 39), (373.5, 357.5, 39), (370, 369.5, 36), (365, 380.5, 29.5), (361, 389.5, 20), (358.5, 395.5, 10), (358, 397, 0)),
    ((366.5, 308.5, 0), (366.5, 310, 11.5), (366.5, 314.5, 21), (366.5, 323, 27.2), (366.5, 334, 31), (366, 345.5, 34), (364.5, 357, 36), (362, 368.5, 34.5), (359, 380.5, 29.5), (356.5, 390, 20), (355.5, 396, 10), (355, 397.5, 0)),
    ((355.5, 314.5, 0), (355.5, 316, 9.5), (356, 321.5, 17.5), (356, 330, 22), (354, 340.5, 21), (354.5, 351.5, 26), (354, 363, 30.5), (353, 375.5, 29.5), (353.5, 388.5, 23), (352.5, 394.5, 18.5), (352, 398.5, 10), (352, 400, 0)),
)
SNOUT = (
    ((345, 324.5, 0), (345, 326, 7.8), (345, 331.5, 12.8), (344, 339.5, 12.2), (343.5, 348.5, 14.2), (344.5, 357.5, 20.5), (343.5, 368, 26), (343.5, 379.5, 26.3), (344.6, 390.2, 21.0)),
    ((336.8, 336.4, 0), (336.8, 337.0, 7.8), (336.3, 341.3, 12.4), (337.0, 348.5, 14.0), (338.5, 356, 16.6), (339, 364, 21.2), (336.4, 373, 25.4), (336, 383.0, 24.2), (336.8, 391.4, 17.6)),
    ((327, 349.4, 0), (327, 350.2, 7.4), (327.8, 353.0, 12.6), (331.0, 357.4, 15.4), (334.4, 364, 18.0), (332.6, 370.6, 21.0), (328.2, 377, 22.2), (328.4, 384.4, 19.6), (330.4, 390.8, 12.8)),
    ((319.2, 357.2, 0), (319.6, 357.6, 6.4), (322.0, 359.2, 11.4), (327.0, 361.8, 14.8), (330.6, 367.2, 16.0), (326.8, 372.6, 16.4), (321.4, 378.0, 14.2), (322.6, 383.6, 12.8), (325.8, 387.8, 6.4)),
)
MUZZLE = dict(  # points of the nose (a, b, c) and of the lip below it, in front of the last ring
    a0=(314.6, 366.6, 0), a1=(315.4, 366.4, 5.2), a2=(317.8, 366.4, 8.6), a3=(322.0, 366.8, 11.2),
    b0=(315.8, 370.2, 0), b1=(316.6, 370.6, 5.0), b2=(320.0, 372.4, 7.4), b3=(322.6, 370.6, 10.4),
    c0=(320.6, 377.0, 0), c1=(320.4, 374.6, 4.8), d0=(322.6, 381.4, 0), d1=(320.6, 380.2, 5.6), e0=(325.8, 385.2, 0),
)
JAW = (
    ((345.2, 389.6, 19.2), (344.6, 395.4, 18.4), (344.0, 401.6, 0)),
    ((337.2, 390.6, 15.6), (336.2, 396.6, 17.0), (336.2, 403.6, 0)),
    ((330.8, 390.0, 10.8), (329.4, 396.4, 12.8), (332.0, 403.8, 0)),
    ((327.2, 387.2, 5.0), (326.0, 395.0, 6.6), None),
)
CHIN = ((327.0, 385.8, 0), (325.2, 394.6, 0))  # lower lip and chin in the middle
ROUND = ((345.6, 399.0, 17.6), (337.2, 401.8, 15.6), (330.6, 402.4, 11.4), (327.6, 401.8, 5.8), (326.8, 401.6, 0))  # where the chin turns under
BEARD = (  # lower edge of the chin from the throat to the middle in front: hollows and tips of its short beard by turns
    (347.0, 399.4, 16.8), (344.6, 402.6, 16.0), (343.0, 402.6, 14.8), (339.4, 407.2, 12.6), (338.6, 405.0, 11.6), (336.8, 406.8, 10.6),
    (335.8, 406.0, 8.8), (333.0, 409.8, 6.4), (333.0, 407.2, 5.2), (332.2, 408.6, 3.6), (331.8, 407.4, 2.0), (330.8, 410.4, 0.0),
)
EYE = dict(
    at=(353.7, 340.4), iris=(4.6, 4.4),
    rim=((-7.8, 7.3), (-6.0, 2.4), (-3.9, -1.7), (-1.2, -3.8), (2.5, -3.6), (5.8, -2.4), (9.2, -1.5), (6.4, 1.2), (3.9, 3.5), (0.7, 4.9), (-2.5, 5.6), (-5.3, 6.5)),
    lid=((-5.7, 5.3), (-4.2, 1.7), (-2.5, -0.5), (-0.6, -1.9), (2.2, -1.8), (4.4, -0.9), (5.9, -0.1), (4.8, 1.3), (3.0, 2.8), (0.5, 3.9), (-2.1, 4.5), (-4.3, 5.0)),
    lashes=(((6.6, -2.2), (10.8, -2.6)),),
)
CORNER = (353.5, 388.5, 23.0)  # of the mouth
EAR = dict(base=(396.5, 326.0, 39.5), tip=(400.0, 299.6, 47.5), width=17.5, depth=8.6)


class LionHead(Head):
    """Head of the lion in pixels of its sheet: broad muzzle, nose, a mouth that opens and round ears."""

    JAW, JOINT = JOINTS["jaw"][:2], JOINTS["skull"][:2]
    EYE_PLANE = (20.9, 1.0, 0.010, 0.0, 0.006)  # half width of the pupil and how it grows toward the tail and down, straight and squared

    def __init__(self, at):
        super().__init__(eye=at(350.0, 292.0)[1:], scale=K / PX)

    def eye_at(self, dx, dy, lift=0.0):
        x, y = self.look["at"]
        w, a, b, c, d = self.EYE_PLANE
        return self.p(x + dx, y + dy, w + a * dx - b * dx * dx - c * dy - d * dy * dy) + self.gaze()[0] * lift * PX * self.s

    def gaze(self):
        a, b, c = self.p(0, 0, 0), self.p(1, 0, self.EYE_PLANE[1]), self.p(0, 1, -self.EYE_PLANE[3])
        n = np.cross(b - a, c - a)
        n *= np.sign(n[0]) / np.linalg.norm(n)
        back = (b - a) / np.linalg.norm(b - a)
        up = np.cross(back, n)
        return n, up * np.sign(up[2]), back

    def build(self):
        """Right half of the head. Returns the half ring where the neck begins."""
        self.look = EYE
        rows = [self.put([self.p(*q) for q in r], "head") for r in SKULL]
        for a, b in zip(rows[:-1], rows[1:]):
            for i in range(11):
                self.quad(a[i], a[i + 1], b[i + 1], b[i])
        eye = rows[-1]
        upper = [eye[:9]] + [self.put([self.p(*q) for q in r], "head") for r in SNOUT]
        for a, b in zip(upper[:-1], upper[1:]):
            for i in range(8):
                self.quad(a[i], a[i + 1], b[i + 1], b[i])
        self.muzzle_front(upper[-1])
        lower = [eye[8:]] + [self.put([self.p(*q) for q in r if q], "chin") for r in JAW]
        lip, mid = self.put([self.p(*q) for q in CHIN], "chin")
        hem = self.put([self.p(*q) for q in BEARD], "chin")
        for a, b in zip(lower[:-1], lower[1:]):
            self.quad(a[0], a[1], b[1], b[0])
        f = lower[-1]
        self.faces += [(f[0], f[1], mid), (f[0], mid, lip)]
        side, low = [eye[9]] + [r[1] for r in lower[1:]] + [mid], [eye[9]] + self.put([self.p(*q) for q in ROUND], "chin")
        for i in range(5):
            self.quad(low[i], low[i + 1], side[i + 1], side[i])
        self.zip_open([eye[9]] + hem, low)
        self.zip_open(eye[10:12] + [r[2] for r in lower[1:4]], [eye[9]] + hem)
        self.faces = [f for f in self.faces if len(set(f)) == 3]
        self.mouth([r[8] for r in upper] + [self.lip_mid], [r[0] for r in lower] + [lip])
        self.eye_hole(rows, upper)
        self.round_ear(**EAR)
        return rows[0]

    def muzzle_front(self, u):
        """Nose, the groove below it and the front of the lip, closed toward the last ring `u` of the snout."""
        n = {k: self.put([self.p(*q)], "nose" if k[0] in "abc" else "head")[0] for k, q in MUZZLE.items()}
        a0, a1, a2, a3, b0, b1, b2, b3, c0, c1, d0, d1, e0 = (n[k] for k in ("a0", "a1", "a2", "a3", "b0", "b1", "b2", "b3", "c0", "c1", "d0", "d1", "e0"))
        for q in ((u[0], u[1], a1, a0), (u[1], u[2], a2, a1), (u[2], u[3], a3, a2), (u[3], u[4], b3, a3), (a0, a1, b1, b0), (a1, a2, b2, b1), (a2, a3, b3, b2),
                  (b0, b1, c1, c0), (b2, b3, u[5], u[6]), (c0, c1, d1, d0), (c1, b2, u[6], d1), (d1, u[6], u[7], e0)):
            self.quad(*q)
        self.faces += [(u[4], u[5], b3), (b1, b2, c1), (d0, d1, e0), (u[7], u[8], e0)]
        self.lip_mid = e0

    def mouth(self, up, low):
        """Inside of the mouth between the two lips, both from the corner to the middle: gums, palate, tongue and four fangs."""
        rows = {}
        for name, ids, gum, mid, corner in (("up", up, -4.6, -9.0, (-4.6, 0.60)), ("low", low, 3.6, -0.6, (1.2, 0.46))):  # behind the corner it stays clear of the skin, which folds there
            px = [tuple(float(x[0]) for x in self.pixel(self.co[v])) for v in ids[:-1]]
            rows[name] = [self.put([self.p(x + 1.4, y + (gum if i else corner[0]), (0.80 if i else corner[1]) * w) for i, (x, y, w) in enumerate(px)], "mouth"), self.put([self.p(x + 1.0, y + mid, 0.0) for x, y, w in px], "mouth")]
        end = self.put([self.p(368.0, 386.0, 0.0)], "pit")[0]
        for name, ids in (("up", up), ("low", low)):
            gums, middle = rows[name]
            for i in range(len(ids) - 2):
                q = ((ids[i], ids[i + 1], gums[i + 1], gums[i]), (gums[i], gums[i + 1], middle[i + 1], middle[i]))
                for f in q:
                    self.quad(*(f if name == "low" else f[::-1]))
            t = ((ids[-2], ids[-1], gums[-1]), (gums[-1], ids[-1], middle[-1]))
            self.faces += [f if name == "low" else f[::-1] for f in t]
        self.jaws, self.fangs = {"up": (up, *rows["up"], end), "low": (low, *rows["low"], end)}, []
        (gu, mu), (gl, ml) = rows["up"], rows["low"]
        for a, b in ((mu[0], gu[0]), (gu[0], up[0]), (up[0], gl[0]), (gl[0], ml[0])):
            self.faces.append((a, b, end))
        for (x, y, w), tip, r in (((336.6, 384.4, 11.4), (336.2, 394.6, 10.0), 2.4), ((333.4, 392.0, 8.0), (333.0, 382.4, 7.8), 2.0)):
            ring = self.put([self.p(x + r * math.cos(a), y, w + r * math.sin(a)) for a in (0.0, 2.1, 4.2)], "teeth")
            t = self.put([self.p(*tip)], "teeth")[0]
            self.fangs.append((ring, t))
            middle = sum(self.co[v] for v in ring) / 3.0
            for k in range(3):
                a, b = ring[k], ring[(k + 1) % 3]
                out = np.cross(self.co[b] - self.co[a], self.co[t] - self.co[a]) @ (self.co[a] + self.co[b] - 2.0 * middle)
                self.faces.append((a, b, t) if out > 0 else (b, a, t))

    def eye_hole(self, rows, upper):
        """Open the skin around the eye: a rim in the shape of the lids and a closed pit behind the eyeball."""
        u1 = upper[1]
        behind, over = rows[2], rows[3]
        around = [u1[4], u1[3], over[3], behind[3], behind[4], behind[5], over[5], u1[5]]
        patch = set(around) | {over[4]}
        self.faces = [f for f in self.faces if not patch.issuperset(f)]
        self.around = around + [r[i] for r in (over, u1, upper[2]) for i in (2, 3, 4)] + [upper[2][5], upper[3][3], upper[3][4]]  # the hollow beside the bridge of the nose
        rim = self.put([self.eye_at(x, y, 0.5) for x, y in self.look["rim"]], "lid")
        fold = self.put(self.lid_fold(), "fold")
        end = self.put([self.eye_at(0.0, 0.0, -13.0)], "pit")[0]
        at = len(self.faces)
        self.zipper(around, rim)
        inner = rim[:1] + fold + rim[len(fold) + 1:]
        for k in range(len(rim)):
            j = (k + 1) % len(rim)
            self.faces += [f for f in ((rim[k], rim[j], inner[j]), (rim[k], inner[j], inner[k])) if len(set(f)) == 3]
            self.faces.append((inner[k], inner[j], end))
        skin = [[self.co[v] for v in f] for f in self.faces[at : at + len(around) + len(rim)]]
        if sum(float(np.cross(b - a, c - a) @ self.gaze()[0]) for a, b, c in skin) < 0:
            self.faces[at:] = [f[::-1] for f in self.faces[at:]]
        self._unfold(range(at, at + len(around) + len(rim)))
        self.dead = [over[4]]

    def _unfold(self, faces):
        """Swaps the edge between a face that looks into the head and a neighbour, so that both look out."""
        def out(f):
            a, b, c = (self.co[v] for v in f)
            n = np.cross(b - a, c - a)
            return float(n @ self.gaze()[0]) / float(np.linalg.norm(n))

        for i in [i for i in faces if out(self.faces[i]) < -0.2]:
            for turn, j in ((turn, j) for turn in range(3) for j in faces if j != i):
                p, q, r = self.faces[i][turn:] + self.faces[i][:turn]
                if {p, q} <= set(self.faces[j]):
                    s = next(v for v in self.faces[j] if v not in (p, q))
                    if min(out((r, p, s)), out((s, q, r))) > 0:
                        self.faces[i], self.faces[j] = (r, p, s), (s, q, r)
                        break

    def round_ear(self, base, tip, width, depth):
        """Closed round cup that opens forward and outward."""
        a, b, k = self.p(*base), self.p(*tip), PX * self.s
        axis, ln = (b - a) / np.linalg.norm(b - a), np.linalg.norm(b - a)
        f = np.array([0.62, 0.78, 0.0])
        f = f - axis * float(f @ axis)
        f /= np.linalg.norm(f)
        side = np.cross(axis, f)
        side /= np.linalg.norm(side)
        rows = []
        for t, wide in ((-0.18, 0.70), (0.12, 0.92), (0.35, 1.02), (0.57, 1.03), (0.76, 0.91), (0.90, 0.68), (0.975, 0.39)):
            o, w, d = a + axis * ln * t, width * wide * k, depth * k * (0.35 + 0.65 * wide)
            rows.append([o + side * u * w + f * v * d for u, v in ((1.0, 0.45), (0.74, -0.45), (0.0, -0.85), (-0.74, -0.45), (-1.0, 0.45), (-0.66, 0.18), (0.0, -0.28), (0.66, 0.18))])
        ids = [self.put(r, "ear_R") for r in rows]
        end = self.put([b], "ear_R")[0]
        start = len(self.faces)
        for r0, r1 in zip(ids[:-1], ids[1:]):
            self.bridge(r0, r1)
        for j in range(8):
            self.faces.append((ids[-1][j], ids[-1][(j + 1) % 8], end))
        for j in range(1, 7):
            self.faces.append((ids[0][0], ids[0][j + 1], ids[0][j]))
        vol = sum(float(np.dot(self.co[x], np.cross(self.co[y], self.co[z]))) for x, y, z in self.faces[start:])
        if vol < 0:
            self.faces[start:] = [g[::-1] for g in self.faces[start:]]
        self.inner = [r[j] for r in ids for j in (5, 6, 7)]


class LionTemplate(Loft):
    """Right half of the lion's body in metres. `rows` holds the vertices of every row, `tag` names the parts."""

    def __init__(self):
        super().__init__()
        self.id, self.k, self.spec = "mount_lion", K, dict(ear=EAR, saddle=SADDLE)
        self.rows, self.hooves, self.roots = {}, [], []
        self.trunk()
        self.tail()
        self.leg("front")
        self.leg("rear")
        self.add_head()

    def at(self, sx, sy, w=0.0):
        """Point of the mount for a pixel of the sheet."""
        return np.array([w * K, SADDLE[1] + (SADDLE[0] - sx) * K, (GROUND - sy) * K])

    def pixel(self, q):
        """Sheet pixel and half width of points (n, 3); the inverse of `at`."""
        q = np.atleast_2d(q)
        return np.stack([SADDLE[0] - (q[:, 1] - SADDLE[1]) / K, GROUND - q[:, 2] / K, q[:, 0] / K], 1)

    def joint(self, name):
        return self.at(*JOINTS[name])

    def trunk(self):
        prev = None
        for name, a, b, widths, shift, rim in ROWS:
            a, b, shift = np.array(a), np.array(b), shift or (0.0,) * 10
            pts = [(*(a + (b - a) * h + (dx, 0.0)), w) for h, w, dx in zip(SHARES, widths, shift)] + list(rim or ()) + [(*b, 0.0)]
            cur = self.put([self.at(*q) for q in pts], "trunk")
            self.rows[name] = cur
            hole = name in HIND[1:] + FORE[1:]
            for i in range(10 if prev else 0):
                if not (hole and i == 8):
                    self.quad(prev[i], prev[i + 1], cur[i + 1], cur[i])
            prev = cur
        self.last = prev

    def tail(self):
        """Tube along TAIL. Its first ring grows out of the rump, below it the skin closes between the thighs."""
        q = np.array([self.at(x, y) for x, y, _, _ in TAIL])
        prev = None
        for i, (_, _, thick, wide) in enumerate(TAIL):
            d = q[min(i + 1, len(q) - 1)] - q[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            up = np.array([0.0, d[2], -d[1]]) * (-1.0 if d[2] > 0 else 1.0)
            up *= -1.0 if up[1] > 0 else 1.0  # the upper side of a hanging tail looks back
            under = 2.0 if prev is None else thick  # the cleft beside the root begins shallow
            ring = self.put([q[i] + up * math.cos(a) * (thick if a < 1.6 else under) * K + np.array([math.sin(a) * wide * K, 0, 0]) for a in (0.0, 0.25 * math.pi, 0.5 * math.pi, 0.75 * math.pi, math.pi)], "tail")
            for v in (ring[0], ring[4]):
                self.co[v][0] = 0.0
            self.rows[f"tail{i}"] = ring
            if prev:
                for k in range(4):
                    self.quad(prev[k + 1], prev[k], ring[k], ring[k + 1])
            else:
                first = ring
            prev = ring
        end = self.put([q[-1] + 0.5 * (q[-1] - q[-2])], "tail")[0]
        self.faces += [(prev[k + 1], prev[k], end) for k in range(4)]
        low = self.put([self.at(*p) for p in POLE], "trunk")
        self.zip_open(first + low + self.rows["R1"][-1:], self.rows["R1"])
        self.faces = [f for f in self.faces if len(set(f)) == 3]  # both rows end in the same point
        self.turn(first[2], self.rows["R1"][3])  # or a ledge runs down from the root of the tail

    def turn(self, a, b):
        """Lays the diagonal of the two triangles that share the edge a-b the other way."""
        i, j = (n for n, f in enumerate(self.faces) if a in f and b in f)
        c, d = (next(v for v in self.faces[n] if v not in (a, b)) for n in (i, j))
        f = self.faces[i]
        self.faces[i], self.faces[j] = ((a, d, c), (d, b, c)) if f[(f.index(a) + 1) % 3] == b else ((a, c, d), (c, b, d))

    def leg(self, side):
        table, names = (FRONT, FORE) if side == "front" else (REAR, HIND)
        tag = "leg_" + side[0]
        prev = [self.rows[n][8] for n in names[::-1]] + [self.rows[n][9] for n in names]
        for i, (sy, f, b, half, off, sharp) in enumerate(table):
            cur = self.put([self.at(sx, sy, off + w) for w, sx in leg_ring(f, b, half, sharp)], tag)
            self.rows[f"{side}{i}"] = cur
            (self.zipper if i == 0 else self.bridge)(prev, cur)
            prev = cur
        self.paw(side, prev)

    def paw(self, side, prev):
        """Paw with four round toes: rings of points along PLAN from the top of the toes down to the sole."""
        cx, off, ahead, behind, half, turn = PAW[side]
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        for j, (toe, gap, heel) in enumerate(PAW_ROWS):
            pts = []
            for u, v, n in PLAN:
                high, size = toe if n in TOES else gap if n == 0 else heel
                u0, v0, tall = TOES.get(n, (0.0, 0.0, 1.0))
                x, y = (u0 + (u - u0) * size) * half, v0 + (v - v0) * size
                y *= ahead if y > 0 else behind
                pts.append(self.at(cx + x * s - y * c, GROUND - high * (tall if j < 2 else 1.0), off + x * c + y * s))  # turned outward
            cur = self.put(pts, "paw")
            (self.zipper if j == 0 else self.bridge)(prev, cur)
            self.rows[f"paw_{side}{j}"] = cur
            prev = cur
        middle = self.put([self.at(cx, GROUND - PAW_ROWS[-1][0][0], off)], "paw")[0]
        self.faces += [(middle, a, b) for a, b in zip(prev, prev[1:] + prev[:1])]
        self.rows[f"paw_{side}3"] = prev + [middle]

    def add_head(self):
        head = LionHead(self.at)
        first = head.build()
        self.head, base = head, len(self.co)
        self.co += head.co
        self.tag += head.tag
        self.head_base = base
        ear = [base + i for i, x in enumerate(head.tag) if x == "ear_R"]  # seven rings of eight points, then the tip
        self.ear_base, self.ear_tip = ear[0], ear[-1]
        self.zip_open(self.last, [base + v for v in first])
        self.faces += [tuple(base + v for v in f) for f in head.faces]
        lips, gums, middle, end = head.jaws["low"]
        self.lower_mouth = {*lips[1:], *gums, *middle, *head.fangs[1][0], head.fangs[1][1]}  # vertices of the head that open with the jaw
        self.eye_pit = {base + v for v, x in enumerate(head.tag) if x == "pit" and v != end}

    def is_base(self, f):
        """Whether a face closes the foot of the ear."""
        return all(self.ear_base <= v < self.ear_base + 8 for v in f)
