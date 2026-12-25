extends SceneTree
## Grows every tree and bush of the world (tools/arbor.gd) into client/trees/: one file for each
## variant, holding its mesh for close up and, as "lods", four lighter ones for further off.
## Paint the twigs first (tools/leaves.gd): this reads their outlines.
## godot --headless --path . -s tools/trees.gd -- [--only oak,pine]

const BROWN := Color(0.52, 0.43, 0.34)

func _init() -> void:
	var a := Args.parse()
	var only := Args.one(a, "only", "")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Foliage.GROWN))
	var work := []
	for kind: String in Foliage.TREES:
		if only == "" or kind in only.split(","):
			for v: int in Foliage.VARIANTS.get(kind, 1): work.append([kind, v])
	for n: String in Foliage.TWIGS: _outline(n)
	var grown := {}
	var lock := Mutex.new()
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var g := _grow(work[i][0], work[i][1])
		lock.lock()
		grown[i] = g
		lock.unlock(), work.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(group)
	for i in work.size(): _save("%s%d" % work[i], grown[i])
	quit()

func _save(name: String, g: Array) -> void:
	var near: ArrayMesh = Arbor.mesh(g[1][0])
	var lods: Array[ArrayMesh] = []
	for l in range(1, g[1].size()): lods.append(Arbor.mesh(g[1][l]))
	near.set_meta("lods", lods)
	var path := Foliage.GROWN + name + ".res"
	ResourceSaver.save(near, path, ResourceSaver.FLAG_COMPRESS)
	var says := "%s: %d twigs, %d kB; triangles" % [name, g[0].cards.size(), FileAccess.get_file_as_bytes(path).size() / 1024]
	for b: Array in g[1]: says += " %d+%d" % [b[0].i.size() / 3, b[1].i.size() / 3]
	print(says)

var rects := {}

## Where in each cell there is anything to see, so that cards aren't mostly air.
func _outline(n: String) -> void:
	var im: Image = (load("res://client/textures/leaf_%s.res" % n) as Texture2D).get_image()
	im.decompress()
	rects[n] = []
	for c: Rect2 in Foliage.TWIGS[n].cells:
		var part := im.get_region(Rect2i(c.position * im.get_width(), c.size * im.get_width()))
		for y in part.get_height():
			for x in part.get_width():
				if part.get_pixel(x, y).a < 0.4: part.set_pixel(x, y, Color(0, 0, 0, 0))
		var r := Rect2(part.get_used_rect()).grow(2.0).intersection(Rect2(Vector2.ZERO, part.get_size()))
		rects[n].append(Rect2(c.position + r.position / im.get_width(), r.size / im.get_width()))

func _grow(kind: String, v: int) -> Array:
	var a := Arbor.new(kind, hash("%s#%d" % [kind, v]))
	a.pic = Foliage.TREES[kind]
	if a.pic:
		a.rects = rects[a.pic]
		a.wide = Foliage.TWIGS[a.pic].wide
	var lobes: float = call("_" + kind, a, v)
	return [a, range(Foliage.STEPS.size() + 1).map(func(l: int) -> Array: return a.shape(l, lobes))]

# ---------------------------------------------------------------- crowns

## Points through a pad of leaves, more of them towards its skin.
static func _pad(a: Arbor, out: PackedVector3Array, c: Vector3, r: Vector3, n: int) -> void:
	for i in n:
		var d := Vector3(a.rng.randfn(), a.rng.randfn(), a.rng.randfn()).normalized()
		out.append(c + d * r * pow(a.rng.randf(), 0.42))

## A crown of separate pads set over a dome, with sky between them.
static func _dome(a: Arbor, c: Vector3, r: Vector3, pads: int, size: float, flat: float, dense: float, floor_ := -0.35) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in pads:
		var y := lerpf(1.0, floor_, (i + 0.5) / pads)
		var turn := i * 2.39996 + a.rng.randf_range(-0.35, 0.35)
		var s := sqrt(maxf(0.0, 1.0 - y * y))
		var k := a.rng.randf_range(0.74, 1.04)
		var big := size * a.rng.randf_range(0.72, 1.22)
		_pad(a, out, c + Vector3(cos(turn) * s, y, sin(turn) * s) * r * k, Vector3(big, big * flat, big), int(dense * big * big))
	_pad(a, out, c, r * 0.62, int(dense * r.x * 0.9))
	return out

static func _bent(a: Arbor, tall: float, by: float, cuts: Array) -> Array:
	var bend := Vector3(a.rng.randf_range(-by, by), 0, a.rng.randf_range(-by, by))
	return cuts.map(func(c: Array) -> Vector3: return Vector3(0, c[0] * tall if c[0] > 0.0 else c[0], 0) + bend * c[1])

