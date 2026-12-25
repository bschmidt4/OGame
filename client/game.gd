class_name Game
extends Node
## The client: menu, then session + world + player + HUD.

const ID_FILE := "user://identity.cfg"
const FIST_REACH := 3.4

var menu: Menu
var session: Session
var view: WorldView
var player: Player
var hud: Hud
var day: Daylight
var sfx := Sfx.new()
var cfg := ConfigFile.new()
const SENS := 0.0026
var settings := Pause.DEFAULTS.duplicate()
var pause: Pause
var target := {}       # what E would use
var target_clock := 0.0
var ready_to_play := false
var spawned := false
var spawn_at := [0.0, 0.0, 0.0]
var dying := false
var falling: Array[Creature] = []
var gone := {}        # foes that fell just now, in case an older snapshot arrives late
var bodies := {}      # "p<pid>" / "m<rx,rz,id>" -> {node, r, from, to, t, yaw, act, hp, kind, pid, seen}
var cur_region: Variant = null
var ghost: MeshInstance3D
var ghost_mat: StandardMaterial3D
var piece := ""
var turn := 0
var plan := {}
var swing_at := 0
var wait_time := 0.0
var climate := Vector2.ZERO
var climate_clock := 0.0
var quality := 2
var lands := [0.0, 0.0, 0.0, 0.0, 0.0]  # sand, ash, gloam, fen, blossom around the player
var air := Air.new()
var rain := Rain.new()
var rumbled := false
var force_time := -1.0  # tests pin the clock

func _ready() -> void:
	_bind()
	add_child(sfx)
	cfg.load(ID_FILE)
	for k: String in settings:
		var v: Variant = cfg.get_value("set", k, settings[k])
		if typeof(v) == typeof(settings[k]):
			settings[k] = v
	sfx.volume = settings.sound
	if not cfg.has_section_key("id", "token"):
		cfg.set_value("id", "token", Crypto.new().generate_random_bytes(32).hex_encode())
		cfg.save(ID_FILE)
	day = Daylight.new()
	add_child(day)
	quality = clampi(int(cfg.get_value("video", "quality", _suits_card())), 0, 3)
	add_child(air)
	add_child(rain)
	day.update(0.36, 0)
	_show_menu("")

