extends RefCounted
const Actor=preload("res://actor.gd")
const B=preload("res://boxer.gd")
const Gear=preload("res://gear.gd")
var gear=[]         # shop items worn (ids from Gear.ITEMS)
var gear_nodes=[]   # per model: id -> node
var glasses_style=0
var glasses_state=0 # 0 whole, 1 half a lens gone, 2 smashed
var debris=[]       # broken bits of the glasses, falling
# The hat's floppy top and pompom on springs: they lag behind his moves, wobble and settle,
# and droop toward the floor when he leans or falls.
var hat_ang=Vector2.ZERO
var hat_spin=Vector2.ZERO
var tip_ang=Vector2.ZERO
var tip_spin=Vector2.ZERO
var hat_last=Vector3.INF
var hat_vel=Vector3.ZERO
var hat_now=0.0

func update_hat(game,k):
	var g=gear_nodes[k]
	var flop:Node3D=g.flop
	if not flop.is_inside_tree(): return
	var dt=clampf(game.now-hat_now,0.0,.05)
	hat_now=game.now
	var at=flop.global_position
	if dt<=0.: return
	if hat_last==Vector3.INF or at.distance_squared_to(hat_last)>1.:
		hat_last=at
		hat_vel=Vector3.ZERO
		return
	var vel=(at-hat_last)/dt
	var acc=((vel-hat_vel)/dt).limit_length(60.0)
	hat_last=at
	hat_vel=vel
	# Felt acceleration (with gravity) in the hat's own frame: the top leans against it.
	var felt=g.hat.global_basis.orthonormalized().inverse()*(acc+Vector3(0,9.8,0))
	var goal=Vector2(clampf(felt.z*.048,-.5,.87),clampf(-felt.x*.055,-.96,.96))
	for n in 2:
		var h=dt*.5
		hat_spin+=(-(hat_ang-goal)*90.0-hat_spin*5.5)*h
		hat_ang+=hat_spin*h
		tip_spin+=(-(tip_ang-goal*1.2-hat_spin*.05)*150.0-tip_spin*4.5)*h
		tip_ang+=tip_spin*h
	hat_ang=hat_ang.clamp(Vector2(-1,-1),Vector2(1,1))
	tip_ang=tip_ang.clamp(Vector2(-1.1,-1.1),Vector2(1.1,1.1))
	flop.basis=Basis.from_euler(Vector3(flop.get_meta("rest")+hat_ang.x,0,flop.get_meta("rest_z",0.0)+hat_ang.y))
	g.tip.basis=Basis.from_euler(Vector3(tip_ang.x-hat_ang.x*.3,0,tip_ang.y-hat_ang.y*.3))

# A punch to the face: the first knocks half a lens out, the second smashes the glasses.
# Where the drawn mouth is and which way the face points: [point, forward], or null.
func mouth_at(a):
	if custom or concealed: return null
	var parts=faces[a.profile.model_index]
	var m:Node3D=parts.mouth
	if not m or not m.is_inside_tree(): return null
	var fwd=(parts.Face.global_basis*Vector3.BACK).normalized()
	return [m.global_position+fwd*.05,fwd]

func glasses_hit(a):
	if not "glasses" in gear or glasses_state>=2: return
	var g=gear_nodes[a.profile.model_index]
	glasses_state+=1
	if glasses_state==1: drop(g.shard,a,1.0)
	else:
		for m in g.glasses.get_children():
			if not m.top_level: drop(m,a,1.6)

func drop(m:Node3D,a,force:float):
	var at=m.global_transform
	m.top_level=true
	m.global_transform=at
	var back=-B.xyz(a.dir,0)
	var out=Vector3(randf_range(-1,1),randf_range(.6,1.6),randf_range(-1,1))
	debris.append({node=m,vel=(back*1.2+out)*force*randf_range(.8,1.3),spin=Vector3(randf_range(-14,14),randf_range(-14,14),randf_range(-14,14)),life=3.5})

func update_glasses(game,k):
	if game.phase=="intro" and glasses_state>0:
		glasses_state=0
		debris.clear()
		for m in gear_nodes[k].glasses.get_children():
			m.top_level=false
			m.transform=m.get_meta("home")
			m.visible=true
	var dt=1.0/60.0
	for d in debris:
		if d.life<=0: continue
		d.life-=dt
		var m:Node3D=d.node
		var t=m.global_transform
		d.vel.y-=9.8*dt
		t.origin+=d.vel*dt
		if t.origin.y<.015:
			t.origin.y=.015
			d.vel=Vector3(d.vel.x*.5,-d.vel.y*.3,d.vel.z*.5)
			d.spin*=.5
		t.basis=Basis.from_euler(d.spin*dt)*t.basis
		m.global_transform=t.orthonormalized()
		if d.life<=0: m.visible=false
var bodies=[]
var shorts=[]
var faces=[]
var boots=[]
var socks=[]
var gloves=[]
var wraps=[]
var silk:Node3D
var silk_speed=Vector3.ZERO

func dress_hands(a):
	var on="wraps" in gear
	for j in 2:
		var hand=wraps[j]
		for part in gloves[j].get_children():
			if part is GeometryInstance3D and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
			part.visible=on if part==hand else not on
		if on:
			hand.material_override.set_shader_parameter("saturation",minf(1.,a.wrap_hits[j]*.145))
var shells=[]
var loaded_pad=[false,false]
var elbows=[Vector3.ZERO,Vector3.ZERO]
var hull=Transform3D.IDENTITY
var hull_kind=0
var concealed=false
const HEIGHTS=[1.49,1.22,1.39,1.53,1.49]
const RADII=[.449,.47,.55,.49,.45]
const TOP_RADII=[.449,.475,.455,.51,.43]
const WINTER_ATLAS=preload("res://ogre_winter_atlas.png")
const WINTER_HAT_SHADER=preload("res://winter_hat.gdshader")
var winter_hat_white:ShaderMaterial
var winter_hat_sway:=Vector2.ZERO
var winter_hat_velocity:=Vector2.ZERO
var winter_hat_last_position:=Vector3.ZERO
var winter_hat_last_hurt:=-1.0
var winter_hat_tracking_started:=false

# Work in the tilted body frame, including the pose on the canvas.
func clearance(point:Vector3,radius:float,outside:Vector3) -> Vector3:
	var h=clampf((point-hull.origin).dot(hull.basis.y),.24,HEIGHTS[hull_kind])
	var delta=point-(hull.origin+hull.basis.y*h)
	var limit=radius+lerpf(RADII[hull_kind],TOP_RADII[hull_kind],smoothstep(.38,1.06,h))
	var sq=delta.length_squared()
	if sq>=limit*limit: return Vector3.ZERO
	if sq<.00001: return outside*limit
	return delta*(limit/sqrt(sq)-1.0)

# Resolve after both animated body transforms are current. Keep combat hitboxes independent.
const GLOVE_SOLID=.52   # glove centres never closer than this
const GLOVE_TOUCH=.6   # padding starts to squash inside this
func fit_gloves(a,opponent,ropes):
	if custom: return
	for j in 2:
		var g=gloves[j]
		var outside=B.xyz(-a.dir.orthogonal()*(2*j-1),0)
		var original=g.position
		var offset=g.basis.z*.042
		var thumb=g.basis*Vector3(.158*(2*j-1),-.104,.026)
		var cuff=-g.basis.z*.215
		for iteration in 3:
			var start=g.position
			for index in 2:
				var target=opponent if index==0 else self
				if target.custom or target.concealed: continue
				g.position+=target.clearance(g.position+offset,.245,outside)
				g.position+=target.clearance(g.position+thumb,.099,outside)
				g.position+=target.clearance(g.position+cuff,.162,outside)
			if start.is_equal_approx(g.position): break
		# Glove against glove: they meet face to face instead of passing through, each giving way half,
		# and the padding squashes flat where they press.
		if not opponent.custom and not opponent.concealed:
			for og in opponent.gloves:
				var d=g.position-og.position
				var dist=d.length()
				if dist<GLOVE_TOUCH and dist>.001:
					var n=d/dist
					if dist<GLOVE_SOLID: g.position+=n*(GLOVE_SOLID-dist)*.5
					var normal=g.basis.inverse()*(-n)
					var squash=clampf((GLOVE_TOUCH-dist)*.55,0.0,.05)
					shells[j].material_override.set_shader_parameter("press",Vector4(normal.x,normal.y,normal.z,squash))
					loaded_pad[j]=true
		if not a.over:
			g.position=ring_clearance(g.position,g.basis,j,ropes)
		var push=g.position-original
		if push.length_squared()>.000001:
			arms[j].set_instance_shader_parameter("joint",elbows[j]+push*.48)
			arms[j].set_instance_shader_parameter("tip",g.position-g.basis.z.normalized()*.17)

# Project the palm, thumb and the two rims of the cuff onto the ring axes.
# Do this after glove/body separation, which can move the drawn glove well
# beyond the simulation fist. Most frames never reach the narrow phase.
static func ring_clearance(p:Vector3,axes:Basis,hand:int,ropes:Array) -> Vector3:
	if p.y>.39 and absf(p.x)<B.ROPE.x-.64 and absf(p.z)<B.ROPE.y-.64: return p
	var sign_hand=2*hand-1
	var thumb=axes*Vector3(.158*sign_hand,-.101,.015)
	var palm=axes*Vector3(-.013*sign_hand,.006,.064)
	var rim=Vector3(Vector2(axes.x.x,axes.y.x).length(),Vector2(axes.x.y,axes.y.y).length(),Vector2(axes.x.z,axes.y.z).length())*.148
	var low=(palm-Vector3.ONE*.257).min(thumb-Vector3.ONE*.142)
	var high=(palm+Vector3.ONE*.257).max(thumb+Vector3.ONE*.142)
	low=low.min(-axes.z*.279-rim).min(-axes.z*.131-rim)
	high=high.max(-axes.z*.279+rim).max(-axes.z*.131+rim)
	p.y=maxf(p.y,.008-low.y)
	for axis in 2:
		var c=Vector3.AXIS_X if axis==0 else Vector3.AXIS_Z
		var side=signf(p[c])
		var extent=high[c] if side>0 else -low[c]
		var near=absf(p[c])+extent
		if near<B.ROPE[axis]-.27: continue
		var r=ropes[axis*2+int(side>0)]
		var span=B.ROPE[1-axis]
		var along=p.z if axis==0 else -p.x
		var start=along+(low.z if axis==0 else -high.x)
		var end=along+(high.z if axis==0 else -low.x)
		# Same triangular deflection as rope.gdshader, evaluated across
		# the whole glove. Only allow the space the rope has actually yielded.
		var w=clampf(minf((span+start)/(span+r.at),(span-end)/(span-r.at)),0,1)
		var limit=B.ROPE[axis]+.50
		for line in 4:
			var h=B.ROPE_LOW+line*B.ROPE_STEP
			var sag=r.sag*B.ROPE_LOAD[line]
			if p.y+high.y<minf(h,h-sag)-B.ROPE_RADIUS or p.y+low.y>maxf(h,h-sag)+B.ROPE_RADIUS: continue
			var bend=r.bend*lerpf(1,B.ROPE_LOAD[line],B.sat(r.sag*6))
			limit=minf(limit,B.ROPE[axis]+minf(bend,bend*w)-B.ROPE_RADIUS-.008)
		p[c]=side*minf(absf(p[c]),limit-extent)
	# The padded posts are .343 x .350 m in boxing.glb.
	if p.y+low.y<2.06:
		var limits=B.ROPE-Vector2(.178,.18)
		var x=absf(p.x)+(high.x if p.x>0 else -low.x)-limits.x
		var z=absf(p.z)+(high.z if p.z>0 else -low.z)-limits.y
		if x>0 and z>0:
			if x<z: p.x-=signf(p.x)*x
			else: p.z-=signf(p.z)*z
	return p

var arms=[]
var legs=[]
var skins=[]
var shadow
var stars
var birds=[]   # {node, home, wings:[l,r]}
var dizzy_t=-1.0   # seconds the birds have been out (-1: not shown)
var dizzy_at=0.0
var scene
var custom
var current
var id

func limb(is_arm,geo):
	var node=MeshInstance3D.new()
	node.mesh=geo
	node.custom_aabb=AABB(Vector3(-16,-4,-16),Vector3(32,14,32))
	scene.add_child(node)
	node.set_instance_shader_parameter("arm",1.0 if is_arm else 0.0)
	return node

const EYE_SHADER=preload("res://eye.gdshader")
const SWELL_SHADER=preload("res://swelling.gdshader")
static var ball:SphereMesh
const LID_SHADER=preload("res://lid.gdshader")
const PUPIL_SHADER=preload("res://pupil.gdshader")
# Eyelid skin per model: sausage, pickle, squash, shawarma.
const LID_SKIN=[Color(.68,.26,.17),Color(.36,.55,.18),Color(.25,.4,.16),Color(.92,.74,.48),Color(.76,.60,.31)]
# Live expression per eye, eased toward the target each frame:
# upper lid closure, its tilt, lower lid closure, brow lift, brow angle.
var expr=[[.2,0.0,0.0,0.0,-.06,0.0],[.2,0.0,0.0,0.0,-.06,0.0]]
var expr_time=0.0
# A super hook knocks out one upper tooth: it flies onto the canvas and leaves a gap.
# A hard shot marks the face at once: [eye 0, eye 1 (hard hits land there), lips], 0..1.
var knock=[0.0,0.0,0.0]
const COUNT_SWAY=.6   # wobble on the knee before a counted-out fighter topples
# Three big upper teeth; each landed super hook knocks one out onto the canvas.
const TOOTH_ORDER=[1,2,0]
var teeth_lost=0
var open_smooth=0.0   # mouth opening, eased: the inside colour and tongue must not flicker
var open_at=-1.0
var inside=0.0   # 0 black slit .. 1 beige inside; switched with hysteresis so it never pulses
var inside_on=false
var loose=[]   # knocked-out teeth: {node, vel, spin, flying}

