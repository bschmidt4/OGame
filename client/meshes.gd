class_name Meshes
## Shared modelling tools, buildings and items. Everything is built in code; trees, rocks
## and undergrowth live in Foliage.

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
static func masonry() -> ShaderMaterial: return toon("masonry", {"moss": 0.8, "weather": 0.85, "course": Vector2(1.5, 0.8), "paint_amount": 0.34, "paint_scale": 0.16, "local_space": true, "rim": 0.2})
static func carved() -> ShaderMaterial: return toon("carved", {"paint_amount": 0.26, "paint_scale": 0.3, "local_space": true, "rim": 0.25})
static func timber() -> ShaderMaterial: return toon("timber", {"course": Vector2(0, 0.38), "paint_amount": 0.3, "paint_scale": 0.3, "local_space": true, "rim": 0.2})

# ---------------------------------------------------------------- primitives

static func blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, rough := 0.12, detail := 2, seed_ := 0, flat := false) -> void:
	var ball := ico(detail)
	var vs: PackedVector3Array = ball[0]
	var out := PackedVector3Array()
	for v in vs:
		var k := 1.0 + rough * (sin(v.x * 5.1 + seed_) + sin(v.y * 4.3 + seed_ * 1.7) + sin(v.z * 5.7 + seed_ * 2.3)) * 0.6
		out.append(c + v * r * k)
	var idx: PackedInt32Array = ball[1]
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

static func ico(detail: int) -> Array:
	var key := "ico%d" % detail
	if not _cache.has(key):
		_cache[key] = _ico(detail)
	return _cache[key]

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

## A convex polygon given counter-clockwise, extruded about z = 0. Returns its corners.
static func hull(st: SurfaceTool, t: Transform3D, poly: Array, depth: float, col: Color) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var n := poly.size()
	for z: float in [depth * 0.5, -depth * 0.5]:
		for p: Vector2 in poly:
			pts.append(Vector3(p.x, p.y, z))
	var tri := func(a: int, b: int, c: int) -> void:
		var nm: Vector3 = (t.basis * (pts[c] - pts[a]).cross(pts[b] - pts[a])).normalized()
		for i: int in [a, b, c]:
			st.set_color(col); st.set_normal(nm); st.add_vertex(t * pts[i])
	for i in range(1, n - 1):
		tri.call(0, i + 1, i)
		tri.call(n, n + i, n + i + 1)
	for i in n:
		var j := (i + 1) % n
		tri.call(i, j, n + j)
		tri.call(i, n + j, n + i)
	return pts

## An n-sided pillar standing on its origin, narrowing to `top` of its width (0 for a spire).
static func prism(st: SurfaceTool, t: Transform3D, s: Vector3, n: int, top: float, col: Color) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n:
		var a := TAU * i / n
		var a2 := TAU * (i + 1) / n
		var p := Vector3(cos(a) * s.x * 0.5, 0, sin(a) * s.z * 0.5)
		var q := Vector3(cos(a2) * s.x * 0.5, 0, sin(a2) * s.z * 0.5)
		var up := Vector3(0, s.y, 0)
		var p1 := p * top + up
		var q1 := q * top + up
		pts.append_array([p, p1])
		var tris := [[p, q, p1]] if top <= 0.0 else [[p, q1, p1], [p, q, q1], [up, p1, q1]]
		for f: Array in tris:
			var nm: Vector3 = (t.basis * (f[2] - f[0]).cross(f[1] - f[0])).normalized()
			for v: Vector3 in f:
				st.set_color(col); st.set_normal(nm); st.add_vertex(t * v)
	return pts

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static var keep := false  ## remember the shapes of meshes, for ray tracing to use without asking the card
static func finish(st: SurfaceTool, mat: Material) -> ArrayMesh:
	st.index()
	st.set_material(mat)
	var m := st.commit()
	if keep and m: m.set_meta("arrays", [st.commit_to_arrays()])
	return m

static func boxes(list: Array, mat: Material) -> ArrayMesh:
	var st := begin()
	for b: Array in list:  # [pos, size, color, yaw?, tilt?]
		var bs := Basis(Vector3.UP, b[3] if b.size() > 3 else 0.0) * Basis(Vector3.RIGHT, b[4] if b.size() > 4 else 0.0)
		box(st, Transform3D(bs, b[0]), b[1], b[2])
	return finish(st, mat)

