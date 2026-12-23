class_name People
extends RefCounted
## What gets sculpted: two adult builds, hair, and everything that can be worn.

const F := Sculpt.Field

## How far a point moves at the far end of each of Look.SHAPES. Baked as morph targets, and shared by
## everything on the head so hair and beards follow the face.
static func morph(k: int, p: Vector3) -> Vector3:
	if p.y < 1.49 or p.y > 1.76:
		return Vector3.ZERO
	var s := signf(p.x)
	var q := Vector3(absf(p.x), p.y, p.z)
	match k:
		0:  # jaw, wide
			var g := smoothstep(1.525, 1.560, p.y) * smoothstep(1.632, 1.580, p.y) * smoothstep(-0.055, -0.010, p.z)
			return Vector3(p.x * 0.17 * g, 0, 0)
		1:  # nose, large
			var g := exp(-pow(p.x / 0.017, 2.0) - pow((p.y - 1.614) / 0.019, 2.0)) * smoothstep(0.066, 0.092, p.z)
			var bridge := exp(-pow(p.x / 0.011, 2.0) - pow((p.y - 1.640) / 0.018, 2.0)) * smoothstep(0.066, 0.080, p.z)
			return Vector3(p.x * 0.42 * g, -0.0035 * g, 0.0090 * g + 0.0045 * bridge)
		2:  # cheeks, full
			var g := exp(-(q - Vector3(0.052, 1.592, 0.050)).length_squared() / 0.00065)
			return Vector3(s * 0.0075, -0.001, 0.0050) * g
		3:  # chin, long
			var g := smoothstep(1.572, 1.545, p.y) * smoothstep(1.500, 1.530, p.y) * smoothstep(0.0, 0.050, p.z)
			return Vector3(0, -0.0095, 0.0050) * g
		4:  # ears, drawn out to a point
			var g := smoothstep(0.0775, 0.0850, q.x) * smoothstep(-0.050, -0.030, p.z) * smoothstep(0.030, 0.012, p.z) * smoothstep(1.700, 1.680, p.y)
			var u := smoothstep(1.628, 1.668, p.y)
			return Vector3(s * 0.036, 0.024, -0.030) * (g * u * u)
	return Vector3.ZERO

static func both(f: Callable) -> void:
	f.call(1.0, Rig.L)
	f.call(-1.0, Rig.R)

static func body(build: int) -> Sculpt.Field:
	var f := F.new()
	var m := build == 0
	var sh := Rig.shoulder(build)
	# trunk
	f.ell(Rig.HIPS, Vector3(0, 0.945, -0.006), Vector3(0.142, 0.095, 0.098) if m else Vector3(0.146, 0.098, 0.100), 0.03)
	f.ell(Rig.SPINE, Vector3(0, 1.065, -0.002), Vector3(0.126, 0.13, 0.088) if m else Vector3(0.108, 0.13, 0.080), 0.07)
	f.ell(Rig.CHEST, Vector3(0, 1.245, -0.016), Vector3(0.150, 0.170, 0.106) if m else Vector3(0.128, 0.160, 0.092), 0.07)
	f.cone(Rig.CHEST, Vector3(-0.09, 1.365, -0.018), Vector3(0.09, 1.365, -0.018), 0.062 if m else 0.050, 0.062 if m else 0.050, 0.05)
	f.cone(Rig.NECK, Vector3(0, 1.425, -0.026), Vector3(0, 1.60, -0.012), 0.053 if m else 0.043, 0.051 if m else 0.041, 0.035)
	both(func(s: float, b: int) -> void:
		if m:
			f.ell(Rig.CHEST, Vector3(0.066 * s, 1.300, 0.060), Vector3(0.080, 0.058, 0.029), 0.050, false, Basis(Vector3.BACK, 0.15 * s))
			f.ell(Rig.SPINE, Vector3(0.112 * s, 1.06, 0.012), Vector3(0.028, 0.075, 0.055), 0.04)
		else:
			f.ell(Rig.CHEST, Vector3(0.062 * s, 1.262, 0.058), Vector3(0.060, 0.060, 0.046), 0.035)
		f.ell(Rig.CHEST, Vector3(0.100 * s, 1.235, -0.062), Vector3(0.056, 0.125, 0.040) if m else Vector3(0.044, 0.110, 0.034), 0.05)  # back
		f.cone(b + Rig.CLAV, Vector3(0.024 * s, 1.480, -0.034), Vector3((sh.x - 0.030) * s, 1.418, -0.024), 0.028 if m else 0.021, 0.038 if m else 0.030, 0.05)  # trapezius
		f.cone(b + Rig.CLAV, Vector3(0.020 * s, 1.420, 0.034), Vector3((sh.x - 0.02) * s, 1.432, 0.006), 0.0070, 0.0065, 0.026)  # collarbone
		f.cone(Rig.NECK, Vector3(0.012 * s, 1.432, 0.030), Vector3(0.050 * s, 1.565, -0.022), 0.0075, 0.013, 0.022)
		f.ell(Rig.HIPS, Vector3(0.068 * s, 0.905, -0.062), Vector3(0.078, 0.082, 0.062) if m else Vector3(0.080, 0.084, 0.064), 0.03)
		_arm(f, build, s, b)
		_leg(f, m, s, b))
	f.cone(-1, Vector3(0, 0.97, -0.118), Vector3(0, 1.38, -0.128), 0.004, 0.006, 0.030, true)  # spine
	f.cone(-1, Vector3(0, 1.00, 0.098), Vector3(0, 1.225, 0.100), 0.003, 0.004, 0.024, true)
	f.ell(-1, Vector3(0, 1.035, 0.090), Vector3(0.005, 0.007, 0.010), 0.008, true)
	_head(f, m)
	f.clip = func(p: Vector3) -> float: return maxf(-p.y, _part(p))  # flat soles, and legs that never fuse
	return f

## Keeps left and right apart below the crotch, or the skin between would stretch like a web.
static func _part(p: Vector3) -> float:
	return 0.0035 - absf(p.x) - maxf(p.y - 0.815, 0.0) * 0.5

