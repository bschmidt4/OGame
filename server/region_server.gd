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
var fuses := {}    # keg id -> when it goes off
var alarms := {}   # owner -> when they were last told of an attack
var away := 0.0     # seconds this region was asleep; decay waits until claims are known

func _ready() -> void:
	Engine.max_fps = 60
	var a := Args.parse()
	region = Vector2i(int(a.region[0]), int(a.region[1]))
	ox = float(region.x) * Cfg.REGION
	oz = float(region.y) * Cfg.REGION
	peaceful = a.has("peaceful")
	Weather.fixed = float(Args.one(a, "sky", "-1"))
	trust = a.has("trust-clients")
	file = Args.one(a, "data", "user://world") + "/regions/%d_%d.dat" % [region.x, region.y]
	for lm: Dictionary in world.landmarks(region):
		var def := LandmarkGen.build(lm)
		lms[lm.q] = {"site": lm, "def": def, "stone": Stonework.new(def)}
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
		for id: String in structs:
			if structs[id].has("inv"): Store.sift(structs[id].inv)
			if structs[id].t == "keg": fuses[id] = structs[id].at
		away = Time.get_unix_time_from_system() - s.at
	for q: int in lms:
		if not sites.has(q) or sites[q].puz.size() != lms[q].def.puzzles.size():  # new, or something else stands there now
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
	for id: String in fuses.keys():
		if now >= fuses[id]: _blast(id)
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
			p.merge({"pid": m[1], "epoch": m[2], "name": m[3], "look": m[5], "leaving": false, "anim": 0, "allow": 20.0, "allow_y": 12.0, "moved": Time.get_ticks_msec(), "swing": 0, "dirty": true, "gone": false, "corr": 0, "blow": 0.0, "lone": 0.0, "safe": 0, "rolled": 0, "ate": 0}, true)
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
	_reel(p)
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
	s.erase("wear")
	return s

func _public_structs() -> Dictionary:
	var out := {}
	for id: String in structs:
		out[id] = _public(id)
	return out

# ---------------------------------------------------------------- players

const WARD := 0.35  ## how much harm gets through while the owners are away
const MEND_WAIT := 30.0  ## seconds after a blow before a piece can be mended
const BARE := 13.0  ## how warm mild daylight feels on bare skin
const RUNTIME := ["look", "pid", "epoch", "name", "leaving", "anim", "allow", "allow_y", "moved", "swing", "dirty", "gone", "corr", "blow", "lone", "line", "safe", "rolled", "ate", "wind"]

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
	if not trust and (d > p.allow or rise > p.allow_y or y < world.height(x, z) - 3.0 or _walled(p, x, y, z)):
		if now - p.corr > 400:
			p.corr = now
			_tell(p, ["corr", p.x, p.y, p.z])
		return
	p.allow -= d
	p.allow_y -= rise
	p.x = x; p.y = y; p.z = z; p.yaw = yaw; p.anim = anim
	if Cfg.outside(region, x, z) > Cfg.HANDOFF_MARGIN:
		_hand_off(p)

## Whether a step went through a wall. Reports can go missing, and then a step round a corner or over a
## ledge looks like a straight line through it: such a step is fine if there was a way round.
func _walled(p: Dictionary, x: float, y: float, z: float) -> bool:
	if Building.filled(structs, x, y + 0.6, z) and not Building.filled(structs, p.x, p.y + 0.6, p.z):
		return true  # in underneath someone's floor
	if not _cut(p.x, p.y + 1.0, p.z, x, y + 1.0, z):
		return false
	var d := Vector2(x - p.x, z - p.z)
	var ways := [[p.x, y, p.z] if y > p.y else [x, p.y, z]]  # up and then over, or out and then down
	if d.length() > 0.9:
		for s: float in [-1.0, 1.0, -2.0, 2.0]:
			var m := Vector2(-d.y, d.x).normalized() * s + d * 0.5
			ways.append([p.x + m.x, p.y, p.z + m.y])
	for m: Array in ways:
		if not _cut(p.x, p.y + 1.0, p.z, m[0], m[1] + 1.0, m[2]) and not _cut(m[0], m[1] + 1.0, m[2], x, y + 1.0, z):
			return false
	return true

## Whether anything upright, built by players or long ago, stands between two places.
func _cut(ax: float, ay: float, az: float, bx: float, by: float, bz: float) -> bool:
	return Building.blocked(structs, ax, ay, az, bx, by, bz, "", true) or _stone(ax, ay, az, bx, by, bz)

func _stone(ax: float, ay: float, az: float, bx: float, by: float, bz: float) -> bool:
	for q: int in lms:
		var o: Dictionary = lms[q].site
		if lms[q].stone.blocks(Vector3(ax - o.x, ay - o.y, az - o.z), Vector3(bx - o.x, by - o.y, bz - o.z), sites[q].puz):
			return true
	return false

