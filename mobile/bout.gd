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
var shake_time=0.0
var shake_peak=0.0
var cheer=0.0
var notice=0.0
var status=""
var pop=""
var winner=-1
var end_t=0.0          # seconds since the final bell: celebration, then the results card
var lap_from=Vector2.ZERO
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
var clinch_ready=0.0
var break_t=0.0
var bell_positions=[Vector2.ZERO,Vector2.ZERO]
var swapped=false
var pop_until=0.0
# Lobby: 0 picking your fighter, 1 picking the opponent, 2 difficulty and start.
var select=0
var demo_clock=0.0
var demo_slot=-1
var slide=0.0   # metres the newly picked fighter still has to slide in from the side
var rng=RandomNumberGenerator.new()

func _init():
	reset()

func label(i):
	if picks[i]==0: return ["ГОРЧИЦА","КЕТЧУП"][i]
	return roster[picks[i]].title.to_upper()

func choose(i,k):
	if phase not in ["intro","end"]: return
	demo_clock=0.0
	picks[i]=posmod(k,roster.size())
	pair[i].profile=roster[picks[i]]
	changed.emit()

# Easter egg: the chef peeks in from the bottom-right corner when a fighter lands his own signature combo twice in a row.
var cameo=-100.0
var foul_pending=-1
var foul_victim=-1
var foul_t=0.0
var dq=false

func reset(recover=false):
	foul_pending=-1
	if not recover:
		dq=false
		cameo=-100.0
	demo_slot=-1
	slide=0.0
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
	shake_time=0.0
	shake_peak=0.0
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
	elif phase in ["count","fight","break","ko","down","foul"]:
		prior=phase
		phase="pause"
		changed.emit()

func finish(i,ko):
	winner=i
	knockout=ko
	phase="end"
	end_t=0.0
	cheer=1.0
	for a in pair:
		if a.hp>0: a.cancel_hands()
		a.stagger=0.0
		a.deny=0.0
		a.groin=0.0
		a.bounce=0.0
		a.glove_up=0.0
		a.foul_hard=false
		if a.hp>0: a.kneel=0.0   # a disqualification can come while the victim is still down on a knee
	if i>=0: lap_from=pair[i].pos
	status=""
	pop=""
	changed.emit()
	event.emit("gong",null,false)
	event.emit("draw" if i<0 else "win"+str(i),null,true)

func notify(kind,b,strong):
	match kind:
		"swing":
			# Letting the super hook go jolts the camera, hit or miss.
			if b.charged_attack:
				shake=.18
				shake_peak=.18
				shake_time=.6
		"charged":
			if b.id==0:
				pop="ГОТОВ!"
				pop_until=now+.6
		"charge_lost":
			if b.id==0:
				pop="ЗАМАХ СБИТ!"
				pop_until=now+.9
		"rope": cheer=.67
		"cameo": cameo=now
		"foul": foul_pending=b.id
		"shove":
			shake=maxf(shake,.05)
			status="ТОЛЧОК"
			notice=.5
			last_action=now
		"block":
			shake=.026
			freeze=.029
			if pair[1-b.id].charged_attack:
				# A super hook on the gloves still shakes the arena: a touch lighter than a clean hit.
				shake=.32
				shake_peak=.32
				shake_time=1.0
				freeze=.08
			status="ЗАЩИТА ПРОБИТА" if b.broken else ("ТОЧНЫЙ БЛОК" if strong else "БЛОК")
			notice=.46
			last_action=now
		"hit":
			var a=pair[1-b.id]
			var impact=clampf(b.impact/1.5,0.0,1.0)
			if a.charged_attack:
				# A hard jolt that dies away fast, not a long wobble.
				shake=.4
				shake_peak=.4
				shake_time=1.0
				# A heavy hit-stop sells the weight of the blow.
				freeze=.11
				pop="СУПЕРУДАР!"
				pop_until=now+.9
			else:
				shake=maxf(shake,.035+impact*(.09 if strong else .045))
				freeze=.008+impact*(.016 if strong else .006)
			cheer=1.0
			status="ХУК СБОКУ" if b.flank else ["ЛЕВЫЙ ПРЯМОЙ","ПРАВЫЙ ХУК","АППЕРКОТ"][b.strike]
			if a.low_attack: status=["ПРЯМОЙ В КОРПУС","ХУК В КОРПУС","АППЕРКОТ В КОРПУС"][b.strike]
			if a.combo_name: status=a.combo_name+"!"
			if a.combo>1: status+="   КОМБО ×"+str(a.combo)
			notice=.59
			last_action=now
		"clear":
			pop="ЗА КАНАТЫ!"
			cheer=1.6
		"land":
			shake=.12*b.landing_energy if b.knockdown_fall else .136
			cheer=1.65
	event.emit(kind,b,strong)

