"""Head of the griffin after the approved drawing (option GB1): white eagle with a stern brow, a deep hooked beak with
wide lips, round golden eyes and pale golden ear feathers.

Rows of numbers are places in the drawing (pixels of its left and its right view) turned into metres by `side` and `front`.
"""
import numpy as np
from .shapes import Loft, Ellipsoid, rot, unit
from .parts import Part, tube, disc_cap, sphere_patch, lid, outward
from .strokes import to_line, pen, inside
from .uvpaint import smoothstep

S = .00093
side = lambda X, Y: np.array([1.262 + (290 - X) * S, 1.420 + (375 - Y) * S])      # left view: y, z
front = lambda X, Y: np.array([(X - 1542) * S, 1.420 + (376 - Y) * S])           # front view: x, z
UP = np.array([0, 0, 1.0])

# ---------------------------------------------------------------- the ball of the eye looks half ahead, half to the side
EYE = np.array([.0752, 1.2362, 1.4225]) - .0080 * np.array([.7071, .7071, 0])      # deep under the brow
EYE_R, WIDE = .046, 1.24                              # radius, and how much wider the eye is along the skin, so that it is round from the side and from ahead
GAZE = unit([.707, .707, .0])
ALONG = unit(np.cross(GAZE, UP))
_grow = np.eye(3) + (WIDE - 1) * np.outer(ALONG, ALONG)
RIM = 46.7                                           # half the angle of the iris


def widen(p):
    """Stretches a part of the round eye along the skin."""
    p.V = EYE + (p.V - EYE) @ _grow
    p.N = unit(p.N @ np.linalg.inv(_grow))
    return p


# ---------------------------------------------------------------- shapes of the head
SKULL = Ellipsoid([0, 1.150, 1.430], [.163, .172, .160])
FACE = Loft([[0, 1.215, 1.420, .128, .145, .110], [0, 1.262, 1.420, .088, .136, .105], [0, 1.300, 1.418, .058, .120, .098], [0, 1.340, 1.412, .046, .098, .088]], cap=(.05, .018))
FOREHEAD = Loft([[0, 1.200, 1.500, .128, .076, .050], [0, 1.275, 1.492, .104, .062, .045], [0, 1.330, 1.478, .078, .052, .036], [0, 1.372, 1.460, .050, .038, .022],
                 [0, 1.396, 1.452, .034, .024, .014]], cap=(.05, .016))
CHEEK = Ellipsoid([.085, 1.114, 1.345], [.080, .102, .088])
# from the beak back to the corner of the mouth the cheek spreads, the lips lie on it
JOWL = Loft([[.020, 1.350, 1.334, .033, .026, .024], [.029, 1.318, 1.336, .038, .030, .032], [.044, 1.285, 1.336, .044, .034, .042], [.056, 1.247, 1.336, .047, .040, .052],
             [.071, 1.200, 1.338, .055, .050, .060]], cap=(.012, .04))
THROAT = Loft([[0, 1.345, 1.305, .044, .022, .020], [0, 1.300, 1.276, .070, .034, .040], [0, 1.238, 1.222, .100, .066, .075]], cap=(.018, .07))
GULAR = Ellipsoid([.040, 1.222, 1.283], [.074, .088, .058])      # fills the corner between the jaw and the throat
NAPE = Loft([[0, 1.200, 1.262, .082, .066, .075], [0, 1.180, 1.120, .120, .082, .095], [0, 1.103, .930, .144, .092, .105]], cap=(.05, .08))      # front of the neck below it, upright as on sheet 02
# lower edge of the brow from the beak past the eye: x, y, z, half width of the bulge above it, its thickness
EDGE = np.array([[.043, 1.362, 1.414, .017, .011], [.0735, 1.321, 1.427, .026, .017], [.1020, 1.281, 1.441, .033, .020], [.1230, 1.238, 1.453, .034, .019], [.139, 1.194, 1.462, .021, .008], [.139, 1.160, 1.474, .010, .002]])
RISE = unit([-.36, -.16, .86])                        # from the edge up over the bulge
BROW = Loft([[*(e[:3] + RISE * e[3] * .94), e[3], e[4], e[4]] for e in EDGE], side=-RISE, cap=(.014, .03))
CREASE = EDGE[:, :3] + np.array([.0010, .0026, .0036, .0036, .0016, .0004])[:, None] * unit([.80, .55, -.25])     # its sharp rim hangs over the eye
SOCKET = Ellipsoid(EYE + GAZE * .075 + [0, 0, -.012], [.090, .0575, .055], np.column_stack([ALONG, GAZE, UP]) @ rot([0, 1, 0], 9))
WAX = Ellipsoid([.028, 1.318, 1.392], [.034, .050, .036])        # the feathers end on the beak in one smooth curve
MOUTH = Ellipsoid([0, 1.400, 1.316], [.066, .088, .034])          # hollow between the halves of the beak
HINGE = np.array([0, 1.226, 1.335])


def add_to(s):
    """Adds the head to the shape of the body."""
    s.add(SKULL, .05).add(FACE, .030).add(FOREHEAD, .030).add(CHEEK, .05).add(JOWL, .026).add(THROAT, .06).add(GULAR, .05).add(NAPE, .06).add(WAX, .020)
    s.cut(SOCKET, .012)
    s.add(BROW, .018)
    s.cut(MOUTH, .008)
    return s


