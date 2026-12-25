extends SceneTree
## Building pieces on a bare floor, without a world: quick to run while working on them. Prints what each costs.
## godot --path . -s tests/pieces.gd -- --out DIR --view wood,stone,iron,room0,room1,room2,things,post --time 0.4 [--lod 2] [--wet 1]

var view := WorldView.new()
var day := Daylight.new()
var cam := Camera3D.new()

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := Args.parse()
	if a.has("count"):
		_count()
		quit()
		return
	var s := Session.new()
	view.session = s
	view.add_child(s)
	root.add_child(view)
	root.add_child(day)
	day.set_quality(int(Args.one(a, "quality", "1")))
	root.msaa_3d = int(Args.one(a, "msaa", "0")) as Viewport.MSAA
	root.mesh_lod_threshold = float(Args.one(a, "lod", "1"))
	cam.fov = 50
	root.add_child(cam)
	var turf := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(120, 120)
	turf.mesh = p
	turf.material_override = Meshes.toon("turf", {"tint": Color(0.36, 0.44, 0.17), "paint_amount": 0.5, "paint_scale": 0.125})
	turf.position.y = view.gen.height(18.0, 18.0)
	root.add_child(turf)
	var floor_ := ceili(turf.position.y * 2.0) + 1
	for m in 3: _house(m, m * 5 + 3, 3, floor_)
	var i := 0
	for t: String in ["workbench", "furnace", "chest", "bed", "totem", "campfire", "keg", "pack"]:
		view._struct_set(Vector2i.ZERO, "d:%d" % i, {"t": t, "x": 13.0 + i * 1.9 - (0.0 if i < 4 else 7.0), "h": turf.position.y, "z": 34.0 + (0.0 if i < 4 else 2.4), "yaw": 0.0})
		i += 1
	var h := floor_ * 0.5
	day.wet = float(Args.one(a, "wet", "0"))
	day.update(float(Args.one(a, "time", "0.4")), 0.0)
	RenderingServer.global_shader_parameter_set("cloud_area", Vector4.ZERO)
	print("shapes ready after %d ms" % Time.get_ticks_msec())
	while not Pieces.orders.is_empty() or not view.unsettled.is_empty(): await process_frame
	for v in Args.one(a, "view", "wood,stone,iron,things").split(","):
		var k := maxi(["wood", "stone", "iron"].find(v.rstrip("0123456789")), int(v.right(1)))
		var x := (k * 5 + 3) * 4.0
		match v.rstrip("0123456789"):
			"wood", "stone", "iron": _aim(Vector3(x + 9.0, h + 2.4, 28.5), Vector3(x + 3.6, h + 1.35, 17.0))
			"close": _aim(Vector3(x + 5.9, h + 1.7, 20.3), Vector3(x + 5.1, h + 1.55, 16.0))
			"back": _aim(Vector3(x - 5.0, h + 3.2, 4.0), Vector3(x + 4.0, h + 1.4, 13.0))
			"room": _aim(Vector3(x + 7.5, h + 1.75, 15.4), Vector3(x + 1.0, h + 1.35, 12.6))
			"roof": _aim(Vector3(x + 11.0, h + 6.4, 23.0), Vector3(x + 4.0, h + 3.4, 14.0))
			"up": _aim(Vector3(x + 7.2, h + 1.0, 15.2), Vector3(x + 1.5, h + 3.6, 13.0))
			"stairs": _aim(Vector3(x + 13.5, h + 1.8, 21.5), Vector3(x + 9.6, h + 0.9, 14.0))
			"things": _aim(Vector3(15.0 + k * 3.4, turf.position.y + 2.4, 39.2), Vector3(14.6 + k * 3.4, turf.position.y + 0.8, 34.8))
			"all": _aim(Vector3(34.0, h + 5.0, 46.0), Vector3(34.0, h + 1.0, 16.0))
		for j in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [Args.one(a, "out", "/tmp"), v])
		print("%d ms  " % Time.get_ticks_msec(), "%s: %d triangles, %d draw calls" % [v, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()

func _aim(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
	RenderingServer.global_shader_parameter_set("player_pos", from)

func _house(m: int, gx: int, gz: int, y: int) -> void:
	var put := func(t: String, x: int, z: int, e: int, up: int, more := {}) -> void:
		var s := {"t": t, "gx": gx + x, "gz": gz + z, "e": e, "y": y + up, "mat": m, "hp": 1.0}
		s.merge(more, true)
		view._struct_set(Vector2i.ZERO, Building.key(t, s.gx, s.gz, e, s.y), s)
	for i in 2:
		put.call("foundation", i, 0, 0, 0)
		put.call("wall", i, 0, 0, 0)
		put.call("roof", i, 0, 0, 6)
	put.call("doorway", 0, 1, 0, 0)
	put.call("door", 0, 1, 0, 0, {"mat": 2 if m else 0, "open": true} if Args.parse().has("ajar") else {"mat": 2 if m else 0})
	put.call("window", 1, 1, 0, 0)
	put.call("wall", 0, 0, 1, 0)
	put.call("wall", 2, 0, 1, 0)
	put.call("foundation", 0, 1, 0, 0)
	put.call("foundation", 2, 0, 0, 0)
	put.call("stairs", 2, 0, 0, 0)
	for t: Array in [["bed", 0.8, 1.4, 0.0], ["chest", 2.0, 0.6, 0.0], ["furnace", 3.6, 1.1, 0.0], ["workbench", 5.6, 0.65, 0.0]]:
		view._struct_set(Vector2i.ZERO, "%s%d" % [t[0], m], {"t": t[0], "x": gx * 4.0 + t[1], "h": y * 0.5, "z": gz * 4.0 + t[2], "yaw": t[3]})

## Triangles of every piece near, in the middle distance and far off, how large it is and how long it took to make.
func _count() -> void:
	Mason.surface()
	for t: String in Items.BUILD.keys() + ["post", "pack"]:
		for mat in 3 if t in Items.GRID or t == "post" else 1:
			if t == "door" and mat == 1: continue
			var from := Time.get_ticks_usec()
			var m := Pieces.make(t, mat, 0, 15 if t in ["foundation", "roof"] else 3 if t == "post" else 2)
			var laid := Time.get_ticks_usec()
			m.done()
			print("%-11s %d  near %5d  mid %5d  far %4d  %5.0f KB  %5.1f ms to lay, %4.1f to pack" % [t, mat, m.triangles(), m.triangles(Mason.MID), m.triangles(Mason.FAR), m._v.size() * 32 / 1024.0, (laid - from) / 1000.0, (Time.get_ticks_usec() - laid) / 1000.0])
