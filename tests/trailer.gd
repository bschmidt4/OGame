extends "res://tests/look.gd"
## Films the trailer: each shot is played with the real player controller and the real minds of the great
## foes, at a fixed step, however long a frame takes to draw. Writes numbered pictures, and what was heard when.
## godot --path . --fixed-fps 24 --resolution 1280x720 -s tests/trailer.gd -- --shots dawn,climb --out DIR [--every 12]
## tools/trailer.py cuts it together.

const FPS := 24
var p: Player
var mind: BossMind
var heard := []            ## [frame, sound, dB, pitch]
var frame := 0             ## of the shot being filmed, below zero while it warms up
var acting := Callable()   ## called at every physics step with the time
var cues := []             ## [time, Callable], in order
var beasts := []
var now_ := 0.0
var climate_ := Vector2.ZERO
var hour := 0.4
var shot := {}
var seen := false

func _run() -> void:
	var a := Args.parse()
	Engine.physics_ticks_per_second = FPS * 2
	Engine.max_physics_steps_per_frame = 8
	var s := Session.new()
	view.session = s
	view.add_child(s)
	root.add_child(view)
	root.add_child(day)
	day.waters = [view.water.material_override, view.river_mat]
	day.lend(view.sward.veil)
	root.add_child(air)
	root.add_child(rain)
	view.builds_per_frame = 60
	day.set_quality(int(Args.one(a, "quality", "2")))
	root.msaa_3d = int(Args.one(a, "msaa", "1")) as Viewport.MSAA
	cam.far = 5200
	cam.near = 0.08
	root.add_child(cam)
	var out := Args.one(a, "out", "/tmp/trailer")
	for n in Args.one(a, "shots", "dawn").split(","):
		heard = []
		await _film(n, out.path_join(n), int(Args.one(a, "every", "1")))
		var f := FileAccess.open(out.path_join(n) + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify(heard))
		f.close()
	for set_: String in Args.one(a, "time_", "").split(";", false):  # what a frame costs, by setting
		var v := set_.split(",")
		day.set_quality(int(v[0])); root.msaa_3d = int(v[1]) as Viewport.MSAA
		if v.size() > 2: day.clouds.set_quality(int(v[2]), 64, int(v[3]))
		if v.size() > 4: root.scaling_3d_scale = float(v[4])
		RenderingServer.render_loop_enabled = true
		for i in 3:
			_dress(0.04)
			await process_frame
			await RenderingServer.frame_post_draw
		var t0 := Time.get_ticks_msec()
		for i in 5:
			_dress(0.04)
			await process_frame
			await RenderingServer.frame_post_draw
		print("ms each at %s: %d" % [set_, (Time.get_ticks_msec() - t0) / 5])
	quit()

func sound(k: String, db := -8.0, pitch := 1.0) -> void:
	heard.append([frame, k, db, pitch])

## ------------------------------------------------------------------ the camera and the clock

func _physics_process(dt: float) -> bool:
	if not seen: return false
	var t := frame / float(FPS)
	while cues and t >= cues[0][0]: (cues.pop_front()[1] as Callable).call()
	if acting.is_valid(): acting.call(t, dt)
	if p and p.auto != null:
		p.water = w.rivers.at(w, view.ox + p.position.x, view.oz + p.position.z)
		p.step(dt)
	_fight(dt)
	for b: Dictionary in beasts:
		if is_instance_valid(b.node): (b.move as Callable).call(b.node, t, dt)
	return false

func _film(n: String, dir: String, every: int) -> void:
	seen = false
	for c: Node in view.content.get_children(): if c is BossFx or c is Boss or c is Creature or c is Player: c.free()
	p = null; mind = null; foe = null; beasts = []; cues = []; acting = Callable()
	if hud: hud.visible = false
	shot = {"len": 60, "pre": 24, "hour": 0.4, "cover": 0.42, "fov": 50.0, "who": [], "held": ""}
	var place: Array = call("at_" + n)
	hour = shot.hour
	if Args.parse().has("len"): shot.len = int(Args.one(Args.parse(), "len", "60"))
	RenderingServer.render_loop_enabled = false
	var t0 := Time.get_ticks_msec()
	view.grass_density = shot.get("grass", 1.0)
	var calm := 0
	for i in 9000:
		view.update(place[0], place[1], 0.3)
		calm = calm + 1 if view.jobs.is_empty() and view.grass_jobs.is_empty() and view.done.is_empty() else 0
		if calm > 5: break
		OS.delay_msec(2)
		await process_frame
	climate_ = w.climate(place[0], place[1])
	_sky(place[0], place[1])
	p = Player.new()
	view.content.add_child(p)
	p.avatar.setup(1)
	p.avatar.wear(Items.mask(shot.who) if shot.who is Dictionary else 0)
	p.avatar.hold(shot.held)
	p.auto = {}
	p.has_glider = true
	p.max_stamina = 400.0
	p.stamina = 400.0
	p.position = view.to_scene(place[0], maxf(w.height(place[0], place[1]), -1.0) + 0.15 + shot.get("lift", 0.0), place[1])
	p.yaw = place[2]
	p.facing = place[2] + PI
	p.rotation.y = p.facing
	cam.make_current()
	call("do_" + n)
	print("%s loaded in %d ms" % [n, Time.get_ticks_msec() - t0])
	DirAccess.make_dir_recursive_absolute(dir)
	t0 = Time.get_ticks_msec()
	seen = true
	frame = -int(shot.pre)
	var drawn := 0
	var held_ := 0
	while frame < shot.len:
		var draw: bool = frame >= 0 and frame % every == 0 or frame == -1
		RenderingServer.render_loop_enabled = draw
		await process_frame
		_dress(1.0 / FPS)
		if draw:
			await RenderingServer.frame_post_draw
			if frame >= 0:
				root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [dir, frame], 0.96)
				drawn += 1
		if frame == -6 and shot.has("ready") and not shot.ready.call() and held_ < 900: held_ += 1
		else: frame += 1
	seen = false
	print("%s: %d frames, %d ms each" % [n, drawn, (Time.get_ticks_msec() - t0) / maxi(drawn, 1)])

