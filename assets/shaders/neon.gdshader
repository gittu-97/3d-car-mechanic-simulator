shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_back, fog_disabled;
// Neon tubes bent along the letters, and the glow around them; all signs in one draw (scripts/world/signage.gd).
// COLOR = the gas; INSTANCE_CUSTOM = number for chance, word, 1 = a worn out transformer.
uniform sampler2D words : filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float power = 0.0;

varying flat vec4 own;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	own = INSTANCE_CUSTOM;
}

void fragment() {
	int word = int(own.y + 0.5);
	vec2 cell = vec2(float(word % 4), float(word / 4));
	vec2 at = (cell + mix(vec2(0.02), vec2(0.98), UV)) / vec2(4.0, 8.0);
	vec2 sharp = texture(words, at).rg;
	float tube = clamp(sharp.g - sharp.r, 0.0, 1.0);
	vec2 rim = smoothstep(vec2(0.0), vec2(0.14), min(UV, 1.0 - UV));
	float halo = (textureLod(words, at, 3.5).g * 0.5 + textureLod(words, at, 5.0).g * 0.5) * rim.x * rim.y;
	float alive = 1.0;
	if (own.z > 0.5) {
		float t = clock + own.x * 60.0;
		alive = 1.0 - 0.85 * step(0.55, hash(floor(t * 13.0))) * step(0.72, hash(floor(t * 0.7) + 3.0));
	}
	alive *= 0.97 + 0.03 * sin(clock * 50.0 + own.x * 40.0);
	vec3 gas = COLOR.rgb;
	ALBEDO = (mix(gas, vec3(1.0), 0.25) * tube * 3.2 + gas * halo * 0.5) * power * alive;
	ALPHA = 1.0;
}
