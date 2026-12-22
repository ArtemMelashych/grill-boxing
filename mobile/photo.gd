extends Node

# The fighter card's camera. A portrait shot (4:5, good for Instagram and TikTok) taken through a
# second camera that copies the showroom one, so the picture is exactly the frame drawn on screen,
# with the fighter's name and the game's title along the bottom. Then saved to the gallery or
# handed to TikTok / Instagram (Android: native share; web: the browser's share sheet).
const SIZE=Vector2i(1080,1350)
const I18n=preload("res://i18n.gd")
const MILK=Color("fff6df")
const GOLD=Color("ffcc49")
const APPS={tiktok="com.zhiliaoapp.musically,com.ss.android.ugc.trill",instagram="com.instagram.android"}

var app
var view:SubViewport
var lens:Camera3D
var label:Control
var image:Image
var texture:ImageTexture
var busy=false
var who=""      # fighter's name, big
var line=""     # under it: his role, or what he wears

func prepare_camera():
	view=SubViewport.new()
	view.size=SIZE
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	view.msaa_3d=Viewport.MSAA_4X
	add_child(view)
	lens=Camera3D.new()
	view.add_child(lens)
	label=Control.new()
	label.size=Vector2(SIZE)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.draw.connect(draw_label)
	view.add_child(label)

# The portrait frame on a landscape screen of this size: the middle strip, full height.
static func frame(screen:Vector2) -> Rect2:
	var w=screen.y*SIZE.x/SIZE.y
	return Rect2((screen.x-w)*.5,0,w,screen.y)

# Renders one frame through a copy of source (same height of view, so the middle of the screen).
func shoot(source:Camera3D):
	busy=true
	prepare_camera()
	view.world_3d=source.get_world_3d()
	lens.keep_aspect=source.keep_aspect
	lens.fov=source.fov
	lens.near=source.near
	lens.far=source.far
	lens.environment=source.environment
	lens.attributes=source.attributes
	lens.cull_mask=source.cull_mask
	lens.transform=source.global_transform
	lens.current=true
	label.queue_redraw()
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	image=view.get_texture().get_image()
	# Don't retain a 1080 x 1350 multisampled target throughout the next fight.
	view.queue_free()
	view=null
	lens=null
	label=null
	image.convert(Image.FORMAT_RGB8)
	texture=ImageTexture.create_from_image(image)
	busy=false

func draw_label():
	var w=float(SIZE.x)
	var h=float(SIZE.y)
	var bold=app.hud.bold
	var band=330.0
	var shade=Color(.03,.04,.12,.88)
	label.draw_polygon(PackedVector2Array([Vector2(0,h-band),Vector2(w,h-band),Vector2(w,h),Vector2(0,h)]),
		PackedColorArray([Color(shade,0),Color(shade,0),shade,shade]))
	centred(bold,I18n.t(who).to_upper(),h-150,78,MILK,10)
	if line!="": centred(app.hud.font,I18n.t(line),h-88,30,Color("cdd6ef"),0)
	centred(bold,I18n.t("ГРИЛЬ-БОКС"),h-36,34,GOLD,5)
	# A thin gold frame, like a trading card.
	label.draw_rect(Rect2(22,22,w-44,h-44),Color(GOLD,.85),false,4.0)

func centred(face,s,y,sz,col,outline):
	var p=Vector2((SIZE.x-face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x)*.5,y)
	if outline: label.draw_string_outline(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,outline,Color("14172c"))
	label.draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func file_name() -> String:
	return "grill-boxing-%s.png"%Time.get_datetime_string_from_system().replace(":","-").replace("T","_")

# The PNG in the app's own folder (Android copies it on from there).
func write() -> String:
	DirAccess.make_dir_recursive_absolute("user://photos")
	for old in DirAccess.get_files_at("user://photos"): DirAccess.remove_absolute("user://photos/"+old)
	var path="user://photos/"+file_name()
	image.save_png(path)
	return ProjectSettings.globalize_path(path)

static func activity():
	if OS.get_name()!="Android" or not Engine.has_singleton("AndroidRuntime"): return null
	var act=Engine.get_singleton("AndroidRuntime").getActivity()
	return act if act and act.has_method("savePhoto") else null

# What happened, for the line under the photo.
func save() -> String:
	if not image: return ""
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(),file_name(),"image/png")
		return "Снимок скачан"
	var act=activity()
	if act:
		match str(act.savePhoto(write())):
			"ok": return "Сохранено в галерею"
			"permission": return "Разреши доступ к фото и нажми ещё раз"
			_: return "Не получилось сохранить"
	if OS.get_name()=="Android": return "Обнови игру, чтобы сохранять снимки"
	var dir=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join("Grill Boxing")
	DirAccess.make_dir_recursive_absolute(dir)
	var path=dir.path_join(file_name())
	if image.save_png(path)!=OK: return "Не получилось сохранить"
	OS.shell_show_in_file_manager(path)
	return "Сохранено в «Изображения/Grill Boxing»"

func share(target:String) -> String:
	if not image: return ""
	var where="TikTok" if target=="tiktok" else "Instagram"
	if OS.has_feature("web"):
		var data=Marshalls.raw_to_base64(image.save_png_to_buffer())
		var js="(function(){try{var b=atob('%s'),a=new Uint8Array(b.length);for(var i=0;i<b.length;i++)a[i]=b.charCodeAt(i);var f=new File([a],'%s',{type:'image/png'});if(!(navigator.canShare&&navigator.canShare({files:[f]})))return 'nofiles';navigator.share({files:[f]}).catch(function(){});return 'ok'}catch(e){return 'fail'}})()"%[data,file_name()]
		if str(JavaScriptBridge.eval(js))=="ok": return "Выбери %s в списке"%where
		save()
		return "Снимок скачан: выложи его в %s"%where
	var act=activity()
	if act:
		match str(act.sharePhoto(write(),APPS[target])):
			"ok": return ""
			"chooser": return "%s не найден: выбери, куда отправить"%where
			_: return "Не получилось поделиться"
	if OS.get_name()=="Android": return "Обнови игру, чтобы делиться снимками"
	return save()+": выложи его в %s с телефона"%where
