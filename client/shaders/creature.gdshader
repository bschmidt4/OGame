shader_type spatial;
render_mode specular_disabled;
// Creatures: fur, hide, horn, cloth, stone and light, told apart by UV2.y. Colour is baked into the
// vertices; UV and UV2.x hold the sculpted position, so patterns stay put as the body moves.

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;
instance uniform float flash = 0.0;  // struck just now
instance uniform float fury = 0.0;   // about to strike
instance uniform float fade = 0.0;   // falling apart after death
instance uniform vec4 war = vec4(0.0); // paint: shoulder height, shoulder width, size, chin height
instance uniform vec3 tint = vec3(1.0);
instance uniform float heat = 0.0;   // a great foe in its second phase: what burns inside shows through

varying vec3 bp;
varying flat float kind;
varying float gloss;
varying float power;

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	bp = vec3(UV, UV2.x);
	kind = UV2.y;
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	float ao = tone_in.a;
	vec3 c = lin(tone_in.rgb);
	gloss = 0.0;
	power = 26.0;
	float px = length(fwidth(bp)) * 0.7;
	float near = 1.0 - smoothstep(0.0012, 0.0050, px);
	float worn = texture(paint, bp.xy * 1.1 + bp.zy * 0.8).r;
	if (kind < 1.5) { // fur: strands swept back and down, broken into tufts
		float a = texture(paint, vec2(bp.z * 1.6 + bp.y * 0.9, bp.y * 5.0 + bp.x * 4.0)).r;
		float b = texture(paint, vec2(bp.z * 5.0 + bp.y * 2.0, bp.y * 19.0 + bp.x * 15.0)).r;
		c *= tint * (0.74 + 0.30 * a + (b - 0.5) * 0.75 * near + 0.10);
		if (kind > 1.1) { // white flecks in rows along the back
			float row = (bp.y - 0.93) / 0.072 + (worn - 0.5) * 0.5;
			vec2 cell = vec2(fract((bp.z + floor(row) * 0.047 + (worn - 0.5) * 0.04) / 0.094) - 0.5, fract(row) - 0.5) * vec2(0.094, 0.072);
			float spot = 1.0 - smoothstep(0.0125, 0.0175, length(cell * vec2(0.85, 1.0)) + (b - 0.5) * 0.006);
			spot *= step(0.0, row) * step(row, 4.0) * smoothstep(0.33, 0.24, bp.z) * smoothstep(-0.57, -0.53, bp.z);
			c = mix(c, vec3(0.78, 0.66, 0.48), spot * 0.85);
		}
		c = mix(c, c * 1.35, smoothstep(0.75, 1.0, ao) * smoothstep(0.52, 0.66, a) * 0.5);
	} else if (kind < 2.5) { // hide
		float pores = texture(paint, bp.xy * 7.0 + bp.z * 5.0).r;
		c *= tint * (0.70 + 0.50 * worn + (pores - 0.5) * 0.45 * near);
		vec3 q = vec3(abs(bp.x), bp.y, bp.z) / max(war.z, 0.1);
		float edge = (worn - 0.5) * 0.022 + (pores - 0.5) * 0.014;
		float down = war.x / max(war.z, 0.1) - q.y;
		float band = 1.0 - smoothstep(0.0085, 0.0115, abs(fract((down + edge) / 0.052) - 0.5) * 0.052);
		band *= step(war.y / max(war.z, 0.1) + 0.005, q.x) * step(0.045, down) * step(down, 0.20);
		float face = q.y - war.w / max(war.z, 0.1);
		float tear = (1.0 - smoothstep(0.009, 0.013, abs(q.x - 0.098 + edge))) * step(0.05, face + edge) * step(face, 0.145) * step(0.09, q.z);
		c = mix(c, vec3(0.74, 0.66, 0.50) * (0.7 + 0.5 * worn), max(band, tear) * step(0.5, war.z) * smoothstep(0.28, 0.40, pores + 0.12) * 0.92);
		gloss = 0.05;
	} else if (kind < 3.5) { // horn: grown in rings
		float ring = sin((bp.y * 1.3 + bp.x * 0.4 + bp.z * 0.5) * 420.0);
		c *= 0.86 + 0.20 * worn + ring * 0.07 * near;
		gloss = 0.40;
		power = 34.0;
	} else if (kind < 4.5) { // eye
		float r = length(UV);
		vec3 iris = c * mix(0.6, 1.7, smoothstep(0.5, -0.5, UV.y));
		iris = mix(iris, c * 0.25, smoothstep(0.62, 0.78, r));
		c = mix(vec3(0.010), iris, smoothstep(0.30, 0.36, r));
		c = mix(c, vec3(0.03, 0.022, 0.02), smoothstep(0.80, 0.90, r));
		float glint = 1.0 - smoothstep(0.15, 0.22, length(UV - vec2(0.24, 0.30)));
		c += glint * 0.95;
		EMISSION = lin(tone_in.rgb) * fury * 1.6 * (1.0 - smoothstep(0.70, 0.85, r)) * smoothstep(0.28, 0.36, r);
	} else if (kind < 5.5) { // cloth, leather, wood
		float weave = sin(bp.x * 900.0) * sin(bp.y * 900.0 + bp.z * 300.0);
		c *= 0.68 + 0.55 * worn + weave * 0.10 * (1.0 - smoothstep(0.0006, 0.0016, px));
	} else if (kind < 6.5) { // carved stone: chips, cracks and lichen
		float chip = texture(paint, bp.xy * 1.3 + bp.z * 0.9).r;
		float crack = 1.0 - smoothstep(0.0, 0.035, abs(texture(paint, bp.zy * 0.45 + bp.x * 0.35).r - 0.5));
		c *= (0.80 + 0.35 * worn + (chip - 0.5) * 0.30) * (1.0 - crack * 0.40);
		c = mix(c, vec3(0.30, 0.32, 0.17), smoothstep(0.66, 0.74, chip) * 0.35);
		NORMAL = facing_of(NORMAL + (chip - 0.5) * 0.18 * vec3(1.0, 0.7, 0.0));
	} else if (kind > 7.5 && kind < 8.9) { // plate the sea has been at: dents, pits, verdigris (8.2 mail, 8.5 gilding)
		float dent = texture(paint, bp.xy * 1.7 + bp.z * 1.3).r;
		float pit = texture(paint, bp.xy * 9.0 + bp.zy * 6.0).r;
		c *= 0.62 + 0.62 * worn + (pit - 0.5) * 0.55 * near + (dent - 0.5) * 0.35;
		if (kind > 8.1 && kind < 8.3) { // rings
			vec2 m = fract(vec2(atan(bp.x, bp.z) * 26.0, bp.y * 62.0 + step(0.5, fract(atan(bp.x, bp.z) * 13.0)) * 0.5)) - 0.5;
			c *= 0.6 + 0.9 * smoothstep(0.12, 0.05, abs(length(m) - 0.33)) * near + 0.3 * (1.0 - near);
		}
		c = mix(c, c * 1.9 + 0.02, smoothstep(0.80, 1.0, ao) * smoothstep(0.55, 0.75, worn) * 0.6); // edges rubbed bright
		NORMAL = facing_of(NORMAL + (dent - 0.5) * 0.30 * vec3(1.0, 0.7, 0.0));
		gloss = kind > 8.4 ? 1.5 : 0.75;
		power = kind > 8.4 ? 22.0 : 30.0;
		if (heat > 0.0 && kind < 8.1) { // molten light in the cracks
			float v = abs(texture(paint, bp.zy * 0.75 + bp.x * 0.55).r - 0.5);
			float vein = 1.0 - smoothstep(0.004, 0.020 + 0.018 * heat, v);
			EMISSION = vec3(1.0, 0.36, 0.07) * vein * heat * (2.4 + 0.6 * sin(TIME * 3.0 + bp.y * 6.0)) * (1.0 - fade);
		}
	} else if (kind > 7.5) { // ice: dark in the depth, bright at the edges, lit from within in anger
		float deep = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
		float flaw = 1.0 - smoothstep(0.0, 0.04, abs(texture(paint, bp.xy * 1.2 + bp.z).r - 0.5));
		c = c * (0.45 + 0.35 * worn) + vec3(0.55, 0.85, 1.0) * (deep * 0.55 + flaw * 0.18);
		EMISSION = vec3(0.16, 0.52, 0.95) * (0.16 + 0.10 * worn + fury * 0.8 + heat * (0.7 + 0.25 * sin(TIME * 2.6 + bp.y * 4.0))) * (1.0 - fade);
		gloss = 1.6;
		power = 44.0;
	} else { // light, breathing; it reddens before a blow
		float beat = 0.82 + 0.18 * sin(TIME * 2.2 + bp.y * 3.0);
		vec3 g = mix(c, vec3(1.0, 0.16, 0.05), clamp(fury, 0.0, 1.0));
		c = g;
		EMISSION = g * beat * (1.7 + fury * 1.4 + heat * 1.6) * (1.0 - fade);
	}
	if (fade > 0.0) { // drifts away as pale ash
		float n = texture(paint, bp.xy * 2.2 + bp.z * 1.7).r + bp.y * 0.12;
		float edge = fade * 1.35 - 0.05;
		if (n < edge) discard;
		c = mix(c, vec3(0.10, 0.07, 0.10), smoothstep(0.0, 0.4, fade));
		EMISSION += vec3(0.75, 0.42, 0.95) * (1.0 - smoothstep(0.0, 0.05, n - edge)) * 2.0;
	}
	ALBEDO = mix(c * mix(vec3(0.50, 0.44, 0.46), vec3(1.0), ao), vec3(1.0, 0.86, 0.74), flash * 0.65);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 1.0;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.22, nl) * 0.74 + smoothstep(0.42, 0.70, nl) * 0.26;
	float soft = kind < 1.5 ? 2.4 : 3.2;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), soft) * smoothstep(-0.10, 0.35, nl) * (kind < 1.5 ? 0.75 : 0.45);
	DIFFUSE_LIGHT += (lit + rim) * sunny * LIGHT_COLOR / PI;
	vec3 h = facing_of(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), power) * gloss * sunny * LIGHT_COLOR * 0.5;
}