func _bind() -> void:
	for a: Array in [["forward", KEY_W], ["back", KEY_S], ["left", KEY_A], ["right", KEY_D], ["jump", KEY_SPACE], ["sprint", KEY_SHIFT], ["drop", KEY_C], ["lock", KEY_T], ["heal", KEY_H], ["use", KEY_E], ["bag", KEY_TAB], ["map", KEY_M], ["build", KEY_B], ["turn", KEY_R], ["demolish", KEY_X], ["reinforce", KEY_F], ["chat", KEY_ENTER], ["next_tool", KEY_Q], ["grass", KEY_G], ["pause", KEY_ESCAPE]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
			var e := InputEventKey.new()
			e.physical_keycode = a[1]
			InputMap.action_add_event(a[0], e)
	var ctrl := InputEventKey.new()  # rolling is on both, whichever finger is free
	ctrl.physical_keycode = KEY_CTRL
	InputMap.action_add_event("drop", ctrl)
	# gamepad, on the usual buttons
	for a: Array in [["jump", JOY_BUTTON_A], ["use", JOY_BUTTON_X], ["drop", JOY_BUTTON_B], ["sprint", JOY_BUTTON_LEFT_STICK], ["map", JOY_BUTTON_BACK], ["bag", JOY_BUTTON_Y], ["next_tool", JOY_BUTTON_RIGHT_SHOULDER], ["build", JOY_BUTTON_LEFT_SHOULDER], ["turn", JOY_BUTTON_DPAD_RIGHT], ["lock", JOY_BUTTON_RIGHT_STICK], ["heal", JOY_BUTTON_DPAD_UP], ["pause", JOY_BUTTON_START]]:
		var e := InputEventJoypadButton.new()
		e.button_index = a[1]
		InputMap.action_add_event(a[0], e)
	for a: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["forward", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0], ["attack", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["heavy", JOY_AXIS_TRIGGER_LEFT, 1.0], ["look_left", JOY_AXIS_RIGHT_X, -1.0], ["look_right", JOY_AXIS_RIGHT_X, 1.0], ["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
		var e := InputEventJoypadMotion.new()
		e.axis = a[1]
		e.axis_value = a[2]
		InputMap.action_add_event(a[0], e)

func _show_menu(why: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu = Menu.new()
	add_child(menu)
	menu.who.text = cfg.get_value("id", "name", "")
	menu.addr.text = cfg.get_value("id", "address", "")
	menu.say(why)
	menu.look = my_look()
	menu.looked.connect(func(l: PackedByteArray) -> void:
		cfg.set_value("id", "look", l)
		cfg.save(ID_FILE))
	menu.go.connect(begin)
	# a live view of the world behind the menu
	if view == null:
		var idle := Session.new()
		view = WorldView.new()
		view.session = idle
		view.add_child(idle)
		add_child(view)
		day.waters = [view.water.material_override, view.river_mat]
		day.lend(view.sward.veil)
		_quality(quality)
		var c := Camera3D.new()
		c.far = 5200
		c.position = Vector3(330, view.gen.height(330, 330) + 16.0, 330)
		c.rotation = Vector3(-0.10, 0.9, 0)
		view.add_child(c)

## The person made in the creator, or someone at random until then.
func my_look() -> PackedByteArray:
	var l: Variant = cfg.get_value("id", "look", "")
	if not Look.ok(l):
		l = Look.random()
		cfg.set_value("id", "look", l)
		cfg.save(ID_FILE)
	return l

## A first guess at picture quality, until the player picks one.
func _suits_card() -> int:
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: return 2
		RenderingDevice.DEVICE_TYPE_CPU: return 0
	return 1

func _quality(q: int) -> void:
	quality = q
	day.set_quality(q)
	var on := day.set_rays(cfg.get_value("video", "rays", q >= 2 and RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU))
	if view: view.set_rays(day.rays if on else null)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	if view: view.set_grass([0.35, 0.65, 1.0, 1.25][q])

func begin(name_: String, address: String, host: bool) -> void:
	cfg.set_value("id", "name", name_)
	if not host:
		cfg.set_value("id", "address", address)
	cfg.save(ID_FILE)
	if host:
		var args := PackedStringArray(["--headless"])
		if OS.has_feature("editor"):
			args.append_array(["--path", ProjectSettings.globalize_path("res://")])
		# if a world is already running here this one finds the port taken and exits; we join that one
		args.append_array(["--", "--coordinator", "--data", ProjectSettings.globalize_path("user://world"), "--exit-when-empty", "20"])
		# when the last world is still closing it holds the port; ours gives up and is started again
		var run := [OS.create_process(OS.get_executable_path(), args)]
		start_session(name_, address, cfg.get_value("id", "token"), 45.0, func() -> void:
			if not OS.is_process_running(run[0]):
				run[0] = OS.create_process(OS.get_executable_path(), args))
		return
	start_session(name_, address, cfg.get_value("id", "token"))

func start_session(name_: String, address: String, token: String, patience := 0.0, knock := Callable()) -> void:
	session = Session.new()
	session.look = my_look()
	add_child(session)
	session.welcomed.connect(_welcomed)
	session.refused.connect(func(why: String) -> void: _leave.call_deferred(why))
	session.lost.connect(func() -> void: _leave.call_deferred("The connection to the world was lost." if session and session.pid else "That world didn't answer."))
	session.entities.connect(_entities)
	session.event.connect(_event)
	session.placed.connect(_placed)
	if session.start(address, name_, token, patience, knock) != OK:
		_leave("That address doesn't work.")

func _leave(why: String) -> void:
	if session == null:
		return
	session.stop()
	_resume()
	for n: Node in [session, view, hud]:
		if n:
			n.queue_free()
	session = null; view = null; player = null; hud = null
	bodies.clear()
	lines.clear()
	falling.clear()
	sfx.battle(0.0, false, 0.0, false)
	gone.clear()
	cur_region = null
	ghost = null
	piece = ""
	spawned = false
	ready_to_play = false
	if menu:
		menu.say(why)
		menu.busy(false)
	else:
		_show_menu(why)

func _welcomed(x: float, y: float, z: float) -> void:
	spawn_at = [x, y, z]
	if view:
		view.queue_free()
	view = WorldView.new()
	view.session = session
	add_child(view)
	view.crumbled.connect(func(at: Vector3, mat: int) -> void:
		var d := at.distance_to(player.position)
		if d < 70.0:
			view.content.add_child(Air.rubble(at + Vector3.UP, [Pieces.OAK, Pieces.ROCK, Pieces.STEEL][mat]))
			sfx.play("fall", -5.0 - d * 0.3, randf_range(0.8, 1.0)))
	view.swung.connect(func(at: Vector3) -> void:
		var d := at.distance_to(player.position)
		if d < 30.0: sfx.play("creak", -9.0 - d * 0.7, randf_range(0.9, 1.1)))
	day.waters = [view.water.material_override, view.river_mat]
	day.lend(view.sward.veil)
	_quality(quality)
	view.recentre(x, z)
	player = Player.new()
	view.content.add_child(player)
	player.fov = settings.fov
	player.avatar.setup(session.pid, session.look)
	player.position = view.to_scene(x, y, z)
	player.fell.connect(func(d: float) -> void: session.act("fall", [d]))
	player.rolled.connect(func() -> void:
		session.act("roll", [])
		sfx.play("slip", -9.0, 0.8))
	player.landed.connect(func() -> void:
		player.shake = maxf(player.shake, 0.35)
		view.content.add_child(BossFx.dust(player.position, 0.7, _dirt(), 10, 1.4))
		_deliver(_pick(2), 2))
	player.drowning.connect(func() -> void: session.act("drown", []))
	hud = Hud.new()
	hud.world = view.gen
	hud.my_pid = session.pid
	hud.my_look = session.look
	add_child(hud)
	hud.craft.connect(func(i: int) -> void: session.act("craft", [i]))
	hud.eat.connect(_eat)
	hud.wear.connect(func(k: String) -> void:
		session.act("wear", [k])
		sfx.play("pop", -8.0))
	hud.strip.connect(func(k: String) -> void: session.act("strip", [k]))
	hud.hold.connect(func(k: String) -> void: session.act("hold", [k]))
	hud.stash.connect(func(k: String, n: int) -> void: session.act("stash", [hud.box_open.r.x, hud.box_open.r.y, hud.box_open.id, k, n]))
	hud.piece.connect(func(t: String) -> void: piece = t)
	hud.travel.connect(func(w: Vector3i) -> void: session.act("travel", [w.x, w.y, w.z]))
	hud.said.connect(func(t: String) -> void:
		session.say(t)
		_capture(true))
	session.chat.connect(hud.add_chat)
	ready_to_play = true
	wait_time = 0.0

func _capture(on: bool) -> void:
	if player and player.auto == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

## Puts the player somewhere and waits for the ground there to exist.
func _place(x: float, y: float, z: float) -> void:
	spawn_at = [x, y, z]
	if absf(x - view.ox) > 1500.0 or absf(z - view.oz) > 1500.0:
		view.recentre(x, z)
	player.position = view.to_scene(x, y, z)
	player.velocity = Vector3.ZERO
	player.climbing = false
	player.frozen = true
	spawned = false
	wait_time = 0.0

func _placed(x: float, y: float, z: float, forced: bool) -> void:
	if player == null:
		return
	var d := view.to_scene(x, y, z).distance_to(player.position)
	if d > 15.0:
		_place(x, y, z)
	elif forced:
		player.position = view.to_scene(x, y, z)
		player.velocity = Vector3.ZERO

func _process(dt: float) -> void:
	if session == null or not ready_to_play:
		if session == null or session.hub.enet.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			day.update(0.36, 0)
		if view and player == null:
			view.update(330, 330, dt)
		return
	var px := view.ox + player.position.x
	var pz := view.oz + player.position.z
	view.update(px, pz, dt)
	if not spawned:
		wait_time += dt
		if view.solid_at(px, pz) and session.owner_region != null and not session.me.is_empty() and (wait_time > 0.4):
			spawned = true
			player.position.y = maxf(player.position.y, view.gen.height(px, pz) + 0.1)
			player.pivot.position = player.position
			if menu:
				menu.queue_free()
				menu = null
				_capture(true)
				hud.hint = "WASD move   Shift sprint   Space jump   C roll   Left / right mouse strike   T lock on   H eat   E use   Tab satchel   B build   M map"
				if session.me.get("inv", {}).is_empty() and session.me.get("gear", {}).is_empty():
					hud.banner("You wake with nothing", "Pull flax and shrubs for fibre, strike trees for wood, then press Tab to make clothes and tools")
				get_tree().create_timer(25.0).timeout.connect(func() -> void: if hud: hud.hint = "")
		elif menu:
			menu.say("Growing the world...  %d%%" % int(view.progress() * 100))
	player.frozen = not spawned or pause != null or hud.panel_open() or session.me.get("dead", false)
	var anim := player.mode if player.attack_time <= 0.0 or player.mode in [Avatar.ROLL, Avatar.HIT] else Avatar.HEAVY if player.heavy else Avatar.ATTACK
	session.update(px, player.position.y, pz, player.facing, anim)
	_hands(dt)
	player.update_camera(dt)
	player.act(dt, session.me.get("dead", false))
	hud.beside = player.cam.unproject_position(player.avatar.global_position + Vector3.UP * 1.55)
	_move_bodies(dt)
	_part_grass(dt)
	_duel(dt)
	_tick_lines(dt)
	_region_banner(px, pz)
	climate_clock -= dt
	if climate_clock <= 0.0:
		climate_clock = 0.5
		climate = view.gen.climate(px, pz)
		view.douse(day.weather.rain)
	var t := force_time if force_time >= 0.0 else Cfg.day_time(session.now())
	# the air changes over a few seconds, not at a line on the ground
	var k := 1.0 - exp(-dt * 0.7) if air.settled else 1.0
	lands = [lerpf(lands[0], WorldGen.sandy(climate), k), lerpf(lands[1], WorldGen.ashen(climate), k), lerpf(lands[2], WorldGen.gloaming(climate), k), lerpf(lands[3], WorldGen.fenny(climate), k), lerpf(lands[4], WorldGen.blooming(climate), k)]
	air.settled = spawned
	day.skies(view.gen, player.position, view.ox, view.oz, session.now(), t, climate, 1.0 - exp(-dt * 0.4) if air.settled else 1.0)
	day.update(t, smoothstep(-0.2, -0.6, climate.x), lands[0], lands[1], lands[2], lands[3], lands[4])
	var snow := WorldGen.snowiness(climate, player.position.y)
	rain.update(get_viewport().get_camera_3d().global_position, day.weather, snow, day.env.fog_light_color)
	sfx.rain(dt, day.weather.rain * (1.0 - snow), rain.indoors)
	if day.bolt[0] < 5.0 and day.bolt[0] * 343.0 > Vector2(day.bolt[1], day.bolt[2]).length() and not rumbled:  # sound takes its time
		rumbled = true
		sfx.play("thunder", -2.0 - Vector2(day.bolt[1], day.bolt[2]).length() * 0.008, randf_range(0.8, 1.05))
	elif day.bolt[0] < 0.7 or day.bolt[0] > 1e8:
		rumbled = false
	day.wet = day.weather.rain * (1.0 - snow)
	air.update(player.position, lands, snow, t, day.env.fog_light_color)
	sfx.river(dt, player.water[0], player.water[4])
	sfx.ambient(dt, player.velocity.length() / 22.0 + clampf(player.position.y / 180.0, 0, 0.6))
	hud.stamina = player.stamina
	hud.stamina_max = player.max_stamina
	hud.stamina_spent = player.spent
	hud.heading = player.yaw
	hud.where = [px, pz]
	hud.clock_t = t
	hud.allies = session.allies
	hud.building = piece
	target_clock -= dt
	if target_clock <= 0.0:  # walks every building nearby, so not every frame
		target_clock = 0.1
		target = _use_target() if spawned and piece == "" else {}
		hud.aimed = _look_at_piece() if spawned else {}
	hud.prompt = target.get("label", "")
	_ghost()
	hud.tick(dt)
	if spawned and (absf(player.position.x) > 1400.0 or absf(player.position.z) > 1400.0):
		var d := view.recentre(px, pz)
		player.pivot.position += d
		for b: Dictionary in bodies.values():
			b.from += d
			b.to += d
		for l: Dictionary in lines.values(): l.at += d

func _physics_process(dt: float) -> void:
	if player and spawned and not session.me.get("dead", false) and view.ground_at(view.ox + player.position.x, view.oz + player.position.z):
		player.water = view.gen.rivers.at(view.gen, view.ox + player.position.x, view.oz + player.position.z)
		player.step(dt)

## Holding the button keeps working, and a gamepad's right stick looks around.
func _hands(dt: float) -> void:
	if player.frozen or player.auto != null:
		return
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15)
	if stick != Vector2.ZERO:
		_look(stick * stick.length() * 1050.0 * dt)
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.is_action_pressed("attack")
	if held and piece == "" and session.me.get("held", "") != "rod" and Time.get_ticks_msec() - swing_at > 450:
		strike()
	elif Input.is_action_pressed("heavy") and piece == "": strike(1)

func _look(rel: Vector2) -> void:
	player.look(rel * Vector2(1.0, -1.0 if settings.invert else 1.0), SENS * settings.mouse)

func _rest() -> void:
	pause = Pause.new(settings, quality)
	pause.rays = day.rays != null
	hud.get_child(0).add_child(pause)
	pause.changed.connect(func(k: String, v: Variant) -> void:
		if k == "quality":
			_set_quality(v)
			return
		if k == "rays":
			cfg.set_value("video", "rays", v)
			_quality(quality)
			return
		cfg.set_value("set", k, v)
		sfx.volume = settings.sound
		player.fov = settings.fov)
	pause.resumed.connect(func() -> void:
		_resume()
		_capture(true))
	pause.left.connect(func() -> void: _leave.call_deferred(""))
	_capture(false)

func _resume() -> void:
	if pause:
		cfg.save(ID_FILE)
		pause.queue_free()
		pause = null

func _set_quality(q: int) -> void:
	_quality(q)
	cfg.set_value("video", "quality", q)
	cfg.save(ID_FILE)

func _region_banner(px: float, pz: float) -> void:
	var r := Cfg.region_of(px, pz)
	if r == cur_region or not session.regions.has(r) or not session.regions[r].open or not spawned:
		return
	cur_region = r
	var by: String = session.regions[r].found_by
	hud.banner(Names.region(view.gen, r), WorldGen.BIOME_NAMES[view.gen.biome(px, pz)] + ("   first found by " + by if by != "" and r != Vector2i.ZERO else ""))

# ---------------------------------------------------------------- others

func _entities(r: Vector2i, ps: Array, ms: Array) -> void:
	if view == null:
		return
	var now := Time.get_ticks_msec()
	var o := view.to_scene(r.x * 512.0, 0, r.y * 512.0)
	for p: Array in ps:
		if p[0] != session.pid:
			_see("p%d" % p[0], r, o + p[1], p[2], p[3], p[4], "", p[0], now, p[5], p[6], p[7])
	for m: Array in ms:
		var k := "m%d,%d,%d" % [r.x, r.y, m[0]]
		if not gone.has(k):
			_see(k, r, o + m[2], m[3], m[4], m[5], m[1], m[0], now)

func _see(k: String, r: Vector2i, at: Vector3, yaw: float, act: int, hp: float, kind: String, id: int, now: int, held := "", dead := false, gear := 0) -> void:
	if not bodies.has(k):
		var n: Node3D
		if kind == "":
			n = Avatar.new()
			n.setup(id, session.names.get(id, ["", "", PackedByteArray()])[2])
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position.y = 2.25
			l.pixel_size = 0.006
			l.font_size = 44
			l.outline_size = 10
			l.visibility_range_end = 60.0
			n.add_child(l)
			n.set_meta("label", l)
		else:
			n = Boss.new() if Bosses.KIND.has(kind) else Creature.new()
			n.setup(kind)
			if n is Boss:
				n.did.connect(_foe_did.bind(n))
				n.strikes.connect(_foe_blow.bind(n))
		view.content.add_child(n)
		n.position = at
		bodies[k] = {"node": n, "from": at, "to": at, "kind": kind, "id": id, "t": now, "speed": 0.0, "yaw": yaw}
		n.rotation.y = yaw
	var b: Dictionary = bodies[k]
	b.from = b.node.position
	b.speed = lerpf(b.speed, (at - b.to).length() * 10.0, 0.5)
	b.to = at
	b.t = now
	b.r = r
	b.yaw = yaw
	if act == 2 and b.get("act", 0) != 2 and kind != "":  # hear it coming
		var far := at.distance_to(player.position)
		if far < 30.0:
			var deep: float = {"giant": 0.62, "cyclops": 0.52, "boar": 0.85, "wolf": 1.15, "mirejaw": 0.55, "skeleton": 1.45, "soldier": 0.8}.get(kind, 1.0)
			sfx.play("clatter" if kind in ["skeleton", "soldier"] else "growl", -9.0 - far * 0.6, deep * randf_range(0.94, 1.06))
	b.act = act
	b.hp = hp
	if kind == "":
		if session.names.has(id):
			b.node.be(session.names[id][2])
		b.node.hold(held)
		b.node.wear(gear)
		b.node.visible = not dead
		var nm: Array = session.names.get(id, ["", ""])
		b.node.get_meta("label").text = nm[0] + ("\n" + nm[1] if nm[1] != "" else "")
		b.node.get_meta("label").modulate = Color(0.6, 1.0, 0.75) if nm[1] != "" and nm[1] == session.alliance else Color.WHITE

func _move_bodies(dt: float) -> void:
	var now := Time.get_ticks_msec()
	for k: String in bodies.keys():
		var b: Dictionary = bodies[k]
		var age: int = now - b.t
		if age > 1500:
			b.node.queue_free()
			bodies.erase(k)
			continue
		b.node.position = b.from.lerp(b.to, clampf(age / 115.0, 0.0, 1.25)) if b.from.distance_to(b.to) < 12.0 else b.to
		b.node.rotation.y = lerp_angle(b.node.rotation.y, b.yaw, 1.0 - exp(-dt * 12.0))
		if b.kind == "":
			b.node.animate(dt, b.act, b.speed)
		else:
			var c: Creature = b.node
			var far := c.position.distance_squared_to(player.position)
			b.rest = b.get("rest", 0.0) + dt
			if c is Boss or far < 3600.0 or b.rest > 0.06:  # distant ones move at a lower rate
				if c.four:
					c.ground = _land if far < 2500.0 else Callable()   # it feels for the ground once a step
					c.prey = player.position if far < 900.0 and not session.me.get("dead", false) else Vector3.INF
				c.animate(b.rest, b.act, b.speed, b.hp)
				b.rest = 0.0
	for i in range(falling.size() - 1, -1, -1):  # a filter would be handed freed ones, and fail
		if not is_instance_valid(falling[i]) or falling[i].is_queued_for_deletion(): falling.remove_at(i)
	for c in falling:
		c.animate(dt, 0, 0.0, 0.0)
	for k: String in gone.keys():
		if now - gone[k] > 3000:
			gone.erase(k)

## Grass gives way to everyone near, and shows where they went.
func _part_grass(dt: float) -> void:
	var here := player.avatar.global_position
	view.sward.wake.tread("me", here, dt)
	for k: String in bodies:
		var b: Dictionary = bodies[k]
		if b.node.visible and b.node.position.distance_squared_to(here) < 256.0:
			view.sward.wake.tread(k, b.node.position, dt, {"giant": 1.9, "cyclops": 1.9, "warden": 1.9, "rimefang": 2.2, "mirejaw": 1.5}.get(b.kind, 1.0))
	view.sward.wake.flow(dt, here)

func _land(p: Vector3) -> float:
	return view.gen.height(p.x + view.ox, p.z + view.oz)

func _event(m: Array) -> void:
	if hud == null:
		return
	match m[0]:
		"me":
			if m[1].ways.size() > hud.me.get("ways", m[1].ways).size(): sfx.play("solve", -4.0, 0.7)
			hud.me = m[1]
			hud.temp = m[1].temp
			hud.wet = m[1].get("wet", 0.0)
			player.max_stamina = m[1].stam
			player.avatar.hold(m[1].held)
			player.avatar.wear(Items.mask(m[1].gear))
			hud.refresh()
			view.known(m[1].ways)
		"ouch":
			hud.hurt_flash = 1.0
			sfx.play("ouch")
			if m.size() > 3 and Vector2(m[2], m[3]).length() > 0.5:
				player.shove(Vector3(m[2], 0, m[3]))
				player.shake = maxf(player.shake, clampf(m[1] / 60.0, 0.25, 0.8))
		"slip":  # it passed through us
			sfx.play("slip", -3.0, 1.25)
		"boss":
			_foe(m)
		"toast":
			hud.toast(m[1])
			if m[1] == "Something opens":
				sfx.play("solve")
		"got":
			for k: String in m[1]:
				hud.toast("+%d %s" % [m[1][k], Items.DEF[k].name])
			sfx.play("pop", -12.0)
		"thud":
			var at := view.to_scene(m[1], m[2], m[3])
			var d := at.distance_to(player.position)
			if d < 50.0:
				sfx.play({"mine": "clink", "steel": "steel"}.get(m[4], "thud"), -6.0 - d * 0.5, randf_range(0.9, 1.1))
				_burst(at, m[4])
		"float":
			_line(m[1], view.to_scene(m[2], m[3], m[4]))
		"dip":
			if lines.has(m[1]):
				lines[m[1]].dip = 1.0
				sfx.play("plop", -6.0 - lines[m[1]].at.distance_to(player.position) * 0.8)
				_burst(lines[m[1]].at, "splash")
				if m[1] == session.pid: hud.toast("A bite! Strike now")
		"reel":
			if lines.has(m[1]):
				lines[m[1]].node.queue_free()
				lines.erase(m[1])
		"boom":
			_boom(view.to_scene(m[1], m[2], m[3]))
		"fell":
			var k := "m%d,%d,%d" % [m[1], m[2], m[3]]
			gone[k] = Time.get_ticks_msec()
			if bodies.has(k):
				var c: Creature = bodies[k].node
				bodies.erase(k)
				c.fall()
				falling.append(c)
				if c is Boss:
					hud.say(Bosses.KIND[c.kind].fell, Color(1.0, 0.86, 0.50) if c.kind == "warden" else Color(0.72, 0.92, 1.0))
					sfx.play("felled", -3.0)
					sfx.play("roar", -8.0, 0.7)
				sfx.play("fall", -8.0 - c.position.distance_to(player.position) * 0.5)
		"box":
			hud.open_box(Vector2i(m[1], m[2]), m[3], m[4])
			_capture(false)

var lines := {}  # who -> {node, float, cord, at, dip, born}

## A fishing line in the water: a float, and a cord sagging back to the tip of the rod.
func _line(who: int, at: Vector3) -> void:
	if at.distance_to(player.position) > 90.0 or lines.has(who):
		return
	var n := Node3D.new()
	var st := Meshes.begin()
	Meshes.blob(st, Vector3(0, 0.03, 0), Vector3(0.055, 0.06, 0.055), Color(0.92, 0.26, 0.18), 0.0, 2)
	Meshes.blob(st, Vector3(0, -0.02, 0), Vector3(0.056, 0.05, 0.056), Color(0.96, 0.94, 0.88), 0.0, 2)
	Meshes.rod(st, Vector3(0, 0.06, 0), Vector3(0, 0.16, 0), 0.010, 0.006, Color(0.2, 0.2, 0.2), 5)
	var f := MeshInstance3D.new()
	f.mesh = Meshes.finish(st, Meshes.plain())
	var c := MeshInstance3D.new()
	c.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.95, 0.95, 0.9)
	c.material_override = m
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(f)
	n.add_child(c)
	view.content.add_child(n)
	lines[who] = {"node": n, "float": f, "cord": c, "at": at, "dip": 0.0, "born": Time.get_ticks_msec()}

func _tick_lines(dt: float) -> void:
	for who: int in lines.keys():
		var l: Dictionary = lines[who]
		var body: Avatar = player.avatar if who == session.pid else bodies.values().filter(func(b: Dictionary) -> bool: return b.kind == "" and b.id == who).map(func(b: Dictionary) -> Avatar: return b.node).pop_front()
		if body == null or not body.visible:
			l.node.queue_free()
			lines.erase(who)
			continue
		var tip: Vector3 = body.hand.global_transform * Vector3(0, 1.92, 0.24)
		var t: float = (Time.get_ticks_msec() - l.born) / 1000.0
		l.dip = move_toward(l.dip, 0.0, dt / Items.BITE)
		var fly := minf(t / 0.45, 1.0)
		var at: Vector3 = tip.lerp(l.at, fly) + Vector3(0, sin(fly * PI) * 1.2, 0)
		if fly >= 1.0:
			if not l.has("wet"):
				l["wet"] = true
				sfx.play("plop", -14.0 - at.distance_to(player.position), 1.4)
			at.y += sin(t * 2.3) * 0.015 - 0.14 * l.dip * (0.7 + 0.3 * sin(t * 24.0))
		l.float.global_position = at
		l.float.rotation = Vector3(sin(t * 1.7) * 0.14, 0, cos(t * 1.3) * 0.14)
		var im: ImmediateMesh = l.cord.mesh
		im.clear_surfaces()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		l.cord.global_transform = Transform3D.IDENTITY
		var slack: float = 0.10 * tip.distance_to(at) * (1.0 - l.dip)
		for i in 13:
			im.surface_add_vertex(tip.lerp(at + Vector3(0, 0.12, 0), i / 12.0) - Vector3(0, sin(i / 12.0 * PI) * slack, 0))
		im.surface_end()

func _boom(at: Vector3) -> void:
	var d := at.distance_to(player.position)
	if d > 260.0:
		return
	sfx.play("boom", 2.0 - d * 0.14, randf_range(0.9, 1.05))
	player.shake = maxf(player.shake, clampf(1.2 - d / 45.0, 0.0, 1.0))
	view.content.add_child(Air.blast(at))

func _burst(at: Vector3, kind: String) -> void:
	var p := CPUParticles3D.new()
	p.position = at
	p.one_shot = true
	p.emitting = true
	p.explosiveness = 0.95
	p.amount = 14
	p.lifetime = 0.55
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -12, 0)
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.11
	var mat := StandardMaterial3D.new()
	mat.albedo_color = {"chop": Color(0.72, 0.52, 0.32), "mine": Color(0.70, 0.68, 0.64), "flesh": Color(1.0, 0.85, 0.6), "steel": Color(1.0, 0.80, 0.42), "splash": Color(0.80, 0.93, 0.97)}.get(kind, Color(0.5, 0.72, 0.32))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	p.mesh = m
	view.content.add_child(p)
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- striking and using

## style: 0 a light blow, 1 a great one. Struck in the air, either becomes a blow that falls with us.
func strike(style := 0) -> void:
	var now := Time.get_ticks_msec()
	if now - swing_at < swing_wait or player.climbing or player.mode == Avatar.SWIM or player.roll > 0.05 or player.stagger > 0.1 or player.plunge:
		return
	var rod: bool = session.me.get("held", "") == "rod"
	if rod: style = 0
	var fight := not dueling.is_empty()
	if fight and player.spent:
		return
	if not rod and player.air_time > 0.16:
		style = 2
	swing_at = now
	swing_wait = [400, 900, 900][style]
	player.heavy = style > 0
	player.attack_time = [0.34, 0.80, 1.2][style]
	player.avatar.attack(style > 0)
	sfx.play("swish" if style == 0 else "whoosh", -10.0 if style == 0 else -7.0, randf_range(0.9, 1.15) if style == 0 else randf_range(1.25, 1.45))
	if rod:
		var look := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
		player.facing = atan2(look.x, look.z)
		session.act("fish", [player.facing])
		return
	var best := _pick(style)
	if fight or best.get("kind", "") in ["mob", "player"]:
		player._spend([Bosses.SWING_COST, Bosses.HEAVY_COST, Bosses.HEAVY_COST][style])
	if style == 2:  # it lands when we do
		player.plunge = true
		player.avatar.plunging = true
		player.velocity.y = minf(player.velocity.y, 1.0) - 4.0
		return
	get_tree().create_timer(0.14 if style == 0 else 0.42).timeout.connect(func() -> void:
		if session == null or player == null or style == 1 and (player.stagger > 0.0 or player.roll > 0.0): return  # knocked out of it
		_deliver(_pick(style) if style else best, style))

func _deliver(best: Dictionary, style: int) -> void:
	if session and best: session.act("hit", [best.kind, best.r.x, best.r.y, best.id, style])

## Whatever is closest to where we look, or are locked on, and within reach; and turns us to it.
func _pick(style: int) -> Dictionary:
	var look := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var best := {}
	var score := 1e9
	var here := player.position
	for k: String in bodies:
		var b: Dictionary = bodies[k]
		var v: Vector3 = b.node.position - here
		var d := Vector2(v.x, v.z).length()
		if b.kind == "":  # not the fallen, not a friend, and nobody who merely stands nearby
			var al: String = session.names.get(b.id, ["", ""])[1]
			if not b.node.visible or al != "" and al == session.alliance or d > 0.6 and look.dot(Vector3(v.x, 0, v.z).normalized()) < 0.75:
				continue
		elif Bosses.KIND.has(b.kind): d = maxf(d - Bosses.KIND[b.kind].body, 0.0)
		if d < FIST_REACH and absf(v.y) < 2.5 + 2.0 * float(style == 2) and (d < 1.0 or look.dot(Vector3(v.x, 0, v.z).normalized()) > 0.25) and d - 4.0 - 9.0 * float(b.node == player.target) < score:
			score = d - 4.0 - 9.0 * float(b.node == player.target)
			best = {"kind": "mob" if b.kind != "" else "player", "r": b.r, "id": str(b.id), "pos": b.node.position}
	if best.is_empty():
		var hit := _aim(5.0)
		if hit and hit.collider.has_meta("struct"):
			var s: Array = hit.collider.get_meta("struct")
			best = {"kind": "struct", "r": s[0], "id": s[1], "pos": hit.position}
	if best.is_empty() and dueling.is_empty():
		for n: Dictionary in view.nodes_near(here, FIST_REACH):
			var v: Vector3 = n.pos - here
			var w: float = n.d - look.dot(Vector3(v.x, 0, v.z).normalized()) * 2.0
			if w < score and (n.d < 1.2 or look.dot(Vector3(v.x, 0, v.z).normalized()) > 0.2):
				score = w
				best = {"kind": "node", "r": WorldView.node_region(n.key), "id": n.key, "pos": n.pos}
	player.facing = atan2(look.x, look.z) if best.is_empty() else atan2(best.pos.x - here.x, best.pos.z - here.z)
	return best

# ---------------------------------------------------------------- great foes

var swing_wait := 400
var dueling := {}      # the body of the great foe we are fighting, if any

func _body(m: Array) -> Dictionary:
	return bodies.get("m%d,%d,%d" % [m[1], m[2], m[3]], {})

## Word from the server of what a great foe does.
func _foe(m: Array) -> void:
	var b := _body(m)
	if b.is_empty() or not b.node is Boss: return
	var f: Boss = b.node
	var o := view.to_scene(m[1] * 512.0, 0, m[2] * 512.0)
	match m[4]:
		"do":
			f.be(m[5][0], m[5][1])
		"mark":
			for p: Vector3 in m[5][2]:
				view.content.add_child(BossFx.spikes(o + p, m[5][0], m[5][1]))
				sfx.play("ice", -12.0 - (o + p).distance_to(player.position) * 0.4, 1.5)
				get_tree().create_timer(m[5][0]).timeout.connect(func() -> void:
					if player: sfx.play("ice", -5.0 - (o + p).distance_to(player.position) * 0.4, randf_range(0.8, 1.0)))
		"wake", "rage", "broken":
			f.be(m[4])
			if m[4] == "wake" and f.position.distance_to(player.position) < 60.0:
				hud.banner(Bosses.KIND[f.kind].title.get_slice(", ", 0), Bosses.KIND[f.kind].title.get_slice(", ", 1).capitalize())
		"crit":
			sfx.play("crit", -2.0)
			player.shake = maxf(player.shake, 0.6)
			f.hurt = 1.6
			var at := f.position + Vector3.UP * f.heart() * 0.6
			for i in 3: _burst(at + Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.5), randf_range(-0.5, 0.5)), "steel" if f.kind == "warden" else "flesh")
		"sleep":
			f.be("sleep")

