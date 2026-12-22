shader_type spatial;
void vertex(){
	float along=INSTANCE_CUSTOM.w;
	float center=INSTANCE_CUSTOM.z;
	VERTEX.y*=along;
	float x=VERTEX.y;
	float w=x<center?(along+x)/(along+center):(along-x)/(along-center);
	VERTEX.z+=w*INSTANCE_CUSTOM.x;
	VERTEX.x-=w*INSTANCE_CUSTOM.y;
}
void fragment(){
	ALBEDO=COLOR.rgb;
}
