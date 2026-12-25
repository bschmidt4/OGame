extends SceneTree
## Sculpts everyone and everything they wear into client/people/*.res.
## godot --headless --path . -s tools/bake.gd -- [--only body,crop,flax_shirt] [--h 0.0036] [--out DIR]

const DIR := "res://client/people/"
var out := DIR
var fine := 0.0036

func _init() -> void:
	var a := Args.parse()
	out = Args.one(a, "out", DIR)
	fine = float(Args.one(a, "h", "0.0036"))
	var only := Args.one(a, "only", "")
	var want := only.split(",") if only != "" else PackedStringArray()
	DirAccess.make_dir_recursive_absolute(out)
	var builds := Args.one(a, "builds", "ab")
	for build in 2:
		if not builds.contains("ab"[build]): continue
		var b := People.body(build)
		var tag := "_a" if build == 0 else "_b"
		if not want or "body" in want:
			_body(b, build, tag)
		for id: String in Items.WORN:
			if id not in ["cloak", "rain_cape"] and (not want or id in want):
				var g := People.garment(id, build, b)
				_save(_parts(g[0], b, 5200), id + tag)
	for i in People.HAIRS.size():
		if not want or People.HAIRS[i] in want:
			_save(_hair(People.hair(i), [5200, 5200, 5200, 5200, 5200, 10000, 11000, 6800][i]), "hair_" + People.HAIRS[i])
	for kind: String in Beasts.KINDS:
		if (not want or kind in want) and "a" in builds:
			_beast(kind)
	for style: String in ["beard", "moustache", "long_beard"]:
		if not want or style in want:
			_save(_hair(People.beard(style), 4000 if style == "long_beard" else 1500), "hair_" + style)
	quit()

const BOX := AABB(Vector3(-0.63, -0.02, -0.24), Vector3(1.26, 1.90, 0.46))

func _body(b: Sculpt.Field, build: int, tag: String) -> void:
	var t := Time.get_ticks_msec()
	var m := Sculpt.thin(Sculpt.mesh(b, BOX, fine), 21000)
	var covers := []
	for id: String in Items.WORN.slice(0, Items.SCALP):
		covers.append(People.garment(id, build, b)[1] if id != "cloak" else func(_p: Vector3) -> float: return 1.0)
	covers.append(People.scalp)  # one past the last garment: hair
	var arr := _skinned(m, b, b)
	for i in m.v.size():
		var p: Vector3 = m.v[i]
		var bits := 0
		for k in covers.size():
			if covers[k].call(p) < -0.014: bits |= 1 << k
		arr.uv2[i].y = bits
		var flush := 0.0  # where blood shows: cheeks, nose, ears, knuckles, elbows, knees, toes
		var q := Vector3(absf(p.x), p.y, p.z)
		for s: Array in [[Vector3(0.047, 1.606, 0.066), 0.020, 0.8], [Vector3(0, 1.612, 0.112), 0.012, 0.8], [Vector3(0.088, 1.64, -0.02), 0.022, 0.8], [Vector3(0.088, 0.50, 0.05), 0.035, 0.6], [Vector3(0.09, 0.015, 0.15), 0.04, 0.6]]:
			flush = maxf(flush, s[2] * exp(-(q - s[0]).length_squared() / (s[1] * s[1])))
		var al := People.along(build, p) if People.on_arm(build, p) else -1.0
		flush = maxf(flush, 0.6 * exp(-pow((al - 0.605) / 0.03, 2)) + 0.45 * exp(-pow((al - 0.27) / 0.03, 2)) * smoothstep(0.0, -0.02, p.z + 0.012))
		arr.col[i].r = flush
		# soften the light across the face: lean its normals towards a sphere's
		var face := smoothstep(1.535, 1.57, p.y) * smoothstep(0.0, 0.03, p.z)
		var round_n := ((p - Vector3(0, 1.625, -0.03)) * Vector3(1.0, 0.75, 1.0)).normalized()
		arr.n[i] = (m.n[i] as Vector3).lerp(round_n, 0.48 * face).normalized()
	arr.face = true
	_save(_commit(arr), "body" + tag)
	var u := People.underwear(build, b)
	_save(_parts(u.legs, b, 3000), "under_legs" + tag)
	if u.body:
		_save(_parts(u.body, b, 2200), "under_body" + tag)
	print("body%s %d ms" % [tag, Time.get_ticks_msec() - t])

