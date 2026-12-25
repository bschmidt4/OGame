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
	_rivers()
	_walls()
	_looks()
	_trees()
	_wake()
	_saves()
	_fights()
	var w := WorldGen.new()
	_grass(w)
	var w2 := WorldGen.new()
	# grid and point sampling agree, near and very far from the origin
	for o: float in [0.0, -5120.0, 3.0e9]:
		var g := w.height_grid(o, o, 4.0, 65)
		var worst := 0.0
		for i in range(0, 65 * 65, 37):
			worst = maxf(worst, absf(g[i] - w2.height(o + (i % 65) * 4.0, o + (i / 65) * 4.0)))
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
		var h := w.uncut(x, z)  # rivers have their own test, and are slow to trace one at a time
		lo = minf(lo, h); hi = maxf(hi, h)
		if h > 0:
			land += 1
			var k := WorldGen.biome_from(w.climate(x, z), h)
			b[k] = b.get(k, 0) + 1
	print("      land %d%%, height %.0f..%.0f, biomes %s" % [land / 30, lo, hi, b])
	check(land > 1500 and b.size() == 9, "mostly land, and every biome occurs")
	check(w.height(256, 256) > 5, "spawn is dry (%.1f)" % w.height(256, 256))
	# fire stays in its basins: no other land dips below its level near one
	var fire := 0
	var spill := 0
	for i in 9000:
		var x := (w.rand01(i, 3, 5) - 0.5) * 60000
		var z := (w.rand01(i, 4, 5) - 0.5) * 60000
		var a := WorldGen.ashen(w.climate(x, z))
		if a < 0.4: continue
		var h := w.height(x, z)
		if w.in_lava(x, h, z): fire += 1
		if a > 0.44 and a < 0.52 and h < Cfg.LAVA: spill += 1
	check(fire > 60 and spill == 0, "%d of 9000 points lie in fire lakes, and none reaches the rim (%d)" % [fire, spill])
	_weather(w)
	_wilds(w)
	_foes(w)
	_tears(w)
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
func _weather(w: WorldGen) -> void:
	var other := WorldGen.new()
	var same := true
	var jump := 0.0
	var wet := 0
	for i in 1500:
		var x := (w.rand01(i, 1, 9) - 0.5) * 40000.0
		var z := (w.rand01(i, 2, 9) - 0.5) * 40000.0
		var t := 1.79e9 + w.rand01(i, 3, 9) * 1e6
		var a := Weather.at(w, x, z, t)
		same = same and a == Weather.at(other, x, z, t)
		jump = maxf(jump, absf(Weather.sky(w, x, z, t + 1.0, Vector2.ZERO) - Weather.sky(w, x, z, t, Vector2.ZERO)))
		wet += int(a.rain > 0.2)
	check(same, "every server and player works out the same weather")
	check(jump < 0.02, "and it changes smoothly: at most %.4f in a second" % jump)
	check(wet > 75 and wet < 375, "it rains about %d%% of the time" % (wet / 15))
	var house := {Building.key("floor", 2, 3, 0, 10): {"t": "floor", "gx": 2, "gz": 3, "e": 0, "y": 10}}
	check(Building.roofed(house, 9.0, 3.0, 14.0) and not Building.roofed(house, 9.0, 6.0, 14.0) and not Building.roofed(house, 13.0, 3.0, 14.0), "a roof covers what is under it and nothing else")

