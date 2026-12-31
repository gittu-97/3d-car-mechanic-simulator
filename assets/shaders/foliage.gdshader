shader_type spatial;
// Cut-out leaves and grass that move in the wind. Vertex colour = shade inside a crown.
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap, alpha_to_coverage;

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float cut = 0.4;
uniform float sway = 0.03;  // metres at one metre above the ground
uniform float vanish = 0.0;  // distance at which it is gone; 0 = never
uniform float through : hint_range(0.0, 1.0) = 0.35;  // light shining through

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.35 + 1.3 * smoothstep(0.3, 0.75, textureLod(noise, (at.xz - vec2(3.4, 2.1) * TIME) / 38.0, 0.0).r);  // the same gusts as in the grass
	float wave = sin(TIME * 1.7 + at.x * 0.35 + at.z * 0.27) + 0.4 * sin(TIME * 4.1 + at.x * 1.9 + at.y * 1.3);
	VERTEX.xz += vec2(wave, wave * 0.6) * gust * sway * min(max(VERTEX.y, 0.0), 4.0) * 0.5;
	if (vanish > 0.0) {
		float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
		VERTEX.y *= smoothstep(vanish, vanish * 0.65, away);
	}
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	// Mipmaps thin the leaves out; keep them as dense as from close by
	float level = textureQueryLod(leaves, UV).x;
	ALPHA = leaf.a * (1.0 + level * 0.28);
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALPHA_ANTIALIASING_EDGE = cut * 0.75;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaves, 0));
	ALBEDO = leaf.rgb * tint * COLOR.rgb;
	ROUGHNESS = 0.8;
	BACKLIGHT = ALBEDO * through;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // both sides of a card are lit like the crown they belong to
	}
}