func _hand_off(p: Dictionary) -> void:
	_reel(p)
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
		_tell(p, ["me", {"hp": p.hp, "max_hp": p.max_hp, "hunger": p.hunger, "stam": p.stam, "inv": p.inv, "gear": p.gear, "wear": p.wear, "held": p.held, "ways": p.ways, "seen": p.seen, "dead": p.dead, "temp": p.get("temp", 15.0), "wet": p.get("wet", 0.0), "venom": p.get("venom", 0.0), "proof": maxf(p.get("proof", 0.0) - now, 0.0), "bed": p.bed}])
	if not p.dead and not p.leaving and (frame + p.pid) % 5 == 0 and world.in_lava(p.x, p.y, p.z):
		_hurt(p, 14.0, "the fire")
	if p.has("line"):
		_tick_line(p, now)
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
	var fire := _station(p, "campfire", 8.0)
	if fire: t += 30.0
	t -= _soak(p, now, fire)
	p["temp"] = t
	if p.get("venom", 0.0) > 0.0:  # it hurts, and nothing mends until it has run its course
		p.venom = maxf(p.venom - 3.0, 0.0)
		_hurt(p, 3.0, "poison")
	elif p.hunger <= 0.0:
		_hurt(p, 2.0, "hunger")
	elif t < 0.0:
		_hurt(p, 3.0, "the cold")
	elif p.hunger > 25.0:
		p.hp = minf(p.hp + 2.0, p.max_hp)
	p.dirty = true

## Rain and rivers wet people, and wet people feel the cold: up to 14 degrees of it. A fire dries them
## quickly, a roof slowly. Blown sand scours bare faces. Returns the chill.
func _soak(p: Dictionary, now: float, fire: bool) -> float:
	var sky := Weather.at(world, p.x, p.z, now)
	var wet: float = p.get("wet", 0.0)
	var out: bool = (sky.rain > 0.05 or sky.dust > 0.3) and not _covered(p.x, p.y + 1.9, p.z)
	if world.water(p.x, p.z) > p.y + 0.9:
		wet = 1.0
	elif out and sky.rain > 0.05 and WorldGen.snowiness(world.climate(p.x, p.z), p.y) < 0.5:
		wet += sky.rain * 3.0 / Weather.SOAK * (1.0 - minf(Items.total(p.gear, "dry"), 100.0) / 100.0)
	else:
		wet -= 0.2 if fire else 0.03
	p["wet"] = clampf(wet, 0.0, 1.0)
	if out and sky.dust > 0.6 and not p.gear.has("head") and not p.gear.has("back"):
		_hurt(p, 2.0, "the sandstorm")
	return p.wet * 14.0

## Whether something solid keeps the weather off.
func _covered(x: float, y: float, z: float) -> bool:
	return Building.roofed(structs, x, y, z) or _stone(x, y, z, x, y + 45.0, z)

## A campfire burns unless rain is falling straight onto it.
func _alight(s: Dictionary, now: float) -> bool:
	return Weather.at(world, s.x, s.z, now).rain < Weather.DOUSE or _covered(s.x, s.h + 0.5, s.z)

## A blow is softened by armour. Hunger, cold, fire and falls are not.
## Nothing touches someone in the middle of a roll. Returns whether it landed.
func _hurt(p: Dictionary, dmg: float, by: String, blow := false, push := Vector2.ZERO) -> bool:
	if p.dead or p.leaving:
		return false
	if blow and Time.get_ticks_msec() < p.get("safe", 0):
		_tell(p, ["slip"])
		return false
	if blow:
		dmg *= 1.0 - Items.total(p.gear, "armour") / 100.0
	p.hp -= dmg
	p.dirty = true
	_tell(p, ["ouch", dmg, push.x, push.y])
	if p.hp > 0.0:
		return true
	p.hp = 0.0
	p.dead = true
	p.venom = 0.0
	# everything stays where you fell, down to the shirt
	var drop: Dictionary = p.inv
	for item: String in p.gear.values():
		Items.give(drop, {item: 1})
	p.inv = {}
	p.gear = {}
	var worn: Dictionary = p.wear
	p.wear = {}
	p.held = ""
	if drop:
		_drop_pack(p.x, p.y, p.z, drop, p.pid, p.name, worn)
	up.send(1, ["news", "%s was slain by %s" % [p.name, by] if by not in ["hunger", "the cold", "a fall", "the deep", "the fire", "the sandstorm", "poison"] else "%s was taken by %s" % [p.name, by]])
	return true

func _poison(p: Dictionary, secs: float) -> void:
	if secs > 0.0 and not p.dead and p.get("proof", 0.0) < Time.get_unix_time_from_system():
		p["venom"] = maxf(p.get("venom", 0.0), secs)
		p.dirty = true

# ---------------------------------------------------------------- fishing

## Open water within a throw, further out first: the sea, a lake, a river or a fen, but never fire.
func _cast(p: Dictionary, seq: int, yaw: float) -> void:
	for r: float in [8.0, 6.5, 5.0, 3.5]:
		var x: float = p.x + sin(yaw) * r
		var z: float = p.z + cos(yaw) * r
		var y := world.water(x, z)
		if y - world.height(x, z) < 0.5 or absf(y - p.y) > 6.0 or _cut(p.x, p.y + 1.4, p.z, x, y + 0.3, z):
			continue
		var now := Time.get_unix_time_from_system()
		var t := Cfg.day_time(now)
		# they bite best in rain, and when the light is low
		var keen := 1.0 - 0.35 * float(Weather.at(world, x, z, now).rain > 0.15) - 0.25 * float(absf(t - 0.25) < 0.05 or absf(t - 0.77) < 0.05)
		p["line"] = {"x": p.x, "z": p.z, "at": now + randf_range(4.0, 12.0) * keen, "on": false}
		_all(["float", p.pid, x, y, z])
		_res(p, seq, true)
		return
	_res(p, seq, false, "No open water that way")

