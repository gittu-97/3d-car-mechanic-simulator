shader_type spatial;
// Window glass: the reflection is added on top of what is seen through it.
render_mode blend_premul_alpha, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.03, 0.045, 0.042, 0.34);

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = pow(1.0 - facing, 4.0);
	float inside = FRONT_FACING ? 1.0 : 0.0;
	float alpha = mix(tint.a * 0.35, tint.a, inside);
	alpha = mix(alpha, max(alpha, 0.75), edge * inside);
	ALBEDO = tint.rgb * alpha;
	ALPHA = alpha;
	PREMUL_ALPHA_FACTOR = 1.0;
	METALLIC = 0.0;
	SPECULAR = mix(0.05, 0.6, inside);
	ROUGHNESS = 0.03;
}
