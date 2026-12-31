"""Suncrest Griffin: eagle front, lion back (sheets gate_a_ref_02 and option GB1)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..parts import tube, claw
from ..rig import Rig
from ..skin import HalfTube, Tube, Dome, Hollow
from ..uvpaint import shingles, smoothstep, hash01
from .. import feathers
from .. import eaglehead as eh
from . import pegasus
from ..tack import loop, GOLD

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
TRUNK = Loft([[0, -.35, .775, .085, .105, .10], [0, -.24, .79, .168, .200, .150], [0, -.08, .80, .205, .203, .155],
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
HLEG = Loft([[.13, -.19, .84, .085, .16, .15], [.165, -.165, .70, .112, .19, .180], [.190, -.095, .55, .100, .150, .130], [.195, -.085, .455, .080, .098, .092],
             [.195, -.180, .365, .060, .070, .068], [.195, -.300, .285, .050, .058, .056], [.195, -.315, .19, .046, .052, .050], [.195, -.285, .10, .053, .055, .055]], cap=(.08, .04))
PAWS = Ellipsoid([.195, -.205, .058], [.072, .115, .056])
PTOE = [Ellipsoid([.195 + dx, y, .036], [.0225, .040, .035]) for dx, y in PAW]
TAIL = Loft([[0, -.28, .900, .055], [0, -.395, .830, .042], [0, -.475, .665, .033], [0, -.533, .475, .029], [0, -.62, .325, .026], [0, -.75, .255, .024],
             [0, -.88, .25, .022]], cap=(.04, .015))


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .08).add(STUMP, .08)
    eh.add_to(s)
    s.add(FLEG, .07).add(SHANK, .010)
    for t in TOE:
        s.add(t, .014)
    s.add(HLEG, .06).add(PAWS, .03)
    for t in PTOE:
        s.add(t, .010)
    s.add(TAIL, .05)
    return s


def detail(P):
    """Finer triangles in the face and in the toes."""
    h = np.minimum(eh.detail(P), .042 + np.maximum(1.285 - P[:, 2], 0) * .5)
    f = .0275 + np.maximum(P[:, 2] - .10, 0) * .5 + np.maximum(.72 - P[:, 1], 0) * .5
    t = .020 + np.maximum(np.linalg.norm((P - [.195, -.095, .036]) * [.6, 1, 1], axis=1) - .035, 0) * .6
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .09, 0) * .6
    return 1.10 * np.minimum(np.minimum(h, w), np.minimum(f, t))


MESH = dict(h0=.011, chord=.0074, lo=.0165, hi=.118, iters=7, lines=[eh.CREASE.tolist()], pins=[[0, -.90, .25]] + [FOOT + toe_dir(a) * (l + .019) + [0, 0, -.021] for a, l in TOES])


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
    r.pair('ReinBit', 'Head', BIT, (0, 0, 1), socket=True)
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
    T = [[0, -.325, .875], [0, -.425, .785], [0, -.482, .640], [0, -.530, .480], [0, -.60, .345], [0, -.70, .272], [0, -.80, .250]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(7)], 'Pelvis', T, [0, -.90, .25])
    r.chain(['TailDyn_01', 'TailDyn_02', 'TailDyn_03'], 'Tail_07', [[0, -.875, .251], [0, -.975, .258], [0, -1.075, .297]], [0, -1.165, .372])
    r.chain(['ManeDyn_01', 'ManeDyn_02'], 'Neck_01', [[0, .895, 1.300], [0, .825, 1.215]], [0, .745, 1.145])
    r.chain(['ManeDynSide_*_01', 'ManeDynSide_*_02'], 'Neck_01', [[.208, .985, 1.150], [.243, .920, 1.060]], [.272, .855, .975], pair=True)
    r.chain(['ManeDynBrisket_01', 'ManeDynBrisket_02'], 'Neck_01', [[0, 1.205, 1.09], [0, 1.215, .985]], [0, 1.205, .88])
    wing_bones(r)
    return r.finish()


# ---------------------------------------------------------------- wings
ROOT = np.array([.262, .672, 1.085])
WING = pegasus.WING.larger(1.03, ROOT, 46, primary=.98)        # the wing of the winged horses, on the shoulder of the griffin

# the shoulder runs on into the wing: the plumage of the body covers the root of the arm and bends with it
STUMP = Loft([[*WING.at(-.17, -.010, -.030), .165, .100, .120], [*WING.at(-.09, -.006, -.014), .128, .084, .096], [*WING.at(-.02, .000, -.002), .096, .064, .068],
              [*WING.at(.026, .002, .001), .074, .049, .049], [*WING.at(.055, .004, .002), .056, .036, .034]], side=(0, -1, 0), cap=(.04, .014))

BROWN, CREAM, DARK = np.eye(3)
_mix = feathers.mix
_row = lambda *a, **k: feathers.row(*a, **dict(dict(warm=.03, vary=.05, blend=(.10, .75)), **k))
# above warm brown up to the front edge, darker towards the tips; below a brown front edge, cream coverts and cream feathers with dark ends (sheet 02)
WING_LOOK = {
    'root': (BROWN, .16, .34),                          # near the shoulder both sides are brown like the body
    'top': dict(ground=BROWN, ground_tone=.78,
                great=dict(base=_mix(.70, 0, .30), tip=_mix(.90, .06, .04), style=dict(tone=.86, dark=.40)),
                rows=[_row(.735, .070, .270, _mix(.74, 0, .26), _mix(.90, .08, .02), .10, 0, tone=.87, dark=.42),
                      _row(.585, .060, .225, _mix(.82, 0, .18), _mix(.88, .12), .18, .2, 3, tone=.88, dark=.40),
                      _row(.445, .051, .185, _mix(.90, 0, .10), _mix(.90, .10), .28, .6, 7, tone=.90, dark=.34, shaft=.2),
                      _row(.320, .044, .150, _mix(.96, 0, .04), _mix(.92, .08), .42, .3, 13, tone=.92, dark=.28, shaft=.10, splits=0, line=.0017, barbs=.012),
                      _row(.205, .038, .120, _mix(1, 0), _mix(.94, .06), .60, .7, 20, tone=.93, dark=.22, shaft=0, splits=0, line=.0015, barbs=.008),
                      _row(.105, .033, .095, _mix(1, 0), _mix(.96, .04), .80, .4, 28, tone=.94, dark=.16, shaft=0, splits=0, line=.0013, barbs=0)]),
    'low': dict(ground=BROWN, ground_tone=.80,
                great=dict(base=_mix(.34, .60, .06), tip=_mix(.04, .96), style=dict(tone=.95, dark=.30)),
                rows=[_row(.710, .072, .270, _mix(.26, .74), _mix(.02, .98), .12, 0, tone=.95, dark=.30),
                      _row(.545, .061, .220, _mix(.42, .58), _mix(.10, .90), .26, .2, 3, tone=.94, dark=.30),
                      _row(.400, .051, .175, _mix(.90, .04, .06), _mix(.72, .28), .40, .6, 7, tone=.92, dark=.28, shaft=.2),
                      _row(.280, .043, .140, _mix(.96, 0, .04), _mix(.90, .10), .58, .3, 14, tone=.92, dark=.26, shaft=.10, splits=0, line=.0017, barbs=.012),
                      _row(.175, .037, .110, _mix(1, 0), _mix(.94, .06), .78, .7, 22, tone=.93, dark=.20, shaft=0, splits=0, line=.0015, barbs=.008),
                      _row(.088, .032, .085, _mix(1, 0), _mix(.96, .04), .90, .4, 30, tone=.94, dark=.14, shaft=0, splits=0, line=.0013, barbs=0)]),
    ('flight', 'primary', 0): dict(colours=[(.0, .82, .04, .14), (.30, .74, .06, .20), (.52, .42, .04, .54), (.72, .06, 0, .94), (1, 0, 0, 1)], tone=.90, splits=3, root=.16),
    ('flight', 'primary', 1): dict(colours=[(.0, .30, .68, .02), (.32, .14, .84, .02), (.50, .20, .66, .14), (.66, .14, .16, .70), (.80, .02, 0, .98)], tone=.93, splits=2, root=.12),
    ('flight', 'secondary', 0): dict(colours=[(.0, .80, .04, .16), (.50, .76, .06, .18), (.76, .52, .02, .46), (.94, .16, 0, .84)], tone=.90, covered=.50, splits=2, root=.16),
    ('flight', 'secondary', 1): dict(colours=[(.0, .34, .62, .04), (.52, .26, .68, .06), (.74, .40, .30, .30), (.92, .12, .02, .86)], tone=.92, covered=.50, splits=2, root=.14)}


def wing_bones(r):
    WING.add_bones(r)


def paint_wings():
    """Weights of the three wing colours (brown, cream, dark tips) and the drawn feathers."""
    return WING.paint(WING_LOOK)


def zones():
    f = lambda i: ['Talon%d_R' % i]
    return [
        Tube('stump', [STUMP], ['Chest'], soft=.035, width=.42, seam=180, bias=-.004),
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
    """The skin under the lower beak follows the jaw, the root of the wing follows the arm."""
    k = (smoothstep(-.05, .10, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    # below the girth the belly keeps still while the hind legs swing
    r, k = [rig.jidx['RearThigh_R'], rig.jidx['Spine_01']], smoothstep(.0, .13, V[:, 1])
    W[:, r[1]] += W[:, r[0]] * k
    W[:, r[0]] *= 1 - k
    # breast and withers up to the breastplate are one firm piece: neither the forelegs beside them nor the neck above them pull at the straps
    y, z = V[:, 1], V[:, 2]
    for names, k in ((('Scapula_R', 'FrontThigh_R', 'FrontShin_R', 'Scapula_L', 'FrontThigh_L', 'FrontShin_L'), np.maximum(smoothstep(.090, .030, np.abs(V[:, 0])) * (z < .90), smoothstep(.845, .925, z)) * smoothstep(.35, .50, y)),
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
    for i, (dx, y) in enumerate(PAW):
        out.append(claw('accents', [.195 + dx, y + .026, .036], [0, 1, .05], .034, .0085, .6, segs=4, rings=2, uvbox=box, tag='hindclaw%d' % (i + 1)))
    return out


def solids():
    return eh.beak() + eh.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('talon'):
        return 'Talon%s_R' % t[-1]
    if t.startswith('hindclaw'):
        return 'RearToe%s_R' % {'1': 'Inner', '2': 'Mid', '3': 'Mid', '4': 'Outer'}[t[-1]]
    return eh.BONES[t]


# ---------------------------------------------------------------- colours
lid_look = eh.lid_look
BEAK_END = HD + [0, 1.36, 1.285]


def bib(P):
    """Metres inside the white parts: head and neck as in option GB1, and the breast below them (negative = brown)."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    wide = np.interp(z, [.50, .58, .68, .80, .94, 1.06, 1.16, 1.25], [.0, .050, .090, .125, .150, .165, .170, .170])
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
    d = [k.dist(P) for k in (TRUNK, FLEG, HLEG, TAIL, STUMP)]
    T = []
    for k, sg in ((TRUNK, -1), (FLEG, 1), (HLEG, 1), (TAIL, 1), (STUMP, 1)):
        T.append(sg * k.T[np.round(k.local(P)[5]).astype(int)])
    T[0] = T[0] + [0, 0, -.22]
    T[4] = T[4] + [0, -.55, 0]                            # out along the wing and back
    w = np.exp(-np.maximum(np.array(d), -.02) / .022)
    f = sum(a[:, None] * b for a, b in zip(w, T))
    q = P - BEAK_END
    h = smoothstep(.30, .16, np.linalg.norm(P - HD - [0, 1.16, 1.31], axis=1))[:, None] * (P[:, 2:3] > 1.15)
    return unit(unit(f) * (1 - h) + unit(q + [0, 0, -.02]) * h)


