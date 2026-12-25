extends SceneTree
## Real processes, real sockets: a coordinator, the region servers it starts, and bots that use
## the game's own Session. One case per run, so tests/run.sh can run them side by side:
## godot --headless --path . -s tests/e2e.gd -- --case travel|build|quest|ways|audit|raid --port 17700

var port := 17700
var dir := ""
var coord := 0
var fails := 0
var kit := {}
var ward := 900
var w := WorldGen.new()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what, "  [%.0fs]" % (Time.get_ticks_msec() / 1000.0))
	if not ok:
		fails += 1

func _init() -> void:
	_run.call_deferred()

var sky := "0.4"

func boot() -> void:
	coord = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--coordinator", "--port", str(port), "--data", dir, "--exit-when-empty", "4", "--kit", Args.json(kit), "--peaceful", "--ward-after", str(ward), "--sky", sky])

class Bot extends Node:
	var s := Session.new()
	var w: WorldGen
	var x := 0.0
	var y := 0.0
	var z := 0.0
	var speed := 12.0
	var goal: Variant = null
	var feet: Variant = null # height to stand at, when it isn't the ground
	var worst_gap := 0       # longest wait between updates from the owning server
	var last_own := 0
	var corrections := 0
	var seen := {}           # other pid -> last [x, z]
	var log := []
	var refused := ""
	var mobs := {}
	var last_box := {}
	var hurt := []
	var worn := {}           # other pid -> what they are seen wearing
	func _ready() -> void:
		add_child(s)
		s.placed.connect(func(px: float, py: float, pz: float, forced: bool) -> void:
			if forced: corrections += 1
			if forced or Vector2(px - x, pz - z).length() > 15.0:
				x = px; y = py; z = pz)
		s.welcomed.connect(func(px: float, py: float, pz: float) -> void: x = px; y = py; z = pz)
		s.refused.connect(func(why: String) -> void: refused = why)
		s.chat.connect(func(_k: String, who: String, t: String) -> void: log.append(who + ":" + t))
		s.event.connect(func(m: Array) -> void: 
			if m[0] == "box": last_box = m[4]
			if m[0] == "ouch": hurt.append(m[1]))
		s.entities.connect(func(r: Vector2i, ps: Array, ms: Array) -> void:
			if r == s.owner_region:
				var t := Time.get_ticks_msec()
				if last_own and goal != null: worst_gap = maxi(worst_gap, t - last_own)
				last_own = t
			for m: Array in ms: mobs[[r, m[0]]] = [r.x * 512.0 + m[2].x, r.y * 512.0 + m[2].z, m[1]]
			for p: Array in ps: worn[p[0]] = p[7]
			for p: Array in ps: seen[p[0]] = [r.x * 512.0 + p[1].x, r.y * 512.0 + p[1].z])
	func _process(dt: float) -> void:
		if s.pid == 0: return
		if goal != null:
			var d := Vector2(goal[0] - x, goal[1] - z)
			var step := minf(d.length(), speed * dt)
			if step > 0.001:
				d = d.normalized() * step
				x += d.x; z += d.y
			y = w.height(x, z) + 0.1 if feet == null else feet
		s.update(x, y, z, 0.0, 1)
	func inv(k: String) -> int:
		return s.me.get("inv", {}).get(k, 0)

func bot(nm: String, tok := "") -> Bot:
	var b := Bot.new()
	b.w = w
	b.name = nm
	root.add_child(b)
	b.s.start("127.0.0.1:%d" % port, nm, tok if tok else ("token-of-" + nm).sha256_text())
	return b

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await process_frame
	return f.call()

func act(b: Bot, name_: String, args: Array) -> Array:
	var out := []
	b.s.act(name_, args, func(ok: bool, t: String) -> void: out.append(ok); out.append(t))
	await until(func() -> bool: return out.size() > 0, 8)
	return out if out else [false, "timeout"]

func go(b: Bot, x: float, z: float, secs: float) -> bool:
	b.goal = [x, z]
	return await until(func() -> bool: return Vector2(b.x - x, b.z - z).length() < 0.05, secs)

func tele(b: Bot) -> void:
	b.goal = null

## First node of a kind whose chunk lies in region r, near (x, z).
func find_node(r: Vector2i, x: float, z: float, kinds: Array, reach := 400.0) -> Dictionary:
	var best := {}
	var c := Vector2i(floori(x / 64), floori(z / 64))
	for dz in range(-5, 6):
		for dx in range(-5, 6):
			for n: Dictionary in w.nodes(c.x + dx, c.y + dz):
				var d := Vector2(n.x - x, n.z - z).length()
				if n.kind in kinds and d < reach and Cfg.region_of(n.x, n.z) == r:
					reach = d
					best = n
					best["key"] = "%d,%d,%d" % [c.x + dx, c.y + dz, n.i]
	return best

func harvest(b: Bot, n: Dictionary, hits: int) -> void:
	var r := Cfg.region_of(n.x, n.z)
	for i in hits:
		await act(b, "hit", ["node", r.x, r.y, n.key, 0])
		await create_timer(0.34).timeout

func _run() -> void:
	var args := Args.parse()
	port = int(Args.one(args, "port", "17700"))
	dir = OS.get_cache_dir().path_join("ogame-e2e-%d" % port)
	_wipe(dir)
	match Args.one(args, "case", "travel"):
		"travel": await _travel()
		"build": await _build()
		"quest": await _quest()
		"audit": await _audit()
		"storm": await _storm()
		"raid": await _raid()
		"ways": await _ways()
	check(await until(func() -> bool: return not OS.is_process_running(coord), 25), "the world shuts down cleanly when empty")
	print("%s (%d failures)" % ["FAILED" if fails else "ALL PASSED", fails])
	_wipe(dir)
	quit(1 if fails else 0)

