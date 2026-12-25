extends SceneTree
## Drives the real client through scripted scenes and saves screenshots.
## godot --path . -s tests/shots.gd -- --out DIR --port 19500 --scenes meadow,climb

var game: Game
var out := ""
var port := 19500
var coord := 0
var w := WorldGen.new()

func _init() -> void:
	_run.call_deferred()

func wait(s: float) -> void:
	await create_timer(s).timeout

func shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/%s.png" % n)
	RenderingServer.render_loop_enabled = false
	print("shot ", n, " at ", game.hud.where, " y ", game.player.position.y, " mode ", game.player.mode, " fps ", Engine.get_frames_per_second())

## Moves the player on the server too, by asking the test-only state it was born with.
func jump_to(x: float, z: float, up := 0.2) -> void:
	game._place(x, w.height(x, z) + up, z)
	await until(func() -> bool: return game.spawned and game.view.jobs.is_empty() and game.view.grass_jobs.is_empty() and game.view.done.is_empty(), 60)
	await wait(0.4)

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await process_frame
	return false

func face(yaw: float, pitch: float, zoom := 5.2) -> void:
	game.player.yaw = yaw; game.player.pitch = pitch; game.player.zoom = zoom

func _run() -> void:
	var a := Args.parse()
	Engine.max_physics_steps_per_frame = 60
	out = Args.one(a, "out", "/tmp")
	port = int(Args.one(a, "port", "19500"))
	var data := OS.get_cache_dir().path_join("ogame-shots-%d" % port)
	coord = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--coordinator", "--port", str(port), "--data", data, "--exit-when-empty", "3", "--peaceful", "--trust-clients", "--kit", Args.one(a, "kit", '{"wood":400,"stone":400,"fiber":60,"hide":20,"iron_sword":1,"axe":1,"iron":20,"shard":8,"core":1,"meat":4,"mushroom":6,"hide_jerkin":1,"hide_trousers":1,"hide_boots":1,"cloak":1,"iron_helm":1,"rod":1}')])
	game = Game.new()
	RenderingServer.render_loop_enabled = false  # a software renderer cannot load and draw at once
	root.add_child(game)
	await process_frame
	game.view.builds_per_frame = 60
	game.force_time = float(Args.one(a, "time", "0.40"))
	await until(func() -> bool: return game.view.tiles.size() > 60 and game.view.jobs.is_empty() and game.view.done.is_empty(), 25)
	print("menu loaded after ", Time.get_ticks_msec(), " ms, quality ", game.quality)
	game.menu.who.text = ""
	RenderingServer.render_loop_enabled = true
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/menu.png")
	print("menu drawn after ", Time.get_ticks_msec(), " ms")
	RenderingServer.render_loop_enabled = false
	game.start_session("Shot%d" % (randi() % 9999), "127.0.0.1:%d" % port, "shot-token-shot-token")
	await until(func() -> bool: return game.player != null, 20)
	game.player.auto = {}
	game.view.builds_per_frame = 60  # the software renderer manages only a few frames a second
	root.msaa_3d = Viewport.MSAA_DISABLED
	print("in world after ", Time.get_ticks_msec(), " ms")
	await until(func() -> bool: return game.spawned and game.view.jobs.is_empty() and game.view.done.is_empty(), 60)
	game.hud.hint = ""
	print("loaded after ", Time.get_ticks_msec(), " ms, ", game.view.tiles.size(), " tiles, fps ", Engine.get_frames_per_second())
	for s in Args.one(a, "scenes", "meadow").split(","):
		await call("_" + s)
	game.session.stop()
	await wait(0.2)
	quit()

func _meadow() -> void:
	face(0.6, -0.12)
	await wait(1.0)
	await shot("meadow")
	game.player.auto = {"move": Vector2(0, -1), "sprint": true}
	await wait(1.5)
	await shot("sprint")
	game.player.auto = {}

## The first minute: nothing but underwear. Use with --kit {}
func _wake() -> void:
	face(2.6, -0.12, 3.4)
	game.player.facing = 2.6
	await wait(1.2)
	await shot("wake")

