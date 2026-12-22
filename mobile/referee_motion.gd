extends RefCounted
# The towel-roll referee. The roll is one body skinned to a two-bone spine, so it bends smoothly
# at the waist instead of breaking in two. Hands and whistle are kept outside the roll.

const B=preload("res://boxer.gd")
const PIVOT=1.0                 # waist: the spine bends around this height
const BEND_LOW=.74               # below this the roll does not bend at all
const BEND_HIGH=1.3              # above this it turns fully with the chest
const ROLL_C=Vector2(-.06,-.07)  # roll axis (x,z) in the model
const ROLL_R=.56                 # roll radius
const HAND_R=.14                 # mitten radius
const ROLL_TOP=2.36

var model: Node3D
var wigs=[]   # [world centre, radius] of each wig in the ring, set by the arena every frame
var joints={}
var rest={}
var model_rest={}
var hinge:Node3D
var skeleton:Skeleton3D
var bend_basis=Basis()
var last_time=-1.0
var phase_before=""
var signal_age=10.0
var elapsed=0.0
var feet=[]
var knees=[Vector3.ZERO,Vector3.ZERO]
var active_foot=-1
var next_foot=0
var step_progress=0.0
var step_origin=Vector3.ZERO
var gait=0.0
var walking=0.0
var turn_lag=0.0
var body_velocity=Vector2.ZERO
var last_position=Vector3.ZERO
var position_ready=false
var travel_velocity=Vector3.ZERO
var signal_pending=false
var gaze=Vector2.ZERO
var mouth_open=.3
var hinge_angle=0.0
var hinge_velocity=0.0
var hinge_side=0.0
var whistle_rotation=Vector3.ZERO
var whistle_scale=Vector3.ONE
var reaction_left=0.0
var flinch_left=0.0
var game_clock=0.0
var attachments={}
var game_ref
# Fight-time mannerisms: one at a time, picked at random.
var act=""
var act_t=0.0
var act_len=0.0
var act_side=1
var next_act=2.5
var rng=RandomNumberGenerator.new()
# Counting a man down: down on one knee, arm out toward him, elbow pumping each second.
var kneel=0.0
var count_clock=0.0
var count_pump=0.0
var push_w=0.0

func _init(root: Node3D):
	model=root
	rng.seed=20261220
	hinge=Node3D.new()
	hinge.name="UpperTorsoHinge"
	model.add_child(hinge)
	hinge.position=Vector3(0,PIVOT,0)
	var hinged_names=["EyeLeft","EyeRight","PupilLeft","PupilRight","BrowLeft","BrowRight","Mouth","Cheek","Cheek_001","Nose","Lower lid","Lower lid_001","UpperLeft","UpperRight","ForeLeft","ForeRight","HandLeft","HandRight"]
	for part in root.find_children("*","MeshInstance3D",true,false):
		if part.name in hinged_names:
			part.owner=null
			part.reparent(hinge,true)
	for mesh in root.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material=mesh.mesh.surface_get_material(surface)
			if material is StandardMaterial3D and material.resource_name in ["Expression","Hazel","Charcoal","Navy nitrile","Sole"]:
				var dark=material.duplicate()
				dark.albedo_color=Color.BLACK
				dark.metallic_specular=0.0
				dark.roughness=1.0
				mesh.set_surface_override_material(surface,dark)
	# No noses on anyone (Artem, 2026-12-21).
	for part in root.find_children("Nose","MeshInstance3D",true,false): part.visible=false
	build_spine()
	# Only the roll throws a shadow: legs, face, hands and whistle are small or under it,
	# and each caster costs a draw per shadow pass.
	for part in root.find_children("*","GeometryInstance3D",true,false):
		var n=str(part.name)
		if not n.ends_with("Roll"):
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part in root.find_children("*","MeshInstance3D",true,false):
		var n=str(part.name)
		if n.begins_with("Thigh") or n.begins_with("Shin") or n.begins_with("Boot") or n.ends_with("Roll"): continue
		attachments[part]=part.transform
	for key in ["ThighLeft","ThighRight","ShinLeft","ShinRight","BootLeft","BootRight","EyeLeft","EyeRight","PupilLeft","PupilRight","BrowLeft","BrowRight","Mouth","Whistle","UpperLeft","UpperRight","ForeLeft","ForeRight","HandLeft","HandRight"]:
		var joint=root.find_child(key,true,false) as Node3D
		joints[key]=joint
		rest[key]=joint.transform
		model_rest[key]=Transform3D(model.global_transform.basis.inverse()*joint.global_transform.basis,model.to_local(joint.global_position))
	# The whistle hangs on the model (not the chest), drawn twice its modelled size, and sits on
	# the roll's surface instead of half inside it.
	var whistle_transform:Transform3D=rest.Whistle
	whistle_rotation=whistle_transform.basis.orthonormalized().get_euler()
	whistle_scale=whistle_transform.basis.get_scale()*2
	var on_roll=whistle_transform.origin
	on_roll.z=maxf(on_roll.z,ROLL_C.y+ROLL_R+.05)
	whistle_transform.origin=on_roll
	rest.Whistle=whistle_transform
	model_rest.Whistle=Transform3D(model_rest.Whistle.basis,on_roll)
	for key in ["UpperLeft","UpperRight"]:
		var shoulder:Transform3D=model_rest[key]
		shoulder.origin.x*=1.08
		model_rest[key]=shoulder

