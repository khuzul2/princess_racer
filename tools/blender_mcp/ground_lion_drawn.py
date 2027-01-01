"""The lion's coat as it is drawn on the approved Gate A sheet 3. Light, shade and lines of body, legs and tail are read from
its side, front and back view at the place of every texel, and turned into the channels of `anime_toon_uber.gdshader` by a
table that was measured in the game. Toes and claws are drawn along the model's own toes. Used by `ground_lion_coat.py`.
"""
import math

import numpy as np

import ground_drawing
import ground_lion as gl
from ground_coat import Canvas, smooth
from ground_hair import curve
from ground_lion_hair_paint import SHEET, SIDE as MANE, views

# Outlines on the sheet in its pixels, along the middle of the ink line: the near side of the body, and the left halves of the
# front and the back view, which no leader line crosses.
NEAR = (
    (478, 372), (500, 378), (530, 381), (560, 380), (585, 378.6), (600, 378.2), (612, 379.2), (619.5, 380.8), (633.7, 385.8), (647, 392.5), (655.3, 399.2),
    (663.7, 407.5), (670.3, 417.5), (675.3, 428.3), (679, 440), (681.2, 453.3), (682.3, 470), (683.3, 486.7), (685.3, 503.3), (688.7, 516.7), (694.5, 528.3),
    (701.2, 537.5), (709.5, 541.7), (711.2, 551.7), (702, 548.3), (692, 541.7), (683.7, 530.8), (677.8, 516.7), (674, 501.7), (672, 486.7), (670.3, 470),
    (667.8, 456.7), (664.5, 444.2), (664, 450), (662.5, 466.7), (662, 483.3), (661.7, 496.7), (663.7, 511.7), (667.8, 530), (673.7, 543.3), (679.5, 550.8),
    (683.3, 557.5), (682.8, 565), (681.2, 580), (678.7, 596.7), (676.2, 610), (674.5, 618.3), (668.7, 623.3), (658.7, 626.3), (645.3, 626.3), (638.7, 625),
    (633.7, 623.3), (630.7, 617.5), (632, 612.5), (635.3, 607.5), (640.3, 604.2), (649.5, 604.2), (652.8, 598.3), (655, 590), (655.8, 580), (655, 568.3),
    (650.3, 559.2), (642, 549.2), (631.2, 538.3), (622, 525), (610.3, 510.8), (605.3, 496.7), (599.5, 486.7), (593.7, 485.3), (585.3, 486.7), (570.3, 492),
    (555.3, 499.7), (550, 502.5), (536.7, 507.5), (523.3, 510.8), (511.7, 511.7), (500, 514.2), (491.7, 513.3), (478.3, 530), (475.8, 535), (472.5, 548.3),
    (469.2, 561.7), (466.7, 573.3), (465.3, 585), (466.3, 593.3), (464.2, 598), (460, 600.8), (458.3, 610.8), (456.3, 620), (450, 623.3), (440, 626.7),
    (427.5, 626.3), (415, 625.8), (410.3, 621.7), (409.5, 616.7), (411.3, 610.8), (415.8, 605.8), (423.3, 603.3), (430, 602.5), (434.2, 595), (435.7, 583.3),
    (435.5, 563.3), (435.5, 546.7), (435, 526.7), (434.2, 511.7), (427.5, 500), (423.3, 488.3), (420.3, 480), (420.3, 471.7),
)
FRONT = (
    (139.7, 440), (139.2, 460), (140.8, 475), (142.2, 483.3), (145, 491.7), (143.3, 503.3), (143.3, 516.7), (146.7, 533.3), (150.8, 546.7), (153.3, 561.7), (155, 576.7),
    (156.3, 588.3), (154.2, 598.3), (151.7, 604.2), (145, 605.8), (141.3, 613.3), (140.8, 620), (144.2, 624.2), (151.7, 626.7), (161.7, 627.5), (171.7, 625),
    (178.3, 625.3), (184.2, 622.5), (186.3, 615), (185.3, 609.2), (188.3, 609.7), (188.7, 606.7), (187.5, 600), (184.2, 590), (183.7, 580), (181.7, 566.7),
    (180.8, 553.3), (183, 540), (183.7, 523.3), (181.7, 513.3), (178.3, 504.2), (170, 500.8), (167.7, 493.3), (160, 480), (154.2, 475.8), (151.7, 465.8),
    (145, 453.3), (141.3, 445),
)
BACK = (
    (837.5, 381.7), (823.3, 382.5), (808.3, 388.3), (796.7, 400), (790, 411.7), (787.5, 421.7), (786.7, 436.7), (783.3, 450), (781.7, 463.3), (780.8, 473.3), (782.5, 486.7),
    (785, 501.7), (785.5, 516.7), (785.8, 528.3), (788.3, 541.7), (791.3, 553.3), (791.3, 563.3), (790, 570), (790.8, 580), (790, 590), (788.3, 600),
    (786.3, 605.8), (780, 608.3), (776.7, 615), (777.5, 623.3), (783.3, 625.8), (796.7, 626.7), (808.3, 625), (812.5, 620), (813, 610), (812, 600),
    (814.2, 585), (816.7, 571.7), (814.2, 558.3), (814.2, 546.7), (816.7, 530), (819.2, 518.3), (823.3, 505), (829.2, 491.7), (830, 476.7), (829.2, 460),
    (827.5, 443.3), (825.8, 430), (824.7, 418.3), (824.5, 411.7), (828.3, 410.3), (840.8, 410.3), (840.8, 381.7),
)
COVERS = (  # what lies on the near side: saddle with its pad, girth with the stirrup, breast strap, tuft of the elbow
    ((481, 370), (487, 397), (486, 426), (486.6, 448), (500, 451), (511.5, 452.6), (533, 453.4), (555, 451.6), (575, 447.8), (596, 446.6), (595, 413), (590, 390), (585.5, 378), (560, 360), (500, 360)),
    ((504.5, 466), (508.5, 460), (511, 451), (529.5, 451), (530.5, 469), (534.5, 471), (540.5, 500), (538, 503.5), (515, 503.5), (511, 514), (493.5, 515), (505, 480)),
    ((420, 473.5), (421, 462), (427, 454.5), (445, 444.6), (456.6, 437.6), (456.4, 430), (462, 425.6), (470, 426.6), (481, 418.6), (496, 401), (496, 412.5), (487, 425.6), (474, 436), (473, 443), (466, 446.6), (460, 445.6), (447, 457.6), (431, 468.6)),
    ((470.5, 492), (477, 497.5), (483, 499), (494, 504), (494.5, 525), (484, 532), (475.6, 536.5), (472.6, 533), (472.6, 514), (469, 503)),
)
ROOT = ((819.0, 404.0), (842.0, 404.0), (842.0, 414.0), (829.4, 414.0), (828.0, 424.0), (822.4, 424.0))  # ink around the root of the tail, in the back view
FACE_SIDE = (  # the face within its ink lines, and what is left out of it: eye, nose, lips and the three rows of whiskers
    (350.5, 324), (343, 331.5), (340, 336), (338.5, 341), (333, 348), (325, 355), (319.5, 359.8), (316, 364), (317, 367.5), (321.5, 373.5), (323, 378), (325, 382.5),
    (327.5, 386.4), (327.2, 392), (327.6, 397), (330.5, 401), (334, 403.6), (340, 404), (345, 401), (350, 397.5), (354.5, 394.6), (358.4, 389.6), (364, 388), (368, 385.6),
    (371, 380), (373, 370), (375, 360), (375.6, 350), (374.4, 340), (370.6, 330), (366.8, 322.6), (363.4, 318), (357, 320.5),
)
SIDE_OUT = (
    ((343.6, 350), (348.4, 343.5), (347.6, 337), (353, 334.6), (360, 336.8), (364.4, 339.2), (358, 343), (352, 346), (347, 348.6)),
    ((312, 362), (330.4, 362.6), (331.4, 366), (327.6, 371), (321.5, 376), (317, 372.5)),
    ((325, 385), (332, 387), (343, 387.6), (347.6, 384.8), (353.4, 384.8), (355.8, 389), (352.4, 394), (346.6, 393.2), (342, 391.6), (333, 391.8), (325, 389)),
    ((327, 374.6), (345, 374.6), (345, 378), (327, 378)), ((329.5, 379.6), (346, 376.6), (347, 379.6), (336, 382.6), (330, 382.6)), ((332, 370), (341, 370), (341, 373), (332, 373)),
)
FACE_FRONT = (  # its left half from the front
    (201.5, 311), (191.5, 310.5), (181.5, 313.5), (174.5, 320.5), (169.5, 328.5), (165.5, 338), (163.9, 348), (165.1, 360), (168.1, 367.5), (172.7, 373), (176.5, 377),
    (177.7, 381), (180.5, 387), (184, 391.5), (183.7, 397), (186, 402), (191.5, 406), (196.5, 408.5), (202.1, 410), (202.1, 311),
)
FRONT_OUT = (
    ((170.5, 338), (174.5, 334.4), (181.5, 333.6), (186.5, 336), (188.9, 342), (189.9, 351.6), (186, 347), (181.5, 345.4), (176.5, 343.8), (172.5, 340.6)),
    ((202.5, 365), (190.9, 365.4), (188.1, 363), (186.5, 364.4), (187.5, 369), (191.1, 372.6), (195.9, 375.6), (198.9, 380.4), (199.3, 385), (195.5, 386.8), (187.5, 391.2), (183.5, 390), (181.9, 392.6), (187.5, 395), (195.5, 390.6), (202.5, 389)),
    ((192, 376.8), (178.5, 376.8), (178.5, 380), (192, 380)), ((190, 381.2), (179.5, 381.2), (179.5, 384.6), (190, 384.6)), ((188.5, 385.6), (181.5, 385.6), (181.5, 388.6), (188.5, 388.6)), ((188.5, 371.8), (181.5, 371.8), (181.5, 375), (188.5, 375)),
)
EAR_IN = (  # the inside of the ear within its ink line, with the strands that grow into it
    (382, 309), (386, 305), (391, 302.8), (396, 302), (401, 304.5), (404.6, 311), (405, 317), (403, 324), (401, 330), (400, 333.5), (396, 331), (390, 326), (384, 323),
    (378, 320), (374, 317), (371.5, 314), (375, 310),
)
HAIR = {  # where the mane begins, as seen from the side and from the front (half widths); the line closes around the face
    "side": ((348, 319.6), (357, 318.8), (364.5, 321.4), (370.4, 330), (374.4, 340), (376.4, 349), (375, 359), (372.6, 369), (369.4, 380), (364, 388.4), (357.4, 391.6), (355, 400), (352, 412), (300, 412), (300, 319.6)),
    "front": ((-4, 310.6), (10.5, 311), (20.5, 315), (28, 322.5), (33.5, 332), (36.6, 342), (36.8, 352), (35, 362), (31, 370.5), (25.6, 378), (21, 388), (18, 394), (17.5, 402), (12, 414), (-4, 414)),
}
MIDDLE = {"front": 201.5, "back": 837.6}  # columns of the middle plane

