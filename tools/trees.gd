extends SceneTree
## Grows palms, bamboo and snags (tools/arbor.gd) into client/trees/; the other trees are premade (tools/adopt.gd). One file for each
## variant, holding its mesh for close up and, as "lods", four lighter ones for further off.
## Paint the twigs first (tools/leaves.gd): this reads their outlines.
## godot --headless --path . -s tools/trees.gd -- [--only palm,snag]

const BROWN := Color(0.52, 0.43, 0.34)

func _init() -> void:
	var a := Args.parse()
	var only := Args.one(a, "only", "")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Foliage.GROWN))
	var work := []
	for kind: String in Foliage.TREES:
		if has_method("_" + kind) and (only == "" or kind in only.split(",")):
			for v: int in Foliage.VARIANTS.get(kind, 1): work.append([kind, v])
	for kind: String in Foliage.TREES:
		if has_method("_" + kind) and Foliage.TREES[kind]: _outline(Foliage.TREES[kind])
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

func _snag(a: Arbor, v: int) -> float:  # what the fire left
	a.tint = Color(0.23, 0.20, 0.19)
	var tall: float = [5.0, 3.4][v]
	a.stem([Vector3(0, -0.5, 0), Vector3(0, 0.2, 0), Vector3(0.25, tall * 0.5, 0.1), Vector3(-0.1, tall, 0)], [0.62, 0.36, 0.22, 0.05], 0.4)
	var pts := PackedVector3Array()
	for i in 6: _pad(a, pts, Vector3(cos(i * 2.4) * 1.3, tall * (0.55 + 0.09 * i), sin(i * 2.4) * 1.3), Vector3(0.5, 0.8, 0.5), 5)
	a.grow(pts, 2.2, 0.35, 0.22, 0.16)
	a.swell(0.024)
	return 0.36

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
