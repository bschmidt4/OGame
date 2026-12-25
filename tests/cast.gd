extends SceneTree
## Pictures of the people and creatures, without a server.
## godot --path . -s tests/cast.gd -- --view gear --out f.png      views: start gear faces looks looks2 moves run beasts foes herd strike blow

func _mask(ids: Array) -> int:
	var m := 0
	for id: String in ids: m |= 1 << Items.WORN.find(id)
	return m

func _init() -> void:
	var a := Args.parse()
	var view := Args.one(a, "view", "start")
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
	var flax := ["flax_shirt", "flax_trousers", "foot_wraps"]
	var hide := ["hide_jerkin", "hide_trousers", "hide_boots"]
	var iron := ["iron_cuirass", "iron_greaves", "hide_boots", "iron_helm"]
	var cast := []  # id, gear, held, act, speed, yaw, seconds
	var gap := 1.05
	var eye := [Vector3(0, 1.05, 7.4), Vector3(0, 0.93, 0), 19.0]
	match view:
		"start":
			for i in 6: cast.append([i + 1, [], "", Avatar.IDLE, 0.0, [0.3, -0.3, 2.7, 0.2, 1.4, -0.4][i], 2.0 + i])
		"gear":
			for i in 6: cast.append([i + 1, [flax, hide, iron, hide + ["cloak", "fur_hood"], hide + ["cloak"], iron + ["cloak"]][i], ["", "axe", "iron_sword", "torch", "", ""][i], Avatar.IDLE, 0.0, [0.3, -0.3, 0.35, -0.3, 2.7, 0.9][i], 2.0 + i])
		"faces":
			gap = 0.42
			eye = [Vector3(0, 1.62, 3.0), Vector3(0, 1.60, 0), 15.5 if root.size.x < root.size.y * 2 else 13.0]
			for i in 6: cast.append([i + 1, [] if i % 2 else ["flax_shirt"], "", Avatar.IDLE, 0.0, [0.35, -0.3, 0.1, -0.5, 0.5, -0.1][i], 2.0 + i])
		"looks", "looks2":  # every style, beard and mark, and the shapes at their ends
			gap = 0.40
			eye = [Vector3(0, 1.62, 3.0), Vector3(0, 1.60, 0), 12.0]
			for i in 6: cast.append([i + 1, [] if i % 2 else ["flax_shirt"], "", Avatar.IDLE, 0.0, [0.45, -0.35, 0.15, -0.5, 0.5, -0.2][i], 2.0 + i])
		"tools":
			for i in 4: cast.append([i + 1, [hide + ["rain_cape"], hide, hide + ["rain_cape"], hide][i], ["fang_spear", "rod", "", "fang_spear"][i], Avatar.IDLE, 0.0, [0.5, 0.9, 2.7, -0.6][i], 2.0 + i])
		"moves":
			gap = 1.35
			eye = [Vector3(0, 1.4, 9.5), Vector3(0, 1.15, 0), 21.0]
			for i in 6: cast.append([i + 1, hide if i % 2 else flax, "iron_sword" if i == 5 else "", [Avatar.AIR, Avatar.CLIMB, Avatar.ROLL, Avatar.SWIM, Avatar.IDLE, Avatar.IDLE][i], [0.0, 1.5, 9.0, 2.5, 0.0, 0.0][i], [0.8, 2.6, 0.6, 0.9, 0.7, 0.5][i], 1.3])
		"roll", "heavy":  # a dodge, and a great blow, moment by moment, from the side
			gap = 1.5
			eye = [Vector3(0, 1.4, 9.5), Vector3(0, 0.95, 0), 22.0]
			for i in 6: cast.append([1 if view == "roll" else 2, flax if i % 2 else hide, "" if view == "roll" else "sun_blade", Avatar.ROLL if view == "roll" and i < 5 else Avatar.HIT if view == "roll" else Avatar.IDLE, 7.0 if view == "roll" and i < 5 else 0.0, 1.2, [0.06, 0.16, 0.28, 0.40, 0.54, 0.12][i] if view == "roll" else 0.6])
		"run":  # one stride, frame by frame, from the side
			for i in 6: cast.append([1 if i < 3 else 2, flax if i < 3 else hide + ["cloak"], "", Avatar.RUN if i < 3 else Avatar.SPRINT, 5.4 if i < 3 else 8.6, PI / 2 * 0.86, 1.0 + (i % 3) * (0.09 if i < 3 else 0.08)])
		"beasts", "herd", "strike", "foes", "blow", "mire":
			gap = 2.1
			eye = [Vector3(0, 1.5, 11.0), Vector3(0, 1.6 if view in ["foes", "strike", "blow"] else 1.0, 0), {"beasts": 14.0, "foes": 26.0, "strike": 30.0, "blow": 30.0, "mire": 19.0}.get(view, 18.0)]
	var zoo := []  # kind, act, speed, seconds, yaw, wind-up or follow-through
	match view:
		"beasts": zoo = [["wolf", 0, 0.0, 1.0, 0.9], ["deer", 0, 0.0, 1.0, 0.7], ["boar", 0, 0.0, 1.0, -0.7]]
		"tools": pass
		"mire": zoo = [["mirejaw", 0, 0.0, 1.0, 0.7], ["mirejaw", 1, 4.4, 1.0, 1.35], ["mirejaw", 2, 0.0, 0.7, 0.9]]
		"foes": zoo = [["skeleton", 0, 0.0, 1.0, 0.35], ["giant", 0, 0.0, 1.0, 0.2], ["cyclops", 0, 0.0, 1.0, -0.1], ["soldier", 0, 0.0, 1.0, -0.3]]
		"herd": zoo = [["deer", 1, 2.2, 1.0, 1.45], ["deer", 1, 7.0, 1.0, 1.45], ["wolf", 1, 6.4, 1.05, 1.45], ["boar", 1, 5.0, 1.0, 1.45]]
		"strike": zoo = [["wolf", 2, 0.0, 0.5, 1.2], ["boar", 2, 0.0, 0.5, 1.2], ["skeleton", 2, 0.0, 0.5, 0.7], ["giant", 2, 0.0, 0.5, 0.7], ["soldier", 1, 3.6, 1.0, 1.3]]
		"blow": zoo = [["wolf", 2, 0.0, 0.7, 1.2], ["boar", 2, 0.0, 0.7, 1.2], ["skeleton", 2, 0.0, 0.7, 0.9], ["cyclops", 2, 0.0, 1.0, 0.9], ["deer", -1, 0.0, 1.0, 1.2]]
	for i in zoo.size():
		var c := Creature.new()
		c.setup(zoo[i][0])
		root.add_child(c)
		c.position = Vector3((i - (zoo.size() - 1) * 0.5) * (2.15 if zoo.size() < 5 else 1.75) * (1.35 if view in ["mire", "foes", "strike", "blow"] else 1.0), 0, 0)
		c.rotation.y = zoo[i][4]
		c.last_yaw = zoo[i][4]
		c.mood = 99.0
		for k in int(zoo[i][3] * 60): c.animate(1.0 / 60, maxi(zoo[i][1], 0), zoo[i][2], 1.0)
		if zoo[i][1] < 0: c.fall()
		if view == "blow":
			for k in 10 if zoo[i][1] > 0 else 78: c.animate(1.0 / 60, 0, 0.0, 0.8)
	var who := []
	for i in cast.size():
		var c: Array = cast[i]
		var w := Avatar.new()
		w.setup(c[0])
		if view.begins_with("looks"):
			var n: int = i + (6 if view == "looks2" else 0)
			w.be(PackedByteArray([[0, 1, 0, 0, 1, 1, 0, 1, 0, 0, 1, 0][n], 5, 5, (n * 7 + 2) % 10, [5, 6, 7, 8, 5, 6, 8, 0, 2, 1, 7, 3][n], [1, 0, 4, 2, 6, 10, 0, 7, 3, 2, 9, 5][n], n % 8, [3, 0, 1, 4, 0, 0, 2, 0, 4, 3, 0, 1][n],
				[5, 5, 10, 5, 0, 5, 10, 0, 5, 5, 0, 10][n], [5, 0, 10, 5, 5, 10, 0, 5, 5, 10, 0, 5][n], [5, 10, 0, 5, 0, 5, 10, 5, 0, 5, 10, 5][n], [5, 0, 10, 5, 5, 0, 5, 10, 5, 0, 10, 5][n], [0, 10, 0, 6, 10, 0, 3, 10, 0, 0, 10, 5][n], n % 7, n % 8]))
		root.add_child(w)
		w.position = Vector3((i - (cast.size() - 1) * 0.5) * gap, 0, 0)
		w.rotation.y = c[5]
		w.wear(_mask(c[1]))
		w.hold(c[2])
		who.append(w)
	await process_frame
	cam.fov = eye[2]
	cam.look_at_from_position(eye[0], eye[1])
	day.set_quality(int(Args.one(a, "quality", "1")))
	day.update(float(Args.one(a, "time", "0.42")), 0)
	root.msaa_3d = Viewport.MSAA_4X
	for i in who.size():
		var c: Array = cast[i]
		var at: Vector3 = who[i].position
		for k in int(c[6] * 60):  # really travel, so springs and stride see the true speed
			if c[3] in [Avatar.RUN, Avatar.SPRINT, Avatar.SWIM]:
				who[i].position += who[i].basis.z * c[4] / 60.0
			who[i].animate(1.0 / 60, c[3], c[4])
		if view == "heavy":
			who[i].attack(true)
			for k in [10, 20, 27, 31, 40, 55][i]: who[i].animate(1.0 / 60, Avatar.IDLE, 0.0)
		if view == "moves" and i >= 4:
			who[i].attack()
			for k in (12 if i == 4 else 14): who[i].animate(1.0 / 60, Avatar.IDLE, 0.0)
		who[i].position = at + (Vector3.UP * 0.35 if c[3] == Avatar.AIR else Vector3.ZERO)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Args.one(a, "out", "cast.png"))
	quit()
