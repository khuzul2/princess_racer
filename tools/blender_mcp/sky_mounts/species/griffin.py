"""Suncrest Griffin: eagle front, lion back (sheets gate_a_ref_02 and option GB1)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..parts import claw
from ..rig import Rig
from ..skin import HalfTube, Tube, Dome, Hollow
from ..uvpaint import smoothstep, hash01
from .. import feathers, collar
from ..mantle import Mantle
from ..plumage import Plumage
from .. import eaglehead as eh
from ..drake import limb
from . import pegasus

ID = 'mount_griffin'

HD = np.array([0, .035, .105])                        # how much further up and ahead the neck carries the head than it was first drawn
EYE, EYE_R, GAZE = eh.EYE, eh.EYE_R, eh.GAZE
UP = np.array([0, 0, 1.0])
FOOT = np.array([.21, .885, .05])
TOES = ((-26, .20), (0, .22), (26, .195), (180, .145))  # inner, middle, outer, back
PAW = ((-.050, -.115), (-.018, -.092), (.018, -.092), (.050, -.115))


def toe_dir(a):
    return rot([0, 0, 1], -a) @ np.array([0, 1.0, 0])


# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.35, .785, .085, .080, .075], [0, -.24, .79, .162, .170, .150], [0, -.08, .80, .204, .200, .155],
              [0, .12, .81, .222, .195, .182], [0, .34, .825, .252, .21, .250], [0, .57, .86, .276, .240, .325],
              [0, .77, .94, .272, .205, .375], [0, .90, 1.065, .228, .170, .330], [0, .985, 1.19, .178, .145, .245],
              [0, 1.045, 1.31, .146, .130, .180], [0, 1.095, 1.42, .120, .11, .130]], cap=(.05, .05))
BREAST = Ellipsoid([0, .950, .79], [.165, .20, .215])
BOSS = Ellipsoid([.176, .690, 1.012], [.090, .155, .110], rot([1, 0, 0], -18))   # shoulder that the wing grows out of
# front legs: feathered down to the ankle, then scaled
FLEG = Loft([[.168, .64, .97, .095, .18], [.195, .755, .78, .112, .180], [.212, .845, .60, .106, .140], [.217, .882, .46, .088, .106],
             [.214, .888, .375, .070, .080], [.213, .888, .335, .057, .063]], cap=(.08, .01))
SHANK = Loft([[.212, .888, .37, .046, .052], [.211, .885, .25, .044, .049], [.21, .880, .13, .043, .048], [.21, .885, .060, .052, .055]], cap=(.02, .02))


def _toe(a, l):
    d = toe_dir(a)
    return Loft([[*(FOOT + d * .02), .034, .034], [*(FOOT + d * l * .42 + [0, 0, .010]), .0315, .034], [*(FOOT + d * l * .75 + [0, 0, -.010]), .0265, .0275],
                 [*(FOOT + d * l + [0, 0, -.021]), .0245, .0250]], cap=(.02, .019))


TOE = [_toe(a, l) for a, l in TOES]
# hind legs of a lion
HROWS = [[.110, -.185, .865, .062, .13, .12], [.158, -.165, .715, .112, .184, .176], [.188, -.112, .565, .099, .150, .150], [.195, -.100, .462, .076, .098, .112],
         [.195, -.182, .372, .0535, .072, .074], [.195, -.292, .292, .0530, .056, .066], [.195, -.316, .205, .0390, .050, .046], [.195, -.292, .112, .0425, .054, .050]]
HLEG = Loft(HROWS, cap=(.05, .04))
THIGH, SHIN = limb(HROWS, 3, (.05, .04))
PAWS = Ellipsoid([.195, -.203, .049], [.077, .116, .048])
PTOE = [Ellipsoid([.195 + dx, y, .036], [.0225, .040, .035]) for dx, y in PAW]
TAIL = Loft([[0, -.27, .888, .055], [0, -.392, .832, .045], [0, -.482, .700, .037], [0, -.538, .515, .033], [0, -.615, .345, .0305], [0, -.745, .262, .0285],
             [0, -.88, .25, .0265]], cap=(.04, .015))


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .08)
    eh.add_to(s)
    s.add(FLEG, .07).add(SHANK, .010)
    for t in TOE:
        s.add(t, .014)
    s.add(THIGH, .09).add(SHIN, .05).add(PAWS, .03)
    for t in PTOE:
        s.add(t, .010)
    s.add(TAIL, .034)
    return s


def detail(P):
    """Finer triangles in the face, in the toes, around the wing and where the tail leaves the rump."""
    h = np.minimum(eh.detail(P), .042 + np.maximum(1.285 - P[:, 2], 0) * .5)
    f = .0275 + np.maximum(P[:, 2] - .10, 0) * .5 + np.maximum(.72 - P[:, 1], 0) * .5
    t = .020 + np.maximum(np.linalg.norm((P - [.195, -.095, .036]) * [.6, 1, 1], axis=1) - .035, 0) * .6
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .09, 0) * .6
    r = .040 + np.maximum(np.linalg.norm((P - [.03, -.42, .76]) * [1, 1, .8], axis=1) - .07, 0) * .5
    return 1.16 * np.min([h, w, f, t, r], 0)


MESH = dict(h0=.011, chord=.0074, lo=.0165, hi=.118, iters=7, lines=[eh.CREASE.tolist()], tail=(.23, .084), pins=[[0, -.90, .25]] + [FOOT + toe_dir(a) * (l + .019) + [0, 0, -.021] for a, l in TOES])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Head'], 'Root',
            [[0, -.24, .86], [0, -.05, .87], [0, .16, .88], [0, .38, .90], [0, .60, .93], [0, .79, 1.02], [0, .905, 1.14], [0, .995, 1.27], [0, 1.075, 1.30] + HD], HD + [0, 1.30, 1.31])
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.322, 1.072], (0, 0, 1), socket=True)
    r.bone('ChamfronSocket', 'Head', [0, 1.262, 1.560], (0, 0, 1), socket=True)
    r.pair('ReinBit', 'Head', REIN, (0, 0, 1), socket=True)
    r.bone('Jaw', 'Head', eh.HINGE, (0, 1, -.06))
    r.pair('Ear', 'Head', [.120, 1.130, 1.540], (.45, -.55, .70), z=(0, .8, .6))
    r.pair('Eye', 'Head', EYE, GAZE, z=UP)
    r.pair('EyelidUpper', 'Head', EYE, GAZE, z=UP)
    r.pair('EyelidLower', 'Head', EYE, GAZE, z=UP)
    r.pair('Scapula', 'Chest', [.17, .58, 1.06], (.1, .25, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.195, .655, .96], [.221, .845, .60], [.213, .888, .345], [.21, .883, .115]], [.21, .885, .04], pair=True)
    r.pair('FrontFoot', 'FrontPastern', [.21, .885, .035])
    for i, (a, l) in enumerate(TOES):
        r.pair('Talon%d' % (i + 1), 'FrontFoot', FOOT + toe_dir(a) * .055 + [0, 0, .004], toe_dir(a), x=np.cross(toe_dir(a), UP))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.160, -.175, .76], [.193, -.082, .475], [.195, -.302, .282], [.195, -.303, .105]], [.195, -.24, .045], pair=True)
    r.pair('RearFoot', 'RearPastern', [.195, -.235, .045])
    for n, dx in (('Inner', -.034), ('Mid', 0), ('Outer', .034)):
        r.pair('RearToe' + n, 'RearFoot', [.195 + dx, -.150, .040])
    T = [[0, -.325, .852], [0, -.422, .765], [0, -.482, .640], [0, -.530, .480], [0, -.60, .345], [0, -.70, .272], [0, -.80, .250]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(7)], 'Pelvis', T, [0, -.90, .25])
    r.chain(['TailDyn_01', 'TailDyn_02', 'TailDyn_03'], 'Tail_07', [[0, -.875, .252], [0, -.970, .270], [0, -1.065, .320]], [0, -1.150, .400])
    r.chain(['ManeDyn_01', 'ManeDyn_02'], 'Neck_01', [[0, .895, 1.300], [0, .825, 1.215]], [0, .745, 1.145])
    r.chain(['ManeDynSide_*_01', 'ManeDynSide_*_02'], 'Neck_01', [[.208, .985, 1.150], [.243, .920, 1.060]], [.272, .855, .975], pair=True)
    r.chain(['ManeDynBrisket_01', 'ManeDynBrisket_02'], 'Neck_01', [[0, 1.205, 1.09], [0, 1.215, .985]], [0, 1.205, .88])
    wing_bones(r)
    return r.finish()


# ---------------------------------------------------------------- wings
ROOT = np.array([.262, .672, 1.085])
WING = pegasus.WING.larger(1.03, ROOT, 46, primary=.98, shapes=(feathers.FINGER, feathers.LOBE), cuff=.08, covers=3,        # the wing of the winged horses, on the shoulder of the griffin
                           inner=((.276, 102, .325, .102, .004), (.220, 95, .222, .088, .005)))                    # whose innermost feathers stay between both sheets of the arm
WING.least = .006                                            # the round shoulder comes through its sleeve when the wing folds

BROWN, CREAM, DARK = np.eye(3)
_mix = feathers.mix
_row = lambda *a, **k: feathers.row(*a, **dict(dict(warm=.03, vary=.05, blend=(.10, .75)), **k))
# above warm brown up to the front edge, darker towards the tips; below a brown front edge, cream coverts and cream feathers with dark ends (sheet 02)
WING_LOOK = {
    'root': (BROWN, .20, .38),                          # near the shoulder both sides are brown like the body, whose painting runs on over the sleeve
    'coat': dict(mix=(.72, .28, 0), tint=(1.0, .973, .981), ends=(.02, .15)), 'calm': .25, 'cover': dict(line=.0034, root_dark=.20, shaft=.18, blend=(.10, .80)), 'sparse': (.03, .09), 'young': (.62, .02, .34),
    'top': dict(ground=BROWN, ground_tone=.90,
                great=dict(base=_mix(.70, 0, .30), tip=_mix(.90, .06, .04), style=dict(tone=.86, dark=.44)),
                rows=[_row(.740, .094, .330, _mix(.74, 0, .26), _mix(.90, .08, .02), .10, 0, tone=.87, dark=.46, shape=feathers.OVAL),
                      _row(.535, .078, .262, _mix(.84, 0, .16), _mix(.89, .11), .16, .2, 4, tone=.885, dark=.42, shape=feathers.OVAL),
                      _row(.350, .063, .198, _mix(.93, 0, .07), _mix(.91, .09), .24, .6, 9, tone=.905, dark=.36, shaft=.18, shape=feathers.OVAL),
                      _row(.200, .050, .145, _mix(.98, 0, .02), _mix(.93, .07), .36, .3, 17, tone=.925, dark=.28, shaft=.08, splits=0, line=.0018, barbs=.010, root_dark=.20, shape=feathers.OVAL),
                      _row(.088, .040, .105, _mix(1, 0), _mix(.95, .05), .55, .7, 27, tone=.935, dark=.22, shaft=0, splits=0, line=.0015, barbs=.005, root_dark=.12, shape=feathers.OVAL)]),
    'low': dict(ground=BROWN, ground_tone=.90,
                great=dict(base=_mix(.34, .60, .06), tip=_mix(.04, .96), style=dict(tone=.95, dark=.32)),
                rows=[_row(.720, .096, .325, _mix(.26, .74), _mix(.02, .98), .12, 0, tone=.95, dark=.32, shape=feathers.OVAL),
                      _row(.505, .079, .255, _mix(.42, .58), _mix(.10, .90), .22, .2, 4, tone=.945, dark=.32, shape=feathers.OVAL),
                      _row(.320, .063, .190, _mix(.90, .04, .06), _mix(.72, .28), .34, .6, 9, tone=.925, dark=.30, shaft=.18, shape=feathers.OVAL),
                      _row(.180, .050, .138, _mix(.97, 0, .03), _mix(.91, .09), .48, .3, 18, tone=.925, dark=.26, shaft=.08, splits=0, line=.0018, barbs=.010, root_dark=.16, shape=feathers.OVAL),
                      _row(.078, .040, .100, _mix(1, 0), _mix(.95, .05), .68, .7, 28, tone=.935, dark=.20, shaft=0, splits=0, line=.0015, barbs=.005, root_dark=.10, shape=feathers.OVAL)],
                more=[(1.248, .091, 8, .075, .036), (1.212, .097, 12, .072, .036), (1.176, .103, 16, .068, .034)]),
    ('flight', 'primary', 0): dict(colours=[(.0, .82, .04, .14), (.30, .74, .06, .20), (.52, .42, .04, .54), (.72, .06, 0, .94), (1, 0, 0, 1)], tone=.90, splits=3, root=.16),
    ('flight', 'primary', 1): dict(colours=[(.0, .93, .05, .02), (.11, .90, .08, .02), (.20, .34, .64, .02), (.32, .14, .84, .02), (.50, .20, .66, .14), (.66, .14, .16, .70), (.80, .02, 0, .98)], tone=.93, splits=2, root=.12),
    ('flight', 'thumb', 0): dict(colours=[(.0, .92, .02, .06), (.45, .86, .04, .10), (.72, .62, .03, .35), (.92, .22, 0, .78)], tone=.92, covered=.16, splits=1, root=.10),
    ('flight', 'thumb', 1): dict(colours=[(.0, .92, .04, .04), (.30, .88, .06, .06), (.52, .60, .24, .16), (.72, .42, .20, .38), (.92, .18, .02, .80)], tone=.92, covered=.16, splits=1, root=.10),
    ('flight', 'secondary', 0): dict(colours=[(.0, .80, .04, .16), (.50, .76, .06, .18), (.76, .52, .02, .46), (.94, .16, 0, .84)], tone=.90, covered=.50, splits=2, root=.16),
    ('flight', 'secondary', 1): dict(colours=[(.0, .34, .62, .04), (.52, .26, .68, .06), (.74, .40, .30, .30), (.92, .12, .02, .86)], tone=.92, covered=.50, splits=2, root=.14)}


# the feathers on the shoulder, and what the wing colours are in shares of the colour of the coat there
MANTLE = dict(base=_mix(.90, 0, .10), tip=_mix(.96, .04), look=dict(tone=.93, dark=.36, root_dark=.16, vary=.05, warm=.03))
ON_SKIN = ((.9375, .898, .843), (1.16, 1.36, 1.47), (.3625, .383, .431))


def wing_bones(r):
    WING.add_bones(r)


def paint_wings():
    """Weights of the three wing colours (brown, cream, dark tips) and the drawn feathers."""
    return WING.paint(WING_LOOK)


def zones():
    f = lambda i: ['Talon%d_R' % i]
    return [
        HalfTube('trunk', [TRUNK, BREAST, BOSS], ['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03'], soft=.030, joint=.5, width=.78),
        Dome('head', [eh.SKULL, eh.FACE, eh.FOREHEAD, eh.CHEEK, eh.JOWL, eh.THROAT, eh.BROW], ['Head'], soft=.035, bias=.002, centre=[0, 1.165, 1.390], axis=[0, 1, .06], radius=.17, size=1.55),
        Tube('fleg', [FLEG], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R'], soft=.045, joint=.5, width=.62, seam=-90),
        Tube('shank', [SHANK], ['FrontShin_R', 'FrontFetlock_R', 'FrontPastern_R', 'FrontFoot_R'], soft=.010, joint=.3, width=.30, seam=-90),
        *[Tube('toe%d' % i, [TOE[i]], f(i + 1), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.52, seam=-90),
        Dome('paw', [PAWS] + PTOE, ['RearFoot_R'], soft=.015, centre=[.195, -.20, .05], axis=[0, 0, 1], up=[0, 1, 0], radius=.085, half=False),
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(7)], soft=.020, joint=.5, width=.11),
        Hollow('socket', eh.SOCKET, eh.BROW, EYE + GAZE * .02, reach=.080, size=1.55),
    ]


def special(V, W, g, rig):
    """The skin under the lower beak follows the jaw."""
    W = W.copy()
    # below the girth the belly keeps still while the hind legs swing
    r, k = [rig.jidx['RearThigh_R'], rig.jidx['Spine_01']], smoothstep(.0, .13, V[:, 1])
    W[:, r[1]] += W[:, r[0]] * k
    W[:, r[0]] *= 1 - k
    # breast and withers up to the breastplate are one firm piece: neither the forelegs beside them nor the neck above them pull at the straps
    y, z = V[:, 1], V[:, 2]
    for names, k in ((('Scapula_R', 'FrontThigh_R', 'FrontShin_R', 'Scapula_L', 'FrontThigh_L', 'FrontShin_L'), np.maximum(smoothstep(.090, .030, np.abs(V[:, 0])) * (z < .90), smoothstep(.820, .892, z)) * smoothstep(.35, .50, y)),
                     (('Neck_01', 'Neck_02', 'Neck_03'), smoothstep(1.09, .93, z) * smoothstep(.66, .80, y))):
        i = [rig.jidx[n] for n in names]
        m = W[:, i] * k[:, None]
        W[:, i] -= m
        W[:, rig.jidx['Chest']] += m.sum(1)
    j, h = rig.jidx['Jaw'], rig.jidx['Head']
    k = eh.jaw(V)
    m = W[:, h] * k
    W[:, j] += m
    W[:, h] -= m
    return W


# ---------------------------------------------------------------- hard parts
def claws():
    out = []
    box = (.56, .62, .70, .96)
    for i, (a, l) in enumerate(TOES):
        d = toe_dir(a)
        out.append(claw('accents', FOOT + d * (l - .012) + [0, 0, -.017], unit(d + [0, 0, .22]), .086, .0160, .60, segs=5, rings=3, uvbox=box, tag='talon%d' % (i + 1)))
    return out


def solids():
    return eh.beak() + eh.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('talon'):
        return 'Talon%s_R' % t[-1]
    return eh.BONES[t]


# ---------------------------------------------------------------- colours
paint_oral = eh.paint_oral
lid_look = eh.lid_look
BEAK_END = HD + [0, 1.36, 1.285]


def bib(P):
    """Metres inside the white parts: head and neck as in option GB1, and the breast below them (negative = brown)."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    wide = np.interp(z, [.48, .58, .68, .80, .94, 1.06, 1.16, 1.25], [.0, .080, .142, .190, .218, .225, .225, .225])
    front = np.interp(z, [.60, .80, 1.0, 1.12, 1.2], [.74, .80, .90, .98, 1.02])
    breast = np.minimum(wide - x, (y - front) * .7)
    head = (P - [0, .913, 1.343]) @ [0, .636, .772] + .05 * smoothstep(.04, .14, x)          # reaches down to where the ruff covers the neck
    return np.maximum(breast, head)


