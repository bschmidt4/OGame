// Everything built: timber, stone, plaster, thatch, slate, iron, cloth. Sixteen painted sheets with height, slope and
// roughness (tools/art/surfaces.py), and on top what weather and use do to them: pale worn edges, dirt in the joints
// and at the foot, streaks of rain, moss, rust in the seams, plaster fallen off the stones. client/mason.gd makes
// meshes for it and says what each vertex carries. Lit as toon.gdshader is, with a restrained glint for iron and wet.

#include "res://client/shaders/sunlight.gdshaderinc"
uniform sampler2DArray color_sheets : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray detail_sheets : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paint : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float moss = 0.35;     // how much grows, where it can
uniform float weather = 0.6;   // rain streaks and lichen
uniform float bare = 0.35;     // how much plaster has fallen off
uniform float rusty = 0.4;     // how far rust has got
uniform float depth = 1.0;     // how strong the relief is
uniform float rim = 0.2;
uniform float glow = 0.0;
uniform int layer = -1;        // for meshes with positions, normals and plain colours only: which sheet covers them,
uniform float scale = 1.0;     // how many metres one tile is,
uniform vec2 course = vec2(0.0); // the size of cut blocks to lay it in; 0: one unbroken face
uniform bool on_end = false;   // the grain runs up and down
uniform bool local_space = true; // and whether it goes with the mesh or stays put in the world
#ifdef GROUNDED
instance uniform float ground = -100.0; // height of the earth here, in the mesh's own space
#endif

varying float sun_gets_in;
varying float gloss;
varying flat float sheet;
varying float open;
varying vec4 edge;   // metres from the middle of this face, and half its size
varying vec3 wpos;
varying vec3 own;    // the mesh's own space
varying vec3 facing; // never made whole again: it is short where a worn corner turns
varying vec3 along;

const int END = 2, RUBBLE = 5, PLASTER = 6, THATCH = 7, IRON = 10, RUST = 11, LEADED = 15;
// how much of each: pale edges, sheen, relief, moss
const vec4 KIND[16] = {
	vec4(0.36, 0.00, 1.0, 0.7), vec4(0.50, 0.00, 0.9, 0.6), vec4(0.20, 0.00, 1.0, 0.4), vec4(0.60, 0.00, 1.0, 1.0),
	vec4(0.50, 0.00, 1.0, 1.0), vec4(0.00, 0.00, 1.0, 1.0), vec4(0.10, 0.00, 0.9, 0.5), vec4(0.00, 0.00, 1.0, 0.9),
	vec4(0.45, 0.10, 0.8, 0.9), vec4(0.00, 0.10, 1.0, 0.9), vec4(1.00, 0.45, 0.8, 0.0), vec4(0.20, 0.05, 1.0, 0.1),
	vec4(0.35, 0.00, 1.0, 1.0), vec4(0.05, 0.00, 0.8, 0.0), vec4(0.30, 0.08, 0.8, 0.0), vec4(0.00, 0.90, 0.6, 0.0) };

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	own = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	along = TANGENT;
	sheet = UV2.x;
	open = UV2.y;
	edge = CUSTOM0;
}

