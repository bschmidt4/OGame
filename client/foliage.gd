class_name Foliage
## Trees, rocks and undergrowth, all drawn and modelled in code. Leaves are small cards with
## a painted cluster on each; the clusters are rasterised once at startup.

static var _tex := {}
static var _mats := {}
static var _cache := {}
static var _noise := {}

const VARIANTS := {"oak": 3, "maple": 2, "pine": 3, "rock": 2, "boulder": 3, "dome": 2, "palm": 2, "snag": 2, "cypress": 3, "cherry": 3, "bamboo": 3}
const FAR := ["oak", "maple", "pine", "boulder", "dome", "cactus", "palm", "snag", "glowcap", "cypress", "cherry", "bamboo"]  ## still drawn in the distance

static func variant(kind: String, rot: float) -> String:
	return "%s#%d" % [kind, int(rot * 1000.0) % int(VARIANTS.get(kind, 1))]

const _FOUR := [Rect2(0, 0, 0.5, 0.5), Rect2(0.5, 0, 0.5, 0.5), Rect2(0, 0.5, 0.5, 0.5), Rect2(0.5, 0.5, 0.5, 0.5)]
## Pictures of whole twigs, painted by tools/leaves.gd: where each lies in its picture, and how many metres
## the picture's full width stands for, so that every leaf comes out the size it really is.
const TWIGS := {
	"oak": {"wide": 1.10, "cells": _FOUR}, "maple": {"wide": 1.10, "cells": _FOUR}, "small": {"wide": 0.92, "cells": _FOUR}, "ivy": {"wide": 1.10, "cells": _FOUR},
	"pine": {"wide": 1.50, "cells": _FOUR}, "cypress": {"wide": 1.10, "cells": _FOUR}, "cherry": {"wide": 1.10, "cells": _FOUR}, "cane": {"wide": 1.25, "cells": _FOUR},
	"puff": {"wide": 1.0, "cells": [Rect2(0, 0, 1, 1)]},  # tools/adopt.gd
	"palm": {"wide": 3.40, "cells": [Rect2(0, 0, 0.5, 1), Rect2(0.5, 0, 0.5, 1)]}}

const TREES := {"oak": "puff", "maple": "maple", "pine": "pine", "cypress": "cypress", "cherry": "cherry", "bamboo": "cane", "palm": "palm", "shrub": "small", "berry": "small", "snag": ""}  ## grown by tools/trees.gd, and whose twigs each bears
const GROWN := "res://client/trees/"
## How far off a tree changes to its next, lighter mesh. No one sees it happen: well before, the shader has
## shrunk away every twig the next mesh lacks and let the others grow, by `shown` (as in leaf.gdshader).
const STEPS := [48.0, 110.0, 240.0, 480.0]
const LATE := 5.0   ## metres that a tree may be late in changing

## What part of its twigs a tree this far off still shows.
static func shown(d: float) -> float: return clampf(26.0 / maxf(d, 1.0), 0.12, 1.0)

# ---------------------------------------------------------------- textures

static func noise_tex(name: String) -> NoiseTexture2D:
	if not _noise.has(name):
		var n := FastNoiseLite.new()  # chipped facets with cracks between them
		n.seed = 11
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n.cellular_jitter = 1.0
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 4
		n.fractal_gain = 0.52
		n.frequency = 0.014
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 34.0
		n.domain_warp_frequency = 0.012
		n.domain_warp_fractal_octaves = 3
		if name == "swell_n":  # rounded waves for water
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.domain_warp_enabled = false
			n.fractal_octaves = 3
		var t := NoiseTexture2D.new()
		t.width = 512
		t.height = 512
		t.seamless = true
		t.generate_mipmaps = true
		t.as_normal_map = name.ends_with("_n")
		t.bump_strength = 9.0
		t.noise = n
		_noise[name] = t
	return _noise[name]

const SIZE := 256

