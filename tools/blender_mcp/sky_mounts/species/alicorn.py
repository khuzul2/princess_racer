"""Alicorn after the approved Gate A sheet 2 (`w3_gate_a_sheet2_alicorn_turnaround_v2`)."""
import functools
import numpy as np
from .. import equine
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
    rim=((-6.6, 5.6), (-6.7, 1.2), (-5.6, -2.6), (-2.4, -5.4), (2.2, -6.2), (6.4, -5.5), (10.6, -4.2), (8.0, 0), (5.6, 4.0), (1.6, 6.3), (-2.4, 6.7), (-5.0, 6.3)),
    lid=((-5.4, 4.7), (-5.4, 1.2), (-4.4, -1.6), (-2.0, -3.5), (1.8, -4.1), (5.2, -3.4), (7.3, -2.0), (6.8, .5), (4.9, 3.6), (1.5, 5.7), (-2.1, 6.1), (-4.4, 5.7)),
    lashes=(((6.4, -5.1), (11.2, -8.0)), ((8.8, -4.5), (15.4, -6.6))))
BODY = dict(sheet=7, k=.0055, saddle=(515.9, .031), ground=652.0, eye=(338.0, 312.0), lids='alicorn',
            head=dict(scale=.965, slim=.97, muzzle=dict(rise=(0, .2, .7, 1.5, 1.9), wide=(1, 1.01, 1.05, 1.08, 1.06), chin_rise=(0, .2, .7, 1.5), chin_wide=(1, 1.02, 1.06, 1.09), bridge=(.84, .94), slant=14.0)),
            ear=dict(base=(366.0, 259, 20.0), tip=(355.5, 218.5, 26.5), width=9.2, depth=6.4, bend=1.6, face=(.34, .93, .05), sink=10.0))
ANCHOR = np.array([0, .0311, 1.6225])
ROOT = ANCHOR + [.250, .433, -.066]
WING = pegasus.WING.larger(1.09, ROOT, 50, primary=1.05)
WING.flare = (.076, .071, .020, .036)               # behind the arm the sleeve ends before the saddle pad