COAT_INK = {  # the fine lines within the coat, traced on the sheet: width, strength, points
    "side": (
        (1.5, 0.90, (477.5, 445.2), (480.8, 454.6), (481.7, 464.0), (480.2, 473.9), (479.3, 483.2), (481.9, 492.9)),  # armpit
        (1.1, 0.55, (562.6, 483.4), (568.4, 480.7), (574.4, 478.2), (580.9, 477.9), (587.2, 479.2), (592.6, 482.5)),  # groin
        (1.3, 0.85, (664.9, 536.7), (665.6, 544.3), (669.8, 551.8), (673.7, 558.7), (675.8, 566.8), (677.0, 574.1)),  # hock
        (1.2, 0.75, (642.0, 513.1), (646.3, 517.9), (650.4, 522.9), (654.6, 528.5), (657.7, 534.2), (660.3, 540.0)),
        (1.2, 0.65, (638.0, 429.9), (639.2, 442.3), (637.8, 454.2), (635.2, 466.3), (629.7, 476.7), (626.2, 488.7)),  # haunch
        (1.0, 0.50, (618.7, 497.3), (621.6, 501.7), (622.3, 506.5), (623.2, 511.9)),
        (1.0, 0.50, (602.1, 400.7), (603.2, 404.5), (602.1, 408.9), (600.1, 412.3)),
        (1.1, 0.55, (598.1, 450.4), (598.7, 455.9), (599.5, 461.3), (600.3, 466.2), (600.8, 471.7), (602.9, 476.7)),  # flank
        (1.0, 0.45, (586.3, 454.9), (584.9, 459.6), (581.5, 463.9), (576.5, 466.3), (572.0, 468.4)),
        (1.2, 0.70, (441.5, 480.2), (444.1, 485.1), (447.1, 489.7), (451.0, 493.6), (455.9, 495.9), (460.0, 499.4)),  # shoulder and arm
        (1.1, 0.55, (462.7, 459.7), (465.8, 466.4), (469.1, 473.5), (469.5, 480.9), (465.5, 487.5), (462.5, 494.4)),
        (1.1, 0.65, (462.7, 506.9), (461.8, 514.8), (460.2, 522.6), (457.9, 530.3), (455.6, 537.9), (454.5, 545.8)),
    ),
    "front": (
        (1.1, 0.65, (171.7, 522.6), (172.1, 529.5), (172.6, 536.0), (174.1, 542.8), (175.5, 549.2), (177.7, 555.8)),
        (1.1, 0.65, (151.8, 536.9), (154.4, 542.2), (156.5, 547.9), (158.8, 552.9), (161.3, 558.3)),
        (1.1, 0.60, (149.0, 488.4), (152.0, 492.1), (154.8, 496.8), (158.8, 500.4), (163.6, 501.9)),
        (0.9, 0.60, (174.5, 591.9), (174.7, 595.9), (175.8, 600.3)),
    ),
    "back": (
        (1.2, 0.80, (794.0, 537.5), (797.4, 543.0), (799.0, 549.3), (799.1, 555.2), (798.0, 561.7), (796.8, 568.0)),  # hock
        (1.1, 0.65, (797.8, 431.0), (797.6, 435.9), (797.0, 440.9), (795.8, 446.2), (795.0, 451.2), (794.7, 456.2)),
        (1.0, 0.50, (791.2, 467.1), (791.1, 472.1), (790.6, 477.1), (789.3, 481.9), (788.1, 486.8), (787.2, 491.7)),
        (1.0, 0.60, (809.3, 477.7), (808.1, 483.6), (807.8, 489.0), (807.9, 494.4), (807.2, 500.3)),  # hollow of the knee
        (1.0, 0.55, (814.0, 506.9), (810.6, 502.7), (805.3, 502.8), (801.3, 507.2), (798.6, 512.0)),
        (1.2, 0.75, (819.8, 418.5), (818.6, 424.0), (820.6, 430.5), (825.0, 437.5)),  # beside the root of the tail
    ),
}
CRISP = (3.0, 13.0)  # strokes of the coat, in steps of brightness
INNER = ((400.0, 140.0), (486.0, 146.0), (530.0, 152.0), (590.0, 160.0), (624.0, 166.0))  # row and brightness of the legs' inner sides

