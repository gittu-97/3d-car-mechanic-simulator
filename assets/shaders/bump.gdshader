shader_type spatial;
// Speed bump: rubber on asphalt with worn yellow and white stripes, darker where the tires run.
// In the model x lies across the road, z along it; both in metres.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gloss : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float lane = 2.25;  // metres from the middle of the road to the middle of a lane

global uniform float wetness;
global uniform float film_roughness;
global uniform sampler2D sky_light : filter_linear_mipmap;

varying vec3 own;
varying vec3 place;
varying vec3 across;
varying vec3 along;

void vertex() {
	own = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across = normalize(MODEL_MATRIX[0].xyz);
	along = normalize(MODEL_MATRIX[2].xyz);
}

void fragment() {
	vec2 at = own.xz;
	vec2 uv = place.xz * 1.1;
	vec3 base = texture(picture, uv).rgb * vec3(0.34, 0.34, 0.36);
	vec2 bump = (texture(bumps, uv).xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	vec2 surface = texture(gloss, uv).rg;
	// Joints between the pieces it is made of
	float joint = abs(fract(at.x / 0.9 + 0.5) - 0.5) * 0.9;
	float gap = 1.0 - smoothstep(0.004, 0.010, joint);

	// Slanted stripes that point away from the middle of the road: yellow, dark, white, dark
	float s = (abs(at.x) + at.y * 0.8) / 0.34;
	float soft = max(fwidth(s), 0.02);
	float f = abs(fract(s) - 0.5);
	float stripe = smoothstep(0.25 + soft, 0.25 - soft, f) ;
	float white = step(0.5, fract(floor(s) * 0.5));
	vec3 paint = mix(vec3(0.72, 0.43, 0.035), vec3(0.66, 0.65, 0.6), white);

	// Paint wears off in the wheel tracks and on the crown, and in flakes everywhere
	float track = exp(-pow((abs(abs(at.x) - lane) - 0.72) / 0.2, 2.0));
	float flakes = texture(noise, place.xz * 0.55).r * 0.6 + texture(noise, place.xz * 2.3 + 0.4).r * 0.4;
	float grain = surface.r;
	float crown = 1.0 - smoothstep(0.05, 0.3, abs(at.y));
	float worn = smoothstep(0.58, 0.44, flakes + 0.1 - track * 0.13 - crown * 0.04 + (grain - 0.7) * 0.35);
	stripe *= 1.0 - worn * 0.9;
	vec3 color = mix(base, paint * (0.75 + 0.35 * grain), stripe);
	// Rubber left by tires: streaks along the road
	float streak = texture(noise, vec2(at.x * 1.9 + place.x * 0.013, at.y * 0.1 + place.z * 0.017)).r * 0.55 + texture(noise, vec2(at.x * 5.0, at.y * 0.16 + place.x * 0.01)).r * 0.45;
	color *= 1.0 - 0.8 * smoothstep(0.02, 0.7, track) * smoothstep(0.4, 0.56, streak);
	color *= 0.78 + 0.44 * texture(noise, place.xz * 0.9 + 0.2).r;  // dirt
	// Dust in the foot of the slope
	float foot = smoothstep(0.36, 0.49, abs(at.y));
	color = mix(color, vec3(0.13, 0.12, 0.105), foot * 0.55);
	color *= 1.0 - gap * 0.75;

	float rough = clamp(surface.g * mix(0.92, 0.72, stripe) - track * 0.12, 0.3, 1.0);
	color *= mix(1.0, 0.55, wetness);
	rough = mix(rough, rough * film_roughness * 0.8, wetness);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(bump.x, 0.0, bump.y) * 0.8 * (1.0 - wetness * 0.5)), 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = rough;
	AO = surface.r * mix(0.58, 1.0, texture(sky_light, place.xz / 884.0 + 0.5).r);
	AO_LIGHT_AFFECT = 0.12;
}
