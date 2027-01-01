"""Alicorn after the approved Gate A sheet 2 (`w3_gate_a_sheet2_alicorn_turnaround_v2`)."""
import functools
import numpy as np
from .. import equine, feathers
from ..flight import leaned
from . import pegasus
import ground_styles as gs
import ground_tack_paint as gp
import ground_loft as gl
from ground_hair import HairMesh
from ground_styles import LEFT, RIGHT, TAIL as OUTER

ID = 'mount_alicorn'
# eye of the sheet: the iris fills the opening from the tear duct to the lower lid, a little white shows only at the outer corner under the long lashes
gl.EYES['alicorn'] = dict(
    at=(350.0, 292.2), iris=(5.9, 6.3),
    rim=((-6.5, 3.5), (-6.7, 1.1), (-5.6, -2.6), (-2.4, -5.4), (2.2, -6.2), (6.4, -5.5), (10.6, -4.2), (8.5, -.9), (7.0, 2.1), (5.0, 4.45), (2.4, 6.0), (-.6, 6.7), (-3.3, 6.25), (-5.45, 5.1)),
    lid=((-5.35, 3.1), (-5.4, 1.0), (-4.4, -1.6), (-2.0, -3.5), (1.8, -4.1), (5.2, -3.4), (7.3, -2.0), (7.15, -.4), (6.2, 1.7), (4.5, 3.9), (2.2, 5.4), (-.5, 6.1), (-3.0, 5.7), (-4.7, 4.6)),
    lashes=(((6.4, -5.1), (11.2, -8.0)), ((8.8, -4.5), (15.4, -6.6))))
BODY = dict(sheet=7, k=.0055, saddle=(515.9, .031), ground=652.0, eye=(338.0, 312.0), lids='alicorn',
            head=dict(scale=.965, slim=.97, muzzle=dict(rise=(0, .2, .7, 1.5, 1.9), wide=(1, 1.01, 1.05, 1.08, 1.06), chin_rise=(0, .2, .7, 1.5), chin_wide=(1, 1.02, 1.06, 1.09), bridge=(.84, .94), slant=14.0)),
            ear=dict(base=(366.0, 259, 20.9), tip=(355.5, 218.5, 27.2), width=9.2, depth=6.4, bend=1.6, face=(.34, .93, .05), sink=10.0))
ANCHOR = np.array([0, .0311, 1.6225])
ROOT = ANCHOR + [.250, .433, -.066]
SIZE = .84                                          # the wings of the Pegasus, as large as on sheet 2, with its round ends, and more arched: so no part of them is a mere line from half behind
WING = pegasus.WING.larger(SIZE, ROOT, 50, shapes=(feathers.PLUME, feathers.LOBE), arch=(.095, .80, .050, .90), thumb=((1.105, 11, .235, .060, .060), (1.085, 9, .160, .052, .050)), cuff=.08, covers=3, inner=(
    (.420, 94, .460, .126), (.346, 95, .370, .118), (.276, 94, .280, .100, .004), (.220, 88, .190, .086, .005)))         # short enough for the rider's knee
WING.flare = (.076, .071, .020, .036)               # behind the arm the sleeve ends before the saddle pad

HARNESS = dict(
    **{'throat rows': (0, .33, .57, .69, .78, .86, .935, 1), 'pad room': .002, 'pad steps back': ((356, 366, 392, 412, 428), (0, 3.2, 3.6, 2.2, 0))}, stirrup=(.380, -.62), rosette=(368, 298, 4.8), bit=(323.6, 351.6, 5.6),
    climb=((0.0, .08, .17, .27, .36), (.0240, .0240, .0185, .0060, .0035)), end=6.6,
    breast=('flank', (481.5, 392.6), (470, 396), (455, 402.5), (438, 413), (422, 424), 'front', (38, 430), (28, 440), (15, 449), (0, 455)),
    band=((0.0, .05, .7, 1.0), (5.0, 5.4, 6.0, 6.0)), medal=(455.5, 'heart'), chest=('leather', 462),
    brow=('flank', (368, 298), (359, 296), (350, 294), (341, 294), (333, 296.5), 'middle', (327.5, 299.5)), jewel=(302, 'drop'), nose_band='metal',
    crown=('flank', (368, 297), (369.5, 284), (371, 273), 'top', (372,)),
    cheek=('flank', (367.5, 300), (362, 309.5), (352, 324), (341.5, 339.5), (330.4, 352)),
    throat=('flank', (368.5, 301), (372.5, 316), (374.5, 331), (373.5, 345), 'low', (371.5,)),
    nose=('middle', (306, 334.5), 'flank', (314, 336.8), (320.5, 340.6), (325.2, 345.6)))