# What the channels must be for a brightness of the sheet: belly colour, dark brown, painted shade (1 is none) and light, first
# for the tan of the coat, then for the pale skin of the belly. Measured in the game on flat samples.
TONES = (30.0, 70.0, 110.0, 128.0, 143.0, 155.0, 165.0, 175.0, 185.0, 197.0, 213.0)
TAN = ((0.0, 1.0, 0.10, 0.0), (0.0, 0.82, 0.25, 0.0), (0.22, 0.58, 0.17, 0.0), (0.30, 0.45, 0.20, 0.0), (0.22, 0.28, 0.21, 0.0), (0.08, 0.10, 0.22, 0.0), (0.0, 0.02, 0.36, 0.0), (0.0, 0.05, 0.58, 0.0), (0.0, 0.0, 0.66, 0.5), (0.0, 0.0, 0.75, 1.0), (0.35, 0.0, 0.75, 1.0))
PALE = ((1.0, 1.0, 0.03, 0.0), (1.0, 0.90, 0.12, 0.0), (1.0, 0.70, 0.12, 0.0), (1.0, 0.61, 0.12, 0.0), (1.0, 0.51, 0.12, 0.0), (1.0, 0.42, 0.12, 0.0), (1.0, 0.33, 0.14, 0.0), (1.0, 0.23, 0.18, 0.0), (1.0, 0.13, 0.24, 0.0), (1.0, 0.0, 0.36, 0.0), (1.0, 0.0, 0.75, 0.5))
BLUE = ((62.0, 0.50), (110.0, 0.475), (143.0, 0.475), (165.0, 0.488), (185.0, 0.496), (197.0, 0.532), (213.0, 0.62))  # share of blue in the red of the tan


