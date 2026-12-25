extends SceneTree
## Carves what the stone circles are made of into client/stones/: the stones themselves, each as it stands
## in LandmarkGen.MENHIR, the small stones packed round their feet, and the pecked signs and lichen they wear.
## godot --headless --path . -s tools/megaliths.gd -- [--peek FILE.png]
##
## Shapes follow photographs of Callanish, Castlerigg and Long Meg: a few broad flat faces with worn edges,
## a slanting broken top, grain running up the stone, and flakes gone from the sides. The signs follow
## Newgrange and the rock art of Kilmartin: joined spirals, cups and rings with a gutter, scattered cups.

const DIR := "res://client/stones/"
const N := 1024
var rough := FastNoiseLite.new()

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	rough.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rough.frequency = 1.0
	rough.fractal_octaves = 3
	var lib := MeshLibrary.new()
	var sizes := LandmarkGen.MENHIR
	for i in sizes.size():
		var way := i == LandmarkGen.WAYSTONE
		var small: bool = sizes[i].y < 0.6 and sizes[i].x < 1.0
		_put(lib, i, _sculpt(sizes[i], 100 + i * 7, 5 if way else 3 if small else 4, _panel(i), i >= LandmarkGen.WAYSTONE))
	for i in 3:
		_put(lib, sizes.size() + i, _feet(500 + i))
	ResourceSaver.save(lib, DIR + "menhirs.res", ResourceSaver.FLAG_COMPRESS)
	bytes.resize(N * N * 2)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_row, N, -1, true))
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RG8, bytes)
	var peek: String = Args.one(Args.parse(), "peek", "")
	if peek:
		var see := Image.create(N * 2, N, false, Image.FORMAT_L8)
		for j in N:
			for x in N:
				see.set_pixel(x, j, Color.from_hsv(0, 0, 1.0 - img.get_pixel(x, j).r))
				see.set_pixel(x + N, j, Color.from_hsv(0, 0, img.get_pixel(x, j).g))
		see.save_png(peek)
	img.generate_mipmaps()
	ResourceSaver.save(ImageTexture.create_from_image(img), DIR + "signs.res", ResourceSaver.FLAG_COMPRESS)
	quit()

func _put(lib: MeshLibrary, id: int, arr: Array) -> void:
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(40.0, 0.0, [])
	var m := im.get_mesh()
	lib.create_item(id)
	lib.set_item_mesh(id, m)
	lib.set_item_shapes(id, [m.create_convex_shape(true, true), Transform3D.IDENTITY])
	print("%d: %d triangles, %d coarser versions" % [id, arr[Mesh.ARRAY_INDEX].size() / 3, im.get_surface_lod_count(0)])

# ---------------------------------------------------------------- stones

## Where on the front of a stone its signs go: left, bottom, width, height in metres.
func _panel(i: int) -> Rect2:
	if i == LandmarkGen.WAYSTONE: return Rect2(-0.68, 0.42, 1.36, 2.72)
	if i == LandmarkGen.SIGNSTONE: return Rect2(-0.37, 0.20, 0.74, 0.74)
	if i == LandmarkGen.TABLET: return Rect2(-0.17, 0.10, 0.34, 0.34)
	return Rect2(-0.40, 0.95, 0.80, 0.80)

