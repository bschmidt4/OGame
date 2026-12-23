extends SceneTree
## The way most people start: press "Start a world on this computer", then use real keys.
## Uses the default port and user folder, so tests/run.sh gives it a private one.

var game: Game
var fails := 0

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: fails += 1

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await process_frame
	return f.call()

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await create_timer(0.1).timeout
	key(k, false)
	await create_timer(0.1).timeout

func _run() -> void:
	# the world that ran here before is still closing and holds the port for a while
	var last := PacketPeerUDP.new()
	last.bind(Cfg.COORD_PORT)
	game = Game.new()
	root.add_child(game)
	await process_frame
	game.menu._create()
	game.menu.creator.pick("hair", 7)
	game.menu.creator.pick("skin", 8)
	var made := game.menu.creator.look
	game.menu.creator.done.emit(made)
	check(game.menu.front.visible and game.my_look() == made, "the creator keeps who you made")
	game.menu.who.text = "Host"
	game.menu.buttons[0].pressed.emit()
	var t := Time.get_ticks_msec()
	create_timer(4.0).timeout.connect(func() -> void: last.close())
	check(await until(func() -> bool: return game.spawned and game.menu == null, 30), "the button starts a world and enters it")
	print("      in the world after %.1f s" % ((Time.get_ticks_msec() - t) / 1000.0))
	if game.player == null:
		quit(1)
		return
	check(game.player.avatar.self_ == made and game.session.names[game.session.pid][2] == made, "and that is who walks in")
	await create_timer(0.4).timeout
	var a := game.player.position
	key(KEY_W, true)
	await create_timer(1.0).timeout
	key(KEY_W, false)
	check(a.distance_to(game.player.position) > 3.0, "W walks")
	await tap(KEY_TAB)
	check(game.hud.bag.visible and game.hud.bag_list.get_child_count() > 0, "Tab opens the satchel")
	await tap(KEY_TAB)
	check(not game.hud.panel_open(), "Tab closes it")
	await tap(KEY_M)
	check(await until(func() -> bool: return game.hud.map.visible and game.hud.map_job == -1 or game.hud.map_img != null, 8), "M draws the map")
	await tap(KEY_M)
	await tap(KEY_B)
	check(game.piece == "foundation", "B starts building")
	await tap(KEY_B)
	check(game.session.me.inv.is_empty() and game.player.avatar.worn == 0, "the game begins in underwear, with nothing")
	await tap(KEY_ENTER)
	check(game.hud.chat_box.visible, "Enter opens chat")
	game.hud.chat_box.text_submitted.emit("hello world")
	check(await until(func() -> bool: return "hello world" in game.hud.chat_log.get_parsed_text(), 3), "and it reaches the world")
	# Esc: settings that last, and a way out
	await tap(KEY_ESCAPE)
	check(game.pause != null and game.player.frozen, "Esc opens the settings, and the figure stands still")
	game.pause._pick("fov", 70.0)
	await tap(KEY_ESCAPE)
	var kept := ConfigFile.new()
	kept.load(Game.ID_FILE)
	check(game.pause == null and game.player.fov == 70.0 and kept.get_value("set", "fov", 0) == 70.0, "a changed setting works at once and is saved")
	# who a swing is aimed at
	var other := Node3D.new()
	var here := game.player.position
	game.player.yaw = 0.0  # looking along -z
	for q: Array in [[true, "", "a stranger in front is struck"], [false, "", "someone who has fallen is not"], [true, "Kin", "nor is an ally"]]:
		other.visible = q[0]
		game.session.names[99] = ["Other", q[1], made]
		game.session.alliance = "Kin"
		other.position = here + Vector3(0.6, 0, -1.4)
		game.bodies = {"p99": {"node": other, "kind": "", "id": 99, "r": Vector2i.ZERO}}
		game.swing_at = 0
		game.strike()
		game.bodies = {}
		check((absf(angle_difference(game.player.facing, atan2(0.6, -1.4))) < 0.02) == (q[0] and q[1] == ""), q[2])
	other.free()
	await tap(KEY_ESCAPE)
	game.pause.left.emit()
	check(await until(func() -> bool: return game.session == null and game.menu != null and game.pause == null, 3), "leaving goes back to the title screen")
	await create_timer(0.3).timeout
	game.menu.buttons[0].pressed.emit()
	check(await until(func() -> bool: return game.spawned and game.menu == null, 20), "and the same world can be entered again")
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	game.session.stop()
	await create_timer(0.3).timeout
	quit(1 if fails else 0)
