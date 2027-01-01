"""Coat of the lion: texture layout, colour zones and drawing, traced from the approved Gate A sheet 3 in its pixels.

Every texel knows its place on the sheet. The side view is painted onto everything that faces the side, the front and back
views onto what faces forward and backward; toes and lips are drawn along the model's own edges. The right half fills
u 0-0.5, the left half is its mirror image. Brushes, layout and pictures work as in `ground_coat.py`.

Writes `mount_lion_body_mask.png` (R cream, G muzzle, B toes, A dark brown), `mount_lion_ilm_rgba.png` (R painted shade,
G light, B material class, A ink), and `mount_lion_accent_detail.png` with `mount_lion_accent_mask.png` for the nose, the
inside of the mouth and the teeth, which are painted in their own colours.
"""
import math
from types import SimpleNamespace

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import ground_coat as gc
import ground_lion as gl
from ground_coat import Canvas, smooth
from ground_hair import curve
from ground_lion_hair import HOOD
from ground_tack_paint import write_png

gc.DENSITY.update(tail=1.0, nose=1.0, teeth=1.0)
OWN = ("nose", "mouth", "teeth")  # regions of the accents, with colours of their own
SIDE, FRONT, BACK = (296, 285, 720, 630), (-4, 285, 82, 630), (-4, 372, 82, 630)

