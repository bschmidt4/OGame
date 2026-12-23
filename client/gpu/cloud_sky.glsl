#[compute]
#version 450
// Marches rays through the clouds into a map of the whole sky (a hemisphere folded into a square).
// A few tiles are done each frame, so every ray can afford proper light: see client/clouds.gd.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "cloud_field.glslinc"
layout(set = 0, binding = 4, rgba16f) uniform writeonly restrict image2D map;
layout(push_constant, std430) uniform P { ivec2 tile; int size; int steps; } pc;

vec3 unfold(vec2 uv) {
	vec2 e = uv * 2.0 - 1.0;
	vec2 t = vec2(e.x + e.y, e.x - e.y) * 0.5;
	return normalize(vec3(t.x, max(1.0 - abs(t.x) - abs(t.y), 0.0), t.y));
}
float hg(float c, float g) { return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5) * 0.0795775; }
float shell(float up, float alt, float lift) { // how far to a height, on a round world
	float b = up * GLOBE;
	return -b + sqrt(b * b + 2.0 * GLOBE * (alt - lift));
}

float to_sun(vec3 p, float alt) {
	float sum = 0.0, step_ = 45.0, t = 0.0;
	for (int i = 0; i < 6; i++) { // each step longer than the last
		t += step_;
		vec3 q = p + sky.sun.xyz * t;
		sum += density(q, alt + sky.sun.y * t, i < 3) * step_;
		step_ *= 1.75;
	}
	return sum * EXTINCT;
}

void main() {
	ivec2 q = pc.tile + ivec2(gl_GlobalInvocationID.xy);
	if (q.x >= pc.size || q.y >= pc.size) return;
	vec3 d = unfold((vec2(q) + 0.5) / float(pc.size));
	float lift = max(sky.eye.y, 0.0);
	float t = shell(d.y, BASE, lift);
	float end = min(shell(d.y, BASE + THICK, lift), t + 30000.0);
	float c = dot(d, sky.sun.xyz);
	// three rounds of scattering, each flatter and reaching deeper than the one before
	vec3 phase;
	float g = 1.0;
	for (int i = 0; i < 3; i++) { phase[i] = mix(hg(c, -0.18 * g), hg(c, 0.72 * g), 0.55); g *= 0.45; }
	float dither = fract(52.9829189 * fract(dot(vec2(q), vec2(0.06711056, 0.00583715))) + sky.dither.x);
	float T = 1.0, sun = 0.0, amb = 0.0, far = 0.0, weight = 0.0;
	float fine = max((end - t) / float(pc.steps), 28.0);
	bool inside = false;
	t += fine * dither;
	for (int i = 0; i < pc.steps * 2 && t < end && T > 0.012; i++) {
		float ds = fine * (1.0 + (t - 1500.0) * 0.00001);
		vec3 p = sky.eye.xyz + d * t;
		float alt = lift + d.y * t + t * t * (1.0 - d.y * d.y) / (2.0 * GLOBE);
		float n = density(p, alt, inside);
		if (!inside) {
			if (n > 0.0) { inside = true; t = max(t - ds, 0.0) + ds * 0.25; continue; } // step back and look closer
			t += ds * 2.0;
			continue;
		}
		if (n > 0.001) {
			float ext = n * EXTINCT;
			float od = to_sun(p, alt);
			vec3 beam = vec3(exp(-od), exp(-od * 0.28) * 0.55, exp(-od * 0.08) * 0.30);
			float powder = 1.0 - exp(-od * 2.0 - ext * 60.0); // dark edges facing away from the light
			float light = dot(beam, phase) * mix(1.0, powder, clamp(0.5 - 0.5 * c, 0.0, 1.0) * 0.7);
			float h = clamp((alt - BASE) / THICK, 0.0, 1.0);
			float here = T * (1.0 - exp(-ext * ds)); // exact over the step, whatever its length
			sun += here * light;
			amb += here * (0.30 + 0.70 * pow(h, 0.6));
			far += here * t;
			weight += here;
			T *= exp(-ext * ds);
		} else if (density(p, alt, false) <= 0.0) inside = false;
		t += ds;
	}
	T = T < 0.02 ? 0.0 : T;
	imageStore(map, q, vec4(sun, amb, weight > 0.0 ? far / weight * 0.001 : 30.0, T));
}
