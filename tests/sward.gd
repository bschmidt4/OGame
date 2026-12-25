extends SceneTree
## Grass, measured and proven. For each of a few places it says how many blades grow within reach, how many
## of them are in view, how many are left once what is hidden has gone, and the triangles that makes; and it
## draws the same frame with the hidden ones left in, to see that nobody could tell. Then it swings and
## walks the camera and checks every frame of that too. Needs a display, so tests/run.sh leaves it out:
##   godot --path . --resolution 1280x720 -s tests/sward.gd [-- --at meadow,feet,valley,above,hill,wall --density 1 --msaa 0 --out DIR --turn 6]

var view := WorldView.new()
var day := Daylight.new()
var cam := Camera3D.new()
var bad := 0
var out := ""

func _init() -> void: _run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += int(not ok)

func _run() -> void:
	var a := Args.parse()
	out = Args.one(a, "out", "")
	if out: DirAccess.make_dir_recursive_absolute(out)
	if RenderingServer.get_rendering_device() == null:
		print("nothing to measure: the grass is laid out by hand here")
		quit()
		return
	var s := Session.new()
	view.session = s
	view.add_child(s)
	root.add_child(view)
	root.add_child(day)
	day.set_quality(int(Args.one(a, "quality", "0")))
	day.lend(view.sward.veil)
	root.msaa_3d = int(Args.one(a, "msaa", "0")) as Viewport.MSAA
	view.builds_per_frame = 60
	view.set_grass(float(Args.one(a, "density", "1")))
	cam.fov = 58; cam.far = 5200; cam.near = 0.08
	root.add_child(cam)
	cam.make_current()
	RenderingServer.global_shader_parameter_set("player_pos", Vector3(0, -999, 0))
	var t0 := Time.get_ticks_usec()
	var b := TerrainJob.grass(view.gen, 256.0, 256.0)
	var flora := 0
	for k: String in TerrainJob.FLORA: flora += b[k].size() * 4
	print("a patch of 32 m takes a worker %.0f ms and is %d bytes of soil and %d of flowers; all the card keeps is %.1f MB of soil and %.1f MB of tufts" % [(Time.get_ticks_usec() - t0) / 1000.0, Sward.WORDS * 4, flora, Sward.ACROSS * Sward.ACROSS * Sward.WORDS * 4 / 1048576.0, view.sward.room() / 1048576.0])
	for n: String in Args.one(a, "at", "meadow,feet,valley,above,hill,wall").split(","):
		await _stand(n, int(Args.one(a, "turn", "6")))
	print("ALL PASSED" if bad == 0 else "FAILED (%d)" % bad)
	quit(int(bad > 0))

## [x, z, metres above the ground, yaw, pitch]
func _spot(n: String) -> Array:
	var w := view.gen
	match n:
		"feet": return [256.0, 256.0, 1.65, 0.85, -1.25]
		"above": return [256.0, 256.0, 34.0, 0.85, -0.55]
		"wall":  # ten metres from the side of an abbey
			for r in 60:
				for lm: Dictionary in w.landmarks(Vector2i(r % 8 - 4, r / 8 - 4)):
					if lm.type != "abbey": continue
					for k in 12:
						var d := Vector2.from_angle(k * TAU / 12)
						var x: float = lm.x + d.x * 26.0
						var z: float = lm.z + d.y * 26.0
						if TerrainJob.lawn(w.climate(x, z), w.height(x, z), 1.0, 0.0) > 0.9 and absf(w.height(x, z) - lm.y) < 1.5: return [x, z, 1.65, atan2(d.x, d.y), -0.05]
		"hill", "valley":  # facing rising ground close by, or falling ground
			var best := []
			var score := -1e9
			for i in 6000:
				var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 3000.0
				var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 3000.0
				var h := w.height(x, z)
				var steep := maxf(absf(w.height(x + 2, z) - h), absf(w.height(x, z + 2) - h))
				if h < 4.0 or steep > 0.5 or TerrainJob.lawn(w.climate(x, z), h, 1.0, 0.0) < 0.9: continue
				var yaw := w.rand01(i, 3, 9) * TAU
				var d := Vector2(-sin(yaw), -cos(yaw))
				var at := func(m: float) -> float: return w.height(x + d.x * m, z + d.y * m) - h
				var q: float = clampf(at.call(28.0), 0, 6) - absf(at.call(14.0) * 2.0 - at.call(28.0)) + clampf(at.call(28.0) - at.call(60.0), 0, 9) if n == "hill" else clampf(-at.call(80.0), 0, 24) + clampf(at.call(700.0), -10, 60) * 0.2 - absf(at.call(8.0)) * 2.0 - maxf(at.call(25.0), 0.0) * 6.0
				if q > score:
					score = q
					best = [x, z, 1.65, yaw, -0.03 if n == "hill" else -0.16]
			return best
	return [256.0, 256.0, 1.65, 0.85, -0.12]