def paint_body(c, shape, half):
    from ..strokes import Brush, scatter
    P = c.P
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_shank, d_rear = D(FLEG), D(SHANK), D(HLEG, PAWS, *PTOE)
    d_toe = D(*TOE)
    open_ = c.occlusion(shape, lo=.72)
    c.mask[:] = zone(P, -.012)

    # --- single feathers and strokes of fur
    H = HD + [0, 1.16, 1.31]

    def spacing(Q):
        s = np.clip(.0185 + .080 * np.maximum(np.linalg.norm(Q - H, axis=1) - .13, 0), 0, .043)
        s = np.where((Q[:, 1] > .5) & (Q[:, 2] < .85), np.minimum(s, .024 + .045 * np.maximum(Q[:, 2] - .36, 0)), s)
        s = np.minimum(s, .024 + .22 * np.maximum(STUMP.dist(Q), 0))
        fur = smoothstep(.42, .10, Q[:, 1] + .12 * (Q[:, 2] - .85))
        return s * (1 - fur) + .040 * fur
    R, N = scatter(half.V, half.F, spacing, seed=4)
    ok = ~((R[:, 1] > .5) & (R[:, 2] < .335)) & (R[:, 2] > .10) & (np.linalg.norm((R - EYE) * [1, 1, 1.15], axis=1) > EYE_R + .008) & (R[:, 1] - HD[1] < 1.285)
    ok &= (np.min([k.dist(R) for k in TOE], 0) > .01)
    ok &= ~((R[:, 1] > 1.12) & (R[:, 2] > 1.25))                                # the face is painted by itself, calm and white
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
            st.update(line=.0016, ink=st['ink'] * .62, dark=st['dark'] * .45, points=1 + int(r2[i] * 1.6))
        if hem[i]:
            st.update(ink=.34, dark=.22, points=1)
        elif r3[i] < (.25 if cream else .48):              # many are only hinted at
            st.update(ink=st['ink'] * .25, dark=st['dark'] * .3)
        return st
    brush = Brush(c)
    brush.lay(R, N, F, L, Wd, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=2)
    calm = (smoothstep(1.03, 1.10, y) * smoothstep(1.19, 1.24, z))[:, None]                      # the head is plain white
    c.tone[:] = c.tone * (1 - calm) + np.array([.975, .962, .955]) * calm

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
    for t_ in TOE:
        ta, tb, _, tR, tarc, _ = t_.local(P)
        d = t_.dist(P)
        k = gold & (d <= d_toe + 1e-9) & (d < d_shank)
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .0205, 1), np.abs(g) < 66
        c.draw(np.where(k & top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 66))), 0) * .50, ink)
        c.tone *= 1 + np.where(k & top, .10 * smoothstep(.15, .5, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
        c.draw(np.where(k & (np.abs(g) > 118), .6, 0), (.80, .68, .60))
    c.draw(np.where(gold, smoothstep(.95, .35, open_), 0) * .6, (.70, .52, .44))
    c.draw(np.where(gold, smoothstep(.030, .002, hem - z), 0) * .55, (.62, .46, .40))   # shadow of the leg feathers
    ring = (y > .55) & (np.abs(z - hem) < .03) & (d_shank < .03)
    c.draw(np.where(ring, smoothstep(.0040, .0012, np.abs(z - hem) * .7), 0) * .60, (.44, .32, .28))
    c.draw(np.where(ring & (z > hem), smoothstep(.10, .02, 1 - saw) * smoothstep(.022, .004, z - hem), 0) * .35, (.52, .40, .35))

    # --- paws: lines between the toes
    for a, b in ((0, 1), (1, 2), (2, 3)):
        m = .195 + .5 * (PAW[a][0] + PAW[b][0])
        k = (y > -.17) & (y < -.02) & (z < .075) & (d_rear < .02)
        c.draw(np.where(k, smoothstep(.0045, .0015, np.abs(P[:, 0] - m - (y + .10) * .10 * (m - .195) / .034)) * smoothstep(-.165, -.12, y), 0) * .7, (.50, .36, .32))

    eh.paint_face(c)

    # --- under the ruff: the same plumage in the shade of its feathers
    ta, tb, _, tR, arc, _ = TRUNK.local(P)
    t = np.degrees(np.arctan2(np.abs(ta) / tR[:, 0], tb / np.where(tb >= 0, tR[:, 1], tR[:, 2])))
    along = lambda ab: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    lo, hi = along(RUFF[-1][1]) + RUFF_BACK[-1] * np.exp(-((t - 66) / 24) ** 2), along(RUFF[0][0]) - .030
    k = (smoothstep(lo + .006, lo + .030, arc) * smoothstep(hi + .012, hi - .004, arc) * (TRUNK.dist(P) < .06) * (y > .70))[:, None]
    c.tone[:] = c.tone * (1 - .30 * k)
    # white as the ruff itself above the notches of its last ring, where a gap between two feathers may show the neck
    notch = along(RUFF[-1][0]) + NOTCH * (along(RUFF[-1][1]) - along(RUFF[-1][0]))
    w = smoothstep(notch - .002, notch + .014, arc) * k[:, 0]
    c.mask[:, 0] = np.maximum(c.mask[:, 0], w)
    c.mask[:, 3] *= 1 - w
    c.draw(smoothstep(lo - .050, lo + .004, arc) * (1 - k[:, 0]) * smoothstep(hi, hi - .05, arc) * (TRUNK.dist(P) < .06) * (y > .70) * .34, (.74, .62, .54))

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
# breastplate: places and heights at the side, then angles (0 = middle of the breast) and heights in front; between the root of the wing and the forelegs
STRAP = ((.452, .952), (.54, .940), (.64, .924), (.72, .920)), (64, 48, 32, 16, 0), (.916, .890, .848, .805, .768)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.281, 1.080), .775, columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(GIRTH)
    t.stirrups(STIRRUP, .290)
    t.billet(.330, .270)
    # breastplate: from the pad under the wings to a medal on the breast, and from there between the forelegs to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .80, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), .0235, look='edged', rows=12, thick=.0055, scale=.36, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .11), (.0185, .0170, .004)))
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .74, .80], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .80] for y in (.68, .56, .44, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0165, lift=.0015, scale=.40)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0046, look='gem')
    # bridle: over the crown and down behind the eye to the ring at the corner of the beak, with a stone on the forehead
    a = np.radians([0, 20, 40, 58, 75, 90])
    top = fit.cast([0, 1.166, 1.430], np.stack([np.sin(a), 0 * a + .03, np.cos(a)], 1))[0]
    low = fit.cast([[0, y, z] for y, z in ((1.170, 1.395), (1.176, 1.366), (1.187, 1.340), (1.200, 1.324))], [1, 0, 0])[0]
    t.belt('crown', np.vstack([top, low]), .0100, look='cheek', rows=11, middle=(True, False), bone='Head')
    t.hoop('bit', BIT - [.008, 0, 0], .0175, .0040, off=.0075, bone='Head')
    brow = fit.cast(np.array([[0, 1.300, 1.45], [.034, 1.280, 1.45], [.068, 1.248, 1.45], [.098, 1.212, 1.45], [.122, 1.176, 1.45]]), [0, 0, 1])[0]
    t.belt('brow', brow, .0110, 'metal', 'brow', rows=5, middle=(True, False), bone='Head')
    t.plate('jewel', brow[0] + [0, .002, 0], 'diadem', .0030, .006, up=(0, -.4, 1), lift=.0030, bone='Head', look='gem')
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest')} | {k: 'bridle' for k in ('crown', 'bit', 'brow', 'jewel')})


