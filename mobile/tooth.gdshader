shader_type spatial;
// Knocked-out tooth: ivory enamel with a bloody root, edges darkened so it reads on the pale canvas.
// Unshaded with its own soft light (no extra per-light passes in Compatibility).
render_mode unshaded;
varying vec3 lp;

void vertex() {
	lp = VERTEX; // capsule along y, from -0.0375 to 0.0375
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float key = clamp(dot(NORMAL, normalize(vec3(0.3, 0.8, 0.5))), 0.0, 1.0);
	vec3 enamel = vec3(1.0, 0.96, 0.88) * (0.62 + 0.42 * key);
	float root = smoothstep(-0.005, -0.03, lp.y);
	vec3 col = mix(enamel, vec3(0.6, 0.04, 0.07), root * 0.85);
	ALBEDO = col * (0.45 + 0.55 * smoothstep(0.0, 0.55, facing));
}
