class_name Meshes
## All models are built in code: soft low-poly shapes with painted vertex colours.

static var _cache := {}
static var _mats := {}
static var _paint: NoiseTexture2D

static func paint() -> NoiseTexture2D:
	if _paint == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_octaves = 4
		n.seed = 5
		_paint = NoiseTexture2D.new()
		_paint.width = 512
		_paint.height = 512
		_paint.seamless = true
		_paint.generate_mipmaps = true
		_paint.noise = n
	return _paint

## opts: paint_amount, paint_scale, local_space, rim, glow, sway, tint
static func toon(name: String, opts := {}) -> ShaderMaterial:
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/toon.gdshader")
		m.set_shader_parameter("paint", paint())
		for k: String in opts:
			m.set_shader_parameter(k, opts[k])
		_mats[name] = m
	return _mats[name]

static func plain() -> ShaderMaterial: return toon("plain")
static func glowing() -> ShaderMaterial: return toon("glow", {"glow": 2.2, "rim": 0.0})
static func masonry() -> ShaderMaterial: return toon("masonry", {"course": Vector2(1.5, 0.8), "paint_amount": 0.26, "paint_scale": 0.16, "local_space": true, "rim": 0.2})
static func carved() -> ShaderMaterial: return toon("carved", {"paint_amount": 0.26, "paint_scale": 0.3, "local_space": true, "rim": 0.25})
static func timber() -> ShaderMaterial: return toon("timber", {"course": Vector2(0, 0.38), "paint_amount": 0.3, "paint_scale": 0.3, "local_space": true, "rim": 0.2})
static func leafy() -> ShaderMaterial: return toon("leafy", {"paint_amount": 0.5, "paint_scale": 0.09, "local_space": true, "rim": 0.55, "sway": 0.14})

# ---------------------------------------------------------------- primitives

static func blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, rough := 0.12, detail := 2, seed_ := 0, flat := false) -> void:
	var key := "ico%d" % detail
	if not _cache.has(key):
		_cache[key] = _ico(detail)
	var ico: Array = _cache[key]
	var vs: PackedVector3Array = ico[0]
	var out := PackedVector3Array()
	for v in vs:
		var k := 1.0 + rough * (sin(v.x * 5.1 + seed_) + sin(v.y * 4.3 + seed_ * 1.7) + sin(v.z * 5.7 + seed_ * 2.3)) * 0.6
		out.append(c + v * r * k)
	var idx: PackedInt32Array = ico[1]
	for t in range(0, idx.size(), 3):
		var fn := Vector3.ZERO
		if flat:
			fn = -(out[idx[t + 1]] - out[idx[t]]).cross(out[idx[t + 2]] - out[idx[t]]).normalized()
		for j in 3:
			var i := idx[t + j]
			var sh := 0.80 + 0.26 * (vs[i].y * 0.5 + 0.5)
			st.set_color(Color(col.r * sh, col.g * sh, col.b * sh))
			st.set_normal(fn if flat else (vs[i] / r).normalized())
			st.add_vertex(out[i])

