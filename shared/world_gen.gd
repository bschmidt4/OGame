class_name WorldGen
## The world as a pure function of (seed, x, z). Clients and servers run the same code,
## so terrain is never sent or stored: only what players change is.
## Uses 64-bit integer lattice noise, so it stays exact far beyond where 32-bit noise breaks up.

enum { MEADOW, FOREST, AUTUMN, DESERT, SNOW, ASH, GLOAM, FEN, BLOSSOM }
const BIOME_NAMES := ["Greenreach Meadows", "Mosswood", "Emberleaf Hills", "Sunscour Desert", "Palewind Heights", "Cinderreach", "Gloamhollow", "The Drowned Fens", "Petalfall Terraces"]

const K1 := 0x1E3779B97F4A7C15
const K2 := 0x3F58476D1CE4E5B9
const K3 := 0x14D049BB133111EB
const M32 := 0xFFFFFFFF

var world_seed: int
var _dirs := PackedVector2Array()
var _lm := {}
var rivers := Rivers.new()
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

# [wavelength, salt]; order matters to _shape()
const LAYERS := [[3200.0, 1], [1300.0, 2], [270.0, 3], [110.0, 4], [38.0, 5], [2100.0, 6], [820.0, 7], [310.0, 8], [120.0, 9], [640.0, 10], [170.0, 11], [1500.0, 12], [19.0, 13],
	[3600.0, 21], [800.0, 22], [2600.0, 23], [600.0, 24]]

