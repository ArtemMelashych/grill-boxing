shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

// Sunglass lens, tinted in a gradient: near black at the top, fading lighter toward the bottom.
// Lens space: the lens centre is 0, radius r; both halves share it.
uniform vec3 tint : source_color;
uniform float radius = 0.13;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float k = clamp(0.5 - 0.5 * local.y / radius, 0.0, 1.0);   // 0 top, 1 bottom
	vec3 top = vec3(0.02, 0.025, 0.05);
	vec3 bottom = tint;
	float sky = smoothstep(.015,.026,local.y+.22*local.x);
	EMISSION = tint*(.15+.62*sky) + vec3(.09)*sky;
	ALBEDO = mix(top, bottom, k * k);
	ALPHA = mix(0.99, 0.79, k);
	METALLIC = 0.5;
	ROUGHNESS = 0.06;
	SPECULAR = 1.0;
}
