extends SceneTree
## Anti-aliasing reads a triangle's values at the middle of the pixel even where only the pixel's rim is
## covered, so on edges a colour can come out below zero or above one. A shader that raises that to a
## power gets a NaN, and glow makes a white ball of it. This draws thousands of slivers through each of
## the game's own materials and counts the pixels that are not a sane amount of light.
## Needs a display, so tests/run.sh leaves it out. Run it after any change to a shader:
##   godot --path . --resolution 480x270 -s tests/edges.gd [-- --only ground --msaa 2 --time 0.757]

var bad := 0

func _init() -> void: _run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	bad += int(not ok)

## Slivers seen edge-on, from nearly black to white and from one end of every other value to the other.
func _slivers() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5000:
		var c := Vector3(rng.randf_range(-8, 8), rng.randf_range(-4.5, 4.5), rng.randf_range(-3, 3))
		var along := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0).normalized() * 0.5
		var thin := Vector3(-along.y, along.x, 0) * rng.randf_range(0.005, 0.06)
		var low := rng.randi() % 3
		var at := [c, c + along + Vector3(0, 0, 3), c + thin]
		for k in 3:
			var v := 0.01 if k == low else 0.95
			st.set_color(Color(v, v * 0.9, v * 0.7, v))
			st.set_uv(Vector2(v, 1.0 - v))
			st.set_uv2(Vector2(v, 1.0))
			st.set_normal(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0, 1)).normalized())
			st.add_vertex(at[k])
	return st.commit()

## Grass makes its own slivers out of twelve numbers a tuft (client/shaders/sward.gdshader).
func _tufts() -> Sward:
	var s := Sward.new(true)
	s.set_density(1.0)
	var soil := PackedByteArray()
	soil.resize(16 + 33 * 33 * 12)
	soil.encode_float(8, -4.5)
	soil.encode_float(12, 9.0)
	for i in 33 * 33:
		var bright := i * 7 % 256
		for k: Array in [[1, i / 33 * 7], [2, 60 + i % 190], [4, bright], [5, bright], [6, 255 - bright], [7, 255]]: soil[16 + i * 12 + k[0]] = k[1]
	var free := PackedByteArray()
	free.resize(4096)
	free.fill(TerrainJob.FREE)
	s.ox = 16.0
	s.oz = 24.0
	s.lay(Vector2i.ZERO, soil, free, Sward.by_hand(soil, free, 3))
	return s

func _run() -> void:
	var a := Args.parse()
	root.msaa_3d = int(Args.one(a, "msaa", "2")) as Viewport.MSAA
	var day := Daylight.new()
	root.add_child(day)
	day.set_quality(0)
	var t := float(Args.one(a, "time", "0.757"))
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 10)
	root.add_child(cam)
	cam.current = true
	var air := Air.new()
	root.add_child(air)
	var stuff := MeshInstance3D.new()
	stuff.mesh = _slivers()
	root.add_child(stuff)
	var tufts := _tufts()
	root.add_child(tufts)
	var probe := Probe.new()
	var c := Compositor.new()
	c.compositor_effects = [probe]
	day.we.compositor = c
	var beast := ShaderMaterial.new()
	beast.shader = preload("res://client/shaders/creature.gdshader")
	beast.set_shader_parameter("paint", Meshes.paint())
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://client/shaders/mist.gdshader")
	mist.set_shader_parameter("paint", Meshes.paint())
	var water := ShaderMaterial.new()
	var river := ShaderMaterial.new()
	water.shader = preload("res://client/shaders/water.gdshader")
	river.shader = preload("res://client/shaders/river.gdshader")
	for m: ShaderMaterial in [water, river]:
		m.set_shader_parameter("paint", Meshes.paint())
		m.set_shader_parameter("swell_n", Foliage.noise_tex("swell_n"))
	var fur := ShaderMaterial.new()
	fur.shader = preload("res://client/shaders/beast_fur.gdshader")
	fur.set_shader_parameter("paint", Meshes.paint())
	var stone := Megalith._material({"rock": 0.5, "turf": Color(0.44, 0.59, 0.21)})
	stuff.set_instance_shader_parameter("cell", Vector4(0, 0, 0.5, 1))
	stuff.set_instance_shader_parameter("awake", 1.0)
	var mats := {"ground": Foliage.ground(), "boulder": Foliage.ground(0.6), "grass": null, "reed": Foliage.clutter("reed").surface_get_material(0), "leaf": Foliage.leaves("puff"),
		"toon": Meshes.plain(), "masonry": Meshes.masonry(), "surface": Mason.surface(), "grounded": Mason.surface("grounded"), "mapped": Mason.surface("mapped", {"layer": Mason.RUBBLE}), "bark": Foliage.bark("oak", 0.05), "skin": Avatar._mat(0, 0, ""), "hair": Avatar._mat(1, 0, ""), "clothes": Avatar._mat(2, 0, "flax_shirt_a"), "fur": fur,
		"wave": BossFx._wave_mat(BossFx.GOLD), "ice": BossFx._ice_mat(), "mist": mist, "creature": beast, "water": water, "river": river, "megalith": stone}
	for n: String in mats:
		if a.has("only") and Args.one(a, "only", "") != n: continue
		stuff.material_override = mats[n]
		stuff.visible = n != "grass"
		tufts.visible = n == "grass"
		day.update(t, 0.0)
		for i in 2: await process_frame
		probe.count = 0; probe.peak = 0.0; probe.spots.clear()
		for i in 5: await process_frame
		check(probe.count == 0 and probe.peak < 12.0, "%s: %d broken pixels, brightest %.1f %s" % [n, probe.count, probe.peak, probe.spots.slice(0, 3)])
	stuff.visible = false
	tufts.visible = false
	if not a.has("only") or Args.one(a, "only", "") == "air":  # and nothing that drifts by may blind anyone
		day.set_quality(0)
		var lands := {"pollen": [0, 0, 0, 0, 0], "sand": [1, 0, 0, 0, 0], "ember": [0, 1, 0, 0, 0], "gloam fireflies": [0, 0, 1, 0, 0], "fen fireflies": [0, 0, 0, 1, 0], "petal": [0, 0, 0, 0, 1]}
		for n: String in lands:
			air.update(Vector3(0, 0, 2), lands[n].map(func(v: int) -> float: return float(v)), 0.0, 0.9, Color.GRAY)
			for i in 3: await process_frame
			probe.count = 0; probe.peak = 0.0; probe.spots.clear()
			for i in 6: await process_frame
			check(probe.count == 0 and probe.peak < 12.0, "%s: brightest %.1f, %d broken" % [n, probe.peak, probe.count])
	print("ALL PASSED" if bad == 0 else "FAILED (%d)" % bad)
	quit(int(bad > 0))
