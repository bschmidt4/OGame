class_name WorldGen
## The world as a pure function of (seed, x, z). Clients and servers run the same code,
## so terrain is never sent or stored: only what players change is.
## Uses 64-bit integer lattice noise, so it stays exact far beyond where 32-bit noise breaks up.

enum { MEADOW, FOREST, AUTUMN, DESERT, SNOW }
const BIOME_NAMES := ["Greenreach Meadows", "Mosswood", "Emberleaf Hills", "Sunscour Desert", "Palewind Heights"]

const K1 := 0x1E3779B97F4A7C15
const K2 := 0x3F58476D1CE4E5B9
const K3 := 0x14D049BB133111EB
const M32 := 0xFFFFFFFF

var world_seed: int
var _dirs := PackedVector2Array()
var _lm := {}
var _lock := Mutex.new()

func _init(s := Cfg.SEED) -> void:
	world_seed = s
	for i in 32:
		_dirs.append(Vector2.from_angle(TAU * (i + 0.5) / 32.0))

## Non-negative 62-bit hash of a lattice point.
func hash2(x: int, z: int, salt: int) -> int:
	var h: int = x * K1 + z * K2 + (salt * 7919 + world_seed) * K3
	h = (h ^ ((h >> 32) & M32)) * K2
	h = (h ^ ((h >> 29) & M32)) * K3
	return (h ^ ((h >> 32) & M32)) & 0x3FFFFFFFFFFFFFFF

func rand01(x: int, z: int, salt: int) -> float:
	return float(hash2(x, z, salt) & 0xFFFFFF) / 16777216.0

func noise(x: float, z: float, w: float, salt: int) -> float:
	var u := x / w
	var v := z / w
	var ix := floori(u)
	var iz := floori(v)
	var fx := u - ix
	var fz := v - iz
	var g00 := _dirs[hash2(ix, iz, salt) & 31]
	var g10 := _dirs[hash2(ix + 1, iz, salt) & 31]
	var g01 := _dirs[hash2(ix, iz + 1, salt) & 31]
	var g11 := _dirs[hash2(ix + 1, iz + 1, salt) & 31]
	var sx := fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
	var sz := fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
	var a := g00.x * fx + g00.y * fz
	var b := g10.x * (fx - 1.0) + g10.y * fz
	var c := g01.x * fx + g01.y * (fz - 1.0)
	var d := g11.x * (fx - 1.0) + g11.y * (fz - 1.0)
	a += (b - a) * sx
	c += (d - c) * sx
	return (a + (c - a) * sz) * 1.5

## The same noise over an n*n grid, reusing lattice gradients (much faster than point calls).
func _noise_grid(x0: float, z0: float, step: float, n: int, w: float, salt: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * n)
	var ixs := PackedInt64Array()
	var fxs := PackedFloat64Array()
	var sxs := PackedFloat64Array()
	for i in n:
		var u := (x0 + i * step) / w
		var ix := floori(u)
		var f := u - ix
		ixs.append(ix)
		fxs.append(f)
		sxs.append(f * f * f * (f * (f * 6.0 - 15.0) + 10.0))
	var k := 0
	for j in n:
		var v := (z0 + j * step) / w
		var iz := floori(v)
		var fz := v - iz
		var sz := fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
		var last := ixs[0] - 1
		var g00 := Vector2.ZERO
		var g10 := Vector2.ZERO
		var g01 := Vector2.ZERO
		var g11 := Vector2.ZERO
		for i in n:
			var ix := ixs[i]
			if ix != last:
				last = ix
				g00 = _dirs[hash2(ix, iz, salt) & 31]
				g10 = _dirs[hash2(ix + 1, iz, salt) & 31]
				g01 = _dirs[hash2(ix, iz + 1, salt) & 31]
				g11 = _dirs[hash2(ix + 1, iz + 1, salt) & 31]
			var fx := fxs[i]
			var sx := sxs[i]
			var a := g00.x * fx + g00.y * fz
			var c := g01.x * fx + g01.y * (fz - 1.0)
			a += (g10.x * (fx - 1.0) + g10.y * fz - a) * sx
			c += (g11.x * (fx - 1.0) + g11.y * (fz - 1.0) - c) * sx
			out[k] = (a + (c - a) * sz) * 1.5
			k += 1
	return out

# name -> [wavelength, salt]; order matters to _shape()
const LAYERS := [[3200.0, 1], [1300.0, 2], [240.0, 3], [110.0, 4], [45.0, 5], [2100.0, 6], [640.0, 7], [290.0, 8], [90.0, 9], [900.0, 10]]

