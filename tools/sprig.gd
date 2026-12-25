class_name Sprig
## One twig painted as it grows: every leaf drawn from the outline of its kind, with its veins, fold and
## curl, each a little above the last and throwing a small shadow on it. Lengths are in pixels of the
## finished picture; y runs down, and a twig enters at the bottom middle.
## Colours multiply the tint a tree gives its leaves, so white here is the tint itself.

const SS := 2        ## finer by this much while painting
const GOLD := 2.39996

var w: int
var h: int
var buf := PackedFloat32Array()  # premultiplied colour and cover, SS times finer
var tilt := PackedFloat32Array() # which way each thing faces, for the light: right and up, 0 straight at us
var rng := RandomNumberGenerator.new()
var leaves: Array = []  # waiting to be painted, the lowest first

func _init(wide: int, high: int, seed_: int) -> void:
	w = wide * SS
	h = high * SS
	buf.resize(w * h * 4)
	tilt.resize(w * h * 2)
	rng.seed = seed_

func _mix(i: int, c: Color, a: float, face := Vector2.ZERO) -> void:
	var o := i * 4
	tilt[i * 2] = lerpf(tilt[i * 2], face.x, a)
	tilt[i * 2 + 1] = lerpf(tilt[i * 2 + 1], -face.y, a)
	var k := 1.0 - a
	buf[o] = buf[o] * k + c.r * a
	buf[o + 1] = buf[o + 1] * k + c.g * a
	buf[o + 2] = buf[o + 2] * k + c.b * a
	buf[o + 3] = buf[o + 3] * k + a

## A tapering stem, needle or thread, rounded by light from the upper left.
func stroke(a: Vector2, b: Vector2, ra: float, rb: float, col: Color, face := Vector2.ZERO) -> void:
	a *= SS; b *= SS; ra *= SS; rb *= SS
	var d := b - a
	var l2 := maxf(d.length_squared(), 0.001)
	var n := Vector2(-d.y, d.x) / sqrt(l2)
	var side := signf(n.dot(Vector2(-0.5, -0.86)) + 0.001)
	var m := maxf(ra, rb) + 1.5
	for y in range(maxi(0, int(minf(a.y, b.y) - m)), mini(h - 1, int(maxf(a.y, b.y) + m)) + 1):
		for x in range(maxi(0, int(minf(a.x, b.x) - m)), mini(w - 1, int(maxf(a.x, b.x) + m)) + 1):
			var p := Vector2(x + 0.5, y + 0.5) - a
			var t := clampf(p.dot(d) / l2, 0.0, 1.0)
			var r := lerpf(ra, rb, t)
			var e := r + 0.5 - (p - d * t).length()
			if e <= 0.0: continue
			var s := clampf(p.dot(n) / maxf(r, 0.5) * side, -1.0, 1.0)
			_mix(y * w + x, col * (0.86 + 0.20 * s), minf(e, 1.0) * minf(1.0, r + 0.35), face)

func curve(pts: PackedVector2Array, ra: float, rb: float, col: Color) -> void:
	for i in pts.size() - 1:
		stroke(pts[i], pts[i + 1], lerpf(ra, rb, float(i) / (pts.size() - 1)), lerpf(ra, rb, (i + 1.0) / (pts.size() - 1)), col)

# ---------------------------------------------------------------- outlines

# half of a leaf with fingers, from the stalk (0, 0) round to the tip (0, 1)
const IVY := [Vector2(0.0, 0.03), Vector2(0.06, -0.09), Vector2(0.20, -0.16), Vector2(0.36, -0.12), Vector2(0.42, -0.03), Vector2(0.36, 0.08), Vector2(0.45, 0.14), Vector2(0.60, 0.29), Vector2(0.50, 0.36), Vector2(0.34, 0.38), Vector2(0.22, 0.46), Vector2(0.19, 0.60), Vector2(0.11, 0.80), Vector2(0.0, 1.0)]
const FINGERS := {"ivy": [[0.0, 0.95], [1.07, 0.62], [1.9, 0.36]]}  # veins: angle, length

static func _inside(poly: Array, x: float, y: float) -> bool:
	var hit := false
	var j := poly.size() - 1
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > y) != (b.y > y) and x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x: hit = not hit
		j = i
	return hit

