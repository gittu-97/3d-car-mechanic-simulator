shader_type spatial;
render_mode cull_disabled;  // the hills are seen from inside
// Lawn with bare spots and large patches of lighter and darker grass, without visible repeats.

uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float wet = 0.0;
global uniform sampler2D sky_light : filter_linear_mipmap;
global uniform sampler2D ground_mask : filter_linear_mipmap, repeat_disable;  // 1 = road, path, house

varying vec3 place;

void vertex() {
	place = VERTEX;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = place.xz;
	float away = length(VERTEX);
	float broad = texture(noise, at / 170.0).r;
	float mid = texture(noise, at / 31.0 + 0.37).r;
	float fine = texture(noise, at / 7.0).r;
	vec3 near_grass = texture(grass, at / 1.9).rgb;
	vec3 far_grass = texture(grass, vec2(at.y, -at.x) / 13.0).rgb;
	vec3 lawn = mix(near_grass, far_grass, mix(0.3, 0.75, smoothstep(8.0, 50.0, away)));
	lawn *= mix(vec3(0.72, 0.82, 0.7), vec3(1.25, 1.12, 0.85), smoothstep(0.3, 0.7, broad * 0.6 + mid * 0.4));
	lawn = mix(vec3(dot(lawn, vec3(0.3, 0.6, 0.1))), lawn, 0.8);
	float bare = smoothstep(0.62, 0.74, mid * 0.65 + fine * 0.35);
	vec3 earth = texture(soil, at / 2.1).rgb;
	// Worn along paths and around doorways: first dry grass, then trodden earth, with a ragged edge
	vec2 on_map = at / 880.0 + 0.5;
	float trodden = max(textureLod(ground_mask, on_map, 1.0).r, textureLod(ground_mask, on_map, 2.0).r * 0.95);
	float ragged = trodden + (mid - 0.5) * 0.5 + (fine - 0.5) * 0.55;
	lawn *= mix(vec3(1.0), vec3(1.22, 1.02, 0.68), smoothstep(0.05, 0.4, ragged) * step(0.01, trodden));
	bare = max(bare, smoothstep(0.34, 0.6, ragged) * smoothstep(0.02, 0.12, trodden));
	ALBEDO = mix(lawn, earth, bare * 0.8) * mix(1.0, 0.62, wet);
	NORMAL_MAP = mix(texture(grass_bumps, at / 1.9).rgb, texture(soil_bumps, at / 2.1).rgb, bare);
	NORMAL_MAP_DEPTH = mix(1.0, 0.3, smoothstep(10.0, 60.0, away));
	ROUGHNESS = mix(0.95, 0.6, wet);
	SPECULAR = 0.25;
	AO = mix(0.58, 1.0, texture(sky_light, at / 884.0 + 0.5).r);
	AO_LIGHT_AFFECT = 0.12;
}
