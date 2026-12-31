shader_type spatial;
// Asphalt, concrete, paving and polished floors. Lies flat, so one projection does what other surfaces
// need three for. Rain leaves a film and puddles; both mirror the street (PlanarMirror) or else the sky.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gloss : filter_linear_mipmap_anisotropic, repeat_enable;  // red: shade, green: roughness
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float scale = 0.5;
uniform float roughness = 1.0;
uniform float depth = 1.0;
uniform float outside = 1.0;  // 0 under a roof: stays dry, no light of the sky
uniform float polish = 0.0;  // how much a dry floor mirrors
uniform float puddles = 1.0;
uniform float along = 0.0;  // how far the land was moved along z

global uniform float wetness;
global uniform float film_roughness;  // of the wet ground between the puddles
global uniform float raining;
global uniform float mirror_power;
global uniform sampler2D mirror_picture : filter_linear;
global uniform sampler2D sky_light : filter_linear_mipmap;

varying vec3 place;
varying vec3 facing;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Rings of one drop per cell
vec2 rings(vec2 p, float time) {
	vec2 cell = floor(p);
	float when = time + hash(cell);
	float age = fract(when);
	vec2 middle = cell + 0.5 + 0.3 * (vec2(hash(cell + floor(when)), hash(cell + floor(when) + 7.7)) - 0.5);
	vec2 d = p - middle;
	float far = length(d);
	float wave = sin((far - age * 0.45) * 60.0) * smoothstep(0.07, 0.0, abs(far - age * 0.45)) * (1.0 - age);
	return d / max(far, 0.001) * wave;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(0.0, 0.0, along);
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 side = vec3(1.0, 0.0, 0.0);
	vec3 down = vec3(0.0, 0.0, 1.0);
	vec2 at = place.xz;
	bool flat_ground = abs(n.y) > 0.5;
	if (!flat_ground) {
		bool x = abs(n.x) > abs(n.z);
		at = x ? place.zy : place.xy;
		side = x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		down = vec3(0.0, 1.0, 0.0);
	}
	vec2 uv = at * scale;
	vec3 color = texture(picture, uv).rgb;
	vec2 bump = (texture(bumps, uv).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * depth;
	vec2 surface = texture(gloss, uv).rg;
	// Large patches hide that the picture repeats
	float broad = texture(noise, place.xz / 47.0).r;
	float mid = texture(noise, place.xz / 11.0 + 0.4).r;
	color *= 0.82 + 0.36 * (broad * 0.6 + mid * 0.4);
	color *= tint * COLOR.rgb;
	float rough = clamp(surface.g * roughness * (0.9 + 0.2 * mid), 0.0, 1.0);

	float wet = wetness * outside;
	float puddle = 0.0;
	if (wet > 0.01) {
		float hollow = texture(noise, place.xz / 26.0 + 0.7).r * 0.55 + mid * 0.25 + texture(noise, place.xz / 3.7).r * 0.2 - surface.r * 0.04;
		float level = mix(0.95, 0.52, wet);
		puddle = flat_ground ? smoothstep(level, level + 0.07, hollow) * puddles : 0.0;
		color *= mix(1.0, 0.52, wet) * mix(1.0, 0.85, puddle);
		rough = mix(rough * film_roughness, 0.03, puddle);
		bump *= 1.0 - puddle * 0.97;
		if (raining > 0.02 && puddle > 0.1) {
			float close = smoothstep(26.0, 6.0, length(VERTEX));
			if (close > 0.0) {
				bump += (rings(place.xz * 4.0, TIME * 1.3) + rings(place.xz * 5.3 + 3.1, TIME * 1.1)) * 0.35 * close * puddle * raining;
			}
		}
	}
	vec3 bent = normalize(side * bump.x + down * bump.y + n);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);

	// The light of the sky that the houses leave over, worked out beforehand
	float sky = mix(1.0, mix(0.58, 1.0, texture(sky_light, place.xz / 884.0 + 0.5).r), outside);
	AO = mix(1.0, surface.r, 0.8 * (1.0 - puddle)) * sky;
	AO_LIGHT_AFFECT = 0.12;

	float shine = max(polish, max(puddle, wet * 0.55)) * mirror_power;
	if (flat_ground && shine > 0.01) {
		// Rough ground smears the picture, mostly up and down
		vec2 pixel = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y);
		vec2 shift = (VIEW_MATRIX * vec4(bent - n, 0.0)).xy * vec2(-0.09, 0.14);
		float blur = clamp(rough, 0.0, 0.5) * 0.09;
		float turn = hash(FRAGCOORD.xy) - 0.5;
		vec3 seen = vec3(0.0);
		for (int i = -2; i <= 2; i++) {
			float step_at = float(i) + turn;
			seen += min(textureLod(mirror_picture, pixel + shift + vec2(hash(FRAGCOORD.yx + float(i)) - 0.5, step_at) * vec2(blur * 0.5, blur * 0.5), 0.0).rgb, vec3(6.0));
		}
		RADIANCE = vec4(seen / 5.0, shine);
		if (outside < 0.5) {
			// Under a roof a reflection probe would win over RADIANCE
			float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
			EMISSION = seen / 5.0 * (0.04 + 0.6 * grazing) * shine;
		}
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = mix(mix(0.5, 0.6, wet), 0.5, puddle);  // water; its mirror grows at a flat angle
}
