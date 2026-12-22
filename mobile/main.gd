extends Node

const Bout=preload("res://bout.gd")
const Arena=preload("res://arena.gd")
const Sound=preload("res://audio.gd")
const Hud=preload("res://hud.gd")
const Controls=preload("res://controls.gd")
const Bot=preload("res://bot.gd")
const NetPlay=preload("res://netplay.gd")
const I18n=preload("res://i18n.gd")
const Career=preload("res://career.gd")
const Gear=preload("res://gear.gd")
const Boxer=preload("res://boxer.gd")
var career=Career.new()
var frame_index=0
var hat_index=0         # which headwear the shop row shows (Gear.HATS)
var trying=[]   # shop items tried on (not bought): shown on your fighter only while in the shop
# Screens that show your fighter alone, turning on the spot: the shop, his card and its camera.
const SHOWROOM=["shop","card","photo"]
var photo=preload("res://photo.gd").new()
var pose_index=0        # photo pose (Boxer.POSES)
var photo_state=""      # "aim", "flash" (taking it) or "review" (the shot, with share buttons)
var photo_note=""       # what saving or sharing did
var game=Bout.new()
var arena=Arena.new()
var sound=Sound.new()
var hud=Hud.new()
var pad=Controls.new()
var bot=Bot.new()
var network=NetPlay.new()
var player_index=0
var room_input:LineEdit
var online_status_text := ""
var flow_screen := "mode"
@export var extra_fighters: Array[BoxerProfile] = []
var level=1
var ready_to_play=false
var net_stats=false
var packet_at=0
var max_gap=0
var stats_at=0
var frame_peak=0
var frame_at=0
var stats_text=""
var settings=ConfigFile.new()
var vision=ColorRect.new()
var smooth=ColorRect.new()   # FXAA over the 3D picture (smooth.gdshader)
var ring_view:SubViewport
var ring_image:TextureRect
var vision_strength=0.0

