"""Alicorn after the approved Gate A sheet 2 (`w3_gate_a_sheet2_alicorn_turnaround_v2`)."""
import functools
import numpy as np
from .. import equine
from . import pegasus
import ground_styles as gs
import ground_tack_paint as gp
import ground_loft as gl
import ground_wing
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
    climb=((0.0, .07, .15, .26, .36), (.0165, .0165, .0145, .0050, .0035)), end=6.6,
    breast=('flank', (481.5, 392.6), (470, 396), (455, 402.5), (438, 413), (422, 424), 'front', (38, 430), (28, 440), (15, 449), (0, 455)),
    band=((0.0, .05, .7, 1.0), (5.0, 5.4, 6.0, 6.0)), medal=(455.5, 'heart'), chest=('leather', 462),
    brow=('flank', (368, 298), (359, 296), (350, 294), (341, 294), (333, 296.5), 'middle', (327.5, 299.5)), jewel=(302, 'drop'), nose_band='metal',
    crown=('flank', (368, 297), (369.5, 284), (371, 273), 'top', (372,)),
    cheek=('flank', (367.5, 300), (362, 309.5), (352, 324), (341.5, 339.5), (330.4, 352)),
    throat=('flank', (368.5, 301), (372.5, 316), (374.5, 331), (373.5, 345), 'low', (371.5,)),
    nose=('middle', (306, 334.5), 'flank', (314, 336.8), (320.5, 340.6), (325.2, 345.6)))


# ---------------------------------------------------------------- mane, forelock, tail and fetlocks
# Lines of locks in pixels of sheet 7
MANE = (                                           # sheet 2: one mass that flows down and back; behind sx 425 the tips stay above the root of the wing
    ('under', 8.8, ((387, 291), (394, 309), (398.5, 327), (400.5, 344), (404, 360), (412, 371.5)), dict(flick=4)),
    ('under', 8.8, ((402, 299), (410, 317), (413, 334), (413, 350), (415, 364), (422.5, 374)), dict(flick=3)),
    ('under', 8.0, ((418.5, 311), (425, 326), (427.5, 339), (433, 350.5)), dict(flick=3)),
    ('over', 8.8, ((366.5, 273), (376.5, 273.5), (383, 284.5), (385.5, 300.5), (384.5, 317), (385, 332), (389, 346), (397.5, 354.5))),
    ('over', 11.8, ((379, 262.5), (391, 268.5), (399.5, 282.5), (402.5, 299.5), (402, 317), (402.5, 334), (406.5, 350), (415.5, 360.5)), dict(flick=4)),
    ('over', 12.2, ((394, 267), (407, 276), (416, 291), (419.5, 308), (419.5, 324.5), (421.5, 339), (427.5, 349.5), (437, 352)), dict(flick=3)),
    ('over', 11.8, ((409.5, 273.5), (421.5, 284), (428.5, 299), (431, 314.5), (431, 328.5), (433.5, 340), (439, 347.5), (447.5, 349.5)), dict(flick=2)),
    ('over', 10.8, ((424.5, 285), (436.5, 297.5), (443, 313), (445, 329), (446, 342.5), (449.5, 354), (456, 361), (464.5, 363.5)), dict(flick=2)),
    ('over', 9.2, ((439.5, 301), (451, 314), (456.5, 330), (457.5, 345.5), (459, 358.5), (463.5, 369), (471, 374.5)), dict(flick=2)),
)
CURLS = (                                          # half width, line, share that hugs the mane: tips that leave the crest and curl up behind it, two to the left and one to the right
    (9.0, ((368, 268.5, 1.5), (379, 267.5, 2.5), (391, 273, 4), (403, 280.5, 5), (414.5, 289.5, 5.5), (425.5, 297.5, 5.5), (436, 301.5, 5), (446.5, 300, 5)), .52),
    (8.8, ((404, 286.5, 9), (416, 296, 11), (427.5, 307.5, 12.5), (438, 318.5, 13), (448.5, 326, 12.5), (459.5, 327, 11.5)), .50),
    (9.6, ((371, 267.5, -2.5), (384, 269.5, -5), (398, 276.5, -8), (411, 286.5, -10.5), (422, 297.5, -12), (433, 306.5, -13.5), (444, 309.5, -15), (454.5, 306, -16)), .50),
)
CHAINS = (((384, 262), (398, 282), (402, 305), (402, 330), (410, 356)), ((411, 276), (427, 298), (433, 318), (438, 336), (448, 344)), ((439, 303), (453, 319), (459, 337), (468, 360)))
FORELOCK = (                                       # half width, line, cell, from the horn outwards: twin ribbons, parted by it, that sweep around the brow and flick out below the ears
    (6.8, ((372, 268.5, .5), (360.5, 269, 2), (351, 270, 6.5), (344.5, 274, 12), (340.5, 280.5, 17), (339.5, 287, 21), (341.5, 293, 24), (344.5, 297.5, 27.5)), 4),
    (8.4, ((376, 268, .5), (364.5, 267.5, 3), (354.5, 268, 8.5), (348.5, 271.5, 15.5), (346, 278.5, 22), (346.5, 287, 28), (349.5, 295.5, 32), (352.5, 303, 36), (351, 309, 41)), 0),
    (6.2, ((379, 267.5, .5), (369, 266, 3.5), (359, 266.5, 9.5), (353.5, 269.5, 17), (351.5, 276, 24.5), (352.5, 283, 30.5), (353, 289, 36), (349.5, 293, 42)), 1),
)
TAIL = (                                           # outer edge, inner edge, half width, shift: one full S from the dock, whose end turns inwards
    (622, 384, 634, 396, 8, 0), (640, 373, 646, 393, 10.5, 0), (657, 369.5, 657, 399, 14, 0), (674, 376, 664, 411, 18, 0), (687.5, 389, 667.5, 425, 21.5, 0), (696.5, 405, 667, 439, 23.5, 0),
    (701, 424, 664.5, 453, 24, 0), (701.5, 444, 660.5, 468, 23.5, 0), (699, 464, 657, 483, 22.5, 0), (697, 484, 656, 499, 22, .5), (698.5, 503, 659.5, 514, 22, 1), (703, 520, 666.5, 528, 21, 1.5),
    (706.5, 537, 675, 541, 18.5, 1.5), (706, 553, 682, 554.5, 14, 1), (701, 567, 686, 566, 9, 0), (693, 577.5, 684.5, 574.5, 4.5, -1), (682, 584, 682, 584, 0, -2),
)
LOCKS = (                                          # half width, place around the bundle, where it lies on it, its line from there: the ends curl outwards
    (12.4, 30, .05, .48, ((698, 470, 11), (698.5, 483, 14), (703, 493.5, 16), (711.5, 498, 16.5), (720, 495.5, 16), (727, 488, 15.5)), dict(belly=.66, power=1.3, rings=13)),
    (12.0, 84, .05, .54, ((682, 492, 24), (683.5, 510, 27), (689.5, 528, 27), (698, 543, 24), (708.5, 552.5, 20), (720, 554, 17), (729.5, 547, 15)), dict(belly=.64, power=1.35)),
    (11.4, -52, .10, .56, ((699, 497, -15), (702, 513, -18), (709, 526, -18), (719, 531.5, -16), (729.5, 527, -14)), dict(belly=.64, power=1.35)),
    (11.4, -104, .06, .56, ((676, 497, -23), (677.5, 515, -26), (683, 533, -25), (689, 550, -21), (690, 565, -15), (683, 576, -10)), dict(belly=.60, power=1.5)),
    (9.6, 154, .16, .54, ((661, 500, 11), (664, 517, 13), (670.5, 532, 13), (679, 543, 11), (690, 547.5, 8)), dict(belly=.60, power=1.4)),
)
ROWS = dict(over=dict(pegasus.ROWS['over'], ts=(0, .05, .10, .15, .21, .28, .37, .47, .57, .67, .77, .87, .945, 1)), tuck=pegasus.ROWS['tuck'], under=pegasus.ROWS['under'], fringe=dict(ts=(0, .12, .26, .41, .56, .71, .87, 1), split=3))