static func _arm(f: Sculpt.Field, build: int, s: float, b: int) -> void:
	var t := Rig.arm(build, s)
	var g := 1.0 if build == 0 else 0.80
	var at := func(x: float, y: float, z: float) -> Vector3: return t * Vector3(x * s, y, z)
	var e := func(bone: int, c: Vector3, r: Vector3, k: float) -> void: f.ell(b + bone, at.call(c.x, c.y, c.z), r, k, false, t.basis)
	e.call(Rig.UARM, Vector3(0.002, -0.030, 0.0), Vector3(0.056, 0.075, 0.058) * g, 0.035)  # deltoid
	f.cone(b + Rig.UARM, at.call(0, -0.02, 0), at.call(0, -0.265, 0), 0.044 * g, 0.034 * g, 0.03)
	e.call(Rig.UARM, Vector3(0.0, -0.150, 0.016), Vector3(0.036, 0.072, 0.034) * g, 0.03)
	e.call(Rig.UARM, Vector3(0.002, -0.130, -0.018), Vector3(0.036, 0.080, 0.032) * g, 0.03)
	f.cone(b + Rig.FARM, at.call(0, -0.272, -0.002), at.call(0, -0.500, 0.002), 0.035 * g, 0.0235 * g + 0.002, 0.025, false, t.basis.x, 1.10)
	e.call(Rig.FARM, Vector3(0.004, -0.335, 0.006), Vector3(0.039, 0.080, 0.040) * g, 0.03)
	# hand: palm faces the thigh, thumb forward
	var q := 1.0 if build == 0 else 0.90
	e.call(Rig.HAND, Vector3(0, -0.562, 0.001), Vector3(0.0165, 0.052, 0.041) * q, 0.016)
	f.cone(b + Rig.HAND, at.call(0, -0.505, 0.0), at.call(0, -0.545, 0.0), 0.022 * q, 0.022 * q, 0.02, false, t.basis.x, 1.25)
	for i in 4:  # index forward
		var z := (0.0300 - i * 0.0200) * q
		var long: float = [0.070, 0.079, 0.073, 0.056][i] * q
		var root := Vector3(0, -0.596 + absf(i - 1.3) * 0.003, z)
		var mid := root + Vector3(-0.003, -long * 0.52, z * 0.05)
		var tip := mid + Vector3(-0.012, -long * 0.46, z * 0.02)
		f.cone(b + Rig.FING, at.call(root.x, root.y, root.z), at.call(mid.x, mid.y, mid.z), 0.0096 * q, 0.0088 * q, 0.005)
		f.cone(b + Rig.TIP, at.call(mid.x, mid.y, mid.z), at.call(tip.x, tip.y, tip.z), 0.0088 * q, 0.0074 * q, 0.004)
	f.cone(b + Rig.HAND, at.call(-0.004, -0.532, 0.022), at.call(-0.010, -0.572, 0.044), 0.0165 * q, 0.0125 * q, 0.016)
	f.cone(b + Rig.THUMB, at.call(-0.010, -0.570, 0.044), at.call(-0.016, -0.625, 0.053), 0.0115 * q, 0.0088 * q, 0.008)

static func _leg(f: Sculpt.Field, m: bool, s: float, b: int) -> void:
	var g := 1.0 if m else 0.95
	f.cone(b + Rig.THIGH, Vector3(0.084 * s, 0.880, -0.004), Vector3(0.088 * s, 0.505, 0.002), 0.081 if m else 0.082, 0.049 * g, 0.022)
	f.ell(b + Rig.THIGH, Vector3(0.092 * s, 0.710, 0.026), Vector3(0.056, 0.150, 0.048) * g, 0.04)
	f.ell(b + Rig.THIGH, Vector3(0.088 * s, 0.690, -0.030), Vector3(0.052, 0.140, 0.042) * g, 0.04)
	f.ell(b + Rig.SHIN, Vector3(0.088 * s, 0.500, 0.022), Vector3(0.036, 0.042, 0.032) * g, 0.03)  # kneecap
	f.cone(b + Rig.SHIN, Vector3(0.088 * s, 0.492, 0.0), Vector3(0.088 * s, 0.105, -0.012), 0.047 * g, 0.030 * g, 0.03)
	f.ell(b + Rig.SHIN, Vector3(0.090 * s, 0.366, -0.024), Vector3(0.045, 0.105, 0.038) * g, 0.035)
	f.ell(b + Rig.FOOT, Vector3(0.108 * s, 0.092, -0.010), Vector3(0.016, 0.018, 0.018), 0.018)  # ankle bones
	f.ell(b + Rig.FOOT, Vector3(0.066 * s, 0.098, -0.006), Vector3(0.014, 0.018, 0.018), 0.018)
	f.ell(b + Rig.FOOT, Vector3(0.087 * s, 0.036, -0.046), Vector3(0.032, 0.040, 0.036) * g, 0.03)
	f.cone(b + Rig.FOOT, Vector3(0.087 * s, 0.070, -0.012), Vector3(0.092 * s, 0.028, 0.095), 0.037 * g, 0.026 * g, 0.03, false, Vector3.UP, 1.12)
	f.ell(b + Rig.FOOT, Vector3(0.092 * s, 0.020, 0.082), Vector3(0.045, 0.024, 0.046) * g, 0.02)
	for i in 5:  # toes, big one inside
		var x := 0.066 + i * 0.0165 - (0.003 if i == 0 else 0.0)
		var z: float = [0.150, 0.150, 0.143, 0.133, 0.120][i]
		var r: float = [0.0145, 0.0098, 0.0094, 0.0090, 0.0088][i]
		f.cone(b + Rig.TOE, Vector3(x * s, 0.018, z - 0.040), Vector3((x - 0.001) * s, r * 0.86, z), r * 0.95, r, 0.007)

