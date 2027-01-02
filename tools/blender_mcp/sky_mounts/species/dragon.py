"""Sovereign Dragon: crimson, four legs and two bat wings (sheets gate_a_ref_03, option DM1 and sheet 07)."""
import numpy as np
from ..shapes import Shape, Loft, Ellipsoid, rot, unit
from ..rig import Rig
from ..skin import HalfTube, Tube
from ..uvpaint import smoothstep
from .. import batwing, scales, drake, drakeskin
from ..drakehead import Head
from ..drake import spike, limb, toe, toe_dir, arc_at, ridge, PLATE_BOX, HORN_BOX, CLAW_BOX, BAND_BOX, JAW_BOX, SPIKE_BOX

ID = 'mount_dragon'
UP = np.array([0, 0, 1.0])

HEAD = Head([0, 1.135, 1.590])
hp, hd, hq = HEAD.hp, HEAD.hd, HEAD.hq

# ---------------------------------------------------------------- body
TRUNK = Loft([[0, -.50, .815, .125, .130, .135], [0, -.30, .840, .195, .200, .180], [0, -.10, .850, .208, .200, .172], [0, .12, .835, .226, .222, .190], [0, .34, .835, .266, .235, .268],
              [0, .57, .87, .306, .245, .345], [0, .765, .95, .298, .226, .390], [0, .885, 1.075, .246, .200, .335], [0, .925, 1.22, .194, .172, .258], [0, .938, 1.35, .159, .155, .204],
              [0, .975, 1.475, .134, .148, .165], [0, 1.045, 1.595, .117, .150, .122], [0, 1.115, 1.680, .100, .130, .090]], cap=(.05, .05))
BREAST = Ellipsoid([0, .930, .865], [.200, .190, .245])
BOSS = Ellipsoid([.196, .748, 1.092], [.122, .158, .118], rot([1, 0, 0], -14))       # shoulder that the wing grows out of
# legs: a broad stance, round shoulders, elbows behind the breast, slender wrists above wide paws
FROWS = [[.170, .690, .985, .12, .20], [.255, .745, .840, .150, .185], [.312, .690, .680, .120, .148], [.332, .632, .570, .101, .124], [.336, .668, .430, .092, .102], [.334, .730, .290, .073, .080],
         [.333, .765, .190, .066, .071]]
FLEG = Loft(FROWS, cap=(.08, .03))
ELBOW = Ellipsoid([.334, .572, .590], [.066, .070, .086])
DELTOID = Ellipsoid([.282, .775, .860], [.110, .146, .170], rot([1, 0, 0], 14))
BICEPS = Ellipsoid([.300, .748, .655], [.082, .082, .105], rot([1, 0, 0], 18))
FOREARM = Ellipsoid([.350, .664, .505], [.084, .096, .136], rot([1, 0, 0], -24))
FHAND = Loft([[.333, .755, .172, .070, .072], [.335, .802, .108, .096, .064], [.337, .856, .064, .110, .046]], cap=(.03, .03))
HROWS = [[.140, -.205, .90, .12, .21, .20], [.238, -.145, .755, .150, .205, .205], [.316, -.052, .575, .132, .152, .160], [.334, -.060, .460, .106, .122, .120], [.330, -.205, .372, .077, .089, .090],
         [.326, -.300, .282, .064, .075, .076], [.325, -.300, .178, .060, .066, .064]]
HLEG = Loft(HROWS, cap=(.08, .03))
THIGH = Ellipsoid([.280, -.140, .705], [.118, .176, .225], rot([1, 0, 0], 16))
CALF = Ellipsoid([.338, -.125, .425], [.080, .112, .080], rot([1, 0, 0], 28))
HFOOT = Loft([[.325, -.292, .152, .063, .065], [.328, -.243, .094, .084, .060], [.331, -.186, .058, .100, .046]], cap=(.03, .03))
FROOT, HROOT = np.array([.337, .842, .056]), np.array([.331, -.192, .053])
FTOES = ((-37, .200), (-11, .242), (15, .238), (42, .196))         # direction (inwards negative) and length from the middle of the foot
HTOES = ((-34, .182), (-9, .222), (16, .218), (41, .180))


