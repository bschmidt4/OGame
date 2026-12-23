class_name Avatar
extends Node3D
## The wanderer: a small jointed figure animated in code.

enum { IDLE, RUN, AIR, CLIMB, GLIDE, SWIM, ATTACK, SPRINT }
const TUNICS: Array[Color] = [Color(0.18, 0.56, 0.72), Color(0.76, 0.36, 0.28), Color(0.38, 0.58, 0.32), Color(0.62, 0.42, 0.70), Color(0.85, 0.62, 0.24), Color(0.28, 0.40, 0.62)]
const HAIR: Array[Color] = [Color(0.48, 0.30, 0.18), Color(0.86, 0.70, 0.42), Color(0.20, 0.17, 0.18), Color(0.66, 0.32, 0.18), Color(0.82, 0.82, 0.86)]

var hips := Node3D.new()
var chest := Node3D.new()
var head := Node3D.new()
var arms: Array[Node3D] = []
var legs: Array[Node3D] = []
var shins: Array[Node3D] = []
var cape := Node3D.new()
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
	var skin := Color(0.96, 0.78, 0.62).lerp(Color(0.52, 0.35, 0.25), fposmod(id * 0.37, 1.0))
	var pants := Color(0.80, 0.74, 0.62)
	var boot := Color(0.42, 0.29, 0.20)
	add_child(hips)
	hips.position.y = 0.86
	hips.add_child(chest)
	var st := Meshes.begin()
	Meshes.rod(st, Vector3(0, -0.22, 0), Vector3(0, 0.14, 0), 0.27, 0.17, tunic, 10)
	Meshes.rod(st, Vector3(0, 0.12, 0), Vector3(0, 0.50, 0), 0.17, 0.21, tunic, 10)
	Meshes.rod(st, Vector3(0, 0.08, 0), Vector3(0, 0.15, 0), 0.185, 0.185, boot, 10)
	Meshes.box(st, Transform3D(Basis(Vector3(0, 0, 1), 0.62), Vector3(0, 0.32, 0.005)), Vector3(0.06, 0.56, 0.42), boot)
	Meshes.blob(st, Vector3(0, 0.52, 0), Vector3(0.23, 0.1, 0.19), Color(0.93, 0.90, 0.80), 0.04, 1)
	_put(chest, st)
	chest.add_child(head)
	head.position.y = 0.60
	st = Meshes.begin()
	Meshes.blob(st, Vector3(0, 0.17, 0), Vector3(0.175, 0.195, 0.175), skin, 0.0, 2)
	Meshes.blob(st, Vector3(0, 0.245, -0.045), Vector3(0.205, 0.175, 0.20), hair, 0.07, 2, id)
	Meshes.blob(st, Vector3(0, 0.08, -0.16), Vector3(0.09, 0.17, 0.08), hair, 0.1, 1, id)
	for s: float in [-1.0, 1.0]:
		Meshes.blob(st, Vector3(0.13 * s, 0.22, 0.09), Vector3(0.05, 0.13, 0.07), hair, 0.05, 1)
		Meshes.rod(st, Vector3(0.16 * s, 0.16, 0), Vector3(0.27 * s, 0.22, -0.05), 0.035, 0.005, skin, 5)
		Meshes.blob(st, Vector3(0.068 * s, 0.17, 0.158), Vector3(0.026, 0.038, 0.016), Color(0.13, 0.20, 0.30), 0.0, 1)
	_put(head, st)
	for s: float in [1.0, -1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.24 * s, 0.45, 0)
		chest.add_child(arm)
		st = Meshes.begin()
		Meshes.rod(st, Vector3(0, 0.03, 0), Vector3(0.02 * s, -0.24, 0), 0.075, 0.06, tunic, 7)
		Meshes.rod(st, Vector3(0.02 * s, -0.22, 0), Vector3(0.02 * s, -0.46, 0.02), 0.055, 0.05, Color(0.93, 0.90, 0.80), 7)
		Meshes.blob(st, Vector3(0.02 * s, -0.51, 0.02), Vector3(0.06, 0.07, 0.06), skin, 0.0, 1)
		_put(arm, st)
		arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(0.11 * s, -0.06, 0)
		hips.add_child(leg)
		st = Meshes.begin()
		Meshes.rod(st, Vector3(0, 0.03, 0), Vector3(0, -0.40, 0), 0.10, 0.075, pants, 7)
		_put(leg, st)
		var shin := Node3D.new()
		shin.position.y = -0.40
		leg.add_child(shin)
		st = Meshes.begin()
		Meshes.rod(st, Vector3(0, 0.03, 0), Vector3(0, -0.34, 0), 0.085, 0.075, boot, 7)
		Meshes.box(st, Transform3D(Basis.IDENTITY, Vector3(0, -0.36, 0.045)), Vector3(0.14, 0.09, 0.27), boot * 0.85)
		_put(shin, st)
		legs.append(leg)
		shins.append(shin)
	cape.position = Vector3(0, 0.50, -0.17)
	chest.add_child(cape)
	st = Meshes.begin()
	Meshes.box(st, Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, -0.32, -0.03)), Vector3(0.40, 0.66, 0.035), tunic.lerp(Color(0.95, 0.85, 0.55), 0.55))
	_put(cape, st)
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
	hand.position = Vector3(-0.02, -0.52, 0.05)
	hand.rotation.x = 1.25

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
	hips.position.y = 0.86 + bob
	hips.rotation.x = lerpf(hips.rotation.x, lean, w)
	chest.rotation.y = lerpf(chest.rotation.y, twist, w)
	cape.rotation.x = lerpf(cape.rotation.x, cape_x + sin(phase * 1.3) * 0.05, w * 0.6)
	glider.visible = a == GLIDE
	hand.visible = a not in [CLIMB, GLIDE, SWIM]
