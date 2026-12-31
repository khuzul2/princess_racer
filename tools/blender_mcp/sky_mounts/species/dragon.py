"""Sovereign Dragon: crimson, four legs and two bat wings (sheets gate_a_ref_03, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..uvpaint import smoothstep
from .. import batwing, scales, drake
from ..drake import spike, toe, toe_dir, arc_at, ridge, PLATE_BOX, HORN_BOX, CLAW_BOX, FIN_BOX, SPIKE_BOX

ID = 'mount_dragon'
UP = np.array([0, 0, 1.0])

HEAD = drake.Head([0, 1.165, 1.655], hold=.088)
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.50, .815, .125, .130, .135], [0, -.30, .840, .195, .200, .180], [0, -.10, .850, .208, .200, .172], [0, .12, .835, .226, .222, .190], [0, .34, .835, .266, .235, .268],
              [0, .57, .87, .308, .245, .345], [0, .77, .95, .304, .230, .392], [0, .915, 1.075, .256, .212, .350], [0, .985, 1.22, .205, .185, .262],
              [0, 1.008, 1.36, .170, .165, .212], [0, 1.030, 1.49, .148, .150, .178], [0, 1.092, 1.605, .134, .130, .142]], cap=(.05, .05))
BREAST = Ellipsoid([0, .930, .865], [.200, .190, .245])
BOSS = Ellipsoid([.200, .742, 1.074], [.114, .150, .106], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
# legs
FLEG = Loft([[.155, .62, .99, .12, .20], [.216, .650, .82, .158, .205], [.262, .622, .640, .130, .154], [.260, .610, .535, .118, .138], [.253, .650, .380, .099, .110], [.245, .692, .250, .080, .088], [.240, .708, .165, .072, .077]], cap=(.08, .03))
ELBOW = Ellipsoid([.252, .518, .645], [.068, .068, .086])
DELTOID = Ellipsoid([.246, .690, .850], [.108, .145, .185], rot([1, 0, 0], 14))
FOREARM = Ellipsoid([.272, .655, .500], [.088, .098, .126], rot([1, 0, 0], -14))
THIGH = Ellipsoid([.232, -.125, .705], [.122, .190, .202], rot([1, 0, 0], 20))
FHAND = Loft([[.240, .700, .155, .072, .074], [.240, .752, .098, .088, .063], [.241, .816, .058, .098, .045]], cap=(.03, .03))
HLEG = Loft([[.120, -.215, .88, .11, .21, .19], [.186, -.165, .735, .154, .232, .205], [.244, -.066, .56, .136, .166, .160], [.246, -.092, .455, .111, .134, .126], [.238, -.225, .345, .087, .102, .097],
             [.234, -.310, .260, .075, .088, .084], [.231, -.306, .165, .071, .077, .073]], cap=(.08, .03))
HFOOT = Loft([[.231, -.294, .140, .071, .072], [.232, -.238, .086, .088, .060], [.233, -.176, .054, .096, .044]], cap=(.03, .03))
FROOT, HROOT = np.array([.241, .790, .055]), np.array([.233, -.204, .052])
FTOES = ((-34, .195), (-10, .238), (14, .232), (40, .188))         # direction (inwards negative) and length from the middle of the foot
HTOES = ((-32, .175), (-9, .216), (14, .211), (38, .172))


FTOE, HTOE = [toe(FROOT, a, l, 1.13) for a, l in FTOES], [toe(HROOT, a, l, 1.13) for a, l in HTOES]
TAILP = np.array([[0, -.40, .845, .152], [0, -.58, .800, .131], [0, -.78, .705, .109], [0, -1.00, .590, .089], [0, -1.24, .480, .071], [0, -1.48, .405, .056], [0, -1.70, .385, .043], [0, -1.90, .405, .030], [0, -2.05, .448, .016]])
TAIL = Loft(TAILP, cap=(.05, .012))

WING = batwing.BatWing([.281, .74, 1.168], 15, S=(0, 0), E=(.64, -.28), W=(1.25, .10), digits=[(8, 1.30, -10), (32, 1.25, -9), (55, 1.12, -7), (78, 1.00, -5)],
                       arm=[(-.026, .054, .060, .061, .051), (.078, .082, .080, .081, .060), (.33, .073, .092, .068, .068), (.62, .054, .064, .050, .050), (.90, .060, .080, .056, .055), (1.12, .054, .070, .050, .049),
                            (1.45, .043, .050, .039, .039), (1.78, .037, .040, .033, .034), (1.97, .044, .044, .037, .037)],
                       edge=[(.20, -.22), (.33, -.40), (.48, -.58), (.78, -.76), (.90, -.72), (1.10, -.70), (1.28, -.76)], ribs=5)
# the shoulder runs on into the arm of the wing
STUMP = Loft([[*WING.at(-.12, .024, -.030), .134, .108, .108], [*WING.at(-.045, .024, -.008), .108, .105, .088], [*WING.at(.000, .018, .000), .094, .101, .070], [*WING.at(.045, .003, .003), .079, .090, .056]],
             side=(0, -1, 0), cap=(.02, .012))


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
    return 1.05 * np.min([HEAD.detail(P), t, w], 0)


MESH = dict(h0=.012, chord=.0104, lo=.0165, hi=.125, iters=7, pins=[[0, -2.062, .452]] + [p + d * .019 for t in (FTOE, HTOE) for _, p, d in t])


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.22, .88], [0, -.05, .89], [0, .14, .90], [0, .35, .92], [0, .56, .97], [0, .77, 1.05], [0, .885, 1.14], [0, .955, 1.25], [0, .985, 1.37], [0, 1.010, 1.49], hp(-.080, -.062)], hp(.20, -.02))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.32, 1.10], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.17, .57, 1.08], (.1, .15, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.205, .650, .93], [.252, .650, .585], [.239, .690, .240], [.236, .712, .130]], [.237, .780, .055], pair=True)
    r.pair('FrontFoot', 'FrontPastern', [.237, .770, .050])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3)):
        d = FTOE[k][2]
        r.pair('FrontToe' + n, 'FrontFoot', FTOE[k][1] - d * .090 + [0, 0, .012], d, x=np.cross(d, UP))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.170, -.185, .80], [.243, -.040, .505], [.229, -.305, .258], [.228, -.298, .125]], [.230, -.232, .055], pair=True)
    r.pair('RearFoot', 'RearPastern', [.230, -.222, .050])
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
    k = (smoothstep(*GRIP, (V - WING.o) @ WING.ex) * g[:, 0])[:, None]
    W = W * (1 - k)
    W[:, rig.jidx['WingShoulder_R']] += k[:, 0]
    k = W[:, rig.jidx['RearThigh_R']] * smoothstep(*FLANK[0], V[:, 1]) * smoothstep(*FLANK[1], V[:, 2]) * FLANK[2]
    W[:, rig.jidx['RearThigh_R']] -= k
    W[:, rig.jidx['Spine_01']] += .6 * k
    W[:, rig.jidx['Pelvis']] += .4 * k
    # behind the elbow the flank below the saddle pad stays still while the foreleg swings
    i = [rig.jidx[n] for n in ('Scapula_R', 'FrontThigh_R', 'FrontShin_R')]
    m = W[:, i] * (smoothstep(.560, .455, V[:, 1]) * smoothstep(.66, .80, V[:, 2]))[:, None]
    W[:, i] -= m
    W[:, rig.jidx['Spine_03']] += m.sum(1)
    return HEAD.jaw_weights(V, W, rig)


GRIP = (-.08, .06)                                        # from where to where along the arm the skin of the shoulder turns with it
FLANK = (-.30, .12), (.36, .70), .70                       # from where to where along the body and in height, and how much
close = HEAD.close


# ---------------------------------------------------------------- hard parts
on_skin = drake.Hide(body)


def claws():
    out = []
    for pre, T in (('f', FTOE), ('h', HTOE)):
        for i, (_, p, d) in enumerate(T):
            out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), .088 if pre == 'f' else .078, .0195, (0, 0, -1), .52, .92, 5 if pre == 'f' else 4, 3 if pre == 'f' else 2, CLAW_BOX, tag='%sclaw%d' % (pre, i)))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.15, .030), tips=(.095, .0135))):
        out.append(spike(p, d, l, r, back, .30, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    out.append(spike([.243, -.368, .300], unit([.15, -1, .32]), .085, .021, (0, 0, 1), .22, .65, 4, 2, PLATE_BOX, tag='w:RearShin_R+RearHock_R'))      # on the hock
    return out


def solids():
    return HEAD.horns(on_skin) + HEAD.teeth(on_skin) + HEAD.tongue() + HEAD.eyes() + claws()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):                                # spikes over a joint follow both bones, like the skin below them
        return tuple(t[2:].split('+')) if '+' in t else t[2:]
    if t[1:5] == 'claw':
        return ('Front' if t[0] == 'f' else 'Rear') + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
LIDS = ((0, 0, 0, 0), (0, 0, 0, 0))
LID_TONE = ((190, 156, 156), (204, 172, 170))
LID_RIM = (.16, .24)
SPLIT = -.45                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 50), (_T - 1.25, 56), (_T - .80, 47), (_T - .40, 46), (_T, 52)), step=((0, .062), (_T - .95, .076), (_T - .60, .074), (_T - .10, .050), (_T, .046)),
                     vee=((0, .016), (_T - 1.0, .022), (_T - .70, .046), (_T - .30, .036), (_T, .018)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 50), (.5, 50), (_L - .25, 44), (_L, 30)), step=((0, .060), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)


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
    W[:, 0] = HEAD.under(P) * (np.abs(P[:, 0]) < .08)        # the fold of the throat is pale
    k = HEAD.chin(P) * (P[:, 1] > 1.02)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (FLEG, 1, (0, 0, 0)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0)), (STUMP, 1, (0, -.45, 0))], hp(.40, -.02), hp(.10, 0), (.17, .30), blend=.045)


def calm(P):
    """How firmly the scales are drawn: on neck, shoulders, thighs and back; the planes between them stay quiet."""
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    k = np.max([smoothstep(.09, .0, s.dist(P)) for s in (DELTOID, THIGH, BOSS)], 0)
    return np.maximum(k, np.maximum(smoothstep(75, 35, top) * (P[:, 1] > SPLIT), np.maximum(smoothstep(1.02, 1.18, P[:, 2]), .7 * (P[:, 1] <= SPLIT))))


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small on the face and towards feet and tail."""
    f, u, h = hq(P)
    s = .043 + .011 * np.max([smoothstep(.10, -.02, k.dist(P)) for k in (DELTOID, THIGH)], 0)
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.45, 1.0, 2.0], [.044, .034, .018]), s)
    s = np.minimum(s, .0175 + .055 * np.maximum(P[:, 2] - .16, 0) + 9 * (np.abs(P[:, 0]) < .09))
    s = np.minimum(s, .040 + .20 * np.maximum(STUMP.dist(P), 0))
    head = np.linalg.norm(P - hp(.10, 0), axis=1)
    s = np.minimum(s, .0150 + .110 * np.maximum(HEAD.away(P) - .115, 0))
    return np.where((f > .16) & (u > -.045) & (head < .3), .0125, s)


