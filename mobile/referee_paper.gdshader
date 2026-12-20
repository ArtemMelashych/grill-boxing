shader_type spatial;
render_mode specular_disabled;
uniform sampler2D paper_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 paper_color : source_color = vec4(1.0);
uniform bool textured = true;
uniform vec2 bend = vec2(0.0);

void vertex() {
	float h = max(0.0, VERTEX.y - 0.6);
	VERTEX.xz += bend * (0.5 * h * h);
	NORMAL = normalize(vec3(NORMAL.x, NORMAL.y - h * dot(bend, NORMAL.xz), NORMAL.z));
}

void fragment() {
	ALBEDO = paper_color.rgb;
	if (textured) ALBEDO *= texture(paper_texture, UV).rgb;
	ROUGHNESS = 0.94;
}