def detail(P):
    """Finer triangles around the eye, along the brow and the mouth."""
    e = .0125 + np.maximum(np.linalg.norm(P - [.098, 1.262, 1.432], axis=1) - .052, 0) * .34
    m = .0190 + np.maximum(np.linalg.norm((P - [.066, 1.300, 1.334]) * [1, .8, 1.3], axis=1) - .050, 0) * .60
    f = .0160 + np.maximum(np.linalg.norm((P - [0, 1.392, 1.478]) * [.8, 1, 1], axis=1) - .036, 0) * .50     # the round forehead over the beak
    return np.minimum(np.minimum(e, m), f)


# ---------------------------------------------------------------- beak
#        top y, z; bottom y, z; half width, and how much wider it spreads at the height of the mouth, towards the lips
BEAK = ((1.296, 1.405, 1.300, 1.332, .0390), (1.345, 1.428, 1.338, 1.322, .0502, .0090), (1.385, 1.443, 1.364, 1.318, .0525, .0015), (1.4155, 1.435, 1.397, 1.309, .0525), (1.4434, 1.4155, 1.425, 1.306, .0500), (1.471, 1.390, 1.442, 1.304, .0445),
        (1.4945, 1.362, 1.4545, 1.296, .0370), (1.508, 1.330, 1.464, 1.283, .0290), (1.510, 1.302, 1.470, 1.268, .0210), (1.501, 1.265, 1.4735, 1.250, .0120), (1.476, 1.227, 1.476, 1.227, 0))
LOWER = ((1.292, 1.336, 1.292, 1.303, .0560), (1.345, 1.3330, 1.342, 1.2915, .0590), (1.392, 1.3250, 1.388, 1.2805, .0475), (1.425, 1.3130, 1.421, 1.2765, .0375), (1.448, 1.3030, 1.444, 1.2775, .0230),
         (1.463, 1.2850, 1.463, 1.2850, 0))
TONGUE = ((1.300, 1.336, 1.300, 1.318, .026), (1.370, 1.331, 1.370, 1.314, .025), (1.410, 1.321, 1.409, 1.308, .016), (1.430, 1.312, 1.430, 1.312, 0))
#        across, and up between bottom (-1) and top (1)
RIDGE = ((0, 1), (.52, .82), (.88, .26), (1, -.46), (.86, -.95), (0, -.84))
TROUGH = ((0, .45), (.72, .98), (1, .72), (.93, -.15), (.56, -.86), (0, -1))
#        lips from the side (pixels of the drawing): middle, half their height and their thickness in metres, from inside the beak to the corner of the mouth; they lie on the skin
LIP_UP = ((172, 450, 29, .0060), (196, 458, 20, .0066), (216, 462.5, 11.5, .0066), (238, 462.5, 6.0, .0060), (268, 462, 5.0, .0056), (298, 462.2, 4.8, .0054), (315, 465.2, 3.4, .0040))
LIP_LOW = ((172, 490, 7, .0050), (196, 487.5, 9.5, .0060), (216, 482.6, 9.0, .0066), (238, 475.2, 6.8, .0062), (268, 472.2, 5.5, .0058), (298, 471.6, 5.0, .0056), (315.5, 468.2, 3.4, .0040))
SIDE = dict(y=1.230, z=1.452, s=1.65, u=.52, v=.02)   # the beak lies in the texture as seen from the side ...
LIPS = (.53, .985, .425, .485)                        # ... and the lips stretched out below it: u0, u1, v0, v1


