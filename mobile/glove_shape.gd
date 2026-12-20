extends RefCounted

# Profiles in millimetres, from wrist to striking face: z, x, y, half width, half depth.
const FIST=[
	[-279,0,0,1,1],[-278,0,0,130,130],[-270,0,0,141,141],
	[-149,0,0,141,141],[-143,0,0,135,135],[-139,0,0,128,124],
	[-128,-2,5,138,128],[-100,-6,16,150,134],[-60,-12,29,166,141],
	[-10,-16,41,182,151],[42,-17,43,192,161],[95,-15,32,195,174],
	[142,-13,15,190,177],[178,-12,4,179,164],[207,-11,0,157,140],
	[229,-10,-1,125,109],[243,-10,-2,80,68],[248,-10,-2,38,32],[249,-10,-2,1,1]]
const FINGERS=[
	[-24,-32,-115,1,1],[-19,-32,-115,86,32],[-3,-32,-117,130,55],
	[29,-30,-124,157,70],[68,-28,-125,167,78],[112,-23,-116,166,84],
	[150,-19,-96,158,91],[181,-16,-78,134,83],[208,-14,-56,96,63],[228,-14,-44,1,1]]
const THUMB=[
	[-132,81,-52,1,1],[-114,99,-61,47,51],[-88,123,-68,67,72],
	[-48,146,-78,80,85],[-3,161,-93,84,89],[39,166,-106,82,86],
	[74,161,-115,76,79],[103,147,-124,69,67],[125,129,-130,55,51],
	[141,115,-129,35,34],[149,104,-127,1,1]]
static var cache=[null,null]

static func mesh(hand):
	if cache[hand]: return cache[hand]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset=0
	for part in 3:
		var profile=[FIST,FINGERS,THUMB][part]
		var count=[32,24,20][part]
		for i in profile.size():
			var ring=profile[i]
			for j in count:
				var angle=TAU*j/count
				var c=cos(angle)
				var s=sin(angle)
				var power=.79 if part==0 and ring[0]>-120 else .94
				if part==0 and ring[0]<=-139: power=1.0
				var x=ring[1]+ring[3]*signf(c)*pow(absf(c),power)
				var y=ring[2]+ring[4]*signf(s)*pow(absf(s),power)
				var z=ring[0]
				if part==0 and z>-139:
					var d=(z+116.0)/44.0
					y+=s*3.2*sin(angle*13+.012*z)*exp(-d*d)
				var point=Vector3(x*(2*hand-1),y,z)*.001
				st.set_uv(Vector2(point.x+point.y*.64,point.z+point.y*.42)+Vector2(.5,.5))
				st.set_color(Color(part*.5,0,0))
				st.add_vertex(point)
				if i==0: continue
				var a=offset+(i-1)*count+j
				var b=offset+(i-1)*count+(j+1)%count
				for index in ([a,a+count,b,b,a+count,b+count] if hand else [a,b,a+count,b,b+count,a+count]):
					st.add_index(index)
		offset+=profile.size()*count
	st.generate_normals()
	cache[hand]=st.commit()
	return cache[hand]
