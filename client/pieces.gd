class_name Pieces
## How player-built pieces look: laid plank by plank, stone by stone and plate by plate (Mason), out of the same
## outlines the servers judge by. Colliders stay simple boxes (Meshes.struct_boxes). A piece looks around itself before
## it is made (`fit`): a wall turns its boards or bare stone to the weather and its plaster to the room, roofs have
## eaves and gables only where they end, foundations corners only where there are any. What stands where walls meet,
## a hewn post, a stack of quoins or an iron stanchion, belongs to none of them: WorldView puts up a "post" there.

const OAK := Color(0.60, 0.42, 0.26)  # what flies when a piece comes down
const ROCK := Color(0.63, 0.61, 0.56)
const STEEL := Color(0.37, 0.41, 0.46)
const LOOKS := 3  # variants, so a long wall doesn't repeat
const ALONG := Vector3.RIGHT
const OUT := Vector3.BACK
const WAYS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]  # +z, +x, -z, -x: a quarter turn each

const PITCH := 0.62            # of a roof, as its collider lies
const RIDGE := 1.60            # height of its peak over the walls
const SLOPE := 2.457           # from the peak down to the edge of the cell
const STONES: Array[Color] = [Color(1, 1, 1), Color(1.07, 1.0, 0.88), Color(0.94, 0.94, 0.92), Color(1.0, 0.96, 0.90), Color(0.82, 0.80, 0.77)]
const IRONWORK := Color(0.72, 0.72, 0.74)
const COVERED := 16
const MORTAR := Color(0.40, 0.375, 0.32)
const OLD := Color(0.88, 0.78, 0.68)
const DARKWOOD := Color(0.80, 0.78, 0.76)

# ---------------------------------------------------------------- made to order

static var orders := {}  # key -> [task, who waits for it]: meshes being made on other threads

## Hands a piece's mesh to `then`, now if there is one, else once it is made.
static func order(t: String, mat: int, look: int, fits: int, then: Callable) -> void:
	var k := Meshes.struct_key(t, mat, look, fits)
	if Meshes._cache.has(k): then.call(Meshes._cache[k])
	elif orders.has(k): orders[k][1].append(then)
	else:
		Mason.surface()
		Mason.surface("grounded")
		orders[k] = [WorkerThreadPool.add_task(func() -> void: _made.call_deferred(k, mesh(t, mat, look, fits)), true, "building piece"), [then]]

static func _made(k: String, m: ArrayMesh) -> void:
	if not orders.has(k): return
	WorkerThreadPool.wait_for_task_completion(orders[k][0])
	var who: Array = orders[k][1]
	orders.erase(k)
	Meshes._cache[k] = m
	for then: Callable in who: then.call(m)

static func finish() -> void:
	for k: String in orders: WorkerThreadPool.wait_for_task_completion(orders[k][0])
	orders.clear()

# ---------------------------------------------------------------- what is around

## How a piece meets its neighbours. all: id -> piece, as in Building. Uprights: 1 a room in front (+z), 2 behind.
## Foundations and roofs: a bit for each of WAYS, turned with the piece, where they end. COVERED: rain does not get here.
static func fit(all: Dictionary, s: Dictionary) -> int:
	if not s.has("gx"): return 0
	var out := 0
	if s.t in Building.WALLS:
		var back := Vector2i(s.gx, s.gz) - (Vector2i(0, 1) if s.e == 0 else Vector2i(1, 0))
		return int(_room(all, s.gx, s.gz, s.y)) + 2 * int(_room(all, back.x, back.y, s.y))
	if s.t in ["foundation", "roof"]:
		for k in 4:
			var w := WAYS[(k + s.e) % 4]
			var o: Variant = all.get(Building.key("floor", s.gx + w.x, s.gz + w.y, 0, s.y))
			if o == null or o.t != s.t or s.t == "roof" and k % 2 == 1 and (o.e + s.e) % 2: out |= 1 << k
		if _room(all, s.gx, s.gz, s.y): out |= COVERED
	return out

static func _room(all: Dictionary, gx: int, gz: int, y: int) -> bool:
	if not all.has(Building.key("floor", gx, gz, 0, y)): return false
	return all.has(Building.key("floor", gx, gz, 0, y + Building.UP)) or all.has(Building.key("floor", gx, gz, 0, y + Building.UP * 2))

## What stands at the corner of a cell, low x and low z: [material, which WAYS walls leave it], or nothing.
static func corner(all: Dictionary, gx: int, gz: int, y: int) -> Array:
	var arms := 0
	var mat := -1
	var same := true
	for k in 4:
		var w: Variant = all.get(Building.key("wall", gx - int(k == 3), gz - int(k == 2), int(k % 2 == 0), y))
		if w == null: continue
		arms |= 1 << k
		same = same and mat in [-1, w.get("mat", 0)]
		mat = maxi(mat, w.get("mat", 0))
	return [] if arms == 0 or mat == 1 and same and arms in [5, 10] else [mat, arms]  # a straight stone wall is bonded instead

# ---------------------------------------------------------------- shared joinery

static func _beam(m: Mason, p: Vector3, along: Vector3, face: Vector3, s: Vector3, col := Color.WHITE, cap := Mason.END) -> void:
	m.stock(Mason.BEAM, 0.028, clampi(ceili(s.x / 1.1), 1, 4), 0.008, 0.006, cap, 0.05)
	m.bar(Mason.lay(p, along, face), s, m.tone(0.10, col))

static func _board(m: Mason, p: Vector3, along: Vector3, face: Vector3, s: Vector3, col := Color.WHITE) -> void:
	m.stock(Mason.BOARD, 0.009, clampi(ceili(s.x / 0.9), 1, 4), 0.004, 0.005, Mason.END, 0.03)
	m.bar(Mason.lay(p, along, face), s, m.tone(0.16, col))

static func _strap(m: Mason, p: Vector3, along: Vector3, face: Vector3, s: Vector3, nails := 0.0) -> void:
	m.stock(Mason.IRON, 0.005, 1, 0.0, 0.002, Mason.IRON, 0.05)
	m.bar(Mason.lay(p, along, face), s, m.tone(0.08, IRONWORK))
	if nails > 0.0:
		var n := maxi(2, roundi(s.x / nails))
		for i in n: _nail(m, p + along.normalized() * (lerpf(-0.5, 0.5, (i + 0.5) / n) * s.x) + face * s.z * 0.5, face, 0.018)

static func _nail(m: Mason, p: Vector3, face: Vector3, rad := 0.013) -> void:
	var was := m.lods
	m.lods = Mason.NEAR
	m.stud(p, face, rad, rad * 0.65, Mason.IRON, m.tone(0.15, IRONWORK))
	m.lods = was

static func _pegs(m: Mason, p: Vector3, gap: Vector3) -> void:  # a pair, through and through
	var was := m.lods
	m.lods = Mason.NEAR
	for f: float in [1.0, -1.0]:
		for g: float in [-1.0, 1.0]: m.stud(Vector3(p.x, p.y, p.z * f) + gap * g, Vector3(0, 0, f), 0.021, 0.022, Mason.END, m.tone(0.2))
	m.lods = was

## Openings of an upright piece: [left, right, bottom, top]
static func _holes(t: String) -> Array:
	return [[-0.7, 0.7, 0.0, 2.4]] if t == "doorway" else [[-0.8, 0.8, 1.0, 2.2]] if t == "window" else []

## The parts of a column from y0 to y1 that no opening cuts away.
static func _spans(t: String, x0: float, x1: float, y0: float, y1: float) -> Array:
	for h: Array in _holes(t):
		if x1 > h[0] + 0.01 and x0 < h[1] - 0.01 and y1 > h[2] + 0.01 and y0 < h[3] - 0.01:
			var out := []
			if h[2] - y0 > 0.04: out.append([y0, h[2]])
			if y1 - h[3] > 0.04: out.append([h[3], y1])
			return out
	return [[y0, y1]]

## Widths that fill a run, none alike: the edges between them.
static func _split(m: Mason, x0: float, x1: float, lo: float, hi: float) -> Array[float]:
	var n := maxi(1, roundi((x1 - x0) / ((lo + hi) * 0.5)))
	var w: Array[float] = []
	var sum := 0.0
	for i in n:
		w.append(m.r(lo, hi)); sum += w[i]
	var out: Array[float] = [x0]
	for i in n: out.append(out[i] + w[i] / sum * (x1 - x0))
	return out

# ---------------------------------------------------------------- stonework

## A course's end reaches past the edge of its piece, or stops short, by this much; the neighbour's the other way
## round. So walls in a row are bonded into one another.
static func _bond(row: int) -> float:
	return [0.13, -0.11, 0.05, -0.14, 0.10, -0.05, 0.14, -0.12, 0.08, -0.09][posmod(row, 10)]

## Squared rubble brought to courses, seen from +z: big stones first, a few that rise through two courses, a small
## one here and there. cut: openings [x0, x1, y0, y1] the stones stop at. flip: the wall is seen from behind.
static func _rubble(m: Mason, x0: float, x1: float, y0: float, tall: Array, front: float, deep: float, cut: Array, bond := true, flip := false) -> void:
	var taken: Array[Vector2] = []  # by a stone that began in the course below
	var y := y0
	for row in tall.size():
		var h: float = tall[row]
		var over: Array[Vector2] = []
		var off := (_bond(row) * (-1.0 if flip else 1.0)) if bond else 0.0
		var stops: Array[Vector2] = taken.duplicate()
		for c: Array in cut:
			if y + h > c[2] + 0.06 and y < c[3] - 0.06: stops.append(Vector2(c[0], c[1]))
		stops.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		stops.append(Vector2(x1 + off, 99))
		var x := x0 + off
		for stop in stops:
			while x < stop.x - 0.05:
				var w := h * m.r(1.0, 2.3)
				var e := x + w
				if stop.x - e < 0.17: e = stop.x if w < 0.62 or stop.x - x < 0.7 else (x + stop.x) * 0.5
				w = e - x
				var up := h
				if row < tall.size() - 1 and w < 0.42 and m.r() < 0.30 and x > x0 + 0.2 and e < x1 - 0.2 and not cut.any(func(c: Array) -> bool: return e > c[0] - 0.02 and x < c[1] + 0.02):
					up += tall[row + 1]
					over.append(Vector2(x, e))
				m.stock(Mason.ROUGH, m.r(0.022, 0.045), 1, 0.0, 0.014, Mason.ROUGH, 0.20)
				var out := m.r(-0.018, 0.022)
				m.bar(Mason.lay(Vector3((x + e) * 0.5, y + up * 0.5, front - (deep - out) * 0.5), ALONG, OUT), Vector3(w - 0.022, up - 0.020, deep + out), m.tone(0.13, STONES[m.rng.randi() % STONES.size()]))
				x = e
			x = maxf(x, stop.y)
		taken = over
		y += h

## Dressed blocks around an opening, long and short by turns, and a flat arch of wedges over it.
static func _dressing(m: Mason, h: Array, front: float, deep: float) -> void:
	var y0: float = h[2]
	var n := 6 if y0 < 0.1 else 3
	var tall: float = (h[3] - y0) / n
	var z := front - deep * 0.5
	for s: float in [-1.0, 1.0]:
		for i in n:
			var w := 0.36 if i % 2 else 0.22
			m.stock(Mason.STONE, 0.020, 1, 0.0, 0.004, Mason.STONE, 0.10)
			m.bar(Mason.lay(Vector3(s * (h[1] + w * 0.5), y0 + (i + 0.5) * tall, z), ALONG, OUT), Vector3(w, tall - 0.012, deep + 0.03), m.tone(0.08, STONES[i % 4]))
	var k := 9
	for i in k:  # each wedge leans towards one point below, the key stands proud
		var u := lerpf(-1.0, 1.0, float(i) / (k - 1))
		var half: float = (h[1] + 0.12)
		var lean := u * 0.42
		var key := i == k >> 1
		var up := Vector3(sin(lean), cos(lean), 0)
		var w := half * 2.0 / k
		var tl := (0.44 if key else 0.38) / cos(lean)
		m.stock(Mason.STONE, 0.018, 1, 0.0, 0.003, Mason.STONE, 0.10)
		m.bar(Mason.lay(Vector3(u * half * (k - 1.0) / k, h[3] + 0.012, z) + up * tl * 0.5, up, OUT), Vector3(tl, w * cos(lean) - 0.006, deep + (0.07 if key else 0.035)), m.tone(0.08, STONES[i % 3]), 1.0 + tl * 0.84 / (k - 1) / w)

