"""Creatures with real anatomy: muscle and bone as shapes, a coat of combed locks grown over them.
    python -I tools/art/beasts.py OUT [--only wolf,...] [--h 0.0032]"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sculpt import *
out = sys.argv[1]; opt = lambda k, d: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d; chosen = opt("--only", ""); rng = np.random.default_rng(4)
HIPS, SPINE, CHEST, NECK, HEAD = range(5); SCAP, UPPER, FORE, FCAN, FHOOF, THIGH, SHIN, HCAN, HHOOF, EAR = range(10); L, R = 5, 16; TAIL1, TAIL2, NECK2, JAW = 27, 28, 29, 30
unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9); A3 = lambda *a: np.array(a, float)

class Field:
    def __init__(self): self.ops = []; self.clip = None; self.to = None; self.whole = self
    def part(self, clip): o = Field(); o.ops, o.whole, o.clip = self.ops, self, clip; return o   # one piece of it, cut off where clip is above nought
    def _add(self, bone, fn, k, cut): to = self.to; self.ops.append((bone, fn if to is None else (lambda p: fn(to.into(p)) * to.size), k, cut)); return self
    def ell(self, bone, c, r, k=.02, cut=False, turn=None): c, r = A3(*c), A3(*r); return self._add(bone, (lambda p: ell((p - c) @ turn, 0 * c, r)) if turn is not None else (lambda p: ell(p, c, r)), k, cut)
    def cone(self, bone, a, b, r1, r2, k=.02, cut=False, flat=None):
        a, b = A3(*a), A3(*b)
        if flat is None: fn = lambda p: cone(p, a, b, r1, r2)
        else:  # squeezed along one direction: ears, blades, cannon bones
            ax, s = unit(A3(*flat[0])), flat[1]; sq = lambda p: p + np.outer(((p - a) @ ax) * (s - 1), ax); fn = lambda p: cone(sq(p), a, sq(b[None])[0], r1, r2) / max(s, 1)
        return self._add(bone, fn, k, cut)
    def both(self, f):
        for s, side in ((1, L), (-1, R)): f(s, side)
    def __call__(self, p):
        d = np.full(len(p), 9.0)
        for _, fn, k, cut in self.ops: q = fn(p); d = smax(d, -q, k) if cut else (np.minimum(d, q) if k <= 0 else smin(d, q, k))
        return d if self.clip is None else np.maximum(d, self.clip(p))
    def weights(self, p, soft):
        W = np.zeros((len(p), 32)); D = np.stack([fn(p) for b, fn, k, cut in self.ops if not cut], 1); B = [b for b, fn, k, cut in self.ops if not cut]; e = np.exp(-(D - D.min(1, keepdims=True)) / soft)
        for j, b in enumerate(B): W[:, b] = np.maximum(W[:, b], e[:, j])
        i = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, i, 1); return i, w / w.sum(1, keepdims=True)

def surface(f, box, h, tris):
    v, t = solid(f, *box, h)
    if tris and len(t) > tris: o = from_arrays("b", v, t); modify(o, 'DECIMATE', ratio=tris / len(t)); me = o.data; me.calc_loop_triangles(); t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t); t = t.reshape(-1, 3); v = to_game(coords(me)); bpy.data.objects.remove(o)
    e = .0008; g = f.whole; n = unit(np.stack([g(v + np.eye(3)[k] * e) - g(v - np.eye(3)[k] * e) for k in range(3)], 1)); return v, t, n
def shade(f, v, n, reach):  # how open the surface is: hollows are dark
    a = np.ones(len(v))
    for r, w in ((reach * .35, .5), (reach, .5)): a -= w * np.clip(1 - f(v + n * r) / r, 0, 1)
    return np.clip(a, .12, 1)

def coat(f, v, t, n, spec, flow, count, segs=3, lift=lambda p: np.full(len(p), .30)):
    """spec(p, n): length, width, density at each point. Locks leave the skin, then lie down along the flow."""
    q = v[t]; c = q.mean(1); lift = lift(c); m = n[t].mean(1); ar = np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1); ln, wd, dn = spec(c, m); pr = ar * dn; i = rng.choice(len(t), count, p=pr / pr.sum()); w = rng.dirichlet((1, 1, 1), count)
    p = (q[i] * w[..., None]).sum(1); nn = unit((n[t[i]] * w[..., None]).sum(1)); le = ln[i] * rng.uniform(.62, 1.25, count); wi = wd[i] * rng.uniform(.7, 1.25, count); fl = unit(flow(p, nn)); fl = unit(fl - nn * (fl * nn).sum(1, keepdims=True)); fl = unit(fl + rng.normal(0, .12, (count, 3)))
    side = unit(np.cross(fl, nn)); path = [p - nn * .0015]; d = unit(nn * lift[i][:, None] + fl)
    for j in range(1, segs + 1): d = unit(d * .45 + fl * .75 + nn * (.05 if j < segs else 0)); x = path[-1] + d * (le / segs)[:, None]; s = f(x); low = s < .0012; x[low] += nn[low] * (.0016 - s[low])[:, None]; path.append(x)
    V, N, T = [], [], []
    for j, x in enumerate(path):
        u = j / segs; w_ = (wi * (1 - u ** 2.5 * .50) * (.72 if j == 0 else 1) * .5)[:, None]; V += [x - side * w_, x + side * w_]; mm = unit(nn + fl * .12); N += [unit(mm - side * .20), unit(mm + side * .20)]; T += [np.full(count, u)] * 2
    S_ = segs + 1; vv = np.stack(V, 1).reshape(-1, 3); nv = np.stack(N, 1).reshape(-1, 3); u = np.stack(T, 1).reshape(-1); base = np.arange(count)[:, None] * S_ * 2; order = rng.permutation(count)
    def tri(stations, every): k = base[order[::every]]; return np.concatenate([np.concatenate([k + [a * 2, a * 2 + 1, b * 2], k + [a * 2 + 1, b * 2 + 1, b * 2]]) for a, b in zip(stations[:-1], stations[1:])])
    return dict(v=vv, n=nv, u=u, root=np.repeat(p, S_ * 2, 0), rn=np.repeat(nn, S_ * 2, 0), dir=np.repeat(fl, S_ * 2, 0), rnd=np.repeat(rng.random(count), S_ * 2), per=S_ * 2, across=np.repeat(np.arange(count) % 997, S_ * 2) + np.tile([.001, .999], count * S_), i=tri(range(S_), 1), far=[tri([0, segs], 1), tri([0, segs], 2), tri([0, segs], 5)])

def eye(at, r, look, iris):  # the shader paints it from where on the ball a point lies
    look = unit(A3(*look)); a = unit(np.cross([0, 1, 0], look)); b = np.cross(look, a); t = np.linspace(0, 1.6, 12); ph = np.linspace(0, 2 * np.pi, 25)[:-1]; V, U, F_ = [], [], []
    for x in t:
        for y in ph: V.append(look * np.cos(x) + (a * np.cos(y) + b * np.sin(y)) * np.sin(x)); U.append((np.sin(x) * np.cos(y), np.sin(x) * np.sin(y)))
    for i in range(11):
        for k in range(24): p, q = i * 24 + k, i * 24 + (k + 1) % 24; F_ += [(p, p + 24, q), (q, p + 24, q + 24)]
    V = np.array(V); return V * r + A3(*at), np.array(F_), V, np.array(U), A3(*iris)

def bake_out(name, parts, eyes, fur=None, soft=.022):
    """parts: [field, box, h, triangles, kind, paint(p, n), soft, reach]"""
    A = None
    def add(d):
        nonlocal A
        if A is None: A = d; return
        at = len(A["v"]); d["i"] = d["i"] + at
        for k in A: A[k] = np.concatenate([A[k], d[k]])
    def pack(v, n, t, c, ao, kind, i, w, uv=None): one = np.ones(len(v)); return dict(v=v, n=n, t=np.stack([one, 0 * one, 0 * one, one], 1), i=t.reshape(-1), col=np.concatenate([np.clip(c, 0, 1), ao[:, None]], 1), uv=v[:, :2] if uv is None else uv, uv2=np.stack([v[:, 2], one * kind], 1), bones=i, w=w)
    first = None; skin = []
    for f, box, h, tris, kind, paint, sf, reach in parts:
        v, t, n = surface(f, box, h, tris); c = paint(v, n) if callable(paint) else np.tile(A3(*paint), (len(v), 1)); add(pack(v, n, t, c, shade(f.whole, v, n, reach), kind(v, n) if callable(kind) else kind, *f.weights(v, sf))); 
        if kind == 1 or callable(kind): skin.append((v, t, n)); first = first or (f.whole, paint, sf)
    for at, r, look, iris in eyes:
        for s in (1, -1):
            m = A3(s, 1, 1); v, t, n, uv, ir = eye(A3(*at) * m, r, A3(*look) * m, iris); one = np.zeros((len(v), 4)); one[:, 0] = 1; b = np.zeros((len(v), 4), int); b[:, 0] = HEAD; add(pack(v, n, t, np.tile(ir, (len(v), 1)), np.ones(len(v)), 4, b, one, uv))
    write(out, name, A); print(name, len(A["v"]), "points", len(A["i"]) // 3, "triangles", flush=True)
    if fur:
        f, paint, sf = first; at = np.cumsum([0] + [len(k[0]) for k in skin]); v, n = (np.concatenate([k[j] for k in skin]) for j in (0, 2)); t = np.concatenate([k[1] + o for k, o in zip(skin, at)]); t = t[np.abs(f(v[t].mean(1))) < .0015]; g = coat(f, v, t, n, *fur[:4], *fur[5:]);   # not on the caps where the pieces meet
        c = paint(g["root"], g["rn"]); z = g["rnd"][:, None]; c = c * (.86 + .24 * z); B, W = f.weights(g["root"], sf)
        first_ = g["root"][::g["per"]]; hollow = np.repeat(np.clip(shade(f, first_, g["rn"][::g["per"]], .05), 0, 1), g["per"]); G = pack(g["v"], g["n"], g["i"], c, (.42 + .58 * g["u"]) * hollow, 1 + .4 * np.clip(fur[4](g["root"]), 0, 1), B, W); G["t"] = np.concatenate([g["dir"], np.ones((len(c), 1))], 1); G["map"] = np.stack([g["across"], 1 - g["u"]], 1)
        for j in range(3): G["i%d" % (j + 1)] = g["far"][j].reshape(-1)
        write(out, name + "_fur", G, {"far": [.0040, .0110, .0300]}); print(name + "_fur", len(G["v"]), "points", len(g["i"]), "triangles", flush=True)

def mix(a, b, k): k = np.asarray(k)[:, None]; return a * (1 - k) + A3(*b) * k
def patches(p, f=9.0): return np.sin(p[:, 0] * f * 1.3 + p[:, 1] * f) * np.sin(p[:, 2] * f * 1.1 + p[:, 1] * f * .7 + 1) * .5 + np.sin(p[:, 2] * f * 2.3 + p[:, 0] * f * 1.7) * .25

# ------------------------------------------------------------------ the wolf
# Measured on photographs of wild wolves (iNaturalist). Body: a little longer than tall, back level from withers to croup, belly half way up,
# hocks a quarter of the way up and straight above the paws. Face, in spans between the eyes: cheek fur 2.8 wide, ears 1.2 tall and set 1.8 apart
# with round tips, nose .5 wide and 1.7 in front of the eyes, muzzle as deep as half its length and deeper towards the skull.
fm = lambda y, z: (y * .872, z + .018); hm = lambda y, z: (y * .886, z * 1.07)
WF = [A3(.065, .72, .22), A3(.085, .53, .34), A3(.080, .405, .23), A3(.080, .174, .258), A3(.080, .056, .253)]; WH = [A3(.070, .64, -.385), A3(.090, .455, -.305), A3(.080, .235, -.462), A3(.080, .056, -.440)]
class Frame:
    """A tilted space of its own for a head: x left, y up, z the way it looks, the origin midway between the eyes."""
    def __init__(self, at, down, size=1.0): c, s = np.cos(down), np.sin(down); self.size = size; self.o = A3(*at); self.m = np.array([[1, 0, 0], [0, c, s], [0, -s, c]])   # rows: where its axes point
    def into(self, p): return (p - self.o) @ self.m.T / self.size
    def out(self, q): return A3(*q) * self.size @ self.m + self.o
    def turn(self, d): return d @ self.m
WOLF_HEAD = Frame((0, .872, .625), .22, 1.09)
def before(p): z = p[:, 2]; return np.stack([p[:, 0], p[:, 1] / .88, np.where(z > 0, z * .93, z / 1.07)], 1)   # the space the body's markings are written in
def on_head(q): return s01(-.165, -.105, q[:, 2] * .87 + q[:, 1] * .5)
def wolf():
    f = Field(); E, C = f.ell, f.cone; H_ = WOLF_HEAD
    E(CHEST, (0, .612, .165), (.110, .172, .225), .06); E(CHEST, (0, .515, .230), (.056, .076, .165), .05); E(SPINE, (0, .625, -.07), (.108, .158, .250), .09); E(SPINE, (0, .643, -.225), (.098, .134, .195), .08); E(HIPS, (0, .680, -.375), (.088, .096, .142), .07)
    C(SPINE, (0, .762, .18), (0, .748, -.39), .030, .028, .06); E(CHEST, (0, .762, .195), (.048, .046, .110), .06); C(CHEST, (0, .665, .375), (0, .500, .320), .066, .050, .08)
    C(NECK, (0, .675, .235), (0, .770, .400), .134, .116, .06); C(NECK2, (0, .770, .400), (0, .860, .505), .116, .084, .05); C(NECK2, (0, .690, .430), (0, .790, .555), .066, .050, .05); C(NECK, (0, .615, .325), (0, .765, .480), .080, .060, .05)
    def limbs(s, side):
        m = A3(s, 1, 1); F_ = [q * m for q in WF]; H = [q * m for q in WH]
        E(side + SCAP, (.074 * s, *fm(.735, .235)), (.030, .110, .070), .035); E(side + SCAP, (.082 * s, *fm(.640, .285)), (.034, .060, .052), .03); C(side + UPPER, F_[1] + [0, .02, -.02], F_[2] + [0, .010, .004], .054, .040, .03); E(side + UPPER, (.082 * s, *fm(.560, .195)), (.032, .082, .046), .03)     # shoulder, triceps
        E(side + UPPER, F_[2] + [0, .004, -.022], (.017, .024, .018), .02); C(side + FORE, F_[2] + [0, -.010, .006], F_[2] * .45 + F_[3] * .55, .047, .033, .02); C(side + FORE, F_[2] * .45 + F_[3] * .55, F_[3], .032, .0245, .015); E(side + FORE, F_[2] + [.004 * s, -.060, .016], (.022, .062, .026), .02)
        E(side + FCAN, F_[3] + [0, 0, .003], (.0205, .024, .0215), .012); C(side + FCAN, F_[3], F_[4] + [0, .012, .004], .0235, .0225, .012, flat=((1, 0, 0), .92)); E(side + FCAN, F_[3] + [0, -.012, -.018], (.008, .012, .008), .008); foot(side + FHOOF, F_[4], s)
        E(side + THIGH, (.066 * s, *hm(.700, -.335)), (.054, .098, .102), .04); C(side + THIGH, (.070 * s, *hm(.680, -.320)), H[1] + [0, .030, -.012], .078, .054, .07); C(side + THIGH, (.055 * s, .575, -.200), H[1] + [-.012 * s, .055, .010], .050, .046, .08); E(side + THIGH, (.074 * s, *hm(.625, -.375)), (.042, .100, .062), .08); C(side + THIGH, (.074 * s, .570, -.410), H[1] * .60 + H[2] * .40 + [0, .012, -.012], .056, .034, .07)   # thigh: quadriceps before, hamstrings behind
        E(side + SHIN, H[1] + [0, -.004, .004], (.026, .030, .024), .03); C(side + SHIN, H[1], H[1] * .5 + H[2] * .5, .054, .036, .04); C(side + SHIN, H[1] * .5 + H[2] * .5, H[2] + [0, .012, .006], .036, .024, .02); E(side + SHIN, H[1] * .66 + H[2] * .34 + [0, .006, -.022], (.024, .062, .028), .03)
        C(side + SHIN, H[1] * .55 + H[2] * .45 + [0, .012, -.030], H[2] + [0, .024, -.020], .011, .0085, .012); E(side + HCAN, H[2] + [0, .012, -.018], (.012, .022, .013), .012); E(side + HCAN, H[2], (.0190, .026, .022), .012); C(side + HCAN, H[2], H[3] + [0, .012, .002], .0240, .0225, .012, flat=((1, 0, 0), .92)); foot(side + HHOOF, H[3], s)
    def foot(b, p, s):
        E(b, (p[0], .036, p[2] + .022), (.030, .026, .038), .014)
        for t in range(4):
            q = t - 1.5; x = p[0] + q * .0165; z = p[2] + .056 - abs(q) * .011; C(b, (p[0] + q * .011, .044, p[2] + .025), (x, .030, z), .0125, .0115, .006); E(b, (x, .0205, z + .012), (.0098, .0150, .0165), .005)
        E(b, (p[0], .012, p[2] + .018), (.020, .010, .017), .006)
    f.both(limbs); C(TAIL1, (0, .705, -.485), (0, .545, -.590), .036, .036, .03); C(TAIL2, (0, .545, -.590), (0, .330, -.635), .036, .010, .02)
    # the head, in its own space
    f.to = H_
    E(HEAD, (0, .006, -.072), (.057, .049, .074), .03); E(HEAD, (0, -.004, -.020), (.043, .034, .046), .025); C(HEAD, (0, -.024, .008), (0, -.0405, .106), .036, .0215, .022)          # braincase, forehead, bridge of the nose
    C(JAW, (0, -.070, -.015), (0, -.0735, .088), .025, .0145, .008); E(JAW, (0, -.0755, .094), (.0165, .0120, .0150), .006)
    def look(s): l = unit(A3(.46 * s, .03, .88)); h = unit(A3(l[2] * s, 0, -l[0] * s)); u = np.cross(l, h); u = u * np.sign(u[1]); a = .13; return l, h * np.cos(a) + u * np.sin(a), u * np.cos(a) - h * np.sin(a)
    BALL = A3(.0385, 0, -.0050)
    def slit(q): l, a, u = look(1); r = np.stack([np.abs(q[:, 0]), q[:, 1], q[:, 2]], 1) - BALL - l * .010; return ell(np.stack([r @ a, r @ u, r @ l], 1), A3(0, 0, 0), A3(.0118, .0070, .016))   # the opening of the lids: an almond, its outer corner high
    def face(s, side):
        C(HEAD, (.015 * s, -.040, .018), (.0115 * s, -.0475, .102), .030, .0212, .018); E(HEAD, (.040 * s, .012, -.066), (.031, .037, .044), .025); E(HEAD, (.050 * s, -.018, -.034), (.023, .018, .048), .022); E(HEAD, (.050 * s, -.046, -.058), (.026, .038, .042), .035); E(HEAD, (.037 * s, -.044, .000), (.021, .030, .046), .03); E(HEAD, (.064 * s, -.032, -.094), (.040, .056, .046), .035)   # whisker pads, temple, cheekbone, the great biting muscle
        C(JAW, (.030 * s, -.066, -.050), (.0090 * s, -.0745, .084), .019, .0125, .008); E(HEAD, (.030 * s, .0145, -.009), (.020, .0095, .024), .012); E(HEAD, (.041 * s, -.0165, .034), (.010, .009, .026), .024, True)                                                     # jaw, brow
        l, a, u = look(s); b = BALL * A3(s, 1, 1); E(HEAD, b, (.0144,) * 3, .010); E(HEAD, b + l * .010, (.0118, .0070, .016), .0012, True, np.stack([a, u, l], 1))                                          # the lids over the ball, then the slit between them
    f.both(face); E(HEAD, (0, -.0365, .1210), (.0165, .0135, .0160), .006); C(HEAD, (0, -.036, .1395), (0, -.056, .130), .0014, .0014, .004, True); C(HEAD, (0, .036, -.004), (0, .048, -.040), .004, .003, .016, True)   # nose, its cleft, the furrow of the brow
    LIP = [A3(0, -.0565, .1300), A3(.0165, -.0655, .1130), A3(.0305, -.0700, .0700), A3(.0385, -.0670, .0330), A3(.0430, -.0650, .0200)]
    def fine(s, side):
        m = A3(s, 1, 1); E(HEAD, (.0105 * s, -.0365, .1265), (.0078, .0100, .0100), .004); E(HEAD, (.0078 * s, -.0375, .1375), (.0040, .0046, .0085), .002, True); C(HEAD, (.0100 * s, -.0400, .1360), (.0185 * s, -.0425, .1240), .0021, .0014, .002, True)
        for a, b in zip(LIP[:-1], LIP[1:]): C(HEAD, a * m, b * m, .0026, .0026, .003, True)
        e = side + EAR; ax = (.42 * s, .05, 1); A = [A3(.056, .036, -.090) * m, A3(.0665, .077, -.093) * m, A3(.0745, .108, -.089) * m]; fw = unit(A3(*ax)) * .0105
        C(e, A[0], A[1], .0355, .0300, .012, flat=(ax, 2.4)); C(e, A[1], A[2], .0300, .0130, .010, flat=(ax, 2.4)); C(e, A[0] + [0, .014, 0] + fw, A[1] + fw, .0245, .0225, .004, True, flat=(ax, 2.0)); C(e, A[1] + fw, A[2] + [0, -.006, 0] + fw, .0225, .0070, .004, True, flat=(ax, 2.0))
    f.both(fine); f.to = None; ground = lambda p: -p[:, 1]
    side_ = lambda p: H_.into(p)[:, 1] * .5 + H_.into(p)[:, 2] * .87 + .150; body, skull = f.part(lambda p: np.maximum(ground(p), side_(p))), f.part(lambda p: -.003 - side_(p))
    def lipline(q): r = np.stack([np.abs(q[:, 0]), q[:, 1], q[:, 2]], 1); return np.min([cone(r, a, b, 0, 0) for a, b in zip(LIP[:-1], LIP[1:])], 0)
    def ear(q): return s01(.046, .060, q[:, 1]) * s01(.028, .040, np.abs(q[:, 0]) + (q[:, 1] - .05) * .12) * s01(-.045, -.060, q[:, 2])
    nose = lambda q: s01(.1175, .1215, q[:, 2] - (q[:, 1] + .036) * .25) * s01(-.0555, -.0520, q[:, 1])
    def paint(p, n):
        q = H_.into(p); w = p; p = before(p); x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]; c = mix(np.tile(A3(.500, .455, .385), (len(p), 1)), (.250, .235, .220), s01(.70, .82, y + n[:, 1] * .05 + patches(p) * .03) * s01(.66, .48, z)); c = mix(c, (.42, .405, .380), s01(-.2, .5, patches(p, 6)) * .5)
        c = mix(c, (.685, .635, .550), s01(.62, .52, y - n[:, 1] * .05 + patches(p, 14) * .02) * s01(.40, .50, y)); c = mix(c, (.585, .515, .425), s01(.48, .38, y) * .85); c = mix(c, (.64, .57, .47), s01(.16, .06, y) * .7); c = mix(c, (.10, .09, .085), s01(-.560, -.600, z) * s01(.52, .44, y))
        c = mix(c, (.69, .635, .55), s01(.02, -.05, n[:, 1] + .35) * s01(.30, .36, w[:, 2]) * .7)                         # pale throat
        hx, hy, hz = np.abs(q[:, 0]), q[:, 1], q[:, 2]; hn = n @ H_.m.T; ball = lambda a, r: s01(r, r * .35, np.linalg.norm(np.stack([hx, hy, hz], 1) - A3(*a), axis=1))
        h = mix(np.tile(A3(.400, .382, .355), (len(p), 1)), (.235, .225, .215), s01(-.1, .5, noise(q * 95)) * .45 + s01(.016, .040, hy) * .35); h = mix(h, (.660, .600, .515), s01(-.030, .012, hz + noise(q * 60) * .004) * s01(.022, .004, hy - .55 * np.maximum(-hz, 0) + hx * .10) * .88); h = mix(h, (.50, .435, .365), s01(.017, .005, hx) * s01(-.010, .030, hz) * .75)
        pale = np.interp(hz, [-.12, -.07, -.03, .01, .05, .12], [-.070, -.040, -.020, -.022, -.034, -.044]); h = mix(h, (.27, .240, .210), s01(.030, .006, np.abs(hy - pale - .014)) * s01(-.040, -.08, hz) * .40); h = mix(h, (.735, .680, .595), s01(.009, -.009, hy - pale + noise(q * 60) * .003))
        h = mix(h, (.72, .665, .58), ball((.029, .0170, .004), .016) * .8); h = mix(h, (.69, .63, .54), ball((.047, -.0150, -.002), .016) * .6); e = slit(q); h = mix(h, (.045, .037, .033), s01(.0024, .0008, e)); h = mix(h, (.12, .095, .08), s01(.0040, .0010, cone(np.stack([hx, hy, hz], 1), A3(.0290, -.0040, .0100), A3(.0245, -.0120, .0200), 0, 0)) * .5)
        h = mix(h, (.045, .038, .036), s01(.0046, .0030, lipline(q))); h = mix(h, (.085, .078, .080), nose(q)); er = ear(q); cup = s01(.15, .6, hn[:, 2] + hn[:, 0] * np.sign(q[:, 0]) * .3) * s01(.052, .066, hy)
        eb = mix(np.tile(A3(.420, .350, .275), (len(p), 1)), (.24, .21, .18), s01(.092, .116, hy) * .6); eb = mix(eb, (.72, .66, .57), cup); h = h * (1 - er[:, None]) + eb * er[:, None]; k = on_head(q)[:, None]; return mix(c * (1 - k) + h * k, (.07, .06, .06), s01(.012, .006, y))
    def spec(p, n):
        q = H_.into(p); p = before(p); x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]; ln = np.full(len(p), .050) + .026 * s01(.10, .30, z) * s01(.68, .80, y) - .010 * s01(-.10, -.30, z); ln = np.where((z > .02) & (z < .5) & (y < .74), .054, ln)                      # ruff and chest
        leg = s01(.60, .46, y); ln = ln * (1 - leg) + .015 * leg; ln = np.where((z < -.42) & (y > .36) & (x < .06), .085, ln); feet = s01(.075, .045, y); ln = ln * (1 - feet) + .0075 * feet
        hx, hy, hz = np.abs(q[:, 0]), q[:, 1], q[:, 2]; hl = np.interp(hz, [-.15, -.10, -.05, -.015, .02, .06, .12], [.050, .032, .021, .0125, .0080, .0055, .0036]); ruff = s01(-.030, -.075, hz) * s01(.030, -.010, hy) * s01(.025, .050, hx); hl = hl * (1 - ruff) + .074 * ruff; under = s01(-.075, -.085, hy) * s01(.05, -.03, hz); hl = np.maximum(hl, under * .032)
        er = ear(q); hn = n @ H_.m.T; cup = s01(.15, .6, hn[:, 2] + hn[:, 0] * np.sign(q[:, 0]) * .3); hl = hl * (1 - er) + (.0085 + .0100 * cup * s01(.105, .070, hy)) * er; k = on_head(q); ln = ln * (1 - k) + hl * k
        bare = np.where(y < .012, 0, 1.0) * (1 - k * nose(q)) * np.where(slit(q) < .0024, 0, 1) * np.where((lipline(q) < .0040) & (k > .5), 0, 1); return ln, np.clip(ln * .135, .0015, .0056), bare * np.clip(.012 / ln, .22, 2.8) * (1 + .7 * k) * (1 + .6 * er * cup)
    def flow(p, n):
        q = H_.into(p); p = before(p); x, y, z = p[:, 0], p[:, 1], p[:, 2]; o = 0 * x; d = np.stack([np.sign(x) * .10, -.42 + o, -1 + o], 1); leg = s01(.62, .48, y)[:, None]; d = d * (1 - leg) + A3(0, -1, -.18) * leg; tail_ = ((z < -.43) & (np.abs(x) < .06) & (y > .36))[:, None]; d = np.where(tail_, A3(0, -.80, -.45) + n * .40, d)
        hx, hy, hz, s = np.abs(q[:, 0]), q[:, 1], q[:, 2], np.sign(q[:, 0]); ruff = s01(-.005, -.065, hz) * s01(.035, -.015, hy); h = np.stack([s * (.22 + 1.0 * ruff), .12 - .72 * ruff, -1 + .35 * ruff], 1); er = ear(q)[:, None]; h = h * (1 - er) + np.stack([s * .22, 1 + o, -.05 + o], 1) * er; k = on_head(q)[:, None]; return d * (1 - k) + H_.turn(h) * k
    tips = lambda p: s01(.66, .80, p[:, 1]) * (1 - on_head(H_.into(p)) * (1 - .8 * s01(.008, .030, H_.into(p)[:, 1])))
    def stand(p): q = H_.into(p); return .30 + .55 * s01(-.02, -.07, q[:, 2]) * s01(.035, -.01, q[:, 1]) * on_head(q)
    def snout(p, n): return np.where(nose(H_.into(p)) > .5, 2.4, 1.0)
    teeth = Field(); teeth.to = H_
    def bite(s, side):
        teeth.cone(HEAD, (.0115 * s, -.0600, .1010), (.0118 * s, -.0745, .1030), .0036, .0007, .001); teeth.cone(JAW, (.0095 * s, -.0720, .1040), (.0100 * s, -.0580, .1060), .0032, .0007, .001)
        for i in range(5): teeth.cone(HEAD, ((.0140 + i * .0030) * s, -.0600, .083 - i * .015), ((.0140 + i * .0030) * s, -.0690, .081 - i * .015), .0036, .0008, .001)
    teeth.both(bite); claws = Field()
    def nails(s, side):
        for b, p in ((side + FHOOF, WF[4]), (side + HHOOF, WH[3])):
            for t in range(4): q = t - 1.5; x = p[0] * s + q * .0165; z = p[2] + .056 - abs(q) * .011; claws.cone(b, (x, .0225, z + .024), (x, .0095, z + .039), .0040, .0012, .002)
    claws.both(nails); h = float(opt("--h", "0.0034"))
    bake_out("wolf", [[body, ([-.17, -.02, -.70], [.17, 1.00, .56]), h, 34000, 1, paint, .022, .03], [skull, ([-.14, .69, .36], [.14, 1.05, .81]), h * .5, 40000, snout, paint, .018, .030], [teeth, ([-.04, .72, .60], [.04, .90, .79]), .0009, 2400, 3, (.84, .79, .68), .002, .004], [claws, ([-.13, -.01, -.46], [.13, .05, .38]), .0014, 3000, 3, (.10, .085, .08), .002, .006]],
        [[H_.out(BALL), .0124 * H_.size, H_.turn(unit(A3(.41, .03, .91))), (.74, .61, .30)]], (spec, flow, 62000, 2, tips, stand))

if __name__ == "__main__":
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for n in ("wolf",):
        if not chosen or n in chosen.split(","): t0 = time.time(); globals()[n](); print("  %.0f s" % (time.time() - t0), flush=True)
