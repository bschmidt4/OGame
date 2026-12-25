extends SceneTree
## A creature seen close. godot --path . -s tests/zoo.gd -- --kind wolf --out f.png [--yaw 0.9] [--at x,y,z] [--from x,y,z] [--fov 20] [--act 0] [--speed 0]
func _v(s: String) -> Vector3: var q := s.split_floats(","); return Vector3(q[0], q[1], q[2])
func _init() -> void:
	var a := Args.parse()
	var day := Daylight.new()
	root.add_child(day)
	var floor_ := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(60, 60)
	floor_.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.46, 0.22)
	floor_.material_override = m
	root.add_child(floor_)
	var cam := Camera3D.new()
	root.add_child(cam)
	await process_frame
	day.set_quality(1)
	day.update(float(Args.one(a, "time", "0.40")), 0)
	root.msaa_3d = Viewport.MSAA_4X
	seed(3)
	var c := Creature.new()
	c.setup(Args.one(a, "kind", "wolf"))
	root.add_child(c)
	c.rotation.y = float(Args.one(a, "yaw", "0.9"))
	c.last_yaw = c.rotation.y
	c.mood = 99.0
	for k in int(float(Args.one(a, "secs", "1.0")) * 60): c.animate(1.0 / 60, int(Args.one(a, "act", "0")), float(Args.one(a, "speed", "0")), 1.0)
	cam.fov = float(Args.one(a, "fov", "20"))
	cam.look_at_from_position(_v(Args.one(a, "from", "0,1.0,4.6")), _v(Args.one(a, "at", "0,0.62,0")))
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(a, "out", "zoo.png"))
	quit()
