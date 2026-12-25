extends SceneTree
## Postcards of the world without a server: quick to run while working on how it looks.
## godot --path . -s tests/look.gd -- --out DIR --scenes meadow,desert,ash,gloam,snow,autumn,forest,abbey,rampart,mural --time 0.4
## What players build: base, and door0 door1 door2, room0 room1 room2 for wood, stone and iron from close by and inside.

var w := WorldGen.new()
var view := WorldView.new()
var day := Daylight.new()
var air := Air.new()
var rain := Rain.new()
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
	if a.has("laid-out"):  # grass as cards without compute shaders get it
		view.sward.free()
		view.sward = Sward.new(true)
	root.add_child(view)
	root.add_child(day)
	day.waters = [view.water.material_override, view.river_mat]
	day.lend(view.sward.veil)
	root.add_child(air)
	root.add_child(rain)
	view.builds_per_frame = 60
	day.set_quality(int(Args.one(a, "quality", "1")))
	root.msaa_3d = int(Args.one(a, "msaa", "0")) as Viewport.MSAA
	if a.has("rays"):
		day.set_rays(true)
		view.set_rays(day.rays)
	view.grass_density = float(Args.one(a, "grass", "1"))
	cam.fov = 58; cam.far = 5200; cam.near = 0.08
	root.add_child(cam)
	who.setup(1)
	root.add_child(who)
	for n in Args.one(a, "scenes", "meadow").split(","):
		if "/" in n:  # court/overhead@1.1: a moment of a fight, with what the player would have on the screen
			await _bout(n, Args.one(a, "out", "/tmp"))
			continue
		var spot: Array = [256.0, 256.0, 0.85, 0.42, 6.0] if n == "sky" else _inside(n) if n in ["nave", "gate"] else _site(n) if n in WorldGen.SITE_R else _land(n)
		if not spot:
			print("no place for ", n)
			continue
		await _shoot(n, spot, Args.one(a, "out", "/tmp"))
	quit()

var staged := false  # the next moment of the same fight needs no new sky
var foe: Boss
var hud: Hud

