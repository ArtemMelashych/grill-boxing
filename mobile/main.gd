extends Node

const Bout=preload("res://bout.gd")
const Arena=preload("res://arena.gd")
const Sound=preload("res://audio.gd")
const Hud=preload("res://hud.gd")
const Controls=preload("res://controls.gd")
const Bot=preload("res://bot.gd")
const NetPlay=preload("res://netplay.gd")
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
	add_child(arena)
	add_child(sound)
	add_child(network)
	network.status_changed.connect(online_status_changed)
	network.start_received.connect(online_start_received)
	network.snapshot_received.connect(online_snapshot_received)
	network.peer_left.connect(online_peer_left)
	network.selection_received.connect(online_selection_received)
	network.pause_changed.connect(online_pause_changed)
	vision.mouse_filter=Control.MOUSE_FILTER_IGNORE
	vision.material=ShaderMaterial.new()
	vision.material.shader=preload("res://vision.gdshader")
	vision.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vision.hide()
	add_child(vision)
	add_child(hud)
	hud.setup(self)
	room_input=LineEdit.new()
	room_input.placeholder_text="Код комнаты (3–16 символов)"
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
	game.changed.connect(phase_changed)
	game.event.connect(sound.event)
	game.event.connect(arena.referee_motion.on_event.bind(sound))
	game.event.connect(arena.fx)
	settings.load("user://boxing.cfg")
	level=clampi(settings.get_value("game","level",1),0,2)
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
func pace():
	Engine.max_fps=30 if game.phase in ["intro","pause"] or (game.phase=="end" and game.end_t>7.0) else 60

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
		if document: document.documentElement.setAttribute("data-bout",game.phase)

func phase_changed():
	if game.phase not in ["fight","foul"]:
		vision.hide()
		vision_strength=0.0
	publish_phase()
	pace()
	pad.clear()
	if game.phase=="count":
		bot.reset(level,randi())
	sound.pause_audio(game.phase=="pause")
	hud.queue_redraw()

func suspend():
	if not ready_to_play: return
	pad.clear()
	if network.in_bout: return
	if game.phase in ["fight","count","break","ko","down","foul"]: game.pause()

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		suspend()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ready_to_play: game.pause()

func action(key):
	match key:
		"mode_single":
			flow_screen="fighters"
			game.phase="intro"
			game.select=0
			game.reset()
			phase_changed()
		"mode_online":
			flow_screen="connect"
			online_status_text="Введите общий код комнаты и создайте её или подключитесь"
			layout_online_ui()
			game.phase="intro"
			game.select=0
			phase_changed()
		"next":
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
			else:
				game.select=maxi(0,game.select-1)
			sound.fx("beep",.9)
		"prev_fighter": hud.swipe(-1)
		"next_fighter": hud.swipe(1)
		"skip_end":
			if game.phase=="end": game.end_t=maxf(game.end_t,game.CARD_AT+.9 if game.winner>=0 else 2.1)
		"start":
			if game.phase=="pause" and network.in_bout:
				game.begin()
				network.send_resume()
				return
			if network.active:
				if network.host and game.select>=2 and network.peer_ready and network.ping_ms>=0:
					network.request_start()
				return
			if game.phase=="intro" and game.select<2: action("next")
			elif game.phase=="down": action("getup")
			else: game.begin()
		"getup":
			if network.in_bout and player_index==1: network.send_mash()
			else: game.mash(player_index)
		"pause":
			if network.in_bout:
				if network.request_pause(): game.pause()
			elif not network.active:
				game.pause()
		"menu":
			network.close_room()
			flow_screen="mode"
			player_index=0
			room_input.hide()
			game.phase="intro"
			game.select=0
			game.reset()
			sound.silence()
			sound.crowd.stop()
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
			room_input.hide()
		"online_create":
			if network.connect_room(room_input.text,true):
				online_status_text=network.status
				room_input.hide()
		"online_join":
			if network.connect_room(room_input.text,false):
				online_status_text=network.status
				room_input.hide()
		_:
			if key.begins_with("pick"):
				var ids=key.substr(4).split(":")
				game.choose(int(ids[0]),int(ids[1]))
			if key.begins_with("level"): level=int(key.right(1))
	if key.begins_with("pick"):
		sound.fx("block",1.22)
	if key=="quality" or key.begins_with("level"):
		sound.fx("beep",1.0+level*.24)
		settings.set_value("game","low",arena.low)
		settings.set_value("game","level",level)
		settings.save("user://boxing.cfg")
		pace()
	hud.queue_redraw()

func _input(e):
	if not ready_to_play: return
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
				elif game.phase=="end":
					var slot=int(e.physical_keycode in [KEY_LEFT,KEY_RIGHT])
					game.choose(slot,game.picks[slot]+(1 if e.physical_keycode in [KEY_D,KEY_RIGHT] else -1))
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
	if game.phase in ["count","fight","down","foul"]: pad.handle(e,game.phase in ["fight","down"])

func focus_room_input(point: Vector2) -> bool:
	if not room_input or not room_input.visible or not room_input.get_global_rect().has_point(point): return false
	room_input.grab_focus()
	room_input.edit()
	return true

