extends SceneTree

# Local director. Supply repeatable contacts to the normal damage resolver.
var app
var game
var scene_id=0
var frame=0
var capture=false
var bounce_review=false
var down_review=false
var base_fov=42.0
var rope_review=false
var sheet=Image.create(1280,720,false,Image.FORMAT_RGB8)
var slot=0

func _initialize():
	root.window_input.connect(_input)
	call_deferred("setup")

func setup():
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process_input(false)
	game=app.game
	rope_review="rise" in OS.get_cmdline_user_args()
	capture="capture" in OS.get_cmdline_user_args()
	if "slow" in OS.get_cmdline_user_args(): Engine.time_scale=.5
	down_review="downs" in OS.get_cmdline_user_args()
	bounce_review=down_review or "bounce" in OS.get_cmdline_user_args()
	if bounce_review:
		base_fov=app.arena.camera.fov
		app.hud.hide()
		for node in app.arena.get_children():
			if node is MeshInstance3D and node.mesh is CylinderMesh and is_equal_approx(node.position.z,2.57):
				node.hide()
		process_frame.connect(frame_landing)
		start(1 if "feet" in OS.get_cmdline_user_args() else 3 if down_review else 6 if "motion" in OS.get_cmdline_user_args() else 2)
		return
	start(4 if "hook" in OS.get_cmdline_user_args() else 5 if "bell" in OS.get_cmdline_user_args() else (3 if rope_review else (0 if capture else 4)))

func frame_landing():
	# Preview only. Crop the camera view toward the canvas at impact.
	var victim=game.pair[1]
	var zoom=smoothstep(.03,.94,victim.fall_pose)
	if down_review and scene_id in [3,7]:
		zoom=.85*smoothstep(.35,1.45,game.count_t) if game.phase=="down" else 0.0
		if game.rising: zoom*=1-smoothstep(0,.64,game.count_t-3.9)
	app.arena.camera.frustum_offset=Vector2.ZERO
	app.arena.camera.h_offset=zoom*1.1
	app.arena.camera.v_offset=-zoom*(.23 if scene_id in [3,7] else .75)
	app.arena.camera.fov=lerpf(base_fov,base_fov*.74,zoom)

func start(index):
	scene_id=index
	frame=0
	slot=0
	game.phase="fight"
	game.reset()
	game.changed.emit()
	for a in game.pair:
		var x=(4.04 if index==3 else .78)-1.56*(1-a.id)
		var offset=Vector2(x,0)-a.pos
		a.pos+=offset
		for i in 2: a.feet[i]+=Vector3(offset.x,0,0)
		a.pose(game.now,1.97)
	if index==4: game.pair[0].energy=51.0
	if index==5:
		game.remaining=.45
		for a in game.pair:
			a.dir=Vector2(2*a.id-1,0)
			a.pos=Vector2(4.02-a.id*1.52,1.88)
			for j in 2: a.feet[j]=a.xyz(a.pos+(a.dir*.292+a.dir.orthogonal()*.2)*(2*j-1),0)
			a.pose(game.now,1.97)
	game.pair[1].hp=11 if index in [0,1,3] else (70 if index==2 else 2)
	if down_review:
		DisplayServer.window_set_title("Grill Boxing | 4 Ropes    8 Knee    2 Back    S Slow    Space Pause")
		return
	if bounce_review:
		if index==6: game.pair[1].hp=100
		DisplayServer.window_set_title("Grill Boxing | Feet follow pelvis, KO and knockdown | 7 Fight   2 Knockdown   3 KO   S Slow   Space Pause")
		return
	DisplayServer.window_set_title("Grill Boxing ? Rope recovery   |   %d/6   %s   |   1-6   S slow   Space pause"%[index+1,["Recovery","Mid-step","Direct KO","Ropes","Charged right","Round bell"][index]])

func strike(hand):
	var a=game.pair[0]
	var b=game.pair[1]
	a.attack=hand
	a.t=a.LAND[hand]
	a.contact=a.t
	a.arc=a.pos.distance_to(b.pos)-.26
	a.fatigue=100 if scene_id==2 else (57 if scene_id==7 else 94)
	a.pose(game.now,b.head.y)
	if scene_id==2:
		for i in 100:
			seed(i)
			if randf_range(.92,1.08)>.99 and randf()<.24:
				seed(i)
				break
	a.resolve(b,{hand=hand,zone="head",zone_scale=1.0,block=false,counter=false,flank=false,point=b.head},game.now,game.notify)

