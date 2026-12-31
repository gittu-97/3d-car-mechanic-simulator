shader_type fog;
// Low mist that lies on lawns and water and drifts. It thins out over roads and paths, so that they stay readable.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;
uniform float height = 1.7;
global uniform sampler2D ground_mask : filter_linear_mipmap, repeat_disable;

void fog() {
	vec2 at = WORLD_POSITION.xz;
	float a = textureLod(noise, (at + vec2(0.55, 0.3) * TIME) / 41.0, 0.0).r;
	float b = textureLod(noise, (at - vec2(0.3, 0.45) * TIME) / 17.0 + 0.5, 0.0).r;
	float hard = textureLod(ground_mask, at / 880.0 + 0.5, 2.5).r;
	float top = height * (0.6 + 0.9 * a);
	float low = smoothstep(top, 0.0, WORLD_POSITION.y);
	float edge = smoothstep(0.5, 0.35, max(abs(UVW.x - 0.5), abs(UVW.z - 0.5)));
	DENSITY = amount * low * edge * smoothstep(0.28, 0.72, a * 0.6 + b * 0.4) * mix(1.0, 0.18, hard);
	ALBEDO = vec3(0.9, 0.93, 0.97);
}
