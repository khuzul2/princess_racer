"""Sovereign Dragon: crimson, four legs and two bat wings (sheets gate_a_ref_03, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..uvpaint import smoothstep
from .. import batwing, scales, drake
from ..drake import spike, PLATE_BOX, HORN_BOX, CLAW_BOX, FIN_BOX, SPIKE_BOX

ID = 'mount_dragon'
UP = np.array([0, 0, 1.0])

HEAD = drake.Head([0, 1.185, 1.650])
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.50, .80, .115, .12, .13], [0, -.30, .83, .185, .19, .19], [0, -.10, .84, .205, .20, .19], [0, .12, .83, .220, .215, .20], [0, .34, .84, .255, .225, .265],
              [0, .57, .88, .295, .235, .335], [0, .77, .96, .290, .220, .375], [0, .92, 1.08, .235, .200, .325], [0, 1.005, 1.22, .178, .170, .225],
              [0, 1.045, 1.36, .146, .152, .176], [0, 1.075, 1.49, .134, .140, .156], [0, 1.115, 1.60, .124, .122, .130]], cap=(.05, .05))
BREAST = Ellipsoid([0, .925, .86], [.185, .185, .235])
BOSS = Ellipsoid([.190, .740, 1.070], [.112, .150, .106], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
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
                       arm=[(-.026, .034, .038, .048, .034), (.10, .060, .075, .058, .046), (.33, .055, .066, .052, .054), (.62, .050, .060, .047, .048), (.90, .050, .064, .046, .047), (1.12, .046, .056, .042, .043),
                            (1.45, .041, .047, .036, .037), (1.78, .038, .041, .033, .034), (1.97, .043, .043, .036, .036)],
                       edge=[(.20, -.22), (.33, -.40), (.48, -.58), (.78, -.76), (.90, -.72), (1.10, -.70), (1.28, -.76)], ribs=5)
# the shoulder runs on into the arm of the wing
STUMP = Loft([[*WING.at(-.12, .024, -.034), .113, .092, .100], [*WING.at(-.03, .020, -.008), .081, .074, .072], [*WING.at(.030, -.003, .000), .068, .060, .050], [*WING.at(.062, -.019, .001), .053, .046, .038]],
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
    HEAD.add(s)
    return s


def detail(P):
    """Finer triangles in the head and in the toes."""
    t = .0295 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.minimum(np.abs(P[:, 1] - .83), np.abs(P[:, 1] + .165)) - .10, 0) * .5      # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    return 1.03 * np.min([HEAD.detail(P), t, w], 0)


MESH = dict(h0=.012, chord=.0096, lo=.0165, hi=.125, iters=7, pins=[[0, -2.062, .452]] + [p + d * .019 for t in (FTOE, HTOE) for _, p, d in t])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.22, .88], [0, -.05, .89], [0, .14, .90], [0, .35, .92], [0, .56, .97], [0, .77, 1.05], [0, .89, 1.14], [0, .975, 1.25], [0, 1.025, 1.37], [0, 1.055, 1.49], hp(-.080, -.062)], hp(.20, -.02))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.32, 1.10], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.17, .57, 1.08], (.1, .15, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.200, .650, .93], [.243, .650, .585], [.229, .690, .240], [.226, .712, .130]], [.227, .775, .055], pair=True)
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
        *HEAD.zones(),
        Tube('fleg', [FLEG, ELBOW, DELTOID, FOREARM], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R', 'FrontFetlock_R'], soft=.045, joint=.45, width=.56, seam=-90),
        Tube('fhand', [FHAND], ['FrontPastern_R', 'FrontFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('ftoe%d' % i, [FTOE[i][0]], toe('Front', i), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG, THIGH], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.56, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('htoe%d' % i, [HTOE[i][0]], toe('Rear', i), soft=.012, width=.17, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.26),
    ]


def special(V, W, g, rig):
    """The root of the wing follows the arm, the front of the thigh stays with the flank; only what lies below the gap of the mouth follows the jaw."""
    k = (smoothstep(-.05, .11, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    k = W[:, rig.jidx['RearThigh_R']] * smoothstep(*FLANK[0], V[:, 1]) * smoothstep(*FLANK[1], V[:, 2]) * FLANK[2]
    W[:, rig.jidx['RearThigh_R']] -= k
    W[:, rig.jidx['Spine_01']] += .6 * k
    W[:, rig.jidx['Pelvis']] += .4 * k
    return HEAD.jaw_weights(V, W, rig)


FLANK = (-.30, .12), (.36, .70), .70                       # from where to where along the body and in height, and how much
close = HEAD.close


# ---------------------------------------------------------------- hard parts
_skin = {}


def on_skin(p):
    """Nearest place on the body and the way out of it."""
    if 's' not in _skin:
        _skin['s'] = body()
    p = _skin['s'].project(np.atleast_2d(p))
    return p[0], _skin['s'].normal(p)[0]


def claws():
    out = []
    for pre, T in (('f', FTOE), ('h', HTOE)):
        for i, (_, p, d) in enumerate(T):
            out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), .088 if pre == 'f' else .078, .0195, (0, 0, -1), .52, .92, 5 if pre == 'f' else 4, 3 if pre == 'f' else 2, CLAW_BOX, tag='%sclaw%d' % (pre, i)))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.15, .030), tips=(.095, .0135))):
        out.append(spike(p, d, l, r, back, .30, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    # spikes behind the elbow and on the hock
    for p, d, l, bone in (([.262, .500, .628], (.25, -1, .22), .105, 'FrontShin_R'), ([.258, .520, .540], (.25, -1, -.05), .070, 'FrontShin_R'), ([.236, -.350, .315], (.15, -1, .25), .085, 'RearShin_R')):
        out.append(spike(p, unit(d), l, .021, (0, 0, 1), .22, .65, 4, 2, PLATE_BOX, tag='w:' + bone))
    return out


def solids():
    return HEAD.horns(on_skin) + HEAD.teeth() + [HEAD.tongue()] + HEAD.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):
        return t[2:]
    if t[1:5] == 'claw':
        return ('Front' if t[0] == 'f' else 'Rear') + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
LIDS = ((0, 0, 0, 0), (0, 0, 0, 0))
LID_TONE = ((150, 128, 130), (150, 128, 130))
SPLIT = -.45                                              # the plates of belly and tail meet here
_arc = lambda line, y: float(np.interp(y, line.C[:, 1], line.arc)) if line.C[-1, 1] > line.C[0, 1] else float(np.interp(-y, -line.C[:, 1], line.arc))
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 50), (_T - 1.25, 56), (_T - .80, 47), (_T - .40, 46), (_T, 52)), step=((0, .062), (_T - .95, .076), (_T - .60, .074), (_T - .10, .050), (_T, .046)),
                     vee=((0, .016), (_T - 1.0, .022), (_T - .70, .046), (_T - .30, .036), (_T, .018)), zero=_arc(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 50), (.5, 50), (_L - .25, 44), (_L, 30)), step=((0, .060), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=_arc(TAIL, SPLIT), down=1)


def zone(P):
    """Colour weights (cream, muzzle, feet, dark red of the back) of the scales."""
    W = np.zeros((len(P), 4))
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    a, b, _, R, arc, _ = TAIL.local(P)
    top = np.where(P[:, 1] < SPLIT, np.degrees(np.arctan2(np.abs(a) / R[:, 0], -b / np.where(b >= 0, R[:, 1], R[:, 2]))), top)       # this line has its `up` below
    leg = np.min([k.dist(P) for k in (FLEG, HLEG)], 0) - np.minimum(TRUNK.dist(P), TAIL.dist(P))
    W[:, 3] = .85 * smoothstep(52, 14, top) * smoothstep(-.02, .03, leg)
    f, u, x = hq(P)
    crown = smoothstep(.045, .085, u) * smoothstep(-.16, -.06, f)
    W[:, 3] = np.maximum(W[:, 3] * (1 - smoothstep(1.50, 1.58, P[:, 2])), .55 * crown)
    W[:, 2] = smoothstep(.165, .080, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    k = HEAD.chin(P) * (P[:, 1] > 1.02)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (FLEG, 1, (0, 0, 0)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0)), (STUMP, 1, (0, -.45, 0))], hp(.40, -.02), hp(.10, 0), (.17, .30))


def paint_body(c, shape, half):
    P, N = c.P, c.N
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    D = lambda *k: c.coarse(lambda Q, _: np.min([s.dist(Q) for s in k], 0))
    d_leg, d_trunk = D(FLEG, DELTOID, FHAND, HLEG, THIGH, HFOOT), np.minimum(D(TRUNK, BREAST), D(TAIL))
    d_toe, d_hand = D(*[t[0] for t in FTOE + HTOE]), D(FHAND, HFOOT)
    open_ = c.occlusion(shape, lo=.72)
    c.ilm[:, 2] = .45
    c.mask[:] = c.coarse(lambda Q, _: zone(Q))
    pale = c.coarse(lambda Q, _: HEAD.chin(Q))
    c.tone[:] = .86

    # --- scales: large on neck, shoulders and thighs, small on the face and towards feet and tail
    def spacing(Q):
        f, u, h = hq(Q)
        s = np.full(len(Q), .044)
        s = np.where(Q[:, 1] < SPLIT, np.interp(-Q[:, 1], [.45, 1.0, 2.0], [.044, .034, .018]), s)
        s = np.minimum(s, .0175 + .055 * np.maximum(Q[:, 2] - .16, 0) + 9 * (np.abs(Q[:, 0]) < .09))
        s = np.minimum(s, .026 + .20 * np.maximum(STUMP.dist(Q), 0))
        head = np.linalg.norm(Q - hp(.10, 0), axis=1)
        s = np.minimum(s, .0150 + .110 * np.maximum(head - .15, 0))
        return np.where((f > .16) & (head < .3), .0125, s)

    def keep(R, M):
        return ~HEAD.no_scales(R) & (np.min([t[0].dist(R) for t in FTOE + HTOE], 0) > .004)

    def bold(R):
        f, u, h = hq(R)
        head = np.linalg.norm(R - hp(.10, 0), axis=1)
        b = np.where(head < .22, .62, 1.0) * np.where((f > .17) & (head < .3), .55, 1)
        return b * np.where(HEAD.chin(R) > .5, .75, 1)
    scales.lay(c, half, spacing, flow, keep, zone, bold=bold)

    # --- belly plates from the throat to the end of the tail
    side = d_trunk - d_leg < .014
    low = c.coarse(lambda Q, _: hq(Q)[1]) < -.03
    scales.belly(c, BELLY, (y > SPLIT) & side & low & (pale < .5))
    scales.belly(c, UNDER, (y <= SPLIT) & side)

    # --- soft hollows, light on the ridges
    c.draw(smoothstep(.95, .25, open_) * .60, (.60, .46, .48))
    ridge = c.ridges(shape)
    c.tone *= 1 + (.075 * smoothstep(.25, .75, ridge) - .02)[:, None]

    # --- feet: plates across the toes, dark between them
    at = np.flatnonzero((d_toe < .012) & (z < .13))
    dist = np.array([t_.dist(P[at]) for t_, _, _ in FTOE + HTOE])
    for n, (t_, _, _) in enumerate(FTOE + HTOE):
        i = at[(dist.argmin(0) == n)]
        ta, tb, _, tR, tarc, _ = t_.local(P[i])
        g = np.degrees(np.arctan2(ta / tR[:, 0], tb / tR[:, 1]))
        pl, top = np.mod(tarc / .026, 1), np.abs(g) < 72
        k = np.zeros(len(P))
        k[i] = np.where(top, np.maximum(smoothstep(.12, .03, pl), smoothstep(7, 2, np.abs(np.abs(g) - 72)) * .6), 0) * .55
        c.draw(k, scales.DARK)
        c.tone[i] *= 1 + np.where(top, .09 * smoothstep(.15, .5, pl) - .05 * smoothstep(.6, 1, pl), 0)[:, None]
    foot = np.minimum(d_toe, d_hand) < .02
    c.draw(np.where(foot & (z < .12), smoothstep(.85, .30, open_), 0) * .55, (.50, .38, .40))

    HEAD.paint(c, shape)
    c.tone[:] = np.clip(c.tone, 0, 1)


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res)


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX, FIN_BOX, HEAD.fin_[2])


def paint_wings():
    return WING.paint(dict(top=dict(warm=.38, glow=.70), low=dict(warm=.98, glow=.85)))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .240, 1.150])
STIRRUP = np.array([.360, .216, .722])


# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
STRAP = ((.452, .985), (.56, .988), (.68, .992), (.80, .987)), (62, 46, 31, 16, 0), (.968, .930, .880, .835, .800)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.293, 1.110), .790, style=dict(pad=20), columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(.190)
    t.stirrups(STIRRUP, .245)
    t.billet(.340, .280)
    # breastplate: from the pad below the wings to a medal on the breast
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .84, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), .0235, look='edged', rows=12, thick=.0055, scale=.36, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .11), (.0185, .0170, .004)))
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0050, look='gem')
    names = HEAD.bridle(t, fit)
    return t.parts({k: 'breast' for k in ('breast', 'medal')} | names)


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
        out.append(spike(c + u * (r - .016), unit(u * .80 - t * .60), h + .016, .016 + .17 * h, -t, .24, .34, 4, 2, SPIKE_BOX, 'mane', 'crest'))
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
        p = spike(base + d * s0, e, l, w * .5, np.cross([1.0, 0, 0], e) * (1 if a >= 0 else -1), .16, .32, 4, 2, SPIKE_BOX, 'mane', 'flame')
        p.W = rig.along(p.V, names, .06, [0, -2.18, .50])
        out.append(p)
    p = HEAD.fin()
    p.W = rig.one('Ear_R', len(p.V))
    return out + fit.pair(p)


# ---------------------------------------------------------------- movement
MOVE = dict(
    # resting wings (sheet 07): elbow high, wrist low ahead of the hind leg, fingers fanned up and back; the rider's place stays free
    fold=dict(E=(0.53, 0.182, 1.49), W=(0.6, 0.082, 0.78), hand=(-.09, -.80, .58), digits=[(-.12, -.94, .31), (-.10, -.86, .50), (-.07, -.74, .66), (-.05, -.60, .80)],
              arm_n=(0.9, 0.44, 0.04), fore_n=(.98, .1, 0), hand_n=(.99, 0, 0), digit_n=(.99, 0, 0), sag=-3.5, gather=(.32, .36)),
    # in the dive the fingers close to an arrow beside the princess
    stoop=dict(E=(0.73, 0.25, 1.35), W=(0.78, 0.95, 1.43), hand=(-.02, -.985, .17), digits=[(-.02, -.96, .27), (-.04, -.985, .13), (-.06, -.998, -.01), (-.08, -.99, -.13)],
               arm_n=(0.53, 0.69, 0.49), fore_n=(-.45, .10, .89), hand_n=(-.62, .12, .77), digit_n=(-.62, .12, .77), sag=-4.0, gather=(.40, .50)),
    beat=dict(up=(40, 8, -30, -18, 14, 36), back=(2, -4, -10, 4, 10, 8), twist=(-2, -12, -6, 8, 14, 6), elbow=(4, 0, 6, 38, 50, 22), wrist=(4, 0, 10, 56, 74, 30), close=(0, -.05, .05, .50, .74, .25),
              bend=(4, 6, 0, -8, -6, 2), hand=(16, 10, -8, -14, -14, 2), flex=(2, 24, 12, -12, -16, -6), slot=(0,) * 6, wash=(-4, 8, 5, -4, -8, -6)),
    height=1.34, fast_height=1.24, heave=.055, pivot=(0, .25, .95),
    wind=.12, neck=tuple('Neck_0%d' % i for i in range(1, 6)), neck_slow=(-9, -7, -4, 0, 4), neck_fast=(-20, -15, -9, -1, 9), neck_call=(3, 3, 2, 0, -2),
    tail=tuple('Tail_%02d' % (i + 1) for i in range(8)), tail_slow=(-26, -26, -22, -17, -10, -3, 4, 9), tail_fast=(-13, -13, -11, -8, -5, -2, 1, 3), tail_wave=(8, 13),
    # forelegs folded against the breast, hind legs trail
    front_slow=(-22, 50, 10, -12), front_fast=(-26, 54, 8, -16), front_call=(48, 60, 62, 58), front_foot=('FrontFoot', 12.0, -18.0), foot_call=100.0,
    rear_slow=(8, -58, -28, -20), rear_fast=(-40, -90, -88, -90), rear_call=(20, -42, -12, -6), rear_foot=('RearFoot', 35.0, -60.0), curl=(32, 40),
    toes=[(p + 'Toe' + n, np.cross(toe_dir(T[k][0]), UP)) for p, T in (('Front', FTOES), ('Rear', HTOES)) for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3))])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