def zone(P, shift=0.0):
    """Colour weights (cream, muzzle, paw, tawny) of the coat; feathers in front, lion fur behind."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    W = np.zeros((len(P), 4))
    eagle = smoothstep(.02, .46, y + .12 * (z - .85))
    eagle = np.where((z < .62) & (y < .35), 0, eagle)
    W[:, 3] = .97 * (1 - eagle)
    c = smoothstep(-.004, .004, bib(P) + shift)
    under = smoothstep(.70, .60, z) * smoothstep(.34, .16, x) * (y > -.30) * (y < .75) * smoothstep(.36, .50, z)
    W[:, 0] = np.maximum(c, .55 * under * (1 - c))
    W[:, 3] *= 1 - c
    return W


def flow(P):
    """Direction in which feathers and fur grow."""
    d = [k.dist(P) for k in (TRUNK, FLEG, HLEG, TAIL)]
    T = []
    for k, sg in ((TRUNK, -1), (FLEG, 1), (HLEG, 1), (TAIL, 1)):
        T.append(sg * k.T[np.round(k.local(P)[5]).astype(int)])
    T[0] = T[0] + [0, 0, -.22]
    w = np.exp(-np.maximum(np.array(d), -.02) / .022)
    f = sum(a[:, None] * b for a, b in zip(w, T))
    q = P - BEAK_END
    h = smoothstep(.30, .16, np.linalg.norm(P - HD - [0, 1.16, 1.31], axis=1))[:, None] * (P[:, 2:3] > 1.15)
    return unit(unit(f) * (1 - h) + unit(q + [0, 0, -.02]) * h)


def hood(P):
    """The plumage at the back of the head: -1 at its rim behind crown and cheeks, 0 inside it, less than -1 outside."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    k = np.maximum((1.158 - y + .012 * np.sin(x * 70 + 1)) / .085, (1.306 - z + .006 * np.sin(x * 70 + 1)) / .040)
    return np.where((z > 1.17) & (y > .88) & (z + .6 * y > 1.89), np.minimum(k - 1, 0), -9)


