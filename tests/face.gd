extends SceneTree
## People seen close. godot --path . -s tests/face.gd -- --out f.png [--at head|hand|half|full|back] [--looks "build,skin,hair,colour,eyes,beard,marks;..."] [--wear a,b] [--blink 1] [--yaw 0.4]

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
	var at := Args.one(a, "at", "head")
	var see: Array = {"head": [0.34, 1.62, 1.25, 17.5], "heads": [0.36, 1.62, 2.4, 17.0], "half": [0.9, 1.25, 2.6, 24.0], "full": [1.15, 0.92, 5.2, 21.5], "hand": [0.5, 0.86, 1.1, 15.0], "feet": [0.7, 0.14, 1.6, 14.0]}[at]
	var looks := Args.one(a, "looks", "0,3,8,1,4,0,0;1,1,8,2,3,0,0").split(";")
	var wear := Args.one(a, "wear", "").split(",", false)
	var mask := 0
	for id in wear: mask |= 1 << Items.WORN.find(id)
	day.set_quality(1)
	day.update(float(Args.one(a, "time", "0.40")), 0)
	root.msaa_3d = Viewport.MSAA_4X
	for i in looks.size():
		var q := looks[i].split(",")
		var w := Avatar.new()
		w.setup(1)
		w.be(PackedByteArray([int(q[0]), 5, 5, int(q[1]), int(q[2]), int(q[3]), int(q[4]), int(q[5]), 5, 5, 5, 5, 0, int(q[6]), 3 + i]))
		root.add_child(w)
		w.position = Vector3((i - (looks.size() - 1) * 0.5) * see[0], 0, 0)
		w.rotation.y = float(Args.one(a, "yaw", "0.35")) * (1.0 if i % 2 == 0 else -1.0)
		w.wear(mask)
		w.hold("")
		for k in 60: w.animate(1.0 / 60, Avatar.IDLE, 0.0)
		w.next_blink = 9.0
		w.body.set_blend_shape_value(5, float(Args.one(a, "blink", "0")))
		if a.has("bare"):
			for n: String in w.layers: if n.begins_with("hair_"): w.layers[n].visible = false
	cam.fov = see[3]
	cam.look_at_from_position(Vector3(0, see[1] + 0.02, see[2]), Vector3(0, see[1], 0))
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(a, "out", "face.png"))
	quit()
