class_name Avatar
extends Node3D
## The wanderer: a slim jointed figure in travelling clothes, animated in code.

const HIP := 0.90
const THIGH := 0.41
const SHIN := 0.44

enum { IDLE, RUN, AIR, CLIMB, GLIDE, SWIM, ATTACK, SPRINT }
const TUNICS: Array[Color] = [Color(0.18, 0.56, 0.72), Color(0.76, 0.36, 0.28), Color(0.38, 0.58, 0.32), Color(0.62, 0.42, 0.70), Color(0.85, 0.62, 0.24), Color(0.28, 0.40, 0.62)]
const HAIR: Array[Color] = [Color(0.48, 0.30, 0.18), Color(0.86, 0.70, 0.42), Color(0.20, 0.17, 0.18), Color(0.66, 0.32, 0.18), Color(0.82, 0.82, 0.86)]

var hips := Node3D.new()
var chest := Node3D.new()
var head := Node3D.new()
var arms: Array[Node3D] = []
var legs: Array[Node3D] = []
var shins: Array[Node3D] = []
var cape := Node3D.new()  ## whatever trails behind: the ponytail
var glider := Node3D.new()
var hand := MeshInstance3D.new()
var light: OmniLight3D
var anim := IDLE
var phase := 0.0
var swing := 0.0
var held := "-"

