extends Node
## Authority for one 512 m square of the world: its trees, buildings, creatures and puzzles,
## and every player currently standing in it.
##
## A player's actions always go to the server that owns the player. It checks and charges
## them, then applies the action to the world: here, or through the coordinator when the target
## is over the border. The outcome ("fx") comes back to whichever server owns the player by then.

const TICK := 0.1
const IDLE_QUIT := 40.0
const SITE_RESET := 2700.0
const LINGER := 20.0          # leaving mid-fight leaves you standing there this long
const DECAY_SECS := 259200.0  # unclaimed buildings last three days

var world := WorldGen.new()
var region: Vector2i
var ox: float
var oz: float
var file := ""
var secret := OS.get_environment("OGAME_SECRET")
var pub := Link.new()
var up := Link.new()

var players := {}   # pid -> state + {pid, name, epoch, leaving, ...} (owned here)
var guests := {}    # pid -> {peer, x, y, z}  everyone connected, owned here or not
var peers := {}     # peer -> pid
var claims := {}
var ally := {}      # pid -> [alliance id, name]

# saved with the region
var structs := {}
var nodes := {}     # "cx,cz,i" -> {hp, until}
var sites := {}     # q -> landmark puzzle state
var found_by := ""
var next_id := 1
var dirty := false

var lms := {}       # q -> {site, def}
var mobs := {}
var chunk_nodes := {}
var clock := 0.0
var idle := 0.0
var frame := 0
var peaceful := false
var trust := false
var answered := false
var settled := false  # claims were checked against what really stands here
var away := 0.0     # seconds this region was asleep; decay waits until claims are known

func _ready() -> void:
	Engine.max_fps = 60
	var a := Args.parse()
	region = Vector2i(int(a.region[0]), int(a.region[1]))
	ox = float(region.x) * Cfg.REGION
	oz = float(region.y) * Cfg.REGION
	peaceful = a.has("peaceful")
	trust = a.has("trust-clients")
	file = Args.one(a, "data", "user://world") + "/regions/%d_%d.dat" % [region.x, region.y]
	for lm: Dictionary in world.landmarks(region):
		lms[lm.q] = {"site": lm, "def": LandmarkGen.build(lm)}
	_load()
	if pub.listen(int(Args.one(a, "port", "0"))) != OK or up.dial("127.0.0.1", int(Args.one(a, "coord", "0"))) != OK:
		push_error("region %s could not open its ports" % region)
		get_tree().quit(1)
		return
	pub.message.connect(_client_msg)
	pub.closed.connect(_client_gone)
	up.message.connect(_coord_msg)
	up.opened.connect(func(_p: int) -> void: up.send(1, ["ready", secret, region.x, region.y]))

func _load() -> void:
	var s := Store.load_file(file)
	if s:
		structs = s.structs; nodes = s.nodes; sites = s.sites; found_by = s.found_by; next_id = s.next_id
		away = Time.get_unix_time_from_system() - s.at
	for q: int in lms:
		if not sites.has(q):
			sites[q] = _fresh_site(q)

func _fresh_site(q: int) -> Dictionary:
	var st := LandmarkGen.init_state(lms[q].def)
	st["dead"] = []
	return st

func _save() -> void:
	if dirty and Store.save(file, {"structs": structs, "nodes": nodes, "sites": sites, "found_by": found_by, "next_id": next_id, "at": Time.get_unix_time_from_system()}):
		dirty = false

func _process(dt: float) -> void:
	pub.poll()
	if not up.poll():  # the coordinator is gone: keep what we have and stop
		_save()
		get_tree().quit()
		return
	clock += dt
	if clock >= TICK:
		clock = minf(clock - TICK, TICK)
		_tick()

func _tick() -> void:
	frame += 1
	var now := Time.get_unix_time_from_system()
	for p: Dictionary in players.values():
		_tick_player(p, now)
	_tick_mobs(now)
	_send_entities()
	if frame % 10 == 0:
		_tick_second(now)
	if frame % 50 == 0:
		_save()
		for p: Dictionary in players.values():
			if not p.leaving:
				up.send(1, ["save", p.pid, p.epoch, _state(p)])
	if frame % 600 == 0:
		_decay(60.0)

func _tick_second(now: float) -> void:
	idle = 0.0 if players or guests else idle + 1.0
	if idle >= IDLE_QUIT:
		idle = 0.0
		up.send(1, ["idle"])
	if frame % 20 == 0 and players:
		up.send(1, ["pos", players.values().map(func(p: Dictionary) -> Array: return [p.pid, p.x, p.z])], false)
	for k: String in nodes.keys():
		if nodes[k].until > 0.0 and now >= nodes[k].until:
			if _built_over(_node(k)):
				nodes[k].until = now + 300.0
				continue
			nodes.erase(k)
			dirty = true
			_all(["node", k, true])
	for q: int in sites:
		if sites[q].t > 0.0 and now - sites[q].t > SITE_RESET and not _anyone_near(lms[q].site.x, lms[q].site.z, 130.0):
			sites[q] = _fresh_site(q)
			dirty = true
			_all(["site", q, sites[q]])
	_populate(now)

## Trees and rocks never grow back through someone's floor.
func _built_over(n: Dictionary) -> bool:
	if n.is_empty():
		return false
	for s: Dictionary in structs.values():
		if s.t != "pack":
			var at := Building.pos(s)
			if absf(at[0] - n.x) < 3.5 and absf(at[2] - n.z) < 3.5:
				return true
	return false

# ---------------------------------------------------------------- links

func _all(msg: Array) -> void:
	for peer: int in peers:
		pub.send(peer, msg)

func _client_gone(peer: int) -> void:
	var pid: int = peers.get(peer, 0)
	peers.erase(peer)
	if guests.has(pid) and guests[pid].peer == peer:
		guests.erase(pid)

