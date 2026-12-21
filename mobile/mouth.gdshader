shader_type spatial;
// Painted mouth, one draw: lips, dark inside, upper and lower teeth, tongue,
// a split lip with a drip of blood and a knocked-out tooth. The shape is a few numbers
// eased by doll.gd, so the expressions flow into each other.
// Unshaded with its own soft light (no extra per-light passes in Compatibility).
render_mode unshaded, cull_back, depth_draw_opaque;

uniform float bend_radius = 0.45;   // the face is printed on a round body
uniform vec3 lip_color : source_color = vec3(0.36, 0.07, 0.09);
uniform vec3 inside_color : source_color = vec3(0.17, 0.02, 0.04);
uniform vec3 teeth_color : source_color = vec3(1.0, 0.975, 0.94);
uniform vec3 tongue_color : source_color = vec3(0.86, 0.36, 0.36);
uniform vec3 blood_color : source_color = vec3(0.62, 0.02, 0.06);
// shape: open 0..1, width (1 = normal), smile -1..1 (corners up/down), skew -1..1 (one corner up)
instance uniform vec4 shape = vec4(0.05, 0.9, 0.0, 0.0);
// look: square 0..1 (boxy shout), clench 0..1 (teeth together), split lip -1..1 (sign = side), missing tooth column (0 = none)
instance uniform vec4 look = vec4(0.2, 0.5, 0.0, 0.0);
varying vec2 p;

void vertex() {
	p = VERTEX.xy;
	VERTEX.z += sqrt(max(bend_radius * bend_radius - VERTEX.x * VERTEX.x, 0.0)) - bend_radius;
}

float hump(float t, float power) {
	return pow(max(1.0 - t * t, 0.0), power);
}

void fragment() {
	float open = shape.x;
	float w = 0.17 * shape.y;
	float square = look.x;
	float clench = look.y;
	float split = abs(look.z);
	float split_x = sign(look.z) * 0.42 * w;
	float missing = look.w;

	float x = p.x;
	float y = p.y;
	float t = clamp(x / w, -1.0, 1.0);
	// The corners ride up with a smile, down with a frown, one side only with a smirk.
	float corner = 0.055 * shape.z * t * t + 0.035 * shape.w * t;
	float power = mix(0.85, 0.28, square);
	float top = 0.01 + 0.033 * clench + 0.085 * open;
	float bottom = 0.01 + 0.033 * clench + 0.125 * open;
	float upper = corner + top * hump(t, power);
	float lower = corner - bottom * hump(t, power * 0.85);
	// Swollen lower lip round the split.
	float near_split = exp(-pow((x - split_x) / 0.035, 2.0)) * split;
	float lip_up = 0.022;
	float lip_low = 0.03 + 0.014 * near_split;
	float edge_x = abs(x) - w;
	float inside = min(upper - y, y - lower);
	// Lips: a band round the opening that tapers to the corners.
	float taper = 1.0 - smoothstep(-0.01, 0.022, edge_x);
	float lips_up = (y - upper) - lip_up * taper;
	float lips_low = (lower - y) - lip_low * taper;
	float lip_d = max(min(max(lips_up, lips_low), 1.0), edge_x - 0.012);
	bool in_mouth = inside > 0.0 && edge_x < 0.0;

	// Blood running down from the split.
	float drip_len = 0.055 * smoothstep(0.25, 1.0, split);
	float drip_top = lower - lip_low * 0.6;
	float drip_w = 0.0065 * (1.0 - 0.6 * clamp((drip_top - y) / max(drip_len, 0.001), 0.0, 1.0));
	bool drip = split > 0.25 && y < drip_top && y > drip_top - drip_len - 0.006 && abs(x - split_x - 0.004) < drip_w + 0.003 * step(drip_top - drip_len, y) * 0.0;
	float drop = length(vec2(x - split_x - 0.004, y - (drip_top - drip_len)) / vec2(0.009, 0.011));
	drip = drip || (split > 0.25 && drop < 1.0);

	vec3 col;
	float alpha = 1.0;
	if (in_mouth) {
		// Dark inside, deeper toward the middle.
		col = inside_color * (0.7 + 0.5 * clamp(inside / 0.05, 0.0, 1.0));
		// Tongue resting on the bottom.
		float tongue = length(vec2(x / (w * 0.5), (y - lower - 0.012) / 0.045));
		col = mix(col, tongue_color * (0.85 + 0.2 * (1.0 - tongue)), (1.0 - smoothstep(0.85, 1.0, tongue)) * smoothstep(0.1, 0.35, open));
		// Teeth hang from the upper lip and stand on the lower one; clenched, they meet.
		float tooth_w = 0.046;
		float column = floor(x / tooth_w + 0.5);
		float in_col = abs(fract(x / tooth_w + 0.5) - 0.5) * 2.0;   // 0 middle of a tooth, 1 the gap
		float row_span = 1.0 - smoothstep(0.7, 0.86, abs(t));
		float up_h = mix(0.042, top + 0.003, clench);
		float low_h = mix(0.03, bottom + 0.003, clench);
		float upper_tooth = (y - (upper - up_h)) / up_h;            // 0 tooth tip, 1 gum
		float lower_tooth = ((lower + low_h) - y) / low_h;
		float tip_round = 0.12 * in_col * in_col;
		bool up_on = upper_tooth > tip_round && row_span > 0.5 && !(missing != 0.0 && column == missing);
		bool low_on = lower_tooth > tip_round && row_span > 0.5 && (open > 0.12 || clench > 0.3);
		if (low_on) col = teeth_color * (0.82 + 0.18 * (1.0 - in_col)) * mix(0.85, 1.0, lower_tooth);
		if (up_on) col = teeth_color * (0.84 + 0.16 * (1.0 - in_col)) * mix(0.88, 1.0, upper_tooth);
		if ((up_on || low_on) && in_col > 0.86) col *= 0.62;   // gap between teeth
		// The gap where a tooth was knocked out shows a bit of gum at the top.
		if (missing != 0.0 && column == missing && upper_tooth > 0.0 && upper_tooth < 1.0)
			col = mix(inside_color * 0.6, vec3(0.55, 0.12, 0.14), smoothstep(0.65, 0.95, upper_tooth));
	} else if (lip_d < 0.0) {
		// Rounded lips: lighter along the middle of each lip, a glint on the lower one.
		bool is_lower = y < corner;
		float thick = is_lower ? lip_low : lip_up;
		float across = clamp(-(is_lower ? lips_low : lips_up) / max(thick * taper, 0.004), 0.0, 1.0);
		float round_ = sin(3.14159 * across);
		col = lip_color * (0.72 + 0.45 * round_);
		if (is_lower) col += vec3(0.12) * pow(round_, 6.0) * (1.0 - near_split);
		// Bruised and split lower lip.
		col = mix(col, vec3(0.3, 0.04, 0.1), near_split * 0.8);
		if (is_lower && split > 0.15 && abs(x - split_x) < 0.0035) col = blood_color * 1.25;
		alpha = smoothstep(0.0, 0.004, -lip_d);
	} else if (drip) {
		col = blood_color;
	} else {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
