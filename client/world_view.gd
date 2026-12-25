class_name WorldView
extends Node3D
## Draws the world around the player: a terrain quadtree, plants, grass, landmarks and buildings.
## Positions are 64-bit world metres; scene coordinates are relative to `ox, oz`, which jumps
## by 1024 m when the player strays, so distance never costs precision.

const ROOT := 1024
const VIEW := 3600.0
signal crumbled(at: Vector3, mat: int)  ## a built piece came down
signal swung(at: Vector3)               ## a door moved
var builds_per_frame := 3  ## finished tiles added per frame, to keep frames smooth

var gen := WorldGen.new()
var session: Session
var ox := 0.0
var oz := 0.0
var tiles := {}      # Vector3i(x, z, size) -> {node, body, props, x, z, size}
var jobs := {}       # key -> task id
var done := []       # finished jobs, filled by worker threads
var lock := Mutex.new()
var sward := Sward.new()
var grass := {}      # Vector2i -> {flora: node of flowers and ferns, soil, mask}
var grass_jobs := {}
var grass_density := 1.0
var node_at := {}    # node key -> {tile, kind, index, t}
var sites := {}      # Vector3i(rx, rz, q) -> Site
var structs := {}    # "rx,rz/id" -> node
var built := {}      # region -> {id -> piece}
var posts := {}      # "rx,rz/x,z,y" -> what stands at a corner of the grid: [node, what Pieces.corner said]
var unsettled := {}  # region -> cells near a piece that came or went: what is there may have to fit differently
var content := Node3D.new()
var water := MeshInstance3D.new()
var planned := [INF, INF]  # where landmarks were last checked
var clock := 0.0
var ground_mat: ShaderMaterial
var fires: Array = []  ## campfires people have built
var river_mat := ShaderMaterial.new()
var rays: Rays = null       ## set through set_rays
var doors := {}             ## MeshInstance3D -> its key, for things that may move

func _ready() -> void:
	add_child(content)
	add_child(sward)
	ground_mat = Foliage.ground()
	var p := PlaneMesh.new()
	p.size = Vector2(VIEW * 2.4, VIEW * 2.4)
	water.mesh = p
	var m := ShaderMaterial.new()
	m.shader = preload("res://client/shaders/water.gdshader")
	m.set_shader_parameter("paint", Meshes.paint())
	m.set_shader_parameter("swell_n", Foliage.noise_tex("swell_n"))
	water.material_override = m
	river_mat.shader = preload("res://client/shaders/river.gdshader")
	river_mat.set_shader_parameter("paint", Meshes.paint())
	river_mat.set_shader_parameter("swell_n", Foliage.noise_tex("swell_n"))
	water.position.y = Cfg.WATER
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	session.region_opened.connect(_region_opened)
	session.region_closed.connect(_region_closed)
	session.struct_set.connect(_struct_set)
	session.struct_gone.connect(func(r: Vector2i, id: String) -> void:
		var n: Node3D = structs.get("%d,%d/%s" % [r.x, r.y, id])
		if n and n.has_meta("mat"): crumbled.emit(n.position, n.get_meta("mat", 0))
		_struct_gone(r, id))
	session.node_changed.connect(func(_r: Vector2i, k: String, alive: bool) -> void: _show_node(k, alive))
	session.site_changed.connect(func(r: Vector2i, q: int, st: Dictionary) -> void:
		var s: Variant = sites.get(Vector3i(r.x, r.y, q))
		if s: s.set_state(st))

func to_scene(x: float, y: float, z: float) -> Vector3:
	return Vector3(x - ox, y, z - oz)

## Rain falling straight onto a campfire puts it out until it eases off, as the servers have it.
func douse(hard: float) -> void:
	for f: Node3D in fires.duplicate():
		if not is_instance_valid(f):
			fires.erase(f)
			continue
		var open := hard >= Weather.DOUSE
		if open:
			var up := f.global_position + Vector3(0, 0.2, 0)
			open = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(up, up + Vector3(0, 45, 0), 3)).is_empty()
		f.visible = not open

var _eye := Vector2.ZERO  # what trees lose their twigs by: leaf_eye