## Combines the noise layers into a height: rolling meadows, sheer escarpments with grassy
## tops, and jagged ranges. v holds one value per layer.
func _shape(x: float, z: float, v: PackedFloat32Array, octaves := 3, bumps := true) -> float:
	var dx := x - Cfg.SPAWN.x
	var dz := z - Cfg.SPAWN.y
	var d2 := dx * dx + dz * dz
	var base := 14.0 + (v[0] + 0.5 * v[1]) * 36.0
	base = lerpf(base, maxf(base, 15.0), exp(-d2 / 640000.0))
	var c := _climate(d2, v[13], v[14], v[15], v[16])
	var sand := sandy(c)
	var ash := ashen(c)
	var calm := 1.0 - 0.7 * sand
	var h := base
	if bumps:  # downs in one country, nearly level fields in the next
		var hilly := smoothstep(-0.30, 0.35, v[1] * 0.5 - v[11]) * (1.0 - exp(-d2 / 250000.0)) * calm
		h += v[2] * (10.0 + 24.0 * hilly) + (v[3] * (4.5 + 7.0 * hilly) + v[4] * 0.8) * calm
	if sand > 0.0 and bumps:  # dunes: long crests, steeper on the lee side
		var crest := 1.0 - absf(v[8] * 0.9 + v[10] * 1.1 + v[3] * 0.25)
		h += sand * crest * crest * crest * 9.0

	# escarpments: the same step is a cliff in one place and a walkable ramp further along
	var q := v[9] + v[10] * 0.24 + v[4] * 0.035 + 0.62 * exp(-d2 / 26000.0)
	if q > 0.06:
		var width := lerpf(0.05, 0.42, smoothstep(0.02, 0.42, v[2]))
		width = lerpf(width, 0.05, sand)  # desert steps stand as sheer mesas
		var lift := lerpf(15.0, 44.0, smoothstep(-0.35, 0.5, v[11])) * (1.0 + 0.5 * sand)
		var s1 := smoothstep(0.06, 0.06 + width, q)
		var s2 := smoothstep(0.38, 0.38 + width * 0.8, q)
		var upper := 0.75 * (1.0 - exp(-d2 / 40000.0))
		h += s1 * lift + s2 * lift * upper
		var sheer := smoothstep(0.13, 0.06, width)
		if sheer > 0.0 and bumps:
			var face := s1 * (1.0 - s1) + s2 * (1.0 - s2) * upper
			# buttresses and gullies, only on the face itself
			h += face * (v[12] * 5.0 + v[4] * 6.0) * 4.0 * sheer
			# hard beds stand out as ledges: somewhere to rest halfway up
			var y := (s1 if s2 <= 0.0 else s2 * upper) * lift
			var bed := y / 7.5 + v[4] * 0.5 + v[10] * 0.8
			var f := bed - floorf(bed)
			h += (smoothstep(0.30, 0.86, f) - f) * 7.5 * minf(face * 7.0, 1.0) * sheer * smoothstep(-0.30, 0.15, v[3] + v[10] * 0.5)

	# mountains; a range always rises north-west of the starting valley
	var m := v[5]
	if d2 < 1.6e7:
		var d := sqrt(d2)
		m += 0.75 * smoothstep(800.0, 1500.0, d) * (1.0 - smoothstep(2600.0, 3900.0, d)) * smoothstep(0.1, 0.75, (-dx * 0.62 - dz * 0.78) / maxf(d, 1.0))
	var mm := smoothstep(0.12, 0.62, m)
	if mm > 0.0:
		# ridgelines bend with the finer noise, and rise and fall into separate peaks
		var a := 1.0 - minf(absf(v[6] + v[7] * 0.42 + v[8] * 0.16) * 1.35, 1.0)
		var b := 1.0 - minf(absf(v[7] + v[8] * 0.35) * 1.4, 1.0)
		var peak := lerpf(0.35, 1.25, smoothstep(-0.45, 0.5, v[9] + v[10] * 0.4))
		h += mm * (a * a * a * 200.0 * peak + b * b * (18.0 + 75.0 * a * peak) + v[8] * 7.0 + v[12] * 1.2 - 22.0)
		if octaves > 0:  # which way water would run: the slope of the two ridge terms above
			var n6 := _slope(x, z, 820.0, 7)
			var n7 := _slope(x, z, 310.0, 8)
			var ca := (v[6] + v[7] * 0.42 + v[8] * 0.16) * 26.0
			var cb := (v[7] + v[8] * 0.35) * 26.0
			var ga := (n6 + n7 * 0.42) * (-600.0 * peak * a * a * 1.35 * clampf(ca, -1.0, 1.0))
			var gb := n7 * (-2.0 * b * (18.0 + 75.0 * a * peak) * 1.4 * clampf(cb, -1.0, 1.0))
			# the slope turns over on a crest, and gullies that followed it round would be razors: they end short of it
			var sa := -600.0 * peak * a * a * 1.35 * (n6 + n7 * 0.42).length()
			var sb := -2.0 * b * (18.0 + 75.0 * a * peak) * 1.4 * n7.length()
			var whole := minf(sa + sb, -0.001)
			var crest := maxf(sa / whole * smoothstep(1.3, 0.5, absf(ca)), sb / whole * smoothstep(1.3, 0.5, absf(cb)))
			crest = maxf(crest, smoothstep(0.45, 0.1, (ga + gb).length() / maxf(ga.length() + gb.length(), 0.001)))  # or two slopes cancel out
			h += mm * lerpf(_erode(x, z, ga + gb, octaves), -9.0 * smoothstep(0.10, 0.75, -whole), smoothstep(0.1, 0.8, crest))
	var steps := blooming(c)
	if steps > 0.0 and bumps:  # terraces: broad treads, short banks, and edges that wander
		var tread := 5.5
		var u := (h + v[3] * 3.0 + v[4] * 0.8) / tread
		var f := u - floorf(u)
		h += (smoothstep(0.76, 0.98, f) - f + 0.13) * tread * steps
	var fen := fenny(c)
	if fen > 0.0:  # sunk to the sea, with slow channels winding through; high ground stands out as islands
		var bog := 0.45
		if bumps:
			bog += v[10] * 1.9 + v[3] * 1.5 + v[4] * 1.1
			bog = maxf(bog, -1.5) - 2.6 * smoothstep(0.10, 0.02, absf(v[7] + v[8] * 0.45 + v[10] * 0.12))
		h = lerpf(h, bog + maxf(h - 26.0, 0.0), fen)
	if ash > 0.0:  # scorched highland, with basins of fire that never reach its rim
		h = lerpf(h, maxf(h, Cfg.LAVA + 7.0 + v[3] * 3.0) + absf(v[8]) * 9.0 + absf(v[4]) * 2.5, smoothstep(0.0, 0.5, ash))
		h = lerpf(h, Cfg.LAVA - 3.0, smoothstep(0.55, 0.95, ash) * smoothstep(0.05, 0.17, v[7] + v[8] * 0.35 + v[4] * 0.04))
	return h if h > 0.0 else h * 0.6