def shield(P):
    """The cream feathers of the breast down to between the legs: -1 at their rim, 0 inside."""
    k = bib(P) / .055
    return np.where((P[:, 2] < 1.24) & (P[:, 1] > .45), np.minimum(k - 1, 0), -9)


def yoke(P):
    """The feathers between the wings, from under the collar to the saddle: -1 at their rim, 0 inside."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    k = np.minimum((y - .27) / .07, (z - np.interp(y, [.30, .62, .78, .95], [1.00, 1.00, .955, .915]) + .010 * np.sin(y * 60)) / .060)
    ta, tb, _, tR, arc, _ = TRUNK.local(P)
    t = np.degrees(np.arctan2(np.abs(ta) / tR[:, 0], tb / np.where(tb >= 0, tR[:, 1], tR[:, 2])))
    return np.where((arc < ring_at(-1)[1](t) + .170) & (TRUNK.dist(P) < .06) & (bib(P) < .004), np.minimum(k - 1, 0), -9)


def flank(P):
    """The brown feathers of shoulder, side and upper foreleg, below those of the wing: -1 where they run out into the fur, 0 under the wing."""
    y, z = P[:, 1], P[:, 2]
    k = np.minimum((y + .12 * (z - .85) - .185 + .016 * np.sin(z * 46)) / .34, (z - .410) / .48)
    return np.where((z < 1.10) & (bib(P) < .004) & (np.minimum(TRUNK.dist(P), FLEG.dist(P)) < .05), np.minimum(k - 1, 0), -9)


def paint_body(c, shape, half):
    from ..strokes import Brush, scatter
    P = c.P
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_shank, d_rear = D(FLEG), D(SHANK), D(HLEG, PAWS, *PTOE)
    d_toe = D(*TOE)
    open_ = c.occlusion(shape, lo=.72)
    c.mask[:] = zone(P, -.034)

    # --- single feathers and strokes of fur
    H = HD + [0, 1.16, 1.31]

    def spacing(Q):
        s = np.clip(.0185 + .080 * np.maximum(np.linalg.norm(Q - H, axis=1) - .13, 0), 0, .043)
        s = np.where((Q[:, 1] > .5) & (Q[:, 2] < .85), np.minimum(s, .024 + .045 * np.maximum(Q[:, 2] - .36, 0)), s)
        s = np.minimum(s, .026 + .24 * np.maximum(np.linalg.norm(Q - WING.o, axis=1) - .10, 0))           # smaller towards the root of the wing
        s = np.maximum(s, .031 * smoothstep(H[1] - .02, H[1] - .10, Q[:, 1]) * (Q[:, 2] > 1.24))                    # broad and few at the back of the head
        fur = smoothstep(.42, .10, Q[:, 1] + .12 * (Q[:, 2] - .85))
        return s * (1 - fur) + .040 * fur
    R, N = scatter(half.V, half.F, spacing, seed=4)
    ok = ~((R[:, 1] > .5) & (R[:, 2] < .335)) & (R[:, 2] > .10) & (np.linalg.norm((R - EYE) * [1, 1, 1.15], axis=1) > EYE_R + .008) & (R[:, 1] - HD[1] < 1.285)
    ok &= (np.min([k.dist(R) for k in TOE], 0) > .01)
    ok &= ~((R[:, 1] > .98) & (R[:, 2] > 1.25))                                 # the head is painted by itself
    R, N = R[ok], N[ok]
    F = flow(R)
    F = unit(F - N * (F * N).sum(1, keepdims=True))
    s = spacing(R)
    q = R + F * (s * 1.6)[:, None]                       # colour is decided at the free end
    fur = smoothstep(.36, .14, R[:, 1] + .12 * (R[:, 2] - .85))
    fur = np.maximum(fur, ((R[:, 2] < .62) & (R[:, 1] < .35)) * 1.0)
    W = zone(R, .012 * (hash01(np.arange(len(R)), 3) - .5))
    head = (np.linalg.norm(R - H, axis=1) < .215) & (R[:, 2] > 1.24)
    leg = (R[:, 1] > .5) & (R[:, 2] < .62)
    hem = leg & (R[:, 2] < .45)
    L = np.where(fur > .5, .085, np.where(head, 2.5, 2.45) * s)
    Wd = np.where(fur > .5, .0145, np.where(head, 1.15, 1.18) * s)
    L = np.where(hem, np.maximum(L, .070), L)
    r1, r2, r3 = (hash01(np.arange(len(R)), k) for k in (21, 22, 23))

    def style(i):
        if fur[i] > .5:
            return dict(tone=.90 + .055 * (r1[i] - .5), tip=.03, ink=.16 if r2[i] > .72 else .04, dark=.05, line=.0017, melt=(.05, .75), sharp=1.0, turn=14, warm=.03)
        cream = W[i, 0] > .5
        st = dict(tone=(.94 if cream else .90) + (.05 if cream else .075) * (r1[i] - .5), tip=.05, points=1 + int(r2[i] * 2.7), ink=.42 if cream else .34, dark=.24 if cream else .17,
                  line=.0024, melt=(.06, .52), turn=11, warm=.05, inkc=(.62, .51, .44) if cream else (.48, .40, .38))
        if head[i]:
            seam = .3 + .7 * float(smoothstep(.006, .022, abs(R[i, 0])))                                              # the ones that both halves share would show as a spot
            st.update(line=.0016, ink=st['ink'] * .50 * seam, dark=st['dark'] * .34 * seam, points=1 + int(r2[i] * 1.6))
        if hem[i]:
            st.update(ink=.34, dark=.22, points=1)
        elif r3[i] < (.25 if cream else .48):              # many are only hinted at
            st.update(ink=st['ink'] * .25, dark=st['dark'] * .3)
        return st
    brush = Brush(c)
    brush.lay(R, N, F, L, Wd, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=2)
    calm = (smoothstep(1.03, 1.10, y) * smoothstep(1.19, 1.24, z))[:, None]                      # the head is plain white
    c.tone[:] = c.tone * (1 - calm) + np.array([1.0, .995, .99]) * calm

    side = Plumage(P, c.N, flank, flow, lambda k: (.112 - .044 * k, .045 - .016 * k), look=dict(MANTLE['look'], dark=.30, root_dark=.12), seed=14)
    side.paint(c, ((.900, .868, .826), (.952, .925, .880)), line=.0017, mask=(0, 0, 0, 0), keep=lambda P: .42 + .58 * smoothstep(-.42, -.06, flank(P)))
    front = Plumage(P, c.N, shield, flow, lambda k: (.078 + .030 * k, .034 + .010 * k), look=dict(tone=.97, dark=.34, rim=.02, root_dark=.08, ink=(.62, .50, .43), shaft=.05, barbs=.008), seed=5)
    front.paint(c, ((.97, .945, .915), (.995, .985, .965)), line=.0021, mask=(1, 0, 0, 0))
    back = Plumage(P, c.N, hood, flow, lambda k: (.062 + .050 * k, .027 + .016 * k), look=dict(tone=.985, dark=.26, rim=.02, root_dark=.05, ink=(.66, .57, .52), shaft=.06, barbs=.006), seed=11)
    back.paint(c, ((.975, .96, .95), (1.0, .995, .99)))
    between = Plumage(P, c.N, yoke, flow, lambda k: (.058 + .018 * k, .025 + .008 * k), look=dict(MANTLE['look'], shaft=.10), seed=8)
    between.paint(c, ((.880, .847, .802), (.946, .916, .868)), line=.0017, mask=(0, 0, 0, 0))

    # --- soft hollows and muscles
    c.draw(smoothstep(.95, .25, open_) * .65 * (1 - .92 * calm[:, 0]), (.66, .57, .54))
    ridge = c.ridges(shape)
    c.tone *= 1 + (.055 * smoothstep(.25, .75, ridge) - .02)[:, None]

    # --- scaled legs: broad plates in front, small scales at the sides
    ink = (.50, .33, .26)
    q = P - [.212, .888, 0]
    ga = np.degrees(np.arctan2(np.abs(P[:, 0]) - .212, q[:, 1]))
    saw = np.abs(np.mod(ga / 360 * 9, 1) - .5) * 2                      # 0 at the point of a feather, 1 between two
    hem = .300 + .040 * saw ** 1.4 + .008 * np.sin(np.radians(ga * 2 + 40))
    gold = (y > .55) & (z < np.minimum(.42, hem)) & (np.minimum(d_shank, d_toe) < .02)
    c.mask[gold] = [0, 0, 1, 0]
    c.ilm[gold, 2] = .45
    c.tone[gold] = .90
    sa, sb, _, sR, sarc, _ = SHANK.local(P)
    ang = np.degrees(np.arctan2(sa / sR[:, 0], sb / sR[:, 1]))
    on = gold & (d_shank < d_toe)
    k = sarc / .0235 + .0016 * np.abs(ang) ** 1.2 * .12
    plate, fr = np.mod(k, 1), np.abs(ang) < 60
    c.draw(np.where(on & fr, np.maximum(smoothstep(.11, .03, plate), smoothstep(5, 1.5, np.abs(np.abs(ang) - 60))), 0) * .46, ink)
    c.tone *= 1 + np.where(on & fr, .09 * smoothstep(.15, .5, plate) - .05 * smoothstep(.6, 1, plate), 0)[:, None]
    sc = Plumage_(SHANK, 6, P)
    c.draw(np.where(on & ~fr, smoothstep(.0028, .0008, sc.rim), 0) * .36, ink)
    gi = np.flatnonzero(gold & (d_toe < d_shank + .01))
    far = np.stack([t_.dist(P[gi]) for t_ in TOE], 1)
    whose, gap = far.argmin(1), np.diff(np.sort(far, axis=1)[:, :2], axis=1)[:, 0]
    out_ = smoothstep(.030, .055, np.linalg.norm(P[gi, :2] * [[1, 1]] - FOOT[:2] * np.where(P[gi, :1] < 0, [[-1, 1]], [[1, 1]]), axis=1))       # not where they meet under the foot
    lines, tone, sole = np.zeros(len(P)), np.zeros(len(P)), np.zeros(len(P))
    for j, t_ in enumerate(TOE):
        m = whose == j
        i = gi[m]
        ta, tb, _, tR, tarc, _ = t_.local(P[i])
        g = np.abs(np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1])))
        here = smoothstep(.004, -.002, far[m, j] - d_shank[i]) * out_[m]
        top, pl = smoothstep(70, 64, g), np.mod(tarc / .0205, 1)                                               # broad plates on top
        lines[i] = np.maximum(smoothstep(.12, .03, pl) * top, smoothstep(7, 2, np.abs(g - 67))) * here * .50
        tone[i] = (.10 * smoothstep(.15, .5, pl) - .05 * smoothstep(.6, 1, pl)) * top * here
        pad = np.abs(np.mod(tarc / .034 + .2, 1) - .5) * 2                                                     # soft pads below: 0 in the middle of one, 1 between two
        under = smoothstep(108, 122, g) * here
        sole[i] = under * (.42 + .30 * smoothstep(.62, .95, pad))
        lines[i] = np.maximum(lines[i], under * smoothstep(.90, .98, pad) * .40)
    lines[gi] = np.maximum(lines[gi], smoothstep(.0040, .0012, gap) * out_ * smoothstep(.006, 0, far.min(1) - d_shank[gi]) * .45)     # and a line where two toes part
    c.draw(lines, ink)
    c.tone *= 1 + tone[:, None]
    c.draw(sole, (.80, .66, .57))
    c.draw(np.where(gold, smoothstep(.95, .35, open_), 0) * .6, (.70, .52, .44))
    c.draw(np.where(gold, smoothstep(.030, .002, hem - z), 0) * .55, (.62, .46, .40))   # shadow of the leg feathers
    ring = (y > .55) & (np.abs(z - hem) < .03) & (d_shank < .03)
    c.draw(np.where(ring, smoothstep(.0040, .0012, np.abs(z - hem) * .7), 0) * .60, (.44, .32, .28))
    c.draw(np.where(ring & (z > hem), smoothstep(.10, .02, 1 - saw) * smoothstep(.022, .004, z - hem), 0) * .35, (.52, .40, .35))

    # --- paws: lines between the toes, and a short curve where each of them leaves the paw
    k = np.flatnonzero((d_rear < .02) & (z < .09) & (y > -.20))
    toe = np.sort(np.stack([q.dist(P[k]) for q in PTOE], 1), 1)
    line_ = np.maximum(smoothstep(.0052, .0016, toe[:, 1] - toe[:, 0]) * smoothstep(-.170, -.125, y[k]),
                       smoothstep(.0046, .0014, np.abs(toe[:, 0] - PAWS.dist(P[k]))) * smoothstep(.066, .044, z[k]))
    lines = np.zeros(len(P))
    lines[k] = line_
    c.draw(lines * .74, (.48, .33, .28))

    # --- and their dark pads: one under each toe, a broad one behind them, and the heel, which also shows from behind
    k = np.flatnonzero((d_rear < .02) & (z < .06) & (y < .0))
    X, Y = np.abs(P[k, 0]) - .195, P[k, 1]
    down = smoothstep(-.20, -.50, c.N[k, 2])
    oval = lambda px, py, a, b: np.hypot((X - px) / a, (Y - py) / b)
    near = np.minimum.reduce([oval(dx, py + .002, .0155, .0215) for dx, py in PAW] + [oval(0, -.205, .046, .034) + .10 * np.cos(3 * np.arctan2(X, Y + .205))])
    heel = oval(0, -.288, .042, .034)
    pad, rim = np.zeros(len(P)), np.zeros(len(P))
    pad[k] = np.maximum(smoothstep(1.05, .93, near) * down, smoothstep(1.05, .93, heel) * smoothstep(.030, .020, z[k]) * smoothstep(.1, -.15, c.N[k, 2]))
    rim[k] = np.maximum(smoothstep(.16, .04, np.abs(near - 1.02)) * down, smoothstep(.14, .04, np.abs(heel - 1.02)) * smoothstep(.034, .024, z[k]) * smoothstep(.1, -.15, c.N[k, 2]))
    c.draw(pad * .80, (.50, .36, .34))
    c.draw(rim * .45, (.45, .32, .28))

    # --- the tail leaves the rump in a crease that is drawn at its sides, with a short furrow beside it
    near = np.flatnonzero((y < -.33) & (z > .60) & (z < .87) & (np.abs(D(TAIL) - D(TRUNK, HLEG)) < .020))
    crease, soft = np.zeros(len(P)), np.zeros(len(P))
    gap = np.abs(TAIL.dist(P[near]) - np.minimum(TRUNK.dist(P[near]), HLEG.dist(P[near])))
    crease[near], soft[near] = smoothstep(.0042, .0016, gap), smoothstep(.018, .002, gap)
    beside = smoothstep(.850, .790, z) * smoothstep(.61, .68, z)
    c.draw(soft * beside * .40, (.70, .58, .50))
    c.draw(crease * beside * .66, (.50, .36, .32))
    k = np.clip((.812 - z) / .085, 0, 1)
    c.draw(np.where((y < -.33) & (z > .70) & (z < .84), smoothstep(.0040, .0014, np.abs(x - (.078 - .024 * k)) / np.maximum(np.sin(np.pi * k), .05) ** .5), 0) * (k > 0) * (k < 1) * .58, (.52, .38, .34))

    breast = (c.mask[:, 0] * (1 - smoothstep(1.16, 1.26, z + .25 * (y - 1.1))))[:, None]
    c.tone *= 1 - breast * (1 - np.array([.975, .962, .945]))

    eh.paint_face(c)

    if WING.seam is not None:                                   # the feathers of the shoulder run on over the root of the wing
        side = np.where(P[:, :1] < 0, -1.0, 1.0) * [1, 0, 0] + [0, 1, 1]
        WING.mantle = Mantle(WING, P * side, c.N * side, **MANTLE)
        WING.mantle.on_skin(c, ON_SKIN)

    # --- under the ruff: the same plumage in the shade of its feathers
    ta, tb, _, tR, arc, _ = TRUNK.local(P)
    t = np.degrees(np.arctan2(np.abs(ta) / tR[:, 0], tb / np.where(tb >= 0, tR[:, 1], tR[:, 2])))
    lo, hi = ring_at(-1)[1](t), ring_at(0)[0](t) - .030
    notch = lo + .60 * (ring_at(-1)[0](t) - lo)                    # so far up one may look between the feathers of the last ring: there the plumage of breast and back goes on
    near = (TRUNK.dist(P) < .06) & (y > .70)
    k = (smoothstep(notch, notch + .030, arc) * smoothstep(hi + .012, hi - .004, arc) * near)[:, None]
    gold = smoothstep(ring_at(0)[1](t) + .010, ring_at(0)[1](t) - .030, arc)[:, None] * k                       # creamy where the golden rings lie over it
    c.tone[:] = c.tone * (1 - k) + (np.array([.95, .93, .90]) * (1 - gold) + np.array([.90, .83, .72]) * gold) * k
    c.mask[:, 0] = np.maximum(c.mask[:, 0], k[:, 0])
    c.mask[:, 3] *= 1 - k[:, 0]
    c.draw(smoothstep(lo - .012, lo + .050, arc) * (1 - k[:, 0]) * smoothstep(hi, hi - .05, arc) * near * .34, (.74, .67, .62))      # the ring throws its shade on them

    # the rest of the stocking slider colours the legs further up
    leg_ = np.where(d_leg < .03, np.clip(.50 - (z - .36) * 1.1, 0, .5), np.where(d_rear < .03, np.clip(.50 - z * .80, 0, .5), 0))
    c.mask[:, 2] = np.where(c.mask[:, 2] < .5, leg_, c.mask[:, 2])
    c.tone[:] = np.clip(c.tone, 0, 1)


def outline(V):
    """No ink line behind the ridge of the brow: from the side it would run across the forehead like a scratch."""
    return 1 - smoothstep(.034, .018, eh.BROW.dist(V)) * (V[:, 1] > 1.21)


def Plumage_(line, n, P):
    from ..paint import Rows, Plumage
    return Plumage(Rows(line, n, 1.0, start='begin', full=True), P, reach=1.35, point=.2, jitter=0, sharp=2, width=1.05)


def paint_accents(res=1024):
    """Mask (R claws, G horn) and shading of beak and claws. Drawn on the +X half and mirrored."""
    v, u = (np.indices((res, res)) + .5) / res
    A, T = np.zeros((res, res, 4)), np.ones((res, res, 3))
    A[..., 3] = 1
    horn = v < .5
    A[..., 0], A[..., 1] = np.where(horn, 0, 1.0), np.where(horn, 1.0, 0)
    eh.paint_beak(A, T, u, v)
    # claws: dark horn with a light along the back
    c, l = np.clip((u - .56) / .14, 0, 1), np.clip((v - .62) / .34, 0, 1)
    claw_ = (.62 + .50 * np.exp(-((c - .72) / .20) ** 2)) * (1 - .22 * l)
    claw_ = claw_ * (1 - .35 * smoothstep(.10, .0, l))
    T = np.where(horn[..., None], T, claw_[..., None] * [1, .97, .95])
    for B in (A, T):
        B[:, :res // 2] = B[:, res // 2:][:, ::-1]
    return np.round(A * 255).astype(np.uint8), np.round(np.clip(T, 0, 1) * 255).astype(np.uint8)


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .224, 1.122])
STIRRUP = np.array([.337, .300, .560])                # hangs as far below the seat as on the horses, so that the princess sits as on them
SEAT = [(-.135, .022, .148, .080), (-.120, .050, .165, .088), (-.070, -.002, .188, .073), (.000, -.037, .206, .059), (.100, -.041, .208, .060),
        (.160, -.014, .180, .070), (.191, .036, .132, .080), (.206, .022, .118, .072)]
GIRTH = .300                                          # close behind the elbows
BIT = np.array([.131, 1.212, 1.318])
REIN = np.array([.1420, 1.1977, 1.3150])              # behind the rear of the ring's wire, which hides the cut end of the rein
# breastplate: places and heights at the side, then angles (0 = middle of the breast) and heights in front; between the root of the wing and the forelegs
REAR = dict(y=-.17, line=((44, .846), (90, .806), (122, .7604), (150, .716), (180, .6915)), half=.0195, rows=(44, 66, 88, 110, 130, 145, 158, 180), boss=97,     # seen from an
            hold=((130, .9), (145, .8), (158, .3), (180, .1)))      # upright line at this y: degrees from the front and heights, half width, rows, place of the boss, share of the thighs
STRAP = ((.391, .934), (.445, .936), (.545, .935), (.645, .928), (.725, .921)), (64, 48, 32, 16, 0), (.916, .890, .848, .805, .768)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.281, 1.080), .775, columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(GIRTH, off=.0016)                             # its belly breathes when it calls
    t.stirrups(STIRRUP, .290)
    # breastplate: from the pad under the wings to a medal on the breast, and from there between the forelegs to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .80, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), ((0.0, .085, 1.0), (.0120, .0235, .0235)), look='edged', rows=13, thick=.0055, scale=.42, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .09, .15), (.0145, .0165, .0170, .004)), drawn=dict(buckle=.27, studs=.046))
    t.disc('dee', side[0] + [0, .006, 0], .0130, .0060, 7, look='knob', lift=.0205)       # a golden button holds its end on the flap
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .74, .80], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .80] for y in (.68, .56, .44, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0165, lift=.0015, scale=.40)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0046, look='gem')
    # rear strap: from the pad round the hip to below the tail, held by a strap over the croup; a gold boss where they meet
    from ..saddlery import around_hips
    axis = np.array([0, REAR['y'], 0])
    with t.on_thighs():
        rows, fine, z, low_ = around_hips(t, axis, REAR['line'], REAR['half'], REAR['rows'], flat=152, hold=REAR['hold'])
        t.tack.now = 'hips'
        t.pair(lambda: t.tack.ribbon(rows, .0050, 'leather', 'edged', box=False, ends=(False, False), slope=.0012, scale=.42, studs=.055))
        at = np.radians(REAR['boss'])
        knot = axis + [0, 0, np.interp(at, fine, z)] + np.array([np.sin(at), np.cos(at), 0]) * np.interp(at, fine, low_)
        over_ = fit.cast([[0, knot[1] + .01, q] for q in (knot[2] + .01, .86, .91)], [1, 0, 0])[0]
        ridge = fit.cast([[x_, knot[1] + .012, .80] for x_ in (.100, .050, 0.0)], [0, 0, 1])[0]
        croup = np.vstack([over_, ridge])
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(croup, axis=0), axis=1))]
        bends = np.interp([-.208, -.178, -.138, -.097], -croup[:, 0], far / far[-1])           # its rows lie where the back itself bends, so that no daylight shows below it
        t.belt('croup', croup, .0180, look='edged', ts=np.r_[0, bends, 1], lift=.0020, thick=.0050, scale=.42, middle=(False, True), drawn=dict(studs=.055), hug=.0018)
        t.disc('boss', knot, .0290, .0090, 8, look='knob', lift=.0095)
    # bridle: over the crown and down behind the eye to the ring at the corner of the beak, with a stone on the forehead
    a = np.radians([0, 20, 40, 58, 75, 90])
    top = fit.cast([0, 1.166, 1.430], np.stack([np.sin(a), 0 * a + .03, np.cos(a)], 1))[0]
    low = fit.cast([[0, y, z] for y, z in ((1.193, 1.345), (1.184, 1.368), (1.177, 1.396))], [1, 0, 0])[0]
    tied = t.hoop('bit', BIT - [.008, 0, 0], .0215, .0046, off=.0075, bone='Head', count=10)
    t.belt('crown', np.vstack([low, top[::-1]]), .0102, look='cheek', rows=10, middle=(False, True), bone='Head', tied=tied)
    brow = fit.cast(np.array([[0, 1.350, 1.45], [.036, 1.325, 1.45], [.070, 1.276, 1.45], [.099, 1.223, 1.45], [.122, 1.177, 1.45]]), [0, 0, 1])[0]
    t.belt('brow', brow, .0110, 'metal', 'brow', rows=5, middle=(True, False), bone='Head')
    t.plate('jewel', fit.cast([[0, 1.364, 1.44]], [0, 0, 1])[0][0], 'diadem', .0040, .0060, up=(0, -.7, .7), lift=.0035, bone='Head', look='gem', bend=.95)
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest', 'dee', 'hips', 'croup', 'boss')} | {k: 'bridle' for k in ('crown', 'bit', 'brow', 'jewel')})


# ---------------------------------------------------------------- neck, golden collar, cheeks, ears and tail tuft
#        root and points along the neck (nape, throat), height of the points above the skin (nape, side, throat), its feathers, and how they are drawn. Each ring begins
#        well above the notches of the one before; the white feathers of the neck are those of option GB1, the golden collar below them is that of sheet 08
RINGS = (dict(root=(1.705, 1.700), end=(1.500, 1.475), lift=(.013, .037, .026), row=collar.Row(9, .35, 3, 1.3, (.40, .72)), look=collar.WHITE),
         dict(root=(1.645, 1.640), end=(1.405, 1.425), lift=(.012, .030, .018), row=collar.Row(10, .46, 1, 1.1, (.40, .72)), look=dict(collar.GOLD, tone=(.92, .46), tip=.12)),
         dict(root=(1.545, 1.560), end=(1.300, 1.370), lift=(.012, .027, .020), row=collar.Row(11, .47, 2, 1.1, (.40, .72)), look=dict(collar.GOLD, tone=(.60, .14), tip=.20)),
         dict(root=(1.440, 1.500), end=(1.195, 1.315), lift=(.012, .024, .022), row=collar.Row(11, .47, 4, 1.1, (.40, .72)), look=dict(collar.GOLD, tone=(.34, .0), tip=.30)))
RING_BACK = (0, 0, .014, .048)
STRIP = [(0, .170 * i, 1, .170 * (i + 1)) for i in range(len(RINGS))]
EAR_STRIP, CHEEK_STRIP = (.0, .690, .275, 1.0), (.285, .690, .600, 1.0)
TUFT_STRIP = (.615, .700, .865, .990)
TUFT = [[0, -.830, .2505], [0, -.882, .2525], [.003, -.940, .270], [.009, -.990, .300], [.013, -1.030, .340], [.008, -1.060, .386], [-.006, -1.084, .430], [-.026, -1.114, .466]]
#        along the tuft: half its height and half its width. It swells out of the tail and closes in a long point, as on sheet 02
TUFT_SIZE = ((0, .0285, .0285), (.10, .0335, .0320), (.22, .0520, .0460), (.35, .0690, .0600), (.49, .0720, .0625), (.63, .0610, .0530), (.77, .0420, .0365), (.90, .0190, .0165), (1, 0, 0))
# ends of hair along its outline: angle from its upper side, where they leave the tuft and where they end along it, how far their points stand off
TUFT_ENDS = ((10, .30, .67, .011), (-22, .55, .93, .009), (78, .26, .62, .011), (116, .52, .90, .009), (-74, .46, .82, .010), (-108, .20, .54, .011), (178, .30, .68, .012), (152, .56, .92, .009))


def ring_at(i):
    """Where a ring begins and ends along the neck at every angle: shorter where the shoulder of the wing stands out."""
    ease = lambda ab: lambda t: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    back = lambda t: RING_BACK[i] * np.exp(-((t - 66) / 24) ** 2)
    root, end = ease(RINGS[i]['root']), ease(RINGS[i]['end'])
    low = lambda t: (.075, .050, .010, 0)[i] * np.exp(-((t - 112) / 42) ** 4)                       # the white ones begin below the fringe of the cheek and the ring of the bit
    return lambda t: root(t) + .4 * back(t) - low(t), lambda t: end(t) + back(t)


def mane(fit, rig):
    from .. import plumes
    skin, out, J = fit.skin, [], rig.jidx
    for i, r in enumerate(RINGS):
        a, b, c = r['lift']
        lift = lambda t: a + (b - a) * smoothstep(0, 80, t) + (c - b) * smoothstep(100, 180, t)
        p, t, k, foot = collar.ring(skin, TRUNK, r['row'], *ring_at(i), lift, plumes.inner(STRIP[i]))
        p.W = skin.weights(foot)
        nape, throat = smoothstep(62, 28, t), smoothstep(112, 142, t)
        q = .40 * k ** 1.6
        for zone, w in (('ManeDyn', nape), ('ManeDynBrisket', throat), ('ManeDynSide_R', 1 - nape - throat)):
            z = q * w
            p.W[:, J[zone + '_01']] += z * (1 - k)
            p.W[:, J[zone + '_02']] += z * k
        p.W /= p.W.sum(1, keepdims=True)
        m = p.mirrored(rig.twin)
        m.uv = p.uv.copy()
        out += [p, m]
    for p, bone in ((eh.ears(plumes.inner(EAR_STRIP)), 'Ear_R'), (eh.cheeks(plumes.inner(CHEEK_STRIP)), 'Head')):
        p.W = rig.one(bone, len(p.V))
        out += fit.pair(p)
    return out + tuft(rig)


def tuft(rig):
    """Tail tuft: a flame that grows out of the tail in points, with a few ends of hair that leave its outline."""
    C = spline_(TUFT, 16)
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    at = lambda q: np.stack([np.interp(q, far / far[-1], C[:, j]) for j in range(3)], -1)
    k, high, wide = np.array(TUFT_SIZE).T
    out, (u0, v0, u1, v1) = [collar.flame(at(k), high, wide, TUFT_STRIP, root=.016)], TUFT_STRIP
    for a, q0, q1, off in TUFT_ENDS:
        q = np.array([q0, q1])
        t = unit(at(q + .03) - at(q - .03))
        up = unit(np.cross([1.0, 0, 0], t))
        up *= np.sign(up[:, 2:])
        side = np.cross(t, up)
        side *= np.sign(side[:, :1])
        c, s = np.cos(np.radians(a)), np.sin(np.radians(a))
        o, r = c * up + s * side, np.hypot(c * np.interp(q, k, high), s * np.interp(q, k, wide))
        u = u0 + (u1 - u0) * np.clip(abs(a) / 180, .12, .88)
        foot, tip = at(q) + o * np.array([r[0] - .007, r[1] + off])[:, None]
        out.append(collar.hair_end(foot, tip, o[0], .021, .014, ((u, v0 + (v1 - v0) * q0), (u, v0 + (v1 - v0) * min(q1 + .04, .98)), .10 * (u1 - u0))))
    for p in out:
        p.W = rig.along(p.V, ['Tail_07', 'TailDyn_01', 'TailDyn_02', 'TailDyn_03'], .06, C[-1])
    return out


def spline_(P, n=8):
    from ..shapes import spline
    return spline(np.asarray(P, float), n)


def paint_mane():
    """Strand picture: white feathers on the neck, golden ones on the collar, ears that turn from white to pale gold, brown locks for the tail."""
    from .. import plumes
    size = lambda r: (.60, .5 * (r['root'][0] - r['end'][0] + r['root'][1] - r['end'][1]))
    return plumes.picture([(STRIP[i], lambda k, i=i, r=r: collar.draw(k, r['row'], r['look'], size(r), i)) for i, r in enumerate(RINGS)] + [(EAR_STRIP, eh.draw_ears), (CHEEK_STRIP, eh.draw_cheeks)]
                          + [(TUFT_STRIP, collar.draw_flame)])


# ---------------------------------------------------------------- movement
MOVE = dict(
    # the arm stays above the knee of the princess; at rest and in the dive the wings lie as on the winged horses
    beat=pegasus.MOVE['beat'], rise_back=pegasus.MOVE['rise_back'],
    fold=dict(pegasus.MOVE['fold'], E=ROOT + (pegasus.MOVE['fold']['E'] - pegasus.WING.o) * 1.03, W=ROOT + (pegasus.MOVE['fold']['W'] - pegasus.WING.o) * 1.03, fan=[(q[0] * 1.03, *q[1:]) for q in pegasus.MOVE['fold']['fan']],
              trim=((-.8, .4), (1.9, .4), (5.8, .9), (9, 1.3), (3.4, 1.1), (4.2, 2), (6.7, 2.7), (6.1, -.1), (4.2, -1.5), (.1, -1.7), (1, -.8))),
    stoop=dict(pegasus.MOVE['stoop'], E=ROOT + (pegasus.MOVE['stoop']['E'] - pegasus.WING.o) * 1.03, W=ROOT + (pegasus.MOVE['stoop']['W'] - pegasus.WING.o) * 1.03, fan=[(q[0] * 1.03, *q[1:]) for q in pegasus.MOVE['stoop']['fan']]),
    front_foot=('FrontFoot', 30.0, -10.0), rear_foot=('RearFoot', 40.0, -60.0), front_fast=(45, -48, -77, -82),
    front_call=(50, 58, 58, 50), rear_call=(20, -40, -10, -6), foot_call=108.0,
    toes=[('Talon%d' % (i + 1), np.cross(toe_dir(a), UP)) for i, (a, l) in enumerate(TOES)])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
