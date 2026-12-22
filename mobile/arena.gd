extends Node3D
const Doll=preload("res://doll.gd")
const B=preload("res://boxer.gd")
var stage
var ringside=preload("res://apron.gd").new()
var shop_preview=false
var shop_center=.22
var shop_angle=0.
var shop_pitch=0.    # extra camera height over the showroom fighter, radians
var shop_far=0.      # 0..1 the camera steps back (the photo frame: room for the name under his feet)
var referee
var referee_motion
var camera=Camera3D.new()
var key=DirectionalLight3D.new()
var rim=DirectionalLight3D.new()
var world_env:Environment
var dolls=[]
var game   # set by main: who threw the punch, for the knocked-out tooth
var crowd=[]
var crowds_by_mesh=[]
var outside
var last_fans=-1.0
var ropes=[]
var strands=MultiMesh.new()
var low=false
# Phones (apps and phone browsers) skip the HD extras that cost the most per pixel: 2x MSAA
# roughly doubled the frame time and the wider shadow blur adds more. Desktops keep both.
var phone=OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
var referee_enabled=true
var covered_lobby=false
var tv=0.0   # 0..1 pre-fight push-in
var focus=Vector3(0,1.95,0)
var pitch=.27
var boom=9.0
var drops=[]
var drop_draw=MultiMeshInstance3D.new()
var drops_alive=false
# Sick: he pours it out under himself in a thick stream. Liquid blobs and bits of food fly on
# real ballistics (gravity, air drag) and land in a puddle that creeps out in uneven lobes and
# stays to the end of the bout; stepping in it splashes and squelches and kicks the bits about.
# The look is cartoon: round toon-shaded blobs, bilious yellow-green, with coloured chunks.
const PUKE_MAX=320
const CHUNK_MAX=70
const LOBE_MAX=48
var puke=[]
var chunks=[]
var lobes=[]
var puke_draw:MultiMeshInstance3D
var chunk_draw:MultiMeshInstance3D
var puddle_draw:MultiMeshInstance3D
var puke_alive=false
var puke_started=false
var puke_owed=[0.0,0.0]
var puke_round=-1
var puke_next=0
var chunk_next=0
var lobe_next=0
var tread={}     # foot key -> {at: where it last splashed, t: when}
var cursor=0
# Frames left in the start-up shader warm-up (see warm_up()).
var warm_left=4
var warmed=[]

func _ready():
	var backdrop=MeshInstance3D.new()
	backdrop.name="Backdrop"
	backdrop.mesh=QuadMesh.new()
	backdrop.cast_shadow=0
	var fabric=StandardMaterial3D.new()
	fabric.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	fabric.albedo_texture=preload("res://stands.png")
	backdrop.material_override=fabric
	camera.add_child(backdrop)
	backdrop.position.z=-45
	world_env=Environment.new()
	world_env.background_mode=Environment.BG_COLOR
	world_env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color=Color("aab8d2")
	world_env.ambient_light_energy=.29
	# No tone mapping or colour adjustment: in the Compatibility renderer either one adds a
	# full-screen pass, which measured as about a third of the frame on the GPU.
	camera.environment=world_env
	camera.fov=33
	camera.far=60
	add_child(camera)
	add_child(key)
	# Ring lights hang overhead: a steep key keeps shadows short and under the fighters.
	key.rotation_degrees=Vector3(-66,-24,0)
	key.light_color=Color("ffe7ce")
	key.light_energy=.82
	key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	# The ring is about 10 m across: a tighter shadow range spends the map's texels on it, so edges come out crisp.
	key.directional_shadow_max_distance=10
	key.shadow_normal_bias=.45
	rim.rotation_degrees=Vector3(-28,151,0)
	rim.light_color=Color("c7d9ff")
	rim.light_energy=.38
	add_child(rim)
	stage=preload("res://boxing.glb").instantiate()
	add_child(stage)
	add_child(ringside)
	ringside.widen(stage)
	referee=preload("res://referee.glb").instantiate()
	referee.name="TowelReferee"
	referee.position=Vector3(0,.081,-1.65)
	add_child(referee)
	referee_motion=preload("res://referee_motion.gd").new(referee)
	referee.visible=referee_enabled
	add_child(light_pool())
	var geo=CylinderMesh.new()
	geo.radial_segments=12
	geo.rings=19
	geo.cap_top=false
	geo.cap_bottom=false
	for i in 2: dolls.append(Doll.new(stage,i,geo))
	for m in stage.find_children("*","GeometryInstance3D",true,false): m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if phone:
		for d in dolls: d.mobile_shadows()
		# Split the referee's shadow at the same hinge as his skinned roll.
		for part in referee.find_children("*Roll","MeshInstance3D",true,false):
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Doll.shadow_shape(referee,Vector3(-.06,.7,-.07),.51,1.08)
		Doll.shadow_shape(referee_motion.hinge,Vector3(-.06,.6,-.07),.53,1.46)
	for i in 21:
		var n=stage.find_child("Fan"+str(i),true,false)
		n.position.z-=2.21
		var arms=[]
		for j in 2: arms.append(n.find_child("Wave%dx%d"%[i,j],true,false))
		crowd.append({node=n,base=n.position,arms=arms,flash=n.find_child("Flash"+str(i),true,false)})
		for m in n.find_children("*","MeshInstance3D",true,false): m.cast_shadow=0
	batch_fans()
	outside=stage.get_node("Outside")
	build_ropes()
	var ball=SphereMesh.new()
	ball.radial_segments=6
	ball.rings=3
	var water=StandardMaterial3D.new()
	water.albedo_color=Color("ccf6ff")
	water.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material=water
	# All drops share one MultiMesh: a single draw call however many are flying.
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=ball
	mm.instance_count=64
	mm.custom_aabb=AABB(Vector3(-8,-1,-6),Vector3(16,8,12))
	drop_draw.multimesh=mm
	drop_draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drop_draw)
	for i in 64:
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		drops.append({pos=Vector3.ZERO,size=Vector3.ZERO,vel=Vector3.ZERO,life=0.0})
	build_puke()
	build_smoke()
	quality(false)

