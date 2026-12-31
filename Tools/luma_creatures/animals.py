"""Nami and her friends, described in clay after the athlete's own drawings. `python3 animals.py <folder> [names]`."""
import sys, os
from kit import *

ALL = {}
def animal(f): ALL[f.__name__] = f; return f
CREAM, INK, GOLD = rgb('FFF1CF'), rgb('0E1B1E'), rgb('E5AA34')

def gold(P, N, a=0, b=0): t = _tiles(P); return mix(GOLD * .82, rgb('F7CF63'), t)
def _tiles(P, k=46): x, y = P[:, 0] * k, P[:, 1] * k; j = _hh(np.floor(x), np.floor(y)); e = np.maximum(np.abs(x % 1 - .5), np.abs(y % 1 - .5)); return np.clip(.25 + .75 * j - .5 * ss(.40, .5, e), 0, 1)
def _hh(x, y): v = np.sin(x * 127.1 + y * 311.7) * 43758.5453; return v - np.floor(v)
def blush(c, P, x, y, r, col=rgb('F29A86'), k=.55):
    d = np.hypot((np.abs(P[:, 0]) - x) / r, (P[:, 1] - y) / (r * .72)); return mix(c, col, (1 - ss(.35, 1, d)) * k * (P[:, 2] > 0))

def four_legs(B, fore, hind, x=(.155, .17), paw=(.082, .062, .105), r=(.115, .085, .066), top=(.56, .58), knee=.33, scale=1., tag=''):
    """Four legs with paws, stood at `fore` and `hind` along the body."""
    s = scale
    for q, k in (('L', 1), ('R', -1)):
        a, h = x[0] * k, x[1] * k; f = fore; g = hind; sd = k
        B.bone('fu' + q, 'chest', (a, top[0] * s, f), 'fu', sd); B.bone('fl' + q, 'fu' + q, (a, knee * s, f - .05 * s), 'fl', sd); B.bone('fp' + q, 'fl' + q, (a, .09 * s, f), 'fp', sd)
        B.bone('hu' + q, 'pelvis', (h, top[1] * s, g), 'hu', sd); B.bone('hl' + q, 'hu' + q, (h * 1.05, knee * s, g + .07 * s), 'hl', sd); B.bone('hm' + q, 'hl' + q, (h * 1.05, .19 * s, g - .10 * s), 'hm', sd); B.bone('hp' + q, 'hm' + q, (h * 1.05, .07 * s, g - .05 * s), 'hp', sd)
        B.add('fu' + q, cap((a, top[0] * s + .02, f - .01), (a, knee * s + .01, f - .05 * s), r[0], r[1]), .06, 'fore'); B.add('fl' + q, cap((a, knee * s + .01, f - .05 * s), (a, .10 * s, f), r[1] * .97, r[2]), .03, 'fore'); B.add('fp' + q, ell((a, paw[1], f + .035 * s), paw), .03, 'paw')
        B.add('hu' + q, ell((h * .97, (top[1] - .08) * s, g + .02 * s), (r[0], .20 * s, .19 * s)), .06, 'hind'); B.add('hu' + q, cap((h, (top[1] - .08) * s, g + .02 * s), (h * 1.05, knee * s, g + .07 * s), r[0] * 1.12, r[1] * 1.1), .04, 'hind')
        B.add('hl' + q, cap((h * 1.05, knee * s, g + .07 * s), (h * 1.05, .19 * s, g - .10 * s), r[1] * 1.08, r[2] * .88), .03, 'hind'); B.add('hm' + q, cap((h * 1.05, .19 * s, g - .10 * s), (h * 1.05, .075 * s, g - .05 * s), r[2] * .88, r[2] * .88), .03, 'hind'); B.add('hp' + q, ell((h * 1.05, paw[1], g - .005 * s), paw), .03, 'paw')

def trunk(B, pelvis=(0, .62, -.38), spine=(0, .64, -.10), chest=(0, .66, .18), neck=(0, .80, .34), head=(0, .98, .46)):
    B.bone('pelvis', None, pelvis, 'root'); B.bone('spine', 'pelvis', spine, 'spine'); B.bone('chest', 'spine', chest, 'chest'); B.bone('neck', 'chest', neck, 'neck'); B.bone('head', 'neck', head, 'head')

def lies(B, tails=None, face=(0, 1.0, .98)):
    """Which way the fur lies on something with four legs."""
    def lie(P, N, near):
        o = np.tile(V(0, -.25, -1.), (len(P), 1)); c = V(*face)
        for t in np.unique(near):
            q = near == t
            if t.startswith('head'): o[q] = P[q] - c + V(0, 0, -.15)
            elif t.startswith('ear'): o[q] = np.stack([np.sign(P[q, 0]) * .25, np.ones(q.sum()), -.1 * np.ones(q.sum())], 1)
            elif t.startswith('tail') and tails is not None: k = min(len(tails) - 2, int(t[4:] or 0)); o[q] = V(*tails[k + 1]) - V(*tails[k])
            elif t in ('fore', 'hind', 'paw', 'arm'): o[q] = V(0, -1, -.12)
            elif t == 'neck': o[q] = V(0, -.8, -.5)
        return o
    return lie

def held(B, x, y, z, a=.97):
    """Where something has to be at rest to end up `y` above and `z` before the chest once it sits up."""
    return B.bones[B.ix['chest']][4] + V(x, y * np.cos(a) - z * np.sin(a), y * np.sin(a) + z * np.cos(a))
def moved(f, by): return lambda P: f(P - V(*by))
def union(*fs): return lambda P: np.min([f(P) for f in fs], 0)
def melt(k, *fs):
    def f(P):
        d = fs[0](P)
        for g in fs[1:]: d = smin(d, g(P), k)
        return d
    return f
SHEET = [os.path.join(os.environ.get('LUMA_SHEETS', '/tmp'), f'sheet{i}.png') for i in range(3)]
def picture(n):
    """One of the athlete's own three sheets of drawings, read at its own points."""
    a = Art(SHEET[n], [(0, 0), (1, 0), (0, 1), (1, 1)], [(0, 0), (1, 0), (0, 1), (1, 1)]); return lambda x, y: a(x, y)
def blossom(B, at, r, bone, out, petals=rgb('F7A8A0'), heart=rgb('F3B53A'), n=5, thick=.018):
    """A flower worn on the head or the tail."""
    at, out = V(*at), nz(out); a = nz(np.cross(out, V(0, 1, .1))); b = np.cross(out, a); lo, hi = at - r * 1.3, at + r * 1.3
    def one(i): t = 2 * np.pi * i / n; d = a * np.cos(t) + b * np.sin(t); return leaf(at + d * r * .05, at + d * r + out * r * .14, r * .50, thick, out, -.25, .7)
    ps = [one(i) for i in range(n)]
    def paint(P, N): d = np.linalg.norm((P - at) - ((P - at) @ out)[:, None] * out, axis=1) / r; return mix(mix(petals * .86 * np.ones((len(P), 1)), np.minimum(petals * 1.12 + .05, 1), ss(.25, .8, d)), petals * .62, ss(.90, 1.0, d))
    B.solid('skin', union(*ps), lo, hi, r / 14, bone, paint, faces=700); B.solid('gloss', ell(at + out * thick * 1.6, (r * .22,) * 3), at - r * .5, at + r * .5, r / 16, bone, heart, faces=120)
def feeler(B, name, parent, pts, r, col, ball=0, glow=rgb('FFE27A'), side=0):
    """A feeler that trembles, with or without a light at its end."""
    B.chain(name, parent, pts, 'ear', side, stiff=160, damp=7, blow=10); n = len(pts) - 1; lo, hi = np.min(pts, 0) - .1 - ball, np.max(pts, 0) + .1 + ball
    for i in range(n): B.solid('gloss', cap(pts[i], pts[i + 1], r, r * .9), np.minimum(pts[i], pts[i + 1]) - .06, np.maximum(pts[i], pts[i + 1]) + .06, max(.010, r * .8), f'{name}{i}', col, faces=70)
    if ball: B.solid('glow', ell(pts[-1], (ball,) * 3), V(*pts[-1]) - ball * 1.5, V(*pts[-1]) + ball * 1.5, ball / 4, f'{name}{n - 1}', glow, faces=160)

