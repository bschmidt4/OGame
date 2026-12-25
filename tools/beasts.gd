class_name Beasts
## Shapes and markings of the creatures, for tools/bake.gd. Each kind gives a list of parts
## {field, tris, kind, paint, soft} and its eyes {at, r, look, iris}.
## Part kinds: 1 fur (1.25 spotted), 2 bare hide, 3 horn and hoof, 5 cloth and leather, 6 stone, 7 light.

const F := Sculpt.Field
const B := preload("res://client/beast_rig.gd")
const KINDS: Array[String] = ["deer", "wolf", "boar", "skeleton", "soldier", "giant", "cyclops", "mirejaw", "warden", "rimefang"]
const BOXES := {
	"deer": AABB(Vector3(-0.50, -0.03, -0.80), Vector3(1.00, 2.45, 1.90)), "wolf": AABB(Vector3(-0.30, -0.03, -1.05), Vector3(0.60, 1.30, 2.00)),
	"boar": AABB(Vector3(-0.36, -0.03, -0.85), Vector3(0.72, 1.35, 1.95)),
	"skeleton": AABB(Vector3(-0.75, -0.03, -0.30), Vector3(1.50, 1.90, 1.40)), "soldier": AABB(Vector3(-0.95, -0.03, -0.45), Vector3(1.80, 2.15, 1.60)),
	"giant": AABB(Vector3(-0.95, -0.03, -0.45), Vector3(1.90, 2.00, 1.75)), "cyclops": AABB(Vector3(-0.95, -0.03, -0.45), Vector3(1.90, 1.95, 1.75)),
	"mirejaw": AABB(Vector3(-0.56, -0.03, -2.05), Vector3(1.12, 0.78, 3.60)),
	"warden": AABB(Vector3(-0.95, -1.00, -0.62), Vector3(1.90, 3.75, 1.10)), "rimefang": AABB(Vector3(-0.50, -0.03, -1.25), Vector3(1.00, 1.95, 2.25)),
}
const STEP := {"deer": 0.0070, "wolf": 0.0060, "boar": 0.0066, "skeleton": 0.0040, "soldier": 0.0052, "giant": 0.0058, "cyclops": 0.0058, "mirejaw": 0.0095, "warden": 0.0082, "rimefang": 0.0062}

static func parts(kind: String) -> Dictionary:
	match kind:
		"deer": return _deer()
		"wolf": return _wolf()
		"rimefang": return _rimefang()
		"warden": return _warden()
		"boar": return _boar()
		"mirejaw": return _mirejaw()
		"skeleton": return _skeleton()
		"soldier": return _soldier()
	return _giant(kind)

static func part(f: Sculpt.Field, tris: int, kind: float, paint: Variant, soft := 0.022) -> Dictionary:
	return {"f": f, "tris": tris, "kind": kind, "paint": paint, "soft": soft}

## Muscle down the legs. Radii are given at the joints, top to bottom.
static func _legs(f: Sculpt.Field, kind: String, front: Array, hind: Array, k := 0.03) -> void:
	var d: Dictionary = B.FOUR[kind]
	for s: float in [1.0, -1.0]:
		var side := B.L if s > 0 else B.R
		var m := Vector3(s, 1, 1)
		for i in 4:
			f.cone(side + i, d.front[i] * m, d.front[i + 1] * m, front[i], front[i + 1], k if i < 2 else 0.014)
		f.cone(side + B.FHOOF, d.front[4] * m, (d.front[4] + Vector3(0, -0.035, 0.016)) * m, front[4], front[4] * 0.95, 0.012)
		f.ell(side + B.FCAN, (d.front[3] + Vector3(0, 0, 0.004)) * m, Vector3.ONE * front[3] * 1.22, 0.02)
		f.ell(side + B.FHOOF, d.front[4] * m, Vector3.ONE * front[4] * 1.28, 0.015)
		for i in 3:
			f.cone(side + B.THIGH + i, d.hind[i] * m, d.hind[i + 1] * m, hind[i], hind[i + 1], k if i < 1 else 0.016)
		f.cone(side + B.HHOOF, d.hind[3] * m, (d.hind[3] + Vector3(0, -0.035, 0.018)) * m, hind[3], hind[3] * 0.95, 0.012)
		f.ell(side + B.HCAN, (d.hind[2] + Vector3(0, 0.006, -0.010)) * m, Vector3(0.9, 1.3, 1.25) * hind[2] * 1.05, 0.02)
		f.ell(side + B.HHOOF, d.hind[3] * m, Vector3.ONE * hind[3] * 1.28, 0.015)

static func _hooves(kind: String, r: float) -> Sculpt.Field:
	var f := F.new()
	var d: Dictionary = B.FOUR[kind]
	for s: float in [1.0, -1.0]:
		var side := B.L if s > 0 else B.R
		for q: Array in [[side + B.FHOOF, d.front[4]], [side + B.HHOOF, d.hind[3]]]:
			for t: float in [-1.0, 1.0]:  # cloven
				var p: Vector3 = q[1] * Vector3(s, 1, 1) + Vector3(t * r * 0.48, 0, 0)
				f.cone(q[0], Vector3(p.x, p.y - 0.034, p.z + 0.010), Vector3(p.x + t * r * 0.12, r * 0.55, p.z + 0.052), r * 0.62, r * 0.60, 0.004)
	f.clip = func(p: Vector3) -> float: return -p.y
	return f

static func _paws(f: Sculpt.Field, kind: String, r: float) -> void:
	var d: Dictionary = B.FOUR[kind]
	for s: float in [1.0, -1.0]:
		var side := B.L if s > 0 else B.R
		for q: Array in [[side + B.FHOOF, d.front[4]], [side + B.HHOOF, d.hind[3]]]:
			var p: Vector3 = q[1] * Vector3(s, 1, 1)
			f.ell(q[0], Vector3(p.x, r * 0.82, p.z + 0.030), Vector3(r * 1.05, r * 0.85, r * 1.35), 0.02)
			for t in 4:
				var x := (t - 1.5) * r * 0.52
				f.ell(q[0], Vector3(p.x + x, r * 0.55, p.z + 0.030 + r * (1.20 - absf(t - 1.5) * 0.22)), Vector3(r * 0.30, r * 0.52, r * 0.52), 0.006)

static func _n(p: Vector3, f := 9.0) -> float:  # soft patches
	return sin(p.x * f * 1.3 + p.y * f) * sin(p.z * f * 1.1 + p.y * f * 0.7 + 1.0) * 0.5 + sin(p.z * f * 2.3 + p.x * f * 1.7) * 0.25

static func _deer() -> Dictionary:
	var f := F.new()
	f.ell(B.HIPS, Vector3(0, 1.055, -0.42), Vector3(0.150, 0.165, 0.205), 0.05)
	f.ell(B.SPINE, Vector3(0, 1.015, -0.13), Vector3(0.168, 0.190, 0.30), 0.08)
	f.ell(B.CHEST, Vector3(0, 0.970, 0.20), Vector3(0.172, 0.225, 0.28), 0.08)
	f.ell(B.CHEST, Vector3(0, 0.945, 0.42), Vector3(0.095, 0.125, 0.085), 0.06)
	f.cone(B.CHEST, Vector3(0, 1.150, 0.27), Vector3(0, 1.125, 0.02), 0.048, 0.040, 0.06)
	f.cone(B.NECK, Vector3(0, 1.075, 0.38), Vector3(0, 1.33, 0.59), 0.148, 0.106, 0.08)
	f.cone(B.NECK2, Vector3(0, 1.33, 0.59), Vector3(0, 1.585, 0.70), 0.106, 0.070, 0.05)
	f.cone(B.NECK, Vector3(0, 1.00, 0.47), Vector3(0, 1.28, 0.655), 0.085, 0.060, 0.06)  # throat
	for i in 14:  # ruff
		var t := i / 13.0
		var x := sin(i * 2.4) * 0.075
		f.cone(B.NECK2 if t < 0.4 else B.NECK, Vector3(x, 1.40 - t * 0.32, 0.665 - t * 0.17), Vector3(x * 1.35, 1.29 - t * 0.33, 0.705 - t * 0.17), 0.040, 0.005, 0.018)
	_legs(f, "deer", [0.080, 0.080, 0.054, 0.0255, 0.0200], [0.130, 0.090, 0.0320, 0.0215])
	f.ell(B.HEAD, Vector3(0, 1.655, 0.765), Vector3(0.064, 0.066, 0.092), 0.03)
	f.cone(B.HEAD, Vector3(0, 1.655, 0.80), Vector3(0, 1.598, 0.965), 0.053, 0.031, 0.03)
	f.ell(B.HEAD, Vector3(0, 1.593, 0.978), Vector3(0.031, 0.027, 0.026), 0.012)
	f.cone(B.JAW, Vector3(0, 1.610, 0.79), Vector3(0, 1.572, 0.950), 0.035, 0.0185, 0.014)
	for s: float in [1.0, -1.0]:
		f.ell(B.HEAD, Vector3(0.050 * s, 1.672, 0.800), Vector3(0.020, 0.012, 0.034), 0.02)  # brow over the eye
		f.ell(B.HEAD, Vector3(0.040 * s, 1.625, 0.795), Vector3(0.026, 0.034, 0.045), 0.03)  # cheek
		f.ell(B.HEAD, Vector3(0.0660 * s, 1.655, 0.812), Vector3(0.012, 0.013, 0.016), 0.012, true)
		f.ell(B.HEAD, Vector3(0.0165 * s, 1.601, 1.000), Vector3(0.007, 0.006, 0.010), 0.005, true)  # nostril
		var turn := Basis.from_euler(Vector3(-0.25, 0.30 * s, -1.02 * s))
		var c := Vector3(0.122 * s, 1.735, 0.700)
		f.ell((B.L if s > 0 else B.R) + B.EAR, c, Vector3(0.036, 0.092, 0.020), 0.018, false, turn)
		f.ell((B.L if s > 0 else B.R) + B.EAR, c + turn * Vector3(0, 0.008, 0.020), Vector3(0.022, 0.072, 0.016), 0.010, true, turn)
	f.cone(B.TAIL1, Vector3(0, 1.120, -0.585), Vector3(0, 1.055, -0.655), 0.034, 0.040, 0.025)
	f.cone(B.TAIL2, Vector3(0, 1.055, -0.655), Vector3(0, 0.965, -0.680), 0.040, 0.012, 0.02)
	var coat := func(p: Vector3, _n_: Vector3) -> Color:
		var c := Color(0.50, 0.335, 0.215).lerp(Color(0.33, 0.215, 0.145), smoothstep(1.02, 1.26, p.y) * smoothstep(0.60, 0.15, p.z))
		c = c.lerp(Color(0.88, 0.78, 0.62), smoothstep(0.92, 0.80, p.y) * smoothstep(0.70, 0.80, p.y) * smoothstep(0.42, 0.24, absf(p.z + 0.04)))  # belly
		c = c.lerp(Color(0.90, 0.82, 0.68), smoothstep(-0.555, -0.605, p.z) * smoothstep(0.80, 0.92, p.y))  # rump
		c = c.lerp(Color(0.74, 0.64, 0.50), 0.8 * smoothstep(0.0, 0.06, p.z - 0.62 - (p.y - 1.24) * 0.42) * smoothstep(1.10, 1.2, p.y) * smoothstep(1.60, 1.52, p.y))  # throat
		c = c.lerp(Color(0.27, 0.185, 0.13), smoothstep(0.50, 0.25, p.y) * 0.75)  # stockings
		c = c.lerp(Color(0.86, 0.76, 0.62), smoothstep(1.592, 1.578, p.y) * smoothstep(0.76, 0.80, p.z))  # chin
		c = c.lerp(Color(0.10, 0.07, 0.06), smoothstep(0.972, 0.984, p.z) * smoothstep(1.5, 1.55, p.y))  # nose
		c = c.lerp(Color(0.86, 0.72, 0.60), smoothstep(0.018, 0.0, absf((Vector3(absf(p.x), p.y, p.z) - Vector3(0.122, 1.742, 0.716)).length() - 0.02) ) * 0.5 * smoothstep(1.66, 1.70, p.y))
		return c
	var a := F.new()  # antlers
	for s: float in [1.0, -1.0]:
		var pts := [Vector3(0.034, 1.700, 0.735), Vector3(0.075, 1.80, 0.670), Vector3(0.165, 1.93, 0.610), Vector3(0.235, 2.09, 0.620), Vector3(0.232, 2.25, 0.700)]
		var rs := [0.021, 0.0165, 0.0150, 0.0120, 0.0045]
		for i in 4: a.cone(B.HEAD, pts[i] * Vector3(s, 1, 1), pts[i + 1] * Vector3(s, 1, 1), rs[i], rs[i + 1], 0.012)
		for t: Array in [[Vector3(0.060, 1.765, 0.690), Vector3(0.095, 1.855, 0.830)], [Vector3(0.150, 1.905, 0.618), Vector3(0.215, 1.985, 0.745)], [Vector3(0.228, 2.070, 0.616), Vector3(0.300, 2.205, 0.590)], [Vector3(0.205, 2.02, 0.612), Vector3(0.262, 2.10, 0.500)]]:
			a.cone(B.HEAD, t[0] * Vector3(s, 1, 1), t[1] * Vector3(s, 1, 1), 0.0125, 0.0035, 0.012)
	var bone := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.42, 0.31, 0.22).lerp(Color(0.88, 0.80, 0.66), smoothstep(1.74, 2.10, p.y))
	return {"parts": [part(f, 13000, 1.25, coat), part(a, 2200, 3, bone, 0.004), part(_hooves("deer", 0.026), 900, 3, Color(0.13, 0.10, 0.09), 0.006)],
		"eyes": [{"at": Vector3(0.0560, 1.6555, 0.8100), "r": 0.0170, "look": Vector3(0.90, 0.05, 0.42), "iris": Color(0.13, 0.07, 0.045)}]}

