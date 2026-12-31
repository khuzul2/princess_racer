"""Pegasus after the approved line-up sheet and Alessandro's wing picture."""
import functools
import numpy as np
from .. import equine, feathers
from ..flight import STROKE
import ground_loft as gl
import ground_tack as gk
import ground_tack_paint as gp
from ground_hair import HairMesh
from ground_styles import LEFT, RIGHT
from ..uvpaint import smoothstep

ID = 'mount_pegasus'
# eye of the line-up picture: a large round iris that the upper lid cuts and the lower one touches
gl.EYES['pegasus'] = dict(
    at=(349.7, 292.4), iris=(4.9, 5.1),
    rim=((-8.0, 5.9), (-6.9, 1.0), (-4.9, -3.4), (-1.3, -5.4), (2.7, -5.3), (6.0, -3.9), (9.4, -2.9), (6.4, .8), (3.6, 3.7), (-.3, 5.1), (-3.6, 5.2), (-6.0, 5.0)),
    lid=((-6.2, 4.2), (-5.5, .9), (-3.9, -1.9), (-1.1, -3.6), (2.2, -3.6), (4.9, -2.4), (6.4, -1.3), (5.5, .9), (3.2, 3.2), (-.2, 4.7), (-3.4, 4.8), (-5.4, 4.5)),
    lashes=(((6.8, -3.6), (12.0, -5.2)),))
BODY = dict(sheet=6, k=.00506, saddle=(537.0, .100), ground=667.0, eye=(350.0, 292.0), head=dict(scale=1.075), lids='pegasus',
            ear=dict(base=(366.0, 259, 19.0), tip=(354.5, 223.5, 24.0), width=8.8, depth=6.4, bend=1.4, face=(.40, .91, .05), sink=5.0))
ANCHOR = np.array([0, .100, 1.5686])

# the arm of the wing in columns from the shoulder to the hand: place, front edge (forward, and how much further out), direction of
# the coverts, their length behind the arm, thickness above and below. The front edge runs in an S over elbow and wrist.
PANEL = list(zip(*(
    (-.080, -.040, .010, .075, .160, .275, .400, .530, .660, .780, .880, .975, 1.060, 1.140, 1.205, 1.245, 1.275),
    (-.080, -.040, .010, .075, .165, .290, .423, .565, .704, .825, .920, 1.015, 1.095, 1.172, 1.236, 1.275, 1.305),
    (.130, .118, .108, .106, .110, .108, .099, .090, .094, .112, .130, .142, .141, .127, .104, .087, .072),
    (90, 90, 91, 94, 96, 95.5, 94, 92.5, 91.2, 89, 87, 83, 74, 57, 35, 20, 8.5),
    (.142, .128, .118, .120, .136, .158, .184, .207, .223, .228, .228, .228, .232, .246, .274, .310, .375),
    (.098, .088, .074, .064, .058, .055, .051, .048, .045, .043, .040, .037, .033, .027, .020, .014, .009),
    (.102, .092, .076, .060, .050, .043, .037, .033, .030, .028, .027, .025, .023, .019, .015, .011, .007),
    (0,) * 16 + (.031,))))
WING = feathers.Wing(
    ANCHOR + [.235, .415, -.045], 46, S=(0, 0), E=(.56, -.20), W=(1.04, .05), H=(1.27, .040), panel=PANEL,
    flight=[('primary', s, a, l, w) for s, a, l, w in (
                (1.285, 6, .92, .108), (1.262, 14.5, 1.01, .114), (1.238, 23, 1.04, .118), (1.213, 31.5, 1.02, .120), (1.187, 40, .975, .122), (1.160, 49, .925, .124), (1.131, 58, .875, .126), (1.100, 67, .83, .128))]
         + [('secondary', s, a, l, .138) for s, a, l in (
                (1.045, 74.5, .785), (.976, 79.5, .755), (.908, 83.5, .732), (.840, 86.5, .710), (.772, 89, .688), (.704, 91, .664), (.636, 93, .634), (.568, 94.5, .598))]
         + [('tertial', s, a, l, w) for s, a, l, w in ((.495, 96, .550, .134), (.420, 98, .485, .128), (.346, 100, .405, .118), (.274, 102, .325, .102))],
    roll=(2.5, 4.0), slim=99, sweep=(12, 5, 5), thumb=((1.105, 1, .235, .060, .056), (1.085, -2, .160, .052, .046)), cuff=(-.02, .14, 3), arch=(.040, .70, .026, .90), nose=((-.05, .046), (.06, .036), (.30, .027), (.60, .022), (1.0, .019), (1.21, .011), (1.27, .005)), end=.006,
    shapes=(feathers.LANCE, feathers.BROAD))


