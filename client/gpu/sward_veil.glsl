#[compute]
#version 450
// The frame's depths as a pyramid of ever larger squares, each holding how far off the furthest thing in it
// is. What lies beyond that is hidden all over the square. Next frame's grass is chosen by it.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D depth_tex;
layout(set = 0, binding = 1, std430) buffer Veil { float veil[]; };
layout(push_constant, std430) uniform Step {
	ivec4 from; // where the finer level starts, its width and height; w: 0 to read the screen
	ivec4 to;
	vec2 lens;  // turns what a depth buffer holds into metres
	vec2 pad;
} p;

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(q, p.to.yz))) return;
	float d = 0.0;
	if (p.from.w == 0) {
		ivec2 last = p.from.yz - 1;
		float z = 1.0;
		for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) z = min(z, texelFetch(depth_tex, min(q * 4 + ivec2(x, y), last), 0).r);
		d = p.lens.x / max(z + p.lens.y, 1e-7);
	} else {
		for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) {
			ivec2 s = min(q * 2 + ivec2(x, y), p.from.yz - 1);
			d = max(d, veil[p.from.x + s.y * p.from.y + s.x]);
		}
	}
	veil[p.to.x + q.y * p.to.y + q.x] = d;
}