func _oak(a: Arbor, v: int) -> float:
	a.top = Color(0.62, 0.76, 0.24); a.low = Color(0.24, 0.45, 0.14)
	a.tint = BROWN
	var tall: float = [5.2, 4.3, 6.6][v]
	a.stem(_bent(a, tall, 0.55, [[-0.7, 0.0], [0.03, 0.0], [0.17, 0.15], [0.42, 0.7], [0.68, 1.0]]), [0.95, 0.58, 0.40, 0.34, 0.27], 0.60)
	var r: Vector3 = [Vector3(3.9, 2.7, 3.9), Vector3(4.2, 2.2, 4.2), Vector3(3.2, 3.3, 3.2)][v]
	a.grow(_dome(a, Vector3(0, tall + 0.55, 0), r, [15, 15, 16][v], 1.45, 0.62, 120.0), 2.2, 0.33, 0.26, 0.05)
	a.swell(0.0075)
	a.leaf([0, 1, 2, 3], 0.022, 0.21, 0.85, 0.75, 1.0)
	a.light(Vector3(0, tall - 0.4, 0))
	return 0.42

func _maple(a: Arbor, v: int) -> float:
	a.top = [Color(1.0, 0.62, 0.17), Color(1.0, 0.80, 0.27)][v]; a.low = [Color(0.76, 0.25, 0.10), Color(0.84, 0.45, 0.13)][v]
	a.tint = Color(0.50, 0.44, 0.38)
	var tall: float = [5.2, 4.3][v]
	a.stem(_bent(a, tall, 0.4, [[-0.7, 0.0], [0.03, 0.0], [0.17, 0.15], [0.42, 0.7], [0.80, 1.0]]), [0.85, 0.50, 0.35, 0.29, 0.22], 0.56)
	a.grow(_dome(a, Vector3(0, tall + 0.6, 0), Vector3(3.1, 3.0, 3.1) if v == 0 else Vector3(3.4, 2.7, 3.4), 16, 1.30, 0.72, 120.0, -0.55), 2.0, 0.34, 0.17, 0.10)
	a.swell(0.0070)
	a.leaf([0, 1, 2, 3], 0.022, 0.21, 0.75, 0.75, 1.0)
	a.light(Vector3(0, tall - 0.2, 0))
	return 0.34

func _cherry(a: Arbor, v: int) -> float:  # low and wide, more flower than tree
	a.top = Color(1.0, 0.86, 0.92) if v != 1 else Color(1.0, 0.98, 0.97); a.low = Color(1.0, 0.55, 0.60) if v != 1 else Color(1.0, 0.76, 0.76)
	a.tint = Color(0.44, 0.33, 0.31)
	var tall: float = [4.4, 5.4, 3.6][v]
	a.stem(_bent(a, tall, 0.8, [[-0.7, 0.0], [0.03, 0.0], [0.2, 0.25], [0.45, 0.8], [0.62, 1.0]]), [0.78, 0.42, 0.29, 0.25, 0.21], 0.62)
	a.grow(_dome(a, Vector3(0, tall * 0.98, 0), Vector3(3.9, 1.75, 3.9), 17, 1.25, 0.50, 130.0, -0.05), 2.3, 0.32, 0.22, 0.08)
	a.swell(0.0070)
	a.leaf([0, 1, 2, 3], 0.022, 0.19, 0.70, 0.8, 1.0)
	a.light(Vector3(0, tall * 0.55, 0), 0.7)
	return 0.30