def shell(mat, rows, half, crease, tag):
    """Closed loft through pairs of points on the middle plane: top and bottom of every ring and its half width; the last pair is the point."""
    half = np.asarray(half, float)
    sec = np.vstack([half, [(-x, h) for x, h in half[-2:0:-1]]])
    n, V, F = len(sec), [], []
    for yt, zt, yb, zb, w, *spread in rows[:-1]:
        m, d = np.array([.5 * (yt + yb), .5 * (zt + zb)]), np.array([.5 * (yt - yb), .5 * (zt - zb)])
        V += [[x * w + np.sign(x) * (h < 0) * sum(spread), *(m + d * h)] for x, h in sec]
    k = len(rows) - 1
    V += [[0, rows[-1][0], rows[-1][1]], [0, .5 * (rows[0][0] + rows[0][2]), .5 * (rows[0][1] + rows[0][3])]]
    for i in range(k - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            F += [[a, b, b + n], [a, b + n, a + n]]
    o = (k - 1) * n
    F += [[o + j, o + (j + 1) % n, k * n] for j in range(n)] + [[(j + 1) % n, j, k * n + 1] for j in range(n)]
    p = outward(Part(mat, np.array(V), np.array(F), uv=np.zeros((len(V), 2)), crease=crease, tag=tag))
    p.uv = np.stack([SIDE['u'] + (p.V[:, 1] - SIDE['y']) * SIDE['s'], SIDE['v'] + (SIDE['z'] - p.V[:, 2]) * SIDE['s']], 1)
    return p


def on_skin(P, first=.16):
    """Places on the side of the face at the given y, z: seen from the outside, the first skin of the head without its brow."""
    from .shapes import Shape
    s = add_to(Shape(.05))
    x = np.full(len(P), first)
    for _ in range(40):
        x -= np.clip(s(np.column_stack([x, P])), -.01, .01) * .8
    return x


def skin_way(P):
    """Ways out of the skin of the head at the places P."""
    from .shapes import Shape
    s = add_to(Shape(.05))
    return unit(np.stack([s(P + d) - s(P - d) for d in np.eye(3) * .002], 1))


def light_from(p, q, share):
    """The light on the piece p goes on from the surface of q: share = how much of it every corner takes over."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(q.V.tolist(), q.F.tolist())
    for i in np.flatnonzero(share > 0):
        at, _, f, _ = tree.find_nearest(p.V[i])
        T = q.V[q.F[f]]
        w = np.linalg.lstsq(np.vstack([T.T, np.ones(3)]), np.r_[np.array(at), 1], rcond=None)[0]
        p.N[i] = unit(p.N[i] * (1 - share[i]) + unit(np.clip(w, 0, 1) @ q.N[q.F[f]]) * share[i])


def beak():
    out = [shell('accents', BEAK, RIDGE, 40, 'beak_up'), shell('accents', LOWER, TROUGH, 46, 'beak_low'), shell('oral', TONGUE, ((0, 1), (.8, .5), (1, -.3), (0, -1)), 70, 'tongue')]
    for rows, tag, sign in ((LIP_UP, 'lip_up', 1), (LIP_LOW, 'lip_low', -1)):
        q = np.array([[*side(X, Y), h * S, r] for X, Y, h, r in rows])
        x = np.append([0, 0], on_skin(q[2:, :2])) + q[:, 3] * .12
        x[:2] = .040, .5 * (.040 + x[2]) + .002                                                       # comes out of the side of the beak, which runs on in it
        mid = np.column_stack([x, q[:, :2]])
        end = mid[-1] + (mid[-1] - mid[-2]) * .30
        p = outward(tube('accents', np.vstack([np.column_stack([mid, q[:, 2], q[:, 3], q[:, 3]]), [*end, 0, 0, 0]]), 3, side=(0, 0, 1), section=((1, 0), (0, 1), (-1, 0)), crease=80, tag=tag))
        i = np.argmin(np.linalg.norm(p.V[:, None] - mid[None], axis=2), 1)
        p.uv = np.stack([LIPS[0] + (LIPS[1] - LIPS[0]) * i / (len(rows) - 1), .5 * (LIPS[2] + LIPS[3]) + sign * .5 * (LIPS[3] - LIPS[2]) * np.clip((p.V[:, 2] - mid[i, 2]) / q[i, 2], -1, 1)], 1)      # the edge at the mouth lies at LIPS[2]
        light_from(p, out[0] if sign > 0 else out[1], np.array([1, .8, .3, 0, 0, 0, 0, 0])[i])
        out.append(p)
    return out


# ---------------------------------------------------------------- eyes
LID_AT = (-72, -52.3, -47, -38, -26, -13, 0, 13, 26, 38, 47, 52.3, 72)
lower_rim = lambda a: RIM * np.sqrt(np.maximum(1 - (np.asarray(a, float) / 53.0) ** 2, 0))


def eyes():
    out = []
    V, F, q = disc_cap(EYE, EYE_R + .0010, GAZE, UP, 62, 2, 14)
    p = Part('eye_iris', V, F, crease=90, tag='iris')
    k = 62 / RIM / (2 * 1.38)                                                                        # the picture of the iris ends at the lids, what lies further out is its dark rim
    p.uv = np.stack([.25 + q[:, 0] * k * .5556, .5 - q[:, 1] * k], 1)                               # round in the shader, whose iris is .20 wide and .36 high
    out.append(widen(p))
    up_edge = lambda a: min(lower_rim(a), 35 + .30 * a)                                              # a round opening, its top cut by the brow
    out.append(widen(lid('body', EYE, EYE_R, GAZE, UP, up_edge, 92, 72, 7, 2, .0050, tag='lid_up')))
    out.append(widen(lid('body', EYE, EYE_R, GAZE, UP, lambda a: -lower_rim(a), -88, 72, 8, 2, .0038, tag='lid_low', at=LID_AT)))
    for p in out[-2:]:
        p.ol[:] = 0.0                                                                                 # no ink line on the dark skin
    low = out[-1]
    low.N = unit(low.N * .25 + GAZE + UP * .45)                                                       # the ring of bare skin takes the light as the face around it does
    return out


BONES = dict(beak_up='Head', beak_low='Jaw', tongue='Jaw', lip_up='Head', lip_low='Jaw', sclera='Eye_R', iris='Eye_R', lid_up='EyelidUpper_R', lid_low='EyelidLower_R')


def mouth_line(y):
    """Height of the closed mouth at the side of the face."""
    return np.interp(y, [1.236, 1.2527, 1.299, 1.318, 1.3457, 1.364, 1.392, 1.411], [1.3355, 1.3362, 1.3355, 1.3317, 1.3262, 1.3214, 1.3165, 1.3040])


def jaw(P):
    """How far the skin follows the lower beak."""
    y, z = P[:, 1], P[:, 2]
    line = mouth_line(y)
    return smoothstep(1.224, 1.262, y) * smoothstep(line + .004, line - .010, z) * smoothstep(1.185, 1.265, z) * (np.abs(P[:, 0]) < .14)


# ---------------------------------------------------------------- ears and cheeks, cut out as they are drawn
#        outlines in pixels of the left view; third number: pixels from the middle of the front view (ears), metres from the middle (cheeks); the last ones lie in the head
EAR = ((404, 222, 88), (462, 185, 139), (511, 146, 165), (504, 167, 171), (548, 146, 188), (592, 103, 212), (628, 61, 230), (629, 108, 243), (614, 156, 243), (598, 188, 237), (645, 160, 254), (638, 204, 254),
       (620, 236, 246), (600, 256, 239), (622, 257, 250), (608, 287, 244), (566, 316, 222), (581, 323, 231), (553, 339, 214), (512, 343, 176), (482, 338, 134), (446, 304, 142), (424, 276, 136), (408, 248, 116))
EAR_ROOT = 19
EAR_IN = ((462, 226), (520, 186), (578, 134), (556, 226), (596, 212), (540, 276), (506, 312))
CHEEKS = ((405, 350, None), (444, 354, .176), (479, 373, .194), (462, 389, .184), (492, 394, .199), (514, 412, .207), (486, 434, .191), (508, 445, .202), (520, 466, .206), (472, 489, .188), (483, 503, .197), (478, 521, .200),
          (446, 512, .182), (430, 524, .180), (412, 508, .164), (400, 494, None), (401, 462, None), (409, 425, None), (411, 385, None))
CHEEKS_IN = ((446, 374), (456, 412), (456, 456), (436, 482))
BACK = .020                                           # the ears stand this much further back than drawn, behind the strap of the bridle
EAR_BOX, CHEEK_BOX = (376, 40, 660, 360), (296, 336, 536, 570)


def _between(edge, inner, reach=2.5):
    """Third number of places inside an outline, taken from its corners around them."""
    E, Q = np.asarray(edge, float), np.asarray(inner, float)
    w = 1 / np.maximum(np.linalg.norm(Q[:, None] - E[None, :, :2], axis=2), 1) ** reach
    return (w @ E[:, 2]) / w.sum(1)


def _chart(P, box, strip):
    """Places of the drawing in its part of the texture."""
    P, box = np.asarray(P, float), np.asarray(box, float)
    return np.array(strip[:2]) + (P[:, :2] - box[:2]) / (box[2:] - box[:2]) * (np.array(strip[2:]) - strip[:2])


def ears(strip):
    """The feathers of one ear as one thin piece, hollow side ahead."""
    from .collar import cutout
    E = np.array(EAR, float)
    I = np.column_stack([EAR_IN, _between(E[:EAR_ROOT + 1], EAR_IN)])
    n = unit([.72, .62, .30])
    at = lambda Q: np.column_stack([Q[:, 2] * S, 1.262 + (290 - Q[:, 0]) * S - BACK, 1.420 + (375 - Q[:, 1]) * S])
    flat = np.vstack([E, I])
    p, _ = cutout(at(E), at(I) + n * .013, flat[:, :2], n, _chart(flat, EAR_BOX, strip), tag='eartuft', quiet=range(EAR_ROOT + 1, len(E)))
    from .shapes import Shape
    k = (smoothstep(.060, .010, add_to(Shape(.05))(p.V)) * (p.N @ n > 0))[:, None]
    p.N = unit(p.N * (1 - k) + skin_way(p.V) * k)
    return p


def cheeks(strip):
    """The fluffy edge of the cheek: a fringe that begins on the skin behind the strap of the bridle and stands off from the neck."""
    from .collar import cutout
    yz = lambda Q: np.array([side(X, Y) for X, Y in np.asarray(Q)[:, :2].astype(float)])
    skin = on_skin(yz([q[:2] for q in CHEEKS]))
    E = np.array([(X, Y, skin[i] - .005 if x is None else x) for i, (X, Y, x) in enumerate(CHEEKS)])
    I = np.column_stack([CHEEKS_IN, np.maximum(_between(E, CHEEKS_IN), on_skin(yz(CHEEKS_IN)) + .010) + .006])
    at = lambda Q: np.column_stack([Q[:, 2], yz(Q)])
    flat = np.vstack([E, I])
    p, _ = cutout(at(E), at(I), flat[:, :2], unit([.90, .42, .06]), _chart(flat, CHEEK_BOX, strip), tag='cheeks', quiet=[i for i, q in enumerate(CHEEKS) if q[2] is None])
    return p


#        the single feathers of both: outline, direction, which of its sides are free (first and last corner of that part)
EAR_FEATHERS = (([(486, 300), (530, 304), (566, 314), (583, 322), (553, 341), (510, 345), (478, 335)], (.93, .37), (1, 5)), ([(470, 288), (536, 268), (580, 257), (625, 256), (609, 289), (566, 318), (520, 318), (480, 312)], (.97, -.12), (1, 6)),
                ([(480, 262), (540, 226), (596, 190), (648, 158), (640, 205), (621, 238), (600, 257), (545, 283), (490, 294)], (.86, -.50), (1, 7)),
                ([(400, 226), (440, 199), (470, 180), (506, 167), (549, 146), (593, 102), (629, 57), (631, 108), (615, 157), (598, 189), (560, 226), (516, 254), (470, 274), (430, 282), (406, 262)], (.80, -.60), (3, 12)),
                ([(424, 212), (463, 184), (513, 143), (506, 168), (484, 190), (446, 218)], (.80, -.60), (1, 4)))
CHEEK_FEATHERS = (([(330, 512), (376, 520), (392, 540), (357, 556), (320, 536)], (.10, 1.0), (1, 4)), ([(376, 508), (424, 516), (432, 535), (423, 552), (380, 541)], (.45, .89), (1, 4)),
                  ([(410, 476), (470, 486), (485, 503), (477, 522), (424, 523), (396, 506)], (.80, .60), (1, 4)), ([(420, 428), (486, 432), (510, 445), (523, 466), (472, 491), (420, 478)], (.98, .20), (1, 4)),
                  ([(420, 388), (464, 386), (494, 393), (517, 412), (486, 436), (424, 434)], (.99, .05), (1, 4)), ([(410, 352), (446, 352), (482, 373), (462, 391), (420, 392)], (.96, .26), (1, 4)))


#        small white feathers over the root of the ear, so that it grows out of the plumage of the head
EAR_ROOTS = tuple(([(x - .30 * l * c + .5 * w * s_, y - .30 * l * s_ - .5 * w * c), (x + .35 * l * c + .52 * w * s_, y + .35 * l * s_ - .52 * w * c), (x + .78 * l * c + .28 * w * s_, y + .78 * l * s_ - .28 * w * c), (x + l * c, y + l * s_),
                    (x + .78 * l * c - .30 * w * s_, y + .78 * l * s_ + .30 * w * c), (x + .35 * l * c - .52 * w * s_, y + .35 * l * s_ + .52 * w * c), (x - .30 * l * c - .5 * w * s_, y - .30 * l * s_ + .5 * w * c)], (c, s_), (1, 5))
                  for x, y, l, w, c, s_ in ((474, 210, 48, 30, .82, -.57), (484, 238, 50, 30, .88, -.47), (488, 268, 48, 30, .95, -.31), (486, 296, 46, 30, .98, -.10), (446, 212, 44, 30, .82, -.57), (456, 236, 46, 30, .88, -.47),
                                            (460, 264, 46, 30, .95, -.31), (460, 292, 42, 28, .98, -.05), (424, 226, 40, 28, .85, -.52), (430, 250, 42, 28, .90, -.43), (434, 276, 40, 28, .96, -.28)))


def draw_ears(shape):
    """White at the head, pale gold further out."""
    from .collar import feathers_of
    tone = lambda X, Y: 1 - smoothstep(18, 108, np.hypot(X - 412, (Y - 268) * 1.05))
    look = dict(tip=.05, side=.20, streak=.05, edge=.16, ink=.62, line=1.5, cast=.30, light=.30, reach=16)
    hard, soft = (feathers_of(shape, EAR_BOX, EAR_FEATHERS + EAR_ROOTS, tone, dict(look, **more)) for more in ({}, dict(side=.10, ink=.30, cast=.20, edge=.08)))
    Y, X = (np.indices(shape) + .5) / np.array(shape)[:, None, None]
    w = smoothstep(135, 80, np.hypot(EAR_BOX[0] + X * (EAR_BOX[2] - EAR_BOX[0]) - 408, EAR_BOX[1] + Y * (EAR_BOX[3] - EAR_BOX[1]) - 262))      # fainter lines at the root
    return tuple(a * (1 - w) + b * w for a, b in zip(hard, soft))


def draw_cheeks(shape):
    from .collar import feathers_of
    return feathers_of(shape, CHEEK_BOX, CHEEK_FEATHERS, lambda X, Y: np.ones_like(X), dict(tip=.08, side=.20, streak=.06, edge=.16, ink=.66, line=1.5, cast=.30, light=0.0, reach=13))


# ---------------------------------------------------------------- painting
def _rim(P):
    """Distance to the sharp rim of the brow, the place along it (0 at the beak, 1 behind the eye) and how far a place lies above it."""
    best, at, up = np.full(len(P), 1e9), np.zeros(len(P)), np.zeros(len(P))
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(CREASE, axis=0), axis=1))])
    for a, b, s0, s1 in zip(CREASE[:-1], CREASE[1:], s[:-1], s[1:]):
        f = np.clip((P - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        o = P - a - f[:, None] * (b - a)
        d = np.linalg.norm(o, axis=1)
        m = d < best
        best, at, up = np.where(m, d, best), np.where(m, (s0 + f * (s1 - s0)) / s[-1], at), np.where(m, o @ RISE, up)
    return best, at, up


def lid_look(k, v, u):
    """Mask and shades of a lid from its rim (v = 1/3) to the back: a dark line, then on the lower lid a pale golden ring of bare skin that ends in a thin line."""
    u, v = np.asarray(u, float)[None], np.asarray(v, float)[:, None]
    if k == 0:
        ink, shade = np.array([.17, .105, .09]), np.array([.62, .52, .48])
        t = ink + (shade - ink) * smoothstep(.62, .80, v)[..., None]
        t = t + (np.array(CORNER) - t) * (smoothstep(.24, .14, u) * np.ones_like(v))[..., None]                 # in the corner at the beak as the skin there
    else:
        a = -72 + 144 * u
        h = lower_rim(a) + np.maximum(v - 1 / 3, 0) * 1.5 * (88 - lower_rim(a))
        t = around_eye(EYE_R * np.sin(np.arccos(np.cos(np.radians(a)) * np.cos(np.radians(h)))))        # by the true angle to the middle of the eye
        t = t + (np.array(CORNER) - t) * (smoothstep(.31, .17, u) * smoothstep(.30, .60, t[..., 1] + .25))[..., None]      # the golden ring fades into the dark corner at the beak
    return np.tile([1.0, 0, 0, 0], (*t.shape[:2], 1)), t


def around_eye(r):
    """Shades around the eye by the distance to its axis (metres): a dark line, a pale golden ring of bare skin, a thin grey brown line, then the white of the face."""
    r = np.asarray(r, float)[..., None]
    t = np.array([.17, .105, .09]) * np.ones_like(r)
    for at, soft, colour in ((.0352, .0006, (.985, .90, .72)), (.0402, .0006, (.60, .51, .46)), (.0424, .0010, (.985, .97, .955))):
        t = t + (np.array(colour) - t) * smoothstep(at - soft, at + soft, r)
    return t


INK, TAN = (.56, .455, .41), (.945, .865, .74)
CORNER = (.345, .255, .225)                           # dark skin in the corner of the eye at the beak
#        lines of the face in the left view: points, width, strength
FOLDS = ((((182, 360), (183, 345), (186, 331), (200, 313), (226, 300)), 2.6, .62), (((156, 346), (153, 331), (160, 316)), 2.4, .40), (((309, 328), (320, 318), (333, 306)), 2.2, .40),
         (((332, 412), (360, 397), (377, 373), (396, 352), (432, 322)), 2.3, .42), (((240, 414), (252, 424), (270, 430)), 2.4, .34), (((252, 436), (274, 447), (298, 453)), 2.3, .30), (((322, 459), (334, 468), (349, 475)), 2.4, .40),
         (((232, 322), (262, 312), (300, 312)), 2.2, .18))
WEDGE = [(308, 335), (326, 347), (342, 355), (356, 351), (374, 343), (396, 338), (420, 328), (446, 313), (420, 319), (396, 326), (368, 330), (338, 331)]
FRONT_TUFTS = ((1542, 320), (1548, 334), (1556, 343), (1570, 348), (1577, 341), (1583, 329), (1585.5, 345), (1589, 359), (1597, 378), (1603, 396))
#        from here over there to there (degrees from the top, y), width, strength, colour
STROKES = (((20, 1.262), (29, 1.232), (29, 1.196), .0013, .34, INK), ((34, 1.262), (43, 1.236), (45, 1.204), .0013, .32, INK), ((10, 1.214), (15, 1.184), (12, 1.152), .0013, .32, INK),
           ((36, 1.222), (45, 1.186), (52, 1.140), .0042, .42, TAN), ((45, 1.226), (55, 1.190), (62, 1.144), .0046, .46, TAN), ((55, 1.214), (64, 1.182), (71, 1.142), .0042, .42, TAN),
           ((40, 1.206), (50, 1.172), (56, 1.136), .0016, .34, INK), ((51, 1.204), (60, 1.172), (66, 1.138), .0016, .32, INK))


def paint_face(c, wet=(.40, .16, .16)):
    """Calm white face with the few lines and shades of the drawing. c: the canvas of the body (cream = first colour of its mask)."""
    P = c.P
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    X, Y = 290 - (y - 1.262) / S, 375 - (z - 1.420) / S
    head = (y > 1.02) & (z > 1.20)
    side_ = head & (x > .020)
    tint = lambda k, colour: c.draw(np.where(head, k, 0), colour)
    k = SOCKET.dist(P)
    e = (P - EYE) @ GAZE
    r = np.linalg.norm((P - EYE) - e[:, None] * GAZE, axis=1)
    # the hollow around the eye: warm grey towards the beak
    q, u, over = _rim(P)
    below = np.where(q < .05, smoothstep(.0016, -.0010, over), 1)
    roof = np.maximum(smoothstep(-.64, -.80, c.N[:, 2]), smoothstep(.015, .020, q) * smoothstep(.60, .56, over / np.maximum(q, 1e-4)))      # the hollow reaches up behind the rim of the brow
    below = np.maximum(below, np.where(side_ & (y > 1.14) & (X < 322), roof, 0))
    bowl = head * smoothstep(.0095, .0030, np.abs(k)) * smoothstep(.150, .110, x) * (y > 1.17) * below
    fore = bowl * smoothstep(1.262, 1.318, y)
    c.tone[:] = c.tone * (1 - .75 * bowl[:, None]) + np.array([.93, .895, .875]) * .75 * bowl[:, None]
    tint(bowl * (.30 + .36 * fore) * smoothstep(1.385, 1.425, z), (.74, .65, .61))
    tint(smoothstep(.062, .044, r) * (e > .0) * bowl * .30, (.70, .60, .55))
    # the ring around the eye goes on from the lid on the skin
    o = P - EYE
    o = o - ((o @ ALONG) * (1 - 1 / WIDE))[:, None] * ALONG
    a = np.linalg.norm(o - (o @ GAZE)[:, None] * GAZE, axis=1)
    near = np.where(side_ & (o @ GAZE > 0) & (np.linalg.norm(o, axis=1) < .075), 1.0, 0)
    w = np.maximum(smoothstep(.0448, .0430, a) * smoothstep(.006, -.006, P[:, 2] - EYE[2] - .22 * (o @ ALONG)), smoothstep(.0358, .0346, a) * smoothstep(.0008, -.0008, over))      # above only the dark line, below the brow
    w = (near * w)[:, None]
    c.tone[:] = c.tone * (1 - w) + around_eye(a) * w
    # right before the eye, in the corner at the beak, the skin is dark and hides where the lids end
    w = np.where(side_ & (y > 1.20), smoothstep(23, 7, np.hypot((X - 283) * .88, (Y - 368) * np.where(Y > 368, 1.05, 1.5))), 0) * below * smoothstep(-.012, .002, -(o @ ALONG))
    c.tone[:] = c.tone * (1 - .92 * w[:, None]) + np.array(CORNER) * .92 * w[:, None]
    w = (near * below * smoothstep(.0460, .0385, a) * smoothstep(.008, .016, -(o @ ALONG)) * smoothstep(398, 380, Y))[:, None]      # and along the front of the iris as dark as its rim
    c.tone[:] = c.tone * (1 - w) + around_eye(0) * w
    # below the sharp rim of the brow all is dark; the rim itself is a thin line that runs out at both ends
    ends = smoothstep(0, .16, u) * smoothstep(.93, .70, u)
    lower = np.where((y > 1.14) & (q < .05), smoothstep(.020, .008, k), 0) * below
    tint(lower * smoothstep(.034, .004, q) * (.35 + .65 * ends), (.60, .52, .48))                      # the hollow is grey brown,
    w = .0088 * np.sin(np.pi * np.clip(.13 + .92 * u, 0, 1)) ** .8 * smoothstep(.95, .72, u)           # right below the rim runs a dark line that swells over the eye
    tint(lower * smoothstep(w + .0016, w - .0014, q) * smoothstep(.93, .80, u), (.20, .125, .11))
    tint(smoothstep(.0030, .0014, q) * np.minimum(.25 + .75 * ends, smoothstep(.90, .74, u)) * .90, (.26, .17, .15))
    # the groove between brow and forehead, folds behind the eye
    for line, w, a in FOLDS:
        tint(np.where(side_, pen(line, X, Y, w, 1.8), 0) * a, (.50, .40, .37))
    # below the tail of the brow a grey brown wedge runs out to the back, and a tan stroke below it
    d, t = to_line(WEDGE + WEDGE[:1], X, Y)
    tint(np.where(side_, smoothstep(-1.3, 1.3, np.where(inside(WEDGE, X, Y), d, -d)), 0) * (.90 - .62 * smoothstep(345, 425, X)), (.60, .535, .495))
    tint(np.where(side_, pen(((350, 375), (387, 360), (420, 336), (445, 313)), X, Y, 5.5, 3.0), 0) * .62, (.86, .80, .74))
    # dark in the corner of the eye towards the beak
    tint(np.where(side_, smoothstep(34, 6, np.hypot((X - 250) * .80, (Y - 366) * 1.5)), 0) * below * .72, (.56, .505, .475))
    # pointed white feathers of the forehead over the beak, grey between them
    Xf, Yf = 1542 + x / S, 376 - (z - 1.420) / S
    d, _ = to_line(FRONT_TUFTS, Xf, Yf)
    k = np.where(head & (y > 1.30) & (c.N[:, 1] > .10), smoothstep(-1.2, 1.2, np.where(inside(FRONT_TUFTS + ((1542, 420),), Xf, Yf), d, -d)), 0)
    tint(k * .80 * smoothstep(1.395, 1.42, z), (.83, .79, .77))
    # short strokes of feathers on the crown and the nape, golden ones lead into the ears; they lie along the head: degrees from the top, y
    a, flank = np.degrees(np.arctan2(x, z - 1.40)) * .0026, np.where(head & (z > 1.44), 1.0, 0)
    for (a0, y0), (a1, y1), (a2, y2), w, k, colour in STROKES:
        t = np.linspace(0, 1, 9)[:, None]
        line = ((1 - t) ** 2 * [a0, y0] + 2 * t * (1 - t) * [a1, y1] + t ** 2 * [a2, y2]) * [.0026, 1]
        tint(flank * pen(line, a, y, w, .0008) * k, colour)
    # the fringe of the cheek throws its shade on the neck; the throat lies in shade down to the first points of the neck
    free = [q[:2] for q in CHEEKS]
    far, _ = to_line(free, X, Y)
    out = side_ & ~inside(free, X, Y) & (X > 330) & (X > np.interp(Y, [350, 514], [411, 330]))
    tint(np.where(out, smoothstep(26, 2, far), 0) * .22, (.76, .69, .66))
    # the throat lies in a soft shade down to the first feathers of the neck
    front = np.where(head & (Y > 505) & (y > 1.13), smoothstep(1.318, 1.284, z), 0) * smoothstep(1.13, 1.19, y)
    tint(front * .55, (.83, .80, .79))
    # what lies behind the lips: dark red, seen only when the mouth opens
    line = mouth_line(y)
    half = np.interp(y, [1.240, 1.285, 1.330, 1.360], [0, .0052, .0066, .0100])                                                         # it narrows to nothing towards the corner of the mouth
    m = np.where(side_ & (y > 1.240) & (y < 1.375) & (x > .035), smoothstep(half + .0015, half - .0015, np.abs(z - line)) * smoothstep(1.243, 1.252, y), 0)
    q = np.where((y > 1.29) & (x < .10), MOUTH.dist(P), 1.0)
    m = (np.maximum(m, smoothstep(.0085, .0045, q)) * smoothstep(1.302, 1.309, z))[:, None]               # nothing of it below the chin
    c.mask[:] = c.mask * (1 - m)
    deep = smoothstep(1.350, 1.312, y)[:, None]
    c.tone[:] = c.tone * (1 - m) + (np.array([.78, .34, .33]) * (1 - deep) + np.asarray(wet) * deep) * m


MOUTH_EDGE = ((66, 590), (70.5, 545), (74, 526), (80.5, 515.5), (89, 508.5), (99, 505), (112, 504.6), (125, 503.4), (133.5, 498), (141.5, 490.5), (151.5, 484.6), (164, 481.2), (185, 479.6), (202, 475), (220, 470.5), (255, 467), (300.5, 467))
CERE = ((98, 383), (106, 384), (113.5, 388.5), (118.5, 397.5), (123.5, 409), (130.5, 418.5), (141, 427), (153, 435), (164, 444.5), (176, 456.5))
TOP = ((165, 345), (152, 347), (130, 353), (100, 375), (70, 400), (50, 425), (35, 460), (28, 490), (30, 520), (40, 550), (66, 586))
FLOOR = ((78, 526), (100, 530), (130, 528), (165, 519), (210, 511), (235, 512))


def paint_beak(A, T, u, v):
    """Beak and lips in the picture of the hard parts, as they are drawn. A: colours (G horn, B its light), T: shades that multiply them."""
    X = 290 - (SIDE['y'] + (u - SIDE['u']) / SIDE['s'] - 1.262) / S
    Y = 375 - (SIDE['z'] - (v - SIDE['v']) / SIDE['s'] - 1.420) / S
    on = (v < LIPS[2] - .008) & (u > .5)
    M = np.array(MOUTH_EDGE)
    lower = on & (Y > np.interp(X, M[:, 0], M[:, 1])) & (X > 72)
    up = on & ~lower
    def tint(k, colour):
        T[:] = T * (1 - np.clip(k, 0, 1)[..., None] * (1 - np.asarray(colour, float)))
    A[on, :3] = (0, 1, 0)
    T[on] = (.98, .965, .94)
    top, along = to_line(TOP, X, Y)
    edge, _ = to_line(MOUTH_EDGE, X, Y)
    # round: light along the ridge, deeper orange towards the cutting edge and the hook
    tint(up * smoothstep(34, 100, top) * .80, (.95, .90, .90))
    tint(up * smoothstep(36, 4, edge) * smoothstep(192, 140, X) * .70, (.84, .80, .84))
    tint(up * smoothstep(490, 578, Y) * smoothstep(104, 70, X) * .90, (.76, .71, .78))
    tint(up * smoothstep(9, 1, top) * .30, (.84, .74, .68))
    k = up * np.exp(-((top - 17) / 8.5) ** 2) * smoothstep(.10, .24, along) * smoothstep(.86, .60, along)
    A[..., 1] -= .85 * k
    A[..., 2] += .85 * k
    T[:] = T * (1 - k[..., None]) + np.array([1, 1, 1.0]) * k[..., None]
    # the cere: a thin line, a little lighter behind it
    d, _ = to_line(CERE, X, Y)
    tint(up * pen(CERE, X, Y, 1.7) * .70, (.50, .34, .24))
    # nostril: a pointed drop that falls to the back
    a, b = np.array([137.5, 401.5]), np.array([168.5, 421.0])
    q, l = (b - a) / np.linalg.norm(b - a), np.linalg.norm(b - a)
    t, w = ((X - a[0]) * q[0] + (Y - a[1]) * q[1]) / l, (X - a[0]) * -q[1] + (Y - a[1]) * q[0]
    hw = 5.7 * np.sin(np.pi * np.clip(t, 0, 1) ** .62) ** .8
    tint(up * smoothstep(hw + 5.0, hw + 1.0, np.abs(w)) * (t > -.1) * (t < 1.1) * .35, (.72, .58, .50))
    tint(up * smoothstep(hw + .9, hw - .9, np.abs(w)) * (t > 0) * (t < 1), (.24, .13, .10))
    # lower half: in the shade of the upper one
    f, _ = to_line(FLOOR, X, Y)
    tint(lower * 1.0, (.86, .80, .83))
    tint(lower * smoothstep(22, 3, edge) * .50, (.82, .74, .76))
    tint(lower * smoothstep(9, 1, f) * .35, (.82, .74, .74))
    tint(lower * smoothstep(150, 90, X) * .6, (.88, .84, .88))
    tint(on * smoothstep(3.0, 1.2, edge) * (X > 72) * (X < 210) * .85, (.34, .19, .13))
    # lips: a round wire with a dark line on both sides
    s, w = (u - LIPS[0]) / (LIPS[1] - LIPS[0]), (v - .5 * (LIPS[2] + LIPS[3])) / (.5 * (LIPS[3] - LIPS[2]))
    lip = (u > .5) & (v >= LIPS[2] - .008) & (v < .5)
    A[lip, :3] = (0, 1, 0)
    T[lip] = (.97, .93, .88)
    tint(lip * (v > .5 * (LIPS[2] + LIPS[3]) - 1) * smoothstep(.30, .05, s) * .5, (.92, .86, .84))
    tint(lip * smoothstep(-.35, -.95, w) * .50, (.84, .74, .72))                                         # w = -1 at the mouth
    tint(lip * smoothstep(-.72, -.90, w) * smoothstep(.20, .40, s), (.36, .21, .14))                       # further ahead the line is drawn on the beak
    tint(lip * smoothstep(.72, .92, w) * smoothstep(.30, .50, s), (.40, .24, .16))                       # the other edge has a line only where the lip lies on the face
