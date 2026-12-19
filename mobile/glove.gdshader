shader_type spatial;
// Glossy boxing-glove leather: smooth highlight, darker creases toward the cuff and palm,
// a stitched seam over the back of the hand and a soft sheen on the rim.
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
// Mesh bounds in local space, so the effects scale with the glove.
uniform vec3 center = vec3(0.0);
uniform vec3 extent = vec3(0.21, 0.225, 0.265);
// Which local axis points from cuff to knuckles (+1 or -1 along z).
uniform float forward = 1.0;
varying vec3 q;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	q = (VERTEX - center) / extent; // roughly -1..1 on each axis
}

void fragment() {
	vec3 base = texture(skin, UV).rgb * tint;
	float along = q.z * forward; // -1 at the cuff, 1 at the knuckles
	// Creases gather toward the cuff and under the palm.
	float crease = smoothstep(-0.2, -0.95, along) * 0.35 + smoothstep(0.1, -0.9, q.y) * 0.22;
	// Seam along the back of the hand with dashed stitching on both sides.
	float seam_x = abs(q.x);
	float on_back = smoothstep(0.0, 0.35, q.y) * smoothstep(0.85, -0.3, along);
	float groove = smoothstep(0.07, 0.0, seam_x) * on_back;
	float stitch_line = smoothstep(0.035, 0.0, abs(seam_x - 0.12)) * on_back;
	float dash = step(0.45, fract(along * 14.0));
	vec3 col = base * (1.0 - crease) * (1.0 - 0.28 * groove);
	col = mix(col, vec3(0.95, 0.93, 0.88), stitch_line * dash * 0.85);
	// Leather grain varies the gloss slightly.
	float grain = noise(UV * 90.0);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = mix(0.22, 0.4, grain) + 0.25 * crease;
	SPECULAR = 0.72;
	// Rim sheen sells the lacquered look under arena lights.
	EMISSION = base * 0.18 * pow(1.0 - facing, 3.0);
}