## What a server makes of someone in a great fight. No network here either.
func _foes(w: WorldGen) -> void:
	var rs: Node = load("res://server/region_server.gd").new()
	rs.world = w
	var made := func(pid: int, x: float) -> Dictionary: return {"pid": pid, "epoch": 1, "name": "P%d" % pid, "x": x, "y": 10.0, "z": 100.0, "hp": 100.0, "max_hp": 100.0, "hunger": 80.0, "stam": 100.0, "warm": 1e12, "inv": {"sun_blade": 1}, "gear": {}, "wear": {}, "held": "sun_blade", "ways": [], "seen": [], "bed": null, "dead": false, "leaving": false, "dirty": false, "lone": 0.0, "blow": 0.0, "swing": -9999, "safe": 0, "rolled": 0, "allow": 20.0}
	var p: Dictionary = made.call(7, 100.0)
	var q: Dictionary = made.call(8, 102.0)
	rs.players[7] = p
	rs.players[8] = q
	check(rs._hurt(p, 10.0, "a test", true) and p.hp == 90.0, "a blow lands")
	rs._do(p, 1, "roll", [])
	check(not rs._hurt(p, 10.0, "a test", true) and p.hp == 90.0, "but not in the middle of a roll")
	check(rs._hurt(p, 5.0, "hunger") and p.hp == 85.0, "though nobody rolls out of hunger")
	var safe: int = p.safe
	rs._do(p, 2, "roll", [])
	check(p.safe == safe, "a roll has to end before the next")
	var free := 0
	for i in 40:  # a client that never tires
		p.rolled -= 620
		p.safe = 0
		rs._do(p, 3 + i, "roll", [])
		free += int(p.safe > 0)
	check(free >= 15 and free <= 25, "nobody rolls for ever: %d of 40 in a row were granted" % free)
	p.safe = 0
	p.swing = -9999
	rs._do(p, 90, "hit", ["mob", 0, 0, "1", 9])
	check(p.swing == -9999, "an unknown kind of swing is refused")
	# the keeper falls to two of them, and both have the spoils
	rs._spawn("warden", 100.0, 10.0, 98.0)
	var m: Dictionary = rs.mobs.values()[0]
	var mind: BossMind = m.mind
	check(not rs._hit_boss({"pid": 7, "x": 100.0, "y": 10.0, "z": 100.0, "name": "P7"}, {"dmg": 50.0, "shock": 5.0, "tool": ""}, m).get("ok", false), "asleep it cannot be stolen upon")
	mind.state = BossMind.FREE
	mind.phase = 2
	mind.fought = {7: 0.0, 8: 0.0}
	check(not rs._hit_boss({"pid": 9, "x": 100.0, "y": 10.0, "z": 100.0, "name": "P9"}, {"dmg": 50.0, "shock": 5.0, "tool": ""}, m).get("ok", false), "nor struck by someone outside the arena")
	check(not rs._hit_boss({"pid": 7, "x": 130.0, "y": 10.0, "z": 100.0, "name": "P7"}, {"dmg": 50.0, "shock": 5.0, "tool": ""}, m).get("ok", false), "nor from afar")
	mind.hp = 10.0
	rs._hit_boss({"pid": 7, "x": 100.0, "y": 10.0, "z": 100.0, "name": "P7"}, {"dmg": 50.0, "shock": 5.0, "tool": ""}, m)
	check(rs.mobs.is_empty() and p.inv.get("sunstone", 0) == Items.MOBS.warden.drop.sunstone and q.inv.get("sunstone", 0) == p.inv.sunstone, "everyone who stood against it shares the spoils")
	# an ember near where you fall is where you wake
	p["ember"] = [120.0, 11.0, 120.0]
	rs._hurt(p, 1e4, "a test")
	rs._do(p, 91, "respawn", [])
	check(not p.dead and Vector2(p.x - 120.0, p.z - 120.0).length() < 1.0, "you wake by the ember near where you fell")
	rs.free()