@animal
def nami():
    B = Body('nami', tall=1.95, reach=2.35, period=1, wag=.13, wagrate=1.7, ink='0A1E20', iris='E8A02E'); rng = np.random.default_rng(7)
    trunk(B); T = [(0, .70, -.60), (0, .74, -.86), (0, .98, -1.12), (0, 1.32, -1.20), (0, 1.62, -1.08), (0, 1.72, -.86)]
    for s, x in (('L', 1), ('R', -1)): B.bone('ear' + s, 'head', (.20 * x, 1.32, .45), 'ear', x, 0, (.46 * x, 1.94, .36), 420, 15, 0, 10)
    B.chain('tail', 'pelvis', T, stiff=300, damp=12, blow=14)
    four_legs(B, .27, -.40)
    B.add('pelvis', ell((0, .60, -.40), (.235, .235, .27))); B.add('spine', ell((0, .61, -.10), (.215, .215, .30)), .12); B.add('chest', ell((0, .62, .20), (.225, .25, .25)), .12); B.add('chest', ell((0, .66, .36), (.15, .19, .14)), .09)
    B.add('neck', cap((0, .74, .28), (0, 1.0, .44), .19, .19), .10); B.add('head', ell((0, 1.13, .50), (.40, .315, .345)), .07)
    for x in (1, -1):
        B.add('head', ell((.20 * x, 1.02, .62), (.215, .175, .20)), .10)
        for yy, ln in ((1.02, .55), (.94, .52), (1.09, .51)): B.add('head', cap((.27 * x, yy + .02, .50), (ln * x, yy - .09, .38), .115, .012), .05)
    B.add('head', cap((0, 1.0, .72), (0, .985, .93), .150, .078), .11); B.add('head', cap((0, .935, .74), (0, .905, .895), .085, .070), .05); B.add('head', cap((0, 1.40, .50), (0, 1.47, .42), .05, .01), .06)
    ears = {}
    for s, x in (('L', 1), ('R', -1)): e = leaf((.225 * x, 1.27, .44), (.50 * x, 2.02, .34), .275, .034, (0, .1, 1), -.42, .30, .80); ears[x] = e.frame; B.add('ear' + s, e, .045, 'ear')
    R = [.090, .19, .30, .34, .29, .17]; fl = (1.28, 1, 1)
    for i in range(5): B.add(f'tail{i}', cap(T[i], T[i + 1], R[i], R[i + 1], fl), .09 if i else .06, f'tail{i}')
    foam = []
    for y, z, r in ((1.30, -1.45, .10), (1.46, -1.42, .12), (1.62, -1.36, .13), (1.77, -1.25, .14), (1.88, -1.10, .14), (1.92, -.93, .135), (1.86, -.77, .12), (1.75, -.66, .10), (1.63, -.61, .075), (1.53, -.60, .05), (1.22, -1.44, .07)):
        b = 4 if y > 1.6 and z > -1.25 else 3; foam.append((0, y, z, r, b))
        for x in (1, -1):
            for _ in range(2): foam.append((x * rng.uniform(.10, .20), y + rng.uniform(-.09, .03), z + rng.uniform(-.05, .08), r * rng.uniform(.5, .8), b))
    for x in (1, -1):
        for y, z, r in ((1.10, -1.02, .085), (1.13, -1.13, .10), (1.08, -1.24, .085), (1.05, -.94, .055)): foam.append((x * .205, y, z, r, 2))
    for x, y, z, r, b in foam: B.add(f'tail{b}', ell((x, y, z), (r * .95, r, r * 1.05)), .045, 'foam')
    for x in (-.13, -.045, .045, .13):
        for y, z, dy, dz, r in ((1.80, -.70, -.17, .10, .050), (1.88, -.86, -.10, .20, .052), (1.62, -.66, -.13, .07, .040)):
            y += rng.uniform(-.03, .03); B.add('tail4', rope([(x, y, z), (x * 1.15, y + dy * .6, z + dz), (x * 1.15, y + dy, z + dz * .75)], [r, r * .62, r * .22]), .03, 'foam')
    green, deep, sage, blue = rgb('1F5D49'), rgb('0F352D'), rgb('9EC378'), rgb('1C3C7C')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); jag = (st - .5) * .05 + (st2 - .5) * .05; c = mix(np.tile(green, (len(P), 1)), deep, ss(.35, .9, st) * .55); c = mix(c, rgb('3B805C'), ss(.72, .95, st2) * .55); plain = c
        bib = (1 - ss(.10, .15, ax + jag)) * ss(.30, .36, z + jag) * (1 - ss(.82, .88, y)) * ss(.36, .44, y); belly = ss(.25, .6, -N[:, 1] + jag * 3) * (1 - ss(.13, .19, ax)) * ss(.36, .42, y) * (1 - ss(.70, .75, y))
        t1, t2 = y - (.70 + .10 * np.sin(z * 7 + .6)), y - (.56 + .09 * np.sin(z * 6.6 + 1)); torso = 1 - ss(.80, .88, y)
        lines = (1 - ss(.016, .034, np.abs(t1) + jag * .5)) * ss(-.62, -.5, z) * (1 - ss(-.02, .10, z)) + (1 - ss(.014, .030, np.abs(t2) + jag * .5)) * ss(-.60, -.5, z) * (1 - ss(-.20, -.08, z))
        c = mix(c, sage, np.clip(lines, 0, 1) * ss(.10, .16, ax) * torso); c = mix(c, CREAM, np.maximum(bib, belly) * (.80 + .2 * st)); c = mix(c, deep * .85, 1 - ss(.10, .17, y + jag))
        ew = w.get('ear', 0); head = (y > .80) & (z > .02) & (ew < .6)
        hood = 1.075 + .10 * ss(.05, .22, ax) - .055 * ss(.20, .36, ax); point = ss(.062, .030, ax - (y - 1.03) * .55) * (y > 1.035); mask = (1 - ss(-.012, .016, y - hood + jag * .8)) * ss(.36, .47, z + jag * 2) * ss(.84, .90, y) * (1 - point)
        c = mix(c, CREAM * (.93 + .10 * st)[:, None], mask * head); brow = 1 - ss(.75, 1.1, np.hypot((ax - .165) / .085, (y - 1.315) / .034) + jag * 3); c = mix(c, sage, brow * (z > .55) * head)
        for sx in (1, -1):
            b, side, up, o, L, W = ears[sx]; q = P - b; v, u = (q @ up) / L, q @ side; half = W * np.clip(1 - np.clip(v, 0, 1) ** 2.1, 0, 1) ** .80 * (.55 + .45 * np.sqrt(np.clip(v, 0, 1)) + .35 * v * (1 - v)) + .02
            front = ss(0, .35, N @ o); rim = np.clip(ss(.68, .78, np.abs(u) / half + jag) + ss(.72, .80, v + jag), 0, 1); sp = spiral(u * sx, (v - .40) * L, .150, 2.3, .27); g = gold(P, N); back = mix(plain, g, ss(.62, .80, v + jag))
            c = mix(c, mix(back, mix(np.tile(deep * .82, (len(P), 1)), g, np.maximum(sp, rim)), front), ss(.45, .75, ew) * ss(.02, .10, v) * (x * sx > 0))
        tl = sum(w[k] for k in w if k.startswith('tail')) + w['foam']; s, a = st, st2
        t = mix(np.tile(blue, (len(P), 1)), rgb('0E2050'), ss(.45, .8, noise(z * 60 + y * 20, y * 5 + z * 3))); t = mix(t, rgb('6C9ACB'), ss(.66, .74, st2) * .8); t = mix(t, rgb('EDEDDB'), ss(.80, .85, st) * .8)
        fo = mix(np.tile(rgb('FBF4DF'), (len(P), 1)), rgb('B3C9DB'), ss(.25, -.5, N[:, 1]) * .65); t = mix(t, fo, ss(.35, .6, w['foam'])); return mix(c, t, ss(.35, .65, tl + jag))
    def length(P, near):
        x, y, z = P.T; L = np.full(len(P), .062); L[y > 1.36] = .014; L *= 1 - .6 * np.clip((.20 - y) / .12, 0, 1); L[z < -.72] = .050; L[(z < -.55) & (y > 1.25)] = 0
        e = np.linalg.norm((np.stack([np.abs(x), y, z], 1) - V(.205, 1.115, .80)) / V(.155, .175, .20), axis=1); L *= ss(.85, 1.35, e); L *= np.where(np.linalg.norm((P - V(0, 1.0, .92)) / V(.20, .14, .14), axis=1) < 1, .15, 1); return L * np.where(np.abs(x) > .36, 1.5, 1)
    B.paint, B.fur, B.lie = paint, length, lies(B, T); B.faces = 9500; B.hairs = 5200
    B.eyes(.192, 1.115, .78, .134, .156); B.patch('mouth', (0, .905, .93), (0, -.12, 1), .150, .110, 'head', (0, 1, .12), .020)
    nose = ell((0, 1.030, 1.003), (.046, .034, .030)); B.solid('gloss', nose, (-.08, .97, .94), (.08, 1.09, 1.06), .012, 'head', rgb('14181B'))
    c, axis = V(0, .835, .335), nz((0, .86, .50))
    def scarf(P): q = P - c; h = q @ axis; r = np.linalg.norm(q - h[..., None] * axis, axis=-1); d = np.sqrt((r - .222) ** 2 + (h * .62) ** 2) - .038; f = P - V(0, .715, .530); t = np.maximum(np.abs(f[..., 0]) * .80 + (-f[..., 1]) * .58 - .115, np.maximum(f[..., 1] - .075, np.abs(f[..., 2] - .10 * f[..., 1] + .55 * f[..., 0] ** 2) - .022)); return smin(d, t, .035)
    red = lambda P, N: mix(rgb('D9462A') * np.ones((len(P), 1)), rgb('A32A1B'), ss(.5, .85, noise(P[:, 0] * 30 + P[:, 2] * 20, P[:, 1] * 26)) * .7)
    B.solid('skin', scarf, (-.36, .45, .0), (.36, 1.12, .72), .026, {'neck': .7, 'chest': .3}, red, faces=1500)
    B.chain('knot', 'neck', [(0, .90, .125), (.03, .88, .02), (.05, .84, -.09), (.06, .78, -.19)], 'hair', stiff=70, damp=6, fall=5, blow=26)
    for j, dx in enumerate((-.05, .06)):
        B.solid('skin', rope([(dx * .3, .90, .13), (dx, .88 - j * .02, .02), (dx * 1.6, .84 - j * .05, -.09), (dx * 1.9, .78 - j * .07, -.20)], [.022, .040, .044, .010]), (-.2, .6, -.3), (.2, 1., .2), .022, {'knot0': .3, 'knot1': .4, 'knot2': .3}, red, faces=260)
    for x in (1, -1):  # Two small weights, and a heart, for when they are wanted.
        w = lambda P, x=x: np.minimum(cap((x * .155 - .13, .055, .33), (x * .155 + .13, .055, .33), .020, .020)(P), np.minimum(cap((x * .155 - .15, .055, .33), (x * .155 - .09, .055, .33), .062, .062)(P), cap((x * .155 + .09, .055, .33), (x * .155 + .15, .055, .33), .062, .062)(P)))
        B.solid('gloss', w, (x * .155 - .25, -.05, .22), (x * .155 + .25, .16, .44), .022, 'fpL' if x > 0 else 'fpR', rgb('E0705A'), prop=1, faces=420)
    hrt = lambda P: smin(smin(ell((.052, .64, .60), (.070, .068, .045))(P), ell((-.052, .64, .60), (.070, .068, .045))(P), .02), cap((0, .60, .60), (0, .525, .60), .060, .012, (1, 1, 1.4))(P), .05)
    at = held(B, 0, .02, .40); B.solid('gloss', moved(turned(hrt, (0, .60, .60), .97), at - V(0, .60, .60)), at - .2, at + .2, .020, 'chest', rgb('E0503A'), prop=2, faces=500)
    return B


@animal
def hana():
    B = Body('hana', tall=1.30, reach=1.25, hop=1, period=1.0, wag=.08, wagrate=3, ink='4A3026', iris='8A4E22', eyedark=.55)
    trunk(B, (0, .40, -.24), (0, .43, -.06), (0, .43, .12), (0, .54, .20), (0, .70, .26)); four_legs(B, .16, -.24, (.095, .135), (.066, .048, .098), (.085, .064, .054), scale=.66)
    B.add('pelvis', ell((0, .37, -.25), (.215, .235, .25))); B.add('spine', ell((0, .40, -.05), (.185, .20, .24)), .10); B.add('chest', ell((0, .41, .12), (.165, .185, .17)), .10); B.add('neck', cap((0, .50, .17), (0, .72, .26), .135, .15), .08)
    B.add('head', ell((0, .93, .29), (.335, .295, .305)), .06); B.both('head', lambda x: ell((.145 * x, .845, .42), (.165, .135, .15)), .08); B.add('head', ell((0, .845, .545), (.085, .062, .075)), .06)
    B.bone('tail0', 'pelvis', (0, .42, -.46), 'tail', 0, 0, (0, .47, -.62), 260, 10); B.add('tail0', ell((0, .45, -.53), (.105, .105, .10)), .03, 'tail'); leaves = {}
    for s, x in (('L', 1), ('R', -1)):
        pts = [(.20 * x, 1.13, .24), (.36 * x, 1.00, .25), (.46 * x, .74, .27), (.55 * x, .40, .30)]; B.chain('ear' + s, 'head', pts, 'ear', x, stiff=150, damp=9, fall=3, blow=16); e = leaf((.21 * x, 1.17, .23), (.575 * x, .36, .30), .185, .026, (.30 * x, .25, 1), -.30, .85); leaves[x] = e.frame
        for i, (a, b) in enumerate(((0, .34), (.34, .68), (.68, 1))): B.add(f'ear{s}{i}', within(e, a, b), .02, 'ear')
    art = Art(SHEET[0], [(1092, 540), (1178, 722), (1092 + 43, 519), (1092 - 43, 561)], [(0, 0), (0, 1), (1, 0), (-1, 0)]); milk = rgb('FBEEDB')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; c = mix(milk * np.ones((len(P), 1)), rgb('E6CDB4'), ss(.45, .95, st) * .55); c = mix(c, rgb('FFFAF0'), ss(.6, .9, st2) * .6); c = blush(c, P, .225, .845, .085)
        for sx in (1, -1):
            b, side, up, o, L, W = leaves[sx]; q = P - b; v, u = (q @ up) / L, (q @ side) / W; f = art(np.clip(u * sx * (1 if side[0] > 0 else -1), -1, 1) * (.46 + .30 * np.clip(v * 1.6, 0, 1)), np.clip(v * .93 + .03, .03, .94)); back = mix(rgb('F3D9C6') * np.ones((len(P), 1)), rgb('E3B9A6'), st * .5)
            c = mix(c, mix(back, f, ss(-.1, .25, N @ o)), ss(.35, .7, w['ear']) * (x * sx > 0) * ss(.03, .12, v))
        return mix(c, rgb('E8D2BF'), (1 - ss(.03, .08, y)) * .5)
    def length(P, near):
        x, y, z = P.T; L = np.full(len(P), .040); L[np.abs(x) > .34] = .012; L[z < -.45] = .070; L *= 1 - .6 * np.clip((.14 - y) / .1, 0, 1); f = np.linalg.norm((np.stack([np.abs(x), y, z], 1) - V(.10, .90, .56)) / V(.24, .20, .16), axis=1); return L * ss(.8, 1.2, f)
    B.paint, B.fur, B.lie = paint, length, lies(B, face=(0, .86, .62)); B.faces = 8000
    B.eyes(.150, .945, .545, .100, .126, turn=.42); B.patch('mouth', (0, .800, .60), (0, -.22, 1), .105, .085, 'head', (0, 1, .22), .020); B.solid('gloss', ell((0, .885, .620), (.032, .022, .020)), (-.05, .85, .58), (.05, .92, .66), .008, 'head', rgb('E8857A'))
    tie = union(turned(ell((.075, .555, .345), (.070, .036, .022)), (.075, .555, .345), 0, 0, .35), turned(ell((-.075, .555, .345), (.070, .036, .022)), (-.075, .555, .345), 0, 0, -.35), ell((0, .55, .355), (.028, .028, .026)), cap((0, .55, .35), (.06, .47, .35), .014, .012), cap((0, .55, .35), (-.06, .47, .35), .014, .012))
    B.solid('skin', tie, (-.18, .42, .27), (.18, .63, .42), .013, 'neck', rgb('7E9A3A'), faces=700); B.solid('gloss', union(ell((0, .455, .355), (.034,) * 3), ell((.075, .455, .345), (.027,) * 3), ell((-.075, .455, .345), (.027,) * 3)), (-.13, .40, .29), (.13, .51, .41), .011, 'neck', rgb('E0A52E'), faces=400)
    blossom(B, (.215, 1.155, .43), .125, 'head', (.35, .45, 1)); B.solid('skin', union(leaf((.27, 1.10, .42), (.40, 1.02, .42), .05, .010, (.2, .3, 1)), leaf((.12, 1.20, .42), (.02, 1.29, .40), .045, .010, (0, .4, 1))), (-.05, .97, .34), (.45, 1.34, .50), .012, 'head', rgb('6E8E3C'), faces=240)
    return B

