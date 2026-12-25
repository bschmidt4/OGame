class_name TerrainJob
## Runs on worker threads: turns a square of the world into mesh arrays and placements.

const N := 65  # vertices per side at every level of detail

static func tile(w: WorldGen, x0: float, z0: float, size: int) -> Dictionary:
	var step := size / float(N - 1)
	var wet := []
	var g := w.height_grid(x0 - step, z0 - step, step, N + 2, wet)
	var cl := _climate_grid(w, x0, z0, size)
	var dirt := _dirt(w, x0, z0, step, N) if size <= 256 else PackedFloat32Array()
	var rime := _lair(w, x0, z0, size)
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var col := PackedColorArray()
	var lawns := PackedVector2Array()  # how thickly grass grows, so the ground can pass for it where blades end
	var total := N * N + 4 * N
	v.resize(total); nm.resize(total); col.resize(total); lawns.resize(total)
	var low := 1e9
	for j in N:
		for i in N:
			var k := (j + 1) * (N + 2) + i + 1
			var h := g[k]
			low = minf(low, h)
			var n := Vector3(g[k - 1] - g[k + 1], 2.0 * step, g[k - N - 2] - g[k + N + 2]).normalized()
			var o := j * N + i
			v[o] = Vector3(i * step, h, j * step)
			nm[o] = n
			var ck := _lerp_grid(cl, i / float(N - 1), j / float(N - 1))
			var worn := dirt[o] if dirt else 0.0
			col[o] = WorldGen.ground_color(ck, h, maxf(worn, WorldGen.scree(n.y, worn)))
			if wet and wet[0][k] < 3.0:  # shingle along the banks, darker where it is wet
				var e: float = wet[0][k] + sin(x0 + i * step * 0.9) * sin(z0 + j * step * 0.7) * 0.8
				col[o] = col[o].lerp(Color(0.66, 0.60, 0.48).lerp(Color(0.40, 0.38, 0.32), smoothstep(0.4, -1.5, e)), smoothstep(2.0, 0.3, e) * 0.9)
			if rime:
				var f := _rime(rime, x0 + i * step, z0 + j * step)
				if f > 0.0: col[o] = col[o].lerp(Color(0.80, 0.86, 0.96).lerp(Color(0.52, 0.55, 0.58), worn * 0.55), f)
			col[o].a = WorldGen.rock_kind(ck, h)
			lawns[o].x = lawn(ck, h, n.y, worn)
	var idx := PackedInt32Array()
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			if absf(v[a + 1].y - v[a + N].y) < absf(v[a].y - v[a + N + 1].y):  # fold along the crest, or it turns to teeth
				idx.append_array([a, a + 1, a + N, a + 1, a + N + 1, a + N])
			else:
				idx.append_array([a, a + 1, a + N + 1, a, a + N + 1, a + N])
	var top := idx.size()
	# skirts hide the cracks between levels of detail
	var drop := step * 1.5 + 1.0
	for side in 4:
		for i in N:
			var o: int = [i, (N - 1) * N + i, i * N, i * N + N - 1][side]
			var s := N * N + side * N + i
			v[s] = v[o] - Vector3(0, drop, 0)
			nm[s] = nm[o]
			col[s] = col[o]
			lawns[s] = lawns[o]
			if i < N - 1:
				var o2: int = [i + 1, (N - 1) * N + i + 1, (i + 1) * N, (i + 1) * N + N - 1][side]
				if side == 0 or side == 3:
					idx.append_array([o, s, o2, o2, s, s + 1])
				else:
					idx.append_array([o, o2, s, o2, s + 1, s])
	var out := {"v": v, "n": nm, "c": col, "uv": lawns, "i": idx, "low": low}
	if size == Cfg.CHUNK:
		var faces := PackedVector3Array()
		faces.resize(top)
		for t in top:
			faces[t] = v[idx[t]]
		out["faces"] = faces
	# fire lakes: a level sheet wherever volcanic ground dips below it
	if WorldGen.ashen(_lerp_grid(cl, 0.5, 0.5)) > 0.0 or range(25).any(func(i: int) -> bool: return WorldGen.ashen(cl[i]) > 0.3):
		var fire := PackedVector3Array()
		for j in N - 1:
			for i in N - 1:
				var o := j * N + i
				if minf(minf(v[o].y, v[o + 1].y), minf(v[o + N].y, v[o + N + 1].y)) < Cfg.LAVA and WorldGen.ashen(_lerp_grid(cl, i / float(N - 1), j / float(N - 1))) > 0.45:
					var a := Vector3(i * step, Cfg.LAVA, j * step)
					var r := Vector3(step, 0, 0)
					var d := Vector3(0, 0, step)
					fire.append_array([a, a + r, a + r + d, a, a + r + d, a + d])
		if fire:
			out["fire"] = fire
	if wet:
		out.merge(_water(wet, cl, step, w.rivers.segments(w, x0, z0, x0 + size, z0 + size) if size <= 256 else PackedFloat64Array(), x0, z0, size))
	if size <= 512:
		var far := size > 128
		var props := {}  # model -> [[key, Transform3D, Color]], or a MultiMesh buffer when far
		var n := size / Cfg.CHUNK
		var c := Vector2i(floori(x0 / Cfg.CHUNK), floori(z0 / Cfg.CHUNK))
		for j in n:
			for i in n:
				for p: Dictionary in w.nodes(c.x + i, c.y + j):
					if far and p.kind not in Foliage.FAR:
						continue
					var t := Transform3D(Basis(Vector3.UP, p.rot).scaled(Vector3.ONE * p.s), Vector3(p.x - x0, p.y - 0.05, p.z - z0))
					var ck := _lerp_grid(cl, clampf(t.origin.x / size, 0, 1), clampf(t.origin.z / size, 0, 1))
					var col1 := Color.WHITE
					if p.kind in ["rock", "ore", "boulder", "dome"]:
						col1 = Color(WorldGen.ground_color(ck, p.y), WorldGen.rock_kind(ck, p.y))
					elif p.kind not in ["cactus", "palm", "snag", "glowcap"]:  # no two trees quite the same, and snow settles on them
						var k := fposmod(p.rot * 7.3, 1.0)
						col1 = Color(0.86 + 0.22 * k, 0.90 + 0.12 * k, 0.86).lerp(Color(2.2, 2.0, 3.2), WorldGen.snowiness(ck, p.y) * 0.45).lerp(Color(0.16, 0.72, 1.35), WorldGen.gloaming(ck) * 0.8)
					var m := Foliage.variant(p.kind, p.rot)
					if far:
						if not props.has(m): props[m] = PackedFloat32Array()
						var b := t.basis
						props[m].append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z, col1.r, col1.g, col1.b, col1.a])
					else:
						props.get_or_add(m, []).append(["%d,%d,%d" % [c.x + i, c.y + j, p.i], t, col1])
		out["props"] = props
		out["far"] = far
	return out

