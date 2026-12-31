shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// A pothole on a flat card: the view follows the ray down into the heights of RoadRelief.pictures(), so the hole
// is really deep and its rim hides the bottom. Around it the cracks fade into the asphalt of the street.
// INSTANCE_CUSTOM = depth in metres, shape, water, own number.

uniform sampler2DArray shapes : filter_linear_mipmap, repeat_disable;  // red: depth, green: cracks, blue: grit
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

global uniform float wetness;
global uniform float mirror_power;
global uniform sampler2D mirror_picture : filter_linear;
global uniform float film_roughness;
global uniform float raining;
global uniform vec3 sun_way;
global uniform sampler2D sky_light : filter_linear_mipmap;

const float STONES = 1.7;  // metres of one picture of gravel

varying flat vec4 own;
varying vec3 place;
varying flat vec2 right;  // from metres to the picture
varying flat vec2 down;

void vertex() {
	own = INSTANCE_CUSTOM;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 a = MODEL_MATRIX[0].xz;
	vec2 b = MODEL_MATRIX[2].xz;
	right = a / dot(a, a);
	down = b / dot(b, b);
}

vec2 to_picture(vec2 way) {
	return vec2(dot(way, right), dot(way, down));
}

void fragment() {
	float layer = own.y;
	float depth = own.x;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	float away = length(VERTEX);
	vec2 slide = look.xz / max(-look.y, 0.09);  // metres sideways per metre down
	float near = smoothstep(32.0, 20.0, away);
	vec2 uv = UV;
	float sunk = 0.0;
	if (near > 0.0) {
		const int STEPS = 14;
		vec2 run = to_picture(slide) * depth;
		float before = 0.0;
		float bottom_before = textureGrad(shapes, vec3(UV, layer), dx, dy).r;
		sunk = 1.0;
		for (int i = 1; i <= STEPS; i++) {
			float t = float(i) / float(STEPS);
			float bottom = textureGrad(shapes, vec3(UV + run * t, layer), dx, dy).r;
			if (bottom <= t) {
				float a = bottom_before - before;
				float b = t - bottom;
				sunk = mix(before, t, clamp(a / max(a + b, 1e-4), 0.0, 1.0));
				break;
			}
			before = t;
			bottom_before = bottom;
		}
		sunk *= near;
		uv = UV + run * sunk;
	}
	vec3 here = textureGrad(shapes, vec3(uv, layer), dx, dy).rgb;
	float hole = here.r;
	vec2 at = place.xz + slide * sunk * depth;

	// Water stands level in the deepest part
	float fill = clamp(own.z * 0.5 + wetness * 0.75, 0.0, 0.88);
	float level = 1.0 - fill;  // share of the depth at which it begins
	float under = (hole - level) * step(0.01, fill);
	float water = smoothstep(0.0, 0.05, under);
	if (water > 0.0 && near > 0.0) {
		at = mix(at, place.xz + slide * level * depth, 0.6);
	}

	// Broken asphalt at the edges, dark gravel below
	vec3 stones = textureGrad(gravel, at / STONES, dFdx(place.xz) / STONES, dFdy(place.xz) / STONES).rgb;
	vec3 broken = textureGrad(asphalt, at / 0.9, dFdx(place.xz) / 0.9, dFdy(place.xz) / 0.9).rgb;
	vec3 color = mix(broken * 0.5, stones * vec3(0.4, 0.37, 0.33), smoothstep(0.42, 0.68, hole));
	float dirt = texture(noise, at * 0.9 + own.w).r;
	color *= (0.55 + 0.9 * here.b) * (0.6 + 0.8 * dirt);
	// The picture is coarse; its middle values make a sharp line
	float line = smoothstep(0.52, 0.72, here.g + (texture(noise, at * 5.0).r - 0.5) * 0.35);
	float crack = mix(here.g * 0.7, line, near) * (1.0 - smoothstep(0.02, 0.12, hole));
	color = mix(color, broken * 0.14, crack);
	float inside = smoothstep(0.02, 0.1, hole);

	// The slope of the hole
	const float PIXEL = 1.0 / 96.0;
	float hx = textureGrad(shapes, vec3(uv + vec2(PIXEL, 0.0), layer), dx, dy).r - textureGrad(shapes, vec3(uv - vec2(PIXEL, 0.0), layer), dx, dy).r;
	float hy = textureGrad(shapes, vec3(uv + vec2(0.0, PIXEL), layer), dx, dy).r - textureGrad(shapes, vec3(uv - vec2(0.0, PIXEL), layer), dx, dy).r;
	vec2 slope = (right * hx + down * hy) * depth / (2.0 * PIXEL);
	vec2 rubble = (textureGrad(gravel_bumps, at / STONES, dFdx(place.xz) / STONES, dFdy(place.xz) / STONES).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * inside * 2.0;
	vec3 bent = normalize(vec3(clamp(slope, -1.6, 1.6) + rubble, 1.0).xzy);

	// The rim keeps the sun out
	float lit = 1.0;
	if (sun_way.y > 0.03 && near > 0.0 && hole > 0.03) {
		vec2 to_sun = to_picture(sun_way.xz / sun_way.y) * depth * hole;
		for (int i = 1; i <= 4; i++) {
			float t = float(i) / 4.0;
			float ground = textureLod(shapes, vec3(uv + to_sun * t, layer), 0.0).r;
			lit = min(lit, 1.0 - smoothstep(0.02, 0.16, hole * (1.0 - t) - ground));
		}
	}
	float rough = 0.95;
	color *= mix(1.0, 0.55, max(wetness, water));
	rough = mix(rough, rough * film_roughness, wetness);
	if (water > 0.0) {
		vec3 mud = vec3(0.045, 0.036, 0.026);
		color = mix(color, mud, water * clamp(under * depth * 22.0 + 0.25, 0.0, 0.85));
		rough = mix(rough, 0.03, water);
		vec2 ripple = (textureLod(noise, at * 1.7 + TIME * 0.09, 0.0).rg - textureLod(noise, at * 1.7 - TIME * 0.07 + 0.3, 0.0).rg) * (0.02 + 0.07 * raining);
		bent = normalize(mix(bent, normalize(vec3(ripple.x, 1.0, ripple.y - 0.001)), water));
		lit = mix(lit, max(lit, 0.6), water);
		if (mirror_power * water > 0.01) {
			RADIANCE = vec4(min(textureLod(mirror_picture, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + ripple * 0.4, 0.0).rgb, vec3(6.0)), mirror_power * water);
		}
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.5, water);
	float sky = mix(0.58, 1.0, texture(sky_light, place.xz / 884.0 + 0.5).r);
	AO = sky * mix(1.0, 0.55, hole * (1.0 - water)) * mix(0.3, 1.0, lit);
	AO_LIGHT_AFFECT = 1.0 - smoothstep(0.6, 1.0, lit) * 0.9;
	ALPHA = max(inside, crack * 0.85);
}
