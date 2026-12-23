class_name Session
extends Node
## The client's side of the network: one link to the coordinator, plus one to every region
## within sight. Crossing a border never reconnects anything. The next region is already
## linked and streaming, so only `owner` changes. Holds no visuals; the test bots use it too.

signal welcomed(x: float, y: float, z: float)
signal refused(why: String)
signal lost
signal placed(x: float, y: float, z: float, forced: bool)
signal entities(r: Vector2i, players: Array, mobs: Array)
signal region_opened(r: Vector2i)
signal region_closed(r: Vector2i)
signal struct_set(r: Vector2i, id: String, s: Dictionary)
signal struct_gone(r: Vector2i, id: String)
signal node_changed(r: Vector2i, key: String, alive: bool)
signal site_changed(r: Vector2i, q: int, st: Dictionary)
signal chat(kind: String, who: String, text: String)
signal event(m: Array)  ## me, ouch, got, toast, thud, box, res: anything the HUD reacts to

const LINK_AT := 175.0
const DROP_AT := 235.0

var hub := Link.new()
var host := ""
var pid := 0
var player_name := ""
var ticket := []
var clock_skew := 0.0
var owner_region: Variant = null
var epoch := 0
var regions := {}  # Vector2i -> {link, port, open, structs, gone, sites, found_by}
var asked := {}    # Vector2i -> ms
var names := {}    # pid -> [name, alliance, look]
var me := {}
var alliance := ""
var members := []
var allies := []
var pending := {}  # seq -> {name, args, cb, tries, at}
var seq := 0
var pos := [0.0, 0.0, 0.0]
var last_mv := 0
var last_links := 0
var stats := {"handoffs": 0}

var look := Look.random()  ## set before start
var again := Callable()
var redial := 0      # when to knock again, while waiting for a world to come up
var give_up := 0
var knock := Callable()

## patience: seconds to keep trying while a world is still starting. before_knock runs ahead of each try.
func start(address: String, name_: String, token: String, patience := 0.0, before_knock := Callable()) -> Error:
	give_up = Time.get_ticks_msec() + int(patience * 1000)
	knock = before_knock
	return _dial(address, name_, token)

func _dial(address: String, name_: String, token: String) -> Error:
	redial = Time.get_ticks_msec() + 1500
	again = _dial.bind(address, name_, token)
	host = address.get_slice(":", 0)
	var port := int(address.get_slice(":", 1)) if ":" in address else Cfg.COORD_PORT
	hub.opened.connect(func(_p: int) -> void: hub.send(1, ["login", name_, token, Cfg.PROTO, look]))
	hub.message.connect(func(_p: int, m: Array) -> void: _hub(m))
	return hub.dial(host, port)

func stop() -> void:
	hub.close()
	for r: Vector2i in regions:
		regions[r].link.close()
	regions.clear()

func now() -> float:
	return Time.get_unix_time_from_system() + clock_skew

func _process(_dt: float) -> void:
	if hub.live and not hub.poll() and Time.get_ticks_msec() > give_up:
		lost.emit()
		return
	# ENet doubles the wait between its own tries, which would leave people staring at the menu
	if pid == 0 and hub.up().is_empty() and Time.get_ticks_msec() > redial and Time.get_ticks_msec() < give_up:
		hub.close()
		hub = Link.new()
		if knock.is_valid():
			knock.call()
		again.call()
	for r: Vector2i in regions.keys():
		if regions.has(r) and not regions[r].link.poll():
			_close(r)
	var t := Time.get_ticks_msec()
	for s: int in pending.keys():
		var a: Dictionary = pending[s]
		if a.at > 0 and t >= a.at:
			a.at = 0
			_send_act(s)

## Call every frame with where the player is.
func update(x: float, y: float, z: float, yaw: float, anim: int) -> void:
	pos = [x, y, z]
	var t := Time.get_ticks_msec()
	if t - last_mv >= 66:
		last_mv = t
		for g: Dictionary in regions.values():
			if g.open:
				g.link.send(1, ["mv", x, y, z, yaw, anim], false)
	if t - last_links >= 400 and pid:
		last_links = t
		var c := Cfg.region_of(x, z)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var r := c + Vector2i(dx, dz)
				if not regions.has(r) and Cfg.outside(r, x, z) < LINK_AT and t - asked.get(r, -9999) > 1500:
					asked[r] = t
					hub.send(1, ["need", r.x, r.y])
		for r: Vector2i in regions.keys():
			if r != owner_region and Cfg.outside(r, x, z) > DROP_AT:
				_close(r)

