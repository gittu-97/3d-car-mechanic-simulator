shader_type spatial;
// Trunks and branches; they sway together with their leaves (plant.gdshaderinc).
#include "res://assets/shaders/plant.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float scale = 1.0;

varying vec3 spot;
varying vec3 side;
varying float foot;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.35 + 1.3 * smoothstep(0.3, 0.75, textureLod(noise, (at.xz - vec2(3.4, 2.1) * TIME) / 38.0, 0.0).r);
	spot = VERTEX;
	side = NORMAL;
	foot = at.y - root.y;
	vec3 move = vec3(0.0);
	move.xz = trunk_sway(root, foot, gust, TIME);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(move, 0.0)).xyz;
	TANGENT = normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL) + vec3(1e-4, 0.0, 0.0));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec3 w = pow(abs(normalize(side)), vec3(4.0));
	float x = w.x / max(w.x + w.z, 1e-4);
	vec2 a = vec2(spot.z, -spot.y) * scale;
	vec2 b = vec2(spot.x, -spot.y) * scale;
	ALBEDO = mix(texture(picture, b).rgb, texture(picture, a).rgb, x) * COLOR.rgb;
	NORMAL_MAP = mix(texture(bumps, b).rgb, texture(bumps, a).rgb, x);
	// Moss and damp near the ground
	float damp = smoothstep(0.9, 0.0, foot);
	ALBEDO *= mix(vec3(1.0), vec3(0.62, 0.72, 0.5), damp * 0.7);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	AO = mix(1.0, 0.5, damp) * mix(1.0, 0.55, smoothstep(2.2, 4.0, foot));  // earth below, leaves above
	AO_LIGHT_AFFECT = 0.15;
}
