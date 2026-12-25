class_name Grove
extends Node3D
## The trees of one kind on one tile, each drawn by the mesh that suits how far off it is
## (Foliage.STEPS). The switch itself can't be seen, so no two meshes are ever drawn for one tree.

const SLACK := 2.0  ## how far the eye may go before trees are looked at again: less than Foliage.LATE by what a rider covers between two looks

var kind: String
var list: Array              ## [key, Transform3D, Color] of every tree
var level: PackedByteArray   ## which mesh draws each, GONE if it has been felled
var looks: Array[MultiMeshInstance3D] = []
var eye := Vector2(INF, INF)
var mid := Vector2.ZERO      ## the middle of them all, and how far out they stand
var spread := 0.0
var all := -1                ## the mesh that draws every one, if they are all equally far
const GONE := 255
var cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
	set(v):
		cast_shadow = v
		for l in looks:
			if l: l.cast_shadow = v

func setup(name_: String, trees: Array) -> void:
	kind = name_
	list = trees
	level.resize(list.size())
	looks.resize(Foliage.STEPS.size() + 1)
	for t: Array in list: mid += Vector2(t[1].origin.x, t[1].origin.z) / list.size()
	for t: Array in list: spread = maxf(spread, mid.distance_to(Vector2(t[1].origin.x, t[1].origin.z)))

## Someone stands at p, in the tile's own metres.
func see(p: Vector2) -> void:
	if p.distance_squared_to(eye) < SLACK * SLACK: return
	eye = p
	var least := _suits(p.distance_to(mid) - spread)
	var most := _suits(p.distance_to(mid) + spread)
	if least == most and all == least: return
	all = least if least == most else -1
	var stale := 0
	for i in list.size():
		if level[i] == GONE: continue
		var l := _due(i)
		if l != level[i] or looks[l] == null:
			stale |= 1 << l | 1 << level[i]
			level[i] = l
	_draw(stale)

func show_tree(i: int, alive: bool) -> void:
	if alive == (level[i] != GONE): return
	var l := _due(i)
	level[i] = l if alive else GONE
	if looks[l] or alive: _draw(1 << l)

func _due(i: int) -> int:
	var o: Vector3 = list[i][1].origin
	return _suits(eye.distance_to(Vector2(o.x, o.z)) if eye.x < INF else 1e9)

static func _suits(d: float) -> int:
	var l := 0
	while l < Foliage.STEPS.size() and d >= Foliage.STEPS[l]: l += 1
	return l

## Fills in the meshes whose bit is set.
func _draw(stale: int) -> void:
	for l in looks.size():
		if not stale & 1 << l: continue
		var buf := PackedFloat32Array()
		for i in list.size():
			if level[i] == l:
				var b: Basis = list[i][1].basis
				var o: Vector3 = list[i][1].origin
				var c: Color = list[i][2]
				buf.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, c.r, c.g, c.b, c.a])
		if looks[l] == null:
			if buf.is_empty(): continue
			looks[l] = MultiMeshInstance3D.new()
			looks[l].multimesh = MultiMesh.new()
			looks[l].multimesh.transform_format = MultiMesh.TRANSFORM_3D
			looks[l].multimesh.use_colors = true
			looks[l].multimesh.mesh = Foliage.model(kind, l)
			looks[l].cast_shadow = cast_shadow
			looks[l].extra_cull_margin = 2.0  # twigs grow with distance
			add_child(looks[l])
		looks[l].visible = not buf.is_empty()
		looks[l].multimesh.instance_count = buf.size() / 16
		if buf: looks[l].multimesh.buffer = buf