## The colour of what flies up from the ground here, as bright as the day is.
func _dirt(f: Boss = null) -> Color:
	var c := Color(0.62, 0.55, 0.46).lerp(Color(0.86, 0.90, 0.95), 1.0 if f and f.kind == "rimefang" else WorldGen.snowiness(climate, player.position.y))
	var t := hud.clock_t
	return c * lerpf(0.22, 0.95, smoothstep(0.20, 0.32, t) * (1.0 - smoothstep(0.68, 0.80, t)))

func _foe_did(what: String, at: Vector3, f: Boss) -> void:
	if player == null: return
	var d := at.distance_to(player.global_position)
	if d > 110.0: return
	var quiet := -d * 0.28
	var big := f.kind == "warden"
	match what:
		"swing":
			sfx.play("whoosh", -3.0 + quiet, randf_range(0.72, 0.85) if big else randf_range(0.95, 1.1))
		"gust":
			sfx.play("whoosh", -9.0 + quiet, randf_range(1.3, 1.6))
		"step":
			sfx.play("tread", -7.0 + quiet, randf_range(0.9, 1.1))
			if d < 9.0: player.shake = maxf(player.shake, 0.16)
		"land":
			sfx.play("slam", 0.0 + quiet, randf_range(0.9, 1.05))
			player.shake = maxf(player.shake, clampf(0.85 - d / 26.0, 0.0, 0.8))
			var hit := f.tip() if big and f.move in ["overhead", "leap", "cleave"] else f.global_position + f.global_basis.z * 2.0
			view.content.add_child(BossFx.dust(Vector3(hit.x, f.position.y, hit.z), 1.6, _dirt(f), 30, 3.2))
		"roar":
			sfx.play("roar", 1.0 + quiet * 0.6, 0.85 if big else 1.15)
			player.shake = maxf(player.shake, clampf(0.7 - d / 60.0, 0.0, 0.6))
		"crack":
			sfx.play("crack", 0.0 + quiet * 0.6)
			player.shake = maxf(player.shake, 0.5)
		"growl":
			sfx.play("growl", -5.0 + quiet, randf_range(0.42, 0.50) if big else randf_range(0.55, 0.65))
		"charge":
			sfx.play("charge", -5.0 + quiet)