func _physics_process(_dt):
	if not app or paused: return false
	if game.phase=="pause": game.begin()
	if scene_id==6:
		var step=Vector2.RIGHT if frame>=118 and frame<146 or frame>=225 and frame<256 else Vector2.ZERO
		var hand=0 if frame==25 else (1 if frame==130 else (2 if frame==246 else -1))
		var counter=0 if frame==71 else -1
		game.tick([{move=step,hand=hand,block=frame>=64 and frame<106},
			{move=Vector2.LEFT if frame>=65 and frame<79 else Vector2.ZERO,hand=counter,block=false}])
		frame+=1
		if frame>=358: start(2)
		return false
	if scene_id==5:
		var rest={move=Vector2.ZERO,hand=-1,block=false}
		game.tick([rest,rest])
		frame+=1
		if capture and slot<16 and frame>=[45,82,160,235,304,330,342,370,405,440,478,520,560,610,690,780][slot]:
			snap(slot/4,slot%4)
			slot+=1
		if frame>=810:
			if capture:
				sheet.save_png(ProjectSettings.globalize_path("res://../../cache/bell.png"))
				return true
			start(4)
		return false
	if scene_id==4:
		var idle={move=Vector2.ZERO,hand=-1,block=false}
		var right={move=Vector2.ZERO,hand=1 if frame==390 else -1,block=false,hold_right=frame<390,release_right=frame==390}
		game.tick([right,idle])
		frame+=1
		if capture and slot<16 and frame>=[5,45,95,380,391,393,395,397,399,401,403,405,410,420,435,455][slot]:
			snap(slot/4,slot%4)
			slot+=1
		if capture and frame==470:
			sheet.save_png(ProjectSettings.globalize_path("res://../../cache/hook.png"))
			print("Hook result ",game.phase," ",game.pair[1].hp)
			return true
		if frame==520: print("Charged hook: ",game.phase," hp=",game.pair[1].hp)
		if frame>=610: start(5)
		return false
	if frame==35 or (frame==63 and scene_id in [1,3]):
		var a=game.pair[0]
		a.attack=(2 if scene_id in [2,7] else 0) if frame==35 else 1
		a.t=0
		a.fatigue=94
		a.arc=1.28
		a.contact=-1
	if frame>=35 and frame<60 or (frame>=63 and frame<86 and scene_id in [1,3]):
		var a=game.pair[0]
		a.t=a.START[a.attack]*.88*(frame-(35 if frame<60 else 63))/24.0
	if frame==60: strike(2 if scene_id in [2,7] else 0)
	if frame==86 and scene_id in [1,3]: strike(1)
	var cmd={move=Vector2.ZERO,hand=-1,block=false}
	if scene_id in [3,7] and game.phase=="down": game.rise_at=4
	game.tick([cmd,cmd])
	frame+=1
	if down_review and scene_id in [3,7,1]:
		var victim=game.pair[1]
		if capture:
			var row=[3,7,1].find(scene_id)
			var times=[[96,130,165,223],[70,88,103,145],[98,120,143,161]][row]
			if slot<4 and frame>=times[slot]:
				snap(row,slot)
				slot+=1
			if scene_id==1 and victim.landed and slot>=4 and slot<8 and victim.down-victim.land_time>=[0,.14,.27,.54][slot-4]:
				snap(3,slot-4)
				slot+=1
		if frame>=(275 if capture else (365 if scene_id==1 else 778)):
			if capture and scene_id==1:
				sheet.save_png(ProjectSettings.globalize_path("res://../../cache/downs.png"))
				return true
			start(7 if scene_id==3 else (1 if scene_id==7 else 3))
		return false
	if bounce_review and scene_id in [1,2]:
		var victim=game.pair[1]
		if capture and "legs" in OS.get_cmdline_user_args() and slot<8 and victim.fall_pose>=[.01,.12,.23,.35,.48,.62,.79,.99][slot]:
			snap((2-scene_id)*2+slot/4,slot%4)
			slot+=1
		if capture and "sync" in OS.get_cmdline_user_args() and slot<4 and victim.fall_pose>=[.54,.76,.93,1.0][slot]:
			snap((2-scene_id)*2+slot/4,slot%4)
			slot+=1
		if victim.landed:
			var elapsed=victim.down-victim.land_time
			if capture and not ("legs" in OS.get_cmdline_user_args()) and slot<8 and elapsed>=[0,.08,.15,.23,.38,.53,.76,1.2][slot]:
				snap((2-scene_id)*2+slot/4,slot%4)
				slot+=1
			if elapsed>1.60:
				if capture and scene_id==1:
					sheet.save_png(ProjectSettings.globalize_path("res://../../cache/legs.png" if "legs" in OS.get_cmdline_user_args() else "res://../../cache/ko-rebound.png"))
					return true
				if scene_id==1: Engine.time_scale=.5 if Engine.time_scale==1 else 1.0
				start(6 if scene_id==1 and "motion" in OS.get_cmdline_user_args() else 3-scene_id)
		return false
	if rope_review:
		if slot<16 and frame>=[87,125,155,200,575,591,607,622,638,654,670,685,702,718,740,770][slot]:
			snap(slot/4,slot%4)
			slot+=1
		if frame==790:
			print(game.phase," rope=",game.pair[1].rope_down)
			sheet.save_png(ProjectSettings.globalize_path("res://../../cache/rise.png"))
			return true
		return false
	if capture and slot<4 and frame>=[[85,112,150,192],[86,132,161,205],[63,105,126,164],[85,132,161,205]][scene_id][slot]:
		snap(scene_id,slot)
		slot+=1
	if frame==220:
		var b=game.pair[1]
		print(scene_id," ",game.phase," hp=",b.hp," rock=",b.rock_left," landed=",b.landed," dir=",b.fall_dir)
	if frame>=(240 if capture else (960 if scene_id in [1,3] else 345)):
		if capture and scene_id==3:
			sheet.save_png(ProjectSettings.globalize_path("res://../../cache/falls_slow.png" if Engine.time_scale<1 else "res://../../cache/falls.png"))
			return true
		if scene_id==3: Engine.time_scale=.5 if Engine.time_scale==1 else 1.0
		start((scene_id+1)%4)
	return false

func snap(row,col):
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	img.resize(320,180)
	img.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(img,Rect2i(0,0,320,180),Vector2i(col*320,row*180))

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if down_review and event.keycode==KEY_8: start(7)
		if bounce_review and event.keycode==KEY_7: start(6)
		if event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6]: start(event.keycode-KEY_1)
		if event.keycode==KEY_S: Engine.time_scale=.5 if Engine.time_scale==1 else 1.0
		if event.keycode==KEY_SPACE: paused=not paused