# ---------------------------------------------------------------- plants and rocks

## A cactus limb along `pts`: pleated, dark down in the folds, with a tuft of spines every hand's breadth up each rib.
static func _column(st: SurfaceTool, pts: Array, radii: Array, ribs: int) -> void:
	var rings := []
	var x := Vector3.RIGHT
	for k in pts.size():
		var y: Vector3 = ((pts[mini(k + 1, pts.size() - 1)] as Vector3) - pts[maxi(k - 1, 0)]).normalized()
		x = (Vector3.BACK.cross(y)).normalized()
		var z := x.cross(y)
		var ring := []
		for i in ribs * 4 + 1:
			var a := i * TAU / (ribs * 4)
			var fold: float = [1.0, 0.93, 0.76, 0.93][i % 4]
			var out := x * cos(a) + z * sin(a)
			var lean: Vector3 = (x * -sin(a) + z * cos(a)) * [0.0, 0.8, 0.0, -0.8][i % 4]
			ring.append([pts[k] + out * radii[k] * fold, (out + lean + y * (0.8 if k > pts.size() - 3 else 0.0)).normalized(), Color(0.33, 0.44, 0.27).lerp(Color(0.52, 0.60, 0.38), smoothstep(0.76, 1.0, fold)), out])
		rings.append(ring)
	for k in rings.size() - 1:
		for i in ribs * 4:
			for q: Array in [rings[k][i], rings[k + 1][i + 1], rings[k + 1][i], rings[k][i], rings[k][i + 1], rings[k + 1][i + 1]]:
				st.set_color(q[2]); st.set_normal(q[1]); st.add_vertex(q[0])
		var n := maxi(1, int((pts[k] as Vector3).distance_to(pts[k + 1]) / 0.11))
		for i in range(0, ribs * 4, 4):
			for t in n:
				var p: Vector3 = (rings[k][i][0] as Vector3).lerp(rings[k + 1][i][0], (t + 0.5) / n)
				var out: Vector3 = rings[k][i][3]
				for s in 3:
					var d := (out + Vector3(sin(s * 2.1 + i), cos(s * 2.1 + i + t), sin(s * 2.1 + t)) * 0.75).normalized()
					var w: Vector3 = d.cross(Vector3.UP).normalized() * 0.0035
					for q: Vector3 in [p - w, p + d * 0.055, p + w, p - w, p + w, p + d * 0.055]:
						st.set_color(Color(0.90, 0.84, 0.66)); st.set_normal(out); st.add_vertex(q)