# Average the normals of coincident vertices: the baked face parts were flat-shaded and showed facets up close.
static func smooth(mi:MeshInstance3D):
	var src=mi.mesh
	var out=ArrayMesh.new()
	for s in src.get_surface_count():
		var a=src.surface_get_arrays(s)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var sum={}
		for i in v.size():
			var key=Vector3i((v[i]*4000).round())
			sum[key]=sum.get(key,Vector3.ZERO)+n[i]
		for i in v.size(): n[i]=sum[Vector3i((v[i]*4000).round())].normalized()
		a[Mesh.ARRAY_NORMAL]=n
		a[Mesh.ARRAY_TANGENT]=null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		out.surface_set_material(s,src.surface_get_material(s))
	mi.mesh=out

# Rounder eyes, blood-filling whites, shaded swellings and a glossy cut instead of flat low-poly parts.
func upgrade(parts,k=0):
	if not ball:
		ball=SphereMesh.new()
		ball.radius=.5
		ball.height=1
		ball.radial_segments=28
		ball.rings=14
	for j in 2:
		var eye=parts["e"+str(j)]
		var meshes=eye.find_children("*","MeshInstance3D",false,false)
		meshes.sort_custom(func(x,y): return x.get_aabb().size.x>y.get_aabb().size.x)
		for m in meshes:
			var box=m.get_aabb()
			var mat=m.get_active_material(0)
			m.mesh=ball
			m.position=box.get_center()
			m.scale=box.size
			m.material_override=mat
		var white=ShaderMaterial.new()
		white.shader=EYE_SHADER
		meshes[0].material_override=white
		parts["sclera"+str(j)]=meshes[0]
		# Iris and pupil glide inside the white; the eye itself stays put on the face.
		for m in meshes.slice(1): m.set_meta("rest",m.position)
		parts["pupils"+str(j)]=meshes.slice(1)
		parts["eye_w"+str(j)]=meshes[0].scale.x
		# Eyelids: an upper and a lower shell on the eyeball that swing shut over it.
		# The iris sticks out of the white, so it is clipped where a lid covers it.
		# Iris, pupil and highlight become one painted iris (saves two draws per eye).
		var iris=meshes[1]
		var dot_=meshes[2]
		var spark=meshes[3]
		var pm=ShaderMaterial.new()
		pm.shader=PUPIL_SHADER
		pm.set_shader_parameter("iris",iris.get_active_material(0).albedo_color)
		pm.set_shader_parameter("pupil",dot_.get_active_material(0).albedo_color)
		pm.set_shader_parameter("rough",iris.get_active_material(0).roughness)
		pm.set_shader_parameter("pupil_r",Vector2(dot_.scale.x/iris.scale.x,dot_.scale.y/iris.scale.y)*.5)
		var at=(spark.position-iris.position)
		pm.set_shader_parameter("spark",Vector4(at.x/iris.scale.x,at.y/iris.scale.y,.5*spark.scale.x/iris.scale.x,.5*spark.scale.y/iris.scale.y))
		iris.material_override=pm
		dot_.hide()
		spark.hide()
		parts["pupils"+str(j)]=[iris]
		var holder=Node3D.new()
		holder.scale=meshes[0].scale*Vector3(1.07,1.07,1.4)
		eye.add_child(holder)
		var skin=ShaderMaterial.new()
		skin.shader=LID_SHADER
		skin.set_shader_parameter("skin",LID_SKIN[k])
		var lid=MeshInstance3D.new()
		lid.mesh=ball
		lid.material_override=skin
		lid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(lid)
		parts["lidroot"+str(j)]=holder
		# Thicker brows, as in the reference sheet.
		parts["brow"+str(j)].scale=Vector3(.6,.76,1.0)   # shorter AND flatter: x alone made the arc steep
		parts["brow"+str(j)].set_meta("x",parts["brow"+str(j)].position.x)
		parts["brow"+str(j)].set_meta("rz",parts["brow"+str(j)].rotation.z)
		# The baked lids were flat discs stretched in y; a soft mound around the eye reads as a real shiner.
		var socket=parts["socket"+str(j)]
		for m in socket.find_children("*","MeshInstance3D",false,false): m.hide()
		var puff=MeshInstance3D.new()
		puff.mesh=ball
		var mat=ShaderMaterial.new()
		mat.shader=SWELL_SHADER
		puff.material_override=mat
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		socket.add_child(puff)
		parts["lids"+str(j)]=puff
		for m in parts["cut"+str(j)].find_children("*","MeshInstance3D",false,false):
			smooth(m)
			var blood=StandardMaterial3D.new()
			blood.albedo_color=Color("7d0914")
			blood.roughness=.12
			blood.metallic_specular=.9
			blood.rim_enabled=true
			blood.rim=.35
			m.material_override=blood
		for key in ["brow"+str(j)]:
			for m in parts[key].find_children("*","MeshInstance3D",false,false): smooth(m)
	for m in parts.nose.find_children("*","MeshInstance3D",false,false): smooth(m)
	for m in parts.mouth.find_children("*","MeshInstance3D",false,false): smooth(m)
	# Mouth injuries on the modelled mouth: a bruised, swollen lip that splits and bleeds,
	# and the gap a knocked-out tooth leaves. Lips, teeth, tongue by width.
	var side=1.0 if id%2==0 else -1.0
	# Lips and their injuries follow the mouth but not its squash: they live on a sibling node.
	var lips=Node3D.new()
	parts.mouth.get_parent().add_child(lips)
	parts["lips"]=lips
	var bits=parts.mouth.find_children("*","MeshInstance3D",false,false)
	bits.sort_custom(func(x,y): return x.get_aabb().size.x>y.get_aabb().size.x)
	# The white gum shield (Artem wants it back): shown only with the mouth open.
	bits[1].visible=false
	var guard=StandardMaterial3D.new()
	guard.albedo_color=Color(.97,.97,.95)
	guard.roughness=.7
	bits[1].material_override=guard
	parts["guard"]=bits[1]
	parts["teeth"]=[bits[2]]   # tongue, hidden while the lips are shut
	# Teeth wear an ivory enamel texture (Artem's picture), projected so the cut pieces need no UVs.
	var enamel=StandardMaterial3D.new()
	enamel.albedo_texture=preload("res://teeth.jpg")
	enamel.uv1_triplanar=true
	enamel.uv1_scale=Vector3(4,4,4)
	enamel.roughness=.3
	enamel.rim_enabled=true
	enamel.rim=.25
	var upper=[]
	for n in 3:
		# The old bar cut in three: same shape, narrowing toward the corners of the mouth.
		var bar=bits[1].get_aabb()
		var shape=slice_mesh(bits[1].mesh,bar.position.x+bar.size.x*n/3.0,bar.position.x+bar.size.x*(n+1)/3.0)
		var t=MeshInstance3D.new()
		t.mesh=shape
		t.material_override=enamel
		t.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.transform=bits[1].transform
		parts.mouth.add_child(t)
		upper.append(t)
	parts["upper"]=upper
	# A raised rim of the character's own skin round the mouth, as in the reference sheet.
	var skin_mesh=parts.Face if parts.Face is MeshInstance3D and parts.Face.mesh else null
	var skin_size=INF if skin_mesh else 0.0
	for m in parts.Face.find_children("*","MeshInstance3D",false,false):
		var sz=m.get_aabb().size
		if sz.x*sz.y*sz.z>skin_size:
			skin_size=sz.x*sz.y*sz.z
			skin_mesh=m
	var ring=TorusMesh.new()
	ring.inner_radius=.63
	ring.outer_radius=1.0
	ring.rings=32
	ring.ring_segments=10
	var rim=MeshInstance3D.new()
	rim.mesh=ring
	rim.rotation.x=PI*.5
	# Cartoon lips: a wide, flat swell of skin whose outer slope melts into the face.
	rim.scale=Vector3(.30,.06,.135)
	rim.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lipmat=skin_mesh.get_active_material(0).duplicate() if skin_mesh else bits[0].get_active_material(0).duplicate()
	rim.material_override=lipmat
	rim.visible=false   # Artem: no ring round the mouth
	lips.add_child(rim)
	parts["rim"]=rim
	# Only the upper lip stands out a little: a soft swell of skin over the mouth.
	var upper_lip=MeshInstance3D.new()
	upper_lip.mesh=ball
	upper_lip.material_override=lipmat
	upper_lip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	upper_lip.visible=false   # replaced by a bulge pushed out of the body mesh itself
	lips.add_child(upper_lip)
	parts["upperlip"]=upper_lip
	lipmat=ShaderMaterial.new()
	lipmat.shader=preload("res://mouth.gdshader")
	# Cartoon mouth: black slit when shut, a shaded beige cavity when open (mouth.gdshader).
	bits[0].material_override=lipmat
	parts["lipmat"]=lipmat
	set_mouth_box(bits[0])
	var lump=MeshInstance3D.new()
	lump.mesh=ball
	var swollen=ShaderMaterial.new()
	swollen.shader=SWELL_SHADER
	lump.material_override=swollen
	lump.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lump.position=Vector3(side*.1,-.05,.012)
	lump.visible=false
	lips.add_child(lump)
	parts["lipswell"]=lump
	var blood=StandardMaterial3D.new()
	blood.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	blood.albedo_color=Color(.55,.02,.06)
	var drip=MeshInstance3D.new()
	var drop=CapsuleMesh.new()
	drop.radius=.009
	drop.height=.06
	drop.radial_segments=6
	drop.rings=2
	drip.mesh=drop
	drip.material_override=blood
	drip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hang=Node3D.new()
	hang.position=Vector3(side*.13,-.07,.03)
	hang.add_child(drip)
	drip.position=Vector3(0,-.03,0)
	hang.visible=false
	lips.add_child(hang)
	parts["lipdrip"]=hang
	var hole=MeshInstance3D.new()
	var box=BoxMesh.new()
	box.size=Vector3(.044,.05,.012)
	hole.mesh=box
	var dark=StandardMaterial3D.new()
	dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color=Color(.2,.03,.05)
	hole.material_override=dark
	hole.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.position=Vector3(side*.05,.036,.036)
	hole.visible=false
	lips.add_child(hole)
	parts["toothgap"]=hole

func upgrade_glove(g,hand):
	var meshes=g.find_children("*","MeshInstance3D",true,false)
	meshes.sort_custom(func(x,y): return x.get_aabb().size.z>y.get_aabb().size.z)
	for m in meshes.slice(1): smooth(m)
	var shell=meshes[0]
	var src=shell.get_active_material(0)
	shell.mesh=preload("res://glove_shape.gd").mesh(hand)
	shells.append(shell)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://glove.gdshader")
	mat.set_shader_parameter("skin",src.albedo_texture)
	mat.set_shader_parameter("tint",src.albedo_color)
	mat.set_shader_parameter("handed",float(2*hand-1))
	shell.material_override=mat

# Shawarma (model 3): body and filling come from shawarma.glb (built in Blender by
# shawarma/shawarma.py); the face, shorts and limb skin are copies of the sausage's, so
# eyes, bruises, swelling and cuts work the same. Its face sits higher, as in the concept.
const SHAWARMA=preload("res://shawarma.glb")
const FACE_LIFT=.25
const LAVASH=Color(.98,.84,.6)
var filling
var filling_rest:=Transform3D()
var filling_swing:=Vector3.ZERO
var filling_vel:=Vector3.ZERO
var last_head:=Vector3.ZERO
# Bits of filling that fly out of the top on a clean hit: a fixed pool, reused in turn.
var crumbs=[]
var crumb_next=0
var floor_y=0.0

func rename_tag(node,old,new):
	node.name=String(node.name).replace(old,new)
	for c in node.get_children(): rename_tag(c,old,new)

func add_shawarma(pack,i):
	var tag="P%dK3"%i
	var sausage=pack.find_child("P%dK0"%i,true,false)
	var body=Node3D.new()
	body.name=tag
	sausage.get_parent().add_child(body)
	var model=SHAWARMA.instantiate()
	body.add_child(model)
	for m in model.find_children("*","MeshInstance3D",true,false):
		for s in m.mesh.get_surface_count():
			var mat=m.mesh.surface_get_material(s)
			# The lavash and meat carry their colours as vertex colours.
			if mat is BaseMaterial3D and m.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]:
				mat.vertex_color_use_as_albedo=true
			# Food pictures are cut-outs: clip the clear pixels, show both sides of leaves and shreds.
			if mat is BaseMaterial3D and mat.resource_name=="food":
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold=.5
				mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	filling=model.find_child("Filling",true,false)
	filling_rest=filling.transform
	var sources=model.find_child("Crumbs",true,false).get_children()
	for n in 12:
		var bit=sources[(n*7)%sources.size()].duplicate()
		bit.visible=false
		pack.add_child(bit)
		crumbs.append({node=bit,vel=Vector3.ZERO,spin=Vector3.ZERO,life=0.0,size=1.0})
	var face=sausage.find_child("FaceP%dK0"%i,true,false).duplicate()
	rename_tag(face,"P%dK0"%i,tag)
	face.position.y+=FACE_LIFT
	# The face sits on the outer layer of the wrap, which stands 7 cm proud.
	face.position.z+=.075
	# Lavash-coloured nose instead of the sausage's.
	var dough=StandardMaterial3D.new()
	dough.albedo_color=Color(.93,.76,.5)
	dough.roughness=.7
	for m in face.find_child("noseP%dK3"%i,true,false).find_children("*","MeshInstance3D",true,false): m.material_override=dough
	body.add_child(face)
	# No headband ribbon on the shawarma; the draw code still animates one.
	var ribbon=Node3D.new()
	ribbon.name="Ribbon"+tag
	body.add_child(ribbon)
	var trunks=pack.find_child("ShortsP%dK0"%i,true,false).duplicate()
	rename_tag(trunks,"P%dK0"%i,tag)
	pack.find_child("ShortsP%dK0"%i,true,false).get_parent().add_child(trunks)