## Combines the noise layers into a height: rolling hills, ridged mountains, stepped plateaus.
func _shape(x: float, z: float, c1: float, c2: float, h1: float, h2: float, h3: float, m: float, r1: float, r2: float, r3: float, t: float) -> float:
	var base := 15.0 + (c1 + 0.5 * c2) * 34.0
	var dx := x - Cfg.SPAWN.x
	var dz := z - Cfg.SPAWN.y
	var home := exp(-(dx * dx + dz * dz) / 490000.0)
	base = lerpf(base, maxf(base, 24.0), home)
	var h := base + h1 * 10.0 + h2 * 4.0 + h3 * 1.2
	var mm := smoothstep(0.12, 0.6, m)
	if mm > 0.0:
		var a := 1.0 - absf(r1)
		var b := 1.0 - absf(r2)
		h += mm * (a * a * 110.0 + b * b * 35.0 + r3 * 8.0 - 20.0)
	var tm := smoothstep(0.1, 0.35, t)
	if tm > 0.0:
		var q := h / 16.0
		var f := floorf(q)
		h = lerpf(h, (f + smoothstep(0.35, 0.65, q - f)) * 16.0, tm)
	return h if h > 0.0 else h * 0.6

## Terrain before landmarks flatten their sites.
func raw_height(x: float, z: float) -> float:
	var v := PackedFloat32Array()
	for l: Array in LAYERS:
		v.append(noise(x, z, l[0], l[1]))
	return _shape(x, z, v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9])

func height(x: float, z: float) -> float:
	var h := raw_height(x, z)
	for lm: Dictionary in landmarks(Cfg.region_of(x, z)):
		h = _flatten(h, x, z, lm)
	return h

func _flatten(h: float, x: float, z: float, lm: Dictionary) -> float:
	var dx: float = x - lm.x
	var dz: float = z - lm.z
	var d2 := dx * dx + dz * dz
	var o: float = lm.r + 30.0
	if d2 >= o * o:
		return h
	return lerpf(lm.y, h, smoothstep(lm.r, o, sqrt(d2)))

## Heights on an n*n grid starting at (x0, z0).
func height_grid(x0: float, z0: float, step: float, n: int) -> PackedFloat32Array:
	var g: Array[PackedFloat32Array] = []
	for l: Array in LAYERS:
		g.append(_noise_grid(x0, z0, step, n, l[0], l[1]))
	var g0 := g[0]; var g1 := g[1]; var g2 := g[2]; var g3 := g[3]; var g4 := g[4]
	var g5 := g[5]; var g6 := g[6]; var g7 := g[7]; var g8 := g[8]; var g9 := g[9]
	var out := PackedFloat32Array()
	out.resize(n * n)
	var k := 0
	for j in n:
		var z := z0 + j * step
		for i in n:
			out[k] = _shape(x0 + i * step, z, g0[k], g1[k], g2[k], g3[k], g4[k], g5[k], g6[k], g7[k], g8[k], g9[k])
			k += 1
	var end := (n - 1) * step
	var ra := Cfg.region_of(x0, z0)
	var rb := Cfg.region_of(x0 + end, z0 + end)
	for rz in range(ra.y, rb.y + 1):
		for rx in range(ra.x, rb.x + 1):
			for lm: Dictionary in landmarks(Vector2i(rx, rz)):
				var o: float = lm.r + 30.0
				var i0 := maxi(0, floori((lm.x - o - x0) / step))
				var i1 := mini(n - 1, ceili((lm.x + o - x0) / step))
				var j0 := maxi(0, floori((lm.z - o - z0) / step))
				var j1 := mini(n - 1, ceili((lm.z + o - z0) / step))
				for j in range(j0, j1 + 1):
					for i in range(i0, i1 + 1):
						out[j * n + i] = _flatten(out[j * n + i], x0 + i * step, z0 + j * step, lm)
	return out

## (temperature, moisture), each about -1..1. Mild around the spawn.
func climate(x: float, z: float) -> Vector2:
	var dx := x - Cfg.SPAWN.x
	var dz := z - Cfg.SPAWN.y
	var away := 1.0 - exp(-(dx * dx + dz * dz) / 640000.0)
	return Vector2(noise(x, z, 3600.0, 21) + 0.3 * noise(x, z, 800.0, 22), noise(x, z, 2600.0, 23) + 0.4 * noise(x, z, 600.0, 24)) * away * 1.25

static func biome_from(c: Vector2, h: float) -> int:
	if c.x - maxf(h - 40.0, 0.0) / 120.0 < -0.5:
		return SNOW
	if c.x > 0.38 and c.y < 0.1:
		return DESERT
	if c.y > 0.22:
		return FOREST
	if c.x < -0.12 and c.y < 0.1:
		return AUTUMN
	return MEADOW

func biome(x: float, z: float) -> int:
	return biome_from(climate(x, z), height(x, z))

