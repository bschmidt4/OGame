#[compute]
#version 450
// Chooses this frame's grass. Every invocation is one place where a tuft of eight blades may stand: is
// anything growing there, is it on the screen, is it hidden? What passes goes to one of three lists that
// are drawn without the processor ever knowing how long they are.
//
// Places lie on grids round the eye, each twice as coarse as the last. Of every four on one grid the next
// keeps one, and the other three sink away on the way there, so no ring shows where they meet.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

const int WORDS = 4 + 33 * 33 * 3 + 1024;
const int ACROSS = 16; // patches along the ring buffer of soil

layout(set = 0, binding = 0, std140) uniform Frame {
	mat4 last_clip;    // how the frame that left its depths behind was seen
	vec4 side[5];      // the planes that bound the view, facing out
	vec4 eye;          // w: how far grass reaches
	vec4 slid;         // from this scene to that frame's; w: 1 if there are depths to go by
	vec4 full;         // how far grass stands at its thickest, metres between the finest places, where the middle and the far blades begin
	vec4 clump_at;     // corner of clump cell clump.xy in the scene, size of a cell, how far things may have moved since those depths
	vec4 lens;         // half the screen's height and width per metre at one metre; how many to tell
	ivec4 clump;       // zw: patch the scene's origin lies in
	ivec4 veil_at[14]; // each level of depths: where it starts, width, height; w of the first: levels
} f;
layout(set = 0, binding = 1, std430) readonly buffer Soil { uint soil[]; };
layout(set = 0, binding = 2, std430) readonly buffer Veil { float veil[]; };
layout(set = 0, binding = 3, std430) buffer Tally { uint count[8]; }; // near, middle, far; growing, in view
layout(set = 0, binding = 4, std430) writeonly restrict buffer Near { float near_[]; };
layout(set = 0, binding = 5, std430) writeonly restrict buffer Middle { float middle_[]; };
layout(set = 0, binding = 6, std430) writeonly restrict buffer Far { float far_[]; };
layout(push_constant, std430) uniform Grid {
	ivec2 first; // the world's number for the first place
	vec2 corner; // where that is in the scene
	int level;
	int n;
	int most;    // tufts a list holds
	int pad;
} g;

uvec3 pcg(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return v;
}
vec3 chance(uvec3 h) { return vec3(h >> 8u) / 16777216.0; }

// The furthest thing seen in a rectangle of that frame, counted in its finest texels.
float furthest(ivec2 a, ivec2 b) {
	int l = 0;
	while (l < f.veil_at[0].w - 1 && any(greaterThan((b >> l) - (a >> l), ivec2(2)))) l++;
	ivec4 at = f.veil_at[l];
	a >>= l; b >>= l;
	float d = 0.0;
	for (int y = a.y; y <= b.y; y++) for (int x = a.x; x <= b.x; x++) d = max(d, veil[at.x + y * at.y + x]);
	return d;
}

