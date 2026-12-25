extends Node
## The world directory. It holds no terrain and simulates nothing. It
##  - signs players in and keeps the master copy of each character
##  - starts a region server when someone comes near, and lets idle ones stop
##  - is the single judge of which server owns a player (the "epoch" goes up on every move,
##    so a late or repeated message can never duplicate a character or their items)
##  - relays effects between regions, chat, and alliances
##
## Options: --port N  --data DIR  --exit-when-empty SECONDS
##          --kit '{"wood": 100}'  extra items for new characters     --peaceful  nothing attacks
##          --sky 0.4  the same clouds always (0 clear, 1 storm)
##          --trust-clients  skip movement checks (for tests only)

const HANDOFF_TIMEOUT := 12.0
const LAPSE_AFTER := 30.0 * 86400.0  # an abandoned claim stops holding land and starts to crumble
var ward_after := 900.0  # seconds with nobody home before a claim is warded

var world := WorldGen.new()
var pub := Link.new()
var inner := Link.new()
var port := Cfg.COORD_PORT
var data_dir := "user://world"
var secret := ""
var exit_after := 0.0
var kit := {}
var peaceful := false
var a_sky := ""  # holds the weather still, for tests
var trust := false
var empty_for := 0.0
var had_player := false
var dirty := false
var stopping := false

var players := {}    # pid -> {name, tok, state, owner, epoch, ally, seen}
var by_name := {}    # lowercase name -> pid
var alliances := {}  # aid -> {name, leader, members:[pid], invites:[pid]}
var claims := {}     # claim id -> {x, z, owner}
var next_id := 1

var peers := {}      # client peer -> pid (0 before login)
var beat := 0
var online := {}     # pid -> {peer, chat_t}
var moving := {}     # pid -> {from, to, t}   (from is null when not leaving a live region)
var pending_fx := {} # pid -> [fx] waiting for the player to land
var regions := {}    # Vector2i -> {port, os_pid, peer, ready, stopping, queue:[msg], waiters:[pid], t}
var where := {}      # pid -> [x, z]

func _ready() -> void:
	Engine.max_fps = 60
	var a := Args.parse()
	port = int(Args.one(a, "port", str(port)))
	data_dir = Args.one(a, "data", data_dir)
	exit_after = float(Args.one(a, "exit-when-empty", "0"))
	peaceful = a.has("peaceful")
	a_sky = Args.one(a, "sky", "")
	trust = a.has("trust-clients")
	ward_after = float(Args.one(a, "ward-after", "900"))
	var k: Variant = JSON.parse_string(Args.one(a, "kit", "{}"))
	if k is Dictionary:
		for item: String in k:
			if Items.DEF.has(item):
				kit[item] = int(k[item])
	secret = Crypto.new().generate_random_bytes(32).hex_encode()
	OS.set_environment("OGAME_SECRET", secret)
	var s := Store.load_file(data_dir + "/world.dat")
	if s and s.get("terrain", 1) != Cfg.TERRAIN:
		# the land itself changed, so what stood on it no longer fits: set the old world aside
		var old := "%s-terrain%d-%d" % [data_dir.trim_suffix("/"), s.get("terrain", 1), int(Time.get_unix_time_from_system())]
		if DirAccess.rename_absolute(data_dir, old) != OK:
			push_error("this world was made by an older generator, and could not be moved to " + old)
			get_tree().quit(1)
			return
		print("the land has changed shape since this world was saved; the old one is kept in ", old)
		s = {}
	if s:
		if s.seed != Cfg.SEED:
			push_error("saved world uses seed %d, this build uses %d" % [s.seed, Cfg.SEED])
			get_tree().quit(1)
			return
		players = s.players; alliances = s.alliances; claims = s.claims; next_id = s.next_id
		for pid: int in players:
			players[pid].owner = null
			Store.renew(players[pid].state, world)
			by_name[players[pid].name.to_lower()] = pid
	if pub.listen(port) != OK or inner.listen(port + 1, "127.0.0.1") != OK:
		push_error("ports %d/%d are in use: is a world already running?" % [port, port + 1])
		get_tree().quit(1)
		return
	pub.opened.connect(func(p: int) -> void: peers[p] = 0)
	pub.closed.connect(_client_gone)
	pub.message.connect(_client_msg)
	inner.message.connect(_region_msg)
	_timer(1.0, _tick)
	_timer(5.0, _save)
	_timer(2.0, _send_allies)
	print("world up on port %d, %d known players" % [port, players.size()])