func _tick_line(p: Dictionary, now: float) -> void:
	var l: Dictionary = p.line
	if p.dead or p.leaving or p.held != "rod" or Vector2(p.x - l.x, p.z - l.z).length() > 1.5:
		_reel(p)
	elif not l.on and now >= l.at:
		l.on = true
		_all(["dip", p.pid])
	elif l.on and now > l.at + Items.BITE + 0.3:  # a little grace for the way there and back
		_reel(p)
		_tell(p, ["toast", "It slipped the hook"])

func _pull(p: Dictionary, seq: int) -> void:
	var on: bool = p.line.on
	_reel(p)
	if on:
		_apply(p, {"seq": seq, "ok": true, "give": {"fish": 2 if randf() < 0.2 else 1}, "wear": "rod"})
	else:
		_res(p, seq, true, "You pull the line in empty")

func _reel(p: Dictionary) -> void:
	if p.has("line"):
		p.erase("line")
		_all(["reel", p.pid])

func _drop_pack(x: float, y: float, z: float, inv: Dictionary, owner: int, who: String, worn := {}) -> void:
	_put_struct("d:%d" % next_id, {"t": "pack", "x": x, "h": y, "z": z, "yaw": 0.0, "hp": 1e9, "owner": owner, "by": who, "inv": inv, "wear": worn, "at": Time.get_unix_time_from_system()})
	next_id += 1

func _friend(a: int, b: int) -> bool:
	return a == b or (ally.has(a) and ally.has(b) and ally[a][0] == ally[b][0])

func _claim_at(x: float, z: float, r := Cfg.CLAIM_R) -> Array:
	var out := []
	for c: Dictionary in claims.values():
		if not c.get("lapsed", false) and Vector2(c.x - x, c.z - z).length() < r:
			out.append(c)
	return out

func _station(p: Dictionary, t: String, r := 5.0) -> bool:
	for s: Dictionary in structs.values():
		if s.t == t and Vector3(s.x - p.x, s.h - p.y, s.z - p.z).length() < r and (t != "campfire" or _alight(s, Time.get_unix_time_from_system())):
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
		"hit":  # kind, rx, rz, id, style (0 light, 1 heavy, 2 falling)
			var now := Time.get_ticks_msec()
			if not _args(a, [TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_INT]) or a[4] < 0 or a[4] > 2 or now - p.swing < Bosses.WAIT[a[4]]:
				_res(p, seq, false)
				return
			p.swing = now
			var t := _tool(p)
			_send_op(p, seq, Vector2i(a[1], a[2]), "hit", {"kind": a[0], "id": a[3], "style": a[4], "shock": Bosses.shock(t, a[4]), "dmg": t.get("dmg", 5) * (Bosses.FORCE[a[4]] if a[0] in ["mob", "player"] else 1.0), "chop": t.get("chop", 1), "mine": t.get("mine", 1), "tool": p.held if t else ""})
		"roll":  # out of harm's way: for a moment no blow lands
			var now := Time.get_ticks_msec()
			if p.rolled > 0 and now - p.rolled < int(Bosses.ROLL * 1000.0) - 60:
				_res(p, seq, false)
				return
			# the client counts stamina; this only stops one that does not from rolling for ever
			var rest: float = maxf((now - p.rolled) / 1000.0 - 0.7, 0.0)
			if minf(p.get("wind", 100.0) + rest * 40.0, p.stam + 10.0) < Bosses.ROLL_COST:
				_res(p, seq, false)
				return
			p["wind"] = minf(p.get("wind", 100.0) + rest * 40.0, p.stam + 10.0) - Bosses.ROLL_COST
			p.rolled = now
			p.safe = now + int(Bosses.SAFE * 1000.0)
			_res(p, seq, true)
		"fish":  # which way: throws the line, or pulls it in
			if not _args(a, [TYPE_FLOAT]) or p.held != "rod" or not is_finite(a[0]) or Time.get_ticks_msec() - p.swing < 320:
				return
			p.swing = Time.get_ticks_msec()
			if p.has("line"):
				_pull(p, seq)
			else:
				_cast(p, seq, a[0])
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
			if name_ == "upgrade":  # only the server that keeps the piece knows the price: send a purse, get change
				var purse := {}
				for k: String in Items.PURSE:
					if p.inv.has(k): purse[k] = mini(p.inv[k], Items.PURSE[k])
				Items.take(p.inv, purse)
				p.dirty = true
				d["refund"] = purse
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
			var d := {"id": a[2], "item": a[3], "n": maxi(a[4], p.inv.get(a[3], 0) - 9999)}  # no more than they can carry
			if d.n == 0:
				return
			if a[4] > 0:
				if not Items.has(p.inv, {a[3]: a[4]}):
					_res(p, seq, false)
					return
				Items.take(p.inv, {a[3]: a[4]})
				p.dirty = true
				d["refund"] = {a[3]: a[4]}
				if not p.inv.has(a[3]) and p.wear.has(a[3]):  # the worn one goes last, and stays worn
					d["used"] = {a[3]: p.wear[a[3]]}
					p.wear.erase(a[3])
			_send_op(p, seq, Vector2i(a[0], a[1]), "stash", d)
		"craft":
			if not _args(a, [TYPE_INT]) or a[0] < 0 or a[0] >= Items.RECIPES.size():
				return
			var r: Dictionary = Items.RECIPES[a[0]]
			if r.has("at") and not _station(p, r.at):
				_res(p, seq, false, ("Stand near a %s" % Items.BUILD[r.at].name.to_lower()) if r.at != "campfire" else "Stand near a burning campfire. Rain puts them out")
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
			if Time.get_ticks_msec() - p.get("ate", -9999) < 400:  # one mouthful at a time
				_res(p, seq, false)
				return
			p.ate = Time.get_ticks_msec()
			var it: Dictionary = Items.DEF[a[0]]
			if it.get("use") == "core":
				p.max_hp += 20.0
				p.hp = p.max_hp
				p.stam += 20.0
			elif it.has("food"):
				p.hunger = minf(p.hunger + it.food, 100.0)
				p.hp = minf(p.hp + it.get("heal", 0), p.max_hp)
				if it.has("cure"):
					p.venom = 0.0
					p["proof"] = Time.get_unix_time_from_system() + it.cure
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
			var ember: Variant = p.get("ember")
			if ember != null and Vector2(ember[0] - p.x, ember[2] - p.z).length() < 160.0:  # an ember close by calls you back
				_teleport(p, ember[0], ember[1] + 0.3, ember[2])
			elif p.bed != null:
				p.waking = true
				_teleport(p, p.bed[0], p.bed[1] + 0.6, p.bed[2])
				if not p.leaving:
					_wake(p)
			else:
				_teleport(p, Cfg.SPAWN.x, world.height(Cfg.SPAWN.x, Cfg.SPAWN.y) + 0.5, Cfg.SPAWN.y)
		"travel":
			if not _args(a, [TYPE_INT, TYPE_INT, TYPE_INT]) or a not in p.ways:
				return
			var lm := world.circle(Vector2i(a[0], a[1]), a[2])
			if lm:
				var to: Vector3 = LandmarkGen.build(lm).stand
				_teleport(p, lm.x + to.x, lm.y + to.y + 0.3, lm.z + to.z)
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
		_apply(p, {"seq": seq, "ok": false, "give": d.get("refund", {}), "used": d.get("used", {})})

