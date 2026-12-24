shader_type spatial;
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Leaf cards. Normals point out from the crown, so a tree shades as one soft mass, and
// leaves glow when the sun is behind them. UV.x < 0 marks the solid heart of a crown.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D tex : repeat_disable, filter_linear_mipmap_anisotropic;
uniform float sway = 0.0;
uniform float through = 0.9;
uniform float glow = 0.0;
uniform float cut = 0.42;
varying vec3 vnrm;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = sway * smoothstep(0.0, 6.0, VERTEX.y + 0.6);
	VERTEX.x += (sin(TIME * 1.1 + w.x * 0.15 + w.z * 0.1) + 0.35 * sin(TIME * 3.7 + w.y * 2.0 + w.x)) * k;
	VERTEX.z += (cos(TIME * 0.9 + w.z * 0.17) + 0.35 * sin(TIME * 3.1 + w.y * 1.7 + w.z)) * k * 0.7;
	vnrm = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec3 c = lin(tone_in.rgb);
	if (UV.x >= 0.0) {
		vec4 t = texture(tex, UV);
		// mipmaps wash alpha out; put it back so far trees keep their leaves
		ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(tex, UV).x, 0.0) * 0.28), 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = cut;
		ALPHA_ANTIALIASING_EDGE = 0.25;
		ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
		c *= t.rgb;
	} else {
		ALPHA = 1.0;
		ALPHA_SCISSOR_THRESHOLD = cut;
		ALPHA_ANTIALIASING_EDGE = 0.25;
		ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	}
	ALBEDO = c;
	EMISSION = c * glow;
	NORMAL = facing_of(vnrm);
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
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.25, 0.75, nl);
	float back = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * through + through * 0.12;
	DIFFUSE_LIGHT += (vec3(lit) + back * vec3(1.05, 1.1, 0.5)) * sunny * LIGHT_COLOR / PI;
}
