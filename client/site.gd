class_name Site
extends Node3D
## A landmark in the scene: its stonework, puzzle pieces, gates, chests and clues.

const MATS := {
	"stone": Color(0.56, 0.55, 0.49), "dark": Color(0.38, 0.38, 0.38), "gold": Color(0.80, 0.64, 0.36),
	"wood": Color(0.55, 0.40, 0.27), "cloth": Color(0.72, 0.36, 0.28), "glow": Color(0.36, 0.86, 1.0), "ember": Color(1.0, 0.52, 0.16),
	"ashlar": Color(0.47, 0.47, 0.42), "slate": Color(0.37, 0.37, 0.385), "bronze": Color(0.44, 0.30, 0.19), "metal": Color(0.22, 0.42, 0.50),
	"hide": Color(0.70, 0.58, 0.42), "rock": Color.WHITE, "bone": Color(0.80, 0.755, 0.64), "ice": Color(0.55, 0.80, 0.95), "grave": Color(0.50, 0.50, 0.46),
}
const ORANGE := Color(1.0, 0.58, 0.20)

var region: Vector2i
var lm: Dictionary
var def: Dictionary
var state := {}
var bodies: Array[StaticBody3D] = []
var elems := []     # per def.elems: {node, set: Callable}
var gates := []
var signs := {}     # elem index -> the standing stone that bears its sign
var waystone: MeshInstance3D
var lamps: Array[OmniLight3D] = []
var near := false
var walls := []      # the plain stone boxes of a ruin, until real blocks are laid over them