## Lands an outcome on a player we own.
func _apply(p: Dictionary, fx: Dictionary) -> void:
	if fx.has("give") and fx.give:
		Items.give(p.inv, fx.give)
		if fx.get("ok", false):
			_tell(p, ["got", fx.give])
	if fx.get("used"):
		Items.wear_in(p.inv, p.wear, fx.used)
	if fx.has("back"):  # change from what was paid
		Items.give(p.inv, fx.back)
	if fx.has("wear") and p.inv.has(fx.wear):
		p.wear[fx.wear] = p.wear.get(fx.wear, 0) + 1
		if p.wear[fx.wear] >= Items.DEF[fx.wear].get("dur", 100):
			p.wear.erase(fx.wear)
			Items.take(p.inv, {fx.wear: 1})
			_tell(p, ["toast", "Your %s broke" % Items.DEF[fx.wear].name.to_lower()])
	if fx.has("way") and fx.way not in p.ways:
		p.ways.append(fx.way)
	if fx.has("bed"):
		p.bed = fx.bed
	if fx.has("open"):
		_tell(p, ["box", fx.rx, fx.rz, fx.id, fx.open])
	if fx.has("hurt"):
		if _hurt(p, fx.hurt, fx.get("from", "something"), true, fx.get("push", Vector2.ZERO)):
			_poison(p, fx.get("venom", 0.0))
			if fx.has("chill"):
				p["wet"] = minf(p.get("wet", 0.0) + 0.25, 1.0)
	if fx.has("ember"):
		p["ember"] = fx.ember
	p.dirty = true
	if fx.has("seq"):
		_res(p, fx.seq, fx.get("ok", false), fx.get("msg", ""))

# ---------------------------------------------------------------- actions, world side

func _near(by: Dictionary, x: float, y: float, z: float, r := Cfg.REACH) -> bool:
	return Vector3(by.x - x, by.y - y, by.z - z).length() <= r

## Whether nothing built stands between someone and a place, from the eyes or the hip to its foot or top.
func _clear(by: Dictionary, x: float, y: float, z: float) -> bool:
	for h: Array in [[1.5, 1.2], [0.7, 0.4]]:
		if not Building.blocked(structs, by.x, by.y + h[0], by.z, x, y + h[1], z) and not _stone(by.x, by.y + h[0], by.z, x, y + h[1], z):
			return true
	return false

func _reaches(by: Dictionary, id: String) -> bool:
	var s: Dictionary = structs[id]
	if s.has("x") and _stone(by.x, by.y + 1.5, by.z, s.x, s.h + 0.7, s.z) and _stone(by.x, by.y + 0.7, by.z, s.x, s.h + 0.3, s.z):
		return false
	return Building.reaches(structs, by.x, by.y + 1.5, by.z, id) or Building.reaches(structs, by.x, by.y + 0.7, by.z, id)

