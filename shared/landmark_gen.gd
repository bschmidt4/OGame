class_name LandmarkGen
## Turns a landmark site into boxes, puzzles, chests and guards, and runs the puzzle rules.
## Pure and seeded: the client builds the geometry, the server only needs the logic.
##
## Vaults are solvable by construction: rooms form a tree from the entrance, gates sit on the
## path to the treasure room, and each gate's puzzle and clue are placed before that gate.

const ROOM := 9.0
const WALL_H := 5.0
const DOOR_W := 2.6
const DOOR_H := 3.4
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const GLYPHS: Array[Color] = [Color(0.95, 0.35, 0.3), Color(0.3, 0.75, 1.0), Color(0.45, 0.95, 0.45), Color(1.0, 0.8, 0.25), Color(0.8, 0.5, 1.0)]

## {boxes, puzzles, gates, elems, clues, mobs, lights}; positions are relative to the site.
static func build(lm: Dictionary) -> Dictionary:
	var d := {"boxes": [], "puzzles": [], "gates": [], "elems": [], "clues": [], "mobs": [], "lights": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = lm.seed
	match lm.type:
		"vault": _vault(d, rng)
		"ruins": _ruins(d, rng)
		"stones": _stones(d, rng)
		"camp": _camp(d, rng)
		"abbey": _abbey(d, rng)
		"rampart": _rampart(d, rng)
		"mural": _mural(d, rng)
		"court": ArenaGen.court(d, rng)
		"lair": ArenaGen.lair(d, rng)
	return d

static func _box(d: Dictionary, p: Vector3, s: Vector3, mat: String, yaw := 0.0, climb := true, tilt := 0.0) -> void:
	d.boxes.append({"p": p, "s": s, "mat": mat, "yaw": yaw, "climb": climb, "tilt": tilt})

## A polygon (counter-clockwise, convex) pushed out to a thickness: gables, wedges, arch stones.
static func _hull(d: Dictionary, p: Vector3, poly: Array, depth: float, mat: String, yaw := 0.0, climb := true) -> void:
	d.boxes.append({"p": p, "s": Vector3(1, 1, depth), "mat": mat, "yaw": yaw, "climb": climb, "tilt": 0.0, "shape": "hull", "poly": poly})

## shape is "spire" (pyramid of n sides), "column" or "stone"; p is the middle of its base.
static func _round(d: Dictionary, shape: String, p: Vector3, s: Vector3, mat: String, n := 8, yaw := 0.0, climb := true) -> void:
	d.boxes.append({"p": p, "s": s, "mat": mat, "yaw": yaw, "climb": climb, "tilt": 0.0, "shape": shape, "n": n})

## A wall panel w wide and h high, standing on p, pierced by a pointed arch.
static func _arch(d: Dictionary, p: Vector3, yaw: float, w: float, h: float, depth: float, ow: float, oh: float, mat: String, climb := true) -> void:
	var spring := maxf(oh - ow * 0.95, oh * 0.35)
	var pts := [Vector2(ow * 0.5, 0), Vector2(ow * 0.5, spring)]
	for i in range(1, 5):  # two arcs that meet in a point
		var a := (PI / 3) * i / 4.0
		pts.append(Vector2(ow * cos(a) - ow * 0.5, spring + sin(a) / 0.8660254 * (oh - spring)))
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		_hull(d, p, [Vector2(a.x, a.y), Vector2(w * 0.5, a.y), Vector2(w * 0.5, b.y), Vector2(b.x, b.y)], depth, mat, yaw, climb)
		_hull(d, p, [Vector2(-w * 0.5, a.y), Vector2(-a.x, a.y), Vector2(-b.x, b.y), Vector2(-w * 0.5, b.y)], depth, mat, yaw, climb)
	if h > oh:
		_hull(d, p, [Vector2(-w * 0.5, oh), Vector2(w * 0.5, oh), Vector2(w * 0.5, h), Vector2(-w * 0.5, h)], depth, mat, yaw, climb)

static func _elem(d: Dictionary, type: String, p: Vector3, puz: int, k: int, need: int, extra := {}) -> void:
	var e := {"type": type, "p": p, "puz": puz, "k": k, "need": need}
	e.merge(extra)
	d.elems.append(e)

# ---------------------------------------------------------------- vault

static func _vault(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(4, 5)
	var plan := plan_vault(rng, n)
	d["plan"] = plan
	var half := n * ROOM * 0.5
	var centre := func(c: Vector2i) -> Vector3:
		return Vector3(c.x * ROOM + ROOM * 0.5 - half, 0, c.y * ROOM + ROOM * 0.5 - half)
	_box(d, Vector3(0, -0.45, 0), Vector3(n * ROOM + 3, 1.0, n * ROOM + 3), "dark", 0, false)
	_box(d, Vector3(0, WALL_H + 0.3, 0), Vector3(n * ROOM + 1.6, 0.6, n * ROOM + 1.6), "stone", 0, false)
	_box(d, Vector3(0, WALL_H + 1.1, 0), Vector3(n * ROOM * 0.66, 1.0, n * ROOM * 0.66), "dark", 0, false)
	_box(d, Vector3(0, WALL_H + 2.1, 0), Vector3(n * ROOM * 0.36, 1.0, n * ROOM * 0.36), "stone", 0, false)
	_round(d, "spire", Vector3(0, WALL_H + 2.6, 0), Vector3(5.2, 2.6, 5.2), "bronze", 4, PI / 4, false)
	# walls: each grid line segment once
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			for k in 4:
				var o := c + DIRS[k]
				var inside := o.x >= 0 and o.y >= 0 and o.x < n and o.y < n
				if inside and k > 1:
					continue
				var mid: Vector3 = centre.call(c) + Vector3(DIRS[k].x, 0, DIRS[k].y) * ROOM * 0.5
				var yaw := PI / 2 if k % 2 == 0 else 0.0
				var open: bool = plan.edges.has(edge_key(c, o)) or (c == plan.entrance and k == plan.entrance_dir)
				_wall(d, mid, yaw, open)
	# outside: buttresses, a stepped roof, and a lit porch so the way in can be seen from afar
	for i in n + 1:
		var t := i * ROOM - half
		for s: float in [-1.0, 1.0]:
			_box(d, Vector3(t, WALL_H * 0.5 + 0.2, s * (half + 0.55)), Vector3(1.3, WALL_H + 1.4, 1.1), "stone", 0, false)
			_box(d, Vector3(s * (half + 0.55), WALL_H * 0.5 + 0.2, t), Vector3(1.1, WALL_H + 1.4, 1.3), "stone", 0, false)
	var porch: Vector3 = centre.call(plan.entrance) + Vector3(0, 0, ROOM * 0.5)
	for s: float in [-1.0, 1.0]:
		_box(d, porch + Vector3(s * 2.1, 2.3, 2.6), Vector3(0.9, 4.6, 0.9), "stone", 0, false)
		_round(d, "column", porch + Vector3(s * 3.1, 0, 3.3), Vector3(0.75, 1.3, 0.75), "bronze", 8, 0.0, false)
		_round(d, "spire", porch + Vector3(s * 3.1, 1.3, 3.3), Vector3(0.5, 0.8, 0.5), "ember", 6, 0.0, false)
	_box(d, porch + Vector3(0, 4.8, 1.6), Vector3(5.8, 0.6, 3.6), "gold", 0, false)
	_box(d, porch + Vector3(0, -0.45, 1.9), Vector3(5.8, 1.0, 3.4), "dark", 0, false)
	for g in plan.gates.size():
		var a: Vector2i = plan.gates[g][0]
		var b: Vector2i = plan.gates[g][1]
		var mid: Vector3 = (centre.call(a) + centre.call(b)) * 0.5
		d.gates.append({"p": mid, "yaw": PI / 2 if a.y == b.y else 0.0, "puz": g})
	for g in plan.gates.size():
		_puzzle(d, rng, g, centre.call(plan.puzzle_rooms[g]), centre.call(plan.clue_rooms[g]))
	var used := {plan.entrance: true, plan.vault: true}
	for r: Vector2i in plan.puzzle_rooms:
		used[r] = true
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			var p: Vector3 = centre.call(c)
			if (x + y) % 2 == 0 or used.has(c):
				d.lights.append(p + Vector3(0, WALL_H - 0.8, 0))
			if used.has(c) or c in plan.clue_rooms:
				continue
			var roll := rng.randf()
			if roll < 0.4:
				d.mobs.append({"kind": "soldier", "p": p, "leash": 3.2})
			elif roll < 0.65:
				_elem(d, "chest", p + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2)), -1, d.elems.size(), plan.comp[c], {"loot": "small"})
			else:
				for s: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]:
					_box(d, p + Vector3(s.x * 2.2, WALL_H * 0.5, s.y * 2.2), Vector3(0.8, WALL_H, 0.8), "stone", 0, false)
	var v: Vector3 = centre.call(plan.vault)
	_box(d, v + Vector3(0, 0.2, 0), Vector3(4, 0.4, 4), "gold", 0, false)
	_elem(d, "chest", v + Vector3(0, 0.4, 0), -1, d.elems.size(), plan.gates.size(), {"loot": "vault"})
	d.lights.append(v + Vector3(0, 3, 0))

