"""Films the animals exactly as the phone draws them: the same C code, here in Python's hands."""
import ctypes as C, os, subprocess, sys, tempfile
import numpy as np
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(HERE, '../../Packages/LumaCore/Sources/CLumaCreatures')
class Drive(C.Structure): _fields_ = [(n, C.c_float) for n in ('dx', 'dz', 'yaw', 'high', 'vh')] + [('act', C.c_int), ('pace', C.c_float), ('looks', C.c_int)] + [(n, C.c_float) for n in ('lx', 'ly', 'lz', 'wind', 'wet', 'happy')]
ACTS = {n: i for i, n in enumerate('stand sit sleep wave stretch lift drink glad hug shake held fall peck fly sniff beg'.split())}
def library():
    so = os.path.join(tempfile.gettempdir(), 'lc.so'); fs = [os.path.join(SRC, f) for f in ('body.c', 'move.c', 'draw.c', 'grass.c')]
    if not os.path.exists(so) or os.path.getmtime(so) < max(os.path.getmtime(f) for f in fs + [os.path.join(SRC, 'lc.h')]): subprocess.check_call(['clang', '-std=c11', '-Os', '-Wall', '-Wextra', '-fPIC', '-shared', '-I' + SRC + '/include', *fs, '-o', so, '-lm'])
    l = C.CDLL(so); l.lc_model_read.restype = l.lc_pet_new.restype = C.c_void_p; l.lc_model_read.argtypes = [C.c_char_p, C.c_size_t, C.c_char_p, C.c_int]; l.lc_pet_new.argtypes = [C.c_void_p, C.c_uint32]; l.lc_step.argtypes = [C.c_void_p, C.POINTER(Drive), C.c_float]; l.lc_draw.argtypes = [C.c_void_p, C.c_void_p, C.c_int] + [C.c_float] * 4; l.lc_model_tall.restype = l.lc_model_reach.restype = C.c_float; l.lc_model_tall.argtypes = l.lc_model_reach.argtypes = [C.c_void_p]; l.lc_foot.argtypes = [C.c_void_p, C.c_int] + [C.POINTER(C.c_float)] * 3 + [C.POINTER(C.c_int)]; l.lc_pet_free.argtypes = l.lc_model_free.argtypes = [C.c_void_p]; return l
L = library()
class Pet:
    def __init__(s, folder, name, seed=3):
        skin = Image.open(f'{folder}/{name}.webp').convert('RGBA'); s.data = open(f'{folder}/{name}.lcr', 'rb').read(); s.m = L.lc_model_read(s.data, len(s.data), skin.tobytes(), skin.width); assert s.m, name; s.p = L.lc_pet_new(s.m, seed); s.tall, s.reach = L.lc_model_tall(s.m), L.lc_model_reach(s.m); s.t = 0
    def __del__(s): L.lc_pet_free(s.p); L.lc_model_free(s.m)
    def step(s, dt=1 / 60, act='stand', **k): d = Drive(act=ACTS[act], pace=k.pop('pace', .5), **k); L.lc_step(s.p, C.byref(d), dt); s.t += dt
    def draw(s, side=200, scale=None, cx=None, cy=None, dusk=0.): b = np.zeros((side, side, 4), np.uint8); L.lc_draw(s.p, b.ctypes.data, side, side / 2 if cx is None else cx, side * .80 if cy is None else cy, scale or side * .62 / s.tall, dusk); return b
    def foot(s, i): a = [C.c_float() for _ in range(3)]; d = C.c_int(); return None if not L.lc_foot(s.p, i, *map(C.byref, a), C.byref(d)) else (*[q.value for q in a], d.value)
def over(b, bg=(222, 200, 140)): a = b[..., 3:] / 255.; return np.clip(b[..., :3] + np.array(bg) * (1 - a), 0, 255).astype(np.uint8)
def grid(rows, bg=(222, 200, 140)): return Image.fromarray(np.vstack([np.hstack([over(c, bg) for c in r]) for r in rows]))

class Tread(C.Structure): _fields_ = [(n, C.c_float) for n in ('x', 'y', 'wide', 'deep', 'vx', 'weight')]
class Weather(C.Structure): _fields_ = [('wind', C.POINTER(C.c_float)), ('winds', C.c_int), ('treads', C.POINTER(Tread)), ('count', C.c_int), ('t', C.c_float), ('flow', C.c_float), ('blow', C.c_float)]
L.lc_grass_read.restype = C.c_void_p; L.lc_grass_read.argtypes = [C.c_char_p, C.c_size_t]; L.lc_grass_step.argtypes = [C.c_void_p, C.POINTER(Weather), C.c_float]; L.lc_grass_draw.argtypes = [C.c_void_p, C.c_void_p, C.c_int, C.c_int] + [C.c_float] * 4; L.lc_grass_free.argtypes = [C.c_void_p]; L.lc_grass_span.argtypes = [C.c_void_p] + [C.POINTER(C.c_float)] * 3; L.lc_grass_blade.argtypes = [C.c_void_p, C.c_int] + [C.POINTER(C.c_float)] * 4
def wind_at(t, x=195):
    """`PaintedWind`, word for word."""
    import math; way = math.tanh(3 * math.sin(t * .043 + .9)); s = t - way * x / 170 + 40; breeze = .20 + .08 * math.sin(s * .53) + .05 * math.sin(s * 1.31 + 2); turn = s / 11; n = math.floor(turn); p = turn - n; rise = p / .14 if p < .14 else 1; gust = rise * rise * (3 - 2 * rise) * math.exp(-max(0, p - .14) * 5); size = .35 + .65 * abs(math.sin(n * 12.9898 + 4.1)); return min(1, max(-1, way * (breeze + .72 * gust * size + .10 * gust * math.sin(s * 5.3))))
class Meadow:
    def __init__(s, folder, name):
        s.data = open(f'{folder}/{name}.lgr', 'rb').read(); s.g = L.lc_grass_read(s.data, len(s.data)); assert s.g, name; a = [C.c_float() for _ in range(3)]; L.lc_grass_span(s.g, *map(C.byref, a)); s.top, s.bottom, s.tall = [v.value for v in a]; s.t = 120.; s.flow = 0.
    def __del__(s): L.lc_grass_free(s.g)
    def step(s, dt, treads=(), wind=None):
        s.t += dt; w = [wind_at(s.t, x * 30) if wind is None else wind for x in range(14)]; s.flow += (.25 * (-1 if w[6] < 0 else 1) + w[6] * 1.8) * dt; a = (C.c_float * 14)(*w); T = (Tread * max(1, len(treads)))(*[Tread(*t) for t in treads]); L.lc_grass_step(s.g, C.byref(Weather(a, 14, T, len(treads), s.t, s.flow, w[6])), dt)
    def draw(s, top, high, scale, a, b, wide=390): o = np.zeros((int(high * scale), int(wide * scale), 4), np.uint8); L.lc_grass_draw(s.g, o.ctypes.data, o.shape[1], o.shape[0], scale, top, a, b); return o