## How light a leaf is at u along its midrib and v across (in lengths of the leaf), or -1 beyond its edge.
static func leaf_at(kind: String, u: float, v: float) -> float:
	var s := absf(v)
	match kind:
		"ivy":
			if not _inside(IVY, s, u): return -1.0
			var near := 1.0
			var from := 0.0
			for f: Array in FINGERS[kind]:
				var d := Vector2(sin(f[0]), cos(f[0]))
				var t := d.x * s + d.y * u
				if t < 0.0 or t > f[1]: continue
				var off := d.x * u - d.y * s
				var e := absf(off) + 0.02 * t
				if e < near: near = e; from = t + absf(off) * 0.9
			var vein := smoothstep(0.022, 0.006, near) * 0.42
			var rib := cos(from * 62.0)
			return 1.0 + vein + 0.022 * rib * smoothstep(0.02, 0.09, near) - 0.10 * smoothstep(0.05, 0.0, near - 0.022) * smoothstep(0.006, 0.022, near)
	if u <= 0.0 or u >= 1.0: return -1.0
	var half := 0.0
	var ribs := 7.0
	var lean := 0.55  # veins run forward as they go out
	match kind:
		"cane":  # bamboo: widest near the stalk, then a long taper
			ribs = 0.0
			half = 0.058 * pow(clampf(u * 9.0, 0.0, 1.0), 0.6) * pow(1.0 - u, 0.62) * 1.18
		"blade":  # a leaflet of a palm
			ribs = 0.0
			half = 0.034 * pow(clampf(u * 6.0, 0.0, 1.0), 0.5) * pow(1.0 - u, 0.5) * 1.2
	if s > half: return -1.0
	var mid := smoothstep(0.013, 0.005, s * (0.6 + 0.7 * u))
	if ribs == 0.0: return 1.0 + 0.16 * mid + 0.05 * cos(v / maxf(half, 0.001) * 9.0)
	var k := cos(TAU * ((u - lean * s) * ribs + 0.56))
	var fine := smoothstep(0.93, 0.995, k) * smoothstep(half, half * 0.55, s)
	return 1.0 + 0.24 * mid + 0.13 * fine - 0.07 * k * smoothstep(0.0, 0.05, s) - 0.07 * smoothstep(half * 0.72, half, s)

## Queues a leaf: at p, pointing along a, `size` long. fold: how much of its left and right half can be
## seen; bend: how far the midrib curls; up: whether it lies above the twig, and how far; face: its tilt.
func leaf(kind: String, p: Vector2, a: float, size: float, opts := {}) -> void:
	leaves.append([opts.get("up", 0.0), kind, p, a, size, opts.get("short", 1.0), opts.get("left", 1.0), opts.get("right", 1.0), opts.get("bend", 0.0), opts.get("shade", 1.0), opts.get("hue", Color.WHITE), opts.get("face", Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.1, 0.55))])

## Paints the leaves waiting between two heights.
func settle(from := -9.0, to := 9.0) -> void:
	leaves.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for l: Array in leaves:
		if l[0] >= from and l[0] < to: _paint(l)

func _paint(l: Array) -> void:
	var kind: String = l[1]
	var p: Vector2 = l[2] * SS
	var size: float = l[4] * SS
	var d := Vector2.from_angle(l[3])
	var n := Vector2(-d.y, d.x)
	var wide: float = {"ivy": 0.64}.get(kind, 0.1)
	var tip := p + d * size * float(l[5]) + n * float(l[8]) * size
	var m := size * wide + 3.0
	var drop := Vector2(0.018, 0.034) * size
	var dark := 0.80 if kind in ["cane", "blade"] else 0.70
	var tint: Color = l[10]
	var face: Vector2 = l[11]
	for pass_ in 2:  # first the shadow it throws, then itself
		var o := p + (drop if pass_ == 0 else Vector2.ZERO)
		var e := tip + (drop if pass_ == 0 else Vector2.ZERO)
		for y in range(maxi(0, int(minf(o.y, e.y) - m)), mini(h - 1, int(maxf(o.y, e.y) + m)) + 1):
			for x in range(maxi(0, int(minf(o.x, e.x) - m)), mini(w - 1, int(maxf(o.x, e.x) + m)) + 1):
				var i := (y * w + x) * 4
				if pass_ == 0 and buf[i + 3] <= 0.0: continue
				var r := Vector2(x + 0.5, y + 0.5) - o
				var u := r.dot(d) / (size * float(l[5]))
				var v := r.dot(n) / size - float(l[8]) * u * u
				v /= float(l[6]) if v < 0.0 else float(l[7])
				var k := leaf_at(kind, u, v)
				if k < 0.0: continue
				if pass_ == 0:
					for c in 3: buf[i + c] *= dark
				else:
					# the half that is turned away is darker, and the tip catches the light
					k *= float(l[9]) * (0.80 + 0.20 * (float(l[6]) if v < 0.0 else float(l[7]))) * (0.90 + 0.14 * u) * (0.97 if v < 0.0 else 1.03)
					buf[i] = k * tint.r; buf[i + 1] = k * tint.g; buf[i + 2] = k * tint.b; buf[i + 3] = 1.0
					var f := face + n * signf(v) * 0.22 - d * (0.30 * u - 0.10)
					tilt[i / 2] = f.x; tilt[i / 2 + 1] = -f.y

# ---------------------------------------------------------------- twigs

const BARK := Color(0.52, 0.34, 0.42)  ## brown, once a leaf's green has been multiplied in