# ---------------------------------------------------------------- ruff, ear feathers and tail tuft
RUFF_N, RUFF_VARY, NOTCH = 8, 2.0, .47
#        root and end along the neck (nape, throat), height of the points above the skin (nape, throat); each ring begins well above the notches of the one before
RUFF = (((1.700, 1.625), (1.545, 1.505), (.018, .022)), ((1.640, 1.580), (1.455, 1.425), (.022, .036)), ((1.560, 1.515), (1.360, 1.350), (.022, .042)),
        ((1.465, 1.445), (1.255, 1.262), (.016, .040)))
RUFF_BACK = (0, 0, .012, .040)
STRIP = [(0, .170 * i, 1, .170 * (i + 1)) for i in range(len(RUFF))]
EAR_OUT = ((0, .78), (.34, .97), (.66, .73), (1, .02))                 # outlines of these pieces in the texture
TUFT_OUT = ((0, .53), (.22, .97), (.49, .90), (.76, .50), (1, .02))
STAMP = [(.13 * i, .690, .13 * (i + 1), 1.0) for i in range(4)]      # two ear feathers, two locks of the tail
TUFT = [[0, -.845, .252], [0, -.90, .250], [0, -.965, .256], [0, -1.035, .276], [0, -1.10, .312], [0, -1.155, .360], [0, -1.195, .420]]


