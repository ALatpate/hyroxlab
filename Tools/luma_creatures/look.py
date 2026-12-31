"""Films the animals exactly as the phone draws them: the same C code, here in Python's hands."""
import ctypes as C, os, subprocess, sys, tempfile
import numpy as np
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(HERE, '../../Packages/LumaCore/Sources/CLumaCreatures')
class Drive(C.Structure): _fields_ = [(n, C.c_float) for n in ('dx', 'dz', 'yaw', 'high', 'vh')] + [('act', C.c_int), ('pace', C.c_float), ('looks', C.c_int)] + [(n, C.c_float) for n in ('lx', 'ly', 'lz', 'wind', 'wet', 'happy')]
ACTS = {n: i for i, n in enumerate('stand sit sleep wave stretch lift drink glad hug shake held fall peck fly sniff beg'.split())}
def library():
    so = os.path.join(tempfile.gettempdir(), 'lc.so'); fs = [os.path.join(SRC, f) for f in ('body.c', 'move.c', 'draw.c')]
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
