"""A painted scene with the animals in it, filmed on a computer: for judging how they move before a phone is asked to."""
import math, sys, os, subprocess
from look import *
ART = os.path.join(HERE, '../../Packages/LumaUI/Sources/LumaUI/Painted'); Z = 2  # pixels to a point
LEAN = .408
PT = dict(nami=26, hana=26, kiko=26, mochi=26, taro=24, pippa=19, momo=20, yume=20, sakura=20, oro=24, nova=25, zephy=17, pyra=26, astra=26, aeri=27, kai=24)
class Beast:
    """What `PetLife` will do on the phone: a body that goes the way it faces and has to turn to go another."""
    def __init__(s, folder, name, x, y, head=1.2, seed=3):
        s.pet = Pet(folder, name, seed); s.name = name; s.x, s.y, s.head = x, y, head; s.v = 0; s.high = 0; s.vh = 0; s.act = 'sit'; s.goal = None; s.look = None; s.wet = 0; s.t = 0; s.top = 40; s.turn = 0; s.wake = None
    def go(s, x, y, top=46): s.goal = (x, y); s.top = top; return s
    def step(s, dt, stage):
        k = stage.size(s.y); ox, oy = s.x, s.y; s.t += dt; near = False
        flying = s.high > 1 or s.act == 'fly'
        if s.goal:
            dx, dz = (s.goal[0] - s.x) / k, (s.goal[1] - s.y) / LEAN / k; d = math.hypot(dx, dz); want = math.atan2(dx, dz); off = math.atan2(math.sin(want - s.head), math.cos(want - s.head)); near = d < 26
            rate = max(-1, min(1, off * 2.4)) * (3.4 if s.v > 60 else 2.7); s.turn += (rate - s.turn) * min(1, dt * 8); s.head += s.turn * dt; go = s.top * (max(.18, math.cos(min(1.45, abs(off)))) if not flying else 1) * min(1, .30 + d / 38); s.v += max(-s.top * 3.2 * dt, min(s.top * 2.2 * dt, go - s.v))
            s.x += math.sin(s.head) * s.v * dt * k; s.y += math.cos(s.head) * s.v * dt * k * LEAN
            if d < max(4, s.v * .06): s.goal = None
        else:
            s.v = 0; s.turn = 0; f = getattr(s, 'face', None)
            if f is not None: off = math.atan2(math.sin(f - s.head), math.cos(f - s.head)); s.head += max(-2.2 * dt, min(2.2 * dt, off))
        dr = dict(dx=(s.x - ox) / k / PT[s.name], dz=(s.y - oy) / LEAN / k / PT[s.name], yaw=s.head, high=s.high / k / PT[s.name], vh=s.vh / PT[s.name], wind=.3 + .3 * math.sin(s.t * .9), wet=s.wet)
        if s.look: b = s.look; dr.update(looks=1, lx=(b[0] - s.x) / k / PT[s.name], ly=b[2] / k / PT[s.name], lz=(b[1] - s.y) / LEAN / k / PT[s.name])
        s.pet.step(dt, act=s.act if not s.goal or flying else 'stand', pace=min(1, s.v / 80), **dr)