def within(e, a, b):
    """The part of a leaf between two shares of its length."""
    base, side, up, o, L, W = e.frame
    def f(P): v = ((P - base) @ up) / L; return np.maximum(e(P), np.maximum(a - .03 - v if a > 0 else -9, v - b - .03 if b < 1 else -9) * L)
    return f

def sitter(name, tone, belly, legs, **k):
    """A round one with a thick tail that sits up on its seat with something in its paws."""
    B = Body(name, period=1.05, upright=1, sitlow=-.075, waddle=.03, **k)
    trunk(B, (0, .44, -.27), (0, .47, -.08), (0, .48, .13), (0, .60, .23), (0, .76, .29)); four_legs(B, .18, -.27, (.135, .155), (.080, .056, .098), (.100, .080, .066), scale=.74)
    B.add('pelvis', ell((0, .43, -.28), (.255, .245, .25))); B.add('spine', ell((0, .45, -.08), (.235, .225, .26)), .12); B.add('chest', ell((0, .46, .13), (.205, .21, .19)), .10); B.add('neck', cap((0, .56, .19), (0, .80, .30), .17, .19), .10); return B

@animal
def kiko():
    B = sitter('kiko', None, None, None, tall=1.42, reach=1.65, wag=.16, wagrate=1.6, ink='2A1712', iris='8A4B1C', eyedark=.45)
    B.add('head', ell((0, 1.00, .33), (.385, .300, .315)), .07)
    for x in (1, -1):
        B.add('head', ell((.19 * x, .91, .46), (.20, .155, .17)), .09)
        for yy, ln in ((.92, .50), (.84, .46), (1.0, .47)): B.add('head', cap((.26 * x, yy + .02, .34), (ln * x, yy - .07, .26), .11, .015), .05)
    B.add('head', cap((0, .90, .50), (0, .885, .675), .125, .066), .09); B.add('head', cap((0, .85, .50), (0, .825, .640), .085, .066), .05); fr = {}
    for s, x in (('L', 1), ('R', -1)): B.bone('ear' + s, 'head', (.23 * x, 1.21, .30), 'ear', x, 0, (.37 * x, 1.50, .27), 420, 15, 0, 8); e = leaf((.215 * x, 1.17, .30), (.385 * x, 1.53, .27), .150, .036, (0, .1, 1), -.45, .75); fr[x] = e.frame; B.add('ear' + s, e, .04, 'ear')
    T = [(0, .50, -.46), (0, .50, -.74), (0, .60, -1.00), (0, .82, -1.16), (0, 1.06, -1.12)]; R = [.11, .175, .20, .185, .11]; B.chain('tail', 'pelvis', T, stiff=230, damp=10, blow=12)
    for i in range(4): B.add(f'tail{i}', cap(T[i], T[i + 1], R[i], R[i + 1]), .07, f'tail{i}')
    rust, dark, cream = rgb('B9591F'), rgb('38231E'), rgb('F6E3C4'); seg = np.cumsum([0] + [np.linalg.norm(V(*T[i + 1]) - V(*T[i])) for i in range(4)])
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); jag = (st - .5) * .05 + (st2 - .5) * .04; c = mix(rust * np.ones((len(P), 1)), rgb('8C3D14'), ss(.4, .9, st) * .6); c = mix(c, rgb('DB7F35'), ss(.65, .95, st2) * .6)
        body = ss(.05, -.55, N[:, 1] + jag * 2) * (1 - ss(.72, .80, y)); limb = w['fore'] + w['paw'] + w['hind'] * ss(.40, .28, y); c = mix(c, mix(dark * np.ones((len(P), 1)), rgb('5A3A30'), st * .5), np.clip(np.maximum(body, limb), 0, 1))
        # Sprigs of gold on its sides.
        u, v = z + .10, y - .50; stem = (1 - ss(.010, .020, np.abs(v - .55 * u - .5 * u * u))) * ss(-.24, -.20, u) * ss(.20, .16, u); lf = 0
        for k in (-.18, -.10, -.02, .06, .14):
            for sg in (1, -1): cx, cy = k + .035, .55 * k + .5 * k * k + sg * .050; a = .5 + sg * .9; p, q = (u - cx) * np.cos(a) + (v - cy) * np.sin(a), -(u - cx) * np.sin(a) + (v - cy) * np.cos(a); lf = np.maximum(lf, 1 - ss(.85, 1.1, np.hypot(p / .045, q / .017)))
        c = mix(c, gold(P, N), np.maximum(stem, lf) * ss(.12, .18, ax) * (1 - ss(.70, .74, y)) * (z < .2))
        h = np.clip(w['head'], 0, 1) * (z > .10); d = lambda cx, cy, rx, ry: np.hypot((ax - cx) / rx, (y - cy) / ry) + jag * 3
        c = mix(c, cream, h * (1 - ss(.85, 1.1, d(.30, .885, .20, .155))) * (z > .16)); c = mix(c, cream, h * (1 - ss(.85, 1.1, d(0, .885, .145, .10))) * (z > .45)); c = mix(c, cream, h * (1 - ss(.8, 1.1, d(.135, 1.165, .060, .036))) * (z > .4)); st_ = np.abs(ax - (.235 + (1.0 - y) * .10)); c = mix(c, rgb('A8441A'), h * (1 - ss(.035, .055, st_ + jag * .6)) * ss(.80, .84, y) * (1 - ss(1.0, 1.04, y)) * (z > .3))
        for sx in (1, -1): b, side, up, o, L, W = fr[sx]; q = P - b; v, u = (q @ up) / L, np.abs(q @ side) / W; f = ss(.0, .3, N @ o); c = mix(c, mix(cream * np.ones((len(P), 1)), dark, f * (1 - ss(.82, 1.05, np.hypot(u / .66, (v - .34) / .36) + jag * 1.5))), ss(.4, .7, w['ear']) * (x * sx > 0) * ss(.05, .2, v))
        tw = sum(w[k] for k in w if k.startswith('tail')); s = np.zeros(len(P)); best = np.full(len(P), 9.)
        for i in range(4): a, b = V(*T[i]), V(*T[i + 1]); t = np.clip((P - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1); e = np.linalg.norm(P - a - t[:, None] * (b - a), axis=1); g = e < best; best[g] = e[g]; s[g] = seg[i] + t[g] * (seg[i + 1] - seg[i])
        ring = (s / seg[-1] * 4.2 + jag * 2.5) % 1; t = mix(rgb('6B3416') * np.ones((len(P), 1)), rgb('EBC48E'), ss(.42, .50, ring) * (1 - ss(.94, 1.0, ring))); t = mix(t, gold(P, N), (np.abs(s / seg[-1] * 4.2 - 1.75) < .22) * .85); return mix(c, t, ss(.4, .6, tw))
    def length(P, near): x, y, z = P.T; L = np.full(len(P), .058); L[y > 1.26] = .030; L[z < -.55] = .075; L *= 1 - .6 * np.clip((.16 - y) / .1, 0, 1); f = np.linalg.norm((np.stack([np.abs(x), y, z], 1) - V(.10, .97, .62)) / V(.24, .20, .17), axis=1); return L * ss(.8, 1.2, f)
    B.paint, B.fur, B.lie = paint, length, lies(B, T, (0, .90, .70)); B.faces = 9000
    B.eyes(.168, 1.005, .600, .098, .112, turn=.36); B.patch('mouth', (0, .825, .69), (0, -.12, 1), .125, .095, 'head', (0, 1, .12), .020); B.solid('gloss', ell((0, .925, .735), (.042, .030, .026)), (-.06, .88, .70), (.06, .97, .78), .010, 'head', rgb('20120F'))
    a = held(B, 0, .03, .33); B.solid('gloss', union(ell(a + V(-.05, 0, 0), (.055,) * 3), ell(a + V(.05, .0, .01), (.055,) * 3), ell(a + V(0, .02, .075), (.055,) * 3)), a - .16, a + .18, .016, 'chest', rgb('D3342A'), prop=3, faces=480); B.solid('skin', union(leaf(a + V(0, .05, .02), a + V(.12, .15, -.02), .045, .010, (0, .3, 1)), leaf(a + V(0, .05, .02), a + V(-.10, .16, -.02), .040, .010, (0, .3, 1))), a - .2, a + .25, .014, 'chest', rgb('5E8A3A'), prop=3, faces=200)
    return B

@animal
def mochi():
    B = sitter('mochi', None, None, None, tall=1.36, reach=1.62, wag=.14, wagrate=2.0, ink='2B1D36', iris='7A4A2A', eyedark=.6)
    B.add('head', ell((0, 1.00, .32), (.345, .305, .310)), .07); B.both('head', lambda x: ell((.115 * x, .885, .545), (.120, .090, .095)), .06); B.both('head', lambda x: ell((.19 * x, .90, .42), (.17, .15, .15)), .08)
    for s, x in (('L', 1), ('R', -1)): B.bone('ear' + s, 'head', (.27 * x, 1.17, .27), 'ear', x, 0, (.36 * x, 1.27, .26), 420, 15, 0, 4); B.add('ear' + s, ell((.305 * x, 1.19, .27), (.075, .075, .045)), .03, 'ear')
    T = [(0, .42, -.44), (0, .34, -.74), (0, .34, -1.02), (0, .46, -1.26), (0, .66, -1.36)]; R = [.20, .185, .155, .105, .035]; B.chain('tail', 'pelvis', T, stiff=230, damp=10, blow=6)
    for i in range(4): B.add(f'tail{i}', cap(T[i], T[i + 1], R[i], R[i + 1], (1, 1.15, 1)), .08, f'tail{i}')
    lilac, cream = rgb('9B80BC'), rgb('F7E6CF')
    def curls(u, v, r):
        k = 0
        for cx, cy, rr, sg in ((-.62, .40, .10, 1), (-.92, .38, .085, 1), (-.36, .46, .11, 1), (-.10, .38, .095, -1), (-1.16, .44, .06, 1)):
            x, y = (u - cx) * sg, v - cy; d = np.hypot(x, y); arc = (1 - ss(.018, .030, np.abs(d - rr))) * (np.arctan2(y, x) > -1.6); k = np.maximum(k, np.maximum(arc, spiral(x - rr * .30, y + rr * .1, rr * .62, 1.6, .26)))
        return k
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); jag = (st - .5) * .04 + (st2 - .5) * .04; c = mix(lilac * np.ones((len(P), 1)), rgb('6F5695'), ss(.4, .9, st) * .6); c = mix(c, rgb('C6B0DE'), ss(.62, .95, st2) * .6)
        c = mix(c, cream, curls(z, y, 0) * ss(.13, .18, ax) * (y < .68) * (z < .02)); bl = np.maximum(ss(-.15, -.6, N[:, 1] + jag * 3) * (y > .16) * (ax < .19), (1 - ss(.10, .16, ax + jag)) * ss(.24, .30, z) * (y < .82)); c = mix(c, cream, np.clip(bl, 0, 1) * (z > -.45)); c = mix(c, rgb('7A5F9E'), (1 - ss(.08, .15, y)) * .6)
        h = np.clip(w['head'], 0, 1); f = np.hypot(ax / .27, (y - .885) / .165) + jag * 2; c = mix(c, cream, h * (1 - ss(.85, 1.08, f)) * ss(.28, .36, z)); return blush(c, P, .215, .905, .07)
    def length(P, near): x, y, z = P.T; L = np.full(len(P), .042); L *= 1 - .6 * np.clip((.16 - y) / .1, 0, 1); f = np.linalg.norm((np.stack([np.abs(x), y, z], 1) - V(.09, .94, .60)) / V(.24, .20, .17), axis=1); return L * ss(.8, 1.2, f)
    B.paint, B.fur, B.lie = paint, length, lies(B, T, (0, .92, .66)); B.faces = 8000
    B.eyes(.160, 1.030, .580, .092, .108, turn=.38); B.patch('mouth', (0, .835, .625), (0, -.25, 1), .115, .085, 'head', (0, 1, .25), .020); B.solid('gloss', ell((0, .955, .650), (.052, .036, .030)), (-.08, .90, .60), (.08, 1.0, .70), .011, 'head', rgb('3A2530'))
    for x in (1, -1):
        for j in range(3): B.solid('skin', cap((.17 * x, .90 - j * .025, .60), (.42 * x, .95 - j * .075, .56), .0095, .006), np.minimum(V(.17 * x, .70, .5), V(.44 * x, .7, .5)) - .02, np.maximum(V(.17 * x, 1.0, .65), V(.44 * x, 1.0, .65)) + .02, .010, 'head', rgb('3A2530'), faces=60)
    a = held(B, 0, .04, .34)
    def shell(P): q = P - a; t = np.arctan2(q[..., 0], -q[..., 1] + .06) ; d = np.hypot(q[..., 0], -q[..., 1] + .06); r = .19 + .012 * np.cos(t * 13); return np.maximum(np.maximum(d - r, np.abs(t) - 1.25), np.abs(q[..., 2]) - .035 * np.sqrt(np.clip(1.05 - (d / .2) ** 2, .05, 1)) - .006 * np.cos(t * 13)) * .7
    B.solid('gloss', turned(lambda P: shell(P * V(1, -1, 1) + V(0, 2 * a[1], 0)), a, .97), a - .24, a + .24, .014, 'chest', lambda P, N: gold(P, N), prop=3, faces=900)
    return B