# One instanced draw for all sixteen ropes. Deflection is still independent
# per strand, in metres in its own local frame.
func build_ropes():
	var mesh=CylinderMesh.new()
	mesh.top_radius=B.ROPE_RADIUS
	mesh.bottom_radius=B.ROPE_RADIUS
	mesh.radial_segments=8
	mesh.rings=15
	mesh.height=2.
	var draw=MultiMeshInstance3D.new()
	strands.transform_format=MultiMesh.TRANSFORM_3D
	strands.use_colors=true
	strands.use_custom_data=true
	strands.mesh=mesh
	strands.instance_count=16
	strands.custom_aabb=AABB(Vector3(-6,-1,-4),Vector3(12,5,8))
	draw.multimesh=strands
	draw.cast_shadow=0
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://rope.gdshader")
	draw.material_override=mat
	add_child(draw)
	for axis in 2:
		for s in [-1,1]:
			var r={axis=axis,s=s,speed=0.0,bend=0.0,sag=0.0,sag_speed=0.0,at=0.0,first=ropes.size()*4}
			var half=2.57 if axis==0 else 4.66
			var axes=Basis(Vector3.UP,PI/2 if axis==0 else 0.0)*Basis(Vector3.BACK,PI/2)
			for i in 4:
				var pos=Vector3(B.ROPE.x*s if axis==0 else 0.0,B.ROPE_LOW+i*B.ROPE_STEP,B.ROPE.y*s if axis else 0.0)
				strands.set_instance_transform(r.first+i,Transform3D(axes,pos))
				# (Instance colours reach the shader as they are: linear, as a source_color uniform was.)
				strands.set_instance_color(r.first+i,Color(["da2423","276dce","ffffff","df2721"][i]).srgb_to_linear())
				strands.set_instance_custom_data(r.first+i,Color(0,0,0,half))
			ropes.append(r)

# Darken the canvas toward the corners so the centre reads as a pool of overhead light.
# One multiplied quad instead of a spot light: the Compatibility renderer would redraw every lit object for it.
func light_pool():
	var pool=MeshInstance3D.new()
	var plane=PlaneMesh.new()
	plane.size=Vector2(10.4,6.2)
	pool.mesh=plane
	pool.position.y=.081
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://pool.gdshader")
	pool.material_override=mat
	return pool

func batch_fans():
	# Share identical audience geometry and material across animated parents.
	var groups={}
	for fan in crowd:
		for part in fan.node.find_children("*","MeshInstance3D",true,false):
			if part.get_parent()==fan.flash: continue
			var mesh=part.mesh
			var arrays=mesh.surface_get_arrays(0)
			var mat=mesh.surface_get_material(0)
			var key_id=[hash(arrays[Mesh.ARRAY_VERTEX]),hash(arrays[Mesh.ARRAY_TEX_UV]),mat]
			if not groups.has(key_id): groups[key_id]=[]
			groups[key_id].append(part)
	for group in groups.values():
		if group.size()<2: continue
		var draw=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=group[0].mesh
		mm.instance_count=group.size()
		mm.custom_aabb=AABB(Vector3(-9,-1,-14),Vector3(18,5,13))
		draw.multimesh=mm
		draw.cast_shadow=0
		add_child(draw)
		for p in group: p.hide()
		crowds_by_mesh.append([mm,group])

func sync_fans():
	for batch in crowds_by_mesh:
		var count=0
		for p in batch[1]:
			if p.get_parent().is_visible_in_tree():
				batch[0].set_instance_transform(count,p.global_transform)
				count+=1
		batch[0].visible_instance_count=count

# Per-device budget. Ignore the 30 Hz menus, app switches and isolated long
# frames. Keep lighting, gameplay, UI resolution and the saved preset intact.
var budget_level=0
var budget_elapsed=0.0
var budget_frames=0
var stable_windows=0
var slow_windows=0

func online_budget(online,phase,dt):
	if not online:
		if budget_level:
			budget_level=0
			quality(low)
		budget_frames=0
		budget_elapsed=0.0
		slow_windows=0
		stable_windows=0
		return
	if phase not in ["count","fight","down","foul","sick","whirl"] or dt>.18: return
	budget_elapsed+=dt
	budget_frames+=1
	if budget_elapsed<.85: return
	var fps=budget_frames/budget_elapsed
	budget_elapsed=0.0
	budget_frames=0
	slow_windows=slow_windows+1 if fps<(57.5 if phone else 53.) else 0
	stable_windows=stable_windows+1 if fps>=59 else 0
	var before=budget_level
	if slow_windows>=2 and budget_level<2:
		budget_level+=1
	elif stable_windows>=10 and budget_level>0 and (phase=="count" or phone):
		budget_level-=1
	if before!=budget_level:
		slow_windows=0
		stable_windows=0
		# A scale change must not rebuild the light atlas or reset materials.
		if phone:
			if before==2 or budget_level==2:
				for d in dolls: d.shadow_casters(not low and budget_level<2,true)
			refresh_crowd()
			resize()
		else:
			quality(low)