## The fens and the terraces, and what the fens do to people. The server's own code runs here without a network.
func _wilds(w: WorldGen) -> void:
	var pools := 0
	var bog := 0
	var deep := 0.0
	var flat := 0
	var steps := 0
	var fen := []
	var kinds := {}
	for i in 40000:
		var x := (w.rand01(i, 5, 9) - 0.5) * 30000.0
		var z := (w.rand01(i, 6, 9) - 0.5) * 30000.0
		var c := w.climate(x, z)
		if WorldGen.fenny(c) > 0.98:
			var h := w.uncut(x, z)
			if h > 8.0: continue
			bog += 1
			pools += int(h < 0.0)
			deep = minf(deep, h)
			if fen.size() < 40: fen.append([x, z])
		elif WorldGen.blooming(c) > 0.98 and steps < 600:
			steps += 1
			flat += int(absf(w.uncut(x + 2.0, z) - w.uncut(x, z)) + absf(w.uncut(x, z + 2.0) - w.uncut(x, z)) < 0.7)
	check(bog > 100 and pools > bog * 0.2 and pools < bog * 0.7 and deep > -4.0, "%d%% of the fens is under water, never deeper than %.1f m" % [100 * pools / maxi(bog, 1), -deep])
	check(steps > 100 and flat > steps * 0.5, "%d%% of the terraces is level enough to build on" % (100 * flat / maxi(steps, 1)))
	for f: Array in fen:
		for n: Dictionary in w.nodes(floori(f[0] / 64), floori(f[1] / 64)): kinds[n.kind] = kinds.get(n.kind, 0) + 1
	check(kinds.get("cypress", 0) > 200 and kinds.get("bitterroot", 0) > 10, "cypress and bitterroot grow in them: %s" % [kinds])
	var odd := {}
	for i in 1500:
		for n: Dictionary in w.nodes(int((w.rand01(i, 7, 9) - 0.5) * 500), int((w.rand01(i, 8, 9) - 0.5) * 500)):
			if not Items.NODES.has(n.kind): odd[n.kind] = true
	for k: String in Items.NODES:
		for d: String in Items.NODES[k].drop:
			if not Items.DEF.has(d): odd[d] = true
	for k: String in Items.MOBS:
		for d: String in Items.MOBS[k].drop:
			if not Items.DEF.has(d): odd[d] = true
	check(odd.is_empty(), "everything that grows can be harvested for something known %s" % [odd.keys()])

	var rs: Node = load("res://server/region_server.gd").new()
	var at: Array = []
	for f: Array in fen:  # dry ground with open water within a throw
		for k in 60:
			var x: float = f[0] + (w.rand01(k, 1, 3) - 0.5) * 120.0
			var z: float = f[1] + (w.rand01(k, 2, 3) - 0.5) * 120.0
			if not at and w.height(x, z) > 0.3 and w.height(x, z) < 3.0 and w.height(x, z + 8.0) < -0.7 and w.rivers.at(w, x, z + 8.0)[0] > 40.0: at = [x, z]
	check(at.size() == 2, "dry ground beside a pool")
	rs.region = Cfg.region_of(at[0], at[1])
	var p := {"pid": 7, "epoch": 1, "name": "Wren", "x": at[0], "y": w.height(at[0], at[1]), "z": at[1], "hp": 100.0, "max_hp": 100.0, "hunger": 80.0, "stam": 100.0, "warm": 1e12, "inv": {"tonic": 1, "rod": 1}, "gear": {}, "wear": {}, "held": "rod", "ways": [], "seen": [], "bed": null, "dead": false, "leaving": false, "dirty": false, "lone": 0.0, "blow": 0.0, "swing": -1000}
	rs.players[7] = p
	rs._spawn("mirejaw", at[0], p.y, at[1] + 1.5)
	var m: Dictionary = rs.mobs.values()[0]
	m.foe = 7
	rs._strike(m, Items.MOBS.mirejaw)
	check(p.hp < 90.0 and p.venom > 0.0 and p.blow > 0.0, "a mirejaw's bite poisons, and holds its victim in the fight")
	var hp: float = p.hp
	rs.frame = 30 - p.pid
	rs._tick_player(p, Time.get_unix_time_from_system())
	check(p.hp == hp - 3.0 and p.venom < Items.MOBS.mirejaw.venom, "poison eats at the health and stops it mending")
	rs._do(p, 1, "eat", ["tonic"])
	rs._strike(m, Items.MOBS.mirejaw)
	check(p.venom == 0.0 and not p.inv.has("tonic"), "a tonic cures it, and keeps the next bite from taking")
	p.lone = Time.get_unix_time_from_system() + 20.0
	check(rs._pick_foe(m, Items.MOBS.mirejaw).get("pid", 0) == 7, "vanishing from a fight leaves a body that creatures still go for")
	p.lone = 0.0
	check(rs._pick_foe(m, Items.MOBS.mirejaw).is_empty(), "but nobody is hunted who isn't there")
	rs.mobs.clear()
	p.swing = -1000
	rs._do(p, 2, "fish", [0.0])
	check(p.has("line"), "a line can be thrown into a pool")
	p.swing = -1000
	rs._do(p, 3, "fish", [0.0])
	check(not p.has("line") and not p.inv.has("fish"), "pulled in too soon it comes up empty")
	p.swing = -1000
	rs._do(p, 4, "fish", [0.0])
	rs._tick_line(p, p.line.at + 0.01)
	p.swing = -1000
	rs._do(p, 5, "fish", [0.0])
	check(p.inv.get("fish", 0) > 0 and p.wear.get("rod", 0) == 1, "pulled in on the bite it brings a fish")
	p.swing = -1000
	rs._do(p, 6, "fish", [0.0])
	rs._tick_line(p, p.line.at + 0.01)
	var had: int = p.inv.fish
	rs._tick_line(p, p.line.at + 9.0)
	check(not p.has("line") and p.inv.fish == had, "too late and it is gone")
	p.swing = -1000
	rs._do(p, 7, "fish", [0.0])
	p.x += 3.0
	rs._tick_line(p, 0.0)
	check(not p.has("line"), "walking off pulls the line in")
	p.x -= 3.0
	p.swing = -1000
	rs._do(p, 8, "fish", [NAN])
	check(not p.has("line"), "nonsense is refused")
	# creatures of the fen keep to it, afloat
	rs._spawn("mirejaw", at[0], -0.36, at[1] + 8.0)
	m = rs.mobs.values()[0]
	var low := 1e9
	for i in 600:
		rs.frame += 1
		if i % 40 == 0: m.wait = 0.0
		rs._tick_mobs(0.0)
		low = minf(low, m.y)
	check(low > -0.5, "it swims at the surface instead of walking the bottom: %.2f" % low)
	rs.free()