static func _head(f: Sculpt.Field, m: bool) -> void:
	var h := Rig.HEAD
	f.ell(h, Vector3(0, 1.672, -0.020), Vector3(0.081, 0.096, 0.099), 0.03)
	f.ell(h, Vector3(0, 1.612, 0.018), Vector3(0.064, 0.082, 0.070), 0.035)
	f.ell(h, Vector3(0, 1.690, 0.030), Vector3(0.064, 0.050, 0.054), 0.03)  # forehead
	f.ell(h, Vector3(0, 1.545, 0.058), Vector3(0.027, 0.020, 0.022) if m else Vector3(0.020, 0.018, 0.020), 0.03)
	both(func(s: float, _b: int) -> void:
		var j := 0.057 if m else 0.050
		f.cone(h, Vector3(j * s, 1.592, -0.002), Vector3(0.018 * s, 1.545, 0.054), 0.020 if m else 0.017, 0.016, 0.03)
		f.ell(h, Vector3(0.043 * s, 1.612, 0.050), Vector3(0.027, 0.026, 0.024), 0.03)  # cheek
		f.cone(h, Vector3(0.012 * s, 1.6715, 0.083), Vector3(0.054 * s, 1.673, 0.060), 0.0075 if m else 0.005, 0.006 if m else 0.004, 0.018)  # brow
		f.ell(-1, Vector3(0.034 * s, 1.648, 0.105), Vector3(0.026, 0.015, 0.020), 0.018, true)
		f.ell(h, Vector3(0.0335 * s, 1.6465, 0.0620), Vector3(0.0250, 0.0195, 0.0205), 0.004)  # eye
		f.ell(h, Vector3(0.0085 * s, 1.6095, 0.0905), Vector3(0.0075, 0.0068, 0.0085), 0.007)
		var turn := Basis(Vector3.UP, 0.45 * s) * Basis(Vector3.RIGHT, -0.12)
		f.ell(h, Vector3(0.0830 * s, 1.638, -0.012), Vector3(0.0085, 0.0300, 0.0185), 0.007, false, turn)
		f.ell(-1, Vector3(0.0935 * s, 1.641, -0.006), Vector3(0.0065, 0.0200, 0.0105), 0.006, true, turn))
	f.cone(h, Vector3(0, 1.662, 0.080), Vector3(0, 1.6145, 0.1010), 0.0068, 0.0098 if m else 0.0088, 0.014)  # nose
	f.ell(h, Vector3(0, 1.576, 0.076), Vector3(0.026, 0.018, 0.014), 0.018)
	f.ell(h, Vector3(0, 1.5805, 0.0885), Vector3(0.0200, 0.0056, 0.0075), 0.006)
	f.ell(h, Vector3(0, 1.5695, 0.0875), Vector3(0.0165, 0.0064, 0.0078), 0.006)
	f.ell(-1, Vector3(0, 1.5752, 0.0985), Vector3(0.0215, 0.0012, 0.0085), 0.003, true)

# ---------------------------------------------------------------- hair

const HAIRS := ["crop", "tail", "bob", "braid", "knot", "curls", "locs", "crest"]

