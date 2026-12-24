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
	for a: Array in [["forward", KEY_W], ["back", KEY_S], ["left", KEY_A], ["right", KEY_D], ["jump", KEY_SPACE], ["sprint", KEY_SHIFT], ["drop", KEY_C], ["use", KEY_E], ["bag", KEY_TAB], ["map", KEY_M], ["build", KEY_B], ["turn", KEY_R], ["demolish", KEY_X], ["reinforce", KEY_F], ["chat", KEY_ENTER], ["next_tool", KEY_Q], ["grass", KEY_G], ["pause", KEY_ESCAPE]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
			var e := InputEventKey.new()
			e.physical_keycode = a[1]
			InputMap.action_add_event(a[0], e)
	# gamepad, on the usual buttons
	for a: Array in [["jump", JOY_BUTTON_A], ["use", JOY_BUTTON_X], ["drop", JOY_BUTTON_B], ["sprint", JOY_BUTTON_LEFT_STICK], ["map", JOY_BUTTON_BACK], ["bag", JOY_BUTTON_Y], ["next_tool", JOY_BUTTON_RIGHT_SHOULDER], ["build", JOY_BUTTON_LEFT_SHOULDER], ["turn", JOY_BUTTON_DPAD_RIGHT], ["pause", JOY_BUTTON_START]]:
		var e := InputEventJoypadButton.new()
		e.button_index = a[1]
		InputMap.action_add_event(a[0], e)
	for a: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["forward", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0], ["attack", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["look_left", JOY_AXIS_RIGHT_X, -1.0], ["look_right", JOY_AXIS_RIGHT_X, 1.0], ["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0]]:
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
	if view and view.grass_density != [0.35, 0.65, 1.0, 1.25][q]:
		view.set_grass([0.35, 0.65, 1.0, 1.25][q])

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
	_quality(quality)
	view.recentre(x, z)
	player = Player.new()
	view.content.add_child(player)
	player.fov = settings.fov
	player.avatar.setup(session.pid, session.look)
	player.position = view.to_scene(x, y, z)
	player.fell.connect(func(d: float) -> void: session.act("fall", [d]))
	player.drowning.connect(func() -> void: session.act("drown", []))
	hud = Hud.new()
	hud.world = view.gen
	hud.my_pid = session.pid
	hud.my_look = session.look
	add_child(hud)
	hud.craft.connect(func(i: int) -> void: session.act("craft", [i]))
	hud.eat.connect(func(k: String) -> void:
		session.act("eat", [k])
		sfx.play("pop"))
	hud.wear.connect(func(k: String) -> void:
		session.act("wear", [k])
		sfx.play("pop", -8.0))
	hud.strip.connect(func(k: String) -> void: session.act("strip", [k]))
	hud.hold.connect(func(k: String) -> void: session.act("hold", [k]))
	hud.stash.connect(func(k: String, n: int) -> void: session.act("stash", [hud.box_open.r.x, hud.box_open.r.y, hud.box_open.id, k, n]))
	hud.piece.connect(func(t: String) -> void: piece = t)
	hud.travel.connect(func(r: Vector2i) -> void: session.act("travel", [r.x, r.y]))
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
	player.gliding = false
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
				hud.hint = "WASD move   Shift sprint   Space jump   Mouse strike   E use   Tab satchel   B build   M map   Enter chat"
				if session.me.get("inv", {}).is_empty() and session.me.get("gear", {}).is_empty():
					hud.banner("You wake with nothing", "Pull flax and shrubs for fibre, strike trees for wood, then press Tab to make clothes and tools")
				get_tree().create_timer(25.0).timeout.connect(func() -> void: if hud: hud.hint = "")
		elif menu:
			menu.say("Growing the world...  %d%%" % int(view.progress() * 100))
	player.frozen = not spawned or pause != null or hud.panel_open() or session.me.get("dead", false)
	var anim := player.mode if player.attack_time <= 0.0 else Avatar.ATTACK
	session.update(px, player.position.y, pz, player.facing, anim)
	RenderingServer.global_shader_parameter_set("player_pos", player.position)
	_hands(dt)
	player.update_camera(dt)
	_move_bodies(dt)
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
			n = Creature.new()
			n.setup(kind)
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
			var deep: float = {"brute": 0.62, "boar": 0.85, "wolf": 1.15, "mirejaw": 0.55, "grub": 1.45}.get(kind, 1.0)
			sfx.play("hum" if kind == "sentinel" else "growl", -9.0 - far * 0.6, deep * randf_range(0.94, 1.06))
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
			if far < 3600.0 or b.rest > 0.06:  # distant ones move at a lower rate
				if c.four and far < 2500.0:
					var fwd := c.global_basis.z * 0.6
					c.slope = -atan2(_land(c.position + fwd) - _land(c.position - fwd), 1.2)
				c.animate(b.rest, b.act, b.speed, b.hp)
				b.rest = 0.0
	falling = falling.filter(func(c: Creature) -> bool: return is_instance_valid(c) and not c.is_queued_for_deletion())
	for c in falling:
		c.animate(dt, 0, 0.0, 0.0)
	for k: String in gone.keys():
		if now - gone[k] > 3000:
			gone.erase(k)

func _land(p: Vector3) -> float:
	return view.gen.height(p.x + view.ox, p.z + view.oz)

func _event(m: Array) -> void:
	if hud == null:
		return
	match m[0]:
		"me":
			hud.me = m[1]
			hud.temp = m[1].temp
			hud.wet = m[1].get("wet", 0.0)
			player.max_stamina = m[1].stam
			player.has_glider = m[1].inv.has("glider")
			player.avatar.hold(m[1].held)
			player.avatar.wear(Items.mask(m[1].gear))
			hud.refresh()
		"ouch":
			hud.hurt_flash = 1.0
			sfx.play("ouch")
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
				sfx.play("clink" if m[4] == "mine" else "thud", -6.0 - d * 0.5, randf_range(0.9, 1.1))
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
	mat.albedo_color = {"chop": Color(0.72, 0.52, 0.32), "mine": Color(0.70, 0.68, 0.64), "flesh": Color(1.0, 0.85, 0.6), "splash": Color(0.80, 0.93, 0.97)}.get(kind, Color(0.5, 0.72, 0.32))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	p.mesh = m
	view.content.add_child(p)
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- striking and using

func strike() -> void:
	var now := Time.get_ticks_msec()
	if now - swing_at < 400 or player.climbing or player.gliding or player.mode == Avatar.SWIM:
		return
	swing_at = now
	player.attack_time = 0.34
	player.avatar.attack()
	sfx.play("swish", -10.0, randf_range(0.9, 1.15))
	var look := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	if session.me.get("held", "") == "rod":
		player.facing = atan2(look.x, look.z)
		session.act("fish", [player.facing])
		return
	# turn toward whatever is closest to where we are looking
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
		if d < FIST_REACH and absf(v.y) < 2.5 and (d < 1.0 or look.dot(Vector3(v.x, 0, v.z).normalized()) > 0.25) and d - 4.0 < score:
			score = d - 4.0
			best = {"kind": "mob" if b.kind != "" else "player", "r": b.r, "id": str(b.id), "pos": b.node.position}
	if best.is_empty():
		var hit := _aim(5.0)
		if hit and hit.collider.has_meta("struct"):
			var s: Array = hit.collider.get_meta("struct")
			best = {"kind": "struct", "r": s[0], "id": s[1], "pos": hit.position}
	if best.is_empty():
		for n: Dictionary in view.nodes_near(here, FIST_REACH):
			var v: Vector3 = n.pos - here
			var w: float = n.d - look.dot(Vector3(v.x, 0, v.z).normalized()) * 2.0
			if w < score and (n.d < 1.2 or look.dot(Vector3(v.x, 0, v.z).normalized()) > 0.2):
				score = w
				best = {"kind": "node", "r": WorldView.node_region(n.key), "id": n.key, "pos": n.pos}
	if best.is_empty():
		player.facing = atan2(look.x, look.z)
		return
	player.facing = atan2(best.pos.x - here.x, best.pos.z - here.z)
	get_tree().create_timer(0.14).timeout.connect(func() -> void:
		if session: session.act("hit", [best.kind, best.r.x, best.r.y, best.id]))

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
			if d < near and not (e.type == "chest" and i in s.state.open) and not (e.puz >= 0 and s.state.puz[e.puz].done):
				near = d
				best = {"act": "use", "args": [k.x, k.y, k.z, i], "label": {"seq": "Touch the stone", "light": "Stir the flame", "statue": "Turn the watcher", "chest": "Open", "beacon": "Wake the tower"}[e.type]}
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
				best = {"act": "hit", "args": ["node", r.x, r.y, n.key], "label": {"berry": "Pick sunberries", "mushroom": "Gather mosscap", "flax": "Cut flax", "bitterroot": "Pull bitterroot"}[n.kind]}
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
			piece = ""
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
