class_name Arbor
## Grows one tree and turns it into meshes. Boughs find their own way to where the leaves are to be: points
## are strewn through the crown, every point pulls the nearest shoot towards it and is gone once reached
## (Runions, Lane and Prusinkiewicz, "Modeling Trees with a Space Colonization Algorithm"). Wood is as
## thick as what it carries. Twigs with painted leaves (tools/leaves.gd) sit on the thin wood, and are lit
## by where they lie in the whole crown: its shape gives their normals, what stands round them their shade.

const CELL := 0.30  ## of the grid that knows how thick with leaves each place is

var rng := RandomNumberGenerator.new()
var kind: String
# wood: a point, the one it grew from, how thick, and which way
var at := PackedVector3Array()
var from := PackedInt32Array()
var thick := PackedFloat32Array()
var limbs: Array = []   # [points, radii] of wood laid out by hand
var cards: Array = []   # {p, x, y, n, cell, ao, k, rank, fold, tint}
var strips: Array = []  # long fronds: {pts, side, cell, n, tint}
var beads: Array = []   # berries and nuts: [centre, radius, colour]
var top := Color.WHITE
var low := Color.WHITE
var tint := Color.WHITE ## the wood's
var rects: Array = []   ## where each twig lies in its picture, without the empty margin
var wide := 1.0         ## metres across the whole picture
var tiles := 1.0        ## bark: how many metres one repeat covers

func _init(k: String, seed_: int) -> void:
	kind = k
	rng.seed = seed_

# ---------------------------------------------------------------- growth

## A trunk or limb laid out by hand, for boughs to sprout from above `bare` of its length.
func stem(pts: Array, radii: Array, bare: float, parent := -1) -> void:
	var c := Curve3D.new()
	for i in pts.size():
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]) * 0.18
		c.add_point(pts[i], -d, d)
	var n := int(c.get_baked_length() / 0.22)
	for i in n + 1:
		var u := float(i) / n
		var k := u * (radii.size() - 1)
		at.append(c.sample_baked(u * c.get_baked_length()))
		from.append(parent if i == 0 else at.size() - 2)
		thick.append(lerpf(radii[int(k)], radii[mini(int(k) + 1, radii.size() - 1)], fposmod(k, 1.0)))
		shut.append(u < bare)

var shut: Array[bool] = []  # too old to sprout

## Grows towards the points. gnarl: how much each step wanders; rise: how much it seeks the light.
func grow(points: PackedVector3Array, reach: float, kill: float, gnarl: float, rise: float, step := 0.2) -> void:
	var near := PackedInt32Array()
	var far := PackedFloat32Array()
	near.resize(points.size())
	far.resize(points.size())
	far.fill(1e9)
	var alive := PackedInt32Array(range(points.size()))
	var seen := 0
	var kids := PackedInt32Array()
	for turn in 160:
		kids.resize(at.size())
		var left := PackedInt32Array()
		for i in alive:
			for k in range(seen, at.size()):
				if shut[k]: continue
				var d := points[i].distance_squared_to(at[k])
				if d < far[i]:
					far[i] = d
					near[i] = k
			if far[i] > kill * kill: left.append(i)
		alive = left
		seen = at.size()
		var pull := {}
		var hold := reach * (1.0 if turn > 3 else 2.5)
		for i in alive:
			if far[i] < hold * hold: pull[near[i]] = pull.get(near[i], Vector3.ZERO) + (points[i] - at[near[i]]).normalized()
		if pull.is_empty(): break
		for k: int in pull:
			if kids[k] > 2: continue
			kids[k] += 1
			var was := (at[k] - at[from[k]]).normalized() if from[k] >= 0 else Vector3.UP
			var d: Vector3 = (pull[k] as Vector3).normalized() + was * 0.55 + Vector3(rng.randfn(), rng.randfn() + rise / maxf(gnarl, 0.01), rng.randfn()) * gnarl
			at.append(at[k] + d.normalized() * step)
			from.append(k)
			thick.append(0.0)
			shut.append(false)

