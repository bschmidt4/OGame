class_name Building
## Building grid rules, shared by the client's preview and the server's verdict.
## A grid piece is {t, gx, gz, e, y}: cell, edge/rotation, and floor level in half metres.
## Walls use canonical edges: e=0 is the cell's low-z side, e=1 its low-x side.

const UP := 6  # one storey in half metres
const WALLS := ["wall", "doorway", "window"]
const EDGES := ["wall", "doorway", "window", "door"]  # everything that stands on the side of a cell

static func key(t: String, gx: int, gz: int, e: int, y: int) -> String:
	var slot := "w" if t in WALLS else "f" if t in ["foundation", "floor", "roof"] else "d" if t == "door" else "s"
	return "%s:%d,%d,%d,%d" % [slot, gx, gz, e if t in EDGES else 0, y]

static func pos(p: Dictionary) -> Array:
	if p.has("x"):
		return [p.x, p.h, p.z]
	var x: float = p.gx * Cfg.CELL + (0.0 if p.t in EDGES and p.e == 1 else Cfg.CELL * 0.5)
	var z: float = p.gz * Cfg.CELL + (0.0 if p.t in EDGES and p.e == 0 else Cfg.CELL * 0.5)
	return [x, p.y * 0.5, z]

static func _deck(all: Dictionary, gx: int, gz: int, y: int) -> bool:
	var p: Variant = all.get(key("floor", gx, gz, 0, y))
	return p != null and p.t != "roof"

static func _walled(all: Dictionary, gx: int, gz: int, y: int) -> bool:
	return all.has(key("wall", gx, gz, 0, y)) or all.has(key("wall", gx, gz + 1, 0, y)) \
		or all.has(key("wall", gx, gz, 1, y)) or all.has(key("wall", gx + 1, gz, 1, y))

static func supported(all: Dictionary, p: Dictionary, ground: float) -> bool:
	var gx: int = p.gx
	var gz: int = p.gz
	var y: int = p.y
	match p.t:
		"foundation":
			return y * 0.5 > ground - 0.6 and y * 0.5 < ground + 3.2
		"wall", "doorway", "window":
			var o := Vector2i(gx, gz - 1) if p.e == 0 else Vector2i(gx - 1, gz)
			return _deck(all, gx, gz, y) or _deck(all, o.x, o.y, y) or all.has(key("wall", gx, gz, p.e, y - UP))
		"door":
			var f: Variant = all.get(key("doorway", gx, gz, p.e, y))
			return f != null and f.t == "doorway"
		"floor", "roof":
			if _walled(all, gx, gz, y - UP):
				return true
			for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Variant = all.get(key("floor", gx + v.x, gz + v.y, 0, y))
				if n != null and n.t != "foundation" and _walled(all, gx + v.x, gz + v.y, y - UP):
					return true
			return false
		"stairs":
			return _deck(all, gx, gz, y)
	return false

## Cells touching a region border can't be built on: support is never split across two servers.
static func on_border(gx: int, gz: int) -> bool:
	var n := int(Cfg.REGION / Cfg.CELL)
	var a := posmod(gx, n)
	var b := posmod(gz, n)
	return a == 0 or b == 0 or a == n - 1 or b == n - 1

# ---------------------------------------------------------------- what stands in the way

const DOOR_W := 0.7  # half the opening
const DOOR_H := 2.4

## Whether a panel is solid u metres along from its middle and v metres up.
static func _solid(t: String, u: float, v: float) -> bool:
	match t:
		"doorway": return absf(u) > DOOR_W or v > DOOR_H
		"window": return absf(u) > 0.8 or v < 1.0 or v > 2.2
	return true

static func _panel(all: Dictionary, gx: int, gz: int, e: int, u: float, y: float, skip: String, body: bool) -> bool:
	var top := floori(y * 2.0)
	for n in range(top - 5, top + 1):
		var id := key("wall", gx, gz, e, n)
		var p: Variant = all.get(id)
		if p == null:
			continue
		var v := y - n * 0.5
		if id != skip and _solid(p.t, u, v):
			return true
		if p.t == "doorway" and absf(u) < DOOR_W and v < DOOR_H:
			var did := key("door", gx, gz, e, n)
			var d: Variant = all.get(did)
			# someone stepping through as it shuts is let past
			if d != null and did != skip and not d.get("open", false) and not (body and Time.get_unix_time_from_system() - d.get("turned", 0.0) < 1.5):
				return true
	return false