@animal
def taro():
    B = Body('taro', tall=1.16, reach=1.12, period=1.35, waddle=.05, sitlow=-.22, wag=.10, wagrate=1.2, ink='12302A', iris='8A4E22', eyedark=.5); B.sharp = .02
    trunk(B, (0, .34, -.30), (0, .36, -.08), (0, .36, .18), (0, .44, .34), (0, .60, .42)); four_legs(B, .26, -.34, (.255, .255), (.098, .056, .118), (.105, .098, .086), scale=.58)
    B.add('pelvis', ell((0, .32, -.28), (.27, .16, .24))); B.add('spine', ell((0, .31, -.06), (.31, .17, .40)), .06); B.add('chest', ell((0, .33, .20), (.25, .17, .20)), .06); B.add('neck', cap((0, .40, .28), (0, .68, .46), .135, .15), .06, 'neck')
    B.add('head', ell((0, .86, .50), (.310, .285, .285)), .05); B.both('head', lambda x: ell((.13 * x, .775, .61), (.155, .120, .145)), .07)
    dome = lambda P: np.maximum(ell((0, .38, -.10), (.405, .400, .500))(P), .36 - P[..., 1]); rim = lambda P: (lambda q: np.sqrt((np.hypot(P[..., 0] / .425, (P[..., 2] + .10) / .525) - 1) ** 2 * .22 + (P[..., 1] - .375 - .03 * np.cos(np.arctan2(P[..., 0], P[..., 2]) * 2)) ** 2) - .036)(0)
    B.add('spine', dome, .012, 'shell'); B.add('spine', rim, .02, 'rim'); B.bone('tail0', 'pelvis', (0, .28, -.52), 'tail', 0, 0, (0, .22, -.70), 260, 12); B.add('tail0', cap((0, .29, -.48), (0, .22, -.70), .070, .012), .04, 'tail')
    art = Art(SHEET[0], [(664, 978), (793, 985), (664, 872), (742, 868), (705, 1003), (690, 850)], [(.36, .0), (-.58, .02), (.36, .88), (-.30, .88), (.02, -.02), (.12, 1.0)]); skin, pale = rgb('A9CFA0'), rgb('E9EFC4')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = mix(skin * np.ones((len(P), 1)), rgb('6FA183'), ss(.45, .95, st) * .5); c = mix(c, rgb('CFE5B4'), ss(.55, .95, st2) * .6)
        h = np.clip(w['head'] + w['neck'], 0, 1); c = mix(c, pale, h * ss(.30, -.35, N[:, 1] - N[:, 2] * .5) * .7); c = blush(c, P, .215, .790, .085, k=.6)
        rm, i = scales(x * 1.15, z, .15); crown = h * ss(.99, 1.03, y + (z - .5) * .30); c = mix(c, mix(rgb('2F7E5C') * np.ones((len(P), 1)), gold(P, N), ss(.76, .84, rm)), crown)
        leg = w['fore'] + w['hind'] + w['paw']; r2, _ = scales(ax * 1.0 + z, y, .085); c = mix(c, rgb('E3DE9C'), leg * ss(.72, .84, r2) * (y < .30) * .8); belly = (y < .36) * (leg < .4) * (w['neck'] < .5); g = np.minimum(np.abs((z * 7) % 1 - .5), 9); c = mix(c, mix(rgb('EBC47E') * np.ones((len(P), 1)), rgb('B98745'), ss(.42, .48, g)), belly * (z > -.5) * .95)
        s_ = np.clip(w['shell'], 0, 1); t = np.clip(np.arctan2(y - .36, ax) / (np.pi / 2), .04, .97); a = art(np.clip((z + .10) / .5, -1, 1) * .47 * np.sqrt(1 - t * t) - .02, t); c = mix(c, a, ss(.35, .65, s_)); k = ss(.40, .60, w['rim']); return mix(c, gold(P, N), k)
    B.paint = paint; B.hairs = 0; B.faces = 7000; B.eyes(.148, .885, .735, .098, .122, turn=.42); B.patch('mouth', (0, .755, .765), (0, -.06, 1), .115, .095, 'head', (0, 1, .06), .014); return B

@animal
def pippa():
    B = Body('pippa', tall=.92, reach=.98, period=.55, waddle=.015, sitlow=-.30, ink='1A1013', iris='7A4320', eyedark=.55); B.sharp = .02
    trunk(B, (0, .36, -.24), (0, .36, -.08), (0, .36, .10), (0, .40, .24), (0, .46, .30))
    B.add('spine', ell((0, .30, -.08), (.30, .15, .42))); B.add('chest', ell((0, .34, .18), (.24, .17, .16)), .06); B.add('head', ell((0, .52, .40), (.285, .265, .245)), .05)
    dome = lambda P: np.maximum(ell((0, .33, -.16), (.410, .420, .500))(P), .27 - P[..., 1]); B.add('spine', dome, .012, 'shell'); B.add('spine', lambda P: np.sqrt((np.hypot(P[..., 0] / .405, (P[..., 2] + .16) / .495) - 1) ** 2 * .19 + (P[..., 1] - .29) ** 2) - .024, .015, 'rim')
    for i, (z, f) in enumerate(((.20, 1.45), (-.06, 1.3), (-.34, 1.28))):
        for s, x in (('L', 1), ('R', -1)):
            n = f'{i}{s}'; a, b, c = (.20 * x, .28, z), (.40 * x, .30, z * f), (.47 * x, .035, z * f * 1.12); B.bone('fu' + n, 'chest', a, 'fu', x, 0, None, stiff=.5 * ((i + (x < 0)) % 2)); B.bone('fl' + n, 'fu' + n, b, 'fl', x); B.bone('fp' + n, 'fl' + n, c, 'fp', x)
            B.add('fu' + n, cap(a, b, .044, .040), .015, 'leg'); B.add('fl' + n, cap(b, c, .040, .026), .012, 'leg'); B.add('fp' + n, ell((c[0] + .01 * x, .025, c[2] + .02), (.035, .025, .045)), .012, 'leg')
    art = Art(SHEET[1], [(248, 640), (88, 660), (232, 528), (128, 560), (170, 672), (180, 512)], [(.36, .03), (-.46, .03), (.30, .86), (-.26, .80), (-.05, .02), (.04, .97)]); black = rgb('2A2023')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = mix(black * np.ones((len(P), 1)), rgb('4B3B3D'), ss(.5, .95, st) * .6); f = np.hypot(ax / .235, (y - .495) / .205); c = mix(c, rgb('FBE3C6'), np.clip(w['head'], 0, 1) * (1 - ss(.92, 1.0, f)) * (z > .42)); c = blush(c, P, .150, .430, .055, k=.7)
        t = np.clip(np.arctan2(y - .28, ax) / (np.pi / 2), .05, .95); a = art(np.clip((z + .16) / .5, -1, 1) * .40 * np.sqrt(1 - .92 * t * t) - .04, t); seam = ss(.020, .010, ax) * (y > .5); a = mix(a, rgb('5A0F12'), seam * .8); front = ss(.255, .285, z - (y - .3) * -.10) ; a = mix(a, gold(P, N), front); return mix(mix(c, a, ss(.35, .65, w['shell'])), gold(P, N), ss(.4, .6, w['rim']))
    B.paint = paint; B.hairs = 0; B.faces = 6000; B.eyes(.115, .530, .600, .078, .098, turn=.40); B.patch('mouth', (0, .425, .625), (0, -.05, 1), .090, .078, 'head', (0, 1, .05), .012)
    for s, x in (('L', 1), ('R', -1)): feeler(B, 'horn' + s, 'head', [(.09 * x, .74, .44), (.15 * x, .87, .47), (.23 * x, .92, .50), (.27 * x, .86, .52)], .014, GOLD, .020, GOLD, x)
    return B

def flyer(name, lean, **k): k.setdefault('waddle', 0); return Body(name, plan='wings', lean=lean, **k)

