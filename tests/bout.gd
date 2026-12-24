extends SceneTree
## Great foes without a server: one picture of a move at several moments, side by side.
## godot --path . -s tests/bout.gd -- --who warden --move cleave --at 0.3,0.6,0.88,0.96,1.2 [--yaw 0.6] [--angry] [--gap 4.5] --out f.png

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := Args.parse()
	var who := Args.one(a, "who", "warden")
	var day := Daylight.new()
	root.add_child(day)
	var floor_ := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(120, 120)
	floor_.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.43, 0.42)
	floor_.material_override = m
	root.add_child(floor_)
	var times := Args.one(a, "at", "0.0").split(",")
	var gap := float(Args.one(a, "gap", "5.0"))
	var moves := Args.one(a, "move", "").split(",")
	for i in times.size():
		var b := Boss.new()
		b.setup(who)
		root.add_child(b)
		b.position = Vector3((i - (times.size() - 1) * 0.5) * gap, 0, 0)
		b.rotation.y = float(Args.one(a, "yaw", "0.6"))
		var phase := 10 if a.has("angry") else 0
		b.be("")
		for k in 60: b.animate(1.0 / 60, 1 + phase, 0.0, 1.0)
		var mv: String = moves[i % moves.size()]
		var walk := float(Args.one(a, "walk", "0"))
		if walk > 0.0:
			for k in int((1.0 + float(times[i])) * 60): b.animate(1.0 / 60, 2 + phase, walk, 1.0)
		else:
			b.be(mv)
			var st := {"sleep": 0, "wake": 5, "rage": 5, "broken": 4, "": 1}.get(mv, 3) as int
			for k in int(float(times[i]) * 60): b.animate(1.0 / 60, st + phase, 0.0, 1.0)
	var man := Avatar.new()  # for scale
	man.setup(1)
	root.add_child(man)
	man.position = Vector3(-(times.size() * 0.5) * gap, 0, 2.0)
	man.animate(1.0, Avatar.IDLE, 0.0)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = float(Args.one(a, "fov", "24"))
	var far := float(Args.one(a, "far", "26"))
	cam.look_at_from_position(Vector3(0, 3.2, far), Vector3(0, float(Args.one(a, "look", "2.6")), 0))
	day.update(0.40, 0)
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(a, "out", "bout.png"))
	quit()
