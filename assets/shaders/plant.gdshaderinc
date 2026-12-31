// Shared by leaves, bark and grass: wind on whole trees, and sunlight that shines through thin leaves.

// Slow sway of a trunk: firm at the foot, the more the higher. Every plant swings in its own time.
vec2 trunk_sway(vec3 root, float height, float gust, float time) {
	float own = fract(root.x * 0.3183 + root.z * 0.7071) * TAU;
	float swing = sin(time * 0.9 + own) + 0.45 * sin(time * 2.1 + own * 2.7);
	float high = min(height, 9.0);
	return vec2(0.85, 0.53) * (gust * 0.7 + swing * 0.5 * gust) * high * high * 0.0022;
}

float plant_hash(vec3 root) {
	return fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

// Light from the front spreads softly; light from behind makes the leaf glow yellow-green, most of all
// when one looks towards the sun through it.
vec3 leaf_light(vec3 normal, vec3 view, vec3 light, vec3 color, float attenuation, float through) {
	float facing = dot(normal, light);
	float front = max(facing + 0.35, 0.0) / 1.82;
	float behind = max(0.25 - facing, 0.0) * 0.35 + pow(max(dot(-light, view), 0.0), 5.0) * 1.1;
	return color * attenuation / PI * (vec3(front) + vec3(1.15, 1.3, 0.35) * behind * through);
}

// Waxy leaves glint a little
float leaf_glint(vec3 normal, vec3 view, vec3 light, float attenuation, float rough) {
	float power = mix(48.0, 10.0, rough);
	return pow(max(dot(normal, normalize(light + view)), 0.0), power) * attenuation * (1.0 - rough) * 0.12;
}