INK = {  # width, strength, points
    "side": (
        # rump and thigh: root of the tail, fold of the flank, knee, shank
        (1.7, 0.85, (645.5, 400.5), (651, 406), (656, 412.5), (659.6, 420), (662, 429), (663.4, 441)),
        (1.2, 0.45, (594.5, 446), (597.5, 458), (600.5, 470), (604, 481)),
        (1.3, 0.55, (617, 494), (619.5, 501), (623, 508.5), (626, 514.5)),
        (1.4, 0.75, (641.5, 512), (648.5, 519), (655, 527), (660.5, 537)),
        (1.1, 0.55, (661, 537), (661.4, 545), (660.8, 553)),
        # heel and hind foot
        (1.8, 0.90, (663.4, 540), (667, 547.5), (671.5, 554.5), (676.4, 561)),
        (1.2, 0.55, (676.4, 561), (676.8, 567), (675, 573.5)),
        (1.3, 0.45, (650, 554), (656, 560), (660.5, 568)),
        # shoulder, elbow and foreleg
        (1.5, 0.80, (476.6, 440), (480, 449), (482, 459), (481.4, 470), (479.2, 481)),
        (1.4, 0.65, (441.5, 481), (446, 488), (452, 494), (459.5, 499)),
        (1.2, 0.50, (468.4, 466), (470.2, 474), (468.4, 483), (463.4, 492)),
        (1.1, 0.40, (441.6, 461), (440.4, 469), (440.8, 476.5)),
        (1.3, 0.55, (421.5, 474), (425, 483), (431, 491), (437, 498)),
        (1.2, 0.50, (437, 499), (439, 508), (437.6, 521)),
        (1.4, 0.75, (462.6, 508.5), (461.8, 519), (458.6, 531), (455, 543)),
    ),
    "front": (
        (1.5, 0.80, (56.5, 483), (50.5, 492.4), (43.5, 498.4), (35, 500.6)),  # upper arm
        (1.1, 0.45, (48.4, 534), (44.6, 545), (41.2, 555)),
        (1.3, 0.60, (26.6, 591), (25.6, 598), (21, 603.6)),  # dewclaw
        (1.1, 0.45, (36, 597), (40, 601.6), (45, 604)),
    ),
    "back": (
        (1.5, 0.75, (18.4, 421), (17, 427), (13, 433.6), (10.6, 441)),
        (1.3, 0.55, (40.4, 432), (42.4, 444), (43.4, 455.5)),
        (1.2, 0.50, (29.6, 485), (30.6, 496), (35, 504), (39.4, 511.5)),
        (1.2, 0.50, (29.6, 496.5), (26.4, 501), (23.4, 505.5)),
        (1.4, 0.65, (39, 544), (37, 554), (39.6, 565.5)),
        (1.1, 0.45, (25.6, 545), (26.6, 553), (25, 562)),
    ),
}
SHADE = {  # strength, softness, outline
    "side": (
        # buttock, muscle of the thigh, flank and the hollow behind the saddle
        (0.66, 1.0, (655.5, 416), (660, 424), (664, 440), (665, 462), (663.6, 485), (664, 498), (666, 512), (660, 514), (655, 505), (650.6, 498), (648.4, 489), (652, 474), (656, 458), (658, 441), (656.6, 428)),
        (0.52, 0.9, (636.6, 430), (640.6, 440), (641.6, 451), (638.6, 463), (633, 474), (627.4, 486), (626.4, 479), (630, 468), (634.4, 456), (637.4, 443)),
        (0.42, 1.2, (592, 412), (597.4, 430), (599.6, 450), (602, 468), (606, 484), (601.6, 480), (596, 463), (592, 446)),
        (0.35, 1.0, (604, 402), (604.6, 409), (602, 417), (598, 418), (600.6, 409)),
        # the coat darkens toward the belly, and the cream lies in the shade
        (0.34, 2.2, (484, 470), (505, 477), (530, 476), (552, 471), (572, 461), (586, 447), (593, 450), (583, 464), (566, 474), (548, 483), (522, 487), (486, 488)),
        (0.55, 0.9, (484, 490), (500, 488.4), (520, 487.6), (538, 487), (552, 482), (566, 474.4), (580, 465.6), (588, 463), (590, 482), (570, 494), (553, 503), (535, 512), (512, 517), (488, 517)),
        # shank, heel and hind foot
        (0.42, 1.1, (643, 548), (650, 554), (657, 562), (661, 570), (658, 571), (651, 562)),
        (0.48, 0.9, (661.6, 500), (665.6, 500), (668, 516), (672, 532), (679, 546), (673, 545), (667, 534), (663, 518)),
        # behind the shoulder, front of the upper arm, back of the foreleg
        (0.52, 0.9, (477, 437), (483, 446), (486.4, 458), (486, 470), (482.4, 481), (482.4, 494), (487, 505), (480, 504), (477.6, 492), (478.6, 481), (480.6, 470), (480.6, 456)),
        (0.50, 1.0, (418, 468), (424, 478), (429, 487), (436, 496), (438, 508), (434, 510), (426, 498), (418, 484)),
        (0.62, 0.9, (470, 524), (478, 522), (476, 536), (472, 556), (469, 574), (468, 590), (466.6, 600), (462, 612), (458.5, 622), (451, 623), (455, 608), (457.6, 594), (459, 575), (462, 556), (466, 540)),
        # inner side of the hanging tail
        (0.60, 0.8, (663, 440), (668, 444), (671.4, 462), (674, 484), (677, 504), (683, 520), (693, 533), (706, 542), (718, 545), (716, 551), (700, 549), (686, 540), (676, 526), (669, 506), (666, 480)),
    ),
    "front": (
        (0.62, 1.0, (33, 497), (30, 512), (33, 530), (30, 553), (23, 577), (14, 566), (12, 530), (16, 505)),  # inner side of the foreleg
        (0.40, 0.9, (45.8, 575), (39.4, 585), (45.8, 593), (50, 584)),
        (0.40, 1.0, (18, 588), (24, 590), (24, 600), (17, 602)),
    ),
    "back": (
        (0.62, 1.1, (6, 438), (13, 452), (14.6, 474), (20.6, 491), (28, 505), (24, 517), (8, 510), (4, 480)),  # between the thighs
        (0.42, 1.2, (24, 510), (28, 520), (25.6, 542), (20, 548), (15, 530)),
        (0.40, 1.2, (49.6, 520), (45, 536), (39.6, 552), (46, 556), (54, 540)),
    ),
}
LIGHT = {
    "side": (
        # rump, thigh, shank, hind foot
        (0.55, 2.2, (592, 397), (606, 394), (622, 395.4), (638, 400.6), (650, 408), (655, 415), (648, 415), (634, 408), (618, 403.4), (602, 402.6)),
        (0.62, 2.2, (610, 430), (617, 428), (621, 442), (620, 460), (617, 478), (612.6, 476), (609, 458), (608.4, 442)),
        (0.42, 1.6, (621, 512), (630, 512), (640, 521), (650, 534), (655, 545), (648, 543), (637, 531), (627, 521)),
        (0.50, 1.2, (660, 574), (666, 573), (668, 588), (667, 604), (663, 606), (660.6, 592)),
        # shoulder, foreleg, ribs
        (0.65, 2.2, (445, 464), (455, 460), (463, 466), (465, 477), (459, 487), (450, 484), (444, 475)),
        (0.45, 2.0, (470, 398), (479, 397), (481, 410), (474, 420), (464, 428), (458, 428), (463, 414)),
        (0.55, 1.6, (444, 500), (451, 500), (452.4, 520), (451.4, 545), (450, 570), (449, 594), (444.6, 594), (443.6, 565), (443.4, 530)),
        (0.38, 2.6, (520, 458), (540, 456), (560, 450), (574, 441), (580, 449), (566, 463), (544, 470), (522, 471)),
    ),
    "front": (
        (0.60, 1.4, (52, 505), (47, 512), (42, 535), (35, 560), (33, 584), (28, 584), (29, 558), (35, 530), (40, 508)),
        (0.45, 1.2, (24, 524), (27, 530), (25, 548), (21.6, 545)),
    ),
    "back": (
        (0.70, 1.8, (44, 408), (33, 403), (20, 408), (18, 420), (24, 432), (34, 440), (41, 430)),
        (0.45, 1.8, (47, 455), (43, 470), (41, 492), (46, 510), (50, 490), (51, 468)),
        (0.60, 1.0, (24.6, 553), (30, 550.4), (36, 552), (37, 562), (30, 565), (24.6, 563)),
    ),
}
CREAM = {  # belly, and the edge of the thigh that shows it
    "side": (
        ((482, 491), (500, 489.4), (520, 488.6), (538, 488), (552, 483), (566, 475.4), (580, 466), (592, 458), (597.4, 465), (602.4, 476), (607.6, 487), (614, 499), (619, 508), (611, 505), (602, 496), (596, 487), (588, 484), (570, 500), (548, 510), (520, 520), (482, 520)),
    ),
}
HEEL = {  # bare dark skin at the back of the hind foot
    "side": ((680.4, 561), (686, 560), (684.4, 580), (681.4, 598), (678, 616), (673, 624), (667.6, 624), (671.6, 606), (675.4, 590), (677.4, 575)),
    "back": ((26.6, 569), (32.6, 565.4), (38.6, 568.6), (39.6, 580), (41, 600), (45, 620), (44, 628), (24, 628), (25.4, 600), (25.8, 580)),
}
FACE_INK = {
    "side": (
        (1.1, 0.50, (347.6, 325), (346, 329), (346.6, 333.4)),  # brow
        (1.4, 0.50, (355.4, 358.4), (359, 361), (363.6, 360.4), (367.6, 356), (370.4, 350)),  # cheekbone
        (1.4, 0.75, (345.6, 348.4), (342.2, 354.4), (339.8, 359.6), (338.8, 364.4)),  # from the eye down along the muzzle
        (1.2, 0.70, (354.6, 391.4), (359, 388.8), (364.6, 388.6), (369, 391)),  # jaw behind the corner of the mouth
        (1.2, 0.55, (344.6, 370.6), (349, 374), (352.6, 379), (355.4, 383.6)),
        *((1.0, 0.70, (x, y), (x - 0.6, y - 3.0), (x - 2.0, y - 6.5)) for x, y, _ in gl.BEARD[2::2]),  # tufts of the chin
    ),
    "front": (
        (2.4, 0.90, (0, 309), (0, 320), (0, 333), (0, 346)),  # forehead
        (1.5, 0.50, (0.4, 333.4), (3.6, 330.6), (7.2, 327.6), (10.2, 322.6)),  # fold up to the brow
        (2.8, 1.00, (12.4, 324.0), (14.6, 326.4), (15.6, 330.0), (14.9, 335.0)),  # comma above the eye
        (1.5, 0.85, (12.8, 348.0), (14.4, 351.8), (16.5, 356), (19.0, 360.4), (21.0, 364.4), (23.0, 369.4)),  # from the eye down to the muzzle
        (1.5, 0.45, (33.4, 343), (33, 351), (30.2, 359.4), (26.4, 367)),  # cheek
        *((1.0, 0.70, (w, y), (0.97 * w, y - 3.0), (0.90 * w, y - 6.5)) for _, y, w in gl.BEARD[2::2]),
    ),
}
FACE_SHADE = {
    "side": (
        (0.40, 1.4, (357, 372), (366, 372), (372, 378), (366, 388), (358, 395), (352, 399), (352, 392), (357, 384)),
        (0.32, 1.2, (318, 360), (330, 361), (340, 358), (343, 362), (336, 367), (329.6, 366), (322, 364)),
        (0.45, 1.2, (330, 402), (338, 402.6), (346, 399.6), (353, 396), (354, 402), (340, 409), (328, 407)),
        (0.60, 1.3, (340.6, 360), (346, 363), (352, 369.6), (356.4, 379), (355, 387.4), (351.4, 385), (349.4, 377), (345.4, 371), (340.6, 367)),  # cheek behind the muzzle
        (0.62, 1.6, (355, 393), (361, 390), (367, 386), (372, 379), (376, 370), (381, 372), (376, 388), (366, 398), (354, 403)),  # throat behind the jaw
    ),
    "front": (
        (0.72, 1.3, (-2, 354.4), (5, 354.6), (9.6, 357.0), (12.8, 361.4), (13.4, 365.0), (8, 366), (-2, 366)),
        (0.40, 1.2, (-2, 314), (3.6, 315), (4, 326), (2.6, 336), (1.6, 346), (-2, 347)),
        (0.70, 1.8, (36, 338), (41, 340), (42, 358), (38, 374), (29, 388), (25, 382), (26, 374), (30.6, 364), (34, 352)),
        (0.40, 1.0, (10.6, 338), (13, 341), (14, 350), (11.6, 352), (9.4, 346)),
        (0.60, 0.9, (-2, 387.6), (5, 388.4), (12, 391.4), (16.4, 393.6), (14.4, 395.6), (8, 392.6), (-2, 391.6)),  # under the lip
    ),
}
FACE_LIGHT = {
    "side": (
        (0.40, 1.8, (352, 347), (362, 345), (368, 349), (364, 355), (355, 356), (349, 353)),
        (0.45, 1.3, (322, 355), (332, 344), (341, 333), (344, 335), (336, 347), (326, 357)),
    ),
    "front": (
        (0.75, 1.3, (9, 322.4), (14, 320.6), (20, 323.6), (21.4, 329), (18.6, 334), (16.6, 333), (16.6, 327.6), (12.6, 324.4), (10.6, 330), (9, 328)),
        (0.55, 2.0, (8, 374), (16, 373), (21, 378), (20, 385), (12, 386), (6, 381)),
    ),
}
MUZZLE = {
    "side": ((312, 376), (322, 371.6), (329, 368.4), (337, 369.6), (345, 372.6), (350, 378), (352.4, 385), (350, 391), (348.6, 397), (346, 402), (338, 412), (318, 412), (310, 390)),
    "front": ((-3, 378.4), (3, 377), (8, 373.4), (12.6, 370.6), (18, 371.4), (24, 375.6), (28, 384), (25, 396), (20, 412), (-3, 414)),
}
WHISKERS = ((372.2, 15.5, 21.5, 331.0, 342.0), (377.4, 13.5, 22.0, 330.5, 343.5), (381.8, 13.5, 22.0, 331.5, 343.5), (385.6, 14.0, 19.5, 333.0, 340.0))  # row, first and last place in the front view and in the side view