func _bout(n: String, out: String) -> void:
	var type := n.get_slice("/", 0)
	var move := n.get_slice("/", 1).get_slice("@", 0)
	var secs := float(n.get_slice("@", 1))
	var s := _site(type)
	var lm: Dictionary = w.landmarks(Cfg.region_of(s[0], s[1])).filter(func(l: Dictionary) -> bool: return l.type == type)[0]
	var kind := "warden" if type == "court" else "rimefang"
	var far: float = {"breath": 7.5, "howl": 8.0, "crescent": 9.0, "sleep": 13.0, "": 7.0}.get(move, 5.0)
	if foe: foe.free()
	foe = Boss.new()
	foe.setup(kind)
	root.add_child(foe)
	var floor_: float = LandmarkGen.build(lm).mobs[0].p.y + lm.y
	var second := move in ["nova", "spin", "crescent", "howl", "quake", "rage"]
	var act := 10 if second else 0
	view.update(lm.x, lm.z, 0.1)
	var spot := view.to_scene(lm.x, floor_, lm.z)
	foe.position = spot
	foe.rotation.y = 0.25
	foe.strikes.connect(func(h: Dictionary) -> void:
		var fx: BossFx
		if h.kind == "ring": fx = BossFx.ring(foe.position + Vector3.UP * 0.05, foe.rotation.y, h, BossFx.GOLD if kind == "warden" else BossFx.FROST)
		elif h.kind == "line" and h.r > 10.0: fx = BossFx.furrow(foe.position, foe.rotation.y, h, BossFx.GOLD)
		elif move == "nova": fx = BossFx.nova(foe.position, 0.0, 2.0, h.r, BossFx.GOLD)
		if fx:
			fx.set_meta("born", foe.t)
			root.add_child(fx))
	foe.did.connect(func(what: String, _at: Vector3) -> void:
		if what == "land": root.add_child(BossFx.dust(Vector3(foe.tip().x, foe.position.y, foe.tip().z), 1.6, Color(0.60, 0.55, 0.47), 30, 3.2)))
	if hud == null:
		hud = Hud.new()
		hud.world = w
		root.add_child(hud)
		hud.me = {"hp": 74.0, "max_hp": 140.0, "stam": 120.0, "hunger": 80.0, "held": "sun_blade", "inv": {}, "gear": {}, "temp": 14.0}
		hud.stamina = 61.0
		hud.stamina_max = 120.0
		who.wear(Items.mask({"body": "hide_jerkin", "legs": "hide_trousers", "feet": "hide_boots"}))
		who.hold("sun_blade")
	hud.foe = {"title": Bosses.KIND[kind].title, "hp": 0.41 if second else 0.83, "broken": move == "broken"} if move != "sleep" else {}
	hud.foe_show = 1.0 if move != "sleep" else 0.0
	hud.foe_was = 0.5 if second else 0.9
	if move == "fell": hud.say(Bosses.KIND[kind].fell, Color(1.0, 0.86, 0.50))
	hud.verdict[1] = 1.6 if move == "fell" else 9.0
	if move == "howl":
		for p: Vector3 in [Vector3(0.5, 0, far), Vector3(-3.5, 0, 6), Vector3(4, 0, 5)]:
			var fx := BossFx.spikes(spot + p, 0.95, 2.1)
			root.add_child(fx)
	await _shoot(n, [lm.x + 0.8, lm.z + far, 0.10, -0.10, 6.6], out, func() -> void:
		who.position.y = spot.y
		cam.position = who.position + Vector3(0, 1.5, 0) + cam.basis.z * 6.6 + cam.basis.x * 0.9
		who.rotation.y = PI + 0.1
		if move not in ["sleep", "fell"]: foe.be("")
		var st: int = {"sleep": 0, "wake": 5, "rage": 5, "broken": 4, "": 1, "fell": 4}.get(move, 3)
		for i in 40: foe.animate(1.0 / 60, 0 if move == "sleep" else 1 + act, 0.0, 0.8)
		foe.be("broken" if move == "fell" else move)
		for i in int(secs * 60.0) - 3: foe.animate(1.0 / 60, st + act, 0.0, 0.8)
		for i in 3:
			foe.animate(1.0 / 60, st + act, 0.0, 0.8)
			await process_frame
		if foe.mouth: foe.mouth.request_particles_process(0.8)
		hud.lock_at = cam.unproject_position(foe.position + Vector3.UP * foe.heart())
		hud.tick(0.0)
		for c: Node in root.get_children():
			if c is BossFx:
				if c.has_meta("born"): c._process(foe.t - float(c.get_meta("born")) - c.age)
				c.set_process(false))
	for c: Node in root.get_children():
		if c is BossFx: c.free()

