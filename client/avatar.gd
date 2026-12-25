class_name Avatar
extends Node3D
## A person: one skinned body, the clothes they have on, and how they move. The motion is played from client/people/moves.res
## (tools/moves.gd), and code adds what no recording can know: the ground, speed, turns, where to look, wind.
## Meshes come from tools/bake.gd, and who they are from Look.

enum { IDLE, RUN, AIR, CLIMB, _GLIDE, SWIM, ATTACK, SPRINT, ROLL, HEAVY, HIT, DEAD }  # sent between machines: only ever add to the end. There is no gliding for now
var build := 0
var rig: Skeleton3D
var skin: Skin
var body: MeshInstance3D
var layers := {}            ## mesh name -> MeshInstance3D
var worn := -1              ## one bit per garment, in the order of Items.WORN
var hand := MeshInstance3D.new()
var light: OmniLight3D
var anim := IDLE
var held := "-"
var swing := 0.0
var heavy := false          ## the swing under way is a great two-handed one
var plunging := false       ## a falling blow: the weapon stays raised until the ground comes
## Bones a roll goes over, and how much body there is round each.
const ROUND := [[Rig.HIPS, 0.15], [Rig.SPINE, 0.14], [Rig.CHEST, 0.15], [Rig.HEAD, 0.03], [Rig.L + Rig.SHIN, 0.06], [Rig.R + Rig.SHIN, 0.06], [Rig.L + Rig.FOOT, 0.085], [Rig.R + Rig.FOOT, 0.085]]
var tumble := 0.0           ## how far through a dodge, 0 when not in one
var way := 0.0              ## where the feet carry us, away from where we face
var hitch := 0.0            ## knocked off balance
var look := Vector2.ZERO    ## where the head turns: yaw, pitch
var ground := Callable()    ## optional: height of the floor under a point beside us, or NAN

var guarding := false          ## facing a foe: stands on guard
var over := 0.0             ## how far over a ledge, 0 when not pulling up onto one

var phase := 0.0            # through a stride, a climbing reach or a stroke
var clock := 0.0
var pose: Array[Quaternion] = []
var base: Array[Quaternion] = []   # what was last played, before anything is laid on top
var base_hip := Vector3.ZERO
var from: Array[Quaternion] = []   # and what it was when the present motion began: one melts into the other
var from_hip := Vector3.ZERO
var move := ""              # the present motion
var since := 0.0            # seconds into it
var fade := 0.0             # seconds the melting takes
var blows := 0              # swings so far, so that one follows another from the other side
var land := 0.0             # seconds left of getting up from a landing
var hard := false           # it was a long way down
var fidget := 9.0           # seconds until we grow restless
var bank := Vector2.ZERO    # leaning into a turn, and into speeding up or slowing down
var was_yaw := 0.0
var was_vel := Vector3.ZERO
var floor_y := [0.0, 0.0]
var sink := 0.0             # knees giving on landing
var sink_v := 0.0
var trail := Vector2.ZERO   # what hangs behind: hair and cloak
var trail_v := Vector2.ZERO
var was := Vector3.INF
var drop := 0.0
var next_blink := 2.0
var dye: Color
var self_ := PackedByteArray()  # who they are, as in Look

func setup(id: int, look_ := PackedByteArray()) -> void:
	hand.position = Vector3(0.026, -0.078, 0.0)
	hand.rotation = Vector3(1.32, 0, 0)
	be(look_ if Look.ok(look_) else Look.random(id))

