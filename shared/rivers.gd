class_name Rivers
## Rivers, lakes and falls, as pure functions of the land they cross. The world is covered by
## a jittered lattice of basins. Each one drains to its steepest lower neighbour, and water only
## ever falls along the way, so every server and client works out the same river from its own
## corner without knowing the rest. A basin with nowhere to go holds a lake.
## (Deriving rivers from a coarse sample of the land follows M. Davis, "Plate-Local River Generation".)

const CELL := 430.0
const REACH := 96.0   ## metres from the bank beyond which a river leaves the land alone
const NEED := 1.8      ## basins that must drain through one before it shows a river
const DEPTH := 3       ## how many basins upstream are counted
const SUNK := 6.5      ## how far below the broad lie of the land water runs
const SEA := -0.2      ## rivers dip just under the sea, so the two surfaces cross instead of meeting

## A segment: ax, az, bx, bz, water level at a and b, half width at a and b, churn at a and b.
const S := 10

var _nodes := {}
var _paths := {}
var _near := {}
var _lock := Mutex.new()

func _get_or(cache: Dictionary, k: Variant, make: Callable, cap: int) -> Variant:
	_lock.lock()
	var hit: Variant = cache.get(k)
	_lock.unlock()
	if hit != null:
		return hit
	hit = make.call()
	_lock.lock()
	if cache.size() > cap:
		cache.clear()
	cache[k] = hit
	_lock.unlock()
	return hit

# ---------------------------------------------------------------- which way water goes

## A basin: its lowest nearby point, slid downhill from a jittered start.
func node(w: WorldGen, v: Vector2i) -> Dictionary:
	return _get_or(_nodes, v, func() -> Dictionary:
		var s := w.hash2(v.x, v.y, 401)
		var x := (v.x + 0.5 + (float(s & 0xFFFF) / 65536.0 - 0.5) * 0.44) * CELL
		var z := (v.y + 0.5 + (float((s >> 16) & 0xFFFF) / 65536.0 - 0.5) * 0.44) * CELL
		var h := w.broad(x, z)
		for i in 3:
			var step := 38.0 - i * 9.0
			var best := Vector2.ZERO
			for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var e := w.broad(x + d.x * step, z + d.y * step)
				if e < h:
					h = e
					best = d
			x += best.x * step
			z += best.y * step
		var c := w.climate(x, z)
		return {"x": x, "z": z, "h": h, "ash": WorldGen.ashen(c) > 0.08, "rain": 1.0 - WorldGen.sandy(c)}, 60000)

