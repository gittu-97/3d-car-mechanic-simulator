shader_type sky;
// Day and night sky with drifting clouds, sun, moon and stars. Climate sets the uniforms.

uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.72);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.76, 0.82);
uniform vec3 ground_color : source_color = vec3(0.25, 0.27, 0.24);
uniform vec3 cloud_bright : source_color = vec3(1.0);
uniform vec3 cloud_dark : source_color = vec3(0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float night = 0.0;
uniform float cover = 0.3;
uniform vec2 drift = vec2(0.0);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 color = mix(horizon_color, top_color, pow(up, 0.55));
	color = mix(color, ground_color, clamp(-d.y * 5.0, 0.0, 1.0));
	float toward = max(dot(d, sun_direction), 0.0);
	float open = 1.0 - smoothstep(0.55, 1.0, cover);
	color += sun_color * (pow(toward, 9.0) * 0.16 + pow(toward, 220.0) * 0.5) * open * (1.0 - night);
	if (!AT_CUBEMAP_PASS) {
		color += sun_color * smoothstep(0.99955, 0.99975, toward) * 9.0 * open * (1.0 - night) * step(0.0, d.y);
		float moon = smoothstep(0.99955, 0.99968, dot(d, -sun_direction));
		color += vec3(0.85, 0.88, 0.95) * moon * night * open * 1.4;
		vec3 cell = floor(d * 190.0);
		float star = step(0.9965, hash(cell)) * smoothstep(0.55, 0.0, length(fract(d * 190.0) - 0.5));
		color += vec3(star) * night * open * smoothstep(0.02, 0.25, d.y) * (0.4 + hash(cell + 7.0));
	}
	if (d.y > 0.015) {
		vec2 uv = d.xz / (d.y + 0.14) * 0.16 + drift;
		float n = texture(noise, uv).r * 0.68 + texture(noise, uv * 2.9 + drift * 1.7).r * 0.32;
		float edge = 1.0 - cover;
		float thick = smoothstep(edge, edge + 0.32, n);
		float shade = smoothstep(edge + 0.1, edge + 0.75, n);
		vec3 cloud = mix(cloud_bright, cloud_dark, shade * 0.75) + sun_color * pow(toward, 6.0) * 0.2 * (1.0 - night) * open;
		color = mix(color, cloud, thick * smoothstep(0.015, 0.16, d.y) * 0.94);
	}
	COLOR = color;
}