static func _wolf() -> Dictionary:
	var f := F.new()
	f.ell(B.HIPS, Vector3(0, 0.720, -0.36), Vector3(0.122, 0.135, 0.175), 0.06)
	f.ell(B.SPINE, Vector3(0, 0.715, -0.10), Vector3(0.128, 0.138, 0.26), 0.08)
	f.ell(B.CHEST, Vector3(0, 0.665, 0.18), Vector3(0.142, 0.190, 0.225), 0.07)
	f.ell(B.CHEST, Vector3(0, 0.625, 0.335), Vector3(0.080, 0.115, 0.075), 0.05)
	f.cone(B.NECK, Vector3(0, 0.755, 0.27), Vector3(0, 0.90, 0.46), 0.135, 0.110, 0.05)
	f.cone(B.NECK2, Vector3(0, 0.90, 0.46), Vector3(0, 0.970, 0.565), 0.108, 0.082, 0.04)
	_legs(f, "wolf", [0.080, 0.078, 0.052, 0.0320, 0.0285], [0.112, 0.084, 0.0350, 0.0290])
	_paws(f, "wolf", 0.034)
	f.ell(B.HEAD, Vector3(0, 0.985, 0.605), Vector3(0.076, 0.070, 0.082), 0.03)
	f.cone(B.HEAD, Vector3(0, 0.970, 0.65), Vector3(0, 0.947, 0.810), 0.047, 0.027, 0.022)
	f.ell(B.HEAD, Vector3(0, 0.954, 0.832), Vector3(0.019, 0.016, 0.017), 0.006)
	f.cone(B.JAW, Vector3(0, 0.930, 0.65), Vector3(0, 0.913, 0.790), 0.034, 0.0165, 0.008)
	# ruff, cheeks, chest and tail in heavy locks
	var lock := func(bone: int, a: Vector3, b: Vector3, r: float) -> void: f.cone(bone, a, b, r, r * 0.12, 0.012)
	for s: float in [1.0, -1.0]:
		f.ell(B.HEAD, Vector3(0.040 * s, 1.002, 0.665), Vector3(0.024, 0.012, 0.030), 0.015)
		f.ell(B.HEAD, Vector3(0.0505 * s, 0.984, 0.684), Vector3(0.012, 0.011, 0.014), 0.010, true)
		f.ell(B.HEAD, Vector3(0.0090 * s, 0.953, 0.848), Vector3(0.004, 0.004, 0.007), 0.003, true)
		var e := (B.L if s > 0 else B.R) + B.EAR
		f.cone(e, Vector3(0.050 * s, 1.025, 0.570), Vector3(0.074 * s, 1.150, 0.555), 0.034, 0.005, 0.014, false, Vector3.BACK, 1.8)
		f.cone(e, Vector3(0.054 * s, 1.040, 0.600), Vector3(0.073 * s, 1.120, 0.582), 0.017, 0.003, 0.006, true)
		for i in 5:
			var t := i / 4.0
			lock.call(B.NECK2, Vector3(0.070 * s, 0.985 - t * 0.09, 0.565 - t * 0.02), Vector3((0.135 - t * 0.02) * s, 0.950 - t * 0.13, 0.500 - t * 0.02), 0.036)
			lock.call(B.NECK, Vector3((0.095 - t * 0.03) * s, 0.90 - t * 0.15, 0.40 + t * 0.03), Vector3((0.150 - t * 0.05) * s, 0.83 - t * 0.20, 0.315 + t * 0.04), 0.044)
			lock.call(B.HIPS, Vector3(0.085 * s, 0.68 - t * 0.08, -0.42 + t * 0.02), Vector3(0.105 * s, 0.60 - t * 0.10, -0.52 + t * 0.03), 0.034)
		for i in 3: lock.call((B.L if s > 0 else B.R) + B.UPPER, Vector3(0.090 * s, 0.50 - i * 0.03, 0.205), Vector3(0.090 * s, 0.43 - i * 0.05, 0.140), 0.022)
	for i in 6:
		var t := i / 5.0
		lock.call(B.CHEST, Vector3(0.035 * (i % 3 - 1), 0.70 - t * 0.12, 0.375 - t * 0.02), Vector3(0.045 * (i % 3 - 1), 0.58 - t * 0.14, 0.415 - t * 0.06), 0.040)
		lock.call(B.NECK if i < 3 else B.CHEST, Vector3(0, 0.955 - t * 0.115, 0.47 - t * 0.42), Vector3(0, 0.995 - t * 0.115, 0.37 - t * 0.44), 0.046)
		lock.call(B.SPINE, Vector3(0.05 * (i % 3 - 1), 0.615, 0.02 - t * 0.24), Vector3(0.05 * (i % 3 - 1), 0.560, -0.06 - t * 0.25), 0.034)
	f.cone(B.TAIL1, Vector3(0, 0.785, -0.480), Vector3(0, 0.655, -0.670), 0.040, 0.066, 0.03)
	f.cone(B.TAIL2, Vector3(0, 0.655, -0.670), Vector3(0, 0.480, -0.860), 0.066, 0.008, 0.03)
	for i in 8:
		var a := i * TAU / 8
		f.cone(B.TAIL2, Vector3(cos(a) * 0.035, 0.66 + sin(a) * 0.03, -0.665), Vector3(cos(a) * 0.055, 0.545 + sin(a) * 0.045, -0.80 + sin(a) * 0.03), 0.032, 0.004, 0.012)
	var coat := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.33, 0.33, 0.355).lerp(Color(0.145, 0.145, 0.17), smoothstep(0.74, 0.86, p.y + n.y * 0.03 + _n(p) * 0.03) * smoothstep(0.62, 0.45, p.z))
		c = c.lerp(Color(0.56, 0.535, 0.50), smoothstep(0.66, 0.50, p.y - n.y * 0.03 + _n(p, 14.0) * 0.02))
		c = c.lerp(Color(0.84, 0.81, 0.75), smoothstep(0.945, 0.925, p.y) * smoothstep(0.50, 0.60, p.z))  # jaw and cheeks
		c = c.lerp(Color(0.80, 0.77, 0.71), smoothstep(0.018, 0.006, (Vector3(absf(p.x), p.y, p.z) - Vector3(0.032, 1.014, 0.672)).length()))
		c = c.lerp(Color(0.19, 0.19, 0.23), smoothstep(1.04, 1.13, p.y) + smoothstep(0.018, 0.004, absf(p.x)) * smoothstep(0.68, 0.76, p.z) * smoothstep(0.955, 0.965, p.y) * 0.7)
		c = c.lerp(Color(0.16, 0.17, 0.20), smoothstep(-0.76, -0.84, p.z))
		return c.lerp(Color(0.05, 0.045, 0.05), smoothstep(0.822, 0.830, p.z))
	var teeth := F.new()
	for s: float in [1.0, -1.0]:
		teeth.cone(B.HEAD, Vector3(0.0170 * s, 0.932, 0.797), Vector3(0.0175 * s, 0.908, 0.802), 0.0052, 0.0010, 0.002)
		teeth.cone(B.JAW, Vector3(0.0125 * s, 0.915, 0.785), Vector3(0.0140 * s, 0.936, 0.790), 0.0046, 0.0010, 0.002)
		for i in 4:
			teeth.cone(B.HEAD, Vector3((0.021 + i * 0.003) * s, 0.932, 0.772 - i * 0.022), Vector3((0.021 + i * 0.003) * s, 0.918, 0.772 - i * 0.022), 0.0048, 0.001, 0.002)
	return {"parts": [part(f, 14000, 1, coat), part(teeth, 500, 3, Color(0.93, 0.89, 0.80), 0.003)],
		"eyes": [{"at": Vector3(0.0425, 0.9855, 0.6760), "r": 0.0130, "look": Vector3(0.62, 0.05, 0.78), "iris": Color(0.90, 0.60, 0.12)}]}

## Long, low and armoured: a flat skull that is mostly jaw, a deep tail, and a row of blades down the back.
static func _mirejaw() -> Dictionary:
	var f := F.new()
	f.ell(B.HIPS, Vector3(0, 0.345, -0.50), Vector3(0.215, 0.150, 0.30), 0.06)
	f.ell(B.SPINE, Vector3(0, 0.335, -0.10), Vector3(0.265, 0.165, 0.40), 0.08)
	f.ell(B.CHEST, Vector3(0, 0.335, 0.32), Vector3(0.230, 0.155, 0.30), 0.08)
	f.cone(B.NECK, Vector3(0, 0.345, 0.50), Vector3(0, 0.360, 0.74), 0.165, 0.130, 0.06)
	f.ell(B.NECK, Vector3(0, 0.255, 0.64), Vector3(0.120, 0.075, 0.16), 0.05)  # pouch under the throat
	f.cone(B.TAIL1, Vector3(0, 0.335, -0.70), Vector3(0, 0.265, -1.28), 0.170, 0.095, 0.05)
	f.cone(B.TAIL2, Vector3(0, 0.265, -1.28), Vector3(0, 0.215, -1.95), 0.095, 0.018, 0.04)
	_legs(f, "mirejaw", [0.085, 0.080, 0.060, 0.042, 0.036], [0.110, 0.080, 0.045, 0.038], 0.035)
	for s: float in [1.0, -1.0]:
		var side := B.L if s > 0 else B.R
		for q: Array in [[side + B.FHOOF, Vector3(0.345, 0.045, 0.40)], [side + B.HHOOF, Vector3(0.345, 0.045, -0.48)]]:
			for t in 4:  # long splayed toes
				var a := (t - 1.2) * 0.42
				var p: Vector3 = q[1] * Vector3(s, 1, 1)
				f.cone(q[0], p + Vector3(0, -0.012, 0.01), p + Vector3(sin(a) * 0.13 * s, -0.026, cos(a) * 0.13), 0.026, 0.013, 0.016)
	# skull: broad behind the eyes, narrowing to a blunt, swollen nose
	f.ell(B.HEAD, Vector3(0, 0.385, 0.86), Vector3(0.150, 0.078, 0.150), 0.05)
	f.cone(B.HEAD, Vector3(0, 0.378, 0.94), Vector3(0, 0.350, 1.36), 0.098, 0.062, 0.035, false, Vector3.UP, 1.75)
	f.ell(B.HEAD, Vector3(0, 0.362, 1.375), Vector3(0.078, 0.046, 0.065), 0.025)
	f.cone(B.JAW, Vector3(0, 0.300, 0.84), Vector3(0, 0.288, 1.35), 0.110, 0.052, 0.012, false, Vector3.UP, 2.4)
	for s: float in [1.0, -1.0]:
		f.ell(B.JAW, Vector3(0.105 * s, 0.310, 0.84), Vector3(0.045, 0.055, 0.090), 0.02)
		f.ell(B.HEAD, Vector3(0.082 * s, 0.452, 0.905), Vector3(0.036, 0.040, 0.052), 0.022)  # eyes ride high, above the water
		f.ell(B.HEAD, Vector3(0.108 * s, 0.456, 0.922), Vector3(0.016, 0.017, 0.022), 0.010, true)
		f.ell(B.HEAD, Vector3(0.030 * s, 0.404, 1.395), Vector3(0.018, 0.014, 0.020), 0.012)
		f.ell(B.HEAD, Vector3(0.032 * s, 0.415, 1.402), Vector3(0.007, 0.007, 0.010), 0.005, true)
		for i in 5:  # lips that never quite meet
			f.ell(B.HEAD, Vector3((0.098 - i * 0.006) * s, 0.342, 0.98 + i * 0.085), Vector3(0.022, 0.018, 0.034), 0.016)
	f.clip = func(p: Vector3) -> float: return -p.y
	var skin := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.185, 0.235, 0.130).lerp(Color(0.105, 0.140, 0.095), smoothstep(-0.1, 0.5, _n(p, 11.0) + 0.3))
		c = c.lerp(Color(0.30, 0.36, 0.15), smoothstep(0.15, 0.55, _n(p, 23.0)) * 0.6)
		var band := smoothstep(0.55, 0.95, sin(p.z * 15.0 + absf(p.x) * 7.0)) * smoothstep(0.02, 0.10, absf(p.x) + (0.40 - p.y) * 0.3)
		c = c.lerp(Color(0.34, 0.15, 0.24), band * 0.75)  # colours that say leave it alone
		c = c.lerp(Color(0.66, 0.60, 0.38), smoothstep(-0.15, -0.75, n.y) * smoothstep(0.34, 0.22, p.y))  # belly
		c = c.lerp(Color(0.74, 0.46, 0.20), smoothstep(-0.1, -0.7, n.y) * smoothstep(0.50, 0.56, p.z) * smoothstep(0.90, 0.78, p.z))  # pouch
		return c.lerp(Color(0.10, 0.09, 0.09), smoothstep(0.020, 0.008, (Vector3(absf(p.x), p.y, p.z) - Vector3(0.032, 0.415, 1.402)).length()))
	var a := F.new()  # scutes
	for i in 25:
		var z := 0.62 - i * 0.098
		var bone: int = B.NECK if z > 0.48 else B.CHEST if z > 0.12 else B.SPINE if z > -0.32 else B.HIPS if z > -0.74 else B.TAIL1 if z > -1.26 else B.TAIL2
		var top := lerpf(0.485, 0.505, smoothstep(0.6, 0.0, z)) if z > -0.32 else lerpf(0.495, 0.245, smoothstep(-0.32, -1.85, z) * 0.98)
		var big := sin(PI * clampf((i + 2.0) / 27.0, 0.0, 1.0))
		for s: float in ([1.0, -1.0] if z > -1.26 else [0.0]):
			var x := s * lerpf(0.050, 0.030, smoothstep(-0.3, -1.2, z))
			a.cone(bone, Vector3(x, top - 0.035, z), Vector3(x * 1.15, top + 0.025 + 0.050 * big, z - 0.045), 0.032 + 0.012 * big, 0.004, 0.006, false, Vector3.RIGHT, 0.45)
			if s != 0.0 and i % 2 == 0 and z > -0.8:
				a.cone(bone, Vector3(s * 0.135, top - 0.050, z), Vector3(s * 0.155, top + 0.002, z - 0.040), 0.030, 0.005, 0.006)
	var horn := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.14, 0.15, 0.10).lerp(Color(0.52, 0.46, 0.30), smoothstep(0.46, 0.56, p.y + maxf(-p.z - 0.7, 0.0) * 0.2))
	var teeth := F.new()
	for s: float in [1.0, -1.0]:
		for i in 9:
			var u := i / 8.0
			var x := lerpf(0.104, 0.056, u) * s
			var z := lerpf(0.97, 1.395, u)
			var l := 0.034 + (0.022 if i in [6, 8, 2] else 0.0)
			teeth.cone(B.HEAD, Vector3(x, 0.338, z), Vector3(x * 1.05, 0.338 - l, z + 0.004), 0.0100, 0.0015, 0.003)
			if i % 2 == 1: teeth.cone(B.JAW, Vector3(x * 0.98, 0.300, z - 0.02), Vector3(x * 1.08, 0.352, z - 0.02), 0.0095, 0.0015, 0.003)
	return {"parts": [part(f, 14000, 2, skin), part(a, 3600, 3, horn, 0.006), part(teeth, 1000, 3, Color(0.90, 0.85, 0.68), 0.004)],
		"eyes": [{"at": Vector3(0.0985, 0.4570, 0.9200), "r": 0.0200, "look": Vector3(0.80, 0.25, 0.55), "iris": Color(1.0, 0.62, 0.10)}]}

