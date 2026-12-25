class_name Veil
extends CompositorEffect
## Remembers how far off everything on the screen was, as a pyramid of ever larger squares, so that the next
## frame's grass (client/sward.gd) can leave out what stands behind a hill, a wall or other grass.

const FINEST := 4   ## screen pixels to the smallest square
const LEVELS := 14  ## as many as sward_pick.glsl has room for

var rd: RenderingDevice
# the render thread's own
var buf: RID          ## the pyramid: metres to the furthest thing in each square
var at := PackedInt32Array()  ## where each level starts, its width and height, and how many levels there are
var clip := Projection.IDENTITY  ## how the frame was seen
var eye := Vector3.ZERO
var lens := Vector2.ONE  ## share of the screen that a metre takes up at one metre
var slid := Vector3.ZERO  ## from the scene as it lies now to how it lay then
var ready := false
var _size := Vector2i.ZERO
var _shader: RID
var _pipe: RID
var _point: RID

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE
	access_resolved_depth = true
	rd = RenderingServer.get_rendering_device()

func _resize(to: Vector2i) -> void:
	if not _shader.is_valid():
		_shader = rd.shader_create_from_spirv((load("res://client/gpu/sward_veil.glsl") as RDShaderFile).get_spirv())
		_pipe = rd.compute_pipeline_create(_shader)
		_point = rd.sampler_create(RDSamplerState.new())
	_size = to
	at.clear()
	var w := ceili(to.x / float(FINEST))
	var h := ceili(to.y / float(FINEST))
	var total := 0
	while true:
		at.append_array([total, w, h, 0])
		total += w * h
		if maxi(w, h) == 1 or at.size() == LEVELS * 4: break
		w = ceili(w / 2.0); h = ceili(h / 2.0)
	at[3] = at.size() / 4
	at.resize(LEVELS * 4)
	if buf.is_valid(): rd.free_rid(buf)
	buf = rd.storage_buffer_create(total * 4)

func _render_callback(_type: int, data: RenderData) -> void:
	var bufs := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if bufs == null or scene == null or bufs.get_internal_size().x < 16:
		return
	if bufs.get_internal_size() != _size: _resize(bufs.get_internal_size())
	var shape := scene.get_cam_projection()
	var cam := scene.get_cam_transform()
	clip = shape * Projection(cam.affine_inverse())
	eye = cam.origin
	lens = Vector2(shape[0][0], shape[1][1]) * 0.5
	slid = Vector3.ZERO
	ready = true
	var list: Array[RDUniform] = [Clouds.uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_point, bufs.get_depth_texture()]), Clouds.uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [buf])]
	var uset := UniformSetCacheRD.get_cache(_shader, 0, list)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _pipe)
	rd.compute_list_bind_uniform_set(l, uset, 0)
	for i in at[3]:
		var k := i * 4
		var from := [0, _size.x, _size.y, 0] if i == 0 else [at[k - 4], at[k - 3], at[k - 2], 1]
		var pc := PackedInt32Array(from + [at[k], at[k + 1], at[k + 2], 0]).to_byte_array()
		pc.append_array(PackedFloat32Array([shape[3][2], shape[2][2], 0.0, 0.0]).to_byte_array())
		rd.compute_list_set_push_constant(l, pc, pc.size())
		rd.compute_list_dispatch(l, ceili(at[k + 1] / 8.0), ceili(at[k + 2] / 8.0), 1)
		rd.compute_list_add_barrier(l)
	rd.compute_list_end()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		for id: RID in [buf, _shader, _point]:
			if id.is_valid(): rd.free_rid(id)
