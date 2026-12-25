class_name Blockwork
## Real cut blocks over the plain boxes the ruins are made of, with fallen stones below. Only for show: each stands a
## finger's breadth proud of its box, which stays behind as the wall's core and is still all that anybody touches.

const ROW := 0.62    ## as high as the joints drawn on the core (Site._built)

## walls: [[place, size, colour]], each no thicker than one block. Runs on any thread.
# ponytail: the ruins only. The abbey, court and vaults need several times the blocks: lay those in several meshes, and
# whole walls at a time, as real blocks beside drawn ones look patchy.
static func lay(walls: Array, seed_: int) -> ArrayMesh:
	var m := Mason.new(seed_)
	for w: Array in walls:
		var s: Vector3 = w[1]
		m.at = w[0]
		if s.z > s.x:  # its length along x from here on
			m.at = m.at * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
			s = Vector3(s.z, s.y, s.x)
		m.stock(Mason.STONE, 0.028, 1, 0.0, 0.012)
		var n := maxi(roundi(s.y / ROW), 1)
		for i in n:
			var y0 := -s.y * 0.5 + i * ROW
			_row(m, w[2], s, y0, s.y * 0.5 + 0.025 if i == n - 1 else y0 + ROW, i)
		if w[0].origin.y - w[1].y * 0.5 < 0.4: _fallen(m, w[0], w[1], w[2])
	return m.done()

## One row of blocks along x.
static func _row(m: Mason, col: Color, s: Vector3, y0: float, y1: float, i: int) -> void:
	var long := s.x
	var cuts: Array[float] = [-long * 0.5]
	var end := 1.05 if i % 2 else 0.6
	if long > 2.0:
		var n := maxi(roundi((long - end * 2.0) / 1.25), 1)
		cuts.append(-long * 0.5 + end)
		for k in range(1, n): cuts.append(-long * 0.5 + end + (long - end * 2.0) * (k + m.r(-0.18, 0.18)) / n)
		cuts.append(long * 0.5 - end)
	elif long > 0.75: cuts.append(long * (0.14 if i % 2 else -0.14) + m.r(-0.06, 0.06))
	cuts.append(long * 0.5)
	for k in cuts.size() - 1:
		var proud := m.r(0.012, 0.04)
		var a := cuts[k] - (proud if k == 0 else -0.007)
		var b := cuts[k + 1] + (proud if k == cuts.size() - 2 else -0.007)
		m.bar(Transform3D(Basis.IDENTITY, Vector3((a + b) * 0.5, (y0 + y1) * 0.5, 0)), Vector3(b - a, y1 - y0 - 0.014, s.z + proud * 2.0), m.tone(0.13, col))

## What has come off the top, half sunk at the foot. Too low to trip over, as nothing of it is solid.
static func _fallen(m: Mason, t: Transform3D, s: Vector3, col: Color) -> void:
	m.at = Transform3D.IDENTITY
	m.stock(Mason.ROUGH, 0.05, 1, 0.0, 0.05)
	for i in mini(int((s.x + s.z) * m.r(0.0, 1.1)), 8):
		var sg := 1.0 if m.r() < 0.5 else -1.0
		var out := m.r(0.1, 0.75)
		var p := Vector3(m.r(-0.5, 0.5) * s.x, -s.y * 0.5, sg * (s.z * 0.5 + out)) if m.r() < s.x / (s.x + s.z) else Vector3(sg * (s.x * 0.5 + out), -s.y * 0.5, m.r(-0.5, 0.5) * s.z)
		var big := m.r(0.10, 0.32)
		m.bar(Transform3D(Basis.from_euler(Vector3(m.r(-0.4, 0.4), m.r(0.0, TAU), m.r(-0.4, 0.4))), t * p + Vector3(0, big * 0.15, 0)), Vector3(big * m.r(1.0, 1.7), big * 0.8, big), m.tone(0.15, col))