static func _boar() -> Dictionary:
	var f := F.new()
	f.ell(B.HIPS, Vector3(0, 0.625, -0.40), Vector3(0.175, 0.190, 0.215), 0.06)
	f.ell(B.SPINE, Vector3(0, 0.625, -0.10), Vector3(0.200, 0.215, 0.30), 0.07)
	f.ell(B.CHEST, Vector3(0, 0.655, 0.18), Vector3(0.210, 0.250, 0.27), 0.07)
	f.ell(B.CHEST, Vector3(0, 0.860, 0.16), Vector3(0.090, 0.090, 0.24), 0.09)  # hump
	f.cone(B.NECK, Vector3(0, 0.705, 0.32), Vector3(0, 0.690, 0.52), 0.205, 0.155, 0.06)
	_legs(f, "boar", [0.115, 0.105, 0.068, 0.0385, 0.0300], [0.150, 0.110, 0.0440, 0.0310], 0.04)
	f.ell(B.HEAD, Vector3(0, 0.690, 0.63), Vector3(0.118, 0.115, 0.130), 0.05)
	f.cone(B.HEAD, Vector3(0, 0.660, 0.69), Vector3(0, 0.560, 0.930), 0.086, 0.050, 0.04)
	f.cone(B.HEAD, Vector3(0, 0.555, 0.925), Vector3(0, 0.548, 0.952), 0.057, 0.060, 0.010)  # snout disc
	f.cone(B.JAW, Vector3(0, 0.575, 0.68), Vector3(0, 0.510, 0.880), 0.064, 0.030, 0.012)
	for s: float in [1.0, -1.0]:
		f.ell(B.HEAD, Vector3(0.066 * s, 0.735, 0.715), Vector3(0.036, 0.020, 0.045), 0.03)
		f.ell(B.HEAD, Vector3(0.0920 * s, 0.700, 0.735), Vector3(0.014, 0.013, 0.017), 0.012, true)
		f.ell(B.HEAD, Vector3(0.0200 * s, 0.550, 0.985), Vector3(0.0105, 0.014, 0.022), 0.006, true)
		f.ell(B.HEAD, Vector3(0.052 * s, 0.575, 0.850), Vector3(0.026, 0.024, 0.045), 0.02)  # lip over the tusk
		var turn := Basis.from_euler(Vector3(0.45, 0.35 * s, -0.55 * s))
		var c := Vector3(0.128 * s, 0.835, 0.565)
		f.ell((B.L if s > 0 else B.R) + B.EAR, c, Vector3(0.044, 0.088, 0.017), 0.018, false, turn)
		f.ell((B.L if s > 0 else B.R) + B.EAR, c + turn * Vector3(0, -0.006, 0.019), Vector3(0.028, 0.064, 0.014), 0.008, true, turn)
	f.cone(B.TAIL1, Vector3(0, 0.730, -0.600), Vector3(0, 0.625, -0.665), 0.018, 0.012, 0.012)
	f.cone(B.TAIL2, Vector3(0, 0.625, -0.665), Vector3(0, 0.505, -0.665), 0.012, 0.020, 0.010)
	for i in 5:  # shaggy underside
		for s: float in [1.0, -1.0]:
			f.cone(B.SPINE if i > 1 else B.CHEST, Vector3(0.09 * s, 0.47, 0.22 - i * 0.12), Vector3(0.10 * s, 0.385, 0.15 - i * 0.12), 0.050, 0.006, 0.02)
			f.cone(B.NECK, Vector3((0.13 - i * 0.022) * s, 0.64 - i * 0.035, 0.52), Vector3((0.165 - i * 0.026) * s, 0.56 - i * 0.045, 0.45), 0.048, 0.006, 0.018)
	var swirl := func(p: Vector3) -> float:  # pale whorl on the flank, a mark of this world
		var q := Vector2(p.z + 0.30, p.y - 0.66)
		var r := q.length()
		if r > 0.150: return 0.0
		var arm_ := fposmod(q.angle() / TAU + r * 9.5, 1.0)
		return smoothstep(0.30, 0.22, absf(arm_ - 0.5)) * smoothstep(0.150, 0.130, r) * smoothstep(0.10, 0.14, absf(p.x))
	var coat := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.245, 0.175, 0.135).lerp(Color(0.115, 0.088, 0.080), smoothstep(0.70, 0.90, p.y + _n(p) * 0.04))
		c = c.lerp(Color(0.36, 0.27, 0.20), smoothstep(0.56, 0.44, p.y - n.y * 0.04) * 0.8)
		c = c.lerp(Color(0.10, 0.07, 0.065), smoothstep(0.32, 0.18, p.y))
		c = c.lerp(Color(0.74, 0.56, 0.36), swirl.call(p) * 0.85)
		c = c.lerp(Color(0.46, 0.31, 0.22), smoothstep(0.76, 0.86, p.z) * 0.7)
		return c.lerp(Color(0.60, 0.36, 0.31), smoothstep(0.934, 0.946, p.z))
	var mane := F.new()
	for i in 27:
		var u := i / 26.0
		var y := lerpf(0.800, 0.775, u) + 0.145 * exp(-pow((u - 0.42) / 0.26, 2.0))
		var z := lerpf(0.66, -0.52, u)
		var tall := lerpf(0.11, 0.05, u) + 0.055 * exp(-pow((u - 0.35) / 0.25, 2.0))
		var bone := B.HEAD if z > 0.58 else B.NECK if z > 0.40 else B.CHEST if z > 0.02 else B.SPINE if z > -0.28 else B.HIPS
		for s: float in [-1.0, 0.0, 1.0]:
			var odd := sin(i * 12.9 + s * 7.0)
			mane.cone(bone, Vector3(0.030 * s, y - 0.035, z), Vector3(0.052 * s + odd * 0.016, y + tall * (0.86 + odd * 0.24) * (1.0 if s == 0.0 else 0.70), z - 0.10 - odd * 0.035), 0.030, 0.0025, 0.022)
	var bristle := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.085, 0.055, 0.055).lerp(Color(0.36, 0.20, 0.13), smoothstep(0.92, 1.10, p.y) * 0.8)
	var tusk := F.new()
	for s: float in [1.0, -1.0]:
		tusk.cone(B.JAW, Vector3(0.050 * s, 0.530, 0.850), Vector3(0.094 * s, 0.560, 0.895), 0.0165, 0.0140, 0.01)
		tusk.cone(B.JAW, Vector3(0.094 * s, 0.560, 0.895), Vector3(0.106 * s, 0.655, 0.905), 0.0140, 0.0030, 0.01)
		tusk.cone(B.HEAD, Vector3(0.062 * s, 0.575, 0.810), Vector3(0.092 * s, 0.600, 0.830), 0.0125, 0.0030, 0.01)
	return {"parts": [part(f, 12500, 1, coat, 0.028), part(mane, 2600, 1, bristle, 0.02), part(tusk, 500, 3, Color(0.92, 0.86, 0.72), 0.004), part(_hooves("boar", 0.034), 900, 3, Color(0.11, 0.085, 0.08), 0.006)],
		"eyes": [{"at": Vector3(0.0800, 0.7010, 0.7270), "r": 0.0145, "look": Vector3(0.78, 0.05, 0.62), "iris": Color(0.42, 0.14, 0.05)}]}

## Where each of a person's bones goes in this kind, stretched by `girth` {bone: Vector3 across, along, deep}, given for
## the left side; `curl` closes the hands. For making a person's meshes over: see _refit in tools/bake.gd.
static func fit(kind: String, girth: Dictionary, curl: float) -> Array[Transform3D]:
	var old := Rig.rest(0)
	var new := B.rest(kind)
	var d: Dictionary = B.TWO[kind]
	var out: Array[Transform3D] = []
	out.resize(Rig.COUNT)
	var along := {Rig.SPINE: (d.chest.y - d.spine.y) / 0.14, Rig.CHEST: (d.neck.y - d.chest.y) / 0.275, Rig.L + Rig.UARM: d.ua / Rig.UARM_LEN, Rig.L + Rig.FARM: d.fa / Rig.FARM_LEN, Rig.L + Rig.THIGH: d.th / Rig.THIGH_LEN, Rig.L + Rig.SHIN: d.sh / Rig.SHIN_LEN}
	for b in 27:
		var side := 0 if b < Rig.L else Rig.L if b < Rig.R else Rig.R
		var s := -1.0 if side == Rig.R else 1.0
		var n := b if side == 0 else b - side
		var key := n if side == 0 else Rig.L + n  # the left one speaks for both
		var g: Vector3 = girth.get(key, Vector3.ONE) * Vector3(1, along.get(key, 1.0), 1)
		if side and n == Rig.CLAV:
			new[b].origin = Vector3(0.022 * s, d.arm.y + 0.017, d.arm.z + 0.002)
			g.x *= (d.arm.x - 0.022) / 0.150
		elif side and n in [Rig.FING, Rig.TIP, Rig.THUMB, Rig.TOE]:  # hands and feet keep their own build
			var up := side + (Rig.HAND if n == Rig.FING or n == Rig.THUMB else Rig.FING if n == Rig.TIP else Rig.FOOT)
			new[b] = out[up] * (old[up].affine_inverse() * old[b])
			new[b].basis = new[b].basis.orthonormalized() * Basis(Vector3.BACK, -s * curl * {Rig.FING: 1.28, Rig.TIP: 1.42, Rig.THUMB: 0.52, Rig.TOE: 0.0}[n])
			g = girth.get(Rig.L + (Rig.HAND if n != Rig.TOE else Rig.FOOT), Vector3.ONE)
		out[b] = Transform3D(new[b].basis * Basis.from_scale(g), new[b].origin)
	return out

## Where the right hand's grip is, and which way something held in it points.
static func _grip(kind: String, g := 1.0) -> Transform3D:
	var d: Dictionary = B.TWO[kind]
	var a := B.arm(kind, -1.0)
	var way := a.basis * Vector3(0, 0.25, 0.97).normalized()
	var x := a.basis.x
	return Transform3D(Basis(x, way, x.cross(way)), a * Vector3(0.026 * g, -d.ua - d.fa - 0.078 * g, 0))

## Shaggy fur: a lock of it from p, hanging along `down`.
static func _lock(f: Sculpt.Field, bone: int, p: Vector3, down: Vector3, r: float) -> void:
	f.cone(bone, p, p + down * 0.55, r, r * 0.80, 0.012)
	f.cone(bone, p + down * 0.55, p + down, r * 0.80, r * 0.10, 0.010)

const RUST := Color(0.30, 0.185, 0.115)

## A skull and the bones of the neck, `up` metres higher than a person's and `on` further forward.
static func _skull(bones: Sculpt.Field, teeth: Sculpt.Field, glow: Sculpt.Field, up: float, on := 0.0) -> void:
	var H := Rig.HEAD
	var f := F.new()
	var had := [f, teeth, glow].map(func(q: Sculpt.Field) -> int: return q.prims.size())
	f.ell(H, Vector3(0, 1.688, -0.020), Vector3(0.071, 0.074, 0.090), 0.02)
	f.ell(H, Vector3(0, 1.692, 0.026), Vector3(0.059, 0.046, 0.046), 0.03)
	f.ell(H, Vector3(0, 1.632, 0.030), Vector3(0.043, 0.034, 0.040), 0.02)
	f.ell(H, Vector3(0, 1.604, 0.052), Vector3(0.0290, 0.0210, 0.0290), 0.014)  # upper jaw
	f.cone(H, Vector3(0, 1.664, 0.074), Vector3(0, 1.646, 0.086), 0.0075, 0.0052, 0.010)
	for s: float in [1.0, -1.0]:
		f.cone(H, Vector3(0.010 * s, 1.6705, 0.0730), Vector3(0.054 * s, 1.6700, 0.0490), 0.0080, 0.0070, 0.012)  # brow
		f.cone(H, Vector3(0.054 * s, 1.6700, 0.0490), Vector3(0.0555 * s, 1.6370, 0.0450), 0.0062, 0.0062, 0.008)
		f.cone(H, Vector3(0.024 * s, 1.6230, 0.0670), Vector3(0.0560 * s, 1.6330, 0.0430), 0.0095, 0.0085, 0.010)  # cheekbone
		f.cone(H, Vector3(0.0560 * s, 1.6330, 0.0430), Vector3(0.0690 * s, 1.6380, -0.0080), 0.0058, 0.0048, 0.006)
		f.ell(H, Vector3(0.050 * s, 1.625, -0.030), Vector3(0.016, 0.022, 0.018), 0.012)
	for s: float in [1.0, -1.0]:
		f.ell(H, Vector3(0.0310 * s, 1.6500, 0.0700), Vector3(0.0195, 0.0165, 0.0330), 0.006, true, Basis(Vector3.BACK, -0.16 * s))
		f.ell(H, Vector3(0.0760 * s, 1.6660, 0.0260), Vector3(0.0100, 0.0270, 0.0300), 0.030, true)
		f.ell(H, Vector3(0.0050 * s, 1.6240, 0.0860), Vector3(0.0058, 0.0125, 0.0200), 0.003, true, Basis(Vector3.BACK, 0.24 * s))
		f.ell(H, Vector3(0.0380 * s, 1.6030, 0.0530), Vector3(0.0110, 0.0110, 0.0160), 0.008, true)
		glow.ell(H, Vector3(0.0310 * s, 1.6490, 0.0440), Vector3(0.0046, 0.0046, 0.0040), 0.002)
		# the jaw hangs from the temples
		f.cone(B.JAW, Vector3(0.0540 * s, 1.6240, -0.0040), Vector3(0.0500 * s, 1.5720, 0.0060), 0.0070, 0.0095, 0.008, false, Vector3.RIGHT, 1.4)
		f.cone(B.JAW, Vector3(0.0500 * s, 1.5710, 0.0060), Vector3(0.0180 * s, 1.5520, 0.0660), 0.0095, 0.0098, 0.010)
		for i in 7:
			var u := (i + 0.5) / 7.0 * 1.35
			var at := Vector3(sin(u) * 0.0265 * s, 0, 0.0500 + cos(u) * 0.0290)
			teeth.cone(H, at + Vector3(0, 1.5930, 0), at + Vector3(0, 1.5810, 0.0005), 0.0031, 0.0026, 0.0006)
			if i != 3: teeth.cone(B.JAW, at * Vector3(0.95, 1, 0.985) + Vector3(0, 1.5630, 0), at * Vector3(0.95, 1, 0.985) + Vector3(0, 1.5775, 0), 0.0028, 0.0023, 0.0006)
	f.cone(B.JAW, Vector3(-0.0170, 1.5510, 0.0670), Vector3(0.0170, 1.5510, 0.0670), 0.0110, 0.0110, 0.010)
	for i in 6:  # neck
		var y := 1.590 - i * 0.0288
		f.ell(Rig.NECK, Vector3(0, y, -0.027), Vector3(0.0180, 0.0125, 0.0165), 0.006)
		f.cone(Rig.NECK, Vector3(0, y, -0.040), Vector3(0, y - 0.010, -0.062), 0.0052, 0.0035, 0.006)
		for s: float in [1.0, -1.0]: f.cone(Rig.NECK, Vector3(0.012 * s, y, -0.034), Vector3(0.030 * s, y + 0.002, -0.040), 0.0050, 0.0034, 0.006)
	f.cone(Rig.NECK, Vector3(0, 1.600, -0.026), Vector3(0, 1.430, -0.034), 0.0120, 0.0130, 0.006)
	for q: Array in [[f, 0], [teeth, 1], [glow, 2]]:
		for k in range(had[q[1]], q[0].prims.size()): q[0].prims[k].a += Vector3(0, up, on if q[0].prims[k].bone != Rig.NECK else on * 0.4)
	bones.prims.append_array(f.prims)