## Thickens the wood by what hangs on it, so that the boughs flow out of the hand-laid trunk with no step:
## radius ^ p adds up at every fork, with the p that brings all the tips together to the trunk's own top.
func swell(tip: float) -> void:
	var laid := thick.duplicate()
	var top_ := 0
	while top_ + 1 < at.size() and laid[top_ + 1] > 0.0: top_ += 1
	var ends := PackedFloat32Array()
	ends.resize(at.size())
	for k in range(at.size() - 1, 0, -1):
		if ends[k] == 0.0: ends[k] = 1.0
		if from[k] >= 0: ends[from[k]] += ends[k]
	var p := clampf(log(maxf(ends[top_], 2.0)) / log(laid[top_] / tip), 1.5, 2.6)
	for k in at.size(): thick[k] = maxf(laid[k], tip * pow(maxf(ends[k], 1.0), 1.0 / p))
	_inherit()
	for k in at.size():  # a bough is never as thick as what it springs from
		if from[k] >= 0 and laid[k] == 0.0: thick[k] = minf(thick[k], thick[from[k]] * (1.0 if _heir(k) else 0.80))

var _heirs := PackedInt32Array()
## Whether k carries on what it grew from, being the thickest there.
func _heir(k: int) -> bool:
	return _heirs[from[k]] == k

func _inherit() -> void:
	if _heirs.size() != at.size():
		_heirs.resize(at.size())
		_heirs.fill(-1)
		for i in at.size():
			var f := from[i]
			if f >= 0 and (_heirs[f] < 0 or thick[i] > thick[_heirs[f]]): _heirs[f] = i

## The wood as runs that keep to the thicker side at every fork: [points, radii], thickest first.
func runs() -> Array:
	_inherit()
	var out := limbs.duplicate()
	for k in at.size():
		if from[k] >= 0 and _heir(k): continue
		var pts := []
		var radii := []
		if from[k] >= 0:  # begin inside the parent, so no seam shows
			pts.append(at[from[k]])
			radii.append(minf(thick[from[k]] * 0.8, thick[k] * 1.25))
		var i := k
		while i >= 0:
			pts.append(at[i])
			radii.append(thick[i])
			i = _heirs[i]
		if pts.size() > 1: out.append([pts, radii])
	return out

# ---------------------------------------------------------------- leaves

## A twig at p growing along y, showing its face to n.
func twig(p: Vector3, y: Vector3, n: Vector3, cell: int, size := 1.0, stretch := 1.0, tint_ := Color.WHITE) -> void:
	y = y.normalized()
	var x := y.cross(n)
	if x.length() < 0.05: x = y.cross(Vector3(0.3, 0.9, 0.4))
	x = x.normalized()
	cards.append({"p": p, "x": x * size, "y": y * size * stretch, "n": x.cross(y), "cell": cell, "fold": rng.randf_range(-0.10, 0.26), "tint": tint_})

## Twigs in a spiral on all wood thinner than `r`, one every `gap` metres and one at every end.
## out: how far they stand off the branch; roll: how far their faces stray from the light.
func leaf(cells: Array, r: float, gap: float, out: float, roll: float, size := 1.0) -> void:
	var kids := PackedInt32Array()
	kids.resize(at.size())
	for k in at.size():
		if from[k] >= 0: kids[from[k]] += 1
	var mid := Vector3.ZERO
	for p in at: mid += p / at.size()
	var gone := PackedFloat32Array()
	gone.resize(at.size())
	for k in at.size():
		if from[k] < 0: continue
		var d := at[k] - at[from[k]]
		gone[k] = gone[from[k]] + d.length()
		if thick[k] > r or shut[k]: continue
		d = d.normalized()
		var light := ((at[k] - mid) * Vector3(1, 0.6, 1)).normalized() + Vector3(0, 0.7, 0)
		var face := func() -> Vector3: return (light + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * roll).normalized()
		if kids[k] == 0: twig(at[k], d + Vector3(0, 0.15, 0), face.call(), cells[rng.randi() % cells.size()], size * rng.randf_range(0.85, 1.1))
		if int(gone[k] / gap) != int(gone[from[k]] / gap):
			var a := int(gone[k] / gap) * 2.39996 + k
			var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
			var side := x * cos(a) + x.cross(d) * sin(a)
			twig(at[k], d * cos(out) + side * sin(out) + Vector3(0, 0.22, 0), face.call(), cells[rng.randi() % cells.size()], size * rng.randf_range(0.75, 1.05))

