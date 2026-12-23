class_name Stonework
## The solid parts of one landmark as the servers know them: whether a line runs into its walls or
## shut gates. Same shapes the client builds colliders from, except for round ones, which are let be.
## All positions are relative to the site, so they stay exact however far out it lies.

const GRID := 4.0

var solids := []  # [inverse transform, planes, gate or -1]
var cells := {}   # Vector2i -> indices into solids
var reach := 0.0

func _init(def: Dictionary) -> void:
	for b: Dictionary in def.boxes:
		var t := Transform3D(Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.tilt) * Basis(Vector3.BACK, b.get("roll", 0.0)), b.p)
		match b.get("shape", "box"):
			"box": _add(t, _box(b.s * 0.5), b.s * 0.5, -1)
			"hull":
				var planes: Array[Plane] = [Plane(Vector3.BACK, b.s.z * 0.5), Plane(Vector3.FORWARD, b.s.z * 0.5)]
				var far := Vector3(0, 0, b.s.z * 0.5)
				for i in b.poly.size():
					var p: Vector2 = b.poly[i]
					var q: Vector2 = b.poly[(i + 1) % b.poly.size()]
					far.x = maxf(far.x, absf(p.x)); far.y = maxf(far.y, absf(p.y))
					if p.distance_to(q) > 0.001:
						var n := Vector2(q.y - p.y, p.x - q.x).normalized()
						planes.append(Plane(Vector3(n.x, n.y, 0), n.dot(p)))
				_add(t, planes, far, -1)
	for g: Dictionary in def.gates:
		var h := Vector3(g.get("w", LandmarkGen.DOOR_W), g.get("h", LandmarkGen.DOOR_H), 0.4) * 0.5
		_add(Transform3D(Basis(Vector3.UP, g.yaw), g.p + Vector3(0, h.y, 0)), _box(h), h, g.puz)

static func _box(h: Vector3) -> Array[Plane]:
	return [Plane(Vector3.RIGHT, h.x), Plane(Vector3.LEFT, h.x), Plane(Vector3.UP, h.y), Plane(Vector3.DOWN, h.y), Plane(Vector3.BACK, h.z), Plane(Vector3.FORWARD, h.z)]

func _add(t: Transform3D, planes: Array[Plane], far: Vector3, gate: int) -> void:
	var box := t * AABB(-far, far * 2.0)
	for j in range(floori(box.position.z / GRID), floori(box.end.z / GRID) + 1):
		for i in range(floori(box.position.x / GRID), floori(box.end.x / GRID) + 1):
			cells.get_or_add(Vector2i(i, j), []).append(solids.size())
	reach = maxf(reach, maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z)))
	solids.append([t.affine_inverse(), planes, gate])

## Whether the way from a to b runs into something solid. "puz" says which gates are open. Starting out
## inside a solid doesn't count against it, so nobody can be stuck.
func blocks(a: Vector3, b: Vector3, puz: Array) -> bool:
	if minf(a.x, b.x) > reach or maxf(a.x, b.x) < -reach or minf(a.z, b.z) > reach or maxf(a.z, b.z) < -reach:
		return false
	var seen := {}
	for j in range(floori(minf(a.z, b.z) / GRID), floori(maxf(a.z, b.z) / GRID) + 1):
		for i in range(floori(minf(a.x, b.x) / GRID), floori(maxf(a.x, b.x) / GRID) + 1):
			for k: int in cells.get(Vector2i(i, j), []):
				if seen.has(k):
					continue
				seen[k] = true
				var s: Array = solids[k]
				if s[2] >= 0 and puz[s[2]].done:
					continue
				if _enters(s[0] * a, s[0] * b, s[1]):
					return true
	return false

static func _enters(a: Vector3, b: Vector3, planes: Array[Plane]) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var outside := false
	for p in planes:
		var da := p.normal.dot(a) - p.d + 0.02  # a hair smaller than it looks
		var db := p.normal.dot(b) - p.d + 0.02
		if da > 0.0:
			outside = true
			if db >= 0.0:
				return false
			t0 = maxf(t0, da / (da - db))
		elif db > 0.0:
			t1 = minf(t1, da / (da - db))
		if t0 >= t1:
			return false
	return outside