func _client_msg(peer: int, m: Array) -> void:
	if m[0] == "hello":
		if not Link.ok(m, [TYPE_INT, TYPE_INT, TYPE_PACKED_BYTE_ARRAY]):
			return
		var good := Crypto.new().constant_time_compare(preload("res://server/coordinator.gd").ticket(secret, m[1], m[2]), m[3])
		if not good or m[2] < Time.get_unix_time_from_system():
			pub.kick(peer)
			return
		if guests.has(m[1]):  # signed in from somewhere else: the old link loses its say
			peers.erase(guests[m[1]].peer)
		peers[peer] = m[1]
		guests[m[1]] = {"peer": peer, "x": INF, "y": 0.0, "z": INF}
		pub.send(peer, ["snap", _public_structs(), nodes.keys().filter(func(k: String) -> bool: return nodes[k].until > 0.0), sites, found_by, _names()])
		if players.has(m[1]):
			players[m[1]].lone = 0.0
			_own(players[m[1]])
		return
	var pid: int = peers.get(peer, 0)
	if pid == 0 or not guests.has(pid):
		return
	match m[0]:
		"mv":  # x, y, z, yaw, anim
			if not Link.ok(m, [TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT]):
				return
			var g: Dictionary = guests[pid]
			g.x = float(m[1]); g.y = float(m[2]); g.z = float(m[3])
			if players.has(pid):
				var p: Dictionary = players[pid]
				_move(p, g.x, g.y, g.z, m[4], m[5])
				g.x = p.x; g.y = p.y; g.z = p.z  # believe what was checked, not what was claimed
		"act":  # seq, name, args
			if not Link.ok(m, [TYPE_INT, TYPE_STRING, TYPE_ARRAY]):
				return
			if not players.has(pid) or players[pid].leaving:
				pub.send(peer, ["res", m[1], false, "~"])  # not mine: ask the new owner
				return
			_act(players[pid], m[1], m[2], m[3])

func _coord_msg(_peer: int, m: Array) -> void:
	match m[0]:
		"realm":
			claims = m[1]
			ally = m[2]
			if not settled:
				settled = true
				_settle_claims()
			if away > 0.0:
				_decay(away)
				away = 0.0
			_all(["names", _names()])
		"look":  # changed at the title screen
			if players.has(m[1]):
				players[m[1]].look = m[2]
				_all(["names", _names(m[1])])
		"adopt":  # pid, epoch, name, state, look
			var p: Dictionary = m[4].duplicate(true)
			p.merge({"gear": {}})  # saved before clothes existed
			p.merge({"pid": m[1], "epoch": m[2], "name": m[3], "look": m[5], "leaving": false, "anim": 0, "allow": 20.0, "allow_y": 12.0, "moved": Time.get_ticks_msec(), "swing": 0, "dirty": true, "gone": false, "corr": 0, "blow": 0.0, "lone": 0.0}, true)
			players[m[1]] = p
			up.send(1, ["adopted", m[1], m[2]])
			if found_by == "":
				found_by = p.name
				dirty = true
				if region != Vector2i.ZERO:
					up.send(1, ["news", "%s discovered %s" % [p.name, Names.region(world, region)]])
			_all(["names", _names(p.pid)])
			_own(p)
			if p.get("waking", false):
				_wake(p)
		"drop":
			if players.has(m[1]) and players[m[1]].epoch == m[2]:
				players.erase(m[1])
		"keep":
			if players.has(m[1]):
				players[m[1]].epoch = m[2]
				players[m[1]].leaving = false
		"gone":
			if players.has(m[1]) and not players[m[1]].leaving:
				var p: Dictionary = players[m[1]]
				var now := Time.get_unix_time_from_system()
				if not p.dead and now - p.blow < LINGER:
					p.lone = now + LINGER
					p.anim = 0
				else:
					_release(p)
		"world":
			var op: Dictionary = m[1]
			var fx := _world(op)
			fx["seq"] = op.seq
			up.send(1, ["pfx", op.by.pid, fx])
		"pfx":
			if players.has(m[1]) and not players[m[1]].leaving:
				_apply(players[m[1]], m[2])
			else:  # crossed over while this was on its way: the coordinator knows where to
				up.send(1, m)
		"quit":
			_save()
			up.close()
			pub.close()
			get_tree().quit()

func _release(p: Dictionary) -> void:
	up.send(1, ["release", p.pid, p.epoch, _state(p)])
	players.erase(p.pid)

## After a crash the last few seconds are gone here but not in the coordinator's list of claims.
func _settle_claims() -> void:
	for k: String in claims.keys():
		var part := k.split(",")
		if part.size() == 3 and part[0] == str(region.x) and part[1] == str(region.y) and not structs.has(part[2]):
			up.send(1, ["unclaim", k])
			claims.erase(k)
	for id: String in structs:
		var s: Dictionary = structs[id]
		var k := "%d,%d,%s" % [region.x, region.y, id]
		if s.t == "totem" and not claims.has(k):
			up.send(1, ["claim", k, s.x, s.z, s.owner])
			claims[k] = {"x": s.x, "z": s.z, "owner": s.owner}

## Who is here, or only the one who just arrived.
func _names(only := 0) -> Dictionary:
	var out := {}
	for p: Dictionary in [players[only]] if only else players.values():
		out[p.pid] = [p.name, ally.get(p.pid, [0, ""])[1], p.look]
	return out

func _public(id: String) -> Dictionary:
	var s: Dictionary = structs[id].duplicate()
	s.erase("inv")
	return s

func _public_structs() -> Dictionary:
	var out := {}
	for id: String in structs:
		out[id] = _public(id)
	return out

# ---------------------------------------------------------------- players

const BARE := 13.0  ## how warm mild daylight feels on bare skin
const RUNTIME := ["look", "pid", "epoch", "name", "leaving", "anim", "allow", "allow_y", "moved", "swing", "dirty", "gone", "corr", "blow", "lone"]

func _state(p: Dictionary) -> Dictionary:
	var s := p.duplicate(true)
	for k: String in RUNTIME:
		s.erase(k)
	return s

func _own(p: Dictionary) -> void:
	p.dirty = true
	if guests.has(p.pid):
		pub.send(guests[p.pid].peer, ["own", p.epoch, p.x, p.y, p.z])

func _tell(p: Dictionary, msg: Array) -> void:
	if guests.has(p.pid):
		pub.send(guests[p.pid].peer, msg)