func _sculpt(size: Vector3, seed_: int, detail: int, panel: Rect2, dressed: bool) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	rough.seed = seed_
	var bury := clampf(size.y * 0.16, 0.05, 0.6)
	var half := Vector3(size.x, size.y + bury, size.z) * 0.5
	var mid := (size.y - bury) * 0.5
	# the faces: broad front and back, sides that draw in upwards, a slanting top and lost corners
	var cuts: Array[Plane] = []
	var face := func(n: Vector3, share: float) -> void:
		n = n.normalized()
		cuts.append(Plane(n, (absf(n.x) * half.x + absf(n.y) * half.y + absf(n.z) * half.z) * share))
	var flat := size.y < size.x * 0.5  # lying down
	cuts.append(Plane(Vector3(0, 0.0 if dressed else rng.randf_range(-0.02, 0.05), 1).normalized(), half.z))
	cuts.append(Plane(Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, 0.06), -1).normalized(), half.z))
	for s: float in [-1.0, 1.0]:
		cuts.append(Plane(Vector3(s, rng.randf_range(0.0, 0.10), rng.randf_range(-0.22, 0.22)).normalized(), half.x * rng.randf_range(0.92, 1.0)))
	cuts.append(Plane(Vector3.DOWN, half.y))
	var lean := rng.randf_range(0.22, 0.75) * (1.0 if rng.randf() < 0.5 else -1.0) * (0.3 if flat else 1.0)
	face.call(Vector3(lean, 1, rng.randf_range(-0.25, 0.10)), 0.93)
	face.call(Vector3(-signf(lean) * 0.9, 0.75, rng.randf_range(-0.3, 0.3)), rng.randf_range(0.74, 0.90))
	face.call(Vector3(signf(lean) * 1.0, rng.randf_range(0.25, 0.5), rng.randf_range(-0.4, 0.2)), rng.randf_range(0.76, 0.93))
	for i in 4:  # the four long edges, worn unevenly
		var front := i % 2 == 0
		face.call(Vector3(1.0 if i < 2 else -1.0, rng.randf_range(-0.12, 0.25), (1.0 if front else -1.0) * half.x / half.z * rng.randf_range(0.6, 1.1)), rng.randf_range(0.72, 0.92) if not (front and dressed) else 0.93)
	var ball := Meshes.ico(detail)
	var k := minf(size.x, size.z) / 0.75  # small stones have small flaws
	k = clampf(k, 0.18, 1.15)
	var crack := Plane(Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 0.9), rng.randf_range(-0.6, 0.6)).normalized(), rng.randf_range(-0.3, 0.45) * half.y)
	var vs := PackedVector3Array()
	var sunk := PackedFloat32Array()  # how deep in a crack or under a flake
	var turn := Basis(Vector3.BACK, rng.randf_range(-0.22, 0.22))  # the grain is seldom quite upright
	if flat: turn = Basis(Vector3.BACK, PI / 2)
	for v: Vector3 in ball[0]:
		var p := v * half
		var sum := 0.0
		for c in cuts:
			var q := p.dot(c.normal) / c.d
			if q > 0.0: sum += pow(q, 24.0)
		p *= pow(sum, -1.0 / 24.0)
		var out := (v / half).normalized()
		var g := turn * p / maxf(k, 0.4)
		var calm := 1.0
		if dressed and out.z > 0.2:
			calm = lerpf(1.0, 0.22, smoothstep(0.2, 0.6, out.z))
		var swell := rough.get_noise_3dv(p / k * 0.7) * 0.11
		var grain := rough.get_noise_3d(g.x * 4.2, g.y * 0.55, g.z * 4.2) * 0.026
		var flake := smoothstep(0.02, 0.10, rough.get_noise_3d(g.x * 1.1 + 40.0, g.y * 0.75, g.z * 1.1)) * 0.075
		var gap := absf(crack.distance_to(p) + rough.get_noise_3dv(p / k * 1.6 + Vector3.ONE * 9.0) * 0.10 * k) / (0.05 * k)
		var split := exp(-gap * gap) * 0.060 * (0.0 if dressed else 1.0)
		var d := (swell + grain + (0.035 - flake) - split) * k * calm
		vs.append(p + out * d)
		sunk.append(clampf(split * 9.0 + smoothstep(0.35, 0.75, flake / 0.075) * 0.18 - grain * 6.0, 0.0, 0.6) * calm)
	# to size again: what the box in LandmarkGen promises is what stands there
	var box := AABB(vs[0], Vector3.ZERO)
	for p in vs: box = box.expand(p)
	var fit := size / Vector3(box.size.x, box.end.y + mid, box.size.z)
	fit.y = size.y / (box.end.y + mid)
	for i in vs.size():
		vs[i] = Vector3((vs[i].x - box.get_center().x) * fit.x, (vs[i].y + mid) * fit.y, (vs[i].z - box.get_center().z) * fit.z)
	return _arrays(vs, ball[1], func(i: int) -> Color:
		var c := 0.58 * (1.0 - sunk[i])
		return Color(c, c * 0.97, c * 0.9, 0.0), panel)

## A ring of half-sunk packing stones, and earth trodden up against what stands inside it. One metre is
## where the stone's own edge will be.
func _feet(seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	rough.seed = seed_
	var vs := PackedVector3Array()
	var idx := PackedInt32Array()
	var cols := PackedColorArray()
	var ball := Meshes.ico(2)
	var count := rng.randi_range(8, 11)
	for i in count:
		var a := TAU * (i + rng.randf_range(-0.35, 0.35)) / count
		var r := rng.randf_range(0.10, 0.27)
		var c := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(1.05, 1.45) + Vector3(0, rng.randf_range(-0.04, 0.03), 0)
		var s := Vector3(r * rng.randf_range(0.8, 1.4), r * rng.randf_range(0.5, 0.8), r)
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
		var cuts := []
		for j in 7: cuts.append(Plane(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.62, 0.88)))
		var from := vs.size()
		for v: Vector3 in ball[0]:
			for p: Plane in cuts:
				var e := p.distance_to(v)
				if e > 0.0: v -= p.normal * e
			vs.append(c + b * (v * s))
			cols.append(Color(0.54, 0.52, 0.48, 0.0))
		for j: int in ball[1]: idx.append(from + j)
	var from := vs.size()
	const RIM := 40
	for ring: Array in [[0.45, 0.16], [0.95, 0.12], [1.35, 0.055], [1.95, -0.05]]:
		for i in RIM:
			var a := TAU * i / RIM
			var r: float = ring[0] * (1.0 + rough.get_noise_2d(cos(a) * 1.4, sin(a) * 1.4) * 0.30)
			vs.append(Vector3(cos(a) * r, ring[1] + rough.get_noise_2d(cos(a) * r * 3.0, sin(a) * r * 3.0) * 0.03, sin(a) * r))
			cols.append(Color(0.30, 0.22, 0.13, 1.0))
	for ring in 3:
		for i in RIM:
			var a := from + ring * RIM + i
			var b := from + ring * RIM + (i + 1) % RIM
			idx.append_array([a, a + RIM, b, b, a + RIM, b + RIM])
	return _arrays(vs, idx, func(i: int) -> Color: return cols[i], Rect2(0, 0, 1, 1))