# Merge both halves of the roll onto one skeleton: weights fade from hips to chest across the
# waist, so the bend is a smooth curve with no seam opening up.
func build_spine():
	skeleton=Skeleton3D.new()
	skeleton.name="RollSpine"
	model.add_child(skeleton)
	skeleton.add_bone("hips")
	skeleton.add_bone("chest")
	skeleton.set_bone_parent(1,0)
	skeleton.set_bone_rest(0,Transform3D())
	skeleton.set_bone_rest(1,Transform3D(Basis(),Vector3(0,PIVOT,0)))
	skeleton.reset_bone_poses()
	var skin=Skin.new()
	skin.add_bind(0,Transform3D())
	skin.add_bind(1,Transform3D(Basis(),Vector3(0,PIVOT,0)).affine_inverse())
	for roll_name in ["UpperRoll","LowerRoll"]:
		var part=model.find_child(roll_name,true,false) as MeshInstance3D
		if part==null: continue
		var to_model:Transform3D=model.global_transform.affine_inverse()*part.global_transform
		var source:Mesh=part.mesh
		var skinned=ArrayMesh.new()
		for s in source.get_surface_count():
			var arrays=source.surface_get_arrays(s)
			var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals=arrays[Mesh.ARRAY_NORMAL]
			var tangents=arrays[Mesh.ARRAY_TANGENT]
			var bones=PackedInt32Array()
			var weights=PackedFloat32Array()
			bones.resize(verts.size()*4)
			weights.resize(verts.size()*4)
			for i in verts.size():
				verts[i]=to_model*verts[i]
				var w=smoothstep(BEND_LOW,BEND_HIGH,verts[i].y)
				bones[i*4]=0
				bones[i*4+1]=1
				weights[i*4]=1.0-w
				weights[i*4+1]=w
			if normals is PackedVector3Array:
				for i in normals.size(): normals[i]=(to_model.basis*normals[i]).normalized()
				arrays[Mesh.ARRAY_NORMAL]=normals
			if tangents is PackedFloat32Array and tangents.size()==verts.size()*4:
				for i in verts.size():
					var t=(to_model.basis*Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])).normalized()
					tangents[i*4]=t.x
					tangents[i*4+1]=t.y
					tangents[i*4+2]=t.z
				arrays[Mesh.ARRAY_TANGENT]=tangents
			arrays[Mesh.ARRAY_VERTEX]=verts
			arrays[Mesh.ARRAY_BONES]=bones
			arrays[Mesh.ARRAY_WEIGHTS]=weights
			skinned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var material=part.get_surface_override_material(s)
			skinned.surface_set_material(s,material if material else source.surface_get_material(s))
		part.owner=null
		part.get_parent().remove_child(part)
		skeleton.add_child(part)
		part.transform=Transform3D()
		part.mesh=skinned
		for s in skinned.get_surface_count(): part.set_surface_override_material(s,null)
		part.skin=skin
		part.skeleton=NodePath("..")