## Moves the origin near (x, z). Returns how far scene coordinates moved.
func recentre(x: float, z: float) -> Vector3:
	var nx := roundf(x / 1024.0) * 1024.0
	var nz := roundf(z / 1024.0) * 1024.0
	var d := Vector3(ox - nx, 0, oz - nz)
	ox = nx
	oz = nz
	for c: Node3D in content.get_children():
		c.position += d
	sward.slide(d, ox, oz)
	_eye += Vector2(d.x, d.z)
	RenderingServer.global_shader_parameter_set("leaf_eye", _eye)  # or for a frame every tree is thinned as if far off
	if rays:
		rays.slide(d)
		for m: Variant in doors: doors[m][1].origin += d
	return d

# ---------------------------------------------------------------- ray tracing

## Gives everything that stands still to the ray tracer, or takes it all back (null).
func set_rays(r: Rays) -> void:
	if r == rays:
		return
	rays = r
	doors.clear()
	for k: Vector3i in tiles:
		if rays: _ray_tile(k)
		else: _ray_cast(k)
	for s: Node3D in sites.values() + structs.values() + posts.values().map(func(p: Array) -> Node3D: return p[0]):
		if rays: _ray_in(s)
		else: _ray_out(s)

func _ray_cast(k: Vector3i) -> void:
	var by_map := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if rays == null and k.z <= 128 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tiles[k].node.cast_shadow = by_map
	for m: String in tiles[k].trees: tiles[k].trees[m][0].cast_shadow = by_map

func _ray_tile(k: Vector3i, arr := []) -> void:
	var t: Dictionary = tiles[k]
	_ray_cast(k)
	var at: Transform3D = t.node.transform
	rays.put(str(k), t.node.mesh, [at], Rays.SOLID, [arr] if arr else [])
	if t.has("water"): rays.put(str(k) + "/water", t.water.mesh, [at], Rays.WATER)
	for m: String in t.trees:
		var where: Array[Transform3D] = []
		for e: Array in t.trees[m][1]: where.append(at * e[1])
		if t.trees[m][0] is Grove:
			var mesh := Foliage.model(m, 1)
			rays.put(str(k) + m, mesh, where, Rays.SOLID, [] if rays.shapes.has(mesh) else Foliage.traced(m))
		else:
			t.trees[m][0].multimesh.mesh.set_meta("lasting", true)
			rays.put(str(k) + m, t.trees[m][0].multimesh.mesh, where)
		for i in where.size():
			if hidden.has(t.trees[m][1][i][0]): rays.move(str(k) + m, i, where[i], false)

## Every solid mesh under a landmark or a building.
func _ray_in(n: Node3D) -> void:
	var keys := []
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.mesh.surface_get_material(0) is ShaderMaterial or m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var key := "n%d" % m.get_instance_id()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rays.put(key, m.mesh, [m.global_transform])
		keys.append([key, m])
		if m.get_parent() != n or n.has_meta("struct"): doors[m] = [key, m.global_transform]
	n.set_meta("rays", keys)

func _ray_out(n: Node3D) -> void:
	for k: Array in n.get_meta("rays", []):
		if rays: rays.drop(k[0])
		if is_instance_valid(k[1]):
			k[1].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			doors.erase(k[1])
	n.remove_meta("rays")

## Gates sink and doors swing: tell the ray tracer when something has moved.
func _ray_moves() -> void:
	for m: Variant in doors.keys():
		if not is_instance_valid(m):
			doors.erase(m)
			continue
		var now: Transform3D = m.global_transform
		if not now.is_equal_approx(doors[m][1]):
			doors[m][1] = now
			rays.move(doors[m][0], 0, now)

## True once there is ground to stand on here.
func solid_at(x: float, z: float) -> bool:
	if absf(planned[0] - x) + absf(planned[1] - z) > 20.0:  # landmarks not checked here yet
		return false
	var k := Vector3i(floori(x / 64.0) * 64, floori(z / 64.0) * 64, 64)
	return tiles.has(k) and tiles[k].body != null

## Whether the ground right here can carry anyone. Without it they would fall out of the world.
func ground_at(x: float, z: float) -> bool:
	var k := Vector3i(floori(x / 64.0) * 64, floori(z / 64.0) * 64, 64)
	return tiles.has(k) and tiles[k].body != null