def grown(points, far):
    """Closed line `points` moved outward by `far` pixels."""
    p = np.array(points, float)
    d = np.roll(p, -1, axis=0) - p
    n = np.stack([d[:, 1], -d[:, 0]], 1) / np.linalg.norm(d, axis=1, keepdims=True)
    n = n + np.roll(n, 1, axis=0)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 0.5)
    around = float((p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]).sum())
    return [tuple(q) for q in p + n * far * np.sign(around)]


def averaged(read, px, step, *more):
    """Mean of what `read` finds around texels at `px`. `step` is the way on the sheet from one texel to the next along both
    axes of the picture: lines of the drawing have no steps where the picture is coarse."""
    many = [read(px + a * step[:, 0] + b * step[:, 1], *more) for a in (-0.4, 0.0, 0.4) for b in (-0.4, 0.0, 0.4)]
    return sum(many) / len(many)


def tone_of(view, x, y, calm=0.0, crisp=None):
    """Brightness of the drawing there and how pale it is. `calm` is how much of the strokes is left out where it is pale. With
    `crisp` strokes fainter than its first value are left out and those beyond the second stay, so that their edges are clear."""
    broad, strokes = view.read(x, y)
    if crisp:
        strokes = strokes * smooth(*crisp, np.abs(strokes))
    pale = lambda tone: smooth(0.03, 0.22, broad[:, 3] / broad[:, 1] - np.interp(tone, *np.array(BLUE).T))
    tone = broad[:, 0] + strokes * (1.0 - calm * pale(broad[:, 0]))
    return np.stack([tone, pale(tone)])