# Where a point of the rest model ends up once the spine bends (the same blend the skin uses).
func bend(p:Vector3)->Vector3:
	var w=smoothstep(BEND_LOW,BEND_HIGH,p.y)
	var pivot=Vector3(0,PIVOT,0)
	return p.lerp(bend_basis*(p-pivot)+pivot,w)

func torso_point(point:Vector3)->Vector3:
	return bend(point)

# A mitten (model space, bent) pushed out of any wig, so it never sinks into the hair.
func off_wigs(p:Vector3)->Vector3:
	if wigs.is_empty(): return p
	var to_world=model.global_transform
	var w=to_world*p
	for wig in wigs:
		var off:Vector3=w-wig[0]
		var keep=wig[1]+HAND_R
		if off.length()<keep: w=wig[0]+(off.normalized() if off.length()>.001 else Vector3.UP)*keep
	return to_world.affine_inverse()*w

# Keep a point of the rest model outside the roll by at least margin.
func outside(p:Vector3,margin:float)->Vector3:
	if p.y<.5-margin or p.y>ROLL_TOP+margin: return p
	var flat=Vector2(p.x,p.z)-ROLL_C
	var r=ROLL_R+margin
	if flat.length()>=r: return p
	flat=(flat.normalized() if flat.length()>.01 else Vector2(0,1))*r
	return Vector3(flat.x+ROLL_C.x,p.y,flat.y+ROLL_C.y)

func inside_roll(p:Vector3,margin:float)->bool:
	# p in model space, after the bend: undo the bend roughly before testing.
	var w=smoothstep(BEND_LOW,BEND_HIGH,p.y)
	var pivot=Vector3(0,PIVOT,0)
	var r=p.lerp(bend_basis.inverse()*(p-pivot)+pivot,w)
	if r.y<.5 or r.y>ROLL_TOP: return false
	return (Vector2(r.x,r.z)-ROLL_C).length()<ROLL_R+margin

func on_event(kind,boxer,strong,sound):
	if kind=="hit" and boxer.super_hit_time>=game_clock-.04:
		reaction_left=1.6
		sound.referee_super()
	if kind=="hit" and game_ref and boxer:
		# A clean shot to the body: he raises a hand, "that's fine, carry on", then drops it.
		var puncher=game_ref.pair[1-boxer.id]
		if puncher.low_attack and act!="crouch" and rng.randf()<.7:
			start_act("raise",1.25,1)
	if kind=="swing":
		var distance=Vector2(model.position.x-boxer.pos.x,model.position.z-boxer.pos.y).length()
		if distance<2.0 and (boxer.charged_attack or randf()<.22): flinch_left=1.0

func start_act(kind,length,side):
	act=kind
	act_t=0.0
	act_len=length
	act_side=side

# 0..1 envelope of the current mannerism: in, hold, out.
func act_w(kind,rise=.3,fall=.35)->float:
	if act!=kind: return 0.0
	return smoothstep(0,rise,act_t)*(1-smoothstep(act_len-fall,act_len,act_t))

func pick_act(speed):
	var roll=rng.randf()
	if speed>.3 and roll<.45: start_act("rub",rng.randf_range(1.3,2.0),1)
	elif roll<.3: start_act("crouch",rng.randf_range(1.7,2.4),1)
	elif roll<.55: start_act("point",rng.randf_range(.9,1.3),-1 if rng.randf()<.5 else 1)
	elif roll<.75: start_act("rub",rng.randf_range(1.2,1.8),1)
	elif roll<.9: start_act("break",rng.randf_range(1.0,1.4),1)
	else: start_act("clap",rng.randf_range(.9,1.2),1)
	next_act=act_len+rng.randf_range(.8,2.4)

