class_name Avatar
extends Node3D
## A person: one skinned body, the clothes they have on, and motion worked out in code.
## Meshes come from tools/bake.gd, and who they are from Look.

enum { IDLE, RUN, AIR, CLIMB, GLIDE, SWIM, ATTACK, SPRINT, ROLL, HEAVY, HIT }  # sent between machines: only ever add to the end
var build := 0
var rig: Skeleton3D
var skin: Skin
var body: MeshInstance3D
var layers := {}            ## mesh name -> MeshInstance3D
var worn := -1              ## one bit per garment, in the order of Items.WORN
var glider := Node3D.new()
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

var phase := 0.0
var clock := 0.0
var pose: Array[Quaternion] = []
var hips_at := Vector3.ZERO
var feet := [Vector3.ZERO, Vector3.ZERO]
var foot_pitch := [0.0, 0.0]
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
	glider.position.y = 2.02
	glider.visible = false
	add_child(glider)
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
	_make_glider()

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

func _make_glider() -> void:
	var st := Meshes.begin()
	for i in 6:
		var a := (i - 2.5) * 0.32
		Meshes.box(st, Transform3D(Basis(Vector3(0, 0, 1), -a), Vector3(sin(a) * 1.75, cos(a) * 1.75 - 0.75, 0)), Vector3(0.62, 0.04, 1.35), dye if i % 2 else Color(0.96, 0.90, 0.74))
	Meshes.rod(st, Vector3(-0.62, 0.05, 0), Vector3(-0.9, 0.75, 0), 0.02, 0.02, Meshes.WOOD, 5)
	Meshes.rod(st, Vector3(0.62, 0.05, 0), Vector3(0.9, 0.75, 0), 0.02, 0.02, Meshes.WOOD, 5)
	Meshes.rod(st, Vector3(-0.62, 0.05, 0), Vector3(0.62, 0.05, 0), 0.025, 0.025, Meshes.WOOD, 5)
	var m := MeshInstance3D.new()
	m.mesh = Meshes.finish(st, Meshes.plain())
	for c in glider.get_children():
		c.queue_free()
	glider.add_child(m)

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
	heavy = big

# ---------------------------------------------------------------- motion