func _no(why := "", d := {}) -> Dictionary:
	return {"ok": false, "msg": why, "give": d.get("refund", {}), "used": d.get("used", {})}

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
	if op.act in ["open", "stash"] and not _reaches(by, d.id):
		return _no("Something is in the way", d)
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
			if not mine or not Items.BUILD.has(s.t) or s.t == "keg":
				return _no("", d)
			return _improve(d, s)
		"open":
			if s.t == "bed":
				if s.owner != by.pid:
					return _no("Someone else's bedroll")
				return {"ok": true, "msg": "You will wake here", "bed": [s.x, s.h, s.z]}
			if s.t == "door":
				if not mine:
					return _no("Locked")
				s["open"] = not s.get("open", false)
				s["turned"] = Time.get_unix_time_from_system()
				_put_struct(d.id, s)
				return {"ok": true}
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
				var fits := mini(d.n, 9999 - s.inv.get(d.item, 0))
				if fits <= 0:
					return _no("No room for more", d)
				Items.give(s.inv, {d.item: fits})
				Items.wear_in(s.inv, s.get_or_add("wear", {}), d.get("used", {}))
				if fits < d.n:
					fx["back"] = {d.item: d.n - fits}
			else:
				var n := mini(-d.n, s.inv.get(d.item, 0))
				if n <= 0:
					return _no()
				Items.take(s.inv, {d.item: n})
				fx["give"] = {d.item: n}
				if not s.inv.has(d.item) and s.get("wear", {}).has(d.item):
					fx["used"] = {d.item: s.wear[d.item]}
					s.wear.erase(d.item)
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
	if not _clear(by, p.x, p.y, p.z):
		return _no()
	if minf(Cfg.from_spawn(p.x, p.z), Cfg.from_spawn(by.x, by.z)) < Cfg.PEACE:
		return _no("Dawnrest is a place of peace")
	p.blow = Time.get_unix_time_from_system()
	_hurt(p, d.dmg, by.name, true, Vector2(p.x - by.x, p.z - by.z).normalized() * (3.0 if d.get("style", 0) else 0.0))
	_all(["thud", p.x, p.y + 1.0, p.z, "flesh"])
	return {"ok": true, "wear": d.tool}

func _hit_struct(by: Dictionary, d: Dictionary) -> Dictionary:
	var s: Dictionary = structs.get(d.id, {})
	if not s or s.t == "pack":
		return _no()
	var at := Building.pos(s)
	if not _near(by, at[0], at[1], at[2], Cfg.REACH + 1.5):
		return _no()
	if not _reaches(by, d.id):
		return _no()
	if s.t == "keg":
		_drop_struct(d.id)
		_all(["thud", at[0], at[1] + 0.5, at[2], "chop"])
		return {"ok": true, "msg": "You smash the keg before it goes off"}
	if s.t in Items.GRID and _friend(s.owner, by.pid):
		return _no()  # a stray swing at home does no harm: X takes things down
	var mat: int = s.get("mat", 0)
	var dmg := Items.siege(s, d.chop, d.mine, d.dmg)
	_all(["thud", at[0], at[1] + 1.0, at[2], "mine" if mat else "chop"])
	if dmg <= 0.0:
		return _no(["It takes an axe to get through wood", "It takes a pick to get through stone", "Only a blast gets through iron"][mat])
	_wound(d.id, dmg, by.pid)
	return {"ok": true, "wear": d.tool}

## Harm to a built thing, however it came. While nobody of the owner's people is in the world, it holds far better.
func _wound(id: String, dmg: float, by := 0) -> void:
	var s: Dictionary = structs[id]
	var at := Building.pos(s)
	for c: Dictionary in _claim_at(at[0], at[2]):
		if c.get("ward", false) and _friend(c.owner, s.owner):
			dmg *= WARD
			break
	var now := Time.get_unix_time_from_system()
	s.hp -= dmg
	s["hurt"] = now
	dirty = true
	if not _friend(s.owner, by) and now - alarms.get(s.owner, 0.0) > 120.0 and _claim_at(at[0], at[2]):
		alarms[s.owner] = now
		up.send(1, ["alarm", s.owner, "Your home in %s is under attack!" % Names.region(world, region)])
	if s.hp <= 0.0:
		_break(id)
	else:
		_all(["shp", id, s.hp])

## Mends a damaged piece, or makes a sound one of the next material.
func _improve(d: Dictionary, s: Dictionary) -> Dictionary:
	var full := Items.full_hp(s)
	var cost := {}
	var to := -1
	if s.hp < full - 0.5:
		if Time.get_unix_time_from_system() - s.get("hurt", 0.0) < MEND_WAIT:
			return _no("It was struck a moment ago: wait to mend it", d)
		cost = Items.mend_cost(s)
	else:
		to = Items.next_tier(s)
		if to < 0:
			return _no("It can't be made any stronger" if s.t in Items.GRID else "", d)
		cost = Items.TIERS[to].cost
	var purse: Dictionary = d.refund
	if not Items.has(purse, cost):
		return _no("Needs " + Items.label(cost), d)
	Items.take(purse, cost)
	if to > 0:
		s["mat"] = to
	s.hp = Items.full_hp(s)
	_put_struct(d.id, s)
	return {"ok": true, "back": purse, "msg": "Strengthened with " + Items.TIERS[to].name.to_lower() if to > 0 else "Mended"}