func _foe_blow(h: Dictionary, f: Boss) -> void:
	if player == null: return
	var hue := BossFx.GOLD if f.kind == "warden" else BossFx.FROST
	var fwd := f.global_basis.z
	match h.kind:
		"ring":
			var n := BossFx.ring(f.position + Vector3.UP * 0.05, f.rotation.y, h, hue)
			view.content.add_child(n)
			if h.has("a"): sfx.play("whoosh", -2.0, 0.6)
			else: view.content.add_child(BossFx.dust(f.position, 1.8, _dirt(f), 24, 2.4))
		"line":
			if h.r > 10.0:
				view.content.add_child(BossFx.furrow(f.position, f.rotation.y, h, hue))
				sfx.play("slam", -1.0, 1.3)
		"disc":
			if f.move == "nova":
				view.content.add_child(BossFx.nova(f.position, f.rotation.y, 2.0, h.r, hue))
		"body":
			for i in 7:
				get_tree().create_timer(i * 0.15).timeout.connect(func() -> void:
					if is_instance_valid(f) and view: view.content.add_child(BossFx.dust(f.position, 0.9, _dirt(f), 10, 1.6)))

## The bar, the music and the lock, every frame.
func _duel(dt: float) -> void:
	dueling = {}
	var near := false
	for b: Dictionary in bodies.values():
		if b.kind == "" or not Bosses.KIND.has(b.kind): continue
		near = true
		var f: Boss = b.node
		if f.awake and f.position.distance_to(player.position) < 34.0 and not session.me.get("dead", false):
			dueling = b
	hud.foe = {}
	if dueling:
		var f: Boss = dueling.node
		hud.foe = {"title": Bosses.KIND[f.kind].title, "hp": dueling.hp, "broken": f.move == "broken"}
	sfx.battle(dt, near, 1.0 if dueling else 0.0, dueling and dueling.node.angry)
	if player.target and session.me.get("dead", false): player.target = null
	hud.lock_at = Vector2.INF
	if player.target and is_instance_valid(player.target):
		var at := player.target.global_position + Vector3.UP * player.tall
		if not player.cam.is_position_behind(at): hud.lock_at = player.cam.unproject_position(at)

