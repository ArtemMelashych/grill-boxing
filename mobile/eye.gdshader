shader_type spatial;
// Eyeball white that fills with blood from the bottom up as that eye takes damage.
uniform vec3 base : source_color = vec3(1.0, 0.976, 0.941);
instance uniform float redness = 0.0;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX; // unit sphere, y from -0.5 (bottom) to 0.5 (top)
}

void fragment() {
	float v = lp.y + 0.5;
	float level = redness * 1.05;
	// Ragged fill line so the blood does not read as a straight cut.
	float edge = 0.07 + 0.05 * noise(lp.xz * 14.0);
	float fill = (1.0 - smoothstep(level - edge, level + edge, v + 0.06 * (noise(lp.xz * 9.0) - 0.5))) * step(0.001, redness);
	// Thin veins creep a little above the fill line.
	float vein_shape = smoothstep(0.06, 0.0, abs(noise(lp.xy * 26.0 + lp.zz * 7.0) - 0.5));
	float veins = vein_shape * smoothstep(level + 0.32, level - 0.02, v) * smoothstep(0.0, 0.15, redness);
	// Darker at the bottom where it pooled first, brighter toward the line.
	vec3 blood = mix(vec3(0.45, 0.02, 0.05), vec3(0.85, 0.2, 0.19), clamp(v / max(level, 0.05), 0.0, 1.0));
	vec3 col = mix(base, blood, fill * 0.94);
	col = mix(col, vec3(0.78, 0.1, 0.12), veins * 0.6 * (1.0 - fill));
	// Shade toward the rim so the eyeball reads round.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = col * (1.0 - 0.2 * rim);
	ROUGHNESS = 0.22;
	SPECULAR = 0.65;
}