def regions(t):
    """Name of the texture island of every face."""
    inner = {t.head_base + v for v in t.head.inner}
    under = {v for s in ("front", "rear") for v in t.rows[f"paw_{s}3"]}
    feet = {v: "leg_" + s[0] for s in ("front", "rear") for j in range(4) for v in t.rows[f"paw_{s}{j}"]}
    face = ("head", "chin", "nose", "lid", "fold")
    out = []
    for f in t.faces:
        tags = [t.tag[v] for v in f]
        if "teeth" in tags:
            out.append("teeth")
        elif "mouth" in tags:
            out.append("mouth")
        elif "pit" in tags:
            out.append("pit")
        elif all(x == "nose" for x in tags):
            out.append("nose")
        elif tags[0] == "ear_R":
            out.append("ear_in" if any(v in inner for v in f) and not t.is_base(f) else "ear")
        elif all(v in under for v in f):
            out.append("sole")
        elif any(x in face for x in tags):
            out.append("head" if all(x in face for x in tags) else "trunk")
        elif "paw" in tags:
            out.append(next(feet[v] for v in f if v in feet))
        elif "leg_f" in tags or "leg_r" in tags:
            out.append("leg_f" if "leg_f" in tags else "leg_r")
        else:
            out.append("tail" if all(x == "tail" for x in tags) else "trunk")
    return out


def seams(t):
    """Edges along the inner side of the legs and paws where their skin is cut open."""
    co, seam = np.array(t.co), set()
    near = {frozenset((a, b)) for f in t.faces for a, b in zip(f, f[1:] + f[:1])}
    for side, names, n in (("front", gl.FORE, len(gl.FRONT)), ("rear", gl.HIND, len(gl.REAR))):
        line = [t.rows[f"{side}{i}"][6] for i in range(n)]
        closest = lambda end, others: min((v for v in others if frozenset((end, v)) in near), key=lambda v: np.linalg.norm(co[v] - co[end]))
        line.insert(0, closest(line[0], [v for r in names for v in t.rows[r][8:10]]))
        for j in range(4):
            line.append(closest(line[-1], t.rows[f"paw_{side}{j}"]))
        seam |= {frozenset(p) for p in zip(line[:-1], line[1:])}
    return seam


def layout(t):
    """Texture place of every face as (faces, 3, 2), and the names of their islands. Accents have a layout of their own."""
    part = regions(t)
    keep = [i for i, p in enumerate(part) if p not in OWN]
    skin = SimpleNamespace(co=t.co, tag=t.tag, faces=[t.faces[i] for i in keep])
    names = [part[i] for i in keep]
    uv = np.zeros((len(part), 3, 2))
    uv[keep] = gc.pack(gc.islands(skin, gc.unwrap(skin, names, seams(t)), names))
    own = accent_uv(t)
    for i, p in enumerate(part):
        if p in OWN:
            uv[i] = [own[v][p] for v in t.faces[i]]
    return uv, part


# --------------------------------------------------------------------------------------------------
# Coat
# --------------------------------------------------------------------------------------------------


def draw(table, line=False):
    out = {}
    for view, box in (("side", SIDE), ("front", FRONT), ("back", BACK)):
        c = Canvas(*box)
        for item in table.get(view, ()):
            (c.line if line else c.area)(item[0], item[1], *item[2:])
        out[view] = c
    return out