func legs(dt):
	var targets=[]
	for side in [-1,1]:
		# Kneeling: the left foot steps forward, the right knee goes down behind.
		var step=Vector3(side*.245,0,.03*side)
		step+=Vector3(0,0,.34 if side<0 else -.42)*kneel
		targets.append(model.to_global(step))
	if feet.is_empty():
		for target in targets: feet.append(Vector3(target.x,.081,target.z))
	if active_foot<0:
		var distances=[feet[0].distance_to(targets[0]),feet[1].distance_to(targets[1])]
		var chosen=next_foot
		if distances[1-chosen]>distances[chosen]+.12: chosen=1-chosen
		if distances[chosen]>.13:
			active_foot=chosen
			next_foot=1-chosen
			step_progress=0
			step_origin=feet[chosen]
	if active_foot>=0:
		step_progress=minf(1,step_progress+dt/.18)
		var target:Vector3=targets[active_foot]
		target.y=.081
		feet[active_foot]=step_origin.lerp(target,B.curve(step_progress))
		feet[active_foot].y+=sin(PI*step_progress)*.075
		if step_progress>=1: active_foot=-1
	for i in 2:
		var tag="Left" if i==0 else "Right"
		var thigh="Thigh"+tag
		var shin="Shin"+tag
		var boot="Boot"+tag
		var hip:Vector3=rest[thigh].origin
		var ankle:Vector3=model.to_local(feet[i])+Vector3(0,.15,0)
		var upper:Vector3=rest[shin].origin-hip
		var lower:Vector3=rest[boot].origin-rest[shin].origin
		var ray:Vector3=(ankle-hip).normalized()
		var length=clampf(ankle.distance_to(hip),.05,upper.length()+lower.length()-.003)
		var along=(upper.length_squared()-lower.length_squared()+length*length)/(2*length)
		var forward=Vector3.BACK.slide(ray).normalized()
		var knee=hip+ray*along+forward*sqrt(maxf(0,upper.length_squared()-along*along))
		knees[i]=knee
		ankle=hip+ray*length
		joints[thigh].transform=Transform3D(Basis(Quaternion(upper.normalized(),(knee-hip).normalized()))*rest[thigh].basis,hip)
		joints[shin].transform=Transform3D(Basis(Quaternion(lower.normalized(),(ankle-knee).normalized()))*rest[shin].basis,knee)
		joints[boot].transform=rest[boot]
		joints[boot].position=ankle
		joints[boot].rotation.x=-.14*sin(PI*step_progress) if i==active_foot else 0.0
		# The back foot of a kneel rests on its toes.
		if i==1: joints[boot].rotation.x+=.9*kneel

func arm(tag,side,wrist):
	var upper="Upper"+tag
	var fore="Fore"+tag
	var hand="Hand"+tag
	var shoulder:Vector3=torso_point(model_rest[upper].origin)
	var elbow_rest:Vector3=model_rest[fore].origin
	var hand_rest:Vector3=model_rest[hand].origin
	var upper_dir:Vector3=hinge.basis*(elbow_rest-model_rest[upper].origin)
	var fore_dir:Vector3=hinge.basis*(hand_rest-elbow_rest)
	var ray:Vector3=(wrist-shoulder).normalized()
	var length=clampf(shoulder.distance_to(wrist),.08,upper_dir.length()+fore_dir.length()-.001)
	var along=(upper_dir.length_squared()-fore_dir.length_squared()+length*length)/(2*length)
	var bend_out=sqrt(maxf(0,upper_dir.length_squared()-along*along))
	# Elbow out to the side, a little down; if that would put it in the roll, swing it further out.
	var elbow=Vector3.ZERO
	for pole_dir in [Vector3(side*1.15,.18,.38),Vector3(side*1.4,-.25,-.1),Vector3(side*1.0,-.6,-.6)]:
		var pole=(hinge.basis*pole_dir).slide(ray).normalized()
		elbow=shoulder+ray*along+pole*bend_out
		if not inside_roll(elbow,.07): break
	var end=shoulder+ray*length
	var q=Quaternion(fore_dir.normalized(),(end-elbow).normalized())
	joints[upper].global_transform=model.global_transform*Transform3D(Basis(Quaternion(upper_dir.normalized(),(elbow-shoulder).normalized()))*hinge.basis*model_rest[upper].basis,shoulder)
	joints[fore].global_transform=model.global_transform*Transform3D(Basis(q)*hinge.basis*model_rest[fore].basis,elbow)
	joints[hand].global_transform=model.global_transform*Transform3D(Basis(q)*hinge.basis*model_rest[hand].basis,end)