func _sky(x: float, z: float) -> void:
	now_ = 0.0
	var best := 99.0
	for i in 6000:
		var e := Weather.at(w, x, z, 1.0e6 + i * 97.0, climate_)
		var q: float = absf(e.cover - shot.cover) if not shot.get("storm", false) else 2.0 - e.storm - e.rain
		if q < best:
			best = q
			now_ = 1.0e6 + i * 97.0
	day.clouds.made = 0  # a new sky, all at once
	day.clouds.piece = 0
	for i in 2: day.skies(w, view.to_scene(x, 10.0, z), view.ox, view.oz, now_, hour, climate_)

## Everything that changes with the hour and the place, once a frame, as the game does it.
func _dress(dt: float) -> void:
	now_ += dt
	if frame < -4 or not RenderingServer.render_loop_enabled:
		view.update(view.ox + p.position.x, view.oz + p.position.z, dt)
		if frame < -4: return
		if shot.get("chase", false): p.update_camera(dt)
		else: (shot.lens as Callable).call(frame / float(shot.len), frame / float(FPS))
		return
	var c := climate_
	var eye := cam.position
	RenderingServer.global_shader_parameter_set("player_pos", p.position)
	view.update(view.ox + p.position.x, view.oz + p.position.z, dt)
	if frame < 0: day.skies(w, p.position, view.ox, view.oz, now_, hour, c)  # clouds hardly move within a shot
	day.update(hour, smoothstep(-0.2, -0.6, c.x), WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c), WorldGen.fenny(c), WorldGen.blooming(c))
	var snow := WorldGen.snowiness(c, p.position.y)
	day.wet = day.weather.rain * (1.0 - snow)
	rain.update(eye, day.weather, snow, day.env.fog_light_color, 24 if frame < 0 else 1)
	air.update(p.position, [WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c), WorldGen.fenny(c), WorldGen.blooming(c)], snow, hour, day.env.fog_light_color)
	p.shake = maxf(p.shake - dt * 1.6, 0.0)
	var t := frame / float(FPS)
	if shot.get("chase", false):
		p.update_camera(dt)
		cam.global_transform = p.cam.global_transform
		cam.fov = p.cam.fov
		cam.h_offset = p.cam.h_offset
		cam.v_offset = p.cam.v_offset
	else:
		cam.fov = shot.fov
		(shot.lens as Callable).call(clampf(t / (shot.len / float(FPS)), -0.5, 1.0), t)
		var q := p.shake * p.shake * 0.30  # a hand holds it, and feels the ground shake
		cam.h_offset = sin(t * 51.0) * q + sin(t * 1.9) * 0.012
		cam.v_offset = cos(t * 67.0) * q + sin(t * 2.7 + 1.0) * 0.010
	if hud and hud.visible: _screen(dt)

func aim(from: Vector3, to: Vector3) -> void:
	var low := w.height(from.x + view.ox, from.z + view.oz) + 0.25
	cam.look_at_from_position(Vector3(from.x, maxf(from.y, low), from.z), to)

## ------------------------------------------------------------------ the great foes

func _fight(dt: float) -> void:
	if mind == null or foe == null: return
	mind.pause = 9.0           # it does as it is told here
	mind.links = 99
	var them := [{"pid": 1, "x": p.position.x, "y": p.position.y, "z": p.position.z}]
	for e: Array in mind.step(dt, them):
		match e[0]:
			"do": foe.be(e[1], e[2])
			"wake", "rage", "broken": foe.be(e[0])
			"mark":
				for s: Array in e[3]: view.content.add_child(BossFx.spikes(Vector3(s[0], mind.floor_y, s[1]), e[1], e[2]))
				sound("ice", -10.0, 0.9)
			"blow":
				if p.roll > Bosses.ROLL - Bosses.SAFE:
					sound("slip", -8.0)
				else:
					p.shove(Vector3(e[3].x, 0, e[3].y))
					p.shake = maxf(p.shake, 0.6)
	var to := Vector3(mind.at.x, mind.floor_y, mind.at.y)
	var sp := foe.position.distance_to(to) / dt
	foe.position = to
	foe.rotation.y = mind.yaw
	foe.animate(dt, mind.act(), sp if mind.going else 0.0, mind.hp / mind.full)

