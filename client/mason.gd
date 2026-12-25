class_name Mason
## Builds things out of planks, beams, blocks, plates and thatch, for client/shaders/surface.gdshader.
##
## Pick what to work with (`stock`), then lay it: `bar` is any length of timber, dressed block or plate, with worn
## edges and its own window on the texture; `stud`, `tube`, `quad` and `sheet` do nails, round things, flat faces and
## anything curved. Every mesh carries its own simpler versions: put parts into NEAR, MID and FAR through `lods`, and
## the engine picks by how large they are on the screen.
##
##     var m := Mason.new(7)                          # the same number gives the same thing
##     m.stock(Mason.STONE, 0.03, 1, 0.0, 0.015)      # cut stone, 3 cm worn edges, corners 1.5 cm off true
##     m.bar(Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), Vector3(0.8, 0.5, 0.4), m.tone(0.1))
##     mesh_instance.mesh = m.done()
##
## What a vertex carries: COLOR rgb, a tone the texture is multiplied by twice over (0.5 leaves it as painted), a, how
## clean it is; UV, tiles of texture; UV2, the layer, and how open to the weather it is; CUSTOM0, where on its face it
## is and half that face's size in metres, so that the shader can wear the edges and dirty the joints; TANGENT, the way
## U runs. Meshes without any of that can use `surface()` with a `layer`: the shader then works it all out from
## position and normal, in the mesh's own space:
##
##     mesh_instance.material_override = Mason.surface("tower", {"layer": Mason.RUBBLE, "scale": 2.0, "moss": 0.5})
##
## Flat walls and roofs at any angle come out right that way. Round things show joins, so make those with `tube`.

enum {BEAM, BOARD, END, STONE, ROUGH, RUBBLE, PLASTER, THATCH, SLATE, SLATES, IRON, RUST, PAVING, CLOTH, HIDE, LEADED}
## How many metres one tile of each covers. The grain of BEAM and BOARD runs along U, the straw of THATCH along V.
const SPAN: Array[float] = [0.9, 1.1, 0.55, 1.4, 1.1, 2.0, 2.2, 0.9, 1.2, 2.6, 1.6, 1.2, 1.9, 0.35, 0.9, 0.8]
const NEAR := 1
const MID := 2   ## from where a centimetre and a half is less than a pixel (about 20 m)
const FAR := 4   ## from where 12 cm is (about 150 m)
const PLAIN := Color(0.5, 0.5, 0.5)

static var _mats := {}

## The material of everything built. opts: any uniform of the shader, such as moss, weather, tint, or
## layer and scale for meshes that weren't made here.
static func surface(name := "built", opts := {}) -> ShaderMaterial:
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/surface_grounded.gdshader") if name == "grounded" else preload("res://client/shaders/surface.gdshader")
		m.set_shader_parameter("color_sheets", preload("res://client/textures/built_color.webp"))
		m.set_shader_parameter("detail_sheets", preload("res://client/textures/built_detail.jpg"))
		m.set_shader_parameter("paint", Meshes.paint())
		for k: String in opts: m.set_shader_parameter(k, opts[k])
		_mats[name] = m
	return _mats[name]

var at := Transform3D.IDENTITY  ## where the next parts go: everything is laid relative to this
var lods := NEAR | MID          ## which versions the next parts belong to
var open := 1.0                 ## how much rain and moss reach them
var foot := -INF                ## the height dirt splashes up from
var layer := BOARD
var bevel := 0.02
var segs := 1       ## pieces along a bar, so that it can waver
var sway := 0.0     ## how far it wavers, in metres
var jag := 0.0      ## how far its corners are off true
var cap := END      ## what its ends show; -1 leaves them open, for ends nobody sees
var dome := 0.06    ## how round a flat face looks
var rng := RandomNumberGenerator.new()

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _t := PackedFloat32Array()
var _c := PackedColorArray()
var _u := PackedVector2Array()
var _w := PackedVector2Array()
var _e := PackedFloat32Array()
var _near := PackedInt32Array()
var _mid := PackedInt32Array()
var _far := PackedInt32Array()

func _init(seed_ := 1) -> void:
	rng.seed = hash(seed_)

func r(lo := 0.0, hi := 1.0) -> float: return rng.randf_range(lo, hi)