## [x, z, yaw, pitch, distance, height of the floor if it is not the ground]
func _land(n: String) -> Array:
	if n == "meadow": return [256.0, 256.0, 0.85, -0.10, 6.0]
	if n == "brink": return _brink()
	if n in ["cliff", "mesa"]: return _foot(n == "mesa")
	if n == "valley":  # from the lip of a river's valley, looking down it
		var v := _river("stream")
		for s in range(20, 120, 4):
			var x: float = v[0] + cos(v[2]) * s
			var z: float = v[1] - sin(v[2]) * s
			if w.height(x, z) > w.height(v[0], v[1]) + 14.0: return [x, z, v[2] + 0.5, -0.24, 7.0]
		return [v[0], v[1], v[2] + PI, -0.12, 6.0]
	if n in ["way", "ring"]: return _circle(n)
	if n == "base" or n.left(4) in ["door", "room"]: return _base(n)
	if n in ["fall", "stream", "lake", "mouth"]: return _river(n)
	if n in ["ash", "shore"]: return _bank(n == "ash")
	var best := []
	var score := -1e9
	for i in 9000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * 16000.0
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * 16000.0
		var c := w.climate(x, z)
		var v: float = {"desert": WorldGen.sandy(c), "gloam": WorldGen.gloaming(c), "snow": smoothstep(-0.4, -0.7, c.x), "autumn": smoothstep(-0.12, -0.25, c.x) * smoothstep(-0.42, -0.3, c.x) * smoothstep(0.1, 0.0, c.y), "fen": WorldGen.fenny(c), "blossom": WorldGen.blooming(c), "steps": WorldGen.blooming(c), "forest": smoothstep(0.2, 0.3, c.y) * smoothstep(0.37, 0.33, c.y)}[n]
		if v < 0.97: continue
		var h := w.height(x, z)
		if h < (0.5 if n == "fen" else 5.0) or h > 9.0 and n == "fen" or absf(w.height(x + 3, z) - h) + absf(w.height(x, z + 3) - h) > 1.6: continue
		for k in 8:  # look across low ground, or fire, at something high
			var yaw := k * PI / 4
			var d := Vector2(-sin(yaw), -cos(yaw))
			var near := w.height(x + d.x * 40, z + d.y * 40)
			var far := w.height(x + d.x * 420, z + d.y * 420)
			var q := clampf(h - near, -4, 9) + clampf(far - h, -20, 90) * 0.3
			if n == "steps":  # from an edge, over the terraces below
				q = clampf(h - near, 0, 12) + clampf(near - w.height(x + d.x * 90, z + d.y * 90), 0, 14) + clampf(w.height(x + d.x * 90, z + d.y * 90) - w.height(x + d.x * 170, z + d.y * 170), 0, 14)
			if n == "blossom":  # gentle steps with trees on them
				if k > 0 or absf(w.height(x + 60, z) - h) + absf(w.height(x, z - 60) - h) > 22.0: break
				q = 0.0
				for e: Dictionary in w.nodes(floori(x / 64), floori(z / 64)) + w.nodes(floori(x / 64), floori(z / 64) - 1):
					var to := Vector2(e.x - x, e.z - z)
					if e.kind == "cherry" and to.y < -14.0 and absf(to.x) < -to.y: q += 1.0
					elif to.length() < 13.0 and e.kind in Foliage.FAR: q -= 5.0
			if q > score:
				score = q
				best = [x, z, yaw, -0.10 if n != "steps" else -0.22, 6.0 if n != "steps" else 9.0]
	return best

func _clear(r: Rect2) -> bool:
	for z in range(floori(r.position.y / 64), floori(r.end.y / 64) + 1):
		for x in range(floori(r.position.x / 64), floori(r.end.x / 64) + 1):
			if w.nodes(x, z).any(func(e: Dictionary) -> bool: return r.has_point(Vector2(e.x, e.z))): return false
	return true

## Three small furnished houses, one of each material, with a keg against the last.
func _base(n: String) -> Array:
	var gx := 0
	var gz := 0
	var flat := 1e9
	for j in range(20, 108):
		for i in range(20, 100):
			var lo := 1e9
			var hi := -1e9
			for k: Vector2i in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(9, 0), Vector2i(0, 3), Vector2i(9, 3), Vector2i(4, 5)]:
				var h := w.height((i + k.x) * 4.0, (j + k.y) * 4.0)
				lo = minf(lo, h); hi = maxf(hi, h)
			var off := w.landmarks(Vector2i.ZERO).any(func(l: Dictionary) -> bool: return Vector2(i * 4.0 + 16 - l.x, j * 4.0 - l.z).length() < l.r + 24)
			if hi - lo < flat and lo > 2.0 and not off and _clear(Rect2(i * 4.0 - 4.0, j * 4.0 - 4.0, 44.0, 20.0)):
				flat = hi - lo; gx = i; gz = j
	var y := ceili(w.height(gx * 4.0 + 16, gz * 4.0 + 4) * 2.0) + 2
	var put := func(t: String, x: int, z: int, e: int, up: int, mat: int, more := {}) -> void:
		var s := {"t": t, "gx": gx + x, "gz": gz + z, "e": e, "y": y + up, "mat": mat, "hp": 1.0}
		s.merge(more)
		view._struct_set(Vector2i.ZERO, Building.key(t, s.gx, s.gz, e, s.y), s)
	for m in 3:
		var x := m * 3
		for i in 2:
			put.call("foundation", x + i, 0, 0, 0, m)
			put.call("wall", x + i, 0, 0, 0, m)
			put.call("roof", x + i, 0, 0, 6, m)
		put.call("doorway", x, 1, 0, 0, m)
		put.call("door", x, 1, 0, 0, mini(m * 2, 2), {"open": m == 1})
		put.call("window", x + 1, 1, 0, 0, m)
		put.call("wall", x, 0, 1, 0, m)
		put.call("wall", x + 2, 0, 1, 0, m)
		put.call("foundation", x, 1, 0, 0, m)
	view._struct_set(Vector2i.ZERO, "d:1", {"t": "keg", "x": gx * 4.0 + 27.2, "h": y * 0.5, "z": gz * 4.0 + 4.6, "yaw": 0.0})
	for m in 3:
		for i in 4:
			var what: Array = [["bed", 0.85, 1.45, 0.0], ["chest", 2.2, 0.60, 0.0], ["furnace", 4.0, 0.95, 0.0], ["workbench", 6.0, 0.65, 0.0]][i]
			view._struct_set(Vector2i.ZERO, "d:%d" % (2 + m * 4 + i), {"t": what[0], "x": (gx + m * 3) * 4.0 + what[1], "h": y * 0.5, "z": gz * 4.0 + what[2], "yaw": what[3]})
	var x := (gx + int(n.right(1)) * 3) * 4.0
	if n.left(4) == "door": return [x + 2.6, gz * 4.0 + 6.4, 0.35, -0.04, 3.4, y * 0.5]
	if n.left(4) == "room": return [x + 4.4, gz * 4.0 + 2.7, 1.25, -0.02, 2.9, y * 0.5]
	return [gx * 4.0 + 16.0, gz * 4.0 + 17.0, 0.12, -0.10, 6.0]

