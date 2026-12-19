extends RefCounted

const Boxer=preload("res://boxer.gd")
const Profile=preload("res://profile.gd")
const DT=Boxer.DT
signal event(kind,boxer,strong)
signal changed
var roster=[Profile.original(0),Profile.original(1),Profile.original(2),Profile.original(3)]
var picks=[0,0]
var pair=[]
var phase="intro"
var prior=""
var now=0.0
var remaining=60.0
var round_no=1
var wait=0.0
var freeze=0.0
var shake=0.0
var cheer=0.0
var notice=0.0
var status=""
var pop=""
var winner=-1
var knockout=false
var tick_id=0
var last_action=0.0
# Knockdown count: who is down, the count so far, the get-up bar (player) or the moment
# the bot will rise, and the rise animation.
var downed=-1
var count_t=0.0
var counted=0
var fill=0.0
var rise_at=-1
var rising=false
var pop_until=0.0
var rng=RandomNumberGenerator.new()

func _init():
	reset()

func label(i):
	if picks[i]==0: return ["ГОРЧИЦА","КЕТЧУП"][i]
	return roster[picks[i]].title.to_upper()

func choose(i,k):
	if phase not in ["intro","end"]: return
	picks[i]=posmod(k,roster.size())
	pair[i].profile=roster[picks[i]]
	changed.emit()

func reset(recover=false):
	var old=pair
	pair=[]
	for i in 2:
		var a=Boxer.new(i,roster[picks[i]],old[i] if recover else null)
		if phase=="intro":
			a.pos.x=-a.dir.x*2.83
			for f in 2: a.feet[f].x=a.pos.x+(2*f-1)*a.dir.x*.33
		pair.append(a)
	remaining=60.0
	freeze=0.0
	shake=0.0
	notice=0.0
	status=""
	pop=""
	knockout=false
	downed=-1
	pop_until=0.0

func begin(recover=false):
	if phase=="pause":
		phase=prior
		changed.emit()
		return
	if phase=="break" and not recover: return
	if phase not in ["intro","end","break"]: return
	round_no=round_no+1 if recover else 1
	phase="count"
	reset(recover)
	wait=3.0
	pop="3"
	last_action=now
	changed.emit()
	event.emit("round"+str(round_no),null,true)
	event.emit("beep",null,false)

func pause():
	if phase=="pause": begin()
	elif phase in ["count","fight","break","ko","down"]:
		prior=phase
		phase="pause"
		changed.emit()

func finish(i,ko):
	winner=i
	knockout=ko
	phase="end"
	cheer=1.0
	status=""
	pop=""
	changed.emit()
	event.emit("gong",null,false)
	event.emit("draw" if i<0 else "win"+str(i),null,true)

func notify(kind,b,strong):
	match kind:
		"rope": cheer=.67
		"block":
			shake=.026
			freeze=.029
			status="ЗАЩИТА ПРОБИТА" if b.broken else ("ТОЧНЫЙ БЛОК" if strong else "БЛОК")
			notice=.46
			last_action=now
		"hit":
			shake=.123 if strong else .069
			freeze=.082 if strong else .047
			cheer=1.0
			status="ХУК СБОКУ" if b.flank else ["ЛЕВЫЙ ПРЯМОЙ","ПРАВЫЙ ХУК","АППЕРКОТ"][b.strike]
			var a=pair[1-b.id]
			if a.combo_name: status=a.combo_name+"!"
			if a.combo>1: status+="   КОМБО ×"+str(a.combo)
			notice=.59
			last_action=now
		"clear":
			pop="ЗА КАНАТЫ!"
			cheer=1.6
		"land":
			shake=.019*absf(b.vertical) if strong else .136
			cheer=1.65
	event.emit(kind,b,strong)

# The player taps to get up: each tap fills the bar, which slowly drains.
func mash(i):
	if phase!="down" or downed!=i or rising or count_t<.5: return
	fill=minf(1,fill+[.085,.062][mini(pair[i].knockdowns,2)-1])

func start_down(b):
	phase="down"
	downed=b.id
	count_t=0.0
	counted=0
	fill=0.0
	rising=false
	pop="НОКДАУН!"
	status=""
	cheer=1.5
	freeze=.124
	# The bot gets up from the first knockdown, and from the second most of the time.
	rise_at=-1
	if b.id==1:
		if b.knockdowns==1: rise_at=rng.randi_range(4,7)
		elif rng.randf()<.6: rise_at=rng.randi_range(6,9)
	changed.emit()
	event.emit("knockdown",b,true)

