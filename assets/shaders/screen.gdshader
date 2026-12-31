shader_type spatial;
render_mode cull_back;
// Advertising at the crossing and on the roofs, all in one draw (scripts/world/signage.gd). Three kinds: outdoor LED
// walls of lamps in three colours, walls of LCD panels, and printed vinyl with lamps on goosenecks above it.
// INSTANCE_CUSTOM = number for chance, kind + 4 * shape, first advertisement of this shape, brightness; the size is the
// scale of the instance. An advertisement is a picture and, apart from it, the distances to the edges of its letters.

const int MOST = 40;
uniform sampler2DArray art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray ink : filter_linear_mipmap_anisotropic, repeat_disable;  // red = headline, green = small letters, blue = boxes
uniform vec3 head[MOST] : source_color;
uniform vec3 fine[MOST] : source_color;
uniform vec3 box[MOST] : source_color;
uniform vec3 on_box[MOST] : source_color;
uniform ivec2 pages[5];  // first picture, number of pictures for each shape
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float clock = 0.0;
uniform float power = 1.0;
uniform float night = 0.0;
global uniform float wetness;
global uniform float raining;

const float PITCH = 0.04;  // metres from lamp to lamp of an LED wall
const float SWITCH = 11.0;  // seconds for which an advertisement stays
const float REACH = 20.0 / 2048.0;  // of the letters' distances, as share of the shorter side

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