## A keg goes off. Whatever stands behind a wall is safe until that wall is gone.
func _blast(id: String) -> void:
	fuses.erase(id)
	if not structs.has(id):
		return
	var k: Dictionary = structs[id]
	var y: float = k.h + 0.5
	_drop_struct(id)
	_all(["boom", k.x, y, k.z])
	var harm := {}
	for o: String in structs:
		var s: Dictionary = structs[o]
		if s.t == "pack":
			continue
		var at := Building.pos(s)
		if absf(at[0] - k.x) > 7.0 or absf(at[2] - k.z) > 7.0:
			continue
		var d := INF
		for f: Array in Building.faces(s):
			d = minf(d, Vector3(f[0] - k.x, f[1] - y, f[2] - k.z).length())
		if d < 4.0 and Building.reaches(structs, k.x, y, k.z, o):
			harm[o] = Items.BLAST * clampf(remap(d, 1.2, 4.0, 1.0, 0.1), 0.0, 1.0)
	for pid: int in guests:
		var g: Dictionary = guests[pid]
		var d := Vector3(g.x - k.x, g.y + 0.9 - y, g.z - k.z).length()
		if d < 6.0 and Cfg.from_spawn(g.x, g.z) > Cfg.PEACE and not Building.blocked(structs, k.x, y, k.z, g.x, g.y + 1.0, g.z):
			var dmg := 95.0 * clampf(remap(d, 1.5, 6.0, 1.0, 0.1), 0.0, 1.0)
			if players.has(pid):
				_hurt(players[pid], dmg, "a blast", true)
			else:
				up.send(1, ["pfx", pid, {"hurt": dmg, "from": "a blast"}])
	for m: Dictionary in mobs.values():
		var d := Vector3(m.x - k.x, m.y + 0.8 - y, m.z - k.z).length()
		if d < 6.0:
			_hit_mob({"pid": k.owner, "x": m.x, "y": m.y, "z": m.z}, {"id": str(m.id), "dmg": 140.0 * clampf(remap(d, 1.5, 6.0, 1.0, 0.1), 0.0, 1.0), "tool": ""})
	for o: String in harm:
		if not structs.has(o):  # came down with something else
			continue
		if structs[o].t == "keg":
			fuses[o] = Time.get_unix_time_from_system() + 0.25
		else:
			_wound(o, harm[o], k.owner)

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
	if p.t == "keg" and Cfg.from_spawn(at[0], at[2]) < Cfg.PEACE + 8.0:
		return _no("Dawnrest is a place of peace", d)
	if p.has("x") and not _clear(by, at[0], at[1], at[2]):
		return _no("Something is in the way", d)
	if p.t in Items.STATIONS and Cfg.inside(region, at[0], at[2]) < 8.0:  # it would be no use from the other side
		return _no("A ley line runs here: build a few steps away", d)
	for c: Dictionary in _claim_at(at[0], at[2], Cfg.CLAIM_R * (2.0 if p.t == "totem" else 1.0)):
		if p.t != "keg" and not _friend(c.owner, by.pid):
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
		if p.t == "keg":
			p["at"] = Time.get_unix_time_from_system() + Items.FUSE
			fuses[id] = p.at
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
		_drop_pack(s.x, s.h, s.z, s.inv, 0, s.by, s.get("wear", {}))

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
		if _claim_at(at[0], at[2]) or s.t == "totem" and not claims.get("%d,%d,%s" % [region.x, region.y, id], {}).get("lapsed", false):
			continue
		s.hp -= Items.BUILD[s.t].hp * secs / DECAY_SECS
		dirty = true
		if s.hp <= 0.0:
			_break(id)

## Whether someone standing at "from" can lay a hand on an element: up to its near side, since most
## stand on or in stonework of their own.
static func touches(stone: Stonework, puz: Array, from: Vector3, p: Vector3) -> bool:
	for h: float in [0.5, 1.1, 1.7]:
		var a := from + Vector3(0, 1.4, 0)
		var b := p + Vector3(0, h, 0)
		if a.distance_to(b) < 0.9 or not stone.blocks(a, b.move_toward(a, 0.8), puz):
			return true
	return false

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
	if not touches(lms[d.q].stone, st.puz, Vector3(by.x - site.x, by.y - site.y, by.z - site.z), e.p):
		return _no("Something is in the way")
	if e.type == "ember":
		return {"ok": true, "msg": "The ember knows you. Fall near here and you wake beside it", "ember": [site.x + e.p.x, site.y + e.p.y, site.z + e.p.z + 1.4]}
	if e.type == "way":
		return {"ok": true, "msg": "The stone remembers your hand. Travel here from the map", "way": [region.x, region.y, d.q]}
	if e.type == "chest":
		if d.i in st.open:
			return _no("Empty")
		if e.has("clear") and st.dead.size() < def.mobs.size():
			return _no("Its keeper still stands" if def.has("boss") else "Defeat the camp first")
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
	if Bosses.KIND.has(kind):
		m["mind"] = BossMind.new(kind, x, y, z)
		m.yaw = 0.0
	mobs[next_id] = m
	next_id += 1

func _populate(now: float) -> void:
	# guards of a site stand up when someone approaches
	for q: int in lms:
		var site: Dictionary = lms[q].site
		var def: Dictionary = lms[q].def
		if def.mobs and _anyone_near(site.x, site.z, 170.0 if def.has("boss") else 100.0):
			var have := {}
			for m: Dictionary in mobs.values():
				if m.get("q", -1) == q:
					have[m.k] = true
			for k in def.mobs.size():
				if k not in sites[q].dead and not have.has(k):
					var g: Dictionary = def.mobs[k]
					_spawn(g.kind, site.x + g.p.x, site.y + g.p.y, site.z + g.p.z, {"q": q, "k": k, "leash": g.leash, "indoors": site.type in ["vault", "abbey"]})
	for id: int in mobs.keys():
		if not _anyone_near(mobs[id].x, mobs[id].z, 190.0 if mobs[id].has("mind") else 150.0):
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
		var fen := WorldGen.fenny(world.climate(x, z)) > 0.6
		if h < (-1.8 if fen else 1.5) or h < world.water(x, z) + 0.2 and not (fen and h > -1.8) or world.in_lava(x, h - 1.0, z) or lms.values().any(func(l: Dictionary) -> bool: return Vector2(x - l.site.x, z - l.site.z).length() < l.site.r + 8.0):
			continue
		var b := WorldGen.biome_from(world.climate(x, z), h)
		var u := randf()
		var home := Vector2(x - Cfg.SPAWN.x, z - Cfg.SPAWN.y).length() < 130.0
		var kind := "deer" if u < 0.45 else "boar"
		if not home and u > (0.45 if night else 0.8 if b in [WorldGen.FOREST, WorldGen.SNOW] else 0.93):
			kind = "wolf"
		if fen and h < 6.0 and (h < 0.5 or u > 0.5) and not home:
			kind = "mirejaw"
			if mobs.values().filter(func(m: Dictionary) -> bool: return m.kind == kind and Vector2(m.x - x, m.z - z).length() < 70.0).size() >= 3:
				continue
		elif h < 1.5 and not fen or h < 0.3:
			continue
		if not Building.filled(structs, x, h, z):
			_spawn(kind, x, maxf(h, Cfg.WATER - 0.36) if kind == "mirejaw" else h, z)

