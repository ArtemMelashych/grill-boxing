shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Five filtered taps. At edges, favor samples along the edge; on isolated
// single-pixel features blend in both directions. UI is drawn afterwards.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dx = vec2(SCREEN_PIXEL_SIZE.x * .91, 0.);
	vec2 dy = vec2(0., SCREEN_PIXEL_SIZE.y * .91);
	vec3 m = texture(screen, uv).rgb;
	vec3 l = texture(screen, uv-dx).rgb;
	vec3 r = texture(screen, uv+dx).rgb;
	vec3 u = texture(screen, uv-dy).rgb;
	vec3 d = texture(screen, uv+dy).rgb;
	vec2 gradient = abs(vec2(luma(l-r), luma(u-d)));
	vec2 curve = abs(vec2(luma(l+r-2.*m),luma(u+d-2.*m)));
	vec2 weights = gradient.yx + vec2(.085);
	vec3 filtered = ((l+r)*weights.x+(u+d)*weights.y)*(.5/(weights.x+weights.y));
	float contrast = max(curve.x,curve.y);
	float amount = smoothstep(.024,.23,contrast)*.48;
	COLOR = vec4(mix(m,filtered,amount),1.);
}