# Before the bell they stand face to face, touch gloves, then back off to their marks
# (the camera eases out with them).
func gloves_touch():
	var t=3.0-wait
	var apart=Boxer.curve((t-1.05)/1.65)
	# Close, but bodies, hats and gloves stay clear of each other: only the gloves meet.
	var close=pair[0].profile.body_radius+pair[1].profile.body_radius+.62
	var half=lerpf(close*.5,1.65,apart)
	# A small wind-up (gloves drawn back), then a quick punch-in to meet in the middle.
	var back=Boxer.curve((t-.12)/.26)*(1-Boxer.curve((t-.42)/.07))
	var touch=Boxer.drive_curve((t-.42)/.11)*(1-Boxer.curve((t-.88)/.3))
	if t-DT<.53 and t>=.53: event.emit("clinch",null,false)   # the tap of the gloves
	for a in pair:
		var target=-a.dir*half
		a.vel=(target-a.pos)/DT if t>DT else Vector2.ZERO
		a.pos=target
		a.touch_w=touch
		a.touch_back=back
		a.touch_front=close*.5-a.profile.glove_radius*1.02   # a touch past contact: the pads press together
		a.gait=lerpf(a.gait,Boxer.sat(a.vel.length()/2.45),DT*16)
		a.walk+=DT*(2+a.vel.length()*4.3)
		a.footwork(notify)
		a.pose(now,pair[1-a.id].profile.head_height)
	if wait<=0:
		for a in pair:
			a.vel=Vector2.ZERO
			a.touch_w=0.0
			a.touch_back=0.0

# After the final bell. The winner punches a glove up, jogs half a lap round the back of the
# ring, stops facing the crowd and bows, then goes back to celebrating. The loser sinks to one
# knee, a glove propped on the canvas, head hanging and shaking. A knocked-out loser stays down.
const LAP=Vector2(3.0,1.5)
const CARD_AT=5.0   # the results card starts fading in
func celebrate():
	var t=end_t
	for a in pair:
		if a.hp<=0: continue
		var other=pair[1-a.id]
		a.attack=-1
		a.guard=move_toward(a.guard,0,DT*4)
		a.vel=Vector2.ZERO
		if winner<0:
			a.pose(now,other.profile.head_height)
			continue
		if a.id!=winner:
			a.defeat=Boxer.curve((t-.15)/.9)
			# Turned three-quarters to the camera so the kneel reads.
			var side=Vector2(-signf(a.pos.x if a.pos.x else 1.0)*.75,1).normalized()
			a.dir=a.dir.rotated(clampf(a.dir.angle_to(side),-2.5*DT,2.5*DT))
			a.kneel=a.defeat
			a.footwork(notify)
			a.pose(now,other.profile.head_height)
			continue
		# Half a lap round the back of the ring (away from the camera, so the loser stays in view).
		var a0=atan2(lap_from.y/LAP.y,lap_from.x/LAP.x)
		var turn=-PI if cos(a0)>0 else PI
		var lap=Boxer.curve((t-.55)/2.9)
		var angle=a0+turn*lap
		var on_lap=Vector2(cos(angle)*LAP.x,sin(angle)*LAP.y)
		var goal=lap_from.lerp(on_lap,Boxer.curve((t-.55)/.5))
		# Never through the kneeling loser.
		var clear=a.profile.body_radius+other.profile.body_radius+.25
		if goal.distance_to(other.pos)<clear: goal=other.pos+(goal-other.pos).normalized()*clear
		goal=goal.clamp(-Boxer.LIMIT,Boxer.LIMIT)
		a.vel=(goal-a.pos)/DT
		a.pos=goal
		# Faces where he runs, then turns to the crowd (the camera) to bow.
		var face=Vector2(-signf(a.pos.x if a.pos.x else 1.0)*.75,1).normalized() if t>3.3 or a.vel.length()<.3 else a.vel.normalized()
		a.dir=a.dir.rotated(clampf(a.dir.angle_to(face),-6*DT,6*DT))
		a.bow_w=Boxer.curve((t-3.6)/.35)*(1-Boxer.curve((t-4.45)/.4))
		a.victory=Boxer.curve(t/.4)*(1-Boxer.curve((t-3.45)/.2))+Boxer.curve((t-4.75)/.35)
		a.victory=minf(1,a.victory)
		# Little hops of joy whenever he is not running or bowing.
		var hop=(1-Boxer.curve((t-.5)/.2))+Boxer.curve((t-4.8)/.3)
		a.bounce=.06*minf(1,hop)*absf(sin(t*7.5))
		a.gait=lerpf(a.gait,Boxer.sat(a.vel.length()/2.45),DT*16)
		a.walk+=DT*(2+a.vel.length()*4.3)
		a.footwork(notify)
		a.pose(now,other.profile.head_height)

