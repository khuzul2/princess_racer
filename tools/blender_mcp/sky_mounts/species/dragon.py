"""Sovereign Dragon: crimson, four legs and two bat wings (sheets gate_a_ref_03, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..parts import Part, tube, claw, disc_cap, sphere_patch, lid, lash
from ..rig import Rig
from ..skin import HalfTube, Tube, Front
from ..uvpaint import smoothstep, hash01
from ..motion import about
from .. import batwing
from ..tack import loop, GOLD

ID = 'mount_dragon'
UP = np.array([0, 0, 1.0])

# ---------------------------------------------------------------- the head has axes of its own: f forward, u up, x to the side
HO, HF, HU, HX = np.array([0, 1.185, 1.650]), unit([0, .978, -.208]), unit([0, .208, .978]), np.array([1.0, 0, 0])
HS = 1.17                                                # size of the head


def hp(f, u, x=0.0):
    """Place on the head."""
    f, u, x = np.broadcast_arrays(np.asarray(f, float), np.asarray(u, float), np.asarray(x, float))
    return HO + HS * (f[..., None] * HF + u[..., None] * HU + x[..., None] * HX)


def hd(f, u, x=0.0):
    """Direction in the axes of the head."""
    return unit(f * HF + u * HU + x * HX)


def hq(P):
    """The head's own coordinates (f, u, x) of places."""
    q = (P - HO) / HS
    return q @ HF, q @ HU, np.abs(q[..., 0])


head_ = lambda rows: [[*hp(f, u, x), w * HS, a * HS, b * HS] for f, u, x, w, a, b in rows]
hball = lambda f, u, x, r: Ellipsoid(hp(f, u, x), np.array(r) * HS, np.stack([HX, HF, HU], 1))      # radii: across, forward, up

OPEN = 18.0                                              # the mouth is modelled open and closed afterwards
HINGE = (-.030, -.048)
EYE = hp(.104, .050, .074)
EYE_R = .041
GAZE = unit(.80 * HX + .62 * HF + .02 * HU)


def jawed(f, u, deg=OPEN):
    """Place in the plane of the head after opening the jaw by some degrees."""
    a = np.radians(deg)
    q, w = f - HINGE[0], u - HINGE[1]
    return HINGE[0] + q * np.cos(a) + w * np.sin(a), HINGE[1] - q * np.sin(a) + w * np.cos(a)


# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.50, .80, .115, .12, .13], [0, -.30, .83, .185, .19, .19], [0, -.10, .84, .205, .20, .19], [0, .12, .83, .220, .215, .20], [0, .34, .84, .255, .225, .265],
              [0, .57, .88, .295, .235, .335], [0, .77, .96, .290, .220, .375], [0, .92, 1.08, .235, .200, .325], [0, 1.005, 1.22, .178, .170, .225],
              [0, 1.045, 1.36, .146, .152, .176], [0, 1.075, 1.49, .134, .140, .156], [0, 1.115, 1.60, .124, .122, .130]], cap=(.05, .05))