func add_corn(pack,i):
	var tag="P%dK4"%i
	var src="P%dK0"%i
	var sausage=pack.find_child(src,true,false)
	var body=preload("res://corn.glb").instantiate()
	body.name=tag
	sausage.get_parent().add_child(body)
	silk=body.get_node("Silk")
	for mesh in body.get_children():
		if mesh is MeshInstance3D:
			mesh.mesh.surface_get_material(0).vertex_color_use_as_albedo=true
	var face=sausage.find_child("Face"+src,true,false).duplicate()
	rename_tag(face,src,tag)
	face.position.z+=.003
	body.add_child(face)
	var ribbon=Node3D.new()
	ribbon.name="Ribbon"+tag
	body.add_child(ribbon)
	var shorts_src=pack.find_child("Shorts"+src,true,false)
	var trunks=shorts_src.duplicate()
	rename_tag(trunks,src,tag)
	shorts_src.get_parent().add_child(trunks)

func _init(pack,i,geo):
	id=i
	scene=pack
	add_shawarma(pack,i)
	add_corn(pack,i)
	for k in 5:
		var tag="P%dK%d"%[i,k]
		var body=pack.find_child(tag,true,false)
		bodies.append(body)
		# Apply the supplied zucchini atlas to the large squash shell, not its tiny accent meshes.
		if k==2:
			var shell:MeshInstance3D
			var shell_volume=0.0
			for candidate in body.find_children("*","MeshInstance3D",false,false):
				if not candidate.mesh: continue
				var bounds=candidate.get_aabb().size
				var volume=bounds.x*bounds.y*bounds.z
				if volume>shell_volume:
					shell=candidate
					shell_volume=volume
			if shell:
				var rind=ShaderMaterial.new()
				rind.shader=preload("res://zucchini.gdshader")
				rind.set_shader_parameter("skin",preload("res://zucchini-atlas.jpg"))
				shell.material_override=rind
		if k==1:
			put_wig(body)   # Artem: a blond wig instead of the Santa hat (and no beard)
		shorts.append(pack.find_child("Shorts"+tag,true,false))
		var parts={}
		for key in ["Face","nose","mouth","Beard" if k==1 else "Ribbon","e0","e1","brow0","brow1","socket0","socket1","cut0","cut1","bruise0","bruise1"]:
			parts[key]=body.find_child(key+tag,true,false)
		upgrade(parts,k)
		parts.nose.visible=false   # no noses on anyone (Artem, 2026-12-21)
		if k==1: parts.Beard.visible=false   # beard and moustache off the pickle
		# The mouth rim wears the body's own skin.
		var hide_best=null
		var hide_size=0.0
		for m in body.find_children("*","MeshInstance3D",true,false):
			if not m.mesh or m.get_parent()!=body and not m.get_parent().name.begins_with("Body"): continue
			if not m.visible or m.name=="Wig": continue   # the hidden Santa hat and the wig are not skin
			var sz=m.get_aabb().size
			if sz.x*sz.y*sz.z>hide_size:
				hide_size=sz.x*sz.y*sz.z
				hide_best=m
		if k==3 and not hide_best: hide_best=body.find_child("BodyMesh",true,false)
		if hide_best:
			var rim_mat=hide_best.get_active_material(0).duplicate()
			if k in [3,4]:
				rim_mat=StandardMaterial3D.new()
				rim_mat.albedo_color=Color(.86,.66,.4) if k==3 else Color("c49954")
				rim_mat.roughness=.85
			parts.rim.material_override=rim_mat
			parts.upperlip.material_override=rim_mat
			if k!=4: swell_upper_lip(hide_best,parts.mouth,body)
			for m in parts.mouth.get_children():
				if m is MeshInstance3D and m.material_override==parts.lipmat: set_mouth_box(m)
		# Lids and arms wear the body's own skin texture.
		var body_tex:Texture2D=preload("res://shawarma_limb.png")
		var body_tint=Color.WHITE
		if k==4:
			body_tex=GradientTexture1D.new()
			body_tex.gradient=Gradient.new()
			body_tex.gradient.colors=PackedColorArray([Color.WHITE,Color.WHITE])
			body_tint=Color("c49954")
		elif k!=3 and hide_best:
			var bm=hide_best.get_active_material(0)
			if bm is BaseMaterial3D and bm.albedo_texture:
				body_tex=bm.albedo_texture
				body_tint=bm.albedo_color
			elif bm is ShaderMaterial and bm.get_shader_parameter("skin"):
				body_tex=bm.get_shader_parameter("skin")
		parts.lipmat.set_shader_parameter("skin_tex",body_tex)
		parts.lipmat.set_shader_parameter("skin_tint",body_tint)
		for j in 2:
			var lm=parts["lidroot"+str(j)].get_child(0).material_override
			lm.set_shader_parameter("skin_tex",body_tex)
			lm.set_shader_parameter("skin_tint",body_tint)
			lm.set_shader_parameter("use_tex",true)
		faces.append(parts)
		if k==2:
			# No antlers on the squash (Artem, 2026-12-22): the wide pieces above his head.
			for m in body.get_children():
				if m is MeshInstance3D and m.mesh:
					var box=Gear.rel(m,body)*m.get_aabb()
					if box.size.x>1.1 and box.position.y>1.5: m.visible=false
			Gear.tie_bandana(body,parts)
		gear_nodes.append(Gear.build(body,parts,k))
		var skin=pack.find_child("Skin"+str(mini(k,2)),true,false)
		skin.hide()
		var base=skin.get_child(0).mesh.surface_get_material(0)
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://limb.gdshader")
		mat.set_shader_parameter("skin",body_tex)
		mat.set_shader_parameter("tint",body_tint)
		skins.append(mat)
	for j in 2:
		socks.append(make_sock(pack))
		boots.append(pack.find_child("Boot%d%d"%[i,j],true,false))
		gloves.append(pack.find_child("Glove%d%d"%[i,j],true,false))
		upgrade_glove(gloves[-1],j)
		wraps.append(preload("res://handwraps.gd").install(gloves[-1],j))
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
	make_birds()

# Dizzy birds circle the head instead of stars (Artem): all yellow; after a few laps
# they leave one after another and fly out of the picture.
func make_birds():
	for c in stars.get_children():
		if c.has_meta("bird"): c.free()   # the second fighter's stars are a copy of the first's, birds and all
		elif c is GeometryInstance3D: c.hide()
	var body_mesh=SphereMesh.new()
	body_mesh.radius=.075; body_mesh.height=.15; body_mesh.radial_segments=12; body_mesh.rings=6
	var head_mesh=SphereMesh.new()
	head_mesh.radius=.05; head_mesh.height=.1; head_mesh.radial_segments=10; head_mesh.rings=5
	var beak_mesh=CylinderMesh.new()
	beak_mesh.top_radius=0.0; beak_mesh.bottom_radius=.02; beak_mesh.height=.05; beak_mesh.radial_segments=6
	var eye_mesh=SphereMesh.new()
	eye_mesh.radius=.012; eye_mesh.height=.024; eye_mesh.radial_segments=6; eye_mesh.rings=3
	var wing_mesh=PrismMesh.new()
	wing_mesh.size=Vector3(.12,.012,.08)
	var orange=StandardMaterial3D.new(); orange.albedo_color=Color(.95,.45,.05)
	var black=StandardMaterial3D.new(); black.albedo_color=Color(.05,.05,.05)
	var feather=StandardMaterial3D.new(); feather.albedo_color=Color(.86,.66,.06); feather.roughness=.7
	for n in 3:
		var bird=Node3D.new()
		bird.set_meta("bird",true)
		var ang=TAU*n/3.0
		var home=Vector3(cos(ang)*.45,.04*sin(ang*2.0),sin(ang)*.45)
		bird.position=home
		bird.rotation.y=-ang   # beak along the orbit
		stars.add_child(bird)
		for p in [[body_mesh,Vector3.ZERO,feather],[head_mesh,Vector3(0,.06,-.07),feather],[eye_mesh,Vector3(.03,.075,-.105),black],[eye_mesh,Vector3(-.03,.075,-.105),black]]:
			var mi=MeshInstance3D.new(); mi.mesh=p[0]; mi.position=p[1]; mi.material_override=p[2]
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bird.add_child(mi)
		var beak=MeshInstance3D.new(); beak.mesh=beak_mesh; beak.material_override=orange
		beak.position=Vector3(0,.055,-.13); beak.rotation.x=-PI/2
		beak.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bird.add_child(beak)
		var pair_=[]
		for side in [-1.0,1.0]:
			var pivot=Node3D.new(); pivot.position=Vector3(side*.05,.03,0)
			bird.add_child(pivot)
			var w=MeshInstance3D.new(); w.mesh=wing_mesh; w.material_override=feather
			w.position=Vector3(side*.06,0,0)
			w.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(w)
			pair_.append(pivot)
		birds.append({node=bird,home=home,ang=ang,wings=pair_})

const BIRDS_GAP=.35    # each bird leaves this much after the one before

# The birds circle while the fighter is dazed and fly off one by one once he starts to get
# up, or, on a knockout, once the referee announces the winner. They sing while they are out.
var birds_singing=false
func fly_birds(dazed,leave):
	# Wall time: the fight clock stands still during the count.
	var wall=Time.get_ticks_msec()*.001
	var dt=clampf(wall-dizzy_at,0.0,.1)
	dizzy_at=wall
	if leave and dizzy_t<0.0 and stars.visible: dizzy_t=0.0
	elif dizzy_t>=0.0: dizzy_t+=dt
	var gone=dizzy_t>BIRDS_GAP*birds.size()+2.5
	if not dazed and (dizzy_t<0.0 or gone):
		stars.visible=false
		dizzy_t=-1.0
		birds_singing=false
		return
	if gone:
		stars.visible=false
		birds_singing=false
		return
	stars.visible=true
	birds_singing=true
	for n in birds.size():
		var bd=birds[n]
		var flap=sin(wall*22.0+n*2.1)*.75
		bd.wings[0].rotation.z=-flap
		bd.wings[1].rotation.z=flap
		var go=dizzy_t-n*BIRDS_GAP if dizzy_t>=0.0 else 0.0
		if go<=0.0:
			bd.node.visible=true
			bd.node.position=bd.home
			bd.node.rotation=Vector3(0,-bd.ang,0)
			continue
		# Off it goes: out and up, speeding up, nose turning outward, then gone.
		var out=Vector3(cos(bd.ang),0,sin(bd.ang))
		bd.node.position=bd.home+out*(1.2*go+1.6*go*go)+Vector3.UP*(.9*go+1.2*go*go)
		bd.node.rotation=Vector3(-.5*minf(go*3.0,1.0),-bd.ang+minf(go*3.0,1.0)*PI*.5,0)
		bd.node.visible=go<2.5

# Mobile shadows follow the real joints but skip the individual bumps, hairs,
# kernels and stitches, which would flicker at shadow-map resolution.
static func shadow_shape(parent_node,center:Vector3,radius:float,height:float):
	var part=MeshInstance3D.new()
	var shape=CapsuleMesh.new()
	shape.height=height
	shape.radius=radius
	shape.radial_segments=14
	shape.rings=4
	part.mesh=shape
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	part.position=center
	parent_node.add_child(part)

func mobile_shadows():
	for k in bodies.size():
		var height=[1.92,1.65,1.86,1.94,1.94][k]
		shadow_shape(bodies[k],Vector3(0,height*.5,0),RADII[k]*.94,height)
	# The wig can leave the head, so its shadow travels with it.
	shadow_shape(wig,Vector3(0,.63,0),.82,1.68)
	for glove in gloves: shadow_shape(glove,Vector3(0,0,.03),.226,.46)

# The shadow pass costs a draw per caster: only the big moving shapes are worth it,
# face details and boots stay out (the blob shadow covers the feet).
func shadow_casters(detail=true,phone=false):
	if phone:
		for part in arms:
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if detail else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var parts=[]
	for k in bodies.size():
		parts+=bodies[k].get_children()
		parts.append(shorts[k])
		parts+=shorts[k].find_children("*","GeometryInstance3D",true,false)
	# Shawarma: the wrap casts a shadow; the filling and loose bits are too small to bother.
	parts.append(bodies[3].find_child("BodyMesh",true,false))
	parts+=shells
	if detail:
		# Gloves and boots anchor the fighter to the canvas; arms shade the guard and face.
		parts+=arms
		parts+=gloves
		parts+=boots
	for part in parts:
		if part is GeometryInstance3D: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not detail:
		for part in arms+gloves+boots:
			if part is GeometryInstance3D: part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func make_sock(pack):
	var sock=Node3D.new()
	pack.add_child(sock)
	sock.hide()
	var cotton=StandardMaterial3D.new()
	cotton.albedo_color=Color("f9f8f2")
	cotton.roughness=.97
	for i in 3:
		var part=MeshInstance3D.new()
		var shape=SphereMesh.new()
		shape.radial_segments=12
		shape.rings=7
		part.mesh=shape
		part.material_override=cotton
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.position=[Vector3(0,.098,.035),Vector3(0,.196,-.052),Vector3(0,.31,-.052)][i]
		part.scale=[Vector3(.215,.185,.411),Vector3(.202,.28,.211),Vector3(.224,.088,.226)][i]
		sock.add_child(part)
	return sock