class Face:
    """Brightness and paleness of the drawn face, without what is drawn along the model's own edges. Where the mane begins it
    shows the first strands of the drawn mane, so that the skin between them looks like hair."""

    def __init__(self):
        sheet = ground_drawing.colours(SHEET)
        how = dict(margin=8, rim=1, paper=250.0, hand=dict(length=2.0, steps=3))
        self.side = ground_drawing.View(sheet, FACE_SIDE, SIDE_OUT, **how)
        half, flip = int(MIDDLE["front"]), lambda points: [(2.0 * MIDDLE["front"] - x, y) for x, y in points][::-1]
        sheet[:, half : half + 60] = sheet[:, half - 59 : half + 1][:, ::-1]  # both halves alike, so that lines in the middle stay whole
        self.front = ground_drawing.View(sheet, FACE_FRONT[:-2] + tuple(flip(FACE_FRONT[1:-2])), [*FRONT_OUT, *(flip(q) for q in FRONT_OUT)], **how)
        self.ear = ground_drawing.View(sheet, EAR_IN, **how)
        self.mane = {"side": views()[0], "front": views()[2]}
        self.bare = {"side": Canvas(296, 300, 400, 416), "front": Canvas(-4, 300, 60, 416)}
        for view, canvas in self.bare.items():
            canvas.area(1.0, 0.6, *HAIR[view])

    def _beside(self, x, y):
        """The drawn hair from the side, with the light strands before the cup of the ear."""
        hair, fur = tone_of(self.mane["side"], x, y), views()[1]
        return hair + (tone_of(fur, x, y) - hair) * smooth(0.4, 0.9, fur.shows(x, y))

    def throat(self, px, step, nrm):
        """Skin behind the face under the mane: the drawn mane from the view that it faces."""
        def read(px, ahead):
            side, front = self._beside(px[:, 0], px[:, 1]), tone_of(self.mane["front"], MIDDLE["front"] - np.abs(px[:, 2]), px[:, 1])
            return side + (front - side) * ahead
        return averaged(read, px, step, self._ahead(nrm))

    def cup(self, px, step):
        """Inside of the ear, as seen from the side."""
        return averaged(lambda q: tone_of(self.ear, q[:, 0], q[:, 1]), px, step)

    def outside(self, px, step, nrm):
        """For texels at `px` with the normals `nrm`: the front view for what faces forward more than sideways."""
        return averaged(self._read, px, step, self._ahead(nrm))

    @staticmethod
    def _ahead(nrm):
        return smooth(35.0, 55.0, np.degrees(np.arctan2(nrm[:, 1], np.maximum(nrm[:, 0], 0.0))))

    def _read(self, px, ahead):
        sx, sy, w = px.T
        side, front = (hair + (skin - hair) * self.bare[view].at(x, sy) for view, x, skin, hair in (
            ("side", sx, tone_of(self.side, sx, sy, 0.65), self._beside(sx, sy)),
            ("front", np.abs(w), tone_of(self.front, MIDDLE["front"] - np.abs(w), sy, 0.65), tone_of(self.mane["front"], MIDDLE["front"] - np.abs(w), sy))))
        return side + (front - side) * ahead


