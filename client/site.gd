class_name Site
extends Node3D
## A landmark in the scene: its stonework, puzzle pieces, gates, chests and clues.

const MATS := {
	"stone": Color(0.70, 0.67, 0.60), "dark": Color(0.47, 0.46, 0.47), "gold": Color(0.80, 0.64, 0.36),
	"wood": Color(0.55, 0.40, 0.27), "cloth": Color(0.72, 0.36, 0.28), "glow": Color(0.36, 0.86, 1.0), "ember": Color(1.0, 0.52, 0.16),
}
const BLUE := Color(0.36, 0.86, 1.0)
const ORANGE := Color(1.0, 0.58, 0.20)

var region: Vector2i
var lm: Dictionary
var def: Dictionary
var state := {}
var bodies: Array[StaticBody3D] = []
var elems := []     # per def.elems: {node, set: Callable}
var gates := []
var lamps: Array[OmniLight3D] = []
var near := false

func setup(r: Vector2i, l: Dictionary) -> void:
	region = r
	lm = l
	def = LandmarkGen.build(l)
	state = LandmarkGen.init_state(def)
	var solid := Meshes.begin()
	var bright := Meshes.begin()
	var timber := Meshes.begin()
	var any_timber := false
	var any_glow := false
	var climb := StaticBody3D.new()
	climb.collision_layer = 1
	var smooth := StaticBody3D.new()
	smooth.collision_layer = 2
	var i := 0
	for b: Dictionary in def.boxes:
		i += 1
		var t := Transform3D(Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.tilt), b.p)
		var c: Color = MATS[b.mat]
		if b.mat in ["glow", "ember"]:
			Meshes.box(bright, t, b.s, c)
			any_glow = true
		else:
			c = c * (0.93 + 0.14 * fposmod(i * 0.618, 1.0))
			if b.mat != "cloth" and b.mat != "wood" and b.p.y < 2.5:  # moss creeps up from the ground
				c = c.lerp(Color(0.48, 0.58, 0.34), 0.22)
			var wooden: bool = b.mat in ["wood", "cloth"]
			any_timber = any_timber or wooden
			Meshes.box(timber if wooden else solid, t, b.s, c)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b.s
		cs.shape = sh
		cs.transform = t
		(climb if b.climb else smooth).add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Meshes.finish(solid, Meshes.masonry())
	add_child(mi)
	if any_timber:
		var mt := MeshInstance3D.new()
		mt.mesh = Meshes.finish(timber, Meshes.timber())
		add_child(mt)
	if any_glow:
		var mg := MeshInstance3D.new()
		mg.mesh = Meshes.finish(bright, Meshes.glowing())
		add_child(mg)
	bodies = [climb, smooth]
	for g: Dictionary in def.gates:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		var gm := MeshInstance3D.new()
		var list := [[Vector3.ZERO, Vector3(LandmarkGen.DOOR_W, LandmarkGen.DOOR_H, 0.35), Color(0.42, 0.42, 0.46)]]
		for k in 3:
			list.append([Vector3(0, -1.1 + k * 1.1, 0), Vector3(LandmarkGen.DOOR_W, 0.14, 0.45), Color(0.80, 0.64, 0.36)])
		gm.mesh = Meshes.boxes(list, Meshes.carved())
		body.add_child(gm)
		body.add_child(_glow_box(Vector3(0, 0.3, 0), Vector3(0.7, 0.7, 0.5), ORANGE, PI / 4))
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(LandmarkGen.DOOR_W, LandmarkGen.DOOR_H, 0.4)
		cs.shape = sh
		body.add_child(cs)
		body.position = g.p + Vector3(0, LandmarkGen.DOOR_H * 0.5, 0)
		body.rotation.y = g.yaw
		add_child(body)
		gates.append(body)
	for e: Dictionary in def.elems:
		elems.append(_element(e))
	for c: Dictionary in def.clues:
		_clue(c)
	for p: Vector3 in def.lights:
		var o := OmniLight3D.new()
		o.position = p
		o.omni_range = 9.0
		o.light_energy = 1.1
		o.light_color = Color(0.62, 0.86, 1.0) if lm.type == "vault" else Color(1.0, 0.68, 0.36)
		o.distance_fade_enabled = true
		o.distance_fade_begin = 45.0
		o.distance_fade_length = 15.0
		add_child(o)
		lamps.append(o)
		if lm.type == "vault":
			add_child(_glow_box(p + Vector3(0, 0.6, 0), Vector3(0.5, 0.35, 0.5), BLUE, PI / 4))
	if lm.type == "camp":
		add_child(fire(Vector3(0, 0.7, 0), 0.8))
	refresh(false)