const COURSES: Array = [0.33, 0.29, 0.35, 0.27, 0.31, 0.26, 0.33, 0.28, 0.25, 0.16]  # to the string course at 2.83

static func _stone_wall(m: Mason, t: String, rooms: int, look: int, flip: bool) -> void:
	var cut := _holes(t)
	var wide := []
	for h: Array in cut:
		wide.append([h[0] - 0.22, h[1] + 0.22, h[2], h[3]])
		wide.append([h[0] - 0.14, h[1] + 0.14, h[3] - 0.05, h[3] + 0.40])
	for h: Array in [[-2.0, 2.0, 0.0, 3.0]] if t == "wall" else [[-2.0, cut[0][0] - 0.04, 0.0, 3.0], [cut[0][1] + 0.04, 2.0, 0.0, 3.0], [cut[0][0] - 0.04, cut[0][1] + 0.04, cut[0][3] + 0.04, 3.0]] + ([[-0.84, 0.84, 0.0, 0.95]] if t == "window" else []):
		m.stock(Mason.ROUGH, 0.0, 1, 0.0, 0.0, -1, 0.0)  # the mortar everything is bedded in
		m.bar(Mason.lay(Vector3((h[0] + h[1]) * 0.5, (h[2] + h[3]) * 0.5, 0), ALONG, OUT), Vector3(h[1] - h[0], h[3] - h[2], 0.25), MORTAR)
	var sides: Array[float] = [1.0]
	if rooms == 0: sides.append(-1.0)
	for f in sides:
		m.at = Transform3D(Basis(Vector3.UP, 0.0 if f > 0.0 else PI), Vector3.ZERO)
		_rubble(m, -2.0, 2.0, 0.0, COURSES, 0.165, 0.10, wide, true, flip != (f < 0.0))
	m.at = Transform3D.IDENTITY
	if rooms:  # plaster to the room, brought to a stone skirting
		var was := m.open
		m.open = 0.0
		m.at = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		m.stock(Mason.PLASTER)
		for h: Array in [[-2.0, 2.0, 0.0, 3.0]] if t == "wall" else [[-2.0, cut[0][0] - 0.2, 0.0, 3.0], [cut[0][1] + 0.2, 2.0, 0.0, 3.0], [cut[0][0] - 0.2, cut[0][1] + 0.2, cut[0][3] + 0.1, 3.0]] + ([[-1.0, 1.0, 0.0, 1.0]] if t == "window" else []):
			m.quad(Vector3(h[0], h[2], 0.155), Vector3(h[1], h[2], 0.155), Vector3(h[1], h[3], 0.155), Vector3(h[0], h[3], 0.155), Color(0.5, 0.49, 0.47))
		for s: Array in [[-2.0, 2.0]] if t != "doorway" else [[-2.0, -0.92], [0.92, 2.0]]:
			var e := _split(m, s[0], s[1], 0.4, 0.8)
			for i in e.size() - 1:
				m.stock(Mason.STONE, 0.016, 1, 0.0, 0.004, Mason.STONE, 0.08)
				m.bar(Mason.lay(Vector3((e[i] + e[i + 1]) * 0.5, 0.09, 0.14), ALONG, OUT), Vector3(e[i + 1] - e[i] - 0.008, 0.18, 0.09), m.tone(0.07, STONES[i % 4]))
		_beam(m, Vector3(0, 2.90, 0.12), ALONG, OUT, Vector3(4.0, 0.18, 0.16), DARKWOOD, -1)
		if t == "wall" and look == 2:  # a peg rail
			_board(m, Vector3(0, 1.72, 0.17), ALONG, OUT, Vector3(2.2, 0.10, 0.03))
			m.stock(Mason.BEAM)
			for i in 6: m.tube([Vector3(-0.9 + i * 0.36, 1.72, 0.18), Vector3(-0.9 + i * 0.36, 1.75, 0.27)], [0.014, 0.011], 6, m.tone(0.1), Mason.END)
		m.at = Transform3D.IDENTITY
		m.open = was
	for h: Array in cut: _dressing(m, h, 0.175, 0.34)
	for f in sides:  # a string course to throw the rain clear
		var e := _split(m, -2.0, 2.0, 0.55, 0.95)
		for i in e.size() - 1:
			m.stock(Mason.STONE, 0.022, 1, 0.0, 0.004, Mason.STONE, 0.10)
			m.bar(Mason.lay(Vector3((e[i] + e[i + 1]) * 0.5, 2.915, f * 0.12), ALONG, Vector3(0, 0, f)), Vector3(e[i + 1] - e[i] - 0.008, 0.17, 0.19), m.tone(0.07, STONES[i % 4]))
	if t == "window":
		m.stock(Mason.STONE, 0.025, 1, 0.0, 0.004, Mason.STONE, 0.08)
		m.bar(Mason.lay(Vector3(0, 0.945, 0.03), ALONG, OUT), Vector3(2.06, 0.11, 0.47), m.tone(0.06))
		_casements(m)

## A pair of leaded lights standing open, and their frame.
static func _casements(m: Mason) -> void:
	for s: float in [-1.0, 1.0]:
		_beam(m, Vector3(s * 0.775, 1.6, 0.06), Vector3.UP, OUT, Vector3(1.2, 0.05, 0.10), DARKWOOD)
		m.at = Transform3D(Basis(Vector3.UP, s * 1.95), Vector3(s * 0.76, 1.6, 0.13))
		var mid := s * -0.365
		for y: float in [-0.545, 0.545]: _board(m, Vector3(mid, y, 0), ALONG, OUT, Vector3(0.72, 0.06, 0.04), DARKWOOD)
		for x: float in [0.035, 0.695]: _board(m, Vector3(-s * x, 0, 0), Vector3.UP, OUT, Vector3(1.03, 0.06, 0.04), DARKWOOD)
		m.stock(Mason.LEADED)
		for f: float in [1.0, -1.0]: m.quad(Vector3(mid - f * 0.31, -0.52, f * 0.004), Vector3(mid + f * 0.31, -0.52, f * 0.004), Vector3(mid + f * 0.31, 0.52, f * 0.004), Vector3(mid - f * 0.31, 0.52, f * 0.004))
		for y: float in [-0.4, 0.4]: _strap(m, Vector3(-s * 0.10, y, 0.024), ALONG, OUT, Vector3(0.24, 0.035, 0.008), 0.1)
		m.at = Transform3D.IDENTITY
	for y: float in [1.025, 2.175]: _beam(m, Vector3(0, y, 0.06), ALONG, OUT, Vector3(1.6, 0.05, 0.10), DARKWOOD)

# ---------------------------------------------------------------- timber

static func _wood_wall(m: Mason, t: String, look: int) -> void:
	var door := t == "doorway"
	for s: Array in [[-1.95, -0.7], [0.7, 1.95]] if door else [[-1.95, 1.95]]:
		_beam(m, Vector3((s[0] + s[1]) * 0.5, 0.11, 0), ALONG, OUT, Vector3(s[1] - s[0], 0.22, 0.27))
	_beam(m, Vector3(0, 2.87, 0), ALONG, OUT, Vector3(3.9, 0.26, 0.28))
	var studs: Array[float] = []
	studs.assign([0.0] if t == "wall" else [-0.80, 0.80] if door else [-0.90, 0.90])
	for x in studs:
		_beam(m, Vector3(x, 1.48, 0), Vector3.UP, OUT, Vector3(2.54, 0.20, 0.23))
		for y: float in [0.13, 2.84]: _pegs(m, Vector3(x, y, 0.136), Vector3(0.045, 0.02, 0))
	if t == "wall":
		for s: float in [-1.0, 1.0]: _beam(m, Vector3(s * 0.98, 1.50, 0), ALONG, OUT, Vector3(1.78, 0.17, 0.20))
	elif door:
		_beam(m, Vector3(0, 2.51, 0), ALONG, OUT, Vector3(1.40, 0.22, 0.26))
		_pegs(m, Vector3(-0.8, 2.5, 0.116), Vector3(0.04, 0.03, 0))
		_pegs(m, Vector3(0.8, 2.5, 0.116), Vector3(0.04, 0.03, 0))
	else:
		_beam(m, Vector3(0, 2.29, 0), ALONG, OUT, Vector3(1.62, 0.18, 0.24))
		_beam(m, Vector3(0, 0.95, 0.03), ALONG, OUT, Vector3(2.06, 0.10, 0.38))
		_board(m, Vector3(0, 1.6, 0), Vector3.UP, OUT, Vector3(1.2, 0.055, 0.06), DARKWOOD)
		_board(m, Vector3(0, 1.62, 0.012), ALONG, OUT, Vector3(1.6, 0.05, 0.05), DARKWOOD)
	# braces, as a carpenter would: in pairs, each against the other
	var foot := 0.24
	for s: float in [-1.0, 1.0]:
		if t == "wall" and look == 1:
			_brace(m, Vector3(s * 0.12, foot + 1.16, 0), Vector3(s * 1.84, foot + 0.02, 0))
			_brace(m, Vector3(s * 0.12, 1.62, 0), Vector3(s * 1.84, 2.72, 0))
		elif t == "wall" or look == 2:
			var x := 0.95 if t == "wall" else 1.05
			_brace(m, Vector3(s * x, 2.74, 0), Vector3(s * 1.86, 1.78 if t == "wall" else 1.6, 0))
			if t == "wall" and look == 2: _brace(m, Vector3(s * x, foot, 0), Vector3(s * 1.86, 1.36, 0))
		elif door and look == 1:
			_brace(m, Vector3(s * 1.0, foot, 0), Vector3(s * 1.86, 1.45, 0))
	# boards between, butted with gaps, battens over the gaps to the weather
	var flat_low := look == 2 and not door
	var low := 0.90 if t == "window" else 1.42
	m.stock(Mason.BOARD, 0.0, 1, 0.0, 0.0, -1, 0.0)
	for h: Array in [[-1.95, 1.95, 0.2, 2.75]] if t == "wall" else [[-1.95, -0.75, 0.2, 2.75], [0.75, 1.95, 0.2, 2.75], [-0.75, 0.75, 2.45 if door else 2.25, 2.75]] + ([] if door else [[-0.85, 0.85, 0.2, 0.92]]):
		m.bar(Mason.lay(Vector3((h[0] + h[1]) * 0.5, (h[2] + h[3]) * 0.5, 0), ALONG, OUT), Vector3(h[1] - h[0], h[3] - h[2], 0.02), Color(0.16, 0.15, 0.14))
	if flat_low:  # weatherboards, each lapped over the one below
		for f: float in [1.0, -1.0]:
			for i in 6:
				var tall := (low - 0.18) / 6.0
				_board(m, Vector3(0, 0.2 + (i + 0.5) * tall, f * 0.052), ALONG, Vector3(0, -0.14, f), Vector3(3.9, tall + 0.035, 0.026))
	var e := _split(m, -1.88, 1.88, 0.22, 0.36)
	for i in e.size() - 1:
		for s: Array in _spans(t, e[i], e[i + 1], low if flat_low else 0.18, 2.78):
			if s[1] - s[0] < 0.1: continue
			var x0 := e[i]
			var x1 := e[i + 1]
			for h: Array in _holes(t):  # a board beside an opening is ripped to fit
				if s[1] > h[2] + 0.1 and s[0] < h[3] - 0.1:
					if x0 < h[1] and x1 > h[1]: x0 = h[1]
					if x1 > h[0] and x0 < h[0]: x1 = h[0]
			var z := m.r(-0.008, 0.008)
			_board(m, Vector3((x0 + x1) * 0.5, (s[0] + s[1]) * 0.5, z), Vector3.UP, OUT, Vector3(s[1] - s[0], x1 - x0 - m.r(0.006, 0.014), 0.075))
			for y: float in [s[0] + 0.11, s[1] - 0.11]:
				for q: float in [-0.06, 0.06]: _nail(m, Vector3((x0 + x1) * 0.5 + q, y + m.r(-0.01, 0.01), z + 0.037), OUT)
			if look != 1 and i:
				m.lods = Mason.NEAR
				_board(m, Vector3(e[i], (s[0] + s[1]) * 0.5, 0.048), Vector3.UP, OUT, Vector3(s[1] - s[0], 0.055, 0.020), DARKWOOD)
				m.lods = Mason.NEAR | Mason.MID
	if t == "window": _shutters(m)

