shader_type spatial;
render_mode specular_disabled, cull_disabled, shadows_disabled, depth_draw_always;
// Running water. COLOR.rg is which way it flows, COLOR.b how broken it is (rapids, falls),
// COLOR.a how frozen the country is. Ripples travel with the current; where the surface tips
// over a brink it turns to white cords, and the pool below boils.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D swell_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 shallow : source_color = vec4(0.36, 0.70, 0.62, 1.0);
uniform vec4 deep : source_color = vec4(0.04, 0.25, 0.32, 1.0);
uniform vec3 zenith : source_color = vec3(0.2, 0.5, 0.85);
uniform vec3 horizon : source_color = vec3(0.75, 0.88, 0.95);
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

float bed(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float dist = length(VERTEX);
	vec2 flow = tone_in.rg * 2.0 - 1.0;
	float churn = tone_in.b;
	vec3 lie = facing_of(wnrm);
	if (churn > 0.4 && dot(lie, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz) < 0.0) discard; // from below a brink, only the fall itself shows
	float drop = smoothstep(0.12, 0.55, 1.0 - lie.y);
	float speed = 1.1 + 2.6 * churn;

	// two copies of the ripples, each carried along the current and faded out before it stretches
	float t0 = fract(TIME * 0.30);
	float t1 = fract(TIME * 0.30 + 0.5);
	vec2 u0 = wpos.xz - flow * speed * (t0 - 0.5) * 3.3;
	vec2 u1 = wpos.xz - flow * speed * (t1 - 0.5) * 3.3 + 3.0;
	float k = abs(t0 * 2.0 - 1.0);
	vec2 a = mix(texture(swell_n, u0 / 16.0).rg, texture(swell_n, u1 / 16.0).rg, k);
	vec2 b = mix(texture(swell_n, u0 / 4.0).rg, texture(swell_n, u1 / 4.0).rg, k);
	vec2 tilt = (a - 0.5) * 0.8 + (b - 0.5) * (0.5 + 1.2 * churn) * (1.0 - smoothstep(12.0, 80.0, dist));
	vec3 n = facing_of(lie + vec3(-tilt.x * 0.55, 0.0, -tilt.y * 0.55));
	vec3 view = facing_of((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	float thick = max(bed(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z, 0.0);
	vec2 bent = SCREEN_UV + n.xz * 0.05 * clamp(thick * 0.4, 0.0, 1.0);
	float thick2 = bed(bent, INV_PROJECTION_MATRIX) + VERTEX.z;
	if (thick2 < 0.0) { bent = SCREEN_UV; thick2 = thick; }
	vec3 under = textureLod(screen_tex, bent, 0.0).rgb;
	float cold = tone_in.a;
	vec3 body = mix(shallow.rgb, deep.rgb, 1.0 - exp(-thick2 * 0.30));
	body = mix(body, body * vec3(0.75, 0.95, 1.35) + vec3(0.02, 0.05, 0.10), cold);
	float murk = 1.0 - exp(-thick2 * 0.42);

	float fres = min(0.03 + 0.97 * pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 5.0), 0.72) * (1.0 - drop) * (1.0 - 0.8 * smoothstep(0.3, 0.9, churn)); // broken water mirrors little
	vec3 r = reflect(-view, n);
	vec3 sky = mix(horizon, zenith, 1.0 - pow(1.0 - clamp(r.y, 0.0, 1.0), 3.0));
	if (rays_on > 0.5) {
		vec4 seen = textureLod(ray_mirror, SCREEN_UV + n.xz * vec2(0.05, 0.10) / (1.0 + dist * 0.02), 0.0);
		sky = sky * (1.0 - seen.a) + seen.rgb;
	}

	// foam: laced along the banks, torn over rapids, whole on a fall
	float lace = mix(texture(paint, u0 / 8.0).r, texture(paint, u1 / 8.0).r, k) * 0.55 + mix(texture(paint, u0 / 2.0).r, texture(paint, u1 / 2.0).r, k) * 0.45;
	float shore = (1.0 - smoothstep(0.0, 0.55, thick)) * smoothstep(0.42, 0.56, lace + (0.3 - thick) * 0.3);
	float torn = smoothstep(0.66 - churn * 0.34, 0.74 - churn * 0.22, lace) * smoothstep(0.22, 0.60, churn);
	float side_x = texture(paint, vec2(wpos.x / 8.0, wpos.y / 40.0 + TIME * 0.34)).r * 0.6 + texture(paint, vec2(wpos.x / 2.0, wpos.y / 18.0 + TIME * 0.62)).r * 0.4;
	float side_z = texture(paint, vec2(wpos.z / 8.0, wpos.y / 40.0 + TIME * 0.34)).r * 0.6 + texture(paint, vec2(wpos.z / 2.0, wpos.y / 18.0 + TIME * 0.62)).r * 0.4;
	float cords = mix(side_x, side_z, smoothstep(0.35, 0.65, abs(lie.x) / (abs(lie.x) + abs(lie.z) + 0.001)));
	// the steep part is only what clings to the rock: the water itself is in the air before it (fall.gdshader)
	float white = mix(max(shore, torn), smoothstep(0.32, 0.60, cords) * 0.85 + 0.10, drop);
	vec3 foam = mix(vec3(0.58, 0.78, 0.84), vec3(0.95, 0.98, 0.98), smoothstep(0.38, 0.60, mix(lace, cords, drop)));
	// a shelf of ice grows from the banks in cold country
	float ice = cold * (1.0 - smoothstep(0.35, 0.75, thick + (texture(paint, wpos.xz / 16.0).r - 0.5) * 1.6)) * (1.0 - churn);
	white = max(white, smoothstep(0.35, 0.55, ice));
	float solid = max(murk, max(drop, white));

	ALBEDO = mix(body, foam, white) * solid * (1.0 - fres * (1.0 - white));
	EMISSION = under * (1.0 - solid) * (1.0 - fres) + sky * fres * (1.0 - white);
	NORMAL = facing_of((VIEW_MATRIX * vec4(mix(n, vec3(0.0, 1.0, 0.0), drop * 0.5), 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = 1.0;
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float d = 0.45 + 0.55 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += d * sunny * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(max(dot(NORMAL, facing_of(LIGHT + VIEW)), 0.0), 220.0) * 3.5 * sunny * LIGHT_COLOR;
}
