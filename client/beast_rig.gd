class_name BeastRig
## Skeletons of everything that isn't a person, sharing one numbering so one set of tools serves
## all. Animals: five bones a front leg (blade, arm, forearm, cannon, hoof), four a hind leg.
## Upright ones use the people's numbering from Rig, at their own proportions.

enum { HIPS, SPINE, CHEST, NECK, HEAD }
enum { SCAP, UPPER, FORE, FCAN, FHOOF, THIGH, SHIN, HCAN, HHOOF, EAR }  # added to L or R
const L := 5
const R := 16
const TAIL1 := 27
const TAIL2 := 28
const NECK2 := 29
const JAW := 30
const COUNT := 32

const FOUR := {
	"deer": {HIPS: Vector3(0, 1.07, -0.42), SPINE: Vector3(0, 1.07, -0.12), CHEST: Vector3(0, 1.03, 0.22), NECK: Vector3(0, 1.10, 0.42), NECK2: Vector3(0, 1.33, 0.60), HEAD: Vector3(0, 1.60, 0.72), JAW: Vector3(0, 1.605, 0.79), TAIL1: Vector3(0, 1.13, -0.60), TAIL2: Vector3(0, 1.05, -0.66),
		"front": [Vector3(0.080, 1.13, 0.30), Vector3(0.115, 0.90, 0.44), Vector3(0.105, 0.73, 0.33), Vector3(0.100, 0.41, 0.36), Vector3(0.100, 0.115, 0.345)],
		"hind": [Vector3(0.085, 1.03, -0.42), Vector3(0.120, 0.76, -0.27), Vector3(0.100, 0.48, -0.56), Vector3(0.100, 0.115, -0.50)], "ear": Vector3(0.050, 1.70, 0.71)},
	"wolf": {HIPS: Vector3(0, 0.67, -0.385), SPINE: Vector3(0, 0.675, -0.09), CHEST: Vector3(0, 0.645, 0.22), NECK: Vector3(0, 0.715, 0.32), NECK2: Vector3(0, 0.780, 0.42), HEAD: Vector3(0, 0.894, 0.502), JAW: Vector3(0, 0.831, 0.532), TAIL1: Vector3(0, 0.70, -0.475), TAIL2: Vector3(0, 0.55, -0.590),
		"front": [Vector3(0.065, 0.72, 0.22), Vector3(0.085, 0.53, 0.34), Vector3(0.080, 0.405, 0.23), Vector3(0.080, 0.174, 0.258), Vector3(0.080, 0.056, 0.253)],
		"hind": [Vector3(0.070, 0.64, -0.385), Vector3(0.090, 0.455, -0.305), Vector3(0.080, 0.235, -0.462), Vector3(0.080, 0.056, -0.440)], "ear": Vector3(0.061, 0.934, 0.540)},
	"rimefang": {HIPS: Vector3(0, 0.74, -0.36), SPINE: Vector3(0, 0.74, -0.08), CHEST: Vector3(0, 0.71, 0.20), NECK: Vector3(0, 0.80, 0.34), NECK2: Vector3(0, 0.89, 0.47), HEAD: Vector3(0, 0.98, 0.58), JAW: Vector3(0, 0.930, 0.65), TAIL1: Vector3(0, 0.78, -0.50), TAIL2: Vector3(0, 0.64, -0.68),
		"front": [Vector3(0.065, 0.80, 0.20), Vector3(0.085, 0.61, 0.32), Vector3(0.080, 0.47, 0.21), Vector3(0.080, 0.20, 0.24), Vector3(0.080, 0.065, 0.235)],
		"hind": [Vector3(0.070, 0.71, -0.36), Vector3(0.090, 0.50, -0.24), Vector3(0.080, 0.27, -0.46), Vector3(0.080, 0.065, -0.41)], "ear": Vector3(0.052, 1.045, 0.56)},
	"boar": {HIPS: Vector3(0, 0.66, -0.40), SPINE: Vector3(0, 0.70, -0.08), CHEST: Vector3(0, 0.70, 0.22), NECK: Vector3(0, 0.72, 0.40), NECK2: Vector3(0, 0.70, 0.52), HEAD: Vector3(0, 0.66, 0.62), JAW: Vector3(0, 0.570, 0.70), TAIL1: Vector3(0, 0.74, -0.62), TAIL2: Vector3(0, 0.62, -0.67),
		"front": [Vector3(0.110, 0.76, 0.24), Vector3(0.145, 0.53, 0.35), Vector3(0.130, 0.40, 0.25), Vector3(0.125, 0.20, 0.28), Vector3(0.125, 0.070, 0.275)],
		"hind": [Vector3(0.100, 0.63, -0.40), Vector3(0.140, 0.45, -0.27), Vector3(0.125, 0.25, -0.45), Vector3(0.125, 0.070, -0.40)], "ear": Vector3(0.095, 0.78, 0.57)},
	"mirejaw": {HIPS: Vector3(0, 0.36, -0.50), SPINE: Vector3(0, 0.37, -0.10), CHEST: Vector3(0, 0.36, 0.34), NECK: Vector3(0, 0.36, 0.56), NECK2: Vector3(0, 0.365, 0.70), HEAD: Vector3(0, 0.375, 0.82), JAW: Vector3(0, 0.325, 0.84), TAIL1: Vector3(0, 0.33, -0.78), TAIL2: Vector3(0, 0.26, -1.28),
		"front": [Vector3(0.150, 0.40, 0.34), Vector3(0.215, 0.34, 0.45), Vector3(0.300, 0.265, 0.34), Vector3(0.335, 0.130, 0.39), Vector3(0.345, 0.045, 0.40)],
		"hind": [Vector3(0.165, 0.34, -0.50), Vector3(0.275, 0.275, -0.35), Vector3(0.330, 0.155, -0.54), Vector3(0.345, 0.045, -0.48)], "ear": Vector3(0.10, 0.42, 0.80)},
}
## Upright: heights and depths of the joints, then arm and leg lengths.
const TWO := {
	# a person's own bones
	"skeleton": {"hip": Vector3(0, 0.93, 0), "spine": Vector3(0, 1.03, -0.005), "chest": Vector3(0, 1.17, -0.012), "neck": Vector3(0, 1.445, -0.020), "head": Vector3(0, 1.545, -0.008), "jaw": Vector3(0, 1.605, 0.010), "ear": Vector3(0.08, 1.64, 0),
		"arm": Vector3(0.172, 1.398, -0.012), "ua": 0.29, "fa": 0.26, "leg": Vector3(0.088, 0.905, 0.0), "th": 0.415, "sh": 0.405},
	"soldier": {"hip": Vector3(0, 0.94, 0), "spine": Vector3(0, 1.045, -0.005), "chest": Vector3(0, 1.19, -0.012), "neck": Vector3(0, 1.465, -0.020), "head": Vector3(0, 1.565, -0.008), "jaw": Vector3(0, 1.605, 0.030), "ear": Vector3(0.08, 1.66, 0),
		"arm": Vector3(0.180, 1.415, -0.012), "ua": 0.285, "fa": 0.255, "leg": Vector3(0.090, 0.915, 0.0), "th": 0.415, "sh": 0.415},
	# a person's proportions made heavy: broad, long in the arm, short in the leg, small in the head
	"giant": {"hip": Vector3(0, 0.88, 0), "spine": Vector3(0, 0.995, -0.005), "chest": Vector3(0, 1.165, -0.012), "neck": Vector3(0, 1.480, 0.000), "head": Vector3(0, 1.555, 0.022), "jaw": Vector3(0, 1.600, 0.055), "ear": Vector3(0.08, 1.65, 0),
		"arm": Vector3(0.250, 1.425, -0.012), "ua": 0.315, "fa": 0.290, "leg": Vector3(0.118, 0.850, 0.0), "th": 0.380, "sh": 0.385},
	"cyclops": {"hip": Vector3(0, 0.86, 0), "spine": Vector3(0, 0.975, -0.005), "chest": Vector3(0, 1.150, -0.012), "neck": Vector3(0, 1.470, 0.020), "head": Vector3(0, 1.535, 0.050), "jaw": Vector3(0, 1.580, 0.080), "ear": Vector3(0.08, 1.63, 0),
		"arm": Vector3(0.262, 1.415, -0.008), "ua": 0.325, "fa": 0.300, "leg": Vector3(0.125, 0.830, 0.0), "th": 0.370, "sh": 0.375},
	# a knight: TAIL1 and TAIL2 are his cloak, NECK2 the cloth before his legs, and 31 the sword
	"warden": {"hip": Vector3(0, 1.10, 0), "spine": Vector3(0, 1.24, 0), "chest": Vector3(0, 1.46, 0), "neck": Vector3(0, 1.86, 0.01), "head": Vector3(0, 1.95, 0.03), "jaw": Vector3(0, 1.98, 0.06), "ear": Vector3(0, 1.72, -0.20),
		"arm": Vector3(0.300, 1.74, 0.0), "ua": 0.40, "fa": 0.38, "leg": Vector3(0.130, 1.04, 0.0), "th": 0.46, "sh": 0.47},
}
## How much larger than sculpted a body is in the world.
const SIZE := {"warden": 2.0, "rimefang": 2.7, "giant": 1.95, "cyclops": 2.0, "soldier": 1.08}