## Creatures set down by hand around the player, on whatever ground is there.
func _wild() -> void:
	var here: Vector3 = game.player.position
	var fwd := Vector3(-sin(0.6), 0, -cos(0.6))
	var side := Vector3(-fwd.z, 0, fwd.x)
	var all := []
	for q: Array in [["deer", 9.0, -3.6, 7.0, 1], ["deer", 11.5, -6.0, 7.0, 1], ["boar", 5.5, 2.6, 0.0, 2], ["wolf", 7.0, 4.6, 6.4, 1], ["grub", 6.0, -1.2, 4.6, 1], ["brute", 9.5, 1.4, 0.0, 2]]:
		var c := Creature.new()
		c.setup(q[0])
		game.view.content.add_child(c)
		c.position = here + fwd * q[1] + side * q[2]
		c.position.y = game._land(c.position)
		var to := here - c.position
		c.rotation.y = atan2(to.x, to.z) if q[0] != "deer" else atan2(-side.x, -side.z)
		c.last_yaw = c.rotation.y
		all.append([c, q])
	face(0.6, -0.10, 5.0)
	game.player.facing = 0.6 + PI
	game.player.auto = {}
	await wait(0.8)
	for i in 34:
		for q: Array in all: q[0].animate(1.0 / 60, q[1][4], q[1][3], 1.0)
	await shot("wild")
	for q: Array in all: q[0].queue_free()

func _dressed() -> void:
	for id: String in ["hide_jerkin", "hide_trousers", "hide_boots", "cloak"]:
		game.session.act("wear", [id])
	game.session.act("hold", ["iron_sword"])
	await wait(0.8)
	face(0.9, -0.10, 4.2)
	game.player.auto = {"move": Vector2(0, -1), "sprint": true}
	await wait(1.6)
	await shot("dressed_run")
	game.player.auto = {}

func _lm(type: String) -> Dictionary:
	for l: Dictionary in w.landmarks(Vector2i.ZERO):
		if l.type == type: return l
	return {}

func _stones() -> void:
	var l := _lm("stones")
	await jump_to(l.x + 7, l.z + 15)
	face(0.42, 0.04, 6.0)
	await wait(0.6)
	await shot("stones")

func _climb() -> void:
	var at := _wall()
	await jump_to(at[0], at[1], 0.3)
	face(at[2] + 0.35, 0.1, 5.5)
	game.player.auto = {"move": Vector2(0, -1).rotated(0.35)}
	await wait(3.2)
	await shot("climb")

## Before a wall of rock: x, z and the way to face it.
func _wall() -> Array:
	var best := [256.0, 256.0, 0.0]
	var most := 0.0
	for i in 6000:
		var x := 60.0 + w.rand01(i, 1, 9) * 390.0
		var z := 60.0 + w.rand01(i, 2, 9) * 390.0
		var yaw := w.rand01(i, 3, 9) * TAU
		var d := Vector2(-sin(yaw), -cos(yaw))
		var h := w.height(x, z)
		var up := w.height(x + d.x * 9.0, z + d.y * 9.0) - h
		if h > 1.0 and up > most and absf(w.height(x - d.x * 4.0, z - d.y * 4.0) - h) < 1.5:
			most = up
			best = [x, z, yaw]
	return best

func _vista() -> void:
	var at := _wall()
	var d := Vector2(-sin(at[2]), -cos(at[2]))
	await jump_to(at[0] + d.x * 16.0, at[1] + d.y * 16.0, 0.3)
	face(at[2] + PI, -0.22, 5.0)
	await wait(0.6)
	await shot("vista")
	game.player.position.y += 25
	game.player.gliding = true
	game.player.auto = {"move": Vector2(0, -1)}
	await wait(1.2)
	await shot("glide")
	game.player.auto = {}

func _vault() -> void:
	var l := _lm("vault")
	var d := LandmarkGen.build(l)
	var n: int = d.plan.n
	var c := func(v: Vector2i) -> Vector2: return Vector2(l.x + (v.x + 0.5 - n * 0.5) * 9.0, l.z + (v.y + 0.5 - n * 0.5) * 9.0)
	var e: Vector2 = c.call(d.plan.entrance)
	await jump_to(e.x + 12, e.y + 26, 0.2)
	face(0.45, -0.02, 6.0)
	await wait(0.5)
	await shot("vault_out")
	for g in 2:
		var p: Vector2 = c.call(d.plan.puzzle_rooms[g])
		await jump_to(p.x + 1.2, p.y + 3.2, 0.3)
		face(0.35, -0.42, 4.2)
		await wait(0.5)
		await shot("vault_%s%d" % [d.puzzles[g].type, g])
	var q: Vector2 = c.call(d.plan.clue_rooms[2])
	await jump_to(q.x + 0.5, q.y + 0.6, 0.3)
	face(-0.75, -0.02, 2.4)
	await wait(0.5)
	await shot("vault_clue")

