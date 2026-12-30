shader_type canvas_item;
// Trim sheet: eight strips that repeat to the side, for everything on and around houses that is not a wall.
// pass 0 colour, 1 bumps, 2 shade, gloss and metal. The strips are listed in CityMesh.Trim.
uniform int pass_index = 0;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value(vec2 p, vec2 wrap) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 a = mod(i, wrap);
	vec2 b = mod(i + 1.0, wrap);
	return mix(mix(hash(a), hash(vec2(b.x, a.y)), f.x), mix(hash(vec2(a.x, b.y)), hash(b), f.x), f.y);
}

float grain(vec2 uv, vec2 scale) {
	return value(uv * scale, scale) * 0.5 + value(uv * scale * 2.0, scale * 2.0) * 0.3 + value(uv * scale * 4.0, scale * 4.0) * 0.2;
}

float bump(float d, float r) {
	return sqrt(max(0.0, 1.0 - d * d / (r * r))) * step(d, r);
}

// height 0..1 of the strip at (u 0..1, v 0..1)
float height(int strip, vec2 p) {
	float rough = grain(p + float(strip) * 0.37, vec2(64.0, 8.0));
	if (strip == 0) {  // plaster, worn
		return 0.6 + 0.12 * rough + 0.1 * smoothstep(0.55, 0.7, grain(p, vec2(16.0, 2.0)));
	}
	if (strip == 1) {  // moulding of a cornice: cove, fillet and round
		float h = p.y < 0.18 ? 0.95 : (p.y < 0.24 ? 0.55 : (p.y < 0.6 ? 0.55 + 0.35 * sin((p.y - 0.24) / 0.36 * PI) : (p.y < 0.66 ? 0.3 : 0.3 + 0.25 * (p.y - 0.66) / 0.34)));
		float tooth = step(0.35, fract(p.x * 24.0)) * step(0.7, p.y) * 0.25;
		return h + tooth + rough * 0.05;
	}
	if (strip == 2) {  // boards
		float board = p.y * 5.0;
		float gap = smoothstep(0.0, 0.05, fract(board)) * smoothstep(1.0, 0.95, fract(board));
		float end = smoothstep(0.0, 0.004, abs(fract(p.x * 2.0 + hash(vec2(floor(board), 3.0))) - 0.5));
		return gap * end * (0.72 + 0.12 * value(vec2(p.x * 24.0, p.y * 160.0), vec2(24.0, 160.0)));
	}
	if (strip == 3) {  // steel with rivets
		vec2 r = vec2(fract(p.x * 32.0) - 0.5, (abs(p.y - 0.5) - 0.38) * 4.0);
		return 0.5 + 0.3 * bump(length(r), 0.22) + 0.03 * rough;
	}
	if (strip == 4) {  // corrugated sheet
		return 0.5 + 0.35 * sin(p.x * TAU * 48.0) + 0.02 * rough;
	}
	if (strip == 5) {  // coping stones with joints
		float joint = smoothstep(0.0, 0.012, abs(fract(p.x * 4.0) - 0.5));
		float edge = smoothstep(0.0, 0.06, p.y) * smoothstep(1.0, 0.94, p.y);
		return (0.65 + 0.2 * rough) * mix(0.4, 1.0, joint) * mix(0.6, 1.0, edge);
	}
	if (strip == 6) {  // roofing felt: grit and lapped sheets
		return 0.45 + 0.3 * value(p * vec2(256.0, 32.0), vec2(256.0, 32.0)) + 0.2 * step(0.5, fract(p.x * 4.0)) * step(fract(p.x * 4.0), 0.54);
	}
	return 0.5 + 0.12 * sin(p.y * TAU * 32.0) * sin(p.x * TAU * 256.0) + 0.12 * sin(p.x * TAU * 8.0);  // canvas
}

void fragment() {
	float line = UV.y * 8.0;
	int strip = int(line);
	vec2 p = vec2(UV.x, fract(line));
	float h = height(strip, p);
	if (pass_index == 1) {
		vec2 e = vec2(1.0 / 1024.0, 1.0 / 128.0);
		float dx = height(strip, p + vec2(e.x, 0.0)) - height(strip, p - vec2(e.x, 0.0));
		float dy = height(strip, p + vec2(0.0, e.y)) - height(strip, p - vec2(0.0, e.y));
		COLOR = vec4(normalize(vec3(-dx * 1.6, dy * 1.6, 1.0)) * 0.5 + 0.5, 1.0);
	} else if (pass_index == 2) {
		float gloss[] = {0.88, 0.8, 0.82, 0.5, 0.45, 0.85, 0.95, 0.92};
		float metal[] = {0.0, 0.0, 0.0, 0.45, 0.5, 0.0, 0.0, 0.0};
		float worn = grain(p + 0.2, vec2(32.0, 4.0));
		COLOR = vec4(mix(0.45, 1.0, smoothstep(0.1, 0.6, h)), clamp(gloss[strip] + (worn - 0.5) * 0.3, 0.05, 1.0), metal[strip] * smoothstep(0.75, 0.55, worn), 1.0);
	} else {
		float dirt = grain(p, vec2(16.0, 2.0));
		vec3 c = vec3(0.86 + 0.22 * (dirt - 0.5)) * mix(0.62, 1.0, smoothstep(0.1, 0.55, h));
		if (strip == 2) {
			c *= 0.85 + 0.3 * hash(vec2(floor(p.y * 5.0), 9.0));
			c *= 0.85 + 0.2 * value(vec2(p.x * 24.0, p.y * 160.0), vec2(24.0, 160.0));
		}
		if (strip == 3 || strip == 4) {  // rust below the rivets and in patches
			c = mix(c, vec3(0.75, 0.42, 0.25), smoothstep(0.62, 0.78, grain(p + 0.5, vec2(32.0, 4.0))) * 0.7);
		}
		c *= mix(0.82, 1.0, smoothstep(0.0, 0.25, p.y));  // soot under the upper edge
		COLOR = vec4(c, 1.0);
	}
}
