class_name Sward
extends Node3D
## Grass. The graphics card keeps a little about every metre of ground within reach (TerrainJob.grass) and
## each frame picks from it the tufts that stand on the screen and aren't hidden (client/gpu/sward_pick.glsl),
## into three lists drawn with fewer and fewer corners to a blade (client/shaders/sward.gdshader). Nothing is
## counted, sorted or moved here. Where a card can't do that, patches of tufts are laid out once instead.

const ACROSS := 16                    ## patches along the ring of soil on the card: 512 m
const WORDS := 4 + 33 * 33 * 3 + 1024  ## to a patch
const CLUMP := 1.6                    ## metres between the centres that tufts take after
const PIECES := [4, 2, 1]             ## to a blade: near, further, far
const LOOSE := 0.45                   ## metres between tufts laid out by hand

var density := -1.0  ## see set_density
var ox := 0.0   ## where the scene's origin lies in the world
var oz := 0.0
var veil: Veil = null  ## give it to Daylight.lend, or nothing is known to be hidden
var wake := Wake.new()  ## who has walked through it
var see_all := false   ## for tests: leave nothing out for being hidden
var tell := false      ## for tests: count what grows and what is in view too
var mats: Array[ShaderMaterial] = []
var rd: RenderingDevice
var _full := 7.0   # metres of grass at its thickest
var _step := 0.092   # metres between tufts there
var _reach := 150.0
var _most := 0      # tufts a list has room for
var _lists: Array[MultiMeshInstance3D] = []
var _slide := Vector3.ZERO
var _last := 0      # when the last frame was picked
var _by_hand := {}  # patch -> node, where the card can't
var _ids := {}      # the render thread's own

## laid_out: do without picking even where the card could, to see what that looks like.
func _init(laid_out := false) -> void:
	rd = null if laid_out else RenderingServer.get_rendering_device()
	for i in 3:
		var m := ShaderMaterial.new()
		m.shader = preload("res://client/shaders/sward.gdshader")
		m.set_shader_parameter("paint", Meshes.paint())
		mats.append(m)
	if rd == null: return
	veil = Veil.new()
	for i in 3:
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = MultiMesh.new()
		mi.material_override = mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-9e3, -9e3, -9e3), Vector3(18e3, 18e3, 18e3))
		add_child(mi)
		_lists.append(mi)
	RenderingServer.frame_pre_draw.connect(_pick)

## 0: none. About 0.35 suits a weak card, 1 a strong one.
func set_density(to: float) -> void:
	density = to
	visible = to > 0.0
	_full = 3.0 + 4.0 * to
	_step = 0.115 * pow(maxf(to, 0.05), -0.4)
	_reach = minf(95.0 + 70.0 * to, 185.0)
	for m in mats:
		m.set_shader_parameter("reach", reach())
		m.set_shader_parameter("loose", 0.0 if rd else _full)
	if rd == null or to <= 0.0: return
	var most := int(PI * _full * _full / (_step * _step) * 1.4)
	if most == _most: return
	_most = most
	for i in 3:
		var id := _lists[i].multimesh.get_rid()
		RenderingServer.multimesh_allocate_data(id, _most, RenderingServer.MULTIMESH_TRANSFORM_3D, false, false, true)
		RenderingServer.multimesh_set_mesh(id, Foliage.blades(PIECES[i]).get_rid())
		RenderingServer.multimesh_set_custom_aabb(id, _lists[i].custom_aabb)

## How far off the last blades stand.
func reach() -> float:
	return _reach if rd else minf(_reach, 94.0)

## Bytes the card sets aside for tufts.
func room() -> int:
	return _most * 48 * _lists.size()

