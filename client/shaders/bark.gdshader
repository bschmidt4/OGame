shader_type spatial;
// Bark along a trunk and its limbs: painted cracks that catch the light, moss where rain stays.
render_mode specular_disabled;

#include "res://client/shaders/sunlight.gdshaderinc"
#include "res://client/shaders/wind.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D paint : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D bark : repeat_enable, filter_linear_mipmap_anisotropic; // tools/leaves.gd: slope, height, shade
uniform float rough = 1.0;
uniform float moss = 0.0;
uniform float sway = 0.0;
varying vec3 own;
varying vec3 own_n;

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	own = VERTEX;
	own_n = NORMAL;
	VERTEX = blown(VERTEX, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, sway);
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec4 b = texture(bark, UV);
	vec3 c = lin(tone_in.rgb);
	c *= mix(1.0, mix(0.78, 1.10, b.b), rough) * mix(0.82, 1.16, b.a);
	float n = texture(paint, own.xz * 0.21 + own.y * 0.13).r * 0.6 + texture(paint, vec2(own.x + own.z, own.y) * 0.55).r * 0.4;
	c *= 0.78 + 0.44 * n;
	float grown = smoothstep(0.62, 0.86, n * 0.75 + own_n.y * 0.34 + b.b * 0.10 + 0.13 - max(own.y, 0.0) * 0.035) * moss;
	c = mix(c, vec3(0.10, 0.17, 0.035) * (0.6 + 0.8 * b.b), grown);
	ALBEDO = c;
	vec2 slope = (b.rg * 2.0 - 1.0) * rough * 0.2;
	NORMAL = facing_of(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
	ROUGHNESS = 1.0;
	AO = tone_in.a;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() { // as toon.gdshader
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.05, 0.12, nl) * 0.72 + smoothstep(0.42, 0.62, nl) * 0.28;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5) * smoothstep(0.0, 0.3, nl) * 0.75;
	DIFFUSE_LIGHT += cel(nl, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.3);
}
