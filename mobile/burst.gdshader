shader_type spatial;
// Camera-facing impact star: bright core, rays and an expanding shock ring that fade over its short life.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
instance uniform float life = 1.0;   // 0 at impact, 1 when gone
instance uniform float size = 0.5;
instance uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.4, 1.0);
instance uniform float spin = 0.0;

void vertex() {
	// Billboard around the node origin, scaled by the instance size.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float a = atan(c.y, c.x);
	float fade = 1.0 - life;
	float core = smoothstep(0.42, 0.0, r) * fade * fade;
	float rays = pow(abs(cos(a * 4.0 + spin)), 18.0) * smoothstep(1.0, 0.1, r) * smoothstep(0.0, 0.25, r);
	float ring = smoothstep(0.07, 0.0, abs(r - (0.25 + 0.7 * life))) * fade;
	float glow = core * 1.6 + rays * fade * 1.2 + ring * 0.9;
	ALBEDO = mix(tint.rgb, vec3(1.0), core * 0.6) * glow;
}