HARNESS = dict(
    **{'pad room': .002, 'pad steps back': ((356, 366, 392, 412, 428), (0, 3.2, 3.6, 2.2, 0))}, stirrup=(.380, -.62), rosette=(368, 298, 4.8), bit=(323.6, 351.6, 5.6),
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
MANE = (                                           # sheet 2: one mass that flows down and back; behind sx 425 the tips stay above the root of the wing. A third number is the half width there
    ('under', 8.4, ((386, 296), (391, 312), (394, 329), (398, 346), (405, 360), (413, 367)), dict(flick=2)),
    ('under', 8.4, ((403, 303), (409, 318), (411, 333), (414, 345), (420, 354), (427, 357)), dict(flick=2)),
    ('under', 7.6, ((420, 315), (426, 329), (429, 341), (434, 349), (441, 353)), dict(flick=1)),
    ('over', 9.0, ((370.5, 264.5, 6), (377, 274, 6.6), (380.5, 287, 7.2), (381.5, 304, 7.6), (380, 320, 7.4), (382.5, 334, 6.4), (388.5, 346, 4), (397, 353, 0))),
    ('over', 12.0, ((382.5, 263.5, 9), (392, 272, 12), (398.5, 287, 13.6), (400, 305, 14.2), (399.5, 323, 13.2), (402.5, 340, 10.4), (409, 354, 6), (417.5, 363, 0)), dict(flick=1)),
    ('over', 12.0, ((396, 270, 10), (408.5, 279.5, 12.6), (416, 295, 13.6), (418, 312, 13.4), (418.5, 328, 11), (421.5, 341, 7.4), (427, 350, 3.8), (435, 354, 0)), dict(flick=1)),
    ('over', 11.4, ((411.5, 279, 9.5), (423.5, 291, 12), (430, 306.5, 12.6), (432, 322, 11.4), (434, 335, 8.4), (438.5, 345.5, 4.6), (446, 351, 0)), dict(flick=1)),
    ('over', 10.0, ((427, 292, 8.5), (437, 305, 10.4), (443, 319.5, 10.8), (445.5, 333, 9), (448, 344.5, 6), (452, 353, 3.2), (458, 359.5, 0)), dict(flick=1)),
)
# the lock behind the right ear, where the left one has its place on the crest
FRONT = ('over', 9.0, ((365, 272, 6), (372, 278, 7.2), (378.5, 289, 8), (382.5, 304.5, 8), (383.5, 321, 7.6), (386.5, 335.5, 6), (392.5, 347.5, 3.6), (401, 355.5, 0)))
CURLS = (                                          # half width, line, share that hugs the mane: one slim tip to either side that leaves the crest and curls up behind it
    (5.8, ((396, 281, 4.5), (409, 286, 6.5), (421, 295.5, 8), (432, 306, 9), (443, 314.5, 9.5), (453, 318, 9.5), (461.5, 315, 9)), .55),
    (5.8, ((372, 274, -3.5), (386, 274.5, -6), (400, 281, -8.5), (413, 290, -10.5), (425, 298, -12), (436.5, 302, -13), (446, 299.5, -14)), .55),
)
CHAINS = (((384, 262), (398, 282), (402, 305), (402, 330), (410, 356)), ((411, 276), (427, 298), (433, 318), (438, 336), (448, 344)), ((439, 303), (453, 319), (459, 337), (468, 360)))
FORELOCK = (                                       # half width, line with the half width there, cell, from the horn outwards: twin masses, parted by it, that pass in front of the ears, sweep around the brow and end behind the eyes
    (7.4, ((387, 284, .4, 5.5), (375, 271.8, .9, 6.6), (364.5, 269.4, 1.6, 7.6), (355.5, 270, 2.8, 8.2), (346.5, 275.5, 6.5, 8.6), (341.8, 283.5, 11.5, 8.4), (342.5, 291.5, 17, 7.4), (347.5, 299, 21.5, 5.4), (352.5, 306.5, 24, 3.4), (354, 313.5, 25, 0)), 4),
    (8.4, ((387, 284.5, 2.4, 5.5), (374.5, 272.6, 3.4, 7), (364, 270.6, 4.6, 8.2), (355, 272, 5.6, 8.8), (346.5, 275, 10, 9), (342.8, 281.5, 16, 8.4), (344, 289.5, 21, 7), (349, 297.5, 24.6, 5.2), (353, 305.5, 27, 3.2), (352.5, 312.5, 30, 0)), 0),
)
FLICK = (4.6, ((369, 276, 3), (358.5, 272.5, 5.4), (348.5, 273.5, 9.5), (344.5, 277.5, 15), (344.5, 282.5, 20.5), (346, 286.5, 25.5), (346.5, 287.5, 30), (345.5, 285, 34)), .62)      # on top of them, a slim strand that leaves the temple and curls up
TAIL = (                                           # outer edge, inner edge, half width, shift: one full S from the dock, whose end turns inwards
    (616.5, 391, 627.5, 396.5, 4.4, 0), (637.5, 378, 643.5, 392.5, 7.2, 0), (656.5, 372, 655.5, 396, 10.8, 0), (673.5, 377.5, 663, 408, 14.8, 0), (687, 389.5, 667, 423.5, 19, 0), (696.5, 405, 667, 439, 22.6, 0),
    (701, 424, 664.5, 453, 24, 0), (701.5, 444, 660.5, 468, 23.5, 0), (699, 464, 657, 483, 22.5, 0), (697, 484, 656, 499, 22, .5), (698.5, 503, 659.5, 514, 22, 1), (703, 520, 666.5, 528, 21, 1.5),
    (706.5, 537, 675, 541, 18.5, 1.5), (706, 553, 682, 554.5, 14, 1), (701, 567, 686, 566, 9, 0), (693, 577.5, 684.5, 574.5, 4.5, -1), (682, 584, 682, 584, 0, -2),
)
LOCKS = (                                          # half width, place around the bundle, where it lies on it, its line from there: the ends curl outwards
    (12.4, 27, .17, .48, ((700, 470, 10), (701.5, 484, 12), (705.5, 497, 13.5), (712.5, 507, 14), (722, 512, 14), (731.5, 510, 13.5), (738.5, 502.5, 13)), dict(belly=.62, power=1.2, rings=13)),
    (12.0, 89, .24, .54, ((681, 492, 25.5), (682.5, 510, 28.5), (687, 527.5, 28.5), (693, 543.5, 26), (701.5, 557, 22.5), (712.5, 566, 19), (725, 569, 16)), dict(belly=.60, power=1.2, rings=12)),
    (11.4, -52, .20, .56, ((699, 497, -15), (701.5, 512.5, -18), (706, 527, -18), (713, 538.5, -17), (723.5, 546, -16), (736, 547.5, -15)), dict(belly=.60, power=1.2, rings=12)),
    (11.4, -104, .22, .56, ((676, 497, -23), (677.5, 515, -26), (683, 533, -25), (689, 550, -21), (690, 565, -15), (683, 576, -10)), dict(belly=.58, power=1.3)),
    (9.6, 154, .22, .54, ((661, 500, 11), (664, 517, 13), (670.5, 532, 13), (679, 543, 11), (690, 547.5, 8)), dict(belly=.60, power=1.4)),
)
TUFT = (                                           # small wing at the fetlock: half width, ridge, line of (back, up, out) in cm; the points turn upwards
    (2.6, 1.0, ((-1.0, -2.0, -.8), (1.0, 4.2, 1.4), (3.2, 10.2, 2.4), (5.6, 16.2, 3.7), (7.4, 22.2, 5.1))),
    (2.6, 1.0, ((-.4, -3.0, -.8), (2.6, 1.6, 1.5), (5.8, 6.2, 2.6), (8.8, 11.2, 4.0), (11.0, 16.6, 5.5))),
    (2.3, .9, ((.2, -3.8, -.8), (3.6, -.6, 1.3), (7.0, 2.8, 2.4), (10.2, 6.8, 3.7), (12.6, 11.4, 5.2))),
    (1.9, .8, ((.8, -4.6, -.8), (3.8, -2.7, 1.0), (6.8, -.4, 2.0), (9.6, 2.6, 3.1), (11.8, 6.2, 4.3))),
)
ROWS = dict(over=dict(pegasus.ROWS['over'], ts=(0, .05, .10, .15, .21, .28, .37, .47, .57, .67, .77, .87, .945, 1)), tuck=pegasus.ROWS['tuck'], under=pegasus.ROWS['under'], fringe=dict(v=(.02, .58), ts=(0, .12, .25, .38, .50, .62, .75, .88, 1), split=5, edge=5, ridge=1.1, groove=0, spread=.16, lines=(.40, .70), middle=(352, 284), free=.22, bare=.80))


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
    c.cap(mane, 452, 352, ((352, 3), (374, 5), (386, 24), (408, 33), (428, 26), (441, 13), (452, .8)), lift=1.0, crown=((352, 2.6), (364, 2.0), (374, -.8), (388, -.4), (400, 1.0)), count=11, columns=5)
    c.mane(mane, LEFT, MANE, mass=True, over=dict(roll=12.5, fleece=rows['over']), under=dict(fleece=rows['under']))
    right = c.other(MANE, (0,), 425, 1.05, (4, 2))
    right[4] = shorter(right[4], 356.5)                # this tip would touch the root of the wing while she rears
    c.mane(mane, RIGHT, [FRONT, *right], mass=True, over=dict(gs.TUCKED, tuck=15.0, fleece=rows['tuck']), under=dict(fleece=rows['under']))
    c.ridge(mane, ((432, 308, 0), (441, 320.5, 0), (449, 332.5, 0), (457, 344.5, 0), (466, 358, 0)), 8.4, cup=.9)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((349, 264, 0), (330, 278, 0), (318, 298, 0)))]))
    for side in (LEFT, RIGHT):
        c.fringe(mane, [(w, [(x, y, -side * d, wide) for x, y, d, wide in line], cell, *more) for w, line, cell, *more in FORELOCK], **ROWS['fringe'])
    c.curls(mane, CURLS, v=(.02, .62))
    for side in (LEFT, RIGHT):
        width, line, on = FLICK
        c.curls(mane, ((width, [(x, y, -side * d) for x, y, d in line], on),), gap=2.8, head=.8, v=(.02, .42))
    c.plume(mane, chains, TAIL, LOCKS, ridges=5, rings=15, look=dict(rings=10, height=4.0, belly=.52, power=1.6, root=.30))
    tufts = HairMesh()
    c.tufts(tufts, TUFT)
    return chains, {'mane': mane, 'fetlocks': tufts}