func setup(id: int) -> void:
	var tunic := TUNICS[id % TUNICS.size()]
	var hair := HAIR[(id * 3 + 1) % HAIR.size()]
	var skin := Color(0.93, 0.74, 0.58).lerp(Color(0.46, 0.30, 0.21), fposmod(id * 0.37, 1.0))
	var linen := Color(0.76, 0.66, 0.50)
	var pants := Color(0.42, 0.33, 0.25)
	var leather := Color(0.36, 0.24, 0.16)
	add_child(hips)
	hips.position.y = HIP
	hips.add_child(chest)
	var st := Meshes.begin()
	# shirt: narrow waist, loose hem over the hips
	_loft(st, [[-0.13, 0.168, 0.125], [-0.02, 0.150, 0.110], [0.10, 0.132, 0.098], [0.26, 0.158, 0.112], [0.38, 0.175, 0.112], [0.45, 0.130, 0.090], [0.49, 0.055, 0.055]], linen)
	_loft(st, [[-0.005, 0.156, 0.116], [0.045, 0.150, 0.112]], leather)
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0.112)), Vector3(0.05, 0.05, 0.02), Color(0.82, 0.68, 0.36))
	Meshes.blob(st, Vector3(-0.155, -0.05, -0.02), Vector3(0.045, 0.075, 0.07), leather, 0.03, 1)
	Meshes.box(st, Transform3D(Basis(Vector3.BACK, 0.62), Vector3(0, 0.23, 0.008)), Vector3(0.035, 0.56, 0.245), leather)
	# a scarf in the wanderer's own colour, so friends can tell each other apart
	_loft(st, [[0.415, 0.120, 0.105], [0.455, 0.105, 0.098], [0.50, 0.078, 0.080]], tunic)
	_put(chest, st)
	chest.add_child(head)
	head.position.y = 0.50
	st = Meshes.begin()
	Meshes.rod(st, Vector3(0, -0.04, 0), Vector3(0, 0.07, 0.005), 0.046, 0.044, skin, 8, false)
	_loft(st, [[0.035, 0.030, 0.034, 0.030], [0.055, 0.062, 0.070, 0.014], [0.100, 0.083, 0.095, 0.004], [0.150, 0.093, 0.106, 0.0], [0.200, 0.091, 0.105, -0.004], [0.245, 0.066, 0.080, -0.006], [0.268, 0.012, 0.014, -0.006]], skin)
	Meshes.rod(st, Vector3(0, 0.155, 0.098), Vector3(0, 0.122, 0.121), 0.008, 0.014, skin, 5)
	for s: float in [-1.0, 1.0]:
		Meshes.blob(st, Vector3(0.037 * s, 0.153, 0.094), Vector3(0.0155, 0.013, 0.008), Color(0.95, 0.95, 0.93), 0.0, 1)
		Meshes.blob(st, Vector3(0.036 * s, 0.153, 0.1005), Vector3(0.0085, 0.0115, 0.004), Color(0.16, 0.30, 0.42), 0.0, 1)
		Meshes.box(st, Transform3D(Basis(Vector3.BACK, 0.16 * s), Vector3(0.038 * s, 0.178, 0.097)), Vector3(0.036, 0.007, 0.012), hair * 0.7)
		Meshes.blob(st, Vector3(0.096 * s, 0.145, 0.0), Vector3(0.012, 0.028, 0.018), skin, 0.0, 1)
	Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.092, 0.099)), Vector3(0.032, 0.005, 0.008), skin.darkened(0.35))
	# hair: a cap swept back, locks at the temples, gathered behind
	_loft(st, [[0.10, 0.060, 0.030, -0.075], [0.15, 0.104, 0.085, -0.036], [0.20, 0.110, 0.112, -0.016], [0.245, 0.094, 0.104, -0.010], [0.285, 0.048, 0.056, -0.012], [0.296, 0.008, 0.010, -0.012]], hair)
	for k in 7:  # fringe
		var x := (k - 3) * 0.026
		Meshes.rod(st, Vector3(x * 0.8, 0.262, 0.062), Vector3(x * 1.25 + 0.010, 0.192 - 0.010 * absf(k - 3), 0.107 - absf(x) * 0.30), 0.024, 0.004, hair * (0.92 + 0.05 * (k % 3)), 5)
	for s: float in [-1.0, 1.0]:
		Meshes.rod(st, Vector3(0.088 * s, 0.20, 0.052), Vector3(0.094 * s, 0.075, 0.060), 0.020, 0.004, hair, 5)
	Meshes.blob(st, Vector3(0, 0.20, -0.125), Vector3(0.030, 0.028, 0.030), tunic, 0.0, 1)
	_put(head, st)
	cape.position = Vector3(0, 0.20, -0.135)  # the ponytail
	head.add_child(cape)
	st = Meshes.begin()
	_tail(st, [Vector3(0, 0.0, 0.0), Vector3(0, -0.02, -0.05), Vector3(0, -0.12, -0.075), Vector3(0, -0.22, -0.06), Vector3(0, -0.29, -0.045)], [0.022, 0.040, 0.044, 0.030, 0.004], hair)
	_put(cape, st)
	for s: float in [1.0, -1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.178 * s, 0.405, 0)
		chest.add_child(arm)
		st = Meshes.begin()
		_tail(st, [Vector3(-0.02 * s, 0.03, 0), Vector3(0.008 * s, -0.04, 0), Vector3(0.018 * s, -0.17, -0.004), Vector3(0.018 * s, -0.255, 0.0)], [0.052, 0.058, 0.050, 0.056], linen)
		_tail(st, [Vector3(0.018 * s, -0.24, 0), Vector3(0.018 * s, -0.33, 0.012), Vector3(0.018 * s, -0.455, 0.040)], [0.040, 0.038, 0.027], skin)
		_tail(st, [Vector3(0.018 * s, -0.36, 0.018), Vector3(0.018 * s, -0.44, 0.037)], [0.041, 0.034], leather)
		Meshes.blob(st, Vector3(0.016 * s, -0.495, 0.052), Vector3(0.026, 0.044, 0.032), skin, 0.0, 1)
		_put(arm, st)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(0.082 * s, -0.05, 0)
		hips.add_child(leg)
		st = Meshes.begin()
		_tail(st, [Vector3(0, 0.06, 0), Vector3(0, -0.06, 0.004), Vector3(0, -0.24, 0.006), Vector3(0, -THIGH, 0.0)], [0.080, 0.088, 0.072, 0.060], pants)
		_put(leg, st)
		var shin := Node3D.new()
		shin.position.y = -THIGH
		leg.add_child(shin)
		st = Meshes.begin()
		_tail(st, [Vector3(0, 0.04, 0), Vector3(0, -0.05, 0.0), Vector3(0, -0.11, -0.004)], [0.060, 0.062, 0.068], pants)
		_tail(st, [Vector3(0, -0.095, -0.004), Vector3(0, -0.125, -0.004)], [0.071, 0.071], pants * 0.8)  # rolled at the knee
		_tail(st, [Vector3(0, -0.10, -0.004), Vector3(0, -0.20, -0.012), Vector3(0, -0.36, 0.0)], [0.046, 0.048, 0.032], skin)
		_tail(st, [Vector3(0, -0.29, -0.004), Vector3(0, -0.37, 0.0), Vector3(0, -SHIN + 0.02, 0.004)], [0.050, 0.044, 0.046], leather)
		_tail(st, [Vector3(0, -SHIN + 0.035, -0.045), Vector3(0, -SHIN + 0.04, 0.03), Vector3(0, -SHIN + 0.028, 0.125), Vector3(0, -SHIN + 0.02, 0.165)], [0.030, 0.042, 0.036, 0.010], leather * 0.85)
		_put(shin, st)
		legs.append(leg)
		shins.append(shin)
	st = Meshes.begin()
	for i in 6:
		var a := (i - 2.5) * 0.32
		Meshes.box(st, Transform3D(Basis(Vector3(0, 0, 1), -a), Vector3(sin(a) * 1.75, cos(a) * 1.75 - 0.75, 0)), Vector3(0.62, 0.04, 1.35), tunic if i % 2 else Color(0.96, 0.90, 0.74))
	Meshes.rod(st, Vector3(-0.62, 0.05, 0), Vector3(-0.9, 0.75, 0), 0.02, 0.02, Meshes.WOOD, 5)
	Meshes.rod(st, Vector3(0.62, 0.05, 0), Vector3(0.9, 0.75, 0), 0.02, 0.02, Meshes.WOOD, 5)
	Meshes.rod(st, Vector3(-0.62, 0.05, 0), Vector3(0.62, 0.05, 0), 0.025, 0.025, Meshes.WOOD, 5)
	_put(glider, st)
	glider.position.y = 1.95
	glider.visible = false
	add_child(glider)
	arms[1].add_child(hand)
	hand.position = Vector3(-0.016, -0.50, 0.06)
	hand.rotation.x = 1.25

