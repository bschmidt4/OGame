class_name BossFx
extends Node3D
## What a great foe's blows leave in the air and on the ground. Everything here is only to be seen:
## the server has the last word on who is hit, and both go by the numbers in Bosses.

const GOLD := Color(1.0, 0.62, 0.24)
const FROST := Color(0.36, 0.74, 1.0)

var age := 0.0
var life := 1.0
var play: Callable        ## called each frame with our age

static func _wave_mat(hue: Color, ragged := 0.6, ends := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://client/shaders/wave.gdshader")
	m.set_shader_parameter("paint", _paint())
	m.set_shader_parameter("hue", hue)
	m.set_shader_parameter("ragged", ragged)
	m.set_shader_parameter("ends", ends)
	return m

static var _noise: ImageTexture
static func _paint() -> ImageTexture:
	if _noise == null:
		var f := FastNoiseLite.new()
		f.seed = 5
		f.frequency = 0.035
		f.fractal_octaves = 4
		var im := f.get_seamless_image(128, 128)
		im.convert(Image.FORMAT_R8)
		im.generate_mipmaps()
		_noise = ImageTexture.create_from_image(im)
	return _noise

static var _strips := {}
## A strip of wall on a unit circle, `half` radians either side of straight ahead; it is scaled up as it runs.
static func _arc(half: float, lean := 0.0) -> ArrayMesh:
	var k := Vector2(snappedf(half, 0.01), lean)
	if _strips.has(k): return _strips[k]
	var n := maxi(int(half * 24.0), 8)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n + 1:
		var a := lerpf(-half, half, float(i) / n)
		for j in 4:
			var h := j / 3.0
			v.append(Vector3(sin(a) * (1.0 + lean * h), h, cos(a) * (1.0 + lean * h)))
			uv.append(Vector2(roundf(half * 2.0 * 9.0) * i / n, h))
			uv2.append(Vector2(float(i) / n, h))
			if i < n and j < 3:
				var o := i * 4 + j
				ix.append_array([o, o + 1, o + 4, o + 1, o + 5, o + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_strips[k] = m
	return m

static func _part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

func _process(dt: float) -> void:
	age += dt
	if play.is_valid(): play.call(age)
	if age > life: queue_free()

static func _make(at: Vector3, yaw: float, secs: float) -> BossFx:
	var n := BossFx.new()
	n.position = at
	n.rotation.y = yaw
	n.life = secs
	return n

## Dust, grit or snow thrown up: amount, spread over `r` metres.
static func dust(at: Vector3, r: float, col: Color, amount := 26, up := 2.6) -> BossFx:
	var n := _make(at, 0.0, 2.4)
	for hard in 2:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.95
		p.amount = amount if hard == 0 else amount / 2
		p.lifetime = 1.7 if hard == 0 else 0.9
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = r
		p.emission_ring_inner_radius = r * 0.35
		p.emission_ring_height = 0.2
		p.direction = Vector3.UP
		p.spread = 62.0 if hard == 0 else 40.0
		p.initial_velocity_min = up * 0.4 * (1.0 + hard)
		p.initial_velocity_max = up * (1.0 + hard)
		p.radial_accel_min = 1.0
		p.radial_accel_max = 3.0
		p.gravity = Vector3(0, 0.3 if hard == 0 else -13.0, 0)
		p.damping_min = 1.6 if hard == 0 else 0.0
		p.damping_max = 2.6 if hard == 0 else 0.0
		p.scale_amount_min = 0.9 if hard == 0 else 0.05
		p.scale_amount_max = 2.3 if hard == 0 else 0.15
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
		g.colors = PackedColorArray([Color(col, 0.0), Color(col, 0.42 if hard == 0 else 1.0), Color(col.lightened(0.15), 0.0 if hard == 0 else 1.0)])
		p.color_ramp = g
		var q: PrimitiveMesh = QuadMesh.new() if hard == 0 else BoxMesh.new()
		q.material = Air._puff(false) if hard == 0 else _grit(col)
		p.mesh = q
		p.emitting = true
		n.add_child(p)
	return n

static func _grit(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.35)
	m.roughness = 0.9
	return m

## A blow that runs outward: a low one along the ground, or a crescent of light as tall as a person.
static func ring(at: Vector3, yaw: float, h: Dictionary, hue: Color) -> BossFx:
	var secs: float = h.r / h.v
	var n := _make(at, yaw, secs + 0.35)
	var half: float = h.get("a", PI)
	var low: bool = h.get("low", false)
	var tall := 0.62 if low else 2.5
	var walls := []
	for i in 2:
		var w := _part(_arc(half, 0.0 if i == 0 else -0.03), _wave_mat(hue, 0.55 if low else 0.35, 0.0 if half > 3.0 else 0.22))
		n.add_child(w)
		walls.append(w)
	var l := OmniLight3D.new()
	l.light_color = hue
	l.omni_range = 7.0
	n.add_child(l)
	n.play = func(t: float) -> void:
		var r := maxf(minf(t * h.v, h.r), 0.3)
		var gone := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(secs - 0.12, secs + 0.3, t))
		for i in 2:
			var w: MeshInstance3D = walls[i]
			var rr := maxf(r - i * (0.45 if low else 0.7), 0.2)
			w.scale = Vector3(rr, tall * (1.0 - 0.45 * i), rr)
			w.material_override.set_shader_parameter("power", gone * (1.0 - 0.55 * i))
		l.position = Vector3(0, 0.8, r if half < 3.0 else 0.0)
		l.omni_range = 7.0 if half < 3.0 else r + 4.0
		l.light_energy = gone * 1.6
	return n

## Light breaking out of the ground along a line.
static func furrow(at: Vector3, yaw: float, h: Dictionary, hue: Color) -> BossFx:
	var n := _make(at, yaw, 1.0)
	var count := int(h.r / 1.1)
	var rng := RandomNumberGenerator.new()
	var spikes := []
	for i in count:
		var s := _part(_arc(PI), _wave_mat(hue, 0.75))
		s.position = Vector3(rng.randf_range(-0.35, 0.35), 0, 1.6 + i * 1.1)
		s.scale = Vector3.ONE * 0.01
		n.add_child(s)
		spikes.append([s, i * 0.018, rng.randf_range(2.0, 3.6)])
	var l := OmniLight3D.new()
	l.light_color = hue
	l.omni_range = h.r
	l.position = Vector3(0, 1.5, h.r * 0.5)
	n.add_child(l)
	n.play = func(t: float) -> void:
		for s: Array in spikes:
			var u: float = t - s[1]
			var up := smoothstep(0.0, 0.07, u) * (1.0 - smoothstep(0.25, 0.75, u))
			(s[0] as MeshInstance3D).scale = Vector3(h.w * (0.35 + 0.5 * up), maxf(s[2] * up, 0.01), h.w * (0.35 + 0.5 * up))
			s[0].material_override.set_shader_parameter("power", up * 1.2)
		l.light_energy = 3.0 * (1.0 - smoothstep(0.1, 0.7, t))
	return n

## All the drowned sun's light at once: it gathers over the blade, then breaks.
static func nova(at: Vector3, yaw: float, wait: float, r: float, hue: Color) -> BossFx:
	var n := _make(at, yaw, wait + 1.3)
	var motes := CPUParticles3D.new()  # drawn in from all around
	motes.amount = 90
	motes.lifetime = 0.9
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	motes.emission_sphere_radius = r * 0.75
	motes.position.y = 2.6
	motes.gravity = Vector3.ZERO
	motes.radial_accel_min = -22.0
	motes.radial_accel_max = -16.0
	motes.scale_amount_min = 0.05
	motes.scale_amount_max = 0.14
	var dot := SphereMesh.new()
	dot.radius = 0.5; dot.height = 1.0; dot.radial_segments = 6; dot.rings = 3
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(hue.r * 2.4, hue.g * 2.4, hue.b * 2.4)
	dot.material = dm
	motes.mesh = dot
	n.add_child(motes)
	var edge := _part(_arc(PI), _wave_mat(hue, 0.8))  # how far it will reach
	n.add_child(edge)
	var dome := _part(_ball(), _wave_mat(hue, 0.3))
	n.add_child(dome)
	var l := OmniLight3D.new()
	l.light_color = hue
	l.omni_range = r * 2.2
	l.position.y = 2.6
	n.add_child(l)
	n.play = func(t: float) -> void:
		var k := clampf(t / wait, 0.0, 1.0)
		var u := t - wait
		motes.emitting = t < wait - 0.5
		edge.scale = Vector3(r, 0.5 + 0.4 * k, r)
		edge.material_override.set_shader_parameter("power", 0.6 * k * (1.0 - smoothstep(0.0, 0.2, u)))
		var s := lerpf(0.5, r, 1.0 - pow(1.0 - clampf(u / 0.28, 0.0, 1.0), 3.0)) if u > 0.0 else 0.01
		dome.scale = Vector3(s, s * 0.85, s)
		dome.material_override.set_shader_parameter("power", 1.7 * smoothstep(0.0, 0.03, u) * (1.0 - smoothstep(0.12, 0.85, u)))
		l.light_energy = 2.5 * k * k if u < 0.0 else 9.0 * (1.0 - smoothstep(0.0, 0.9, u))
	return n

static var _dome_mesh: ArrayMesh
static func _ball() -> ArrayMesh:
	if _dome_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 8:
			for i in 32:
				for c: Array in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
					var a: float = TAU * (i + c[0]) / 32.0
					var b: float = PI * 0.5 * (j + c[1]) / 8.0
					st.set_uv(Vector2(24.0 * (i + c[0]) / 32.0, (j + c[1]) / 8.0))
					st.set_uv2(Vector2(0.5, 0.5))
					st.add_vertex(Vector3(sin(a) * cos(b), sin(b), cos(a) * cos(b)))
		_dome_mesh = st.commit()
	return _dome_mesh

static var _ice: StandardMaterial3D
static func _ice_mat() -> StandardMaterial3D:
	if _ice == null:
		_ice = StandardMaterial3D.new()
		_ice.albedo_color = Color(0.62, 0.82, 0.95)
		_ice.roughness = 0.12
		_ice.metallic_specular = 0.8
		_ice.emission_enabled = true
		_ice.emission = Color(0.10, 0.30, 0.48)
		_ice.rim_enabled = true
		_ice.rim = 0.6
	return _ice

## Frost creeps together on the ground, then spikes of ice break out of it.
static func spikes(at: Vector3, wait: float, r: float) -> BossFx:
	var n := _make(at, randf() * TAU, wait + 1.5)
	var rime := _part(_arc(PI), _wave_mat(FROST, 0.7))
	n.add_child(rime)
	var fog := dust(Vector3.ZERO, r * 0.8, Color(0.80, 0.92, 1.0), 14, 0.7)
	n.add_child(fog)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.26
	cone.height = 1.0
	cone.radial_segments = 5
	cone.rings = 0
	var all := []
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 13:
		var a := i * 2.4
		var d := r * sqrt(i / 13.0) * 0.92
		var s := MeshInstance3D.new()
		s.mesh = cone
		s.material_override = _ice_mat()
		s.position = Vector3(sin(a) * d, 0, cos(a) * d)
		s.basis = Basis(Vector3(cos(a), 0, -sin(a)), 0.12 + 0.55 * d / r)
		s.visible = false
		n.add_child(s)
		all.append([s, s.basis, lerpf(2.6, 1.1, d / r) * rng.randf_range(0.8, 1.2)])
	n.play = func(t: float) -> void:
		var k := clampf(t / wait, 0.0, 1.0)
		rime.scale = Vector3(lerpf(r * 1.25, r, k), 0.30 + 0.25 * k, lerpf(r * 1.25, r, k))
		rime.material_override.set_shader_parameter("power", 0.9 * k * (1.0 - smoothstep(wait, wait + 0.2, t)))
		var u := t - wait
		for s: Array in all:
			s[0].visible = u > 0.0
			var up := maxf(smoothstep(0.0, 0.07, u) * (1.0 - smoothstep(0.85, 1.45, u)), 0.01)
			var b: Basis = s[1]
			s[0].transform.basis = Basis(b.x, b.y * s[2] * up, b.z)
			s[0].position.y = s[2] * up * 0.45
	return n

## Freezing breath, for as long as the move lasts. It hangs on the jaw and turns with it.
static func breath(secs: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 170
	p.lifetime = 0.75
	p.local_coords = false
	p.direction = Vector3(0, 0, 1)
	p.spread = 13.0
	p.initial_velocity_min = 11.0
	p.initial_velocity_max = 16.0
	p.damping_min = 5.0
	p.damping_max = 9.0
	p.gravity = Vector3(0, -1.2, 0)
	p.scale_amount_min = 1.1
	p.scale_amount_max = 2.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.12)); grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.10, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.55, 0.88, 1.3, 0.0), Color(0.45, 0.80, 1.25, 0.80), Color(0.55, 0.80, 1.05, 0.45), Color(0.8, 0.92, 1, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.material = Air._puff(false)
	p.mesh = q
	p.emitting = true
	return p