func _move(p: Dictionary, x: float, y: float, z: float, yaw: float, anim: int) -> void:
	if p.leaving or p.dead:
		return
	var now := Time.get_ticks_msec()
	var dt := minf((now - p.moved) / 1000.0, 1.0)
	p.moved = now
	p.allow = minf(p.allow + dt * 13.5, 20.0)
	p.allow_y = minf(p.allow_y + dt * 9.0, 14.0)
	var d := Vector2(x - p.x, z - p.z).length()
	var rise := maxf(y - p.y, 0.0)
	if not trust and (d > p.allow or rise > p.allow_y or y < world.height(x, z) - 3.0):
		if now - p.corr > 400:
			p.corr = now
			_tell(p, ["corr", p.x, p.y, p.z])
		return
	p.allow -= d
	p.allow_y -= rise
	p.x = x; p.y = y; p.z = z; p.yaw = yaw; p.anim = anim
	if Cfg.outside(region, x, z) > Cfg.HANDOFF_MARGIN:
		_hand_off(p)

func _hand_off(p: Dictionary) -> void:
	p.leaving = true
	up.send(1, ["handoff", p.pid, p.epoch, _state(p), Cfg.region_of(p.x, p.z)])

func _teleport(p: Dictionary, x: float, y: float, z: float) -> void:
	p.x = x; p.y = y; p.z = z
	p.allow = 5.0
	if Cfg.region_of(x, z) != region:
		_hand_off(p)
	else:
		_own(p)

## Someone respawning at a bed finds out here, where the bed stood, whether it still does.
func _wake(p: Dictionary) -> void:
	p.erase("waking")
	for s: Dictionary in structs.values():
		if s.t == "bed" and s.owner == p.pid and Vector3(s.x - p.bed[0], s.h - p.bed[1], s.z - p.bed[2]).length() < 0.5:
			return
	p.bed = null
	_tell(p, ["toast", "Your bedroll is gone"])
	_teleport(p, Cfg.SPAWN.x, world.height(Cfg.SPAWN.x, Cfg.SPAWN.y) + 0.5, Cfg.SPAWN.y)

func _tick_player(p: Dictionary, now: float) -> void:
	if p.lone > 0.0 and now >= p.lone:
		_release(p)
		return
	if p.held != "" and not p.inv.has(p.held):  # stored, broken or used up
		p.held = ""
		p.dirty = true
	if p.dirty and frame % 2 == 0:
		p.dirty = false
		_tell(p, ["me", {"hp": p.hp, "max_hp": p.max_hp, "hunger": p.hunger, "stam": p.stam, "inv": p.inv, "gear": p.gear, "wear": p.wear, "held": p.held, "towers": p.towers, "seen": p.seen, "dead": p.dead, "temp": p.get("temp", 15.0), "bed": p.bed}])
	if not p.dead and not p.leaving and (frame + p.pid) % 5 == 0 and world.in_lava(p.x, p.y, p.z):
		_hurt(p, 14.0, "the fire")
	if p.dead or p.leaving or (frame + p.pid) % 30 != 0:
		return
	# every three seconds
	var key := [region.x, region.y]
	if key not in p.seen and Cfg.outside(region, p.x, p.z) == 0.0:
		p.seen.append(key)
	p.hunger = maxf(p.hunger - 0.12, 0.0)
	var h := world.height(p.x, p.z)
	var t := BARE + world.climate(p.x, p.z).x * 28.0 - maxf(h - 40.0, 0.0) * 0.14 + WorldGen.ashen(world.climate(p.x, p.z)) * 18.0
	if Cfg.is_night(Cfg.day_time(now)):
		t -= 9.0
	t += Items.total(p.gear, "warm")
	if p.held == "torch": t += 6.0
	if p.warm > now: t += 20.0
	if _station(p, "campfire", 8.0): t += 30.0
	p["temp"] = t
	if p.hunger <= 0.0:
		_hurt(p, 2.0, "hunger")
	elif t < 0.0:
		_hurt(p, 3.0, "the cold")
	elif p.hunger > 25.0:
		p.hp = minf(p.hp + 2.0, p.max_hp)
	p.dirty = true

## A blow is softened by armour. Hunger, cold, fire and falls are not.
func _hurt(p: Dictionary, dmg: float, by: String, blow := false) -> void:
	if p.dead or p.leaving:
		return
	if blow:
		dmg *= 1.0 - Items.total(p.gear, "armour") / 100.0
	p.hp -= dmg
	p.dirty = true
	_tell(p, ["ouch", dmg])
	if p.hp > 0.0:
		return
	p.hp = 0.0
	p.dead = true
	# everything stays where you fell, down to the shirt
	var drop: Dictionary = p.inv
	for item: String in p.gear.values():
		Items.give(drop, {item: 1})
	p.inv = {}
	p.gear = {}
	p.wear = {}
	p.held = ""
	if drop:
		_drop_pack(p.x, p.y, p.z, drop, p.pid, p.name)
	up.send(1, ["news", "%s was slain by %s" % [p.name, by] if by not in ["hunger", "the cold", "a fall", "the deep", "the fire"] else "%s was taken by %s" % [p.name, by]])

func _drop_pack(x: float, y: float, z: float, inv: Dictionary, owner: int, who: String) -> void:
	_put_struct("d:%d" % next_id, {"t": "pack", "x": x, "h": y, "z": z, "yaw": 0.0, "hp": 1e9, "owner": owner, "by": who, "inv": inv, "at": Time.get_unix_time_from_system()})
	next_id += 1

func _friend(a: int, b: int) -> bool:
	return a == b or (ally.has(a) and ally.has(b) and ally[a][0] == ally[b][0])

func _claim_at(x: float, z: float, r := Cfg.CLAIM_R) -> Array:
	var out := []
	for c: Dictionary in claims.values():
		if Vector2(c.x - x, c.z - z).length() < r:
			out.append(c)
	return out

func _station(p: Dictionary, t: String, r := 5.0) -> bool:
	for s: Dictionary in structs.values():
		if s.t == t and Vector3(s.x - p.x, s.h - p.y, s.z - p.z).length() < r:
			return true
	return false

# ---------------------------------------------------------------- actions, player side

func _res(p: Dictionary, seq: int, good: bool, text := "") -> void:
	answered = true
	_tell(p, ["res", seq, good, text])