func setup(r: Vector2i, l: Dictionary) -> void:
	region = r
	lm = l
	def = LandmarkGen.build(l)
	state = LandmarkGen.init_state(def)
	var st := {}  # material -> SurfaceTool
	for k: String in ["solid", "bright", "timber", "rock", "ivy", "bone", "ice", "paved", "slates", "hides", "bronze", "graves", "posts"]:
		st[k] = Meshes.begin()
	var used := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = l.seed
	var climb := StaticBody3D.new()
	climb.collision_layer = 1
	var smooth := StaticBody3D.new()
	smooth.collision_layer = 2
	var i := 0
	var vines := 0
	var lush: float = l.rock < 0.6 and l.rock > 0.15
	for b: Dictionary in def.boxes:
		i += 1
		if b.get("shape", "") == "menhir":
			var m := Megalith.raise(self, climb, l, b, i)
			if b.has("way"): waystone = m
			elif b.has("elem"): signs[b.elem] = m
			continue
		var t := Transform3D(Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, b.tilt) * Basis(Vector3.BACK, b.get("roll", 0.0)), b.p)
		var c: Color = MATS[b.mat]
		var into := "solid"
		if b.mat in ["glow", "ember"]:
			into = "bright"
		elif b.mat in ["wood", "cloth", "hide"]:
			into = "timber"
		elif b.mat == "rock":
			into = "rock"
			c = Color(l.turf, l.rock)
		elif b.mat in ["bone", "ice"]:
			into = b.mat
		else:  # what each is made of
			into = {"dark": "paved", "slate": "slates", "bronze": "bronze", "metal": "bronze", "gold": "bronze", "grave": "graves"}.get(b.mat, into)
		if b.mat in ["hide", "cloth"]: into = "hides"
		elif into == "timber" and b.s.y > maxf(b.s.x, b.s.z): into = "posts"
		if into in ["hides", "posts", "timber"]: c = Color(0.56, 0.55, 0.53).lerp(c, 0.10 if b.mat != "cloth" else 0.8)  # the sheets are brown already
		if into not in ["bright", "rock", "ice", "ivy"]:
			c = c * (0.93 + 0.14 * fposmod(i * 0.618, 1.0))
		used[into] = true
		var cs := CollisionShape3D.new()
		match b.get("shape", "box"):
			"box":
				Meshes.box(st[into], t, b.s, c)
				var sh := BoxShape3D.new()
				sh.size = b.s
				cs.shape = sh
				if into == "solid" and b.tilt == 0.0 and b.get("roll", 0.0) == 0.0 and lm.type == "ruins":
					walls.append([t, b.s, c])
			"hull":
				cs.shape = _convex(Meshes.hull(st[into], t, b.poly, b.s.z, c))
			"spire", "column":
				cs.shape = _convex(Meshes.prism(st[into], t, b.s, b.n, 0.0 if b.shape == "spire" else 1.0, c))
			"stone":
				var r2 := RandomNumberGenerator.new()
				r2.seed = b.n
				var from := Meshes.begin()
				Foliage.stone(from, r2, Vector3.ZERO, Vector3(b.s.x, b.s.y, b.s.z), 3, c, 0.25)
				var m := from.commit()
				st[into].append_from(m, 0, t)
				cs.shape = m.create_convex_shape(true, true)
		cs.transform = t
		(climb if b.climb else smooth).add_child(cs)
		# ivy takes hold of old outdoor stone
		if lush and vines < 46 and into == "solid" and b.get("shape", "box") == "box" and b.s.y > 2.6 and b.mat != "bronze" and lm.type not in ["vault", "mural"] and rng.randf() < 0.42:
			vines += 1
			_ivy(st.ivy, rng, t, b.s)
			used["ivy"] = true
	var mats := {"solid": _built("walls", Mason.STONE, 2.8, 0.42), "bright": Meshes.glowing(), "timber": _built("poles", Mason.BEAM, 1.4, 0.15), "posts": _built("posts", Mason.BEAM, 1.4, 0.15, true), "graves": _built("carvings", Mason.ROUGH, 1.5, 0.45), "hides": _built("hides", Mason.HIDE, 1.6, 0.0), "paved": _built("floors", Mason.PAVING, 2.6, 0.40), "slates": _built("roofs", Mason.SLATES, 3.0, 0.45), "bronze": _built("bronzes", Mason.IRON, 1.6, 0.2), "rock": Foliage.ground(0.6), "bone": Meshes.toon("bone", {"paint_amount": 0.55, "paint_scale": 0.35, "paint_stretch": Vector3(1.0, 0.35, 1.0), "moss": 0.45, "local_space": true, "rim": 0.35}), "ice": Meshes.toon("ice", {"paint_amount": 0.35, "paint_scale": 0.4, "local_space": true, "glow": 0.18, "rim": 0.8}), "ivy": Foliage.leaves("ivy", 0.0)}
	for k: String in used:
		var mi := MeshInstance3D.new()
		mi.mesh = Meshes.finish(st[k], mats[k])
		add_child(mi)
	bodies = [climb, smooth]
	for g: Dictionary in def.gates:
		var body := StaticBody3D.new()
		body.collision_layer = 2
		var gw: float = g.get("w", LandmarkGen.DOOR_W)
		var gh: float = g.get("h", LandmarkGen.DOOR_H)
		body.set_meta("h", gh)
		if g.get("look", "") == "mural":
			_painted_door(body, gw, gh)
		else:
			var gm := MeshInstance3D.new()
			var list := [[Vector3.ZERO, Vector3(gw, gh, 0.35), Color(0.42, 0.42, 0.46)]]
			for k in 3:
				list.append([Vector3(0, -1.1 + k * 1.1, 0), Vector3(gw, 0.14, 0.45), Color(0.80, 0.64, 0.36)])
			gm.mesh = Meshes.boxes(list, Meshes.carved())
			body.add_child(gm)
			body.add_child(_glow_box(Vector3(0, 0.3, 0), Vector3(0.7, 0.7, 0.5), ORANGE, PI / 4))
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(gw, gh, 0.4)
		cs.shape = sh
		body.add_child(cs)
		body.position = g.p + Vector3(0, gh * 0.5, 0)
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
		o.light_color = Color(1.0, 0.80, 0.55) if lm.type == "vault" else Color(1.0, 0.68, 0.36)
		o.distance_fade_enabled = true
		o.distance_fade_begin = 45.0
		o.distance_fade_length = 15.0
		add_child(o)
		lamps.append(o)
		if lm.type == "vault":
			add_child(_glow_box(p + Vector3(0, 0.6, 0), Vector3(0.5, 0.35, 0.5), ORANGE, PI / 4))
	if def.has("mist"):
		_mist(def.mist)
	if def.has("dead"): _remains(rng, def.dead)
	if lm.type == "camp":
		add_child(fire(Vector3(0, 0.7, 0), 0.8))
	refresh(false)

