extends Node
const REFEREE_SUPER=preload("res://commentary/referee-super.wav")
var lines=JSON.parse_string(FileAccess.get_file_as_string("res://lines.json"))
var on=true
var commentary=true
var paused=false
var speaker=-1
var crowd
var announcer
var voice
var pool=[]
var effects={}
var cursor=0
var bags={}
var last={}
var waiting=""
var delay=0.0
var quiet=0.0
var game
var envelope=PackedByteArray()
# Commentary clips decoded ahead of time: loading a wav the first time it plays stalls the frame.
var clips={}
var pending=[]

func channel():
	var p=AudioStreamPlayer.new()
	add_child(p)
	if OS.has_feature("web"): p.playback_type=AudioServer.PLAYBACK_TYPE_SAMPLE
	return p

func _ready():
	# Web samples mix on the browser bus. Leave headroom for simultaneous voices and hits.
	if OS.has_feature("web"): AudioServer.set_bus_volume_db(0,-6.0)
	crowd=channel()
	crowd.stream=load("res://fx/crowd.wav")
	crowd.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	crowd.stream.loop_end=roundi(crowd.stream.get_length()*crowd.stream.mix_rate)
	crowd.volume_db=-32
	# Dizzy birds: a synthesised chirping loop (fx/chirp.wav), on while any bird is out.
	birdsong=channel()
	birdsong.stream=load("res://fx/chirp.wav")
	birdsong.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	birdsong.stream.loop_end=roundi(birdsong.stream.get_length()*birdsong.stream.mix_rate)
	birdsong.volume_db=-9
	announcer=channel()
	voice=channel()
	for i in 10: pool.append(channel())
	for key in ["swing","hit","power","land","beep","clear","step","gong","rope","block","cameo","whistle"]:
		effects[key]=load("res://fx/"+key+".wav")
	for m in 3:
		for k in 3:
			var key="grunt%d%d"%[m,k]
			effects[key]=load("res://fx/"+key+".wav")
	for key in lines.keys():
		var recorded=true
		for i in lines[key].size():
			if not ResourceLoader.exists("res://commentary/%s-%s.wav"%[key,i]):
				recorded=false
				break
		if recorded:
			for i in lines[key].size(): pending.append("%s-%s"%[key,i])
		else:
			lines.erase(key)

var birdsong:AudioStreamPlayer
func chirp(want):
	if not birdsong: return
	want=want and on and not paused
	if want and not birdsong.playing: birdsong.play()
	elif not want and birdsong.playing: birdsong.stop()

func mute():
	on=not on
	AudioServer.set_bus_mute(0,not on)
	if not on: silence()
	else: fx("beep",1.3)

func silence():
	voice.stop()
	announcer.stop()
	waiting=""
	quiet=0

func stop_bout():
	silence()
	for p in pool+[crowd]:
		p.stop()
		p.stream_paused=false
	paused=false

func toggle_commentary():
	commentary=not commentary
	fx("beep",1.25 if commentary else .78)
	if not commentary:
		waiting=""
		announcer.stop()

func pause_audio(value):
	paused=value
	if value: silence()
	for p in pool+[crowd]: p.stream_paused=value

func fx(key,pitch=1.0,gain=-3.5):
	if not on: return
	var p=pool[cursor]
	cursor=(cursor+1)%pool.size()
	if not effects.has(key): effects[key]=load("res://fx/"+key+".wav")
	p.stream=effects[key]
	p.pitch_scale=pitch
	p.volume_db=gain
	p.play()

func clip(key):
	if not bags.has(key) or not bags[key]:
		bags[key]=range(lines[key].size())
		bags[key].shuffle()
		if bags[key].size()>1 and bags[key].back()==last.get(key,-1):
			bags[key].push_front(bags[key].pop_back())
	last[key]=bags[key].pop_back()
	return take("%s-%s"%[key,last[key]])

func take(name):
	if not clips.has(name): clips[name]=load("res://commentary/"+name+".wav")
	return clips[name]

# Decode a few clips per frame while nothing is happening, so the fight never waits on disk.
func warm():
	var budget=Time.get_ticks_usec()+2500
	while pending and Time.get_ticks_usec()<budget:
		take(pending.pop_back())

func say(key,priority=false):
	if not commentary or not lines.has(key): return
	if not priority and (waiting or announcer.playing or quiet>0 or voice.playing): return
	if priority: announcer.stop()
	waiting=key
	delay=.29 if priority else .14

func referee_super():
	if not on or not commentary: return
	waiting=""
	announcer.stop()
	announcer.stream=REFEREE_SUPER
	announcer.pitch_scale=1.0
	announcer.play()
	quiet=REFEREE_SUPER.get_length()+.55

func event(kind,b,strong):
	if not on: return
	match kind:
		"step","swing","rope","gong","clear","beep": fx(kind)
		"hips": fx("land",.9,-9)
		"land":
			if b.knockdown_fall:
				fx("land",.86/sqrt(b.relative_mass()),-4.0+2.0*(b.landing_energy-1))
				fx("power",.69,-10)
			else: fx("land")
		"clinch": fx("block")
		"shove": fx("block",.72)
		"cameo": fx("cameo",1.0,0.0)   # always the same squeak, like the original gag
		"foul":
			fx("power",1.4)
			say("hurt",true)
		"sick":
			say("hurt",true)
		"knockdown":
			if not b.knockdown_fall: fx("land")
			say("hurt",true)
		"rise": fx("clear")
		"block":
			fx(kind)
			say("broken" if b.broken else ("parry" if strong else "block"))
		"hit":
			fx("power" if strong else "hit")
			var a=game.pair[1-b.id]
			var key=b.profile.voice
			if (strong or randf()<.34) and not voice.playing and lines.has(key):
				announcer.stop()
				waiting=""
				voice.stream=clip(key)
				speaker=b.id
				voice.pitch_scale=b.profile.voice_pitch*(.975 if b.id else 1.025)*randf_range(.98,1.02)
				envelope=voice.stream.data
				voice.play()
			else:
				fx("grunt%d%d"%[clampi(b.profile.model_index,0,2),2 if not b.hp else int(strong)],randf_range(.94,1.12))
			if not b.hp: return
			if b.hp<21: say("hurt")
			elif a.combo>=2: say("combo")
			elif absf(b.pos.x)>3.84 or absf(b.pos.y)>1.8: say("rope")
			elif (a.id+b.received)%3==1: say("hero"+str(a.profile.model_index))
			else: say("power" if strong else "jab")
		_: say(kind,strong)

func jaw(id):
	if id!=speaker or not voice.playing: return -1
	var start=int(voice.get_playback_position()*voice.stream.mix_rate)*2
	var energy=0.0
	for n in range(start,mini(start+1024,envelope.size()-1),8):
		var sample=envelope.decode_s16(n)/32768.0
		energy+=sample*sample
	return minf(1,sqrt(energy/128)*6)

func _process(dt):
	if pending and game.phase in ["intro","end","pause"]: warm()
	# Started before the menu finished decoding: one small clip per frame, never a burst.
	elif pending and Engine.get_process_frames()%2==0: take(pending.pop_back())
	if paused or not on: return
	if game.phase!="intro" and not crowd.playing: crowd.play()
	crowd.volume_db=linear_to_db((.039+game.cheer*.176)*(.4 if announcer.playing else 1.0))
	quiet-=dt
	if waiting and not voice.playing:
		delay-=dt
		if delay<=0:
			announcer.stream=clip(waiting)
			announcer.pitch_scale=1.026
			announcer.play()
			waiting=""
			quiet=announcer.stream.get_length()+.8