static func node_mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := begin()
	var mat := plain()
	match kind:
		"cactus":
			_column(st, [Vector3(0, -0.4, 0), Vector3(0, 0.5, 0), Vector3(0.01, 1.6, 0), Vector3(0.03, 2.6, 0.01), Vector3(0.03, 3.0, 0.01), Vector3(0.03, 3.18, 0.01), Vector3(0.03, 3.25, 0.01)], [0.27, 0.31, 0.35, 0.32, 0.26, 0.14, 0.01], 13)
			_column(st, [Vector3(0.18, 1.18, 0), Vector3(0.50, 1.20, 0.02), Vector3(0.72, 1.32, 0.03), Vector3(0.80, 1.58, 0.03), Vector3(0.82, 2.15, 0.03), Vector3(0.81, 2.52, 0.03), Vector3(0.81, 2.66, 0.03), Vector3(0.81, 2.71, 0.03)], [0.13, 0.15, 0.17, 0.18, 0.19, 0.16, 0.09, 0.01], 9)
			_column(st, [Vector3(-0.16, 1.62, 0.02), Vector3(-0.44, 1.66, 0.08), Vector3(-0.60, 1.80, 0.11), Vector3(-0.65, 2.05, 0.12), Vector3(-0.66, 2.34, 0.12), Vector3(-0.66, 2.46, 0.12), Vector3(-0.66, 2.50, 0.12)], [0.11, 0.13, 0.145, 0.155, 0.13, 0.07, 0.01], 8)
			for i in 9:  # white flowers open round the crown
				var a := i * 2.4
				var c := Vector3(0.03, 3.14, 0.01) if i < 5 else Vector3(0.81, 2.63, 0.03)
				var r := 0.15 if i < 5 else 0.09
				rod(st, c + Vector3(cos(a), 0, sin(a)) * r, c + Vector3(cos(a) * 1.35, 0.6, sin(a) * 1.35) * r, 0.018, 0.045, Color(0.93, 0.90, 0.78), 6)
			mat = toon("cactus", {"rim": 0.12, "paint_amount": 0.45, "paint_scale": 0.5, "local_space": true})
		"mushroom":
			for m: Array in [[Vector3.ZERO, 1.0], [Vector3(0.35, 0, 0.2), 0.65], [Vector3(-0.2, 0, 0.35), 0.5]]:
				rod(st, m[0], m[0] + Vector3(0, 0.35, 0) * m[1], 0.09 * m[1], 0.07 * m[1], Color(0.95, 0.9, 0.8), 6)
				blob(st, m[0] + Vector3(0, 0.36, 0) * m[1], Vector3(0.28, 0.17, 0.28) * m[1], Color(0.35, 0.66, 0.60), 0.03, 1)
		"bitterroot":  # a fat purple root heaving out of the mud, with a ruff of leaves
			blob(st, Vector3(0, 0.12, 0), Vector3(0.20, 0.24, 0.20), Color(0.46, 0.20, 0.42), 0.05, 2)
			blob(st, Vector3(0.05, 0.34, 0), Vector3(0.09, 0.10, 0.09), Color(0.62, 0.34, 0.50), 0.03, 1)
			for i in 9:
				var a := i * 2.4
				var d := Vector3(cos(a), 0, sin(a))
				var l := 0.42 + 0.10 * (i % 3)
				var p := [Vector3(0, 0.36, 0), d * l * 0.5 + Vector3(0, 0.62, 0), d * l + Vector3(0, 0.44 + 0.06 * (i % 3), 0)]
				var side := Vector3(-d.z, 0, d.x) * 0.10
				for t: Array in [[p[0], p[1] - side, p[1] + side], [p[1] - side, p[2], p[1] + side]]:
					for q: Vector3 in [t[0], t[2], t[1], t[0], t[1], t[2]]:
						st.set_color(Color(0.20, 0.42, 0.24).lerp(Color(0.56, 0.66, 0.30), clampf(q.length() - 0.3, 0, 1))); st.set_normal((d * 0.4 + Vector3.UP).normalized()); st.add_vertex(q)
			for i in 3:
				rod(st, Vector3(0, 0.36, 0), Vector3(cos(i * 2.1) * 0.10, 0.78, sin(i * 2.1) * 0.10), 0.014, 0.010, Color(0.50, 0.62, 0.30), 5)
				blob(st, Vector3(cos(i * 2.1) * 0.10, 0.80, sin(i * 2.1) * 0.10), Vector3.ONE * 0.055, Color(1.0, 0.62, 0.20), 0.0, 1)
		"flax":
			for i in 9:
				var a := i * 2.4
				var p := Vector3(cos(a), 0, sin(a)) * 0.08 * (i % 4 + 1)
				var top := p * 1.7 + Vector3(0, 0.6 + 0.07 * (i % 4), 0)
				rod(st, p, top, 0.02, 0.012, Color(0.50, 0.66, 0.30), 4)
				blob(st, top, Vector3.ONE * 0.075, Color(0.50, 0.66, 1.0), 0, 0)
	_cache[kind] = finish(st, mat)
	return _cache[kind]

# ---------------------------------------------------------------- built things

const WOOD := Color(0.62, 0.44, 0.28)
const WOOD2 := Color(0.52, 0.36, 0.23)

