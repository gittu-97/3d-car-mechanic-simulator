shader_type canvas_item;
render_mode unshaded;
// Darker corners and grain over the finished picture. Reads nothing back, so it costs next to nothing.
uniform float vignette = 0.3;
uniform float grain = 0.022;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	float corner = smoothstep(0.42, 0.95, length((UV - 0.5) * vec2(1.25, 1.1))) * vignette;
	float g = (hash(FRAGCOORD.xy + floor(TIME * 24.0) * vec2(17.0, 59.0)) - 0.5) * 2.0;
	float a = corner + abs(g) * grain;
	COLOR = vec4(vec3(g > 0.0 ? g * grain / max(a, 0.0001) : 0.0), a);
}
