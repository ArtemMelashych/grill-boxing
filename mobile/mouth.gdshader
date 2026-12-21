shader_type spatial;
// Mouth: a black slit when shut, a solid dark cavity when open. Flat colours, no gradients
// or fades (Artem: they read as blur and see-through).
uniform float inside = 0.0;
uniform vec3 box_c = vec3(0.0);
uniform vec3 box_h = vec3(1.0);
uniform sampler2D skin_tex : source_color, hint_default_black;
uniform vec4 skin_tint : source_color = vec4(1.0);

void fragment() {
	ALBEDO = inside > 0.5 ? vec3(0.2, 0.04, 0.05) : vec3(0.02, 0.015, 0.015);
	ROUGHNESS = 0.9;
	SPECULAR = 0.05;
}