HARNESS = dict(
    seat=gk.HORNED, stirrup=(.352, -.62), rosette=(374.5, 278.5, 4.6), bit=(336.4, 342.0, 6.2),
    horn=((505.4, 353.0, 8.4, 8.6, 0), (504.4, 347.6, 4.2, 4.3, 0), (503.4, 342.6, 2.9, 3.0, .3), (502.4, 339.4, 5.6, 5.4, .9), (501.9, 336.8, 7.8, 7.2, 1.5), (501.6, 334.6, 6.0, 5.6, 1.2)),      # a post with a rounded cap that leans to the front
    hips=dict(axis=622, half=5.4, line=((57, 400), (90, 407), (130, 414.5), (160, 419), (180, 420)), drops=(92, 122)),
    # the large plate of the line-up picture, its edges as (degrees from the front, height on sheet 6), and the two straps that hold it
    plate=dict(top=((0, 419.5), (20, 416.5), (45, 407), (66, 398), (84, 401.5)), low=((0, 473), (15, 461.5), (31, 449), (48, 438.5), (66, 431.5), (84, 417)),
               straps=((((496, 376), (483, 384.5), (473, 390), (460, 396.5)), (74, 407), 3.4), (((489, 414), (480, 415.5), (468, 417), (455, 419)), (74, 420), 3.2))),
    chest=('leather', 468),
    brow=('flank', (374.5, 278.5), (364, 270.5), (354, 268), (345.5, 269.5), 'middle', (339.5, 274)), jewel=(274.5, 'vee'), nose_band='leather',
    crown=('flank', (374.5, 278), (377, 268), (379.5, 259), 'top', (380.5,)),
    cheek=('flank', (374, 280), (370.5, 291), (361.5, 306), (351.5, 321), (342, 335.5)),
    throat=('flank', (375.5, 281), (379.5, 297), (381, 314), (379.5, 329), 'low', (377,)),
    nose=('middle', (315.5, 316.5), 'flank', (325, 320.5), (334, 327), (341.5, 334.5)))