func quality(enabled):
	low=enabled
	# The atlas is global in Godot; resize it with the graphics preset and keep mobile economy low.
	RenderingServer.directional_shadow_atlas_set_size(1024 if low or phone or budget_level else 2048,true)
	# Both modes retain a short, soft body shadow; avoid broad, expensive shadow frusta.
	key.shadow_enabled=not covered_lobby
	key.shadow_blur=1.4 if low or phone else 1.85
	key.shadow_opacity=.76 if phone else (.90 if low else .86)
	# Desktops: 2x MSAA (4x cost too much). Phones: none (it doubled their frame time).
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED if low or phone or budget_level>=2 else Viewport.MSAA_2X
	# Avoid a negative texture LOD bias on small moving patterns at reduced render scales.
	get_viewport().texture_mipmap_bias=.42 if phone or low else .3
	key.light_color=Color("ffe7ce") if not low else Color("fff1db")
	key.light_energy=.82 if not low else .53
	rim.light_color=Color("c7d9ff") if not low else Color("d4e4ff")
	rim.light_energy=.38 if not low else .27
	world_env.ambient_light_color=Color("aab8d2") if not low else Color("c4b8a5")
	world_env.ambient_light_energy=.29 if not low else .22
	for d in dolls: d.shadow_casters(not low and budget_level<2,phone)
	refresh_crowd()
	resize()

# Behind full-screen panels the stands texture already fills the background.
func set_covered_lobby(covered:bool):
	if covered==covered_lobby: return
	covered_lobby=covered
	key.shadow_enabled=not covered
	refresh_crowd()

func refresh_crowd():
	for i in crowd.size():
		crowd[i].node.visible=fan_enabled(i)
	last_fans=-1.0

func fan_enabled(i:int)->bool:
	if covered_lobby: return false
	if phone: return i%(4 if budget_level==2 else 2)==0
	return (not low and budget_level<2) or i%2==0

func resize():
	var size=DisplayServer.window_get_size()
	var bg=camera.get_node("Backdrop")
	var height=90.2*tan(deg_to_rad(33.)*.5)
	var ratio=bg.material_override.albedo_texture.get_size().aspect()
	var w=maxf(height*ratio,height*maxi(1,size.x)/maxi(1,size.y))
	bg.mesh.size=Vector2(w,w/ratio)
	var pixels=maxf(1,size.x*size.y)
	if phone and get_viewport() is SubViewport:
		# Small phone windows can afford extra coverage for thin lines. At large
		# resolutions cap the actual fragment count, not the size of the HUD.
		get_viewport().size=mobile_size(size,low,budget_level)
		get_viewport().mesh_lod_threshold=1.35 if not low and budget_level==0 else 1.8
		return
	# A slight bilinear upscale softens the 3D image without filtering the HUD.
	# Artem wants the picture a little soft: never above 85 %, and 15 % under the pixel budget.
	var scale_limit=(.9 if low else .85)*[1.0,.90,.80][budget_level]
	var pixel_budget=570000.0 if low else (1030000.0 if phone else 1320000.0)
	get_viewport().scaling_3d_scale=clampf(.85*sqrt(pixel_budget*[1.0,.78,.62][budget_level]/pixels),.42,scale_limit)

static func mobile_size(size:Vector2i,economy:bool,level:int)->Vector2i:
	var pixels=maxf(1,size.x*size.y)
	var budget=(440000. if economy else 744000.)*[1.,.87,.71][level]
	var limit=([1.,.92,.84] if economy else [1.22,1.08,.96])[level]
	var scale=minf(limit,sqrt(budget/pixels))
	return Vector2i((Vector2(size)*scale).round()).maxi(2)

func fx(kind,b,strong):
	if kind!="hit": return
	# A shot to the face breaks shop glasses.
	if b.last_contact.distance_squared_to(b.head)<b.last_contact.distance_squared_to(b.torso): dolls[b.id].glasses_hit(b)
	if b.profile.model_index==3: dolls[b.id].spill(strong,-B.xyz(b.dir,0))
	# A hard shot leaves its mark on the face at once.
	if strong: dolls[b.id].bruise_now(game and game.pair[1-b.id].charged_attack)
	for i in (10 if low else (42 if strong else 16)):
		cursor=(cursor+1)%drops.size()
		var q=drops[cursor]
		q.pos=b.last_contact
		q.size=Vector3(1,1,2.5)*randf_range(.017,.046)
		q.vel=Vector3(randf_range(-2.9,2.9),randf_range(.59,3.98),randf_range(-2.15,2.15))-B.xyz(b.dir,0)*(4.95 if strong else 1.55)
		q.life=(.49 if strong else .29)+randf()*.28
	drops_alive=true

func toon_material() -> StandardMaterial3D:
	var toon=StandardMaterial3D.new()
	toon.vertex_color_use_as_albedo=true
	toon.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
	toon.specular_mode=BaseMaterial3D.SPECULAR_TOON
	toon.roughness=.3
	toon.rim_enabled=true
	toon.rim=.35
	return toon

func multi(mesh:Mesh,count:int,box:AABB) -> MultiMeshInstance3D:
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=count
	mm.custom_aabb=box
	for i in count:
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
		mm.set_instance_color(i,Color.WHITE)
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible=false
	add_child(node)
	return node

# Smoke off the whirling glove: a faint haze while it starts, a thick trail at full speed
# (puffs per second grow with the square of the glove's speed), and a cloud where it lands.
const SMOKE_MAX=80
var smoke=[]
var smoke_draw:MultiMeshInstance3D
var smoke_next=0
var smoke_carry=0.0
var smoke_last=Vector3.INF
var smoke_alive=false
var smoke_hit=false
const SPARK_MAX=60
var sparks=[]
var spark_draw:MultiMeshInstance3D
var spark_alive=false
const SPARK_COLORS=[Color(1,.95,.55),Color(1,.8,.25),Color(1,1,.9),Color(1,.6,.2)]
func eye_sparks(v):
	var side=v.dir.orthogonal()
	var height=1.55*v.profile.stature+v.profile.head_height-1.97+.12
	for e in 2:
		var eye=Vector3(v.pos.x,height,v.pos.y)+Vector3(v.dir.x,0,v.dir.y)*v.profile.body_radius*.95+Vector3(side.x,0,side.y)*(e*2-1)*.14
		for n in SPARK_MAX/2:
			var a=randf()*TAU
			var out=Vector3(v.dir.x,0,v.dir.y)*randf_range(.4,1.6)+Vector3(side.x,0,side.y)*(e*2-1)*randf_range(.2,1.4)+Vector3(cos(a),sin(a),0)*.9
			var q=sparks[e*(SPARK_MAX/2)+n]
			q.pos=eye
			q.vel=out*randf_range(1.6,3.4)+Vector3(0,1.2,0)
			q.span=randf_range(.5,1.1)
			q.life=q.span
			q.r=randf_range(.07,.14)
			q.col=SPARK_COLORS[randi()%SPARK_COLORS.size()]
	spark_alive=true

