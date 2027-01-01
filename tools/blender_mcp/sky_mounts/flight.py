"""The four clips of a flying mount: standing, slow flight, fast flight, dive with a call.

A species gives its numbers in MOVE (defaults below); everything else is shared, so all flying mounts
move by the same rules: the body rises while the wings push down, the hand of the wing lags behind the
arm, the wing folds on its way up, the head stays calm and the tail follows late.
Leg angles are measured in the side plane of the body: 0 = straight down, 90 = forward, -90 = backward.
"""
import numpy as np
from .motion import Motion, about, X, Y, Z

# one wingbeat: top, middle of the stroke, bottom, early, middle and late recovery (parts of the beat)
BEAT = np.array([0, .18, .38, .52, .70, .87])
STROKE = dict(
    up=(38, 10, -28, -20, 10, 32), back=(4, -6, -14, 8, 24, 16), twist=(-2, -14, -6, 10, 18, 8),
    elbow=(4, 0, 6, 34, 46, 20), wrist=(4, 0, 8, 44, 60, 22), close=(0, -.05, .06, .40, .52, .16),
    bend=(4, 6, 0, -8, -8, 2), hand=(18, 12, -8, -20, -24, 2), flex=(2, 24, 12, -12, -16, -8),
    slot=(0, 0, 0, 24, 38, 14), wash=(-4, 8, 5, -4, -8, -6))
GLIDE = dict(up=9, back=9, twist=1, elbow=7, wrist=9, close=.06, bend=5, hand=4, flex=11, slot=0, wash=2)

DEFAULTS = dict(
    beat=STROKE, glide=GLIDE, reach=1.0,
    height=1.16, fast_height=1.06, heave=.045, pivot=(0, .20, .95),
    pitch=9.0, fast_pitch=-3.0,
    neck=('Neck_01', 'Neck_02', 'Neck_03'), neck_slow=(-3, -2, 0), neck_fast=(-18, -9, 6), head_slow=-2.0, head_fast=-6.0, hold=.45,
    tail=tuple('Tail_%02d' % (i + 1) for i in range(7)), tail_slow=(-44, -36, -27, -18, -10, -4, 2), tail_fast=(-28, -22, -16, -11, -7, -4, -2),
    tail_wave=(9, 14), tail_idle=12.0, tail_hangs=False,      # a tail of long hair hangs from its first joint: then the angles say how far each link is lifted
    front=('FrontThigh', 'FrontShin', 'FrontFetlock', 'FrontPastern'), rear=('RearThigh', 'RearShin', 'RearHock', 'RearPastern'),
    front_slow=(52, -34, -62, -70), rear_slow=(-6, -62, -34, -30), front_fast=(58, -52, -84, -92), rear_fast=(-48, -84, -86, -90),
    front_foot=('FrontFoot', None, 0), rear_foot=('RearFoot', None, 0), curl=(34, 48), grip=1.0,
    ears=8.0, wind=1.6, jaw=26.0, dive=26.0, rear_up=26.0)


def leaned(pose, root, degrees):
    """The same resting pose of a wing (`Flap.folded`), turned back around its root."""
    R = about(X, np.array([float(degrees)]))[0]
    turn = lambda v: tuple(R @ np.asarray(v, float))
    far = lambda p: root + R @ (np.asarray(p, float) - root)
    return dict(pose, E=far(pose['E']), W=far(pose['W']), **{n: turn(pose[n]) for n in ('hand', 'arm_n', 'fore_n', 'hand_n')}, fan=[(s, *turn(d)) for s, *d in pose['fan']])