func leave(bots: Array) -> void:
	for q: Bot in bots:
		q.s.stop()
		q.queue_free()

func landed(b: Bot) -> bool:
	return await until(func() -> bool: return b.s.owner_region != null and b.s.me.size() > 0 and b.s.regions.has(b.s.owner_region) and b.s.regions[b.s.owner_region].open, 15)

func _travel() -> void:
	boot()
	var a := bot("Asha")
	check(await landed(a), "a new player lands in a region started on demand")
	check(a.s.me.inv.is_empty() and a.s.me.gear.is_empty() and Vector2(a.x - 256, a.z - 256).length() < 10, "starts at Dawnrest with nothing at all")
	var thief := bot("asha", "some-other-token-entirely")
	check(await until(func() -> bool: return thief.refused != "", 5), "a taken name is refused: " + thief.refused)
	thief.queue_free()
	var b := bot("Bram")
	check(await until(func() -> bool: return b.s.me.size() > 0 and a.seen.has(b.s.pid), 10), "players see each other")
	check(a.s.names[b.s.pid][2] == b.s.look and b.s.names[a.s.pid][2] == a.s.look, "as each of them chose to look")
	var line := _dry_line()
	b.goal = [470.0, line + 4.0]
	var tree := find_node(Vector2i.ZERO, a.x, a.z, ["oak", "maple", "pine"])
	await go(a, tree.x + 1.5, tree.z, 30)
	await harvest(a, tree, 8)
	await until(func() -> bool: return a.inv("wood") >= 24, 2)
	check(a.inv("wood") == 24, "felling a tree gives 24 wood (%d)" % a.inv("wood"))
	check(await until(func() -> bool: return b.s.regions[Vector2i.ZERO].gone.has(tree.key), 2), "the other player sees it fall")
	check(not (await act(a, "hit", ["node", 0, 0, tree.key, 0]))[0], "a felled tree gives nothing")

	# cross the border, B watching A all the way
	await go(a, 480, line, 40)
	check(await until(func() -> bool: return a.s.regions.size() >= 2 and a.s.regions.values().all(func(g: Dictionary) -> bool: return g.open), 10), "the next region is linked before the border")
	a.worst_gap = 0
	a.corrections = 0
	var before: Dictionary = a.s.me.inv.duplicate()
	var hand0: int = a.s.stats.handoffs
	await go(a, 550, line, 40)
	check(a.s.owner_region == Vector2i(1, 0) and a.s.stats.handoffs == hand0 + 1, "crossing hands the player to region (1, 0)")
	check(a.worst_gap < 400 and a.corrections == 0, "no pause or rubber-banding (longest gap %d ms, %d corrections)" % [a.worst_gap, a.corrections])
	check(a.s.me.inv == before, "inventory is intact")
	check(await until(func() -> bool: return b.seen.has(a.s.pid) and absf(b.seen[a.s.pid][0] - 550.0) < 2.0, 3), "a player on the other side still sees them")
	hand0 = a.s.stats.handoffs
	for i in 3:
		await go(a, 500, line, 20)
		await go(a, 524, line, 20)
	await create_timer(0.5).timeout
	check(a.s.stats.handoffs == hand0 + 6 and a.corrections == 0 and a.s.me.inv == before, "six quick crossings, nothing lost or duplicated (%d, %d corrections)" % [a.s.stats.handoffs - hand0, a.corrections])

	# reach over the border: owned by one server, target on another
	var spot := {}
	for cz in range(0, 8):
		for n: Dictionary in w.nodes(8, cz):
			if n.x < 516.5 and n.kind != "ore" and n.kind != "cactus" and w.height(n.x - 4.0, n.z) > 0.5 and (not spot or n.x < spot.x):
				spot = n
				spot["key"] = "8,%d,%d" % [cz, n.i]
	await go(a, 500, spot.z, 60)
	await go(a, 511.0, spot.z, 20)
	await create_timer(0.3).timeout
	var item: String = Items.NODES[spot.kind].drop.keys()[0]
	var had := a.inv(item)
	var r := await act(a, "hit", ["node", 1, 0, spot.key, 0])
	await until(func() -> bool: return a.inv(item) > had, 2)
	check(a.s.owner_region == Vector2i.ZERO and r[0] and a.inv(item) > had, "standing in (0,0), harvests a %s in (1,0)" % spot.kind)
	# a cheater's jump is refused
	a.goal = null
	a.x -= 200.0
	check(await until(func() -> bool: return a.corrections > 0 and a.x > 505, 3), "an impossible 200 m leap is put back")
	var changed := bot("Asha")
	check(await until(func() -> bool: return changed.s.pid == a.s.pid and b.s.names[a.s.pid][2] == changed.s.look, 5) and changed.s.look != a.s.look, "a new look chosen at sign-in reaches those already here")
	leave([a, b, changed])