func _ready():
	Input.use_accumulated_input=false
	if OS.has_feature("web"):
		net_stats=bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('netstats')"))
	for data in extra_fighters:
		if data and data.model: game.roster.append(data)
	game.choose(1,1)
	game.referee_enabled=arena.referee_enabled
	sound.game=game
	if arena.phone:
		# Resolve directly into the game window. Reading hint_screen_texture here
		# would copy an already upscaled screen, including millions of extra pixels.
		ring_view=SubViewport.new()
		ring_view.own_world_3d=true
		ring_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		ring_view.gui_disable_input=true
		add_child(ring_view)
		ring_view.add_child(arena)
		ring_image=TextureRect.new()
		ring_image.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ring_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		ring_image.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		ring_image.texture=ring_view.get_texture()
		ring_image.material=ShaderMaterial.new()
		ring_image.material.shader=preload("res://resolve.gdshader")
		ring_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(ring_image)
	else:
		add_child(arena)
	add_child(sound)
	add_child(network)
	network.status_changed.connect(online_status_changed)
	network.start_received.connect(online_start_received)
	network.loaded.connect(func(): remote_loaded=true)
	network.launch.connect(launch_online)
	network.batch.connect(online_batch)
	network.peer_left.connect(online_peer_left)
	network.selection_received.connect(online_selection_received)
	network.pause_changed.connect(online_pause_changed)
	smooth.mouse_filter=Control.MOUSE_FILTER_IGNORE
	smooth.material=ShaderMaterial.new()
	smooth.material.shader=preload("res://smooth.gdshader")
	smooth.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	smooth.visible=not arena.phone
	add_child(smooth)
	vision.mouse_filter=Control.MOUSE_FILTER_IGNORE
	vision.material=ShaderMaterial.new()
	vision.material.shader=preload("res://vision.gdshader")
	vision.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vision.hide()
	add_child(vision)
	add_child(hud)
	hud.setup(self)
	photo.app=self
	add_child(photo)
	room_input=LineEdit.new()
	room_input.placeholder_text=I18n.t("Код комнаты (3–16 символов)")
	room_input.max_length=16
	room_input.virtual_keyboard_enabled=true
	room_input.virtual_keyboard_show_on_focus=true
	room_input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_DEFAULT
	room_input.focus_mode=Control.FOCUS_ALL
	room_input.alignment=HORIZONTAL_ALIGNMENT_CENTER
	room_input.add_theme_font_size_override("font_size",22)
	var room_style=StyleBoxFlat.new()
	room_style.bg_color=Color("fff6df")
	room_style.border_color=Color("ffcc49")
	room_style.set_border_width_all(2)
	room_style.set_corner_radius_all(15)
	room_style.content_margin_left=14
	room_style.content_margin_right=14
	room_input.add_theme_stylebox_override("normal",room_style)
	room_input.add_theme_color_override("font_color",Color("101428"))
	room_input.add_theme_color_override("font_placeholder_color",Color("65708a"))
	room_input.add_theme_color_override("caret_color",Color("1478ed"))
	room_input.visible=false
	add_child(room_input)
	setup_online_ui()
	bind_bout()
	settings.load("user://boxing.cfg")
	level=clampi(settings.get_value("game","level",1),0,2)
	career.load(settings)
	# Sound, commentary and referee stay as the player left them.
	# The commentary is recorded in Russian, so in English it starts off and stays one tap away.
	sound.commentary=bool(settings.get_value("game","commentary",not I18n.english()))
	arena.referee_enabled=bool(settings.get_value("game","referee",true))
	game.referee_enabled=arena.referee_enabled
	arena.referee.visible=arena.referee_enabled
	if not bool(settings.get_value("game","sound",true)): sound.mute()
	# Start the updated build in the preferred HD look once; retain the player's choice afterward.
	var graphics_version=int(settings.get_value("game","graphics_version",0))
	var low=bool(settings.get_value("game","low",false)) if graphics_version>=2 else false
	settings.set_value("game","graphics_version",2)
	settings.set_value("game","low",low)
	settings.save("user://boxing.cfg")
	arena.quality(low)
	get_viewport().size_changed.connect(resized)
	ready_to_play=true
	publish_phase()
	resized()
	pace()
	if "--preview-bout" in OS.get_cmdline_user_args():
		game.begin()

# Menus and pause need no 60 fps: halving the frame rate there saves the most battery.
func bind_bout():
	game.changed.connect(phase_changed)
	game.event.connect(sound.event)
	game.event.connect(arena.referee_motion.on_event.bind(sound))
	arena.game=game
	game.event.connect(arena.fx)

func pace():
	var idle=game.phase in ["intro","pause"] or (game.phase=="end" and game.end_t>7.0)
	Engine.max_fps=30 if idle else 60
	# Don't wait for two independent 60 Hz clocks. Keep the software cap on
	# high-refresh displays, or if the platform cannot report the refresh rate.
	if not idle and arena.phone and DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_ENABLED:
		if absf(DisplayServer.screen_get_refresh_rate()-60.)<.6: Engine.max_fps=0

func resized():
	pad.clear()
	hud.layout()
	arena.resize()
	if hud.size.y>hud.size.x: suspend()
	layout_online_ui()

# The installed web client may refresh in the lobby, never during a bout or pause.
func publish_phase():
	if OS.has_feature("web"):
		var document=JavaScriptBridge.get_interface("document")
		if document: document.documentElement.setAttribute("data-bout","loading" if flow_screen=="loading" else game.phase)

func phase_changed():
	if game.phase not in ["fight","foul","sick","whirl"]:
		vision.hide()
		vision_strength=0.0
	publish_phase()
	pace()
	pad.clear()
	if game.phase=="count":
		if flow_screen=="mode": flow_screen="fighters"
		var rung=Career.LADDER[career.current] if career.current>=0 else null
		bot.style=rung.style if rung else ""
		bot.reset(rung.level if rung else level,randi())
		if game.round_no==1: career.scored=false
	if game.phase=="end" and not career.scored:
		career.finish(game,player_index)
		career.save(settings)
	sound.pause_audio(game.phase=="pause")
	hud.queue_redraw()