def flutter(name, wings, skin, faceline, mark, sheet, **k):
    """A butterfly with a round face: `wings` are the drawing's own, cut out along their edges."""
    B = flyer(name, -.72, butterfly=1, tall=1.05, reach=1.55, flap=4.6, amp=.92, wag=.05, wagrate=3, eyedark=.45, **k); B.bone('body', None, (0, .50, 0), 'root'); B.bone('head', 'body', (0, .55, .16), 'head'); B.chain('tail', 'body', [(0, .48, -.12), (0, .45, -.30), (0, .42, -.48)], stiff=200, damp=10, blow=4)
    B.add('body', ell((0, .50, .02), (.095, .10, .15)), .04); B.add('head', ell((0, .62, .28), (.235, .215, .205)), .04); B.add('tail0', cap((0, .49, -.10), (0, .45, -.30), .085, .070), .05, 'tail'); B.add('tail1', cap((0, .45, -.30), (0, .42, -.50), .070, .020), .04, 'tail')
    pic = picture(sheet); scale = wings['scale']
    for role, pts, hinge, y in (('wing', wings['fore'], wings['hinge'], .57), ('hind', wings['rear'], wings['hinge2'], .54)):
        for s, x in (('L', 1), ('R', -1)):
            b = B.bone(role + s, 'body', (.035 * x, y, .02 if role == 'wing' else -.02), role, x); w = wings['way']
            B.sheet(pts, lambda u, v, x=x, y=y, h=hinge, z0=(.02 if role == 'wing' else -.02): np.stack([x * (.035 + np.abs(u - h[0]) * scale * np.sign((u - h[0]) * w)), np.full(len(u), y) + .10 * ((u - h[0]) * scale) ** 2, z0 + (h[1] - v) * scale], 1), lambda u, v, b=b: {b: 1.}, lambda u, v: pic(u, v), step=16)
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = mix(skin * np.ones((len(P), 1)), skin * .6, ss(.45, .95, st) * .5); c = mix(c, np.minimum(skin * 1.7 + .04, 1), ss(.6, .95, st2) * .4); c = mix(c, rgb('FCE6C8') * np.ones((len(P), 1)), np.clip(w['head'], 0, 1) * faceline(ax, y, z)); return blush(c, P, .135, .575, .048, k=.7)
    B.paint = paint; B.hairs = 1500; B.fur = lambda P, near: np.where(P[:, 2] < .20, .022, .004) * np.where(P[:, 1] > .74, 1.4, 1); B.lie = lambda P, N, near: np.tile(V(0, -.2, -1), (len(P), 1)); B.faces = 2600; B.skin = 512
    B.eyes(.098, .630, .455, .062, .078, turn=.40); B.patch('mouth', (0, .550, .475), (0, -.08, 1), .072, .062, 'head', (0, 1, .08), .012)
    for i in range(5): t = np.pi * (i / 4 - .5) * 1.5; d = V(np.sin(t), -.55 * abs(np.cos(t)) - .2, .55 * np.cos(t)); B.solid('skin', leaf(V(0, .49, .13), V(0, .49, .13) + d * .22, .055, .010, (0, 1, .6), -.3, .6), V(-.26, .22, -.06), V(.26, .56, .36), .016, 'body', lambda P, N: mix(rgb('E98C84') * np.ones((len(P), 1)), rgb('F9C4B4'), ss(.05, .20, np.linalg.norm(P - V(0, .49, .13), axis=1))), faces=130)
    for s, x in (('L', 1), ('R', -1)): feeler(B, 'horn' + s, 'head', [(.05 * x, .81, .30), (.10 * x, .96, .33), (.20 * x, 1.07, .38), (.30 * x, 1.08, .44)], .010, rgb('C98A24'), .036, side=x)
    return B

@animal
def momo():
    wings = dict(scale=.0053, way=-1, hinge=(226, 262), hinge2=(226, 262),
        fore=[(224, 262), (212, 240), (204, 222), (197, 205), (195, 185), (196, 160), (187, 140), (172, 120), (155, 104), (135, 90), (115, 82), (95, 81), (72, 87), (59, 98), (53, 111), (53, 128), (60, 145), (64, 165), (62, 182), (64, 200), (73, 214), (86, 227), (100, 235), (115, 239), (140, 242), (170, 247), (200, 255)],
        rear=[(226, 264), (200, 258), (170, 250), (140, 244), (110, 241), (95, 241), (80, 246), (69, 256), (65, 268), (67, 277), (61, 288), (60, 298), (68, 308), (69, 320), (63, 328), (50, 336), (36, 341), (25, 349), (18, 360), (21, 367), (30, 369), (42, 365), (52, 354), (62, 342), (74, 336), (85, 338), (91, 347), (101, 355), (120, 360), (140, 356), (160, 347), (178, 333), (190, 312), (199, 292), (204, 276)])
    line = lambda ax, y, z: (1 - ss(.92, 1.0, np.hypot(ax / .195, (y - .600) / .160))) * (z > .30) * (1 - ss(.03, .00, ax - (y - .66) * .5) * ss(.68, .72, y))
    B = flutter('momo', wings, rgb('4A352E'), line, None, 0, ink='2A1A14', iris='8A4E22'); blossom(B, (-.15, .815, .36), .105, 'head', (-.5, .55, .8)); return B

@animal
def yume():
    wings = dict(scale=.0053, way=1, hinge=(1000, 252), hinge2=(1000, 258),
        fore=[(1002, 249), (1012, 251), (1040, 246), (1073, 247), (1105, 254), (1130, 258), (1147, 257), (1157, 249), (1164, 236), (1166, 218), (1171, 198), (1189, 175), (1202, 152), (1207, 128), (1206, 109), (1197, 101), (1180, 99), (1160, 100), (1135, 107), (1110, 118), (1085, 131), (1062, 147), (1040, 166), (1026, 184), (1021, 200), (1020, 215), (1012, 234)],
        rear=[(1002, 258), (1030, 252), (1060, 251), (1095, 255), (1118, 264), (1134, 277), (1133, 292), (1142, 303), (1158, 307), (1175, 308), (1196, 318), (1203, 328), (1203, 336), (1197, 340), (1185, 335), (1170, 324), (1154, 316), (1132, 316), (1113, 321), (1100, 335), (1103, 347), (1116, 358), (1126, 370), (1131, 382), (1128, 391), (1120, 393), (1110, 384), (1104, 371), (1099, 358), (1088, 345), (1070, 338), (1050, 343), (1042, 339), (1035, 329), (1025, 317), (1013, 303), (1006, 288), (1003, 272)])
    line = lambda ax, y, z: (1 - ss(.92, 1.0, np.hypot(ax / .195, (y - .600) / .160))) * (z > .30) * (1 - ss(.03, .00, ax - (y - .66) * .5) * ss(.68, .72, y))
    return flutter('yume', wings, rgb('5D5183'), line, None, 0, ink='1C1A3C', iris='5A4AA0')

def spread(B, sheet, pts, hinge, e, f, scale, root, parent, step=None, tint=None):
    """A pair of wings cut from a drawing: `e` is the way out to the tip and `f` the way to the front edge, in the drawing."""
    pic = picture(sheet); e, f = nz(e), nz(f); Q = np.array([V(*p) - V(*hinge) for p in pts]); long = (Q @ e).max() * scale; root = V(*root)
    for s, x in (('L', 1), ('R', -1)):
        r = root * V(x, 1, 1); names = [B.bone('w0' + s, parent, r, 'wing', x), B.bone('w1' + s, 'w0' + s, r + V(x * long * .36, 0, 0), 'wing1', x), B.bone('w2' + s, 'w1' + s, r + V(x * long * .68, 0, 0), 'wing2', x)]
        def frame(u, v, x=x, r=r): a = ((u - hinge[0]) * e[0] + (v - hinge[1]) * e[1]) * scale; b = ((u - hinge[0]) * f[0] + (v - hinge[1]) * f[1]) * scale; return np.stack([r[0] + x * a, r[1] + .05 * np.sin(np.clip(a / long, 0, 1) * 3.1) - .10 * b * b / long, r[2] + b], 1)
        def weights(u, v, n=names): t = ((u - hinge[0]) * e[0] + (v - hinge[1]) * e[1]) * scale / long; a, b = ss(.24, .48, t), ss(.56, .80, t); return {n[0]: 1 - a, n[1]: a * (1 - b), n[2]: a * b}
        B.sheet(pts, frame, weights, (lambda u, v: tint(pic(u, v), u, v)) if tint else (lambda u, v: pic(u, v)), step=step or .08 / scale)

def feet(B, x, y, z, col=GOLD, r=.022, size=1.):
    for s, k in (('L', 1), ('R', -1)):
        B.bone('leg' + s, 'body', (x * k, y, z), 'leg', k); g = lambda P, k=k: np.minimum(cap((x * k, y, z), (x * k, .05, z + .01), r, r * .9)(P), np.min([cap((x * k, .035, z + .01), (x * k + d * size, .018, z + w * size), r * 1.05, r * .8)(P) for d, w in ((0, .10), (.055, .080), (-.055, .080), (0, -.055))], 0))
        B.solid('gloss', g, (x * k - .12 * size - .03, -.02, z - .12), (x * k + .12 * size + .03, y + .04, z + .16), .013, 'leg' + s, col, faces=300)

def bird(name, body, head, tone, face, lean=.75, **k):
    """A round bird that stands upright and lies flat to fly."""
    B = flyer(name, lean, **k); B.bone('body', None, (0, .42, 0), 'root'); B.bone('head', 'body', (0, .66, .04), 'head')
    B.add('body', ell((0, body[1] + .10, 0), body), .06); B.add('body', ell((0, body[1] + .02, .06), (body[0] * .86, body[1] * .80, body[2] * .86)), .08); B.add('head', ell(head[0], head[1]), .10); return B
def feathers(P, st, st2, tone, dark, light): return mix(mix(tone * np.ones((len(P), 1)), dark, ss(.42, .92, st) * .55), light, ss(.62, .95, st2) * .55)
def bird_lie(P, N, near): return np.where((P[:, 1] > .70)[:, None], P - V(0, .82, .34), V(0, -1, -.15) * np.ones((len(P), 1)))
def beak(B, at, long, r, col=GOLD, drop=.25, bone='head'):
    a = V(*at); b = a + V(0, -drop * long, long); f = cap(a, b, r, r * .16, (1, 1.15, 1)); B.solid('gloss', f, np.minimum(a, b) - r * 1.4, np.maximum(a, b) + r * 1.4, r / 5, bone, col, faces=260)
def ropes(B, parent, paths, radii, colour, flat=(1, 1, 1), stiff=34., damp=3.6, fall=1.2, blow=16., faces=230, mat='skin', name='rib', soft=.8, h=None):
    """Ribbons, curls and locks: each its own row of bones, hanging from `parent`."""
    for j, pts in enumerate(paths):
        r = radii if np.ndim(radii[0]) == 0 else radii[j]; n = len(pts); B.chain(f'{name}{j}_', parent, pts, 'hair', stiff=stiff, damp=damp, fall=fall, blow=blow, soft=soft); fine = []
        for i in range(n - 1): fine += [V(*pts[i]) * (1 - t) + V(*pts[i + 1]) * t for t in (0, .5)]
        fine += [V(*pts[-1])]; fine = np.array(fine); m = fine.copy(); m[1:-1] = (fine[:-2] + 2 * fine[1:-1] + fine[2:]) / 4; rr = np.interp(np.linspace(0, n - 1, len(m)), range(n), r); f = rope(m, rr); lo, hi = m.min(0) - max(r) * 1.5, m.max(0) + max(r) * 1.5; v, t = surface(f, lo, hi, h or max(r) / 2.6)
        v, t = thin_out(v, t, faces * B.fine)
        d = np.stack([np.linalg.norm(v - (V(*pts[i]) + np.clip((v - V(*pts[i])) @ (V(*pts[i + 1]) - V(*pts[i])) / max(1e-9, (V(*pts[i + 1]) - V(*pts[i])) @ (V(*pts[i + 1]) - V(*pts[i]))), 0, 1)[:, None] * (V(*pts[i + 1]) - V(*pts[i]))), axis=1) for i in range(n - 1)], 1); w = np.exp(-(d - d.min(1, keepdims=True)) / .05); w /= w.sum(1, keepdims=True)
        def paint(P, N, m=m, j=j):
            q = np.linalg.norm(P[:, None] - m[None], axis=2); i = q.argmin(1); a = np.clip(i / (len(m) - 1), 0, 1); d = np.gradient(m, axis=0)[i]; d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); u = np.cross(d, V(.3, 1, .2)); u /= np.maximum(np.linalg.norm(u, axis=1, keepdims=True), 1e-9); w = np.cross(d, u); o = P - m[i]; t = np.arctan2((o * u).sum(1), (o * w).sum(1)); return colour(j, a, .5 + .5 * np.sin(t * 5 + a * 5 + j * 1.7), N)
        B.part(mat, v, t, {f'{name}{j}_{i}': w[:, i] for i in range(n - 1)}, paint, slope(f, v))