func _look() -> Image:
	await process_frame
	view.sward._last = Time.get_ticks_usec() - 16667  # as if it kept 60 frames a second
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _stand(n: String, turns: int) -> void:
	var p := _spot(n)
	Engine.time_scale = 1.0
	var calm := 0
	for i in 9000:
		view.update(p[0], p[1], 0.3)
		calm = calm + 1 if view.jobs.is_empty() and view.grass_jobs.is_empty() and view.done.is_empty() else 0
		if calm > 5: break
		OS.delay_msec(3)
		await process_frame
	_sky(p)
	day.update(0.40, 0.0)
	cam.position = view.to_scene(p[0], view.gen.height(p[0], p[1]) + p[2], p[1])
	cam.rotation = Vector3(p[4], p[3], 0)
	view.sward.tell = true
	for i in 16: await process_frame  # the light of a new sky comes in over a few frames
	Engine.time_scale = 0.0  # nothing sways between two pictures to be compared
	for i in 2: await _look()
	var told := []
	var prims := []
	var pics: Array[Image] = []
	for all: bool in [true, false]:
		view.sward.see_all = all
		await _look()
		pics.append(await _look())
		told.append(view.sward.tally())
		prims.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var t: PackedInt32Array = told[1]
	var tri := (t[0] * 7 + t[1] * 3 + t[2]) * 8
	print("%s: %d blades grow within reach, %d in view, %d drawn with the hidden left out (%d near, %d further, %d far): %d triangles, against %d" % [n, t[3] * 8, t[4] * 8, (t[0] + t[1] + t[2]) * 8, t[0] * 8, t[1] * 8, t[2] * 8, tri, (told[0][0] * 7 + told[0][1] * 3 + told[0][2]) * 8])
	if out: pics[1].save_png("%s/%s.png" % [out, n])
	_same(n + ", standing still", pics[1], pics[0])
	# on the move: pick by the last frame's depths, then draw the same view with nothing left out
	var worst := 0
	for i in turns:
		cam.rotation.y += [0.02, 0.10, 0.25][i % 3]
		cam.position += Vector3(0.12, 0.02, -0.12)
		view.sward.see_all = false
		var quick := await _look()
		view.sward.see_all = true
		worst = maxi(worst, _differ(quick, await _look()))
	if turns: check(worst < 40, "%s, on the move: %d pixels differ at worst" % [n, worst])
	view.sward.see_all = false
	if n == "meadow":  # the scene's origin jumps under the player now and then: nothing may show it
		cam.position = view.to_scene(p[0], view.gen.height(p[0], p[1]) + p[2], p[1])
		for i in 2: await _look()
		var here := await _look()
		cam.position += view.recentre(p[0] + 1024.0, p[1] + 1024.0)
		_sky(p)
		var there := await _look()
		var off := _differ(here, there)
		check(off < here.get_width() * here.get_height() / 200, "%s: %d pixels differ when the origin moves" % [n, off])
		cam.position += view.recentre(p[0], p[1])
	var t0 := Time.get_ticks_usec()
	for i in 20: view.sward._pick()
	print("%s: asking for a frame's grass takes the main thread %.2f ms" % [n, (Time.get_ticks_usec() - t0) / 20000.0])

func _sky(p: Array) -> void:
	var climate_ := view.gen.climate(p[0], p[1])
	day.skies(view.gen, view.to_scene(p[0], view.gen.height(p[0], p[1]), p[1]), view.ox, view.oz, 0.0, 0.40, climate_)

func _same(n: String, a: Image, b: Image) -> void:
	var d := _differ(a, b)
	check(d < 40, "%s: %d pixels differ" % [n, d])
	if d >= 40 and out: b.save_png("%s/%s_all.png" % [out, n.get_slice(",", 0)])

## Pixels that differ by more than a rounding error in any colour.
func _differ(a: Image, b: Image) -> int:
	a.convert(Image.FORMAT_RGB8); b.convert(Image.FORMAT_RGB8)
	var x := a.get_data()
	var y := b.get_data()
	var n := 0
	for i in range(0, x.size(), 3):
		if absi(x[i] - y[i]) > 6 or absi(x[i + 1] - y[i + 1]) > 6 or absi(x[i + 2] - y[i + 2]) > 6: n += 1
	return n
