class_name Pieces
## How player-built pieces look: laid plank by plank, block by block and plate by plate, out of the same
## outlines the servers judge by. Colliders stay simple boxes (Meshes.struct_boxes).

const OAK := Color(0.60, 0.42, 0.26)
const BEAM := Color(0.42, 0.28, 0.17)
const ROCK := Color(0.63, 0.61, 0.56)
const MORTAR := Color(0.36, 0.34, 0.31)
const STEEL := Color(0.37, 0.41, 0.46)
const DARK := Color(0.22, 0.24, 0.27)
const SLATE := Color(0.33, 0.41, 0.50)
const THATCH := Color(0.55, 0.42, 0.25)
const LOOKS := 3  # variants, so a long wall doesn't repeat

static var _n := 0

static func _r(lo := 0.0, hi := 1.0) -> float:  # the same row of numbers for the same piece, every time
	_n += 1
	return lerpf(lo, hi, fposmod(sin(_n * 12.9898) * 43758.5453, 1.0))

static func _tone(c: Color, k := 0.12) -> Color:
	var v := _r(-k, k)
	return Color(c.r * (1.0 + v + _r(-0.03, 0.03)), c.g * (1.0 + v), c.b * (1.0 + v * 0.8))

static func _quad(st: SurfaceTool, t: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (t.basis * (b - a).cross(c - a)).normalized()
	for v: Vector3 in [a, c, b, a, d, c]:
		st.set_color(col); st.set_normal(n); st.add_vertex(t * v)

## A block with worn edges, facing +z and, if asked, -z too.
static func slab(st: SurfaceTool, t: Transform3D, s: Vector3, bevel: float, col: Color, both := true) -> void:
	var h := s * 0.5
	var e := minf(bevel, minf(h.x, h.y) * 0.6)
	var o := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	var i := [Vector2(-h.x + e, -h.y + e), Vector2(h.x - e, -h.y + e), Vector2(h.x - e, h.y - e), Vector2(-h.x + e, h.y - e)]
	for f: float in ([1.0, -1.0] if both else [1.0]):
		var tf := t if f > 0.0 else t * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		var z := h.z
		var zo := h.z - e
		_quad(st, tf, Vector3(i[0].x, i[0].y, z), Vector3(i[1].x, i[1].y, z), Vector3(i[2].x, i[2].y, z), Vector3(i[3].x, i[3].y, z), col)
		for k in 4:
			var m := (k + 1) % 4
			_quad(st, tf, Vector3(o[k].x, o[k].y, zo), Vector3(o[m].x, o[m].y, zo), Vector3(i[m].x, i[m].y, z), Vector3(i[k].x, i[k].y, z), col.lightened(0.05) if k == 2 else col.darkened(0.06))
	var back := -h.z + e if both else -h.z
	for k in 4:
		var m := (k + 1) % 4
		_quad(st, t, Vector3(o[k].x, o[k].y, back), Vector3(o[m].x, o[m].y, back), Vector3(o[m].x, o[m].y, h.z - e), Vector3(o[k].x, o[k].y, h.z - e), col.darkened(0.04))

static func _at(x: float, y: float, z: float, tilt := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, tilt), Vector3(x, y, z))

static func _beam(st: SurfaceTool, c: Vector3, s: Vector3, col := BEAM) -> void:
	slab(st, Transform3D(Basis.IDENTITY, c), s, 0.025, _tone(col, 0.08))

static func _rivet(st: SurfaceTool, t: Transform3D, x: float, y: float, z: float) -> void:
	for f: float in [1.0, -1.0]:
		slab(st, t * _at(x, y, z * f), Vector3(0.07, 0.07, 0.05), 0.022, STEEL.lightened(0.16))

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

