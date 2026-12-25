"""Finishes the bodies: skin map, eyes, lashes, lids that close, and the shapes a face can take.
    python -I tools/art/people.py WORK OUT        (WORK holds what bodies.py made)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from paint import *
from scipy.ndimage import gaussian_filter

work, out = sys.argv[1:3]
SHAPES = ["jaw", "nose", "cheeks", "chin", "ears"]  # as in Look.SHAPES
# where things are on each face, in game metres: mouth line and half width, lips' top and bottom, brow, ear
FACE = [dict(mouth=1.5718, half=.0300, top=.0088, low=.0108, brow=1.6660, brow_in=.0135, brow_out=.0560, chin=1.5270, nose=1.6070, ear=(.0835, 1.6270, .018), hair=1.7180),
        dict(mouth=1.5745, half=.0262, top=.0092, low=.0112, brow=1.6715, brow_in=.0150, brow_out=.0560, chin=1.5290, nose=1.6080, ear=(.0830, 1.6200, .016), hair=1.7180)]

def bump(x, s): return np.exp(-(x / s) ** 2)

def shape(k, p, f):
    """How far each point moves at the far end of a slider. Hair and hats follow the same rule."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]; ax = np.abs(x); s = np.sign(x); d = np.zeros_like(p)
    if k == 0:
        g = smooth01(f["chin"] - .012, f["chin"] + .022, y) * smooth01(1.632, 1.578, y) * smooth01(-.030, .020, z); d[:, 0] = x * .15 * g
    elif k == 1:
        g = bump(x, .018) * bump(y - f["nose"] - .004, .018) * smooth01(.112, .128, z); br = bump(x, .011) * bump(y - 1.634, .017) * smooth01(.108, .120, z)
        d[:, 0] = x * .34 * g; d[:, 1] = -.0032 * g; d[:, 2] = .0075 * g + .0042 * br
    elif k == 2:
        g = np.exp(-((ax - .050) ** 2 + (y - 1.598) ** 2 + (z - .088) ** 2) / .00075); d[:, 0] = s * .0068 * g; d[:, 1] = -.001 * g; d[:, 2] = .0046 * g
    elif k == 3:
        g = smooth01(f["chin"] + .034, f["chin"] + .006, y) * smooth01(f["chin"] - .026, f["chin"] - .002, y) * smooth01(.030, .085, z); d[:, 1] = -.0088 * g; d[:, 2] = .0046 * g
    else:
        e = f["ear"]; g = smooth01(e[0] - .008, e[0] + .002, ax) * smooth01(e[2] - .034, e[2] - .012, z) * smooth01(e[2] + .046, e[2] + .024, z) * smooth01(1.69, 1.67, y); u = smooth01(e[1] - .006, e[1] + .026, y)
        d[:, 0] = s * .030 * g * u * u; d[:, 1] = .024 * g * u * u; d[:, 2] = -.026 * g * u * u
    return d

def grows(P, f):
    """Where hair grows on the head, and where on the face: 0 to 1 at each point."""
    X, Y, Z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    line = np.interp(X, [0, .020, .045, .060, .070, .078], [f["hair"], f["hair"] + .001, f["hair"] - .003, f["hair"] - .018, 1.690, 1.655]) + .0010 * np.sin(P[:, 0] * 90)
    scalp = np.where(Z > .040, smooth01(-.007, .013, Y - line), smooth01(1.545 + .075 * smooth01(-.055, .010, Z), 1.560 + .078 * smooth01(-.055, .010, Z), Y))
    ear = np.exp(-((X - .086) / .009) ** 2 - ((Y - f["ear"][1]) / .034) ** 2 - ((Z - .012) / .022) ** 2); scalp = scalp * (1 - smooth01(.10, .45, ear)) * (Y > 1.52)
    cheek = np.interp(X, [0, .012, .030, .048, .062, .072], [f["nose"] - .012, f["nose"] - .013, 1.585, 1.584, 1.602, 1.632]); return scalp, smooth01(.004, -.006, Y - cheek) * smooth01(1.488, 1.522, Y + .10 * np.clip(Z, 0, .1)) * smooth01(.006, .024, Z)