## Becomes this person, keeping whatever they wear and hold.
func be(look_: PackedByteArray) -> void:
	if look_ == self_ or not Look.ok(look_):
		return
	self_ = look_
	var get_ := func(k: String) -> int: return Look.at(look_, k)
	var had := maxi(worn, 0)
	if rig:
		hand.get_parent().remove_child(hand)
		rig.queue_free()
		remove_child(rig)
	layers.clear()
	pose.clear()
	worn = -1
	build = get_.call("build")
	dye = Look.DYE[get_.call("dye")]
	rig = Rig.skeleton(build)
	skin = rig.create_skin_from_rest_transforms()
	add_child(rig)
	var tall := lerpf(0.94, 1.06, get_.call("tall") / 10.0)
	var wide: float = tall * lerpf(0.955, 1.055, get_.call("frame") / 10.0)
	rig.scale = Vector3(wide, tall, wide)
	for b in Rig.COUNT:
		pose.append(Quaternion.IDENTITY)
	var tag := "_a" if build == 0 else "_b"
	var tone: Color = Look.SKIN[get_.call("skin")]
	var hair: Color = Look.HAIR_COLOUR[get_.call("hair_colour")]
	var style: String = Look.HAIR[get_.call("hair")]
	var beard: String = Look.BEARD[get_.call("beard")]
	body = _layer("body" + tag, 0)
	body.set_instance_shader_parameter("tone", tone)
	body.set_instance_shader_parameter("accent", Look.EYES[get_.call("eyes")])
	body.set_instance_shader_parameter("brows", hair * 0.6)
	body.set_instance_shader_parameter("dye", dye)
	body.set_instance_shader_parameter("marks", get_.call("marks"))
	body.set_instance_shader_parameter("shaven", Vector2(1.0, 1.0 if get_.call("beard") > 0 else 0.0))
	_layer("under_legs" + tag, 2)
	if build == 1:
		_layer("under_body_b", 2)
	if style != "":
		_layer("hair_" + style + tag, 1).set_instance_shader_parameter("tone", hair)
	if beard != "":
		_layer("hair_" + beard + tag, 1).set_instance_shader_parameter("tone", hair * 0.85)
	var grip := BoneAttachment3D.new()
	grip.bone_name = "b%d" % (Rig.R + Rig.HAND)
	rig.add_child(grip)
	grip.add_child(hand)
	wear(had)

static var _mats := {}
## part: 0 skin, 1 hair, 2 clothes. Skin and clothes each have their fine shape in a map of their own.
static func _mat(part: int, build_: int, n_: String) -> ShaderMaterial:
	var k := "skin%d" % build_ if part == 0 else "hair" if part == 1 else n_
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/hair.gdshader") if part == 1 else preload("res://client/shaders/person.gdshader")
		m.set_shader_parameter("part", part)
		m.set_shader_parameter("paint", Meshes.paint())
		if part == 0:
			var n := "res://client/people/body_" + ("a" if build_ == 0 else "b")
			m.set_shader_parameter("skin_n", load(n + "_n.png"))
			m.set_shader_parameter("skin_s", load(n + "_s.png"))
			m.set_shader_parameter("pores", load("res://client/people/pores_n.png"))
			var e: Array = (load(n + ".res") as ArrayMesh).get_meta("eye")
			m.set_shader_parameter("eye_at", Vector3(e[0], e[1], e[2]))
		elif part == 2 and ResourceLoader.exists("res://client/people/%s_n.png" % n_):
			m.set_shader_parameter("skin_n", load("res://client/people/%s_n.png" % n_))
		_mats[k] = m
	return _mats[k]

