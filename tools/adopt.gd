extends SceneTree
## Fits premade models to this game: client/trees/ and client/rocks/ (README.md, "How it looks", names who made them).
## godot --headless --path . -s tools/adopt.gd -- --trees DIR_OF_STYLIZED_TREES_PACK --rocks DIR_OF_NATURE_MEGAKIT_GLTF

## Of each kind: the models, how much smaller they get, how much stouter (metres), the colours of leaves and wood.
const TREES := {
	"oak": [["STOak1", "STOak2", "STOak4"], 0.60, 0.17, Color(0.40, 0.585, 0.17), Color(0.50, 0.37, 0.27)],
	"maple": [["STOak3", "STOak2"], 0.56, 0.17, Color(0.93, 0.42, 0.08), Color(0.46, 0.37, 0.31)],
	"pine": [["STPine1", "STPine2", "STPine4"], 0.95, 0.12, Color(0.15, 0.37, 0.19), Color(0.44, 0.30, 0.22)],
	"cypress": [["STWillow1", "STWillow2", "STWillow3"], 0.70, 0.05, Color(0.42, 0.55, 0.20), Color(0.42, 0.34, 0.27)],
	"cherry": [["STSwiggly1", "STSwiggly2", "STSwiggly4"], 1.15, 0.05, Color(1.0, 0.60, 0.72), Color(0.38, 0.26, 0.25)]}

func _init() -> void:
	var a := Args.parse()
	if a.has("trees"):
		var from := Args.one(a, "trees", "")
		_leaf(from + "/Textures/STOakLeafTexture.png", "puff")
		_leaf(from + "/Textures/STPineLeafTexture.png", "fir")
		_leaf(from + "/Textures/STWillowLeafTexture.png", "willow")
		for kind: String in TREES:
			var k: Array = TREES[kind]
			for v: int in k[0].size(): _tree("%s/Models/%s.fbx" % [from, k[0][v]], kind + str(v), k[1], k[2], Color(0.95, 0.62, 0.12) if kind + str(v) == "maple1" else k[3], k[4])
	if a.has("rocks"):
		var from := Args.one(a, "rocks", "")
		DirAccess.make_dir_recursive_absolute("res://client/rocks")
		_paint(from + "/Rocks_Diffuse.png")
		_tree(from + "/Bush_Common.gltf", "shrub0", 0.95, 0.0, Color(0.36, 0.55, 0.17), Color.WHITE)
		_tree(from + "/Bush_Common.gltf", "berry0", 0.95, 0.0, Color(0.30, 0.50, 0.20), Color.WHITE)
		for v in 3: _rock(from + "/Rock_Medium_%d.gltf" % (v + 1), "stone%d" % v)
	quit()

func _open(path: String) -> Array:  # [mesh, where it stands] of everything in a file
	var fbx := path.ends_with("fbx")
	var d: GLTFDocument = FBXDocument.new() if fbx else GLTFDocument.new()
	var s: GLTFState = FBXState.new() if fbx else GLTFState.new()
	if d.append_from_file(path, s) != OK: push_error("cannot read " + path); return []
	var scene := d.generate_scene(s)
	var out := []
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var k: Node = mi
		while k is Node3D:
			t = k.transform * t
			k = k.get_parent()
		out.append([mi.mesh, t])
	scene.free()
	return out