## Gradient of noise(x, z, w, salt).
func _slope(x: float, z: float, w: float, salt: int) -> Vector2:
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
	var tx := 30.0 * fx * fx * (fx * (fx - 2.0) + 1.0)
	var tz := 30.0 * fz * fz * (fz * (fz - 2.0) + 1.0)
	var a := g00.x * fx + g00.y * fz
	var b := g10.x * (fx - 1.0) + g10.y * fz
	var c := g01.x * fx + g01.y * (fz - 1.0)
	var d := g11.x * (fx - 1.0) + g11.y * (fz - 1.0)
	var lo := g00.lerp(g10, sx)
	var g := lo.lerp(g01.lerp(g11, sx), sz)
	g.x += lerpf(b - a, d - c, sz) * tx
	g.y += (lerpf(c, d, sx) - lerpf(a, b, sx)) * tz
	return g * (1.5 / w)

## Branching gullies without simulating water: stripes that run down the slope g, each octave
## following the slope left by the one before. Every point stands alone, so tiles always meet.
## (The idea is Clay John's and Rune Skovbo Johansen's; this is our own code.)
func _erode(x: float, z: float, g: Vector2, octaves: int) -> float:
	var out := 0.0
	var wave := 128.0
	var amp := 21.0
	for o in octaves:
		var steep := g.length()
		if steep < 0.02:
			break
		var t := Vector2(-g.y, g.x) / steep
		var cell := wave * 1.15
		var u := x / cell
		var v := z / cell
		var ix := floori(u)
		var iz := floori(v)
		var fx := u - ix
		var fz := v - iz
		var sx := fx * fx * (3.0 - 2.0 * fx)
		var sz := fz * fz * (3.0 - 2.0 * fz)
		var c := 0.0
		var s := 0.0
		for k in 4:  # the four nearest cells, each with its own straight stripes
			var i := k & 1
			var j := k >> 1
			var hs := hash2(ix + i, iz + j, 91 + o)
			var px := (fx - i + float(hs & 0xFF) / 255.0 - 0.5) * cell
			var pz := (fz - j + float((hs >> 8) & 0xFF) / 255.0 - 0.5) * cell
			var ph := (px * t.x + pz * t.y) * TAU / wave
			var w := (sx if i else 1.0 - sx) * (sz if j else 1.0 - sz)
			c += cos(ph) * w
			s += sin(ph) * w
		var r := maxf(sqrt(c * c + s * s), 0.4)
		c /= r
		s /= r
		var m := smoothstep(0.10, 0.75, steep)
		# sharp crests between broad, rounded gullies
		out += amp * m * (0.55 - 1.5 * sqrt(maxf(0.5 - 0.5 * c, 0.0004)))
		g += t * (signf(-s) * minf(absf(s) * 2.0, 1.0) * m * amp / wave * 2.2)
		wave *= 0.5
		amp *= 0.5
	return out

static func _climate(d2: float, a: float, b: float, c: float, d: float) -> Vector2:
	return Vector2(a + 0.3 * b, c + 0.4 * d) * (1.0 - exp(-d2 / 640000.0)) * 1.25

## How strongly each of the stranger lands shows here, 0..1.
static func sandy(c: Vector2) -> float:
	return smoothstep(0.24, 0.36, c.x) * smoothstep(0.16, 0.04, c.y)

static func ashen(c: Vector2) -> float:
	return smoothstep(0.24, 0.36, c.x) * smoothstep(0.02, 0.16, c.y)