## Works out how each twig is lit, and in what order they go as the tree gets smaller.
func light(crown: Vector3, soft := 1.0) -> void:
	if cards.is_empty(): return
	var grid := {}
	for c: Dictionary in cards:
		var r: Rect2 = rects[c.cell]
		var area: float = r.size.x * r.size.y * wide * wide * c.x.length() * c.y.length()
		for i in 4:
			var q := Vector3i(((c.p + c.y * r.size.y * wide * (i + 0.5) / 4.0) / CELL).floor())
			grid[q] = grid.get(q, 0.0) + area * 0.25 * 0.45
	# leaf area met by a ray through a cell; half of it, on average, faces the ray
	var clear := func(p: Vector3, d: Vector3) -> float:
		var met := 0.0
		for s in range(1, 14): met += grid.get(Vector3i(((p + d * s * CELL) / CELL).floor()), 0.0)
		return exp(-met * 0.5 / (CELL * CELL) * soft)
	var rays := []
	for i in 22:
		var y := 1.0 - 1.72 * (i + 0.5) / 22  # most light comes from above, a little from the ground
		rays.append(Vector3(cos(i * 2.39996) * sqrt(1.0 - y * y), y, sin(i * 2.39996) * sqrt(1.0 - y * y)))
	for c: Dictionary in cards:
		var tip: Vector3 = c.p + c.y * rects[c.cell].size.y * wide
		for e: Array in [["foot", c.p.lerp(tip, 0.15)], ["end", tip.lerp(c.p, 0.12)]]:
			var open := 0.0
			var way := Vector3.ZERO
			var most := 0.0
			for d: Vector3 in rays:
				var w := 0.55 + 0.45 * d.y
				var t: float = clear.call(e[1], d)
				open += t * w
				way += d * t
				most += w
			c[e[0]] = open / most
			# towards the open air, held to the crown's own roundness so that the whole still turns from light to shade
			c[e[0] + "_n"] = (way.normalized() * 0.75 + ((e[1] - crown) * Vector3(1, 1.1, 1)).normalized() * 0.65 + Vector3(0, 0.12, 0)).normalized()
	# near neighbours leave at different times, those deep inside before those at the rim, a spire last of all
	var order := range(cards.size())
	var code := func(i: int) -> int:
		var q := Vector3i((cards[i].p * 3.0 + Vector3(64, 8, 64)).floor())
		var o := 0
		for b in 8: o |= ((q.x >> b) & 1) << (b * 3) | ((q.y >> b) & 1) << (b * 3 + 1) | ((q.z >> b) & 1) << (b * 3 + 2)
		return o
	order.sort_custom(func(a: int, b: int) -> bool: return code.call(a) < code.call(b))
	var bits := ceili(log(cards.size()) / log(2.0))
	var key := {}
	for i in order.size():
		var o := 0
		for b in bits: o |= ((i >> b) & 1) << (bits - 1 - b)
		key[order[i]] = float(o) / (1 << bits) + 0.7 * smoothstep(0.42, 0.10, cards[order[i]].end) - (1.0 if cards[order[i]].has("keep") else 0.0)
	order.sort_custom(func(a: int, b: int) -> bool: return key[a] < key[b])
	for i in order.size(): cards[order[i]].rank = float(i) / order.size()

# ---------------------------------------------------------------- meshes

class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var off := PackedByteArray()
	var i := PackedInt32Array()

	func put(p: Vector3, normal: Vector3, col: Color, at_uv: Vector2, from_foot := Vector3.ZERO, rank := 0.0) -> void:
		v.append(p); n.append(normal); c.append(col); uv.append(at_uv)
		var o := off.size()
		off.resize(o + 8)
		off.encode_half(o, from_foot.x); off.encode_half(o + 2, from_foot.y); off.encode_half(o + 4, from_foot.z); off.encode_half(o + 6, rank)

	func quad(a: int, b: int, d: int, e: int) -> void: i.append_array([a, b, d, a, d, e])

	func into(m: ArrayMesh, leafy: bool) -> void:
		if v.is_empty(): return
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = i
		var f := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		if leafy:
			a[Mesh.ARRAY_CUSTOM0] = off
			f |= Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		else: a[Mesh.ARRAY_TANGENT] = t
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, f)