BREAST = Ellipsoid([0, .925, .86], [.185, .185, .235])
BOSS = Ellipsoid([.195, .735, 1.075], [.115, .155, .110], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
SKULL = Loft(head_([(-.095, .024, 0, .080, .070, .078), (-.025, .030, 0, .104, .090, .084), (.050, .029, 0, .103, .087, .081), (.130, .017, 0, .092, .078, .069),
                    (.205, .004, 0, .081, .068, .058), (.275, -.009, 0, .069, .056, .048), (.322, -.019, 0, .055, .044, .040)]), power=2.7, cap=(.05, .028))
CHEEK = hball(.000, -.040, .070, [.050, .095, .060])
BROW = Loft(head_([(.215, .040, .040, .022, .018, .024), (.160, .068, .060, .034, .028, .034), (.095, .088, .078, .040, .033, .040), (.030, .092, .082, .038, .030, .040), (-.040, .070, .066, .030, .020, .036)]),
            side=(.80, 0, -.60), cap=(.02, .04))
SOCKET = Ellipsoid(EYE + GAZE * .024 - HU * .003, [.055, .042, .037], rot([0, 0, 1], -46))
NOSTRIL = hball(.285, .022, .036, [.021, .036, .021])
HOOK = hball(.330, -.040, 0, [.038, .022, .026])         # upper lip that reaches over the lower one
JAW = Loft(head_([(*jawed(f, u), 0, w, a, b) for f, u, w, a, b in ((-.055, -.090, .080, .038, .056), (.030, -.098, .084, .049, .055), (.120, -.101, .078, .051, .050), (.195, -.101, .069, .049, .046),
                                                                 (.260, -.099, .059, .045, .043), (.300, -.095, .049, .040, .040))]), power=2.6, cap=(.03, .022))
# legs
FLEG = Loft([[.150, .62, .99, .11, .19], [.208, .645, .82, .140, .185], [.250, .622, .635, .112, .135], [.250, .612, .535, .102, .120], [.243, .650, .38, .086, .096], [.235, .692, .25, .069, .076], [.231, .708, .165, .063, .068]], cap=(.08, .03))
ELBOW = Ellipsoid([.242, .522, .645], [.062, .064, .080])
DELTOID = Ellipsoid([.232, .690, .850], [.098, .130, .170], rot([1, 0, 0], 14))
FOREARM = Ellipsoid([.262, .655, .500], [.078, .088, .120], rot([1, 0, 0], -14))
THIGH = Ellipsoid([.222, -.130, .700], [.110, .175, .190], rot([1, 0, 0], 20))
FHAND = Loft([[.231, .700, .155, .063, .066], [.231, .750, .098, .078, .058], [.232, .812, .058, .088, .042]], cap=(.03, .03))
HLEG = Loft([[.115, -.215, .88, .10, .20, .19], [.178, -.165, .735, .138, .215, .195], [.232, -.072, .56, .120, .150, .145], [.234, -.095, .455, .096, .118, .112], [.227, -.225, .345, .073, .088, .084],
             [.224, -.310, .260, .064, .076, .073], [.222, -.306, .165, .062, .068, .065]], cap=(.08, .03))
HFOOT = Loft([[.222, -.294, .140, .062, .064], [.223, -.240, .086, .078, .054], [.224, -.180, .054, .086, .040]], cap=(.03, .03))
FROOT, HROOT = np.array([.232, .785, .055]), np.array([.224, -.208, .052])
FTOES = ((-34, .185), (-10, .225), (14, .220), (40, .178))         # direction (inwards negative) and length from the middle of the foot
HTOES = ((-32, .165), (-9, .205), (14, .200), (38, .162))


def toe_dir(a):
    return rot([0, 0, 1], -a) @ np.array([0, 1.0, 0])


def _toe(root, a, l):
    d = toe_dir(a)
    side = np.cross(d, UP) * a / 40 * .036                                    # outer toes start further apart
    at = lambda k, z: root + side * (1 - .3 * k) + d * l * k + [0, 0, z - root[2]]
    return Loft([[*at(.18, .054), .034, .036], [*at(.42, .062), .035, .036], [*at(.66, .049), .031, .031], [*at(.92, .032), .0275, .0275]], cap=(.02, .022)), at(.92, .032), d


FTOE, HTOE = [_toe(FROOT, a, l) for a, l in FTOES], [_toe(HROOT, a, l) for a, l in HTOES]
TAILP = np.array([[0, -.40, .84, .140], [0, -.58, .800, .118], [0, -.78, .705, .098], [0, -1.00, .590, .080], [0, -1.24, .480, .064], [0, -1.48, .405, .050], [0, -1.70, .385, .038], [0, -1.90, .405, .026], [0, -2.05, .448, .014]])
TAIL = Loft(TAILP, cap=(.05, .012))

WING = batwing.BatWing([.27, .74, 1.16], 15, S=(0, 0), E=(.64, -.28), W=(1.25, .10), digits=[(8, 1.30, -10), (32, 1.25, -9), (55, 1.12, -7), (78, 1.00, -5)],
                       arm=[(-.12, .070, .085, .070, .070), (.10, .060, .075, .058, .060), (.33, .055, .066, .052, .054), (.62, .050, .060, .047, .048), (.90, .050, .064, .046, .047), (1.12, .046, .056, .042, .043),
                            (1.45, .041, .047, .036, .037), (1.78, .038, .041, .033, .034), (1.97, .043, .043, .036, .036)],
                       edge=[(.20, -.22), (.33, -.40), (.48, -.58), (.78, -.76), (.90, -.72), (1.10, -.70), (1.28, -.76)], ribs=5)
# the shoulder runs on into the arm of the wing
STUMP = Loft([[*WING.at(-.12, .012, -.034), .125, .092, .100], [*WING.at(-.03, .004, -.008), .100, .076, .080], [*WING.at(.030, -.014, .000), .079, .063, .064], [*WING.at(.066, -.030, .001), .064, .050, .051]],
             side=(0, -1, 0), cap=(.02, .014))


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .08).add(STUMP, .06)
    s.add(FLEG, .08).add(DELTOID, .06).add(ELBOW, .05).add(FOREARM, .06).add(FHAND, .03)
    for t, _, _ in FTOE:
        s.add(t, .013)
    s.add(HLEG, .07).add(THIGH, .06).add(HFOOT, .03)
    for t, _, _ in HTOE:
        s.add(t, .013)
    s.add(TAIL, .07)
    s.add(SKULL, .045).add(CHEEK, .040).add(NOSTRIL, .024).add(HOOK, .022).add(BROW, .050)
    s.cut(SOCKET, .012)
    s.add(JAW, .012)
    return s