## The foot of a high wall.
func _foot(sand: bool) -> Array:
	var best := []
	var score := 0.0
	for i in 5000:
		var x := 256.0 + (w.rand01(i, 1, 9) - 0.5) * (12000.0 if sand else 2600.0)
		var z := 256.0 + (w.rand01(i, 2, 9) - 0.5) * (12000.0 if sand else 2600.0)
		var c := w.climate(x, z)
		if (WorldGen.sandy(c) > 0.9) != sand or not sand and (absf(c.x) > 0.2 or w.uncut(x, z) > 60.0): continue
		var h := w.uncut(x, z)
		if h < 3.0: continue
		for k in 8:
			var yaw := k * PI / 4
			var d := Vector2(-sin(yaw), -cos(yaw))
			var q := minf(w.uncut(x + d.x * 40, z + d.y * 40) - h, 45.0) - absf(w.uncut(x + d.x * 16, z + d.y * 16) - h) * 3.0
			if q > score:
				score = q
				best = [x, z, yaw + 0.35, 0.10, 6.0]
	return best

## Rivers: a tall fall from below, a bend, a lake shore, where one meets the sea.
func _river(n: String) -> Array:
	var best := []
	var score := -1e9
	for j in range(-14, 15):
		for i in range(-14, 15):
			var p := w.rivers.path(w, Vector2i(i, j))
			for k in range(0, p.size(), Rivers.S):
				var a := Vector2(p[k], p[k + 1])
				var b := Vector2(p[k + 2], p[k + 3])
				var c := w.climate(b.x, b.y)
				if absf(c.x) > 0.3 or a.distance_to(Vector2(256, 256)) > 5000.0: continue
				var d := (b - a).normalized()
				var fall := p[k + 4] - p[k + 5]
				var q := -1e9
				var at := []
				if n == "fall" and p[k + 8] >= 1.0 and p[k + 9] >= 1.0:
					q = fall if fall < 24.0 else 20.0
					q += p[k + 6]
					var e := b + d * (15.0 + fall * 0.5) + Vector2(-d.y, d.x) * (p[k + 7] + 2.5)
					at = [e.x, e.y, atan2(d.x, d.y) + 0.12, 0.12, 6.0]
				elif n == "stream" and d != Vector2.ZERO and fall < 0.8 and p[k + 8] < 0.4:
					q = p[k + 6] - w.rand01(i, j, 5) * 2.0
					var e := b + Vector2(-d.y, d.x) * (p[k + 7] + 2.0)
					at = [e.x, e.y, atan2(d.x, d.y) - 0.35, -0.16, 6.0]
				elif n == "lake" and d == Vector2.ZERO:
					q = p[k + 6] + clampf(w.height(a.x - 300, a.y) - p[k + 4], 0, 60) * 0.4
					at = [a.x + p[k + 6] + 2.0, a.y, PI / 2, -0.14, 6.0]
				elif n == "mouth" and p[k + 5] <= 0.0 and p[k + 4] > 0.0:
					q = p[k + 6]
					var e := a - d * 14.0 + Vector2(-d.y, d.x) * (p[k + 7] + 3.0)
					at = [e.x, e.y, atan2(-d.x, -d.y), -0.18, 6.0]
				if q > score and w.height(at[0], at[1]) > p[k + 5] - 0.2 and w.height(at[0], at[1]) < p[k + 5] + 3.0:
					score = q
					best = at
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

