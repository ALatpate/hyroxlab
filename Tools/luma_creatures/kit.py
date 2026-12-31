"""The clay the animals of the painted scenes are made of. An animal is described as simple rounded shapes on a
skeleton, with a rule for its colours; this melts the shapes into one skin, thins it, unwraps it, paints it, lays
its fur and writes the two files the app reads: `name.lcr`, the body, and `name.webp`, its painted skin."""
import struct, os, io
import numpy as np, numba, xatlas, fast_simplification
from skimage import measure
from PIL import Image
from scipy.spatial import Delaunay

V = lambda *a: np.array(a, float)
def nz(a): a = np.asarray(a, float); return a / max(1e-9, np.linalg.norm(a))
def rgb(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
def ss(a, b, x): x = np.clip((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x)
def mix(a, b, t): t = np.asarray(t); return a + (b - a) * (t[..., None] if np.ndim(t) else t)

# MARK: Shapes. Each is a distance: below nought is inside.
def ell(c, r):
    c, r = V(*c), V(*r)
    def f(P): q = (P - c) / r; a = np.linalg.norm(q, axis=-1); b = np.linalg.norm(q / r, axis=-1); return a * (a - 1) / np.maximum(b, 1e-6)
    return f
def turned(f, c, pitch=0, yaw=0, roll=0):
    """The same shape turned about a point."""
    c = V(*c); a, b, g = pitch, yaw, roll
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]]); Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]]); Z = np.array([[np.cos(g), -np.sin(g), 0], [np.sin(g), np.cos(g), 0], [0, 0, 1]])
    R = Y @ X @ Z
    return lambda P: f((P - c) @ R + c)
def cap(a, b, ra, rb, flat=(1, 1, 1)):
    fl = V(*flat); a, b = V(*a) * fl, V(*b) * fl; d = b - a; dd = max(1e-9, d @ d)
    def f(P): Q = P * fl; h = np.clip(((Q - a) @ d) / dd, 0, 1); return (np.linalg.norm(Q - a - h[..., None] * d, axis=-1) - (ra + (rb - ra) * h)) / max(fl)
    return f
def rope(pts, radii):
    """A tube through some points, as thick at each as asked."""
    fs = [cap(pts[i], pts[i + 1], radii[i], radii[i + 1]) for i in range(len(pts) - 1)]
    return lambda P: np.min([f(P) for f in fs], 0)
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
def leaf(base, tip, wide, thick, out=(0, 0, 1), cup=.0, blunt=.5, point=.5):
    """An ear, a petal or a fin: a leaf from `base` to `tip`, flat towards `out`."""
    base, tip = V(*base), V(*tip); up = tip - base; L = np.linalg.norm(up); up = up / L; o = V(*out); o = nz(o - up * (o @ up)); side = np.cross(up, o)
    def f(P):
        q = P - base; v = (q @ up) / L; u = q @ side; w = q @ o; vv = np.clip(v, 0, 1)
        half = wide * np.clip(1 - vv ** (1.2 + 3 * blunt), 0, 1) ** point * (.55 + .45 * np.sqrt(vv) + .35 * vv * (1 - vv)) + .008
        bow = cup * u * u / np.maximum(half, .05); a = np.abs(u) - half; e = np.abs(w - bow) - thick * (1.1 - .4 * vv); t = (np.abs(v - .5) - .5) * L
        return np.sqrt(np.maximum(a, 0) ** 2 + np.maximum(e, 0) ** 2 + np.maximum(t, 0) ** 2) + np.minimum(np.maximum(np.maximum(a, e), t), 0) - .008
    f.frame = (base, side, up, o, L, wide)
    return f

# MARK: Marks and textures
def _h(x, y, s=0): v = np.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453; return v - np.floor(v)
def noise(x, y, s=0):
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (_h(i, j, s) * (1 - f) + _h(i + 1, j, s) * f) * (1 - g) + (_h(i, j + 1, s) * (1 - f) + _h(i + 1, j + 1, s) * f) * g
def spiral(x, y, r, turns=2.2, wide=.30):
    """1 on the line of a curl of radius `r` about nought."""
    d = np.hypot(x, y); t = np.arctan2(y, x) / (2 * np.pi); a = np.abs(((d / r) * turns - t) % 1 - .5); return ss(wide + .07, wide - .07, .5 - a) * ss(r * 1.02, r * .94, d)