static func _brace(m: Mason, a: Vector3, b: Vector3) -> void:
	_beam(m, (a + b) * 0.5, b - a, OUT, Vector3(a.distance_to(b) + 0.05, 0.15, 0.17))

## Ledged shutters hooked back against the wall.
static func _shutters(m: Mason) -> void:
	for s: float in [-1.0, 1.0]:
		m.at = Transform3D(Basis(Vector3.UP, s * 0.10), Vector3(s * 0.86, 1.6, 0.15))
		var e := _split(m, 0.02, 0.78, 0.17, 0.22)
		for i in e.size() - 1: _board(m, Vector3(s * (e[i] + e[i + 1]) * 0.5, 0, 0.02), Vector3.UP, OUT, Vector3(1.20, e[i + 1] - e[i] - 0.008, 0.032), Color(0.93, 0.98, 0.92))
		for y: float in [-0.42, 0.42]:
			_board(m, Vector3(s * 0.40, y, 0.046), ALONG, OUT, Vector3(0.72, 0.095, 0.026), DARKWOOD)
			_strap(m, Vector3(s * 0.20, y, 0.062), ALONG, OUT, Vector3(0.40, 0.035, 0.007), 0.1)
		_board(m, Vector3(s * 0.40, 0, 0.044), Vector3(s * 0.62, 0.74, 0), OUT, Vector3(0.96, 0.085, 0.024), DARKWOOD)
		m.at = Transform3D.IDENTITY

# ---------------------------------------------------------------- iron

static func _iron(m: Mason, p: Vector3, along: Vector3, face: Vector3, s: Vector3, col := IRONWORK) -> void:
	m.stock(Mason.IRON, minf(0.010, s.z * 0.4), 1, 0.0, 0.003, Mason.IRON, 0.05)
	m.bar(Mason.lay(p, along, face), s, m.tone(0.12, col))

static func _rivets(m: Mason, a: Vector3, b: Vector3, face: Vector3, gap := 0.19) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / gap))
	m.lods = Mason.NEAR
	for i in n: m.stud(a.lerp(b, (i + 0.5) / n), face, 0.032, 0.022, Mason.IRON, m.tone(0.10, Color(0.92, 0.91, 0.90)))
	m.lods = Mason.NEAR | Mason.MID

## Plates lapped over one another on an iron frame, riveted along every seam. To a room it is lined with oak.
static func _iron_wall(m: Mason, t: String, rooms: int, look: int) -> void:
	var hole: Array = [] if t == "wall" else _holes(t)[0]
	var edges: Array[float] = []
	edges.assign([-1.9, -0.63, 0.63, 1.9] if t == "wall" else [-1.9, hole[0] - 0.06, hole[1] + 0.06, 1.9])
	m.stock(Mason.IRON, 0.0, 1, 0.0, 0.0, -1, 0.0)
	for h: Array in [[-1.95, 1.95, 0.1, 2.9]] if t == "wall" else [[-1.95, hole[0] - 0.02, 0.1, 2.9], [hole[1] + 0.02, 1.95, 0.1, 2.9], [hole[0], hole[1], hole[3] + 0.02, 2.9]] + ([] if t == "doorway" else [[hole[0], hole[1], 0.1, hole[2] - 0.02]]):
		m.bar(Mason.lay(Vector3((h[0] + h[1]) * 0.5, (h[2] + h[3]) * 0.5, 0), ALONG, OUT), Vector3(h[1] - h[0], h[3] - h[2], 0.13), Color(0.25, 0.25, 0.26))
	var rows: Array[float] = []
	rows.assign([0.16, 1.02, 1.95, 2.84] if t != "window" else [0.16, 0.94, 2.26, 2.84])
	for f: float in [1.0, -1.0]:
		var z := func(d: float) -> float: return f * d
		var out := Vector3(0, 0, f)
		if f < 0.0 and rooms:
			var was := m.open
			m.open = 0.0
			var e := _split(m, -1.88, 1.88, 0.24, 0.38)
			for i in e.size() - 1:
				for s: Array in _spans(t, e[i], e[i + 1], 0.16, 2.84): _board(m, Vector3((e[i] + e[i + 1]) * 0.5, (s[0] + s[1]) * 0.5, -0.082), Vector3.UP, out, Vector3(s[1] - s[0], e[i + 1] - e[i] - 0.010, 0.030), DARKWOOD)
			for y: float in [0.55, 2.55] if t != "window" else [0.55, 2.55]:
				for s: Array in [[-1.86, 1.86]] if t != "doorway" or y > 2.4 else [[-1.86, -0.78], [0.78, 1.86]]:
					_strap(m, Vector3((s[0] + s[1]) * 0.5, y, -0.103), ALONG, out, Vector3(s[1] - s[0], 0.09, 0.012), 0.27)
			m.open = was
			continue
		for c in 3:
			for w in 3:
				for s: Array in _spans(t, edges[c] + 0.08, edges[c + 1] - 0.08, rows[w], rows[w + 1]):
					var lap := 0.0 if w % 2 else 0.012
					var x0 := edges[c] - (0.03 if c % 2 else 0.0)
					var x1 := edges[c + 1] + (0.03 if c % 2 else 0.0)
					if hole and s[0] >= hole[2] - 0.1 and s[1] <= hole[3] + 0.1:
						if c == 0: x1 = hole[0]
						if c == 2: x0 = hole[1]
					_iron(m, Vector3((x0 + x1) * 0.5, (s[0] + s[1]) * 0.5, z.call(0.075 + lap + (0.010 if c % 2 else 0.0))), ALONG, out + Vector3(m.r(-0.006, 0.006), m.r(-0.006, 0.006), 0), Vector3(x1 - x0, s[1] - s[0] + 0.05, 0.022), Color.WHITE)
		for w: int in [1, 2]:
			for s: Array in [[-1.86, 1.86]] if hole.is_empty() or w == 2 and t == "window" else [[-1.86, hole[0] - 0.1], [hole[1] + 0.1, 1.86]]: _rivets(m, Vector3(s[0], rows[w], z.call(0.099)), Vector3(s[1], rows[w], z.call(0.099)), out)
		for c: int in [1, 2]:
			_iron(m, Vector3(edges[c], 1.5, z.call(0.118)), Vector3.UP, out, Vector3(2.74, 0.13, 0.045))
			_rivets(m, Vector3(edges[c], 0.18, z.call(0.140)), Vector3(edges[c], 2.82, z.call(0.140)), out, 0.165)
		if t == "wall" and look != 0:  # flat ties across, plated where they meet
			var tall := 1.30 if look == 1 else 2.5
			for s: float in [-1.0, 1.0] if look == 1 else [1.0 * f]:
				var a := Vector3(-1.8, 1.5 - s * tall * 0.5, z.call(0.149))
				var b := Vector3(1.8, 1.5 + s * tall * 0.5, z.call(0.149))
				_iron(m, (a + b) * 0.5, b - a, out, Vector3(a.distance_to(b), 0.11, 0.012))
				_rivets(m, a + out * 0.006, b + out * 0.006, out, 0.24)
			if look == 1:
				_iron(m, Vector3(0, 1.5, z.call(0.161)), Vector3(1, 1, 0), out, Vector3(0.40, 0.40, 0.014))
				for k in 4: _rivets(m, Vector3(cos(k * PI / 2) * 0.2 - 0.001, 1.5 + sin(k * PI / 2) * 0.2, z.call(0.168)), Vector3(cos(k * PI / 2) * 0.2 + 0.001, 1.5 + sin(k * PI / 2) * 0.2, z.call(0.168)), out)
	for s: Array in [[-1.95, 1.95, 0.09, 0.18], [-1.95, 1.95, 2.92, 0.16]] if t != "doorway" else [[-1.95, -0.7, 0.09, 0.18], [0.7, 1.95, 0.09, 0.18], [-1.95, 1.95, 2.92, 0.16]]:
		_iron(m, Vector3((s[0] + s[1]) * 0.5, s[2], 0), ALONG, OUT, Vector3(s[1] - s[0], s[3], 0.30))
		for f: float in [1.0, -1.0]: _rivets(m, Vector3(s[0], s[2], f * 0.15), Vector3(s[1], s[2], f * 0.15), Vector3(0, 0, f), 0.26)
	if hole.is_empty(): return
	for s: float in [-1.0, 1.0]:
		_iron(m, Vector3(s * (hole[1] + 0.06), (hole[2] + hole[3]) * 0.5, 0), Vector3.UP, OUT, Vector3(hole[3] - hole[2], 0.12, 0.33))
	_iron(m, Vector3(0, hole[3] + 0.07, 0), ALONG, OUT, Vector3(hole[1] * 2.0 + 0.24, 0.14, 0.35))
	for f: float in [1.0, -1.0]: _rivets(m, Vector3(-hole[1], hole[3] + 0.07, f * 0.175), Vector3(hole[1], hole[3] + 0.07, f * 0.175), Vector3(0, 0, f))
	if t == "window":
		_iron(m, Vector3(0, 0.95, 0), ALONG, OUT, Vector3(1.84, 0.10, 0.42))
		m.stock(Mason.IRON)
		for k in 6: m.tube([Vector3(-0.66 + k * 0.264, 0.98, 0), Vector3(-0.66 + k * 0.264, 2.22, 0)], [0.020, 0.020], 7, m.tone(0.08, IRONWORK))
		for y: float in [1.38, 1.82]: _strap(m, Vector3(0, y, 0), ALONG, OUT, Vector3(1.6, 0.05, 0.05))

# ---------------------------------------------------------------- corners

static func _post(m: Mason, mat: int, arms: int) -> void:
	match mat:
		0:
			m.stock(Mason.BEAM, 0.030, 4, 0.006, 0.004, Mason.END, 0.05)
			m.bar(Mason.lay(Vector3(0, 1.49, 0), Vector3.UP, OUT), Vector3(3.02, 0.295, 0.295), m.tone(0.08), 1.14)  # thicker where the plates land
			for k in 4:
				if arms & 1 << k == 0: continue
				var turn := Transform3D(Basis(Vector3.UP, k * PI / 2), Vector3.ZERO)
				m.at = turn * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
				for y: float in [0.13, 2.84]: _pegs(m, Vector3(0, y, 0.150 if y < 1.0 else 0.168), Vector3(0.05, 0.025, 0))
				m.at = Transform3D.IDENTITY
		1:
			var y := 0.0
			for i in 7:  # quoins: each runs along one wall and shows its end on the other
				var h: float = [0.45, 0.40, 0.46, 0.38, 0.44, 0.40, 0.30][i]
				var w := [i % 4, (i + 1) % 4, (i + 2) % 4, (i + 3) % 4].filter(func(k: int) -> bool: return arms & 1 << k)
				var d: Vector2i = WAYS[w[0] if i % 2 == 0 or w.size() == 1 else w[1]]
				var on := Vector3(d.x, 0, d.y)
				var far := 0.30 if i % 2 == 0 or w.size() > 1 else 0.06
				m.stock(Mason.STONE, 0.026, 1, 0.0, 0.006, Mason.STONE, 0.10)
				m.bar(Mason.lay(Vector3(0, y + h * 0.5, 0) + on * far * 0.5, on, Vector3(-on.z, 0, on.x)), Vector3(0.40 + far, h - 0.014, 0.40 + m.r(-0.008, 0.008)), m.tone(0.09, STONES[i % 4]))
				y += h
			m.stock(Mason.STONE, 0.026, 1, 0.0, 0.004, Mason.STONE, 0.10)
			m.bar(Mason.lay(Vector3(0, 2.915, 0), ALONG, OUT), Vector3(0.47, 0.17, 0.47), m.tone(0.06))
		2:
			_iron(m, Vector3(0, 1.5, 0), Vector3.UP, OUT, Vector3(3.0, 0.30, 0.30))
			for k in 4:
				m.at = Transform3D(Basis(Vector3.UP, k * PI / 2), Vector3.ZERO)
				for x: float in [-0.10, 0.10]: _rivets(m, Vector3(x, 0.2, 0.15), Vector3(x, 2.8, 0.15), OUT, 0.23)
				for y: float in [0.09, 2.92]: _iron(m, Vector3(0, y, 0.155), ALONG, OUT, Vector3(0.35, 0.18, 0.03))
			m.at = Transform3D.IDENTITY

# ---------------------------------------------------------------- decks