# Hollow hairpiece and the dried cucumber stem from art/pickle/build.py.
var wig:MeshInstance3D
var stem:MeshInstance3D
var wig_home:Transform3D
var wig_start:Transform3D
var wig_end:Vector3
var wig_time:float
var wig_round:int
var wig_spin:=0.0
var wig_clock:=0.0
# How it lies, like a dropped helmet: 0 crown up, 1 upside down, 2 on its side (and rolls).
var wig_pts:=PackedVector3Array()
var wig_mode:=0
var wig_roll:=0.0
var wig_spin_v:=0.0
var wig_tilt:=Vector2.ZERO
var wig_tilt_v:=Vector2.ZERO
var wig_speed:=0.0
var wig_shoves:=0
var wig_flip:=-1.0
var wig_from:=Basis()

func wig_rand(n:int) -> float:
	return fposmod(sin(float(n)*12.9898+id*78.233)*43758.5453,1.0)

func wig_pick_mode(n:int) -> int:
	var r=wig_rand(n)
	return 0 if r<.4 else (1 if r<.7 else 2)

func wig_basis(mode:int) -> Basis:
	var base=Basis()
	if mode==1: base=Basis(Vector3.RIGHT,PI)
	elif mode==2: base=Basis(Vector3.BACK,PI*.5)*Basis(Vector3.UP,wig_roll)
	return Basis(Vector3.UP,wig_spin)*Basis.from_euler(Vector3(wig_tilt.x,0.0,wig_tilt.y))*base

# Height of its origin that puts the lowest point of the shell on the canvas.
func wig_height(b:Basis) -> float:
	var low=INF
	for q in wig_pts: low=minf(low,(b*q).y)
	return -low+.004

func put_wig(body):
	for part in body.find_children("*","MeshInstance3D",false,false):
		if part.get_aabb().position.y>1.35: part.hide()   # Santa hat, its fur and the band
	var src=preload("res://hair.glb").instantiate()
	var mi:MeshInstance3D=src.find_child("Hair",true,false)
	wig=MeshInstance3D.new()
	wig.mesh=mi.mesh
	stem=MeshInstance3D.new()
	stem.mesh=src.find_child("Stem",true,false).mesh
	src.free()
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://hair.gdshader")
	wig.material_override=mat
	wig.position=Vector3(0,1.3,0)
	wig.scale=Vector3(.48,.48,.48)
	wig.name="Wig"
	wig.lod_bias=2.5
	wig.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # self-shadow striped it (acne)
	body.add_child(wig)
	wig_home=wig.transform
	# A few hundred points of the shell, to sit it on the canvas in any orientation.
	var faces=wig.mesh.get_faces()
	var step=maxi(1,faces.size()/240)
	for i in range(0,faces.size(),step): wig_pts.append(faces[i]*wig.scale)
	stem.name="Stem"
	stem.transform=wig_home
	var dry=StandardMaterial3D.new()
	dry.vertex_color_use_as_albedo=true
	dry.roughness=.92
	stem.material_override=dry
	stem.hide()
	body.add_child(stem)

func update_wig(a,game):
	if not a.wig_lost or game.phase=="intro":
		if wig.top_level:
			wig.top_level=false
			wig.transform=wig_home
			wig.show()
			stem.hide()
		return
	var size=wig_home.basis.get_scale()
	if not wig.top_level:
		wig_start=wig.global_transform
		wig.top_level=true
		stem.show()
		wig.show()
		wig_time=game.now
		wig_round=game.round_no
		wig_clock=game.now
		# Where and how it ends up is drawn from the moment it fell: the same on every screen.
		var seed=int(a.wig_land*120.0)
		wig_mode=wig_pick_mode(seed)
		wig_spin=TAU*wig_rand(seed+1)
		wig_roll=TAU*wig_rand(seed+2)
		wig_spin_v=0.0
		wig_tilt=Vector2.ZERO
		wig_tilt_v=Vector2.ZERO
		wig_speed=0.0
		wig_shoves=0
		wig_flip=-1.0
	# Seconds clear the loose prop from the canvas between rounds.
	if game.round_no!=wig_round:
		wig.hide()
		return
	var dt=clampf(game.now-wig_clock,0.0,.1)
	wig_clock=game.now
	var t=game.now-wig_time
	if game.now<a.wig_land:
		# Kicked up and off to the side, tumbling down into the way it will lie.
		var rest=wig_basis(wig_mode)
		var lying=B.xyz(a.wig_pos,wig_height(rest))
		var roll=(2*id-1)*1.0
		var u=B.sat(t/.92)
		var hop=B.sat((t-.92)/.31)
		var pos=wig_start.origin.lerp(lying,u)
		pos.y+=5.82*u*(1-u)+.51*hop*(1-hop)
		var orient=wig_start.basis.orthonormalized().slerp(rest,B.curve(u))
		orient=Basis(Vector3.UP,roll*TAU*(1.0-(1-u)*(1-u)))*orient
		orient=orient*Basis(Vector3.RIGHT,-TAU*B.curve(u)+.14*sin(TAU*hop)*(1-hop))
		wig.global_transform=Transform3D(orient.scaled(size),pos)
		return
	# On the canvas: shoves set it rocking and spinning, on its side it rolls,
	# and a hard one can turn it over onto another face.
	var v=B.xyz(a.wig_vel,0)
	var speed=a.wig_vel.length()
	if speed-wig_speed>.5 and a.wig_pick<0:
		wig_shoves+=1
		var n=int(a.wig_land*120.0)+wig_shoves*7
		var push=a.wig_vel.normalized()
		wig_spin_v+=(wig_rand(n)-.5)*9.0*speed
		wig_tilt_v+=Vector2(push.y,-push.x)*2.6*speed
		if wig_flip<0.0 and speed>1.1 and wig_rand(n+3)<.45:
			wig_from=wig_basis(wig_mode)
			var next=wig_pick_mode(n+4)
			wig_mode=next if next!=wig_mode else (wig_mode+1)%3
			wig_flip=0.0
	wig_speed=speed
	wig_spin+=wig_spin_v*dt
	wig_spin_v*=exp(-dt*(1.5 if wig_mode==1 else 3.0))
	var stiff=38.0 if wig_mode==1 else (70.0 if wig_mode==0 else 110.0)
	wig_tilt_v+=(-stiff*wig_tilt-(2.2 if wig_mode==1 else 4.5)*wig_tilt_v)*dt
	wig_tilt+=wig_tilt_v*dt
	wig_tilt=wig_tilt.limit_length(.5)
	if wig_mode==2:
		# Rolling on its side: turns about its crown axis as it travels across it.
		var crown=wig_basis(2)*Vector3.UP
		wig_roll+=(Vector3.UP.cross(v)/.3).dot(crown)*dt
	var orient=wig_basis(wig_mode)
	var lying=B.xyz(a.wig_pos,wig_height(orient))
	if wig_flip>=0.0:
		wig_flip+=dt
		var u=B.curve(wig_flip/.42)
		orient=wig_from.slerp(orient,u)
		lying.y=wig_height(orient)+.32*sin(PI*u)
		if wig_flip>=.42: wig_flip=-1.0
	if a.wig_gone:
		# Slide across the apron before tumbling off the raised platform.
		var g=game.now-a.wig_land
		if g>1.8:
			wig.hide()
			return
		var axis=0 if absf(a.wig_pos.x)>B.ROPE.x-.08 else 1
		var edge=a.wig_pos+a.wig_out*.52
		edge[axis]=signf(a.wig_pos[axis])*(B.APRON_EDGE[axis]+.32)
		var slide=edge-a.wig_pos
		var drop=maxf(0.0,g-.9)
		var glide=minf(g/.9,1.0)
		var tumble=Basis(B.xyz(slide.orthogonal(),0).normalized(),-5.0*drop)
		var pos=B.xyz(a.wig_pos+slide*(glide*(1.4-.4*glide)+drop*.667),lying.y-6.0*drop*drop)
		wig.global_transform=Transform3D((tumble*orient).scaled(size),pos)
		return
	var pos=lying
	var p=a.wig_pick
	if p>=B.PICK[1]:
		# Up off the canvas in both gloves, over the head, then pulled down on.
		var home:Transform3D=wig.get_parent().global_transform*wig_home
		var above=home.origin+Vector3.UP*.42
		if p<B.PICK[2]:
			var u=B.curve((p-B.PICK[1])/(B.PICK[2]-B.PICK[1]))
			pos=lying.lerp(above,u)
			orient=orient.slerp(home.basis.orthonormalized(),u)
		else:
			var u=B.curve((p-B.PICK[2])/(B.PICK[3]-B.PICK[2]))
			pos=above.lerp(home.origin,u)
			orient=home.basis.orthonormalized()
	wig.global_transform=Transform3D(orient.scaled(size),pos)

func setup_winter_hat(body):
	for part in body.find_children("*", "MeshInstance3D", false, false):
		if not part.mesh: continue
		for surface in part.mesh.get_surface_count():
			var source=part.mesh.surface_get_material(surface)
			if not source is BaseMaterial3D or not source.albedo_texture: continue
			var source_name=source.albedo_texture.resource_path.get_file()
			var is_red=source_name=="boxing_24.png"
			var bounds=part.get_aabb()
			var is_white=source_name=="boxing_2.png" and bounds.size.x>1.0 and bounds.size.y>.6 and bounds.size.z>1.2
			if not is_red and not is_white: continue
			var material=ShaderMaterial.new()
			material.shader=WINTER_HAT_SHADER
			material.set_shader_parameter("hat_atlas", WINTER_ATLAS)
			material.set_shader_parameter("white_piece", is_white)
			if is_white:
				material.set_shader_parameter("pom_start", bounds.position.y+bounds.size.y*.68)
				material.set_shader_parameter("pom_end", bounds.position.y+bounds.size.y*.88)
				winter_hat_white=material
			part.set_surface_override_material(surface, material)

func loose_shoe(a,j):
	var elapsed=a.down-a.shoe_release[j] if a.shoe_release[j]>=0 else -1.0
	var boot=boots[j]
	var sock=socks[j]
	sock.visible=elapsed>=0
	if not sock.visible: return
	sock.transform=boot.transform
	if a.shoe_origin[j]==null: a.shoe_origin[j]=boot.transform
	var start:Transform3D=a.shoe_origin[j]
	var center=Vector3(0,.165,.044)
	var origin=start*center
	var s=2*j-1
	var away=-a.fall_dir
	var outward=away.orthogonal()*s
	var travel=away*(.74+.13*j)+outward*(.85+.22*j)
	var bounds=B.ROPE-Vector2.ONE*.36
	var from=Vector2(origin.x,origin.z)
	var to=(from+travel).clamp(-bounds,bounds)
	var speed=2.32+.38*j
	var flight=(speed+sqrt(speed*speed+19.62*maxf(0,origin.y-.14)))/9.81
	var p=B.sat(elapsed/flight)
	var t=minf(elapsed,flight)
	var after=maxf(0,elapsed-flight)
	var y=origin.y+speed*t-4.905*t*t
	y+=maxf(0,after*(.8-4.905*after))
	var at=from.lerp(to,.91*p+.09*B.curve(after/.22))
	var rest=Basis(Vector3.UP,atan2(travel.x,travel.y))*Basis(Vector3.BACK,s*PI*.5)
	var spin=Basis(B.xyz(outward,0),TAU*p)
	var rot=spin*start.basis.slerp(rest,B.curve(p))
	boot.transform=Transform3D(rot,B.xyz(at,maxf(.14,y))-rot*center)

func select(data):
	if current==data: return
	current=data
	if custom:
		custom.rig.queue_free()
		custom=null
	if data.model:
		custom=Actor.new()
		custom.setup(scene,data)
	for k in bodies.size():
		bodies[k].visible=not custom and k==data.model_index
		shorts[k].visible=bodies[k].visible
	for part in arms+legs+boots+gloves: part.visible=not custom
	for sock in socks: sock.hide()
	if not custom:
		for part in arms+legs:
			part.material_override=skins[data.model_index]
			part.set_instance_shader_parameter("arm",1.0 if part in arms else 0.0)

func show_in_lobby(hidden):
	if concealed==hidden: return
	concealed=hidden
	shadow.visible=not hidden
	if custom:
		custom.rig.visible=not hidden
		return
	for part in arms+legs+boots+gloves+[bodies[current.model_index],shorts[current.model_index]]:
		part.visible=not hidden

func deform(node,start,root,joint,tip):
	node.set_instance_shader_parameter("start",start)
	node.set_instance_shader_parameter("root",root)
	node.set_instance_shader_parameter("joint",joint)
	node.set_instance_shader_parameter("tip",tip)

# The filling sways like hair: a spring pulled by the head's acceleration, so walking
# bobs it, slips swing it and a clean hit throws it back.
func swing_filling(a,body,game):
	var dt=1.0/60
	var top=body.global_transform*Vector3(0,1.9,0)
	var accel=(top-last_head)/dt
	last_head=top
	if accel.length()>40: accel=Vector3.ZERO  # teleports, resets
	var local=body.global_transform.basis.inverse()*accel
	filling_vel+=(-local*.02-filling_swing*120.0-filling_vel*9.0)*dt
	if a.hit>.16: filling_vel+=Vector3(0,0,-1.6)
	filling_swing+=filling_vel*dt
	floor_y=shadow.global_position.y
	fly_crumbs(dt)
	filling_swing=filling_swing.limit_length(.35)
	filling.transform=filling_rest*Transform3D(Basis.from_euler(Vector3(filling_swing.z,0,-filling_swing.x)),Vector3(0,maxf(-.03,filling_swing.y*.2),0))

# A clean hit knocks a handful of filling out of the top of the head.
func spill(strong,away):
	if not filling or not filling.is_visible_in_tree(): return
	var top=filling.global_transform.origin+Vector3(0,.12,0)
	for n in (5 if strong else 3):
		var c=crumbs[crumb_next]
		crumb_next=(crumb_next+1)%crumbs.size()
		var side=Vector3(randf_range(-1,1),0,randf_range(-1,1))*.15
		c.node.global_position=top+side
		c.node.rotation=Vector3(randf()*TAU,randf()*TAU,randf()*TAU)
		c.vel=away*randf_range(1.0,2.4 if strong else 1.5)+side*6+Vector3(0,randf_range(1.6,2.9),0)
		c.spin=Vector3(randf_range(-14,14),randf_range(-14,14),randf_range(-14,14))
		c.size=randf_range(.85,1.15)
		c.node.scale=Vector3.ONE*c.size
		c.life=1.0
		c.node.visible=true

