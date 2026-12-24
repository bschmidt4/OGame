shader_type spatial;
render_mode specular_disabled;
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
instance uniform float blink = 0.0;
instance uniform vec2 gaze = vec2(0.0);

varying vec3 bp;
varying flat float kind;
varying float warmth;
varying float gloss;
varying float power;

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	bp = vec3(UV, UV2.x);
	kind = UV2.y;
	// skin under clothes draws in, so nothing ever pokes through
	if (part == 0 && (int(UV2.y + 0.5) & covered) != 0) VERTEX -= NORMAL * 0.013;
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
	if (part == 0) {
		vec3 skin = tone.rgb;
		float flush = tone_in.r;
		float mott = texture(paint, bp.xy * 1.7 + bp.z).r - 0.5;
		c = skin * (1.0 + mott * 0.10);
		c = mix(c, skin * vec3(1.05, 0.62, 0.52), flush * 0.42);
		warmth = 1.0;
		gloss = 0.10;
		power = 22.0;
		if (bp.y > 1.51 && shaven.x + shaven.y > 0.0) {
			float dots = 0.75 + 0.5 * texture(paint, bp.xy * 24.0 + bp.z * 19.0).r;
			float top = mix(1.652, 1.722 - 0.25 * max(abs(bp.x) - 0.045, 0.0), smoothstep(-0.005, 0.050, bp.z));
			float scalp = smoothstep(-0.006, 0.010, bp.y - top) * smoothstep(0.094, 0.086, abs(bp.x) + max(0.0, 1.66 - bp.y));
			float rise = abs(bp.x) > 0.030 ? mix(1.650, 1.598, smoothstep(0.0, 0.050, bp.z)) : 1.598;
			float jaw = smoothstep(0.005, -0.007, bp.y - rise) * smoothstep(1.522, 1.538, bp.y + max(bp.z, 0.0) * 0.15) * smoothstep(-0.012, 0.004, bp.z);
			jaw *= 1.0 - smoothstep(0.0125, 0.0100, length(vec2(bp.x * 0.52, bp.y - 1.5752))) * step(0.05, bp.z);
			c = mix(c, brows.rgb * 1.1 + skin * 0.12, max(scalp * shaven.x * 0.74, jaw * shaven.y * 0.50) * clamp(dots, 0.0, 1.0));
		}
		if (bp.z > 0.02 && bp.y > 1.54) {
			vec2 f = vec2(abs(bp.x), bp.y);
			float side = sign(bp.x);
			float e = px + 0.0004;
			// lips
			vec2 lp = vec2(bp.x, bp.y - 1.5752);
			float bow = 0.0072 * (1.0 - pow(abs(lp.x) / 0.0225, 2.0)) - 0.0016 * exp(-lp.x * lp.x / 0.00002);
			float low = -0.0082 * (1.0 - pow(abs(lp.x) / 0.0185, 2.0));
			float lip = smoothstep(-e, e, bow - lp.y) * smoothstep(-e, e, lp.y - low) * step(abs(lp.x), 0.0225);
			c = mix(c, skin * vec3(0.92, 0.52, 0.47), lip * 0.75);
			c = mix(c, skin * vec3(0.42, 0.20, 0.17), (1.0 - smoothstep(0.0003, 0.0010 + e, abs(lp.y - 0.0010 * cos(lp.x * 260.0)))) * smoothstep(0.0230, 0.0190, abs(lp.x)) * 0.85);
			vec3 dyed = dye.rgb * (0.75 + 0.5 * texture(paint, bp.xy * 6.0).r);
			float rough = (texture(paint, bp.xy * 11.0).r - 0.5) * 0.0022;
			if (marks == 1) { // freckles
				vec2 g = bp.xy * 210.0;
				vec2 id = floor(g);
				vec2 h2 = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
				float dot_ = 1.0 - smoothstep(0.16, 0.30 + px * 120.0, length(fract(g) - 0.3 - 0.4 * h2) / (0.6 + 0.6 * h2.x));
				float where = exp(-pow((bp.y - 1.612) / 0.016, 2.0)) * smoothstep(0.075, 0.045, f.x);
				c = mix(c, skin * vec3(0.62, 0.42, 0.32), dot_ * step(0.40, h2.y) * where * 0.75);
			} else if (marks == 2) { // an old scar through the brow and down the cheek
				float bend = 0.0375 + 0.0022 * sin(bp.y * 90.0) - (bp.y - 1.64) * 0.12;
				float w = 0.0017 * smoothstep(1.592, 1.606, bp.y) * smoothstep(1.696, 1.684, bp.y);
				float cut = 1.0 - smoothstep(w - e * 0.5, w + e, abs(bp.x - bend) + rough * 0.4);
				c = mix(c, skin * vec3(1.12, 0.82, 0.76), cut * step(0.0001, w) * 0.85);
			} else if (marks == 3) { // two strokes on each cheek
				vec2 s2 = f - vec2(0.056, 1.612);
				s2 = vec2(s2.x + s2.y * 0.35, s2.y - s2.x * 0.35);
				float st = 1.0 - smoothstep(0.0024 - e, 0.0024 + e, abs(abs(s2.y) - 0.0062) + rough);
				c = mix(c, dyed, st * step(abs(s2.x), 0.0175) * 0.92);
			} else if (marks == 4) { // a band from temple to temple
				float st = 1.0 - smoothstep(0.0125 - e, 0.0125 + e, abs(bp.y - 1.6460 + f.x * f.x * 0.9) + rough);
				c = mix(c, dyed, st * 0.90);
			} else if (marks == 5) { // dots over the brows
				float a = f.x - 0.0085;
				float st = 1.0 - smoothstep(0.0026 - e, 0.0026 + e, length(vec2((fract(a / 0.0115) - 0.5) * 0.0115, bp.y - 1.6875 + f.x * f.x * 1.6)) + rough * 0.4);
				c = mix(c, dyed, st * step(0.0, a) * step(a, 0.046) * 0.92);
			} else if (marks == 6) { // lines from the lip to the chin
				float st = 1.0 - smoothstep(0.0019 - e, 0.0019 + e, abs(abs(f.x - 0.0052) - 0.0052) + rough);
				c = mix(c, dyed, st * smoothstep(1.5655, 1.5635, bp.y) * step(1.541, bp.y) * 0.92);
			}
			// brows
			vec2 b = f - vec2(0.0345, 1.6735);
			float t = clamp((b.x + 0.0215) / 0.043, 0.0, 1.0);
			float mid = 0.0036 * sin(t * 2.5) - 0.0020 * t;
			float half_w = mix(0.0046, 0.0010, t * t);
			float hairy = texture(paint, bp.xy * vec2(9.0, 30.0)).r * 0.0016;
			c = mix(c, brows.rgb, (1.0 - smoothstep(half_w - e, half_w + e, abs(b.y - mid) + hairy)) * step(abs(b.x), 0.0225) * 0.92);
			// eyes, drawn on the curve of the eyeball
			vec2 q = f - vec2(0.0340, 1.6465);
			float u = q.x / 0.0182;
			float arch = 1.0 - u * u;
			float top = mix(0.0082 * pow(max(arch, 0.0), 0.60) + 0.0016 * u, -0.0052 * arch + 0.0012 * u, blink);
			float bottom = -0.0064 * pow(max(arch, 0.0), 0.75) + 0.0014 * u;
			float open_ = smoothstep(-e, e, top - q.y) * smoothstep(-e, e, q.y - bottom) * step(abs(u), 1.0);
			vec2 iris = (vec2(bp.x, bp.y) - vec2(0.0332 * side, 1.6473)) - gaze * vec2(0.0045, 0.0025);
			float r = length(iris);
			vec3 white = vec3(0.60, 0.59, 0.57) * (0.55 + 0.45 * smoothstep(0.0, 0.0050, top - q.y));
			vec3 col = accent.rgb * mix(0.55, 1.9, smoothstep(0.0055, -0.0065, iris.y));
			col *= 0.85 + 0.3 * texture(paint, vec2(atan(iris.y, iris.x) * 0.9, r * 30.0)).r;
			col = mix(col, accent.rgb * 0.16, smoothstep(0.0062, 0.0076, r));
			col = mix(vec3(0.012), col, smoothstep(0.0030 - e, 0.0034 + e, r));
			white *= 1.0 - 0.45 * smoothstep(0.0006, 0.0030, px); // far off, eyes read as dark marks
			vec3 eye = mix(white, col, 1.0 - smoothstep(0.0080 - e * 0.4, 0.0080 + e * 1.6, r));
			eye += disc(iris - vec2(0.0026, 0.0032), 0.0017, e) * 1.1 + disc(iris - vec2(-0.0024, -0.0030), 0.0008, e) * 0.5;
			eye *= mix(1.0, 0.42, smoothstep(0.0010, 0.0045, px));
			c = mix(c, eye, open_);
			// lid crease, lashes and the soft line below
			float in_ = smoothstep(1.16, 1.0, abs(u));
			float lash = mix(0.0009, 0.0024, smoothstep(-0.9, 0.9, u));
			c = mix(c, vec3(0.030, 0.020, 0.018), (1.0 - smoothstep(lash - e, lash + e, abs(q.y - top - lash * 0.5))) * in_ * 0.96);
			c = mix(c, skin * 0.45, (1.0 - smoothstep(0.0004, 0.0008 + e, abs(q.y - top - 0.0050))) * in_ * 0.45 * (1.0 - blink));
			c = mix(c, skin * vec3(0.55, 0.36, 0.32), (1.0 - smoothstep(0.0003, 0.0008 + e, abs(q.y - bottom))) * in_ * 0.55);
			warmth = 1.0 - open_;
			gloss *= 1.0 - open_;
			ao = mix(ao, 1.0, open_ * 0.7);
		}
	} else if (part == 1) {
		float strand = texture(paint, vec2(atan(bp.x, bp.z + 0.02) * 2.6, bp.y * 1.1)).r;
		float fine = texture(paint, vec2(atan(bp.x, bp.z + 0.02) * 9.0, bp.y * 2.0)).r;
		c = tone.rgb * (0.62 + 0.55 * strand + 0.30 * fine) * mix(0.72, 1.12, smoothstep(1.52, 1.76, bp.y));
		gloss = mix(0.16, 0.035, smoothstep(0.0018, 0.0060, px));
	} else {
		c = lin(tone_in.rgb) * (kind > 2.5 && kind < 3.5 ? vec3(1.0) : tone.rgb);
		float near = 1.0 - smoothstep(0.0012, 0.0045, px);
		float worn = texture(paint, bp.xy * 1.3 + bp.zy * 0.7).r;
		if (kind < 1.5) { // linen: a visible weave and soft stains
			vec2 w = vec2(atan(bp.x, bp.z) * 0.16, bp.y) * 1500.0;
			float weave = sin(w.x) * sin(w.y);
			c *= (0.80 + 0.40 * worn) * (1.0 + weave * 0.13 * (1.0 - smoothstep(0.0005, 0.0013, px)));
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
	if (!FRONT_FACING) c *= 0.5;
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
	DIFFUSE_LIGHT += (glow + rim) * sunny * LIGHT_COLOR / PI;
	vec3 h = facing_of(LIGHT + VIEW);
	float s;
	if (part == 1) { // hair shines in a band across the strands
		vec3 up = facing_of((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 strand = facing_of(up - NORMAL * dot(up, NORMAL) * 0.98);
		float th = dot(strand, h);
		s = pow(clamp(1.0 - th * th, 0.0001, 1.0), 70.0) * smoothstep(0.0, 0.5, nl);
	} else {
		s = pow(max(dot(NORMAL, h), 0.0), power);
	}
	SPECULAR_LIGHT += s * gloss * sunny * LIGHT_COLOR * mix(vec3(1.0), ALBEDO * 3.0, 0.5) * 0.5;
}