## Hair is one mass cut into thick tapering locks, each lying along the flow of the style.
static func hair(style: int) -> Sculpt.Field:
	var f := F.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + style
	var name: String = HAIRS[style]
	if name == "locs" or name == "curls" or name == "crest":
		return _hair2(name, rng)
	var c := Vector3(0, 1.672, -0.020)
	var back := name in ["tail", "braid", "knot"]
	# the cap under the locks
	f.ell(Rig.HEAD, c + Vector3(0, 0.006, -0.004), Vector3(0.0855, 0.0985, 0.1015), 0.01)
	var line := func(p: Vector3) -> float:  # negative where hair grows
		var front := 1.712 - 0.30 * maxf(absf(p.x) - 0.045, 0.0) - (0.0 if back else 0.008)
		var side := 1.640 if absf(p.x) > 0.05 else 1.600
		var edge := lerpf(side - 0.02, front, smoothstep(-0.005, 0.050, p.z))
		return edge - p.y
	f.clip = line
	f.clip_k = 0.012
	var out := F.new()
	out.base = f
	var tie := Vector3(0, 1.694, -0.128) if name != "knot" else Vector3(0, 1.790, -0.050)
	var on := func(az: float, el: float, up: float) -> Vector3:
		return c + Vector3(sin(az) * cos(el) * (0.083 + up), sin(el) * (0.097 + up), cos(az) * cos(el) * (0.100 + up))
	var lock := func(pts: Array, r: float, thick: float) -> void:
		var curve := Curve3D.new()
		for i in pts.size():
			var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) / 6.0
			curve.add_point(pts[i], -t, t)
		var n := 9
		var whole := curve.get_baked_length()
		for i in n:
			var a := curve.sample_baked(whole * i / n)
			var b := curve.sample_baked(whole * (i + 1) / n)
			var u0 := float(i) / n
			var u1 := float(i + 1) / n
			var w := func(u: float) -> float: return r * (sqrt(minf(u * 4.0 + 0.45, 1.0)) * (1.0 - pow(u, 3.0)) + 0.06)
			out.cone(Rig.HEAD, a, b, w.call(u0), w.call(u1), 0.003, false, ((a + b) * 0.5 - c).normalized(), thick)
	if back:
		for i in 26:
			var az := (i - 12.5) / 12.5 * 2.15 + rng.randf_range(-0.03, 0.03)
			var el0 := lerpf(0.50, 0.02, clampf(absf(az) - 0.6, 0.0, 1.0)) - maxf(absf(az) - 1.6, 0.0) * 0.9
			var p0: Vector3 = on.call(az, el0, 0.001)
			var pts := [p0]
			for k in range(1, 5):
				var u := k / 5.0
				var q := p0.lerp(tie, u)
				q = c + (q - c).normalized() * lerpf(0.103, 0.118, sin(u * PI)) * Vector3(0.90, 1.0, 1.03)
				pts.append(q + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * 0.002)
			pts.append(tie)
			lock.call(pts, rng.randf_range(0.0135, 0.018), 1.5)
		for s: float in [-1.0, 1.0]:  # strands that escaped at the temples
			for k in 2:
				var a: Vector3 = on.call(s * (0.72 + k * 0.20), 0.42 - k * 0.2, 0.002)
				lock.call([a, a + Vector3(0.012 * s, -0.022, 0.012), a + Vector3(0.017 * s, -0.060, 0.012 - k * 0.006), a + Vector3(0.010 * s, -0.105 + k * 0.03, 0.006)], 0.0068, 1.4)
	else:
		var long := name == "bob"
		var crown := c + Vector3(0.012, 0.100, -0.030)
		for ring in 3:
			var n: int = [9, 13, 17][ring]
			for i in n:
				var az := TAU * (i + 0.5 * ring + rng.randf_range(-0.2, 0.2)) / n
				var el: float = [1.05, 0.62, 0.22][ring] + rng.randf_range(-0.06, 0.06)
				var ahead := cos(az)
				if ring == 2 and ahead > 0.45: continue
				var p0: Vector3 = on.call(az, el, 0.003)
				var out_ := (p0 - c) * Vector3(1, 0.15, 1)
				out_ = out_.normalized()
				var l := (0.085 if ring < 2 else 0.060) * rng.randf_range(0.85, 1.15)
				var drop := 1.0
				if long:
					l = [0.115, 0.135, 0.115][ring] * rng.randf_range(0.93, 1.07) * (0.50 if ahead > 0.62 else 1.0)
				elif ahead > 0.45: l *= 0.55
				elif ring == 2: drop = 1.3
				var swirl := Vector3(-out_.z, 0, out_.x) * (0.034 if not long else 0.008) * rng.randf_range(0.7, 1.2)
				var start: Vector3 = p0.lerp(crown, 0.35 if ring == 0 else 0.12)
				start = c + (start - c).normalized() * maxf((start - c).length(), 0.088)
				var p1 := p0 + out_ * 0.016 + Vector3(0, -l * 0.28 * drop, 0) + swirl * 0.4
				var p2 := p0 + out_ * (0.020 if not long else 0.014) + Vector3(0, -l * 0.68 * drop, 0) + swirl
				var p3 := p0 + out_ * (0.026 if not long else 0.002) + Vector3(0, -l * drop, 0) + swirl * 1.5
				lock.call([start, p0 + out_ * 0.006, p1, p2, p3], rng.randf_range(0.021, 0.027) if ring < 2 else rng.randf_range(0.016, 0.021), 1.9)
	match name:
		"tail": _rope(out, [tie, tie + Vector3(0, 0.004, -0.030), Vector3(0, 1.640, -0.180), Vector3(0, 1.560, -0.185), Vector3(0, 1.480, -0.172), Vector3(0, 1.425, -0.160)], [0.016, 0.022, 0.033, 0.034, 0.024, 0.004], rng, 7)
		"braid":
			var y := 1.672
			for i in 11:
				var u := i / 10.0
				var r := lerpf(0.0235, 0.012, u)
				for s: float in [-1.0, 1.0]:
					out.ell(Rig.HAIR1 if u < 0.4 else Rig.HAIR2, Vector3(s * r * 0.42, y - (0.0 if s > 0 else r * 0.55), -0.140 - sin(u * PI) * 0.016), Vector3(r * 0.86, r * 0.62, r * 0.90), 0.003, false, Basis(Vector3.BACK, s * 0.75))
				y -= r * 1.12
			out.cone(Rig.HAIR2, Vector3(0, y, -0.140), Vector3(0, y - 0.045, -0.138), 0.012, 0.003, 0.004)
		"knot":
			for i in 7:
				var a := i * TAU / 7
				out.ell(Rig.HEAD, tie + Vector3(cos(a) * 0.014, 0.016 + 0.004 * (i % 2), sin(a) * 0.014), Vector3(0.018, 0.024, 0.014), 0.003, false, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.45))
	return out

## Coils, ropes and a crest, which grow differently from combed locks.
static func _hair2(name: String, rng: RandomNumberGenerator) -> Sculpt.Field:
	var c := Vector3(0, 1.672, -0.020)
	var cap := F.new()
	cap.ell(Rig.HEAD, c + Vector3(0, 0.006, -0.004), Vector3(0.0855, 0.0985, 0.1015), 0.01)
	var out := F.new()
	var on := func(d: Vector3, up: float) -> Vector3: return c + d * Vector3(0.083 + up, 0.097 + up, 0.100 + up)
	# low enough at the sides and nape, clear of the brow and ears
	var line := func(d: Vector3) -> float: return lerpf(-0.42 if absf(d.x) < 0.62 else 0.02, 0.50, smoothstep(0.10, 0.52, d.z))
	if name == "crest":
		for i in 46:
			var u := i / 45.0
			var a := lerpf(0.95, -2.05, u)  # brow, over the crown, to the nape
			for s: float in [-1.0, 0.0, 1.0]:
				var d := Vector3(s * 0.13, cos(a - 0.0), sin(a)).normalized()
				var p: Vector3 = on.call(d, -0.004)
				var tall := lerpf(0.052, 0.024, u) * (1.0 + 0.18 * sin(i * 2.3 + s)) * (1.0 if s == 0.0 else 0.82)
				var lean := Vector3(s * 0.006 + rng.randf_range(-1, 1) * 0.004, 0.0, -0.020)
				out.cone(Rig.HEAD, p, p + d * tall + lean, 0.0125, 0.0028, 0.005)
		return out
	cap.clip = func(p: Vector3) -> float: return (c.y + float(line.call((p - c).normalized())) * 0.097) - p.y
	cap.clip_k = 0.012
	out.base = cap
	var n := 190 if name == "curls" else 74
	for i in n:
		var y := 1.0 - (i + 0.5) / n * 1.62
		var az := i * 2.39996
		var d := Vector3(sin(az) * sqrt(1.0 - y * y), y, cos(az) * sqrt(1.0 - y * y))
		if d.y < line.call(d) + 0.04: continue
		if name == "curls":
			var r := rng.randf_range(0.0135, 0.0185)
			var p: Vector3 = on.call(d, 0.013 + rng.randf_range(0.0, 0.007))
			out.ell(Rig.HEAD, p, Vector3(r, r * 0.86, r), 0.0035, false, Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)))
		else:  # ropes that fall from the crown and part around the face
			var p: Vector3 = on.call(d, 0.004)
			var flat := Vector3(d.x, 0, d.z - 0.12).normalized()
			if flat.z > 0.35: flat = Vector3(signf(d.x + 0.0001) * 0.95, 0, 0.28).normalized()
			var far := 0.108 + rng.randf_range(-0.004, 0.008)
			var q := Vector3(flat.x * (far - 0.012), 1.652, flat.z * far - 0.022)
			var low := rng.randf_range(1.500, 1.535) if flat.z < 0.4 else 1.545
			var pts := [p, (c + ((p + q) * 0.5 - c).normalized() * 0.121), q, Vector3(q.x * 1.03, 1.590, q.z * 1.02), Vector3(q.x * 1.0, low, q.z)]
			for k in 4:
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[k + 1]
				for j in 4:
					var m0 := a.lerp(b, j / 4.0)
					var m1 := a.lerp(b, (j + 1) / 4.0)
					out.cone(Rig.HEAD, m0, m1, 0.0086, 0.0074 if k < 3 or j < 3 else 0.0050, 0.0012)
	return out

