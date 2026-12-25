shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
// Grass. What stands for a tuft's transform is really twelve numbers about it, picked by
// client/gpu/sward_pick.glsl; Foliage.blades() has strips for eight blades, and each is grown here:
// where it stands in the tuft, how tall, which way it leans, and the curve wind and feet bend it into.

#include "res://client/shaders/blade.gdshaderinc"
#include "res://client/shaders/wake.gdshaderinc"
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
uniform float loose = 0.0; // above 0 nothing picks the tufts: thin them here, from this far on
uniform float reach = 150.0;

uvec3 pcg(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> uvec3(16u);
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return v;
}
vec3 chance(uvec3 h) { return vec3(h >> uvec3(8u)) / 16777216.0; }

void vertex() {
	uint id = uint(MODEL_MATRIX[0].x);
	uint hue = uint(MODEL_MATRIX[0].y);
	float grow = MODEL_MATRIX[0].z;
	vec2 slope = MODEL_MATRIX[1].xy;
	float height = MODEL_MATRIX[1].z;
	vec2 lean = MODEL_MATRIX[2].xy;
	float spread = MODEL_MATRIX[2].z;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 eye = CAMERA_POSITION_WORLD;
	float d = distance(root, eye);
	if (loose > 0.0) {
		float share = min(pow(loose / d, 1.3), 1.0) * (1.0 - smoothstep(reach * 0.72, reach, d));
		grow = smoothstep(grow - 0.06, grow, share);
		spread /= sqrt(max(share, 0.02));
	}
	// eight blades spread evenly over the tuft's ground, none like another
	float b = floor(UV2.x + 0.5);
	uvec3 dice = pcg(uvec3(id, uint(b), 9u));
	vec3 luck = chance(dice);
	vec3 more = chance(pcg(dice));
	vec2 off = (fract(vec2(0.7549, 0.5698) * b + chance(pcg(uvec3(id, 3u, 5u))).xy) - 0.5 + (luck.xy - 0.5) * 0.3) * spread;
	root += vec3(off.x, dot(slope, off) - 0.02, off.y);
	d = distance(root, eye);
	float tall = height * (0.52 + 0.62 * luck.z * (0.4 + 0.6 * more.x)) * grow;
	tall *= smoothstep(0.15, 0.7, d - tall); // never fill the lens
	float round_ = more.y * 6.2832;
	vec2 face = vec2(cos(round_), sin(round_));
	vec2 bend = lean + face * (0.10 + 0.34 * more.z * more.z);

	// wind: a gust lays blades over, ripples run through it, and each blade rocks at its own steady pace.
	// The pace may not follow the gust: TIME is large, and the least change to what it is multiplied by is a jolt.
	gust = wind_at(paint, root.xz, TIME - luck.z * 0.35);
	float sway = gust * 0.66 + sin(TIME * 2.1 - dot(root.xz, vec2(154.0, 90.0)) * 6.28318 / 1024.0 + luck.x) * (0.02 + gust * 0.10) + sin(TIME * (1.3 + luck.x) + luck.y * 6.28) * (0.03 + gust * 0.04);
	bend += vec2(0.86, 0.5) * sway * (0.55 + 0.45 * luck.y);
	vec3 trod = trodden(root, luck.z);
	bend = mix(bend, trod.xy, trod.z);
	bend *= min(1.0, 1.5 / max(length(bend), 0.01));
	float droop = 1.0 / sqrt(1.0 + dot(bend, bend)); // bent, not stretched

	// a curve from the root, straight up at first, through to the point
	float t = clamp(UV.y, 0.0, 1.0);
	vec3 p1 = vec3(bend.x * 0.12, 0.62 * mix(1.0, droop, 0.4), bend.y * 0.12) * tall;
	vec3 p2 = vec3(bend.x * droop, droop, bend.y * droop) * tall;
	vec3 at = 2.0 * t * (1.0 - t) * p1 + t * t * p2;
	vec3 along = normalize(2.0 * (1.0 - t) * p1 + 2.0 * t * (p2 - p1) + vec3(0.0, 1e-4, 0.0));
	// ease into the straighter strips that stand further off, so nobody sees them change
	float far = smoothstep(12.0, 45.0, d);

	// a blade seen edge-on would vanish: turn it to the eye by as much as it lacks, more so far away
	vec3 to_eye = normalize(eye - root);
	vec3 side = normalize(vec3(-face.y, 0.0, face.x));
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right *= sign(dot(right, side) + 1e-4);
	side = normalize(mix(side, right, clamp(abs(dot(side, to_eye)) * 0.75 + far * 0.6, 0.0, 1.0)));
	float wide = spread * (0.080 + 0.030 * luck.x) * (loose > 0.0 ? 0.65 : 1.0);
	wide = max(wide, d * 0.55 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y)); // no thinner than half a pixel
	wide *= mix(1.0 - t * t * 0.85, 1.0 - t * 0.75, far) * step(t, 0.999) * min(grow * 3.0, 1.0);
	VERTEX = root + at + side * UV.x * wide;

	vec3 flat_ = normalize(cross(side, along));
	if (dot(flat_, to_eye) < 0.0) flat_ = -flat_;
	vec3 ground = normalize(vec3(-slope.x, 1.0, -slope.y));
	round_n = normalize(mix(ground, normalize(flat_ + side * UV.x * 0.7 + ground * 0.9), 0.12 * (1.0 - far)));
	NORMAL = round_n;
	tip = t * mix(1.0, clamp(tall / 0.45, 0.45, 1.15), 1.0 - far);
	near = max(1.0 - smoothstep(20.0, 70.0, d), (1.0 - smoothstep(60.0, 170.0, d)) * smoothstep(0.2, 0.6, to_eye.y) * 0.8);
	patchy = textureLod(paint, root.xz / 128.0, 0.0).r * 0.7 + textureLod(paint, root.xz / 16.0, 0.0).r * 0.3;
	COLOR = vec4(vec3(float(hue & 255u), float(hue >> 8u & 255u), float(hue >> 16u & 255u)) / 255.0 * (0.97 + 0.06 * more.x) * (1.0 - 0.30 * trod.z), 1.0); // laid over, a blade shows its darker side
}
