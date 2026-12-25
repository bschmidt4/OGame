"""A small tile of skin seen close: pores in a net of fine lines. python pores.py OUT.png"""
import sys, numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
from PIL import Image
N = 512; rng = np.random.default_rng(3)
g = 46; p = (np.stack(np.meshgrid(np.arange(g), np.arange(g)), -1).reshape(-1, 2) + rng.uniform(.1, .9, (g * g, 2))) / g
q = np.concatenate([p + [a, b] for a in (-1, 0, 1) for b in (-1, 0, 1)]); y, x = np.mgrid[0:N, 0:N] / N
d, _ = cKDTree(q).query(np.stack([x, y], -1).reshape(-1, 2), k=2); d = d.reshape(N, N, 2) * g
h = np.clip((d[..., 1] - d[..., 0]) * 2.2, 0, 1) ** .6 * .55                       # little plates between the lines
c = rng.random(len(p)) < .33; pq = np.concatenate([p[c] + [a, b] for a in (-1, 0, 1) for b in (-1, 0, 1)]); e, _ = cKDTree(pq).query(np.stack([x, y], -1).reshape(-1, 2)); e = e.reshape(N, N) * g
h -= .75 * np.exp(-(e / .26) ** 2)                                                   # pores
h = gaussian_filter(h, .9, mode='wrap'); s = 5.2
n = np.stack([(np.roll(h, 1, 1) - np.roll(h, -1, 1)) * s / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s / 2, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
Image.fromarray(((n * .5 + .5) * 255).round().astype(np.uint8)).save(sys.argv[1], optimize=True)
