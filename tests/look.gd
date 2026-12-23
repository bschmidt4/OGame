extends SceneTree
## Postcards of the world without a server: quick to run while working on how it looks.
## godot --path . -s tests/look.gd -- --out DIR --scenes meadow,desert,ash,gloam,snow,autumn,forest,abbey,rampart,mural --time 0.4

var w := WorldGen.new()
var view := WorldView.new()
var day := Daylight.new()
var air := Air.new()
var cam := Camera3D.new()
var who := Avatar.new()
var at := Vector3.ZERO  # x, height, z in world metres (small numbers here, so 32 bits do)
var t := 0.4

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := Args.parse()
	t = float(Args.one(a, "time", "0.40"))
	var s := Session.new()
	view.session = s
	view.add_child(s)
	root.add_child(view)
	root.add_child(day)
	day.water = view.water.material_override
	root.add_child(air)
	view.builds_per_frame = 60
	day.set_quality(int(Args.one(a, "quality", "1")))
	view.grass_density = float(Args.one(a, "grass", "1"))
	cam.fov = 58; cam.far = 5200; cam.near = 0.08
	root.add_child(cam)
	who.setup(1)
	root.add_child(who)
	for n in Args.one(a, "scenes", "meadow").split(","):
		var spot: Array = _inside(n) if n in ["nave", "gate"] else _site(n) if n in WorldGen.SITE_R else _land(n)
		if not spot:
			print("no place for ", n)
			continue
		await _shoot(n, spot, Args.one(a, "out", "/tmp"))
	quit()

## [x, z, yaw, pitch, distance, camera height above the figure]
func _land(n: String) -> Array:
	if n == "meadow": return [256.0, 256.0, 0.85, -0.10, 6.0]
	if n == "brink": return _brink()
	if n in ["ash", "shore"]: return _bank(n == "ash")
	var best := []
	var score := -1e9
	for i in 9000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 16000.0
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 16000.0
		var c := w.climate(x, z)
		var v: float = {"desert": WorldGen.sandy(c), "gloam": WorldGen.gloaming(c), "snow": smoothstep(-0.4, -0.7, c.x), "autumn": smoothstep(-0.12, -0.25, c.x) * smoothstep(-0.42, -0.3, c.x) * smoothstep(0.1, 0.0, c.y), "forest": smoothstep(0.2, 0.3, c.y) * smoothstep(0.37, 0.33, c.y)}[n]
		if v < 0.97: continue
		var h := w.height(x, z)
		if h < 5.0 or absf(w.height(x + 3, z) - h) + absf(w.height(x, z + 3) - h) > 1.6: continue
		for k in 8:  # look across low ground, or fire, at something high
			var yaw := k * PI / 4
			var d := Vector2(-sin(yaw), -cos(yaw))
			var near := w.height(x + d.x * 40, z + d.y * 40)
			var far := w.height(x + d.x * 420, z + d.y * 420)
			var q := clampf(h - near, -4, 9) + clampf(far - h, -20, 90) * 0.3
			if q > score:
				score = q
				best = [x, z, yaw, -0.10, 6.0]
	return best

## Beside a lake of fire, or the sea.
func _bank(fire: bool) -> Array:
	var level := Cfg.LAVA if fire else Cfg.WATER
	var best := []
	var score := 0.0
	for i in 6000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 16000.0
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 16000.0
		if (WorldGen.ashen(w.climate(x, z)) > 0.9) != fire or w.height(x, z) > level - 1.5: continue
		for k in 8:
			var yaw := k * PI / 4
			var d := Vector2(sin(yaw), cos(yaw))  # walk backwards out of the lake
			for s in range(14, 90, 6):
				var h := w.height(x + d.x * s, z + d.y * s)
				if h < level + 0.6: continue
				if h < level + 4.0 and absf(w.height(x + d.x * (s + 5), z + d.y * (s + 5)) - h) < 2.5 and absf(w.climate(x, z).x) < (9.0 if fire else 0.25):
					var q := s * 0.5 + clampf(w.height(x - d.x * 260, z - d.y * 260) - level, 0, 90)
					if q > score:
						score = q
						best = [x + d.x * (s + 3), z + d.y * (s + 3), yaw, -0.12, 6.0]
				break
	return best

func _brink() -> Array:
	var best := []
	var score := 0.0
	for i in 5000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 1100.0
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 1100.0
		var h := w.height(x, z)
		if w.climate(x, z).x < -0.2 or absf(w.height(x + 2, z) - h) + absf(w.height(x, z + 2) - h) > 0.8: continue
		for k in 8:
			var yaw := k * PI / 4
			var d := Vector2(-sin(yaw), -cos(yaw))
			var q := clampf(h - w.height(x + d.x * 22, z + d.y * 22), 0, 35) + clampf(h - w.height(x + d.x * 130, z + d.y * 130), 0, 40) + clampf(w.height(x + d.x * 1300, z + d.y * 1300) - h, 0, 90)
			if q > score:
				score = q
				best = [x, z, yaw, -0.16, 7.0]
	return best

## The abbey's nave, and the ground before its tower.
func _inside(n: String) -> Array:
	var lm: Dictionary = w.landmarks(Vector2i.ZERO).filter(func(l: Dictionary) -> bool: return l.type == "abbey")[0]
	return [lm.x + 1.0, lm.z + 7.0, 0.12, 0.16, 5.0] if n == "nave" else [lm.x + 9.0, lm.z + 41.0, 0.30, 0.24, 6.0]

func _site(type: String) -> Array:
	for ring in 14:
		for rz in range(-ring, ring + 1):
			for rx in range(-ring, ring + 1):
				if maxi(absi(rx), absi(rz)) != ring: continue
				for lm: Dictionary in w.landmarks(Vector2i(rx, rz)):
					if lm.type == type:
						var r: float = lm.r * {"abbey": 1.75, "rampart": 1.5, "mural": 1.15, "vault": 1.25, "tower": 3.4}.get(type, 1.3)
						return [lm.x + r * 0.42, lm.z + r * 0.90, 0.42, 0.04 if type != "tower" else 0.2, 7.0]
	return []

func _shoot(n: String, p: Array, out: String) -> void:
	RenderingServer.render_loop_enabled = false  # no point drawing while it loads
	for i in 9000:
		view.update(p[0], p[1], 0.3)
		if i > 3 and view.jobs.is_empty() and view.grass_jobs.is_empty() and view.done.is_empty(): break
		OS.delay_msec(2)
		await process_frame
	RenderingServer.render_loop_enabled = true
	var y := maxf(w.height(p[0], p[1]), -0.5)
	var c := w.climate(p[0], p[1])
	if n == "nave": y += 0.3
	who.position = view.to_scene(p[0], y, p[1])
	who.rotation.y = p[2] + PI + 0.35
	who.animate(1.0, Avatar.IDLE, 0.0)
	RenderingServer.global_shader_parameter_set("player_pos", who.position)
	cam.rotation = Vector3(p[3], p[2], 0)
	cam.position = who.position + Vector3(0, 1.5, 0) + cam.basis.z * p[4] + cam.basis.x * 1.2
	cam.position.y = maxf(cam.position.y, w.height(cam.position.x + view.ox, cam.position.z + view.oz) + 0.8)
	day.update(t, smoothstep(-0.2, -0.6, c.x), WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c))
	air.update(who.position, [WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c)], WorldGen.snowiness(c, y), t, day.env.fog_light_color)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("shot %s at %.0f, %.0f  y %.0f  after %d ms" % [n, p[0], p[1], y, Time.get_ticks_msec()])
