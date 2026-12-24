class_name BossTrail
extends MeshInstance3D
## The bright ribbon a great blade leaves in the air.

const LIFE := 0.20
var path := []   # [age, near, far]
var hue := Color(1.0, 0.72, 0.36)
var was := []

func _init() -> void:
	mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	extra_cull_margin = 8.0

## Called every frame with the blade's place relative to our parent.
func feed(dt: float, blade: Transform3D, size: float, on: float) -> void:
	if not is_inside_tree(): return
	var g := (get_parent() as Node3D).global_transform * blade
	var a := g * Vector3(0, 0.75, 0)
	var b := g * Vector3(0, 2.0, 0)
	for p: Array in path: p[0] += dt
	path = path.filter(func(p: Array) -> bool: return p[0] < LIFE)
	if on > 0.0 and size > 0.0:
		if was and dt < 0.08:  # fill in between frames, round the bend
			var n := clampi(int((b - was[1]).length() / 0.45), 1, 14)
			var hub := (get_parent() as Node3D).global_position + Vector3(0, 2.4, 0)
			for i in range(1, n):
				var k := float(i) / n
				var far: Vector3 = hub + (was[1] - hub).slerp(b - hub, k) if (was[1] - hub).normalized().dot((b - hub).normalized()) > -0.9 else (was[1] as Vector3).lerp(b, k)
				path.append([dt * (1.0 - k), far.lerp((was[0] as Vector3).lerp(a, k), 1.0), far])
		path.append([0.0, a, b])
	was = [a, b]
	var im: ImmediateMesh = mesh
	im.clear_surfaces()
	global_transform = Transform3D.IDENTITY
	if path.size() < 3: return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p: Array in path:
		var k: float = 1.0 - p[0] / LIFE
		im.surface_set_color(Color(hue.r, hue.g, hue.b, 0.0))
		im.surface_add_vertex(p[1])
		im.surface_set_color(Color(hue.r, hue.g, hue.b, 0.50 * k * k))
		im.surface_add_vertex(p[2])
	im.surface_end()
