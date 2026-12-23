shader_type spatial;
render_mode specular_disabled, cull_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform vec4 shallow : source_color = vec4(0.32, 0.78, 0.76, 1.0);
uniform vec4 deep : source_color = vec4(0.05, 0.30, 0.46, 1.0);
varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thick = max(-v.z / v.w + VERTEX.z, 0.0);
	vec2 p = wpos.xz / 32.0;
	float n = texture(paint, p + TIME * 0.011).r + texture(paint, p * 2.0 - TIME * vec2(0.017, 0.009)).r;
	float body = smoothstep(0.0, 9.0, thick);
	vec3 c = mix(shallow.rgb, deep.rgb, body);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	c = mix(c, vec3(0.55, 0.76, 0.9), fres * 0.55);
	// drawn-on foam at the shore and glints on the swell
	float shore = 1.0 - smoothstep(0.15, 0.8, thick + (n - 1.0) * 1.4 + sin(TIME * 0.9 + n * 6.0) * 0.12);
	float glint = smoothstep(1.32, 1.36, n) * 0.28;
	ALBEDO = mix(c, vec3(1.0), clamp(shore * 0.85 + glint, 0.0, 1.0));
	ALPHA = clamp(0.5 + body * 0.45 + shore + fres * 0.3, 0.0, 0.97);
	ROUGHNESS = 1.0;
}

void light() { DIFFUSE_LIGHT += (0.55 + 0.45 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI; }