func knocked(dt):
	var b=pair[downed]
	var a=pair[1-downed]
	count_t+=dt
	b.attack=-1
	b.guard=0
	b.hang=0
	b.vel=b.vel.move_toward(Vector2.ZERO,dt*4)
	b.pos+=b.vel*dt
	b.pos=b.pos.clamp(-Boxer.LIMIT,Boxer.LIMIT)
	b.kneel=move_toward(b.kneel,0.0 if rising else 1.0,dt*(1.4 if rising else 2.2))
	# Keep his standing stance under him while he slides: rising then blends into feet
	# that are where they should be, instead of stretching the legs to where he went down.
	var stride=b.dir*.292+b.dir.orthogonal()*.2
	b.feet=[Boxer.xyz(b.pos-stride,0),Boxer.xyz(b.pos+stride,0)]
	b.active=-1
	b.pose(now,a.profile.head_height)
	# The other fighter backs off to a neutral spot while the count runs.
	var away=(a.pos-b.pos).normalized() if a.pos!=b.pos else a.dir*-1
	var spot=(b.pos+away*3.2).clamp(-Boxer.LIMIT*.9,Boxer.LIMIT*.9)
	var go=(spot-a.pos)
	a.advance(b,{move=go.normalized()*minf(1,go.length()*2)*.7,hand=-1,block=false},now,notify)
	a.footwork(notify)
	a.pose(now,b.profile.head_height)
	if rising:
		if b.kneel<=0:
			b.get_up()
			phase="fight"
			downed=-1
			pop="БОЙ!"
			pop_until=now+.8
			changed.emit()
			event.emit("gong",null,false)
		return
	var n=floori((count_t-.9)/1.0)+1
	if n>counted and n>=1:
		counted=n
		pop=str(n)
		event.emit("beep",null,false)
		if n>=10:
			# Counted out.
			b.floored=false
			b.launch(b.fall_dir,0,0)
			b.vel*=.3
			phase="ko"
			downed=-1
			wait=0.0
			pop="НОКАУТ!"
			cheer=1.5
			changed.emit()
			event.emit("ko",null,true)
			return
	if (b.id==0 and fill>=1) or (b.id==1 and rise_at>0 and counted>=rise_at):
		rising=true
		pop="ВСТАЁТ!"
		cheer=1.2
		event.emit("rise",b,true)
		return
	fill=maxf(0,fill-dt*.1)

func constrain():
	var a=pair[0]
	var b=pair[1]
	var separation=a.profile.body_radius+b.profile.body_radius
	for j in 8:
		var d=a.pos.distance_to(b.pos)
		var dirty=false
		if d<separation:
			var n=a.pos.direction_to(b.pos) if d else a.dir
			var delta=n*(separation-d)*.5
			a.pos-=delta
			b.pos+=delta
			var impulse=minf(0,(b.vel-a.vel).dot(n))*.56
			a.vel+=n*impulse
			b.vel-=n*impulse
			dirty=true
		for p in pair:
			for i in 2:
				if absf(p.pos[i])>Boxer.LIMIT[i]:
					if absf(p.vel[i])>2.2: notify("rope",p,false)
					p.pos[i]=signf(p.pos[i])*Boxer.LIMIT[i]
					p.vel[i]*=-.29
					dirty=true
		if not dirty: break

func simulate(inputs):
	for i in 2: pair[i].advance(pair[1-i],inputs[i],now,notify)
	constrain()
	for a in pair:
		a.footwork(notify)
		a.pose(now,pair[1-a.id].profile.head_height)
	var contacts=[pair[0].check_contact(pair[1]),pair[1].check_contact(pair[0])]
	for i in 2:
		if contacts[i]: pair[i].resolve(pair[1-i],contacts[i],now,notify)

func tick(inputs):
	if phase=="pause": return
	tick_id+=1
	now+=DT
	shake*=.895
	cheer=maxf(0,cheer-DT*.56)
	if freeze>0:
		for i in 2:
			if inputs[i].hand>=0:
				pair[i].queued=inputs[i].hand
				pair[i].until=now+.18
		freeze-=DT
		return
	match phase:
		"intro":
			for a in pair: a.pose(now,pair[1-a.id].profile.head_height)
		"count":
			var prev=ceili(wait)
			wait-=DT
			if wait<=0:
				phase="fight"
				pop="БОЙ!"
				cheer=.92
				event.emit("gong",null,false)
			elif ceili(wait)!=prev:
				pop=str(ceili(wait))
				event.emit("beep",null,false)
		"down":
			knocked(DT)
			for i in 2:
				if inputs[i].hand>=0: mash(i)
		"fight":
			if remaining<59.37 and now>pop_until: pop=""
			remaining=maxf(0,remaining-DT)
			notice-=DT
			if notice<=0: status=""
			simulate(inputs)
			if remaining<=10 and remaining+DT>10: event.emit("endtime",null,false)
			if remaining>12 and now-last_action>9:
				last_action=now
				event.emit("idle",null,false)
			var floored=pair[0] if pair[0].floored else (pair[1] if pair[1].floored else null)
			if floored: start_down(floored)
			elif pair[0].hp<=0 or pair[1].hp<=0:
				phase="ko"
				wait=0.0
				pop="НОКАУТ!"
				status=""
				cheer=1.5
				freeze=.124
				changed.emit()
				event.emit("ko",null,true)
			elif remaining<=0:
				var diff=pair[0].score-pair[1].score
				var best=0 if diff>0 else 1
				if absf(diff)>.001: pair[best].wins+=1
				if round_no==3:
					var d=pair[0].wins-pair[1].wins
					if not d: d=pair[1].received-pair[0].received
					finish(-1 if not d else (0 if d>0 else 1),false)
				else:
					phase="break"
					wait=3.3
					pop="ПЕРЕРЫВ"
					status=("Ничья" if absf(diff)<=.001 else label(best)+" берёт раунд")+"  ·  +24 здоровья"
					changed.emit()
					event.emit("gong",null,false)
					event.emit("bell",null,true)
		"break":
			wait-=DT
			if wait<=0: begin(true)
		"ko":
			wait+=DT
			for a in pair:
				if not a.hp: a.fly(notify)
				else:
					a.attack=-1
					a.guard=0
					a.lean*=.91
					a.pose(now,pair[1-a.id].profile.head_height)
					for i in 2: a.fists[i].y+=Boxer.curve((wait-.32)/.5)*.81
			if wait>(3.35 if pair[0].over or pair[1].over else 2.75):
				finish(-1 if not pair[0].hp and not pair[1].hp else (0 if pair[0].hp else 1),true)