"""The two bodies: a real scan (Blender Studio's Human Base Meshes, CC0), posed into the game's skeleton.
    python -I tools/art/bodies.py BUNDLE.blend OUT [--only a] [--px 2048]"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

src, out = sys.argv[1:3]
opt = lambda k, d: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else d
px = int(opt("--px", "2048"))

# joints as they lie in the scans, in the scan's own metres (x left, y up, z forward), left side; the right is its mirror
JOINTS = [
    {"hips": (0, .885, 0), "spine": (0, .985, .0), "chest": (0, 1.11, -.010), "neck": (0, 1.385, -.012), "head": (0, 1.478, .010), "top": (0, 1.68, .02),
     CLAV: (.022, 1.355, .0), UARM: (.170, 1.345, -.012), FARM: (.294, 1.085, -.010), HAND: (.376, .868, .072), FING: (.405, .782, .112), TIP: (.418, .742, .122), "end": (.428, .690, .118), THUMB: (.372, .838, .100),
     THIGH: (.092, .880, 0), SHIN: (.139, .475, -.012), FOOT: (.171, .080, -.052), TOE: (.198, .020, .062), "toes": (.215, .015, .125)},
    {"hips": (0, .865, 0), "spine": (0, .955, .005), "chest": (0, 1.075, -.002), "neck": (0, 1.340, -.002), "head": (0, 1.435, .015), "top": (0, 1.64, .02),
     CLAV: (.020, 1.315, .005), UARM: (.148, 1.305, -.010), FARM: (.248, 1.050, -.030), HAND: (.338, .858, .022), FING: (.372, .768, .062), TIP: (.390, .728, .072), "end": (.408, .680, .085), THUMB: (.335, .820, .048),
     THIGH: (.086, .860, 0), SHIN: (.107, .462, -.010), FOOT: (.124, .080, -.040), TOE: (.140, .020, .070), "toes": (.150, .015, .135)}]
EYE = [(.0326, 1.5737, .1218), (.0329, 1.5344, .1216)]
SCALE = [1.6465 / 1.5737, 1.6465 / 1.5344]

def chain(build, side):
    """(bone, from joint, to joint) in the scan, and which way it lies in the game."""
    j = JOINTS[build]; s = 1 if side == L else -1
    g = lambda k: np.array(j[k]) * [s, 1, 1]
    r = rest(build); b, o = arm(build, s)
    q = lambda k: r[side + k]
    end = b @ np.array([-.006 * s, -.705, .0]) + o
    return [(side + CLAV, g(CLAV), g(UARM), q(CLAV), q(UARM)), (side + UARM, g(UARM), g(FARM), q(UARM), q(FARM)), (side + FARM, g(FARM), g(HAND), q(FARM), q(HAND)),
        (side + HAND, g(HAND), g(FING), q(HAND), q(FING)), (side + FING, g(FING), g(TIP), q(FING), q(TIP)), (side + TIP, g(TIP), g("end"), q(TIP), end),
        (side + THUMB, g(THUMB), g(THUMB) + (g(FING) - g(HAND)) * .6 + [0, 0, .035], None, None),
        (side + THIGH, g(THIGH), g(SHIN), q(THIGH), q(SHIN)), (side + SHIN, g(SHIN), g(FOOT), q(SHIN), q(FOOT)), (side + FOOT, g(FOOT), g(TOE), q(FOOT), q(TOE)), (side + TOE, g(TOE), g("toes"), q(TOE), q(TOE) + [.004 * s, -.004, .065])]

def bones(build):
    j = JOINTS[build]; r = rest(build); a = lambda k: np.array(j[k], float)
    mid = [(HIPS, a("hips"), a("spine"), r[HIPS], r[SPINE]), (SPINE, a("spine"), a("chest"), r[SPINE], r[CHEST]), (CHEST, a("chest"), a("neck"), r[CHEST], r[NECK]), (NECK, a("neck"), a("head"), r[NECK], r[HEAD])]
    k = SCALE[build]
    eye = np.array(EYE[build]); head = np.array([0, 1.6465 - eye[1] * k, r[HEAD][2] - a("head")[2] * k])  # the head only grows: a face must stay itself
    mid.append((HEAD, a("head"), a("top"), a("head") * k + head, a("top") * k + head))
    return mid + chain(build, L) + chain(build, R)

def turn(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); c = a @ b
    m = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]); return np.eye(3) + m + m @ m / (1 + c)

def carry(build):
    """For each bone: the affine map that takes it from the scan to the game."""
    k = SCALE[build]; got = {}
    for b, f0, t0, f1, t1 in bones(build):
        if f1 is None: continue
        d0, d1 = t0 - f0, t1 - f1; m = turn(d0, d1) * k
        u = d1 / np.linalg.norm(d1); long_ = np.linalg.norm(d1) / (np.linalg.norm(d0) * k)  # longer or shorter only along itself
        m = (np.eye(3) + np.outer(u, u) * (long_ - 1)) @ m
        if b in (HIPS, SPINE, CHEST, NECK): m = np.diag([k, 1, k]) @ np.diag([1, (t1 - f1)[1] / (t0 - f0)[1], 1])
        got[b] = (m, f1 - m @ f0)
    for side in (L, R): got[side + THUMB] = got[side + HAND]
    return got

def rig_weights(o, build):
    """Blender's bone heat: how much each point belongs to each bone, by how warmth would spread through the flesh."""
    ad = bpy.data.armatures.new("rig"); a = bpy.data.objects.new("rig", ad); bpy.context.scene.collection.objects.link(a); only(a)
    bpy.ops.object.mode_set(mode='EDIT')
    for b, f0, t0, _, _ in bones(build):
        e = ad.edit_bones.new("b%d" % b); e.head, e.tail = to_blender(np.array([f0]))[0], to_blender(np.array([t0]))[0]
    bpy.ops.object.mode_set(mode='OBJECT')
    only(o, a); bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    n = len(o.data.vertices); w = np.zeros((n, COUNT))
    ids = {g.index: int(g.name[1:]) for g in o.vertex_groups}
    for v in o.data.vertices:
        for g in v.groups: w[v.index, ids[g.group]] = g.weight
    o.parent = None; o.modifiers.clear(); bpy.data.objects.remove(a)
    return w