## Sends an action to whichever server owns the player. cb(ok, text) is optional.
func act(name_: String, args: Array, cb := Callable()) -> void:
	seq += 1
	pending[seq] = {"name": name_, "args": args, "cb": cb, "tries": 0, "at": 0}
	_send_act(seq)

func _send_act(s: int) -> void:
	var a: Dictionary = pending[s]
	a.tries += 1
	if a.tries > 40:
		_done(s, false, "")
	elif owner_region != null and regions.has(owner_region) and regions[owner_region].open:
		regions[owner_region].link.send(1, ["act", s, a.name, a.args])
	else:
		a.at = Time.get_ticks_msec() + 150

func _done(s: int, ok: bool, text: String) -> void:
	var a: Dictionary = pending.get(s, {})
	pending.erase(s)
	if a and a.cb.is_valid():
		a.cb.call(ok, text)
	if text != "":
		event.emit(["toast", text])

func say(text: String) -> void:
	hub.send(1, ["chat", text])

func _hub(m: Array) -> void:
	match m[0]:
		"refused":
			refused.emit(m[1])
			stop()
		"welcome":
			pid = m[1]
			player_name = m[2]
			ticket = [m[3], m[4]]
			clock_skew = m[5] - Time.get_unix_time_from_system()
			pos = [m[6], m[7], m[8]]
			welcomed.emit(m[6], m[7], m[8])
		"region":
			_open(Vector2i(m[1], m[2]), m[3])
		"owner":
			_open(Vector2i(m[1], m[2]), m[4])
			_owned_by(Vector2i(m[1], m[2]), m[3])
		"chat":
			chat.emit(m[1], m[2], m[3])
		"alliance":
			alliance = m[1]
			members = m[2]
		"allies":
			allies = m[1]

func _owned_by(r: Vector2i, e: int) -> void:
	if e > epoch:
		if owner_region != null and owner_region != r:
			stats.handoffs += 1
		epoch = e
		owner_region = r

func _open(r: Vector2i, port: int) -> void:
	if regions.has(r):
		if regions[r].port == port and regions[r].link.live:
			return
		_close(r)
	var l := Link.new()
	regions[r] = {"link": l, "port": port, "open": false, "structs": {}, "gone": {}, "sites": {}, "found_by": ""}
	l.opened.connect(func(_p: int) -> void: l.send(1, ["hello", pid, ticket[0], ticket[1]]))
	l.message.connect(func(_p: int, m: Array) -> void: _region(r, m))
	l.dial(host, port)

func _close(r: Vector2i) -> void:
	var g: Dictionary = regions[r]
	regions.erase(r)
	g.link.close()
	region_closed.emit(r)

func _region(r: Vector2i, m: Array) -> void:
	if not regions.has(r):
		return
	var g: Dictionary = regions[r]
	match m[0]:
		"snap":
			g.structs = m[1]
			for k: String in m[2]:
				g.gone[k] = true
			g.sites = m[3]
			g.found_by = m[4]
			names.merge(m[5], true)
			g.open = true
			region_opened.emit(r)
		"ents":
			entities.emit(r, m[2], m[3])
		"names":
			names.merge(m[1], true)
		"own":
			# not a correction: the player has kept walking since the server wrote this position,
			# so listeners only jump if it is far off (a teleport or respawn)
			_owned_by(r, m[1])
			placed.emit(m[2], m[3], m[4], false)
		"corr":
			if r == owner_region:
				placed.emit(m[1], m[2], m[3], true)
		"st":
			g.structs[m[1]] = m[2]
			struct_set.emit(r, m[1], m[2])
		"shp":  # a piece was struck
			if g.structs.has(m[1]):
				g.structs[m[1]].hp = m[2]
		"sd":
			g.structs.erase(m[1])
			struct_gone.emit(r, m[1])
		"node":
			if m[2]:
				g.gone.erase(m[1])
			else:
				g.gone[m[1]] = true
			node_changed.emit(r, m[1], m[2])
		"site":
			g.sites[m[1]] = m[2]
			site_changed.emit(r, m[1], m[2])
		"me":
			if r == owner_region or owner_region == null:
				me = m[1]
				event.emit(m)
		"res":
			if not pending.has(m[1]):
				return
			if not m[2] and m[3] == "~":  # mid-handoff: that server no longer owns us
				pending[m[1]].at = Time.get_ticks_msec() + 120
			else:
				_done(m[1], m[2], m[3])
				event.emit(m)
		_:
			event.emit(m)
