class_name Creature
extends Node3D
## Wildlife and foes, seen through the server's snapshots. Bodies come from tools/beasts.gd; the
## motion is worked out here: feet planted at the speed of the ground, in a walk, trot or gallop
## chosen by pace, with a clear wind-up before every blow and a flinch after one lands.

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
var off := PackedFloat32Array([0.0, 0.5, 0.5, 0.0])  # when each foot lands: LF RF LH RH
var rock := 0.0
var last_yaw := 0.0
var lean := 0.0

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

## The last blow landed: topple, then drift apart. Frees itself.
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
	var spin := wrapf(global_rotation.y - last_yaw, -PI, PI) / maxf(dt, 0.001) if is_inside_tree() else 0.0
	last_yaw = global_rotation.y if is_inside_tree() else 0.0
	lean = lerpf(lean, clampf(spin * pace * 0.016, -0.22, 0.22), 1.0 - exp(-dt * 6.0))
	if four: _four(dt)
	else: _two(dt)
	if dying >= 0.0:
		dying += dt
		var k := minf(dying / 0.55, 1.0)
		sk.rotation.z = k * k * 1.45
		sk.position.y = at[0].origin.y * 0.18 * sin(k * PI) + k * k * 0.10
		mesh.set_instance_shader_parameter("fade", clampf((dying - 0.75) / 1.0, 0.0, 1.0))
		if dying > 1.8:
			queue_free()
	else:
		sk.rotation = Vector3(lerp_angle(sk.rotation.x, slope if four else slope * 0.25, 1.0 - exp(-dt * 7.0)), 0, -lean + sin(hurt * 14.0) * hurt * 0.10)
	mesh.set_instance_shader_parameter("flash", hurt * hurt)
	mesh.set_instance_shader_parameter("fury", wind)
	bar.visible = hp < 0.999 and dying < 0.0
	bar.scale.x = maxf(hp, 0.02)

func _rot(b: int, x: float, y := 0.0, z := 0.0) -> void:
	sk.set_bone_pose_rotation(b, Quaternion.from_euler(Vector3(x, y, z)))

static func _ang(v: Vector3) -> float: return atan2(v.z, v.y)
static func _dir(a: float) -> Vector3: return Vector3(0, cos(a), sin(a))

# ---------------------------------------------------------------- on four legs