def mane(fit, rig):
    from .. import plumes
    skin, out, J = fit.skin, [], rig.jidx
    ease = lambda ab: lambda t: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    for i, (root, edge, up) in enumerate(RUFF):
        shift = lambda e, b: lambda t: e(t) + b * np.exp(-((t - 66) / 24) ** 2)      # shorter where the shoulder of the wing stands out
        end, start = shift(ease(edge), RUFF_BACK[i]), shift(ease(root), .4 * RUFF_BACK[i])
        p, t, k, foot = plumes.skirt(skin, TRUNK, start, end, RUFF_N, ease(up), plumes.inner(STRIP[i]), notch=NOTCH, seed=i, vary=RUFF_VARY, soft=.94)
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
    for p in eh.ears([plumes.inner(STAMP[j]) for j in range(2)]):
        p.W = rig.one('Ear_R', len(p.V))
        out += fit.pair(p)
    # tail tuft: a full core that runs to a point, and flat locks that lie on it and end one after the other
    line = spline_(TUFT)
    names = ['Tail_07', 'TailDyn_01', 'TailDyn_02', 'TailDyn_03']
    T, L = unit(np.gradient(line, axis=0)), len(line) - 1
    U = np.cross(T, [1.0, 0, 0])
    U *= np.sign((U * [0, 0, 1.0]).sum(1).sum())
    at = lambda s, A: np.stack([np.interp(np.asarray(s) * L, np.arange(L + 1), A[:, k]) for k in range(3)], 1)
    fat = lambda s: np.interp(s, [0, .10, .24, .42, .62, .82, 1.0], [.021, .034, .050, .055, .042, .021, 0])
    b0, b1 = plumes.inner(STAMP[2]), plumes.inner(STAMP[3])
    k = np.array([0, .13, .34, .58, .80, 1.0])
    core = tube('mane', np.column_stack([at(k, line), fat(k)]), 6, uvbox=(.5, .0, .5, .0), crease=80, tag='tuft')
    s = np.array([k[np.argmin(np.linalg.norm(at(k, line) - q, axis=1))] for q in core.V])
    core.uv = np.column_stack([.5 * (b0[0] + b0[2]) + .3 * (b0[2] - b0[0]) * np.clip(core.V[:, 0] / .055, -1, 1), b0[1] + (b0[3] - b0[1]) * (.04 + .92 * s)])
    out.append(core)
    #        angle around the tail (0 = on top), begin and end along it, width; left and right are mirrored
    for j, (a, s0, s1, w) in enumerate(((0, .06, .80, .052), (58, .02, .92, .058), (118, .05, .74, .056), (180, .03, .88, .052))):
        a = np.radians(a)
        s = s0 + (s1 - s0) * np.array([0, .30, .62, 1.0])
        o = unit(np.sin(a) * np.array([1.0, 0, 0]) + np.cos(a) * at(s, U))
        r = fat(s) * np.array([.80, 1.0, 1.02, 1.0]) + np.array([-.002, .002, .006, .020])
        p = plumes.leaf(at(s, line) + o * r[:, None], unit(np.cross(at(s, T), o)), o, [w * .62, w, w * .74, 0], [.006, .010, .009, 0], (b0, b1)[j % 2], tag='tuft')
        if j in (0, 3):
            out.append(p)
        else:
            out += [p, p.mirrored(rig.twin)]
            out[-1].uv = p.uv.copy()
    for p in out:
        if p.tag == 'tuft':
            p.W = rig.along(p.V, names, .06, line[-1])
    return out


