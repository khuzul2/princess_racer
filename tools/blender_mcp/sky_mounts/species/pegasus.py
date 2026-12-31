"""Pegasus after the approved line-up sheet and Alessandro's wing picture."""
import functools
import numpy as np
from .. import equine, feathers
from ..flight import STROKE
import ground_loft as gl
import ground_tack as gk
import ground_tack_paint as gp
from ground_hair import HairMesh
import ground_styles as gs
from ground_styles import LEFT, RIGHT

ID = 'mount_pegasus'
# eye of the line-up picture: a large round iris that the upper lid cuts and the lower one touches
gl.EYES['pegasus'] = dict(
    at=(349.7, 292.4), iris=(4.9, 5.1),
    rim=((-7.1, 5.0), (-6.7, 1.0), (-5.4, -2.6), (-2.3, -5.0), (1.7, -5.5), (5.6, -4.4), (9.4, -2.9), (6.6, .8), (3.7, 3.7), (-.2, 5.1), (-3.4, 5.4), (-5.6, 5.3)),
    lid=((-5.7, 4.0), (-5.4, 1.0), (-4.3, -1.6), (-1.9, -3.3), (1.4, -3.8), (4.6, -2.7), (6.4, -1.3), (5.6, .9), (3.3, 3.2), (-.2, 4.7), (-3.2, 4.9), (-4.9, 4.6)),
    lashes=(((6.8, -3.6), (12.0, -5.2)),))