static func _wall(d: Dictionary, mid: Vector3, yaw: float, open: bool) -> void:
	if not open:
		_box(d, mid + Vector3(0, WALL_H * 0.5, 0), Vector3(ROOM + 0.6, WALL_H, 0.6), "stone", yaw, false)
		return
	var side := (ROOM + 0.6 - DOOR_W) * 0.5
	var along := Vector3(cos(yaw), 0, -sin(yaw))
	for s: float in [-1.0, 1.0]:
		_box(d, mid + along * s * (DOOR_W + side) * 0.5 + Vector3(0, WALL_H * 0.5, 0), Vector3(side, WALL_H, 0.6), "stone", yaw, false)
	_box(d, mid + Vector3(0, (WALL_H + DOOR_H) * 0.5, 0), Vector3(DOOR_W, WALL_H - DOOR_H, 0.7), "gold", yaw, false)

static func edge_key(a: Vector2i, b: Vector2i) -> String:
	if b < a:
		var t := a
		a = b
		b = t
	return "%d,%d,%d,%d" % [a.x, a.y, b.x, b.y]

## Room graph: {entrance, entrance_dir, edges, comp, gates, puzzle_rooms, clue_rooms, vault}
static func plan_vault(rng: RandomNumberGenerator, n: int) -> Dictionary:
	var entrance := Vector2i(rng.randi_range(0, n - 1), n - 1)
	var parent := {entrance: entrance}
	var depth := {entrance: 0}
	var order: Array[Vector2i] = [entrance]
	var stack: Array[Vector2i] = [entrance]
	var edges := {}
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var opts: Array[Vector2i] = []
		for v in DIRS:
			var o := c + v
			if o.x >= 0 and o.y >= 0 and o.x < n and o.y < n and not parent.has(o):
				opts.append(o)
		if opts.is_empty():
			stack.pop_back()
			continue
		var o: Vector2i = opts[rng.randi_range(0, opts.size() - 1)]
		parent[o] = c
		depth[o] = depth[c] + 1
		edges[edge_key(c, o)] = true
		order.append(o)
		stack.append(o)
	var vault := entrance
	for c in order:
		if depth[c] > depth[vault]:
			vault = c
	var path: Array[Vector2i] = [vault]
	while path[0] != entrance:
		path.push_front(parent[path[0]])
	# gates spread along the path; the last one guards the vault itself
	var count := mini(3, path.size() - 1)
	var gates := []
	var gate_at := {}
	for g in count:
		var i := int(round(float(path.size() - 1) * (g + 1) / count))
		gates.append([path[i - 1], path[i]])
		gate_at[path[i]] = true
	# comp = gates between the entrance and a room (order is parents-first)
	var comp := {entrance: 0}
	var rooms := []
	for g in count + 1:
		rooms.append([])
	for c in order:
		if c != entrance:
			comp[c] = comp[parent[c]] + (1 if gate_at.has(c) else 0)
		rooms[comp[c]].append(c)
	# loops inside one component add choice without bypassing a gate
	for c in order:
		for v: Vector2i in [DIRS[0], DIRS[1]]:
			var o := c + v
			if comp.has(o) and comp[o] == comp[c] and not edges.has(edge_key(c, o)) and rng.randf() < 0.22:
				edges[edge_key(c, o)] = true
	var puzzle_rooms := []
	var clue_rooms := []
	for g in count:
		var opts: Array = rooms[g].filter(func(c: Vector2i) -> bool: return c != entrance)
		if opts.is_empty():
			opts = rooms[g]
		var pr: Vector2i = opts[rng.randi_range(0, opts.size() - 1)]
		puzzle_rooms.append(pr)
		var earlier := []
		for k in g + 1:
			for c: Vector2i in rooms[k]:
				if c != pr:
					earlier.append(c)
		clue_rooms.append(pr if earlier.is_empty() else earlier[rng.randi_range(0, earlier.size() - 1)])
	return {"n": n, "entrance": entrance, "entrance_dir": 1, "edges": edges, "comp": comp, "gates": gates, "puzzle_rooms": puzzle_rooms, "clue_rooms": clue_rooms, "vault": vault}

