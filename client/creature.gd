class_name Creature
extends Node3D
## Wildlife and foes, seen through the server's snapshots.

var kind := ""
var legs: Array[Node3D] = []
var body := Node3D.new()
var phase := randf() * 6.0
var bar := Sprite3D.new()
var hp := 1.0

func setup(k: String) -> void:
	kind = k
	add_child(body)
	match k:
		"deer": _beast(Color(0.70, 0.48, 0.30), 1.05, 0.95, 0.27, 0.5)
		"boar": _beast(Color(0.27, 0.20, 0.17), 0.62, 0.95, 0.38, 0.12)
		"wolf": _beast(Color(0.52, 0.54, 0.60), 0.78, 1.0, 0.27, 0.22)
		"grub": _grub(Color(0.80, 0.34, 0.28), 1.0)
		"brute": _grub(Color(0.30, 0.42, 0.66), 1.65)
		"sentinel": _sentinel()
	bar.texture = _bar_tex()
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	bar.modulate = Color(0.95, 0.30, 0.28)
	bar.pixel_size = 0.018
	bar.position.y = {"deer": 2.1, "boar": 1.5, "wolf": 1.6, "grub": 1.9, "brute": 3.0, "sentinel": 3.0}[k]
	bar.visible = false
	add_child(bar)

static var _tex: ImageTexture
static func _bar_tex() -> ImageTexture:
	if _tex == null:
		var i := Image.create(56, 5, false, Image.FORMAT_RGBA8)
		i.fill(Color.WHITE)
		_tex = ImageTexture.create_from_image(i)
	return _tex

func _mesh(p: Node3D, st: SurfaceTool, mat: Material = null) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Meshes.finish(st, mat if mat else Meshes.plain())
	p.add_child(m)

func _leg(p: Vector3, h: float, r: float, c: Color) -> void:
	var l := Node3D.new()
	l.position = p
	body.add_child(l)
	var st := Meshes.begin()
	if kind in ["deer", "boar", "wolf"]:  # haunch, knee, hock, hoof
		var back := -1.0 if p.z < 0.0 else 0.4
		Foliage.tube(st, [Vector3(-p.x * 0.35, 0.16, 0), Vector3(0, -h * 0.10, 0.02), Vector3(0, -h * 0.46, 0.05), Vector3(0, -h * 0.60, 0.05 * back), Vector3(0, -h * 0.92, 0.02), Vector3(0, -h, 0.03)], [r * 1.9, r * 1.5, r * 0.72, r * 0.62, r * 0.50, r * 0.72], c, 7)
	else:
		Meshes.rod(st, Vector3(0, 0.08, 0), Vector3(0, -h, 0), r, r * 0.6, c, 6)
	_mesh(l, st)
	legs.append(l)

func _beast(c: Color, h: float, length: float, girth: float, neck: float) -> void:
	var st := Meshes.begin()
	var y := h + girth * 0.4
	# rump, sagging belly, deep chest, shoulders: one body, not a balloon
	var heavy := 1.22 if kind == "boar" else 1.0
	var spine := [[-0.62, 0.02, 0.25], [-0.55, 0.04, 0.72], [-0.36, 0.05, 0.94], [-0.05, -0.02, 0.90], [0.28, 0.0, 1.0 * heavy], [0.50, 0.07, 0.86 * heavy], [0.66, 0.12, 0.50]]
	var pts := []
	var radii := []
	for r: Array in spine:
		pts.append(Vector3(0, y + r[1] * girth * 2.2, r[0] * length))
		radii.append(r[2] * girth)
	Foliage.tube(st, pts, radii, c, 12)
	for e: int in [0, 6]:
		Meshes.blob(st, pts[e], Vector3.ONE * radii[e], c, 0.0, 1)
	var hd := Vector3(0, y + neck + 0.1, length * 0.62 + 0.18)
	Meshes.rod(st, Vector3(0, y + 0.05, length * 0.42), hd, girth * 0.62, girth * 0.42, c, 8)
	Meshes.blob(st, hd, Vector3(0.17, 0.17, 0.22), c, 0.03, 1)
	Meshes.rod(st, hd + Vector3(0, -0.03, 0.1), hd + Vector3(0, -0.08, 0.36), 0.12, 0.075, c.lightened(0.18), 7)
	for s: float in [-1.0, 1.0]:
		Meshes.rod(st, hd + Vector3(0.09 * s, 0.1, -0.05), hd + Vector3(0.17 * s, 0.33, -0.09), 0.06, 0.01, c.darkened(0.15), 5)
		Meshes.blob(st, hd + Vector3(0.12 * s, 0.05, 0.13), Vector3.ONE * 0.032, Color(0.1, 0.08, 0.08), 0, 1)
		if kind == "deer":
			Meshes.rod(st, hd + Vector3(0.05 * s, 0.14, 0), hd + Vector3(0.24 * s, 0.62, -0.1), 0.022, 0.012, Color(0.9, 0.84, 0.70), 5)
			Meshes.rod(st, hd + Vector3(0.17 * s, 0.42, -0.06), hd + Vector3(0.34 * s, 0.56, 0.1), 0.016, 0.008, Color(0.9, 0.84, 0.70), 5)
		if kind == "boar":
			Meshes.rod(st, hd + Vector3(0.08 * s, -0.09, 0.28), hd + Vector3(0.14 * s, 0.08, 0.36), 0.025, 0.004, Color(0.95, 0.92, 0.84), 5)
	if kind == "boar":  # bristling crest, and pale swirls along the flank
		for i in 13:
			var u := i / 12.0
			var p := Vector3(0, y + 0.36 - 0.10 * absf(u - 0.35), length * lerpf(0.62, -0.50, u))
			Meshes.rod(st, p, p + Vector3(0.03 * (i % 3 - 1), 0.24 - 0.12 * u, -0.12), 0.055, 0.004, Color(0.13, 0.09, 0.09), 5)
		for s: float in [-1.0, 1.0]:
			for i in 9:
				var a := i * 0.62
				var r := 0.05 + i * 0.018
				Meshes.blob(st, Vector3(s * girth * 0.97, y + sin(a) * r, -0.12 + cos(a) * r), Vector3(0.012, 0.028, 0.028), Color(0.72, 0.60, 0.44), 0, 0)
	var tail := Vector3(0, y + 0.08, -length * 0.6)
	Meshes.rod(st, tail, tail + (Vector3(0, -0.12, -0.5) if kind == "wolf" else Vector3(0, -0.12, -0.12)), 0.08 if kind == "wolf" else 0.04, 0.03, c.lightened(0.1), 6)
	_mesh(body, st)
	for z: float in [length * 0.4, -length * 0.4]:
		for s: float in [-1.0, 1.0]:
			_leg(Vector3(girth * 0.55 * s, h, z), h, 0.075, c.darkened(0.2))

