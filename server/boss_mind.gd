class_name BossMind
extends RefCounted
## How a great foe fights. Knows nothing of networks: it is told who stands where, and says what it does.
## step() returns events: ["do", move, hold, x, z, yaw, tx, tz], ["blow", pid, dmg, push Vector2, chill],
## ["mark", wait, r, [[x, z]...]], ["wake"], ["rage"], ["broken"], ["rise"], ["sleep"].

enum { ASLEEP, WAKING, FREE, MOVING, BROKEN, RAGING }

var kind := ""
var def: Dictionary
var home := Vector2.ZERO
var floor_y := 0.0
var at := Vector2.ZERO
var yaw := 0.0
var hp := 1.0
var full := 1.0
var phase := 1
var state := ASLEEP
var clock := 0.0        ## seconds in this state
var going := false      ## walking, for whoever draws it
var stance := 0.0       ## what is left before it breaks
var quiet := 0.0        ## seconds since its footing was last shaken
var move := ""
var mv := {}
var hold := 0.0
var last := 0.0         ## the move's clock at the end of the previous step
var from := Vector2.ZERO
var land := Vector2.ZERO
var struck := {}        ## [blow, who] pairs already dealt in this move
var marks := []         ## {t, r, at, dmg, push}: bursts on their way
var pause := 1.0
var side := 1.0
var foe := 0
var fickle := 5.0
var empty := 0.0
var crowd := 1
var before := ""        ## the move before, so as not to repeat itself
var links := 0          ## how long the present combination is
var fought := {}        ## everyone who took part: who -> when last seen in the arena
var time := 0.0
var rng := RandomNumberGenerator.new()

func _init(k: String, x: float, y: float, z: float, facing := 0.0) -> void:
	kind = k
	def = Bosses.KIND[k]
	home = Vector2(x, z)
	at = home
	floor_y = y
	yaw = facing
	full = def.hp
	hp = full
	stance = def.stance
	rng.randomize()

func awake() -> bool: return state != ASLEEP

## The state as one number for the snapshots: 10 asleep, 11 standing, 12 walking, 13 mid-move,
## 14 broken, 15 raging or waking; 20 and up in the second phase.
func act() -> int:
	return [10, 15, 12 if going else 11, 13, 14, 15][state] + (10 if phase == 2 else 0)

func step(dt: float, foes: Array) -> Array:
	var out := []
	time += dt
	clock += dt
	quiet += dt
	going = false
	var here := foes.filter(func(f: Dictionary) -> bool: return Vector2(f.x, f.z).distance_to(home) < def.field and absf(f.y - floor_y) < 9.0)
	_bursts(here, out)
	if state == ASLEEP:
		if here.any(func(f: Dictionary) -> bool: return Vector2(f.x, f.z).distance_to(at) < def.notice):
			_go(WAKING)
			out.append(["wake"])
		else:
			return out
	for f: Dictionary in here:
		fought[f.pid] = time
	empty = 0.0 if here else empty + dt
	if empty > Bosses.EMPTY:
		_sleep()
		out.append(["sleep"])
		return out
	if here.size() > crowd:  # it grows with the odds against it, and does not shrink back
		var k := 1.0 + Bosses.CROWD * (here.size() - 1)
		hp *= def.hp * k / full
		full = def.hp * k
		crowd = here.size()
	if quiet > def.stance / 13.0 and state != BROKEN:
		stance = minf(stance + 13.0 * dt, def.stance)
	var t := _target(here, dt)
	match state:
		WAKING:
			if t: _face(t, dt, 1.0)
			if clock >= Bosses.RISE:
				_free(0.1)
		RAGING:
			if clock >= Bosses.RAGE:
				_begin(def.after_rage, t, out)
		BROKEN:
			if clock >= Bosses.DOWN:
				stance = def.stance
				if phase == 1 and hp < full * def.rage_at:
					_change()
					out.append(["rage"])
				else:
					out.append(["rise"])
					_free(0.5)
		FREE:
			_between(t, dt, out)
		MOVING:
			_moving(here, t, dt, out)
	return out

func _go(s: int) -> void:
	state = s
	clock = 0.0

func _free(rest: float) -> void:
	_go(FREE)
	links = 0
	pause = rest
	side = 1.0 if rng.randf() < 0.5 else -1.0

func _sleep() -> void:
	_go(ASLEEP)
	at = home
	yaw = 0.0
	phase = 1
	crowd = 1
	full = def.hp
	hp = full
	stance = def.stance
	empty = 0.0
	foe = 0
	marks = []
	fought = {}

