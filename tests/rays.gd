extends SceneTree
## Ray tracing, measured on a bare stage: a floor, a cube, a red wall and a pool. Needs a display and a
## card that can (or a software driver that can), so tests/run.sh leaves it out.
##   godot --path . --resolution 640x360 -s tests/rays.gd [-- --out DIR --msaa 1]

var bad := 0
var cam := Camera3D.new()

func _init() -> void: _run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += int(not ok)

func _box(s: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
	var st := Meshes.begin()
	Meshes.box(st, Transform3D.IDENTITY, s, col)
	var m := MeshInstance3D.new()
	m.mesh = Meshes.finish(st, Meshes.plain())
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m

## The traced values at a place in the scene.
func _at(im: Image, p: Vector3) -> Color:
	var uv := cam.unproject_position(p) / root.get_visible_rect().size
	return im.get_pixel(clampi(int(uv.x * im.get_width()), 0, im.get_width() - 1), clampi(int(uv.y * im.get_height()), 0, im.get_height() - 1))

func _run() -> void:
	if not Rays.able():
		print("this card cannot trace rays: nothing to check")
		quit()
		return
	var a := Args.parse()
	root.msaa_3d = int(Args.one(a, "msaa", "0")) as Viewport.MSAA
	var day := Daylight.new()
	root.add_child(day)
	day.set_rays(true)
	var r := day.rays
	r.sea = -50.0
	root.add_child(cam)
	cam.fov = 60
	cam.look_at_from_position(Vector3(0, 9, 14), Vector3(0, 0, 0))
	var things := [_box(Vector3(40, 1, 40), Vector3(0, -0.5, 0), Color(0.6, 0.6, 0.6)), _box(Vector3(2, 2, 2), Vector3(-1, 1, 4), Color(0.7, 0.7, 0.7)), _box(Vector3(0.4, 5, 8), Vector3(5, 2.5, 0), Color(0.95, 0.05, 0.05)), _box(Vector3(2, 0.3, 2), Vector3(0, 6, 6), Color.WHITE), _box(Vector3(5, 4, 0.4), Vector3(1.5, 2, -6), Color(0.05, 0.8, 0.1))]
	for i in things.size(): r.put("t%d" % i, things[i].mesh, [things[i].transform])
	# a tree's shape, from the forest
	var oak := Foliage.model("oak#0")
	var tree := MeshInstance3D.new()
	tree.mesh = oak
	tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.position = Vector3(-9, 0, -8)
	root.add_child(tree)
	r.put("tree", Foliage.model("oak#0", 1), [tree.transform], Rays.SOLID, Foliage.traced("oak#0"))
	var pool := PlaneMesh.new()
	pool.size = Vector2(4, 3)
	r.put("pool", pool, [Transform3D(Basis.IDENTITY, Vector3(1.5, 0.05, -3.0))], Rays.WATER)
	for i in 30:
		day.update(0.40, 0.0)
		await process_frame
	await RenderingServer.frame_post_draw
	var sun := Daylight.aim(0.40)
	var s := r.picture("sun_out")
	var l := r.picture("light_out")
	var m := r.picture("mirror")
	check(r.took.things == 7, "everything put in the scene is traced: %d things" % r.took.things)
	var free := _at(s, Vector3(2, 0, 8))
	check(free.r > 0.97 and free.g > 0.9, "open floor sees the whole sun and sky: %.2f, %.2f" % [free.r, free.g])
	var hid := _at(s, Vector3(-2.5, 0, 3.6))
	check(hid.r < 0.05, "the cube's shadow is dark: %.2f" % hid.r)
	# the slab hangs 6 m up: its shadow has a wide soft edge, the cube's foot a sharp one
	var under := Vector3(0, 0, 6) - Vector3(sun.x, 0, sun.z) / sun.y * 5.85
	var wide := 0
	var thin := 0
	for i in 60:
		var k := _at(s, under + Vector3(0, 0, 0.4 + i * 0.03)).r
		if k > 0.12 and k < 0.88: wide += 1
	check(_at(s, under).r < 0.2, "the slab's shadow falls where the sun says: %.2f" % _at(s, under).r)
	for i in 60:
		var k := _at(s, Vector3(-2.2, 0, 4.0 + i * 0.03)).r
		if k > 0.12 and k < 0.88: thin += 1
	check(wide > thin, "shadows soften with height: %d cm against %d cm" % [wide * 3, thin * 3])
	var glow := _at(l, Vector3(4.2, 0, 1.0))
	check(glow.r > glow.b * 2.0 and glow.r > 0.02, "the red wall reddens the floor by it: %.3f, %.3f, %.3f" % [glow.r, glow.g, glow.b])
	check(_at(s, Vector3(4.6, 0, 0)).g < free.g - 0.15, "and corners are dimmer than the open: %.2f" % _at(s, Vector3(4.6, 0, 0)).g)
	var seen := _at(m, Vector3(1.5, 0.05, -4.0))
	check(seen.a > 0.9 and seen.g > seen.b * 2.0, "the pool mirrors the green wall: %.2f, %.2f, %.2f" % [seen.r, seen.g, seen.b])
	check(_at(m, Vector3(2, 0, 8)).a == 0.0, "and nothing else is a mirror")
	# take the cube away and its shadow must go
	things[1].visible = false
	r.move("t1", 0, things[1].transform, false)
	for i in 30:
		day.update(0.40, 0.0)
		await process_frame
	await RenderingServer.frame_post_draw
	hid = _at(r.picture("sun_out"), Vector3(-2.5, 0, 3.6))
	check(hid.r > 0.9, "a shadow goes when the thing does: %.2f" % hid.r)
	# the origin moves under everything, and nothing may flicker
	var d := Vector3(1024, 0, -1024)
	var before := _at(r.picture("light_out"), Vector3(4.2, 0, 1.0))
	r.slide(d)
	cam.position += d
	for n: Node3D in things + [tree]: n.position += d
	r.last_build = 0
	day.update(0.40, 0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var after := _at(r.picture("light_out"), Vector3(4.2, 0, 1.0) + d)
	check(absf(before.r - after.r) < 0.02 and _at(r.picture("sun_out"), Vector3(-4.26, 0, 2.97) + d).r < 0.1, "nothing flickers when the origin moves: %.3f, then %.3f" % [before.r, after.r])
	if a.has("out"):
		root.get_texture().get_image().save_png(Args.one(a, "out", "/tmp") + "/rays.png")
		for k: String in ["sun_out", "light_out", "mirror", "shape"]:
			var im := r.picture(k)
			im.convert(Image.FORMAT_RGBA8)
			im.convert(Image.FORMAT_RGB8)
			im.save_png(Args.one(a, "out", "/tmp") + "/%s.png" % k)
	day.set_rays(false)
	r = null
	for i in 3: await process_frame
	day.set_rays(true)
	day.rays.put("floor", things[0].mesh, [things[0].transform])
	for i in 4:
		day.update(0.40, 0.0)
		await process_frame
	check(day.rays.took.get("frames", 0) > 0, "off and on again")
	day.set_rays(false)
	for i in 3: await process_frame
	print("ALL PASSED" if bad == 0 else "FAILED (%d)" % bad)
	quit(bad)