@animal
def sakura():
    B = bird('sakura', (.265, .30, .265), ((0, .80, .05), (.255, .235, .235)), None, None, lean=.85, tall=1.14, reach=1.25, flap=5.2, amp=1.05, wag=.10, wagrate=3, ink='5A1A22', iris='8A3A2A', eyedark=.5)
    B.add('head', cap((0, .98, .0), (0, 1.10, -.10), .07, .012), .05); red, cream, gold_ = rgb('E2645C'), rgb('FFEBD2'), rgb('F2B84A')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, red, rgb('B93F42'), rgb('F79A86')); f = np.hypot(ax / .20, (y - .775) / .150); bl = np.hypot(ax / .205, (y - .40) / .285); c = mix(c, cream, np.maximum((1 - ss(.90, 1.05, f + (st - .5) * .1)) * (z > .12) * 1.0, (1 - ss(.88, 1.02, bl + (st - .5) * .1)) * (z > .02)))
        return mix(blush(c, P, .150, .735, .055, k=.75), gold_, spiral(x, y - .40, .095, 2.0, .24) * (z > .1))
    B.paint, B.lie = paint, bird_lie; B.fur = lambda P, near: np.where(np.linalg.norm((np.stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]], 1) - V(.08, .80, .26)) / V(.18, .13, .12), axis=1) < 1.1, .004, .030); B.hairs = 2200; B.faces = 4200; B.eyes(.112, .830, .245, .066, .086, turn=.50); beak(B, (0, .775, .270), .115, .042); feet(B, .10, .16, .03)
    spread(B, 1, [(987, 204), (997, 192), (1015, 188), (1035, 189), (1050, 198), (1063, 212), (1073, 226), (1082, 240), (1094, 251), (1100, 257), (1093, 262), (1102, 271), (1097, 275), (1075, 276), (1055, 272), (1045, 268), (1038, 268), (1020, 263), (1004, 252), (993, 238), (987, 220)], (993, 212), (.84, .54), (-.54, .84), .0066, (.20, .56, -.02), 'body')
    B.bone('tail0', 'body', (0, .30, -.20), 'tail', 0, 0, (0, .26, -.62), 160, 9, 0, 14); pic = picture(1); fan = [(1083, 240), (1079, 212), (1089, 197), (1106, 178), (1126, 170), (1136, 176), (1141, 158), (1160, 149), (1185, 140), (1199, 146), (1202, 165), (1194, 189), (1180, 205), (1200, 209), (1225, 209), (1242, 216), (1244, 230), (1250, 241), (1244, 255), (1239, 271), (1220, 281), (1195, 281), (1183, 277), (1194, 295), (1196, 315), (1184, 334), (1166, 337), (1148, 329), (1149, 345), (1144, 364), (1125, 376), (1101, 369), (1089, 350), (1086, 338), (1066, 329), (1050, 305), (1049, 287), (1062, 281), (1092, 279), (1106, 272)]
    e = nz((.88, .30)); g = nz((-.30, .88)); B.sheet(fan, lambda u, v: np.stack([((u - 1090) * g[0] + (v - 262) * g[1]) * .0046, .31 + ((u - 1090) * e[0] + (v - 262) * e[1]) * .0006 + .35 * (((u - 1090) * g[0] + (v - 262) * g[1]) * .0046) ** 2, -.17 - ((u - 1090) * e[0] + (v - 262) * e[1]) * .0046], 1), lambda u, v: {'tail0': 1.}, lambda u, v: pic(u, v), step=16)
    for at, r in (((.10, .985, .12), .085), ((-.02, 1.02, .02), .070)): blossom(B, at, r, 'head', (at[0] * 2, 1, .7), rgb('FBC3C4'), rgb('F0AE38')); 
    for at in ((.20, 1.03, -.06), (.14, 1.12, -.08), (.05, 1.14, -.12)): B.solid('skin', union(cap((.05, .98, .0), at, .010, .008), ell(at, (.030, .036, .030))), np.minimum(at, (.05, .98, 0)) - .05, np.maximum(at, (.05, .98, 0)) + .05, .014, 'head', lambda P, N, at=at: np.where((np.linalg.norm(P - V(*at), axis=1) < .042)[:, None], rgb('F59AA6'), rgb('6E7A34')), faces=120)
    return B

def owl(name, **k):
    B = bird(name, (.275, .33, .260), ((0, .86, .06), (.300, .255, .250)), None, None, lean=.80, ink=k.pop('ink'), iris=k.pop('iris'), **k); return B
def owl_eyes(B, x=.128, y=.875, z=.275, r=.090, turn=.36): B.eyes(x, y, z, r, r * 1.10, turn=turn)

@animal
def oro():
    B = owl('oro', tall=1.22, reach=1.42, flap=2.7, amp=.88, glide=.32, wag=.03, wagrate=1.2, ink='2E1C12', iris='A5651F', eyedark=.4); brown, cream = rgb('7A573B'), rgb('F6E3C2')
    for x in (1, -1): B.add('head', cap((.17 * x, 1.05, .12), (.28 * x, 1.19, .06), .065, .012), .06, 'tuft')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, brown, rgb('4A3022'), rgb('AF8558')); disc = np.minimum(np.hypot((ax - .125) / .155, (y - .865) / .160), np.hypot(ax / .10, (y - .77) / .08)); c = mix(c, cream, (1 - ss(.86, 1.06, disc + (st - .5) * .14)) * (z > .14)); brow = np.abs(y - (1.02 + ax * .28)) ; c = mix(c, cream, (1 - ss(.024, .040, brow + (st - .5) * .02)) * (z > .10) * (ax > .02) * (ax < .30)); bl = np.hypot(ax / .215, (y - .40) / .31); c = mix(c, cream, (1 - ss(.86, 1.02, bl + (st - .5) * .1)) * (z > 0))
        rm, i = scales(x, y, .105); return mix(c, rgb('A97F55'), ss(.80, .92, rm) * (1 - ss(.80, .95, bl)) * (z > .05) * .75)
    B.paint, B.lie = paint, bird_lie; B.fur = lambda P, near: np.where(np.linalg.norm((np.stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]], 1) - V(.12, .86, .27)) / V(.15, .15, .12), axis=1) < 1.05, .004, .034); B.hairs = 2600; B.faces = 4600; owl_eyes(B); beak(B, (0, .815, .295), .080, .036, drop=.7); feet(B, .11, .15, .05, size=1.15)
    for x in (1, -1):
        c, d = V(.132 * x, .872, .352), nz((.36 * x, .06, 1)); ring = lambda P, c=c, d=d: (lambda q, h: np.sqrt((np.linalg.norm(q - h[..., None] * d, axis=-1) - .118) ** 2 + h ** 2) - .0125)(P - c, (P - c) @ d); B.solid('gloss', ring, c - .16, c + .16, .012, 'head', GOLD, faces=620)
        B.solid('gloss', cap(c + V(.105 * x, .02, -.04), (.285 * x, .90, .08), .010, .010), np.minimum(c, V(.29 * x, .9, .05)) - .06, np.maximum(c, V(.29 * x, .9, .05)) + .06, .012, 'head', GOLD, faces=60)
    B.solid('gloss', rope([(-.030, .885, .392), (0, .900, .400), (.030, .885, .392)], [.011, .012, .011]), (-.06, .85, .36), (.06, .93, .43), .009, 'head', GOLD, faces=60)
    spread(B, 0, [(200, 603), (215, 605), (235, 603), (255, 605), (267, 614), (274, 630), (274, 650), (267, 670), (256, 687), (239, 702), (219, 715), (198, 724), (178, 728), (160, 737), (139, 748), (126, 747), (107, 750), (99, 750), (100, 744), (111, 727), (117, 718), (104, 716), (103, 705), (114, 690), (125, 674), (124, 662), (133, 645), (146, 632), (151, 622), (167, 608), (183, 604)], (256, 620), (-.77, .64), (.64, .77), .0056, (.20, .60, -.02), 'body')
    B.bone('tail0', 'body', (0, .24, -.18), 'tail', 0, 0, (0, .10, -.46), 220, 12); B.solid('skin', union(*[leaf((dx * .4, .26, -.16), (dx * 2.0, .08, -.50 + abs(dx) * .3), .055, .012, (0, 1, -.4)) for dx in (-.11, -.055, 0, .055, .11)]), (-.32, .02, -.58), (.32, .34, -.08), .017, 'tail0', lambda P, N: mix(rgb('4A3022') * np.ones((len(P), 1)), gold(P, N), ss(-.38, -.44, P[:, 2])), faces=500); return B

@animal
def nova():
    B = owl('nova', tall=1.24, reach=1.45, flap=2.4, amp=.92, glide=.36, wag=.03, wagrate=1.2, ink='1B1440', iris='5A44A8', eyedark=.45); violet, cream = rgb('4A3B8F'), rgb('FBF0E2')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, violet, rgb('2C2263'), rgb('7E6CC4')); f = np.minimum(np.hypot((ax - .115) / .175, (y - .85) / .165), np.hypot(ax / .14, (y - .76) / .10)); c = mix(c, cream, (1 - ss(.88, 1.05, f + (st - .5) * .1)) * (z > .10)); bl = np.hypot(ax / .235, (y - .40) / .33); c = mix(c, cream, (1 - ss(.88, 1.03, bl + (st - .5) * .1)) * (z > -.02)); rm, i = scales(x, y, .10); c = mix(c, rgb('D9CBE4'), ss(.80, .92, rm) * (1 - ss(.80, .95, bl)) * (z > .05) * .7)
        moon = (np.hypot(x - .02, y - .44) < .085) * (np.hypot(x - .055, y - .465) > .070) * (z > .1); c = mix(c, rgb('F0B93A'), moon * 1.); star = (_hh(np.floor(x * 24), np.floor(y * 24) + np.floor(z * 24) * 7) > .93) * (np.hypot(x * 24 % 1 - .5, y * 24 % 1 - .5) < .30); c = mix(c, rgb('F6D67A'), star * (f > 1.1) * (bl > 1.1)); return blush(c, P, .185, .790, .050, k=.6)
    B.paint, B.lie = paint, bird_lie; B.fur = lambda P, near: np.where(np.linalg.norm((np.stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]], 1) - V(.12, .86, .27)) / V(.15, .15, .12), axis=1) < 1.05, .004, .034); B.hairs = 2600; B.faces = 4600; owl_eyes(B, .125, .865, .280, .082); beak(B, (0, .800, .300), .085, .038, drop=.6); feet(B, .11, .15, .05, size=1.15)
    crest = union(rope([(0, .945, .325), (.10, 1.035, .285), (.22, 1.075, .20), (.30, 1.17, .14), (.29, 1.29, .10)], [.030, .042, .044, .034, .008]), rope([(0, .945, .325), (-.10, 1.035, .285), (-.22, 1.075, .20), (-.30, 1.17, .14), (-.29, 1.29, .10)], [.030, .042, .044, .034, .008])); B.solid('gloss', crest, (-.38, .88, .02), (.38, 1.34, .40), .018, 'head', rgb('E8AE3A'), faces=900)
    spread(B, 1, [(403, 113), (411, 103), (435, 99), (460, 99), (489, 105), (516, 119), (535, 133), (555, 155), (575, 168), (598, 176), (596, 205), (588, 214), (577, 233), (562, 239), (550, 233), (538, 243), (520, 242), (508, 232), (494, 236), (478, 231), (464, 221), (457, 207), (440, 207), (426, 198), (418, 182), (420, 167), (416, 154), (405, 135)], (588, 182), (-.96, -.27), (.27, -.96), .0060, (.20, .60, -.02), 'body')
    B.bone('tail0', 'body', (0, .24, -.18), 'tail', 0, 0, (0, .12, -.50), 220, 12); pic = picture(1); B.sheet([(453, 265), (458, 256), (472, 254), (498, 266), (540, 263), (570, 252), (592, 262), (606, 275), (602, 290), (588, 301), (570, 309), (544, 318), (525, 311), (505, 312), (486, 304), (475, 289), (456, 279)], lambda u, v: np.stack([(u - 530) * .0042, .22 - (v - 252) * .0024, -.17 - (v - 252) * .0052], 1), lambda u, v: {'tail0': 1.}, lambda u, v: pic(u, v), step=14); return B