func _timer(s: float, f: Callable) -> void:
	var t := Timer.new()
	t.wait_time = s
	t.autostart = true
	t.timeout.connect(f)
	add_child(t)

func _process(_dt: float) -> void:
	pub.poll()
	inner.poll()

func _save() -> void:
	if dirty and Store.save(data_dir + "/world.dat", {"seed": Cfg.SEED, "terrain": Cfg.TERRAIN, "players": players, "alliances": alliances, "claims": claims, "next_id": next_id}):
		dirty = false

func _tick() -> void:
	var now := Time.get_unix_time_from_system()
	for r: Vector2i in regions.keys():
		var g: Dictionary = regions[r]
		if not OS.is_process_running(g.os_pid):
			_region_down(r)
		elif not g.ready and now - g.t > 30.0:
			OS.kill(g.os_pid)
	for pid: int in moving.keys():
		var m: Dictionary = moving[pid]
		if now - m.t > HANDOFF_TIMEOUT:
			_abort_move(pid)
	beat += 1
	if beat % clampi(int(ward_after), 1, 30) == 0:
		_wards()
	if online.is_empty():
		empty_for += 1.0
	else:
		empty_for = 0.0
		had_player = true
	if exit_after > 0.0 and had_player and empty_for >= exit_after and not stopping:
		stopping = true
		for r: Vector2i in regions:
			_to_region(r, ["quit"])
	if stopping and regions.is_empty():
		_save()
		get_tree().quit()

# ---------------------------------------------------------------- region processes

## Starts a region server unless it is already up. This is the one place to change to run
## regions on other machines: hand the request to a machine agent and send its address on.
func _ensure(r: Vector2i) -> void:
	if regions.has(r) or stopping:
		return
	var used := {}
	for g: Dictionary in regions.values():
		used[g.port] = true
	var p := port - Cfg.COORD_PORT + Cfg.REGION_PORTS
	while used.has(p):
		p += 1
	if regions.size() >= Cfg.REGION_PORT_COUNT:
		push_error("out of region ports")
		return
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--region", str(r.x), str(r.y), "--port", str(p), "--coord", str(port + 1), "--data", data_dir])
	if peaceful:
		args.append("--peaceful")
	if a_sky != "":
		args.append_array(["--sky", a_sky])
	if trust:
		args.append("--trust-clients")
	var os_pid := OS.create_process(OS.get_executable_path(), args)
	regions[r] = {"port": p, "os_pid": os_pid, "peer": 0, "ready": false, "stopping": false, "queue": [], "waiters": [], "t": Time.get_unix_time_from_system()}

func _to_region(r: Vector2i, msg: Array) -> void:
	_ensure(r)
	if not regions.has(r):
		return
	if regions[r].ready and not regions[r].stopping:
		inner.send(regions[r].peer, msg)
	else:
		regions[r].queue.append(msg)

func _region_down(r: Vector2i) -> void:
	var g: Dictionary = regions[r]
	regions.erase(r)
	print("region %s down" % r)
	if stopping:
		return
	# players it owned come back from their last saved state, on a fresh process
	for pid: int in players:
		var pl: Dictionary = players[pid]
		if pl.owner == r:
			pl.owner = null
			if moving.has(pid):
				moving[pid].from = null
			elif online.has(pid):
				_adopt(pid)
	var requeue: Array = g.queue.filter(func(m: Array) -> bool: return m[0] != "adopt")
	for pid: int in moving.keys():
		if moving[pid].to == r:
			_send_adopt(pid)
	for m: Array in requeue:
		_to_region(r, m)
	if g.waiters:
		_ensure(r)
		if regions.has(r):
			regions[r].waiters = g.waiters