## A person's bones, gone brown in the ground, with a rag, a belt and a sword as old as they are.
static func _skeleton() -> Dictionary:
	var d: Dictionary = B.TWO.skeleton
	var f := F.new()
	var teeth := F.new()
	var glow := F.new()
	_skull(f, teeth, glow, 0.0)
	# spine
	for i in range(5, 22):
		var y := lerpf(1.590, 0.985, i / 21.0)
		var z := -0.026 - 0.040 * smoothstep(1.50, 1.30, y) + 0.034 * smoothstep(1.20, 1.03, y)
		var bone := Rig.NECK if y > 1.445 else Rig.CHEST if y > 1.15 else Rig.SPINE if y > 1.02 else Rig.HIPS
		var r := lerpf(0.0165, 0.0250, i / 21.0)
		f.ell(bone, Vector3(0, y, z), Vector3(r, 0.0125, r * 0.9), 0.005)
		f.cone(bone, Vector3(0, y + 0.014, z), Vector3(0, y - 0.014, z), r * 0.72, r * 0.72, 0.004)
		f.cone(bone, Vector3(0, y, z - r * 0.7), Vector3(0, y - 0.012, z - r - 0.022), 0.0052, 0.0035, 0.006)
		for s: float in [1.0, -1.0]: f.cone(bone, Vector3(r * 0.6 * s, y, z - 0.008), Vector3((r + 0.016) * s, y + 0.002, z - 0.018), 0.0048, 0.0032, 0.006)
	# ribs, some of them broken
	var wide := [0.050, 0.078, 0.098, 0.111, 0.120, 0.125, 0.126, 0.122, 0.114, 0.100]
	for i in 10:
		for s: float in [1.0, -1.0]:
			var y0 := 1.432 - i * 0.0265
			var end := (0.90 if i < 7 else 0.74 - (i - 7) * 0.07) - (0.30 if [i, s] == [4, -1.0] or [i, s] == [7, 1.0] else 0.0)
			var last := Vector3.ZERO
			for k in 10:
				var u := k / 9.0 * end * PI
				var p := Vector3(maxf(sin(u) * wide[i], 0.008) * s, y0 + 0.010 * sin(u) - (0.036 + i * 0.0060) * pow(u / PI, 1.4) * 1.6, -0.002 - cos(u) * (0.062 + wide[i] * 0.20))
				if k: f.cone(Rig.CHEST, last, p, 0.0061, 0.0061 if k < 9 else 0.0045, 0.003, false, Vector3(sin(u) * s, 0, -cos(u)), 1.35)
				last = p
	f.cone(Rig.CHEST, Vector3(0, 1.392, 0.0690), Vector3(0, 1.258, 0.0860), 0.0170, 0.0115, 0.008, false, Vector3.BACK, 2.0)
	# hips
	f.ell(Rig.HIPS, Vector3(0, 0.955, -0.052), Vector3(0.034, 0.048, 0.016), 0.014, false, Basis(Vector3.RIGHT, 0.25))
	for s: float in [1.0, -1.0]:
		f.ell(Rig.HIPS, Vector3(0.076 * s, 0.968, -0.020), Vector3(0.011, 0.055, 0.060), 0.012, false, Basis(Vector3.UP, 0.62 * s) * Basis(Vector3.BACK, -0.42 * s))
		f.cone(Rig.HIPS, Vector3(0.050 * s, 1.012, -0.055), Vector3(0.118 * s, 1.004, 0.012), 0.0085, 0.0085, 0.010)
		f.cone(Rig.HIPS, Vector3(0.076 * s, 0.912, 0.004), Vector3(0.008 * s, 0.888, 0.046), 0.0125, 0.0100, 0.010)
		f.cone(Rig.HIPS, Vector3(0.072 * s, 0.905, -0.014), Vector3(0.046 * s, 0.846, -0.016), 0.0150, 0.0110, 0.012)
		f.cone(Rig.HIPS, Vector3(0.046 * s, 0.846, -0.016), Vector3(0.012 * s, 0.880, 0.040), 0.0080, 0.0080, 0.008)
	# limbs
	for s: float in [1.0, -1.0]:
		var side := Rig.L if s > 0 else Rig.R
		var a := B.arm("skeleton", s)
		var ua: float = d.ua
		var h: float = d.ua + d.fa
		var at := func(x: float, y: float, z: float) -> Vector3: return a * Vector3(x * s, y, z)
		f.cone(side + Rig.CLAV, Vector3(0.014 * s, 1.402, 0.064), Vector3(0.090 * s, 1.424, 0.034), 0.0075, 0.0060, 0.006)
		f.cone(side + Rig.CLAV, Vector3(0.090 * s, 1.424, 0.034), Vector3(0.166 * s, 1.426, -0.014), 0.0060, 0.0080, 0.006)
		f.ell(side + Rig.CLAV, Vector3(0.108 * s, 1.342, -0.088), Vector3(0.040, 0.064, 0.0068), 0.010, false, Basis(Vector3.UP, -0.42 * s) * Basis(Vector3.BACK, 0.22 * s))
		f.cone(side + Rig.CLAV, Vector3(0.074 * s, 1.376, -0.094), Vector3(0.170 * s, 1.424, -0.034), 0.0070, 0.0088, 0.008)
		f.ell(side + Rig.UARM, at.call(-0.004, -0.004, 0.0), Vector3.ONE * 0.0235, 0.012)
		f.cone(side + Rig.UARM, at.call(0.002, -0.012, 0), at.call(0, -ua * 0.5, 0.002), 0.0155, 0.0105, 0.010)
		f.cone(side + Rig.UARM, at.call(0, -ua * 0.5, 0.002), at.call(0, -ua + 0.018, 0), 0.0105, 0.0125, 0.010)
		f.cone(side + Rig.UARM, at.call(0, -ua + 0.004, -0.018), at.call(0, -ua + 0.004, 0.020), 0.0130, 0.0130, 0.012)
		f.cone(side + Rig.FARM, at.call(0, -ua + 0.012, -0.022), at.call(0.002, -ua - 0.060, -0.014), 0.0125, 0.0088, 0.008)
		f.cone(side + Rig.FARM, at.call(0.002, -ua - 0.060, -0.014), at.call(0.004, -h + 0.010, -0.016), 0.0088, 0.0068, 0.006)
		f.cone(side + Rig.FARM, at.call(0, -ua - 0.016, 0.014), at.call(0.008, -ua - 0.130, 0.019), 0.0110, 0.0078, 0.006)
		f.cone(side + Rig.FARM, at.call(0.008, -ua - 0.130, 0.019), at.call(0, -h + 0.012, 0.012), 0.0078, 0.0112, 0.006)
		for i in 6: f.ell(side + Rig.HAND, at.call(0.002, -h - 0.006 - (i / 3) * 0.014, (i % 3 - 1) * 0.0135), Vector3.ONE * 0.0085, 0.004)
		for i in 4:
			var z := (i - 1.5) * -0.0185
			var j := [at.call(0, -h - 0.024, z * 0.75), at.call(0.004, -h - 0.080, z), at.call(-0.028, -h - 0.108, z), at.call(-0.054, -h - 0.090, z * 0.95), at.call(-0.050, -h - 0.066, z * 0.95)]
			var r := [0.0068, 0.0078, 0.0070, 0.0062, 0.0045]
			for k in 4:
				f.cone(side + Rig.HAND, j[k], j[k + 1], r[k] * 0.82, r[k + 1] * 0.82, 0.003)
				f.ell(side + Rig.HAND, j[k + 1], Vector3.ONE * r[k + 1], 0.003)
		f.cone(side + Rig.HAND, at.call(-0.006, -h - 0.018, 0.022), at.call(-0.022, -h - 0.046, 0.043), 0.0070, 0.0072, 0.004)
		f.cone(side + Rig.HAND, at.call(-0.022, -h - 0.046, 0.043), at.call(-0.046, -h - 0.066, 0.040), 0.0066, 0.0050, 0.003)
		var l: Vector3 = d.leg * Vector3(s, 1, 1)
		var knee := l - Vector3(0, d.th, 0)
		var ankle := knee - Vector3(0, d.sh, 0)
		f.ell(side + Rig.THIGH, l + Vector3(-0.006 * s, 0.004, 0), Vector3.ONE * 0.0225, 0.008)
		f.cone(side + Rig.THIGH, l + Vector3(0, 0.002, 0), l + Vector3(0.036 * s, -0.018, -0.004), 0.0140, 0.0185, 0.012)
		f.cone(side + Rig.THIGH, l + Vector3(0.034 * s, -0.030, -0.002), l + Vector3(0.018 * s, -0.200, 0.010), 0.0165, 0.0128, 0.012)
		f.cone(side + Rig.THIGH, l + Vector3(0.018 * s, -0.200, 0.010), knee + Vector3(0, 0.030, 0), 0.0128, 0.0170, 0.012)
		for t: float in [1.0, -1.0]: f.ell(side + Rig.THIGH, knee + Vector3(0.0165 * t, 0.012, -0.004), Vector3(0.0175, 0.0190, 0.0240), 0.010)
		f.ell(side + Rig.SHIN, knee + Vector3(0, 0.010, 0.029), Vector3(0.0175, 0.0200, 0.0085), 0.004)
		f.ell(side + Rig.SHIN, knee + Vector3(0, -0.022, 0.000), Vector3(0.0330, 0.0135, 0.0240), 0.010)
		f.cone(side + Rig.SHIN, knee + Vector3(-0.004 * s, -0.030, 0.006), knee + Vector3(-0.004 * s, -0.180, 0.010), 0.0185, 0.0125, 0.012)
		f.cone(side + Rig.SHIN, knee + Vector3(-0.004 * s, -0.180, 0.010), ankle + Vector3(-0.004 * s, 0.014, 0.002), 0.0125, 0.0165, 0.012)
		f.cone(side + Rig.SHIN, knee + Vector3(0.026 * s, -0.034, -0.014), ankle + Vector3(0.022 * s, 0.000, -0.006), 0.0072, 0.0085, 0.006)
		f.ell(side + Rig.FOOT, Vector3(l.x, 0.066, 0.006), Vector3(0.0230, 0.0180, 0.0300), 0.012)
		f.cone(side + Rig.FOOT, Vector3(l.x, 0.052, -0.010), Vector3(l.x, 0.026, -0.052), 0.0180, 0.0195, 0.012)
		f.ell(side + Rig.FOOT, Vector3(l.x + 0.002 * s, 0.050, 0.038), Vector3(0.0290, 0.0150, 0.0190), 0.010)
		for i in 5:
			var x := (i - 1.6) * 0.0165
			var far: float = [0.108, 0.112, 0.106, 0.098, 0.088][i]
			var p := Vector3(l.x + x * 0.8 * s, 0.044, 0.050)
			var q := Vector3(l.x + (x * 1.15 + 0.002) * s, 0.016, far)
			f.cone(side + Rig.FOOT, p, q, 0.0085 if i == 0 else 0.0068, 0.0095 if i == 0 else 0.0068, 0.004)
			f.cone(side + Rig.TOE, q, q + Vector3(0.002 * s, -0.002, 0.040 - i * 0.004), 0.0088 if i == 0 else 0.0062, 0.0062 if i == 0 else 0.0046, 0.003)
	f.clip = func(p: Vector3) -> float: return -p.y
	var bone := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.74, 0.66, 0.51).lerp(Color(0.50, 0.40, 0.27), smoothstep(-0.1, 0.7, _n(p, 13.0) + 0.15))
		c = c.lerp(Color(0.27, 0.20, 0.13), smoothstep(0.35, 0.85, _n(p, 31.0)) * 0.55 + smoothstep(0.35, 0.0, p.y) * 0.45)
		return c.lerp(Color(0.25, 0.28, 0.13), smoothstep(0.45, 0.95, n.y + _n(p, 8.0) * 0.6) * 0.5)  # moss where rain lay
	# what is left of the clothes
	var rag := F.new()
	for i in 15:
		var a := TAU * i / 15.0
		var c := Vector3(sin(a) * 0.122, 0.985, cos(a) * 0.098 - 0.012)
		var out_ := Vector3(sin(a), 0, cos(a))
		var long := 0.10 + 0.17 * absf(sin(i * 2.7)) + 0.10 * absf(cos(a))
		rag.cone(Rig.HIPS, c, c + out_ * 0.012 - Vector3(0, long * 0.6, 0), 0.034, 0.032, 0.012, false, out_, 3.2)
		rag.cone(Rig.HIPS, c + out_ * 0.012 - Vector3(0, long * 0.6, 0), c + out_ * 0.022 - Vector3(0.012 * sin(i * 5.0), long, 0), 0.030, 0.006, 0.010, false, out_, 2.6)
	for i in 9:  # a scrap of hood and mantle over the left shoulder
		var t := i / 8.0
		var p := Vector3(lerpf(-0.050, 0.205, t), 1.452 - absf(t - 0.35) * 0.055, -0.060 - 0.045 * sin(t * PI))
		rag.cone(Rig.CHEST, p, p + Vector3(0.010, -0.14, -0.044), 0.030, 0.030, 0.012, false, Vector3.BACK, 3.0)
		rag.cone(Rig.CHEST, p + Vector3(0.010, -0.14, -0.044), p + Vector3(0.016, -0.27 - 0.11 * absf(sin(i * 2.1)), -0.052), 0.030, 0.006, 0.010, false, Vector3.BACK, 2.6)
		if t > 0.25:
			var o := Vector3(p.x * 0.96, p.y + 0.012, 0.0)
			rag.cone(Rig.CHEST, p, o, 0.026, 0.028, 0.014, false, Vector3.UP, 2.6)
			rag.cone(Rig.CHEST, o, o + Vector3(0.004, -0.060 - 0.05 * absf(sin(i * 3.3)), 0.066), 0.028, 0.007, 0.012, false, Vector3(0, 0.6, 0.8), 2.6)
	var belt := F.new()
	for i in 20:
		var a := TAU * i / 20.0
		var b2 := TAU * (i + 1) / 20.0
		belt.cone(Rig.HIPS, Vector3(sin(a) * 0.130, 0.994 + 0.010 * sin(a), cos(a) * 0.106 - 0.012), Vector3(sin(b2) * 0.130, 0.994 + 0.010 * sin(b2), cos(b2) * 0.106 - 0.012), 0.0165, 0.0165, 0.004, false, Vector3(sin(a), 0, cos(a)), 2.4)
	var cloth := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.25, 0.205, 0.155).lerp(Color(0.13, 0.105, 0.085), 0.5 + 0.5 * _n(p, 9.0))
	var iron := F.new()
	var grip := F.new()
	_sword(iron, grip, _grip("skeleton"), 0.66, 0.021)
	return {"parts": [part(f, 27000, 2.8, bone, 0.004), part(teeth, 1100, 3, Color(0.70, 0.60, 0.42), 0.002), part(glow, 200, 7, Color(0.80, 0.52, 0.22), 0.002), part(rag, 4200, 5, cloth, 0.03),
		part(belt, 900, 5, Color(0.17, 0.11, 0.075), 0.02), part(iron, 2600, 8, _rusty, 0.004), part(grip, 700, 5, Color(0.20, 0.13, 0.085), 0.004)], "eyes": []}

static func _rusty(p: Vector3, _nm: Vector3) -> Color:
	return RUST.lerp(Color(0.40, 0.37, 0.34), smoothstep(-0.1, 0.6, _n(p, 17.0))).lerp(Color(0.17, 0.10, 0.07), smoothstep(0.3, 0.8, _n(p, 41.0)) * 0.7)

