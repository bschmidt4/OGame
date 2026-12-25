"""Pictures: laying things out on a mesh's map, and saving them."""
import numpy as np
from PIL import Image

def spread(uv, val, size):
    """Fills every quad of the map with what its corners hold. uv: (faces, 4, 2), val: (faces, 4, n). Row 0 is the top."""
    out = np.zeros((size, size, val.shape[2]), np.float32); hit = np.zeros((size, size), bool)
    p = np.stack([uv[..., 0] * size - .5, (1 - uv[..., 1]) * size - .5], -1)
    for tri in ((0, 1, 2), (0, 2, 3)):
        q, a = p[:, tri], val[:, tri]; lo = np.maximum(np.floor(q.min(1) - .8).astype(int), 0); hi = np.minimum(np.ceil(q.max(1) + .8).astype(int), size - 1)
        d = (q[:, 1, 1] - q[:, 2, 1]) * (q[:, 0, 0] - q[:, 2, 0]) + (q[:, 2, 0] - q[:, 1, 0]) * (q[:, 0, 1] - q[:, 2, 1])
        for f in np.nonzero(np.abs(d) > 1e-9)[0]:
            x, y = np.meshgrid(np.arange(lo[f, 0], hi[f, 0] + 1), np.arange(lo[f, 1], hi[f, 1] + 1)); t = q[f]
            A = ((t[1, 1] - t[2, 1]) * (x - t[2, 0]) + (t[2, 0] - t[1, 0]) * (y - t[2, 1])) / d[f]; B = ((t[2, 1] - t[0, 1]) * (x - t[2, 0]) + (t[0, 0] - t[2, 0]) * (y - t[2, 1])) / d[f]; C = 1 - A - B
            slack = .75 / np.sqrt(abs(d[f])); m = (A > -slack) & (B > -slack) & (C > -slack) & (~hit[y, x] | ((A > 0) & (B > 0) & (C > 0)))
            out[y[m], x[m]] = A[m][:, None] * a[f, 0] + B[m][:, None] * a[f, 1] + C[m][:, None] * a[f, 2]; hit[y[m], x[m]] = True
    return out, hit

def bleed(im, hit, rounds=10):
    """Runs the edges of each island outwards, so nothing foreign seeps in when the picture is seen small."""
    im = im.copy(); hit = hit.copy()
    for _ in range(rounds):
        s = np.zeros_like(im); c = np.zeros(hit.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)): h = np.roll(hit, (dy, dx), (0, 1)); s += np.roll(im, (dy, dx), (0, 1)) * h[..., None]; c += h
        new = ~hit & (c > 0); im[new] = s[new] / c[new][:, None]; hit |= new
    return im

def save_png(a, path): Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(path, optimize=True)