BODY = dict(sheet=6, k=.00506, saddle=(537.0, .100), ground=667.0, eye=(350.0, 292.0), lids='pegasus',
            head=dict(scale=1.075, muzzle=dict(rise=(0, .2, .7, 1.5, 1.9), wide=(1, 1, 1.03, 1.06, 1.05), chin_rise=(0, .2, .7, 1.5), chin_wide=(1, 1.02, 1.05, 1.08), bridge=(.84, .94), slant=12.0)),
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
WING.flare = (.070, .065, .010, .020)               # behind the arm the sleeve ends before the breast strap


HARNESS = dict(
    seat=gk.HORNED, stirrup=(.352, -.62), rosette=(374.5, 278.5, 4.6), bit=(336.4, 342.0, 6.2),
    horn=((505.4, 353.0, 8.4, 8.6, 0), (504.4, 347.6, 4.2, 4.3, 0), (503.4, 342.6, 2.9, 3.0, .3), (502.4, 339.4, 5.6, 5.4, .9), (501.9, 336.8, 7.8, 7.2, 1.5), (501.6, 334.6, 6.0, 5.6, 1.2)),      # a post with a rounded cap that leans to the front
    hips=dict(axis=622, half=5.4, line=((57, 400), (90, 407), (130, 414.5), (160, 419), (180, 420)), drops=(92, 122)),
    # the large plate of the line-up picture, its edges as (degrees from the front, height on sheet 6), and the two straps that hold it
    plate=dict(top=((0, 419.5), (20, 416.5), (45, 407), (66, 398), (84, 401.5)), low=((0, 473), (15, 461.5), (31, 449), (48, 438.5), (66, 431.5), (84, 417)),
               straps=((((505, 372), (495, 379), (483, 387.5), (473, 392.5), (460, 398)), (74, 407), 3.4), (((489, 414), (480, 415.5), (468, 417), (455, 419)), (74, 420), 3.2))),
    chest=('leather', 468),
    brow=('flank', (374.5, 278.5), (364, 270.5), (354, 268), (345.5, 269.5), 'middle', (339.5, 274)), jewel=(274.5, 'vee'), nose_band='leather',
    crown=('flank', (374.5, 278), (377, 268), (379.5, 259), 'top', (380.5,)),
    cheek=('flank', (374, 280), (370.5, 291), (361.5, 306), (351.5, 321), (342, 335.5)),
    throat=('flank', (375.5, 281), (379.5, 297), (381, 314), (379.5, 329), 'low', (377,)),
    nose=('middle', (315.5, 316.5), 'flank', (325, 320.5), (334, 327), (341.5, 334.5)))


# ---------------------------------------------------------------- mane, forelock and tail
# As on the ground mounts: lines of locks in pixels of sheet 6. The mane is one mass that falls in long S-shaped waves to the shoulder, on both
# sides; nothing hangs over the root of the wing (451, 356).
MANE = (
    ('under', 8.6, ((388, 276), (394, 293), (397, 311), (396.5, 328), (399, 343), (407, 354)), dict(flick=4)),
    ('under', 8.8, ((405, 282), (412, 300), (414.5, 318), (414, 335), (417, 350), (426, 359.5)), dict(flick=4)),
    ('under', 8.2, ((424, 292), (431, 309), (434, 325), (436, 338), (444, 347)), dict(flick=3)),
    ('over', 8.6, ((371, 253), (381, 253.5), (387.5, 265), (389.5, 281), (387, 298), (386, 314), (390, 329), (398.5, 338))),
    ('over', 11.6, ((384, 249), (396, 255), (404, 269), (407.5, 286), (406.5, 303), (406, 319), (410, 334), (419.5, 344.5)), dict(flick=4)),
    ('over', 12.0, ((398, 252.5), (411, 261), (420, 276), (424, 293), (423.5, 309.5), (424.5, 325), (430.5, 339), (441.5, 346.5)), dict(flick=3)),
    ('over', 11.6, ((412, 257.5), (425, 268), (433.5, 283), (437, 299), (437, 314), (440, 327), (447.5, 336.5), (457, 339)), dict(flick=2)),
    ('over', 10.6, ((427, 266), (439.5, 278), (447.5, 293), (450.5, 308), (452, 321), (457, 332), (466, 337)), dict(flick=2)),
    ('over', 9.0, ((441, 278), (452, 290), (458, 305), (459.5, 319), (461.5, 330), (468.5, 338)), dict(flick=2)),
)
FORELOCK = (                                 # one mass that rises between the ears, sweeps to the right and parts only near its tips; a smaller one falls to the left. The eyes stay free
    ((8.0, ((379.5, 247.4, 1.6), (367.5, 244, 3.4), (357, 246, 6), (348.5, 251.5, 9.4), (342.5, 259, 12.6), (338.6, 266.5, 13.6), (335.6, 273.5, 11)), 3),
     (8.8, ((380, 247.6, 2.8), (368.5, 244.6, 5.6), (358.5, 246.5, 10), (350.5, 252, 15.5), (345, 260, 20.5), (342.5, 269.5, 24.5), (342.5, 281, 27)), 1)),
    ((8.0, ((382, 246.4, -1.5), (370, 242, -4.5), (358.5, 241.5, -10), (349, 245.5, -18), (342.5, 253, -26), (338, 262, -33), (333.5, 268, -40), (327.5, 267.5, -47.5)), 0),
     (10.4, ((381, 246, -.5), (369, 242, -2.5), (358, 243, -6.5), (349, 249, -12.5), (343, 258, -19), (339.5, 268, -25), (338, 279, -29.5), (340, 290, -32)), 2),
     (8.6, ((380, 245.8, .5), (368, 242, -.3), (357, 243.8, -2.5), (347.5, 250.5, -6.5), (341, 260, -11.5), (337, 269.5, -17), (334, 277, -22.5)), 1),
     (8.0, ((379.5, 246, 1.4), (367.5, 242.4, 1.4), (356.5, 244.8, .8), (347, 252, -1), (340.5, 261, -3.8), (336, 269.5, -7.5), (332.5, 276, -12)), 4)),
)
CHAINS = (((388, 250), (402, 268), (407, 290), (407, 310), (412, 334)), ((414, 258), (430, 276), (438, 298), (441, 318), (452, 336)), ((441, 277), (455, 291), (465, 307), (478, 325)))
TAIL = (                                     # outer edge, inner edge, half width, shift: one broad S from the dock, that sweeps out above the fetlocks and ends inwards
    (634, 387.5, 645.5, 394, 4.4, 0), (658, 376.8, 665, 391.5, 7.6, 0), (682, 374, 681.5, 394.5, 11.4, 0), (701, 380.5, 690.5, 404, 15.4, 0), (715, 393.5, 694.5, 419, 19.6, 0), (723.5, 411, 695, 436, 22.6, 0),
    (727, 432, 692, 452, 23.5, 0), (725.5, 454, 688.5, 470, 22.5, 0), (721.5, 476, 685.5, 489, 21.5, 0), (718.5, 497, 684.5, 508, 21, 0), (719, 517, 687, 527, 20.5, 0), (724, 536, 693, 545, 19, .5),
    (732, 554, 702, 562, 17, 1), (738.5, 571, 712.5, 575, 13.5, 1.5), (739.5, 588, 719.5, 588, 9, 2), (733, 602, 721.5, 599, 4.5, 2.5), (724, 611, 724, 611, 0, 3),
)
LOCKS = (                                    # half width, place around the bundle, where it lies on it, its line from there: the ends curl outwards
    (12.0, 26, .17, .46, ((719, 490, 10), (719.5, 507, 13), (724, 521.5, 15), (731.5, 531.5, 16), (741.5, 536.5, 16), (751.5, 534.5, 15.5), (758.5, 527, 15)), dict(belly=.66, power=1.3, rings=13)),
    (11.6, 84, .20, .54, ((706, 520, 23), (706.5, 538, 25), (712.5, 556, 24), (721, 572, 21), (725, 588, 17), (721, 601, 13)), dict(belly=.60, power=1.5)),
    (11.6, -78, .20, .50, ((708, 508, -23), (709, 526, -25), (716, 544, -24), (728, 558, -20), (743, 565, -15)), dict(belly=.62, power=1.4)),
    (9.6, 158, .22, .54, ((689.5, 506, 10), (691.5, 524, 12), (698.5, 541, 12), (708, 554, 10), (721, 560, 7)), dict(belly=.60, power=1.4)),
    (9.2, -150, .30, .60, ((689, 523, -11), (692.5, 540, -13), (700, 556, -12), (708.5, 570, -9), (711, 584, -4)), dict(belly=.58, power=1.5)),
)
CURLS = (                                    # half width, line, share that hugs the mane: tips that leave the crest and curl up behind it, two to the left and two to the right
    (8.6, ((375, 247.5, 2), (381.5, 249, 5), (388, 254, 9), (393.5, 262, 12.5), (398.5, 271.5, 15), (404, 281, 16.5)), .80),      # closes the place between forelock and mane behind the left ear
    (9.4, ((380, 249.5, 2), (394, 254, 4), (407, 260.5, 5), (418.5, 268, 5.5), (429.5, 272.5, 5.5), (440.5, 270.5, 5)), .50),
    (8.8, ((406, 269.5, 9), (418.5, 278, 11), (430, 288, 12.5), (440.5, 297.5, 13), (451, 303.5, 12.5), (462, 302.5, 11.5)), .50),
    (9.6, ((374, 251, -4), (387, 254, -8), (399.5, 260.5, -10.5), (411.5, 269, -12), (422.5, 276.5, -13.5), (433.5, 279, -15), (444, 275.5, -16)), .50),
    (9.0, ((398, 266.5, -11), (410.5, 275.5, -14), (422, 286, -16), (432.5, 297.5, -17.5), (443, 306, -18.5), (454, 308.5, -19.5), (464, 304.5, -20)), .50),
)
ROWS = dict(over=dict(ts=(0, .05, .10, .15, .21, .28, .37, .47, .57, .67, .77, .87, .945, 1), split=7, ridge=1.7, groove=.5), tuck=dict(ts=(0, .12, .26, .40, .53, .66, .78, .90, 1), split=3), under=dict(ts=(0, .16, .32, .48, .64, .78, .90, 1), split=2),
            fringe=dict(ts=(0, .14, .30, .47, .65, .78, .90, 1), split=4, ridge=1.1, groove=0, spread=.14, belly=.64, power=1.15, lines=(.45, .75)))


def hair(c):
    """One surface on either side of the crest, whose locks part further down, a forelock made the same way, and a tail as one bundle. Fewer rows than on
    the ground mounts, because the wings need their share of the triangles."""
    mane, rows = HairMesh(), {k: dict(b, **ROWS[a]) for k, a, b in (('over', 'over', gs.FLEECE), ('tuck', 'tuck', gs.TUCK), ('under', 'under', gs.LOWER))}
    chains = c.side_chains(CHAINS)
    c.cap(mane, 478, 366, ((366, 6), (376, 14), (388, 26), (410, 36), (440, 30), (462, 14), (478, .8)), crown=1.0, count=9, columns=5)
    c.mane(mane, LEFT, MANE, mass=True, over=dict(roll=12.5, fleece=rows['over']), under=dict(fleece=rows['under']))
    c.mane(mane, RIGHT, c.other(MANE, (0,), 425, 1.05, (4, 2)), mass=True, over=dict(gs.TUCKED, tuck=15.0, fleece=rows['tuck']), under=dict(fleece=rows['under']))
    c.ridge(mane, ((443, 290, 0), (454.5, 297.5, 0), (465, 309, 0), (474, 322, 0), (481, 333, 0), (487, 342, 0)), 7.4, cup=.9)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((360, 250, 0), (340, 262, 0), (328, 280, 0)))]))
    for mass in FORELOCK:
        c.fringe(mane, mass, **ROWS['fringe'])
    c.curls(mane, CURLS)
    c.plume(mane, chains, TAIL, LOCKS, ridges=5, rings=15, look=dict(rings=10, height=4.0, belly=.52, power=1.6, root=.30))
    return chains, {'mane': mane}


