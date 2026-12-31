shader_type spatial;
// Cut-out leaves that move in the wind. Vertex colour = shade inside a crown, times the shade of the plant.
render_mode cull_disabled, alpha_to_coverage;
#include "res://assets/shaders/plant.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float cut = 0.4;
uniform float sway = 0.03;  // metres that a leaf flutters in a gust
uniform float vanish = 0.0;  // distance at which it is gone; 0 = never
uniform float through : hint_range(0.0, 1.0) = 0.55;  // light shining through

varying float gloss;
varying float hollow;
varying vec3 hue;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.35 + 1.3 * smoothstep(0.3, 0.75, textureLod(noise, (at.xz - vec2(3.4, 2.1) * TIME) / 38.0, 0.0).r);  // the same gusts as in the grass
	// Three layers: the tree sways, its branches swing, the leaves flutter
	vec3 move = vec3(0.0);
	move.xz = trunk_sway(root, at.y - root.y, gust, TIME) * step(0.001, sway);
	float branch = sin(TIME * 1.7 + at.x * 0.35 + at.z * 0.27) + 0.4 * sin(TIME * 4.1 + at.x * 1.9 + at.y * 1.3);
	move.xz += vec2(branch, branch * 0.6) * gust * sway * min(max(VERTEX.y, 0.0), 4.0) * 0.4;
	float tip = 1.0 - UV.y;  // the twig holds the lower edge of the card
	move += normalize(MODEL_NORMAL_MATRIX * NORMAL) * sin(TIME * 7.3 + dot(at, vec3(5.1, 3.7, 4.3))) * gust * sway * tip * 0.9;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(move, 0.0)).xyz;
	if (vanish > 0.0) {
		float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
		VERTEX.y *= smoothstep(vanish, vanish * 0.65, away);
	}
	// No two plants have the same green, and none is the same all over
	float own = plant_hash(root);
	float patches = textureLod(noise, at.xz * 0.06 + at.y * 0.05 + own, 0.0).r;
	hue = mix(vec3(1.12, 1.02, 0.72), vec3(0.88, 0.99, 1.06), clamp(own * 0.7 + patches * 0.6 - 0.15, 0.0, 1.0));
	gloss = 0.5 + 0.4 * fract(own * 7.0);
	hollow = clamp(dot(COLOR.rgb, vec3(0.36)), 0.35, 1.0);
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	// Mipmaps thin the leaves out; keep them as dense as from close by
	float level = textureQueryLod(leaves, UV).x;
	ALPHA = leaf.a * (1.0 + level * 0.28);
	ALPHA_SCISSOR_THRESHOLD = cut;
	ALPHA_ANTIALIASING_EDGE = cut * 0.75;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(leaves, 0));
	ALBEDO = leaf.rgb * tint * COLOR.rgb * hue;
	ROUGHNESS = gloss;
	SPECULAR = 0.2;
	AO = hollow;
	AO_LIGHT_AFFECT = 0.1;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // both sides of a card are lit like the crown they belong to
	}
}

void light() {
	DIFFUSE_LIGHT += leaf_light(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, through);
	SPECULAR_LIGHT += LIGHT_COLOR * leaf_glint(NORMAL, VIEW, LIGHT, ATTENUATION, ROUGHNESS) / PI;
}