func _tool(p: Dictionary) -> Dictionary:
	return Items.DEF.get(p.held, {}) if p.inv.get(p.held, 0) > 0 else {}

func _args(a: Array, types: Array) -> bool:
	return Link.ok([""] + a, types)

## Every request gets exactly one answer, or the client would wait for it forever.
func _act(p: Dictionary, seq: int, name_: String, a: Array) -> void:
	answered = false
	_do(p, seq, name_, a)
	if not answered:
		_res(p, seq, false)

func _do(p: Dictionary, seq: int, name_: String, a: Array) -> void:
	if p.dead and name_ != "respawn":
		_res(p, seq, false, "")
		return
	match name_:
		"hit":  # kind, rx, rz, id
			var now := Time.get_ticks_msec()
			if not _args(a, [TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_STRING]) or now - p.swing < 320:
				_res(p, seq, false)
				return
			p.swing = now
			var t := _tool(p)
			_send_op(p, seq, Vector2i(a[1], a[2]), "hit", {"kind": a[0], "id": a[3], "dmg": t.get("dmg", 5), "chop": t.get("chop", 1), "mine": t.get("mine", 1), "tool": p.held if t else ""})
		"build":  # type, gx, gz, e, y   or   type, x, h, z, yaw
			if a.size() != 5 or not a[0] is String or not Items.BUILD.has(a[0]):
				return
			var def: Dictionary = Items.BUILD[a[0]]
			var piece := {}
			if def.has("deploy"):
				if not _args(a, [TYPE_STRING, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT, TYPE_FLOAT]):
					return
				piece = {"t": a[0], "x": float(a[1]), "h": float(a[2]), "z": float(a[3]), "yaw": float(a[4])}
			else:
				if not _args(a, [TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT]) or a[3] < 0 or a[3] > 3:
					return
				piece = {"t": a[0], "gx": a[1], "gz": a[2], "e": a[3], "y": a[4]}
				if a[0] in Building.WALLS and a[3] > 1:
					return
			if not Items.has(p.inv, def.cost):
				_res(p, seq, false, "Needs " + Items.label(def.cost))
				return
			Items.take(p.inv, def.cost)
			p.dirty = true
			var at := Building.pos(piece)
			# a wall on a region line belongs to the cell it is keyed by
			var r := Cfg.region_of(at[0] + 0.01, at[2] + 0.01)
			_send_op(p, seq, r, "build", {"piece": piece, "refund": def.cost})
		"demolish", "upgrade":  # rx, rz, id
			if not _args(a, [TYPE_INT, TYPE_INT, TYPE_STRING]):
				return
			var d := {"id": a[2]}
			if name_ == "upgrade":
				if not Items.has(p.inv, {"stone": 6}):
					_res(p, seq, false, "Needs 6 Stone")
					return
				Items.take(p.inv, {"stone": 6})
				p.dirty = true
				d["refund"] = {"stone": 6}
			_send_op(p, seq, Vector2i(a[0], a[1]), name_, d)
		"use":  # rx, rz, site, element
			if _args(a, [TYPE_INT, TYPE_INT, TYPE_INT, TYPE_INT]):
				_send_op(p, seq, Vector2i(a[0], a[1]), "use", {"q": a[2], "i": a[3]})
		"open":  # rx, rz, id
			if _args(a, [TYPE_INT, TYPE_INT, TYPE_STRING]):
				_send_op(p, seq, Vector2i(a[0], a[1]), "open", {"id": a[2]})
		"stash":  # rx, rz, id, item, n   (n > 0 puts in, n < 0 takes out)
			if not _args(a, [TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_STRING, TYPE_INT]) or not Items.DEF.has(a[3]) or absi(a[4]) > 9999 or a[4] == 0:
				return
			var d := {"id": a[2], "item": a[3], "n": a[4]}
			if a[4] > 0:
				if not Items.has(p.inv, {a[3]: a[4]}):
					_res(p, seq, false)
					return
				Items.take(p.inv, {a[3]: a[4]})
				p.dirty = true
				d["refund"] = {a[3]: a[4]}
			_send_op(p, seq, Vector2i(a[0], a[1]), "stash", d)
		"craft":
			if not _args(a, [TYPE_INT]) or a[0] < 0 or a[0] >= Items.RECIPES.size():
				return
			var r: Dictionary = Items.RECIPES[a[0]]
			if r.has("at") and not _station(p, r.at):
				_res(p, seq, false, "Stand near a " + Items.BUILD[r.at].name.to_lower())
			elif not Items.has(p.inv, r.cost):
				_res(p, seq, false, "Needs " + Items.label(r.cost))
			else:
				Items.take(p.inv, r.cost)
				Items.give(p.inv, {r.out: r.n})
				p.dirty = true
				_res(p, seq, true, "Made " + Items.DEF[r.out].name)
		"eat":
			if not _args(a, [TYPE_STRING]) or not p.inv.has(a[0]):
				return
			var it: Dictionary = Items.DEF[a[0]]
			if it.get("use") == "core":
				p.max_hp += 20.0
				p.hp = p.max_hp
				p.stam += 20.0
			elif it.has("food"):
				p.hunger = minf(p.hunger + it.food, 100.0)
				p.hp = minf(p.hp + it.get("heal", 0), p.max_hp)
				if it.has("warm"):
					p.warm = Time.get_unix_time_from_system() + it.warm
			else:
				return
			Items.take(p.inv, {a[0]: 1})
			p.dirty = true
			_res(p, seq, true, it.name)
		"hold":
			if _args(a, [TYPE_STRING]) and (a[0] == "" or p.inv.has(a[0]) and Items.DEF[a[0]].has("dmg")):
				p.held = a[0]
				p.dirty = true
				_res(p, seq, true)
		"wear":  # item: put it on, swapping with whatever was there
			if not _args(a, [TYPE_STRING]) or not p.inv.has(a[0]) or not Items.DEF[a[0]].has("slot"):
				return
			var slot: String = Items.DEF[a[0]].slot
			Items.take(p.inv, {a[0]: 1})
			if p.gear.has(slot):
				Items.give(p.inv, {p.gear[slot]: 1})
			p.gear[slot] = a[0]
			p.dirty = true
			_res(p, seq, true)
		"strip":  # slot
			if not _args(a, [TYPE_STRING]) or not p.gear.has(a[0]):
				return
			Items.give(p.inv, {p.gear[a[0]]: 1})
			p.gear.erase(a[0])
			p.dirty = true
			_res(p, seq, true)
		"fall":
			if _args(a, [TYPE_FLOAT]) and a[0] > 0.0:
				_hurt(p, minf(a[0], 500.0), "a fall")
		"drown":
			_hurt(p, 20.0, "the deep")
		"respawn":
			if not p.dead:
				return
			p.dead = false
			p.hp = p.max_hp
			p.hunger = maxf(p.hunger, 60.0)
			p.dirty = true
			if p.bed != null:
				p.waking = true
				_teleport(p, p.bed[0], p.bed[1] + 0.6, p.bed[2])
				if not p.leaving:
					_wake(p)
			else:
				_teleport(p, Cfg.SPAWN.x, world.height(Cfg.SPAWN.x, Cfg.SPAWN.y) + 0.5, Cfg.SPAWN.y)
		"travel":
			if not _args(a, [TYPE_INT, TYPE_INT]) or [a[0], a[1]] not in p.towers:
				return
			for lm: Dictionary in world.landmarks(Vector2i(a[0], a[1])):
				if lm.type == "tower":
					var e: Dictionary = LandmarkGen.build(lm).elems[0]
					_teleport(p, lm.x + e.p.x, lm.y + e.p.y + 0.3, lm.z + e.p.z + 0.6)
			_res(p, seq, true)