## A sheet of real stone, timber or slate over plain shapes. The colours of MATS are near half grey once lifted, as the sheets want.
static func _built(name: String, layer: int, scale_: float, moss: float, on_end := false) -> ShaderMaterial:
	return Mason.surface(name, {"layer": layer, "scale": scale_, "moss": moss, "course": Vector2(0.95, 0.46) if layer == Mason.STONE else Vector2.ZERO, "weather": 0.7, "tint": Color(1.75, 1.75, 1.75), "on_end": on_end, "rusty": 0.1, "depth": 1.25})

## Those who never left: bones lying about old ruins, in the graves' grass and round a giant's fire.
func _remains(rng: RandomNumberGenerator, spots: Array) -> void:
	for p: Vector3 in spots:
		var m := MeshInstance3D.new()
		m.mesh = Meshes.bones(rng.randi() % 3)
		m.position = p
		m.rotation.y = rng.randf() * TAU
		m.visibility_range_end = 70.0
		add_child(m)

var veil: MeshInstance3D

func _mist(m: Dictionary) -> void:
	veil = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(m.w, m.h)
	veil.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/mist.gdshader")
	mat.set_shader_parameter("paint", Meshes.paint())
	mat.set_shader_parameter("size", q.size)
	if def.boss == "rimefang": mat.set_shader_parameter("hue", Color(0.62, 0.86, 1.0))
	veil.material_override = mat
	veil.position = m.p + Vector3(0, m.h * 0.5, 0)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)
	var o := OmniLight3D.new()
	o.position = Vector3(0, -m.h * 0.2, 1.2)
	o.light_color = Color(1.0, 0.80, 0.45) if def.boss == "warden" else Color(0.6, 0.85, 1.0)
	o.light_energy = 0.9
	o.omni_range = 7.0
	o.distance_fade_enabled = true
	o.distance_fade_begin = 60.0
	veil.add_child(o)

static func _convex(points: PackedVector3Array) -> ConvexPolygonShape3D:
	var c := ConvexPolygonShape3D.new()
	c.points = points
	return c

## A curtain of leaves over the top edge of one face of a block.
static func _ivy(out: SurfaceTool, rng: RandomNumberGenerator, t: Transform3D, s: Vector3) -> void:
	var on_x := s.z > s.x if rng.randf() < 0.8 else s.z < s.x
	var sg := 1.0 if rng.randf() < 0.5 else -1.0
	var n := Vector3(sg, 0, 0) if on_x else Vector3(0, 0, sg)
	var side := Vector3(0, 0, 1) if on_x else Vector3(1, 0, 0)
	var wide := s.z if on_x else s.x
	var deep := s.x if on_x else s.z
	var hang := minf(s.y * rng.randf_range(0.3, 0.8), 4.5)
	var at := rng.randf_range(-0.3, 0.3) * wide
	for i in 58:  # stems creep down from the top, each overlapping the next like slates
		var u := rng.randf()
		var spread := minf(1.4, wide * 0.5) * (1.0 - u * 0.65)
		var foot := n * (deep * 0.5 + rng.randf_range(0.02, 0.06)) + side * clampf(at + rng.randf_range(-1.0, 1.0) * spread, -wide * 0.5, wide * 0.5) + Vector3(0, s.y * 0.5 + 0.12 - u * u * hang, 0)
		var y := (Vector3.DOWN + side * rng.randf_range(-0.65, 0.65) + n * rng.randf_range(0.02, 0.16)).normalized()
		var f := (n + Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.0, 0.5), rng.randf_range(-0.35, 0.35))).normalized()
		var x := y.cross(f).normalized()
		var size := rng.randf_range(0.75, 1.10)
		var c := Color(0.17, 0.35, 0.13).lerp(Color(0.44, 0.60, 0.22), rng.randf() * (0.4 + 0.6 * (1.0 - u)))
		Foliage.twig(out, "ivy", rng.randi() % 4, t * foot, t.basis * x * size, t.basis * y * size, (t.basis * n + Vector3(0, 0.5, 0)).normalized(), c, rng.randf_range(0.65, 1.0))