## The surface of rivers and lakes over a tile, and where they fall.
static func _water(wet: Array, cl: PackedVector2Array, step: float, segs: PackedFloat64Array, x0: float, z0: float, size: int) -> Dictionary:
	var e: PackedFloat32Array = wet[0]
	var lv: PackedFloat32Array = wet[1]
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var at := PackedInt32Array()
	at.resize(N * N)
	at.fill(-1)
	var edge := step * 0.9 + 0.3
	for j in N - 1:
		for i in N - 1:
			var k := (j + 1) * (N + 2) + i + 1
			if minf(minf(e[k], e[k + 1]), minf(e[k + N + 2], e[k + N + 3])) > edge:
				continue
			if size <= 128 and segs and wet[4][k] > 0.45 and maxf(maxf(lv[k], lv[k + 1]), maxf(lv[k + N + 2], lv[k + N + 3])) - minf(minf(lv[k], lv[k + 1]), minf(lv[k + N + 2], lv[k + N + 3])) > step * 0.6:
				continue  # a fall: bare rock, and _sheets in front of it
			var q := [0, 0, 0, 0]
			for c in 4:
				var ci := i + (c & 1)
				var cj := j + (c >> 1)
				var o := cj * N + ci
				if at[o] < 0:
					var kk := (cj + 1) * (N + 2) + ci + 1
					at[o] = v.size()
					v.append(Vector3(ci * step, lv[kk], cj * step))
					nm.append(Vector3(lv[kk - 1] - lv[kk + 1], 2.0 * step + (8.0 * step * wet[4][kk] if size <= 128 else 0.0), lv[kk - N - 2] - lv[kk + N + 2]).normalized())
					col.append(Color(wet[2][kk] * 0.5 + 0.5, wet[3][kk] * 0.5 + 0.5, wet[4][kk], WorldGen.snowiness(_lerp_grid(cl, ci / float(N - 1), cj / float(N - 1)), lv[kk])))
				q[c] = at[o]
			idx.append_array([q[0], q[1], q[2], q[1], q[3], q[2]])
	if v.is_empty():
		return {}
	var falls := []
	for k in range(0, segs.size(), Rivers.S):
		if segs[k + 8] >= 1.0 and segs[k + 9] >= 1.0 and segs[k + 2] >= x0 and segs[k + 2] < x0 + size and segs[k + 3] >= z0 and segs[k + 3] < z0 + size:
			falls.append([Vector3(segs[k + 2] - x0, segs[k + 5], segs[k + 3] - z0), segs[k + 7], segs[k + 4] - segs[k + 5], _sheets(segs, k, x0, z0)])
	return {"water": [v, nm, col, idx], "falls": falls}

