shader_type spatial;
render_mode shadows_disabled;   // the stage light's shadow map striped it (acne)
// The pickle's sculpted toy hair: one yellow, shaded by ambient occlusion baked in Blender
// into the vertex colour (grooves between the locks and the inside go dark).
uniform vec3 tint : source_color = vec3(1.0, 0.8, 0.1);
varying float ao;
void vertex() { ao = COLOR.r; }
void fragment() {
	ALBEDO = tint * mix(vec3(.30, .14, .06), vec3(.96, .91, .86), ao*ao);
	ROUGHNESS = 0.46;
	SPECULAR = 0.32;
}

// A broad highlight along each wave and warm reflected light under the curl.
void light() {
	float wrap = smoothstep(-.55, .96, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(vec3(.21, .13, .06), vec3(.91), wrap) * LIGHT_COLOR / PI;
	float highlight = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += .19 * pow(highlight, 21.0) * LIGHT_COLOR * ao / PI;
}
