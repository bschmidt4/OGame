extends SceneTree
## A tree or bush seen close, without a world round it.
## godot --path . -s tests/grove.gd -- --kind oak#0,oak#1 --out f.png [--from x,y,z] [--at x,y,z] [--fov 40] [--time 0.40] [--away 0] [--gap 11]
## --away D draws it as it looks D metres off; --shots "kind|from|at|fov|file|away;..." takes many; --count prints what each mesh costs.

func _v(s: String) -> Vector3: var q := s.split_floats(","); return Vector3(q[0], q[1], q[2])

func _init() -> void:
	var a := Args.parse()
	if a.has("count"):
		_count()
		quit()
		return
	var day := Daylight.new()
	root.add_child(day)
	var floor_ := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(160, 160)
	floor_.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.46, 0.22)
	floor_.material_override = m
	root.add_child(floor_)
	var cam := Camera3D.new()
	root.add_child(cam)
	await process_frame
	day.set_quality(1)
	root.msaa_3d = Viewport.MSAA_4X
	var kinds := Args.one(a, "kind", "oak#0").split(",")
	for shot: String in Args.one(a, "shots", "").split(";") if a.has("shots") else PackedStringArray([""]):  # kind|from|at|fov|file|away
		var s := shot.split("|") if shot else PackedStringArray([",".join(kinds), Args.one(a, "from", "0,1.7,12"), Args.one(a, "at", "0,4,0"), Args.one(a, "fov", "42"), Args.one(a, "out", "grove.png")])
		var away := float(s[5] if s.size() > 5 else Args.one(a, "away", "0"))
		var level := 0
		while level < Foliage.STEPS.size() and away >= Foliage.STEPS[level]: level += 1
		var trees: Array[Node3D] = []
		for i in s[0].split(",").size():
			var t := MeshInstance3D.new()
			t.mesh = Foliage.model(s[0].split(",")[i], level)
			t.position.x = i * float(Args.one(a, "gap", "11"))
			root.add_child(t)
			trees.append(t)
		RenderingServer.global_shader_parameter_set("leaf_eye", Vector2(0, away))
		day.update(float(Args.one(a, "time", "0.40")), 0)
		cam.fov = float(s[3])
		cam.look_at_from_position(_v(s[1]), _v(s[2]))
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(s[4])
		for t in trees: t.free()
	quit()

## Triangles of every mesh.
func _count() -> void:
	for kind: String in Foliage.TREES:
		for v: int in Foliage.VARIANTS.get(kind, 1):
			var says := "%s#%d" % [kind, v]
			for l in Foliage.STEPS.size() + 1:
				var m := Foliage.model("%s#%d" % [kind, v], l)
				var n := 0
				for s in m.get_surface_count(): n += m.surface_get_array_index_len(s) / 3
				says += "  %6d" % n
			print(says)
