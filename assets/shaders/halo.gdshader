shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, fog_disabled, depth_draw_never;
// Soft glow of the air around a lamp. Faces the camera; larger and stronger in haze. All lamps in one draw.
uniform float strength = 0.0;
uniform float haze = 0.0;

void vertex() {
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz) * (1.0 + 0.8 * haze);
	float away = length(middle);
	COLOR.a = smoothstep(2.0, 9.0, away) * (1.0 - smoothstep(170.0, 240.0, away)) * strength;
	middle += normalize(-middle) * 0.45;  // in front of its own lamp
	vec3 corner = COLOR.a > 0.0 ? middle + vec3(VERTEX.xy * size, 0.0) : vec3(0.0);
	POSITION = PROJECTION_MATRIX * vec4(corner, 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float fall = max(1.0 - r, 0.0);
	float glow = fall * fall * (0.3 + 0.4 * haze) + pow(fall, 9.0) * 1.2;
	ALBEDO = COLOR.rgb * glow * COLOR.a;
	ALPHA = 1.0;
}