func _target(here: Array, dt: float) -> Dictionary:
	fickle -= dt
	var best := {}
	var low := 1e9
	for f: Dictionary in here:
		if f.pid == foe and fickle > 0.0:
			return f
		var d := Vector2(f.x, f.z).distance_to(at) * rng.randf_range(0.6, 1.4)
		if d < low:
			low = d
			best = f
	fickle = rng.randf_range(4.0, 9.0)
	foe = best.get("pid", 0)
	return best

func _face(t: Dictionary, dt: float, k: float) -> void:
	var want := atan2(t.x - at.x, t.z - at.y)
	yaw = rotate_toward(yaw, want, def.turn * k * dt)

## x to its right... as seen from behind it, and y straight ahead.
func local(x: float, z: float) -> Vector2:
	var d := Vector2(x, z) - at
	var f := Vector2(sin(yaw), cos(yaw))
	return Vector2(d.x * f.y - d.y * f.x, d.dot(f))

func _between(t: Dictionary, dt: float, out: Array) -> void:
	if t.is_empty():
		return
	pause -= dt
	var l := local(t.x, t.z)
	var d := l.length()
	_face(t, dt, 1.0)
	if pause <= 0.0:
		var name_ := choose(d, absf(atan2(l.x, l.y)) > 1.6)
		if name_ != "":
			_begin(name_, t, out)
			return
	# close in, or circle at the edge of its reach while it makes up its mind
	var to := (Vector2(t.x, t.z) - at) / maxf(d, 0.01)
	var way := Vector2.ZERO
	var speed: float = def.walk
	if d > def.near + 1.5:
		way = to
		if d > def.near + 4.0: speed = def.run
	else:
		way = Vector2(-to.y, to.x) * side
		if d < def.near - 1.5: way = (way - to).normalized()
	_shift(way * speed * dt)
	going = true

func _shift(by: Vector2) -> void:
	at += by
	var o := at - home
	if o.length() > def.arena:
		at = home + o.normalized() * def.arena

## Something fitting the distance, and rarely the same thing twice.
func choose(d: float, behind: bool) -> String:
	var sum := 0.0
	var odds := {}
	for k: String in def.moves:
		var q: Dictionary = def.moves[k]
		if not q.has("range") or q.get("phase", 1) > phase or d < q.range[0] or d > q.range[1] or q.get("behind", false) != behind:
			continue
		odds[k] = q.weight * (0.25 if k == before else 1.0)
		sum += odds[k]
	var u := rng.randf() * sum
	for k: String in odds:
		u -= odds[k]
		if u <= 0.0:
			return k
	return ""

func _begin(name_: String, t: Dictionary, out: Array) -> void:
	move = name_
	before = name_
	mv = def.moves[name_]
	hold = 0.0
	if mv.has("pause") and rng.randf() < (0.45 if phase == 1 else 0.6):
		hold = mv.hold * rng.randf_range(0.6, 1.0)
	last = 0.0
	from = at
	land = Vector2(t.get("x", at.x), t.get("z", at.y))
	struck = {}
	links += 1
	_go(MOVING)
	out.append(["do", name_, hold, at.x, at.y, yaw, land.x, land.y])

func _moving(here: Array, t: Dictionary, dt: float, out: Array) -> void:
	var e := Bosses.eased(mv, hold, clock)
	if t and last < mv.turn:
		_face(t, dt, 1.0 if links == 1 else 1.5)
	if mv.has("leap"):
		if last < mv.lock and t:  # aims a little ahead of its shadow
			var to := Vector2(t.x, t.z) - at
			land = at + to.limit_length(maxf(to.length() - 1.2, 0.0))
			if (land - home).length() > def.arena: land = home + (land - home).normalized() * def.arena
			from = at
		var k := clampf((e - mv.leap[0]) / (mv.leap[1] - mv.leap[0]), 0.0, 1.0)
		if e >= mv.leap[0]: at = from.lerp(land, k)
	var ran := Bosses.driven(mv, e) - Bosses.driven(mv, last)
	if ran != 0.0:
		if t and ran > 0.0 and not mv.has("range") or t and ran > 0.0 and mv.range[0] < 8.0:  # it does not run past whom it is hitting
			ran = minf(ran, maxf(local(t.x, t.z).length() - def.body - 0.9, 0.0))
		_shift(Vector2(sin(yaw), cos(yaw)) * ran)
	for i in mv.hits.size():
		_deal(i, mv.hits[i], here, e, out)
	last = e
	if clock >= mv.len + hold:
		var next := ""
		if t and links < (3 if phase == 1 else 5) and local(t.x, t.z).length() < 9.0:
			var u := rng.randf()
			for k: String in mv.get("then", {}):
				if def.moves[k].get("phase", 1) > phase: continue
				u -= mv.then[k]
				if u <= 0.0:
					next = k
					break
		if next != "":
			_begin(next, t, out)
		else:
			_free(rng.randf_range(def.rest[0], def.rest[1]) * (1.0 if phase == 1 else 0.6))
	elif _chained(e, t, out):
		return