func _layer(n: String, part: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load("res://client/people/%s.res" % n) if n not in ["cloak", "rain_cape"] else _cloak()
	m.material_override = _mat(part, build, n)
	m.skin = skin
	m.lod_bias = 3.0  # people are what everyone looks at
	rig.add_child(m)
	m.skeleton = NodePath("..")
	if part == 2:
		m.set_instance_shader_parameter("tone", dye if n == "cloak" else Color(0.95, 0.66, 0.24) if n == "rain_cape" else Color.WHITE)
	layers[n] = m
	return m

## Puts on exactly these garments: one bit each, in the order of Items.WORN.
func wear(mask: int) -> void:
	if mask == worn:
		return
	worn = mask
	var tag := "_a" if build == 0 else "_b"
	var on := {}
	for i in Items.WORN.size():
		var id := Items.WORN[i]
		var n := id if id in ["cloak", "rain_cape"] else id + tag
		if mask >> i & 1:
			on[Items.DEF[id].slot] = true
			if not layers.has(n):
				_layer(n, 2)
		elif layers.has(n):
			layers[n].queue_free()
			layers.erase(n)
	layers["under_legs" + tag].visible = not on.has("legs")
	if build == 1:
		layers.under_body_b.visible = not on.has("body")
	for n: String in layers:
		if n.begins_with("hair_") and n.trim_prefix("hair_").trim_suffix(tag) in Look.HAIR:
			layers[n].visible = not on.has("head")
		var m: MeshInstance3D = layers[n]
		for k in m.mesh.get_blend_shape_count() if m.mesh is ArrayMesh else 0:
			var shape: String = (m.mesh as ArrayMesh).get_blend_shape_name(k)
			if shape not in Look.SHAPES: continue
			var v := Look.at(self_, shape) / 10.0
			# shapes go both ways from the sculpted middle; ears only grow, and tuck under hats
			m.set_blend_shape_value(k, v * 2.0 - 1.0 if shape != "ears" else 0.0 if on.has("head") or m != body else v)
	# skin under cloth draws in; the last bit is the scalp, under a hat
	var bare: bool = not on.has("head")
	body.set_instance_shader_parameter("covered", mask & (1 << Items.SCALP) - 1 | (0 if bare else 1 << Items.SCALP))
	if layers.has("hide_boots" + tag):
		layers["hide_boots" + tag].set_instance_shader_parameter("covered", mask & 1 << Items.WORN.find("iron_greaves"))

static var _cloak_mesh: ArrayMesh
## A heavy cloth hung from the shoulders, with a fur collar.
static func _cloak() -> ArrayMesh:
	if _cloak_mesh:
		return _cloak_mesh
	const U := 26
	const V := 22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, j: int, inset: float) -> Vector3:
		var u := i * 2.0 / U - 1.0
		var v := float(j) / V
		var th := u * lerpf(1.62, 1.30, smoothstep(0.0, 0.25, v))
		var wide := lerpf(0.125, 0.245, smoothstep(0.0, 0.16, v)) + v * 0.045 - inset
		var deep := lerpf(0.092, 0.150, smoothstep(0.0, 0.2, v)) + v * 0.05 - inset
		var fold := 1.0 + (sin(u * 13.0) * 0.05 + sin(u * 23.0 + 1.0) * 0.025) * smoothstep(0.12, 0.7, v)
		return Vector3(sin(th) * wide * fold, 1.500 - v * 0.90 - absf(u) * 0.075 * smoothstep(0.0, 0.16, v), -0.018 - cos(th) * deep * fold)
	var put := func(p: Vector3, n: Vector3, c: Color, kind: float, low: float) -> void:
		st.set_normal(n)
		st.set_color(c)
		st.set_uv(Vector2(p.x, p.y))
		st.set_uv2(Vector2(p.z, kind))
		var y := (1.40 - p.y) / 0.31  # chain of three bones down the back
		var bones := PackedInt32Array([Rig.CHEST, Rig.CAPE1, Rig.CAPE2, Rig.CAPE3])
		var w := PackedFloat32Array([0, 0, 0, 0])
		if y <= 0.0: w[0] = 1.0
		else:
			var k := minf(y, 2.999)
			var a := int(k)
			var f := smoothstep(0.0, 1.0, k - a)
			w[a] = 1.0 - f
			w[a + 1] = f
		if low > 0.5: w = PackedFloat32Array([1, 0, 0, 0])
		st.set_bones(bones)
		st.set_weights(w)
		st.add_vertex(p)
	for side in 2:
		var inset := 0.007 * side
		for j in V:
			for i in U:
				var q := []
				for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var p: Vector3 = at.call(i + o.x, j + o.y, inset)
					var du: Vector3 = at.call(i + o.x + 1, j + o.y, inset) - at.call(i + o.x - 1, j + o.y, inset)
					var dv: Vector3 = at.call(i + o.x, j + o.y + 1, inset) - at.call(i + o.x, j + o.y - 1, inset)
					var n := du.cross(dv).normalized()
					if n.dot(Vector3(p.x, 0, p.z + 0.018)) < 0.0: n = -n
					q.append([p, n if side == 0 else -n])
				var outward: bool = (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0]).dot(q[0][1]) < 0.0
				for k: int in ([0, 1, 2, 0, 2, 3] if outward else [0, 2, 1, 0, 3, 2]):
					var shade := 0.72 if side else 1.0
					put.call(q[k][0], q[k][1], Color(shade, shade, shade, 1.0 if side == 0 else 0.7), 1.0, 0.0)
	# collar
	const R := 30
	const T := 9
	var ring := func(i: int, k: int) -> Array:
		var a := TAU * i / R
		var b := TAU * k / T
		var c := Vector3(sin(a) * 0.124, 1.474 - 0.034 * cos(a) - absf(sin(a)) * 0.026, -0.016 + cos(a) * 0.098)
		var n := Vector3(sin(a) * cos(b), sin(b), cos(a) * cos(b))
		return [c + n * Vector3(1.15, 0.9, 1.15) * (0.044 + 0.005 * sin(i * 2.4 + k * 1.7)), n]
	for i in R:
		for k in T:
			var q := [ring.call(i, k), ring.call(i + 1, k), ring.call(i + 1, k + 1), ring.call(i, k + 1)]
			for j: int in [0, 2, 1, 0, 3, 2]:
				put.call(q[j][0], q[j][1], Color(0.70, 0.60, 0.46, 0.9), 3.0, 1.0)
	st.index()
	_cloak_mesh = st.commit()
	return _cloak_mesh