var hidden := {}  # felled and picked things, so they can return if they grew back while out of sight

func progress() -> float:
	return float(tiles.size()) / maxf(tiles.size() + jobs.size(), 1.0)

var looked := 0

func update(x: float, z: float, dt: float) -> void:
	if rays: _ray_moves()
	water.position.x = snappedf(x - ox, 32.0)
	water.position.z = snappedf(z - oz, 32.0)
	_eye = Vector2(x - ox, z - oz)
	RenderingServer.global_shader_parameter_set("leaf_eye", _eye)
	looked = (looked + 1) % 10  # a tenth of the trees each frame, so that no frame does it all
	var i := 0
	for k: Vector3i in tiles:
		i += 1
		if i % 10 != looked: continue
		for e: Array in tiles[k].trees.values():
			if e[0] is Grove: e[0].see(Vector2(x - k.x, z - k.y))
	clock -= dt
	if clock <= 0.0:
		clock = 0.25
		_plan_tiles(x, z)
		_plan_grass(x, z)
		_plan_sites(x, z)
		planned = [x, z]
	lock.lock()
	var batch := done.slice(0, builds_per_frame)
	done = done.slice(builds_per_frame)
	lock.unlock()
	for b: Array in batch:
		if b[0] == "tile":
			_finish_tile(b[1], b[2])
		else:
			_finish_grass(b[1], b[2])

# ---------------------------------------------------------------- terrain

func _plan_tiles(x: float, z: float) -> void:
	var want := {}
	var r := int(ceil(VIEW / ROOT))
	var c := Vector2i(floori(x / ROOT), floori(z / ROOT))
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			_split(want, (c.x + i) * ROOT, (c.y + j) * ROOT, ROOT, x, z)
	var order := want.keys().filter(func(k: Vector3i) -> bool: return not tiles.has(k) and not jobs.has(k))
	order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return _dist(a, x, z) < _dist(b, x, z))
	for k: Vector3i in order:
		if jobs.size() >= 24:
			break
		jobs[k] = WorkerThreadPool.add_task(func() -> void:
			var d := TerrainJob.tile(gen, k.x, k.y, k.z)
			lock.lock()
			done.append(["tile", k, d])
			lock.unlock())
	# an outdated tile stays until everything that replaces it has arrived
	for k: Vector3i in tiles.keys():
		if want.has(k):
			continue
		var covered := true
		for q: Vector3i in want:
			if not tiles.has(q) and q.x < k.x + k.z and k.x < q.x + q.z and q.y < k.y + k.z and k.y < q.y + q.z:
				covered = false
				break
		if covered:
			_drop_tile(k)

func _dist(k: Vector3i, x: float, z: float) -> float:
	return Vector2(maxf(absf(x - k.x - k.z * 0.5) - k.z * 0.5, 0.0), maxf(absf(z - k.y - k.z * 0.5) - k.z * 0.5, 0.0)).length()

func _split(want: Dictionary, x0: int, z0: int, size: int, x: float, z: float) -> void:
	var k := Vector3i(x0, z0, size)
	var d := _dist(k, x, z)
	if d > VIEW:
		return
	if size > Cfg.CHUNK and d < size * 0.95:
		var h := size / 2
		for o: Vector2i in [Vector2i(0, 0), Vector2i(h, 0), Vector2i(0, h), Vector2i(h, h)]:
			_split(want, x0 + o.x, z0 + o.y, h, x, z)
	else:
		want[k] = true