## Slabs of all sizes that fill a square.
static func _flags(m: Mason, a: Vector2, b: Vector2, y: float, thick: float, most: float) -> void:
	var s := b - a
	if s.x > most or s.y > most:
		var k := m.r(0.36, 0.64)
		if s.x > s.y:
			_flags(m, a, Vector2(a.x + s.x * k, b.y), y, thick, most)
			_flags(m, Vector2(a.x + s.x * k, a.y), b, y, thick, most)
		else:
			_flags(m, a, Vector2(b.x, a.y + s.y * k), y, thick, most)
			_flags(m, Vector2(a.x, a.y + s.y * k), b, y, thick, most)
		return
	m.stock(Mason.STONE, 0.020, 1, 0.0, 0.008, Mason.STONE, 0.07)
	var up := (Vector3.UP + Vector3(m.r(-1, 1), 0, m.r(-1, 1)) * 0.006)
	m.bar(Mason.lay(Vector3((a.x + b.x) * 0.5, y - thick * 0.5 - m.r(0.0, 0.010), (a.y + b.y) * 0.5), ALONG, up), Vector3(s.x - 0.016, s.y - 0.016, thick), m.tone(0.10, STONES[m.rng.randi() % 4]))

## The upper face of a floor. over: how far it reaches past the cell along WAYS, where something ends there.
static func _deck(m: Mason, mat: int, thick: float, over: Array[float]) -> void:
	var lo := Vector2(-2.0 - over[3], -2.0 - over[2])
	var hi := Vector2(2.0 + over[1], 2.0 + over[0])
	var mid := (lo + hi) * 0.5
	m.stock([Mason.BOARD, Mason.ROUGH, Mason.IRON][mat], 0.0, 1, 0.0, 0.0, -1, 0.0)
	m.bar(Mason.lay(Vector3(mid.x, -0.055 - thick * 0.5, mid.y), ALONG, Vector3.UP), Vector3(hi.x - lo.x - 0.02, hi.y - lo.y - 0.02, thick - 0.05), Color(0.20, 0.19, 0.18))
	if mat == 0:
		var e := _split(m, lo.x, hi.x, 0.24, 0.36)
		for i in e.size() - 1:
			var cut := m.r(-1.2, 1.2) if i % 3 != 1 else 9.0  # most are pieced, over a joist
			for s: Array in [[lo.y, hi.y]] if cut > 2.0 else [[lo.y, roundf(cut / 0.8) * 0.8 + 0.4], [roundf(cut / 0.8) * 0.8 + 0.4, hi.y]]:
				_board(m, Vector3((e[i] + e[i + 1]) * 0.5, -thick * 0.5 - m.r(0.0, 0.008), (s[0] + s[1]) * 0.5), OUT, Vector3.UP, Vector3(s[1] - s[0] - 0.006, e[i + 1] - e[i] - m.r(0.006, 0.014), thick))
				for z: float in [s[0] + 0.07, s[1] - 0.07]:
					for q: float in [-0.07, 0.07]: _nail(m, Vector3((e[i] + e[i + 1]) * 0.5 + q, -0.004, z), Vector3.UP, 0.011)
	elif mat == 1:
		_flags(m, lo, hi, 0.0, thick, 1.02)
	else:
		for i in 2:
			for j in 2:
				var a := Vector2(lo.x if i == 0 else 0.0, lo.y if j == 0 else 0.0)
				var b := Vector2(0.0 if i == 0 else hi.x, 0.0 if j == 0 else hi.y)
				_iron(m, Vector3((a.x + b.x) * 0.5, -thick * 0.5 - 0.004 * ((i + j) % 2), (a.y + b.y) * 0.5), ALONG, Vector3.UP, Vector3(b.x - a.x - 0.008, b.y - a.y - 0.008, thick), Color.WHITE)
				for s: Array in [[Vector2(a.x, a.y + 0.07), Vector2(b.x, a.y + 0.07)], [Vector2(a.x, b.y - 0.07), Vector2(b.x, b.y - 0.07)], [Vector2(a.x + 0.07, a.y), Vector2(a.x + 0.07, b.y)], [Vector2(b.x - 0.07, a.y), Vector2(b.x - 0.07, b.y)]]:
					_rivets(m, Vector3(s[0].x, -0.003, s[0].y), Vector3(s[1].x, -0.003, s[1].y), Vector3.UP, 0.27)

static func _foundation(m: Mason, mat: int, ends: int) -> void:
	var over: Array[float] = []
	for k in 4: over.append((0.20 if mat != 2 else 0.17) * float(ends >> k & 1))
	var was := m.open
	if ends & COVERED: m.open = 0.15
	_deck(m, mat, [0.07, 0.13, 0.05][mat], over)
	m.open = was
	for k in 4:
		if ends >> k & 1 == 0: continue
		m.at = Transform3D(Basis(Vector3.UP, k * PI / 2), Vector3.ZERO)
		var more := ends >> (k + 1) % 4 & 1  # whether the wall turns a corner at its right, and at its left
		var less := ends >> (k + 3) % 4 & 1
		if mat == 0:  # squared logs, crossed at the corners
			for row in 8:
				var h := 0.40
				var y := -0.07 - (row + 0.5) * h
				var x0 := -2.0 + (_bond(row) if not less else 0.14 if row % 2 == 0 else -0.46)
				var x1 := 2.0 + (_bond(row) if not more else -0.14 if row % 2 else 0.46)
				m.lods = Mason.NEAR | Mason.MID
				m.stock(Mason.BEAM, 0.075, 4, 0.014, 0.012, Mason.END, 0.16)
				m.bar(Mason.lay(Vector3((x0 + x1) * 0.5, y, 1.99), ALONG, OUT), Vector3(x1 - x0, h - 0.012, 0.32), m.tone(0.12, Color(0.92, 0.92, 0.90)))
		elif mat == 1:
			m.stock(Mason.ROUGH, 0.0, 1, 0.0, 0.0, -1, 0.0)
			m.bar(Mason.lay(Vector3(0, -1.77, 1.96), ALONG, OUT), Vector3(4.0 + 0.2 * (more + less), 3.3, 0.22), MORTAR)
			_rubble(m, -2.0, 2.0, -3.37, [0.42, 0.40, 0.38, 0.42, 0.36, 0.44, 0.40, 0.42], 2.13, 0.16, [], true)
			if more:
				for i in 8:
					var on := ALONG if i % 2 else OUT
					var c := Vector3(1.95, -0.13 - (i + 0.5) * 0.405, 1.95)
					m.stock(Mason.STONE, 0.034, 1, 0.0, 0.008, Mason.STONE, 0.12)
					m.bar(Mason.lay(c - on * 0.12, on, Vector3(on.z, 0, on.x)), Vector3(0.68, 0.39, 0.44), m.tone(0.10, STONES[i % 4]))
		else:
			var e: Array[float] = [-2.0, -0.7, 0.7, 2.0]
			for row in 3:
				for c in 3: _iron(m, Vector3((e[c] + e[c + 1]) * 0.5, -0.62 - row * 1.1, 2.08 + (0.012 if (c + row) % 2 else 0.0)), ALONG, OUT, Vector3(e[c + 1] - e[c] + 0.03, 1.16, 0.024), Color.WHITE)
				_rivets(m, Vector3(-2.0, -0.10 - row * 1.1, 2.105), Vector3(2.0, -0.10 - row * 1.1, 2.105), OUT, 0.2)
			for x: float in [-0.7, 0.7]:
				_iron(m, Vector3(x, -1.7, 2.12), Vector3.UP, OUT, Vector3(3.3, 0.15, 0.026))
				_rivets(m, Vector3(x, -3.3, 2.133), Vector3(x, -0.1, 2.133), OUT)
			if more: _iron(m, Vector3(2.0, -1.72, 2.0), Vector3.UP, OUT, Vector3(3.34, 0.28, 0.28))
	m.at = Transform3D.IDENTITY

static func _floor(m: Mason, mat: int) -> void:
	_deck(m, mat, [0.06, 0.08, 0.05][mat], [0.0, 0.0, 0.0, 0.0])
	var was := m.open
	m.open = 0.0
	if mat == 1:
		var e := _split(m, -2.0, 2.0, 0.3, 0.42)
		for i in e.size() - 1: _board(m, Vector3((e[i] + e[i + 1]) * 0.5, -0.105, 0), OUT, Vector3.DOWN, Vector3(4.0, e[i + 1] - e[i] - 0.010, 0.03), DARKWOOD)
	for i in 5:
		if mat == 2:
			_iron(m, Vector3(0, -0.15, -1.6 + i * 0.8), ALONG, OUT, Vector3(4.0, 0.17, 0.03))
			_iron(m, Vector3(0, -0.245, -1.6 + i * 0.8), ALONG, Vector3.UP, Vector3(4.0, 0.13, 0.025))
		else:
			_beam(m, Vector3(0, -0.20, -1.6 + i * 0.8), ALONG, OUT, Vector3(4.0, 0.16, 0.13), DARKWOOD, -1)
	m.open = was

static func _stairs(m: Mason, mat: int) -> void:
	for i in 8:
		var y := (i + 1) * 0.375
		var z := -1.75 + i * 0.5
		if mat == 1:
			var e := _split(m, -1.2, 1.2, 0.7, 1.3)
			for k in e.size() - 1:
				m.stock(Mason.STONE, 0.030, 1, 0.0, 0.008, Mason.STONE, 0.10)
				m.bar(Mason.lay(Vector3((e[k] + e[k + 1]) * 0.5, y - 0.09, z), ALONG, OUT), Vector3(e[k + 1] - e[k] - 0.010, 0.18, 0.56), m.tone(0.08, STONES[(k + i) % 4]))
			for f: float in [1.0, -1.0]:  # what carries them: a solid flank, no thicker than it must be
				m.at = Transform3D(Basis(Vector3.UP, f * PI / 2), Vector3.ZERO)
				_rubble(m, -f * z - 0.25, -f * z + 0.25, maxf(y - 0.18 - 0.66, 0.0), [minf(y - 0.18, 0.66) * 0.52, minf(y - 0.18, 0.66) * 0.48], 1.14, 0.30, [], false)
				m.at = Transform3D.IDENTITY
			m.stock(Mason.RUBBLE, 0.0, 1, 0.0, 0.0, Mason.RUBBLE, 0.0)
			m.bar(Mason.lay(Vector3(0, maxf(y - 0.50, y * 0.5 - 0.09), z), ALONG, OUT), Vector3(2.1, minf(y - 0.18, 0.64), 0.5), Color(0.42, 0.41, 0.39))
		elif mat == 0:
			for q: float in [-0.145, 0.145]: _board(m, Vector3(0, y - 0.035, z + q - 0.02), ALONG, Vector3.UP, Vector3(2.36, 0.275, 0.07))
			_board(m, Vector3(0, y - 0.215, z + 0.20), ALONG, OUT, Vector3(2.2, 0.28, 0.03), DARKWOOD)
			for s: float in [-1.0, 1.0]:
				for q: float in [-0.145, 0.10]: _nail(m, Vector3(s * 1.09, y + 0.0, z + q), Vector3.UP, 0.014)
		else:
			_iron(m, Vector3(0, y - 0.02, z - 0.01), ALONG, Vector3.UP, Vector3(2.36, 0.54, 0.035))
			_iron(m, Vector3(0, y - 0.07, z - 0.27), ALONG, OUT, Vector3(2.36, 0.10, 0.02))
			_rivets(m, Vector3(-1.1, y - 0.003, z + 0.18), Vector3(1.1, y - 0.003, z + 0.18), Vector3.UP, 0.30)
	if mat == 1: return
	for s: float in [-1.0, 1.0]:
		var a := Vector3(1.13 * s, 0.02, -2.0)
		var b := Vector3(1.13 * s, 2.86, 1.86)
		if mat == 0:
			_beam(m, (a + b) * 0.5, b - a, ALONG, Vector3(a.distance_to(b), 0.34, 0.11))
			for i in 8: _nail(m, a.lerp(b, (i + 0.6) / 8.0) + Vector3(0.056 * s, 0.05, 0), Vector3(s, 0, 0), 0.020)
		else:
			_iron(m, (a + b) * 0.5, b - a, ALONG, Vector3(a.distance_to(b), 0.32, 0.03))
			for q: float in [-0.15, 0.15]: _iron(m, (a + b) * 0.5 + Vector3(0, q, 0), b - a, ALONG, Vector3(a.distance_to(b), 0.03, 0.10))
			_rivets(m, a + Vector3(0.016 * s, 0, 0), b + Vector3(0.016 * s, 0, 0), Vector3(s, 0, 0), 0.25)

