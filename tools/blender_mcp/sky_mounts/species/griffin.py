"""Suncrest Griffin: eagle front, lion back (sheets gate_a_ref_02 and option GB1)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..parts import Part, tube, claw, disc_cap, sphere_patch, lid
from ..rig import Rig
from ..skin import HalfTube, Tube, Dome, Hollow
from ..uvpaint import shingles, smoothstep, hash01
from .. import feathers
from ..tack import loop, GOLD

ID = 'mount_griffin'

HD = np.array([0, .035, .105])                        # the parts of the head are given for a lower head; the neck carries them this much further up and ahead
_up = lambda rows: [[x, y + HD[1], z + HD[2], *r] for x, y, z, *r in rows]
EYE = np.array([.084, 1.258, 1.318]) + HD
EYE_R = .040
GAZE = unit([.58, .81, .01])
LOOKS_AT = unit([.42, .90, -.09])                     # the pupil looks further ahead than the lids open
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
SKULL = Ellipsoid(HD + [0, 1.130, 1.324], [.147, .172, .137])
FACE = Loft(_up([[0, 1.18, 1.276, .108, .098, .088], [0, 1.275, 1.272, .070, .084, .080], [0, 1.338, 1.274, .040, .062, .064]]), cap=(.05, .02))
CHEEK = Ellipsoid(HD + [.088, 1.150, 1.232], [.070, .10, .076])
# the brow is a shelf over the eye: its free edge falls in a straight line towards the beak and gives the stern look
BROW = Loft(_up([[.020, 1.332, 1.313, .020, .013, .014], [.052, 1.318, 1.331, .036, .020, .020], [.088, 1.276, 1.357, .046, .022, .022],
                 [.108, 1.212, 1.384, .040, .017, .016]]), side=(-.86, 0, .5), cap=(.014, .02))
TEMPLE = Loft(_up([[.100, 1.235, 1.390, .038, .016, .016], [.110, 1.170, 1.396, .036, .014, .020], [.106, 1.110, 1.390, .028, .008, .016]]), side=(-.86, 0, .5), cap=(.02, .03))
INNER = np.array([.066, 1.292, 1.312]) + HD                              # corner of the eye towards the beak
SOCKET = Ellipsoid(EYE + GAZE * .024 + [0, 0, -.007], [.058, .042, .029], rot([0, 0, 1], -38))
MOUTH = Ellipsoid(HD + [0, 1.356, 1.196], [.115, .092, .064])      # hollow between the halves of the beak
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
    s.add(BREAST, .12).add(BOSS, .07).add(STUMP, .06)
    s.add(SKULL, .05).add(FACE, .035).add(CHEEK, .05).add(TEMPLE, .045).add(BROW, .015)
    s.cut(SOCKET, .010).cut(MOUTH, .010)
    s.add(FLEG, .07).add(SHANK, .010)
    for t in TOE:
        s.add(t, .014)
    s.add(HLEG, .06).add(PAWS, .03)
    for t in PTOE:
        s.add(t, .010)
    s.add(TAIL, .05)
    return s


def detail(P):
    """Finer triangles around the eyes and in the toes."""
    h = .0125 + np.maximum(np.linalg.norm(P - HD - [.086, 1.272, 1.338], axis=1) - .05, 0) * .34
    h = np.minimum(h, .042 + np.maximum(1.285 - P[:, 2], 0) * .5)
    f = .0275 + np.maximum(P[:, 2] - .10, 0) * .5 + np.maximum(.72 - P[:, 1], 0) * .5
    t = .020 + np.maximum(np.linalg.norm((P - [.195, -.095, .036]) * [.6, 1, 1], axis=1) - .035, 0) * .6
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .09, 0) * .6
    m = .023 + np.maximum(np.linalg.norm(P - HD - [.02, 1.275, 1.222], axis=1) - .05, 0) * .6
    return 1.05 * np.minimum(np.minimum(np.minimum(h, m), w), np.minimum(f, t))


MESH = dict(h0=.011, chord=.0074, lo=.0165, hi=.118, iters=7, pins=[[0, -.90, .25]] + [FOOT + toe_dir(a) * (l + .019) + [0, 0, -.021] for a, l in TOES])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Head'], 'Root',
            [[0, -.24, .86], [0, -.05, .87], [0, .16, .88], [0, .38, .90], [0, .60, .93], [0, .79, 1.02], [0, .905, 1.14], [0, .995, 1.27], [0, 1.075, 1.30] + HD], HD + [0, 1.30, 1.31])
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.322, 1.072], (0, 0, 1), socket=True)
    r.bone('ChamfronSocket', 'Head', HD + [0, 1.20, 1.462], (0, 0, 1), socket=True)
    r.pair('ReinBit', 'Head', HD + [.133, 1.200, 1.217], (0, 0, 1), socket=True)
    r.bone('Jaw', 'Head', HD + [0, 1.205, 1.236], (0, 1, -.06))
    r.pair('Ear', 'Head', HD + [.100, 1.13, 1.412], (.45, -.55, .70), z=(0, .8, .6))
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
WING = feathers.Wing(
    [.262, .672, 1.085], 14, S=(0, 0), E=(.60, -.16), W=(1.06, .02), H=(1.27, -.03),
    #       place, front edge s f, coverts: direction, length, thickness above, below
    panel=[(-.050, -.050, .030, 100, .024, .030, .030), (.062, .064, .066, 97, .034, .048, .042), (.120, .125, .078, 96, .044, .052, .041), (.250, .265, .080, 95, .070, .050, .035),
           (.375, .395, .074, 94, .118, .047, .031), (.480, .510, .070, 93, .166, .045, .030), (.580, .620, .070, 92, .192, .042, .028), (.680, .725, .074, 91, .200, .040, .026),
           (.780, .825, .080, 89, .204, .038, .025), (.880, .920, .086, 87, .206, .036, .024), (.975, 1.015, .088, 83, .208, .034, .023), (1.060, 1.095, .080, 74, .212, .032, .022),
           (1.135, 1.170, .062, 58, .214, .027, .019), (1.208, 1.250, .042, 38, .208, .022, .016), (1.272, 1.318, .022, 11, .200, .016, .013, .037)],
    #       s, direction, length, width - from the tip inwards
    flight=[('primary', s, a, l, w) for s, a, l, w in (
                (1.285, 8, .66, .086), (1.268, 13.5, .76, .092), (1.250, 19.5, .82, .097), (1.232, 26, .84, .100), (1.213, 33, .82, .102),
                (1.193, 40.5, .78, .103), (1.172, 48.5, .73, .103), (1.150, 56.5, .68, .103), (1.127, 64, .64, .104), (1.100, 71, .60, .105))]
         + [('secondary', s, a, l, .107) for s, a, l in (
                (1.050, 76, .580), (.997, 80, .575), (.943, 83, .570), (.890, 85.5, .565), (.837, 87.5, .560), (.783, 89, .555), (.730, 90, .545), (.677, 91, .530), (.623, 91.5, .510), (.570, 92, .485))]
         + [('tertial', s, a, l, w) for s, a, l, w in ((.510, 92.5, .445, .105), (.450, 93, .400, .101), (.385, 93, .345, .096), (.315, 93, .285, .090), (.250, 93.5, .232, .084))])

# the shoulder runs on into the wing: the plumage of the body covers the root of the arm and bends with it
STUMP = Loft([[*WING.at(-.10, .004, -.030), .120, .085, .095], [*WING.at(-.02, .004, -.006), .097, .067, .072], [*WING.at(.024, .006, .001), .076, .053, .052],
              [*WING.at(.053, .008, .003), .058, .038, .035]], side=(0, -1, 0), cap=(.02, .014))

BROWN, CREAM, DARK = np.eye(3)
_mix, _row = feathers.mix, feathers.row
WING_LOOK = {
    'root': (BROWN, .16, .34),                          # near the shoulder both sides are brown like the body
    'top': dict(ground=BROWN, ground_tone=.50,
                great=dict(base=_mix(.80, 0, .20), tip=_mix(.88, .08, .04), style=dict(tone=.80, vary=.08)),
                rows=[_row(.715, .086, .235, _mix(.86, 0, .14), _mix(.86, .14), .10, 0, tone=.81, dark=.40),
                      _row(.560, .070, .190, _mix(.92, 0, .08), _mix(.84, .16), .25, .2, 4, tone=.82),
                      _row(.420, .056, .150, _mix(1, 0), _mix(.90, .10), .40, .6, 10, tone=.84, dark=.28, shaft=.3),
                      _row(.300, .047, .120, _mix(1, 0), _mix(.94, .06), .62, .3, 18, tone=.86, dark=.22, shaft=.15, splits=0, line=.0017, barbs=.02),
                      _row(.190, .040, .095, _mix(1, 0), _mix(.96, .04), .82, .7, 28, tone=.87, dark=.16, shaft=0, splits=0, line=.0015, barbs=.012),
                      _row(.095, .034, .075, _mix(1, 0), _mix(1, 0), .92, .4, 40, tone=.88, dark=.12, shaft=0, splits=0, line=.0013, barbs=0)]),
    'low': dict(ground=BROWN, ground_tone=.52,
                great=dict(base=_mix(.30, .55, .15), tip=_mix(.04, .96), style=dict(tone=.86, vary=.05)),
                rows=[_row(.690, .088, .240, _mix(.22, .78), _mix(0, 1), .12, 0, tone=.87, vary=.05, dark=.34),
                      _row(.510, .070, .180, _mix(.34, .66), _mix(.06, .94), .28, .2, 4, tone=.86, vary=.05, dark=.32),
                      _row(.370, .056, .140, _mix(.80, .20), _mix(.50, .50), .42, .6, 10, tone=.85, dark=.28, shaft=.3),
                      _row(.255, .046, .108, _mix(1, 0), _mix(.90, .10), .62, .3, 20, tone=.86, dark=.22, shaft=.15, splits=0, line=.0017, barbs=.02),
                      _row(.155, .039, .085, _mix(1, 0), _mix(.95, .05), .82, .7, 30, tone=.87, dark=.16, shaft=0, splits=0, line=.0015, barbs=.012),
                      _row(.075, .033, .066, _mix(1, 0), _mix(1, 0), .92, .4, 42, tone=.88, dark=.12, shaft=0, splits=0, line=.0013, barbs=0)]),
    ('flight', 'primary', 0): dict(colours=[(.0, .80, .06, .14), (.35, .72, .05, .23), (.62, .32, 0, .68), (.85, 0, 0, 1)], tone=.86, splits=4),
    ('flight', 'primary', 1): dict(colours=[(.0, .22, .74, .04), (.36, .24, .70, .06), (.60, .46, .22, .32), (.80, .06, 0, .94)], tone=.86, splits=3, root=.28),
    ('flight', 'secondary', 0): dict(colours=[(.0, .84, .04, .12), (.50, .78, .06, .16), (.80, .55, 0, .45), (1.0, .20, 0, .80)], tone=.86, covered=.55, splits=3),
    ('flight', 'secondary', 1): dict(colours=[(.0, .24, .70, .06), (.52, .28, .64, .08), (.78, .52, .20, .28), (1.0, .15, 0, .85)], tone=.86, covered=.55, splits=2, root=.28)}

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
        Dome('head', [SKULL, FACE, CHEEK, TEMPLE, BROW], ['Head'], soft=.035, bias=.002, centre=HD + [0, 1.13, 1.285], axis=[0, 1, .06], radius=.17, size=1.55),
        Tube('fleg', [FLEG], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R'], soft=.045, joint=.5, width=.62, seam=-90),
        Tube('shank', [SHANK], ['FrontShin_R', 'FrontFetlock_R', 'FrontPastern_R', 'FrontFoot_R'], soft=.010, joint=.3, width=.30, seam=-90),
        *[Tube('toe%d' % i, [TOE[i]], f(i + 1), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.52, seam=-90),
        Dome('paw', [PAWS] + PTOE, ['RearFoot_R'], soft=.015, centre=[.195, -.20, .05], axis=[0, 0, 1], up=[0, 1, 0], radius=.085, half=False),
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(7)], soft=.020, joint=.5, width=.11),
        Hollow('socket', SOCKET, BROW, EYE, reach=.082, size=1.55),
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
    k = smoothstep(1.246, 1.284, V[:, 1] - HD[1]) * smoothstep(1.241, 1.220, V[:, 2] - HD[2]) * (np.abs(V[:, 0]) < .12)
    m = W[:, h] * k
    W[:, j] += m
    W[:, h] -= m
    return W


# ---------------------------------------------------------------- hard parts
# outline of the beak: narrow ridge on top, full sides, sharp lower edge
BEAK_SEC = np.array([[0, 1], [.30, .86], [.58, .50], [.84, -.05], [1.0, -.66], [.80, -1.0], [0, -.80], [-.80, -1.0], [-1.0, -.66], [-.84, -.05], [-.58, .50], [-.30, .86]])[::-1]
LOWER_SEC = np.array([[0, .55], [.70, 1.0], [.98, .70], [.86, -.35], [.45, -.92], [0, -1.0], [-.45, -.92], [-.86, -.35], [-.98, .70], [-.70, 1.0]])[::-1]
SIDE = dict(y=1.20, z=1.352, s=1.70, u=.52, v=.02)  # the beak lies in the texture as seen from the side


def side_uv(p):
    p.uv = np.stack([SIDE['u'] + (p.V[:, 1] - HD[1] - SIDE['y']) * SIDE['s'], SIDE['v'] + (SIDE['z'] - p.V[:, 2] + HD[2]) * SIDE['s']], 1)
    return p


def beak():
    up = tube('accents', _up([[0, 1.235, 1.281, .044, .045, .038], [0, 1.300, 1.284, .050, .0635, .048], [0, 1.352, 1.284, .0465, .0635, .052], [0, 1.358, 1.283, .0430, .0590, .052],
                              [0, 1.392, 1.280, .038, .056, .053], [0, 1.426, 1.266, .032, .053, .050], [0, 1.452, 1.243, .0255, .044, .043], [0, 1.468, 1.212, .018, .033, .033],
                              [0, 1.473, 1.178, .0105, .020, .020], [0, 1.463, 1.138, 0, 0, 0]]),
              section=BEAK_SEC, crease=34, tag='beak_up')
    lo = tube('accents', _up([[0, 1.215, 1.219, .034, .018, .026], [0, 1.30, 1.219, .041, .019, .034], [0, 1.350, 1.218, .036, .017, .033], [0, 1.393, 1.212, .025, .013, .024],
                              [0, 1.425, 1.204, .011, .006, .009], [0, 1.438, 1.201, 0, 0, 0]]),
              section=LOWER_SEC, crease=42, tag='beak_low')
    tongue = tube('oral', _up([[0, 1.23, 1.233, .026, .009, .006], [0, 1.32, 1.238, .024, .010, .006], [0, 1.385, 1.230, .014, .007, .005], [0, 1.408, 1.229, 0, 0, 0]]), segs=6, crease=70, tag='tongue')
    return [side_uv(up), side_uv(lo), tongue]


def eyes():
    out = []
    V, F, s, w = sphere_patch(EYE, EYE_R - .003, GAZE, UP, 58, 50, 3, 2)                              # hidden behind the iris: an eagle shows no white
    out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
    V, F, q = disc_cap(EYE, EYE_R + .0016, LOOKS_AT, UP, 80, 2, 12)
    p = Part('eye_iris', V, F, crease=90, tag='iris')
    p.uv = np.stack([.25 + q[:, 0] * .205, .5 - q[:, 1] * .369], 1)        # large, so that its dark rim lies below the lids and no white shows
    out.append(p)
    # stern: the rim falls towards the beak like the brow above it, and the lower lid is tight
    up_edge = lambda a: 18 + .38 * a - .0006 * a * a
    lo_edge = lambda a: -60 - .04 * a + .0052 * a * a
    out.append(lid('body', EYE, EYE_R, GAZE, UP, up_edge, 95, 84, 6, 2, .0064, tag='lid_up'))
    out.append(lid('body', EYE, EYE_R, GAZE, UP, lo_edge, -92, 84, 6, 2, .0032, tag='lid_low'))
    for p in out[-2:]:
        p.ol[:] = 0.0                                             # no ink line on the dark skin
    return out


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
    return beak() + eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('talon'):
        return 'Talon%s_R' % t[-1]
    if t.startswith('hindclaw'):
        return 'RearToe%s_R' % {'1': 'Inner', '2': 'Mid', '3': 'Mid', '4': 'Outer'}[t[-1]]
    return {'beak_up': 'Head', 'beak_low': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R',
            'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}[t]


# ---------------------------------------------------------------- colours
LIDS = ((255, 0, 0, 0), (255, 0, 0, 0))     # white like the head, only their rims are dark
LID_TONE = ((140, 114, 108), (206, 190, 183))
LID_RIM = (.15, .24)                                  # share of a lid that its dark rim takes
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
    yh, zh = y - HD[1], z - HD[2]                        # the face is described on the lower head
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
    ok &= ~((R[:, 0] < .016) & (R[:, 1] - HD[1] > 1.20) & (R[:, 2] - HD[2] > 1.30))                     # calm middle of the forehead
    ok &= ~((R[:, 1] - HD[1] > 1.262) & (np.abs(R[:, 2] - HD[2] - 1.306) < .036))         # and of the lores
    ok &= ~((np.linalg.norm(R - EYE, axis=1) < .080) & (R[:, 1] > EYE[1] - .012)) & (np.linalg.norm(R - EYE, axis=1) > .058)      # nothing that looks like lashes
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
    Brush(c).lay(R, N, F, L, Wd, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=2)

    # --- soft hollows and muscles
    c.draw(smoothstep(.95, .25, open_) * .65, (.66, .57, .54))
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

    # --- corner of the mouth: the yellow rim of the beak runs on below the eye
    zg = 1.2365 + .002 * smoothstep(1.262, 1.295, yh) + .004 * smoothstep(1.300, 1.262, yh)
    wg = np.interp(yh, [1.262, 1.2645, 1.270, 1.282, 1.300, 1.33], [0, .0034, .0058, .0082, .0104, .0140])
    lip = (x > .030) & (yh > 1.262) & (yh < 1.345)
    k = np.where(lip, smoothstep(wg + .0012, wg - .0012, np.abs(zh - zg)), 0)[:, None]
    c.mask[:] = c.mask * (1 - k) + np.array([0, 0, 1.0, 0]) * k
    c.tone[:] = c.tone * (1 - k) + np.array([1.03, 1.02, .92]) * k
    c.draw(np.where((x > .03) & (yh > 1.258) & (yh < 1.345), smoothstep(.0036, .0010, np.abs(np.abs(zh - zg) - wg)) * smoothstep(1.258, 1.266, yh), 0) * .42, (.60, .45, .38))
    c.draw(np.where((x > .03) & (yh > 1.268) & (yh < 1.345), smoothstep(.0022, .0008, np.abs(zh - zg)) * smoothstep(1.268, 1.300, yh), 0) * .80, (.40, .25, .22))

    # --- the hollow between the halves of the beak: dark red, almost black at the back
    m = np.where((yh > 1.23) & (x < .10), MOUTH.dist(P), 1.0)
    k = (smoothstep(.0085, .0045, m) * smoothstep(.050, .043, x))[:, None]                    # only between the halves of the beak
    c.mask[:] = c.mask * (1 - k)
    deep = smoothstep(.050, .006, x)[:, None] * smoothstep(1.325, 1.272, yh)[:, None]
    c.tone[:] = c.tone * (1 - k) + (np.array([.80, .30, .28]) * (1 - deep) + np.array([.46, .15, .16]) * deep) * k
    c.draw(np.where(m < 1, smoothstep(.0135, .0095, m) * smoothstep(.0065, .0090, m) * smoothstep(.050, .043, x), 0) * .55, (.44, .24, .22))
    c.draw(np.where((m < .0085) & (x >= .043), smoothstep(.043, .052, x), 0) * .55, (.62, .48, .42))

    # --- under the ruff: the same plumage in the shade of its feathers
    ta, tb, _, tR, arc, _ = TRUNK.local(P)
    t = np.degrees(np.arctan2(np.abs(ta) / tR[:, 0], tb / np.where(tb >= 0, tR[:, 1], tR[:, 2])))
    along = lambda ab: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    lo, hi = along(RUFF[-1][1]) + RUFF_BACK[-1] * np.exp(-((t - 66) / 24) ** 2), along(RUFF[0][0]) - .030
    k = (smoothstep(lo + .006, lo + .030, arc) * smoothstep(hi + .012, hi - .004, arc) * (TRUNK.dist(P) < .06) * (y > .70))[:, None]
    c.tone[:] = c.tone * (1 - .30 * k)
    c.draw(smoothstep(lo - .050, lo + .004, arc) * (1 - k[:, 0]) * smoothstep(hi, hi - .05, arc) * (TRUNK.dist(P) < .06) * (y > .70) * .34, (.74, .62, .54))

    # --- face: a fine dark rim around the eye, shadow under the brow, soft shades on the white feathers
    e = P - EYE
    along = e @ GAZE
    r = np.sqrt(np.maximum((e * e).sum(1) - along ** 2, 0)) / EYE_R
    near = (x > .02) & (along > -.055) & (yh > 1.12) & (zh > 1.24)
    up = (zh + HD[2] - EYE[2]) / EYE_R
    ba, bb, _, bR, arc, _ = BROW.local(P)
    phi = np.degrees(np.arctan2(bb / np.where(bb >= 0, bR[:, 1], bR[:, 2]), -ba / bR[:, 0]))                          # around the brow: 0 its free edge, -90 below
    on = smoothstep(.015, .006, BROW.dist(P)) * near             # every border here is soft: hard ones end in steps where the texture is stretched
    end = BROW.arc[-1]
    k = near * (1 - on * smoothstep(-20, -6, phi)) * smoothstep(.011, .002, np.abs(SOCKET.dist(P))) * smoothstep(-.10, .22, up)               # one even shade in the hollow, on the underside of the brow
    k = np.maximum(k, on * smoothstep(-4, -26, phi) * smoothstep(-175, -150, phi) * smoothstep(.0, .034, arc))        # and in the corner towards the beak
    k = np.maximum(k, near * .8 * smoothstep(1.05, .25, np.linalg.norm((P - INNER) / [.020, .022, .014], axis=1)))
    c.tone[:] = c.tone * (1 - .94 * k[:, None]) + np.array([.48, .37, .35]) * .94 * k[:, None]
    c.draw(on * smoothstep(8, 0, phi) * smoothstep(-42, -18, phi) * smoothstep(.006, .030, arc) * smoothstep(end, end - .045, arc) * .85, (.36, .25, .25))      # an ink line along its edge
    below = near * (1 - on * smoothstep(-38, -24, phi))                                                               # skin around the eye, not the brow before it
    c.draw(below * smoothstep(1.17, 1.05, r) * .55, (.40, .29, .28))                                      # rim
    c.draw(below * smoothstep(1.50, 1.12, r) * smoothstep(.10, -.45, up) * .16, (.74, .66, .65))
    side = np.where((x > .05) & (yh > 1.08) & (yh < 1.245), 1.0, 0)
    c.draw(side * smoothstep(.016, .003, np.abs(zh - (1.306 - (1.24 - yh) * .16))) * smoothstep(1.10, 1.225, yh) * .30, (.62, .52, .50))   # streak behind the eye
    c.draw(np.where(near & (yh > 1.27), smoothstep(.030, .006, np.abs(zh - 1.306 - (yh - 1.29) * -.35)), 0) * .26, (.70, .61, .56))   # lores
    # light on the edge of the brow
    b = BROW.dist(P)
    e = (P - EYE) @ unit([.86, 0, -.5])
    c.tone *= 1 + (.10 * np.where((b < .006) & (zh > 1.325), smoothstep(.010, .030, e), 0))[:, None]
    # the rest of the stocking slider colours the legs further up
    leg_ = np.where(d_leg < .03, np.clip(.50 - (z - .36) * 1.1, 0, .5), np.where(d_rear < .03, np.clip(.50 - z * .80, 0, .5), 0))
    c.mask[:, 2] = np.where(c.mask[:, 2] < .5, leg_, c.mask[:, 2])
    c.tone[:] = np.clip(c.tone, 0, 1)


def outline(V):
    """No ink line behind the ridge of the brow: from the side it would run across the forehead like a scratch."""
    return 1 - smoothstep(.034, .018, BROW.dist(V)) * (V[:, 1] > HD[1] + 1.20)


def Plumage_(line, n, P):
    from ..paint import Rows, Plumage
    return Plumage(Rows(line, n, 1.0, start='begin', full=True), P, reach=1.35, point=.2, jitter=0, sharp=2, width=1.05)


def _silhouette(p, ys):
    """Lowest and highest point of a part at the places `ys` along the head."""
    V, E = p.V - HD, np.vstack([p.F[:, [0, 1]], p.F[:, [1, 2]], p.F[:, [2, 0]]])
    a, b = V[E[:, 0]], V[E[:, 1]]
    t = (ys[:, None] - a[:, 1]) / np.where(np.abs(b[:, 1] - a[:, 1]) < 1e-9, 1e-9, b[:, 1] - a[:, 1])
    z = a[:, 2] + t * (b[:, 2] - a[:, 2])
    on = (t >= 0) & (t <= 1)
    lo, hi = np.where(on, z, 9.0).min(1), np.where(on, z, -9.0).max(1)
    ok = np.flatnonzero(on.any(1))
    return np.interp(ys, ys[ok], lo[ok]), np.interp(ys, ys[ok], hi[ok])


def paint_accents(res=1024):
    """Mask (R claws, G horn) and shading of beak and claws. Drawn on the +X half and mirrored."""
    v, u = (np.indices((res, res)) + .5) / res
    A, T = np.zeros((res, res, 4)), np.ones((res, res, 3))
    A[..., 3] = 1
    Y, Z = SIDE['y'] + (u - SIDE['u']) / SIDE['s'], SIDE['z'] - (v - SIDE['v']) / SIDE['s']
    horn = v < .5
    A[..., 0], A[..., 1] = np.where(horn, 0, 1.0), np.where(horn, 1.0, 0)
    # outline of the upper half as it is seen from the side
    ys = np.linspace(1.216, 1.489, 180)
    (up0, up1), (lo0, lo1) = [_silhouette(p, ys) for p in beak()[:2]]
    top, low = np.interp(Y, ys, up1), np.interp(Y, ys, up0)
    k = np.clip((Z - low) / np.maximum(top - low, .01), -1, 1.2)
    over = Z > low - .0005
    mix = lambda w, c: T * (1 - np.clip(w, 0, 1)[..., None]) + np.asarray(c, float) * np.clip(w, 0, 1)[..., None]
    T[:] = [.96, .93, .90]
    T = mix(smoothstep(.45, 1.0, k) * over * .9, [1.05, 1.07, 1.18])                             # light on the ridge
    T = mix(smoothstep(.42, .0, k) * over * .70, [.86, .79, .72])                                # rounder below
    hook = smoothstep(1.262, 1.150, Z + (Y - 1.44) * .25) * (Y > 1.385) * over
    T = mix(hook * .70, [.72, .60, .54])
    for c in (.018, .034, .052):                                                                 # rings of growth
        d = np.hypot(Y - 1.388, (Z - 1.200) * .9) - .056 - c
        T *= 1 - (.07 * np.exp(-(d / .0022) ** 2) * (Y > 1.375) * over)[..., None]
    edge = 1.3660 + 0 * Z
    cere = (Y < edge) & over
    T = mix(cere * .85, [1.04, 1.10, .92])
    T = mix(cere * smoothstep(.40, .05, k) * .45, [.90, .82, .70])
    T = mix(cere * smoothstep(.022, .004, edge - Y) * .25, [1.06, 1.14, 1.15])
    T = mix(over * np.exp(-((Y - edge - .0010) / .0016) ** 2) * .80, [.50, .33, .22])            # the step where the horn begins
    T = mix(over * (Y > edge) * smoothstep(.016, .001, Y - edge) * .34, [.70, .52, .36])
    # nostril: a slanted slit in the cere
    a, q = np.radians(-52), (Y - 1.3515, Z - 1.3000)
    e, f = q[0] * np.cos(a) + q[1] * np.sin(a), -q[0] * np.sin(a) + q[1] * np.cos(a)
    r = np.hypot(e / .0092, f / (.0036 + .12 * e))
    T = mix(np.exp(-((r - 1.45) / .30) ** 2) * (f > 0) * .7, [1, 1, .97])
    T = mix(smoothstep(1.55, 1.05, r) * .55, [.62, .42, .26])
    T = mix(smoothstep(1.08, .86, r), [.17, .10, .09])
    T = mix(over * smoothstep(.0052, .0008, np.abs(Z - low)) * (Y > 1.23) * .72, [.46, .29, .19])       # cutting edge
    # lower half
    low2 = np.interp(Y, ys, lo0)
    g = np.clip((low - Z) / np.maximum(low - low2, .004), 0, 1)
    under = horn & ~over
    T = np.where(under[..., None], np.array([.93, .88, .84]) * (1 - np.array([.22, .28, .32]) * g[..., None] ** 1.3) * (1 - .10 * smoothstep(1.36, 1.42, Y))[..., None], T)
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
BIT = HD + [.130, 1.206, 1.228]
# breastplate: places and heights at the side, then angles (0 = middle of the breast) and heights in front; high enough for the forelegs to swing below it
STRAP = ((.452, .955), (.54, .955), (.64, .960), (.72, .962)), (64, 48, 32, 16, 0), (.955, .921, .866, .811, .768)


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
    a = np.radians([0, 18, 36, 54, 72, 88])
    top = fit.cast(HD + [0, 1.128, 1.30], np.stack([np.sin(a), 0 * a + .05, np.cos(a)], 1))[0]
    low = fit.cast([HD + [0, y, z] for y, z in ((1.140, 1.275), (1.150, 1.255), (1.164, 1.241), (1.180, 1.233), (1.196, 1.229))], [1, 0, 0])[0]
    t.belt('crown', np.vstack([top, low]), .0088, look='cheek', rows=11, middle=(True, False), bone='Head')
    t.hoop('bit', BIT - [.008, 0, 0], .0175, .0040, off=.0075, bone='Head')
    brow = fit.cast(HD + np.column_stack([[0, .028, .056, .082, .104], [1.270, 1.246, 1.206, 1.164, 1.130], np.full(5, 1.25)]), [0, 0, 1])[0]
    t.belt('brow', brow, .0110, 'metal', 'brow', rows=5, middle=(True, False), bone='Head')
    t.plate('jewel', brow[0] + [0, .002, 0], 'diadem', .0030, .006, up=(0, -.4, 1), lift=.0030, bone='Head', look='gem')
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest')} | {k: 'bridle' for k in ('crown', 'bit', 'brow', 'jewel')})


# ---------------------------------------------------------------- ruff, ear feathers and tail tuft
RUFF_N, RUFF_VARY = 9, 1.7
#        root and end along the neck (nape, throat), height of the points above the skin (nape, throat); each ring begins well above the notches of the one before
RUFF = (((1.690, 1.612), (1.565, 1.530), (.016, .018)), ((1.634, 1.578), (1.475, 1.462), (.020, .034)), ((1.550, 1.517), (1.380, 1.394), (.020, .040)),
        ((1.460, 1.450), (1.285, 1.326), (.014, .038)))
RUFF_BACK = (0, 0, .012, .040)
STRIP = [(0, .170 * i, 1, .170 * (i + 1)) for i in range(len(RUFF))]
EAR_OUT = ((0, .78), (.34, .97), (.66, .73), (1, .02))                 # outlines of these pieces in the texture
TUFT_OUT = ((0, .53), (.22, .97), (.49, .90), (.76, .50), (1, .02))
STAMP = [(.13 * i, .690, .13 * (i + 1), 1.0) for i in range(4)]      # two ear feathers, two locks of the tail
#          foot: ahead, up; length, tilt to the back in degrees, spread to the side, width, height over the others
PLUMES = ((.020, .004, .262, 46, .42, .058, .012), (.004, .000, .240, 58, .50, .060, .006), (-.012, -.010, .208, 70, .58, .058, .000), (-.022, -.024, .170, 83, .66, .054, -.005), (-.024, -.040, .130, 98, .74, .048, -.009))
TUFT = [[0, -.845, .252], [0, -.90, .250], [0, -.965, .256], [0, -1.035, .276], [0, -1.10, .312], [0, -1.155, .360], [0, -1.195, .420]]


def mane(fit, rig):
    from .. import plumes
    skin, out, J = fit.skin, [], rig.jidx
    ease = lambda ab: lambda t: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    for i, (root, edge, up) in enumerate(RUFF):
        shift = lambda e, b: lambda t: e(t) + b * np.exp(-((t - 66) / 24) ** 2)      # shorter where the shoulder of the wing stands out
        end, start = shift(ease(edge), RUFF_BACK[i]), shift(ease(root), .4 * RUFF_BACK[i])
        p, t, k, foot = plumes.skirt(skin, TRUNK, start, end, RUFF_N, ease(up), plumes.inner(STRIP[i]), notch=.62, seed=i, vary=RUFF_VARY)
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
    # ear plumes (option GB1): long feathers rise behind the end of the brow and sweep back, the foremost over the shorter ones behind it
    foot, out_ = HD + [.104, 1.088, 1.388], unit([.50, .80, .15])
    for j, (y, z, ln, tilt, spread, wd, o) in enumerate(PLUMES):
        d = unit([spread, -np.sin(np.radians(tilt)), np.cos(np.radians(tilt))])
        n = unit(out_ - d * (out_ @ d))
        t = np.array([-.24, .22, .62, 1.0])
        C = foot + [0, y, z] + d * (t * ln)[:, None] + n * (o + .10 * ln * (np.maximum(t, 0) - np.maximum(t, 0) ** 2))[:, None] + np.array([0, .07, .05]) * (ln / .22 * np.maximum(t, 0) ** 2)[:, None]
        p = plumes.leaf(C, np.tile(np.cross(d, n), (4, 1)), np.tile(n, (4, 1)), [wd * .74, wd, wd * .80, 0], [.010, .014, .009, 0], plumes.inner(STAMP[j % 2]), sag=.004, tag='eartuft')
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
    """Grey map: from gold (dark) to white (light)."""
    from .. import plumes
    f, k = plumes.stamp_feather, plumes.stamp_lock
    #        where a feather comes out, its middle, its point: at the nape and at the throat; white at the head, more and more golden below (sheet 08)
    tones = (((.52, .62, .60), (.55, .64, .62)), ((.48, .58, .46), (.52, .62, .54)), ((.43, .52, .34), (.48, .59, .41)), ((.36, .43, .25), (.44, .55, .31)))

    def look(i):
        a, b = tones[i]
        return lambda x: [p + (q - p) * smoothstep(.22, .80, x) for p, q in zip(a, b)]
    return plumes.atlas([(STRIP[i], lambda r, i=i: plumes.paint_skirt(r, RUFF_N, look(i), notch=.62, seed=i, vary=RUFF_VARY)) for i in range(len(RUFF))]
                        + [(STAMP[i], lambda r, i=i: f(r, 7 + i, root=.60, tip=.34, dark_tip=.14, splits=2, outline=EAR_OUT)) for i in range(2)]
                        + [(STAMP[2 + i], lambda r, i=i: k(r, i, root=.24, tip=.150, outline=TUFT_OUT)) for i in range(2)])


# ---------------------------------------------------------------- movement
MOVE = dict(
    # at rest the wings rise in an arch behind the princess, elbows out, broad sides to the front; saddle, girth and legs stay free (approved alicorn sheet)
    fold=dict(E=(.522, .330, 1.540), W=(.632, .090, 1.960), hand=(.12, -.70, .70), arm_n=(-.774, -.467, .427), fore_n=(-.86, -.44, -.25), hand_n=(-.80, -.45, -.40), bend=-8.0,
              fan=[(.250, .52, -.84, -.12), (.51, .44, -.89, -.08), (.57, .42, -.90, -.06), (.80, .39, -.91, .08), (1.05, .34, -.90, .26), (1.10, .33, -.88, .32), (1.20, .28, -.82, .50), (1.285, .22, -.74, .64)],
              feather_n=None),
    # in the dive they lie back beside the princess, elbows out, feathers closed to a point
    stoop=dict(E=(.654, .300, 1.242), W=(.650, -.230, 1.350), hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(.250, .20, -.98, .00), (.51, .08, -.99, .06), (.57, .02, -.99, .10), (.80, -.03, -.98, .16), (1.05, -.05, -.97, .22), (1.10, -.05, -.97, .23), (1.20, -.04, -.965, .25), (1.285, -.02, -.96, .27)],
               feather_n=(-.42, .20, .88)),
    front_foot=('FrontFoot', 30.0, -10.0), rear_foot=('RearFoot', 40.0, -60.0), front_fast=(45, -48, -77, -82),
    front_call=(50, 58, 58, 50), rear_call=(20, -40, -10, -6), foot_call=108.0,
    toes=[('Talon%d' % (i + 1), np.cross(toe_dir(a), UP)) for i, (a, l) in enumerate(TOES)])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