def flower(x, y, r, petals=5, turn=0.):
    """How far inside a flower: petals (0..1), and its middle."""
    d = np.hypot(x, y); t = np.arctan2(y, x) + turn; e = r * (.62 + .38 * np.abs(np.cos(t * petals / 2)) ** .6); return ss(e, e * .90, d), ss(r * .26, r * .20, d), np.abs(np.cos(t * petals / 2))
def scales(u, v, size):
    """Fish scales, or the print's waves: how near the rim of the scale a point is on, 0 to 1, and which it is."""
    best = np.full(np.shape(u), -1.); rim = np.zeros(np.shape(u)); idn = np.zeros(np.shape(u)); r0 = np.floor(v / (size * .5))
    for k in (0, 1, 2):
        r = r0 + k; off = (r % 2) * .5; c = np.floor(u / size - off + .5) + off; d = np.hypot(u / size - c, (v - r * size * .5) / size) / .56
        put = (d < 1) & (best < 0); rim[put] = d[put]; idn[put] = _h(c, r, 3)[put]; best[put] = 1
    return rim, idn
def fur(P, N, lie, a=95., b=9.):
    s = np.cross(N, lie); s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-6); x, y = (P * s).sum(1), (P * lie).sum(1); return noise(x * a, y * b), noise(x * a * .45 + 7, y * b * .55, 5)

class Art:
    """A piece of one of the athlete's own drawings, laid on a flat surface: matching corners in the drawing and on the
    surface say where."""
    sheets = {}
    def __init__(s, sheet, px, uv):
        if sheet not in Art.sheets: Art.sheets[sheet] = np.asarray(Image.open(sheet).convert('RGB'), float) / 255
        s.im = Art.sheets[sheet]; A = []; B = []
        for (x, y), (u, v) in zip(px, uv): A += [[u, v, 1, 0, 0, 0, -u * x, -v * x], [0, 0, 0, u, v, 1, -u * y, -v * y]]; B += [x, y]
        s.H = np.append(np.linalg.lstsq(np.array(A, float), np.array(B, float), rcond=None)[0], 1).reshape(3, 3)
    def at(s, u, v): q = np.stack([u, v, np.ones_like(u)], -1) @ s.H.T; return q[..., 0] / q[..., 2], q[..., 1] / q[..., 2]
    def __call__(s, u, v):
        x, y = s.at(np.asarray(u, float), np.asarray(v, float)); h, w, _ = s.im.shape; x = np.clip(x, 0, w - 2); y = np.clip(y, 0, h - 2); i, j = x.astype(int), y.astype(int); f, g = (x - i)[..., None], (y - j)[..., None]
        return (s.im[j, i] * (1 - f) + s.im[j, i + 1] * f) * (1 - g) + (s.im[j + 1, i] * (1 - f) + s.im[j + 1, i + 1] * f) * g

ROLES = dict(fix=0, root=1, spine=2, chest=3, neck=4, head=5, jaw=6, fu=10, fl=11, fp=12, hu=14, hl=15, hm=16, hp=17, leg=18, wing=20, wing1=21, wing2=22, hind=23, tail=30, ear=31, hair=32)
MATS = dict(skin=0, eye=1, mouth=2, gloss=3, thin=4, glow=5)
KEYS = 'tall reach hop period waddle wag wagrate flap amp lean fold upright ink_r ink_g ink_b iris_r iris_g iris_b eyedark shy glide butterfly sitlow sway'.split()