func _glow_box(p: Vector3, s: Vector3, c: Color, tilt := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	m.mesh = bm
	m.position = p
	m.rotation.z = tilt
	m.material_override = _glow_mat(c, 2.0)
	return m

static func _glow_mat(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

static func fire(p: Vector3, size: float) -> Node3D:
	var n := Node3D.new()
	n.position = p
	var ps := CPUParticles3D.new()
	ps.amount = 26
	ps.lifetime = 0.7
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = 0.28 * size
	ps.direction = Vector3.UP
	ps.spread = 12.0
	ps.gravity = Vector3(0, 2.4, 0)
	ps.initial_velocity_min = 0.6 * size
	ps.initial_velocity_max = 1.5 * size
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1)); cv.add_point(Vector2(1, 0))
	ps.scale_amount_curve = cv
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.35)); g.set_color(1, Color(0.95, 0.25, 0.08))
	ps.color_ramp = g
	var m := SphereMesh.new()
	m.radius = 0.16 * size; m.height = 0.34 * size; m.radial_segments = 6; m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = Color(1.5, 1.2, 1.0)
	m.material = mat
	ps.mesh = m
	n.add_child(ps)
	var o := OmniLight3D.new()
	o.light_color = Color(1.0, 0.62, 0.28)
	o.light_energy = 1.3 * size
	o.omni_range = 9.0 * size + 2.0
	o.position.y = 0.6
	o.distance_fade_enabled = true
	o.distance_fade_begin = 60.0
	n.add_child(o)
	return n

func _element(e: Dictionary) -> Dictionary:
	var n := Node3D.new()
	n.position = e.p
	add_child(n)
	var out := {"node": n, "e": e, "lit": null, "head": null, "lid": null}
	var st := Color(0.55, 0.53, 0.52)
	match e.type:
		"seq":
			n.add_child(_mesh([[Vector3(0, 0.4, 0), Vector3(0.6, 0.8, 0.6), st], [Vector3(0, 0.85, 0), Vector3(0.8, 0.14, 0.8), MATS.gold]]))
			out.lit = _glow_box(Vector3(0, 1.2, 0), Vector3(0.34, 0.34, 0.34), LandmarkGen.GLYPHS[e.k], PI / 4)
			n.add_child(out.lit)
		"light":
			n.add_child(_mesh([[Vector3(0, 0.3, 0), Vector3(0.3, 0.6, 0.3), st], [Vector3(0, 0.66, 0), Vector3(0.8, 0.16, 0.8), st]]))
			out.lit = fire(Vector3(0, 0.75, 0), 0.6)
			n.add_child(out.lit)
		"statue":
			n.add_child(_mesh([[Vector3(0, 0.2, 0), Vector3(1.1, 0.4, 1.1), MATS.gold]]))
			out.head = Node3D.new()
			out.head.add_child(_mesh([[Vector3(0, 1.0, 0), Vector3(0.6, 1.2, 0.5), st], [Vector3(0, 1.85, 0), Vector3(0.5, 0.5, 0.5), st], [Vector3(0, 1.8, -0.42), Vector3(0.16, 0.16, 0.5), MATS.gold]]))
			out.head.add_child(_glow_box(Vector3(0, 1.95, -0.26), Vector3(0.34, 0.08, 0.04), BLUE))
			n.add_child(out.head)
		"chest":
			var c := MATS.gold if e.loot in ["vault", "stones"] else Meshes.WOOD
			n.add_child(_mesh([[Vector3(0, 0.35, 0), Vector3(1.2, 0.7, 0.8), c * 0.9], [Vector3(0, 0.35, 0.41), Vector3(0.24, 0.3, 0.06), Color(0.95, 0.85, 0.5)]]))
			out.lid = Node3D.new()
			out.lid.position = Vector3(0, 0.7, -0.4)
			out.lid.add_child(_mesh([[Vector3(0, 0.12, 0.4), Vector3(1.26, 0.24, 0.86), c]]))
			n.add_child(out.lid)
		"beacon":
			n.add_child(_mesh([[Vector3(0, 0.55, 0), Vector3(0.7, 1.1, 0.5), st]]))
			out.lit = _glow_box(Vector3(0, 1.15, 0), Vector3(0.6, 0.1, 0.42), BLUE)
			n.add_child(out.lit)
	return out