func _four(dt: float) -> void:
	var hip_h: float = at[BeastRig.L + BeastRig.THIGH].origin.y
	var v := pace / sqrt(9.8 * hip_h / BeastRig.SIZE.get(kind, 1.0))  # the pace that matters is relative to leg length
	var crawl := kind == "mirejaw"
	var gallop := smoothstep(1.05, 1.45, v) if not crawl else 0.0
	var trot := smoothstep(0.42, 0.62, v) * (1.0 - gallop)
	var walk := 1.0 - gallop - trot
	# feet in order LF RF LH RH
	for i in 4:
		var want: float = [0.25, 0.75, 0.0, 0.5][i] * walk + [0.5, 1.0, 1.0, 0.5][i] * trot + [0.55, 0.70, 0.0, 0.13][i] * gallop
		off[i] = lerpf(off[i], want, 1.0 - exp(-dt * 6.0))
	var duty := 0.63 * walk + 0.46 * trot + 0.27 * gallop
	var cycle := hip_h * (0.9 + 1.55 * minf(v, 0.5) + 1.45 * maxf(v - 0.5, 0.0)) if not crawl else hip_h * (1.7 + 0.5 * v)
	phase = fposmod(phase + pace * dt / cycle, 1.0)
	var going := smoothstep(0.0, 0.45, pace)
	var w := phase * TAU
	# trunk
	rock = lerpf(rock, gallop * going, 1.0 - exp(-dt * 6.0))
	var pitch := sin(w + 0.9) * 0.105 * rock
	var bend := sin(w - 0.4) * 0.17 * rock  # the back coils and stretches
	var bob := (sin(w * 2.0) * 0.012 * trot + sin(w * 2.0) * 0.006 * walk) * going + sin(w - 0.6) * 0.055 * rock * hip_h
	var breath := sin(clock * 1.9) * 0.004
	var y := -0.018 * hip_h - 0.03 * gallop * hip_h + bob * (1.0 - hurt)
	var z := 0.0
	var neck := 0.0
	var head := 0.0
	var jaw := 0.0
	var crouch := 0.0
	# moods while standing about
	mood -= dt
	if mood <= 0.0:
		mood = randf_range(2.5, 7.0)
		graze = 1.0 if randf() < (0.55 if kind != "wolf" else 0.2) and pace < 0.3 else 0.0
	if pace > 0.4 or act == 2: graze = 0.0
	_graze = lerpf(_graze, graze, 1.0 - exp(-dt * 2.2))
	match kind:
		"deer":
			neck = _graze * 1.05 + rock * 0.28 + (1.0 - _graze) * sin(clock * 0.6) * 0.03 - sin(w + 0.5) * 0.10 * rock
			head = -_graze * 0.10 + rock * 0.05
			jaw = _graze * maxf(sin(clock * 9.0), 0.0) * 0.16
			crouch = _graze * 0.02
		"boar":
			neck = _graze * 0.34 + rock * 0.14
			head = _graze * 0.10 + _graze * sin(clock * 5.0) * 0.05
			# lowers its tusks and scrapes the earth, then comes up through you
			neck += wind * 0.36 - blow * 0.80 * smoothstep(1.0, 0.75, blow)
			head += wind * 0.20 - blow * 0.35
			z += -wind * 0.16 + sin(blow * PI) * 0.30
			crouch += wind * 0.05
		"mirejaw":  # rears its skull back, gapes, and snaps shut
			_graze = 0.0
			neck = -wind * 0.30 + blow * 0.10
			head = -wind * 0.28 + sin(clock * 0.5) * 0.02
			jaw = wind * 0.85 + smoothstep(1.0, 0.8, blow) * smoothstep(0.55, 0.8, blow) * 0.5 + maxf(sin(clock * 0.31) - 0.8, 0.0) * 2.0 * (1.0 - going)
			z += -wind * 0.18 + sin(blow * PI) * 0.55
			crouch += wind * 0.03 + 0.02 * (1.0 - going)
		"wolf", "rimefang":
			if kind == "rimefang": _graze = 0.0
			neck = 0.10 + _graze * 0.55 + rock * 0.22 + walk * going * 0.12
			head = -0.05 - rock * 0.15 - _graze * 0.05
			neck += wind * 0.34 - blow * 0.34
			head += -wind * 0.42 - blow * 0.10
			jaw = wind * 0.42 + smoothstep(1.0, 0.7, blow) * blow * 0.55 + going * gallop * 0.12
			z += -wind * 0.16 + sin(blow * PI) * 0.42
			crouch += wind * 0.11 - sin(blow * PI) * 0.05
	neck += _more("neck")
	head += _more("head")
	jaw += _more("jaw")
	crouch += _more("crouch")
	pitch += _more("pitch")
	z -= hurt * (0.08 if _add.is_empty() else 0.02)
	z += _more("z")
	y += breath - crouch + _more("y")
	var hips := Transform3D(Basis(Vector3.RIGHT, pitch - wind * 0.06 + sin(blow * PI) * -0.08), at[0].origin + Vector3(0, y, z))
	sk.set_bone_pose_position(0, hips.origin)
	sk.set_bone_pose_rotation(0, hips.basis.get_rotation_quaternion())
	var snake := (sin(w) * 0.16 * going + sin(clock * 0.8) * 0.02) if crawl else 0.0  # a reptile walks with its whole back
	_rot(BeastRig.SPINE, bend, snake + _more("twist"), 0)
	_rot(BeastRig.CHEST, -bend * 0.7 + wind * 0.10, snake * 0.6, 0)
	var spine := hips * Transform3D(Basis(Vector3.RIGHT, bend), at[1].origin - at[0].origin)
	var chest := spine * Transform3D(Basis(Vector3.RIGHT, -bend * 0.7 + wind * 0.10), at[2].origin - at[1].origin)
	var gaze := sin(clock * 0.37) * 0.5 * (1.0 - going) * (1.0 - wind) * (1.0 - _graze)
	_rot(BeastRig.NECK, neck * 0.9 - pitch * 0.5, gaze * 0.35 - snake * 1.4 + _more("nyaw") * 0.4)
	_rot(BeastRig.NECK2, neck * 0.7, gaze * 0.35 + _more("nyaw") * 0.35)
	_rot(BeastRig.HEAD, head - neck * (0.55 if kind != "boar" else 0.2) - pitch * 0.4 + _graze * 0.5, gaze * 0.5 + _more("nyaw") * 0.25, sin(clock * 0.9) * 0.03)
	_rot(BeastRig.JAW, jaw)
	for i in 2:  # ears swivel; laid flat in anger
		var s := 1.0 if i == 0 else -1.0
		var flick := maxf(sin(clock * 1.3 + i * 2.0) - 0.93, 0.0) * 9.0
		_rot((BeastRig.L if i == 0 else BeastRig.R) + BeastRig.EAR, -wind * 0.8 - rock * 0.5 - flick * 0.3, flick * 0.6 * s, 0)
	var wag := sin(clock * (7.0 if kind == "deer" else 2.2)) * (0.25 if kind != "deer" else 0.12)
	var tail_up := {"deer": -0.9 * rock, "wolf": -0.62 * rock - wind * 0.55 - 0.20 * going, "boar": -1.2 * maxf(rock, wind), "mirejaw": -0.10 * wind, "rimefang": -0.55 * rock - 0.25 * going - _more("tail")}[kind] as float
	if crawl:
		_rot(BeastRig.TAIL1, -tail_up, sin(w - 0.9) * 0.34 * going + sin(clock * 0.7) * 0.10)
		_rot(BeastRig.TAIL2, -tail_up * 0.5, sin(w - 1.9) * 0.50 * going + sin(clock * 0.7 - 0.8) * 0.16)
	else:
		_rot(BeastRig.TAIL1, -tail_up + sin(w * 2.0) * 0.10 * going, wag * 0.6 + _more("wag"))
		_rot(BeastRig.TAIL2, -tail_up * 0.4 + sin(w * 2.0 - 1.0) * 0.14 * going, wag + _more("wag") * 0.7)
	var travel := cycle * duty
	var lift := hip_h * (0.10 * walk + 0.17 * trot + 0.26 * gallop)
	for i in 4:
		var front := i < 2
		var side := BeastRig.L if i % 2 == 0 else BeastRig.R
		var u := fposmod(phase - off[i], 1.0)
		var zed: float
		var up := 0.0
		var fold := 0.0  # cannon bone swept back
		if u < duty:
			zed = lerpf(0.5, -0.5, u / duty) * travel
		else:
			var k := (u - duty) / (1.0 - duty)
			zed = lerpf(-0.5, 0.5, smoothstep(-0.02, 0.95, k)) * travel
			up = sin(pow(k, 0.85) * PI) * lift
			fold = sin(pow(k, 0.75) * PI) * ((1.25 if front else 0.75) * (0.55 + 0.45 * gallop))
		zed *= going
		up *= going
		fold *= going
		if kind == "boar" and front and i == 0 and wind > 0.0:  # pawing
			var paw := maxf(sin(wind * PI * 3.0), 0.0)
			up += paw * 0.09
			zed -= paw * 0.10
			fold += paw * 0.7
		if front and _add:
			var l := "l" if i == 0 else "r"
			var raised := _more(l + "u")
			up += raised
			zed += _more(l + "f") - _more("z") * 0.0
			fold += raised * 1.1
		_leg(side, front, chest if front else hips, zed, up, fold, hip_h)

