"""Shapes as distances, their surfaces, and fur: shared by the scripts that make clothes and creatures."""
from common import *
from scipy.ndimage import map_coordinates, gaussian_filter, minimum_filter
from skimage.measure import marching_cubes

def point_normals(v, f):
    fn = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3 % f.shape[1]]] - v[f[:, 1]]) if f.shape[1] == 4 else np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.zeros_like(v)
    for k in range(f.shape[1]): np.add.at(n, f[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

def smin(a, b, k): h = np.maximum(k - np.abs(a - b), 0) / k; return np.minimum(a, b) - h * h * k * .25
def smax(a, b, k): return -smin(-a, -b, k)
def ell(p, c, r):
    q = (p - c) / r; k0 = np.linalg.norm(q, axis=1); k1 = np.linalg.norm(q / r, axis=1); return np.where(k1 > .001, k0 * (k0 - 1) / np.maximum(k1, .001), -min(r))
def cone(p, a, b, r1, r2):
    a, b = np.array(a, float), np.array(b, float); ba = b - a; h = np.clip(((p - a) @ ba) / (ba @ ba), 0, 1); return np.linalg.norm(p - a - h[:, None] * ba, axis=1) - r1 - (r2 - r1) * h
s01 = smooth01
_G = np.random.default_rng(5).random((32, 32, 32)).astype(np.float32); _G = gaussian_filter(_G, 1.0, mode='wrap'); _G = (_G - _G.mean()) / _G.std()
def noise(p): return map_coordinates(_G, (p % 32).T, order=1, mode='grid-wrap')


def solid(fn, lo, hi, h):
    """The surface of a field: looked for coarsely, then sampled finely only where it can be."""
    lo, hi = np.array(lo, float), np.array(hi, float); c = 6; H = h * c; n = np.ceil((hi - lo) / H).astype(int) + 1
    g = np.stack(np.meshgrid(*[lo[k] + H * np.arange(n[k]) for k in range(3)], indexing='ij'), -1).reshape(-1, 3); d = np.empty(len(g))
    for a in range(0, len(g), 400000): d[a:a + 400000] = fn(g[a:a + 400000])
    d = d.reshape(n)
    hot = minimum_filter(np.abs(d), 3) < H * 1.5; m = (n - 1) * c + 1; vol = np.repeat(np.repeat(np.repeat(np.sign(d), c, 0), c, 1), c, 2)[:m[0], :m[1], :m[2]].astype(np.float32)
    mask = np.zeros(m, bool)
    for i, j, k in np.argwhere(hot[:-1, :-1, :-1] | hot[1:, :-1, :-1] | hot[:-1, 1:, :-1] | hot[:-1, :-1, 1:]): mask[i * c:(i + 1) * c + 1, j * c:(j + 1) * c + 1, k * c:(k + 1) * c + 1] = True
    ix = np.argwhere(mask); val = np.empty(len(ix), np.float32)
    for a in range(0, len(ix), 400000): val[a:a + 400000] = fn(lo + ix[a:a + 400000] * h)
    vol[tuple(ix.T)] = val
    v, f, _, _ = marching_cubes(vol, 0.0); v = v * h + lo; q = f[np.random.default_rng(1).integers(0, len(f), 4000)]; m = np.cross(v[q[:, 1]] - v[q[:, 0]], v[q[:, 2]] - v[q[:, 0]]); m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-12); c = v[q].mean(1)
    out_ = np.mean(fn(c + m * h) > fn(c - m * h)); assert out_ > .8 or out_ < .2, out_; return v, f if out_ > .5 else f[:, ::-1]  # faces look away from the solid

def tufts(p, n, flow, long_, wide, count, rng, curl=.35, segs=3):
    """Locks of fur: each a narrow tapering blade that leaves along the skin's normal and is combed down the flow."""
    i = rng.integers(0, len(p), count); q, nn, fl = p[i] + rng.normal(0, .0012, (count, 3)), n[i], flow[i]; L = long_ * rng.uniform(.65, 1.25, count); r = rng.normal(0, .35, (count, 3))
    d0 = nn * .9 + fl * .55 + r * .5; d0 /= np.linalg.norm(d0, axis=1, keepdims=True); d1 = fl + nn * .12 + r * .4; d1 /= np.linalg.norm(d1, axis=1, keepdims=True)
    side = np.cross(d1, nn); side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9); vs, ns, k = [], [], np.linspace(0, 1, segs + 1); c = q - nn * .002
    for j, t in enumerate(k):
        if j: g = (1 - t) * d0 + t * d1; c = c + g / np.linalg.norm(g, axis=1, keepdims=True) * (L / segs)[:, None]
        w = (wide * (1 - t ** 1.6) * .5 + .00012) * rng.uniform(.9, 1.1, count); vs += [c - side * w[:, None], c + side * w[:, None]]; m = nn * (1 - .35 * t) + d1 * .1; m /= np.linalg.norm(m, axis=1, keepdims=True); ns += [m, m]
    v = np.stack(vs, 1).reshape(-1, 3); m = np.stack(ns, 1).reshape(-1, 3); s = 2 * (segs + 1); base = np.arange(count)[:, None] * s; f = []
    for j in range(segs): a = 2 * j; f += [base + [a, a + 1, a + 2], base + [a + 1, a + 3, a + 2], base + [a, a + 2, a + 1], base + [a + 1, a + 2, a + 3]]
    tone = np.repeat(rng.uniform(.80, 1.12, count), s) * np.tile(np.repeat(np.linspace(.62, 1.12, segs + 1), 2), count); return v, np.concatenate(f), m, tone

def from_arrays(name, v, f): return new_mesh(name, to_blender(v), f)
def modify(o, kind, **k):
    m = o.modifiers.new(kind, kind)
    for a, b in k.items(): setattr(m, a, b)
    only(o); bpy.ops.object.modifier_apply(modifier=m.name)