# ---------------------------------------------------------------- painting
WHITE, SHADE = np.eye(3)[:2]                 # colours of the wing; the third one is the glow of the tips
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
        ('flight', 'thumb', 0): dict(colours=[(.0, .72, .28, 0), (.45, .92, .08, 0), (.80, 1 - .5 * glow[1], 0, .5 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.97, covered=.16, splits=1, root=.05, ink=FINE['ink']),
        ('flight', 'thumb', 1): dict(colours=[(.0, .55, .45, 0), (.45, .84, .16, 0), (.80, 1 - .5 * glow[1], 0, .5 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.96, covered=.16, splits=1, root=.05, ink=FINE['ink']),
        ('flight', 'secondary', 0): dict(colours=[(.0, .42, .58, 0), (.50, .74, .26, 0), (.74, .97, 0, .03), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.97, covered=.50, splits=2, root=.08, ink=FINE['ink']),
        ('flight', 'secondary', 1): dict(colours=[(.0, .34, .66, 0), (.50, .62, .38, 0), (.74, .90, .06, .04), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.96, covered=.50, splits=2, root=.08, ink=FINE['ink'])}


WING_LOOK = wing_look()
SILK = dict(tones=((.22, .42, .60), (.20, .38, .58), (.24, .42, .60), (.18, .32, .50)), light=.85, shade=.60, line=.90, seed=61)      # mint, darker towards the lower side
LOOK = dict(wings=WING_LOOK, silk=SILK,
            tack=dict(scroll=gp.SCROLL, pommel=((531.0, 343.0), (527.0, 350.0), (521.5, 357.5), (516.0, 364.5), (509.0, 371.0), (502.0, 376.0)), **{'pommel dye': 'metal'},
                      looks={'flaps': 'gilded flaps', 'seat': 'crowned seat', 'horn': 'gold horn', 'rosette': 'boss'},
                      tones={n: .92 for n in ('girth top', 'girth', 'breast strap', 'chest', 'crown', 'throat', 'cheek', 'nose')}))


# ---------------------------------------------------------------- movement
MOVE = dict(
    pivot=(0, .10, 1.35), height=.95, fast_height=.86,
    # the arm stays above the knee of the princess and does not swing back into it on its way up; the hand pushes down
    beat=dict(STROKE, up=(38, 13, -17, 0, 24, 35), back=(4, -6, -14, 0, 14, 12), hand=(18, 12, -14, -26, -26, 2)),
    # at rest the wings rise out of the shoulder, up and back, broad sides outwards; saddle, girth and legs stay free (approved alicorn sheet)
    fold=dict(E=WING.o + [.300, -.305, .414], W=WING.o + [.448, -.315, .934], hand=(.22, -.62, .75), arm_n=(-.80, -.20, .50), fore_n=(-.92, -.30, .20), hand_n=(-.90, -.36, 0), bend=-8.0,
              fan=[(.315, .42, -.87, -.27), (.51, .40, -.90, -.18), (.70, .38, -.92, -.08), (.90, .35, -.935, .05), (1.05, .31, -.93, .20), (1.10, .29, -.91, .29), (1.17, .24, -.83, .50), (1.23, .20, -.71, .67), (1.285, .15, -.56, .81)],
              feather_n=None, trim=((-5.2, 5.4), (-2, 1.8), (2.2, 1.8), (6.6, .8), (4.8, .6), (3.9, 1), (9.9, .4), (9.5, -.5), (6.8, -1.4), (3.2, -1.3), (2.7, -.4))),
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
