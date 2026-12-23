extends SceneTree
## gd --headless --path . -s tests/unit.gd

var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL  ", what)
	else:
		print("ok    ", what)

func _init() -> void:
	var suit := {"head": "iron_helm", "body": "iron_cuirass", "legs": "iron_greaves", "feet": "hide_boots", "back": "cloak"}
	check(Items.total(suit, "armour") == 50 and Items.total({}, "armour") == 0, "the best armour stops half of a blow")
	check(Items.WORN.all(func(k: String) -> bool: return Items.SLOTS.has(Items.DEF[k].slot) and Items.RECIPES.any(func(r: Dictionary) -> bool: return r.out == k)), "everything that can be worn can be made")
	check(Items.START.is_empty(), "people start with nothing")
	_looks()
	_saves()
	_fights()
	var w := WorldGen.new()
	var w2 := WorldGen.new()
	# grid and point sampling agree, near and very far from the origin
	for o: float in [0.0, -5120.0, 3.0e9]:
		var g := w.height_grid(o, o, 8.0, 65)
		var worst := 0.0
		for i in range(0, 65 * 65, 37):
			worst = maxf(worst, absf(g[i] - w2.height(o + (i % 65) * 8.0, o + (i / 65) * 8.0)))
		check(worst < 0.01, "grid matches point height at %s (worst %.5f)" % [o, worst])
	# neighbouring regions agree along their shared border
	var step := 0.0
	for i in 400:
		step = maxf(step, absf(w.height(512.0 - 0.001, i * 7.0) - w.height(512.0, i * 7.0)))
	check(step < 0.05, "no seam at a region border (%.4f)" % step)
	var land := 0
	var b := {}
	var lo := 1e9
	var hi := -1e9
	for i in 3000:
		var x := (w.rand01(i, 0, 5) - 0.5) * 60000
		var z := (w.rand01(i, 1, 5) - 0.5) * 60000
		var h := w.height(x, z)
		lo = minf(lo, h); hi = maxf(hi, h)
		if h > 0: land += 1; b[w.biome(x, z)] = b.get(w.biome(x, z), 0) + 1
	print("      land %d%%, height %.0f..%.0f, biomes %s" % [land / 30, lo, hi, b])
	check(land > 1500 and b.size() == 7, "mostly land, and every biome occurs")
	check(w.height(256, 256) > 5, "spawn is dry (%.1f)" % w.height(256, 256))
	# fire stays in its basins: no other land dips below its level near one
	var fire := 0
	var spill := 0
	for i in 9000:
		var x := (w.rand01(i, 3, 5) - 0.5) * 60000
		var z := (w.rand01(i, 4, 5) - 0.5) * 60000
		var a := WorldGen.ashen(w.climate(x, z))
		var h := w.height(x, z)
		if w.in_lava(x, h, z): fire += 1
		if a > 0.44 and a < 0.52 and h < Cfg.LAVA: spill += 1
	check(fire > 60 and spill == 0, "%d of 9000 points lie in fire lakes, and none reaches the rim (%d)" % [fire, spill])
	_vaults(w)
	_far(w)
	_building()
	for r: Dictionary in Items.RECIPES:
		if not Items.DEF.has(r.out) or not r.cost.keys().all(func(k: String) -> bool: return Items.DEF.has(k)):
			check(false, "recipe %s uses unknown items" % r.out)
	var t := Time.get_ticks_usec()
	for i in 20: w.height_grid(9000 + i * 64, 0, 2.0, 35)
	print("      chunk heights: %.1f ms" % ((Time.get_ticks_usec() - t) / 20000.0))
	t = Time.get_ticks_usec()
	for i in 20: w.nodes(200 + i, 0)
	print("      chunk nodes: %.1f ms" % ((Time.get_ticks_usec() - t) / 20000.0))
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	quit(1 if fails else 0)