# ---------------------------------------------------------------- mane, forelock, tail and fetlocks
# Lines of locks in pixels of sheet 7
MANE = (                                           # sheet 2: one mass that flows down and back in waves; behind sx 425 the tips stay above the root of the wing. A third number is the half width there
    ('under', 8.4, ((386, 296), (392, 312), (393, 330), (395, 347), (402, 361), (412, 369)), dict(flick=2)),
    ('under', 8.4, ((403, 303), (410, 318), (411, 333), (414, 346), (421, 355), (430, 358)), dict(flick=2)),
    ('under', 7.6, ((420, 315), (427, 329), (429, 341), (434, 349), (442, 353)), dict(flick=1)),
    ('over', 9.6, ((370.5, 264.5, 6), (377.5, 274, 6.8), (382.5, 286.5, 7.6), (384, 302, 8), (380.5, 318, 7.8), (379.5, 333, 6.8), (384, 347, 4.8), (392.5, 356.5, 2.2), (402.5, 359, 0))),
    ('over', 12.0, ((382.5, 263.5, 9), (393, 272, 12), (401.5, 286, 13.6), (403.5, 303.5, 14.4), (399.5, 321.5, 13.8), (398, 339, 11.4), (403, 354.5, 7.4), (412, 365, 3.2), (422, 367, 0)), dict(flick=1)),
    ('over', 12.0, ((396, 270, 10), (409.5, 279.5, 12.6), (419, 294, 13.6), (421.5, 310.5, 13.6), (419, 326.5, 11.6), (420, 340, 8.2), (426, 350, 4.6), (435, 354.5, 1.9), (444, 353.5, 0)), dict(flick=1)),
    ('over', 11.4, ((411.5, 279, 9.5), (424.5, 291, 12), (432.5, 305.5, 12.6), (435, 320.5, 11.6), (434.5, 333.5, 8.8), (438.5, 344, 5.2), (446.5, 349.5, 2.1), (455, 349, 0)), dict(flick=1)),
    ('over', 10.0, ((427, 292, 8.5), (436, 306, 10.2), (441, 320, 10.4), (442.5, 333, 8.8), (445.5, 344.5, 6.2), (451.5, 352.5, 3.3), (460, 356.5, 1.4), (468, 355.5, 0)), dict(flick=1)),
)
# the lock behind the right ear, where the left one has its place on the crest
FRONT = ('over', 9.0, ((365, 272, 6), (372, 278, 7.2), (378.5, 289, 8), (382.5, 304.5, 8), (383.5, 321, 7.6), (386.5, 335.5, 6), (392.5, 347.5, 3.6), (401, 355.5, 0)))
TEMPLES = (                                        # side, half width, line, cell: short locks beside the ears, over the upper ends of the headstall
    (RIGHT, 7.4, ((373.5, 268.4, -3.5), (370, 266.8, 7), (366.5, 270.5, 13), (363.8, 277.5, 14.6), (362.8, 285, 16), (364, 291.5, 17)), 1),
    (LEFT, 7.6, ((370.5, 267.4, -3.5), (368.3, 266.4, 7), (365.5, 270.5, 13), (362.6, 278, 14.6), (361.4, 286.5, 16.2), (362.4, 295, 17.4)), 2),
)
CURLS = (                                          # half width, line, share that hugs the mane: one slim tip to either side that leaves the crest and curls up behind it
    (4.6, ((396, 281, 4.5), (408, 286, 6.5), (418.5, 294.5, 8), (427.5, 304.5, 9), (436, 314, 9.5), (445, 320, 9.5), (454, 319.5, 9)), .58),
    (4.6, ((376, 275, -4), (389, 276.5, -7), (401, 283, -9.5), (412, 291.5, -11.5), (422, 300.5, -13), (431.5, 306, -14), (440.5, 305.5, -15)), .58),
)
CHAINS = (((384, 262), (398, 282), (402, 305), (402, 330), (410, 356)), ((411, 276), (427, 298), (433, 318), (438, 336), (448, 344)), ((439, 303), (453, 319), (459, 337), (468, 360)))
FORELOCK = (                                       # half width, line with the half width there, cell, from the horn outwards: twin masses, parted by it, that pass in front of the ears and sweep around the brow; the inner lock ends above the eye, the outer one runs on behind it
    (7.4, ((387, 284, .4, 5.5), (375, 272.4, .7, 6), (364.5, 271.6, 1.2, 6), (355, 272.6, 1.8, 5.4), (343, 277.2, 5.6, 4.4), (336.4, 283.2, 12.0, 4.4), (336.2, 289.8, 16.2, 5.0), (339.4, 296, 19.8, 3.4), (341.8, 300.4, 22.8, 1.5), (340.6, 304, 25, 0)), 4),
    (8.4, ((387, 284.5, 2.4, 5.5), (374.5, 273.4, 2.4, 5), (364, 272.8, 2.8, 3.8), (353, 274.2, 2.8, 2.8), (341.8, 278.2, 5.8, 2.6), (335.6, 283.6, 12.0, 3.8), (338.0, 290.0, 19.2, 5.6), (345.6, 298, 25, 6), (354.5, 306.4, 28.4, 4.2), (358, 315.6, 31, 1.9), (356.5, 324, 34, 0)), 0),
)
FLICK = (4.4, ((366, 276, 2.6), (355, 274.5, 3.6), (343.8, 276.2, 6), (336.2, 279.8, 11), (335.2, 284.4, 16.6), (337.6, 288, 21.3), (340, 289.2, 25), (339.6, 287, 28)), .74)      # on top of them, a slim strand that leaves the temple and curls up
TAIL = (                                           # outer edge, inner edge, half width, shift: one full S from the dock, whose end turns inwards; from behind it swings to the left and back
    (616.5, 391, 627.5, 396.5, 4.4, 0), (637.5, 378, 643.5, 392.5, 8.4, .5), (656.5, 372, 655.5, 396, 13, 2), (673.5, 377.5, 663, 408, 18, 4.5), (687, 389.5, 667, 423.5, 22.5, 7), (696.5, 405, 667, 439, 25.5, 8.5),
    (701, 424, 664.5, 453, 27, 8), (701.5, 444, 660.5, 468, 27, 5), (699, 464, 657, 483, 26, .5), (697, 484, 656, 499, 24.5, -4.5), (698.5, 503, 659.5, 514, 23, -8.5), (703, 520, 666.5, 528, 21, -10.5),
    (706.5, 537, 675, 541, 17.5, -10), (706, 553, 682, 554.5, 13, -6.5), (701, 567, 686, 566, 8.4, -1), (693, 577.5, 684.5, 574.5, 4.2, 5), (682, 584, 682, 584, 0, 11),
)
LOCKS = (                                          # half width, place around the bundle, where it lies on it, its line from there: the ends curl outwards
    (12.4, 27, .17, .48, ((700, 470, 13), (701.5, 485, 12), (705, 499, 11.5), (710.5, 512, 12.5), (717.5, 523, 15), (725.5, 531.5, 18.5), (734, 537.5, 22)), dict(belly=.62, power=1.2, rings=13)),
    (12.0, 84, .24, .54, ((682, 492, 21.5), (683.5, 510, 18), (687, 528, 14.5), (691.5, 545, 13.5), (697.5, 560, 15), (704.5, 572.5, 18), (713, 582, 21.5)), dict(belly=.60, power=1.2, rings=12)),
    (11.4, -52, .20, .56, ((699, 497, -25), (701.5, 512.5, -29), (705, 528, -32), (710, 543, -33.5), (717, 555.5, -35), (726.5, 564.5, -37)), dict(belly=.60, power=1.2, rings=12)),
    (11.4, -104, .22, .56, ((676, 497, -30), (677.5, 515, -34), (683, 533, -34.5), (689, 549, -30), (692.5, 563.5, -24), (690, 575, -19)), dict(belly=.58, power=1.3)),
    (9.6, 154, .22, .54, ((661, 500, 3), (664, 517, -1), (670.5, 532, -4), (679, 543, -5), (690, 547.5, -4)), dict(belly=.60, power=1.4)),
)
WHITE = 14                                         # cell of the strand picture for the nearly white feathers at the fetlocks
TUFT = (                                           # small wing at the fetlock: half width, ridge, line of (back, up, out) in cm: they leave the leg to the rear and sweep upwards
    (2.9, 1.0, ((-1.0, -2.0, -.8), (1.9, 2.4, 1.4), (4.2, 7.2, 2.3), (5.5, 12.2, 3.2), (5.6, 17.4, 4.3))),
    (2.8, 1.0, ((-.4, -3.0, -.8), (3.2, .4, 1.5), (6.4, 4.0, 2.5), (8.5, 8.2, 3.6), (9.3, 12.8, 4.8))),
    (2.5, .9, ((.2, -3.8, -.8), (3.9, -1.4, 1.3), (7.3, 1.2, 2.3), (9.9, 4.4, 3.4), (11.2, 8.3, 4.6))),
    (2.0, .8, ((.8, -4.6, -.8), (3.9, -3.3, 1.0), (6.8, -1.4, 1.9), (9.2, 1.1, 2.9), (10.5, 4.2, 3.9))),
)
ROWS = dict(over=dict(pegasus.ROWS['over'], ts=(0, .05, .10, .15, .21, .28, .37, .47, .57, .67, .77, .87, .945, 1)), tuck=pegasus.ROWS['tuck'], under=pegasus.ROWS['under'], fringe=dict(v=(.02, .58), ts=(0, .12, .25, .38, .50, .62, .75, .88, 1), split=2, edge=3.0, ridge=1.1, groove=0, spread=.16, lines=(.40, .70), middle=(352, 284), free=.22, bare=.80))   # the fringe is parted early: further down its two locks run the same way, and the outer one could be turned over


