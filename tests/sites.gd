extends SceneTree
## Walks the real player body through the new landmarks. gd --headless --path . -s tests/sites.gd

var w := WorldGen.new()
var view := WorldView.new()
var fails := 0
var judge: Node = load("res://server/region_server.gd").new()  # a server's opinion of every step
var steps := 0
var last := {}      # reports a tenth of a second apart, and as they look when two of three are lost
var refused := {6: 0, 18: 0}

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: fails += 1

func _find(type: String) -> Dictionary:
	for ring in 12:
		for rz in range(-ring, ring + 1):
			for rx in range(-ring, ring + 1):
				if maxi(absi(rx), absi(rz)) == ring:
					for lm: Dictionary in w.landmarks(Vector2i(rx, rz)):
						if lm.type == type: return lm
	return {}

func _run() -> void:
	Engine.max_physics_steps_per_frame = 60
	var s := Session.new()
	view.session = s
	view.add_child(s)
	view.grass_density = 0.0
	view.builds_per_frame = 60
	root.add_child(view)
	# in at the west door, up the nave to the altar
	await _walk("abbey", [Vector3(0, 0, 27), Vector3(0, 0, 14), Vector3(5.4, 0, 2), Vector3(5.2, 0, -10), Vector3(1.2, 0, -12.6)], false)
	await _walk("mural", [Vector3(0, 0, 11), Vector3(0, 0, 1.6), Vector3(0, 0, -4.0)], true)
	await _walk("court", [Vector3(0, 0, 31), Vector3(0, 0, 14), Vector3(0, 0, -3), Vector3(0, 0, -17.5)], false)
	await _walk("lair", [Vector3(0, 0, 27), Vector3(0, 0, 12), Vector3(0, 0, -6)], false)
	await _walk("stones", [Vector3(0.2, 0, 14), Vector3(0.2, 0, 3.4), Vector3(0.2, 0, 1.2)], false)
	await _climb()
	judge.free()
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	quit(1 if fails else 0)

func _judge(p: Player) -> void:
	var at := {"x": view.ox + p.position.x, "y": p.position.y, "z": view.oz + p.position.z}
	for gap: int in refused:
		if steps % gap == 0:
			if last.has(gap) and judge._walled(last[gap], at.x, at.y, at.z):
				refused[gap] += 1
				if OS.has_environment("TRACE"): print("  refused ", gap, " ", last[gap], " -> ", at)
			last[gap] = at
	steps += 1

func _seat(lm: Dictionary) -> void:
	var def := LandmarkGen.build(lm)
	judge.lms = {lm.q: {"site": lm, "def": def, "stone": Stonework.new(def)}}
	judge.sites = {lm.q: LandmarkGen.init_state(def)}
	last = {}
	refused = {6: 0, 18: 0}

func _verdict(what: String) -> void:
	check(refused[6] == 0 and refused[18] == 0, "%s: a server watching would not have objected (%d, %d with reports lost)" % [what, refused[6], refused[18]])

## Up a pier of the great wall, over the parapet, and off again.
func _climb() -> void:
	var lm := _find("rampart")
	for i in 4000:
		view.update(lm.x, lm.z, 0.3)
		if view.solid_at(lm.x, lm.z) and view.jobs.is_empty() and view.done.is_empty(): break
		OS.delay_msec(2)
		await process_frame
	var p := Player.new()
	view.content.add_child(p)
	p.avatar.setup(1)
	_seat(lm)
	var turn := RandomNumberGenerator.new()
	turn.seed = lm.seed
	var yaw := float(turn.randi_range(0, 1)) * PI / 2  # as LandmarkGen lays it
	var foot := Basis(Vector3.UP, yaw) * Vector3(-3 * 7.4, 1.8, 4.6)
	p.position = view.to_scene(lm.x, lm.y, lm.z) + foot
	p.yaw = yaw
	p.auto = {"move": Vector2(0, -1)}
	var up := false
	for i in 1500:
		await physics_frame
		p.stamina = p.max_stamina
		p.step(1.0 / 60)
		_judge(p)
		if p.position.y > lm.y + 13.2 and p.is_on_floor():
			up = true
			break
	check(up, "rampart: climbed %.1f m onto the wall walk" % (p.position.y - lm.y))
	p.auto = {"move": Vector2(0, 1)}
	for i in 240:
		await physics_frame
		p.step(1.0 / 60)
		_judge(p)
	check(p.position.y < lm.y + 9.0, "rampart: and off the side again")
	_verdict("rampart")
	p.queue_free()

func _walk(type: String, path: Array, gate: bool) -> void:
	var lm := _find(type)
	var x: float = lm.x
	var z: float = lm.z
	for i in 4000:
		view.update(x, z, 0.3)
		if view.solid_at(x, z) and view.jobs.is_empty() and view.done.is_empty(): break
		OS.delay_msec(2)
		await process_frame
	var p := Player.new()
	view.content.add_child(p)
	p.avatar.setup(1)
	p.auto = {}
	p.position = view.to_scene(x, lm.y + 1.0, z) + path[0]
	_seat(lm)
	for i in 40: await physics_frame; p.step(1.0 / 60)
	for leg in range(1, path.size()):
		var to: Vector3 = view.to_scene(x, lm.y, z) + path[leg]
		if gate and leg == path.size() - 1:
			var shut: bool = await _go(p, to, 150)
			check(not shut, "%s: the shut door holds" % type)
			for k: Vector3i in view.sites:
				var site: Site = view.sites[k]
				if site.lm.type == type and absf(site.lm.x - x) < 1.0:
					var st := LandmarkGen.init_state(site.def)
					for e: int in site.def.puzzles[0].answer:
						for el: Dictionary in site.def.elems:
							if el.type == "seq" and el.k == e: LandmarkGen.press(site.def, st, el)
					check(st.puz[0].done, "%s: its puzzle can be solved" % type)
					site.set_state(st)
					judge.sites[lm.q] = st
			for i in 170: await physics_frame
		check(await _go(p, to, 420), "%s: reached waypoint %d of %d (%.1f m short)" % [type, leg, path.size() - 1, Vector2(p.position.x - to.x, p.position.z - to.z).length()])
	_verdict(type)
	p.queue_free()

func _go(p: Player, to: Vector3, steps: int) -> bool:
	for i in steps:
		var d := Vector2(to.x - p.position.x, to.z - p.position.z)
		if OS.has_environment("TRACE") and i % 30 == 0: print("  ", p.position - view.to_scene(0,0,0), " mode ", p.mode, " wall ", p.is_on_wall(), " to ", d)
		if d.length() < 0.7:
			return true
		p.yaw = 0.0
		p.auto = {"move": d.normalized()}
		await physics_frame
		p.step(1.0 / 60)
		_judge(p)
	return false
