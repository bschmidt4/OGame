#[compute]
#version 460
#extension GL_EXT_ray_query : require
#extension GL_EXT_buffer_reference : require
#extension GL_EXT_buffer_reference_uvec2 : require
// Real rays, against the real shapes of the world (client/rays.gd keeps them on the card).
// For every second pixel each way: one ray to somewhere on the sun's face, one ray out into the
// hemisphere for shade and for light bounced off whatever it meets, and off water one mirror ray.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "rays_common.glslinc"

layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer Floats { float v[]; };
layout(buffer_reference, std430, buffer_reference_align = 4) readonly buffer Uints { uint v[]; };
struct Part { uvec2 pos; uvec2 idx; uvec2 col; uvec2 uv; vec4 tint; uint kind; uint layer; float cut; uint pad; };

layout(set = 0, binding = 1) uniform accelerationStructureEXT scene;
layout(set = 0, binding = 2, std430) readonly buffer Parts { Part part[]; };
layout(set = 0, binding = 3) uniform sampler2D depth_tex;
layout(set = 0, binding = 4) uniform sampler2D normal_tex;
layout(set = 0, binding = 5) uniform sampler2DArray leaf_tex;
layout(set = 0, binding = 6) uniform sampler2D cloud_tex;
layout(set = 0, binding = 7, rgba16f) uniform writeonly restrict image2D out_light;  // bounced light, openness
layout(set = 0, binding = 8, rgba16f) uniform writeonly restrict image2D out_sun;    // sun, distance to what blocks it
layout(set = 0, binding = 9, rgba16f) uniform writeonly restrict image2D out_shape;  // normal, distance
layout(set = 0, binding = 10, rgba16f) uniform writeonly restrict image2D out_mirror;
layout(push_constant, std430) uniform P { mat4 normals; } pc; // view to world, for normals

const uint GROUND = 1u, LEAF = 2u, GLOW = 3u;
const uint SOLID = 1u, WATER = 2u;

vec3 lin(vec3 c) { return pow(max(c, 0.0), vec3(2.2)); }

uvec3 corners(Part p, int prim) {
	Uints i = Uints(p.idx);
	return uvec3(i.v[prim * 3], i.v[prim * 3 + 1], i.v[prim * 3 + 2]);
}

bool leaf_solid(uint which, int prim, vec2 b) {
	Part p = part[which];
	if (p.kind != LEAF) return true;
	uvec3 c = corners(p, prim);
	Floats t = Floats(p.uv);
	vec2 a = vec2(t.v[c.x * 2u], t.v[c.x * 2u + 1u]);
	if (a.x < -0.5) return true; // the solid heart of a crown
	vec2 uv = a * (1.0 - b.x - b.y) + vec2(t.v[c.y * 2u], t.v[c.y * 2u + 1u]) * b.x + vec2(t.v[c.z * 2u], t.v[c.z * 2u + 1u]) * b.y;
	return textureLod(leaf_tex, vec3(uv, float(p.layer)), 0.0).r > p.cut;
}

struct Hit { float t; uint which; int prim; vec2 b; mat4x3 to_world; };

bool fire(vec3 o, vec3 d, float near, float far, uint flags, uint mask, out Hit h) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, flags, mask, o, near, d, far);
	while (rayQueryProceedEXT(q)) {
		if (rayQueryGetIntersectionTypeEXT(q, false) == gl_RayQueryCandidateIntersectionTriangleEXT) {
			uint w = uint(rayQueryGetIntersectionInstanceCustomIndexEXT(q, false) + rayQueryGetIntersectionGeometryIndexEXT(q, false));
			if (leaf_solid(w, rayQueryGetIntersectionPrimitiveIndexEXT(q, false), rayQueryGetIntersectionBarycentricsEXT(q, false))) rayQueryConfirmIntersectionEXT(q);
		}
	}
	if (rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT) return false;
	h.t = rayQueryGetIntersectionTEXT(q, true);
	h.which = uint(rayQueryGetIntersectionInstanceCustomIndexEXT(q, true) + rayQueryGetIntersectionGeometryIndexEXT(q, true));
	h.prim = rayQueryGetIntersectionPrimitiveIndexEXT(q, true);
	h.b = rayQueryGetIntersectionBarycentricsEXT(q, true);
	h.to_world = rayQueryGetIntersectionObjectToWorldEXT(q, true);
	return true;
}