func _tick_mobs(_now: float) -> void:
	var packs := {}  # who hunts whom, so a pack spreads out instead of standing in one spot
	for m: Dictionary in mobs.values():
		if m.foe:
			packs.get_or_add(m.foe, []).append(m)
	for m: Dictionary in mobs.values():
		if m.has("mind"):
			_tick_boss(m)
			continue
		var def: Dictionary = Items.MOBS[m.kind]
		m.cd = maxf(m.cd - TICK, 0.0)
		m.poise = maxf(m.poise - TICK, 0.0)
		var foe := _mark(m.foe)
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
		if _barred(m, x, z):  # along the wall, if there is a way
			if not _barred(m, x, m.z) and absf(dir.x) > 0.2:
				z = m.z
			elif not _barred(m, m.x, z) and absf(dir.y) > 0.2:
				x = m.x
			else:
				m.goal = null
				continue
		if Cfg.region_of(x, z) != region:
			m.goal = null
			continue
		if m.has("q") and Vector2(x - m.hx, z - m.hz).length() > m.leash:
			continue
		var y: float = m.y if m.get("indoors", false) else world.height(x, z)
		if def.has("swims"):  # rides low in the water, back and eyes showing
			y = maxf(y, world.water(x, z) - 0.36)
		if y < (0.2 if not def.has("swims") else -1.0) or y < world.water(x, z) - 0.8 or y < Cfg.LAVA + 0.2 and world.in_lava(x, y, z) or absf(y - m.y) > speed * TICK * 1.8 + 0.1:  # deep water or a cliff
			m.goal = null
			continue
		m.x = x; m.y = y; m.z = z
		m.yaw = atan2(dir.x, dir.y) if def.dmg == 0 or not foe else atan2(foe.x - x, foe.z - z)

# ---------------------------------------------------------------- great foes

func _tick_boss(m: Dictionary) -> void:
	var mind: BossMind = m.mind
	var foes := []
	if not peaceful:
		for pid: int in guests:
			var g: Dictionary = guests[pid]
			if is_finite(g.x) and not (players.has(pid) and players[pid].dead) and not g.get("fallen", false):
				foes.append({"pid": pid, "x": g.x, "y": g.y, "z": g.z})
		for pid: int in players:
			if players[pid].lone > 0.0 and not guests.has(pid) and not players[pid].dead:
				foes.append({"pid": pid, "x": players[pid].x, "y": players[pid].y, "z": players[pid].z})
	for e: Array in mind.step(TICK, foes):
		match e[0]:
			"blow":
				_blow(mind, e)
			"mark":  # places are sent relative to the region, like bodies
				_near_all(m, ["boss", region.x, region.y, m.id, "mark", [e[1], e[2], e[3].map(func(s: Array) -> Vector3: return Vector3(s[0] - ox, mind.floor_y, s[1] - oz))]])
			"do":
				_near_all(m, ["boss", region.x, region.y, m.id, "do", [e[1], e[2], Vector3(e[3] - ox, mind.floor_y, e[4] - oz), e[5], Vector3(e[6] - ox, mind.floor_y, e[7] - oz)]])
			_:
				_near_all(m, ["boss", region.x, region.y, m.id, e[0], []])
	m.x = mind.at.x
	m.z = mind.at.y
	m.y = mind.floor_y
	m.yaw = mind.yaw
	m.hp = mind.hp
	m["max"] = mind.full
	m.act = mind.act()

func _near_all(m: Dictionary, msg: Array) -> void:
	for pid: int in guests:
		if maxf(absf(guests[pid].x - m.x), absf(guests[pid].z - m.z)) < 130.0:
			pub.send(guests[pid].peer, msg)

func _blow(mind: BossMind, e: Array) -> void:
	var pid: int = e[1]
	var by: String = mind.def.title
	var fx := {"hurt": float(e[2]), "from": by, "push": e[3]}
	if e[4]: fx["chill"] = true
	if players.has(pid) and not players[pid].leaving:
		players[pid].blow = Time.get_unix_time_from_system()
		_apply(players[pid], fx)
	else:
		up.send(1, ["pfx", pid, fx])