static func gloaming(c: Vector2) -> float:
	return smoothstep(0.36, 0.46, c.y) * smoothstep(0.02, -0.06, c.x) * smoothstep(-0.42, -0.32, c.x)

## Warm and wet: ground that sinks to the level of the sea.
static func fenny(c: Vector2) -> float:
	return smoothstep(0.10, 0.20, c.y) * smoothstep(0.02, 0.09, c.x) * smoothstep(0.26, 0.21, c.x)

## Mild and dry: hillsides in steps, under cherry trees.
static func blooming(c: Vector2) -> float:
	return smoothstep(-0.14, -0.24, c.y) * smoothstep(-0.18, -0.10, c.x) * smoothstep(0.26, 0.18, c.x)

func _layers(x: float, z: float) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	for l: Array in LAYERS:
		v.append(noise(x, z, l[0], l[1]))
	return v

## The land as it was before water ran over it, and just its broad lie without hills or gullies.
func uncut(x: float, z: float) -> float:
	return _shape(x, z, _layers(x, z))

func broad(x: float, z: float) -> float:
	return _shape(x, z, _layers(x, z), 0, false)

static func _wide(v7: float) -> float:
	return smoothstep(-0.35, 0.30, v7)

## Terrain before landmarks flatten their sites.
func raw_height(x: float, z: float) -> float:
	var v := _layers(x, z)
	var h := _shape(x, z, v)
	var r := rivers.at(self, x, z)
	return Rivers.carve(h, r[0], r[1], _wide(v[7])) if r[0] < Rivers.REACH else h

## Level of the water over a point: a river or lake if there is one, else the sea.
func water(x: float, z: float) -> float:
	var r := rivers.at(self, x, z)
	return maxf(r[1], Cfg.WATER) if r[0] < 1.5 else Cfg.WATER

func height(x: float, z: float) -> float:
	var h := raw_height(x, z)
	for lm: Dictionary in landmarks(Cfg.region_of(x, z)):
		h = _flatten(h, x, z, lm)
	return h

## Cut and fill: level under the building, then banks that steepen away from it until they meet the land.
## Ground that never strays outside those banks is left just as it was, so the edge of the works follows
## the lie of the land and not a circle.
func _flatten(h: float, x: float, z: float, lm: Dictionary) -> float:
	var dx: float = x - lm.x
	var dz: float = z - lm.z
	var d2 := dx * dx + dz * dz
	var rad: float = lm.r if not lm.way else WAY_R
	var o := rad + APRON
	if d2 >= o * o:
		return h
	var f: Vector3 = FOOT[lm.type] if not lm.way else WAY_FOOT
	var qx := maxf(absf(dx) - f.x + f.z, 0.0)
	var qz := maxf(absf(dz) - f.y + f.z, 0.0)
	var d := sqrt(qx * qx + qz * qz) - f.z  # from the edge of the floor, which is a box with round corners
	if d <= 0.0:
		return lm.y
	var e := d * (1.0 - noise(x, z, 34.0, 71) * 0.45)
	var bank := 0.14 * e + 0.034 * e * e
	var off: float = h - lm.y
	var a := absf(off)
	var k := bank * 1.0  # rounds the shoulder where bank and land meet
	var s := maxf(k - absf(a - bank), 0.0)
	var cut: float = lm.y + signf(off) * maxf(minf(a, bank) - (s * s / (4.0 * k) if k > 0.0 else 0.0), 0.0)
	var out := lerpf(cut, h, smoothstep(rad + APRON * 0.35, o, sqrt(d2)))
	return out if not lm.way else lerpf(lm.y, out, smoothstep(FOOT.stones.x, FOOT.stones.x + 6.0, sqrt(d2)))

