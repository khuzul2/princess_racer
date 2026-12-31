"""Suncrest Griffin: eagle front, lion back (sheets gate_a_ref_02 and option GB1)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..parts import Part, tube, claw, disc_cap, sphere_patch, lid, lash
from ..rig import Rig
from ..skin import HalfTube, Tube, Dome
from ..uvpaint import shingles, smoothstep, hash01
from .. import feathers
from ..tack import loop, GOLD

ID = 'mount_griffin'

EYE = np.array([.074, 1.260, 1.322])
EYE_R = .042
GAZE = unit([.62, .78, .02])
UP = np.array([0, 0, 1.0])
FOOT = np.array([.21, .885, .05])
TOES = ((-26, .20), (0, .22), (26, .195), (180, .145))  # inner, middle, outer, back
PAW = ((-.050, -.115), (-.018, -.092), (.018, -.092), (.050, -.115))


def toe_dir(a):
    return rot([0, 0, 1], -a) @ np.array([0, 1.0, 0])


# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.35, .775, .085, .075, .10], [0, -.24, .79, .165, .165, .17], [0, -.08, .80, .20, .185, .175],
              [0, .12, .81, .222, .195, .19], [0, .34, .825, .255, .21, .255], [0, .57, .86, .285, .245, .33],
              [0, .77, .93, .292, .215, .385], [0, .925, 1.05, .25, .175, .355], [0, 1.02, 1.175, .19, .148, .265],
              [0, 1.075, 1.29, .14, .13, .18], [0, 1.10, 1.35, .10, .10, .12]], cap=(.05, .05))
BREAST = Ellipsoid([0, .97, .80], [.20, .20, .21])
BOSS = Ellipsoid([.186, .698, 1.048], [.093, .142, .108], rot([1, 0, 0], -18))   # shoulder that the wing grows out of
SKULL = Ellipsoid([0, 1.135, 1.318], [.132, .172, .130])
FACE = Loft([[0, 1.18, 1.272, .10, .09, .085], [0, 1.275, 1.268, .066, .080, .078], [0, 1.338, 1.272, .040, .060, .064]], cap=(.05, .02))
CHEEK = Ellipsoid([.080, 1.150, 1.232], [.068, .10, .074])
BROW = Loft([[.026, 1.324, 1.331, .020, .011, .010], [.051, 1.309, 1.347, .031, .016, .013], [.082, 1.270, 1.370, .039, .018, .014],
             [.100, 1.205, 1.387, .036, .015, .012], [.099, 1.135, 1.388, .022, .006, .006]], side=(-.86, 0, .5), cap=(.014, .03))
SOCKET = Ellipsoid(EYE + GAZE * .022 + [0, 0, -.004], [.056, .040, .036], rot([0, 0, 1], -38))
MOUTH = Ellipsoid([0, 1.356, 1.196], [.115, .092, .064])      # hollow between the halves of the beak
# front legs: feathered down to the ankle, then scaled
FLEG = Loft([[.175, .64, .98, .10, .18], [.207, .755, .78, .122, .185], [.222, .845, .60, .110, .142], [.222, .882, .46, .090, .108],
             [.216, .888, .375, .072, .082], [.214, .888, .335, .058, .064]], cap=(.08, .01))
SHANK = Loft([[.212, .888, .37, .046, .052], [.211, .885, .25, .044, .049], [.21, .880, .13, .043, .048], [.21, .885, .060, .052, .055]], cap=(.02, .02))


def _toe(a, l):
    d = toe_dir(a)
    return Loft([[*(FOOT + d * .02), .034, .034], [*(FOOT + d * l * .42 + [0, 0, .010]), .0315, .034], [*(FOOT + d * l * .75 + [0, 0, -.010]), .0265, .0275],
                 [*(FOOT + d * l + [0, 0, -.021]), .0245, .0250]], cap=(.02, .019))


TOE = [_toe(a, l) for a, l in TOES]
# hind legs of a lion
HLEG = Loft([[.13, -.19, .84, .085, .16, .15], [.165, -.16, .70, .110, .19, .175], [.190, -.115, .55, .100, .155, .125], [.195, -.112, .45, .080, .100, .090],
             [.195, -.195, .36, .060, .070, .068], [.195, -.285, .28, .052, .058, .058], [.195, -.30, .19, .048, .052, .050], [.195, -.275, .10, .055, .055, .055]], cap=(.08, .04))
PAWS = Ellipsoid([.195, -.205, .058], [.072, .115, .056])
PTOE = [Ellipsoid([.195 + dx, y, .036], [.0225, .040, .035]) for dx, y in PAW]
TAIL = Loft([[0, -.29, .84, .055], [0, -.385, .765, .042], [0, -.455, .61, .033], [0, -.525, .45, .029], [0, -.62, .325, .026], [0, -.75, .255, .024],
             [0, -.88, .25, .022]], cap=(.04, .015))


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .07).add(STUMP, .06)
    s.add(SKULL, .05).add(FACE, .035).add(CHEEK, .05).add(BROW, .030)
    s.cut(SOCKET, .014).cut(MOUTH, .010)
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
    h = .0135 + np.maximum(np.linalg.norm(P - [.076, 1.275, 1.335], axis=1) - .05, 0) * .32
    h = np.minimum(h, .042 + np.maximum(1.18 - P[:, 2], 0) * .5)
    f = .0275 + np.maximum(P[:, 2] - .10, 0) * .5 + np.maximum(.72 - P[:, 1], 0) * .5
    t = .020 + np.maximum(np.linalg.norm((P - [.195, -.095, .036]) * [.6, 1, 1], axis=1) - .035, 0) * .6
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .09, 0) * .6
    m = .023 + np.maximum(np.linalg.norm(P - [.02, 1.275, 1.222], axis=1) - .05, 0) * .6
    return np.minimum(np.minimum(np.minimum(h, m), w), np.minimum(f, t))


MESH = dict(h0=.011, chord=.0068, lo=.0165, hi=.115, iters=7, pins=[[0, -.90, .25]] + [FOOT + toe_dir(a) * (l + .019) + [0, 0, -.021] for a, l in TOES])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Head'], 'Root',
            [[0, -.24, .86], [0, -.05, .87], [0, .16, .88], [0, .38, .90], [0, .60, .93], [0, .80, 1.02], [0, .92, 1.12], [0, 1.02, 1.22], [0, 1.075, 1.30]], [0, 1.30, 1.31])
    r.bone('SaddleAnchor', 'Spine_02', [0, .224, 1.122], (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', [.357, .198, .694], (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.322, 1.072], (0, 0, 1), socket=True)
    r.bone('ChamfronSocket', 'Head', [0, 1.20, 1.44], (0, 0, 1), socket=True)
    r.pair('ReinBit', 'Head', [.143, 1.222, 1.226], (0, 0, 1), socket=True)
    r.bone('Jaw', 'Head', [0, 1.205, 1.236], (0, 1, -.06))
    r.pair('Ear', 'Head', [.092, 1.13, 1.40], (.45, -.55, .70), z=(0, .8, .6))
    r.pair('Eye', 'Head', EYE, GAZE, z=UP)
    r.pair('EyelidUpper', 'Head', EYE, GAZE, z=UP)
    r.pair('EyelidLower', 'Head', EYE, GAZE, z=UP)
    r.pair('Scapula', 'Chest', [.17, .58, 1.06], (.1, .25, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.195, .655, .96], [.221, .845, .60], [.213, .888, .345], [.21, .883, .115]], [.21, .885, .04], pair=True)
    r.pair('FrontFoot', 'FrontPastern', [.21, .885, .035])
    for i, (a, l) in enumerate(TOES):
        r.pair('Talon%d' % (i + 1), 'FrontFoot', FOOT + toe_dir(a) * .055 + [0, 0, .004], toe_dir(a), x=np.cross(toe_dir(a), UP))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.160, -.175, .76], [.193, -.105, .47], [.195, -.285, .275], [.195, -.290, .105]], [.195, -.24, .045], pair=True)
    r.pair('RearFoot', 'RearPastern', [.195, -.235, .045])
    for n, dx in (('Inner', -.034), ('Mid', 0), ('Outer', .034)):
        r.pair('RearToe' + n, 'RearFoot', [.195 + dx, -.150, .040])
    T = [[0, -.33, .815], [0, -.415, .72], [0, -.462, .59], [0, -.52, .46], [0, -.60, .345], [0, -.70, .272], [0, -.80, .250]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(7)], 'Pelvis', T, [0, -.90, .25])
    r.chain(['TailDyn_01', 'TailDyn_02', 'TailDyn_03'], 'Tail_07', [[0, -.875, .251], [0, -.975, .258], [0, -1.075, .297]], [0, -1.165, .372])
    r.chain(['ManeDyn_01', 'ManeDyn_02'], 'Neck_01', [[0, .86, 1.215], [0, .795, 1.165]], [0, .725, 1.125])
    r.chain(['ManeDynSide_*_01', 'ManeDynSide_*_02'], 'Neck_01', [[.235, .955, 1.08], [.262, .895, 1.015]], [.285, .84, .955], pair=True)
    r.chain(['ManeDynBrisket_01', 'ManeDynBrisket_02'], 'Neck_01', [[0, 1.215, 1.03], [0, 1.225, .955]], [0, 1.215, .87])
    wing_bones(r)
    return r.finish()


# ---------------------------------------------------------------- wings
WING = feathers.Wing(
    [.268, .672, 1.105], 14, S=(0, 0), E=(.60, -.16), W=(1.06, .02), H=(1.27, -.03),
    #       place, front edge s f, coverts: direction, length, thickness above, below
    panel=[(-.050, -.050, .030, 100, .024, .030, .030), (.062, .064, .066, 97, .027, .042, .037), (.120, .125, .078, 96, .026, .043, .034), (.250, .265, .080, 95, .036, .042, .028),
           (.375, .395, .074, 94, .090, .042, .027), (.480, .510, .070, 93, .160, .042, .028), (.580, .620, .070, 92, .192, .042, .028), (.680, .725, .074, 91, .200, .040, .026),
           (.780, .825, .080, 89, .204, .038, .025), (.880, .920, .086, 87, .206, .036, .024), (.975, 1.015, .088, 83, .208, .034, .023), (1.060, 1.095, .080, 74, .212, .032, .022),
           (1.135, 1.170, .062, 58, .214, .027, .019), (1.208, 1.250, .042, 38, .208, .022, .016), (1.272, 1.318, .022, 11, .200, .016, .013, .037)],
    #       s, direction, length, width - from the tip inwards
    flight=[('primary', s, a, l, w) for s, a, l, w in (
                (1.285, 8, .66, .086), (1.268, 13.5, .76, .092), (1.250, 19.5, .82, .097), (1.232, 26, .84, .100), (1.213, 33, .82, .102),
                (1.193, 40.5, .78, .103), (1.172, 48.5, .73, .103), (1.150, 56.5, .68, .103), (1.127, 64, .64, .104), (1.100, 71, .60, .105))]
         + [('secondary', s, a, l, .107) for s, a, l in (
                (1.050, 76, .580), (.997, 80, .575), (.943, 83, .570), (.890, 85.5, .565), (.837, 87.5, .560), (.783, 89, .555), (.730, 90, .545), (.677, 91, .530), (.623, 91.5, .510), (.570, 92, .485))]
         + [('tertial', s, a, l, w) for s, a, l, w in ((.510, 92.5, .445, .105), (.450, 93, .400, .101), (.385, 93, .345, .096), (.315, 93, .280, .088))])

# the shoulder runs on into the wing: the plumage of the body covers the root of the arm and bends with it
STUMP = Loft([[*WING.at(-.10, .004, -.030), .120, .085, .095], [*WING.at(-.02, .004, -.006), .097, .067, .072], [*WING.at(.024, .006, .001), .076, .053, .052],
              [*WING.at(.053, .008, .003), .058, .038, .035]], side=(0, -1, 0), cap=(.02, .014))

BROWN, CREAM, DARK = np.eye(3)
_mix = lambda a, b, c=0.0: (a, b, c)
_row = lambda at, w, l, base, tip, hint, phase, lean=0, **st: dict(at=at, width=w, length=l, base=base, tip=tip, hint=hint, phase=phase, lean=lean, turn=20, stray=.30,
                                                                   style=dict(dict(tone=.84, vary=.08, dark=.34, splits=1), **st))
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
        Dome('head', [SKULL, FACE, CHEEK, BROW], ['Head'], soft=.035, bias=.002, centre=[0, 1.13, 1.285], axis=[0, 1, .06], radius=.17, size=1.55),
        Tube('fleg', [FLEG], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R'], soft=.045, joint=.5, width=.62, seam=-90),
        Tube('shank', [SHANK], ['FrontShin_R', 'FrontFetlock_R', 'FrontPastern_R', 'FrontFoot_R'], soft=.010, joint=.3, width=.30, seam=-90),
        *[Tube('toe%d' % i, [TOE[i]], f(i + 1), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.52, seam=-90),
        Dome('paw', [PAWS] + PTOE, ['RearFoot_R'], soft=.015, centre=[.195, -.20, .05], axis=[0, 0, 1], up=[0, 1, 0], radius=.085, half=False),
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(7)], soft=.020, joint=.5, width=.11),
    ]


def special(V, W, g, rig):
    """The skin under the lower beak follows the jaw, the root of the wing follows the arm."""
    k = (smoothstep(-.05, .10, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    j, h = rig.jidx['Jaw'], rig.jidx['Head']
    k = smoothstep(1.246, 1.284, V[:, 1]) * smoothstep(1.241, 1.220, V[:, 2]) * (np.abs(V[:, 0]) < .12)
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
    p.uv = np.stack([SIDE['u'] + (p.V[:, 1] - SIDE['y']) * SIDE['s'], SIDE['v'] + (SIDE['z'] - p.V[:, 2]) * SIDE['s']], 1)
    return p


def beak():
    up = tube('accents', [[0, 1.235, 1.281, .046, .034, .038], [0, 1.295, 1.283, .056, .048, .047], [0, 1.345, 1.284, .053, .054, .052], [0, 1.385, 1.280, .044, .054, .054],
                          [0, 1.417, 1.267, .036, .050, .051], [0, 1.443, 1.246, .028, .043, .045], [0, 1.460, 1.219, .021, .035, .036], [0, 1.466, 1.189, .013, .023, .022], [0, 1.459, 1.156, 0, 0, 0]],
              section=BEAK_SEC, crease=42, tag='beak_up')
    lo = tube('accents', [[0, 1.215, 1.219, .034, .018, .026], [0, 1.30, 1.219, .043, .019, .031], [0, 1.350, 1.219, .039, .017, .029], [0, 1.393, 1.214, .027, .013, .021], [0, 1.430, 1.204, 0, 0, 0]],
              section=LOWER_SEC, crease=42, tag='beak_low')
    tongue = tube('oral', [[0, 1.23, 1.231, .026, .008, .006], [0, 1.32, 1.236, .024, .008, .006], [0, 1.392, 1.226, 0, 0, 0]], segs=6, crease=70, tag='tongue')
    return [side_uv(up), side_uv(lo), tongue]


def eyes():
    out = []
    V, F, s, w = sphere_patch(EYE, EYE_R, GAZE, UP, 78, 62, 6, 4)
    out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
    V, F, q = disc_cap(EYE, EYE_R + .0016, unit(GAZE + [-.11, .06, 0]), UP, 73, 2, 14)      # looks a little more ahead than the eye itself
    p = Part('eye_iris', V, F, crease=90, tag='iris')
    p.uv = np.stack([.25 + q[:, 0] * .245, .5 - q[:, 1] * .441], 1)
    out.append(p)
    # angry upper lid: low at the beak, higher outside
    up_edge = lambda a: 15 + .27 * a - .0012 * a * a
    lo_edge = lambda a: -45 - .03 * a + .0038 * a * a
    out.append(lid('body', EYE, EYE_R, GAZE, UP, up_edge, 95, 84, 6, 2, .0055, tag='lid_up'))
    out.append(lid('body', EYE, EYE_R, GAZE, UP, lo_edge, -92, 84, 6, 2, .0048, tag='lid_low'))
    out.append(lash(EYE, EYE_R + .0055, GAZE, UP, up_edge, 78, 7, 7, .0022, wing=8))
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
    return {'beak_up': 'Head', 'beak_low': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R',
            'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}[t]


# ---------------------------------------------------------------- colours
LIDS = ((0, 0, 0, 0), (255, 0, 0, 0))   # upper lid brown, lower one cream
LID_TONE = ((150, 122, 112), (208, 176, 154))
BEAK_END = np.array([0, 1.36, 1.285])


def bib(P):
    """Metres inside the cream parts: face below the eyes, throat and breast (negative = brown)."""
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    wide = np.interp(z, [.50, .58, .68, .80, .94, 1.06, 1.16, 1.25], [.0, .055, .100, .140, .160, .165, .160, .150])
    front = np.interp(z, [.60, .80, 1.0, 1.12, 1.2], [.74, .80, .90, .98, 1.02])
    breast = np.minimum(np.minimum(wide - x, (y - front) * .7), 1.235 - z)
    face = np.interp(y, [1.00, 1.06, 1.12, 1.18, 1.235, 1.30, 1.36], [1.10, 1.165, 1.222, 1.262, 1.280, 1.312, 1.33]) - z
    return np.maximum(breast, np.minimum(face, (y - 1.0) * .8))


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
    h = smoothstep(.30, .16, np.linalg.norm(P - [0, 1.16, 1.31], axis=1))[:, None] * (P[:, 2:3] > 1.05)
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
    H = np.array([0, 1.16, 1.31])

    def spacing(Q):
        s = np.clip(.0185 + .080 * np.maximum(np.linalg.norm(Q - H, axis=1) - .13, 0), 0, .043)
        s = np.where((Q[:, 1] > .5) & (Q[:, 2] < .85), np.minimum(s, .024 + .045 * np.maximum(Q[:, 2] - .36, 0)), s)
        s = np.minimum(s, .024 + .22 * np.maximum(STUMP.dist(Q), 0))
        fur = smoothstep(.42, .10, Q[:, 1] + .12 * (Q[:, 2] - .85))
        return s * (1 - fur) + .040 * fur
    R, N = scatter(half.V, half.F, spacing, seed=4)
    ok = ~((R[:, 1] > .5) & (R[:, 2] < .335)) & (R[:, 2] > .10) & (np.linalg.norm((R - EYE) * [1, 1, 1.15], axis=1) > EYE_R + .008) & (R[:, 1] < 1.285)
    ok &= (np.min([k.dist(R) for k in TOE], 0) > .01)
    R, N = R[ok], N[ok]
    F = flow(R)
    F = unit(F - N * (F * N).sum(1, keepdims=True))
    s = spacing(R)
    q = R + F * (s * 1.6)[:, None]                       # colour is decided at the free end
    fur = smoothstep(.36, .14, R[:, 1] + .12 * (R[:, 2] - .85))
    fur = np.maximum(fur, ((R[:, 2] < .62) & (R[:, 1] < .35)) * 1.0)
    in_bib = bib(R)
    W = zone(R, .012 * (hash01(np.arange(len(R)), 3) - .5))
    head = (np.linalg.norm(R - H, axis=1) < .20) & (R[:, 2] > 1.12)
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
                  line=.0024, melt=(.06, .52), turn=11, warm=.05, inkc=(.62, .48, .40) if cream else (.50, .38, .34))
        if head[i]:
            st.update(line=.0016, ink=st['ink'] * .62, dark=st['dark'] * .45, points=1 + int(r2[i] * 1.6))
        if hem[i]:
            st.update(ink=.50, dark=.34, points=1)
        elif r3[i] < (.25 if cream else .48):              # many are only hinted at
            st.update(ink=st['ink'] * .25, dark=st['dark'] * .3)
        return st
    Brush(c).lay(R, N, F, L, Wd, W, .8 * R[:, 1] + .6 * R[:, 2], style, seed=2)

    # --- soft hollows and muscles
    c.draw(smoothstep(.95, .25, open_) * .75, (.66, .52, .48))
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
    c.draw(np.where(on & fr, np.maximum(smoothstep(.11, .03, plate), smoothstep(5, 1.5, np.abs(np.abs(ang) - 60))), 0) * .8, ink)
    c.tone *= 1 + np.where(on & fr, .09 * smoothstep(.15, .5, plate) - .05 * smoothstep(.6, 1, plate), 0)[:, None]
    sc = Plumage_(SHANK, 6, P)
    c.draw(np.where(on & ~fr, smoothstep(.0028, .0008, sc.rim), 0) * .62, ink)
    for t_ in TOE:
        ta, tb, _, tR, tarc, _ = t_.local(P)
        d = t_.dist(P)
        k = gold & (d <= d_toe + 1e-9) & (d < d_shank)
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .0205, 1), np.abs(g) < 66
        c.draw(np.where(k & top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 66))), 0) * .8, ink)
        c.tone *= 1 + np.where(k & top, .10 * smoothstep(.15, .5, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
        c.draw(np.where(k & (np.abs(g) > 118), .6, 0), (.80, .68, .60))
    c.draw(np.where(gold, smoothstep(.95, .35, open_), 0) * .6, (.70, .52, .44))
    c.draw(np.where(gold, smoothstep(.030, .002, hem - z), 0) * .55, (.62, .46, .40))   # shadow of the leg feathers
    ring = (y > .55) & (np.abs(z - hem) < .03) & (d_shank < .03)
    c.draw(np.where(ring, smoothstep(.0045, .0015, np.abs(z - hem) * .7), 0) * .85, (.36, .25, .22))
    c.draw(np.where(ring & (z > hem), smoothstep(.10, .02, 1 - saw) * smoothstep(.022, .004, z - hem), 0) * .5, (.45, .33, .29))

    # --- paws: lines between the toes
    for a, b in ((0, 1), (1, 2), (2, 3)):
        m = .195 + .5 * (PAW[a][0] + PAW[b][0])
        k = (y > -.17) & (y < -.02) & (z < .075) & (d_rear < .02)
        c.draw(np.where(k, smoothstep(.0045, .0015, np.abs(P[:, 0] - m - (y + .10) * .10 * (m - .195) / .034)) * smoothstep(-.165, -.12, y), 0) * .7, (.50, .36, .32))

    # --- corner of the mouth: the yellow rim of the beak runs on below the eye
    zg = 1.2335 + .004 * smoothstep(1.222, 1.275, y)
    wg = np.interp(y, [1.232, 1.250, 1.275, 1.33], [0, .0052, .0080, .0105])
    lip = (x > .030) & (y > 1.232) & (y < 1.345)
    k = np.where(lip, smoothstep(wg + .0012, wg - .0012, np.abs(z - zg)), 0)[:, None]
    c.mask[:] = c.mask * (1 - k) + np.array([0, 0, 1.0, 0]) * k
    c.tone[:] = c.tone * (1 - k) + np.array([1.0, .92, .72]) * k
    c.draw(np.where((x > .03) & (y > 1.225) & (y < 1.345), smoothstep(.0050, .0010, np.abs(np.abs(z - zg) - wg)) * smoothstep(1.225, 1.245, y), 0) * .38, (.50, .34, .30))
    c.draw(np.where((x > .03) & (y > 1.222) & (y < 1.345), smoothstep(.0026, .0010, np.abs(z - zg)) * smoothstep(1.222, 1.25, y), 0) * .85, (.34, .20, .20))

    # --- the hollow between the halves of the beak: dark red, almost black at the back
    m = np.where((y > 1.23) & (x < .10), MOUTH.dist(P), 1.0)
    k = smoothstep(.0085, .0045, m)[:, None]
    c.mask[:] = c.mask * (1 - k)
    deep = smoothstep(.050, .006, x)[:, None] * smoothstep(1.325, 1.272, y)[:, None]
    c.tone[:] = c.tone * (1 - k) + (np.array([.80, .30, .28]) * (1 - deep) + np.array([.46, .15, .16]) * deep) * k
    c.draw(np.where(m < 1, smoothstep(.0135, .0095, m) * smoothstep(.0065, .0090, m), 0) * .55, (.44, .24, .22))

    # --- ground under the ruff: golden brown and shaded, so that no pale skin shows between its feathers
    ta, tb, _, tR, arc, _ = TRUNK.local(P)
    t = np.degrees(np.arctan2(np.abs(ta) / tR[:, 0], tb / np.where(tb >= 0, tR[:, 1], tR[:, 2])))
    along = lambda ab: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    lo, hi = along(RUFF[-1][1]), along(RUFF[0][0])
    k = (smoothstep(lo + .006, lo + .030, arc) * smoothstep(hi + .012, hi - .004, arc) * (TRUNK.dist(P) < .06) * (y > .70))[:, None]
    c.mask[:] = c.mask * (1 - k) + np.array([.10, 0, 0, .90]) * k
    c.tone[:] = c.tone * (1 - k) + np.array([.84, .66, .42]) * k
    c.draw(smoothstep(lo - .045, lo + .004, arc) * (1 - k[:, 0]) * smoothstep(hi, hi - .05, arc) * (TRUNK.dist(P) < .06) * (y > .70) * .40, (.72, .60, .52))

    # --- face: dark rim around the eye that runs out behind it, shadow under the brow, pale line below
    e = P - EYE
    along = e @ GAZE
    r = np.sqrt(np.maximum((e * e).sum(1) - along ** 2, 0)) / EYE_R
    near = (x > .02) & (along > -.055) & (y > 1.12) & (z > 1.24)
    up = (z - EYE[2]) / EYE_R
    dark = (.30, .20, .19)
    c.draw(np.where(near, smoothstep(1.42, 1.02, r) * smoothstep(-.5, .5, up), 0) * .55, (.50, .36, .32))
    c.draw(np.where(near, smoothstep(1.15, 1.0, r), 0) * (.42 + .33 * smoothstep(-.4, .2, up)), dark)
    side = np.where((x > .05) & (y > 1.10) & (y < 1.245), 1.0, 0)
    c.draw(side * smoothstep(.016, .003, np.abs(z - (1.316 - (1.24 - y) * .22))) * smoothstep(1.10, 1.23, y) * .45, (.44, .31, .28))   # streak towards the ear
    c.draw(np.where(near & (y > 1.27), smoothstep(.030, .006, np.abs(z - 1.312 - (y - 1.29) * -.35)), 0) * .45, (.52, .38, .34))   # lores
    # the rest of the stocking slider colours the legs further up
    leg_ = np.where(d_leg < .03, np.clip(.50 - (z - .36) * 1.1, 0, .5), np.where(d_rear < .03, np.clip(.50 - z * .80, 0, .5), 0))
    c.mask[:, 2] = np.where(c.mask[:, 2] < .5, leg_, c.mask[:, 2])
    c.tone[:] = np.clip(c.tone, 0, 1)


def Plumage_(line, n, P):
    from ..paint import Rows, Plumage
    return Plumage(Rows(line, n, 1.0, start='begin', full=True), P, reach=1.35, point=.2, jitter=0, sharp=2, width=1.05)


def paint_accents(res=512):
    """R claws, G beak. Drawn on the +X half and mirrored."""
    v, u = (np.indices((res, res)) + .5) / res
    A = np.zeros((res, res, 4))
    A[..., 3] = 1
    A[..., 1] = 1
    Y, Z = SIDE['y'] + (u - SIDE['u']) / SIDE['s'], SIDE['z'] - (v - SIDE['v']) / SIDE['s']
    beak_ = v < .5
    tip = smoothstep(1.225, 1.165, Z) * (Y > 1.40)
    n = np.hypot(((Y - 1.342) * .92 + (Z - 1.303) * .38) / .0125, ((Z - 1.303) * .92 - (Y - 1.342) * .38) / .0060)
    dark = np.maximum(tip * .45, smoothstep(1.15, .85, n))
    cere = smoothstep(.0035, .0012, np.abs(Y - (1.357 + (Z - 1.29) * .30))) * (Z > 1.245) * .28
    dark = np.maximum(dark, cere)
    A[..., 0] = np.where(beak_, dark, 1)
    A[..., 1] = np.where(beak_, 1 - dark, .06)
    A[:, :res // 2] = A[:, res // 2:][:, ::-1]
    return np.round(A * 255).astype(np.uint8)


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .224, 1.122])
STIRRUP = np.array([.357, .198, .694])
SEAT = [(-.135, .022, .148, .080), (-.120, .050, .165, .088), (-.070, -.002, .188, .073), (.000, -.037, .206, .059), (.100, -.041, .208, .060),
        (.160, -.014, .180, .070), (.191, .036, .132, .080), (.206, .022, .118, .072)]
BIT = np.array([.143, 1.222, 1.226])


def tack(fit):
    M, up = [-1, 1, 1], lambda q: fit.cast(np.column_stack([np.asarray(q, float), np.full(len(q), 1.25)]), [0, 0, 1])
    both = lambda P, N: (np.vstack([P[:0:-1] * M, P]), np.vstack([N[:0:-1] * M, N]))   # rows start on the middle line
    on = dict(on=[fit.skin], sym=True)
    out = fit.cloth(-.045, .468, .770, off=.0120) + fit.flaps(.228, .138, 1.005, .212, .010) + fit.seat(SEAT) + fit.girth(.165) + fit.stirrups(STIRRUP, .240, .985)
    # breastplate: under the wings to a medal on the breast, then between the legs to the girth
    b = np.radians([0, 15, 30, 45, 60, 76])
    P, N = fit.cast(np.stack([0 * b, 0 * b + .80, np.array([.752, .764, .790, .824, .856, .880])], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))
    P2, N2 = fit.cast([[0, y, z] for y, z in ((.70, .906), (.60, .924), (.52, .940), (.440, .956))], [1, 0, 0])
    out.append(fit.strap(*both(np.vstack([P, P2]), np.vstack([N, N2])), .038, .006, .0020, tag='breast', tol=.0026, on=[fit.skin, fit.top], sym=True))
    f, n = fit.cast([0, .80, .752], [0, 1, 0])
    out += fit.medal(f[0] + n[0] * .009, n[0], .044)
    d = f[0] + n[0] * .008
    out.append(tube('tack', [[*(d + [0, .001, -.036]), .010, .004], [*(d + [0, -.001, -.056]), .017, .005], [*(d + [0, -.006, -.092]), 0, 0]], 4, side=(1, 0, 0), uvbox=(GOLD, .3, GOLD + .05, .6), crease=35, tag='drop'))
    out[-1].W = np.tile(fit.skin.weights(f[:1]), (len(out[-1].V), 1))
    # bridle: band over the crown, down behind the eye to the ring at the corner of the beak
    a = np.radians([0, 22, 44, 66, 88])
    P, N = fit.cast([0, 1.115, 1.30], np.stack([np.sin(a), 0 * a + .05, np.cos(a)], 1))
    low, n2 = fit.cast([[0, 1.14, 1.262], [0, 1.18, 1.243], [0, 1.214, 1.228]], [1, 0, 0])
    out.append(fit.strap(*both(np.vstack([P, low]), np.vstack([N, n2])), .017, .005, .0018, rigid='Head', tag='crown', most=15, **on))
    t = np.radians(np.arange(6) * 60)
    out += fit.pair(fit.rigid(loop(BIT + np.stack([0 * t, np.cos(t), np.sin(t)], 1) * .020, .0046, [1, 0, 0], 3, tag='bit'), 'Head'))
    # gold circlet across the forehead with a stone and a point
    P, N = up([(0, 1.186), (.030, 1.176), (.062, 1.150), (.088, 1.122)])
    out.append(fit.strap(*both(P, N), .021, .006, u=GOLD, rigid='Head', tag='circlet', **on))
    p, n = P[0], unit(N[0] + [0, .15, 0])
    out += fit.medal(p + n * .006, n, .021, up=(0, -1, .3), bone='Head')
    q, s = p + [0, -.012, .0085], unit([0, -.42, 1])
    out.append(fit.rigid(tube('tack', [[*(q + s * h), w, .005] for h, w in ((0, .012), (.012, .012))] + [[*(q + s * .029), 0, 0]], 4, side=(1, 0, 0), uvbox=(GOLD, .3, GOLD + .05, .6), crease=35, tag='point'), 'Head'))
    return out


# ---------------------------------------------------------------- ruff, ear feathers and tail tuft
RUFF_N = 11
#        root and end along the neck (nape, throat), height of the points above the skin (nape, throat)
RUFF = (((1.575, 1.590), (1.440, 1.485), (.020, .028)), ((1.470, 1.505), (1.335, 1.395), (.025, .032)), ((1.372, 1.412), (1.235, 1.312), (.024, .030)))
STRIP = [(0, .226 * i, 1, .226 * (i + 1)) for i in range(3)]
EAR_OUT = ((0, .78), (.34, .97), (.66, .73), (1, .02))                 # outlines of these pieces in the texture
TUFT_OUT = ((0, .53), (.22, .97), (.49, .90), (.76, .50), (1, .02))
STAMP = [(.13 * i, .690, .13 * (i + 1), 1.0) for i in range(4)]       # two ear feathers, two locks of the tail
TUFT = [[0, -.845, .252], [0, -.90, .250], [0, -.965, .256], [0, -1.035, .276], [0, -1.10, .312], [0, -1.155, .360], [0, -1.195, .420]]


def mane(fit, rig):
    from .. import plumes
    skin, out, J = fit.skin, [], rig.jidx
    ease = lambda ab: lambda t: ab[0] + (ab[1] - ab[0]) * (1 - np.cos(np.radians(t))) / 2
    for i, (root, edge, up) in enumerate(RUFF):
        p, t, k, foot = plumes.skirt(skin, TRUNK, ease(root), ease(edge), RUFF_N, ease(up), plumes.inner(STRIP[i]), seed=i)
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
    # ear plumes: long pointed feathers behind the brow (option GB1), turned around the plume like a hollow hand, so that it has body from every side
    n0 = unit([.72, .58, .30])
    #                    turn, length, width, root y and z, height in the pile, lean of the flat side
    for j, (a, ln, w, y, z, o, lean) in enumerate(((-50, .125, .046, 1.030, 1.346, -.006, 58), (-26, .190, .054, 1.046, 1.366, .005, 30), (-2, .262, .062, 1.066, 1.384, .013, 0),
                                                   (20, .195, .052, 1.090, 1.396, .005, -32), (42, .125, .042, 1.112, 1.402, -.006, -60))):
        d = rot(n0, a) @ unit(np.array([.26, -.66, .72]) - n0 * (np.array([.26, -.66, .72]) @ n0))
        n = rot(d, lean) @ n0
        side = np.cross(d, n)
        base = np.array([.096, y, z]) + n0 * o
        s = np.array([-.10, .28, .62, 1.0])
        up = unit(np.array([0, .30, 1.0]) - d * (np.array([0, .30, 1.0]) @ d))
        C = base + d * (s * ln)[:, None] + (up * .17 - n * .06) * (ln * np.maximum(s, 0) ** 2)[:, None]
        p = plumes.leaf(C, np.tile(side, (4, 1)), np.tile(n, (4, 1)), [w * .72, w, w * .76, 0], [.006, .011, .007, 0], plumes.inner(STAMP[j % 2]), tag='eartuft')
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
    """Grey map: from golden brown (dark) to cream gold (light)."""
    from .. import plumes
    f, k = plumes.stamp_feather, plumes.stamp_lock
    base = lambda x: .335 + .115 * smoothstep(.25, .80, x)
    tip = lambda x: .500 + .130 * smoothstep(.20, .75, x)
    return plumes.atlas([(STRIP[i], lambda r, i=i: plumes.paint_skirt(r, RUFF_N, base, tip, seed=i)) for i in range(3)]
                        + [(STAMP[i], lambda r, i=i: f(r, 7 + i, root=.20, tip=.50, dark_tip=.06, splits=2, outline=EAR_OUT)) for i in range(2)]
                        + [(STAMP[2 + i], lambda r, i=i: k(r, i, root=.22, tip=.36, outline=TUFT_OUT)) for i in range(2)])


# ---------------------------------------------------------------- movement
MOVE = dict(
    # at rest the wings stand up and back behind the princess; saddle, girth and legs stay free (approved alicorn sheet)
    fold=dict(E=(.417, .200, 1.480), W=(.476, -.185, 1.781), hand=(.10, -.62, .78), arm_n=(-.93, -.25, .27), fore_n=(-.97, -.18, .02), hand_n=(-.97, -.14, .06), bend=-6.0,
              fan=[(.315, .30, -.93, .20), (.51, .16, -.985, .04), (.57, .06, -.985, -.16), (.80, .04, -.995, .08), (1.05, .04, -.95, .30), (1.10, .04, -.92, .39), (1.20, .06, -.80, .60), (1.285, .09, -.62, .78)],
              feather_n=(-.985, -.08, .10)),
    # in the dive they lie back beside the princess, elbows out, feathers closed to a point
    stoop=dict(E=(.660, .300, 1.262), W=(.655, -.230, 1.370), hand=(-.02, -.965, .26), arm_n=(-.36, .05, .93), fore_n=(-.42, .16, .89), hand_n=(-.42, .23, .87), bend=-3.0,
               fan=[(.315, .16, -.985, .02), (.51, .08, -.99, .06), (.57, .02, -.99, .10), (.80, -.03, -.98, .16), (1.05, -.05, -.97, .22), (1.10, -.05, -.97, .23), (1.20, -.04, -.965, .25), (1.285, -.02, -.96, .27)],
               feather_n=(-.42, .20, .88)),
    front_foot=('FrontFoot', 30.0, -10.0), rear_foot=('RearFoot', 40.0, -60.0), front_fast=(52, -46, -75, -80),
    front_call=(50, 58, 58, 50), rear_call=(20, -40, -10, -6), foot_call=108.0,
    toes=[('Talon%d' % (i + 1), np.cross(toe_dir(a), UP)) for i, (a, l) in enumerate(TOES)])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