static func _rope(f: Sculpt.Field, pts: Array, radii: Array, rng: RandomNumberGenerator, strands: int) -> void:
	for s in strands:
		var a := TAU * s / strands
		var off := Vector3(cos(a), 0, sin(a))
		for i in pts.size() - 1:
			var r0: float = radii[i]
			var r1: float = radii[i + 1]
			var j := rng.randf_range(0.9, 1.1)
			f.cone(Rig.HEAD if i == 0 else Rig.HAIR1 if i < 3 else Rig.HAIR2, pts[i] + off * r0 * 0.55, pts[i + 1] + off * r1 * 0.6 * j, r0 * 0.52, r1 * 0.50, 0.003)

## Negative where every style covers the scalp, so the skin beneath can draw in.
static func scalp(p: Vector3) -> float:
	return lerpf(1.665, 1.730, smoothstep(-0.005, 0.050, p.z)) - p.y

static func beard(style := "beard") -> Sculpt.Field:
	var b := body(0)
	var f := F.new()
	if style == "moustache" or style == "long_beard":
		both(func(s: float, _b: int) -> void:
			for i in 3:  # combed out from under the nose
				var o := Vector3(0, -0.0022 * i, 0.0010 - 0.0012 * i)
				f.cone(Rig.HEAD, Vector3(0.0020 * s, 1.5925, 0.0975) + o, Vector3(0.0170 * s, 1.5885, 0.0945) + o, 0.0040, 0.0044, 0.0015)
				f.cone(Rig.HEAD, Vector3(0.0170 * s, 1.5885, 0.0945) + o, Vector3((0.0330 + i * 0.001) * s, 1.5740 - i * 0.004, 0.0800) + o, 0.0044, 0.0014, 0.0015))
		if style == "moustache":
			return f
		var full := f
		f = F.new()
		f.base = beard()
		f.prims.append_array(full.prims)
		for i in 15:
			var x := (i - 7) / 7.0
			var y := 1.560 + 0.030 * x * x
			var z := 0.082 - 0.034 * x * x
			var a := Vector3(x * 0.050, y, z)
			var m := Vector3(x * 0.042, 1.515 + 0.012 * x * x, 0.094 - 0.022 * x * x)
			var e := Vector3(x * 0.014 + sin(i * 4.0) * 0.003, 1.452 + 0.030 * x * x, 0.098)
			f.cone(Rig.HEAD, a, m, 0.0105, 0.0120, 0.003)
			f.cone(Rig.HEAD, m, e, 0.0120, 0.0028, 0.003)
		return f
	f.base = b
	var edge := func(p: Vector3) -> float:
		var top := lerpf(1.650, 1.596, smoothstep(0.0, 0.050, p.z)) if absf(p.x) > 0.030 else 1.5965
		var mouth := 0.0125 - (Vector2(p.x * 0.52, p.y - 1.5752)).length() if p.z > 0.05 else -1.0
		var cheek := (p.z - 0.055) * 0.5 + (p.y - 1.592) - 0.02 if absf(p.x) > 0.026 else -1.0
		return maxf(maxf(maxf(p.y - top, 1.515 - p.y - maxf(p.z, 0.0) * 0.1), maxf(mouth, cheek)), maxf(-0.006 - p.z, p.y - 1.70))
	f.clip = edge
	f.grow_f = func(p: Vector3) -> float:  # thin at the edges, fuller under the chin
		return lerpf(0.0004, 0.0058, smoothstep(0.0, 0.020, -float(edge.call(p)))) + 0.0010 * sin(p.x * 420.0 + p.y * 60.0) + 0.006 * smoothstep(1.556, 1.530, p.y) * smoothstep(0.0, 0.06, p.z)
	return f

# ---------------------------------------------------------------- things to wear
# Each part: [field, colour, kind].  Kinds: 1 linen, 2 leather, 3 fur, 4 iron, 5 cord.

const LINEN := Color(0.80, 0.72, 0.56)
const HIDE := Color(0.45, 0.33, 0.23)
const DARK := Color(0.30, 0.20, 0.13)
const FUR := Color(0.70, 0.60, 0.46)
const IRON := Color(0.46, 0.47, 0.50)
const CORD := Color(0.62, 0.50, 0.32)

static func shell(base: Sculpt.Field, grow: Variant, clip: Callable, k := 0.004) -> Sculpt.Field:
	var f := F.new()
	f.base = base
	if grow is Callable: f.grow_f = grow
	else: f.grow = grow
	f.clip = clip
	f.clip_k = k
	return f

## Distance along the arm from the shoulder, or -1 on the trunk.
static func along(build: int, p: Vector3) -> float:
	var o := Rig.shoulder(build)
	return (Vector2(absf(p.x), p.y) - Vector2(o.x, o.y)).dot(Vector2(sin(Rig.ARM_OUT), -cos(Rig.ARM_OUT)))

