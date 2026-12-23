class_name Building
## Building grid rules, shared by the client's preview and the server's verdict.
## A grid piece is {t, gx, gz, e, y}: cell, edge/rotation, and floor level in half metres.
## Walls use canonical edges: e=0 is the cell's low-z side, e=1 its low-x side.

const UP := 6  # one storey in half metres
const WALLS := ["wall", "doorway", "window"]

static func key(t: String, gx: int, gz: int, e: int, y: int) -> String:
	var slot := "w" if t in WALLS else "f" if t in ["foundation", "floor", "roof"] else "s"
	return "%s:%d,%d,%d,%d" % [slot, gx, gz, e if slot == "w" else 0, y]

static func pos(p: Dictionary) -> Array:
	if p.has("x"):
		return [p.x, p.h, p.z]
	var x: float = p.gx * Cfg.CELL + (0.0 if p.t in WALLS and p.e == 1 else Cfg.CELL * 0.5)
	var z: float = p.gz * Cfg.CELL + (0.0 if p.t in WALLS and p.e == 0 else Cfg.CELL * 0.5)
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
