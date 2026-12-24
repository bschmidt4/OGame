extends SceneTree
## Great foes on their own, without a server: every move is fair (seen before it hurts, and a well-timed roll
## escapes it), fights go through all their states, and both bosses can be beaten.
## godot --headless --path . -s tests/duel.gd

var bad := 0
var good := 0

func check(ok: bool, what: String) -> void:
	if ok: good += 1
	else:
		bad += 1
		print("FAIL  ", what)

## Plays a fight against someone who circles, rolls and strikes. Returns what happened.
func fight(kind: String, rng_seed: int, skill: float, damage: float, people := 1) -> Dictionary:
	seed(rng_seed)
	var r := RandomNumberGenerator.new()
	r.seed = rng_seed
	var b := BossMind.new(kind, 0.0, 10.0, 0.0)
	b.rng.seed = rng_seed + 100
	var foes := []
	for i in people: foes.append({"pid": i + 1, "x": 8.0 + i, "y": 10.0, "z": 9.0 - i * 2.0})
	var out := {"moves": {}, "blows": 0, "taken": 0.0, "broken": 0, "crits": 0, "raged": false, "won": false, "time": 0.0, "far": 0.0, "states": {}}
	var due := {}     # pid -> when their next swing is
	var safe := {}
	var last := ""
	while out.time < 420.0 and not out.won:
		out.time += 0.1
		var t: float = out.time
		for f: Dictionary in foes:
			var v := Vector2(f.x - b.at.x, f.z - b.at.y)
			var want: float = b.def.body + (2.2 if fmod(t, 14.0) < 9.0 else 13.0)  # now and then they back right off
			var away := v.normalized() * clampf(want - v.length(), -0.55, 0.55)
			var side := Vector2(-v.y, v.x).normalized() * 0.2
			f.x += away.x + side.x
			f.z += away.y + side.y
			if t > due.get(f.pid, 0.0) and v.length() < b.def.body + 3.6:
				due[f.pid] = t + r.randf_range(0.5, 1.6)
				var h := b.hurt(damage, 7.0)
				if h.get("broke", false): out.broken += 1
				if h.get("crit", false): out.crits += 1
				if h.get("rage", false): out.raged = true
				if h.has("dead"): out.won = true
		for e: Array in b.step(0.1, foes):
			out.states[e[0]] = true
			if e[0] == "do":
				out.moves[e[1]] = out.moves.get(e[1], 0) + 1
			elif e[0] == "rage": out.raged = true
			elif e[0] == "blow" and r.randf() > skill:
				out.blows += 1
				out.taken += e[2]
		out.far = maxf(out.far, b.at.length())
		check(is_finite(b.at.x) and is_finite(b.yaw), "%s stays somewhere real" % kind)
	return out

## Runs one move against somebody standing still at `to`, metres right and ahead. If `dodge`, they roll the
## moment the blow looks to fall, on a screen that is `late` behind the server. Returns the blows that landed.
func lands(kind: String, m: String, to: Vector2, dodge: bool, late: float) -> int:
	var b := BossMind.new(kind, 0.0, 0.0, 0.0)
	b.phase = 2
	b.links = 90
	b.state = BossMind.MOVING
	b.move = m
	b.mv = Bosses.KIND[kind].moves[m]
	b.from = b.at
	b.land = to
	var hits: Array = b.mv.hits
	var foe := {"pid": 1, "x": to.x, "y": 0.0, "z": to.y}
	var n := 0
	var rolls := []
	if dodge:
		for h: Dictionary in hits:
			var falls: float = h.t + (to.length() / h.v if h.kind == "ring" else h.get("wait", 0.0))
			rolls.append(falls + late - 0.10)  # pressed a tenth of a second before it is seen to land
	while b.state == BossMind.MOVING and b.clock < 8.0 or b.marks:
		for e: Array in b.step(0.1, [foe]):
			if e[0] == "blow" and not rolls.any(func(r: float) -> bool: return b.time > r + late and b.time < r + late + Bosses.SAFE): n += 1
	return n

func _init() -> void:
	for kind: String in Bosses.KIND:
		for m: String in Bosses.KIND[kind].moves:
			var mv: Dictionary = Bosses.KIND[kind].moves[m]
			if mv.hits.is_empty() or mv.hits[0].has("every") or mv.hits[0].kind == "body": continue  # stepped out of, not rolled through
			var at := Vector2(0, -3.0 if mv.hits[0].get("back", false) else 3.4)
			check(lands(kind, m, at, false, 0.0) > 0, "%s %s hits someone who stands there" % [kind, m])
			for late: float in [0.0, 0.03, 0.06]:
				check(lands(kind, m, at, true, late) == 0, "%s %s is rolled through with %d ms of lag" % [kind, m, late * 2000])
	for kind: String in Bosses.KIND:
		var def: Dictionary = Bosses.KIND[kind]
		for m: String in def.moves:
			var mv: Dictionary = def.moves[m]
			for h: Dictionary in mv.hits:
				check(h.t >= 0.55, "%s %s: %.2f s is too quick to see coming" % [kind, m, h.t])
				check(h.t < mv.len, "%s %s ends before its blow" % [kind, m])
				if mv.has("pause"): check(mv.pause < h.t, "%s %s hangs after its blow" % [kind, m])
				if h.has("every"): continue
				# somebody standing right in it is caught; a roll begun just before it is not
				check(h.dmg < 60.0, "%s %s cannot fell a fresh player outright" % [kind, m])
			for n: String in mv.get("then", {}): check(def.moves.has(n), "%s %s leads to %s" % [kind, m, n])
		# even a blade that takes a third at a time does not skip the second half
		var b := BossMind.new(kind, 0.0, 0.0, 0.0)
		b.state = BossMind.BROKEN
		b.hp = b.full * 0.6
		b.hurt(b.full * 0.3, 5.0)
		check(b.hp >= b.full * 0.19 and b.hp > 0.0, "%s survives a crushing blow in its first phase" % kind)
		var told := []
		for i in 70: told.append_array(b.step(0.1, [{"pid": 1, "x": 4.0, "y": 0.0, "z": 4.0}]).map(func(e: Array) -> String: return e[0]))
		check("rage" in told and b.phase == 2, "%s changes when it gets up" % kind)
		var seen := {}
		var states := {}
		for s in 8:
			var f := fight(kind, s, 0.7, 15.0)
			seen.merge(f.moves)
			states.merge(f.states)
			check(f.won, "%s falls to someone patient (seed %d, %.0f s)" % [kind, s, f.time])
			check(f.raged, "%s changes on the way" % kind)
			check(f.broken > 0 and f.crits > 0, "%s can be broken and punished" % kind)
			check(f.far < def.field + 2.0, "%s keeps to its arena (went %.1f m)" % [kind, f.far])
			check(f.blows > 3, "%s fights back" % kind)
			print("%s seed %d: %3.0f s, %d blows, %.0f damage, broken %d times" % [kind, s, f.time, f.blows, f.taken, f.broken])
		for m: String in def.moves: check(seen.has(m), "%s uses %s" % [kind, m])
		for e: String in ["wake", "do", "blow", "rise"]: check(states.has(e), "%s: %s happens" % [kind, e])
		var many := fight(kind, 9, 0.7, 20.0, 3)
		check(many.won, "%s falls to three" % kind)
		print("%s against three: %.0f s" % [kind, many.time])
	print("%s: %d checks, %d failures" % ["FAILED" if bad else "ALL PASSED", good + bad, bad])
	quit(1 if bad else 0)
