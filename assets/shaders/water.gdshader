shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
uniform float mirrors = 0.0;  // 1 for water level with the ground
global uniform float mirror_power;
global uniform sampler2D mirror_picture : filter_linear;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = texture(waves, place.xz * 0.021 + vec2(TIME * 0.006, TIME * 0.004)).xyz;
	vec3 b = texture(waves, place.zx * 0.083 - vec2(TIME * 0.011, TIME * 0.007)).xyz;
	NORMAL_MAP = normalize(a + b - 0.5);
	NORMAL_MAP_DEPTH = 0.55;
	ALBEDO = vec3(0.02, 0.045, 0.05);
	ROUGHNESS = 0.12;
	SPECULAR = 0.36;  // water throws back 2 % of light from above, nearly all of it at a flat angle
	if (mirrors * mirror_power > 0.01) {
		vec2 shift = (a.xy + b.xy - 1.0) * vec2(0.05, 0.09);
		RADIANCE = vec4(min(textureLod(mirror_picture, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + shift, 0.0).rgb, vec3(8.0)), mirrors * mirror_power);
		ROUGHNESS = 0.05;
	}
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
}
