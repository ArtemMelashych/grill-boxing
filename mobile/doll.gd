extends RefCounted
const Actor=preload("res://actor.gd")
const B=preload("res://boxer.gd")
var bodies=[]
var shorts=[]
var faces=[]
var boots=[]
var gloves=[]
var arms=[]
var legs=[]
var skins=[]
var shadow
var stars
var scene
var custom
var current
var id

func limb(is_arm,geo):
	var node=MeshInstance3D.new()
	node.mesh=geo
	node.custom_aabb=AABB(Vector3(-16,-4,-16),Vector3(32,14,32))
	scene.add_child(node)
	node.set_instance_shader_parameter("arm",is_arm)
	return node

func _init(pack,i,geo):
	id=i
	scene=pack
	for k in 3:
		var tag="P%dK%d"%[i,k]
		var body=pack.find_child(tag,true,false)
		bodies.append(body)
		shorts.append(pack.find_child("Shorts"+tag,true,false))
		var parts={}
		for key in ["Face","nose","mouth","Beard" if k==1 else "Ribbon","e0","e1","brow0","brow1","socket0","socket1","cut0","cut1","bruise0","bruise1"]:
			parts[key]=body.find_child(key+tag,true,false)
		faces.append(parts)
		var skin=pack.find_child("Skin"+str(k),true,false)
		skin.hide()
		var base=skin.get_child(0).mesh.surface_get_material(0)
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://limb.gdshader")
		mat.set_shader_parameter("skin",base.albedo_texture)
		mat.set_shader_parameter("tint",base.albedo_color)
		skins.append(mat)
	for j in 2:
		boots.append(pack.find_child("Boot%d%d"%[i,j],true,false))
		gloves.append(pack.find_child("Glove%d%d"%[i,j],true,false))
		arms.append(limb(true,geo))
		legs.append(limb(false,geo))
	stars=pack.find_child("Stars",true,false)
	shadow=pack.find_child("Shade",true,false)
	if i:
		stars=stars.duplicate()
		shadow=shadow.duplicate()
		pack.add_child(stars)
		pack.add_child(shadow)
	shadow.rotation.x=-PI/2
	shadow.get_child(0).cast_shadow=0

# The shadow pass costs a draw per caster: only the big moving shapes are worth it,
# face details and boots stay out (the blob shadow covers the feet).
func shadow_casters():
	var parts=[]
	for k in 3:
		parts+=bodies[k].get_children()
		parts.append(shorts[k])
		parts+=shorts[k].find_children("*","GeometryInstance3D",true,false)
	for g in gloves:
		parts.append(g)
		parts+=g.find_children("*","GeometryInstance3D",true,false)
	for part in parts+arms+legs:
		if part is GeometryInstance3D: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func select(data):
	if current==data: return
	current=data
	if custom:
		custom.rig.queue_free()
		custom=null
	if data.model:
		custom=Actor.new()
		custom.setup(scene,data)
	for k in 3:
		bodies[k].visible=not custom and k==data.model_index
		shorts[k].visible=bodies[k].visible
	for part in arms+legs+boots+gloves: part.visible=not custom
	if not custom:
		for part in arms+legs:
			part.material_override=skins[data.model_index]
			part.set_instance_shader_parameter("arm",part in arms)

func deform(node,start,root,joint,tip):
	node.set_instance_shader_parameter("start",start)
	node.set_instance_shader_parameter("root",root)
	node.set_instance_shader_parameter("joint",joint)
	node.set_instance_shader_parameter("tip",tip)