func _send_op(p: Dictionary, seq: int, to: Vector2i, act: String, d: Dictionary) -> void:
	answered = true  # now or when the other server replies
	var op := {"act": act, "seq": seq, "by": {"pid": p.pid, "name": p.name, "x": p.x, "y": p.y, "z": p.z}, "d": d}
	if to == region:
		var fx := _world(op)
		fx["seq"] = seq
		_apply(p, fx)
	elif absi(to.x - region.x) <= 1 and absi(to.y - region.y) <= 1:
		up.send(1, ["world", to, op])
	else:
		_apply(p, {"seq": seq, "ok": false, "give": d.get("refund", {})})

## Lands an outcome on a player we own.
func _apply(p: Dictionary, fx: Dictionary) -> void:
	if fx.has("give") and fx.give:
		Items.give(p.inv, fx.give)
		if fx.get("ok", false):
			_tell(p, ["got", fx.give])
	if fx.has("wear") and p.inv.has(fx.wear):
		p.wear[fx.wear] = p.wear.get(fx.wear, 0) + 1
		if p.wear[fx.wear] >= Items.DEF[fx.wear].get("dur", 100):
			p.wear.erase(fx.wear)
			Items.take(p.inv, {fx.wear: 1})
			_tell(p, ["toast", "Your %s broke" % Items.DEF[fx.wear].name.to_lower()])
	if fx.has("tower") and fx.tower not in p.towers:
		p.towers.append(fx.tower)
	if fx.has("bed"):
		p.bed = fx.bed
	if fx.has("open"):
		_tell(p, ["box", fx.rx, fx.rz, fx.id, fx.open])
	if fx.has("hurt"):
		_hurt(p, fx.hurt, fx.get("from", "something"), true)
	p.dirty = true
	if fx.has("seq"):
		_res(p, fx.seq, fx.get("ok", false), fx.get("msg", ""))

# ---------------------------------------------------------------- actions, world side

func _near(by: Dictionary, x: float, y: float, z: float, r := Cfg.REACH) -> bool:
	return Vector3(by.x - x, by.y - y, by.z - z).length() <= r

func _no(why := "", d := {}) -> Dictionary:
	return {"ok": false, "msg": why, "give": d.get("refund", {})}

func _world(op: Dictionary) -> Dictionary:
	var by: Dictionary = op.by
	var d: Dictionary = op.d
	match op.act:
		"hit":
			match d.kind:
				"node": return _hit_node(by, d)
				"mob": return _hit_mob(by, d)
				"player": return _hit_player(by, d)
				"struct": return _hit_struct(by, d)
		"build": return _build(by, d)
		"use": return _use(by, d)
	# the rest act on an existing structure
	var s: Dictionary = structs.get(d.get("id", ""), {})
	if not s:
		return _no("", d)
	var at := Building.pos(s)
	if not _near(by, at[0], at[1], at[2], Cfg.REACH + 2.5):
		return _no("Too far away", d)
	var mine := _friend(s.owner, by.pid)
	match op.act:
		"demolish":
			if not mine or s.t == "pack":
				return _no("That isn't yours")
			var back := {}
			for k: String in Items.BUILD[s.t].cost:
				back[k] = Items.BUILD[s.t].cost[k] / 2
			_break(d.id)
			return {"ok": true, "give": back}
		"upgrade":
			if not mine or s.t not in Items.GRID or s.get("mat", 0) == 1:
				return _no("", d)
			s["mat"] = 1
			s.hp = Items.BUILD[s.t].hp * 3.0
			_put_struct(d.id, s)
			return {"ok": true, "msg": "Reinforced with stone"}
		"open":
			if s.t == "bed":
				if s.owner != by.pid:
					return _no("Someone else's bedroll")
				return {"ok": true, "msg": "You will wake here", "bed": [s.x, s.h, s.z]}
			if not s.has("inv"):
				return _no()
			if not mine and s.t != "pack":
				return _no("Locked")
			return {"ok": true, "open": s.inv, "id": d.id, "rx": region.x, "rz": region.y}
		"stash":
			if not s.has("inv") or (not mine and s.t != "pack"):
				return _no("Locked", d)
			var fx := {"ok": true}
			if d.n > 0:
				Items.give(s.inv, {d.item: d.n})
			else:
				var n := mini(-d.n, s.inv.get(d.item, 0))
				if n <= 0:
					return _no()
				Items.take(s.inv, {d.item: n})
				fx["give"] = {d.item: n}
			dirty = true
			fx.merge({"open": s.inv.duplicate(), "id": d.id, "rx": region.x, "rz": region.y})
			if s.t == "pack" and s.inv.is_empty():
				_drop_struct(d.id)
			return fx
	return _no("", d)

