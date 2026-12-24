shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Light and force running over the ground: rings, crescents, walls and pillars of it.
// UV.x runs along the wave in metres, UV.y from its foot (0) to its crest (1).

uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform vec3 hue : source_color = vec3(1.0, 0.65, 0.28);
uniform float power = 1.0;
uniform float ragged = 0.6;
uniform vec2 drift = vec2(0.1, -1.4);
uniform float ends = 0.0;  // how much of each end fades: UV2.x is 0..1 along the whole

void fragment() {
	float h = clamp(UV.y, 0.0, 1.0);
	float n = texture(paint, vec2(UV.x * 0.22, h * 0.35) + drift * TIME * 0.35).r;
	float m = texture(paint, vec2(UV.x * 0.53, h * 0.8) + drift * TIME * 0.8 + n * 0.2).r;
	float top = 1.0 - ragged * (0.15 + 1.1 * n * m);
	float body = smoothstep(top, top * 0.25, h);
	float foot = exp(-h * 7.0);
	float a = body * (0.35 + 0.9 * m) * (1.0 - h * 0.6) + foot * 0.9;
	if (ends > 0.0) a *= smoothstep(0.0, ends, UV2.x) * smoothstep(1.0, 1.0 - ends, UV2.x);
	float p = clamp(power, 0.0, 4.0);
	ALBEDO = mix(hue, vec3(1.0), clamp(foot * 0.55 + (m - 0.6) * 0.5, 0.0, 0.7)) * p * 1.6;
	ALPHA = clamp(a * p, 0.0, 1.0);
}