func hold(item: String) -> void:
	if item == held:
		return
	held = item
	hand.rotation.x = 1.80 if Items.DEF.get(item, {}).has("chop") else 1.32  # an axe bites edge first
	hand.mesh = Meshes.item_mesh(item) if item != "" else null
	if light:
		light.queue_free()
		light = null
	if Items.DEF.get(item, {}).get("light", false):
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.7, 0.4) if item == "torch" else Color(0.45, 0.9, 1.0)
		light.omni_range = 11.0
		light.light_energy = 1.5
		light.position = Vector3(0, 1.8, 0.5)
		add_child(light)

func attack(big := false) -> void:
	swing = 1.0
	blows += 1
	heavy = big

# ---------------------------------------------------------------- motion

static func _q(x: float, y := 0.0, z := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(x, y, z))

## Recorded motions, by name.
static var _moves: AnimationLibrary
static var _tracks := {}  # name -> [animation, track of each bone, track of the hips' place, whether it goes round]
const ROUND_AND_ROUND := ["climb_wall", "freefall", "idle_subtle", "Sword_Idle"]

## Puts a motion at a moment into a pose, and returns where the hips are.
static func play(n: String, t: float, into: Array[Quaternion]) -> Vector3:
	if not _tracks.has(n):
		if _moves == null: _moves = load("res://client/people/moves.res")
		var fresh := _moves.get_animation(n)
		var by := PackedInt32Array()
		by.resize(Rig.HAIR1)
		var place := 0
		for k in fresh.get_track_count():
			if fresh.track_get_type(k) == Animation.TYPE_ROTATION_3D: by[int(String(fresh.track_get_path(k)).get_slice(":b", 1))] = k
			else: place = k
		_tracks[n] = [fresh, by, place, n.ends_with("_Loop") or n in ROUND_AND_ROUND]
	var q: Array = _tracks[n]
	var m: Animation = q[0]
	t = fposmod(t, m.length) if q[3] else clampf(t, 0.0, m.length)
	for b in Rig.HAIR1: into[b] = m.rotation_track_interpolate(q[1][b], t)
	return m.position_track_interpolate(q[2], t)

static func _blank() -> Array[Quaternion]:
	var t: Array[Quaternion] = []
	t.resize(Rig.COUNT)
	t.fill(Quaternion.IDENTITY)
	return t

## Two motions at once, k of the second. Returns the hips.
static func _both(a: String, ta: float, b: String, tb: float, k: float, into: Array[Quaternion]) -> Vector3:
	if k <= 0.001: return play(a, ta, into)
	if k >= 0.999: return play(b, tb, into)
	var other := _blank()
	var h := play(a, ta, into)
	var h2 := play(b, tb, other)
	for i in Rig.HAIR1: into[i] = into[i].slerp(other[i], k)
	return h.lerp(h2, k)

## [motion, how fast the ground goes by in it, metres of ground in one round]. All begin as the left foot comes down.
const GAITS := [["Walk_Loop", 1.07, 1.43], ["Jog_Fwd_Loop", 5.5, 5.15], ["Sprint_Loop", 8.5, 5.65]]

func _stride(dt: float, speed: float, into: Array[Quaternion]) -> Vector3:
	var i := 0 if speed < GAITS[1][1] else 1
	var a: Array = GAITS[i]
	var b: Array = GAITS[i + 1]
	var k := clampf((speed - a[1]) / (b[1] - a[1]), 0.0, 1.0)
	var back := cos(way) < -0.2  # going backwards is the same steps the other way round
	phase = fposmod(phase + speed * dt / lerpf(a[2], b[2], k) * (-1.0 if back else 1.0), 1.0)
	var h := _both(a[0], phase * _span(a[0]), b[0], phase * _span(b[0]), k, into)
	var turn := wrapf(way + PI, -PI, PI) if back else way
	if absf(turn) > 0.01:  # hips and legs go where we are going, the chest keeps facing where we look
		into[Rig.HIPS] = _q(0, turn) * into[Rig.HIPS]
		into[Rig.SPINE] = _q(0, -turn * 0.45) * into[Rig.SPINE]
		into[Rig.CHEST] = _q(0, -turn * 0.40) * into[Rig.CHEST]
		into[Rig.HEAD] = _q(0, -turn * 0.15) * into[Rig.HEAD]
		h = Vector3(h.x, h.y, 0).lerp(h, cos(turn))
	return h

static func _span(n: String) -> float:
	if not _tracks.has(n): play(n, 0.0, _blank())
	return (_tracks[n][0] as Animation).length

