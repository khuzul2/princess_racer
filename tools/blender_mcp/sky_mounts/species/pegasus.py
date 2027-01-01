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
from ground_styles import LEFT, RIGHT, TAIL as OUTER

ID = 'mount_pegasus'
# eye of the line-up picture: a large round iris that the upper lid cuts and the lower one touches
gl.EYES['pegasus'] = dict(
    at=(349.7, 292.4), iris=(5.9, 6.1),
    rim=((-6.75, 3.3), (-6.75, 1.0), (-5.4, -2.6), (-2.3, -5.0), (1.7, -5.5), (5.6, -4.4), (9.4, -2.9), (7.35, -.3), (5.6, 2.2), (3.5, 4.0), (.9, 5.15), (-1.8, 5.6), (-4.1, 5.35), (-5.75, 4.5)),
    lid=((-5.55, 2.9), (-5.4, .9), (-4.3, -1.6), (-1.9, -3.3), (1.4, -3.8), (4.6, -2.7), (6.4, -1.3), (6.05, .1), (4.9, 1.9), (3.1, 3.45), (.8, 4.55), (-1.6, 5.0), (-3.7, 4.75), (-5.0, 4.0)),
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
         + [('tertial', *q) for q in ((.495, 96, .550, .134), (.420, 98, .485, .128), (.346, 100, .415, .120), (.274, 102, .325, .106), (.206, 95, .22, .096, .003))],
    roll=(2.5, 4.0), slim=99, sweep=(12, 5, 5), thumb=((1.105, 1, .235, .060, .056), (1.085, -2, .160, .052, .046)), cuff=(-.02, .14, 3), arch=(.040, .70, .026, .90), nose=((-.05, .048), (.06, .041), (.30, .035), (.60, .030), (1.0, .026), (1.21, .016), (1.27, .007)), end=.006,
    covers=((.188, -.094, 117, .110, .074), (.126, -.076, 118, .135, .077), (.063, -.062, 119, .130, .075), (.002, -.058, 120, .115, .066)), shapes=(feathers.LANCE, feathers.BROAD))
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
MANE = (                                     # locks of the left side, where points have a third number it is the half width there
    ('under', 7.4, ((388, 281), (393, 296), (393, 312), (394, 328), (400, 342), (410, 351)), dict(flick=2)),
    ('under', 7.6, ((407, 289), (412, 304), (412, 320), (414, 335), (421, 347), (430, 352)), dict(flick=2)),
    ('under', 7.0, ((427, 298), (433, 311), (435, 324), (440, 335.5), (451, 341)), dict(flick=1)),
    ('over', 9.6, ((376, 245, 6), (381, 254.5, 6.6), (385, 267, 7.2), (385.5, 283, 7.6), (381.5, 299, 7.4), (381.5, 314, 6.2), (387.5, 327, 4), (397.5, 334.5, 1.8), (407.5, 335.5, 0))),
    ('over', 12.0, ((388.5, 246.5, 9), (398.5, 257, 12), (406.5, 271, 13.6), (407.5, 289, 14.2), (403, 307, 13.4), (402.5, 325, 10.8), (408.5, 341, 6.8), (419, 351.5, 3), (431, 354, 0)), dict(flick=1)),
    ('over', 12.0, ((402, 255, 10), (414.5, 266, 12.6), (423, 281, 13.6), (426, 298, 13.6), (424, 314.5, 11.8), (426, 329.5, 8.2), (433, 341, 4.6), (443, 346.5, 1.9), (453, 346, 0)), dict(flick=1)),
    ('over', 11.0, ((419, 266, 9), (429, 281, 11.4), (436, 296.5, 12), (438, 312, 11), (438.5, 325, 8.2), (443.5, 335.5, 4.8), (452, 341, 2), (461.5, 340.5, 0)), dict(flick=1)),
    ('over', 9.0, ((435, 281, 7.5), (442.5, 295, 9), (448, 309.5, 9), (450, 321.5, 7.2), (455, 331, 4.4), (463, 336.5, 1.9), (471.5, 336, 0)), dict(flick=1)),
)
# the lock behind the right ear, where the left one has its place on the crest
FRONT = ('over', 9.0, ((377, 249.5, 6.5), (381.5, 257, 7.4), (383, 270, 7.8), (384, 286.5, 7.8), (383.5, 303, 7.4), (386.5, 318, 6), (392.5, 330.5, 3.6), (401, 338, 0)))
FORELOCK = (                                 # one mass that rises between the ears, passes in front of them, sweeps to the right and parts only near its tips; a smaller one falls to the left. The eyes stay free
    ((8.0, ((384, 252.5, 1.8, 6), (371, 243.8, 2.4, 5.5), (363.5, 243, 2.8, 5), (355.5, 245.4, 5, 6.5), (348.5, 251.5, 8.5, 8), (343.5, 259.5, 10.5, 7), (340.5, 268, 10.5, 4.5), (338.5, 276, 8.5, 0)), 3),
     (8.8, ((384.5, 253, 3.6, 6), (371.5, 244.2, 4.8, 5), (364, 243.4, 5.4, 4.4), (355.5, 245.2, 8, 4.5), (350.5, 249.5, 15, 7.5), (348.5, 257, 20.5, 8.5), (349, 266, 24, 6.5), (351.5, 274.5, 26.5, 4), (355, 282, 27, 0)), 1)),
    ((8.0, ((386, 253, -3.4, 7), (373, 243.4, -4.6, 6), (365, 242.6, -5.4, 4.6), (356.5, 243.6, -8.5, 4.6), (350.5, 246.5, -16, 7.2), (346.5, 251.8, -24, 7.2), (343.5, 260, -30.5, 5), (341.5, 268.5, -35.5, 2.8), (342, 275.5, -40.5, 0)), 0),
     (10.4, ((386, 252.2, -1.2, 7), (372, 242.8, -2.8, 6.5), (364, 242.4, -3.8, 5.6), (355.5, 244.5, -7, 7), (349.5, 249.5, -13.5, 9.5), (346.8, 256.5, -19, 9.2), (347, 265, -23, 7), (349, 273, -25.5, 4.2), (352.5, 280.5, -26.5, 0)), 2),
     (8.6, ((385, 252.5, .5, 7), (371.5, 243, -1, 6.6), (363.5, 242.8, -1.8, 6.6), (355.5, 245.6, -4.2, 8.5), (348.5, 251.5, -8, 9.5), (343.5, 259.5, -12.5, 8), (340, 268.5, -17, 5), (336.5, 277.5, -21, 0)), 1),
     (8.0, ((384.5, 252.5, 1.2, 6), (371, 243.4, .8, 6.6), (363.5, 243, .4, 7), (355.5, 246, -.6, 8.5), (348, 252.5, -2.6, 8.5), (342.8, 260.5, -5.4, 6.5), (338.5, 268.8, -9, 4), (334.5, 275.5, -13.5, 0)), 4)),
)
CHAINS = (((388, 250), (402, 268), (407, 290), (407, 310), (412, 334)), ((414, 258), (430, 276), (438, 298), (441, 318), (452, 336)), ((441, 277), (455, 291), (465, 307), (478, 325)))
TAIL = (                                     # outer edge, inner edge, half width, shift: one broad S from the dock, that sweeps out above the fetlocks and ends inwards; from behind it swings to the left and back
    (634, 387.5, 645.5, 394, 4.4, 0), (658, 376.8, 665, 391.5, 8, .4), (682, 374, 681.5, 394.5, 12.4, 1.6), (701, 380.5, 690.5, 404, 16.8, 3.6), (715, 393.5, 694.5, 419, 21, 5.8), (723.5, 411, 695, 436, 24, 7.2),
    (727, 432, 692, 452, 25, 6.8), (725.5, 454, 688.5, 470, 24.5, 4.2), (721.5, 476, 685.5, 489, 23.5, .5), (718.5, 497, 684.5, 508, 22.5, -3.6), (719, 517, 687, 527, 21.5, -7), (724, 536, 693, 545, 19.5, -9),
    (732, 554, 702, 562, 17, -8.8), (738.5, 571, 712.5, 575, 13.5, -5.8), (739.5, 588, 719.5, 588, 9, -1), (733, 602, 721.5, 599, 4.5, 4), (724, 611, 724, 611, 0, 9),
)
LOCKS = (                                    # half width, place around the bundle, where it lies on it, its line from there: the ends curl outwards
    (12.0, 24, .17, .46, ((721, 490, 9), (722.5, 507, 8), (726, 523, 8.5), (731, 536.5, 10.5), (738, 547.5, 13.5), (746, 555.5, 17), (755, 560.5, 20.5)), dict(belly=.66, power=1.3, rings=13)),
    (11.6, 88, .245, .54, ((705, 520, 17), (705.5, 538, 14), (711.5, 556, 11.5), (721, 572, 11), (725, 588, 12.5), (721, 601, 15.5)), dict(belly=.60, power=1.5)),
    (11.6, -78, .20, .50, ((708, 508, -26), (709, 526, -30), (716, 544, -32), (728, 558, -32), (743, 565, -31)), dict(belly=.62, power=1.4)),
    (9.6, 158, .22, .54, ((689.5, 506, 5), (691.5, 524, 1), (698.5, 541, -3), (708, 554, -5), (721, 560, -6)), dict(belly=.60, power=1.4)),
    (9.2, -150, .30, .60, ((689, 523, -17), (692.5, 540, -20), (700, 556, -18), (708.5, 570, -13), (711, 584, -6)), dict(belly=.58, power=1.5)),
)
TEMPLES = (                                  # side, half width, line, cell: short locks behind the ears, over the upper ends of the headstall
    (RIGHT, 6.2, ((384, 248.6, -3.5), (381.5, 247.6, 6.5), (379, 251, 13.4), (377.2, 258, 17.4), (376.4, 266, 21.4), (377.4, 272.5, 24)), 1),
    (LEFT, 6.2, ((382.5, 247.4, -3.5), (380.5, 246.8, 6.5), (378.4, 250.8, 13.4), (376.4, 258.5, 17.6), (375.4, 267.5, 22), (376, 276, 24.8)), 2),
)
CURLS = (                                    # half width, line, share that hugs the mane: one slim strand to either side that leaves the crest and curls up behind it
    (4.4, ((396, 261, 6), (409.5, 266.5, 8), (422, 275, 9), (432.5, 285, 9.5), (442, 294.5, 9.5), (451.5, 300.5, 9), (460.5, 300, 8.5)), .58),
    (4.4, ((384, 258.5, -5), (397, 261.5, -8), (410, 267.5, -10), (421.5, 276, -11.5), (432, 284.5, -12.5), (442, 289.5, -13.5), (450.5, 288.5, -14.5)), .58),
)
ROWS = dict(over=dict(ts=(0, .05, .10, .15, .21, .28, .37, .47, .57, .67, .77, .87, .945, 1), split=8, ridge=1.2, groove=.3, bare=.80), tuck=dict(ts=(0, .12, .26, .40, .53, .66, .78, .90, 1), split=3, bare=.79), under=dict(ts=(0, .16, .32, .48, .64, .78, .90, 1), split=2, bare=.79),
            fringe=dict(ts=(0, .12, .25, .38, .50, .62, .75, .88, 1), split=5, ridge=1.0, groove=0, spread=.16, lines=(.40, .70), bare=.80))      # bare: only the tips have an underside; higher up it came through the upper side