def detail(P):
    """Finer triangles around the eyes, along the mouth and in the toes."""
    f, u, x = hq(P)
    far = lambda f0, f1, u0, u1, k: np.linalg.norm(np.stack([x * k, np.maximum(np.maximum(f - f1, f0 - f), 0), np.maximum(np.maximum(u - u1, u0 - u), 0)], 1), axis=1)
    jaw = .032 + np.maximum(far(.02, .36, -.24, .0, .4) - .03, 0) * .7
    head = .040 + np.maximum(far(-.12, .36, -.24, .15, .6) - .05, 0) * .7
    e = .0155 + np.maximum(np.linalg.norm(P - EYE, axis=1) - .050, 0) * .32
    n = .022 + np.maximum(np.linalg.norm(P - hp(.298, .012, .035), axis=1) - .038, 0) * .45
    t = .0295 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.minimum(np.abs(P[:, 1] - .83), np.abs(P[:, 1] + .165)) - .10, 0) * .5      # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    return np.min([head, jaw, e, n, t, w], 0)


MESH = dict(h0=.012, chord=.0078, lo=.0165, hi=.125, iters=7, pins=[[0, -2.062, .452]] + [p + d * .019 for t in (FTOE, HTOE) for _, p, d in t])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.22, .88], [0, -.05, .89], [0, .14, .90], [0, .35, .92], [0, .56, .97], [0, .77, 1.05], [0, .89, 1.14], [0, .975, 1.25], [0, 1.025, 1.37], [0, 1.055, 1.49], hp(-.080, -.040)], hp(.20, -.02))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.32, 1.10], (0, 0, 1), socket=True)
    r.bone('ChamfronSocket', 'Head', hp(.10, .115), (0, 0, 1), socket=True)
    r.pair('ReinBit', 'Head', BIT, (0, 0, 1), socket=True)
    r.bone('Jaw', 'Head', hp(*HINGE), hd(1, -.10))
    r.pair('Ear', 'Head', hp(-.085, .010, .095), hd(-.80, .35, .62), z=(0, .6, .8))
    for n in ('Eye', 'EyelidUpper', 'EyelidLower'):
        r.pair(n, 'Head', EYE, GAZE, z=UP)
    r.pair('Scapula', 'Chest', [.17, .57, 1.08], (.1, .15, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.200, .650, .93], [.243, .592, .590], [.229, .690, .240], [.226, .712, .130]], [.227, .775, .055], pair=True)
    r.pair('FrontFoot', 'FrontPastern', [.227, .765, .050])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3)):
        d = FTOE[k][2]
        r.pair('FrontToe' + n, 'FrontFoot', FTOE[k][1] - d * .085 + [0, 0, .012], d, x=np.cross(d, UP))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.165, -.185, .80], [.232, -.045, .505], [.219, -.305, .258], [.218, -.298, .125]], [.220, -.235, .055], pair=True)
    r.pair('RearFoot', 'RearPastern', [.220, -.225, .050])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3)):
        d = HTOE[k][2]
        r.pair('RearToe' + n, 'RearFoot', HTOE[k][1] - d * .080 + [0, 0, .012], d, x=np.cross(d, UP))
    T = [[0, -.42, .835], [0, -.60, .792], [0, -.80, .695], [0, -1.02, .580], [0, -1.25, .476], [0, -1.48, .405], [0, -1.68, .386], [0, -1.84, .397]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(8)], 'Pelvis', T, [0, -1.96, .42])
    r.chain(['TailDyn_01', 'TailDyn_02'], 'Tail_08', [[0, -1.96, .420], [0, -2.06, .452]], [0, -2.18, .50])
    WING.add_bones(r)
    return r.finish()