## Locks the eyes on whatever living thing is nearest the middle of the view, or lets go.
func _lock() -> void:
	if player.target:
		player.target = null
		return
	var look := -player.cam.global_basis.z
	var best := 0.80
	for b: Dictionary in bodies.values():
		if not b.node.visible or b.kind == "" and session.alliance != "" and session.names.get(b.id, ["", ""])[1] == session.alliance: continue
		var tall: float = b.node.heart() if b.node is Boss else 1.2 if b.kind == "" else Creature.HIGH[b.kind] * 0.5 if BeastRig.TWO.has(b.kind) else 0.8
		var v: Vector3 = b.node.position + Vector3.UP * tall - player.cam.global_position
		if v.length() > 32.0: continue
		var s := look.dot(v.normalized()) - v.length() * 0.004 + (0.25 if b.node is Boss and look.dot(v.normalized()) > 0.3 else 0.0)
		if s > best:
			best = s
			player.target = b.node
			player.tall = tall
	sfx.play("pop" if player.target else "swish", -14.0, 1.4)

func _eat(k: String) -> void:
	if player.busy > 0.0: return
	player.busy = 1.1 if dueling else 0.5
	session.act("eat", [k])
	sfx.play("pop")

## The best thing in the satchel for the wounds we have, without opening it.
func _heal() -> void:
	var best := ""
	var worth := -1e9
	var lost: float = session.me.get("max_hp", 100.0) - session.me.get("hp", 100.0)
	for k: String in session.me.get("inv", {}):
		var it: Dictionary = Items.DEF[k]
		if not it.has("heal"): continue
		var w: float = minf(it.heal, lost) - maxf(it.heal - lost, 0.0) * 0.5
		if w > worth:
			worth = w
			best = k
	if best == "": hud.toast("Nothing to eat that would heal")
	elif lost < 1.0: hud.toast("You are unhurt")
	else: _eat(best)

