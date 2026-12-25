shader_type spatial;
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Leaf cards. Normals point out from the crown, so a tree shades as one soft mass, and
// leaves glow when the sun is behind them. UV.x = -1 marks something solid: a berry, a far tree's trunk.

#include "res://client/shaders/sunlight.gdshaderinc"
#include "res://client/shaders/wind.gdshaderinc"
global uniform vec2 leaf_eye; // where the player stands, for trees to lose twigs by
varying float sun_gets_in;
uniform sampler2D tex : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D tilt : hint_normal, repeat_disable, filter_linear_mipmap; // the way each leaf of a twig faces
uniform float sway = 0.0;
uniform float through = 0.9;
uniform float glow = 0.0;
uniform float cut = 0.42;
uniform float wash = 0.0; // puts back the cover that plain mipmaps lose; pictures of twigs keep their own
varying vec3 vnrm;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// CUSTOM0: this corner from the foot of its twig, and the twig's turn to go. With distance a tree shrinks
	// away its twigs one by one and lets the rest grow to fill the gaps, keeping its cover and its colour
	// (after Cook and others, "Stochastic Simplification of Aggregate Detail").
	float kept_twigs = clamp(26.0 / max(distance(MODEL_MATRIX[3].xz, leaf_eye), 1.0), 0.12, 1.0); // Foliage.shown
	float here = clamp((kept_twigs * 1.1 - CUSTOM0.w) / (kept_twigs * 0.1), 0.0, 1.0);
	vec3 off = CUSTOM0.xyz;
	float t = TIME + CUSTOM0.w * 40.0;
	float gust = 0.55 + 0.45 * sin(TIME * 0.7 + w.x * 0.092039 + w.z * 0.061359);
	vec3 stir = vec3(sin(t * 2.3) + 0.5 * sin(t * 6.1), 0.8 * sin(t * 2.9 + 1.0) + 0.6 * sin(t * 7.3), cos(t * 2.1)) * length(off) * gust * min(sway, 0.05) * 0.9;
	VERTEX += off * (here * pow(kept_twigs, -0.46) - 1.0) + stir * here;
	VERTEX = blown(VERTEX, w, sway);
	vnrm = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec3 c = lin(tone_in.rgb);
	if (UV.x > -0.5) {
		vec4 t = texture(tex, UV);
		// mipmaps wash alpha out; put it back so far trees keep their leaves
		ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(tex, UV).x, 0.0) * wash), 0.0, 1.0);
		// a card seen along its edge is only a smear: it goes, and those beside it cover for it
		if (wash == 0.0) ALPHA *= smoothstep(0.08, 0.34, abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)));
		ALPHA_SCISSOR_THRESHOLD = cut;
		ALPHA_ANTIALIASING_EDGE = 0.25;
		ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
		c *= mix(wash > 0.0 ? t.rgb : lin(t.rgb) * 1.25, vec3(0.62), 0.7);
	} else {
		ALPHA = 1.0;
		ALPHA_SCISSOR_THRESHOLD = cut;
		ALPHA_ANTIALIASING_EDGE = 0.25;
		ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	}
	ALBEDO = c;
	EMISSION = c * glow;
	NORMAL = facing_of(vnrm);
	if (UV.x > -0.5) { // the twig is lit as part of its crown, and each leaf a little by itself
		vec2 lay = texture(tilt, UV).rg * 2.0 - 1.0;
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec2 du = dFdx(UV);
		vec2 dv = dFdy(UV);
		vec3 right = facing_of(dx * dv.y - dy * du.y);
		vec3 up = facing_of(dy * du.x - dx * dv.x);
		float turned = sign(du.x * dv.y - du.y * dv.x);
		NORMAL = facing_of(NORMAL + (right * lay.x - up * lay.y) * turned * 0.25);
	}
	ROUGHNESS = 1.0;
	AO = tone_in.a;
	AO_LIGHT_AFFECT = 0.75;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	if (LIGHT_IS_DIRECTIONAL) sunny = mix(sun_gets_in, sunny, 0.45); // a crown is one mass: its own leaves hardly shade it
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.25, 0.75, nl);
	float back = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * through + through * 0.12;
	DIFFUSE_LIGHT += cel(nl + 0.15, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.0) + back * 0.5 * vec3(1.05, 1.1, 0.5) * sunny * LIGHT_COLOR / PI;
}
