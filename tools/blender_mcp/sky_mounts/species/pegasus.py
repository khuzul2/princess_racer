"""Pegasus after the approved line-up sheet and Alessandro's wing picture."""
import functools
import numpy as np
from .. import equine, feathers
from ..flight import STROKE
import ground_tack as gk
import ground_tack_paint as gp
from ground_hair import HairMesh
from ground_styles import LEFT, RIGHT
from ..uvpaint import smoothstep

ID = 'mount_pegasus'
BODY = dict(sheet=6, k=.00506, saddle=(537.0, .100), ground=667.0, eye=(350.0, 292.0), head=dict(scale=1.075), lids='horse',
            ear=dict(base=(366.0, 259, 17.0), tip=(354.0, 227, 22.0), width=8.0, depth=6.2, bend=1.2))
ANCHOR = np.array([0, .100, 1.5686])

# the arm of the wing in columns from the shoulder to the hand: place, front edge (forward, and how much further out), direction of
# the coverts, their length behind the arm, thickness above and below. The front edge runs in an S over elbow and wrist.
PANEL = list(zip(*(
    (-.050, .010, .075, .150, .270, .400, .530, .660, .780, .880, .975, 1.060, 1.140, 1.212, 1.272),
    (-.050, .012, .080, .160, .287, .423, .565, .704, .825, .920, 1.015, 1.095, 1.172, 1.242, 1.300),
    (.026, .058, .085, .095, .090, .075, .060, .064, .092, .120, .140, .138, .112, .068, .024),
    (100, 99, 97, 96, 95, 94, 92.5, 91.2, 89, 87, 83, 74, 57, 33, 9),
    (.020, .030, .043, .064, .108, .160, .204, .223, .228, .228, .226, .222, .216, .208, .200),
    (.030, .046, .057, .058, .055, .051, .048, .045, .043, .040, .037, .033, .027, .019, .009),
    (.030, .044, .050, .049, .043, .037, .033, .030, .028, .027, .025, .023, .019, .014, .007),
    (0,) * 14 + (.037,))))
WING = feathers.Wing(
    ANCHOR + [.235, .415, -.045], 46, S=(0, 0), E=(.56, -.20), W=(1.04, .05), H=(1.27, -.01), panel=PANEL,
    flight=[('primary', s, a, l, w) for s, a, l, w in (
                (1.285, 8, .72, .100), (1.268, 14, .83, .110), (1.250, 20, .90, .118), (1.232, 26.5, .93, .124), (1.213, 33.5, .92, .128),
                (1.193, 41, .88, .130), (1.172, 49, .84, .130), (1.150, 57, .80, .130), (1.127, 64.5, .765, .130), (1.100, 71.5, .74, .130))]
         + [('secondary', s, a, l, .128) for s, a, l in (
                (1.050, 76.5, .722), (.997, 80.5, .716), (.943, 83.5, .712), (.890, 86, .710), (.837, 88, .706), (.783, 89.5, .700), (.730, 90.5, .690), (.677, 91.5, .675), (.623, 92, .655), (.570, 92.5, .630))]
         + [('tertial', s, a, l, w) for s, a, l, w in ((.510, 93, .590, .125), (.450, 93.5, .540, .120), (.385, 94, .480, .114), (.315, 94, .400, .106))],
    roll=(2.5, 4.0), slim=5, arch=(.040, .70, .026, .90), nose=((-.05, .020), (.06, .032), (.30, .027), (.60, .022), (1.0, .019), (1.21, .011), (1.27, .005)), end=.006,
    shapes=(((0, .42), (.22, .82), (.50, 1.0), (.72, .90), (.86, .62), (.96, .30), (1, 0)), feathers.SECONDARY))