func update_sparks(dt):
	if not spark_alive:
		spark_draw.visible=false
		return
	spark_draw.visible=true
	var any=false
	var mm=spark_draw.multimesh
	for i in SPARK_MAX:
		var q=sparks[i]
		if q.life<=0:
			mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		any=true
		q.life-=dt
		q.vel.y-=6.0*dt
		q.vel*=exp(-dt*1.5)
		q.pos+=q.vel*dt
		var k=q.life/q.span
		# They flicker as they die out.
		var r=q.r*(.6+.4*k)*(.7+.3*sin(q.life*60.0+i))
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*r),q.pos))
		mm.set_instance_color(i,Color(q.col.r,q.col.g,q.col.b,k))
	spark_alive=any
func build_smoke():
	var gradient=Gradient.new()
	gradient.set_color(0,Color(1,1,1,1))
	gradient.set_color(1,Color(1,1,1,0))
	var tex=GradientTexture2D.new()
	tex.gradient=gradient
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(.5,.5)
	tex.fill_to=Vector2(1,.5)
	tex.width=64
	tex.height=64
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale=true
	mat.vertex_color_use_as_albedo=true
	mat.albedo_texture=tex
	var quad=QuadMesh.new()
	quad.size=Vector2.ONE
	quad.material=mat
	smoke_draw=multi(quad,SMOKE_MAX,AABB(Vector3(-8,-1,-6),Vector3(16,8,12)))
	for i in SMOKE_MAX: smoke.append({pos=Vector3.ZERO,vel=Vector3.ZERO,life=0.0,span=1.0,r0=.1,r1=.4})
	# Sparks out of his eyes when the blow lands: small, bright, added on top of the picture.
	var hot=mat.duplicate()
	hot.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	var dot=QuadMesh.new()
	dot.size=Vector2.ONE
	dot.material=hot
	spark_draw=multi(dot,SPARK_MAX,AABB(Vector3(-8,-1,-6),Vector3(16,8,12)))
	for i in SPARK_MAX: sparks.append({pos=Vector3.ZERO,vel=Vector3.ZERO,life=0.0,span=1.0,r=.05,col=Color.WHITE})

func puff(p:Vector3,v:Vector3,r0:float,r1:float,span:float):
	smoke_next=(smoke_next+1)%SMOKE_MAX
	var q=smoke[smoke_next]
	q.pos=p
	q.vel=v
	q.r0=r0
	q.r1=r1
	q.span=span
	q.life=span
	smoke_alive=true

func update_smoke(game,dt):
	if game.phase=="whirl":
		var o=game.pair[game.whirl_by]
		var g:Vector3=o.fists[o.whirl_hand]
		if smoke_last!=Vector3.INF and o.whirl_wind>.5 and not game.whirl_hit:
			var speed=(g-smoke_last).length()/maxf(dt,.001)
			var k=clampf(speed/36.0,0,1)
			smoke_carry+=(5.0+120.0*k*k)*(.5 if low or phone else 1.0)*dt if speed>1.5 else 0.0
			while smoke_carry>=1.0:
				smoke_carry-=1.0
				var j=Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))*.06
				puff(g.lerp(smoke_last,randf())+j,(g-smoke_last).normalized()*-.4+Vector3(0,.25,0),.1+.1*k,.4+.45*k,.7+.6*randf())
		smoke_last=g
		if game.whirl_hit and not smoke_hit:
			smoke_hit=true
			eye_sparks(game.pair[1-game.whirl_by])
			for n in (8 if low or phone else 14):
				var a=randf()*TAU
				var out=Vector3(cos(a),randf_range(-.3,.8),sin(a))*randf_range(.6,1.6)
				puff(g+out*.1,out,.18,.75,.9+.5*randf())
	else:
		smoke_last=Vector3.INF
		smoke_hit=false
		smoke_carry=0.0
	update_sparks(dt)
	if not smoke_alive:
		smoke_draw.visible=false
		return
	smoke_draw.visible=true
	var any=false
	var mm=smoke_draw.multimesh
	for i in SMOKE_MAX:
		var q=smoke[i]
		if q.life<=0:
			mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		any=true
		q.life-=dt
		q.vel*=exp(-dt*2.2)
		q.vel.y+=.35*dt
		q.pos+=q.vel*dt
		var k=1.0-q.life/q.span
		var r=lerpf(q.r0,q.r1,1.0-pow(1.0-k,2))
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*r),q.pos))
		mm.set_instance_color(i,Color(.9,.89,.86,.72*(1.0-k)*clampf(k*8.0,0,1)))
	smoke_alive=any

