// Every number a place is multiplied by gives whole waves per 1024 m, so nothing jumps when the origin moves.
// How plants lean in the wind. Wood and leaves both go through here, so a twig never leaves its bough.
// v: a corner in the plant's own space, w: the same in the world, sway: metres at full height.
vec3 blown(vec3 v, vec3 w, float sway) {
	float k = sway * smoothstep(0.0, 6.0, v.y + 0.6);
	v.x += (sin(TIME * 1.1 + w.x * 0.147262 + w.z * 0.098175) + 0.35 * sin(TIME * 3.7 + w.y * 2.0 + w.x * 1.000165)) * k;
	v.z += (cos(TIME * 0.9 + w.z * 0.171806) + 0.35 * sin(TIME * 3.1 + w.y * 1.7 + w.z * 1.000165)) * k * 0.7;
	return v;
}
