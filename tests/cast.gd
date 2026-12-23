extends SceneTree
## Line-up of the characters and creatures. godot --path . -s tests/cast.gd -- --out f.png
func _init() -> void:
	var a := Args.parse()
	var day := Daylight.new(); root.add_child(day)
	var floor_ := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(60, 60); floor_.mesh = p
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.40, 0.55, 0.22); floor_.material_override = m; root.add_child(floor_)
	for i in 4:
		var w := Avatar.new(); w.setup(i); root.add_child(w); w.position = Vector3(i * 0.95 - 3.6, 0, 0)
		w.rotation.y = [0.35, 2.6, 1.3, 0.0][i]
		if i == 1: w.hold("iron_sword")
		for k in 14 if i == 2 else 3: w.animate(0.05, Avatar.RUN if i == 2 else Avatar.IDLE, 5.0)
	for i in 3:
		var c := Creature.new(); c.setup(["boar", "deer", "grub"][i]); root.add_child(c); c.position = Vector3(i * 1.5 + 0.6, 0, -0.3); c.rotation.y = 0.9
	var cam := Camera3D.new(); cam.fov = 32; root.add_child(cam); cam.position = Vector3(0, 1.25, 7.2)
	await process_frame
	day.set_quality(1)
	day.update(0.40, 0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(a, "out", "cast.png"))
	quit()
