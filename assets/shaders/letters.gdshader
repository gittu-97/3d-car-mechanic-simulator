shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// Letters cut from sheet metal that stand out from the board behind them: every shop name in one draw
// (scripts/world/signage.gd). The quad lies at the front of the letters; from there the ray is followed through their
// depth, and the distances in the sheet tell where it meets the side of a letter.
// COLOR = the face; INSTANCE_CUSTOM = name, depth in metres, light (0 none, 1 the faces shine, 2 light behind them), chance.

uniform sampler2D names : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 cells = vec2(2.0, 20.0);
uniform float night = 0.0;

const float REACH = 20.0;  // pixels of the sheet
const float TALL = 128.0;  // pixels of a cell, which is eight times as wide

varying flat vec4 own;
varying flat vec2 size;

void vertex() {
	own = INSTANCE_CUSTOM;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

// Metres into the letter, negative outside
float depth_at(vec2 p, float lod) {
	vec2 at = vec2(p.x / (size.y * 8.0), -p.y / size.y) + 0.5;
	if (at.x < 0.004 || at.x > 0.996 || at.y < 0.03 || at.y > 0.97) {
		return -REACH / TALL * size.y;
	}
	float number = floor(own.x + 0.5);
	vec2 cell = vec2(mod(number, cells.x), floor(number / cells.x));
	return (textureLod(names, (cell + at) / cells, lod).r * 2.0 - 1.0) * REACH / TALL * size.y;
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * size;
	float soft = 0.5 * (length(dFdx(p)) + length(dFdy(p)));
	float lod = max(0.0, log2(soft / (size.y / TALL)));
	vec3 ray = -vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
	vec2 slope = ray.xy / max(-ray.z, 0.12);
	float thick = own.y;

	float here = depth_at(p, lod);
	float face = smoothstep(-soft * 0.6, soft * 0.6, here);
	float hit = 0.0;
	float deep = thick;
	if (face < 0.98 && thick > 0.01 && soft < 0.025) {
		const float STEPS = 9.0;
		for (float i = 1.0; i <= STEPS; i += 1.0) {
			if (depth_at(p + slope * thick * i / STEPS, lod) > 0.0) {
				hit = 1.0;
				deep = thick * (i - 0.5) / STEPS;
				break;
			}
		}
	}
	vec2 behind = p + slope * thick;
	float ground = depth_at(behind + vec2(0.35, 0.9) * thick, lod);
	float shadow = (1.0 - hit) * smoothstep(-0.06, 0.03, ground) * 0.6 * step(0.01, thick);
	float glow = own.z > 1.5 ? (1.0 - hit) * smoothstep(-0.12, 0.0, depth_at(behind, lod)) : 0.0;
	glow *= glow * night;

	vec3 paint = COLOR.rgb;
	float bevel = smoothstep(0.016, 0.004, here) * (1.0 - smoothstep(0.003, 0.012, soft));
	vec3 metal = mix(paint * 0.35, vec3(0.16, 0.15, 0.14), 0.6);
	vec3 front = mix(paint, paint * 0.6 + 0.12, bevel);
	vec3 side = metal * mix(1.0, 0.55, deep / max(thick, 0.001));
	ALPHA = max(face, max(hit, max(shadow, glow)));
	ALBEDO = mix(hit > 0.5 ? side : vec3(0.0), front, face);
	if (hit > 0.5 && face < 0.5) {
		vec2 q = p + slope * deep;
		float e = 0.012;
		vec2 slant = vec2(depth_at(q + vec2(e, 0.0), lod) - depth_at(q - vec2(e, 0.0), lod), depth_at(q + vec2(0.0, e), lod) - depth_at(q - vec2(0.0, e), lod));
		slant = -normalize(slant + vec2(1e-5));
		NORMAL = normalize(TANGENT * slant.x + BINORMAL * slant.y + NORMAL * 0.15);
	}
	METALLIC = mix(0.5, 0.0, face);
	ROUGHNESS = mix(0.45, 0.35, face);
	vec3 bulb = vec3(1.0, 0.72, 0.42);
	float lit = own.z > 0.5 && own.z < 1.5 ? 1.0 : 0.0;
	EMISSION = paint * face * lit * night * 1.5 + bulb * glow * (1.0 - face) * 1.3;
}