func _finish_tile(k: Vector3i, d: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(jobs[k])
	jobs.erase(k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = d.v
	arr[Mesh.ARRAY_NORMAL] = d.n
	arr[Mesh.ARRAY_COLOR] = d.c
	arr[Mesh.ARRAY_TEX_UV] = d.uv
	arr[Mesh.ARRAY_INDEX] = d.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, ground_mat)
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = to_scene(k.x, 0, k.y)
	if k.z > 128:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	content.add_child(n)
	var t := {"node": n, "body": null, "keys": [], "trees": {}}
	tiles[k] = t
	if d.has("fire"):
		var fa := []
		fa.resize(Mesh.ARRAY_MAX)
		fa[Mesh.ARRAY_VERTEX] = d.fire
		var fm := ArrayMesh.new()
		fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa)
		fm.surface_set_material(0, Foliage.lava())
		var fi := MeshInstance3D.new()
		fi.mesh = fm
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(fi)
	if d.has("water"):
		var wa := []
		wa.resize(Mesh.ARRAY_MAX)
		wa[Mesh.ARRAY_VERTEX] = d.water[0]
		wa[Mesh.ARRAY_NORMAL] = d.water[1]
		wa[Mesh.ARRAY_COLOR] = d.water[2]
		wa[Mesh.ARRAY_INDEX] = d.water[3]
		var wm := ArrayMesh.new()
		wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wa)
		wm.surface_set_material(0, river_mat)
		var wi := MeshInstance3D.new()
		wi.mesh = wm
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(wi)
		t["water"] = wi
		for f: Array in d.falls:
			n.add_child(Air.spray(f[0], f[1], f[2]))
			n.add_child(Air.curtain(f[3]))
	if d.has("faces"):
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(d.faces)
		cs.shape = sh
		body.add_child(cs)
		n.add_child(body)
		t.body = body
	for m: String in d.get("props", {}):
		if d.far:  # only looked at, never touched
			_scatter(n, Foliage.model(m, 3 if k.z <= 256 else 4), d.props[m]).extra_cull_margin = 3.0
			continue
		var kind := m.get_slice("#", 0)
		var list: Array = d.props[m]
		var grove: Grove = null
		var mm: MultiMesh = null
		if kind in Foliage.TREES:
			grove = Grove.new()
			grove.setup(m, list)
			n.add_child(grove)
			t.trees[m] = [grove, list]
		else:
			mm = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = Foliage.model(m)
			mm.instance_count = list.size()
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			n.add_child(mi)
			if kind not in SMALL: t.trees[m] = [mi, list]
		for i in list.size():
			var key: String = list[i][0]
			var e := {"mm": mm, "i": i, "t": list[i][1], "shape": null, "kind": kind, "tile": k, "m": m, "grove": grove}
			if t.body != null and kind not in ["berry", "mushroom", "flax", "shrub", "bitterroot"]:
				var cs := CollisionShape3D.new()
				if kind in ["boulder", "dome"]:
					cs.shape = _hull(m)
					cs.transform = e.t
				elif kind in ["rock", "ore"]:
					var s := SphereShape3D.new()
					s.radius = 1.0 * e.t.basis.get_scale().x
					cs.shape = s
					cs.position = e.t.origin + Vector3(0, 0.3, 0)
				else:
					var s := CylinderShape3D.new()
					s.radius = 0.42
					s.height = 7.0 if kind != "cactus" else 3.2
					cs.shape = s
					cs.position = e.t.origin + Vector3(0, s.height * 0.5 - 0.5, 0)
				t.body.add_child(cs)
				e.shape = cs
			# coarse and fine tiles overlap for a moment: the finest one is the real one
			if not node_at.has(key) or node_at[key].tile.z >= k.z:
				node_at[key] = e
			t.keys.append(key)
			if _is_gone(key): hidden[key] = true
			_stand(e, not _is_gone(key))
			if mm: mm.set_instance_color(i, list[i][2])
			if e.shape and _is_gone(key):
				e.shape.disabled = true
		if grove: grove.see(Vector2(planned[0] - k.x, planned[1] - k.y) if planned[0] < INF else Vector2.ZERO)

	if rays: _ray_tile(k, arr)

const SMALL := ["flax", "mushroom"]  ## too small to be worth tracing
static var _hulls := {}
static func _hull(m: String) -> Shape3D:
	if not _hulls.has(m):
		_hulls[m] = Foliage.model(m).create_convex_shape(true, true)
	return _hulls[m]

func _scatter(parent: Node3D, mesh: Mesh, buf: PackedFloat32Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Shows something that grows or lies here, or takes it away.
func _stand(e: Dictionary, there: bool) -> void:
	if e.grove: e.grove.show_tree(e.i, there)
	else: e.mm.set_instance_transform(e.i, e.t if there else Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), e.t.origin - Vector3(0, 3, 0)))

