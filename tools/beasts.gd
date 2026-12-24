class_name Beasts
## Shapes and markings of the creatures, for tools/bake.gd. Each kind gives a list of parts
## {field, tris, kind, paint, soft} and its eyes {at, r, look, iris}.
## Part kinds: 1 fur (1.25 spotted), 2 bare hide, 3 horn and hoof, 5 cloth and leather, 6 stone, 7 light.

const F := Sculpt.Field
const B := preload("res://client/beast_rig.gd")
const KINDS: Array[String] = ["deer", "wolf", "boar", "grub", "brute", "sentinel", "mirejaw", "warden", "rimefang"]
const BOXES := {
	"deer": AABB(Vector3(-0.50, -0.03, -0.80), Vector3(1.00, 2.45, 1.90)), "wolf": AABB(Vector3(-0.30, -0.03, -1.05), Vector3(0.60, 1.30, 2.00)),
	"boar": AABB(Vector3(-0.36, -0.03, -0.85), Vector3(0.72, 1.35, 1.95)), "grub": AABB(Vector3(-0.85, -0.03, -0.42), Vector3(1.70, 1.75, 0.95)),
	"mirejaw": AABB(Vector3(-0.56, -0.03, -2.05), Vector3(1.12, 0.78, 3.60)), "brute": AABB(Vector3(-1.35, -0.03, -0.75), Vector3(2.70, 2.75, 1.65)), "sentinel": AABB(Vector3(-1.35, -0.03, -0.65), Vector3(2.70, 2.75, 1.30)),
	"warden": AABB(Vector3(-0.95, -1.00, -0.62), Vector3(1.90, 3.75, 1.10)), "rimefang": AABB(Vector3(-0.50, -0.03, -1.25), Vector3(1.00, 1.95, 2.25)),
}
const STEP := {"deer": 0.0070, "wolf": 0.0060, "boar": 0.0066, "grub": 0.0062, "brute": 0.0105, "sentinel": 0.0100, "mirejaw": 0.0095, "warden": 0.0082, "rimefang": 0.0062}

static func parts(kind: String) -> Dictionary:
	match kind:
		"deer": return _deer()
		"wolf": return _wolf()
		"rimefang": return _rimefang()
		"warden": return _warden()
		"boar": return _boar()
		"mirejaw": return _mirejaw()
		"grub": return _grubkin("grub")
		"brute": return _grubkin("brute")
	return _sentinel()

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