func _build() -> void:
	kit = {"wood": 300, "stone": 300, "fiber": 10}
	boot()
	var a := bot("Asha")
	var b := bot("Bram")
	await landed(a)
	await landed(b)
	a.s.say("/found Tidewardens")
	await until(func() -> bool: return a.s.alliance != "", 4)
	await create_timer(0.5).timeout
	a.s.say("/invite Bram")
	check(await until(func() -> bool: return b.log.any(func(l: String) -> bool: return "/join" in l), 4), "alliance invitation arrives")
	var cell := _flat_cell()
	var px := cell.x * 4.0 + 2.0
	var pz := cell.y * 4.0 + 2.0
	b.goal = [px, pz + 3.0]
	await go(a, px, pz + 1, 40)
	await until(func() -> bool: return Vector2(b.x - px, b.z - pz).length() < 4, 40)
	await create_timer(0.3).timeout
	var y := ceili(w.height(px, pz) * 2.0) + 1
	var r := await act(a, "build", ["wall", cell.x, cell.y, 0, y])
	check(not r[0], "a floating wall is refused: " + r[1])
	r = await act(a, "build", ["totem", px + 1.0, w.height(px + 1.0, pz + 5.0), pz + 5.0, 0.0])
	check(r[0], "claims land with a totem " + r[1])
	await until(func() -> bool: return a.inv("wood") == 280, 2)
	check(a.inv("wood") == 280, "refused builds are refunded, accepted ones charged (%d wood)" % a.inv("wood"))
	r = await act(a, "build", ["foundation", cell.x, cell.y, 0, y])
	var r2 := await act(a, "build", ["wall", cell.x, cell.y, 0, y])
	var r3 := await act(a, "build", ["floor", cell.x, cell.y, 0, y + 6])
	check(r[0] and r2[0] and r3[0], "foundation, wall and floor %s%s%s" % [r[1], r2[1], r3[1]])
	r = await act(a, "craft", [0])
	await act(a, "hold", ["axe"])
	check(r[0] and await until(func() -> bool: return a.inv("axe") == 1 and a.s.me.held == "axe", 2), "crafts and holds an axe")
	r = await act(b, "build", ["foundation", cell.x + 1, cell.y, 0, y])
	check(not r[0], "a stranger can't build on claimed land: " + r[1])
	b.s.say("/join Tidewardens")
	await until(func() -> bool: return b.s.alliance == "Tidewardens", 3)
	await create_timer(0.3).timeout
	r = await act(b, "build", ["foundation", cell.x + 1, cell.y, 0, y])
	check(r[0], "an ally can " + r[1])
	r = await act(b, "build", ["chest", px + 4.0, y * 0.5, pz, 0.0])
	var g: Dictionary = b.s.regions[Vector2i.ZERO]
	await until(func() -> bool: return g.structs.values().any(func(s: Dictionary) -> bool: return s.t == "chest"), 2)
	var box := ""
	for id: String in g.structs:
		if g.structs[id].t == "chest": box = id
	await act(b, "stash", [0, 0, box, "stone", 40])
	await until(func() -> bool: return b.inv("stone") == 260, 2)
	r = await act(a, "stash", [0, 0, box, "stone", -999])
	await until(func() -> bool: return a.inv("stone") == 317, 2)
	check(r[0] and b.inv("stone") == 260 and a.inv("stone") == 317, "allies share a chest, and items only move (%d + %d)" % [b.inv("stone"), a.inv("stone")])
	var n0: int = a.s.regions[Vector2i.ZERO].structs.size()
	r = await act(a, "demolish", [0, 0, Building.key("wall", cell.x, cell.y, 0, y)])
	await until(func() -> bool: return a.s.regions[Vector2i.ZERO].structs.size() == n0 - 2, 2)
	check(r[0] and a.s.regions[Vector2i.ZERO].structs.size() == n0 - 2, "pulling out the wall drops the floor it held")

	# kill the server under the players
	await create_timer(5.5).timeout
	var ep: int = b.s.epoch
	var pre: Dictionary = b.s.me.inv.duplicate()
	var which := "--region 0 0 --port [0-9]+ --coord %d " % (port + 1)
	if OS.get_name() == "Windows": OS.execute("powershell", ["-NoProfile", "-Command", "Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'Godot*' -and $_.CommandLine -match '%s' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }" % which])
	else: OS.execute("pkill", ["-9", "-f", "--", which])
	check(await until(func() -> bool: return b.s.epoch > ep, 10) and await landed(b), "a crashed region restarts and takes its players back")
	check(b.s.me.inv == pre and b.s.regions[Vector2i.ZERO].structs.size() == n0 - 2, "their items and buildings survive")
	await landed(a)
	var inv: Dictionary = a.s.me.inv.duplicate()
	var last := [a.x, a.z]
	leave([a, b])
	await until(func() -> bool: return not OS.is_process_running(coord), 25)
	boot()
	a = bot("Asha")
	await landed(a)
	await create_timer(0.3).timeout
	check(a.s.me.get("inv") == inv and Vector2(a.x - last[0], a.z - last[1]).length() < 3 and a.s.alliance == "Tidewardens", "after a restart: same items, place and alliance")
	check(a.s.regions[Vector2i.ZERO].structs.size() == n0 - 2, "after a restart: buildings still stand")
	leave([a])

