class_name Daylight
extends Node3D
## Sun, sky and air, driven by the world clock.

var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky := ShaderMaterial.new()

func _ready() -> void:
	sky.shader = preload("res://client/shaders/sky.gdshader")
	sky.set_shader_parameter("paint", Meshes.paint())
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_64
	s.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = s
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 2100.0
	env.fog_depth_curve = 0.75
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.94
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 190.0
	sun.shadow_blur = 1.2
	add_child(sun)

static func _mix(a: Color, b: Color, k: float) -> Color:
	return a.lerp(b, clampf(k, 0, 1))

func update(t: float, cold: float) -> void:
	var a := (t - 0.25) * TAU  # 0.25 sunrise, 0.5 noon, 0.75 sunset
	var dir := Vector3(cos(a), sin(a), 0.42).normalized()
	var up := dir.y
	var day := smoothstep(-0.08, 0.22, up)
	var dusk := smoothstep(-0.22, 0.02, up) * (1.0 - smoothstep(0.05, 0.42, up))
	var night := 1.0 - smoothstep(-0.2, 0.02, up)
	var l := dir if up > -0.06 else -dir
	sun.look_at_from_position(Vector3.ZERO, -l, Vector3.UP if absf(l.y) < 0.99 else Vector3.RIGHT)
	sun.light_color = _mix(_mix(Color(1.0, 0.95, 0.84), Color(1.0, 0.66, 0.36), dusk), Color(0.55, 0.68, 1.0), night)
	sun.light_energy = lerpf(0.30, 1.18, day) * lerpf(1.0, 0.55, smoothstep(0.09, 0.0, absf(up + 0.03)))
	var zen := _mix(_mix(Color(0.05, 0.08, 0.20), Color(0.24, 0.53, 0.86), day), Color(0.36, 0.40, 0.66), dusk * 0.7)
	var hor := _mix(_mix(Color(0.12, 0.18, 0.34), Color(0.74, 0.88, 0.94), day), Color(1.0, 0.68, 0.45), dusk * 0.8)
	hor = _mix(hor, Color(0.88, 0.91, 0.96), cold * 0.5 * day)
	sky.set_shader_parameter("sun_dir", dir)
	sky.set_shader_parameter("zenith", zen)
	sky.set_shader_parameter("horizon", hor)
	sky.set_shader_parameter("sun_color", sun.light_color)
	sky.set_shader_parameter("night", night)
	sky.set_shader_parameter("cloud_light", lerpf(0.22, 1.05, day))
	env.ambient_light_color = _mix(_mix(Color(0.26, 0.34, 0.60), Color(0.66, 0.78, 0.95), day), Color(0.80, 0.62, 0.66), dusk * 0.5)
	env.ambient_light_energy = lerpf(0.46, 0.60, day)
	env.fog_light_color = hor
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12 * day
	env.fog_density = 0.92