## Neighbours a river may run to. Only one diagonal of each square is allowed, so none cross.
func _links(w: WorldGen, v: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [v + Vector2i(1, 0), v + Vector2i(-1, 0), v + Vector2i(0, 1), v + Vector2i(0, -1)]
	for d: Vector2i in [Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var q := Vector2i(mini(v.x, v.x + d.x), mini(v.y, v.y + d.y))
		if (w.hash2(q.x, q.y, 402) & 1 == 0) == (d.x == d.y):
			out.append(v + d)
	return out

## The basin this one drains into, or itself if it is a sink.
func flow(w: WorldGen, v: Vector2i) -> Vector2i:
	var n := node(w, v)
	if n.has("to"):
		return n.to
	var to := v
	if n.h > SUNK and not n.ash:
		var best := 0.0
		for u in _links(w, v):
			var m := node(w, u)
			if m.ash or m.h > n.h - 1.2:
				continue
			var fall: float = (n.h - m.h) / Vector2(n.x - m.x, n.z - m.z).length()
			if fall > best and WorldGen.ashen(w.climate((n.x + m.x) * 0.5, (n.z + m.z) * 0.5)) < 0.1:
				best = fall
				to = u
	n["to"] = to
	return to

## Rain gathered upstream, counted a few basins back.
func gather(w: WorldGen, v: Vector2i, depth := DEPTH) -> float:
	var n := node(w, v)
	if depth == DEPTH and n.has("sum"):
		return n.sum
	var sum: float = n.rain
	if depth > 0:
		for u in _links(w, v):
			if flow(w, u) == v:
				sum += gather(w, u, depth - 1)
	if depth == DEPTH:
		n["sum"] = sum
	return sum

static func _half(sum: float) -> float:
	return minf(1.8 + sqrt(sum) * 2.1, 11.0)

## Radius of the lake in a basin, or 0.
func _lake(w: WorldGen, v: Vector2i) -> float:
	var n := node(w, v)
	if n.h <= SUNK or n.ash or gather(w, v) < NEED:
		return 0.0
	var s := w.hash2(v.x, v.y, 403)
	if flow(w, v) == v:
		return 34.0 + float(s & 0xFF) / 255.0 * 34.0
	return 16.0 + float(s & 0xFF) / 255.0 * 16.0 if (s >> 8) % 6 == 0 else 0.0

static func _level(n: Dictionary) -> float:
	return n.h - SUNK + 0.3 if n.h > SUNK else SEA

# ---------------------------------------------------------------- one river, basin to basin

## Segments of the water leaving basin v (and of its lake), as S floats each.
func path(w: WorldGen, v: Vector2i) -> PackedFloat64Array:
	return _get_or(_paths, v, func() -> PackedFloat64Array: return _trace(w, v), 20000)

func _trace(w: WorldGen, v: Vector2i) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var sum := gather(w, v)
	if sum < NEED:
		return out
	var a := node(w, v)
	var la := _level(a)
	var ra := _lake(w, v)
	var spring := ra == 0.0 and not _links(w, v).any(func(u: Vector2i) -> bool: return flow(w, u) == v and gather(w, u) >= NEED)
	if spring:  # it wells up out of the ground, thin at first
		la = maxf(w.uncut(a.x, a.z) - 0.8, _level(node(w, flow(w, v))) + 0.4)
	if ra > 0.0:  # three overlapping rounds make a shore that is not a circle
		var s := w.hash2(v.x, v.y, 404)
		for i in 3:
			var d := Vector2.from_angle(float((s >> (i * 9)) & 0x1FF) / 511.0 * TAU) * ra * (0.0 if i == 0 else 0.55)
			var r := ra * (0.80 if i == 0 else 0.55)
			out.append_array([a.x + d.x, a.z + d.y, a.x + d.x, a.z + d.y, la, la, r, r, 0.0, 0.0])
	var to := flow(w, v)
	if to == v:
		return out
	var b := node(w, to)
	var lb := _level(b)
	var rb := _lake(w, to)
	# bend towards low ground on the way, then wander a little
	var p0 := Vector2(0, 0)
	var p4 := Vector2(b.x - a.x, b.z - a.z)
	var length := p4.length()
	var side := Vector2(-p4.y, p4.x) / length
	var ctl := [p0]
	for i in range(1, 4):
		var m := p4 * (i / 4.0)
		var best := 1e9
		var at := m
		for k in range(-2, 3):
			var q := m + side * (k * 26.0)
			var cost := w.broad(a.x + q.x, a.z + q.y) + absf(k) * 0.9
			if cost < best:
				best = cost
				at = q
		ctl.append(at)
	ctl.append(p4)
	var pts: Array[Vector2] = []
	for i in 4:
		var c0: Vector2 = ctl[maxi(i - 1, 0)]
		var c3: Vector2 = ctl[mini(i + 2, 4)]
		for k in 6:
			pts.append((ctl[i] as Vector2).cubic_interpolate(ctl[i + 1], c0, c3, k / 6.0))
	pts.append(p4)
	var n := pts.size()
	for i in range(1, n - 1):
		var env := sin(PI * i / (n - 1.0))
		pts[i] += side * env * (w.noise(a.x + pts[i].x, a.z + pts[i].y, 150.0, 405) * 26.0 + w.noise(a.x + pts[i].x, a.z + pts[i].y, 56.0, 406) * 9.0)
	# water keeps to the ground where it can, and never rises
	var hw0 := _half(sum) if not spring else 0.7
	var hw1 := _half(maxf(gather(w, to), sum))
	var lv := PackedFloat64Array()
	var l := la
	for i in n:
		var p := pts[i]
		if p.length() < ra or i == 0:
			l = la
		elif (p4 - p).length() < rb or i == n - 1:
			l = lb
		else:
			l = minf(l, maxf(w.uncut(a.x + p.x, a.z + p.y) - 1.3, lb))
		lv.append(l)
	for i in n - 1:
		if lv[i] <= SEA + 0.01 and lb < 0.0:  # out at sea already
			break
		var p := pts[i]
		var q := pts[i + 1]
		var r0 := lerpf(hw0, hw1, i / (n - 1.0))
		var r1 := lerpf(hw0, hw1, (i + 1) / (n - 1.0))
		var fall := lv[i] - lv[i + 1]
		var before := lv[i - 1] - lv[i] if i > 0 else 0.0
		var c0 := 0.0 if before < 2.4 else 1.0
		if before >= 2.4:  # a pool worn by the fall above
			r0 += minf(before * 0.22, 4.0)
		if fall < 2.4:
			var c := clampf(fall / p.distance_to(q) * 7.0, 0.0, 0.75)
			out.append_array([a.x + p.x, a.z + p.y, a.x + q.x, a.z + q.y, lv[i], lv[i + 1], r0, r1, maxf(c0, c), c])
		else:  # everything that would be a steep chute drops at once
			var at := 0.86
			var lip := p.lerp(q, at)
			var foot := q
			if q.distance_to(p) * (1.0 - at) > 2.6:
				lip = q - (q - p).normalized() * 2.6
			var r2 := r1 + minf(fall * 0.22, 4.0)
			out.append_array([a.x + p.x, a.z + p.y, a.x + lip.x, a.z + lip.y, lv[i], lv[i] - 0.15, r0, r1, c0, 0.35])
			out.append_array([a.x + lip.x, a.z + lip.y, a.x + foot.x, a.z + foot.y, lv[i] - 0.15, lv[i + 1], r1, r2, 1.0, 1.0])
	return out

# ---------------------------------------------------------------- asking about places

## Every segment that could touch the rectangle, REACH included.
func segments(w: WorldGen, x0: float, z0: float, x1: float, z1: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var m := REACH + 12.0
	for j in range(floori((z0 - m) / CELL - 1.6), floori((z1 + m) / CELL + 1.6) + 1):
		for i in range(floori((x0 - m) / CELL - 1.6), floori((x1 + m) / CELL + 1.6) + 1):
			var p := path(w, Vector2i(i, j))
			for k in range(0, p.size(), S):
				var r := m + maxf(p[k + 6], p[k + 7])
				if maxf(p[k], p[k + 2]) > x0 - r and minf(p[k], p[k + 2]) < x1 + r and maxf(p[k + 1], p[k + 3]) > z0 - r and minf(p[k + 1], p[k + 3]) < z1 + r:
					out.append_array(p.slice(k, k + S))
	return out

## The same for one 64 m chunk, remembered.
func near(w: WorldGen, x: float, z: float) -> PackedFloat64Array:
	var c := Vector2i(floori(x / 64.0), floori(z / 64.0))
	return _get_or(_near, c, func() -> PackedFloat64Array: return segments(w, c.x * 64.0, c.y * 64.0, c.x * 64.0 + 64.0, c.y * 64.0 + 64.0), 20000)

## [metres from the bank (negative in the water), water level, flow x, flow z, churn] at a point.
func at(w: WorldGen, x: float, z: float) -> PackedFloat64Array:
	var p := near(w, x, z)
	if p.is_empty():
		return PackedFloat64Array([1e6, 0.0, 0.0, 0.0, 0.0])
	var g := grid(p, x, z, 1.0, 1)
	return PackedFloat64Array([g[0][0], g[1][0], g[2][0], g[3][0], g[4][0]])

## [bank distance, level, flow x, flow z, churn], each over an n*n grid.
## Close rivers share their level by nearness, so banks and confluences have no seams.
static func grid(p: PackedFloat64Array, x0: float, z0: float, step: float, n: int) -> Array[PackedFloat32Array]:
	var e := PackedFloat32Array(); e.resize(n * n); e.fill(1e6)
	var lv := PackedFloat32Array(); lv.resize(n * n)
	var fx := PackedFloat32Array(); fx.resize(n * n)
	var fz := PackedFloat32Array(); fz.resize(n * n)
	var ch := PackedFloat32Array(); ch.resize(n * n)
	var sum := PackedFloat64Array(); sum.resize(n * n)
	for k in range(0, p.size(), S):
		var ax := p[k] - x0
		var az := p[k + 1] - z0
		var dx := p[k + 2] - p[k]
		var dz := p[k + 3] - p[k + 1]
		var la := p[k + 4]
		var dl := p[k + 5] - la
		var ra := p[k + 6]
		var dr := p[k + 7] - ra
		var ca := p[k + 8]
		var dc := p[k + 9] - ca
		var fall := ca >= 1.0 and p[k + 9] >= 1.0
		var d2 := dx * dx + dz * dz
		var inv := 1.0 / d2 if d2 > 0.0 else 0.0
		var len_ := sqrt(d2)
		var ux := dx / len_ if d2 > 0.0 else 0.0
		var uz := dz / len_ if d2 > 0.0 else 0.0
		var m := REACH + maxf(ra, ra + dr)
		var i0 := maxi(ceili((minf(ax, ax + dx) - m) / step), 0)
		var i1 := mini(floori((maxf(ax, ax + dx) + m) / step), n - 1)
		var j0 := maxi(ceili((minf(az, az + dz) - m) / step), 0)
		var j1 := mini(floori((maxf(az, az + dz) + m) / step), n - 1)
		for j in range(j0, j1 + 1):
			var pz := j * step - az
			var o := j * n
			for i in range(i0, i1 + 1):
				var px := i * step - ax
				var t := clampf((px * dx + pz * dz) * inv, 0.0, 1.0)
				var qx := px - dx * t
				var qz := pz - dz * t
				var d := sqrt(qx * qx + qz * qz) - ra - dr * t
				if d > REACH:
					continue
				var c := maxf(d, 0.0) + 0.6 if d2 == 0.0 else maxf(d + (ra + dr * t) * 0.9, 0.0) + 0.6
				var far := minf(1.0 - d / REACH, 1.0)  # nothing by the end of its reach, or the land would tear there
				c = far / (c * c)
				c *= c
				if fall and d > 0.0:  # a fall is over in a step: away from it, the water above and below decide
					c /= 1.0 + d * d
				var q := o + i
				if d < e[q]:
					e[q] = d
				sum[q] += c
				lv[q] += (la + dl * t) * c
				fx[q] += ux * c
				fz[q] += uz * c
				ch[q] += (ca + dc * t) * c
	for q in n * n:
		if sum[q] > 0.0:
			var s := 1.0 / sum[q]
			lv[q] *= s
			fx[q] *= s
			fz[q] *= s
			ch[q] *= s
	return [e, lv, fx, fz, ch]

## Ground height once a river has had its way with it. wide: 0 gorge .. 1 broad valley.
static func carve(h: float, e: float, l: float, wide: float) -> float:
	if e >= REACH:
		return h
	var firm := smoothstep(-0.2, 0.35, l)  # out at sea the bed is the sea's
	if e < 0.0:
		var bed := l - 3.4 * (1.0 - exp(e * 0.2))
		return lerpf(minf(h, bed), bed, firm)
	var lip := l + minf(e * 0.30, 0.55)
	var lo := lerpf(minf(h, lip), lip - maxf(e - 7.0, 0.0) * 0.22, firm)
	var k := e / lerpf(6.0, 15.0, wide)
	var hi := lip + e * 0.04 + k * k
	# the slopes behind the bank come back little by little, with their own spurs and gullies
	return lerpf(clampf(h, lo, maxf(hi, lo)), h, smoothstep(5.0, lerpf(58.0, REACH, wide), e))
