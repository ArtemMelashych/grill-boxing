extends Node3D
const Doll=preload("res://doll.gd")
const B=preload("res://boxer.gd")
var stage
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
var low=false
# Phones (apps and phone browsers) skip the HD extras that cost the most per pixel: 2x MSAA
# roughly doubled the frame time and the wider shadow blur adds more. Desktops keep both.
var phone=OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
var referee_enabled=true
var tv=0.0   # 0..1 pre-fight push-in
var focus=Vector3(0,1.95,0)
var pitch=.27
var boom=9.0
var drops=[]
var drop_draw=MultiMeshInstance3D.new()
var drops_alive=false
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
	for d in dolls: d.shadow_casters()
	for i in 21:
		var n=stage.find_child("Fan"+str(i),true,false)
		var arms=[]
		for j in 2: arms.append(n.find_child("Wave%dx%d"%[i,j],true,false))
		crowd.append({node=n,base=n.position,arms=arms,flash=n.find_child("Flash"+str(i),true,false)})
		for m in n.find_children("*","MeshInstance3D",true,false): m.cast_shadow=0
	batch_fans()
	outside=stage.get_node("Outside")
	for axis in 2:
		for s in [-1,1]:
			var r={axis=axis,s=s,speed=0.0,bend=0.0,sag=0.0,sag_speed=0.0,at=0.0,mats=[]}
			var half=2.57 if axis==0 else 4.66
			for i in 4:
				var rope=MeshInstance3D.new()
				var mesh=CylinderMesh.new()
				mesh.top_radius=B.ROPE_RADIUS
				mesh.bottom_radius=B.ROPE_RADIUS
				mesh.radial_segments=8
				mesh.rings=15
				mesh.height=half*2
				rope.mesh=mesh
				rope.position=Vector3(B.ROPE.x*s if axis==0 else 0.0,B.ROPE_LOW+i*B.ROPE_STEP,B.ROPE.y*s if axis else 0.0)
				rope.basis=Basis(Vector3.UP,PI/2 if axis==0 else 0.0)*Basis(Vector3.BACK,PI/2)
				var mat=ShaderMaterial.new()
				mat.shader=preload("res://rope.gdshader")
				mat.set_shader_parameter("dye",Color(["da2423","276dce","ffffff","df2721"][i]))
				mat.set_shader_parameter("along",half)
				mat.set_shader_parameter("edge",float(s))
				rope.material_override=mat
				rope.cast_shadow=0
				add_child(rope)
				r.mats.append(mat)
			ropes.append(r)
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
	quality(false)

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
		mm.custom_aabb=AABB(Vector3(-9,-1,-10),Vector3(18,5,9))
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
	if phase not in ["count","fight","down","foul"] or dt>.18: return
	budget_elapsed+=dt
	budget_frames+=1
	if budget_elapsed<.85: return
	var fps=budget_frames/budget_elapsed
	budget_elapsed=0.0
	budget_frames=0
	slow_windows=slow_windows+1 if fps<53 else 0
	stable_windows=stable_windows+1 if fps>=59 else 0
	var before=budget_level
	if slow_windows>=2 and budget_level<2:
		budget_level+=1
	elif stable_windows>=15 and budget_level>0 and phase=="count":
		budget_level-=1
	if before!=budget_level:
		slow_windows=0
		stable_windows=0
		quality(low)

func quality(enabled):
	low=enabled
	# The atlas is global in Godot; resize it with the graphics preset and keep mobile economy low.
	RenderingServer.directional_shadow_atlas_set_size(1024 if low or budget_level else 2048,true)
	# Both modes retain a short, soft body shadow; avoid broad, expensive shadow frusta.
	key.shadow_enabled=true
	key.shadow_blur=1.4 if low or phone else 1.85
	key.shadow_opacity=1.0 if low else .91
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED if low or phone or budget_level>=2 else Viewport.MSAA_2X
	key.light_color=Color("ffe7ce") if not low else Color("fff1db")
	key.light_energy=.82 if not low else .53
	rim.light_color=Color("c7d9ff") if not low else Color("d4e4ff")
	rim.light_energy=.38 if not low else .27
	world_env.ambient_light_color=Color("aab8d2") if not low else Color("c4b8a5")
	world_env.ambient_light_energy=.29 if not low else .22
	for d in dolls: d.shadow_casters(not low and budget_level<2)
	for i in crowd.size(): crowd[i].node.visible=(not low and budget_level<2) or i%2==0
	resize()

func resize():
	var size=DisplayServer.window_get_size()
	var bg=camera.get_node("Backdrop")
	var height=90*tan(deg_to_rad(camera.fov)*.5)
	var ratio=bg.material_override.albedo_texture.get_size().aspect()
	var w=maxf(height*ratio,height*get_viewport().get_visible_rect().size.aspect())
	bg.mesh.size=Vector2(w,w/ratio)
	var pixels=maxf(1,size.x*size.y)
	# A slight bilinear upscale softens the 3D image without filtering the HUD.
	# Artem wants the picture a little soft: never above 85 %, and 15 % under the pixel budget.
	var scale_limit=(.9 if low else .85)*[1.0,.90,.80][budget_level]
	get_viewport().scaling_3d_scale=clampf(.85*sqrt((570000.0 if low else 1320000.0)*[1.0,.78,.62][budget_level]/pixels),.42,scale_limit)

func fx(kind,b,strong):
	if kind!="hit": return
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
	if referee_enabled:
		referee_motion.update(game,sound)
	var a=game.pair[0]
	var b=game.pair[1]
	var now=game.now
	var down=a if a.down else b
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
	if warm_left>0: warm_up()
	var update_fans=now-last_fans>=(.065 if low or budget_level else .029)
	for i in crowd.size():
		if not update_fans: break
		var c=crowd[i]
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
			var mat=r.mats[index]
			var load_ratio=B.ROPE_LOAD[index]
			mat.set_shader_parameter("pressure",r.bend*lerpf(1,load_ratio,B.sat(r.sag*6)))
			mat.set_shader_parameter("sag",r.sag*load_ratio)
			mat.set_shader_parameter("center",r.at)