## Leaves out the points of a run that lie within `slack` of a straight line.
static func _thin(pts: Array, radii: Array, slack: float) -> Array:
	var keep := {0: true, pts.size() - 1: true}
	var todo := [[0, pts.size() - 1]]
	while todo:
		var s: Array = todo.pop_back()
		var worst := -1
		var off := slack
		for k in range(s[0] + 1, s[1]):
			var u: float = float(k - s[0]) / (s[1] - s[0])
			var q := Geometry3D.get_closest_point_to_segment(pts[k], pts[s[0]], pts[s[1]])
			var d: float = maxf(q.distance_to(pts[k]), absf(radii[k] - lerpf(radii[s[0]], radii[s[1]], u)) * 0.8)
			if d > off:
				off = d
				worst = k
		if worst > 0:
			keep[worst] = true
			todo.append([s[0], worst]); todo.append([worst, s[1]])
	var ks := keep.keys()
	ks.sort()
	return [ks.map(func(k: int) -> Vector3: return pts[k]), ks.map(func(k: int) -> float: return radii[k])]

## A tube round a run. In the far meshes wood is drawn with the leaves, as something solid (UV.x = -1).
func _tube(b: Buf, pts: Array, radii: Array, sides: int, lobes: float, solid: bool) -> void:
	var x := Vector3.ZERO
	var along := 0.0
	var round_ := maxf(1.0, roundf(TAU * radii[mini(2, radii.size() - 1)] / tiles))
	for i in pts.size():
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		x = (d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3(1, 0, 0)) if i == 0 else x - d * x.dot(d)).normalized()  # carried along, so the bark doesn't twist
		if i > 0: along += pts[i].distance_to(pts[i - 1])
		var z := x.cross(d)
		for s in sides + 1:
			var a := TAU * s / sides
			var n := x * cos(a) + z * sin(a)
			var foot := lobes * smoothstep(1.7, -0.1, pts[i].y)  # roots spread from the foot of a trunk
			var fold := 1.0 + foot * (0.50 * cos(a * 5.0 + 0.4) + 0.32 * cos(a * 3.0 + 1.0))
			var lean := foot * (0.50 * 5.0 * sin(a * 5.0 + 0.4) + 0.32 * 3.0 * sin(a * 3.0 + 1.0))
			var out := (n + (-x * sin(a) + z * cos(a)) * lean * 0.7 + Vector3(0, foot * 0.4, 0)).normalized()
			var shade := lerpf(0.62, 1.0, smoothstep(-0.2, 0.9, pts[i].y)) * (1.0 - 0.25 * foot * (1.0 - (fold - 1.0) / maxf(foot, 0.01)))
			b.put(pts[i] + n * radii[i] * fold, out, Color(tint * shade, 1.0 if not solid else 0.6), Vector2(-1, 0) if solid else Vector2(float(s) / sides * round_, along / tiles / 1.6))
			var tan_ := out.cross(d).normalized()
			b.t.append_array([tan_.x, tan_.y, tan_.z, -1.0])
	var o := b.v.size() - pts.size() * (sides + 1)
	for i in pts.size() - 1:
		for s in sides:
			var q := o + i * (sides + 1) + s
			b.i.append_array([q, q + sides + 2, q + sides + 1, q, q + 1, q + sides + 2])

## The tree at one level of detail (Foliage.STEPS): its wood and its leaves.
func shape(level: int, lobes := 0.0) -> Array[Buf]:
	var wood := Buf.new()
	var leafy := Buf.new()
	var share: float = Foliage.shown(Foliage.STEPS[level - 1] - Foliage.LATE) * 1.1 if level else 2.0
	var solid := level > 2
	var least: float = [0.010, 0.017, 0.035, 0.09, 0.14][level]
	for r: Array in runs():
		var pts := []
		var radii := []
		for k: int in r[0].size():
			pts.append(r[0][k])
			radii.append(r[1][k])
			if r[1][k] < least and k > 0 or k == r[0].size() - 1:
				radii[-1] *= 0.3  # ends in a point
				break
		if maxf(radii[0], radii[1]) < least: continue
		var t := _thin(pts, radii, [0.013, 0.028, 0.05, 0.12, 0.25][level])
		var big: float = radii[1]
		_tube(leafy if solid else wood, t[0], t[1], clampi(int([24.0, 15.0, 11.0, 7.0, 5.0][level] * pow(big, 0.50)), 3, [20, 11, 7, 5, 4][level]), lobes if big > 0.2 and pts[0].y < 0.0 and level < 3 else 0.0, solid)
	for c: Dictionary in cards:
		if c.get("rank", 0.0) < share: _card(leafy, c, level < 2)
	for s: Dictionary in strips: _strip(leafy, s, [9, 6, 4, 2, 2][level])
	if level < 2:
		for b: Array in beads: _bead(leafy, b[0], b[1], b[2])
	return [wood, leafy]

