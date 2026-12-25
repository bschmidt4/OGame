// What reaches a place from the sun besides the shadow map: gaps in the clouds.
global uniform sampler2D cloud_shade : repeat_disable, filter_linear;
global uniform vec4 cloud_area; // where the shadow map lies: middle x and z, 1 / metres, strength

global uniform float wetness; // how hard it is raining here

// Ray tracing, when it runs (client/rays.gd): light bounced to each pixel, how much of the sun's face
// it sees, how open it is, and what water mirrors there.
global uniform sampler2D ray_light : repeat_disable, filter_nearest;
global uniform sampler2D ray_sun : repeat_disable, filter_nearest;
global uniform sampler2D ray_mirror : repeat_disable, filter_linear;
global uniform float rays_on;

float through_clouds(vec3 world) {
	vec2 uv = (world.xz - cloud_area.xy) * cloud_area.z;
	vec2 e = abs(uv);
	float inside = 1.0 - smoothstep(0.42, 0.5, max(e.x, e.y));
	return mix(1.0, textureLod(cloud_shade, uv + 0.5, 0.0).r, inside * cloud_area.w);
}

// With anti-aliasing, a pixel that only grazes a triangle reads its values from past the edge: colours
// below zero (a NaN once raised to a power, which glow turns into a white ball) or far above one.
// Anything handed over from the corners goes through these. tests/edges.gd checks every shader.
vec4 kept(vec4 c) { return clamp(c, vec4(0.0), vec4(2.0, 2.0, 2.0, 1.0)); } // snow on trees reaches 1.9
vec3 facing_of(vec3 v) { return v / max(length(v), 0.0001); }

// Wind over grass, near and far. Two noise fields drifting at different speeds, so gusts cross the land like swell.
float wind_at(sampler2D paint_, vec2 at, float time) {
	float broad = textureLod(paint_, at / 256.0 - time * vec2(0.024, 0.014), 0.0).r;
	float fine = textureLod(paint_, at / 32.0 - time * vec2(0.06, 0.03), 0.0).r;
	return smoothstep(0.42, 0.72, broad * 0.7 + fine * 0.3);
}