func _grub(c: Color, k: float) -> void:
	var st := Meshes.begin()
	Meshes.blob(st, Vector3(0, 0.72, 0) * k, Vector3(0.27, 0.32, 0.24) * k, c, 0.05, 2)
	Meshes.blob(st, Vector3(0, 0.62, 0.05) * k, Vector3(0.22, 0.22, 0.22) * k, c.lightened(0.35), 0.03, 1)
	var hd := Vector3(0, 1.22, 0.06) * k
	Meshes.blob(st, hd, Vector3(0.29, 0.25, 0.27) * k, c, 0.05, 2, 3)
	Meshes.rod(st, hd + Vector3(0, -0.04, 0.18) * k, hd + Vector3(0, -0.06, 0.38) * k, 0.15 * k, 0.12 * k, c.lightened(0.15), 8)
	for s: float in [-1.0, 1.0]:
		Meshes.rod(st, hd + Vector3(0.2 * s, 0.05, 0) * k, hd + Vector3(0.62 * s, 0.26, -0.08) * k, 0.1 * k, 0.01, c, 5)
		Meshes.blob(st, hd + Vector3(0.13 * s, 0.09, 0.21) * k, Vector3.ONE * 0.055 * k, Color(1.0, 0.9, 0.35), 0, 1)
		Meshes.rod(st, Vector3(0.24 * s, 0.9, 0) * k, Vector3(0.44 * s, 0.5, 0.2) * k, 0.07 * k, 0.055 * k, c, 6)
	Meshes.rod(st, hd + Vector3(0, 0.2, 0) * k, hd + Vector3(0, 0.44, -0.04) * k, 0.06 * k, 0.005, Color(0.95, 0.90, 0.78), 6)
	Meshes.rod(st, Vector3(0.44, 0.4, 0.2) * k, Vector3(0.5, 1.15, 0.42) * k, 0.045 * k, 0.1 * k, Meshes.WOOD2, 6)
	Meshes.rod(st, Vector3(0, 0.38, 0) * k, Vector3(0, 0.6, 0) * k, 0.29 * k, 0.24 * k, Color(0.60, 0.46, 0.30), 8)
	_mesh(body, st)
	for s: float in [-1.0, 1.0]:
		_leg(Vector3(0.13 * s, 0.42, 0) * k, 0.40 * k, 0.09 * k, c.darkened(0.1))

func _sentinel() -> void:
	var st := Meshes.begin()
	var c := Color(0.52, 0.50, 0.48)
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 1.35, 0)), Vector3(0.95, 0.95, 0.65), c)
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.78, 0)), Vector3(0.6, 0.3, 0.45), c.darkened(0.2))
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 2.08, 0.05)), Vector3(0.52, 0.45, 0.5), c.lightened(0.1))
	for s: float in [-1.0, 1.0]:
		Meshes.box(st, Transform3D(Basis(Vector3(0, 0, 1), 0.12 * s), Vector3(0.72 * s, 1.15, 0.05)), Vector3(0.34, 1.2, 0.38), c)
		Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0.78 * s, 0.5, 0.05)), Vector3(0.46, 0.4, 0.5), Color(0.80, 0.64, 0.36))
	_mesh(body, st)
	st = Meshes.begin()
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 2.1, 0.31)), Vector3(0.32, 0.12, 0.04), Color(0.36, 0.86, 1.0))
	Meshes.box(st, Transform3D(Basis(Vector3(0, 0, 1), PI / 4), Vector3(0, 1.4, 0.33)), Vector3(0.26, 0.26, 0.04), Color(0.36, 0.86, 1.0))
	_mesh(body, st, Meshes.glowing())
	for s: float in [-1.0, 1.0]:
		_leg(Vector3(0.24 * s, 0.68, 0), 0.66, 0.2, c.darkened(0.15))

func animate(dt: float, act: int, speed: float, health: float) -> void:
	phase += dt * (1.5 + speed * 2.3)
	var amp := clampf(speed * 0.22, 0.0, 0.8)
	for i in legs.size():
		var side := 1.0 if (i == 0 or i == 3) else -1.0
		legs[i].rotation.x = sin(phase) * amp * side
	body.position.y = absf(cos(phase)) * amp * 0.10
	# leaning back is the tell before a strike
	body.rotation.x = lerpf(body.rotation.x, -0.42 if act == 2 else 0.0, 1.0 - exp(-dt * (9.0 if act == 2 else 22.0)))
	hp = health
	bar.visible = hp < 0.999
	bar.scale.x = maxf(hp, 0.02)
