class_name Creature
extends Node3D
## Wildlife and foes, seen through the server's snapshots. Bodies come from tools/beasts.gd and
## tools/art; the motion is worked out here. An animal's feet are Gait's business. Above them the
## trunk rides on whichever legs bear it, the head is held steady while the body moves, and tail,
## ears and neck trail behind on springs. Every blow has a clear wind-up, and a flinch follows one that lands.

const HIGH := {"deer": 2.55, "boar": 1.45, "wolf": 1.45, "mirejaw": 1.0, "grub": 1.95, "brute": 2.95, "sentinel": 2.95, "warden": 5.6, "rimefang": 3.6}

var kind := ""
var four := false
var sk: Skeleton3D
var mesh := MeshInstance3D.new()
var bar := Sprite3D.new()
var hp := 1.0
var slope := 0.0      ## how steep the ground is ahead, in radians
var act := 0           # 0 idle, 1 moving, 2 winding up, 3 reeling
var at: Array[Transform3D] = []
var phase := randf()
var clock := randf() * 60.0
var pace := 0.0
var wind := 0.0       # 0..1 while drawing back
var blow := 0.0       # 1..0 after letting go
var hurt := 0.0
var dying := -1.0
var graze := 0.0
var mood := 0.0
var last_yaw := 0.0
var lean := 0.0

# animals only
var gait: Gait
var ground := Callable()     ## how high the land is at a point of the scene; without it, level with the body
var prey := Vector3.INF      ## the person it is aware of, if any
var seat := Vector3.ZERO     ## where the body really is: the snapshots come in jerks, and it does not
var face := 0.0              ## and the way it faces
var flow := Vector3.ZERO     ## its velocity
var veer := 0.0              ## how fast it turns
var road := 0.0              ## how far it has run on the spot, when staged and never moved
var _roams := false
var _staged := 0
var _was := Vector3.INF
var _legs: Array[Leg] = []

var _add := {}  ## what a great foe does on top of walking: see Boss.WOLF

func _more(k: String) -> float: return _add.get(k, 0.0)

static var _mat: ShaderMaterial
static var _skin: ShaderMaterial
static var _coat: ShaderMaterial

func setup(k: String) -> void:
	kind = k
	four = BeastRig.FOUR.has(k)
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://client/shaders/creature.gdshader")
		_mat.set_shader_parameter("paint", Meshes.paint())
	at = BeastRig.rest(k)
	sk = BeastRig.skeleton(k)
	add_child(sk)
	mesh.mesh = load("res://client/people/%s.res" % k)
	if mesh.mesh.get_surface_count() > 1: # skin, and a coat of locks over it
		if _skin == null:
			_skin = _mat.duplicate()
			_skin.set_shader_parameter("coated", 1.0)
			_coat = ShaderMaterial.new()
			_coat.shader = preload("res://client/shaders/beast_fur.gdshader")
			_coat.set_shader_parameter("paint", Meshes.paint())
		mesh.set_surface_override_material(0, _skin)
		mesh.set_surface_override_material(1, _coat)
	else: mesh.material_override = _mat
	mesh.skin = sk.create_skin_from_rest_transforms()
	mesh.lod_bias = 2.0
	sk.add_child(mesh)
	mesh.skeleton = NodePath("..")
	var v := randf_range(0.86, 1.14)
	mesh.set_instance_shader_parameter("tint", Vector3(v, v * randf_range(0.95, 1.03), v * randf_range(0.90, 1.05)))
	if not four:
		var o: Vector3 = BeastRig.TWO[k].arm
		mesh.set_instance_shader_parameter("war", Vector4(o.y, o.x, 1.72 if k == "brute" else 1.0, BeastRig.TWO[k].head.y))
	sk.scale = Vector3.ONE * randf_range(0.94, 1.06)
	if four: _stand(sk.scale.x)
	bar.texture = _bar_tex()
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	bar.modulate = Color(0.95, 0.30, 0.28)
	bar.pixel_size = 0.018
	bar.position.y = HIGH[k]
	bar.visible = false
	add_child(bar)

static var _tex: ImageTexture
static func _bar_tex() -> ImageTexture:
	if _tex == null:
		var i := Image.create(56, 5, false, Image.FORMAT_RGBA8)
		i.fill(Color.WHITE)
		_tex = ImageTexture.create_from_image(i)
	return _tex

## The last blow landed: it falls, lies still, then drifts apart. Frees itself.
func fall() -> void:
	dying = 0.0
	bar.visible = false

func animate(dt: float, act_: int, speed: float, health: float) -> void:
	clock += dt
	if health < hp - 0.001:
		hurt = 1.0
	hp = health
	hurt = maxf(hurt - dt * 4.2, 0.0)
	if act == 2 and act_ < 2:
		blow = 1.0
	if act_ == 3:
		hurt = maxf(hurt, 0.85)
	act = act_
	wind = minf(wind + dt / Items.MOBS[kind].wind, 1.0) if act == 2 else move_toward(wind, 0.0, dt * 9.0)
	blow = maxf(blow - dt * 2.6, 0.0)
	pace = lerpf(pace, speed, 1.0 - exp(-dt * 8.0))
	if pace < 0.05: pace = 0.0
	if four: _ride(dt, speed)
	else:
		var turned := wrapf(global_rotation.y - last_yaw, -PI, PI) / maxf(dt, 0.001) if is_inside_tree() else 0.0
		last_yaw = global_rotation.y if is_inside_tree() else 0.0
		lean = lerpf(lean, clampf(turned * pace * 0.016, -0.22, 0.22), 1.0 - exp(-dt * 6.0))
		_two(dt)
	if dying >= 0.0:
		dying += dt
		if not four:
			var k := minf(dying / 0.55, 1.0)
			sk.rotation.z = k * k * 1.45
			sk.position.y = at[0].origin.y * 0.18 * sin(k * PI) + k * k * 0.10
		var still := 1.7 if four else 0.75
		mesh.set_instance_shader_parameter("fade", clampf(dying - still, 0.0, 1.0))
		if dying > still + 1.05:
			queue_free()
	elif not four:
		sk.rotation = Vector3(0, 0, -lean + sin(hurt * 14.0) * hurt * 0.10)
	mesh.set_instance_shader_parameter("flash", hurt * hurt)
	mesh.set_instance_shader_parameter("fury", wind)
	bar.visible = hp < 0.999 and dying < 0.0
	bar.scale.x = maxf(hp, 0.02)