class Coat:
    """Brightness of the drawn coat and how pale it is, for places on the lion."""

    def __init__(self):
        sheet = ground_drawing.colours(SHEET)
        how = dict(margin=10, paper=236.0)
        self.near = ground_drawing.View(sheet, NEAR, [grown(c, 1.0) for c in COVERS] + [grown(MANE, 2.6)], **how)
        self.front = ground_drawing.View(sheet, FRONT, **how)
        self.back = ground_drawing.View(sheet, BACK, [ROOT], [((837.6, 372.0), (837.6, 412.0), 1.4)], **how)
        self.ink = Canvas(400, 380, 700, 640), Canvas(-4, 380, 76, 640), Canvas(-4, 380, 76, 640)
        for canvas, (view, lines) in zip(self.ink, COAT_INK.items()):
            for wide, much, *points in lines:
                canvas.line(wide, much, *(points if view == "side" else [(MIDDLE[view] - x, y) for x, y in points]))

    def outside(self, px, step, nrm, tail):
        """For texels at `px` with the normals `nrm`: the view that they face the most, blended toward the next one."""
        return averaged(self._read, px, step, nrm, tail)

    def lines(self, px, nrm, tail):
        """The fine lines there, from 0 to 1. None on skin that faces none of the three views: they would be smeared along it."""
        sx, sy, w = px.T
        share = self._faces(px, nrm, tail)
        share /= np.maximum(share.sum(0), 1.0)
        return sum(much * canvas.at(x, sy) for much, canvas, x in zip(share, self.ink, (sx, np.abs(w), np.abs(w)))) * ~tail

    @staticmethod
    def _faces(px, nrm, tail):
        """How far the skin faces the side, the front and the back view."""
        sx = px[:, 0]
        return np.stack([smooth(0.28, 0.58, nrm[:, 0]), smooth(0.42, 0.72, nrm[:, 1]) * (sx < 480.0), smooth(0.42, 0.72, -nrm[:, 1]) * (sx > 560.0) * ~tail])

    def _shares(self, px, nrm, tail):
        share = self._faces(px, nrm, tail)
        share[0] = np.maximum(share[0], 0.02)
        return share / share.sum(0)

    def _read(self, px, nrm, tail):
        sx, sy, w = px.T
        share, out = self._shares(px, nrm, tail), np.zeros((2, len(px)))
        rows, back = np.array([(row[0], row[2]) for row in gl.FRONT]).T  # the back of a wrist is not drawn: it goes on from its side, without the drawn outline
        beside = sx - smooth(572.0, 582.0, sy) * np.maximum(sx - np.interp(sy, rows, back) + 4.5, 0.0) * (sx < 480.0)
        for k, (view, x) in enumerate(((self.near, beside), (self.front, MIDDLE["front"] - np.abs(w)), (self.back, MIDDLE["back"] - np.abs(w)))):
            on = share[k] > 0.0
            out[:, on] += share[k][on] * tone_of(view, x[on], sy[on], crisp=CRISP)
        wide = np.interp(sy, *np.array([(y, half) for _, y, _, half in gl.TAIL]).T)  # the back of the tail is plain, as in the back view
        plain = smooth(0.30, 0.80, -nrm[:, 1]) * tail
        return out + plain * (np.stack([186.0 - 30.0 * smooth(0.55, 1.0, np.abs(w) / wide), np.zeros(len(px))]) - out)


