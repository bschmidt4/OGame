extends SceneTree
## Puts motion made for other skeletons (Unreal-style bone names, as Quaternius and Mesh2Motion have) onto our people:
## godot --headless --path . -s tools/moves.gd -- --lib a.glb b.glb .. --clips Walk_Loop .. --out res://client/people/moves.res
## A file with a single motion in it is taken whole and named after the file. Mesh2Motion's files must be decompressed
## first (gltf-transform with meshoptimizer). Reads each file's own rest pose, so nothing needs setting by hand.
const MAP := {Rig.HIPS: "pelvis", Rig.SPINE: "spine_01", Rig.CHEST: "spine_03", Rig.NECK: "neck_01", Rig.HEAD: "Head"}
const SIDE := {Rig.CLAV: "clavicle", Rig.UARM: "upperarm", Rig.FARM: "lowerarm", Rig.HAND: "hand", Rig.FING: "middle_01", Rig.TIP: "middle_02", Rig.THUMB: "thumb_02", Rig.THIGH: "thigh", Rig.SHIN: "calf", Rig.FOOT: "foot", Rig.TOE: "ball"}
func find(n: Node, c: Variant) -> Node:
	if is_instance_of(n, c): return n
	for k in n.get_children():
		var r := find(k, c)
		if r: return r
	return null
func _init() -> void: go.call_deferred()
func go() -> void:
	var a := Args.parse()
	var lib := AnimationLibrary.new()
	for path: String in a.lib:
		var doc := GLTFDocument.new(); var st := GLTFState.new()
		if doc.append_from_file(path, st) != OK: print("cannot load ", path); continue
		var src := doc.generate_scene(st); root.add_child(src)
		var sk: Skeleton3D = find(src, Skeleton3D); var ap: AnimationPlayer = find(src, AnimationPlayer)
		var who := {}; var rest := {}; var base := {}
		var bone := func(n: String) -> int:
			var i := sk.find_bone(n)
			return i if i >= 0 else sk.find_bone(n.to_lower())
		for b: int in MAP: who[b] = bone.call(MAP[b])
		for b: int in SIDE:
			who[Rig.L + b] = bone.call(SIDE[b] + "_l"); who[Rig.R + b] = bone.call(SIDE[b] + "_r")
		for b: int in who:
			if who[b] < 0: print("missing bone ", b, " in ", path)
			rest[b] = sk.get_bone_global_rest(who[b]); base[b] = Quaternion.IDENTITY
		var dir := func(p: int, q: int) -> Vector3: return (rest[q].origin - rest[p].origin).normalized()
		for side: int in [Rig.L, Rig.R]:
			var flat := Quaternion(Vector3.BACK, PI / 2 * (1.0 if side == Rig.L else -1.0))
			var mine := flat * Vector3.DOWN
			for q: Array in [[Rig.UARM, Rig.FARM], [Rig.FARM, Rig.HAND], [Rig.HAND, Rig.FING], [Rig.FING, Rig.TIP]]:
				base[side + q[0]] = Quaternion(mine, dir.call(side + q[0], side + q[1])) * flat
			base[side + Rig.TIP] = base[side + Rig.HAND]; base[side + Rig.THUMB] = base[side + Rig.HAND]
			for q: Array in [[Rig.THIGH, Rig.SHIN], [Rig.SHIN, Rig.FOOT]]: base[side + q[0]] = Quaternion(Vector3.DOWN, dir.call(side + q[0], side + q[1]))
		if a.has("facts"): print("arm ", dir.call(Rig.L + Rig.UARM, Rig.L + Rig.FARM), " leg ", dir.call(Rig.L + Rig.THIGH, Rig.L + Rig.SHIN), " foot ", dir.call(Rig.L + Rig.FOOT, Rig.L + Rig.TOE), " hip ", rest[0].origin)
		var len_ := func(p: int, q: int) -> float: return (rest[q].origin - rest[p].origin).length()
		var legs: float = (Rig.THIGH_LEN + Rig.SHIN_LEN) / (len_.call(Rig.L + Rig.THIGH, Rig.L + Rig.SHIN) + len_.call(Rig.L + Rig.SHIN, Rig.L + Rig.FOOT))
		var want: Array = a.get("clips", [])
		for full in ap.get_animation_list():
			var n := full.get_file() if ap.get_animation_list().size() > 1 else path.get_file().get_basename()
			if ap.get_animation_list().size() > 1 and n not in want: continue
			var was := ap.get_animation(full); var to := Animation.new()
			to.length = was.length; to.step = 1.0 / 30
			var tr := {}
			for b: int in who:
				tr[b] = to.add_track(Animation.TYPE_ROTATION_3D); to.track_set_path(tr[b], "%%Rig:b%d" % b)
			var at := to.add_track(Animation.TYPE_POSITION_3D); to.track_set_path(at, "%Rig:b0")
			var prev := {}
			var steps := int(ceil(was.length * 30 - 0.001))
			for i in steps + 1:
				var t := minf(i / 30.0, was.length)
				ap.play(full); ap.seek(t, true); ap.pause()
				var g := {}
				for b: int in who: g[b] = (sk.get_bone_global_pose(who[b]).basis.get_rotation_quaternion() * rest[b].basis.get_rotation_quaternion().inverse() * base[b]).normalized()
				for b: int in who:
					var p := Rig.parent(b)
					var q: Quaternion = g[b] if p < 0 else (g[p] as Quaternion).inverse() * g[b]
					if prev.has(b) and q.dot(prev[b]) < 0: q = -q
					prev[b] = q; to.rotation_track_insert_key(tr[b], t, q)
				to.position_track_insert_key(at, t, Vector3(0, Rig.HIP_Y, 0) + (sk.get_bone_global_pose(who[0]).origin - rest[0].origin) * legs)
			to.optimize(0.002, 0.004)
			lib.add_animation(n.replace("-", "_"), to)
		src.free()
	var out := Args.one(a, "out", "")
	ResourceSaver.save(lib, out, ResourceSaver.FLAG_COMPRESS)
	print(lib.get_animation_list().size(), " clips, ", FileAccess.get_file_as_bytes(out).size() / 1024, " KB")
	quit()