static func _upright(st: SurfaceTool, t: String, mat: int) -> void:
	var cuts := [-1.8, 1.8]
	for h: Array in _holes(t): cuts.append_array([h[0], h[1]])
	cuts.sort()
	if mat == 1:
		_beamless_stone(st, t)
	else:
		for c in cuts.size() - 1:
			var x: float = cuts[c]
			var n := maxi(1, roundi((cuts[c + 1] - x) / (0.30 if mat == 0 else 0.95)))
			var w: float = (cuts[c + 1] - x) / n
			for i in n:
				if mat == 0:
					for s: Array in _spans(t, x, x + w, 0.02, 2.98):
						var top: float = s[1]
						slab(st, _at(x + w * 0.5, (s[0] + top) * 0.5, _r(-0.012, 0.012)), Vector3(w - 0.012, top - s[0], _r(0.10, 0.14)), 0.018, _tone(OAK))
				else:
					for row in 3:
						for s: Array in _spans(t, x, x + w, 0.12 + row * 0.92, 0.12 + (row + 1) * 0.92):
							var b := _at(x + w * 0.5, (s[0] + s[1]) * 0.5, 0)
							slab(st, b, Vector3(w - 0.02, s[1] - s[0] - 0.02, 0.17), 0.022, _tone(STEEL, 0.09))
							var rx := w * 0.5 - 0.10
							var ry: float = (s[1] - s[0]) * 0.5 - 0.10
							if ry > 0.02:
								for q: Vector2 in [Vector2(-rx, -ry), Vector2(rx, -ry), Vector2(rx, ry), Vector2(-rx, ry)]:
									_rivet(st, b, q.x, q.y, 0.085)
				x += w
	var post := BEAM if mat == 0 else DARK
	if mat != 1:
		for s: float in [-1.0, 1.0]:
			_beam(st, Vector3(1.88 * s, 1.5, 0), Vector3(0.24, 3.0, 0.30), post)
		_beam(st, Vector3(0, 2.90, 0), Vector3(3.6, 0.2, 0.28), post)
		if t != "doorway":
			_beam(st, Vector3(0, 0.10, 0), Vector3(3.6, 0.2, 0.26), post)
		else:
			for s: float in [-1.0, 1.0]:
				_beam(st, Vector3(1.24 * s, 0.10, 0), Vector3(1.06, 0.2, 0.26), post)
	if mat == 0 and t == "wall":  # braces, as a carpenter would
		for f: float in [-1.0, 1.0]:
			slab(st, Transform3D(Basis(Vector3.BACK, 0.66 * f), Vector3(0, 1.5, 0.095 * f)), Vector3(4.05, 0.17, 0.06), 0.015, _tone(BEAM, 0.06))
	for h: Array in _holes(t):  # frames
		var c := BEAM if mat == 0 else DARK if mat == 2 else BEAM.lightened(0.06)
		var y0: float = h[2]
		var y1: float = h[3]
		for s: float in [-1.0, 1.0]:
			_beam(st, Vector3((h[1] + 0.05) * s, (y0 + y1) * 0.5, 0), Vector3(0.14, y1 - y0, 0.36), c)
		_beam(st, Vector3(0, y1 + 0.06, 0), Vector3(h[1] * 2.0 + 0.44, 0.16, 0.40), c)
		if t == "window":
			_beam(st, Vector3(0, y0 - 0.05, 0), Vector3(2.0, 0.12, 0.46), c)
			if mat == 2:
				for k in 5:
					Meshes.rod(st, Vector3(-0.56 + k * 0.28, y0, 0), Vector3(-0.56 + k * 0.28, y1, 0), 0.028, 0.028, DARK, 6)
			else:
				_beam(st, Vector3(0, (y0 + y1) * 0.5, 0), Vector3(0.07, y1 - y0, 0.07), c)

static func _beamless_stone(st: SurfaceTool, t: String) -> void:
	for s: Array in ([[-2.0, 2.0, 0.0, 3.0]] if t == "wall" else [[-2.0, _holes(t)[0][0], 0.0, 3.0], [_holes(t)[0][1], 2.0, 0.0, 3.0], [_holes(t)[0][0], _holes(t)[0][1], _holes(t)[0][3], 3.0]] + ([[-0.8, 0.8, 0.0, 1.0]] if t == "window" else [])):
		slab(st, _at((s[0] + s[1]) * 0.5, (s[2] + s[3]) * 0.5, 0), Vector3(s[1] - s[0], s[3] - s[2], 0.22), 0.0, MORTAR)
	for row in 6:
		var x := -2.0
		var step := 0
		while x < 1.98:
			var w := _r(0.55, 1.05) * (0.55 if step == 0 and row % 2 else 1.0)
			step += 1
			var e := minf(x + w, 2.0)
			if 2.0 - e < 0.3: e = 2.0
			for h: Array in _holes(t):  # courses stop at an opening
				var y0 := row * 0.5
				if y0 + 0.5 > h[2] + 0.05 and y0 < h[3] - 0.05:
					if x < h[0] and e > h[0]: e = h[0]
					elif x >= h[0] - 0.01 and x < h[1] - 0.01: e = h[1]
			for s: Array in _spans(t, x, e, row * 0.5, row * 0.5 + 0.5):
				slab(st, _at((x + e) * 0.5, (s[0] + s[1]) * 0.5, 0), Vector3(e - x - 0.03, s[1] - s[0] - 0.03, _r(0.31, 0.38)), 0.045, _tone(ROCK, 0.11))
			x = e

