class_name TerrainJob
## Runs on worker threads: turns a square of the world into mesh arrays and placements.

const N := 33  # vertices per side at every level of detail

static func tile(w: WorldGen, x0: float, z0: float, size: int) -> Dictionary:
	var step := size / float(N - 1)
	var g := w.height_grid(x0 - step, z0 - step, step, N + 2)
	var cl := _climate_grid(w, x0, z0, size)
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
			col[o] = WorldGen.ground_color(_lerp_grid(cl, i / float(N - 1), j / float(N - 1)), h, n.y)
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
	if size <= 256:
		var props := {}  # kind -> [[key, Transform3D]]
		var n := size / Cfg.CHUNK
		var c := Vector2i(floori(x0 / Cfg.CHUNK), floori(z0 / Cfg.CHUNK))
		for j in n:
			for i in n:
				for p: Dictionary in w.nodes(c.x + i, c.y + j):
					if size > 128 and p.kind in ["berry", "mushroom", "flax"]:
						continue
					var bs := Basis(Vector3.UP, p.rot).scaled(Vector3.ONE * p.s)
					props.get_or_add(p.kind, []).append(["%d,%d,%d" % [c.x + i, c.y + j, p.i], Transform3D(bs, Vector3(p.x - x0, p.y - 0.05, p.z - z0))])
		out["props"] = props
	return out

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
const G := 17

## A 32 m patch of grass: a MultiMesh buffer (12 transform floats and 4 colour floats each).
static func grass(w: WorldGen, x0: float, z0: float, count: int) -> PackedFloat32Array:
	var g := w.height_grid(x0, z0, 2.0, G)
	var cl := _climate_grid(w, x0, z0, PATCH)
	var lms := w.landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0))
	var buf := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = w.hash2(int(x0), int(z0), 55)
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
		var h := lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)
		var sx := (b - a) * 0.5
		var sz := (c - a) * 0.5
		var ny := 1.0 / sqrt(1.0 + sx * sx + sz * sz)
		if h < 1.8 or ny < 0.80:
			continue
		var x := x0 + u * PATCH
		var z := z0 + t * PATCH
		var bare := false
		for lm: Dictionary in lms:
			var r: float = lm.r * (0.62 if lm.type in ["ruins", "camp"] else 0.9 if lm.type == "tower" else 0.75)
			if absf(x - lm.x) < r and absf(z - lm.z) < r:
				bare = true
		if bare:
			continue
		var ck := _lerp_grid(cl, u, t)
		var cold := ck.x - maxf(h - 40.0, 0.0) / 120.0
		var lush := 1.0 - smoothstep(0.26, 0.40, ck.x) * smoothstep(0.18, 0.05, ck.y)
		lush *= 1.0 - smoothstep(-0.36, -0.48, cold)
		if roll > lush:
			continue
		# meadows ripple between short turf and tall grass
		var s := 0.55 + 0.4 * roll + 0.55 * maxf(0.0, sin(x * 0.11) * sin(z * 0.13 + 1.0))
		var col := WorldGen.ground_color(ck, h, ny)
		if n % 9 == 0:  # dry stalks among the green
			col = col.lerp(Color(0.80, 0.74, 0.42), 0.45)
		var cs := cos(turn) * s
		var sn := sin(turn) * s
		buf.append_array([cs, 0.0, sn, u * PATCH, 0.0, s, 0.0, h - 0.04, -sn, 0.0, cs, t * PATCH, col.r, col.g, col.b, 1.0])
	return buf
