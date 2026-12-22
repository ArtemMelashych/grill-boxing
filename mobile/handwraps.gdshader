shader_type spatial;
uniform float side;
uniform float saturation=0.0;
varying vec3 p;
void vertex(){
	p=VERTEX*vec3(side,1.,1.);
}
float thread(vec2 uv) {
	return fract(52.982*fract(dot(floor(uv),vec2(.06711,.005838))));
}
void fragment(){
	// Diagonal passes cross over the back of the hand. Parallel turns bind the wrist.
	float across=smoothstep(-.17,-.09,p.z)*(1.-smoothstep(.055,.16,p.z));
	float slope=mix(-.51,.59,smoothstep(-.065,.01,p.z+.22*p.x));
	float u=p.z-.83*max(0.,p.y-.018)*smoothstep(.15,.23,p.z)+across*p.x*slope+.075*p.y+.004*sin(p.x*30.);
	float band=fract(18.*u);
	float edge=smoothstep(.0,.11,band)*(1.-smoothstep(.92,1.,band));
	float light=.69+.31*edge+.09*smoothstep(.06,.19,band)*(1.-smoothstep(.19,.42,band));
	vec2 uv=vec2(p.x+p.y*.63,u);
	float footprint=max(fwidth(uv.x),fwidth(uv.y));
	light=mix(light,.98,smoothstep(.15,.55,18.*fwidth(u)));
	float weave=mix(thread(uv*380.),.5,smoothstep(.25,1.,380.*footprint));
	float nap=mix(thread(uv*103.),.5,smoothstep(.25,1.,103.*footprint));
	vec3 cotton=vec3(.94,.89,.76)*(.86+.18*weave+.06*nap);
	// The first spots are over the knuckles. Subsequent impacts wick into adjacent layers.
	float stain=0.;
	for(int i=0;i<4;i++){
		float x=-.135+.082*float(i);
		vec3 d=(p-vec3(x,.049+.024*sin(float(i)*4.),.226-.016*abs(float(i)-2.)))*vec3(1.38,.94,.88);
		float radius=saturation*(.162+.037*sin(5.*float(i)+side))+.028*(nap+weave-.5);
		stain=max(stain,1.-smoothstep(radius-.018,radius+.017,length(d)));
	}
	stain*=smoothstep(0.,.17,saturation);
	vec3 blood=mix(vec3(.54,.034,.029),vec3(.22,.006,.013),saturation*.7+weave*.24);
	ALBEDO=mix(cotton,blood,stain)*light;
	ROUGHNESS=.94-.31*stain;
}
