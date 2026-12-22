shader_type spatial;
// Keep the cast shadow on the canvas. A coarse shadow proxy intersecting
// the moving thumb must not darken the leather itself.
render_mode shadows_disabled, diffuse_lambert_wrap;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float handed = 1.0;
uniform vec4 press = vec4(0.0);
varying vec3 p;
varying vec3 projection;

void vertex() {
	p = VERTEX * vec3(handed, 1.0, 1.0);
	projection = NORMAL * NORMAL;
	if (press.w > 0.0) {
		vec3 n = press.xyz;
		float dist = dot(VERTEX, n);
		float pad = smoothstep(-0.13, 0.015, VERTEX.z);
		float weight = smoothstep(0.035, 0.252, dist) * pad;
		vec3 tangent = VERTEX - dist * n;
		VERTEX += (tangent * 1.65 - n) * weight * press.w;
		NORMAL = normalize(mix(NORMAL, n, weight * press.w * 6.0));
	}
}

void fragment() {
	vec3 base = (texture(skin,p.yz).rgb*projection.x + texture(skin,p.xz).rgb*projection.y
		+ texture(skin,p.xy).rgb*projection.z) * tint;
	float palm = 1.0 - smoothstep(-0.14, 0.015, p.y);
	float cuff = 1.0 - smoothstep(-0.15, -0.07, p.z);
	float thumb = step(0.75, COLOR.r);
	float fingers = step(0.25, COLOR.r) - thumb;
	float root = 1.0 - smoothstep(0.0, 0.105, length(p.xy-vec2(0.118,-0.062)));
	float fold = 1.0 - smoothstep(0.0,0.058,abs(p.z+0.006));
	float seam = abs(p.y + 0.034 + 0.025*p.z + thumb*0.065);
	float edge = (1.0-smoothstep(0.001,0.006,seam))*smoothstep(0.09,0.15,abs(p.x))*(1.0-cuff);
	float wrist = 1.0-smoothstep(0.001,0.009,abs(p.z+0.139));
	float shade = min(.38, .11*palm + .10*cuff + .17*root + .10*fold*palm + .07*fingers);
	float zwidth = fwidth(p.z)*58.;
	float spacing = mix(smoothstep(.15,.27,abs(fract(p.z*58.)-.21)),.58,smoothstep(.16,.68,zwidth));
	float width = max(.003, fwidth(seam));
	float stitch = (1.-smoothstep(.0,width,abs(seam-.009))) * (.003/width) * spacing * smoothstep(.135,.17,abs(p.x));
	ALBEDO = base * (1.0-shade) * (1.0-.28*edge-.22*wrist) + vec3(0.11)*stitch;
	EMISSION = base * (.09 + .025*thumb);
	ROUGHNESS = clamp(0.39 + 0.15*palm + 0.1*cuff - 0.17*max(base.r,base.b),0.29,0.62);
	SPECULAR = 0.48;
}
