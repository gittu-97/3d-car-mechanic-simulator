shader_type sky;
// Day and night sky with sun, moon and stars. The clouds are HDR pictures of a computed sky (tests/bake/clouds.gdshader):
// three amounts of cloud, each with the light it gets from a sun in the east, the south and the west.
// Climate sets the uniforms.

uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.72);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.76, 0.82);
uniform vec3 ground_color : source_color = vec3(0.25, 0.27, 0.24);
uniform vec3 cloud_bright = vec3(1.0);  // light of the sun on the clouds, may exceed 1
uniform vec3 cloud_dark = vec3(0.6);  // light of the sky on the clouds
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float night = 0.0;
uniform float cover = 0.3;
uniform float haze = 0.0;
uniform float drift = 0.0;  // turns of the sky
uniform sampler2DArray cloud_light : repeat_enable, filter_linear_mipmap;
uniform sampler2DArray cloud_shape : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 color = mix(horizon_color, top_color, pow(up, 0.5));
	color = mix(color, ground_color, clamp(-d.y * 5.0, 0.0, 1.0));
	float toward = max(dot(d, sun_direction), 0.0);
	float open = 1.0 - smoothstep(0.55, 1.0, cover);
	float day = 1.0 - night;
	color += sun_color * (pow(toward, 9.0) * 0.16 + pow(toward, 220.0) * 0.5) * open * day;
	if (!AT_CUBEMAP_PASS) {
		color += sun_color * smoothstep(0.99955, 0.99975, toward) * 14.0 * open * day * step(0.0, d.y);
		float moon = smoothstep(0.99955, 0.99968, dot(d, -sun_direction));
		color += vec3(0.85, 0.88, 0.95) * moon * night * open * 1.4;
		vec3 cell = floor(d * 190.0);
		float star = step(0.9965, hash(cell)) * smoothstep(0.55, 0.0, length(fract(d * 190.0) - 0.5));
		color += vec3(star) * night * open * smoothstep(0.02, 0.25, d.y) * (0.4 + hash(cell + 7.0));
	}
	if (d.y > 0.01) {
		vec2 uv = vec2(atan(d.x, d.z) / TAU, 1.0 - sqrt(up));
		float lod = AT_CUBEMAP_PASS ? 3.0 : 2.5 * smoothstep(0.2, 0.03, d.y);  // clouds far away melt into each other
		vec3 source = night > 0.5 ? -sun_direction : sun_direction;
		vec3 from = vec3(dot(source, vec3(0.93, 0.34, 0.15)), dot(source, vec3(0.0, 0.74, 0.67)), dot(source, vec3(-0.93, 0.34, 0.15)));
		from = pow(max(from, 0.0), vec3(5.0)) + 0.001;
		from /= from.x + from.y + from.z;
		float amount = cover < 0.72 ? clamp((cover - 0.42) / 0.3, 0.0, 1.0) : 1.0 + clamp((cover - 0.72) / 0.28, 0.0, 1.0);
		float layer = min(floor(amount), 1.0);
		vec3 lit = vec3(0.0);
		vec2 shape = vec2(0.0);
		for (float k = 0.0; k < 2.0; k++) {
			float share = k < 0.5 ? 1.0 - (amount - layer) : amount - layer;
			if (share > 0.001) {
				vec3 at = vec3(uv.x + drift * (1.0 - 0.3 * (layer + k)), uv.y, layer + k);
				lit += textureLod(cloud_light, at, lod).rgb * share;
				shape += textureLod(cloud_shape, at, lod).rg * share;
			}
		}
		float rim = 1.0 + (pow(toward, 5.0) * 0.8 + pow(toward, 60.0) * 3.0) * day * open;
		vec3 cloud = cloud_bright * dot(lit, from) * rim + cloud_dark * shape.g;
		float seen = smoothstep(0.02, 0.13, d.y);
		// Thin air in front of far clouds takes the colour of the horizon
		cloud = mix(horizon_color * shape.r, cloud, smoothstep(0.02, 0.4, d.y) * 0.75 + 0.25);
		color = mix(color, color * (1.0 - shape.r) + cloud, seen);
	}
	COLOR = mix(color, horizon_color, haze);
}