@numba.njit(cache=True)
def _spread(uv, F, n):
    who = np.full((n, n), -1, np.int32); ba = np.zeros((n, n, 3), np.float32)
    for t in range(len(F)):
        a, b, c = uv[F[t, 0]], uv[F[t, 1]], uv[F[t, 2]]; ar = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(ar) < 1e-9: continue
        for y in range(max(0, int(min(a[1], b[1], c[1])) - 1), min(n, int(max(a[1], b[1], c[1])) + 2)):
            for x in range(max(0, int(min(a[0], b[0], c[0])) - 1), min(n, int(max(a[0], b[0], c[0])) + 2)):
                px, py = x + .5, y + .5; w0 = ((b[0] - px) * (c[1] - py) - (b[1] - py) * (c[0] - px)) / ar; w1 = ((c[0] - px) * (a[1] - py) - (c[1] - py) * (a[0] - px)) / ar; w2 = 1 - w0 - w1; m = min(w0, w1, w2)
                if m > -.02 or (m > -.6 and who[y, x] < 0 and m > ba[y, x].min() - 9): 
                    if m <= -.02 and who[y, x] >= 0: continue
                    who[y, x] = t; ba[y, x, 0] = w0; ba[y, x, 1] = w1; ba[y, x, 2] = w2
    return who, ba