## The water of the fall that is segment k: three torn sheets one over another. Each leaves the brink in the arc
## that thrown water takes, until it meets the rock and runs down over that.
static func _sheets(segs: PackedFloat64Array, k: int, x0: float, z0: float) -> Array:
	const SIDE := 48
	const DOWN := 26
	var brink := Vector2(segs[k], segs[k + 1])
	var along := (Vector2(segs[k + 2], segs[k + 3]) - brink).normalized()
	var across := Vector2(-along.y, along.x)
	var from := brink + along * 6.0 - Vector2.ONE * SIDE * 0.5
	var g := Rivers.grid(segs, from.x, from.y, 1.0, SIDE + 1)
	var look := func(a: PackedFloat32Array, p: Vector2) -> float:
		var q := (p - from).clampf(0.0, SIDE - 0.001)
		var o := int(q.y) * (SIDE + 1) + int(q.x)
		return lerpf(lerpf(a[o], a[o + 1], q.x - int(q.x)), lerpf(a[o + SIDE + 1], a[o + SIDE + 2], q.x - int(q.x)), q.y - int(q.y))
	var foot: float = segs[k + 5]
	var reach := 3.0  # where the middle of it is down
	while reach < 16.0 and look.call(g[1], brink + along * reach) > foot + 0.25: reach += 0.5
	var half: float = maxf(segs[k + 6], segs[k + 7]) * 1.1
	var wide := clampi(int(half * 3.0), 12, 60)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for sheet in 3:
		var o := v.size()
		for i in wide + 1:
			var u := i / float(wide) * 2.0 - 1.0
			var ragged := sin(u * 9.0 + sheet * 2.0 + brink.x) * 0.5 + sin(u * 23.0 + sheet * 5.0) * 0.3
			var fast := 0.75 / (1.0 + sheet * 0.35 + ragged * 0.4)
			var run := 0.0
			var top := 0.0
			var was := Vector2.ZERO
			for j in DOWN + 1:
				var t := j / float(DOWN)
				var s := lerpf(-2.5, reach + 0.6, t)
				var p := brink + along * s + across * u * half
				var rock: float = look.call(g[1], p) - 0.75 + 0.30 * sheet + 0.25 * ragged
				if j == 0: top = rock + 0.55
				var y := maxf(rock, minf(top, top - fast * maxf(s, 0.0) * maxf(s, 0.0))) if t < 0.97 else foot - 0.4
				if j > 0: run += Vector2(s - was.x, y - was.y).length() / (1.0 + 1.6 * sqrt(maxf(top - y, 0.0)))
				var steep := clampf((was.y - y) / maxf(s - was.x, 0.01), 0.0, 4.0) if j > 0 else 0.0
				was = Vector2(s, y)
				v.append(Vector3(p.x - x0, y, p.y - z0))
				n.append((Vector3(along.x, 0, along.y) * steep + Vector3(across.x, 0, across.y) * ragged * 0.6 + Vector3.UP).normalized())
				uv.append(Vector2(u * half, run))
				uv2.append(Vector2(u, clampf((top - y) / maxf(top - foot, 0.5), 0.0, 1.0)))
				col.append(Color(sheet * 0.5, smoothstep(0.6, -0.8, look.call(g[0], p)), smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.94, t)))
				if i < wide and j < DOWN:
					var a := o + i * (DOWN + 1) + j
					idx.append_array([a, a + 1, a + DOWN + 1, a + 1, a + DOWN + 2, a + DOWN + 1])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v; out[Mesh.ARRAY_NORMAL] = n; out[Mesh.ARRAY_TEX_UV] = uv; out[Mesh.ARRAY_TEX_UV2] = uv2; out[Mesh.ARRAY_COLOR] = col; out[Mesh.ARRAY_INDEX] = idx
	return out