func _physics_process(_dt):
	if game.phase=="pause": return
	var player=pad.sample()
	if game.phase!="fight":
		player.hold_right=false
		player.release_right=false
	if network.in_bout:
		if network.host:
			var remote=network.take_remote_input()
			game.tick([player,remote])
			if game.phase=="down" and remote.get("mash",false): game.mash(1)
			network.send_snapshot(game,_dt)
		else:
			network.send_input(player,_dt)
		return
	if network.active: return
	var counting=game.phase=="count"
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
	network.poll()
	if net_stats and network.in_bout: sample_stats()
	if network.in_bout and not network.host and game.phase!="pause": blend_guest(dt)
	room_input.visible=flow_screen=="connect" and not network.active
	if game.phase!="pause":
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
		game.select=0
		game.reset()
		room_input.hide()
		phase_changed()

func online_start_received():
	reset_playback()
	flow_screen="bout"
	player_index=0 if network.host else 1
	game.begin()
	phase_changed()
	room_input.hide()

const POSE_FIELDS = ["pos","slip","head","torso","y","bend","ext","wind","lean","tilt","walk","gait","guard","charge_w","hang_w","kneel","fall_pose","recovery","down","lift","hip_drive","shoulder_drive"]
const SCENE_FIELDS=["now","referee_x","referee_z","referee_speed","shake","cheer","wait","remaining","count_t","end_t"]
var guest_queue=[]
var guest_targets=[]
var blend_left=0.0
var host_time=-1.0

func reset_playback():
	guest_queue.clear()
	guest_targets.clear()
	blend_left=0.0
	host_time=-1.0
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
	stats_text="%d FPS ? ???? ?? %d ??"%[Engine.get_frames_per_second(),frame_peak]
	if not network.host and packet_at:
		stats_text+=" ? ?????? ?? %d ??"%maxi(max_gap,ms-packet_at)
	max_gap=0
	frame_peak=0

func capture_pose(fighter):
	var pose={}
	for key in POSE_FIELDS: pose[key]=fighter.get(key)
	pose.dir=fighter.dir
	pose.feet=fighter.feet.duplicate()
	pose.fists=fighter.fists.duplicate()
	return pose

func capture_scene():
	var scene={}
	for key in SCENE_FIELDS: scene[key]=game.get(key)
	return [capture_pose(game.pair[0]),capture_pose(game.pair[1]),scene]

func begin_guest_frame(snapshot):
	var phase=game.phase
	var before=capture_scene()
	network.apply_bout(game,snapshot)
	var gap=game.now-host_time
	host_time=game.now
	if phase!=game.phase:
		publish_phase()
		pace()
		sound.pause_audio(game.phase=="pause")
		return
	if gap<=0.0 or gap>.15: return
	guest_targets=capture_scene()
	# Hold a small reserve against uneven delivery. Catch up if packets bunch up.
	blend_left=clampf(gap,.018,.066)
	for i in 2:
		for key in before[i]: game.pair[i].set(key,before[i][key])
	for key in SCENE_FIELDS: game.set(key,before[2][key])

func blend_guest(dt):
	# Carry unused frame time into the next interval, including on 90/120 Hz displays.
	var budget=minf(dt,.05)
	while budget>.00001:
		if blend_left<=.00001:
			if guest_queue.is_empty(): return
			begin_guest_frame(guest_queue.pop_front())
			if blend_left<=.00001: return
		var speed=1.12 if guest_queue.size()>1 else (1.0 if guest_queue.size()==1 else .94)
		var step=minf(blend_left,budget*speed)
		apply_guest_pose(step/blend_left)
		blend_left-=step
		budget-=step/speed

func apply_guest_pose(weight):
	for key in SCENE_FIELDS:
		game.set(key,lerpf(game.get(key),guest_targets[2][key],weight))
	for i in 2:
		var fighter=game.pair[i]
		var target=guest_targets[i]
		fighter.dir=fighter.dir.slerp(target.dir,weight)
		for key in POSE_FIELDS:
			var value=fighter.get(key)
			fighter.set(key,value.lerp(target[key],weight) if value is Vector2 or value is Vector3 else lerpf(value,target[key],weight))
		for j in 2:
			fighter.feet[j]=fighter.feet[j].lerp(target.feet[j],weight)
			fighter.fists[j]=fighter.fists[j].lerp(target.fists[j],weight)

func online_snapshot_received(snapshot: Dictionary):
	if network.host or not network.in_bout or network.pause_remaining>0: return
	var ms=Time.get_ticks_msec()
	if packet_at: max_gap=maxi(max_gap,ms-packet_at)
	packet_at=ms
	if guest_queue.size()>=2: guest_queue.pop_front()
	guest_queue.append(snapshot)

func online_peer_left():
	reset_playback()
	flow_screen="connect"
	if game.phase in ["fight","count","down","foul"]: game.pause()
	room_input.visible=true
	if hud: hud.queue_redraw()

func online_pause_changed(paused: bool, _seconds: float):
	reset_playback()
	if paused and game.phase!="pause": game.pause()
	elif not paused and game.phase=="pause": game.begin()
	if hud: hud.queue_redraw()

func online_selection_received(slot: int, fighter_index: int, is_ready: bool):
	if slot<0 or slot>1: return
	game.choose(slot,clampi(fighter_index,0,game.roster.size()-1))
	network.remote_fighter_ready=is_ready
	if hud: hud.queue_redraw()
