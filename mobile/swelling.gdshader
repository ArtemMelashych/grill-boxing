shader_type spatial;
// Swollen eyelids: deep violet next to the eye, reddish toward the edge, glossy stretched skin.
instance uniform float swell = 0.0;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	// Mound around the eye: 0 at the eye, 1 at the outer edge (unit sphere coordinates).
	float r = clamp((length(lp.xy) * 2.0 - 0.35) / 0.65, 0.0, 1.0);
	float blotch = noise(lp.xy * 6.0) * 0.6 + noise(lp.xy * 15.0) * 0.4;
	vec3 fresh = mix(vec3(0.55, 0.16, 0.3), vec3(0.78, 0.33, 0.36), r);
	vec3 deep = mix(vec3(0.2, 0.06, 0.24), vec3(0.5, 0.13, 0.27), r);
	vec3 col = mix(fresh, deep, smoothstep(0.1, 0.8, swell));
	col *= 0.86 + 0.24 * blotch;
	// Edges fade into the skin instead of showing a hard pillow outline.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = col + vec3(0.12, 0.03, 0.04) * (1.0 - facing);
	ALPHA = smoothstep(0.08, 0.55, facing);
	ROUGHNESS = 0.32;
	SPECULAR = 0.55;
}