func card_alpha():
	if phase!="end": return 1.0
	return Boxer.curve((end_t-(1.2 if winner<0 else CARD_AT))/.9)

# Low blow: gong, the clock stops, the offender is sent off to a neutral distance while the
# victim doubles over, hops it off on his heels, then raises a glove; gong again and they go on.
# First foul a warning, the second one disqualifies.
const FOUL_TIME=5.3
const FOUL_TIME_HARD=7.4   # a low blow with the right: down on a knee, then squats
func start_foul(v):
	var o=pair[1-v.id]
	foul_pending=-1
	o.fouls+=1
	for a in pair:
		a.cancel_hands()
		a.clinch_t=-1.0
		a.clinch_role=0
	phase="foul"
	foul_victim=v.id
	foul_t=0.0
	pop="ФОЛ!"
	cheer=1.3
	freeze=.06
	shake=maxf(shake,.08)
	var who=label(o.id)
	if o.fouls==1: status="Удар ниже пояса  ·  предупреждение: "+who
	else: status="Второй удар ниже пояса  ·  дисквалификация: "+who
	notice=FOUL_TIME_HARD if v.foul_hard else FOUL_TIME
	last_action=now
	changed.emit()
	event.emit("gong",null,false)
	event.emit("foul",v,true)

func foul_tick():
	foul_t+=DT
	var v=pair[foul_victim]
	var o=pair[1-foul_victim]
	var hard=v.foul_hard
	var t=foul_t
	if hard:
		# With the right: doubled over, he sinks to one knee clutching himself and rocks there;
		# gets up slowly, does two deep squats to shake it off, then raises his glove.
		v.groin=1.15*Boxer.curve(t/.2)*(1-Boxer.curve((t-3.3)/.5))
		v.kneel=Boxer.curve((t-.35)/.45)*(1-Boxer.curve((t-3.1)/.7))
		var sq=t-3.95
		v.bounce=-.3*pow(sin(PI*sq/.85),2) if sq>0 and sq<1.7 else 0.0
		v.glove_up=Boxer.curve((t-5.85)/.35)*(1-Boxer.curve((t-FOUL_TIME_HARD+.15)/.15))
		o.deny=Boxer.curve((t-.5)/.35)*(1-Boxer.curve((t-6.1)/.5))
	else:
		v.groin=Boxer.curve(t/.22)*(1-.6*Boxer.curve((t-3.0)/1.3))*(1-Boxer.curve((t-4.2)/.6))
		v.bounce=.06*absf(sin(t*9.5))*Boxer.curve((t-3.0)/.3)*(1-Boxer.curve((t-4.1)/.3))
		v.glove_up=Boxer.curve((t-4.35)/.35)*(1-Boxer.curve((t-FOUL_TIME+.15)/.15))
		o.deny=Boxer.curve((t-.5)/.35)*(1-Boxer.curve((t-4.6)/.5))
	# Off he strolls round the ring, keeping his distance, as if nothing had happened.
	var away=o.pos-v.pos
	var step=away.normalized()*.8 if away.length()<2.6 else away.normalized().orthogonal()*.42*signf(sin(t*.9+1.0))
	var idle={move=Vector2.ZERO,hand=-1,block=false}
	var inputs=[idle,idle]
	inputs[o.id]={move=step,hand=-1,block=false}
	simulate(inputs)
	if o.fouls>=2 and t>2.2:
		dq=true
		finish(v.id,false)
		return
	if t>=(FOUL_TIME_HARD if hard else FOUL_TIME):
		v.foul_hard=false
		v.kneel=0.0
		v.groin=0.0
		v.bounce=0.0
		v.glove_up=0.0
		o.deny=0.0
		phase="fight"
		pop="БОЙ!"
		pop_until=now+.8
		cheer=.9
		status=""
		changed.emit()
		event.emit("gong",null,false)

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
	freeze=.055
	# The bot gets up from the first knockdown, and from the second most of the time.
	rise_at=-1
	if b.id==1:
		if b.knockdowns==1: rise_at=rng.randi_range(4,7)
		elif rng.randf()<.6: rise_at=rng.randi_range(6,9)
	changed.emit()
	event.emit("knockdown",b,true)

