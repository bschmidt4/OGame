class_name Rays
extends CompositorEffect
## Hardware ray tracing: soft sun shadows, open and closed corners, light bounced between surfaces,
## and mirrors in water. The card is given the real shapes of the land, trees, ruins and buildings;
## client/gpu/rays_*.glsl follow rays through them. Runs only where the card can (Rays.able()), and
## then the shapes held here stop casting ordinary shadows, which are left to people and creatures.

const BLOCK := 8        ## surfaces one mesh may have
const BLOCKS := 1536
const MOST := 12000     ## things standing in the scene at once
const SOLID := 1
const WATER := 2
const LEAF_PX := 256
const NO_TABLE := 1 << 32  ## ray queries use no table of hit shaders, but the engine wants a range that is not zero

## One mesh on the card.
class Shape:
	var arrays: Array = []  # [[vertices, indices, colours, uvs, kind, tint, leaf, cut]], until it is sent
	var ids: Array[RID] = []
	var blas := RID()
	var block := -1
	var users := 0

var rd: RenderingDevice
var lock := Mutex.new()
var shapes := {}     # Mesh or key -> Shape
var placed := {}     # key -> {shape, list: Array[RDAccelerationStructureInstance]}
var coming: Array[Shape] = []
var going: Array[Shape] = []
var free_blocks: Array[int] = []
var stale := true
var leaves: Array[Image] = []
var leaf_names := {}
var last_build := 0
# what the light is like, set by the game
var look := {"sun": Vector3.UP, "sunlight": Color.WHITE, "ambient": Color.GRAY, "low": Color.GRAY, "wet": 0.0, "clouds": Vector4.ZERO, "cloud_tex": RID()}
var shift := Vector3.ZERO
var forget := true
var sea := Cfg.WATER
# the render thread's own
var light := Texture2DRD.new()
var sun := Texture2DRD.new()
var mirror := Texture2DRD.new()
var _ids := {}
var _tex := {}
var _size := Vector2i.ZERO
var _frame := 0
var _last := Projection.IDENTITY
var _params: RID
var shown := false
var took := {}  # for tests: how many of each thing were done

static func able() -> bool:
	var d := RenderingServer.get_rendering_device()
	return d != null and d.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY) and d.has_feature(RenderingDevice.SUPPORTS_BUFFER_DEVICE_ADDRESS)

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	needs_normal_roughness = true
	access_resolved_depth = true
	rd = RenderingServer.get_rendering_device()
	for i in BLOCKS: free_blocks.append(BLOCKS - 1 - i)
	for n: String in Foliage.TWIGS:
		leaf_names[n] = leaves.size()
		var im: Image = Foliage.leaf_tex(n).get_image()
		im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		var from := im.get_data()
		var o := im.get_mipmap_offset(roundi(log(float(im.get_width()) / LEAF_PX) / log(2.0))) + 3
		var a := PackedByteArray()
		a.resize(LEAF_PX * LEAF_PX)
		for k in a.size(): a[k] = from[o + k * 4]
		leaves.append(Image.create_from_data(LEAF_PX, LEAF_PX, false, Image.FORMAT_R8, a))

# ---------------------------------------------------------------- the scene, from the main thread

## Stands a mesh in the scene. arrays: surfaces as given to the mesh, if to hand, so nothing is read back.
func put(key: String, mesh: Mesh, where: Array[Transform3D], mask := SOLID, arrays: Array = []) -> void:
	drop(key)
	var s: Shape = shapes.get(mesh)
	if s == null:
		s = _shape(mesh, arrays)
		if s == null:
			return
		shapes[mesh] = s
	var list: Array[RDAccelerationStructureInstance] = []
	for t in where:
		var i := RDAccelerationStructureInstance.new()
		i.transform = t
		i.mask = mask
		i.hit_sbt_range = NO_TABLE
		i.id = s.block * BLOCK
		i.flags = RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT
		list.append(i)
	lock.lock()
	s.users += 1
	placed[key] = {"shape": s, "mesh": mesh, "list": list}
	stale = true
	lock.unlock()

func drop(key: String) -> void:
	if not placed.has(key):
		return
	lock.lock()
	var s: Shape = placed[key].shape
	s.users -= 1
	if s.users == 0 and not placed[key].mesh.has_meta("lasting"):
		shapes.erase(placed[key].mesh)
		going.append(s)
	placed.erase(key)
	stale = true
	lock.unlock()