def plates(c, side):
    """Belly plates from the throat to the end of the tail."""
    y = c.P[:, 1]
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    scales.belly(c, BELLY, (y > SPLIT) & side & free)
    scales.belly(c, UNDER, (y <= SPLIT) & side)


def paint_body(c, shape, half):
    drake.paint_skin(c, shape, half, HEAD, [t[0] for t in FTOE + HTOE], (FHAND, HFOOT), (FLEG, DELTOID, FHAND, HLEG, THIGH, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, plates, sharp=(1.55, .35), size=(1.95, 1.42), turn=5, hint=lambda R: .85 - .65 * calm(R))


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res)


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX, FIN_BOX, HEAD.fin_[2])


def paint_wings():
    return WING.paint(dict(top=dict(warm=.42, glow=.70, rim=.10, arm=.86), low=dict(warm=1.10, glow=.85, rim=.09, arm=.90)))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .235, 1.152])
STIRRUP = np.array([.364, .307, .590])                  # hangs as far below the seat as on the horses, so that the princess sits as on them
GIRTH = .300                                           # close behind the elbows
# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
STRAP = ((.452, .965), (.56, .968), (.68, .972), (.80, .968)), (62, 46, 31, 16, 0), (.950, .912, .862, .817, .782)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.292, 1.110), .790, style=dict(pad=20), columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(GIRTH)
    t.stirrups(STIRRUP, .301)
    t.billet(.341, .281)
    # breastplate: from the pad below the wings to a medal on the breast, and from there between the forelegs to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .84, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), .0235, look='edged', rows=12, thick=.0055, scale=.36, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .11), (.0185, .0170, .004)))
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .80, .80], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .80] for y in (.74, .60, .46, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0165, lift=.0015, scale=.40)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0050, look='gem')
    names = HEAD.bridle(t, fit, band=((.108, 0), (.098, .017), (.085, .031), (.073, .043)))
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest')} | names)