def field(table, blur):
    """Views of filled outlines without a strength of their own."""
    return draw({view: tuple((1.0, blur, *q) for q in (shapes if isinstance(shapes[0][0], tuple) else (shapes,))) for view, shapes in table.items()})


def toes(t, side, px):
    """Drawing on one paw for texels `px`: lines between and above the toes, claws, and the height above the drawn edge of the toes."""
    cx, off, ahead, behind, half, turn = gl.PAW[side]
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    dx, dw, h = px[:, 0] - cx, px[:, 2] - off, gl.GROUND - px[:, 1]
    out, fore = dw * c + dx * s, dw * s - dx * c
    a = np.degrees(np.arctan2(out / half, fore / np.where(fore > 0, ahead, behind)))
    arc = np.hypot(out, fore) * math.pi / 180.0  # pixels per degree
    ink, claw = np.zeros(len(px)), np.zeros(len(px))
    top = np.full(len(px), -30.0)
    first, middle, last = gl.SPLITS
    for a0, a1, spot in ((-92.0, first, -36.0), (first, middle, -2.0), (middle, last, 34.0), (last, 112.0, 73.0)):
        inside = (a >= a0) & (a < a1)
        side_toe = a0 < -90.0 or a1 > 90.0
        u = (a - 0.5 * (a0 + a1)) / (0.5 * (a1 - a0)) * (1.0 if a1 > 90.0 else -1.0)  # -1 at the line to the next toe, for the two at the sides
        rise = np.clip((u + 1.0) / 0.55, 0.0, 1.0) if side_toe else 1.0 - np.abs(u)
        edge = 14.6 + 4.6 * np.sqrt(np.clip(1.0 - (1.0 - rise) ** 2, 0.0, 1.0))
        top = np.where(inside, edge, top)
        fade = smooth(0.75, 0.05, u) if side_toe else 1.0
        ink = np.maximum(ink, inside * fade * smooth(1.05, 0.35, np.abs(h - edge)))
        claw = np.maximum(claw, smooth(1.25, 0.45, np.abs(a - spot) * arc / np.interp(h, (2.0, 5.0, 11.0), (0.35, 1.0, 0.75))) * smooth(2.0, 3.6, h) * smooth(12.2, 10.4, h) * (fore > -2))
    for at in gl.SPLITS:
        ink = np.maximum(ink, smooth(1.05, 0.40, np.abs(a - at) * arc) * smooth(16.6, 15.0, h) * (fore > 0))
    back = smooth(70.0, 130.0, np.abs(a))
    top = np.where(top < -20.0, 19.2, top) * (1.0 - back) - 6.0 * back  # the pale colour runs out toward the heel
    return ink, claw, (h - top) * (1.0 - 0.68 * smooth(56.0, 92.0, np.abs(a)))  # with a soft edge there


def pads(px):
    """How much points on the soles lie on a pad: a broad one with three lobes behind, and one for each of the four toes."""
    rear = px[:, 0] > 540.0
    a = np.where(rear, (px[:, 0] - 633.0) / 38.7, (px[:, 0] - 412.0) / 42.0)  # from the front of the toes to the heel
    b = np.where(rear, (px[:, 2] - 41.9) / 16.5, (px[:, 2] - 38.4) / 20.1)  # from the inner edge to the outer one
    out = np.zeros(len(px))
    for a0, b0, ra, rb in ((0.24, -0.52, 0.10, 0.19), (0.16, 0.03, 0.10, 0.19), (0.23, 0.50, 0.10, 0.17), (0.41, 0.79, 0.11, 0.13),
                           (0.55, 0.02, 0.14, 0.30), (0.70, -0.34, 0.15, 0.26), (0.73, 0.05, 0.14, 0.30), (0.69, 0.42, 0.14, 0.25)):
        out = np.maximum(out, smooth(1.10, 0.92, np.hypot((a - a0) / ra, (b - b0) / rb)))
    return out