vec3 face_of(Hit h) {
	Part p = part[h.which];
	uvec3 c = corners(p, h.prim);
	Floats v = Floats(p.pos);
	vec3 a = vec3(v.v[c.x * 3u], v.v[c.x * 3u + 1u], v.v[c.x * 3u + 2u]);
	vec3 b = vec3(v.v[c.y * 3u], v.v[c.y * 3u + 1u], v.v[c.y * 3u + 2u]);
	vec3 e = vec3(v.v[c.z * 3u], v.v[c.z * 3u + 1u], v.v[c.z * 3u + 2u]);
	return toward(mat3(h.to_world) * cross(e - a, b - a));
}

float cloud(vec3 p) {
	vec2 uv = (p.xz - f.clouds.xy) * f.clouds.z;
	if (max(abs(uv.x), abs(uv.y)) > 0.5) return 1.0;
	return mix(1.0, textureLod(cloud_tex, uv + 0.5, 0.0).r, f.clouds.w);
}

// The light leaving a place a ray has met.
vec3 shade(vec3 o, vec3 d, Hit h) {
	Part p = part[h.which];
	uvec3 c = corners(p, h.prim);
	vec4 col = vec4(1.0);
	if (p.col != uvec2(0u)) {
		Floats k = Floats(p.col);
		vec3 w = vec3(1.0 - h.b.x - h.b.y, h.b);
		for (int i = 0; i < 4; i++) col[i] = dot(w, vec3(k.v[c.x * 4u + i], k.v[c.y * 4u + i], k.v[c.z * 4u + i]));
	}
	vec3 n = face_of(h);
	if (dot(n, d) > 0.0) n = -n;
	vec3 a = lin(col.rgb) * p.tint.rgb;
	if (p.kind == GROUND) {
		vec3 rock = col.a < 0.25 ? vec3(0.42, 0.52, 0.72) : col.a > 0.88 ? vec3(0.50, 0.24, 0.12) : col.a > 0.62 ? vec3(0.19, 0.13, 0.09) : vec3(0.30, 0.27, 0.23);
		a = mix(a, rock, smoothstep(0.20, 0.36, 1.0 - n.y));
	}
	if (p.kind == GLOW) return a * p.tint.a;
	vec3 at = o + d * h.t + n * 0.03;
	float nl = p.kind == LEAF ? 0.55 : dot(n, f.sun.xyz);
	vec3 lit = f.ambient.rgb * (0.65 + 0.35 * n.y);
	if (nl > 0.0) {
		Hit s;
		if (!fire(at, f.sun.xyz, 0.02, 400.0, gl_RayFlagsTerminateOnFirstHitEXT, SOLID, s)) lit += f.sunlight.rgb * smoothstep(-0.05, 0.6, nl) * cloud(at);
	}
	return a * lit;
}

vec2 dice(ivec2 q, uint k) { // spread evenly over the screen, and over time for each pixel
	float n = fract(52.9829189 * fract(dot(vec2(q) + 5.588238 * float(k), vec2(0.06711056, 0.00583715))));
	float m = fract(52.9829189 * fract(dot(vec2(q.yx) + 17.3 + 5.588238 * float(k), vec2(0.06711056, 0.00583715))));
	return fract(vec2(n, m) + f.eye.w * vec2(0.7548777, 0.5698403));
}