func _arrays(vs: PackedVector3Array, idx: PackedInt32Array, paint: Callable, panel: Rect2) -> Array:
	var nm := PackedVector3Array()
	nm.resize(vs.size())
	for t in range(0, idx.size(), 3):
		var fn := (vs[idx[t + 2]] - vs[idx[t]]).cross(vs[idx[t + 1]] - vs[idx[t]])
		for j in 3: nm[idx[t + j]] += fn
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	for i in vs.size():
		nm[i] = nm[i].normalized()
		cols.append(paint.call(i))
		uv.append(Vector2((vs[i].x - panel.position.x) / panel.size.x, 1.0 - (vs[i].y - panel.position.y) / panel.size.y))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

# ---------------------------------------------------------------- signs
# R: how deep the pecking goes. The left half is the waystone; the right half holds eight smaller signs,
# the first five for the puzzle. G: a tile of lichen, each rosette with its own shade, thickest in the middle.

var bytes := PackedByteArray()
const SPIRALS := [[Vector2(238, 235), 158.0, 37.0, 1.0, 0.5], [Vector2(384, 452), 92.0, 31.0, -1.0, 2.2], [Vector2(142, 470), 100.0, 32.0, 1.0, 4.0]]
const CUPS := [Vector2(110, 800), Vector2(170, 868), Vector2(88, 905), Vector2(222, 940), Vector2(150, 972), Vector2(400, 805), Vector2(438, 870), Vector2(372, 902), Vector2(416, 958), Vector2(462, 720), Vector2(64, 660), Vector2(425, 300), Vector2(446, 262)]

static func _line(d: float, w: float) -> float:  # a pecked line is a shallow trough
	return 1.0 - smoothstep(w * 0.35, w, d)

static func _spiral(d: Vector2, reach: float, pitch: float, hand: float, turn: float, w: float) -> float:
	var r := d.length()
	if r > reach: return 0.0
	var arm := fposmod(r / pitch - (d.angle() * hand + turn) / TAU + 0.5, 1.0) - 0.5
	return maxf(_line(absf(arm) * pitch, w) * smoothstep(reach, reach - 5.0, r), _line(r, w * 1.2))

func _waystone(p: Vector2) -> float:
	p = (p - Vector2(256, 512)) * 1.09 + Vector2(256, 500)
	var h := 0.0
	var out := 1e9
	for s: Array in SPIRALS:
		var d: Vector2 = p - s[0]
		h = maxf(h, _spiral(d, s[1], s[2], s[3], s[4], 8.5))
		out = minf(out, d.length() - s[1])
	if out < -8.0: return h
	var cup := Vector2(262, 668)
	var c := (p - cup).length()
	# lines that echo the outline of the three, as the carvers of the Boyne liked to do
	for e: float in [2.0, 27.0, 52.0]:
		if p.y < 590.0 or out < 10.0: h = maxf(h, _line(absf(out - e), 8.0) * (1.0 if e < 10.0 else smoothstep(612.0, 560.0, p.y)))
	if c < 104.0:
		h = 1.0 - smoothstep(12.0, 23.0, c)
		for r: float in [43.0, 68.0, 93.0]: h = maxf(h, _line(absf(c - r), 8.0) * smoothstep(0.10, 0.22, absf(angle_difference((p - cup).angle(), PI / 2))))
	if p.y > cup.y and p.y < 1000.0:  # the gutter that lets the rain out
		h = maxf(h, _line(absf(p.x - cup.x - sin((p.y - cup.y) * 0.021) * 16.0), 9.0) * smoothstep(1000.0, 960.0, p.y))
	for q: Vector2 in CUPS: h = maxf(h, 1.0 - smoothstep(9.0, 18.0, (p - q).length()))
	return h