FTOE, HTOE = [toe(FROOT, a, l, 1.24) for a, l in FTOES], [toe(HROOT, a, l, 1.22) for a, l in HTOES]
TAILP = np.array([[0, -.40, .845, .160], [0, -.58, .800, .139], [0, -.78, .705, .116], [0, -1.00, .590, .094], [0, -1.24, .480, .074], [0, -1.48, .405, .058], [0, -1.70, .385, .044], [0, -1.90, .405, .030], [0, -2.05, .448, .016]])
TAIL = Loft(TAILP, cap=(.05, .012))

WING = batwing.BatWing([.281, .74, 1.168], 15, S=(0, 0), E=(.64, -.28), W=(1.25, .10), digits=[(-8, 1.62, 54), (20, 1.36, 41), (46, 1.14, 27), (74, .97, 12)], cuff=True, bow=2.0,
                       arm=[(-.065, .154, .142, .128, .110), (-.045, .124, .124, .107, .094), (.015, .115, .113, .104, .090), (.095, .108, .104, .100, .082), (.33, .097, .104, .089, .083), (.62, .064, .076, .061, .061), (.90, .071, .092, .067, .065), (1.12, .066, .084, .061, .059),
                            (1.45, .054, .062, .049, .048), (1.78, .046, .049, .041, .041), (1.97, .052, .053, .044, .044)], scallop=(.215, .22, .23), thumb=(.12, .80, .34),
                       edge=dict(hole=[(4, .245, -.255), (5, .258, -.365), (5, .215, -.485), (6, .085, -.610)], feet=[(6, .231, -.060, .955), (7, .219, -.165, .986)], arc=((6, .44), (24, .45), (7, 7, 8, 9, None)), bones=[(.05, -.78), (.34, -.65), (.68, -.59), (1.05, -.40), (.605, -.458)]), palm=(.172, .056, .025), finger=(.0270, .0235, .0245, .0155, 0), ribs=3, web=(.905, .975, .60, .65))
WING.lay.update(least=.0062, reach=(-.02, .22))              # the skin of the shoulder swells under it as it breathes; the arm rises in a long curve


def body():
    s = Shape(0.05)
    s.add(TRUNK)
    s.add(BREAST, .12).add(BOSS, .09)
    upper, lower = limb(FROWS, 3, (.08, .03))
    s.add(upper, .07).add(lower, .05).add(DELTOID, .045).add(BICEPS, .035).add(ELBOW, .04).add(FOREARM, .04).add(FHAND, .03)
    for t, _, _ in FTOE:
        s.add(t, .013)
    upper, lower = limb(HROWS, 3, (.08, .03))
    s.add(upper, .06).add(lower, .055).add(THIGH, .045).add(CALF, .04).add(HFOOT, .03)
    for t, _, _ in HTOE:
        s.add(t, .013)
    s.add(TAIL, .07)
    HEAD.add(s)
    return s


def detail(P):
    """Finer triangles in the head and in the toes, and where the hip makes the outline behind the rider."""
    t = .0310 + np.maximum(P[:, 2] - .075, 0) * .6 + np.maximum(np.minimum(np.abs(P[:, 1] - .90), np.abs(P[:, 1] + .150)) - .11, 0) * .5      # toes
    w = .046 + np.maximum(np.linalg.norm(P - WING.at(.03, 0), axis=1) - .10, 0) * .6
    hip = [.052 + np.maximum(np.linalg.norm(P - q, axis=1) - .070, 0) * .6 for q in ([.330, -.200, .900], [.375, -.240, .750])]
    return 1.14 * np.min([HEAD.detail(P), t, w, *hip], 0)