func _parts(parts: Array, b: Sculpt.Field, tris: int) -> ArrayMesh:
	var all := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array(), "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	var ms := []
	var total := 0
	for p: Array in parts:
		ms.append(Sculpt.mesh(p[0], BOX, fine * 1.15))
		total += ms[-1].i.size() / 3
	for k in parts.size():
		var share := int(tris * lerpf(1.0 / parts.size(), float(ms[k].i.size() / 3) / maxf(total, 1), 0.7))
		var m := Sculpt.thin(ms[k], share)
		if m.v.is_empty():
			push_error("empty part %d" % k)
			continue
		var a := _skinned(m, parts[k][0], b)
		for i in m.v.size():
			var c: Color = parts[k][1]
			a.col[i] = Color(c.r, c.g, c.b, a.col[i].a)
			a.uv2[i].y = parts[k][2]
		var off: int = all.v.size()
		for i: int in m.i: all.i.append(i + off)
		for key: String in ["v", "n", "col", "uv", "uv2", "bones", "w"]: all[key].append_array(a[key])
	return _commit(all)

func _beast(kind: String) -> void:
	var t := Time.get_ticks_msec()
	var d := Beasts.parts(kind)
	var coat := {"v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "at": PackedFloat32Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	var all := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array(), "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	for q: Dictionary in d.parts:
		var m := Sculpt.thin(Sculpt.mesh(q.f, Beasts.BOXES[kind], Beasts.STEP[kind] * fine / 0.0036 * (0.55 if q.tris <= 1100 else 1.0)), q.tris)
		if m.v.is_empty():
			push_error("empty part of %s" % kind)
			continue
		var whole: Sculpt.Field = q.f
		var flesh: Sculpt.Field = whole.base if whole.base else whole
		var a := _skinned(m, whole, flesh, q.soft)
		if q.has("pelt"): _grow(coat, a, q.pelt)
		for i in m.v.size():
			var c: Color = q.paint.call(m.v[i], m.n[i]) if q.paint is Callable else q.paint
			a.col[i] = Color(c.r, c.g, c.b, a.col[i].a)
			a.uv2[i].y = q.kind
		_append(all, a)
	for q: Dictionary in d.get("made", []):
		var a := _refit(kind, q)
		if q.has("pelt"): _grow(coat, a, q.pelt)
		_append(all, a)
	for e: Dictionary in d.eyes:
		for s: float in ([1.0, -1.0] if e.at.x > 0.0 else [1.0]):  # a cyclops has but one
			_append(all, _eye(e.at * Vector3(s, 1, 1), e.r, (e.look * Vector3(s, 1, 1)).normalized(), e.iris, e.get("white", 1.0)))
	_save(_coated(_commit(all), coat), kind)
	print("%s %d ms" % [kind, Time.get_ticks_msec() - t])

func _append(all: Dictionary, a: Dictionary) -> void:
	var off: int = all.v.size()
	for i: int in a.i: all.i.append(i + off)
	for key: String in ["v", "n", "col", "uv", "uv2", "bones", "w"]: all[key].append_array(a[key])

## A person's body, hair or armour, from tools/art, made over for other bones: every point goes where its bones have
## gone, stretched by `girth` about them. q: {name, girth, kind, paint, and maybe shapes, under, warp, curl}.
func _refit(kind: String, q: Dictionary) -> Dictionary:
	var src: ArrayMesh = load(DIR + q.name + ".res")
	var a := src.surface_get_arrays(0)
	var shapes := src.surface_get_blend_shape_arrays(0)
	var old := Rig.rest(0)
	var fit := Beasts.fit(kind, q.girth, q.get("curl", 0.0))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var map: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0] if a[Mesh.ARRAY_CUSTOM0] else PackedFloat32Array()
	var fine_: Image = null  # creases, as light and shade
	var path: String = DIR + q.name + "_n.png"
	if FileAccess.file_exists(path): fine_ = Image.load_from_file(ProjectSettings.globalize_path(path))
	var grow: Image = Image.load_from_file(ProjectSettings.globalize_path(DIR + "body_a_s.png")) if q.name == "body_a" else null
	var out := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array(), "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	var to := PackedInt32Array()
	to.resize(v.size())
	to.fill(-1)
	for i in v.size():
		if uv2[i].y < -0.5 or int(uv2[i].y + 0.5) & q.get("under", 0) and v[i].y > q.get("hem", -INF): continue  # eyes and lashes, for it has its own, and skin nobody sees
		if q.has("without") and q.without.call(v[i]): continue
		var p := v[i]
		var nm := n[i]
		for k in shapes.size():
			var s: float = q.get("shapes", {}).get(String(src.get_blend_shape_name(k)), 0.0)
			if s == 0.0: continue
			p += (shapes[k][Mesh.ARRAY_VERTEX][i] - v[i]) * s
			nm += (shapes[k][Mesh.ARRAY_NORMAL][i] - n[i]) * s
		var kinds := Vector2(uv2[i].y, map[i * 2] if map else -1.0)
		var spot := Vector2(map[i * 2], map[i * 2 + 1]) if map else Vector2(-1, -1)
		if q.has("warp"):
			var e := 0.0006
			var was := p
			p = q.warp.call(was)
			var x := nm.cross(Vector3.UP if absf(nm.y) < 0.9 else Vector3.RIGHT).normalized()
			var y := nm.cross(x)
			var bent: Vector3 = (q.warp.call(was + x * e) - p).cross(q.warp.call(was + y * e) - p)
			if bent.length() > e * e * 0.1: nm = bent.normalized()
			if q.get("seam", false) and absf(p.x) < 0.007 and p.y > 1.60 and p.z > 0.05:  # where two halves of a face were drawn together
				nm = Vector3(nm.x * smoothstep(0.0, 0.007, absf(p.x)), nm.y, maxf(nm.z, 0.35)).normalized()
		var at := Vector3.ZERO
		var facing := Vector3.ZERO
		for k in 4:
			var b := bones[i * 4 + k]
			if b >= Rig.HAIR1: b = Rig.HEAD
			if q.get("cuffed", false) and b in [Rig.L + Rig.FOOT, Rig.L + Rig.TOE, Rig.R + Rig.FOOT, Rig.R + Rig.TOE]: b = (Rig.L if b < Rig.R else Rig.R) + Rig.SHIN
			var h := w[i * 4 + k]
			if h <= 0.0: continue
			var t: Transform3D = fit[b] * old[b].affine_inverse()
			at += t * p * h
			facing += t.basis.inverse().transposed() * nm * h
			out.bones.append(b); out.w.append(h)
		while out.bones.size() % 4: out.bones.append(0); out.w.append(0.0)
		if at.y < 0.004 and q.name == "body_a": at.y = maxf(at.y, 0.0)
		facing = facing.normalized()
		var open_ := col[i].a
		if fine_ and spot.x >= 0.0: open_ = minf(open_, fine_.get_pixelv(Vector2i((spot.posmod(1.0) * Vector2(fine_.get_size() - Vector2i.ONE)))).b)
		if q.kind is float or q.kind is int: if q.kind == 5: open_ = maxf(open_, 0.62)  # worn leather is dark enough without soot in every fold
		var hair := grow.get_pixelv(Vector2i(spot.posmod(1.0) * Vector2(grow.get_size() - Vector2i.ONE))) if grow else Color.BLACK
		var c: Color = q.paint.call(at, facing, col[i], hair, kinds.x)
		to[i] = out.v.size()
		out.v.append(at); out.n.append(facing)
		out.col.append(Color(c.r, c.g, c.b, open_))
		out.uv.append(Vector2(at.x, at.y)); out.uv2.append(Vector2(at.z, q.kind.call(kinds.x) if q.kind is Callable else q.kind))
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		if to[idx[i]] >= 0 and to[idx[i + 1]] >= 0 and to[idx[i + 2]] >= 0:
			for k in 3: out.i.append(to[idx[i + k]])
	return out

