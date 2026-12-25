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
	var total := N * N + 4 * N
	v.resize(total); nm.resize(total); col.resize(total)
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
	var idx := PackedInt32Array()
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			if (i + j) & 1:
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
			if i < N - 1:
				var o2: int = [i + 1, (N - 1) * N + i + 1, (i + 1) * N, (i + 1) * N + N - 1][side]
				if side == 0 or side == 3:
					idx.append_array([o, s, o2, o2, s, s + 1])
				else:
					idx.append_array([o, o2, s, o2, s + 1, s])
	var out := {"v": v, "n": nm, "c": col, "i": idx, "low": low}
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
		out.merge(_water(wet, cl, step, w.rivers.segments(w, x0, z0, x0 + size, z0 + size) if size <= 128 else PackedFloat64Array(), x0, z0, size))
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
			var q := [0, 0, 0, 0]
			for c in 4:
				var ci := i + (c & 1)
				var cj := j + (c >> 1)
				var o := cj * N + ci
				if at[o] < 0:
					var kk := (cj + 1) * (N + 2) + ci + 1
					at[o] = v.size()
					v.append(Vector3(ci * step, lv[kk], cj * step))
					nm.append(Vector3(lv[kk - 1] - lv[kk + 1], 2.0 * step, lv[kk - N - 2] - lv[kk + N + 2]).normalized())
					col.append(Color(wet[2][kk] * 0.5 + 0.5, wet[3][kk] * 0.5 + 0.5, wet[4][kk], WorldGen.snowiness(_lerp_grid(cl, ci / float(N - 1), cj / float(N - 1)), lv[kk])))
				q[c] = at[o]
			idx.append_array([q[0], q[1], q[2], q[1], q[3], q[2]])
	if v.is_empty():
		return {}
	var falls := []
	for k in range(0, segs.size(), Rivers.S):
		if segs[k + 8] >= 1.0 and segs[k + 9] >= 1.0 and segs[k + 2] >= x0 and segs[k + 2] < x0 + size and segs[k + 3] >= z0 and segs[k + 3] < z0 + size:
			falls.append([Vector3(segs[k + 2] - x0, segs[k + 5], segs[k + 3] - z0), segs[k + 7], segs[k + 4] - segs[k + 5]])
	return {"water": [v, nm, col, idx], "falls": falls}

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

const PATCH := 32
const G := 33
const CLUMP := 1.6

## A 32 m patch of ground cover: MultiMesh buffers by kind (12 transform and 4 colour floats each).
const M := int(PATCH * 2.0)

## Half-metre mask of where walls, floors and trodden camps keep grass from growing.
static func _footprints(lms: Array, x0: float, z0: float) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(M * M)
	for lm: Dictionary in lms:
		if absf(lm.x - x0 - PATCH * 0.5) > lm.r * 1.2 + PATCH * 0.5 or absf(lm.z - z0 - PATCH * 0.5) > lm.r * 1.2 + PATCH * 0.5:
			continue
		var ox: float = lm.x - x0
		var oz: float = lm.z - z0
		var def := LandmarkGen.build(lm)
		for b: Dictionary in def.boxes:
			var p: Vector3 = b.p
			var e: Vector3 = b.s * 0.5
			if p.y - e.y > 0.7 or p.y + e.y < 0.02:
				continue
			var cs := cos(float(b.yaw))
			var sn := sin(float(b.yaw))
			_stamp(mask, ox + p.x, oz + p.z, Vector2(e.x, e.z).length(), func(dx: float, dz: float) -> bool:
				return absf(dx * cs - dz * sn) < e.x + 0.2 and absf(dx * sn + dz * cs) < e.z + 0.2)
		if lm.type == "stones":
			_stamp(mask, ox, oz, 14.0, func(dx: float, dz: float) -> bool: return LandmarkGen.trodden(def, dx, dz) > 0.55)
		if lm.type == "court":
			_stamp(mask, ox, oz, 25.8, func(dx: float, dz: float) -> bool: return dx * dx + dz * dz < 25.7 * 25.7, 2)
		if lm.type == "camp":
			_stamp(mask, ox, oz, 13.0, func(dx: float, dz: float) -> bool:
				return Vector2(dx, dz).length() < 10.5 + 1.6 * sin(atan2(dz, dx) * 5.0 + lm.x) + 0.8 * sin(atan2(dz, dx) * 13.0))
	return mask

static func _stamp(mask: PackedByteArray, cx: float, cz: float, r: float, inside: Callable, how := 1) -> void:
	for j in range(maxi(int((cz - r) * 2.0) - 1, 0), mini(int((cz + r) * 2.0) + 2, M)):
		for i in range(maxi(int((cx - r) * 2.0) - 1, 0), mini(int((cx + r) * 2.0) + 2, M)):
			if inside.call(i * 0.5 + 0.25 - cx, j * 0.5 + 0.25 - cz):
				mask[j * M + i] = maxi(mask[j * M + i], how)