## [motion, where in it a blow begins, how much faster it goes]: each lands 0.14 s after the button, or 0.42 s if great.
const SWORD := [["Sword_Regular_A", 0.08, 1.2], ["Sword_Regular_B", 0.10, 1.2]]
const FIST := [["Punch_Jab", 0.02, 1.0], ["Punch_Cross", 0.05, 1.2]]
const AXE := [["TreeChopping_Loop", 0.78, 2.4]]
const PICK := [["mining", 0.19, 2.4]]
const SPEAR := [["spear_thrust", 0.22, 2.2]]
const CAST := [["OverhandThrow", 0.17, 1.5]]

func _blow(into: Array[Quaternion]) -> Vector3:
	var it: Dictionary = Items.DEF.get(held, {})
	var spear := "spear" in held
	if heavy:
		var t := (1.0 - swing) / 1.25
		if spear: return play("spear_thrust", 0.07 + t * 1.1, into)
		if held in ["", "-"] or it.has("chop") or it.has("mine"): return play("two_handed_overhead_slam", 0.09 + t * 1.5, into)
		return play("Sword_Attack", t + maxf(t - 0.52, 0.0) * 1.3, into)
	var set_: Array = FIST if held in ["", "-"] else SPEAR if spear else CAST if held == "rod" else AXE if it.has("chop") else PICK if it.has("mine") else SWORD
	var m: Array = set_[(blows - 1) % set_.size()]
	return play(m[0], m[1] + (1.0 - swing) / 2.7 * m[2], into)

## Begins another motion, melting into it over so many seconds.
func _begin(n: String, secs: float) -> void:
	if n == move: return
	from = base.duplicate()
	from_hip = base_hip
	fade = secs if move != "" else 0.0
	move = n
	since = 0.0