class Body:
    def __init__(s, name, plan='legs', seed=7, **k):
        s.name, s.plan, s.k = name, 0 if plan == 'legs' else 1, k; s.bones = []; s.ix = {}; s.shapes = []; s.parts = []; s.rng = np.random.default_rng(seed)
        s.fur = lambda P, near: np.zeros(len(P)); s.lie = lambda P, N, near: np.tile(V(0, -.25, -1), (len(P), 1)); s.paint = None; s.sharp = .03; s.faces = 7000; s.fine = .52; s.h = None; s.hairs = 4200; s.skin = 512; s.aok = .34
    def bone(s, name, parent, at, role='fix', side=0, step=0, tip=None, stiff=220., damp=11., fall=0., blow=8.):
        s.ix[name] = len(s.bones); s.bones.append([s.ix[parent] if parent else -1, ROLES[role], side, step, V(*at), V(*(tip if tip is not None else at)), stiff, damp, fall, blow]); return name
    def chain(s, name, parent, pts, role='tail', side=0, stiff=220., damp=11., fall=0., blow=8., soft=.85):
        """A row of bones through some points, each later and looser than the one before."""
        for i in range(len(pts) - 1): s.bone(f'{name}{i}', parent if i == 0 else f'{name}{i - 1}', pts[i], role, side, i, pts[i + 1], stiff * soft ** i, damp * soft ** (i / 2), fall, blow * (1 + .25 * i))
    def add(s, bone, f, k=.05, tag=None): s.shapes.append((bone, f, k, tag or bone))
    def both(s, bone, f, k=.05, tag=None):
        """The same on its left and its right. `f` takes 1 or -1, and `bone` ends in L and R."""
        for q, x in (('L', 1), ('R', -1)): s.add(bone + q if bone + q in s.ix else bone, f(x), k, (tag or bone) + ('' if tag else ''))
    def field(s, P):
        d = None
        for _, f, k, _t in s.shapes: e = f(P); d = e if d is None else smin(d, e, k)
        return d
    def part(s, mat, V_, F, bones, paint, N=None, uv=None, prop=0, hair=0):
        """A piece of its own beside the one skin: a beak, a bow, an eye. `bones` is one name, or weights by name."""
        s.parts.append(dict(mat=mat, v=np.asarray(V_, float), f=np.asarray(F, int), bones=bones, paint=paint, n=N, uv=uv, prop=prop))
    def solid(s, mat, f, lo, hi, h, bones, paint, prop=0, faces=None):
        v, t = surface(f, lo, hi, h)
        if faces: v, t = thin_out(v, t, max(24, faces * s.fine))
        s.part(mat, v, t, bones, paint, slope(f, v), prop=prop)
    def sheet(s, outline, frame, weights, paint, step=.09, bow=None):
        """A wing or a fin: a flat outline (u, v) stood in space by `frame(u, v)`, two-sided."""
        o = np.asarray(outline, float); a, b = o.min(0), o.max(0); G = np.stack(np.meshgrid(np.arange(a[0], b[0] + step, step), np.arange(a[1], b[1] + step, step)), -1).reshape(-1, 2)
        m = _dist(o, G); G = G[m > step * .45]; per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([o, o[:1]]), axis=0), axis=1))]); n = max(12, int(per[-1] / (step * .55))); t = np.linspace(0, per[-1], n, endpoint=False); c = np.vstack([o, o[:1]])
        E = np.stack([np.interp(t, per, c[:, 0]), np.interp(t, per, c[:, 1])], 1); Q = np.vstack([E, G]); T = Delaunay(Q).simplices; T = T[_dist(o, Q[T].mean(1)) > 0]
        P = frame(Q[:, 0], Q[:, 1]); e1, e2 = P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]; fn = np.cross(e1, e2); T = np.where((fn[:, 1] < 0)[:, None] if abs(fn[:, 1]).sum() > abs(fn[:, 0]).sum() else (fn[:, 0] < 0)[:, None], T[:, ::-1], T)
        nn = np.zeros_like(P); fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); [np.add.at(nn, T[:, i], fn) for i in range(3)]; nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        s.parts.append(dict(mat='thin', v=P, f=T, bones=weights(Q[:, 0], Q[:, 1]), paint=None, n=nn, uv=None, prop=0, flat=(Q, paint)))
    def patch(s, what, center, look, hw, hh, bone, up=(0, 1, 0), lift=.016, m=14, field=None, prop=0):
        """An eye or a mouth: a patch that follows the face, and is painted each time it is drawn."""
        look, up = nz(look), V(*up); ay = nz(up - look * (up @ look)); ax = np.cross(ay, look); g = np.linspace(-1, 1, m); U, W = np.meshgrid(g, g); P = (V(*center) + U[..., None] * hw * ax + W[..., None] * hh * ay).reshape(-1, 3) + look * .35; fld = field or s.field
        for _ in range(60): P = P - look * np.clip(fld(P), -.05, .05)[:, None] * .8
        P = P + look * lift; F = []
        for i in range(m - 1):
            for j in range(m - 1): a = i * m + j; F += [(a, a + 1, a + m), (a + 1, a + m + 1, a + m)]
        s.parts.append(dict(mat=what, v=P, f=np.array(F), bones=bone, paint=None, n=np.tile(look, (len(P), 1)), uv=np.stack([U.ravel() * .5 + .5, W.ravel() * .5 + .5], 1), prop=prop))
    def eyes(s, x, y, z, hw, hh, bone='head', turn=.34, up=.08, lift=.016, **k):
        for q in (1, -1): s.patch('eye', (x * q, y, z), (turn * q, up, 1), hw, hh, bone, (0, 1, -.1), lift, **k)
    def weigh(s, v):
        D = np.stack([f(v) for _, f, _, _ in s.shapes], -1); W = np.zeros((len(v), len(s.bones))); w = np.exp(-np.maximum(D - D.min(1, keepdims=True), 0) / s.sharp)
        for j, p in enumerate(s.shapes): W[:, s.ix[p[0]]] += w[:, j]
        for n, i in s.ix.items():  # What is on the left never pulls on what is on the right.
            if s.bones[i][2] and s.bones[i][1] in (10, 11, 12, 14, 15, 16, 17, 18): W[:, i] *= np.clip(.5 + v[:, 0] * s.bones[i][2] / .05, 0, 1)
        return W, D
    def make(s, out, view=False):
        # One skin.
        sh = [p[1] for p in s.shapes]; lo, hi = bounds(s.field); size = hi - lo; h = s.h or max(size) / 105; v, f = surface(s.field, lo, hi, h); f = biggest(v, f)
        v, f = compact(v, f); v, f = thin_out(v, f, s.faces * s.fine); n = slope(s.field, v); W, D = s.weigh(v); near = np.array([p[3] for p in s.shapes])[D.argmin(1)]
        VV, NN, FF, MM, PP, WW, own, uv0 = [v], [n], [f], [np.zeros(len(v), int)], [np.zeros(len(v), int)], [W], [np.zeros(len(v), int)], [np.zeros((len(v), 2))]; base = len(v)
        for i, p in enumerate(s.parts):
            w = np.zeros((len(p['v']), len(s.bones))); b = p['bones']
            for k, a in ({b: 1.} if isinstance(b, str) else b).items(): w[:, s.ix[k]] = a
            t = p['f']; nn = p['n']; c = np.cross(p['v'][t[:, 1]] - p['v'][t[:, 0]], p['v'][t[:, 2]] - p['v'][t[:, 0]])
            if p['mat'] != 'thin' and (c * nn[t[:, 0]]).sum() < 0: t = t[:, ::-1]
            VV.append(p['v']); NN.append(nn); FF.append(t + base); MM.append(np.full(len(p['v']), MATS[p['mat']])); PP.append(np.full(len(p['v']), p['prop'])); WW.append(w); own.append(np.full(len(p['v']), i + 1)); uv0.append(p['uv'] if p['uv'] is not None else np.zeros((len(p['v']), 2))); base += len(p['v'])
        v, n, f, mat, prop, W, own, uv0 = map(np.concatenate, (VV, NN, FF, MM, PP, WW, own, uv0)); painted = ~np.isin(mat[f[:, 0]], (1, 2))
        # Unwrapped.
        at = xatlas.Atlas(); fp = f[painted]; use, inv = np.unique(fp, return_inverse=True); at.add_mesh(v[use].astype(np.float32), inv.reshape(-1, 3).astype(np.uint32), n[use].astype(np.float32)); po = xatlas.PackOptions(); po.resolution = s.skin; po.padding = 3; po.bilinear = True; co = xatlas.ChartOptions(); co.max_iterations = 2; co.normal_deviation_weight = 1.2; at.generate(co, po)
        vm, idx, uv = at[0]; tex = max(at.width, at.height); uv = uv * [at.width / tex, at.height / tex]; src = use[vm]
        rest = np.unique(f[~painted]); re = np.full(len(v), -1); re[rest] = np.arange(len(rest)) + len(src)
        P, N, M, Q, Wt, O = [a[np.concatenate([src, rest]).astype(int)] for a in (v, n, mat, prop, W, own)]; UV = np.vstack([uv, uv0[rest]]); F = np.vstack([idx.astype(int), re[f[~painted]]])
        # Painted.
        k = s.skin; who, ba = _spread(uv * k, idx.astype(np.int64), k); yy, xx = np.nonzero(who >= 0); t = idx[who[yy, xx]].astype(int); w = np.clip(ba[yy, xx], 0, 1); w /= w.sum(1, keepdims=True); p3 = (P[t] * w[..., None]).sum(1); n3 = (N[t] * w[..., None]).sum(1); n3 /= np.maximum(np.linalg.norm(n3, axis=1, keepdims=True), 1e-9); o3 = O[t[:, 0]]
        img = np.zeros((k, k, 3)); col = np.zeros((len(p3), 3)); q = o3 == 0
        if q.any(): col[q] = s.colour(p3[q], n3[q])
        for i, p in enumerate(s.parts):
            q = o3 == i + 1
            if not q.any(): continue
            if 'flat' in p: loc = np.where(own == i + 1)[0]; two = np.zeros((len(v), 2)); two[loc] = p['flat'][0]; g = (two[np.concatenate([src, rest]).astype(int)][t[q]] * w[q][..., None]).sum(1); col[q] = p['flat'][1](g[:, 0], g[:, 1])
            else: col[q] = p['paint'](p3[q], n3[q]) if callable(p['paint']) else np.tile(p['paint'], (q.sum(), 1))
        img[yy, xx] = np.clip(col, 0, 1); have = who >= 0
        for _ in range(6):  # Colour runs a little past the edges, so that no seam shows.
            a = np.zeros_like(img); c = np.zeros((k, k))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)): r = np.roll(have, (dy, dx), (0, 1)); a += np.roll(img, (dy, dx), (0, 1)) * r[..., None]; c += r
            new = ~have & (c > 0); img[new] = a[new] / c[new][:, None]; have |= new
        img[~have] = col.mean(0); pic = Image.fromarray((img * 255 + .5).astype(np.uint8))
        # Its fur.
        H = s.lay(P, F, N, UV, M, O, W=Wt)
        s.write(out, P, N, UV, M, Q, Wt, F, H); pic.save(f'{out}/{s.name}.webp', quality=88, method=6); print(f"{s.name:8} {len(P):5} points {len(F):5} faces {len(H):5} hairs {len(s.bones):3} bones  {(os.path.getsize(f'{out}/{s.name}.lcr') + os.path.getsize(f'{out}/{s.name}.webp')) // 1024} KB  used {(who >= 0).mean():.0%}")
        return pic
    def colour(s, P, N):
        W, D = s.weigh(P); names = np.array([p[3] for p in s.shapes]); near = names[D.argmin(1)]; lie = s.lied(P, N, near); a, b = fur(P, N, lie); tag = {}
        w = np.exp(-np.maximum(D - D.min(1, keepdims=True), 0) / .022); w /= w.sum(1, keepdims=True)
        for j, nme in enumerate(names): tag[nme] = tag.get(nme, 0) + w[:, j]
        c = s.paint(P, N, tag, a, b); ao = 1.
        for r in (.06, .14, .28): ao = ao - s.aok * (1 - np.clip(s.field(P + N * r) / r, 0, 1)) * .5
        return c * np.clip(ao, .5, 1)[:, None]
    def lied(s, P, N, near): c = np.asarray(s.lie(P, N, near), float); c = c - N * (c * N).sum(1, keepdims=True); return c / np.maximum(np.linalg.norm(c, axis=1, keepdims=True), 1e-6)
    def lay(s, P, F, N, UV, M, O, W):
        t = F[(O[F[:, 0]] == 0)]; ar = np.linalg.norm(np.cross(P[t[:, 1]] - P[t[:, 0]], P[t[:, 2]] - P[t[:, 0]]), axis=1); L = s.fur(P[t].mean(1), None) if s.hairs else np.zeros(len(t)); s.hairs = int(s.hairs * .62); pr = ar * (L > .008)
        if pr.sum() <= 0: return []
        i = s.rng.choice(len(t), s.hairs, p=pr / pr.sum()); a, b = np.sqrt(s.rng.random(s.hairs)), s.rng.random(s.hairs); w = np.stack([1 - a, a * (1 - b), a * b], 1); T = t[i]; g = lambda A: (A[T] * w[..., None]).sum(1)
        p, n, uv, wt = g(P), g(N), g(UV), g(W); n /= np.linalg.norm(n, axis=1, keepdims=True); D = np.stack([f(p) for _, f, _, _ in s.shapes], -1); near = np.array([q[3] for q in s.shapes])[D.argmin(1)]; lie = s.lied(p, n, near); L = np.clip(s.fur(p, near), 0, .25); top = np.argsort(-wt, 1)[:, :2]; tw = np.take_along_axis(wt, top, 1); tw = tw[:, 0] / tw.sum(1)
        return [(p[j], n[j], lie[j], uv[j], top[j], tw[j], L[j], int(s.rng.integers(0, 256))) for j in range(s.hairs) if L[j] > .008]
    def write(s, out, P, N, UV, M, Q, W, F, H):
        ink = s.k.pop('ink', '0B1A1F'); iris = s.k.pop('iris', 'E89B28'); s.k.update(zip(('ink_r', 'ink_g', 'ink_b'), rgb(ink))); s.k.update(zip(('iris_r', 'iris_g', 'iris_b'), rgb(iris))); s.k.setdefault('tall', P[:, 1].max()); s.k.setdefault('reach', np.abs(P).max() * 1.12); s.k.setdefault('period', 1); s.k.setdefault('wagrate', 1.7)
        b = io.BytesIO(); b.write(b'LCR1' + struct.pack('<6H', len(s.bones), len(P), len(F), len(H), s.plan, 0)); vals = [0.] * 32
        for k, v in s.k.items(): vals[KEYS.index(k)] = float(v)
        b.write(struct.pack('<32f', *vals))
        for p, r, sd, st, at, tip, a, d, fa, bl in s.bones: b.write(struct.pack('<hBbBB', p, r, int(sd), st, 0) + struct.pack('<10f', *at, *tip, a, d, fa, bl))
        p16 = lambda a: struct.pack('<3h', *np.round(np.clip(a, -5.4, 5.4) * 6000).astype(int)); n8 = lambda a: struct.pack('<3b', *np.round(np.clip(a, -1, 1) * 127).astype(int)); top = np.argsort(-W, 1)[:, :4]; tw = np.take_along_axis(W, top, 1); tw = np.round(tw / tw.sum(1, keepdims=True) * 255).astype(int); u16 = lambda a: struct.pack('<2H', *np.round(np.clip(a, 0, 1) * 65535).astype(int))
        for i in range(len(P)): b.write(p16(P[i]) + n8(N[i]) + struct.pack('<B', M[i]) + u16(UV[i]) + struct.pack('<8B', *top[i], *tw[i]) + struct.pack('<2B', Q[i], 0))
        b.write(F.astype('<u2').tobytes())
        for p, n, l, uv, tp, w, L, dc in H: b.write(p16(p) + n8(n) + n8(l) + u16(uv) + struct.pack('<6B', *tp, int(w * 255), int(min(255, L * 1000)), dc, 0))
        open(f'{out}/{s.name}.lcr', 'wb').write(b.getvalue())