func _node(id: String) -> Dictionary:
	var c := id.split(",")
	if c.size() != 3 or not (c[0].is_valid_int() and c[1].is_valid_int() and c[2].is_valid_int()):
		return {}
	var k := Vector2i(int(c[0]), int(c[1]))
	if Cfg.region_of(k.x * 64.0 + 1, k.y * 64.0 + 1) != region:
		return {}
	if not chunk_nodes.has(k):
		chunk_nodes[k] = {}
		for n: Dictionary in world.nodes(k.x, k.y):
			chunk_nodes[k][n.i] = n
	return chunk_nodes[k].get(int(c[2]), {})

func _hit_node(by: Dictionary, d: Dictionary) -> Dictionary:
	var n := _node(d.id)
	if not n or not _near(by, n.x, n.y + 1, n.z, Cfg.REACH + 1.0):
		return _no()
	var def: Dictionary = Items.NODES[n.kind]
	var st: Dictionary = nodes.get(d.id, {"hp": def.hp, "until": 0.0})
	if st.until > 0.0:
		return _no()
	var power: int = d.get(def.get("tool", ""), 1)
	if def.has("must") and power < 2:
		return _no("You need a pick")
	power = mini(power, st.hp)
	st.hp -= power
	var gain := {}
	for k: String in def.drop:
		gain[k] = def.drop[k] * power
	if st.hp <= 0:
		st.until = Time.get_unix_time_from_system() + def.back
		_all(["node", d.id, false])
	nodes[d.id] = st
	dirty = true
	_all(["thud", n.x, n.y + 1.0, n.z, def.get("tool", "")])
	var fx := {"ok": true, "give": gain}
	if d.tool != "" and def.has("tool"):
		fx["wear"] = d.tool
	return fx

func _hit_player(by: Dictionary, d: Dictionary) -> Dictionary:
	var p: Dictionary = players.get(int(d.id), {})
	if not p or p.pid == by.pid or p.dead or not _near(by, p.x, p.y, p.z, 4.0):
		return _no()
	if _friend(p.pid, by.pid):
		return _no("They are your ally")
	if minf(Cfg.from_spawn(p.x, p.z), Cfg.from_spawn(by.x, by.z)) < Cfg.PEACE:
		return _no("Dawnrest is a place of peace")
	p.blow = Time.get_unix_time_from_system()
	_hurt(p, d.dmg, by.name, true)
	_all(["thud", p.x, p.y + 1.0, p.z, "flesh"])
	return {"ok": true, "wear": d.tool}

func _hit_struct(by: Dictionary, d: Dictionary) -> Dictionary:
	var s: Dictionary = structs.get(d.id, {})
	if not s or s.t == "pack":
		return _no()
	var at := Building.pos(s)
	if not _near(by, at[0], at[1], at[2], Cfg.REACH + 1.5):
		return _no()
	s.hp -= d.dmg * (0.4 if s.get("mat", 0) == 1 and d.mine < 2 else 1.0)
	dirty = true
	_all(["thud", at[0], at[1] + 1.0, at[2], "chop"])
	if s.hp <= 0.0:
		_break(d.id)
	return {"ok": true, "wear": d.tool}

func _build(by: Dictionary, d: Dictionary) -> Dictionary:
	var p: Dictionary = d.piece
	var at := Building.pos(p)
	if not _near(by, at[0], at[1], at[2], 11.0):
		return _no("Too far away", d)
	if Cfg.from_spawn(at[0], at[2]) < Cfg.COMMONS:
		return _no("Dawnrest belongs to everyone: build a little further out", d)
	for lm: Dictionary in world.landmarks(region):
		if Vector2(at[0] - lm.x, at[2] - lm.z).length() < lm.r + 5.0:
			return _no("The ancient ground refuses you", d)
	for c: Dictionary in _claim_at(at[0], at[2], Cfg.CLAIM_R * (2.0 if p.t == "totem" else 1.0)):
		if not _friend(c.owner, by.pid):
			return _no("This land is claimed", d)
	var id := ""
	var ground := world.height(at[0], at[2])
	if p.has("x"):
		if p.t == "totem" and _claim_at(p.x, p.z, 10.0):
			return _no("Already claimed", d)
		var ok := absf(p.h - ground) < 0.8
		var gx := floori(p.x / Cfg.CELL)
		var gz := floori(p.z / Cfg.CELL)
		for dy in [-1, 0, 1]:
			ok = ok or Building._deck(structs, gx, gz, roundi(p.h * 2.0) + dy)
		if not ok or ground < 0.3:
			return _no("Needs solid ground", d)
		id = "d:%d" % next_id
		next_id += 1
		if p.t == "chest":
			p["inv"] = {}
		if p.t == "totem":
			up.send(1, ["claim", "%d,%d,%s" % [region.x, region.y, id], p.x, p.z, by.pid])
			claims["%d,%d,%s" % [region.x, region.y, id]] = {"x": p.x, "z": p.z, "owner": by.pid}
	else:
		if Building.on_border(p.gx, p.gz):
			return _no("A ley line runs here: build a few steps away", d)
		id = Building.key(p.t, p.gx, p.gz, p.e, p.y)
		if structs.has(id):
			return _no("Something is already there", d)
		if not Building.supported(structs, p, ground):
			return _no("Nothing holds it up", d)
	p["hp"] = float(Items.BUILD[p.t].hp)
	p["owner"] = by.pid
	p["by"] = by.name
	_put_struct(id, p)
	return {"ok": true}

func _put_struct(id: String, s: Dictionary) -> void:
	structs[id] = s
	dirty = true
	_all(["st", id, _public(id)])

func _drop_struct(id: String) -> void:
	var s: Dictionary = structs[id]
	structs.erase(id)
	dirty = true
	_all(["sd", id])
	if s.t == "totem":
		up.send(1, ["unclaim", "%d,%d,%s" % [region.x, region.y, id]])
	if s.has("inv") and s.t != "pack" and s.inv:
		_drop_pack(s.x, s.h, s.z, s.inv, 0, s.by)

