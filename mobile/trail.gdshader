shader_type spatial;
// Glove swoosh: vertex colour carries the fade along the ribbon.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

void fragment() {
	// Soft across the ribbon width (UV.y 0..1), fading toward the tail via vertex alpha.
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * COLOR.a * smoothstep(0.0, 0.7, across);
}