def hair(c):
    """One surface on either side of the crest, whose locks part further down, two ribbons beside the horn made the same way, and a tail as one bundle."""
    mane, rows = HairMesh(), {k: dict(b, **ROWS[a]) for k, a, b in (('over', 'over', gs.FLEECE), ('tuck', 'tuck', gs.TUCK), ('under', 'under', gs.LOWER))}
    chains = c.side_chains(CHAINS)
    c.cap(mane, 462, 349, ((349, 4), (374, 5), (386, 24), (408, 36), (434, 30), (452, 14), (462, .8)), crown=((350, 6.5), (374, 5.0), (388, 1.0)), count=11, columns=5)
    c.mane(mane, LEFT, MANE, mass=True, over=dict(roll=12.5, fleece=rows['over']), under=dict(fleece=rows['under']))
    c.mane(mane, RIGHT, c.other(MANE, (0,), 425, 1.05, (4, 2)), mass=True, over=dict(gs.TUCKED, tuck=15.0, fleece=rows['tuck']), under=dict(fleece=rows['under']))
    c.ridge(mane, ((441, 321, 0), (449, 332.5, 0), (456, 343, 0), (462, 352, 0), (466, 358, 0)), 7.4, cup=.9)
    chains.append(('ManeDynCrown', 'Head', [tuple(p) for p in c.free(((349, 264, 0), (330, 278, 0), (318, 298, 0)))]))
    for side in (LEFT, RIGHT):
        c.fringe(mane, [(w, [(x, y, -side * d) for x, y, d in line], cell) for w, line, cell in FORELOCK], **ROWS['fringe'])
    c.curls(mane, CURLS)
    c.plume(mane, chains, TAIL, LOCKS, ridges=5, rings=15, look=dict(rings=10, height=4.0, belly=.52, power=1.6, root=.30))
    tufts = ground_wing.build(c)
    return chains, {'mane': mane, 'fetlocks': tufts}


# ---------------------------------------------------------------- painting
SILK = dict(tones=((.17, .30, .64), (.20, .42, .68), (.18, .34, .66), (.18, .34, .62)), light=.90, shade=.52, line=.85, seed=71)
FADE = (dict(cells=(0, 1, 2, 3, 4), at=(0, .25, .50, .72, .88, 1), red=(.17, .24, .36, .50, .62, .66)),        # rose, lilac, periwinkle and sky blue along every lock that lies on top
        dict(cells=OUTER, at=(0, .12, .30, .48, .66, .84, 1), red=(.28, .17, .24, .58, .42, .46, .66)))        # the tail turns to mint in the middle and to lilac again before its ends
LOOK = dict(fade=FADE, wings=pegasus.wing_look(under=.46, glow=(.0, .0)), silk=SILK,
            tack=dict(scroll=gp.SCROLL, pommel=((509.0, 343.0), (512.0, 349.0), (507.8, 354.5), (503.6, 359.0), (501.3, 364.0), (500.6, 372.0)), looks={'band': 'jewel band', 'brow': 'jewel band', 'nose': 'jewel band', 'rosette': 'boss', 'heart': 'heart gem', 'drop': 'drop gem'},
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
