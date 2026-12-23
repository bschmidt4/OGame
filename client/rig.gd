class_name Rig
## The skeleton every person shares. Feet at the origin, facing +Z, arms held out 40 degrees.
## Bones are posed as if the arms hung straight down, so an identity pose is a relaxed stand.

enum { HIPS, SPINE, CHEST, NECK, HEAD }
enum { CLAV, UARM, FARM, HAND, FING, TIP, THUMB, THIGH, SHIN, FOOT, TOE }  ## add L or R
const L := 5
const R := 16
enum { HAIR1 = 27, HAIR2, CAPE1, CAPE2, CAPE3, COUNT }

const ARM_OUT := deg_to_rad(40.0)
const HIP_Y := 0.93
const THIGH_LEN := 0.41
const SHIN_LEN := 0.415
const UARM_LEN := 0.27
const FARM_LEN := 0.245

static func parent(b: int) -> int:
	match b:
		HIPS: return -1
		SPINE, CHEST, NECK, HEAD: return b - 1
		HAIR1: return HEAD
		CAPE1: return CHEST
		HAIR2, CAPE2, CAPE3: return b - 1
	var side := L if b < R else R
	match b - side:
		CLAV: return CHEST
		THIGH: return HIPS
		THUMB: return side + HAND
	return b - 1

static func shoulder(build: int) -> Vector3:
	return Vector3(0.172 if build == 0 else 0.150, 1.398 if build == 0 else 1.392, -0.012)

## Arm space (hanging, x outwards, z forwards) into the bind pose.
static func arm(build: int, s: float) -> Transform3D:
	var o := shoulder(build)
	return Transform3D(Basis(Vector3.BACK, ARM_OUT * s), Vector3(o.x * s, o.y, o.z))

## Global bind transform of every bone.
static func rest(build: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(COUNT)
	var at := func(b: int, p: Vector3) -> void: out[b] = Transform3D(Basis.IDENTITY, p)
	at.call(HIPS, Vector3(0, HIP_Y, 0))
	at.call(SPINE, Vector3(0, 1.03, -0.005))
	at.call(CHEST, Vector3(0, 1.17, -0.012))
	at.call(NECK, Vector3(0, 1.445, -0.020))
	at.call(HEAD, Vector3(0, 1.545, -0.008))
	at.call(HAIR1, Vector3(0, 1.690, -0.125))
	at.call(HAIR2, Vector3(0, 1.580, -0.150))
	at.call(CAPE1, Vector3(0, 1.400, -0.100))
	at.call(CAPE2, Vector3(0, 1.080, -0.140))
	at.call(CAPE3, Vector3(0, 0.790, -0.160))
	for side: int in [L, R]:
		var s := 1.0 if side == L else -1.0
		at.call(side + CLAV, Vector3(0.022 * s, 1.415, -0.010))
		var a := arm(build, s)
		for q: Array in [[UARM, Vector3.ZERO], [FARM, Vector3(0, -UARM_LEN, 0)], [HAND, Vector3(0, -UARM_LEN - FARM_LEN, 0)], [FING, Vector3(0, -0.608, 0)], [TIP, Vector3(-0.004 * s, -0.645, 0)], [THUMB, Vector3(0, -0.540, 0.026)]]:
			out[side + q[0]] = Transform3D(a.basis, a * (q[1] as Vector3))
		at.call(side + THIGH, Vector3(0.088 * s, 0.910, 0.0))
		at.call(side + SHIN, Vector3(0.088 * s, 0.910 - THIGH_LEN, 0.0))
		at.call(side + FOOT, Vector3(0.088 * s, 0.910 - THIGH_LEN - SHIN_LEN, 0.0))
		at.call(side + TOE, Vector3(0.094 * s, 0.022, 0.100))
	return out

static func skeleton(build: int) -> Skeleton3D:
	var sk := Skeleton3D.new()
	var g := rest(build)
	for b in COUNT:
		sk.add_bone("b%d" % b)
	for b in COUNT:
		var p := parent(b)
		sk.set_bone_parent(b, p)
		sk.set_bone_rest(b, g[b] if p < 0 else g[p].affine_inverse() * g[b])
	sk.reset_bone_poses()
	return sk
