shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Reeds and sedge: whole bunches of blades, standing where client/terrain_job.gd put them.

#include "res://client/shaders/blade.gdshaderinc"
#include "res://client/shaders/wake.gdshaderinc"
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform float fade_start = 62.0;
uniform float fade_end = 94.0;
instance uniform float total = 0.0;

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
	gust = wind_at(paint, root.xz, TIME);
	float phase = fract(float(INSTANCE_ID) * 0.618034) * 6.28; // not from where it stands: that number changes with the origin
	float bend = tip * tip * (0.08 + gust * 0.62 + sin(TIME * (1.6 + phase * 0.12) + phase) * (0.03 + gust * 0.07));
	w.xz += vec2(0.86, 0.5) * bend * 0.6;
	w.y -= bend * bend * 0.3;
	// round the flat blade off, and settle into the lie of the land with distance
	vec3 face = normalize(cross(across, vec3(0.0, 1.0, 0.0)));
	if (dot(face, to_eye) < 0.0) face = -face;
	round_n = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(face + across * UV.x * 0.8 + vec3(0.0, 0.9, 0.0)), 0.12 * (1.0 - smoothstep(12.0, 45.0, d))));
	near = 1.0 - smoothstep(20.0, 70.0, d);
	vec3 trod = trodden(root, phase / 6.28);
	w.xz += trod.xy * trod.z * tip * 0.38;
	w.y -= trod.z * tip * 0.3;
	w = mix(root - vec3(0.0, 0.2, 0.0), w, keep);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
