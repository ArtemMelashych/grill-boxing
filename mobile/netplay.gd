extends Node

signal status_changed(text: String, host: bool, is_ready: bool)
signal start_received
signal loaded
signal launch(config: Dictionary)
signal batch(data: Dictionary)
signal peer_left
signal selection_received(slot: int, fighter_index: int, ready: bool)
signal pause_changed(paused: bool, seconds: float)

const RELAY = "wss://grill-boxing-rooms.artemmelashych-bf5.workers.dev"
const PROTOCOL=6  # Whirl finisher, career profiles and livelier body motion change the simulation.
var starting=false
var compatible=false
var last_input := {}
const PAUSE_LIMIT := 30.0

var socket := WebSocketPeer.new()
var active := false
var host := false
var room := ""
var peer_ready := false
var in_bout := false
var status := ""
var remote_input: Dictionary = _empty_input()
var remote_pulses: Dictionary = _empty_input()
var input_clock := 0.0
var was_open := false
var connect_started := 0
var ping_ms := -1
var ping_sent_at := -1
var ping_clock := 0
var local_fighter_ready := false
var remote_fighter_ready := false
var local_style=0
var remote_style=0
var local_gear := []    # shop items on our fighter, sent with the pick
var remote_gear := []   # and the ones on his (looks only: the simulation never sees them)
var pause_used := false
var pause_remaining := 0.0
var lobby_remaining := 30.0
var heartbeat_clock := 0.0

static func _empty_input() -> Dictionary:
	return {"groin":false,"move":Vector2.ZERO,"hand":-1,"block":false,"hold_right":false,"release_right":false,"low":false,"double":Vector2.ZERO,"spin":Vector2.ZERO,"mash":false}

func connect_room(room_name: String, create: bool) -> bool:
	var clean = room_name.strip_edges().to_lower()
	var allowed = RegEx.new()
	allowed.compile("^[a-z0-9_-]{3,16}$")
	if not allowed.search(clean):
		_set_status("Имя: 3–16 латинских букв, цифр, _ или -")
		return false
	close_room()
	room = clean
	host = create
	active = true
	peer_ready = false
	ping_ms = -1
	ping_sent_at = -1
	ping_clock = Time.get_ticks_msec()
	local_fighter_ready = false
	remote_fighter_ready = false
	in_bout = false
	was_open = false
	connect_started = Time.get_ticks_msec()
	remote_input = _empty_input()
	remote_pulses = _empty_input()
	socket = WebSocketPeer.new()
	var action = "create" if create else "join"
	var error = socket.connect_to_url(RELAY + "/room/" + clean.uri_encode() + "/" + action)
	if error != OK:
		active = false
		_set_status("Не удалось начать подключение (%d)"%error)
		return false
	_set_status("Подключаемся к комнате «%s»…"%clean)
	return true

func _set_status(text: String):
	status = text
	status_changed.emit(text, host, peer_ready)

func poll():
	if not active: return
	var frame_dt := get_process_delta_time()
	if peer_ready and not in_bout:
		lobby_remaining = maxf(0.0, lobby_remaining-frame_dt)
		if lobby_remaining <= 0.0:
			close_room()
			_set_status("Время комнаты истекло")
			peer_left.emit()
			return
	if pause_remaining > 0.0:
		pause_remaining = maxf(0.0, pause_remaining-frame_dt)
		if pause_remaining <= 0.0:
			_send({"type":"pause_state","active":false})
			pause_changed.emit(false, 0.0)
	heartbeat_clock += frame_dt
	if heartbeat_clock >= 5.0:
		heartbeat_clock = 0.0
		_send({"type":"heartbeat"})
	socket.poll()
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		was_open = true
		while socket.get_available_packet_count()>0:
			var packet=socket.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(packet)
			if parsed is Dictionary: _on_message(parsed)
	elif socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		var timed_out = Time.get_ticks_msec() - connect_started > 8000
		if was_open or timed_out:
			active = false
			in_bout = false
			_set_status("Связь потеряна" if was_open else "Комната не найдена или имя уже занято. Проверьте имя и интернет.")
			peer_left.emit()
	if socket.get_ready_state() == WebSocketPeer.STATE_CLOSING:
		return
	if peer_ready and ping_sent_at == -1 and Time.get_ticks_msec()-ping_clock>300:
		ping_sent_at=Time.get_ticks_msec()
		_send({"type":"ping","id":ping_sent_at})