func _rivers() -> void:
	var w := WorldGen.new()
	var falls := 0
	var rivers := 0
	var lakes := 0
	var tallest := 0.0
	var uphill := 0
	var broken := 0
	var wet := 0
	var dry_bed := 0
	var spill := 0
	var metres := 0.0
	var t := Time.get_ticks_usec()
	for j in range(-9, 10):
		for i in range(-9, 10):
			var v := Vector2i(i, j)
			var p := w.rivers.path(w, v)
			if p.is_empty(): continue
			rivers += 1
			var last := INF
			for k in range(0, p.size(), Rivers.S):
				if p[k] == p[k + 2] and p[k + 1] == p[k + 3]:
					lakes += 1 if k == 0 else 0
					continue
				if p[k + 4] > last + 0.001 or p[k + 5] > p[k + 4] + 0.001: uphill += 1
				last = p[k + 5]
				metres += Vector2(p[k + 2] - p[k], p[k + 3] - p[k + 1]).length()
				if p[k + 8] >= 1.0 and p[k + 9] >= 1.0:
					falls += 1
					tallest = maxf(tallest, p[k + 4] - p[k + 5])
				elif (k / Rivers.S) % 5 == 2 and p[k + 5] > 0.5:  # a cut across the river
					var a := Vector2(p[k], p[k + 1]).lerp(Vector2(p[k + 2], p[k + 3]), 0.5)
					var side := Vector2(p[k + 1] - p[k + 3], p[k + 2] - p[k]).normalized()
					wet += 1
					if w.height(a.x, a.y) > w.water(a.x, a.y) - 0.25: dry_bed += 1
					for s: float in [-1.0, 1.0]:
						var b := a + side * s * (p[k + 6] + 3.0)
						var r := w.rivers.at(w, b.x, b.y)
						if r[0] > 1.0 and w.height(b.x, b.y) < r[1]: spill += 1
			# what leaves one basin arrives in the next
			var to := w.rivers.flow(w, v)
			if to != v and last > 0.0:
				var q := w.rivers.path(w, to)
				if q.is_empty() or absf(q[4] - last) > 0.01: broken += 1
	print("      %d rivers, %.0f km, %d lakes, %d falls up to %.0f m, traced and cut in %d ms" % [rivers, metres / 1000.0, lakes, falls, tallest, (Time.get_ticks_usec() - t) / 1000])
	check(rivers > 40 and lakes > 5 and falls > 10, "the land has rivers, lakes and falls")
	check(uphill == 0 and broken == 0, "water never climbs, and every river goes on where the last one ends (%d, %d)" % [uphill, broken])
	check(dry_bed == 0 and spill == 0, "it lies in its bed and under its banks (%d and %d of %d cuts)" % [dry_bed, spill, wet])
	var w2 := WorldGen.new()
	var same := true
	for i in 60:  # asked in another order, by someone who knows nothing yet
		var x := 3000.0 - i * 97.0
		same = same and w2.height(x, x * 0.4) == w.height(x, x * 0.4)
	check(same, "every server works out the same rivers")
	var off := 0
	for j in 24:
		for i in 24:
			for n: Dictionary in w.nodes(i - 12, j - 12):
				if n.kind not in ["rock", "boulder"] and w.rivers.at(w, n.x, n.z)[0] < 1.9: off += 1
			for lm: Dictionary in w.landmarks(Vector2i(i - 12, j - 12)):
				if w.rivers.at(w, lm.x, lm.z)[0] < lm.r + 20.0: off += 1
	check(off == 0, "no trees in the water, and no landmark flooded (%d)" % off)