func _quest() -> void:
	kit = {"fiber": 8, "flax_shirt": 1, "iron_cuirass": 1}
	boot()
	var a := bot("Asha")
	await landed(a)
	await _clothes(a)
	var lm := {}
	for l: Dictionary in w.landmarks(Vector2i.ZERO):
		if l.type == "vault": lm = l
	var d := LandmarkGen.build(lm)
	# on foot, room by room: the server lets nobody through a wall
	var plan: Dictionary = d.plan
	var mid := func(c: Vector2i) -> Vector2: return (Vector2(c) + Vector2(0.5, 0.5) - Vector2.ONE * plan.n * 0.5) * LandmarkGen.ROOM
	var room := [plan.entrance]
	var walk := func(to: Vector2i) -> void:
		var from := {to: to}  # each room's next one on the way
		var todo := [to]
		while todo:
			var c: Vector2i = todo.pop_front()
			for v in LandmarkGen.DIRS:
				if plan.edges.has(LandmarkGen.edge_key(c, c + v)) and not from.has(c + v):
					from[c + v] = c
					todo.append(c + v)
		while room[0] != to:
			await go(a, lm.x + mid.call(room[0]).x, lm.z + mid.call(room[0]).y, 20)
			room[0] = from[room[0]]
			await go(a, lm.x + mid.call(room[0]).x, lm.z + mid.call(room[0]).y, 20)
	var touch := func(i: int) -> Array:
		var p: Vector3 = d.elems[i].p
		await walk.call(Vector2i(floori(p.x / LandmarkGen.ROOM + plan.n * 0.5), floori(p.z / LandmarkGen.ROOM + plan.n * 0.5)))
		await go(a, lm.x + p.x + 1.0, lm.z + p.z, 60)
		await create_timer(0.12).timeout
		return await act(a, "use", [0, 0, lm.q, i])
	var chest := -1
	for i in d.elems.size():
		if d.elems[i].type == "chest" and d.elems[i].loot == "vault": chest = i
	var porch := Vector2(lm.x + mid.call(plan.entrance).x, lm.z + mid.call(plan.entrance).y + LandmarkGen.ROOM)
	var outer: float = plan.n * LandmarkGen.ROOM * 0.5 + 4.0
	await go(a, lm.x - outer, lm.z + outer, 60)
	a.feet = lm.y + 0.1
	a.corrections = 0
	a.goal = [lm.x + d.elems[chest].p.x, lm.z + d.elems[chest].p.z]
	await create_timer(2.0).timeout
	a.goal = null
	var deep := func() -> float: return outer - 4.0 - maxf(absf(a.x - lm.x), absf(a.z - lm.z))
	await until(func() -> bool: return deep.call() < 0.5, 3.0)  # a busy server's answer takes a moment
	check(a.corrections > 0 and deep.call() < 0.5, "nobody runs through a vault's walls to the treasure (%d corrections, %.1f m in)" % [a.corrections, deep.call()])
	await go(a, porch.x, lm.z + outer, 20)
	await go(a, porch.x, porch.y, 20)
	a.corrections = 0
	var r := []
	for g in d.puzzles.size():
		var pz: Dictionary = d.puzzles[g]
		var es := range(d.elems.size()).filter(func(i: int) -> bool: return d.elems[i].puz == g)
		match pz.type:
			"seq":
				for k: int in pz.answer: r = await touch.call(es[k])
			"lights":
				for combo in 512:
					var bits: int = pz.start
					for i in 9:
						if combo >> i & 1: bits = LandmarkGen.press_lights(bits, i)
					if bits == 0x1FF:
						for i in 9:
							if combo >> i & 1: r = await touch.call(es[i])
						break
			"statues":
				for i in 3:
					for t in posmod(pz.answer[i] - pz.start[i], 4): r = await touch.call(es[i])
		check(r[1] == "Something opens", "puzzle %d (%s) opens its gate" % [g + 1, pz.type])
	r = await touch.call(chest)
	await until(func() -> bool: return a.inv("core") == 1, 2)
	check(r[0] and a.inv("core") == 1, "the vault gives an ancient core")
	check(a.corrections == 0, "all of it on foot, without being put back once (%d)" % a.corrections)
	check(not (await touch.call(chest))[0], "but only once")
	await act(a, "eat", ["core"])
	check(await until(func() -> bool: return a.s.me.max_hp == 120.0 and a.s.me.stam == 120.0, 2), "the core adds health and stamina")
	# death drops a pack, and it can be recovered
	a.goal = null
	await create_timer(0.3).timeout
	var shards := a.inv("shard")
	await act(a, "fall", [500.0])
	await until(func() -> bool: return a.s.me.dead, 2)
	check(shards > 0 and a.s.me.inv.is_empty() and a.s.me.gear.is_empty(), "death takes everything, down to the shirt")
	a.s.act("respawn", [])
	check(await until(func() -> bool: return not a.s.me.dead and Vector2(a.x - 256, a.z - 256).length() < 5, 3), "respawns at Dawnrest")
	var pack := ""
	var g0: Dictionary = a.s.regions[Vector2i.ZERO].structs
	for id: String in g0:
		if g0[id].t == "pack": pack = id
	a.feet = null
	await go(a, porch.x, lm.z + outer, 60)
	a.feet = lm.y + 0.1
	await go(a, porch.x, porch.y, 20)
	room[0] = plan.entrance
	await walk.call(plan.vault)
	await go(a, g0[pack].x, g0[pack].z, 20)
	a.goal = null
	await create_timer(0.3).timeout
	await act(a, "stash", [0, 0, pack, "shard", -99])
	check(await until(func() -> bool: return a.inv("shard") == shards, 2), "and gets the pack back")
	await act(a, "stash", [0, 0, pack, "flax_shirt", -99])
	check(await until(func() -> bool: return a.inv("flax_shirt") == 1, 2), "with the shirt they were wearing")
	leave([a])