HARNESS = dict(
    seat=gk.HORNED, stirrup=(.352, -.62), rosette=(374.5, 278.5, 4.6), bit=(336.4, 342.0, 7.3),
    horn=((505.2, 351.5, 5.6, 5.6), (504.0, 344.5, 2.8, 2.9), (502.4, 339.4, 3.0, 3.2), (501.2, 336.6, 7.6, 7.2), (500.6, 333.8, 7.0, 6.6)),      # a post with a flat cap
    hips=dict(axis=622, half=5.4, line=((57, 400), (90, 407), (130, 414.5), (160, 419), (180, 420)), drops=(92, 122)),
    # the large plate of the line-up picture, its edges as (degrees from the front, height on sheet 6), and the two straps that hold it
    plate=dict(top=((0, 419.5), (20, 416.5), (45, 407), (66, 398), (84, 401.5)), low=((0, 473), (15, 461.5), (31, 449), (48, 438.5), (66, 431.5), (84, 417)),
               straps=((((496, 376), (484, 383.5), (474, 388), (461, 394)), (74, 404), 3.4), (((489, 414), (480, 415.5), (468, 417), (455, 419)), (74, 420), 3.2))),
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
    ('under', 8.0, ((398, 283), (407, 299), (411, 316), (407, 332), (399, 346), (396, 357), (399, 367)), dict(flick=4, both=dict(rings=7))),
    ('under', 9.0, ((415, 294), (425, 311), (428, 329), (421, 346), (413, 359), (412, 371), (418, 381)), dict(flick=4, both=dict(rings=7))),
    ('under', 8.4, ((431, 306), (441, 322), (443, 337), (436, 351), (428, 362), (426, 372)), dict(flick=3, both=dict(rings=7))),
    ('over', 8.0, ((371, 254), (384, 252), (395, 262), (400, 278), (399, 294), (393, 307), (388, 318), (391, 329)), dict(both=dict(cross=-3.2, root=.45))),
    ('over', 12.6, ((385, 249), (400, 256), (412, 271), (417, 289), (414, 307), (406, 322), (401, 336), (404, 348), (412, 354)), dict(flick=5)),
    ('over', 13.4, ((400, 253.5), (416, 263), (428, 279), (434, 297), (431, 315), (422, 330), (416, 344), (419, 356), (427, 362)), dict(flick=5)),
    ('over', 12.2, ((415, 258), (431, 269), (443, 285), (448, 303), (444, 320), (435, 333), (430, 344), (434, 354)), dict(flick=4)),
    ('over', 11.8, ((429, 267), (444, 279), (455, 294), (460, 310), (456, 325), (448, 336), (444, 346)), dict(flick=4)),
    ('over', 10.0, ((443, 279), (456, 291), (467, 305), (472, 320), (469, 333), (462, 344)), dict(flick=2)),
    ('over', 7.8, ((456, 291), (468, 304), (478, 318), (485, 331), (488, 341)), dict(flick=2)),
)
STRAYS = (                                   # two locks along the crest flick up, as in the picture
    (8.4, ((396, 250.5, 1), (411, 256, 3), (426, 264, 6), (438, 272.5, 9), (448, 277, 12), (457, 275.5, 14), (464, 270, 15)), 1),
    (8.0, ((424, 262, -1), (438, 273.5, -2), (450, 286, -4), (461, 296.5, -7), (470, 302.5, -10), (478, 302.5, -12), (485, 298, -13)), 3),
)
FORELOCK = (
    (10.0, ((363, 246.5, 4), (354, 248, 10), (345, 253, 17), (337.5, 260, 24), (332, 268, 30), (329, 275, 35), (324, 278, 41)), 0, .3),
    (12.5, ((364, 247, 3), (355, 249, 8), (346, 255, 14.5), (339, 263, 21), (333.5, 272, 26), (330, 282, 29), (330, 292.5, 29.5)), 2, .1, 1.4),
    (7.4, ((363, 247, 1), (353.5, 246.5, 2.5), (344, 250, 3), (336.5, 256.5, 1), (332, 265, -3), (330, 274, -9)), 3, .1),
    (10.0, ((363, 246.5, -4), (354, 248, -10), (345, 253, -18), (337, 259.5, -25), (330.5, 265, -32), (325, 268, -38), (320, 266, -44)), 3, -.3),
    (12.5, ((364, 247, -3), (355, 249, -8), (346, 255, -15.5), (338.5, 263.5, -22), (332.5, 273, -27), (328.5, 284, -29.5), (328.5, 295, -28.5)), 1, -.1, 1.4),
    (9.4, ((398, 259, 0), (385, 252, 0), (372, 248, 0), (361, 247, 0), (351, 250.5, 0)), 4, 0.0),
)
CHAINS = (((390, 250), (405, 270), (412, 292), (415, 310), (411, 326)), ((421, 262), (436, 283), (441, 302), (441, 318), (436, 332)), ((447, 283), (459, 300), (466, 313), (472, 321)))
TAIL = ((646, 389), (674, 382), (692, 386), (705, 397), (712, 413), (714, 432), (712, 452), (709, 472), (707, 492), (709, 512), (715, 532))
LOCKS = (
    (17.0, ((646, 387, 0), (668, 377, 1), (692, 377, 2), (711, 387, 4), (724, 405, 6), (731, 428, 7), (732, 452, 5), (731, 476, 1), (734, 500, -4), (741, 524, -7), (746, 548, -7), (743, 572, -4), (734, 592, 1))),
    (15.0, ((646, 388, -1), (666, 379, -5), (690, 380, -10), (709, 391, -14), (721, 409, -16), (728, 432, -16), (728, 456, -17), (727, 480, -20), (731, 504, -24), (738, 528, -25), (741, 552, -20), (735, 575, -12))),
    (15.0, ((646, 388, 1), (666, 379, 5), (690, 380, 10), (708, 391, 15), (719, 409, 19), (725, 432, 21), (724, 456, 20), (722, 480, 17), (726, 504, 16), (733, 527, 18), (735, 550, 19), (727, 570, 15))),
    (12.0, ((647, 389, -2), (669, 381, -7), (691, 382, -13), (709, 392, -19), (722, 409, -24), (729, 431, -28), (731, 454, -29), (734, 476, -28), (742, 494, -28), (753, 505, -31), (765, 508, -36))),
    (12.0, ((647, 389, 2), (668, 380, 6), (690, 380, 12), (709, 389, 19), (723, 405, 25), (731, 425, 28), (735, 447, 28), (739, 468, 28), (748, 486, 31), (760, 495, 36))),
    (13.0, ((649, 392, 2), (669, 388, 6), (686, 393, 11), (698, 405, 15), (704, 423, 17), (705, 445, 15), (702, 467, 11), (700, 489, 8), (703, 511, 9), (709, 533, 12), (712, 555, 13), (706, 576, 10), (697, 588, 6))),
    (13.0, ((649, 392, -2), (669, 388, -6), (686, 393, -11), (698, 405, -15), (704, 423, -17), (705, 445, -18), (702, 467, -19), (699, 489, -21), (701, 511, -22), (706, 533, -20), (707, 553, -15), (700, 571, -9))),
    (12.0, ((650, 393, 0), (670, 391, 0), (685, 398, 0), (694, 410, 0), (698, 428, 1), (698, 450, 0), (694, 471, -4), (689, 491, -7), (687, 511, -7), (690, 530, -4), (697, 547, 0))),
)