## Worn, sandy patches: 0..1 over a grid.
static func _dirt(w: WorldGen, x0: float, z0: float, step: float, n: int) -> PackedFloat32Array:
	var a := w._noise_grid(x0, z0, step, n, 52.0, 61)
	var b := w._noise_grid(x0, z0, step, n, 9.0, 62)
	# feet and weather wear the ground round old walls and camps
	for lm: Dictionary in w.landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0)):
		var ring := LandmarkGen.build(lm) if lm.type == "stones" and step <= 4.0 and absf(lm.x - x0 - n * step * 0.5) < n * step * 0.5 + 16.0 and absf(lm.z - z0 - n * step * 0.5) < n * step * 0.5 + 16.0 else {}
		var o: float = lm.r + 10.0
		for j in range(maxi(0, floori((lm.z - o - z0) / step)), mini(n - 1, ceili((lm.z + o - z0) / step)) + 1):
			for i in range(maxi(0, floori((lm.x - o - x0) / step)), mini(n - 1, ceili((lm.x + o - x0) / step)) + 1):
				var d := Vector2(x0 + i * step - lm.x, z0 + j * step - lm.z).length()
				var trod := smoothstep(o, lm.r * 0.6, d)
				a[j * n + i] = a[j * n + i] * (1.0 - 0.6 * trod) + 0.46 * trod + b[j * n + i] * 0.6 * trod
				if ring: a[j * n + i] = lerpf(a[j * n + i] * 0.86, 0.60, LandmarkGen.trodden(ring, x0 + i * step - lm.x, z0 + j * step - lm.z))
	for i in a.size():
		a[i] = smoothstep(0.40, 0.56, a[i] + b[i] * 0.3)
	return a

## A lair of the Rimefang that reaches into this tile, if there is one.
static func _lair(w: WorldGen, x0: float, z0: float, size: float) -> Dictionary:
	if size > Cfg.REGION * 0.5: return {}
	for lm: Dictionary in w.landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0)):
		if lm.type == "lair" and absf(lm.x - x0 - size * 0.5) < size * 0.5 + 34.0 and absf(lm.z - z0 - size * 0.5) < size * 0.5 + 34.0: return lm
	return {}

## How deep the frost lies round it: its breath never lets the ground thaw.
static func _rime(lm: Dictionary, x: float, z: float) -> float:
	var d := Vector2(x - lm.x, z - lm.z)
	var a := d.angle()
	return smoothstep(33.0, 21.0, d.length() + 2.4 * sin(a * 5.0 + 1.0) + 1.6 * sin(a * 11.0) + sin(x * 0.7) * cos(z * 0.6))