func _clothes(a: Bot) -> void:
	var b := bot("Bram")
	await landed(b)
	# well outside Dawnrest, where blows count
	var line := _dry_line()
	b.goal = [400.0, line]
	await go(a, 401.0, line, 60)
	await until(func() -> bool: return absf(b.x - 400.0) < 0.1 and absf(b.z - line) < 0.1, 60)
	a.goal = null
	b.goal = null
	await create_timer(0.4).timeout
	var blow := func() -> float:
		b.hurt.clear()
		await create_timer(0.34).timeout
		await act(a, "hit", ["player", 0, 0, str(b.s.pid), 0])
		await until(func() -> bool: return b.hurt.size() > 0, 2)
		return b.hurt[0] if b.hurt else -1.0
	var bare: float = await blow.call()
	await act(b, "wear", ["flax_shirt"])
	await act(b, "wear", ["iron_cuirass"])
	check(await until(func() -> bool: return b.s.me.gear == {"body": "iron_cuirass"} and b.inv("flax_shirt") == 1 and b.inv("iron_cuirass") == 0, 2), "putting on a cuirass puts the shirt back in the satchel")
	check(await until(func() -> bool: return a.worn.get(b.s.pid, 0) == Items.mask(b.s.me.gear) and a.worn[b.s.pid] != 0, 2), "others see what you wear")
	var armoured: float = await blow.call()
	check(bare > 0.0 and is_equal_approx(armoured, bare * 0.8), "armour softens a blow (%.1f, then %.1f)" % [bare, armoured])
	var make := func(id: String) -> int:
		for i in Items.RECIPES.size():
			if Items.RECIPES[i].out == id: return i
		return -1
	await act(b, "craft", [make.call("flax_trousers")])
	await act(b, "wear", ["flax_trousers"])
	check(await until(func() -> bool: return b.s.me.gear.get("legs", "") == "flax_trousers" and b.inv("fiber") == 0, 2), "makes trousers by hand from flax")
	b.s.act("wear", ["iron_helm"])
	await create_timer(0.4).timeout
	check(not b.s.me.gear.has("head"), "can't wear what you don't have")
	await act(a, "wear", ["flax_shirt"])
	leave([b])

## Lays a hand on a waystone, then travels back to it from the next region.
func _ways() -> void:
	kit = {}
	boot()
	var a := bot("Asha")
	await landed(a)
	var lm := w.circle(Vector2i.ZERO, w.way_slot(Vector2i.ZERO))
	var d := LandmarkGen.build(lm)
	var i: int = d.elems.find_custom(func(e: Dictionary) -> bool: return e.type == "way")
	var r := await act(a, "use", [0, 0, lm.q, i])
	check(not r[0] and a.s.me.ways.is_empty(), "a waystone out of reach does not answer")
	await go(a, lm.x + d.stand.x, lm.z + d.stand.z, 60)
	r = await act(a, "travel", [0, 0, lm.q])
	check(not r[0], "nor does the map take you to a circle that does not know you")
	await go(a, lm.x + d.elems[i].p.x, lm.z + d.elems[i].p.z + 1.5, 10)
	r = await act(a, "use", [0, 0, lm.q, i])
	check(r[0] and await until(func() -> bool: return a.s.me.ways == [[0, 0, lm.q]], 2), "lays a hand on it: " + r[1])
	await go(a, lm.x, -40.0, 60)
	await until(func() -> bool: return a.s.owner_region == Vector2i(0, -1), 3)
	await act(a, "travel", [0, 0])
	await act(a, "travel", [0, 0, lm.q + 1])
	check(a.s.owner_region == Vector2i(0, -1), "a garbled journey goes nowhere")
	r = await act(a, "travel", [0, 0, lm.q])
	check(await until(func() -> bool: return a.s.owner_region == Vector2i.ZERO and Vector2(a.x - lm.x - d.stand.x, a.z - lm.z - d.stand.z).length() < 2.0 and absf(a.y - lm.y) < 1.0, 5), "and travels back to the open ground before it, on another server")
	leave([a])

## A locked house, and somebody who wants what is in it.
## A storm: it soaks people, puts fires out, and a roof keeps it off both.
func _storm() -> void:
	kit = {"wood": 200, "stone": 40, "fiber": 20, "raw_meat": 3}
	sky = "1.0"
	boot()
	var a := bot("Wren")
	await landed(a)
	var c := _flat_cell(Cfg.PEACE + 25.0)
	var px := c.x * 4.0 + 2.0
	var pz := c.y * 4.0 + 2.0
	var y := ceili(w.height(px, pz) * 2.0) + 1
	await go(a, px, pz - 4.5, 60)
	check(await until(func() -> bool: return a.s.me.get("wet", 0.0) > 0.12, 12), "rain soaks someone standing out in it")
	var warm: float = a.s.me.temp
	check(await until(func() -> bool: return a.s.me.temp < warm - 0.8, 12), "and being wet makes them colder")
	await go(a, px + 2.5, pz - 6.0, 10)
	check((await act(a, "build", ["campfire", px + 2.5, w.height(px + 2.5, pz - 8.0), pz - 8.0, 0.0]))[0], "a campfire can be built")
	var meat := -1
	for i in Items.RECIPES.size():
		if Items.RECIPES[i].out == "meat": meat = i
	var r := await act(a, "craft", [meat])
	check(not r[0] and "Rain" in r[1], "rain puts out a fire in the open")
	await go(a, px, pz - 4.5, 10)
	a.feet = y * 0.5
	await create_timer(0.3).timeout
	var ok := true
	for p: Array in [["foundation", c.x, c.y, 0, y], ["campfire", px, y * 0.5, pz + 1.0, 0.0], ["wall", c.x, c.y, 1, y], ["wall", c.x + 1, c.y, 1, y], ["wall", c.x, c.y + 1, 0, y], ["roof", c.x, c.y, 0, y + 6]]:
		r = await act(a, "build", p)
		if not r[0]: print("      ", p, r)
		ok = ok and r[0]
	await go(a, px, pz - 1.0, 10)
	r = await act(a, "craft", [meat])
	check(ok and r[0], "under a roof it burns, and cooks")
	var damp: float = a.s.me.wet
	check(await until(func() -> bool: return a.s.me.wet < damp - 0.05 or a.s.me.wet == 0.0, 10), "and a fire under a roof dries people")
	leave([a])

