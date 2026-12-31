shader_type spatial;
render_mode cull_back;
// Advertising at the crossing and on the roofs, all in one draw (scripts/world/signage.gd). Three kinds: outdoor LED
// walls of lamps in three colours, walls of LCD panels, and printed vinyl with tubes behind it.
// INSTANCE_CUSTOM = number for chance, kind, first advertisement, brightness; the size is the scale of the instance.

const int ADS = 16;
uniform vec3 one[16] : source_color;
uniform vec3 two[16] : source_color;
uniform int pattern[16];
uniform sampler2D words : filter_linear_mipmap_anisotropic, repeat_disable;  // red = letters, green = letters with a rim
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float clock = 0.0;
uniform float power = 1.0;
uniform float night = 0.0;
global uniform float wetness;
global uniform float raining;

const float PITCH = 0.07;  // metres from lamp to lamp of an LED wall
const float SWITCH = 11.0;  // seconds for which an advertisement stays

varying flat vec4 own;
varying flat vec2 size;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	own = INSTANCE_CUSTOM;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
}

vec2 letters(vec2 p, int ad, vec2 dx, vec2 dy) {
	float wide = min(size.x * 0.94, size.y * 1.7);
	vec2 at = p / vec2(wide, wide * 0.5) + 0.5;
	if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) {
		return vec2(0.0);
	}
	vec2 cell = vec2(float(ad % 4), float(ad / 4));
	vec2 scale = vec2(4.0, 8.0) * vec2(wide, wide * 0.5);
	return textureGrad(words, (cell + clamp(at, 0.01, 0.99)) / vec2(4.0, 8.0), dx / scale, dy / scale).rg;
}

