// How whoever walked here has bent the grass (client/wake.gd).
global uniform sampler2D wake : filter_nearest, repeat_disable;

// Which way and how far a blade rooted here is pushed over (xz, 1 is flat out), and how much of it is the walker's doing.
// luck: 0 to 1, so that no two blades stand up again together.
vec3 trodden(vec3 root, float luck) {
	vec4 all = texelFetch(wake, ivec2(0), 0);
	if (distance(root.xz, all.xy) > all.z) return vec3(0.0);
	vec2 push = vec2(0.0);
	float sum = 0.0, most = 0.0;
	vec4 p = texelFetch(wake, ivec2(1, 0), 0);
	for (int i = 2; i < int(all.w); i++) {
		vec4 q = texelFetch(wake, ivec2(i, 0), 0);
		if (p.w < 9.0 && q.w < 9.0) {
			vec2 ab = q.xz - p.xz;
			float t = clamp(dot(root.xz - p.xz, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
			vec4 at = mix(p, q, t);
			vec2 out_ = root.xz - at.xz;
			float d = length(out_);
			vec3 a = texelFetch(wake, ivec2(i - 1, 1), 0).xyz, b = texelFetch(wake, ivec2(i, 1), 0).xyz;
			vec2 way = mix(a.xy, b.xy, t);
			float fast = min(length(way), 1.0);
			float wide = a.z * mix(0.50, 0.85, fast);
			if (d < wide) {
				float age = at.w * (0.75 + 0.6 * luck);
				// pressed down, then up again past upright and back, as a spring that tires
				float back = exp(-age * 0.75) * (0.86 + 0.14 * cos(age * 5.0)) * (1.0 - smoothstep(2.0, 3.8, at.w));
				float under = 1.0 - smoothstep(0.0, wide, d);
				float k = smoothstep(0.0, 0.55, under) * back * (1.0 - smoothstep(0.35, 1.1, abs(root.y - at.y)));
				// aside at the edges of the path, the way they were run over in its middle
				push += (out_ / (d + 0.08) * mix(1.0, 0.75, under * fast) + way * under * 1.3) * k;
				sum += k;
				most = max(most, k);
			}
		}
		p = q;
	}
	return sum > 0.0 ? vec3(push / sum * 1.25, most) : vec3(0.0);
}