func _region_msg(peer: int, m: Array) -> void:
	if m[0] == "ready":
		if m.size() == 4 and m[1] == secret and regions.has(Vector2i(m[2], m[3])):
			var r := Vector2i(m[2], m[3])
			var g: Dictionary = regions[r]
			g.peer = peer
			g.ready = true
			inner.send(peer, ["realm", claims, _ally_map()])
			for q: Array in g.queue:
				inner.send(peer, q)
			g.queue = []
			for pid: int in g.waiters:
				if online.has(pid):
					pub.send(online[pid].peer, ["region", r.x, r.y, g.port])
			g.waiters = []
			print("region %s ready on port %d" % [r, g.port])
		else:
			inner.kick(peer)
		return
	var from: Variant = null
	for r: Vector2i in regions:
		if regions[r].peer == peer:
			from = r
	if from == null:
		inner.kick(peer)
		return
	match m[0]:
		"handoff":  # pid, epoch, state, to
			var pid: int = m[1]
			if players[pid].owner != from or players[pid].epoch != m[2] or moving.has(pid):
				inner.send(peer, ["drop", pid, m[2]])
				return
			players[pid].state = m[3]
			dirty = true
			moving[pid] = {"from": from, "to": m[4], "t": Time.get_unix_time_from_system()}
			_send_adopt(pid)
		"adopted":  # pid, epoch
			var pid: int = m[1]
			if not moving.has(pid) or players[pid].epoch != m[2] or moving[pid].to != from:
				inner.send(peer, ["drop", pid, m[2]])
				return
			if moving[pid].from != null:
				_to_region(moving[pid].from, ["drop", pid, m[2] - 1])
			moving.erase(pid)
			players[pid].owner = from
			dirty = true
			for fx: Dictionary in pending_fx.get(pid, []):
				inner.send(peer, ["pfx", pid, fx])
			pending_fx.erase(pid)
			if online.has(pid):
				pub.send(online[pid].peer, ["owner", from.x, from.y, m[2], regions[from].port])
			else:
				inner.send(peer, ["gone", pid])
		"save", "release":  # pid, epoch, state
			var pid: int = m[1]
			if players[pid].owner != from or players[pid].epoch != m[2] or moving.has(pid):
				return
			players[pid].state = m[3]
			dirty = true
			if m[0] == "release":
				players[pid].owner = null
				if online.has(pid):  # they came back while we were letting go
					_adopt(pid)
		"pos":
			for row: Array in m[1]:
				where[row[0]] = [row[1], row[2]]
		"world":  # to-region, op
			_to_region(m[1], ["world", m[2]])
		"pfx":  # pid, fx
			_to_player(m[1], m[2])
		"claim":
			claims[m[1]] = {"x": m[2], "z": m[3], "owner": m[4]}
			_realm()
		"alarm":  # owner, text
			for o: int in _people(m[1]):
				_say(o, "info", "", m[2])
		"unclaim":
			if claims.erase(m[1]):
				_realm()
		"news":
			_news(m[1])
		"idle":
			var g: Dictionary = regions[from]
			var busy: bool = not g.waiters.is_empty()
			for pid: int in players:
				busy = busy or players[pid].owner == from or (moving.has(pid) and from in [moving[pid].to, moving[pid].from])
			if not busy:
				g.stopping = true
				inner.send(peer, ["quit"])

func _to_player(pid: int, fx: Dictionary) -> void:
	if not players.has(pid):
		return
	if moving.has(pid):
		pending_fx.get_or_add(pid, []).append(fx)
	elif players[pid].owner != null:
		_to_region(players[pid].owner, ["pfx", pid, fx])
	elif fx.has("give"):  # signed out before the result arrived
		Items.give(players[pid].state.inv, fx.give)
		dirty = true