func _rot(b: int, x: float, y := 0.0, z := 0.0) -> void:
	sk.set_bone_pose_rotation(b, Quaternion.from_euler(Vector3(x, y, z)))

static func _ang(v: Vector3) -> float: return atan2(v.z, v.y)
static func _dir(a: float) -> Vector3: return Vector3(0, cos(a), sin(a))

# ---------------------------------------------------------------- on four legs

## What it takes to pose one leg, worked out once.
class Leg:
	var front := false
	var side := 0       # BeastRig.L or R
	var s := 1.0        # 1 left, -1 right
	var a := 0          # its uppermost long bone; the rest follow
	var blade := Vector3.ZERO  # from the chest to the shoulder blade (forelegs)
	var joint := Vector3.ZERO  # from the blade or the hips to the long bone
	var foot := Vector3.ZERO   # the sculpted place of its last joint
	var shank := Vector3.ZERO  # the bone above the paw
	var aside := 0.0           # how far out the ankle hangs from the joint
	var l1 := 0.0
	var l2 := 0.0
	var a1 := 0.0
	var a2 := 0.0

enum { TAILX, TAILY, TIPX, TIPY, EARX, EARX2, GAZEX, GAZEY, SAG, KICKZ, KICKR, LIMP, SWAY, SPRINGS }
var _at := PackedFloat32Array()   # springs: where each is, and how fast it moves
var _by := PackedFloat32Array()
var _heel := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _tiptoe := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # how much further than usual a paw must tip for its leg to reach,
var _strain := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # and how much of that shows
var _graze := 0.0
var _hunt := 0.0
var _watch := 0.0
var _puff := 0.0      # out of breath
var _level := 0.0     # how far the ground beneath the feet is from where the server put it
var _low := 0.0       # how far the trunk must sink for the legs to reach the ground
var _side := 1.0      # which way it falls
enum { STAND, LOOK, SHAKE, STRETCH }
var _doing := STAND
var _for := 0.0       # how long it has been at it,
var _until := 1.0     # and will be
var _glance := Vector2.ZERO
var _next := 0.0

func _stand(size_: float) -> void:
	gait = Gait.new()
	gait.setup(kind, at, size_)
	_at.resize(SPRINGS)
	_by.resize(SPRINGS)
	_legs.clear()
	for i in 4:
		var l := Leg.new()
		l.front = i < 2
		l.side = BeastRig.L if i % 2 == 0 else BeastRig.R
		l.s = 1.0 if i % 2 == 0 else -1.0
		l.a = l.side + (BeastRig.UPPER if l.front else BeastRig.THIGH)
		l.blade = at[l.side].origin - at[BeastRig.CHEST].origin
		l.joint = at[l.a].origin - at[l.side if l.front else BeastRig.HIPS].origin
		l.foot = at[l.a + 3].origin
		l.shank = l.foot - at[l.a + 2].origin
		var v1 := at[l.a + 1].origin - at[l.a].origin
		var v2 := at[l.a + 2].origin - at[l.a + 1].origin
		l.aside = v1.x + v2.x
		v1.x = 0.0
		v2.x = 0.0
		l.l1 = v1.length()
		l.l2 = v2.length()
		l.a1 = _ang(v1)
		l.a2 = _ang(v2)
		_legs.append(l)

func _spring(i: int, goal: float, k: float, c: float, dt: float) -> float:
	var h := minf(dt, 0.04)
	_by[i] += ((goal - _at[i]) * k - _by[i] * c) * h
	_at[i] += _by[i] * h
	return _at[i]

## Works out where the body is and how it moves from what the network says: positions ten times a second,
## late or bunched. It is carried at an even speed, corrected a little each frame, and turns like something heavy.
func _follow(dt: float, speed: float, eased: bool) -> void:
	var ahead := Vector3(sin(rotation.y), 0, cos(rotation.y))
	var gap := position - _was
	if _was == Vector3.INF or gap.length() > maxf(1.6, speed * dt * 4.0):   # set down somewhere: new, or the scene's origin moved
		if _was == Vector3.INF:
			seat = position
			face = rotation.y
			flow = Vector3.ZERO
			gait.place(position, face, ground)
		else:
			seat += gap
			gait.shift(gap)
	elif gap.length_squared() > 1e-7 and not _roams:
		_roams = true
		seat -= ahead * road
		gait.shift(-ahead * road)
		road = 0.0
	if not _roams and speed > 0.0:
		_staged += 1
		if _staged > 4: road += speed * dt
	_was = position
	var here := position + ahead * road
	var a := 1.0 - exp(-dt * 9.0)
	flow = flow.rotated(Vector3.UP, veer * dt)   # what turns, turns its path too
	seat += flow * dt
	var off_ := here - seat
	seat += off_ * a
	flow += off_ * (a * a / (2.0 - a) / maxf(dt, 0.001))
	if not eased: seat = here
	elif seat.distance_to(here) > 0.45: seat = here + (seat - here).limit_length(0.45)
	seat.y = here.y
	var want := rotation.y if eased else rotation.y + sk.rotation.y
	if not eased:
		veer = lerpf(veer, wrapf(want - face, -PI, PI) / maxf(dt, 0.001), 1.0 - exp(-dt * 12.0))
		face = want
		return
	if gait.going > 0.5:   # a small difference between where it points and where it goes is only news arriving late
		var astray := wrapf(atan2(flow.x, flow.z) - want, -PI, PI)
		want += astray * smoothstep(0.8, 0.4, absf(astray)) * gait.going
	var b := 1.0 - exp(-dt * 8.0)
	face += veer * dt
	var round_ := wrapf(want - face, -PI, PI)
	face = wrapf(face + round_ * b, -PI, PI)
	veer += round_ * (b * b / (2.0 - b) / maxf(dt, 0.001))