class Lids:
    """The opening between the lids, measured on the scan, and how the lids slide to close it."""
    def __init__(self, v, eye, r):
        self.e, self.r = eye, r; q = v - eye; d = np.linalg.norm(q, axis=1); near = (d < r * 1.22) & (q[:, 2] > r * .15)
        th = np.arctan2(q[:, 1], q[:, 2]); xs = np.linspace(-.0135, .0135, 19); up, lo = [], []
        for x in xs:
            t = np.sort(th[near & (np.abs(q[:, 0] - x) < .0011)]); g = np.diff(t); mid = (t[1:] + t[:-1]) / 2; g = np.where(np.abs(mid) < .45, g, 0); i = g.argmax()
            lo.append(t[i]); up.append(t[i + 1])
        self.xs = xs; w = np.ones(3) / 3
        self.up = np.convolve(np.pad(up, 1, 'edge'), w, 'valid'); self.lo = np.convolve(np.pad(lo, 1, 'edge'), w, 'valid')
    def turn(self, q):
        """How far round the eye each point goes when the lids meet."""
        th = np.arctan2(q[:, 1], q[:, 2]); u, l = np.interp(q[:, 0], self.xs, self.up), np.interp(q[:, 0], self.xs, self.lo); gap = np.maximum(u - l - .03, 0); seam = l + gap * .16
        d = np.linalg.norm(q, axis=1); near = smooth01(self.r * 2.1, self.r * 1.30, d) * smooth01(-.2, .12, q[:, 2] / self.r) * smooth01(.0185, .0125, np.abs(q[:, 0]))
        a = -(u - seam) * smooth01(u + .95, u + .10, th) * (th > (u + l) / 2) + (seam - l) * smooth01(l - .75, l - .10, th) * (th <= (u + l) / 2)
        return a * near
    def close(self, p):
        q = (p - self.e); a = self.turn(q); c, s = np.cos(a), np.sin(a); o = q.copy(); o[:, 1] = q[:, 1] * c + q[:, 2] * s; o[:, 2] = -q[:, 1] * s + q[:, 2] * c
        # and stays outside the ball of the eye and its cornea
        d = np.linalg.norm(o, axis=1); m = np.abs(a) > .02; need = self.r * 1.05 + .0010 * np.exp(-(o[:, 0] ** 2 + o[:, 1] ** 2) / .00004); push = m & (d < need); o[push] *= (need[push] / d[push])[:, None]
        return o - q

def eyeball(e, r, n=26, m=44):
    """A ball with the clear bulge of a cornea at the front. Shows only what faces out between the lids."""
    t = np.concatenate([np.linspace(0, .62, 15), np.linspace(.68, 1.75, n - 15)]); v, f = [], []
    for a in t:
        rr = r * (1 + .075 * np.sqrt(max(0, 1 - (a / .54) ** 2)) * smooth01(.60, .40, a))
        for k in range(m): b = k * 2 * np.pi / m; v.append((rr * np.sin(a) * np.cos(b), rr * np.sin(a) * np.sin(b), rr * np.cos(a)))
    for i in range(n - 1):
        for k in range(m): a, b = i * m + k, i * m + (k + 1) % m; f += [(a, a + m, b), (b, a + m, b + m)]
    v = np.array(v); return v + e, np.array(f), v / np.linalg.norm(v, axis=1, keepdims=True)

def lashes(lid, v, rng):
    """Single hairs along both rims. Each is a thin three-sided taper."""
    V, F, N, root = [], [], [], []
    for upper in (True, False):
        for x in np.linspace(-.0118, .0128, 62 if upper else 40):
            x = x + rng.normal(0, .00012); u, l = np.interp(x, lid.xs, lid.up), np.interp(x, lid.xs, lid.lo)
            if u - l < .10: continue
            a = (u + .035) if upper else (l - .035); rad = np.sqrt(max((lid.r * 1.085) ** 2 - x * x, 1e-6)); p = np.array([x, np.sin(a) * rad, np.cos(a) * rad])
            out_ = np.interp(x, [-.012, 0, .013], [-.55, .02, .75]) + rng.normal(0, .10); L = (.0088 if upper else .0048) * (.72 + .28 * bump(x - .005, .010)) * rng.uniform(.78, 1.08)
            d = np.array([out_, .15 if upper else -.42, 1.0]); d /= np.linalg.norm(d); bend = np.array([out_ * .2, 1.0 if upper else -.55, -.10])
            pts = [p + d * L * k + bend * L * .52 * k * k for k in (0, .33, .68, 1)]; wide = [.000085, .000075, .00005, .00001]; base = len(V)
            for q, w in zip(pts, wide):
                for j in range(3): b = j * 2.094; n = np.array([np.cos(b), np.sin(b), 0]); V.append(q + n * w * (1.25 if upper else .9)); N.append(n); root.append(p)
            for i in range(3):
                for j in range(3): a0, b0 = base + i * 3 + j, base + i * 3 + (j + 1) % 3; F += [(a0, b0, a0 + 3), (b0, b0 + 3, a0 + 3)]
    return np.array(V) + lid.e, np.array(F), np.array(N), np.array(root)

