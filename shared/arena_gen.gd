class_name ArenaGen
## The two places where great foes wait. Each has one way in, through the mist at the south, an ember to
## wake beside just outside it, and a coffer that only opens once its keeper has fallen.

const FLOOR := 0.25  ## the court is paved this high

static func _seg(d: Dictionary, a: Vector3, b: Vector3, w: float, t: float, mat: String, climb := false) -> void:
	# a beam from a to b: boxes are turned about the vertical first and then tipped
	var v := b - a
	var flat := Vector2(v.x, v.z).length()
	LandmarkGen._box(d, (a + b) * 0.5, Vector3(w, t, v.length() * 1.03), mat, atan2(v.x, v.z), climb, -atan2(v.y, flat))

## The Drowned Court: a broken ring of arcades about a paved sun, and behind the empty throne the great
## gilded ring it was all built to hold.
static func court(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var L := LandmarkGen
	d["boss"] = "warden"
	d["mist"] = {"p": Vector3(0, FLOOR, 24.6), "w": 4.6, "h": 7.0}
	# paving: rings of stone, and a sun let into it
	L._round(d, "column", Vector3(0, -0.75, 0), Vector3(51.0, 0.95, 51.0), "stone", 36, 0.0, true)
	for q: Array in [[44.0, 0.96, "ashlar"], [35.0, 0.970, "stone"], [34.0, 0.980, "dark"], [20.0, 0.990, "gold"], [19.0, 1.0, "ashlar"], [8.0, 1.008, "gold"], [7.2, 1.016, "dark"], [2.4, 1.024, "gold"]]:
		L._round(d, "column", Vector3(0, -0.75, 0), Vector3(q[0], q[1], q[0]), q[2], 36, 0.0, true)
	for i in 16:  # its rays, long and short
		var a := TAU * i / 16.0
		var long := i % 2 == 0
		var r0 := 4.2
		var r1 := 9.4 if long else 7.0
		L._hull(d, Vector3(sin(a) * r0, 0.245, cos(a) * r0), [Vector2(-0.42 if long else -0.26, 0.0), Vector2(0.42 if long else 0.26, 0.0), Vector2(0.0, r1 - r0)], 0.03, "gold", 0.0)
		var h: Dictionary = d.boxes[-1]
		h.yaw = a
		h.tilt = PI / 2
	# the arcade: whole behind the throne, falling away towards the gate
	var bays := 22
	var rad := 25.6
	var step := TAU / bays
	var w := 2.0 * rad * tan(step * 0.5)
	for i in bays:
		var a := step * i
		var p := Vector3(sin(a), 0, cos(a)) * rad
		var back := 0.5 - 0.5 * cos(a)  # 0 at the gate, 1 behind the throne
		if i == 0: continue
		var tall := back + rng.randf_range(-0.30, 0.16)
		L._box(d, p + Vector3(0, 1.9, 0), Vector3(w * 1.02, 4.2, 1.6), "ashlar", a, true)
		L._box(d, p + Vector3(0, 4.15, 0), Vector3(w * 1.05, 0.45, 2.1), "stone", a, true)
		if tall > 0.18:
			L._arch(d, p + Vector3(0, 4.35, 0), a, w, 6.6, 1.3, 3.6, 5.6, "ashlar")
			L._box(d, p + Vector3(0, 11.15, 0), Vector3(w * 1.05, 0.5, 2.0), "stone", a, true)
		if tall > 0.55:
			L._arch(d, p + Vector3(0, 11.4, 0), a, w, 5.0, 1.1, 2.6, 4.0, "ashlar")
			L._box(d, p + Vector3(0, 16.6, 0), Vector3(w * 1.05, 0.5, 1.8), "stone", a, true)
			for s: float in [-1.0, 1.0]:
				if rng.randf() < 0.75: L._box(d, p + Basis(Vector3.UP, a) * Vector3(s * w * 0.27, 17.4, 0), Vector3(1.5, 1.2, 0.8), "ashlar", a, true)
		elif tall < 0.18 or rng.randf() < 0.6:  # what came down
			for k in rng.randi_range(2, 4):
				var o := Basis(Vector3.UP, a) * Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(2.0, 5.2))
				L._box(d, p + o + Vector3(0, 0.45, 0), Vector3(rng.randf_range(0.9, 2.0), rng.randf_range(0.8, 1.7), rng.randf_range(0.9, 1.6)), "ashlar", rng.randf() * TAU, true, rng.randf_range(-0.5, 0.5))
	for i in bays:  # piers between the bays, with a lamp on some
		var a := step * (i + 0.5)
		var b := Basis(Vector3.UP, a)
		var p := b * Vector3(0, 0, rad / cos(step * 0.5))
		var back := 0.5 - 0.5 * cos(a)
		var gate := i == 0 or i == bays - 1
		var h := 13.0 if gate else lerpf(6.0, 18.5, clampf(back * 1.15 + rng.randf_range(-0.15, 0.1), 0.0, 1.0))
		L._box(d, p + Vector3(0, h * 0.5 - 0.3, 0), Vector3(1.7, h, 2.8), "stone", a, true)
		L._box(d, p + Vector3(0, 0.6, 0), Vector3(2.3, 1.9, 3.5), "dark", a, true)
		L._box(d, p + Vector3(0, h - 0.2, 0), Vector3(2.2, 0.6, 3.3), "gold" if gate or i % 3 == 0 else "stone", a, true)
		if h > 12.0: L._round(d, "spire", p + Vector3(0, h + 0.1, 0), Vector3(1.9, 4.2, 1.9), "slate", 4, a + PI / 4)
		if i % 4 == 2:
			var q := b * Vector3(0, 0, rad - 2.6)
			L._round(d, "column", q, Vector3(0.9, 1.7, 0.9), "bronze", 8)
			L._round(d, "spire", q + Vector3(0, 1.7, 0), Vector3(0.7, 0.9, 0.7), "ember", 6)
			d.lights.append(q + Vector3(0, 2.6, 0))
	# the gatehouse
	L._arch(d, Vector3(0, 0, 25.6), 0.0, w * 1.0, 10.6, 2.6, 4.6, 7.2, "ashlar")
	L._hull(d, Vector3(0, 10.6, 25.6), [Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(0, 4.0)], 2.2, "ashlar")
	L._box(d, Vector3(0, 10.5, 25.6), Vector3(w * 1.06, 0.5, 3.4), "gold", 0.0, true)
	for i in 3:  # steps up to it
		L._box(d, Vector3(0, -0.25 + i * 0.12, 30.2 - i * 0.9), Vector3(8.0 - i * 0.6, 0.5, 2.4), "stone", 0.0, true)
	# the throne on its dais, and the drowned sun behind it
	for i in 4:
		L._box(d, Vector3(0, 0.45 + i * 0.35, -21.6 - i * 0.5), Vector3(10.0 - i * 1.3, 0.5, 5.6 - i * 1.0), "stone" if i % 2 else "dark", 0.0, true)
	L._box(d, Vector3(0, 3.1, -23.0), Vector3(3.2, 3.0, 1.8), "ashlar", 0.0, true)
	L._box(d, Vector3(0, 5.4, -23.7), Vector3(3.2, 6.6, 0.7), "ashlar", 0.0, true)
	L._hull(d, Vector3(0, 8.7, -23.7), [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, 2.6)], 0.7, "gold")
	for s: float in [-1.0, 1.0]:
		L._box(d, Vector3(s * 1.5, 3.6, -22.8), Vector3(0.7, 3.2, 2.2), "stone", 0.0, true)
	var c := Vector3(0, 21.5, -26.6)
	var n := 28
	for i in n:
		var a := TAU * i / n
		var a2 := TAU * (i + 1) / n
		if i in [4, 5, 11]: continue  # the bite the sea took out of it
		for q: Array in [[10.4, 1.5, 1.5, "gold"], [8.9, 0.5, 0.9, "ember"], [12.1, 0.55, 0.9, "bronze"]]:
			if q[3] == "ember" and i % 5 == 0: continue
			var u: Vector3 = Vector3(sin(a), cos(a), 0) * q[0]
			var v: Vector3 = Vector3(sin(a2), cos(a2), 0) * q[0]
			var m := (u + v) * 0.5
			L._box(d, c + m, Vector3(u.distance_to(v) * 1.04, q[1], q[2]), q[3], 0.0, false)
			d.boxes[-1]["roll"] = -(a + a2) * 0.5
		if i % 2 == 0:  # flames of the corona
			L._hull(d, c + Vector3(sin(a), cos(a), 0) * 12.3, [Vector2(-0.8, 0), Vector2(0.8, 0), Vector2(0, 4.6 if i % 4 == 0 else 2.9)], 0.6, "gold", 0.0, false)
			d.boxes[-1]["roll"] = -a
	for s: float in [-1.0, 1.0]:  # what holds it up
		L._box(d, Vector3(s * 9.6, 9.0, -27.6), Vector3(3.0, 19.0, 3.4), "ashlar", 0.0, true)
		L._box(d, Vector3(s * 9.6, 18.7, -27.6), Vector3(3.8, 0.8, 4.2), "gold", 0.0, true)
		_seg(d, Vector3(s * 9.6, 18.0, -27.2), Vector3(s * 7.6, 25.0, -26.8), 1.5, 1.6, "stone")
	# blades of those who came before, standing where they fell
	for i in 9:
		var a := rng.randf_range(0.5, TAU - 0.5)
		var p := Vector3(sin(a), 0, cos(a)) * rng.randf_range(18.6, 22.0)
		var len_ := rng.randf_range(2.4, 5.2)
		var yaw := rng.randf() * TAU
		var tip := rng.randf_range(-0.28, 0.28)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tip)
		L._box(d, p + b * Vector3(0, len_ * 0.42, 0), Vector3(0.34, len_, 0.10), "metal", yaw, false, tip)
		L._box(d, p + b * Vector3(0, len_ * 0.92, 0), Vector3(1.1, 0.20, 0.22), "bronze", yaw, false, tip)
		L._box(d, p + b * Vector3(0, len_ * 1.05, 0), Vector3(0.13, len_ * 0.24, 0.13), "wood", yaw, false, tip)
	L._elem(d, "chest", Vector3(0, 2.0, -20.9), -1, 0, 0, {"loot": "court", "clear": true})
	L._elem(d, "ember", Vector3(-4.6, 0, 32.2), -1, 0, 0)
	d.mobs.append({"kind": "warden", "p": Vector3(0, FLOOR, -9.0), "leash": 0.0})