## The solid boxes of a player-built piece: [pos, size, yaw?, tilt?]. Pieces makes what is seen of it.
## What is left of somebody: a skull, a cage of ribs half sunk in the earth, and long bones scattered round it.
static func bones(v: int) -> ArrayMesh:
	var key := "bones%d" % v
	if _cache.has(key): return _cache[key]
	var st := begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = v * 71 + 5
	var tan_ := func() -> Color: return Color(0.80, 0.74, 0.60) * rng.randf_range(0.80, 1.0)
	var head := Vector3(rng.randf_range(-0.2, 0.2), 0.10, -0.55)
	var c: Color = tan_.call()
	blob(st, head, Vector3(0.082, 0.085, 0.105), c, 0.02, 3)
	blob(st, head + Vector3(0, -0.045, 0.075), Vector3(0.055, 0.045, 0.050), c * 0.95, 0.03, 2)  # the face
	for s: float in [-1.0, 1.0]:
		blob(st, head + Vector3(0.032 * s, -0.012, 0.094), Vector3(0.021, 0.019, 0.022), Color(0.07, 0.05, 0.04), 0.0, 2)
	blob(st, head + Vector3(0, -0.040, 0.121), Vector3(0.009, 0.013, 0.008), Color(0.09, 0.06, 0.05), 0.0, 1)
	if v != 1:  # lying on its back: the spine in the grass, ribs standing out of it
		for i in 9: blob(st, Vector3(0.01 * sin(i), 0.02, -0.34 + i * 0.075), Vector3(0.022, 0.024, 0.030), tan_.call(), 0.05, 1)
		for i in 8:
			var r := 0.145 - 0.010 * absf(i - 4.0)
			for s: float in [-1.0, 1.0]:
				if rng.randf() < 0.18: continue
				var from := Vector3(0, 0.02, -0.32 + i * 0.052)
				var gone := rng.randi_range(5, 7)
				for k in gone:
					var a := (k + 1) * 0.40
					var to := Vector3(s * r * sin(a), 0.02 + r * 0.78 * (1.0 - cos(a)), from.z + 0.006)
					rod(st, from, to, 0.0085, 0.0080, c, 5, false)
					from = to
		blob(st, Vector3(0, 0.035, 0.36), Vector3(0.12, 0.05, 0.06), tan_.call(), 0.25, 2)
	for i in 7:  # the long bones, knobbed at both ends
		var a := rng.randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.30, 0.85) + Vector3(0, 0.022, 0)
		var d := Vector3(cos(a * 3.0), rng.randf_range(-0.04, 0.08), sin(a * 3.0)) * rng.randf_range(0.11, 0.20)
		var col: Color = tan_.call()
		rod(st, at - d, at + d, 0.013, 0.012, col, 6)
		for s: float in [-1.0, 1.0]:
			for q: float in [-1.0, 1.0]: blob(st, at + d * s + d.cross(Vector3.UP).normalized() * 0.012 * q, Vector3.ONE * 0.019, col, 0.05, 1)
	_cache[key] = finish(st, toon("bone_old", {"paint_amount": 0.7, "paint_scale": 1.4, "local_space": true, "rim": 0.2, "moss": 0.35, "moss_at": 0.62}))
	return _cache[key]

static func struct_boxes(t: String) -> Array:
	match t:
		"foundation": return [[Vector3(0, -0.1, 0), Vector3(4, 0.2, 4)], [Vector3(0, -1.8, 0), Vector3(3.9, 3.2, 3.9)]]
		"floor": return [[Vector3(0, -0.08, 0), Vector3(4, 0.16, 4)], [Vector3(-1, -0.2, 0), Vector3(0.18, 0.14, 4)], [Vector3(1, -0.2, 0), Vector3(0.18, 0.14, 4)]]
		"wall": return [[Vector3(0, 1.5, 0), Vector3(4, 3, 0.18)], [Vector3(-1.9, 1.5, 0), Vector3(0.22, 3, 0.3)], [Vector3(1.9, 1.5, 0), Vector3(0.22, 3, 0.3)], [Vector3(0, 2.88, 0), Vector3(4, 0.2, 0.3)]]
		"doorway": return [[Vector3(-1.35, 1.5, 0), Vector3(1.3, 3, 0.18)], [Vector3(1.35, 1.5, 0), Vector3(1.3, 3, 0.18)], [Vector3(0, 2.7, 0), Vector3(1.4, 0.6, 0.18)], [Vector3(-0.7, 1.2, 0), Vector3(0.14, 2.4, 0.3)], [Vector3(0.7, 1.2, 0), Vector3(0.14, 2.4, 0.3)]]
		"window": return [[Vector3(0, 0.5, 0), Vector3(4, 1, 0.18)], [Vector3(0, 2.6, 0), Vector3(4, 0.8, 0.18)], [Vector3(-1.4, 1.6, 0), Vector3(1.2, 1.2, 0.18)], [Vector3(1.4, 1.6, 0), Vector3(1.2, 1.2, 0.18)], [Vector3(0, 1.0, 0), Vector3(1.8, 0.12, 0.36)]]
		"roof": return [[Vector3(0, 0.75, -1.0), Vector3(4.3, 0.16, 2.75), 0.0, -0.62], [Vector3(0, 0.75, 1.0), Vector3(4.3, 0.16, 2.75), 0.0, 0.62], [Vector3(0, 1.58, 0), Vector3(4.4, 0.2, 0.3)]]
		"door": return [[Vector3(0, 1.19, 0), Vector3(1.36, 2.36, 0.12)]]
		"keg": return [[Vector3(0, 0.42, 0), Vector3(0.6, 0.84, 0.6)]]
		"workbench": return [[Vector3(0, 0.95, 0), Vector3(2.0, 0.14, 0.95)], [Vector3(-0.85, 0.45, 0), Vector3(0.16, 0.9, 0.8)], [Vector3(0.85, 0.45, 0), Vector3(0.16, 0.9, 0.8)], [Vector3(0.4, 1.1, 0), Vector3(0.5, 0.14, 0.12), 0.5], [Vector3(0, 1.4, -0.42), Vector3(2.0, 0.9, 0.08)]]
		"furnace": return [[Vector3(0, 0.6, 0), Vector3(1.4, 1.2, 1.4)], [Vector3(0, 1.5, 0), Vector3(1.0, 0.7, 1.0)], [Vector3(0, 2.1, 0), Vector3(0.5, 0.7, 0.5)]]
		"chest": return [[Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.7)], [Vector3(0, 0.68, 0), Vector3(1.16, 0.2, 0.76)], [Vector3(0, 0.55, 0.37), Vector3(0.18, 0.24, 0.06)]]
		"totem": return [[Vector3(0, 1.3, 0), Vector3(0.5, 2.6, 0.5)], [Vector3(0, 2.3, 0.1), Vector3(0.8, 0.7, 0.6)], [Vector3(0, 2.8, 0), Vector3(1.4, 0.2, 0.3)], [Vector3(0, 0.15, 0), Vector3(1.1, 0.3, 1.1)]]
	return []  # stairs are a ramp; nobody trips over a fire, a bed or a pack