func _aim(reach: float) -> Dictionary:
	var c := player.cam.global_position
	var dir := -player.cam.global_basis.z
	return player._ray(c, dir * (reach + c.distance_to(player.position + Vector3.UP * 1.4)), Player.SOLID)

## The health of a built piece in view, while building, holding a tool, or when it has taken harm.
func _look_at_piece() -> Dictionary:
	var hit := _aim(5.0)
	if not hit or not hit.collider.has_meta("struct"):
		return {}
	var m: Array = hit.collider.get_meta("struct")
	var s: Dictionary = session.regions[m[0]].structs.get(m[1], {}) if session.regions.has(m[0]) else {}
	if not s or not Items.BUILD.has(s.t):
		return {}
	var full := Items.full_hp(s)
	var held: Dictionary = Items.DEF.get(session.me.held, {})
	var hurt: bool = s.hp < full - 0.5
	if not hurt and piece == "" and not (held.has("chop") or held.has("mine")):
		return {}
	var tip := ""
	if hurt:
		tip = "F mend: " + Items.label(Items.mend_cost(s))
	elif Items.next_tier(s) > 0:
		tip = "F strengthen: " + Items.label(Items.TIERS[Items.next_tier(s)].cost)
	if s.t == "keg": tip = "Strike it to put it out"
	var made: String = Items.TIERS[s.get("mat", 0)].name + " " if s.t in Items.GRID else ""
	return {"name": (made + Items.BUILD[s.t].name.to_lower()).capitalize() if made else Items.BUILD[s.t].name, "hp": s.hp, "full": full, "tip": tip}