static func _ico(detail: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := PackedVector3Array([Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in v.size():
		v[i] = v[i].normalized()
	# wound clockwise from outside, as Godot expects
	var f := PackedInt32Array([0, 5, 11, 0, 1, 5, 0, 7, 1, 0, 10, 7, 0, 11, 10, 1, 9, 5, 5, 4, 11, 11, 2, 10, 10, 6, 7, 7, 8, 1, 3, 4, 9, 3, 2, 4, 3, 6, 2, 3, 8, 6, 3, 9, 8, 4, 5, 9, 2, 11, 4, 6, 10, 2, 8, 7, 6, 9, 1, 8])
	for d in detail:
		var nf := PackedInt32Array()
		var mid := {}
		for i in range(0, f.size(), 3):
			var m := []
			for j in 3:
				var a := f[i + j]
				var b := f[i + (j + 1) % 3]
				var k := Vector2i(mini(a, b), maxi(a, b))
				if not mid.has(k):
					mid[k] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m.append(mid[k])
			nf.append_array([f[i], m[0], m[2], f[i + 1], m[1], m[0], f[i + 2], m[2], m[1], m[0], m[1], m[2]])
		f = nf
	return [v, f]

static func rod(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 8, cap := true) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var bot := Color(col.r * 0.84, col.g * 0.84, col.b * 0.84)
	for i in sides:
		var n0 := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
		var n1 := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
		var q := [[a + n0 * ra, n0, bot], [b + n0 * rb, n0, col], [b + n1 * rb, n1, col], [a + n0 * ra, n0, bot], [b + n1 * rb, n1, col], [a + n1 * ra, n1, bot]]
		for k in [0, 2, 1, 3, 5, 4]:
			st.set_color(q[k][2]); st.set_normal(q[k][1]); st.add_vertex(q[k][0])
		if cap:
			for k: Vector3 in [b, b + n1 * rb, b + n0 * rb]:
				st.set_color(col); st.set_normal(y); st.add_vertex(k)
			for k: Vector3 in [a, a + n0 * ra, a + n1 * ra]:
				st.set_color(bot); st.set_normal(-y); st.add_vertex(k)

static func box(st: SurfaceTool, t: Transform3D, s: Vector3, col: Color) -> void:
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := n.cross(u)
			var wn := (t.basis * n).normalized()
			var c: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				c.append(t * ((n + u * k.x + v * k.y) * s * 0.5))
			for i in [0, 2, 1, 0, 3, 2]:
				st.set_color(col); st.set_normal(wn); st.add_vertex(c[i])

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func finish(st: SurfaceTool, mat: Material) -> ArrayMesh:
	st.index()
	st.set_material(mat)
	return st.commit()

static func boxes(list: Array, mat: Material) -> ArrayMesh:
	var st := begin()
	for b: Array in list:  # [pos, size, color, yaw?, tilt?]
		var bs := Basis(Vector3.UP, b[3] if b.size() > 3 else 0.0) * Basis(Vector3.RIGHT, b[4] if b.size() > 4 else 0.0)
		box(st, Transform3D(bs, b[0]), b[1], b[2])
	return finish(st, mat)

# ---------------------------------------------------------------- plants and rocks

static func node_mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := begin()
	var bark := Color(0.43, 0.32, 0.24)
	var mat := plain()
	match kind:
		"oak", "maple":
			var g := Color(0.36, 0.58, 0.24) if kind == "oak" else Color(0.86, 0.47, 0.18)
			var g2 := Color(0.46, 0.67, 0.28) if kind == "oak" else Color(0.93, 0.61, 0.22)
			rod(st, Vector3(0, -0.5, 0), Vector3(0.1, 3.6, 0), 0.42, 0.24, bark, 8, false)
			rod(st, Vector3(0.05, 2.4, 0), Vector3(1.4, 4.2, 0.4), 0.17, 0.09, bark, 6, false)
			rod(st, Vector3(0.05, 2.8, 0), Vector3(-1.2, 4.4, -0.6), 0.16, 0.09, bark, 6, false)
			var i := 0
			for b: Array in [[Vector3(0, 5.6, 0), 2.1], [Vector3(1.6, 4.7, 0.5), 1.45], [Vector3(-1.5, 4.9, -0.6), 1.5], [Vector3(0.3, 4.6, -1.5), 1.35], [Vector3(-0.3, 4.7, 1.5), 1.4], [Vector3(0.7, 6.6, 0.5), 1.3]]:
				i += 1
				blob(st, b[0], Vector3(1, 0.78, 1) * b[1], g if i % 2 else g2, 0.13, 2, i)
			mat = leafy()
		"pine":
			rod(st, Vector3(0, -0.5, 0), Vector3(0, 7, 0), 0.3, 0.08, bark, 7, false)
			for i in 5:
				var y := 1.8 + i * 1.35
				var r := 2.1 - i * 0.36
				var col := Color(0.20, 0.42, 0.29).lerp(Color(0.36, 0.56, 0.38), i / 5.0)
				rod(st, Vector3(0, y, 0), Vector3(0, y + 2.3, 0), r, 0.05, col, 9)
			mat = leafy()
		"cactus":
			var g := Color(0.42, 0.62, 0.36)
			rod(st, Vector3(0, -0.4, 0), Vector3(0, 3.0, 0), 0.36, 0.32, g, 9)
			blob(st, Vector3(0, 3.0, 0), Vector3.ONE * 0.33, g, 0.02, 1)
			for s: float in [-1.0, 1.0]:
				var y := 1.5 + s * 0.3
				rod(st, Vector3(0, y, 0), Vector3(0.85 * s, y + 0.1, 0), 0.2, 0.2, g, 7)
				rod(st, Vector3(0.85 * s, y, 0), Vector3(0.9 * s, y + 1.1, 0), 0.21, 0.18, g, 7)
				blob(st, Vector3(0.9 * s, y + 1.15, 0), Vector3.ONE * 0.18, Color(0.95, 0.5, 0.6), 0.02, 1)
		"rock", "ore":
			var c := Color(0.60, 0.58, 0.55) if kind == "rock" else Color(0.44, 0.43, 0.47)
			blob(st, Vector3(0, 0.45, 0), Vector3(1.25, 0.95, 1.05), c, 0.2, 1, 3, true)
			blob(st, Vector3(0.9, 0.2, 0.5), Vector3(0.6, 0.5, 0.6), c, 0.2, 1, 8, true)
			if kind == "ore":
				for i in 7:
					var a := i * 2.4
					var p := Vector3(cos(a) * 0.95, 0.5 + 0.55 * sin(i * 1.9), sin(a) * 0.85)
					blob(st, p, Vector3.ONE * 0.2, Color(0.93, 0.56, 0.30), 0.3, 0, i, true)
			mat = toon("rock", {"paint_amount": 0.35, "paint_scale": 0.3, "local_space": true})
		"berry":
			blob(st, Vector3(0, 0.45, 0), Vector3(0.8, 0.6, 0.8), Color(0.33, 0.53, 0.25), 0.16, 2, 2)
			for i in 11:
				var a := i * 2.4
				blob(st, Vector3(cos(a) * 0.68, 0.42 + 0.32 * sin(i * 1.7), sin(a) * 0.68), Vector3.ONE * 0.1, Color(1.0, 0.72, 0.2), 0, 1)
		"mushroom":
			for m: Array in [[Vector3.ZERO, 1.0], [Vector3(0.35, 0, 0.2), 0.65], [Vector3(-0.2, 0, 0.35), 0.5]]:
				rod(st, m[0], m[0] + Vector3(0, 0.35, 0) * m[1], 0.09 * m[1], 0.07 * m[1], Color(0.95, 0.9, 0.8), 6)
				blob(st, m[0] + Vector3(0, 0.36, 0) * m[1], Vector3(0.28, 0.17, 0.28) * m[1], Color(0.35, 0.66, 0.60), 0.03, 1)
		"flax":
			for i in 9:
				var a := i * 2.4
				var p := Vector3(cos(a), 0, sin(a)) * 0.08 * (i % 4 + 1)
				var top := p * 1.7 + Vector3(0, 0.6 + 0.07 * (i % 4), 0)
				rod(st, p, top, 0.02, 0.012, Color(0.50, 0.66, 0.30), 4)
				blob(st, top, Vector3.ONE * 0.075, Color(0.50, 0.66, 1.0), 0, 0)
	_cache[kind] = finish(st, mat)
	return _cache[kind]

static func grass_tuft() -> ArrayMesh:
	if _cache.has("grass"):
		return _cache.grass
	var st := begin()
	for b in 4:
		var a := b * 1.7
		var side := Vector3(cos(a), 0, sin(a))
		var o := Vector3(cos(a * 2.3), 0, sin(a * 2.3)) * 0.13
		var h := 0.5 + 0.13 * (b % 3)
		var lean := Vector3(-side.z, 0, side.x) * 0.12
		var w := 0.042
		var pts := [o - side * w, o + side * w, o - side * w * 0.8 + lean * 0.4 + Vector3(0, h * 0.55, 0), o + side * w * 0.8 + lean * 0.4 + Vector3(0, h * 0.55, 0), o + lean + Vector3(0, h, 0)]
		for i in [0, 1, 2, 1, 3, 2, 2, 3, 4]:
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(0, pts[i].y / 0.76))
			st.set_normal(Vector3.UP)
			st.add_vertex(pts[i])
	var m := ShaderMaterial.new()
	m.shader = preload("res://client/shaders/grass.gdshader")
	_cache["grass"] = finish(st, m)
	return _cache.grass

# ---------------------------------------------------------------- built things

const WOOD := Color(0.62, 0.44, 0.28)
const WOOD2 := Color(0.52, 0.36, 0.23)
const STONE := Color(0.66, 0.64, 0.60)
const STONE2 := Color(0.56, 0.55, 0.53)

## Boxes of a player-built piece: [pos, size, color, yaw?, tilt?]. Also used as its collider.
static func struct_boxes(t: String, mat := 0) -> Array:
	var a := STONE if mat else WOOD
	var b := STONE2 if mat else WOOD2
	match t:
		"foundation": return [[Vector3(0, -0.1, 0), Vector3(4, 0.2, 4), a], [Vector3(0, -1.8, 0), Vector3(3.9, 3.2, 3.9), b]]
		"floor": return [[Vector3(0, -0.08, 0), Vector3(4, 0.16, 4), a], [Vector3(-1, -0.2, 0), Vector3(0.18, 0.14, 4), b], [Vector3(1, -0.2, 0), Vector3(0.18, 0.14, 4), b]]
		"wall": return [[Vector3(0, 1.5, 0), Vector3(4, 3, 0.18), a], [Vector3(-1.9, 1.5, 0), Vector3(0.22, 3, 0.3), b], [Vector3(1.9, 1.5, 0), Vector3(0.22, 3, 0.3), b], [Vector3(0, 2.88, 0), Vector3(4, 0.2, 0.3), b]]
		"doorway": return [[Vector3(-1.35, 1.5, 0), Vector3(1.3, 3, 0.18), a], [Vector3(1.35, 1.5, 0), Vector3(1.3, 3, 0.18), a], [Vector3(0, 2.7, 0), Vector3(1.4, 0.6, 0.18), a], [Vector3(-0.7, 1.2, 0), Vector3(0.14, 2.4, 0.3), b], [Vector3(0.7, 1.2, 0), Vector3(0.14, 2.4, 0.3), b]]
		"window": return [[Vector3(0, 0.5, 0), Vector3(4, 1, 0.18), a], [Vector3(0, 2.6, 0), Vector3(4, 0.8, 0.18), a], [Vector3(-1.4, 1.6, 0), Vector3(1.2, 1.2, 0.18), a], [Vector3(1.4, 1.6, 0), Vector3(1.2, 1.2, 0.18), a], [Vector3(0, 1.0, 0), Vector3(1.8, 0.12, 0.36), b]]
		"stairs":
			var out := []
			for i in 8:
				out.append([Vector3(0, 0.1875 + i * 0.375, -1.75 + i * 0.5), Vector3(2.4, 0.375, 0.52), a if i % 2 else b])
			return out
		"roof": return [[Vector3(0, 0.75, -1.0), Vector3(4.3, 0.16, 2.75), Color(0.50, 0.40, 0.26) if not mat else Color(0.38, 0.46, 0.55), 0.0, -0.62], [Vector3(0, 0.75, 1.0), Vector3(4.3, 0.16, 2.75), Color(0.55, 0.44, 0.28) if not mat else Color(0.42, 0.50, 0.58), 0.0, 0.62], [Vector3(0, 1.58, 0), Vector3(4.4, 0.2, 0.3), b]]
		"campfire": return [[Vector3(0, 0.12, 0), Vector3(1.1, 0.18, 0.18), WOOD2, 0.4], [Vector3(0, 0.2, 0), Vector3(1.1, 0.18, 0.18), WOOD, 1.6], [Vector3(0.55, 0.1, 0), Vector3(0.3, 0.25, 0.3), STONE], [Vector3(-0.55, 0.1, 0), Vector3(0.3, 0.25, 0.3), STONE2], [Vector3(0, 0.1, 0.55), Vector3(0.3, 0.25, 0.3), STONE2], [Vector3(0, 0.1, -0.55), Vector3(0.3, 0.25, 0.3), STONE]]
		"workbench": return [[Vector3(0, 0.95, 0), Vector3(2.0, 0.14, 0.95), WOOD], [Vector3(-0.85, 0.45, 0), Vector3(0.16, 0.9, 0.8), WOOD2], [Vector3(0.85, 0.45, 0), Vector3(0.16, 0.9, 0.8), WOOD2], [Vector3(0.4, 1.1, 0), Vector3(0.5, 0.14, 0.12), STONE, 0.5], [Vector3(0, 1.4, -0.42), Vector3(2.0, 0.9, 0.08), WOOD2]]
		"furnace": return [[Vector3(0, 0.6, 0), Vector3(1.4, 1.2, 1.4), STONE2], [Vector3(0, 1.5, 0), Vector3(1.0, 0.7, 1.0), STONE], [Vector3(0, 2.1, 0), Vector3(0.5, 0.7, 0.5), STONE2]]
		"chest": return [[Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.7), WOOD], [Vector3(0, 0.68, 0), Vector3(1.16, 0.2, 0.76), WOOD2], [Vector3(0, 0.55, 0.37), Vector3(0.18, 0.24, 0.06), Color(0.9, 0.74, 0.35)]]
		"bed": return [[Vector3(0, 0.1, 0), Vector3(1.0, 0.18, 2.0), Color(0.36, 0.52, 0.60)], [Vector3(0, 0.24, -0.75), Vector3(0.8, 0.16, 0.4), Color(0.92, 0.88, 0.78)]]
		"totem": return [[Vector3(0, 1.3, 0), Vector3(0.5, 2.6, 0.5), WOOD2], [Vector3(0, 2.3, 0.1), Vector3(0.8, 0.7, 0.6), WOOD], [Vector3(0, 2.8, 0), Vector3(1.4, 0.2, 0.3), Color(0.85, 0.36, 0.28)], [Vector3(0, 0.15, 0), Vector3(1.1, 0.3, 1.1), STONE2]]
		"pack": return [[Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.45), Color(0.66, 0.46, 0.28)], [Vector3(0, 0.62, 0), Vector3(0.66, 0.16, 0.5), Color(0.80, 0.36, 0.28)]]
	return [[Vector3(0, 0.5, 0), Vector3.ONE, WOOD]]