## Heights on an n*n grid starting at (x0, z0). wet receives the rivers there, if any: see Rivers.grid.
func height_grid(x0: float, z0: float, step: float, n: int, wet: Array = []) -> PackedFloat32Array:
	var g: Array[PackedFloat32Array] = []
	for l: Array in LAYERS:
		g.append(_noise_grid(x0, z0, step, n, l[0], l[1]))
	var count := g.size()
	var octaves := 3 if step < 12.0 else 2 if step < 24.0 else 1
	var v := PackedFloat32Array()
	v.resize(count)
	var out := PackedFloat32Array()
	out.resize(n * n)
	var k := 0
	for j in n:
		var z := z0 + j * step
		for i in n:
			for l in count:
				v[l] = g[l][k]
			out[k] = _shape(x0 + i * step, z, v, octaves)
			k += 1
	var end := (n - 1) * step
	var segs := rivers.segments(self, x0, z0, x0 + end, z0 + end)
	if segs:
		var r := Rivers.grid(segs, x0, z0, step, n)
		var e := r[0]
		var broader := maxf(step - 4.0, 0.0) * 0.5  # far off, keep channels wide enough to see
		for q in n * n:
			if e[q] < Rivers.REACH:
				e[q] -= broader
				out[q] = Rivers.carve(out[q], e[q], r[1][q], _wide(g[7][q]))
		wet.append_array(r)
	var ra := Cfg.region_of(x0, z0)
	var rb := Cfg.region_of(x0 + end, z0 + end)
	for rz in range(ra.y, rb.y + 1):
		for rx in range(ra.x, rb.x + 1):
			for lm: Dictionary in landmarks(Vector2i(rx, rz)):
				var o: float = lm.r + APRON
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
	return _climate(dx * dx + dz * dz, noise(x, z, 3600.0, 21), noise(x, z, 800.0, 22), noise(x, z, 2600.0, 23), noise(x, z, 600.0, 24))

static func biome_from(c: Vector2, h: float) -> int:
	if c.x - maxf(h - 60.0, 0.0) / 150.0 < -0.48:
		return SNOW
	if c.x > 0.30:
		return DESERT if c.y < 0.1 else ASH
	if gloaming(c) > 0.5:
		return GLOAM
	if fenny(c) > 0.5:
		return FEN
	if blooming(c) > 0.5:
		return BLOSSOM
	if c.y > 0.22:
		return FOREST
	if c.x < -0.12 and c.y < 0.1:
		return AUTUMN
	return MEADOW

## True where (x, y, z) touches one of the fire lakes.
func in_lava(x: float, y: float, z: float) -> bool:
	return y < Cfg.LAVA + 0.1 and y > Cfg.LAVA - 6.0 and ashen(climate(x, z)) > 0.5

func biome(x: float, z: float) -> int:
	return biome_from(climate(x, z), height(x, z))

## Colour of the ground cover. dirt is 0..1; bare rock is the terrain shader's job.
static func ground_color(c: Vector2, h: float, dirt := 0.0) -> Color:
	var g := Color(0.44, 0.59, 0.21)
	g = g.lerp(Color(0.63, 0.67, 0.27), smoothstep(-0.05, -0.4, c.y) * 0.75)
	g = g.lerp(Color(0.28, 0.48, 0.18), smoothstep(0.1, 0.4, c.y))
	g = g.lerp(Color(0.64, 0.55, 0.22), smoothstep(-0.05, -0.2, c.x) * smoothstep(0.18, 0.05, c.y))
	g = g.lerp(Color(0.12, 0.42, 0.33), gloaming(c))
	g = g.lerp(Color(0.56, 0.68, 0.30), blooming(c) * 0.8)
	var fen := fenny(c)
	g = g.lerp(Color(0.33, 0.43, 0.15), fen)
	g = g.lerp(Color(0.78, 0.61, 0.36).lerp(Color(0.34, 0.28, 0.17), fen), dirt * 0.85)
	g = g.lerp(Color(0.84, 0.70, 0.50), sandy(c))
	g = g.lerp(Color(0.40, 0.33, 0.27), ashen(c))
	g = g.lerp(Color(0.87, 0.89, 0.97), snowiness(c, h))
	g = g.lerp(Color(0.88, 0.81, 0.62), smoothstep(2.6, 1.0, h) * (1.0 - fen))
	return g.lerp(Color(0.24, 0.22, 0.13), smoothstep(0.35, -0.25, h) * fen)  # black mud at the waterline

