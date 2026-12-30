shader_type spatial;
// Everything on and around houses that is not a wall, from one trim sheet: eight strips above each other,
// each repeats to the side. UV counts whole strips, UV2.x is the strip (CityMesh.Trim), COLOR the paint.

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sheet_bumps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sheet_gloss : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet_gloss = 0.55;
global uniform float wetness;
global uniform sampler2D sky_light : filter_linear_mipmap;

varying flat float strip;
varying vec3 place;
varying vec3 facing;

void vertex() {
	strip = UV2.x;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	vec3 side = abs(NORMAL.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	TANGENT = side;
	BINORMAL = cross(NORMAL, side);
}

void fragment() {
	vec2 at = vec2(UV.x, (strip + clamp(fract(UV.y), 0.03, 0.97)) / 8.0);
	vec2 dx = dFdx(UV) * vec2(1.0, 0.125);
	vec2 dy = dFdy(UV) * vec2(1.0, 0.125);
	// Far away the strips would run into each other
	float most = 0.045;
	float size = max(length(dx), length(dy));
	float hold = min(1.0, most / max(size, 1e-6));
	vec3 paint = textureGrad(sheet, at, dx * hold, dy * hold).rgb;
	vec3 surface = textureGrad(sheet_gloss, at, dx * hold, dy * hold).rgb;
	NORMAL_MAP = textureGrad(sheet_bumps, at, dx * hold, dy * hold).rgb;
	NORMAL_MAP_DEPTH = 1.0 - smoothstep(20.0, 70.0, length(VERTEX));
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = color * paint * mix(1.0, 0.7, wetness * step(0.3, facing.y + 0.6));
	ROUGHNESS = surface.g * mix(1.0, wet_gloss, wetness);
	METALLIC = surface.b;
	vec4 sky = vec4(texture(sky_light, (place.xz + facing.xz * 2.0) / 884.0 + 0.5).rgb, 1.0);
	float open = place.y < 15.0 ? mix(sky.r, sky.g, clamp(place.y / 15.0, 0.0, 1.0)) : mix(mix(sky.g, sky.b, clamp((place.y - 15.0) / 30.0, 0.0, 1.0)), 1.0, clamp((place.y - 45.0) / 60.0, 0.0, 1.0));
	AO = surface.r * mix(0.58, 1.0, open);
	AO_LIGHT_AFFECT = 0.12;
}