## A straight sword in the right hand, its edge nicked by whatever it met.
static func _sword(steel: Sculpt.Field, wood: Sculpt.Field, g: Transform3D, long: float, wide: float) -> void:
	var h := Rig.R + Rig.HAND
	var at := func(x: float, y: float) -> Vector3: return g * Vector3(x, y, 0)
	wood.cone(h, at.call(0, -0.060), at.call(0, 0.058), 0.0125, 0.0135, 0.004)
	steel.ell(h, at.call(0, -0.074), Vector3(0.021, 0.018, 0.015), 0.004, false, g.basis)
	steel.cone(h, at.call(-0.062, 0.070), at.call(0.062, 0.070), 0.0088, 0.0088, 0.004)
	steel.cone(h, at.call(0, 0.070), at.call(0, long * 0.80), wide, wide * 0.86, 0.004, false, g.basis.z, 4.4)
	steel.cone(h, at.call(0, long * 0.80), at.call(0, long), wide * 0.86, 0.003, 0.010, false, g.basis.z, 3.6)
	for i in 5: steel.ell(h, at.call((wide + 0.002) * (1.0 if i % 2 else -1.0), long * (0.26 + 0.13 * i + 0.05 * sin(i * 4.0))), Vector3(0.0062, 0.0090 + 0.004 * (i % 3), 0.02), 0.002, true, g.basis)

## One of the old legions, dried on its feet: green bronze over withered skin, a horsehair crest, a round shield.
static func _soldier() -> Dictionary:
	var d: Dictionary = B.TWO.soldier
	var thin := {Rig.NECK: Vector3(0.90, 1, 0.90), Rig.L + Rig.UARM: Vector3(0.84, 1, 0.84), Rig.L + Rig.FARM: Vector3(0.84, 1, 0.84), Rig.L + Rig.HAND: Vector3(0.94, 1, 0.94), Rig.L + Rig.THIGH: Vector3(0.9, 1, 0.9), Rig.L + Rig.SHIN: Vector3(0.86, 1, 0.86)}
	var skin := func(p: Vector3, _nm: Vector3, _c: Color, _g: Color, _k: float) -> Color:
		var c := Color(0.33, 0.265, 0.205).lerp(Color(0.20, 0.155, 0.125), smoothstep(-0.2, 0.7, _n(p, 15.0)))
		return c
	var bronze := func(p: Vector3, nm: Vector3) -> Color:
		var c := Color(0.46, 0.335, 0.175).lerp(Color(0.27, 0.195, 0.125), 0.5 + 0.5 * _n(p, 9.0))
		return c.lerp(Color(0.25, 0.42, 0.355), smoothstep(0.05, 0.70, nm.y * 0.20 + _n(p, 7.0) * 0.85) * 0.78)
	var worn := func(p: Vector3, nm: Vector3, _c: Color, _g: Color, k: float) -> Color:
		return bronze.call(p, nm) if k > 3.5 else Color(0.34, 0.235, 0.155).lerp(Color(0.19, 0.13, 0.09), 0.5 + 0.5 * _n(p, 9.0))
	var wrap := func(p: Vector3, _nm: Vector3, _c: Color, _g: Color, _k: float) -> Color: return Color(0.33, 0.265, 0.19).lerp(Color(0.17, 0.13, 0.095), 0.5 + 0.5 * _n(p, 12.0))
	var plate := func(k: float) -> float: return 8.0 if k > 3.5 else 5.0
	var up: float = d.head.y - 1.545  # how much higher the head sits than a person's
	var skull := F.new()
	var teeth := F.new()
	var glow := F.new()
	_skull(skull, teeth, glow, up, 0.022)
	var dry := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.50, 0.41, 0.29).lerp(Color(0.24, 0.18, 0.13), smoothstep(-0.2, 0.7, _n(p, 19.0)))
	# helm: cheek guards and a crest from brow to nape
	var metal := F.new()
	var crest := F.new()
	for s: float in [1.0, -1.0]:
		var lie := Basis(Vector3.UP, -0.42 * s) * Basis(Vector3.RIGHT, -0.22)
		metal.ell(Rig.HEAD, Vector3(0.0840 * s, 1.6080 + up, 0.0420), Vector3(0.0110, 0.0520, 0.0360), 0.006, false, lie)
		metal.ell(Rig.HEAD, Vector3(0.0740 * s, 1.5720 + up, 0.0680), Vector3(0.0100, 0.0300, 0.0230), 0.012, false, lie)
	for i in 23:
		var a := lerpf(0.62, -2.05, i / 22.0)
		var n := Vector3(0, cos(a), sin(a))
		var o := Vector3(0, 1.690 + up, 0.010) + n * Vector3(0, 0.098, 0.122)
		if i < 22:
			var a2 := lerpf(0.62, -2.05, (i + 1) / 22.0)
			metal.cone(Rig.HEAD, o, Vector3(0, 1.690 + up, 0.010) + Vector3(0, cos(a2) * 0.098, sin(a2) * 0.122), 0.0115, 0.0115, 0.004)
		for t in 3:
			var lean := Vector3((t - 1) * 0.013, 0, 0)
			var tall := 0.082 + 0.020 * sin(i * 0.31) + 0.012 * sin(i * 5.1 + t * 2.0) - (0.045 if i in [8, 9] else 0.0)  # moths have been at it
			crest.cone(Rig.HEAD, o + lean * 0.5, o + n * tall + lean - Vector3(0, 0.010, 0.020), 0.0105, 0.0042, 0.006)
	# shield on the left forearm
	var a := B.arm("soldier", 1.0)
	var c := Vector3(0.066, -d.ua - d.fa * 0.62, 0.0)
	var L := Rig.L + Rig.FARM
	var wood := F.new()
	wood.ell(L, a * c, Vector3(0.050, 0.285, 0.285), 0.004, false, a.basis)
	wood.ell(L, a * (c - Vector3(0.030, 0, 0)), Vector3(0.050, 0.270, 0.270), 0.004, true, a.basis)
	metal.ell(L, a * (c + Vector3(0.050, 0, 0)), Vector3(0.026, 0.066, 0.066), 0.010, false, a.basis)
	for i in 28:
		var u := TAU * i / 28.0
		var v := TAU * (i + 1) / 28.0
		var rim := func(w: float, r: float, x: float) -> Vector3: return a * (c + Vector3(x, cos(w) * r, sin(w) * r))
		metal.cone(L, rim.call(u, 0.285, 0.0), rim.call(v, 0.285, 0.0), 0.0115, 0.0115, 0.004)
		if i % 7 == 0: metal.cone(L, rim.call(u, 0.06, 0.047), rim.call(u, 0.272, 0.016), 0.0085, 0.0085, 0.004)
		elif i % 7 == 3: metal.ell(L, rim.call(u, 0.215, 0.034), Vector3(0.009, 0.009, 0.009), 0.002)
	for q: Array in [[2.4, 0.275, 0.050], [5.3, 0.285, 0.036]]: wood.ell(L, a * (c + Vector3(0, cos(q[0]) * q[1], sin(q[0]) * q[1])), Vector3(0.08, q[2], q[2] * 0.6), 0.004, true, a.basis)
	# straps of leather below the cuirass, and a cloak in ribbons
	var straps := F.new()
	for i in 17:
		var w := TAU * (i + 0.5) / 17.0
		var out_ := Vector3(sin(w), 0, cos(w))
		var p := Vector3(sin(w) * 0.172, 0.925, cos(w) * 0.138 - 0.004)
		if i in [4, 11]: continue
		straps.cone(Rig.HIPS, p, p + out_ * 0.030 - Vector3(0, 0.155 + 0.03 * sin(i * 3.0), 0), 0.0255, 0.0245, 0.003, false, out_, 3.6)
		metal.ell(Rig.HIPS, p + out_ * 0.038 - Vector3(0, 0.145 + 0.03 * sin(i * 3.0), 0), Vector3(0.012, 0.012, 0.007), 0.002, false, Basis(Vector3.UP, w))
	var cape := F.new()
	for i in 11:
		var t := i / 10.0
		var x := lerpf(-0.185, 0.185, t)
		var bow := 1.0 - pow(absf(t - 0.5) * 2.0, 2.0)
		var p := Vector3(x, 1.462 - (1.0 - bow) * 0.018, -0.115 - bow * 0.020)
		var q := Vector3(x * 1.14, 1.14, -0.175 - bow * 0.030)
		var e := Vector3(x * 1.32, 0.60 + 0.22 * absf(sin(i * 2.7)), -0.215 - bow * 0.045)
		cape.cone(Rig.CHEST, p, q, 0.036, 0.040, 0.012, false, Vector3.BACK, 2.9)
		cape.cone(Rig.CHEST, q, e, 0.041, 0.007, 0.010, false, Vector3.BACK, 2.9)
	for i in 18:  # rolled about the neck
		var u := TAU * i / 18.0
		var v := TAU * (i + 1) / 18.0
		cape.cone(Rig.CHEST, Vector3(sin(u) * 0.092, 1.482 + 0.012 * cos(u * 3.0) - 0.016 * cos(u), cos(u) * 0.080 - 0.014), Vector3(sin(v) * 0.092, 1.482 + 0.012 * cos(v * 3.0) - 0.016 * cos(v), cos(v) * 0.080 - 0.014), 0.030 + 0.005 * sin(i * 2.0), 0.030 + 0.005 * sin(i * 2.0 + 2.0), 0.016)
	cape.ell(Rig.CHEST, Vector3(0, 1.470, -0.014), Vector3(0.085, 0.022, 0.075), 0.01)
	var weave := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.27, 0.105, 0.085).lerp(Color(0.14, 0.095, 0.075), smoothstep(-0.4, 0.6, _n(p, 6.0) + (1.0 - p.y) * 0.7))
	var hair := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.30, 0.110, 0.080).lerp(Color(0.13, 0.075, 0.060), 0.5 + 0.5 * _n(p, 23.0))
	var board := func(p: Vector3, _nm: Vector3) -> Color:
		var u := a.affine_inverse() * p - c
		var base := Color(0.27, 0.115, 0.085) if absf(Vector2(u.y, u.z).length() - 0.165) > 0.030 else Color(0.50, 0.41, 0.26)  # old paint
		return base.lerp(Color(0.24, 0.165, 0.11), smoothstep(-0.25, 0.45, _n(p, 11.0) + 0.20 * sin(u.z * 160.0))) if u.x > 0.0 else Color(0.24, 0.165, 0.11)
	var hilt := F.new()
	_sword(metal, hilt, _grip("soldier"), 0.74, 0.0245)
	return {"parts": [part(metal, 11000, 8, bronze, 0.004), part(crest, 3000, 1, hair, 0.006), part(wood, 3000, 5, board, 0.004), part(straps, 2400, 5, Color(0.20, 0.125, 0.085), 0.01), part(cape, 3200, 5, weave, 0.03), part(hilt, 500, 5, Color(0.17, 0.11, 0.08), 0.004),
			part(skull, 7000, 2.8, dry, 0.004), part(teeth, 1100, 3, Color(0.58, 0.48, 0.33), 0.002), part(glow, 200, 7, Color(0.80, 0.52, 0.22), 0.002)],
		"made": [{"name": "body_a", "girth": thin, "curl": 1.0, "kind": 2, "paint": skin, "under": 4 | 32 | 64, "without": func(p: Vector3) -> bool: return p.y > 1.475},
			{"name": "iron_cuirass_a", "girth": {}, "kind": plate, "paint": worn, "without": func(p: Vector3) -> bool: return p.y > 1.468 and absf(p.x) < 0.075}, {"name": "iron_greaves_a", "girth": {}, "kind": plate, "paint": worn}, {"name": "iron_helm_a", "girth": {}, "kind": plate, "paint": worn, "without": func(p: Vector3) -> bool: return p.z > -0.02 and p.y < 1.672 and absf(p.x) < 0.074 and (absf(p.x) > 0.016 or p.z < 0.118)}, {"name": "foot_wraps_a", "girth": {}, "kind": 5, "paint": wrap}],
		"eyes": []}