func knocked(dt,inputs):
	var b=pair[downed]
	var a=pair[1-downed]
	count_t+=dt
	b.attack=-1
	b.guard=0
	b.hang=0
	if b.knockdown_fall:
		if rising:
			b.recovery=minf(1.0,b.recovery+dt/1.55)
			if b.rope_down:
				b.rope_load=1-Boxer.curve((b.recovery-.32)/.44)
			else:
				b.fall_pose=1.0-Boxer.curve((b.recovery-.18)/.4)
				b.kneel=Boxer.curve((b.recovery-.19)/.39)*(1-Boxer.curve((b.recovery-.68)/.32))
		else:
			b.settle(dt,notify)
	else:
		b.kneel=move_toward(b.kneel,0.0 if rising else 1.0,dt*(1.4 if rising else 2.2))
	if rising:
		var stride=b.dir*.292+b.dir.orthogonal()*.2
		for j in 2:
			if b.rope_down: continue
			b.feet[j]=b.feet[j].lerp(Boxer.xyz(b.pos+stride*(2*j-1),0),dt*10)
		b.rock_turn=0
		b.slip=b.slip.move_toward(Vector2.ZERO,dt*2)
		b.lean=move_toward(b.lean,0,dt*2)
		b.tilt=move_toward(b.tilt,0,dt*2)
		b.pose(now,a.profile.head_height)
	# The other fighter backs off to a neutral spot while the count runs.
	var away=(a.pos-b.pos).normalized() if a.pos!=b.pos else a.dir*-1
	var spot=(b.pos+away*3.2).clamp(-Boxer.LIMIT*.9,Boxer.LIMIT*.9)
	var go=(spot-a.pos)
	var command=inputs[a.id]
	var auto_move=go.normalized()*minf(1,go.length()*2)*.7
	var move=command.move if a.id==0 and command.move.length()>.05 else auto_move
	var hand=command.hand if a.id==0 else -1
	var blocking=command.block if a.id==0 else false
	a.advance(b,{move=move,hand=hand,block=blocking},now,notify)
	# Reserve the space between heels and head until the count ends.
	var extent=b.fall_pose if b.knockdown_fall and not b.rope_down else 0.0
	var nearest=b.pos
	if extent>0:
		nearest=Geometry2D.get_closest_point_to_segment(a.pos,b.pos-b.fall_dir*.52*extent,b.pos+b.fall_dir*1.72*extent)
	var clear=a.profile.body_radius+b.profile.body_radius+.09
	var outward=nearest.direction_to(a.pos)
	if outward==Vector2.ZERO: outward=away
	if a.pos.distance_to(nearest)<clear:
		a.pos=nearest+outward*clear
		a.vel-=outward*minf(0,a.vel.dot(outward))
	a.pos=a.pos.clamp(-Boxer.LIMIT,Boxer.LIMIT)
	a.footwork(notify)
	a.pose(now,b.profile.head_height)
	if rising:
		if (b.knockdown_fall and b.recovery>=1.0) or (not b.knockdown_fall and b.kneel<=0):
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
			b.countout_fall()
			downed=-1
			cheer=1.5
			b.hp=0.0
			phase="ko"
			wait=0.0
			pop="НОКАУТ!"
			freeze=.08
			changed.emit()
			event.emit("ko",b,true)
			return
	if b.knockdown_fall and not b.landed: return
	if (b.id==0 and fill>=1) or (b.id==1 and rise_at>0 and counted>=rise_at):
		rising=true
		b.recovery=0.0
		pop="ВСТАЁТ!"
		cheer=1.2
		event.emit("rise",b,true)
		return
	fill=maxf(0,fill-dt*.1)

