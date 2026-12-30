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
BOSS = Ellipsoid([.180, .670, 1.030], [.080, .160, .110])   # shoulder that the wing grows out of
SKULL = Ellipsoid([0, 1.135, 1.318], [.132, .172, .130])
FACE = Loft([[0, 1.18, 1.272, .10, .09, .085], [0, 1.275, 1.268, .066, .080, .078], [0, 1.338, 1.272, .040, .060, .064]], cap=(.05, .02))
CHEEK = Ellipsoid([.080, 1.150, 1.232], [.068, .10, .074])
BROW = Loft([[.026, 1.318, 1.341, .020, .011, .010], [.050, 1.306, 1.354, .029, .014, .012], [.080, 1.270, 1.370, .036, .015, .013],
             [.097, 1.205, 1.379, .034, .013, .012], [.098, 1.14, 1.374, .022, .006, .006]], side=(-.86, 0, .5), cap=(.014, .03))
SOCKET = Ellipsoid(EYE + GAZE * .022 + [0, 0, -.004], [.056, .040, .036], rot([0, 0, 1], -38))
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
    s.add(BREAST, .12).add(BOSS, .07)
    s.add(SKULL, .05).add(FACE, .035).add(CHEEK, .05).add(BROW, .030)
    s.cut(SOCKET, .014)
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
    return np.minimum(h, np.minimum(f, t))


MESH = dict(h0=.011, chord=.0066, lo=.0165, hi=.115, iters=7, pins=[[0, -.90, .25]] + [FOOT + toe_dir(a) * (l + .019) + [0, 0, -.021] for a, l in TOES])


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
    r.chain(['TailDyn_01', 'TailDyn_02', 'TailDyn_03'], 'Tail_07', [[0, -.875, .25], [0, -.955, .275], [0, -1.035, .325]], [0, -1.10, .39])
    r.chain(['ManeDyn_01', 'ManeDyn_02'], 'Neck_01', [[0, .86, 1.215], [0, .795, 1.165]], [0, .725, 1.125])
    r.chain(['ManeDynSide_*_01', 'ManeDynSide_*_02'], 'Neck_01', [[.235, .955, 1.08], [.262, .895, 1.015]], [.285, .84, .955], pair=True)
    r.chain(['ManeDynBrisket_01', 'ManeDynBrisket_02'], 'Neck_01', [[0, 1.215, 1.03], [0, 1.225, .955]], [0, 1.215, .87])
    wing_bones(r)
    return r.finish()


# ---------------------------------------------------------------- wings
WING = feathers.Wing(
    [.272, .682, 1.054], 18, S=(0, 0), E=(.40, -.085), W=(.88, .055), H=(1.18, -.04),
    arm=[(-.045, .040, -.040, .040), (.015, .070, -.070, .066, .046), (.070, .082, -.082, .062, .038), (.195, .114, -.112, .060, .036), (.30, .104, -.122, .054, .040), (.44, .092, -.185, .047), (.66, .092, -.130, .040),
         (.88, .118, -.030, .036), (1.04, .072, -.050, .026), (1.18, .005, -.078, .015)],
    #           s, direction, length, width - from the tip inwards
    primaries=[(1.195, 9, .70, .098), (1.165, 16, .85, .102), (1.133, 24, .93, .106), (1.101, 32, .93, .110), (1.069, 40, .88, .112), (1.037, 48, .81, .114),
               (1.005, 56, .75, .114), (.973, 63.5, .70, .114), (.941, 70.5, .66, .114), (.909, 77, .63, .114)],
    secondaries=[(.862, 83, .60, .116), (.810, 86, .585, .116), (.756, 88, .57, .116), (.700, 89.5, .555, .116), (.644, 90.5, .54, .116), (.588, 91.5, .52, .114),
                 (.532, 92, .49, .112), (.476, 92.5, .44, .108), (.424, 92.5, .37, .100), (.378, 92.5, .28, .090)],
    coverts=[dict(paint='greater', n=13, s0=.425, s1=1.150, l=.46, w=.104, h0=.034, h1=.018, f=.055, first=-.002),
             dict(paint='median', n=11, s0=.445, s1=1.120, l=.27, w=.094, h0=.046, h1=.037, f=.085),
             dict(paint='median', n=4, s0=.115, s1=.315, l=.20, w=.100, h0=.058, h1=.040, f=.075, still=True),
             dict(paint='under', n=11, s0=.425, s1=1.145, l=.60, w=.120, h0=-.034, h1=-.014, f=.050, step=-.0008, first=.005)])

