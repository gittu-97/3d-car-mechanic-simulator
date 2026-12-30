shader_type canvas_item;
// One tile of a picture of the whole upper sky: clouds between 1.4 and 3 km, followed along the line of sight.
// pass 0: how much light of the morning, noon and evening sun reaches the eye; pass 1: cover, sky light.
uniform vec4 tile;  // offset and size in the picture, 0..1
uniform int pass_index = 0;
uniform float cover = 0.4;  // results are weighted with the cover, so thin edges need no colour of their own
uniform float seed = 0.0;
const float EARTH = 6371.0;
const float LOW = 1.4;
const float HIGH = 3.0;
const int STEPS = 72;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float density(vec3 p, bool fine) {
	float high = clamp((length(p + vec3(0.0, EARTH, 0.0)) - EARTH - LOW) / (HIGH - LOW), 0.0, 1.0);
	vec3 q = p * vec3(0.8, 1.3, 0.8) + seed;
	float base = value(q) * 0.5 + value(q * 2.03 + 7.1) * 0.27 + value(q * 4.1 + 3.7) * 0.15 + value(q * 8.3 + 1.3) * 0.08;
	// Flat below, round above
	float form = smoothstep(0.0, 0.08, high) * smoothstep(1.0, mix(0.25, 0.7, cover), high);
	float d = base * mix(0.75, 1.0, form) - mix(0.615, 0.22, pow(smoothstep(0.4, 1.0, cover), 2.6));
	d = d * form;
	if (d > 0.0 && fine) {
		d -= (value(q * 17.0) * 0.6 + value(q * 37.0) * 0.4) * 0.05 * (1.0 - cover * 0.6);
	}
	return max(d, 0.0) * mix(20.0, 3.2, smoothstep(0.6, 1.0, cover));
}

float beam(vec3 p, vec3 sun) {
	float sum = 0.0;
	float step_size = 0.07;
	float far = 0.0;
	for (int i = 0; i < 6; i++) {
		far += step_size;
		sum += density(p + sun * far, i < 3) * step_size;
		step_size *= 1.7;
	}
	// Light that was scattered many times gets further than the direct beam
	return exp(-sum * 1.5) * 0.75 + exp(-sum * 0.32) * 0.25;
}

float shell(vec3 d, float high) {
	float b = d.y * EARTH;
	return -b + sqrt(b * b + 2.0 * EARTH * high + high * high);
}

void fragment() {
	vec2 uv = tile.xy + UV * tile.zw;
	float up = (1.0 - uv.y) * (1.0 - uv.y);
	up = max(up, 0.0004);
	float turn = uv.x * TAU;
	vec3 d = vec3(sin(turn) * sqrt(1.0 - up * up), up, cos(turn) * sqrt(1.0 - up * up));
	float from = shell(d, LOW);
	float to = min(shell(d, HIGH), from + 14.0);
	float dt = (to - from) / float(STEPS);
	float t = from + dt * hash(vec3(uv * 4096.0, 1.0));
	float through = 1.0;
	vec3 lit = vec3(0.0);
	float ambient = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = d * t;
		float thick = density(p, true);
		if (thick > 0.001) {
			float stop = 1.0 - exp(-thick * dt * 2.2);
			if (pass_index == 0) {
				lit += through * stop * vec3(beam(p, normalize(vec3(0.93, 0.34, 0.15))), beam(p, normalize(vec3(0.0, 0.74, 0.67))), beam(p, normalize(vec3(-0.93, 0.34, 0.15))));
			} else {
				float high = clamp((p.y + dot(p.xz, p.xz) / (2.0 * EARTH) - LOW) / (HIGH - LOW), 0.0, 1.0);
				ambient += through * stop * mix(0.45, 1.0, high);
			}
			through *= 1.0 - stop;
			if (through < 0.01) {
				break;
			}
		}
		t += dt;
	}
	float shown = 1.0 - through;
	COLOR = pass_index == 0 ? vec4(lit, 1.0) : vec4(shown, ambient, 0.0, 1.0);
}