## Camp folk: pot belly, long arms, big ears, an underbite. The brute is all shoulders.
static func _grubkin(kind: String) -> Dictionary:
	var big := kind == "brute"
	var d: Dictionary = B.TWO[kind]
	var k := 1.72 if big else 1.0
	var f := F.new()
	if big:
		f.ell(Rig.HIPS, Vector3(0, 1.00, 0.0), Vector3(0.290, 0.220, 0.235), 0.10)
		f.ell(Rig.SPINE, Vector3(0, 1.24, 0.050), Vector3(0.340, 0.270, 0.310), 0.10)
		f.ell(Rig.CHEST, Vector3(0, 1.62, 0.0), Vector3(0.420, 0.290, 0.285), 0.12)
		f.ell(Rig.CHEST, Vector3(0, 1.80, -0.10), Vector3(0.330, 0.190, 0.210), 0.12)  # hunched back
		for s: float in [1.0, -1.0]:
			f.ell(Rig.CHEST, Vector3(0.175 * s, 1.64, 0.190), Vector3(0.190, 0.130, 0.105), 0.06)
	else:
		f.ell(Rig.HIPS, Vector3(0, 0.565, -0.005), Vector3(0.165, 0.130, 0.140), 0.05)
		f.ell(Rig.SPINE, Vector3(0, 0.690, 0.040), Vector3(0.200, 0.165, 0.195), 0.06)
		f.ell(Rig.CHEST, Vector3(0, 0.880, 0.0), Vector3(0.195, 0.155, 0.145), 0.06)
	f.cone(Rig.NECK, d.neck - Vector3(0, 0.04, 0.03) * k, d.head, 0.105 * k, 0.095 * k, 0.05)
	for s: float in [1.0, -1.0]:
		var side := Rig.L if s > 0 else Rig.R
		var a := B.arm(kind, s)
		var h: float = d.ua + d.fa
		var g := 1.32 if big else 1.0
		f.cone(side + Rig.CLAV, Vector3(d.arm.x * 0.35 * s, d.arm.y, d.arm.z), a.origin, 0.085 * k * g, 0.088 * k * g, 0.05)
		f.ell(side + Rig.UARM, a * Vector3(0.005 * s, -0.02, 0) , Vector3(0.088, 0.100, 0.090) * k * g, 0.04)
		f.cone(side + Rig.UARM, a.origin, a * Vector3(0, -d.ua, 0), 0.072 * k * g, 0.052 * k * g, 0.03)
		f.cone(side + Rig.FARM, a * Vector3(0, -d.ua, 0), a * Vector3(0, -d.ua - d.fa * 0.35, 0), 0.052 * k * g, 0.068 * k * g, 0.03)
		f.cone(side + Rig.FARM, a * Vector3(0, -d.ua - d.fa * 0.35, 0), a * Vector3(0, -h, 0), 0.068 * k * g, 0.046 * k * g, 0.03)
		f.ell(side + Rig.HAND, a * Vector3(0, -h - 0.045 * k, 0), Vector3(0.036, 0.060, 0.056) * k * 1.1, 0.025)
		for i in 3:  # three thick fingers curled round a haft, and a thumb
			var z := (i - 1) * 0.040 * k
			f.cone(side + Rig.HAND, a * Vector3(0, -h - 0.075 * k, z), a * Vector3(-0.045 * k * s, -h - 0.115 * k, z), 0.0235 * k, 0.0215 * k, 0.008)
			f.cone(side + Rig.HAND, a * Vector3(-0.045 * k * s, -h - 0.115 * k, z), a * Vector3(-0.078 * k * s, -h - 0.070 * k, z), 0.0215 * k, 0.0165 * k, 0.008)
		f.cone(side + Rig.HAND, a * Vector3(-0.015 * k * s, -h - 0.020 * k, 0.045 * k), a * Vector3(-0.070 * k * s, -h - 0.040 * k, 0.050 * k), 0.022 * k, 0.017 * k, 0.012)
		var l: Vector3 = d.leg * Vector3(s, 1, 1)
		f.cone(side + Rig.THIGH, l, l - Vector3(0, d.th, 0), 0.108 * k, 0.074 * k, 0.04)
		f.cone(side + Rig.SHIN, l - Vector3(0, d.th, 0), l - Vector3(0, d.th + d.sh * 0.92, 0), 0.074 * k, 0.050 * k, 0.03)
		f.ell(side + Rig.FOOT, Vector3(l.x, 0.045 * k, l.z + 0.045 * k), Vector3(0.066, 0.048, 0.105) * k, 0.03)
		for i in 3: f.ell(side + Rig.TOE, Vector3(l.x + (i - 1) * 0.044 * k, 0.030 * k, l.z + (0.150 - absf(i - 1) * 0.012) * k), Vector3(0.027, 0.030, 0.038) * k, 0.010)
	var h0: Vector3 = d.head
	var q := 1.18 if big else 1.0
	var hd := func(x: float, y: float, z: float) -> Vector3: return h0 + Vector3(x, y, z) * q
	f.ell(Rig.HEAD, hd.call(0, 0.155, 0.0), Vector3(0.205, 0.175, 0.190) * q, 0.05)
	f.ell(Rig.HEAD, hd.call(0, 0.095, 0.085), Vector3(0.175, 0.105, 0.135) * q, 0.06)
	f.cone(Rig.HEAD, hd.call(0, 0.135, 0.150), hd.call(0, 0.120, 0.285), 0.082 * q, 0.062 * q, 0.03)  # snout
	f.ell(Rig.HEAD, hd.call(0, 0.120, 0.300), Vector3(0.066, 0.050, 0.030) * q, 0.012)
	f.cone(B.JAW, hd.call(-0.075, 0.035, 0.105), hd.call(0.075, 0.035, 0.105), 0.062 * q, 0.062 * q, 0.012)
	f.cone(B.JAW, hd.call(-0.050, 0.030, 0.200), hd.call(0.050, 0.030, 0.200), 0.050 * q, 0.050 * q, 0.03)
	for s: float in [1.0, -1.0]:
		f.cone(Rig.HEAD, hd.call(0.030 * s, 0.215, 0.165), hd.call(0.140 * s, 0.245, 0.095), 0.034 * q, 0.030 * q, 0.02)  # scowl
		f.ell(Rig.HEAD, hd.call(0.088 * s, 0.178, 0.182), Vector3(0.046, 0.036, 0.030) * q, 0.015, true)
		f.ell(Rig.HEAD, hd.call(0.026 * s, 0.128, 0.335), Vector3(0.013, 0.014, 0.020) * q, 0.006, true)
		var e := B.TAIL1 if s > 0 else B.TAIL2
		var ln := 0.62 if big else 1.0
		var tip: Vector3 = hd.call(0.19 * s + 0.31 * s * ln, 0.175 + 0.125 * ln, -0.055)
		f.cone(e, hd.call(0.165 * s, 0.170, 0.0), hd.call(0.300 * s, 0.215, -0.020), 0.052 * q, 0.064 * q, 0.03, false, Vector3(0, 0.25, 1).normalized(), 2.6)
		f.cone(e, hd.call(0.300 * s, 0.215, -0.020), tip, 0.064 * q, 0.007, 0.03, false, Vector3(0, 0.25, 1).normalized(), 2.6)
		f.cone(e, hd.call(0.225 * s, 0.195, 0.034), tip.lerp(hd.call(0.300 * s, 0.215, 0.0), 0.35) + Vector3(0, 0, 0.022) * q, 0.034 * q, 0.012 * q, 0.012, true, Vector3(0, 0.25, 1).normalized(), 2.0)
	f.clip = func(p: Vector3) -> float: return -p.y
	var hide := Color(0.235, 0.315, 0.395) if big else Color(0.57, 0.265, 0.195)
	var pale := Color(0.47, 0.52, 0.53) if big else Color(0.76, 0.54, 0.41)
	var belly: Vector3 = d.spine
	var skin := func(p: Vector3, n: Vector3) -> Color:
		var c := hide.lerp(hide.darkened(0.35), smoothstep(-0.2, -0.9, n.z) * 0.6 + smoothstep(0.2, 0.0, p.y / k) * 0.5)
		c = c.lerp(pale, smoothstep(0.25, 0.75, n.z) * smoothstep(0.17, 0.12, absf(p.x) / k) * smoothstep(0.24, 0.16, absf(p.y - belly.y - 0.04 * k) / k) * 0.85)
		var u := p - h0
		c = c.lerp(pale, smoothstep(0.24, 0.29, u.z / q) * smoothstep(0.04, 0.07, u.y / q) * 0.8 + smoothstep(0.075, 0.05, u.y / q) * smoothstep(0.05, 0.12, u.z / q) * smoothstep(-0.08, -0.02, u.y / q) * 0.55)
		return c
	var horn := F.new()
	horn.cone(Rig.HEAD, hd.call(0, 0.300, 0.030), hd.call(0, 0.390, 0.035), 0.050 * q, 0.036 * q, 0.01)
	horn.cone(Rig.HEAD, hd.call(0, 0.390, 0.035), hd.call(0, 0.500, -0.010), 0.036 * q, 0.005 * q, 0.01)
	for s: float in [1.0, -1.0]:
		horn.cone(B.JAW, hd.call(0.052 * s, 0.055, 0.225), hd.call(0.062 * s, 0.128, 0.250), 0.0155 * q, 0.0035 * q, 0.004)
		horn.cone(B.JAW, hd.call(0.020 * s, 0.060, 0.240), hd.call(0.022 * s, 0.095, 0.250), 0.0110 * q, 0.0030 * q, 0.004)
		var side := Rig.L if s > 0 else Rig.R
		for i in 3: horn.cone(side + Rig.TOE, Vector3((d.leg.x + (i - 1) * 0.044 * k) * s, 0.032 * k, d.leg.z + 0.165 * k), Vector3((d.leg.x + (i - 1) * 0.046 * k) * s, 0.016 * k, d.leg.z + 0.205 * k), 0.014 * k, 0.004 * k, 0.003)
	var bone := Color(0.90, 0.83, 0.68)
	# clothes: hide skirt, belt with a skull clasp, wraps; the brute wears a mane and a shoulder plate
	var wear := F.new()
	wear.base = f
	wear.grow_f = func(p: Vector3) -> float: return (0.014 + 0.004 * sin(atan2(p.x, p.z) * 22.0)) * k
	var hy: float = d.hip.y
	wear.clip = func(p: Vector3) -> float:
		var a := atan2(p.x, p.z)
		return maxf(maxf(p.y - hy - 0.030 * k, hy - (0.155 + 0.035 * sin(a * 7.0) + 0.020 * sin(a * 17.0)) * k - p.y), absf(p.x) - 0.27 * k)
	var belt := F.new()
	belt.base = f
	belt.grow = 0.026 * k
	belt.clip = func(p: Vector3) -> float: return maxf(absf(p.y - hy - 0.035 * k) - 0.026 * k, absf(p.x) - 0.27 * k)
	var wrap := F.new()
	wrap.base = f
	wrap.grow_f = func(p: Vector3) -> float: return (0.010 + 0.0035 * sin(p.y / k * 210.0 + p.x / k * 60.0)) * k
	wrap.clip = func(p: Vector3) -> float:
		var best := 1.0
		for s: float in [1.0, -1.0]:
			var y: float = -(B.arm(kind, s).affine_inverse() * p).y
			if p.x * s > 0.0 and absf(p.x) > d.arm.x: best = minf(best, maxf(d.ua + d.fa * 0.42 - y, y - d.ua - d.fa * 0.92))
		return minf(best, maxf(maxf(0.095 * k - p.y, p.y - 0.215 * k), absf(p.x) - 0.24 * k))
	var out := [part(f, 12000, 2, skin, 0.028 * k), part(horn, 1100, 3, bone, 0.004), part(wear, 2200, 5, Color(0.40, 0.26, 0.15) if not big else Color(0.24, 0.17, 0.13), 0.03 * k),
		part(belt, 900, 5, Color(0.17, 0.105, 0.07), 0.03 * k), part(wrap, 1600, 5, Color(0.70, 0.60, 0.44), 0.02 * k)]
	if big:
		var mane := F.new()
		for i in 34:
			var a := i * 2.399
			var t := i / 33.0
			var c := Vector3(sin(a) * 0.34 * (0.55 + 0.45 * t), 2.02 - t * 0.30, -0.06 - absf(cos(a)) * 0.20)
			mane.cone(Rig.CHEST if t > 0.35 else Rig.NECK, c, c + Vector3(sin(a) * 0.16, -0.22 - 0.05 * sin(i * 5.0), -0.13 - 0.05 * cos(a)), 0.085, 0.008, 0.03)
		out.append(part(mane, 2600, 1, Color(0.62, 0.50, 0.36), 0.04))
	# a club cut from a branch, bound and studded with teeth
	var a := B.arm(kind, -1.0)
	var grip: Vector3 = a * Vector3(0.046 * k, -d.ua - d.fa - 0.082 * k, 0)
	var ln := 1.25 if big else 0.66
	var way := Vector3(0, 0.10, 1.0).normalized()
	var club := F.new()
	club.cone(Rig.R + Rig.HAND, grip - way * 0.20 * k, grip + way * ln * 0.40, 0.024 * k, 0.030 * k, 0.03)
	club.cone(Rig.R + Rig.HAND, grip + way * ln * 0.40, grip + way * ln, 0.030 * k, (0.075 if big else 0.062) * k, 0.03)
	club.ell(Rig.R + Rig.HAND, grip + way * ln + Vector3(0.02, 0.01, 0) * k, Vector3(0.082, 0.078, 0.070) * k, 0.04)
	club.ell(Rig.R + Rig.HAND, grip + way * ln * 0.72 + Vector3(-0.045, 0.02, 0) * k, Vector3(0.030, 0.030, 0.034) * k, 0.03)
	var spikes := F.new()
	for i in 9:
		var t := lerpf(0.66, 1.0, i / 8.0)
		var u := i * 2.4
		var n := Vector3(cos(u), sin(u), 0)
		var c := grip + way * ln * t
		spikes.cone(Rig.R + Rig.HAND, c + n * 0.035 * k, c + n * 0.112 * k, 0.017 * k, 0.003 * k, 0.004)
	var wood := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.36, 0.23, 0.13).lerp(Color(0.24, 0.15, 0.09), 0.5 + 0.5 * sin(p.x * 160.0 / k + p.y * 90.0 / k))
	out.append(part(club, 1300, 5, wood, 0.004))
	out.append(part(spikes, 700, 3, bone, 0.004))
	return {"parts": out, "eyes": [{"at": hd.call(0.0880, 0.1780, 0.1500), "r": 0.0390 * q, "look": Vector3(0.22, -0.02, 0.97), "iris": Color(1.0, 0.78, 0.16)}]}