## Two of a size. The giant is a man writ large: bearded, in hides, with a boulder lashed to a pole. The cyclops is
## older and worse: all belly and shoulder, one eye under one brow, and half a tree in its fist.
static func _giant(kind: String) -> Dictionary:
	var one := kind == "cyclops"
	var d: Dictionary = B.TWO[kind]
	var g := {Rig.HIPS: Vector3(1.32, 1, 1.34), Rig.SPINE: Vector3(1.42, 1, 1.50), Rig.CHEST: Vector3(1.36, 1, 1.38), Rig.NECK: Vector3(1.48, 1, 1.40), Rig.HEAD: Vector3(1.06, 1.02, 1.06),
		Rig.L + Rig.CLAV: Vector3(1.0, 1.30, 1.36), Rig.L + Rig.UARM: Vector3(1.50, 1, 1.50), Rig.L + Rig.FARM: Vector3(1.52, 1, 1.46), Rig.L + Rig.HAND: Vector3(1.40, 1.30, 1.36), Rig.L + Rig.THIGH: Vector3(1.40, 1, 1.40), Rig.L + Rig.SHIN: Vector3(1.42, 1, 1.42), Rig.L + Rig.FOOT: Vector3(1.38, 1, 1.30)}
	if one:
		g[Rig.HEAD] = Vector3(1.12, 1.06, 1.12)
		g[Rig.SPINE] = Vector3(1.50, 1, 1.52)
	var brown := Color(0.115, 0.095, 0.080) if one else Color(0.230, 0.135, 0.080)
	var brow_: Transform3D = fit(kind, g, 0.0)[Rig.HEAD] * Rig.rest(0)[Rig.HEAD].affine_inverse()
	var gut := 0.075 if one else 0.038
	var warp := func(p: Vector3) -> Vector3:
		if absf(p.x) < 0.2 and p.y > 0.8 and p.y < 1.4:  # belly
			var w := exp(-pow((p.y - 1.055) / 0.105, 2.0) - pow(p.x / 0.115, 2.0)) * smoothstep(-0.02, 0.06, p.z)
			p += Vector3(p.x * 0.5, -0.012, gut) * w
		if p.y > 1.50 and p.z > 0.0:  # a heavy brow
			p.z += 0.0060 * exp(-pow((p.y - 1.673) / 0.010, 2.0)) * smoothstep(0.062, 0.040, absf(p.x)) * smoothstep(0.04, 0.08, p.z)
		return _one_eye(p) if one else p
	# pelts grow on the body itself: over both shoulders, or for the cyclops slung from the left one to the right hip
	var fleece := Color(0.60, 0.54, 0.44) if one else Color(0.250, 0.180, 0.125)
	var sh: float = d.arm.y
	var mantle := func(p: Vector3) -> float:  # > 0 where the pelt lies
		var ragged := 0.022 * sin(p.x * 41.0) + 0.016 * sin(p.x * 97.0 + p.z * 60.0)
		if p.y > sh + 0.115: return -1.0
		if one:
			var band := absf((p.y - 1.250) - p.x * 1.05) if p.x < d.arm.x * 0.75 else 0.0 if p.y > sh - 0.13 + ragged and p.x < d.arm.x + 0.10 else 1.0
			return 0.115 + ragged - band if p.y > d.hip.y + 0.08 and p.x > -d.arm.x * 0.98 + maxf(p.y - 1.1, 0.0) else -1.0
		return p.y - (sh - 0.090 + ragged - 0.10 * smoothstep(0.02, -0.06, p.z) + 0.05 * smoothstep(0.10, 0.0, absf(p.x)) * smoothstep(0.0, 0.05, p.z) + 0.085 * smoothstep(d.arm.x, d.arm.x + 0.09, absf(p.x)))
	var coat := func(p: Vector3, _nm: Vector3) -> Color:
		if mantle.call(p) > 0.0:
			var c := fleece * lerpf(0.55, 1.25, smoothstep(-0.6, 0.6, _n(p, 17.0)))
			return Color(c.r, c.g, c.b, 0.085 if one else 0.115)
		var dark := brown * 0.8
		if one:  # one brow
			var q: Vector3 = brow_.affine_inverse() * p
			if absf(q.x) < 0.060 and q.z > 0.05 and absf(q.y - 1.7050 + q.x * q.x * 3.6) < 0.0085: return Color(dark.r, dark.g, dark.b, 0.024)
		return Color(0, 0, 0, 0)
	var tan_ := Color(0.560, 0.405, 0.300) if one else Color(0.640, 0.440, 0.325)
	var skin := func(p: Vector3, _nm: Vector3, c0: Color, grow: Color, _k: float) -> Color:
		var c := tan_.lerp(tan_ * Color(1.05, 0.72, 0.64), clampf(c0.r * 0.55 + maxf(_n(p, 9.0), 0.0) * 0.22, 0.0, 1.0))
		c = c.lerp(tan_ * Color(0.62, 0.56, 0.52), smoothstep(0.20, 0.75, _n(p, 14.0)) * 0.40)  # weather and dirt
		c = c.lerp(Color(0.24, 0.17, 0.125), smoothstep(0.30, 0.02, p.y) * 0.60)
		c = c.lerp(tan_ * Color(0.72, 0.50, 0.46), grow.r * 0.6)
		c = c.lerp(brown * 0.7, 0.0 if one else grow.g * 0.9)
		return fleece * 0.35 if mantle.call(p) > 0.0 else c
	var mop := func(p: Vector3, _nm: Vector3, c0: Color, _g: Color, _k: float) -> Color: return (brown * (0.75 + 0.55 * c0.r + 0.25 * _n(p, 40.0))).lerp(Color(0.42, 0.38, 0.33), 0.25 if one else 0.0)
	var leather := func(p: Vector3, _nm: Vector3, _c: Color, _g: Color, _k: float) -> Color: return Color(0.420, 0.300, 0.200).lerp(Color(0.250, 0.175, 0.120), 0.5 + 0.5 * _n(p, 8.0))
	var made := [{"name": "body_a", "girth": g, "curl": 0.86, "kind": 2, "paint": skin, "warp": warp, "seam": one, "pelt": coat, "under": 0 if one else 16, "hem": 0.23, "shapes": {"jaw": 1.0, "nose": 1.5, "cheeks": 0.8 if one else -0.4, "chin": 0.2 if one else 0.8}},
		{"name": "hair_beard_a" if one else "hair_long_beard_a", "girth": g, "kind": 1, "paint": mop, "shapes": {"jaw": 1.0, "cheeks": 0.8 if one else -0.4, "chin": 0.2 if one else 0.8}}]
	if one: made.append({"name": "under_legs_a", "girth": g, "kind": 5, "paint": leather, "warp": warp})
	else: made.append_array([{"name": "hide_trousers_a", "girth": g, "kind": 5, "paint": leather, "warp": warp, "cuffed": true, "without": func(p: Vector3) -> bool: return p.y < 0.172}, {"name": "hair_locs_a", "girth": g, "kind": 1, "paint": mop}])
	# hides: a kilt round the hips, with real locks over them
	var fur := F.new()
	var hy: float = d.hip.y
	for row in 3:
		for i in 26:
			var a := TAU * (i + row * 0.5) / 26.0
			var out_ := Vector3(sin(a), 0, cos(a))
			var r := Vector3(0.232, 0, 0.205) * (1.0 + row * 0.050 + (0.035 if one else 0.0))
			var p := Vector3(sin(a) * r.x, hy + 0.055 - row * 0.066, cos(a) * r.z + (0.010 if one else 0.0))
			_lock(fur, Rig.HIPS, p, out_ * (0.020 + 0.012 * sin(i * 4.1)) + Vector3(0.012 * sin(i * 7.3 + row), -0.105 - 0.030 * sin(i * 2.9 + row), 0), 0.0300)
	var pelt := func(p: Vector3, nm: Vector3) -> Color:
		var c := fleece * 0.7
		return c.lerp(c * Color(0.42, 0.40, 0.40), smoothstep(-0.2, 0.6, _n(p, 19.0) - nm.y * 0.4))
	var kilt := part(fur, 9000, 1, pelt, 0.03)
	kilt["pelt"] = func(p: Vector3, _nm: Vector3) -> Color:
		var c := fleece * lerpf(0.55, 1.25, smoothstep(-0.6, 0.6, _n(p, 17.0)))
		return Color(c.r, c.g, c.b, 0.075 if one else 0.095)
	var parts_ := [kilt]
	# a belt of rope and hide, wraps on the forearms
	var belt := F.new()
	for i in 28:
		var u := TAU * i / 28.0
		var v := TAU * (i + 1) / 28.0
		for k in 2 if one else 1:
			var y := hy + 0.074 + k * 0.026
			belt.cone(Rig.HIPS, Vector3(sin(u) * 0.232, y + 0.006 * sin(u * 5.0), cos(u) * 0.212 + 0.012), Vector3(sin(v) * 0.232, y + 0.006 * sin(v * 5.0), cos(v) * 0.212 + 0.012), 0.0150 if one else 0.0300, 0.0150 if one else 0.0300, 0.004, false, Vector3(sin(u), 0, cos(u)), 1.0 if one else 2.2)
	for s: float in [1.0, -1.0]:
		var a := B.arm(kind, s)
		for i in 9:
			var y: float = -d.ua - d.fa * (0.50 + 0.046 * i)
			var r := lerpf(0.0640, 0.0505, i / 8.0)
			for k in 10:
				var u := TAU * k / 10.0
				var v := TAU * (k + 1) / 10.0
				belt.cone((Rig.L if s > 0 else Rig.R) + Rig.FARM, a * Vector3(cos(u) * r, y + 0.004 * sin(u + i), sin(u) * r), a * Vector3(cos(v) * r, y + 0.004 * sin(v + i), sin(v) * r), 0.0078, 0.0078, 0.003)
	parts_.append(part(belt, 6500, 5, Color(0.36, 0.28, 0.18) if one else Color(0.20, 0.13, 0.085), 0.01))
	# what it hits with
	var h := Rig.R + Rig.HAND
	var grip := _grip(kind, 1.34)
	var at := func(x: float, y: float, z: float) -> Vector3: return grip * Vector3(x, y, z)
	var pole := F.new()
	var head := F.new()
	if one:
		pole.cone(h, at.call(0, -0.16, 0), at.call(0.004, 0.30, 0), 0.0250, 0.0330, 0.02)
		pole.cone(h, at.call(0.004, 0.30, 0), at.call(-0.010, 0.74, 0.010), 0.0330, 0.0720, 0.03)
		pole.ell(h, at.call(-0.008, 0.77, 0.010), Vector3(0.080, 0.070, 0.074), 0.03, false, grip.basis)
		for i in 7:  # where branches were
			var u := i * 2.4
			var y := 0.36 + i * 0.062
			var r := lerpf(0.034, 0.070, (y - 0.30) / 0.44)
			pole.cone(h, at.call(cos(u) * r * 0.6, y, sin(u) * r * 0.6), at.call(cos(u) * (r + 0.045), y + 0.030, sin(u) * (r + 0.045)), 0.0200, 0.0125, 0.012)
	else:
		pole.cone(h, at.call(0, -0.20, 0), at.call(0, 0.74, 0), 0.0220, 0.0240, 0.01)
		head.ell(h, at.call(0, 0.66, 0.0), Vector3(0.150, 0.088, 0.096), 0.03, false, grip.basis)
		for i in 9:
			var u := i * 2.399
			head.ell(h, at.call(cos(u) * 0.105, 0.66 + 0.050 * sin(i * 1.7), sin(u) * 0.060), Vector3(0.058, 0.046, 0.050), 0.004, false, grip.basis * Basis(Vector3(0.6, 0.8, 0), i))
		for i in 6:
			var cut := Vector3(sin(i * 2.1), cos(i * 3.7) * 0.7, cos(i * 1.3)).normalized()  # faces it broke along
			head.box(h, at.call(cut.x * 0.235, 0.66 + cut.y * 0.165, cut.z * 0.175), Vector3(0.10, 0.10, 0.075), 0.01, grip.basis * Basis.looking_at(cut)).sub = true
		var rope := F.new()
		for s: float in [1.0, -1.0]:
			for i in 14:
				var u := TAU * i / 14.0
				var v := TAU * (i + 1) / 14.0
				rope.cone(h, at.call(sin(u) * 0.060 * s + cos(u) * 0.030, 0.66 + cos(u) * 0.104, sin(u) * 0.108), at.call(sin(v) * 0.060 * s + cos(v) * 0.030, 0.66 + cos(v) * 0.104, sin(v) * 0.108), 0.0100, 0.0100, 0.003)
		for i in 5: rope.ell(h, at.call(0, 0.505 + i * 0.016, 0), Vector3(0.034, 0.010, 0.034), 0.003, false, grip.basis)
		parts_.append(part(rope, 2200, 5, Color(0.42, 0.33, 0.21), 0.004))
		parts_.append(part(head, 3500, 6, func(p: Vector3, _nm: Vector3) -> Color: return Color(0.44, 0.40, 0.345).lerp(Color(0.24, 0.215, 0.185), clampf(0.5 + 0.6 * _n(p, 17.0) + 0.45 * _n(p, 52.0), 0.0, 1.0)), 0.004))
	var bark := func(p: Vector3, _nm: Vector3) -> Color:
		var q := grip.affine_inverse() * p
		return Color(0.30, 0.215, 0.145).lerp(Color(0.145, 0.105, 0.080), 0.5 + 0.5 * sin(atan2(q.x, q.z) * 9.0 + 2.0 * sin(q.y * 23.0)))
	parts_.append(part(pole, 3500, 5, bark, 0.004))
	return {"parts": parts_, "made": made, "eyes": [{"at": brow_ * (Vector3(0, 1.6585, 0.1100) if one else Vector3(0.0341, 1.6465, 0.1100)), "r": (0.0262 if one else 0.01254) * g[Rig.HEAD].x, "look": Vector3(0, 0, 1), "iris": Color(0.42, 0.30, 0.12) if one else Color(0.26, 0.31, 0.32), "white": 0.46}]}

## Slides both eyes together until what is left is their outer halves, one eye with lids all round, and makes it larger.
static func _one_eye(p: Vector3) -> Vector3:
	if p.z < 0.03 or p.y < 1.59 or p.y > 1.75: return p
	var x := absf(p.x)
	var w := smoothstep(1.612, 1.630, p.y) * smoothstep(1.722, 1.692, p.y) * smoothstep(0.03, 0.06, p.z)
	var to := x - 0.0341 * w * smoothstep(0.088, 0.048, x)
	if to < 0.0:  # the bridge of the nose that was: drawn into the seam, which has the shape of the lids where they were cut
		var u := (p.y - 1.6025) / 0.005
		var k := clampi(int(u), 0, RIDGE.size() - 2)
		p.z = lerpf(p.z, lerpf(RIDGE[k], RIDGE[k + 1], clampf(u - k, 0.0, 1.0)) + 0.006 * exp(-pow((p.y - 1.673) / 0.010, 2.0)), w)
		to = 0.0
	p.x = signf(p.x) * to
	var off := p - Vector3(0, 1.6465, 0.1100)
	var k := smoothstep(0.080, 0.0, off.length())
	return p + off * 1.10 * k + Vector3(0, 0.012, 0) * k

## How far out a person's face is from y = 1.6025 up, every half centimetre, right through the middle of an eye.
const RIDGE: Array[float] = [0.1245, 0.1227, 0.1220, 0.1205, 0.1194, 0.1193, 0.1200, 0.1217, 0.1213, 0.1230, 0.1240, 0.1262, 0.1271, 0.1279, 0.1274, 0.1244, 0.1227, 0.1210, 0.1187, 0.1173, 0.1157, 0.1125, 0.1089, 0.1052, 0.0995]

