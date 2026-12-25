class_name Foliage
## Trees, rocks and undergrowth, all drawn and modelled in code. Leaves are small cards with
## a painted cluster on each; the clusters are rasterised once at startup.

static var _tex := {}
static var _mats := {}
static var _cache := {}
static var _noise := {}

const VARIANTS := {"oak": 3, "maple": 2, "pine": 3, "rock": 2, "boulder": 3, "dome": 2, "palm": 2, "snag": 2, "cypress": 3, "cherry": 3, "bamboo": 3}
const FAR := ["oak", "maple", "pine", "boulder", "dome", "cactus", "palm", "snag", "glowcap", "cypress", "cherry", "bamboo"]  ## still drawn in the distance

static func variant(kind: String, rot: float) -> String:
	return "%s#%d" % [kind, int(rot * 1000.0) % int(VARIANTS.get(kind, 1))]

# ---------------------------------------------------------------- textures

static func noise_tex(name: String) -> NoiseTexture2D:
	if not _noise.has(name):
		var n := FastNoiseLite.new()  # chipped facets with cracks between them
		n.seed = 11
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n.cellular_jitter = 1.0
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 4
		n.fractal_gain = 0.52
		n.frequency = 0.014
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 34.0
		n.domain_warp_frequency = 0.012
		n.domain_warp_fractal_octaves = 3
		if name == "swell_n":  # rounded waves for water
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.domain_warp_enabled = false
			n.fractal_octaves = 3
		var t := NoiseTexture2D.new()
		t.width = 512
		t.height = 512
		t.seamless = true
		t.generate_mipmaps = true
		t.as_normal_map = name.ends_with("_n")
		t.bump_strength = 9.0
		t.noise = n
		_noise[name] = t
	return _noise[name]

const SIZE := 256

## Stamps one leaf into an RGBA buffer: from p, pointing along a, tapering at both ends.
static func _leaf(buf: PackedByteArray, p: Vector2, a: float, length: float, width: float, shade: float, col := Color.WHITE) -> void:
	var d := Vector2.from_angle(a)
	var s := Vector2(-d.y, d.x)
	var q := p + d * length
	var x0 := maxi(0, int(minf(p.x, q.x) - width)); var x1 := mini(SIZE - 1, int(maxf(p.x, q.x) + width))
	var y0 := maxi(0, int(minf(p.y, q.y) - width)); var y1 := mini(SIZE - 1, int(maxf(p.y, q.y) + width))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var r := Vector2(x, y) - p
			var u := r.dot(d) / length
			if u <= 0.0 or u >= 1.0:
				continue
			var v := r.dot(s) / width
			var w := sin(PI * pow(u, 0.7))
			if absf(v) > w:
				continue
			var k := shade * (1.06 if v > 0.0 else 0.90) * (0.86 if absf(v) < 0.09 else 1.0) * (0.82 + 0.24 * u)
			var o := (y * SIZE + x) * 4
			buf[o] = clampi(int(k * col.r * 255.0), 0, 255)
			buf[o + 1] = clampi(int(k * col.g * 255.0), 0, 255)
			buf[o + 2] = clampi(int(k * col.b * 255.0), 0, 255)
			buf[o + 3] = 255