## The nearest stone circle: from its foot to the waystone, or from where it first shows on the skyline.
func _circle(n: String) -> Array:
	var s := _site("stones")
	var lm: Dictionary = w.landmarks(Cfg.region_of(s[0], s[1])).filter(func(l: Dictionary) -> bool: return l.type == "stones")[0]
	if n == "way": return [lm.x + 1.7, lm.z + 2.6, 0.42, 0.10, 2.6]
	var trees := []
	for k in 9: trees += w.nodes(floori(lm.x / 64.0) + k % 3 - 1, floori(lm.z / 64.0) + k / 3 - 1)
	var best := []
	for k in 96:  # a little above it, with nothing in the way
		var yaw := k * TAU / 32
		var far := 38.0 + k / 32 * 9.0
		var to := Vector2(sin(yaw), cos(yaw))
		var h: float = w.height(lm.x + to.x * far, lm.z + to.y * far) - lm.y
		var q := absf(h - 5.0) + absf(wrapf(yaw, -PI, PI)) * 0.8
		for e: Dictionary in trees:
			var d := Vector2(e.x - lm.x, e.z - lm.z)
			if absf(d.cross(to)) < 7.0 and d.dot(to) > 0.0 and d.dot(to) < far + 9.0 and e.kind in ["oak", "maple", "pine", "boulder", "rock", "ore", "shrub"]: q += 3.0
		if best.is_empty() or q < best[5]: best = [lm.x + to.x * far, lm.z + to.y * far, yaw + 0.10, -0.12, 6.0, q]
	return best

## The abbey's nave, and the ground before its tower.
func _inside(n: String) -> Array:
	var lm: Dictionary = w.landmarks(Vector2i.ZERO).filter(func(l: Dictionary) -> bool: return l.type == "abbey")[0]
	return [lm.x + 1.0, lm.z + 7.0, 0.12, 0.16, 5.0] if n == "nave" else [lm.x + 9.0, lm.z + 41.0, 0.30, 0.24, 6.0]

func _site(type: String) -> Array:
	var from := Args.one(Args.parse(), "region", "0,0").split_floats(",")  # the one nearest to there
	for ring in 14:
		for rz in range(-ring, ring + 1):
			for rx in range(-ring, ring + 1):
				if maxi(absi(rx), absi(rz)) != ring: continue
				for lm: Dictionary in w.landmarks(Vector2i(rx + int(from[0]), rz + int(from[1]))):
					if lm.type == type:
						var r: float = lm.r * {"abbey": 1.75, "rampart": 1.5, "mural": 1.15, "vault": 1.25, "stones": 1.25, "court": 1.35, "lair": 1.3}.get(type, 1.3)
						return [lm.x + r * 0.42, lm.z + r * 0.90, 0.42, 0.04, 7.0]
	return []