def brow_and_lip(f, build, rng):
    """Painted on a sheet held in front of the face: 0.05 mm to a dot. Lips, brow hairs."""
    from PIL import Image, ImageDraw
    k = 1 / .00005; W, H = int(.16 * k), int(.17 * k); X0, Y1 = -.08, 1.70; im = Image.new("L", (W, H), 0); d = ImageDraw.Draw(im)
    for s in (1, -1):
        for _ in range(980 if build == 0 else 760):
            t = rng.random() ** .92; x = f["brow_in"] + (f["brow_out"] - f["brow_in"]) * t; arch = .0062 * np.sin(min(t / .66, 1) * np.pi / 2) - .0105 * max(t - .62, 0) ** 1.5 * 2.2
            hw = np.interp(t, [0, .12, .5, 1], [.0032, .0043, .0033, .0007]) * (1 if build == 0 else .74); y = f["brow"] - .0035 + arch + rng.uniform(-1, 1) * hw
            ang = np.interp(t, [0, .15, .5, 1], [1.35, .85, .32, -.18]) - (y - (f["brow"] - .0035 + arch)) / hw * .38 + rng.normal(0, .10); L = rng.uniform(.0042, .0074) * (1 - .35 * t)
            pts = [((s * (x + np.cos(ang - c * .5) * L * c) - X0) * k, (Y1 - y - np.sin(ang - c * .5) * L * c) * k) for c in (0, .35, .7, 1)]
            for q, w in zip(range(3), (3, 3, 2)): d.line([pts[q], pts[q + 1]], fill=int(rng.uniform(190, 255)), width=w)
    brow = gaussian_filter(np.asarray(im, np.float32) / 255, 1.1)
    yy, xx = np.mgrid[0:H, 0:W]; x = xx / k + X0; y = Y1 - yy / k; u = np.clip(np.abs(x) / f["half"], 0, 1); mid = f["mouth"]
    top = mid + f["top"] * (1 - u ** 1.9) * (1 - .22 * np.exp(-(x / .0030) ** 2)); low = mid - f["low"] * (1 - u ** 2.4) ** .9
    e = .0010; lip = smooth01(-e, e, top - y) * smooth01(-e, e, y - low) * (np.abs(x) < f["half"] * 1.02)
    return brow, lip.astype(np.float32), lambda px, py: np.stack([(Y1 - py) * k, (px - X0) * k])