def zones():
    leg = lambda k: [k + '%s_R' % n for n in ('Thigh', 'Shin')]
    toe = lambda k, i: [k + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[i]]
    return [
        Tube('stump', [STUMP], ['Chest'], soft=.035, width=.44, seam=180, bias=-.004),
        HalfTube('trunk', [TRUNK, BREAST, BOSS], ['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest'] + ['Neck_0%d' % i for i in range(1, 6)], soft=.030, joint=.5, width=.72),
        HalfTube('head', [SKULL, CHEEK, BROW, NOSTRIL, HOOK], ['Head'], soft=.030, width=.30, size=1.75),
        Front('nose', [SKULL, NOSTRIL, HOOK], ['Head'], soft=.030, origin=hp(.322, 0), axis=HF, up=HU, size=1.75),
        HalfTube('jaw', [JAW], ['Jaw'], soft=.010, width=.22, size=1.45),
        Front('chin', [JAW], ['Jaw'], soft=.010, origin=hp(*jawed(.303, -.092)), axis=hd(np.cos(np.radians(OPEN)), -np.sin(np.radians(OPEN))), up=hd(np.sin(np.radians(OPEN)), np.cos(np.radians(OPEN))), size=1.45),
        Tube('fleg', [FLEG, ELBOW, DELTOID, FOREARM], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R', 'FrontFetlock_R'], soft=.045, joint=.45, width=.56, seam=-90),
        Tube('fhand', [FHAND], ['FrontPastern_R', 'FrontFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('ftoe%d' % i, [FTOE[i][0]], toe('Front', i), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG, THIGH], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.56, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('htoe%d' % i, [HTOE[i][0]], toe('Rear', i), soft=.012, width=.17, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.26),
    ]


def special(V, W, g, rig):
    """The root of the wing follows the arm; only what lies below the gap of the mouth follows the jaw."""
    k = (smoothstep(-.05, .11, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    f, u, _ = hq(V)
    q, w = f - HINGE[0], u - HINGE[1]
    a = np.degrees(np.arctan2(w, q))
    k = smoothstep(-5, -13, a) * smoothstep(.060, .010, JAW.dist(V)) * smoothstep(-.070, .035, f) * smoothstep(.015, .05, np.hypot(q, w))
    j = rig.jidx['Jaw']
    W[:, rig.jidx['Head']] += W[:, j]
    W[:, j] = 0
    W = W * (1 - k[:, None])
    W[:, j] = k
    return W


def close(V, N, W, rig):
    """Turn the jaw from the modelled open mouth to the closed one."""
    k = W[:, rig.jidx['Jaw']]
    c = hp(*HINGE)
    R = about([1.0, 0, 0], k * OPEN)
    P = c + np.einsum('vij,vj->vi', R, V - c)
    return P, unit(np.einsum('vij,vj->vi', R, N))


# ---------------------------------------------------------------- hard parts
#           texture of the hard parts: columns for horns, plates and claws; along the piece from the root (top) to the tip (bottom)
HORN_BOX, PLATE_BOX, CLAW_BOX = (.52, .02, .74, .98), (.76, .02, .86, .98), (.88, .02, .98, .98)


def spike(root, d, length, r, back=(0, 0, 1), curve=.25, flat=1.0, segs=4, rings=2, box=PLATE_BOX, mat='accents', tag='spike'):
    """A pointed cone, bent towards `back`, that starts inside the skin."""
    p = claw(mat, root, d, length, r, curve, back, segs, rings, box, flat, tag)
    return open_base(p, root)


def open_base(p, c):
    """Without the triangles of the hidden root."""
    k = (np.linalg.norm(p.V - np.asarray(c, float), axis=1) < 1e-6)
    f = ~k[p.F].any(1)
    use, inv = np.unique(p.F[f], return_inverse=True)
    return Part(p.mat, p.V[use], inv.reshape(-1, 3), uv=p.uv[use], crease=p.crease, tag=p.tag)


HORN = head_([(-.018, .070, .060, .044, .044, .044), (-.062, .122, .078, .042, .042, .042), (-.122, .168, .100, .037, .037, .037), (-.192, .206, .116, .030, .030, .030), (-.256, .252, .120, .0215, .0215, .0215),
              (-.302, .308, .112, .0125, .0125, .0125), (-.326, .372, .096, 0, 0, 0)])
HORN2 = head_([(-.050, .022, .086, .028, .028, .028), (-.112, .046, .114, .025, .025, .025), (-.180, .062, .134, .017, .017, .017), (-.240, .092, .138, 0, 0, 0)])
_skin = {}


def on_skin(p):
    """Nearest place on the body and the way out of it."""
    if 's' not in _skin:
        _skin['s'] = body()
    p = _skin['s'].project(np.atleast_2d(p))
    return p[0], _skin['s'].normal(p)[0]


def horns():
    out = [open_base(tube('accents', HORN, 6, uvbox=HORN_BOX, crease=70, tag='horn'), HORN[0][:3]), open_base(tube('accents', HORN2, 5, uvbox=HORN_BOX, crease=70, tag='horn2'), HORN2[0][:3])]
    # plates over the brow, each one reaches over the next
    for f, u, x, l, r in ((.168, .090, .062, .094, .023), (.105, .122, .084, .104, .027), (.042, .128, .092, .096, .026)):
        c, n = on_skin(hp(f, u, x))
        d = hd(-1, .10, .16)
        d = unit(d - n * (d @ n))
        out.append(spike(c - n * .006, unit(d + n * .16), l * HS, r * HS, n, .06, 1.35, 4, 2, PLATE_BOX, tag='plate'))
    # nose horn, spikes at the cheek and under the chin
    out.append(spike(hp(.296, .020, 0), hd(.36, 1), .074 * HS, .021 * HS, -HF, .35, .8, 5, 2, HORN_BOX, tag='nosehorn'))
    for f, u, x, l, r, d in ((-.035, -.022, .098, .105, .024, (-1, .18, .52)), (-.030, -.068, .094, .092, .022, (-1, -.12, .50)), (-.012, -.108, .080, .072, .019, (-1, -.42, .42))):
        out.append(spike(hp(f, u, x), hd(*d), l * HS, r * HS, HU, .12, .75, 4, 2, PLATE_BOX, tag='cheek'))
    out.append(spike(hp(.262, -.122, 0), hd(-.42, -1), .062 * HS, .020 * HS, -HF, .30, .9, 4, 2, PLATE_BOX, tag='chin'))
    return out


def teeth():
    """Two fangs reach over the lower lip, the other teeth show when the mouth opens."""
    out = []
    for f, x, l, r in ((.318, .036, .034, .0085), (.262, .0625, .030, .0085), (.225, .058, .024, .0075), (.185, .062, .026, .0080), (.140, .066, .022, .0075)):
        out.append(spike(hp(f, -.043, x), hd(-.10, -1, .04), (l + .010) * HS, r * HS, -HF, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', 'tooth_up'))
    for f, x, l, r in ((.288, .032, .030, .0080), (.240, .044, .024, .0072), (.200, .051, .026, .0078), (.155, .057, .022, .0070)):
        out.append(spike(hp(f, -.062, x), hd(.02, 1, .06), (l + .010) * HS, r * HS, -HF, .12, 1.0, 4, 1, (0, 0, 1, 1), 'teeth', 'tooth_low'))
    return out


def tongue():
    rows = head_([(.010, -.070, 0, .036, .010, .010), (.100, -.066, 0, .036, .010, .010), (.190, -.062, 0, .030, .009, .009), (.255, -.060, 0, .020, .007, .007), (.290, -.056, 0, 0, 0, 0)])
    return open_base(tube('oral', rows, 6, crease=70, tag='tongue'), rows[0][:3])


def eyes():
    out = []
    V, F, s, w = sphere_patch(EYE, EYE_R - .002, GAZE, UP, 76, 58, 4, 2)
    out.append(Part('eye_sclera', V, F, crease=90, tag='sclera'))
    V, F, q = disc_cap(EYE, EYE_R + .0010, unit(GAZE + [-.13, .08, 0]), UP, 74, 2, 12)
    p = Part('eye_iris', V, F, crease=90, tag='iris')
    p.uv = np.stack([.25 + q[:, 0] * .245, .5 - q[:, 1] * .441], 1)
    out.append(p)
    out.append(lid('body', EYE, EYE_R, GAZE, UP, UP_EDGE, 92, 82, 6, 2, .0058, tag='lid_up'))
    out.append(lid('body', EYE, EYE_R, GAZE, UP, LOW_EDGE, -90, 82, 6, 2, .0050, tag='lid_low'))
    out.append(lash(EYE, EYE_R + .0058, GAZE, UP, UP_EDGE, 76, 6, 8, .0022, wing=9))
    return out


UP_EDGE = lambda a: 10 + .30 * a - .0012 * a * a         # angry: low at the snout, higher outside
LOW_EDGE = lambda a: -36 + .06 * a + .0032 * a * a


def claws():
    out = []
    for pre, T in (('f', FTOE), ('h', HTOE)):
        for i, (_, p, d) in enumerate(T):
            out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), .088 if pre == 'f' else .078, .0195, (0, 0, -1), .52, .92, 5, 3, CLAW_BOX, tag='%sclaw%d' % (pre, i)))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.15, .030), tips=(.095, .0135))):
        out.append(spike(p, d, l, r, back, .30, 1.0, 5 if l > .12 else 4, 3 if l > .12 else 2, CLAW_BOX, tag='w:' + bone))
    # spikes behind the elbow and on the hock
    for p, d, l, bone in (([.262, .490, .700], (.25, -1, .30), .105, 'FrontThigh_R'), ([.262, .505, .615], (.25, -1, -.05), .085, 'FrontShin_R'), ([.236, -.350, .315], (.15, -1, .25), .085, 'RearShin_R')):
        out.append(spike(p, unit(d), l, .021, (0, 0, 1), .22, .65, 4, 2, PLATE_BOX, tag='w:' + bone))
    return out


def solids():
    return horns() + teeth() + [tongue()] + eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):
        return t[2:]
    if t[1:5] == 'claw':
        return ('Front' if t[0] == 'f' else 'Rear') + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[int(t[-1])]
    return {'tooth_low': 'Jaw', 'chin': 'Jaw', 'tongue': 'Jaw', 'sclera': 'Eye_R', 'iris': 'Eye_R', 'lash': 'EyelidUpper_R', 'lid_up': 'EyelidUpper_R', 'lid_low': 'EyelidLower_R'}.get(t, 'Head')