func suspend():
	if not ready_to_play: return
	pad.clear()
	if network.in_bout: return
	if game.phase in ["fight","count","break","ko","down","foul","sick","whirl"]: game.pause()

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		suspend()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ready_to_play: action("pause")

# The OS owns the one-shot alarm. The menu reads permission state only
# while visible, including after coming back from the phone's settings.
var update_activity
var updates_menu=false

func sync_update_menu():
	if OS.get_name()!="Android" or not Engine.has_singleton("AndroidRuntime"): return
	var open=flow_screen=="mode" and ready_to_play
	if open==updates_menu: return
	if not update_activity: update_activity=Engine.get_singleton("AndroidRuntime").getActivity()
	if update_activity:
		updates_menu=open
		update_activity.updatesMenu(open,NetPlay.PROTOCOL)

var reminder_state=""
var reminder_poll=0.0

func update_reminder():
	if OS.get_name()=="Android" and Engine.has_singleton("AndroidRuntime"):
		var activity=Engine.get_singleton("AndroidRuntime").getActivity()
		if activity: reminder_state=str(activity.beltStatus())
	elif OS.get_name()=="iOS":
		reminder_state=OS.get_environment("GRILL_BELT_STATE")

func toggle_reminder():
	if OS.get_name()=="Android" and Engine.has_singleton("AndroidRuntime"):
		Engine.get_singleton("AndroidRuntime").getActivity().toggleBelt()
	elif OS.get_name()=="iOS":
		OS.set_environment("GRILL_BELT_REQUEST","toggle")
	reminder_poll=0.0