static func _q(x: float, y := 0.0, z := 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(x, y, z))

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
	var t: Array[Quaternion] = []
	t.resize(Rig.COUNT)
	t.fill(Quaternion.IDENTITY)
	var act := a
	if a in [ATTACK, HEAVY]: act = RUN if speed > 0.6 else IDLE
	var hip := Vector3(0, Rig.HIP_Y, 0)
	var plant := [Vector3(0.105, 0.085, 0.0), Vector3(-0.105, 0.085, -0.03)]  # ankles
	var pitch := [0.0, 0.0]
	var free_legs := false  # posed by angle instead of planted
	var grip := 0.45        # how far the fingers curl
	var quick := 18.0
	match act:
		RUN, SPRINT:
			var v := clampf(speed / 8.6, 0.0, 1.15)
			var cycle := lerpf(1.25, 4.1, pow(v, 0.8))     # metres covered by two steps
			var travel := lerpf(0.66, 0.90, v)             # metres a foot stays down
			var duty := minf(travel / cycle, 0.62)
			phase = fposmod(phase + speed * dt / cycle, 1.0)
			for i in 2:
				var u := fposmod(phase + 0.5 * i, 1.0)
				var s := 1.0 if i == 0 else -1.0
				var z: float
				var y := 0.085
				if u < duty:  # on the ground the foot moves exactly as fast as the land
					var k := u / duty
					z = lerpf(0.42, -0.58, k) * travel
					var heel := smoothstep(0.50, 1.0, k)
					y += heel * lerpf(0.055, 0.115, v)
					pitch[i] = heel * lerpf(0.5, 0.95, v) - (1.0 - smoothstep(0.0, 0.18, k)) * 0.22
				else:
					var k := (u - duty) / (1.0 - duty)
					z = lerpf(-0.58, 0.42, smoothstep(-0.05, 0.92, k)) * travel + sin(k * PI) * 0.05
					y += lerpf(lerpf(0.055, 0.115, v), 0.0, k) + sin(pow(k, 0.72) * PI) * lerpf(0.07, 0.40, v)
					pitch[i] = lerpf(lerpf(0.5, 0.95, v), -0.22, smoothstep(0.0, 0.85, k)) + sin(k * PI) * 0.35 * v
				plant[i] = Vector3(lerpf(lerpf(0.085, 0.045, v), 0.11, absf(sin(way))) * s + sin(way) * z * 0.75, y, cos(way) * z * (1.0 if cos(way) > 0.0 else 0.8))
				pitch[i] *= cos(way)
			var w := phase * TAU
			hip.y += -lerpf(0.022, 0.070, v) - lerpf(0.012, 0.040, v) * cos(2.0 * (w - duty * PI))
			hip.x = -sin(w - duty * PI + PI * 0.5) * -0.014
			hip.z = lerpf(0.0, 0.07, v)
			var c := cos(w)
			var lean := lerpf(0.04, 0.30, v * v) * cos(way)
			t[Rig.HIPS] = _q(lean * 0.45, -0.16 * c * (0.5 + v * 0.5) + 0.35 * sin(way) * signf(cos(way) + 0.2), 0.03 * sin(w) - 0.05 * sin(way))
			t[Rig.SPINE] = _q(lean * 0.35, 0.12 * c - 0.30 * sin(way) * signf(cos(way) + 0.2), -0.02 * sin(w))
			t[Rig.CHEST] = _q(lean * 0.25, (0.14 + 0.16 * v) * c)
			t[Rig.HEAD] = _q(-lean * 0.75, -0.10 * c)
			var arc := lerpf(0.32, 0.92, v)
			for i in 2:
				var side := Rig.L if i == 0 else Rig.R
				var s := 1.0 if i == 0 else -1.0
				var f := -c * s  # +1 when this arm is forward
				t[side + Rig.UARM] = _q(-f * arc + 0.18 * v, -0.30 * s * v * maxf(f, 0.0), s * (0.13 + 0.05 * v))
				t[side + Rig.FARM] = _q(-(lerpf(0.30, 1.45, v) + f * 0.32 * v), 0, 0)
				t[side + Rig.CLAV] = _q(0, -f * 0.12 * v * s)
			grip = lerpf(0.5, 1.15, v)
			quick = 26.0
		AIR:
			var up := clampf(-drop * 0.10, -1.0, 1.0)  # +1 rising, -1 falling
			free_legs = true
			t[Rig.HIPS] = _q(0.10)
			t[Rig.SPINE] = _q(0.08 + 0.10 * up)
			t[Rig.HEAD] = _q(-0.12)
			t[Rig.L + Rig.THIGH] = _q(-0.75 - 0.25 * up, 0, 0.06); t[Rig.L + Rig.SHIN] = _q(1.15 + 0.2 * up)
			t[Rig.R + Rig.THIGH] = _q(-0.10 + 0.25 * up, 0, -0.06); t[Rig.R + Rig.SHIN] = _q(0.75)
			t[Rig.L + Rig.FOOT] = _q(0.45); t[Rig.R + Rig.FOOT] = _q(0.55)
			for s: float in [1.0, -1.0]:
				var side := Rig.L if s > 0 else Rig.R
				t[side + Rig.UARM] = _q(-0.55 - 0.35 * up * s, 0, s * lerpf(1.05, 0.45, up * 0.5 + 0.5) + sin(clock * 11.0 + s) * 0.05)
				t[side + Rig.FARM] = _q(-0.75)
			grip = 0.2
			quick = 12.0
		ROLL:  # over one shoulder and up again
			free_legs = true
			var tuck := smoothstep(0.02, 0.24, tumble) * (1.0 - smoothstep(0.62, 0.96, tumble))
			hip.y = lerpf(Rig.HIP_Y - 0.10, 0.40, tuck)
			hip.z = 0.05 * tuck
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
			grip = 0.9
			quick = 26.0
		HIT:
			hip += Vector3(0, -0.13 * hitch, -0.10 * hitch)
			plant = [Vector3(0.15, 0.085, 0.16), Vector3(-0.13, 0.085, -0.30)]
			t[Rig.HIPS] = _q(-0.16 * hitch, 0.25 * hitch)
			t[Rig.SPINE] = _q(0.42 * hitch, 0.15 * hitch); t[Rig.CHEST] = _q(0.28 * hitch)
			t[Rig.HEAD] = _q(0.30 * hitch, -0.2 * hitch)
			for s: float in [1.0, -1.0]:
				var side := Rig.L if s > 0 else Rig.R
				t[side + Rig.UARM] = _q(-0.45 * hitch, 0, s * (0.15 + 0.55 * hitch))
				t[side + Rig.FARM] = _q(-0.5 - 0.7 * hitch)
			quick = 30.0
		CLIMB:
			phase = fposmod(phase + speed * dt * 0.62, 1.0)
			free_legs = true
			for i in 2:
				var side := Rig.L if i == 0 else Rig.R
				var s := 1.0 if i == 0 else -1.0
				var k := sin(phase * TAU + PI * i)
				t[side + Rig.UARM] = _q(-2.45 - k * 0.42, 0, s * 0.30)
				t[side + Rig.FARM] = _q(-0.62 + k * 0.50)
				t[side + Rig.CLAV] = _q(0, 0, s * (0.16 + k * 0.10))
				t[side + Rig.THIGH] = _q(-1.05 + k * 0.42, 0, s * 0.42)
				t[side + Rig.SHIN] = _q(1.45 - k * 0.45)
				t[side + Rig.FOOT] = _q(-0.10)
			t[Rig.HIPS] = _q(0.06, 0, sin(phase * TAU) * 0.07)
			t[Rig.SPINE] = _q(0.05, 0, -sin(phase * TAU) * 0.10)
			t[Rig.HEAD] = _q(-0.35)
			hip.z = -0.04
			grip = 0.85
		GLIDE:
			free_legs = true
			var s0 := sin(clock * 2.2)
			for s: float in [1.0, -1.0]:
				var side := Rig.L if s > 0 else Rig.R
				t[side + Rig.UARM] = _q(-2.98, 0, s * 0.24)
				t[side + Rig.FARM] = _q(-0.10)
				t[side + Rig.CLAV] = _q(0, 0, s * 0.28)
				t[side + Rig.THIGH] = _q(0.16 + s0 * 0.10 * s, 0, s * 0.05)
				t[side + Rig.SHIN] = _q(0.42 + s0 * 0.10 * s)
				t[side + Rig.FOOT] = _q(0.55)
			t[Rig.HIPS] = _q(0.18, 0, s0 * 0.04)
			t[Rig.HEAD] = _q(-0.12)
			grip = 1.5
			quick = 9.0
		SWIM:
			phase = fposmod(phase + dt * (0.42 + speed * 0.20), 1.0)
			free_legs = true
			var go := clampf(speed / 2.5, 0.0, 1.0)
			var k := phase * TAU
			var pull := 0.5 - 0.5 * cos(k)
			for s: float in [1.0, -1.0]:
				var side := Rig.L if s > 0 else Rig.R
				t[side + Rig.UARM] = _q(lerpf(-1.15, lerpf(-2.7, -1.3, pull), go), 0, s * lerpf(0.55 + 0.25 * sin(k), lerpf(0.10, 1.05, pull), go))
				t[side + Rig.FARM] = _q(lerpf(-0.7, lerpf(-0.12, -0.95, pull), go))
				var kick := sin(k * 2.0 + (0.0 if s > 0 else PI))
				t[side + Rig.THIGH] = _q(-0.10 + kick * 0.34, 0, s * 0.08)
				t[side + Rig.SHIN] = _q(0.38 - kick * 0.26)
				t[side + Rig.FOOT] = _q(0.75)
			t[Rig.HIPS] = _q(lerpf(0.30, 1.02, go))
			t[Rig.SPINE] = _q(-0.10); t[Rig.CHEST] = _q(-0.12)
			t[Rig.NECK] = _q(lerpf(-0.10, -0.42, go)); t[Rig.HEAD] = _q(lerpf(-0.05, -0.38, go))
			grip = 0.12
			quick = 8.0
		_:
			var b := sin(clock * 1.7)          # breath
			var shift := sin(clock * 0.37)     # weight from leg to leg
			hip += Vector3(shift * 0.016, -0.002 - absf(shift) * 0.003, 0)
			t[Rig.HIPS] = _q(0.0, shift * 0.03, -shift * 0.035)
			t[Rig.SPINE] = _q(0.025 + b * 0.008, 0, shift * 0.03)
			t[Rig.CHEST] = _q(-0.02 - b * 0.018, 0, shift * 0.012)
			t[Rig.HEAD] = _q(b * 0.010, sin(clock * 0.23) * 0.10)
			for s: float in [1.0, -1.0]:
				var side := Rig.L if s > 0 else Rig.R
				t[side + Rig.UARM] = _q(0.04 + b * 0.012, -0.10 * s, s * (0.125 + b * 0.008))
				t[side + Rig.FARM] = _q(-0.24 - b * 0.02)
				t[side + Rig.CLAV] = _q(0, 0, s * b * 0.012)
			quick = 9.0
	if a not in [CLIMB, GLIDE, SWIM, ROLL]:
		t[Rig.NECK] = t[Rig.NECK] * _q(-look.y * 0.35, look.x * 0.35)
		t[Rig.HEAD] = t[Rig.HEAD] * _q(-look.y * 0.35, look.x * 0.45)
		if held != "" and held != "-":  # carry it ready, not trailing on the ground
			t[Rig.R + Rig.UARM] = t[Rig.R + Rig.UARM].slerp(_q(-0.10, 0, -0.16), 0.5)
			t[Rig.R + Rig.FARM] = t[Rig.R + Rig.FARM].slerp(_q(-0.85), 0.6 if act == IDLE else 0.2)
	if swing > 0.0 and a not in [CLIMB, GLIDE, ROLL, HIT]:
		if heavy:
			hip += _cleave(t, 1.0 - swing)
		else: _strike(t, 1.0 - swing)
		quick = 34.0
	for i in 2:  # hands
		var side := Rig.L if i == 0 else Rig.R
		var s := 1.0 if i == 0 else -1.0
		var g := grip
		if i == 1 and (held not in ["", "-"] or swing > 0.0) and a not in [SWIM]: g = 1.5
		t[side + Rig.FING] = _q(0, 0, -s * g * 0.85)
		t[side + Rig.TIP] = _q(0, 0, -s * g * 0.95)
		t[side + Rig.THUMB] = _q(0, 0, -s * g * 0.35)

	# the body has weight: knees give on landing
	if anim == AIR and act != AIR and act not in [GLIDE, CLIMB, ROLL]:
		sink_v -= clampf(-drop, 0.0, 16.0) * 0.17
	drop = lerpf(drop, -vel.y if act != AIR else minf(-vel.y, 30.0), 0.5) if act == AIR else -vel.y
	if act == AIR: drop = -vel.y
	sink_v += (-sink * 190.0 - sink_v * 19.0) * dt
	sink = clampf(sink + sink_v * dt, -0.34, 0.05)
	anim = act
	hip.y += sink
	t[Rig.SPINE] = t[Rig.SPINE] * _q(-sink * 1.2)

	var w := 1.0 - exp(-dt * quick)
	hips_at = hips_at.lerp(hip, w) if hips_at != Vector3.ZERO else hip
	for b in Rig.COUNT:
		if b < Rig.HAIR1:
			pose[b] = pose[b].slerp(t[b], w)
	if a == ROLL:  # the whole body goes round
		var turn := smoothstep(0.0, 1.0, clampf(tumble * 1.08, 0.0, 1.0))
		pose[Rig.HIPS] = _q(TAU * turn) * _q(0, 0, 0.30 * sin(PI * turn))
	# feet find the floor: up on a step, down a slope
	var low := 0.0
	for i in 2:
		var g := 0.0
		if not free_legs and ground.is_valid():
			var p: Vector3 = Basis(Vector3.UP, global_rotation.y) * Vector3(plant[i].x, 0, plant[i].z)
			var y: float = ground.call(p)
			if not is_nan(y): g = clampf(y, -0.34, 0.34)
		floor_y[i] = lerpf(floor_y[i], g, 1.0 - exp(-dt * 16.0))
		low = minf(low, floor_y[i])
		feet[i] = (feet[i] as Vector3).lerp(plant[i], w)
		foot_pitch[i] = lerpf(foot_pitch[i], pitch[i], w)
	var at := hips_at + Vector3(0, low, 0)
	if not free_legs:
		for i in 2:
			_reach(i, at, feet[i] + Vector3(0, floor_y[i], 0), foot_pitch[i])
	else:
		for i in 2: feet[i] = Vector3(feet[i].x, 0.085, 0)
	_hang(dt, vel)
	rig.set_bone_pose_position(Rig.HIPS, at)
	for b in Rig.COUNT:
		rig.set_bone_pose_rotation(b, pose[b])
	if a == ROLL:  # whatever part of the body is lowest is the one that rests on the ground
		var under := INF
		for part: Array in ROUND: under = minf(under, rig.get_bone_global_pose(part[0]).origin.y - part[1])
		at.y -= under
		hips_at.y = at.y
		rig.set_bone_pose_position(Rig.HIPS, at)
	glider.visible = a == GLIDE
	hand.visible = a not in [CLIMB, GLIDE, SWIM, ROLL]
	next_blink -= dt
	if next_blink < 0.16:
		body.set_blend_shape_value(Look.SHAPES.size(), 1.0 - absf(next_blink - 0.08) / 0.08 if next_blink > 0.0 else 0.0)
		if next_blink <= 0.0: next_blink = randf_range(1.6, 5.5)

