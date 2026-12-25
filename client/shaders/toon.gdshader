shader_type spatial;
// Cel shading: two soft bands of light, a sunlit rim, and painterly variation in the albedo.
render_mode specular_disabled;

#include "res://client/shaders/sunlight.gdshaderinc"
varying float sun_gets_in;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D paint : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform float paint_amount = 0.0;
uniform float paint_scale = 0.03125; // 32 m: divides the 1024 m origin shift, so it never jumps
uniform vec3 paint_stretch = vec3(1.0);
uniform float moss = 0.0;
uniform float moss_at = 0.52;  // how much of it: higher is less
uniform float weather = 0.0;
uniform vec2 course = vec2(0.0); // stone or plank size in metres; x = 0 draws rows only
uniform bool local_space = false;
uniform float rim = 0.35;
uniform float glow = 0.0;
uniform float sway = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

vec3 lin(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway > 0.0) {
		float k = sway * smoothstep(1.0, 7.0, VERTEX.y);
		VERTEX.x += sin(TIME * 1.3 + w.x * 0.147262 + w.z * 0.098175) * k;
		VERTEX.z += cos(TIME * 1.1 + w.z * 0.171806) * k * 0.7;
	}
	wpos = local_space ? VERTEX : w;
	wnrm = local_space ? NORMAL : normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tone_in = kept(COLOR);
	vec3 wn = facing_of(wnrm);
	sun_gets_in = through_clouds((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 traced = rays_on > 0.5 ? textureLod(ray_sun, SCREEN_UV, 0.0) : vec4(1.0);
	sun_gets_in *= traced.r;
	vec3 c = lin(tone_in.rgb) * tint.rgb;
	float grown = 0.0;
	if (paint_amount > 0.0) {
		vec3 b = pow(abs(wn), vec3(4.0));
		b /= b.x + b.y + b.z;
		vec3 p = wpos * paint_stretch * paint_scale;
		float n = texture(paint, p.zy).r * b.x + texture(paint, p.xz).r * b.y + texture(paint, p.xy).r * b.z;
		float m = texture(paint, p.zy * 4.0).r * b.x + texture(paint, p.xz * 4.0).r * b.y + texture(paint, p.xy * 4.0).r * b.z;
		c *= 1.0 + ((n - 0.5) * 1.3 + (m - 0.5) * 0.7) * paint_amount;
		grown = smoothstep(moss_at, moss_at + 0.20, n * 0.55 + m * 0.35 + wn.y * 0.28 - max(wpos.y, 0.0) * 0.012) * moss;
	}
	if (course.y > 0.0) { // drawn joints, softened with distance
		vec2 uv;
		if (abs(wn.y) > 0.7) {
			uv = wpos.xz / max(course.xx, course.yy * 1.4);
		} else {
			uv = vec2(dot(wpos, facing_of(cross(vec3(0.0, 1.0, 0.0), wn))) / max(course.x, 0.01), wpos.y / course.y);
		}
		vec2 px = fwidth(uv) + 0.001;
		float row = floor(uv.y);
		uv.x += mod(row, 2.0) * 0.5;
		vec2 e = abs(fract(uv) - 0.5);
		vec2 j = smoothstep(0.5 - 0.035 - px, vec2(0.5 - 0.01), e);
		float joint = course.x > 0.0 ? max(j.x, j.y) : j.y;
		float tone = fract(sin(dot(floor(uv), vec2(12.99, 78.23))) * 43758.5);
		float fade = 1.0 - smoothstep(0.15, 0.6, max(px.x * step(0.01, course.x), px.y));
		c *= mix(1.0, (0.93 + 0.14 * (course.x > 0.0 ? tone : 0.5)) * (1.0 - joint * 0.38), fade);
	}
	if (weather > 0.0) { // rain streaks down the faces, soot under ledges, lichen anywhere
		float side = 1.0 - abs(wn.y);
		vec2 q = vec2(dot(wpos, facing_of(cross(vec3(0.0, 1.0, 0.0), wn + vec3(0.001)))), wpos.y);
		float streak = texture(paint, vec2(q.x * 0.16, q.y * 0.012)).r * 0.6 + texture(paint, vec2(q.x * 0.55, q.y * 0.03)).r * 0.4;
		c *= mix(1.0, mix(0.50, 1.18, smoothstep(0.32, 0.66, streak)), weather * side);
		float lichen = texture(paint, q * 0.21 + 0.37).r;
		c = mix(c, c * vec3(0.86, 1.0, 0.72), smoothstep(0.42, 0.62, lichen) * weather);
	}
	c = mix(c, vec3(0.12, 0.20, 0.035), grown);
	c *= mix(1.0, 0.70, local_space ? 0.0 : wetness * smoothstep(-0.2, 0.6, wn.y));
	ALBEDO = c;
	EMISSION = c * glow;
	ROUGHNESS = 1.0;
	if (rays_on > 0.5) {
		AO *= traced.g;
		EMISSION += ALBEDO * textureLod(ray_light, SCREEN_UV, 0.0).rgb;
	}
}

void light() {
	float sunny = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? sun_gets_in : 1.0);
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.05, 0.12, nl) * 0.72 + smoothstep(0.42, 0.62, nl) * 0.28;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5) * smoothstep(0.0, 0.3, nl) * rim;
	DIFFUSE_LIGHT += cel(nl, dot(NORMAL, VIEW), sunny, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR, rim);
}