static func _climate_grid(w: WorldGen, x0: float, z0: float, size: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in 5:
		for i in 5:
			out.append(w.climate(x0 + i * size / 4.0, z0 + j * size / 4.0))
	return out

static func _lerp_grid(g: PackedVector2Array, u: float, t: float) -> Vector2:
	var i := mini(int(u * 4.0), 3)
	var j := mini(int(t * 4.0), 3)
	var fx := u * 4.0 - i
	var a := g[j * 5 + i].lerp(g[j * 5 + i + 1], fx)
	return a.lerp(g[j * 5 + i + 5].lerp(g[j * 5 + i + 6], fx), t * 4.0 - j)

## How thickly grass grows, 0 to 1: not on worn or sandy earth, on steeps, under snow or beside fire.
static func lawn(c: Vector2, h: float, ny: float, worn: float) -> float:
	var ash := WorldGen.ashen(c)
	var lush := 1.0 - WorldGen.sandy(c) * 0.985 - ash * 0.96
	if h < Cfg.LAVA + 7.0 and ash > 0.05: lush *= smoothstep(Cfg.LAVA + 1.5, Cfg.LAVA + 7.0, h) * 0.4
	lush *= 1.0 - WorldGen.snowiness(c, h) * 0.90
	lush *= lerpf(0.22, 1.0, smoothstep(0.1, 0.7, lush))  # thin turf stands in lone tufts
	return lush * clampf(1.5 - maxf(worn, WorldGen.scree(ny, worn)) * 2.0, 0.0, 1.0) * smoothstep(0.74, 0.80, ny) * smoothstep(1.6, 2.3, h + 2.0 * WorldGen.fenny(c))

const PATCH := 32
const G := 33
const M := PATCH * 2
const FLORA := ["plume", "bloom", "gleam", "fern", "fallen", "reed", "lily"]  ## what stands among the grass
const FREE := 255  ## nothing in the way of grass

## Half-metre mask of what walls, floors and trodden camps leave of the grass.
static func _footprints(lms: Array, x0: float, z0: float) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(M * M)
	mask.fill(FREE)
	for lm: Dictionary in lms:
		if absf(lm.x - x0 - PATCH * 0.5) > lm.r * 1.2 + PATCH * 0.5 or absf(lm.z - z0 - PATCH * 0.5) > lm.r * 1.2 + PATCH * 0.5:
			continue
		var ox: float = lm.x - x0
		var oz: float = lm.z - z0
		var def := LandmarkGen.build(lm)
		var left := 40 if lm.type in ["ruins", "abbey"] else 0  # grass comes up between old flagstones
		for b: Dictionary in def.boxes:
			var p: Vector3 = b.p
			var e: Vector3 = b.s * 0.5
			if p.y - e.y <= 0.7 and p.y + e.y >= 0.02:
				stamp_box(mask, ox + p.x, oz + p.z, Vector2(e.x, e.z), float(b.yaw), left)
		if lm.type == "stones":
			_stamp(mask, ox, oz, 14.0, func(dx: float, dz: float) -> bool: return LandmarkGen.trodden(def, dx, dz) > 0.55, 0)
		if lm.type == "court":
			_stamp(mask, ox, oz, 25.8, func(dx: float, dz: float) -> bool: return dx * dx + dz * dz < 25.7 * 25.7, 0)
		if lm.type == "camp":
			_stamp(mask, ox, oz, 13.0, func(dx: float, dz: float) -> bool:
				return Vector2(dx, dz).length() < 10.5 + 1.6 * sin(atan2(dz, dx) * 5.0 + lm.x) + 0.8 * sin(atan2(dz, dx) * 13.0), 0)
	return mask

static func _stamp(mask: PackedByteArray, cx: float, cz: float, r: float, inside: Callable, left: int) -> void:
	for j in range(maxi(int((cz - r) * 2.0) - 1, 0), mini(int((cz + r) * 2.0) + 2, M)):
		for i in range(maxi(int((cx - r) * 2.0) - 1, 0), mini(int((cx + r) * 2.0) + 2, M)):
			if inside.call(i * 0.5 + 0.25 - cx, j * 0.5 + 0.25 - cz):
				mask[j * M + i] = mini(mask[j * M + i], left)

## Keeps grass out from under a box standing at (cx, cz) of a patch.
static func stamp_box(mask: PackedByteArray, cx: float, cz: float, half: Vector2, yaw: float, left := 0) -> void:
	var cs := cos(yaw)
	var sn := sin(yaw)
	_stamp(mask, cx, cz, half.length(), func(dx: float, dz: float) -> bool:
		return absf(dx * cs - dz * sn) < half.x + 0.2 and absf(dx * sn + dz * cs) < half.y + 0.2, left)

## Height at (gx, gz) metres into a patch, on the same two triangles a square that the terrain is made of.
static func _on(g: PackedFloat32Array, gx: float, gz: float) -> float:
	var i := mini(int(gx), G - 2)
	var j := mini(int(gz), G - 2)
	var fx := gx - i
	var fz := gz - j
	var o := j * G + i
	if absf(g[o + 1] - g[o + G]) < absf(g[o] - g[o + G + 1]):
		return g[o] + (g[o + 1] - g[o]) * fx + (g[o + G] - g[o]) * fz if fx + fz < 1.0 else g[o + G + 1] + (g[o + G] - g[o + G + 1]) * (1.0 - fx) + (g[o + 1] - g[o + G + 1]) * (1.0 - fz)
	return g[o] + (g[o + 1] - g[o]) * fx + (g[o + G + 1] - g[o + 1]) * fz if fx > fz else g[o] + (g[o + G + 1] - g[o + G]) * fx + (g[o + G] - g[o]) * fz

## What grows on a 32 m patch. "soil" is all that client/sward.gd needs to grow blades: patch x and z, lowest
## height and span, then three words for every metre: height (16 bits) and how tall and how dry the grass is,
## colour and how thickly it grows, and the slope. "mask" is what buildings leave of it, every half metre.
## The rest are MultiMesh buffers of flowers, ferns and reeds, 12 transform and 4 colour floats each.
static func grass(w: WorldGen, x0: float, z0: float) -> Dictionary:
	var wet := []
	var full := w.height_grid(x0 - 1.0, z0 - 1.0, 1.0, G + 2, wet)
	var dirt := _dirt(w, x0, z0, 1.0, G)
	var cl := _climate_grid(w, x0, z0, PATCH)
	var lms := w.landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0))
	var rime := _lair(w, x0, z0, PATCH)
	var out := {"mask": _footprints(lms, x0, z0)}
	var g := PackedFloat32Array()  # the heights without the border
	var grown := PackedFloat32Array()
	var tint := PackedColorArray()
	g.resize(G * G); grown.resize(G * G); tint.resize(G * G)
	var low := 1e9
	var high := -1e9
	for h in full:
		low = minf(low, h); high = maxf(high, h)
	var span := maxf(high - low, 0.01)
	var soil := PackedByteArray()
	soil.resize(16 + G * G * 12)
	soil.encode_s32(0, int(x0) / PATCH); soil.encode_s32(4, int(z0) / PATCH)
	soil.encode_float(8, low); soil.encode_float(12, span)
	for j in G:
		for i in G:
			var o := j * G + i
			var k := (j + 1) * (G + 2) + i + 1
			var h := full[k]
			g[o] = h
			var x := x0 + i
			var z := z0 + j
			var ck := _lerp_grid(cl, i / float(PATCH), j / float(PATCH))
			var sx := (full[k + 1] - full[k - 1]) * 0.5
			var sz := (full[k + G + 2] - full[k - G - 2]) * 0.5
			var grow := lawn(ck, h, 1.0 / sqrt(1.0 + sx * sx + sz * sz), dirt[o])
			if wet: grow *= clampf((wet[0][k] - 0.4) / 1.5, 0.0, 1.0)
			var cold := _rime(rime, x, z) if rime else 0.0
			grow *= 1.0 - minf(cold * 1.15, 0.96)
			grown[o] = grow
			var snow := WorldGen.snowiness(ck, h)
			tint[o] = WorldGen.ground_color(ck, h).lerp(Color(0.80, 0.84, 0.94), maxf(cold * 0.8, smoothstep(0.1, 0.5, snow)))
			# drifts of long grass among the short, longer still by the water
			var tall := 0.42 + 0.34 * maxf(0.0, sin(x * 0.11) * sin(z * 0.13 + 1.0)) + 0.14 * WorldGen.fenny(ck)
			tall *= (1.0 - 0.35 * snow) * (1.0 - 0.25 * WorldGen.sandy(ck)) * (1.0 - 0.18 * WorldGen.blooming(ck))
			var dry := clampf(0.10 + 0.5 * smoothstep(-0.05, -0.4, ck.y) + 0.4 * WorldGen.sandy(ck) + 0.5 * WorldGen.ashen(ck), 0.0, 1.0)
			var at := 16 + o * 12
			soil.encode_u16(at, int((h - low) / span * 65535.0))
			soil[at + 2] = int(tall * 255.0)
			soil[at + 3] = int(dry * 255.0)
			soil[at + 4] = int(clampf(tint[o].r, 0, 1) * 255.0); soil[at + 5] = int(clampf(tint[o].g, 0, 1) * 255.0); soil[at + 6] = int(clampf(tint[o].b, 0, 1) * 255.0)
			soil[at + 7] = int(grow * 255.0)
			soil.encode_s16(at + 8, int(clampf(sx, -4, 4) * 8191.0)); soil.encode_s16(at + 10, int(clampf(sz, -4, 4) * 8191.0))
	out.soil = soil
	for k: String in FLORA:
		out[k] = PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = w.hash2(int(x0), int(z0), 55)
	if wet or WorldGen.fenny(_lerp_grid(cl, 0.5, 0.5)) > 0.0: _wetland(w, x0, z0, g, wet, cl, rng, out)
	for n in 360:
		var u := rng.randf()
		var t := rng.randf()
		var v := rng.randf()
		var turn := rng.randf() * TAU
		var o := int(t * PATCH + 0.5) * G + int(u * PATCH + 0.5)
		if v > grown[o] * 1.6 - 0.6 or out.mask[int(t * M) * M + int(u * M)] < FREE:
			continue
		var h := _on(g, u * PATCH, t * PATCH)
		var ck := _lerp_grid(cl, u, t)
		if WorldGen.snowiness(ck, h) > 0.3: continue
		v = rng.randf()
		var x := x0 + u * PATCH
		var z := z0 + t * PATCH
		var gloam := WorldGen.gloaming(ck)
		var drift := sin(x * 0.17 + 2.0) * sin(z * 0.15) + sin(x * 0.05 - z * 0.07)
		var s := 0.8 + 0.5 * v
		var kind := "plume"
		var col := tint[o].lerp(Color(0.86, 0.74, 0.46), 0.55 + 0.3 * v)
		if gloam > 0.4 and v < 0.45:
			kind = "gleam"
			col = Color(0.35, 0.85, 1.0) if v < 0.3 else Color(0.55, 1.0, 0.75)
		elif WorldGen.fenny(ck) > 0.4 and v < 0.75:
			kind = "fern"
			col = Color(0.30, 0.46, 0.14).lerp(Color(0.56, 0.62, 0.22), v)
		elif WorldGen.blooming(ck) > 0.4 and v < 0.86:  # petals lie in drifts
			kind = "fallen" if v < 0.60 else "bloom"
			col = Color(1.0, 0.72, 0.82).lerp(Color(1.0, 0.92, 0.95), fposmod(v * 13.0, 1.0))
		elif ck.y > 0.14 and v < 0.42:
			kind = "fern"
			col = Color(0.36, 0.58, 0.20).lerp(Color(0.52, 0.70, 0.26), v * 2.0).lerp(Color(0.10, 0.50, 0.46), gloam)
		elif ck.x < -0.12 and v < 0.8:
			kind = "fallen"
			col = [Color(0.92, 0.42, 0.12), Color(0.86, 0.62, 0.18), Color(0.70, 0.24, 0.12)][int(v * 97.0) % 3]
		elif ck.y > 0.14 and v < 0.55:
			kind = "fallen"
			col = Color(0.80, 0.34, 0.12)
		elif drift > 0.55:
			kind = "bloom"
			col = Color(0.42, 0.56, 1.0) if v < 0.72 else Color(1.0, 0.98, 0.94)
		if kind == "plume" and drift > -0.35: continue
		if kind == "fallen": h += 0.18 * grown[o]  # caught in the blades
		_plant(out[kind], u * PATCH, h - 0.03, t * PATCH, turn, s, col)
	return out