func _use_target() -> Dictionary:
	var here := player.position + Vector3.UP * 0.8
	var best := {}
	var near := 2.9
	for k: Vector3i in view.sites:
		var s: Site = view.sites[k]
		if s.position.distance_to(here) > 60.0:
			continue
		for i in s.elems.size():
			var e: Dictionary = s.elems[i].e
			var d: float = (s.position + e.p + Vector3.UP * 0.8).distance_to(here)
			if d < near and not (e.type == "chest" and i in s.state.open) and not (e.type == "way" and s.known()) and not (e.puz >= 0 and s.state.puz[e.puz].done):
				near = d
				best = {"act": "use", "args": [k.x, k.y, k.z, i], "label": {"seq": "Touch the stone", "light": "Stir the flame", "statue": "Turn the watcher", "chest": "Open", "way": "Lay a hand on the stone", "ember": "Rest by the ember"}[e.type]}
	for k: String in view.structs:
		var n: Node3D = view.structs[k]
		var d := n.position.distance_to(here)
		if d > near + 0.6 or d > 3.2:
			continue
		var m: Array = n.get_meta("struct")
		var s: Dictionary = session.regions[m[0]].structs.get(m[1], {})
		var label: String = {"chest": "Open the chest", "bed": "Rest here", "door": "Shut the door" if s.get("open", false) else "Open the door", "pack": "Search %s's pack" % s.get("by", "someone")}.get(s.get("t", ""), "")
		if label != "":
			near = d
			best = {"act": "open", "args": [m[0].x, m[0].y, m[1]], "label": label}
	if best.is_empty():
		for n: Dictionary in view.nodes_near(player.position, 2.2):
			if n.kind in ["berry", "mushroom", "flax", "bitterroot"] and n.d < near:
				near = n.d
				var r := WorldView.node_region(n.key)
				best = {"act": "hit", "args": ["node", r.x, r.y, n.key, 0], "label": {"berry": "Pick sunberries", "mushroom": "Gather mosscap", "flax": "Cut flax", "bitterroot": "Pull bitterroot"}[n.kind]}
	return best