## Locks of real fur over whatever part of a skin `pelt` gives a colour whose alpha is their length, as client/shaders/
## beast_fur.gdshader draws them: two flat pieces each, combed down and standing a little off.
func _grow(coat: Dictionary, a: Dictionary, pelt: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for t in range(0, a.i.size(), 3):
		var i0: int = a.i[t]
		var p0: Vector3 = a.v[i0]
		var e1: Vector3 = a.v[a.i[t + 1]] - p0
		var e2: Vector3 = a.v[a.i[t + 2]] - p0
		var area := e1.cross(e2).length() * 0.5
		var first: Color = pelt.call(p0, a.n[i0])
		if first.a <= 0.0: continue
		var many := area * minf(44.0 / (first.a * first.a), 90000.0)
		for k in int(many) + int(rng.randf() < fposmod(many, 1.0)):
			var u := rng.randf()
			var v := rng.randf()
			if u + v > 1.0: u = 1.0 - u; v = 1.0 - v
			var n: Vector3 = a.n[i0]
			var long := first.a * rng.randf_range(0.7, 1.15)
			var down := (Vector3(0, -1, 0) + Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()) * 0.28)
			down = (down - n * down.dot(n)).normalized()
			var p := p0 + e1 * u + e2 * v + n * long * rng.randf_range(0.0, 0.16)
			var across := down.cross(n).normalized() * long * 0.075
			var q := p + (down * 0.86 + n * 0.34) * long * 0.5
			var r := q + (down * 0.95 + n * 0.10 + Vector3(0, -0.15, 0)) * long * 0.5
			var row := [p, q, r]
			var id: int = coat.v.size() / 6
			for j in 6:
				var s := -1.0 if j % 2 == 0 else 1.0
				var at: Vector3 = row[j / 2] + across * s * [1.0, 0.9, 0.45][j / 2]
				var side := (n + across.normalized() * s * 0.45).normalized()
				coat.v.append(at); coat.n.append(side); coat.t.append_array([down.x, down.y, down.z, 1.0])
				coat.col.append(Color(first.r, first.g, first.b, [0.35, 0.75, 1.0][j / 2]))
				coat.uv.append(Vector2(at.x, at.y)); coat.uv2.append(Vector2(at.z, 1.12 if first.a > 0.03 else 1.0))
				coat.at.append_array([id + (0.001 if s < 0 else 0.999), j / 2 * 0.5])
				for b in 4: coat.bones.append(a.bones[i0 * 4 + b]); coat.w.append(a.w[i0 * 4 + b])

