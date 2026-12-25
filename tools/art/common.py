"""Shared by everything in tools/art. Blender (pip install bpy) does the sculpting; pack.gd turns what comes out
into meshes the game loads. Space here is the game's: x to a person's left, y up, z the way they face."""
import json, math, os, sys
import numpy as np
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))

# the skeleton, exactly as client/rig.gd has it
HIPS, SPINE, CHEST, NECK, HEAD = range(5)
CLAV, UARM, FARM, HAND, FING, TIP, THUMB, THIGH, SHIN, FOOT, TOE = range(11)
L, R = 5, 16
ARM_OUT = math.radians(40)
COUNT = 32

def shoulder(build): return np.array([.172 if build == 0 else .150, 1.398 if build == 0 else 1.392, -.012])

def arm(build, s):
    c, n = math.cos(ARM_OUT * s), math.sin(ARM_OUT * s)
    o = shoulder(build) * [s, 1, 1]
    return np.array([[c, -n, 0], [n, c, 0], [0, 0, 1]]), o

def rest(build):
    """Where every joint of the game's skeleton is, at rest."""
    out = {HIPS: (0, .93, 0), SPINE: (0, 1.03, -.005), CHEST: (0, 1.17, -.012), NECK: (0, 1.445, -.020), HEAD: (0, 1.545, -.008)}
    for side, s in ((L, 1), (R, -1)):
        out[side + CLAV] = (.022 * s, 1.415, -.010)
        b, o = arm(build, s)
        for k, p in ((UARM, (0, 0, 0)), (FARM, (0, -.27, 0)), (HAND, (0, -.515, 0)), (FING, (0, -.608, 0)), (TIP, (-.004 * s, -.645, 0)), (THUMB, (0, -.540, .026))): out[side + k] = b @ np.array(p) + o
        out[side + THIGH] = (.088 * s, .910, 0); out[side + SHIN] = (.088 * s, .5, 0); out[side + FOOT] = (.088 * s, .085, 0); out[side + TOE] = (.094 * s, .022, .1)
    return {k: np.array(v, float) for k, v in out.items()}

def to_game(v): return np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
def to_blender(v): return np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)

def coords(me):
    v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v); return v.reshape(-1, 3).astype(float)

def ints(coll, key, n):
    a = np.empty(n, np.int32); coll.foreach_get(key, a); return a

def new_mesh(name, v, faces):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(p) for p in v], [], [tuple(int(i) for i in f) for f in faces]); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o

def only(*obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]

def smooth01(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def corners(me, uv_name=None):
    """Splits a mesh into what a graphics card wants: one vertex per place where position, normal or uv differ.
    Gives the corner's vertex, normal, tangent (with its sign), uv, and triangles."""
    me.calc_loop_triangles()
    n = len(me.loops)
    vi = ints(me.loops, "vertex_index", n)
    uv = np.zeros((n, 2), np.float32)
    if me.uv_layers:
        layer = me.uv_layers[uv_name] if uv_name else me.uv_layers.active
        flat = np.empty(n * 2, np.float32); layer.data.foreach_get("uv", flat); uv = flat.reshape(-1, 2)
        me.calc_tangents(uvmap=layer.name)
    nr = np.empty(n * 3, np.float32); me.loops.foreach_get("normal", nr); nr = nr.reshape(-1, 3)
    tg = np.zeros((n, 4), np.float32); tg[:, 0] = 1; tg[:, 3] = 1
    if me.uv_layers:
        t = np.empty(n * 3, np.float32); me.loops.foreach_get("tangent", t); tg[:, :3] = t.reshape(-1, 3)
        s = np.empty(n, np.float32); me.loops.foreach_get("bitangent_sign", s); tg[:, 3] = s
    tri = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("loops", tri)
    key = np.concatenate([vi[:, None], np.round(uv * 16384).astype(np.int64), np.round(tg[:, 3:]).astype(np.int64), np.round(nr * 64).astype(np.int64)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return vi[first], nr[first], tg[first], uv[first], back.reshape(-1)[tri]

def write(path, name, arrays, meta=None):
    """name.json says what is where in name.bin."""
    os.makedirs(path, exist_ok=True)
    head = {"arrays": {}, **(meta or {})}; at = 0
    with open(os.path.join(path, name + ".bin"), "wb") as f:
        for k, a in arrays.items():
            a = np.ascontiguousarray(a, np.int32 if np.issubdtype(np.asarray(a).dtype, np.integer) else np.float32)
            head["arrays"][k] = [at, a.nbytes, "i" if a.dtype == np.int32 else "f", list(a.shape)]; f.write(a.tobytes()); at += a.nbytes
    json.dump(head, open(os.path.join(path, name + ".json"), "w"))
