#[compute]
#version 450
// Smears every pixel along its way on the screen. pass 0 copies the picture, pass 1 reads the copy.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict image2D picture;
layout(set = 0, binding = 1) uniform sampler2D before;
layout(set = 0, binding = 2) uniform sampler2D motion;
layout(set = 0, binding = 3) uniform sampler2D depth;
layout(rgba16f, set = 0, binding = 4) uniform restrict writeonly image2D copied;
layout(push_constant, std430) uniform Params {
	mat4 back;  // from this frame's clip space to the last one's
	vec2 size;
	float exposure;
	float step_index;
} params;

const float MOST = 0.022;  // of the screen
const int SAMPLES = 9;

vec2 way(vec2 uv) {
	vec2 found = textureLod(motion, uv, 0.0).xy;
	if (found.x <= -0.999) {  // nothing moved there but the camera
		float d = textureLod(depth, uv, 0.0).r;
		vec4 was = params.back * vec4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 1.0 - 2.0 * d, 1.0);
		vec2 there = was.xy / max(was.w, 1e-4);
		found = vec2(there.x * 0.5 + 0.5, 0.5 - there.y * 0.5) - uv;
	}
	found *= params.exposure;
	return found * min(1.0, MOST / max(length(found), 1e-6));
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (at.x >= int(params.size.x) || at.y >= int(params.size.y)) {
		return;
	}
	if (params.step_index < 0.5) {
		imageStore(copied, at, imageLoad(picture, at));
		return;
	}
	vec2 uv = (vec2(at) + 0.5) / params.size;
	vec2 course = way(uv);
	float pixels = length(course * params.size);
	if (pixels < 0.7) {
		return;
	}
	float shift = fract(52.9829189 * fract(dot(vec2(at), vec2(0.06711056, 0.00583715)))) - 0.5;
	vec3 sum = vec3(0.0);
	float weight = 0.0;
	for (int i = 0; i < SAMPLES; i++) {
		float t = (float(i) + 0.5 + shift) / float(SAMPLES) - 0.5;
		vec2 there = clamp(uv + course * t, vec2(0.0), vec2(1.0));
		// The dashboard moves along with the eye: it stays sharp and does not bleed into the road
		float same = clamp(length(way(there) * params.size) / pixels, 0.05, 1.0);
		sum += textureLod(before, there, 0.0).rgb * same;
		weight += same;
	}
	imageStore(picture, at, vec4(sum / weight, imageLoad(picture, at).a));
}