# ---------------------------------------------------------------- roofs

## One slope at a time, in a frame where x runs along the ridge, -y down the slope from the peak, z out of it.
static func _slope(m: Mason, side: int) -> void:
	m.at = Transform3D(Basis(Vector3.UP, side * PI), Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, PITCH - PI / 2), Vector3(0, RIDGE, 0))

static func _roof(m: Mason, mat: int, ends: int) -> void:
	for side in 2:
		_slope(m, side)
		var low := SLOPE + (0.40 if ends >> side * 2 & 1 else 0.0)
		var x0 := -2.0 - (0.30 if ends >> (3 if side == 0 else 1) & 1 else 0.0)
		var x1 := 2.0 + (0.30 if ends >> (1 if side == 0 else 3) & 1 else 0.0)
		match mat:
			0: _thatch(m, x0, x1, low)
			1: _slates(m, x0, x1, low)
			2: _sheets(m, x0, x1, low)
		var deep: float = [-0.235, -0.075, -0.06][mat]  # the underside of what keeps the rain out
		var was := m.open
		m.open = 0.0
		m.stock(Mason.THATCH if mat == 0 else Mason.BOARD)
		m.quad(Vector3(x1, -low + 0.03, deep), Vector3(x0, -low + 0.03, deep), Vector3(x0, 0, deep), Vector3(x1, 0, deep), Color(0.26, 0.25, 0.23) if mat == 0 else Color(0.36, 0.34, 0.32))
		for i in 7: _board(m, Vector3((x0 + x1) * 0.5, -0.22 - i * 0.42, deep - 0.012), ALONG, OUT, Vector3(x1 - x0, 0.06, 0.028), DARKWOOD)
		for i in 5:  # rafters, their ends sawn plumb under the eaves
			_beam(m, Vector3(-1.6 + i * 0.8, -low * 0.5 + 0.03, deep - 0.09), Vector3.UP, OUT, Vector3(low - 0.12, 0.10, 0.13), DARKWOOD)
		_beam(m, Vector3((x0 + x1) * 0.5, -1.30, deep - 0.21), ALONG, OUT, Vector3(x1 - x0 - 0.06, 0.14, 0.14), DARKWOOD)
		m.open = was
		for g: int in [0, 1]:
			if ends >> (1 if g == side else 3) & 1:  # boards hide the raw edge, over a gable
				_beam(m, Vector3(2.29 if g == 0 else -2.29, -low * 0.5, deep * 0.5 - 0.03), Vector3.UP, ALONG, Vector3(low + 0.02, 0.24 - deep * 0.25, 0.055), DARKWOOD)
	m.at = Transform3D.IDENTITY
	var along := Vector2(-2.0 - 0.30 * (ends >> 3 & 1), 2.0 + 0.30 * (ends >> 1 & 1))
	_beam(m, Vector3((along.x + along.y) * 0.5, RIDGE - (0.44 if mat == 0 else 0.26), 0), ALONG, OUT, Vector3(along.y - along.x + 0.10, 0.20, 0.13), DARKWOOD)
	_beam(m, Vector3(0, 0.62, 0), OUT, Vector3.UP, Vector3(1.7, 0.12, 0.15), DARKWOOD)
	_ridge(m, mat, along.x, along.y)
	for g in 2:
		if ends >> (1 if g == 0 else 3) & 1:
			m.at = Transform3D(Basis(Vector3.UP, PI / 2 if g == 0 else -PI / 2), Vector3.ZERO)
			_gable(m, mat)
	m.at = Transform3D.IDENTITY

## Straw in thick courses, each combed over the one below; cut square at the eaves.
static func _thatch(m: Mason, x0: float, x1: float, low: float) -> void:
	m.stock(Mason.THATCH)
	var n := 6
	var step := low / n
	m.lods = Mason.MID
	for i in n:
		var d := low - i * step
		var rows: Array[PackedVector3Array] = []
		for q: Vector2 in [Vector2(0.05, 0.045 - (0.27 if i == 0 else 0.075)), Vector2(0.02, 0.058), Vector2(step + 0.12, -0.02)]:
			var row := PackedVector3Array()
			for k in 5: row.append(Vector3(lerpf(x0, x1, k / 4.0), -d + q.x, q.y))
			rows.append(row)
		m.sheet(rows, [Color(0.24, 0.24, 0.24), Color(0.5, 0.5, 0.5), Color(0.44, 0.44, 0.44)])
	m.lods = Mason.NEAR
	for i in n:
		var d := low - i * step
		var eave := i == 0
		var lip := 0.27 if eave else 0.075
		var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		var off := Vector2(m.r(), m.r())
		var many := roundi((x1 - x0) / 0.10)
		for k in many + 1:
			var x := lerpf(x0, x1, float(k) / many)
			var edge := absf(absf(x) - 2.0) < 0.05 or x < -2.0 or x > 2.0  # the same at every seam
			var j := 0.0 if edge else m.r(-0.035, 0.035)
			var hump := 0.012 * sin(x * PI * 1.5 + i * 2.0) * (0.0 if edge else 1.0)
			rows[0].append(Vector3(x, -d + j * 0.6 + 0.05, 0.045 - lip))
			rows[1].append(Vector3(x, -d + j, 0.030 + hump - lip * 0.35))
			rows[2].append(Vector3(x, -d + 0.045 + j * 0.5, 0.058 + hump))
			rows[3].append(Vector3(x, -d + step * 0.5, 0.045 + hump))
			rows[4].append(Vector3(x, -d + step + 0.12, -0.02))
		var t := m.tone(0.07)
		m.sheet(rows, [t.darkened(0.55), t.darkened(0.30), t.lightened(0.04), t, t.darkened(0.12)], off)
	m.lods = Mason.NEAR | Mason.MID

static func _slates(m: Mason, x0: float, x1: float, low: float) -> void:
	m.stock(Mason.SLATE)
	m.quad(Vector3(x0, -low + 0.04, -0.02), Vector3(x1, -low + 0.04, -0.02), Vector3(x1, 0, -0.02), Vector3(x0, 0, -0.02), Color(0.16, 0.16, 0.17))
	var n := 11
	var step := low / n
	for i in n:
		var d := low - i * step
		var e := _split(m, x0 + (_bond(i) if x0 > -2.1 else 0.0), x1 + (_bond(i) if x1 < 2.1 else 0.0), 0.20, 0.36)
		for k in e.size() - 1:
			var a := e[k] + 0.004
			var b := e[k + 1] - 0.004
			var y := -d + m.r(-0.014, 0.014)
			var top := y + step * 1.7
			var h := 0.045 + m.r(-0.006, 0.010)
			var turn := m.r(-0.010, 0.010)
			var t := m.tone(0.15, [Color.WHITE, Color(0.95, 0.98, 1.0), Color(1.06, 1.0, 0.94), Color(0.90, 0.90, 0.90)][m.rng.randi() % 4])
			var p := [Vector3(a, y - turn, h), Vector3(b, y + turn, h), Vector3(b, top, -0.008), Vector3(a, top, -0.008)]
			m.quad(p[0], p[1], p[2], p[3], t)
			m.lods = Mason.NEAR
			var thick := Vector3(0, 0, -0.024)
			m.quad(p[0] + thick, p[1] + thick, p[1], p[0], t.darkened(0.25))
			m.quad(p[1] + thick, p[2] + thick, p[2], p[1], t.darkened(0.3))
			m.quad(p[3] + thick, p[0] + thick, p[0], p[3], t.darkened(0.3))
			m.lods = Mason.NEAR | Mason.MID
	_board(m, Vector3((x0 + x1) * 0.5, -low + 0.05, -0.05), ALONG, OUT, Vector3(x1 - x0, 0.12, 0.03), DARKWOOD)

static func _sheets(m: Mason, x0: float, x1: float, low: float) -> void:
	var e: Array[float] = [x0, -1.5, -0.5, 0.5, 1.5, x1]
	for c in 5:
		for w in 2:
			_iron(m, Vector3((e[c] + e[c + 1]) * 0.5, -low + (w + 0.5) * low * 0.5, 0.012 + 0.014 * w), ALONG, OUT, Vector3(e[c + 1] - e[c] + 0.01, low * 0.5 + 0.06, 0.022), Color.WHITE)
		_rivets(m, Vector3(e[c], -low * 0.5, 0.036), Vector3(e[c + 1], -low * 0.5, 0.036), OUT)
		_rivets(m, Vector3(e[c], -low + 0.06, 0.022), Vector3(e[c + 1], -low + 0.06, 0.022), OUT, 0.25)
		if c:
			_iron(m, Vector3(e[c], -low * 0.5, 0.045), Vector3.UP, OUT, Vector3(low + 0.02, 0.085, 0.05))
			for s: float in [-0.085, 0.085]: _rivets(m, Vector3(e[c] + s, -low + 0.1, 0.030), Vector3(e[c] + s, -0.1, 0.040), OUT, 0.26)
	m.stock(Mason.IRON)

static func _ridge(m: Mason, mat: int, x0: float, x1: float) -> void:
	if mat == 0:  # a saddle of straw, scalloped, pinned down with rods and weighted with crossed poles
		m.stock(Mason.THATCH)
		var rows: Array[PackedVector3Array] = []
		var sn := sin(PITCH)
		var cs := cos(PITCH)
		var many := roundi((x1 - x0) / 0.125)
		for j in 9:
			var q := (j - 4) / 4.0
			var row := PackedVector3Array()
			for k in many + 1:
				var x := lerpf(x0, x1, float(k) / many)
				var far := 0.50 + 0.10 * absf(sin(x * TAU))
				var d := far * signf(q) * (1.0 if absf(q) > 0.9 else 0.985 if absf(q) > 0.7 else absf(q))
				var h := 0.055 if absf(q) > 0.9 else 0.125
				var peak := 0.10 * (1.0 - absf(q)) * (1.0 - absf(q))
				row.append(Vector3(x, RIDGE - absf(d) * sn + h * cs - peak * 0.6, -d * cs - h * sn * signf(q)))
			rows.append(row)
		var t := m.tone(0.04, Color(1.06, 1.02, 0.92))
		m.sheet(rows, [t.darkened(0.45), t, t, t, t.lightened(0.05), t, t, t, t.darkened(0.45)])
		for side in 2:
			_slope(m, side)
			m.lods = Mason.NEAR
			m.stock(Mason.BEAM)
			for d: float in [0.18, 0.44]: m.tube([Vector3(x0, -d, 0.145), Vector3(x1, -d, 0.145)], [0.014, 0.014], 5, Color(0.55, 0.5, 0.42))
			for k in 16:
				if k < 16: m.tube([Vector3(-2.0 + k * 0.25, -0.18 if k % 2 else -0.44, 0.152), Vector3(-1.75 + k * 0.25, -0.44 if k % 2 else -0.18, 0.152)], [0.011, 0.011], 4, Color(0.55, 0.5, 0.42))
			m.lods = Mason.NEAR | Mason.MID
		m.at = Transform3D.IDENTITY
		for x: float in [-1.5, -0.5, 0.5, 1.5]:
			for s: float in [-1.0, 1.0]:
				_beam(m, Vector3(x + s * 0.055, RIDGE + 0.02, s * 0.10), Vector3(0, 0.62, -s * 0.86), ALONG, Vector3(1.10, 0.10, 0.10))
	elif mat == 1:  # angled ridge tiles, each lapped over the next
		var n := roundi((x1 - x0) / 0.5)
		for i in n:
			var a := lerpf(x0, x1, float(i) / n)
			var b := lerpf(x0, x1, (i + 1.0) / n) + 0.02
			m.stock(Mason.STONE)
			var t := m.tone(0.10, Color(0.72, 0.74, 0.80))
			var rows: Array[PackedVector3Array] = []
			for j in 7:
				var g := PI * (j / 6.0) - PI / 2
				var y := cos(g) * 0.13 + RIDGE - 0.02 - (0.05 if j in [0, 6] else 0.0)
				rows.append(PackedVector3Array([Vector3(a, y, -sin(g) * 0.155), Vector3(b - 0.09, y, -sin(g) * 0.155), Vector3(b - 0.08, y + 0.018, -sin(g) * 0.170), Vector3(b, y + 0.018, -sin(g) * 0.170)]))
			m.sheet(rows, [t])
	else:
		for side in 2:
			_slope(m, side)
			_iron(m, Vector3((x0 + x1) * 0.5, -0.13, 0.055), ALONG, OUT, Vector3(x1 - x0, 0.30, 0.022))
			_rivets(m, Vector3(x0, -0.22, 0.066), Vector3(x1, -0.22, 0.066), OUT, 0.25)
		m.at = Transform3D.IDENTITY
		_iron(m, Vector3((x0 + x1) * 0.5, RIDGE + 0.05, 0), ALONG, OUT, Vector3(x1 - x0 + 0.02, 0.08, 0.10))

