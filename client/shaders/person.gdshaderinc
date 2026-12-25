// People: skin, eyes, hair and whatever they wear. Two soft bands of light, warm where light
// leaves skin, a rim only on the lit side, and materials told apart by how they answer the sun.
// UV and UV2.x hold the place in the bind pose, so everything painted here sticks to the body.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform int part = 0; // 0 skin, 1 hair, 2 clothes
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
instance uniform vec4 tone : source_color = vec4(0.8, 0.6, 0.45, 1.0);
instance uniform vec4 accent : source_color = vec4(0.2, 0.5, 0.7, 1.0); // iris on skin
instance uniform vec4 brows : source_color = vec4(0.2, 0.12, 0.08, 1.0);
instance uniform int covered = 0; // garments worn, one bit each
instance uniform vec4 dye : source_color = vec4(0.2, 0.45, 0.6, 1.0); // face paint
instance uniform int marks = 0;       // as in Look.MARK_NAMES
instance uniform vec2 shaven = vec2(0.0); // stubble on the scalp, on the jaw
instance uniform vec2 gaze = vec2(0.0);

// painted for this body by tools/art: the lie of the skin down to its creases (and how open it is), and
// lips, brow hairs, where hair grows on the head and on the jaw
uniform sampler2D skin_n : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D skin_s : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform vec3 eye_at = vec3(0.0341, 1.6465, 0.1090);
varying vec2 map;
varying vec3 bp;
varying flat float kind;
varying float warmth;
varying float gloss;
varying float power;
varying vec3 along;

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	bp = vec3(UV, UV2.x);
	kind = UV2.y;
	map = CUSTOM0.xy;
	// skin under clothes draws in, so nothing ever pokes through
	if (part == 0 && UV2.y > 0.5 && (int(UV2.y + 0.5) & covered) != 0) VERTEX -= NORMAL * 0.013;
	if (part == 2 && covered != 0) VERTEX -= NORMAL * 0.020 * smoothstep(0.10, 0.13, bp.y); // boots inside greaves
}

