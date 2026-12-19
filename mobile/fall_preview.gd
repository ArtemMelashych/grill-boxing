extends SceneTree

# Local director. Supply repeatable contacts to the normal damage resolver.
var app
var game
var scene_id=0
var frame=0
var capture=false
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
	start(3 if rope_review else (0 if capture else 4))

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
	game.pair[1].hp=11 if index in [0,1,3] else (70 if index==2 else 2)
	DisplayServer.window_set_title("Grill Boxing ? Rope recovery   |   %d/5   %s   |   1-5   S slow   Space pause"%[index+1,["Recovery","Mid-step","Direct KO","Ropes","Charged right"][index]])

func strike(hand):
	var a=game.pair[0]
	var b=game.pair[1]
	a.attack=hand
	a.t=a.LAND[hand]
	a.contact=a.t
	a.arc=a.pos.distance_to(b.pos)-.26
	a.fatigue=100 if scene_id==2 else 94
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
	if scene_id==4:
		var idle={move=Vector2.ZERO,hand=-1,block=false}
		var right={move=Vector2.ZERO,hand=1 if frame==390 else -1,block=false,hold_right=frame<390,release_right=frame==390}
		game.tick([right,idle])
		frame+=1
		if frame==520: print("Charged hook: ",game.phase," hp=",game.pair[1].hp)
		if frame>=610: start(0)
		return false
	if frame==35 or (frame==63 and scene_id in [1,3]):
		var a=game.pair[0]
		a.attack=(2 if scene_id==2 else 0) if frame==35 else 1
		a.t=0
		a.fatigue=94
		a.arc=1.28
		a.contact=-1
	if frame>=35 and frame<60 or (frame>=63 and frame<86 and scene_id in [1,3]):
		var a=game.pair[0]
		a.t=a.START[a.attack]*.88*(frame-(35 if frame<60 else 63))/24.0
	if frame==60: strike(2 if scene_id==2 else 0)
	if frame==86 and scene_id in [1,3]: strike(1)
	var cmd={move=Vector2.ZERO,hand=-1,block=false}
	if scene_id==3 and game.phase=="down": game.rise_at=4
	game.tick([cmd,cmd])
	frame+=1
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
		if event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5]: start(event.keycode-KEY_1)
		if event.keycode==KEY_S: Engine.time_scale=.5 if Engine.time_scale==1 else 1.0
		if event.keycode==KEY_SPACE: paused=not paused
