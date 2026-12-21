shader_type spatial;
// Both eyelids of one eye in one draw: a shell round the eyeball that shows only where
// the upper or the lower lid covers it, with a dark lash line along each lid edge.
// Unshaded with its own soft key light (no extra per-light passes in Compatibility).
render_mode unshaded;
uniform vec3 skin : source_color = vec3(0.66, 0.25, 0.17);
instance uniform vec3 up_pole = vec3(0.0, 1.0, 0.0);
instance uniform vec3 low_pole = vec3(0.0, -1.0, 0.0);
varying vec3 lp;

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
	vec3 col = skin * (0.42 + 0.5 * key + 0.12 * facing) + vec3(0.16) * sheen;
	col *= 0.86 + 0.14 * smoothstep(0.04, 0.42, edge);
	float lash = (1.0 - smoothstep(0.018, 0.05, edge)) * smoothstep(0.15, 0.45, facing);
	ALBEDO = mix(col, vec3(0.06, 0.03, 0.025), lash);
}