def spline_(P, n=8):
    from ..shapes import spline
    return spline(np.asarray(P, float), n)


def paint_mane():
    """Strand picture: white tufts in soft warm shade, ear feathers that turn from white to pale gold, brown locks for the tail."""
    from .. import plumes
    #        where a tuft lies between pale gold (0) and white (1), at its root and its point: at the nape and at the throat; creamier further down
    tones = (((1.0, 1.0), (1.0, 1.0)), ((.80, .98), (.92, 1.0)), ((.70, .92), (.88, 1.0)), ((.58, .84), (.84, 1.0)))

    def tone(i):
        a, b = tones[i]
        return lambda x: [p + (q - p) * smoothstep(.22, .80, x) for p, q in zip(a, b)]
    return plumes.picture([(STRIP[i], lambda r, i=i: plumes.draw_skirt(r, RUFF_N, tone(i), notch=NOTCH, seed=i, vary=RUFF_VARY, deep=(.13, .34, .36, .38)[i])) for i in range(len(RUFF))]
                          + [(STAMP[i], lambda r, i=i: plumes.draw_feather(r, 7 + i, outline=EAR_OUT)) for i in range(2)]
                          + [(STAMP[2 + i], lambda r, i=i: plumes.draw_lock(r, i, outline=TUFT_OUT)) for i in range(2)])


