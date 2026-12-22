shader_type spatial;
render_mode cull_disabled;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color;
instance uniform vec3 start;
instance uniform vec3 root;
instance uniform vec3 joint;
instance uniform vec3 tip;
instance uniform float arm;   // 0 for a leg; 1 + training (0..1) for an arm, which swells the muscles
vec3 curve(float f){
	vec3 a=mix(root,joint,.58);
	vec3 b=mix(tip,joint,.57);
	if(f<.3125){
		float t=f/.3125;
		float u=1.-t;
		return start*u*u*u+3.*root*t*u*u+3.*mix(root,joint,.23)*t*t*u+a*t*t*t;
	}
	if(f<.6875){
		float t=(f-.3125)/.375;
		return mix(mix(a,joint,t),mix(joint,b,t),t);
	}
	return mix(b,tip,(f-.6875)/.3125);
}
void vertex(){
	// CylinderMesh reserves the second half of V for its caps.
	UV.y*=2.;
	float t=UV.y;
	vec3 tangent=normalize(curve(t+.003)-curve(t-.003));
	vec3 axis=normalize(cross(joint-root,tip-joint)+vec3(.00001,0.,0.));
	vec3 n=normalize(cross(tangent,axis));
	float a=UV.x*TAU;
	NORMAL=normalize(n*cos(a)+axis*sin(a));
	float brawn=max(arm-1.,0.);
	float r=arm>.5 ? .081+.043*exp(-pow(abs(t-.155),2.)/.024)+.014*exp(-pow(abs(t-.71),2.)/.016)
		+brawn*(.03*exp(-(t-.2)*(t-.2)/.008)+.075*exp(-(t-.47)*(t-.47)/.006)+.06*exp(-(t-.66)*(t-.66)/.007)) : .083+.051*(1.-smoothstep(0.,1.,t*1.72))+.016*pow(abs(sin(t*PI)),2.);
	VERTEX=curve(t)+NORMAL*r;
}
void fragment(){
	ALBEDO=texture(skin,UV).rgb*tint.rgb*(.7+.3*min(1.,min(UV.y,1.-UV.y)*5.));
	ROUGHNESS=.42;
}