## Puts a foe in its arena. `at` and the player's place are metres from the middle.
func _foe(kind: String, lm: Dictionary, at_: Vector2, me: Vector2, second := false) -> void:
	var floor_: float = LandmarkGen.build(lm).mobs[0].p.y + lm.y
	var mid := view.to_scene(lm.x, floor_, lm.z)
	mind = BossMind.new(kind, mid.x, mid.y, mid.z)
	mind.rng.seed = 4
	mind.at += at_
	mind.state = BossMind.FREE
	mind.phase = 2 if second else 1
	if second: mind.hp = mind.full * 0.5
	foe = Boss.new()
	foe.setup(kind)
	view.content.add_child(foe)
	p.position = mid + Vector3(me.x, 0.1, me.y)
	mind.yaw = atan2(p.position.x - mind.at.x, p.position.z - mind.at.y)
	foe.position = Vector3(mind.at.x, mid.y, mind.at.y)
	foe.rotation.y = mind.yaw
	var big := kind == "warden"
	foe.did.connect(_did.bind(big))
	foe.strikes.connect(func(h: Dictionary) -> void:
		var hue := BossFx.GOLD if big else BossFx.FROST
		if h.kind == "ring":
			view.content.add_child(BossFx.ring(foe.position + Vector3.UP * 0.05, foe.rotation.y, h, hue))
			if not h.has("a"): view.content.add_child(BossFx.dust(foe.position, 1.8, _dirt(), 24, 2.4))
		elif h.kind == "line" and h.r > 10.0 and mind.phase == 2: view.content.add_child(BossFx.furrow(foe.position, foe.rotation.y, h, hue))
		elif foe.move == "nova": view.content.add_child(BossFx.nova(foe.position, foe.rotation.y, 2.0, h.r, hue)))

func _did(what: String, _x: Vector3, big: bool) -> void:
	match what:
		"swing": sound("whoosh", -3.0, 0.78 if big else 1.0)
		"step":
			sound("tread", -9.0)
			p.shake = maxf(p.shake, 0.12)
		"land":
			sound("slam", 0.0)
			p.shake = maxf(p.shake, 0.7)
			var hit := foe.tip() if big and foe.move in ["overhead", "leap", "cleave"] else foe.global_position + foe.global_basis.z * 2.0
			view.content.add_child(BossFx.dust(Vector3(hit.x, foe.position.y, hit.z), 1.6, _dirt(), 30, 3.2))
		"roar":
			sound("roar", 1.0, 0.85 if big else 1.15)
			p.shake = maxf(p.shake, 0.45)
		"crack": sound("crack", 0.0)
		"growl": sound("growl", -5.0, 0.46 if big else 0.6)
		"charge": sound("charge", -5.0)

func _dirt() -> Color:
	return (Color(0.62, 0.55, 0.46) if mind and mind.kind == "warden" else Color(0.86, 0.90, 0.95)) * 0.9

func order(move: String) -> Callable:
	return func() -> void: mind._begin(move, {"x": p.position.x, "z": p.position.z}, []); foe.be(move, 0.0)

## The player strikes, and it tells when it lands.
func swing(style: int, dmg := 60.0, shock := 10.0) -> Callable:
	return func() -> void:
		p.heavy = style > 0
		p.attack_time = [0.34, 0.80, 1.2][style]
		p.avatar.attack(style > 0)
		sound("swish" if style == 0 else "whoosh", -8.0, 1.1 if style == 0 else 1.35)
		cues.append([frame / float(FPS) + (0.14 if style == 0 else 0.42), func() -> void: _lands(dmg, shock)])
		cues.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

func _lands(dmg: float, shock: float) -> void:
	if mind == null: return
	var r := mind.hurt(dmg, shock)
	if r.dmg <= 0.0: return
	sound("steel" if mind.kind == "warden" else "flesh", -4.0)
	var from: Vector3 = (p.position - foe.position).normalized() * mind.def.body * 0.8
	_sparks(foe.position + from + Vector3.UP * 1.5, r.get("crit", false))
	if r.get("crit", false):
		sound("crit", -1.0)
		foe.hurt = 1.6
		p.shake = maxf(p.shake, 0.6)
	if r.get("broke", false): foe.be("broken")