def shorter(lock, end):
    """The same lock with its tip at this height of the sheet."""
    kind, width, line, *more = lock
    top, n = line[0][1], len(line) - 1
    k = (end - top) / (line[-1][1] - top) - 1
    return (kind, width, tuple((x, top + (y - top) * (1 + k * i / n), *wide) for i, (x, y, *wide) in enumerate(line)), *more)


def hair(c):
    """One surface on either side of the crest, whose locks part further down, two ribbons beside the horn made the same way, and a tail as one bundle."""
    mane, rows = HairMesh(), {k: dict(b, **ROWS[a]) for k, a, b in (('over', 'over', gs.FLEECE), ('tuck', 'tuck', gs.TUCK), ('under', 'under', gs.LOWER))}
    chains = c.side_chains(CHAINS)
    c.cap(mane, 452, 352, ((352, 3), (374, 5), (386, 24), (408, 33), (428, 26), (441, 13), (452, .8)), lift=1.0, crown=((352, 3.0), (364, 3.6), (375, .2), (388, -.4), (400, 1.0)), count=11, columns=5)
    c.mane(mane, LEFT, MANE, mass=True, over=dict(roll=12.5, fleece=rows['over']), under=dict(fleece=rows['under']))
    right = c.other(MANE, (0,), 425, 1.05, (4, 2))
    right[4] = shorter(right[4], 356.5)                # this tip would touch the root of the wing while she rears
    c.mane(mane, RIGHT, [FRONT, *right], mass=True, over=dict(gs.TUCKED, tuck=15.0, fleece=rows['tuck']), under=dict(fleece=rows['under']))
    c.ridge(mane, ((432, 308, 0), (441, 320, 2), (449, 331.5, 3), (457, 343, .5), (464.5, 354.5, -6)), 8.0, cup=.9)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((349, 264, 0), (330, 278, 0), (318, 298, 0)))]))
    for side in (LEFT, RIGHT):
        c.fringe(mane, [(w, [(x, y, -side * d, wide) for x, y, d, wide in line], cell, *more) for w, line, cell, *more in FORELOCK], **ROWS['fringe'])
    c.temples(mane, TEMPLES)
    c.curls(mane, CURLS, v=(.02, .62))
    for side in (LEFT, RIGHT):
        width, line, on = FLICK
        c.curls(mane, ((width, [(x, y, -side * d) for x, y, d in line], on),), gap=1.4, high=2.4, head=.8, v=(.02, .42))
    c.plume(mane, chains, TAIL, LOCKS, ridges=5, rings=15, look=dict(rings=10, height=4.0, belly=.52, power=1.6, root=.30, lining=OUTER[1]))
    tufts = HairMesh()
    c.tufts(tufts, TUFT, cells=(WHITE,) * 4, turn=(50, 33, 16, 0))
    return chains, {'mane': mane, 'fetlocks': tufts}