## The Rimefang's hollow: the bones of something far larger, and drifts against its ribs.
static func lair(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var L := LandmarkGen
	d["boss"] = "rimefang"
	d["mist"] = {"p": Vector3(0, 0, 22.6), "w": 6.4, "h": 7.4}
	# the spine, sagging from the hips over the hollow to the skull
	var spine := func(t: float) -> Vector3:  # 0 at the tail, 1 at the neck
		return Vector3(sin(t * 5.0) * 1.6, 8.0 + sin(t * PI) * 8.5 + t * 1.5, lerpf(20.0, -20.0, t))
	var n := 19
	for i in n:
		var t := (i + 0.5) / n
		var p: Vector3 = spine.call(t)
		var q: Vector3 = spine.call(t + 0.02)
		var yaw := atan2(q.x - p.x, q.z - p.z)
		var up := -atan2(q.y - p.y, Vector2(q.x - p.x, q.z - p.z).length())
		var s := lerpf(1.0, 1.75, sin(t * PI))
		L._box(d, p, Vector3(1.25 * s, 1.15 * s, 1.55), "bone", yaw, true, up)
		L._hull(d, p + Vector3(0, 0.5 * s, 0), [Vector2(-0.75, 0), Vector2(0.75, 0), Vector2(0.95, 2.4 * s), Vector2(0.45, 2.7 * s)], 0.38, "bone", yaw + PI / 2, true)
		for sd: float in [-1.0, 1.0]:
			L._box(d, p + Basis(Vector3.UP, yaw) * Vector3(sd * 1.1 * s, 0.1, 0), Vector3(1.3 * s, 0.42, 0.6), "bone", yaw, true)
			d.boxes[-1]["roll"] = sd * 0.35
	# ribs: each a curve from the spine out and down into the ground
	for i in 8:
		var t := 0.13 + i * 0.105
		var top: Vector3 = spine.call(t)
		for s: float in [-1.0, 1.0]:
			var broken := rng.randf() < 0.22 and i > 0
			var yaw := (0.0 if s > 0 else PI) + rng.randf_range(-0.10, 0.10)
			var reach := 14.0 + sin(t * PI) * 5.0 + rng.randf_range(-0.8, 0.8)
			var pts: Array[Vector2] = []
			var wide: Array[float] = []
			var k := 9
			for j in k + 1:
				var u := float(j) / k
				var a := u * 1.92  # over the top, out, and curling back in at the foot
				pts.append(Vector2(sin(minf(a, 2.2)) * reach + 0.6 * (1.0 - u), top.y - 0.2 - (1.0 - cos(a)) / (1.0 - cos(1.92)) * (top.y + 1.4)))
				wide.append(lerpf(0.95, 0.42, u * u))
			for j in k:
				if broken and j in [5, 6]: continue
				var a := pts[j]
				var b := pts[j + 1]
				var na := (pts[mini(j + 1, k)] - pts[maxi(j - 1, 0)]).normalized().orthogonal() * wide[j]
				var nb := (pts[mini(j + 2, k)] - pts[j]).normalized().orthogonal() * wide[j + 1]
				var poly := [a - na, b - nb, b + nb, a + na]
				if (poly[1] - poly[0]).cross(poly[2] - poly[0]) < 0.0: poly.reverse()
				L._hull(d, Vector3(top.x, 0, top.z), poly, lerpf(1.15, 0.7, float(j) / k), "bone", yaw, true)
	# the skull, jaws on the ground
	var sk := Vector3(0.4, 0, -23.6)
	L._round(d, "stone", sk + Vector3(0, 3.6, -1.0), Vector3(4.2, 5.6, 4.6), "bone", 11, 0.0)
	L._round(d, "stone", sk + Vector3(0, 2.6, 4.2), Vector3(2.7, 3.6, 5.0), "bone", 12, 0.0)
	for s: float in [-1.0, 1.0]:
		L._round(d, "stone", sk + Vector3(s * 1.95, 5.8, 2.6), Vector3(1.0, 1.5, 0.9), "dark", 21, 0.0, false)  # empty eyes
		L._round(d, "stone", sk + Vector3(s * 2.9, 3.4, 1.0), Vector3(1.3, 1.9, 2.4), "bone", 14, 0.0)
		_seg(d, sk + Vector3(s * 2.4, 0.5, 0.2), sk + Vector3(s * 1.4, 0.9, 7.8), 0.9, 1.1, "bone", true)
		for j in 6:
			var z := 3.4 + j * 0.95
			L._round(d, "spire", sk + Vector3(s * lerpf(2.1, 1.3, j / 5.0), 0.9, z), Vector3(0.5, 1.7 if j % 5 else 2.9, 0.5), "bone", 6)
		var h := sk + Vector3(s * 2.6, 7.2, -2.2)  # horns
		var g := 1.5
		for j in 6:
			var to := h + Vector3(s * (1.9 - j * 0.22), 0.5 + j * 0.62, 0.5 + j * 0.32)
			_seg(d, h, to, g, g, "bone", true)
			h = to
			g *= 0.78
	# rocks lean between the ribs, so there is one clear way in
	for i in 26:
		var a := TAU * i / 26.0
		if absf(wrapf(a, -PI, PI)) < 0.34 or absf(wrapf(a - PI, -PI, PI)) < 0.26: continue
		var r := rng.randf_range(23.5, 26.0)
		var s := rng.randf_range(2.6, 4.4)
		L._round(d, "stone", Vector3(sin(a) * r, -1.2, cos(a) * r), Vector3(s, s * rng.randf_range(1.2, 2.1), s * 0.9), "rock", rng.randi() % 1000, rng.randf() * TAU)
	# tusks cross over the way in
	for s: float in [-1.0, 1.0]:
		var p := Vector3(s * 5.0, -0.8, 22.9)
		var g := 1.5
		for j in 7:
			var a := j * 0.27
			var q := p + Vector3(s * (0.75 * cos(a * 1.6) - 1.05 * sin(a)), 1.75, 0.0) * (1.0 - j * 0.035)
			_seg(d, p, q + Vector3(0, 0, 0.001), g, g, "bone", true)
			p = q
			g *= 0.86
		L._round(d, "stone", Vector3(s * 6.2, -0.9, 22.7), Vector3(2.6, 3.4, 2.6), "rock", rng.randi() % 1000)
	# ice where its breath has settled, and what is left of its meals
	for i in 14:
		var a := rng.randf_range(0.45, TAU - 0.45)
		var p := Vector3(sin(a), 0, cos(a)) * rng.randf_range(18.5, 21.8)
		for j in 3:
			L._round(d, "spire", p + Vector3(rng.randf_range(-0.9, 0.9), -0.2, rng.randf_range(-0.9, 0.9)), Vector3(0.8, rng.randf_range(1.0, 3.2), 0.8), "ice", 5, rng.randf() * TAU, false)
			d.boxes[-1].tilt = rng.randf_range(-0.35, 0.35)
	for i in 12:
		var a := rng.randf() * TAU
		var p := Vector3(sin(a), 0, cos(a)) * rng.randf_range(9.0, 21.0)
		_seg(d, p + Vector3(0, 0.08, 0), p + Vector3(rng.randf_range(-0.9, 0.9), 0.14, rng.randf_range(-0.9, 0.9)), 0.14, 0.14, "bone")
	for q: Vector3 in [Vector3(-9, 1.6, 17), Vector3(9, 1.6, 17), Vector3(-14, 1.6, -9), Vector3(14, 1.6, -9)]:
		d.lights.append(q)
		L._round(d, "spire", q + Vector3(0, -1.9, 0), Vector3(0.9, 2.6, 0.9), "glow", 5, 0.0, false)
	L._elem(d, "chest", Vector3(0.4, 0, -13.6), -1, 0, 0, {"loot": "lair", "clear": true})
	L._elem(d, "ember", Vector3(-3.4, 0, 28.6), -1, 0, 0)
	d.mobs.append({"kind": "rimefang", "p": Vector3(0, 0, -7.0), "leash": 0.0})