func action(key):
	if flow_screen=="loading": return
	match key:
		"updates":
			if update_activity: update_activity.checkGameUpdates()
		"reminder": toggle_reminder()
		"career":
			flow_screen="career"
			game.custom=[null,null]
			career.current=-1
			game.names=["",""]
			game.phase="intro"
			game.select=0
			game.reset()
			sound.stop_bout()
			game.choose(0,career.fighter)
			phase_changed()
		"career_fighter_prev","career_fighter_next":
			for step in game.roster.size():
				career.fighter=posmod(career.fighter+(1 if key=="career_fighter_next" else -1),game.roster.size())
				if career.fighter_open(career.fighter): break
			game.choose(0,career.fighter)
			career.save(settings)
		"mode_single":
			career.current=-1
			game.names=["",""]
			for slot in 2:
				if not career.fighter_open(game.picks[slot]): game.choose(slot,0)
			flow_screen="fighters"
			game.phase="intro"
			game.select=0
			game.reset()
			phase_changed()
		"mode_online":
			game.custom=[null,null]
			game.names=["",""]
			career.current=-1
			if update_activity and not update_activity.onlineAllowed():
				update_activity.checkGameUpdates()
				return
			flow_screen="connect"
			online_status_text="Введите общий код комнаты и создайте её или подключитесь"
			layout_online_ui()
			game.phase="intro"
			game.select=0
			phase_changed()
		"next":
			# Only fighters opened in the career: yours online, both in a single bout.
			var slot=player_index if network.active else game.select
			if slot<2 and not career.fighter_open(game.picks[slot]): return
			if network.active and flow_screen=="fighters":
				game.select=2
				network.send_selection(player_index,game.picks[player_index])
			else:
				game.select=mini(2,game.select+1)
			sound.fx("beep",1.2)
		"back":
			if network.active:
				network.close_room()
				flow_screen="mode"
				game.online=false
				game.referee_enabled=arena.referee_enabled
			else:
				game.select=maxi(0,game.select-1)
			sound.fx("beep",.9)
		"prev_fighter": hud.swipe(-1)
		"next_fighter": hud.swipe(1)
		"skip_end":
			if game.phase=="end": game.end_t=maxf(game.end_t,game.CARD_AT+.9 if game.winner>=0 else 2.1)
		"start":
			if game.phase=="pause" and network.in_bout:
				network.send_resume()
				return
			if network.active:
				if network.host and game.select>=2 and network.peer_ready and network.ping_ms>=0:
					network.request_start()
				return
			if game.phase=="intro" and game.select<2: action("next")
			elif game.phase=="down": action("getup")
			else:
				# Against the bot your own fighter carries his training (online both fight as stock).
				if career.current<0: game.custom=[career.trained(game.roster[game.picks[0]],game.picks[0]),null]
				game.begin()
		"getup":
			if network.in_bout: mash_pressed=true
			else: game.mash(player_index)
		"pause":
			if network.in_bout:
				network.request_pause()
			elif not network.active:
				game.pause()
		"menu":
			career.current=-1
			game.custom=[null,null]
			game.names=["",""]
			network.close_room()
			flow_screen="mode"
			game.online=false
			game.referee_enabled=arena.referee_enabled
			player_index=0
			room_input.hide()
			game.phase="intro"
			game.select=0
			game.reset()
			sound.stop_bout()
			phase_changed()
		"sound": sound.mute()
		"comment": sound.toggle_commentary()
		"referee":
			arena.referee_enabled=not arena.referee_enabled
			game.referee_enabled=arena.referee_enabled
			arena.referee.visible=arena.referee_enabled
		"quality": arena.quality(not arena.low)
		"full":
			var mode=DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode==DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		"online_back":
			network.close_room()
			flow_screen="mode"
			game.online=false
			game.referee_enabled=arena.referee_enabled
			room_input.hide()
		"online_create":
			if network.connect_room(room_input.text,true):
				online_status_text=network.status
				room_input.hide()
		"online_join":
			if network.connect_room(room_input.text,false):
				online_status_text=network.status
				room_input.hide()
		"train":
			flow_screen="train"
			game.choose(0,career.fighter)
		"frame_prev","frame_next":
			frame_index=posmod(frame_index+(1 if key=="frame_next" else -1),Gear.STYLES.size())
			if not "glasses" in trying: trying.append("glasses")
			hud.shop_angle=0.
			hud.shop_idle=0.
			sound.fx("block",1.25)
		"hat_prev","hat_next":
			hat_index=posmod(hat_index+(1 if key=="hat_next" else -1),Gear.HATS.size())
			# Trying one on swaps to the one now shown.
			for h in Gear.HATS: trying.erase(h.id)
			trying.append(Gear.HATS[hat_index].id)
			hud.shop_angle=0.
			hud.shop_idle=0.
			sound.fx("block",1.25)
		"card":
			hud.shop_pitch=0.
			hud.shop_angle=0.
			hud.shop_idle=1.6
			hud.drag_from=-1.0
			flow_screen="card"
			game.choose(0,career.fighter)
		"photo":
			flow_screen="photo"
			photo_state="aim"
			photo_note=""
			hud.shop_idle=0.
			hud.shop_angle=0.
			hud.shop_pitch=0.
			hud.drag_from=-1.0
		"pose_prev","pose_next":
			pose_index=posmod(pose_index+(1 if key=="pose_next" else -1),Boxer.POSES.size())
			sound.fx("block",1.25)
		"shutter": take_photo()
		"photo_review":
			if photo.texture: photo_state="review"
		"photo_again":
			photo_state="aim"
			photo_note=""
		"photo_close":
			flow_screen="card"
			photo_state=""
			hud.shop_idle=0.
		"photo_save":
			photo_note=photo.save()
			sound.fx("power",1.3)
		"photo_tiktok","photo_instagram":
			photo_note=photo.share(key.substr(6))
		"shop":
			frame_index=career.glasses_style
			hud.shop_pitch=0.
			hat_index=1 if "cap" in career.worn else 0
			trying.clear()
			hud.shop_angle=0.
			hud.shop_idle=1.6
			hud.drag_from=-1.0
			flow_screen="shop"
			game.choose(0,career.fighter)
		_:
			if key.begins_with("try"):
				var id=Gear.product(int(key.substr(3)),frame_index,hat_index).id
				if id in trying: trying.erase(id)
				else:
					if id in ["hat","cap"]:
						trying.erase("hat")
						trying.erase("cap")
					trying.append(id)
				sound.fx("block",1.3)
				hud.queue_redraw()
				return
			if key.begins_with("shop") and key!="shop":
				var item=Gear.product(int(key.substr(4)),frame_index,hat_index)
				if career.shop(item):
					trying.erase(item.id)
					career.save(settings)
					hud.bought=int(key.substr(4))
					hud.bought_clock=Time.get_ticks_msec()
					sound.fx("power",1.3)
				else: sound.fx("beep",.7)
				hud.queue_redraw()
				return
			if key.begins_with("buy"):
				if career.train(career.fighter,int(key.substr(3))):
					career.save(settings)
					hud.bought=int(key.substr(3))
					hud.bought_clock=Time.get_ticks_msec()
					sound.fx("power",1.3)
				else: sound.fx("beep",.7)
				hud.queue_redraw()
				return
			if key.begins_with("rung"):
				var k=int(key.substr(4))
				if not career.unlocked(k): return
				var rung=Career.LADDER[k]
				career.current=k
				flow_screen="fighters"
				game.choose(0,career.fighter)
				game.choose(1,rung.model)
				game.names=["",rung.name]
				game.custom=[career.trained(game.roster[career.fighter],career.fighter,true),Career.opponent(game.roster[rung.model],k)]
				game.begin()
				sound.fx("block",1.22)
				return
			if key.begins_with("pick"):
				var ids=key.substr(4).split(":")
				# After a bout (rematch card) only opened fighters can be swapped in.
				if game.phase=="end" and not career.fighter_open(posmod(int(ids[1]),game.roster.size())): return
				game.choose(int(ids[0]),int(ids[1]))
			if key.begins_with("level"): level=int(key.right(1))
	if key.begins_with("pick"):
		sound.fx("block",1.22)
	if key in ["sound","comment","referee"]:
		settings.set_value("game","sound",sound.on)
		settings.set_value("game","commentary",sound.commentary)
		settings.set_value("game","referee",arena.referee_enabled)
		settings.save("user://boxing.cfg")
	if key=="quality" or key.begins_with("level"):
		sound.fx("beep",1.0+level*.24)
		settings.set_value("game","low",arena.low)
		settings.set_value("game","level",level)
		settings.save("user://boxing.cfg")
		pace()
	hud.queue_redraw()