## A beast of ordinary size: sets the body down where it is, tilted with the land and into the turn, or falling.
func _ride(dt: float, speed: float) -> void:
	_follow(dt, speed, true)
	var s := sk.scale.x
	var here := position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * road
	var b := gait.base
	var ease_ := 1.0 - exp(-dt * 8.0)
	slope = lerpf(slope, clampf(atan2(b[2] + b[3] - b[0] - b[1], 2.0 * (_legs[0].foot.z - _legs[2].foot.z) * s), -0.6, 0.6) * 0.9, ease_)
	_level = lerpf(_level, clampf((b[0] + b[1] + b[2] + b[3]) * 0.25 - here.y, -0.35, 0.35) * float(not gait.crawl), ease_)
	lean = lerpf(lean, clampf(veer * flow.length() * 0.030, -0.30, 0.30), 1.0 - exp(-dt * 6.0))
	var by := (seat - here).rotated(Vector3.UP, -rotation.y)
	sk.position = Vector3(by.x, _level, by.z)
	sk.rotation = Vector3(slope, wrapf(face - rotation.y, -PI, PI), -lean + _at[KICKR])
	if dying >= 0.0:  # the legs go, then it rolls onto its side
		if dying == 0.0: _side = -1.0 if veer > 0.0 or veer == 0.0 and randf() < 0.5 else 1.0
		var over := smoothstep(0.10, 0.62, dying)
		over = over * over * (1.0 + 0.10 * sin(clampf((dying - 0.55) * 9.0, 0.0, PI)))
		var h := gait.tall
		var q := Quaternion(Vector3.UP, sk.rotation.y) * Quaternion(Vector3.RIGHT, slope * (1.0 - over)) * Quaternion(Vector3.BACK, _side * over * 1.42)
		var mid := 0.72 * h   # the middle of the trunk, which ends up on the ground
		var drop := lerpf(mid, 0.47 * h, smoothstep(0.0, 0.34, dying))
		sk.quaternion = q
		sk.position += Vector3(0, lerpf(drop, 0.215 * h, over), 0) + Basis(Vector3.UP, sk.rotation.y).x * -_side * over * 0.22 * h - q * Vector3(0, mid, 0)
	_four(dt)

## What an animal does with itself while it stands about: mostly nothing, then a look round, a shake, a stretch.
func _idle(dt: float, busy: bool) -> void:
	mood -= dt
	if mood <= 0.0:
		mood = randf_range(2.5, 7.0)
		graze = 1.0 if not busy and randf() < (0.55 if kind != "wolf" else 0.25) else 0.0
		if not busy and graze == 0.0 and _doing <= LOOK:
			var luck := randf()
			_doing = SHAKE if luck < 0.14 else STRETCH if luck < 0.24 and kind == "wolf" else LOOK if luck < 0.75 else STAND
			_for = 0.0
			_until = 1.25 if _doing == SHAKE else 2.8 if _doing == STRETCH else mood
	if busy:
		graze = 0.0
		_glance = Vector2.ZERO
		if _doing != STAND: _for = maxf(_for, _until - 0.25)   # breaks off
	_for += dt
	if _for > _until: _doing = STAND
	_next -= dt
	if _next <= 0.0:   # heads turn quickly and then stay a while
		_next = randf_range(0.7, 2.6)
		if not busy: _glance = Vector2(randf_range(-0.12, 0.10), randf_range(-1.0, 1.0)) if _doing == LOOK else Vector2(randf_range(-0.06, 0.04), randf_range(-0.30, 0.30))