// `p` in metres from the middle, downwards; `soft` is the size of a pixel in metres
vec3 advert(vec2 p, int page, float t, vec2 dx, vec2 dy, float soft, bool moves) {
	vec2 at = p / size + 0.5;
	vec2 gx = dx / size;
	vec2 gy = dy / size;
	float zoom = moves ? 1.0 - 0.03 * (0.5 - 0.5 * cos(t * 0.4)) : 1.0;  // the picture breathes behind its letters
	vec3 color = textureGrad(art, vec3((at - 0.5) * zoom + 0.5, float(page)), gx, gy).rgb;
	vec3 d = textureGrad(ink, vec3(at, float(page)), gx, gy).rgb;
	float shorter = min(size.x, size.y);
	float edge = clamp(soft * 0.35 / (REACH * shorter), 0.004, 0.5);
	float shadow = textureGrad(ink, vec3(at - vec2(0.004, 0.006) * shorter / size, float(page)), gx, gy).r;
	color *= 1.0 - 0.45 * smoothstep(0.15, 0.75, shadow);
	float plate = smoothstep(0.5 - edge, 0.5 + edge, d.b);
	color = mix(color, box[page], plate);
	color = mix(color, head[page], smoothstep(0.5 - edge, 0.5 + edge, d.r));
	return mix(color, mix(fine[page], on_box[page], plate), smoothstep(0.5 - edge, 0.5 + edge, d.g));
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * size;
	vec2 flip = vec2(1.0, -1.0);
	vec2 dx = dFdx(p) * flip;
	vec2 dy = dFdy(p) * flip;
	float coarse = max(length(dx), length(dy));
	float soft = 0.5 * (length(dx) + length(dy));
	float seed = own.x * 97.0;
	int look = int(own.y + 0.5);
	int kind = look % 4;
	ivec2 book = pages[look / 4];
	bool led = kind == 0;
	bool vinyl = kind == 2;
	float t = clock + seed;
	float turn = vinyl ? 0.0 : floor(clock / SWITCH + own.x);  // neighbours change at about the same time and never show the same for long
	int page = book.x + (int(own.z + 0.5) + int(turn) * 5) % book.y;

	// The picture, in whole lamps where these can be told apart
	float close = led ? 1.0 - smoothstep(0.22, 0.5, coarse / PITCH) : 0.0;
	vec2 q = mix(p, (floor(p / PITCH) + 0.5) * PITCH, step(0.5, close));
	if (!vinyl) {  // now and then a row of modules loses the signal for a moment
		float moment = floor(t * 7.0);
		float strip = floor(p.y * 1.3);
		float broken = step(0.988, hash(vec2(floor(t * 0.35), seed))) * step(0.6, hash(vec2(strip, moment)));
		q.x += broken * (hash(vec2(moment, strip + 5.0)) - 0.5) * 1.6;
	}
	vec3 color = advert(q * flip, page, t, dx, dy, soft, !vinyl);
	float wipe = fract(clock / SWITCH + own.x);
	if (!vinyl && wipe < 0.06) {
		int before = book.x + (int(own.z + 0.5) + max(int(turn) - 1, 0) * 5) % book.y;
		color = mix(advert(q * flip, before, t, dx, dy, soft, true), color, smoothstep(-0.05, 0.05, wipe / 0.06 * 1.1 - UV.x));
	}

	float shine = 1.0;
	float gloss = 0.35;
	vec3 surface = vec3(0.015);
	if (led) {
		// Modules of one metre age differently; single lamps are dead
		vec2 module = floor(p);
		shine *= 0.93 + 0.14 * hash(module + seed);
		vec2 lamp = floor(p / PITCH);
		shine *= mix(1.0, step(0.002, hash(lamp + seed)), close);
		vec2 f = fract(p / PITCH);
		vec3 across = abs(vec3(f.x) - vec3(0.2, 0.5, 0.8));
		vec3 dots = smoothstep(vec3(0.2), vec3(0.07), sqrt(across * across + (f.y - 0.5) * (f.y - 0.5) * 0.35));
		color *= mix(vec3(1.0), dots * 4.2, close);  // the mean stays the same
		vec2 seam = min(fract(p), 1.0 - fract(p));
		shine *= 1.0 - 0.25 * smoothstep(0.015, 0.0, min(seam.x, seam.y)) * (1.0 - smoothstep(0.01, 0.04, coarse));
		float angle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		shine *= 0.45 + 0.55 * smoothstep(0.0, 0.6, angle);  // lamps shine forwards
		gloss = 0.7;
	} else if (kind == 1) {
		vec2 panel = p / vec2(1.45, 0.82);
		vec2 seam = min(fract(panel), 1.0 - fract(panel)) * vec2(1.45, 0.82);
		shine *= 1.0 - 0.7 * smoothstep(0.01, 0.003, min(seam.x, seam.y)) * (1.0 - smoothstep(0.012, 0.05, coarse));
		shine *= 0.95 + 0.1 * hash(floor(panel) + seed);
		color = mix(color, color * vec3(0.92, 1.0, 1.1), 0.7);
		gloss = 0.12;
	} else {
		// Each lamp above the print throws a cone down on it; one of them is worn out
		float lamps = max(2.0, round(size.x / 2.2));
		float pool = 0.0;
		for (float i = -1.0; i <= 1.0; i += 1.0) {
			float number = floor(UV.x * lamps) + i;
			if (number < 0.0 || number >= lamps) {
				continue;
			}
			float life = 0.8 + 0.3 * hash(vec2(number, seed));
			if (number == floor(hash(vec2(seed, 4.0)) * lamps) && fract(seed) < 0.4) {
				life *= 0.15 + 0.75 * step(0.35, hash(vec2(floor(t * 11.0), seed))) * step(0.4, hash(vec2(floor(t * 0.4), seed)));
			}
			float side = (UV.x * lamps - number - 0.5) / (0.42 + 0.5 * UV.y);
			pool += life * exp(-side * side);
		}
		pool *= smoothstep(-0.05, 0.12, UV.y) * mix(1.15, 0.35, UV.y);
		color *= 0.92;
		surface = color * 0.8;
		shine *= night * 0.75 * pool;  // by day the sun lights the print
		color *= vec3(1.0, 0.9, 0.74);
		gloss = 0.45;
		vec2 fold = texture(noise, p * vec2(0.09, 0.035) + seed).rg;
		NORMAL_MAP = vec3(fold * 0.3 + 0.35, 1.0);
		NORMAL_MAP_DEPTH = 0.5;
	}

	// Dirt gathers at the lower rim and runs down from the upper one
	float soot = texture(noise, p * 0.11 + seed).r;
	float runs = texture(noise, vec2(p.x * 0.55 + seed, p.y * 0.018)).r;
	float rim = smoothstep(0.9, 0.0, min(min(p.x + size.x * 0.5, size.x * 0.5 - p.x), p.y + size.y * 0.5));
	float grime = clamp(0.4 * smoothstep(0.45, 0.8, soot) * (0.25 + rim) + 0.4 * smoothstep(0.5, 0.75, runs) * smoothstep(-0.2, 0.5, p.y / size.y) + 0.2 * rim, 0.0, 0.6);
	grime *= vinyl ? 1.0 : 0.6;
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