func _raid() -> void:
	kit = {"wood": 200, "stone": 80, "iron": 30, "shard": 8, "fiber": 8, "axe": 1}
	ward = 6  # looked at every 6 s, so in force within 12
	boot()
	var a := bot("Asha")
	var b := bot("Bram")
	await landed(a)
	await landed(b)
	var c := _flat_cell(Cfg.PEACE + 25.0)
	var px := c.x * 4.0 + 2.0
	var pz := c.y * 4.0 + 2.0
	var y := ceili(w.height(px, pz) * 2.0) + 1
	var deck := y * 0.5
	b.goal = [px + 1.0, pz - 6.0]
	await go(a, px, pz - 4.5, 60)
	await until(func() -> bool: return Vector2(b.x - px - 1.0, b.z - pz + 6.0).length() < 0.05, 60)
	a.feet = deck; b.feet = deck
	await create_timer(0.3).timeout
	var ok: bool = (await act(a, "build", ["totem", px + 5.0, w.height(px + 5.0, pz - 4.0), pz - 4.0, 0.0]))[0]
	for p: Array in [["foundation", c.x, c.y, 0, y], ["chest", px, deck, pz + 1.0, 0.0], ["wall", c.x, c.y, 1, y], ["wall", c.x + 1, c.y, 1, y], ["wall", c.x, c.y + 1, 0, y], ["doorway", c.x, c.y, 0, y], ["door", c.x, c.y, 0, y], ["floor", c.x, c.y, 0, y + 6]]:
		var r := await act(a, "build", p)
		if not r[0]: print("      ", p, r)
		ok = ok and r[0]
	check(ok, "a house with a door, a roof and a chest")
	var g: Dictionary = b.s.regions[Vector2i.ZERO].structs
	var door := Building.key("door", c.x, c.y, 0, y)
	var left := Building.key("wall", c.x, c.y, 1, y)
	var rear := Building.key("wall", c.x, c.y + 1, 0, y)
	var chest := ""
	await until(func() -> bool: return g.has(door) and g.has(Building.key("floor", c.x, c.y, 0, y + 6)), 2)
	for id: String in g:
		if g[id].t == "chest": chest = id
	await go(a, px, pz - 3.0, 10)
	await create_timer(0.3).timeout
	var r := await act(a, "open", [0, 0, chest])
	check(not r[0] and "way" in r[1], "not even its owner reaches the chest through a shut door")
	r = await act(b, "open", [0, 0, door])
	check(not r[0] and r[1] == "Locked", "a stranger finds the door locked")
	r = await act(b, "upgrade", [0, 0, door])
	check(not r[0] and b.inv("iron") == 30, "and can't work on it, nor is charged for trying")
	# someone who ignores the walls their own client shows them
	b.corrections = 0
	b.goal = [px + 1.3, pz]
	await create_timer(1.5).timeout
	b.goal = null
	check(b.corrections > 0 and a.seen[b.s.pid][1] < pz - 1.9, "nobody walks through a wall (%d corrections)" % b.corrections)
	await go(b, px + 0.6, pz - 3.0, 5)
	await create_timer(0.5).timeout
	r = await act(b, "hit", ["struct", 0, 0, door, 0])
	check(not r[0] and "axe" in r[1] and g[door].hp == 120.0, "fists do nothing to a door: " + r[1])
	await act(b, "hold", ["axe"])
	await create_timer(0.35).timeout
	r = await act(b, "hit", ["struct", 0, 0, door, 0])
	check(r[0] and await until(func() -> bool: return is_equal_approx(g[door].hp, 119.25), 2), "an axe bites, slowly (%.2f of 120)" % g[door].hp)
	check(await until(func() -> bool: return a.log.any(func(l: String) -> bool: return "under attack" in l), 2), "and its owner hears of it")
	r = await act(a, "upgrade", [0, 0, door])
	check(not r[0] and "wait" in r[1], "a wall can't be mended while it is being struck")
	# the owner's door, both ways
	r = await act(a, "open", [0, 0, door])
	check(r[0] and await until(func() -> bool: return g[door].get("open", false), 2), "it opens for its owner")
	r = await act(a, "open", [0, 0, chest])
	check(r[0], "and then the chest is in reach")
	await go(a, px, pz, 5)
	check(a.corrections == 0, "they walk in through it")
	r = await act(a, "upgrade", [0, 0, rear])
	check(r[0] and await until(func() -> bool: return g[rear].get("mat", 0) == 1 and g[rear].hp == 540.0 and a.inv("stone") == 52, 2), "stone makes the rear wall three times as strong (%d stone left)" % a.inv("stone"))
	await act(a, "stash", [0, 0, chest, "shard", 5])
	await go(a, px, pz - 3.0, 5)
	await create_timer(0.3).timeout
	r = await act(a, "open", [0, 0, door])
	check(r[0] and await until(func() -> bool: return not g[door].get("open", true), 2), "and shut it behind them")
	# powder
	a.goal = [px + 9.0, pz - 9.0]
	b.feet = null
	await go(b, px + 5.0, pz - 3.0, 5)
	await go(b, px + 5.0, pz + 5.0, 5)
	await go(b, px, pz + 5.0, 5)
	b.feet = deck
	b.goal = [px, pz + 5.0]
	await create_timer(0.3).timeout
	var kx := px
	var kz := pz + 2.7
	r = await act(b, "build", ["keg", kx, w.height(kx, kz), kz, 0.0])
	check(r[0], "a raider may set a keg on claimed land " + r[1])
	var keg := func() -> String:
		for id: String in g:
			if g[id].t == "keg": return id
		return ""
	await until(func() -> bool: return keg.call() != "", 2)
	await create_timer(0.35).timeout
	r = await act(b, "hit", ["struct", 0, 0, keg.call(), 0])
	check(r[0] and await until(func() -> bool: return keg.call() == "", 2) and g[rear].hp == 540.0, "anyone can smash it before it goes off")
	for i in 2:
		r = await act(b, "build", ["keg", kx, w.height(kx, kz), kz, 0.0])
		await until(func() -> bool: return keg.call() != "", 2)
		await go(b, px, pz + 11.0, 4)
		await until(func() -> bool: return keg.call() == "", 11)
		await create_timer(0.2).timeout
		if i == 0:
			check(g.has(rear) and g[rear].hp < 300.0 and g.has(chest) and g[chest].hp == 120.0, "one keg cracks a stone wall (%.0f of 540), and what is behind it is unharmed" % (g[rear].hp if g.has(rear) else 0.0))
			await go(b, px, pz + 5.0, 4)
			await create_timer(0.3).timeout
	check(not g.has(rear) and g.has(chest), "a second brings it down")
	await go(b, px, pz + 3.0, 5)
	await create_timer(0.3).timeout
	b.last_box = {}
	r = await act(b, "hit", ["struct", 0, 0, chest, 0])
	check(r[0], "and the raider is in")
	# nobody home
	var ls: float = g[left].hp
	leave([a])
	await create_timer(13.0).timeout
	await go(b, px - 5.0, pz + 5.0, 5)
	await go(b, px - 3.5, pz, 5)
	await create_timer(0.35).timeout
	r = await act(b, "hit", ["struct", 0, 0, left, 0])
	check(r[0] and await until(func() -> bool: return is_equal_approx(ls - g[left].hp, 0.75 * 0.35), 2), "with everyone away the house takes a third of the harm (%.2f)" % (ls - g[left].hp))
	leave([b])

