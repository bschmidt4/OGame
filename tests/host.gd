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
	game = Game.new()
	root.add_child(game)
	await process_frame
	game.menu.who.text = "Host"
	game.menu.buttons[0].pressed.emit()
	check(await until(func() -> bool: return game.spawned and game.menu == null, 30), "the button starts a world and enters it")
	if game.player == null:
		quit(1)
		return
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
	await tap(KEY_Q)
	check(await until(func() -> bool: return game.session.me.held == "torch", 2), "Q holds the torch")
	await tap(KEY_ENTER)
	check(game.hud.chat_box.visible, "Enter opens chat")
	game.hud.chat_box.text_submitted.emit("hello world")
	check(await until(func() -> bool: return "hello world" in game.hud.chat_log.get_parsed_text(), 3), "and it reaches the world")
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	game.session.stop()
	await create_timer(0.3).timeout
	quit(1 if fails else 0)
