shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Blades take the ground's colour and light, brighten to the tip, roll with the wind,
// and part around the player.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
global uniform vec3 player_pos;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform float fade_start = 62.0;
uniform float fade_end = 94.0;
instance uniform float total = 0.0;
varying float tip;
varying float gust;
varying float patchy;
varying float near;
varying vec3 round_n;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tip = UV.y;
	float d = distance(root.xz, CAMERA_POSITION_WORLD.xz);
	float keep = 1.0 - smoothstep(fade_start, fade_end, d);
	// thin out blade by blade, each one sinking away, so no patch edge ever shows
	float share = mix(1.0, 0.22, smoothstep(4.0, 60.0, d));
	if (total > 0.0) keep *= 1.0 - smoothstep(share - 0.06, share, float(INSTANCE_ID) / total * 0.94);
	keep *= smoothstep(0.7, 2.6, distance(root, CAMERA_POSITION_WORLD)); // never fill the lens
	// fewer blades are drawn far away, so each one widens to cover the same ground
	w.xz += (w.xz - root.xz) * smoothstep(8.0, 60.0, d) * 1.3;
	// a blade seen edge-on would vanish: thicken it across the view instead
	vec3 across = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - w);
	float edge = abs(dot(across, to_eye));
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	w += right * UV.x * sign(dot(right, across) + 0.0001) * 0.014 * edge * (1.0 - tip) * smoothstep(1.5, 5.0, d);
	patchy = textureLod(paint, root.xz / 128.0, 0.0).r * 0.7 + textureLod(paint, root.xz / 16.0, 0.0).r * 0.3;
	// wind: two noise fields drifting at different speeds, so gusts cross the field like swell
	float broad = textureLod(paint, root.xz / 256.0 - TIME * vec2(0.024, 0.014), 0.0).r;
	float fine = textureLod(paint, root.xz / 32.0 - TIME * vec2(0.06, 0.03), 0.0).r;
	gust = smoothstep(0.42, 0.72, broad * 0.7 + fine * 0.3);
	float phase = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5) * 6.28;
	float bend = tip * tip * (0.08 + gust * 0.62 + sin(TIME * (3.0 + gust * 3.0) + phase) * (0.03 + gust * 0.05));
	w.xz += vec2(0.86, 0.5) * bend * 0.6;
	w.y -= bend * bend * 0.3;
	// round the flat blade off, and settle into the lie of the land with distance
	vec3 face = normalize(cross(across, vec3(0.0, 1.0, 0.0)));
	if (dot(face, to_eye) < 0.0) face = -face;
	round_n = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(face + across * UV.x * 0.8 + vec3(0.0, 0.9, 0.0)), 0.62 * (1.0 - smoothstep(12.0, 45.0, d))));
	near = 1.0 - smoothstep(20.0, 70.0, d);
	vec2 away = root.xz - player_pos.xz;
	float push = (1.0 - smoothstep(0.2, 1.0, length(away))) * step(abs(root.y - player_pos.y), 1.5);
	w.xz += normalize(away + 0.001) * push * tip * 0.45;
	w.y -= push * tip * 0.3;
	w = mix(root - vec3(0.0, 0.2, 0.0), w, keep);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	float tip_ = clamp(tip, 0.0, 1.0);
	vec3 c = lin(tone_in.rgb);
	c = mix(c * vec3(0.80, 0.90, 0.90), c * vec3(1.18, 1.08, 0.82), smoothstep(0.36, 0.62, patchy));
	c *= 1.0 + clamp(gust, 0.0, 1.0) * 0.20 * tip_; // light runs over the tips where the wind bends them
	ALBEDO = c * mix(mix(vec3(0.86, 0.90, 0.86), vec3(0.42, 0.54, 0.46), clamp(near, 0.0, 1.0)), mix(vec3(1.06, 1.04, 0.98), vec3(1.26, 1.20, 1.00), clamp(near, 0.0, 1.0)), smoothstep(0.0, 0.9, tip_));
	NORMAL = facing_of((VIEW_MATRIX * vec4(round_n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	AO = mix(1.0, 0.55 + 0.45 * tip_, clamp(near, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.3;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * clamp(tip, 0.0, 1.0) * 0.9;
	float sheen = pow(clamp(dot(NORMAL, facing_of(LIGHT + VIEW)), 0.0, 1.0), 24.0) * clamp(tip, 0.0, 1.0) * (0.25 + clamp(gust, 0.0, 1.0)) * clamp(near, 0.0, 1.0);
	DIFFUSE_LIGHT += (smoothstep(-0.10, 0.80, nl) + through + sheen * 0.8) * sunny * LIGHT_COLOR / PI;
}
