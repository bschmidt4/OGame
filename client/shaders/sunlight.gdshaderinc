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

global uniform vec3 shade_tint; // what fills the shade, as a share of the sunlight

// The one light everything is painted with: lit or not, a soft line between, coloured shade, a rim.
// nl, nv: how the surface faces the light and the eye. reach: how much of the light gets here.
vec3 cel(float nl, float nv, float reach, bool sun, vec3 color, float rim) {
	float open = sun ? smoothstep(0.25, 0.75, reach) : reach;
	float band = smoothstep(0.0, 0.12, nl) * open;
	float edge = smoothstep(0.62, 0.76, 1.0 - clamp(nv, 0.0, 1.0)) * smoothstep(-0.05, 0.25, nl) * open * rim;
	return (vec3(band * 0.92 + edge) + (sun ? shade_tint * (1.0 - band) : vec3(0.0))) * color / PI;
}

// With anti-aliasing, a pixel that only grazes a triangle reads its values from past the edge: colours
// below zero (a NaN once raised to a power, which glow turns into a white ball) or far above one.
// Anything handed over from the corners goes through these. tests/edges.gd checks every shader.
vec4 kept(vec4 c) { return clamp(c, vec4(0.0), vec4(2.0, 2.0, 2.0, 1.0)); } // snow on trees reaches 1.9
vec3 facing_of(vec3 v) { return v / max(length(v), 0.0001); }

// Wind over grass, near and far. Two noise fields drifting at different speeds, so gusts cross the land like swell.
// Only their broad shapes: grain drifting past a blade many times a second would make it shiver.
float wind_at(sampler2D paint_, vec2 at, float time) {
	float broad = textureLod(paint_, at / 256.0 - time * vec2(0.024, 0.014), 3.5).r;
	float fine = textureLod(paint_, at / 64.0 - time * vec2(0.045, 0.026), 5.0).r;
	return smoothstep(0.40, 0.70, broad * 0.7 + fine * 0.3);
}
