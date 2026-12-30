shader_type spatial;
render_mode unshaded, shadows_disabled;
// Advertising screen: moving colours behind the words. The dots show from close by.
uniform vec3 one : source_color;
uniform vec3 two : source_color;
uniform int pattern = 0;
uniform vec2 shape = vec2(8.0, 6.0);
uniform float power = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * shape;
	float t = TIME;
	float k = 0.0;
	if (pattern == 0) {
		k = 0.5 + 0.5 * sin((p.x + p.y) * 1.2 - t * 1.6);
	} else if (pattern == 1) {
		k = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(length(p) * 1.8 - t * 2.2));
	} else if (pattern == 2) {
		k = step(0.5, fract(p.x * 0.18 + floor(p.y) * 0.13 - t * 0.12)) * 0.8;
	} else {
		k = 0.5 + 0.5 * sin(atan(p.y, p.x) * 10.0 + t * 0.9);
	}
	vec3 color = mix(one, two, k);
	vec2 dots = abs(fract(p * 12.0) - 0.5);
	float grid = mix(1.0, 1.15 - 0.6 * smoothstep(0.25, 0.5, max(dots.x, dots.y)), 1.0 - smoothstep(0.1, 0.4, fwidth(p.x) * 12.0));
	ALBEDO = color * grid * power;
}