const LEAVES := ["broad", "needle", "ivy", "fern", "clover", "bloom", "moss", "blossom", "cane"]
static func leaf_tex(name: String) -> ImageTexture:
	if _tex.has(name):
		return _tex[name]
	var buf := PackedByteArray()
	buf.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		buf[i * 4] = 170; buf[i * 4 + 1] = 170; buf[i * 4 + 2] = 170
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var c := Vector2(SIZE, SIZE) * 0.5
	match name:
		"broad":
			for i in 74:
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf()) * 84.0
				_leaf(buf, c + Vector2.from_angle(a) * r * 0.95, a + rng.randf_range(-0.9, 0.9), rng.randf_range(30, 44), rng.randf_range(8, 12), rng.randf_range(0.62, 1.0))
		"needle":  # one drooping bough: x runs from the trunk to the tip
			for k in 9:  # twigs either side of the bough, each thick with needles
				for s: float in [-1.0, 1.0]:
					var at := Vector2(8 + k * 24.0, 128)
					var a := s * rng.randf_range(0.62, 0.85)
					var l := lerpf(118.0, 34.0, pow(k / 8.0, 1.2)) * rng.randf_range(0.9, 1.05)
					for i in 20:
						var u := i / 20.0
						for z: float in [-1.0, 1.0]:
							_leaf(buf, at + Vector2.from_angle(a) * l * u, a + z * rng.randf_range(0.45, 0.85), lerpf(26.0, 13.0, u), 3.4, rng.randf_range(0.55, 1.0) * (0.75 + 0.3 * u))
			for i in 60:
				_leaf(buf, Vector2(4 + i * 3.6, 128), (1.0 if i % 2 else -1.0) * rng.randf_range(0.3, 0.8), 30, 4, rng.randf_range(0.5, 0.9))
			_leaf(buf, Vector2(0, 128), 0, 250, 5, 0.5)
		"fern":
			for i in 22:
				var u := i / 22.0
				for s: float in [-1.0, 1.0]:
					_leaf(buf, Vector2(10 + u * 225, 128), s * 1.05, lerpf(104, 14, u * u) * smoothstep(-0.2, 0.25, u), 9.0, 0.72 + 0.28 * u)
			_leaf(buf, Vector2(0, 128), 0, 252, 4, 0.7)
		"clover":
			for i in 26:
				var p := c + Vector2.from_angle(i * 2.4) * sqrt(i / 26.0) * 100.0
				var t := rng.randf() * TAU
				var sh := rng.randf_range(0.7, 1.0)
				for k in 3:
					_leaf(buf, p, t + TAU * k / 3.0 - 0.28, 23, 7.5, sh)
					_leaf(buf, p, t + TAU * k / 3.0 + 0.28, 23, 7.5, sh)
		"bloom":  # a loose spray of small five-petalled flowers
			for i in 6:
				var p := c + Vector2.from_angle(i * 2.4 + 0.5) * (20.0 + 72.0 * sqrt(i / 6.0))
				var t := rng.randf() * TAU
				for k in 5:
					_leaf(buf, p, t + TAU * k / 5.0, 27, 11, rng.randf_range(0.88, 1.0))
				for k in 5:
					_leaf(buf, p - Vector2.from_angle(k * 1.26) * 5, k * 1.26, 10, 5, 1.0, Color(1.0, 0.86, 0.35))
		"moss":  # long threads hanging from a branch
			for i in 74:
				var x := rng.randf_range(16, 240)
				var l := rng.randf_range(90, 236) * (1.0 - 0.45 * absf(x - 128.0) / 128.0)
				_leaf(buf, Vector2(x, rng.randf_range(0, 14)), PI * 0.5 + rng.randf_range(-0.07, 0.07), l, rng.randf_range(4.0, 8.5), rng.randf_range(0.55, 1.0))
		"blossom":  # a bough so thick with flowers that no leaf shows
			for i in 150:  # loose at the rim, so the crown has a broken edge
				var u := sqrt(rng.randf())
				var p := c + Vector2.from_angle(rng.randf() * TAU) * 100.0 * u
				var t := rng.randf() * TAU
				var sh := rng.randf_range(0.66, 1.0)
				var big := rng.randf_range(10, 17)
				for k in 5:
					_leaf(buf, p, t + TAU * k / 5.0, big, big * 0.46, sh, Color(1.0, 0.95, 0.97))
				if i % 3 == 0:
					for k in 3: _leaf(buf, p - Vector2.from_angle(k * 2.1) * 2, k * 2.1, 5, 2.4, 0.9, Color(0.95, 0.55, 0.62))
		"cane":  # bamboo: thin blades in drooping fans
			for i in 11:
				var p := Vector2(22 + i * 19.0, 60 + 46.0 * sin(i * 1.7))
				for k in 5:
					_leaf(buf, p, 0.95 + (k - 2) * 0.42 + rng.randf_range(-0.12, 0.12), rng.randf_range(74, 118), 8.0, rng.randf_range(0.62, 1.0))
			_leaf(buf, Vector2(0, 78), 0.0, 240, 3, 0.6)
		"fallen":
			for i in 11:
				_leaf(buf, c + Vector2.from_angle(i * 2.4) * sqrt(i / 11.0) * 104.0, rng.randf() * TAU, rng.randf_range(20, 32), 8, rng.randf_range(0.6, 1.0))
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	_tex[name] = ImageTexture.create_from_image(img)
	return _tex[name]

static func leaves(tex: String, sway := 0.0, through := 0.9) -> ShaderMaterial:
	var k := "%s/%.2f" % [tex, sway]
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/leaf.gdshader")
		m.set_shader_parameter("tex", leaf_tex(tex))
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("through", through)
		_mats[k] = m
	return _mats[k]

static func glow_leaves(tex: String) -> ShaderMaterial:
	var k := tex + "/glow"
	if not _mats.has(k):
		_mats[k] = leaves(tex, 0.0, 0.5).duplicate()
		_mats[k].set_shader_parameter("glow", 0.55)
	return _mats[k]

static func bark_dry() -> ShaderMaterial:
	return Meshes.toon("bark_dry", {"paint_amount": 0.7, "paint_scale": 0.5, "paint_stretch": Vector3(0.3, 2.2, 0.3), "local_space": true, "rim": 0.6})

static func lava() -> ShaderMaterial:
	if not _mats.has("lava"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/lava.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		_mats["lava"] = m
	return _mats["lava"]

static func ground(bareness := 0.0) -> ShaderMaterial:
	var k := "ground/%.1f" % bareness
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/ground.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		m.set_shader_parameter("rock_tex", preload("res://client/textures/rock.res"))
		m.set_shader_parameter("bareness", bareness)
		_mats[k] = m
	return _mats[k]

static func bark() -> ShaderMaterial:
	return Meshes.toon("bark", {"paint_amount": 0.85, "paint_scale": 0.45, "paint_stretch": Vector3(1, 0.16, 1), "local_space": true, "rim": 0.75, "moss": 0.8})

# ---------------------------------------------------------------- shapes

## A smooth tube through pts. `lobes` folds the lower part into root buttresses.
static func tube(st: SurfaceTool, pts: Array, radii: Array, col: Color, sides := 9, lobes := 0.0) -> void:
	var rings := []
	for i in pts.size():
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var x := d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		var z := x.cross(d)
		var ring := []
		for s in sides + 1:
			var a := TAU * s / sides
			var n := x * cos(a) + z * sin(a)
			var fold := 1.0 + lobes * maxf(0.0, 1.0 - i / 2.0) * (0.55 * cos(a * 5.0) + 0.25 * cos(a * 3.0 + 1.0))
			ring.append([pts[i] + n * radii[i] * fold, n])
		rings.append(ring)
	for i in pts.size() - 1:
		var c0 := col * lerpf(0.72, 1.05, float(i) / pts.size())
		var c1 := col * lerpf(0.72, 1.05, float(i + 1) / pts.size())
		for s in sides:
			var q := [[rings[i][s], c0], [rings[i + 1][s], c1], [rings[i + 1][s + 1], c1], [rings[i][s + 1], c0]]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(q[k][1], 1.0)); st.set_normal(q[k][0][1]); st.add_vertex(q[k][0][0])

