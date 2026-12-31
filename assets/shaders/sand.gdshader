shader_type spatial;
// Sand and gravel of the desert. Every pattern repeats after a power of two metres: the land is moved by
// 4096 m now and then to stay near the origin, and nothing may jump when that happens.

uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gloss : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float wetness;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = place.xz;
	float away = length(VERTEX);
	float broad = texture(noise, at / 512.0).r;
	float mid = texture(noise, at / 64.0 + 0.37).r;
	float fine = texture(noise, at / 16.0).r;
	vec3 close = texture(sand, at / 2.0).rgb;
	vec3 far = texture(sand, vec2(at.y, -at.x) / 16.0).rgb;
	vec3 color = mix(close, far, mix(0.25, 0.8, smoothstep(6.0, 60.0, away)));
	color = mix(vec3(dot(color, vec3(0.3, 0.6, 0.1))), color, 0.72);
	color *= mix(vec3(1.12, 1.0, 0.86), vec3(1.72, 1.58, 1.36), smoothstep(0.3, 0.7, broad * 0.55 + mid * 0.3 + fine * 0.15));
	// Trodden and stony next to the road
	color *= mix(1.0, 0.84, COLOR.r * smoothstep(0.25, 0.7, fine * 0.5 + mid * 0.5));
	ALBEDO = color * mix(1.0, 0.55, wetness);
	NORMAL_MAP = texture(bumps, at / 2.0).rgb;
	NORMAL_MAP_DEPTH = mix(0.9, 0.15, smoothstep(10.0, 70.0, away));
	vec2 surface = texture(gloss, at / 2.0).rg;
	ROUGHNESS = mix(max(surface.g, 0.75), 0.45, wetness);
	SPECULAR = 0.25;
	AO = mix(surface.r, 1.0, smoothstep(10.0, 60.0, away));
	AO_LIGHT_AFFECT = 0.1;
}
