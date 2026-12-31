shader_type spatial;
// Pictures of whole trees for the distance, all in one mesh. The atlas holds eight views of each kind side by
// side (tests/bake/bake.gd). INSTANCE_CUSTOM = middle of the group the real tree belongs to, and
// its kind plus turn: the picture takes over exactly where that group disappears.
render_mode cull_disabled, specular_disabled;
#include "res://assets/shaders/plant.gdshaderinc"

uniform sampler2D pictures : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform vec4 frames = vec4(8.0, 3.0, 0.0, 0.0);
uniform vec4 sizes[4];  // width, height, height of the lower edge
uniform float near_range = 75.0;

varying flat vec2 cell;
varying flat float turn;
varying vec3 shade;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	float wide = length(MODEL_MATRIX[0].xyz);
	float kind = floor(INSTANCE_CUSTOM.w);
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	// The shadow is thrown by a picture that faces the sun
	vec3 to = PROJECTION_MATRIX[3][3] == 1.0 ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz - foot;
	to = normalize(vec3(to.x, 0.0001, to.z));
	turn = atan(MODEL_MATRIX[2].x, MODEL_MATRIX[2].z);
	float angle = atan(to.x, to.z) - turn;
	float frame = mod(floor(angle / TAU * frames.x + 0.5), frames.x);
	vec4 box = sizes[int(kind)];
	vec3 right = vec3(to.z, 0.0, -to.x);
	float show = step(near_range - 0.4, distance(eye, INSTANCE_CUSTOM.xyz));
	vec3 at = right * VERTEX.x * box.x * wide + vec3(0.0, (box.z + VERTEX.y * box.y) * size, 0.0);
	cell = vec2(frame, kind);
	shade = COLOR.rgb;
	VERTEX = foot + at * show;
	NORMAL = to;
	TANGENT = right;
	BINORMAL = vec3(0.0, 1.0, 0.0);
	turn += frame / frames.x * TAU;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * NORMAL);
}

void fragment() {
	vec2 uv = (cell + clamp(UV, 0.004, 0.996)) / frames.xy;
	vec4 leaf = texture(pictures, uv);
	float level = textureQueryLod(pictures, uv).x;
	if (leaf.a * (1.0 + level * 0.3) < 0.42) {
		discard;
	}
	vec3 n = texture(relief, uv).xyz * 2.0 - 1.0;  // as seen from the side of the picture
	float s = sin(turn);
	float c = cos(turn);
	vec3 world = vec3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
	NORMAL = normalize((VIEW_MATRIX * vec4(world, 0.0)).xyz);
	ALBEDO = leaf.rgb * shade;
	ROUGHNESS = 0.8;
}

void light() {
	DIFFUSE_LIGHT += leaf_light(NORMAL, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, 0.55);  // like the real tree near by
}