class Flyer:
    def __init__(self, rig, wing, move):
        self.rig, self.wing, self.o = rig, wing, dict(DEFAULTS, **move)

    def moves(self):
        return {'anim_idle': self.idle(), 'anim_move_slow': self.slow(), 'anim_move_fast': self.fast(), 'anim_signature': self.signature()}

    def clips(self):
        self.motions = self.moves()
        if hasattr(self.wing, 'tie'):
            for m in self.motions.values():
                self.wing.tie(m)
        return {k: m.clip() for k, m in self.motions.items()}

    # ------------------------------------------------------------ building blocks
    def start(self, seconds):
        m = Motion(self.rig, seconds)
        m.flap = self.wing.flap(m)
        return m

    def body(self, m, lift, pitch, roll=0.0, surge=0.0, bend=0.0):
        """Whole body: lift in metres, pitch and roll in degrees around a point under the rider."""
        r = self.rig
        c = np.asarray(self.o['pivot'], float) - r.pos('Pelvis')
        R = about(X, np.broadcast_to(pitch, (m.n,))) @ about(Y, np.broadcast_to(roll, (m.n,)))
        m.set('Pelvis', R)
        m.move[:, r.idx['Pelvis']] = c - R @ c + np.stack(np.broadcast_arrays(0.0, surge, lift), -1)
        for k, n in enumerate(('Spine_01', 'Spine_02', 'Spine_03')):
            if np.any(bend):
                m.turn(n, x=np.broadcast_to(bend, (m.n,)) / 3)

    def level(self, m, bone, pitch, yaw=0.0, roll=0.0):
        """Turn a bone so that it stands at these angles in the world."""
        f = lambda a: np.broadcast_to(np.asarray(a, float), (m.n,))
        W = about(Z, f(yaw)) @ about(X, f(pitch)) @ about(Y, f(roll))
        A = m.acc(self.rig.names[self.rig.par[self.rig.idx[bone]]])
        m.set(bone, A.transpose(0, 2, 1) @ W)

    def head(self, m, turns, pitch, body=0.0, heave=0.0, yaw=0.0, roll=0.0):
        """Neck turns, minus the pitch of the body and part of its heave; the head keeps its angle in the world."""
        N, r = self.o['neck'], self.rig
        reach = max(r.pos('Head')[1] - r.pos(N[0])[1], .15)
        calm = -np.asarray(body, float) * .75 - np.degrees(np.asarray(heave, float) / reach) * self.o['hold']
        turns = np.asarray(turns, float)
        for k, n in enumerate(N):
            m.turn(n, x=turns[..., k] + calm / len(N), z=np.asarray(yaw, float) * .5 / len(N))
        self.level(m, 'Head', pitch, yaw, roll)

    def limb(self, m, names, angles, lag=0.0, splay=0.0, foot=None):
        """Links of a leg at these angles in the side plane of the body (frames x links or links)."""
        r = self.rig
        P = [r.pos(n + '_R') for n in names]
        kids = [i for i, p in enumerate(r.par) if p == r.idx[names[-1] + '_R'] and not r.socket[i]]
        P.append(r.p[kids[0]] if kids else P[-1] + [0, 0, -.05])
        A = np.broadcast_to(np.asarray(angles, float), (m.n, len(names)))
        last = np.zeros(m.n)
        for k, n in enumerate(names):
            d = P[k + 1] - P[k]
            turn = A[:, k] - np.degrees(np.arctan2(d[1], -d[2]))
            m.both(n, x=turn - last, y=splay if k == 0 else 0.0, lag=lag)
            last = turn
        if foot is not None:
            m.both(foot[0], x=np.broadcast_to(foot[1], (m.n,)) - 90 - last, lag=lag)

    def foot(self, name, k, sway):
        """Bone and angle of the foot in slow (1) or fast (2) flight. None: it goes with the pastern, as a hoof does."""
        f = self.o[name]
        return None if f[1] is None else (f[0], f[k] + sway)

    def curl(self, m, deg, lag=0.0):
        """Close the toes (degrees)."""
        for n, x in self.o.get('toes', ()):
            m.set(n + '_R', about(x, -np.broadcast_to(deg, (m.n,))))
            m.set(n + '_L', about(np.asarray(x) * [1, -1, -1], -np.broadcast_to(deg, (m.n,))))

    def trail(self, m, base, amp, yaw, late=.07, k=1, phase=0.0, against=None, shape=1.0):
        """Tail that follows late: base angles per link plus a wave that runs to the tip."""
        T = self.o['tail']
        if self.o['tail_hangs']:                                  # the hair has joints of its own that follow the first one
            for i, name in enumerate(T):
                w = 2 * np.pi * (k * m.t / m.L - late * i - phase)
                g = 1.0 if i == 0 else .35
                m.turn(name, x=-(np.asarray(base, float)[..., i] + .6 * amp * g * np.sin(w)), z=.5 * yaw * g * np.sin(w - 1.2))
            return
        n = len(T)
        i = np.arange(n)
        w = 2 * np.pi * (k * m.t[:, None] / m.L - late * i - phase)
        g = ((i + 1) / n) ** shape
        end = self.rig.pos(T[-1]) + (self.rig.R[self.rig.idx[T[-1]]][:, 1]) * .1
        base = np.asarray(base, float)
        m.aim(T, end, base + amp * g * np.sin(w), yaw * g * np.sin(w - 1.2), against)

    def stroke(self, m, t0, length, keys=None, gain=1.0):
        """Curves of one wingbeat as (times, values) per parameter."""
        keys = keys or self.o['beat']
        return {k: (t0 + BEAT * length, np.asarray(v, float)) for k, v in keys.items()}

    def wings(self, m, parts, soft=1.4, fold=None, k=0.0):
        """parts: list of (times, dict of values) in seconds, joined to one loop."""
        cur = {}
        for name in self.o['beat']:
            t = np.concatenate([np.atleast_1d(p[name][0]) for p in parts])
            v = np.concatenate([np.atleast_1d(p[name][1]) for p in parts])
            cur[name] = m.keys(t, v, soft=soft)
        cur['up'] = cur['up'] * self.o['reach']
        m.flap.apply(m.flap.pose(**cur), fold, k)
        m.wing = cur
        return cur

    def folded(self, m):
        return m.flap.folded(**self.o['fold'])

    def hold(self, t, **change):
        """One key with the glide pose, changed where given."""
        g = dict(self.o['glide'], **change)
        return {k: (np.array([t], float), np.array([v], float)) for k, v in g.items()}

    # ------------------------------------------------------------ clips
    def idle(self):
        """Standing with folded wings: breathing, a look to the side, the tail swings."""
        o, m = self.o, self.start(2.0)
        breath = m.wave(1.0, .05)
        sway = m.wave(1.0, .30)
        P = self.rig.idx['Pelvis']
        m.move[:, P] = np.stack([.005 * sway, 0 * sway, .0025 * breath - .008], 1)     # knees a little bent, so that the feet stay put
        m.turn('Pelvis', x=.10 * breath, y=.30 * sway)
        for n, a in (('Spine_02', .12), ('Spine_03', .20), ('Chest', .5)):
            m.turn(n, x=a * m.wave(1.0, .10))
        look = m.keys([0, .22, .46, 1.05, 1.32, 1.80], [0, 0, 1, 1.05, -.45, -.30], soft=3.0)
        nod = m.keys([0, .30, .46, 1.05, 1.32, 1.70], [0, -.6, .5, .3, -1.0, 0], soft=3.0)
        N = o['neck']
        for i, n in enumerate(N):
            m.turn(n, x=.55 * m.wave(1.0, .16 + .03 * i) + .8 * nod, z=o.get('look', 9.0) * .16 * look)
        m.turn('Head', x=-1.2 * m.wave(1.0, .2) + 1.0 * nod, z=o.get('look', 9.0) * .52 * look, y=-2.0 * look)
        for f in ('front', 'rear'):
            if o[f]:
                for s in 'RL':
                    m.plant(*(n + '_' + s for n in o[f][:3]))
        ear = m.keys([0, .55, .63, .74, .86, 1.5], [0, 0, 1, .2, 0, 0], soft=1.0)
        if 'Ear_R' in self.rig.idx:
            m.turn('Ear_R', x=o['ears'] * ear + 1.5 * breath)
            m.turn('Ear_L', x=o['ears'] * np.concatenate([np.roll(ear[:-1], 34), np.roll(ear[:-1], 34)[:1]]) + 1.5 * breath)
        # the tail swings to both sides and hangs straight again before the next round
        T = o['tail']
        for k, n in enumerate(T):
            g, l = (k + 1) / len(T) if not o['tail_hangs'] else (1.0 if k == 0 else .3), .05 * k
            swing = m.keys([0, .10 + l, .45 + l, .95 + l, 1.38 + l, 1.90], [0, 0, 1, -1, .28, 0], soft=2.5)
            m.turn(n, x=-o['tail_idle'] * .10 * g * swing ** 2, z=o['tail_idle'] * .42 * g * swing)
        # the wings rise a little with every breath
        fold = self.folded(m)
        fold['WingShoulder'] = about(Y, -.7 * m.wave(1.0, .08) - .7) @ fold['WingShoulder']
        fold['WingWrist'] = np.broadcast_to(fold['WingWrist'], (m.n, 3, 3)) @ about(self.wing.ez, 1.2 * m.wave(1.0, .18))
        m.flap.apply(m.flap.pose(), fold, 1.0)
        return m

    def slow(self):
        """One full wingbeat per second, nose slightly up, legs hanging relaxed."""
        o, m = self.o, self.start(1.0)
        self.wings(m, [self.stroke(m, 0, 1.0)])
        heave = -np.cos(2 * np.pi * (m.t - .06))
        pitch = o['pitch'] + 2.2 * np.sin(2 * np.pi * (m.t - .20))
        self.body(m, o['height'] + o['heave'] * heave, pitch, surge=.018 * np.sin(2 * np.pi * (m.t - .12)), bend=2.2 * np.sin(2 * np.pi * (m.t - .10)))
        self.head(m, o['neck_slow'], o['head_slow'] + 1.2 * m.wave(1.0, .30), pitch, o['heave'] * heave)
        s = lambda a, p: a * np.sin(2 * np.pi * (m.t - p))
        f, r = np.asarray(o['front_slow'], float), np.asarray(o['rear_slow'], float)
        if o['front']:
            self.limb(m, o['front'], f + np.stack([s(3.0, .30 + .05 * k) * (1 + .5 * k) for k in range(len(f))], 1), lag=.05, foot=self.foot('front_foot', 1, s(6, .5)))
        self.limb(m, o['rear'], r + np.stack([s(3.0, .34 + .05 * k) * (1 + .5 * k) for k in range(len(r))], 1), lag=.06, foot=self.foot('rear_foot', 1, s(6, .55)))
        self.curl(m, o['curl'][0] + s(6, .4))
        self.trail(m, o['tail_slow'], *o['tail_wave'], phase=.30)
        self.air(m, .45)
        return m

    def fast(self):
        """One deep stroke, then a long glide with quivering feather tips (two seconds)."""
        o, m = self.o, self.start(2.0)
        b = self.stroke(m, .06, .62)
        b = {k: (t[:-1], v[:-1]) for k, (t, v) in b.items()}
        q = lambda t, a: self.hold(t, up=o['glide']['up'] + a, hand=o['glide']['hand'] + a * .5, flex=o['glide']['flex'] + a)
        self.wings(m, [b, self.hold(.62, up=20, back=12, elbow=20, wrist=24, close=.18, hand=-4, flex=-2, slot=8), q(.86, 3), q(1.20, -2), q(1.52, 2), q(1.78, 5)])
        m.flap.quiver(m.keys([0, .75, .95, 1.70, 1.85], [0, 0, 1, 1, 0], soft=3))
        lift = m.keys([0, .12, .42, .80, 1.15, 1.50, 1.80], [-.35, -.9, 1.0, .35, -.25, .10, -.15], soft=4)
        pitch = o['fast_pitch'] + m.keys([0, .12, .36, .72, 1.1, 1.6], [0, -.8, 2.4, .4, -.6, .3], soft=4)
        self.body(m, o['fast_height'] + o['heave'] * 1.2 * lift, pitch, roll=1.2 * m.wave(1.0, .35), surge=.02 * m.keys([0, .3, .9, 1.5], [-.4, 1, .2, -.2], soft=4), bend=1.6 * m.keys([0, .15, .40, .85], [0, -1, 1, 0], soft=4))
        self.head(m, o['neck_fast'], o['head_fast'] + .8 * m.wave(1.0, .1), pitch, o['heave'] * lift)
        s = lambda a, p, k=1: a * np.sin(2 * np.pi * (k * m.t / m.L - p))
        f, r = np.asarray(o['front_fast'], float), np.asarray(o['rear_fast'], float)
        if o['front']:
            self.limb(m, o['front'], f + np.stack([s(1.6, .30 + .05 * k) * (1 + .5 * k) for k in range(len(f))], 1), lag=.07, foot=self.foot('front_foot', 2, s(4, .5)))
        self.limb(m, o['rear'], r + np.stack([s(2.0, .34 + .05 * k) * (1 + .5 * k) for k in range(len(r))], 1), lag=.09, foot=self.foot('rear_foot', 2, s(4, .55)))
        self.curl(m, o['curl'][1] + s(4, .4))
        self.trail(m, o['tail_fast'], .7 * o['tail_wave'][0], .8 * o['tail_wave'][1], phase=.20, late=.055)
        self.air(m, 1.0)
        return m

    def signature(self):
        """Wings high, a dive with wings swept back (`stoop`), then up with spread wings, claws first and a call."""
        o, m = self.o, self.start(2.0)
        K = lambda t, v, soft=2.5: m.keys(t, v, soft=soft)
        dive, up = o['dive'], o['rear_up']
        pitch = K([0, .16, .46, .78, 1.06, 1.30, 1.60, 1.86], [o['pitch'], o['pitch'] + 6, -dive, -dive * .9, up * .75, up, up * .72, o['pitch'] + 2], 4)
        lift = o['height'] + K([0, .18, .50, .86, 1.10, 1.40, 1.70], [0, .07, -.12, -.40, -.30, .10, .07], 4)
        fold = K([0, .20, .44, .80, .98, 1.10], [0, .10, 1, 1, .22, 0], 2.0)
        self.body(m, lift, pitch, bend=K([0, .2, .5, .95, 1.25, 1.7], [0, 2, -3, 1, 5, 2], 4))
        g = lambda t, **c: self.hold(t, **c)
        b1, b2 = o.get('rise_back', (10, 14))        # how far the arm swings back while it rises beside the rider
        self.wings(m, [g(0, up=16, hand=8), g(.16, up=36, hand=16, flex=0, back=2, elbow=3, wrist=3, close=0),
                       g(.44, up=20, back=26, elbow=40, wrist=48, close=.6), g(.80, up=16, back=26, elbow=40, wrist=48, close=.6),
                       g(1.02, up=38, hand=16, flex=4, back=6, elbow=6, wrist=6, close=0, twist=6), g(1.16, up=38, hand=20, flex=-6, back=0, elbow=0, wrist=0, close=-.05, twist=0),
                       g(1.34, up=6, hand=10, flex=24, back=-6, elbow=0, wrist=0, close=-.05, twist=-14, wash=8), g(1.50, up=-22, hand=-6, flex=10, back=-10, elbow=6, wrist=8, close=.05, twist=-4),
                       g(1.66, up=-8, hand=-22, flex=-12, back=b1, elbow=32, wrist=42, close=.4, twist=12, slot=26), g(1.83, up=10, hand=-6, flex=-4, back=b2, elbow=22, wrist=26, close=.25, twist=8, slot=16)],
                   fold=m.flap.folded(**o.get('stoop', o['fold'])), k=fold)
        # head: looks into the dive, then calls with the neck stretched
        call = K([0, .98, 1.10, 1.48, 1.62], [0, 0, 1, .9, 0], 1.6)
        neck = np.stack([K([0, .2, .5, .85, 1.12, 1.5], [a, a + 4, b, b, c, c]) for a, b, c in zip(o['neck_slow'], o['neck_fast'], o.get('neck_call', (2, 3, 2)))], 1)
        self.head(m, neck, K([0, .2, .5, .85, 1.12, 1.45, 1.75], [o['head_slow'], 4, -dive * .85, -dive * .6, 14, 12, 0], 3) + call * 1.2 * np.sin(2 * np.pi * 14 * m.t), pitch)
        m.turn('Jaw', x=-o['jaw'] * call)
        if o['front']:
            f = [K([0, .22, .46, .82, 1.08, 1.45, 1.72], [a, a, b, b, c, c - 4, a], 2.5) for a, b, c in zip(o['front_slow'], o['front_fast'], o['front_call'])]
            n, a, b = o['front_foot']
            self.limb(m, o['front'], np.stack(f, 1), lag=.03, foot=a if a is None else (n, K([0, .3, .5, .85, 1.08, 1.5, 1.75], [a, a, b, b, o['foot_call'], o['foot_call'] - 6, a])))
        r = [K([0, .22, .46, .82, 1.10, 1.45, 1.75], [a, a, b, b, c, c, a], 2.5) for a, b, c in zip(o['rear_slow'], o['rear_fast'], o['rear_call'])]
        n, a, b = o['rear_foot']
        self.limb(m, o['rear'], np.stack(r, 1), lag=.04, foot=a if a is None else (n, K([0, .3, .5, .85, 1.12, 1.5], [a, a, b, b, a, a])))
        self.curl(m, o['grip'] * K([0, .3, .5, .85, 1.02, 1.12, 1.45, 1.70], [34, 38, 52, 50, 4, -10, 2, 30], 1.6))
        T = len(o['tail'])
        lag = lambda k: .035 * k
        base = np.stack([m.keys([0, .22, .52, .88, 1.16, 1.5, 1.8], [a, a - 6, b + dive * .55, b + dive * .4, a - 14, a - 10, a], lag(k), 3) for k, (a, b) in enumerate(zip(o['tail_slow'], o['tail_fast']))], 1)
        self.trail(m, base, .6 * o['tail_wave'][0], .8 * o['tail_wave'][1], phase=.1)
        self.air(m, .5 + .5 * fold)
        return m

    def air(self, m, k):
        """Ears and tufts lie back in the wind and tremble."""
        if 'Ear_R' in self.rig.idx:
            a = -self.o['ears'] * self.o['wind'] * np.broadcast_to(k, (m.n,))
            q = np.sin(2 * np.pi * np.round(6 * m.L) / m.L * m.t)
            m.both('Ear', x=a + 1.5 * q * k)