func build_puke():
	var toon=toon_material()
	var blob=SphereMesh.new()
	blob.radial_segments=10
	blob.rings=6
	blob.material=toon
	puke_draw=multi(blob,PUKE_MAX,AABB(Vector3(-8,-1,-6),Vector3(16,8,12)))
	# Bits of food: a coarse, lumpy little shape, squashed and turned differently each time.
	var bit=SphereMesh.new()
	bit.radial_segments=5
	bit.rings=3
	bit.material=toon
	chunk_draw=multi(bit,CHUNK_MAX,AABB(Vector3(-8,-1,-6),Vector3(16,8,12)))
	var pool=SphereMesh.new()
	pool.radial_segments=14
	pool.rings=4
	pool.material=toon
	puddle_draw=multi(pool,LOBE_MAX,AABB(Vector3(-8,-1,-6),Vector3(16,3,12)))
	for i in PUKE_MAX: puke.append({pos=Vector3.ZERO,vel=Vector3.ZERO,r=0.0,life=0.0,col=Color.WHITE,drop=false})
	for i in CHUNK_MAX: chunks.append({pos=Vector3.ZERO,vel=Vector3.ZERO,size=Vector3.ONE,turn=Basis(),spin=Vector3.ZERO,life=0.0,rest=false,col=Color.WHITE})
	for i in LOBE_MAX: lobes.append({pos=Vector3.ZERO,r=0.0,goal=0.0,yaw=0.0,sx=1.0,creep=Vector2.ZERO,on=false})

const PUKE_COLORS=[Color("9fb532"),Color("88a02a"),Color("b3c447"),Color("c4b03c"),Color("7a9324")]
# Carrot, peas, sweetcorn, bread, tomato skin.
const CHUNK_COLORS=[Color("e0782a"),Color("6fa83a"),Color("f0cc3a"),Color("d8b57a"),Color("c4452e")]
func throw_blob(p:Vector3,v:Vector3,r:float,drop:=false):
	puke_next=(puke_next+1)%PUKE_MAX
	var q=puke[puke_next]
	q.drop=drop
	q.pos=p
	q.vel=v
	q.r=r
	q.life=3.0
	q.col=PUKE_COLORS[randi()%PUKE_COLORS.size()]
	puke_alive=true

func throw_chunk(p:Vector3,v:Vector3):
	chunk_next=(chunk_next+1)%CHUNK_MAX
	var c=chunks[chunk_next]
	c.pos=p
	c.vel=v
	var r=randf_range(.016,.034)
	c.size=Vector3(r*randf_range(.7,1.5),r*randf_range(.45,.9),r*randf_range(.7,1.4))
	c.turn=Basis.from_euler(Vector3(randf()*TAU,randf()*TAU,randf()*TAU))
	c.spin=Vector3(randf_range(-9,9),randf_range(-9,9),randf_range(-9,9))
	c.life=1.0
	c.rest=false
	c.col=CHUNK_COLORS[randi()%CHUNK_COLORS.size()]
	puke_alive=true

func puddle_at(x:float,z:float) -> bool:
	for d in lobes:
		if d.on and d.r>.02 and Vector2(d.pos.x-x,d.pos.z-z).length()<d.r*maxf(d.sx,1.0/d.sx)*.85: return true
	return false

# A blob lands: it feeds the lobe it falls in (growing by its volume) or starts a new one, and
# a well-fed lobe pushes out a smaller one at its edge: the outline creeps out unevenly.
func pool_at(p:Vector3,r:float):
	var best=null
	var near=INF
	for d in lobes:
		if not d.on: continue
		var dist=Vector2(d.pos.x-p.x,d.pos.z-p.z).length()
		if dist<d.goal*.75+.03 and dist<near:
			near=dist
			best=d
	var volume=r*r*r/.0022
	if best==null or (best.goal>.2 and randf()<.35):
		var at=Vector3(p.x,0,p.z)
		if best:
			var out=Vector2(p.x-best.pos.x,p.z-best.pos.z)
			out=(out.normalized() if out.length()>.01 else Vector2.from_angle(randf()*TAU)).rotated(randf_range(-.7,.7))
			at=best.pos+Vector3(out.x,0,out.y)*best.goal*randf_range(.55,.95)
		lobe_next=(lobe_next+1)%LOBE_MAX
		best=lobes[lobe_next]
		best.on=true
		best.pos=Vector3(at.x,.003+.0004*(lobe_next%7),at.z)
		best.r=0.0
		best.goal=0.0
		best.yaw=randf()*TAU
		best.sx=randf_range(.6,1.6)
		best.creep=Vector2.from_angle(randf()*TAU)*randf_range(.02,.07)
	best.goal=minf(.34,sqrt(best.goal*best.goal+volume))

# A foot comes down in the puddle: a splash of drops, the bits kicked about, a squelch.
func splash(at:Vector3,push:Vector3,sound,loud:float):
	for k in (4 if low else 8):
		var a=randf()*TAU
		var v=Vector3(cos(a),0,sin(a))*randf_range(.4,1.2)+Vector3(0,randf_range(1.0,2.2),0)+push*.35
		throw_blob(at+Vector3(0,.03,0),v,randf_range(.012,.024),true)
	for c in chunks:
		if c.life>0 and c.rest and Vector2(c.pos.x-at.x,c.pos.z-at.z).length()<.22:
			var a=randf()*TAU
			c.vel=Vector3(cos(a),0,sin(a))*randf_range(.3,.9)+Vector3(0,randf_range(.8,1.6),0)+push*.3
			c.rest=false
			puke_alive=true
	sound.fx("squelch",randf_range(.85,1.15),-14.0+6.0*loud)