# ---------------------------------------------------------------- who owns a player

func _adopt(pid: int) -> void:
	var s: Dictionary = players[pid].state
	moving[pid] = {"from": null, "to": Cfg.region_of(s.x, s.z), "t": Time.get_unix_time_from_system()}
	_send_adopt(pid)

func _send_adopt(pid: int) -> void:
	var pl: Dictionary = players[pid]
	pl.epoch += 1
	moving[pid].t = Time.get_unix_time_from_system()
	_to_region(moving[pid].to, ["adopt", pid, pl.epoch, pl.name, pl.state, pl.get("look", Look.random(pid))])

func _abort_move(pid: int) -> void:
	var m: Dictionary = moving[pid]
	if m.from == null:
		if online.has(pid):
			_send_adopt(pid)
		else:
			moving.erase(pid)
		return
	moving.erase(pid)
	players[pid].epoch += 1  # a late "adopted" now carries a stale epoch and is refused
	_to_region(m.from, ["keep", pid, players[pid].epoch])
	for fx: Dictionary in pending_fx.get(pid, []):
		_to_region(m.from, ["pfx", pid, fx])
	pending_fx.erase(pid)

# ---------------------------------------------------------------- clients

func _client_gone(peer: int) -> void:
	var pid: int = peers.get(peer, 0)
	peers.erase(peer)
	if pid and online.has(pid) and online[pid].peer == peer:
		online.erase(pid)
		where.erase(pid)
		players[pid].seen = Time.get_unix_time_from_system()
		dirty = true
		if players[pid].owner != null and not moving.has(pid):
			_to_region(players[pid].owner, ["gone", pid])
		_news("%s has left the world" % players[pid].name)

func _client_msg(peer: int, m: Array) -> void:
	var pid: int = peers.get(peer, 0)
	if pid == 0:
		if m[0] == "login" and Link.ok(m.slice(0, 4), [TYPE_STRING, TYPE_STRING, TYPE_INT]):
			_login(peer, m[1], m[2], m[3], m[4] if m.size() > 4 else null)
		return
	match m[0]:
		"need":
			if not Link.ok(m, [TYPE_INT, TYPE_INT]):
				return
			var r := Vector2i(m[1], m[2])
			var at: Variant = moving[pid].to if moving.has(pid) else players[pid].owner
			# only the player's own region and its neighbours, or anyone could start every server
			if at == null or absi(r.x - at.x) > 1 or absi(r.y - at.y) > 1:
				return
			_ensure(r)
			if not regions.has(r):
				return
			if regions[r].ready and not regions[r].stopping:
				pub.send(peer, ["region", r.x, r.y, regions[r].port])
			elif pid not in regions[r].waiters:
				regions[r].waiters.append(pid)
		"chat":
			if not Link.ok(m, [TYPE_STRING]):
				return
			var now := Time.get_ticks_msec()
			if now - online[pid].chat_t < 400:
				return
			online[pid].chat_t = now
			_chat(pid, m[1].strip_edges().left(240))