## Puts a patch of ground in, or puts it in again with less room for grass. tufts: laid out by hand.
func lay(k: Vector2i, soil: PackedByteArray, mask: PackedByteArray, tufts := PackedFloat32Array()) -> void:
	if rd:
		RenderingServer.call_on_render_thread(_store.bind(k, soil + mask))
		return
	lift(k)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Foliage.blades(PIECES[1])
	mm.custom_aabb = AABB(Vector3(0, soil.decode_float(8) - 1.0, 0), Vector3(32, soil.decode_float(12) + 3.0, 32))
	mm.instance_count = tufts.size() / 12
	if tufts: mm.buffer = tufts
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mats[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(k.x * 32.0 - ox, 0, k.y * 32.0 - oz)
	add_child(mi)
	_by_hand[k] = mi

## Spares the card the tufts of a patch laid out by hand that the shader would drop for being d metres off.
func thin(k: Vector2i, d: float) -> void:
	if not _by_hand.has(k): return
	var mm: MultiMesh = _by_hand[k].multimesh
	mm.visible_instance_count = ceili(mm.instance_count * minf(pow(_full / maxf(d, _full), 1.3) + 0.07, 1.0))

func lift(k: Vector2i) -> void:
	if _by_hand.has(k):
		_by_hand[k].queue_free()
		_by_hand.erase(k)

## The scene's origin moved.
func slide(d: Vector3, x: float, z: float) -> void:
	wake.slide(d)
	ox = x
	oz = z
	_slide += d
	for n: Node3D in _by_hand.values(): n.position += d

## Where a card can't pick: a patch of tufts in no order, so that any first part of them is a thinner patch.
## The same twelve numbers to a tuft that sward_pick.glsl writes. Runs on worker threads.
static func by_hand(soil: PackedByteArray, mask: PackedByteArray, seed_: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var low := soil.decode_float(8)
	var span := soil.decode_float(12) / 65535.0
	var n := int(32.0 / LOOSE)
	var order := PackedInt32Array(range(n * n))
	for i in range(n * n - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var q := order[i]
		order[i] = order[j]
		order[j] = q
	for q in order:
		var x := (q % n + rng.randf()) * 32.0 / n
		var z := (q / n + rng.randf()) * 32.0 / n
		var luck := rng.randf()
		var o := 16 + (roundi(z) * 33 + roundi(x)) * 12
		var grow := soil[o + 7] / 255.0
		if luck >= grow * mask[mini(int(z * 2.0), 63) * 64 + mini(int(x * 2.0), 63)] / 255.0: continue
		var sx := soil.decode_s16(o + 8) / 8191.0
		var sz := soil.decode_s16(o + 10) / 8191.0
		var h := low + soil.decode_u16(o) * span + (x - roundi(x)) * sx + (z - roundi(z)) * sz
		var tall := soil[o + 2] / 255.0 * (0.8 + 0.5 * rng.randf()) * lerpf(0.45, 1.0, minf(grow * 1.4, 1.0))
		var shade := 0.90 + 0.20 * rng.randf()
		var rgb := int(minf(soil[o + 4] * shade, 255)) | int(minf(soil[o + 5] * shade, 255)) << 8 | int(minf(soil[o + 6] * shade, 255)) << 16
		out.append_array([float(rng.randi() >> 8), sx, rng.randf_range(-0.2, 0.2), x, float(rgb), sz, rng.randf_range(-0.2, 0.2), h, 0.0, tall, LOOSE * 1.3, z])
	for i in range(0, out.size(), 12): out[i + 8] = 0.06 + 0.94 * i / out.size()  # when it goes, as the patch thins
	return out

# ---------------------------------------------------------------- each frame

func _pick() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or not is_visible_in_tree(): return
	var now := Time.get_ticks_usec()
	var eye := cam.global_position
	var bits := PackedFloat32Array()
	var planes := cam.get_frustum()
	for i: int in [0, 2, 3, 4, 5]:
		bits.append_array([planes[i].normal.x, planes[i].normal.y, planes[i].normal.z, planes[i].d])
	var home := [floori((ox + eye.x) / CLUMP), floori((oz + eye.z) / CLUMP)]  # 64 bits until they go to the card
	# people, creatures and swaying blades move at up to 9 m/s or so
	var slack := clampf((now - _last) * 9e-6, 0.05, 0.35)
	_last = now
	bits.append_array([eye.x, eye.y, eye.z, _reach, _slide.x, _slide.y, _slide.z, 0.0 if see_all else 1.0, _full, _step, 9.0, 36.0,
		home[0] * CLUMP - ox, home[1] * CLUMP - oz, CLUMP, slack])
	_slide = Vector3.ZERO
	var grids: Array[PackedByteArray] = []
	var level := 0
	while true:
		var s := _step * (1 << level)
		var n := ceili(_full * (2 << level) / s) * 2 + 2
		var first := [floori((ox + eye.x) / s) - n / 2, floori((oz + eye.z) / s) - n / 2]
		var pc := PackedInt32Array(first).to_byte_array()
		pc.append_array(PackedFloat32Array([first[0] * s - ox, first[1] * s - oz]).to_byte_array())
		pc.append_array(PackedInt32Array([level, n, _most, 0]).to_byte_array())
		grids.append(pc)
		if _full * (2 << level) >= _reach: break
		level += 1
	var where := PackedInt32Array([home[0], home[1], roundi(ox / 32.0), roundi(oz / 32.0)]).to_byte_array()
	var lists: Array[RID] = []
	for l in _lists: lists.append(l.multimesh.get_rid())
	RenderingServer.call_on_render_thread(_dispatch.bind(bits, where, grids, lists, veil, tell))

# ---------------------------------------------------------------- on the render thread

func _start() -> void:
	for n: String in ["pick", "tell"]:
		_ids[n] = rd.shader_create_from_spirv((load("res://client/gpu/sward_%s.glsl" % n) as RDShaderFile).get_spirv())
		_ids[n + "_pipe"] = rd.compute_pipeline_create(_ids[n])
	var bare := PackedByteArray()  # no patch is numbered like this
	bare.resize(ACROSS * ACROSS * WORDS * 4)
	for i in ACROSS * ACROSS: bare.encode_s32(i * WORDS * 4, 1 << 30)
	_ids.soil = rd.storage_buffer_create(bare.size(), bare)
	_ids.frame = rd.uniform_buffer_create(64 + 16 * 11 + 16 * Veil.LEVELS)
	_ids.tally = rd.storage_buffer_create(32)
	_ids.nothing = rd.storage_buffer_create(16)

func _store(k: Vector2i, bytes: PackedByteArray) -> void:
	if not _ids.has("soil"): _start()
	rd.buffer_update(_ids.soil, (posmod(k.x, ACROSS) + posmod(k.y, ACROSS) * ACROSS) * WORDS * 4, bytes.size(), bytes)

func _dispatch(bits: PackedFloat32Array, where: PackedByteArray, grids: Array[PackedByteArray], lists: Array[RID], v: Veil, all: bool) -> void:
	if not _ids.has("soil"): _start()
	var eye := Vector3(bits[20], bits[21], bits[22])
	v.slid -= Vector3(bits[24], bits[25], bits[26])
	for i in 3: bits[24 + i] = v.slid[i]
	var moved := (eye + v.slid).distance_to(v.eye)
	if not v.ready or moved > 3.0: bits[27] = 0.0  # a new place, not a step
	bits[35] += minf(moved, 1.0)
	bits.append_array([absf(v.lens.x), absf(v.lens.y), 0.0, 1.0 if all else 0.0])
	var u := PackedFloat32Array()
	for c in 4:
		for r in 4: u.append(v.clip[c][r])
	var bytes := u.to_byte_array() + bits.to_byte_array() + where + v.at.to_byte_array()
	bytes.resize(64 + 16 * 11 + 16 * Veil.LEVELS)
	rd.buffer_update(_ids.frame, 0, bytes.size(), bytes)
	rd.buffer_clear(_ids.tally, 0, 32)
	var sto := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	var on: Array[RDUniform] = [Clouds.uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_ids.frame]), Clouds.uniform(sto, 1, [_ids.soil]), Clouds.uniform(sto, 2, [v.buf if v.ready else _ids.nothing]), Clouds.uniform(sto, 3, [_ids.tally])]
	var told: Array[RDUniform] = [Clouds.uniform(sto, 0, [_ids.tally])]
	for i in 3:
		on.append(Clouds.uniform(sto, 4 + i, [RenderingServer.multimesh_get_buffer_rd_rid(lists[i])]))
		told.append(Clouds.uniform(sto, 1 + i, [RenderingServer.multimesh_get_command_buffer_rd_rid(lists[i])]))
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _ids.pick_pipe)
	rd.compute_list_bind_uniform_set(l, UniformSetCacheRD.get_cache(_ids.pick, 0, on), 0)
	for pc in grids:
		rd.compute_list_set_push_constant(l, pc, pc.size())
		var n := ceili(pc.decode_s32(20) / 8.0)
		rd.compute_list_dispatch(l, n, n, 1)
	rd.compute_list_end()
	l = rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _ids.tell_pipe)
	rd.compute_list_bind_uniform_set(l, UniformSetCacheRD.get_cache(_ids.tell, 0, told), 0)
	rd.compute_list_set_push_constant(l, PackedInt32Array([_most, 0, 0, 0]).to_byte_array(), 16)
	rd.compute_list_dispatch(l, 1, 1, 1)
	rd.compute_list_end()

## Tufts chosen for the last frame: near, further and far, and with `tell` how many grow within reach and how
## many of those were in view. For tests: it makes the card wait.
func tally() -> PackedInt32Array:
	return rd.buffer_get_data(_ids.tally).to_int32_array().slice(0, 5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _ids:
		RenderingServer.call_on_render_thread(_free_all.bind(rd, _ids))

static func _free_all(dev: RenderingDevice, ids: Dictionary) -> void:
	for k: String in ["pick", "tell", "soil", "frame", "tally", "nothing"]: dev.free_rid(ids[k])