func _cypress(a: Arbor, v: int) -> float:  # stands in the water on a fluted foot, with knees around it and moss on every limb
	a.top = Color(0.58, 0.70, 0.30); a.low = Color(0.24, 0.38, 0.17)
	a.tint = Color(0.58, 0.51, 0.43)
	var tall: float = [12.0, 9.5, 14.5][v]
	a.stem(_bent(a, 1.0, 0.6, [[-1.6, 0.0], [0.5, 0.0], [1.9, 0.1], [3.6, 0.4], [tall * 0.65, 1.0], [tall, 0.8]]), [2.2, 1.22, 0.70, 0.48, 0.32, 0.05], 0.52)
	for i in 9:
		var t := i * 2.4 + a.rng.randf()
		var p := Vector3(cos(t), 0, sin(t)) * a.rng.randf_range(2.1, 3.9)
		var up := a.rng.randf_range(0.35, 1.25)
		a.limbs.append([[p + Vector3(0, -1.6, 0), p + Vector3(0, up * 0.4, 0), p + Vector3(0.05, up * 0.8, 0.02), p + Vector3(0.06, up, 0.04)], [0.36, 0.20, 0.12, 0.03]])
	var pts := PackedVector3Array()
	for i in 17:  # shelves of leaves, one above the other
		var u := i / 16.0
		var t := i * 2.4 + a.rng.randf_range(-0.3, 0.3)
		var reach := lerpf(3.3, 0.7, pow(u, 1.4)) * a.rng.randf_range(0.8, 1.15)
		var big := lerpf(1.80, 0.95, u)
		_pad(a, pts, Vector3(cos(t) * reach, tall * lerpf(0.56, 1.02, u) + 0.5, sin(t) * reach), Vector3(big, big * 0.30, big), int(130 * big * big))
	a.grow(pts, 2.4, 0.30, 0.18, 0.03)
	a.swell(0.0070)
	a.leaf([0, 1], 0.020, 0.13, 0.95, 0.50, 0.85)
	for c: Dictionary in a.cards: c.y = (c.y + Vector3(0, -0.12, 0)).normalized() * c.y.length()
	for k in a.at.size():  # moss, wherever a bough runs level
		if a.from[k] < 0 or a.thick[k] < 0.012 or a.thick[k] > 0.09 or a.rng.randf() > 0.30: continue
		var d := (a.at[k] - a.at[a.from[k]]).normalized()
		if absf(d.y) < 0.75: a.twig(a.at[k], Vector3(0, -1, 0), d.cross(Vector3.UP) + d * a.rng.randf_range(-0.8, 0.8), 2 + a.rng.randi() % 2, a.rng.randf_range(0.5, 1.0), a.rng.randf_range(1.6, 3.4), Color(1.10, 1.02, 1.55))
	a.light(Vector3(0, tall * 0.70, 0))
	return 0.62

func _shrub(a: Arbor, v: int) -> float:
	a.top = Color(0.48, 0.66, 0.24); a.low = Color(0.15, 0.34, 0.12)
	a.tint = Color(0.46, 0.38, 0.30)
	for i in 5:
		var t := i * 2.4
		var d := Vector3(cos(t), 0, sin(t))
		a.stem([d * 0.05 + Vector3(0, -0.2, 0), d * 0.12 + Vector3(0, 0.15, 0), d * 0.30 + Vector3(0, 0.40, 0)], [0.035, 0.028, 0.018], 0.45)
	var pts := PackedVector3Array()
	for i in 6:
		var t := i * 2.4 + v
		_pad(a, pts, Vector3(cos(t) * 0.48, 0.45 + 0.13 * (i % 3), sin(t) * 0.48), Vector3(0.44, 0.38, 0.44), 100)
	a.grow(pts, 1.2, 0.15, 0.25, 0.08, 0.10)
	a.swell(0.0045)
	a.leaf([0, 1, 2, 3], 0.012, 0.085, 0.8, 0.75, 0.62)
	a.light(Vector3(0, 0.25, 0))
	return 0.0

func _berry(a: Arbor, _v: int) -> float:  # the same bush, hung with bunches of berries
	_shrub(a, 1)
	var outer := a.cards.filter(func(c: Dictionary) -> bool: return c.end > 0.35 and c.p.y > 0.3)
	for i in 17:
		var c: Dictionary = outer[(i * 7) % outer.size()]
		for k in a.rng.randi_range(4, 7):
			var red := Color(0.90, 0.16, 0.10).lerp(Color(1.0, 0.38, 0.14), a.rng.randf())
			a.beads.append([c.p + c.y * 0.30 + Vector3(a.rng.randfn(), a.rng.randfn() - 0.6, a.rng.randfn()) * 0.030, a.rng.randf_range(0.019, 0.026), red])
	return 0.0

func _snag(a: Arbor, v: int) -> float:  # what the fire left
	a.tint = Color(0.23, 0.20, 0.19)
	var tall: float = [5.0, 3.4][v]
	a.stem([Vector3(0, -0.5, 0), Vector3(0, 0.2, 0), Vector3(0.25, tall * 0.5, 0.1), Vector3(-0.1, tall, 0)], [0.62, 0.36, 0.22, 0.05], 0.4)
	var pts := PackedVector3Array()
	for i in 6: _pad(a, pts, Vector3(cos(i * 2.4) * 1.3, tall * (0.55 + 0.09 * i), sin(i * 2.4) * 1.3), Vector3(0.5, 0.8, 0.5), 5)
	a.grow(pts, 2.2, 0.35, 0.22, 0.16)
	a.swell(0.024)
	return 0.36