func fly_crumbs(dt):
	for c in crumbs:
		if c.life<=0: continue
		c.life-=dt
		var p=c.node.global_position
		if p.y>floor_y+.03:
			c.vel.y-=9.8*dt
			p+=c.vel*dt
			c.node.rotation+=c.spin*dt
			if p.y<=floor_y+.03:
				p.y=floor_y+.03
				c.vel=Vector3.ZERO
				c.spin=Vector3.ZERO
			c.node.global_position=p
		# Lies on the canvas a moment, then shrinks away.
		c.node.scale=Vector3.ONE*c.size*clampf(c.life/.35,0,1)
		if c.life<=0: c.node.visible=false

# A super hook knocks an upper tooth out: it spins out of the mouth and bounces on the canvas.
# Push the skin just above the mouth forward: the upper lip is part of the body, no seam.
static var lip_meshes={}
# Raise the cucumber's actual skin around the dry stem. Stagger the bumps on
# the existing latitude rings, preserving the rind UVs and the centre socket.
static func pickle_crown(verts:PackedVector3Array,norms:PackedVector3Array):
	var bumps=[]
	for band in [[5,.152,1.594],[9,.298,1.568],[12,.404,1.532]]:
		for j in band[0]:
			var a=TAU*j/band[0]+band[1]*9+.078*sin(7*j+band[0])
			bumps.append(Vector3(cos(a)*band[1],band[2],sin(a)*band[1]))
	for i in verts.size():
		var v=verts[i]
		if v.y<1.46: continue
		for p in bumps:
			var delta=v-p
			var t=delta.length_squared()/.0081
			if t>=1: continue
			var height=.034+.008*sin(41*p.x+67*p.z)
			var n=norms[i]
			verts[i]+=n*height*pow(1.0-t,3)
			norms[i]=(n+delta.slide(n)*(6.0*height*pow(1.0-t,2)/.0081)).normalized()

func swell_upper_lip(skin:MeshInstance3D,mouth:Node3D,root:Node3D):
	var to_skin=rel_xform(skin,root).affine_inverse()*rel_xform(mouth,root)
	# Centred on the mouth: the mouth slit cuts the swell lengthwise into upper and lower lip.
	var c=to_skin*Vector3(0,0,0)
	var ax=to_skin.basis.x
	var ay=to_skin.basis.y
	var az=to_skin.basis.z
	var wx=.27*ax.length()
	var wy=.13*ay.length()
	var depth=.03*az.length()
	# The mouth itself moves out onto the swell so the slit shows.
	# The modelled mouth is flat; bend it round the body so the corners hug the cheeks from the side.
	var radius=Vector2(c.x,c.z).length()/maxf(.001,to_skin.basis.z.length())
	for m in mouth.find_children("*","MeshInstance3D",false,false):
		# Also ride the swell: full height in the middle, none at the corners. The mouth is
		# drawn at half depth (scale z .5), so its own z is doubled here.
		if m.mesh is ArrayMesh or m.mesh is PrimitiveMesh: m.mesh=bend_mesh(m.mesh,radius,.03*2.0,.27)
	ax=ax.normalized(); ay=ay.normalized(); az=az.normalized()
	var key=skin.mesh.get_instance_id()
	if not lip_meshes.has(key):
		var src=skin.mesh
		var out=ArrayMesh.new()
		for si in src.get_surface_count():
			var arr=src.surface_get_arrays(si)
			# The body is coarse round the mouth: split those triangles twice so the swell is smooth.
			for _round in 2: arr=refine_near(arr,c,ax,ay,wx*1.25,wy*1.25)
			var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var norms:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
			if bodies.size()>1 and root==bodies[1]: pickle_crown(verts,norms)
			for i in verts.size():
				var d=verts[i]-c
				var u=d.dot(ax)/wx
				var w=d.dot(ay)/wy
				var t=u*u+w*w
				if t>=1.0 or norms[i].dot(az)<.25 or absf(d.dot(az))>.2: continue
				# A hill, not a dome: concave flanks narrowing to the top (Artem).
				var r=maxf(sqrt(t),.02)
				var hump=pow(1.0-r,1.7)
				verts[i]+=az*depth*hump
				# d(hump)/d(t), times 2 below for d(t)/du = 2u/wx
				var slope=depth*(-1.7*pow(1.0-r,.7)/(2.0*r))*2.0
				norms[i]=(norms[i]-ax*slope*u/wx-ay*slope*w/wy).normalized()
			arr[Mesh.ARRAY_VERTEX]=verts
			arr[Mesh.ARRAY_NORMAL]=norms
			out.add_surface_from_arrays(src.surface_get_primitive_type(si),arr)
			out.surface_set_material(si,src.surface_get_material(si))
		lip_meshes[key]=out
	skin.mesh=lip_meshes[key]

# One x-range of a mesh, shrunk a touch about its own middle so the pieces show a gap.
static func slice_mesh(src:Mesh,lo:float,hi:float)->ArrayMesh:
	var out=ArrayMesh.new()
	var mid=(lo+hi)*.5
	for si in src.get_surface_count():
		var arr=src.surface_get_arrays(si)
		var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array(range(verts.size()))
		var keep=PackedInt32Array()
		for i in range(0,idx.size(),3):
			var cx=(verts[idx[i]].x+verts[idx[i+1]].x+verts[idx[i+2]].x)/3.0
			if cx>=lo and cx<hi: keep.append_array([idx[i],idx[i+1],idx[i+2]])
		for i in verts.size():
			verts[i].x=mid+(verts[i].x-mid)*.93
		arr[Mesh.ARRAY_VERTEX]=verts
		arr[Mesh.ARRAY_INDEX]=keep
		if keep.size(): out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return out

# Curve a mesh round a vertical axis radius r behind it: z falls off as x moves out.
# The gum shield's front pressed into a dish: it reads as a hollow, not a bulge (Artem).
static func dish_mesh(src:Mesh)->ArrayMesh:
	var out=ArrayMesh.new()
	var box=src.get_aabb()
	var c=box.get_center()
	var hx=maxf(box.size.x*.5,.0001)
	var hy=maxf(box.size.y*.5,.0001)
	var depth=box.size.z*1.3
	for si in src.get_surface_count():
		var arr=src.surface_get_arrays(si)
		var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			if n.size()>i and n[i].z<=0.0: continue
			var u=(v[i].x-c.x)/hx
			var w=(v[i].y-c.y)/hy
			var q=maxf(0.0,1.0-u*u-w*w)
			v[i].z-=depth*q
			if n.size()>i and q>0.0: n[i]=Vector3(-2.0*depth*u/hx,-2.0*depth*w/hy,1.0).normalized()
		arr[Mesh.ARRAY_VERTEX]=v
		if n.size(): arr[Mesh.ARRAY_NORMAL]=n
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return out

static func set_mouth_box(m:MeshInstance3D):
	var b=m.mesh.get_aabb()
	m.material_override.set_shader_parameter("box_c",b.get_center())
	m.material_override.set_shader_parameter("box_h",(b.size*.5).max(Vector3(.0001,.0001,.0001)))

static func bend_mesh(src:Mesh,r:float,hump:=0.0,hump_w:=1.0)->ArrayMesh:
	var out=ArrayMesh.new()
	for si in src.get_surface_count():
		var arr=src.surface_get_arrays(si)
		var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var norms:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var a=verts[i].x/r
			var d=r+verts[i].z
			var t=minf(1.0,pow(verts[i].x/hump_w,2))
			var lift=hump*pow(1.0-sqrt(t),1.7)+.012
			verts[i]=Vector3(sin(a)*d,verts[i].y,cos(a)*d-r+lift)
			if norms.size(): norms[i]=Basis(Vector3.UP,a)*norms[i]
		arr[Mesh.ARRAY_VERTEX]=verts
		if norms.size(): arr[Mesh.ARRAY_NORMAL]=norms
		out.add_surface_from_arrays(src.surface_get_primitive_type(si),arr)
		out.surface_set_material(si,src.surface_get_material(si))
	return out

# Split every triangle near c (inside the ellipse wx×wy) into four, sharing edge midpoints.
static func refine_near(arr:Array,c:Vector3,ax:Vector3,ay:Vector3,wx:float,wy:float)->Array:
	var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array(range(verts.size()))
	var extra={}
	var mids={}
	var out=PackedInt32Array()
	var mid=func(i:int,j:int)->int:
		var key=Vector2i(mini(i,j),maxi(i,j))
		if mids.has(key): return mids[key]
		var n=(arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR]:
			var a=arr[slot]
			if a==null or a.size()==0: continue
			var v=a[i].lerp(a[j],.5)
			if slot==Mesh.ARRAY_NORMAL: v=v.normalized()
			a.append(v)
			arr[slot]=a
		var tg=arr[Mesh.ARRAY_TANGENT]
		if tg!=null and tg.size():
			for q in 4: tg.append(lerpf(tg[i*4+q],tg[j*4+q],.5))
			arr[Mesh.ARRAY_TANGENT]=tg
		mids[key]=n
		return n
	for t in range(0,idx.size(),3):
		var p0=idx[t]; var p1=idx[t+1]; var p2=idx[t+2]
		var d=(verts[p0]+verts[p1]+verts[p2])/3.0-c
		var u=d.dot(ax)/wx
		var w=d.dot(ay)/wy
		if u*u+w*w>1.0 or absf(d.dot(ax.cross(ay)))>.3:
			out.append_array([p0,p1,p2])
			continue
		var m01=mid.call(p0,p1); var m12=mid.call(p1,p2); var m20=mid.call(p2,p0)
		out.append_array([p0,m01,m20, m01,p1,m12, m20,m12,p2, m01,m12,m20])
	arr[Mesh.ARRAY_INDEX]=out
	return arr

static func rel_xform(node:Node3D,root:Node3D)->Transform3D:
	var t=Transform3D.IDENTITY
	var n=node
	while n and n!=root:
		t=n.transform*t
		n=n.get_parent() as Node3D
	return t

func knock_tooth(away:Vector3):
	return   # Artem: no teeth at all, nothing flies out
	if teeth_lost>=3 or not current or custom: return
	var which=faces[current.model_index].upper[TOOTH_ORDER[teeth_lost]]
	teeth_lost+=1
	# A proper little cartoon tooth flies out, not the cut-off piece of the row.
	var node=MeshInstance3D.new()
	var shape=CapsuleMesh.new()
	shape.radius=.032
	shape.height=.085
	shape.radial_segments=12
	shape.rings=4
	node.mesh=shape
	node.material_override=which.material_override
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(node)
	node.global_position=which.global_position+away*.06
	node.scale=Vector3(1.0,1.0,.72)
	var vel=away*randf_range(1.6,2.1)+Vector3(0,randf_range(2.2,2.7),0)+away.cross(Vector3.UP)*randf_range(-.35,.35)
	# Tumbles end over end about one axis, like a real flicked tooth.
	var spin=away.cross(Vector3.UP).normalized()*randf_range(11,15)+Vector3(0,randf_range(-2,2),0)
	loose.append({node=node,vel=vel,spin=spin,flying=true})

# A hard hit (more so a super hook) bruises and swells the eye and lip right away.
func bruise_now(super_hit):
	knock[1]=minf(1.0,knock[1]+(.8 if super_hit else .45))
	knock[0]=minf(1.0,knock[0]+(.25 if super_hit else .1))
	knock[2]=minf(1.0,knock[2]+(.6 if super_hit else .3))

func restore_tooth():
	teeth_lost=0
	for t in loose: t.node.queue_free()
	loose.clear()

func fly_tooth(dt):
	var ground=shadow.global_position.y+.024
	for t in loose:
		if not t.flying: continue
		var p=t.node.global_position
		t.vel.y-=9.8*dt
		p+=t.vel*dt
		if t.spin.length()>.01: t.node.global_basis=Basis(t.spin.normalized(),t.spin.length()*dt)*t.node.global_basis
		# Off the ropes back into the ring.
		if absf(p.x)>3.6: t.vel.x*=-.5; p.x=clampf(p.x,-3.6,3.6)
		if p.z<-1.9 or p.z>1.6: t.vel.z*=-.5; p.z=clampf(p.z,-1.9,1.6)
		if p.y<=ground:
			p.y=ground
			if t.vel.y<-.6:
				# Bounce: a little hop each time, spinning less.
				t.vel=Vector3(t.vel.x*.55,-t.vel.y*.38,t.vel.z*.55)
				t.spin*=.5
			else:
				# Comes to rest lying on its side.
				t.flying=false
				t.node.rotation=Vector3(PI*.5,t.node.rotation.y,0)
		t.node.global_position=p

# Turn a point around the vertical axis through the fighter.
static func spun(p,base,angle):
	if not angle: return p
	var c=B.xyz(base,p.y)
	return c+(p-c).rotated(Vector3.UP,angle)