## Bends hip and knee so the ankle lands on a point, and keeps the sole at its own angle.
func _reach(i: int, hip: Vector3, ankle: Vector3, tilt: float) -> void:
	var side := Rig.L if i == 0 else Rig.R
	var s := 1.0 if i == 0 else -1.0
	var qh := pose[Rig.HIPS]
	var v := qh.inverse() * (ankle - hip) - Vector3(0.088 * s, -0.02, 0)
	const A := Rig.THIGH_LEN
	const B := Rig.SHIN_LEN
	var d := clampf(v.length(), 0.22, A + B - 0.003)
	var fold := PI - acos(clampf((A * A + B * B - d * d) / (2.0 * A * B), -1.0, 1.0))
	var fore := acos(clampf((A * A + d * d - B * B) / (2.0 * A * d), -1.0, 1.0))
	var thigh := Quaternion(Vector3.RIGHT, atan2(-v.z, -v.y)) * Quaternion(Vector3.BACK, atan2(v.x, Vector2(v.y, v.z).length())) * Quaternion(Vector3.RIGHT, -fore)
	var out := Quaternion(Vector3.UP, 0.12 * s)  # toes turn out a little
	pose[side + Rig.THIGH] = thigh
	pose[side + Rig.SHIN] = Quaternion(Vector3.RIGHT, fold)
	pose[side + Rig.FOOT] = (qh * thigh * pose[side + Rig.SHIN]).inverse() * out * Quaternion(Vector3.RIGHT, tilt)
	pose[side + Rig.TOE] = Quaternion(Vector3.RIGHT, -maxf(tilt, 0.0) * 0.75)