MESH = dict(h0=.012, chord=.0120, lo=.0165, hi=.125, iters=7, pins=[[0, -2.062, .452], *HEAD.pins()] + [p + d * .019 for t in (FTOE, HTOE) for _, p, d in t], held=HEAD.held())


# ---------------------------------------------------------------- skeleton
def skeleton():
    r = Rig()
    r.bone('Root', None, [0, 0, 0])
    r.chain(['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest', 'Neck_01', 'Neck_02', 'Neck_03', 'Neck_04', 'Neck_05', 'Head'], 'Root',
            [[0, -.22, .88], [0, -.05, .89], [0, .14, .90], [0, .35, .92], [0, .56, .97], [0, .765, 1.05], [0, .860, 1.14], [0, .905, 1.25], [0, .930, 1.37], [0, .965, 1.48], hp(-.030, -.006)], hp(.25, .06))
    r.bone('SaddleAnchor', 'Spine_02', ANCHOR, (0, 0, 1), socket=True)
    r.pair('Stirrup', 'Spine_02', STIRRUP, (0, 0, 1), socket=True)
    r.bone('PassengerSnatchAnchor', 'Pelvis', [0, -.32, 1.10], (0, 0, 1), socket=True)
    HEAD.bones(r, 'Neck_05')
    r.pair('Scapula', 'Chest', [.19, .60, 1.08], (.1, .15, -.95))
    r.chain(['FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'], 'Scapula', [[.262, .725, .92], [.334, .612, .585], [.334, .728, .265], [.334, .772, .142]], [.336, .836, .056], pair=True)
    r.pair('FrontFoot', 'FrontPastern', [.336, .828, .052])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3)):
        d = FTOE[k][2]
        r.pair('FrontToe' + n, 'FrontFoot', FTOE[k][1] - d * .092 + [0, 0, .012], d, x=np.cross(d, UP))
    r.chain(['RearThigh', 'RearShin', 'RearHock', 'RearPastern'], 'Pelvis', [[.195, -.185, .80], [.330, -.020, .500], [.324, -.292, .275], [.324, -.292, .135]], [.328, -.225, .056], pair=True)
    r.pair('RearFoot', 'RearPastern', [.328, -.214, .052])
    for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3)):
        d = HTOE[k][2]
        r.pair('RearToe' + n, 'RearFoot', HTOE[k][1] - d * .084 + [0, 0, .012], d, x=np.cross(d, UP))
    T = [[0, -.42, .835], [0, -.60, .792], [0, -.80, .695], [0, -1.02, .580], [0, -1.25, .476], [0, -1.48, .405], [0, -1.68, .386], [0, -1.84, .397]]
    r.chain(['Tail_%02d' % (i + 1) for i in range(8)], 'Pelvis', T, [0, -1.96, .42])
    r.chain(['TailDyn_01', 'TailDyn_02'], 'Tail_08', [[0, -1.96, .420], [0, -2.06, .452]], [0, -2.18, .50])
    WING.add_bones(r)
    return r.finish()