// Was all of this box behind something? Nothing that wasn't on that frame's screen counts as hidden, and a
// thing only hides what lies clear of its edges by as much as it or the eye may have moved since.
bool hidden(vec3 lo, vec3 hi) {
	vec2 a = vec2(1e9), b = vec2(-1e9);
	float nearest = 1e9;
	for (int i = 0; i < 8; i++) {
		vec4 c = f.last_clip * vec4(mix(lo, hi, vec3(i & 1, i >> 1 & 1, i >> 2)) + f.slid.xyz, 1.0);
		if (c.w < 0.3) return false;
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		a = min(a, uv); b = max(b, uv);
		nearest = min(nearest, c.w);
	}
	if (any(lessThan(a, vec2(0.0))) || any(greaterThan(b, vec2(1.0)))) return false;
	vec2 size = vec2(f.veil_at[0].yz);
	float d = furthest(ivec2(a * size), ivec2(min(b * size, size - 1.0)));
	if (d * 1.002 + 0.05 > nearest) return false;
	vec2 slack = f.clump_at.w * f.lens.xy / d + 0.5 / size;
	a -= slack; b += slack;
	if (any(lessThan(a, vec2(0.0))) || any(greaterThan(b, vec2(1.0)))) return false;
	return furthest(ivec2(a * size), ivec2(min(b * size, size - 1.0))) * 1.002 + 0.05 < nearest;
}

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (q.x >= g.n || q.y >= g.n) return;
	float begin = f.full.x * exp2(float(g.level)); // where this grid takes over
	vec2 rough = g.corner + (vec2(q) + 0.5) * f.full.y * exp2(float(g.level));
	if (distance(rough, f.eye.xz) > begin * 2.0 + f.full.y * exp2(float(g.level))) return;
	// follow the one of four that lasts, down to its place on the finest grid
	ivec2 at = g.first + q, fine = at, local = q;
	for (int k = g.level; k > 0; k--) {
		uint h = pcg(uvec3(uvec2(fine), uint(k))).x >> 5u;
		ivec2 one = ivec2(h & 1u, h >> 1u & 1u);
		fine = fine * 2 + one; local = local * 2 + one;
	}
	uvec3 dice = pcg(uvec3(uvec2(fine), 77u));
	vec3 luck = chance(dice);
	vec2 xz = g.corner + (vec2(local) + chance(pcg(dice)).xy) * f.full.y;

	ivec2 patch_ = ivec2(floor(xz / 32.0));
	ivec2 key = patch_ + f.clump.zw;
	int slot = ((key.x & (ACROSS - 1)) + (key.y & (ACROSS - 1)) * ACROSS) * WORDS;
	if (int(soil[slot]) != key.x || int(soil[slot + 1]) != key.y) return;
	vec2 m = xz - vec2(patch_) * 32.0;
	ivec2 half_ = min(ivec2(m * 2.0), ivec2(63));
	int o = half_.y * 64 + half_.x;
	uint left = soil[slot + 4 + 33 * 33 * 3 + (o >> 2)] >> ((o & 3) * 8) & 255u;
	if (left == 0u) return;
	ivec2 c = min(ivec2(m), ivec2(31));
	vec2 fr = m - vec2(c);
	int w = slot + 4 + (c.y * 33 + c.x) * 3;
	ivec4 at4 = ivec4(w, w + 3, w + 99, w + 102);
	vec4 mix4 = vec4((1.0 - fr.x) * (1.0 - fr.y), fr.x * (1.0 - fr.y), (1.0 - fr.x) * fr.y, fr.x * fr.y);
	vec4 h4;
	vec4 tint = vec4(0.0);
	vec2 tall_dry = vec2(0.0), slope = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		uint a = soil[at4[i]];
		h4[i] = float(a & 0xFFFFu);
		tall_dry += unpackUnorm4x8(a).zw * mix4[i];
		tint += unpackUnorm4x8(soil[at4[i] + 1]) * mix4[i];
		slope += unpackSnorm2x16(soil[at4[i] + 2]) * mix4[i];
	}
	slope *= 32767.0 / 8191.0;
	if (luck.x >= tint.a * float(left) / 255.0) return;
	// on the same two triangles the terrain is made of
	float h = abs(h4.y - h4.z) < abs(h4.x - h4.w)
		? (fr.x + fr.y < 1.0 ? h4.x + (h4.y - h4.x) * fr.x + (h4.z - h4.x) * fr.y : h4.w + (h4.z - h4.w) * (1.0 - fr.x) + (h4.y - h4.w) * (1.0 - fr.y))
		: (fr.x > fr.y ? h4.x + (h4.y - h4.x) * fr.x + (h4.w - h4.y) * fr.y : h4.x + (h4.w - h4.z) * fr.x + (h4.z - h4.x) * fr.y);
	vec3 root = vec3(xz.x, uintBitsToFloat(soil[slot + 2]) + h / 65535.0 * uintBitsToFloat(soil[slot + 3]), xz.y);

	// thin out with distance, each tuft at its own moment
	float d = distance(root + vec3(0.0, 0.3, 0.0), f.eye.xyz);
	if (d >= begin * 2.0 || g.level > 0 && d < begin) return;
	float grow = 1.0 - smoothstep(-0.10, 0.0, d / f.eye.w - mix(0.72, 1.0, luck.y));
	ivec2 up = at >> 1;
	uint chosen = pcg(uvec3(uvec2(up), uint(g.level + 1))).x;
	ivec2 one = ivec2(chosen >> 5u & 1u, chosen >> 6u & 1u);
	int rank = ((at.x & 1) ^ one.x) + ((at.y & 1) ^ one.y) * 2;
	if (rank > 0) {
		float share = min(begin * begin / (d * d), 1.0);
		float when = 0.25 + (float((uint(rank) + chosen) % 3u) + luck.z) * 0.23;
		grow *= smoothstep(when, when + 0.06, share);
	}
	if (grow < 0.02) return;

	// clumps: every tuft takes after the nearest of the centres scattered round it
	vec2 cell = (xz - f.clump_at.xy) / f.clump_at.z;
	ivec2 home = ivec2(floor(cell));
	float best = 1e9;
	vec2 to = vec2(0.0);
	uvec3 kin = uvec3(0u);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		uvec3 k = pcg(uvec3(uvec2(f.clump.xy + home + ivec2(x, y)), 56u));
		vec2 v = vec2(home + ivec2(x, y)) + chance(k).xy - cell;
		if (dot(v, v) < best) { best = dot(v, v); to = v; kin = k; }
	}
	vec3 trait = chance(pcg(kin));
	float round_ = trait.y * 6.2832;
	vec2 lean = vec2(cos(round_), sin(round_)) * 0.24 - normalize(to + 1e-4) * min(sqrt(best), 1.0) * 0.20;
	float height = tall_dry.x * (0.74 + 0.60 * trait.x) * (0.80 + 0.35 * chance(dice.zxy).x) * mix(0.45, 1.0, min(tint.a * 1.4, 1.0));
	float spread = f.full.y * 1.3 * max(1.0, d / f.full.x);

	bool tell = f.lens.w > 0.5;
	if (tell) atomicAdd(count[3], 1u);
	float r = height * 0.8 + spread * 0.75;
	for (int i = 0; i < 5; i++) if (dot(f.side[i].xyz, root + vec3(0.0, height * 0.5, 0.0)) - f.side[i].w > r) return;
	if (tell) atomicAdd(count[4], 1u);
	float e = spread * 0.7 + height * 0.6;
	float dip = spread * 0.7 * length(slope);
	if (f.slid.w > 0.5 && hidden(root - vec3(e, dip, e), root + vec3(e, height * 1.1 + dip, e))) return;

	// a shade for the clump, straw among the green, and a little of its own
	vec3 hue = tint.rgb * (0.90 + 0.20 * trait.z);
	hue = mix(hue, hue * vec3(0.84, 0.98, 1.02), step(0.72, fract(trait.x * 7.0)) * 0.8);
	hue = mix(hue, vec3(0.78, 0.70, 0.36), step(luck.z, tall_dry.y) * 0.45);
	uvec3 rgb = uvec3(clamp(hue, 0.0, 1.0) * 255.0 + 0.5);

	int kind = d < f.full.z ? 0 : d < f.full.w ? 1 : 2;
	uint i = atomicAdd(count[kind], 1u);
	if (i >= uint(g.most)) return;
	i *= 12u;
	float v[12] = float[12](float(dice.x >> 8u), slope.x, lean.x, root.x, float(rgb.r | rgb.g << 8u | rgb.b << 16u), slope.y, lean.y, root.y, grow, height, spread, root.z);
	for (uint k = 0u; k < 12u; k++) {
		if (kind == 0) near_[i + k] = v[k];
		else if (kind == 1) middle_[i + k] = v[k];
		else far_[i + k] = v[k];
	}
}
