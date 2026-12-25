shader_type spatial;
render_mode specular_disabled, cull_disabled, shadows_disabled, depth_draw_always;
// Clear turquoise shallows over a bent view of the bed, a flat blue body with broad soft swell, and
// foam in clean lines along the shore.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D swell_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 shallow : source_color = vec4(0.26, 0.78, 0.72, 1.0);
uniform vec4 deep : source_color = vec4(0.05, 0.36, 0.52, 1.0);
uniform vec3 zenith : source_color = vec3(0.2, 0.5, 0.85);
uniform vec3 horizon : source_color = vec3(0.75, 0.88, 0.95);
uniform float bog = 0.0; // 0..1: still, tea-coloured water over black mud
varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float bed(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float dist = length(VERTEX);
	vec2 a = texture(swell_n, wpos.xz / 32.0 + TIME * vec2(0.011, 0.007), 2.0).rg;
	vec2 b = texture(swell_n, wpos.xz / 8.0 - TIME * vec2(0.021, 0.013), 3.0).rg;
	vec2 c = texture(swell_n, wpos.xz / 128.0 + TIME * vec2(-0.003, 0.004)).rg;
	vec2 tilt = (a - 0.5) * 0.9 + (b - 0.5) * 0.5 * (1.0 - smoothstep(10.0, 60.0, dist)) + (c - 0.5) * 0.9;
	tilt *= mix(1.0, 0.45, smoothstep(20.0, 260.0, dist));
	tilt *= 1.0 - 0.72 * bog;
	vec3 n = facing_of(vec3(-tilt.x * 0.55, 1.0, -tilt.y * 0.55));
	vec3 view = facing_of((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);

	float thick = max(bed(SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z, 0.0);
	vec2 bent = SCREEN_UV + n.xz * 0.05 * clamp(thick * 0.4, 0.0, 1.0);
	float thick2 = bed(bent, INV_PROJECTION_MATRIX) + VERTEX.z;
	if (thick2 < 0.0) { bent = SCREEN_UV; thick2 = thick; } // never smear things standing in front
	vec3 under = textureLod(screen_tex, bent, 0.0).rgb;
	vec3 body = mix(shallow.rgb, deep.rgb, 1.0 - exp(-thick2 * 0.16));
	body = mix(body, mix(vec3(0.085, 0.095, 0.030), vec3(0.014, 0.022, 0.012), 1.0 - exp(-thick2 * 0.6)), bog);
	float murk = 1.0 - exp(-thick2 * mix(0.32, 1.15, bog));

	float fres = 0.03 + 0.97 * pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 5.0);
	fres = min(fres, 0.72);
	vec3 r = reflect(-view, n);
	vec3 sky = mix(horizon, zenith, 1.0 - pow(1.0 - clamp(r.y, 0.0, 1.0), 3.0));
	if (rays_on > 0.5) {
		vec4 seen = textureLod(ray_mirror, SCREEN_UV + n.xz * vec2(0.05, 0.10) / (1.0 + dist * 0.02), 0.0);
		sky = sky * (1.0 - seen.a) + seen.rgb;
	}

	float lace = texture(paint, wpos.xz / 8.0 + TIME * 0.012).r * 0.6 + texture(paint, wpos.xz / 2.0 - TIME * 0.02).r * 0.4;
	float lap = sin(TIME * 0.8 + texture(paint, wpos.xz / 64.0).r * 18.0) * 0.18;
	float ragged = thick + lap + (lace - 0.5) * 0.9;
	float shore = max(smoothstep(0.30, 0.22, ragged), smoothstep(0.07, 0.03, abs(ragged - 0.62)) * 0.75) * (1.0 - 0.9 * bog); // the edge, and the wave behind it

	ALBEDO = mix(body, vec3(0.92, 0.96, 0.96), shore * 0.9) * mix(murk, 1.0, shore) * (1.0 - fres * (1.0 - shore));
	EMISSION = under * (1.0 - murk) * (1.0 - fres) * (1.0 - shore) + sky * fres * (1.0 - shore);
	NORMAL = facing_of((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = 1.0;
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float d = 0.45 + 0.55 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += d * sunny * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(max(dot(NORMAL, facing_of(LIGHT + VIEW)), 0.0), 320.0) * 5.0 * sunny * LIGHT_COLOR;
}
