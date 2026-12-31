shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_back, fog_disabled;
// Neon tubes bent along the letters, and the glow around them; all signs in one draw (scripts/world/signage.gd).
// COLOR = the gas; INSTANCE_CUSTOM = number for chance, word, 1 = a worn out transformer.
uniform sampler2D words : filter_linear_mipmap_anisotropic, repeat_disable;  // distance to the edge of the letters
uniform float clock = 0.0;
uniform float power = 0.0;

const vec2 CELLS = vec2(4.0, 4.0);
const float REACH = 36.0;  // pixels, a cell has 512 x 256

varying flat vec4 own;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	own = INSTANCE_CUSTOM;
}

void fragment() {
	float word = floor(own.y + 0.5);
	vec2 cell = vec2(mod(word, CELLS.x), floor(word / CELLS.x));
	vec2 at = (cell + mix(vec2(0.01), vec2(0.99), UV)) / CELLS;
	float d = (texture(words, at).r * 2.0 - 1.0) * REACH;
	float soft = clamp(fwidth(UV.y) * 256.0, 0.7, 12.0);
	float tube = 1.0 - smoothstep(3.2 - soft * 0.5, 3.2 + soft, abs(d));
	float core = 1.0 - smoothstep(0.0, 2.2, abs(d));
	vec2 rim = smoothstep(vec2(0.0), vec2(0.14), min(UV, 1.0 - UV));
	float halo = exp(-abs(d) * 0.075) * rim.x * rim.y;
	float alive = 1.0;
	if (own.z > 0.5) {
		float t = clock + own.x * 60.0;
		alive = 1.0 - 0.85 * step(0.55, hash(floor(t * 13.0))) * step(0.72, hash(floor(t * 0.7) + 3.0));
	}
	alive *= 0.97 + 0.03 * sin(clock * 50.0 + own.x * 40.0);
	vec3 gas = COLOR.rgb;
	ALBEDO = (mix(gas, vec3(1.0), 0.15 + 0.45 * core) * tube * 3.0 + gas * halo * 0.45) * power * alive;
	ALPHA = 1.0;
}
