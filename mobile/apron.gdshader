shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec2 edge;
uniform vec2 feet = vec2(100.0);
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 p = abs(world_xz);
	vec2 d = edge - p;
	float rim = min(d.x, d.y);
	// Navy canvas, stitched binding, gold line along the outer rim.
	float inside = max(p.x - 4.89, p.y - 2.775);
	float fade = smoothstep(0.0, 1.1, inside);
	vec3 cloth = mix(vec3(0.126,0.183,0.29), vec3(0.19,0.285,0.43), fade);
	float aa = max(fwidth(rim), 0.004);
	float stripe = 1.0 - smoothstep(0.018, 0.018+aa, abs(rim-0.123));
	cloth = mix(cloth, vec3(0.93,0.67,0.27), stripe*0.84);
	cloth *= 0.8 + 0.2 * smoothstep(0.,0.07,rim);
	vec2 delta = (world_xz-feet)*vec2(1.6,2.1);
	ALBEDO = cloth * (1.0-0.62*exp(-dot(delta,delta)*1.6));
}