func begin_walkoff():
	swapped=pair[0].pos.x>pair[1].pos.x
	for a in pair:
		bell_positions[a.id]=a.pos
		a.cancel_hands()
		a.break_pose=0
		a.clinch_t=-1
		a.clinch_role=0
		a.rock_left=0
		a.hang=0
		a.daze=0
		a.guard=0
		a.vel=Vector2.ZERO

func walkoff():
	var a=pair[0]
	var b=pair[1]
	var radius=maxf(1.03,(a.profile.body_radius+b.profile.body_radius)*.5+.18)
	var lane=Vector2.LEFT if swapped else Vector2.RIGHT
	var arrive=Boxer.curve(break_t/2.1)
	var left=bell_positions[0].lerp(-lane*radius,arrive)
	var right=bell_positions[1].lerp(lane*radius,arrive)
	var half=(right-left)*.5
	var mid=(left+right)*.5
	if break_t>=2.75:
		# If the fighters changed sides, orbit the touch point before separating.
		var turn=Boxer.curve((break_t-2.75)/1.5) if swapped else 1.0
		var depart=Boxer.curve((break_t-(4.25 if swapped else 2.75))/1.66)
		half=Vector2.from_angle(PI*(1-turn))*lerpf(radius,3.28,depart)
	var clearance=minf(radius,(a.profile.body_radius+b.profile.body_radius)*.5+.03+.16*Boxer.curve(break_t/.38))
	if half.length()<clearance:
		half=(half.normalized() if half.length_squared()>.00001 else lane)*clearance
	var room=(Boxer.LIMIT-half.abs()).max(Vector2.ZERO)
	mid=mid.clamp(-room,room)
	var touch=Boxer.curve((break_t-2.10)/.22)*(1-Boxer.curve((break_t-2.45)/.24))
	for p in pair:
		var sign_side=1-2*p.id
		var goal=mid-half*sign_side
		p.vel=(goal-p.pos)/DT
		p.pos=goal
		var toward=half.normalized()*sign_side
		p.dir=p.dir.rotated(clampf(p.dir.angle_to(toward),-7*DT,7*DT))
		p.break_pose=touch
		p.hang_w=move_toward(p.hang_w,0,DT*5)
		p.slip=p.slip.move_toward(Vector2.ZERO,DT*2)
		p.lean=move_toward(p.lean,0,DT*2)
		p.tilt=move_toward(p.tilt,0,DT*2)
		p.gait=Boxer.sat(p.vel.length()/2.45)
		p.walk+=DT*(2+p.vel.length()*4.3)
		p.footwork(notify)
		p.pose(now,pair[1-p.id].profile.head_height)
		p.separate_limbs(mid,toward,touch)

func constrain():
	var a=pair[0]
	var b=pair[1]
	var separation=a.profile.body_radius+b.profile.body_radius
	var gap=a.pos.distance_to(b.pos)
	var axis=a.pos.direction_to(b.pos) if gap>.0001 else a.dir
	var closing=(a.vel-b.vel).dot(axis)
	if not a.rock_left and not b.rock_left and now>=clinch_ready and gap<=separation+.045 and closing>.18 and a.attack<0 and b.attack<0 and a.hang<=0 and b.hang<=0:
		start_clinch(a,b,axis)
	for j in 8:
		var d=a.pos.distance_to(b.pos)
		var dirty=false
		# Give the procedural arms and gloves a little extra room during the shove.
		# The old body-only radius let the rendered forearms overlap in a clinch.
		var safe_gap=separation+.06
		var shove_t=maxf(a.clinch_t,b.clinch_t)
		if shove_t>=0:
			safe_gap+=.26*Boxer.drive_curve(shove_t/.16)*(1-Boxer.curve((shove_t-.28)/.2))
		if d<safe_gap:
			var n=a.pos.direction_to(b.pos) if d else a.dir
			var delta=n*(safe_gap-d)*.5
			if a.rock_left: b.pos+=2*delta
			elif b.rock_left: a.pos-=2*delta
			else:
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