## Stacked ovals: [height, half width, half depth, forward shift].
static func _loft(st: SurfaceTool, rings: Array, col: Color) -> void:
	var n := 14
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for k in n:
			var q := []
			for c: Array in [[a, k], [b, k], [b, k + 1], [a, k + 1]]:
				var r: Array = c[0]
				var t: float = TAU * c[1] / n
				var slope: float = (a[1] - b[1]) / maxf(b[0] - a[0], 0.001)
				q.append([Vector3(cos(t) * r[1], r[0], sin(t) * r[2] + (r[3] if r.size() > 3 else 0.0)), Vector3(cos(t) / r[1], 0, sin(t) / r[2]).normalized() + Vector3(0, clampf(slope, -1.5, 1.5), 0)])
			for j in [0, 2, 1, 0, 3, 2]:
				st.set_color(col); st.set_normal(q[j][1].normalized()); st.add_vertex(q[j][0])

static func _tail(st: SurfaceTool, pts: Array, radii: Array, col: Color) -> void:
	Foliage.tube(st, pts, radii, col * 1.08, 8)
	Meshes.blob(st, pts[-1], Vector3.ONE * radii[-1] * 0.98, col, 0.0, 1)

func _put(parent: Node3D, st: SurfaceTool) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Meshes.finish(st, Meshes.plain())
	parent.add_child(m)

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

func attack() -> void:
	swing = 1.0

func animate(dt: float, a: int, speed: float) -> void:
	anim = a
	if a == ATTACK and swing <= 0.0:
		swing = 1.0
	swing = maxf(swing - dt * 2.9, 0.0)
	var arm := [0.0, 0.0]
	var spread := [0.12, 0.12]
	var leg := [0.0, 0.0]
	var knee := [0.05, 0.05]
	var lean := 0.0
	var bob := 0.0
	var cape_x := 0.05
	match a:
		RUN, SPRINT:
			phase += dt * (5.0 + speed * 1.05)
			var amp := 0.6 if a == RUN else 0.95
			var s := sin(phase)
			arm = [-s * amp, s * amp]
			leg = [s * amp, -s * amp]
			knee = [maxf(0.1, cos(phase) * amp * 1.3), maxf(0.1, -cos(phase) * amp * 1.3)]
			lean = 0.10 if a == RUN else 0.30
			bob = absf(cos(phase)) * 0.06
			cape_x = 0.45 if a == RUN else 0.85
		AIR:
			arm = [-0.6, -0.9]
			spread = [0.8, 0.8]
			leg = [0.5, -0.2]
			knee = [0.8, 0.5]
			cape_x = 0.6
		CLIMB:
			phase += dt * speed * 3.2
			var s := sin(phase)
			arm = [-2.5 - s * 0.45, -2.5 + s * 0.45]
			leg = [-0.7 + s * 0.5, -0.7 - s * 0.5]
			knee = [1.1, 1.1]
			spread = [0.25, 0.25]
		GLIDE:
			phase += dt * 2.2
			arm = [-2.95, -2.95]
			spread = [0.55, 0.55]
			leg = [0.25 + sin(phase) * 0.12, 0.35 - sin(phase) * 0.12]
			knee = [0.35, 0.5]
			cape_x = 0.9
		SWIM:
			phase += dt * (2.5 + speed)
			var s := sin(phase)
			arm = [-1.4 + s * 1.1, -1.4 - s * 1.1]
			leg = [s * 0.4, -s * 0.4]
			lean = 0.9
			spread = [0.5, 0.5]
		_:
			phase += dt * 1.8
			bob = sin(phase) * 0.012
			arm = [sin(phase) * 0.03, -sin(phase) * 0.03]
	var twist := 0.0
	if swing > 0.0 and a != CLIMB and a != GLIDE:  # wind up, then cut across
		var k := 1.0 - swing
		arm[1] = -2.6 + smoothstep(0.15, 0.55, k) * 2.9
		twist = lerpf(0.7, -0.8, smoothstep(0.15, 0.55, k)) * swing
	var w := 1.0 - exp(-dt * 16.0)
	for i in 2:
		arms[i].rotation.x = lerp_angle(arms[i].rotation.x, arm[i], w if i == 0 or swing <= 0.0 else 1.0)
		arms[i].rotation.z = lerpf(arms[i].rotation.z, spread[i] * (1 if i == 0 else -1), w)
		legs[i].rotation.x = lerpf(legs[i].rotation.x, -leg[i], w)
		shins[i].rotation.x = lerpf(shins[i].rotation.x, knee[i], w)
	hips.position.y = HIP + bob
	hips.rotation.x = lerpf(hips.rotation.x, lean, w)
	chest.rotation.y = lerpf(chest.rotation.y, twist, w)
	cape.rotation.x = lerpf(cape.rotation.x, cape_x + sin(phase * 1.3) * 0.05, w * 0.6)
	glider.visible = a == GLIDE
	hand.visible = a not in [CLIMB, GLIDE, SWIM]