func _drop_tile(k: Vector3i) -> void:
	for key: String in tiles[k].keys:
		if node_at.has(key) and node_at[key].tile == k:
			node_at.erase(key)
			hidden.erase(key)
	if rays:
		for m: String in ["", "/water", "/fire"] + tiles[k].trees.keys(): rays.drop(str(k) + m)
	tiles[k].node.queue_free()
	tiles.erase(k)

static func node_region(key: String) -> Vector2i:
	return Vector2i(floori(int(key.get_slice(",", 0)) / 8.0), floori(int(key.get_slice(",", 1)) / 8.0))

func _is_gone(key: String) -> bool:
	var r := node_region(key)
	return session.regions.has(r) and session.regions[r].gone.has(key)

func _show_node(key: String, alive: bool) -> void:
	if not node_at.has(key):
		return
	var e: Dictionary = node_at[key]
	if alive: hidden.erase(key)
	else: hidden[key] = true
	_stand(e, alive)
	if rays and tiles.has(e.tile): rays.move(str(e.tile) + e.m, e.i, tiles[e.tile].node.transform * e.t, alive)
	if e.shape:
		e.shape.set_deferred("disabled", not alive)

## Harvestable nodes near a scene position: [{key, kind, pos, d}]
func nodes_near(p: Vector3, r: float) -> Array:
	var out := []
	var x := p.x + ox
	var z := p.z + oz
	var seen := {}
	for c: Vector2 in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		seen[Vector3i(floori((x + c.x) / 64.0) * 64, floori((z + c.y) / 64.0) * 64, 64)] = true
	for k: Vector3i in seen:
		if not tiles.has(k):
			continue
		for key: String in tiles[k].keys:
			var e: Dictionary = node_at.get(key, {})
			if not e or _is_gone(key):
				continue
			var at: Vector3 = Vector3(k.x - ox, 0, k.y - oz) + e.t.origin
			var d := Vector2(at.x - p.x, at.z - p.z).length()
			if d < r and absf(at.y - p.y) < 3.0:
				out.append({"key": key, "kind": e.kind, "pos": at, "d": d})
	return out

# ---------------------------------------------------------------- grass

const FLORA := 94.0  ## metres of flowers, ferns and reeds

static func _off(k: Vector2i, x: float, z: float) -> float:
	return Vector2(maxf(absf(x - k.x * 32.0 - 16.0) - 16.0, 0), maxf(absf(z - k.y * 32.0 - 16.0) - 16.0, 0)).length()

func _plan_grass(x: float, z: float) -> void:
	if grass_density != sward.density: set_grass(grass_density)
	var c := Vector2i(floori(x / 32.0), floori(z / 32.0))
	var far := sward.reach() + 8.0
	var n := ceili(far / 32.0)
	if grass_density > 0.0:
		var order: Array[Vector2i] = []
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var k := c + Vector2i(i, j)
				if not grass.has(k) and not grass_jobs.has(k) and _off(k, x, z) < far: order.append(k)
		order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _off(a, x, z) < _off(b, x, z))
		for k in order.slice(0, maxi(24 - grass_jobs.size(), 0)):
			grass_jobs[k] = WorkerThreadPool.add_task(func() -> void:
				var b := TerrainJob.grass(gen, k.x * 32.0, k.y * 32.0)
				if sward.rd == null: b.tufts = Sward.by_hand(b.soil, b.mask, hash(k))
				lock.lock()
				done.append(["grass", k, b])
				lock.unlock())
	for k: Vector2i in grass.keys():
		var d := _off(k, x, z)
		if d > far + 32.0 or grass_density == 0.0:
			grass[k].flora.queue_free()
			sward.lift(k)
			grass.erase(k)
		else:
			grass[k].flora.visible = d < FLORA
			sward.thin(k, d)
	for k: Vector2i in trodden:
		if grass.has(k): _stamp_built(k)
	trodden.clear()

func set_grass(density: float) -> void:
	grass_density = density
	sward.set_density(density)
	ground_mat.set_shader_parameter("grown", sward.reach() if density > 0.0 else 0.0)

