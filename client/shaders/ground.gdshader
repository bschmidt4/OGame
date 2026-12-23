shader_type spatial;
render_mode specular_disabled;
// Ground and boulders: turf on the flats, fluted rock on the steeps, moss in between.
// COLOR.rgb is the turf; COLOR.a is the rock beneath (0 ice, 0.5 grey stone, 1 red sandstone).
// Every horizontal scale divides 1024 m, so nothing jumps when the origin moves.

uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crag : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D crag_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bareness = 0.0; // boulders show more stone than hills do
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 lit_n;
varying float sandy;
varying float grain;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(25.0, 140.0, dist);
	float p1 = texture(paint, wpos.xz / 128.0).r;
	float p2 = texture(paint, wpos.xz / 16.0).r;
	float p3 = texture(paint, wpos.xz / 2.0).r;

	vec3 turf = lin(COLOR.rgb);
	turf = mix(turf * vec3(0.80, 0.90, 0.90), turf * vec3(1.18, 1.08, 0.82), smoothstep(0.36, 0.62, p1 * 0.7 + p2 * 0.3));
	turf *= 1.0 + (p2 - 0.5) * 0.45 + (p3 - 0.5) * 0.55 * near;

	float kind = COLOR.a;
	float ash = 1.0 - smoothstep(0.0, 0.24, abs(kind - 0.75));
	float sand = smoothstep(0.80, 0.98, kind);

	vec3 b = pow(abs(n), vec3(5.0));
	b /= b.x + b.y + b.z;
	vec2 ux = vec2(wpos.z / 64.0, wpos.y / 150.0);
	vec2 uz = vec2(wpos.x / 64.0, wpos.y / 150.0);
	vec2 uy = wpos.xz / 64.0;
	float big = texture(crag, ux).r * b.x + texture(crag, uy).r * b.y + texture(crag, uz).r * b.z;
	float small = texture(crag, ux * 4.0).r * b.x + texture(crag, uy * 4.0).r * b.y + texture(crag, uz * 4.0).r * b.z;
	float far = smoothstep(30.0, 420.0, dist);
	// close up: grit and chips a hand's breadth across
	float close = 1.0 - smoothstep(4.0, 30.0, dist);
	float chip = texture(crag, ux * 23.0).r * b.x + texture(crag, uy * 23.0).r * b.y + texture(crag, uz * 23.0).r * b.z;
	float h = mix(big * 0.55 + small * 0.45, big * 0.30 + p1 * 0.45 + texture(paint, vec2(ux.x + uz.x, ux.y) * 2.0).r * 0.25, far);
	h = mix(h, h * 0.62 + chip * 0.38, close);

	float band = texture(paint, vec2(p1 * 0.10 + wpos.y / 610.0, wpos.y / 41.0)).r;
	// broad colour comes from weather running down the face; facets only cut thin dark cracks in it
	float run = texture(paint, vec2(ux.x * 2.0, ux.y * 0.8)).r * b.x + texture(paint, uy * 1.0).r * b.y + texture(paint, vec2(uz.x * 2.0, uz.y * 0.8)).r * b.z;
	float run2 = texture(paint, vec2(ux.x * 9.0, ux.y * 2.6)).r * b.x + texture(paint, uy * 6.0).r * b.y + texture(paint, vec2(uz.x * 9.0, uz.y * 2.6)).r * b.z;
	float tone = smoothstep(0.24, 0.76, mix(run * 0.58 + run2 * 0.42, run * 0.86 + run2 * 0.14, smoothstep(60.0, 500.0, dist))) * mix(0.42, 1.0, smoothstep(0.02, 0.34, h)) + close * (chip - 0.4) * 0.25;
	vec3 grey = mix(vec3(0.085, 0.085, 0.095), vec3(0.42, 0.405, 0.365), tone);
	grey *= mix(vec3(0.84, 0.90, 1.04), vec3(1.08, 1.02, 0.92), smoothstep(0.35, 0.65, p2 * 0.5 + p1 * 0.5));
	vec3 ice = mix(vec3(0.15, 0.24, 0.52), vec3(0.62, 0.72, 0.94), tone);
	ice = mix(ice, vec3(0.38, 0.31, 0.64), smoothstep(0.50, 0.66, band) * 0.55);
	vec3 teal = mix(vec3(0.018, 0.060, 0.080), vec3(0.13, 0.30, 0.33), tone);
	vec3 burnt = mix(vec3(0.050, 0.036, 0.028), vec3(0.33, 0.215, 0.13), tone);
	// flat-lying strata, each bed its own shade
	vec3 red = mix(vec3(0.30, 0.10, 0.055), vec3(0.66, 0.33, 0.18), smoothstep(0.34, 0.62, band));
	red = mix(red, vec3(0.60, 0.40, 0.26), smoothstep(0.58, 0.76, band) * 0.6) * (0.62 + 0.55 * tone);
	red = mix(red, vec3(0.60, 0.42, 0.25) * (0.7 + 0.45 * tone), bareness * 0.7);
	vec3 rock = kind < 0.25 ? mix(ice, teal, kind * 4.0) : kind < 0.5 ? mix(teal, grey, kind * 4.0 - 1.0) : kind < 0.75 ? mix(grey, burnt, kind * 4.0 - 2.0) : mix(burnt, red, kind * 4.0 - 3.0);

	// moss and lichen hang down grey faces from the turf above
	float damp = smoothstep(0.47, 0.60, p1 * 0.35 + small * 0.35 + big * 0.30) * (1.0 - smoothstep(0.10, 0.24, abs(kind - 0.42)));
	rock = mix(rock, turf * vec3(0.62, 0.72, 0.60) + vec3(0.012, 0.016, 0.0), damp * mix(0.62, 0.35, bareness));

	float steep = 1.0 - n.y + ((h - 0.5) * 0.30 + (p2 - 0.5) * 0.14) * (1.0 - far * 0.6);
	float stone = smoothstep(0.23 - bareness * 0.12, 0.31 - bareness * 0.10, steep);
	stone = max(stone, ash * smoothstep(0.30, 0.55, h * 0.6 + p2 * 0.4) * 0.85);
	stone = mix(stone, smoothstep(0.32, 0.42, 1.0 - n.y + (h - 0.5) * 0.1), sand * (1.0 - bareness));
	// wind ripples: whole numbers of waves per 1024 m
	float slow = textureLod(paint, wpos.xz / 256.0, 4.5).r;
	float wave = dot(wpos.xz, vec2(214.0, 1310.0) / 1024.0) + (slow - 0.5) * 26.0 + (textureLod(paint, wpos.xz / 64.0, 4.5).r - 0.5) * 3.0;
	float crest = sin(wave * 6.28318);
	float rip = sand * (1.0 - stone) * (1.0 - smoothstep(14.0, 70.0, dist)) * smoothstep(0.30, 0.55, p1 * 0.5 + slow * 0.5) * smoothstep(0.80, 0.93, n.y);
	turf *= 1.0 + rip * (crest * 0.17 - 0.06);
	ALBEDO = mix(turf, rock, stone);
	// firelight on ground close to the melt
	EMISSION = vec3(1.0, 0.22, 0.02) * ash * smoothstep(37.0, 29.5, wpos.y) * (0.10 + 0.35 * smoothstep(0.55, 0.3, h));
	ROUGHNESS = 1.0;

	vec2 tx = texture(crag_n, ux * 2.0).rg + texture(crag_n, ux * 8.0).rg - 1.0;
	vec2 ty = texture(crag_n, uy * 2.0).rg + texture(crag_n, uy * 8.0).rg - 1.0;
	vec2 tz = texture(crag_n, uz * 2.0).rg + texture(crag_n, uz * 8.0).rg - 1.0;
	vec3 bump = vec3(0.0, -tx.y, tx.x) * b.x + vec3(ty.x, 0.0, ty.y) * b.y + vec3(tz.x, -tz.y, 0.0) * b.z;
	bump += (vec3(0.0, chip - 0.5, chip - 0.5) * b.x + vec3(chip - 0.5, 0.0, 0.5 - chip) * b.y + vec3(chip - 0.5, 0.5 - chip, 0.0) * b.z) * close * 1.2;
	n = normalize(n + bump * stone * mix(0.95, 0.35, smoothstep(60.0, 900.0, dist)) + vec3(0.21, 0.0, 0.98) * cos(wave * 6.28318) * rip * 0.5);
	lit_n = n;
	sandy = sand * (1.0 - stone);
	vec2 g = floor(wpos.xz * 90.0);
	grain = fract(sin(dot(mod(g, 4096.0), vec2(12.9898, 78.233))) * 43758.5453) * (1.0 - smoothstep(6.0, 26.0, dist));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	AO = mix(1.0, 0.45 + 0.55 * smoothstep(0.2, 0.6, h), stone);
	AO_LIGHT_AFFECT = 0.35;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = smoothstep(-0.06, 0.72, nl);
	if (sandy > 0.01) {
		// sand scatters light sideways: sharpen the terminator so every dune and ripple reads,
		// then add the liquid sheen and stray glints of sun-struck grains
		vec3 l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		float contrast = clamp(3.2 * dot(normalize(lit_n * vec3(1.0, 0.42, 1.0)), l) - 0.35, 0.0, 1.0);
		d = mix(d, contrast * 0.92, sandy);
		float rim = pow(1.0 - clamp(dot(lit_n, v), 0.0, 1.0), 5.0) * 0.35;
		float ocean = pow(max(dot(lit_n, normalize(v + l)), 0.0), 26.0) * 0.30;
		vec3 spark = normalize(vec3(grain, fract(grain * 57.0), fract(grain * 311.0)) * 2.0 - 1.0);
		float glint = step(0.988, max(dot(reflect(-l, normalize(lit_n + spark * 0.7)), v), 0.0)) * step(0.55, grain) * 1.6;
		SPECULAR_LIGHT += max(rim, ocean) * sandy * nl * vec3(1.0, 0.86, 0.62) * ATTENUATION * LIGHT_COLOR * 0.35 + glint * sandy * ATTENUATION * LIGHT_COLOR * 0.4;
	}
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
}