func draw(a,game,jaw):
	if concealed: show_in_lobby(false)
	select(a.profile)
	var k=a.profile.model_index
	var now=game.now
	var suspended=a.rope_down
	var back=a.knockdown_fall and not suspended
	var fall=a.fall_pose if a.knockdown_fall else B.curve((a.down-(.32 if a.twist else 0.0))/(1.39 if a.over else (.52 if a.face_down else .67)))
	if a.face_down and not a.knockdown_fall:
		# Counted out: he topples like a dropped log, speeding up under gravity, slaps the canvas
		# and bounces once before settling.
		# First he wobbles on the knee (COUNT_SWAY s), then tips over like a toppling body:
		# angle grows as cosh(w*t) (inverted pendulum, w=sqrt(3g/2L)), slow then ever faster.
		var tip=maxf(0.0,a.down-COUNT_SWAY)
		var angle_now=.22*cosh(3.9*tip)
		fall=B.sat((angle_now-.22)/(1.571-.22))
		var land_t=acosh(1.571/.22)/3.9
		var after=tip-land_t
		if after>0: fall-=.08*exp(-after*7.0)*absf(sin(after*15.0))
	var yaw=a.twist*B.curve(a.down/.5)
	# How far into the spin (0..1..0): arms fly out, feet lag behind the hips and cross.
	var whirl=sin(PI*B.sat(a.down/.5)) if a.twist else 0.0
	var ground=-.66 if a.cleared else 0.0
	var fd=a.fall_dir
	var d=a.dir
	var side=-d.orthogonal()
	# The wrist reference follows the fighter through turns and changes of side.
	var hand_frame=Basis(B.xyz(d,0),Vector3.UP,B.xyz(side,0)).orthonormalized()
	var age=maxf(0,a.down-a.land_time) if a.landed else 0.0
	var u=fall if back else 0.0
	var leg_side=d.orthogonal().rotated(d.orthogonal().angle_to(-fd.orthogonal())*B.curve(u/.68)) if back else d.orthogonal()
	# A short whole-body recoil lifts the fighter before the hips drop.
	var recoil=B.curve(u/.14)*(1-B.curve((u-.24)/.28)) if back and not a.landed else 0.0
	var pop=.23*sin(PI*B.sat(u/.46)) if back and not a.landed else 0.0
	var pelvis=B.drive_curve((u-.29)/.48) if back else 0.0
	var limbs_drop=B.drive_curve((u-.74)/.26) if back else 0.0
	var brace_hands=B.curve(u/.28)*(1-B.curve((u-.17)/.18)) if back else 0.0
	var body_fall=B.drive_curve((u-.40)/.60) if back else fall
	var base=a.pos+fd*(.24*recoil+.42*pelvis) if back else a.pos
	var catch_arm=sin(PI*B.sat(u/.8)) if back and a.floored else 0.0
	var rt=B.sat(a.down/a.fall_length) if suspended else 0.0
	var rise=a.recovery if suspended else 0.0
	var brace=B.curve(rt/.38)*(1-B.curve((rise-.28)/.52))
	var slump=B.curve((rt-.24)/.54)*(1-B.curve((rise-.29)/.41))
	var bow=B.curve((rt-.42)/.55)*(1-B.curve((rise-.49)/.42))
	if suspended:
		var gap=B.ROPE.dot(fd.abs())-a.pos.dot(fd)
		base+=fd*((gap-.57)*brace+.09*slump-.12*sin(PI*rise))
	# Knockdown: down on one knee, bent over. Hanging: slumped back against the ropes.
	var kn=(B.curve(a.kneel) if game.rising or a.face_down else B.drive_curve(a.kneel))*(1.0-fall if a.face_down else 1.0)
	var hg=B.curve(a.hang_w)*(1-maxf(kn,fall))
	var pick=a.wig_pick
	if pick>=0.0:
		kn=maxf(kn,B.curve(pick/B.PICK[0])*(1.0-B.curve((pick-B.PICK[1])/(B.PICK[2]-B.PICK[1]))))
	# Pulling the wig on presses him down a little.
	var squash=.1*sin(PI*B.sat((pick-B.PICK[2]-.1)/(B.PICK[4]-B.PICK[2]-.1))) if pick>=B.PICK[2] else 0.0
	var drop=.25*kn+.17*hg+.29*slump+squash
	# Sat down against the ropes after the whirl: hips on the canvas, legs out in a V.
	var st=B.curve(a.sit)
	drop+=.6*st
	var rn=a.rope_n*hg
	shadow.position=B.xyz(base+fd*fall*.85,ground+.007)
	shadow.scale.x=(1+.8*fall)/(1+.22*(a.lift-ground))
	stars.visible=fall>.5 or a.broken>0 or (kn>.6 and a.defeat<=0 and a.groin<=0 and a.wig_pick<0) or a.lost>0
	# Over the head: a face-down fall puts the head on the far side (-fd), a back fall on +fd.
	stars.position=B.xyz(base+fd*fall*(-1.3 if a.face_down else 1.57),(1.18+cos(fall*1.55)*1.78 if fall>.5 else 3.13-drop*1.3)+a.lift)
	stars.rotation.y=now*4
	fly_birds(stars.visible,(game.rising and game.phase=="down") or game.phase=="end")
	if custom:
		custom.update(a,game.phase=="pause")
		return
	dress_hands(a)
	var body=bodies[k]
	var f=faces[k]
	var face=atan2(d.x,d.y)
	var hook=a.attack==1
	var upper=a.attack==2
	var turn=.65*a.ext-.37*a.wind if hook else (.37*a.ext-.24*a.wind if upper else -.25*a.ext+.055*a.wind)
	# Shaking off a heavy right: a few quick side-to-side head shakes while backing away.
	var dazed=B.DAZE-a.daze
	var shake=sin(PI*B.sat(dazed/B.DAZE))*sin(dazed*27)*(.19 if a.daze>0 else 0.0)
	var coil=1.09*a.windup
	turn=turn*(1-a.windup)-coil
	if hook and a.charged_attack: turn=.84*a.shoulder_drive-coil
	shake+=a.rock_turn*(1-maxf(kn,fall))
	# Lost after a super hook: sharp head shakes, as if trying to clear it.
	if a.lost>0: shake+=[sin(now*25)*.3,sin(now*9)*.16,0.0][a.lost_kind]*B.sat(a.lost/.25)
	# Coming round after a double signature combo: slow, heavy head shakes.
	# Shaking his head along with the wagging glove. Doubled over: a shiver.
	if a.defeat>0: shake+=sin(now*4.5)*.13*a.defeat   # shaking his head: not happy
	if a.deny>0: shake+=sin(now*7.5)*.12*a.deny
	if a.groin>0: shake+=sin(now*31)*.035*a.groin+(sin(now*5.5)*.12*a.groin if a.foul_hard else 0.0)
	if a.head_shake>0: shake+=sin(now*6.2)*.42*a.head_shake   # clearing his head, big slow shakes
	if a.stagger>0: shake+=sin(now*11)*.26*B.sat(a.stagger/.4)*B.sat((a.STAGGER_KNEE-a.stagger)/.5 if a.stagger_kind==0 else 1.0)
	var angle=face-d.x*(.89 if game.phase=="intro" else .48)+.13*a.gait*sin(a.walk)+a.tilt+turn+shake+yaw
	var hip_yaw=face-.68+yaw+turn*.55+.08*a.gait*sin(a.walk+.6)
	hip_yaw+=.34*(a.hip_drive-a.shoulder_drive)+.075*a.windup
	body.position=B.xyz(base,lerpf(a.y-drop,.454,pelvis if back else fall)+a.lift+pop)
	body.scale=Vector3.ONE
	var clinch_blend=0.0
	if a.clinch_t>=0.0:
		var extend=B.drive_curve(a.clinch_t/.16)
		var recover=B.curve((a.clinch_t-.27)/.19)
		clinch_blend=extend*(1.0-recover)
	var lean=(lerpf(a.bend,.69,kn))*(1-fall)
	# Snap the head and upper body farther back during the initial knockback.
	if back: lean-=.26*recoil
	if a.clinch_role==1: lean-=.14*clinch_blend
	elif a.clinch_role==-1: lean+=.2*clinch_blend
	if suspended:
		angle=lerp_angle(angle,atan2(-fd.x,-fd.y)+.08,brace)
		lean=lerpf(lean,-.17+.77*bow+.14*sin(PI*rise),brace)
	if st>0: lean=lerpf(lean,-.08+.03*sin(now*1.2),st)   # slumped back on the ropes
	var slip=a.slip*(1-fall)*(1-brace)
	body.basis=Basis(Vector3.FORWARD,-.38*recoil)*Basis.from_euler(Vector3(d.y*lean*.84+slip.y+rn.y*.34,angle,-d.x*lean*.84-slip.x-rn.x*.34),EULER_ORDER_ZXY)
	if fall:
		# Normal knockouts land on the back; a failed countout turns chest-down,
		# with the head rolled slightly to one side to clear the face from the canvas.
		var final_angle=-1.52 if a.face_down else 1.55
		var roll=.6*B.curve(a.recovery/.22) if back else 0.0
		var head_roll=.28 if a.face_down else .12*a.spin+roll
		var final=Basis(B.xyz(fd.orthogonal(),0).normalized(),final_angle)*Basis(Vector3.UP,atan2(-fd.x,-fd.y)+head_roll)
		if back:
			var tilt=body_fall*PI*.5-(.13 if a.floored else .055)*sin(PI*body_fall)
			# Face and torso share a mesh. Rock the upper end around the planted hips.
			tilt-=a.head_rebound()/1.24
			var turn_to_back=lerp_angle(angle,atan2(-fd.x,-fd.y)+head_roll,B.curve(body_fall/.82))
			var pivot=Basis(B.xyz(fd.orthogonal(),0),tilt)*Basis(Vector3.UP,turn_to_back)
			body.basis=body.basis.slerp(pivot,B.curve(body_fall/.16))
		else:
			body.basis=body.basis.slerp(final,fall)
	if a.face_down and not a.knockdown_fall and a.down<COUNT_SWAY+.1:
		# The wobble: rocks forward and back, a little sideways, growing, then goes.
		var sw=B.sat(a.down/COUNT_SWAY)
		var rock=(.05+.1*sw)*sin(sw*PI*3.0)+.22*B.sat((a.down-COUNT_SWAY*.8)/(COUNT_SWAY*.2))
		var sway_side=.07*sin(sw*PI*2.0)*(1-sw)
		var pitch_axis=B.xyz(fd.orthogonal(),0).normalized()
		var roll_axis=B.xyz(fd,0).normalized()
		body.basis=Basis(pitch_axis,-rock*(1-fall))*Basis(roll_axis,sway_side)*body.basis
	shorts[k].position=B.xyz(base,lerpf(a.y-.81-drop,-.31,pelvis if back else fall)+a.lift+pop)
	shorts[k].scale=Vector3.ONE
	shorts[k].basis=Basis.from_euler(Vector3(fd.y*fall*.46,hip_yaw,-fd.x*fall*.46),EULER_ORDER_ZXY)
	if back:
		# The belt centre is 0.74 above the imported shorts origin.
		var waist_turn=B.curve(u/.91)
		var waist_axis=Basis(B.xyz(fd.orthogonal(),0),PI*.5*waist_turn)
		var waist_yaw=lerp_angle(hip_yaw,atan2(-fd.x,-fd.y),waist_turn)
		shorts[k].basis=waist_axis*Basis(Vector3.UP,waist_yaw)
		var belt_y=lerpf(a.y-.07-drop,.475,pelvis)+.044*sin(PI*waist_turn)
		shorts[k].position=B.xyz(base,belt_y)-shorts[k].basis*Vector3(0,.74,0)
	if a.face_down and fall>0:
		# Face down the hips lie flat with the torso: the shorts turn with it instead of standing
		# up like a plate and hiding the legs.
		var lie=body.basis.orthonormalized()
		shorts[k].basis=shorts[k].basis.orthonormalized().slerp(lie,fall)
		shorts[k].position=shorts[k].position.lerp(body.position-lie*Vector3(0,.74,0),fall)
	var since=now-a.hurt
	var fatigue=B.sat(1-a.energy/70)+.45*(1-a.hp/100)
	var pain=1-B.curve((since-.08)/.47)
	var wince=1-B.curve((since-.085)/.14)
	var grunt=pain*(.72+.28*sin(since*34))
	var breath=.5+.5*sin(now*(5+fatigue*2))
	var blink=B.curve((cos(now*2.33+id*2)-.982)/.018)
	# Visible bruising takes repeated damage and meaningful loss of health to build up.
	var injury=B.sat((1.0-a.hp/100.0-.18)/.52)
	f.mouth.scale=Vector3(1-.39*grunt-.12*fatigue+.08*a.wind,.57+1.66*jaw if jaw>=0 else .24+.03*breath+1.6*grunt+.6*fatigue*breath+.5*fall+.45*a.ext+.25*a.wind,.5)   # half depth: hugs the face from the side
	f.mouth.rotation.z=.085*a.wind+(.23 if a.strike else -.23)*pain
	# Low blow: a tall, frozen "O" of agony.
	if a.groin>0: f.mouth.scale=f.mouth.scale.lerp(Vector3(.5,2.4+.15*sin(now*30),.5),B.curve(a.groin))
	# Sick: queasy and tight-lipped, thrown wide open at every heave.
	if a.sick>0: f.mouth.scale=f.mouth.scale.lerp(Vector3(.8-.15*a.retch,.3+2.3*a.retch,.5),B.curve(a.sick))
	# Mostly shut; the lips part only to speak, grunt on a hit, exhale on a punch or pant.
	var open_y=f.mouth.scale.y
	var odt=clampf(now-open_at,0.0,.1) if open_at>=0.0 else 1.0
	open_at=now
	open_smooth=lerpf(open_smooth,open_y,1.0-exp(-odt*8.0))
	f.lips.position=f.mouth.position
	f.lips.rotation=f.mouth.rotation
	f.rim.scale=Vector3(.30*f.mouth.scale.x,.06,.135*clampf(.35+.62*open_y,.45,2.3))
	f.toothgap.visible=false
	# Upper teeth hang from under the top lip and show only when the mouth opens.
	var top=.072*open_y
	for n in 3:
		var t=f.upper[n]
		t.visible=false   # no teeth (Artem)
	for m in f.teeth: m.visible=inside>.5   # tongue only with the beige inside showing
	f.guard.visible=inside>.5
	var talk=B.sat((f.mouth.scale.y-.88)/1.3)
	f.nose.scale=Vector3(1+.16*talk-.08*blink+.2*pain,1-.12*talk+.22*blink,1+.1*talk)
	f.nose.rotation.z=.18*talk*sin(now*23+id)+.12*pain*sin(since*40)
	if k==1: f.Beard.position.y=-.032*(f.mouth.scale.y-.6)
	elif k==3: swing_filling(a,body,game)
	else:
		f.Ribbon.rotation.x=.14*sin(now*9)+a.gait*.39+.43*a.ext
		f.Ribbon.rotation.y=.24*sin(now*6)+.22*a.vel.dot(d.orthogonal())
	# The face is printed on the body: it never slides about. Only the pupils look around.
	var look=Vector2(clampf(.09*d.x-.16*turn+shake*.6+.05*sin(now*.9+id*3),-.3,.3),clampf(-.4*kn-.38*bow+.08*sin(now*.7+id),-.4,.3))
	if a.lost>0: look=look.lerp(Vector2(cos(now*11),sin(now*11))*.32,B.sat(a.lost*4))   # eyes rolling round
	if a.strike==2: body.rotate_object_local(Vector3.RIGHT,-.235*pain*(1-fall))
	# Expressions from Artem's sheet: fighting, surprised, confident smirk, shouting, exhausted.
	var dt=clampf(now-expr_time,0.0,.1)
	expr_time=now
	var fighting=game.phase in ["fight","intro","count","down","break","foul","sick","whirl"]
	var angry=B.sat((.55 if fighting else .25)+.3*a.guard+.5*a.ext)
	var tired=B.sat(1.15*fatigue-.2+a.defeat+.8*kn+.6*hg+.7*bow+B.sat(a.stagger*2.0))
	var smug=B.sat(maxf(1.0-(now-a.last_hit-.2)/1.1 if now>=a.last_hit else 0.0,maxf(a.victory,a.deny)))*(1-pain)
	var shout=B.sat(1.4*a.wind+a.charge_w)
	var shock=B.sat(1.3*pain+a.groin)
	var shut=maxf(maxf(wince*.95,fall*.94*(1-B.sat(a.lost*4))),0.0)
	# Mouth injuries: the lip darkens and swells, then splits and bleeds.
	if a.received==0:
		if teeth_lost or loose.size(): restore_tooth()
		knock=[0.0,0.0,0.0]
	if k==4:
		# Damp the silk at its roots as the fighter changes direction or takes a punch.
		var target=Vector3(-.085*a.vel.dot(d)+.21*pain,.24*turn,.08*a.gait*sin(a.walk)-.26*shake+.07*sin(now*3.1))
		for step in 4:
			silk_speed+=((target-silk.rotation)*145.0-silk_speed*13.0)*dt*.25
			silk.rotation+=silk_speed*dt*.25
	var lip_hurt=maxf(B.sat((a.received-5)/7.0)*injury,knock[2])
	# White inside once the mouth opens (Artem); the shut line stays dark. No bruises on the mouth.
	if open_smooth>.62: inside_on=true
	elif open_smooth<.34: inside_on=false
	inside=1.0 if inside_on else 0.0   # no fade: half-way looked see-through
	f.lipmat.set_shader_parameter("inside",inside)
	f.lipswell.visible=false   # Artem: on the mouth only the bruise colour, no lump
	var lip_grow=B.curve(lip_hurt)
	f.lipswell.scale=Vector3(.11+.05*lip_grow,.07+.04*lip_grow,.05+.03*lip_grow)
	f.lipswell.set_instance_shader_parameter("swell",lip_hurt)
	f.lipdrip.visible=false   # and no blood
	f.lipdrip.scale=Vector3(1,.4+.9*B.sat((lip_hurt-.45)/.4),1)
	fly_tooth(dt)
	hull=body.transform
	if k==1: update_wig(a,game)
	var kit=gear_nodes[k]
	if "glasses" in gear and kit.style!=glasses_style:
		debris.clear()
		glasses_state=0
		kit.glasses.free()
		kit.merge(Gear.eyewear(body,f,k,glasses_style),true)
	# One thing on the head: the hat or the cap, whichever came last (trying one on over the other).
	var head=""
	for id in gear: if id in ["hat","cap"]: head=id
	for id in ["glasses","stubble","hat","cap"]: gear_nodes[k][id].visible=(id==head if id in ["hat","cap"] else id in gear) and not k in Gear.NOT_ON.get(id,[])
	if "glasses" in gear: update_glasses(game,k)
	var hatted=gear_nodes[k].hat.visible
	if hatted: update_hat(game,k)
	else: hat_last=Vector3.INF
	var covered=hatted or gear_nodes[k].cap.visible
	for m in gear_nodes[k].band: m.visible=not covered
	# Under the cap: hide what would poke out, and give back only what we hid.
	var capped=gear_nodes[k].cap.visible
	for m in gear_nodes[k].under:
		if capped and m.visible:
			m.visible=false
			m.set_meta("capped",true)
		elif not capped and m.has_meta("capped"):
			m.visible=true
			m.remove_meta("capped")
	# Headwear goes on instead of the pickle's wig (a wig knocked off in flight stays as it is).
	if k==1 and head!="" and not wig.top_level: wig.visible=false
	hull_kind=k
	for j in 2:
		var s=2*j-1
		var trauma=a.damage[j]+a.damage[1-j]*.31
		var swell=maxf(B.sat((trauma-1.65)/5.8)*injury,.55*knock[j])
		var eye=f["e"+str(j)]
		# Low blow: eyes crossed and bulging up.
		var eye_look=look+Vector2(-s*.3,.12)*a.groin
		for m in f["pupils"+str(j)]: m.position=m.get_meta("rest")+Vector3(eye_look.x,eye_look.y,0)*f["eye_w"+str(j)]*.5
		# Swelling narrows the eye itself; the lids take over every other kind of closing.
		# A touch bigger than modelled.
		eye.scale=Vector3(1.07,1.07*clampf(1-.6*swell+.25*a.groin,.3,1.3),1.07)
		# Target: [upper lid, lid tilt (+ = inner corner down), lower lid, brow lift, brow angle].
		# Lids rest half down (Artem). Brows stay level; they only frown for the moment of a punch.
		var want=[.5,0.0,.27,0.0,0.0,0.0]
		for pose in [[tired,[.66,-.22,.31,.022,0.0,0.0]],[angry,[.5,.2,.31,-.008,0.0,0.0]],
				[smug,[.6,.12,.32,-.012,0.0,0.0] if j==id%2 else [.45,.2,.27,.03,0.0,0.0]],
				[shout,[.45,.3,.31,-.012,0.0,0.0]],[shock,[0.0,0.0,0.0,.062,0.0,0.0]]]:
			for n in 6: want[n]=lerpf(want[n],pose[1][n],pose[0])
		var live=expr[j]
		var ease=1.0-exp(-dt*14.0)
		for n in 6: live[n]=lerpf(live[n],want[n],ease)
		# A swollen eye keeps its lids where they are: they no longer blink or close.
		var hold=B.curve(maxf(B.sat((trauma-1.65)/3.0)*injury,.7*knock[j]))
		var lid_up=lerpf(maxf(live[0],maxf(blink,shut)),.38,hold)
		var lid_tilt=lerpf(live[1],0.0,hold)*(1-shut)
		var lid_low=lerpf(maxf(live[2],.35*maxf(blink,shut)),.12,hold)
		var holder=f["lidroot"+str(j)]
		var up_basis=Basis(Vector3.BACK,s*lid_tilt)*Basis(Vector3.RIGHT,lerpf(-1.48,1.62,lid_up))
		var low_basis=Basis(Vector3.BACK,-s*lid_tilt*.4)*Basis(Vector3.RIGHT,-lerpf(-1.48,1.5,lid_low))*Basis(Vector3.RIGHT,PI)
		var lid=holder.get_child(0)
		lid.set_instance_shader_parameter("up_pole",up_basis*Vector3.UP)
		lid.set_instance_shader_parameter("low_pole",low_basis*Vector3.UP)
		lid.set_instance_shader_parameter("bruise",maxf(B.sat((trauma-1.5)/5.0)*injury,knock[j]))
		var top_plane=holder.global_transform*Plane(up_basis*Vector3.UP,0.0)
		var low_plane=holder.global_transform*Plane(low_basis*Vector3.UP,0.0)
		for m in f["pupils"+str(j)]:
			m.set_instance_shader_parameter("top_cut",Vector4(top_plane.normal.x,top_plane.normal.y,top_plane.normal.z,top_plane.d))
			m.set_instance_shader_parameter("low_cut",Vector4(low_plane.normal.x,low_plane.normal.y,low_plane.normal.z,low_plane.d))
		var brow=f["brow"+str(j)]
		# Brows never sit still: a slow drift, a bob with the steps, knitted toward the nose in anger.
		var drift=.004*sin(now*1.7+j*2.1+id)+.005*a.gait*sin(a.walk*2.0)
		brow.position.y=1.348+live[3]+drift-.03*hold
		brow.position.x=brow.get_meta("x")-s*.024*live[5]
		# Gentle tilts only (Artem: brows must not stand on end).
		var frown=B.sat(a.ext*1.6+a.wind*.8)
		brow.rotation.z=s*.07*frown
		brow.position.x-=s*.012*frown
		var socket=f["socket"+str(j)]
		socket.visible=swell>.02
		# Upper lid droops over the eye and the lower one bulges as the swelling grows.
		var grow=B.curve(swell)
		# The mound sits behind the eyeball and grows forward until it nearly shuts the eye.
		var puff=f["lids"+str(j)]
		puff.position=Vector3(0,-.012,-.02)
		puff.scale=Vector3(.32+.07*grow,.3+.06*grow,.09+.08*grow)
		puff.set_instance_shader_parameter("swell",swell)
		# Blood rises in the white of the eye that took the hits, slowly, filling it only after a beating.
		f["sclera"+str(j)].set_instance_shader_parameter("redness",B.sat((trauma-1.2)/8.0)*injury)
		var bruise=maxf(B.sat((trauma-1.5)/6.0)*injury,knock[j])
		f["bruise"+str(j)].visible=bruise>.18
		f["bruise"+str(j)].scale=Vector3.ONE*(.78+.36*bruise)
		f["cut"+str(j)].visible=false   # Artem: no blood by the mouth
		var foot=a.feet[j]
		var kick=a.heel_height(j) if back else 0.0
		var sole_turn=0.0
		if back:
			# Compensate for accelerating torso rotation so the legs have time to extend.
			var phase=u*(1.45-.45*u)
			var release=.68 if j==a.support else .64
			var swing=B.curve((phase-release)/(1-release))
			sole_turn=B.curve((phase-.68)/.32)
			var target=B.xyz(a.pos-fd*(.49 if j else .44)-fd.orthogonal()*s*.47,.19)
			foot=foot.lerp(target,swing)
			foot.x-=.12*recoil
			foot.y+=lerpf(.19,0.0,limbs_drop)*(1.0-B.curve(a.recovery/.55))+.188*sin(PI*.5*sole_turn)+kick+pop*(1-sole_turn*.65)
			foot+=B.xyz(fd*(.22*kick+.48*pow(maxf(0,kick-.32),2)),0)
		elif suspended:
			var step=B.sat((rise-(.02 if j else .24))/.23)
			foot.y*=1-B.curve(rt/.21)
			if j:
				var stumble=B.sat((rt-.17)/.27)
				foot+=B.xyz(-fd*.15*B.curve(stumble),.065*sin(PI*stumble))
			var stride=d*.292+d.orthogonal()*.2
			foot=foot.lerp(B.xyz(a.pos+stride*s,0),B.curve(step))
			foot.y+=.09*sin(PI*step)
		elif a.face_down:
			# Legs stretched out behind him, beyond the hips.
			foot=foot.lerp(B.xyz(base+fd*.86-fd.orthogonal()*s*.26,.13),fall)
		if a.twist:
			# Feet turn only half as far as the hips and swap sides mid-spin: the legs tangle.
			foot=spun(foot+B.xyz(d.orthogonal()*s*.22*whirl,.06*whirl*j),base,yaw*.5)
		if kn:
			# Front foot planted ahead, back knee on the canvas with the toes behind.
			var kf=B.xyz(base+d*.46-side*s*.22,0) if j else B.xyz(base-d*.62-side*s*.215,0)
			foot=foot.lerp(kf,kn)
		if st>0:
			var across=a.sit_n.orthogonal()
			foot=foot.lerp(B.xyz(a.pos-a.sit_n*.95+across*s*.55,.09),st)
		if back:
			var out_dir=B.xyz(leg_side*s,0)
			foot+=out_dir*maxf(0,.155-(foot-B.xyz(base,0)).dot(out_dir))
			foot.x=clampf(foot.x,-4.32,4.32)
			foot.z=clampf(foot.z,-2.23,2.23)
		boots[j].rotation=Vector3(-a.feet[j].y*1.3,face-.22+.27*s+(.38*a.ext if not j else 0.0)+yaw*.5,-fd.x*fall*1.07)
		if back:
			var heading=lerp_angle(face-.22+.27*s,atan2(-fd.x,-fd.y)+.11*s,sole_turn)
			var pitch=lerpf(-a.feet[j].y*1.3,-PI*.5,sole_turn)-kick*.36
			boots[j].basis=Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,pitch)
		if kn:
			# +Z is the toe. Raise the heel about the toe box, keeping the
			# ankle pointed along the shin even when coming up from a fall.
			var pitch=0.0 if j else 1.49*kn
			var heading=lerp_angle(boots[j].rotation.y,face+.08*s,kn)
			var roll=boots[j].rotation.z*(1.0-kn)
			boots[j].rotation=Vector3(boots[j].rotation.x*(1.0-kn)+pitch,heading,roll)
			foot.y+=.274*sin(pitch)-.038*sin(2*pitch)
		if st>0:
			# Heels on the canvas, toes up and turned out.
			var r=boots[j].rotation
			boots[j].rotation=Vector3(lerpf(r.x,-1.15,st),lerp_angle(r.y,atan2(-a.sit_n.x,-a.sit_n.y)+s*.45,st),r.z*(1-st))
		boots[j].position=foot
		var hip=B.xyz(base+Vector2(cos(hip_yaw),-sin(hip_yaw))*.205*s,lerpf(a.y-.106-drop,.34,pelvis if back else fall)+a.lift+pop)
		if back:
			hip=hip.lerp(B.xyz(base-fd*.19+leg_side*s*.215,.32),B.curve(u/.73))
		elif a.face_down:
			hip=hip.lerp(B.xyz(base+fd*.28-fd.orthogonal()*s*.2,.3),fall)
		if st>0: hip=hip.lerp(B.xyz(a.pos-a.sit_n*.08+a.sit_n.orthogonal()*s*.2,.3),st)
		var ankle=foot+boots[j].basis*Vector3(0,.255,-.035)
		# Upright, the leg starts just inside the shorts hem: a thigh from up in the body
		# swung through the sides of the shorts on long strides.
		var upright=(1.0-fall)*(1.0-kn)*(1.0-st)*(0.0 if back or suspended else 1.0)
		if upright>0.0:
			var hem_y=a.y-.5-drop+a.lift+pop
			var leg_top=maxf(hem_y+.1,ankle.y+.12)
			if hip.y>leg_top: hip.y=lerpf(hip.y,leg_top,upright)
		var knee=hip.lerp(ankle,.53)+B.xyz(d*.115*(1-fall),.028)
		if back:
			# Let the knee rotate from forward to up as the heel rolls onto the mat.
			var bend_axis=B.xyz(-fd*cos(sole_turn*PI*.5),sin(sole_turn*PI*.5))
			var fold=.29*(1-sole_turn)+.22*sin(PI*sole_turn)
			knee=hip.lerp(ankle,.53)+bend_axis*fold+Vector3.UP*.028*(1-sole_turn)
			knee+=B.xyz(fd*.26,.56)*kick
		if suspended: knee+=B.xyz(-fd*.21,.045)*slump
		if st>0: knee=knee.lerp(hip.lerp(ankle,.5)+Vector3.UP*.13,st)
		if kn: knee=knee.lerp(B.xyz(base+d*.48-side*s*.22,.50) if j else B.xyz(base-d*.012-side*s*.215,.04),kn)
		deform(legs[j],hip,hip.lerp(knee,.38),knee,ankle)
		loose_shoe(a,j)
		var active=mini(a.attack,1)==j
		var up=B.sat(a.wind*.75+a.ext) if active and hook else 0.0
		var shoulder=B.xyz(base+side*s*.418*cos(turn)+d*(a.bend*.48+turn*s*.418+.3*kn)+Vector2(sin(slip.x),sin(slip.y))*.56+rn*.3,a.y+.56+(.19*a.ext if active else 0.0)+up*.16-drop*1.1)
		if a.windup>0 and not back:
			var rotated=side*cos(1.09)-d*sin(1.09)
			shoulder=shoulder.lerp(B.xyz(base+rotated*s*.43-d*.06,a.y+.56-.07*s),a.windup)
		# Counted out from one knee he goes over forward (head toward -fd): shoulders by the head.
		if a.face_down: shoulder=shoulder.lerp(B.xyz(base-fd*fall*1.0+fd.orthogonal()*s*fall*.3,.42),fall)
		else: shoulder=shoulder.lerp(B.xyz(base+fd*fall*.59+fd.orthogonal()*s*fall*.278,.54),fall)
		if back:
			shoulder=shoulder.lerp(body.position+body.basis*Vector3(-.4*s,.55,0),B.curve(u/.24))
		if suspended:
			shoulder=shoulder.lerp(B.xyz(base+fd.orthogonal()*s*.4-fd*.16*bow,1.4-.26*slump),brace)
		shoulder.y+=a.lift+pop*.72
		var arm_spread=.82 if a.face_down else .66
		var end=base+fd*fall*(.32 if j else 1.04)+fd.orthogonal()*s*fall*arm_spread
		# Face down: the hands went out to break the fall and lie either side of the head.
		if a.face_down: end=base-fd*fall*(1.12 if j else 1.32)+fd.orthogonal()*s*fall*.5
		var glove=a.fists[j].lerp(B.xyz(end.clamp(Vector2(-4.37,-2.32),Vector2(4.37,2.32)),.231),fall)
		if back:
			var release=B.drive_curve((u-.68-.025*j)/(.32-.025*j))
			end=base+fd*(.37 if j else .86)-leg_side*s*(1.12 if j else 1.06)
			glove=a.fists[j].lerp(B.xyz(end,.27),release)
			var hands_forward=B.xyz(base+d*.53+side*(.035 if j else -.035),1.08)
			glove=glove.lerp(hands_forward,brace_hands)
			glove+=B.xyz(-leg_side*s*.2,.27)*catch_arm
			glove.y+=release*(.13+.09*j)*(1-B.curve(age/(.11+.045*j)))+pop*.5
			if a.landed:
				glove.y+=.55*a.heel_height(j)
			glove.x=clampf(glove.x,-4.37,4.37)
			glove.z=clampf(glove.z,-2.28,2.28)
		var drape=0.0
		var hook_point=Vector3.ZERO
		if suspended:
			drape=B.curve((rt-.04*j)/.39)*(1-B.curve((rise-.57-.09*j)/.29))
			var grip=a.rope_grip(s).clamp(-B.ROPE+fd.orthogonal().abs()*.27,B.ROPE-fd.orthogonal().abs()*.27)
			var tangent=fd.orthogonal()
			var offset=(grip-a.pos).dot(tangent)
			var span=B.ROPE.dot(tangent.abs())-a.pos.dot(tangent)*signf(offset)
			var weight=1-absf(offset)/maxf(.1,span)
			hook_point=B.xyz(grip+fd*a.rope_deflection.x*weight,B.RIG_HEIGHT+.115-a.rope_deflection.y*weight)
			var hanging=hook_point+B.xyz(fd.orthogonal()*s*.16-fd*.32,-.34-.14*bow)
			glove=glove.lerp(hanging,drape)
			glove.y+=.31*sin(PI*drape)
		if a.over:
			var arc=sin(PI*fall)
			glove=shoulder+B.xyz(fd.orthogonal()*s*(.41+.38*arc)+fd*(-.28 if j else .44),-.31+.77*arc)
		else: glove.y+=a.lift
		if kn:
			# One glove propped on the front knee, the other down on the canvas.
			glove=glove.lerp(B.xyz(base+d*.72+side*.05,.57) if j else B.xyz(base+d*.22+side*s*.52,.2),kn)
		if a.wig_pick>=0.0 and wig:
			# Both gloves out to the wig, holding it either side all the way onto the head.
			var hands=B.curve(a.wig_pick/B.PICK[0])*(1.0-B.curve((a.wig_pick-B.PICK[3])/(B.PICK[4]-B.PICK[3])))
			glove=glove.lerp(wig.global_position+B.xyz(side*s*.3,.04),hands)
		if clinch_blend>0.0:
			if a.clinch_role==1:
				var push_hand=B.xyz(base+d*.59+d.orthogonal()*s*.24,1.08)
				glove=glove.lerp(push_hand,clinch_blend)
			else:
				var recoil_hand=B.xyz(base-d*.12+d.orthogonal()*s*.36,1.35)
				glove=glove.lerp(recoil_hand,clinch_blend)
		if j==0 and a.break_pose>0.0:
			shoulder=shoulder.lerp(B.xyz(base+d*.21+side*s*.32,1.37),a.break_pose)
		if a.twist:
			# Arms go round with the body and swing out like a spinning top.
			glove=glove.lerp(shoulder+B.xyz(side*s*.62,-.12),whirl*.8)
			shoulder=spun(shoulder,base,yaw)
			glove=spun(glove,base,yaw)
		var axis=shoulder.direction_to(glove)
		var wrist=glove-axis*.216
		var pole=B.xyz(side*s*.76-d*.48,-1).rotated(Vector3.UP,yaw)

		if up: pole=pole.lerp(B.xyz(side,.22),up)
		if j==1 and hook and a.charged_attack:
			pole=pole.lerp(B.xyz(side+d*.28,.14),a.hip_drive)
		if active and upper: pole=pole.lerp(B.xyz(-d*.27,-1),B.sat(a.wind+a.ext))
		pole= pole.slide(axis).normalized()
		var elbow=shoulder.lerp(wrist,.49)+pole*sqrt(maxf(.003,.506*.506-shoulder.distance_squared_to(wrist)*.25))*(1-fall)
		if back: elbow=elbow.lerp(shoulder.lerp(wrist,.43),brace_hands*.72)
		if j==1 and a.hook_level>0 and not suspended:
			# Choose a high elbow on the joint's solution circle, preserving both arm lengths.
			var level=a.hook_level*(1-maxf(kn,fall))
			var trailing=Vector2(elbow.x-glove.x,elbow.z-glove.z)
			if trailing.length_squared()<.001: trailing=side-d
			var offset=trailing.normalized()*clampf(trailing.length(),.46,.74)
			var raised=B.joint_limit(glove+B.xyz(offset,0),.19)
			var centre=shoulder.lerp(wrist,.49)
			var radius=sqrt(maxf(.003,.506*.506-shoulder.distance_squared_to(wrist)*.25))*(1-fall)
			var high_pole=(raised-centre).slide(axis)
			if high_pole.length_squared()>.0001:
				var bent_pole=pole.lerp(high_pole.normalized(),level)
				if bent_pole.length_squared()>.0001:
					elbow=centre+bent_pole.normalized()*radius
		if back:
			elbow=elbow.lerp(B.xyz(base+fd*(.39 if j else .71)-leg_side*s*.75,.195),B.curve((u-.46)/.54))
			elbow=B.joint_limit(elbow,.18)
		elbow.y=maxf(ground+.126,elbow.y)
		if suspended: elbow=elbow.lerp(hook_point,drape)
		if game.phase=="break" or (game.phase=="pause" and game.prior=="break"):
			elbow=B.joint_limit(elbow,.22)
			var other=game.pair[1-a.id]
			var normal=B.xyz(base.direction_to(other.pos),0)
			elbow-=normal*maxf(0,(elbow-B.xyz((base+other.pos)*.5,0)).dot(normal)+.18)
		var aim=elbow.direction_to(glove)
		var inside=spun(B.xyz(base+d*a.bend*.4+fd*fall*.58,shoulder.y-.055),base,yaw)
		elbows[j]=elbow
		deform(arms[j],shoulder.lerp(inside,.44),shoulder.lerp(inside,-.105),elbow,glove-aim*.17)
		arms[j].set_instance_shader_parameter("arm",1.0+a.profile.brawn)
		gloves[j].position=glove
		# Solve both wrists as left hands, then reflect the right across the fighter's midline.
		var lateral=hand_frame.z
		var left_aim=aim.bounce(lateral) if j==1 else aim
		var roll=-.54+(-1.42*a.ext if active and upper else up*.62)
		var wrist_basis=Basis(Quaternion(lateral,left_aim))*hand_frame*Basis(Vector3.BACK,roll)
		if j==1:
			# The mesh already mirrors local X, including the thumb.
			wrist_basis=Basis(-wrist_basis.x.bounce(lateral),wrist_basis.y.bounce(lateral),aim)
			var loaded_arm=maxf(a.windup,a.hook_level) if a.charged_attack or a.charging_right or a.queued_charge else 0.0
			if loaded_arm>0 and not back:
				# Use the forearm and body up axis to avoid the 180-degree wrist flip.
				var palm_up=Vector3.UP.slide(aim)
				if palm_up.length_squared()>.01:
					palm_up=palm_up.normalized()
					var palm_side=palm_up.cross(aim).normalized()
					var stable=Basis(palm_side,aim.cross(palm_side).normalized(),aim)
					wrist_basis=wrist_basis.orthonormalized().slerp(stable,loaded_arm)
		gloves[j].basis=wrist_basis
		gloves[j].scale=Vector3.ONE*1.09
		var elapsed=now-a.pad_time[j]
		if elapsed>=0 and elapsed<.19:
			var amount=a.pad_depth[j]*(1.0-B.curve((elapsed-.024)/.166))
			var normal=gloves[j].basis.transposed()*a.pad_axis[j]
			shells[j].material_override.set_shader_parameter("press",Vector4(normal.x,normal.y,normal.z,amount))
			loaded_pad[j]=true
		elif loaded_pad[j]:
			shells[j].material_override.set_shader_parameter("press",Vector4.ZERO)
			loaded_pad[j]=false
	if k==1 and winter_hat_white:
		update_winter_hat(a,body)

func update_winter_hat(a,body):
	var dt=1.0/60.0
	var position=body.global_position
	if not winter_hat_tracking_started:
		winter_hat_last_position=position
		winter_hat_last_hurt=a.hurt
		winter_hat_tracking_started=true
		return
	var local_velocity=body.global_transform.basis.inverse()*((position-winter_hat_last_position)/dt)
	winter_hat_last_position=position
	winter_hat_velocity+=Vector2(-local_velocity.x,-local_velocity.z)*(.65*dt)
	if a.hurt>winter_hat_last_hurt:
		winter_hat_velocity+=Vector2(randf_range(-.42,.42),randf_range(-.52,.52))*(.7+minf(.5,a.hit))
		winter_hat_last_hurt=a.hurt
	winter_hat_velocity+=(-winter_hat_sway*72.0-winter_hat_velocity*10.0)*dt
	winter_hat_sway=(winter_hat_sway+winter_hat_velocity*dt).limit_length(.3)
	winter_hat_white.set_shader_parameter("pom_sway",winter_hat_sway)