def beside(px, line):
    """Place along the curve `line` (n, 3) of the nearest point to every texel `px`, the offset from it, and the number of the
    nearest corner."""
    way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    along = np.gradient(line, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    at, off, near = np.zeros(len(px)), np.zeros((len(px), 3)), np.zeros(len(px), int)
    for i in range(0, len(px), 20000):
        q = px[i : i + 20000]
        j = ((q * q).sum(1)[:, None] + (line * line).sum(1)[None] - 2.0 * q @ line.T).argmin(axis=1)
        d = q - line[j]
        x = (d * along[j]).sum(axis=1)
        at[i : i + 20000], off[i : i + 20000], near[i : i + 20000] = way[j] + x, d - x[:, None] * along[j], j
    return at, off, near


def wisps(at, far, strands):
    """Drawn wisps of hair beyond an edge, for texels at the place `at` along it and `far` from it. Every strand is given by its
    root on the edge, how far it reaches out, how far it runs along the edge on the way, its half width and its strength."""
    out = np.zeros(len(at))
    for root, reach, run, half, strength in strands:
        near = np.flatnonzero((far < reach) & (far > -0.5) & (at > root + min(0.0, run) - 3.0) & (at < root + max(0.0, run) + 3.0))
        s = np.clip(far[near] / reach, 0.0, 1.0)
        steep = reach / math.hypot(reach, run)
        one = smooth(0.35, -0.25, np.abs(at[near] - root - run * s ** 1.2) * steep - half * (1.0 - s) ** 0.7) * smooth(1.0, 0.85, s)
        out[near] = np.maximum(out[near], one * strength)
    return out


def hairline(px):
    """Drawn strands that run from the hairline into the face, where the roots of the mane would end bluntly. Returns the dark
    and the light ones and the soft shadow below them for texels `px`."""
    places = np.linspace(0.0, 1.0, 121)
    q = curve(np.array([row[0] for row in HOOD], float), places)
    fall = curve(np.array([np.subtract(row[1], row[0]) for row in HOOD], float), places)  # the way the hair leaves the face
    way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    at, off, j = beside(px, q)
    far = np.linalg.norm(off, axis=1) * np.where((off * fall[j]).sum(axis=1) > 0, -1.0, 1.0)
    rng = np.random.default_rng(5)
    brow = way[np.argmin(np.abs(q[:, 2] - 19.0) + 1e3 * (q[:, 1] > 330.0))]  # on the forehead they rise steeply, on the cheeks they lie along the edge
    under, x, strands = 9.0, -4.0, []  # they begin that far below the hair
    while x < way[-1]:
        high = x < brow
        reach, run = (rng.uniform(5.0, 13.0), rng.uniform(1.0, 4.0)) if high else (rng.uniform(1.0, 7.0), rng.uniform(9.0, 17.0))
        strands.append((x + run, reach + under, -run, rng.uniform(0.6, 1.2), rng.uniform(0.6, 1.0)))
        x += rng.uniform(1.2, 2.6) if high else rng.uniform(1.8, 4.2)
    light = strands[2::3]
    return wisps(at, far + under, [q for q in strands if q not in light]), wisps(at, far + under, light), smooth(7.0, -2.0, far)


ELBOW_FUR = (  # outline of the dark fur on the skin from which the tuft of the elbow grows, with three strands that reach into the coat
    (476.2, 484.0), (476.8, 490.0), (478.0, 495.5), (479.6, 499.6), (478.2, 500.8), (475.4, 498.2), (472.2, 495.0), (474.0, 499.6), (476.2, 503.6), (476.6, 506.0),
    (474.0, 506.0), (471.0, 505.0), (473.0, 507.4), (474.8, 509.6), (472.8, 509.4), (470.8, 508.4), (472.4, 511.0), (473.4, 514.0), (473.4, 522.0), (473.2, 532.0),
    (475.0, 536.0), (484.0, 530.0), (486.0, 506.0), (482.0, 489.0),
)


def below_mane(t, px, pos, nrm, leg):
    """How dark the coat is under the mane for texels of trunk and forelegs: gaps between its tips show hair instead of pale
    skin. On the withers strands reach a little beyond them, elsewhere they end below the hair."""
    places = 61
    way = np.array([curve(np.array(row, float), np.linspace(0.0, 1.0, 25)) for row in HOOD])
    grid = np.array([curve(way[:, j], np.linspace(0.0, 1.0, places)) for j in range(25)])  # (share of the way down, place, 3)
    flat, n = np.array([t.at(sx, sy, max(w, 0.0)) for sx, sy, w in grid.reshape(-1, 3)]), 25 * places
    quads = [(j * places + i, j * places + i + 1, (j + 1) * places + i + 1, (j + 1) * places + i) for j in range(24) for i in range(places - 1)]
    hood = BVHTree.FromPolygons([Vector(q) for q in np.concatenate([flat, flat * (-1, 1, 1)])], quads + [tuple(v + n for v in f) for f in quads])
    skin = BVHTree.FromPolygons([Vector(q) for q in t.co], [tuple(f) for f in t.faces])
    def fringe(j, a, b, rng, *reach):
        """Strands from row `j` of the hood, between its places `a` and `b`, out over the coat."""
        rim = t.pixel(np.array([skin.find_nearest(Vector(q))[0] for q in flat[j * places + a : j * places + b]]))
        rim, fall = (curve(p, np.linspace(0.0, 1.0, 2 * (b - a) - 1)) for p in (rim, (grid[j] - grid[j - 3])[a:b]))
        at, off, _ = beside(px, rim)
        along = np.gradient(rim, axis=0)
        along /= np.linalg.norm(along, axis=1, keepdims=True)
        down = (fall * along).sum(axis=1)  # the way the hair leaves the rim
        lean = np.clip(down / np.maximum(np.linalg.norm(fall - down[:, None] * along, axis=1), 1e-6), -0.8, 0.8)
        way = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(rim, axis=0), axis=1))]
        strands = []
        for x in np.arange(-2.0, way[-1], 1.5):
            far = rng.uniform(*reach)
            strands.append((x, far, far * float(np.interp(x, way, lean)), rng.uniform(1.3, 2.0), 1.0))
        return wisps(at, np.linalg.norm(off, axis=1), strands)

    rng = np.random.default_rng(11)
    hem = np.random.default_rng(13).uniform(((0.5, 496.0), (0.5, 503.0)) * 15, ((2.4, 501.0), (2.4, 506.0)) * 15)  # points and gaps of uneven width and length
    tips = np.interp(px[:, 2], np.cumsum(hem[:, 0]), hem[:, 1])
    out = np.maximum(fringe(24, 0, 12, rng, 4.0, 9.0), smooth(26.0, 16.0, px[:, 2]) * (px[:, 0] > 478.0) * (px[:, 1] < 420.0) * smooth(0.5, -0.5, px[:, 0] - tips))  # up to the saddle
    out = np.maximum(out, fringe(19, 29, places, np.random.default_rng(12), 6.0, 14.0) * (px[:, 0] < 430.0)) * ~leg  # and on the breast
    lines = np.stack([curve(np.array(row, float), np.linspace(0.0, 1.0, 33)) for row in HOOD])  # strands follow the nearest lines of the hood
    place = np.zeros(len(px))
    for i in range(0, len(px), 20000):
        q = px[i : i + 20000]
        gap = ((q * q).sum(1)[:, None, None] + (lines * lines).sum(2)[None] - 2.0 * np.einsum("ij,abj->iab", q, lines)).min(axis=2)
        pull = 1.0 / (np.maximum(gap, 0.0) + 4.0) ** 1.5
        place[i : i + 20000] = pull @ np.arange(len(HOOD)) / pull.sum(axis=1)
    ends, tones = rng.uniform(0.72, 0.99, 200), rng.uniform(0.0, 1.0, 260)
    for i in np.flatnonzero((px[:, 1] < 520.0) & (out < 1.0)):
        hit = hood.ray_cast(Vector(pos[i]), Vector(nrm[i] + (0.0, 0.0, 0.25)), 0.32)
        if hit[0] is None:
            continue
        j, n = divmod(hit[2] % len(quads), places - 1)
        a, c = flat[quads[j * (places - 1) + n][0]], flat[quads[j * (places - 1) + n][3]]
        down = (j + np.clip((np.array((abs(hit[0][0]), *hit[0][1:])) - a) @ (c - a) / ((c - a) @ (c - a)), 0, 1)) / 24.0
        end = np.interp(place[i] * 16.0, np.arange(200), ends) if leg[i] or n >= 12 else 1.1  # on the withers down to the strands
        if not leg[i]:  # the strands on the breast
            end += (0.80 - end) * float(smooth(4.7, 5.0, place[i]))
        out[i] = max(out[i], min(1.0, 8.0 * down) * float(smooth(0.03, -0.03, down - end)))
    out[(px[:, 0] > 430.0) & (px[:, 1] > np.interp(px[:, 0], (430.0, 438.0, 450.0, 462.0), (454.5, 450.5, 444.5, 437.0)))] = 0.0  # none below the breast strap
    return out * (0.95 + 0.05 * np.interp(place * 22.0, np.arange(260), tones)) * np.where(leg, smooth(508.0, 480.0, px[:, 1]), 1.0)