## A combination flows: the follow-up starts before the first swing has fully come to rest.
func _chained(e: float, t: Dictionary, out: Array) -> bool:
	if t.is_empty() or struck.has("tried") or mv.get("then", {}).is_empty() or links >= (3 if phase == 1 else 5):
		return false
	var done: float = 0.0
	for h: Dictionary in mv.hits:
		if h.get("phase", 1) <= phase and h.kind != "ring": done = maxf(done, h.get("to", h.t))
	if e < done + Bosses.LAG + 0.22:
		return false
	struck["tried"] = true
	if local(t.x, t.z).length() > 9.0:
		return false
	var u := rng.randf()
	for k: String in mv.then:
		if def.moves[k].get("phase", 1) > phase: continue
		u -= mv.then[k]
		if u <= 0.0:
			_begin(k, t, out)
			return true
	links = 99  # no second thoughts at the end of the swing
	return false

func _deal(i: int, h: Dictionary, here: Array, e: float, out: Array) -> void:
	if h.get("phase", 1) > phase:
		return
	var a: float = last - Bosses.LAG
	var b: float = e - Bosses.LAG
	if h.kind == "mark":
		if last <= h.t and e > h.t and here:
			var spots := here.map(func(f: Dictionary) -> Array: return [f.x, f.z])
			marks.append({"t": time + h.wait + Bosses.LAG, "r": h.r, "at": spots, "dmg": h.dmg, "push": h.push})
			out.append(["mark", h.wait, h.r, spots])
		return
	var end: float = h.get("to", h.t)
	if h.kind == "ring":
		end = h.t + h.r / h.v
	if b < h.t or a >= end and a >= h.t:
		return
	var lap := int((b - h.t) / h.every) if h.has("every") else 0
	var turn := Bosses.swept(mv, b)
	for f: Dictionary in here:
		var key := [i, f.pid, lap]
		if struck.has(key):
			continue
		var l := local(f.x, f.z).rotated(turn)
		var hit := Bosses.catches(h, l, f.y - floor_y, maxf(b - h.t, 0.0) * h.get("v", 0.0), maxf(a - h.t, 0.0) * h.get("v", 0.0))
		if hit:
			struck[key] = true
			out.append(["blow", f.pid, h.dmg, _away(f) * h.push, h.get("chill", false)])

func _away(f: Dictionary) -> Vector2:
	var d := Vector2(f.x, f.z) - at
	return d.normalized() if d.length() > 0.1 else Vector2(sin(yaw), cos(yaw))

func _bursts(here: Array, out: Array) -> void:
	for m: Dictionary in marks:
		if time < m.t: continue
		for f: Dictionary in here:
			for s: Array in m.at:
				if Vector2(f.x - s[0], f.z - s[1]).length() < m.r + 0.35 and f.y - floor_y < 2.5:
					out.append(["blow", f.pid, m.dmg, Vector2(f.x - s[0], f.z - s[1]).normalized() * m.push, true])
					break
	marks = marks.filter(func(m: Dictionary) -> bool: return time < m.t)

## Someone strikes it. Returns {dmg, crit, broke, dead, rage}; no damage while it cannot be hurt.
func hurt(dmg: float, shock: float) -> Dictionary:
	if state in [ASLEEP, WAKING, RAGING] or hp <= 0.0 or flying():
		return {"dmg": 0.0}
	var r := {"dmg": dmg, "crit": false}
	if state == BROKEN:
		if clock < 90.0 and not struck.has("crit"):
			struck["crit"] = true
			r.dmg = dmg * Bosses.CRIT
			r.crit = true
			clock = maxf(clock, Bosses.DOWN - 2.2)  # it comes round soon after
		else:
			r.dmg = dmg * 1.15
	else:
		stance -= shock / (1.0 + 0.5 * (crowd - 1))
		quiet = 0.0
		if stance <= 0.0:
			struck = {}
			marks = []
			_go(BROKEN)
			r["broke"] = true
	hp -= r.dmg
	if phase == 1: hp = maxf(hp, full * 0.2)  # nobody fells it before it has shown all it has
	if hp <= 0.0:
		hp = 0.0
		r["dead"] = true
	elif phase == 1 and hp < full * def.rage_at and state != BROKEN:
		_change()
		r["rage"] = true
	return r

func _change() -> void:
	phase = 2
	stance = def.stance
	_go(RAGING)

func flying() -> bool:
	if state != MOVING or not mv.has("leap"): return false
	var e := Bosses.eased(mv, hold, clock)
	return e > mv.leap[0] + 0.12 and e < mv.leap[1] - 0.08
