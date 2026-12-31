shader_type spatial;
// Walls of the city. One tile of the texture is one window wide and one floor high (tools/build_city.py).
// UV = windows along the wall, floors downwards; UV2 = layer of the texture, number of the building;
// COLOR = the building's colour, alpha = how busy it is at night. Behind the panes are rooms that exist
// only here: the view into them is worked out per pixel.

uniform sampler2DArray walls : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float night = 0.0;
uniform float wet = 0.0;
uniform float awake = 1.0;  // less after midnight
global uniform sampler2D sky_light : filter_linear_mipmap;

const float SHOP = 10.0;  // from this layer on: ground floors

varying flat float layer;
varying flat float house;
varying vec3 place;
varying vec3 facing;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	layer = UV2.x;
	house = UV2.y;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	TANGENT = normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

// What stands on the shelves; every shop has its own range of colours.
vec3 goods(vec3 thing) {
	vec3 own = 0.5 + 0.5 * cos(6.283 * (hash(vec3(floor(house), 3.0, 1.0)) + vec3(0.0, 0.33, 0.67)));
	vec3 any = vec3(hash(thing), hash(thing + 5.0), hash(thing + 8.0));
	vec3 color = mix(vec3(dot(any, vec3(0.33))), any, 0.35);
	return mix(color, own * (0.3 + 0.7 * any.x), 0.3) * (0.35 + 0.55 * hash(thing + 2.0));
}

vec3 room(vec2 p, vec3 view, float depth, vec3 cell, bool shop) {
	vec3 d = vec3(-view.xy, max(view.z, 0.02));
	vec2 side = step(0.0, d.xy);
	vec2 near = (side - p) / (sign(d.xy) * max(abs(d.xy), 1e-3));
	float back = depth / d.z;
	float t = min(min(near.x, near.y), back);
	vec3 q = vec3(p, 0.0) + d * t;
	bool lobby = shop && house < 0.0;
	// 0: shelves, 1: bar or restaurant with dark panels and small lamps
	bool bar = shop && !lobby && hash(vec3(house, 8.0, 2.0)) > 0.6;
	float tone = hash(vec3(house, shop ? 1.0 : cell.y, shop ? 1.0 : cell.x));
	vec3 paint = mix(vec3(0.62, 0.56, 0.46), vec3(0.5, 0.56, 0.6), tone) * (0.65 + 0.5 * hash(vec3(house, 9.1, shop ? 0.0 : cell.x)));
	if (lobby) {
		paint = vec3(0.6, 0.53, 0.42);
	}
	vec3 color = paint;
	if (t == near.y) {
		color = side.y > 0.5 ? vec3(0.62) : (lobby ? vec3(0.4, 0.37, 0.33) : vec3(0.23, 0.17, 0.12));
		if (side.y > 0.5 && shop) {  // rows of lamps in the ceiling
			vec2 lamp = abs(fract(vec2(q.x * 2.0, q.z * 2.5)) - 0.5);
			color += vec3(1.1, 1.0, 0.85) * step(max(lamp.x, lamp.y * 0.6), 0.1);
		}
	} else {
		bool rear = t == back;
		float u = rear ? q.x : q.z * 0.7;
		vec3 thing = vec3(cell.x + (rear ? 0.0 : 3.0 + side.x), cell.y, house);
		if (lobby) {
			// Marble slabs, and doors of lifts
			color *= 0.9 + 0.12 * step(0.02, fract(u * 3.0)) * step(0.02, fract(q.y * 3.0));
			if (rear && abs(fract(u * 2.0) - 0.5) < 0.3 && q.y < 0.62) {
				color = vec3(0.5, 0.4, 0.2) * (0.7 + 0.3 * step(0.02, abs(fract(u * 2.0) - 0.5)));
			}
		} else if (bar) {
			color = mix(vec3(0.2, 0.09, 0.05), vec3(0.32, 0.18, 0.1), step(0.06, fract(u * 5.0))) * (q.y < 0.42 ? 0.7 : 1.2);
			if (rear && q.y > 0.5 && q.y < 0.76 && fract(u * 22.0) > 0.35) {
				color = goods(thing + vec3(floor(u * 22.0), floor(q.y * 8.0), 0.0));  // bottles
			}
		} else if (shop && q.y < 0.74 && fract(q.y * 7.0) > 0.14) {
			float row = floor(q.y * 7.0);
			float many = 9.0 + floor(hash(vec3(row, house, 6.0)) * 12.0);
			vec3 one = thing + vec3(floor(u * many), row, 0.0);
			float high = 0.45 + 0.5 * hash(one + 1.0);
			color = fract(q.y * 7.0) < high && fract(u * many) > 0.1 ? goods(one) : paint * 0.35;
		} else if (!shop && rear) {
			float row = floor(q.y * 2.0);
			vec3 one = cell + vec3(floor(q.x * 3.0), row, 1.0);
			if (row < 0.5 && hash(one) > 0.4 || row > 0.5 && fract(q.x * 3.0) > 0.25 && fract(q.x * 3.0) < 0.75 && q.y < 0.8 && q.y > 0.55) {
				color = mix(vec3(0.16, 0.11, 0.08), vec3(hash(one + 2.0), 0.3, hash(one + 4.0)), 0.4);
			}
		}
	}
	return color * mix(1.0, 0.45, clamp(q.z / depth, 0.0, 1.0));
}

