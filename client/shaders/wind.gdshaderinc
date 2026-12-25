// How plants lean in the wind. Wood and leaves both go through here, so a twig never leaves its bough.
// v: a corner in the plant's own space, w: the same in the world, sway: metres at full height.
vec3 blown(vec3 v, vec3 w, float sway) {
	float k = sway * smoothstep(0.0, 6.0, v.y + 0.6);
	v.x += (sin(TIME * 1.1 + w.x * 0.15 + w.z * 0.1) + 0.35 * sin(TIME * 3.7 + w.y * 2.0 + w.x)) * k;
	v.z += (cos(TIME * 0.9 + w.z * 0.17) + 0.35 * sin(TIME * 3.1 + w.y * 1.7 + w.z)) * k * 0.7;
	return v;
}