def zones():
    leg = lambda k: [k + '%s_R' % n for n in ('Thigh', 'Shin')]
    toe = lambda k, i: [k + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[i]]
    return [
        HalfTube('trunk', [TRUNK, BREAST, BOSS], ['Pelvis', 'Spine_01', 'Spine_02', 'Spine_03', 'Chest'] + ['Neck_0%d' % i for i in range(1, 6)], soft=.030, joint=.5, width=.72),
        *HEAD.zones(),
        Tube('fleg', [FLEG, ELBOW, DELTOID, FOREARM, BICEPS], ['Scapula_R', 'FrontThigh_R', 'FrontShin_R', 'FrontFetlock_R'], soft=.045, joint=.45, width=.56, seam=-90),
        Tube('fhand', [FHAND], ['FrontPastern_R', 'FrontFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('ftoe%d' % i, [FTOE[i][0]], toe('Front', i), soft=.012, width=.17, seam=180) for i in range(4)],
        Tube('hleg', [HLEG, THIGH, CALF], ['RearThigh_R', 'RearShin_R', 'RearHock_R', 'RearPastern_R'], soft=.045, joint=.42, width=.56, seam=-90),
        Tube('hfoot', [HFOOT], ['RearPastern_R', 'RearFoot_R'], soft=.020, joint=.4, width=.38, seam=180),
        *[Tube('htoe%d' % i, [HTOE[i][0]], toe('Rear', i), soft=.012, width=.17, seam=180) for i in range(4)],
        HalfTube('tail', [TAIL], ['Tail_%02d' % (i + 1) for i in range(8)] + ['TailDyn_01'], soft=.040, joint=.5, width=.26),
    ]


def special(V, W, g, rig):
    """The front of the thigh stays with the flank; only what lies below the gap of the mouth follows the jaw."""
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


#           spikes at the back of the elbow and on the heel (sheet 03): where, direction, length, half width
ELBOW_SPIKES = [((.385, .530, .605), (.40, -.62, .74), .135, .027), ((.392, .552, .512), (.44, -.74, .48), .098, .022), ((.386, .594, .432), (.44, -.86, .26), .058, .016)]
HEEL_SPIKES = [((.345, -.388, .318), (.16, -.76, .64), .078, .022)]
FLANK = (-.32, .06), (.36, .70), .90                       # from where to where along the body and in height, and how much
close = HEAD.close
outline = HEAD.ink


# ---------------------------------------------------------------- hard parts
on_skin = drake.Hide(body)


def claws():
    out = []
    for pre, T in (('f', FTOE), ('h', HTOE)):
        for i, (_, p, d) in enumerate(T):
            out.append(spike(p + d * .002 + [0, 0, .004], unit(d + [0, 0, .20]), .096 if pre == 'f' else .086, .0215, (0, 0, -1), .52, .92, 4, 2, CLAW_BOX, tag='%sclaw%d' % (pre, i)))
    for p, d, l, r, bone, back in WING.claws(dict(thumb=(.182, .043), tips=(.120, .0185))):
        out.append(spike(p, d, l, r, back, .80 if 'Thumb' in bone else .22, 1.0, *((5, 3) if 'Thumb' in bone else (4, 2)), CLAW_BOX, tag='w:' + bone))
    return out


def spurs():
    out = []
    for bones, rows in (('FrontShin_R+FrontFetlock_R', ELBOW_SPIKES), ('RearShin_R+RearHock_R', HEEL_SPIKES)):
        for q, d, l, r in rows:
            p, n = on_skin(np.array(q))
            out.append(spike(p - n * .014, unit(d), l + .014, r, (0, 0, 1), .26, .55, 4, 2, PLATE_BOX, tag='w:' + bones))
    return out


def solids():
    return HEAD.horns(on_skin) + HEAD.teeth(on_skin) + HEAD.tongue() + HEAD.eyes() + HEAD.ear() + claws() + spurs()


def bone_of(p):
    """Name of the bone that carries a hard part (+X side)."""
    t = p.tag
    if t.startswith('w:'):                                # spikes over a joint follow both bones, like the skin below them
        return tuple(t[2:].split('+')) if '+' in t else t[2:]
    if t[1:5] == 'claw':
        return ('Front' if t[0] == 'f' else 'Rear') + 'Toe%s_R' % ('Inner', 'Mid', 'Mid', 'Outer')[int(t[-1])]
    return HEAD.carried.get(t, 'Head')


# ---------------------------------------------------------------- colours
LID_BOXES = [(.062, .026), (.062, .040), (.24, .19)]        # patches of the skin's texture for both eyelids and for the ear
lid_look = drakeskin.lid_look
SPLIT = -.45                                              # the plates of belly and tail meet here
_T, _L = TRUNK.arc[-1], TAIL.arc[-1]
BELLY = scales.Belly(TRUNK, 1, wide=((0, 50), (_T - 1.25, 56), (_T - .80, 47), (_T - .40, 46), (_T, 52)), step=((0, .062), (_T - .95, .076), (_T - .60, .074), (_T - .10, .050), (_T, .046)),
                     vee=((0, .016), (_T - 1.0, .022), (_T - .70, .046), (_T - .30, .036), (_T, .018)), zero=arc_at(TRUNK, SPLIT))
UNDER = scales.Belly(TAIL, -1, wide=((0, 50), (.5, 50), (_L - .25, 44), (_L, 30)), step=((0, .060), (.7, .048), (_L, .030)), vee=((0, .016), (_L, .008)), zero=arc_at(TAIL, SPLIT), down=1)


def zone(P):
    """Colour weights (cream, pale jaw, feet, dark red of the back) of the skin."""
    W = np.zeros((len(P), 4))
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    a, b, _, R, arc, _ = TAIL.local(P)
    top = np.where(P[:, 1] < SPLIT, np.degrees(np.arctan2(np.abs(a) / R[:, 0], -b / np.where(b >= 0, R[:, 1], R[:, 2]))), top)       # this line has its `up` below
    leg = np.min([k.dist(P) for k in (FLEG, HLEG)], 0) - np.minimum(TRUNK.dist(P), TAIL.dist(P))
    f, u, x = hq(P)
    W[:, 3] = .55 * smoothstep(48, 12, top) * smoothstep(-.02, .03, leg) * (1 - smoothstep(-.02, .06, f) * smoothstep(1.50, 1.58, P[:, 2]))
    W[:, 2] = .8 * smoothstep(.150, .060, P[:, 2]) * (np.abs(P[:, 0]) > .09) * (np.abs(P[:, 1]) < 1.2)
    W[:, 0] = HEAD.under(P)        # the fold of the throat is pale
    k = HEAD.chin(P) * (P[:, 1] > 1.0)
    W *= 1 - k[:, None]
    W[:, 1] = k
    return W


def flow(P):
    return scales.flow(P, [(TRUNK, -1, (0, 0, -.10)), (FLEG, 1, (0, 0, 0)), (HLEG, 1, (0, 0, 0)), (TAIL, 1, (0, 0, 0))], hp(.42, .05), hp(.14, .08), (.16, .30), blend=.045)


def firm(P):
    """How firmly the scales are drawn: on neck, shoulders, thighs, back and tail; the skin between them stays quiet."""
    a, b, _, R, arc, _ = TRUNK.local(P)
    top = np.degrees(np.arctan2(np.abs(a) / R[:, 0], b / np.where(b >= 0, R[:, 1], R[:, 2])))
    k = np.max([smoothstep(.075, -.01, s.dist(P)) for s in (DELTOID, THIGH, BOSS)], 0)
    k = np.maximum(k, .85 * smoothstep(-.14, -.04, np.where(P[:, 1] > SPLIT, BELLY.place(P)[4], UNDER.place(P)[4])))        # a clean edge against the plates
    neck = smoothstep(.90, 1.06, P[:, 2]) * (P[:, 1] > .5)
    tail = .85 * smoothstep(SPLIT + .10, SPLIT - .20, P[:, 1]) * smoothstep(.10, .30, P[:, 2])
    shin = .75 * smoothstep(.06, .0, np.minimum(FOREARM.dist(P), CALF.dist(P)))
    return np.max([k, neck, tail, shin, .9 * smoothstep(62, 24, top) * (P[:, 1] > SPLIT)], 0)


def spacing(P):
    """Distance of the scales: large on neck, shoulders and thighs, small towards feet and the end of the tail."""
    s = .046 + .014 * np.max([smoothstep(.09, -.02, k.dist(P)) for k in (DELTOID, THIGH)], 0)
    s = np.where((P[:, 1] > .5) & (P[:, 2] > 1.0), np.interp(P[:, 2], [1.0, 1.2, 1.62], [.056, .052, .040]), s)
    s = np.where(P[:, 1] < SPLIT, np.interp(-P[:, 1], [.45, 1.0, 2.0], [.050, .042, .022]), s)
    s = np.minimum(s, .0205 + .065 * np.maximum(P[:, 2] - .16, 0) + 9 * (np.abs(P[:, 0]) < .09))
    return np.minimum(s, .046 + .20 * np.maximum(np.linalg.norm(P - WING.o, axis=1) - .13, 0))


def plated(P, N=None):
    """1 on the plates of throat, belly and tail."""
    t = P[:, 1] <= SPLIT
    rim = np.where(t, UNDER.place(P)[4], BELLY.place(P)[4])
    return smoothstep(-.003, .003, rim) * np.where(t, 1.0, HEAD.below(P) > .5) * (np.minimum(FLEG.dist(P), HLEG.dist(P)) > np.minimum(TRUNK.dist(P), TAIL.dist(P)) - .010)


def plates(c, side, half):
    """Belly plates from the throat to the end of the tail; the last scales of the flank lie over their edge."""
    y = c.P[:, 1]
    free = c.coarse(lambda Q, _: HEAD.below(Q))
    scales.belly(c, BELLY, (y > SPLIT) & side & (free > .01), fade=free, ink=(.42, .42, .42), side=(.62, .62, .62))
    scales.belly(c, UNDER, (y <= SPLIT) & side, ink=(.42, .42, .42), side=(.62, .62, .62))
    scales.fringe(c, half, spacing, flow, plated, lambda R: zone(R) * [0, 0, 1, 1], head=HEAD, bold=lambda R: np.maximum(.22 + .78 * firm(R), .9), turn=5, tone=.875, firm=.82, dark=.24, shadow=.007, facet=.10, line=.0055, hint=0.0, sharp=(1.25, .25), size=(1.95, 1.50))


def paint_body(c, shape, half):
    drakeskin.paint_skin(c, shape, half, HEAD, [t[0] for t in FTOE + HTOE], (FHAND, HFOOT), (FLEG, DELTOID, FHAND, HLEG, THIGH, HFOOT), (TRUNK, BREAST, TAIL), zone, flow, spacing, lambda c, side: plates(c, side, half), WING,
                         hip=((HLEG, THIGH), (TRUNK, TAIL)), bold=lambda R: .22 + .78 * firm(R), hint=lambda R: .72 - .64 * firm(R), facet=.10, tone=.862, line=.0055, ink=.82)
    for q, d, l, r in ELBOW_SPIKES + HEEL_SPIKES:            # shade at the foot of the spikes, longer on the side they lean to
        a = c.P1 - on_skin(np.array(q))[0]
        c.draw(smoothstep(2.3 * r, .9 * r, np.linalg.norm(a - np.outer(np.clip(a @ unit(d), 0, .8 * r), unit(d)), axis=1)) * .62, (.50, .40, .44))


def paint_ear():
    return drakeskin.paint_ear()


def paint_oral():
    return drakeskin.paint_tongue()


def paint_accents(res=1024):
    return scales.horn_sheet(HORN_BOX, PLATE_BOX, CLAW_BOX, res, rings=6, wave=.6, firm=.70, band=BAND_BOX, root=(.86, .74, .66), low=(.74, .62, .52), jaw=(JAW_BOX, (.90, .80, .61), (.86, .72, .48)))


def paint_mane():
    return scales.spike_sheet(SPIKE_BOX)


def paint_wings():
    arm = dict(arm=.86, round=.16, fingers=.97, plates=.25, hue=drakeskin.RED)
    return WING.paint(dict(fold=MOVE['fold'], scales=dict(line=.0045, firm=.80), top=dict(warm=.20, gold=0, glow=.25, tone=.90, rim=.10, veins=.8, **arm), low=dict(warm=1.0, gold=.45, glow=.60, rim=.10, veins=.75, **arm)))


# ---------------------------------------------------------------- saddle and bridle
ANCHOR = np.array([0, .235, 1.152])
STIRRUP = np.array([.364, .307, .590])                  # hangs as far below the seat as on the horses, so that the princess sits as on them
GIRTH = .300                                           # close behind the elbows
# breastplate: places and heights at the side below the wings, then angles (0 = middle of the breast) and heights in front
STRAP = ((.402, .962), (.452, .965), (.56, .968), (.68, .972), (.80, .968)), (62, 46, 31, 16, 0), (.950, .912, .862, .817, .782)


def tack(fit):
    from ..saddlery import Saddler
    t = Saddler(fit, ID, (.292, 1.110), .790, style=dict(pad=20), columns=((478, 499.5), (540, 540), (600, 600)), slant=21)
    t.seat()
    t.girth(GIRTH)
    t.stirrups(STIRRUP, .301)
    # breastplate: from under the flap over the pad and below the wings to a medal on the breast, and from there between the forelegs to the girth
    side = fit.cast([[0, y, z] for y, z in STRAP[0]], [1, 0, 0])[0]
    b, z = np.radians(STRAP[1]), np.array(STRAP[2])
    front = fit.cast(np.stack([0 * b, 0 * b + .84, z], 1), np.stack([np.sin(b), np.cos(b), 0 * b], 1))[0]
    t.belt('breast', np.vstack([side, front]), ((0.0, .085, 1.0), (.0120, .0235, .0235)), look='edged', rows=13, thick=.0055, scale=.42, middle=(False, True), over=t.saddle.pads, floor=((0.0, .05, .09, .15), (.0145, .0165, .0170, .004)), drawn=dict(buckle=.27, studs=.046))
    t.disc('dee', side[0] + [0, .006, 0], .0130, .0060, 7, look='knob', lift=.0205)       # a golden button holds its end on the flap
    a = np.radians([3, 26, 52, 78])                      # from the breast around to the belly
    below = fit.cast([0, .80, .80], np.stack([0 * a, np.cos(a), -np.sin(a)], 1))[0]
    belly = fit.cast([[0, y, .80] for y in (.74, .60, .46, GIRTH + .02)], [0, 0, -1])[0]
    t.keel('chest', np.vstack([below, belly]), .0165, lift=.0015, scale=.40)
    t.plate('medal', front[-1] + [0, 0, .004], 'shield', .0050, look='gem')
    names = HEAD.bridle(t, fit)
    return t.parts({k: 'breast' for k in ('breast', 'medal', 'chest', 'dee')} | names)


def crest(rig):
    """Spikes from the nape to the tip of the tail, three pairs beside its end; the saddle's place stays free."""
    out = []
    neck = [(TRUNK, a, h, 1) for a, h in zip(np.linspace(TRUNK.arc[-1] - .100, TRUNK.arc[-1] - .70, 7), (.088, .102, .112, .118, .112, .098, .078))]
    back = [(TRUNK, arc_at(TRUNK, y), h, 1) for y, h in ((-.16, .060), (-.27, .082), (-.38, .098))]
    tail = [(TAIL, a, h, -1) for a, h in zip(np.linspace(.10, TAIL.arc[-1] - .20, 11), (.112, .118, .116, .110, .102, .096, .094, .098, .106, .116, .122))]
    for line, arc, h, sg in neck + back + tail:
        c, t, u, r = ridge(line, arc)
        t = t * sg
        deep = .60 * (.016 + .17 * h) + .004                 # its root lies in the skin all around
        out.append(spike(c + u * (r - deep), unit(u * .80 - t * .60), h + deep * 1.25, .016 + .17 * h, -t, .24, .34, 4, 2, SPIKE_BOX, 'mane', 'crest'))
    for y, l in ((-1.62, .098), (-1.77, .120), (-1.91, .106)):           # to both sides at the end of the tail
        c, t, u, r = ridge(TAIL, arc_at(TAIL, y))
        x = TAIL.local(np.array([[0, y, c[2]]]))[3][0, 0]
        for sg in (1, -1):
            out.append(spike(c + np.array([sg * (x - .010), 0, 0]), unit([sg * .80, -.62, .16]), l, .019, (0, 0, 1), .22, .50, 4, 2, SPIKE_BOX, 'mane', 'side'))
    return out


def mane(fit, rig):
    out = []
    for p in crest(rig):
        c = p.V[np.argsort(p.uv[:, 1])[:4]].mean(0) * [0, 1, 1]
        p.W = np.tile(fit.skin.weights(c[None]), (len(p.V), 1))
        out.append(p)
    return out


# ---------------------------------------------------------------- movement
REST_N = (-.891, -.437, .12)                          # where the upper side of the resting hand looks: to the body and back
REST = batwing.fan(REST_N, (20, 8, 26, 45, 66))        # palm and fingers: how far they hang below the horizontal
MOVE = dict(
    # resting wings (sheet 03): the arm rises beside the princess, the wrist with its claw is the highest point, the fingers open outwards and hang in a bow like the ribs of an umbrella
    fold=dict(E=(.72, .16, 1.55), W=(.84, -.04, 2.12), hand=REST[0], digits=REST[1:], arm_n=(-.72, -.56, .16), fore_n=(-.80, -.58, .0), hand_n=REST_N, digit_n=REST_N, sag=-3.5, gather=(1.06, 1.06, 1.06), thumb=(.10, .45, .85)),
    # in the dive the fingers close to an arrow beside the princess
    stoop=dict(E=(0.73, 0.25, 1.35), W=(0.78, 0.95, 1.43), hand=(-.02, -.985, .17), digits=[(-.02, -.96, .27), (-.04, -.985, .13), (-.06, -.998, -.01), (-.08, -.99, -.13)],
               arm_n=(0.53, 0.69, 0.49), fore_n=(-.45, .10, .89), hand_n=(-.62, .12, .77), digit_n=(-.62, .12, .77), sag=-4.0),
    beat=dict(up=(40, 8, -30, -18, 14, 36), back=(2, -4, -10, 4, 10, 8), twist=(-2, -12, -6, 8, 14, 6), elbow=(4, 0, 6, 38, 50, 22), wrist=(4, 0, 10, 56, 74, 30), close=(0, -.05, .05, .50, .74, .25),
              bend=(4, 6, 0, -8, -6, 2), hand=(16, 10, -8, -14, -14, 2), flex=(2, 24, 12, -12, -16, -6), slot=(0,) * 6, wash=(-4, 8, 5, -4, -8, -6)),
    height=1.34, fast_height=1.24, heave=.055, pivot=(0, .25, .95),
    wind=.12, neck=tuple('Neck_0%d' % i for i in range(1, 6)), neck_slow=(-9, -7, -4, 0, 4), neck_fast=(-20, -15, -9, -1, 9), neck_call=(3, 3, 2, 0, -2),
    tail=tuple('Tail_%02d' % (i + 1) for i in range(8)), tail_slow=(-26, -26, -22, -17, -10, -3, 4, 9), tail_fast=(-13, -13, -11, -8, -5, -2, 1, 3), tail_wave=(8, 13),
    # forelegs folded against the breast, hind legs trail
    front_slow=(-22, 50, 10, -12), front_fast=(-26, 54, 8, -16), front_call=(27, 62, 62, 58), front_foot=('FrontFoot', 12.0, -18.0), foot_call=100.0,
    rear_slow=(8, -58, -28, -20), rear_fast=(-40, -90, -88, -90), rear_call=(20, -42, -12, -6), rear_foot=('RearFoot', 35.0, -60.0), curl=(32, 35),
    toes=[(p + 'Toe' + n, np.cross(toe_dir(T[k][0]), UP)) for p, T in (('Front', FTOES), ('Rear', HTOES)) for n, k in (('Inner', 0), ('Mid', 1), ('Outer', 3))])

WING.move = MOVE


def motions(rig):
    from ..flight import Flyer
    f = Flyer(rig, WING, MOVE)
    f.clips()
    return f.motions