## Closes the end of a roof, in a frame where the way out is +z.
static func _gable(m: Mason, mat: int) -> void:
	m.at = m.at * Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.0))
	var peak := RIDGE - 0.22
	var run := peak / tan(PITCH)
	if mat == 1:
		m.stock(Mason.PLASTER)
		for f: float in [1.0, -1.0]:
			m.quad(Vector3(-f * run, 0, f * 0.075), Vector3(f * run, 0, f * 0.075), Vector3(0, peak, f * 0.075), Vector3(0, peak, f * 0.075), Color(0.5, 0.49, 0.47))
	else:
		m.stock(Mason.BOARD)
		var e := _split(m, -run, run, 0.22, 0.34)
		for i in e.size() - 1:
			var h := peak * (1.0 - absf(e[i] + e[i + 1]) * 0.5 / run) + 0.05
			if mat == 0: _board(m, Vector3((e[i] + e[i + 1]) * 0.5, h * 0.5, 0), Vector3.UP, OUT, Vector3(h, e[i + 1] - e[i] - 0.010, 0.07))
			else: _iron(m, Vector3((e[i] + e[i + 1]) * 0.5, h * 0.5, 0.01 * (i % 2)), Vector3.UP, OUT, Vector3(h, e[i + 1] - e[i] + 0.03, 0.06), Color.WHITE)
	var col := Color.WHITE
	_beam(m, Vector3(0, 0.09, 0), ALONG, OUT, Vector3(4.1, 0.20, 0.27), col)
	_beam(m, Vector3(0, 0.78, 0), Vector3.UP, OUT, Vector3(1.2, 0.18, 0.21), col)
	for s: float in [-1.0, 1.0]:
		_brace(m, Vector3(s * 0.06, 0.24, 0), Vector3(s * 0.82, 0.78, 0))
		_pegs(m, Vector3(s * 0.09, 0.26, 0.09), Vector3(0.03, 0.02, 0))
	for f: float in [1.0, -1.0]:
		if mat == 2: _strap(m, Vector3(0, 0.09, f * 0.14), ALONG, Vector3(0, 0, f), Vector3(3.9, 0.12, 0.014), 0.2)
	_pegs(m, Vector3(0, 0.10, 0.136), Vector3(0.05, 0.02, 0))

# ---------------------------------------------------------------- the rest

static func _door(m: Mason, mat: int) -> void:
	var e := _split(m, -0.665, 0.665, 0.20, 0.30)
	for i in e.size() - 1:
		_board(m, Vector3((e[i] + e[i + 1]) * 0.5, 1.19, 0), Vector3.UP, OUT, Vector3(2.34, e[i + 1] - e[i] - 0.007, 0.065 + m.r(0, 0.008)), DARKWOOD if mat else Color(0.95, 0.93, 0.90))
	if mat == 0:
		for y: float in [0.36, 1.19, 2.02]:  # ledges behind, the straps in front go right through them
			_board(m, Vector3(0, y, -0.05), ALONG, Vector3.FORWARD, Vector3(1.26, 0.17, 0.045), DARKWOOD)
			if y != 1.19:
				_strap(m, Vector3(-0.12, y, 0.043), ALONG, OUT, Vector3(1.06, 0.062, 0.012), 0.21)
				m.stock(Mason.IRON)
				for s: float in [-1.0, 1.0]: m.tube([Vector3(0.40, y, 0.045), Vector3(0.48, y + s * 0.02, 0.046), Vector3(0.53, y + s * 0.07, 0.046), Vector3(0.49, y + s * 0.11, 0.046), Vector3(0.45, y + s * 0.085, 0.046)], [0.024, 0.017, 0.013, 0.012, 0.014], 6, m.tone(0.05, IRONWORK), Mason.IRON)
		_board(m, Vector3(0, 1.19, -0.045), Vector3(0.95, 1.5, 0), Vector3.FORWARD, Vector3(1.72, 0.14, 0.035), DARKWOOD)
	else:
		for f: float in [1.0, -1.0]:
			var out := Vector3(0, 0, f)
			for x: float in [-0.60, 0.60]: _strap(m, Vector3(x, 1.19, f * 0.042), Vector3.UP, out, Vector3(2.32, 0.11, 0.014), 0.17)
			for y: float in [0.08, 0.62, 1.19, 1.76, 2.30]: _strap(m, Vector3(0, y, f * 0.050), ALONG, out, Vector3(1.32, 0.115, 0.014), 0.165)
			for x: float in [-0.2, 0.2]:  # studs in the panels between
				for y: float in [0.35, 0.90, 1.47, 2.03]: _nail(m, Vector3(x, y, f * 0.036), out, 0.030)
	for y: float in [0.36, 2.02]:  # knuckles on the hinge side
		m.stock(Mason.IRON)
		m.tube([Vector3(-0.672, y - 0.07, 0.03), Vector3(-0.672, y + 0.07, 0.03)], [0.022, 0.022], 7, m.tone(0.05, IRONWORK), Mason.IRON)
	for f: float in [1.0, -1.0]:  # a plate, and a ring to pull
		var z := 0.044 if mat == 0 else 0.062
		if mat == 0 and f < 0.0: z = 0.038
		_strap(m, Vector3(0.50, 1.10 if mat == 0 or f > 0.0 else 1.10, f * z), Vector3.UP, Vector3(0, 0, f), Vector3(0.26, 0.15, 0.010), 0.13)
		m.stock(Mason.IRON)
		var ring: Array[Vector3] = []
		var fat: Array[float] = []
		for k in 13:
			ring.append(Vector3(0.50 + sin(TAU * k / 12) * 0.068, 1.06 + cos(TAU * k / 12) * 0.068, f * (z + 0.022 + 0.006 * cos(TAU * k / 12)))); fat.append(0.011)
		m.tube(ring, fat, 6, m.tone(0.05, Color(1.05, 1.05, 1.08)))
		m.stud(Vector3(0.50, 1.128, f * (z + 0.004)), Vector3(0, 0, f), 0.026, 0.040, Mason.IRON, m.tone(0.05))

static func _barrel(m: Mason, tall: float, r0: float, r1: float, staves: int) -> void:
	for i in staves:  # every stave bulges
		var a := TAU * i / staves
		var rows: Array[PackedVector3Array] = []
		var half := PI / staves * 0.965
		for j in 7:
			var q := j / 6.0
			var rad := lerpf(r0, r1, sin(q * PI))
			var row := PackedVector3Array()
			for k in 3: row.append(Vector3(sin(a + half * (k - 1)) * rad * (1.0 if k == 1 else 0.992), q * tall, cos(a + half * (k - 1)) * rad * (1.0 if k == 1 else 0.992)))
			rows.append(row)
		m.stock(Mason.BOARD)
		var grain: Array[PackedVector3Array] = []  # grain runs along a row, so rows go round
		for k in 3: grain.append(PackedVector3Array(rows.map(func(row: PackedVector3Array) -> Vector3: return row[2 - k])))
		m.sheet(grain, [m.tone(0.16, Color(0.92, 0.88, 0.84))])
	m.stock(Mason.BOARD)
	for i in 5:  # the head sits below the chime
		var x0 := -r0 + i * r0 * 0.4
		var x1 := x0 + r0 * 0.4
		var z0 := sqrt(maxf(r0 * r0 - pow(minf(absf(x0), absf(x1)), 2.0), 0.0)) * 0.97
		m.quad(Vector3(x0 + 0.003, tall - 0.035, z0), Vector3(x1 - 0.003, tall - 0.035, z0), Vector3(x1 - 0.003, tall - 0.035, -z0), Vector3(x0 + 0.003, tall - 0.035, -z0), m.tone(0.15, Color(0.85, 0.82, 0.78)))
	for q: float in [0.05, 0.24, 0.76, 0.95]:
		var a := lerpf(r0, r1, sin((q - 0.035) * PI)) + 0.007
		var b := lerpf(r0, r1, sin((q + 0.035) * PI)) + 0.007
		m.stock(Mason.IRON)
		m.tube([Vector3(0, (q - 0.035) * tall, 0), Vector3(0, (q + 0.035) * tall, 0)], [a, b], 18, m.tone(0.06, IRONWORK))

static func _campfire(m: Mason) -> void:
	for i in 11:  # a ring of river stones
		var a := TAU * i / 11 + m.r(-0.06, 0.06)
		m.stock(Mason.ROUGH, 0.07, 1, 0.0, 0.035, Mason.ROUGH, 0.35)
		m.bar(Mason.lay(Vector3(cos(a) * 0.58, 0.075, sin(a) * 0.58), Vector3(-sin(a), m.r(-0.15, 0.15), cos(a)), Vector3(cos(a), 0.4, sin(a))), Vector3(m.r(0.22, 0.32), m.r(0.17, 0.25), m.r(0.17, 0.23)), m.tone(0.15, STONES[i % 5]))
	for i in 16:  # ash and embers
		var a := i * 2.4
		m.stock(Mason.ROUGH, 0.02, 1, 0.0, 0.02, Mason.ROUGH, 0.3)
		m.bar(Mason.lay(Vector3(cos(a), 0, sin(a)) * 0.11 * sqrt(i) + Vector3(0, 0.03, 0), Vector3(cos(a * 3), 0.2, sin(a * 3)), Vector3.UP), Vector3(0.13, 0.10, 0.06), Color(0.10, 0.095, 0.09) if i % 3 else Color(0.34, 0.33, 0.32))
	for i in 7:  # logs leaning on one another, charred where they meet
		var a := TAU * i / 7 + m.r(-0.2, 0.2)
		var d := Vector3(cos(a), 0, sin(a))
		var top := Vector3(0, m.r(0.40, 0.52), 0) - d * 0.06
		var low := d * m.r(0.38, 0.46) + Vector3(0, 0.05, 0)
		m.stock(Mason.BEAM)
		m.tube([low, low.lerp(top, 0.5) + Vector3(0, 0.01, 0)], [0.062, 0.056], 8, m.tone(0.12), Mason.END)
		m.tube([low.lerp(top, 0.5) + Vector3(0, 0.01, 0), top], [0.056, 0.040], 8, Color(0.12, 0.11, 0.11), Mason.BEAM)

