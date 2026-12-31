"""Sows the grass of the painted hills: reads each scene's land and writes `name.lgr`, one line for every blade, with
where it stands, how tall it is and the colour of the paint under it. `python3 meadow.py <Painted folder> [names]`."""
import sys, struct
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

# name: the land's picture, where it lies in the scene, how tall and far apart the grass is close up, the near and far
# heights and how small things are far away, and below what height there is only water.
LAND = dict(
    today=('today-hills', (0, 310, 390, 250), 9.8, (484, 325, .48), 474), train=('train-land', (0, 200, 390, 360), 9.8, (430, 238, .40), 452),
    fuel=('fuel-land', (0, 110, 390, 390), 10.0, (476, 330, .50), 474), sleep=('sleep-isle', (0, 280, 200, 130), 8.4, (444, 309, .54), 372), lab=('lab-hills', (0, 240, 390, 80), 7.6, (316, 260, .66), 320))
SEA = [360, 355, 355, 355, 355, 358, 364, 367, 369, 369, 364, 364, 363, 363, 361, 361, 361, 363, 365, 372, 374]  # Where the night's sea begins, as in `PetField`.
# The ball trees that stand on each hill, as in `PaintedScenery`: across, down, and how large the crown is.
TREES = dict(today=[(22, 346, 7), (42, 340, 8), (64, 338, 8.5), (88, 339, 8), (110, 344, 7), (282, 340, 8), (306, 334, 9), (332, 332, 9), (357, 335, 8), (34, 428, 13), (66, 434, 10), (352, 426, 14), (318, 434, 10)],
    train=[(16, 246, 8), (40, 240, 9), (66, 238, 9.5), (92, 240, 9), (118, 246, 8), (262, 262, 7), (286, 252, 8), (312, 246, 8.5), (340, 245, 8.5), (368, 249, 8), (54, 402, 17), (100, 414, 12), (338, 408, 16), (300, 420, 11), (372, 428, 12)],
    fuel=[(196, 344, 8), (220, 350, 9), (372, 382, 8)], sleep=[(20, 316, 7), (42, 311, 8), (66, 310, 8), (90, 313, 7)], lab=[])
def behind(name, X, Y, h):
    """How much of a blade is left when it does not grow through the crown of a tree that stands before it."""
    for x, y, r in TREES[name]:
        d = abs(X - x)
        if Y > y + .4 or d > r: continue
        if (Y - y + 2 * r) ** 2 + d * d < r * r or (d < .24 * r and Y > y - r - 1): return 0
        if Y > y - 2 * r: h = min(h, Y - (y - 2 * r + (r * r - d * d) ** .5))
    return h
def sow(folder, name, seed=5):
    art, (lx, ly, lw, lh), tall, (near, far, small), end = LAND[name]; rng = np.random.default_rng(seed); a = np.asarray(Image.open(f'{folder}/{art}.webp').convert('RGBA'), float); H, W, _ = a.shape; k = W / lw; al = a[..., 3] / 255
    # Grass grows where the paint is green; not on the tiles, nor on the path.
    s = 1.6 * k; w = gaussian_filter(al, s) + 1e-6; r, g, b = [gaussian_filter(a[..., i] * al, s) / w for i in range(3)]; night = name in ('sleep', 'lab'); green = (g > r * .985) & (g > b * (.72 if night else 1.10)) & (al > .9)
    if name in ('today', 'train'): q = (a[..., 0] - a[..., 1]) * al; s = 3.4 * k; w = gaussian_filter(al, s) + 1e-6; m = gaussian_filter(q, s) / w; green &= gaussian_filter(q * q / np.maximum(al, .01), s) / w - m * m < 13 ** 2
    out = []; y = ly
    while y < min(ly + lh, end):
        f = np.clip((y - far) / (near - far), 0, 1); z = small + (1 - small) * f; gap = 3.35 * z ** .72
        for x in np.arange(lx + rng.uniform(0, gap), min(390, lx + lw), gap):
            X, Y = x + rng.uniform(-.5, .5) * gap, y + rng.uniform(-.5, .5) * gap * .9; i, j = int((X - lx) * k), int((Y - ly) * k)
            if not (0 <= i < W and 0 <= j < H) or not green[j, i] or (name == 'sleep' and Y > np.interp(X, np.arange(len(SEA)) * 10, SEA) - 3): continue
            c = a[max(0, j - 1):j + 2, max(0, i - 1):i + 2, :3].reshape(-1, 3).mean(0) * rng.uniform(.88, 1.16) * [rng.uniform(.95, 1.08), 1, rng.uniform(.88, 1.03)]; h = tall * z * rng.uniform(.62, 1.18) * (1.25 if rng.random() < .06 else 1)
            h = behind(name, X, Y, h)
            if h < 1.2: continue
            out.append((Y, X, h, z ** .7 * rng.uniform(.50, .78), *np.clip(c, 0, 255), rng.normal(0, .20), rng.integers(0, 256), rng.integers(0, 256)))
        y += gap * .86
    out.sort(); b = b'LGR1' + struct.pack('<5H', len(out), *[int(v * 10) for v in (lx, ly, lw, lh)])
    for Y, X, h, wd, r, g, bl, ln, st, ph in out: b += struct.pack('<HHBBBBBbBB', int(np.clip(X, 0, 390) * 100), int(Y * 100), int(min(255, h * 12)), int(min(255, wd * 100)), int(r), int(g), int(bl), int(np.clip(ln * 100, -90, 90)), int(st), int(ph))
    open(f'{folder}/{name}.lgr', 'wb').write(b); print(f'{name:6} {len(out)} blades {len(b) // 1024} KB')
if __name__ == '__main__':
    for n in sys.argv[2:] or LAND: sow(sys.argv[1], n)
