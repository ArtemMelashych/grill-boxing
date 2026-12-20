extends Node

signal status_changed(text: String, host: bool, is_ready: bool)
signal start_received
signal snapshot_received(snapshot: Dictionary)
signal peer_left
signal selection_received(slot: int, fighter_index: int, ready: bool)
signal pause_changed(paused: bool, seconds: float)

const RELAY = "wss://grill-boxing-rooms.artemmelashych-bf5.workers.dev"
const SNAPSHOT_INTERVAL = 1.0 / 30.0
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
var snapshot_clock := 0.0
var input_clock := 0.0
var was_open := false
var connect_started := 0
var ping_ms := -1
var ping_sent_at := -1
var ping_clock := 0
var local_fighter_ready := false
var remote_fighter_ready := false
var _property_cache := {}
var compact_peer := false
const MATCH_FIELDS = [
	"picks","phase","prior","now","remaining","round_no","wait","shake","cheer","status","pop","winner",
	"end_t","knockout","downed","count_t","fill","rising","select","cameo","dq","referee_x","referee_z",
	"referee_speed","referee_enabled","ref_pushing","separated","break_t","tick_id"]
const FIGHTER_FIELDS = [
	"shoe_release","landing_energy","rope_deflection","rope_push","rope_at","rope_down","rope_load","fall_length",
	"support","rock_turn","low_attack","foul_hard","groin","bounce","defeat","deny","stagger","stagger_kind",
	"windup","hook_level","shoulder_drive","hip_drive","pos","dir","vel","slip","hp","energy","damage","received",
	"wins","guard","daze","broken","hit","hurt","last_hit","combo","strike","attack","t","drive","tilt","walk",
	"gait","feet","active","head","torso","fists","y","bend","ext","wind","down","lift","over","landed","cleared",
	"fall_dir","land_time","spin","twist","face_down","knockdown_fall","fall_pose","recovery","hang","hang_w",
	"rope_n","floored","kneel","clinch_t","clinch_role","break_pose","charging_right","queued_charge",
	"charged_attack","lost","lost_kind","super_hit_time","last_contact","pad_time","pad_depth","pad_axis",
	"charge_w","lean","victory","bow_w","glove_up","exhaustion","rock_left","charge_time","fouls"]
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
		# A phone can briefly miss its frame budget. Applying every queued old
		# snapshot then makes it work through stale state and fall farther behind.
		# Keep the newest state in each run, but still deliver control messages in
		# order around it (pause, disconnect, lobby state, and so on).
		var pending_packet := ""
		while socket.get_available_packet_count() > 0:
			var packet = socket.get_packet().get_string_from_utf8()
			# Our relay preserves the top-level type first. Skip superseded
			# large JSON messages before parsing, keeping control messages ordered.
			if packet.begins_with('{"type":"state",'):
				pending_packet=packet
				continue
			if pending_packet:
				_receive_state(pending_packet)
				pending_packet=""
			var parsed = JSON.parse_string(packet)
			if parsed is Dictionary: _on_message(parsed)
		if pending_packet: _receive_state(pending_packet)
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

func _receive_state(packet: String):
	var parsed=JSON.parse_string(packet)
	if parsed is Dictionary: _on_message(parsed)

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
			in_bout = true
			lobby_remaining = 30.0
			snapshot_clock = 0.0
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
			var data = message.get("data", {})
			if data is Dictionary:
				remote_input = _unpack_input(data)
				for key in ["hand", "release_right", "double", "spin", "groin", "mash"]:
					if remote_input[key] != _empty_input()[key]: remote_pulses[key] = remote_input[key]
		"state":
			var snapshot = message.get("data", {})
			if snapshot is Dictionary: snapshot_received.emit(snapshot)
		"selection":
			compact_peer=int(message.get("format",0))==2
			lobby_remaining = 30.0
			selection_received.emit(int(message.get("slot", 0)), int(message.get("fighter", 0)), bool(message.get("ready", false)))
		"peer_disconnected":
			peer_ready = false
			in_bout = false
			_set_status("Соперник отключился")
			peer_left.emit()
		"error":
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
	if command == last_input and command.hand < 0 and not command.double and not command.release_right and input_clock < .1: return
	last_input = command
	input_clock = 0.0
	_send({"type":"input","data":_pack_input(command)})

func send_mash():
	last_input = {}
	if active and in_bout and not host: _send({"type":"input","data":{"mash":true}})

func send_snapshot(bout, dt: float):
	if not active or not in_bout or not host: return
	snapshot_clock += dt
	if snapshot_clock < SNAPSHOT_INTERVAL: return
	snapshot_clock = fmod(snapshot_clock, SNAPSHOT_INTERVAL)
	if socket.get_current_outbound_buffered_amount() > 16384: return
	_send({"type":"state","data":pack_bout(bout)})

func request_start():
	if active and host and peer_ready and ping_ms>=0 and local_fighter_ready and remote_fighter_ready:
		_send({"type":"start"})
		in_bout = true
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
	_send({"type":"selection","format":2,"slot":slot,"fighter":fighter_index,"ready":true})