## Bare sandy earth where a grassy slope is nearly too steep to hold turf.
static func scree(ny: float, dirt: float) -> float:
	return smoothstep(0.93, 0.86, ny) * (0.45 + dirt * 0.55)

static func snowiness(c: Vector2, h: float) -> float:
	return smoothstep(-0.38, -0.55, c.x - maxf(h - 60.0, 0.0) / 150.0)

## Which rock lies underneath: 0 blue ice, 0.25 teal, 0.5 grey stone, 0.75 scorched, 1 red sandstone.
static func rock_kind(c: Vector2, h: float) -> float:
	var k := 0.5 - 0.25 * gloaming(c) + 0.25 * ashen(c) + 0.5 * sandy(c)
	return k * smoothstep(-0.60, -0.42, c.x - maxf(h - 60.0, 0.0) / 230.0)

const APRON := 30.0  ## how far the earthworks round a site may reach
## Level ground a site needs: half its width and depth, and how round the corners are.
const FOOT := {"ruins": Vector3(22, 22, 22), "stones": Vector3(12, 12, 12), "camp": Vector3(15, 15, 15), "vault": Vector3(24.8, 26.8, 4), "abbey": Vector3(11.8, 35, 5), "rampart": Vector3(34, 34, 34), "mural": Vector3(14, 18, 8), "court": Vector3(33, 33, 33), "lair": Vector3(29, 29, 29)}
const SITE_R := {"ruins": 24.0, "stones": 13.0, "camp": 17.0, "vault": 32.0, "abbey": 34.0, "rampart": 35.0, "mural": 19.0, "court": 36.0, "lair": 31.0}

## Circles in a way_slot stand where towers once did, on narrower earthworks. Those are kept as they were
## from where people may build outwards, so that no saved house floats; the ring is levelled within them.
const WAY_R := 10.0
const WAY_FOOT := Vector3(8, 8, 3)

## Which quarter of a region is kept for a stone circle; about half of all regions have one there.
func way_slot(r: Vector2i) -> int:
	return 2 if r == Vector2i.ZERO else hash2(r.x, r.y, 78) & 7

## Landmark sites of a region: [{q, type, x, z, y, r, way, seed}]. Always well inside the region,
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
		var type: String = ["", "ruins", "ruins", "stones", "stones", "camp", "camp", "camp", "vault", "vault", "abbey", "rampart", "rampart", "mural", "court", "lair"][(s >> 32) % 16]
		if r == Vector2i.ZERO:
			type = ["abbey", "vault", "", "camp"][q]
		var way := q == way_slot(r)
		if way:
			type = "stones"
		if type == "":
			continue
		var c := climate(x, z)
		if type in ["ruins", "stones"] and not way and gloaming(c) > 0.5:
			type = "mural"
		if type == "lair" and (sandy(c) > 0.3 or ashen(c) > 0.3 or fenny(c) > 0.3):  # it keeps to cold and temperate land
			type = "court"
		# sit at the average height of the ground, and keep off cliffs
		var rad: float = SITE_R[type] if not way else WAY_R
		var y := raw_height(x, z)
		var low := y
		var high := y
		for k in 8:
			var a := TAU * k / 8.0
			var e := raw_height(x + cos(a) * rad, z + sin(a) * rad)
			y += e
			low = minf(low, e)
			high = maxf(high, e)
		y /= 9.0
		if fenny(c) > 0.5 and y < 3.0 and high < 9.0:  # built up on a mound, out of the wet
			y = 2.6
		if r != Vector2i.ZERO and rivers.at(self, x, z)[0] < rad + 26.0:  # keep clear of water
			continue
		if ashen(c) > 0.4 and low < Cfg.LAVA + 1.5:
			continue
		if y < 2.5 or (high - low > 15.0 and r != Vector2i.ZERO):
			continue
		out.append({"q": q, "type": type, "x": x, "z": z, "y": snappedf(y, 0.5), "r": SITE_R[type], "way": way, "seed": s, "turf": ground_color(c, y), "rock": rock_kind(c, y)})
	_lock.lock()
	if _lm.size() > 4000:
		_lm.clear()
	_lm[r] = out
	_lock.unlock()
	return out

