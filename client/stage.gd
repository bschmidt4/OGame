class_name Stage
extends SubViewportContainer
## A small lit stage with one person on it. Drag to turn them, scroll to come closer.

var view := SubViewport.new()
var who: Avatar
var cam := Camera3D.new()
var turn := 0.35
var close := 0.0       ## 0 whole figure, 1 the face
var near := 0.0
var sway := 0.35       ## how far they turn by themselves

func _init() -> void:
	stretch = true
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.80, 0.92)
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.tonemap_exposure = 1.25
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.65, 0.65, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.15
	view.add_child(sun)
	cam.fov = 24
	view.add_child(cam)
	_aim()

func show_look(look: PackedByteArray) -> void:
	if who == null:
		who = Avatar.new()
		who.setup(0, look)
		view.add_child(who)
	else:
		who.be(look)

func _aim() -> void:
	cam.position = Vector3(0, lerpf(0.96, 1.645, near), lerpf(4.75, 1.0, near))
	cam.rotation.x = -0.02

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn += e.relative.x * 0.012
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		close = clampf(close + (0.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.25), 0.0, 1.0)
		accept_event()

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	near = lerpf(near, close, 1.0 - exp(-dt * 6.0))
	_aim()
	if who:
		who.rotation.y = turn + sin(Time.get_ticks_msec() * 0.0004) * sway
		who.animate(minf(dt, 0.05), Avatar.IDLE, 0.0)
