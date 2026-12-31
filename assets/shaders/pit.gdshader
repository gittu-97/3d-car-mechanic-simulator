shader_type spatial;
// The shaft under a grate, on a flat card: the view goes on to the wall or the floor of a box below the road.
// COLOR.rg = size in metres, COLOR.b = 1 for round openings. The card lies along the axes of the world.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float depth = 0.75;  // metres

global uniform float wetness;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 size = COLOR.rg;
	vec2 p = (UV - 0.5) * size;
	if (COLOR.b > 0.5 && length(UV - 0.5) > 0.5) {
		discard;
	}
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	look.y = min(look.y, -0.02);
	vec2 wall = (sign(look.xz) * size * 0.5 - p) / (look.xz + sign(look.xz) * 1e-5);
	float t = min(min(wall.x, wall.y), depth / -look.y);
	vec3 at = vec3(p.x, 0.0, p.y) + look * t;
	bool floor_hit = -at.y > depth - 0.002;
	float grime = textureLod(noise, floor_hit ? at.xz + place.xz * 0.1 : vec2(at.x + at.z, at.y) * 0.7 + place.xz * 0.05, 0.0).r;
	float courses = floor_hit ? 1.0 : smoothstep(0.0, 0.12, abs(fract(at.y / 0.11) - 0.5) * 2.0 - 0.08);
	vec3 color = vec3(0.15, 0.13, 0.11) * (0.4 + grime) * (0.5 + 0.5 * courses);
	color *= COLOR.b > 0.5 ? 0.12 : 0.8;
	color *= exp(at.y * 5.5);  // light is lost on the way down
	ALBEDO = color * mix(1.0, 0.7, wetness);
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	AO = 0.5;
	AO_LIGHT_AFFECT = 0.5;
}
