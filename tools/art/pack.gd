extends SceneTree
## Turns what the scripts in tools/art made into meshes the game loads.
## godot --headless --path . -s tools/art/pack.gd -- --from DIR [--only body_a,...] [--out res://client/people/]

var coat := []

func _init() -> void:
	var a := Args.parse()
	var from := Args.one(a, "from", "")
	var out := Args.one(a, "out", "res://client/people/")
	var only := Args.one(a, "only", "")
	for f in DirAccess.get_files_at(from):
		if f.ends_with(".json") and not f.ends_with("_fur.json") and (only == "" or f.get_basename() in only.split(",")):
			_pack(from.path_join(f.get_basename()), out)
	quit()

func _pack(path: String, out: String) -> void:
	var head: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var raw := FileAccess.get_file_as_bytes(path + ".bin")
	var get_ := func(k: String) -> Variant:
		if not head.arrays.has(k): return null
		var q: Array = head.arrays[k]
		var b := raw.slice(int(q[0]), int(q[0]) + int(q[1]))
		if q[2] == "i": return b.to_int32_array()
		var f := b.to_float32_array()
		var fine: float = {"v": 16384.0, "uv": 8192.0, "uv2": 8192.0, "map": 8192.0}.get(k, 0.0)
		if fine > 0.0: # nobody sees a twentieth of a millimetre, and round numbers pack into a third of the space
			for i in f.size(): f[i] = roundf(f[i] * fine) / fine
		return f
	var v3 := func(k: String) -> PackedVector3Array:
		var f: PackedFloat32Array = get_.call(k)
		var o := PackedVector3Array()
		o.resize(f.size() / 3)
		for i in o.size(): o[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
		return o
	var v2 := func(k: String) -> PackedVector2Array:
		var f: PackedFloat32Array = get_.call(k)
		var o := PackedVector2Array()
		o.resize(f.size() / 2)
		for i in o.size(): o[i] = Vector2(f[i * 2], f[i * 2 + 1])
		return o
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v3.call("v")
	arr[Mesh.ARRAY_NORMAL] = v3.call("n")
	arr[Mesh.ARRAY_TEX_UV] = v2.call("uv")
	arr[Mesh.ARRAY_TEX_UV2] = v2.call("uv2")
	arr[Mesh.ARRAY_TANGENT] = get_.call("t")
	var c: PackedFloat32Array = get_.call("col")
	var col := PackedColorArray()
	col.resize(c.size() / 4)
	for i in col.size(): col[i] = Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3])
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_BONES] = get_.call("bones")
	arr[Mesh.ARRAY_WEIGHTS] = get_.call("w")
	var flags := 0
	if head.arrays.has("map"):  # where each point lies on the painted maps; pictures count from the top
		var m: PackedFloat32Array = get_.call("map")
		for i in range(1, m.size(), 2): m[i] = 1.0 - m[i]
		arr[Mesh.ARRAY_CUSTOM0] = m
		flags = Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var ix: PackedInt32Array = get_.call("i")
	for i in range(0, ix.size(), 3):  # wound the way Godot likes
		var t := ix[i + 1]
		ix[i + 1] = ix[i + 2]
		ix[i + 2] = t
	arr[Mesh.ARRAY_INDEX] = ix
	var n := path.get_file()
	if head.has("far"):  # the script made its own simpler versions
		var lods := {}
		for j in head.far.size():
			var q: PackedInt32Array = get_.call("i%d" % (j + 1))
			for i in range(0, q.size(), 3):
				var t := q[i + 1]
				q[i + 1] = q[i + 2]
				q[i + 2] = t
			lods[float(head.far[j])] = q
		if n.ends_with("_fur"):
			coat = [arr, lods, flags]
			return
		var am := ArrayMesh.new()
		var morphs: Array[Array] = []
		for k in (head.get("shapes", []) as Array).size():
			am.add_blend_shape(head.shapes[k])
			morphs.append([v3.call("mv%d" % k), v3.call("mn%d" % k), arr[Mesh.ARRAY_TANGENT]])
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, morphs, lods, flags)
		var e := ResourceSaver.save(am, out.path_join(n + ".res"), ResourceSaver.FLAG_COMPRESS)
		print("%s: %d points, %d triangles, %d levels%s" % [n, col.size(), ix.size() / 3, lods.size(), "" if e == OK else "  SAVE FAILED"])
		return
	var im := ImporterMesh.new()
	var shapes: Array[Array] = []
	var names: Array = head.get("shapes", [])
	for k in names.size():
		im.add_blend_shape(names[k])
		var s := []
		s.resize(Mesh.ARRAY_MAX)
		s[Mesh.ARRAY_VERTEX] = v3.call("mv%d" % k)
		s[Mesh.ARRAY_NORMAL] = v3.call("mn%d" % k)
		s[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
		shapes.append(s)
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, null, "", flags)
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	for k: String in head:
		if k not in ["arrays", "shapes"]: mesh.set_meta(k, head[k])
	if FileAccess.file_exists(path + "_fur.json"):
		_pack(path + "_fur", "user://")
		var body := ArrayMesh.new()
		var lods := {}
		for j in im.get_surface_lod_count(0): lods[im.get_surface_lod_size(0, j)] = im.get_surface_lod_indices(0, j)
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, im.get_surface_arrays(0), [], lods, flags)
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat[0], [], coat[1], coat[2])
		mesh = body
	var err := ResourceSaver.save(mesh, out.path_join(n + ".res"), ResourceSaver.FLAG_COMPRESS)
	print("%s: %d points, %d triangles, %d levels%s" % [n, col.size(), ix.size() / 3, im.get_surface_lod_count(0), "" if err == OK else "  SAVE FAILED"])