@numba.njit(cache=True)
def _dist(o, G):
    """How far inside an outline each point is; below nought is outside."""
    r = np.empty(len(G)); n = len(o)
    for i in range(len(G)):
        x, y = G[i]; best = 1e18; inside = False; j = n - 1
        for k in range(n):
            ax, ay = o[j]; bx, by = o[k]; dx, dy = bx - ax, by - ay; q = dx * dx + dy * dy; t = 0. if q == 0 else min(1., max(0., ((x - ax) * dx + (y - ay) * dy) / q)); best = min(best, (x - ax - t * dx) ** 2 + (y - ay - t * dy) ** 2)
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax: inside = not inside
            j = k
        r[i] = np.sqrt(best) * (1 if inside else -1)
    return r
def bounds(f, big=3.2, h=.10):
    g = np.arange(-big, big + h, h); G = np.stack(np.meshgrid(g, g, g, indexing='ij'), -1); D = np.concatenate([f(G[i:i + 8]) for i in range(0, len(g), 8)]); w = np.argwhere(D < h * 1.2); return g[w.min(0)] - h * 1.5, g[w.max(0)] + h * 1.5
def surface(f, lo, hi, h):
    ax = [np.arange(l, u + h, h) for l, u in zip(lo, hi)]; G = np.stack(np.meshgrid(*ax, indexing='ij'), -1); D = np.concatenate([f(G[i:i + 10]) for i in range(0, len(ax[0]), 10)]); v, t, _, _ = measure.marching_cubes(D, 0, spacing=(h,) * 3); v = v + np.array([a[0] for a in ax]); n = slope(f, v); c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    return v, t if (c * n[t[:, 0]]).sum() > 0 else t[:, ::-1]
def slope(f, v, e=.004): n = np.stack([f(v + e * np.eye(3)[i]) - f(v - e * np.eye(3)[i]) for i in range(3)], -1); return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
def biggest(v, f):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]]]); _, l = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(v), len(v))), False); keep = np.bincount(l) > len(v) * .02; return f[keep[l[f[:, 0]]]]
def compact(v, f): u, i = np.unique(f, return_inverse=True); return v[u], i.reshape(-1, 3)
def thin_out(v, f, n):
    if len(f) <= n: return v, f
    a, b = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=int(n)); return a.astype(float), b.astype(int)
