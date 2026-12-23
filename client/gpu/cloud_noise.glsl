#[compute]
#version 450
// Fills the noise the clouds are cut from, once, at the start.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0, rgba8) uniform writeonly restrict image3D shape_img;
layout(set = 0, binding = 1, rgba8) uniform writeonly restrict image3D detail_img;
layout(set = 0, binding = 2, rgba8) uniform writeonly restrict image2D weather_img;
layout(push_constant, std430) uniform P { int what; int slice; int size; int pad; } pc;

uvec3 pcg(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return v;
}
vec3 rnd(ivec3 c, int n, uint salt) { return vec3(pcg(uvec3(((c % n) + n) % n) + salt * 131u) & 0xFFFFu) / 65535.0; }

float worley(vec3 p, int n, uint salt) { // 1 in the middle of a cell, 0 between them; repeats
	p *= float(n);
	ivec3 c = ivec3(floor(p));
	float best = 9.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		ivec3 q = c + ivec3(x, y, z);
		vec3 d = vec3(q) + rnd(q, n, salt) - p;
		best = min(best, dot(d, d));
	}
	return clamp(1.0 - sqrt(best), 0.0, 1.0);
}

float perlin(vec3 p, int n, uint salt) {
	p *= float(n);
	ivec3 c = ivec3(floor(p));
	vec3 f = p - vec3(c);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float r = 0.0;
	for (int k = 0; k < 8; k++) {
		ivec3 o = ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 g = normalize(rnd(c + o, n, salt) * 2.0 - 1.0 + 0.0001);
		vec3 w = mix(1.0 - u, u, vec3(o));
		r += dot(g, f - vec3(o)) * w.x * w.y * w.z;
	}
	return r;
}
float perlins(vec3 p, int n, int oct, uint salt) {
	float a = 1.0, s = 0.0;
	for (int i = 0; i < oct; i++) { s += perlin(p, n, salt + uint(i)) * a; a *= 0.55; n *= 2; }
	return s;
}
float worleys(vec3 p, int n, uint salt) { return worley(p, n, salt) * 0.625 + worley(p, n * 2, salt + 1u) * 0.25 + worley(p, n * 4, salt + 2u) * 0.125; }

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	vec3 p = (vec3(q, pc.slice) + 0.5) / float(pc.size);
	if (pc.what == 0) {
		float pf = clamp(perlins(p, 4, 5, 3u) * 0.75 + 0.55, 0.0, 1.0);
		float w0 = worleys(p, 5, 11u);
		// Perlin joined up, Worley billowing: the one stretched by the other
		float pw = clamp(w0 * 0.55 + (1.0 - w0 * 0.55) * pf, 0.0, 1.0);
		imageStore(shape_img, ivec3(q, pc.slice), vec4(pw, worleys(p, 6, 23u), worleys(p, 12, 31u), worleys(p, 24, 41u)));
	} else if (pc.what == 1) {
		imageStore(detail_img, ivec3(q, pc.slice), vec4(worleys(p, 3, 53u), worleys(p, 6, 61u), worley(p, 14, 71u) * 0.7 + worley(p, 24, 73u) * 0.3, 1.0));
	} else {
		vec3 a = vec3(p.xy, 0.5);
		float r = perlins(a, 18, 4, 83u) * 1.25 + 0.5;
		float g = perlins(a.yxz, 13, 3, 97u) * 1.2 + 0.5;
		imageStore(weather_img, q, vec4(clamp(r, 0.0, 1.0), clamp(g, 0.0, 1.0), 0.0, 1.0));
	}
}