func _input(e):
	if not ready_to_play or flow_screen=="loading": return
	if flow_screen in ["card","photo"] and e is InputEventKey and e.pressed and e.physical_keycode==KEY_ESCAPE:
		action("career" if flow_screen=="card" else ("photo_again" if photo_state=="review" else "photo_close"))
		return
	if flow_screen=="photo" and e is InputEventKey and e.pressed and photo_state=="aim":
		if e.physical_keycode in [KEY_SPACE,KEY_ENTER]:
			action("shutter")
			return
		if e.physical_keycode in [KEY_UP,KEY_DOWN]:
			action("pose_next" if e.physical_keycode==KEY_DOWN else "pose_prev")
			return
	if flow_screen in SHOWROOM and e is InputEventKey and e.pressed:
		if e.physical_keycode in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
			hud.turn_shop(.18 if e.physical_keycode in [KEY_RIGHT,KEY_D] else -.18)
			return
		if e.physical_keycode==KEY_ESCAPE: action("career")
		if e.physical_keycode in [KEY_SPACE,KEY_ENTER,KEY_ESCAPE]: return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ENTER,KEY_SPACE: action("start")
			KEY_ESCAPE,KEY_P: action("pause")
			KEY_M: action("sound")
			KEY_C: action("comment")
			KEY_F: action("full")
			KEY_A,KEY_D,KEY_LEFT,KEY_RIGHT:
				if game.phase=="intro" and game.select<2: hud.swipe(1 if e.physical_keycode in [KEY_D,KEY_RIGHT] else -1)
				elif game.phase=="intro" and game.select==2: pass
				elif game.phase=="end" and not network.active:
					var slot=int(e.physical_keycode in [KEY_LEFT,KEY_RIGHT])
					action("pick%d:%d"%[slot,game.picks[slot]+(1 if e.physical_keycode in [KEY_D,KEY_RIGHT] else -1)])
			KEY_1,KEY_2,KEY_3:
				if game.phase in ["intro","end"]: action("level"+str(e.physical_keycode-KEY_1))
	elif e is InputEventScreenTouch and e.pressed:
		if focus_room_input(e.position): return
		pad.touch_active=true
		if hud.click(e.position): return
		hud.drag_start(e.position)
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		if focus_room_input(e.position): return
		if hud.click(e.position): return
		hud.drag_start(e.position)
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device!=InputEvent.DEVICE_ID_EMULATION):
		hud.drag_move(e.position)
	elif (e is InputEventScreenTouch and not e.pressed) or (e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION):
		hud.drag_end()
	if game.phase in ["count","fight","down","foul","sick"]: pad.handle(e,game.phase in ["fight","down","sick"])

