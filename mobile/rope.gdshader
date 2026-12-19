shader_type spatial;
uniform vec3 dye : source_color;
uniform float edge;
uniform float along;
uniform float pressure;
uniform float sag;
uniform float center;
uniform bool front;
uniform vec2 fighters;
void vertex(){
	float x=VERTEX.y;
	float w=x<center?(along+x)/(along+center):(along-x)/(along-center);
	VERTEX.z+=edge*w*pressure;
	VERTEX.x-=w*sag;
}
void fragment(){
	ALBEDO=dye;
	float gap=min(abs(SCREEN_UV.x-fighters.x),abs(SCREEN_UV.x-fighters.y));
	ALPHA=front?mix(.09,.88,smoothstep(.055,.14,gap)):1.;
}