func _mesh(list: Array) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Meshes.boxes(list, Meshes.carved())
	return m

func _clue(c: Dictionary) -> void:
	var n := Node3D.new()
	n.position = c.p
	n.rotation.y = c.yaw
	add_child(n)
	n.add_child(_mesh([[Vector3(0, 1.1, 0), Vector3(2.5, 2.2, 0.3), Color(0.36, 0.36, 0.40)], [Vector3(0, 2.25, 0), Vector3(2.7, 0.16, 0.42), MATS.gold]]))
	match c.type:
		"colors":  # read left to right
			var k: int = c.answer.size()
			for i in k:
				n.add_child(_glow_box(Vector3((i - (k - 1) * 0.5) * 0.46, 1.35, 0.17), Vector3(0.26, 0.26, 0.06), LandmarkGen.GLYPHS[c.answer[i]], PI / 4))
				n.add_child(_text(str(i + 1), Vector3((i - (k - 1) * 0.5) * 0.46, 0.85, 0.17), 40))
		"arrows":  # each statue's facing, seen from above
			for i in 3:
				var l := _text(["\u2191", "\u2190", "\u2193", "\u2192"][c.answer[i]], Vector3((i - 1) * 0.75, 1.35, 0.17), 130)
				n.add_child(l)
			n.add_child(_text("Three watchers, left to right,\nas the birds see them", Vector3(0, 0.55, 0.17), 20))
		"text":
			n.add_child(_text(c.text, Vector3(0, 1.25, 0.17), 30))

func _text(s: String, p: Vector3, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font_size = size
	l.pixel_size = 0.006
	l.position = p
	l.modulate = Color(0.62, 0.95, 1.0)
	l.outline_size = 4
	l.visibility_range_end = 30.0
	return l

func set_near(on: bool) -> void:
	if on == near:
		return
	near = on
	for b in bodies:
		if on:
			add_child(b)
		else:
			remove_child(b)

func set_state(st: Dictionary) -> void:
	state = st
	refresh(is_inside_tree())

func refresh(animate: bool) -> void:
	for i in elems.size():
		var o: Dictionary = elems[i]
		var e: Dictionary = o.e
		match e.type:
			"seq":
				var s: Dictionary = state.puz[e.puz]
				var on: bool = s.done or def.puzzles[e.puz].answer.find(e.k) < s.s
				o.lit.material_override.emission_energy_multiplier = 3.2 if on else 0.35
				o.lit.position.y = 1.45 if on else 1.2
			"light":
				o.lit.visible = state.puz[e.puz].done or (int(state.puz[e.puz].s) >> int(e.k)) & 1 == 1
			"statue":
				var y: float = state.puz[e.puz].s[e.k] * PI / 2
				if animate:
					create_tween().tween_property(o.head, "rotation:y", o.head.rotation.y + wrapf(y - o.head.rotation.y, -0.1, TAU - 0.1), 0.5).set_trans(Tween.TRANS_CUBIC)
				else:
					o.head.rotation.y = y
			"chest":
				o.lid.rotation.x = -1.7 if i in state.open else 0.0
	for g in gates.size():
		var y: float = gates[g].get_meta("y") if gates[g].has_meta("y") else gates[g].position.y
		gates[g].set_meta("y", y)
		var to := y + (-LandmarkGen.DOOR_H - 0.2 if state.puz[def.gates[g].puz].done else 0.0)
		if animate and absf(gates[g].position.y - to) > 0.1:
			create_tween().tween_property(gates[g], "position:y", to, 2.2).set_trans(Tween.TRANS_QUAD)
		elif not animate:
			gates[g].position.y = to

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for b in bodies:  # the ones parked outside the tree
			if is_instance_valid(b) and b.get_parent() == null:
				b.free()