## A swing with whatever is held, or a punch: wind up, strike, settle.
func _strike(t: Array[Quaternion], k: float) -> void:
	var wind := smoothstep(0.0, 0.22, k) * (1.0 - smoothstep(0.24, 0.42, k))
	var hit := smoothstep(0.24, 0.42, k) * (1.0 - smoothstep(0.62, 1.0, k))
	var on := maxf(wind, hit)
	var arm := Rig.R + Rig.UARM
	var fore := Rig.R + Rig.FARM
	t[Rig.SPINE] = t[Rig.SPINE] * _q(hit * 0.16 - wind * 0.06, hit * 0.34 - wind * 0.30)
	t[Rig.CHEST] = t[Rig.CHEST] * _q(hit * 0.10, hit * 0.42 - wind * 0.36)
	t[Rig.HEAD] = t[Rig.HEAD] * _q(0, -hit * 0.55 + wind * 0.50)
	if held in ["", "-"]:
		t[arm] = t[arm].slerp(_q(0.55, 0, -0.35).slerp(_q(-1.50, 0.10, 0.10), hit), on)
		t[fore] = t[fore].slerp(_q(-2.0).slerp(_q(-0.12), hit), on)
	else:
		t[arm] = t[arm].slerp(_q(-2.35, 0.25, -0.55).slerp(_q(-0.72, 0.55, 0.30), hit), on)
		t[fore] = t[fore].slerp(_q(-1.35).slerp(_q(-0.22), hit), on)
	t[Rig.L + Rig.UARM] = t[Rig.L + Rig.UARM].slerp(_q(-0.75 + hit * 1.1, 0, 0.35), on * 0.8)
	t[Rig.L + Rig.FARM] = t[Rig.L + Rig.FARM].slerp(_q(-1.35), on * 0.8)

