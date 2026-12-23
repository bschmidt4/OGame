class_name Sculpt
extends RefCounted
## Sculpts smooth shapes from blended distance fields and turns them into skinned meshes.
## Used only by tools/bake.gd; the game loads the finished meshes.

class P:  ## one lump of clay
	var ell := false
	var sub := false
	var k := 0.02
	var bone := -1
	var a: Vector3
	var ba: Vector3
	var l2 := 1.0
	var r1 := 0.0
	var r2 := 0.0
	var dir := Vector3.ZERO  # flattened along here...
	var amt := 1.0           # ...by this much
	var inv: Basis
	var ir: Vector3
	var ir2: Vector3
	var least := 0.0
	var half := Vector3.ZERO  ## of a rounded box

	func d(p: Vector3) -> float:
		if half != Vector3.ZERO:
			var b := (inv * (p - a)).abs() - half
			return b.max(Vector3.ZERO).length() + minf(maxf(b.x, maxf(b.y, b.z)), 0.0) - r1
		if ell:
			var q := inv * (p - a)
			var k0 := (q * ir).length()
			var k1 := (q * ir2).length()
			return k0 * (k0 - 1.0) / k1 if k1 > 0.001 else -least
		var v := p - a
		var h := clampf(v.dot(ba) * l2, 0.0, 1.0)
		v -= ba * h
		if amt != 1.0:
			v += dir * (v.dot(dir) * (amt - 1.0))
		return v.length() - r1 - (r2 - r1) * h

class Field:
	var base: Field             ## grown outwards from this shape...
	var grow := 0.0             ## ...by this much
	var grow_f: Callable        ## or by a function of position
	var prims: Array[P] = []
	var clip: Callable          ## keep only where this is negative
	var clip_k := 0.004
	var tags := []              ## for whoever builds the mesh

	func cone(bone: int, a: Vector3, b: Vector3, r1: float, r2: float, k := 0.02, sub := false, dir := Vector3.ZERO, amt := 1.0) -> P:
		var p := P.new()
		p.bone = bone; p.a = a; p.ba = b - a; p.l2 = 1.0 / maxf((b - a).length_squared(), 1e-9)
		p.r1 = r1; p.r2 = r2; p.k = k; p.sub = sub; p.dir = dir; p.amt = amt
		prims.append(p)
		return p

	func ell(bone: int, c: Vector3, r: Vector3, k := 0.02, sub := false, turn := Basis.IDENTITY) -> P:
		var p := P.new()
		p.ell = true
		p.bone = bone; p.a = c; p.k = k; p.sub = sub
		p.inv = turn.inverse()
		p.ir = Vector3.ONE / r
		p.ir2 = p.ir * p.ir
		p.least = minf(r.x, minf(r.y, r.z))
		prims.append(p)
		return p

	func box(bone: int, c: Vector3, size: Vector3, r: float, turn := Basis.IDENTITY) -> P:
		var p := P.new()
		p.bone = bone; p.a = c; p.k = 0.001; p.r1 = r
		p.half = size - Vector3.ONE * minf(r, minf(size.x, minf(size.y, size.z)) * 0.95)
		p.r1 = size.x - p.half.x
		p.inv = turn.inverse()
		prims.append(p)
		return p

	## The lumps that can matter within `r` of c, for this shape and the ones beneath it.
	func cull(c: Vector3, r: float) -> Array:
		var es := PackedFloat32Array()
		var low := 1e9
		for p in prims:
			var e := p.d(c)
			es.append(e)
			if not p.sub:
				low = minf(low, e)
		var keep: Array[P] = []
		for i in prims.size():
			if prims[i].sub:
				if es[i] < r * 2.0 + prims[i].k + 0.03: keep.append(prims[i])
			elif es[i] < low + r * 2.6 + prims[i].k + 0.03:
				keep.append(prims[i])
		return [keep, base.cull(c, r) if base else null]

	func at(p: Vector3, near: Array) -> float:
		var d := 1e3
		if base:
			d = base.at(p, near[1]) - (grow_f.call(p) if grow_f.is_valid() else grow)
		var list: Array[P] = near[0]
		for q in list:
			var e := q.d(p)
			var k := q.k
			if q.sub:
				e = -e
				var h := maxf(k - absf(d - e), 0.0) / k
				d = maxf(d, e) + h * h * k * 0.25
			else:
				var h := maxf(k - absf(d - e), 0.0) / k
				d = minf(d, e) - h * h * k * 0.25
		if clip.is_valid():
			var e: float = clip.call(p)
			var h := maxf(clip_k - absf(d - e), 0.0) / clip_k
			d = maxf(d, e) + h * h * clip_k * 0.25
		return d