func _four(dt: float) -> void:
	var g := gait
	var s := sk.scale.x
	var h := g.tall / s     # height of the withers, as sculpted
	var boss := not _add.is_empty()
	var crawl := g.crawl
	var speed := pace if boss and not _roams else Vector2(flow.x, flow.z).length() if _roams else pace
	# whom it has seen, and what it makes of them
	var eye := Vector2.ZERO
	var hunts := false
	if prey != Vector3.INF and dying < 0.0:
		var d := prey - seat
		var far := Vector2(d.x, d.z).length()
		var to := wrapf(atan2(d.x, d.z) - face, -PI, PI)
		eye = Vector2(-atan2(d.y + 1.1 - h * s, maxf(far, 1.0)), clampf(to, -1.25, 1.25)) if absf(to) < 2.2 else Vector2.ZERO
		hunts = kind == "wolf" and far < 22.0 and absf(to) < 0.8 and (act != 0 or far < 7.0)
		_watch = move_toward(_watch, float(eye != Vector2.ZERO and (hunts or far < 26.0 and _doing <= LOOK and _graze < 0.3 and speed < 3.0)), dt * 3.0)
	else: _watch = move_toward(_watch, 0.0, dt * 3.0)
	_hunt = move_toward(_hunt, float(hunts), dt * 1.8)
	var stalk := _hunt * (1.0 - smoothstep(3.0, 4.6, speed)) * (1.0 - wind)
	g.rooted = _doing == STRETCH and _for < _until - 0.5
	g.step(dt, seat, face, flow if _roams else Vector3(sin(face), 0, cos(face)) * pace * (s if boss else 1.0), veer, stalk, ground)
	var going := g.going
	var walk := g.weight.x * going
	var trot := g.weight.y * going
	var run := g.weight.z * going
	_idle(dt, speed > 0.35 or act >= 2 or stalk > 0.3 or hurt > 0.2 or blow > 0.0 or boss or crawl or dying >= 0.0)
	_graze = lerpf(_graze, graze, 1.0 - exp(-dt * 2.6)) if not boss and not crawl else 0.0
	_puff = clampf(_puff + dt * (0.12 if run > 0.6 else -0.10), 0.0, 1.0)
	# feet, as the skeleton sees them, and how much weight each bears
	var into := (Transform3D(Basis(Vector3.UP, rotation.y), position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * road) * sk.transform).affine_inverse()
	var f: Array[Vector3] = [into * g.pad[0], into * g.pad[1], into * g.pad[2], into * g.pad[3]]
	var bear := Vector4.ZERO
	for i in 4:
		if g.air[i] < 0.0:
			var q := sin(PI * g.stood[i])
			bear[i] = q * q
	# the trunk: carried over the leg at a walk, sinking onto it at a trot, and coiling at a gallop
	var bounce := (walk * 0.010 - trot * 0.022 - run * 0.050) * h
	var fore := (bear.x + bear.y - g.duty) * bounce
	var hind := (bear.z + bear.w - g.duty) * bounce
	var arch := cos((g.phase - Gait.TOGETHER) * TAU) * run
	var long := at[BeastRig.CHEST].origin.z - at[BeastRig.HIPS].origin.z
	var w := g.phase * TAU
	var panting := _puff * (1.0 - going * 0.5)
	var breath := sin(clock * lerpf(1.9, 17.0, float(_puff > 0.35))) * lerpf(0.004, 0.0025, float(_puff > 0.35))
	var pitch := (hind - fore) / long - arch * 0.21
	var bend := arch * 0.35     # the loins, up and down
	var y := breath - (0.006 + 0.022 * going + 0.012 * trot + 0.020 * run) * h
	var z := 0.0
	var neck := 0.0
	var head := 0.0
	var jaw := 0.0
	var crouch := 0.0
	var shoulders := 0.0   # how far the blades stand above the back
	var ears := 0.0        # laid back
	var tail := 0.0        # raised
	var roll := 0.0
	var look := _glance.lerp(eye, _watch)
	var lunge := 0.0
	match kind:
		"deer":
			var alert := _watch * (1.0 - going)
			neck = _graze * 2.0 + run * 0.30 + trot * 0.06 - alert * 0.12
			head = -_graze * 0.90 + run * 0.05
			jaw = _graze * maxf(sin(clock * 9.0), 0.0) * 0.16
			crouch = _graze * 0.10
			pitch += _graze * 0.24
			tail = 0.9 * run + 0.5 * alert
			ears = 0.35 * run - 0.15 * alert
			look *= 1.0 - _graze
		"boar":
			neck = _graze * 0.34 + run * 0.14
			head = _graze * 0.10 + _graze * sin(clock * 5.0) * 0.05
			# lowers its tusks and scrapes the earth, then comes up through you
			neck += wind * 0.36 - blow * 0.80 * smoothstep(1.0, 0.75, blow)
			head += wind * 0.20 - blow * 0.35
			z += -wind * 0.16 + sin(blow * PI) * 0.30
			crouch += wind * 0.05
			tail = 1.2 * maxf(run, wind)
			ears = maxf(run * 0.5, wind * 0.8)
			look *= 0.4
		"mirejaw":  # rears its skull back, gapes, and snaps shut
			neck = -wind * 0.30 + blow * 0.10
			head = -wind * 0.28 + sin(clock * 0.5) * 0.02
			jaw = wind * 0.85 + smoothstep(1.0, 0.8, blow) * smoothstep(0.55, 0.8, blow) * 0.5 + maxf(sin(clock * 0.31) - 0.8, 0.0) * 2.0 * (1.0 - going)
			z += -wind * 0.18 + sin(blow * PI) * 0.55
			crouch += wind * 0.03 + 0.02 * (1.0 - going)
			tail = 0.10 * wind
			look *= 0.3
		"wolf":
			# travelling, the head goes low and level with the back; hunting, lower still, and the blades stand proud of it
			neck = 0.05 + walk * 0.60 + trot * 0.62 + run * 0.40 + stalk * 0.52 + _hunt * run * 0.10
			head = 0.04 + stalk * 0.04
			crouch = stalk * 0.055
			pitch += stalk * 0.05
			shoulders = stalk * 0.022
			tail = 0.10 * walk + 0.42 * trot + 0.85 * run + 0.28 * stalk
			ears = 0.35 * run * (1.0 - _hunt) - 0.12 * _watch
			jaw = maxf(run * 0.16, panting * (0.20 + 0.05 * sin(clock * 17.0)))
			if _graze > 0.01:   # nose to the ground, drawing in the scent in short breaths, from side to side
				neck += _graze * 1.62
				head -= _graze * 0.05
				pitch += _graze * 0.17
				crouch += _graze * 0.10
				look = look.lerp(Vector2(0.03 * sin(clock * 14.0) * maxf(sin(clock * 1.3), 0.0), sin(clock * 0.9) * 0.35), _graze)
			if wind > 0.0 or blow > 0.0:
				# gathers over its haunches with the head drawn in, drives off them, and the jaws close as the weight arrives
				var coil := smoothstep(0.0, 0.7, wind) * (1.0 - smoothstep(0.84, 1.0, wind))
				var spring := smoothstep(0.84, 1.0, wind)
				var past := 1.0 - blow if blow > 0.0 else 0.0
				lunge = spring * 0.35 if wind > 0.0 and act == 2 else (lerpf(0.35, 1.0, smoothstep(0.0, 0.30, past)) * (1.0 - smoothstep(0.45, 1.0, past)) if blow > 0.0 else 0.0)
				crouch += coil * 0.13 + spring * 0.05 * float(act == 2) + smoothstep(0.25, 0.5, past) * (1.0 - smoothstep(0.5, 1.0, past)) * 0.06
				z += -coil * 0.13 + lunge * 0.40
				pitch += coil * 0.07 - lunge * 0.07
				neck += coil * 0.42 + lunge * 0.55
				head += -coil * 0.10 - spring * 0.22 * float(act == 2) + smoothstep(0.1, 0.4, past) * (1.0 - smoothstep(0.5, 1.0, past)) * 0.35
				jaw = maxf(jaw, coil * 0.22 + (spring if act == 2 else 1.0 - smoothstep(0.10, 0.28, past)) * 0.95 * float(act == 2 or blow > 0.0))
				ears = maxf(ears, maxf(coil, lunge))
				tail += (coil + lunge) * 0.45
				look = look.lerp(eye, 1.0) * 0.6
		"rimefang":
			neck = 0.10 + run * 0.28 + walk * 0.12 + trot * 0.20
			head = -0.05 - run * 0.10
			jaw = run * 0.12
			tail = 0.55 * run + 0.25 * going + _more("tail")
			ears = 0.4 * run
	if boss:
		neck += _more("neck")
		head += _more("head")
		jaw += _more("jaw")
		crouch += _more("crouch")
		pitch += _more("pitch")
		z += _more("z") - hurt * 0.02
		y += _more("y")
		look = Vector2(0, _more("nyaw"))
	else:
		if hurt >= 0.84 and act == 3 or hurt > 0.98:   # struck: knocked back and askew, then it catches itself
			_by[KICKZ] = minf(_by[KICKZ], -1.5)
			_by[KICKR] += (3.0 if randf() < 0.5 else -3.0) * dt * 14.0
		z += _spring(KICKZ, 0.0, 95.0, 13.0, dt)
		_spring(KICKR, 0.0, 120.0, 12.0, dt)
		crouch += hurt * 0.05
		ears = maxf(ears, hurt)
		tail -= hurt * 0.5
		neck += hurt * 0.25
	var turn := 0.0
	if _doing == SHAKE and not boss:   # runs from the nose to the tail
		var e := smoothstep(0.0, 0.2, _for) * smoothstep(_until, _until - 0.35, _for)
		roll = e
		neck += e * 0.35
		crouch += e * 0.02
		ears = e * 0.4
	elif _doing == STRETCH and not boss:   # bows, forelegs out, and yawns
		var e := smoothstep(0.1, 0.9, _for) * smoothstep(_until, _until - 0.8, _for)
		if _for >= 0.05 and _for - dt < 0.05: for i in 2: g.leap(i, seat, face, 0.42 * h * s, 0.42 + 0.16 * i)
		pitch += e * 0.40
		crouch += e * 0.05
		z -= e * 0.13
		neck -= e * 0.30
		head -= e * 0.12
		jaw = maxf(jaw, smoothstep(0.9, 1.5, _for) * smoothstep(2.2, 1.8, _for) * 0.75)
		tail += e * 0.35
		look *= 1.0 - e
	if act == 2 and wind > 0.84 and kind == "wolf" and wind - dt / Items.MOBS[kind].wind <= 0.84:
		for i in 2: g.leap(i, seat, face, 0.46 * h * s, 0.17 + 0.05 * i)
	# lateral: hips and shoulders swing with the legs, and the spine follows the turn, neck first
	var limp := 0.0
	if dying >= 0.0 and not boss: limp = smoothstep(0.05, 0.55, dying)
	var gap := wrapf(rotation.y - face, -PI, PI) if not boss else 0.0
	var curl := clampf(veer * 0.075 + gap * 0.20, -0.36, 0.36) if not crawl else 0.0
	var sway := (walk + trot * 0.6) * (1.0 - limp)
	var hip_yaw := clampf((f[3].z - f[2].z) / h * 0.15, -0.14, 0.14) * sway
	var sho_yaw := clampf((f[1].z - f[0].z) / h * 0.13, -0.12, 0.12) * sway
	var shift := (bear.x - bear.y + bear.z - bear.w) * 0.008 * h * walk + _spring(SWAY, _glance.y * 0.018 * (1.0 - going) * float(not crawl), 9.0, 5.0, dt)
	var hip_roll := (bear.z - bear.w) * 0.05 * (walk + trot * 0.5)
	var snake := (sin(w) * 0.16 * going + sin(clock * 0.8) * 0.02) if crawl else 0.0   # a reptile walks with its whole back
	# never further from the ground than the legs reach
	var sag := _spring(SAG, _low, 260.0, 32.0, dt)
	y += lerpf(hind, 0.0, limp) - crouch - sag * (1.0 - limp)
	_shaking = roll
	pitch *= 1.0 - limp
	bend = bend * (1.0 - limp) + limp * 0.10
	var qh := Quaternion.from_euler(Vector3(pitch, hip_yaw - snake * 0.5, hip_roll + _rattle(2.6) * 0.10))
	var oh := at[0].origin + Vector3(shift, y, z + arch * 0.045 * h)
	sk.set_bone_pose_position(0, oh)
	sk.set_bone_pose_rotation(0, qh)
	var mid := (sho_yaw - hip_yaw) * 0.5 + curl * 0.5
	var qs := Quaternion.from_euler(Vector3(bend, mid + snake + _more("twist"), _rattle(2.0) * 0.10 - hip_roll * 0.5))
	var chest_pitch := -bend * 0.45 + breath * 1.5
	var qc := Quaternion.from_euler(Vector3(chest_pitch, mid + snake * 0.6, _rattle(1.2) * 0.16 - hip_roll * 0.5))
	var os := at[1].origin - at[0].origin - Vector3(0, 0, arch * 0.045 * h)
	sk.set_bone_pose_position(BeastRig.SPINE, os)
	sk.set_bone_pose_rotation(BeastRig.SPINE, qs)
	sk.set_bone_pose_rotation(BeastRig.CHEST, qc)
	var gs := qh * qs
	var gc := gs * qc
	var oc := oh + qh * os + gs * (at[2].origin - at[1].origin)
	# the head keeps its own counsel: what the chest does is taken out again along the neck
	var tilt := pitch + bend + chest_pitch
	neck += (oc.y - at[2].origin.y + crouch) / (0.36 * h) * 0.8 * going
	look.x = _spring(GAZEX, look.x, 130.0, 19.0, dt)
	look.y = _spring(GAZEY, clampf(look.y + curl * 1.1 + gap * 0.5, -1.35, 1.35), 120.0, 18.0, dt) if not boss else look.y
	var level := 0.75 if boss or kind == "boar" else 1.0
	if limp > 0.0:   # the neck goes last, and comes down a moment after the shoulders
		var drop := _spring(LIMP, smoothstep(0.35, 0.6, dying), 110.0, 13.0, dt)
		neck = lerpf(neck, 0.30, limp)
		head = lerpf(head, 0.12, limp)
		look = Vector2(0, _side * drop * -0.30)
		jaw = lerpf(jaw, 0.14, limp)
		level = 1.0 - limp
		tail = lerpf(tail, -0.1, limp)
	_rot(BeastRig.NECK, neck * 0.60 - tilt * 0.55 * level, look.y * 0.32 - snake * 1.4, _rattle(0.6) * 0.22)
	_rot(BeastRig.NECK2, neck * 0.46 - tilt * 0.35 * level + look.x * 0.3, look.y * 0.33, _rattle(0.3) * 0.26)
	_rot(BeastRig.HEAD, head + look.x * 0.7 - neck * (0.80 if kind != "boar" and kind != "deer" else 0.36) - tilt * 0.10 * level + _graze * (0.5 if kind != "wolf" else 0.55) - slope * 0.5 * level, look.y * 0.35, _rattle(0.0) * 0.34 - look.y * 0.10 * float(_doing == LOOK))
	_rot(BeastRig.JAW, jaw)
	# ears and tail are light, and trail behind what carries them
	var drop_ := (hind - _hind_was) / maxf(dt, 0.001)
	_hind_was = hind
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var flick := maxf(sin(clock * 1.3 + i * 2.0) - 0.93, 0.0) * 9.0 * (1.0 - limp)
		var back := _spring(EARX + i, ears + flick * 0.3 + drop_ * 0.35 + absf(_by[GAZEY]) * 0.02, 380.0, 22.0, dt)
		_rot((BeastRig.L if i == 0 else BeastRig.R) + BeastRig.EAR, -back, (flick * 0.6 + back * 0.25) * side, _rattle(-0.3) * 0.5)
	if crawl:
		_rot(BeastRig.TAIL1, tail, sin(w - 0.9) * 0.34 * going + sin(clock * 0.7) * 0.10)
		_rot(BeastRig.TAIL2, tail * 0.5, sin(w - 1.9) * 0.50 * going + sin(clock * 0.7 - 0.8) * 0.16)
	else:
		var idle_ := (sin(clock * (7.0 if kind == "deer" else 1.1)) * (0.10 if kind == "deer" else 0.05) + _more("wag")) * (1.0 - limp)
		# held in the air by its own weight: it follows the hips late, and its tip later
		var ty := _spring(TAILY, hip_yaw + _rattle(3.0) * 0.4 - curl * 0.8 - veer * 0.05 + idle_, 70.0, 7.5, dt)
		var tx := _spring(TAILX, tail + pitch * 0.7 - drop_ * 0.5, 80.0, 9.0, dt)
		var ey := _spring(TIPY, ty * 1.5, 60.0, 6.0, dt)
		var ex := _spring(TIPX, tx * 0.45 - drop_ * 0.6, 60.0, 7.0, dt)
		_rot(BeastRig.TAIL1, tx - pitch, ty - hip_yaw)
		_rot(BeastRig.TAIL2, ex, ey - ty)
	# legs
	var lift: float = (Gait.KIND[kind].lift as Vector3).dot(g.weight) * h * lerpf(0.6, 1.0, going) * (1.0 + stalk * 0.25)
	var over := 0.0
	for i in 4:
		var l := _legs[i]
		var k := g.air[i]
		var t := f[i]
		var ahead := t.z - l.foot.z - z * float(i < 2) * 0.5
		var fold := 0.0
		var droop := 0.0
		if k >= 0.0:
			t.y += Gait.arc(k, 1.15) * lift * (1.0 if l.front else 0.85 - 0.35 * run)
			fold = Gait.arc(k, 1.4) * lerpf(0.5, 1.0, going) * (((0.85 * g.weight.x + 1.15 * g.weight.y + 1.45 * g.weight.z) if l.front else 0.50 + 0.75 * g.weight.y + 0.90 * g.weight.z) if not crawl else 0.5)
			droop = fold * 0.35 + Gait.arc(k, 1.2) * 0.35 - Gait.arc(k, 4.5) * 0.30
			if k > 0.45: _heel[i] = 0.0
		else: _heel[i] = move_toward(_heel[i], smoothstep(0.45, 1.0, g.stood[i]) * going * ((0.50 if l.front else 0.42) if not crawl else 0.2), dt * 9.0)
		var heel := _heel[i] * (1.0 if k < 0.0 else 1.0 - smoothstep(0.0, 0.45, k))
		if kind == "boar" and i == 0 and wind > 0.0:  # pawing
			var paw := maxf(sin(wind * PI * 3.0), 0.0)
			t += Vector3(0, paw * 0.09, -paw * 0.10)
			fold += paw * 0.7
		if boss and l.front:
			var raised := _more("lu" if i == 0 else "ru")
			t += Vector3(0, raised, _more("lf" if i == 0 else "rf"))
			fold += raised * 1.1
		if limp > 0.0:   # they buckle where they stand, then stretch out loose, the upper ones sinking to the ground
			var loose := smoothstep(0.22, 0.60, dying)
			var up := l.s * _side > 0.0
			var lie := Vector3(l.foot.x + (-0.17 * _side if up else 0.03 * _side) * h, l.foot.y * 0.0 + (0.26 if l.front else 0.20) * h, l.foot.z + ((0.20 if up else 0.05) if l.front else (0.02 if up else -0.12)) * h)
			t = t.lerp(lie, loose)
			fold = lerpf(fold, 0.55 if l.front else 0.25, loose)
			droop = lerpf(droop, 0.5, loose)
			heel *= 1.0 - loose
		# what the leg cannot reach the paw makes up by tipping, and gives back gently once it is in the air
		var tip := _tiptoe[i] if k < 0.0 else 0.0 if ahead < 0.0 else _tiptoe[i] * smoothstep(0.55, 0.95, k)
		_strain[i] = lerpf(_strain[i], tip, 1.0 - exp(-dt * (50.0 if k < 0.0 else 22.0)))
		var short := _leg(l, i, gc if l.front else qh, oc if l.front else oh, t, clampf(ahead / h, -0.62, 0.62), fold, heel, droop, wrapf(g.yaw[i] - face, -PI, PI) * (1.0 - limp), (bear[i] - 0.35) * 0.022 * h * going + shoulders, h, k)
		g.spent[i] = int(k < 0.0 and (ahead < 0.0 or going < 0.5 or crawl) and short > 0.008 * h)
		over = maxf(over, short * (1.0 if k < 0.0 else smoothstep(0.55, 0.95, k)))
	_low = minf(_low * exp(-dt * 6.0) + over * 0.6, (0.18 if boss else 0.06 + 0.3 * absf(slope)) * h)