static func on_arm(build: int, p: Vector3) -> bool:
	return absf(p.x) > Rig.shoulder(build).x + (1.385 - p.y) * 0.42 and p.y > 0.60

## Trunk between two heights with sleeves of a length and a round neckline.
static func top_clip(build: int, hem: float, sleeve: float, neck := 0.078, neck_y := 1.480) -> Callable:
	return func(p: Vector3) -> float:
		var e := maxf(hem - p.y, p.y - 1.50)
		e = maxf(e, neck - ((p - Vector3(0, neck_y, 0.012)) * Vector3(1.0, 1.0, 0.95)).length())
		if on_arm(build, p): e = maxf(e, along(build, p) - sleeve)
		return e

static func leg_clip(top: float, bottom: float) -> Callable:
	return func(p: Vector3) -> float: return maxf(maxf(p.y - top, bottom - p.y), maxf(absf(p.x) - 0.26, _part(p)))

static func _wrinkle(p: Vector3, a: float) -> float:
	return a * (sin(p.y * 95.0 + sin(p.x * 31.0) * 2.0 + p.z * 24.0) * 0.6 + sin(p.y * 47.0 - p.x * 38.0 + p.z * 29.0) * 0.6)

static func underwear(build: int, b: Sculpt.Field) -> Dictionary:
	var out := {"legs": [], "body": []}
	var shorts := shell(b, func(p: Vector3) -> float: return 0.0052 + 0.004 * smoothstep(0.86, 0.76, p.y) + _wrinkle(p, 0.0007), leg_clip(1.000, 0.735))
	out.legs = [[shorts, LINEN, 1], [shell(shorts, 0.0028, leg_clip(1.002, 0.976)), CORD, 5], [shell(shorts, 0.0018, leg_clip(0.747, 0.7345)), LINEN * 0.86, 1]]
	if build == 1:  # a plain bound chest wrap
		var wrap := shell(b, func(p: Vector3) -> float: return 0.0052 + 0.0011 * absf(sin(p.y * 110.0 + p.x * 9.0)), func(p: Vector3) -> float:
			return maxf(maxf(p.y - 1.338 - absf(p.x) * 0.06, 1.185 - p.y), absf(p.x) - 0.139), 0.006)
		wrap.prims = []
		out.body = [[wrap, LINEN, 1]]
	return out

## id -> [parts, cover(p): negative where the body is hidden]
static func garment(id: String, build: int, b: Sculpt.Field) -> Array:
	var m := build == 0
	match id:
		"flax_shirt", "hide_jerkin", "iron_cuirass":
			return _top(id, build, b, m)
		"flax_trousers", "hide_trousers", "iron_greaves":
			return _bottom(id, b)
		"foot_wraps", "hide_boots":
			return _shoes(id, b)
		"fur_hood", "iron_helm":
			return _hat(id, b)
	return []

static func _loose(b: Sculpt.Field, m: bool, flare: float) -> Sculpt.Field:
	var f := F.new()
	f.base = b
	f.grow = 0.0
	var w := 0.0 if m else -0.014
	f.ell(-1, Vector3(0, 1.12, 0.0), Vector3(0.136 + w, 0.22, 0.102 + w * 0.5), 0.05)
	f.ell(-1, Vector3(0, 1.285, 0.012), Vector3(0.142, 0.12, 0.092) if m else Vector3(0.124, 0.11, 0.100), 0.05)
	f.ell(-1, Vector3(0, 0.90, 0.0), Vector3(0.158 + flare, 0.17, 0.118 + flare), 0.05)
	return f