func animate(dt: float, a: int, speed: float) -> void:
	if a in [ATTACK, HEAVY] and swing <= 0.0:
		attack(a == HEAVY)
	if plunging and swing > 0.0: swing = maxf(swing - dt * 1.35, 0.62)
	else: swing = maxf(swing - dt * (1.25 if heavy else 2.7), 0.0)
	clock += dt
	hitch = 1.0 if a == HIT and anim != HIT else maxf(hitch - dt * 2.6, 0.0)
	tumble = tumble + dt / Bosses.ROLL if a == ROLL else 0.0
	# the body has a velocity of its own: it tells which way the feet go, and what hangs behind
	var here := global_position if is_inside_tree() else Vector3.ZERO
	var vel := (here - was) / dt if was != Vector3.INF and dt > 0.0 and here.distance_to(was) < 6.0 else Vector3.ZERO
	was = here
	var side_on := global_basis.inverse() * vel if is_inside_tree() else Vector3.ZERO
	var off := atan2(side_on.x, side_on.z) if Vector2(side_on.x, side_on.z).length() > 1.2 and a in [RUN, ATTACK, HEAVY, IDLE] else 0.0
	way = lerp_angle(way, off if absf(off) > 0.45 else 0.0, 1.0 - exp(-dt * 12.0))
	var act := a
	if a in [ATTACK, HEAVY]: act = RUN if speed > 0.6 else IDLE
	if anim == AIR and act not in [AIR, CLIMB, ROLL, SWIM]:  # down again
		hard = drop > 13.0
		land = 0.85 if hard else 0.36
		sink_v -= clampf(drop, 0.0, 20.0) * (0.10 if act in [RUN, SPRINT] else 0.03)
	if act != IDLE: land = 0.0
	land = maxf(land - dt, 0.0)
	if act == AIR: drop = lerpf(drop, -vel.y, 1.0 - exp(-dt * 40.0))
	else: drop = 0.0
	var hitting := swing > 0.0 and act not in [CLIMB, ROLL, HIT, SWIM, DEAD]
	fidget = fidget - dt if act == IDLE and not hitting and not guarding else 9.0
	if fidget < -_span("idle_shakeoff"): fidget = randf_range(11.0, 24.0)

	# which motion, and how quickly the last one gives way to it
	var n: String = ["idle", "go", "air", "climb", "", "swim", "", "go", "roll", "", "hit", "dead"][act]
	var quick: float = {"idle": 0.20, "go": 0.13, "air": 0.10, "climb": 0.14, "swim": 0.30, "roll": 0.05, "hit": 0.05, "dead": 0.15}[n]
	if act == CLIMB and over > 0.0: n = "over"
	elif n == "idle":
		if land > 0.0:
			n = "land"
			quick = 0.06
		elif guarding and held not in ["", "-"]: n = "guard"
		elif fidget < 0.0:
			n = "restless"
			quick = 0.35
	var stepping := hitting and act in [RUN, SPRINT, AIR]  # a blow on the move is struck from the waist up
	if hitting:
		n = "blow %d %s" % [blows, "on the move" if stepping else ""]
		quick = 0.07
	elif move.begins_with("blow") and n in ["idle", "guard"]: quick = 0.28
	_begin(n, quick)
	since += dt

	var t := _blank()
	var hip := Vector3(0, Rig.HIP_Y, 0)
	var free_legs := act in [AIR, ROLL, CLIMB, SWIM, DEAD]
	var lift := 0.0  # stands this much taller than recorded
	match act:
		RUN, SPRINT: hip = _stride(dt, speed, t)
		AIR:  # the moment in the leap follows from how fast we rise or fall, so any height comes out right
			var k := clampf((8.2 + drop) / 16.4, 0.0, 1.0)
			hip = _both("jump_2", lerpf(0.05, 0.97, k), "freefall", clock, smoothstep(9.5, 15.0, drop), t)
			var fast := smoothstep(2.5, 5.0, Vector2(vel.x, vel.z).length()) * (1.0 - smoothstep(0.55, 1.0, k))
			if fast > 0.0:  # a running leap keeps its stride open
				var open := _blank()
				var h := play("Jog_Fwd_Loop", (0.40 if phase < 0.5 else 0.90) * _span("Jog_Fwd_Loop"), open)
				for b in Rig.HAIR1: t[b] = t[b].slerp(open[b], fast * 0.85)
				hip = hip.lerp(h, fast * 0.85)
		ROLL:
			hip = _tuck(t)
		HIT:
			hip = play("Hit_Chest", (1.0 - hitch) * 0.33, t) + Vector3(0, -0.07, -0.08) * hitch
			t[Rig.HIPS] = _q(-0.14 * hitch, 0.22 * hitch) * t[Rig.HIPS]
			t[Rig.SPINE] = t[Rig.SPINE] * _q(0.22 * hitch)
		CLIMB:
			if over > 0.0: hip = play("ClimbUp_1m", over * _span("ClimbUp_1m"), t)
			else:
				phase = fposmod(phase + speed * dt / 2.2 * (-1.0 if side_on.y < -0.3 else 1.0), 1.0)
				hip = play("climb_wall", phase * _span("climb_wall"), t)
		SWIM:
			var go := smoothstep(0.3, 1.8, speed)
			phase = fposmod(phase + dt * lerpf(0.30, 0.45 + speed * 0.09, go), 1.0)
			hip = _both("Swim_Idle_Loop", phase * _span("Swim_Idle_Loop"), "Swim_Fwd_Loop", phase * _span("Swim_Fwd_Loop"), go, t) + Vector3(0, 1.32, 0)  # it was recorded with the water at 0
		DEAD: hip = play("Death01", since * 1.15, t)
		_:
			if n == "land": hip = play("Jump_Land", 0.04 + since * 1.35, t) if hard else play("jump_2", 1.02 + since * 1.5, t)
			elif n == "guard": hip = play("Sword_Idle", clock, t)
			else:
				hip = play("idle_shakeoff", -fidget, t) if n == "restless" else play("idle_subtle", clock * 0.8, t)
				lift = 0.022
				var shift := sin(clock * 0.37)  # weight from leg to leg
				hip.x += shift * 0.014
				t[Rig.HIPS] = _q(0, shift * 0.03, -shift * 0.03) * t[Rig.HIPS]
				t[Rig.SPINE] = t[Rig.SPINE] * _q(0, 0, shift * 0.03)
	if hitting:
		var q := _blank()
		var h := _blow(q)
		if stepping:
			var waist := t[Rig.HIPS].slerp(q[Rig.HIPS], 0.6)
			t[Rig.SPINE] = t[Rig.HIPS].inverse() * waist * q[Rig.SPINE]
			for b in range(Rig.CHEST, Rig.HAIR1):
				if (b - Rig.L) % 11 < Rig.THIGH or b < Rig.L: t[b] = q[b]
		else:
			t = q
			hip = h

	var k_ := smoothstep(0.0, 1.0, clampf(since / fade, 0.0, 1.0)) if fade > 0.0 else 1.0
	if k_ < 1.0:
		for b in Rig.HAIR1: t[b] = from[b].slerp(t[b], k_)
		hip = from_hip.lerp(hip, k_)
	base = t.duplicate()
	base_hip = hip
	pose = t

	# on top of it: weight, balance, and where we look
	sink_v += (-sink * 190.0 - sink_v * 19.0) * dt
	sink = clampf(sink + sink_v * dt, -0.30, 0.04)
	anim = act
	var yaw_ := global_rotation.y if is_inside_tree() else 0.0
	var want := Vector2.ZERO
	if act in [RUN, SPRINT] and dt > 0.0:
		var gain := (vel - was_vel) / dt
		want = Vector2(clampf(wrapf(yaw_ - was_yaw, -PI, PI) / dt * speed * 0.012, -0.20, 0.20), clampf(gain.dot(Vector3(sin(yaw_), 0, cos(yaw_))) * 0.004, -0.13, 0.13))
	was_yaw = yaw_
	was_vel = vel
	bank = bank.lerp(want, 1.0 - exp(-dt * 7.0))
	if not free_legs:
		pose[Rig.SPINE] = pose[Rig.SPINE] * _q(-sink * 1.2)
	if a not in [CLIMB, SWIM, ROLL, DEAD]:
		pose[Rig.NECK] = pose[Rig.NECK] * _q(-look.y * 0.35, look.x * 0.35)
		pose[Rig.HEAD] = pose[Rig.HEAD] * _q(-look.y * 0.35, look.x * 0.45)
	if held not in ["", "-"] and act not in [SWIM, CLIMB]:
		if not hitting and n != "guard":  # carry it ready, not trailing on the ground
			var ease_ := k_ if move.begins_with("idle") or move == "go" else 1.0
			pose[Rig.R + Rig.UARM] = pose[Rig.R + Rig.UARM].slerp(_q(-0.10, 0, -0.16), 0.5 * ease_)
			pose[Rig.R + Rig.FARM] = pose[Rig.R + Rig.FARM].slerp(_q(-0.85), (0.6 if act == IDLE else 0.25) * ease_)
		pose[Rig.R + Rig.FING] = _q(0, 0, 1.28); pose[Rig.R + Rig.TIP] = _q(0, 0, 1.42); pose[Rig.R + Rig.THUMB] = _q(0, 0, 0.52)

	# feet find the floor: up on a step, down a slope
	var low := 0.0
	var ankles := [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var g := 0.0
		if not free_legs:
			ankles[i] = _ankle(i, hip)
			if ground.is_valid():
				var y: float = ground.call(Basis(Vector3.UP, yaw_) * Vector3(ankles[i].x, 0, ankles[i].z))
				if not is_nan(y): g = clampf(y, -0.34, 0.34)
		floor_y[i] = lerpf(floor_y[i], g, 1.0 - exp(-dt * 16.0))
		low = minf(low, floor_y[i])
	var at := hip
	if not free_legs:
		at.y += low + sink + lift
		if bank.length() > 0.002:  # the whole body tips about the feet
			var tip := _q(bank.y, 0, -bank.x)
			at = tip * at
			pose[Rig.HIPS] = tip * pose[Rig.HIPS]
			for i in 2: ankles[i] = (tip * ankles[i]).lerp(ankles[i], 0.6)
		for i in 2:
			_plant(i, at, ankles[i] + Vector3(0, floor_y[i], 0))
	_hang(dt, vel)
	rig.set_bone_pose_position(Rig.HIPS, at)
	for b in Rig.COUNT:
		rig.set_bone_pose_rotation(b, pose[b])
	if a == ROLL:  # whatever part of the body is lowest is the one that rests on the ground
		var under := INF
		for part: Array in ROUND: under = minf(under, rig.get_bone_global_pose(part[0]).origin.y - part[1])
		at.y -= under
		base_hip.y = at.y
		rig.set_bone_pose_position(Rig.HIPS, at)
	hand.visible = a not in [CLIMB, SWIM, ROLL]
	next_blink -= dt
	if next_blink < 0.16:
		body.set_blend_shape_value(Look.SHAPES.size(), 1.0 - absf(next_blink - 0.08) / 0.08 if next_blink > 0.0 else 0.0)
		if next_blink <= 0.0: next_blink = randf_range(1.6, 5.5)

## A dodge, over one shoulder and up again. Returns the hips.
func _tuck(t: Array[Quaternion]) -> Vector3:
	var tuck := smoothstep(0.02, 0.24, tumble) * (1.0 - smoothstep(0.62, 0.96, tumble))
	t[Rig.SPINE] = _q(0.55 * tuck); t[Rig.CHEST] = _q(0.45 * tuck)
	t[Rig.NECK] = _q(0.35 * tuck); t[Rig.HEAD] = _q(0.50 * tuck)
	for i in 2:
		var side := Rig.L if i == 0 else Rig.R
		var s := 1.0 if i == 0 else -1.0
		t[side + Rig.THIGH] = _q(-0.35 - 1.75 * tuck, 0, s * 0.10)
		t[side + Rig.SHIN] = _q(0.55 + 1.65 * tuck)
		t[side + Rig.FOOT] = _q(0.30 * tuck)
		t[side + Rig.UARM] = _q(-0.55 - 0.65 * tuck, 0, s * (0.25 + 0.15 * tuck))
		t[side + Rig.FARM] = _q(-0.6 - 1.0 * tuck)
		t[side + Rig.FING] = _q(0, 0, -s * 0.77); t[side + Rig.TIP] = _q(0, 0, -s * 0.86)
	var turn := smoothstep(0.0, 1.0, clampf(tumble * 1.08, 0.0, 1.0))
	t[Rig.HIPS] = _q(TAU * turn) * _q(0, 0, 0.30 * sin(PI * turn))
	return Vector3(0, lerpf(Rig.HIP_Y - 0.10, 0.40, tuck), 0.05 * tuck)

func _ankle(i: int, hip: Vector3) -> Vector3:
	var side := Rig.L if i == 0 else Rig.R
	var thigh := pose[Rig.HIPS] * pose[side + Rig.THIGH]
	return hip + pose[Rig.HIPS] * Vector3(0.088 if i == 0 else -0.088, -0.02, 0) - thigh * Vector3(0, Rig.THIGH_LEN, 0) - thigh * pose[side + Rig.SHIN] * Vector3(0, Rig.SHIN_LEN, 0)

## Bends hip and knee so that the ankle comes to a point, the knee still facing its own way and the foot as it was.
func _plant(i: int, hip: Vector3, ankle: Vector3) -> void:
	if _ankle(i, hip).distance_squared_to(ankle) < 0.000004: return
	var side := Rig.L if i == 0 else Rig.R
	var qh := pose[Rig.HIPS]
	var thigh := qh * pose[side + Rig.THIGH]
	var foot := thigh * pose[side + Rig.SHIN] * pose[side + Rig.FOOT]
	var to := ankle - hip - qh * Vector3(0.088 if i == 0 else -0.088, -0.02, 0)
	const A := Rig.THIGH_LEN
	const B := Rig.SHIN_LEN
	var d := clampf(to.length(), 0.22, A + B - 0.002)
	var down := to.normalized()
	var hinge := thigh * Vector3.RIGHT
	hinge = (hinge - down * hinge.dot(down)).normalized()
	var fold := PI - acos(clampf((A * A + B * B - d * d) / (2.0 * A * B), -1.0, 1.0))
	var fore := acos(clampf((A * A + d * d - B * B) / (2.0 * A * d), -1.0, 1.0))
	thigh = Quaternion(Basis(hinge, -down, hinge.cross(-down))) * Quaternion(Vector3.RIGHT, -fore)
	pose[side + Rig.THIGH] = qh.inverse() * thigh
	pose[side + Rig.SHIN] = Quaternion(Vector3.RIGHT, fold)
	pose[side + Rig.FOOT] = (thigh * pose[side + Rig.SHIN]).inverse() * foot

## Hair and cloak swing behind on a damped spring, pushed by the air.
func _hang(dt: float, vel: Vector3) -> void:
	var v := global_basis.inverse() * vel if is_inside_tree() else Vector3.ZERO
	var want := Vector2(clampf(v.z * 0.085 - v.y * 0.045 + 0.04, -0.12, 1.15) + sin(clock * 5.3) * 0.012 * v.length(), clampf(-v.x * 0.07, -0.5, 0.5))
	trail_v += ((want - trail) * 70.0 - trail_v * 11.0) * dt
	trail = (trail + trail_v * dt).clamp(Vector2(-0.25, -0.7), Vector2(1.4, 0.7))
	var tilt := pose[Rig.HIPS].get_euler().x + pose[Rig.SPINE].get_euler().x + pose[Rig.CHEST].get_euler().x
	var wave := sin(clock * 7.0) * 0.05 * clampf(v.length() / 6.0, 0.0, 1.0)
	var head := pose[Rig.HEAD].get_euler().x + pose[Rig.NECK].get_euler().x
	pose[Rig.HAIR1] = _q(clampf(trail.x * 0.75 - tilt * 0.6 - head, -0.12, 1.2), 0, trail.y)
	pose[Rig.HAIR2] = _q(trail.x * 0.35 + wave, 0, trail.y * 0.6)
	pose[Rig.CAPE1] = _q(maxf(trail.x * 0.42 - tilt * 0.55, 0.0), 0, trail.y * 0.3)
	pose[Rig.CAPE2] = _q(maxf(trail.x * 0.30 + wave, -0.03), 0, trail.y * 0.3)
	pose[Rig.CAPE3] = _q(trail.x * 0.18 - wave * 1.4, 0, trail.y * 0.3)
