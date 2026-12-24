class_name Clouds
extends RefCounted
## Real clouds: a volume of noise on the graphics card, marched into a map of the whole sky a few
## tiles a frame. Two finished maps are faded across, each slid along with the wind and the camera,
## so the sky moves smoothly while every ray can take its time. The same volume shades the land.

const SHADE := 8192.0  ## metres of land under the shadow map
const SHADE_PX := 256
const TILE := 8  ## the map is done in TILE x TILE pieces
const LOOP := 72000.0
const MID := 1900.0  ## about how high the clouds we see are, for sliding maps along

var on := false
var rd: RenderingDevice
var maps: Array[Texture2DRD] = []
var shade := Texture2DRD.new()
var state := [{}, {}, {}]  # what each map was made for: {at, eye}
var turn := 0       # the map being made
var piece := 0
var made := 0
var size := 0
var steps := 64
var per_frame := 2
var sky: ShaderMaterial
var shade_at := Vector2.ZERO
var shade_time := 0.0
var area := Vector4.ZERO
var clock := 0.0
# owned by the render thread
var _ids := {}
var _sets: Array[RID] = []

func _init(to: ShaderMaterial) -> void:
	sky = to
	rd = RenderingServer.get_rendering_device()
	on = rd != null
	sky.set_shader_parameter("clouds_on", 0.0)
	RenderingServer.global_shader_parameter_set("cloud_area", Vector4(0, 0, 1.0 / SHADE, 0))
	if on:
		for i in 3: maps.append(Texture2DRD.new())

## px: width of the sky map. A map is finished every 64 / tiles frames.
func set_quality(px: int, n: int, tiles: int) -> void:
	steps = n
	per_frame = tiles
	if not on or px == size:
		return
	size = px
	piece = 0
	made = 0
	RenderingServer.call_on_render_thread(_make.bind(px))

func update(x: float, y: float, z: float, now: float, sun: Vector3, cover: Array, storm: float) -> void:
	if not on or size == 0:
		return
	var wind := Weather.WIND
	if piece == 0:
		state[turn] = {"at": now, "x": x, "z": z}
		var e := [fposmod(x - now * wind.x, LOOP), y, fposmod(z - now * wind.y, LOOP)]
		var u := PackedFloat32Array([e[0], e[1], e[2], 0.0, sun.x, sun.y, sun.z, 0.0, cover[0], cover[1], cover[2], storm, fposmod(made * 0.618, 1.0), 0, 0, 0]).to_byte_array()
		RenderingServer.call_on_render_thread(_begin.bind(u))
		shade_at = Vector2(x, z)
		shade_time = now
	var count := TILE * TILE if made == 0 else per_frame  # the first map all at once
	RenderingServer.call_on_render_thread(_march.bind(turn, piece, count, size, steps))
	piece += count
	if piece >= TILE * TILE:
		piece = 0
		made += 1
		turn = (turn + 1) % 3
		clock = now
	if made == 0:
		return
	var b := (turn + 2) % 3
	var a := (turn + 1) % 3 if made > 1 else b
	sky.set_shader_parameter("cloud_a", maps[a])
	sky.set_shader_parameter("cloud_b", maps[b])
	sky.set_shader_parameter("cloud_mix", float(piece) / (TILE * TILE))
	for k: Array in [["slide_a", a], ["slide_b", b]]:  # how far the clouds have gone past us since
		var s: Dictionary = state[k[1]]
		sky.set_shader_parameter(k[0], Vector2(x - s.x - (now - s.at) * wind.x, z - s.z - (now - s.at) * wind.y) / MID)
	sky.set_shader_parameter("clouds_on", 1.0)

## Where the shadow map lies in the scene, whose origin is at (ox, oz) in the world.
func shade_scene(ox: float, oz: float, now: float, strength: float) -> void:
	if not on or made == 0:
		return
	var w := Weather.WIND * (now - shade_time)
	RenderingServer.global_shader_parameter_set("cloud_shade", shade)
	area = Vector4(shade_at.x + w.x - ox, shade_at.y + w.y - oz, 1.0 / SHADE, strength)
	RenderingServer.global_shader_parameter_set("cloud_area", area)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and on:
		for m in maps: m.texture_rd_rid = RID()
		shade.texture_rd_rid = RID()
		RenderingServer.call_on_render_thread(_free_all.bind(rd, _ids))

# ---------------------------------------------------------------- on the render thread

static func _free_all(dev: RenderingDevice, ids: Dictionary) -> void:
	for k: String in ["map0", "map1", "map2", "shade", "shape", "detail", "weather", "linear", "params", "noise_sh", "sky_sh", "shade_sh"]:
		if ids.has(k): dev.free_rid(ids[k])