func _pine(a: Arbor, v: int) -> float:  # whorls of boughs that sag from the trunk and lift again at the tip
	a.top = Color(0.38, 0.56, 0.27); a.low = Color(0.17, 0.33, 0.19)
	a.tint = Color(0.47, 0.37, 0.29)
	var tall: float = [11.0, 8.5, 13.0][v]
	a.stem([Vector3(0, -0.6, 0), Vector3(0, 0.2, 0), Vector3(0.05, tall * 0.5, 0), Vector3(0, tall, 0)], [0.55, 0.29, 0.17, 0.02], 1.0)
	var y := tall * 0.13
	var i := 0
	while y < tall * 0.985:
		var u := y / tall
		var r := 2.85 * pow(1.0 - u, 0.78) * a.rng.randf_range(0.86, 1.10) + 0.12
		var n := 6 if u < 0.7 else 5
		for k in n:
			var t := TAU * (k + a.rng.randf_range(-0.2, 0.2)) / n + i * 1.1
			var d := Vector3(cos(t), 0, sin(t))
			var l := r * a.rng.randf_range(0.80, 1.08)
			var sag := lerpf(0.42, -0.42, smoothstep(0.0, 0.95, u)) * a.rng.randf_range(0.8, 1.2)
			var pts := []
			var radii := []
			for s in 7:
				var q := s / 6.0
				pts.append(Vector3(0, y, 0) + d * l * q * (1.0 - 0.06 * q) + Vector3(0, -sag * l * (q - 0.42 * q * q * q), 0))
				radii.append(lerpf(0.012 + 0.018 * l, 0.004, q))
			a.limbs.append([pts, radii])
			var steps := maxi(3, int(l / 0.19))
			for s in steps:
				var q := lerpf(0.04, 0.98, (s + 0.5) / steps)
				var f := q * 6.0
				var p: Vector3 = pts[int(f)].lerp(pts[mini(int(f) + 1, 6)], fposmod(f, 1.0))
				var ahead: Vector3 = (pts[mini(int(f) + 1, 6)] - pts[int(f)]).normalized()
				var side := ahead.cross(Vector3.UP).normalized() * (1.0 if s % 2 else -1.0)
				var size := lerpf(1.10, 0.75, q) * clampf(l * 0.75, 0.50, 1.10)
				var up := (Vector3.UP + d * 0.25 + Vector3(a.rng.randfn(), a.rng.randfn(), a.rng.randfn()) * 0.28).normalized()
				a.twig(p, ahead * 0.75 + side * 0.80 + Vector3(0, -0.10, 0), up, a.rng.randi() % 4, size * a.rng.randf_range(0.85, 1.1))
				if s % 2 == 0 and u < 0.85:  # and a curtain hanging under it
					a.twig(p, ahead * 0.55 - side * 0.35 + Vector3(0, -0.75, 0), d.cross(Vector3.UP) + d * a.rng.randf_range(-0.9, 0.9), a.rng.randi() % 4, size * 0.80)
			a.twig(pts[5], pts[6] - pts[5] + Vector3(0, 0.05, 0), Vector3.UP + d * a.rng.randf_range(-0.2, 0.6), a.rng.randi() % 4, clampf(l * 0.55, 0.45, 0.95))
		y += lerpf(0.46, 0.30, u)
		i += 1
	for k in 9:
		var out := Vector3(cos(k * 2.4), 0, sin(k * 2.4))
		a.twig(Vector3(0, tall - 0.42 - 0.13 * k, 0), Vector3(0, 1, 0) + out * 0.05 * k, out, k % 4, 0.85)
		a.cards[-1].keep = true
	a.light(Vector3(0, tall * 0.30, 0), 0.8)
	return 0.26