# ---------------------------------------------------------------- puzzles

static func _puzzle(d: Dictionary, rng: RandomNumberGenerator, idx: int, at: Vector3, clue_at: Vector3) -> void:
	var need := idx
	match rng.randi_range(0, 2):
		0:
			_seq(d, rng, idx, at, clue_at, 2.6, 4, need)
		1:
			var bits := 0
			while bits == 0:  # scramble from the solved board, so it can always be solved
				bits = 0x1FF
				for i in 9:
					if rng.randf() < 0.4:
						bits = press_lights(bits, i)
				if bits == 0x1FF:
					bits = 0
			d.puzzles.append({"type": "lights", "start": bits})
			for i in 9:
				_elem(d, "light", at + Vector3((i % 3 - 1) * 1.9, 0, (i / 3 - 1) * 1.9), idx, i, need)
			d.clues.append({"p": clue_at + Vector3(3, 0, -3), "yaw": -PI / 4, "type": "text", "text": "Each flame stirs its neighbours.\nLet all nine burn."})
		2:
			var answer := []
			var start := []
			for i in 3:
				answer.append(rng.randi_range(0, 3))
				start.append((answer[i] + rng.randi_range(1, 3)) % 4)
			d.puzzles.append({"type": "statues", "start": start, "answer": answer})
			for i in 3:
				_elem(d, "statue", at + Vector3((i - 1) * 2.4, 0, -1.0), idx, i, need)
			d.clues.append({"p": clue_at + Vector3(3, 0, -3), "yaw": -PI / 4, "type": "arrows", "answer": answer})

static func _seq(d: Dictionary, rng: RandomNumberGenerator, idx: int, at: Vector3, clue_at: Vector3, radius: float, count: int, need: int) -> void:
	var order := range(count)
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	d.puzzles.append({"type": "seq", "answer": order})
	for i in count:
		var a := TAU * (i + 0.5) / count
		_elem(d, "seq", at + Vector3(cos(a), 0, sin(a)) * radius, idx, i, need)
	d.clues.append({"p": clue_at + Vector3(3, 0, -3), "yaw": -PI / 4, "type": "colors", "answer": order})

static func press_lights(bits: int, i: int) -> int:
	bits ^= 1 << i
	if i % 3 > 0: bits ^= 1 << (i - 1)
	if i % 3 < 2: bits ^= 1 << (i + 1)
	if i >= 3: bits ^= 1 << (i - 3)
	if i < 6: bits ^= 1 << (i + 3)
	return bits

static func init_state(def: Dictionary) -> Dictionary:
	var puz := []
	for p: Dictionary in def.puzzles:
		match p.type:
			"seq": puz.append({"s": 0, "done": false})
			"lights": puz.append({"s": p.start, "done": false})
			"statues": puz.append({"s": p.start.duplicate(), "done": false})
	return {"puz": puz, "open": [], "t": 0.0}

## True once every gate before this element is open.
static func reachable(st: Dictionary, e: Dictionary) -> bool:
	for i in int(e.need):
		if not st.puz[i].done:
			return false
	return true

## Applies one touch of a puzzle element. Returns "", "step", "wrong" or "solved".
static func press(def: Dictionary, st: Dictionary, e: Dictionary) -> String:
	var p: Dictionary = def.puzzles[e.puz]
	var s: Dictionary = st.puz[e.puz]
	if s.done:
		return ""
	match p.type:
		"seq":
			if p.answer[s.s] != e.k:
				s.s = 1 if p.answer[0] == e.k else 0
				return "wrong"
			s.s += 1
			s.done = s.s == p.answer.size()
		"lights":
			s.s = press_lights(s.s, e.k)
			s.done = s.s == 0x1FF
		"statues":
			s.s[e.k] = (s.s[e.k] + 1) % 4
			s.done = s.s == p.answer
	return "solved" if s.done else "step"

# ---------------------------------------------------------------- other sites