## Plays every vault: walk only through open gates, and solve with what was reachable so far.
func _looks() -> void:
	var fine := true
	for i in 300: fine = fine and Look.ok(Look.random(i))
	check(fine and Look.random(5) == Look.random(5) and Look.random(5) != Look.random(6), "everyone gets a valid look, and keeps it")
	var l := Look.random(1)
	check(not Look.ok(null) and not Look.ok([1, 2]) and not Look.ok(l.slice(1)) and not Look.ok(PackedByteArray([255]) + l.slice(1)), "made-up looks are refused")
	check(Look.at(Look.with(l, "beard", 3), "beard") == 3, "one part can change by itself")
	var there := true
	for n: String in Look.HAIR + Look.BEARD: there = there and (n == "" or ResourceLoader.exists("res://client/people/hair_%s.res" % n))
	check(there and Look.HAIR.size() == Look.HAIR_NAMES.size() and Look.BEARD.size() == Look.BEARD_NAMES.size() and Look.MARK_NAMES.size() == Look.PARTS.marks and Look.HAIR.size() == Look.PARTS.hair, "every choice exists")

func _fights() -> void:
	var srv: Node = load("res://server/region_server.gd").new()
	var tick: float = srv.TICK
	var x := Cfg.SPAWN.x + 20.0
	var z := Cfg.SPAWN.y
	srv.region = Cfg.region_of(x, z)
	var y: float = srv.world.height(x, z)
	var me := {"pid": 7, "peer": 0, "x": x, "y": y, "z": z + 1.8}
	srv.guests[7] = me
	srv._spawn("grub", x, y, z)
	var m: Dictionary = srv.mobs.values()[0]
	var def: Dictionary = Items.MOBS.grub
	var run := func(secs: float, until: int) -> int:
		for i in int(secs / tick):
			srv.frame += 1
			srv._tick_mobs(0.0)
			if m.act == until: return i + 1
		return -1
	check(run.call(2.0, 2) > 0, "a foe within reach winds up")
	check(srv._lands(m, def, me), "its blow lands on someone who stands still")
	var aside := me.duplicate(); aside.x += 1.8; aside.z -= 1.2
	var back := me.duplicate(); back.z += 1.4
	check(not srv._lands(m, def, aside) and not srv._lands(m, def, back), "stepping aside or back avoids it")
	srv._hit_mob(me, {"id": m.id, "dmg": 28, "tool": ""})
	check(m.act == 3 and run.call(1.0, 0) > 0, "a solid hit breaks the wind-up, for a moment")
	run.call(2.0, 2)
	srv._hit_mob(me, {"id": m.id, "dmg": 12, "tool": ""})
	check(m.act == 2, "but not twice in a row")
	srv._hit_mob(me, {"id": m.id, "dmg": 28, "tool": ""})
	check(srv.mobs.is_empty(), "and it falls")
	me.z += 9.0
	for i in 4: srv._spawn("grub", x, y, z)
	run.call(6.0, 99)
	var least := 99.0
	for a: Dictionary in srv.mobs.values():
		for b: Dictionary in srv.mobs.values():
			if a.id < b.id: least = minf(least, Vector2(a.x - b.x, a.z - b.z).length())
	check(least > 0.7, "a pack spreads around its prey (%.1f m apart)" % least)
	srv.free()

func _saves() -> void:
	var d := OS.get_cache_dir().path_join("ogame-unit-%d" % randi())
	var f := d + "/a.dat"
	Store.save(f, {"n": 1})
	Store.save(f, {"n": 2})
	check(Store.load_file(f) == {"n": 2}, "a save reads back")
	var bytes := FileAccess.get_file_as_bytes(f)
	var cut := FileAccess.open(f, FileAccess.WRITE)
	cut.store_buffer(bytes.slice(0, bytes.size() - 6))
	cut.close()
	check(Store.load_file(f) == {"n": 1}, "a damaged save falls back to the one before")
	check(Array(DirAccess.get_files_at(d)).any(func(n: String) -> bool: return "damaged" in n), "and is kept, not overwritten")
	for n: String in DirAccess.get_files_at(d): DirAccess.remove_absolute(d.path_join(n))
	DirAccess.remove_absolute(d)