def hum(B): pass
@animal
def zephy():
    B = bird('zephy', (.190, .235, .190), ((0, .72, .07), (.190, .180, .185)), None, None, lean=.55, tall=.98, reach=1.45, flap=9.5, amp=.95, wag=.05, wagrate=3, ink='0B2B34', iris='4A2E20', eyedark=.6); teal, cream = rgb('1F9E93'), rgb('FFF0D2')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, teal, rgb('0F5E6C'), rgb('6FD3B4')); c = mix(c, gold(P, N), spiral(ax - .13, y - .82, .07, 1.8, .22) * (z < .12) * .9); bl = np.hypot(ax / .165, (y - .40) / .27); th = np.hypot(ax / .15, (y - .655) / .095); c = mix(c, cream, np.maximum((1 - ss(.88, 1.03, bl)) * (z > .02), (1 - ss(.85, 1.05, th)) * (z > .10))); c = blush(c, P, .115, .665, .040, k=.8); return mix(c, rgb('F0B93A'), spiral(x, y - .40, .080, 2.0, .24) * (z > .08))
    B.paint, B.lie = paint, bird_lie; B.fur = lambda P, near: np.where((P[:, 2] > .16) & (P[:, 1] > .62), .003, .022); B.hairs = 1700; B.faces = 3400; B.eyes(.098, .745, .210, .052, .064, turn=.62)
    B.solid('gloss', rope([(0, .700, .245), (0, .690, .38), (0, .705, .54)], [.026, .015, .004]), (-.04, .65, .2), (.04, .74, .56), .009, 'head', rgb('5A3A20'), faces=240); feet(B, .06, .22, .02, r=.013, size=.5)
    spread(B, 1, [(258, 162), (243, 144), (221, 116), (195, 87), (165, 63), (135, 45), (105, 32), (75, 26), (47, 28), (32, 38), (32, 48), (46, 46), (60, 62), (68, 68), (75, 87), (88, 101), (86, 112), (97, 131), (106, 142), (109, 154), (124, 165), (134, 171), (150, 178), (162, 187), (178, 184), (193, 192), (212, 186), (228, 170)], (248, 160), (-.845, -.535), (.535, -.845), .0046, (.13, .54, -.02), 'body')
    paths = [[(dx * .15, .25, -.12), (dx * .5, .10, -.32), (dx, -.04, -.55), (dx * 1.5, -.02 + .05 * abs(dx) * 4, -.80), (dx * 1.9, .10, -.98)] for dx in (-.30, -.15, 0, .15, .30)]
    blue = lambda j, a, s_, N: mix(mix(rgb('167F86') * np.ones((len(a), 1)), rgb('1F6FC0'), a), np.where((s_ > .80)[:, None], rgb('F0C04A'), rgb('2A8FD0') * np.ones((len(a), 1))), .35 * (1 - a))
    ropes(B, 'body', paths, [.030, .040, .034, .022, .040], blue, stiff=70, damp=5, fall=.8, blow=12, faces=300); return B

@animal
def pyra():
    B = bird('pyra', (.215, .285, .215), ((0, .80, .08), (.215, .205, .205)), None, None, lean=.80, tall=1.12, reach=2.2, flap=1.5, amp=.80, glide=.25, wag=.04, wagrate=1.6, ink='5A1408', iris='C2701E', eyedark=.35); red, cream, fire = rgb('E0501C'), rgb('FFDDA0'), rgb('FFC23C')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, red, rgb('A52A10'), rgb('FF9A2E')); f = np.minimum(np.hypot((ax - .08) / .125, (y - .79) / .130), np.hypot(ax / .11, (y - .71) / .07)); c = mix(c, cream, (1 - ss(.88, 1.05, f + (st - .5) * .1)) * (z > .10)); bl = np.hypot(ax / .185, (y - .42) / .30); c = mix(c, fire, (1 - ss(.80, 1.03, bl + (st - .5) * .15)) * (z > 0)); return blush(c, P, .135, .745, .042, k=.7)
    B.paint, B.lie = paint, bird_lie; B.fur = lambda P, near: np.where((P[:, 2] > .18) & (P[:, 1] > .66), .004, .032); B.hairs = 2000; B.faces = 3800; B.eyes(.095, .815, .240, .062, .078, turn=.45); beak(B, (0, .765, .270), .075, .030, drop=.5); feet(B, .08, .18, .03, size=.8)
    spread(B, 2, [(205, 194), (199, 170), (190, 152), (170, 138), (149, 129), (130, 111), (113, 82), (109, 62), (113, 46), (127, 35), (140, 34), (150, 22), (130, 14), (105, 19), (86, 35), (75, 58), (62, 78), (55, 85), (52, 110), (55, 135), (63, 154), (67, 174), (82, 192), (100, 195), (130, 199), (160, 203), (188, 203)], (194, 184), (-.505, -.863), (.863, -.505), .0066, (.15, .60, .0), 'body')
    flame = lambda j, a, s_, N: mix(mix(rgb('C93A14') * np.ones((len(a), 1)), rgb('FF8A1E'), ss(0, .45, a)), rgb('FFD45A'), ss(.35, 1, a) * .85 + .30 * (s_ - .5))
    ropes(B, 'body', [[(dx * .12, .26, -.14), (dx * .45, .10 - .3 * abs(dx), -.42), (dx * .95, .0, -.78), (dx * 1.45, .06 + .4 * abs(dx), -1.14), (dx * 1.8, .22 + .5 * abs(dx), -1.40)] for dx in (-.30, -.19, -.09, 0, .09, .19, .30)], [.050, .066, .060, .042, .010], flame, stiff=54, damp=4.6, fall=.5, blow=14, faces=280)
    ropes(B, 'head', [[(dx * .3, .98, .06), (dx * .8, 1.10 - abs(dx) * .4, -.06), (dx * 1.2, 1.12 - abs(dx), -.24), (dx * 1.4, 1.20 - abs(dx), -.38)] for dx in (-.14, -.05, .05, .14)], [.040, .040, .026, .006], flame, stiff=60, damp=5, fall=.3, blow=18, faces=170, name='crest'); return B

def horse_head(B, tone, at=(0, 1.08, .26), s=1.):
    a = V(*at); B.add('head', ell(a, (.195 * s, .185 * s, .205 * s)), .06); B.add('head', cap(a + V(0, -.045, .10), a + V(0, -.085, .245), .130 * s, .092 * s), .08)
    for q, x in (('L', 1), ('R', -1)): B.bone('ear' + q, 'head', a + V(.10 * x, .15, -.04), 'ear', x, 0, a + V(.17 * x, .34, -.06), 380, 14, 0, 5); B.add('ear' + q, leaf(a + V(.095 * x, .13, -.04), a + V(.175 * x, .355, -.06), .062, .020, (.2 * x, 0, 1), -.3, .5, .8), .03, 'ear')
    B.eyes(a[0] + .128, a[1] + .025, a[2] + .13, .064, .080, turn=.75); B.patch('mouth', a + V(0, -.125, .31), (0, -.10, 1), .070, .058, 'head', (0, 1, .1), .012)
def hooves(B, spots, tone, cuff, hoof, r=(.062, .046, .044)):
    """Legs that gallop on air: `spots` are where each starts, bends and ends, and its place in the beat."""
    for i, (x, y, z, kz, fz, ph, mid) in enumerate(spots):
        n = f'{i}'; a, b, c = V(x, y, z), V(x, y - .20, z + kz), V(x, y - .40, z + fz); B.bone('leg' + n, 'body', a, 'leg', np.sign(x), 0, None, ph, 6.4, .50, mid); B.bone('shin' + n, 'leg' + n, b, 'hair', np.sign(x), 0, c, 60, 6, 0, 2)
        B.add('leg' + n, cap(a, b, r[0], r[1]), .04, 'limb'); B.add('shin' + n, cap(b, c, r[1], r[2]), .02, 'limb'); B.add('shin' + n, cap(c, c + V(0, -.035, .015), .048, .054), .012, 'hoof')

@animal
def aeri():
    B = flyer('aeri', 0, butterfly=-1, tall=1.36, reach=2.0, flap=1.35, amp=.72, glide=.2, wag=.05, wagrate=2, ink='4A2A44', iris='8A5AA0', eyedark=.5); B.bone('body', None, (0, .62, -.05), 'root'); B.bone('neck', 'body', (0, .74, .18), 'neck'); B.bone('head', 'neck', (0, .98, .28), 'head'); white = rgb('FFF6EA')
    B.add('body', ell((0, .62, -.10), (.195, .205, .34)), .06); B.add('body', ell((0, .64, .14), (.175, .195, .18)), .08); B.add('neck', cap((0, .72, .18), (0, 1.0, .28), .135, .125), .08); horse_head(B, None, (0, 1.08, .32)); hooves(B, [(.105, .50, .20, .16, .06, 0, -.5), (-.105, .50, .20, .16, .06, 1.1, -.5), (.12, .50, -.32, -.05, -.18, 3.4, .5), (-.12, .50, -.32, -.05, -.18, 4.5, .5)], None, None, None)
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, white, rgb('E4CFC4'), rgb('FFFFFF')); c = mix(c, gold(P, N), w.get('hoof', 0)); c = mix(c, rgb('F0B93A'), np.maximum(spiral(z + .30, y - .62, .085, 2, .24), spiral(z - .10, y - .62, .075, 2, .24)) * (ax > .12) * (y > .46)); c = mix(c, rgb('F5B7A8'), w['ear'] * ss(.1, .5, N[:, 2]) * .8); return blush(c, P, .150, 1.02, .042, k=.7)
    B.paint = paint; B.fur = lambda P, near: np.where((P[:, 2] > .40) & (P[:, 1] > .9), .003, .014); B.lie = lambda P, N, near: np.tile(V(0, -.4, -1), (len(P), 1)); B.hairs = 1500; B.faces = 5200
    pink = lambda j, a, s_, N: mix(mix(rgb('E9839A') * np.ones((len(a), 1)), rgb('FBC0C4'), s_), rgb('C95C7E'), ss(.6, 1, a) * .4)
    ropes(B, 'head', [[(dx, 1.27 - i * .02, .32 - i * .09), (dx * 1.8 + .06 * sg, 1.20 - i * .07, .18 - i * .08), (dx * 2 + .10 * sg, 1.02 - i * .08, .06 - i * .06), (dx * 2 + .07 * sg, .86 - i * .07, -.02 - i * .05)] for i, (dx, sg) in enumerate(((.03, 1), (-.04, -1), (.02, 1), (-.03, -1), (0, 1)))], [.055, .062, .052, .012], pink, stiff=70, damp=6, fall=2, blow=16, faces=220, name='mane')
    ropes(B, 'head', [[(.0, 1.26, .36), (.07, 1.27, .46), (.10, 1.18, .52)], [(-.02, 1.26, .36), (-.08, 1.25, .45), (-.11, 1.16, .49)]], [.050, .045, .010], pink, stiff=160, damp=9, fall=1, blow=10, faces=150, name='fringe'); ropes(B, 'body', [[(dx * .3, .74, -.40), (dx, .78, -.60), (dx * 1.8, .60, -.82), (dx * 2.0, .38, -.94), (dx * 1.5, .22, -1.10)] for dx in (-.09, 0, .09)], [.050, .078, .080, .058, .010], pink, stiff=34, damp=3.8, fall=1.5, blow=16, faces=280)
    spread(B, 2, [(995, 219), (1005, 208), (1030, 198), (1048, 185), (1060, 166), (1068, 146), (1080, 121), (1105, 102), (1135, 85), (1167, 62), (1189, 33), (1200, 14), (1206, 17), (1205, 32), (1199, 52), (1217, 54), (1218, 62), (1211, 80), (1215, 101), (1207, 125), (1198, 141), (1190, 155), (1177, 169), (1160, 180), (1150, 191), (1130, 197), (1119, 211), (1100, 214), (1095, 226), (1070, 231), (1050, 237), (1030, 241), (1010, 234)], (1012, 214), (.759, -.651), (-.651, -.759), .0052, (.13, .78, .04), 'body'); return B

