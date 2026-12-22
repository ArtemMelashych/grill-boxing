extends RefCounted

# A clenched fist in glove space, +Z towards the striking face.
# Keep the underlying glove's transform so rope and hand contacts still drive it.
static var cache=[null,null]

static func mesh(hand):
	if cache[hand]: return cache[hand]
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profiles=[
		# wrist and metacarpals
		[[-292,0,0,3,3],[-291,0,0,104,101],[-282,0,0,112,108],[-214,0,0,109,105],[-150,0,1,112,109],[-115,-2,3,120,110],[-52,-7,11,146,115],[14,-9,8,165,134],[74,-10,5,174,144],[128,-10,8,178,143],
		[175,-10,16,175,136],[205,-9,23,162,117],[224,-8,31,135,94],[234,-6,39,103,63],[238,-6,40,52,32],[239,-6,40,2,2]],
		# folded thumb
		[[-121,76,-40,1,1],[-92,92,-57,41,52],[-52,110,-75,55,72],[-9,125,-85,64,76],[19,120,-100,62,69],[44,102,-118,63,58],[71,82,-131,61,49],[89,64,-139,46,34],[100,57,-137,1,1]]]
	for i in 4:
		var x=-121+74*i
		var z=[-11,-4,0,-5][i]
		var finger=[]
		for row in [[0,-79,1,1],[11,-108,24,27],[34,-119,34,35],[62,-117,37,42],[95,-96,37,58],[127,-74,35,55],[151,-39,31,52],[171,-18,2,2]]:
			finger.append([z+row[0],x,row[1],row[2],row[3]])
		profiles.append(finger)
	var offset=0
	for part in profiles.size():
		var count=36 if part==0 else 16
		var rings=profiles[part]
		for i in rings.size():
			var r=rings[i]
			for j in count:
				var a=TAU*j/count
				var shape=.73 if part==0 and r[0]>-120 else .93
				var p=Vector3((r[1]+r[3]*signf(cos(a))*pow(absf(cos(a)),shape))*(2*hand-1),r[2]+r[4]*signf(sin(a))*pow(absf(sin(a)),shape),r[0])*.001
				st.add_vertex(p)
				if i:
					var v=offset+(i-1)*count+j
					var w=offset+(i-1)*count+(j+1)%count
					for idx in ([v,v+count,w,w,v+count,w+count] if hand else [v,w,v+count,w,w+count,v+count]):
						st.add_index(idx)
		offset+=count*rings.size()
	st.generate_normals()
	cache[hand]=st.commit()
	return cache[hand]

static func install(glove,hand):
	var wrap=MeshInstance3D.new()
	wrap.name="Wrap"
	wrap.mesh=mesh(hand)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://handwraps.gdshader")
	mat.set_shader_parameter("side",float(hand*2-1))
	wrap.material_override=mat
	wrap.hide()
	glove.add_child(wrap)
	return wrap
