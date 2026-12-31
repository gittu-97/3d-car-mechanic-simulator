shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Smoke, steam and dust. Each particle is a flat card that is shaded like a ball of vapour: it has a lit and a
// shaded side, glows at the rim against the sun, fades where it meets a wall, and dissolves from its thin places.
// Vertex colour = colour and density over its life. INSTANCE_CUSTOM.x = angle, .y = age 0..1 (particles).

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_picture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float soft = 0.6;  // metres over which it fades in front of things
uniform float erosion = 0.75;  // how ragged it gets while it dissolves
uniform float forward = 1.0;  // steam lets more sunlight through than soot
global uniform vec3 sun_way;  // towards the sun or moon
global uniform vec3 sun_light;
global uniform vec3 sky_shine;

varying float age;
varying float own;
varying vec2 lit_from;
varying float toward_eye;
varying float against;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	age = INSTANCE_CUSTOM.y;
	own = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float angle = INSTANCE_CUSTOM.x + own * TAU + age * (own - 0.5) * 1.6;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 at = middle + vec3(turn * VERTEX.xy, 0.0) * size;
	vec3 sun = (VIEW_MATRIX * vec4(sun_way, 0.0)).xyz;
	lit_from = sun.xy * turn;  // seen from the turned card
	toward_eye = sun.z;
	against = max(dot(normalize(middle), sun), 0.0);
	VERTEX = at;
	NORMAL = vec3(0.0, 0.0, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
}

float density(vec2 p) {
	float r = length(p) * 2.0;
	vec2 flow = p * 0.42 + own * 7.0;
	vec2 curl = textureLod(noise, flow * 0.6 + age * 0.12, 0.0).rr - 0.5;
	float lumps = textureLod(noise, flow + curl * 0.25 - vec2(0.0, age * 0.2), 0.0).r * 0.62 + textureLod(noise, flow * 2.7 - curl * 0.3, 0.0).r * 0.38;
	float body = smoothstep(1.0, 0.15, r + (0.5 - lumps) * 0.9);
	float gone = mix(0.12, 0.72, age) * erosion;  // the thin places go first
	return body * smoothstep(gone, gone + 0.3, lumps + body * 0.25);
}

void fragment() {
	vec2 p = UV - 0.5;
	p.y = -p.y;
	float here = density(p);
	if (here < 0.004) {
		discard;
	}
	// Vapour between this point and the sun keeps light away
	float before = density(p + lit_from * 0.13) * 0.65 + density(p + lit_from * 0.27) * 0.35;
	float shade = exp(-before * 1.9);
	vec2 q = p * 2.0;
	vec3 ball = vec3(q, sqrt(max(1.0 - dot(q, q), 0.0)));
	float side = 0.55 + 0.45 * dot(ball, normalize(vec3(lit_from, toward_eye) + 1e-4));
	float phase = 0.55 + forward * (pow(against, 4.0) * 0.8 + pow(against, 24.0) * 2.6 * (1.0 - here));
	vec3 light = sun_light * shade * side * phase + sky_shine * mix(0.75, 1.1, ball.y * 0.5 + 0.5);
	ALBEDO = COLOR.rgb * light;
	// With MSAA some rows of the depth picture come out empty (seen on an RX 6600 XT, blocks of four): the nearest
	// answer of the rows around counts, and the ground, which is flat everywhere, needs no picture at all
	float raw = 0.0;
	for (float k = -4.0; k < 4.5; k += 2.0) {
		raw = max(raw, textureLod(depth_picture, SCREEN_UV + vec2(0.0, k / VIEWPORT_SIZE.y), 0.0).r);
	}
	float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float room = VERTEX.z - behind.z / behind.w;
	ALPHA = clamp(COLOR.a * here * smoothstep(0.02, soft + 0.02, height) * smoothstep(0.0, soft, room) * smoothstep(0.3, 1.4, -VERTEX.z), 0.0, 1.0);
}