## What a hostile or unlucky client can do to a world.
func _audit() -> void:
	kit = {"wood": 60, "stone": 30, "fiber": 30, "hide": 8, "torch": 1}
	boot()
	var a := bot("Asha")
	var b := bot("Bram")
	await landed(a)
	await landed(b)
	var r := await act(a, "build", ["campfire", a.x + 2.0, w.height(a.x + 2.0, a.z), a.z, 0.0])
	check(not r[0] and "everyone" in r[1], "nobody can build where newcomers wake")
	var line := _dry_line()
	b.goal = [401.5, line]
	await go(a, 400.0, line, 60)
	await until(func() -> bool: return absf(b.x - 401.5) < 0.1 and absf(b.z - line) < 0.1, 60)
	a.goal = null
	b.goal = null
	await create_timer(0.4).timeout

	# nonsense on both links
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var words := ["act", "mv", "hello", "chat", "need", "login", "adopt", "realm", "pfx", "quit", "ready", "", "save", "handoff"]
	var deeds := ["hit", "build", "demolish", "upgrade", "use", "open", "stash", "craft", "eat", "hold", "wear", "strip", "travel", "nonsense"]
	var junk := func(depth: int, me_: Callable) -> Variant:
		match rng.randi() % (12 if depth < 3 else 9):
			0: return rng.randi_range(-5, 5)
			1: return -9223372036854775807
			2: return 9223372036854775807
			3: return [NAN, INF, -INF, 1e300, -0.5][rng.randi() % 5]
			4: return ["", "wood", "torch", "totem", "chest", "node", "mob", "player", "struct", "d:1", "0,0,0", "core", "body"][rng.randi() % 13]
			5: return null
			6: return true
			7: return PackedByteArray([1, 2, 3])
			8: return "x".repeat(rng.randi() % 3000)
			9: return {"a": me_.call(depth + 1, me_)}
			_: return range(rng.randi() % 5).map(func(_i: int) -> Variant: return me_.call(depth + 1, me_))
	var had: Dictionary = a.s.me.inv.duplicate()
	var here: Link = a.s.regions[Vector2i.ZERO].link
	for i in 1500:
		var m := [words[rng.randi() % words.size()]]
		if i % 2:
			m = ["act", 900000 + i, deeds[rng.randi() % deeds.size()], range(rng.randi() % 6).map(func(_i: int) -> Variant: return junk.call(1, junk))]
		else:
			for k in rng.randi() % 6: m.append(junk.call(0, junk))
		(here if i % 4 else a.s.hub).send(1, m)
		if i % 50 == 0:
			var raw := PackedByteArray()
			for k in 40: raw.append(rng.randi() % 256)
			here.enet.set_target_peer(1)
			here.enet.put_packet(raw)
			await process_frame
	await create_timer(1.0).timeout
	r = await act(a, "craft", [0])
	check(r[0] and b.s.regions[Vector2i.ZERO].open and b.s.epoch == 1, "1500 garbage messages: both servers still up and answering")
	check(a.s.me.inv.keys().all(func(k: String) -> bool: return a.s.me.inv[k] > 0 and a.s.me.inv[k] <= had.get(k, 0) + 1), "and nothing was conjured out of them")
	r = await act(a, "hold", ["wood"])
	check(not r[0], "every request is answered, and a log is no weapon")

	# a torch put away gives no light or warmth
	var spot := Vector2(401.0, line + 2.0)
	await act(a, "hold", ["torch"])
	r = await act(a, "build", ["chest", spot.x, w.height(spot.x, spot.y), spot.y, 0.0])
	var find := func(t: String) -> String:
		var g: Dictionary = a.s.regions[Vector2i.ZERO].structs
		for id: String in g:
			if g[id].t == t: return id
		return ""
	await until(func() -> bool: return find.call("chest") != "", 2)
	await act(a, "stash", [0, 0, find.call("chest"), "torch", 1])
	check(await until(func() -> bool: return a.s.me.held == "" and a.inv("torch") == 0, 2), "a tool put in a chest is no longer in the hand")

	# a bed that was destroyed is no place to wake
	r = await act(b, "build", ["bed", 403.0, w.height(403.0, line), line, 0.0])
	await until(func() -> bool: return find.call("bed") != "", 2)
	r = await act(b, "open", [0, 0, find.call("bed")])
	await until(func() -> bool: return b.s.me.bed != null, 2)
	await act(b, "fall", [500.0])
	await until(func() -> bool: return b.s.me.dead, 2)
	b.s.act("respawn", [])
	check(r[0] and await until(func() -> bool: return not b.s.me.dead and Vector2(b.x - 403, b.z - line).length() < 3, 3), "wakes at their bedroll")
	b.x = 403.0; b.z = line
	await create_timer(0.3).timeout
	var bed: String = find.call("bed")
	for i in 20:
		if find.call("bed") == "": break
		await act(a, "hit", ["struct", 0, 0, bed, 0])
		await create_timer(0.34).timeout
	await act(b, "fall", [500.0])
	await until(func() -> bool: return b.s.me.dead, 2)
	b.s.act("respawn", [])
	check(await until(func() -> bool: return not b.s.me.dead and Vector2(b.x - 256, b.z - 256).length() < 5 and b.s.me.bed == null, 3), "a smashed bedroll sends them back to Dawnrest")

	# a worn tool stays worn, whoever holds it
	var bush := find_node(Vector2i.ZERO, 401.0, line, ["oak", "maple", "pine"])
	var axes := a.inv("axe")
	await act(a, "hold", ["axe"])
	await go(a, bush.x + 1.5, bush.z, 60)
	await harvest(a, bush, 3)
	await go(a, 400.0, line, 60)
	await create_timer(0.3).timeout
	var used: int = a.s.me.wear.get("axe", 0)
	await act(a, "stash", [0, 0, find.call("chest"), "axe", axes])
	await until(func() -> bool: return a.inv("axe") == 0, 2)
	var clean: bool = not a.s.me.wear.has("axe")
	await act(a, "stash", [0, 0, find.call("chest"), "axe", -axes])
	check(used == 3 and clean and await until(func() -> bool: return a.inv("axe") == axes and a.s.me.wear.get("axe", 0) == 3, 2), "a worn axe is still worn after a spell in a chest (%d)" % a.s.me.wear.get("axe", 0))

	# leaving in the middle of a fight
	await go(b, 401.5, line, 60)
	b.goal = null
	await create_timer(0.4).timeout
	await act(a, "hit", ["player", 0, 0, str(b.s.pid), 0])
	await create_timer(0.4).timeout
	var hp: float = b.s.me.hp
	var who := b.s.pid
	leave([b])
	await create_timer(1.5).timeout
	r = await act(a, "hit", ["player", 0, 0, str(who), 0])
	check(r[0], "signing out mid-fight leaves you standing there")
	b = bot("Bram")
	check(await landed(b) and await until(func() -> bool: return b.s.me.get("hp", 999.0) < hp, 3), "and the blows count when you return")
	leave([a, b])