func _finish_grass(k: Vector2i, bufs: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(grass_jobs[k])
	grass_jobs.erase(k)
	var n := Node3D.new()
	n.position = to_scene(k.x * 32.0, 0, k.y * 32.0)
	content.add_child(n)
	for kind: String in TerrainJob.FLORA:
		if bufs[kind]:
			var mi := _scatter(n, Foliage.clutter(kind), bufs[kind])
			mi.set_instance_shader_parameter("total", float(mi.multimesh.instance_count))
			if kind != "reed":
				mi.visibility_range_end = 70.0
				mi.visibility_range_end_margin = 6.0
	grass[k] = {"flora": n, "soil": bufs.soil, "mask": bufs.mask, "tufts": bufs.get("tufts", PackedFloat32Array())}
	_stamp_built(k)

var trodden := {}  ## patches where something was built or came down

## Marks the patches a building stands on, to be laid again.
func _tread(at: Vector3) -> void:
	for o: Vector2 in [Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3), Vector2(3, 3)]:
		trodden[Vector2i(floori((at.x + ox + o.x) / 32.0), floori((at.z + oz + o.y) / 32.0))] = true

## Lays a patch, with no grass under what people have built low over it.
func _stamp_built(k: Vector2i) -> void:
	var p: Dictionary = grass[k]
	var mask: PackedByteArray = p.mask
	var corner := to_scene(k.x * 32.0, 0, k.y * 32.0)
	for s: Node3D in structs.values():
		if not s.has_meta("low"): continue
		var at := s.position - corner
		if at.x < -4.0 or at.z < -4.0 or at.x > 36.0 or at.z > 36.0: continue
		var m := Vector2i(clampi(roundi(at.x), 0, 32), clampi(roundi(at.z), 0, 32))
		if at.y + s.get_meta("low") - p.soil.decode_float(8) - p.soil.decode_u16(16 + (m.y * 33 + m.x) * 12) / 65535.0 * p.soil.decode_float(12) > 0.6: continue
		if mask == p.mask: mask = mask.duplicate()
		var half: Vector2 = s.get_meta("half")
		TerrainJob.stamp_box(mask, at.x, at.z, half, s.rotation.y)
	sward.lay(k, p.soil, mask, p.tufts)

# ---------------------------------------------------------------- landmarks and buildings

func _plan_sites(x: float, z: float) -> void:
	for k: Vector3i in sites.keys():
		var s: Site = sites[k]
		var d := Vector2(s.lm.x - x, s.lm.z - z).length()
		s.set_near(d < 170.0)
		if d > 1100.0:
			_ray_out(s)
			s.queue_free()
			sites.erase(k)
	var c := Cfg.region_of(x, z)
	var far := {}
	for j in range(-2, 3):
		for i in range(-2, 3):
			var r := c + Vector2i(i, j)
			for lm: Dictionary in gen.landmarks(r):
				var d := Vector2(lm.x - x, lm.z - z).length()
				if d > 900.0 or sites.has(Vector3i(r.x, r.y, lm.q)):
					continue
				if d < 170.0:  # close enough to touch: it must exist, and be solid, now
					_add_site(r, lm).set_near(true)
				elif not far or d < far.d:
					far = {"r": r, "lm": lm, "d": d}
	if far:  # distant ones one per pass, which keeps frames smooth
		_add_site(far.r, far.lm)

func _add_site(r: Vector2i, lm: Dictionary) -> Site:
	var s := Site.new()
	s.setup(r, lm)
	s.position = to_scene(lm.x, lm.y, lm.z)
	content.add_child(s)
	sites[Vector3i(r.x, r.y, lm.q)] = s
	if rays: _ray_in(s)
	if session.regions.has(r) and session.regions[r].sites.has(lm.q):
		s.set_state(session.regions[r].sites[lm.q])
	s.know([r.x, r.y, lm.q] in session.me.get("ways", []))
	return s

## The circles that remember this player show it.
func known(ways: Array) -> void:
	for k: Vector3i in sites:
		sites[k].know([k.x, k.y, k.z] in ways, true)

func _region_opened(r: Vector2i) -> void:
	var g: Dictionary = session.regions[r]
	for id: String in g.structs:
		_struct_set(r, id, g.structs[id])
	for key: String in hidden.keys():
		if node_region(key) == r and not g.gone.has(key):
			_show_node(key, true)
	for key: String in g.gone:
		_show_node(key, false)
	for q: int in g.sites:
		var s: Variant = sites.get(Vector3i(r.x, r.y, q))
		if s:
			s.set_state(g.sites[q])

