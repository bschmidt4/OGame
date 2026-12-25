extends SceneTree
## Fights a great foe with the real client against real servers: the mist, the fight, rolling, the lock,
## breaking its stance, the spoils, the opened hoard, and waking by the ember after a fall.
## godot --headless --path . -s tests/fight.gd -- --who court|lair --port 26000

var game: Game
var fails := 0
var w := WorldGen.new()
var tally := {"rolls": 0, "slips": 0, "hits": 0, "ouch": 0.0, "broken": 0, "crit": 0, "rage": 0, "moves": {}, "fell": 0, "wake": 0}

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what, "  [%.0fs]" % (Time.get_ticks_msec() / 1000.0))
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

func find(type: String) -> Dictionary:
	for ring in 12:
		for rz in range(-ring, ring + 1):
			for rx in range(-ring, ring + 1):
				if maxi(absi(rx), absi(rz)) == ring:
					for lm: Dictionary in w.landmarks(Vector2i(rx, rz)):
						if lm.type == type: return lm
	return {}

func boss() -> Boss:
	for b: Dictionary in game.bodies.values():
		if b.node is Boss: return b.node
	return null

## Turns to it, keeps in reach, strikes in the gaps, and rolls when a blow is about to fall.
func duel(secs: float, stop: Callable) -> void:
	var p := game.player
	var end := Time.get_ticks_msec() + int(secs * 1000)
	var dodged := {}
	while Time.get_ticks_msec() < end and not stop.call():
		await physics_frame
		var f := boss()
		if f == null: continue
		if p.target == null: game._lock()
		p.auto = {"move": Vector2.ZERO}
		var mv: Dictionary = Bosses.KIND[f.kind].moves.get(f.move, {})
		var e := f.clock_()
		var danger := false
		for h: Dictionary in mv.get("hits", []):
			var falls: float = h.t + (f.position.distance_to(p.position) / h.v if h.kind == "ring" else 0.0)
			if e > falls - 0.9 and e < falls + 0.2: danger = true
			if e > falls - 0.12 and e < falls and not dodged.has([f.move, h.t]) and p.roll <= 0.0:
				dodged[[f.move, h.t]] = true
				tally.rolls += 1
				p.auto = {"move": Vector2(1, 0), "drop": true}
		if mv.is_empty(): dodged.clear()
		var d := Vector2(f.position.x - p.position.x, f.position.z - p.position.z).length()
		if p.roll <= 0.0 and d > Bosses.KIND[f.kind].body + 2.4: p.auto["move"] = Vector2(0, -1)
		elif not danger and p.roll <= 0.0 and not p.spent and p.stamina > 25.0: game.strike(1 if f.move == "broken" or randf() < 0.3 else 0)
		if game.session.me.get("hp", 100.0) < 55.0: game._heal()

func _heard(m: Array) -> void:
	match m[0]:
		"slip": tally.slips += 1
		"ouch":
			tally.hits += 1
			tally.ouch += m[1]
		"fell": tally.fell += 1
		"boss":
			if m[4] == "do": tally.moves[m[5][0]] = tally.moves.get(m[5][0], 0) + 1
			elif tally.has(m[4]): tally[m[4]] += 1