func _hit_boss(by: Dictionary, d: Dictionary, m: Dictionary) -> Dictionary:
	var mind: BossMind = m.mind
	if not mind.fought.has(by.pid) or Vector3(by.x - m.x, by.y - m.y, by.z - m.z).length() > 4.6 + mind.def.body:
		return _no()
	var r := mind.hurt(float(d.dmg), float(d.get("shock", 4.0)))
	if r.dmg <= 0.0:
		return _no()
	m.hp = mind.hp
	m["max"] = mind.full
	m.act = mind.act()
	mind.fought[by.pid] = mind.time
	var to: Vector2 = Vector2(by.x - m.x, by.z - m.z).normalized() * mind.def.body
	_all(["thud", m.x + to.x, by.y + 1.2, m.z + to.y, "steel" if m.kind == "warden" else "flesh"])
	if r.get("crit", false): _near_all(m, ["boss", region.x, region.y, m.id, "crit", []])
	if r.get("broke", false): _near_all(m, ["boss", region.x, region.y, m.id, "broken", []])
	if r.get("rage", false): _near_all(m, ["boss", region.x, region.y, m.id, "rage", []])
	if r.has("dead"):
		_fell_boss(m, by)
	return {"ok": true, "wear": d.tool}

## It falls, and everyone who stood against it has a share.
func _fell_boss(m: Dictionary, by: Dictionary) -> void:
	var mind: BossMind = m.mind
	mobs.erase(m.id)
	_near_all(m, ["boss", region.x, region.y, m.id, "down", []])
	_all(["fell", region.x, region.y, m.id])
	var names := PackedStringArray()
	for pid: int in mind.fought:
		if mind.time - mind.fought[pid] > 20.0: continue
		var fx := {"ok": true, "give": Items.MOBS[m.kind].drop.duplicate()}
		if players.has(pid) and not players[pid].leaving:
			_apply(players[pid], fx)
		else:
			up.send(1, ["pfx", pid, fx])
		if players.has(pid): names.append(players[pid].name)
	if by.name not in names: names.append(by.name)
	if m.has("q"):
		sites[m.q].dead.append(m.k)
		_touch(m.q)
	up.send(1, ["news", "%s has fallen in %s to %s" % [mind.def.title, Names.region(world, region), ", ".join(names)]])

## Walls, shut doors and raised floors keep creatures out.
func _barred(m: Dictionary, x: float, z: float) -> bool:
	# look a body's width ahead, so that muzzles stay on their own side
	var a := Vector2(x - m.x, z - m.z).normalized() * 0.5
	if Building.blocked(structs, m.x, m.y + 0.8, m.z, x + a.x, m.y + 0.8, z + a.y) or _stone(m.x, m.y + 0.8, m.z, x + a.x, m.y + 0.8, z + a.y):
		return true
	return Building.filled(structs, x + a.x, m.y, z + a.y) and not Building.filled(structs, m.x, m.y, m.z)

func _pick_foe(m: Dictionary, def: Dictionary) -> Dictionary:
	var best := {}
	var reach: float = def.aggro
	if def.dmg == 0:
		reach = 13.0
	elif peaceful:
		return {}
	if m.has("mad"):
		reach = maxf(reach, 30.0)
	var near := guests.keys()
	for pid: int in players:  # and whoever vanished in the middle of a fight
		if players[pid].lone > 0.0 and not guests.has(pid): near.append(pid)
	for pid: int in near:
		var g := _mark(pid)
		var d := Vector2(g.x - m.x, g.z - m.z).length()
		if d < reach and absf(g.y - m.y) < 7.0 and not (players.has(pid) and players[pid].dead):
			reach = d
			best = g
			best["pid"] = pid
	return best

## Someone a creature can go for: anyone connected, and the bodies of those who dropped out of a fight.
func _mark(pid: int) -> Dictionary:
	return guests[pid] if guests.has(pid) else players[pid] if players.has(pid) and players[pid].lone > 0.0 else {}

## A blow is aimed when it starts, so stepping back or to the side in time avoids it.
func _lands(m: Dictionary, def: Dictionary, foe: Dictionary) -> bool:
	var to := Vector2(foe.x - m.x, foe.z - m.z)
	if to.length() > def.reach + 0.9 or absf(foe.y - m.y) > 2.2 or Building.blocked(structs, m.x, m.y + 0.8, m.z, foe.x, foe.y + 1.0, foe.z) or _stone(m.x, m.y + 0.8, m.z, foe.x, foe.y + 1.0, foe.z):
		return false
	return to.length() < 0.8 or to.normalized().dot(Vector2(sin(m.yaw), cos(m.yaw))) > 0.6

func _strike(m: Dictionary, def: Dictionary) -> void:
	if players.has(m.foe) and not players[m.foe].leaving:
		players[m.foe].blow = Time.get_unix_time_from_system()  # leaving now does not end the fight
		if _hurt(players[m.foe], def.dmg, "a " + def.name.to_lower(), true):
			_poison(players[m.foe], def.get("venom", 0.0))
	else:  # they stand near us but a neighbour owns them
		up.send(1, ["pfx", m.foe, {"hurt": float(def.dmg), "from": "a " + def.name.to_lower(), "venom": def.get("venom", 0.0)}])

func _hit_mob(by: Dictionary, d: Dictionary) -> Dictionary:
	var m: Dictionary = mobs.get(int(d.id), {})
	if m.has("mind"):
		return _hit_boss(by, d, m)
	if not m or not _near(by, m.x, m.y + 0.6, m.z, 4.5) or not _clear(by, m.x, m.y, m.z):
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
				ms.append([m.id, m.kind, Vector3(m.x - ox, m.y, m.z - oz), m.yaw, m.act, m.hp / m.get("max", Items.MOBS[m.kind].hp)])
		pub.send(g.peer, ["ents", frame, ps, ms], false)