# ---------------------------------------------------------------- movement
MOVE = dict(
    # the arm stays above the knee of the princess; at rest and in the dive the wings lie as on the winged horses
    beat=pegasus.MOVE['beat'], rise_back=pegasus.MOVE['rise_back'],
    fold=dict(pegasus.MOVE['fold'], E=ROOT + (pegasus.MOVE['fold']['E'] - pegasus.WING.o) * 1.03, W=ROOT + (pegasus.MOVE['fold']['W'] - pegasus.WING.o) * 1.03, fan=[(q[0] * 1.03, *q[1:]) for q in pegasus.MOVE['fold']['fan']]),
    stoop=dict(pegasus.MOVE['stoop'], E=ROOT + (pegasus.MOVE['stoop']['E'] - pegasus.WING.o) * 1.03, W=ROOT + (pegasus.MOVE['stoop']['W'] - pegasus.WING.o) * 1.03, fan=[(q[0] * 1.03, *q[1:]) for q in pegasus.MOVE['stoop']['fan']]),
    front_foot=('FrontFoot', 30.0, -10.0), rear_foot=('RearFoot', 40.0, -60.0), front_fast=(45, -48, -77, -82),
    front_call=(50, 58, 58, 50), rear_call=(20, -40, -10, -6), foot_call=108.0,
    toes=[('Talon%d' % (i + 1), np.cross(toe_dir(a), UP)) for i, (a, l) in enumerate(TOES)])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