func _login(peer: int, name_in: String, token: String, proto: int, look: Variant) -> void:
	var no := func(why: String) -> void: pub.send(peer, ["refused", why])
	if proto != Cfg.PROTO:
		no.call("This game version doesn't match the world. Please update.")
		return
	var nm := name_in.strip_edges()
	var re := RegEx.create_from_string("^[\\p{L}0-9_-]{3,16}$")
	if re.search(nm) == null or token.length() < 16 or token.length() > 128:
		no.call("Names are 3 to 16 letters, digits, - or _.")
		return
	var pid: int = by_name.get(nm.to_lower(), 0)
	if pid == 0:
		pid = next_id
		next_id += 1
		players[pid] = {"name": nm, "tok": token.sha256_text(), "state": _new_state(), "owner": null, "epoch": 0, "ally": 0, "seen": 0.0}
		by_name[nm.to_lower()] = pid
		dirty = true
	elif players[pid].tok != token.sha256_text():
		no.call("That name belongs to another player.")
		return
	if Look.ok(look) and players[pid].get("look") != look:
		players[pid].look = look
		dirty = true
		for r: Variant in [players[pid].owner, moving[pid].to if moving.has(pid) else null]:
			if r != null:
				_to_region(r, ["look", pid, look])
	if online.has(pid):
		pub.send(online[pid].peer, ["refused", "You signed in from somewhere else."])
		peers[online[pid].peer] = 0
	peers[peer] = pid
	online[pid] = {"peer": peer, "chat_t": 0}
	var expires := int(Time.get_unix_time_from_system()) + 86400
	var pl: Dictionary = players[pid]
	pub.send(peer, ["welcome", pid, pl.name, expires, ticket(secret, pid, expires), Time.get_unix_time_from_system(), pl.state.x, pl.state.y, pl.state.z])
	_send_ally(pid)
	_news("%s has entered the world" % pl.name)
	_wards()
	if pl.owner != null and not moving.has(pid):
		pub.send(peer, ["owner", pl.owner.x, pl.owner.y, pl.epoch, regions[pl.owner].port])
	elif not moving.has(pid):
		_adopt(pid)

static func ticket(key: String, pid: int, expires: int) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), ("%d|%d" % [pid, expires]).to_utf8_buffer())

func _new_state() -> Dictionary:
	var x := Cfg.SPAWN.x + randf_range(-3, 3)
	var z := Cfg.SPAWN.y + randf_range(-3, 3)
	var inv := Items.START.duplicate()
	Items.give(inv, kit)
	return {"x": x, "y": world.height(x, z) + 0.5, "z": z, "yaw": 0.0, "hp": 100.0, "max_hp": 100.0, "hunger": 100.0, "stam": 100.0, "warm": 0.0,
		"inv": inv, "gear": {}, "wear": {}, "held": "", "ways": [], "seen": [], "bed": null, "dead": false}

# ---------------------------------------------------------------- chat and alliances

func _say(pid: int, kind: String, who: String, text: String) -> void:
	if online.has(pid):
		pub.send(online[pid].peer, ["chat", kind, who, text])

func _news(text: String) -> void:
	for pid: int in online:
		_say(pid, "news", "", text)