func _sparks(at_: Vector3, great: bool) -> void:
	var s := CPUParticles3D.new()
	s.one_shot = true
	s.explosiveness = 1.0
	s.amount = 70 if great else 26
	s.lifetime = 0.55
	s.direction = Vector3.UP
	s.spread = 80.0
	s.initial_velocity_min = 3.0
	s.initial_velocity_max = 11.0 if great else 7.0
	s.gravity = Vector3(0, -14, 0)
	var b := BoxMesh.new()
	b.size = Vector3(0.025, 0.025, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(3.2, 1.9, 0.8)
	b.material = m
	s.mesh = b
	s.particle_flag_align_y = false
	var c := Curve.new()
	c.add_point(Vector2(0, 1)); c.add_point(Vector2(1, 0))
	s.scale_amount_curve = c
	view.content.add_child(s)
	s.position = at_
	s.emitting = true

func _screen(dt: float) -> void:
	if mind:
		hud.foe = {"title": mind.def.title, "hp": mind.hp / mind.full, "broken": foe.move == "broken"}
		hud.foe_show = 1.0
		hud.lock_at = cam.unproject_position(foe.position + Vector3.UP * foe.heart()) if p.target else Vector2.INF
	hud.stamina = 40.0 + 60.0 * clampf(p.stamina / 400.0, 0.0, 1.0)
	hud.tick(dt)

const GEAR := {"body": "hide_jerkin", "legs": "hide_trousers", "feet": "hide_boots"}
const HERO := {"body": "iron_cuirass", "legs": "hide_trousers", "feet": "hide_boots", "back": "cloak"}
const LINEN := {"body": "flax_shirt", "legs": "flax_trousers", "feet": "foot_wraps"}

func near(type: String) -> Dictionary:
	var s := _site(type)
	return w.landmarks(Cfg.region_of(s[0], s[1])).filter(func(l: Dictionary) -> bool: return l.type == type)[0]

## ------------------------------------------------------------------ the shots
## at_NAME: where it is and how it looks. do_NAME: what happens and how it is seen.

func at_dawn() -> Array:
	shot.merge({"len": 120, "hour": 0.285, "cover": 0.35, "fov": 46.0}, true)
	var s := _brink()
	return [s[0] + sin(s[2]) * 26.0, s[1] + cos(s[2]) * 26.0, s[2]]

func do_dawn() -> void:
	p.auto = {"move": Vector2(0, -1)}
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(f.z, 0, -f.x)
	var start := p.position
	shot["lens"] = func(k: float, t: float) -> void:
		var me := p.position
		var up := lerpf(0.9, 3.6, smoothstep(0.0, 1.0, k))
		aim(me - f * lerpf(3.6, 6.5, k) + r * lerpf(-1.4, 1.2, k) + Vector3.UP * up, me + f * 14.0 + Vector3.UP * lerpf(1.6, 1.2, k))

## The cold open: he wakes.
func at_wake() -> Array:
	shot.merge({"len": 60, "hour": 0.30, "who": GEAR, "held": "sun_blade", "fov": 36.0}, true)
	return _arena("court")

func do_wake() -> void:
	_foe("warden", shot.lm, Vector2(0, -1), Vector2(0, 9))
	mind.state = BossMind.WAKING
	foe.be("wake")
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(1.9 - k * 0.7, 0.7 + k * 0.7, 5.6 - k * 1.7), o + Vector3(-0.1, lerpf(2.7, 4.0, smoothstep(0.1, 0.9, k)), 0))

func at_loom() -> Array:
	shot.merge({"len": 45, "hour": 0.30, "who": GEAR, "held": "sun_blade", "fov": 48.0}, true)
	return _arena("court")

func do_loom() -> void:
	_foe("warden", shot.lm, Vector2(0, -1), Vector2(0.0, 4.6))
	p.target = foe
	cues = [[0.775, order("overhead")], [1.62, func() -> void: p.auto = {"move": Vector2(1, 0.1), "drop": true}], [1.7, func() -> void: p.auto = {"move": Vector2(1, 0.1)}]]
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(-1.5 + k * 0.3, 0.75, 3.6 - k * 0.6), foe.position + Vector3(0.3, 3.0 + k * 0.2, 0))

func _arena(type: String) -> Array:
	var lm := near(type)
	shot["lm"] = lm
	return [lm.x, lm.z + 6.0, 0.0]

## Hand over hand up the great wall, with the world a long way down.
func at_climb() -> Array:
	shot.merge({"len": 60, "pre": 40, "hour": 0.36, "cover": 0.35, "who": LINEN, "fov": 60.0}, true)
	var lm := near("rampart")
	var rng := RandomNumberGenerator.new()
	rng.seed = lm.seed
	var yaw := float(rng.randi_range(0, 1)) * PI / 2  # as LandmarkGen lays it
	shot["foot"] = Basis(Vector3.UP, yaw) * Vector3(-3 * 7.4, 0, 4.6)
	shot["lm"] = lm
	return [lm.x + shot.foot.x, lm.z + shot.foot.z, yaw]

func do_climb() -> void:
	var b := Basis(Vector3.UP, p.yaw)
	p.position = view.to_scene(shot.lm.x, shot.lm.y + 5.0, shot.lm.z) + shot.foot - b.z * 0.5
	p.auto = {"move": Vector2(0, -1)}
	cues = [[0.9, func() -> void: p.auto["jump"] = true]]
	shot["lens"] = func(k: float, _t: float) -> void:
		var me := p.position + Vector3.UP
		aim(me + b * Vector3(lerpf(2.9, 3.6, k), lerpf(0.2, 1.7, k), lerpf(1.9, 2.7, k)), me + b * Vector3(-1.6, lerpf(0.5, -0.5, k), 0.2))

func at_glide() -> Array:
	shot.merge({"len": 90, "pre": 40, "hour": 0.33, "cover": 0.45, "who": LINEN, "lift": 34.0, "fov": 60.0}, true)
	var s := _brink()
	return [s[0] - sin(s[2]) * 16.0, s[1] - cos(s[2]) * 16.0, s[2]]

func do_glide() -> void:
	p.auto = {"move": Vector2(0, -1)}
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(-f.z, 0, f.x)
	p.velocity = f * 8.0
	acting = func(_t: float, _d: float) -> void: if not p.gliding and p.air_time > 0.3: p.auto["jump"] = true
	shot["lens"] = func(k: float, _t: float) -> void:
		var me := p.position + Vector3.UP * 1.4
		aim(me - f * lerpf(3.4, 6.0, k) + r * lerpf(-3.4, 1.4, smoothstep(0.0, 1.0, k)) + Vector3.UP * lerpf(-0.5, 1.9, k), me + f * 9.0 - Vector3.UP * lerpf(-0.3, 1.2, k))