func _camp() -> void:
	var l := _lm("camp")
	await jump_to(l.x + 7, l.z + 18)
	face(0.35, -0.14, 5.0)
	await wait(1.6)
	await shot("camp")

func _abbey() -> void:
	var l := _lm("abbey")
	await jump_to(l.x + 9, l.z + 41)
	face(0.30, 0.10, 6.0)
	await wait(0.6)
	await shot("abbey")

func _panels() -> void:
	game.hud.toggle_bag()
	await wait(0.4)
	await shot("bag")
	game.hud.toggle_map()
	await until(func() -> bool: return game.hud.map_tex != null, 10)
	await wait(0.3)
	await shot("map")
	game.hud.close_panels()

func _far(n: String, biome: int) -> void:
	for i in 4000:
		var x := 600.0 + w.rand01(i, 1, 9) * 9000.0
		var z := -4500.0 + w.rand01(i, 2, 9) * 9000.0
		var h := w.height(x, z)
		if w.biome(x, z) == biome and h > (35.0 if biome == 4 else 3.0) and w.biome(x + 150, z - 150) == biome and absf(w.height(x + 3, z) - h) < 1.0 and w.height(x - 120, z - 160) > 4.0:
			await jump_to(x, z)
			face(0.6, -0.08, 5.5)
			await wait(0.8)
			await shot(n)
			return
	print("no site for ", n)

## Beside a pool in the drowned fens: a line in the water, a bite, and something that was a log a moment ago.
func _fen() -> void:
	for i in 20000:
		var x := (w.rand01(i, 5, 9) - 0.5) * 12000.0
		var z := (w.rand01(i, 6, 9) - 0.5) * 12000.0
		if WorldGen.fenny(w.climate(x, z)) < 0.98 or w.height(x, z) < 0.35 or w.height(x, z) > 2.5 or w.height(x, z - 8.0) > -0.8 or w.height(x, z - 20.0) > -0.5: continue
		await jump_to(x, z)
		face(0.35, -0.16, 5.0)
		print("held ", await act("hold", ["rod"]))
		await until(func() -> bool: return game.session.me.held == "rod", 5)
		game.player.yaw = 0.0
		game.strike()
		await until(func() -> bool: return not game.lines.is_empty(), 5)
		face(0.35, -0.16, 5.0)
		await wait(1.5)
		await shot("fishing")
		await until(func() -> bool: return game.lines.is_empty() or game.lines[game.session.pid].dip > 0.0, 15)
		var fish: int = game.session.me.inv.get("fish", 0)
		game.swing_at = 0
		game.strike()
		print("caught ", await until(func() -> bool: return game.session.me.inv.get("fish", 0) > fish, 5), " bodies ", game.bodies.values().map(func(b: Dictionary) -> String: return b.kind))
		var c := Creature.new()
		c.setup("mirejaw")
		game.view.content.add_child(c)
		c.position = game.player.position + Vector3(-1.5, 0, -7.0)
		c.position.y = -game.view.oy - 0.36 if "oy" in game.view else -0.36
		c.rotation.y = 0.5
		for k in 40: c.animate(1.0 / 60, 1, 3.0, 1.0)
		await shot("mirejaw")
		return

func act(n: String, args: Array) -> bool:
	var r := []
	game.session.act(n, args, func(ok: bool, _t: String) -> void: r.append(ok))
	await until(func() -> bool: return not r.is_empty(), 5)
	return not r.is_empty() and r[0]

func _night() -> void:
	game.force_time = 0.93
	await jump_to(262, 250)
	face(2.6, 0.02, 5.5)
	await wait(0.6)
	await shot("night")


func _forest() -> void: await _far("forest", 1)
func _autumn() -> void: await _far("autumn", 2)
func _desert() -> void: await _far("desert", 3)
func _snow() -> void: await _far("snow", 4)

func _shore() -> void:
	for i in 6000:
		var x := (w.rand01(i, 1, 9) - 0.5) * 9000.0
		var z := (w.rand01(i, 2, 9) - 0.5) * 9000.0
		var h := w.height(x, z)
		if h > 1.5 and h < 3.5 and w.height(x, z - 25) < -1.0 and w.height(x - 30, z - 60) < -4.0 and w.height(x, z - 300) > 25.0:
			await jump_to(x, z)
			face(0.1, -0.12, 5.5)
			await wait(0.8)
			await shot("shore")
			return

