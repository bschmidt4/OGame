#[compute]
#version 450
// How much sunlight gets through the clouds to each part of the land around.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "cloud_field.glslinc"
layout(set = 0, binding = 4, r8) uniform writeonly restrict image2D map;
layout(push_constant, std430) uniform P { float metres; int size; int a; int b; } pc;

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	vec2 at = ((vec2(q) + 0.5) / float(pc.size) - 0.5) * pc.metres;
	vec3 l = sky.sun.xyz;
	float up = max(l.y, 0.12);
	float sum = 0.0;
	for (int i = 0; i < 12; i++) {
		float alt = BASE + THICK * (float(i) + 0.5) / 12.0;
		vec3 p = vec3(sky.eye.x + at.x + l.x / up * alt, alt, sky.eye.z + at.y + l.z / up * alt);
		sum += density(p, alt, false);
	}
	imageStore(map, q, vec4(exp(-sum / 12.0 * THICK * EXTINCT * 0.22)));
}