func _walls() -> void:
	var w := WorldGen.new()
	for far: int in [0, 750000000]:  # the same three billion metres out
		var o := far * 4.0
		var all := {}
		var put := func(t: String, gx: int, gz: int, e: int, y: int, more := {}) -> String:
			var s := {"t": t, "gx": gx + far, "gz": gz, "e": e, "y": y, "hp": 1.0}
			s.merge(more)
			all[Building.key(t, gx + far, gz, e, y)] = s
			return Building.key(t, gx + far, gz, e, y)
		put.call("foundation", 0, 0, 0, 20)
		put.call("wall", 1, 0, 1, 20)
		put.call("doorway", 0, 0, 0, 20)
		put.call("window", 0, 1, 0, 20)
		put.call("floor", 0, 0, 0, 26)
		var see := func(ax: float, ay: float, az: float, bx: float, by: float, bz: float, body := false) -> bool:
			return not Building.blocked(all, o + ax, ay, az, o + bx, by, bz, "", body)
		check(not see.call(2.0, 11.5, 2.0, 6.0, 11.5, 2.0) and see.call(2.0, 14.0, 2.0, 6.0, 14.0, 2.0), "a wall blocks the view, and not above itself")
		check(see.call(2.0, 11.0, -2.0, 2.0, 11.0, 2.0) and not see.call(3.5, 11.0, -2.0, 3.5, 11.0, 2.0), "a doorway is open in the middle only")
		check(see.call(2.0, 11.6, 6.0, 2.0, 11.6, 2.0) and not see.call(2.0, 10.5, 6.0, 2.0, 10.5, 2.0), "a window lets a look through, not a leg")
		check(not see.call(2.0, 14.0, 2.0, 2.0, 11.0, 2.0) and see.call(2.0, 14.0, 2.0, 2.0, 11.0, 2.0, true), "a floor hides what is under it")
		var door: String = put.call("door", 0, 0, 0, 20, {"open": false})
		check(not see.call(2.0, 11.0, -2.0, 2.0, 11.0, 2.0) and not see.call(2.0, 11.0, -0.2, 2.0, 11.0, 0.2, true), "a shut door closes it")
		check(Building.reaches(all, o + 2.0, 11.5, -1.5, door), "and can itself be reached")
		all[door].open = true
		check(see.call(2.0, 11.0, -0.2, 2.0, 11.0, 0.2, true), "an open one lets people by")
		check(Building.filled(all, o + 2.0, 8.5, 2.0) and not Building.filled(all, o + 2.0, 10.0, 2.0), "a raised floor can't be walked into from below")
	# no step, long or short, from any side gets someone into a closed room, nor keeps them from walking round it
	var cage: Node = load("res://server/region_server.gd").new()
	for t: Array in [["foundation", 90, 90, 0], ["wall", 90, 90, 0], ["wall", 90, 90, 1], ["wall", 91, 90, 1], ["wall", 90, 91, 0]]:
		cage.structs[Building.key(t[0], t[1], t[2], t[3], 20)] = {"t": t[0], "gx": t[1], "gz": t[2], "e": t[3], "y": 20, "hp": 1.0}
	var got_in := 0
	var kept_out := 0
	for i in 4000:
		var a := TAU * i / 4000.0 * 7.0
		var r := 2.4 / maxf(absf(cos(a)), absf(sin(a)))
		var p := {"x": 362.0 + cos(a) * r, "y": 10.0 + (i % 5) * 0.45, "z": 362.0 + sin(a) * r}
		if not cage._walled(p, 362.0 + (w.rand01(i, 1, 3) - 0.5) * 3.8, 10.0, 362.0 + (w.rand01(i, 2, 3) - 0.5) * 3.8): got_in += 1
		var b := a + 0.35  # on round the corner, a couple of metres at once
		var r2 := 2.4 / maxf(absf(cos(b)), absf(sin(b)))
		if cage._walled(p, 362.0 + cos(b) * r2, 10.0, 362.0 + sin(b) * r2): kept_out += 1
	check(got_in == 0 and kept_out == 0, "4000 ways into a closed room, none works, and a late report on the way round it is fine (%d, %d)" % [got_in, kept_out])
	cage.free()
	# wear is one sum per kind, however the tools are dealt out
	var bag := {"axe": 2}
	var worn := {"axe": 50}
	Items.wear_in(bag, worn, {"axe": 50})
	check(bag == {"axe": 1} and worn == {"axe": 20}, "two half-worn axes make one good one, not two new ones")
	# a wolf outside a house, and someone in it
	var rs: Node = load("res://server/region_server.gd").new()
	var g := Vector2(85, 91)
	var ground := rs.world.height(g.x * 4 + 2, g.y * 4 + 2) as float
	var y := ceili(ground * 2.0) + 1
	rs.guests[7] = {"peer": 0, "x": g.x * 4 + 2.0, "y": y * 0.5, "z": g.y * 4 + 2.0}
	var chase := func() -> float:  # how close it gets to the middle
		rs.mobs.clear()
		rs._spawn("wolf", g.x * 4 + 2.0, rs.world.height(g.x * 4 + 2.0, g.y * 4 - 7.0), g.y * 4 - 7.0)
		var near := INF
		for i in 80:
			rs.frame += 1
			rs._tick_mobs(0.0)
			var m: Dictionary = rs.mobs.values()[0]
			near = minf(near, Vector2(m.x - g.x * 4 - 2.0, m.z - g.y * 4 - 2.0).length())
		return near
	var free: float = chase.call()
	rs.structs[Building.key("foundation", int(g.x), int(g.y), 0, y)] = {"t": "foundation", "gx": int(g.x), "gz": int(g.y), "e": 0, "y": y, "hp": 1.0}
	var kept: float = chase.call()
	check(free < 2.3 and kept > 2.3, "a wolf reaches someone in the open (%.1f m), and stays outside a house (%.1f m)" % [free, kept])
	rs.free()
	var s := {"t": "wall", "hp": 180.0}
	var hits := func(k: String) -> int:
		var n := Items.siege(s, Items.DEF[k].get("chop", 1), Items.DEF[k].get("mine", 1), Items.DEF[k].dmg)
		return ceili(Items.full_hp(s) / n) if n > 0.0 else -1
	check(hits.call("axe") == 240 and hits.call("iron_axe") == 120 and hits.call("ancient_blade") == -1, "wood takes 240 blows of a stone axe, and no sword gets through")
	s["mat"] = 1
	check(hits.call("pick") == 2160 and hits.call("iron_pick") == 720 and hits.call("iron_axe") == -1, "stone takes 720 of an iron pick")
	s["mat"] = 2
	check(hits.call("iron_pick") == -1 and ceili(Items.full_hp(s) / Items.BLAST) == 5, "iron takes five kegs and nothing else")
	s.hp = Items.full_hp(s) * 0.5
	check(Items.mend_cost(s) == {"iron": 1} and Items.next_tier({"t": "door"}) == 2 and Items.next_tier({"t": "chest"}) == -1, "mending costs half of what was lost")