func _tree(path: String, name: String, size: float, stout: float, green: Color, brown: Color) -> void:
	var mesh: Mesh = null
	var t := Transform3D.IDENTITY
	for e: Array in _open(path):
		mesh = e[0]; t = e[1]
	var wood := []
	var leaf := []
	for s in mesh.get_surface_count():
		if "Lea" in mesh.surface_get_material(s).resource_name: leaf = mesh.surface_get_arrays(s)
		else: wood = mesh.surface_get_arrays(s)
	var turn := t.basis.orthonormalized()
	var wv: PackedVector3Array = t * ((wood if wood else leaf)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var low := INF
	for p in wv: low = minf(low, p.y)
	var foot := Vector3.ZERO  # the middle of its trunk where it meets the ground
	var n := 0
	for p in wv:
		if p.y < low + 0.6: foot += p; n += 1
	foot = Vector3(foot.x / n, low + 0.3, foot.z / n)
	var near := Arbor.Buf.new()
	var wn: PackedVector3Array = wood[Mesh.ARRAY_NORMAL] if wood else PackedVector3Array()
	var wuv: PackedVector2Array = wood[Mesh.ARRAY_TEX_UV] if wood else PackedVector2Array()
	for i in wn.size():
		var p := (wv[i] - foot) * size
		var out := turn * wn[i]
		var side := Vector3(out.x, 0, out.z)
		p += side * stout * smoothstep(5.0, 1.0, p.y)  # as stout as what one bumps into (WorldView)
		p += side * 0.16 * smoothstep(0.9, -0.1, p.y)  # and wider still at the foot
		if p.y < 0.05: p.y = -0.7  # down into the slope it stands on
		near.put(p, out, Color(brown * lerpf(0.72, 1.0, smoothstep(-0.2, 1.4, p.y)), 1.0), wuv[i])
		var along := out.cross(Vector3.UP).normalized()
		near.t.append_array([along.x, along.y, along.z, -1.0])
	if wood: near.i = wood[Mesh.ARRAY_INDEX]
	# cards that share corners go together
	var lv: PackedVector3Array = t * (leaf[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var luv: PackedVector2Array = leaf[Mesh.ARRAY_TEX_UV]
	var li: PackedInt32Array = leaf[Mesh.ARRAY_INDEX]
	var cards := []
	var mid := Vector3.ZERO
	for i in lv.size(): lv[i] = (lv[i] - foot) * size
	var box := AABB(lv[0], Vector3.ZERO)
	for p in lv: box = box.expand(p)
	mid = box.get_center() - Vector3(0, box.size.y * 0.12, 0)
	var part := {}
	for i in range(0, li.size(), 6): cards.append(li.slice(i, i + 6))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var ranks := range(cards.size())
	for i in range(ranks.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var x: int = ranks[i]; ranks[i] = ranks[j]; ranks[j] = x
	var all: Array[ArrayMesh] = []
	for l in Foliage.STEPS.size() + 1:
		var share: float = Foliage.shown(Foliage.STEPS[l - 1] - Foliage.LATE) * 1.1 if l else 2.0
		var b := Arbor.Buf.new()
		for c in cards.size():
			var rank := float(ranks[c]) / cards.size()
			if rank >= share: continue
			var c0 := Vector3.ZERO
			for i: int in cards[c]: c0 += lv[i] / 6.0
			var seen := {}
			for i: int in cards[c]:
				if not seen.has(i):
					seen[i] = b.v.size()
					var out := ((c0 - mid) / box.size)  # 0 in the crown's middle, about 0.5 at its edge
					var deep := smoothstep(0.12, 0.46, out.length())
					var high := smoothstep(-0.35, 0.45, out.y)
					var tone := green * lerpf(0.62, 1.12, high * 0.65 + deep * 0.35) * (1.0 + 0.10 * sin(rank * 911.0))
					tone = tone.lerp(Color(tone.r * 1.22, tone.g * 1.06, tone.b * 0.8), high * 0.5)
					b.put(lv[i], ((lv[i] - mid) / box.size + Vector3(0, 0.08, 0)).normalized(), Color(tone, lerpf(0.55, 1.0, deep)), luv[i], lv[i] - c0, rank)
				b.i.append(seen[i])
		if name == "berry0" and l < 2:
			var hung := []
			for q: PackedInt32Array in cards:
				var c0 := Vector3.ZERO
				for i in q: c0 += lv[i] / 6.0
				var out := (c0 - mid) / box.size
				if out.length() < 0.30 or out.y < -0.2 or hung.any(func(h: Vector3) -> bool: return h.distance_to(c0) < 0.30): continue
				hung.append(c0)
				for k in 3: _berry(b, c0 + out.normalized() * 0.16 + Foliage._dir(k, 3) * 0.05)
		var m := ArrayMesh.new()
		if wood: near.into(m, false)
		b.into(m, true)
		all.append(m)
	all[0].set_meta("lods", all.slice(1))
	ResourceSaver.save(all[0], Foliage.GROWN + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print(name, " ", all[0].get_aabb(), " triangles ", all.map(func(m: ArrayMesh) -> int: return m.get_faces().size() / 3))

func _berry(b: Arbor.Buf, c: Vector3) -> void:
	for k in 8:
		var out := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
		var tri := [Vector3(out.x, 0, 0), Vector3(0, out.y, 0), Vector3(0, 0, out.z)]
		if out.x * out.y * out.z > 0.0: tri.reverse()
		for p: Vector3 in tri:
			b.i.append(b.v.size())
			b.put(c + p * 0.05, p, Color(0.90, 0.10, 0.12) * (1.0 if p.y >= 0.0 else 0.7), Vector2(-1, 0), Vector3.ZERO, 0.0)

## A picture of leaves whose far copies cover as much as the near one (as Sprig.levels does), and flat to the light.
func _leaf(path: String, name: String) -> void:
	var im := Image.load_from_file(path)
	im.convert(Image.FORMAT_RGBA8)
	var data := PackedByteArray()
	var want := -1.0
	while true:
		var d := im.get_data()
		var scale := 1.0
		var lo := 0.0
		var hi := 1.0
		if want < 0.0: want = _cover(d, 0.42)
		else:
			for k in 10:
				var cut := (lo + hi) * 0.5
				if _cover(d, cut) > want: lo = cut
				else: hi = cut
			scale = 0.42 / maxf(hi, 0.02)
		for i in range(0, d.size(), 4):
			var g := d[i] if d[i + 3] > 8 else 235
			d[i] = g; d[i + 1] = g; d[i + 2] = g
			d[i + 3] = mini(int(d[i + 3] * scale), 255)
		data.append_array(d)
		if im.get_width() == 1: break
		im.resize(im.get_width() / 2, im.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	var full := Image.load_from_file(path).get_width()
	var out := Image.create_from_data(full, full, true, Image.FORMAT_RGBA8, data)
	out.compress(Image.COMPRESS_BPTC)
	ResourceSaver.save(ImageTexture.create_from_image(out), "res://client/textures/leaf_%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	var flat_ := Image.create(4, 4, true, Image.FORMAT_RGB8)
	flat_.fill(Color(0.5, 0.5, 1.0))
	ResourceSaver.save(ImageTexture.create_from_image(flat_), "res://client/textures/leaf_%s_n.res" % name)

func _cover(d: PackedByteArray, cut: float) -> float:
	var n := 0
	for i in range(3, d.size(), 4): n += int(d[i] > cut * 255.0)
	return n * 4.0 / d.size()

## The painted edges and planes of the rocks, as lightness alone: their colour is the land's.
func _paint(path: String) -> void:
	var im := Image.load_from_file(path)
	im.convert(Image.FORMAT_RGB8)
	im.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_L8)
	var d := im.get_data()
	var count := PackedInt32Array()
	count.resize(256)
	for x in d: count[x] += 1
	var ends := [0, 255]  # all but the darkest and the palest fiftieth fill the whole range
	var n := 0
	while n < d.size() / 50: n += count[ends[0]]; ends[0] += 1
	n = 0
	while n < d.size() / 50: n += count[ends[1]]; ends[1] -= 1
	for i in d.size(): d[i] = clampi(int(255.0 * inverse_lerp(ends[0], ends[1], d[i])), 0, 255)
	im = Image.create_from_data(1024, 1024, false, Image.FORMAT_L8, d)
	im.generate_mipmaps()
	ResourceSaver.save(ImageTexture.create_from_image(im), "res://client/rocks/paint.res", ResourceSaver.FLAG_COMPRESS)

func _rock(path: String, name: String) -> void:
	var e: Array = _open(path)[0]
	var a: Array = e[0].surface_get_arrays(0)
	var b := []
	b.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]: b[k] = a[k]
	var c := PackedColorArray()
	c.resize(a[Mesh.ARRAY_VERTEX].size())
	c.fill(Color.WHITE)
	b[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
	ResourceSaver.save(m, "res://client/rocks/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	print(name, " ", m.get_aabb(), " triangles ", m.get_faces().size() / 3)