func _vaults(w: WorldGen) -> void:
	var types := {}
	var seen := 0
	var bad := 0
	for rx in range(-14, 14):
		for rz in range(-14, 14):
			for lm: Dictionary in w.landmarks(Vector2i(rx, rz)):
				types[lm.type] = types.get(lm.type, 0) + 1
				if Cfg.outside(Vector2i(rx, rz), lm.x - lm.r - 30, lm.z - lm.r - 30) > 0 or Cfg.outside(Vector2i(rx, rz), lm.x + lm.r + 30, lm.z + lm.r + 30) > 0:
					bad += 1
				var d := LandmarkGen.build(lm)
				var st := LandmarkGen.init_state(d)
				if lm.type in ["stones", "abbey", "mural"]:
					bad += 0 if _solve(d, st, 0) else 1
				if lm.type != "vault":
					continue
				seen += 1
				var p: Dictionary = d.plan
				for g in p.gates.size():
					var reach := _reach(p, st)
					if not reach.has(p.puzzle_rooms[g]) or not reach.has(p.clue_rooms[g]) or reach.has(p.vault) or not _solve(d, st, g):
						bad += 1
				if not _reach(p, st).has(p.vault) or _reach(p, st).size() != p.n * p.n:
					bad += 1
	print("      landmarks ", types)
	check(bad == 0 and seen > 50, "%d vaults solvable in order, none skippable, all inside one region (%d bad)" % [seen, bad])

func _reach(p: Dictionary, st: Dictionary) -> Dictionary:
	var shut := {}
	for g in p.gates.size():
		if not st.puz[g].done:
			shut[LandmarkGen.edge_key(p.gates[g][0], p.gates[g][1])] = true
	var seen := {p.entrance: true}
	var todo := [p.entrance]
	while todo:
		var c: Vector2i = todo.pop_back()
		for v in LandmarkGen.DIRS:
			var k := LandmarkGen.edge_key(c, c + v)
			if p.edges.has(k) and not shut.has(k) and not seen.has(c + v):
				seen[c + v] = true
				todo.append(c + v)
	return seen

func _solve(d: Dictionary, st: Dictionary, g: int) -> bool:
	var es: Array = d.elems.filter(func(e: Dictionary) -> bool: return e.puz == g)
	var pz: Dictionary = d.puzzles[g]
	if st.puz[g].done or not LandmarkGen.reachable(st, es[0]):
		return false
	match pz.type:
		"seq":
			LandmarkGen.press(d, st, es[pz.answer[1]])  # a wrong start must not lock it
			for k: int in pz.answer: LandmarkGen.press(d, st, es[k])
		"lights":
			for combo in 512:
				var bits: int = pz.start
				for i in 9:
					if combo >> i & 1: bits = LandmarkGen.press_lights(bits, i)
				if bits == 0x1FF:
					for i in 9:
						if combo >> i & 1: LandmarkGen.press(d, st, es[i])
					break
		"statues":
			for i in 3:
				while st.puz[g].s[i] != pz.answer[i]: LandmarkGen.press(d, st, es[i])
	return st.puz[g].done

func _far(w: WorldGen) -> void:
	# a trillion metres out the ground is still smooth and still generated
	var o := 1.0e12
	var jump := 0.0
	for i in 200:
		jump = maxf(jump, absf(w.height(o + i * 0.5, o) - w.height(o + i * 0.5 + 0.5, o)))
	check(jump < 4.0, "terrain is intact 1,000,000,000 km out (max step %.2f)" % jump)

func _building() -> void:
	var all := {}
	var put := func(t: String, gx: int, gz: int, e: int, y: int) -> bool:
		var p := {"t": t, "gx": gx, "gz": gz, "e": e, "y": y}
		if not Building.supported(all, p, 10.0): return false
		all[Building.key(t, gx, gz, e, y)] = p
		return true
	check(not put.call("wall", 5, 5, 0, 20), "a wall needs a foundation")
	check(put.call("foundation", 5, 5, 0, 21) and put.call("wall", 5, 5, 0, 21), "foundation then wall")
	check(put.call("floor", 5, 5, 0, 27) and put.call("roof", 5, 6, 0, 27), "floor on walls, one cell of overhang")
	check(not put.call("floor", 5, 7, 0, 27), "no second cell of overhang")