static func struct_mesh(t: String, mat := 0) -> ArrayMesh:
	var k := "%s/%d" % [t, mat]
	if not _cache.has(k):
		_cache[k] = boxes(struct_boxes(t, mat), masonry() if mat or t == "furnace" else timber())
	return _cache[k]

static func item_mesh(item: String) -> ArrayMesh:
	var k := "item/" + item
	if _cache.has(k):
		return _cache[k]
	var st := begin()
	var metal := Color(0.82, 0.86, 0.90) if item.begins_with("iron") else Color(0.55, 0.54, 0.52)
	var id := Transform3D.IDENTITY
	match item:
		"axe", "iron_axe":
			rod(st, Vector3(0, -0.2, 0), Vector3(0, 0.65, 0), 0.03, 0.03, WOOD, 6)
			box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0.12)), Vector3(0.05, 0.22, 0.26), metal)
		"pick", "iron_pick":
			rod(st, Vector3(0, -0.2, 0), Vector3(0, 0.65, 0), 0.03, 0.03, WOOD, 6)
			rod(st, Vector3(0, 0.6, 0), Vector3(0, 0.48, 0.36), 0.05, 0.01, metal, 5)
			rod(st, Vector3(0, 0.6, 0), Vector3(0, 0.48, -0.36), 0.05, 0.01, metal, 5)
		"sword", "iron_sword", "ancient_blade":
			if item == "ancient_blade": metal = Color(0.45, 0.92, 1.0)
			rod(st, Vector3(0, -0.16, 0), Vector3(0, 0.1, 0), 0.03, 0.03, WOOD2, 6)
			box(st, id.translated(Vector3(0, 0.11, 0)), Vector3(0.06, 0.05, 0.26), Color(0.8, 0.65, 0.3))
			box(st, id.translated(Vector3(0, 0.55, 0)), Vector3(0.025, 0.85, 0.09), metal)
		"torch":
			rod(st, Vector3(0, -0.2, 0), Vector3(0, 0.5, 0), 0.03, 0.04, WOOD2, 6)
			blob(st, Vector3(0, 0.6, 0), Vector3(0.09, 0.16, 0.09), Color(1.0, 0.65, 0.25), 0.1, 1)
		_:
			return null
	_cache[k] = finish(st, glowing() if item in ["ancient_blade"] else plain())
	return _cache[k]