## A great blow with both hands: over the shoulder, held there, then down through it.
func _cleave(t: Array[Quaternion], k: float) -> Vector3:
	var wind := smoothstep(0.0, 0.26, k) * (1.0 - smoothstep(0.38, 0.48, k))
	var hit := smoothstep(0.38, 0.48, k) * (1.0 - smoothstep(0.70, 1.0, k))
	var on := maxf(wind, hit)
	var bare := held in ["", "-"]
	t[Rig.HIPS] = t[Rig.HIPS] * _q(hit * 0.22 - wind * 0.08, hit * 0.20 - wind * 0.28)
	t[Rig.SPINE] = t[Rig.SPINE] * _q(hit * 0.34 - wind * 0.20, hit * 0.26 - wind * 0.30)
	t[Rig.CHEST] = t[Rig.CHEST] * _q(hit * 0.26 - wind * 0.16, hit * 0.30 - wind * 0.36)
	t[Rig.HEAD] = t[Rig.HEAD] * _q(-hit * 0.45 + wind * 0.25, -hit * 0.40 + wind * 0.65)
	t[Rig.R + Rig.UARM] = t[Rig.R + Rig.UARM].slerp((_q(0.70, 0, -0.45) if bare else _q(-2.85, 0.10, -0.40)).slerp(_q(-1.05, 0.40, 0.25), hit / maxf(on, 0.01)), on)
	t[Rig.R + Rig.FARM] = t[Rig.R + Rig.FARM].slerp(_q(-1.75).slerp(_q(-0.10), hit / maxf(on, 0.01)), on)
	t[Rig.L + Rig.UARM] = t[Rig.L + Rig.UARM].slerp(_q(-2.60, 0.45, -0.10).slerp(_q(-1.15, -0.55, -0.20), hit / maxf(on, 0.01)), on * (0.5 if bare else 1.0))
	t[Rig.L + Rig.FARM] = t[Rig.L + Rig.FARM].slerp(_q(-1.70).slerp(_q(-0.45), hit / maxf(on, 0.01)), on)
	return Vector3(0, -0.02 * wind - 0.15 * hit, -0.07 * wind + 0.13 * hit)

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
