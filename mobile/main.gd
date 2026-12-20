extends Node

const Bout=preload("res://bout.gd")
const Arena=preload("res://arena.gd")
const Sound=preload("res://audio.gd")
const Hud=preload("res://hud.gd")
const Controls=preload("res://controls.gd")
const Bot=preload("res://bot.gd")
var game=Bout.new()
var arena=Arena.new()
var sound=Sound.new()
var hud=Hud.new()
var pad=Controls.new()
var bot=Bot.new()
@export var extra_fighters: Array[BoxerProfile] = []
var level=1
var ready_to_play=false
var settings=ConfigFile.new()
var vision=ColorRect.new()
var vision_strength=0.0

func _ready():
	Input.use_accumulated_input=false
	for data in extra_fighters:
		if data and data.model: game.roster.append(data)
	game.choose(1,1)
	game.referee_enabled=arena.referee_enabled
	sound.game=game
	add_child(arena)
	add_child(sound)
	vision.mouse_filter=Control.MOUSE_FILTER_IGNORE
	vision.material=ShaderMaterial.new()
	vision.material.shader=preload("res://vision.gdshader")
	vision.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vision.hide()
	add_child(vision)
	add_child(hud)
	hud.setup(self)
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
	if game.phase in ["fight","count","break","ko","down","foul"]: game.pause()

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		suspend()
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ready_to_play: game.pause()

func action(key):
	match key:
		"next":
			game.select=mini(2,game.select+1)
			sound.fx("beep",1.2)
		"back":
			game.select=maxi(0,game.select-1)
			sound.fx("beep",.9)
		"prev_fighter": hud.swipe(-1)
		"next_fighter": hud.swipe(1)
		"skip_end":
			if game.phase=="end": game.end_t=maxf(game.end_t,game.CARD_AT+.9 if game.winner>=0 else 2.1)
		"start":
			if game.phase=="intro" and game.select<2: action("next")
			elif game.phase=="down": game.mash(0)
			else: game.begin()
		"getup": game.mash(0)
		"pause": game.pause()
		"menu":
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
		pad.touch_active=true
		if hud.click(e.position): return
		hud.drag_start(e.position)
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		if hud.click(e.position): return
		hud.drag_start(e.position)
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device!=InputEvent.DEVICE_ID_EMULATION):
		hud.drag_move(e.position)
	elif (e is InputEventScreenTouch and not e.pressed) or (e is InputEventMouseButton and not e.pressed and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION):
		hud.drag_end()
	if game.phase in ["count","fight","down","foul"]: pad.handle(e,game.phase in ["fight","down"])

func _physics_process(_dt):
	if game.phase=="pause": return
	var player=pad.sample()
	if game.phase!="fight":
		player.hold_right=false
		player.release_right=false
	var counting=game.phase=="count"
	game.tick([player,bot.sample(game)])
	if counting and game.phase=="fight": publish_phase()

func update_vision(dt):
	# Vision blurs and pulses from 10 HP down: clearly there at 10, strong at 5, full from 3.
	var hp=game.pair[0].hp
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
	if game.phase!="pause":
		arena.update(game,dt,sound)
		update_vision(dt)
		hud.queue_redraw()