## Ground colour. ny is the surface normal's y (1 = flat).
static func ground_color(c: Vector2, h: float, ny: float) -> Color:
	var g := Color(0.46, 0.56, 0.28)
	g = g.lerp(Color(0.62, 0.62, 0.32), smoothstep(-0.05, -0.4, c.y) * 0.7)
	g = g.lerp(Color(0.25, 0.43, 0.24), smoothstep(0.1, 0.4, c.y))
	g = g.lerp(Color(0.64, 0.53, 0.25), smoothstep(-0.05, -0.2, c.x) * smoothstep(0.18, 0.05, c.y))
	g = g.lerp(Color(0.90, 0.76, 0.50), smoothstep(0.28, 0.42, c.x) * smoothstep(0.18, 0.05, c.y))
	g = g.lerp(Color(0.91, 0.94, 0.99), smoothstep(-0.38, -0.55, c.x - maxf(h - 40.0, 0.0) / 120.0))
	g = g.lerp(Color(0.89, 0.81, 0.60), smoothstep(2.6, 1.0, h))
	var rock := Color(0.56, 0.52, 0.47).lerp(Color(0.72, 0.52, 0.36), smoothstep(0.28, 0.42, c.x))
	return g.lerp(rock, smoothstep(0.80, 0.62, ny))

## Landmark sites of a region: [{q, type, x, z, y, r, seed}]. Always well inside the region,
## so every puzzle and dungeon belongs to exactly one server.
func landmarks(r: Vector2i) -> Array:
	_lock.lock()
	var hit: Variant = _lm.get(r)
	_lock.unlock()
	if hit != null:
		return hit
	var out := []
	for q in 4:
		var s := hash2(r.x * 2 + (q & 1), r.y * 2 + (q >> 1), 77)
		var x := float(r.x) * Cfg.REGION + (q & 1) * 256 + 80 + float((s >> 8) % 96)
		var z := float(r.y) * Cfg.REGION + (q >> 1) * 256 + 80 + float((s >> 20) % 96)
		var type: String = ["", "ruins", "stones", "camp", "vault", "camp", "ruins", "stones"][(s >> 32) & 7]
		# at most one tower, in about half of all regions
		if q == (hash2(r.x, r.y, 78) & 7):
			type = "tower"
		if r == Vector2i.ZERO:
			type = ["stones", "vault", "tower", "camp"][q]
		if type == "":
			continue
		var y := raw_height(x, z)
		if y < 2.5:
			continue
		out.append({"q": q, "type": type, "x": x, "z": z, "y": snappedf(y, 0.5), "r": {"ruins": 24.0, "stones": 13.0, "camp": 17.0, "vault": 32.0, "tower": 10.0}[type], "seed": s})
	_lock.lock()
	if _lm.size() > 4000:
		_lm.clear()
	_lm[r] = out
	_lock.unlock()
	return out

## Harvestable things in a chunk: [{i, kind, x, y, z, rot, s}]. Index i is stable.
func nodes(cx: int, cz: int) -> Array:
	var out := []
	var x0 := float(cx) * Cfg.CHUNK
	var z0 := float(cz) * Cfg.CHUNK
	var lms := landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0))
	var cl := climate(x0 + 32.0, z0 + 32.0)
	# groves and clearings, so trees gather instead of spreading evenly
	for j in 8:
		for i in 8:
			var gx := cx * 8 + i
			var gz := cz * 8 + j
			var s := hash2(gx, gz, 31)
			var p := float(s & 0xFFFF) / 65536.0
			if p > 0.62:
				continue
			var x := x0 + i * 8 + 1.0 + float((s >> 16) & 0xFF) / 255.0 * 6.0
			var z := z0 + j * 8 + 1.0 + float((s >> 24) & 0xFF) / 255.0 * 6.0
			var clear := false
			for lm: Dictionary in lms:
				if Vector2(x - lm.x, z - lm.z).length_squared() < (lm.r + 3.0) * (lm.r + 3.0):
					clear = true
			if clear or Vector2(x - Cfg.SPAWN.x, z - Cfg.SPAWN.y).length_squared() < 64.0:
				continue
			var grove := noise(x, z, 95.0, 33)
			var kind := ""
			var u := float((s >> 32) & 0xFFFF) / 65536.0
			var h := height(x, z)
			if h < 1.2:
				continue
			var b := biome_from(cl, h)
			var tree_p: float = [0.16, 0.62, 0.34, 0.05, 0.26][b] + grove * 0.45
			if u < tree_p:
				kind = ["oak", "oak", "maple", "cactus", "pine"][b]
				if b == FOREST and (s >> 50) & 3 == 0:
					kind = "pine"
			elif u < tree_p + 0.07:
				kind = "rock"
			elif u < tree_p + (0.115 if h > 45.0 or b >= DESERT else 0.085):
				kind = "ore"
			elif u > 0.93:
				kind = "berry" if b != DESERT else ""
			elif u > 0.86:
				kind = "mushroom" if b == FOREST or b == AUTUMN else "flax"
			if kind == "":
				continue
			var slope := absf(height(x + 1.5, z) - h) + absf(height(x, z + 1.5) - h)
			if slope > 2.0 and kind != "ore" and kind != "rock":
				continue
			out.append({"i": j * 8 + i, "kind": kind, "x": x, "y": h, "z": z, "rot": float((s >> 40) & 0xFF) / 255.0 * TAU, "s": 0.8 + float((s >> 48) & 0xFF) / 255.0 * 0.5})
	return out