static func _deck(st: SurfaceTool, mat: int, y: float, thick: float) -> void:
	var flat := Basis(Vector3.RIGHT, -PI / 2)
	if mat == 0:
		for i in 12:
			slab(st, Transform3D(flat, Vector3(-1.833 + i / 3.0, y - thick * 0.5, 0)), Vector3(0.325, 4.0, thick + _r(-0.012, 0.012)), 0.014, _tone(OAK.lightened(0.04)))
		return
	var n := 4 if mat == 1 else 2
	var w := 4.0 / n
	for i in n:
		for j in n:
			var b := Transform3D(flat, Vector3(-2.0 + (i + 0.5) * w, y - thick * 0.5, -2.0 + (j + 0.5) * w))
			slab(st, b, Vector3(w - 0.025, w - 0.025, thick + (_r(-0.012, 0.012) if mat == 1 else 0.0)), 0.03, _tone(ROCK if mat == 1 else STEEL, 0.09))
			if mat == 2:
				for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					_rivet(st, b, q.x * 0.85, q.y * 0.85, thick * 0.5)

static func _foundation(st: SurfaceTool, mat: int) -> void:
	_deck(st, mat, 0.0, 0.2)
	for side in 4:
		var turn := Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3.ZERO)
		_quad(st, turn, Vector3(-1.9, -3.4, 1.84), Vector3(1.9, -3.4, 1.84), Vector3(1.9, -0.1, 1.84), Vector3(-1.9, -0.1, 1.84), MORTAR if mat != 0 else BEAM.darkened(0.35))
		slab(st, turn * _at(1.86, -1.75, 1.86), Vector3(0.28, 3.3, 0.28), 0.03, _tone([BEAM, ROCK.darkened(0.05), DARK][mat], 0.06))
		for row in 7:
			var y := -0.44 - row * 0.45
			if mat == 0:
				slab(st, turn * _at(0, y, 1.88), Vector3(3.5, 0.41, 0.12 + _r(0, 0.03)), 0.025, _tone(OAK.darkened(0.14)), false)
				continue
			var x := -1.74
			while x < 1.72:
				var e := minf(x + (_r(0.55, 1.05) if mat == 1 else 1.16), 1.74)
				if 1.74 - e < 0.3: e = 1.74
				slab(st, turn * _at((x + e) * 0.5, y, 1.88), Vector3(e - x - 0.03, 0.42, _r(0.14, 0.2) if mat == 1 else 0.14), 0.045 if mat == 1 else 0.022, _tone(ROCK if mat == 1 else STEEL, 0.1), false)
				x = e

static func _stairs(st: SurfaceTool, mat: int) -> void:
	for i in 8:
		var y := (i + 1) * 0.375
		var z := -1.75 + i * 0.5
		if mat == 1:
			slab(st, Transform3D(Basis.IDENTITY, Vector3(0, y - 0.1875, z)), Vector3(2.4, 0.37, 0.52), 0.035, _tone(ROCK, 0.08))
		else:
			slab(st, Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, y - 0.05, z - 0.02)), Vector3(2.3, 0.56, 0.10), 0.018, _tone(OAK if mat == 0 else STEEL, 0.1))
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.RIGHT, -atan2(3.0, 4.0)), Vector3(1.12 * s, 1.42, 0))
		slab(st, t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), Vector3(4.9, 0.36, 0.12), 0.02, _tone([BEAM, ROCK.darkened(0.12), DARK][mat], 0.05))

static func _roof(st: SurfaceTool, mat: int) -> void:
	for s: float in [-1.0, 1.0]:
		var lie := Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.62), Vector3(0, 0.75, 1.0))
		slab(st, lie * _at(0, 0, -0.05), Vector3(4.1, 2.68, 0.08), 0.0, BEAM.darkened(0.1))
		for row in 7:
			var y := -1.18 + row * 0.37
			var n := 4 if mat == 2 else 11
			var w := 4.3 / n
			for i in n + (row % 2 if mat != 2 else 0):
				var x := -2.15 + (i + 0.5) * w - (w * 0.5 if row % 2 and mat != 2 else 0.0)
				var cut := clampf(x + w * 0.5, -2.15, 2.15) - clampf(x - w * 0.5, -2.15, 2.15)
				x = (clampf(x + w * 0.5, -2.15, 2.15) + clampf(x - w * 0.5, -2.15, 2.15)) * 0.5
				slab(st, lie * Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(x, y - (_r(0, 0.05) if mat == 0 else 0.0), 0.035)), Vector3(cut - 0.015, 0.46, 0.05), 0.012, _tone([THATCH, SLATE, STEEL][mat], 0.15 if mat != 2 else 0.07), false)
		for x: float in [-1.7, 0.0, 1.7]:
			slab(st, lie * _at(x, 0, -0.14), Vector3(0.14, 2.6, 0.14), 0.02, _tone(BEAM, 0.06))
	for s: float in [-1.0, 1.0]:  # boards close the gable
		for i in 12:
			var z := -1.833 + i / 3.0
			var h := 1.42 * (1.0 - absf(z) / 2.0) + 0.02
			slab(st, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(1.9 * s, h * 0.5, z)), Vector3(0.32, h, 0.08), 0.012, _tone(OAK if mat == 0 else BEAM.lightened(0.04) if mat == 1 else STEEL.darkened(0.1)))
	_beam(st, Vector3(0, 1.60, 0), Vector3(4.4, 0.16, 0.30), [BEAM, SLATE.darkened(0.2), DARK][mat])