def main():
    from scipy.ndimage import map_coordinates
    for build in range(2):
        tag = "ab"[build]; rng = np.random.default_rng(7 + build); z = np.load(os.path.join(work, "body_%s.npz" % tag)); f = FACE[build]
        v, faces, ids, w, uv = z["v"], z["faces"], z["ids"], z["w"], z["uv"]; e, r = z["eye"], float(z["eye_r"])
        ease = np.zeros_like(v)  # a face at ease: the lids rest lower than in the held stare of a scan
        for s in (1, -1): k = v[:, 0] * s > 0; ease[k] = Lids(v * [s, 1, 1], e, r).close(v[k] * [s, 1, 1]) * [s, 1, 1]
        v = v + ease * (.20 if build == 0 else .22); lids = [Lids(v * [s, 1, 1], e, r) for s in (1, -1)]
        # the skin map
        S = z["n"].shape[0]; pos, hit = spread(uv.reshape(-1, 4, 2), v[faces], S)
        brow, lip, at = brow_and_lip(f, build, rng); P = pos.reshape(-1, 3); front = smooth01(.055, .075, P[:, 2]) * (P[:, 1] > 1.53)
        get = lambda m: map_coordinates(m, at(P[:, 0], P[:, 1]), order=1, mode='constant') * front
        X, Y, Z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        scalp, jaw = grows(P, f)
        skin = np.stack([get(lip), get(brow), scalp, jaw * (1 - get(lip))], 1).reshape(S, S, 4)
        n = z["n"].astype(np.float32); ao = np.repeat(np.repeat(z["ao"].astype(np.float32), 2, 0), 2, 1); ao = gaussian_filter(ao, 2.0)
        inner = (np.exp(-((X - .0095) / .0085) ** 2 - ((Y - f["nose"] - .004) / .010) ** 2) * smooth01(.126, .120, Z) * smooth01(.09, .10, Z)).reshape(S, S); ao = ao * (1 - .85 * inner)
        save_png(np.dstack([n[:, :, 0], n[:, :, 1], np.clip(ao, 0, 1)]), os.path.join(out, "body_%s_n.png" % tag)); save_png(bleed(skin, hit), os.path.join(out, "body_%s_s.png" % tag))
        # the body itself, corners split where the map is cut
        me = new_mesh("m", to_blender(v), faces).data; me.uv_layers.new(name="u"); me.uv_layers[0].data.foreach_set("uv", uv.astype(np.float32).reshape(-1)); me.polygons.foreach_set("use_smooth", [True] * len(faces))
        vi, nr, tg, u2, tri = corners(me); nr = to_game(nr); tg = np.concatenate([to_game(tg[:, :3]), tg[:, 3:]], 1)
        q = v * np.array([1, 1, 1]); flush = np.zeros(len(v)); m = np.abs(v[:, 0])
        for c, rad, a in [((.050, 1.600, .098), .021, .8), ((0, f["nose"], .135), .014, .85), ((.088, f["ear"][1], .01), .024, .8), ((.088, .50, .05), .04, .45), ((.09, .015, .15), .045, .5)]:
            flush = np.maximum(flush, a * np.exp(-((m - c[0]) ** 2 + (v[:, 1] - c[1]) ** 2 + (v[:, 2] - c[2]) ** 2) / rad ** 2))
        o = shoulder(build); al = (m - o[0]) * np.sin(ARM_OUT) - (v[:, 1] - o[1]) * np.cos(ARM_OUT); arm_ = m > .30
        flush = np.maximum(flush, arm_ * (.55 * bump(al - .612, .022) + .5 * bump(al - .70, .030) + .35 * bump(al - .27, .03)))
        lid_move = np.zeros_like(v)
        for s, l in zip((1, -1), lids): k = v[:, 0] * s > 0; lid_move[k] = l.close(v[k] * [s, 1, 1]) * [s, 1, 1]
        moves = [shape(k, v, f) for k in range(5)] + [lid_move]
        def normals(p):
            fn = np.cross(p[faces[:, 2]] - p[faces[:, 0]], p[faces[:, 3]] - p[faces[:, 1]]); a = np.zeros_like(p)
            for k in range(4): np.add.at(a, faces[:, k], fn)
            return a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)
        n0 = normals(v); cover = np.load(os.path.join(work, "cover_%s.npy" % tag)) if os.path.exists(os.path.join(work, "cover_%s.npy" % tag)) else np.zeros(len(v), int)
        A = dict(v=v[vi], n=nr, t=tg, i=tri, col=np.stack([flush, 0 * flush, 0 * flush, 1 + 0 * flush], 1)[vi], uv=v[vi][:, :2], uv2=np.stack([v[:, 2], cover], 1)[vi], map=u2, bones=ids[vi], w=w[vi])
        for k, d in enumerate(moves):
            A["mv%d" % k] = (v + d)[vi]; nn = nr + (normals(v + d) - n0)[vi]; A["mn%d" % k] = nn / np.linalg.norm(nn, axis=1, keepdims=True)
        # eyes and lashes
        for s, l in zip((1, -1), lids):
            for kind in ("ball", "lash"):
                if kind == "ball": V, T, N = eyeball(e, r); move = np.zeros_like(V)
                else:
                    V, T, N, root = lashes(l, v, rng); a = l.turn(root)[:, None]; b = V - e; c_, s_ = np.cos(a[:, 0]), np.sin(a[:, 0]); g = b.copy(); g[:, 1] = b[:, 1] * c_ + b[:, 2] * s_; g[:, 2] = -b[:, 1] * s_ + b[:, 2] * c_; move = g - b
                if s < 0: V, N, move, T = V * [-1, 1, 1], N * [-1, 1, 1], move * [-1, 1, 1], T[:, ::-1]
                c = len(V); at0 = len(A["v"]); one = np.ones(c); W = np.zeros((c, 4)); W[:, 0] = 1; B = np.zeros((c, 4), int); B[:, 0] = HEAD
                add = dict(v=V, n=N, t=np.stack([one, 0 * one, 0 * one, one], 1), col=np.stack([0 * one, 0 * one, 0 * one, one], 1), uv=V[:, :2], uv2=np.stack([V[:, 2], one * (-1 if kind == "ball" else -2)], 1), map=np.zeros((c, 2)), bones=B, w=W)
                for k in range(6): add["mv%d" % k] = V + (move if k == 5 else 0); add["mn%d" % k] = N
                A["i"] = np.concatenate([A["i"], T.reshape(-1) + at0])
                for k in add: A[k] = np.concatenate([A[k], add[k]])
        write(out, "body_" + tag, A, {"shapes": SHAPES + ["blink"], "eye": list(map(float, e)), "eye_r": r})
        print("body_" + tag, len(A["v"]), "points", len(A["i"]) // 3, "triangles; lids open", np.degrees(lids[0].up - lids[0].lo).round().astype(int).tolist(), flush=True)
if __name__ == "__main__": main()
