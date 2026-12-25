class_name Daylight
extends Node3D
## Sun, sky and air, driven by the world clock.

var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky := ShaderMaterial.new()
var clouds: Clouds
var we: WorldEnvironment
var rays: Rays = null
var veil: Veil = null  ## the grass's (client/sward.gd)
var level := 1
var wet := 0.0  ## how hard it rains here, for pools
var weather := {"cover": 0.42, "rain": 0.0, "storm": 0.0, "dust": 0.0}
var waters: Array[ShaderMaterial] = []  ## lent by the world view, to mirror the sky

func _ready() -> void:
	sky.shader = preload("res://client/shaders/sky.gdshader")
	sky.set_shader_parameter("paint", Meshes.paint())
	clouds = Clouds.new(sky)
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_64
	s.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = s
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.35  # the sky lights what faces it; the rest is ours to tint
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX  # keeps hues true where ACES bleaches them
	env.tonemap_agx_contrast = 1.30
	env.tonemap_agx_white = 9.0
	env.tonemap_exposure = 1.18
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 3600.0
	env.fog_depth_curve = 0.62
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.24
	we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 190.0
	sun.shadow_blur = 1.2
	sun.shadow_normal_bias = 3.2
	sun.shadow_bias = 0.06
	sun.directional_shadow_split_1 = 0.055  # people stand in the sharpest part
	sun.directional_shadow_split_2 = 0.16
	add_child(sun)

const LEVELS := ["low", "medium", "high", "ultra"]

## low: bare. medium: contact shadows. high: bounced light as well. ultra: light through the air.
func set_quality(q: int) -> void:
	level = q
	clouds.set_quality([512, 1024, 1536, 2048][q], [48, 64, 80, 96][q], [2, 2, 2, 4][q])
	env.ssao_enabled = q >= 1 and rays == null
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_light_affect = 0.12
	env.ssil_enabled = q >= 2 and rays == null
	env.ssil_radius = 6.0
	env.ssil_intensity = 0.8
	env.volumetric_fog_enabled = q >= 3
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_ambient_inject = 0.15
	sun.directional_shadow_max_distance = [110.0, 170.0, 230.0, 300.0][q]
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 60.0, 260.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 60.0, 260.0)

## Turns ray tracing on or off. Returns whether it is on: not every card can.
func set_rays(want: bool) -> bool:
	if want and rays == null and Rays.able():
		Meshes.keep = true
		rays = Rays.new()
		_compose()
	elif not want and rays:
		for k: String in ["ray_light", "ray_sun", "ray_mirror"]: RenderingServer.global_shader_parameter_set(k, null)
		rays = null
		_compose()
		RenderingServer.global_shader_parameter_set("rays_on", 0.0)
	set_quality(level)
	return rays != null

## Lets the grass see each frame's depths.
func lend(v: Veil) -> void:
	veil = v
	_compose()

func _compose() -> void:
	var on: Array[CompositorEffect] = []
	if rays: on.append(rays)
	if veil: on.append(veil)
	we.compositor = null
	if on.is_empty(): return
	we.compositor = Compositor.new()
	we.compositor.compositor_effects = on

var _spray_tint := Color.BLACK
static func _mix(a: Color, b: Color, k: float) -> Color:
	return a.lerp(b, clampf(k, 0, 1))