func _palm(a: Arbor, v: int) -> float:
	a.tint = Color(0.60, 0.48, 0.36)
	var tall: float = [8.5, 6.2][v]
	var lean := Vector3(1.3, 0, 0.4) if v else Vector3(0.5, 0, -0.3)
	var pts := []
	var radii := []
	for i in 41:  # a ring for every frond that has fallen
		var u := i / 40.0
		pts.append(Vector3(0, -0.5 + (tall + 0.5) * u, 0) + lean * u * u)
		radii.append(lerpf(0.29, 0.18, pow(u, 0.6)) + 0.022 * (i % 2) + 0.16 * smoothstep(0.12, 0.0, u) + 0.05 * smoothstep(0.90, 1.0, u))
	a.limbs.append([pts, radii])
	var head: Vector3 = pts[40]
	for i in 34:  # the youngest stand up in the middle, the oldest hang against the trunk
		var u := i / 33.0
		var t := i * 2.39996
		var d := Vector3(cos(t), 0, sin(t))
		var l := lerpf(2.9, 4.3, smoothstep(0.0, 0.35, u)) * a.rng.randf_range(0.92, 1.06)
		var rise := lerpf(1.45, -0.65, pow(u, 0.95))
		var c := Curve3D.new()
		var way := (d * cos(rise) + Vector3(0, sin(rise), 0))
		c.add_point(head + d * 0.10, Vector3.ZERO, way * l * 0.45)
		c.add_point(head + d * 0.10 + way * l * 0.80 + Vector3(0, -l * (0.12 + 0.30 * cos(rise)), 0), -way.lerp(Vector3(0, -1, 0), 0.15 + 0.50 * cos(rise)) * l * 0.34, Vector3.ZERO)
		var g := Color(0.60, 0.72, 0.28).lerp(Color(0.26, 0.44, 0.16), smoothstep(0.0, 0.75, u))
		if i > 30: g = Color(0.58, 0.46, 0.25)
		a.strips.append({"curve": c, "half": lerpf(0.62, 0.86, smoothstep(0.0, 0.3, u)), "cell": i % 2, "tint": g * a.rng.randf_range(0.90, 1.08)})
	for i in 14:
		var t := i * 2.4
		a.beads.append([head + Vector3(cos(t) * 0.26, -0.28 - 0.05 * (i % 4), sin(t) * 0.26), 0.085, Color(0.62, 0.52, 0.22).lerp(Color(0.72, 0.42, 0.18), a.rng.randf())])
	return 0.0

func _bamboo(a: Arbor, v: int) -> float:  # a stand of canes
	a.top = Color(0.62, 0.76, 0.28); a.low = Color(0.20, 0.38, 0.12)
	a.tint = Color(0.52, 0.64, 0.28)
	for i in 17:
		var t := i * 2.4 + a.rng.randf()
		var foot := Vector3(cos(t), 0, sin(t)) * 0.44 * sqrt(i + 0.3)
		var tall := a.rng.randf_range(6.5, 10.5) * (0.85 if v == 1 else 1.0)
		var lean := (foot * 0.42 + Vector3(a.rng.randf_range(-0.5, 0.5), 0, a.rng.randf_range(-0.5, 0.5))) * 1.1
		var on := func(u: float) -> Vector3: return foot + Vector3(0, -0.4 + (tall + 0.4) * (u - 0.05 * u * u * u), 0) + lean * u * u * (0.6 + 0.7 * u)
		var pts := []
		var radii := []
		var n := 24
		for k in n:  # a swollen ring at every joint
			var u := float(k) / n
			var r := lerpf(0.052, 0.012, pow(u, 1.4))
			for e: Array in [[0.0, 1.16], [0.10, 0.97], [0.90, 1.0]]:
				pts.append(on.call(u + e[0] / n))
				radii.append(r * e[1])
		a.limbs.append([pts, radii])
		for k in range(6, n):  # two branches at a joint, on alternate sides, bowed by their leaves
			var u := float(k) / n
			var side := PI * k + a.rng.randf_range(-0.5, 0.5) + i
			for z in 2:
				var w := side + (z - 0.5) * 1.1
				var d := Vector3(cos(w), 0, sin(w))
				var p: Vector3 = on.call(u)
				var l := lerpf(0.75, 0.30, absf(u - 0.55) * 2.0) * a.rng.randf_range(0.7, 1.1)
				var q := p + d * l + Vector3(0, l * 0.55, 0)
				a.limbs.append([[p, p.lerp(q, 0.5) + Vector3(0, 0.04, 0), q], [0.008, 0.006, 0.004]])
				a.twig(p.lerp(q, 0.45), d + Vector3(a.rng.randf_range(-0.4, 0.4), 0.05, a.rng.randf_range(-0.4, 0.4)), Vector3.UP + d.rotated(Vector3.UP, 1.5) * a.rng.randf_range(-1.6, 1.6), a.rng.randi() % 4, a.rng.randf_range(0.75, 1.0))
				a.twig(q, d + Vector3(0, -0.45, 0), Vector3.UP + d.rotated(Vector3.UP, 1.5) * a.rng.randf_range(-1.6, 1.6), a.rng.randi() % 4, a.rng.randf_range(0.85, 1.1))
	a.light(Vector3(0, 4.5, 0), 0.8)
	return 0.0