func update(game,sound):
	game_ref=game
	game_clock=game.now
	for part in attachments: part.transform=attachments[part]
	var dt=clampf(game.now-elapsed,0,.05)
	elapsed=game.now
	var live=game.phase in ["fight","foul","down","ko","count","sick","whirl"]
	var changed=game.phase!=phase_before
	if changed:
		if game.phase in ["foul","down","ko","break","end","sick"]:
			signal_pending=true
			signal_age=0.0
		if game.phase in ["down","ko"]: count_clock=0.0
		act=""
		phase_before=game.phase
	signal_age+=dt
	count_clock+=dt
	reaction_left=move_toward(reaction_left,0.0,dt)
	var surprise=clampf(reaction_left/1.6,0.0,1.0)
	flinch_left=move_toward(flinch_left,0.0,dt)
	var flinch=clampf(flinch_left/1.0,0.0,1.0)
	if signal_pending and signal_age>=.55:
		sound.fx("whistle",.98 if game.phase=="foul" else 1.0,-12)
		signal_pending=false
	# Who he is dealing with: the man on the canvas, otherwise the middle of the two.
	var downed=null
	if game.phase=="down" and game.downed>=0: downed=game.pair[game.downed]
	elif game.phase=="ko":
		for p in game.pair:
			if p.hp<=0: downed=p
	var middle=(game.pair[0].pos+game.pair[1].pos)*.5
	if downed: middle=downed.pos+(downed.fall_dir*.5 if game.fallen_lying(downed) else Vector2.ZERO)
	# Sick man: watching him; deciding, a hand up; stopped, over to the winner to raise his glove.
	var sick_man=null
	var winner_man=null
	var since_verdict=-1.0
	var check=0.0
	var stop_hand=0.0
	var go_arm=0.0
	var hold=0.0
	if game.phase=="sick":
		sick_man=game.pair[game.sick_victim]
		winner_man=game.pair[1-game.sick_victim]
		middle=sick_man.pos
		since_verdict=game.sick_t2-game.sick_decide if game.sick_decide>=0 else -1.0
		check=smoothstep(2.5,3.3,game.sick_t2)*(1.0-smoothstep(0.0,.3,since_verdict) if since_verdict>=0 else 1.0)
		if game.sick_stop and since_verdict>=0:
			stop_hand=smoothstep(0.0,.25,since_verdict)*(1-smoothstep(.95,1.25,since_verdict))
			if since_verdict>1.0: middle=winner_man.pos
			if game.sick_lift>=0: hold=smoothstep(0.0,.4,game.sick_t2-game.sick_lift)
		elif since_verdict>=0:
			go_arm=smoothstep(1.25,1.45,since_verdict)*(1-smoothstep(2.1,2.4,since_verdict))
			middle=(game.pair[0].pos+game.pair[1].pos)*.5
		# Whistle: a long blast as he stops it, a short one to send them back to boxing.
		var before=since_verdict-dt
		if game.sick_stop and before<.05 and since_verdict>=.05: sound.fx("whistle",.94,-10)
		if not game.sick_stop and before<1.3 and since_verdict>=1.3: sound.fx("whistle",1.05,-11)
	var pushing=game.phase=="down" and downed!=null and not game.separated
	if pushing: middle=game.pair[1-downed.id].pos
	var aim=Vector3(middle.x,1.3,middle.y)-model.position
	var yaw=atan2(aim.x,aim.z)
	if game.phase in ["intro","count"]: yaw=0.0   # facing the camera before the bell
	turn_lag=lerpf(turn_lag,clampf(angle_difference(model.rotation.y,yaw),-.6,.6),1-exp(-dt*7))
	model.rotation.y=lerp_angle(model.rotation.y,yaw,1-exp(-dt*8))
	var speed=clampf(game.referee_speed/2.35,0,1) if live else 0.0
	walking=lerpf(walking,speed,1-exp(-dt*7))
	speed=walking
	gait+=dt*11*speed
	# Down on one knee beside the fallen man once he gets there.
	var near=downed!=null and not pushing and Vector2(model.position.x,model.position.z).distance_to(downed.pos)<2.6 and game.referee_speed<1.2
	kneel=move_toward(kneel,1.0 if near else 0.0,dt*(2.6 if near else 2.0))
	var kn=B.curve(kneel)
	push_w=move_toward(push_w,1.0 if pushing and game.ref_pushing else 0.0,dt*4)
	# Fight-time mannerisms.
	if game.phase=="fight":
		act_t+=dt
		if act and act_t>=act_len: act=""
		next_act-=dt
		if not act and next_act<=0: pick_act(speed)
	else:
		act=""
	var crouch=act_w("crouch",.4,.5)*(1-speed*.7)
	var rub=act_w("rub",.25,.3)
	var raise=act_w("raise",.2,.35)
	var point=act_w("point",.25,.3)
	var chop=act_w("break",.2,.3)
	var clap=act_w("clap",.15,.2)
	var location=Vector3(model.position.x,0,model.position.z)
	if not position_ready:
		last_position=location
		position_ready=true
	var velocity=(location-last_position)/maxf(dt,.001)
	last_position=location
	var acceleration=(velocity-travel_velocity)/maxf(dt,.001)
	travel_velocity=travel_velocity.lerp(velocity,1-exp(-dt*7))
	var local_acceleration=model.basis.inverse()*acceleration.limit_length(5.0)
	var inspecting=smoothstep(.35,1.3,signal_age)*(1-smoothstep(2.7,3.8,signal_age)) if game.phase in ["foul"] else 0.0
	inspecting=maxf(inspecting,check)
	var target=Vector2(-.025*speed+.018*sin(game.now*2.2)-.035*surprise+.05*flinch+local_acceleration.z*.012,
		-turn_lag*.12+sin(gait)*.065*speed+.018*sin(game.now*1.35)*(1-speed)-local_acceleration.x*.012)
	var tilt=Vector2(model.rotation.x,model.rotation.z)
	# Damped body motion gives turns and stops a short settling movement.
	body_velocity+=((target-tilt)*64-body_velocity*14)*dt
	body_velocity=body_velocity.limit_length(.9)
	tilt+=body_velocity*dt
	model.rotation.x=clampf(tilt.x,-.10,.10)
	model.rotation.z=clampf(tilt.y,-.24,.24)
	model.position.y=.073+absf(sin(gait))*.022*speed+.005*sin(game.now*2.2)-.26*crouch-.08*flinch-.34*kn+.03*clap*absf(sin(act_t*14))
	# Spine: leans in to look (crouch, kneel), a slight forward set when moving, a lazy sway.
	var hinge_target=.2*inspecting+.06*speed+.04*sin(game.now*.73)+.62*crouch+.1*flinch+.3*kn+.08*point+.05*chop
	hinge_velocity+=((hinge_target-hinge_angle)*48-hinge_velocity*11)*dt
	hinge_angle=clampf(hinge_angle+hinge_velocity*dt,-.12,.72)
	hinge_side=lerpf(hinge_side,clampf(-turn_lag*.25,-.15,.15)+.05*sin(game.now*.9)*(1-crouch),1-exp(-dt*5))
	bend_basis=Basis.from_euler(Vector3(hinge_angle,0,hinge_side))
	hinge.basis=bend_basis
	skeleton.set_bone_pose_rotation(1,bend_basis.get_rotation_quaternion())
	legs(dt)
	var t=3.0-game.wait if game.phase=="count" else -1.0
	if t>=1.12 and last_time>=0 and last_time<1.12:
		sound.fx("whistle",1,-12)
	last_time=t
	var lift=smoothstep(.57,1.10,t)*(1-smoothstep(1.48,1.93,t))
	var signal_lift=smoothstep(.12,.55,signal_age)*(1-smoothstep(1.0,1.55,signal_age))
	if game.phase!="count": lift=signal_lift
	var grasp=smoothstep(.04,.55,t)*(1-smoothstep(1.94,2.25,t))
	var spread=smoothstep(1.94,2.48,t)*(1-smoothstep(2.61,3.0,t))
	if game.phase!="count": grasp=smoothstep(0,.35,signal_age)*(1-smoothstep(1.3,1.8,signal_age))
	if game.phase in ["foul","break","end"]: spread=maxf(spread,1-smoothstep(.8,2.1,signal_age))
	if kn>0:
		grasp*=1-kn
		lift*=1-kn
	# Whistle: on his chest, up to the mouth to blow it; it follows the bend of the roll.
	var whistle_rest:Vector3=rest.Whistle.origin+Vector3(0,.595,.02)*lift
	whistle_rest=outside(whistle_rest,.05)
	var whistle_w=smoothstep(BEND_LOW,BEND_HIGH,whistle_rest.y)
	joints.Whistle.position=bend(whistle_rest)
	var whistle_turn=Basis(Quaternion.IDENTITY.slerp(bend_basis.get_rotation_quaternion(),whistle_w))
	joints.Whistle.basis=(whistle_turn*Basis.from_euler(Vector3(lerp_angle(whistle_rotation.x,-PI*.5,lift),whistle_rotation.y,whistle_rotation.z))).scaled_local(whistle_scale)
	var watched=game.pair[int(game.now/1.7)%2]
	if game.pair[0].attack>=0: watched=game.pair[0]
	elif game.pair[1].attack>=0: watched=game.pair[1]
	if downed: watched=downed
	if sick_man: watched=winner_man if hold>0 or stop_hand>0 and since_verdict>1.0 else sick_man
	var watch_position=Vector3(watched.pos.x,watched.profile.head_height*(.4 if downed else 1.0),watched.pos.y)
	var look_direction=model.basis.inverse()*(watch_position-model.to_global(Vector3(0,1.9,.45))).normalized()
	var look_target=Vector2(clampf(look_direction.x*.035,-.028,.028),clampf(look_direction.y*.03,-.022,.022))
	gaze=gaze.lerp(look_target,1-exp(-dt*12))
	# Counting: one pump of the forearm a second, in time with the count.
	var beat=0.0
	if downed and game.phase=="down": beat=fposmod(game.count_t-.9,1.0) if game.count_t>.9 else 0.0
	elif downed: beat=fposmod(count_clock-.6,1.0) if count_clock>.6 else 0.0
	# One unhurried bend of the forearm per count, smoothed so the arm has some weight to it.
	# Half speed: bends over one count, straightens over the next.
	var slow=fposmod((game.count_t-.9) if game.phase=="down" else (count_clock-.6),2.0)
	var pump_target=pow(sin(PI*slow*.5),2) if beat>0 or slow>0 else 0.0
	count_pump=lerpf(count_pump,pump_target,1-exp(-dt*3.0))
	var pump=count_pump
	var to_downed=Vector3.ZERO
	if downed: to_downed=(model.global_transform.affine_inverse()*Vector3(downed.pos.x,.6,downed.pos.y))
	for side in [-1,1]:
		var tag="Left" if side<0 else "Right"
		var arm_phase=game.now*(2.45 if side<0 else 2.9)+side*.8
		var guard_bob=sin(arm_phase)*(.05+.07*speed)+.025*sin(game.now*1.17+side)
		# Ready position: hands up in front, never idle; pumping a little as he walks.
		var wrist=Vector3(side*(.62-.05*sin(arm_phase*.72)),1.0+guard_bob+.03*sin(game.now*1.9+side),.42+side*sin(gait)*.12*speed-turn_lag*.035+.06*cos(arm_phase))
		# Hands on his knees, leaning in to look.
		var on_knee=knees[0 if side<0 else 1]+Vector3(side*.06,.12,.1)
		wrist=wrist.lerp(on_knee,crouch)
		# Rubbing his hands together in front of him.
		var rub_at=Vector3(side*(.12+.03*sin(game.now*14+side)),1.12+.03*sin(game.now*14+side*1.6),.78)
		wrist=wrist.lerp(rub_at,rub)
		# Clapping: hands meet in front and part again.
		wrist=wrist.lerp(Vector3(side*(.14+.16*absf(cos(act_t*9))),1.25,.8),clap)
		# Break / step-back gesture: both hands chop down in front.
		wrist=wrist.lerp(Vector3(side*.3,1.0+.35*absf(cos(act_t*5)),.85),chop)
		if side==act_side:
			# A body shot was clean: hand straight up.
			wrist=wrist.lerp(Vector3(side*.5,2.35+.04*sin(game.now*6),.25),raise)
			# Pointing at the fighter he is watching.
			var at=model.global_transform.affine_inverse()*Vector3(watched.pos.x,1.4,watched.pos.y)
			var reach=Vector3(at.x,0,at.z).normalized()*.95
			wrist=wrist.lerp(Vector3(side*.2+reach.x,1.55,maxf(.5,reach.z)),point)
		if side==1:
			var whistle_body=rest.Whistle.origin+Vector3(0,.595,.02)*lift
			wrist=wrist.lerp(whistle_body+Vector3(.2,-.02,.14),grasp)
		if side<0 or game.phase=="count": wrist=wrist.lerp(Vector3(side*.96,1.52,.20),spread)
		if kn>0:
			if side==1:
				# Arm out at the man on the canvas, elbow bending and straightening for each count.
				var out=Vector3(to_downed.x,0,to_downed.z).normalized()
				var straight=Vector3(side*.3,1.2,.2)+out*.85
				var bent=Vector3(side*.45,1.45,.55)
				wrist=wrist.lerp(straight.lerp(bent,pump),kn)
			else:
				wrist=wrist.lerp(knees[0]+Vector3(-.04,.14,.1),kn)
		if sick_man:
			if side==1:
				# Looking him over: a hand up in front of his face, fingers wagging "how many?".
				var face=model.global_transform.affine_inverse()*Vector3(sick_man.head.x,sick_man.head.y,sick_man.head.z)
				var near_face=Vector3(face.x*.55,clampf(face.y,1.0,1.7)+.04*sin(game.now*9),clampf(face.z*.55,.55,.95))
				wrist=wrist.lerp(near_face,check)
				# Stopping it: the hand straight up.
				wrist=wrist.lerp(Vector3(side*.42,2.38+.03*sin(game.now*7),.2),stop_hand)
				# Box on: arm straight out in front between them.
				wrist=wrist.lerp(Vector3(.12,1.4,1.05),go_arm)
			if hold>0:
				# Holding the winner's glove up: the hand on his side goes to it.
				var held=winner_man.fists[1 if winner_man.held_side>0 else 0]
				var at=model.global_transform.affine_inverse()*held
				if signf(at.x)==float(side) or (absf(at.x)<.05 and side==1):
					wrist=wrist.lerp(at-Vector3(0,.1,0),hold)
		# Both hands on the standing man's chest, walking him back.
		var shove_w=push_w
		wrist=wrist.lerp(Vector3(side*.26,1.3+.03*sin(game.now*7+side),.95+.05*sin(game.now*5)),shove_w)
		wrist=wrist.lerp(Vector3(side*.22,1.76,.62),flinch)
		wrist=outside(wrist,HAND_R)
		arm(tag,side,off_wigs(torso_point(wrist)))
		var blink=maxf(0,1-absf(fmod(game.now+.35,3.61)-.10)/.10)
		var eye="Eye"+tag
		joints[eye].basis=rest[eye].basis.scaled_local(Vector3(1+.16*surprise,1+(.22*surprise)-blink*.91,1))
		joints[eye].position=rest[eye].origin
		var pupil="Pupil"+tag
		joints[pupil].position=rest[pupil].origin+Vector3(gaze.x,gaze.y,0)
		joints[pupil].basis=rest[pupil].basis.scaled_local(Vector3(1,1-blink*.91,1))
		var brow="Brow"+tag
		joints[brow].rotation.z=rest[brow].basis.get_euler().z+side*(.10*lift+.04*sin(game.now*1.2)-.22*surprise+.12*crouch)
	var talking=(1-smoothstep(1.7,2.4,signal_age))*(.5+.5*sin(signal_age*22)) if signal_age>.75 else 0.0
	if kn>0: talking=maxf(talking,kn*pump)   # mouthing the count
	mouth_open=lerpf(mouth_open,.26+.1*(.5+.5*sin(game.now*2.2))+.72*talking+.85*lift+.4*raise+1.15*surprise,1-exp(-dt*12))
	joints.Mouth.basis=rest.Mouth.basis.scaled_local(Vector3(1-.5*lift+.35*surprise,mouth_open,1))
	joints.Mouth.position=rest.Mouth.origin+Vector3(0,-.008*talking,0)
