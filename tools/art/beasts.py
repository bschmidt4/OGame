"""Creatures with real anatomy: muscle and bone as shapes, a coat of combed locks grown over them.
    python -I tools/art/beasts.py OUT [--only wolf,...] [--h 0.0032]"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sculpt import *
out = sys.argv[1]; opt = lambda k, d: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d; chosen = opt("--only", ""); rng = np.random.default_rng(4)
HIPS, SPINE, CHEST, NECK, HEAD = range(5); SCAP, UPPER, FORE, FCAN, FHOOF, THIGH, SHIN, HCAN, HHOOF, EAR = range(10); L, R = 5, 16; TAIL1, TAIL2, NECK2, JAW = 27, 28, 29, 30
unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9); A3 = lambda *a: np.array(a, float)

class Field:
    def __init__(self): self.ops = []; self.clip = None
    def ell(self, bone, c, r, k=.02, cut=False, turn=None): c, r = A3(*c), A3(*r); self.ops.append((bone, (lambda p: ell((p - c) @ turn, 0 * c, r)) if turn is not None else (lambda p: ell(p, c, r)), k, cut)); return self
    def cone(self, bone, a, b, r1, r2, k=.02, cut=False, flat=None):
        a, b = A3(*a), A3(*b)
        if flat is None: fn = lambda p: cone(p, a, b, r1, r2)
        else:  # squeezed along one direction: ears, blades, cannon bones
            ax, s = unit(A3(*flat[0])), flat[1]; sq = lambda p: p + np.outer(((p - a) @ ax) * (s - 1), ax); fn = lambda p: cone(sq(p), a, sq(b[None])[0], r1, r2) / max(s, 1)
        self.ops.append((bone, fn, k, cut)); return self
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
    e = .0015; n = unit(np.stack([f(v + np.eye(3)[k] * e) - f(v - np.eye(3)[k] * e) for k in range(3)], 1)); return v, t, n
def shade(f, v, n, reach):  # how open the surface is: hollows are dark
    a = np.ones(len(v))
    for r, w in ((reach * .35, .5), (reach, .5)): a -= w * np.clip(1 - f(v + n * r) / r, 0, 1)
    return np.clip(a, .12, 1)

def coat(f, v, t, n, spec, flow, count, segs=3):
    """spec(p, n): length, width, density at each point. Locks leave the skin, then lie down along the flow."""
    q = v[t]; c = q.mean(1); m = n[t].mean(1); ar = np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1); ln, wd, dn = spec(c, m); pr = ar * dn; i = rng.choice(len(t), count, p=pr / pr.sum()); w = rng.dirichlet((1, 1, 1), count)
    p = (q[i] * w[..., None]).sum(1); nn = unit((n[t[i]] * w[..., None]).sum(1)); le = ln[i] * rng.uniform(.62, 1.25, count); wi = wd[i] * rng.uniform(.7, 1.25, count); fl = unit(flow(p, nn)); fl = unit(fl - nn * (fl * nn).sum(1, keepdims=True)); fl = unit(fl + rng.normal(0, .12, (count, 3)))
    side = unit(np.cross(fl, nn)); path = [p - nn * .0015]; d = unit(nn * .30 + fl)
    for j in range(1, segs + 1): d = unit(d * .45 + fl * .75 + nn * (.05 if j < segs else 0)); x = path[-1] + d * (le / segs)[:, None]; s = f(x); low = s < .0012; x[low] += nn[low] * (.0016 - s[low])[:, None]; path.append(x)
    V, N, T = [], [], []
    for j, x in enumerate(path):
        u = j / segs; w_ = (wi * (1 - u ** 2.2 * .86) * (.72 if j == 0 else 1) * .5)[:, None]; V += [x - side * w_, x + side * w_]; mm = unit(nn + fl * .12); N += [unit(mm - side * .20), unit(mm + side * .20)]; T += [np.full(count, u)] * 2
    S_ = segs + 1; vv = np.stack(V, 1).reshape(-1, 3); nv = np.stack(N, 1).reshape(-1, 3); u = np.stack(T, 1).reshape(-1); base = np.arange(count)[:, None] * S_ * 2; order = rng.permutation(count)
    def tri(stations, every): k = base[order[::every]]; return np.concatenate([np.concatenate([k + [a * 2, a * 2 + 1, b * 2], k + [a * 2 + 1, b * 2 + 1, b * 2]]) for a, b in zip(stations[:-1], stations[1:])])
    return dict(v=vv, n=nv, u=u, root=np.repeat(p, S_ * 2, 0), rn=np.repeat(nn, S_ * 2, 0), dir=np.repeat(fl, S_ * 2, 0), rnd=np.repeat(rng.random(count), S_ * 2), i=tri(range(S_), 1), far=[tri([0, segs], 1), tri([0, segs], 2), tri([0, segs], 5)])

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
    first = None
    for f, box, h, tris, kind, paint, sf, reach in parts:
        v, t, n = surface(f, box, h, tris); c = paint(v, n) if callable(paint) else np.tile(A3(*paint), (len(v), 1)); add(pack(v, n, t, c, shade(f, v, n, reach), kind, *f.weights(v, sf))); first = first or (f, v, t, n, paint, sf)
    for at, r, look, iris in eyes:
        for s in (1, -1):
            m = A3(s, 1, 1); v, t, n, uv, ir = eye(A3(*at) * m, r, A3(*look) * m, iris); one = np.zeros((len(v), 4)); one[:, 0] = 1; b = np.zeros((len(v), 4), int); b[:, 0] = HEAD; add(pack(v, n, t, np.tile(ir, (len(v), 1)), np.ones(len(v)), 4, b, one, uv))
    write(out, name, A); print(name, len(A["v"]), "points", len(A["i"]) // 3, "triangles", flush=True)
    if fur:
        f, v, t, n, paint, sf = first; g = coat(f, v, t, n, *fur); c = paint(g["root"], g["rn"]); u, z = g["u"][:, None], g["rnd"][:, None]; c = c * (.84 + .28 * z) * (.80 + .30 * u); dark = s01(.66, .80, g["root"][:, 1])[:, None] * (z > .42) * s01(.45, .95, u); c = c * (1 - .62 * dark); B, W = f.weights(g["root"], sf); G = pack(g["v"], g["n"], g["i"], c, .55 + .45 * g["u"], 1, B, W); G["t"] = np.concatenate([g["dir"], np.ones((len(c), 1))], 1)
        for j in range(3): G["i%d" % (j + 1)] = g["far"][j].reshape(-1)
        write(out, name + "_fur", G, {"far": [.0040, .0110, .0300]}); print(name + "_fur", len(G["v"]), "points", len(g["i"]), "triangles", flush=True)

def mix(a, b, k): k = np.asarray(k)[:, None]; return a * (1 - k) + A3(*b) * k
def patches(p, f=9.0): return np.sin(p[:, 0] * f * 1.3 + p[:, 1] * f) * np.sin(p[:, 2] * f * 1.1 + p[:, 1] * f * .7 + 1) * .5 + np.sin(p[:, 2] * f * 2.3 + p[:, 0] * f * 1.7) * .25

# ------------------------------------------------------------------ the wolf
# Measured on photographs of wild wolves (iNaturalist): about a fifth longer than tall, back level from withers to croup,
# belly half way up, head carried at the height of the withers on a neck as deep as the skull is long.
# Shapes are written in an older, shorter-bodied space; these carry them over.
fm = lambda y, z: (y * .872, z + .018); hm = lambda y, z: (y * .886, z * 1.145); SH_ = A3(0, -.115, .022)
WF = [A3(.065, .72, .22), A3(.085, .53, .34), A3(.080, .405, .23), A3(.080, .174, .258), A3(.080, .056, .253)]; WH = [A3(.070, .64, -.42), A3(.090, .44, -.29), A3(.080, .238, -.53), A3(.080, .056, -.472)]
def before(p):
    """A point on the finished wolf, in the space its markings are written in."""
    h = (s01(.42, .58, p[:, 2]) * s01(.62, .74, p[:, 1]))[:, None]; z = p[:, 2]; q = np.stack([p[:, 0], p[:, 1] / .88, np.where(z > 0, z * .93, z / 1.145)], 1); return q * (1 - h) + (p - SH_) * h
def wolf():
    f = Field(); E, C = f.ell, f.cone
    E(CHEST, (0, .612, .165), (.110, .172, .225), .06); E(CHEST, (0, .515, .230), (.056, .076, .165), .05); E(SPINE, (0, .635, -.08), (.104, .146, .260), .09); E(SPINE, (0, .655, -.25), (.092, .116, .200), .08); E(HIPS, (0, .680, -.410), (.086, .094, .155), .07)
    C(SPINE, (0, .762, .18), (0, .748, -.43), .030, .028, .06); E(CHEST, (0, .762, .195), (.048, .046, .110), .06); C(CHEST, (0, .665, .385), (0, .500, .325), .066, .050, .08)
    C(NECK, (0, .690, .250), (0, .772, .455), .124, .102, .06); C(NECK2, (0, .772, .455), (0, .848, .580), .102, .074, .05); C(NECK, (0, .615, .330), (0, .742, .510), .074, .054, .05)
    def limbs(s, side):
        m = A3(s, 1, 1); F_ = [q * m for q in WF]; H = [q * m for q in WH]
        E(side + SCAP, (.074 * s, *fm(.735, .235)), (.030, .110, .070), .035); E(side + SCAP, (.082 * s, *fm(.640, .285)), (.034, .060, .052), .03); C(side + UPPER, F_[1] + [0, .02, -.02], F_[2] + [0, .010, .004], .054, .040, .03); E(side + UPPER, (.082 * s, *fm(.560, .195)), (.032, .082, .046), .03)     # shoulder, triceps
        E(side + UPPER, F_[2] + [0, .004, -.022], (.017, .024, .018), .02); C(side + FORE, F_[2] + [0, -.010, .006], F_[2] * .45 + F_[3] * .55, .041, .028, .02); C(side + FORE, F_[2] * .45 + F_[3] * .55, F_[3], .027, .0215, .015); E(side + FORE, F_[2] + [.004 * s, -.060, .016], (.022, .062, .026), .02)
        E(side + FCAN, F_[3] + [0, 0, .003], (.0205, .024, .0215), .012); C(side + FCAN, F_[3], F_[4] + [0, .012, .004], .0205, .0205, .012, flat=((1, 0, 0), .92)); E(side + FCAN, F_[3] + [0, -.012, -.018], (.008, .012, .008), .008); foot(side + FHOOF, F_[4], s)
        E(side + THIGH, (.066 * s, *hm(.700, -.340)), (.054, .098, .102), .04); C(side + THIGH, (.070 * s, *hm(.680, -.320)), H[1] + [0, .030, .000], .076, .050, .06); E(side + THIGH, (.074 * s, *hm(.625, -.375)), (.042, .090, .056), .09); E(side + THIGH, (.080 * s, *hm(.580, -.275)), (.032, .100, .046), .03)   # thigh: quadriceps before, hamstring behind
        E(side + SHIN, H[1] + [0, -.004, .012], (.026, .028, .024), .02); C(side + SHIN, H[1], H[1] * .5 + H[2] * .5, .048, .031, .03); C(side + SHIN, H[1] * .5 + H[2] * .5, H[2] + [0, .012, .006], .031, .020, .02); E(side + SHIN, H[1] * .68 + H[2] * .32 + [0, .006, -.022], (.024, .058, .026), .02)
        C(side + THIGH, (.074 * s, .560, -.440), H[1] * .62 + H[2] * .38 + [0, .012, -.012], .052, .034, .06)
        C(side + SHIN, H[1] * .55 + H[2] * .45 + [0, .012, -.030], H[2] + [0, .024, -.020], .011, .0085, .012); E(side + HCAN, H[2] + [0, .012, -.018], (.012, .022, .013), .012); E(side + HCAN, H[2], (.0190, .026, .022), .012); C(side + HCAN, H[2], H[3] + [0, .012, .002], .0215, .0200, .012, flat=((1, 0, 0), .92)); foot(side + HHOOF, H[3], s)
    def foot(b, p, s):
        E(b, (p[0], .036, p[2] + .022), (.030, .026, .038), .014)
        for t in range(4):
            q = t - 1.5; x = p[0] + q * .0165; z = p[2] + .056 - abs(q) * .011; C(b, (p[0] + q * .011, .044, p[2] + .025), (x, .030, z), .0125, .0115, .006); E(b, (x, .0205, z + .012), (.0098, .0150, .0165), .005)
        E(b, (p[0], .012, p[2] + .018), (.020, .010, .017), .006)
    f.both(limbs)
    # the skull, moved to where the neck now ends
    E0, C0 = f.ell, f.cone; mv = lambda q: A3(*q) + SH_; E = lambda b, c, *k, **kw: E0(b, mv(c), *k, **kw); C = lambda b, c, d, *k, **kw: C0(b, mv(c), mv(d), *k, **kw)
    E(HEAD, (0, .990, .592), (.052, .050, .072), .025); E(HEAD, (0, 1.004, .640), (.036, .030, .045), .02); C(HEAD, (0, .990, .655), (0, .970, .800), .0300, .0225, .020); C(HEAD, (0, .965, .665), (0, .955, .800), .0350, .0250, .016)
    E(HEAD, (0, .9640, .8150), (.0190, .0150, .0190), .010); E(HEAD, (0, .9715, .8290), (.0125, .0078, .0085), .005)
    C(JAW, (0, .932, .635), (0, .9320, .790), .0270, .0145, .008); E(JAW, (0, .9335, .796), (.0135, .0105, .0130), .006)
    def face(s, side):
        E(HEAD, (.041 * s, .972, .640), (.018, .018, .046), .018); E(HEAD, (.043 * s, .945, .600), (.024, .038, .036), .02)                                       # cheekbone, the great biting muscle
        E(HEAD, (.0265 * s, 1.006, .672), (.0155, .0090, .0220), .010); C(HEAD, (.0135 * s, .9560, .730), (.0120 * s, .9510, .812), .0140, .0125, .008)            # brow, whisker pads
        E(HEAD, (.0392 * s, .9880, .6825), (.0100, .0062, .0125), .005, True); E(HEAD, (.0385 * s, .9955, .6790), (.0100, .0034, .0135), .004); E(HEAD, (.0385 * s, .9808, .6800), (.0095, .0028, .0120), .004)     # the socket and its lids
        E(HEAD, (.0070 * s, .9725, .8450), (.0036, .0032, .0060), .002, True); C(HEAD, (.0105 * s, .9700, .8420), (.0155 * s, .9690, .8300), .0014, .0010, .002, True)          # nostrils
        C(HEAD, (.0340 * s, .9430, .6600), (.0125 * s, .9430, .8130), .0022, .0018, .0035, True)                                                                         # the line of the lips
        e = side + EAR; a, b = (.043 * s, 1.018, .562), (.062 * s, 1.074, .554); C(e, a, b, .0360, .0100, .014, flat=((-.35 * s, 0, 1), 2.0)); C(e, (.0450 * s, 1.028, .584), (.0615 * s, 1.066, .570), .0250, .0060, .006, True, flat=((-.35 * s, 0, 1), 1.6))
    f.both(face)
    C0(TAIL1, (0, .705, -.530), (0, .545, -.655), .034, .034, .03); C0(TAIL2, (0, .545, -.655), (0, .325, -.715), .034, .010, .02); f.clip = lambda p: -p[:, 1]
    def paint(p, n):
        p = before(p); x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]; c = mix(np.tile(A3(.47, .405, .315), (len(p), 1)), (.235, .205, .180), s01(.70, .82, y + n[:, 1] * .05 + patches(p) * .03) * s01(.66, .48, z)); c = mix(c, (.40, .37, .335), s01(-.2, .5, patches(p, 6)) * .5)
        c = mix(c, (.66, .60, .50), s01(.62, .52, y - n[:, 1] * .05 + patches(p, 14) * .02) * s01(.40, .50, y)); c = mix(c, (.545, .460, .360), s01(.48, .38, y) * .85); c = mix(c, (.68, .60, .49), s01(.16, .06, y) * .7); c = mix(c, (.80, .76, .69), s01(.955, .935, y) * s01(.52, .60, z)); c = mix(c, (.385, .325, .265), s01(.010, .020, y - .955) * s01(.60, .68, z) * .7)
        c = mix(c, (.80, .75, .67), s01(.020, .006, np.linalg.norm(np.stack([x - .027, y - 1.014, z - .676], 1), axis=1)) * .9); c = mix(c, (.315, .265, .215), s01(1.030, 1.06, y)); c = mix(c, (.40, .31, .27), s01(.030, .012, np.linalg.norm(np.stack([x - .056, y - 1.055, z - .588], 1), axis=1)) * (n[:, 2] > .2) * .8)
        c = mix(c, (.10, .09, .085), s01(-.585, -.625, z) * s01(.52, .44, y)); eyeline = np.linalg.norm(np.stack([(x - .0405) * .9, (y - .9880) * 1.7, z - .6850], 1), axis=1); c = mix(c, (.035, .030, .030), s01(.0170, .0130, eyeline)); c = mix(c, (.030, .027, .030), s01(.8265, .8305, z)); lip = np.abs(y - .943) < .0032; c = mix(c, (.05, .04, .04), lip * s01(.65, .68, z) * .85)
        pad = s01(.012, .006, y); return mix(c, (.07, .06, .06), pad)
    def spec(p, n):
        p = before(p); x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]; ln = np.full(len(p), .044); ln = ln + .024 * s01(.10, .30, z) * s01(.68, .80, y) - .010 * s01(-.10, -.30, z); ln = np.where((z > .02) & (z < .5) & (y < .74), .052, ln)                      # ruff and chest
        leg = s01(.60, .46, y); ln = ln * (1 - leg) + .015 * leg; ln = np.where((z < -.42) & (y > .40) & (x < .06), .080, ln); head = s01(.520, .600, z) * (y > .88); face_ = np.interp(z, [.58, .64, .70, .82], [.040, .018, .0080, .0045]); ln = ln * (1 - head) + face_ * head; ear = s01(1.018, 1.036, y); ln = ln * (1 - ear) + .0095 * ear; feet = s01(.075, .045, y); ln = ln * (1 - feet) + .0075 * feet
        wd = np.clip(ln * .085, .0010, .0036); bare = np.where((z > .826) | (y < .012), 0, 1.0); e = np.linalg.norm(np.stack([x - .0405, (y - .9885) * 1.4, z - .6850], 1), axis=1); bare = bare * s01(.0105, .0130, e) * np.where((np.abs(y - .943) < .0028) & (z > .66), 0, 1); return ln, wd, bare * np.clip(.012 / ln, .22, 2.6)
    def flow(p, n):
        p = before(p); x, y, z = p[:, 0], p[:, 1], p[:, 2]; d = np.stack([np.sign(x) * .10, -.42 + 0 * x, -1 + 0 * x], 1); leg = s01(.62, .48, y)[:, None]; d = d * (1 - leg) + A3(0, -1, -.18) * leg; tail_ = ((z < -.43) & (np.abs(x) < .06) & (y > .4))[:, None]; d = np.where(tail_, A3(0, -.75, -.66) + n * .35, d); head = (s01(.56, .62, z) * (y > .88))[:, None]; d = d * (1 - head) + np.stack([np.sign(x) * .35, .10 - s01(1.0, .94, y) * .55, -1 + 0 * x], 1) * head
        ear = s01(1.025, 1.045, y)[:, None]; return d * (1 - ear) + np.stack([np.sign(x) * .2, 1 + 0 * x, -.1 + 0 * x], 1) * ear
    teeth = Field()
    def bite(s, side):
        mv2 = lambda x, y, z: A3(x, y, z) + SH_
        teeth.cone(HEAD, mv2(.0118 * s, .9500, .7960), mv2(.0118 * s, .9345, .7985), .0036, .0007, .001); teeth.cone(JAW, mv2(.0112 * s, .9360, .8020), mv2(.0118 * s, .9540, .8045), .0032, .0007, .001)
        for i in range(5): teeth.cone(HEAD, mv2((.0125 + i * .0026) * s, .9520, .778 - i * .021), mv2((.0125 + i * .0026) * s, .9435, .776 - i * .021), .0036, .0008, .001)
        for i in range(3): teeth.cone(HEAD, mv2((.0025 + i * .0036) * s, .9450, .8135 - i * .0025), mv2((.0025 + i * .0036) * s, .9425, .8145 - i * .0025), .0017, .0009, .001)
    teeth.both(bite); claws = Field()
    def nails(s, side):
        for b, p in ((side + FHOOF, WF[4]), (side + HHOOF, WH[3])):
            for t in range(4): q = t - 1.5; x = p[0] * s + q * .0165; z = p[2] + .056 - abs(q) * .011; claws.cone(b, (x, .0225, z + .024), (x, .0095, z + .039), .0040, .0012, .002)
    claws.both(nails); h = float(opt("--h", "0.0032"))
    bake_out("wolf", [[f, ([-.17, -.02, -.80], [.17, 1.03, .92]), h, 46000, 1, paint, .022, .03], [teeth, ([-.04, .795, .69], [.04, .85, .86]), .0009, 3000, 3, (.90, .86, .75), .002, .004], [claws, ([-.13, -.01, -.48], [.13, .05, .38]), .0014, 3000, 3, (.10, .085, .08), .002, .006]],
        [[(.0362, .8730, .7010), .0092, (.52, .04, .85), (.58, .37, .11)]], (spec, flow, 46000, 2))

if __name__ == "__main__":
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for n in ("wolf",):
        if not chosen or n in chosen.split(","): t0 = time.time(); globals()[n](); print("  %.0f s" % (time.time() - t0), flush=True)