## The sky over one place: weather, clouds and their shadows. (x, y, z) in the world; o is the scene's origin.
func skies(gen: WorldGen, at: Vector3, ox: float, oz: float, now: float, t: float, c: Vector2, ease := 1.0) -> void:
	var x := at.x + ox
	var z := at.z + oz
	var w := Weather.at(gen, x, z, now, c)
	for k: String in w: weather[k] = lerpf(weather[k], w[k], ease)
	var l := aim(t)
	var span := 6000.0  # a front can be seen coming
	var dry: float = weather.cover / maxf(Weather.sky(gen, x, z, now, c), 0.01)
	var gx: float = (Weather.sky(gen, x + span, z, now, c) - Weather.sky(gen, x - span, z, now, c)) * 0.5 * dry / span
	var gz: float = (Weather.sky(gen, x, z + span, now, c) - Weather.sky(gen, x, z - span, now, c)) * 0.5 * dry / span
	clouds.update(x, at.y, z, now, l, [weather.cover, gx, gz], weather.storm)
	clouds.shade_scene(ox, oz, now, 0.86 * smoothstep(0.05, 0.25, l.y))
	bolt = Weather.bolt(gen, now, weather.storm)
	sky.set_shader_parameter("flash", flash())

var bolt := [1e9, 0.0, 0.0]

## Lightning flickers: a stroke, a gap, a weaker one.
func flash() -> float:
	var s: float = bolt[0]
	return (exp(-s * 14.0) + (0.6 * exp(-(s - 0.18) * 9.0) if s > 0.18 else 0.0)) * 1.1 if s > 0.0 and s < 1.5 else 0.0

## Towards the sun, or the moon at night.
static func aim(t: float) -> Vector3:
	var a := (t - 0.25) * TAU
	var dir := Vector3(cos(a), sin(a), 0.42).normalized()
	return dir if dir.y > -0.06 else -dir

