shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled;
// Multiplied over the ring canvas: full light in the middle, falling off toward the corners.
uniform float edge_light = 0.7;
uniform vec3 warmth : source_color = vec3(1.0, 0.97, 0.92);
varying vec2 p;

void vertex() {
	p = VERTEX.xz / vec2(5.2, 3.1);
}

void fragment() {
	float r = length(p * vec2(0.92, 1.0));
	float light = mix(1.0, edge_light, smoothstep(0.5, 1.2, r));
	ALBEDO = mix(vec3(1.0), warmth, smoothstep(0.2, 0.9, r)) * light;
}