## One textured card. n is the shading normal.
static func card(st: SurfaceTool, c: Vector3, x: Vector3, y: Vector3, n: Vector3, col: Color, ao := 1.0) -> void:
	var p := [c - x - y, c + x - y, c + x + y, c - x + y]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(col, ao)); st.set_normal(n); st.set_uv(uv[k]); st.add_vertex(p[k])

static func _dir(i: int, n: int) -> Vector3:
	var y := 1.0 - 2.0 * (i + 0.5) / n
	var r := sqrt(1.0 - y * y)
	return Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r)

## A clump of leaves: cards around a dark heart.
static func clump(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: Vector3, crown: Vector3, n: int, size: float, top: Color, low: Color) -> void:
	for i in n:
		var d := (_dir(i, n) + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))).normalized()
		var p := c + d * r * rng.randf_range(0.72, 1.04)
		var out := (d * 0.55 + (p - crown).normalized() * 0.75 + Vector3(0, 0.25, 0)).normalized()
		var f := (d + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 0.8), rng.randf_range(-0.7, 0.7))).normalized()
		var x := f.cross(Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT).normalized().rotated(f, rng.randf() * TAU)
		var s := size * rng.randf_range(0.75, 1.2)
		var k := clampf(d.y * 0.5 + 0.5 + rng.randf_range(-0.12, 0.12), 0.0, 1.0)
		card(st, p, x * s, x.cross(f) * s, out, low.lerp(top, k), 0.55 + 0.45 * k)
	_heart(st, c, r * 0.70, low * 0.75)

static func _heart(st: SurfaceTool, c: Vector3, r: Vector3, col: Color) -> void:
	var ico := Meshes.ico(1)
	for i: int in ico[1]:
		var v: Vector3 = ico[0][i]
		st.set_color(Color(col, 0.5)); st.set_normal((v + Vector3(0, 0.3, 0)).normalized()); st.set_uv(Vector2(-1, 0)); st.add_vertex(c + v * r)

## Weathered stone: a sphere cut by random planes, then roughened.
static func stone(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: Vector3, detail: int, col := Color.WHITE, worn := 0.0) -> void:
	var ico := Meshes.ico(detail)
	var cuts := []
	for i in 9:
		cuts.append([_dir(i, 9).rotated(Vector3.UP, rng.randf() * TAU), lerpf(rng.randf_range(0.62, 0.86), 0.97, worn)])
	var ph := rng.randf() * 10.0
	var vs := PackedVector3Array()
	for v: Vector3 in ico[0]:
		for k: Array in cuts:
			var e: float = v.dot(k[0]) - k[1]
			if e > 0.0:
				v -= k[0] * e
		v *= 1.0 + 0.045 * (sin(v.x * 9.0 + ph) + sin(v.y * 8.0 + ph * 2.0) + sin(v.z * 10.0 + ph * 3.0))
		vs.append(c + v * r)
	var nm := PackedVector3Array()
	nm.resize(vs.size())
	var idx: PackedInt32Array = ico[1]
	for t in range(0, idx.size(), 3):
		var fn := (vs[idx[t + 2]] - vs[idx[t]]).cross(vs[idx[t + 1]] - vs[idx[t]])
		for j in 3: nm[idx[t + j]] += fn
	for i in idx:
		st.set_color(col); st.set_normal(nm[i].normalized()); st.add_vertex(vs[i])

# ---------------------------------------------------------------- models