@animal
def kai():
    B = flyer('kai', 0, butterfly=-1, tall=1.34, reach=1.55, flap=1, amp=0, wag=.10, wagrate=5, sway=.10, ink='12284E', iris='7A4A24', eyedark=.5); B.bone('body', None, (0, .60, .04), 'root'); B.bone('neck', 'body', (0, .74, .08), 'neck'); B.bone('head', 'neck', (0, .98, .16), 'head'); white = rgb('EEEAF4'); blue, teal = rgb('2F6FB8'), rgb('38B0C0')
    B.add('body', ell((0, .58, .02), (.185, .225, .185)), .06); B.add('neck', cap((0, .70, .06), (0, 1.0, .16), .135, .120), .08); horse_head(B, None, (0, 1.08, .20)); T = [(0, .46, -.06), (0, .28, -.24), (0, .19, -.50), (0, .27, -.78), (0, .48, -.94), (0, .70, -.97)]; R = [.170, .155, .125, .092, .058, .034]; B.chain('tail', 'body', T, stiff=150, damp=8, blow=4); hooves(B, [(.115, .56, .12, .19, .15, 0, -.6), (-.115, .56, .12, .19, .15, 1.6, -.6)], None, None, None)
    for i in range(5): B.add(f'tail{i}', cap(T[i], T[i + 1], R[i], R[i + 1]), .07, 'tail')
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, white, rgb('C3C4E2'), rgb('FFFFFF')); back = ss(.02, -.12, z - (y - .6) * .25); c = mix(c, rgb('7FA6DC'), back * .8 * (1 - w['tail'])); along = np.arctan2(y - .75, z + .35); rm, i = scales(along * .55 + ax * .8, np.hypot(y - .75, z + .35), .095); sc = mix(mix(blue * np.ones((len(P), 1)), teal, i), rgb('A6E6E2'), ss(.60, .75, rm) * .5); sc = mix(sc, rgb('E8C36A'), ss(.86, .94, rm)); c = mix(c, sc, ss(.35, .6, w['tail'])); c = mix(c, rgb('EDB53C'), np.maximum(spiral(ax - .02, y - .62, .085, 2, .22) * (z > .1), spiral(z - .14, y - 1.02, .055, 1.7, .22) * (ax > .12))); c = mix(c, rgb('3C62B4'), w.get('hoof', 0)); c = mix(c, rgb('F5B7A8'), w['ear'] * ss(.1, .5, N[:, 2]) * .8); return blush(c, P, .150, 1.02, .040, k=.6)
    B.paint = paint; B.hairs = 0; B.faces = 5200; pic = picture(2); B.bone('fluke', 'tail4', T[-1], 'tail', 0, 5, (0, 1.02, -1.00), 60, 5, 0, 8)
    B.sheet([(92, 958), (82, 930), (62, 910), (33, 899), (20, 906), (13, 922), (6, 905), (13, 880), (30, 866), (55, 861), (75, 860), (86, 845), (82, 826), (64, 816), (44, 821), (37, 829), (36, 820), (46, 806), (70, 798), (100, 801), (125, 816), (145, 841), (167, 865), (176, 885), (171, 910), (154, 931), (125, 944), (106, 959)], lambda u, v: np.stack([.10 * np.sin((u - 90) * .02), .68 + (958 - v) * .0036, -.97 + (u - 96) * .0036 * 1.0], 1), lambda u, v: {'tail4': np.clip(1 - (958 - v) / 50, 0, 1), 'fluke': np.clip((958 - v) / 50, 0, 1)}, lambda u, v: pic(u, v), step=16)
    for s, x in (('L', 1), ('R', -1)): B.bone('fin' + s, 'head', (.15 * x, 1.05, .10), 'ear', x, 0, (.30 * x, 1.0, -.16), 200, 9, 0, 8); B.sheet([(311, 822), (290, 818), (262, 820), (240, 828), (226, 833), (240, 839), (247, 848), (250, 862), (242, 879), (262, 874), (280, 876), (283, 899), (296, 886), (312, 880), (316, 860), (314, 838)], lambda u, v, x=x: np.stack([x * (.145 + (312 - u) * .0014), 1.13 - (v - 820) * .0030, .10 - (312 - u) * .0032], 1), lambda u, v, s=s: {'fin' + s: 1.}, lambda u, v: pic(u, v), step=14)
    wave = lambda j, a, s_, N: mix(mix(rgb('2A4FA8') * np.ones((len(a), 1)), rgb('7FB4F0'), s_), rgb('E9F3FF'), ss(.7, 1, a) * .6)
    ropes(B, 'head', [[(dx, 1.26 - i * .055, .16 - i * .06), (dx * 1.4, 1.27 - i * .085, .0 - i * .055), (dx * 1.8, 1.18 - i * .10, -.18 - i * .035), (dx * 2, 1.22 - i * .11, -.34 - i * .02)] for i, dx in enumerate((.03, -.04, .04, -.03, .02))], [.050, .058, .046, .010], wave, stiff=52, damp=5, fall=1.2, blow=18, faces=210, name='mane'); return B

@animal
def astra():
    B = flyer('astra', 0, butterfly=-1, tall=1.36, reach=2.1, flap=1.25, amp=.78, glide=.2, wag=.07, wagrate=2.6, sway=.13, ink='160F38', iris='C2701E', eyedark=.35); B.bone('body', None, (0, .62, .16), 'root'); B.bone('neck', 'body', (0, .76, .22), 'neck'); B.bone('head', 'neck', (0, .92, .28), 'head'); violet, belly = rgb('3E2F86'), rgb('FBE2AE')
    B.add('body', ell((0, .60, .12), (.180, .200, .180)), .06); B.add('neck', cap((0, .70, .18), (0, .94, .28), .140, .140), .08); B.add('head', ell((0, 1.06, .32), (.250, .220, .225)), .06); B.add('head', cap((0, 1.0, .42), (0, .975, .53), .120, .075), .08); B.both('head', lambda x: ell((.12 * x, 1.0, .42), (.12, .10, .11)), .07)
    T = [(0, .54, .02), (0, .40, -.20), (0, .36, -.48), (0, .48, -.74), (0, .62, -.98), (0, .60, -1.24), (0, .46, -1.46)]; R = [.175, .165, .150, .125, .095, .065, .022]; B.chain('tail', 'body', T, stiff=90, damp=7, blow=3, soft=.92)
    for i in range(6): B.add(f'tail{i}', cap(T[i], T[i + 1], R[i], R[i + 1]), .08, 'tail')
    for q, x in (('L', 1), ('R', -1)): B.bone('ear' + q, 'head', (.17 * x, 1.20, .28), 'ear', x, 0, (.32 * x, 1.30, .18), 300, 12, 0, 6); B.add('ear' + q, leaf((.16 * x, 1.17, .28), (.345 * x, 1.31, .17), .060, .018, (.3 * x, .2, 1), -.3, .5, .8), .03, 'ear')
    hooves(B, [(.13, .58, .22, .14, .22, 0, -.35), (-.13, .58, .22, .14, .22, 2.0, -.35)], None, None, None, (.052, .042, .042)); C_ = np.array([V(*t) for t in T])
    def paint(P, N, w, st, st2):
        x, y, z = P.T; ax = np.abs(x); c = feathers(P, st, st2, violet, rgb('231A58'), rgb('6A58BE')); k = (_hh(np.floor(x * 20 + 3), np.floor(y * 20) * 3 + np.floor(z * 20) * 7) > .90) * (np.hypot(x * 20 % 1 - .5, (y + z) * 20 % 1 - .5) < .26); c = mix(c, rgb('F8D878'), k * 1.); under = ss(.30, .62, -N[:, 1] * .75 + N[:, 2] * .55 * (z > -.05)) * (1 - ss(.080, .115, ax)); under = np.where(y > .92, 0, under); s_ = np.hypot(z - .3, y - 1.0); c = mix(c, mix(belly * np.ones((len(P), 1)), rgb('E0A84A'), ss(.38, .46, np.abs((s_ * 9) % 1 - .5))), np.clip(under * 1.6, 0, 1) * (1 - w['limb'] if 'limb' in w else 1))
        f = np.minimum(np.hypot((ax - .09) / .145, (y - 1.045) / .130), np.hypot(ax / .15, (y - .975) / .085)); c = mix(c, rgb('FFF0DA'), (1 - ss(.90, 1.04, f)) * (z > .36) * (y > .86)); c = mix(c, rgb('E8AE3A'), w.get('hoof', 0) * .8); c = mix(c, rgb('C9A0E0'), w['ear'] * ss(.0, .4, N[:, 2])); return blush(c, P, .165, .985, .042, k=.7)
    B.paint = paint; B.hairs = 0; B.faces = 6200; B.eyes(.112, 1.075, .505, .066, .082, turn=.42); B.patch('mouth', (0, .945, .59), (0, -.10, 1), .080, .066, 'head', (0, 1, .1), .012)
    for x in (1, -1): B.solid('gloss', union(rope([(.08 * x, 1.24, .28), (.13 * x, 1.38, .22), (.20 * x, 1.52, .18), (.21 * x, 1.64, .20)], [.026, .023, .017, .006]), cap((.14 * x, 1.40, .21), (.06 * x, 1.52, .16), .017, .006), cap((.19 * x, 1.50, .18), (.29 * x, 1.56, .14), .015, .005)), V(min(.02 * x, .32 * x), 1.2, .08), V(max(.02 * x, .32 * x), 1.68, .34), .013, 'head', GOLD, faces=420)
    lil = lambda j, a, s_, N: mix(rgb('B08AD8') * np.ones((len(a), 1)), rgb('E6CDF6'), s_); ropes(B, 'head', [[(dx, 1.24 - i * .08, .18 - i * .05), (dx * 2, 1.20 - i * .10, .04 - i * .04), (dx * 2.4, 1.10 - i * .10, -.10 - i * .03)] for i, dx in enumerate((.02, -.05, .05, 0))], [.052, .050, .010], lil, stiff=90, damp=7, fall=1, blow=14, faces=150, name='mane')
    spread(B, 2, [(541, 141), (529, 119), (510, 102), (483, 89), (455, 80), (429, 77), (409, 83), (408, 88), (424, 93), (432, 110), (425, 130), (419, 150), (422, 153), (440, 149), (454, 155), (469, 170), (474, 190), (476, 196), (486, 188), (508, 182), (524, 189), (541, 193), (546, 166)], (536, 146), (-.913, -.407), (.407, -.913), .0070, (.10, .76, .12), 'body'); return B

def fit(out, name):
    """How far its picture has to reach, found by having it do everything it does, whichever way it faces."""
    import look, math, struct
    f = f'{out}/{name}.lcr'; p0 = look.Pet(out, name); S = 420; sc = S / 2 / max(1.6, p0.reach * 1.35); far = 0
    legs = p0.foot(0) is not None
    for act, high, speeds in [('stand', 0, (0, .8, 2.2, 4))] + [(a, 0, (0,)) for a in ('sit', 'sleep', 'wave', 'stretch', 'lift', 'drink', 'glad', 'hug', 'peck', 'sniff', 'beg')] + [('held', 1.2, (0, 3)), ('fall', 1.2, (0,)), ('stand', .5, (2.5,)), ('fly', 1.2, (0, 1.5, 3, 5))]:
        for v in speeds:
            for yaw in (0, .6, 1.25, math.pi / 2, 2.4, math.pi, -1.25):
                p = look.Pet(out, name, 9)
                for i in range(100):
                    p.step(act=act, yaw=yaw, high=high, dx=v * math.sin(yaw) / 60, dz=v * math.cos(yaw) / 60, wind=.8 * math.sin(i * .05), vh=math.sin(i * .1) * 2 if high else 0)
                    if i > 50 and i % (9 if v or act == 'fly' else 24) == 0:
                        a = p.draw(S, scale=sc, cx=S / 2, cy=S * .70)[..., 3] > 30; y, x = np.nonzero(a)
                        if len(x): far = max(far, abs(x - S / 2).max() / sc, (S * .70 - y.min()) / sc / 1.4, (y.max() - S * .70) / sc / .6)
    b = bytearray(open(f, 'rb').read()); struct.pack_into('<f', b, 16 + 4 * KEYS.index('reach'), far * 1.03); open(f, 'wb').write(bytes(b)); return far

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    for n in sys.argv[2:] or list(ALL): ALL[n]().make(out); print(f'    reaches {fit(out, n):.2f}')