void fragment() {
	vec4 tone = kept(COLOR);
	vec3 n = facing_of(facing);
	vec3 x = along;
	vec2 uv = UV;
	float out_there = clamp(open, 0.0, 1.0);
	float chamfer = 1.0 - smoothstep(0.80, 0.95, length(facing));
	float rim_near = 1.0 - smoothstep(0.0, 1.0, min(edge.z - abs(edge.x), edge.w - abs(edge.y)) / 0.05);
	int s = int(clamp(sheet, 0.0, 15.0) + 0.5);
	vec3 up = facing_of((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec2 gx = dFdx(uv), gy = dFdy(uv);
	float lay_joint = 0.0, lay_tone = 1.0;
	vec2 lay_slope = vec2(0.0);
	if (layer >= 0) { // work out by itself how to lie on this face: square to the nearest of sixteen ways round and eight up
		vec3 p = local_space ? own : wpos;
		vec3 m = local_space ? n : up;
		const float WAY = 0.392699;
		float tilt = round(asin(clamp(m.y, -1.0, 1.0)) / WAY + 0.07) * WAY; // the odd bit keeps flat faces off the seams
		float turn = abs(tilt) > 1.5 ? 0.0 : round(atan(m.x, m.z + 1e-6) / WAY + 0.07) * WAY;
		x = vec3(cos(turn), 0.0, -sin(turn));
		mat3 lie = mat3(x, vec3(sin(turn) * sin(tilt), -cos(tilt), cos(turn) * sin(tilt)), vec3(0.0));
		uv = (p * lie).xy / scale;
		gx = (dFdx(p) * lie).xy / scale;
		gy = (dFdy(p) * lie).xy / scale;
		if (on_end) {
			x = vec3(sin(turn) * sin(tilt), -cos(tilt), cos(turn) * sin(tilt));
			uv = vec2(uv.y, -uv.x); gx = vec2(gx.y, -gx.x); gy = vec2(gy.y, -gy.x);
		}
		if (course.x > 0.0) { // each block is cut from another part of the sheet, with a mortar joint worn back round it
			vec2 b = uv * scale / course;
			float row = floor(b.y);
			float shift = fract(sin(row * 12.9898) * 43758.5453);
			b.x = b.x * mix(0.8, 1.25, fract(shift * 7.0)) + shift;
			vec2 id = vec2(floor(b.x), row);
			vec2 off = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
			vec2 in_ = (fract(b) - 0.5) * course;
			vec2 rim_ = course * 0.5 - abs(in_) - 0.012 * (texture(paint, uv * scale * 0.9).r - 0.2) * 2.0;
			vec2 far_ = fwidth(uv * scale);
			float show = 1.0 - smoothstep(0.10, 0.45, max(far_.x, far_.y));
			float gap = 1.0 - smoothstep(0.006, 0.020 + max(far_.x, far_.y), min(rim_.x, rim_.y));
			lay_joint = gap * show;
			lay_tone = mix(1.0, 0.80 + 0.36 * off.x, show);
			lay_slope = sign(in_) * vec2(1.0, -1.0) * (1.0 - smoothstep(0.015, 0.060, rim_)) * 0.75 * show; // v runs down, y up
			uv += off;
		}
		if (!local_space) x = (inverse(MODEL_MATRIX) * vec4(x, 0.0)).xyz;
		s = layer;
		out_there = 1.0;
		chamfer = 0.0;
		rim_near = 0.0;
		tone = vec4(tone.rgb * 0.5, 1.0);
	}
	gx *= 7.0; gy *= 7.0; // painterly: read the sheets as if from seven times as far
	vec4 kind = KIND[s];
	vec4 c4 = textureGrad(color_sheets, vec3(uv, float(s)), gx, gy);
	vec3 d = textureGrad(detail_sheets, vec3(uv, float(s)), gx, gy).rgb;
	vec3 c = mix(c4.rgb, textureLod(color_sheets, vec3(uv, float(s)), 12.0).rgb, 0.72); // the sheet's own colour, with a little of its marks
	float high = c4.a;
	vec2 slope = d.rg * 2.0 - 1.0 + lay_slope;
	c *= lay_tone * mix(1.0, 0.60, lay_joint);
	high = mix(high, 0.28, lay_joint);

	// what differs from place to place, wider than any texture. 8 and 32 m divide the 1024 m origin shift
	vec2 q = abs(up.y) > 0.7 ? wpos.xz : vec2(abs(up.x) > abs(up.z) * 1.07 ? wpos.z : wpos.x, wpos.y);
	float broad = texture(paint, q * 0.125).r;
	float fine = texture(paint, q * 0.5 + 0.37).r;

	if (s == PLASTER && bare > 0.0) { // fallen off here and there, the stones behind showing
		float gone = broad * 0.62 + fine * 0.38 + (high - 0.5) * 0.05 + (1.0 - tone.a) * 0.12;
		float at = 1.0 - bare * mix(0.62, 1.0, out_there) * 0.95;
		float off = smoothstep(at - 0.008, at + 0.008, gone);
		float lip = smoothstep(at - 0.035, at, gone) * (1.0 - off);
		float under = off * (1.0 - smoothstep(at + 0.008, at + 0.05, gone));
		vec2 uv2 = q * vec2(1.0, -1.0) / 1.7;
		vec4 rock = texture(color_sheets, vec3(uv2, float(RUBBLE)));
		vec3 rock_d = texture(detail_sheets, vec3(uv2, float(RUBBLE))).rgb;
		c = mix(c * (1.0 + lip * 0.10), rock.rgb * (0.92 - under * 0.45), off);
		slope = mix(slope, rock_d.rg * 2.0 - 1.0, off);
		high = mix(high, rock.a, off);
		d.b = mix(d.b, rock_d.b, off);
	}
	if (s == IRON) { // rust starts in the seams and runs down from them
		float runs = texture(paint, vec2(q.x * 0.5, q.y * 0.0625)).r;
		float rot = broad * 0.45 + runs * 0.35 + fine * 0.25 + rim_near * 0.16 + (1.0 - tone.a) * 0.3 - high * 0.06;
		float r = smoothstep(0.86 - rusty * 0.6, 1.02 - rusty * 0.6, rot);
		vec4 rust = textureGrad(color_sheets, vec3(uv, float(RUST)), gx, gy);
		vec3 rust_d = textureGrad(detail_sheets, vec3(uv, float(RUST)), gx, gy).rgb;
		c = mix(c, rust.rgb * mix(0.75, 1.0, r), r * 0.85);
		slope = mix(slope, rust_d.rg * 2.0 - 1.0, r);
		d.b = mix(d.b, 0.9, r);
		kind.y *= 1.0 - r;
		chamfer *= 1.0 - r * 0.6;
	}
	c *= lin(tone.rgb) / 0.2140; // half grey leaves it as painted
	c *= tint.rgb * (1.0 + (broad - 0.5) * 0.16);
	c = mix(c, c * vec3(1.07, 1.0, 0.88), smoothstep(0.35, 0.65, fine) * 0.5); // warmer here, cooler there

	c = mix(mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), 0.28) * vec3(1.05, 1.00, 0.90), c, smoothstep(0.0, 0.6, out_there)); // the light under a roof has been on timber and plaster first

	// use and age
	float worn = max(chamfer, rim_near * 0.45 * smoothstep(0.45, 0.75, high + fine * 0.3)) * smoothstep(0.18, 0.55, fine + high * 0.35);
	c = mix(c, c * 1.32 + vec3(0.030, 0.027, 0.022), worn * kind.x);
	c *= 1.0 - rim_near * (1.0 - chamfer) * (1.0 - high) * 0.45;
	c *= mix(vec3(0.50, 0.46, 0.38), vec3(1.0), tone.a);
	float sheer = 1.0 - abs(up.y);
	if (weather > 0.0) {
		float streak = texture(paint, vec2(q.x * 0.15625, q.y * 0.015625)).r * 0.6 + texture(paint, vec2(q.x * 0.5, q.y * 0.03125)).r * 0.4;
		c *= mix(1.0, mix(0.68, 1.08, smoothstep(0.32, 0.62, streak)), 0.35 * weather * sheer * out_there * (1.0 - kind.y));
	}
	float damp = 1.0 - tone.a;
#ifdef GROUNDED
	float above = own.y - ground + (broad - 0.5) * 0.9;
	float soil = 1.0 - smoothstep(-0.1, 0.55, above);
	damp = max(damp, 1.0 - smoothstep(0.0, 1.3, above));
	c = mix(c, c * vec3(0.46, 0.40, 0.30), soil);
#endif
	float grown = broad * 0.52 + fine * 0.40 + max(up.y, 0.0) * 0.10 + damp * 0.20 + (1.0 - high) * 0.16 + rim_near * 0.07;
	grown = smoothstep(1.02 - moss * 0.6, 1.30 - moss * 0.6, grown) * kind.w * out_there * step(0.001, moss);
	c = mix(c, mix(vec3(0.075, 0.105, 0.026), vec3(0.165, 0.185, 0.050), fine * 0.6 + high * 0.5), grown * 0.9);

	float wet = wetness * out_there * mix(0.55, 1.0, smoothstep(-0.2, 0.6, up.y));
	c *= mix(1.0, 0.62, wet * (1.0 - kind.y));
	gloss = max(kind.y * (1.0 - d.b * 0.6), wet * 0.45) * (1.0 - grown * 0.8);

	slope *= 0.30 * kind.z * depth * (1.0 - grown * 0.5);
	x = facing_of(x - n * dot(n, x));
	vec3 y = cross(n, x);
	vec3 bent = n * sqrt(max(1.0 - dot(slope, slope), 0.05)) + x * slope.x + y * slope.y;
	NORMAL = facing_of((VIEW_MATRIX * vec4(facing_of(MODEL_NORMAL_MATRIX * facing_of(bent)), 0.0)).xyz);

	sun_gets_in = through_clouds(wpos);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	EMISSION = ALBEDO * glow;
	ROUGHNESS = mix(1.0, 0.42, clamp(gloss * 1.4, 0.0, 1.0));
	SPECULAR = gloss * 0.7;
	AO = mix(0.75, 1.0, smoothstep(0.0, 0.55, high)) * mix(0.7, 1.0, tone.a);
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.05, 0.12, nl) * 0.72 + smoothstep(0.42, 0.62, nl) * 0.28;
	float edge_lit = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5) * smoothstep(0.0, 0.3, nl) * rim;
	DIFFUSE_LIGHT += cel(nl, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, rim);
	float glint = pow(clamp(dot(NORMAL, facing_of(LIGHT + VIEW)), 0.0, 1.0), 38.0) * smoothstep(0.0, 0.2, nl);
	SPECULAR_LIGHT += smoothstep(0.15, 0.85, glint) * gloss * 0.55 * sunny * LIGHT_COLOR / PI;
}