def paint(t, uv, part, body_path, ilm_path):
    """Writes both pictures of the coat."""
    keep = np.array([i for i, p in enumerate(part) if p not in OWN])
    faces, names, k = np.array(t.faces)[keep], np.array(part)[keep], t.k
    tx = gc.Texels(uv[keep])
    co = np.array(t.co)
    px = tx.lerp(t.pixel(co)[faces])
    sx, sy, w = px.T
    every, nv = np.array(t.faces), np.zeros_like(co)
    p = co[every]
    fn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    for j in range(3):
        np.add.at(nv, every[:, j], fn)
    nv[np.abs(co[:, 0]) < 1e-9, 0] = 0.0
    nv /= np.linalg.norm(nv, axis=1, keepdims=True) + 1e-12
    pos, nrm = tx.lerp(co[faces]), tx.lerp(nv[faces])
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-12
    region = names[tx.f]
    is_head, is_trunk, is_tail = region == "head", region == "trunk", region == "tail"
    leg = np.isin(region, ("leg_f", "leg_r"))
    body = is_trunk | is_tail | leg

    out, inner = np.abs(nrm[:, 0]), nrm[:, 0] < 0
    side = smooth(0.28, 0.58, out)
    ahead, behind = smooth(0.42, 0.72, nrm[:, 1]), smooth(0.42, 0.72, -nrm[:, 1])
    seen_side, seen_front = smooth(0.40, 0.66, out) * (nrm[:, 0] > 0), smooth(0.14, 0.40, nrm[:, 1])  # of the face

    def views(tables, sharp):
        coat, face = tables
        a = coat["side"].at(sx, sy) * (smooth(0.44, 0.70, out) if sharp else side) * np.where(inner & leg, 0.6, 1.0)
        a = np.maximum(a, coat["front"].at(np.abs(w), sy) * ahead * (sx < 480))
        a = np.maximum(a, coat["back"].at(np.abs(w), sy) * behind * (sx > 560)) * body
        return np.maximum(a, np.maximum(face["side"].at(sx, sy) * seen_side, face["front"].at(np.abs(w), sy) * seen_front) * is_head)

    ink = views((draw(INK, True), draw(FACE_INK, True)), True)
    shade = views((draw(SHADE), draw(FACE_SHADE)), False)
    light = views((draw(LIGHT), draw(FACE_LIGHT)), False)
    near = (is_head & (sx > 340.0)) | (is_trunk & (sx < 400.0))
    strands, bright, under = hairline(px[near])
    hidden = np.zeros_like(sx)
    front = is_trunk & (sx < 506.0) | (region == "leg_f") & (sy < 528.0)
    hidden[front] = below_mane(t, px[front], pos[front], nrm[front], leg[front])
    tuft = Canvas(*SIDE)
    tuft.area(1.0, 0.4, *ELBOW_FUR)
    hidden = np.maximum(hidden, 0.75 * tuft.at(sx, sy) * (is_trunk | leg) * smooth(-0.55, -0.2, nrm[:, 0]) * (w > 28.0))
    ink[near], light[near], shade[near] = np.maximum(ink[near], 0.80 * strands), np.maximum(light[near], 0.85 * bright), np.maximum(shade[near], 0.45 * under)

    # inner sides of the legs, groin and the skin between the thighs are one flat tone darker, as on the sheet
    groin = is_trunk * smooth(596.0, 606.0, sx) * smooth(34.0, 22.0, np.abs(w)) * smooth(0.10, 0.35, -nrm[:, 2])
    within = np.maximum(smooth(0.02, -0.34, nrm[:, 0]) * (leg | (is_trunk & (sx > 600))), groin) * smooth(618.0, 600.0, sy)

    # toes: lines, claws and their pale colour
    claw, above = np.zeros_like(sx), np.where(leg, 40.0, 400.0)
    for name, foot in (("leg_f", "front"), ("leg_r", "rear")):
        low = (region == name) & (sy > gl.GROUND - 34.0)
        a, b, c = toes(t, foot, px[low])
        ink[low], claw[low], above[low] = np.maximum(ink[low], a), b, c
    above = np.where(leg & (above >= 40.0), gl.GROUND - sy - 6.0, above)

    # lips, the line around the nose and the one below it, drawn along the edges of the model
    lip = np.full(len(sx), 9.0)
    lip[is_head] = gc.edge_distance(pos[is_head], co, [t.faces[i] for i in range(len(t.faces))], part, "head", "mouth") / k
    nose = np.full(len(sx), 9.0)
    nose[is_head] = gc.edge_distance(pos[is_head], co, t.faces, part, "head", "nose") / k
    wide = np.interp(sx, (322.0, 334.0, 344.0, 351.0), (0.95, 1.05, 1.5, 3.2))
    lips = smooth(1.0, 0.55, lip / wide) * is_head
    philtrum = Canvas(*FRONT)
    philtrum.line(2.3, 1.0, (0, 374), (0, 378), (0, 383), (0, 388))
    black = np.maximum.reduce([lips, 0.95 * smooth(1.35, 0.75, nose) * is_head, philtrum.at(np.abs(w), sy) * is_head * smooth(0.3, 0.6, nrm[:, 1])])

    # skin around the eye: pale, with a dark edge at the lids
    ex, ey = t.head.look["at"]
    rim = np.array(t.head.look["rim"])
    around = lambda grow, low: [(ex + x * grow, ey + y * grow + (low if y > 0 else 0.0)) for x, y in rim]
    pale, dark_lid = Canvas(*SIDE), Canvas(*SIDE)
    pale.area(1.0, 0.7, *around(1.34, 1.6))
    dark_lid.area(1.0, 0.3, *around(1.07, 0.0))
    dark_lid.line(1.6, 1.0, (ex + rim[0][0] + 1.2, ey + rim[0][1] - 1.2), (ex + rim[0][0] - 1.0, ey + rim[0][1] + 1.6), (ex + rim[0][0] - 1.6, ey + rim[0][1] + 4.0))
    pale, dark_lid = pale.at(sx, sy) * is_head * (out > 0.2), dark_lid.at(sx, sy) * is_head * (out > 0.2)
    black = np.maximum(black, dark_lid)

    # whiskers grow from four rows of dots
    dots = np.zeros_like(sx)
    turn = smooth(0.40, 0.62, out)
    for j, (row, w0, w1, x0, x1) in enumerate(WHISKERS):
        for along, first, last, seen, sag in ((np.abs(w), w0, w1, 1.0 - turn, 0.0), (sx, x0, x1, turn, 0.0)):
            step = (along - first) / 2.9 + 0.3 * j
            dash = np.abs(step - np.round(step)) * 2.9
            dots = np.maximum(dots, seen * smooth(1.05, 0.55, dash) * smooth(0.55, 0.22, np.abs(sy - row)) * (along > first - 1) * (along < last + 1))
    ink = np.maximum(ink, 0.60 * dots * is_head * (nrm[:, 0] > 0.0))

    # ears: dark cup, brown back, light hair along the front edge
    hollow = np.zeros_like(sx)
    cup, back = region == "ear_in", region == "ear"
    gap = gc.edge_distance(pos[cup], co, t.faces, part, "ear", "ear_in") / k
    along = np.linalg.norm(pos[cup] - co[t.ear_tip], axis=1) / k
    fringe = 0.9 * np.abs(np.sin(0.75 * along + 0.4)) + 0.6 * np.abs(np.sin(1.9 * along))
    hollow[cup] = smooth(0.8, 2.6, gap - fringe)
    ears = hollow.copy()
    ears[cup] *= 0.50 + 0.50 * smooth(3.5, 8.0, gap)

    muzzle = field(MUZZLE, 1.3)
    cream = field(CREAM, 1.8)
    heel = field(HEEL, 0.5)
    mouth = np.maximum(muzzle["side"].at(sx, sy) * smooth(0.30, 0.55, out), muzzle["front"].at(np.abs(w), sy) * smooth(0.62, 0.42, out)) * is_head
    mouth = np.maximum(mouth, is_head * smooth(386.0, 392.0, sy) * smooth(350.0, 345.0, sx))
    belly = smooth(0.45, 0.70, -nrm[:, 2]) * is_trunk * smooth(470.0, 486.0, sy) * smooth(608.0, 596.0, sx)
    for name, reach in (("leg_f", 16.0), ("leg_r", 10.0)):  # it fades out before the legs begin
        belly[is_trunk] *= smooth(0.5, reach, gc.edge_distance(pos[is_trunk], co, t.faces, part, "trunk", name) / k)
    belly = np.maximum(belly, cream["side"].at(sx, sy) * np.maximum(is_trunk, leg * smooth(513.0, 490.0, sy)) * smooth(-0.35, -0.05, nrm[:, 0]))
    bare = np.maximum(heel["side"].at(sx, sy) * smooth(0.3, 0.6, out), heel["back"].at(np.abs(w), sy) * behind) * (region == "leg_r")

    cut = 0.7184  # 1 - 0.88 x default stocking height
    socks = np.clip(cut - np.where(np.abs(above) < 2.4, above / 2.4 * 0.034, np.sign(above) * (0.034 + (np.abs(above) - 2.4) * 0.0045)), 0.02, 1.0) * leg * (1.0 - smooth(0.2, 0.6, bare))

    sole = region == "sole"
    pad = np.zeros_like(sx)
    pad[sole] = pads(px[sole])
    muzzle_w = np.maximum(0.96 * mouth, 0.80 * pale) * (1.0 - black)
    trim = np.maximum.reduce([0.94 * hidden, 0.26 * ink * body, 0.50 * ink * is_head, 0.80 * ears, 0.34 * back, 0.42 * bare, (0.34 + 0.52 * pad) * sole, 0.85 * claw, smooth(0.0, 0.25, black), np.where(region == "pit", 1.0, 0.0)])
    muzzle_w, belly = muzzle_w * (1.0 - 0.6 * dots), belly * (1.0 - black)
    socks = socks * (1.0 - smooth(0.2, 0.7, claw))

    verts, polys = [], []
    for sgn in (1, -1):
        at = len(verts)
        verts += [q * (sgn, 1, 1) for q in co]
        polys += [tuple(at + v for v in f) for f in t.faces]
    ao = gc.occlusion(tx, pos, nrm, (verts, polys), 0.45)
    ao = np.minimum(np.clip(0.12 + 1.02 * ao, 0.12, 1.0), 1.0 - 0.80 * within)
    ao = np.minimum(ao, 1.0 - 0.55 * shade)
    ao = np.minimum(ao, 1.0 - (leg & (sy > 596.0)) * 0.85 * ink)
    ao = np.where(cup, np.minimum(ao, 1.0 - 0.6 * ears), ao)
    ao = np.minimum(ao, 1.0 - np.maximum(smooth(0.35, 0.80, black), region == "pit"))  # 0 is drawn in black, see `drawn_black` in anime_toon_uber.gdshader
    klass = np.where(muzzle_w > 0.5, 25 / 255, 56 / 255)
    lines = np.clip(np.maximum(ink, claw), 0, 1)
    dark = np.clip(np.maximum.reduce([lines, shade, 0.5 * bare]), 0, 1)
    write_png(body_path, tx.picture([belly, muzzle_w, socks, trim]))
    write_png(ilm_path, tx.picture([ao, 0.502 + 0.36 * light * (1 - lines), klass, dark]))


