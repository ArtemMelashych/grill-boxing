extends RefCounted

# Additive poses on the Blender gait. The skeleton has independent foot,
# leg and plait tracks in model space. Face and wrist controls are local.
const HIP=Vector3(0,.64,0)
const NECK=Vector3(0,1.22,0)
const TRAY=Vector3(0,.97,-.68)
var rig:Skeleton3D
var joints=PackedInt32Array()
var head:int
var tray:int
var jaw:int
var eyes=[]
var clock=0.0
var waiting=0.0
var lean=0.0
var bank=0.0
var look=0.0
var relief=0.0
var nod=0.0
var turn_swing=0.0
var turn_velocity=0.0
var count=-1
var next_blink=.83
var blink_start=-1.0

func _init(actor):
	rig=actor.get_node("Rig/Skeleton3D")
	for i in 41: joints.append(rig.find_bone("Joint%02d"%i))
	head=rig.find_bone("Head")
	tray=rig.find_bone("Tray")
	jaw=rig.find_bone("Jaw")
	for side in ["L","R"]:
		eyes.append([rig.find_bone("Lid"+side),rig.find_bone("Gaze"+side),rig.find_bone("Brow"+side)])

func reset():
	clock=0
	waiting=0
	lean=0
	bank=0
	look=0
	relief=0
	nod=0
	turn_swing=0
	turn_velocity=0
	count=-1
	next_blink=.83
	blink_start=-1

static func pivot(point:Vector3,rotation:Vector3,shift=Vector3.ZERO) -> Transform3D:
	var basis=Basis.from_euler(rotation)
	return Transform3D(basis,point+shift-basis*point)

static func pulse(t:float,start:float,hold:float,end:float) -> float:
	return smoothstep(start,hold,t)*(1-smoothstep(hold,end,t))

func animate(nurse,game,dt:float,turn:float):
	clock+=dt
	var stopped=nurse.state==nurse.WAITING
	var arriving=nurse.state==nurse.INBOUND
	var running=nurse.speed/nurse.SPEED
	var close=1.0 if stopped else (1.0-smoothstep(.04,1.3,nurse.remaining) if arriving else 0.0)
	waiting=waiting+dt if stopped else 0.0
	if game.counted!=count:
		count=game.counted
		if stopped and count>0 and not game.rising: nod=.9 if count%2 else .5
	nod=move_toward(nod,0,dt*2.35)
	var beat=sin(nod*PI)
	var up=game.rising and game.phase=="down"
	relief=lerpf(relief,1.0 if up else 0.0,1-exp(-dt*5))
	var worry=close*(1-relief)
	var inhale=sin(clock*3.86)+.32*sin(clock*5.45)
	var check=pulse(waiting,.12,.58,1.35)
	var dip=pulse(waiting,1.9,2.65,3.8)+pulse(waiting,4.7,5.55,7.1)
	# Search for the referee briefly, then return attention to the boxer.
	var glance=(pulse(waiting,.74,1.17,1.64)+pulse(waiting,3.4,3.93,4.55)+pulse(waiting,6.45,7.02,7.62))*worry
	var ref=Vector2(game.referee_x,game.referee_z)
	var here=Vector2(nurse.actor.position.x,nurse.actor.position.z)
	var ref_angle=clampf(-nurse.facing.angle_to(here.direction_to(ref)),-.5,.5)
	if not game.referee_enabled: glance=0.0
	var attention=glance*ref_angle
	var gaze=attention+clampf(turn*.35,-.28,.28)+.055*sin(clock*2.9)
	look=lerp_angle(look,gaze,1-exp(-dt*8))
	lean=lerpf(lean,close,1-exp(-dt*7))
	bank=lerpf(bank,clampf(turn*.115,-.19,.19)*running,1-exp(-dt*8))
	var shift=lean*(.047*sin(waiting*2.48+.65)+.016*sin(waiting*4.2))
	var crouch=lean*(.038+.009*inhale+.045*check+.05*dip+.011*beat)*(1-.9*relief)
	var bow=-.085*running-lean*(.116+.069*check+.056*dip+.022*inhale-.105*relief)
	var trunk=pivot(HIP,Vector3(bow,attention*.19,bank-shift*.64),Vector3(shift,-crouch,0))
	var base=rig.get_bone_pose(joints[0])
	var body=trunk*base
	rig.set_bone_pose(joints[0],body)
	# Keep the boot soles planted. As the hips sink the knees come forward.
	if lean>.001:
		for leg in [3,8]:
			for i in range(1,5):
				var weight=i*.25
				var pose=rig.get_bone_pose(joints[leg+i])
				pose.origin+=Vector3(shift*weight,-crouch*weight,-crouch*sin(weight*PI)*.91)
				rig.set_bone_pose(joints[leg+i],pose)

	var pitch=.048*running+lean*(-.14-.13*check-.08*beat+.16*glance+.24*relief)
	var head_pose=pivot(NECK,Vector3(pitch,look,.038*sin(clock*2.94)+.088*check-.063*dip-bank*.34))
	rig.set_bone_pose(head,head_pose)
	# The mittens, dish and syringe stay together. Absorb vertical bounce
	# through the elbows, keeping the tray almost level on bends.
	var level=Vector3(-bow*.94,-base.basis.get_euler().y*.67,-bank*.91+shift*.56)
	var lift=-base.origin.y*.72-bow*.61+crouch*.6+.012*inhale+.04*relief
	rig.set_bone_pose(tray,pivot(TRAY,level,Vector3(-base.origin.x*.55,lift,-.022*lean)))
	plaits(base,body,head_pose,turn,check,dt)
	expression(worry,attention-look,beat,relief)