static func _ruins(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(4, 6)
	var chest_house := rng.randi_range(0, count - 1)
	var turns := []
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
		turns.append(a)
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(14, 17)
		var yaw := -a + PI / 2
		var w := rng.randf_range(5, 7.5)
		var l := rng.randf_range(5, 7.5)
		var b := Basis(Vector3.UP, yaw)
		_box(d, p + Vector3(0, 0.05, 0), Vector3(w, 0.3, l), "dark", yaw)
		# broken walls: each side is cut into posts of random height
		for side in 4:
			var along := w if side % 2 == 0 else l
			var off := (l if side % 2 == 0 else w) * 0.5
			var parts := int(along / 1.25)
			for k in parts:
				if side == 0 and absi(k - parts / 2) < 1:
					continue
				var h := rng.randf_range(0.5, 4.2)
				var t := -along * 0.5 + along * (k + 0.5) / parts
				var q := Vector3(t, h * 0.5, off) if side == 0 else Vector3(off, h * 0.5, t) if side == 1 else Vector3(t, h * 0.5, -off) if side == 2 else Vector3(-off, h * 0.5, t)
				_box(d, p + b * q, Vector3(along / parts + 0.02, h, 0.45), "stone", yaw + (PI / 2 if side % 2 == 1 else 0.0))
		if rng.randf() < 0.5:
			_box(d, p + b * Vector3(0, 4.0, -l * 0.25), Vector3(w + 0.6, 0.25, l * 0.5), "wood", yaw, true, 0.18)
		if i == chest_house:
			_elem(d, "chest", p + Vector3(0, 0.2, 0), -1, 0, 0, {"loot": "ruins"})
		elif rng.randf() < 0.6:
			d.mobs.append({"kind": "skeleton", "p": p * 0.6, "leash": 25.0})
	# fallen colonnade in the square
	for i in 6:
		var a := TAU * i / 6
		var h := rng.randf_range(1.0, 5.0)
		_box(d, Vector3(cos(a) * 6, h * 0.5, sin(a) * 6), Vector3(0.9, h, 0.9), "stone", a)
	_box(d, Vector3(2, 0.4, 1), Vector3(5, 0.85, 0.85), "stone", 0.7)
	# the burial ground, in the widest gap between the houses. Last of all, so that nothing above it ever moves
	var gap := 0.0
	var mid := 0.0
	for i in count:
		var g: float = fposmod(turns[(i + 1) % count] - turns[i], TAU)
		if g > gap: gap = g; mid = turns[i] + g * 0.5
	d["dead"] = []
	var b := Basis(Vector3.UP, -mid + PI / 2)  # z runs outwards
	for row in 4:
		for k in 3:
			if rng.randf() < 0.12: continue
			var p := b * Vector3((k - 1) * 1.9 + rng.randf_range(-0.2, 0.2), 0, 10.6 + row * 2.6 + rng.randf_range(-0.15, 0.15))
			var yaw := -mid + PI / 2 + rng.randf_range(-0.14, 0.14)
			var w := rng.randf_range(0.30, 0.40)
			var h := rng.randf_range(0.62, 1.05)
			var broken := rng.randf() < 0.25
			_hull(d, p + Vector3(0, -0.15, 0), [Vector2(-w, 0), Vector2(w, 0), Vector2(w, h * 0.45), Vector2(-w, h * 0.75)] if broken else [Vector2(-w, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.72, h + w * 0.62), Vector2(0, h + w * 0.9), Vector2(-w * 0.72, h + w * 0.62), Vector2(-w, h)], rng.randf_range(0.13, 0.19), "grave", yaw)
			d.boxes[-1]["tilt"] = rng.randf_range(-0.16, 0.16)
			d.boxes[-1]["roll"] = rng.randf_range(-0.10, 0.10)
			_box(d, p + Basis(Vector3.UP, yaw) * Vector3(0, 0.02, -1.05), Vector3(0.95, 0.16, 1.7), "grave", yaw, true, rng.randf_range(-0.03, 0.03))
			if broken: d.dead.append(p + Basis(Vector3.UP, yaw) * Vector3(1.0, 0.02, -1.2))
	d.mobs.append({"kind": "skeleton", "p": b * Vector3(0.95, 0, 11.9), "leash": 25.0})
	for i in 5:
		var a := rng.randf() * TAU
		d.dead.append(Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, 10.0) + Vector3(0, 0.02, 0))

## The stones of the circles as tools/megaliths.gd carves them: width, height above ground, thickness. The
## last four are the waystone, the stones that bear the puzzle's signs, a long kerb and the small tablets on it.
const MENHIR: Array[Vector3] = [
	Vector3(1.55, 4.7, 0.72), Vector3(2.25, 4.1, 0.86), Vector3(1.05, 4.4, 0.88), Vector3(1.95, 3.3, 0.95), Vector3(1.45, 3.7, 0.62),
	Vector3(1.9, 2.4, 1.2), Vector3(1.4, 1.9, 1.05), Vector3(1.05, 2.8, 0.8), Vector3(1.4, 0.95, 1.1),
	Vector3(1.7, 4.2, 0.66), Vector3(1.0, 1.12, 0.55), Vector3(3.8, 0.62, 1.0), Vector3(0.42, 0.54, 0.15)]
const WAYSTONE := 9
const SIGNSTONE := 10
const KERB := 11
const TABLET := 12

## One rough stone set in the ground at p, k times its natural size. tilt leans it back, roll sideways.
static func _menhir(d: Dictionary, n: int, p: Vector3, k: float, yaw: float, tilt := 0.0, roll := 0.0, extra := {}) -> void:
	var b := {"p": p, "s": MENHIR[n] * k, "mat": "rock", "yaw": yaw, "climb": true, "tilt": tilt, "roll": roll, "shape": "menhir", "n": n}
	b.merge(extra)
	d.boxes.append(b)