## Removes a piece, then everything that was resting on it.
func _break(id: String) -> void:
	_drop_struct(id)
	var again := true
	while again:
		again = false
		for k: String in structs.keys():
			var s: Dictionary = structs[k]
			if s.has("gx") and s.t != "foundation" and not Building.supported(structs, s, 0.0):
				_drop_struct(k)
				again = true

func _decay(secs: float) -> void:
	var now := Time.get_unix_time_from_system()
	for id: String in structs.keys():
		if not structs.has(id):
			continue
		var s: Dictionary = structs[id]
		if s.t == "pack":
			if now - s.at > 3600.0:
				_drop_struct(id)
			continue
		var at := Building.pos(s)
		if s.t == "totem" or _claim_at(at[0], at[2]):
			continue
		s.hp -= Items.BUILD[s.t].hp * secs / DECAY_SECS
		dirty = true
		if s.hp <= 0.0:
			_break(id)

func _use(by: Dictionary, d: Dictionary) -> Dictionary:
	if not lms.has(d.q) or d.i < 0 or d.i >= lms[d.q].def.elems.size():
		return _no()
	var site: Dictionary = lms[d.q].site
	var def: Dictionary = lms[d.q].def
	var st: Dictionary = sites[d.q]
	var e: Dictionary = def.elems[d.i]
	if not _near(by, site.x + e.p.x, site.y + e.p.y, site.z + e.p.z, 4.5):
		return _no()
	if not LandmarkGen.reachable(st, e):
		return _no("Sealed")
	if e.type == "beacon":
		return {"ok": true, "msg": "The tower remembers you. Travel here from the map.", "tower": [region.x, region.y]}
	if e.type == "chest":
		if d.i in st.open:
			return _no("Empty")
		if e.has("clear") and st.dead.size() < def.mobs.size():
			return _no("Defeat the camp first")
		st.open.append(d.i)
		_touch(d.q)
		if e.loot == "vault":
			up.send(1, ["news", "%s opened the vault of %s" % [by.name, Names.region(world, region)]])
		return {"ok": true, "give": Items.LOOT[e.loot].duplicate()}
	var r := LandmarkGen.press(def, st, e)
	if r == "":
		return _no()
	_touch(d.q)
	return {"ok": true, "msg": {"step": "", "wrong": "The stones fall silent", "solved": "Something opens"}[r]}

func _touch(q: int) -> void:
	sites[q].t = Time.get_unix_time_from_system()
	dirty = true
	_all(["site", q, sites[q]])

# ---------------------------------------------------------------- creatures

func _anyone_near(x: float, z: float, r: float) -> bool:
	for g: Dictionary in guests.values():
		if Vector2(g.x - x, g.z - z).length() < r:
			return true
	return false

func _spawn(kind: String, x: float, y: float, z: float, extra := {}) -> void:
	var m := {"id": next_id, "kind": kind, "x": x, "y": y, "z": z, "hx": x, "hz": z, "yaw": randf() * TAU, "hp": float(Items.MOBS[kind].hp), "act": 0, "goal": null, "wait": randf() * 4.0, "foe": 0, "cd": 0.0, "leash": 45.0, "poise": 0.0, "push": Vector2.ZERO}
	m.merge(extra, true)
	mobs[next_id] = m
	next_id += 1

func _populate(now: float) -> void:
	# guards of a site stand up when someone approaches
	for q: int in lms:
		var site: Dictionary = lms[q].site
		var def: Dictionary = lms[q].def
		if def.mobs and _anyone_near(site.x, site.z, 100.0):
			var have := {}
			for m: Dictionary in mobs.values():
				if m.get("q", -1) == q:
					have[m.k] = true
			for k in def.mobs.size():
				if k not in sites[q].dead and not have.has(k):
					var g: Dictionary = def.mobs[k]
					_spawn(g.kind, site.x + g.p.x, site.y + g.p.y, site.z + g.p.z, {"q": q, "k": k, "leash": g.leash})
	for id: int in mobs.keys():
		if not _anyone_near(mobs[id].x, mobs[id].z, 150.0):
			mobs.erase(id)
	# wildlife around each player
	var night := Cfg.is_night(Cfg.day_time(now))
	for p: Dictionary in players.values():
		var near := 0
		for m: Dictionary in mobs.values():
			if not m.has("q") and Vector2(m.x - p.x, m.z - p.z).length() < 110.0:
				near += 1
		if near >= 7 or randf() > 0.35:
			continue
		var a := randf() * TAU
		var r := randf_range(60, 100)
		var x: float = p.x + cos(a) * r
		var z: float = p.z + sin(a) * r
		if Cfg.region_of(x, z) != region:
			continue
		var h := world.height(x, z)
		if h < 1.5 or h < world.water(x, z) + 0.2 or world.in_lava(x, h - 1.0, z) or lms.values().any(func(l: Dictionary) -> bool: return Vector2(x - l.site.x, z - l.site.z).length() < l.site.r + 8.0):
			continue
		var b := WorldGen.biome_from(world.climate(x, z), h)
		var u := randf()
		var home := Vector2(x - Cfg.SPAWN.x, z - Cfg.SPAWN.y).length() < 130.0
		var kind := "deer" if u < 0.45 else "boar"
		if not home and u > (0.45 if night else 0.8 if b in [WorldGen.FOREST, WorldGen.SNOW] else 0.93):
			kind = "wolf"
		_spawn(kind, x, h, z)