def hair(c):
    """One surface on either side of the crest, whose locks part further down, a forelock made the same way, and a tail as one bundle. Fewer rows than on
    the ground mounts, because the wings need their share of the triangles."""
    mane, rows = HairMesh(), {k: dict(b, **ROWS[a]) for k, a, b in (('over', 'over', gs.FLEECE), ('tuck', 'tuck', gs.TUCK), ('under', 'under', gs.LOWER))}
    chains = c.side_chains(CHAINS)
    c.cap(mane, 468, 356, ((356, 2), (366, 4), (376, 6), (388, 20), (410, 33), (432, 27), (450, 14), (468, .8)), lift=1.0, crown=((356, 3.0), (366, 4.0), (377, .4), (388, -.8), (398, -.8), (414, 0), (426, 1.0)), count=10, columns=5)
    c.mane(mane, LEFT, MANE, mass=True, over=dict(roll=12.5, fleece=rows['over']), under=dict(fleece=rows['under']))
    c.mane(mane, RIGHT, [FRONT, *c.other(MANE, (0,), 425, 1.05, (4, 2))], mass=True, over=dict(gs.TUCKED, tuck=15.0, fleece=rows['tuck']), under=dict(fleece=rows['under']))
    c.ridge(mane, ((441, 287, 0), (453, 302.5, 2), (463, 317.5, 3.5), (471, 331.5, 2), (478, 343, -2.5), (485, 351.5, -8.5)), 7.4, cup=.9)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((360, 250, 0), (340, 262, 0), (328, 280, 0)))]))
    for mass in FORELOCK:
        c.fringe(mane, mass, **ROWS['fringe'])
    c.temples(mane, TEMPLES)
    c.curls(mane, CURLS)
    c.plume(mane, chains, TAIL, LOCKS, ridges=5, rings=15, look=dict(rings=10, height=4.0, belly=.52, power=1.6, root=.30, lining=OUTER[1]))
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
        'coat': dict(mix=(.98, .02, 0), ends=(.02, .15)), 'calm': .7, 'cover': dict(line=.0024, root_dark=.03), 'sparse': (.03, .09), 'young': (.62, .02, .34), 'mantle': dict(look=FINE, skin=(.040, .062), size=(.125, .045)), 'white': ((1.01, 1.01, 1.01), (.87, .87, .95), (1, 1, 1)),
        'top': dict(ground=_mix(.44, .56), ground_tone=.90,
                    great=dict(base=_mix(.24, .76), tip=_mix(.88, .12), style=dict(FINE, tone=.93, root_dark=.12, dark=.62)),
                    rows=[_row(.740, .094, .330, _mix(.28, .72), _mix(.88, .12), .10, 0, tone=.93, dark=.62, root_dark=.12, shape=feathers.OVAL),
                          _row(.535, .078, .262, _mix(.32, .68), _mix(.89, .11), .16, .2, 4, tone=.93, dark=.60, root_dark=.12, shape=feathers.OVAL),
                          _row(.350, .063, .198, _mix(.40, .60), _mix(.91, .09), .24, .6, 9, tone=.945, dark=.54, shaft=.18, root_dark=.11, shape=feathers.OVAL),
                          _row(.200, .050, .145, _mix(.52, .48), _mix(.94, .06), .36, .3, 17, tone=.96, dark=.44, shaft=.08, splits=0, line=.0018, barbs=.010, root_dark=.09, shape=feathers.OVAL),
                          _row(.088, .040, .105, _mix(.68, .32), _mix(.97, .03), .55, .7, 27, tone=.97, dark=.34, shaft=0, splits=0, line=.0015, barbs=.005, root_dark=.06, shape=feathers.OVAL)]),
        'low': dict(ground=low(.10), ground_tone=.94,
                    great=dict(base=low(0), tip=_mix(tip, 1 - tip), style=dict(FINE, tone=.96, root_dark=.08, dark=.46)),
                    rows=[_row(.720, .096, .325, low(.02), _mix(tip, 1 - tip), .12, 0, tone=.96, dark=.44, root_dark=.08, shape=feathers.OVAL),
                          _row(.505, .079, .255, low(.07), _mix(tip, 1 - tip), .22, .2, 4, tone=.96, dark=.40, root_dark=.08, shape=feathers.OVAL),
                          _row(.320, .063, .190, low(.14), _mix(tip, 1 - tip), .34, .6, 9, tone=.97, dark=.36, shaft=.18, root_dark=.07, shape=feathers.OVAL),
                          _row(.180, .050, .138, low(.24), _mix(.98, .02), .48, .3, 18, tone=.975, dark=.30, shaft=.08, splits=0, line=.0018, barbs=.010, root_dark=.05, shape=feathers.OVAL),
                          _row(.078, .040, .100, low(.38), _mix(1, 0), .68, .7, 28, tone=.985, dark=.22, shaft=0, splits=0, line=.0015, barbs=.005, root_dark=.04, shape=feathers.OVAL)]),
        ('flight', 'primary', 0): dict(colours=[(.0, .45, .55, 0), (.38, .85, .15, 0), (.60, .97, 0, .03), (.78, .97 - .55 * glow[0], 0, .03 + .55 * glow[0]), (.92, 1 - glow[0], 0, glow[0])], tone=.97, splits=3, root=.08, ink=FINE['ink']),
        ('flight', 'primary', 1): dict(colours=[(.0, .35, .65, 0), (.38, .70, .30, 0), (.60, .88, .08, .04), (.78, .94 - .55 * glow[0], .02, .04 + .55 * glow[0]), (.92, 1 - glow[0], 0, glow[0])], tone=.96, splits=2, root=.08, ink=FINE['ink']),
        ('flight', 'thumb', 0): dict(colours=[(.0, .72, .28, 0), (.45, .92, .08, 0), (.80, 1 - .5 * glow[1], 0, .5 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.97, covered=.16, splits=1, root=.05, ink=FINE['ink']),
        ('flight', 'thumb', 1): dict(colours=[(.0, .55, .45, 0), (.45, .84, .16, 0), (.80, 1 - .5 * glow[1], 0, .5 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.96, covered=.16, splits=1, root=.05, ink=FINE['ink']),
        ('flight', 'secondary', 0): dict(colours=[(.0, .42, .58, 0), (.50, .74, .26, 0), (.74, .97, 0, .03), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.97, covered=.50, splits=2, root=.08, ink=FINE['ink']),
        ('flight', 'secondary', 1): dict(colours=[(.0, .34, .66, 0), (.50, .62, .38, 0), (.74, .90, .06, .04), (.90, 1 - .7 * glow[1], 0, .7 * glow[1]), (1, 1 - glow[1], 0, glow[1])], tone=.96, covered=.50, splits=2, root=.08, ink=FINE['ink'])}


WING_LOOK = wing_look()
TRESSES = dict(tones=((.26, .44, .62), (.20, .38, .58), (.26, .44, .62), (.18, .32, .50)), light=.85, shade=.34, line=.46, seam=.72, seed=61)      # mint, darker towards the lower side
LOOK = dict(wings=WING_LOOK, tresses=TRESSES,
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
              feather_n=None, trim=((-4.8, 3.4), (3.4, 0.5), (5.3, 0.5), (6, 0.3), (5.8, 0.6), (5.4, 2.2), (4.2, 1.2), (3.3, 0), (4.8, -1.5), (1.2, -1.7), (1.9, -0.6))),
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
