shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled;

// Stubble on a cylinder round the lower face: a grey-blue shadow with short dark bristles,
// thinning out at the edges, the lips kept clear. Bristles fade into an even tone where
// they are smaller than a pixel, so they never shimmer on low-res screens.
uniform float radius = 0.47;
uniform float mouth_x = 0.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float ang = atan(local.x - mouth_x, local.z);
	float s = ang * radius;            // arc length round the face, 0 at the middle
	float y = local.y;                 // 0 is 5 cm under the mouth
	float side = abs(ang);
	// The patch: chin up to under the nose, the cheeks rising to the sideburns.
	float top = 0.13 + 0.12 * smoothstep(0.55, 1.2, side);
	float bottom = -0.17 + 0.05 * smoothstep(0.6, 1.25, side);
	float edge = smoothstep(top, top - 0.05, y) * smoothstep(bottom, bottom + 0.04, y) * smoothstep(1.35, 1.1, side);
	// Lips clear.
	vec2 lip = vec2(s / 0.15, (y - 0.05) / 0.055);
	edge *= smoothstep(1.0, 1.35, length(lip));
	if (edge <= 0.01) discard;
	// Bristles: two layers of fine dots, each with its own size and darkness, thicker on the
	// chin and jaw, sparser on the cheeks; a light shadow of skin underneath.
	float cover = 0.0;
	float dark = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float size = layer == 0 ? 0.0065 : 0.0095;
		vec2 cell_uv = vec2(s, y) / size + float(layer) * 17.3;
		vec2 cell = floor(cell_uv);
		float h = hash(cell);
		vec2 jitter = vec2(h, hash(cell + 7.3)) * 0.7 + 0.15;
		float d = length(fract(cell_uv) - jitter);
		float rr = mix(0.12, 0.27, hash(cell + 3.1));
		float density = mix(0.55, 0.85, 1.0 - smoothstep(0.2, 0.9, side));
		float keep = step(hash(cell + 11.7), density);
		float w = length(fwidth(cell_uv)) * 0.5;
		float c = smoothstep(rr + w, rr - w, d) * keep;
		// Smaller than a pixel: an even tone of the same average, so it never shimmers.
		float fade = smoothstep(0.15, 0.5, w);
		c = mix(c, 0.12 * density, fade);
		dark = max(dark, c * mix(mix(0.6, 1.0, hash(cell + 5.5)), 0.8, fade));
		cover = max(cover, c);
	}
	vec3 shadow = vec3(0.22, 0.2, 0.21);
	vec3 bristle = vec3(0.04, 0.035, 0.035);
	ALBEDO = mix(shadow, bristle, dark);
	ALPHA = edge * (0.16 + 0.84 * cover);
	ROUGHNESS = 0.9;
}