func _build() -> void:
	var x := 326.0
	var z := 350.0
	await jump_to(x + 1, z + 1, 6.0)
	var gx := floori(x / 4.0)
	var gz := floori(z / 4.0)
	var y := 0
	for i in 4: y = maxi(y, ceili(w.height((gx + i % 2 + 0.5) * 4, (gz + i / 2 + 0.5) * 4) * 2.0) + 1)
	var list := []
	for i in 2:
		for j in 2: list.append(["foundation", gx + i, gz + j, 0, y])
	for i in 2:
		list.append(["wall", gx + i, gz, 0, y]); list.append(["doorway" if i else "window", gx + i, gz + 2, 0, y])
		if i: list.append(["door", gx + i, gz + 2, 0, y])
		list.append(["wall", gx, gz + i, 1, y]); list.append(["window", gx + 2, gz + i, 1, y])
	for i in 2:
		for j in 2: list.append(["roof", gx + i, gz + j, 0, y + 6])
	list.append(["campfire", gx * 4 + 14.0, w.height(gx * 4 + 14.0, gz * 4 + 9.0), gz * 4 + 9.0, 0.0])
	list.append(["totem", gx * 4 - 2.0, w.height(gx * 4 - 2.0, gz * 4 + 10.0), gz * 4 + 10.0, 0.4])
	for p: Array in list:
		var done := []
		game.session.act("build", p, func(ok: bool, t: String) -> void: done.append(ok); if not ok: print(p, t))
		await until(func() -> bool: return done.size() > 0, 5)
	await jump_to(x + 8, z + 15)
	face(0.55, -0.12, 5.0)
	game.piece = "foundation"
	await wait(0.6)
	await shot("build")
	game.piece = ""
	# work on the wall, then blow it in
	var side := Building.key("wall", gx, gz + 1, 1, y)
	await jump_to(x - 5.5, z + 3.5)
	face(-1.45, -0.02, 3.2)
	game.session.act("hold", ["axe"])
	await wait(0.7)
	await shot("aimed")
	var kx := gx * 4.0 - 0.8
	game.session.act("build", ["keg", kx, w.height(kx, gz * 4.0 + 6.0), gz * 4.0 + 6.0, 0.0], func(ok: bool, t: String) -> void: print("keg ", ok, t))
	await jump_to(x - 9.5, z + 7.0)
	face(-1.0, -0.06, 4.0)
	await wait(1.0)
	await shot("keg")
	await until(func() -> bool: return game.player.shake > 0.0, 12)
	await wait(0.12)
	await shot("blast")
	await wait(0.9)
	await shot("smoke")
	print("side wall stands: ", game.session.regions[Vector2i.ZERO].structs.has(side))

## A meadow foot of a tall cliff, a brink to look out from, and a wide view of the range.
func _cliff() -> void:
	var best := [0.0, 0.0, 0.0, 0.0]
	for i in 6000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 1500.0
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 1500.0
		var h := w.raw_height(x, z)
		if h < 3.0: continue
		for k in 4:
			var d := Vector2.from_angle(k * PI / 2 + 0.4)
			var rise := w.raw_height(x + d.x * 45, z + d.y * 45) - h
			if rise > best[0] and absf(w.raw_height(x + d.x * 18, z + d.y * 18) - h) < 4.0:
				best = [rise, x, z, d.angle()]
	print("cliff ", best)
	await jump_to(best[1], best[2])
	face(-best[3] - PI / 2, 0.14, 6.0)
	await wait(0.6)
	await shot("cliff")
	var d := Vector2.from_angle(best[3])
	for i in range(80, 10, -1):  # back up to the brink
		if w.raw_height(best[1] + d.x * i, best[2] + d.y * i) > w.raw_height(best[1] + d.x * 80, best[2] + d.y * 80) - 3.0: continue
		await jump_to(best[1] + d.x * (i + 6), best[2] + d.y * (i + 6))
		break
	face(-best[3] + PI / 2, -0.16, 6.0)
	await wait(0.6)
	await shot("brink")

func _range() -> void:
	await jump_to(256, 256)
	for k in 4:
		face(0.85 + k * PI / 2, -0.06, 6.0)
		await wait(0.4)
		await shot("range%d" % k)