static func _top(id: String, build: int, b: Sculpt.Field, m: bool) -> Array:
	var parts := []
	if id == "flax_shirt":
		var c := top_clip(build, 0.850, 0.215)
		var s := shell(_loose(b, m, 0.012), func(p: Vector3) -> float:
			var t := along(build, p) if on_arm(build, p) else 0.0
			return 0.0085 - 0.0035 * smoothstep(0.0, 0.03, t) + smoothstep(0.05, 0.215, t) * 0.014 + _wrinkle(p, 0.0016), c)
		parts = [[s, LINEN * Color(1.02, 1.0, 0.94), 1],
			[shell(s, 0.0022, func(p: Vector3) -> float: return maxf(c.call(p), minf(p.y - 0.862, ((p - Vector3(0, 1.480, 0.012)) * Vector3(1, 1, 0.95)).length() - 0.090))), LINEN * 0.82, 1],
			[_belt(s, 1.000, 0.017), DARK, 2]]
		return [parts, c]
	if id == "hide_jerkin":
		var c0 := top_clip(build, 0.86, 0.250)
		var under := shell(b, func(p: Vector3) -> float: return 0.0072 + smoothstep(0.08, 0.25, along(build, p) if on_arm(build, p) else 0.0) * 0.009 + _wrinkle(p, 0.0012), c0)
		var c := func(p: Vector3) -> float:
			var e := maxf(0.815 - p.y, p.y - 1.47)
			e = maxf(e, 0.088 - ((p - Vector3(0, 1.478, 0.018)) * Vector3(1.0, 0.9, 0.9)).length())
			if p.z > 0.0: e = maxf(e, 0.010 + maxf(p.y - 1.27, 0.0) * 0.16 + maxf(1.00 - p.y, 0.0) * 0.10 - absf(p.x))  # laced open front
			if on_arm(build, p): e = maxf(e, along(build, p) - 0.055)
			return e
		under.clip = func(p: Vector3) -> float: return maxf(c0.call(p), -0.030 - c.call(p))  # only where it shows
		var j := shell(_loose(b, m, 0.016), func(p: Vector3) -> float: return 0.0165 + _wrinkle(p, 0.0006), c, 0.006)
		var trim := shell(j, 0.0085, func(p: Vector3) -> float: return maxf(c.call(p) - 0.006, minf(p.y - 0.838, 0.036 - along(build, p) if on_arm(build, p) else 1.0)), 0.008)
		trim.grow_f = func(p: Vector3) -> float: return 0.0085 + 0.0035 * sin(p.x * 260.0) * sin(p.y * 300.0 + p.z * 250.0)
		var lace := F.new()
		for i in 5:
			var y := 1.05 + i * 0.045
			for s: float in [-1.0, 1.0]:
				lace.cone(-1, Vector3(-0.026 * s, y, 0.0), Vector3(0.026 * s, y + 0.040, 0.0), 0.0032, 0.0032, 0.002)
		parts = [[under, LINEN * 0.92, 1], [j, HIDE, 2], [trim, FUR, 3], [_onto(lace, j, b), CORD, 5], [_belt(j, 0.995, 0.021), DARK, 2]]
		return [parts, c0]
	var c0 := top_clip(build, 0.86, 0.290)
	var under := shell(b, func(p: Vector3) -> float: return 0.0078 + smoothstep(0.08, 0.25, along(build, p) if on_arm(build, p) else 0.0) * 0.006 + 0.0010 * sin(p.y * 240.0), c0)
	var cp := func(p: Vector3) -> float:
		var e := maxf(1.015 - p.y - absf(p.x) * 0.12, p.y - 1.46)
		e = maxf(e, 0.090 - ((p - Vector3(0, 1.482, 0.014)) * Vector3(1.0, 0.95, 0.92)).length())
		if on_arm(build, p): e = maxf(e, along(build, p) + 0.022)
		return e
	under.clip = func(p: Vector3) -> float: return maxf(c0.call(p), -0.034 - cp.call(p))
	var bulk := F.new()
	bulk.base = b
	bulk.ell(-1, Vector3(0, 1.225, 0.004), Vector3(0.158, 0.23, 0.118) if m else Vector3(0.144, 0.23, 0.114), 0.03)
	var plate := shell(bulk, 0.0165, cp, 0.006)
	var ridge := shell(plate, 0.0050, func(p: Vector3) -> float: return maxf(cp.call(p) - 0.002, minf(p.y - 1.040 + absf(p.x) * 0.12, minf(absf(p.x) - 0.007 if p.z > 0.0 else 1.0, 0.108 - ((p - Vector3(0, 1.482, 0.014)) * Vector3(1.0, 0.95, 0.92)).length()))), 0.005)
	parts = [[under, DARK * 1.15, 2], [plate, IRON, 4], [ridge, IRON * 0.80, 4], [_belt(shell(_loose(b, m, 0.004), 0.013, top_clip(build, 0.86, 0.05)), 0.985, 0.024), DARK, 2]]
	for lame in 3:  # pauldrons in overlapping plates
		var y0 := -0.050 + lame * 0.040
		var sh := shell(b, 0.0300 - lame * 0.0040, func(p: Vector3) -> float: return maxf(maxf(y0 - along(build, p), along(build, p) - y0 - 0.056), 0.145 - absf(p.x) if m else 0.122 - absf(p.x)) if p.y > 1.2 else 1.0, 0.006)
		parts.append([sh, IRON * (1.0 - lame * 0.05), 4])
	var tass := shell(_loose(b, m, 0.022), 0.0150, func(p: Vector3) -> float: return maxf(maxf(p.y - 0.968, 0.835 - p.y), maxf(0.012 - absf(p.x), absf(p.x) - 0.26)), 0.006)
	parts.append([tass, IRON * 0.92, 4])
	return [parts, c0]

static func _belt(f: Sculpt.Field, y: float, half: float) -> Sculpt.Field:
	return shell(f, 0.0055, func(p: Vector3) -> float: return maxf(absf(p.y - y) - half, absf(p.x) - 0.22), 0.004)

## Presses flat drawn pieces onto the front of a garment.
static func _onto(piece: Sculpt.Field, over: Sculpt.Field, _b: Sculpt.Field) -> Sculpt.Field:
	var f := F.new()
	for q in piece.prims:
		var pts := []
		for e: Vector3 in [q.a, q.a + q.ba]:
			var z := 0.20
			for i in 60:  # march in from the front
				var p := Vector3(e.x, e.y, z)
				var d := over.at(p, over.cull(p, 0.02))
				if d < 0.001: break
				z -= maxf(d * 0.7, 0.0008)
				if z < 0.05: break
			pts.append(Vector3(e.x, e.y, maxf(z, 0.05) + 0.001))
		f.cone(-1, pts[0], pts[1], q.r1, q.r2, 0.002)
	return f

static func _bottom(id: String, b: Sculpt.Field) -> Array:
	if id == "flax_trousers":
		var c := leg_clip(1.012, 0.300)
		var t := shell(b, func(p: Vector3) -> float: return 0.0075 + 0.014 * smoothstep(0.90, 0.72, p.y) * smoothstep(0.30, 0.42, p.y) + 0.006 * smoothstep(0.62, 0.45, p.y) + _wrinkle(p, 0.0017), c)
		return [[[t, LINEN * Color(0.74, 0.68, 0.60), 1], [shell(t, 0.0035, leg_clip(0.332, 0.296)), LINEN * Color(0.62, 0.56, 0.50), 1], [shell(t, 0.003, leg_clip(1.014, 0.985)), CORD, 5]], c]
	if id == "hide_trousers":
		var c := leg_clip(1.012, 0.130)
		var t := shell(b, func(p: Vector3) -> float: return 0.0080 + 0.007 * smoothstep(0.90, 0.72, p.y) * smoothstep(0.20, 0.42, p.y) + _wrinkle(p, 0.0009), c)
		var patch := shell(t, 0.0042, func(p: Vector3) -> float: return maxf((Vector3(absf(p.x) - 0.088, (p.y - 0.500) * 0.78, 0.0)).length() - 0.052, 0.012 - p.z), 0.005)
		return [[[t, HIDE * 0.82, 2], [patch, HIDE * 1.18, 2], [shell(t, 0.0035, leg_clip(1.014, 0.982)), DARK, 2]], c]
	var c := leg_clip(1.012, 0.120)
	var t := shell(b, func(p: Vector3) -> float: return 0.0075 + 0.0009 * sin(p.y * 240.0), c)
	var front := func(p: Vector3) -> float: return -0.030 - p.z
	var cuisse := shell(b, 0.0200, func(p: Vector3) -> float: return maxf(maxf(p.y - 0.800, 0.560 - p.y), maxf(front.call(p), 0.040 - absf(p.x))), 0.006)
	var knee := shell(b, func(p: Vector3) -> float: return 0.0230 + 0.010 * smoothstep(0.05, 0.0, absf(p.y - 0.502)), func(p: Vector3) -> float: return maxf(absf(p.y - 0.502) - 0.050, maxf(-0.004 - p.z, 0.040 - absf(p.x))), 0.006)
	var shin := shell(b, func(p: Vector3) -> float: return 0.0185 + 0.004 * smoothstep(0.012, 0.0, absf(absf(p.x) - 0.088)), func(p: Vector3) -> float: return maxf(maxf(p.y - 0.462, 0.125 - p.y), front.call(p)), 0.006)
	return [[[t, DARK * 1.15, 2], [cuisse, IRON, 4], [knee, IRON * 0.85, 4], [shin, IRON, 4]], c]