# ---------------------------------------------------------------- painting
TRESSES = dict(tones=((.17, .30, .64), (.20, .42, .68), (.18, .34, .66), (.18, .34, .62)), light=.90, shade=.32, line=.42, seam=.66, crown=.8, seed=71)
FADE = (dict(cells=(0, 1, 2, 3, 4), at=(0, .16, .28, .40, .50, .60, .68, 1), red=(.17, .20, .28, .41, .52, .62, .67, .69), sway=.13),        # rose, lilac, periwinkle and sky blue along every lock that lies on top
        dict(cells=OUTER, at=(0, .12, .30, .48, .66, .84, 1), red=(.28, .17, .24, .58, .42, .46, .66), sway=.16))        # the tail turns to mint in the middle and to lilac again before its ends
LOOK = dict(fade=FADE, wings=pegasus.wing_look(under=.46, glow=(.0, .0)), tresses=TRESSES,
            tack=dict(scroll=gp.SCROLL, pommel=((514.0, 343.0), (512.0, 349.0), (507.8, 354.5), (503.6, 359.0), (501.3, 364.0), (500.6, 372.0)), looks={'band': 'jewel band', 'brow': 'jewel band', 'nose': 'jewel band', 'rosette': 'boss', 'heart': 'heart gem', 'drop': 'drop gem'},
                      tones={n: .92 for n in ('girth top', 'girth', 'chest', 'crown', 'throat', 'cheek')}))