def crest(rig):
    """Spikes from the nape to the tip of the tail; the saddle's place stays free."""
    out = []
    neck = [(TRUNK, a, h, 1) for a, h in zip(np.linspace(TRUNK.arc[-1] - .03, TRUNK.arc[-1] - .70, 7), (.085, .100, .112, .118, .112, .098, .078))]
    back = [(TRUNK, arc_at(TRUNK, y), h, 1) for y, h in ((-.16, .060), (-.27, .082), (-.38, .098))]
    tail = [(TAIL, a, h, -1) for a, h in zip(np.linspace(.10, TAIL.arc[-1] - .20, 11), (.112, .118, .116, .110, .102, .096, .094, .098, .106, .116, .122))]
    for line, arc, h, sg in neck + back + tail:
        c, t, u, r = ridge(line, arc)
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
    for k, (a, l, w, s0) in enumerate(((0, .30, .070, .01), (24, .20, .056, -.05), (-26, .17, .050, -.05))):
        e = rot([1, 0, 0], a) @ d
        p = spike(base + d * s0, e, l, w * .5, np.cross([1.0, 0, 0], e) * (1 if a >= 0 else -1), .16, .32, 4, 2, SPIKE_BOX, 'mane', 'flame')
        p.W = rig.along(p.V, names, .06, [0, -2.18, .50])
        out.append(p)
    p = HEAD.fin()
    p.W = rig.one('Ear_R', len(p.V))
    return out + fit.pair(p)


# ---------------------------------------------------------------- movement
MOVE = dict(
    # resting wings (sheet 03 from the side): the arm rises beside the princess, the wrist with its claw is the highest point behind her, the fingers sweep back and down
    fold=dict(E=(.685, .25, 1.440), W=(.625, -.345, 1.835), hand=(-.03, -.85, -.10), digits=[(-.05, -.99, .02), (-.06, -.93, -.30), (-.07, -.80, -.56), (-.08, -.62, -.76)],
              arm_n=(-.45, -.10, .8), fore_n=(-.9, 0, .30), hand_n=(-.98, 0, -.1), digit_n=(-.98, 0, -.1), sag=-3.5, gather=(.32, .36), thumb=(.30, .45, .85)),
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
    rear_slow=(8, -58, -28, -20), rear_fast=(-40, -90, -88, -90), rear_call=(20, -42, -12, -6), rear_foot=('RearFoot', 35.0, -60.0), curl=(32, 35),
    toes=[(p + 'Toe' + n, np.cross(toe_dir(T[k][0]), UP)) for p, T in (('Front', FTOES), ('Rear', HTOES)) for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3))])


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