## The painted door: a pointed slab with a stepped emblem in old gilding, mirrored about its middle.
func _painted_door(body: Node3D, w: float, h: float) -> void:
	var st := Meshes.begin()
	var spring := h - w * 0.95
	var pts := [Vector2(-w * 0.5, -h * 0.5), Vector2(w * 0.5, -h * 0.5)]
	for i in 5:
		var a := (PI / 3) * i / 4.0
		pts.append(Vector2(w * cos(a) - w * 0.5, spring + sin(a) / 0.8660254 * (h - spring) - h * 0.5))
	for i in range(3, -1, -1):
		pts.append(Vector2(-pts[i + 2].x, pts[i + 2].y))
	Meshes.hull(st, Transform3D.IDENTITY, pts, 0.4, Color(0.10, 0.30, 0.62))
	var m := MeshInstance3D.new()
	m.mesh = Meshes.finish(st, Meshes.toon("painted", {"course": Vector2(1.1, 0.42), "paint_amount": 0.9, "paint_scale": 0.5, "local_space": true, "glow": 0.12, "rim": 0.0}))
	body.add_child(m)
	var lines := Meshes.begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = lm.seed
	for row in 15:
		var y := -h * 0.42 + row * 0.37
		var reach := w * 0.44 * (1.0 if y < spring - h * 0.5 else sqrt(clampf((h * 0.5 - y) / (h - spring), 0.0, 1.0)) * 0.9)
		var x := rng.randf_range(0.0, 0.35)
		while x < reach - 0.2:
			var l := minf(rng.randf_range(0.25, 0.9), reach - x)
			for s: float in [-1.0, 1.0]:
				Meshes.box(lines, Transform3D(Basis.IDENTITY, Vector3(s * (x + l * 0.5), y, 0.2)), Vector3(l, 0.07, 0.05), Color(0.92, 0.72, 0.36))
				if rng.randf() < 0.4 and row < 12:
					Meshes.box(lines, Transform3D(Basis.IDENTITY, Vector3(s * (x + l), y + 0.18, 0.2)), Vector3(0.07, 0.40, 0.05), Color(0.80, 0.58, 0.26))
			x += l + rng.randf_range(0.2, 0.7)
	var ml := MeshInstance3D.new()
	ml.mesh = Meshes.finish(lines, Meshes.toon("painted_lines", {"glow": 0.22, "rim": 0.0}))
	body.add_child(ml)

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
		"seq" when lm.type != "stones":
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
			out.head.add_child(_glow_box(Vector3(0, 1.95, -0.26), Vector3(0.34, 0.08, 0.04), ORANGE))
			n.add_child(out.head)
		"chest" when lm.type == "stones":  # a grave box of slabs under a capstone
			n.add_child(_mesh([[Vector3(0, 0.12, 0), Vector3(1.2, 0.3, 0.9), Color(0.16, 0.13, 0.10)], [Vector3(-0.2, 0.32, 0.05), Vector3(0.34, 0.14, 0.26), MATS.gold], [Vector3(0.22, 0.30, -0.1), Vector3(0.18, 0.10, 0.30), MATS.bronze]]))
			out.lid = Node3D.new()
			out.lid.position = Vector3(0, 0.60, -0.55)
			var cap := Megalith.capstone(lm)
			cap.position.z = 0.55
			out.lid.add_child(cap)
			n.add_child(out.lid)
		"chest":
			var c := MATS.gold if e.loot in ["vault", "stones", "abbey", "mural", "court", "lair"] else Meshes.WOOD
			n.add_child(_mesh([[Vector3(0, 0.35, 0), Vector3(1.2, 0.7, 0.8), c * 0.9], [Vector3(0, 0.35, 0.41), Vector3(0.24, 0.3, 0.06), Color(0.95, 0.85, 0.5)]]))
			out.lid = Node3D.new()
			out.lid.position = Vector3(0, 0.7, -0.4)
			out.lid.add_child(_mesh([[Vector3(0, 0.12, 0.4), Vector3(1.26, 0.24, 0.86), c]]))
			n.add_child(out.lid)
		"ember":  # a blade in a heap of ash, and a light that never goes out
			for i in 5:
				var a := i * TAU / 5
				n.add_child(_mesh([[Vector3(cos(a) * 0.42, 0.06, sin(a) * 0.42), Vector3(0.34, 0.16, 0.26), Color(0.36, 0.34, 0.33)]]))
			n.add_child(_mesh([[Vector3(0, 0.05, 0), Vector3(0.8, 0.10, 0.8), Color(0.26, 0.24, 0.23)], [Vector3(0, 0.75, 0), Vector3(0.07, 1.3, 0.025), Color(0.42, 0.40, 0.38)], [Vector3(0, 1.18, 0), Vector3(0.34, 0.06, 0.06), MATS.gold], [Vector3(0, 1.36, 0), Vector3(0.05, 0.30, 0.05), MATS.bronze]]))
			out.lit = fire(Vector3(0, 0.16, 0), 0.75)
			n.add_child(out.lit)
		"way":  # a little warmth before the stone, once it knows you
			out.lit = OmniLight3D.new()
			out.lit.position = Vector3(0, 1.7, 0.7)
			out.lit.light_color = Color(1.0, 0.76, 0.44)
			out.lit.light_energy = 0.0
			out.lit.omni_range = 5.0
			out.lit.distance_fade_enabled = true
			out.lit.distance_fade_begin = 45.0
			n.add_child(out.lit)
	return out