func _region_closed(r: Vector2i) -> void:
	var pre := "%d,%d/" % [r.x, r.y]
	built.erase(r)
	for k: String in structs.keys():
		if k.begins_with(pre):
			_ray_out(structs[k])
			structs[k].queue_free()
			structs.erase(k)
	for k: String in posts.keys():
		if k.begins_with(pre): _post_gone(k)

func _struct_gone(r: Vector2i, id: String) -> void:
	var k := "%d,%d/%s" % [r.x, r.y, id]
	if structs.has(k):
		_tread(structs[k].position)
		_ray_out(structs[k])
		structs[k].queue_free()
		structs.erase(k)
		var s: Dictionary = built[r][id]
		built[r].erase(id)
		_unsettle(r, s)

func _post_gone(k: String) -> void:
	_ray_out(posts[k][0])
	posts[k][0].queue_free()
	posts.erase(k)

func _unsettle(r: Vector2i, s: Dictionary) -> void:
	if not s.has("gx"): return
	if unsettled.is_empty(): _settle.call_deferred()
	var cells: Dictionary = unsettled.get_or_add(r, {})
	for x in range(s.gx - 1, s.gx + 2):
		for z in range(s.gz - 1, s.gz + 2):
			for y: int in [s.y - Building.UP * 2, s.y - Building.UP, s.y]: cells[Vector3i(x, y, z)] = true

## Once everything that arrived together is there: each piece near a change gets the mesh that fits its neighbours,
## and each corner the post that belongs there. A whole town takes a few frames.
func _settle() -> void:
	var until := Time.get_ticks_usec() + 3000
	for r: Vector2i in unsettled.keys():
		var cells: Dictionary = unsettled[r]
		var all: Dictionary = built.get(r, {})
		for c: Vector3i in cells.keys():
			if Time.get_ticks_usec() > until:
				get_tree().process_frame.connect(_settle, CONNECT_ONE_SHOT)
				return
			cells.erase(c)
			for t: String in ["wall", "floor", "stairs", "door"]:
				for e in 2 if t in Building.EDGES else 1:
					var id := Building.key(t, c.x, c.z, e, c.y)
					if not all.has(id): continue
					var s: Dictionary = all[id]
					_dress(structs["%d,%d/%s" % [r.x, r.y, id]], s.t, s.get("mat", 0), posmod(s.gx * 5 + s.gz * 3 + s.y, Pieces.LOOKS), Pieces.fit(all, s))
			var k := "%d,%d/%d,%d,%d" % [r.x, r.y, c.x, c.z, c.y]
			var what := Pieces.corner(all, c.x, c.z, c.y)
			if posts.has(k):
				if posts[k][1] == what: continue
				_post_gone(k)
			if what.is_empty(): continue
			var n := Node3D.new()
			n.add_child(MeshInstance3D.new())
			n.position = to_scene(c.x * Cfg.CELL, c.y * 0.5, c.z * Cfg.CELL)
			content.add_child(n)
			posts[k] = [n, what]
			_dress(n, "post", what[0], posmod(c.x + c.z * 3 + c.y, Pieces.LOOKS), what[1])
		unsettled.erase(r)

## Gives a piece its mesh, when it is made: that happens on another thread, a frame or two from now.
func _dress(n: Node3D, t: String, mat: int, look: int, fits: int) -> void:
	var k := Meshes.struct_key(t, mat, look, fits)
	if n.get_meta("dress", "") == k: return
	n.set_meta("dress", k)
	var id := n.get_instance_id()  # it may be gone by then
	Pieces.order(t, mat, look, fits, func(mesh: ArrayMesh) -> void:
		var it := instance_from_id(id) as Node3D
		if it == null or it.get_meta("dress") != k: return
		mesh.set_meta("lasting", true)
		_ray_out(it)
		(it.get_child(0) as MeshInstance3D).mesh = mesh
		if it.has_meta("struct"):  # only now is it known how much grass it stands on
			var bulk := mesh.get_aabb()
			it.set_meta("low", bulk.position.y)
			it.set_meta("half", Vector2(maxf(-bulk.position.x, bulk.end.x), maxf(-bulk.position.z, bulk.end.z)))
			_tread(it.position)
		if rays: _ray_in(it))

