class_name Megalith
## Stands the stones of a circle in a Site. The shapes are carved beforehand (tools/megaliths.gd) and shared
## by every circle, each stone with a turn, size, sign and weathering of its own.

## Earths and burnt stone rubbed into the five signs of the puzzle.
const PIGMENT: Array[Color] = [Color(0.62, 0.15, 0.07), Color(0.13, 0.30, 0.46), Color(0.22, 0.42, 0.16), Color(0.78, 0.50, 0.10), Color(0.80, 0.76, 0.66)]
## The rock in its hollows and on its faces, by WorldGen.rock_kind: ice country, dark teal, grey, scorched, red.
const DEEP: Array[Vector3] = [Vector3(0.12, 0.15, 0.21), Vector3(0.045, 0.075, 0.085), Vector3(0.125, 0.113, 0.098), Vector3(0.050, 0.040, 0.034), Vector3(0.25, 0.105, 0.060)]
const PALE: Array[Vector3] = [Vector3(0.50, 0.56, 0.66), Vector3(0.23, 0.33, 0.33), Vector3(0.52, 0.465, 0.375), Vector3(0.30, 0.24, 0.19), Vector3(0.62, 0.36, 0.22)]

static var _lib: MeshLibrary
static var _mats := {}

static func _library() -> MeshLibrary:
	if _lib == null: _lib = load("res://client/stones/menhirs.res")
	return _lib

static func _material(lm: Dictionary) -> ShaderMaterial:
	var kind := snappedf(lm.rock, 0.05)
	var turf := (lm.turf as Color).srgb_to_linear()
	var dirt := (lm.turf as Color).lerp(Color(0.78, 0.61, 0.36), 0.8).srgb_to_linear()
	var key := "%.2f/%s" % [kind, turf.to_html()]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/megalith.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		m.set_shader_parameter("rock_tex", preload("res://client/textures/rock.res"))
		m.set_shader_parameter("signs", preload("res://client/stones/signs.res"))
		var i := mini(int(kind * 4.0), 3)
		m.set_shader_parameter("deep", DEEP[i].lerp(DEEP[i + 1], kind * 4.0 - i))
		m.set_shader_parameter("pale", PALE[i].lerp(PALE[i + 1], kind * 4.0 - i))
		var snow := smoothstep(0.74, 0.90, lm.turf.b)
		var moss := Vector3(turf.r, turf.g, turf.b)
		m.set_shader_parameter("turf", moss * lerpf(0.55, 1.0, maxf(snow, smoothstep(0.75, 0.95, kind))))
		m.set_shader_parameter("earth", (Vector3(dirt.r, dirt.g, dirt.b) * 0.80).lerp(moss, maxf(snow, smoothstep(0.75, 0.95, kind))))
		m.set_shader_parameter("crust", 1.0 - 0.75 * smoothstep(0.60, 0.80, kind))
		_mats[key] = m
	return _mats[key]

## Stands one stone, solid in `body`. Returns it, for the site to wake when it bears a sign.
static func raise(site: Node3D, body: StaticBody3D, lm: Dictionary, b: Dictionary, i: int) -> MeshInstance3D:
	var lib := _library()
	var k: float = b.s.y / LandmarkGen.MENHIR[b.n].y
	var turn := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.tilt) * Basis(Vector3.BACK, b.roll)
	var mat := _material(lm)
	var m := MeshInstance3D.new()
	m.mesh = lib.get_item_mesh(b.n)
	m.material_override = mat
	m.transform = Transform3D(turn * k, b.p)
	m.set_instance_shader_parameter("phase", fposmod(i * 3.77 + float(lm.seed % 97), 41.0))
	if b.has("way"):
		m.set_instance_shader_parameter("cell", Vector4(0, 0, 0.5, 1.0))
	elif b.has("sign"):
		m.set_instance_shader_parameter("cell", Vector4(0.5 + 0.25 * (b.sign % 2), 0.25 * (b.sign / 2), 0.25, 0.25))
		if b.sign < PIGMENT.size(): m.set_instance_shader_parameter("pigment", PIGMENT[b.sign])
	site.add_child(m)
	var solid := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var pts: PackedVector3Array = lib.get_item_shapes(b.n)[0].points
	for j in pts.size(): pts[j] *= k
	hull.points = pts
	solid.shape = hull
	solid.transform = Transform3D(turn, b.p)
	body.add_child(solid)
	if not b.has("bare"):  # small stones packed round its foot, and earth trodden against them
		var foot := MeshInstance3D.new()
		foot.mesh = lib.get_item_mesh(LandmarkGen.MENHIR.size() + i % 3)
		foot.material_override = mat
		var size: Vector3 = b.s
		var at: Vector3 = b.p
		if b.has("fallen"):  # it lies along its own height
			size = Vector3(b.s.x, 1.0, b.s.y)
			at += turn.y * b.s.y * 0.5
		foot.transform = Transform3D(Basis(Vector3.UP, b.yaw) * Basis.from_scale(Vector3(size.x * 0.5 + 0.12, 0.9, size.z * 0.5 + 0.12)), Vector3(at.x, 0.0, at.z))
		foot.set_instance_shader_parameter("phase", float(i))
		foot.visibility_range_end = 120.0
		site.add_child(foot)
	return m

## The lid of the stone box that holds the chest's treasure: a rough capstone.
static func capstone(lm: Dictionary) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _library().get_item_mesh(LandmarkGen.KERB)
	m.material_override = _material(lm)
	m.scale = Vector3(0.42, 0.34, 1.15)
	return m

## A sign fills with pale, warm lichen, or goes back to sleep.
static func wake(m: MeshInstance3D, on: bool, slowly: bool) -> void:
	var from: float = m.get_meta("awake", 0.0)
	var to := 1.0 if on else 0.0
	if from == to: return
	m.set_meta("awake", to)
	if slowly:
		m.create_tween().tween_method(func(v: float) -> void: m.set_instance_shader_parameter("awake", v), from, to, 2.4 if on else 0.6).set_trans(Tween.TRANS_SINE)
	else:
		m.set_instance_shader_parameter("awake", to)