func _on_message(message: Dictionary):
	match message.get("type", ""):
		"connected":
			socket.send_text(JSON.stringify({"type":"ready"}))
			_set_status("Комната «%s»: %s. Ждём второго игрока…"%[room,"создана" if host else "подключились"])
		"peer_connected":
			_set_status("Игрок подключён. Проверяем связь…")
		"room_ready":
			peer_ready = true
			ping_clock=Time.get_ticks_msec()
			_set_status("Оба игрока подключены. Проверяю ping…")
		"pong":
			var sent=int(message.get("id",-1))
			if sent>=0 and sent==ping_sent_at:
				ping_ms=maxi(0,Time.get_ticks_msec()-sent)
				ping_sent_at=-2
				_set_status("Связь проверена · ping %d мс"%ping_ms)
		"start":
			if not compatible:
				incompatible()
				return
			in_bout = true
			lobby_remaining = 30.0
			starting=false
			remote_input=_empty_input()
			remote_pulses=_empty_input()
			last_input = {}
			start_received.emit()
		"room_timeout":
			close_room()
			_set_status("Время на выбор бойца и старт вышло")
			peer_left.emit()
		"pause_state":
			pause_remaining = PAUSE_LIMIT if bool(message.get("active", false)) else 0.0
			pause_changed.emit(pause_remaining > 0.0, pause_remaining)
		"input":
			if not host or not in_bout: return
			if message.get("loaded",false):
				loaded.emit()
				return
			var data = message.get("data", {})
			if data is Dictionary:
				remote_input = _unpack_input(data)
				var idle=_empty_input()
				for key in ["hand", "release_right", "double", "spin", "groin", "mash"]:
					if remote_input[key] != idle[key]: remote_pulses[key] = remote_input[key]
		"event":
			if host or not in_bout: return
			if message.has("go"): launch.emit(message)
			elif message.has("ticks"): batch.emit(message)
		"selection":
			if in_bout: return
			compatible=int(message.get("format",0))==PROTOCOL
			if not compatible:
				incompatible()
				return
			lobby_remaining = 30.0
			var style=message.get("style",0)
			remote_style=clampi(int(style),0,preload("res://gear.gd").STYLES.size()-1) if style is float or style is int else 0
			var worn = message.get("gear", [])
			remote_gear = []
			if worn is Array:
				for id in worn:
					if id is String and id in ["glasses","stubble","hat","cap","wraps"]: remote_gear.append(id)
			selection_received.emit(int(message.get("slot", 0)), int(message.get("fighter", 0)), bool(message.get("ready", false)))
		"peer_disconnected":
			peer_ready = false
			in_bout = false
			_set_status("Соперник отключился")
			peer_left.emit()
		"error":
			starting=false
			_set_status("Сервер отклонил действие: %s"%message.get("code", "ошибка"))

func take_remote_input() -> Dictionary:
	var result = remote_input.duplicate()
	for key in ["hand", "release_right", "double", "spin", "groin", "mash"]:
		result[key] = remote_pulses[key]
	remote_pulses = _empty_input()
	return result

func send_input(command: Dictionary, dt: float):
	if not active or not in_bout or host: return
	input_clock += dt
	if not command.get("mash",false) and command == last_input and command.hand < 0 and not command.double and not command.release_right and input_clock < .1: return
	last_input = command
	input_clock = 0.0
	_send({"type":"input","data":_pack_input(command)})

func incompatible():
	close_room()
	_set_status("Разные версии игры. Обновите игру на обоих устройствах.")
	peer_left.emit()

func request_start():
	if starting or not compatible: return
	if active and host and peer_ready and ping_ms>=0 and local_fighter_ready and remote_fighter_ready:
		starting=true
		_send({"type":"start"})
		lobby_remaining = 30.0

func request_pause() -> bool:
	if not active or not in_bout or pause_used or pause_remaining > 0.0: return false
	pause_used = true
	_send({"type":"pause_request"})
	return true

func send_resume():
	if not active or not in_bout: return
	_send({"type":"pause_state","active":false} if host else {"type":"resume_request"})

func send_selection(slot: int, fighter_index: int):
	local_fighter_ready = true
	lobby_remaining = 30.0
	_send({"type":"selection","format":PROTOCOL,"slot":slot,"fighter":fighter_index,"ready":true,"gear":local_gear,"style":local_style})

func _send(message: Dictionary):
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message,"",false))

func close_room():
	compatible=false
	starting=false
	pause_used = false
	pause_remaining = 0.0
	lobby_remaining = 30.0
	if socket.get_ready_state() != WebSocketPeer.STATE_CLOSED: socket.close()
	active = false
	peer_ready = false
	ping_ms = -1
	in_bout = false
	local_fighter_ready = false
	remote_fighter_ready = false
	host = false
	room = ""
	was_open = false

func _pack_input(command: Dictionary) -> Dictionary:
	var move: Vector2 = command.get("move", Vector2.ZERO)
	var double: Vector2 = command.get("double", Vector2.ZERO)
	var spin: Vector2 = command.get("spin", Vector2.ZERO)
	return {"groin":bool(command.get("groin",false)),"move":[move.x,move.y],"hand":int(command.get("hand",-1)),"block":bool(command.get("block",false)),"hold_right":bool(command.get("hold_right",false)),"release_right":bool(command.get("release_right",false)),"low":bool(command.get("low",false)),"double":[double.x,double.y],"spin":[spin.x,spin.y],"mash":command.get("mash",false)}

func _unpack_input(data: Dictionary) -> Dictionary:
	var result = _empty_input()
	result.groin = bool(data.get("groin",false))
	result.hand = int(data.get("hand",-1))
	result.block = bool(data.get("block",false))
	result.hold_right = bool(data.get("hold_right",false))
	result.release_right = bool(data.get("release_right",false))
	result.low = bool(data.get("low",false))
	result.mash = bool(data.get("mash",false))
	var move = data.get("move",[0.0,0.0])
	var double = data.get("double",[0.0,0.0])
	var spin = data.get("spin",[0.0,0.0])
	if move is Array and move.size() >= 2: result.move = Vector2(float(move[0]),float(move[1]))
	if double is Array and double.size() >= 2: result.double = Vector2(float(double[0]),float(double[1]))
	if spin is Array and spin.size() >= 2: result.spin = Vector2(float(spin[0]),float(spin[1]))
	return result