# ---------------------------------------------------------------- painting
TRESSES = dict(tones=((.17, .30, .64), (.20, .42, .68), (.18, .34, .66), (.18, .34, .62)), light=.90, shade=.32, line=.42, seam=.66, crown=.8, seed=71)
FADE = (dict(cells=(0, 1, 2, 3, 4), at=(0, .16, .28, .40, .50, .60, .68, 1), red=(.17, .20, .28, .41, .52, .62, .67, .69), sway=.13),        # rose, lilac, periwinkle and sky blue along every lock that lies on top
        dict(cells=(WHITE,), at=(0, .40, .75, 1), red=(.24, .28, .46, .58), sway=.10),
        dict(cells=OUTER, at=(0, .12, .30, .48, .66, .84, 1), red=(.28, .17, .24, .58, .42, .46, .66), sway=.16))        # the tail turns to mint in the middle and to lilac again before its ends
PALE = (dict(cells=(WHITE,), at=(0, .35, .70, 1), light=(.90, .84, .70, .60)),)        # with a breath of lilac and blue towards their points (sheet 2, C)
LOOK = dict(fade=FADE, pale=PALE, wings=pegasus.wing_look(under=.46, glow=(.0, .0)), tresses=TRESSES,
            tack=dict(scroll=gp.SCROLL, pommel=((513.4, 345.6), (510.6, 350.4), (506.8, 355.2), (503.4, 359.6), (501.3, 364.4), (500.6, 372.0)), looks={'band': 'jewel band', 'brow': 'jewel band', 'nose': 'jewel band', 'rosette': 'boss', 'heart': 'heart gem', 'drop': 'drop gem'},
                      tones={n: .92 for n in ('girth top', 'girth', 'chest', 'crown', 'throat', 'cheek')}))


