shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Blades take the ground's colour and light, brighten to the tip, roll with the wind,
// and part around the player.

global uniform vec3 player_pos;
uniform float fade_start = 48.0;
uniform float fade_end = 78.0;
varying float tip;
varying float gust;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tip = UV.y;
	float d = distance(root.xz, CAMERA_POSITION_WORLD.xz);
	float keep = 1.0 - smoothstep(fade_start, fade_end, d);
	keep *= smoothstep(0.7, 2.6, distance(root, CAMERA_POSITION_WORLD)); // never fill the lens
	gust = sin(root.x * 0.09 + root.z * 0.06 - TIME * 1.6) * 0.5 + 0.5;
	gust *= sin(root.x * 0.021 - root.z * 0.034 - TIME * 0.5) * 0.5 + 0.5;
	float bend = tip * tip * (0.12 + gust * 0.55 + sin(TIME * 4.0 + root.x * 1.7 + root.z) * 0.05);
	w.xz += vec2(0.85, 0.5) * bend * 0.8;
	w.y -= bend * bend * 0.35;
	vec2 away = root.xz - player_pos.xz;
	float push = (1.0 - smoothstep(0.2, 1.1, length(away))) * step(abs(root.y - player_pos.y), 1.5);
	w.xz += normalize(away + 0.001) * push * tip * 0.6;
	w.y -= push * tip * 0.35;
	w = mix(root - vec3(0.0, 0.2, 0.0), w, keep);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec3 c = lin(COLOR.rgb);
	ALBEDO = c * mix(0.80, 1.12 + gust * 0.30, tip);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.05, 0.12, nl) * 0.72 + smoothstep(0.42, 0.62, nl) * 0.28;
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * tip * 0.6;
	DIFFUSE_LIGHT += (lit + through) * ATTENUATION * LIGHT_COLOR / PI;
}