vec3 advert(vec2 p, int ad, float t, vec2 dx, vec2 dy) {
	float k;
	int kind = pattern[ad];
	if (kind == 0) {
		k = 0.5 + 0.5 * sin((p.x + p.y) * 0.8 - t * 1.2);
	} else if (kind == 1) {
		k = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(length(p) * 1.5 - t * 1.7));
	} else if (kind == 2) {
		k = smoothstep(0.0, 0.06, fract(p.x * 0.14 + floor(p.y * 0.8) * 0.13 - t * 0.08) - 0.5) * 0.85;
	} else if (kind == 3) {
		k = smoothstep(-0.25, 0.25, sin(atan(p.y, p.x) * 9.0 + t * 0.5)) * smoothstep(0.0, 2.0, length(p));
	} else {  // a town in front of a glowing sky
		float roof = -0.18 * size.y + size.y * 0.3 * hash(vec2(floor(p.x * 1.4 + t * 0.12), 3.0));
		k = p.y < roof ? 0.0 : 1.0 - 0.75 * smoothstep(-0.3, 0.5, p.y / size.y);
	}
	vec3 color = mix(one[ad], two[ad], k);
	color *= 1.0 - 0.45 * smoothstep(0.25, 0.75, length(p / size));  // darker towards the rim
	vec2 text = letters(p, ad, dx, dy);
	color = mix(color, color * 0.18, text.g);
	return mix(color, vec3(1.25, 1.22, 1.16), text.r);
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * size;
	vec2 flip = vec2(1.0, -1.0);
	vec2 dx = dFdx(p) * flip;
	vec2 dy = dFdy(p) * flip;
	float coarse = max(length(dx), length(dy));
	float seed = own.x * 97.0;
	int kind = int(own.y + 0.5);
	bool led = kind == 0;
	bool vinyl = kind == 2;
	float t = clock + seed;
	float turn = vinyl ? 0.0 : floor(t / SWITCH);
	int ad = (int(own.z + 0.5) + int(turn) * 5) % ADS;

	// The picture, in whole lamps where these can be told apart
	float close = led ? 1.0 - smoothstep(0.22, 0.5, coarse / PITCH) : 0.0;
	vec2 q = mix(p, (floor(p / PITCH) + 0.5) * PITCH, step(0.5, close));
	float broken = 0.0;
	if (!vinyl) {  // now and then a row of modules loses the signal for a moment
		float moment = floor(t * 7.0);
		float strip = floor(p.y * 1.3);
		broken = step(0.988, hash(vec2(floor(t * 0.35), seed))) * step(0.6, hash(vec2(strip, moment)));
		q.x += broken * (hash(vec2(moment, strip + 5.0)) - 0.5) * 1.6;
	}
	vec3 color = advert(q * flip, ad, vinyl ? seed : t, dx, dy);
	float wipe = fract(t / SWITCH);
	if (!vinyl && wipe < 0.06) {
		int before = (int(own.z + 0.5) + (int(turn) - 1 + ADS) * 5) % ADS;
		color = mix(advert(q * flip, before, t, dx, dy), color, smoothstep(-0.05, 0.05, wipe / 0.06 * 1.1 - UV.x));
	}

	float shine = 1.0;
	float gloss = 0.35;
	vec3 surface = vec3(0.015);
	if (led) {
		// Modules of one metre age differently; single lamps are dead
		vec2 module = floor(p);
		shine *= 0.9 + 0.2 * hash(module + seed);
		vec2 lamp = floor(p / PITCH);
		shine *= mix(1.0, step(0.004, hash(lamp + seed)), close);
		vec2 f = fract(p / PITCH);
		vec3 across = abs(vec3(f.x) - vec3(0.2, 0.5, 0.8));
		vec3 dots = smoothstep(vec3(0.2), vec3(0.07), sqrt(across * across + (f.y - 0.5) * (f.y - 0.5) * 0.35));
		color *= mix(vec3(1.0), dots * 4.2, close);  // the mean stays the same
		vec2 seam = min(fract(p), 1.0 - fract(p));
		shine *= 1.0 - 0.35 * smoothstep(0.02, 0.0, min(seam.x, seam.y)) * (1.0 - smoothstep(0.01, 0.04, coarse));
		float angle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		shine *= 0.45 + 0.55 * smoothstep(0.0, 0.6, angle);  // lamps shine forwards
		gloss = 0.7;
	} else if (kind == 1) {
		vec2 panel = p / vec2(1.45, 0.82);
		vec2 seam = min(fract(panel), 1.0 - fract(panel)) * vec2(1.45, 0.82);
		shine *= 1.0 - 0.85 * smoothstep(0.016, 0.006, min(seam.x, seam.y)) * (1.0 - smoothstep(0.012, 0.05, coarse));
		shine *= 0.92 + 0.16 * hash(floor(panel) + seed);
		color = mix(color, color * vec3(0.92, 1.0, 1.1), 0.7);
		gloss = 0.12;
	} else {
		// Upright tubes behind the cloth; one of them is worn out
		float tubes = max(3.0, floor(size.x / 1.3));
		float number = floor(UV.x * tubes);
		float tube = 0.5 + 0.5 * cos((fract(UV.x * tubes) - 0.5) * TAU);
		float life = 0.75 + 0.35 * hash(vec2(number, seed));
		if (number == floor(hash(vec2(seed, 4.0)) * tubes)) {
			life *= 0.3 + 0.55 * step(0.35, hash(vec2(floor(t * 11.0), seed))) * step(0.5, hash(vec2(floor(t * 0.4), seed)));
		}
		shine *= (0.55 + 0.45 * tube) * life * (0.65 + 0.35 * smoothstep(0.0, 0.18, min(UV.y, 1.0 - UV.y)));
		surface = color * 0.6;
		shine *= mix(0.12, 0.62, night);  // by day the sun lights the print
		gloss = 0.5;
		NORMAL_MAP = vec3(texture(noise, p * 0.05 + seed).rg * 0.3 + 0.35, 1.0);
		NORMAL_MAP_DEPTH = 0.5;
	}

	// Dirt gathers at the lower rim and runs down from the upper one
	float soot = texture(noise, p * 0.11 + seed).r;
	float runs = texture(noise, vec2(p.x * 0.55 + seed, p.y * 0.018)).r;
	float rim = smoothstep(0.9, 0.0, min(min(p.x + size.x * 0.5, size.x * 0.5 - p.x), p.y + size.y * 0.5));
	float grime = clamp(0.55 * smoothstep(0.45, 0.8, soot) * (0.35 + rim) + 0.5 * smoothstep(0.5, 0.75, runs) * smoothstep(-0.2, 0.5, p.y / size.y) + 0.25 * rim, 0.0, 0.7);
	// Water that runs down bends and dims the light
	float lane = floor(p.x * 9.0);
	float drop = fract(p.y * 0.35 + clock * (0.25 + 0.5 * hash(vec2(lane, seed))) + hash(vec2(lane, 9.0)));
	float streak = smoothstep(0.5, 0.1, abs(fract(p.x * 9.0) - 0.5)) * smoothstep(0.55, 1.0, drop) * step(0.55, hash(vec2(lane, 2.0 + seed))) * (1.0 - smoothstep(0.03, 0.12, coarse));
	float water = streak * max(raining, 0.4 * wetness);
	color = mix(color, vec3(dot(color, vec3(0.33))), 0.25 * grime);
	shine *= (1.0 - grime * 0.6) * (1.0 - 0.45 * water);

	ALBEDO = mix(surface, vec3(0.07, 0.06, 0.05), grime * 0.7);
	ROUGHNESS = mix(mix(gloss, 0.85, grime), 0.1, max(wetness * 0.6, water));
	SPECULAR = 0.5;
	EMISSION = color * shine * own.w * power;
}