def hair(c):
    mane, shape = HairMesh(), dict(belly=.40, power=1.6, blunt=1.15)
    chains = c.side_chains(CHAINS)
    c.cap(mane, 478, 366, ((366, 6), (376, 9), (388, 20), (410, 33), (440, 26), (462, 13), (478, .8)), crown=6.0, count=9, columns=5)
    c.mane(mane, LEFT, MANE, rings=9, **shape)
    c.mane(mane, RIGHT, c.other(MANE, (0, 3), 425), rings=9, **shape)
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
        'root': (WHITE, .10, .30),
        'top': dict(ground=_mix(.60, .40), ground_tone=.94,
                    great=dict(base=_mix(.42, .58), tip=_mix(1, 0), style=dict(FINE, tone=.97, root_dark=.08, dark=.55)),
                    rows=[_row(.735, .070, .270, _mix(.46, .54), _mix(1, 0), .10, 0, tone=.97, dark=.55, root_dark=.08),
                          _row(.585, .060, .225, _mix(.50, .50), _mix(1, 0), .18, .2, 3, tone=.97, dark=.52, root_dark=.08),
                          _row(.445, .051, .185, _mix(.54, .46), _mix(1, 0), .28, .6, 7, tone=.97, dark=.48, shaft=.2, root_dark=.08),
                          _row(.320, .044, .150, _mix(.60, .40), _mix(1, 0), .42, .3, 13, tone=.98, dark=.42, shaft=.10, splits=0, line=.0017, barbs=.012, root_dark=.06),
                          _row(.205, .038, .120, _mix(.70, .30), _mix(1, 0), .60, .7, 20, tone=.98, dark=.34, shaft=0, splits=0, line=.0015, barbs=.008, root_dark=.05),
                          _row(.105, .033, .095, _mix(.82, .18), _mix(1, 0), .80, .4, 28, tone=.99, dark=.25, shaft=0, splits=0, line=.0013, barbs=0, root_dark=.03)]),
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
STRANDS = dict(tones=((.27, .44, .56), (.25, .42, .58), (.27, .44, .58), (.22, .34, .52)), light=.66, shade=.48, line=.90, soft=.9, seed=61)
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
    fold=dict(E=WING.o + [.305, -.352, .370], W=WING.o + [.457, -.406, .886], hand=(.24, -.58, .78), arm_n=(-.80, -.20, .50), fore_n=(-.92, -.30, .20), hand_n=(-.90, -.36, 0), bend=-8.0,
              fan=[(.315, .40, -.91, -.12), (.51, .38, -.92, -.04), (.70, .36, -.92, .08), (.90, .33, -.90, .24), (1.05, .29, -.85, .42), (1.13, .26, -.78, .56), (1.20, .22, -.68, .70), (1.285, .16, -.52, .84)],
              feather_n=None),
    # in the dive they lie back beside the princess, elbows out, feathers closed to a point
    stoop=dict(E=WING.o + [.392, -.359, .157], W=WING.o + [.387, -.889, .265], hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(.315, .16, -.985, .02), (.51, .08, -.99, .06), (.57, .02, -.99, .10), (.80, -.03, -.98, .16), (1.05, -.05, -.97, .22), (1.10, -.05, -.97, .23), (1.20, -.04, -.965, .25), (1.285, -.02, -.96, .27)],
               feather_n=(-.42, .20, .88)),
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