## Stamps one leaf into an RGBA buffer: from p, pointing along a, tapering at both ends.
static func _leaf(buf: PackedByteArray, p: Vector2, a: float, length: float, width: float, shade: float, col := Color.WHITE) -> void:
	var d := Vector2.from_angle(a)
	var s := Vector2(-d.y, d.x)
	var q := p + d * length
	var x0 := maxi(0, int(minf(p.x, q.x) - width)); var x1 := mini(SIZE - 1, int(maxf(p.x, q.x) + width))
	var y0 := maxi(0, int(minf(p.y, q.y) - width)); var y1 := mini(SIZE - 1, int(maxf(p.y, q.y) + width))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var r := Vector2(x, y) - p
			var u := r.dot(d) / length
			if u <= 0.0 or u >= 1.0:
				continue
			var v := r.dot(s) / width
			var w := sin(PI * pow(u, 0.7))
			if absf(v) > w:
				continue
			var k := shade * (1.06 if v > 0.0 else 0.90) * (0.86 if absf(v) < 0.09 else 1.0) * (0.82 + 0.24 * u)
			var o := (y * SIZE + x) * 4
			buf[o] = clampi(int(k * col.r * 255.0), 0, 255)
			buf[o + 1] = clampi(int(k * col.g * 255.0), 0, 255)
			buf[o + 2] = clampi(int(k * col.b * 255.0), 0, 255)
			buf[o + 3] = 255

static func leaf_tex(name: String) -> ImageTexture:
	if _tex.has(name):
		return _tex[name]
	if TWIGS.has(name):
		_tex[name] = load("res://client/textures/leaf_%s.res" % name)
		return _tex[name]
	var buf := PackedByteArray()
	buf.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		buf[i * 4] = 170; buf[i * 4 + 1] = 170; buf[i * 4 + 2] = 170
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var c := Vector2(SIZE, SIZE) * 0.5
	match name:
		"fern":
			for i in 22:
				var u := i / 22.0
				for s: float in [-1.0, 1.0]:
					# each leaflet is cut again into lobes, longest a third of the way up the frond
					var a := s * lerpf(1.30, 0.95, u)
					var long := lerpf(122, 12, u * u) * smoothstep(-0.25, 0.25, u)
					var foot := Vector2(10 + u * 232, 128)
					_leaf(buf, foot, a, long, 2.6, 0.66 + 0.2 * u)
					for k in int(long / 5.0):
						var e := k * 5.0 / long
						for z: float in [-1.0, 1.0]:
							_leaf(buf, foot + Vector2.from_angle(a) * (k * 5.0 + 2.0), a + z * 1.0, lerpf(8.5, 3.5, e), 2.5, (0.74 + 0.26 * u) * (1.0 + 0.12 * e))
			_leaf(buf, Vector2(0, 128), 0, 252, 4, 0.7)
		"clover":
			for i in 26:
				var p := c + Vector2.from_angle(i * 2.4) * sqrt(i / 26.0) * 100.0
				var t := rng.randf() * TAU
				var sh := rng.randf_range(0.7, 1.0)
				for k in 3:
					_leaf(buf, p, t + TAU * k / 3.0 - 0.28, 23, 7.5, sh)
					_leaf(buf, p, t + TAU * k / 3.0 + 0.28, 23, 7.5, sh)
		"bloom":  # a loose spray of small five-petalled flowers
			for i in 6:
				var p := c + Vector2.from_angle(i * 2.4 + 0.5) * (20.0 + 72.0 * sqrt(i / 6.0))
				var t := rng.randf() * TAU
				for k in 5:
					_leaf(buf, p, t + TAU * k / 5.0, 27, 11, rng.randf_range(0.88, 1.0))
				for k in 5:
					_leaf(buf, p - Vector2.from_angle(k * 1.26) * 5, k * 1.26, 10, 5, 1.0, Color(1.0, 0.86, 0.35))
		"fallen":
			for i in 11:
				_leaf(buf, c + Vector2.from_angle(i * 2.4) * sqrt(i / 11.0) * 104.0, rng.randf() * TAU, rng.randf_range(20, 32), 8, rng.randf_range(0.6, 1.0))
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	_tex[name] = ImageTexture.create_from_image(img)
	return _tex[name]

