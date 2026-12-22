shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Filter in source texels while scaling. Four bilinear reads cover both
// diagonals even when a rope or a strand is thinner than a display pixel.
void fragment() {
	// A magnified texel is already bilinear. Avoid applying the full
	// downsampling kernel a second time on high-density phones.
	vec2 step_uv = max(TEXTURE_PIXEL_SIZE * 0.26, SCREEN_PIXEL_SIZE * 0.44);
	vec2 other = vec2(step_uv.x, -step_uv.y);
	vec3 pair_a = texture(TEXTURE, UV - step_uv).rgb + texture(TEXTURE, UV + step_uv).rgb;
	vec3 pair_b = texture(TEXTURE, UV - other).rgb + texture(TEXTURE, UV + other).rgb;
	COLOR = vec4((pair_a + pair_b) * 0.25, 1.0);
}
