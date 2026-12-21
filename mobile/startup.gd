extends Control

# Native counterpart of the browser's faceoff.jpg cover.
const GAME="res://main.tscn"
var poster:Texture2D
var target=0.0
var shown=0.0
var clock=0.0
var failed=false
var title=FontVariation.new()

func _ready():
	if OS.get_name() not in ["Android","iOS"] and "--preview-splash" not in OS.get_cmdline_user_args():
		set_process(false)
		get_tree().change_scene_to_file.call_deferred(GAME)
		return
	title.base_font=ThemeDB.fallback_font
	title.variation_embolden=1.2
	poster=load("res://faceoff.jpg")
	target=.04
	await RenderingServer.frame_post_draw
	if ResourceLoader.load_threaded_request(GAME,"PackedScene")!=OK:
		failed=true
		return
	var progress=[]
	while true:
		var state=ResourceLoader.load_threaded_get_status(GAME,progress)
		if state==ResourceLoader.THREAD_LOAD_LOADED: break
		if state!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			failed=true
			return
		if progress: target=maxf(target,.04+.54*progress[0])
		await get_tree().process_frame
	target=.58
	await RenderingServer.frame_post_draw
	var scene=ResourceLoader.load_threaded_get(GAME)
	var app=scene.instantiate()
	get_tree().root.add_child(app)
	app.ready_to_play=false
	var clips=maxi(1,app.sound.pending.size())
	target=.72
	# Keep the real arena rendering behind the poster until shaders, HUD and
	# commentary have warmed up. Do not let a tap leak into the mode menu.
	while app.arena.warm_left>0 or app.hud.warm>0 or app.sound.pending:
		await RenderingServer.frame_post_draw
		var visual=1.0-maxf(app.arena.warm_left/4.0,app.hud.warm/2.0)
		target=.72+.14*visual+.13*(1.0-float(app.sound.pending.size())/clips)
	target=1.0
	while shown<1.0: await get_tree().process_frame
	await get_tree().create_timer(.16).timeout
	var fade=create_tween()
	fade.tween_property(self,"modulate:a",0.0,.42).set_trans(Tween.TRANS_SINE)
	await fade.finished
	get_tree().current_scene=app
	app.ready_to_play=true
	get_parent().queue_free()

func _process(dt):
	clock+=dt
	shown=move_toward(shown,target,minf(dt,.05)*.75)
	queue_redraw()

func strip(x,y,w,h,first,last):
	var skew=h*.23
	var pts=PackedVector2Array([Vector2(x+skew,y),Vector2(x+w+skew,y),Vector2(x+w,y+h),Vector2(x,y+h)])
	draw_polygon(pts,PackedColorArray([first,last,last,first]))

func _draw():
	if not poster: return
	var scale_factor=maxf(size.x/poster.get_width(),size.y/poster.get_height())
	var extent=poster.get_size()*scale_factor
	draw_texture_rect(poster,Rect2((size-extent)*Vector2(.5,.4),extent),false)
	var shade=Color("080913b0")
	draw_polygon(PackedVector2Array([Vector2(0,size.y*.69),Vector2(size.x,size.y*.69),size,Vector2(0,size.y)]),
		PackedColorArray([Color(shade,0),Color(shade,0),shade,shade]))
	for i in 26:
		var t=fmod(clock/(3.2+i%4*.45)+i*.618,1.0)
		var p=size*Vector2(fmod(i*.38197+t*.04,1.0),1.04-.47*t)
		var c=Color("ffda77") if i%2 else Color("b4edff")
		c.a=sin(PI*t)*.85
		draw_circle(p,5,Color(c,c.a*.18))
		draw_circle(p,2,c)
	var w=minf(size.x*.44,size.y*.76)
	var x=(size.x-w)*.5
	var y=size.y*.88
	var h=size.y*.016
	var label="ГОТОВИМ РИНГ" if shown>=1.0 else "ЗАГРУЗКА"
	if failed: label="ОШИБКА ЗАГРУЗКИ"
	label=preload("res://i18n.gd").t(label)
	var base=Vector2(x,y-size.y*.018)
	var percent="%d%%"%floori(shown*100)
	var sz=roundi(size.y*.03)
	draw_string_outline(title,base,label,HORIZONTAL_ALIGNMENT_LEFT,w,sz,5,Color("080913cc"))
	draw_string(title,base,label,HORIZONTAL_ALIGNMENT_LEFT,w,sz,Color("fff1cd"))
	draw_string_outline(title,base,percent,HORIZONTAL_ALIGNMENT_RIGHT,w,roundi(sz*1.28),5,Color("080913cc"))
	draw_string(title,base,percent,HORIZONTAL_ALIGNMENT_RIGHT,w,roundi(sz*1.28),Color("ffda69"))
	strip(x-6,y-6,w+12,h+12,Color("ffdb8599"),Color("ffdb8599"))
	strip(x-4,y-4,w+8,h+8,Color("080912"),Color("080912"))
	strip(x,y,w,h,Color("343142"),Color("343142"))
	var width=w*shown
	if width<1: return
	strip(x,y,width,h,Color("ff4514"),Color("ffce46"))
	for j in range(18,int(width),20):
		strip(x+j,y,2,h,Color("5a10073d"),Color("5a10073d"))
	var shine=fmod(clock/1.65,1.0)*1.6-.3
	for j in 24:
		var offset=width*(shine+j*.01)
		if offset<0 or offset>=width: continue
		var tint=Color(1,1,1,.42*sin(PI*j/24))
		strip(x+offset,y,width*.011,h,tint,tint)