float disc(vec2 p, float r, float soft) { return 1.0 - smoothstep(r - soft, r + soft, length(p)); }

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	float ao = tone_in.a;
	vec3 c;
	warmth = 0.0;
	gloss = 0.0;
	power = 30.0;
	float px = length(fwidth(bp)) * 0.7;
	if (part == 0 && kind < -1.5) { // a lash
		c = mix(brows.rgb * 0.35, vec3(0.012), 0.6);
		ao = 1.0;
	} else if (part == 0 && kind < -0.5) { // an eye: a wet ball with a clear bulge over the iris
		float side = sign(bp.x);
		vec2 q = bp.xy - vec2(eye_at.x * side, eye_at.y);
		vec2 iris = q - gaze * vec2(0.0045, 0.0025);
		vec3 v = facing_of((vec4(VIEW, 0.0) * VIEW_MATRIX).xyz);
		float r = length(iris);
		float e = px + 0.00012;
		float sweep = atan(iris.y, iris.x);
		float open_ = smoothstep(0.0058, 0.0012, q.y) * smoothstep(-0.0080, -0.0040, q.y); // the lids shade it
		float corner = smoothstep(0.0060, 0.0118, abs(q.x));
		vec3 white = mix(vec3(0.66, 0.64, 0.61), vec3(0.62, 0.40, 0.35), corner * 0.65);
		float vein = texture(paint, vec2(sweep * 1.6, r * 22.0)).r;
		white = mix(white, white * vec3(1.0, 0.66, 0.60), smoothstep(0.60, 0.78, vein) * smoothstep(0.0062, 0.0100, r) * 0.55);
		float fibre = texture(paint, vec2(sweep * 2.6, r * 46.0)).r * 0.6 + texture(paint, vec2(sweep * 6.0, r * 18.0 + 0.4)).r * 0.4;
		vec3 col = mix(vec3(dot(accent.rgb, vec3(0.33))), accent.rgb, 0.72) * mix(0.30, 1.15, fibre) * mix(0.55, 1.20, smoothstep(0.0050, -0.0050, iris.y)); // light gathers low in it
		col = mix(col * vec3(1.35, 1.12, 0.80), col, smoothstep(0.0024, 0.0040, r)); // warmer round the pupil
		col *= mix(1.0, 0.22, smoothstep(0.0044, 0.0059, r));
		col = mix(vec3(0.006), col, smoothstep(0.0021 - e * 0.5, 0.0023 + e, r));
		c = mix(col, white, smoothstep(0.0057 - e, 0.0062 + e, r));
		c *= mix(0.36, 1.0, open_);
		c *= mix(1.0, 0.55, smoothstep(0.0010, 0.0045, px));
		ao = 1.0;
		gloss = 2.6 * open_;
		power = 420.0;
	} else if (part == 0) {
		vec3 skin = tone.rgb;
		vec3 fine = texture(skin_n, map).rgb;
		vec4 grow = texture(skin_s, map);
		vec2 lie = fine.rg * 2.0 - 1.0;
		float near = 1.0 - smoothstep(0.0003, 0.0011, px);
		lie *= 0.5; if (false) lie += (texture(pores, map * 26.0).rg * 2.0 - 1.0) * near * mix(0.42, 0.75, grow.r);
		NORMAL = facing_of(TANGENT * lie.x + BINORMAL * lie.y + NORMAL * sqrt(max(1.0 - dot(lie, lie), 0.05)));
		ao = min(ao, mix(1.0, fine.b, 0.85));
		float flush = tone_in.r;
		float mott = texture(paint, bp.xy * 1.7 + bp.z).r - 0.5;
		float blotch = texture(paint, bp.xy * 7.0 + bp.z * 5.0).r - 0.5;
		c = skin * (1.0 + mott * 0.10 + blotch * 0.10);
		c = mix(c, skin * vec3(1.05, 0.62, 0.52), clamp(flush * 0.42 + blotch * 0.10, 0.0, 1.0));
		c *= mix(0.10, 1.0, smoothstep(0.08, 0.34, fine.b)); // dark up the nose
		warmth = smoothstep(0.08, 0.34, fine.b);
		gloss = 0.10 + 0.10 * flush;
		power = 22.0;
		c = mix(c, skin * vec3(0.86, 0.50, 0.46), grow.r * 0.80);
		gloss += grow.r * 0.16;
		if (shaven.x + shaven.y > 0.0) {
			vec2 cell = map * 620.0; // each cut hair a dot, until they are too small to tell apart
			vec2 id = floor(cell);
			vec2 at = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
			float dots = 1.0 - smoothstep(0.20, 0.42, length(fract(cell) - 0.3 - 0.4 * at));
			float hair = max(grow.b * shaven.x, grow.a * shaven.y * 0.66);
			c = mix(c, brows.rgb * 1.1 + skin * 0.12, hair * mix(0.62, 0.42 + 0.5 * dots, near));
		}
		if (bp.z > 0.045 && bp.y > 1.52) {
			vec2 f = vec2(abs(bp.x), bp.y);
			float e = px + 0.0004;
			vec3 dyed = dye.rgb * (0.75 + 0.5 * texture(paint, bp.xy * 6.0).r);
			float rough = (texture(paint, bp.xy * 11.0).r - 0.5) * 0.0022;
			if (marks == 1) { // freckles
				vec2 g = bp.xy * 210.0;
				vec2 id = floor(g);
				vec2 h2 = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
				float dot_ = 1.0 - smoothstep(0.16, 0.30 + px * 120.0, length(fract(g) - 0.3 - 0.4 * h2) / (0.6 + 0.6 * h2.x));
				float where = exp(-pow((bp.y - 1.616) / 0.017, 2.0)) * smoothstep(0.075, 0.045, f.x);
				c = mix(c, skin * vec3(0.62, 0.42, 0.32), dot_ * step(0.40, h2.y) * where * 0.75);
			} else if (marks == 2) { // an old scar through the brow and down the cheek
				float bend = 0.0395 + 0.0022 * sin(bp.y * 90.0) - (bp.y - 1.64) * 0.12;
				float w = 0.0015 * smoothstep(1.592, 1.606, bp.y) * smoothstep(1.696, 1.684, bp.y);
				float cut = 1.0 - smoothstep(w - e * 0.5, w + e, abs(bp.x - bend) + rough * 0.4);
				c = mix(c, skin * vec3(1.12, 0.82, 0.76), cut * step(0.0001, w) * 0.85);
			} else if (marks == 3) { // two strokes on each cheek
				vec2 s2 = f - vec2(0.054, 1.606);
				s2 = vec2(s2.x + s2.y * 0.35, s2.y - s2.x * 0.35);
				float st = 1.0 - smoothstep(0.0024 - e, 0.0024 + e, abs(abs(s2.y) - 0.0062) + rough);
				c = mix(c, dyed, st * step(abs(s2.x), 0.0175) * 0.92);
			} else if (marks == 4) { // a band from temple to temple
				float st = 1.0 - smoothstep(0.0125 - e, 0.0125 + e, abs(bp.y - 1.6460 + f.x * f.x * 0.9) + rough);
				c = mix(c, dyed, st * 0.90);
			} else if (marks == 5) { // dots over the brows
				float a = f.x - 0.0085;
				float st = 1.0 - smoothstep(0.0026 - e, 0.0026 + e, length(vec2((fract(a / 0.0115) - 0.5) * 0.0115, bp.y - 1.6890 + f.x * f.x * 1.6)) + rough * 0.4);
				c = mix(c, dyed, st * step(0.0, a) * step(a, 0.046) * 0.92);
			} else if (marks == 6) { // lines from the lip to the chin
				float st = 1.0 - smoothstep(0.0019 - e, 0.0019 + e, abs(abs(f.x - 0.0052) - 0.0052) + rough);
				c = mix(c, dyed, st * smoothstep(1.5605, 1.5585, bp.y) * step(1.532, bp.y) * 0.92);
			}
		}
		c = mix(c, brows.rgb, grow.g * 0.90);
		gloss *= 1.0 - grow.g;
	} else if (part == 1) {
		float strand = texture(paint, vec2(map.x * 5.0, map.y * 0.10)).r; // hairs run along the lock
		float fine = texture(paint, vec2(map.x * 17.0, map.y * 0.16)).r;
		// too far to tell one hair from the next, a head of them is one soft, round thing and not a scatter of specks
		float mass = smoothstep(0.0009, 0.0034, px);
		c = tone.rgb * mix(tone_in.r * (0.70 + 0.42 * strand + 0.30 * fine), 0.80 + 0.14 * tone_in.r, mass * 0.85);
		if (!FRONT_FACING) NORMAL = -NORMAL; // a lock is a round thing drawn flat: both faces look outwards
		NORMAL = facing_of(NORMAL + BINORMAL * (fine - 0.5) * 0.9 * (1.0 - smoothstep(0.0004, 0.0014, px)));
		NORMAL = facing_of(mix(NORMAL, VIEW * 0.55 + (VIEW_MATRIX * vec4(0.0, 0.8, 0.0, 0.0)).xyz, mass * 0.75));
		ao = mix(ao, 0.85, mass);
		along = TANGENT;
		gloss = mix(0.10, 0.012, smoothstep(0.0012, 0.0036, px));
	} else {
		if (map.x >= 0.0) {
			vec3 fine = texture(skin_n, map).rgb;
			vec2 lie = fine.rg * 2.0 - 1.0;
			NORMAL = facing_of(TANGENT * lie.x + BINORMAL * lie.y + NORMAL * sqrt(max(1.0 - dot(lie, lie), 0.05)));
			ao = min(ao, fine.b);
		}
		c = lin(tone_in.rgb) * (kind > 2.5 && kind < 3.5 ? vec3(1.0) : tone.rgb);
		float near = 1.0 - smoothstep(0.0012, 0.0045, px);
		float worn = texture(paint, bp.xy * 1.3 + bp.zy * 0.7).r;
		if (kind < 1.5) { // linen: a visible weave and soft stains
			vec2 w = vec2(atan(bp.x, bp.z) * 0.16, bp.y) * 1500.0;
			float weave = sin(w.x) * sin(w.y);
			c *= (0.80 + 0.40 * worn) * (1.0 + weave * 0.13 * (1.0 - smoothstep(0.0003, 0.0008, px)));
		} else if (kind < 2.5) { // leather: mottled, rubbed pale where it stands proud
			float grain = texture(paint, bp.xy * 9.0 + bp.z * 5.0).r;
			c *= 0.62 + 0.62 * worn + (grain - 0.5) * 0.45 * near;
			c = mix(c, c * 1.45, smoothstep(0.80, 1.0, ao) * smoothstep(0.50, 0.66, worn) * 0.6);
			gloss = 0.28;
			power = 26.0;
		} else if (kind < 3.5) { // fur
			float tuft = texture(paint, vec2(atan(bp.x, bp.z) * 5.0, bp.y * 9.0 + bp.x * 4.0)).r;
			c *= 0.70 + 0.55 * tuft;
		} else if (kind < 4.5) { // iron: hammered, tarnished in the hollows
			float dint = texture(paint, bp.xy * 6.0 + bp.z * 4.0).r;
			c *= 0.72 + 0.35 * worn;
			c = mix(c * vec3(0.62, 0.50, 0.40), c, smoothstep(0.35, 0.75, ao + (dint - 0.5) * 0.7));
			NORMAL = facing_of(NORMAL + (dint - 0.5) * 0.28 * near * vec3(1.0, 0.7, 0.0));
			gloss = 1.5;
			power = 46.0;
		} else {
			c *= 0.75 + 0.35 * sin((bp.y + bp.x) * 1400.0) * (1.0 - smoothstep(0.0005, 0.0013, px));
		}
	}
	if (!FRONT_FACING && part != 1) c *= 0.5;
	ALBEDO = c * mix(vec3(0.55, 0.44, 0.43), vec3(1.0), ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 1.0;
	if (kind > 3.5 && kind < 4.5 && part == 2) { // iron mirrors a little sky
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		EMISSION = c * mix(vec3(0.05, 0.05, 0.03), vec3(0.24, 0.29, 0.34), smoothstep(-0.2, 0.7, r.y)) * 0.45 * ao;
	}
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.02, 0.22, nl) * 0.74 + smoothstep(0.42, 0.68, nl) * 0.26;
	vec3 glow = vec3(lit);
	// light scatters red through skin just past the edge of shadow
	glow += warmth * vec3(0.15, 0.045, 0.025) * smoothstep(-0.16, 0.04, nl) * (1.0 - smoothstep(0.04, 0.22, nl));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2) * smoothstep(-0.05, 0.35, nl) * 0.55;
	DIFFUSE_LIGHT += cel(nl, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, 0.6) + (glow - vec3(lit)) * sunny * LIGHT_COLOR / PI;
	vec3 h = facing_of(LIGHT + VIEW);
	float s;
	if (part == 1) { // hair shines in a band across the strands
		vec3 strand = facing_of(along);
		float th = dot(strand, h);
		s = pow(clamp(1.0 - th * th, 0.0001, 1.0), 70.0) * smoothstep(0.0, 0.5, nl);
	} else {
		s = pow(max(dot(NORMAL, h), 0.0), power);
	}
	SPECULAR_LIGHT += s * gloss * 0.35 * sunny * LIGHT_COLOR * mix(vec3(1.0), ALBEDO * 3.0, 0.5) * 0.5;
}