static func struct_mesh(t: String, mat := 0, look := 0, fits := 0) -> ArrayMesh:
	var k := struct_key(t, mat, look, fits)
	if not _cache.has(k): _cache[k] = Pieces.mesh(t, mat, look, fits)
	return _cache[k]

static func struct_key(t: String, mat: int, look: int, fits: int) -> String:
	return "%s/%d/%d/%d" % [t, mat, look, fits]

## A worn wooden handle with a leather grip.
static func _haft(st: SurfaceTool, top: float) -> void:
	var at := [Vector3(0, -0.20, 0.006), Vector3(0, -0.06, -0.004), Vector3(0.002, 0.18, 0.003), Vector3(-0.001, 0.42, -0.002), Vector3(0, top - 0.06, 0)]
	var fat := [0.022, 0.0165, 0.0170, 0.0180, 0.0195]
	for i in 4:
		rod(st, at[i], at[i + 1], fat[i], fat[i + 1], WOOD if i % 2 else WOOD.darkened(0.06), 9)
	_lash(st, -0.08, 0.09, 0.0195, 8, Color(0.36, 0.22, 0.13))

## Cord wound round a handle.
static func _lash(st: SurfaceTool, y0: float, y1: float, r: float, turns: int, col := Color(0.72, 0.62, 0.42)) -> void:
	for i in turns:
		var a := lerpf(y0, y1, float(i) / turns)
		var b := lerpf(y0, y1, (i + 1.0) / turns)
		var m := (a + b) * 0.5
		rod(st, Vector3(0, a, 0), Vector3(0, m, 0.002), r * 0.86, r * 1.04, col.darkened(0.10 * (i % 2)), 10, false)
		rod(st, Vector3(0, m, 0.002), Vector3(0, b, 0), r * 1.04, r * 0.86, col.darkened(0.10 * (i % 2)), 10, false)