def settle(w, me, rounds=3):
    """Eases the weights along the skin, so bends are round, and keeps the four that matter."""
    e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
    deg = np.bincount(e.reshape(-1), minlength=len(w))[:, None]
    for _ in range(rounds):
        s = np.zeros_like(w); np.add.at(s, e[:, 0], w[e[:, 1]]); np.add.at(s, e[:, 1], w[e[:, 0]]); w = w * .5 + s / np.maximum(deg, 1) * .5
    top = np.argsort(-w, 1)[:, :4]; t = np.take_along_axis(w, top, 1); t /= np.maximum(t.sum(1, keepdims=True), 1e-9)
    return top, t

def level(o, k):
    for m in o.modifiers:
        if m.type == 'MULTIRES': m.levels = k; m.render_levels = k
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    n = bpy.data.objects.new("%s_%d" % (o.name, k), me); bpy.context.scene.collection.objects.link(n)
    me.materials.clear(); me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); return n

def pack(o, build):
    """All the skin in one square, with twice the room for the face as for the rest."""
    me = o.data; only(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
    n = len(me.loops); uv = np.empty(n * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    v = to_game(coords(me)); vi = ints(me.loops, "vertex_index", n)
    big = np.ones(n); big[v[vi, 1] > JOINTS[build]["head"][1] - .045] = 2.1
    hand = np.abs(v[vi, 0]) > JOINTS[build][HAND][0] + .012; big[hand] = 1.35
    # by island, not by corner
    par = np.arange(n); f = lambda i: i
    ls = ints(me.polygons, "loop_start", len(me.polygons)); lt = ints(me.polygons, "loop_total", len(me.polygons))
    key = {}
    def find(i):
        while par[i] != i: par[i] = par[par[i]]; i = par[i]
        return i
    ku = np.round(uv * 1e5).astype(np.int64)
    for s, t in zip(ls, lt):
        for c in range(s, s + t):
            k = (vi[c], ku[c, 0], ku[c, 1]); r = key.setdefault(k, c); a, b = find(r), find(s)
            if a != b: par[a] = b
            a, b = find(c), find(s)
            if a != b: par[a] = b
    root = np.array([find(i) for i in range(n)])
    for r in np.unique(root):
        m = root == r; uv[m] = uv[m].mean(0) + (uv[m] - uv[m].mean(0)) * np.median(big[m])
    me.uv_layers.active.data.foreach_set("uv", uv.reshape(-1))
    only(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=.004); bpy.ops.object.mode_set(mode='OBJECT')

def bake(hi, lo, kind, size, samples, name):
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = samples; sc.cycles.use_denoising = False; sc.cycles.device = 'CPU'
    sc.render.threads_mode = 'FIXED'; sc.render.threads = int(opt("--threads", "2"))
    im = bpy.data.images.new(name, size, size, alpha=False, float_buffer=kind == 'NORMAL', is_data=True)
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; nt.nodes.active = t
    lo.data.materials.clear(); lo.data.materials.append(m)
    only(hi, lo); b = sc.render.bake; b.use_selected_to_active = True; b.cage_extrusion = .002; b.max_ray_distance = .006; b.margin = 12 * size // 2048; b.margin_type = 'EXTEND'; b.normal_space = 'TANGENT'
    bpy.ops.object.bake(type=kind)
    a = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(a); return a.reshape(size, size, 4)[::-1, :, :3]

def loop_uv(me):
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); return uv.reshape(-1, 2)

def same_net(lo, ref):
    """Both scans wear the same net of points, numbered differently. Finds, by where they lie on the skin map, which
    point of `lo` is which of `ref`, and gives lo's places in ref's order."""
    from mathutils.kdtree import KDTree
    n = len(ref["uv"]); rq = ref["uv"].reshape(-1, 4, 2).astype(float); t = KDTree(n // 4)
    for i, u in enumerate(rq.mean(1)): t.insert((u[0], u[1], 0), i)
    t.balance()
    uq = loop_uv(lo.data).reshape(-1, 4, 2).astype(float); vq = ints(lo.data.loops, "vertex_index", n).reshape(-1, 4); rf = ref["faces"]
    side = lambda q: {(int(f[k]), int(f[(k + 1) % 4])): (i, k) for i, f in enumerate(q) for k in range(4)}
    mine_, theirs = side(vq), side(rf); to = np.full(len(lo.data.vertices), -1); seen = np.zeros(len(vq), bool); seeds = 0
    for s0 in range(len(vq)):  # one face found by its place on the map, and the rest by walking from neighbour to neighbour
        if seen[s0]: continue
        c = uq[s0].mean(0); far, i, k = min(((np.abs(np.roll(rq[i], -k, 0) - uq[s0]).sum(), i, k) for _, i, _ in t.find_n((c[0], c[1], 0), 4) for k in range(4)))
        if far > 2e-4: continue
        seeds += 1; seen[s0] = True; todo = [(s0, i, k)]
        while todo:
            f, g, k = todo.pop()
            for c in range(4): to[vq[f, c]] = rf[g, (c + k) % 4]
            for c in range(4):
                a, b = int(vq[f, c]), int(vq[f, (c + 1) % 4]); x = mine_.get((b, a)); y = theirs.get((int(to[b]), int(to[a])))
                if x and y and not seen[x[0]]: seen[x[0]] = True; todo.append((x[0], y[0], (y[1] - x[1]) % 4))
    vi = vq.reshape(-1); far = seeds
    faces = set(map(tuple, np.sort(ref["faces"], 1))); mine = np.sort(to[vi.reshape(-1, 4)], 1)
    miss = sum(1 for q in map(tuple, mine) if q not in faces)
    print("matched: seeds", far, "points", len(np.unique(to)), "of", len(to), "faces that differ", miss, flush=True)
    assert miss == 0
    v = np.empty((len(to), 3)); v[to] = coords(lo.data); return v

def main():
    bpy.ops.wm.open_mainfile(filepath=src, use_scripts=False, load_ui=False)
    sc = bpy.data.scenes.new("work"); bpy.context.window.scene = sc
    if sc.world is None: sc.world = bpy.data.worlds.new("w")
    ref = None; his = None
    for build in range(2):
        tag = "ab"[build]
        o = bpy.data.objects["GEO-body_%s_realistic" % ["male", "female"][build]]; o.location = (0, 0, 0); sc.collection.objects.link(o); o.hide_viewport = o.hide_render = False; o.hide_set(False)
        lo, hi = level(o, 1), level(o, 3); sc.collection.objects.unlink(o)
        print(tag, "low", len(lo.data.vertices), "high", len(hi.data.vertices), flush=True)
        if build == 0:
            ref = {"uv": loop_uv(lo.data), "faces": ints(lo.data.loops, "vertex_index", len(lo.data.loops)).reshape(-1, 4)}
            pack(lo, build)
            w = rig_weights(lo, build); print("points no bone reached:", (w.sum(1) < .01).sum()); ref["ids"], ref["w"] = settle(w, lo.data)
            his = lo.data.copy()
        else:
            v = same_net(lo, ref); bpy.data.objects.remove(lo)
            me = his; me.vertices.foreach_set("co", v.astype(np.float32).reshape(-1)); me.update()
            lo = bpy.data.objects.new("lo_b", me); sc.collection.objects.link(lo)
        if tag in opt("--only", "ab"):
            v0 = to_game(coords(lo.data))
            nm = bake(hi, lo, 'NORMAL', px, 1, "n"); ao = bake(hi, lo, 'AO', px // 2, int(opt("--ao", "24")), "ao")[:, :, 0]
            print(tag, "baked", flush=True)
            k = carry(build); v1 = np.zeros_like(v0); ids, ws = ref["ids"], ref["w"]
            M = np.stack([k[b][0] if b in k else np.eye(3) for b in range(COUNT)]); T = np.stack([k[b][1] if b in k else np.zeros(3) for b in range(COUNT)])
            for q in range(4): v1 += ws[:, q:q + 1] * (np.einsum('nij,nj->ni', M[ids[:, q]], v0) + T[ids[:, q]])
            eye = (np.array(EYE[build]) @ k[HEAD][0].T) + k[HEAD][1]
            np.savez_compressed(os.path.join(out, "body_%s.npz" % tag), v=v1, ids=ids, w=ws, faces=ref["faces"], uv=loop_uv(lo.data), eye=eye, eye_r=.012 * SCALE[build],
                n=nm.astype(np.float16), ao=ao.astype(np.float16))
            print(tag, "box", v1.min(0), v1.max(0), "eye", eye)
        bpy.data.objects.remove(hi); sc.collection.objects.unlink(lo)

main()