void fragment() {
	vec3 at = vec3(UV, layer);
	vec4 picture = texture(walls, at);
	vec4 shape = texture(relief, at);
	bool shop = layer > SHOP - 0.5;
	vec2 cell = floor(UV);
	vec2 p = fract(UV);
	p.y = 1.0 - p.y;
	float coarse = max(fwidth(UV.x), fwidth(UV.y));
	float close = 1.0 - smoothstep(0.015, 0.05, coarse);
	float single = 1.0 - smoothstep(0.35, 0.9, coarse);
	vec3 id = vec3(cell, house);
	float glass = shape.a;

	vec3 color = picture.rgb * mix(vec3(1.0), COLOR.rgb, picture.a);
	// Streaks and soot that no two buildings share
	vec3 normal = vec3(shape.rg, 1.0);
	float rough = mix(shape.b, shape.b * 0.55, wet * step(0.0, VERTEX.y + 1e4));

	// Who is at home: every room is dark, dim (one lamp, or a television) or bright. Offices light whole floors.
	bool office = layer > 2.5 && layer < 7.5;
	float share = COLOR.a * (shop ? 0.9 : 0.62) * (shop ? 1.0 : awake);
	float chance = hash(id + 1.3);
	float floor_on = hash(vec3(7.0, cell.y, house));
	float busy = share * (office ? mix(0.12, 1.9, step(0.55, floor_on)) : 0.55 + 0.9 * floor_on);
	float state = hash(id + 21.7);
	float level = shop ? 1.0 : (state < 0.42 ? 0.16 + 0.3 * state : 0.75 + 0.6 * (state - 0.42));
	float on = mix(share * (shop ? 1.0 : 0.65), step(chance, busy) * level, single);
	// Lamps at home have 2700 to 3200 K, tubes in offices 5000 to 6000 K
	float cool = office ? step(0.14, hash(vec3(house, 2.0, cell.y))) : (shop ? step(0.62, hash(vec3(house, 2.0, cell.x))) : 0.0);
	vec3 bulb = mix(mix(vec3(1.0, 0.44, 0.13), vec3(1.0, 0.58, 0.26), hash(id + 3.9)), mix(vec3(1.0, 0.86, 0.72), vec3(0.8, 0.9, 1.0), hash(vec3(house, 5.0, cell.y))), cool);
	if (!shop && !office && state < 0.07) {  // television
		float scene = floor(TIME * 1.7 + chance * 50.0);
		bulb = mix(vec3(0.25, 0.45, 1.0), vec3(0.75, 0.7, 0.9), hash(vec3(scene, chance * 40.0, 1.0)));
		on *= mix(1.0, 0.8 + 1.4 * hash(vec3(scene, 2.0, chance * 30.0)), single);
	}

	vec3 inside = vec3(0.32, 0.29, 0.25);
	vec3 view = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
	if (close > 0.0 && glass > 0.05) {
		float blind = shop ? 0.0 : hash(id + 6.1);
		vec3 seen = room(p, view, shop ? 1.6 : 1.1, id, shop);
		float lowered = 1.0 - blind * 0.75;
		if (blind > 0.35 && p.y > lowered) {
			seen = vec3(0.74, 0.7, 0.6) * (0.75 + 0.25 * step(0.35, fract(p.y * 46.0)));
		}
		inside = mix(inside, seen, close);
	}
	float power = shop ? 1.15 : (layer > 4.5 && layer < 5.5 ? 0.45 : 0.75);
	float daytime = shop ? 0.34 : 0.07;
	vec3 shine = inside * bulb * (on * night * power * (0.6 + 0.7 * hash(id + 4.4)) + daytime * (1.0 - night));

	// Every pane hangs a little differently, so each mirrors another piece of sky
	vec2 tilt = (vec2(hash(id + 11.0), hash(id + 17.0)) - 0.5) * 0.05 * close;
	normal.xy += tilt * glass;

	ALBEDO = mix(color, picture.rgb * mix(vec3(1.0), COLOR.rgb, picture.a), glass);
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(rough, 0.05, glass);
	SPECULAR = mix(0.4, 0.95, glass);
	METALLIC = glass * (layer > 4.5 && layer < 5.5 ? 0.55 : 0.12);
	if (layer > 4.5 && layer < 5.5) {
		ALBEDO = mix(ALBEDO, COLOR.rgb, glass * 0.55);
	}
	EMISSION = shine * glass;
	// The light of the sky that the other houses leave over, worked out beforehand for three heights
	vec3 sky = texture(sky_light, (place.xz + facing.xz * 2.0) / 884.0 + 0.5).rgb;
	float open = place.y < 15.0 ? mix(sky.r, sky.g, clamp(place.y / 15.0, 0.0, 1.0)) : mix(mix(sky.g, sky.b, clamp((place.y - 15.0) / 30.0, 0.0, 1.0)), 1.0, clamp((place.y - 45.0) / 60.0, 0.0, 1.0));
	AO = mix(0.58, 1.0, open);
	AO_LIGHT_AFFECT = 0.12;
}
