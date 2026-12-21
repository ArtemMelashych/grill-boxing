shader_type spatial;
// Iris with the pupil and its highlight painted on (one draw instead of three),
// hidden where an eyelid covers it (planes in world space).
uniform vec3 iris : source_color = vec3(0.42, 0.22, 0.11);
uniform vec3 pupil : source_color = vec3(0.1, 0.06, 0.05);
uniform vec2 pupil_r = vec2(0.336, 0.373);   // pupil radii in the iris sphere (radius 0.5)
uniform vec4 spark = vec4(0.0, 0.24, 0.107, 0.082);   // highlight centre and radii
uniform float rough = 0.73;
instance uniform vec4 top_cut = vec4(0.0, 1.0, 0.0, 1e6);
instance uniform vec4 low_cut = vec4(0.0, -1.0, 0.0, 1e6);
varying vec3 wp;
varying vec3 lp;

void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (dot(wp, top_cut.xyz) > top_cut.w || dot(wp, low_cut.xyz) > low_cut.w) discard;
	float front = step(0.0, lp.z);
	float p = length(lp.xy / pupil_r);
	// Only the black pupil (Artem): no brown iris ring, the white shows around it.
	if (p > 1.0 || front < 0.5) discard;
	vec3 col = pupil;
	float s = length((lp.xy - spark.xy) / spark.zw);
	col = mix(col, vec3(1.0), (1.0 - smoothstep(0.8, 1.0, s)) * front);
	ALBEDO = col;
	ROUGHNESS = rough;
}