static func leaves(tex: String, sway := 0.0, through := 0.9) -> ShaderMaterial:
	var k := "%s/%.2f" % [tex, sway]
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/leaf.gdshader")
		m.set_shader_parameter("tex", leaf_tex(tex))
		if TWIGS.has(tex): m.set_shader_parameter("tilt", load("res://client/textures/leaf_%s_n.res" % tex))
		else: m.set_shader_parameter("wash", 0.28)
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("through", through)
		_mats[k] = m
	return _mats[k]

static func glow_leaves(tex: String) -> ShaderMaterial:
	var k := tex + "/glow"
	if not _mats.has(k):
		_mats[k] = leaves(tex, 0.0, 0.5).duplicate()
		_mats[k].set_shader_parameter("glow", 0.55)
	return _mats[k]

static func lava() -> ShaderMaterial:
	if not _mats.has("lava"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/lava.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		_mats["lava"] = m
	return _mats["lava"]

static func ground(bareness := 0.0) -> ShaderMaterial:
	var k := "ground/%.1f" % bareness
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/ground.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		m.set_shader_parameter("rock_tex", preload("res://client/textures/rock.res"))
		m.set_shader_parameter("bareness", bareness)
		_mats[k] = m
	return _mats[k]

## Premade rocks (tools/adopt.gd): their painted edges, in the colours of the land's own rock.
static func painted() -> ShaderMaterial:
	if not _mats.has("painted"):
		var m: ShaderMaterial = ground(1.0).duplicate()
		m.set_shader_parameter("painted", 1.0)
		m.set_shader_parameter("edges", load("res://client/rocks/paint.res"))
		_mats["painted"] = m
	return _mats["painted"]

static func _lay(st: SurfaceTool, v: int, at: Transform3D) -> void:
	st.append_from(load("res://client/rocks/stone%d.res" % (v % 3)), 0, at)

## Bark, moving with the leaves it bears. moss: how readily it grows there; rough: how deep the cracks are.
static func bark(kind: String, sway: float) -> ShaderMaterial:
	var k := "bark/" + kind
	if not _mats.has(k):
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/bark.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		m.set_shader_parameter("bark", preload("res://client/textures/bark_ringed.res") if kind in ["cherry", "bamboo", "palm"] else preload("res://client/textures/bark.res"))
		m.set_shader_parameter("rough", {"cherry": 0.7, "bamboo": 0.15, "palm": 0.5, "maple": 0.8}.get(kind, 1.0))
		m.set_shader_parameter("moss", {"oak": 0.8, "maple": 0.6, "cypress": 0.8, "pine": 0.35, "cherry": 0.4}.get(kind, 0.0))
		m.set_shader_parameter("sway", sway)
		_mats[k] = m
	return _mats[k]

# ---------------------------------------------------------------- shapes

## A smooth tube through pts.
static func tube(st: SurfaceTool, pts: Array, radii: Array, col: Color, sides: int) -> void:
	var rings := []
	for i in pts.size():
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var x := d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		var z := x.cross(d)
		var ring := []
		for s in sides + 1:
			var a := TAU * s / sides
			var n := x * cos(a) + z * sin(a)
			ring.append([pts[i] + n * radii[i], n])
		rings.append(ring)
	for i in pts.size() - 1:
		var c0 := col * lerpf(0.72, 1.05, float(i) / pts.size())
		var c1 := col * lerpf(0.72, 1.05, float(i + 1) / pts.size())
		for s in sides:
			var q := [[rings[i][s], c0], [rings[i + 1][s], c1], [rings[i + 1][s + 1], c1], [rings[i][s + 1], c0]]
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(q[k][1], 1.0)); st.set_normal(q[k][0][1]); st.add_vertex(q[k][0][0])

## One textured card. n is the shading normal.
static func card(st: SurfaceTool, c: Vector3, x: Vector3, y: Vector3, n: Vector3, col: Color, ao := 1.0) -> void:
	var p := [c - x - y, c + x - y, c + x + y, c - x + y]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(col, ao)); st.set_normal(n); st.set_uv(uv[k]); st.add_vertex(p[k])