func _mesh(list: Array) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Meshes.boxes(list, _built("altars", Mason.ROUGH, 1.5, 0.15))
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
	if on and walls: _lay_blocks()
	for b in bodies:
		if on:
			add_child(b)
		else:
			remove_child(b)

func _lay_blocks() -> void:
	var list := walls
	var me := get_instance_id()
	var seed_: int = lm.seed
	walls = []
	var job := [0]
	job[0] = WorkerThreadPool.add_task(func() -> void: _laid.call_deferred(me, job, Blockwork.lay(list, seed_)), false, "blockwork")

static func _laid(id: int, job: Array, mesh: ArrayMesh) -> void:
	WorkerThreadPool.wait_for_task_completion(job[0])
	var s := instance_from_id(id) as Site
	if s == null: return
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = Mason.surface("blocks", {"moss": 0.42, "weather": 0.7, "tint": Color(1.75, 1.75, 1.75), "depth": 1.25})
	m.visibility_range_end = 140.0 + mesh.get_aabb().size.length() * 0.5
	s.add_child(m)

func known() -> bool:
	return waystone != null and waystone.get_meta("awake", 0.0) == 1.0

## Shows whether this circle remembers the player who is looking at it.
func know(on: bool, slowly := false) -> void:
	if waystone == null or on == known(): return
	Megalith.wake(waystone, on, slowly)
	var lamp: OmniLight3D = elems[-1].lit
	if slowly: create_tween().tween_property(lamp, "light_energy", 0.45 if on else 0.0, 2.4)
	else: lamp.light_energy = 0.45 if on else 0.0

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
				if signs.has(i):
					Megalith.wake(signs[i], on, animate)
					continue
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
	if veil:  # it lifts when the keeper is dead
		var on := 1.0 if state.get("dead", []).is_empty() else 0.0
		var from: float = veil.get_meta("on", on)
		veil.set_meta("on", on)
		if animate and from != on:
			veil.visible = true
			var tw := create_tween()
			tw.tween_method(func(v: float) -> void: veil.material_override.set_shader_parameter("power", v), from, on, 2.5)
			tw.tween_callback(func() -> void: veil.visible = on > 0.0)
		else:
			veil.material_override.set_shader_parameter("power", on)
			veil.visible = on > 0.0
	for g in gates.size():
		var y: float = gates[g].get_meta("y") if gates[g].has_meta("y") else gates[g].position.y
		gates[g].set_meta("y", y)
		var to := y + (-float(gates[g].get_meta("h")) - 0.3 if state.puz[def.gates[g].puz].done else 0.0)
		if animate and absf(gates[g].position.y - to) > 0.1:
			create_tween().tween_property(gates[g], "position:y", to, 2.2).set_trans(Tween.TRANS_QUAD)
		elif not animate:
			gates[g].position.y = to

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for b in bodies:  # the ones parked outside the tree
			if is_instance_valid(b) and b.get_parent() == null:
				b.free()