# --------------------------------------------------------------------------------------------------
# Nose, mouth and teeth: one picture in their own colours
# --------------------------------------------------------------------------------------------------

NOSE, TEETH, UPPER, LOWER = (0.03, 0.33, 0.52, 0.97), (0.03, 0.33, 0.04, 0.40), (0.38, 0.66, 0.03, 0.97), (0.70, 0.98, 0.03, 0.97)  # u0, u1, v0, v1
NOSE_BOX = (0.0, 15.0, 361.0, 379.0)  # window of the front view: half widths and rows


def accent_uv(t):
    """Places of the vertices of nose, mouth and teeth in the picture of the accents, by the name of the part."""
    place, base = {}, t.head_base
    spot = lambda box, x, y: (box[0] + (box[1] - box[0]) * x, box[2] + (box[3] - box[2]) * y)
    px = t.pixel(np.array(t.co))
    for v, tag in enumerate(t.tag):
        if tag == "nose":
            w0, w1, y0, y1 = NOSE_BOX
            place.setdefault(v, {})["nose"] = spot(NOSE, (px[v][2] - w0) / (w1 - w0), 1.0 - (px[v][1] - y0) / (y1 - y0))
    for box, (edge, gums, middle, end) in ((UPPER, t.head.jaws["up"]), (LOWER, t.head.jaws["low"])):
        for x, row in ((0.0, edge), (0.36, gums), (1.0, middle)):
            for i, v in enumerate(row):
                place.setdefault(base + v, {}).setdefault("mouth", spot(box, x, 0.08 + 0.92 * i / (len(edge) - 1)))
        place.setdefault(base + end, {})["mouth"] = spot(UPPER, 0.6, 0.0)
    for ring, tip in t.head.fangs:
        for i, v in enumerate(ring):
            place.setdefault(base + v, {})["teeth"] = spot(TEETH, i / 3.0, 0.0)
        place.setdefault(base + tip, {})["teeth"] = spot(TEETH, 0.5, 1.0)
    return place