func _tex(w: int, h: int, d: int, f: RenderingDevice.DataFormat) -> RID:
	var t := RDTextureFormat.new()
	t.texture_type = RenderingDevice.TEXTURE_TYPE_3D if d > 1 else RenderingDevice.TEXTURE_TYPE_2D
	t.width = w; t.height = h; t.depth = d
	t.format = f
	t.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	return rd.texture_create(t, RDTextureView.new())

static func uniform(type: RenderingDevice.UniformType, binding: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for i: RID in ids: u.add_id(i)
	return u

func _make(px: int) -> void:
	if not _ids.has("noise_sh"):
		for k: Array in [["noise", preload("res://client/gpu/cloud_noise.glsl")], ["sky", preload("res://client/gpu/cloud_sky.glsl")], ["shade", preload("res://client/gpu/cloud_shadow.glsl")]]:
			_ids[k[0] + "_sh"] = rd.shader_create_from_spirv(k[1].get_spirv())
			_ids[k[0] + "_pipe"] = rd.compute_pipeline_create(_ids[k[0] + "_sh"])
		_ids.shape = _tex(128, 128, 128, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
		_ids.detail = _tex(64, 64, 64, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
		_ids.weather = _tex(512, 512, 1, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
		var s := RDSamplerState.new()
		s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		s.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
		s.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
		s.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
		_ids.linear = rd.sampler_create(s)
		_ids.params = rd.uniform_buffer_create(64)
		var img := RenderingDevice.UNIFORM_TYPE_IMAGE
		var n := rd.uniform_set_create([uniform(img, 0, [_ids.shape]), uniform(img, 1, [_ids.detail]), uniform(img, 2, [_ids.weather])], _ids.noise_sh, 0)
		var l := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(l, _ids.noise_pipe)
		rd.compute_list_bind_uniform_set(l, n, 0)
		for job: Array in [[0, 128, 128], [1, 64, 64], [2, 512, 1]]:
			for z: int in job[2]:
				rd.compute_list_set_push_constant(l, PackedInt32Array([job[0], z, job[1], 0]).to_byte_array(), 16)
				rd.compute_list_dispatch(l, ceili(job[1] / 8.0), ceili(job[1] / 8.0), 1)
		rd.compute_list_end()
		_ids.shade = _tex(SHADE_PX, SHADE_PX, 1, RenderingDevice.DATA_FORMAT_R8_UNORM)
		shade.texture_rd_rid = _ids.shade
		_ids.shade_set = _field("shade_sh", _ids.shade)
	_sets.clear()
	for i in 3:
		var k := "map%d" % i
		maps[i].texture_rd_rid = RID()
		if _ids.has(k): rd.free_rid(_ids[k])
		_ids[k] = _tex(px, px, 1, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
		maps[i].texture_rd_rid = _ids[k]
		_sets.append(_field("sky_sh", _ids[k]))

func _field(sh: String, out: RID) -> RID:
	var s := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	return rd.uniform_set_create([uniform(s, 0, [_ids.linear, _ids.shape]), uniform(s, 1, [_ids.linear, _ids.detail]), uniform(s, 2, [_ids.linear, _ids.weather]),
		uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 3, [_ids.params]), uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 4, [out])], _ids[sh], 0)

func _begin(u: PackedByteArray) -> void:
	rd.buffer_update(_ids.params, 0, u.size(), u)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _ids.shade_pipe)
	rd.compute_list_bind_uniform_set(l, _ids.shade_set, 0)
	var pc := PackedFloat32Array([SHADE]).to_byte_array()
	pc.append_array(PackedInt32Array([SHADE_PX, 0, 0]).to_byte_array())
	rd.compute_list_set_push_constant(l, pc, 16)
	rd.compute_list_dispatch(l, SHADE_PX / 8, SHADE_PX / 8, 1)
	rd.compute_list_end()

func _march(which: int, first: int, count: int, px: int, n: int) -> void:
	if which >= _sets.size():
		return
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _ids.sky_pipe)
	rd.compute_list_bind_uniform_set(l, _sets[which], 0)
	var w := px / TILE
	for i in range(first, mini(first + count, TILE * TILE)):
		rd.compute_list_set_push_constant(l, PackedInt32Array([i % TILE * w, i / TILE * w, px, n]).to_byte_array(), 16)
		rd.compute_list_dispatch(l, w / 8, w / 8, 1)
	rd.compute_list_end()