func start_clinch(a,b,axis):
	# Better stamina and strength decide who gets the brief two-handed shove.
	var score_a=a.energy+a.profile.power*18.0
	var score_b=b.energy+b.profile.power*18.0
	var pusher=a if score_a>=score_b else b
	var pushed=b if pusher==a else a
	var away=axis if pusher==a else -axis
	pusher.clinch_t=0.0
	pusher.clinch_role=1
	pushed.clinch_t=0.0
	pushed.clinch_role=-1
	pusher.energy=maxf(0,pusher.energy-1.6)
	pushed.energy=maxf(0,pushed.energy-2.2)
	pusher.push_axis=-away*.8
	pushed.push_axis=away*2.7
	clinch_ready=now+.9
	shake=maxf(shake,.035)
	event.emit("clinch",pushed,true)

func simulate(inputs):
	for i in 2: pair[i].advance(pair[1-i],inputs[i],now,notify)
	constrain()
	for a in pair:
		a.footwork(notify)
		var other=pair[1-a.id]
		var normal=Boxer.xyz(a.pos.direction_to(other.pos),0)
		var mid=Boxer.xyz((a.pos+other.pos)*.5,0)
		for j in 2:
			a.feet[j]-=normal*maxf(0,(a.feet[j]-mid).dot(normal)+.31)
		a.pose(now,other.profile.head_height)
	var contacts=[pair[0].check_contact(pair[1]),pair[1].check_contact(pair[0])]
	for i in 2:
		if contacts[i]: pair[i].resolve(pair[1-i],contacts[i],now,notify)

func tick(inputs):
	if phase=="pause": return
	tick_id+=1
	now+=DT
	if shake_time>0.0:
		shake_time=maxf(0.0,shake_time-DT/.42)
		shake=shake_peak*shake_time*shake_time
	else:
		shake*=.895
	cheer=maxf(0,cheer-DT*.56)
	if freeze>0:
		for i in 2:
			if pair[i].rock_left>0: continue
			if inputs[i].get("release_right",false) and pair[i].charging_right:
				pair[i].release_charge(now)
			elif inputs[i].hand>=0 and not (inputs[i].get("release_right",false) and pair[i].charge_broken):
				pair[i].queued=inputs[i].hand
				pair[i].queued_charge=false
				pair[i].until=now+.18
		freeze-=DT
		return
	match phase:
		"intro":
			if demo_slot!=select:
				demo_slot=select
				demo_clock=0.0
				slide=0.0
			demo_clock=fmod(demo_clock+DT,Boxer.SHOW_PERIOD)
			slide-=slide*(1-exp(-DT*11))
			for a in pair:
				a.pos.x=-a.dir.x*2.83+(slide if a.id==select else 0.0)
				a.showcase(demo_clock if a.id==select else 0.0)
				a.pose(now,pair[1-a.id].profile.head_height)
		"count":
			var prev=ceili(wait)
			wait-=DT
			gloves_touch()
			if wait<=0:
				phase="fight"
				pop="БОЙ!"
				cheer=.92
				event.emit("gong",null,false)
			elif ceili(wait)!=prev:
				pop=str(ceili(wait))
				event.emit("beep",null,false)
		"down":
			knocked(DT,inputs)
			for i in 2:
				if inputs[i].hand>=0: mash(i)
		"fight":
			if remaining<59.37 and now>pop_until: pop=""
			remaining=maxf(0,remaining-DT)
			notice-=DT
			if notice<=0: status=""
			simulate(inputs)
			if foul_pending>=0:
				start_foul(pair[foul_pending])
				return
			if remaining<=10 and remaining+DT>10: event.emit("endtime",null,false)
			if remaining>12 and now-last_action>9:
				last_action=now
				event.emit("idle",null,false)
			var floored=pair[0] if pair[0].floored else (pair[1] if pair[1].floored else null)
			if floored: start_down(floored)
			elif pair[0].hp<=0 or pair[1].hp<=0:
				status=""
				cheer=1.5
				phase="ko"
				wait=0.0
				pop="НОКАУТ!"
				freeze=.055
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
					wait=6.5
					break_t=0.0
					begin_walkoff()
					pop="ПЕРЕРЫВ"
					status=("Ничья" if absf(diff)<=.001 else label(best)+" берёт раунд")+"  ·  +24 здоровья"
					changed.emit()
					event.emit("gong",null,false)
					event.emit("bell",null,true)
		"foul":
			foul_tick()
		"end":
			end_t+=DT
			celebrate()
		"break":
			wait-=DT
			break_t+=DT
			walkoff()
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
