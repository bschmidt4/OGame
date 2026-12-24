#[compute]
#version 450
// One ray a pixel is noise. Find each place in the last frame and carry its average on.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "rays_common.glslinc"
layout(set = 0, binding = 1) uniform sampler2D light;
layout(set = 0, binding = 2) uniform sampler2D sun;
layout(set = 0, binding = 3) uniform sampler2D shape;
layout(set = 0, binding = 4) uniform sampler2D old_light;
layout(set = 0, binding = 5) uniform sampler2D old_sun; // sun, blocker, distance, frames
layout(set = 0, binding = 6) uniform sampler2D depth_tex;
layout(set = 0, binding = 7, rgba16f) uniform writeonly restrict image2D new_light;
layout(set = 0, binding = 8, rgba16f) uniform writeonly restrict image2D new_sun;

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = ivec2(f.view.zw);
	if (q.x >= size.x || q.y >= size.y) return;
	vec4 l = texelFetch(light, q, 0);
	vec4 s = texelFetch(sun, q, 0);
	float dist = texelFetch(shape, q, 0).w;
	if (dist <= 0.0) {
		imageStore(new_light, q, l);
		imageStore(new_sun, q, vec4(1.0, 0.0, 0.0, 0.0));
		return;
	}
	// what the pixels around say, to tell a changed place from a noisy one
	vec4 m = vec4(0.0), v = vec4(0.0);
	float ms = 0.0, block = 0.0, blocks = 0.0, count = 0.0;
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		ivec2 c = clamp(q + ivec2(x, y), ivec2(0), size - 1);
		if (abs(texelFetch(shape, c, 0).w - dist) > 0.1 + dist * 0.06) continue;
		vec4 a = texelFetch(light, c, 0);
		vec4 k = texelFetch(sun, c, 0);
		m += a; v += a * a; ms += k.x; count += 1.0;
		if (k.x < 0.5) { block += k.y; blocks += 1.0; }
	}
	m /= count; v = sqrt(max(v / count - m * m, vec4(0.0))); ms /= count;
	block = blocks > 0.0 ? block / blocks : 0.0;

	ivec2 at = min(q * 2, ivec2(f.view.xy) - 1);
	vec3 p = place((vec2(at) + 0.5) / f.view.xy, texelFetch(depth_tex, at, 0).r);
	vec4 c = f.last_clip * vec4(p + f.shift.xyz, 1.0);
	vec4 ol = vec4(0.0), os = vec4(0.0);
	float w = 0.0;
	if (c.w > 0.0 && f.shift.w < 0.5) {
		vec2 u = ((c.xy / c.w * 0.5 + 0.5) * f.view.xy - 0.5) * 0.5;
		vec2 fr = fract(u);
		for (int k = 0; k < 4; k++) {
			ivec2 o = ivec2(floor(u)) + ivec2(k & 1, k >> 1);
			if (any(lessThan(o, ivec2(0))) || any(greaterThanEqual(o, size))) continue;
			vec4 a = texelFetch(old_sun, o, 0);
			if (a.w < 0.5 || abs(a.z - dist) > 0.25 + dist * 0.04) continue;
			float b = (k & 1) == 1 ? fr.x : 1.0 - fr.x;
			b *= (k >> 1) == 1 ? fr.y : 1.0 - fr.y;
			b += 0.001;
			ol += texelFetch(old_light, o, 0) * b; os += a * b; w += b;
		}
	}
	float frames = 1.0;
	if (w > 0.0) {
		ol /= w; os /= w;
		frames = min(os.w + 1.0, 32.0);
		ol = clamp(ol, m - v * 1.6 - 0.01, m + v * 1.6 + 0.01);
		float wide = sqrt(max(ms * (1.0 - ms), 0.0)) + 0.08;
		os.x = clamp(os.x, ms - wide, ms + wide);
		l = mix(ol, l, 1.0 / frames);
		s.x = mix(os.x, s.x, max(1.0 / frames, 0.05));
		block = mix(os.y, block, blocks > 0.0 ? 0.15 : 0.02);
	}
	imageStore(new_light, q, sane(l));
	imageStore(new_sun, q, sane(vec4(s.x, block, dist, frames)));
}