static func _shoes(id: String, b: Sculpt.Field) -> Array:
	if id == "foot_wraps":
		var c := func(p: Vector3) -> float: return maxf(p.y - 0.215, p.z - 0.118 + p.y * 0.1)
		var w := shell(b, func(p: Vector3) -> float: return 0.0042 + 0.0026 * absf(sin(p.y * 105.0 + p.z * 60.0 + p.x * 12.0)), c)
		var sole := F.new()
		both(func(s: float, _b: int) -> void:
			sole.ell(-1, Vector3(0.087 * s, 0.004, -0.030), Vector3(0.042, 0.010, 0.062), 0.03)
			sole.ell(-1, Vector3(0.094 * s, 0.004, 0.085), Vector3(0.053, 0.010, 0.090), 0.05))
		return [[[w, LINEN * 0.88, 1], [sole, HIDE * 0.8, 2]], c]
	var c := func(p: Vector3) -> float: return p.y - 0.330
	var full := F.new()
	full.base = b
	both(func(s: float, _b: int) -> void:
		full.ell(-1, Vector3(0.094 * s, 0.030, 0.104), Vector3(0.050, 0.036, 0.060), 0.03))
	var boot := shell(full, func(p: Vector3) -> float: return 0.0100 + 0.006 * smoothstep(0.18, 0.33, p.y) + _wrinkle(p, 0.0010) * smoothstep(0.24, 0.12, p.y), c)
	var cuff := shell(boot, func(p: Vector3) -> float: return 0.0075 + 0.0035 * sin(p.x * 260.0) * sin(p.y * 300.0 + p.z * 250.0), leg_clip(0.338, 0.290), 0.010)
	var sole := shell(boot, 0.0045, func(p: Vector3) -> float: return p.y - 0.018)
	var strap := shell(boot, 0.0040, func(p: Vector3) -> float: return minf(absf(p.y - 0.115 + p.z * 0.25) - 0.010, absf(p.y - 0.205) - 0.010))
	return [[[boot, HIDE * 0.88, 2], [cuff, FUR, 3], [sole, DARK * 0.8, 2], [strap, DARK, 2]], c]

static func _hat(id: String, b: Sculpt.Field) -> Array:
	var dome := F.new()
	dome.base = b
	dome.ell(-1, Vector3(0, 1.672, -0.022), Vector3(0.092, 0.106, 0.112), 0.02)
	if id == "iron_helm":
		var c := func(p: Vector3) -> float:
			var e := lerpf(1.592, 1.694, smoothstep(0.030, 0.052, p.z)) - p.y
			if absf(p.x) < 0.0085 and p.z > 0.04: e = 1.622 - p.y  # nose guard
			return e
		var bowl := F.new()
		bowl.ell(-1, Vector3(0, 1.672, -0.018), Vector3(0.092, 0.110, 0.112), 0.02)
		var h := shell(bowl, 0.006, c, 0.005)
		var band := shell(bowl, 0.0095, func(p: Vector3) -> float: return maxf(c.call(p) - 0.002, minf(absf(p.x) - 0.009 if p.y > 1.69 else 1.0, p.y - lerpf(1.612, 1.714, smoothstep(0.030, 0.052, p.z)))), 0.004)
		return [[[h, IRON, 4], [band, IRON * 0.74, 4]], func(_p: Vector3) -> float: return 1.0]
	both(func(s: float, _b: int) -> void:
		dome.cone(-1, Vector3(0.055 * s, 1.60, -0.010), Vector3(0.050 * s, 1.520, 0.000), 0.050, 0.055, 0.04))
	dome.cone(-1, Vector3(0, 1.60, -0.040), Vector3(0, 1.470, -0.045), 0.085, 0.100, 0.04)
	var open := func(p: Vector3) -> float: return 1.0 - (Vector2(p.x / 0.066, (p.y - 1.622) / 0.092)).length() if p.z > 0.012 else -1.0
	var c := func(p: Vector3) -> float: return maxf(maxf(1.462 - p.y - absf(p.x) * 0.05, open.call(p) * 0.06), p.z - 0.092)
	var h := shell(dome, func(p: Vector3) -> float: return 0.010 + _wrinkle(p, 0.0007), c, 0.006)
	var rim := shell(h, func(p: Vector3) -> float: return 0.0095 + 0.004 * sin(p.x * 240.0) * sin(p.y * 260.0 + p.z * 210.0), func(p: Vector3) -> float: return maxf(c.call(p) - 0.006, minf(-0.28 - open.call(p) if p.z > 0.012 else 1.0, p.y - 1.482)), 0.010)
	return [[[h, HIDE * 0.95, 2], [rim, FUR, 3]], func(p: Vector3) -> float: return maxf(1.475 - p.y, 0.012 - maxf(open.call(p) * -0.06, 0.0)) if p.z < 0.012 else 1.0]