# ---------------------------------------------------------------- mane, forelock and tail
# As on the ground mounts: lines of locks in pixels of sheet 6. The mane falls in waves to the shoulder, on both sides; nothing hangs over the
# root of the wing (451, 356).
MANE = (
    ('under', 8.6, ((394, 278), (401, 293), (404, 311), (404, 329), (403.5, 346), (406, 360), (412, 370)), dict(flick=5, both=dict(rings=7))),
    ('under', 9.4, ((414, 290), (422, 305), (425, 321), (425, 336), (427, 349), (432, 358)), dict(flick=4, both=dict(rings=7))),
    ('under', 7.6, ((436, 304), (443, 316), (446, 327), (450, 336), (456, 341)), dict(flick=2, both=dict(rings=6))),
    ('over', 9.0, ((371, 254), (383, 252.5), (391, 262), (394.5, 277), (394, 294), (391, 311), (388, 327), (388, 341), (391, 352)), dict(both=dict(cross=1.0, root=.80, tile=0, near=3.0, dome=.60))),
    ('over', 13.6, ((385, 249), (399, 255), (410, 268), (416, 285), (417, 303), (415.5, 320), (415, 335), (418, 348), (425, 357)), dict(flick=5)),
    ('over', 14.4, ((401, 253.5), (416, 261.5), (427, 275), (433, 291), (434.5, 307), (434.5, 321), (437, 333), (444, 341), (453, 343)), dict(flick=4)),
    ('over', 13.0, ((417, 259), (432, 269), (443, 282.5), (449, 297), (451.5, 310), (455, 321.5), (462, 330), (471, 333)), dict(flick=3)),
    ('over', 11.0, ((431, 268.5), (445.5, 279.5), (456, 292.5), (462.5, 305), (468, 316), (475.5, 323.5), (484, 326)), dict(flick=2)),
    ('over', 8.6, ((446, 281.5), (458.5, 292.5), (468, 304), (476, 314), (485, 320.5), (494, 322.5)), dict(flick=2)),
)
CREST = (                                    # locks that lie on the crest over the roots of both sides and of the forelock, and flow back
    (((353, 247.5, 0), (363, 244.5, 0), (376, 244.5, 0), (390, 247, 1), (404, 252, 2), (419, 258.5, 3), (433, 268, 5)), 9.6),
    (((390, 247.5, -2), (404, 251.5, -3), (418, 257.5, -3.5), (433, 266.5, -4.5), (448, 277.5, -6), (463, 290.5, -9)), 9.4),
    (((422, 261, 1), (436, 269.5, 1.5), (449, 280, 2.5), (461, 292.5, 3), (471, 305, 3), (480, 318, 2)), 7.6),
)
STRAYS = (                                   # two locks along the crest flick back, as in the picture
    (7.6, ((398, 251, 1), (413, 256, 3), (428, 264, 5.5), (441, 273.5, 8), (452, 281, 10.5), (463, 285, 12.5), (474, 284.5, 14)), 1),
    (7.2, ((426, 263, -1), (440, 274, -3), (452, 286, -5.5), (463, 296, -8.5), (474, 302.5, -11.5), (485, 304, -14), (495, 301, -16)), 3),
)
FORELOCK = (                                 # it falls over the forehead to the brow plate; the outer locks frame the eyes and swing out at the tip
    (8.6, ((364, 246.5, -4), (357, 247, -9.5), (350, 251.5, -15.5), (344.5, 259, -20.5), (341, 268, -23.5), (339.5, 278, -25.5), (341, 287, -28.5), (343, 294, -34)), 0, -.25),
    (8.6, ((364, 246.5, 4), (357, 247, 9.5), (350, 251.5, 15.5), (344.5, 259, 20.5), (341, 268, 23.5), (339.5, 278, 25.5), (341, 286, 28.5), (344, 291.5, 34.5)), 1, .25),
    (8.8, ((364, 246, -2), (355.5, 246, -5), (347, 251, -8.5), (340.5, 259.5, -11), (336, 269, -11.5), (332.5, 279, -9.5), (329.5, 288, -5.5)), 2, -.1),
    (8.8, ((364, 246, 2), (355.5, 246, 5), (347, 251, 9), (341, 259, 12.5), (337, 267.5, 14.5), (334, 276, 14.5), (331.5, 283, 12)), 3, .1),
    (8.2, ((364.5, 245.5, 1), (356, 244.5, 1.5), (347, 249, 1), (340, 257, -.5), (335, 266.5, -2.5), (331.5, 275.5, -3)), 4, 0.0),
    (9.4, ((398, 259, 0), (385, 252, 0), (372, 248, 0), (361, 247, 0), (351, 250.5, 0)), 4, 0.0, dict(cup=.5)),
)
CHAINS = (((390, 250), (405, 270), (412, 292), (415, 310), (411, 326)), ((421, 262), (436, 283), (441, 302), (441, 318), (436, 332)), ((447, 283), (459, 300), (466, 313), (472, 321)))
TAIL = ((646, 389), (672, 380), (693, 383), (709, 394), (718, 411), (720, 432), (716, 454), (710, 475), (706, 496), (707, 516), (714, 536))
LOCKS = (                                    # one S from the dock to the ends, which curl outwards
    (17.5, ((641, 386, 0), (669, 375, 1), (693, 374, 2), (714, 383, 3), (729, 401, 4), (736, 424, 4), (734, 449, 2), (727, 474, -1), (721, 499, -4), (721, 524, -5), (728, 548, -4), (741, 568, 0), (757, 580, 5))),
    (16.0, ((641, 387.5, -1), (667, 377.5, -6), (691, 377, -12), (711, 386, -17), (724, 404, -20), (730, 427, -21), (728, 451, -21), (722, 475, -22), (717, 499, -24), (716, 523, -25), (721, 546, -23), (731, 566, -18), (744, 578, -12))),
    (16.0, ((641, 387.5, 1), (667, 377.5, 6), (690, 377.5, 12), (710, 387, 18), (722, 405, 22), (727, 428, 23), (724, 452, 22), (717, 476, 20), (711, 500, 19), (709, 524, 20), (713, 547, 22), (722, 565, 22), (735, 575, 19))),
    (11.0, ((647, 389, -3), (669, 381, -9), (691, 383, -16), (708, 394, -22), (719, 412, -26), (724, 434, -27), (722, 456, -27), (718, 477, -28), (718, 497, -31), (725, 513, -36), (737, 522, -42))),
    (11.0, ((647, 389, 3), (669, 381, 9), (690, 383, 16), (707, 394, 23), (718, 413, 28), (722, 435, 29), (720, 458, 29), (717, 479, 31), (720, 498, 35), (729, 511, 40), (741, 517, 45))),
    (13.0, ((649, 392, 3), (669, 388, 7), (685, 394, 12), (697, 407, 16), (702, 426, 17), (700, 448, 15), (694, 470, 12), (689, 492, 10), (689, 514, 11), (694, 535, 13), (699, 555, 13), (697, 573, 10))),
    (13.0, ((649, 392, -3), (669, 388, -7), (685, 394, -12), (697, 407, -16), (702, 426, -18), (700, 448, -18), (695, 470, -18), (690, 492, -19), (689, 514, -20), (693, 534, -19), (697, 552, -15), (695, 568, -10))),
    (12.0, ((650, 393, 0), (670, 392, 0), (684, 400, 0), (692, 413, 0), (695, 431, 0), (693, 453, -1), (687, 474, -3), (682, 494, -4), (681, 514, -4), (685, 532, -2), (689, 547, 1))),
)