static func _join(parts: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for p: Array in parts:  # [SurfaceTool, material]
		p[0].index()
		if Meshes.keep: m.set_meta("arrays", m.get_meta("arrays", []) + [p[0].commit_to_arrays()])
		p[0].commit(m)
		m.surface_set_material(m.get_surface_count() - 1, p[1])
	return m

## name is kind#variant; far meshes use fewer, larger cards.
static func model(name: String, far := false) -> ArrayMesh:
	var key := name + ("/far" if far else "")
	if _cache.has(key):
		return _cache[key]
	var kind := name.get_slice("#", 0)
	var v := int(name.get_slice("#", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var wood := Meshes.begin()
	var leaf := Meshes.begin()
	var moss := Meshes.begin()
	var out: ArrayMesh
	var brown := Color(0.42, 0.33, 0.25)
	match kind:
		"oak", "maple":
			var top := Color(0.60, 0.74, 0.22) if kind == "oak" else Color(0.98, 0.60, 0.16)
			var low := Color(0.20, 0.42, 0.13) if kind == "oak" else Color(0.72, 0.24, 0.10)
			if kind == "maple" and v == 1:
				top = Color(0.98, 0.76, 0.25); low = Color(0.78, 0.40, 0.12)
			var tall: float = [5.2, 4.3, 6.6][v % 3]
			var bend := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
			var pts := [Vector3(0, -0.7, 0), Vector3(0, 0.15, 0), Vector3(0.02, 0.9, 0) + bend * 0.15, Vector3(0, tall * 0.42, 0) + bend * 0.7, Vector3(0, tall * 0.75, 0) + bend, Vector3(0, tall, 0) + bend * 0.7]
			tube(wood, pts, [1.05, 0.68, 0.44, 0.36, 0.27, 0.12], brown, 6 if far else 14, 0.0 if far else 0.42)
			var crown := Vector3(0, tall + 0.6, 0) + bend * 0.7
			var limbs := 5 if v == 2 else 6
			var blobs := [[crown + Vector3(0, 0.9, 0), Vector3(1.9, 1.35, 1.9)]]
			for i in limbs:
				var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / limbs
				var reach := rng.randf_range(2.0, 3.1) * (0.8 if v == 2 else 1.0)
				var y0 := tall * rng.randf_range(0.42, 0.74)
				var root := Vector3(0, y0, 0) + bend * 0.85
				var side := Vector3(cos(a), 0, sin(a))
				var end := root + side * reach + Vector3(0, rng.randf_range(1.1, 2.4), 0)
				var knee := root + side * reach * 0.5 + Vector3(0, rng.randf_range(0.0, 0.5), 0) + side.cross(Vector3.UP) * rng.randf_range(-0.5, 0.5)
				tube(wood, [root, root.lerp(knee, 0.5) + Vector3(0, 0.1, 0), knee, end], [0.24, 0.19, 0.15, 0.06], brown, 4 if far else 7)
				blobs.append([end, Vector3(1.55, 1.0, 1.55) * rng.randf_range(0.85, 1.2)])
			for b: Array in blobs:
				clump(leaf, rng, b[0], b[1], crown - Vector3(0, 1.2, 0), 9 if far else 40, 1.15 if far else 0.62, top, low)
			out = _join([[wood, bark()], [leaf, leaves("broad", 0.05)]])
		"pine":
			var tall: float = [11.0, 8.5, 13.0][v]
			tube(wood, [Vector3(0, -0.6, 0), Vector3(0, 0.2, 0), Vector3(0.05, tall * 0.5, 0), Vector3(0, tall, 0)], [0.62, 0.36, 0.22, 0.03], brown * 0.9, 5 if far else 10, 0.0 if far else 0.3)
			var tiers := int(tall * (0.9 if far else 1.9))
			for i in tiers:
				var u := float(i) / tiers
				var y := lerpf(tall * 0.15, tall * 0.97, u)
				var r := lerpf(2.75, 0.42, pow(u, 0.9)) * rng.randf_range(0.82, 1.12)
				var n := 5 if far else 8
				for k in n:
					var a := TAU * (k + rng.randf_range(-0.25, 0.25)) / n + i * 2.4
					var d := Vector3(cos(a), 0, sin(a))
					var side := Vector3(-sin(a), rng.randf_range(-0.25, 0.25), cos(a)) * r * (0.62 if far else 0.50)
					# boughs leave the trunk level and sag towards the tip
					var root := Vector3(0, y, 0)
					var mid := root + d * r * 0.55 + Vector3(0, lerpf(-0.12, 0.10, u) * r, 0)
					var tip := root + d * r + Vector3(0, lerpf(-0.52, 0.05, u) * r + rng.randf_range(-0.1, 0.1), 0)
					var g := Color(0.10, 0.25, 0.14).lerp(Color(0.33, 0.52, 0.24), clampf(u * 0.5 + rng.randf() * 0.5, 0, 1))
					var q := [root, mid, tip]
					for s in 2:
						var p: Array = [q[s] - side, q[s + 1] - side, q[s + 1] + side, q[s] + side]
						var uv := [Vector2(s * 0.5, 1), Vector2(s * 0.5 + 0.5, 1), Vector2(s * 0.5 + 0.5, 0), Vector2(s * 0.5, 0)]
						for j in [0, 1, 2, 0, 2, 3]:
							leaf.set_color(Color(g * (0.7 + 0.45 * uv[j].x), 0.42 + 0.58 * uv[j].x)); leaf.set_uv(uv[j]); leaf.set_normal((d * (0.4 + uv[j].x) + Vector3(0, 0.75, 0)).normalized()); leaf.add_vertex(p[j])
			out = _join([[wood, bark()], [leaf, leaves("needle", 0.03, 0.5)]])
		"palm":
			var tall: float = [8.5, 6.2][v]
			var lean := Vector3(1.3, 0, 0.4) if v else Vector3(0.5, 0, -0.3)
			var pts := []
			var radii := []
			for i in 9:
				var u := i / 8.0
				pts.append(Vector3(0, -0.5 + (tall + 0.5) * u, 0) + lean * u * u)
				radii.append(lerpf(0.34, 0.19, u) + (0.035 if i % 2 else 0.0) + (0.12 if i == 0 else 0.0))
			tube(wood, pts, radii, Color(0.50, 0.38, 0.26), 5 if far else 9)
			var top: Vector3 = pts[8]
			for i in 9 if far else 17:
				var a := i * 2.39996
				var d := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-sin(a), 0, cos(a)) * 0.62
				var rise := lerpf(0.9, -0.5, float(i) / (9 if far else 17))
				var q := [top, top + d * 1.35 + Vector3(0, 0.35 + rise, 0), top + d * 2.5 + Vector3(0, rise * 0.9 - 0.15, 0), top + d * 3.1 + Vector3(0, rise * 0.4 - 1.25, 0)]
				var g := Color(0.20, 0.38, 0.14).lerp(Color(0.52, 0.64, 0.24), clampf(rise * 0.6 + 0.4, 0, 1))
				for k in 3:
					var p: Array = [q[k] - side, q[k + 1] - side, q[k + 1] + side, q[k] + side]
					var uv := [Vector2(k / 3.0, 1), Vector2((k + 1) / 3.0, 1), Vector2((k + 1) / 3.0, 0), Vector2(k / 3.0, 0)]
					for j in [0, 1, 2, 0, 2, 3]:
						leaf.set_color(Color(g, 0.75 + 0.25 * uv[j].x)); leaf.set_uv(uv[j]); leaf.set_normal((Vector3.UP + d * 0.5).normalized()); leaf.add_vertex(p[j])
			for i in 5:
				Meshes.blob(wood, top + Vector3(cos(i * 1.26), -0.6, sin(i * 1.26)) * 0.27, Vector3.ONE * 0.15, Color(0.72, 0.42, 0.18), 0.0, 1)
			out = _join([[wood, bark_dry()], [leaf, leaves("fern", 0.05, 0.7)]])
		"snag":  # what the fire left
			var tall: float = [5.0, 3.4][v]
			var char_ := Color(0.17, 0.14, 0.13)
			tube(wood, [Vector3(0, -0.5, 0), Vector3(0, 0.2, 0), Vector3(0.25, tall * 0.5, 0.1), Vector3(-0.1, tall, 0)], [0.62, 0.36, 0.22, 0.04], char_, 5 if far else 9, 0.35)
			for i in 5:
				var a := i * 2.4
				var y := tall * (0.4 + 0.11 * i)
				var d := Vector3(cos(a), 0, sin(a))
				tube(wood, [Vector3(0.12, y, 0.05), Vector3(0.12, y + 0.35, 0.05) + d * 0.7, Vector3(0.1, y + 1.1, 0) + d * 1.25], [0.13, 0.08, 0.015], char_, 4 if far else 6)
			out = _join([[wood, bark_dry()]])
		"glowcap":  # a mushroom the size of a tree, lit from within
			for m: Array in [[Vector3.ZERO, 1.0], [Vector3(1.1, 0, 0.5), 0.55], [Vector3(-0.7, 0, 0.9), 0.4]]:
				var k: float = m[1]
				tube(wood, [m[0] + Vector3(0, -0.4, 0), m[0] + Vector3(0.1, 1.5, 0) * k, m[0] + Vector3(0, 3.6, 0) * k], [0.34 * k, 0.2 * k, 0.16 * k], Color(0.62, 0.80, 0.78), 7)
				for i in 10 if not far else 6:
					var n := 10 if not far else 6
					var a := TAU * i / n
					var a2 := TAU * (i + 1) / n
					var c: Vector3 = m[0] + Vector3(0, 3.5, 0) * k
					var rim := [c + Vector3(cos(a) * 1.7, -0.35, sin(a) * 1.7) * k, c + Vector3(cos(a2) * 1.7, -0.35, sin(a2) * 1.7) * k]
					var mid := [c + Vector3(cos(a) * 1.15, 0.45, sin(a) * 1.15) * k, c + Vector3(cos(a2) * 1.15, 0.45, sin(a2) * 1.15) * k]
					var tip := c + Vector3(0, 0.8, 0) * k
					for t: Array in [[mid[0], tip, mid[1]], [rim[0], mid[0], mid[1]], [rim[0], mid[1], rim[1]], [rim[1], c, rim[0]]]:
						for p: Vector3 in [t[0], t[2], t[1]]:
							leaf.set_color(Color(0.10, 0.62, 0.78) if t[1] != c else Color(0.45, 1.0, 0.95)); leaf.set_uv(Vector2(-1, 0)); leaf.set_normal((p - c + Vector3(0, 0.5, 0)).normalized()); leaf.add_vertex(p)
			out = _join([[wood, Meshes.plain()], [leaf, glow_leaves("clover")]])
		"cypress":  # stands in the water on a fluted foot, with knees around it and moss on every limb
			var tall: float = [12.0, 9.5, 14.5][v]
			var grey := Color(0.46, 0.40, 0.33)
			var bend := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
			tube(wood, [Vector3(0, -1.6, 0), Vector3(0, 0.5, 0), Vector3(0, 1.9, 0) + bend * 0.1, Vector3(0, 3.6, 0) + bend * 0.4, Vector3(0, tall * 0.65, 0) + bend, Vector3(0, tall, 0) + bend * 0.8], [2.3, 1.30, 0.74, 0.50, 0.36, 0.14], grey, 9 if far else 22, 0.62)
			if not far:
				for i in 9:
					var a := i * 2.4 + rng.randf()
					var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.1, 3.9)
					var up := rng.randf_range(0.35, 1.25)
					tube(wood, [p + Vector3(0, -1.6, 0), p + Vector3(0, up * 0.4, 0), p + Vector3(0.06, up, 0.04)], [0.36, 0.20, 0.07], grey * 0.92, 6)
			for i in 6 if far else 9:
				var a := i * 2.4 + rng.randf_range(-0.3, 0.3)
				var u := float(i) / 8.0
				var reach := lerpf(3.6, 1.5, u) * rng.randf_range(0.85, 1.15)
				var d := Vector3(cos(a), 0, sin(a))
				var root := Vector3(0, tall * lerpf(0.55, 0.97, u), 0) + bend * 0.95
				var end := root + d * reach + Vector3(0, lerpf(0.9, 0.7, u), 0)
				tube(wood, [root, root + d * reach * 0.5 + Vector3(0, 0.15, 0), end], [0.17, 0.12, 0.05], grey, 4 if far else 6)
				clump(leaf, rng, end, Vector3(1.75, 0.55, 1.75), root, 7 if far else 26, 1.25 if far else 0.64, Color(0.50, 0.60, 0.24), Color(0.15, 0.27, 0.12))
				for k in 2 if far else 6:  # moss
					var s := rng.randf_range(0.35, 1.05)
					var at := root.lerp(end, s) + Vector3(-d.z, 0, d.x) * rng.randf_range(-0.9, 0.9)
					var l := rng.randf_range(0.9, 1.9)
					var x := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.40, 0.75)
					card(moss, at + Vector3(0, -l + 0.1, 0), x, Vector3(0, l, 0), (d + Vector3(0, 0.5, 0)).normalized(), Color(0.50, 0.58, 0.42) * rng.randf_range(0.8, 1.1), 0.85)
			out = _join([[wood, bark()], [leaf, leaves("broad", 0.03)], [moss, leaves("moss", 0.07, 0.6)]])
		"cherry":  # low and wide, more flower than tree
			var tall: float = [4.4, 5.4, 3.6][v]
			var dark := Color(0.34, 0.24, 0.23)
			var bend := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
			tube(wood, [Vector3(0, -0.7, 0), Vector3(0, 0.15, 0), Vector3(0, 0.9, 0) + bend * 0.2, Vector3(0, tall * 0.5, 0) + bend * 0.8, Vector3(0, tall * 0.8, 0) + bend], [0.85, 0.52, 0.36, 0.30, 0.17], dark, 6 if far else 13, 0.0 if far else 0.34)
			var fork := Vector3(0, tall * 0.62, 0) + bend * 0.9
			var top := Color(1.12, 0.94, 1.0) if v != 1 else Color(1.14, 1.06, 1.08)
			var low := Color(0.97, 0.66, 0.78) if v != 1 else Color(0.98, 0.80, 0.86)
			clump(leaf, rng, fork + Vector3(0, tall * 0.42, 0), Vector3(1.9, 0.95, 1.9), fork, 9 if far else 52, 1.15 if far else 0.50, top, low)
			for i in 7:
				var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 7.0
				var d := Vector3(cos(a), 0, sin(a))
				var reach := rng.randf_range(2.1, 3.7)
				var end := fork + d * reach + Vector3(0, rng.randf_range(0.5, 1.7), 0)
				tube(wood, [fork + Vector3(0, -0.3, 0), fork + d * reach * 0.45 + Vector3(0, 0.75, 0), end], [0.19, 0.13, 0.05], dark, 4 if far else 7)
				clump(leaf, rng, end, Vector3(1.55, 0.72, 1.55) * rng.randf_range(0.85, 1.15), fork, 8 if far else 46, 1.1 if far else 0.46, top, low)
			out = _join([[wood, bark()], [leaf, leaves("blossom", 0.05, 1.3)]])
		"bamboo":  # a stand of canes
			for i in 6 if far else 11:
				var a := i * 2.4 + rng.randf()
				var foot := Vector3(cos(a), 0, sin(a)) * 0.34 * sqrt(i + 0.3) * 1.35
				var tall := rng.randf_range(6.5, 10.5) * (0.85 if v == 1 else 1.0)
				var lean := (foot * 0.5 + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))) * 1.1
				var g := Color(0.42, 0.56, 0.22).lerp(Color(0.62, 0.62, 0.26), rng.randf())
				var at := func(u: float) -> Vector3: return foot + Vector3(0, -0.4 + (tall + 0.4) * u, 0) + lean * u * u
				var n := 3 if far else 11
				for k in n:
					var r0 := lerpf(0.085, 0.022, float(k) / n)
					Meshes.rod(wood, at.call(float(k) / n), at.call((k + 1.0) / n), r0, lerpf(0.085, 0.022, (k + 1.0) / n), g.darkened(0.10 * (k % 2)), 4 if far else 7, false)
					if not far: Meshes.rod(wood, at.call(float(k) / n) + Vector3(0, -0.03, 0), at.call(float(k) / n) + Vector3(0, 0.03, 0), r0 * 1.22, r0 * 1.22, Color(0.74, 0.74, 0.50), 7, false)
				for k in 5 if far else 12:
					var u := lerpf(0.42, 1.0, (k + rng.randf()) / (5.0 if far else 12.0))
					var turn := rng.randf() * TAU
					var d := Vector3(cos(turn), rng.randf_range(-0.25, 0.25), sin(turn))
					var s := (1.05 if far else 0.72) * rng.randf_range(0.8, 1.2)
					var side := Vector3(-sin(turn), 0, cos(turn)).rotated(d.normalized(), rng.randf_range(-0.7, 0.7))
					var k2 := clampf(u * 0.7 + rng.randf() * 0.3, 0.0, 1.0)
					card(leaf, at.call(u) + d * s * 0.85, d * s, Vector3(0, 1, 0).lerp(side, 0.45).normalized() * s * 0.62, (d * 0.6 + Vector3(0, 0.6, 0)).normalized(), Color(0.26, 0.44, 0.13).lerp(Color(0.66, 0.78, 0.30), k2), 0.5 + 0.5 * k2)
			out = _join([[wood, Meshes.plain()], [leaf, leaves("cane", 0.08)]])
		"shrub", "berry":
			for i in 5:
				var a := i * 2.4
				clump(leaf, rng, Vector3(cos(a) * 0.45, 0.42 + 0.1 * (i % 3), sin(a) * 0.45), Vector3(0.5, 0.42, 0.5), Vector3.ZERO, 15, 0.33, Color(0.48, 0.66, 0.22), Color(0.16, 0.36, 0.13))
			var parts := [[leaf, leaves("broad", 0.01)]]
			if kind == "berry":
				for i in 15:
					var a := i * 2.4
					Meshes.blob(wood, Vector3(cos(a) * 0.82, 0.42 + 0.36 * sin(i * 1.7), sin(a) * 0.82), Vector3.ONE * 0.085, Color(0.95, 0.25, 0.16), 0, 1)
				parts.append([wood, Meshes.plain()])
			out = _join(parts)
		"rock", "ore", "boulder", "dome":
			if kind == "dome":  # wind-smoothed sandstone
				stone(wood, rng, Vector3(0, 0.5, 0), Vector3(3.6, 2.1, 2.6), 1 if far else 3, Color.WHITE, 0.72)
				stone(wood, rng, Vector3(-2.6, 0.1, 1.5), Vector3(2.2, 1.3, 1.7), 1 if far else 3, Color.WHITE, 0.72)
				if v == 1:
					stone(wood, rng, Vector3(2.7, 0.0, -1.2), Vector3(1.4, 0.9, 1.2), 1 if far else 2, Color.WHITE, 0.72)
			elif kind == "boulder":
				stone(wood, rng, Vector3(0, 0.9, 0), Vector3(2.7, 2.2, 2.3), 1 if far else 3)
				stone(wood, rng, Vector3(1.9, 0.2, 1.1), Vector3(1.3, 1.0, 1.2), 1 if far else 2)
			else:
				stone(wood, rng, Vector3(0, 0.35, 0), Vector3(1.25, 0.95, 1.05), 2)
				stone(wood, rng, Vector3(0.95, 0.1, 0.5), Vector3(0.6, 0.5, 0.6), 2)
				stone(wood, rng, Vector3(-0.7, 0.05, 0.9), Vector3(0.35, 0.3, 0.4), 1)
			var parts := [[wood, ground(1.0)]]
			if kind == "ore":
				for i in 9:
					var a := i * 2.4
					var p := Vector3(cos(a) * 0.95, 0.4 + 0.5 * sin(i * 1.9), sin(a) * 0.82)
					Meshes.rod(leaf, p * 0.8, p * 1.18 + Vector3(0, 0.12, 0), 0.13, 0.02, Color(1.0, 0.55, 0.24), 5)
				parts.append([leaf, Meshes.toon("vein", {"rim": 0.9, "glow": 0.18})])
			out = _join(parts)
		_:
			out = Meshes.node_mesh(kind)
	_cache[key] = out
	return out