LEATHER, SHINE = (0.62, 0.43, 0.41), (0.80, 0.63, 0.59)  # the two accent colours in mount_lion.tres


def paint_accents(detail_path, mask_path, size=1024):
    """Nose, mouth and teeth. In the stables the accent colours paint the nose, its leather and the shine in its middle: the
    mask says where, and there the picture is divided by the lion's own two colours, so that with them he looks as drawn here."""
    v, u = (np.mgrid[0:size, 0:size] + 0.5) / size
    v, img = 1.0 - v, np.ones((size, size, 3))
    col = lambda *c: np.array(c, float)
    mix = lambda a, b, s: a * (1.0 - s[..., None]) + b * s[..., None]
    grow = 0.02

    def window(box):
        x, y = (u - box[0]) / (box[1] - box[0]), (v - box[2]) / (box[3] - box[2])
        return x, y, (u > box[0] - grow) & (u < box[1] + grow) & (v > box[2] - grow) & (v < box[3] + grow)

    # nose: brown leather with a dark upper edge, black crescents around the nostrils and a rose middle with a groove
    x, y, on = window(NOSE)
    w, row = NOSE_BOX[0] + (NOSE_BOX[1] - NOSE_BOX[0]) * x, NOSE_BOX[2] + (NOSE_BOX[3] - NOSE_BOX[2]) * (1.0 - y)
    c = mix(col(0.50, 0.35, 0.31), col(*LEATHER), smooth(368.6, 371.0, row))
    shine = smooth(3.4, 0.6, np.hypot(w - 1.8, 1.3 * (row - 371.6)))
    mask = np.round(255.0 * np.stack([on * (1.0 - 0.5 * shine), on * 0.5 * shine, 0.0 * on], 2)) / 255.0
    c = mix(c, col(0.72, 0.54, 0.51), shine)
    c = mix(c, col(0.42, 0.26, 0.25), smooth(373.4, 376.6, row))
    wing = np.interp(row, (368.0, 369.0, 370.0, 371.0, 372.5, 374.0, 375.5, 377.5), (16.0, 10.0, 7.6, 6.0, 4.9, 4.0, 2.9, 1.2))
    dark = np.maximum(smooth(-0.4, 0.5, w - wing), smooth(367.3, 366.7, row))
    dark = np.maximum(dark, 0.70 * smooth(0.6, 0.2, w) * smooth(371.0, 374.0, row))
    c = mix(c, col(0.20, 0.11, 0.10), dark)
    img[on] = c[on]

    def teeth(c, x, y, x0, x1):
        """Small teeth on the gums between `x0` (their tips) and `x1`: three in front of the fang and three behind it on each side."""
        for y0, y1, n in ((0.27, 0.56, 3), (0.80, 1.0, 3)):
            along = (y - y0) / (y1 - y0) * n
            gap = np.abs(along - np.floor(along) - 0.5) * 2.0  # 0 in the middle of a tooth, 1 between two
            on = smooth(1.0, 0.86, gap) * (along > 0) * (along < n)
            on = on * smooth(x0 + 0.05 * gap ** 3 - 0.012, x0 + 0.05 * gap ** 3 + 0.012, x) * smooth(x1 + 0.012, x1 - 0.012, x)
            c = mix(c, mix(col(0.99, 0.96, 0.90), col(0.86, 0.74, 0.62), smooth(x0 + 0.4 * (x1 - x0), x1, x)), on)
        return c

    # mouth: black edge of the lips, gums, palate with folds, tongue with a groove
    x, y, on = window(UPPER)
    x, y = np.clip(x, 0.0, 1.0), np.clip(y, 0.0, 1.0)
    c = mix(col(0.24, 0.12, 0.12), col(0.80, 0.42, 0.44), smooth(0.10, 0.26, x))
    c = mix(c, col(0.72, 0.38, 0.40), smooth(0.36, 0.55, x) * (0.75 + 0.25 * np.sin(y * 46.0)))
    c = teeth(c, x, y, 0.13, 0.30)
    c = mix(c, col(0.26, 0.09, 0.11), smooth(0.55, 0.05, y))
    img[on] = c[on]
    x, y, on = window(LOWER)
    x, y = np.clip(x, 0.0, 1.0), np.clip(y, 0.0, 1.0)
    c = mix(col(0.24, 0.12, 0.12), col(0.80, 0.42, 0.44), smooth(0.10, 0.26, x))
    c = mix(c, col(0.42, 0.17, 0.19), smooth(0.36, 0.44, x) * smooth(0.60, 0.50, x))
    c = mix(c, col(0.93, 0.58, 0.58), smooth(0.48, 0.60, x) * smooth(0.98, 0.90, y))
    c = mix(c, col(0.74, 0.38, 0.40), 0.7 * smooth(0.93, 0.99, x))
    c = teeth(c, x, y, 0.13, 0.30)
    c = mix(c, col(0.26, 0.09, 0.11), smooth(0.45, 0.02, y))
    img[on] = c[on]
    x, y, on = window(TEETH)
    c = mix(col(0.86, 0.72, 0.58), col(0.99, 0.96, 0.90), smooth(0.05, 0.40, y))
    img[on] = c[on]
    linear = lambda s: np.where(s > 0.04045, ((s + 0.055) / 1.055) ** 2.4, s / 12.92)
    img = linear(np.clip(img, 0, 1)) / (1.0 - mask.sum(2, keepdims=True) + mask[..., :1] * linear(col(*LEATHER)) + mask[..., 1:2] * linear(col(*SHINE)))
    img = np.where(img > 0.0031308, 1.055 * np.maximum(img, 1e-9) ** (1 / 2.4) - 0.055, 12.92 * img)
    write_png(detail_path, (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8))
    write_png(mask_path, (mask * 255 + 0.5).astype(np.uint8))