## An old guardian: carved blocks that float in place, held by whatever light is left in them.
static func _sentinel() -> Dictionary:
	var d: Dictionary = B.TWO.sentinel
	var f := F.new()
	var g := F.new()  # brighter, trimmed stone
	var glow := F.new()
	f.box(Rig.CHEST, Vector3(0, 1.62, 0.0), Vector3(0.40, 0.235, 0.25), 0.05)
	f.box(Rig.CHEST, Vector3(0, 1.42, 0.01), Vector3(0.27, 0.100, 0.19), 0.04)
	f.box(Rig.HIPS, Vector3(0, 1.035, 0.0), Vector3(0.24, 0.100, 0.17), 0.04)
	g.box(Rig.CHEST, Vector3(0, 1.885, 0.0), Vector3(0.27, 0.030, 0.20), 0.018)
	g.box(Rig.CHEST, Vector3(0, 1.62, 0.262), Vector3(0.155, 0.155, 0.022), 0.012, Basis(Vector3.BACK, PI / 4))
	glow.box(Rig.CHEST, Vector3(0, 1.62, 0.284), Vector3(0.078, 0.078, 0.012), 0.004, Basis(Vector3.BACK, PI / 4))
	glow.ell(Rig.SPINE, Vector3(0, 1.225, 0.0), Vector3(0.105, 0.080, 0.095), 0.01)  # what holds it together
	f.box(Rig.HEAD, Vector3(0, 2.170, 0.030), Vector3(0.175, 0.150, 0.165), 0.055)
	g.box(Rig.HEAD, Vector3(0, 2.255, 0.075), Vector3(0.190, 0.038, 0.150), 0.020)
	g.box(Rig.HEAD, Vector3(0, 2.375, -0.020), Vector3(0.028, 0.110, 0.135), 0.016)
	glow.box(Rig.HEAD, Vector3(0, 2.178, 0.188), Vector3(0.100, 0.0165, 0.016), 0.006)
	glow.ell(Rig.NECK, Vector3(0, 1.970, 0.015), Vector3(0.060, 0.040, 0.060), 0.01)
	for s: float in [1.0, -1.0]:
		var side := Rig.L if s > 0 else Rig.R
		var a := B.arm("sentinel", s)
		var h: float = d.ua + d.fa
		f.box(side + Rig.UARM, a * Vector3(0.035 * s, 0.015, 0), Vector3(0.180, 0.155, 0.205), 0.055, a.basis)
		g.box(side + Rig.UARM, a * Vector3(0.065 * s, 0.150, 0), Vector3(0.170, 0.026, 0.175), 0.014, a.basis)
		f.box(side + Rig.UARM, a * Vector3(0, -0.290, 0), Vector3(0.080, 0.085, 0.085), 0.030, a.basis)
		glow.ell(side + Rig.FARM, a * Vector3(0, -d.ua + 0.015, 0), Vector3(0.050, 0.050, 0.050), 0.01)
		f.box(side + Rig.FARM, a * Vector3(0, -d.ua - 0.235, 0), Vector3(0.125, 0.165, 0.135), 0.040, a.basis)
		g.box(side + Rig.FARM, a * Vector3(0, -d.ua - 0.120, 0), Vector3(0.142, 0.026, 0.152), 0.012, a.basis)
		g.box(side + Rig.FARM, a * Vector3(0, -d.ua - 0.360, 0), Vector3(0.142, 0.026, 0.152), 0.012, a.basis)
		glow.box(side + Rig.FARM, a * Vector3(0.126 * s, -d.ua - 0.240, 0), Vector3(0.008, 0.070, 0.016), 0.004, a.basis)
		f.box(side + Rig.HAND, a * Vector3(0, -h - 0.130, 0), Vector3(0.115, 0.115, 0.130), 0.045, a.basis)
		for i in 4: f.box(side + Rig.HAND, a * Vector3(-0.070 * s, -h - 0.215, (i - 1.5) * 0.062), Vector3(0.062, 0.036, 0.028), 0.014, a.basis)
		var l: Vector3 = d.leg * Vector3(s, 1, 1)
		f.box(side + Rig.THIGH, l + Vector3(0.01 * s, -0.150, 0), Vector3(0.115, 0.150, 0.130), 0.045)
		glow.ell(side + Rig.SHIN, l - Vector3(0, d.th - 0.010, 0), Vector3(0.052, 0.046, 0.052), 0.01)
		f.box(side + Rig.SHIN, l - Vector3(0, d.th + 0.175, 0), Vector3(0.125, 0.130, 0.145), 0.040)
		g.box(side + Rig.SHIN, l - Vector3(0, d.th + 0.055, -0.010), Vector3(0.140, 0.030, 0.160), 0.014)
		f.box(side + Rig.FOOT, Vector3(l.x, 0.080, 0.050), Vector3(0.150, 0.078, 0.215), 0.030)
	var stone := func(p: Vector3, n: Vector3) -> Color:
		var c := Color(0.50, 0.48, 0.44).lerp(Color(0.41, 0.40, 0.385), 0.5 + 0.5 * _n(p, 6.0))
		return c.lerp(Color(0.25, 0.33, 0.14), smoothstep(0.35, 0.95, n.y + _n(p, 5.0) * 0.7) * 0.75)
	var trim := func(p: Vector3, _n_: Vector3) -> Color: return Color(0.62, 0.50, 0.32).lerp(Color(0.44, 0.36, 0.25), 0.5 + 0.5 * _n(p, 9.0))
	return {"parts": [part(f, 9000, 6, stone, 0.002), part(g, 4500, 6, trim, 0.002), part(glow, 2500, 7, Color(0.30, 0.86, 1.0), 0.002)], "eyes": []}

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
