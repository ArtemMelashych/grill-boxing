shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D ring : hint_screen_texture, filter_linear, repeat_disable;
uniform float intensity;
uniform vec2 drift;
uniform float pulse;

void fragment() {
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float edge = dot(p, p);
	float amount = intensity * (1.0 + 0.1 * pulse * sqrt(intensity));
	vec2 uv = SCREEN_UV + drift * amount * (1.0 + 0.3 * edge);
	vec2 radius = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0)
		* (0.0037 + 0.0026 * edge) * amount;
	vec2 diagonal = radius * vec2(1.0, -1.0);
	vec3 scene = texture(ring, uv).rgb;
	vec3 blur = (texture(ring, uv + radius).rgb + texture(ring, uv - radius).rgb
		+ texture(ring, uv + diagonal).rgb + texture(ring, uv - diagonal).rgb) * 0.25;
	float lids = smoothstep(0.88 - 0.57 * amount, 1.12, abs(p.y) + 0.32 * p.x * p.x);
	float shade = amount * (0.78 * lids + 0.16 * smoothstep(0.15, 1.4, edge));
	COLOR = vec4(mix(scene, blur, min(0.76, 1.45 * amount)) * (1.0 - shade), 1.0);
}