func draw(a,game,jaw):
	select(a.profile)
	var k=a.profile.model_index
	var now=game.now
	var fall=B.curve(a.down/(1.39 if a.over else .67))
	var ground=-.66 if a.cleared else 0.0
	var fd=a.fall_dir
	var d=a.dir
	var side=-d.orthogonal()
	var base=a.pos
	shadow.position=B.xyz(base+fd*fall*.85,ground+.007)
	shadow.scale.x=(1+.8*fall)/(1+.22*(a.lift-ground))
	stars.visible=fall>.5 or a.broken>0
	stars.position=B.xyz(base+fd*fall*1.57,(1.18+cos(fall*1.55)*1.78 if fall>.5 else 3.13)+a.lift)
	stars.rotation.y=now*4
	if custom:
		custom.update(a,game.phase=="pause")
		return
	var body=bodies[k]
	var f=faces[k]
	var face=atan2(d.x,d.y)
	var hook=a.attack==1
	var upper=a.attack==2
	var turn=.65*a.ext-.37*a.wind if hook else (.37*a.ext-.24*a.wind if upper else -.25*a.ext+.055*a.wind)
	var angle=face-d.x*(.89 if game.phase=="intro" else .48)+.062*a.gait*sin(a.walk)+a.tilt+turn
	var hip_yaw=face-.68+turn*.55+.08*a.gait*sin(a.walk+.6)
	body.position=B.xyz(base,lerpf(a.y,.454,fall)+a.lift)
	var lean=a.bend*(1-fall)
	var slip=a.slip*(1-fall)
	body.basis=Basis.from_euler(Vector3(d.y*lean*.84+slip.y,angle,-d.x*lean*.84-slip.x),EULER_ORDER_ZXY)
	if fall:
		var final=Basis(B.xyz(fd.orthogonal(),0).normalized(),1.55)*Basis(Vector3.UP,atan2(-fd.x,-fd.y)+a.spin*.32)
		body.basis=body.basis.slerp(final,fall)*Basis(Vector3.UP,(1.44 if a.over else .76)*a.spin*sin(fall*PI))
	shorts[k].position=B.xyz(base,a.y-.81-.31*fall+a.lift)
	shorts[k].basis=Basis.from_euler(Vector3(fd.y*fall*.46,hip_yaw,-fd.x*fall*.46),EULER_ORDER_ZXY)
	var since=now-a.hurt
	var fatigue=B.sat(1-a.energy/70)+.45*(1-a.hp/100)
	var pain=1-B.curve((since-.08)/.47)
	var wince=1-B.curve((since-.085)/.14)
	var grunt=pain*(.72+.28*sin(since*34))
	var breath=.5+.5*sin(now*(5+fatigue*2))
	var blink=B.curve((cos(now*2.33+id*2)-.982)/.018)
	f.mouth.scale=Vector3(1-.39*grunt-.12*fatigue+.08*a.wind,.57+1.66*jaw if jaw>=0 else .88+.19*breath+1.31*grunt+.54*fatigue*breath+.45*fall,1)
	f.mouth.rotation.z=.085*a.wind+(.23 if a.strike else -.23)*pain
	var talk=B.sat((f.mouth.scale.y-.88)/1.3)
	f.nose.position.y=(1.085 if k==1 else 1.02)+.024*blink+.016*pain-.022*talk
	f.nose.scale=Vector3(1+.16*talk-.08*blink+.2*pain,1-.12*talk+.22*blink,1+.1*talk)
	f.nose.rotation.z=.18*talk*sin(now*23+id)+.12*pain*sin(since*40)
	if k==1: f.Beard.position.y=-.032*(f.mouth.scale.y-1)
	else:
		f.Ribbon.rotation.x=.14*sin(now*9)+a.gait*.39+.43*a.ext
		f.Ribbon.rotation.y=.24*sin(now*6)+.22*a.vel.dot(d.orthogonal())
	f.Face.rotation=Vector3(.011*sin(now*5)-.013*wince,.09*d.x-.16*turn,signf(d.x)*a.hit*.57+.038*sin(now*4)+a.tilt*.29)
	if a.strike==2 and not fall: body.rotate_object_local(Vector3.RIGHT,-.235*pain)
	for j in 2:
		var s=2*j-1
		var trauma=a.damage[j]+a.damage[1-j]*.31
		var swell=B.sat((trauma-.88)/5.2)
		var eye=f["e"+str(j)]
		eye.scale.y=clampf(1-.6*swell-.2*a.guard-.11*fatigue-.14*a.wind-.87*wince-.91*blink-.88*fall,.065,1)
		eye.position.y=1.17+.017*swell
		var brow=f["brow"+str(j)]
		brow.position.y=1.273+.028*eye.scale.y+.046*pain-.026*a.wind
		brow.rotation.z=s*(.17*a.guard-.56*pain-.28*fatigue+.17*a.ext)
		var socket=f["socket"+str(j)]
		socket.visible=swell>.025
		socket.scale.y=maxf(.01,swell)
		f["bruise"+str(j)].visible=trauma>.83
		f["bruise"+str(j)].scale=Vector3.ONE*(.78+.36*B.sat(trauma/5))
		f["cut"+str(j)].visible=a.received>=5+j*2
		var foot=a.feet[j]
		if a.down:
			foot=foot.lerp(B.xyz(base-fd*.51+fd.orthogonal()*s*.26,.13+.38*sin(PI*fall)+s*.1*sin(TAU*fall)),B.curve(a.down/.32))
			foot.y+=a.lift
		boots[j].position=foot
		boots[j].rotation=Vector3(-a.feet[j].y*1.3,face-.22+.27*s+(.38*a.ext if not j else 0.0),-fd.x*fall*1.07)
		var hip=B.xyz(base+Vector2(cos(hip_yaw),-sin(hip_yaw))*.205*s,a.y-.106-.37*fall+a.lift)
		var ankle=foot+boots[j].basis*Vector3(0,.255,-.035)
		var knee=hip.lerp(ankle,.53)+B.xyz(d*.115*(1-fall),.028)
		deform(legs[j],hip,hip.lerp(knee,.38),knee,ankle)
		var active=mini(a.attack,1)==j
		var up=B.sat(a.wind*.75+a.ext) if active and hook else 0.0
		var shoulder=B.xyz(base+side*s*.418*cos(turn)+d*(a.bend*.48+turn*s*.418)+Vector2(sin(slip.x),sin(slip.y))*.56,a.y+.56+(.19*a.ext if active else 0.0)+up*.16)
		shoulder=shoulder.lerp(B.xyz(base+fd*fall*.59+fd.orthogonal()*s*fall*.278,.54),fall)
		shoulder.y+=a.lift
		var end=base+fd*fall*(.32 if j else 1.04)+fd.orthogonal()*s*fall*.66
		var glove=a.fists[j].lerp(B.xyz(end.clamp(Vector2(-4.37,-2.32),Vector2(4.37,2.32)),.231),fall)
		if a.over:
			var arc=sin(PI*fall)
			glove=shoulder+B.xyz(fd.orthogonal()*s*(.41+.38*arc)+fd*(-.28 if j else .44),-.31+.77*arc)
		else: glove.y+=a.lift
		var axis=shoulder.direction_to(glove)
		var wrist=glove-axis*.216
		var pole=B.xyz(side*s*.76-d*.48,-1)
		if up: pole=pole.lerp(B.xyz(side,.22),up)
		if active and upper: pole=pole.lerp(B.xyz(-d*.27,-1),B.sat(a.wind+a.ext))
		pole= pole.slide(axis).normalized()
		var elbow=shoulder.lerp(wrist,.49)+pole*sqrt(maxf(.003,.506*.506-shoulder.distance_squared_to(wrist)*.25))*(1-fall)
		elbow.y=maxf(ground+.126,elbow.y)
		var aim=elbow.direction_to(glove)
		var inside=B.xyz(base+d*a.bend*.4+fd*fall*.58,shoulder.y-.055)
		deform(arms[j],shoulder.lerp(inside,.44),shoulder.lerp(inside,-.105),elbow,glove-aim*.17)
		gloves[j].position=glove
		gloves[j].basis=Basis(Quaternion(Vector3.BACK,aim))*Basis(Vector3.BACK,s*.54+(-1.42*a.ext if active and upper else up*.62))
		gloves[j].scale=Vector3.ONE*(1.09+(a.ext*.05 if active else 0.0))