## Running through a land; `off` is where the camera is: right, up, ahead of the runner.
func _run_by(from: Vector3, to: Vector3, look_: Vector3, fast := false) -> void:
	p.auto = {"move": Vector2(0, -1), "sprint": fast}
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(-f.z, 0, f.x)
	shot["lens"] = func(k: float, _t: float) -> void:
		var o := from.lerp(to, k)
		aim(p.position + r * o.x + Vector3.UP * o.y + f * o.z, p.position + r * look_.x + Vector3.UP * look_.y + f * look_.z)

func _in(n: String, more: Dictionary, back := 0.0) -> Array:
	shot.merge(more, true)
	var s := _land(n)
	return [s[0] + sin(s[2]) * back, s[1] + cos(s[2]) * back, s[2]]

func at_blossom() -> Array: return _in("blossom", {"len": 45, "hour": 0.34, "who": LINEN, "fov": 50.0}, 8.0)
func do_blossom() -> void: _run_by(Vector3(-2.6, 0.8, -3.2), Vector3(-1.0, 2.6, -5.6), Vector3(0.4, 1.5, 12))
func at_desert() -> Array: return _in("desert", {"len": 45, "hour": 0.36, "who": LINEN, "fov": 50.0}, 6.0)
func do_desert() -> void: _run_by(Vector3(2.6, 0.9, -4.6), Vector3(1.6, 2.0, -5.8), Vector3(-0.4, 1.7, 12), true)
func at_gloam() -> Array: return _in("gloam", {"len": 45, "hour": 0.80, "who": LINEN, "held": "torch", "fov": 50.0}, 6.0)
func do_gloam() -> void: _run_by(Vector3(-2.4, 1.0, -3.6), Vector3(-1.2, 1.7, -4.8), Vector3(0.6, 1.9, 12))
func at_fen() -> Array: return _in("fen", {"len": 45, "hour": 0.30, "who": LINEN, "fov": 50.0}, 4.0)
func do_fen() -> void: _run_by(Vector3(2.4, 0.8, -3.6), Vector3(1.4, 1.9, -5.0), Vector3(-0.5, 1.8, 12))
func at_snow() -> Array: return _in("snow", {"len": 36, "hour": 0.35, "who": GEAR.merged({"back": "cloak"}), "fov": 50.0}, 6.0)
func do_snow() -> void: _run_by(Vector3(-2.2, 1.0, -4.0), Vector3(-1.2, 2.0, -5.6), Vector3(0.5, 1.8, 12))

func at_ash() -> Array:
	shot.merge({"len": 45, "hour": 0.76, "who": GEAR, "held": "iron_sword", "fov": 52.0}, true)
	var s := _bank(true)
	return [s[0] + sin(s[2]) * 9.0, s[1] + cos(s[2]) * 9.0, s[2]]
func do_ash() -> void: _run_by(Vector3(2.2, 1.0, -4.2), Vector3(1.2, 2.2, -5.6), Vector3(-0.4, 1.4, 12))

func at_fall() -> Array:
	shot.merge({"len": 60, "hour": 0.36, "who": LINEN, "fov": 54.0}, true)
	var s := _river("fall")
	return [s[0] + sin(s[2]) * 4.0, s[1] + cos(s[2]) * 4.0, s[2]]
func do_fall() -> void:
	_run_by(Vector3(1.4, 1.5, -3.2), Vector3(0.6, 2.8, -5.2), Vector3(0.9, 2.6, 12))
	cues = [[1.1, func() -> void: p.auto = {}]]

## Through the mist, and no way back.
func at_gate() -> Array:
	shot.merge({"len": 60, "hour": 0.30, "who": HERO, "held": "sun_blade", "fov": 42.0}, true)
	var lm := near("court")
	shot["lm"] = lm
	return [lm.x, lm.z + 36.0, 0.0]
func do_gate() -> void:
	p.auto = {"move": Vector2(0, -0.42)}
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(0.9, 0.5, k), lerpf(1.0, 1.5, k), lerpf(4.4, 2.6, k)), o + Vector3(0, lerpf(2.4, 2.9, k), -12))

## A home of one's own, at the end of the day.
func at_home() -> Array:
	shot.merge({"len": 75, "hour": 0.728, "cover": 0.45, "who": GEAR, "held": "axe", "fov": 54.0}, true)
	var s := _base("base")
	shot["home"] = s
	return [s[0] - 3.0, s[1] + 1.5, 0.0]

func _hearth() -> void:
	for n: Dictionary in view.nodes_near(view.to_scene(shot.home[0] + 2.0, w.height(shot.home[0] + 2.0, shot.home[1] - 14.0), shot.home[1] - 14.0), 26.0): view._show_node(n.key, false)
	view._struct_set(Vector2i.ZERO, "d:9", {"t": "campfire", "x": shot.home[0] - 0.5, "h": w.height(shot.home[0] - 0.5, shot.home[1] - 5.0), "z": shot.home[1] - 5.0, "yaw": 0.0})

