extends "res://arena.gd"

func _ready():
	super()
	for node in stage.find_children("*","MeshInstance3D",true,false):
		var part=node
		while part!=stage:
			if "P0K" in str(part.name) or "P1K" in str(part.name):
				node.hide()
				break
			part=part.get_parent()
	camera.position=Vector3(.34,2.1,3.55)
	camera.look_at(Vector3(0,1.27,-1.65))
	camera.fov=31
	quality(false)