const B := 4  # samples along a block

## Plain loop on purpose: threads would fight over the shared lumps. Bake in several processes instead.
static func each(f: Callable, n: int) -> void:
	for i in n: f.call(i)

## Surface nets, with every vertex then slid onto the true surface. Returns {v, n, i}.
static func mesh(f: Field, box: AABB, h: float) -> Dictionary:
	var dim := Vector3i((box.size / (h * B)).ceil())
	var o := box.position
	var r := h * B * 0.5 * sqrt(3.0)
	# which blocks touch the surface: look coarsely first
	var big := 4
	var bd := Vector3i((Vector3(dim) / big).ceil())
	var rb := r * big
	var hot := []
	var inside := {}
	var coarse := []
	for z in bd.z:
		for y in bd.y:
			for x in bd.x:
				coarse.append(Vector3i(x, y, z))
	var got := []
	got.resize(coarse.size())
	each(func(i: int) -> void:
		var q: Vector3i = coarse[i]
		var c := o + (Vector3(q) + Vector3.ONE * 0.5) * h * B * big
		var near := f.cull(c, rb)
		var d := f.at(c, near)
		var list := []
		var solid := []
		if absf(d) < rb * 1.35 + 0.012:
			for zz in big:
				for yy in big:
					for xx in big:
						var s := q * big + Vector3i(xx, yy, zz)
						var c1 := o + (Vector3(s) + Vector3.ONE * 0.5) * h * B
						var d1 := f.at(c1, near)
						if absf(d1) < r * 1.3 + 0.002:
							list.append(s)
						elif d1 < 0.0:
							solid.append(s)
		elif d < 0.0:
			for zz in big:
				for yy in big:
					for xx in big: solid.append(q * big + Vector3i(xx, yy, zz))
		got[i] = [list, solid], coarse.size())
	for g: Array in got:
		hot.append_array(g[0])
		for s: Vector3i in g[1]: inside[s] = true
	# sample them, one extra layer so each block closes its own cells
	const S := B + 1
	# (blocks share the samples on their common faces, or rounding would leave pinholes)
	var out := []
	var known := {}
	var queued := {}
	for s: Vector3i in hot: queued[s] = true
	var i := 0
	while i < hot.size():
		var s: Vector3i = hot[i]
		i += 1
		var c := o + (Vector3(s) + Vector3.ONE * 0.5) * h * B
		var near := f.cull(c, r * 1.3)
		var v := PackedFloat32Array()
		v.resize(S * S * S)
		var n := 0
		var p0 := o + Vector3(s) * h * B
		for z in S:
			for y in S:
				for x in S:
					if x % B == 0 or y % B == 0 or z % B == 0:
						var g := s * B + Vector3i(x, y, z)
						if not known.has(g): known[g] = f.at(p0 + Vector3(x, y, z) * h, near)
						v[n] = known[g]
					else:
						v[n] = f.at(p0 + Vector3(x, y, z) * h, near)
					n += 1
		# where the surface leaves through a face, the block beyond is needed too
		for ax in 3:
			for far in 2:
				var some := false
				var all := true
				for j in S * S:
					var q := Vector3i.ZERO
					q[ax] = far * B; q[(ax + 1) % 3] = j % S; q[(ax + 2) % 3] = j / S
					if v[(q.z * S + q.y) * S + q.x] < 0.0: some = true
					else: all = false
				if some and not all:
					var step := Vector3i.ZERO
					step[ax] = 1 if far else -1
					if not queued.has(s + step):
						queued[s + step] = true
						hot.append(s + step)
		var cells := []
		for z in B:
			for y in B:
				for x in B:
					var a := (z * S + y) * S + x
					var mask := 0
					for q in 8:
						if v[a + (q & 1) + ((q >> 1) & 1) * S + (q >> 2) * S * S] < 0.0: mask |= 1 << q
					if mask == 0 or mask == 255: continue
					var sum := Vector3.ZERO
					var m := 0
					for e: Array in EDGES:
						var i0: int = e[0]; var i1: int = e[1]
						if ((mask >> i0) & 1) == ((mask >> i1) & 1): continue
						var c0 := Vector3(i0 & 1, (i0 >> 1) & 1, i0 >> 2)
						var c1 := Vector3(i1 & 1, (i1 >> 1) & 1, i1 >> 2)
						var d0 := v[a + (i0 & 1) + ((i0 >> 1) & 1) * S + (i0 >> 2) * S * S]
						var d1 := v[a + (i1 & 1) + ((i1 >> 1) & 1) * S + (i1 >> 2) * S * S]
						sum += c0.lerp(c1, d0 / (d0 - d1))
						m += 1
					var p := p0 + (Vector3(x, y, z) + sum / m) * h
					var g := _grad(f, p, near, h * 0.5)
					p -= g.normalized() * clampf(f.at(p, near) / maxf(g.length(), 0.3), -h, h)
					g = _grad(f, p, near, h * 0.4)
					cells.append([s * B + Vector3i(x, y, z), p, g.normalized(), mask])
		out.append(cells)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var ids := {}
	for cells: Array in out:
		for c: Array in cells:
			ids[c[0]] = vs.size()
			vs.append(c[1]); ns.append(c[2])
	var ix := PackedInt32Array()
	for cells: Array in out:
		for c: Array in cells:
			var q: Vector3i = c[0]
			var m: int = c[3]
			var s0 := m & 1
			for ax in 3:
				var s1 := (m >> (1 << ax)) & 1
				if s0 == s1: continue
				var u := Vector3i.ZERO; var w := Vector3i.ZERO
				u[(ax + 1) % 3] = 1; w[(ax + 2) % 3] = 1
				var a: int = ids.get(q - u - w, -1); var b: int = ids.get(q - w, -1); var d: int = ids.get(q - u, -1)
				var e: int = ids[q]
				if a < 0 or b < 0 or d < 0: continue
				if s0: ix.append_array([a, e, b, a, d, e])
				else: ix.append_array([a, b, e, a, e, d])
	return {"v": vs, "n": ns, "i": ix}