func _looks() -> void:
	var fine := true
	for i in 300: fine = fine and Look.ok(Look.random(i))
	check(fine and Look.random(5) == Look.random(5) and Look.random(5) != Look.random(6), "everyone gets a valid look, and keeps it")
	var l := Look.random(1)
	check(not Look.ok(null) and not Look.ok([1, 2]) and not Look.ok(l.slice(1)) and not Look.ok(PackedByteArray([255]) + l.slice(1)), "made-up looks are refused")
	check(Look.at(Look.with(l, "beard", 3), "beard") == 3, "one part can change by itself")
	var there := true
	for n: String in Look.HAIR + Look.BEARD: there = there and (n == "" or ["a", "b"].all(func(b: String) -> bool: return ResourceLoader.exists("res://client/people/hair_%s_%s.res" % [n, b])))
	check(there and Look.HAIR.size() == Look.HAIR_NAMES.size() and Look.BEARD.size() == Look.BEARD_NAMES.size() and Look.MARK_NAMES.size() == Look.PARTS.marks and Look.HAIR.size() == Look.PARTS.hair, "every choice exists")

## The turn to go of every twig in a tree's mesh (leaf.gdshader), as it is stored.
func _twigs(m: Mesh, below: float) -> Dictionary:
	var out := {}
	for s in m.get_surface_count():
		if not m.surface_get_format(s) & Mesh.ARRAY_FORMAT_CUSTOM0: continue
		var a: PackedByteArray = m.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
		for i in range(6, a.size(), 8):
			if a.decode_half(i) < below: out[a.decode_u16(i)] = true
	return out

func _wake() -> void:
	var k := Wake.new()
	var full := true
	for i in 1200:  # sprinting in circles, with a foe behind
		var a := i / 60.0
		k.tread("me", Vector3(cos(a), 0, sin(a)) * 8.0, 1.0 / 60)
		k.tread("m1", Vector3(cos(a - 0.4), 0, sin(a - 0.4)) * 8.0, 1.0 / 60)
		k.flow(1.0 / 60, Vector3(8, 0, 0))
		full = full and k.tex.get_image().get_pixel(0, 0).a <= Wake.WIDE
	check(full and k.paths.me.at.size() > 5 and k.paths.me.at.size() < 80, "a path in the grass stays as long as it should: %d places" % k.paths.me.at.size())
	var was: Vector3 = k.paths.me.at[3][0]
	k.slide(Vector3(1024, 0, 0))
	check(k.paths.me.at[3][0].is_equal_approx(was + Vector3(1024, 0, 0)), "and moves with the origin")
	for i in 300: k.flow(1.0 / 60, Vector3.ZERO)
	check(k.paths.is_empty(), "and the grass stands up again when they have gone")

func _trees() -> void:
	var lighter := true
	var unseen := true
	for kind: String in Foliage.TREES:
		for v: int in Foliage.VARIANTS.get(kind, 1):
			var last := 1 << 30
			var near := Foliage.model("%s#%d" % [kind, v])
			for l in Foliage.STEPS.size() + 1:
				var m := Foliage.model("%s#%d" % [kind, v], l)
				var n := 0
				for s in m.get_surface_count(): n += m.surface_get_array_index_len(s) / 3
				lighter = lighter and n > 0 and n <= last
				last = n
				if l == 0 or not Foliage.TREES[kind]: continue
				var still := Foliage.shown(Foliage.STEPS[l - 1] - Foliage.LATE + 0.5) * 1.099  # the shader still shows these as the mesh changes
				unseen = unseen and _twigs(near, still).size() == _twigs(m, still).size()
	check(lighter, "every tree has five meshes, lighter with distance (else run tools/trees.gd)")
	check(unseen, "no tree loses a twig that shows as its mesh changes")

func _fights() -> void:
	var srv: Node = load("res://server/region_server.gd").new()
	var tick: float = srv.TICK
	var x := Cfg.SPAWN.x + 20.0
	var z := Cfg.SPAWN.y
	srv.region = Cfg.region_of(x, z)
	var y: float = srv.world.height(x, z)
	var me := {"pid": 7, "peer": 0, "x": x, "y": y, "z": z + 1.8}
	srv.guests[7] = me
	srv._spawn("skeleton", x, y, z)
	var m: Dictionary = srv.mobs.values()[0]
	var def: Dictionary = Items.MOBS.skeleton
	m.yaw = 0.0  # it appears facing anywhere; here, always towards us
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
	for i in 4: srv._spawn("skeleton", x, y, z)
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
	# a character from the time of the towers, one of which stood where there is now nothing to find
	var w := WorldGen.new()
	var bare := Vector2i.ZERO
	while w.way_slot(bare) < 4 and not w.circle(bare, w.way_slot(bare)).is_empty(): bare.x += 1
	var old := {"hp": 71.0, "inv": {"core": 2, "glider": 1}, "towers": [[0, 0], [bare.x, bare.y]], "seen": [[0, 0], [1, 0]], "bed": [1.0, 2.0, 3.0]}
	Store.save(f, {"state": old})
	var back: Dictionary = Store.load_file(f).state
	Store.renew(back, w)
	check(back.ways == [[0, 0, 2]] and not back.has("towers") and back.hp == 71.0 and back.inv == {"core": 2} and back.bed == old.bed, "a character saved with towers and a glider keeps its journeys, as waystones, and all else that still exists")
	check([-1, -1] in back.seen and [1, 1] in back.seen and back.seen.count([1, 0]) == 1, "and the land its towers had shown")
	var again := back.duplicate(true)
	Store.renew(again, w)
	check(again == back, "and is not changed a second time")
	for n: String in DirAccess.get_files_at(d): DirAccess.remove_absolute(d.path_join(n))
	DirAccess.remove_absolute(d)