## The stone circle in quarter q of a region, or nothing.
func circle(r: Vector2i, q: int) -> Dictionary:
	for lm: Dictionary in landmarks(r):
		if lm.q == q and lm.type == "stones": return lm
	return {}

## Harvestable things in a chunk: [{i, kind, x, y, z, rot, s}]. Index i is stable.
func nodes(cx: int, cz: int) -> Array:
	var out := []
	var x0 := float(cx) * Cfg.CHUNK
	var z0 := float(cz) * Cfg.CHUNK
	var lms := landmarks(Cfg.region_of(x0 + 1.0, z0 + 1.0))
	var cl := climate(x0 + 32.0, z0 + 32.0)
	# groves and clearings: trees gather instead of spreading evenly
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
			var bank := rivers.at(self, x, z)[0]
			if bank < 2.0:  # nothing roots in the water, but stones stand in it
				if u < 0.24 and bank > -5.0:
					out.append({"i": j * 8 + i, "kind": "rock" if u < 0.13 else "boulder", "x": x, "y": height(x, z), "z": z, "rot": float((s >> 40) & 0xFF) / 255.0 * TAU, "s": 0.7 + float((s >> 48) & 0xFF) / 255.0 * 0.4})
				continue
			var h := height(x, z)
			var b := biome_from(cl, h)
			if h < (-1.1 if b == FEN else 1.2):
				continue
			if b == ASH and h < Cfg.LAVA + 0.8:
				continue
			var tree_p: float = [0.10, 0.60, 0.34, 0.05, 0.20, 0.09, 0.42, 0.40, 0.24][b] + grove * [0.5, 0.5, 0.5, 0.22, 0.5, 0.1, 0.5, 0.4, 0.6][b]
			if u < tree_p:
				kind = ["oak", "oak", "maple", "palm" if (s >> 52) & 3 else "cactus", "pine", "snag", "oak" if (s >> 52) & 1 else "glowcap", "cypress", "bamboo" if noise(x, z, 60.0, 34) > 0.16 else "cherry"][b]
				if b == FEN and h > 9.0:
					kind = "oak"
				if b == FOREST and (s >> 50) & 3 == 0 or b < DESERT and h > 62.0:
					kind = "pine"
			elif b == FEN and h < 9.0:  # no stone in a bog: what grows here is worth the trip
				kind = "bitterroot" if u > 0.90 and h > 0.1 else "mushroom" if u > 0.84 and h > 0.3 else "flax" if u > 0.78 and h > 0.3 else "rock" if u < tree_p + 0.02 and h > 0.3 else ""
			elif u < tree_p + 0.045:
				kind = "rock"
			elif u < tree_p + (0.16 if b == ASH else 0.07):
				kind = "dome" if b == DESERT else "boulder"
			elif u < tree_p + (0.115 if h > 45.0 or b >= DESERT and b < FEN else 0.085):
				kind = "ore"
			elif u > 0.93:
				kind = "berry" if b < DESERT or b in [SNOW, BLOSSOM] else ""
			elif u > 0.80 and u < 0.86 and (b < DESERT or b == BLOSSOM):
				kind = "shrub"
			elif u >= 0.86:
				kind = "mushroom" if b in [FOREST, AUTUMN, GLOAM] else "flax" if b != ASH else ""
			if kind == "":
				continue
			var slope := absf(height(x + 1.5, z) - h) + absf(height(x, z + 1.5) - h)
			if slope > 2.0 and kind not in ["ore", "rock", "boulder", "dome"] or slope > 4.5:
				continue
			out.append({"i": j * 8 + i, "kind": kind, "x": x, "y": h, "z": z, "rot": float((s >> 40) & 0xFF) / 255.0 * TAU, "s": 0.8 + float((s >> 48) & 0xFF) / 255.0 * 0.5})
	return out