ANCHOR = np.array([0, .240, 1.150])
STIRRUP = np.array([.360, .216, .722])
BIT = hp(.075, -.050, .125)
LIDS = ((0, 0, 0, 0), (0, 0, 0, 0))
LID_TONE = ((190, 170, 168), (200, 180, 176))


def tack(fit):
    return []


def crest(rig):
    """Spikes from the nape to the tip of the tail; the saddle's place stays free."""
    out = []

    def place(line, arc):
        i = np.interp(arc, line.arc, np.arange(len(line.arc)))
        at = lambda A: np.array([np.interp(i, np.arange(len(A)), A[:, k]) for k in range(A.shape[1])])
        u, r = unit(at(line.U)), at(line.rad)
        return at(line.C), unit(at(line.T)), *((u, r[1]) if u[2] > 0 or u[1] < -.5 else (-u, r[2]))
    y_arc = lambda line, y: float(np.interp(y, line.C[:, 1], line.arc)) if line.C[-1, 1] > line.C[0, 1] else float(np.interp(-y, -line.C[:, 1], line.arc))
    neck = [(TRUNK, a, h, 1) for a, h in zip(np.linspace(TRUNK.arc[-1] - .03, TRUNK.arc[-1] - .70, 7), (.085, .100, .112, .118, .112, .098, .078))]
    back = [(TRUNK, y_arc(TRUNK, y), h, 1) for y, h in ((-.16, .060), (-.27, .082), (-.38, .098))]
    tail = [(TAIL, a, h, -1) for a, h in zip(np.linspace(.10, TAIL.arc[-1] - .20, 11), (.108, .112, .110, .104, .096, .088, .080, .074, .070, .070, .074))]
    for line, arc, h, sg in neck + back + tail:
        c, t, u, r = place(line, arc)
        t = t * sg
        out.append(spike(c + u * (r - .016), unit(u * .80 - t * .60), h + .016, .016 + .17 * h, -t, .24, .34, 4, 2, (.02, .02, .22, .98), 'mane', 'crest'))
    return out


