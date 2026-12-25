shader_type spatial;
render_mode specular_disabled;
// Ground and boulders: turf on the flats, fluted rock on the steeps, moss in between.
// COLOR.rgb is the turf; COLOR.a is the rock beneath (0 ice, 0.5 grey stone, 1 red sandstone).
// UV.x is how thickly grass grows: among its blades the ground lies in their shade, and past the last of
// them it takes over their colour, their sheen and the gusts that cross them (client/sward.gd).
// Every horizontal scale divides 1024 m, so nothing jumps when the origin moves.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : repeat_enable, filter_linear_mipmap_anisotropic; // tools/rock.gd
uniform float bareness = 0.0; // boulders show more stone than hills do
uniform float painted = 0.0; // premade rocks bring their own painted edges, on UV
uniform sampler2D edges : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float grown = 0.0; // how far off the last blades of grass stand
varying float meadow; // how much this passes for a field of grass seen from afar
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 lit_n;
varying float sandy;
varying float snowy;
varying float grain;
varying float pooled;
global uniform vec3 air_low; // the colour of the sky near the horizon

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec3 n = facing_of(wnrm);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(25.0, 140.0, dist);
	float p1 = texture(paint, wpos.xz / 128.0).r;
	float p2 = texture(paint, wpos.xz / 16.0).r;
	float p3 = texture(paint, wpos.xz / 2.0).r;

	vec3 turf = lin(tone_in.rgb);
	turf = mix(turf * vec3(0.80, 0.90, 0.90), turf * vec3(1.18, 1.08, 0.82), smoothstep(0.36, 0.62, p1 * 0.7 + p2 * 0.3));
	turf *= 1.0 + (p2 - 0.5) * 0.25;

	float kind = tone_in.a;
	float ash = 1.0 - smoothstep(0.0, 0.24, abs(kind - 0.75));
	float sand = smoothstep(0.80, 0.98, kind);

	// sand is one pale thing from dune to dune: finer mottling than turf, and grit underfoot
	float close_by = 1.0 - smoothstep(4.0, 30.0, dist);
	float grit2 = texture(paint, wpos.xz * 1.5).r * 0.5 + texture(paint, wpos.zx * 6.0).r * 0.5;
	vec3 dune = lin(tone_in.rgb) * mix(vec3(1.0, 0.90, 0.80), vec3(1.06, 1.0, 0.94), smoothstep(0.35, 0.65, p1 * 0.6 + p2 * 0.4));
	dune *= 1.0 + (p2 - 0.5) * 0.14 + (p3 - 0.5) * 0.16 * near + (grit2 - 0.5) * 0.75 * close_by;
	turf = mix(turf, dune, sand);

	// Rock is chiselled blocks at three sizes, seen from the side that faces us most squarely.
	vec3 b = pow(abs(n), vec3(7.0));
	b /= b.x + b.y + b.z;
	vec2 ux = vec2(wpos.z, -wpos.y);
	vec2 uz = vec2(wpos.x, -wpos.y);
	vec2 uy = wpos.xz;
	float far = smoothstep(40.0, 420.0, dist);
	float close = 1.0 - smoothstep(12.0, 80.0, dist);
	vec4 r0 = texture(rock_tex, ux / 64.0) * b.x + texture(rock_tex, uy / 64.0) * b.y + texture(rock_tex, uz / 64.0) * b.z;
	vec4 r1 = texture(rock_tex, ux / 16.0) * b.x + texture(rock_tex, uy / 16.0) * b.y + texture(rock_tex, uz / 16.0) * b.z;
	vec4 r2 = false ? texture(rock_tex, ux / 4.0) * b.x + texture(rock_tex, uy / 4.0) * b.y + texture(rock_tex, uz / 4.0) * b.z : vec4(0.5);
	float h = mix(r1.b * 0.7 + r0.b * 0.3, r0.b * 0.65 + r1.b * 0.35, far);
	h = mix(h, h * 0.8 + r2.b * 0.2, close);
	float grit = texture(paint, wpos.xz / 8.0 + wpos.y / 8.0).r;

	float band = texture(paint, vec2(p1 * 0.10 + wpos.y / 610.0, wpos.y / 41.0)).r;
	float shade = mix(r1.a * 0.55 + r0.a * 0.45, r0.a * 0.7 + r1.a * 0.3, far);
	// darker in the joints, paler on the worn edges, and broad weather over all of it
	// each face takes its shade from the way it leans, as a painter would block it in
	float facing = (0.5 - r0.g) * mix(1.1, 1.5, far) + (0.5 - r1.g) * mix(1.0, 0.45, far) + (r0.r - 0.5) * 0.5 + (r1.r - 0.5) * 0.35;
	float tone = 0.50 + (0.5 - r0.g) * 1.5 * (1.0 - b.y) + (r0.r - 0.5) * 0.6 + (band - 0.5) * 0.35;
	tone = 0.36 + 0.16 * smoothstep(0.34, 0.50, tone) + 0.16 * smoothstep(0.56, 0.72, tone); // three broad shades, a plane to each
	tone += 0.10 * smoothstep(0.62, 0.80, r0.b) - 0.14 * smoothstep(0.42, 0.20, r0.b); // pale worn edges, and joints
	if (painted > 0.0) tone = 0.04 + 0.80 * texture(edges, UV).r;
	vec3 grey = mix(vec3(0.105, 0.098, 0.098), vec3(0.50, 0.445, 0.365), tone);
	grey *= mix(vec3(0.92, 0.95, 1.02), vec3(1.10, 1.02, 0.88), smoothstep(0.30, 0.70, p1));
	vec3 ice = mix(vec3(0.17, 0.27, 0.52), vec3(0.68, 0.78, 0.95), tone);
	ice = mix(ice, vec3(0.38, 0.31, 0.64), smoothstep(0.50, 0.66, band) * 0.45);
	vec3 teal = mix(vec3(0.018, 0.060, 0.080), vec3(0.14, 0.31, 0.33), tone);
	vec3 burnt = mix(vec3(0.050, 0.036, 0.028), vec3(0.34, 0.22, 0.135), tone);
	// flat-lying strata, each bed its own shade
	vec3 red = mix(vec3(0.34, 0.125, 0.065), vec3(0.68, 0.35, 0.19), smoothstep(0.34, 0.62, band));
	red = mix(red, vec3(0.64, 0.43, 0.28), smoothstep(0.58, 0.76, band) * 0.6) * (0.55 + 0.70 * tone);
	// thin beds within the thick ones, some standing proud with shade beneath them
	float beds = texture(paint, vec2(p1 * 0.22 + 0.3, wpos.y / 9.0 + (p2 - 0.5) * 0.03)).r * 0.6 + texture(paint, vec2(p2 * 0.10 + 0.7, wpos.y / 3.1)).r * 0.4 * (1.0 - far);
	red *= mix(1.0, mix(0.62, 1.16, smoothstep(0.38, 0.56, beds)), (1.0 - b.y) * (1.0 - far * 0.6) * (1.0 - bareness * 0.6));
	red = mix(red, vec3(0.60, 0.42, 0.25) * (0.7 + 0.45 * tone), bareness * 0.7);
	vec3 rock = kind < 0.25 ? mix(ice, teal, kind * 4.0) : kind < 0.5 ? mix(teal, grey, kind * 4.0 - 1.0) : kind < 0.75 ? mix(grey, burnt, kind * 4.0 - 2.0) : mix(burnt, red, kind * 4.0 - 3.0);

	// which way each block's face points
	vec2 g0 = (r0.rg - 0.5) * 2.0;
	vec2 g1 = (r1.rg - 0.5) * 2.0;
	vec2 g2 = (r2.rg - 0.5) * 2.0 * close;
	vec2 gs = (g0 * 2.2 + g1 * 0.30) * (1.0 - painted);
	vec3 bump = vec3(0.0, -gs.y, gs.x) * b.x + vec3(gs.x, 0.0, gs.y) * b.y + vec3(gs.x, -gs.y, 0.0) * b.z;
	vec3 cut = facing_of(n + bump * mix(1.0, 0.7, far));

	// moss and lichen hang down grey faces from the turf above
	float damp = smoothstep(0.50, 0.66, p1 * 0.4 + p2 * 0.3 + (1.0 - h) * 0.3) * (1.0 - smoothstep(0.10, 0.24, abs(kind - 0.42)));
	rock = mix(rock, turf * vec3(0.62, 0.72, 0.60) + vec3(0.012, 0.016, 0.0), damp * mix(0.42, 0.30, bareness));

	// turf keeps hold of every block that leans back far enough
	float steep = 1.0 - mix(n.y, cut.y, 0.45 * smoothstep(0.06, 0.20, 1.0 - n.y)) + ((h - 0.62) * 0.24 + (p2 - 0.5) * 0.14) * (1.0 - far * 0.6);
	float stone = smoothstep(0.23 - bareness * 0.12, 0.31 - bareness * 0.10, steep);
	stone = max(stone, ash * smoothstep(0.30, 0.55, h * 0.6 + p2 * 0.4) * 0.85);
	stone = mix(stone, smoothstep(0.32, 0.42, 1.0 - n.y + (h - 0.62) * 0.35), sand * (1.0 - bareness));
	// wind ripples: whole numbers of waves per 1024 m
	float slow = textureLod(paint, wpos.xz / 256.0, 4.5).r;
	float wave = dot(wpos.xz, vec2(214.0, 1310.0) / 1024.0) + (slow - 0.5) * 26.0 + (textureLod(paint, wpos.xz / 64.0, 4.5).r - 0.5) * 3.0;
	float crest = sin(wave * 6.28318);
	float rip = sand * (1.0 - stone) * (1.0 - smoothstep(14.0, 70.0, dist)) * smoothstep(0.30, 0.55, p1 * 0.5 + slow * 0.5) * smoothstep(0.80, 0.93, n.y);
	turf *= 1.0 + rip * (crest * 0.17 - 0.06);
	// snow lies in long wind-packed drifts, blue in their lee
	float snow = smoothstep(0.74, 0.90, tone_in.b) * (1.0 - stone);
	vec2 drift = vec2(textureLod(paint, (wpos.xz + vec2(1.0, 0.0)) / 32.0, 2.0).r - textureLod(paint, (wpos.xz - vec2(1.0, 0.0)) / 32.0, 2.0).r, textureLod(paint, (wpos.xz + vec2(0.0, 1.0)) / 32.0, 2.0).r - textureLod(paint, (wpos.xz - vec2(0.0, 1.0)) / 32.0, 2.0).r);
	turf = mix(turf, mix(vec3(0.50, 0.62, 0.90), vec3(0.93, 0.95, 1.0), smoothstep(0.34, 0.58, p2 * 0.5 + p1 * 0.5 + drift.x * 0.6)), snow * 0.65);
	float lawn = clamp(UV.x, 0.0, 1.0) * (1.0 - bareness) * (1.0 - painted) * (1.0 - stone) * (1.0 - snow);
	float down = smoothstep(0.2, 0.7, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y); // from above one sees in between the blades
	float among = grown > 0.0 ? 1.0 - smoothstep(5.0, mix(55.0, 130.0, down), dist) : 0.0;
	meadow = lawn * (1.0 - among);
	// old stems and shade between the roots near by; tussocks that show from above further off
	float tuft = texture(paint, wpos.xz * 2.0 + (p3 - 0.5) * 0.7).r * 0.5 + texture(paint, wpos.zx * 7.0 + p3).r * 0.5 * near;
	turf *= mix(vec3(1.0), mix(vec3(0.17, 0.23, 0.16), vec3(0.52, 0.58, 0.42), smoothstep(0.30, 0.66, tuft)), lawn * among);
	turf *= 1.0 + (tuft - 0.4) * 0.25 * meadow * near;
	if (meadow > 0.01) {
		float gust = wind_at(paint, wpos.xz, TIME);
		turf *= 1.0 + gust * 0.12 * meadow;
	}
	ALBEDO = mix(turf, rock, stone);
	// rain darkens everything, and lies in the hollows of level ground
	float soak = wetness * (1.0 - snow);
	float lie = smoothstep(0.90, 0.985, n.y) * (1.0 - bareness);
	float pool = soak * lie * smoothstep(0.545, 0.60, p1 * 0.25 + p2 * 0.55 + p3 * 0.20 * near + soak * 0.02) * (1.0 - smoothstep(60.0, 130.0, dist));
	ALBEDO *= mix(1.0, 0.62, soak) * mix(1.0, 0.45, pool);
	// firelight on ground close to the melt
	EMISSION = vec3(1.0, 0.22, 0.02) * ash * smoothstep(37.0, 29.5, wpos.y) * (0.10 + 0.35 * smoothstep(0.55, 0.3, h));
	if (soak > 0.0) { // a wet sheen, and the sky in the pools
		vec3 back = facing_of((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float ring = pool > 0.0 ? sin(TIME * 9.0 + p3 * 40.0) * 0.03 : 0.0;
		float fres = pow(1.0 - clamp(back.y + ring, 0.0, 1.0), 4.0);
		float shine = max(pool * (0.10 + 0.75 * fres), soak * 0.22 * fres);
		ALBEDO *= 1.0 - shine;
		vec4 seen = rays_on > 0.5 ? textureLod(ray_mirror, SCREEN_UV + vec2(ring) * 0.3, 0.0) : vec4(0.0);
		EMISSION += (air_low * (1.0 - seen.a) + seen.rgb) * shine;
	}
	ROUGHNESS = 1.0;

	n = facing_of(mix(n, cut, stone * (1.0 - pool)) + vec3(0.21, 0.0, 0.98) * cos(wave * 6.28318) * rip * 0.5 - vec3(drift.x, 0.0, drift.y) * snow * 1.6 * (1.0 - smoothstep(60.0, 220.0, dist)));
	lit_n = n;
	sandy = sand * (1.0 - stone);
	snowy = snow;
	vec2 g = floor(wpos.xz * 90.0);
	grain = fract(sin(dot(mod(g, 4096.0), vec2(12.9898, 78.233))) * 43758.5453) * (1.0 - smoothstep(6.0, 26.0, dist));
	pooled = pool;
	NORMAL = facing_of((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	AO = mix(1.0, 0.75 + 0.25 * smoothstep(0.15, 0.60, h), stone);
	AO_LIGHT_AFFECT = 0.35;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float d = smoothstep(-0.06, 0.72, nl);
	if (sandy > 0.01) {
		// sand scatters light sideways: sharpen the terminator so every dune and ripple reads,
		// then add the liquid sheen and stray glints of sun-struck grains
		vec3 l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		float contrast = clamp(3.2 * dot(facing_of(lit_n * vec3(1.0, 0.42, 1.0)), l) - 0.35, 0.0, 1.0);
		d = mix(d, contrast * 0.92, sandy);
		float rim = pow(1.0 - clamp(dot(lit_n, v), 0.0, 1.0), 5.0) * 0.35;
		float ocean = pow(max(dot(lit_n, facing_of(v + l)), 0.0), 26.0) * 0.30;
		vec3 spark = facing_of(vec3(grain, fract(grain * 57.0), fract(grain * 311.0)) * 2.0 - 1.0);
		float glint = step(0.988, max(dot(reflect(-l, facing_of(lit_n + spark * 0.7)), v), 0.0)) * step(0.55, grain) * 1.6;
		SPECULAR_LIGHT += max(rim, ocean) * sandy * nl * vec3(1.0, 0.86, 0.62) * sunny * LIGHT_COLOR * 0.35 + glint * sandy * sunny * LIGHT_COLOR * 0.4;
	}
	if (snowy > 0.01) { // stray crystals catch the sun
		vec3 l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 spark = facing_of(vec3(grain, fract(grain * 57.0), fract(grain * 311.0)) * 2.0 - 1.0);
		SPECULAR_LIGHT += step(0.985, max(dot(reflect(-l, facing_of(lit_n + spark * 0.8)), v), 0.0)) * step(0.6, grain) * snowy * 1.3 * sunny * LIGHT_COLOR;
	}
	if (meadow > 0.01) // light comes through the blades towards whoever faces the sun
		d = mix(d, smoothstep(-0.10, 0.80, nl) + pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * 0.55, clamp(meadow, 0.0, 1.0));
	DIFFUSE_LIGHT += cel(0.12 * smoothstep(-0.10, 0.45, nl), dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.0);
}