static func _workbench(m: Mason) -> void:
	for i in 3: _board(m, Vector3(0, 0.975, -0.31 + i * 0.31), ALONG, Vector3.UP, Vector3(2.0, 0.302, 0.085))
	for x: float in [-0.80, 0.80]:
		for z: float in [-0.34, 0.34]: _beam(m, Vector3(x, 0.47, z), Vector3.UP, OUT, Vector3(0.94, 0.12, 0.12))
		_beam(m, Vector3(x, 0.24, 0), OUT, ALONG, Vector3(0.78, 0.10, 0.07))
		_beam(m, Vector3(x, 0.86, 0), OUT, ALONG, Vector3(0.82, 0.11, 0.08))
	_beam(m, Vector3(0, 0.24, 0), ALONG, OUT, Vector3(1.72, 0.10, 0.07))
	for i in 3: _board(m, Vector3(-0.1, 0.31, -0.2 + i * 0.2), ALONG, Vector3.UP, Vector3(1.5, 0.19, 0.03), DARKWOOD)
	for i in 4: _board(m, Vector3(0, 1.16 + i * 0.165, -0.43), ALONG, OUT, Vector3(2.0 - 0.02 * (i % 2), 0.158, 0.03))
	for x: float in [-0.9, 0.9]: _beam(m, Vector3(x, 1.42, -0.47), Vector3.UP, OUT, Vector3(0.92, 0.09, 0.06))
	_board(m, Vector3(0, 1.80, -0.36), ALONG, Vector3.UP, Vector3(2.02, 0.20, 0.03))
	# a vice at the front, an anvil block, and what hangs on the wall
	_beam(m, Vector3(-0.62, 0.80, 0.52), ALONG, OUT, Vector3(0.46, 0.24, 0.07))
	m.stock(Mason.BEAM)
	m.tube([Vector3(-0.62, 0.80, 0.55), Vector3(-0.62, 0.80, 0.68)], [0.026, 0.030], 8, m.tone(), Mason.END)
	m.tube([Vector3(-0.78, 0.80, 0.655), Vector3(-0.46, 0.80, 0.655)], [0.013, 0.013], 6, m.tone(), Mason.END)
	_iron(m, Vector3(0.45, 1.075, 0.08), ALONG, OUT, Vector3(0.20, 0.10, 0.16))
	_iron(m, Vector3(0.45, 1.165, 0.08), ALONG, OUT, Vector3(0.40, 0.085, 0.15))
	m.stock(Mason.IRON)
	m.tube([Vector3(0.64, 1.172, 0.08), Vector3(0.74, 1.180, 0.08), Vector3(0.83, 1.188, 0.08)], [0.042, 0.028, 0.006], 8, m.tone(0.05))
	var hung := [[-0.70, 0.34], [-0.42, 0.28], [-0.16, 0.36], [0.14, 0.30]]
	for i in hung.size():
		var x: float = hung[i][0]
		var l: float = hung[i][1]
		m.stock(Mason.BEAM)
		m.tube([Vector3(x, 1.66 - l, -0.395), Vector3(x, 1.66, -0.395)], [0.013, 0.015], 6, m.tone(0.12, Color(1.2, 1.15, 1.05)), Mason.END)
		match i:
			0: _iron(m, Vector3(x, 1.66 - l, -0.39), ALONG, OUT, Vector3(0.15, 0.05, 0.05))
			1: _iron(m, Vector3(x, 1.66 - l - 0.09, -0.395), Vector3.UP, OUT, Vector3(0.20, 0.03, 0.012))
			2: _iron(m, Vector3(x + 0.05, 1.66 - l + 0.02, -0.395), ALONG, OUT, Vector3(0.14, 0.10, 0.018))
			3: _iron(m, Vector3(x, 1.66 - l - 0.06, -0.395), Vector3(0.2, 1, 0), OUT, Vector3(0.15, 0.05, 0.010))
	_board(m, Vector3(-0.15, 1.035, 0.12), Vector3(1, 0, 0.35), Vector3.UP, Vector3(0.62, 0.11, 0.035), Color(1.15, 1.1, 1.0))

static func _furnace(m: Mason) -> void:
	m.stock(Mason.ROUGH, 0.0, 1, 0.0, 0.0, -1, 0.0)
	m.bar(Mason.lay(Vector3(0, 0.62, -0.08), ALONG, OUT), Vector3(1.24, 1.2, 1.08), Color(0.24, 0.22, 0.20))
	for k in 4:
		m.at = Transform3D(Basis(Vector3.UP, k * PI / 2), Vector3.ZERO)
		_rubble(m, -0.52, 0.52, 0.0, [0.24, 0.20, 0.22, 0.19, 0.21, 0.18], 0.71, 0.16, [[-0.42, 0.42, 0.16, 0.92]] if k == 0 else [], false)
		for i in 6:
			m.stock(Mason.STONE, 0.028, 1, 0.0, 0.008, Mason.STONE, 0.12)
			var w := 0.30 if i % 2 else 0.22
			m.bar(Mason.lay(Vector3(0.725 - w * 0.5, [0.12, 0.34, 0.55, 0.755, 0.955, 1.15][i], 0.725 - (0.52 - w) * 0.5), ALONG, OUT), Vector3(w, [0.23, 0.19, 0.21, 0.18, 0.20, 0.17][i], 0.52 - w), m.tone(0.10, STONES[i % 4]))
	m.at = Transform3D.IDENTITY
	# the mouth: an arch of fire-blackened wedges over a hearth stone
	m.stock(Mason.STONE, 0.02, 1, 0.0, 0.005, Mason.STONE, 0.10)
	m.bar(Mason.lay(Vector3(0, 0.13, 0.74), ALONG, Vector3.UP), Vector3(1.0, 0.34, 0.12), m.tone(0.05))
	for i in 9:
		var a := lerpf(-1.35, 1.35, i / 8.0)
		var d := Vector3(sin(a), cos(a), 0)
		m.stock(Mason.STONE, 0.016, 1, 0.0, 0.004, Mason.STONE, 0.10)
		m.bar(Mason.lay(Vector3(0, 0.52, 0.66) + d * 0.40, d, OUT), Vector3(0.18, 0.118, 0.20), m.tone(0.10, Color(0.66, 0.62, 0.58)), 1.35)
	for s: float in [-1.0, 1.0]: m.bar(Mason.lay(Vector3(s * 0.40, 0.33, 0.66), Vector3.UP, OUT), Vector3(0.26, 0.18, 0.20), m.tone(0.10, Color(0.70, 0.66, 0.62)))
	m.stock(Mason.RUST)
	m.quad(Vector3(-0.34, 0.19, 0.47), Vector3(0.34, 0.19, 0.47), Vector3(0.34, 0.86, 0.47), Vector3(-0.34, 0.86, 0.47), Color(0.16, 0.10, 0.08))
	for i in 5: _strap(m, Vector3(-0.24 + i * 0.12, 0.215, 0.62), OUT, Vector3.UP, Vector3(0.30, 0.022, 0.022))
	# a shoulder of slabs, then the flue
	for i in 3:
		var w := 1.44 - i * 0.20
		m.stock(Mason.STONE, 0.026, 1, 0.0, 0.008, Mason.STONE, 0.10)
		for s: float in [-1.0, 1.0]: m.bar(Mason.lay(Vector3(s * w * 0.25, 1.31 + i * 0.13, 0), ALONG, OUT), Vector3(w * 0.5 - 0.01, 0.13, w), m.tone(0.10, STONES[i]))
	for i in 5:
		var w := 0.62 - i * 0.025
		for k in 4:
			m.at = Transform3D(Basis(Vector3.UP, (k + 0.5 * (i % 2)) * PI / 2 - 0.5 * (i % 2) * PI / 2), Vector3.ZERO)
			m.stock(Mason.ROUGH, 0.022, 1, 0.0, 0.010, Mason.ROUGH, 0.18)
			m.bar(Mason.lay(Vector3(0.05 if i % 2 else -0.05, 1.71 + i * 0.15, w * 0.5 - 0.08), ALONG, OUT), Vector3(w - 0.11, 0.142, 0.16), m.tone(0.14, STONES[(i + k) % 5]))
	m.at = Transform3D.IDENTITY
	for s: float in [-1.0, 1.0]: m.bar(Mason.lay(Vector3(0, 2.44, s * 0.19), ALONG, OUT), Vector3(0.66, 0.07, 0.26), m.tone(0.05))
	for s: float in [-1.0, 1.0]: m.bar(Mason.lay(Vector3(s * 0.24, 2.44, 0), OUT, ALONG), Vector3(0.16, 0.068, 0.18), m.tone(0.05))

static func _chest(m: Mason) -> void:
	for f: float in [1.0, -1.0]:
		for i in 2: _board(m, Vector3(0, 0.17 + i * 0.235, f * 0.315), ALONG, Vector3(0, 0, f), Vector3(1.06, 0.23, 0.04), OLD)
	for s: float in [-1.0, 1.0]:
		for i in 2: _board(m, Vector3(s * 0.525, 0.17 + i * 0.235, 0), OUT, Vector3(s, 0, 0), Vector3(0.62, 0.23, 0.04), OLD)
		for z: float in [-1.0, 1.0]: _beam(m, Vector3(s * 0.50, 0.265, z * 0.30), Vector3.UP, OUT, Vector3(0.53, 0.10, 0.10), DARKWOOD)
	_board(m, Vector3(0, 0.045, 0), ALONG, Vector3.UP, Vector3(1.0, 0.6, 0.05), DARKWOOD)
	for i in 6:  # a lid of staves, bent over
		var a := lerpf(-1.15, 1.15, i / 5.0)
		var n := Vector3(0, cos(a), sin(a))
		_board(m, Vector3(0, 0.50, 0) + Vector3(0, n.y * 0.22, n.z * 0.355), ALONG, n, Vector3(1.10, 0.165, 0.04), OLD)
	for s: float in [-1.0, 1.0]:
		m.stock(Mason.BOARD)
		for f: float in [-1.0, 1.0]:
			var p := [Vector3(s * 0.52, 0.52, 0.34), Vector3(s * 0.52, 0.52, -0.34), Vector3(s * 0.52, 0.66, -0.20), Vector3(s * 0.52, 0.66, 0.20)]
			if f * s > 0.0: m.quad(p[0], p[1], p[2], p[3], Color(0.40, 0.39, 0.38))
			else: m.quad(p[1], p[0], p[3], p[2], Color(0.40, 0.39, 0.38))
	for x: float in [-0.36, 0.36]:  # bands right round
		for i in 6:
			var a := lerpf(-1.15, 1.15, i / 5.0)
			var n := Vector3(0, cos(a), sin(a))
			_strap(m, Vector3(x, 0.50, 0) + Vector3(0, n.y * 0.244, n.z * 0.379), n.cross(ALONG), n, Vector3(0.172, 0.065, 0.008), 0.17)
		for f: float in [1.0, -1.0]: _strap(m, Vector3(x, 0.27, f * 0.340), Vector3.UP, Vector3(0, 0, f), Vector3(0.50, 0.065, 0.010), 0.16)
	_strap(m, Vector3(0, 0.44, 0.342), Vector3.UP, OUT, Vector3(0.18, 0.17, 0.014), 0.12)
	_strap(m, Vector3(0, 0.535, 0.365), Vector3.UP, OUT, Vector3(0.20, 0.07, 0.016))
	m.stock(Mason.IRON)
	for s: float in [-1.0, 1.0]: m.tube([Vector3(s * 0.55, 0.34, -0.10), Vector3(s * 0.60, 0.29, -0.06), Vector3(s * 0.60, 0.29, 0.06), Vector3(s * 0.55, 0.34, 0.10)], [0.012, 0.012, 0.012, 0.012], 6, m.tone(0.05, IRONWORK))

static func _bed(m: Mason) -> void:
	var sag := func(x: float, z: float) -> float: return 0.012 * sin(x * 7.0 + z * 3.0) + 0.010 * sin(z * 9.0)
	for f in 2:  # a straw tick, and a hide thrown over most of it
		var rows: Array[PackedVector3Array] = []
		var from := 1.0 if f == 0 else 1.02
		var to := -1.0 if f == 0 else -0.42
		var wide := 0.48 if f == 0 else 0.53
		var high := 0.15 if f == 0 else 0.185
		for j in 13:
			var z := lerpf(from, to, j / 12.0)
			var end := 1.0 - pow(absf(j / 6.0 - 1.0), 6.0) * (0.85 if f == 0 else 0.5)
			var row := PackedVector3Array()
			for i in 11:
				var x := i / 5.0 - 1.0
				row.append(Vector3(x * wide * (1.0 + (0.03 * sin(z * 11.0 + x * 4.0) if f else 0.0)), 0.01 + (high - 0.01) * pow(maxf(1.0 - pow(absf(x), 5.0), 0.0), 0.6) * end + sag.call(x, z) * end, z))
			rows.append(row)
		m.stock(Mason.CLOTH if f == 0 else Mason.HIDE)
		m.sheet(rows, [Color(0.52, 0.50, 0.46) if f == 0 else Color(0.56, 0.54, 0.52)])
	var fold: Array[PackedVector3Array] = []  # its edge turned back, showing the fleece
	for j in 5:
		var row := PackedVector3Array()
		for i in 11:
			var x := i / 5.0 - 1.0
			row.append(Vector3(x * 0.54, 0.02 + 0.19 * pow(maxf(1.0 - pow(absf(x), 5.0), 0.0), 0.6) + [0.0, 0.035, 0.045, 0.03, -0.02][j], -0.22 - j * 0.065 + 0.012 * sin(x * 9.0)))
		fold.append(row)
	m.stock(Mason.CLOTH)
	m.sheet(fold, [Color(0.66, 0.64, 0.60)])
	var pillow: Array[PackedVector3Array] = []
	for j in 9:
		var q := j / 8.0
		var row := PackedVector3Array()
		for i in 9:
			var x := i / 4.0 - 1.0
			row.append(Vector3(x * (0.36 - 0.02 * sin(q * PI)), 0.13 + 0.14 * sin(q * PI) * pow(maxf(1.0 - x * x * x * x, 0.0), 0.5), -0.53 - q * 0.40))
		pillow.append(row)
	m.sheet(pillow, [Color(0.60, 0.55, 0.52)])
	m.stock(Mason.HIDE)
	for z: float in [0.55, 0.05]: m.tube([Vector3(-0.54, 0.05, z), Vector3(-0.42, 0.20, z), Vector3(0, 0.215, z), Vector3(0.42, 0.20, z), Vector3(0.54, 0.05, z)], [0.012, 0.012, 0.012, 0.012, 0.012], 6, Color(0.30, 0.28, 0.26))

