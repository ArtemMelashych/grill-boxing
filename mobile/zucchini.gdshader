shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D skin : source_color, filter_linear_mipmap, repeat_enable;
void fragment() {
	// The large shell occupies the atlas island from x=0..0.87 and y=0.16..1.
	// Flip V so the model's bottom maps to the zucchini's bottom cap.
	vec2 atlas_uv = vec2(fract(UV.x) * 0.87, 0.99 - clamp(UV.y, 0.0, 0.93) * 0.89);
	vec3 rind = texture(skin, atlas_uv).rgb;
	float angle = UV.x * 6.2831853;
	float rib = cos(angle * 8.0 + 0.24 * sin(UV.y * 8.0 + angle * 2.0));
	float groove = smoothstep(-0.88, -0.3, rib);
	ALBEDO = rind;
	ROUGHNESS = 0.38 + groove * 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.42;
	NORMAL_MAP = vec3(0.5, 0.5 + groove * 0.04, 1.0);
	NORMAL_MAP_DEPTH = 0.12;
}