static func struct_yaw(s: Dictionary) -> float:
	if s.has("yaw"):
		return s.yaw
	return PI / 2 if s.t in Building.EDGES and s.e == 1 else 0.0 if s.t in Building.EDGES else s.e * PI / 2

const HINGE := Vector3(-0.66, 0, 0)
const SWING := 1.75

func _struct_set(r: Vector2i, id: String, s: Dictionary) -> void:
	var was: Node3D = structs.get("%d,%d/%s" % [r.x, r.y, id])
	if was and s.t == "door" and was.get_meta("mat") == s.get("mat", 0):  # the same leaf, swinging
		var tw := was.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		swung.emit(was.position)
		tw.tween_property(was, "rotation:y", struct_yaw(s) + (SWING if s.get("open", false) else 0.0), 0.45)
		return
	_struct_gone(r, id)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	body.add_child(mi)
	if s.t == "foundation":  # damp climbs from the earth it stands in
		mi.set_instance_shader_parameter("ground", gen.height((s.gx + 0.5) * Cfg.CELL, (s.gz + 0.5) * Cfg.CELL) - s.y * 0.5)
	for b: Array in Meshes.struct_boxes(s.t):
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[1]
		cs.shape = sh
		cs.transform = Transform3D(Basis(Vector3.UP, b[2] if b.size() > 2 else 0.0) * Basis(Vector3.RIGHT, b[3] if b.size() > 3 else 0.0), b[0])
		body.add_child(cs)
	if s.t == "stairs":  # a smooth ramp underfoot
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = PackedVector3Array([Vector3(-1.2, 0, -2), Vector3(1.2, 0, -2), Vector3(-1.2, 0, 2), Vector3(1.2, 0, 2), Vector3(-1.2, 3, 2), Vector3(1.2, 3, 2)])
		cs.shape = sh
		body.add_child(cs)
	if s.t in ["campfire", "furnace"]:
		var flame := Site.fire(Vector3(0, 0.35 if s.t == "campfire" else 0.5, 0 if s.t == "campfire" else 0.72), 0.55 if s.t == "campfire" else 0.3)
		body.add_child(flame)
		if s.t == "campfire": fires.append(flame)
	if s.t == "keg":
		body.add_child(_fuse())
	var at := Building.pos(s)
	body.position = to_scene(at[0], at[1], at[2])
	body.rotation.y = struct_yaw(s)
	if s.t == "door":  # the leaf turns about its hinge
		for c: Node3D in body.get_children(): c.position -= HINGE
		body.position += body.basis * HINGE
		if s.get("open", false): body.rotation.y += SWING
	body.set_meta("struct", [r, id])
	if s.has("gx"): body.set_meta("mat", s.get("mat", 0))
	content.add_child(body)
	structs["%d,%d/%s" % [r.x, r.y, id]] = body
	built.get_or_add(r, {})[id] = s
	if s.has("gx"): _unsettle(r, s)
	else: _dress(body, s.t, 0, 0, 0)

## A shard glowing in the lid, faster and brighter as it goes.
static func _fuse() -> Node3D:
	var n := MeshInstance3D.new()
	var st := Meshes.begin()
	Meshes.prism(st, Transform3D(Basis(Vector3.BACK, 0.2), Vector3(-0.06, 0.76, 0)), Vector3(0.16, 0.34, 0.16), 5, 0.0, Color(0.35, 0.95, 1.0))
	n.mesh = Meshes.finish(st, Meshes.glowing())
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.95, 1.0)
	l.omni_range = 6.0
	l.position = Vector3(0, 1.0, 0)
	n.add_child(l)
	l.ready.connect(func() -> void:
		var tw := l.create_tween()
		for i in 22:
			var beat := maxf(0.5 - i * 0.024, 0.06)
			tw.tween_property(l, "light_energy", 1.2 + i * 0.22, beat * 0.4)
			tw.tween_property(l, "light_energy", 0.2, beat * 0.6))
	return n

func _exit_tree() -> void:
	Pieces.finish()
	for id: int in jobs.values() + grass_jobs.values():
		WorkerThreadPool.wait_for_task_completion(id)