## Moves the nth thing under a key, or takes it out of sight.
func move(key: String, n: int, t: Transform3D, seen := true) -> void:
	if not placed.has(key) or n >= placed[key].list.size():
		return
	lock.lock()
	placed[key].list[n].transform = t
	placed[key].list[n].mask = SOLID if seen else 0
	stale = true
	lock.unlock()

## The scene's origin moved.
func slide(d: Vector3) -> void:
	lock.lock()
	for p: Dictionary in placed.values():
		for i: RDAccelerationStructureInstance in p.list: i.transform = i.transform.translated(d)
	shift += d
	stale = true
	lock.unlock()

func _shape(mesh: Mesh, given: Array) -> Shape:
	if free_blocks.is_empty():
		return null
	var s := Shape.new()
	for i in mini(mesh.get_surface_count(), BLOCK):
		var a: Array = given[i] if i < given.size() else mesh.get_meta("arrays")[i] if mesh.has_meta("arrays") else mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if v.is_empty():
			continue
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] else PackedColorArray()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
		var kind := 0
		var tint := Color(1, 1, 1, 1)
		var leaf := 0
		var cut := 0.42
		var m := mesh.surface_get_material(i) as ShaderMaterial
		if m:
			match m.shader.resource_path.get_file():
				"ground.gdshader": kind = 1
				"surface.gdshader", "surface_grounded.gdshader":
					col = Mason.seen(a, m)
					var lift: Variant = m.get_shader_parameter("tint")
					if lift is Color: tint = lift.srgb_to_linear()
				"leaf.gdshader":
					kind = 2
					for n: String in leaf_names:
						if Foliage.leaf_tex(n) == m.get_shader_parameter("tex"): leaf = leaf_names[n]
					tint = Color(0.8, 0.8, 0.8)
				"lava.gdshader":
					kind = 3
					tint = Color(1.0, 0.24, 0.03, 3.0)
				"toon.gdshader":
					var t: Variant = m.get_shader_parameter("tint")
					if t is Color: tint = t.srgb_to_linear()
					var g: Variant = m.get_shader_parameter("glow")
					if g is float and g > 0.5:
						kind = 3
						tint.a = g
		if kind == 2 and uv.is_empty(): kind = 0
		s.arrays.append([v, idx, col, uv, kind, tint, leaf, cut])
	if s.arrays.is_empty():
		return null
	lock.lock()
	s.block = free_blocks.pop_back()
	coming.append(s)
	lock.unlock()
	return s

# ---------------------------------------------------------------- on the render thread