## land: how much of each stranger land surrounds the player (see WorldGen.sandy, ashen, gloaming, fenny, blooming).
func update(t: float, cold: float, sand := 0.0, ash := 0.0, gloam := 0.0, fen := 0.0, bloom := 0.0) -> void:
	var a := (t - 0.25) * TAU  # 0.25 sunrise, 0.5 noon, 0.75 sunset
	var dir := Vector3(cos(a), sin(a), 0.42).normalized()
	var up := dir.y
	var day := smoothstep(-0.08, 0.22, up)
	var dusk := smoothstep(-0.22, 0.02, up) * (1.0 - smoothstep(0.05, 0.42, up))
	var night := 1.0 - smoothstep(-0.2, 0.02, up)
	var l := dir if up > -0.06 else -dir
	sun.look_at_from_position(Vector3.ZERO, -l, Vector3.UP if absf(l.y) < 0.99 else Vector3.RIGHT)
	sun.light_color = _mix(_mix(Color(1.0, 0.95, 0.84), Color(1.0, 0.66, 0.36), dusk), Color(0.55, 0.68, 1.0), night)
	sun.light_energy = lerpf(0.30, 1.10, day) * lerpf(1.0, 0.55, smoothstep(0.09, 0.0, absf(up + 0.03)))
	var zen := _mix(_mix(Color(0.05, 0.08, 0.20), Color(0.24, 0.53, 0.86), day), Color(0.36, 0.40, 0.66), dusk * 0.7)
	var hor := _mix(_mix(Color(0.12, 0.18, 0.34), Color(0.74, 0.88, 0.94), day), Color(1.0, 0.68, 0.45), dusk * 0.8)
	hor = _mix(hor, Color(0.88, 0.91, 0.96), cold * 0.5 * day)
	var haze := _mix(hor, _mix(zen, Color(0.50, 0.68, 0.90), 0.6), 0.55 * day * (1.0 - dusk * 0.7))
	var amb := _mix(_mix(Color(0.26, 0.34, 0.60), Color(0.66, 0.78, 0.92), day), Color(0.80, 0.62, 0.66), dusk * 0.5)
	var lit := lerpf(0.25, 1.0, day)
	# under cloud the colours go out of the air, and rain draws a curtain across the distance
	var grey: float = smoothstep(0.55, 0.95, weather.cover)
	var gloom: float = 1.0 - 0.45 * grey - 0.25 * weather.storm
	var slate := _mix(Color(0.10, 0.13, 0.20), Color(0.56, 0.62, 0.68), day)
	hor = _mix(hor, slate * gloom, grey * 0.8)
	zen = _mix(zen, slate * gloom * 0.85, grey * 0.75)
	haze = _mix(haze, slate * gloom, grey * 0.85)
	amb = _mix(amb, slate.lightened(0.25), grey * 0.6)
	var air := {Color(1.0, 0.80, 0.44): sand * 0.85, Color(0.86, 0.66, 0.30): ash * 0.85, Color(0.10, 0.30, 0.34): gloam * 0.88, Color(0.62, 0.68, 0.46): fen * 0.62, Color(0.99, 0.82, 0.86): bloom * 0.34}
	for c: Color in air:
		var k: float = air[c]
		var c1 := c * lit
		haze = _mix(haze, c1, k)
		hor = _mix(hor, c1, k)
		zen = _mix(zen, c1.lerp(Color(0.66, 0.68, 0.58) * lit, 0.30) if c.r > 0.5 else c1 * 0.7, k * 0.85)
		amb = _mix(amb, c1.lightened(0.25), k * 0.6)
	sun.light_energy *= (1.0 - 0.62 * gloam) * (1.0 - 0.45 * grey) * (1.0 - 0.5 * weather.dust)
	sun.light_color = _mix(sun.light_color, Color(1.0, 0.84, 0.58), sand * 0.55 * day)
	sun.light_color = _mix(sun.light_color, Color(0.55, 0.85, 0.95), gloam * 0.7)
	env.fog_depth_end = 3600.0 * (1.0 - 0.55 * sand) * (1.0 - 0.62 * ash) * (1.0 - 0.80 * gloam) * (1.0 - 0.70 * fen) * (1.0 - 0.60 * weather.rain) * (1.0 - 0.86 * weather.dust)
	env.fog_depth_begin = 60.0 * (1.0 - maxf(gloam, fen) * 0.8) * (1.0 - 0.6 * weather.rain) * (1.0 - 0.9 * weather.dust)
	sky.set_shader_parameter("cloud_sky", (zen.lerp(hor, 0.55)).lerp(Color(lit, lit, lit), 0.25))
	sky.set_shader_parameter("sun_dir", dir)
	if _spray_tint != haze:
		_spray_tint = haze
		if Air._spray: Air._spray.albedo_color = Color(hor.lightened(0.5))
	var low := hor.srgb_to_linear()
	RenderingServer.global_shader_parameter_set("air_low", Vector3(low.r, low.g, low.b))
	for water in waters:
		water.set_shader_parameter("bog", fen)
		water.set_shader_parameter("zenith", zen)
		water.set_shader_parameter("horizon", hor)
	sky.set_shader_parameter("zenith", zen)
	sky.set_shader_parameter("horizon", hor)
	sky.set_shader_parameter("sun_color", sun.light_color)
	sky.set_shader_parameter("night", night)
	sky.set_shader_parameter("cloud_light", lerpf(0.22, 1.05, day) * (1.0 - 0.6 * gloam) * (1.0 - 0.14 * sand))
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(0.50, 0.86, day) * lerpf(1.0, 0.82, grey) + flash() * 0.8
	if rays:
		var sl := sun.light_color.srgb_to_linear() * sun.light_energy
		var am := amb.srgb_to_linear() * env.ambient_light_energy
		rays.look = {"sun": l, "sunlight": sl, "ambient": am, "low": low, "wet": wet, "clouds": clouds.area, "cloud_tex": clouds.shade.texture_rd_rid}
		if rays.took.get("frames", 0) > 0 and not rays.shown:  # there is something to show
			rays.shown = true
			RenderingServer.global_shader_parameter_set("ray_light", rays.light)
			RenderingServer.global_shader_parameter_set("ray_sun", rays.sun)
			RenderingServer.global_shader_parameter_set("ray_mirror", rays.mirror)
			RenderingServer.global_shader_parameter_set("rays_on", 1.0)
	env.fog_light_color = haze  # blue long before it is white, so ranges stand in layers
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12 * day
	env.fog_density = 0.86
