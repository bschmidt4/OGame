#[compute]
#version 450
// Spreads what is left of the noise along surfaces, never across edges: three passes with the taps
// further apart each time, then one that puts the half size picture back on every pixel.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "rays_common.glslinc"
layout(set = 0, binding = 1) uniform sampler2D light;
layout(set = 0, binding = 2) uniform sampler2D sun;
layout(set = 0, binding = 3) uniform sampler2D shape;
layout(set = 0, binding = 4) uniform sampler2D depth_tex;
layout(set = 0, binding = 5) uniform sampler2D normal_tex;
layout(set = 0, binding = 6, rgba16f) uniform writeonly restrict image2D out_light;
layout(set = 0, binding = 7, rgba16f) uniform writeonly restrict image2D out_sun;
layout(push_constant, std430) uniform P { mat4 normals; int step_; int last; int a; int b; } pc;

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = ivec2(f.view.zw);
	if (pc.last == 0) {
		if (q.x >= size.x || q.y >= size.y) return;
		vec4 g = texelFetch(shape, q, 0);
		vec4 l0 = texelFetch(light, q, 0), s0 = texelFetch(sun, q, 0);
		if (g.w <= 0.0) { imageStore(out_light, q, l0); imageStore(out_sun, q, s0); return; }
		// how many pixels wide the edge of this shadow really is
		float soft = s0.y * f.sun.w * f.sea.y / g.w;
		vec4 l = l0; float s = s0.x, wl = 1.0, ws = 1.0;
		for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
			if (x == 0 && y == 0) continue;
			ivec2 o = q + ivec2(x, y) * pc.step_;
			if (any(lessThan(o, ivec2(0))) || any(greaterThanEqual(o, size))) continue;
			vec4 h = texelFetch(shape, o, 0);
			if (h.w <= 0.0) continue;
			float far = length(vec2(x, y));
			float w = exp(-far * far * 0.35) * pow(max(dot(g.xyz, h.xyz), 0.0), 24.0) * exp(-abs(h.w - g.w) / (0.05 + g.w * 0.012 * float(pc.step_)));
			l += texelFetch(light, o, 0) * w; wl += w;
			float k = w * clamp(soft * 0.8 + 0.3 - far * float(pc.step_) * 0.5, 0.0, 1.0);
			s += texelFetch(sun, o, 0).x * k; ws += k;
		}
		imageStore(out_light, q, l / wl);
		imageStore(out_sun, q, vec4(s / ws, s0.yzw));
		return;
	}
	if (q.x >= int(f.view.x) || q.y >= int(f.view.y)) return;
	float depth = texelFetch(depth_tex, q, 0).r;
	if (depth <= 0.0) { imageStore(out_light, q, vec4(0.0)); imageStore(out_sun, q, vec4(1.0)); return; }
	float dist = distance(place((vec2(q) + 0.5) / f.view.xy, depth), f.eye.xyz);
	vec3 n = normalize(mat3(pc.normals) * (texelFetch(normal_tex, q, 0).xyz * 2.0 - 1.0));
	vec2 u = vec2(q) * 0.5;
	ivec2 base = ivec2(floor(u));
	vec2 fr = u - vec2(base);
	vec4 l = vec4(0.0); float s = 0.0, w = 0.0;
	float best = 1e9; ivec2 pick = min(base, size - 1);
	for (int k = 0; k < 4; k++) {
		ivec2 o = min(base + ivec2(k & 1, k >> 1), size - 1);
		vec4 h = texelFetch(shape, o, 0);
		if (h.w <= 0.0) continue;
		float off = abs(h.w - dist);
		if (off < best) { best = off; pick = o; }
		float b = ((k & 1) == 1 ? fr.x : 1.0 - fr.x) * ((k >> 1) == 1 ? fr.y : 1.0 - fr.y) + 0.002;
		b *= exp(-off / (0.03 + dist * 0.008)) * (0.05 + pow(max(dot(n, h.xyz), 0.0), 8.0));
		l += texelFetch(light, o, 0) * b; s += texelFetch(sun, o, 0).x * b; w += b;
	}
	if (w < 1e-5) { l = texelFetch(light, pick, 0); s = texelFetch(sun, pick, 0).x; w = 1.0; }
	l /= w;
	imageStore(out_light, q, vec4(l.rgb, 1.0));
	imageStore(out_sun, q, vec4(s / w, l.a, 0.0, 0.0));
}