## Walks lines across the land looking for places where it is torn: a step that stays however close you look.
func _tears(w: WorldGen) -> void:
	var worst := 0.0
	var where := Vector2.ZERO
	var looked := 0
	for line in 24:
		var o := Vector2(w.rand01(line, 1, 5) - 0.5, w.rand01(line, 2, 5) - 0.5) * 9000.0
		if line < 4: o = Vector2(40 + line * 66, 180)
		var u := Vector2(0, 1) if line < 4 else Vector2.from_angle(line)
		var at := func(t: float) -> float: return w.raw_height(float(o.x) + float(u.x) * t, float(o.y) + float(u.y) * t)
		var h: float = at.call(0.0)
		var was := 0.0
		for i in 700:
			var e: float = at.call(i + 1.0)
			if absf(e - h - was) > 0.04:
				looked += 1
				var a := float(i)
				var b := i + 1.0
				var ha := h
				var hb := e
				for k in 17:  # to a hundredth of a millimetre
					var m := (a + b) * 0.5
					var hm: float = at.call(m)
					if absf(hm - ha) > absf(hb - hm): b = m; hb = hm
					else: a = m; ha = hm
				if absf(hb - ha) > worst: worst = absf(hb - ha); where = o + u * a
			was = e - h
			h = e
	check(worst < 0.01, "no tears in 17 km of land, %d places looked at closely (%.3f m at %.0f, %.0f)" % [looked, worst, where.x, where.y])

func _vaults(w: WorldGen) -> void:
	var types := {}
	var seen := 0
	var bad := 0
	var hands := 0
	var out_of_reach := 0
	var leaks := 0
	var stuck := 0
	var rs: GDScript = load("res://server/region_server.gd")
	for rx in range(-14, 14):
		for rz in range(-14, 14):
			for lm: Dictionary in w.landmarks(Vector2i(rx, rz)):
				types[lm.type] = types.get(lm.type, 0) + 1
				if Cfg.outside(Vector2i(rx, rz), lm.x - lm.r - 30, lm.z - lm.r - 30) > 0 or Cfg.outside(Vector2i(rx, rz), lm.x + lm.r + 30, lm.z + lm.r + 30) > 0:
					bad += 1
				var d := LandmarkGen.build(lm)
				var st := LandmarkGen.init_state(d)
				var stone := Stonework.new(d)
				var f: Vector3 = WorldGen.FOOT[lm.type]
				for e: Dictionary in d.elems + d.mobs + d.clues:
					if absf(e.p.x) > f.x or absf(e.p.z) > f.y: bad += 1
				for e: Dictionary in d.elems:
					hands += 1
					var ok := 0
					for k in 12:
						var from: Vector3 = e.p + Vector3(cos(k * TAU / 12), 0, sin(k * TAU / 12)) * 1.6
						if rs.touches(stone, st.puz, from, e.p) and not stone.blocks(from + Vector3(0, 0.6, 0), from + Vector3(0, 1.7, 0), st.puz): ok += 1
					if ok < 4: out_of_reach += 1
				if lm.type == "vault":
					var mid := func(c: Vector2i) -> Vector3: return Vector3((c.x + 0.5 - d.plan.n * 0.5) * LandmarkGen.ROOM, 1.1, (c.y + 0.5 - d.plan.n * 0.5) * LandmarkGen.ROOM)
					var gate := {}
					for g in d.plan.gates.size(): gate[LandmarkGen.edge_key(d.plan.gates[g][0], d.plan.gates[g][1])] = g
					var open: Array = st.puz.map(func(_q: Dictionary) -> Dictionary: return {"done": true})
					for y: int in d.plan.n:
						for x: int in d.plan.n:
							for v in LandmarkGen.DIRS:
								var c := Vector2i(x, y)
								var way: bool = d.plan.edges.has(LandmarkGen.edge_key(c, c + v))
								var front: bool = c == d.plan.entrance and v == Vector2i(0, 1)
								if stone.blocks(mid.call(c), mid.call(c + v), open) == (way or front):
									if way or front: stuck += 1
									else: leaks += 1
								if gate.has(LandmarkGen.edge_key(c, c + v)) and not stone.blocks(mid.call(c), mid.call(c + v), st.puz): leaks += 1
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
	var jump := 0.0
	var ring := 0.0
	var rings := 0
	var pads := 0
	for rx in range(-5, 5):
		for lm: Dictionary in w.landmarks(Vector2i(rx, 3)):
			for k in 16:
				var u := Vector2.from_angle(k * TAU / 16)
				var at := func(d: float) -> Vector2: return Vector2(lm.x, lm.z) + u * d
				var f: Vector3 = WorldGen.FOOT[lm.type]
				var rim := Vector2(f.x - f.z, f.y - f.z) * u.sign() + u * f.z  # on the edge of its floor
				if absf(w.height(lm.x + rim.x * 0.99, lm.z + rim.y * 0.99) - lm.y) > 0.01: pads += 1
				for edge: float in [rim.length(), lm.r + WorldGen.APRON]:
					var a: Vector2 = at.call(edge - 0.01)
					var b: Vector2 = at.call(edge + 0.01)
					jump = maxf(jump, absf(w.height(a.x, a.y) - w.height(b.x, b.y)) - absf(w.raw_height(a.x, a.y) - w.raw_height(b.x, b.y)))
				var m: Vector2 = at.call(lm.r + 15.0)
				if absf(w.raw_height(m.x, m.y) - lm.y) < 4.0:
					ring = maxf(ring, absf(w.height(m.x, m.y) - w.raw_height(m.x, m.y)))
					rings += 1
	check(pads == 0 and jump < 0.05 and rings > 100, "sites are level, and their banks join the land without a step (%.3f m)" % jump)
	check(ring < 2.5, "gentle land 15 m from a site is close to how it was (%.2f m at most, %d places)" % [ring, rings])
	check(hands > 1000 and out_of_reach == 0, "%d stones, flames, chests and waystones: each can be reached by hand past the stonework (%d not)" % [hands, out_of_reach])
	_circles(w)
	check(leaks == 0 and stuck == 0, "vault walls and shut gates let nobody by, doors and open gates do (%d, %d)" % [leaks, stuck])
	check(bad == 0 and seen > 50, "%d vaults solvable in order, none skippable, all inside one region (%d bad)" % [seen, bad])

