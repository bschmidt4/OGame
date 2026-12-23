class_name Air
extends Node3D
## What drifts past: pollen over meadows, snow, blown sand, embers, fireflies, and low mist.

var settled := false
var kinds := {}

func _ready() -> void:
	#           count, life, size, speed, gravity, spread box, colour, glow
	_add("pollen", 34, 7.0, 0.035, 0.35, Vector3(0.1, 0.04, 0), Vector3(16, 4, 16), Color(1.0, 0.98, 0.75), 1.3)
	_add("snow", 220, 6.0, 0.05, 0.5, Vector3(0.5, -1.3, 0.2), Vector3(18, 9, 18), Color(0.95, 0.97, 1.0), 1.0)
	_add("sand", 90, 2.2, 0.035, 6.0, Vector3(3.0, -0.1, 1.5), Vector3(20, 2.5, 20), Color(1.0, 0.88, 0.62), 0.9)
	_add("ember", 90, 5.0, 0.055, 0.9, Vector3(0.4, 0.55, 0.2), Vector3(22, 6, 22), Color(1.0, 0.50, 0.10), 5.0)
	_add("firefly", 60, 6.0, 0.06, 0.4, Vector3(0, 0.05, 0), Vector3(18, 3, 18), Color(0.35, 0.95, 1.0), 4.0)
	_add("mist", 16, 16.0, 26.0, 0.6, Vector3(0.05, 0, 0.02), Vector3(75, 2, 75), Color.WHITE, 1.0)

func _add(n: String, count: int, life: float, size: float, speed: float, gravity: Vector3, box: Vector3, col: Color, glow: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.preprocess = life
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3(1, 0.2, 0.4)
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = gravity * 0.3
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var g := Gradient.new()  # fade in and out, never pop
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	m.albedo_color = Color(col.r * glow, col.g * glow, col.b * glow)
	m.disable_fog = n != "sand"
	if n == "mist":
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 7.0
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 6.0
		m.distance_fade_max_distance = 38.0
	var q := QuadMesh.new()
	q.size = Vector2(size, size) if n != "mist" else Vector2(size * 1.7, size * 0.42)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	kinds[n] = [p, m]

## The mist a waterfall throws up at its foot.
static func spray(at: Vector3, half: float, drop: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at + Vector3(0, 0.3, 0)
	p.amount = clampi(int(half * drop * 0.35), 8, 40)
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(half * 0.8, 0.3, half * 0.8)
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.2 + drop * 0.10
	p.gravity = Vector3(0.3, -0.5, 0.2)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0)])
	p.color_ramp = g
	if _spray == null:
		_spray = StandardMaterial3D.new()
		_spray.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spray.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spray.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_spray.vertex_color_use_as_albedo = true
		_spray.albedo_texture = _soft()
		_spray.proximity_fade_enabled = true
		_spray.proximity_fade_distance = 1.5
	var q := QuadMesh.new()
	q.size = Vector2.ONE * clampf(1.4 + drop * 0.14, 1.6, 4.5)
	q.material = _spray
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static var _spray: StandardMaterial3D
static var _blob: ImageTexture
static func _soft() -> ImageTexture:
	if _blob == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				im.set_pixel(x, y, Color(1, 1, 1, pow(maxf(1.0 - r, 0.0), 1.6)))
		_blob = ImageTexture.create_from_image(im)
	return _blob

func update(at: Vector3, lands: Array, snow: float, t: float, haze: Color) -> void:
	position = at
	var strange: float = lands[0] + lands[1] + lands[2]
	var dawn := smoothstep(0.17, 0.25, t) * (1.0 - smoothstep(0.30, 0.42, t))
	var amount := {
		"pollen": 1.0 - strange - snow, "snow": snow, "sand": lands[0], "ember": lands[1], "firefly": lands[2],
		"mist": clampf(0.20 + dawn * 0.5 + lands[2] * 0.6 - lands[0] * 0.1, 0.0, 1.0),
	}
	for n: String in kinds:
		var p: CPUParticles3D = kinds[n][0]
		p.emitting = amount[n] > 0.12
		p.visible = p.emitting
	var m: StandardMaterial3D = kinds.mist[1]
	m.albedo_color = Color(haze.lightened(0.35), 0.42 * amount.mist)
	kinds.sand[1].albedo_color.a = 0.5