func _shoot(n: String, p: Array, out: String, stage := Callable()) -> void:
	RenderingServer.render_loop_enabled = false  # no point drawing while it loads
	var calm := 0
	for i in 9000:
		view.update(p[0], p[1], 0.3)
		# work is planned in batches, so one quiet moment does not mean everything is here
		calm = calm + 1 if view.jobs.is_empty() and view.grass_jobs.is_empty() and view.done.is_empty() and Pieces.orders.is_empty() and view.unsettled.is_empty() else 0
		if calm > 5: break
		OS.delay_msec(2)
		await process_frame
	RenderingServer.render_loop_enabled = true
	if Args.parse().has("known"):
		for l: Site in view.sites.values(): l.know(true)
	var y: float = maxf(w.height(p[0], p[1]), -0.5) if p.size() < 6 else p[5]
	var c := w.climate(p[0], p[1])
	if n == "nave": y += 0.3
	who.position = view.to_scene(p[0], y, p[1])
	who.rotation.y = p[2] + PI + 0.35
	who.animate(1.0, Avatar.IDLE, 0.0)
	view.sward.wake.tread("me", who.position, 0.0)
	view.sward.wake.flow(0.0, who.position)
	cam.rotation = Vector3(p[3], p[2], 0)
	cam.position = who.position + Vector3(0, 1.5, 0) + cam.basis.z * p[4] + cam.basis.x * 1.2
	cam.position.y = maxf(cam.position.y, w.height(cam.position.x + view.ox, cam.position.z + view.oz) + 0.8)
	var now := float(Args.one(Args.parse(), "now", "0"))  # --cover picks a moment with that much cloud here
	var want := float(Args.one(Args.parse(), "cover", "0.42"))
	if now == 0.0:
		var best := 9.0
		for i in 4000:
			var e := absf(Weather.at(w, p[0], p[1], 1.0e6 + i * 97.0, c).cover - want)
			if e < best: best = e; now = 1.0e6 + i * 97.0
	for i in 65 if not staged else 1:  # enough for a whole map of the sky
		day.skies(w, who.position, view.ox, view.oz, now + i / 60.0, t, c)
		if i % 16 == 0: await process_frame
	rain.update(who.position + Vector3(0, 2, 0), day.weather, WorldGen.snowiness(c, who.position.y), day.env.fog_light_color, 24)
	day.wet = day.weather.rain * (1.0 - WorldGen.snowiness(c, who.position.y))
	print("weather ", day.weather)
	day.update(t, smoothstep(-0.2, -0.6, c.x), WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c), WorldGen.fenny(c), WorldGen.blooming(c))
	air.update(who.position, [WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c), WorldGen.fenny(c), WorldGen.blooming(c)], WorldGen.snowiness(c, y), t, day.env.fog_light_color)
	for i in (1 if staged else 5) if day.rays == null else int(Args.one(Args.parse(), "settle", "20")): await process_frame
	if day.rays: day.update(t, smoothstep(-0.2, -0.6, c.x), WorldGen.sandy(c), WorldGen.ashen(c), WorldGen.gloaming(c), WorldGen.fenny(c), WorldGen.blooming(c)); print("rays ", day.rays.took)
	if stage.is_valid(): await stage.call()
	for i in 1 if staged else 3: await process_frame
	staged = stage.is_valid()
	if Args.parse().has("probe"):  # any pixel that is not a sane amount of light?
		var probe := Probe.new()
		var made: bool = day.we.compositor == null
		if made: day.we.compositor = Compositor.new()
		var fx: Array[CompositorEffect] = day.we.compositor.compositor_effects.duplicate()
		var more := fx.duplicate()
		more.append(probe)
		day.we.compositor.compositor_effects = more
		var turns := int(Args.one(Args.parse(), "probe", "4"))
		for i in turns:  # look around a little: edges fall differently every time
			cam.rotation.y = p[2] + i * TAU / turns
			who.rotation.y += 0.4
			for k in 2: await process_frame
		for i in 3: await process_frame  # the counts come back a little later
		await RenderingServer.frame_post_draw
		cam.rotation.y = p[2]
		day.we.compositor.compositor_effects = fx
		if made: day.we.compositor = null
		print("probe %s: %d bad pixels in %d frames, brightest %.1f %s" % [n, probe.count, probe.frames, probe.peak, probe.spots])
		for k in 2: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n.replace("/", "-")])
	if day.rays and Args.parse().has("peel"):  # the traced pictures on their own
		for k: String in ["sun_out", "light_out", "mirror"]:
			var im := day.rays.picture(k)
			im.convert(Image.FORMAT_RGBA8)
			im.convert(Image.FORMAT_RGB8)
			im.save_png("%s/%s-%s.png" % [out, n, k])
	print("shot %s at %.0f, %.0f  y %.0f  after %d ms" % [n, p[0], p[1], y, Time.get_ticks_msec()])
