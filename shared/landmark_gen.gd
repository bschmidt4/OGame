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
		"tower": _tower(d, rng)
		"ruins": _ruins(d, rng)
		"stones": _stones(d, rng)
		"camp": _camp(d, rng)
	return d

static func _box(d: Dictionary, p: Vector3, s: Vector3, mat: String, yaw := 0.0, climb := true, tilt := 0.0) -> void:
	d.boxes.append({"p": p, "s": s, "mat": mat, "yaw": yaw, "climb": climb, "tilt": tilt})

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
	_box(d, Vector3(0, WALL_H + 3.6, 0), Vector3(2.4, 2.4, 2.4), "glow", PI / 4, false)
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
		_box(d, porch + Vector3(s * 2.1, 2.6, 3.08), Vector3(0.22, 2.6, 0.08), "glow", 0, false)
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
				d.mobs.append({"kind": "sentinel", "p": p, "leash": 3.2})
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

static func _tower(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var levels := rng.randi_range(4, 6)
	_box(d, Vector3(0, 0.2, 0), Vector3(14, 1.4, 14), "dark")
	for i in levels:
		var y := 0.9 + i * 8.0
		var w := 7.2 - i * 0.32
		_box(d, Vector3(0, y + 4, 0), Vector3(w, 8, w), "stone")
		for k in 4:
			var a := k * PI / 2
			_box(d, Vector3(cos(a), 0, -sin(a)) * (w * 0.5 + 0.02) + Vector3(0, y + 4, 0), Vector3(0.12, 6.5, 0.5), "glow", a)
		# two sides carry balconies to rest on; the other two stay clear, so there is always a way up
		if i < levels - 1:
			for s: float in [-1.0, 1.0]:
				_box(d, Vector3(s * (w * 0.5 + 0.8), y + 7.8, 0), Vector3(1.8, 0.4, w * 0.7), "dark")
		else:
			_box(d, Vector3(0, y + 8, 0), Vector3(w + 0.3, 0.4, w + 0.3), "dark")
	var top := 0.9 + levels * 8.0 + 0.2
	_box(d, Vector3(0, top + 0.6, 0), Vector3(1.2, 1.2, 1.2), "gold", PI / 4)
	for k in 4:
		var a := TAU * k / 4 + PI / 4
		_box(d, Vector3(cos(a) * 2.7, top + 2, sin(a) * 2.7), Vector3(0.35, 4, 0.35), "stone")
	_box(d, Vector3(0, top + 4.2, 0), Vector3(5.2, 0.4, 5.2), "dark", PI / 4)
	_box(d, Vector3(0, top + 6.0, 0), Vector3(1.1, 3.2, 1.1), "glow", PI / 4)
	_elem(d, "beacon", Vector3(0, top, 1.6), -1, 0, 0)

static func _ruins(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(4, 6)
	var chest_house := rng.randi_range(0, count - 1)
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.2, 0.2)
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
			d.mobs.append({"kind": "grub", "p": p * 0.6, "leash": 25.0})
	# fallen colonnade in the square
	for i in 6:
		var a := TAU * i / 6
		var h := rng.randf_range(1.0, 5.0)
		_box(d, Vector3(cos(a) * 6, h * 0.5, sin(a) * 6), Vector3(0.9, h, 0.9), "stone", a)
	_box(d, Vector3(2, 0.4, 1), Vector3(5, 0.85, 0.85), "stone", 0.7)

static func _stones(d: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 9:
		var a := TAU * i / 9
		var h := rng.randf_range(3.5, 6.0)
		_box(d, Vector3(cos(a) * 11, h * 0.5 - 0.2, sin(a) * 11), Vector3(1.7, h, 0.9), "stone", -a + PI / 2, true, rng.randf_range(-0.12, 0.12))
	_box(d, Vector3(0, 0.05, 0), Vector3(7, 0.4, 7), "dark", PI / 8)
	_seq(d, rng, 0, Vector3.ZERO, Vector3(-3, 0, -3.5), 6.2, 5, 0)
	d.clues[0].yaw = 0.0
	_elem(d, "chest", Vector3(0, 0.25, 0), -1, 0, 1, {"loot": "stones"})

static func _camp(d: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in 26:
		if i < 3:
			continue
		var a := TAU * i / 26
		var h := rng.randf_range(2.4, 3.4)
		_box(d, Vector3(cos(a) * 14, h * 0.5 - 0.2, sin(a) * 14), Vector3(0.5, h, 0.5), "wood", a, true, rng.randf_range(-0.1, 0.1))
	for i in 3:
		var a := 1.4 + i * 1.6
		var p := Vector3(cos(a) * 8.5, 0, sin(a) * 8.5)
		_box(d, p + Vector3(0, 1.3, 0), Vector3(3.6, 0.2, 4), "cloth", -a, true, 0.7)
		_box(d, p + Vector3(0, 1.0, 0), Vector3(0.25, 2, 0.25), "wood", -a)
		d.mobs.append({"kind": "grub", "p": p * 0.55, "leash": 28.0})
	d.mobs.append({"kind": "brute", "p": Vector3(-2, 0, 0), "leash": 28.0})
	_box(d, Vector3(0, 0.15, 0), Vector3(1.8, 0.3, 1.8), "dark", 0.4)
	_box(d, Vector3(0, 0.5, 0), Vector3(0.5, 0.7, 0.5), "ember", 0.8)
	d.lights.append(Vector3(0, 1.8, 0))
	_elem(d, "chest", Vector3(-6, 0, -7), -1, 0, 0, {"loot": "camp", "clear": true})