void around(vec3 n, out vec3 t, out vec3 b) {
	t = normalize(abs(n.y) < 0.95 ? cross(n, vec3(0, 1, 0)) : cross(n, vec3(1, 0, 0)));
	b = cross(n, t);
}

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (q.x >= int(f.view.z) || q.y >= int(f.view.w)) return;
	ivec2 at = min(q * 2, ivec2(f.view.xy) - 1);
	vec2 uv = (vec2(at) + 0.5) / f.view.xy;
	float depth = texelFetch(depth_tex, at, 0).r;
	bool empty = depth <= 0.0;
	vec3 p = place(uv, max(depth, 1e-6));
	vec3 ray = normalize(p - f.eye.xyz);
	float dist = empty ? 5000.0 : distance(p, f.eye.xyz);
	Hit h;

	// water: found with a ray of its own, since it is drawn after everything solid
	vec4 mirror = vec4(0.0);
	float wt = 1e9;
	vec3 wn = vec3(0.0, 1.0, 0.0);
	if (fire(f.eye.xyz, ray, 0.05, min(dist, 700.0), gl_RayFlagsOpaqueEXT, WATER, h)) {
		wt = h.t;
		wn = face_of(h);
		wn = wn.y < 0.0 ? -wn : wn;
	}
	float ts = ray.y < -0.0005 ? (f.sea.x - f.eye.y) / ray.y : 1e9;
	if (ts > 0.0 && ts < dist && ts < 1500.0 && ts < wt) { wt = ts; wn = vec3(0.0, 1.0, 0.0); }
	vec3 n = toward(mat3(pc.normals) * (texelFetch(normal_tex, at, 0).xyz * 2.0 - 1.0));
	bool pool = wt > 1e8 && !empty && f.low.w > 0.1 && n.y > 0.985 && dist < 60.0; // rain lying on the ground
	if (pool) { wt = dist; wn = vec3(0.0, 1.0, 0.0); }
	if (wt < 1e8 && wn.y > 0.6) {
		vec3 o = f.eye.xyz + ray * wt + wn * 0.03;
		vec3 r = reflect(ray, wn);
		r.y = max(r.y, 0.004);
		if (fire(o, r, 0.05, 900.0, gl_RayFlagsNoneEXT, SOLID, h)) {
			vec3 c = shade(o, r, h);
			mirror = vec4(mix(c, f.low.rgb, 1.0 - exp(-(h.t + wt) / 1500.0)), 1.0);
		}
	}
	imageStore(out_mirror, q, sane(mirror));

	if (empty) {
		imageStore(out_light, q, vec4(0.0, 0.0, 0.0, 1.0));
		imageStore(out_sun, q, vec4(1.0, 0.0, 0.0, 0.0));
		imageStore(out_shape, q, vec4(0.0, 1.0, 0.0, 0.0));
		return;
	}
	vec3 o = p + n * (0.02 + dist * 0.0015) - ray * (0.01 + dist * 0.0005);
	vec3 t, b;

	// the sun is a disc, so shadows are crisp where things touch and soften with distance
	vec2 e = dice(q, 0u);
	around(f.sun.xyz, t, b);
	float r = sqrt(e.x) * f.sun.w;
	vec3 to = normalize(f.sun.xyz + (t * cos(e.y * 6.2831853) + b * sin(e.y * 6.2831853)) * r);
	float lit = 1.0, block = 0.0;
	if (fire(o, to, 0.01, 1600.0, gl_RayFlagsTerminateOnFirstHitEXT, SOLID, h)) { lit = 0.0; block = h.t; }

	// one ray out over the hemisphere: how open is it, and what light comes back
	e = dice(q, 7u);
	around(n, t, b);
	float s = sqrt(e.x);
	vec3 out_ = normalize(t * (s * cos(e.y * 6.2831853)) + b * (s * sin(e.y * 6.2831853)) + n * sqrt(max(1.0 - e.x, 0.0)));
	float open = 1.0;
	vec3 back = vec3(0.0);
	if (dist < 400.0 && fire(o, out_, 0.01, 60.0, gl_RayFlagsNoneEXT, SOLID, h)) {
		open = smoothstep(0.0, 14.0, h.t);
		back = min(shade(o, out_, h), vec3(3.0)) * smoothstep(60.0, 30.0, h.t);
	}
	float fade = smoothstep(400.0, 250.0, dist);
	imageStore(out_light, q, sane(vec4(back * fade, mix(1.0, open, fade))));
	imageStore(out_sun, q, vec4(lit, block, 0.0, 0.0));
	imageStore(out_shape, q, vec4(n, dist));
}