## A painted twig, its foot at p, growing along y with x to its right (both 1 long for its true size).
static func twig(st: SurfaceTool, tex: String, cell: int, p: Vector3, x: Vector3, y: Vector3, n: Vector3, col: Color, ao: float) -> void:
	var r: Rect2 = TWIGS[tex].cells[cell]
	var w: float = TWIGS[tex].wide * r.size.x * 0.5
	for k: int in [0, 1, 2, 0, 2, 3]:
		var u := Vector2(1.0 if k in [1, 2] else 0.0, 1.0 if k < 2 else 0.0)
		st.set_color(Color(col, ao)); st.set_normal(n); st.set_uv(r.position + r.size * u)
		st.add_vertex(p + x * w * (u.x * 2.0 - 1.0) + y * w * 2.0 * (1.0 - u.y))

static func _dir(i: int, n: int) -> Vector3:
	var y := 1.0 - 2.0 * (i + 0.5) / n
	var r := sqrt(1.0 - y * y)
	return Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r)

## Weathered stone: a sphere cut by random planes, then roughened.
static func stone(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: Vector3, detail: int, col := Color.WHITE, worn := 0.0) -> void:
	var ico := Meshes.ico(detail)
	var cuts := []
	for i in 9:
		cuts.append([_dir(i, 9).rotated(Vector3.UP, rng.randf() * TAU), lerpf(rng.randf_range(0.62, 0.86), 0.97, worn)])
	var ph := rng.randf() * 10.0
	var vs := PackedVector3Array()
	for v: Vector3 in ico[0]:
		for k: Array in cuts:
			var e: float = v.dot(k[0]) - k[1]
			if e > 0.0:
				v -= k[0] * e
		v *= 1.0 + 0.045 * (sin(v.x * 9.0 + ph) + sin(v.y * 8.0 + ph * 2.0) + sin(v.z * 10.0 + ph * 3.0))
		vs.append(c + v * r)
	var nm := PackedVector3Array()
	nm.resize(vs.size())
	var idx: PackedInt32Array = ico[1]
	for t in range(0, idx.size(), 3):
		var fn := (vs[idx[t + 2]] - vs[idx[t]]).cross(vs[idx[t + 1]] - vs[idx[t]])
		for j in 3: nm[idx[t + j]] += fn
	for i in idx:
		st.set_color(col); st.set_normal(nm[i].normalized()); st.add_vertex(vs[i])

# ---------------------------------------------------------------- models