func _unhandled_input(e: InputEvent) -> void:
	if hud == null or session == null:
		return
	if session.me.get("dead", false):
		if e.is_action_pressed("jump") and pause == null:
			session.act("respawn", [])
			return
		if not e.is_action_pressed("pause"):
			return
	if pause:
		if e.is_action_pressed("pause"):
			_resume()
			_capture(true)
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if not hud.panel_open():
				_capture(true)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if piece != "":
				_place_piece()
			else:
				strike()
		elif e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up := 1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			if piece != "":
				var list: Array = Items.BUILD.keys()
				piece = list[posmod(list.find(piece) + up, list.size())]
			else:
				player.zoom = clampf(player.zoom + up * 0.5, 2.0, 9.0)
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if piece != "": piece = ""
			else: strike(1)
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_lock()
	elif e.is_action_pressed("pause"):
		if hud.panel_open():
			hud.close_panels()
			_capture(true)
		elif piece != "":
			piece = ""
		else:
			_rest()
	elif hud.chat_box.visible:
		return
	elif e.is_action_pressed("bag"):
		hud.toggle_bag()
		_capture(not hud.panel_open())
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("map"):
		hud.toggle_map()
		_capture(not hud.panel_open())
	elif e.is_action_pressed("chat"):
		hud.open_chat()
		get_viewport().set_input_as_handled()
	elif hud.panel_open():
		return
	elif e.is_action_pressed("attack") and piece != "":
		_place_piece()
	elif e.is_action_pressed("build"):
		piece = "foundation" if piece == "" else ""
	elif e.is_action_pressed("lock"):
		_lock()
	elif e.is_action_pressed("heal"):
		_heal()
	elif e.is_action_pressed("turn"):
		turn = (turn + 1) % 4
	elif e.is_action_pressed("use"):
		var t := _use_target()
		if t:
			session.act(t.act, t.args)
	elif e.is_action_pressed("next_tool"):
		var tools: Array = [""] + session.me.inv.keys().filter(func(k: String) -> bool: return Items.DEF[k].has("dmg"))
		session.act("hold", [tools[(tools.find(session.me.held) + 1) % tools.size()]])
	elif e.is_action_pressed("grass"):
		_set_quality((quality + 1) % 4)
		hud.toast("Picture quality: " + Daylight.LEVELS[quality])
	elif e.is_action_pressed("demolish") or e.is_action_pressed("reinforce"):
		var hit := _aim(5.0)
		if hit and hit.collider.has_meta("struct"):
			var s: Array = hit.collider.get_meta("struct")
			session.act("demolish" if e.is_action_pressed("demolish") else "upgrade", [s[0].x, s[0].y, s[1]])

# ---------------------------------------------------------------- building

func _ghost() -> void:
	if piece == "" or not spawned:
		if ghost and ghost.visible:
			ghost.visible = false
			hud.hint = ""
		return
	if ghost == null:
		ghost = MeshInstance3D.new()
		ghost_mat = StandardMaterial3D.new()
		ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ghost.material_override = ghost_mat
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.content.add_child(ghost)
	plan = _plan_piece()
	ghost.visible = not plan.is_empty()
	if plan.is_empty():
		return
	ghost.mesh = Meshes.struct_mesh(piece)
	var at := Building.pos(plan.piece)
	ghost.position = view.to_scene(at[0], at[1] + 0.01, at[2])
	ghost.rotation.y = WorldView.struct_yaw(plan.piece)
	ghost.scale = Vector3.ONE * 1.01
	ghost_mat.albedo_color = Color(0.35, 0.80, 1.0, 0.45) if plan.ok else Color(1.0, 0.32, 0.26, 0.42)
	hud.hint = "%s: %s      click place   wheel choose   R turn   X demolish   F strengthen or mend   B done" % [Items.BUILD[piece].name, Items.label(Items.BUILD[piece].cost)]

func _plan_piece() -> Dictionary:
	var c := player.cam.global_position
	var dir := -player.cam.global_basis.z
	var reach := 8.0 + c.distance_to(player.position)
	var hit := player._ray(c, dir * reach, Player.SOLID)
	var p: Vector3 = hit.position if hit else c + dir * reach
	var x := p.x + view.ox
	var z := p.z + view.oz
	var afford := Items.has(session.me.inv, Items.BUILD[piece].cost)
	if Items.BUILD[piece].has("deploy"):
		if not hit or hit.normal.y < 0.7:
			return {}
		return {"piece": {"t": piece, "x": x, "h": p.y, "z": z, "yaw": player.yaw + turn * PI / 2}, "ok": afford and Cfg.from_spawn(x, z) >= Cfg.COMMONS}
	var gx := floori(x / Cfg.CELL)
	var gz := floori(z / Cfg.CELL)
	var r := Cfg.region_of(x, z)
	var all: Dictionary = session.regions[r].structs if session.regions.has(r) else {}
	var ground := view.gen.height((gx + 0.5) * Cfg.CELL, (gz + 0.5) * Cfg.CELL)
	var tries := []
	if piece == "door":  # the doorway nearest to where we look
		var best := {}
		var off := 0.35
		for id: String in all:
			var s: Dictionary = all[id]
			if s.t != "doorway" or all.has(Building.key("door", s.gx, s.gz, s.e, s.y)): continue
			var q := Building.pos(s)
			var to := view.to_scene(q[0], q[1] + 1.2, q[2]) - c
			if to.length() > reach: continue
			if to.normalized().distance_to(dir) < off:
				off = to.normalized().distance_to(dir)
				best = {"t": piece, "gx": s.gx, "gz": s.gz, "e": s.e, "y": s.y}
		return {"piece": best, "ok": afford} if best else {}
	if piece == "foundation":
		var y := ceili(ground * 2.0) + 1
		for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for id: String in all:
				if all[id].t == "foundation" and all[id].gx == gx + v.x and all[id].gz == gz + v.y:
					tries.append({"t": piece, "gx": gx, "gz": gz, "e": 0, "y": all[id].y})
		tries.append({"t": piece, "gx": gx, "gz": gz, "e": 0, "y": y})
	else:
		var e := turn
		var cx := gx
		var cz := gz
		if piece in Building.WALLS:  # the nearest edge of the cell we look at
			var fx := x / Cfg.CELL - gx
			var fz := z / Cfg.CELL - gz
			var m := minf(minf(fx, 1.0 - fx), minf(fz, 1.0 - fz))
			e = 0 if m == fz or m == 1.0 - fz else 1
			if m == 1.0 - fz: cz += 1
			if m == 1.0 - fx: cx += 1
		# every level in use nearby, closest to where we look first
		var levels := {}
		for id: String in all:
			if all[id].has("gx") and absi(all[id].gx - gx) <= 2 and absi(all[id].gz - gz) <= 2:
				levels[all[id].y] = true
				levels[all[id].y + Building.UP] = true
		var ys := levels.keys()
		var want := p.y * 2.0 + (1.0 if piece in ["floor", "roof"] else -1.0)
		ys.sort_custom(func(a: int, b: int) -> bool: return absf(a - want) < absf(b - want))
		for y: int in ys:
			tries.append({"t": piece, "gx": cx, "gz": cz, "e": e, "y": y})
	for t: Dictionary in tries:
		if Building.supported(all, t, ground) and not all.has(Building.key(t.t, t.gx, t.gz, t.e, t.y)):
			return {"piece": t, "ok": afford and not Building.on_border(t.gx, t.gz) and Cfg.from_spawn(x, z) >= Cfg.COMMONS}
	return {"piece": tries[0], "ok": false} if tries else {}

func _place_piece() -> void:
	if plan.is_empty():
		return
	var p: Dictionary = plan.piece
	session.act("build", [p.t, p.x, p.h, p.z, p.yaw] if p.has("x") else [p.t, p.gx, p.gz, p.e, p.y], func(ok: bool, _t: String) -> void:
		if ok: sfx.play("thud", -6.0, 1.3))