## A tone near the texture's own, off by up to k, times `by`.
func tone(k := 0.1, by := Color.WHITE) -> Color:
	var v := r(-k, k)
	var warm := r(-0.25, 0.25) * k
	return Color(0.5 * by.r * (1.0 + v + warm), 0.5 * by.g * (1.0 + v), 0.5 * by.b * (1.0 + v - warm))

func stock(layer_: int, bevel_ := 0.02, segs_ := 1, sway_ := 0.0, jag_ := 0.0, cap_ := -2, dome_ := 0.06) -> void:
	layer = layer_
	bevel = bevel_
	segs = segs_
	sway = sway_
	jag = jag_
	cap = layer_ if cap_ == -2 else cap_
	dome = dome_

## A place for a bar: its length along `along`, its broad face towards `face`.
static func lay(p: Vector3, along: Vector3, face: Vector3) -> Transform3D:
	var x := along.normalized()
	var z := (face - x * face.dot(x)).normalized()
	return Transform3D(Basis(x, z.cross(x), z), p)

func _vert(p: Vector3, n: Vector3, t: Vector3, uv: Vector2, e: Vector4, col: Color) -> void:
	_v.append(p)
	_n.append(n)
	t = (t - n * t.dot(n)).normalized()  # packed together with the normal, which only works at right angles
	_t.push_back(t.x); _t.push_back(t.y); _t.push_back(t.z); _t.push_back(1.0)
	col.a = 1.0 if p.y > foot + 1.2 else 1.0 - 0.62 * exp(-maxf(p.y - foot, 0.0) * 4.5)
	_c.append(col)
	_u.append(uv)
	_e.push_back(e.x); _e.push_back(e.y); _e.push_back(e.z); _e.push_back(e.w)

func _tag(count: int, layer_: int) -> void:
	var w := Vector2(layer_, open)
	for i in count: _w.append(w)

func _tri(a: int, b: int, c: int, to: int) -> void:  # counter-clockwise from outside; Godot wants the other way
	if to & NEAR: _near.push_back(a); _near.push_back(c); _near.push_back(b)
	if to & MID: _mid.push_back(a); _mid.push_back(c); _mid.push_back(b)
	if to & FAR: _far.push_back(a); _far.push_back(c); _far.push_back(b)

func _four(a: int, b: int, c: int, d: int, to: int) -> void:
	_tri(a, b, c, to)
	_tri(a, c, d, to)

const _CY: Array[float] = [-1.0, 1.0, 1.0, -1.0]
const _CZ: Array[float] = [1.0, 1.0, -1.0, -1.0]