## Orrin: a knight twice a man's height in plate the sea has been at, a sun-wheel behind an empty helm.
static func _warden() -> Dictionary:
	var d: Dictionary = B.TWO.warden
	var plate := F.new()
	var gold := F.new()
	var mail := F.new()   # what shows between the plates
	var cloth := F.new()
	var glow := F.new()
	# trunk
	mail.ell(Rig.HIPS, Vector3(0, 1.075, 0), Vector3(0.165, 0.110, 0.125), 0.04)
	mail.ell(Rig.SPINE, Vector3(0, 1.265, 0.005), Vector3(0.150, 0.130, 0.115), 0.04)
	mail.cone(Rig.NECK, Vector3(0, 1.78, 0.0), Vector3(0, 1.93, 0.02), 0.080, 0.066, 0.03)
	plate.ell(Rig.CHEST, Vector3(0, 1.640, 0.000), Vector3(0.246, 0.165, 0.150), 0.04)
	plate.ell(Rig.CHEST, Vector3(0, 1.500, 0.012), Vector3(0.196, 0.165, 0.140), 0.05)
	for s: float in [1.0, -1.0]:
		plate.ell(Rig.CHEST, Vector3(0.092 * s, 1.660, 0.078), Vector3(0.112, 0.092, 0.080), 0.03)
		for i in 5:  # flutes fanning up from the waist
			var u := i / 4.0
			plate.cone(Rig.CHEST, Vector3((0.020 + u * 0.075) * s, 1.375 + u * 0.012, 0.150 - u * u * 0.060), Vector3((0.034 + u * 0.150) * s, 1.555 + u * 0.020, 0.158 - u * u * 0.085), 0.0050, 0.0105, 0.012)
		plate.cone(Rig.CHEST, Vector3(0.018 * s, 1.545, 0.160), Vector3(0.200 * s, 1.600, 0.075), 0.009, 0.011, 0.012)  # the upper plate laps the lower
	plate.cone(Rig.CHEST, Vector3(0, 1.74, 0.128), Vector3(0, 1.38, 0.152), 0.018, 0.012, 0.030)  # keel of the breastplate
	for i in 4:  # lames over the belly, each tucked beneath the one above
		plate.ell(Rig.SPINE if i else Rig.CHEST, Vector3(0, 1.372 - i * 0.050, 0.006), Vector3(0.186 - absf(i - 1.0) * 0.004, 0.046, 0.142 - i * 0.003), 0.003, false, Basis(Vector3.RIGHT, 0.10))
	plate.ell(Rig.CHEST, Vector3(0, 1.795, 0.004), Vector3(0.150, 0.058, 0.122), 0.02)  # gorget
	gold.ell(Rig.CHEST, Vector3(0, 1.842, 0.006), Vector3(0.118, 0.020, 0.100), 0.006)
	gold.ell(Rig.HIPS, Vector3(0, 1.168, 0.006), Vector3(0.186, 0.026, 0.148), 0.008)
	# a sun on the breast
	var hub := Vector3(0, 1.600, 0.186)
	gold.ell(Rig.CHEST, hub, Vector3(0.044, 0.044, 0.022), 0.006)
	glow.ell(Rig.CHEST, hub + Vector3(0, 0, 0.012), Vector3(0.026, 0.026, 0.018), 0.004)
	for i in 12:
		var a := TAU * i / 12
		var u := Vector3(sin(a), cos(a), 0)
		var far := 0.120 if i % 2 == 0 else 0.086
		gold.cone(Rig.CHEST, hub + u * 0.040 - Vector3(0, 0, 0.004), hub + u * far - Vector3(0, 0, 0.004 + far * far * 1.0), 0.0125, 0.004, 0.004)
	# faulds: overlapping leaves round the hips
	for i in 9:
		var a := lerpf(-2.6, 2.6, i / 8.0)
		var c := Vector3(sin(a) * 0.175, 1.035, cos(a) * 0.140)
		var turn := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.20)
		plate.ell(Rig.HIPS, c, Vector3(0.078, 0.135, 0.018), 0.004, false, turn)
		gold.ell(Rig.HIPS, c + turn * Vector3(0, -0.098, 0.008), Vector3(0.050, 0.012, 0.014), 0.004, false, turn)
	# helm: narrow, closed, a slit of dark with two embers in it
	plate.ell(Rig.HEAD, Vector3(0, 2.075, 0.030), Vector3(0.108, 0.150, 0.132), 0.02)
	plate.cone(Rig.HEAD, Vector3(0, 2.02, 0.085), Vector3(0, 1.925, 0.128), 0.074, 0.030, 0.04)  # a beaked jaw
	plate.cone(Rig.HEAD, Vector3(0, 2.205, 0.02), Vector3(0, 2.150, 0.148), 0.018, 0.014, 0.03)
	plate.box(Rig.HEAD, Vector3(0, 2.082, 0.160), Vector3(0.090, 0.0125, 0.045), 0.005).sub = true
	for s: float in [1.0, -1.0]:
		plate.box(Rig.HEAD, Vector3(0.030 * s, 1.985, 0.160), Vector3(0.004, 0.030, 0.040), 0.002).sub = true
		plate.box(Rig.HEAD, Vector3(0.052 * s, 1.990, 0.150), Vector3(0.004, 0.026, 0.040), 0.002).sub = true
		glow.ell(Rig.HEAD, Vector3(0.040 * s, 2.083, 0.112), Vector3(0.020, 0.010, 0.012), 0.002)
	gold.cone(Rig.HEAD, Vector3(-0.108, 2.118, 0.070), Vector3(0.0, 2.150, 0.166), 0.0095, 0.012, 0.006)
	gold.cone(Rig.HEAD, Vector3(0.108, 2.118, 0.070), Vector3(0.0, 2.150, 0.166), 0.0095, 0.012, 0.006)
	# the wheel behind it
	var w := Vector3(0, 2.165, -0.135)
	var n := 30
	for i in n:
		if i in [6, 7, 19]: continue
		var a := TAU * i / n
		var b2 := TAU * (i + 1) / n
		gold.cone(Rig.HEAD, w + Vector3(sin(a), cos(a), 0) * 0.255, w + Vector3(sin(b2), cos(b2), 0) * 0.255, 0.0155, 0.0155, 0.004)
		gold.cone(Rig.HEAD, w + Vector3(sin(a), cos(a), 0) * 0.200, w + Vector3(sin(b2), cos(b2), 0) * 0.200, 0.0080, 0.0080, 0.003)
	for i in 15:
		var a := TAU * i / 15
		var u := Vector3(sin(a), cos(a), 0)
		if i in [3, 9]: continue
		gold.cone(Rig.HEAD, w + u * 0.262, w + u * (0.430 if i % 2 == 0 else 0.350), 0.0190, 0.0025, 0.004)
		if i % 3 == 0: gold.cone(Rig.HEAD, w + u * 0.09, w + u * 0.255, 0.0075, 0.0075, 0.003)
	# limbs
	for s: float in [1.0, -1.0]:
		var side := Rig.L if s > 0 else Rig.R
		var a := B.arm("warden", s)
		var ua: float = d.ua
		var h: float = d.ua + d.fa
		mail.cone(side + Rig.UARM, a * Vector3.ZERO, a * Vector3(0, -ua, 0), 0.078, 0.060, 0.02)
		mail.cone(side + Rig.FARM, a * Vector3(0, -ua, 0), a * Vector3(0, -h, 0), 0.060, 0.044, 0.02)
		var big := 1.18 if s > 0 else 1.0  # the left shoulder carries the heavier guard
		for i in 4:
			var q := a * Vector3(0.018 * s, 0.045 - i * 0.066, 0)
			plate.ell(side + Rig.UARM, q, Vector3(0.132 - i * 0.009, 0.066, 0.140 - i * 0.010) * big, 0.006, false, a.basis)
			gold.ell(side + Rig.UARM, q + a.basis * Vector3(0.004 * s, -0.036 * big, 0), Vector3(0.132 - i * 0.009, 0.0120, 0.140 - i * 0.010) * big, 0.004, false, a.basis)
		if s > 0:  # a crest to turn blades away from the neck
			for i in 5:
				plate.cone(side + Rig.UARM, a * Vector3(-0.030 + i * 0.030, 0.110, -0.090 + i * 0.045), a * Vector3(-0.052 + i * 0.044, 0.215 - absf(i - 2) * 0.022, -0.100 + i * 0.050), 0.028, 0.008, 0.02)
		plate.cone(side + Rig.UARM, a * Vector3(0, -0.250, 0), a * Vector3(0, -0.340, 0), 0.082, 0.074, 0.006)
		plate.ell(side + Rig.FARM, a * Vector3(0, -ua, -0.012), Vector3(0.080, 0.062, 0.088), 0.008, false, a.basis)
		plate.cone(side + Rig.FARM, a * Vector3(0, -ua + 0.01, -0.070), a * Vector3(0, -ua + 0.045, -0.145), 0.034, 0.004, 0.02)
		plate.cone(side + Rig.FARM, a * Vector3(0, -ua - 0.085, 0), a * Vector3(0, -h + 0.040, 0), 0.078, 0.060, 0.006)
		plate.cone(side + Rig.FARM, a * Vector3(0, -h + 0.075, 0), a * Vector3(0, -h + 0.020, 0), 0.066, 0.084, 0.006)
		gold.ell(side + Rig.FARM, a * Vector3(0, -h + 0.016, 0), Vector3(0.092, 0.012, 0.092), 0.004, false, a.basis)
		gold.ell(side + Rig.FARM, a * Vector3(0, -ua - 0.090, 0), Vector3(0.088, 0.012, 0.088), 0.004, false, a.basis)
		# a fist closed round a grip that lies fore and aft
		plate.ell(side + Rig.HAND, a * Vector3(0, -h - 0.052, 0), Vector3(0.040, 0.060, 0.058), 0.012, false, a.basis)
		for i in 4:
			var z := (i - 1.5) * 0.030
			plate.cone(side + Rig.HAND, a * Vector3(0.012 * s, -h - 0.092, z), a * Vector3(-0.034 * s, -h - 0.118, z), 0.0195, 0.0175, 0.004)
			plate.cone(side + Rig.HAND, a * Vector3(-0.034 * s, -h - 0.118, z), a * Vector3(-0.052 * s, -h - 0.082, z), 0.0170, 0.0145, 0.004)
		plate.cone(side + Rig.HAND, a * Vector3(-0.014 * s, -h - 0.030, 0.048), a * Vector3(-0.054 * s, -h - 0.066, 0.036), 0.019, 0.014, 0.006)
		var l: Vector3 = d.leg * Vector3(s, 1, 1)
		var knee := l - Vector3(0, d.th, 0)
		var ankle := knee - Vector3(0, d.sh, 0)
		mail.cone(side + Rig.THIGH, l + Vector3(0, 0.02, 0), knee, 0.105, 0.070, 0.03)
		mail.cone(side + Rig.SHIN, knee, ankle, 0.070, 0.048, 0.02)
		plate.cone(side + Rig.THIGH, l + Vector3(0.006 * s, -0.10, 0.012), knee + Vector3(0, 0.085, 0.010), 0.108, 0.084, 0.006)
		gold.ell(side + Rig.THIGH, knee + Vector3(0, 0.082, 0.010), Vector3(0.095, 0.012, 0.095), 0.004)
		plate.ell(side + Rig.SHIN, knee + Vector3(0, 0.004, 0.026), Vector3(0.076, 0.070, 0.080), 0.010)
		plate.cone(side + Rig.SHIN, knee + Vector3(0, 0.0, 0.085), knee + Vector3(0, 0.055, 0.150), 0.036, 0.005, 0.02)
		plate.cone(side + Rig.SHIN, knee + Vector3(0, -0.095, 0.004), ankle + Vector3(0, 0.055, 0.002), 0.086, 0.060, 0.006)
		plate.cone(side + Rig.SHIN, knee + Vector3(0, -0.095, 0.078), ankle + Vector3(0, 0.075, 0.056), 0.016, 0.010, 0.02)
		gold.ell(side + Rig.SHIN, knee + Vector3(0, -0.096, 0.004), Vector3(0.092, 0.010, 0.092), 0.004)
		for i in 4:  # sabatons, lame over lame
			plate.ell(side + Rig.FOOT if i < 3 else side + Rig.TOE, Vector3(l.x + 0.004 * s * i, 0.062 - i * 0.007, 0.010 + i * 0.058), Vector3(0.062 - i * 0.005, 0.056 - i * 0.008, 0.066), 0.006)
		plate.cone(side + Rig.TOE, Vector3(l.x + 0.014 * s, 0.036, 0.215), Vector3(l.x + 0.020 * s, 0.040, 0.300), 0.032, 0.005, 0.014)
		plate.ell(side + Rig.FOOT, Vector3(l.x, 0.050, -0.050), Vector3(0.050, 0.050, 0.046), 0.006)
	plate.clip = func(p: Vector3) -> float: return -p.y
	# cloak: torn strips, heavier towards the middle, shed from both shoulders
	for i in 13:
		var t := i / 12.0
		var x := lerpf(-0.255, 0.255, t)
		var bow := 1.0 - pow(absf(t - 0.5) * 2.0, 2.0)
		var end := 0.24 + 0.17 * absf(sin(i * 2.7)) + (1.0 - bow) * 0.22
		var a := Vector3(x * 0.92, 1.775 - (1.0 - bow) * 0.030, -0.095 - bow * 0.060)
		var b := Vector3(x * 1.10, 1.42, -0.150 - bow * 0.070)
		var c := Vector3(x * 1.32, 1.02, -0.185 - bow * 0.085)
		var e := Vector3(x * 1.62, end, -0.235 - bow * 0.105 - 0.02 * sin(i * 1.9))
		var wide := 0.052
		cloth.cone(Rig.CHEST, a, b, wide * 0.85, wide, 0.014, false, Vector3.BACK, 2.7)
		cloth.cone(B.TAIL1, b, c, wide, wide * 1.10, 0.014, false, Vector3.BACK, 2.9)
		cloth.cone(B.TAIL2, c, e, wide * 1.12, 0.010, 0.012, false, Vector3.BACK, 3.0)
	for i in 5:  # a tabard, in ribbons
		var x := (i - 2) * 0.047
		cloth.cone(Rig.HIPS, Vector3(x, 1.150, 0.150), Vector3(x * 1.05, 0.98, 0.172), 0.034, 0.034, 0.010, false, Vector3.BACK, 2.8)
		cloth.cone(B.NECK2, Vector3(x * 1.05, 0.98, 0.172), Vector3(x * 1.25, 0.50 + 0.11 * absf(sin(i * 2.3 + 0.5)), 0.185), 0.036, 0.008, 0.010, false, Vector3.BACK, 2.8)
	# the sword, hilt at the origin and point upwards
	var blade := F.new()
	var hilt := F.new()
	var fire := F.new()
	blade.ell(31, Vector3(0, 0.90, 0), Vector3(0.112, 1.16, 0.026), 0.004)
	blade.ell(31, Vector3(0, 0.62, 0), Vector3(0.106, 0.62, 0.024), 0.02)
	blade.cone(31, Vector3(0.062, 0.34, 0), Vector3(0.150, 0.24, 0), 0.026, 0.003, 0.02, false, Vector3.BACK, 2.0)
	blade.cone(31, Vector3(-0.062, 0.34, 0), Vector3(-0.150, 0.24, 0), 0.026, 0.003, 0.02, false, Vector3.BACK, 2.0)
	for s: float in [1.0, -1.0]:
		blade.cone(31, Vector3(0, 0.26, 0.034 * s), Vector3(0, 1.50, 0.032 * s), 0.018, 0.016, 0.006, true)
		for q: Array in [[0.70, 0.105, 0.030], [1.12, -0.100, 0.024], [1.42, 0.094, 0.018]]:  # notches
			blade.ell(31, Vector3(q[1] * s, q[0], 0), Vector3(q[2], q[2] * 1.4, 0.05), 0.004, true)
	fire.cone(31, Vector3(0, 0.30, 0), Vector3(0, 1.46, 0), 0.0135, 0.0115, 0.002)
	hilt.cone(31, Vector3(0, -0.36, 0), Vector3(0, 0.14, 0), 0.0215, 0.0235, 0.004)
	hilt.ell(31, Vector3(0, -0.39, 0), Vector3(0.044, 0.044, 0.036), 0.008)
	hilt.ell(31, Vector3(0, 0.155, 0), Vector3(0.070, 0.070, 0.040), 0.008)
	fire.ell(31, Vector3(0, 0.155, 0), Vector3(0.034, 0.034, 0.048), 0.004)
	for i in 14:
		var a := TAU * i / 14
		var u := Vector3(sin(a), cos(a) * 0.75, 0)
		hilt.cone(31, Vector3(0, 0.155, 0) + u * 0.060, Vector3(0, 0.155, 0) + u * (0.200 if i % 2 == 0 else 0.130), 0.0150, 0.0025, 0.004)
	var bronze := func(p: Vector3, nm: Vector3) -> Color:
		var c := Color(0.300, 0.270, 0.235).lerp(Color(0.185, 0.180, 0.185), 0.5 + 0.5 * _n(p, 7.0))
		return c.lerp(Color(0.24, 0.44, 0.40), smoothstep(0.15, 0.75, nm.y * 0.35 + _n(p, 5.0) * 0.8 + (1.2 - p.y) * 0.30) * 0.72)  # verdigris, thicker where the water stood
	var gilt := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.86, 0.62, 0.25).lerp(Color(0.52, 0.36, 0.17), 0.5 + 0.5 * _n(p, 11.0))
	var ring := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.135, 0.130, 0.135).lerp(Color(0.19, 0.18, 0.17), 0.5 + 0.5 * _n(p, 20.0))
	var weave := func(p: Vector3, _nm: Vector3) -> Color:
		var c := Color(0.40, 0.095, 0.075).lerp(Color(0.24, 0.060, 0.065), 0.5 + 0.5 * _n(p, 5.0))
		return c.lerp(Color(0.12, 0.12, 0.10), smoothstep(0.85, 0.30, p.y) * 0.75)
	var steel := func(p: Vector3, _nm: Vector3) -> Color: return Color(0.34, 0.33, 0.34).lerp(Color(0.72, 0.66, 0.56), smoothstep(0.060, 0.095, absf(p.x)) * 0.8).lerp(Color(0.26, 0.42, 0.40), smoothstep(0.3, 0.8, _n(p, 4.0)) * 0.4)
	var ember := Color(1.0, 0.56, 0.18)
	return {"parts": [part(plate, 21000, 8, bronze, 0.006), part(gold, 12000, 8.5, gilt, 0.006), part(mail, 3500, 8.2, ring, 0.02), part(cloth, 7000, 5, weave, 0.040), part(glow, 900, 7, ember, 0.004),
		part(blade, 4200, 8, steel, 0.004), part(hilt, 3000, 8.5, gilt, 0.004), part(fire, 1300, 7, ember, 0.004)], "eyes": []}

