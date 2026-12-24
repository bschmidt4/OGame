class_name Probe
extends CompositorEffect
## Looks at the picture before glow and tone mapping, and lists every pixel that is not a sane amount
## of light. One such pixel is enough: glow smears it into a white ball. Used by tests/look.gd --probe.

const MOST := 64
const CODE := "#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D pic;
layout(set = 0, binding = 1, std430) buffer Out { uint count; uint peak; uint pad0; uint pad1; vec4 at[64]; } o;
void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(q, textureSize(pic, 0)))) return;
	vec4 c = texelFetch(pic, q, 0);
	// by the bits, since compilers may assume that NaN never happens
	uvec3 e = floatBitsToUint(c.rgb);
	bool odd = any(equal(e & 0x7F800000u, uvec3(0x7F800000u)));
	bool minus = any(notEqual(e & 0x80000000u, uvec3(0u))) && any(lessThan(c.rgb, vec3(-0.001)));
	if (!odd) atomicMax(o.peak, uint(clamp(max(c.r, max(c.g, c.b)), 0.0, 60000.0) * 100.0));
	if (odd || minus || max(c.r, max(c.g, c.b)) > 1000.0) {
		uint i = atomicAdd(o.count, 1u);
		if (i < 64u) o.at[i] = vec4(q, odd ? 1.0 : minus ? 2.0 : 3.0, c.g);
	}
}"

var count := 0
var peak := 0.0
var frames := 0
var spots: Array[String] = []
var _pipe: RID
var _shader: RID
var _near: RID

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT

func _render_callback(_type: int, data: RenderData) -> void:
	var bufs := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if bufs == null or bufs.get_internal_size().x < 100: return
	var rd := RenderingServer.get_rendering_device()
	if not _pipe.is_valid():
		var src := RDShaderSource.new()
		src.source_compute = CODE
		var code := rd.shader_compile_spirv_from_source(src)
		if code.compile_error_compute: push_error(code.compile_error_compute)
		_shader = rd.shader_create_from_spirv(code)
		_pipe = rd.compute_pipeline_create(_shader)
		_near = rd.sampler_create(RDSamplerState.new())
	var size := bufs.get_internal_size()
	var none := PackedByteArray()
	none.resize(16 + MOST * 16)
	var buf := rd.storage_buffer_create(none.size(), none)
	var a := RDUniform.new()
	a.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	a.binding = 0
	a.add_id(_near)
	a.add_id(bufs.get_color_layer(0))
	var b := RDUniform.new()
	b.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	b.binding = 1
	b.add_id(buf)
	var uset := rd.uniform_set_create([a, b], _shader, 0)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _pipe)
	rd.compute_list_bind_uniform_set(l, uset, 0)
	rd.compute_list_dispatch(l, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
	rd.buffer_get_data_async(buf, _read.bind(buf))
	frames += 1

func _read(raw: PackedByteArray, buf: RID) -> void:
	var n := raw.decode_u32(0)
	count += n
	peak = maxf(peak, raw.decode_u32(4) / 100.0)
	for i in mini(n, 4):
		if spots.size() < 40:
			spots.append("%d,%d %s" % [raw.decode_float(16 + i * 16), raw.decode_float(20 + i * 16), ["?", "nan/inf", "negative", "huge"][int(raw.decode_float(24 + i * 16))]])
	RenderingServer.get_rendering_device().free_rid(buf)