## Hands it to the engine, on the main thread.
static func mesh(b: Array[Buf]) -> ArrayMesh:
	var m := ArrayMesh.new()
	b[0].into(m, false)
	b[1].into(m, true)
	return m

func _card(b: Buf, c: Dictionary, folded: bool) -> void:
	var r: Rect2 = rects[c.cell]
	var cell: Rect2 = Foliage.TWIGS[pic].cells[c.cell]
	var mid := cell.position.x + cell.size.x * 0.5
	var o := b.v.size()
	var cols := [r.position.x, mid, r.end.x] if folded else [r.position.x, r.end.x]
	for j in 2:
		var u := r.end.y if j == 0 else r.position.y
		for x: float in cols:
			var d: Vector3 = (c.x * (x - mid) + c.y * (cell.end.y - u)) * wide
			if folded: d += c.n * absf(x - mid) * wide * float(c.fold) * 2.0 - c.n * j * absf(c.fold) * 0.10
			var ao: float = lerpf(c.foot, c.end, j)
			var k := clampf(smoothstep(0.10, 0.85, ao) + 0.12 * sin(c.rank * 911.0), 0.0, 1.0)
			var side: Vector3 = (c.x as Vector3).normalized() * signf(x - mid) * 0.22
			b.put(c.p + d, ((c.foot_n as Vector3).lerp(c.end_n, j) + side + c.n * 0.18 * signf((c.n as Vector3).dot(c.end_n))).normalized(), Color(low.lerp(top, k) * c.tint, lerpf(0.30, 1.0, smoothstep(0.02, 0.62, ao))), Vector2(x, u), d, c.rank)
	if folded:
		b.quad(o, o + 1, o + 4, o + 3)
		b.quad(o + 1, o + 2, o + 5, o + 4)
	else: b.quad(o, o + 1, o + 3, o + 2)

var pic := ""  ## the picture its twigs come from

## A frond along a curve, its two halves raised like a shallow trough.
func _strip(b: Buf, s: Dictionary, n: int) -> void:
	var r: Rect2 = Foliage.TWIGS[pic].cells[s.cell]
	var c: Curve3D = s.curve
	var o := b.v.size()
	for i in n + 1:
		var u := float(i) / n
		var p := c.sample_baked(u * c.get_baked_length())
		var d := (c.sample_baked(minf(u + 0.04, 1.0) * c.get_baked_length()) - c.sample_baked(maxf(u - 0.04, 0.0) * c.get_baked_length())).normalized()
		var x := d.cross(Vector3.UP).normalized()
		var up := x.cross(d)
		for k in 3:
			var e: float = (k - 1.0) * s.half
			b.put(p + x * e * 0.94 + up * absf(e) * lerpf(0.42, -0.22, u), (up + x * (k - 1.0) * 0.35 + d * 0.25 + Vector3(0, 0.3, 0)).normalized(), Color((s.tint as Color) * lerpf(0.72, 1.05, u), lerpf(0.55, 1.0, u)), Vector2(r.position.x + r.size.x * k * 0.5, 1.0 - u), Vector3.ZERO, 0.0)
	for i in n:
		for k in 2: b.quad(o + i * 3 + k, o + i * 3 + k + 1, o + i * 3 + k + 4, o + i * 3 + k + 3)

func _bead(b: Buf, p: Vector3, r: float, col: Color) -> void:
	var ico := Meshes.ico(0)
	var o := b.v.size()
	for v: Vector3 in ico[0]:
		b.put(p + v * r, v, Color(col * (0.80 + 0.25 * v.y), 1.0), Vector2(-1, 0))
	for i: int in ico[1]: b.i.append(o + i)
