// How blades of grass and reeds are coloured and lit. What includes this fills the varyings in vertex().

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
varying float tip;     // 0 at the root, 1 at the point
varying float gust;
varying float patchy;  // broad drifts of cooler and warmer green, the same as on the ground beneath
varying float near;    // 0 far off, where the field is one soft surface
varying vec3 round_n;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	float tip_ = clamp(tip, 0.0, 1.0);
	vec3 c = lin(tone_in.rgb);
	c = mix(c * vec3(0.80, 0.90, 0.90), c * vec3(1.18, 1.08, 0.82), smoothstep(0.36, 0.62, patchy));
	c *= 1.0 + clamp(gust, 0.0, 1.0) * 0.20 * tip_; // light runs over the tips where the wind bends them
	ALBEDO = c * mix(mix(vec3(0.86, 0.90, 0.86), vec3(0.56, 0.70, 0.66), clamp(near, 0.0, 1.0)), mix(vec3(1.06, 1.04, 0.98), vec3(1.14, 1.12, 0.98), clamp(near, 0.0, 1.0)), smoothstep(0.0, 0.9, tip_));
	NORMAL = facing_of((VIEW_MATRIX * vec4(round_n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	AO = mix(1.0, 0.55 + 0.45 * tip_, clamp(near, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.3;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * clamp(tip, 0.0, 1.0) * 0.9;
	float sheen = pow(clamp(dot(NORMAL, facing_of(LIGHT + VIEW)), 0.0, 1.0), 24.0) * clamp(tip, 0.0, 1.0) * (0.25 + clamp(gust, 0.0, 1.0)) * clamp(near, 0.0, 1.0);
	DIFFUSE_LIGHT += cel(nl, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.0) + through * 0.5 * sunny * LIGHT_COLOR / PI;
}