static func _totem(m: Mason) -> void:
	for i in 6:  # stones heaped about its foot
		var a := TAU * i / 6 + 0.3
		m.stock(Mason.ROUGH, 0.05, 1, 0.0, 0.03, Mason.ROUGH, 0.25)
		m.bar(Mason.lay(Vector3(cos(a) * 0.38, 0.13, sin(a) * 0.38), Vector3(-sin(a), 0, cos(a)), Vector3(cos(a), 0.5, sin(a))), Vector3(0.42, 0.30, 0.28), m.tone(0.14, STONES[i % 5]))
	m.stock(Mason.BEAM, 0.07, 3, 0.010, 0.01, Mason.END, 0.12)
	m.bar(Mason.lay(Vector3(0, 1.0, 0), Vector3.UP, OUT), Vector3(1.9, 0.40, 0.40), m.tone(0.05), 0.92)
	for y: float in [0.62, 1.62]:  # carved bands, painted
		m.stock(Mason.BEAM, 0.03, 1, 0.0, 0.004, Mason.BEAM, 0.05)
		m.bar(Mason.lay(Vector3(0, y, 0), Vector3.UP, OUT), Vector3(0.12, 0.45, 0.45), Color(0.62, 0.24, 0.18))
	for k in 4:  # a zigzag cut round it
		m.at = Transform3D(Basis(Vector3.UP, k * PI / 2), Vector3.ZERO)
		for i in 4: _board(m, Vector3(-0.135 + i * 0.09, 1.12, 0.200), Vector3(0.09, 0.20 * (1.0 if i % 2 else -1.0), 0), OUT, Vector3(0.24, 0.035, 0.03), Color(1.35, 1.3, 1.2))
	m.at = Transform3D.IDENTITY
	# the head: a brow, a beak, eyes, and wings held out
	m.stock(Mason.BEAM, 0.06, 1, 0.0, 0.01, Mason.END, 0.12)
	m.bar(Mason.lay(Vector3(0, 2.26, 0.03), Vector3.UP, OUT), Vector3(0.66, 0.56, 0.52), m.tone(0.05, Color(1.1, 1.08, 1.05)), 1.12)
	_beam(m, Vector3(0, 2.44, 0.31), ALONG, OUT, Vector3(0.68, 0.12, 0.12), DARKWOOD)
	m.stock(Mason.BEAM, 0.02, 1, 0.0, 0.0, Mason.BEAM, 0.08)
	m.bar(Mason.lay(Vector3(0, 2.18, 0.42), Vector3(0, -0.35, 1), Vector3(0, 1, 0.35)), Vector3(0.36, 0.20, 0.20), Color(0.72, 0.52, 0.26), 0.25)
	for s: float in [-1.0, 1.0]:
		m.stud(Vector3(s * 0.16, 2.33, 0.300), OUT, 0.075, 0.035, Mason.PLASTER, Color(0.55, 0.52, 0.46))
		m.stud(Vector3(s * 0.16, 2.33, 0.322), OUT, 0.036, 0.022, Mason.BEAM, Color(0.10, 0.09, 0.08))
		for i in 4:
			_board(m, Vector3(s * (0.36 + i * 0.15), 2.74 - i * 0.055, 0.02 * i), Vector3(s, 0.22, 0), OUT, Vector3(0.62 - i * 0.09, 0.13, 0.05), [Color(1.0, 0.42, 0.32), Color(1.25, 1.2, 1.1), Color(1.0, 0.42, 0.32), Color(0.45, 0.62, 0.66)][i])
	_beam(m, Vector3(0, 2.68, 0), ALONG, OUT, Vector3(1.10, 0.16, 0.20))
	m.stock(Mason.HIDE)
	for i in 3: m.tube([Vector3(-0.20, 1.76 + i * 0.03, 0.21), Vector3(0.20, 1.77 + i * 0.03, 0.21)], [0.014, 0.014], 5, Color(0.6, 0.56, 0.5))

static func _pack(m: Mason) -> void:
	var skin: Array[PackedVector3Array] = []
	for j in 9:
		var q := j / 8.0
		var row := PackedVector3Array()
		var rad := lerpf(0.27, 0.15, smoothstep(0.55, 1.0, q)) * (0.86 + 0.14 * sin(minf(q * 2.4, 1.0) * PI / 2))
		for i in 15:
			var a := TAU * i / 14
			row.append(Vector3(sin(a) * rad * 1.15, 0.02 + q * 0.56, cos(a) * rad * 0.85) * (1.0 + 0.025 * sin(a * 5.0 + q * 6.0)))
		skin.append(row)
	m.stock(Mason.HIDE)
	m.sheet(skin, [Color(0.58, 0.55, 0.50)])
	m.stock(Mason.HIDE, 0.05, 2, 0.01, 0.015, Mason.HIDE, 0.2)
	m.bar(Mason.lay(Vector3(0, 0.60, 0.01), ALONG, Vector3.UP), Vector3(0.52, 0.42, 0.09), Color(0.50, 0.26, 0.22))
	m.stock(Mason.CLOTH)
	m.tube([Vector3(-0.32, 0.70, -0.02), Vector3(-0.30, 0.70, -0.02), Vector3(0.30, 0.70, -0.02), Vector3(0.32, 0.70, -0.02)], [0.07, 0.085, 0.085, 0.07], 10, Color(0.42, 0.50, 0.52), Mason.CLOTH)
	for x: float in [-0.15, 0.15]:
		m.stock(Mason.HIDE, 0.006, 1, 0.0, 0.0, Mason.HIDE, 0.05)
		m.bar(Mason.lay(Vector3(x, 0.40, 0.235), Vector3.UP, OUT), Vector3(0.40, 0.045, 0.016), Color(0.30, 0.27, 0.24))
		_strap(m, Vector3(x, 0.42, 0.247), Vector3.UP, OUT, Vector3(0.06, 0.06, 0.010))
		m.stock(Mason.HIDE)
		m.tube([Vector3(x, 0.62, 0.08), Vector3(x, 0.78, 0.0), Vector3(x, 0.72, -0.10)], [0.014, 0.014, 0.014], 5, Color(0.30, 0.27, 0.24))

## What is left of a piece a long way off: a box or two, with the pattern of the whole painted on.
static func _afar(m: Mason, t: String, mat: int, fits: int) -> void:
	m.lods = Mason.FAR
	m.at = Transform3D.IDENTITY
	m.stock([Mason.BOARD, Mason.RUBBLE, Mason.IRON][mat], 0.0, 1, 0.0, 0.0, -2, 0.0)
	match t:
		"wall", "doorway", "window":
			for h: Array in [[-2.0, 2.0, 0.0, 3.0]] if t == "wall" else [[-2.0, _holes(t)[0][0], 0.0, 3.0], [_holes(t)[0][1], 2.0, 0.0, 3.0], [_holes(t)[0][0], _holes(t)[0][1], _holes(t)[0][3], 3.0]] + ([[-0.8, 0.8, 0.0, 1.0]] if t == "window" else []):
				var p := Vector3((h[0] + h[1]) * 0.5, (h[2] + h[3]) * 0.5, 0)
				if mat == 1: m.bar(Mason.lay(p, ALONG, OUT), Vector3(h[1] - h[0], h[3] - h[2], 0.33))
				else: m.bar(Mason.lay(p, Vector3.UP, OUT), Vector3(h[3] - h[2], h[1] - h[0], 0.20))
		"foundation": m.bar(Mason.lay(Vector3(0, -1.7, 0), ALONG, OUT), Vector3(4.2, 3.4, 4.2))
		"floor": m.bar(Mason.lay(Vector3(0, -0.12, 0), ALONG, OUT), Vector3(4.0, 0.24, 4.0))
		"door": m.bar(Mason.lay(Vector3(0, 1.19, 0), Vector3.UP, OUT), Vector3(2.34, 1.33, 0.08))
		"stairs":
			for i in 4: m.bar(Mason.lay(Vector3(0, 0.47 + i * 0.75, -1.5 + i), ALONG, OUT), Vector3(2.4, 0.55, 1.0))
		"post":
			m.stock([Mason.BEAM, Mason.STONE, Mason.IRON][mat], 0.0, 1, 0.0, 0.0, -1, 0.0)
			m.bar(Mason.lay(Vector3(0, 1.5, 0), Vector3.UP, OUT), Vector3(3.0, 0.36, 0.36))
		"roof":
			var x0 := -2.0 - 0.30 * (fits >> 3 & 1)
			var x1 := 2.0 + 0.30 * (fits >> 1 & 1)
			m.stock([Mason.THATCH, Mason.SLATES, Mason.IRON][mat])
			for side in 2:
				_slope(m, side)
				var low := SLOPE + (0.40 if fits >> side * 2 & 1 else 0.0)
				var a := x0 if side == 0 else -x1
				var b := x1 if side == 0 else -x0
				m.quad(Vector3(a, -low, 0.04), Vector3(b, -low, 0.04), Vector3(b, 0.02, 0.04), Vector3(a, 0.02, 0.04))
				m.quad(Vector3(b, -low, -0.12), Vector3(a, -low, -0.12), Vector3(a, 0, -0.12), Vector3(b, 0, -0.12), Color(0.25, 0.24, 0.22))
				m.quad(Vector3(a, -low, -0.12), Vector3(b, -low, -0.12), Vector3(b, -low, 0.04), Vector3(a, -low, 0.04), Color(0.3, 0.29, 0.27))
			m.stock([Mason.BOARD, Mason.PLASTER, Mason.IRON][mat])
			for g: int in [1, 3]:
				m.at = Transform3D(Basis(Vector3.UP, g * PI / 2), Vector3.ZERO)
				if fits >> g & 1:
					m.quad(Vector3(-1.95, 0, 2.0), Vector3(1.95, 0, 2.0), Vector3(0, RIDGE - 0.2, 2.0), Vector3(0, RIDGE - 0.2, 2.0))

## The builder of a piece with everything laid, for whoever wants its triangle counts; `mesh` finishes it.
static func make(t: String, mat: int, look: int, fits := 0) -> Mason:
	var m := Mason.new(look * 977 + mat * 311 + t.hash() % 1000)
	if t in Building.WALLS and fits == 3: m.open = 0.0
	if t in Items.GRID or t in ["post", "totem"]: m.foot = 0.0 if t != "roof" and t != "foundation" else -INF
	match t:
		"foundation": _foundation(m, mat, fits)
		"floor":
			m.open = 0.3
			_floor(m, mat)
		"stairs": _stairs(m, mat)
		"roof": _roof(m, mat, fits)
		"door":
			m.open = 0.5
			_door(m, mat)
		"post": _post(m, mat, fits)
		"keg":
			m.open = 0.3
			_barrel(m, 0.80, 0.27, 0.335, 14)
			m.stock(Mason.CLOTH)
			m.tube([Vector3(0.10, 0.76, 0), Vector3(0.12, 0.93, 0.02), Vector3(0.20, 1.03, 0.05)], [0.014, 0.012, 0.008], 5, Color(0.62, 0.56, 0.44))
		"campfire": _campfire(m)
		"workbench": _workbench(m)
		"furnace":
			m.open = 0.3
			_furnace(m)
		"chest": _chest(m)
		"bed": _bed(m)
		"totem": _totem(m)
		"pack": _pack(m)
		_:  # the weather is in front, unless only the room is
			var flip := fits == 1
			var turned := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			match mat:
				0: _wood_wall(m, t, look)
				1: _stone_wall(m, t, fits, look, flip)
				2: _iron_wall(m, t, fits, look)
			if flip: m.turn(turned)
	if t in Items.GRID or t == "post": _afar(m, t, mat, fits)
	return m

static func mesh(t: String, mat: int, look: int, fits := 0) -> ArrayMesh:
	return make(t, mat, look, fits).done(Mason.surface("grounded") if t == "foundation" else Mason.surface())