def hair(c):
    mane, shape = HairMesh(), dict(belly=.40, power=1.6, blunt=1.15)
    chains = c.side_chains(CHAINS)
    c.cap(mane, 478, 366, ((366, 6), (376, 9), (388, 20), (410, 33), (440, 26), (462, 13), (478, .8)), crown=6.0, count=9, columns=5)
    over = dict(root=.98, dome=.55)              # broad roots that overlap, so that the crest is closed
    c.mane(mane, LEFT, MANE, rings=9, over=over, **shape)
    c.mane(mane, RIGHT, c.other(MANE, (0,), 425), rings=9, over=over, **shape)
    c.crown(mane, CREST)
    c.strays(mane, STRAYS)
    c.ridge(mane, ((451, 292, 1), (465, 308, 2), (476, 325, 1), (485, 340, 0), (491, 349, 0)), 6.6)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((360, 250, 0), (340, 262, 0), (328, 280, 0)))]))
    c.forelock(mane, FORELOCK, belly=.36, power=1.5, blunt=1.2, rings=9)
    c.tail(mane, chains, TAIL, (14.0, 15.0), LOCKS, look=dict(rings=11, belly=.45, power=1.3))
    return chains, {'mane': mane}


# ---------------------------------------------------------------- painting
WHITE, SHADE, GLOW = np.eye(3)               # the three colours of the wing
# white feathers need light, cool lines; the rows are long and narrow, so that they don't look like scales
FINE = dict(ink=(.70, .67, .76), shade=(.86, .85, .94), warm=.0, vary=.022, rim=.06, blend=(.10, .80))
_mix, _row = feathers.mix, lambda *a, **k: feathers.row(*a, **dict(FINE, **k))


