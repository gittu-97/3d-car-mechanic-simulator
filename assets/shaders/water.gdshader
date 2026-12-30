shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;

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
	SPECULAR = 0.6;
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
}
