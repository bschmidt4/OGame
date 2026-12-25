shader_type spatial;
render_mode specular_disabled;
// Standing stones: grained rock under lichen, moss at the foot, and signs pecked into the front.
// Everything is drawn in the stone's own space, so it leans and lies with it. The light is the ground's.
// COLOR.rgb darkens cracks and flakes; COLOR.a is 1 for the trodden earth round the feet.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D signs : repeat_enable, filter_linear_mipmap_anisotropic; // tools/megaliths.gd
uniform vec3 deep = vec3(0.10);   // the rock in its hollows and on its worn faces
uniform vec3 pale = vec3(0.50);
uniform vec3 turf = vec3(0.1, 0.2, 0.03); // what settles on top of it: moss, snow or sand
uniform vec3 earth = vec3(0.3, 0.2, 0.1);
uniform float crust = 1.0;        // how well lichen does here
instance uniform vec4 cell = vec4(0.0); // which sign: corner and size in the texture, none when size is 0
instance uniform vec4 pigment = vec4(0.0); // rubbed into the grooves
instance uniform float awake = 0.0;
instance uniform float phase = 0.0;
varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	facing = NORMAL;
}

vec2 sign_at(vec2 uv) { return texture(signs, cell.xy + clamp(uv, 0.004, 0.996) * cell.zw).rg; }

