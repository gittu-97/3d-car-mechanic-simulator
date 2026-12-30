shader_type canvas_item;
// How much of the sky can be seen from each place of the city, at three heights.
uniform sampler2D heights : filter_nearest, repeat_disable;  // metres, one pixel per metre
uniform sampler2D before : filter_nearest, repeat_disable;
uniform int pass_index = 0;
uniform float side = 884.0;
const vec3 LEVELS = vec3(0.5, 15.0, 45.0);

void fragment() {
	if (pass_index == 1) {
		// Inside a building the value of the nearest place outside, so that its walls find it
		float own = texture(heights, UV).r;
		vec3 value = texture(before, UV).rgb;
		for (int level = 0; level < 3; level++) {
			if (own > dot(LEVELS, vec3(equal(ivec3(level), ivec3(0, 1, 2))))) {
				float best = 1e9;
				value = mix(value, vec3(1.0), vec3(equal(ivec3(level), ivec3(0, 1, 2))));
				for (int i = 0; i < 16; i++) {
					float a = float(i) * TAU / 16.0;
					for (float r = 1.0; r < 24.0; r += 1.0) {
						vec2 uv = UV + vec2(cos(a), sin(a)) * r / side;
						if (r < best && texture(heights, uv).r <= dot(LEVELS, vec3(equal(ivec3(level), ivec3(0, 1, 2))))) {
							best = r;
							vec3 found = texture(before, uv + vec2(cos(a), sin(a)) * 1.5 / side).rgb;
							value = mix(value, found, vec3(equal(ivec3(level), ivec3(0, 1, 2))));
						}
					}
				}
			}
		}
		COLOR = vec4(value, 1.0);
	} else {
		vec3 sum = vec3(0.0);
		for (int i = 0; i < 40; i++) {
			float a = (float(i) + 0.5) * TAU / 40.0;
			vec3 steep = vec3(0.0);
			for (float r = 1.0; r < 330.0; r *= 1.045, r += 0.5) {
				float high = texture(heights, UV + vec2(cos(a), sin(a)) * r / side).r;
				steep = max(steep, (vec3(high) - LEVELS) / r);
			}
			sum += 1.0 / (1.0 + steep * steep);  // cosine-weighted part of the sky above the roofs
		}
		COLOR = vec4(sum / 40.0, 1.0);
	}
}