def channels(tone, pale):
    """Belly colour, dark brown, painted shade and light for brightness `tone` and paleness `pale`."""
    tan, cream = (np.stack([np.interp(tone, TONES, [row[i] for row in table]) for i in range(4)]) for table in (TAN, PALE))
    return tan * (1.0 - pale) + cream * pale


CLAWS = {1: (0.06, 1.0), 2: (0.56, 0.84), 3: (0.97, 0.16), 4: (-0.55, 0.92)}  # where the claw of each toe lies


def toes(t, side, px, beside):
    """Drawing on one paw for texels `px`: lines between the toes, claws, how much of it is pale, and how dark the pale is."""
    cx, off, ahead, behind, half, turn = gl.PAW[side]
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    dx, dw, h = px[:, 0] - cx, px[:, 2] - off, gl.GROUND - px[:, 1]
    across, along = dw * c + dx * s, dw * s - dx * c  # in pixels, outward and ahead
    rows = [t.pixel(np.array([t.co[v] for v in t.rows[f"paw_{side}{j}"]])) for j in range(4)]
    ink, near = np.zeros(len(px)), np.full(len(px), 99.0)
    for i, (_, _, toe) in enumerate(gl.PLAN):
        if toe == 0:
            line = np.array([row[i] for row in rows])
            line = curve(np.vstack([line[0] + 0.7 * (line[0] - line[1]), line]), np.linspace(0.0, 1.0, 80))
            at, gap, _ = beside(px, line)
            way = np.linalg.norm(np.diff(line, axis=0), axis=1).sum()
            gap = np.where((at > -0.3) & (at < way + 0.3), np.linalg.norm(gap, axis=1), 99.0)
            ink, near = np.maximum(ink, smooth(1.25, 0.55, gap / (0.45 + 0.55 * smooth(0.0, 0.35 * way, at))) * smooth(-0.05 * way, 0.40 * way, at)), np.minimum(near, gap)
    claw = np.zeros(len(px))
    for toe, (u, v) in CLAWS.items():
        u0, v0, _ = gl.TOES[toe]
        m = np.array((u0 * half, v0 * (ahead if v0 > 0 else behind)))
        d = np.array((u * half, v * (ahead if v > 0 else behind))) - m
        d /= np.linalg.norm(d)
        q = np.stack([across - m[0], along - m[1]], 1)
        claw = np.maximum(claw, smooth(1.25, 0.55, np.abs(q @ (-d[1], d[0])) / np.interp(h, (2.0, 4.5, 8.0, 12.0), (0.5, 1.0, 1.0, 0.45))) * (q @ d > 2.0) * smooth(1.6, 2.6, h) * smooth(12.6, 11.0, h))
    v = along / np.where(along > 0, ahead, behind)
    pale = smooth(-0.95, -0.15, v) * smooth(27.0, 15.0, h)
    dark = np.maximum(0.75 * smooth(7.0, 0.0, h), 0.60 * smooth(3.4, 0.6, near))
    return ink, claw, pale, dark