func plaits(base,body,head_pose,turn,check,dt):
	# A damped swing about each braid root adds cornering inertia on top
	# of the wind and footfall animation baked in Blender.
	var h=minf(dt,.04)
	turn_velocity+=h*(75*(clampf(-turn*.14,-.38,.38)-turn_swing)-10*turn_velocity)
	turn_swing+=h*turn_velocity
	var attach=body*head_pose
	var inverse=base.affine_inverse()
	for side in 2:
		var s=1.0 if side==0 else -1.0
		var root=Vector3(s*.202,1.773,.201)
		var sway=.085*sin(clock*4.18+s*.83)+.11*check
		var swing=pivot(root,Vector3(lean*sway,turn_swing,lean*.09*sin(clock*3.1+s)+turn_swing*.47))
		var follow=attach*swing*inverse
		for i in 14:
			var id=joints[13+side*14+i]
			rig.set_bone_pose(id,follow*rig.get_bone_pose(id))

func expression(worry,glance,beat,ease):
	if clock>=next_blink:
		blink_start=clock
		next_blink=clock+2.35+.76*sin(clock*2.15)
	var blink=pulse(clock-blink_start,0,.065,.185)
	for side in 2:
		var s=1.0 if side==0 else -1.0
		var center=Vector3(s*.1405,1.65375,-.2605)
		var axis=Vector3(.939,0,.344*s)
		# The eyeballs are flatter than a sphere. Slide the lids out along
		# the eye normal as they rotate so the whites stay behind the lashes.
		var opening=.17*worry+.07*ease
		var lid=Basis(axis,opening-1.42*blink)
		var slide=Vector3(s*.344,0,-.939)*(.04*opening+.011*blink)
		var close=Transform3D(lid,center-lid*center+slide)
		rig.set_bone_pose(eyes[side][0],close)
		var glance_x=clampf(glance*.35+.058*sin(clock*3),-.18,.18)
		rig.set_bone_pose(eyes[side][1],pivot(center,Vector3(-.094*worry,glance_x,0),Vector3(0,0,-.001)))
		var lift=.012*worry+.008*beat+.004*sin(clock*4+s)
		var brow=pivot(Vector3(.15*s,1.793,-.27),Vector3(0,0,-s*(.24*worry+.09*ease)),Vector3(0,lift,0))
		rig.set_bone_pose(eyes[side][2],brow)
	rig.set_bone_pose_position(jaw,Vector3(0,-.014*worry-.007*beat,0))