## The flattest dry building cell, clear of landmarks.
func _flat_cell(clear := Cfg.COMMONS + 6.0) -> Vector2i:
	var cell := Vector2i.ZERO
	var flat := 1e9
	for gz in range(6, 122, 2):
		for gx in range(6, 122, 2):
			var x := gx * 4.0 + 2.0
			var z := gz * 4.0 + 2.0
			if w.landmarks(Vector2i.ZERO).any(func(l: Dictionary) -> bool: return Vector2(x - l.x, z - l.z).length() < l.r + 12) or Cfg.from_spawn(x, z) < clear:
				continue
			var h := w.height(x, z)
			var d := absf(w.height(x + 5, z) - h) + absf(w.height(x, z + 6) - h) + Vector2(x - 256, z - 256).length() * 0.004
			if h > 2.0 and d < flat:
				flat = d
				cell = Vector2i(gx, gz)
	return cell

## A z where the walk from x=430 to 610 stays on land.
func _dry_line() -> float:
	for z in range(200, 330, 5):
		var ok := true
		for x in range(430, 615, 5):
			ok = ok and w.height(x, z) > 0.5
		if ok: return z
	return 256.0

func _wipe(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d): return
	for f in DirAccess.get_files_at(d): DirAccess.remove_absolute(d.path_join(f))
	for s in DirAccess.get_directories_at(d): _wipe(d.path_join(s))
	DirAccess.remove_absolute(d)
