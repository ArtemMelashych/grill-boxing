shader_type spatial;
// Both eyelids of one eye in one draw: a shell round the eyeball that shows only where
// the upper or the lower lid covers it, with a dark lash line along each lid edge.
// Unshaded with its own soft key light (no extra per-light passes in Compatibility).
render_mode unshaded;
uniform vec3 skin : source_color = vec3(0.66, 0.25, 0.17);
// The body's own skin texture (Artem): when set, it replaces the flat colour.
uniform sampler2D skin_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform bool use_tex = false;
instance uniform vec3 up_pole = vec3(0.0, 1.0, 0.0);
instance uniform vec3 low_pole = vec3(0.0, -1.0, 0.0);
// 0..1: the lid of a beaten eye turns violet, blotchy, like the swelling round it.
instance uniform float bruise = 0.0;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	lp = VERTEX; // sphere of radius 0.5
}

void fragment() {
	float up = dot(lp, up_pole);
	float low = dot(lp, low_pole);
	if (up < 0.0 && low < 0.0) discard; // the open part of the eye
	float edge = up >= 0.0 ? up : low;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 light = normalize(vec3(0.25, 0.85, 0.5));
	float key = clamp(dot(NORMAL, light), 0.0, 1.0);
	float sheen = pow(clamp(dot(reflect(-light, NORMAL), VIEW), 0.0, 1.0), 18.0);
	vec3 base = use_tex ? texture(skin_tex, UV * vec2(0.25, 0.2)).rgb * skin_tint.rgb : skin;
	vec3 col = base * (0.42 + 0.5 * key + 0.12 * facing) + vec3(0.16) * sheen;
	col *= 0.86 + 0.14 * smoothstep(0.04, 0.42, edge);
	if (bruise > 0.0) {
		float blotch = noise(lp.xy * 14.0) * 0.6 + noise(lp.xz * 30.0) * 0.4;
		vec3 fresh = vec3(0.55, 0.16, 0.3);
		vec3 deep = vec3(0.24, 0.07, 0.27);
		vec3 hurt = mix(fresh, deep, smoothstep(0.2, 0.9, bruise)) * (0.5 + 0.45 * key + 0.25 * blotch);
		col = mix(col, hurt, smoothstep(0.0, 0.5, bruise) * (0.75 + 0.25 * blotch));
	}
	// No dark lash line (Artem): the lid edge is just skin.
	ALBEDO = col;
}