def mane(fit, rig):
    out = []
    names = ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01', 'TailDyn_02']
    for p in crest(rig):
        c = p.V[np.argsort(p.uv[:, 1])[:4]].mean(0)
        p.W = np.tile(fit.skin.weights(c[None]), (len(p.V), 1))
        out.append(p)
    # flame at the end of the tail
    base, d = np.array([0, -1.97, .425]), unit([0, -.90, .42])
    for k, (a, l, w, s0) in enumerate(((0, .32, .076, .02), (30, .23, .066, -.03), (-32, .20, .060, -.03), (50, .15, .054, -.11), (-54, .13, .048, -.11))):
        e = rot([1, 0, 0], a) @ d
        p = spike(base + d * s0, e, l, w * .5, np.cross([1.0, 0, 0], e) * (1 if a >= 0 else -1), .16, .32, 4, 2, (.02, .02, .22, .98), 'mane', 'flame')
        p.W = rig.along(p.V, names, .06, [0, -2.18, .50])
        out.append(p)
    p = fin()
    p.W = rig.one('Ear_R', len(p.V))
    return out + fit.pair(p)


def fin():
    """Fin behind the cheek: skin between three spines, thick at the root and thin at the edge."""
    o = hp(-.055, .008, .092)
    n = hd(.45, .12, .88)
    side = lambda a, l: o + HS * l * unit(np.cos(np.radians(a)) * unit(hd(-1, 0, .52) - n * (hd(-1, 0, .52) @ n)) + np.sin(np.radians(a)) * unit(HU - n * (HU @ n)))
    rim = [side(80, .042), side(52, .205), side(33, .118), side(13, .225), side(-8, .118), side(-30, .172), side(-72, .042)]
    V = np.array(rim + [side(8, .070) + n * .013, side(8, .070) - n * .013])
    F = [[7, i, i + 1] for i in range(6)] + [[8, i + 1, i] for i in range(6)] + [[7, 6, 0], [8, 0, 6]]
    a = np.radians([80, 52, 33, 13, -8, -30, -72, 8, 8])
    l = np.array([.042, .205, .118, .225, .118, .172, .042, .070, .070])
    uv = np.stack([.62 + (np.sin(a) * l) * 1.25, .03 + .94 * np.clip(np.cos(a) * l / .235, 0, 1)], 1)
    from ..parts import outward
    return outward(Part('mane', V, np.array(F), uv=uv, crease=80, tag='fin'))


def motions(rig):
    return {}
