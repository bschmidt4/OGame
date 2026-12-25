class_name Air
extends Node3D
## What drifts past: pollen over meadows, snow, blown sand, embers, fireflies, and low mist.

const FLY := 2.4  ## how bright a firefly is; past about 3 glow makes a lamp of it
var settled := false
var kinds := {}

func _ready() -> void:
	#           count, life, size, speed, gravity, spread box, colour, glow
	_add("pollen", 34, 7.0, 0.035, 0.35, Vector3(0.1, 0.04, 0), Vector3(16, 4, 16), Color(1.0, 0.98, 0.75), 1.3)
	_add("snow", 220, 6.0, 0.05, 0.5, Vector3(0.5, -1.3, 0.2), Vector3(18, 9, 18), Color(0.95, 0.97, 1.0), 1.0)
	_add("sand", 90, 2.2, 0.035, 6.0, Vector3(3.0, -0.1, 1.5), Vector3(20, 2.5, 20), Color(1.0, 0.88, 0.62), 0.9)
	_add("ember", 90, 5.0, 0.055, 0.9, Vector3(0.4, 0.55, 0.2), Vector3(22, 6, 22), Color(1.0, 0.50, 0.10), 2.8)
	_add("firefly", 60, 6.0, 0.06, 0.4, Vector3(0, 0.05, 0), Vector3(18, 3, 18), Color(0.35, 0.95, 1.0), FLY)
	_add("petal", 80, 9.0, 0.075, 0.8, Vector3(0.7, -0.75, 0.3), Vector3(20, 7, 20), Color(1.0, 0.80, 0.88), 1.0)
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

static var _curtain: ShaderMaterial

## The water of a fall, as TerrainJob._sheets laid it out.
static func curtain(arrays: Array) -> MeshInstance3D:
	if _curtain == null:
		_curtain = ShaderMaterial.new()
		_curtain.shader = preload("res://client/shaders/fall.gdshader")
		_curtain.set_shader_parameter("paint", Meshes.paint())
	var m := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.mesh = mesh
	m.material_override = _curtain
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## The mist a waterfall throws up at its foot.
## A flash, a ball of fire, splinters, and smoke that hangs about.
static var _puffs := {}