var _graze := 0.0

func _leg(side: int, front: bool, body: Transform3D, zed: float, up: float, fold: float, tall: float) -> void:
	var a := side + (BeastRig.UPPER if front else BeastRig.THIGH)
	var b := a + 1
	var c := a + 2
	var d := a + 3
	var phi := body.basis.get_euler().x
	var root: Vector3
	if front:  # the blade slides along the ribs and lengthens the stride
		var blade := clampf(-zed / tall * 0.42, -0.35, 0.35)
		root = body * (at[side].origin - at[2].origin)
		_rot(side, blade)
		phi += blade
		root += Basis(Vector3.RIGHT, phi) * (at[a].origin - at[side].origin)
	else:
		root = body * (at[a].origin - at[0].origin)
	var foot := at[d].origin + Vector3(0, up, zed)
	var tip := -zed / tall * 0.75 + fold
	var ankle := foot - Basis(Vector3.RIGHT, tip) * (at[d].origin - at[c].origin)
	var v1 := at[b].origin - at[a].origin
	var v2 := at[c].origin - at[b].origin
	v1.x = 0.0
	v2.x = 0.0
	var l1 := v1.length()
	var l2 := v2.length()
	var to := ankle - root
	to.x = 0.0
	var dist := clampf(to.length(), (l1 + l2) * 0.66, (l1 + l2) * 0.998)
	var open_ := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var t1 := _ang(to) + (open_ if front else -open_)  # elbows point back, stifles forward
	var knee := root + _dir(t1) * l1
	var end := root + to.normalized() * dist
	var r1 := t1 - _ang(v1)
	var r2 := _ang(end - knee) - _ang(v2)
	_rot(a, r1 - phi)
	_rot(b, r2 - r1)
	_rot(c, tip - r2)
	_rot(d, -tip * 0.85 + maxf(fold, 0.0) * 0.45)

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