var _hind_was := 0.0

## The shake a wet dog gives itself: `along` is how far down the body from the nose, and how late it gets there.
var _shaking := 0.0
func _rattle(along: float) -> float: return sin((_for - along * 0.10) * TAU * 4.6) * _shaking if _shaking > 0.0 else 0.0

## Poses one leg so that its pad is at `t`. `ahead` says how far before its joint that is, `fold` how the paw
## trails in the swing, `heel` how far it has rolled onto its toes. Returns how much too far it had to reach.
func _leg(l: Leg, i: int, q: Quaternion, o: Vector3, t: Vector3, ahead: float, fold: float, heel: float, droop: float, twist: float, rise: float, h: float, air: float) -> float:
	var root: Vector3
	var up := q
	if l.front:  # the blade slides along the ribs and swings about its top, which lengthens the stride
		var blade := Quaternion(Vector3.RIGHT, clampf(-ahead * 0.62, -0.36, 0.36))
		var slid := l.blade + Vector3(0, rise, ahead * 0.10 * h)
		sk.set_bone_pose_position(l.side, slid)
		sk.set_bone_pose_rotation(l.side, blade)
		up = q * blade
		root = o + q * slid + up * l.joint
	else: root = o + q * l.joint
	var tip := -ahead * (0.95 if l.front else 0.80) + heel + fold
	var toe := heel * 0.75 + droop
	var toes := 0.045 * h   # how far the pad lies before the last joint, about which the paw rolls
	var flat := Quaternion(Vector3.UP, clampf(twist, -0.5, 0.5))
	var end := t + flat * (Vector3(0, 0, toes) + Quaternion(Vector3.RIGHT, toe) * Vector3(0, l.foot.y, -toes))
	var back := up.inverse()
	var most := (l.l1 + l.l2) * 0.995
	var to := back * (end - flat * (Quaternion(Vector3.RIGHT, tip + _strain[i]) * l.shank) - root)
	var dist := sqrt(maxf(to.length_squared() - l.aside * l.aside, 0.0001))
	_tiptoe[i] = clampf(_strain[i] + (dist - most * (0.95 if air < 0.0 else 0.975)) / -l.shank.y * (1.0 if ahead < 0.0 else -1.0), -0.45 * smoothstep(0.02, 0.20, ahead), 0.65 * smoothstep(0.02, 0.20, -ahead))
	tip += _strain[i]
	var over := maxf(dist - most, 0.0)
	# a leg nears its full length ever more slowly, so that it never snaps straight; on the ground it is allowed less slack
	var slack := most * lerpf(0.035, 0.13, smoothstep(0.0, 0.25, air) * (1.0 - smoothstep(0.75, 1.0, air)))
	if dist > most - slack: dist = most - slack * exp(-(dist - most + slack) / slack)
	dist = maxf(dist, maxf((l.l1 + l.l2) * 0.25, absf(l.l1 - l.l2) * 1.02))
	# swing the leg out until the ankle hangs in the plane of its joints, then bend them within it
	var flat_to := Vector3(0, -sqrt(maxf(to.x * to.x + to.y * to.y - l.aside * l.aside, 0.0001)), to.z)
	var out := atan2(to.y, to.x) - atan2(flat_to.y, l.aside)
	var open_ := acos(clampf((l.l1 * l.l1 + dist * dist - l.l2 * l.l2) / (2.0 * l.l1 * dist), -1.0, 1.0))
	var t1 := _ang(flat_to) + (open_ if l.front else -open_)  # elbows point back, stifles forward
	var r1 := t1 - l.a1
	var r2 := _ang(flat_to.normalized() * dist - _dir(t1) * l.l1) - l.a2
	var qa := Quaternion(Vector3.BACK, out) * Quaternion(Vector3.RIGHT, r1)
	sk.set_bone_pose_rotation(l.a, qa)
	sk.set_bone_pose_rotation(l.a + 1, Quaternion(Vector3.RIGHT, r2 - r1))
	sk.set_bone_pose_rotation(l.a + 2, (up * Quaternion(Vector3.BACK, out) * Quaternion(Vector3.RIGHT, r2)).inverse() * flat * Quaternion(Vector3.RIGHT, tip))
	sk.set_bone_pose_rotation(l.a + 3, Quaternion(Vector3.RIGHT, toe - tip))
	return over