## A length of something, s.x along the place's x, s.y across, s.z thick. taper: how much narrower its far end is.
func bar(place: Transform3D, s: Vector3, col := PLAIN, taper := 1.0) -> void:
	var g := at * place
	var x := g.basis.x
	var y := g.basis.y
	var z := g.basis.z
	var hx := s.x * 0.5
	var hy := s.y * 0.5
	var hz := s.z * 0.5
	var b := minf(bevel, minf(hy, hz) * 0.7)
	var in_ := b if cap >= 0 else 0.0
	var k := 1.0 / SPAN[layer]
	var u0 := r()
	var v0 := r()
	var dirs: Array[Vector3] = [y, -z, -y, z]
	var nrms: Array[Vector3] = [z, y, -z, -y]
	var wide: Array[float] = [s.y, s.z, s.y, s.z]
	var off: Array[Vector3] = []
	for i in 8: off.append(Vector3(r(-1, 1) * 0.6, r(-1, 1), r(-1, 1) * 0.6) * jag if jag > 0.0 else Vector3.ZERO)
	for f in 4:  # every face lies a little its own way
		if jag > 0.0: nrms[f] = (nrms[f] + (x * r(-1, 1) + dirs[f] * r(-1, 1)) * 0.07).normalized()
	var p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var ends: Array[Vector3] = []
	if lods & NEAR:
		var base := _v.size()
		for i in segs + 1:
			var q := float(i) / segs
			var px := lerpf(-hx + in_, hx - in_, q)
			var w := lerpf(1.0, taper, q)
			var my := r(-sway, sway)
			var mz := r(-sway, sway) * 0.5
			for c in 4:
				var o := off[c].lerp(off[c + 4], q)
				p[c] = g.origin + x * (px + o.x) + y * (_CY[c] * hy * w + o.y + my + (r(-sway, sway) * 0.5 if sway > 0.0 else 0.0)) + z * (_CZ[c] * hz * w + o.z + mz)
			var run := 0.0
			for f in 4:
				var d := dirs[f]
				var nn := nrms[f]
				var half := maxf(wide[f] * 0.5 - b, 0.001)
				var tip := x * (dome * (q * 2.0 - 1.0))
				_vert(p[f] + d * b, (nn - d * dome + tip).normalized(), x, Vector2(u0 + px * k, v0 - (run + b) * k), Vector4(px, -half, hx - in_, half), col)
				_vert(p[(f + 1) % 4] - d * b, (nn + d * dome + tip).normalized(), x, Vector2(u0 + px * k, v0 - (run + wide[f] - b) * k), Vector4(px, half, hx - in_, half), col)
				run += wide[f]
		_tag(8 * (segs + 1), layer)
		for i in segs:
			var o := base + i * 8
			for f in 4:
				_four(o + f * 2, o + f * 2 + 8, o + f * 2 + 9, o + f * 2 + 1, NEAR)
				var j := (f * 2 + 2) % 8
				_four(o + f * 2 + 1, o + f * 2 + 9, o + j + 8, o + j, NEAR)
		if cap >= 0:
			for far_end: bool in [false, true]:
				var sg := 1.0 if far_end else -1.0
				var w := taper if far_end else 1.0
				var ring := base + (segs * 8 if far_end else 0)
				var c0 := _v.size()
				for c in 4:
					var o := off[c + 4 if far_end else c]
					var q := Vector2(_CY[c] * (hy * w - b), _CZ[c] * (hz * w - b))
					_vert(g.origin + x * (hx * sg + o.x) + y * (q.x + o.y) + z * (q.y + o.z), x * sg, y * sg, _cap_uv(q * Vector2(sg, 1.0), u0, v0, k), Vector4(q.x, q.y, hy, hz), col)
				_tag(4, cap)
				if far_end: _four(c0 + 3, c0 + 2, c0 + 1, c0, NEAR)
				else: _four(c0, c0 + 1, c0 + 2, c0 + 3, NEAR)
				for f in 4:
					var a := ring + f * 2
					var c1 := c0 + (f + 1) % 4
					var a2 := ring + (f * 2 + 2) % 8
					if far_end:
						_four(a, c0 + f, c1, a + 1, NEAR)
						_tri(a + 1, c1, a2, NEAR)
					else:
						_four(a + 1, c1, c0 + f, a, NEAR)
						_tri(a2, c1, a + 1, NEAR)
	var rest := lods & ~NEAR
	if rest == 0: return
	for i in 2:
		var w := taper if i else 1.0
		for c in 4:
			var o := off[c + 4 * i]
			ends.append(g.origin + x * (hx * (i * 2.0 - 1.0) + o.x) + y * (_CY[c] * hy * w + o.y) + z * (_CZ[c] * hz * w + o.z))
	var o0 := _v.size()
	var run := 0.0
	for f in 4:
		for i in 2:
			for j in 2:
				_vert(ends[i * 4 + (f + j) % 4], nrms[f], x, Vector2(u0 + hx * (i * 2.0 - 1.0) * k, v0 - (run + wide[f] * j) * k), Vector4(hx * (i * 2.0 - 1.0), wide[f] * (j - 0.5), hx, wide[f] * 0.5), col)
		run += wide[f]
		_four(o0 + f * 4, o0 + f * 4 + 2, o0 + f * 4 + 3, o0 + f * 4 + 1, rest)
	_tag(16, layer)
	if cap >= 0:
		for i in 2:
			var sg := i * 2.0 - 1.0
			var c0 := _v.size()
			for c in 4: _vert(ends[i * 4 + c], x * sg, y * sg, _cap_uv(Vector2(_CY[c] * hy * sg, _CZ[c] * hz), u0, v0, k), Vector4(_CY[c] * hy, _CZ[c] * hz, hy, hz), col)
			_tag(4, cap)
			if i: _four(c0 + 3, c0 + 2, c0 + 1, c0, rest)
			else: _four(c0, c0 + 1, c0 + 2, c0 + 3, rest)