func _coated(m: ArrayMesh, coat: Dictionary) -> ArrayMesh:
	var locks: int = coat.v.size() / 6
	if locks == 0: return m
	var order := range(locks)
	seed(5)
	order.shuffle()
	var idx := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for k in locks:
		for l in 3:
			if k < locks / [1, 2, 5][l]:
				for v: int in [0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4]: idx[l].append(order[k] * 6 + v)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = coat.v; arr[Mesh.ARRAY_NORMAL] = coat.n; arr[Mesh.ARRAY_TANGENT] = coat.t; arr[Mesh.ARRAY_COLOR] = coat.col
	arr[Mesh.ARRAY_TEX_UV] = coat.uv; arr[Mesh.ARRAY_TEX_UV2] = coat.uv2; arr[Mesh.ARRAY_CUSTOM0] = coat.at
	arr[Mesh.ARRAY_BONES] = coat.bones; arr[Mesh.ARRAY_WEIGHTS] = coat.w; arr[Mesh.ARRAY_INDEX] = idx[0]
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {0.012: idx[1], 0.04: idx[2]}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	print("  %d locks" % locks)
	return m

## A ball whose UVs say how far each point lies from where the eye looks. white: how much of it the iris takes up;
## less than all of it shows white around, as people's do.
func _eye(at: Vector3, r: float, look: Vector3, iris: Color, white := 1.0) -> Dictionary:
	var a := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array(), "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	var x := Vector3.UP.cross(look).normalized()
	var y := look.cross(x)
	var ball := Meshes.ico(3)
	for v: Vector3 in ball[0]:
		var n := v.normalized()
		a.v.append(at + n * r); a.n.append(n); a.col.append(Color(iris.r, iris.g, iris.b, 1.0))
		a.uv.append(Vector2(n.dot(x), n.dot(y)) / white if n.dot(look) > 0.0 else Vector2(2, 2) / white); a.uv2.append(Vector2(0.0 if white == 1.0 else 1.0, 4))
		a.bones.append_array([BeastRig.HEAD, 0, 0, 0]); a.w.append_array([1.0, 0.0, 0.0, 0.0])
	a.i = PackedInt32Array(ball[1])
	return a

