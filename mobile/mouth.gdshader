shader_type spatial;
// Mouth: a black slit when shut, a shaded cavity when open (dark at the top under
// the upper lip and at the corners, lighter low in the middle).
uniform vec3 inside_col : source_color = vec3(0.9, 0.82, 0.68);
uniform float inside = 0.0;
uniform vec3 box_c = vec3(0.0);
uniform vec3 box_h = vec3(1.0);
// The shut slit: black with the body skin over it at 50% (Artem).
uniform sampler2D skin_tex : source_color, filter_linear_mipmap, hint_default_black;
uniform vec4 skin_tint : source_color = vec4(1.0);
uniform float skin_mix = 0.5;
varying vec3 lp;

void vertex() {
	lp = (VERTEX - box_c) / box_h;
}

void fragment() {
	float r = length(lp.xy);
	// depth of the cavity: 0 at the rim, 1 deep in the middle
	float deep = 1.0 - smoothstep(0.35, 1.0, r);
	// shadow of the upper lip falls on the top part
	float lip_shadow = smoothstep(-0.2, 0.75, lp.y);
	float lit = clamp(0.25 + 0.75 * deep, 0.0, 1.0) * (1.0 - 0.75 * lip_shadow);
	vec3 cav = mix(vec3(0.16, 0.05, 0.05), inside_col, lit);
	vec3 skin = texture(skin_tex, lp.xy * vec2(0.25, 0.06) + 0.5).rgb * skin_tint.rgb;
	vec3 slit = mix(vec3(0.02, 0.015, 0.015), skin, skin_mix);
	ALBEDO = mix(slit, cav, inside);
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
}