func _run() -> void:
	var a := Args.parse()
	var who := Args.one(a, "who", "court")
	var port := int(Args.one(a, "port", "26000"))
	var kind := "warden" if who == "court" else "rimefang"
	var data := OS.get_cache_dir().path_join("ogame-fight-%d-%d" % [port, randi()])
	OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--coordinator", "--port", str(port), "--data", data, "--exit-when-empty", "3", "--sky", "0.4", "--trust-clients", "--kit", Args.json({"sun_blade": 1, "stew": 30, "hide_coat": 1})])
	game = Game.new()
	root.add_child(game)
	await process_frame
	game.start_session("Player", "127.0.0.1:%d" % port, "fight-token-fight-token")
	check(await until(func() -> bool: return game.spawned, 25), "the client is in the world")
	var p := game.player
	p.auto = {}
	game.session.event.connect(_heard)
	game.session.act("hold", ["sun_blade"])
	var lm := find(who)
	var def := LandmarkGen.build(lm)
	var ember: int = def.elems.find_custom(func(e: Dictionary) -> bool: return e.type == "ember")
	var chest: int = def.elems.find_custom(func(e: Dictionary) -> bool: return e.type == "chest")
	var r := Cfg.region_of(lm.x, lm.z)
	var at: Vector3 = def.elems[ember].p
	await put(lm.x + at.x, lm.y + at.y + 0.6, lm.z + at.z + 1.2)
	var said := []
	game.session.act("use", [r.x, r.y, lm.q, ember], func(ok: bool, t: String) -> void: said.append([ok, t]))
	check(await until(func() -> bool: return said.size() > 0, 4) and said[0][0], "rests by the ember")
	check(await until(func() -> bool: return boss() != null, 6), "the keeper can be seen from outside")
	if boss() == null:
		return _end()
	check(not boss().awake, "and sleeps")
	# through the mist
	p.position = game.view.to_scene(lm.x, lm.y + 0.6, lm.z + def.mist.p.z + 2.5)
	await create_timer(0.3).timeout
	p.yaw = 0.0
	p.auto = {"move": Vector2(0, -1), "sprint": true}
	check(await until(func() -> bool: return tally.wake > 0, 9), "walking in through the mist wakes it")
	check(await until(func() -> bool: return not game.hud.foe.is_empty(), 3), "its name stands across the screen")
	p.auto = {}
	# the first time, stand there and fall
	var y0 := p.position
	check(await until(func() -> bool: return game.session.me.get("dead", false), 45), "who stands still falls (%d blows)" % tally.hits)
	check(tally.hits > 1, "after more than one blow")
	check(p.position.distance_to(y0) > 0.5, "and is thrown about")
	game.session.act("respawn", [])
	check(await until(func() -> bool: return game.spawned and not game.session.me.get("dead", false) and p.position.distance_to(game.view.to_scene(lm.x + at.x, lm.y + at.y, lm.z + at.z)) < 5.0, 12), "wakes beside the ember")
	game.session.act("hold", ["sun_blade"])
	check(await until(func() -> bool: return boss() != null and not boss().awake, 14), "it goes back to sleep once alone")
	# what we carried fell with us; the kit is given again only to newcomers, so fetch it
	await create_timer(0.4).timeout
	for k: String in game.view.structs.keys():
		var m: Array = game.view.structs[k].get_meta("struct")
		var s: Dictionary = game.session.regions[m[0]].structs.get(m[1], {})
		if s.get("t", "") != "pack": continue
		var c: Array = Building.pos(s)
		await put(c[0], c[1] + 0.4, c[2] + 0.5)
		for k2: String in ["sun_blade", "stew"]: game.session.act("stash", [m[0].x, m[0].y, m[1], k2, -99])
		await until(func() -> bool: return game.session.me.inv.has("stew"), 3)
	game.hud.close_panels()
	game.session.act("hold", ["sun_blade"])
	check(await until(func() -> bool: return game.session.me.held == "sun_blade", 4), "gets the lost pack back")
	var was: int = tally.hits
	await duel(75.0, func() -> bool: return tally.fell > 0)
	print("      ", tally)
	check(tally.fell == 1, "%s is felled" % Bosses.KIND[kind].title)
	check(tally.broken > 0 and tally.crit > 0, "its stance was broken, and punished")
	check(tally.rage == 1, "it changed half way")
	check(tally.slips > 0, "rolls carry us through blows (%d rolls, %d blows slipped, %d taken)" % [tally.rolls, tally.slips, tally.hits - was])
	p.auto = {}
	check(await until(func() -> bool: return game.session.me.inv.has("sunstone" if kind == "warden" else "rimeheart"), 4), "its heart is ours")
	check(await until(func() -> bool: return game.hud.foe.is_empty() and game.player.target == null, 8), "the bar and the lock are gone")
	at = def.elems[chest].p
	await put(lm.x + at.x, lm.y + at.y + 0.6, lm.z + at.z + 1.6)
	said.clear()
	game.session.act("use", [r.x, r.y, lm.q, chest], func(ok: bool, t: String) -> void: said.append([ok, t]))
	check(await until(func() -> bool: return said.size() > 0, 4) and said[0][0], "the hoard opens (%s)" % str(said))
	_end()

func _end() -> void:
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	game._leave("")
	await create_timer(0.3).timeout
	quit(1 if fails else 0)