func _sign(k: int, d: Vector2) -> float:
	var r := d.length()
	var h := 0.0
	match k:
		0: h = _spiral(d, 104.0, 33.0, 1.0, 0.8, 10.0)
		1:
			h = 1.0 - smoothstep(14.0, 24.0, r)
			for q: float in [50.0, 76.0, 102.0]: h = maxf(h, _line(absf(r - q), 9.0))
		2:  # a sun wheel
			h = maxf(_line(absf(r - 98.0), 10.0), _line(minf(absf(d.x), absf(d.y)), 9.0) if r < 98.0 else 0.0)
			h = maxf(h, 1.0 - smoothstep(9.0, 17.0, (d.abs() - Vector2(40, 40)).length()))
		3:  # chevrons
			if absf(d.x) < 100.0:
				var z := pingpong(d.x + 100.0, 50.0) * 1.1
				for q: float in [-88.0, -42.0, 4.0, 50.0]: h = maxf(h, _line(absf(d.y - q - z + 8.0) * 0.72, 9.0))
		4:  # arches one within another
			for q: float in [26.0, 54.0, 82.0, 108.0]:
				var e := Vector2(d.x, minf(d.y - 40.0, 0.0)).length()
				if d.y < 98.0: h = maxf(h, _line(absf(e - q), 9.0))
		5:  # cups and rings, one draining into the next
			for q: Vector3 in [Vector3(-38, -44, 60), Vector3(52, 46, 48)]:
				var e := (d - Vector2(q.x, q.y)).length()
				h = maxf(h, 1.0 - smoothstep(8.0, 16.0, e))
				var ring := q.z
				while ring > 20.0:
					h = maxf(h, _line(absf(e - ring), 7.5))
					ring -= 21.0
		6:
			for i in 13:
				var a := i * 2.39996
				h = maxf(h, 1.0 - smoothstep(6.0, 14.0 + (i % 3) * 3.0, (d - Vector2(cos(a), sin(a)) * sqrt(i / 13.0) * 105.0).length()))
		7:
			var top := d - Vector2(0, -34)
			h = maxf(_spiral(top, 66.0, 26.0, -1.0, 0.0, 8.0), _line(absf(d.x - sin(d.y * 0.05) * 9.0), 8.0) if d.y > 34.0 and d.y < 108.0 else 0.0)
	return h

func _row(j: int) -> void:
	var wob := FastNoiseLite.new()
	wob.frequency = 0.011
	var peck := FastNoiseLite.new()
	peck.frequency = 0.16
	for i in N:
		# a hand holding a hammerstone, not a compass
		var p := Vector2(i + 0.5, j + 0.5) + Vector2(wob.get_noise_2d(i, j), wob.get_noise_2d(i + 700, j)) * 7.0
		p += Vector2(peck.get_noise_2d(i, j), peck.get_noise_2d(i + 300, j)) * 2.6
		var h := _waystone(p) if i < N / 2 else _sign((j / 256) * 2 + (i - N / 2) / 256, Vector2(fposmod(p.x, 256.0), fposmod(p.y, 256.0)) - Vector2(128, 128))
		h *= 0.80 + 0.35 * peck.get_noise_2d(i * 0.9 + 90, j * 0.9)
		bytes[(j * N + i) * 2] = clampi(int(h * 255.0), 0, 255)
		bytes[(j * N + i) * 2 + 1] = clampi(int(_lichen(Vector2(i, j) / N, wob, peck) * 255.0), 0, 255)

func _lichen(p: Vector2, wob: FastNoiseLite, peck: FastNoiseLite) -> float:
	var best := 0.0
	for o: Array in [[7, 11, 0.95], [17, 12, 0.8], [38, 13, 0.7]]:
		var g: int = o[0]
		var q := p * g
		var a := p * TAU  # on a torus, so that the tile has no seam
		var frill := Vector2(peck.get_noise_3d(cos(a.x) * 26, sin(a.x) * 26, cos(a.y) * 26 + 90), peck.get_noise_3d(cos(a.y) * 26, sin(a.y) * 26, sin(a.x) * 26 + 300)) * 0.22
		var c := Vector2i(floori(q.x), floori(q.y))
		for y in range(c.y - 1, c.y + 2):
			for x in range(c.x - 1, c.x + 2):
				var u := posmod(x, g)
				var v := posmod(y, g)
				var h := hash(Vector3i(u, v, o[1]))
				if h % 100 > 58: continue
				var at := Vector2(x + 0.25 + float(h >> 8 & 0xFF) / 512.0, y + 0.25 + float(h >> 16 & 0xFF) / 512.0)
				var size := 0.20 + 0.32 * float(h >> 24 & 0xFF) / 255.0
				var d := (q + frill - at).length() / size
				if d < 1.0: best = maxf(best, (0.35 + 0.65 * float(h >> 4 & 0xFF) / 255.0) * smoothstep(1.0, 0.86, d) * (0.82 + 0.18 * d) * float(o[2]))
	return best