func do_home() -> void:  # it goes up piece by piece, in time
	_hearth()
	var o := view.to_scene(shot.home[0], w.height(shot.home[0], shot.home[1]), shot.home[1])
	p.position = o + Vector3(2.0, 0.2, -2.0)
	p.facing = PI
	var parts := view.structs.values().filter(func(n: Node3D) -> bool: return n.has_meta("mat"))
	parts.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.y * 3.0 + a.position.x * 0.3 < b.position.y * 3.0 + b.position.x * 0.3)
	cues = []
	for i in parts.size():
		var n: Node3D = parts[i]
		n.visible = false
		var at_ := 0.05 + floorf(i / 3.0) * 0.15625
		cues.append([at_, func() -> void:
			n.visible = true
			n.scale = Vector3.ONE * 0.6
			n.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(n, "scale", Vector3.ONE, 0.2)
			if i % 3 == 0: sound("thud" if n.get_meta("mat") == 0 else "clink", -9.0, 0.9 + (i % 5) * 0.06)])
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(-8.0, -3.5, k), lerpf(2.4, 3.2, k), lerpf(1.5, 3.4, k)), o + Vector3(lerpf(-2.0, 0.5, k), 2.0, -12.0))

func at_storm() -> Array:
	shot.merge({"len": 44, "hour": 0.752, "storm": true, "who": GEAR.merged({"back": "rain_cape"}), "held": "torch", "fov": 54.0}, true)
	var s := _base("base")
	shot["home"] = s
	return [s[0] - 2.0, s[1] + 4.0, 0.0]

func do_storm() -> void:
	_hearth()
	for i in 4000:  # wait for the lightning
		if Weather.bolt(w, now_ + 1.9, day.weather.storm)[0] < 0.05 and Vector2(Weather.bolt(w, now_ + 1.9, 1.0)[1], Weather.bolt(w, now_ + 1.9, 1.0)[2]).length() < 1300.0: break
		now_ += 0.04
	day.clouds.made = 0
	day.clouds.piece = 0
	p.auto = {"move": Vector2(0, -0.7)}
	cues = [[0.95, func() -> void: sound("thunder", 0.0)]]
	var o := view.to_scene(shot.home[0], w.height(shot.home[0], shot.home[1]), shot.home[1])
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(3.0, 1.6, k), lerpf(1.9, 2.1, k), lerpf(5.4, 4.2, k)), o + Vector3(-1.0, 3.0, -9.0))

## Someone else's wall, and what goes through it.
func at_keg() -> Array:
	shot.merge({"len": 36, "hour": 0.72, "who": GEAR, "held": "iron_sword", "fov": 52.0}, true)
	var s := _base("base")
	shot["home"] = s
	return [s[0] + 11.0, s[1] - 7.0, PI]

func do_keg() -> void:
	_hearth()
	p.auto = {"move": Vector2(0, -1), "sprint": true}
	var boom := func() -> void:
		var at_: Vector3 = view.structs["0,0/d:1"].position
		view.content.add_child(Air.blast(at_))
		sound("boom", 2.0)
		p.shake = 1.0
		for k: String in view.structs.keys():
			var n: Node3D = view.structs[k]
			if n.position.distance_to(at_) > 6.2: continue
			if n.has_meta("mat"): view.content.add_child(Air.rubble(n.position + Vector3.UP, [Pieces.OAK, Pieces.ROCK, Pieces.STEEL][n.get_meta("mat")]))
			view._struct_gone(Vector2i.ZERO, k.get_slice("/", 1))
	cues = [[0.625, boom]]
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(3.4, 3.8, k), 1.5, lerpf(7.6, 9.4, k)), o + Vector3(1.0, 1.9, 0))

func _beast(kind: String, at_: Vector3, yaw: float, move: Callable) -> Creature:
	var c := Creature.new()
	c.setup(kind)
	view.content.add_child(c)
	c.position = at_
	c.rotation.y = yaw
	beasts.append({"node": c, "move": move})
	return c

func _ground(c: Node3D) -> void: c.position.y = w.height(c.position.x + view.ox, c.position.z + view.oz)

## Deer go by, at speed.
func at_herd() -> Array:
	shot.merge({"len": 38, "hour": 0.30, "cover": 0.35, "who": GEAR, "fov": 40.0}, true)
	var s := _brink()
	return [s[0] + sin(s[2]) * 26.0, s[1] + cos(s[2]) * 26.0, s[2]]

func do_herd() -> void:
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var o := p.position + f * 9.0
	p.position -= f * 8.0
	for i in 5:
		var c := _beast("deer", o - r * (8.0 + i * 2.1) + f * (sin(i * 2.4) * 2.4 + 1.0), atan2(r.x, r.z), func(c: Creature, _t: float, dt: float) -> void:
			c.position += r * 7.4 * dt
			_ground(c)
			c.animate(dt, 1, 7.4, 1.0))
		_ground(c)
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o - f * 6.0 + r * lerpf(-1.0, 1.5, k) + Vector3.UP * 1.0, o + r * lerpf(-2.6, 5.5, k) + Vector3.UP * 1.2)

## A wolf springs, and is met.
func at_wolf() -> Array:
	return _in("forest", {"len": 45, "hour": 0.35, "who": LINEN, "held": "fang_spear", "fov": 44.0})