# ---------------------------------------------------------------- movement
MOVE = dict(pegasus.MOVE, pivot=(0, .03, 1.38),
    # at rest the wings rise beside the princess and lean back, the hand opens to a wide fan, as on the sheet
    fold=leaned(dict(E=ROOT + SIZE * np.array([.284, -.284, .4385]), W=ROOT + SIZE * np.array([.408, -.323, .9587]), hand=(.17, -.58, .80), arm_n=(-.80, -.20, .50), fore_n=(-.94, -.28, .16), hand_n=(-.92, -.34, 0),
                     fan=[(s * SIZE, *d) for s, *d in ((.315, .38, -.92, -.10), (.51, .36, -.93, -.03), (.70, .33, -.94, .06), (.90, .30, -.93, .19), (1.05, .26, -.90, .34), (1.10, .24, -.87, .43), (1.17, .20, -.78, .59), (1.23, .17, -.68, .71), (1.285, .10, -.52, .86))],
                     bend=-8.0, feather_n=None, trim=((2.1, 0.6), (-1, 0.9), (5.2, 1.4), (10.3, 0.2), (7.5, 0.3), (6.5, 1), (7.9, 2.5), (6.4, 0.5), (7.4, -1.8), (5.1, -2.6), (6.2, -2))), ROOT, 12),
    rise_back=(-6, -2),
    stoop=dict(E=ROOT + SIZE * np.array([.410, -.344, .157]), W=ROOT + SIZE * np.array([.417, -.8716, .265]), hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(s * SIZE, *d) for s, *d in pegasus.MOVE['stoop']['fan']], feather_n=(-.42, .20, .88)))


@functools.lru_cache(1)
def horse():
    return equine.Horse(ID, BODY, WING, HARNESS, horn=(.98, .78))


def skeleton():
    return horse().skeleton(horse().comb(hair)[0])


def make(res, maps):
    return horse().make(hair, res, maps, LOOK)


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