class Stage:
    def __init__(s, place):
        s.place = place; W, H = 390, 470; s.W, s.H = W, H; im = lambda n: Image.open(f'{ART}/{n}.webp').convert('RGBA'); s.back = Image.new('RGBA', (W * Z, H * Z)); s.over = []
        def put(img, n, x, y, w, h): a = im(n).resize((int(w * Z), int(h * Z)), Image.LANCZOS); img.alpha_composite(a, (int(max(0, x * Z)), int(max(0, y * Z))), (int(max(0, -x * Z)), int(max(0, -y * Z))))
        def tree(n, x, y, h): a = im(n); w = h * a.width / a.height; f = Image.new('RGBA', s.back.size); put(f, n, x - w / 2, y - h * .97, w, h); s.over.append((y, np.asarray(f).copy()))
        if place == 'fuel':
            put(s.back, 'day-back', 0, 0, 390, 560); put(s.back, 'cloud', 210, 176, 90, 60); put(s.back, 'cloud', 60, 112, 75, 50); put(s.back, 'fuel-land', 0, 110, 390, 390)
            f = Image.new('RGBA', s.back.size); put(f, 'big-tree', 0, 110, 230, 290); s.over.append((390, np.asarray(f).copy())); f = Image.new('RGBA', s.back.size); put(f, 'jug', 250, 216, 140, 200); s.over.append((404, np.asarray(f).copy()))
            for t in ((196, 344, 24), (220, 350, 27), (372, 382, 24)): tree('tree', *t)
            for t in ((18, 444, 26), (214, 446, 22)): tree('grass', *t)
            for t in ((48, 450, 25), (236, 444, 20)): tree('flowers', *t)
            f = Image.new('RGBA', s.back.size); put(f, 'fuel-sea', -30, 430, 450, 130); s.over.append((700, np.asarray(f).copy())); s.near, s.far, s.sizes = 478, 330, (.6, 1)
        else:
            put(s.back, 'day-back', 0, 0, 390, 560); put(s.back, 'cloud', 40, 112, 105, 69); put(s.back, 'cloud', 230, 158, 70, 46); put(s.back, 'sun', 234, 202, 132, 132); put(s.back, 'train-land', 0, 200, 390, 360)
            for x, y, r in ((16, 246, 8), (40, 240, 9), (66, 238, 9.5), (92, 240, 9), (118, 246, 8), (262, 262, 7), (286, 252, 8), (312, 246, 8.5), (340, 245, 8.5), (368, 249, 8), (54, 402, 17), (338, 408, 16), (372, 428, 12)): tree('tree', x, y, 3 * r)
            f = Image.new('RGBA', s.back.size); put(f, 'runner', 120, 258, 140, 170); s.over.append((428, np.asarray(f).copy())); s.near, s.far, s.sizes = 430, 238, (.46, 1)
        s.bg = np.asarray(s.back.convert('RGB')).astype(np.float32); s.cuts = (390, 404, 700) if place == 'fuel' else (428,); s.grass = Meadow(ART, place); s.pushes = []; s.was = {}
    def blow(s, beasts, dt):
        t = []
        for b in beasts:
            k = s.size(b.y); vx = (b.x - s.was.get(id(b), b.x)) / dt; s.was[id(b)] = b.x; side = abs(math.sin(b.head))
            if b.wet < .3 and b.high < 3: t.append((b.x, b.y, PT[b.name] * k * (.40 + .30 * side), PT[b.name] * k * .24, vx, 1))
        s.grass.step(dt, t + s.pushes)
    def size(s, y): f = min(1, max(0, (y - s.far) / (s.near - s.far))); return s.sizes[0] + (s.sizes[1] - s.sizes[0]) * f
    def frame(s, beasts):
        out = s.bg.copy(); things = [(z, a, None) for z, a in s.over] + [(b.y if b.wet < .3 else 702, None, b) for b in beasts]; things.sort(key=lambda t: t[0]); below = -1e3
        for z, a, b in things + [(1e3, None, None)]:
            if a is None or z in s.cuts:  # The grass that stands farther off than this one comes first.
                g = s.grass; c = g.draw(g.top - g.tall * 1.1, g.bottom - g.top + g.tall * 1.1 + 2, Z, below, z).astype(np.float32); y0 = int((g.top - g.tall * 1.1) * Z); n = min(c.shape[0], out.shape[0] - y0); c = c[:n]; out[y0:y0 + n] = c[..., :3] + out[y0:y0 + n] * (1 - c[..., 3:] / 255.); below = z
                if a is None and b is None: continue
            if a is not None: al = a[..., 3:] / 255.; out = a[..., :3] * al + out * (1 - al); continue
            k = s.size(b.y); u = PT[b.name] * k * Z; side = int(PT[b.name] * b.pet.reach * 2.1 * Z); X, Y = b.x * Z, b.y * Z; r = .55 * u * (1 - min(.6, b.high / 160))  # its shadow
            if b.wet < .3: yy, xx = np.ogrid[:out.shape[0], :out.shape[1]]; wide = r * (1 + .5 * abs(math.sin(b.head))); q = ((xx - X) / wide) ** 2 + ((yy - Y) / (r * .32)) ** 2; m = np.clip(1 - q, 0, 1)[..., None] * .42 * (1 - min(.8, b.high / 150)); out = out * (1 - m) + np.array([5, 20, 36]) * m
            c = b.pet.draw(side, scale=u, cx=side / 2, cy=side * .70); x0, y0 = int(X - side / 2), int(Y - b.high * Z - side * .70); x1, y1 = max(0, x0), max(0, y0); x2, y2 = min(out.shape[1], x0 + side), min(out.shape[0], y0 + side)
            if x2 <= x1 or y2 <= y1: continue
            c = c[y1 - y0:y2 - y0, x1 - x0:x2 - x0]; out[y1:y2, x1:x2] = c[..., :3] + out[y1:y2, x1:x2] * (1 - c[..., 3:] / 255.)
        return np.clip(out, 0, 255).astype(np.uint8)
def film(path, stage, seconds, director, fps=30):
    p = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{stage.W * Z}x{stage.H * Z}', '-r', str(fps), '-i', '-', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '18', '-movflags', '+faststart', path], stdin=subprocess.PIPE); keep = []
    for i in range(int(seconds * fps)):
        for j in range(2): cast = director(i / fps + j / fps / 2, 1 / fps / 2); stage.blow(cast, 1 / fps / 2)
        f = stage.frame(cast); p.stdin.write(f.tobytes())
        if i % fps == 0: keep.append(f)
    p.stdin.close(); p.wait(); return keep
