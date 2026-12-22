extends Node3D
# Presentation only. Both clients already simulate downed, count_t and the referee's decision.
const B=preload("res://boxer.gd")
const LANE=B.ROPE+Vector2(1.32,1.32)
const EDGE=B.APRON_EDGE
const SPEED=3.45
enum { AWAY, INBOUND, WAITING, OUTBOUND }
const RADIUS=1.0
var lap=Curve2D.new()
var state=AWAY
var offset=0.0
var remaining=0.0
var travel=1.0
var actor=preload("res://nurse.glb").instantiate()
var motion=preload("res://nurse_motion.gd").new(actor)
var player:AnimationPlayer=actor.get_node("AnimationPlayer")
var speed=0.0
var patient=-1
var last_count=0.0
var facing=Vector2.RIGHT
var cloth=ShaderMaterial.new()

func _init():
	# Closed clockwise route. Each pair of tangents rounds one ring post.
	lap.bake_interval=.04
	var k=.552285*RADIUS
	for signs in [Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
		var corner=LANE*signs
		var incoming=Vector2(signs.x,0) if signs.x!=signs.y else Vector2(0,signs.y)
		var outgoing=Vector2(-incoming.y,incoming.x)
		lap.add_point(corner-incoming*RADIUS,Vector2.ZERO,incoming*k)
		lap.add_point(corner+outgoing*RADIUS,-outgoing*k)
	lap.add_point(lap.get_point_position(0))

func _ready():
	name="Ringside"
	add_child(actor)
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Stand","Run"]:
		player.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	player.play("Stand")
	player.advance(0)
	actor.hide()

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

func station(at:Vector2) -> Vector2:
	var s=1.0 if at.x>=0 else -1.0
	if B.ROPE.x-absf(at.x)<B.ROPE.y-absf(at.y):
		return Vector2(LANE.x*s,clampf(at.y,-B.ROPE.y+.27,B.ROPE.y-.27))
	# Keep the foreground clear of the count.
	var offset=s*1.72 if at.y>0 else 0.0
	return Vector2(clampf(at.x+offset,-B.ROPE.x+.2,B.ROPE.x-.2),LANE.y if at.y>0 else -LANE.y)

func point_at(distance:float) -> Vector2:
	return lap.sample_baked(fposmod(distance,lap.get_baked_length()))

# Choose a hidden side of the existing deck, accounting for the tray and braids.
# The camera belongs to the fighters and never follows the nurse.
func clearance(camera:Camera3D,p:Vector2) -> float:
	var width=camera.get_viewport().get_visible_rect().size.x
	var far_corner=Vector3(p.x,0,p.y-.85)
	var left=camera.unproject_position(far_corner-Vector3.RIGHT*1.12).x
	var right=camera.unproject_position(far_corner+Vector3.RIGHT*1.12).x
	return maxf(left-width,-right)

func side_offset(camera:Camera3D,origin:float) -> float:
	var best=-INF
	var result=origin
	for i in 64:
		for direction in [-1,1]:
			var candidate=origin+direction*(3.25+i*.24)
			var p=point_at(candidate)
			if absf(p.x)<LANE.x-.52: continue
			var margin=clearance(camera,p)
			if margin>=0: return candidate
			# Wide shots may show both ends. Use the least exposed corner.
			if margin>best:
				best=margin
				result=candidate
	return result

func route_to(destination:float):
	var half=lap.get_baked_length()*.5
	var delta=wrapf(destination-offset,-half,half)
	var next_direction=1.0 if delta>=0 else -1.0
	if travel!=next_direction: speed=0
	travel=next_direction
	remaining=absf(delta)

func approach(at:Vector2,camera:Camera3D):
	var destination=lap.get_closest_offset(station(at))
	var entering=state==AWAY
	if entering: offset=side_offset(camera,destination)
	route_to(destination)
	if entering:
		motion.reset()
		speed=SPEED
		var point=point_at(offset)
		facing=point.direction_to(point_at(offset+travel*.27))
		actor.rotation.y=atan2(-facing.x,-facing.y)
		actor.position=Vector3(point.x,.002,point.y)
		actor.show()
	state=INBOUND

func reset():
	state=AWAY
	actor.hide()
	cloth.set_shader_parameter("feet",Vector2(100,100))
	patient=-1
	speed=0
	remaining=0
	actor.rotation.x=0
	player.play("Stand")
	player.advance(0)

func update(game,dt:float,camera:Camera3D):
	if game.phase=="pause": return
	if game.phase in ["intro","count","break"]:
		if state!=AWAY: reset()
		return
	if game.phase=="down" and game.downed>=0:
		if patient!=game.downed or game.count_t<last_count-.08 or state==OUTBOUND:
			patient=game.downed
			var fallen=game.pair[patient]
			approach(fallen.pos.lerp(game.body_end(fallen),.57),camera)
		last_count=game.count_t
	elif state==AWAY:
		return
	elif state in [INBOUND,WAITING] and game.phase not in ["ko","end"]:
		route_to(side_offset(camera,offset))
		state=OUTBOUND

	var ahead=point_at(offset+travel*.65)
	var tangent=point_at(offset).direction_to(ahead)
	var bend=absf(tangent.angle_to(ahead.direction_to(point_at(offset+travel*1.3))))
	var pace=SPEED*(1.0-.26*smoothstep(.04,.62,bend))
	var goal=pace if state==OUTBOUND else minf(pace,sqrt(13*remaining))
	var turn=angle_difference(actor.rotation.y,atan2(-tangent.x,-tangent.y))
	# Plant before reversing direction with a loaded tray.
	if remaining>.84 and absf(turn)>1.1: goal*=1.0-smoothstep(1.1,2.1,absf(turn))
	speed=move_toward(speed,goal,dt*10)
	var step=minf(remaining,speed*dt)
	offset+=step*travel
	remaining-=step
	var p=point_at(offset)
	if state==INBOUND and remaining<.006:
		state=WAITING
		speed=0
	elif state==OUTBOUND and (clearance(camera,p)>=0 or remaining<.006):
		reset()
		return
	facing=p.direction_to(point_at(offset+travel*.27))
	if state in [INBOUND,WAITING]:
		var watch=p.direction_to(game.pair[patient].pos)
		facing=facing.slerp(watch,1.0-smoothstep(.01,.83,remaining))
	actor.position=Vector3(p.x,.002,p.y)
	cloth.set_shader_parameter("feet",p)
	var angle=atan2(-facing.x,-facing.y)
	var delta=angle_difference(actor.rotation.y,angle)
	actor.rotation.y+=clampf(delta*(1-exp(-dt*12)), -dt*6.8,dt*6.8)
	var running=speed>1.12
	var clip="Run" if running else "Stand"
	if player.current_animation!=clip: player.play(clip,.22 if running else .38)
	player.advance(dt*(clampf(speed/1.76,.7,2.0) if running else 1.0))
	motion.animate(self,game,dt,delta)