func _hair(f: Sculpt.Field, tris: int) -> ArrayMesh:
	var m := Sculpt.thin(Sculpt.mesh(f, AABB(Vector3(-0.2, 1.33, -0.3), Vector3(0.4, 0.55, 0.5)), 0.0030), tris)
	var arr := _skinned(m, f, null)
	for i in m.v.size():  # let the shine run over the whole head, not lock by lock
		var p: Vector3 = m.v[i]
		var ball := ((p - Vector3(0, 1.66, -0.02)) * Vector3(1.2, 1.0, 1.0)).normalized()
		arr.n[i] = (m.n[i] as Vector3).lerp(ball, 0.5 * smoothstep(1.56, 1.62, p.y)).normalized()
	arr.face = true
	return _commit(arr)

func _skinned(m: Dictionary, f: Sculpt.Field, b: Sculpt.Field, soft := 0.016) -> Dictionary:
	var n: int = m.v.size()
	var a := {"v": m.v, "n": m.n.duplicate(), "i": m.i, "col": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "bones": PackedInt32Array(), "w": PackedFloat32Array()}
	a.col.resize(n); a.uv.resize(n); a.uv2.resize(n); a.bones.resize(n * 4); a.w.resize(n * 4)
	var got := []
	got.resize(n)
	Sculpt.each(func(i: int) -> void:
		var p: Vector3 = m.v[i]
		var w: Array = Sculpt.weights(b, p, soft) if b else ([[Rig.HEAD, 0, 0, 0], [1.0, 0.0, 0.0, 0.0]] if p.z > -0.115 else Sculpt.weights(f, p, 0.012))
		got[i] = [w, Sculpt.openness(f, p, m.n[i])], n)
	for i in n:
		var p: Vector3 = m.v[i]
		a.col[i] = Color(0, 0, 0, got[i][1])
		a.uv[i] = Vector2(p.x, p.y)
		a.uv2[i] = Vector2(p.z, 0)
		for k in 4:
			a.bones[i * 4 + k] = got[i][0][0][k]
			a.w[i * 4 + k] = got[i][0][1][k]
	return a

func _commit(a: Dictionary) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a.v; arr[Mesh.ARRAY_NORMAL] = a.n; arr[Mesh.ARRAY_INDEX] = a.i
	arr[Mesh.ARRAY_COLOR] = a.col; arr[Mesh.ARRAY_TEX_UV] = a.uv; arr[Mesh.ARRAY_TEX_UV2] = a.uv2
	arr[Mesh.ARRAY_BONES] = a.bones; arr[Mesh.ARRAY_WEIGHTS] = a.w
	var im := ImporterMesh.new()
	var shapes: Array[Array] = []
	if a.get("face", false):
		shapes = _morphs(a)
	for k in shapes.size():
		im.add_blend_shape(Look.SHAPES[k])
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, shapes)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

## Where every point goes, and which way it then faces, for each shape a face can take.
func _morphs(a: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	for k in Look.SHAPES.size():
		var v: PackedVector3Array = a.v.duplicate()
		var n: PackedVector3Array = a.n.duplicate()
		for i in v.size():
			var p: Vector3 = a.v[i]
			var d := People.morph(k, p)
			if d == Vector3.ZERO: continue
			v[i] = p + d
			var e := 0.0008
			var j := Basis(People.morph(k, p + Vector3(e, 0, 0)) - d, People.morph(k, p + Vector3(0, e, 0)) - d, People.morph(k, p + Vector3(0, 0, e)) - d)
			var m := Basis(Vector3.RIGHT + j.x / e, Vector3.UP + j.y / e, Vector3.BACK + j.z / e)
			if absf(m.determinant()) > 0.05:
				n[i] = (m.inverse().transposed() * (a.n[i] as Vector3)).normalized()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n
		out.append(arr)
	return out

func _save(m: ArrayMesh, n: String) -> void:
	var err := ResourceSaver.save(m, out.path_join(n + ".res"), ResourceSaver.FLAG_COMPRESS)
	print("%s: %d vertices, %d triangles%s" % [n, m.surface_get_array_len(0), m.surface_get_array_index_len(0) / 3, "" if err == OK else "  SAVE FAILED"])
