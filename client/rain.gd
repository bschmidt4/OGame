class_name Rain
extends Node3D
## Rain, driving snow or blown sand round the camera, kept out of anywhere with a roof.
## A 24 by 24 patch of "how high is the first thing above here" is swept with a few rays a frame.

const N := 24
const STEP := 32.0 / N  ## the patch is 32 m and wraps, which divides the 1024 m origin shift

var mat := ShaderMaterial.new()
var tops := PackedFloat32Array()
var tex: ImageTexture
var row := 0
var strength := 0.0
var indoors := 0.0  ## 0 outside, 1 well under a roof: muffles the sound

func _ready() -> void:
	tops.resize(N * N)
	tops.fill(-1e4)
	tex = ImageTexture.create_from_image(_image())
	mat.shader = preload("res://client/shaders/rain.gdshader")
	mat.set_shader_parameter("roof", tex)
	mat.render_priority = 3
	var q := QuadMesh.new()
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 3200
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if i % 4 == 0 else 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	visible = false

func _image() -> Image:
	return Image.create_from_data(N, N, false, Image.FORMAT_RF, tops.to_byte_array())

## at: the camera. snow 0..1 how much of it falls as snow. haze tints it to the air.
func update(at: Vector3, weather: Dictionary, snow: float, haze: Color, rows := 1) -> void:
	strength = maxf(weather.rain, weather.dust)
	visible = strength > 0.02
	RenderingServer.global_shader_parameter_set("wetness", weather.rain * (1.0 - snow))
	if not visible:
		indoors = 0.0
		return
	var wind := Vector3(Weather.WIND.x, 0, Weather.WIND.y)
	var kind := 2 if weather.dust > weather.rain else 1 if snow > 0.5 else 0
	mat.set_shader_parameter("amount", strength)
	mat.set_shader_parameter("blow", [wind * (0.3 + 0.5 * weather.storm) + Vector3(0, -17.0, 0), wind * 0.45 + Vector3(0, -2.4, 0), wind * 2.2 + Vector3(0, -0.7, 0)][kind])
	mat.set_shader_parameter("stretch", [0.045, 0.02, 0.035][kind])
	mat.set_shader_parameter("wide", [0.009, 0.026, 0.012][kind])
	mat.set_shader_parameter("sway", [0.0, 0.5, 0.2][kind])
	var light := haze.lightened(0.35)
	mat.set_shader_parameter("tint", Color(light, [0.34, 0.85, 0.40][kind]) if kind < 2 else Color(haze.lightened(0.1), 0.45))
	_sweep(at, rows)

func _sweep(at: Vector3, rows: int) -> void:
	var space := get_world_3d().direct_space_state
	for k in rows:
		row = (row + 1) % N
		var z := _near(row, at.z)
		for i in N:
			var x := _near(i, at.x)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, at.y + 40.0, z), Vector3(x, at.y - 40.0, z), 3))
			tops[row * N + i] = hit.position.y if hit else -1e4
	tex.update(_image())
	var c := posmod(floori(at.z / STEP), N) * N + posmod(floori(at.x / STEP), N)
	indoors = lerpf(indoors, 1.0 if tops[c] > at.y + 0.3 else 0.0, 0.06)

## The middle of cell i, in whichever copy of the patch is closest to v.
static func _near(i: int, v: float) -> float:
	var p := (i + 0.5) * STEP
	return p + roundf((v - p) / 32.0) * 32.0
