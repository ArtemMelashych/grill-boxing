shader_type spatial;
render_mode cull_back;

uniform sampler2D hat_atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform bool white_piece = false;
uniform float pom_start = 1.34;
uniform float pom_end = 1.55;
uniform vec2 pom_sway = vec2(0.0);
	varying float cap_axis;

void vertex() {
	cap_axis = VERTEX.y;
	if (white_piece) {
		float pom_weight = smoothstep(pom_start, pom_end, cap_axis);
		VERTEX.x += pom_sway.x * 0.11 * pom_weight;
		VERTEX.z += pom_sway.y * 0.11 * pom_weight;
	}
}

void fragment() {
	vec2 uv = fract(UV);
	float safe_u = clamp(uv.x, 0.008, 0.992);
	if (!white_piece) {
		ALBEDO = texture(hat_atlas, vec2(safe_u / 3.0, uv.y)).rgb;
	} else {
		// The source atlas keeps the trim and pom centered in their panels. Crop those
		// panels before mapping so the blank atlas background never washes out the mesh.
		vec2 fur_uv = vec2((1.035 + safe_u * 0.93) / 3.0, mix(0.38, 0.61, uv.y));
		vec2 pom_uv = vec2((2.12 + safe_u * 0.76) / 3.0, mix(0.16, 0.75, uv.y));
		float pom_weight = smoothstep(pom_start, pom_end, cap_axis);
		ALBEDO = mix(texture(hat_atlas, fur_uv).rgb, texture(hat_atlas, pom_uv).rgb, pom_weight);
	}
	ROUGHNESS = 0.94;
}
