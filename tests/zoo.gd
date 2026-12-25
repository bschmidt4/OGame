extends SceneTree
## A creature seen close: a picture, a strip of many moments side by side, or a film.
##   godot --path . -s tests/zoo.gd -- --kind wolf --out f.png [--yaw 0.9] [--at x,y,z] [--from x,y,z] [--fov 20] [--act 0] [--speed 0] [--secs 1]
## A strip: --strip 8 shows one stride at --speed (or --span seconds of it) from the left, in --cols columns.
## A course: --course 2:1.0 1.5:6.4 1:0:2 is seconds:speed[:act] one after another, in --strip or, frame by frame
## at 30 a second, in --film DIR. --turn makes it circle, --hilly gives it rough ground, --prey puts someone ahead of it.
var c: Creature
var cam: Camera3D
var a := Args.parse()
var hilly := "hilly" in a
var health := 1.0

func _v(s: String) -> Vector3: var q := s.split_floats(","); return Vector3(q[0], q[1], q[2])
func _num(k: String, d: String) -> float: return float(Args.one(a, k, d))
func _hill(p: Vector3) -> float: return sin(p.x * 0.7) * 0.22 + sin(p.z * 0.9 + 1.0) * 0.16 if hilly else 0.0

func _init() -> void:
	var day := Daylight.new()
	root.add_child(day)
	_floor()
	cam = Camera3D.new()
	root.add_child(cam)
	await process_frame
	day.set_quality(1)
	day.update(_num("time", "0.40"), 0)
	root.msaa_3d = Viewport.MSAA_4X
	seed(3)
	c = Creature.new()
	c.setup(Args.one(a, "kind", "wolf"))
	root.add_child(c)
	c.rotation.y = _num("yaw", "0.9")
	c.last_yaw = c.rotation.y
	c.mood = 99.0
	cam.fov = _num("fov", "20")
	if a.has("strip") or a.has("film"): await _course()
	else:
		for k in int(_num("secs", "1.0") * 60): c.animate(1.0 / 60, int(_num("act", "0")), _num("speed", "0"), 1.0)
		cam.look_at_from_position(_v(Args.one(a, "from", "0,1.0,4.6")), _v(Args.one(a, "at", "0,0.62,0")))
		for i in 5: await process_frame
		(await _shot()).save_png(Args.one(a, "out", "zoo.png"))
	quit()

## Grass-coloured ground, lined every half metre so that a sliding foot shows.
func _floor() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 240 if hilly else 2
	var e := 0.25 if hilly else 60.0
	for x in n: for z in n:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var p := Vector3((x + q.x - n * 0.5) * e, 0, (z + q.y - n * 0.5) * e)
			p.y = _hill(p)
			st.set_smooth_group(0)
			st.add_vertex(p)
	st.generate_normals()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial; render_mode specular_disabled;
varying vec3 at; void vertex() { at = VERTEX; }
void fragment() { vec2 g = abs(fract(at.xz * 2.0) - 0.5) * 2.0; float l = smoothstep(0.955, 0.985, max(g.x, g.y)); ALBEDO = mix(vec3(0.11, 0.18, 0.04), vec3(0.055, 0.09, 0.02), l); }"""
	var f := MeshInstance3D.new()
	f.mesh = st.commit()
	f.material_override = m
	root.add_child(f)

func _shot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _course() -> void:
	var speed := _num("speed", "0")
	var legs: Array[PackedFloat64Array] = []
	if a.has("course"):
		for s: String in a.course: legs.append(s.split_floats(":"))
	else: legs.append(PackedFloat64Array([99.0, speed, _num("act", "1")]))
	var film: bool = a.has("film")
	var many := int(_num("strip", "8"))
	var span := _num("span", "0")
	var skip := _num("skip", "2.0") if not a.has("course") else _num("skip", "0")
	var turn := _num("turn", "0")
	var time := 0.0
	var step := 1.0 / 60
	var next := skip
	var gap := 0.0
	var took := 0
	var shots: Array[Image] = []
	var look := Vector3.ZERO
	var n := 0
	c.ground = _hill
	c.position.y = _hill(c.position)
	if a.has("film"): DirAccess.make_dir_recursive_absolute(a.film[0])
	while legs:
		var q := legs[0]
		var act := int(q[2]) if q.size() > 2 else int(q[1] > 0.0)
		if act < 0:
			if c.dying < 0.0: c.fall()
			act = 0
		q[0] -= step
		if q[0] <= 0.0 or c.dying > 2.6: legs.pop_front()
		c.rotation.y += turn * step * float(q[1] > 0.0)
		c.position += Vector3(sin(c.rotation.y), 0, cos(c.rotation.y)) * q[1] * step
		c.position.y = _hill(c.position)
		if a.has("prey"): c.prey = c.position + Vector3(sin(c.rotation.y), 0, cos(c.rotation.y)) * _num("prey", "6")
		if act == 3 and c.act != 3: health -= 0.2
		c.animate(step, act, q[1], health)
		time += step
		if gap == 0.0 and time >= skip: gap = (span if span > 0.0 else 1.0 / maxf(c.gait.beat, 0.3)) / many
		var due := (time >= skip and n % 2 == 0) if film else (time >= next - 0.001 and gap > 0.0)
		n += 1
		look = look.lerp(c.position + c.flow * 0.10, 0.12) if film and n > 1 else c.position   # the camera swings along, a little late
		if not due: continue
		next += gap
		var side := Vector3(0, 0, 1).rotated(Vector3.UP, _num("around", "0"))   # it runs to the right, along x
		var up := Vector3.UP * _num("eye", "0.55")
		cam.look_at_from_position(look + up + side * _num("dist", "5.2") + Vector3.UP * _num("rise", "0.25"), look + up)
		await process_frame
		if took == 0: for i in 5: await process_frame
		var img := await _shot()
		if film: img.save_jpg("%s/%04d.jpg" % [a.film[0], took], 0.92)
		else: shots.append(img)
		took += 1
		if not film and took >= many: break
	if film: return
	var cols := int(_num("cols", str(many)))
	var w := int(_num("wide", "480"))
	var h := int(w * 0.72)
	var sheet_ := Image.create(cols * w, ceili(float(shots.size()) / cols) * h, false, shots[0].get_format())
	for i in shots.size():
		var im := shots[i]
		var cut := int(im.get_height() / 0.72)
		im = im.get_region(Rect2i((im.get_width() - cut) / 2, 0, cut, im.get_height()))
		im.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet_.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
	sheet_.save_png(Args.one(a, "out", "zoo.png"))
