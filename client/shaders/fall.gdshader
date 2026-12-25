shader_type spatial;
render_mode specular_disabled, cull_disabled, shadows_disabled, depth_draw_never;
// Falling water (client/terrain_job.gd, _sheets). UV: metres across, and how long the water has been on its way, so
// that a pattern moving evenly along it speeds up as water does. UV2: -1..1 across, 0..1 down. COLOR: which sheet,
// how far inside the banks, and how it comes and goes at the two ends.

#include "res://client/shaders/sunlight.gdshaderinc"
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
varying float sun_gets_in;

void vertex() {
	float t = TIME * 2.2;
	VERTEX += NORMAL * (textureLod(paint, vec2(UV.x / 6.0 + COLOR.r, (UV.y - t) / 7.0), 1.0).r - 0.5) * 0.9 * UV2.y;
}

void fragment() {
	float sheet = COLOR.r * 2.0;
	float t = TIME * 2.2;
	float near = 1.0 - smoothstep(20.0, 90.0, length(VERTEX));
	vec2 p = vec2(UV.x + sheet * 3.7, UV.y - t);
	p.x += (texture(paint, vec2(UV.x / 9.0, p.y / 11.0)).r - 0.5) * 0.9 * UV2.y;
	float broad = texture(paint, vec2(p.x / 5.0, p.y / 26.0)).r;
	float cord = texture(paint, vec2(p.x / 1.3, p.y / 13.0)).r;
	float thread = texture(paint, vec2(p.x / 0.31, p.y / 5.0)).r;
	float drops = texture(paint, vec2(p.x / 0.5, p.y / 0.9)).r;
	float body = broad * 0.40 + cord * 0.36 + mix(0.5, thread, near) * 0.24;
	// whole and glassy at the brink, white cords below it, torn to drops lower down and at the sides
	float torn = mix(0.30, 0.50, smoothstep(0.0, 0.9, UV2.y)) + sheet * 0.022;
	torn += smoothstep(0.62, 1.0, abs(UV2.x) + (cord - 0.5) * 0.3) * 0.22;
	body += (drops - 0.5) * 0.22 * UV2.y * near;
	float a = smoothstep(torn - 0.07, torn + 0.08, body);
	float white = smoothstep(0.03, 0.30, UV2.y) * smoothstep(0.38, 0.60, body + UV2.y * 0.10);
	ALBEDO = mix(vec3(0.16, 0.36, 0.38), vec3(0.88, 0.94, 0.96), clamp(white, 0.0, 1.0)) * (0.62 + 0.38 * smoothstep(0.3, 0.62, cord));
	ALPHA = a * mix(0.75, 0.94, white) * COLOR.g * COLOR.b;
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.4);
	ROUGHNESS = 1.0;
}

void light() { // water in drops scatters light: it is bright from every side, and more so with the sun behind it
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float back = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * 0.5;
	DIFFUSE_LIGHT += (0.50 + 0.45 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) + back) * sunny * LIGHT_COLOR / PI;
}