func _cap_uv(q: Vector2, u0: float, v0: float, k: float) -> Vector2:  # end grain has its rings near the middle
	return Vector2(0.62 + (u0 - 0.5) * 0.3 + q.x / SPAN[END], 0.46 + (v0 - 0.5) * 0.3 - q.y / SPAN[END]) if cap == END else Vector2(u0 + q.x * k, v0 - q.y * k)

## A nail, rivet or peg seen from outside: a low dome of 2 r across, h high.
func stud(p: Vector3, face: Vector3, rad: float, h: float, layer_ := IRON, col := PLAIN) -> void:
	var n := (at.basis * face).normalized()
	var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var c := at * p
	var o := _v.size()
	var uv := Vector2(r(), r())
	for i in 6:
		var d := x * cos(TAU * i / 6.0) + y * sin(TAU * i / 6.0)
		_vert(c + d * rad, (d + n * 0.35).normalized(), x, uv + Vector2(d.dot(x), d.dot(y)) * rad, Vector4(0, 0, 9, 9), col)
	_vert(c + n * h, n, x, uv, Vector4(0, 0, 9, 9), col)
	_tag(7, layer_)
	for i in 6: _tri(o + i, o + (i + 1) % 6, o + 6, lods)

## A round thing through the given points, with a radius at each. ends: what closes it, or -1.
func tube(pts: Array[Vector3], rad: Array[float], sides := 8, col := PLAIN, ends := -1) -> void:
	var k := 1.0 / SPAN[layer]
	var u := r()
	var v0 := r()
	var o := _v.size()
	var x := Vector3.ZERO
	var turns := maxf(roundf(TAU * rad[0] * k * 2.0), 1.0) * 0.5
	for i in pts.size():
		var fwd := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0: x = fwd.cross(Vector3.FORWARD if absf(fwd.z) < 0.9 else Vector3.RIGHT)
		x = (x - fwd * x.dot(fwd)).normalized()
		var y := fwd.cross(x)
		if i: u += pts[i].distance_to(pts[i - 1]) * k
		var lean := (rad[mini(i + 1, pts.size() - 1)] - rad[maxi(i - 1, 0)]) / maxf(pts[mini(i + 1, pts.size() - 1)].distance_to(pts[maxi(i - 1, 0)]), 0.001)
		for j in sides + 1:
			var a := TAU * j / sides
			var d := x * cos(a) + y * sin(a)
			_vert(at * (pts[i] + d * rad[i]), at.basis * (d - fwd * lean).normalized(), at.basis * fwd, Vector2(u, v0 + turns * j / sides), Vector4(0, 0, 9, 9), col)
	_tag((sides + 1) * pts.size(), layer)
	for i in pts.size() - 1:
		for j in sides:
			var a := o + i * (sides + 1) + j
			_four(a, a + 1, a + sides + 2, a + sides + 1, lods)
	if ends >= 0:
		for i: int in [0, pts.size() - 1]:
			var n := (pts[1] - pts[0]).normalized() * -1.0 if i == 0 else (pts[i] - pts[i - 1]).normalized()
			var c := _v.size()
			for j in sides:
				var q := _v[o + i * (sides + 1) + j] - at * pts[i]
				_vert(at * pts[i] + q, at.basis * n, x, Vector2(0.62, 0.46) + Vector2(cos(TAU * j / sides), sin(TAU * j / sides)) * rad[i] / SPAN[END], Vector4(0, 0, 9, 9), col)
			_tag(sides, ends)
			for j in range(1, sides - 1):
				if i == 0: _tri(c, c + j + 1, c + j, lods)
				else: _tri(c, c + j, c + j + 1, lods)

## A flat face, corners counter-clockwise from outside. U runs from the first corner to the second.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col := PLAIN) -> void:
	var o := _v.size()
	var k := 1.0 / SPAN[layer]
	var x := (b - a).normalized()
	var n := (b - a).cross(d - a if (d - a).length_squared() > 1e-6 else c - a).normalized()
	var y := n.cross(x)
	var off := Vector2(r(), r())
	var mid := (a + b + c + d) * 0.25
	var half := Vector2(absf((b - a).dot(x)), absf((d - a).dot(y))) * 0.5
	for p: Vector3 in [a, b, c, d]:
		var q := Vector2((p - mid).dot(x), (p - mid).dot(y))
		_vert(at * p, at.basis * n, at.basis * x, off + Vector2(q.x, -q.y) * k, Vector4(q.x, q.y, half.x, half.y), col)
	_tag(4, layer)
	_four(o, o + 1, o + 2, o + 3, lods)