## A ground blade: an outline thickest along its middle, with a bright bevel out to a sharp edge.
static func _blade(st: SurfaceTool, t: Transform3D, poly: Array, thick: float, inner: float, col: Color, edge: Color) -> void:
	var mid := Vector2.ZERO
	for p: Vector2 in poly: mid += p / poly.size()
	var n := poly.size()
	var tri := func(a: Vector3, b: Vector3, c: Vector3, s: float, cl: Color) -> void:
		var nm := (t.basis * (b - a).cross(c - a)).normalized() * s
		if nm.dot(t.basis.z) * s < 0.0: nm = -nm
		var flip: bool = (t.basis * (b - a).cross(c - a)).dot(nm) > 0.0
		for v: Vector3 in ([a, c, b] if flip else [a, b, c]):
			st.set_color(cl); st.set_normal(nm); st.add_vertex(t * v)
	for s: float in [1.0, -1.0]:
		for i in n:
			var p: Vector2 = poly[i]
			var q: Vector2 = poly[(i + 1) % n]
			var pi_ := Vector2(p.x * inner, p.y * lerpf(inner, 1.0, 0.6)) if absf(p.y) > absf(p.x) * 2.0 else p.lerp(mid, 1.0 - inner)
			var qi := Vector2(q.x * inner, q.y * lerpf(inner, 1.0, 0.6)) if absf(q.y) > absf(q.x) * 2.0 else q.lerp(mid, 1.0 - inner)
			var zi := thick * 0.40 * s
			var a := Vector3(p.x, p.y, 0); var b := Vector3(q.x, q.y, 0)
			var c := Vector3(qi.x, qi.y, zi); var d := Vector3(pi_.x, pi_.y, zi)
			tri.call(a, b, c, s, edge); tri.call(a, c, d, s, edge)
			tri.call(d, c, Vector3(mid.x, mid.y, thick * 0.5 * s), s, col.darkened(0.05 * (i % 3)))

## Flames as layered teardrops, hottest inside.
static func _flame(st: SurfaceTool) -> void:
	for f: Array in [[Vector3(0, 0.55, 0), 0.052, 0.20, Color(1.0, 0.45, 0.10)], [Vector3(0.028, 0.53, 0.018), 0.032, 0.13, Color(1.0, 0.55, 0.14)], [Vector3(-0.026, 0.53, -0.020), 0.030, 0.15, Color(1.0, 0.50, 0.12)], [Vector3(0, 0.525, 0.030), 0.030, 0.11, Color(1.0, 0.86, 0.42)]]:
		var c: Vector3 = f[0]
		var r: float = f[1]
		var fat := [0.35, 0.86, 1.0, 0.80, 0.48, 0.20, 0.0]
		for i in 6:
			var y0: float = c.y - r + f[2] * i / 6.0
			var y1: float = c.y - r + f[2] * (i + 1) / 6.0
			var lean := func(y: float) -> Vector3: return Vector3(c.x + sin(y * 24.0 + c.z * 90.0) * 0.010, y, c.z)
			rod(st, lean.call(y0), lean.call(y1), r * fat[i], r * fat[i + 1], (f[3] as Color).lerp(Color(1.0, 0.80, 0.36), 0.5 - i / 12.0), 8, false)