func do_wolf() -> void:
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var o := p.position
	cues = [[0.40, swing(0)], [0.62, func() -> void: sound("flesh", -3.0); sound("growl", -4.0, 1.3); beasts[0].node.fall()], [1.25, swing(0)]]
	for i in 2:
		var c := _beast("wolf", o + f * (7.4 + i * 2.6) + r * (0.3 - i * 1.6), atan2(-f.x, -f.z), func(c: Creature, t: float, dt: float) -> void:
			var d := (c.position - p.position).length()
			var go := 0.0 if c.dying >= 0.0 or d < 1.9 else 7.4
			c.position -= f * go * dt
			_ground(c)
			c.animate(dt, 2 if d < 3.6 and t < 0.6 + i else 1 if go > 0.0 else 0, go, 1.0))
		_ground(c)
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + r * lerpf(3.9, 3.3, k) - f * 1.1 + Vector3.UP * 1.0, o + f * 1.6 + Vector3.UP * 1.0)

func at_nave() -> Array:
	shot.merge({"len": 38, "hour": 0.34, "who": GEAR, "held": "torch", "fov": 56.0, "lift": 0.5}, true)
	var s := _inside("nave")
	return [s[0] - 1.0, s[1] + 3.0, 0.0]
func do_nave() -> void:
	_run_by(Vector3(1.8, 0.6, -3.0), Vector3(0.9, 1.4, -4.4), Vector3(-0.2, 3.0, 9))
	p.auto = {"move": Vector2(0, -0.55)}

func at_stones() -> Array:
	shot.merge({"len": 60, "hour": 0.735, "who": GEAR.merged({"back": "cloak"}), "fov": 52.0}, true)
	var s := _site("stones")
	return [s[0], s[1], s[2]]
func do_stones() -> void: _run_by(Vector3(1.8, 0.5, -3.2), Vector3(1.0, 1.6, -4.4), Vector3(-1.0, 2.6, 14))

## ------------------------------------------------------------------ the fights

func at_howl() -> Array:
	shot.merge({"len": 60, "hour": 0.32, "cover": 0.33, "who": HERO, "held": "sun_blade", "fov": 40.0}, true)
	return _arena("lair")
func do_howl() -> void:
	_foe("rimefang", shot.lm, Vector2(0, -3), Vector2(0.5, 5.5), true)
	cues = [[-0.55, order("howl")]]
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(3.4, 2.4, k), 0.9, lerpf(7.6, 6.2, k)), o + Vector3(0, lerpf(2.2, 3.0, k), 0.6))

func at_pounce() -> Array:
	shot.merge({"len": 60, "hour": 0.32, "cover": 0.33, "who": HERO, "held": "sun_blade", "fov": 50.0}, true)
	return _arena("lair")
func do_pounce() -> void:
	_foe("rimefang", shot.lm, Vector2(0, -6), Vector2(0.0, 4.0))
	p.target = foe
	cues = [[0.0, order("pounce")], [1.02, func() -> void: p.auto = {"move": Vector2(1, -0.35), "drop": true}], [1.7, func() -> void: p.auto = {}], [1.75, swing(0)], [2.15, swing(0)]]
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(-2.6, -3.4, k), 0.7, lerpf(3.6, 4.0, k)), (p.position + foe.position) * 0.5 + Vector3(0, 1.4, 0))

func at_breath() -> Array:
	shot.merge({"len": 45, "hour": 0.32, "cover": 0.33, "who": HERO, "held": "sun_blade", "fov": 46.0}, true)
	return _arena("lair")
func do_breath() -> void:
	_foe("rimefang", shot.lm, Vector2(0, -3), Vector2(-2.0, 4.0))
	p.auto = {"move": Vector2(-1, 0.25), "sprint": true}
	cues = [[-0.85, order("breath")]]
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(4.8, 4.0, k), 1.1, lerpf(8.6, 8.0, k)), o + Vector3(-1.9, 1.5, 3.0))

func at_quake() -> Array:
	shot.merge({"len": 45, "hour": 0.32, "cover": 0.33, "who": HERO, "held": "sun_blade", "fov": 50.0}, true)
	return _arena("lair")
func do_quake() -> void:
	_foe("rimefang", shot.lm, Vector2(0, -3), Vector2(0.8, 3.6), true)
	p.target = foe
	cues = [[-0.33, order("quake")], [0.95, func() -> void: p.auto = {"jump": true, "move": Vector2(0, -0.6)}], [1.32, swing(1)]]
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(3.6, 3.0, k), 0.6, lerpf(3.2, 2.6, k)), foe.position + Vector3(0.6, 1.7, 2.6))

func at_leap() -> Array:
	shot.merge({"len": 60, "hour": 0.30, "who": HERO, "held": "sun_blade", "fov": 52.0}, true)
	return _arena("court")
func do_leap() -> void:
	_foe("warden", shot.lm, Vector2(0, -8), Vector2(0, 5), true)
	p.target = foe
	cues = [[0.325, order("leap")], [1.62, func() -> void: p.auto = {"move": Vector2(-1, 0.4), "drop": true}], [2.3, func() -> void: p.auto = {}]]
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(2.2, 2.8, k), 0.6, lerpf(3.4, 4.4, k)), foe.position.lerp(o, 0.35) + Vector3(0, 2.3, 0))

## As it is played: over the shoulder, with everything on the screen.
func at_roll() -> Array:
	shot.merge({"len": 120, "hour": 0.30, "who": HERO, "held": "sun_blade", "chase": true}, true)
	return _arena("court")