def wing_look(under=.42, tip=.92, glow=(.90, .62)):
    """Painting of white wings. under: how white the lower side is at the root of its feathers; glow: colour of the points of primaries and
    secondaries."""
    low = lambda k: _mix(under + k, 1 - under - k)
    return {
        'coat': dict(mix=(.98, .02, 0), ends=(.02, .15)), 'sparse': (-.040, .16), 'young': (.52, .02, .36),
        'top': dict(ground=_mix(.44, .56), ground_tone=.90,
                    great=dict(base=_mix(.24, .76), tip=_mix(.88, .12), style=dict(FINE, tone=.93, root_dark=.12, dark=.62)),
                    rows=[_row(.735, .070, .270, _mix(.28, .72), _mix(.88, .12), .10, 0, tone=.93, dark=.62, root_dark=.12),
                          _row(.585, .060, .225, _mix(.32, .68), _mix(.88, .12), .18, .2, 3, tone=.93, dark=.60, root_dark=.12),
                          _row(.445, .051, .185, _mix(.36, .64), _mix(.90, .10), .28, .6, 7, tone=.94, dark=.56, shaft=.2, root_dark=.12),
                          _row(.320, .044, .150, _mix(.44, .56), _mix(.92, .08), .42, .3, 13, tone=.95, dark=.50, shaft=.10, splits=0, line=.0017, barbs=.012, root_dark=.10),
                          _row(.205, .038, .120, _mix(.56, .44), _mix(.94, .06), .60, .7, 20, tone=.96, dark=.42, shaft=0, splits=0, line=.0015, barbs=.008, root_dark=.08),
                          _row(.105, .033, .095, _mix(.72, .28), _mix(.97, .03), .80, .4, 28, tone=.97, dark=.32, shaft=0, splits=0, line=.0013, barbs=0, root_dark=.05)]),
        'low': dict(ground=low(.10), ground_tone=.94,
                    great=dict(base=low(0), tip=_mix(tip, 1 - tip), style=dict(FINE, tone=.96, root_dark=.08, dark=.46)),
                    rows=[_row(.710, .072, .270, low(.02), _mix(tip, 1 - tip), .12, 0, tone=.96, dark=.44, root_dark=.08),
                          _row(.545, .061, .220, low(.06), _mix(tip, 1 - tip), .26, .2, 3, tone=.96, dark=.40, root_dark=.08),
                          _row(.400, .051, .175, low(.12), _mix(tip, 1 - tip), .40, .6, 7, tone=.97, dark=.36, shaft=.2, root_dark=.07),
                          _row(.280, .043, .140, low(.20), _mix(.97, .03), .58, .3, 14, tone=.97, dark=.30, shaft=.10, splits=0, line=.0017, barbs=.012, root_dark=.06),
                          _row(.175, .037, .110, low(.30), _mix(1, 0), .78, .7, 22, tone=.98, dark=.24, shaft=0, splits=0, line=.0015, barbs=.008, root_dark=.05),
                          _row(.088, .032, .085, low(.42), _mix(1, 0), .90, .4, 30, tone=.99, dark=.18, shaft=0, splits=0, line=.0013, barbs=0, root_dark=.03)]),
        ('flight', 'primary', 0): dict(colours=[(.0, .45, .55, 0), (.38, .85, .15, 0), (.60, .97, 0, .03), (.78, .97 - .55 * glow[0], 0, .03 + .55 * glow[0]), (.92, 1 - glow[0], 0, glow[0])], tone=.97, splits=3, root=.08, ink=FINE['ink']),
        ('flight', 'primary', 1): dict(colours=[(.0, .35, .65, 0), (.38, .70, .30, 0), (.60, .88, .08, .04), (.78, .94 - .55 * glow[0], .02, .04 + .55 * glow[0]), (.92, 1 - glow[0], 0, glow[0])], tone=.96, splits=2, root=.08, ink=FINE['ink']),
        ('flight', 'secondary', 0): dict(colours=[(.0, .42, .58, 0), (.50, .74, .26, 0), (.74, .97, 0, .03), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.97, covered=.50, splits=2, root=.08, ink=FINE['ink']),
        ('flight', 'secondary', 1): dict(colours=[(.0, .34, .66, 0), (.50, .62, .38, 0), (.74, .90, .06, .04), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.96, covered=.50, splits=2, root=.08, ink=FINE['ink'])}


WING_LOOK = wing_look()
STRANDS = dict(tones=((.27, .44, .56), (.25, .42, .58), (.27, .44, .58), (.22, .34, .52)), light=.66, shade=.42, line=.62, soft=1.0, seed=61)
LOOK = dict(wings=WING_LOOK, strands=STRANDS,
            tack=dict(scroll=gp.SCROLL, pommel=((531.0, 343.0), (527.0, 350.0), (521.5, 357.5), (516.0, 364.5), (509.0, 371.0), (502.0, 376.0)), **{'pommel dye': 'metal'},
                      looks={'flaps': 'gilded flaps', 'seat': 'crowned seat', 'horn': 'gold horn'},
                      tones={n: .92 for n in ('girth top', 'girth', 'breast strap', 'chest', 'crown', 'throat', 'cheek', 'nose')}))


# ---------------------------------------------------------------- movement
MOVE = dict(
    pivot=(0, .10, 1.35), height=.95, fast_height=.86,
    # the arm stays above the knee of the princess and does not swing back into it on its way up; the hand pushes down
    beat=dict(STROKE, up=(38, 13, -17, 0, 24, 35), back=(4, -6, -14, 0, 14, 12), hand=(18, 12, -14, -26, -26, 2)),
    # at rest the wings rise out of the shoulder, up and back, broad sides outwards; saddle, girth and legs stay free (approved alicorn sheet)
    fold=dict(E=WING.o + [.300, -.305, .414], W=WING.o + [.448, -.315, .934], hand=(.22, -.62, .75), arm_n=(-.80, -.20, .50), fore_n=(-.92, -.30, .20), hand_n=(-.90, -.36, 0), bend=-8.0,
              fan=[(.315, .42, -.87, -.27), (.51, .40, -.90, -.18), (.70, .38, -.92, -.08), (.90, .35, -.935, .05), (1.05, .31, -.93, .20), (1.10, .29, -.91, .29), (1.17, .24, -.83, .50), (1.23, .20, -.71, .67), (1.285, .15, -.56, .81)],
              feather_n=None),
    # in the dive they lie back beside the princess, elbows out, feathers closed to a point
    stoop=dict(E=WING.o + [.392, -.359, .157], W=WING.o + [.387, -.889, .265], hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(.315, .16, -.985, .02), (.51, .08, -.99, .06), (.57, .02, -.99, .10), (.80, -.03, -.98, .16), (1.05, -.05, -.97, .22), (1.10, -.05, -.97, .23), (1.20, -.04, -.965, .25), (1.285, -.02, -.96, .27)],
               feather_n=(-.42, .20, .88)),
    rise_back=(-6, -2),
    tail_hangs=True, tail_slow=(46, 4, 3, 2, 0, 0, 0), tail_fast=(70, 4, 3, 2, 0, 0, 0), tail_wave=(8, 12), tail_idle=14.0,      # carried in an arch in the air
    front_slow=(32, -46, -72, -88), rear_slow=(2, -55, -28, -50), front_fast=(35, -67, -95, -110), rear_fast=(-28, -70, -66, -84),
    front_call=(30, -70, -80, -96), rear_call=(20, -40, -10, 10), jaw=16.0)


@functools.lru_cache(1)
def horse():
    return equine.Horse(ID, BODY, WING, HARNESS, fetlock_wings=True)


def skeleton():
    return horse().skeleton(horse().comb(hair)[0])


def make(res, maps):
    return horse().make(hair, res, maps, LOOK)


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
