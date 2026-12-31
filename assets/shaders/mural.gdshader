shader_type spatial;
// Advertisements painted on brick long ago (scripts/world/signage.gd). Every joint and every edge of the wall below shows,
// since this reads the same picture and relief as building.gdshader and only lays paint over it, thinner in the joints.
// COLOR = colour of the bricks, alpha = page; INSTANCE_CUSTOM = first window and floor of the wall's texture, and how many
// of them fit into a metre.

uniform sampler2DArray walls : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray ink : filter_linear_mipmap_anisotropic, repeat_disable;
const int MOST = 40;
uniform vec3 head[MOST] : source_color;
uniform vec3 fine[MOST] : source_color;
uniform vec3 box[MOST] : source_color;
uniform vec3 on_box[MOST] : source_color;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float wet = 0.0;
global uniform sampler2D sky_light : filter_linear_mipmap;

const float BLANK = 9.0;  // CityMesh.Wall
const float REACH = 20.0 / 2048.0;

varying flat vec4 wall;
varying flat vec2 size;
varying flat int page;
varying flat float seed;
varying vec3 place;
varying vec3 facing;

void vertex() {
	wall = INSTANCE_CUSTOM;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	page = int(COLOR.a + 0.5);
	seed = fract(MODEL_MATRIX[3].x * 0.137 + MODEL_MATRIX[3].z * 0.291);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 p = UV * size;  // metres from the upper left corner
	vec3 at = vec3(wall.xy + p * wall.zw, BLANK);
	vec4 picture = texture(walls, at);
	vec4 shape = texture(relief, at);
	vec3 brick = picture.rgb * mix(vec3(1.0), COLOR.rgb, picture.a);

	vec3 d = texture(ink, vec3(UV, float(page))).rgb;
	float shorter = min(size.x, size.y);
	float worn = texture(noise, p * 0.9 + seed).r;  // brushes leave no perfect edge
	float soft = 0.5 * (length(dFdx(p)) + length(dFdy(p)));
	float edge = clamp((soft * 0.35 + 0.006) / (REACH * shorter), 0.004, 0.5);
	d += (worn - 0.5) * 0.006 / (REACH * shorter);
	vec3 paint = texture(art, vec3(UV, float(page))).rgb;
	float plate = smoothstep(0.5 - edge, 0.5 + edge, d.b);
	float letters = max(smoothstep(0.5 - edge, 0.5 + edge, d.r), smoothstep(0.5 - edge, 0.5 + edge, d.g));
	paint = mix(paint, box[page], plate);
	paint = mix(paint, head[page], smoothstep(0.5 - edge, 0.5 + edge, d.r));
	paint = mix(paint, mix(fine[page], on_box[page], plate), smoothstep(0.5 - edge, 0.5 + edge, d.g));

	// Sun and rain took the thin ground first, then the joints, then patches; letters were painted twice
	float patches = texture(noise, p * 0.075 + seed * 7.0).r * 0.65 + texture(noise, p * 0.31 + seed * 3.0).r * 0.35;
	float runs = texture(noise, vec2(p.x * 0.45 + seed, p.y * 0.02)).r;
	float grain = texture(noise, p * 2.7).r;
	float cover = mix(0.8, 0.92, letters);
	cover *= mix(0.45, 1.0, picture.a);  // joints lie deeper
	cover *= 1.0 - 0.85 * smoothstep(0.58, 0.76, patches + (grain - 0.5) * 0.25 - 0.05 * letters);
	cover *= 1.0 - 0.35 * smoothstep(0.52, 0.75, runs) * (1.0 - UV.y * 0.6);
	vec2 near = min(p, size - p);
	cover *= smoothstep(0.0, 0.35, min(near.x, near.y) - 0.3 * patches + 0.05);
	paint = mix(paint, vec3(dot(paint, vec3(0.3, 0.5, 0.2))) * vec3(1.05, 1.0, 0.9), 0.22) * 0.9;  // bleached
	paint *= 0.55 + 0.45 * smoothstep(0.0, 0.5, dot(picture.rgb, vec3(0.6))) + 0.12 * (grain - 0.5);
	vec3 color = mix(brick, paint, cover);
	// Soot runs down over paint and brick alike
	color *= 1.0 - 0.3 * smoothstep(0.5, 0.8, runs) * smoothstep(1.0, 0.1, UV.y);

	ALBEDO = color;
	NORMAL_MAP = vec3(shape.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	float rough = mix(shape.b, shape.b * 0.85, cover);
	ROUGHNESS = mix(rough, shape.b * 0.55, wet);
	SPECULAR = 0.4;
	vec3 sky = texture(sky_light, (place.xz + facing.xz * 2.0) / 884.0 + 0.5).rgb;
	float open = place.y < 15.0 ? mix(sky.r, sky.g, clamp(place.y / 15.0, 0.0, 1.0)) : mix(mix(sky.g, sky.b, clamp((place.y - 15.0) / 30.0, 0.0, 1.0)), 1.0, clamp((place.y - 45.0) / 60.0, 0.0, 1.0));
	AO = mix(0.58, 1.0, open);
	AO_LIGHT_AFFECT = 0.12;
}