func _send(s: Shape) -> void:
	var bits := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT | RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT
	var geo: Array[RDAccelerationStructureGeometry] = []
	var table := PackedByteArray()
	table.resize(64 * s.arrays.size())
	for i in s.arrays.size():
		var a: Array = s.arrays[i]
		var pos: PackedByteArray = a[0].to_byte_array()
		var idx: PackedByteArray = a[1].to_byte_array()
		var vb := rd.vertex_buffer_create(pos.size(), pos, bits)
		var ib := rd.index_buffer_create(a[1].size(), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, idx, false, bits)
		s.ids.append(vb); s.ids.append(ib)
		table.encode_s64(i * 64, rd.buffer_get_device_address(vb))
		table.encode_s64(i * 64 + 8, rd.buffer_get_device_address(ib))
		for k in [2, 3]:
			if a[k].size() > 0 and (k == 2 or a[4] == 2):
				var bytes: PackedByteArray = a[k].to_byte_array()
				var b := rd.storage_buffer_create(bytes.size(), bytes, 0, RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT)
				s.ids.append(b)
				table.encode_s64(i * 64 + k * 8, rd.buffer_get_device_address(b))
		for k in 4: table.encode_float(i * 64 + 32 + k * 4, a[5][k])
		table.encode_u32(i * 64 + 48, a[4])
		table.encode_u32(i * 64 + 52, a[6])
		table.encode_float(i * 64 + 56, a[7])
		var g := RDAccelerationStructureGeometry.new()
		g.flags = 0 if a[4] == 2 else RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
		g.vertex_buffer = vb
		g.vertex_stride = 12
		g.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		g.vertex_count = a[0].size()
		g.index_buffer = ib
		g.index_count = a[1].size()
		geo.append(g)
	rd.buffer_update(_ids.parts, s.block * BLOCK * 64, table.size(), table)
	s.blas = rd.blas_create(geo, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	rd.blas_build(s.blas)
	s.arrays = []

func _start() -> void:
	for n: String in ["trace", "settle", "smooth"]:
		var f: RDShaderFile = load("res://client/gpu/rays_%s.glsl" % n)
		_ids[n] = rd.shader_create_from_spirv(f.get_spirv())
		_ids[n + "_pipe"] = rd.compute_pipeline_create(_ids[n])
	_ids.parts = rd.storage_buffer_create(BLOCKS * BLOCK * 64)
	_ids.tlas = rd.tlas_create(MOST, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	_params = rd.uniform_buffer_create(64 * 3 + 16 * 9)
	_ids.params = _params
	var s := RDSamplerState.new()
	_ids.point = rd.sampler_create(s)
	s = RDSamplerState.new()
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_ids.soft = rd.sampler_create(s)
	var t := RDTextureFormat.new()
	t.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	t.width = LEAF_PX; t.height = LEAF_PX
	t.array_layers = leaves.size()
	t.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var data: Array[PackedByteArray] = []
	for im in leaves: data.append(im.get_data())
	_ids.leaf = rd.texture_create(t, RDTextureView.new(), data)
	t = RDTextureFormat.new()
	t.width = 1; t.height = 1
	t.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_ids.white = rd.texture_create(t, RDTextureView.new(), [PackedByteArray([255])])

func _resize(to: Vector2i) -> void:
	var old := _tex.values()
	_tex.clear()
	_size = to
	forget = true
	var t := RDTextureFormat.new()
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	t.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	for k: String in ["light", "sun", "shape", "light0", "sun0", "light1", "sun1", "light2", "sun2", "light3", "sun3", "mirror", "light_out", "sun_out"]:
		var half := not k.ends_with("_out")
		t.width = ceili(to.x / 2.0) if half else to.x
		t.height = ceili(to.y / 2.0) if half else to.y
		_tex[k] = rd.texture_create(t, RDTextureView.new())
	light.texture_rd_rid = _tex.light_out
	sun.texture_rd_rid = _tex.sun_out
	mirror.texture_rd_rid = _tex.mirror
	for id: RID in old: rd.free_rid(id)

func _render_callback(_type: int, data: RenderData) -> void:
	var bufs := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if bufs == null or scene == null or bufs.get_internal_size().x < 16:
		return
	if not _ids.has("trace"):
		_start()
	if bufs.get_internal_size() != _size:
		_resize(bufs.get_internal_size())
	if not _refresh():
		return
	var depth := bufs.get_depth_texture(false)  # the resolved one: the many-sampled one read as stripes
	var normals := bufs.get_texture("forward_clustered", "normal_roughness")
	_frame += 1
	var cam := scene.get_cam_transform()
	var clip := scene.get_cam_projection() * Projection(cam.affine_inverse())
	var half := Vector2(ceili(_size.x / 2.0), ceili(_size.y / 2.0))
	lock.lock()
	var moved := shift
	var lost := forget
	shift = Vector3.ZERO
	forget = false
	var k := look.duplicate()
	lock.unlock()
	var u := PackedFloat32Array()
	for m: Projection in [clip.inverse(), clip, _last]:
		for c in 4:
			for r in 4: u.append(m[c][r])
	_last = clip
	var sl: Color = k.sunlight
	var am: Color = k.ambient
	var lo: Color = k.low
	var cl: Vector4 = k.clouds
	u.append_array([cam.origin.x, cam.origin.y, cam.origin.z, _frame % 1024, -moved.x, -moved.y, -moved.z, 1.0 if lost else 0.0,
		k.sun.x, k.sun.y, k.sun.z, 0.011, sl.r, sl.g, sl.b, 0.0, am.r, am.g, am.b, 0.0, lo.r, lo.g, lo.b, k.wet,
		cl.x, cl.y, cl.z, cl.w, _size.x, _size.y, half.x, half.y, sea, absf(scene.get_cam_projection()[1][1]) * half.y * 0.5, 0.0, 0.0])
	var bytes := u.to_byte_array()
	rd.buffer_update(_params, 0, bytes.size(), bytes)
	var b := Projection(cam.basis)
	var turn := PackedFloat32Array()
	for c in 4:
		for r in 4: turn.append(b[c][r])
	var pc := turn.to_byte_array()
	var clouds: RID = k.cloud_tex if k.cloud_tex.is_valid() and rd.texture_is_valid(k.cloud_tex) else _ids.white
	_pass("trace", half, pc, [[12, _ids.tlas], [8, _ids.parts], depth, normals, [1, _ids.leaf], [2, clouds], ["light"], ["sun"], ["shape"], ["mirror"]])
	var now := _frame % 2
	_pass("settle", half, PackedByteArray(), ["light", "sun", "shape", "light%d" % (1 - now), "sun%d" % (1 - now), depth, ["light%d" % now], ["sun%d" % now]])
	var from := str(now)
	for i in 3:
		var to := str(2 + i % 2)
		_pass("smooth", half, pc + PackedInt32Array([1 << i, 0, 0, 0]).to_byte_array(), ["light" + from, "sun" + from, "shape", depth, normals, ["light" + to], ["sun" + to]])
		from = to
	_pass("smooth", Vector2(_size), pc + PackedInt32Array([1, 1, 0, 0]).to_byte_array(), ["light" + from, "sun" + from, "shape", depth, normals, ["light_out"], ["sun_out"]])
	took["frames"] = took.get("frames", 0) + 1

## Sends what has arrived, a few a frame, and rebuilds the scene if anything in it moved.
func _refresh() -> bool:
	lock.lock()
	var batch: Array[Shape] = []
	while coming and batch.size() < (400 if took.get("builds", 0) == 0 else 10): batch.append(coming.pop_front())
	lock.unlock()
	for s in batch: _send(s)
	var now := Time.get_ticks_msec()
	if (stale or batch) and now - last_build > 90:
		var all: Array[RDAccelerationStructureInstance] = []
		lock.lock()
		stale = false
		for p: Dictionary in placed.values():
			if not p.shape.blas.is_valid():
				stale = true
				continue
			for i: RDAccelerationStructureInstance in p.list:
				i.blas = p.shape.blas
				if i.mask and all.size() < MOST: all.append(i)
		var old := going
		going = []
		lock.unlock()
		if all.is_empty():
			going = old
			return false
		rd.tlas_build(_ids.tlas, all)
		last_build = now
		took["builds"] = took.get("builds", 0) + 1
		took["things"] = all.size()
		for s in old:
			if s.blas.is_valid(): rd.free_rid(s.blas)
			for id in s.ids: rd.free_rid(id)
			lock.lock()
			coming.erase(s)
			free_blocks.append(s.block)
			lock.unlock()
	return took.get("builds", 0) > 0

## One dispatch over a picture. Inputs bind from 1 upwards: a name or a texture to read, [name] to write, [type, id].
func _pass(n: String, over: Vector2, pc: PackedByteArray, what: Array) -> void:
	var list: Array[RDUniform] = [Clouds.uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_params])]
	for i in what.size():
		var w: Variant = what[i]
		var read := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		if w is RID: list.append(Clouds.uniform(read, i + 1, [_ids.point, w]))
		elif w is String: list.append(Clouds.uniform(read, i + 1, [_ids.point, _tex[w]]))
		elif w.size() == 1: list.append(Clouds.uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, i + 1, [_tex[w[0]]]))
		elif w[0] == 1 or w[0] == 2: list.append(Clouds.uniform(read, i + 1, [_ids.soft, w[1]]))
		else: list.append(Clouds.uniform(w[0], i + 1, [w[1]]))
	var set_ := UniformSetCacheRD.get_cache(_ids[n], 0, list)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _ids[n + "_pipe"])
	rd.compute_list_bind_uniform_set(l, set_, 0)
	if pc: rd.compute_list_set_push_constant(l, pc, pc.size())
	rd.compute_list_dispatch(l, ceili(over.x / 8.0), ceili(over.y / 8.0), 1)
	rd.compute_list_end()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		light.texture_rd_rid = RID(); sun.texture_rd_rid = RID(); mirror.texture_rd_rid = RID()
		for k: String in _tex: rd.free_rid(_tex[k])
		if _ids.has("tlas"): rd.free_rid(_ids.tlas)
		var seen := {}
		for p: Dictionary in placed.values(): seen[p.shape] = true
		for s: Shape in shapes.values(): seen[s] = true
		for s in going: seen[s] = true
		for s: Shape in seen:
			if s.blas.is_valid(): rd.free_rid(s.blas)
			for id in s.ids: rd.free_rid(id)
		for k: String in ["trace", "settle", "smooth", "parts", "params", "point", "soft", "leaf", "white"]:
			if _ids.has(k): rd.free_rid(_ids[k])

## One of the pictures as it stands, for tests. Call it between frames.
func picture(k: String) -> Image:
	var half := not k.ends_with("_out")
	return Image.create_from_data(ceili(_size.x / 2.0) if half else _size.x, ceili(_size.y / 2.0) if half else _size.y, false, Image.FORMAT_RGBAH, rd.texture_get_data(_tex[k], 0))