static func _plant(to: PackedFloat32Array, x: float, y: float, z: float, turn: float, s: float, col: Color) -> void:
	var cs := cos(turn) * s
	var sn := sin(turn) * s
	to.append_array([cs, 0.0, sn, x, 0.0, s, 0.0, y, -sn, 0.0, cs, z, col.r, col.g, col.b, 1.0])

## Reeds and sedge at the water's edge, lilies on the still pools.
static func _wetland(w: WorldGen, x0: float, z0: float, g: PackedFloat32Array, wet: Array, cl: PackedVector2Array, rng: RandomNumberGenerator, out: Dictionary) -> void:
	for n in 2050:
		var u := rng.randf()
		var t := rng.randf()
		var roll := rng.randf() * 0.25
		var turn := rng.randf() * TAU
		var gx := u * PATCH
		var gz := t * PATCH
		var h := _on(g, gx, gz)
		var ck := _lerp_grid(cl, u, t)
		var x := x0 + gx
		var z := z0 + gz
		if wet:
			var o := (int(gz) + 1) * (G + 2) + int(gx) + 1
			var fx := gx - int(gx)
			var e := lerpf(lerpf(wet[0][o], wet[0][o + 1], fx), lerpf(wet[0][o + G + 2], wet[0][o + G + 3], fx), gz - int(gz))
			if e < 5.0 and WorldGen.snowiness(ck, h) < 0.3 and WorldGen.sandy(ck) < 0.6:
				var bunch := sin(x * 0.21 + 1.0) * sin(z * 0.19) + 0.5 * sin(x * 0.07 - z * 0.09)
				if e > -1.6 and e < 1.1 and bunch > 0.15 and roll < 0.16 and wet[4][o] < 0.4:
					_plant(out.reed, gx, h - 0.05, gz, turn, 0.75 + roll * 3.0, Color(0.50 + roll, 0.62, 0.24))
				elif e < -1.4 and e > -8.0 and absf(wet[2][o]) + absf(wet[3][o]) < 0.35 and bunch < -0.25 and roll < 0.05:
					_plant(out.lily, gx, wet[1][o] + 0.03, gz, turn, 0.8 + roll * 9.0, Color.WHITE)
		if h < 0.7 and h > -1.4 and WorldGen.fenny(ck) > 0.4:
			var bunch := sin(x * 0.17 + 1.0) * sin(z * 0.15) + 0.6 * sin(x * 0.06 - z * 0.08)
			if h > -0.55 and roll < 0.13 + 0.12 * bunch:
				_plant(out.reed, gx, h - 0.05, gz, turn, 0.7 + roll * 3.4, Color(0.46 + roll, 0.54, 0.20))
			elif h < -0.5 and bunch < -0.1 and roll < 0.055:
				_plant(out.lily, gx, Cfg.WATER + 0.03, gz, turn, 0.7 + roll * 10.0, Color.WHITE)
