shader_type sky;

uniform vec3 sun_dir = vec3(0.4, 0.7, 0.2);
uniform vec3 zenith : source_color = vec3(0.2, 0.5, 0.85);
uniform vec3 horizon : source_color = vec3(0.75, 0.88, 0.95);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float night = 0.0;
uniform float cloud_light = 1.0;
uniform float clouds_on = 0.0;
uniform sampler2D cloud_a : repeat_disable, filter_linear, hint_default_transparent;
uniform sampler2D cloud_b : repeat_disable, filter_linear, hint_default_transparent;
uniform float cloud_mix = 0.0;
uniform vec2 slide_a;
uniform vec2 slide_b;
uniform vec3 cloud_sky = vec3(0.6, 0.75, 0.95); // light from the blue around, and from the ground
uniform float flash = 0.0;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) { p = fract(p * vec3(443.897, 441.423, 437.195)); p += dot(p, p.yzx + 19.19); return fract((p.x + p.y) * p.z); }

vec4 cloud_map(sampler2D map, vec3 d, vec2 slide) {
	vec3 q = normalize(vec3(d.xz / max(d.y, 0.02) + slide, 1.0)).xzy; // where that cloud was when the map was made
	q = normalize(vec3(q.x, max(q.y, 0.0), q.z));
	vec2 p = q.xz / (abs(q.x) + q.y + abs(q.z));
	return texture(map, vec2(p.x + p.y, p.x - p.y) * 0.5 + 0.5);
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 c = mix(horizon, zenith, 1.0 - pow(1.0 - up, 3.2));
	float s = dot(d, sun_dir);
	c += sun_color * (pow(max(s, 0.0), 8.0) * 0.22 + pow(max(s, 0.0), 60.0) * 0.35) * (1.0 - night);
	c = mix(c, vec3(1.0, 0.98, 0.9) * 1.6, smoothstep(0.9988, 0.9992, s) * (1.0 - night));
	if (night > 0.01) {
		vec3 q = floor(d * 190.0);
		float st = step(0.9975, hash(q)) * smoothstep(0.02, 0.25, d.y);
		c += vec3(0.8, 0.88, 1.0) * st * night * (0.6 + 0.4 * sin(TIME * 2.0 + hash(q + 3.0) * 40.0));
		float m = dot(d, -sun_dir);
		c = mix(c, vec3(0.92, 0.95, 1.0), smoothstep(0.9982, 0.9987, m) * night);
		c += vec3(0.25, 0.35, 0.55) * pow(max(m, 0.0), 40.0) * night * 0.5;
	}
	// wind-drawn cloud: soft banks low down, torn wisps above
	if (d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.22) * 0.13 + TIME * 0.0009;
		vec2 warp = (texture(paint, uv * 1.3).rg - 0.5) * 0.035;
		vec2 st = vec2(uv.x * 0.62 + uv.y * 0.35, uv.y * 1.25 - uv.x * 0.45) + warp;
		float n = texture(paint, st).r * 0.72 + texture(paint, st * 2.6 + 0.3).r * 0.28;
		vec2 toward = sun_dir.xz * 0.03;
		float n2 = texture(paint, st + toward).r * 0.72 + texture(paint, st * 2.6 + 0.3 + toward).r * 0.28;
		float cov = smoothstep(0.49, 0.78, n) * smoothstep(0.0, 0.16, d.y) * mix(1.0, 0.35, clouds_on);
		vec3 shade = mix(mix(horizon, zenith, 0.45), vec3(0.62, 0.68, 0.76) * cloud_light, 0.45);
		vec3 cloud = mix(shade, mix(vec3(1.0, 0.985, 0.96), sun_color, 0.35) * cloud_light, smoothstep(-0.07, 0.08, n - n2 + 0.015));
		c = mix(c, cloud, cov * mix(0.88, 0.35, night));
	}
	if (clouds_on > 0.5 && d.y > 0.0) {
		vec4 k = mix(cloud_map(cloud_a, d, slide_a), cloud_map(cloud_b, d, slide_b), cloud_mix);
		// painted: a sunlit side and a cool shaded one, with a short blend between them
		float solid = 1.0 - k.a;
		float bright = k.r * 13.0 / max(solid, 0.001);
		bright = mix(bright, mix(0.20, 0.92, smoothstep(0.22, 0.62, bright)), 0.75);
		vec3 lit = sun_color * bright * solid * cloud_light + (cloud_sky * vec3(1.02, 1.12, 1.30) * k.g + flash * vec3(0.75, 0.8, 1.0) * k.g) * 0.95;
		// distance takes the clouds into the haze like everything else
		float air = 1.0 - exp(-k.b / 16.0);
		lit = mix(lit, mix(horizon, c, 0.35) * solid, air * air * 0.92);
		c = c * k.a + lit;
		c = mix(c, horizon, smoothstep(0.07, 0.005, d.y));
	}
	COLOR = c;
}