## A circle of standing stones, tallest at the way in to the south. The leaning one in the middle remembers
## whoever lays a hand on it. Five low stones round it bear signs, to be touched in the order in which
## the tablets on the kerb behind show them, left to right as seen from the middle.
static func _stones(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(12, 15)
	var lost := rng.randi_range(3, count - 4)   # one has gone for a gatepost,
	var fell := lost + (1 if rng.randf() < 0.5 else -1) * rng.randi_range(1, 2)  # one lies where it fell
	for i in count:
		# nobody set them out with a compass: the ring is a little flat to one side
		var a := TAU * (i + 0.5) / count + (rng.randf_range(-0.05, 0.05) if i > 0 and i < count - 1 else 0.0)
		var out := Vector3(sin(a), 0, cos(a))
		var r := 10.3 - 0.7 * smoothstep(0.2, 1.0, -out.z) + rng.randf_range(-0.25, 0.25)
		var yaw := a + rng.randf_range(-0.16, 0.16)
		var gate := i == 0 or i == count - 1
		if i == lost:
			_menhir(d, 8, out * r, rng.randf_range(0.6, 0.85), yaw)
		elif i == fell:
			_menhir(d, rng.randi_range(2, 4), out * (r - 0.7) + Vector3(-out.z, 0, out.x) * 1.4 + Vector3(0, 0.22, 0), 0.85, a + PI / 2 + rng.randf_range(-0.3, 0.3), -PI / 2 + 0.06, 0.0, {"fallen": true})
		else:
			var n := rng.randi_range(0, 2) if gate else [0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6, 7][rng.randi_range(0, 11)] as int
			var k := rng.randf_range(0.98, 1.08) if gate else rng.randf_range(0.78, 1.02)
			_menhir(d, n, out * r, k, yaw + (PI if rng.randf() < 0.5 else 0.0), rng.randf_range(-0.10, 0.10), rng.randf_range(-0.07, 0.07), {} if rng.randf() > 0.3 else {"sign": rng.randi_range(5, 7)})
	_menhir(d, WAYSTONE, Vector3(0.2, 0, -0.9), 1.0, rng.randf_range(-0.12, 0.12), rng.randf_range(-0.13, -0.09), rng.randf_range(0.08, 0.13) * (1.0 if rng.randf() < 0.5 else -1.0), {"way": true})
	_seq(d, rng, 0, Vector3.ZERO, Vector3.ZERO, 6.2, 5, 0)
	d.clues.clear()
	var spots := [0.80, 1.62, 2.40, -2.36, -1.22]
	for i in 5:
		var a: float = spots[i] + rng.randf_range(-0.08, 0.08)
		d.elems[i].p = Vector3(sin(a), 0, cos(a)) * rng.randf_range(5.9, 6.6)
		_menhir(d, SIGNSTONE, d.elems[i].p, rng.randf_range(0.92, 1.1), a + PI, rng.randf_range(-0.30, -0.22), 0.0, {"sign": i, "elem": i})
	# the chest in a stone box open to the south, and the kerb with its tablets behind
	_elem(d, "chest", Vector3(0, 0.05, -4.3), -1, 0, 1, {"loot": "stones"})
	for s: float in [-1.0, 1.0]:
		_menhir(d, TABLET, Vector3(s * 0.72, -0.44, -4.3), 1.95, PI / 2 + rng.randf_range(-0.08, 0.08), 0.0, 0.0, {"bare": true})
		_menhir(d, TABLET, Vector3(s * 0.05, -0.50, -4.3 + s * 0.50), 2.1, rng.randf_range(-0.06, 0.06), 0.0, 0.0, {"bare": true})
	_menhir(d, KERB, Vector3(0, 0, -6.6), 1.0, 0.0)
	for i in 5:
		_menhir(d, TABLET, Vector3((i - 2) * 0.62, 0.52, -6.5), 1.0, rng.randf_range(-0.06, 0.06), -0.14, rng.randf_range(-0.05, 0.05), {"sign": d.puzzles[0].answer[i], "bare": true})
	_elem(d, "way", Vector3(0.2, 0, -0.45), -1, 0, 0)
	d["stand"] = Vector3(0.2, 0, 3.4)  # where a traveller arrives

## How far feet have worn away the turf of a circle at a place in it, 0 to 1: about the waystone, on the
## way in, and before each stone with a sign.
static func trodden(d: Dictionary, x: float, z: float) -> float:
	var out := 1.0 - smoothstep(2.0, 3.6, Vector2(x * 0.9, z + 0.4).length())
	out = maxf(out, (1.0 - smoothstep(0.5, 1.4, absf(x - 0.5 * sin(z * 0.5)))) * smoothstep(-7.0, -5.0, z) * smoothstep(15.0, 11.0, z))
	for i in 5:
		out = maxf(out, 1.0 - smoothstep(0.5, 1.5, Vector2(x - d.elems[i].p.x * 0.92, z - d.elems[i].p.z * 0.92).length()))
	return out

static func _camp(d: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 26:
		if i < 3:
			continue
		var a := TAU * i / 26
		var h := rng.randf_range(2.4, 3.4)
		_box(d, Vector3(cos(a) * 14, h * 0.5 - 0.2, sin(a) * 14), Vector3(0.5, h, 0.5), "wood", a, true, rng.randf_range(-0.1, 0.1))
	for i in 3:  # hides thrown over a ridge pole
		var a := 1.4 + i * 1.6
		var p := Vector3(cos(a) * 8.5, 0, sin(a) * 8.5)
		var yaw := -a - PI / 2
		var bs := Basis(Vector3.UP, yaw)
		for s: float in [-1.0, 1.0]:
			_hull(d, p, [Vector2(s * 0.02, 2.75), Vector2(s * 0.12, 2.75), Vector2(s * 2.15, 0.05), Vector2(s * 2.0, 0.0)] if s < 0 else [Vector2(2.0, 0.0), Vector2(2.15, 0.05), Vector2(0.12, 2.75), Vector2(0.02, 2.75)], 4.2, "hide", yaw)
			for e: float in [-1.0, 1.0]:
				_box(d, p + bs * Vector3(s * 0.75, 1.55, e * 2.2), Vector3(0.14, 3.5, 0.14), "wood", yaw)
				d.boxes[-1]["roll"] = s * 0.52
		_box(d, p + Vector3(0, 2.78, 0), Vector3(0.16, 0.16, 5.4), "wood", yaw)
		d.mobs.append({"kind": "skeleton", "p": p * 0.55, "leash": 28.0})
	d.mobs.append({"kind": "cyclops" if rng.randf() < 0.5 else "giant", "p": Vector3(-2, 0, 0), "leash": 28.0})
	_box(d, Vector3(0, 0.15, 0), Vector3(1.8, 0.3, 1.8), "dark", 0.4)
	_box(d, Vector3(0, 0.5, 0), Vector3(0.5, 0.7, 0.5), "ember", 0.8)
	d.lights.append(Vector3(0, 1.8, 0))
	_elem(d, "chest", Vector3(-6, 0, -7), -1, 0, 0, {"loot": "camp", "clear": true})
	d["dead"] = []  # what they had for supper
	for i in 5:
		var a := rng.randf() * TAU
		d.dead.append(Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.4, 11.0) + Vector3(0, 0.02, 0))

## A roofless abbey: a long nave of pointed windows, and a bell tower with a tall spire.
static func _abbey(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var half := 7.0
	var bay := 5.4
	_box(d, Vector3(0, -0.15, -4), Vector3(19, 0.9, 37), "dark")
	for i in 3:
		_box(d, Vector3(0, -0.02 - i * 0.24, 23.2 + i * 0.7), Vector3(9 + i * 1.2, 0.5, 0.9), "stone")
	# flagstones lead away from the door, more of them missing the further they go
	for i in 34:
		var z := 25.0 + rng.randf() * 9.0
		_box(d, Vector3(rng.randf_range(-3.2, 3.2), 0.0, z), Vector3(rng.randf_range(0.9, 1.7), 0.14, rng.randf_range(0.8, 1.4)), "stone", rng.randf_range(-0.12, 0.12))
	for i in 6:
		var z := -19.0 + bay * (i + 0.5)
		for s: float in [-1.0, 1.0]:
			var h := 11.0 if rng.randf() < 0.62 or i == 5 else rng.randf_range(4.0, 8.5)
			if h > 10.0:
				_arch(d, Vector3(s * half, 0.3, z), PI / 2, bay, h, 0.9, 2.7, 8.6, "ashlar")
				_box(d, Vector3(s * half, 0.95, z), Vector3(0.7, 1.5, 2.8), "ashlar")
				_box(d, Vector3(s * half, 5.0, z), Vector3(0.22, 7.0, 0.22), "stone")  # mullion
				_box(d, Vector3(s * half, h + 0.35, z), Vector3(1.3, 0.5, bay), "stone")
			else:  # fallen in: stumps and rubble
				for k in 4:
					var hh := h * rng.randf_range(0.35, 1.0)
					_box(d, Vector3(s * half, hh * 0.5 + 0.3, z + (k - 1.5) * bay / 4.0), Vector3(0.9, hh, bay / 4.0 + 0.02), "ashlar")
				for k in 3:
					_box(d, Vector3(s * (half + rng.randf_range(1.2, 3.0)), 0.4, z + rng.randf_range(-2, 2)), Vector3(1.3, 0.9, 1.0) * rng.randf_range(0.7, 1.2), "stone", rng.randf() * TAU, true, rng.randf_range(-0.4, 0.4))
	for i in 7:  # stepped buttresses between the bays, each with a pinnacle
		var z := -19.0 + bay * i
		for s: float in [-1.0, 1.0]:
			_box(d, Vector3(s * (half + 0.9), 4.6, z), Vector3(1.9, 9.4, 1.1), "stone")
			_box(d, Vector3(s * (half + 1.6), 2.6, z), Vector3(1.9, 5.4, 1.2), "stone")
			_box(d, Vector3(s * (half + 0.4), 11.4, z), Vector3(1.1, 1.8, 1.1), "stone")
			_round(d, "spire", Vector3(s * (half + 0.4), 12.3, z), Vector3(1.4, 3.0, 1.4), "slate", 4, PI / 4)
		if i in [0, 1, 2, 4]:  # ribs that once carried the roof
			_arch(d, Vector3(0, 0.3, z), 0.0, half * 2 + 0.6, 13.6, 0.7, half * 2 - 1.5, 12.8, "ashlar")
	# east wall with its great window
	_arch(d, Vector3(0, 0.3, -19.4), 0.0, half * 2, 11.2, 1.0, 6.4, 10.0, "ashlar")
	_box(d, Vector3(0, 1.6, -19.4), Vector3(6.6, 2.8, 0.7), "ashlar")
	for x: float in [-1.6, 0.0, 1.6]:
		_box(d, Vector3(x, 5.5, -19.4), Vector3(0.24, 7.0 - absf(x), 0.24), "stone")
	_hull(d, Vector3(0, 11.5, -19.4), [Vector2(-half - 0.4, 0), Vector2(half + 0.4, 0), Vector2(0, 6.2)], 1.0, "ashlar")
	for s: float in [-1.0, 1.0]:  # what is left of the roof
		_box(d, Vector3(s * 3.75, 14.35, -13.6), Vector3(9.6, 0.35, 11.6), "slate", 0.0)
		d.boxes[-1]["roll"] = -s * 0.70
	# bell tower over the west door
	var tz := 17.6
	var w := 10.0
	_arch(d, Vector3(0, 0.3, tz + w * 0.5 - 0.6), 0.0, w, 12.0, 1.2, 4.2, 7.6, "ashlar")
	_arch(d, Vector3(0, 0.3, tz - w * 0.5 + 0.6), 0.0, w, 12.0, 1.2, 4.2, 7.6, "ashlar")
	_box(d, Vector3(0, 9.6, tz + w * 0.5 + 0.1), Vector3(5.4, 0.4, 0.6), "stone")
	for s: float in [-1.0, 1.0]:
		_box(d, Vector3(s * (w * 0.5 - 0.6), 6.3, tz), Vector3(1.2, 12.0, w), "ashlar")
	for tier in 2:
		var y := 12.3 + tier * 8.5
		var tw := w - 0.7 - tier * 0.7
		_box(d, Vector3(0, y + 0.1, tz), Vector3(tw + 1.3, 0.6, tw + 1.3), "stone")
		for k in 4:
			var a := k * PI / 2
			var out := Vector3(sin(a), 0, cos(a)) * (tw * 0.5 - 0.45)
			_arch(d, Vector3(0, y + 0.4, tz) + out, a, tw, 8.1, 0.9, 2.3, 6.6, "ashlar")
			_box(d, Vector3(0, y + 3.4, tz) + out, Vector3(0.24, 6.0, 0.24), "stone", a)
	var top := 29.4
	_box(d, Vector3(0, top, tz), Vector3(w, 0.7, w), "stone")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(d, Vector3(sx * 5.0, 6.2, tz + sz * 5.0), Vector3(1.5, 12.4, 1.5), "stone")
			_box(d, Vector3(sx * 4.6, 20.8, tz + sz * 4.6), Vector3(1.2, 17.0, 1.2), "stone")
			_box(d, Vector3(sx * 4.5, top + 1.5, tz + sz * 4.5), Vector3(1.3, 2.6, 1.3), "stone")
			_round(d, "spire", Vector3(sx * 4.5, top + 2.8, tz + sz * 4.5), Vector3(1.7, 5.6, 1.7), "slate", 4, PI / 4)
	_round(d, "spire", Vector3(0, top + 0.3, tz), Vector3(7.6, 24.0, 7.6), "slate", 8, PI / 8)
	for k in 4:  # gablets at the foot of the spire
		var a := k * PI / 2
		_hull(d, Vector3(0, top + 0.3, tz) + Vector3(sin(a), 0, cos(a)) * 2.7, [Vector2(-1.3, 0), Vector2(1.3, 0), Vector2(1.3, 2.4), Vector2(0, 5.0), Vector2(-1.3, 2.4)], 1.4, "slate", a)
	# the way through: five bells in the nave, a coffer at the altar
	_box(d, Vector3(0, 0.55, -15.6), Vector3(6, 0.6, 4), "stone")
	_seq(d, rng, 0, Vector3(0, 0.3, -4.0), Vector3(-6.4, 0.3, -9.6), 3.4, 4, 0)
	d.clues[0].yaw = PI / 2
	_elem(d, "chest", Vector3(0, 0.85, -15.6), -1, 0, 1, {"loot": "abbey"})
	d.mobs.append({"kind": "soldier", "p": Vector3(0, 0.3, 6), "leash": 5.0})
	for z: float in [-14.0, -2.0, 8.0]:
		d.lights.append(Vector3(0, 4.2, z))

## A length of some vast old wall: arched below, crenellated above, broken in the middle.
static func _rampart(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var yaw := float(rng.randi_range(0, 1)) * PI / 2
	var b := Basis(Vector3.UP, yaw)
	var bay := 7.4
	var bays := 8
	var gone := rng.randi_range(2, 5)
	for i in bays:
		var x := (i - (bays - 1) * 0.5) * bay
		if i == gone:  # rubble, and a way across
			for k in 9:
				var h := rng.randf_range(0.8, 4.5)
				_box(d, b * Vector3(x + rng.randf_range(-3.4, 3.4), h * 0.4, rng.randf_range(-3.5, 3.5)), Vector3(rng.randf_range(1.4, 2.6), h, rng.randf_range(1.2, 2.4)), "ashlar", yaw + rng.randf_range(-0.6, 0.6), true, rng.randf_range(-0.3, 0.3))
			continue
		_arch(d, b * Vector3(x, -0.6, 0), yaw, bay, 8.6, 5.0, 4.4, 6.8, "ashlar")
		_box(d, b * Vector3(x, 8.25, 0), Vector3(bay, 0.5, 6.2), "stone", yaw)
		# upper storey: blind arches on both faces
		_box(d, b * Vector3(x, 10.75, 0), Vector3(bay, 4.5, 3.8), "dark", yaw)
		for s: float in [-1.0, 1.0]:
			_arch(d, b * Vector3(x, 8.5, s * 2.15), yaw, bay, 4.5, 0.5, 4.8, 3.9, "ashlar")
		_box(d, b * Vector3(x, 13.2, 0), Vector3(bay, 0.45, 6.0), "stone", yaw)
		for s: float in [-1.0, 1.0]:
			for k in 3:
				if rng.randf() < 0.72:
					_box(d, b * Vector3(x + (k - 1) * 2.45, 14.1, s * 2.6), Vector3(1.5, 1.4, 0.6), "ashlar", yaw)
	for i in bays + 1:  # piers; every fourth is a tower
		var x := (i - bays * 0.5) * bay
		var big := i % 4 == 0
		var w := 5.6 if big else 1.9
		var z := 7.6 if big else 6.6
		var h := (rng.randf_range(17.0, 20.0) if big else 13.4) * (0.72 if i in [gone, gone + 1] else 1.0)
		_box(d, b * Vector3(x, h * 0.5 - 0.6, 0), Vector3(w, h, z), "ashlar", yaw)
		_box(d, b * Vector3(x, 0.4, 0), Vector3(w + 0.8, 2.4, z + 0.8), "stone", yaw)
		if big:
			for y: float in [8.3, 13.3]:
				if y < h - 1.5:
					_box(d, b * Vector3(x, y, 0), Vector3(w + 0.9, 0.6, z + 0.9), "stone", yaw)
			for s: float in [-1.0, 1.0]:
				_arch(d, b * Vector3(x, 0.8, s * (z * 0.5 + 0.2)), yaw, 4.6, 6.8, 0.5, 2.2, 5.8, "stone")
				for sx: float in [-1.0, 1.0]:
					_round(d, "column", b * Vector3(x + sx * w * 0.5, 0, s * z * 0.5), Vector3(1.0, h - 0.8, 1.0), "stone", 8, yaw)
			_box(d, b * Vector3(x, h - 0.4, 0), Vector3(w + 1.5, 0.7, z + 1.5), "stone", yaw)
			for sx: float in [-1.0, 1.0]:
				for s: float in [-1.0, 1.0]:
					_box(d, b * Vector3(x + sx * w * 0.42, h + 0.7, s * z * 0.42), Vector3(1.3, 1.6, 1.3), "ashlar", yaw)
			if i == 4:
				_elem(d, "chest", b * Vector3(x, h - 0.05, 0), -1, 0, 0, {"loot": "ruins"})
	for i in 5:  # torn banners on the open side
		var p := b * Vector3(rng.randf_range(-24, 24), 0, rng.randf_range(9, 15) * (1.0 if i % 2 else -1.0))
		if i < 3:
			_box(d, p + Vector3(0, 3.2, 0), Vector3(0.16, 7.0, 0.16), "wood", yaw, true, 0.12)
			_hull(d, p + b * Vector3(0.1, 2.6, 0.45), [Vector2(0, 0.9), Vector2(1.3, 0.0), Vector2(1.5, 3.5), Vector2(0, 4.0)], 0.06, "cloth", yaw)
		else:
			_box(d, p + Vector3(0, 0.6, 0), Vector3(2.2, 1.6, 1.4), "ashlar", rng.randf() * TAU, true, 0.3)
	for s: float in [-1.0, 1.0]:
		d.mobs.append({"kind": "soldier", "p": b * Vector3(s * 9.0, 0, 9.0), "leash": 26.0})

## A mound of dark rock with a painted door in it, and lamps that never go out.
static func _mural(d: Dictionary, rng: RandomNumberGenerator) -> void:
	_box(d, Vector3(0, -0.2, 2.0), Vector3(9, 0.5, 15), "dark")
	for s: float in [-1.0, 1.0]:  # the chamber behind the door
		_box(d, Vector3(s * 3.3, 3.5, -5.0), Vector3(1.2, 7.4, 8.6), "dark", 0.0, false)
	_box(d, Vector3(0, 3.5, -9.0), Vector3(7.6, 7.4, 1.0), "dark", 0.0, false)
	_box(d, Vector3(0, 7.4, -4.8), Vector3(7.6, 1.0, 8.8), "dark", 0.0, false)
	_arch(d, Vector3(0, 0, -0.3), 0.0, 7.4, 8.8, 1.2, 4.9, 7.4, "dark", false)
	for r: Array in [[-7.4, -2.6, 4.3, 8.8], [7.5, -3.0, 4.4, 9.6], [0.0, -13.0, 6.5, 11.5], [-7.8, -9.0, 5.4, 10.0], [7.9, -9.6, 5.4, 9.0], [-11.2, 0.2, 2.7, 4.2], [11.0, -0.4, 2.5, 3.4], [-4.1, -0.9, 1.3, 8.4], [4.2, -0.9, 1.3, 8.8], [0.3, -5.6, 5.4, 0.0]]:
		if r[3] > 0.0:
			_round(d, "stone", Vector3(r[0], -1.0, r[1]), Vector3(r[2], r[3], r[2] * 0.92), "rock", rng.randi() % 1000, rng.randf() * TAU)
		else:
			_round(d, "stone", Vector3(r[0], 9.0, r[1]), Vector3(r[2], 3.6, r[2] * 0.94), "rock", rng.randi() % 1000, 0.0)
	for s: float in [-1.0, 1.0]:
		for z: float in [3.0, 8.5]:
			var p := Vector3(s * (4.6 if z < 5.0 else 5.6), 0, z)
			_round(d, "column", p, Vector3(0.62, 0.35, 0.62), "bronze", 8)
			_round(d, "column", p + Vector3(0, 0.3, 0), Vector3(0.24, 1.0, 0.24), "bronze", 8)
			_round(d, "column", p + Vector3(0, 1.25, 0), Vector3(0.5, 0.14, 0.5), "bronze", 8)
			_round(d, "column", p + Vector3(0, 1.38, 0), Vector3(0.22, 0.5, 0.22), "ember", 8)
			_round(d, "spire", p + Vector3(0, 1.86, 0), Vector3(0.56, 0.5, 0.56), "bronze", 8)
			_round(d, "spire", p + Vector3(0, 2.2, 0), Vector3(0.2, 0.55, 0.2), "gold", 4)
			d.lights.append(p + Vector3(0, 1.7, 0.3))
	d.gates.append({"p": Vector3(0, 0, -0.5), "yaw": 0.0, "puz": 0, "look": "mural", "w": 4.9, "h": 7.4})
	_seq(d, rng, 0, Vector3(0, 0, 6.4), Vector3(-10.4, 0, 9.6), 2.7, 5, 0)
	d.clues[0].yaw = 0.6
	_elem(d, "chest", Vector3(0, 0.05, -6.0), -1, 0, 1, {"loot": "mural"})
	d.lights.append(Vector3(0, 4.5, -5.0))