static func parent(kind: String, b: int) -> int:
	if TWO.has(kind):
		if kind == "warden":
			match b:
				TAIL1: return Rig.CHEST
				TAIL2: return TAIL1
				31: return -1
		if b in [TAIL1, TAIL2, JAW]: return Rig.HEAD  # ears and jaw
		if b in [NECK2, 31]: return Rig.HIPS
		return Rig.parent(b)
	match b:
		HIPS: return -1
		SPINE, TAIL1: return HIPS
		CHEST: return SPINE
		NECK: return CHEST
		NECK2: return NECK
		HEAD: return NECK2
		JAW: return HEAD
		TAIL2: return TAIL1
	if b >= TAIL1: return HIPS
	var side := L if b < R else R
	match b - side:
		SCAP: return CHEST
		THIGH: return HIPS
		EAR: return HEAD
		10: return HIPS
	return b - 1

static func arm(kind: String, s: float) -> Transform3D:
	var o: Vector3 = TWO[kind].arm
	return Transform3D(Basis(Vector3.BACK, Rig.ARM_OUT * s), Vector3(o.x * s, o.y, o.z))

## Where every bone stands in the sculpted pose.
static func rest(kind: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(COUNT)
	var at := func(b: int, p: Vector3) -> void: out[b] = Transform3D(Basis.IDENTITY, p)
	if FOUR.has(kind):
		var d: Dictionary = FOUR[kind]
		for b in COUNT: at.call(b, d[HIPS])
		for b: Variant in d:
			if b is int: at.call(b, d[b])
		for side: int in [L, R]:
			var m := Vector3(1.0 if side == L else -1.0, 1, 1)
			for i in 5: at.call(side + i, d.front[i] * m)
			for i in 4: at.call(side + THIGH + i, d.hind[i] * m)
			at.call(side + EAR, d.ear * m)
		return out
	var d: Dictionary = TWO[kind]
	for b in COUNT: at.call(b, d.hip)
	at.call(Rig.SPINE, d.spine); at.call(Rig.CHEST, d.chest); at.call(Rig.NECK, d.neck); at.call(Rig.HEAD, d.head)
	at.call(JAW, d.jaw); at.call(TAIL1, d.ear); at.call(TAIL2, d.ear * Vector3(-1, 1, 1))
	if kind == "warden":
		at.call(TAIL2, Vector3(0, 1.10, -0.26)); at.call(NECK2, Vector3(0, 1.10, 0.12)); at.call(31, Vector3.ZERO)
	for side: int in [L, R]:
		var s := 1.0 if side == L else -1.0
		at.call(side + Rig.CLAV, Vector3(d.arm.x * 0.4 * s, d.arm.y, d.arm.z))
		var a := arm(kind, s)
		var h: float = d.ua + d.fa
		for q: Array in [[Rig.UARM, 0.0], [Rig.FARM, d.ua], [Rig.HAND, h], [Rig.FING, h * 1.12], [Rig.TIP, h * 1.2], [Rig.THUMB, h * 1.06]]:
			out[side + q[0]] = Transform3D(a.basis, a * Vector3(0, -q[1], 0))
		var l: Vector3 = d.leg * Vector3(s, 1, 1)
		at.call(side + Rig.THIGH, l)
		at.call(side + Rig.SHIN, l - Vector3(0, d.th, 0))
		at.call(side + Rig.FOOT, l - Vector3(0, d.th + d.sh, 0))
		at.call(side + Rig.TOE, l - Vector3(0, d.th + d.sh + 0.04, -0.12))
	return out

static func skeleton(kind: String) -> Skeleton3D:
	var sk := Skeleton3D.new()
	var g := rest(kind)
	for b in COUNT: sk.add_bone("b%d" % b)
	for b in COUNT:
		var p := parent(kind, b)
		sk.set_bone_parent(b, p)
		sk.set_bone_rest(b, g[b] if p < 0 else g[p].affine_inverse() * g[b])
	sk.reset_bone_poses()
	return sk