static func grass(w: WorldGen, x0: float, z0: float, count: int) -> Dictionary:
	var wet := []
	var g := w.height_grid(x0, z0, 1.0, G, wet)
	var dirt := _dirt(w, x0, z0, 1.0, G)
	var cl := _climate_grid(w, x0, z0, PATCH)
	var lms := w.landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0))
	var out := {}
	for k: String in ["grass", "clover", "bloom", "gleam", "fern", "fallen", "reed", "lily"]:
		out[k] = PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = w.hash2(int(x0), int(z0), 55)
	# clumps: scattered centres, and every tuft takes after the one nearest to it
	var cn := int(PATCH / CLUMP) + 2
	var cc := PackedVector2Array()
	var ch := PackedInt64Array()
	for j in cn:
		for i in cn:
			var hs := w.hash2(int(x0 / CLUMP) + i - 1, int(z0 / CLUMP) + j - 1, 56)
			cc.append(Vector2((i - 1 + float(hs & 0xFFF) / 4096.0) * CLUMP, (j - 1 + float((hs >> 12) & 0xFFF) / 4096.0) * CLUMP))
			ch.append(hs >> 24)
	var mask := _footprints(lms, x0, z0)
	var rime := _lair(w, x0, z0, PATCH)
	var floor_grass := 1.0 if lms.any(func(l: Dictionary) -> bool: return l.type in ["ruins", "abbey"]) else 0.0
	for n in count:
		var u := rng.randf()
		var t := rng.randf()
		var roll := rng.randf()
		var turn := rng.randf() * TAU
		var gx := u * (G - 1)
		var gz := t * (G - 1)
		var i := mini(int(gx), G - 2)
		var j := mini(int(gz), G - 2)
		var fx := gx - i
		var fz := gz - j
		var a := g[j * G + i]; var b := g[j * G + i + 1]; var c := g[(j + 1) * G + i]; var d := g[(j + 1) * G + i + 1]
		# the same two triangles the terrain mesh uses, so roots sit exactly on it
		var h: float
		if (i + j) & 1:
			h = a + (b - a) * fx + (c - a) * fz if fx + fz < 1.0 else d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)
		else:
			h = a + (b - a) * fx + (d - b) * fz if fx > fz else a + (d - c) * fx + (c - a) * fz
		var sx := b - a
		var sz := c - a
		var ny := 1.0 / sqrt(1.0 + sx * sx + sz * sz)
		var x := x0 + u * PATCH
		var z := z0 + t * PATCH
		if wet and wet[0][j * G + i] < 5.0:
			var o := j * G + i
			var e := lerpf(lerpf(wet[0][o], wet[0][o + 1], fx), lerpf(wet[0][o + G], wet[0][o + G + 1], fx), fz)
			var still: float = 1.0 - wet[4][o]
			var warm := WorldGen.snowiness(_lerp_grid(cl, u, t), h) < 0.3 and WorldGen.sandy(_lerp_grid(cl, u, t)) < 0.6
			var bunch := sin(x * 0.21 + 1.0) * sin(z * 0.19) + 0.5 * sin(x * 0.07 - z * 0.09)
			var c0 := cos(turn)
			var s0 := sin(turn)
			if warm and e > -1.6 and e < 1.1 and bunch > 0.15 and roll < 0.16 and still > 0.6:
				var r := 0.75 + roll * 3.0
				out.reed.append_array([c0 * r, 0.0, s0 * r, u * PATCH, 0.0, r, 0.0, h - 0.05, -s0 * r, 0.0, c0 * r, t * PATCH, 0.50 + roll, 0.62, 0.24, 1.0])
			elif warm and e < -1.4 and e > -8.0 and absf(wet[2][o]) + absf(wet[3][o]) < 0.35 and bunch < -0.25 and roll < 0.05:
				var r := 0.8 + roll * 9.0
				out.lily.append_array([c0 * r, 0.0, s0 * r, u * PATCH, 0.0, r, 0.0, wet[1][o] + 0.03, -s0 * r, 0.0, c0 * r, t * PATCH, 1.0, 1.0, 1.0, 1.0])
			if e < 0.5 + roll * 1.6:
				continue
		var fen := WorldGen.fenny(_lerp_grid(cl, u, t))
		if fen > 0.4 and h < 0.7 and h > -1.4:  # sedge at the water's edge, lilies on the still pools
			var bunch := sin(x * 0.17 + 1.0) * sin(z * 0.15) + 0.6 * sin(x * 0.06 - z * 0.08)
			var c0 := cos(turn)
			var s0 := sin(turn)
			if h > -0.55 and roll < 0.13 + 0.12 * bunch:
				var r := 0.7 + roll * 3.4
				out.reed.append_array([c0 * r, 0.0, s0 * r, u * PATCH, 0.0, r, 0.0, h - 0.05, -s0 * r, 0.0, c0 * r, t * PATCH, 0.46 + roll, 0.54, 0.20, 1.0])
			elif h < -0.5 and bunch < -0.1 and roll < 0.055:
				var r := 0.7 + roll * 10.0
				out.lily.append_array([c0 * r, 0.0, s0 * r, u * PATCH, 0.0, r, 0.0, Cfg.WATER + 0.03, -s0 * r, 0.0, c0 * r, t * PATCH, 1.0, 1.0, 1.0, 1.0])
		if h < lerpf(1.8, 0.12 + 0.35 * roll, fen) or ny < 0.77:
			continue
		var under := mask[mini(int(t * PATCH * 2.0), M - 1) * M + mini(int(u * PATCH * 2.0), M - 1)]
		var bare: bool = under > 1 or under > 0 and roll > 0.16 * floor_grass
		if bare or maxf(dirt[j * G + i], WorldGen.scree(ny, dirt[j * G + i])) > 0.25 + roll * 0.5:
			continue
		var ck := _lerp_grid(cl, u, t)
		var snow := WorldGen.snowiness(ck, h)
		var gloam := WorldGen.gloaming(ck)
		var lush := 1.0 - WorldGen.sandy(ck) * 0.985 - WorldGen.ashen(ck) * 0.96
		if h < Cfg.LAVA + 7.0 and WorldGen.ashen(ck) > 0.05:  # nothing grows beside the fire
			lush *= smoothstep(Cfg.LAVA + 1.5, Cfg.LAVA + 7.0, h) * 0.4
		lush *= 1.0 - snow * 0.90
		var cold := _rime(rime, x, z) if rime else 0.0
		lush *= 1.0 - minf(cold * 1.15, 0.96)
		if roll > lush:
			continue
		var at := Vector2(u * PATCH, t * PATCH)
		var ci := int(at.x / CLUMP)
		var cj := int(at.y / CLUMP)
		var best := 1e9
		var who := 0
		for k in 9:
			var q := (cj + k / 3) * cn + ci + k % 3
			if q < cc.size():
				var e := cc[q].distance_squared_to(at)
				if e < best:
					best = e
					who = q
		var trait_ := ch[who]
		var tall := 0.72 + 0.55 * float(trait_ & 0xFF) / 255.0
		var lean := Vector2.from_angle(float((trait_ >> 8) & 0xFF) / 255.0 * TAU) * 0.22 - (cc[who] - at).normalized() * minf(sqrt(best), 1.0) * 0.12
		var s := tall * (0.70 + 0.30 * fposmod(roll * 7.0, 1.0)) + 0.45 * maxf(0.0, sin(x * 0.11) * sin(z * 0.13 + 1.0))
		var col := (WorldGen.ground_color(ck, h) * (0.92 + 0.16 * float((trait_ >> 16) & 0xFF) / 255.0)).lerp(Color(0.80, 0.86, 0.95), cold * 0.8)
		var kind := "grass"
		if snow < 0.3 and lush > 0.6 and n % 23 == 0:
			var v := fposmod(roll * 91.0, 1.0)
			var drift := sin(x * 0.17 + 2.0) * sin(z * 0.15) + sin(x * 0.05 - z * 0.07)
			s = 0.8 + 0.5 * v
			if gloam > 0.4 and v < 0.45:
				kind = "gleam"
				col = Color(0.35, 0.85, 1.0) if v < 0.3 else Color(0.55, 1.0, 0.75)
			elif fen > 0.4 and v < 0.75:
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
			else:
				kind = "clover"
				col = col.lerp(Color(0.36, 0.66, 0.22), 0.6)
		elif snow > 0.3:
			col = Color(0.86, 0.86, 0.97) if n % 3 else Color(0.74, 0.70, 0.88)
			s *= 0.9
		elif n % 11 == 0:  # dry stalks among the green
			col = col.lerp(Color(0.80, 0.74, 0.36), 0.4)
		if kind != "grass":
			lean = Vector2.ZERO
		var cs := cos(turn) * s
		var sn := sin(turn) * s
		out[kind].append_array([cs, lean.x * s, sn, u * PATCH, 0.0, s, 0.0, h - 0.03, -sn, lean.y * s, cs, t * PATCH, col.r, col.g, col.b, 1.0])
	return out