## A round, thick puff: light above, darker below, with a ragged edge. "hot" ones add their light.
static func _puff(hot: bool) -> StandardMaterial3D:
	if not _puffs.has(hot):
		var img := Image.create_empty(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var v := Vector2(x - 31.5, y - 31.5) / 31.5
				var a := v.angle()
				var r := v.length() * (1.0 + 0.07 * sin(a * 5.0 + 1.0) + 0.05 * sin(a * 9.0))
				var shade := 1.0 if hot else clampf(0.86 - v.y * 0.30, 0.0, 1.0)
				img.set_pixel(x, y, Color(shade, shade, shade, smoothstep(0.96, 0.10 if hot else 0.52, r)))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.6
		if hot: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_puffs[hot] = m
	return _puffs[hot]

static func _glow(mesh: Mesh, col: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	n.material_override = m
	return n

## Dust and chunks where a built piece came down.
static func rubble(at: Vector3, col: Color) -> Node3D:
	var n := Node3D.new()
	n.position = at
	for chunk: bool in [false, true]:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.9
		p.amount = 16
		p.lifetime = 1.0 if chunk else 1.6
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(1.4, 0.9, 1.4)
		p.direction = Vector3.UP
		p.spread = 80.0
		p.initial_velocity_max = 3.5 if chunk else 1.2
		p.gravity = Vector3(0, -12.0 if chunk else 0.3, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		p.angle_max = 180.0
		if chunk:
			var b := BoxMesh.new()
			b.size = Vector3(0.34, 0.16, 0.12)
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			b.material = m
			p.mesh = b
		else:
			var g := Gradient.new()
			var d := col.lerp(Color(0.7, 0.64, 0.54), 0.6)
			g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
			g.colors = PackedColorArray([Color(d, 0.0), Color(d, 0.5), Color(d, 0.0)])
			p.color_ramp = g
			var q := QuadMesh.new()
			q.size = Vector2(1.5, 1.5)
			q.material = _puff(false)
			p.mesh = q
		p.emitting = true
		n.add_child(p)
	n.ready.connect(func() -> void: n.get_tree().create_timer(2.0).timeout.connect(n.queue_free))
	return n

## A flash and a ring racing out, a ball of fire, splinters, and smoke that hangs about.
static func blast(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.38)
	l.omni_range = 26.0
	l.light_energy = 12.0
	n.add_child(l)
	var ball := SphereMesh.new()
	ball.radius = 1.0; ball.height = 2.0
	var flash := _glow(ball, Color(2.4, 2.0, 1.3, 0.9))
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.972; hoop.outer_radius = 1.0
	hoop.rings = 48; hoop.ring_segments = 6
	var ring := _glow(hoop, Color(1.6, 1.3, 0.9, 0.7))
	flash.scale = Vector3.ONE * 0.6
	n.add_child(flash)
	n.add_child(ring)
	# amount, life, speed, size from and to, pull, drag, rise, hot, colours over a life
	for f: Array in [
			[54, 2.8, 9.0, 1.5, 3.2, Vector3(0.3, 1.5, 0.2), 6.5, false, [Color(0.20, 0.14, 0.11, 0.0), Color(0.24, 0.17, 0.13, 1.0), Color(0.42, 0.35, 0.29, 0.85), Color(0.58, 0.52, 0.45, 0.0)]],
			[44, 0.65, 10.0, 1.8, 3.6, Vector3(0, 3, 0), 8.0, true, [Color(1.6, 1.3, 0.7, 1), Color(1.5, 0.75, 0.18, 0.9), Color(0.9, 0.22, 0.05, 0.5), Color(0.2, 0.05, 0.02, 0)]],
			[70, 1.2, 15.0, 0.08, 0.20, Vector3(0, -15, 0), 0.6, false, [Color(1.8, 1.2, 0.5, 1), Color(1.6, 0.7, 0.2, 1), Color(0.35, 0.22, 0.13, 1), Color(0.3, 0.2, 0.12, 0)]]]:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.96
		p.amount = f[0]
		p.lifetime = f[1]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.4
		p.direction = Vector3.UP
		p.spread = 105.0
		p.initial_velocity_min = f[2] * 0.25
		p.initial_velocity_max = f[2]
		p.scale_amount_min = f[3]
		p.scale_amount_max = f[4]
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.45)); grow.add_point(Vector2(0.25, 1.0)); grow.add_point(Vector2(1, 1.25 if f[1] > 2.0 else 0.6))
		grow.max_value = 1.5
		p.scale_amount_curve = grow
		p.gravity = f[5]
		p.damping_min = f[6]
		p.damping_max = f[6] * 1.3
		p.angle_max = 40.0; p.angle_min = -40.0
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.10, 0.45, 1.0])
		g.colors = PackedColorArray(f[8])
		p.color_ramp = g
		var q := QuadMesh.new()
		q.material = _puff(f[7])
		p.mesh = q
		p.emitting = true
		n.add_child(p)
	n.ready.connect(func() -> void:
		var tw := n.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(l, "light_energy", 0.0, 0.6)
		tw.tween_property(flash, "scale", Vector3.ONE * 3.2, 0.22)
		tw.tween_property(flash.material_override, "albedo_color:a", 0.0, 0.22)
		tw.tween_property(ring, "scale", Vector3(9, 1.5, 9), 0.5)
		tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.5)
		n.get_tree().create_timer(4.0).timeout.connect(n.queue_free))
	return n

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
	var strange: float = lands[0] + lands[1] + lands[2] + lands[4]
	var dark := 1.0 - smoothstep(0.20, 0.30, t) * (1.0 - smoothstep(0.70, 0.80, t))
	var dawn := smoothstep(0.17, 0.25, t) * (1.0 - smoothstep(0.30, 0.42, t))
	var amount := {
		"pollen": 1.0 - strange - snow, "snow": snow, "sand": lands[0], "ember": lands[1], "firefly": maxf(lands[2], lands[3] * dark), "petal": lands[4],
		"mist": clampf(0.20 + dawn * 0.5 + lands[2] * 0.6 + lands[3] * 0.55 - lands[0] * 0.1, 0.0, 1.0),
	}
	for n: String in kinds:
		var p: CPUParticles3D = kinds[n][0]
		p.emitting = amount[n] > 0.12
		p.visible = p.emitting
	var fly := Color(0.35, 0.95, 1.0).lerp(Color(0.85, 1.0, 0.30), clampf(lands[3] - lands[2], 0.0, 1.0))
	kinds.firefly[1].albedo_color = Color(fly.r * FLY, fly.g * FLY, fly.b * FLY)  # never the alpha
	var m: StandardMaterial3D = kinds.mist[1]
	m.albedo_color = Color(haze.lightened(0.35), 0.42 * amount.mist)
	kinds.sand[1].albedo_color.a = 0.5