const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]

static func _grad(f: Field, p: Vector3, near: Array, e: float) -> Vector3:
	var a := Vector3(1, -1, -1); var b := Vector3(-1, -1, 1); var c := Vector3(-1, 1, -1); var d := Vector3(1, 1, 1)
	return (a * f.at(p + a * e, near) + b * f.at(p + b * e, near) + c * f.at(p + c * e, near) + d * f.at(p + d * e, near)) / (4.0 * e)

## Drops triangles where the surface is flat, keeping them where it curves.
static func thin(m: Dictionary, tris: int) -> Dictionary:
	if m.i.size() / 3 <= tris:
		return m
	var st := SurfaceTool.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = m.v; arr[Mesh.ARRAY_NORMAL] = m.n; arr[Mesh.ARRAY_INDEX] = m.i
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(am, 0)
	var ix := st.generate_lod(0.02, tris * 3)
	var vs := PackedVector3Array(); var ns := PackedVector3Array(); var out := PackedInt32Array()
	var a2 := st.commit_to_arrays()
	var v0: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
	var n0: PackedVector3Array = a2[Mesh.ARRAY_NORMAL]
	var ids := {}
	for i in ix:
		if not ids.has(i):
			ids[i] = vs.size()
			vs.append(v0[i]); ns.append(n0[i])
		out.append(ids[i])
	return {"v": vs, "n": ns, "i": out}

## Bone weights: each lump of the body pulls on the skin near it.
static func weights(body: Field, p: Vector3, soft := 0.016) -> Array:
	var w := {}
	for q in body.prims:
		if q.sub or q.bone < 0: continue
		var e := maxf(q.d(p), -0.01)
		if e > 0.14: continue
		var k := exp(-e / soft)
		if q.bone >= Rig.L and q.bone < Rig.HAIR1:  # left thigh never drags the right one
			var side := 1.0 if q.bone < Rig.R else -1.0
			k *= smoothstep(-0.022, 0.022, p.x * side)
		w[q.bone] = maxf(w.get(q.bone, 0.0), k)
	if w.is_empty():
		var best := 1e9
		for q in body.prims:
			if not q.sub and q.bone >= 0 and q.d(p) < best:
				best = q.d(p)
				w = {q.bone: 1.0}
	var ks := w.keys()
	ks.sort_custom(func(a: int, b: int) -> bool: return w[a] > w[b])
	ks = ks.slice(0, 4)
	var sum := 0.0
	for b: int in ks: sum += w[b]
	var bones := [0, 0, 0, 0]
	var vals := [0.0, 0.0, 0.0, 0.0]
	for i in ks.size():
		bones[i] = ks[i]
		vals[i] = w[ks[i]] / sum
	return [bones, vals]

## How open the surface is to the sky: 0 in a crease, 1 on a brow.
static func openness(f: Field, p: Vector3, n: Vector3) -> float:
	var near := f.cull(p, 0.10)
	var o := 0.0
	var k := 1.0
	for t: float in [0.008, 0.02, 0.045, 0.09]:
		o += maxf(t - f.at(p + n * t, near), 0.0) / t * k
		k *= 0.75
	return clampf(1.0 - o * 0.42, 0.0, 1.0)