## Whether anything built crosses the line from a to b. Plain floats, since places can be very far out.
## "body" asks for someone walking instead: only upright pieces count.
static func blocked(all: Dictionary, ax: float, ay: float, az: float, bx: float, by: float, bz: float, skip := "", body := false) -> bool:
	if all.is_empty():
		return false
	var dx := bx - ax
	var dy := by - ay
	var dz := bz - az
	for k in range(ceili(minf(az, bz) / Cfg.CELL), floori(maxf(az, bz) / Cfg.CELL) + 1):
		var t := (k * Cfg.CELL - az) / dz if dz != 0.0 else -1.0
		if t > 0.0 and t < 1.0:
			var x := ax + dx * t
			var gx := floori(x / Cfg.CELL)
			if _panel(all, gx, k, 0, x - (gx + 0.5) * Cfg.CELL, ay + dy * t, skip, body):
				return true
	for k in range(ceili(minf(ax, bx) / Cfg.CELL), floori(maxf(ax, bx) / Cfg.CELL) + 1):
		var t := (k * Cfg.CELL - ax) / dx if dx != 0.0 else -1.0
		if t > 0.0 and t < 1.0:
			var z := az + dz * t
			var gz := floori(z / Cfg.CELL)
			if _panel(all, k, gz, 1, z - (gz + 0.5) * Cfg.CELL, ay + dy * t, skip, body):
				return true
	if body or dy == 0.0:
		return false
	for n in range(ceili(minf(ay, by) * 2.0), floori(maxf(ay, by) * 2.0) + 1):
		var t := (n * 0.5 - ay) / dy
		if t > 0.0 and t < 1.0:
			var id := key("floor", floori((ax + dx * t) / Cfg.CELL), floori((az + dz * t) / Cfg.CELL), 0, n)
			if id != skip and all.has(id):
				return true
	return false

## Whether a floor or a roof lies anywhere above a place.
static func roofed(all: Dictionary, x: float, y: float, z: float, up := 14.0) -> bool:
	if all.is_empty():
		return false
	var gx := floori(x / Cfg.CELL)
	var gz := floori(z / Cfg.CELL)
	for n in range(ceili(y * 2.0), floori((y + up) * 2.0) + 1):
		if all.has(key("floor", gx, gz, 0, n)):  # roofs and foundations share its slot
			return true
	return false

## Points on a piece that a hand or a blast could reach.
static func faces(s: Dictionary) -> Array:
	var c := pos(s)
	if s.has("x"):
		return [[c[0], c[1] + 0.4, c[2]], [c[0], c[1] + 1.0, c[2]]]
	var out := []
	if s.t in EDGES:
		for u: float in ([-0.5, 0.0, 0.5] if s.t == "door" else [-1.6, 0.0, 1.6]):
			for v: float in [0.4, 1.5, 2.3 if s.t == "door" else 2.6]:
				out.append([c[0] + (u if s.e == 0 else 0.0), c[1] + v, c[2] + (u if s.e == 1 else 0.0)])
		return out
	for u: float in [-1.6, 0.0, 1.6]:
		for v: float in [-1.6, 0.0, 1.6]:
			out.append([c[0] + u, c[1] + (0.75 if s.t == "stairs" else 0.05), c[2] + v])
			out.append([c[0] + u, c[1] - 0.3, c[2] + v])
	return out

## Whether a piece can be reached from (x, y, z).
static func reaches(all: Dictionary, x: float, y: float, z: float, id: String) -> bool:
	for f: Array in faces(all[id]):
		if not blocked(all, x, y, z, f[0], f[1], f[2], id):
			return true
	return false

## Whether a raised floor fills this cell at foot height, so that nothing on the ground can enter it.
static func filled(all: Dictionary, x: float, y: float, z: float) -> bool:
	var gx := floori(x / Cfg.CELL)
	var gz := floori(z / Cfg.CELL)
	for n in range(floori(y * 2.0) + 1, floori(y * 2.0) + 8):
		var p: Variant = all.get(key("floor", gx, gz, 0, n))
		if p != null and p.t == "foundation":
			return true
	return false