func focus_room_input(point: Vector2) -> bool:
	if not room_input or not room_input.visible or not room_input.get_global_rect().has_point(point): return false
	room_input.grab_focus()
	room_input.edit()
	return true

func _physics_process(_dt):
	if flow_screen=="loading": return
	if game.phase=="pause": return
	var player=pad.sample()
	if game.phase!="fight":
		player.hold_right=false
		player.release_right=false
	if network.in_bout:
		player.mash=mash_pressed
		mash_pressed=false
		var counting_online=game.phase=="count"
		if network.host:
			replay.host_step(game,network,player,network.take_remote_input())
		else:
			network.send_input(player,_dt)
			if not replay.guest_step(game):
				abort_online("Ошибка синхронизации боя")
				return
		if counting_online and game.phase=="fight": publish_phase()
		return
	if network.active and flow_screen!="fighters": return
	var counting=game.phase=="count"
	game.preview_shop=flow_screen in SHOWROOM and game.phase=="intro"
	game.photo_pose=pose_index if flow_screen=="photo" else -1
	game.inspection=hud.inspection
	game.tick([player,bot.sample(game)])
	if counting and game.phase=="fight": publish_phase()

func update_vision(dt):
	# Vision blurs and pulses from 10 HP down: clearly there at 10, strong at 5, full from 3.
	var hp=game.pair[player_index].hp
	var target=pow(clampf((11.0-hp)/8.0,0,1),.7) if game.phase in ["fight","foul"] and hp>0 else 0.0
	if target==0 and vision_strength==0: return
	vision_strength=move_toward(vision_strength,target,dt*(3.6 if target>vision_strength else 1.65))
	vision.visible=vision_strength>0
	if not vision.visible: return
	var t=game.now
	vision.material.set_shader_parameter("intensity",vision_strength)
	vision.material.set_shader_parameter("drift",Vector2(.009*sin(t*1.83),.012*sin(t*1.29+.5)))
	vision.material.set_shader_parameter("pulse",sin(t*6.8))

