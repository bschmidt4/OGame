"""Hair and beards, grown lock by lock from the scanned heads: rooted in the scalp, combed by a flow that belongs to the
style, and never let into the skin.
    python -I tools/art/hair.py WORK OUT --build a [--only crop,...]        (after garments.py has measured the body)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from garments import *
from people import FACE, SHAPES, shape, grows

face = FACE[build]; rng = np.random.default_rng(21 + build); STEP = .005; CROWN = np.array([0, 1.772, -.040])
unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)

def roots(count, where):
    """Points spread evenly over the skin, kept where hair grows."""
    q = V[F]; c = q.mean(1); m = (c[:, 1] > 1.48) & (np.abs(c[:, 0]) < .10); q, n = q[m], N[F][m]; a = np.linalg.norm(np.cross(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1]), axis=1) * np.maximum(where(c[m]), 0); i = rng.choice(len(q), count, p=a / a.sum())
    u, v = rng.random((2, count, 1)); w = np.stack([(1 - u) * (1 - v), u * (1 - v), u * v, (1 - u) * v], 1); p = (q[i] * w).sum(1); return p, unit((n[i] * w).sum(1))

def grow(p, n, L, flow, lift, layer, bend=.35, stop=None, wild=.0, cling=.35):
    """Walks every lock forward. layer: how far off the skin it settles. Gives the path of each and how many steps it lived."""
    k = int(np.ceil(L.max() / STEP)) + 1; path = np.empty((k + 1, len(p), 3)); path[0] = p - n * .0015; d = unit(n * lift[:, None] + flow(p, p, 0) * (1 - lift[:, None])); alive = np.ones(len(p), bool); life = np.full(len(p), float(k)); q = path[0].copy(); own = unit(rng.normal(size=p.shape)) * wild
    for j in range(1, k + 1):
        t = flow(q, p, j * STEP) + own; g = grad(q); s = flesh(q); under = np.clip((layer - s) / .004, 0, 1)[:, None]; up = (t * g).sum(1, keepdims=True); near = smooth01(1.56, 1.64, q[:, 1])[:, None]; t = unit(t - g * np.minimum(up, 0) * under - g * cling * near * (np.maximum(up, 0) + np.clip((s - layer) / .010, 0, 1.5)[:, None])); d = unit(d * (1 - bend) + t * bend); q = q + d * STEP
        s = flesh(q); need = np.minimum(layer, j * STEP * .8); low = s < need; q[low] += grad(q[low]) * (need[low] - s[low])[:, None]; path[j] = q
        done = alive & ((j * STEP >= L) | (stop(q) if stop else False)); life[done] = j; alive &= ~done
    return path, np.minimum(life, np.maximum(L / STEP, 1))

def resample(path, life, segs):
    t = np.linspace(0, 1, segs + 1)[:, None] * life[None]; i = np.minimum(t.astype(int), len(path) - 2); f = (t - i)[..., None]; c = np.arange(path.shape[1])[None]; return path[i, c] * (1 - f) + path[i + 1, c] * f    # segs+1, locks, 3

def out_of(c):  # which way is outwards, seen from the middle of the head
    m = np.array([0, 1.655, -.005]); a = c - m; a[..., 1] *= np.where(c[..., 1] < 1.60, .25, 1); return unit(a)

def ribbons(c, wide, tone=None, taper=1.7, out_=None, blunt=.06):
    """Paths into narrow blades that lie flat to the head and shade as if they were round."""
    S, K = c.shape[:2]; d = np.gradient(c, axis=0); d = unit(d); o = out_of(c) if out_ is None else out_; o = unit(o + rng.normal(0, .28, (1, K, 3))); side = unit(np.cross(d, o)); n = unit(np.cross(side, d)); t = np.linspace(0, 1, S)[:, None]
    w = (wide[None] * (np.minimum(t * 5 + .45, 1)) * (1 - t ** taper * (1 - blunt)) * .5)[..., None]; v = np.stack([c - side * w, c + side * w], 2); m = np.stack([unit(n - side * .55), unit(n + side * .55)], 2); a = np.arange(S - 1)[:, None] * K * 2 + np.arange(K) * 2
    f = np.concatenate([np.stack([a, a + 1, a + 2 * K], -1), np.stack([a + 1, a + 2 * K + 1, a + 2 * K], -1)]).reshape(-1, 3); shade = (tone if tone is not None else rng.uniform(.80, 1.16, K))[None] * (.50 + .56 * t ** .55); r = rng.random(K)
    return dict(far=[far(S, K, *q) for q in LEVELS], v=v.reshape(-1, 3), n=m.reshape(-1, 3), i=f, tone=np.repeat(shade[..., None], 2, 2).reshape(-1), dir=np.repeat(d[:, :, None], 2, 2).reshape(-1, 3), map=np.stack([np.broadcast_to(np.stack([r, r + wide * 14], -1)[None], (S, K, 2)), np.broadcast_to(t[..., None], (S, K, 2))], -1).reshape(-1, 2))

def far(S, K, step, every, sides=0):
    """Triangles of a coarser version: only some of the bends, only some of the locks."""
    j = np.unique(np.concatenate([np.arange(0, S - 1, step), [S - 1]])); k = np.arange(0, K, every); m = sides or 2; out_ = []
    for a, b in zip(j[:-1], j[1:]):
        for q in range(sides or 1): A, B, C, D = (a * K * m + k * m + q, a * K * m + k * m + (q + 1) % m, b * K * m + k * m + q, b * K * m + k * m + (q + 1) % m); out_ += [np.stack([A, B, C], -1), np.stack([B, D, C], -1)]
    return np.concatenate(out_)
LEVELS = [(2, 1), (4, 2), (99, 4)]

def tubes(c, r, sides=7):
    S, K = c.shape[:2]; d = unit(np.gradient(c, axis=0)); o = out_of(c); a = unit(np.cross(d, o)); b = np.cross(a, d); ph = np.arange(sides) * 2 * np.pi / sides; n = a[:, :, None] * np.cos(ph)[:, None] + b[:, :, None] * np.sin(ph)[:, None]; t = np.linspace(0, 1, S)[:, None]
    rr = r[None] * (1 + .10 * np.sin(t * 60 + rng.uniform(0, 9, K)) + rng.normal(0, .05, (S, K))) * np.where(t > .93, .62, 1); v = c[:, :, None] + n * rr[..., None, None]; q = np.arange(S - 1)[:, None, None] * K * sides + np.arange(K)[:, None] * sides; j = np.arange(sides); e = (j + 1) % sides
    A, B, C, D = q + j, q + e, q + K * sides + j, q + K * sides + e; f = np.concatenate([np.stack([A, B, C], -1).reshape(-1, 3), np.stack([B, D, C], -1).reshape(-1, 3)]); one = np.ones((S, K, sides)); g = rng.random(K)
    return dict(far=[far(S, K, q[0], 1, sides) for q in LEVELS], v=v.reshape(-1, 3), n=n.reshape(-1, 3), i=f, tone=((.62 + .40 * t ** .6) * rng.uniform(.82, 1.12, K))[..., None].repeat(sides, 2).reshape(-1), dir=np.repeat(d[:, :, None], sides, 2).reshape(-1, 3), map=np.stack([(g[:, None] + j * .09) * one, t[..., None] * one * 5], -1).reshape(-1, 2))

def save(name, parts, bones="head", morphs=False):
    A = {k: np.concatenate([p[k] for p in parts]) for k in ("v", "n", "tone", "dir", "map")}; at = np.cumsum([0] + [len(p["v"]) for p in parts[:-1]]); i = np.concatenate([p["i"] + a for p, a in zip(parts, at)]); v = A["v"]; c = len(v); B = np.zeros((c, 4), int); W = np.zeros((c, 4)); B[:, 0] = HEAD; W[:, 0] = 1
    if bones == "tail":  # what hangs behind swings on two bones of its own
        h1 = COUNT - 5; free = np.concatenate([np.full(len(p["v"]), p.get("free", 0.0)) for p in parts]); k = free * smooth01(1.715, 1.665, v[:, 1]) if name.startswith("hair_tail") else free * smooth01(1.60, 1.54, v[:, 1]); low = smooth01(1.61, 1.53, v[:, 1]); B[:, 1], B[:, 2] = h1, h1 + 1; W[:, 0], W[:, 1], W[:, 2] = 1 - k, k * (1 - low), k * low
    d = unit(A["dir"] - A["n"] * (A["dir"] * A["n"]).sum(1, keepdims=True)); D = dict(v=v, n=A["n"], t=np.concatenate([d, np.ones((c, 1))], 1), i=i.reshape(-1), col=np.stack([A["tone"]] * 3 + [np.ones(c)], 1), uv=v[:, :2], uv2=np.stack([v[:, 2], np.zeros(c)], 1), map=A["map"], bones=B, w=W); meta = {"far": [.0025, .0070, .0180]}
    for j in range(3): D["i%d" % (j + 1)] = np.concatenate([p["far"][j] + a for p, a in zip(parts, at)]).reshape(-1)
    if morphs:
        for j, k in enumerate((0, 2, 3)): D["mv%d" % j] = v + shape(k, v, face); D["mn%d" % j] = A["n"]
        meta["shapes"] = [SHAPES[k] for k in (0, 2, 3)]
    write(out, name + "_" + tag, D, meta); print(name + "_" + tag, c, "points", len(i), "triangles", flush=True)

# ------------------------------------------------------------------ styles
scalp = lambda p: grows(p, face)[0]; beardy = lambda p: grows(p, face)[1]
down = np.array([0, -1, 0.0]); eddy = lambda p, f, a: a * np.stack([noise(p * f), noise(p * f + 11), noise(p * f + 23)], 1)
def away(p): d = p - CROWN; return unit(d * [1, .8, 1])
uni = lambda a, b, k: rng.uniform(a, b, k)

def crop():
    k = 6200; p, n = roots(k, scalp); top = smooth01(1.68, 1.74, p[:, 1]); L = uni(.022, .036, k) + top * uni(.016, .038, k)
    fl = lambda q, r, s: unit(away(q) + down * .25 + eddy(r, 26, .55) + [0, 0, .10]); c, l = grow(p, n, L, fl, uni(.15, .45, k), uni(.0025, .007, k) + top * uni(.002, .011, k), .34, wild=.13, cling=.7); save("hair_crop", [ribbons(resample(c, l, 6), uni(.0016, .0040, k))])
def curls():
    k = 3000; p, n = roots(k, scalp); L = uni(.030, .060, k); fl = lambda q, r, s: unit(out_of(q) * .75 + away(q) * .6 + down * .15 + eddy(r, 30, .5)); c, l = grow(p, n, L, fl, uni(.6, .9, k), uni(.004, .030, k), .25, wild=.25, cling=0); c = resample(c, l, 16); d = unit(np.gradient(c, axis=0)); o = out_of(c); a = unit(np.cross(d, o)); b = np.cross(a, d); t = np.linspace(0, 1, 17)[:, None]; ph = rng.uniform(0, 6.28, k) + t * uni(12, 20, k) * rng.choice([-1, 1], k); r = uni(.0030, .0065, k) * np.minimum(t * 5, 1)
    save("hair_curls", [ribbons(c + a * (np.cos(ph) * r)[..., None] + b * (np.sin(ph) * r)[..., None], uni(.0020, .0036, k), taper=4)])
def bob():
    k = 5400; part_ = .016; p, n = roots(k, lambda q: scalp(q) * (1 + 2.5 * np.exp(-((q[:, 0] - part_) / .012) ** 2) * (q[:, 1] > 1.69))); side = np.where(p[:, 0] > part_, 1.0, -1.0); end = 1.538 + .010 * noise(p * 30) + rng.normal(0, .004, k)
    def fl(q, r, s): hi = smooth01(1.695, 1.755, q[:, 1])[:, None]; ahead = (smooth01(.045, .085, q[:, 2]) * smooth01(1.60, 1.66, q[:, 1]))[:, None]; lat = np.stack([side, 0 * side, 0 * side], 1); return unit(down * (1.15 - hi) + lat * (hi * 1.1 + ahead * .9) + np.array([0, 0, -1]) * ahead * .8 + eddy(r, 18, .13))
    c, l = grow(p, n, np.full(k, .33), fl, uni(.10, .35, k), uni(.002, .017, k) * (1 - .5 * smooth01(.06, .09, p[:, 2])), .30, lambda q: q[:, 1] < end, .04, 1.1); save("hair_bob", [ribbons(resample(c, l, 11), uni(.0022, .0044, k), taper=5, blunt=.35)])
def combed(T, k, thin=(.0015, .0065)):
    """All of it drawn back over the skull to one point."""
    p, n = roots(k, scalp); fl = lambda q, r, s: unit(T - q); c, l = grow(p, n, np.full(k, .32), fl, uni(.05, .15, k), uni(*thin, k), .55, lambda q: np.linalg.norm(q - T, axis=1) < .0125); return ribbons(resample(c, l, 10), uni(.0022, .0042, k), taper=9, blunt=.7)
def ring(T, axis, r, thick=.0045):
    axis = unit(np.array(axis, float)); a = unit(np.cross(axis, [1, .1, .2])); b = np.cross(axis, a); ph = np.linspace(0, 2 * np.pi, 25)[:, None]; c = T + (np.cos(ph)[..., None] * a + np.sin(ph)[..., None] * b) * r; off = np.array([-1, 0, 1]) * thick * .8; return tubes(c + axis * off[None, :, None], np.full(3, thick * .55))
def tail():
    T = np.array([0, 1.700, -.108]); k = 1700; o = unit(rng.normal(size=(k, 3))) * (rng.random((k, 1)) ** .5) * .0115 * [1, 1, .4]; axis = np.array([0, .35, -1.0]); s0 = T + o; d0 = unit(axis + o * 28); L = uni(.17, .29, k); q = s0.copy(); path = [q.copy()]; d = d0.copy()
    for j in range(1, 61): d = unit(d * .90 + (down * 1.0 + np.stack([o[:, 0] * 9, 0 * o[:, 0], o[:, 2] * 6 - .10], 1) + eddy(s0 * 3 + [0, j * .002, 0], 9, .10)) * .16); q = q + d * STEP; s = flesh(q); low = s < .008; q[low] += grad(q[low]) * (.008 - s[low])[:, None]; path.append(q.copy())
    t = ribbons(resample(np.array(path), L / STEP, 14), uni(.0024, .0048, k), taper=2.5); t["free"] = 1.0; save("hair_tail", [combed(T, 3600), t, ring(T + [0, .002, -.006], [0, .35, -1], .0125)], "tail")
def braid():
    T = np.array([0, 1.585, -.080]); T = T + grad(T[None])[0] * (.008 - flesh(T[None])[0]); parts = [combed(T, 3400)]; y = np.linspace(0, 1, 90); ph = y * 2 * np.pi * 5.2; r = np.interp(y, [0, .15, .85, 1], [.011, .0135, .0095, .006])
    base = np.stack([0 * y, T[1] - y * .235, 0 * y + T[2] - .004], 1)
    for _ in range(3): s = flesh(base); need = .013 + r * .8; low = s < need; base[low] += np.array([0, 0, -1]) * (need[low] - s[low])[:, None]
    base[:, 2] = gaussian_filter(base[:, 2], 5, mode='nearest'); K = 130
    for j in range(3):
        a = ph + j * 2 * np.pi / 3; c = base + np.stack([np.sin(a) * r * 1.05, 0 * y, np.sin(2 * a) * r * .52], 1); o = rng.normal(0, .42, (K, 3)); o /= np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1); d = unit(np.gradient(c, axis=0)); u = unit(np.cross(d, [0, 0, 1.0])); w = np.cross(u, d); tw = a[:, None] * .35
        cc = c[:, None] + (u[:, None] * (o[:, 0] * np.cos(tw) - o[:, 1] * np.sin(tw))[..., None] + w[:, None] * (o[:, 0] * np.sin(tw) + o[:, 1] * np.cos(tw))[..., None]) * (r * .66)[:, None, None]; oo = unit(cc - c[:, None] + [0, 0, -.002]); t = ribbons(cc[::2], uni(.0022, .0036, K), taper=30, blunt=.8, out_=oo[::2]); t["free"] = 1.0; parts.append(t)
    e = base[-1]; k = 120; o = rng.normal(0, .0028, (k, 3)); t_ = np.linspace(0, 1, 6)[:, None, None]; tip = ribbons(e + o + t_ * (np.array([0, -.052, 0]) + o * 3.2), uni(.0018, .0032, k)); tip["free"] = 1.0; band = ring(e + [0, .002, 0], [0, 1, 0], .0078, .0036); band["free"] = 1.0; save("hair_braid", parts + [tip, band], "tail")
def knot():
    T = np.array([0, 1.7770, -.045]); T = T + grad(T[None])[0] * (.004 - flesh(T[None])[0]); C = T + [0, .030, -.006]; k = 900; a = unit(rng.normal(size=(k, 3)) * [.55, 1, .55]); u = unit(np.cross(a, rng.normal(size=(k, 3)))); w = np.cross(a, u); t = np.linspace(0, 1, 13)[:, None, None] * uni(1.6, 3.4, k)[None, :, None]; R = uni(.024, .0345, k)[:, None]
    ball = C + (u * np.cos(t) + w * np.sin(t)) * R * [1.12, .88, 1.12]; k2 = 40; loose_ = ribbons(ball, uni(.0026, .0050, k), out_=unit(ball - C), taper=6, blunt=.4); save("hair_knot", [combed(T, 3800), loose_, ring(T + [0, .004, 0], [0, 1, -.1], .0155)])
def locs():
    k = 190; p, n = roots(k * 14, scalp); keep = [0]
    for i in range(1, len(p)):
        if np.min(np.linalg.norm(p[keep] - p[i], axis=1)) > .0098: keep.append(i)
        if len(keep) >= k: break
    p, n = p[keep], n[keep]; k = len(p); side = np.where(p[:, 0] + rng.normal(0, .006, k) > 0, 1.0, -1.0); L = uni(.15, .27, k)
    def fl(q, r, s): hi = smooth01(1.70, 1.765, q[:, 1])[:, None]; ahead = (smooth01(.030, .075, q[:, 2]) * smooth01(1.52, 1.66, q[:, 1]))[:, None]; lat = np.stack([side, 0 * side, 0 * side], 1); return unit(down * (1.1 - hi * .8) + lat * (hi * .6 + ahead * .7) + np.array([0, 0, -1]) * (ahead * 1.2 + hi * .5) + eddy(r, 20, .15))
    c, l = grow(p, n, L, fl, uni(.35, .7, k), uni(.005, .022, k), .26, wild=.05, cling=.9); r = resample(c, l, 26); th = ribbons(np.repeat(r[::3], 5, 1) + rng.normal(0, .0036, (1, k * 5, 3)), uni(.0010, .0018, k * 5)); save("hair_locs", [tubes(r, uni(.0044, .0062, k)), th])
def crest():
    half = lambda p: scalp(p) * smooth01(.030, .018, np.abs(p[:, 0])) * (p[:, 1] > 1.60); k = 2600; p, n = roots(k, half); L = (uni(.055, .085, k) + .018 * smooth01(1.70, 1.77, p[:, 1])) * smooth01(1.58, 1.66, p[:, 1]).clip(.35); fl = lambda q, r, s: unit(out_of(r) * [.25, 1, 1] + np.array([0, .05, -.45]) * (.3 + s * 9) + np.stack([-r[:, 0] * 9, 0 * s * r[:, 0], 0 * r[:, 0]], 1) + eddy(r, 30, .22)); c, l = grow(p, n, L, fl, uni(.8, 1, k), uni(.001, .002, k), .30, wild=.10, cling=0); save("hair_crest", [ribbons(resample(c, l, 7), uni(.0022, .0044, k))])
lip = lambda p: beardy(p) * (p[:, 1] > face["mouth"] + face["top"] * (1 - np.clip(np.abs(p[:, 0]) / face["half"], 0, 1) ** 1.9) + .0012) * smooth01(.037, .030, np.abs(p[:, 0])) * (p[:, 2] > .08)
def not_lip(p): u = np.clip(np.abs(p[:, 0]) / face["half"], 0, 1); y = p[:, 1]; return ~((np.abs(p[:, 0]) < face["half"] * 1.06) & (y < face["mouth"] + face["top"] * (1 - u ** 1.9) + .001) & (y > face["mouth"] - face["low"] * (1 - u ** 2.4) ** .9 - .0015))
def whiskers(k, where, L, flow, lay, wide=(.0010, .0022), segs=4, wild=.22): p, n = roots(k, lambda q: where(q) * not_lip(q)); c, l = grow(p, n, L(p, k), flow, uni(.2, .5, k), uni(*lay, k), .32, wild=wild); return ribbons(resample(c, l, segs), uni(*wide, k), tone=uni(.72, 1.18, k))
stache = lambda p, r, s: unit(np.stack([np.sign(r[:, 0]) * (.30 + np.abs(r[:, 0]) * 20), -.75 + 0 * s * r[:, 0], .12 + 0 * r[:, 0]], 1) + eddy(r, 60, .15))
def moustache(): save("hair_moustache", [whiskers(1500, lip, lambda p, k: uni(.007, .012, k) + np.abs(p[:, 0]) * .12, stache, (.0012, .0045))], morphs=True)
full = lambda p: beardy(p) * (~(lip(p) > 0)); drop = lambda p, r, s: unit(down + np.stack([-r[:, 0] * 3, 0 * r[:, 0], .30 - 1.5 * s + 0 * r[:, 0]], 1) + eddy(r, 40, .30))
def beard(): save("hair_beard", [whiskers(1100, lip, lambda p, k: uni(.007, .013, k), stache, (.0010, .0035)), whiskers(4600, full, lambda p, k: uni(.009, .017, k) + .012 * smooth01(1.565, 1.535, p[:, 1]) * smooth01(.03, .08, p[:, 2]), drop, (.0010, .0060))], morphs=True)
def long_beard(): save("hair_long_beard", [whiskers(1400, lip, lambda p, k: uni(.012, .020, k) + np.abs(p[:, 0]) * .5, stache, (.0015, .0055)), whiskers(3900, full, lambda p, k: uni(.016, .030, k) + uni(.05, .125, k) * smooth01(1.585, 1.535, p[:, 1]) * smooth01(.02, .075, p[:, 2]), lambda p, r, s: unit(down * 1.2 + np.stack([-p[:, 0] * 11 * (s > .02), 0 * r[:, 0], .35 - 3.2 * s + 0 * r[:, 0]], 1) + eddy(r, 26, .28)), (.0015, .0085), (.0014, .0030), 7, .10)], morphs=True)

if __name__ == "__main__":
    for q in ("crop", "tail", "bob", "braid", "knot", "curls", "locs", "crest", "moustache", "beard", "long_beard"):
        if want(q): t0 = time.time(); globals()[q](); print("  %.0f s" % (time.time() - t0), flush=True)