# ---------------------------------------------------------------- movement
MOVE = dict(pegasus.MOVE, pivot=(0, .03, 1.38),
    # at rest the wings rise steeply beside the princess and lean back, the hand opens to a wide fan, as on the sheet
    fold=dict(E=ROOT + [.310, -.310, .478], W=ROOT + [.445, -.352, 1.045], hand=(.17, -.58, .80), arm_n=(-.80, -.20, .50), fore_n=(-.94, -.28, .16), hand_n=(-.92, -.34, 0), bend=-8.0,
              fan=[(.315, .38, -.92, -.10), (.51, .36, -.93, -.03), (.70, .33, -.94, .06), (.90, .30, -.93, .19), (1.05, .26, -.90, .34), (1.10, .24, -.87, .43), (1.17, .20, -.78, .59), (1.23, .17, -.68, .71), (1.285, .10, -.52, .86)],
              feather_n=None, trim=((-5.5, 4.6), (-1.7, 1.3), (1.6, 1.5), (8.2, .2), (6, .7), (5.2, 1.6), (6.8, 1.5), (5.2, .3), (2, -1.3), (-.5, -2.3), (2.1, -2.3))),
    rise_back=(-6, -2),
    stoop=dict(E=ROOT + [.447, -.375, .171], W=ROOT + [.455, -.950, .289], hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(s * 1.09, *d) for s, *d in pegasus.MOVE['stoop']['fan']], feather_n=(-.42, .20, .88)))
MOVE['fold']['fan'] = [(s * 1.09, *d) for s, *d in MOVE['fold']['fan']]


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