static func item_mesh(item: String) -> ArrayMesh:
	var k := "item/" + item
	if _cache.has(k):
		return _cache[k]
	var st := begin()
	var iron := item.begins_with("iron")
	var steel := Color(0.70, 0.73, 0.77) if iron else Color(0.46, 0.46, 0.47)
	var edge := Color(0.90, 0.93, 0.96) if iron else Color(0.66, 0.66, 0.65)
	var side := Basis(Vector3.UP, -PI / 2)  # drawn in x,y with the edge towards +x, which becomes +z
	match item:
		"axe", "iron_axe":
			_haft(st, 0.70)
			if iron:
				_blade(st, Transform3D(side, Vector3(0, 0.56, 0)), [Vector2(-0.055, 0.032), Vector2(0.035, 0.034), Vector2(0.105, 0.075), Vector2(0.165, 0.110), Vector2(0.188, 0.045), Vector2(0.190, -0.030), Vector2(0.172, -0.115), Vector2(0.100, -0.062), Vector2(0.035, -0.036), Vector2(-0.055, -0.030)], 0.040, 0.72, steel, edge)
			else:
				_blade(st, Transform3D(side, Vector3(0, 0.56, 0)), [Vector2(-0.085, 0.020), Vector2(-0.030, 0.046), Vector2(0.070, 0.054), Vector2(0.140, 0.070), Vector2(0.168, 0.020), Vector2(0.162, -0.044), Vector2(0.120, -0.074), Vector2(0.040, -0.048), Vector2(-0.040, -0.040), Vector2(-0.080, -0.022)], 0.058, 0.62, steel, edge)
				_lash(st, 0.50, 0.62, 0.030, 5)
		"pick", "iron_pick":
			_haft(st, 0.70)
			var bend := [Vector3(0, 0.455, 0.285), Vector3(0, 0.520, 0.185), Vector3(0, 0.560, 0.080), Vector3(0, 0.570, 0.0), Vector3(0, 0.560, -0.080), Vector3(0, 0.520, -0.170), Vector3(0, 0.475, -0.235)]
			var fat := [0.003, 0.016, 0.026, 0.032, 0.026, 0.018, 0.006]
			for i in bend.size() - 1:
				rod(st, bend[i], bend[i + 1], fat[i], fat[i + 1], steel if i in [1, 2, 3, 4] else edge, 6, false)
			if not iron:
				_lash(st, 0.51, 0.63, 0.030, 5)
		"sword", "iron_sword", "ancient_blade":
			var old := item == "ancient_blade"
			var brass := Color(0.72, 0.52, 0.24)
			rod(st, Vector3(0, -0.105, 0), Vector3(0, 0.085, 0), 0.0155, 0.0170, Color(0.30, 0.17, 0.10), 8)
			_lash(st, -0.095, 0.075, 0.0175, 9, Color(0.40, 0.25, 0.15))
			if item == "sword":  # knapped stone, bound to a stick
				_blade(st, Transform3D(side, Vector3(0, 0.36, 0)), [Vector2(-0.030, -0.27), Vector2(0.030, -0.27), Vector2(0.050, -0.17), Vector2(0.041, -0.09), Vector2(0.052, 0.0), Vector2(0.040, 0.09), Vector2(0.043, 0.17), Vector2(0.004, 0.30), Vector2(-0.036, 0.18), Vector2(-0.044, 0.08), Vector2(-0.038, -0.02), Vector2(-0.050, -0.12)], 0.030, 0.40, Color(0.30, 0.31, 0.34), Color(0.52, 0.54, 0.57))
				_lash(st, 0.075, 0.150, 0.034, 5)
			else:
				blob(st, Vector3(0, -0.125, 0), Vector3(0.026, 0.026, 0.026), brass, 0.0, 2)
				for s: float in [1.0, -1.0]:
					rod(st, Vector3(0, 0.098, 0), Vector3(0, 0.104, s * 0.075), 0.019, 0.012, brass, 8)
					rod(st, Vector3(0, 0.104, s * 0.075), Vector3(0, 0.128, s * 0.108), 0.012, 0.014, brass, 8)
				var body := Color(0.45, 0.92, 1.0) if old else steel
				var lip := Color(0.80, 1.0, 1.0) if old else edge
				_blade(st, Transform3D(side, Vector3(0, 0.50, 0)), [Vector2(-0.034, -0.39), Vector2(0.034, -0.39), Vector2(0.031, -0.10), Vector2(0.036, 0.18), Vector2(0.027, 0.34), Vector2(0.0, 0.43), Vector2(-0.027, 0.34), Vector2(-0.036, 0.18), Vector2(-0.031, -0.10)], 0.014, 0.34, body, lip)
		"rod":  # a springy cane with rings for the line
			var at := [Vector3(0, -0.24, 0), Vector3(0, 0.10, 0), Vector3(0, 0.62, 0.012), Vector3(0, 1.14, 0.05), Vector3(0, 1.60, 0.13), Vector3(0, 1.92, 0.24)]
			var fat := [0.017, 0.0165, 0.0125, 0.0090, 0.0060, 0.0030]
			for i in 5:
				rod(st, at[i], at[i + 1], fat[i], fat[i + 1], Color(0.62, 0.52, 0.26) if i % 2 else Color(0.56, 0.45, 0.22), 7)
				if i > 0: rod(st, at[i] + Vector3(0, -0.010, 0), at[i] + Vector3(0, 0.012, 0), fat[i] * 1.5, fat[i] * 1.5, Color(0.36, 0.24, 0.14), 7)
			_lash(st, -0.14, 0.09, 0.0195, 12)
		"fang_spear":
			rod(st, Vector3(0, -0.62, 0), Vector3(0.004, 0.30, 0), 0.0165, 0.0185, WOOD, 8)
			rod(st, Vector3(0.004, 0.30, 0), Vector3(0, 0.98, 0), 0.0185, 0.0150, WOOD2, 8)
			_blade(st, Transform3D(side, Vector3(0, 1.10, 0)), [Vector2(-0.030, -0.14), Vector2(0.028, -0.14), Vector2(0.050, -0.03), Vector2(0.044, 0.08), Vector2(0.016, 0.24), Vector2(-0.006, 0.28), Vector2(-0.030, 0.10), Vector2(-0.038, -0.03)], 0.040, 0.45, Color(0.86, 0.80, 0.62), Color(0.97, 0.93, 0.80))
			for s: float in [1.0, -1.0]:
				rod(st, Vector3(0, 0.93, 0.012 * s), Vector3(0, 1.00, 0.088 * s), 0.016, 0.002, Color(0.84, 0.76, 0.56), 6)
			_lash(st, 0.86, 1.00, 0.026, 7, Color(0.70, 0.42, 0.16))
		"sun_blade":  # broad, two-edged, with a sun for a guard
			rod(st, Vector3(0, -0.20, 0), Vector3(0, 0.10, 0), 0.0165, 0.0185, Color(0.24, 0.14, 0.10), 8)
			_lash(st, -0.19, 0.09, 0.0190, 13, Color(0.42, 0.20, 0.14))
			blob(st, Vector3(0, -0.225, 0), Vector3(0.030, 0.030, 0.030), Color(1.0, 0.62, 0.22), 0.0, 2)
			for i in 12:
				var a := TAU * i / 12.0
				rod(st, Vector3(0, 0.150 + cos(a) * 0.050, sin(a) * 0.050), Vector3(0, 0.150 + cos(a) * (0.105 if i % 2 else 0.135), sin(a) * (0.105 if i % 2 else 0.150)), 0.013, 0.003, Color(0.86, 0.64, 0.28), 6)
			blob(st, Vector3(0, 0.150, 0), Vector3(0.026, 0.062, 0.062), Color(0.80, 0.58, 0.25), 0.0, 2)
			_blade(st, Transform3D(side, Vector3(0, 0.72, 0)), [Vector2(-0.046, -0.52), Vector2(0.046, -0.52), Vector2(0.058, -0.30), Vector2(0.050, 0.05), Vector2(0.060, 0.38), Vector2(0.0, 0.62), Vector2(-0.060, 0.38), Vector2(-0.050, 0.05), Vector2(-0.058, -0.30)], 0.020, 0.5, Color(0.40, 0.36, 0.33), Color(0.92, 0.80, 0.58))
			for i in 5: rod(st, Vector3(0, 0.30 + i * 0.17, 0), Vector3(0, 0.40 + i * 0.17, 0), 0.0155, 0.0155, Color(1.0, 0.55, 0.18), 6)
		"rime_glaive":
			rod(st, Vector3(0, -0.70, 0), Vector3(0, 0.62, 0), 0.0170, 0.0185, Color(0.30, 0.32, 0.38), 8)
			_lash(st, -0.16, 0.12, 0.0205, 11, Color(0.55, 0.60, 0.66))
			_lash(st, 0.50, 0.64, 0.026, 6, Color(0.62, 0.66, 0.70))
			_blade(st, Transform3D(side, Vector3(0, 0.90, 0)), [Vector2(-0.035, -0.28), Vector2(0.040, -0.28), Vector2(0.105, -0.12), Vector2(0.118, 0.10), Vector2(0.080, 0.32), Vector2(-0.020, 0.52), Vector2(0.012, 0.26), Vector2(0.004, 0.05), Vector2(-0.040, -0.10)], 0.020, 0.5, Color(0.62, 0.84, 0.95), Color(0.90, 0.98, 1.0))
			rod(st, Vector3(0, 0.62, -0.02), Vector3(0, 0.70, -0.16), 0.018, 0.002, Color(0.72, 0.90, 0.98), 6)
			rod(st, Vector3(0, -0.70, 0), Vector3(0, -0.84, 0), 0.020, 0.002, Color(0.72, 0.90, 0.98), 6)
		"torch":
			rod(st, Vector3(0, -0.20, 0), Vector3(0.004, 0.16, 0.0), 0.014, 0.019, WOOD2, 7)
			rod(st, Vector3(0.004, 0.16, 0.0), Vector3(0, 0.46, 0.0), 0.019, 0.024, WOOD2, 7)
			_lash(st, 0.36, 0.50, 0.036, 6, Color(0.44, 0.36, 0.25))
		_:
			return null
	var mesh := finish(st, glowing() if item == "ancient_blade" else plain())
	if item == "torch":
		var fire := begin()
		_flame(fire)
		fire.index()
		fire.set_material(glowing())
		fire.commit(mesh)
	_cache[k] = mesh
	return _cache[k]