func update_puke(game,dt,sound):
	# Don't clear 438 inactive instances on every menu frame or scan an
	# untouched pool during the bout. A landed chunk/lobe stays visible.
	if not puke_started and game.pair[0].retch<=.25 and game.pair[1].retch<=.25:
		puke_round=game.round_no
		return
	# It stays on the canvas to the end of the bout: cleared only for a new one.
	if game.phase=="intro" or game.round_no<puke_round:
		puke_started=false
		for d in lobes: d.on=false
		for q in puke: q.life=0.0
		for c in chunks: c.life=0.0
		tread.clear()
	puke_round=game.round_no
	for p in game.pair:
		if p.retch>.25 and p.sick>.5 and dt<.2:
			puke_started=true
			# Pours out under him in a thick stream; harder heaves, a heavier gush.
			puke_owed[p.id]+=dt*(110.0 if low else 240.0)*p.retch
			var fd=B.xyz(p.dir,0)
			var mouth=p.head+fd*.24+Vector3(0,-.13,0)
			# Straight out of the drawn mouth, the way the face points (down when he is doubled over).
			var lips=dolls[p.id].mouth_at(p)
			if lips:
				mouth=lips[0]
				fd=lips[1]
			var side=fd.cross(Vector3.UP).normalized()
			while puke_owed[p.id]>=1.0:
				puke_owed[p.id]-=1.0
				# A strong gush: shot out of the mouth, then gravity bends it down to the canvas.
				var v=fd*randf_range(.9,1.3)*(.5+.7*p.retch)+Vector3(0,-randf_range(.5,1.0),0)+side*randf_range(-.28,.28)
				if randf()<.15: throw_chunk(mouth,v*randf_range(.9,1.1))
				else: throw_blob(mouth+side*randf_range(-.07,.07)+fd*randf()*.04,v,randf_range(.05,.075))
		else:
			puke_owed[p.id]=0.0
	var any_pool=false
	for d in lobes:
		if d.on: any_pool=true
	# Feet in the puddle: the fighters' feet, and the referee as he walks through.
	if any_pool:
		var feet=[]
		for p in game.pair:
			for j in 2: feet.append([str(p.id)+"-"+str(j),p.feet[j],B.xyz(p.vel,0),p.vel.length()])
		if referee_enabled: feet.append(["ref",Vector3(game.referee_x,0,game.referee_z),Vector3.ZERO,game.referee_speed])
		for f in feet:
			var key=f[0]
			var at:Vector3=f[1]
			var last=tread.get(key)
			if last==null:
				tread[key]={at=at,t=-9.0}
				continue
			if Vector2(at.x-last.at.x,at.z-last.at.z).length()>.16:
				last.at=at
				if puddle_at(at.x,at.z) and game.now-last.t>.12:
					last.t=game.now
					splash(Vector3(at.x,0,at.z),f[2],sound,clampf(f[3]/3.0,0,1))
	puddle_draw.visible=any_pool
	if any_pool:
		var pm=puddle_draw.multimesh
		for i in LOBE_MAX:
			var d=lobes[i]
			if not d.on:
				pm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
				continue
			# Viscous spreading: quick at first, slowing as it thins; each lobe drifts its own way.
			var grow=(d.goal-d.r)*(1.0-exp(-dt*3.0))
			d.r+=grow
			d.pos+=Vector3(d.creep.x,0,d.creep.y)*grow*3.0
			var b=Basis(Vector3.UP,d.yaw).scaled(Vector3(d.r*d.sx,.011,d.r/d.sx))
			pm.set_instance_transform(i,Transform3D(b,d.pos))
			pm.set_instance_color(i,Color("8fa52b") if i%3 else Color("9db236"))
	var any_chunk=false
	for c in chunks:
		if c.life>0: any_chunk=true
	chunk_draw.visible=any_chunk
	if not puke_alive and not any_chunk:
		puke_draw.visible=false
		return
	var flying=false
	var cm=chunk_draw.multimesh
	for i in CHUNK_MAX:
		var c=chunks[i]
		if c.life<=0:
			cm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		if not c.rest:
			flying=true
			c.vel.y-=9.8*dt
			c.vel*=exp(-dt*.3)
			c.pos+=c.vel*dt
			c.turn=Basis.from_euler(c.spin*dt)*c.turn
			var floor_y=.012+c.size.y*.5
			if c.pos.y<=floor_y:
				c.pos.y=floor_y
				# Lands in the slop: settles flat where it fell, a little skid.
				c.rest=true
				c.vel=Vector3.ZERO
				pool_at(c.pos,.018)
		cm.set_instance_transform(i,Transform3D(c.turn.orthonormalized()*Basis.from_scale(c.size),c.pos))
		cm.set_instance_color(i,c.col)
	puke_draw.visible=true
	puke_alive=flying
	var mm=puke_draw.multimesh
	for i in PUKE_MAX:
		var q=puke[i]
		if q.life<=0:
			mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		q.life-=dt
		# Ballistic flight with air drag.
		q.vel.y-=9.8*dt
		q.vel*=exp(-dt*.45)
		q.pos+=q.vel*dt
		if q.pos.y<=q.r*.35:
			# Splatters where the stream hits: droplets fly up and out around the impact.
			if not q.drop and q.vel.length()>1.5 and randf()<(.45 if low else .9):
				var vin=Vector3(q.vel.x,0,q.vel.z)
				for k in (2 if low else 4):
					var a=randf()*TAU
					var out=Vector3(cos(a),0,sin(a))*randf_range(.5,1.4)+vin*.35+Vector3(0,randf_range(.9,2.0),0)
					throw_blob(Vector3(q.pos.x,.02,q.pos.z),out,randf_range(.01,.02),true)
			if q.drop: pool_at(q.pos,q.r*.6)
			else: pool_at(q.pos,q.r)
			q.life=0.0
			mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			continue
		puke_alive=true
		# Stretched along its fall: the stream reads as one gush.
		var speed=q.vel.length()
		var along=q.vel/speed if speed>.01 else Vector3.DOWN
		var side=along.cross(Vector3.UP if absf(along.y)<.95 else Vector3.RIGHT).normalized()
		var up=side.cross(along).normalized()
		var stretch=1.0+clampf(speed*.6,0,2.4)
		var thin=1.0/sqrt(stretch)
		mm.set_instance_transform(i,Transform3D(Basis(side*q.r*thin,up*q.r*thin,along*q.r*stretch),q.pos))
		mm.set_instance_color(i,q.col)
	if not puke_alive: puke_draw.visible=false