static func _door(st: SurfaceTool, mat: int) -> void:
	for i in 5:
		slab(st, _at(-0.528 + i * 0.264, 1.19, 0), Vector3(0.256, 2.34, 0.09 + _r(0, 0.012)), 0.014, _tone(OAK.darkened(0.08) if mat == 0 else BEAM.darkened(0.1)))
	var rows := [0.35, 2.0] if mat == 0 else [0.25, 0.8, 1.35, 1.9, 2.2]
	for y: float in rows:
		slab(st, _at(0, y, 0), Vector3(1.28, 0.13 if mat == 0 else 0.22, 0.14), 0.012, _tone(DARK.lightened(0.05) if mat == 0 else STEEL, 0.05))
		for k in 4:
			_rivet(st, Transform3D.IDENTITY, -0.5 + k * 0.333, y, 0.07)
	for f: float in [-1.0, 1.0]:  # a ring to pull
		slab(st, _at(0.46, 1.1, 0.07 * f), Vector3(0.16, 0.24, 0.05), 0.012, DARK)
		for k in 8:
			var a := TAU * k / 8
			var b := TAU * (k + 1) / 8
			Meshes.rod(st, Vector3(0.46 + sin(a) * 0.075, 1.03 + cos(a) * 0.075, 0.11 * f), Vector3(0.46 + sin(b) * 0.075, 1.03 + cos(b) * 0.075, 0.11 * f), 0.014, 0.014, STEEL.lightened(0.15), 5)

static func _keg(st: SurfaceTool) -> void:
	var fat := [0.27, 0.315, 0.335, 0.335, 0.315, 0.27]
	for i in 5:
		Meshes.rod(st, Vector3(0, i * 0.16, 0), Vector3(0, (i + 1) * 0.16, 0), fat[i], fat[i + 1], OAK.darkened(0.05 + 0.05 * (i % 2)), 14, i in [0, 4])
	for y: float in [0.10, 0.26, 0.54, 0.70]:
		var r := lerpf(0.345, 0.30, absf(y - 0.4) / 0.4) + 0.006
		Meshes.rod(st, Vector3(0, y - 0.03, 0), Vector3(0, y + 0.03, 0), r, r, DARK, 14)
	Meshes.rod(st, Vector3(0.10, 0.78, 0), Vector3(0.12, 0.95, 0.02), 0.014, 0.012, Color(0.75, 0.66, 0.45), 5)
	Meshes.rod(st, Vector3(0.12, 0.95, 0.02), Vector3(0.20, 1.03, 0.05), 0.012, 0.010, Color(0.75, 0.66, 0.45), 5)

static func has(t: String) -> bool:
	return t in Items.GRID or t == "keg"

static func mesh(t: String, mat: int, look: int) -> ArrayMesh:
	_n = look * 977 + mat * 311 + t.length() * 37
	var st := Meshes.begin()
	match t:
		"foundation": _foundation(st, mat)
		"floor":
			_deck(st, mat, 0.0, 0.16)
			for x: float in [-1.0, 1.0]: _beam(st, Vector3(x, -0.22, 0), Vector3(0.18, 0.14, 4), DARK if mat == 2 else BEAM)
		"stairs": _stairs(st, mat)
		"roof": _roof(st, mat)
		"door": _door(st, mat)
		"keg": _keg(st)
		_: _upright(st, t, mat)
	return Meshes.finish(st, Meshes.toon("built%d" % mat, {"paint_amount": 0.42, "paint_scale": 0.22, "paint_stretch": Vector3(2.2, 0.5, 2.2) if mat == 0 else Vector3.ONE, "local_space": true, "rim": 0.45 if mat == 2 else 0.2, "weather": [0.18, 0.4, 0.35][mat]}))