# ---------------------------------------------------------------- on two

func _two(dt: float) -> void:
	var d: Dictionary = BeastRig.TWO[kind]
	var stone := kind == "sentinel"
	var tall: float = d.th + d.sh
	var going := smoothstep(0.0, 0.5, pace)
	var v := pace / sqrt(9.8 * tall)
	var cycle := tall * (1.3 + 1.75 * v)
	var duty := lerpf(0.62, 0.44, smoothstep(0.3, 1.5, v))
	phase = fposmod(phase + pace * dt / cycle, 1.0)
	var w := phase * TAU
	var c := cos(w)
	var hop := absf(sin(w)) * going
	var run := smoothstep(0.5, 1.4, v)
	var b := sin(clock * (1.1 if stone else 2.3))
	var smash := sin(minf((1.0 - blow) * 3.2, 1.0) * PI * 0.5) * smoothstep(0.0, 0.45, blow) if blow > 0.0 else 0.0
	var y := -0.035 * tall - hop * 0.05 * tall - wind * 0.05 * tall - smash * 0.16 * tall
	var z := -wind * 0.12 * tall + smash * 0.30 * tall - hurt * 0.12
	var fidget := maxf(sin(clock * 0.43) - 0.8, 0.0) * 5.0 * (1.0 - going) * (1.0 - wind)
	var hips := Vector3(sin(w) * 0.05 * tall * going, d.hip.y + y, z)
	sk.set_bone_pose_position(0, hips)
	var fwd := 0.10 * going + 0.22 * run + smash * 0.42 - wind * 0.26 + hurt * -0.25
	_rot(Rig.HIPS, fwd * 0.3, -0.20 * c * going - wind * 0.30 + smash * 0.35, 0.09 * sin(w) * going)
	_rot(Rig.SPINE, fwd * 0.4 + b * 0.02, 0.16 * c * going - wind * 0.20 + smash * 0.20, -0.06 * sin(w) * going)
	_rot(Rig.CHEST, fwd * 0.4 - b * 0.02, 0.18 * c * going - wind * 0.25 + smash * 0.25)
	_rot(Rig.NECK, -fwd * 0.4, wind * 0.35 - smash * 0.3)
	_rot(Rig.HEAD, -fwd * 0.5 + b * 0.015, wind * 0.35 - smash * 0.3 + sin(clock * 0.7) * 0.35 * (1.0 - going) * (1.0 - wind), sin(clock * 0.9) * 0.05 + fidget * 0.12)
	if not stone:
		_rot(BeastRig.JAW, wind * 0.42 + smash * 0.35 + maxf(b, 0.0) * 0.03 + fidget * 0.15)
		for i in 2:
			var s := 1.0 if i == 0 else -1.0
			var flap := sin(w * 2.0 + 0.6) * 0.16 * going + maxf(sin(clock * 1.7 + i) - 0.95, 0.0) * 6.0
			_rot(BeastRig.TAIL1 + i, 0, (0.10 + wind * 0.5) * s, (flap - run * 0.15 - wind * 0.25) * s)
	for i in 2:
		var side := Rig.L if i == 0 else Rig.R
		var s := 1.0 if i == 0 else -1.0
		var f := -c * s * going
		var hang := 0.16 if stone else 0.24
		var arm := Quaternion.from_euler(Vector3(-f * (0.55 + 0.35 * run) - 0.08, 0, s * (hang + b * 0.015)))
		var fore := Quaternion.from_euler(Vector3(-0.40 - 0.55 * run - f * 0.2, 0, 0))
		if i == 1 or stone:  # the club goes up and over; a guardian brings down both fists
			var up_ := Quaternion.from_euler(Vector3(-2.75, 0.15 * s, s * 0.35))
			var down := Quaternion.from_euler(Vector3(-0.55, -0.15 * s, -s * 0.10))
			arm = arm.slerp(up_, smoothstep(0.0, 0.55, wind)).slerp(down, smash)
			fore = fore.slerp(Quaternion.from_euler(Vector3(-1.05, 0, 0)), smoothstep(0.0, 0.55, wind)).slerp(Quaternion.from_euler(Vector3(-0.12, 0, 0)), smash)
			if i == 1 and not stone:
				arm = arm.slerp(Quaternion.from_euler(Vector3(0.10, 0, -0.30)), 0.0 if wind + smash > 0.0 else 0.35)
		else:
			arm = arm.slerp(Quaternion.from_euler(Vector3(-0.95, 0, s * 0.55)), maxf(wind, smash))
			fore = fore.slerp(Quaternion.from_euler(Vector3(-0.9, 0, 0)), maxf(wind, smash))
		sk.set_bone_pose_rotation(side + Rig.UARM, arm)
		sk.set_bone_pose_rotation(side + Rig.FARM, fore)
		_rot(side + Rig.CLAV, 0, 0, s * (wind * 0.25))
		# feet
		var u := fposmod(phase + 0.5 * i, 1.0)
		var travel := cycle * duty
		var zed: float
		var up := 0.0
		var tilt := 0.0
		if u < duty:
			zed = lerpf(0.48, -0.52, u / duty) * travel
			tilt = smoothstep(0.6, 1.0, u / duty) * 0.5
			up = tilt * 0.10 * tall
		else:
			var k := (u - duty) / (1.0 - duty)
			zed = lerpf(-0.52, 0.48, smoothstep(-0.02, 0.95, k)) * travel
			up = sin(k * PI) * tall * lerpf(0.16, 0.34, run) + (1.0 - k) * 0.05 * tall
			tilt = lerpf(0.5, -0.2, k) + sin(k * PI) * 0.3
		var foot := at[side + Rig.FOOT].origin
		foot += Vector3(-0.10 * tall * s * going, up * going, zed * going + (0.10 * s * tall * (1.0 - going)) * (1.0 if not stone else 0.3) + (0.22 * tall * smash if i == 0 else 0.0))
		_shin(side, foot, tilt * going, s)