# Bruises, cuts, swelling, dizzy stars and the other characters are hidden until needed.
# Drawing something for the first time compiles its shader, which stalls a phone for tens of
# milliseconds mid-fight. Show every hidden mesh for a few frames at start-up, behind the splash.
func warm_up():
	if warm_left==4:
		for m in find_children("*","GeometryInstance3D",true,false):
			if m.is_visible_in_tree(): continue
			var n=m
			while n and n!=self:
				if n is Node3D and not n.visible: warmed.append(n)
				n=n.get_parent()
	warm_left-=1
	for n in warmed: n.visible=warm_left>0
	if warm_left==0: warmed.clear()

func update(game,dt,sound):
	referee.position.x=game.referee_x
	referee.position.z=game.referee_z
	var show_ref=referee_enabled and not shop_preview and not covered_lobby
	if show_ref:
		# The pickle's wig, worn or lying on the canvas: the referee's mittens stay out of it.
		referee_motion.wigs.clear()
		for d in dolls:
			if d.wig and d.wig.is_inside_tree() and d.wig.is_visible_in_tree() and not d.concealed:
				var box:AABB=d.wig.global_transform*d.wig.get_aabb()
				referee_motion.wigs.append([box.get_center(),(box.size.x+box.size.y+box.size.z)/6.0])
		referee_motion.update(game,sound)
	var a=game.pair[0]
	var b=game.pair[1]
	var now=game.now
	var down=game.pair[game.downed] if game.phase=="down" and game.downed>=0 else (a if a.down else b)
	var ko=B.curve(down.fall_pose if down.knockdown_fall else down.down/.6)
	var depth=absf(a.pos.y-b.pos.y)
	var gap=absf(a.pos.x-b.pos.x)
	var align=B.curve(1-gap/2.05)
	var aspect=get_viewport().get_visible_rect().size.aspect()
	var distance=maxf(7.43+.75*depth,(gap*.5+1.42+ko*.36)/maxf(.25,aspect*tan(deg_to_rad(camera.fov)*.5))+depth*.45)
	var f=1-exp(-dt*9)
	if game.phase=="intro": distance=8.55
	# TV touch: the camera moves in while they touch gloves and eases back out as they part.
	var push=0.0
	# Close while they touch gloves, easing out as they back off to their marks.
	if game.phase=="count": push=1.0-B.curve((3.0-game.wait-1.05)/2.4)
	tv=lerpf(tv,push,1-exp(-dt*(5.0 if push>tv else 3.0)))
	distance*=1.0-.22*tv
	# After the final bell the camera slowly pulls back from the whole ring.
	if game.phase=="end": distance*=1.0+.42*B.curve(game.end_t/6.0)
	var center=(a.pos+b.pos)*.5+down.fall_dir*ko*Vector2(.62,.94)
	focus=focus.lerp(B.xyz(center,1.43+down.lift*.62-.42*ko if down.over else (1.95 if game.phase=="intro" else 1.52+.12*tv)),f)
	pitch=lerpf(pitch,.27+.44*align+.044*depth+.18*ko,1-exp(-dt*7))
	boom=lerpf(boom,distance*(1-.053*align)+1.28*ko+.49+(1.85+maxf(0,down.lift)*.7+depth*.44 if down.over else 0.0),f)
	if game.phase=="intro" and game.select<2:
		# Lobby close-up: the fighter being picked fills one half, his card the other.
		var p=game.pair[game.select]
		var side=1.0 if game.select==0 else -1.0
		var close=4.35
		var half_w=close*tan(deg_to_rad(camera.fov)*.5)*aspect
		focus=focus.lerp(Vector3(-p.dir.x*2.83+side*half_w*.44,1.32,p.pos.y),1-exp(-dt*6))
		boom=lerpf(boom,close,1-exp(-dt*6))
		pitch=lerpf(pitch,.12,1-exp(-dt*6))
	camera.position=focus+Vector3(sin(now*211)*game.shake,boom*sin(pitch)+cos(now*187)*game.shake,boom*cos(pitch))
	camera.look_at(focus)
	referee.visible=show_ref
	# Cut away foreground ropes and posts in the showroom only. The closest
	# rope is 2.57 m from the centre, beyond even an extended glove.
	# Keep more depth precision for close layers of fabric and details on faces.
	# In the photo frame the canvas reaches the bottom edge closer in: cut nearer (still past the front ropes).
	camera.near=4.48-.52*shop_far if shop_preview else .45
	# The photo frame takes in a little more (wider, not further: the near cut would show under the ring).
	var field=33.0+7.0*shop_far
	if not is_equal_approx(camera.fov,field):
		camera.fov=field
		camera.get_node("Backdrop").scale=Vector3.ONE*tan(deg_to_rad(field)*.5)/tan(deg_to_rad(33.)*.5)
	if shop_preview:
		var yaw=.53-shop_angle
		var lift=.065+shop_pitch
		var orbit=Vector3(sin(yaw)*cos(lift),sin(lift),cos(yaw)*cos(lift))
		var right=Vector3(cos(yaw),0,-sin(yaw))
		var dist=6.18
		# Looking down, aim nearer the head so the top of it stays in the middle of the frame.
		var aim=Vector3(0,1.44-.22*shop_far+.45*sin(maxf(shop_pitch,0.)),0)+right*dist*tan(deg_to_rad(camera.fov)*.5)*aspect*(1.-2.*shop_center)
		# Give an extended jab a little more room inside the portrait crop.
		if shop_far>0. and game.photo_pose==1:
			aim+=right*clampf((a.fists[0]-aim).dot(right)*.15,-.22,.22)*shop_far
		camera.position=aim+orbit*dist
		camera.look_at(aim)
	outside.visible=down.over
	for p in game.pair:
		if warm_left==0 and game.phase=="intro" and game.select<2 and p.id!=game.select:
			dolls[p.id].show_in_lobby(true)
			continue
		dolls[p.id].draw(p,game,sound.jaw(p.id))
	update_ropes(game,dt)
	for p in game.pair:
		if dolls[p.id].concealed: continue
		dolls[p.id].fit_gloves(p,dolls[1-p.id],ropes)
	if sound.has_method("chirp"): sound.chirp(dolls[0].birds_singing or dolls[1].birds_singing)
	update_puke(game,dt,sound)
	update_smoke(game,dt)
	if drops_alive:
		drops_alive=false
		var mm=drop_draw.multimesh
		for i in drops.size():
			var q=drops[i]
			if q.life<=0: continue
			q.vel.y-=dt*10.8
			q.pos+=q.vel*dt
			q.life-=dt
			if q.pos.y<0: q.life=0.0
			var alive=q.life>0
			drops_alive=drops_alive or alive
			# Stretch each drop along its flight, as the separate nodes did with their scale.
			var heading=q.vel.normalized() if q.vel.length()>.01 else Vector3.FORWARD
			var basis=Basis.looking_at(heading,Vector3.RIGHT if absf(heading.y)>.98 else Vector3.UP).scaled_local(q.size) if alive else Basis.from_scale(Vector3.ZERO)
			mm.set_instance_transform(i,Transform3D(basis,q.pos))
	if warm_left>0:
		warm_up()
	var update_fans=last_fans<0 or (not covered_lobby and now-last_fans>=(.065 if low or budget_level else .029))
	# MultiMeshes have a shared bounding box. Cull whole spectators before
	# uploading transforms, including the rows behind the moving shop camera.
	var planes=camera.get_frustum() if phone and update_fans and not covered_lobby else []
	for i in crowd.size():
		if not update_fans: break
		var c=crowd[i]
		if not planes.is_empty() and fan_enabled(i):
			var seen=true
			for plane in planes:
				if plane.distance_to(c.base)>2.6:
					seen=false
					break
			c.node.visible=seen
		if not c.node.visible: continue
		var rally=B.sat(1.35-now+game.pair[int(i>=10)].last_hit)
		var u=now*(5+i%5)+i*4.52
		var excite=.136+.43*game.cheer+.59*rally
		c.node.position=c.base
		c.node.position.y+=maxf(0,sin(u*.75))*(.061+excite*.32)
		if down.over and down.fall_dir.y<0:
			c.node.position.z-=5.3*B.curve(down.down/.78)*B.curve((2.7-absf(c.base.x-down.pos.x-down.fall_dir.x*1.55))/1.8)
		c.node.rotation=Vector3(0,.126*cos(u*.57)+(focus.x-c.base.x)*.075,.088*sin(u*.61))
		if c.flash: c.flash.visible=game.cheer>.3 and sin(now*13+i*5)>.96
		for j in 2: c.arms[j].rotation.z=(1-2*j)*(.79-.36*rally+(.34+excite*.28)*sin(u+j))
	if update_fans:
		last_fans=now
		sync_fans()

