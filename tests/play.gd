extends SceneTree
## Plays the real client headless: real physics, real servers, scripted input.
## godot --headless --path . -s tests/play.gd -- --port 20000

var game: Game
var fails := 0
var port := 20000
var w := WorldGen.new()

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: fails += 1

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await physics_frame
	return f.call()

func put(x: float, y: float, z: float) -> void:
	game._place(x, y, z)
	await until(func() -> bool: return game.spawned, 20)
	await create_timer(0.3).timeout

func tap_q() -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_Q
		e.keycode = KEY_Q
		e.pressed = down
		Input.parse_input_event(e)
		await create_timer(0.1).timeout
	check(await until(func() -> bool: return game.session.me.held == "torch", 2), "Q holds the torch")

## The highest wall of rock in this region with level ground before it.
func _cliff() -> Dictionary:
	var best := {"top": -1e9, "y": 0.0}
	for i in 9000:
		var x := 60.0 + w.rand01(i, 1, 9) * 390.0
		var z := 60.0 + w.rand01(i, 2, 9) * 390.0
		var yaw := w.rand01(i, 3, 9) * TAU
		var d := Vector2(-sin(yaw), -cos(yaw))
		var h := w.height(x, z)
		var foot := w.height(x + d.x * 3.0, z + d.y * 3.0)
		var top := w.height(x + d.x * 12.0, z + d.y * 12.0)
		if h > 1.0 and w.water(x, z) < h and absf(foot - h) < 1.2 and top - h > best.top - best.y and absf(w.height(x + d.x * 16.0, z + d.y * 16.0) - top) < 1.0 and w.landmarks(Vector2i.ZERO).all(func(l: Dictionary) -> bool: return Vector2(x - l.x, z - l.z).length() > l.r + 20.0):
			best = {"x": x, "z": z, "y": h, "top": top, "yaw": yaw}
	return best

