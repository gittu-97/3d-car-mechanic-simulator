shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// Pictures of a plant for imposters: its colours, or the directions its surfaces face as seen by the camera.
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float cut = 0.4;
uniform bool directions = false;
uniform bool bark = false;
varying vec3 facing;
varying vec3 place;

void vertex() {
	facing = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	place = VERTEX;
}

vec3 linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	vec4 leaf = bark ? vec4(texture(leaves, vec2(place.x + place.z, place.y) / 1.3).rgb, 1.0) : texture(leaves, UV);
	if (leaf.a < cut) {
		discard;
	}
	ALBEDO = directions ? linear(normalize(facing) * 0.5 + 0.5) : leaf.rgb * tint * (bark ? vec3(1.0) : COLOR.rgb);
}
