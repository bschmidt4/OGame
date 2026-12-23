shader_type sky;

uniform vec3 sun_dir = vec3(0.4, 0.7, 0.2);
uniform vec3 zenith : source_color = vec3(0.2, 0.5, 0.85);
uniform vec3 horizon : source_color = vec3(0.75, 0.88, 0.95);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float night = 0.0;
uniform float cloud_light = 1.0;
uniform sampler2D paint : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) { p = fract(p * vec3(443.897, 441.423, 437.195)); p += dot(p, p.yzx + 19.19); return fract((p.x + p.y) * p.z); }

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
	// painted cumulus: flat undersides, bright tops
	if (d.y > 0.015) {
		vec2 uv = d.xz / (d.y + 0.16) * 0.11 + TIME * 0.0009;
		float n = texture(paint, uv).r * 0.62 + texture(paint, uv * 2.7 + 0.3).r * 0.26 + texture(paint, uv * 7.0).r * 0.12;
		float n2 = texture(paint, uv + sun_dir.xz * 0.018).r * 0.62 + texture(paint, uv * 2.7 + 0.3 + sun_dir.xz * 0.03).r * 0.26 + 0.06;
		float cov = smoothstep(0.53, 0.60, n) * smoothstep(0.015, 0.14, d.y);
		vec3 cloud = mix(mix(horizon, zenith, 0.35) * 0.9, vec3(1.0, 0.985, 0.95) * cloud_light, smoothstep(-0.03, 0.05, n - n2 + 0.02));
		c = mix(c, cloud, cov * mix(0.92, 0.35, night));
	}
	COLOR = c;
}