func _chat(pid: int, text: String) -> void:
	if text == "":
		return
	var me: Dictionary = players[pid]
	if not text.begins_with("/"):
		for o: int in online:
			_say(o, "all", me.name, text)
		return
	var cmd := text.get_slice(" ", 0)
	var arg := text.substr(cmd.length()).strip_edges()
	var al: Dictionary = alliances.get(me.ally, {})
	var tell := func(s: String) -> void: _say(pid, "info", "", s)
	match cmd:
		"/a":
			if not al:
				tell.call("You are not in an alliance.")
				return
			for o: int in al.members:
				_say(o, "ally", me.name, arg)
		"/found":
			if al:
				tell.call("Leave your alliance first: /leave")
			elif arg.length() < 3 or arg.length() > 24:
				tell.call("Usage: /found NAME (3 to 24 letters)")
			elif alliances.values().any(func(a: Dictionary) -> bool: return a.name.to_lower() == arg.to_lower()):
				tell.call("That name is taken.")
			else:
				alliances[next_id] = {"name": arg, "leader": pid, "members": [pid], "invites": []}
				me.ally = next_id
				next_id += 1
				_news("%s founded the alliance %s" % [me.name, arg])
				_realm()
		"/invite":
			var o: int = by_name.get(arg.to_lower(), 0)
			if not al:
				tell.call("Found an alliance first: /found NAME")
			elif o == 0:
				tell.call("No player is called %s." % arg)
			elif players[o].ally:
				tell.call("%s is already in an alliance." % arg)
			else:
				if o not in al.invites:
					al.invites.append(o)
				tell.call("Invited %s." % players[o].name)
				_say(o, "info", "", "%s invites you to %s. Type /join %s" % [me.name, al.name, al.name])
				dirty = true
		"/join":
			for aid: int in alliances:
				var a: Dictionary = alliances[aid]
				if a.name.to_lower() == arg.to_lower() and pid in a.invites and not al:
					a.invites.erase(pid)
					a.members.append(pid)
					me.ally = aid
					for o: int in a.members:
						_say(o, "info", "", "%s joined %s." % [me.name, a.name])
					_realm()
					return
			tell.call("You need an invitation to that alliance, and can only be in one.")
		"/leave":
			if al:
				al.members.erase(pid)
				tell.call("You left %s." % al.name)
				if al.members.is_empty():
					alliances.erase(me.ally)
				elif al.leader == pid:
					al.leader = al.members[0]
				me.ally = 0
				_realm()
		"/kick":
			var o: int = by_name.get(arg.to_lower(), 0)
			if not al or al.leader != pid:
				tell.call("Only an alliance's leader can do that.")
			elif o == pid or o not in al.members:
				tell.call("%s is not one of your members." % arg)
			else:
				al.members.erase(o)
				players[o].ally = 0
				_say(o, "info", "", "You were put out of %s." % al.name)
				tell.call("%s is no longer in %s." % [players[o].name, al.name])
				_realm()
		"/who":
			tell.call("%d online: %s" % [online.size(), ", ".join(online.keys().slice(0, 30).map(func(o: int) -> String: return players[o].name))])
		_:
			tell.call("/a TEXT  /found NAME  /invite PLAYER  /join ALLIANCE  /leave  /kick PLAYER  /who")

func _people(pid: int) -> Array:
	var al: Dictionary = alliances.get(players[pid].ally, {}) if players.has(pid) else {}
	return al.members if al else [pid]

## A claim is warded once everyone who shares it has been gone a while, so that nobody loses their home
## overnight; signing out in the middle of a raid does not help. One nobody returns to for weeks lapses.
func _wards() -> void:
	var now := Time.get_unix_time_from_system()
	for pid: int in online:
		players[pid].seen = now
	var changed := false
	for c: Dictionary in claims.values():
		var last := 0.0
		for o: int in _people(c.owner):
			if players.has(o):
				last = maxf(last, players[o].seen)
		var ward := now - last > ward_after
		var lapsed := now - last > LAPSE_AFTER
		if ward != c.get("ward", false) or lapsed != c.get("lapsed", false):
			c["ward"] = ward
			c["lapsed"] = lapsed
			changed = true
	if changed:
		_realm()

func _ally_map() -> Dictionary:
	var out := {}
	for aid: int in alliances:
		for pid: int in alliances[aid].members:
			out[pid] = [aid, alliances[aid].name]
	return out

## Claims and alliances changed: every region judges friend or foe from this.
func _realm() -> void:
	dirty = true
	var msg := ["realm", claims, _ally_map()]
	for g: Dictionary in regions.values():
		if g.ready:
			inner.send(g.peer, msg)
	for pid: int in online:
		_send_ally(pid)

func _send_ally(pid: int) -> void:
	var al: Dictionary = alliances.get(players[pid].ally, {})
	var names := []
	for o: int in al.get("members", []):
		names.append(players[o].name)
	pub.send(online[pid].peer, ["alliance", al.get("name", ""), names])

func _send_allies() -> void:
	for al: Dictionary in alliances.values():
		var rows := []
		for pid: int in al.members:
			if online.has(pid) and where.has(pid):
				rows.append([pid, players[pid].name, where[pid][0], where[pid][1]])
		if rows.size() > 1:
			for pid: int in al.members:
				if online.has(pid):
					pub.send(online[pid].peer, ["allies", rows], false)
