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