func _process(dt):
	sync_update_menu()
	if flow_screen=="mode" and OS.has_feature("mobile") and not OS.has_feature("web"):
		reminder_poll-=dt
		if reminder_poll<=0:
			reminder_poll=.5
			update_reminder()
	network.poll()
	if net_stats and network.in_bout: sample_stats()
	if flow_screen=="loading": prepare_online()
	if network.in_bout and flow_screen=="bout" and not network.host and game.phase!="pause" and packet_at and Time.get_ticks_msec()-packet_at>30000:
		abort_online("Соперник не отвечает")
	room_input.visible=flow_screen=="connect" and not network.active
	# The frame-rate guard backs the HD extras off on a phone that cannot hold 60 fps,
	# in a bout against the bot as well as online.
	arena.online_budget(network.in_bout or not network.active,game.phase,dt)
	# Mobile reconstruction stays on at every quality level, before HUD and controls.
	arena.set_covered_lobby(arena.warm_left==0 and arena.phone and game.phase=="intro" and flow_screen in ["mode","connect"])
	smooth.visible=not arena.phone and not arena.low and arena.budget_level==0
	if game.phase!="pause":
		# Shop items on your fighter; online the opponent's come with his pick.
		# Try-ons only in the shop: the card and its photos show what you bought and put on.
		if flow_screen!="shop": trying.clear()
		network.local_gear=career.worn
		network.local_style=career.glasses_style
		var preview_frames="glasses" in trying
		arena.dolls[player_index if network.active else 0].glasses_style=frame_index if preview_frames else career.glasses_style
		arena.dolls[1-player_index if network.active else 1].glasses_style=network.remote_style if network.active else 0
		arena.dolls[player_index if network.active else 0].gear=career.worn+trying if trying else career.worn
		arena.dolls[1-player_index if network.active else 1].gear=network.remote_gear if network.active else []
		arena.shop_preview=flow_screen in SHOWROOM and game.phase=="intro"
		# The camera holds still while you frame a photo.
		if flow_screen=="photo": hud.shop_idle=0.
		if arena.shop_preview:
			hud.orbit_shop(dt)
			arena.shop_angle=hud.shop_angle
			arena.shop_pitch=hud.shop_pitch
		if arena.shop_preview and hud.shop_left>0:
			arena.shop_center=(hud.area.position.x+hud.shop_left)*.5/maxf(1.,hud.size.x)
		if flow_screen=="photo": arena.shop_center=.5
		arena.shop_far=move_toward(arena.shop_far,1.0 if flow_screen=="photo" else 0.0,dt*3.0)
		arena.update(game,dt,sound)
		update_vision(dt)
		hud.queue_redraw()

func setup_online_ui():
	layout_online_ui()

func layout_online_ui():
	if not room_input: return
	var center=hud.area.get_center()
	var room_width=minf(340.0,hud.area.size.x-72.0)
	room_input.position=Vector2(center.x-room_width*.5,center.y-44.0)
	room_input.size=Vector2(room_width,48)

func online_status_changed(text: String, is_host: bool, is_ready: bool):
	online_status_text=text
	if flow_screen=="connect" and network.peer_ready and network.ping_ms>=0:
		flow_screen="fighters"
		player_index=0 if network.host else 1
		game.phase="intro"
		game.select=player_index
		game.reset()
		room_input.hide()
		phase_changed()

const Replay=preload("res://replay.gd")
const PREVIEW_FRAMES=24
var replay=Replay.new()
var loading_started=0
var first_frame=0
var pending_clips=0
var load_progress=0.0
var load_label=""
var local_loaded=false
var remote_loaded=false
var mash_pressed=false
var launch_config={}

func online_start_received():
	if flow_screen not in ["fighters","bout"]: return
	reset_playback()
	flow_screen="loading"
	player_index=0 if network.host else 1
	# Reset every clock and transient flag, including previous celebrations.
	var fresh=Bout.new()
	fresh.roster=game.roster
	fresh.picks=game.picks.duplicate()
	fresh.select=2
	fresh.online=true
	fresh.referee_enabled=arena.referee_enabled
	fresh.reset()
	for i in 2: fresh.pair[i].pose(0,fresh.pair[1-i].profile.head_height)
	arena.last_fans=-1.0
	game=fresh
	hud.game=game
	sound.game=game
	bind_bout()
	sound.stop_bout()
	pad.clear()
	room_input.hide()
	loading_started=Time.get_ticks_msec()
	first_frame=Engine.get_frames_drawn()
	replay.target=clampi(7+roundi(network.ping_ms/25.0),8,12)
	pending_clips=sound.pending.size()
	launch_config={}
	local_loaded=false
	remote_loaded=false
	load_progress=0
	load_label="Готовим ринг"
	publish_phase()