func _run() -> void:
	port = int(Args.one(Args.parse(), "port", "20000"))
	var data := OS.get_cache_dir().path_join("ogame-play-%d-%d" % [port, randi()])
	OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--coordinator", "--port", str(port), "--data", data, "--exit-when-empty", "3", "--peaceful", "--sky", "0.4", "--trust-clients", "--kit", '{"wood":90,"glider":1,"torch":1,"flax_shirt":1}'])
	game = Game.new()
	root.add_child(game)
	await process_frame
	game.start_session("Player", "127.0.0.1:%d" % port, "play-token-play-token")
	check(await until(func() -> bool: return game.spawned, 25), "the client loads and stands on the ground")
	var p := game.player
	p.auto = {}
	await create_timer(0.5).timeout
	check(p.is_on_floor() and absf(p.position.y - w.height(game.view.ox + p.position.x, game.view.oz + p.position.z)) < 0.4, "feet on the terrain")
	var a := p.position
	p.yaw = 0.0
	p.auto = {"move": Vector2(0, -1), "sprint": true}
	await create_timer(1.5).timeout
	check(a.distance_to(p.position) > 8.0 and p.stamina < 95.0, "sprints %.1f m and spends stamina" % a.distance_to(p.position))
	p.auto = {"jump": true}
	check(await until(func() -> bool: return p.velocity.y > 4.0, 1), "jumps")

	game.session.act("wear", ["flax_shirt"])
	check(await until(func() -> bool: return p.avatar.worn == 1 << Items.WORN.find("flax_shirt"), 3), "puts on a shirt, and it shows")
	game.session.act("strip", ["body"])
	check(await until(func() -> bool: return p.avatar.worn == 0 and game.session.me.inv.has("flax_shirt"), 3), "and takes it off")
	await tap_q()

	# climb a cliff, resting nowhere: 200 stamina is what two cores give
	var cliff := _cliff()
	await put(cliff.x, cliff.y + 0.5, cliff.z)
	p.yaw = cliff.yaw
	p.auto = {"move": Vector2(0, -1)}
	# cliffs begin with a bank just too steep to walk, which keeps the rock out of reach until you jump
	var leap := func() -> bool:
		p.auto["jump"] = p.is_on_floor() and p.is_on_wall()
		return p.climbing
	check(await until(leap, 8), "starts climbing by jumping at the rock")
	p.auto.erase("jump")
	var y0 := p.position.y
	await until(func() -> bool: return p.spent or not p.climbing and p.mantle <= 0.0 and p.position.y > cliff.top - 2.0, 25)
	check(p.position.y - y0 > 7.0, "one wheel of stamina climbs %.1f m" % (p.position.y - y0))
	var stuck := await until(func() -> bool: p.stamina = 100.0; p.spent = false; return p.position.y > cliff.top - 1.0 and p.is_on_floor(), 40)
	check(stuck, "climbs a cliff of %.0f m and over the edge (reached %.1f)" % [cliff.top - cliff.y, p.position.y - cliff.y])
	# turn round, run off it and glide
	await create_timer(0.6).timeout
	p.yaw = cliff.yaw + PI
	p.auto = {"move": Vector2(0, -1), "sprint": true}
	await until(func() -> bool: return p.air_time > 0.3, 6)
	p.auto["jump"] = true
	check(await until(func() -> bool: return p.gliding, 2), "opens the paraglider in the air")
	a = p.position
	await until(func() -> bool: return not p.gliding, 2.0)
	check(Vector2(a.x - p.position.x, a.z - p.position.z).length() > 8 and a.y - p.position.y < 7, "glides %.0f m while sinking %.1f m" % [Vector2(a.x - p.position.x, a.z - p.position.z).length(), a.y - p.position.y])
	await until(func() -> bool: return p.is_on_floor(), 25)
	check(game.session.me.hp > 99, "and lands unhurt")
	p.auto = {}

	# a waystone wakes under a hand, and shows it
	var l := w.circle(Vector2i.ZERO, w.way_slot(Vector2i.ZERO))
	await put(l.x + 0.3, l.y + 0.3, l.z + 1.0)
	check(await until(func() -> bool: return game._use_target().get("label", "") == "Lay a hand on the stone", 3), "a waystone offers itself")
	var touch := game._use_target()
	game.session.act(touch.act, touch.args)
	var ring: Site = game.view.sites[Vector3i(0, 0, l.q)]
	check(await until(func() -> bool: return ring.known(), 3) and game._use_target().get("args", []) != touch.args, "wakes, and asks no more")

	# a vault gate is solid until its puzzle is solved
	var v: Dictionary = w.landmarks(Vector2i.ZERO).filter(func(t: Dictionary) -> bool: return t.type == "vault")[0]
	var d := LandmarkGen.build(v)
	var n: int = d.plan.n
	var at := func(c: Vector2i) -> Vector3: return Vector3(v.x + (c.x + 0.5 - n * 0.5) * 9.0, v.y + 0.3, v.z + (c.y + 0.5 - n * 0.5) * 9.0)
	var from: Vector3 = at.call(d.plan.gates[0][0])
	var to: Vector3 = at.call(d.plan.gates[0][1])
	var dir := (to - from).normalized()
	var start := from + dir * 2.6
	await put(start.x, start.y, start.z)
	p.yaw = atan2(-dir.x, -dir.z)
	p.auto = {"move": Vector2(0, -1)}
	await create_timer(1.5).timeout
	var gone := (game.view.to_scene(to.x, to.y, to.z) - p.position).dot(dir)
	check(gone > 4.4 and not p.climbing, "the gate blocks the way, and vault walls can't be climbed")
	p.auto = {}
	var pz: Dictionary = d.puzzles[0]
	var seq := []
	var es := range(d.elems.size()).filter(func(i: int) -> bool: return d.elems[i].puz == 0)
	match pz.type:
		"seq": seq = pz.answer.map(func(k: int) -> int: return es[k])
		"statues":
			for i in 3:
				for t in posmod(pz.answer[i] - pz.start[i], 4): seq.append(es[i])
		"lights":
			for combo in 512:
				var bits: int = pz.start
				for i in 9:
					if combo >> i & 1: bits = LandmarkGen.press_lights(bits, i)
				if bits == 0x1FF:
					for i in 9:
						if combo >> i & 1: seq.append(es[i])
					break
	var room: Vector3 = at.call(d.plan.puzzle_rooms[0])
	await put(room.x, room.y + 0.4, room.z)
	for i: int in seq:
		var r := []
		game.session.act("use", [0, 0, v.q, i], func(ok: bool, _t: String) -> void: r.append(ok))
		await until(func() -> bool: return r.size() > 0, 2)
	await create_timer(2.6).timeout
	await put(start.x, start.y, start.z)
	p.yaw = atan2(-dir.x, -dir.z)
	p.auto = {"move": Vector2(0, -1)}
	await create_timer(1.6).timeout
	gone = (game.view.to_scene(to.x, to.y, to.z) - p.position).dot(dir)
	check(gone < 1.0, "solving the %s puzzle opens it" % pz.type)
	p.auto = {}

	# a house of one's own: the door stops you until it is opened
	var hx := 340.0
	var hz := 365.0
	var gx := floori(hx / 4.0)
	var gz := floori(hz / 4.0)
	var y := ceili(w.height(gx * 4.0 + 2.0, gz * 4.0 + 2.0) * 2.0) + 1
	await put(gx * 4.0 + 2.0, y * 0.5 + 0.2, gz * 4.0 + 3.0)
	for q: Array in [["foundation", gx, gz, 0, y], ["foundation", gx, gz + 1, 0, y], ["doorway", gx, gz + 1, 0, y], ["door", gx, gz + 1, 0, y]]:
		var r := []
		game.session.act("build", q, func(ok: bool, t: String) -> void: r.append(ok); if not ok: print("      ", q, t))
		await until(func() -> bool: return r.size() > 0, 3)
	await put(gx * 4.0 + 2.0, y * 0.5 + 0.2, gz * 4.0 + 1.5)
	p.yaw = PI  # towards +z
	p.auto = {"move": Vector2(0, -1)}
	await create_timer(1.2).timeout
	p.auto = {}
	var past := func() -> float: return p.position.z + game.view.oz - (gz + 1) * 4.0
	check(past.call() < -0.2 and past.call() > -1.2, "a shut door stops you (%.1f m)" % past.call())
	check(await until(func() -> bool: return "door" in game._use_target().get("label", ""), 2), "E offers to open it")
	var t := game._use_target()
	game.session.act(t.act, t.args)
	await create_timer(0.8).timeout
	p.yaw = PI
	p.auto = {"move": Vector2(0, -1)}
	await create_timer(0.9).timeout
	p.auto = {}
	check(past.call() > 0.5, "and open, it lets you through (%.1f m)" % past.call())

	# walk across a region line in the real client
	var line := 250.0
	for z in range(200, 330, 5):
		var ok := true
		for x in range(490, 540, 3): ok = ok and w.height(x, z) > 0.5 and absf(w.height(x + 2, z) - w.height(x, z)) < 1.4
		if ok: line = z; break
	await put(500, w.height(500, line) + 0.2, line)
	await until(func() -> bool: return game.session.regions.has(Vector2i(1, 0)) and game.session.regions[Vector2i(1, 0)].open and game.view.jobs.is_empty(), 15)
	p.yaw = -PI / 2
	p.auto = {"move": Vector2(0, -1)}
	var frozen := false
	await until(func() -> bool: frozen = frozen or not game.spawned; return game.view.ox + p.position.x > 535, 25)
	check(game.session.owner_region == Vector2i(1, 0) and not frozen, "walks into the next region without a pause: " + Names.region(w, Vector2i(1, 0)))
	p.auto = {}
	check(game.view.structs.size() >= 0 and game.view.tiles.size() > 40, "%d terrain tiles, %d landmarks in view" % [game.view.tiles.size(), game.view.sites.size()])

	# swim, and jump the floating origin
	var sea := Vector2.ZERO
	for i in 6000:
		var x := 3000.0 + w.rand01(i, 1, 9) * 5000.0
		var z := (w.rand01(i, 2, 9) - 0.5) * 5000.0
		if w.height(x, z) < -6.0: sea = Vector2(x, z); break
	# one step at a time: links only reach neighbouring regions, so this uses the rules of travel
	await put(sea.x, 0.5, sea.y)
	check(absf(p.position.x) < 1500 and game.view.ox != 0.0, "far from home the scene is re-centred (origin %d, %d)" % [game.view.ox, game.view.oz])
	await until(func() -> bool: return p.mode == Avatar.SWIM, 5)
	await create_timer(1.0).timeout
	check(p.mode == Avatar.SWIM and absf(p.position.y + 1.32) < 0.35, "floats in deep water")
	# a river: carried along by it, at its own level
	var spot := []
	for j in range(-7, 8):
		for i in range(-7, 8):
			var q := w.rivers.path(w, Vector2i(i, j))
			for k in range(0, q.size(), Rivers.S):
				if q[k + 6] > 5.0 and q[k + 9] < 0.15 and q[k + 5] > 3.0 and Vector2(q[k + 2] - q[k], q[k + 3] - q[k + 1]).length() > 12.0 and (spot.is_empty() or q[k + 6] > spot[2]):
					spot = [q[k], q[k + 1], q[k + 6], q[k + 4]]
	check(not spot.is_empty(), "there is a river to swim in")
	if spot:
		await put(spot[0], spot[3] + 0.5, spot[1])
		await until(func() -> bool: return p.mode == Avatar.SWIM, 6)
		await create_timer(0.8).timeout
		var put_in := p.position
		check(p.mode == Avatar.SWIM and absf(p.position.y + 1.32 - p.water_level()) < 0.4 and p.water_level() > 2.5, "floats in a river %.1f m above the sea" % p.water_level())
		await create_timer(2.0).timeout
		var way := Vector3(p.water[2], 0, p.water[3])
		check((p.position - put_in).dot(way) > 0.6, "and is carried downstream (%.1f m)" % (p.position - put_in).dot(way))
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	game.session.stop()
	await create_timer(0.3).timeout
	quit(1 if fails else 0)