func do_roll() -> void:
	_foe("warden", shot.lm, Vector2(0, -2), Vector2(0.6, 3.2))
	p.target = foe
	p.tall = foe.heart()
	p.zoom = 4.6
	mind.hp = mind.full * 0.72
	_hud()
	cues = [[-0.20, order("cleave")], [0.54, func() -> void: p.auto = {"move": Vector2(-0.8, -0.6), "drop": true}], [1.12, func() -> void: p.auto = {}], [1.15, swing(0)], [1.60, swing(0)],
		[1.75, order("backhand")], [2.12, func() -> void: p.auto = {"move": Vector2(0.9, 0.5), "drop": true}], [2.72, func() -> void: p.auto = {}], [2.80, swing(1)], [4.0, swing(0)]]

func at_nova() -> Array:
	shot.merge({"len": 60, "hour": 0.30, "who": HERO, "held": "sun_blade", "fov": 50.0}, true)
	return _arena("court")
func do_nova() -> void:
	_foe("warden", shot.lm, Vector2(0, -2), Vector2(0.8, 3.0), true)
	cues = [[-0.33, order("nova")], [0.5, func() -> void: p.yaw = PI; p.auto = {"move": Vector2(0.1, -1), "sprint": true}], [1.7, func() -> void: p.auto = {"move": Vector2(0.1, -1), "drop": true}]]
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(-2.6, -3.8, k), lerpf(1.1, 1.6, k), lerpf(10.5, 14.0, k)), o + Vector3(0.4, 2.2, 0))

## Down on one knee: now.
func at_crit() -> Array:
	shot.merge({"len": 60, "hour": 0.30, "who": HERO, "held": "sun_blade", "fov": 42.0}, true)
	return _arena("court")
func do_crit() -> void:
	_foe("warden", shot.lm, Vector2(0, -2), Vector2(-0.2, 3.6), true)
	mind.stance = 0.0
	mind._go(BossMind.BROKEN)
	mind.struck = {}
	foe.be("broken")
	p.target = foe
	cues = [[0.04, func() -> void: p.auto = {"move": Vector2(0, -1), "sprint": true}], [0.36, func() -> void: p.auto = {}], [0.83, swing(1, 60.0, 0.0)]]
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(lerpf(5.4, 4.5, k), 1.0, lerpf(3.6, 3.2, k)), o + Vector3(0.0, 1.8, 1.7))

func at_fell() -> Array:
	shot.merge({"len": 75, "hour": 0.30, "who": HERO, "held": "sun_blade", "fov": 44.0}, true)
	return _arena("court")
func do_fell() -> void:
	_foe("warden", shot.lm, Vector2(0, -2), Vector2(0.2, 3.4), true)
	mind = null
	foe.act = 4
	foe.be("broken")
	for i in 60: foe.animate(1.0 / 60, 24, 0.0, 0.0)
	foe.fall()
	acting = func(_t: float, dt: float) -> void: if is_instance_valid(foe): foe.animate(dt, 24, 0.0, 0.0)
	p.facing = PI
	var o := foe.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o + Vector3(1.0, lerpf(1.2, 1.7, k), lerpf(7.6, 8.8, k)), o + Vector3(0, 1.8, 0))

## The last of the light, and the name.
func at_title() -> Array:
	shot.merge({"len": 150, "hour": 0.742, "cover": 0.5, "who": HERO, "held": "", "fov": 46.0}, true)
	var best := []
	var score := -1e9
	for i in 9000:  # high ground with a long way down to the west, where the sun goes
		var x := 256.0 + (w.rand01(i, 5, 9) - 0.5) * 7000.0
		var z := 256.0 + (w.rand01(i, 6, 9) - 0.5) * 7000.0
		var h := w.height(x, z)
		if h < 20.0 or absf(w.climate(x, z).x) > 0.22 or absf(w.height(x + 2, z) - h) + absf(w.height(x, z + 2) - h) > 0.9: continue
		var q := clampf(h - w.height(x - 24, z + 6), 0, 25) + clampf(h - w.height(x - 160, z + 50), 0, 50) + clampf(w.height(x - 1500, z + 300) - h, -30, 60) * 0.5 + clampf(w.height(x - 1500, z + 700) - h, -30, 60) * 0.5
		if w.height(x - 70, z + 20) > h - 4.0 or w.height(x + 9, z - 2) > h + 2.0: continue
		if q > score:
			score = q
			best = [x, z, PI / 2 + 0.25]
	return best

func do_title() -> void:
	var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var o := p.position
	shot["lens"] = func(k: float, _t: float) -> void:
		aim(o - f * lerpf(4.2, 6.4, k) + r * 1.5 + Vector3.UP * lerpf(1.5, 2.3, k), o + f * 20.0 + r * 2.2 + Vector3.UP * lerpf(2.6, 3.6, k))

func _hud() -> void:
	if hud == null:
		hud = Hud.new()
		hud.world = w
		root.add_child(hud)
		hud.me = {"hp": 96.0, "max_hp": 140.0, "stam": 120.0, "hunger": 80.0, "held": "sun_blade", "inv": {}, "gear": {}, "temp": 14.0}
		hud.stamina_max = 120.0
	hud.clock_t = hour
	hud.visible = true
