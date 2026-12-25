"""Everything people wear, cut to the scanned bodies. Cloth is hung on them and left to fall; leather and iron are shaped
as solids around them. The fine shape is then laid into a map on a lighter mesh.
    python -I tools/art/garments.py WORK OUT --build a [--only flax_shirt,...] [--px 1024] [--h 0.0022]"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from paint import *
from sculpt import *
from scipy.spatial import cKDTree

work, out = sys.argv[1:3]
opt = lambda k, d: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d
build = "ab".index(opt("--build", "a")); tag = "ab"[build]; man = build == 0; px = int(opt("--px", "1024")); fine = float(opt("--h", "0.0022"))
chosen = opt("--only", ""); want = lambda n: not chosen or n in chosen.split(",")
WORN = ["flax_shirt", "hide_jerkin", "iron_cuirass", "flax_trousers", "hide_trousers", "iron_greaves", "foot_wraps", "hide_boots", "fur_hood", "iron_helm", "cloak", "rain_cape"]
LINEN, HIDE, DARK, FUR, IRON, CORD = (np.array(c) for c in ((.80, .72, .56), (.45, .33, .23), (.30, .20, .13), (.70, .60, .46), (.46, .47, .50), (.62, .50, .32)))
cloth, leather, fur, iron, cord = 1, 2, 3, 4, 5

# ------------------------------------------------------------------ the body, as a distance
Z = np.load(os.path.join(work, "body_%s.npz" % tag)); V, F = Z["v"], Z["faces"]
N = point_normals(V, F)
LO, HB = np.array([-.70, -.05, -.24]), .0045; DIM = np.array([312, 414, 108])
def body_field():
    path = os.path.join(work, "field_%s.npy" % tag)
    if os.path.exists(path): return np.load(path)
    q = V[F]; nq = N[F]; pts = np.concatenate([V, q.mean(1), (q + np.roll(q, 1, 1)).reshape(-1, 3) / 2]); nrm = np.concatenate([N, nq.mean(1), (nq + np.roll(nq, 1, 1)).reshape(-1, 3) / 2])
    keep = np.linalg.norm(pts - Z["eye"] * [1, 1, 1], axis=1) > .0135; keep &= np.linalg.norm(pts - Z["eye"] * [-1, 1, 1], axis=1) > .0135  # not the pockets the eyes sit in
    pts, nrm = pts[keep], nrm[keep]; t = cKDTree(pts); d = np.empty(DIM, np.float32); ax = [LO[k] + HB * np.arange(DIM[k]) for k in range(3)]
    for i, x in enumerate(ax[0]):
        g = np.stack(np.meshgrid([x], ax[1], ax[2], indexing='ij'), -1).reshape(-1, 3); r, j = t.query(g, k=3, distance_upper_bound=.09)
        ok = np.isfinite(r[:, 0]); s = np.full(len(g), .09); jj = np.where(np.isfinite(r[ok]), j[ok], j[ok][:, :1]); e = g[ok][:, None] - pts[jj]; side = (e * nrm[jj]).sum(-1).sum(1); s[ok] = r[ok, 0] * np.where(side < 0, -1, 1); d[i] = s.reshape(DIM[1], DIM[2])
    np.save(path, d); return d
BODY = body_field()
def flesh(p): return map_coordinates(BODY, ((p - LO) / HB).T, order=1, mode='nearest')

# ------------------------------------------------------------------ shapes, as in tools/sculpt.gd
SH = shoulder(build)
def along(p): return (np.abs(p[:, 0]) - SH[0]) * np.sin(ARM_OUT) - (p[:, 1] - SH[1]) * np.cos(ARM_OUT)
def on_arm(p): return (np.abs(p[:, 0]) > SH[0] + (1.385 - p[:, 1]) * .42) & (p[:, 1] > .60)
def neck(p, r, y=1.480, z=.012, sz=.95): return r - np.linalg.norm((p - [0, y, z]) * [1, 1, sz], axis=1)
def top_clip(p, hem, sleeve, r=.078): return np.where(on_arm(p), np.maximum(along(p) - sleeve, p[:, 1] - 1.52), np.maximum(np.maximum(hem - p[:, 1], p[:, 1] - 1.52), neck(p, r)))
def leg_clip(p, top, bottom): return np.maximum(np.maximum(p[:, 1] - top, bottom - p[:, 1]), np.maximum(np.abs(p[:, 0]) - .27, np.where(p[:, 1] < .66, -1, np.where((np.abs(p[:, 0]) > .222) & (p[:, 1] < 1.05), (np.abs(p[:, 0]) - .222), -1))))
def wave(p, a): return a * (np.sin(p[:, 1] * 95 + np.sin(p[:, 0] * 31) * 2 + p[:, 2] * 24) * .6 + np.sin(p[:, 1] * 47 - p[:, 0] * 38 + p[:, 2] * 29) * .6)
s01 = smooth01
def loose(p, flare):
    d = flesh(p); w = 0 if man else -.012
    for c, r in (((0, 1.12, 0), (.140 + w, .22, .106 + w * .5)), ((0, 1.285, .012), (.150, .12, .104) if man else (.130, .11, .108)), ((0, .90, 0), (.158 + flare, .17, .118 + flare))): d = smin(d, ell(p, c, np.array(r)), .05)
    return d
def dints(p, a):
    """Hammer marks."""
    return a * noise(p * 60)
# ------------------------------------------------------------------ cloth
def arrays(o):
    me = o.data; me.calc_loop_triangles(); t = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", t); return to_game(coords(me)), t.reshape(-1, 3)
def only_(o): only(o)

_body = None
def body_object():
    global _body
    if _body is None:
        _body = from_arrays("flesh", V, F); modify(_body, 'DECIMATE', ratio=.35); m = _body.modifiers.new("c", 'COLLISION'); _body.collision.thickness_outer = .0035; _body.collision.thickness_inner = .02; _body.collision.cloth_friction = 12
    return _body

def clean(me):
    """Leaves one sound sheet: no slivers, no pinched points, no crumbs, no saw-toothed edge."""
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.dissolve_degenerate(bm, dist=.0010, edges=bm.edges[:])
    for _ in range(12):
        bad = [v for v in bm.verts if not v.link_faces or any(len(e.link_faces) > 2 for e in v.link_edges) or sum(len(e.link_faces) == 1 for e in v.link_edges) > 2 or (len(v.link_faces) == 1)]
        if not bad: break
        bmesh.ops.delete(bm, geom=bad, context='VERTS')
    seen, best = set(), []
    for v in bm.verts:
        if v in seen: continue
        part, todo = [], [v]; seen.add(v)
        while todo:
            q = todo.pop(); part.append(q)
            for e in q.link_edges:
                w = e.other_vert(q)
                if w not in seen: seen.add(w); todo.append(w)
        if len(part) > len(best): best = part
    best = set(best); bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in best], context='VERTS')
    for _ in range(30):  # ease the cut edge along itself
        rim = [v for v in bm.verts if v.is_boundary]; to = {v: sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary), v.co * 0) / 2 for v in rim}
        for v, c in to.items(): v.co = v.co.lerp(c, .5)
    bm.to_mesh(me); bm.free(); me.update()

def drape(surface, clip, lo, hi, faces, slack, stiff, pins, frames=46, heavy=.30):
    """A single sheet cut from the space around the body, given more cloth than it needs, and dropped."""
    v, f = solid(surface, lo, hi, .0062); keep = clip(v[f].mean(1)) < 0; f = f[keep]; u = np.unique(f); m = np.full(len(v), -1); m[u] = np.arange(len(u)); v, f = v[u], m[f]
    o = from_arrays("cloth", v, f); clean(o.data); only_(o)
    try: bpy.ops.object.quadriflow_remesh(target_faces=faces, use_preserve_boundary=True, use_mesh_symmetry=False, seed=2)
    except RuntimeError as e: print("quadriflow:", e)
    # tidy the edge, keep off the skin
    v = to_game(coords(o.data)); print("  cloth points", len(v), "quads", sum(len(q.vertices) == 4 for q in o.data.polygons), "of", len(o.data.polygons), flush=True)
    g = o.vertex_groups.new(name="pin"); p = pins(v)
    for i in np.nonzero(p > .01)[0]: g.add([int(i)], float(p[i]), 'REPLACE')
    body_object(); c = o.modifiers.new("cloth", 'CLOTH'); s = c.settings; s.quality = 7; s.mass = heavy; s.vertex_group_mass = "pin"; s.pin_stiffness = 1.0
    s.tension_stiffness = s.compression_stiffness = 14 * stiff; s.shear_stiffness = 4 * stiff; s.bending_stiffness = .35 * stiff ** 2; s.tension_damping = s.compression_damping = 6; s.bending_damping = .6; s.air_damping = 2
    s.shrink_min = -slack; k = c.collision_settings; k.collision_quality = 3; k.distance_min = .003; k.use_self_collision = False
    sc = bpy.context.scene; sc.frame_start = 1; sc.frame_end = frames; c.point_cache.frame_end = frames; t = time.time()
    for q in range(1, frames + 1): sc.frame_set(q)
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); sc.frame_set(1); bpy.data.objects.remove(o)
    r = bpy.data.objects.new("hung", me); sc.collection.objects.link(r)
    v = to_game(coords(me)); d = flesh(v); low = d < .0042; n = grad(v); v[low] += n[low] * (.0042 - d[low])[:, None]; me.vertices.foreach_set("co", to_blender(v).astype(np.float32).reshape(-1)); me.update()
    print("  hung in %.0f s" % (time.time() - t), flush=True); return r
def grad(p, e=.003): g = np.stack([flesh(p + np.eye(3)[k] * e) - flesh(p - np.eye(3)[k] * e) for k in range(3)], 1); return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)

def sheet(o, thick, hem=None):
    """Gives a hung sheet a thickness, turned hems, and curves between its points."""
    v = to_game(coords(o.data))
    if hem is not None:  # a turned hem stands a little proud, all along the open edges
        me = o.data; e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2); q = np.concatenate([np.sort(np.stack([a, b], 1), 1) for a, b in edge_pairs(me)]); u, c = np.unique(q, axis=0, return_counts=True); b = np.unique(u[c == 1])
        d, _ = cKDTree(v[b]).query(v); f_ = mesh_faces(me); n = vertex_normals(o); v = v + n * (hem * (s01(.017, .013, d)))[:, None]; me.vertices.foreach_set("co", to_blender(v).astype(np.float32).reshape(-1)); me.update()
    modify(o, 'SUBSURF', levels=2, render_levels=2); modify(o, 'SOLIDIFY', thickness=thick, offset=0.0, use_even_offset=False); return arrays(o)
def edge_pairs(me):
    ls, lt = ints(me.polygons, "loop_start", len(me.polygons)), ints(me.polygons, "loop_total", len(me.polygons)); vi = ints(me.loops, "vertex_index", len(me.loops))
    for n in np.unique(lt):
        q = vi[ls[lt == n][:, None] + np.arange(n)]
        for k in range(n): yield q[:, k], q[:, (k + 1) % n]
def mesh_faces(me): return None
def vertex_normals(o):
    n = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get("normal", n); return to_game(n.reshape(-1, 3))

# ------------------------------------------------------------------ tufts: fur as geometry
# ------------------------------------------------------------------ from fine shapes to what the game draws
def nearest_weights(p):
    """Cloth goes where the skin beneath it goes."""
    global _tree
    try: _tree
    except NameError: _tree = [cKDTree(V[V[:, 0] >= -.004]), np.nonzero(V[:, 0] >= -.004)[0], cKDTree(V[V[:, 0] <= .004]), np.nonzero(V[:, 0] <= .004)[0], cKDTree(V)]
    w = np.zeros((len(p), COUNT)); leg = p[:, 1] < .86
    for m, t, back in ((leg & (p[:, 0] >= 0), _tree[0], _tree[1]), (leg & (p[:, 0] < 0), _tree[2], _tree[3]), (~leg, _tree[4], None)):
        if not m.any(): continue
        d, j = t.query(p[m], k=10); j = back[j] if back is not None else j; a = 1 / (d + .004) ** 2; a /= a.sum(1, keepdims=True); q = np.zeros((m.sum(), COUNT)); r = np.repeat(np.arange(m.sum()), 40); np.add.at(q, (r, Z["ids"][j].reshape(-1)), (a[:, :, None] * Z["w"][j]).reshape(-1)); w[m] = q
    top = np.argsort(-w, 1)[:, :4]; t = np.take_along_axis(w, top, 1); return top, t / t.sum(1, keepdims=True)

def finish(name, parts, tris, extra=()):
    """parts: [points, triangles, colour, kind, share]. Lightens them, lays the fine shape into one map, and writes the mesh out."""
    his, los, info = [], [], []
    for v, f, c, k, share in parts:
        h = from_arrays("hi", v, f); h.data.polygons.foreach_set("use_smooth", [True] * len(h.data.polygons)); his.append(h)
        l = h.copy(); l.data = h.data.copy(); bpy.context.scene.collection.objects.link(l); r = min(1.0, tris * share / max(len(f), 1)); modify(l, 'DECIMATE', ratio=r) if r < 1 else None; los.append(l); info.append((c, k, len(l.data.vertices)))
    only(*los); bpy.ops.object.join() if len(los) > 1 else None; lo = bpy.context.view_layer.objects.active; only(*his); bpy.ops.object.join() if len(his) > 1 else None; hi = bpy.context.view_layer.objects.active
    while lo.data.uv_layers: lo.data.uv_layers.remove(lo.data.uv_layers[0])
    lo.data.uv_layers.new(name="u"); only(lo); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.004); bpy.ops.object.mode_set(mode='OBJECT')
    lo.data.polygons.foreach_set("use_smooth", [True] * len(lo.data.polygons)); lo.data.update()
    n, ao = bake(hi, lo, 'NORMAL', 1), bake(hi, lo, 'AO', 10)[:, :, 0]; save_png(np.dstack([n[:, :, 0], n[:, :, 1], gaussian_filter(ao, 1.2)]), os.path.join(out, name + "_n.png"))
    vi, nr, tg, uv, tri = corners(lo.data); p = to_game(coords(lo.data)); order = np.concatenate([np.full(c, i) for i, (_, _, c) in enumerate(info)]); col = np.array([i[0] for i in info]); kind = np.array([i[1] for i in info]); q = p[vi]; ids, w = nearest_weights(p)
    A = dict(v=q, n=to_game(nr), t=np.concatenate([to_game(tg[:, :3]), tg[:, 3:]], 1), i=tri, col=np.concatenate([col[order[vi]], np.ones((len(vi), 1))], 1), uv=q[:, :2], uv2=np.stack([q[:, 2], kind[order[vi]]], 1), map=uv, bones=ids[vi], w=w[vi])
    for v, f, m, c, k in extra:
        at = len(A["v"]); ids, w = nearest_weights(v); one = np.ones(len(v)); white = np.tile([.0005, .0005], (len(v), 1))
        add = dict(v=v, n=m, t=np.stack([one, 0 * one, 0 * one, one], 1), col=np.concatenate([c, one[:, None]], 1), uv=v[:, :2], uv2=np.stack([v[:, 2], one * k], 1), map=white * 0 - 1, bones=ids, w=w)
        A["i"] = np.concatenate([A["i"], f.reshape(-1) + at])
        for k_ in add: A[k_] = np.concatenate([A[k_], add[k_]])
    write(out, name, A); print(name, len(A["v"]), "points", len(A["i"]) // 3, "triangles", flush=True)
    for o in (lo, hi): bpy.data.objects.remove(o)

def bake(hi, lo, kind, samples):
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = samples; sc.cycles.use_denoising = False; sc.render.threads_mode = 'FIXED'; sc.render.threads = 2
    if sc.world is None: sc.world = bpy.data.worlds.new("w")
    im = bpy.data.images.new("b", px, px, alpha=False, float_buffer=True, is_data=True); m = bpy.data.materials.new("b"); m.use_nodes = True; t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = im; m.node_tree.nodes.active = t; lo.data.materials.clear(); lo.data.materials.append(m)
    if _body: _body.hide_render = True
    only(hi, lo); b = sc.render.bake; b.use_selected_to_active = True; b.cage_extrusion = .003; b.max_ray_distance = .008; b.margin = 6; b.margin_type = 'EXTEND'; b.normal_space = 'TANGENT'; bpy.ops.object.bake(type=kind)
    a = np.empty(px * px * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); return a.reshape(px, px, 4)[::-1, :, :3]

def part(fn, lo, hi, c, k, share, h=None): v, f = solid(fn, lo, hi, h or fine); return [v, f, np.array(c), k, share]
TOP = ([-.42, .80, -.20], [.42, 1.54, .20]); LEGS = ([-.27, .08, -.20], [.27, 1.04, .20])

# ------------------------------------------------------------------ the wardrobe
rng = np.random.default_rng(11)
def shell(d, grow, clip, k=.004): return smax(d - grow, clip, k)
def belt(base, y, half, tall=.0055): return lambda p: shell(base(p), tall, np.maximum(np.abs(p[:, 1] - y) - half, np.abs(p[:, 0]) - .235))
def fur_trim(fn, lo, hi, count, long_, c=FUR, flow=(0, -1, 0)):
    """Fur along a band: a dark underlayer, and locks standing out of it."""
    v, f = solid(fn, lo, hi, .0045); n = point_normals(v, f); up = flesh(v) > .004; fl = np.tile(np.array(flow, float), (len(v), 1)); fl -= n * (fl * n).sum(1, keepdims=True); fl /= np.maximum(np.linalg.norm(fl, axis=1, keepdims=True), .2)
    a = tufts(v[up], n[up], fl[up], long_, .0044, count, rng); tone = a[3][:, None] * c; return [v, f, c * .55, fur, .06], (a[0], a[1], a[2], tone, fur)

def shirt_sheet(hem, sleeve, base, slack, stiff, faces, r=.082, open_=None):
    clip = lambda p: np.maximum(top_clip(p, hem, sleeve, r), open_(p) if open_ else -1)
    pins = lambda p: np.maximum(np.where(on_arm(p), 0, s01(r + .026, r + .008, np.linalg.norm((p - [0, 1.48, .012]) * [1, 1, .95], axis=1))), np.where(on_arm(p), 0, s01(.020, .010, np.abs(p[:, 1] - 1.0))))
    return drape(base, clip, *TOP, faces, slack, stiff, pins)

def flax_shirt():
    base = lambda p: loose(p, .012) - (.0085 + np.where(on_arm(p), s01(.04, .215, along(p)) * .018, 0)); o = shirt_sheet(.850, .225, base, .075, 1.0, 15000)
    v, f = sheet(o, .0022, .0013); parts = [[v, f, LINEN * [1.02, 1, .94], cloth, .78]]; parts.append(part(belt(lambda p: base(p) - .001, 1.0, .017), *TOP, DARK, leather, .12)); parts.append(buckle(base, 1.0)); finish("flax_shirt_" + tag, parts, 20000)
def buckle(base, y):
    z = front_of(base, 0, y); fn = lambda p: smax(np.abs(np.linalg.norm((p[:, :2] - [0, y]) * [.82, 1], axis=1) - .019) - .0032, np.abs(p[:, 2] - z - .008) - .0030, .002)
    fn2 = lambda p: np.minimum(fn(p), cone(p, (-.003, y, z + .011), (-.003, y + .001, z + .0112), .001, .001) if False else fn(p)); return part(fn2, [-.04, y - .03, z - .01], [.04, y + .03, z + .03], IRON * 1.1 if False else CORD * .8, iron, .06, .0011)
def front_of(base, x, y):
    z = np.linspace(.22, .02, 400); d = base(np.stack([np.full(400, x), np.full(400, y), z], 1)); return z[np.argmax(d < 0)] if (d < 0).any() else .1

def hide_jerkin():
    under_base = lambda p: flesh(p) - (.0075 + np.where(on_arm(p), s01(.08, .25, along(p)) * .010, 0)); jacket = lambda p: loose(p, .016)
    def c(p):
        y = p[:, 1]; e = np.maximum(np.maximum(.815 - y, y - 1.49), .088 - np.linalg.norm((p - [0, 1.478, .018]) * [1, .9, .9], axis=1)); e = np.where(p[:, 2] > 0, np.maximum(e, .010 + np.maximum(y - 1.27, 0) * .16 + np.maximum(1.0 - y, 0) * .10 - np.abs(p[:, 0])), e); return np.where(on_arm(p), np.maximum(e, along(p) - .055), e)
    o = shirt_sheet(.86, .255, under_base, .06, 1.2, 12000, .084, lambda p: -.040 - c(p)); v, f = sheet(o, .0020, .0012); parts = [[v, f, LINEN * .92, cloth, .30]]
    seam = lambda p: .0011 * np.exp(-((np.abs(np.abs(p[:, 0]) - .105) / .0016) ** 2)) * (.6 + .4 * np.sin(p[:, 1] * 900)) - .0016 * np.exp(-((np.abs(np.abs(p[:, 0]) - .101) / .0018) ** 2))
    J = lambda p: shell(jacket(p), .0165 + wave(p, .0009) + dints(p * .6, .0005) + seam(p), c(p), .006); parts.append(part(J, *TOP, HIDE, leather, .42))
    trim = lambda p: shell(jacket(p), .0195, np.maximum(c(p) - .004, np.minimum(p[:, 1] - .836, np.where(on_arm(p), .036 - along(p), np.linalg.norm((p - [0, 1.478, .018]) * [1, .9, .9], axis=1) - .104))), .008); a, b = fur_trim(trim, *TOP, 5200, .026); parts.append(a)
    def laces(p):
        d = np.full(len(p), 9.0)
        for i in range(6):
            y = 1.045 + i * .042
            for s in (-1, 1): A, B = (-.026 * s, y), (.026 * s, y + .038); d = np.minimum(d, cone(p, (A[0], A[1], front_of(J0, A[0], A[1]) + .001), (B[0], B[1], front_of(J0, B[0], B[1]) + .001), .0027, .0027))
        return d
    J0 = lambda p: jacket(p) - .0165; parts.append(part(laces, [-.05, 1.02, .04], [.05, 1.32, .22], CORD, cord, .06, .0013)); parts.append(part(belt(J0, .995, .021), *TOP, DARK, leather, .10)); parts.append(buckle(J0, .995)); finish("hide_jerkin_" + tag, parts, 26000, [b])

def iron_cuirass():
    c0 = lambda p: top_clip(p, .86, .290, .084)
    def cp(p): y = p[:, 1]; e = np.maximum(1.015 - y - np.abs(p[:, 0]) * .12, y - 1.49); e = np.maximum(e, .090 - np.linalg.norm((p - [0, 1.482, .014]) * [1, .95, .92], axis=1)); return np.where(on_arm(p), np.maximum(e, along(p) + .022), e)
    quilt = lambda p: .0082 + np.where(on_arm(p), s01(.08, .25, along(p)) * .008, 0) + .0026 * np.sqrt(np.abs(np.sin((np.where(on_arm(p), along(p), p[:, 1])) * 105))) + dints(p, .0003)
    parts = [part(lambda p: shell(flesh(p), quilt(p), np.maximum(c0(p), -.034 - cp(p))), *TOP, DARK * 1.15, leather, .22)]
    B = lambda p: smin(smin(flesh(p), ell(p, (0, 1.225, .004), np.array((.160, .23, .122) if man else (.146, .23, .120))), .035), ell(p, (0, 1.30, .01), np.array((.150, .13, .120))), .04)
    keel = lambda p: .0050 * np.exp(-(np.abs(p[:, 0]) / .010)) * (p[:, 2] > 0) * s01(1.03, 1.10, p[:, 1])
    rim = lambda p, e: .0042 * np.exp(-((e + .0050) / .0036) ** 2) + .0014 * np.exp(-((e + .0175) / .0016) ** 2)
    def rivets(p):
        a = np.arctan2(p[:, 0], p[:, 2]); u = (a * 5.5 / np.pi * 2) % 1 - .5; y = 1.0405 + np.abs(p[:, 0]) * -.12; return .0026 * np.maximum(1 - ((u * .052) ** 2 + (p[:, 1] - y) ** 2) / .0038 ** 2, 0) ** .5
    parts.append(part(lambda p: shell(B(p), .0165 + keel(p) + rim(p, cp(p)) + rivets(p) + dints(p, .00035), cp(p), .004), *TOP, IRON, iron, .30))
    for k in range(3):
        y0 = -.056 + k * .038; e = lambda p, y0=y0: np.maximum(np.maximum(y0 - along(p), along(p) - y0 - .060), (.140 if man else .120) - np.abs(p[:, 0])); fl = lambda p, y0=y0, k=k: .0300 - k * .0036 + .0060 * s01(y0 + .02, y0 + .06, along(p)) + rim(p, along(p) - y0 - .060) + dints(p, .0003)
        parts.append(part(lambda p, e=e, fl=fl: np.where(p[:, 1] > 1.15, shell(smin(flesh(p), ell(p * [1, 1, 1], (0, 9, 0), np.array((1, 1, 1))), .01), fl(p), e(p), .004), 1.0), *TOP, IRON * (1 - k * .05), iron, .08))
    T = lambda p: loose(p, .022); lame = lambda p: .0150 + .0035 * (1 - ((.968 - p[:, 1]) / .0445) % 1) + rim(p, .838 - p[:, 1]); tc = lambda p: np.maximum(np.maximum(p[:, 1] - .972, .838 - p[:, 1]), np.maximum(.012 - np.abs(p[:, 0]) + (.05 * (p[:, 2] < 0)), np.abs(p[:, 0]) - .24)); parts.append(part(lambda p: shell(T(p), lame(p), tc(p), .003), *TOP, IRON * .92, iron, .16))
    sb = lambda p: loose(p, .004) - .013; parts.append(part(belt(sb, .985, .024, .0085), *TOP, DARK, leather, .06)); parts.append(buckle(lambda p: sb(p) - .004, .985)); finish("iron_cuirass_" + tag, parts, 34000)

def trousers(bottom, slack, stiff, grow, faces):
    base = lambda p: flesh(p) - grow(p); pins = lambda p: np.maximum(s01(.972, .990, p[:, 1]), .9 * s01(bottom + .028, bottom + .014, p[:, 1])); return drape(base, lambda p: leg_clip(p, 1.010, bottom), *LEGS, faces, slack, stiff, pins)
def flax_trousers():
    g = lambda p: .0080 + .016 * s01(.90, .72, p[:, 1]) * s01(.30, .42, p[:, 1]) + .010 * s01(.62, .45, p[:, 1]); o = trousers(.300, .085, 1.0, g, 15000); v, f = sheet(o, .0022, .0013); parts = [[v, f, LINEN * [.74, .68, .60], cloth, .80]]
    b = lambda p: flesh(p) - .0085; parts.append(part(lambda p: shell(b(p), .0050 + .0012 * np.sin(p[:, 0] * 260 + p[:, 1] * 500), np.maximum(np.abs(p[:, 1] - .997) - .0085, np.abs(p[:, 0]) - .235)), *LEGS, CORD, cord, .20)); finish("flax_trousers_" + tag, parts, 19000)
def hide_trousers():
    g = lambda p: .0085 + .009 * s01(.90, .72, p[:, 1]) * s01(.20, .42, p[:, 1]); o = trousers(.130, .050, 2.2, g, 14000); v, f = sheet(o, .0030, .0014); parts = [[v, f, HIDE * .82, leather, .74]]; hung = cKDTree(v); hn = None
    patch = lambda p: np.maximum(np.linalg.norm(np.stack([np.abs(p[:, 0]) - .094, (p[:, 1] - .500) * .78], 1), axis=1) - .052, .012 - p[:, 2]); stitch = lambda p: .0014 * np.exp(-((patch(p) + .0060) / .0014) ** 2) * (np.sin(np.arctan2(p[:, 1] - .5, np.abs(p[:, 0]) - .094) * 46) > -.2)
    parts.append(part(lambda p: shell(np.minimum(flesh(p) - .010, hung.query(p)[0] - .0015), .0042 + stitch(p), patch(p), .005), [-.2, .42, 0], [.2, .60, .2], HIDE * 1.18, leather, .12)); b = lambda p: flesh(p) - .0095; parts.append(part(belt(b, .996, .014, .0050), *LEGS, DARK, leather, .14)); finish("hide_trousers_" + tag, parts, 20000)
def iron_greaves():
    c = lambda p: leg_clip(p, 1.010, .120); front = lambda p: -.030 - p[:, 2]; rim = lambda e: .0034 * np.exp(-((e + .0040) / .0030) ** 2)
    parts = [part(lambda p: shell(flesh(p), .0085 + .0024 * np.sqrt(np.abs(np.sin(p[:, 1] * 105))) + dints(p, .0003), c(p)), *LEGS, DARK * 1.15, leather, .30)]; x = lambda p: np.abs(p[:, 0])
    def add(e, g, share): parts.append(part(lambda p: shell(flesh(p), g(p) + rim(e(p)) + dints(p, .0003), e(p), .004), *LEGS, IRON, iron, share))
    add(lambda p: np.maximum(np.maximum(p[:, 1] - .800 + (x(p) - .09) * -.35, .560 - p[:, 1]), np.maximum(front(p), .034 - x(p))), lambda p: .0200 + .003 * np.exp(-np.abs(x(p) - .095) / .008) * (p[:, 2] > 0), .24)
    add(lambda p: np.maximum(np.maximum(np.abs(p[:, 1] - .502) - .052, -.004 - p[:, 2]), .034 - x(p)), lambda p: .0225 + .012 * s01(.05, 0, np.abs(p[:, 1] - .502)), .16)
    add(lambda p: np.maximum(np.maximum(p[:, 1] - .462, .125 - p[:, 1]), front(p)), lambda p: .0180 + .0055 * np.exp(-np.abs(x(p) - .092) / .007) * (p[:, 2] > 0), .26); finish("iron_greaves_" + tag, parts, 26000)

FEET = ([-.20, -.03, -.13], [.20, .36, .23])
def foot_wraps():
    y = lambda p: p[:, 1]; band = lambda p: (y(p) * 26 + p[:, 2] * 15 + np.abs(p[:, 0] - np.sign(p[:, 0]) * .09) * 8) % 1; c = lambda p: np.maximum(y(p) - .215, p[:, 2] - .125 + y(p) * .1)
    parts = [part(lambda p: shell(flesh(p), .0040 + .0034 * band(p) ** .5 * s01(1, .93, band(p)) + dints(p, .0004), c(p)), *FEET, LINEN * .88, cloth, .78, .0018)]
    parts.append(part(lambda p: shell(flesh(p), .0075, np.maximum(y(p) - .010, -.03 - y(p))), *FEET, HIDE * .8, leather, .22)); finish("foot_wraps_" + tag, parts, 15000)
def hide_boots():
    y = lambda p: p[:, 1]; last = lambda p: smin(smin(flesh(p), ell(p * [1, 1, 1], (.096, .032, .104), np.array((.050, .036, .064))), .03), ell(p, (-.096, .032, .104), np.array((.050, .036, .064))), .03); c = lambda p: y(p) - .330
    crease = lambda p: .0018 * np.sin((y(p) * 1.0 + p[:, 2] * .55) * 190) * np.exp(-((y(p) - .095 - .0 * p[:, 2]) / .035) ** 2) + wave(p, .0007) * s01(.24, .12, y(p)); seam = lambda p: .0013 * np.exp(-((p[:, 2] + .02 - y(p) * .05) / .0016) ** 2) * (.6 + .4 * np.sin(y(p) * 800)); B = lambda p: last(p) - (.0100 + .006 * s01(.18, .33, y(p)))
    parts = [part(lambda p: shell(B(p), crease(p) + seam(p) + dints(p, .0004), c(p)), *FEET, HIDE * .88, leather, .58)]; parts.append(part(lambda p: shell(B(p), .0048, y(p) - .020 - .010 * s01(-.03, -.06, p[:, 2]), .003), *FEET, DARK * .8, leather, .18))
    parts.append(part(lambda p: shell(B(p), .0040, np.minimum(np.abs(y(p) - .118 + p[:, 2] * .25) - .010, np.abs(y(p) - .205) - .010), .003), *FEET, DARK, leather, .16)); a, b = fur_trim(lambda p: shell(B(p), .0045, np.maximum(y(p) - .338, .296 - y(p))), *FEET, 4600, .034); parts.append(a); finish("hide_boots_" + tag, parts, 19000, [b])

SKULL = np.array([0, 1.664, .021]); HEAD_BOX = ([-.17, 1.42, -.17], [.17, 1.82, .20])
def iron_helm():
    bowl = lambda p: ell(p, SKULL, np.array((.0935, .112, .119))); low = lambda p: 1.590 + (1.6905 - 1.590) * s01(.068, .092, p[:, 2])
    def c(p): return np.where((np.abs(p[:, 0]) < .0085 + .004 * s01(1.66, 1.62, p[:, 1])) & (p[:, 2] > .07), 1.622 - p[:, 1], low(p) - p[:, 1])
    ridge = lambda p: .0045 * np.exp(-np.abs(p[:, 0]) / .006) * (p[:, 1] > 1.70); rv = lambda p: .0028 * np.maximum(1 - (((np.arctan2(p[:, 0], p[:, 2] - .02) * 16 / np.pi) % 1 - .5) * .020 / .0040) ** 2 - ((p[:, 1] - low(p) - .012) / .0040) ** 2, 0) ** .5
    parts = [part(lambda p: shell(bowl(p), .006 + ridge(p) + dints(p, .00045), c(p), .003), *HEAD_BOX, IRON, iron, .55, .0018)]; band = lambda p: np.maximum(c(p) - .001, np.minimum(np.where(p[:, 1] > 1.69, np.abs(p[:, 0]) - .0105, 1), p[:, 1] - low(p) - .024)); parts.append(part(lambda p: np.maximum(shell(bowl(p), .0096 + rv(p), band(p), .003), -.0055 - 0 * p[:, 0] - (bowl(p) - .0)), *HEAD_BOX, IRON * .74, iron, .45, .0018)); finish("iron_helm_" + tag, parts, 15000)
def fur_hood():
    def dome(p):
        d = smin(flesh(p), ell(p, SKULL + [0, .004, -.004], np.array((.095, .108, .118))), .02)
        for s in (1, -1): d = smin(d, cone(p, (.055 * s, 1.60, .012), (.050 * s, 1.52, .012), .050, .055), .04)
        return smin(d, cone(p, (0, 1.60, -.015), (0, 1.47, -.030), .085, .100), .04)
    mouth = lambda p: np.where(p[:, 2] > .045, 1 - np.linalg.norm((p[:, :2] - [0, 1.622]) / [.068, .094], axis=1), -1); c = lambda p: np.maximum(np.maximum(1.462 - p[:, 1] - np.abs(p[:, 0]) * .05, mouth(p) * .06), p[:, 2] - .128); seam = lambda p: .0016 * np.exp(-(np.abs(p[:, 0]) / .0020) ** 2) * (.6 + .4 * np.sin((p[:, 1] + p[:, 2]) * 800)) * (p[:, 1] > 1.6)
    parts = [part(lambda p: shell(dome(p), .010 + wave(p, .0011) + dints(p, .0004) + seam(p), c(p), .005), *HEAD_BOX, HIDE * .95, leather, .90)]; r = lambda p: shell(dome(p), .0135, np.maximum(c(p) - .003, np.minimum(np.where(p[:, 2] > .045, -.26 - mouth(p), 1), p[:, 1] - 1.480)), .008); v, f = solid(r, *HEAD_BOX, .0045); n = point_normals(v, f); up = flesh(v) > .012; fl = (v - [0, 1.622, .06]) * [1, 1, 0]; low = v[:, 1] < 1.49; fl[low] = [0, -1, 0]; fl += [0, 0, .035]; fl /= np.linalg.norm(fl, axis=1, keepdims=True)
    a = tufts(v[up], n[up], fl[up], .030, .0044, 6500, rng); parts.append([v, f, FUR * .55, fur, .10]); finish("fur_hood_" + tag, parts, 15000, [(a[0], a[1], a[2], a[3][:, None] * FUR, fur)])

def under_legs():
    b = lambda p: smin(smin(flesh(p), ell(p, (0, .885, .012), np.array((.165, .135, .118))), .07), np.minimum(cone(p, (.075, .86, .022), (.092, .70, .012), .104, .098), cone(p, (-.075, .86, .022), (-.092, .70, .012), .104, .098)), .06)  # plain, straight and roomy
    c = lambda p: leg_clip(p, 1.0, .735); fold = lambda p: .0011 * np.sin(p[:, 1] * 70 + np.abs(p[:, 0]) * 90 + noise(p * 14) * 1.6) * s01(.97, .92, p[:, 1]) + .0006 * noise(p * 40); base = lambda p: b(p) - (.0055 + .006 * s01(.88, .76, p[:, 1]) + fold(p)); box = ([-.25, .70, -.18], [.25, 1.03, .18])
    parts = [part(lambda p: shell(base(p), 0, c(p), .002), *box, LINEN, cloth, .62)]; parts.append(part(lambda p: shell(base(p), .0028 + .0010 * np.sin(np.arctan2(p[:, 0], p[:, 2]) * 60), leg_clip(p, 1.004, .974), .003), *box, LINEN * .90, cloth, .20)); parts.append(part(lambda p: shell(base(p), .0016, leg_clip(p, .748, .7345), .002), *box, LINEN * .88, cloth, .18)); finish("under_legs_" + tag, parts, 14000)
def under_body():
    b = lambda p: smin(flesh(p), ell(p, (0, 1.262, .040), np.array((.108, .066, .082))), .045); band = lambda p: (p[:, 1] * 24 + p[:, 0] * 2.2) % 1  # a bound chest wrap, flat across
    box = ([-.20, 1.14, -.17], [.20, 1.40, .20]); finish("under_body_b", [part(lambda p: shell(b(p), .0065 + .0024 * band(p) ** .5 * s01(1, .9, band(p)) + .0005 * noise(p * 40), np.maximum(np.maximum(p[:, 1] - 1.345 - np.abs(p[:, 0]) * .06, 1.170 - p[:, 1]), np.where(on_arm(p), .02, np.abs(p[:, 0]) - .165)), .004), *box, LINEN, cloth, 1.0)], 9000)

def covers():
    """What skin each garment hides, one bit each; the last bit is the scalp."""
    p = V; f = {"flax_shirt": lambda: top_clip(p, .850, .215), "hide_jerkin": lambda: top_clip(p, .86, .250), "iron_cuirass": lambda: top_clip(p, .86, .290), "flax_trousers": lambda: leg_clip(p, 1.012, .300), "hide_trousers": lambda: leg_clip(p, 1.012, .130), "iron_greaves": lambda: leg_clip(p, 1.012, .120),
        "foot_wraps": lambda: np.maximum(p[:, 1] - .215, p[:, 2] - .118 + p[:, 1] * .1), "hide_boots": lambda: p[:, 1] - .330, "fur_hood": lambda: np.where(p[:, 2] < .045, 1.475 - p[:, 1], 1.0)}
    bits = np.zeros(len(p), int)
    for i, n in enumerate(WORN):
        if n in f: bits |= (f[n]() < -.014).astype(int) << i
    q = p - SKULL; bits |= ((p[:, 1] > 1.70) & (np.linalg.norm(q / [.09, .11, .115], axis=1) > .8)).astype(int) << 11; np.save(os.path.join(work, "cover_%s.npy" % tag), bits)

if __name__ == "__main__":
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    bpy.context.scene.world = bpy.data.worlds.new("w"); covers()
    for n in ["under_legs"] + (["under_body"] if build == 1 else []) + WORN[:10]:
        if want(n): t = time.time(); globals()[n](); print("  %s took %.0f s" % (n, time.time() - t), flush=True)
