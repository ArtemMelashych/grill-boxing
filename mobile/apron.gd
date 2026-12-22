extends Node3D
const EDGE=preload("res://boxer.gd").APRON_EDGE
var cloth=ShaderMaterial.new()

func widen(stage):
	# Keep the central print and all four posts fixed. Extend only the fabric and base.
	var ring=stage.get_node("Ring")
	for n in ["Deck1","Deck2"]:
		var panel=ring.get_node(n)
		panel.scale*=Vector3(EDGE.x/4.89,1,EDGE.y/2.775)
	# Four strips flush with the edge of the deck.
	var apron=MeshInstance3D.new()
	var surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for s in [-1,1]:
		panel_rect(surface,Vector2(0,s*(EDGE.y+2.775)*.5),Vector2(2*EDGE.x,EDGE.y-2.775))
		panel_rect(surface,Vector2(s*(EDGE.x+4.89)*.5,0),Vector2(EDGE.x-4.89,5.55))
	apron.mesh=surface.commit()
	cloth.shader=preload("res://apron.gdshader")
	cloth.set_shader_parameter("edge",EDGE)
	apron.material_override=cloth
	apron.cast_shadow=0
	add_child(apron)

func panel_rect(surface,center,size):
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]:
		var point=center+corner*size*.5
		surface.add_vertex(Vector3(point.x,.001,point.y))