func _shin(side: int, foot: Vector3, tilt: float, s: float) -> void:
	var d: Dictionary = BeastRig.TWO[kind]
	var q := sk.get_bone_pose_rotation(0)
	var v := q.inverse() * (foot - sk.get_bone_pose_position(0)) - (at[side + Rig.THIGH].origin - at[0].origin)
	var a: float = d.th
	var b: float = d.sh
	var l := clampf(v.length(), 0.3 * a, (a + b) * 0.998)
	var fold := PI - acos(clampf((a * a + b * b - l * l) / (2.0 * a * b), -1.0, 1.0))
	var fore := acos(clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0))
	var thigh := Quaternion(Vector3.RIGHT, atan2(-v.z, -v.y)) * Quaternion(Vector3.BACK, atan2(v.x, Vector2(v.y, v.z).length())) * Quaternion(Vector3.RIGHT, -fore)
	var shin := Quaternion(Vector3.RIGHT, fold)
	sk.set_bone_pose_rotation(side + Rig.THIGH, thigh)
	sk.set_bone_pose_rotation(side + Rig.SHIN, shin)
	sk.set_bone_pose_rotation(side + Rig.FOOT, (q * thigh * shin).inverse() * Quaternion(Vector3.UP, 0.18 * s) * Quaternion(Vector3.RIGHT, tilt))