## Travellers land in the open, wherever a circle stands, and every old tower has become one.
func _circles(w: WorldGen) -> void:
	var rings := 0
	var close := 0
	var steep := 0
	var kept := 0
	for rx in range(-20, 20):
		for rz in range(-20, 20):
			var r := Vector2i(rx, rz)
			kept += 1 if not w.circle(r, w.way_slot(r)).is_empty() else 0
			for lm: Dictionary in w.landmarks(r):
				if lm.type != "stones": continue
				rings += 1
				var d := LandmarkGen.build(lm)
				var at: Vector3 = d.stand
				for b: Dictionary in d.boxes:
					var t := (Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.tilt) * Basis(Vector3.BACK, b.roll))
					for k in 5:  # up the middle of the stone, whichever way it lies
						var q: Vector3 = b.p + t * Vector3(0, b.s.y * k / 4.0, 0) - at
						if q.y < 2.2 and Vector2(q.x, q.z).length() < maxf(b.s.x, b.s.z) * 0.5 + 0.8: close += 1
				if absf(w.height(lm.x + at.x, lm.z + at.z) - lm.y - at.y) > 0.01: steep += 1
	check(rings > 300 and close == 0 and steep == 0, "%d stone circles, and a traveller lands on open, level ground in each (%d, %d)" % [rings, close, steep])
	check(kept > 400 and not w.circle(Vector2i.ZERO, 2).is_empty(), "%d of 1600 regions have a circle where a tower would have been" % kept)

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

func _grass(w: WorldGen) -> void:
	var d := TerrainJob.grass(w, 256.0, 256.0)
	var soil: PackedByteArray = d.soil
	var mask: PackedByteArray = d.mask
	check((soil.size() + mask.size()) == Sward.WORDS * 4 and soil.decode_s32(0) == 8, "a patch of soil is as long as the card expects")
	var worst := 0.0
	for i in range(0, 33 * 33, 13):
		worst = maxf(worst, absf(soil.decode_float(8) + soil.decode_u16(16 + i * 12) / 65535.0 * soil.decode_float(12) - w.height(256.0 + i % 33, 256.0 + i / 33)))
	check(worst < 0.01, "grass stands on the ground (off by %.4f)" % worst)
	var tufts := Sward.by_hand(soil, mask, 1)
	check(tufts.size() > 12 * 2000, "a meadow is thick with it, laid out by hand too (%d tufts)" % (tufts.size() / 12))
	TerrainJob.stamp_box(mask, 16.0, 16.0, Vector2(8, 4), 0.0)
	tufts = Sward.by_hand(soil, mask, 1)
	var under := 0
	for i in range(0, tufts.size(), 12): under += int(absf(tufts[i + 3] - 16.0) < 7.5 and absf(tufts[i + 11] - 16.0) < 3.5)
	check(under == 0, "none of it under a floor")
	check(TerrainJob.lawn(Vector2(0, 0), 20.0, 1.0, 0.0) == 1.0 and TerrainJob.lawn(Vector2(0.5, -0.1), 20.0, 1.0, 0.0) < 0.02 and TerrainJob.lawn(Vector2(0, 0), 20.0, 0.6, 0.0) == 0.0, "thick on mild flats, sparse on sand, none on cliffs")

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