## Eight blades of grass, each one a strip of so many pieces ending in a point. client/shaders/sward.gdshader
## shapes and places them: the corners only say how far across (u) and up (v) they are, and of which blade (u2).
static func blades(pieces: int) -> ArrayMesh:
	var key := "blades%d" % pieces
	if _cache.has(key): return _cache[key]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in 8:
		var o := v.size()
		for i in pieces * 2 + 1:
			var end := i == pieces * 2
			uv.append(Vector2(0.0 if end else i % 2 * 2.0 - 1.0, 1.0 if end else i / 2 / float(pieces)))
			which.append(Vector2(b, 0))
			v.append(Vector3(uv[-1].x * 0.01, uv[-1].y, 0))
			if i > 1: idx.append_array([o + i - 2, o + i - 1, o + i] if i % 2 == 0 else [o + i - 1, o + i - 2, o + i])
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = which; arr[Mesh.ARRAY_INDEX] = idx
	_cache[key] = ArrayMesh.new()
	_cache[key].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _cache[key]

## Undergrowth scattered with the grass.
static func clutter(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := Meshes.begin()
	var up := Vector3.UP
	var mat: ShaderMaterial
	match kind:
		"reed":  # tall blades and a few brown heads, standing in the shallows
			for b in 9:
				var a := b * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var o := Vector3(cos(b * 1.7), 0, sin(b * 1.7)) * 0.05 * b
				var stalk := b % 3 == 0
				var h: float = 1.55 + 0.1 * (b % 2) if stalk else [0.9, 1.25, 1.05][b % 3] + 0.03 * b
				var lean := Vector3(-side.z, 0, side.x) * h * (0.06 if stalk else 0.26)
				var w := 0.012 if stalk else 0.024
				var pts := [o - side * w, o + side * w, o - side * w * 0.9 + lean * 0.4 + up * h * 0.6, o + side * w * 0.9 + lean * 0.4 + up * h * 0.6, o + lean + up * h]
				for i in [0, 1, 2, 1, 3, 2, 2, 3, 4]:
					st.set_color(Color.WHITE); st.set_uv(Vector2([-1.0, 1.0, -1.0, 1.0, 0.0][i], pts[i].y / 1.7)); st.set_normal(side); st.add_vertex(pts[i])
				if stalk:
					for f in 3:
						var fa := f * PI / 3.0
						var x := Vector3(cos(fa), 0, sin(fa))
						var c := o + lean * 0.86 + up * h * 0.84
						for q: Array in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
							var p: Vector3 = c + x * q[0] * 0.035 + up * q[1] * 0.15
							st.set_color(Color(0.42, 0.24, 0.36)); st.set_uv(Vector2(0.0, p.y / 1.7)); st.set_normal(x); st.add_vertex(p)
			mat = ShaderMaterial.new()
			mat.shader = preload("res://client/shaders/grass.gdshader")
			mat.set_shader_parameter("paint", Meshes.paint())
		"lily":  # round pads with a notch, now and then a flower
			for i in 4:
				var a := i * 2.2
				var c := Vector3(cos(a), 0, sin(a)) * 0.36 * i * 0.6
				var r := 0.30 - 0.04 * i
				for k in 11:
					var a0 := a + 0.25 + k * (TAU - 0.5) / 11.0
					var a1 := a + 0.25 + (k + 1) * (TAU - 0.5) / 11.0
					for p: Vector3 in [Vector3.ZERO, Vector3(cos(a0), 0.05, sin(a0)), Vector3(cos(a1), 0.05, sin(a1))]:
						st.set_color(Color(0.30, 0.52, 0.20) * (0.80 + 0.35 * p.length())); st.set_normal((up + p * 0.25).normalized()); st.add_vertex(c + p * r)
			for ring in 2:
				for k in 6:
					var a := k * TAU / 6 + ring * 0.5
					var d := Vector3(cos(a), 0, sin(a))
					var s := Vector3(-d.z, 0, d.x) * 0.045
					var tip := d * (0.15 - ring * 0.05) + up * (0.07 + ring * 0.07)
					for p: Vector3 in [d * 0.02 - s, d * 0.02 + s, tip]:
						st.set_color(Color(1.0, 0.82, 0.88).lerp(Color(0.95, 0.55, 0.70), 0.0 if p != tip else 0.8)); st.set_normal((up + d * 0.5).normalized()); st.add_vertex(p + up * 0.03)
			mat = Meshes.toon("lily", {"rim": 0.0, "paint_amount": 0.0})
		"fallen":
			for i in 2:
				var x := Vector3(cos(i * 1.2), 0.12 * (i * 2 - 1), sin(i * 1.2))
				card(st, Vector3(i * 0.2, 0.05, 0.1), x * 0.42, x.cross(up).normalized() * 0.42, up, Color.WHITE)
			mat = leaves(kind, 0.0, 0.4)
		"bloom", "gleam":  # thin stems, each with an open flower of five petals nodding its own way
			for i in 7:
				var a := i * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var o := side * 0.055 * sqrt(i) * 1.6
				var top := o + side * 0.05 + up * (0.40 + 0.055 * (i * 3 % 5))
				var x := side.rotated(up, PI / 2)
				for q: Array in [[o, -1.0], [o, 1.0], [top, 0.0]]:
					st.set_color(Color(0.62, 0.86, 0.22)); st.set_uv(Vector2(q[1], q[0].y / 0.6)); st.set_normal(x); st.add_vertex(q[0] + x * q[1] * 0.004)
				var face := (up + side * (0.35 + 0.12 * (i % 3))).normalized()
				var u := face.cross(x).normalized()
				var r := 0.030 + 0.005 * (i % 3)
				for k in 5:
					var d := x * cos(k * TAU / 5 + i) + u * sin(k * TAU / 5 + i)
					var e := face.cross(d) * r * 0.42
					var pts := [top + face * 0.004, top + d * r * 0.62 - e + face * 0.006, top + d * r * 0.62 + e + face * 0.006, top + d * r - face * 0.004]
					for j in [0, 1, 2, 1, 3, 2]:
						st.set_color(Color(0.80, 0.74, 0.86) if j == 0 else Color.WHITE); st.set_uv(Vector2(0, 0.9)); st.set_normal(x if kind == "bloom" else face); st.add_vertex(pts[j])
				for k in 3:
					var d := x * cos(k * TAU / 3) + u * sin(k * TAU / 3)
					st.set_color(Color(1.6, 1.2, 0.35)); st.set_uv(Vector2(0, 0.9)); st.set_normal(x if kind == "bloom" else face); st.add_vertex(top + face * 0.010 + d * r * 0.2)
			mat = Meshes.toon("gleam", {"glow": 0.9, "rim": 0.0})
			if kind == "bloom":
				mat = ShaderMaterial.new()
				mat.shader = preload("res://client/shaders/grass.gdshader")
				mat.set_shader_parameter("paint", Meshes.paint())
		"plume":  # grass gone to seed: a bare stalk, and spikelets hanging loosely off its upper third
			for i in 5:
				var a := i * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var lean := side * (0.10 + 0.05 * (i % 3))
				var o := side * 0.06 * i * 0.7
				var h := 0.74 + 0.07 * (i * 2 % 5)
				var x := side.rotated(up, PI / 2)
				var on := func(t: float) -> Vector3: return o + lean * t * t + up * h * t
				for q: Array in [[0.0, -1.0], [0.0, 1.0], [0.6, -0.8], [0.0, 1.0], [0.6, 0.8], [0.6, -0.8], [0.6, -0.8], [0.6, 0.8], [1.0, 0.0]]:
					var at: Vector3 = on.call(q[0])
					st.set_color(Color(0.86, 0.92, 0.70)); st.set_uv(Vector2(q[1], at.y / 1.0)); st.set_normal(x); st.add_vertex(at + x * q[1] * 0.003)
				for k in 12:
					var t := 0.64 + k * 0.031
					var d := side.rotated(up, k * 2.4)
					var at: Vector3 = on.call(t) + d * 0.030 * (1.15 - (k / 12.0)) + up * 0.012
					var y := (up + d * 0.7).normalized() * 0.026
					for v: Vector3 in [at - y + d * 0.004, at + d.rotated(up, PI / 2) * 0.0075, at + y]:
						st.set_color(Color(1.25, 1.06, 0.95)); st.set_uv(Vector2(0, 0.9)); st.set_normal(d.rotated(up, PI / 2)); st.add_vertex(v)
			mat = ShaderMaterial.new()
			mat.shader = preload("res://client/shaders/grass.gdshader")
			mat.set_shader_parameter("paint", Meshes.paint())
		"fern":
			for i in 8:
				var a := i * TAU / 8 + 0.3 * (i % 2)
				var d := Vector3(cos(a), 0, sin(a))
				var across := Vector3(-sin(a), 0, cos(a)) * 0.17
				var l := 0.8 + 0.2 * (i % 3)
				var q := [Vector3.ZERO, d * l * 0.45 + up * 0.44, d * l + up * 0.26]
				for k in 2:
					var p: Array = [q[k] - across, q[k + 1] - across, q[k + 1] + across, q[k] + across]
					var uv := [Vector2(k * 0.5, 1), Vector2(k * 0.5 + 0.5, 1), Vector2(k * 0.5 + 0.5, 0), Vector2(k * 0.5, 0)]
					for j in [0, 1, 2, 0, 2, 3]:
						st.set_color(Color(1, 1, 1, 0.6 + 0.4 * uv[j].x)); st.set_uv(uv[j]); st.set_normal((up + d * 0.4).normalized()); st.add_vertex(p[j])
			mat = leaves(kind, 0.0, 0.7)
	_cache[kind] = Meshes.finish(st, mat)
	return _cache[kind]