func _hue() -> Color:
	var k := rng.randf_range(-1.0, 1.0)
	return Color(1.0 + 0.09 * k, 1.0 + 0.02 * k, 1.0 - 0.10 * k)

## A leaf held out from a shoot: `out` from its axis, `round` it. Seen from in front, leaves that point
## at us or away are foreshortened, and the ones behind are darker.
func _held(kind: String, p: Vector2, axis: float, out: float, around: float, size: float, stalk: float) -> void:
	var side := sin(out) * cos(around)
	var front := sin(out) * sin(around)
	var flat := Vector2.from_angle(axis) * cos(out) + Vector2.from_angle(axis + PI * 0.5) * side
	var a := flat.angle()
	var short := clampf(flat.length() + 0.22, 0.5, 1.0)
	var roll := rng.randf_range(-0.32, 0.32)
	var q := p + flat * stalk
	if stalk > 2.0: stems.append([p, q, front])
	leaf(kind, q, a, size * rng.randf_range(0.84, 1.08), {"up": front + rng.randf_range(-0.12, 0.12), "short": short, "left": clampf(1.0 + minf(roll, 0.0) * 1.3 - 0.06, 0.5, 1.0), "right": clampf(1.0 - maxf(roll, 0.0) * 1.3 - 0.06, 0.5, 1.0),
		"bend": rng.randf_range(-0.10, 0.10), "shade": lerpf(0.48, 1.0, smoothstep(-0.9, 0.6, front)) * rng.randf_range(0.82, 1.08), "hue": _hue(),
		"face": -flat * front * 0.7 + Vector2.from_angle(a + PI * 0.5) * roll * 1.6 + Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))})

var stems: Array = []  # leaf stalks: from, to, height

var twigs: Array = []

## Everything collected so far, back to front.
func bind() -> void:
	settle(-9.0, -0.15)
	for t: Array in twigs: curve(t[0], t[1], t[1] * 0.45, t[2])
	stems.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	for s: Array in stems: stroke(s[0], s[1], 1.1, 0.8, Color(0.78, 0.72, 0.62))
	settle(-0.15, 9.0)
	leaves.clear(); twigs.clear(); stems.clear()

# ---------------------------------------------------------------- mipmaps

## The finished picture and its mipmaps as [width, height, RGBA floats, tilts]. Averaging makes thin things
## fade away with distance, so each level's cover is scaled until as much of it passes the cut as of the
## first (Castano, "Computing Alpha Mipmaps"); and colour is carried out past the edges, for no dark fringes.
func levels(cut: float) -> Array:
	var out := []
	var src := buf
	var lay := tilt
	var sw := w
	var sh := h
	while sw > 1 and sh > 1:
		var dw := sw / 2
		var dh := sh / 2
		var d := PackedFloat32Array()
		d.resize(dw * dh * 4)
		for y in dh:
			for x in dw:
				var a := (y * 2 * sw + x * 2) * 4
				var b := a + sw * 4
				for c in 4: d[(y * dw + x) * 4 + c] = (src[a + c] + src[a + 4 + c] + src[b + c] + src[b + 4 + c]) * 0.25
		var e := PackedFloat32Array()
		e.resize(dw * dh * 2)
		for y in dh:
			for x in dw:
				var a := (y * 2 * sw + x * 2) * 2
				var b := a + sw * 2
				for c in 2: e[(y * dw + x) * 2 + c] = (lay[a + c] + lay[a + 2 + c] + lay[b + c] + lay[b + 2 + c]) * 0.25
		out.append([dw, dh, d, e])
		src = d; lay = e; sw = dw; sh = dh
	var want := cover(out[0][2], cut)
	for i in range(out.size() - 1, -1, -1):
		var d: PackedFloat32Array = out[i][2]
		var scale := 1.0
		if i > 0:
			var lo := 0.0
			var hi := 1.0
			for k in 12:
				var mid := (lo + hi) * 0.5
				if cover(d, mid) > want: lo = mid
				else: hi = mid
			scale = cut / maxf(hi, 0.02)
		var up: Array = out[i + 1] if i + 1 < out.size() else []
		for y: int in out[i][1]:
			for x: int in out[i][0]:
				var o: int = (y * out[i][0] + x) * 4
				var a := d[o + 3]
				var back := Color(0.8, 0.8, 0.8)
				if up:
					var q: int = (mini(y / 2, up[1] - 1) * up[0] + mini(x / 2, up[0] - 1)) * 4
					back = Color(up[2][q], up[2][q + 1], up[2][q + 2])
				d[o] = d[o] + back.r * (1.0 - a)
				d[o + 1] = d[o + 1] + back.g * (1.0 - a)
				d[o + 2] = d[o + 2] + back.b * (1.0 - a)
				d[o + 3] = minf(a * scale, 1.0)
		out[i][2] = d
	return out

static func cover(d: PackedFloat32Array, cut: float) -> float:
	var n := 0
	for i in range(3, d.size(), 4): n += int(d[i] > cut)
	return n * 4.0 / d.size()
