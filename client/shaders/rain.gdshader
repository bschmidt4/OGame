shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix, fog_disabled;
// Rain, driving snow and blown sand: thousands of streaks in a box that wraps round the camera, all
// moved here so they cost the processor nothing. "roof" holds the height of whatever is overhead at
// each place, so nothing falls indoors and splashes land on roofs as well as the ground.
// INSTANCE_CUSTOM: three random numbers, and 1 for a splash.
global uniform float wetness;
uniform sampler2D roof : repeat_enable, filter_nearest;
uniform vec3 blow = vec3(2.0, -17.0, 1.0);
uniform float amount = 0.0;
uniform float stretch = 0.045; // seconds of travel each streak shows
uniform float wide = 0.012;
uniform float sway = 0.0;
uniform vec4 tint : source_color = vec4(0.8, 0.88, 1.0, 0.35);
const vec3 BOX = vec3(32.0, 20.0, 32.0);
varying float show;
varying float splash;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 r = INSTANCE_CUSTOM.xyz;
	splash = INSTANCE_CUSTOM.w;
	show = step(fract(r.x * 7.31 + r.y * 3.17), amount);
	if (splash < 0.5) {
		vec3 p = r * BOX + blow * TIME * (0.85 + 0.3 * r.y);
		p.xz += vec2(sin(TIME * 1.7 + r.x * 40.0), cos(TIME * 1.3 + r.z * 40.0)) * sway;
		p = cam + mod(p - cam, BOX) - BOX * 0.5;
		float over = textureLod(roof, p.xz / 32.0, 0.0).r;
		float d = distance(p, cam);
		show *= step(over, p.y) * smoothstep(0.6, 1.6, d) * (1.0 - smoothstep(12.0, 16.0, d));
		vec3 along = blow * stretch;
		vec3 side = normalize(cross(along + vec3(0.0001), p - cam)) * wide * (1.0 + d * 0.10);
		VERTEX = p + along * UV.y + side * (UV.x - 0.5) * 2.0;
	} else {
		float beat = TIME * 2.6 + r.y * 9.0;
		vec2 hop = fract(vec2(floor(beat) * 0.7548, floor(beat) * 0.5698) + r.xz) * 32.0;
		vec2 p = cam.xz + mod(hop - cam.xz, vec2(32.0)) - 16.0;
		float over = textureLod(roof, p / 32.0, 0.0).r;
		float age = fract(beat);
		float d = distance(vec3(p.x, over, p.y), cam);
		show *= step(-900.0, over) * (1.0 - age) * (1.0 - smoothstep(9.0, 15.0, d)) * step(-1.0, blow.y * 0.1 + 0.0) * step(blow.y, -8.0);
		VERTEX = vec3(p.x, over + 0.03, p.y) + vec3(UV.x - 0.5, 0.0, UV.y - 0.5) * (0.05 + 0.22 * age);
	}
	if (show < 0.01) VERTEX = vec3(0.0, -1.0e5, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float a;
	if (splash < 0.5) {
		float x = abs(UV.x - 0.5) * 2.0;
		a = (1.0 - x * x) * sin(UV.y * PI);
	} else {
		float d = length(UV - 0.5) * 2.0;
		a = smoothstep(0.55, 0.8, d) * smoothstep(1.0, 0.9, d) * 1.3;
	}
	ALBEDO = tint.rgb;
	ALPHA = a * tint.a * show;
}
