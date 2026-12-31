shader_type spatial;
// Grass and flowers. Vertex alpha says how far a point bends: 0 at the root, which stays put, 1 at the tip.
// With `carpet` the plants of one square repeat around the camera, so a few thousand cover the whole park.
render_mode cull_disabled, world_vertex_coords, alpha_to_coverage;
#include "res://assets/shaders/plant.gdshaderinc"

uniform sampler2D blades : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float carpet = 0.0;  // metres, 0 = plants stay where they were put
uniform float reach = 62.0;  // distance at which they are gone
uniform float patches = 0.0;  // 1: only in groups, like flowers
uniform float strength = 0.16;  // metres a tip moves in a gust
global uniform sampler2D ground_mask : filter_linear_mipmap, repeat_disable;

varying vec3 shade;
varying float gloss;
varying float root_dark;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 part = VERTEX - root;
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	if (carpet > 0.0) {
		root.xz = eye.xz + mod(root.xz - eye.xz + carpet * 0.5, carpet) - carpet * 0.5;
	}
	float broad = textureLod(noise, root.xz / 170.0, 0.0).r;
	float mid = textureLod(noise, root.xz / 31.0 + 0.37, 0.0).r;
	float worn = textureLod(ground_mask, root.xz / 880.0 + 0.5, 0.0).r;
	float away = distance(eye.xz, root.xz);
	// The blurred mask closes the narrow gaps between road and pavement
	float grow = smoothstep(0.3, 0.06, worn) * smoothstep(0.66, 0.5, textureLod(ground_mask, root.xz / 880.0 + 0.5, 1.3).r) * smoothstep(reach, reach * 0.65, away) * step(max(abs(root.x), abs(root.z)), 432.0);
	grow *= mix(0.75 + 0.5 * mid, smoothstep(0.47, 0.58, textureLod(noise, root.xz / 58.0 + 0.11, 0.0).r), patches);
	part *= grow;

	// Gusts travel over the meadow as moving noise; every plant trembles a little by itself
	float weight = COLOR.a * COLOR.a;
	float gust = textureLod(noise, (root.xz - vec2(3.4, 2.1) * TIME) / 38.0, 0.0).r;
	float tremble = sin(TIME * 3.3 + root.x * 1.7 + root.z * 2.3) * 0.16;
	float push = (smoothstep(0.3, 0.75, gust) + tremble) * strength * weight * grow;
	part.xz += vec2(0.85, 0.53) * push;
	part.y -= abs(push) * 0.35;
	VERTEX = root + part;

	// The same patches as in the lawn below, and straw next to the worn places
	vec3 lawn = mix(vec3(0.72, 0.82, 0.7), vec3(1.25, 1.12, 0.85), smoothstep(0.3, 0.7, broad * 0.6 + mid * 0.4));
	float dry = smoothstep(0.02, 0.3, textureLod(ground_mask, root.xz / 880.0 + 0.5, 2.2).r);
	shade = COLOR.rgb * (UV.x > 1.5 ? vec3(1.0) : mix(lawn, vec3(1.25, 1.05, 0.62), dry * 0.7)) * mix(0.6, 1.12, COLOR.a);
	float own = plant_hash(root);
	if (UV.x < 1.5) {
		shade *= mix(vec3(1.16, 1.03, 0.7), vec3(0.86, 0.97, 1.02), own);  // every tuft has its own green
	}
	gloss = 0.55 + 0.35 * fract(own * 9.0);
	root_dark = mix(0.4, 1.0, COLOR.a);
}

void fragment() {
	if (UV.x > 1.5) {  // flowers have no picture
		ALBEDO = UV.x > 3.5 ? vec3(0.09, 0.2, 0.04) : (UV.x > 2.5 ? vec3(0.75, 0.42, 0.03) : shade);
		ALPHA = 1.0;
	} else {
		vec4 leaf = texture(blades, UV);
		float level = textureQueryLod(blades, UV).x;
		ALBEDO = leaf.rgb * tint * shade;
		ALPHA = leaf.a * (1.0 + level * 0.28);
	}
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(blades, 0));
	ROUGHNESS = gloss;
	SPECULAR = 0.2;
	AO = root_dark;
	AO_LIGHT_AFFECT = 0.25;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // both sides are lit like the lawn they stand on
	}
}

void light() {
	DIFFUSE_LIGHT += leaf_light(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, 0.5);
	SPECULAR_LIGHT += LIGHT_COLOR * leaf_glint(NORMAL, VIEW, LIGHT, ATTENUATION, ROUGHNESS) / PI;
}
