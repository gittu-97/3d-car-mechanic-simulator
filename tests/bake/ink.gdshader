shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Turns letters (one colour channel each) into distances to their edge: 0.5 on the edge, 1 deep inside.
uniform sampler2D picture : filter_nearest;
uniform vec2 stretch = vec2(1.0);  // size of a pixel in both directions, the shorter one is 1
uniform float reach = 20.0;  // pixels of `picture`

void fragment() {
	ivec2 size = textureSize(picture, 0);
	ivec2 at = ivec2(UV * vec2(size));
	vec3 here = step(vec3(0.5), texelFetch(picture, at, 0).rgb);
	vec3 best = vec3(reach);
	int r = int(reach);
	for (int y = -r; y <= r; y++) {
		for (int x = -r; x <= r; x++) {
			vec3 other = step(vec3(0.5), texelFetch(picture, clamp(at + ivec2(x, y), ivec2(0), size - 1), 0).rgb);
			float d = length(vec2(float(x), float(y)) * stretch);
			best = mix(best, min(best, vec3(d)), abs(other - here));
		}
	}
	vec3 signed_d = mix(-best, best, here);
	COLOR = vec4(0.5 + 0.5 * clamp(signed_d / reach, -1.0, 1.0), 1.0);
}