func prepare_online():
	if Time.get_ticks_msec()-loading_started>30000:
		abort_online("Не удалось дождаться соперника. Создайте комнату заново.")
		return
	if launch_config:
		game.rng.seed=int(launch_config.go)
		game.referee_enabled=launch_config.ref
		flow_screen="bout"
		packet_at=Time.get_ticks_msec()
		launch_config={}
		game.begin()
		return
	var frames=Engine.get_frames_drawn()-first_frame
	var visual=minf(1.0,float(frames)/PREVIEW_FRAMES)
	var audio=1.0-float(sound.pending.size())/maxi(1,pending_clips)
	load_progress=.70*visual+.20*audio
	load_label="Готовим бойцов и ринг" if visual<1.0 else "Загружаем звук"
	if visual<1.0 or sound.pending or arena.warm_left>0: return
	load_label="Ждём соперника" if network.host else "Синхронизация"
	if not local_loaded:
		local_loaded=true
		if not network.host: network._send({"type":"input","loaded":true})
	if network.host and remote_loaded:
		var config={"type":"event","go":randi(),"ref":game.referee_enabled,"picks":game.picks}
		network._send(config)
		launch_online(config)

func launch_online(config):
	if flow_screen!="loading" or not local_loaded: return
	game.custom=[null,null]   # online both fight stock: no training, same on both screens
	game.names=["",""]
	if not config.get("picks") is Array or config.picks.size()!=2 or not config.get("ref") is bool:
		abort_online("Ошибка подготовки боя")
		return
	for i in 2:
		if int(config.picks[i])!=game.picks[i]:
			abort_online("Выбор бойцов не совпал. Пересоздайте комнату.")
			return
	launch_config=config
	load_label="К бою!"
	load_progress=1.0

func abort_online(reason):
	network.close_room()
	online_status_text=reason
	online_peer_left()

func reset_playback():
	replay=Replay.new()
	mash_pressed=false
	packet_at=0
	frame_at=0
	max_gap=0
	frame_peak=0

func sample_stats():
	var ms=Time.get_ticks_msec()
	if frame_at: frame_peak=maxi(frame_peak,ms-frame_at)
	frame_at=ms
	if ms-stats_at<1000: return
	stats_at=ms
	stats_text="%d FPS · кадр до %d мс"%[Engine.get_frames_per_second(),frame_peak]
	if not network.host and packet_at:
		stats_text+=" · сеть до %d мс · буфер %d мс · пауз %d"%[maxi(max_gap,ms-packet_at),roundi(replay.queue.size()*1000.0/120),replay.stalls]
	max_gap=0
	frame_peak=0

func online_batch(packet):
	if flow_screen!="bout" and not launch_config: return
	var ms=Time.get_ticks_msec()
	if packet_at: max_gap=maxi(max_gap,ms-packet_at)
	packet_at=ms
	if not replay.enqueue(packet): abort_online("Потеряна синхронизация боя")

func online_peer_left():
	network.close_room()
	game.online=false
	game.referee_enabled=arena.referee_enabled
	reset_playback()
	flow_screen="connect"
	game.phase="intro"
	game.select=0
	game.reset()
	player_index=0
	sound.stop_bout()
	phase_changed()
	room_input.visible=true
	if hud: hud.queue_redraw()

func online_pause_changed(paused: bool, _seconds: float):
	if flow_screen!="bout": return
	network.remote_input=NetPlay._empty_input()
	network.remote_pulses=NetPlay._empty_input()
	network.last_input={}
	pad.clear()
	mash_pressed=false
	if paused and game.phase!="pause": game.pause()
	elif not paused and game.phase=="pause":
		packet_at=Time.get_ticks_msec()
		game.begin()
	if hud: hud.queue_redraw()

func online_selection_received(slot: int, fighter_index: int, is_ready: bool):
	if slot!=int(network.host): return
	game.choose(slot,clampi(fighter_index,0,game.roster.size()-1))
	network.remote_fighter_ready=is_ready
	if hud: hud.queue_redraw()

# The shutter: the flash and click at once, the picture a frame later, then the shot with its buttons.
func take_photo():
	if photo.busy or photo_state!="aim": return
	var who=game.roster[career.fighter]
	photo.who=who.title
	photo.line=Hud.ROLES[clampi(who.model_index,0,Hud.ROLES.size()-1)]
	photo_state="flash"
	photo_note=""
	hud.shot_clock=Time.get_ticks_msec()
	sound.fx("shutter",1.0,0.0)
	await photo.shoot(arena.camera)
	if flow_screen=="photo": photo_state="review"