ATLAS = dict(arm=(.512, .012, .760, .550), primary=feathers.grid_boxes(.772, .012, .216, .538, 3), secondary=feathers.grid_boxes(.512, .564, .228, .336, 3),
             greater=feathers.grid_boxes(.750, .564, .238, .196, 3), median=feathers.grid_boxes(.750, .774, .118, .126, 2), under=feathers.grid_boxes(.880, .774, .108, .214, 2))


def wing_bones(r):
    WING.add_bones(r)


def paint_wings(res=1024):
    """R warm brown, G cream, B dark tips."""
    I = np.zeros((res, res, 4))
    I[..., 0] = 1
    P, S, C = feathers.PRIMARY, feathers.SECONDARY, feathers.COVERT
    fp = feathers.feather_paint
    feathers.draw(I, ATLAS['arm'], feathers.arm_paint([(1, 0, 0), (1, 0, 0), (.96, .04, 0), (.90, .10, 0), (.86, .14, 0)],
                                                      [(1, 0, 0), (.80, .20, 0), (.40, .60, 0), (.15, .85, 0), (.10, .90, 0)], 1.31, .26))
    for i, b in enumerate(ATLAS['primary']):
        feathers.draw(I, b, fp(P, .40, (.62, .38, 0), (.10, 0, .90), tip_at=(.36, .70), seed=i, size=(.108, .85), splits=3))
    for i, b in enumerate(ATLAS['secondary']):
        feathers.draw(I, b, fp(S, .45, (.80, .20, 0), (.30, 0, .70), tip_at=(.55, 1.0), seed=10 + i, size=(.114, .55), splits=2))
    for i, b in enumerate(ATLAS['greater']):
        feathers.draw(I, b, fp(C, .42, (.92, .08, 0), (.62, .38, 0), tip_at=(.45, 1.0), seed=20 + i, size=(.098, .32), splits=1, glow=0))
    for i, b in enumerate(ATLAS['median']):
        feathers.draw(I, b, fp(C, .42, (1, 0, 0), (.80, .20, 0), tip_at=(.4, 1.0), seed=30 + i, size=(.088, .19), splits=1, glow=0))
    for i, b in enumerate(ATLAS['under']):
        feathers.draw(I, b, fp(C, .42, (.12, .88, 0), (.26, .74, 0), tip_at=(.4, 1.0), seed=40 + i, size=(.105, .40), splits=1, dark=.7, glow=.2))
    I[:, :res // 2] = I[:, res // 2:][:, ::-1]
    return np.round(np.clip(I, 0, 1) * 255).astype(np.uint8)


def zones():
    f = lambda i: ['Talon%d_R' % i]
    return [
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
    """The skin under the lower beak follows the jaw."""
    j, h = rig.jidx['Jaw'], rig.jidx['Head']
    k = smoothstep(1.228, 1.305, V[:, 1]) * smoothstep(1.246, 1.216, V[:, 2]) * (np.abs(V[:, 0]) < .12)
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
    up = tube('accents', [[0, 1.235, 1.281, .046, .034, .038], [0, 1.295, 1.283, .055, .047, .047], [0, 1.345, 1.284, .052, .053, .052], [0, 1.385, 1.280, .043, .053, .054],
                          [0, 1.416, 1.268, .034, .049, .050], [0, 1.442, 1.248, .025, .042, .041], [0, 1.459, 1.222, .017, .033, .028], [0, 1.466, 1.192, .010, .020, .017], [0, 1.461, 1.158, 0, 0, 0]],
              section=BEAK_SEC, crease=42, tag='beak_up')
    lo = tube('accents', [[0, 1.22, 1.221, .032, .016, .020], [0, 1.30, 1.221, .040, .017, .023], [0, 1.350, 1.221, .036, .015, .022], [0, 1.390, 1.217, .024, .011, .016], [0, 1.424, 1.209, 0, 0, 0]],
              section=LOWER_SEC, crease=42, tag='beak_low')
    lip = tube('accents', [[.045, 1.315, 1.239, .006, .007], [.057, 1.270, 1.234, .0072, .0075], [.071, 1.232, 1.232, .0065, .0068], [.081, 1.200, 1.236, 0, 0]],
               segs=5, crease=70, tag='gape')
    tongue = tube('oral', [[0, 1.23, 1.231, .026, .008, .006], [0, 1.32, 1.236, .024, .008, .006], [0, 1.392, 1.226, 0, 0, 0]], segs=6, crease=70, tag='tongue')
    roof = tube('oral', [[0, 1.25, 1.244, .038, .010, .007], [0, 1.34, 1.240, .032, .010, .007], [0, 1.415, 1.226, 0, 0, 0]], segs=6, crease=70, tag='roof')
    return [side_uv(up), side_uv(lo), side_uv(lip), tongue, roof]


def eyes():
    out = []
    V, F, s, w = sphere_patch(EYE, EYE_R, GAZE, UP, 78, 62, 6, 4)
    out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
    V, F, q = disc_cap(EYE, EYE_R + .0016, GAZE, UP, 46, 2, 14)
    p = Part('eye_iris', V, F, crease=90, tag='iris')
    p.uv = np.stack([.25 + q[:, 0] * .245, .5 - q[:, 1] * .441], 1)
    out.append(p)
    # angry upper lid: low at the beak, higher outside
    up_edge = lambda a: 22 + .20 * a - .0018 * a * a
    lo_edge = lambda a: -31 - .02 * a + .0026 * a * a
    out.append(lid('body', EYE, EYE_R, GAZE, UP, up_edge, 95, 84, 6, 2, .0055, tag='lid_up'))
    out.append(lid('body', EYE, EYE_R, GAZE, UP, lo_edge, -92, 84, 6, 2, .0048, tag='lid_low'))
    out.append(lash(EYE, EYE_R + .0055, GAZE, UP, up_edge, 78, 7, 10, .0025, wing=8))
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
    return {'beak_up': 'Head', 'roof': 'Head', 'beak_low': 'Jaw', 'tongue': 'Jaw', 'gape': ('Head', 'Jaw'), 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R',
            'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}[t]


# ---------------------------------------------------------------- colours
LIDS = ((0, 0, 0, 0), (255, 0, 0, 0))  # upper lid brown, lower lid cream
COLOURS = dict(body_primary=(.62, .43, .27), body_trim=(.93, .75, .44))


def paint_body(c, shape):
    from ..paint import Rows, Rings, Plumage
    P = c.P
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    c.occlusion(shape)
    d_leg, d_shank = FLEG.dist(P), SHANK.dist(P)
    d_toe = np.min([t.dist(P) for t in TOE], 0)
    d_trunk = np.minimum(TRUNK.dist(P), BREAST.dist(P))
    d_head = np.min([k.dist(P) for k in (SKULL, FACE, CHEEK, BROW)], 0)
    d_rear = np.min([k.dist(P) for k in [HLEG, PAWS] + PTOE], 0)

    # --- lion fur at the back
    tan = np.full(len(P), .72)
    a, b, _, R, arc, _ = TRUNK.local(P)
    low = np.clip(-b / R[:, 2], 0, 1)
    belly = smoothstep(.55, .95, low) * (d_trunk < d_rear + .02) * (y < .62) * smoothstep(.03, .01, np.minimum(d_trunk, d_rear))
    inner = smoothstep(.10, .02, x - .06) * (d_rear < .02) * smoothstep(.10, .35, z)
    cream = np.maximum(belly * .75, inner * .4)

    # --- feathers from the head over the neck and the breast to the front legs
    trunk = Plumage(Rows(TRUNK, 15, .82), P, reach=2.1, point=.30, jitter=.55, sharp=1.6, tip=.66, width=1.16)
    leg = Plumage(Rows(FLEG, 8, .95, start='begin', full=True, lo=.034), P, reach=2.1, point=.28, jitter=.5, sharp=1.6, tip=.68, width=1.16)
    head = Plumage(Rings([0, 1.215, 1.285], [0, 1, 0], 14, .022, .150), P, reach=2.1, point=.30, jitter=.45, sharp=1.6, tip=.66, width=1.16)
    near = (d_head < .10) & (z > 1.02)
    h = head.mean(P, near)
    on_head = near & (head.R <= 13.0 + 2.5 * np.cos(head.C / 14 * np.pi))
    hem = .33 + .11 * trunk.C / 15 + .06 * (trunk.rnd - .5)
    on_trunk = ~on_head & (d_trunk < .06) & (trunk.at[:, 1] > hem) & (FLEG.dist(trunk.at) > -.030) & (d_shank > .002) & (d_toe > .002) & (d_rear > .03)
    on_leg = ~on_head & ~on_trunk & (d_leg < .035) & (z > .30) & ((leg.at[:, 2] > .37) & (d_shank > -.002) | (d_leg < d_shank - .003) & (z > .35))
    feather = on_head | on_trunk | on_leg

    # cream breast, pointed towards the belly, decided feather by feather
    q = trunk.at
    front = np.abs(q[:, 0])
    wide = np.interp(q[:, 2], [.56, .64, .74, .86, 1.0, 1.12, 1.25], [.03, .085, .125, .150, .150, .130, .115])
    bib = on_trunk & (front < wide + .045 * (trunk.rnd - .5)) & (q[:, 1] > .72) & (trunk.C > 7.5)
    face = on_head & (h[:, 2] < np.interp(h[:, 1], [1.02, 1.12, 1.20, 1.30], [1.13, 1.20, 1.265, 1.30]) + .02 * (head.rnd - .5))
    col = np.where(bib | face, 1.0, 0.0)
    for f, on in ((trunk, on_trunk), (leg, on_leg), (head, on_head)):
        col = np.where(on, np.maximum(col, (smoothstep(.40, 1.0, f.t) * .12 + .03) * smoothstep(.2, .7, f.rnd2)), col)
    pale = np.where(on_trunk, trunk.t, np.where(on_head, head.t, 1))
    col = np.where(bib | face, 1 - .34 * smoothstep(.62, .12, pale), col)
    c.mask[:, 0] = np.where(feather, col, cream)
    c.mask[:, 3] = np.where(feather, 0, tan)
    c.feathers(trunk, on_trunk & ~bib, ink=.62, line=.0036, shadow=.24, depth=.016, calm=.55, tone=.07)
    c.feathers(trunk, bib, ink=.85, line=.0036, shadow=.30, depth=.020, dark=.42, calm=.25)
    c.feathers(leg, on_leg, ink=.62, line=.0034, shadow=.24, depth=.014, calm=.5, tone=.07)
    c.feathers(head, on_head, ink=.40, line=.0024, shadow=.12, depth=.006, shaft=.2, calm=.8)

    # hem of the feathers over the fur and over the scaled legs
    fur = ~feather & ~((y > .55) & (z < .42) & (np.minimum(d_shank, d_toe) < .02))
    under = np.where(fur & (d_rear > .03), trunk.under, 9)
    c.line(smoothstep(.0045, .001, under), .8, .55)
    c.shade(smoothstep(.030, 0, under), .72)

    # short fur strokes
    ft = Plumage(Rows(TRUNK, 11, 1.0), P, reach=1.0, point=.0, jitter=.8, sharp=1.0)
    hl = Plumage(Rows(HLEG, 6, 1.2, start='begin', full=True, lo=.05), P, reach=1.0, point=.0, jitter=.8, sharp=1.0)
    for f, on in ((ft, fur & (d_rear > .0) & (d_trunk < .02)), (hl, fur & (d_rear < .004) & (z > .14))):
        k = on & (f.rnd > .62)
        c.line(np.where(k, smoothstep(.0045, .0015, f.rim) * smoothstep(.45, .8, f.t), 0), .38, .80)

    # scaled legs: broad plates in front, small scales at the sides
    gold = ~feather & (y > .55) & (z < .42) & (np.minimum(d_shank, d_toe) < .02)
    c.mask[gold, 2] = 1.0
    c.mask[gold, 0] = c.mask[gold, 3] = 0
    c.ilm[gold, 2] = .45
    sa, sb, _, sR, sarc, _ = SHANK.local(P)
    ang = np.degrees(np.arctan2(sa / sR[:, 0], sb / sR[:, 1]))
    on = gold & (d_shank < d_toe)
    plate = np.mod(sarc / .024, 1)
    fr = np.abs(ang) < 58
    c.line(np.where(on & fr, np.maximum(smoothstep(.12, .03, plate), smoothstep(5, 1.5, np.abs(np.abs(ang) - 58))), 0), .7, .60)
    c.light(np.where(on & fr, smoothstep(.2, .55, plate) * smoothstep(1, .75, plate) * smoothstep(50, 20, np.abs(ang)), 0), .72)
    sc = Plumage(Rows(SHANK, 6, 1.0, start='begin', full=True), P, reach=1.35, point=.2, jitter=0, sharp=2, width=1.05)
    c.line(np.where(on & ~fr, smoothstep(.0026, .0008, sc.rim), 0), .55, .66)
    for i, t in enumerate(TOE):
        ta, tb, _, tR, tarc, _ = t.local(P)
        d = t.dist(P)
        k = gold & (d <= d_toe + 1e-9) & (d < d_shank)
        tan_ = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl = np.mod(tarc / .021, 1)
        top = np.abs(tan_) < 62
        c.line(np.where(k & top, np.maximum(smoothstep(.13, .03, pl), smoothstep(7, 2, np.abs(np.abs(tan_) - 62))), 0), .7, .60)
        c.light(np.where(k & top, smoothstep(.2, .55, pl) * smoothstep(1, .7, pl), 0), .70)
        c.shade(np.where(k & (np.abs(tan_) > 120), 1.0, 0), .80)

    # face: dark rim around the eye, shadow under the brow
    e = P - EYE
    along = e @ GAZE
    r = np.sqrt(np.maximum((e * e).sum(1) - along ** 2, 0))
    ring_ = (np.abs(r - EYE_R * .98) < .02) & (along > -.045) & (x > .02) & on_head
    low_ = smoothstep(.0, -.7, (z - EYE[2]) / EYE_R)
    c.line(np.where(ring_, smoothstep(.013, .003, np.abs(r - EYE_R * .98)) * (1 - .8 * low_), 0), .85, .50)
    streak = on_head & (y < 1.235) & (y > 1.10) & (x > .05)
    c.line(np.where(streak, smoothstep(.012, .004, np.abs(z - (1.318 - (1.235 - y) * .16))) * smoothstep(1.10, 1.20, y), 0), .55, .66)

    # raising the stockings in the stable colours the legs further up
    c.mask[:, 2] = np.where(c.mask[:, 2] < .5, np.where(d_leg < .03, np.clip(.50 - (z - .36) * 1.1, 0, .5), np.where(d_rear < .03, np.clip(.50 - z * .80, 0, .5), 0)), c.mask[:, 2])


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
    out = fit.cloth(-.045, .468, .770) + fit.flaps(.228, .138, 1.005, .212, .010) + fit.seat(SEAT) + fit.girth(.300) + fit.stirrups(STIRRUP, .240, .985)
    # breastplate: under the wings to a medal on the breast, then between the legs to the girth
    b = np.radians([0, 15, 30, 45, 60, 76])
    P, N = fit.cast(np.stack([0 * b, 0 * b + .80, np.linspace(.800, .886, 6)], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))
    P2, N2 = fit.cast([[0, y, z] for y, z in ((.70, .906), (.60, .924), (.52, .940), (.440, .956))], [1, 0, 0])
    out.append(fit.strap(*both(np.vstack([P, P2]), np.vstack([N, N2])), .038, .006, .0020, tag='breast', tol=.0026, on=[fit.skin, fit.top], sym=True))
    f, n = fit.cast([0, .80, .800], [0, 1, 0])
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
def mane(fit, rig):
    from .. import plumes
    from ..fit import Skin
    skin, out = fit.skin, []
    J = rig.jidx
    # neck feathers: two rings that follow the cross-sections of the neck
    at = lambda s: int(np.argmin(np.abs(TRUNK.arc - s)))
    for row, (n, s0, s1, l0, l1, up0, up1) in enumerate(((20, 1.478, 1.528, .122, .134, .030, .034), (22, 1.385, 1.448, .130, .142, .036, .040))):
        f = lambda t: at(s0 + (s1 - s0) * (1 - np.cos(np.radians(t))) / 2)
        for t, L, rows, i in plumes.collar(skin, lambda t: TRUNK.C[f(t)], lambda t: TRUNK.U[f(t)], lambda t: np.array([1.0, 0, 0]), lambda t: -TRUNK.T[f(t)], n,
                                           lambda t: l0 + (l1 - l0) * t / 180, None, None, phase=.5 * row, seed=row):
            lift = up0 + (up1 - up0) * abs(t) / 180
            p = plumes.ring_feather(rows, L, lift, plumes.box((i * 3 + row) % 4), tag='ruff')
            root = rows[1][0][0]
            p.W = skin.weights(np.tile(root, (len(p.V), 1)))
            k = np.clip(((p.V - root) @ unit(rows[1][0][4] - root)) / L, 0, 1) ** 1.5
            zone = 'ManeDynBrisket' if t > 130 else ('ManeDyn' if t < 40 else 'ManeDynSide_R')
            z = np.zeros_like(p.W)
            z[:, J[zone + '_01']], z[:, J[zone + '_02']] = (1 - k) * k * 2, k ** 2
            q = (.42 * k / np.maximum(z.sum(1), 1e-6))[:, None]
            p.W = p.W * (1 - q * z.sum(1, keepdims=True)) + z * q
            middle = abs(t) < 1e-3 or abs(abs(t) - 180) < 1e-3
            out += [p] if middle else fit.pair(p)
    # three pointed feathers behind each brow
    for j, (a, ln, w) in enumerate(((-20, .100, .036), (0, .138, .044), (20, .108, .036))):
        base, d = np.array([.094, 1.072, 1.376]), unit([.40, -.66, .64])
        side = unit(np.cross(d, [.80, .35, .30]))
        d = rot(np.cross(side, d), a) @ d
        side = unit(np.cross(d, [.80, .35, .30]))
        n = np.cross(side, d)
        n = n if n[0] > 0 else -n
        s = np.array([-.10, .30, .68, 1.0])
        C = base + d * (s * ln)[:, None] - n * (.10 * ln * s ** 2)[:, None] + side * (a / 20 * .010)
        p = plumes.leaf(C, np.tile(side, (4, 1)), np.tile(n, (4, 1)), [w * .7, w, w * .72, 0], [.005, .007, .005, 0], plumes.box(4 + j % 2), tag='eartuft')
        p.W = rig.one('Ear_R', len(p.V))
        out += fit.pair(p)
    # tail tuft: a core and six locks that sweep up at the end like a flame
    line = spline_([[0, -.845, .252], [0, -.90, .252], [0, -.965, .270], [0, -1.035, .318], [0, -1.095, .392], [0, -1.125, .470], [0, -1.120, .535]])
    names = ['Tail_07', 'TailDyn_01', 'TailDyn_02', 'TailDyn_03']
    T, L = unit(np.gradient(line, axis=0)), len(line) - 1
    core = tube('mane', np.column_stack([line[(np.array([0, .14, .32, .52, .72]) * L).round().astype(int)], np.array([[.020], [.042], [.054], [.040], [.018]])]), 5, uvbox=(.5, .0, .5, .0), crease=80, tag='tuft')
    core.uv = np.column_stack([np.full(len(core.V), .5 * (plumes.box(6)[0] + plumes.box(6)[2])), plumes.box(6)[1] + .40 * np.clip((core.V[:, 1] + .845) / -.29, 0, 1)])
    out.append(core)
    #        angle around the tail (0 = on top), length, spread, width; left and right are mirrored
    for j, (a, ln, sp, w) in enumerate(((0, .80, 1.0, .056), (62, 1.0, 1.0, .060), (122, .84, 1.15, .058), (180, .70, 1.3, .056))):
        a = np.radians(a)
        r = np.array([.014, .044, .050, .034, .012]) * sp
        s = np.array([.02, .24, .50, .76, 1.0]) * ln
        k = np.clip((s * L).round().astype(int), 0, L)
        U = np.cross(T[k], [1, 0, 0])
        U = U * np.sign(U[:, 2:3] + 1e-9)
        if abs(U[:, 2]).min() < .2:                                  # the line turns upwards: keep one side
            U = np.cross(T[k], [1, 0, 0]) * np.sign(np.cross(T[0], [1, 0, 0])[2])
        o = unit(np.sin(a) * np.array([1.0, 0, 0]) + np.cos(a) * U)
        C = line[k] + o * r[:, None]
        C[-1] += o[-1] * .020 + [0, 0, .012]
        p = plumes.leaf(C, unit(np.cross(T[k], o)), o, [w * .55, w, w * .92, w * .52, 0], [.008, .016, .015, .009, 0], plumes.box(6 + j % 2), tag='tuft')
        out += [p] if j in (0, 3) else [p, p.mirrored(rig.twin)]
        if j not in (0, 3):
            out[-1].uv = p.uv.copy()
    for p in out:
        if p.tag == 'tuft':
            p.W = rig.along(p.V, names, .06, line[-1])
    return out


def spline_(P, n=8):
    from ..shapes import spline
    return spline(np.asarray(P, float), n)


def paint_mane():
    from .. import plumes
    f, k = plumes.stamp_feather, plumes.stamp_lock
    return plumes.atlas([lambda r, i=i: f(r, i) for i in range(4)] + [lambda r, i=i: f(r, 7 + i, root=.34, tip=.60, dark_tip=.16, splits=2) for i in range(2)] + [lambda r, i=i: k(r, i) for i in range(2)])


# ---------------------------------------------------------------- movement
MOVE = dict(
    fold=dict(E=(.505, .505, 1.285), W=(.510, .950, 1.070), hand=(0, -.965, -.26), inner=(.05, -.87, -.49)),
    front_foot=('FrontFoot', 30.0, -10.0), rear_foot=('RearFoot', 40.0, -60.0), front_fast=(52, -46, -75, -80),
    front_call=(50, 58, 58, 50), rear_call=(20, -40, -10, -6), foot_call=108.0,
    toes=[('Talon%d' % (i + 1), np.cross(toe_dir(a), UP)) for i, (a, l) in enumerate(TOES)])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