void fragment() {
	vec4 tone_in = kept(COLOR);
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sun_gets_in = through_clouds(wpos);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec3 n = facing_of(facing);
	float dist = length(VERTEX);
	float close = 1.0 - smoothstep(6.0, 40.0, dist);
	float calm = mix(0.45, 1.0, 1.0 - smoothstep(18.0, 90.0, dist)); // from afar a stone is one shade, not a speckle
	vec3 up = facing_of((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); // as it lies now
	vec3 p = at + vec3(phase, phase * 0.37, phase * 0.71);

	vec3 b = pow(abs(n), vec3(5.0));
	b /= b.x + b.y + b.z;
	vec4 r0 = texture(rock_tex, p.zy / 5.0) * b.x + texture(rock_tex, p.xz / 5.0) * b.y + texture(rock_tex, p.xy / 5.0) * b.z;
	vec4 r1 = texture(rock_tex, p.zy / 1.3) * b.x + texture(rock_tex, p.xz / 1.3) * b.y + texture(rock_tex, p.xy / 1.3) * b.z;
	// gneiss: bands that run up the stone and swirl, fine ones inside broad ones
	float bend = texture(paint, p.xy * 0.11 + p.z * 0.05).r;
	vec3 q = p + (bend - 0.5) * vec3(0.38, 0.0, 0.38);
	float coarse = texture(paint, vec2(q.z * 0.55, p.y * 0.050)).r * b.x + texture(paint, q.xz * 0.35).r * b.y + texture(paint, vec2(q.x * 0.55, p.y * 0.050)).r * b.z;
	float fine = texture(paint, vec2(q.z * 2.6, p.y * 0.16)).r * b.x + texture(paint, q.xz * 1.6).r * b.y + texture(paint, vec2(q.x * 2.6, p.y * 0.16)).r * b.z;
	float grit = texture(paint, p.zy * 3.1).r * b.x + texture(paint, p.xz * 3.1).r * b.y + texture(paint, p.xy * 3.1).r * b.z;
	float hollow = tone_in.r / 0.58; // 1 on the open face
	float tone = clamp(0.53 + ((coarse - 0.5) * 0.85 + (fine - 0.5) * 0.55 * mix(0.35, 1.0, close) + (r0.a - 0.5) * 0.35 + (r1.b - 0.6) * 0.45) * calm + (grit - 0.5) * 0.35 * close, 0.0, 1.0);
	vec3 rock = mix(deep, pale, tone) * mix(0.42, 1.0, hollow);
	rock *= mix(vec3(0.93, 0.97, 1.05), vec3(1.10, 1.0, 0.87), smoothstep(0.36, 0.62, bend));

	// lichen: old grey-white crusts, a mustard bloom where it is dry, none near the damp foot
	float damp = smoothstep(0.65, 0.05, at.y + (coarse - 0.5) * 1.6);
	vec2 l0 = vec2(texture(signs, p.zy / 1.9).g, texture(signs, p.zy / 0.8 + 0.3).g) * b.x + vec2(texture(signs, p.xz / 1.9).g, texture(signs, p.xz / 0.8 + 0.3).g) * b.y + vec2(texture(signs, p.xy / 1.9).g, texture(signs, p.xy / 0.8 + 0.3).g) * b.z;
	float where = texture(paint, p.xy * 0.16 + p.z * 0.13 + 0.5).r;
	float white = smoothstep(0.20, 0.32, l0.x) * smoothstep(0.34, 0.50, where + up.y * 0.10) * (1.0 - damp);
	float mustard = smoothstep(0.30, 0.42, l0.y) * smoothstep(0.47, 0.58, 1.0 - where + up.y * 0.22) * (1.0 - damp);
	float mealy = 0.72 + 0.5 * grit;
	rock = mix(rock, vec3(0.60, 0.58, 0.45) * mealy * (0.70 + 0.5 * l0.x), mix(0.30, white, calm) * 0.72 * crust);
	rock = mix(rock, vec3(0.50, 0.40, 0.10) * mealy, mix(0.18, mustard, calm) * 0.66 * crust);
	// algae and rain streaks below, moss where water stands
	rock *= mix(vec3(1.0), vec3(0.58, 0.62, 0.48), damp * 0.85);
	float grown = smoothstep(0.50, 0.72, up.y * 0.62 + (where - 0.5) * 0.9 + (grit - 0.5) * 0.35 + damp * 0.30 + (1.0 - hollow) * 0.4);
	rock = mix(rock, turf * (0.60 + 0.65 * grit), grown * 0.88);

	// the signs
	vec3 dent = vec3(0.0);
	float cut = 0.0;
	if (cell.z > 0.0) {
		float front = smoothstep(0.35, 0.65, n.z) * step(0.0, UV.x) * step(UV.x, 1.0) * step(0.0, UV.y) * step(UV.y, 1.0);
		float e = 0.006;
		cut = sign_at(UV).r * front;
		vec2 slope = vec2(sign_at(UV + vec2(e, 0.0)).r - sign_at(UV - vec2(e, 0.0)).r, sign_at(UV - vec2(0.0, e * 0.5)).r - sign_at(UV + vec2(0.0, e * 0.5)).r) * front;
		dent = vec3(slope, 0.0) * 1.5;
		// asleep they are only shadow and damp; woken, a pale warm lichen fills them, from the hand outwards
		float from = length((UV - vec2(0.52, 0.64)) * vec2(1.0, 2.0));
		float woke = clamp(awake * 2.6 - from, 0.0, 1.0);
		vec3 bed = mix(deep * 0.75, pigment.rgb * (0.65 + 0.6 * grit), pigment.a * mix(0.85, 0.65, fine));
		bed = mix(bed, mix(pigment.rgb * 1.5, vec3(0.86, 0.70, 0.40), 1.0 - pigment.a * 0.65) * (0.75 + 0.45 * grit), woke);
		rock = mix(rock, bed, smoothstep(0.10, 0.55, cut) * mix(0.72, 0.92, max(woke, pigment.a)));
		EMISSION = bed * woke * cut * 0.34;
	}
	vec3 soil = earth * (0.62 + 0.75 * coarse) * (0.80 + 0.4 * grit);
	ALBEDO = mix(rock, soil, tone_in.a);
	ALBEDO *= mix(1.0, 0.62, wetness * smoothstep(-0.6, 0.3, up.y));

	vec2 g = (r0.rg - 0.5) * 0.9 + (r1.rg - 0.5) * 0.9 * close + vec2(fine - 0.5, 0.0) * 1.1 * close;
	vec3 bump = vec3(0.0, -g.y, g.x) * b.x + vec3(g.x, 0.0, g.y) * b.y + vec3(g.x, -g.y, 0.0) * b.z;
	bump += (vec3(grit) - 0.5) * vec3(0.5, -0.4, 0.45) * close;
	n = facing_of(n + bump * (1.0 - tone_in.a * 0.7) * (1.0 - cut * 0.6) * (1.0 - grown * 0.6) + dent);
	NORMAL = facing_of((VIEW_MATRIX * vec4(facing_of(mat3(MODEL_MATRIX) * n), 0.0)).xyz);
	ROUGHNESS = 1.0;
	AO = mix(0.45, 1.0, hollow) * mix(1.0, 0.62, cut) * mix(1.0, smoothstep(-0.25, 0.55, at.y) * 0.45 + 0.55, 1.0 - tone_in.a);
	AO_LIGHT_AFFECT = 0.35;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	DIFFUSE_LIGHT += cel(dot(NORMAL, LIGHT), dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.2);
}
