shader_type spatial;
render_mode unshaded, shadows_disabled;
// Slow fire: a bright melt with darker skin tearing across it.
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz / vec2(256.0, 128.0);
	float w = texture(paint, p + TIME * 0.004).r;
	float a = texture(paint, p * 2.0 + (w - 0.5) * 0.5 - TIME * vec2(0.010, 0.003)).r;
	float b = texture(paint, p * vec2(4.0, 6.0) + (a - 0.5) * 0.4 + TIME * vec2(0.012, -0.005)).r;
	float heat = a * 0.6 + b * 0.4 + (w - 0.5) * 0.4;
	vec3 c = mix(vec3(0.42, 0.035, 0.004), vec3(0.95, 0.13, 0.008), smoothstep(0.30, 0.46, heat));
	c = mix(c, vec3(1.35, 0.42, 0.025), smoothstep(0.48, 0.62, heat));
	c = mix(c, vec3(1.75, 1.02, 0.14), smoothstep(0.62, 0.80, heat));
	ALBEDO = c * (0.92 + 0.08 * sin(TIME * 0.8 + w * 20.0));
}