## Vharn: a wolf's bones, grown to the height of a house, maned and crowned with ice.
static func _rimefang() -> Dictionary:
	var f := F.new()
	f.ell(B.HIPS, Vector3(0, 0.715, -0.36), Vector3(0.128, 0.140, 0.180), 0.06)
	f.ell(B.SPINE, Vector3(0, 0.705, -0.10), Vector3(0.132, 0.142, 0.26), 0.08)
	f.ell(B.CHEST, Vector3(0, 0.675, 0.17), Vector3(0.176, 0.215, 0.235), 0.07)
	f.ell(B.CHEST, Vector3(0, 0.630, 0.335), Vector3(0.105, 0.130, 0.085), 0.05)
	f.ell(B.CHEST, Vector3(0, 0.860, 0.17), Vector3(0.105, 0.070, 0.150), 0.05)  # hackles
	f.cone(B.NECK, Vector3(0, 0.775, 0.27), Vector3(0, 0.90, 0.46), 0.160, 0.125, 0.05)
	f.cone(B.NECK2, Vector3(0, 0.90, 0.46), Vector3(0, 0.968, 0.560), 0.122, 0.090, 0.04)
	_legs(f, "rimefang", [0.098, 0.096, 0.064, 0.0400, 0.0350], [0.126, 0.096, 0.0410, 0.0340])
	_paws(f, "rimefang", 0.046)
	# skull: long, heavy-browed, scarred
	f.ell(B.HEAD, Vector3(0, 0.990, 0.600), Vector3(0.100, 0.082, 0.092), 0.03)
	f.cone(B.HEAD, Vector3(0, 0.982, 0.650), Vector3(0, 0.962, 0.815), 0.066, 0.046, 0.022)
	f.ell(B.HEAD, Vector3(0, 0.966, 0.815), Vector3(0.050, 0.040, 0.046), 0.02)
	f.cone(B.HEAD, Vector3(0, 1.042, 0.620), Vector3(0, 0.998, 0.815), 0.018, 0.014, 0.02)
	for i in 3: f.cone(B.HEAD, Vector3(-0.036, 1.018 - i * 0.004, 0.740 + i * 0.026), Vector3(0.036, 1.018 - i * 0.004, 0.740 + i * 0.026), 0.0042, 0.0042, 0.010)  # snarling
	f.ell(B.HEAD, Vector3(0, 0.984, 0.858), Vector3(0.022, 0.015, 0.016), 0.006)
	f.cone(B.JAW, Vector3(0, 0.922, 0.63), Vector3(0, 0.906, 0.800), 0.052, 0.0300, 0.010)
	f.ell(B.JAW, Vector3(0, 0.900, 0.800), Vector3(0.030, 0.024, 0.026), 0.012)
	f.ell(B.JAW, Vector3(0, 0.936, 0.745), Vector3(0.019, 0.010, 0.070), 0.006, true)
	for i in 4: f.cone(B.HEAD, Vector3(-0.040, 1.010 - i * 0.004, 0.700 + i * 0.026), Vector3(-0.044, 0.965, 0.712 + i * 0.030), 0.0028, 0.0012, 0.004, true)
	var lock := func(bone: int, a: Vector3, b: Vector3, r: float) -> void: f.cone(bone, a, b, r, r * 0.08, 0.010)
	for s: float in [1.0, -1.0]:
		var side := B.L if s > 0 else B.R
		f.cone(B.HEAD, Vector3(0.080 * s, 1.050, 0.625), Vector3(0.026 * s, 1.016, 0.722), 0.022, 0.015, 0.008)  # a brow like a cliff
		f.cone(B.HEAD, Vector3(0.076 * s, 0.965, 0.610), Vector3(0.056 * s, 0.985, 0.710), 0.030, 0.014, 0.02)
		f.ell(B.HEAD, Vector3(0.0660 * s, 1.007, 0.692), Vector3(0.016, 0.011, 0.018), 0.008, true)
		f.ell(B.HEAD, Vector3(0.0110 * s, 0.984, 0.874), Vector3(0.005, 0.005, 0.008), 0.003, true)
		var e := side + B.EAR
		f.cone(e, Vector3(0.052 * s, 1.030, 0.565), Vector3(0.088 * s, 1.150, 0.520), 0.036, 0.004, 0.014, false, Vector3.BACK, 1.8)
		f.cone(e, Vector3(0.056 * s, 1.045, 0.596), Vector3(0.084 * s, 1.122, 0.548), 0.018, 0.003, 0.006, true)
		for i in 8:  # the mane, in three heavy tiers
			var t := i / 7.0
			lock.call(B.NECK2, Vector3(0.078 * s, 1.000 - t * 0.120, 0.560 - t * 0.03), Vector3((0.185 - t * 0.05) * s, 0.965 - t * 0.200, 0.440 - t * 0.02), 0.040)
			lock.call(B.NECK, Vector3((0.115 - t * 0.04) * s, 0.930 - t * 0.200, 0.400 + t * 0.03), Vector3((0.225 - t * 0.10) * s, 0.840 - t * 0.290, 0.245 + t * 0.07), 0.052)
			lock.call(B.CHEST, Vector3((0.140 - t * 0.02) * s, 0.860 - t * 0.200, 0.200 + t * 0.02), Vector3((0.225 - t * 0.06) * s, 0.740 - t * 0.260, 0.045 + t * 0.04), 0.052)
			lock.call(B.HIPS, Vector3(0.095 * s, 0.700 - t * 0.12, -0.42 + t * 0.03), Vector3(0.135 * s, 0.600 - t * 0.15, -0.555 + t * 0.03), 0.038)
		for i in 4:
			lock.call(side + B.UPPER, Vector3(0.105 * s, 0.52 - i * 0.035, 0.205), Vector3(0.112 * s, 0.42 - i * 0.055, 0.115), 0.030)
			lock.call(side + B.SHIN, Vector3(0.095 * s, 0.47 - i * 0.030, -0.330 - i * 0.02), Vector3(0.105 * s, 0.38 - i * 0.045, -0.440 - i * 0.015), 0.026)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 90:  # shaggy all over: tufts lie back along the body
		var u := rng.randf()
		var a := rng.randf_range(-2.3, 2.3)
		var z := lerpf(0.46, -0.44, u)
		var mid := lerpf(0.80, 0.70, smoothstep(0.0, 0.4, u))
		var r := lerpf(0.150, 0.118, smoothstep(0.25, 0.7, u)) + 0.045 * exp(-pow((u - 0.28) / 0.16, 2.0))
		var o := Vector3(sin(a), cos(a) * 1.12, 0)
		var bone := B.NECK if u < 0.16 else B.CHEST if u < 0.45 else B.SPINE if u < 0.75 else B.HIPS
		lock.call(bone, Vector3(0, mid, z) + o * r * 0.86, Vector3(0, mid - 0.035, z - rng.randf_range(0.09, 0.15)) + o * r * rng.randf_range(1.10, 1.30), rng.randf_range(0.026, 0.040))
	for i in 9:
		var t := i / 8.0
		lock.call(B.CHEST, Vector3(0.045 * (i % 3 - 1), 0.72 - t * 0.14, 0.385 - t * 0.03), Vector3(0.060 * (i % 3 - 1), 0.54 - t * 0.17, 0.435 - t * 0.09), 0.048)
		lock.call(B.NECK if i < 3 else B.CHEST if i < 6 else B.SPINE, Vector3(0.02 * (i % 2 * 2 - 1), 0.990 - t * 0.150, 0.47 - t * 0.56), Vector3(0.03 * (i % 2 * 2 - 1), 1.070 - t * 0.190, 0.30 - t * 0.58), 0.050)
		lock.call(B.SPINE, Vector3(0.05 * (i % 3 - 1), 0.600, 0.06 - t * 0.30), Vector3(0.06 * (i % 3 - 1), 0.510, -0.03 - t * 0.31), 0.036)
	f.cone(B.TAIL1, Vector3(0, 0.785, -0.480), Vector3(0, 0.655, -0.700), 0.046, 0.082, 0.03)
	f.cone(B.TAIL2, Vector3(0, 0.655, -0.700), Vector3(0, 0.430, -0.980), 0.082, 0.008, 0.03)
	for i in 12:
		var a := i * TAU / 6 + (0.5 if i > 5 else 0.0)
		var k := 0.0 if i < 6 else 1.0
		f.cone(B.TAIL2, Vector3(cos(a) * 0.045, 0.665 - k * 0.09 + sin(a) * 0.04, -0.690 - k * 0.11), Vector3(cos(a) * 0.085, 0.510 - k * 0.11 + sin(a) * 0.065, -0.860 - k * 0.14 + sin(a) * 0.04), 0.042 - k * 0.01, 0.004, 0.012)
	var coat := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.315, 0.320, 0.350).lerp(Color(0.125, 0.130, 0.165), smoothstep(0.68, 0.92, p.y + n.y * 0.03 + _n(p) * 0.06) * smoothstep(0.66, 0.42, p.z))
		c = c.lerp(Color(0.55, 0.555, 0.57), smoothstep(0.64, 0.40, p.y - n.y * 0.04 + _n(p, 14.0) * 0.04) * 0.85)
		c = c.lerp(Color(0.62, 0.62, 0.63), smoothstep(0.958, 0.925, p.y) * smoothstep(0.50, 0.64, p.z))
		c = c.lerp(Color(0.13, 0.14, 0.18), smoothstep(0.30, 0.08, p.y) * 0.7)  # dark feet
		c = c.lerp(Color(0.15, 0.17, 0.24), smoothstep(0.020, 0.004, absf(p.x)) * smoothstep(0.68, 0.76, p.z) * smoothstep(0.965, 0.975, p.y) * 0.8)
		c = c.lerp(Color(0.93, 0.96, 1.0), smoothstep(0.35, 1.25, n.y + _n(p, 15.0) * 0.5) * 0.62 * smoothstep(0.45, 0.8, p.y) * smoothstep(0.62, 0.50, p.z))  # frost lies along its back
		return c.lerp(Color(0.05, 0.05, 0.07), smoothstep(0.846, 0.856, p.z) * smoothstep(0.955, 0.968, p.y))
	# ice: antlers over the brow, a ridge of blades down the spine, spurs at the shoulders
	var ice := F.new()
	for s: float in [1.0, -1.0]:
		var pts := [Vector3(0.036, 1.040, 0.600), Vector3(0.090, 1.150, 0.545), Vector3(0.170, 1.270, 0.470), Vector3(0.205, 1.430, 0.420), Vector3(0.165, 1.600, 0.415)]
		var rs := [0.025, 0.023, 0.020, 0.014, 0.002]
		for i in 4: ice.cone(B.HEAD, pts[i] * Vector3(s, 1, 1), pts[i + 1] * Vector3(s, 1, 1), rs[i], rs[i + 1], 0.006, false, Vector3(s, 0, 0.6).normalized(), 1.5)
		for t: Array in [[Vector3(0.080, 1.125, 0.555), Vector3(0.085, 1.265, 0.665)], [Vector3(0.165, 1.260, 0.475), Vector3(0.255, 1.370, 0.550)], [Vector3(0.200, 1.380, 0.430), Vector3(0.300, 1.520, 0.380)], [Vector3(0.150, 1.235, 0.485), Vector3(0.235, 1.290, 0.370)], [Vector3(0.205, 1.440, 0.420), Vector3(0.245, 1.570, 0.490)]]:
			ice.cone(B.HEAD, t[0] * Vector3(s, 1, 1), t[1] * Vector3(s, 1, 1), 0.0165, 0.0015, 0.006, false, Vector3(s, 0, 0.6).normalized(), 1.4)
		for i in 4:
			ice.cone((B.L if s > 0 else B.R) + B.SCAP, Vector3((0.110 + i * 0.012) * s, 0.860 - i * 0.055, 0.240 - i * 0.035), Vector3((0.215 + i * 0.012) * s, 1.010 - i * 0.080, 0.150 - i * 0.060), 0.027, 0.002, 0.004, false, Vector3.BACK, 1.6)
	for i in 12:
		var t := i / 11.0
		var bone := B.NECK if i < 3 else B.CHEST if i < 6 else B.SPINE if i < 9 else B.HIPS
		var y := lerpf(0.985, 0.835, smoothstep(0.0, 0.5, t))
		var tall := (0.20 - absf(t - 0.35) * 0.19) * (1.0 if i % 2 == 0 else 0.68)
		ice.cone(bone, Vector3(0.012 * (i % 2 * 2 - 1), y - 0.02, 0.42 - t * 0.86), Vector3(0.035 * (i % 2 * 2 - 1), y + tall, 0.34 - t * 0.90), 0.034, 0.002, 0.004, false, Vector3.RIGHT, 1.7)
	var frost := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.36, 0.62, 0.86).lerp(Color(0.86, 0.97, 1.0), smoothstep(1.0, 1.5, p.y + _n(p, 8.0) * 0.1))
	var teeth := F.new()
	for s: float in [1.0, -1.0]:
		teeth.cone(B.HEAD, Vector3(0.0330 * s, 0.945, 0.822), Vector3(0.0370 * s, 0.868, 0.836), 0.0110, 0.0010, 0.002)
		teeth.cone(B.JAW, Vector3(0.0250 * s, 0.912, 0.800), Vector3(0.0290 * s, 0.968, 0.806), 0.0090, 0.0010, 0.002)
		for i in 6:
			teeth.cone(B.HEAD, Vector3((0.040 + i * 0.003) * s, 0.938, 0.795 - i * 0.023), Vector3((0.041 + i * 0.003) * s, 0.906 + 0.006 * (i % 2), 0.795 - i * 0.023), 0.0080, 0.001, 0.002)
			teeth.cone(B.JAW, Vector3((0.028 + i * 0.003) * s, 0.918, 0.785 - i * 0.023), Vector3((0.030 + i * 0.003) * s, 0.945, 0.787 - i * 0.023), 0.0068, 0.001, 0.002)
		for q: Array in [[B.L if s > 0 else B.R, 0.080 * s, 0.235, B.FHOOF], [B.L if s > 0 else B.R, 0.080 * s, -0.410, B.HHOOF]]:
			for t in 4:
				var x: float = q[1] + (t - 1.5) * 0.024
				teeth.cone(q[0] + q[3], Vector3(x, 0.030, q[2] + 0.082 - absf(t - 1.5) * 0.010), Vector3(x + (t - 1.5) * 0.004, 0.004, q[2] + 0.122 - absf(t - 1.5) * 0.010), 0.0095, 0.0015, 0.002)
	teeth.clip = func(p: Vector3) -> float: return -p.y
	return {"parts": [part(f, 26000, 1, coat), part(ice, 5200, 9, frost, 0.010), part(teeth, 2000, 3, Color(0.90, 0.92, 0.94), 0.003)],
		"eyes": [{"at": Vector3(0.0560, 1.0060, 0.6860), "r": 0.0145, "look": Vector3(0.60, -0.02, 0.80), "iris": Color(0.30, 0.80, 1.0)}]}
