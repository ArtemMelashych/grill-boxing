shader_type spatial;
uniform vec3 dye : source_color;
uniform float edge;
uniform float along;
uniform float pressure;
uniform float sag;
uniform float center;
void vertex(){
	float x=VERTEX.y;
	float w=x<center?(along+x)/(along+center):(along-x)/(along-center);
	VERTEX.z+=edge*w*pressure;
	VERTEX.x-=w*sag;
}
void fragment(){
	ALBEDO=dye;
}