func _send(message: Dictionary):
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		socket.send_text(JSON.stringify(message,"",false))

func close_room():
	compact_peer=false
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
	return {"groin":bool(command.get("groin",false)),"move":[move.x,move.y],"hand":int(command.get("hand",-1)),"block":bool(command.get("block",false)),"hold_right":bool(command.get("hold_right",false)),"release_right":bool(command.get("release_right",false)),"low":bool(command.get("low",false)),"double":[double.x,double.y],"spin":[spin.x,spin.y],"mash":false}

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

func pack_bout(bout) -> Dictionary:
	if compact_peer:
		return {"v":2,"g":_row(bout,MATCH_FIELDS),"a":_row(bout.pair[0],FIGHTER_FIELDS),"b":_row(bout.pair[1],FIGHTER_FIELDS)}
	var game_data = _pack_object(bout, ["pair", "roster", "rng"])
	var fighters: Array = []
	for fighter in bout.pair: fighters.append(_pack_object(fighter, ["profile"]))
	return {"game":game_data,"fighters":fighters}

# Positional rows are self-contained, so dropping delayed frames is safe.
func _row(source,fields):
	var row=[]
	row.resize(fields.size())
	for i in fields.size():
		row[i]=_encode(source.get(fields[i]))
	return row

func _read_row(target,fields,row):
	for i in fields.size():
		var value=row[i]
		if value is Array or value is Dictionary: value=_decode(value)
		if value!=null: target.set(fields[i],value)

func apply_bout(bout, snapshot: Dictionary):
	if snapshot.get("v",0)==2:
		if snapshot.g.size()!=MATCH_FIELDS.size() or snapshot.a.size()!=FIGHTER_FIELDS.size() or snapshot.b.size()!=FIGHTER_FIELDS.size(): return
		_read_row(bout,MATCH_FIELDS,snapshot.g)
		for i in 2:
			bout.pair[i].profile=bout.roster[clampi(int(bout.picks[i]),0,bout.roster.size()-1)]
			_read_row(bout.pair[i],FIGHTER_FIELDS,snapshot.a if i==0 else snapshot.b)
		return
	var game_data = snapshot.get("game", {})
	if game_data is Dictionary: _apply_object(bout, game_data, ["pair", "roster", "rng"])
	for i in mini(2, snapshot.get("fighters", []).size()):
		var profile_index = clampi(int(bout.picks[i]), 0, bout.roster.size()-1)
		bout.pair[i].profile = bout.roster[profile_index]
		_apply_object(bout.pair[i], snapshot.fighters[i], ["profile"])

func _pack_object(object, excluded: Array) -> Dictionary:
	var data = {}
	var script_resource = object.get_script()
	var cache_key := (str(script_resource.resource_path) if script_resource else str(object.get_class())) + "|" + ",".join(excluded)
	if not _property_cache.has(cache_key):
		var keys: Array[String] = []
		for property in object.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and property.name not in excluded:
				keys.append(property.name)
		_property_cache[cache_key] = keys
	for key in _property_cache[cache_key]:
		var value = _encode(object.get(key))
		if value != null: data[key] = value
	return data

func _apply_object(object, data: Dictionary, excluded: Array):
	for key in data:
		if key in excluded: continue
		var value = _decode(data[key])
		if value != null: object.set(key, value)

func _encode(value):
	if compact_peer:
		if value is float: return snappedf(value,.0001) if is_finite(value) else null
		if value is Vector2: return {"$v2":[snappedf(value.x,.0001),snappedf(value.y,.0001)]}
		if value is Vector3: return {"$v3":[snappedf(value.x,.0001),snappedf(value.y,.0001),snappedf(value.z,.0001)]}
	if value is Vector2: return {"$v2":[value.x,value.y]}
	if value is Vector3: return {"$v3":[value.x,value.y,value.z]}
	if value is Color: return {"$color":[value.r,value.g,value.b,value.a]}
	if value is float and not is_finite(value): return null
	if value == null or value is bool or value is int or value is float or value is String: return value
	if value is Array:
		var result=[]
		for item in value: result.append(_encode(item))
		return result
	if value is Dictionary:
		var result={}
		for key in value: result[str(key)] = _encode(value[key])
		return result
	return null

func _decode(value):
	if value is Array:
		var result=[]
		for item in value: result.append(_decode(item))
		return result
	if value is Dictionary:
		if value.has("$v2"): return Vector2(float(value["$v2"][0]),float(value["$v2"][1]))
		if value.has("$v3"): return Vector3(float(value["$v3"][0]),float(value["$v3"][1]),float(value["$v3"][2]))
		if value.has("$color"): return Color(float(value["$color"][0]),float(value["$color"][1]),float(value["$color"][2]),float(value["$color"][3]))
		var result={}
		for key in value: result[key] = _decode(value[key])
		return result
	return value