static func _join(parts: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for p: Array in parts:  # [SurfaceTool, material]
		p[0].index()
		if Meshes.keep: m.set_meta("arrays", m.get_meta("arrays", []) + [p[0].commit_to_arrays()])
		p[0].commit(m)
		m.surface_set_material(m.get_surface_count() - 1, p[1])
	return m

const SWAY := {"oak": 0.05, "maple": 0.05, "pine": 0.03, "cypress": 0.03, "cherry": 0.05, "bamboo": 0.08, "palm": 0.05, "shrub": 0.01, "berry": 0.01}

## A tree tools/trees.gd has grown, with a mesh for every step away from it.
static func _grown(kind: String, v: int) -> Array:
	var near: ArrayMesh = load("%s%s%d.res" % [GROWN, kind, v])
	var out: Array = [near] + near.get_meta("lods")
	var sway: float = SWAY.get(kind, 0.0)
	var green: ShaderMaterial = leaves(TREES[kind] if TREES[kind] else "oak", sway, {"cherry": 1.3, "pine": 0.5, "palm": 0.7}.get(kind, 0.9))
	for m: ArrayMesh in out:
		for s in m.get_surface_count():
			m.surface_set_material(s, green if m.surface_get_format(s) & Mesh.ARRAY_FORMAT_CUSTOM0 else bark(kind, sway))
	return out

## The shape of a tree for rays to meet: its second mesh, with the twigs as large as the shader lets them grow.
static func traced(name: String) -> Array:
	var m := model(name, 1)
	var out := []
	var grow := pow(shown(STEPS[0] - LATE), -0.46) - 1.0
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		if a[Mesh.ARRAY_CUSTOM0]:
			var off: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for k in v.size(): v[k] += Vector3(off.decode_half(k * 8), off.decode_half(k * 8 + 2), off.decode_half(k * 8 + 4)) * grow
			a[Mesh.ARRAY_VERTEX] = v
		out.append(a)
	return out

## name is kind#variant. level: 0 close up, and one more for each of STEPS it is beyond.
static func model(name: String, level := 0) -> ArrayMesh:
	var kind := name.get_slice("#", 0)
	var v := int(name.get_slice("#", 1))
	var far := level > 2
	var key := name + ("/%d" % level if TREES.has(kind) else "/far" if far else "")
	if _cache.has(key):
		return _cache[key]
	if TREES.has(kind):
		var all := _grown(kind, v)
		for i in all.size(): _cache["%s/%d" % [name, i]] = all[i]
		return all[level]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var wood := Meshes.begin()
	var leaf := Meshes.begin()
	var out: ArrayMesh
	match kind:
		"glowcap":  # a mushroom the size of a tree, lit from within
			for m: Array in [[Vector3.ZERO, 1.0], [Vector3(1.1, 0, 0.5), 0.55], [Vector3(-0.7, 0, 0.9), 0.4]]:
				var k: float = m[1]
				tube(wood, [m[0] + Vector3(0, -0.4, 0), m[0] + Vector3(0.1, 1.5, 0) * k, m[0] + Vector3(0, 3.6, 0) * k], [0.34 * k, 0.2 * k, 0.16 * k], Color(0.62, 0.80, 0.78), 7)
				for i in 10 if not far else 6:
					var n := 10 if not far else 6
					var a := TAU * i / n
					var a2 := TAU * (i + 1) / n
					var c: Vector3 = m[0] + Vector3(0, 3.5, 0) * k
					var rim := [c + Vector3(cos(a) * 1.7, -0.35, sin(a) * 1.7) * k, c + Vector3(cos(a2) * 1.7, -0.35, sin(a2) * 1.7) * k]
					var mid := [c + Vector3(cos(a) * 1.15, 0.45, sin(a) * 1.15) * k, c + Vector3(cos(a2) * 1.15, 0.45, sin(a2) * 1.15) * k]
					var tip := c + Vector3(0, 0.8, 0) * k
					for t: Array in [[mid[0], tip, mid[1]], [rim[0], mid[0], mid[1]], [rim[0], mid[1], rim[1]], [rim[1], c, rim[0]]]:
						for p: Vector3 in [t[0], t[2], t[1]]:
							leaf.set_color(Color(0.10, 0.62, 0.78) if t[1] != c else Color(0.45, 1.0, 0.95)); leaf.set_uv(Vector2(-1, 0)); leaf.set_normal((p - c + Vector3(0, 0.5, 0)).normalized()); leaf.add_vertex(p)
			out = _join([[wood, Meshes.plain()], [leaf, glow_leaves("clover")]])
		"rock", "ore", "boulder", "dome":
			if kind == "dome":  # wind-smoothed sandstone
				stone(wood, rng, Vector3(0, 0.5, 0), Vector3(3.6, 2.1, 2.6), 1 if far else 3, Color.WHITE, 0.72)
				stone(wood, rng, Vector3(-2.6, 0.1, 1.5), Vector3(2.2, 1.3, 1.7), 1 if far else 3, Color.WHITE, 0.72)
				if v == 1:
					stone(wood, rng, Vector3(2.7, 0.0, -1.2), Vector3(1.4, 0.9, 1.2), 1 if far else 2, Color.WHITE, 0.72)
			elif kind == "boulder":
				_lay(wood, v, Transform3D(Basis.from_scale(Vector3(1.65, 1.6, 1.65)), Vector3(0, -0.4, 0)))
				_lay(wood, v + 1, Transform3D(Basis(Vector3.UP, 2.0).scaled(Vector3(0.75, 0.7, 0.75)), Vector3(2.3, -0.2, 1.3)))
			else:
				_lay(wood, v, Transform3D(Basis.from_scale(Vector3(0.72, 0.66, 0.72)), Vector3(0, -0.15, 0)))
				_lay(wood, v + 1, Transform3D(Basis(Vector3.UP, 1.3).scaled(Vector3(0.32, 0.32, 0.32)), Vector3(1.2, -0.12, 0.6)))
			var parts := [[wood, ground(1.0) if kind == "dome" else painted()]]
			if kind == "ore":
				for i in 9:
					var a := i * 2.4
					var p := Vector3(cos(a) * 0.95, 0.4 + 0.5 * sin(i * 1.9), sin(a) * 0.82)
					Meshes.rod(leaf, p * 0.8, p * 1.18 + Vector3(0, 0.12, 0), 0.13, 0.02, Color(1.0, 0.55, 0.24), 5)
				parts.append([leaf, Meshes.toon("vein", {"rim": 0.9, "glow": 0.18})])
			out = _join(parts)
		_:
			out = Meshes.node_mesh(kind)
	_cache[key] = out
	return out

## Eight blades of grass, each one a strip of so many pieces ending in a point. client/shaders/sward.gdshader
## shapes and places them: the corners only say how far across (u) and up (v) they are, and of which blade (u2).
static func blades(pieces: int) -> ArrayMesh:
	var key := "blades%d" % pieces
	if _cache.has(key): return _cache[key]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in 8:
		var o := v.size()
		for i in pieces * 2 + 1:
			var end := i == pieces * 2
			uv.append(Vector2(0.0 if end else i % 2 * 2.0 - 1.0, 1.0 if end else i / 2 / float(pieces)))
			which.append(Vector2(b, 0))
			v.append(Vector3(uv[-1].x * 0.01, uv[-1].y, 0))
			if i > 1: idx.append_array([o + i - 2, o + i - 1, o + i] if i % 2 == 0 else [o + i - 1, o + i - 2, o + i])
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = which; arr[Mesh.ARRAY_INDEX] = idx
	_cache[key] = ArrayMesh.new()
	_cache[key].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _cache[key]

## Undergrowth scattered with the grass.
static func clutter(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	var st := Meshes.begin()
	var up := Vector3.UP
	var mat: ShaderMaterial
	match kind:
		"reed":  # tall blades and a few brown heads, standing in the shallows
			for b in 9:
				var a := b * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var o := Vector3(cos(b * 1.7), 0, sin(b * 1.7)) * 0.05 * b
				var stalk := b % 3 == 0
				var h: float = 1.55 + 0.1 * (b % 2) if stalk else [0.9, 1.25, 1.05][b % 3] + 0.03 * b
				var lean := Vector3(-side.z, 0, side.x) * h * (0.06 if stalk else 0.26)
				var w := 0.012 if stalk else 0.024
				var pts := [o - side * w, o + side * w, o - side * w * 0.9 + lean * 0.4 + up * h * 0.6, o + side * w * 0.9 + lean * 0.4 + up * h * 0.6, o + lean + up * h]
				for i in [0, 1, 2, 1, 3, 2, 2, 3, 4]:
					st.set_color(Color.WHITE); st.set_uv(Vector2([-1.0, 1.0, -1.0, 1.0, 0.0][i], pts[i].y / 1.7)); st.set_normal(side); st.add_vertex(pts[i])
				if stalk:
					# a velvet head, turned like a spindle, and the dry spike of last summer's flower above it
					var head := [[-0.120, 0.004], [-0.108, 0.016], [-0.05, 0.0195], [0.05, 0.0190], [0.098, 0.015], [0.112, 0.004], [0.225, 0.0015]]
					var c := o + lean * 0.86 + up * h * 0.84
					for k in head.size() - 1:
						for f in 7:
							for q: Array in [[k, f], [k + 1, f], [k + 1, f + 1], [k, f], [k + 1, f + 1], [k, f + 1]]:
								var fa: float = q[1] * TAU / 7.0
								var out := Vector3(cos(fa), 0, sin(fa))
								var p: Vector3 = c + out * head[q[0]][1] + (up + lean * 0.5) * head[q[0]][0]
								st.set_color(Color(1.02, 0.80, 0.80) if k == 5 else Color(0.66, 0.40, 0.42) * (0.86 + 0.14 * (f % 2)))
								st.set_uv(Vector2(0.0, p.y / 1.7)); st.set_normal(up.cross(out)); st.add_vertex(p)
			mat = ShaderMaterial.new()
			mat.shader = preload("res://client/shaders/grass.gdshader")
			mat.set_shader_parameter("paint", Meshes.paint())
		"lily":  # round pads with a notch, now and then a flower
			for i in 4:
				var a := i * 2.2
				var c := Vector3(cos(a), 0, sin(a)) * 0.36 * i * 0.6
				var r := 0.30 - 0.04 * i
				for k in 11:
					var a0 := a + 0.25 + k * (TAU - 0.5) / 11.0
					var a1 := a + 0.25 + (k + 1) * (TAU - 0.5) / 11.0
					for p: Vector3 in [Vector3.ZERO, Vector3(cos(a0), 0.05, sin(a0)), Vector3(cos(a1), 0.05, sin(a1))]:
						st.set_color(Color(0.30, 0.52, 0.20) * (0.80 + 0.35 * p.length())); st.set_normal((up + p * 0.25).normalized()); st.add_vertex(c + p * r)
			for ring in 2:
				for k in 6:
					var a := k * TAU / 6 + ring * 0.5
					var d := Vector3(cos(a), 0, sin(a))
					var s := Vector3(-d.z, 0, d.x) * 0.045
					var tip := d * (0.15 - ring * 0.05) + up * (0.07 + ring * 0.07)
					for p: Vector3 in [d * 0.02 - s, d * 0.02 + s, tip]:
						st.set_color(Color(1.0, 0.82, 0.88).lerp(Color(0.95, 0.55, 0.70), 0.0 if p != tip else 0.8)); st.set_normal((up + d * 0.5).normalized()); st.add_vertex(p + up * 0.03)
			mat = Meshes.toon("lily", {"rim": 0.0, "paint_amount": 0.0})
		"fallen":
			for i in 2:
				var x := Vector3(cos(i * 1.2), 0.12 * (i * 2 - 1), sin(i * 1.2))
				card(st, Vector3(i * 0.2, 0.05, 0.1), x * 0.42, x.cross(up).normalized() * 0.42, up, Color.WHITE)
			mat = leaves(kind, 0.0, 0.4)
		"bloom", "gleam":  # thin stems, each with an open flower of five petals nodding its own way
			for i in 7:
				var a := i * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var o := side * 0.055 * sqrt(i) * 1.6
				var top := o + side * 0.05 + up * (0.40 + 0.055 * (i * 3 % 5))
				var x := side.rotated(up, PI / 2)
				for q: Array in [[o, -1.0], [o, 1.0], [top, 0.0]]:
					st.set_color(Color(0.62, 0.86, 0.22)); st.set_uv(Vector2(q[1], q[0].y / 0.6)); st.set_normal(x); st.add_vertex(q[0] + x * q[1] * 0.004)
				var face := (up + side * (0.35 + 0.12 * (i % 3))).normalized()
				var u := face.cross(x).normalized()
				var r := 0.030 + 0.005 * (i % 3)
				for k in 5:
					var d := x * cos(k * TAU / 5 + i) + u * sin(k * TAU / 5 + i)
					var e := face.cross(d) * r * 0.42
					var pts := [top + face * 0.004, top + d * r * 0.62 - e + face * 0.006, top + d * r * 0.62 + e + face * 0.006, top + d * r - face * 0.004]
					for j in [0, 1, 2, 1, 3, 2]:
						st.set_color(Color(0.80, 0.74, 0.86) if j == 0 else Color.WHITE); st.set_uv(Vector2(0, 0.9)); st.set_normal(x if kind == "bloom" else face); st.add_vertex(pts[j])
				for k in 3:
					var d := x * cos(k * TAU / 3) + u * sin(k * TAU / 3)
					st.set_color(Color(1.6, 1.2, 0.35)); st.set_uv(Vector2(0, 0.9)); st.set_normal(x if kind == "bloom" else face); st.add_vertex(top + face * 0.010 + d * r * 0.2)
			mat = Meshes.toon("gleam", {"glow": 0.9, "rim": 0.0})
			if kind == "bloom":
				mat = ShaderMaterial.new()
				mat.shader = preload("res://client/shaders/grass.gdshader")
				mat.set_shader_parameter("paint", Meshes.paint())
		"plume":  # grass gone to seed: a bare stalk, and spikelets hanging loosely off its upper third
			for i in 5:
				var a := i * 2.4
				var side := Vector3(cos(a), 0, sin(a))
				var lean := side * (0.10 + 0.05 * (i % 3))
				var o := side * 0.06 * i * 0.7
				var h := 0.74 + 0.07 * (i * 2 % 5)
				var x := side.rotated(up, PI / 2)
				var on := func(t: float) -> Vector3: return o + lean * t * t + up * h * t
				for q: Array in [[0.0, -1.0], [0.0, 1.0], [0.6, -0.8], [0.0, 1.0], [0.6, 0.8], [0.6, -0.8], [0.6, -0.8], [0.6, 0.8], [1.0, 0.0]]:
					var at: Vector3 = on.call(q[0])
					st.set_color(Color(0.86, 0.92, 0.70)); st.set_uv(Vector2(q[1], at.y / 1.0)); st.set_normal(x); st.add_vertex(at + x * q[1] * 0.003)
				for k in 12:
					var t := 0.64 + k * 0.031
					var d := side.rotated(up, k * 2.4)
					var at: Vector3 = on.call(t) + d * 0.030 * (1.15 - (k / 12.0)) + up * 0.012
					var y := (up + d * 0.7).normalized() * 0.026
					for v: Vector3 in [at - y + d * 0.004, at + d.rotated(up, PI / 2) * 0.0075, at + y]:
						st.set_color(Color(1.25, 1.06, 0.95)); st.set_uv(Vector2(0, 0.9)); st.set_normal(d.rotated(up, PI / 2)); st.add_vertex(v)
			mat = ShaderMaterial.new()
			mat.shader = preload("res://client/shaders/grass.gdshader")
			mat.set_shader_parameter("paint", Meshes.paint())
		"fern":
			for i in 13:  # fronds arching out of one crown, the young ones upright within; each folded along its rib
				var a := i * 2.4
				var young := i / 12.0
				var d := Vector3(cos(a), 0, sin(a))
				var across := Vector3(-d.z, 0, d.x)
				var l := lerpf(0.98, 0.50, young) * (0.92 + 0.08 * (i % 3))
				var high := lerpf(0.42, 0.62, young)
				var at := func(t: float) -> Vector3: return d * l * (t - 0.12 * t * t * young) + up * high * (sin(t * 2.25) * 1.05 - 0.42 * t * t * (1.0 - young))
				for k in 6:
					for s: float in [-1.0, 1.0]:
						for j: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
							var t := (k + j.x) / 6.0
							var rib: Vector3 = at.call(t)
							var lift: Vector3 = across.cross((at.call(t + 0.02) as Vector3) - rib).normalized()
							if lift.y < 0.0: lift = -lift
							var wing := (across * s - lift * 0.42).normalized()  # the leaflets droop to either side
							st.set_color(Color(1, 1, 1, (0.35 + 0.65 * t) * (1.0 - 0.25 * (1 - j.y)))); st.set_uv(Vector2(t, 0.5 + s * 0.5 * j.y))
							st.set_normal((lift + across * s * 0.45 + up * 0.3).normalized()); st.add_vertex(rib + wing * 0.19 * l * j.y)
			mat = leaves(kind, 0.0, 0.7)
	_cache[kind] = Meshes.finish(st, mat)
	return _cache[kind]