func _tick_mobs(_now: float) -> void:
	var packs := {}  # who hunts whom, so a pack spreads out instead of standing in one spot
	for m: Dictionary in mobs.values():
		if m.foe:
			packs.get_or_add(m.foe, []).append(m)
	for m: Dictionary in mobs.values():
		var def: Dictionary = Items.MOBS[m.kind]
		m.cd = maxf(m.cd - TICK, 0.0)
		m.poise = maxf(m.poise - TICK, 0.0)
		var foe: Dictionary = guests.get(m.foe, {})
		if (frame + m.id) % 5 == 0:
			foe = _pick_foe(m, def)
			m.foe = foe.get("pid", 0)
			m.push = Vector2.ZERO
			for o: Dictionary in packs.get(m.foe, []):
				var gap := Vector2(m.x - o.x, m.z - o.z)
				if o.id != m.id and gap.length() < 1.8:
					m.push += (gap.normalized() if gap.length() > 0.05 else Vector2.from_angle(m.id * 2.4)) * (1.8 - gap.length())
		var speed := 0.0
		var goal: Variant = null
		if m.act == 2:  # winding up a strike: a moment to dodge
			if m.cd <= 0.0:
				m.act = 0
				m.cd = 1.3
				if foe and _lands(m, def, foe):
					_strike(m, def)
			continue
		if m.act == 3:  # reeling
			if m.cd <= 0.0:
				m.act = 0
				m.cd = 0.5
			continue
		if foe:
			var dist := Vector2(foe.x - m.x, foe.z - m.z).length()
			if def.dmg == 0:  # flee
				goal = Vector2(m.x * 2.0 - foe.x, m.z * 2.0 - foe.z)
				speed = def.speed
			elif dist > def.reach:
				goal = Vector2(foe.x, foe.z)
				speed = def.speed
			elif m.cd <= 0.0:
				m.act = 2
				m.cd = def.wind
				m.yaw = atan2(foe.x - m.x, foe.z - m.z)
				continue
			elif m.push.length() > 0.5:
				goal = Vector2(m.x, m.z) + m.push
				speed = def.speed * 0.4
		else:
			m.wait -= TICK
			if m.wait <= 0.0:
				m.wait = randf_range(3, 9)
				var a := randf() * TAU
				var r: float = randf() * minf(m.leash, 14.0)
				m.goal = Vector2(m.hx + cos(a) * r, m.hz + sin(a) * r) if randf() < 0.7 else null
			if m.goal != null and Vector2(m.goal.x - m.x, m.goal.y - m.z).length() > 0.6:
				goal = m.goal
				speed = def.speed * 0.35
		m.act = 1 if speed > 0.0 else 0
		if goal == null:
			continue
		var dir: Vector2 = (Vector2(goal.x - m.x, goal.y - m.z).normalized() + (m.push * 0.9 if foe else Vector2.ZERO)).normalized()
		var x: float = m.x + dir.x * speed * TICK
		var z: float = m.z + dir.y * speed * TICK
		if Cfg.region_of(x, z) != region:
			m.goal = null
			continue
		if m.has("q") and Vector2(x - m.hx, z - m.hz).length() > m.leash:
			continue
		var y: float = m.y if m.kind == "sentinel" else world.height(x, z)
		if y < 0.2 or y < world.water(x, z) - 0.8 or y < Cfg.LAVA + 0.2 and world.in_lava(x, y, z) or absf(y - m.y) > speed * TICK * 1.8 + 0.1:  # deep water or a cliff
			m.goal = null
			continue
		m.x = x; m.y = y; m.z = z
		m.yaw = atan2(dir.x, dir.y) if def.dmg == 0 or not foe else atan2(foe.x - x, foe.z - z)

func _pick_foe(m: Dictionary, def: Dictionary) -> Dictionary:
	var best := {}
	var reach: float = def.aggro
	if def.dmg == 0:
		reach = 13.0
	elif peaceful:
		return {}
	if m.has("mad"):
		reach = maxf(reach, 30.0)
	for pid: int in guests:
		var g: Dictionary = guests[pid]
		var d := Vector2(g.x - m.x, g.z - m.z).length()
		if d < reach and absf(g.y - m.y) < 7.0 and not (players.has(pid) and players[pid].dead):
			reach = d
			best = g
			best["pid"] = pid
	return best

## A blow is aimed when it starts, so stepping back or to the side in time avoids it.
func _lands(m: Dictionary, def: Dictionary, foe: Dictionary) -> bool:
	var to := Vector2(foe.x - m.x, foe.z - m.z)
	if to.length() > def.reach + 0.9 or absf(foe.y - m.y) > 2.2:
		return false
	return to.length() < 0.8 or to.normalized().dot(Vector2(sin(m.yaw), cos(m.yaw))) > 0.6

func _strike(m: Dictionary, def: Dictionary) -> void:
	if players.has(m.foe) and not players[m.foe].leaving:
		_hurt(players[m.foe], def.dmg, "a " + def.name.to_lower(), true)
	else:  # they stand near us but a neighbour owns them
		up.send(1, ["pfx", m.foe, {"hurt": float(def.dmg), "from": "a " + def.name.to_lower()}])

func _hit_mob(by: Dictionary, d: Dictionary) -> Dictionary:
	var m: Dictionary = mobs.get(int(d.id), {})
	if not m or not _near(by, m.x, m.y + 0.6, m.z, 4.5):
		return _no()
	m.hp -= d.dmg
	m["mad"] = true
	m.foe = by.pid
	_all(["thud", m.x, m.y + 0.9, m.z, "flesh"])
	var fx := {"ok": true, "wear": d.tool}
	if m.hp > 0.0 and m.poise <= 0.0 and d.dmg >= Items.MOBS[m.kind].hp * 0.2:  # a solid hit breaks its attack, but not twice in a row
		m.act = 3
		m.cd = 0.45
		m.poise = 3.0
	if m.hp <= 0.0:
		mobs.erase(m.id)
		_all(["fell", region.x, region.y, m.id])
		fx["give"] = Items.MOBS[m.kind].drop.duplicate()
		if m.has("q"):
			sites[m.q].dead.append(m.k)
			_touch(m.q)
	return fx

# ---------------------------------------------------------------- replication

func _send_entities() -> void:
	for pid: int in guests:
		var g: Dictionary = guests[pid]
		var ps := []
		var ms := []
		for p: Dictionary in players.values():
			if p.pid != pid and not p.leaving and maxf(absf(p.x - g.x), absf(p.z - g.z)) < Cfg.INTEREST:
				ps.append([p.pid, Vector3(p.x - ox, p.y, p.z - oz), p.yaw, p.anim, p.hp / p.max_hp, p.held, p.dead, Items.mask(p.gear)])
		for m: Dictionary in mobs.values():
			if maxf(absf(m.x - g.x), absf(m.z - g.z)) < 110.0:
				ms.append([m.id, m.kind, Vector3(m.x - ox, m.y, m.z - oz), m.yaw, m.act, m.hp / Items.MOBS[m.kind].hp])
		pub.send(g.peer, ["ents", frame, ps, ms], false)
