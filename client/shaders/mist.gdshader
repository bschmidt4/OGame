shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The wall of light across the way in to a great foe: slow golden vapour, thicker at the foot.

uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform sampler2D behind : hint_depth_texture, filter_nearest;
uniform vec3 hue : source_color = vec3(1.0, 0.78, 0.36);
uniform vec2 size = vec2(4.6, 7.0);
uniform float power = 1.0;
varying vec3 at;

void vertex() { at = VERTEX; }

void fragment() {
	vec2 q = at.xy * 0.16;
	float a = texture(paint, q + vec2(TIME * 0.012, -TIME * 0.045)).r;
	float b = texture(paint, q * 2.3 + vec2(-TIME * 0.03, -TIME * 0.085) + a * 0.25).r;
	float c = texture(paint, q * 0.7 + vec2(b * 0.2, TIME * 0.02)).r;
	float wisps = smoothstep(0.30, 0.80, a * 0.55 + b * 0.45 + c * 0.15);
	float foot = smoothstep(size.y * 0.55, -size.y * 0.5, at.y);
	float brim = 1.0 - smoothstep(size.y * 0.12, size.y * 0.46, at.y + (a - 0.5) * size.y * 0.35);  // it frays away at the top
	brim *= 1.0 - smoothstep(size.x * 0.40, size.x * 0.52, abs(at.x) + (b - 0.5) * size.x * 0.10);
	float z = texture(behind, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float gap = clamp((-v.z / v.w + VERTEX.z) * 1.4, 0.0, 1.0);
	ALBEDO = hue * (0.75 + 1.1 * wisps * wisps + 0.35 * foot);
	ALPHA = clamp(0.34 + 0.50 * wisps + 0.25 * foot, 0.0, 0.94) * (0.25 + 0.75 * gap) * brim * clamp(power, 0.0, 1.0);
}