func update_ropes(game,dt):
	for r in ropes:
		var load_force=0.0
		var weight=0.0
		var hanging=null
		for p in game.pair:
			var hand_id=r.axis*2+(1 if r.s>0 else 0)
			var margin=B.LIMIT[r.axis]-r.s*p.pos[r.axis]
			if p.over and (margin<-.46 or p.lift>1.3): continue
			var force=B.sat(1-margin/.21)*(.105+.11*B.sat(p.hit*6))
			# Someone hanging on this rope pulls it out and down.
			if p.rope_down and p.rope_n[r.axis]==r.s:
				hanging=p
				weight=.18*p.rope_load*p.relative_mass()
				force=maxf(force,.23*p.rope_load*p.relative_mass())
			if p.hang_w>0 and p.rope_n[r.axis]==r.s: force=maxf(force,.24*p.hang_w)
			if p.rope_press>0 and p.rope_n[r.axis]==r.s: force=maxf(force,.34*p.rope_press*p.relative_mass())
			if p.rope_push[hand_id]>0.0:
				var hand_force=p.rope_push[hand_id]
				force=maxf(force,.36*hand_force)
				weight=maxf(weight,.20*hand_force)
				r.at=p.rope_at[hand_id]
			if force>load_force:
				load_force=force
				r.at=p.rope_at[hand_id] if p.rope_push[hand_id]>0.0 else (p.pos.y if r.axis==0 else -p.pos.x)
		var span=B.ROPE[1-r.axis]
		r.at=clampf(r.at,.01-span,span-.01)
		# A resting side needs neither integration nor twelve shader updates.
		# Settle the very last sub-pixel oscillation once, including on the GPU.
		if not hanging and load_force==0. and weight==0.:
			if r.bend==0. and r.sag==0. and r.speed==0. and r.sag_speed==0.: continue
			if maxf(absf(r.bend),absf(r.sag))<.0001 and maxf(absf(r.speed),absf(r.sag_speed))<.001:
				r.bend=0.
				r.sag=0.
				r.speed=0.
				r.sag_speed=0.
		var elapsed=minf(dt,.1) if game.phase!="pause" else 0.0
		while elapsed>0:
			var step=minf(elapsed,B.DT)
			r.speed+=((load_force-r.bend)*288-10*r.speed)*step
			r.bend+=r.speed*step
			r.sag_speed+=((weight-r.sag)*245-12*r.sag_speed)*step
			r.sag+=r.sag_speed*step
			elapsed-=step
		if hanging: hanging.rope_deflection=Vector2(r.bend,r.sag)
		for index in 4:
			var load_ratio=B.ROPE_LOAD[index]
			var push=r.s*r.bend*lerpf(1,load_ratio,B.sat(r.sag*6))
			strands.set_instance_custom_data(r.first+index,Color(push,r.sag*load_ratio,r.at,span))