## A curved face through rows of points: along a row is U, from row to row is counter-clockwise from that. Rows may
## each have a tone.
func sheet(rows: Array[PackedVector3Array], tones: Array[Color] = [PLAIN], off := Vector2(-1, -1)) -> void:
	var o := _v.size()
	var w := rows[0].size()
	var k := 1.0 / SPAN[layer]
	if off.x < 0.0: off = Vector2(r(), r())
	for j in rows.size():
		var row := rows[j]
		var up := rows[maxi(j - 1, 0)]
		var down := rows[mini(j + 1, rows.size() - 1)]
		if j: off.y -= rows[j][w >> 1].distance_to(rows[j - 1][w >> 1]) * k
		var u := off.x
		for i in w:
			var x := row[mini(i + 1, w - 1)] - row[maxi(i - 1, 0)]
			if i: u += row[i].distance_to(row[i - 1]) * k
			_vert(at * row[i], (at.basis * x.cross(down[i] - up[i])).normalized(), (at.basis * x).normalized(), Vector2(u, off.y), Vector4(0, 0, 9, 9), tones[j % tones.size()])
	_tag(w * rows.size(), layer)
	for j in rows.size() - 1:
		for i in w - 1:
			var a := o + j * w + i
			_four(a, a + 1, a + w + 1, a + w, lods)

## Turns all that has been laid so far.
func turn(t: Transform3D) -> void:
	for i in _v.size():
		_v[i] = t * _v[i]
		_n[i] = t.basis * _n[i]
		var x := t.basis * Vector3(_t[i * 4], _t[i * 4 + 1], _t[i * 4 + 2])
		_t[i * 4] = x.x; _t[i * 4 + 1] = x.y; _t[i * 4 + 2] = x.z

func triangles(which := NEAR) -> int:
	return (_near if which == NEAR else _mid if which == MID else _far).size() / 3

func done(mat: Material = null) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_TANGENT] = _t
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _u
	a[Mesh.ARRAY_TEX_UV2] = _w
	var e := PackedByteArray()
	e.resize(_e.size() * 2)
	for i in _e.size(): e.encode_half(i * 2, _e[i])
	a[Mesh.ARRAY_CUSTOM0] = e
	a[Mesh.ARRAY_INDEX] = _near
	var less := {}
	if _mid and _mid.size() < _near.size(): less[0.018] = _mid
	if _far: less[0.13] = _far
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], less, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
	m.surface_set_material(0, mat if mat else surface())
	if Meshes.keep: m.set_meta("arrays", [a])
	return m

## The colours of a mesh in one of these materials as a ray finds them, textures and all.
static func seen(a: Array, mat: ShaderMaterial) -> PackedColorArray:
	var out := PackedColorArray()
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] else PackedColorArray()
	var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] else PackedVector2Array()
	var one: Variant = mat.get_shader_parameter("layer")
	var whole: int = one if one is int else -1
	for i in n:
		var by := AVERAGE[whole] if whole >= 0 else AVERAGE[int(w[i].x)] * 2.0 if i < w.size() else Color.WHITE
		out.append(by * c[i] if i < c.size() else by)
	return out

## The colour each layer has from afar, as tools/art/surfaces.py makes it.
const AVERAGE: Array[Color] = [Color(0.43, 0.33, 0.24), Color(0.55, 0.43, 0.30), Color(0.58, 0.46, 0.33), Color(0.66, 0.62, 0.55), Color(0.60, 0.57, 0.50), Color(0.59, 0.57, 0.50), Color(0.80, 0.75, 0.66), Color(0.57, 0.46, 0.28),
	Color(0.40, 0.44, 0.48), Color(0.40, 0.44, 0.48), Color(0.35, 0.35, 0.34), Color(0.38, 0.25, 0.17), Color(0.56, 0.54, 0.48), Color(0.62, 0.55, 0.44), Color(0.43, 0.29, 0.19), Color(0.39, 0.47, 0.47)]
