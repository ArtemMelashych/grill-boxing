extends RefCounted

const Boxer=preload("res://boxer.gd")
const Profile=preload("res://profile.gd")
const DT=Boxer.DT
signal event(kind,boxer,strong)
signal changed
var roster=[Profile.original(0),Profile.original(1),Profile.original(2),Profile.original(3),Profile.original(4)]
var picks=[0,0]
var pair=[]
var phase="intro"
var preview_shop=false
var photo_pose=-1      # the showroom fighter's photo pose (Boxer.POSES), -1 none
var inspection=0.0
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
var online=false
var rng=RandomNumberGenerator.new()

func _init():
	reset()

var custom=[null,null]   # trained or career profiles that replace the roster's for this bout
func profile_of(i):
	return custom[i] if custom[i] else roster[picks[i]]
var names=["",""]   # a career opponent's ring name, shown instead of the fighter's
func label(i):
	if names[i]!="": return names[i]
	if picks[i]==0: return ["ГОРЧИЦА","КЕТЧУП"][i]
	return roster[picks[i]].title.to_upper()

func choose(i,k):
	if phase not in ["intro","end"]: return
	demo_clock=0.0
	picks[i]=posmod(k,roster.size())
	custom[i]=null   # a new pick drops the trained copy of the old one
	pair[i].profile=roster[picks[i]]
	changed.emit()

# Easter egg: the chef peeks in from the bottom-right corner when a fighter lands his own signature combo twice in a row.
var cameo=-100.0
var foul_pending=-1
# Sick from a run of lefts: who, how long it has run, when the referee decided and what.
const SICK_HEAVES=[2.95,3.7,4.5,5.35,6.1,6.85]
var sick_pending=-1
var whirl_pending=-1
var whirl_by=-1
var whirl_t=0.0
var whirl_from=Vector2.ZERO
var whirl_to=Vector2.ZERO
var whirl_n=Vector2.ZERO
var whirl_angle0=0.0
var whirl_angle1=0.0
var whirl_dist0=0.0
var whirl_hit=false
var whirl_banged=false
var whirl_loops=0
var whirl_back=Vector2.ZERO
var whirl_vel=Vector2.ZERO   # his flight: thrown off his feet, dragged down, caught by the ropes
var whirl_air=0.0
var whirl_up=0.0
var whirl_spin=0.0
var whirl_o0=Vector2.ZERO
var whirl_o1=Vector2.ZERO   # the striker shuffles in so the man he swings round stays inside the ropes
var sick_victim=-1
var sick_t=0.0
var sick_decide=-1.0
var sick_stop=false
var sick_lift=-1.0
var sick_lean=-1.0          # when he got to the ropes and bent over (sick_t)
var sick_rope=Vector2.ZERO  # outward normal of the ropes he backs into
var sick_at=Vector2.ZERO    # where he stands to lean on them
var sick_t2=-100.0          # time since he bent over, offset so the old timeline holds
var foul_victim=-1
var foul_t=0.0
var dq=false
var referee_x=0.0
var referee_z=-1.65
var referee_speed=0.0
var referee_enabled=false
var ref_pushing=false   # referee has both hands on the standing fighter, walking him back
var separated=false     # the standing fighter has been moved off the man who is down
var ref_was_pushing=false
var push_time=0.0
var push_spot=Vector2.INF
var ref_side=0          # which way round the man who is down the referee walks: -1 or 1, 0 when the way is clear

func move_referee():
	var current=Vector2(referee_x,referee_z)
	if phase=="sick":
		# In front of the sick man; once he has stopped it, over beside the winner.
		var v=pair[sick_victim]
		var o=pair[1-sick_victim]
		var lifting=sick_stop and sick_decide>=0 and sick_t2>sick_decide+1.1
		var goal=lift_spot(o,v) if lifting else sick_spot(v)
		var next=current.move_toward(goal,DT*3.4)
		# Never through either of them: round the folded-over man's whole front.
		var closest=Geometry2D.get_closest_point_to_segment(next,v.pos,v.pos+v.dir*.85*v.sick)
		var off=next-closest
		var keep=v.profile.body_radius+REF_BODY+.04   # a little over: he moves after the referee each tick
		if off.length()<keep: next=closest+(off.normalized() if off.length()>.001 else Vector2.UP)*keep
		next=keep_off(next,o,o.profile.body_radius+(REF_BODY if lifting else .9))
		next=next.clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))
		referee_speed=current.distance_to(next)/DT
		referee_x=next.x
		referee_z=next.y
		return
	if phase=="whirl":
		# Well clear of the windmill and of the flight line: behind the striker, off to the far side.
		var o=pair[whirl_by]
		var v=pair[1-whirl_by]
		var axis=o.pos.direction_to(v.pos)
		var across=axis.orthogonal()
		if across.y>0: across=-across
		var goal=(o.pos-axis*2.0+across*1.0).clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))
		var next=current.move_toward(goal,DT*3.6)
		for p in pair: next=keep_off(next,p,p.profile.body_radius+REF_BODY+.1)
		next=next.clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))
		referee_speed=current.distance_to(next)/DT
		referee_x=next.x
		referee_z=next.y
		return
	# Before the bell: behind the two fighters, in the middle, facing the camera.
	if phase=="count":
		var spot=Vector2((pair[0].pos.x+pair[1].pos.x)*.5,-1.65)
		var step=current.move_toward(spot,DT*2.0)
		referee_speed=current.distance_to(step)/DT
		referee_x=step.x
		referee_z=step.y
		return
	# A man down: hurry over and kneel beside him to count.
	var fallen=null
	if phase=="down" and downed>=0: fallen=pair[downed]
	elif phase=="ko":
		for p in pair:
			if p.hp<=0: fallen=p
	if fallen:
		var standing=pair[1-fallen.id]
		var spot=referee_spot(fallen)
		var pushing=phase=="down" and not separated and not (not referee_enabled)
		if pushing:
			# Step in chest to chest with the standing man, between him and the one who is down.
			var toward=(standing.pos-fallen.pos).normalized() if standing.pos!=fallen.pos else -fallen.dir
			spot=standing.pos-toward*(standing.profile.body_radius+.68)
		# New goal, new way round.
		if pushing!=ref_was_pushing: ref_side=0
		ref_was_pushing=pushing
		# Hands on him once he is close enough to reach.
		ref_pushing=pushing and current.distance_to(standing.pos)<standing.profile.body_radius+1.0
		# He always comes in from the front of the man who is down, never over or behind him:
		# from behind, first round to his side, then to his front, then on to his goal.
		var target=spot
		var round_r=fallen.profile.body_radius+.75
		var front=fallen.dir.normalized() if fallen.dir.length()>.01 else Vector2.RIGHT
		var rel=current-fallen.pos
		var ahead=rel.dot(front)
		var blocked=Geometry2D.get_closest_point_to_segment(fallen.pos,current,spot).distance_to(fallen.pos)<round_r
		# Behind him: out to his side first. Beside or in front: straight on, sliding round his front.
		if ahead<-.1*rel.length() and current.distance_to(spot)>.3 and blocked:
			if ref_side==0: ref_side=1 if rel.dot(front.orthogonal())>=0 else -1
			target=fallen.pos+front.orthogonal()*ref_side*(round_r+.3)+front*.6
			target=target.clamp(Vector2(-3.55,-1.62),Vector2(3.55,1.35))
		else:
			ref_side=0
		var step=current.move_toward(target,DT*3.4)
		# Never through the man on the canvas: keep off his whole body, not just his centre.
		# On one knee he leans out over his front foot, so that counts as body too.
		var lying_to=body_end(fallen) if fallen_lying(fallen) and fallen.fall_dir.length()>.01 else fallen.pos+front*.45*fallen.kneel
		var closest=Geometry2D.get_closest_point_to_segment(step,fallen.pos,lying_to)
		var off=step-closest
		var clear=fallen.profile.body_radius+.72
		if off.length()<clear: step=closest+(off.normalized() if off.length()>.001 else Vector2.UP)*clear
		var keep=standing.profile.body_radius+(.7 if pushing else 1.25)
		var away=step-standing.pos
		if away.length()<keep: step=standing.pos+(away.normalized() if away.length()>.001 else Vector2.UP)*keep
		step=step.clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))
		referee_speed=current.distance_to(step)/DT
		referee_x=step.x
		referee_z=step.y
		return
	# Monitor a rope flurry from beside the line of attack, never across it.
	var flurry=rope_flurry()
	var middle=(pair[0].pos+pair[1].pos)*.5
	var goal=current
	var best=INF
	for i in 20:
		var angle=TAU*i/20.0
		var candidate=(middle+Vector2(cos(angle),sin(angle))*1.85).clamp(Vector2(-3.5,-1.7),Vector2(3.5,1.3))
		if flurry:
			var closest=Geometry2D.get_closest_point_to_segment(candidate,pair[0].pos,pair[1].pos)
			if closest.distance_to(candidate)<1.44: continue
		var safe=true
		for fighter in pair:
			if keep_off(candidate,fighter,fighter.profile.body_radius+1.12)!=candidate: safe=false
		var score=candidate.distance_to(current)+maxf(0,candidate.y-middle.y)*1.5
		if safe and score<best:
			best=score
			goal=candidate
	var next=current.move_toward(goal,DT*(3.8 if flurry else 2.35))
	for fighter in pair:
		# A knocked-out man still lies there after the bout: keep off all of him.
		next=keep_off(next,fighter,fighter.profile.body_radius+(.72 if fallen_lying(fighter) else 1.12))
	next=next.clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))
	referee_speed=current.distance_to(next)/DT
	referee_x=next.x
	referee_z=next.y

# Where he counts: at the feet of a man lying on the canvas, in front of one down on a knee.
# If that spot is off the canvas or too close to the other fighter, he swings round a little.
const REF_COUNT_GAP=1.85
func fallen_lying(fallen): return fallen.knockdown_fall or fallen.hp<=0 or fallen.face_down
# The far end of a man's body on the canvas: his head lies along the fall on his back,
# against it when he toppled forward from the knee. Standing, just his own spot.
func body_end(b):
	if not fallen_lying(b) or b.fall_dir.length()<.01: return b.pos
	return b.pos+b.fall_dir.normalized()*(-1.35 if b.face_down else 1.55)
# Push a point off a fighter's whole body (a capsule from his feet to his head when he lies).
func keep_off(point,b,clear):
	var closest=Geometry2D.get_closest_point_to_segment(point,b.pos,body_end(b))
	var off=point-closest
	if off.length()>=clear: return point
	return closest+(off.normalized() if off.length()>.001 else Vector2.UP)*clear
func referee_spot(fallen):
	var other=pair[1-fallen.id]
	var along=fallen.fall_dir.normalized() if fallen.fall_dir.length()>.01 else -fallen.dir
	var base=-along if fallen_lying(fallen) else fallen.dir
	var room=Vector2(3.65,1.45)
	for turn in [0.0,.45,-.45,.9,-.9,1.4,-1.4]:
		var spot=fallen.pos+base.rotated(turn)*(REF_COUNT_GAP if fallen_lying(fallen) else 2.2)
		if absf(spot.x)>3.65 or spot.y<-1.72 or spot.y>1.45: continue
		if spot.distance_to(other.pos)<other.profile.body_radius+1.25: continue
		return spot
	return (fallen.pos+base*(REF_COUNT_GAP if fallen_lying(fallen) else 2.2)).clamp(Vector2(-3.65,-1.72),room)

# Reserve space for both fighters along the referee's lane by the back ropes.
func referee_clearance(clearance):
	var candidates=[clampf(referee_x,-3.65,3.65),-3.65,3.65]
	var blocked=[]
	for fighter in pair:
		var radius=clearance+fighter.profile.body_radius
		var dz=absf(fighter.pos.y+1.65)
		if dz>=radius: continue
		var half=sqrt(radius*radius-dz*dz)
		var span=Vector2(fighter.pos.x-half,fighter.pos.x+half)
		blocked.append(span)
		candidates.append(span.x)
		candidates.append(span.y)
	var best=referee_x
	var distance=INF
	for x in candidates:
		if absf(x)>3.65: continue
		var valid=true
		for span in blocked:
			if x>span.x+.0001 and x<span.y-.0001: valid=false
		if valid and absf(x-referee_x)<distance:
			best=x
			distance=absf(x-referee_x)
	return best

func reset(recover=false):
	preview_shop=false
	foul_pending=-1
	sick_pending=-1
	whirl_pending=-1
	if not recover:
		dq=false
		cameo=-100.0
	demo_slot=-1
	slide=0.0
	var old=pair
	pair=[]
	for i in 2:
		var a=Boxer.new(i,profile_of(i),old[i] if recover else null)
		if phase=="intro":
			a.pos.x=-a.dir.x*2.83
			for f in 2: a.feet[f].x=a.pos.x+(2*f-1)*a.dir.x*.33
		a.combat_rng=rng
		pair.append(a)
	remaining=60.0
	referee_x=0.0
	referee_z=-1.65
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
	elif phase in ["count","fight","break","ko","down","foul","sick","whirl"]:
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
		if not (dq and a.id==i):
			a.groin=0.0
			a.foul_hard=false
			if a.hp>0: a.kneel=0.0
		a.bounce=0.0
		a.glove_up=0.0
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
		"sick": sick_pending=b.id
		"whirl": whirl_pending=b.id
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
		if dq and a.id==winner:
			# Recover where the referee stopped the bout.
			var recovery=Boxer.curve((t-.45)/1.85)
			a.groin=(1.15 if a.foul_hard else 1.0)*(1-recovery)
			a.kneel=(1-recovery) if a.foul_hard else 0.0
			a.gait=0.0
			a.glove_up=Boxer.curve((t-2.5)/.65)*.75
			a.footwork(notify)
			a.pose(now,other.profile.head_height)
			continue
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
		# He stays where he is: glove up, turning from one side of the crowd to the other,
		# waving it overhead.
		var goal=a.pos
		# Never through the loser, kneeling or flat out (his whole length when he lies).
		goal=keep_off(goal,other,a.profile.body_radius+other.profile.body_radius+.25)
		# ...nor through the referee.
		var ref=Vector2(referee_x,referee_z)
		var ref_clear=a.profile.body_radius+.45
		if goal.distance_to(ref)<ref_clear: goal=ref+((goal-ref).normalized() if goal!=ref else Vector2.DOWN)*ref_clear
		goal=goal.clamp(-Boxer.LIMIT,Boxer.LIMIT)
		a.vel=(goal-a.pos)/DT
		a.pos=goal
		var face=Vector2(0,1).rotated(.75*sin(maxf(0.0,t-.5)*1.15))
		a.dir=a.dir.rotated(clampf(a.dir.angle_to(face),-2.5*DT,2.5*DT))
		a.bow_w=0.0
		a.victory=Boxer.curve(t/.4)
		a.bounce=0.0
		a.gait=lerpf(a.gait,0.0,DT*8)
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

# Sick after a long run of lefts (it counts as a knockdown): he folds over, holds a glove out
# and heaves; the referee comes and stands in front of him, looks him over and decides.
# Stopped: hand up, over to the winner, his glove held high, then the result.
# Going on: he straightens, wipes his mouth, whistle and an arm out between them: box.
# The other man may walk about meanwhile, but not punch, and not through anybody.
func start_sick(v):
	for a in pair:
		a.cancel_hands()
		a.clinch_t=-1.0
		a.clinch_role=0
	phase="sick"
	sick_victim=v.id
	sick_t=0.0
	sick_decide=-1.0
	sick_stop=false
	sick_lift=-1.0
	sick_lean=-1.0
	sick_t2=-100.0
	# The ropes behind him (not the near side, where he would turn his back on the camera).
	var best=INF
	for n in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var gap=(Boxer.ROPE.x if n.x!=0 else Boxer.ROPE.y)-v.pos.dot(n)
		var score=gap/maxf(.25,(-v.dir).dot(n)+.6)*(2.5 if n.y>0 else 1.0)
		if score<best:
			best=score
			sick_rope=n
	var along=sick_rope.orthogonal()
	var reach=(Boxer.ROPE.x if sick_rope.x!=0 else Boxer.ROPE.y)-v.profile.body_radius-.1
	var span=(Boxer.ROPE.y if sick_rope.x!=0 else Boxer.ROPE.x)-1.0
	sick_at=sick_rope*reach+along*clampf(v.pos.dot(along),-span,span)
	v.knockdowns+=1
	pop="СТОП!"
	pop_until=now+1.2
	status="Рефери осматривает бойца"
	cheer=1.2
	freeze=.05
	last_action=now
	changed.emit()
	event.emit("sick",v,true)

# Stop it if he is badly hurt or has been down too often; otherwise a fair chance he goes on.
func sick_verdict(v):
	if v.hp<15.0 or v.knockdowns>=3: return true
	return rng.randf()<.08+.8*Boxer.sat((50.0-v.hp)/45.0)+.12*(v.knockdowns-1)

# Where the referee looks him over: in front of him, inside the ring, clear of the other man.
func sick_spot(v):
	var o=pair[1-v.id]
	for turn in [0.0,.5,-.5,1.0,-1.0,1.6,-1.6]:
		var spot=v.pos+v.dir.rotated(turn)*2.0
		if absf(spot.x)>3.6 or spot.y<-1.7 or spot.y>1.4: continue
		if spot.distance_to(o.pos)<o.profile.body_radius+.95: continue
		return spot
	return (v.pos+v.dir*2.0).clamp(Vector2(-3.6,-1.7),Vector2(3.6,1.4))

# Beside the winner, on the side away from the beaten man, to take his glove.
func lift_side(o,v):
	var side=o.dir.orthogonal()
	if side.dot(v.pos-o.pos)>0: side=-side
	return side
const REF_BODY=.72   # the referee roll and arms: how far a fighter's body stays from his centre
func lift_spot(o,v):
	return (o.pos+lift_side(o,v)*(o.profile.body_radius+REF_BODY+.04)).clamp(Vector2(-3.65,-1.72),Vector2(3.65,1.45))

func start_whirl(o):
	var v=pair[1-o.id]
	for a in pair:
		a.cancel_hands()
		a.clinch_t=-1.0
		a.clinch_role=0
		a.vel=Vector2.ZERO
	phase="whirl"
	whirl_by=o.id
	whirl_t=0.0
	whirl_hit=false
	whirl_banged=false
	whirl_loops=0
	# He swings the man round on his glove so the throw goes into the far or side ropes,
	# never the near ones (that would hide it behind the ropes and the posts).
	var axis=o.pos.direction_to(v.pos)
	whirl_angle0=axis.angle()
	var want=Vector2(axis.x if absf(axis.x)>.3 else (1.0 if o.pos.x<0 else -1.0),minf(axis.y,-.2))
	whirl_angle1=whirl_angle0+wrapf(want.angle()-whirl_angle0,-PI,PI)
	whirl_dist0=o.pos.distance_to(v.pos)
	whirl_o0=o.pos
	# He winds the arm on the camera side (the circle is never hidden behind him) and holds with the other.
	var facing=Vector2.from_angle(whirl_angle1)
	o.whirl_hand=1 if (-facing.orthogonal()).y>0 else 0
	o.whirl_angle=-PI*.5
	var room=Boxer.LIMIT-Vector2.ONE*.15
	var held=o.pos+Vector2.from_angle(whirl_angle1)*2.05
	whirl_o1=o.pos+(held.clamp(-room,room)-held)
	pop="КАРУСЕЛЬ!"
	pop_until=now+1.4
	cheer=1.0
	last_action=now
	changed.emit()
	event.emit("whirl",o,true)

# The scene runs on its own clock t (the numbers below): the grab and yank are over in 0.3 s,
# the windmill takes 0.7 s, the blow lands at 1 s; the flight runs in real time, and once he
# sits against the ropes the rest plays half as fast again.
const WHIRL_HIT=1.0
func whirl_clock(r:float) -> float:
	if r<.3: return r/.3
	if r<WHIRL_HIT: return 1.0+(r-.3)*1.6/.7
	var t=r-WHIRL_HIT+2.6
	return t if t<3.35 else 3.35+(t-3.35)*1.5
const WHIRL_PACE=2.0   # the whole scene plays this much faster (the flight physics too)
func whirl_tick():
	whirl_t+=DT*WHIRL_PACE
	var t=whirl_clock(whirl_t)
	var o=pair[whirl_by]
	var v=pair[1-whirl_by]
	# Dazed by the two lefts: he sways while the other man grabs and pulls him in.
	v.reel=Boxer.curve(t/.3)*(1-Boxer.curve((t-2.7)/.2))
	o.whirl_grab=Boxer.curve((t-.05)/.3)*(1-Boxer.curve((t-2.45)/.12))
	if not whirl_hit:
		var pull=Boxer.curve((t-.25)/.6)
		var ang=lerpf(whirl_angle0,whirl_angle1,pull)
		var stand=whirl_o0.lerp(whirl_o1,pull)
		v.pos=(stand+Vector2.from_angle(ang)*lerpf(whirl_dist0,2.05,pull)).clamp(-Boxer.LIMIT,Boxer.LIMIT)
		# A half step in as the last turn comes over the top.
		o.pos=stand+Vector2.from_angle(ang)*.15*Boxer.curve((t-2.4)/.2)
		o.dir=o.pos.direction_to(v.pos)
		v.dir=-o.dir
	var axis=o.pos.direction_to(v.pos)
	o.whirl_hold=Boxer.xyz(v.pos-axis*(v.profile.body_radius+o.profile.glove_radius*.6),1.3*v.profile.stature+v.profile.head_height-1.97)
	# The arm hangs, then winds forward, up, back and under, faster and faster (angle ~ t^3:
	# about 60 rad/s at the end), 2 1/4 turns, the last one coming up from below into him.
	# After the blow it carries on up and brakes.
	o.whirl_wind=Boxer.curve((t-.9)/.2)*(1-Boxer.curve((t-3.0)/.3))
	var u=Boxer.sat((t-1.0)/1.6)
	if t<=2.6: o.whirl_angle=-PI*.5+4.5*PI*pow(u,3.0)
	else: o.whirl_angle=4.0*PI+1.7*(1.0-exp(-(t-2.6)*7.0))
	var turns=int((o.whirl_angle+PI*.5)/TAU+.5)
	if turns>whirl_loops:
		whirl_loops=turns
		event.emit("swing",o,true)
	if t>1.4 and pop=="КАРУСЕЛЬ!": pop=""
	if t>=2.6 and not whirl_hit:
		whirl_hit=true
		var dmg=20.0*o.profile.power
		v.hp=maxf(1.0,v.hp-dmg)
		v.received+=1
		o.score+=dmg
		v.knockdowns+=0
		shake=.26
		shake_peak=.26
		shake_time=.8
		freeze=.07
		cheer=1.6
		event.emit("hit",v,true)
		# Straight back along the line of the blow, into the ropes behind him.
		whirl_from=v.pos
		var best=INF
		for ax in 2:
			if absf(axis[ax])<.05: continue
			var wall=(Boxer.ROPE[ax]-v.profile.body_radius-.06)*signf(axis[ax])
			var run=(wall-v.pos[ax])/axis[ax]
			if run>0 and run<best:
				best=run
				whirl_n=Vector2.ZERO
				whirl_n[ax]=signf(axis[ax])
		var inner=Boxer.ROPE-Vector2.ONE*(v.profile.body_radius+.06)
		whirl_to=(v.pos+axis*best).clamp(-inner,inner)
		whirl_back=(o.pos-axis*.9).clamp(-Boxer.LIMIT,Boxer.LIMIT)
		# Launch speed to reach the ropes in about 0.45 s against the drag (x = v0/k (1 - e^-kt)).
		var run=whirl_from.distance_to(whirl_to)
		whirl_vel=axis*(run*2.6/(1.0-exp(-2.6*.45))+.6)
		whirl_up=1.5
		whirl_air=0.0
		whirl_spin=(1.0 if randf()<.5 else -1.0)
	if whirl_hit:
		var fly=t-2.6
		if t<3.35:
			# Off his feet on an arc, air drag slowing him; once down, his boots skid and drag harder.
			if whirl_air>0.0 or whirl_up>0.0:
				whirl_up-=9.8*DT*WHIRL_PACE
				whirl_air=maxf(0.0,whirl_air+whirl_up*DT*WHIRL_PACE)
				if whirl_air<=0.0 and whirl_up<0.0: whirl_up=0.0
			whirl_vel*=exp(-DT*WHIRL_PACE*(2.6 if whirl_air>0.0 else 4.2))
			# The ropes: a stiff, damped spring past the line he stops at, then they throw him back.
			var sink=(v.pos-whirl_to).dot(whirl_n)
			if sink>0.0:
				whirl_vel-=whirl_n*(220.0*sink+14.0*whirl_vel.dot(whirl_n))*DT*WHIRL_PACE
				if not whirl_banged:
					whirl_banged=true
					event.emit("rope",v,true)
			v.pos+=whirl_vel*DT*WHIRL_PACE
			# However hard he comes in, the ropes stop him at their full stretch, on either side.
			for ax in 2:
				var stop=Boxer.ROPE[ax]-v.profile.body_radius+.14
				if absf(v.pos[ax])>stop:
					v.pos[ax]=signf(v.pos[ax])*stop
					if whirl_vel[ax]*signf(v.pos[ax])>0: whirl_vel[ax]*=-.25
			v.rope_press=clampf(sink/.22,0,1)
		else:
			# Settling back against them before he slides down.
			v.pos=v.pos.lerp(whirl_to,1-exp(-DT*WHIRL_PACE*6.0))
			whirl_air=0.0
			v.rope_press=maxf(0.0,v.rope_press-DT*2.0)
		v.rope_n=whirl_n
		v.lift=whirl_air
		v.sit_n=whirl_n
		v.sit=Boxer.curve((t-3.35)/1.15)*(1-Boxer.curve((t-7.7)/1.5))
		v.head_shake=sin(PI*Boxer.sat((t-5.5)/1.7))
		v.climb=Boxer.sat((t-7.3)/2.0)
		# Facing out into the ring while he sits.
		var out=-whirl_n
		v.dir=v.dir.slerp(out,1-exp(-DT*3.0)).normalized()
		# The striker follows through, then steps back to watch.
		o.pos=o.pos.lerp(whirl_back,1-exp(-DT*1.2)) if t>3.2 else o.pos
		o.dir=o.dir.slerp(o.pos.direction_to(v.pos),1-exp(-DT*4.0)).normalized()
	for a in pair:
		a.attack=-1
		a.guard=0.0
		var stride=a.dir*.292+a.dir.orthogonal()*.2
		if a.sit<=0: a.feet=[Boxer.xyz(a.pos-stride,0),Boxer.xyz(a.pos+stride,0)]
		a.pose(now,pair[1-a.id].profile.head_height)
	# Flung back: the upper body thrown back as he flies.
	if whirl_hit:
		# In the air: upper body and head thrown back, a twist and a wobble, arms flung out in front
		# (they trail as he goes backwards), knees up; all of it fading as he hits the ropes.
		var fly=t-2.6
		var throw=sin(PI*Boxer.sat(fly/.75))
		var wob=throw*(1.0-Boxer.sat(fly/.9))
		v.bend-=.55*throw+.12*sin(fly*18.0)*wob
		v.rock_turn=.45*whirl_spin*throw*sin(fly*9.0+.5)
		var across=v.dir.orthogonal()
		var reach=v.profile.head_height+.1*v.profile.stature
		for i in 2:
			var flung=Boxer.xyz(v.pos+v.dir*(.75+.12*sin(fly*14.0+i*2.0))+across*(2*i-1)*(.55+.1*sin(fly*11.0+i)),reach+.25*sin(fly*10.0+i*1.7))
			v.fists[i]=v.fists[i].lerp(flung,throw*(1.0-v.sit))
		var stride=v.dir*.292+across*.2
		var tuck=whirl_air*.7
		v.feet=[Boxer.xyz(v.pos-stride+v.dir*.2*throw,tuck),Boxer.xyz(v.pos+stride+v.dir*.15*throw,tuck*1.2)]
	o.bend+=.22*sin(PI*Boxer.sat((t-2.45)/.5))
	if t>=9.0:
		for a in pair:
			a.whirl_grab=0.0
			a.whirl_wind=0.0
			a.whirl_strike=0.0
			a.whirl_angle=-PI*.5
			a.lift=0.0
			a.sit=0.0
			a.head_shake=0.0
			a.climb=0.0
			a.reel=0.0
			a.rope_press=0.0
		phase="fight"
		changed.emit()
		event.emit("rise",v,false)

func sick_tick(inputs):
	sick_t+=DT
	var v=pair[sick_victim]
	var o=pair[1-sick_victim]
	# He backs off to the ropes first; the rest runs on the time since he bent over there.
	var walked=sick_t
	if sick_lean<0 and (v.pos.distance_to(sick_at)<.12 or sick_t>8.0): sick_lean=sick_t
	sick_t2=sick_t-sick_lean+2.45 if sick_lean>=0 else -100.0
	var t=sick_t2
	var going_on=sick_decide>=0 and not sick_stop
	# Heaves: hard at first, then weaker while he waits; they stop once he is told to go on.
	var retch=0.0
	for h in SICK_HEAVES:
		var u=(t-h)/.55
		if u>0 and u<1: retch=maxf(retch,pow(sin(PI*u),2)*(1.0 if h<2.5 else .65))
	if going_on: retch*=1-Boxer.curve((t-sick_decide)/.25)
	v.retch=retch
	# First a second of reeling back, swaying, legs going; then he folds over.
	v.reel=Boxer.curve(walked/.25)*(1-Boxer.curve((t-2.3)/.5))
	v.spread=Boxer.curve((t-2.0)/.6)*((1-Boxer.curve((t-sick_decide-.1)/.5)) if going_on else 1.0)
	# Backs in facing the ring; at the ropes he turns side-on to them and props himself on
	# the rope beside him, facing along it toward the middle of that side.
	var along=sick_rope.orthogonal()
	if along.dot(-v.pos)<0: along=-along
	v.face_to=-sick_rope if sick_lean<0 else (-sick_rope*.25+along).normalized()
	if sick_lean>=0:
		v.rope_hand=0 if v.dir.orthogonal().dot(sick_rope)>0 else 1
		# In 3D: the glove sits on top of the third rope, right over its line, beside his hip;
		# its underside on the rope (rope radius + the glove's half height above the rope axis).
		var rope_line=(Boxer.ROPE.x if sick_rope.x!=0 else Boxer.ROPE.y)
		var spot=v.pos+v.dir*.12
		spot+=sick_rope*(rope_line-spot.dot(sick_rope))
		v.rope_rest=Boxer.xyz(spot,Boxer.ROPE_LOW+2*Boxer.ROPE_STEP+Boxer.ROPE_RADIUS+.27)
	else:
		v.rope_hand=-1
	v.sick=Boxer.curve((t-2.45)/.5)*((1-Boxer.curve((t-sick_decide-.1)/.5)) if going_on else 1.0)
	v.wipe=Boxer.sat((t-sick_decide-.55)/.8) if going_on and t>sick_decide+.55 and t<sick_decide+1.35 else 0.0
	# The referee gets there, looks him over, decides.
	var ref=Vector2(referee_x,referee_z)
	if sick_decide<0 and ((t>4.8 and ref.distance_to(sick_spot(v))<.35) or t>7.1) and sick_lean>=0:
		sick_decide=t
		sick_stop=sick_verdict(v)
		status="Рефери останавливает бой" if sick_stop else "Бой продолжается"
		changed.emit()
	var idle={move=Vector2.ZERO,hand=-1,block=false}
	var ins=[idle,idle]
	if sick_lean<0:
		# Backs off to the ropes very slowly, stumbling, lurching wide from side to side.
		var to=sick_at-v.pos
		var lurch=v.dir.orthogonal()*.34*sin(walked*2.2+v.id*2.2-.6)
		var stumble=.35+.65*absf(sin(walked*2.2))
		# Paced to get there in about six seconds, however far it is.
		var pace=clampf(to.length()/maxf(.8,6.0-walked)/2.0,.05,.4)
		ins[v.id]={move=(to.normalized()*minf(1.0,to.length()/.3)*pace*stumble+lurch*.6)*Boxer.curve(walked/.15),hand=-1,block=false}
	if sick_stop:
		# Waits for the referee to come and raise his hand.
		o.held_side=1 if lift_side(o,v).dot(-o.dir.orthogonal())>0 else -1
		if sick_lift<0 and t>sick_decide+1.1 and (ref.distance_to(lift_spot(o,v))<.3 or t>sick_decide+5.0): sick_lift=t
		o.held_up=Boxer.curve((t-sick_lift)/.4) if sick_lift>=0 else 0.0
	elif online or o.id==0:
		# Free to move about, but no punches.
		ins[o.id]={move=inputs[o.id].move,hand=-1,block=inputs[o.id].block}
	else:
		# The bot strolls off to a neutral distance.
		var away=o.pos-v.pos
		ins[o.id]={move=away.normalized()*.7 if away.length()<2.4 else Vector2.ZERO,hand=-1,block=false}
	simulate(ins)
	# Not through him either: folded over, his head and held-out glove reach out in front.
	var reach=v.pos+v.dir*.85*v.sick
	var nearest=Geometry2D.get_closest_point_to_segment(o.pos,v.pos,reach)
	var clear=o.profile.body_radius+v.profile.body_radius+.12
	if o.pos.distance_to(nearest)<clear:
		var out=nearest.direction_to(o.pos) if o.pos!=nearest else -v.dir
		o.pos=(nearest+out*clear).clamp(-Boxer.LIMIT,Boxer.LIMIT)
		o.vel-=out*minf(0,o.vel.dot(out))
	# Folded over or reeling, his head (and a pickle's wig) and held-out glove stay off the ropes
	# and posts: if he is too near them he is kept that much further in.
	for p in [v,o]:
		var front=p.pos+p.dir*(.95*p.sick+.25)
		var back=p.pos-p.dir*.3
		var room=Boxer.ROPE-Vector2.ONE*.42
		for ax in 2:
			var over=maxf(absf(front[ax])-room[ax],absf(back[ax])-room[ax])
			if over>0:
				p.pos[ax]-=signf(front[ax] if absf(front[ax])>absf(back[ax]) else back[ax])*over
				p.vel[ax]=0.0
	if sick_stop and sick_lift>=0 and t>sick_lift+1.9:
		v.retch=0.0
		v.sick=0.0
		v.reel=0.0
		v.spread=0.0
		v.rope_hand=-1
		v.face_to=Vector2.ZERO
		o.held_up=0.0
		finish(o.id,true)
		return
	if going_on and t>=sick_decide+2.4:
		v.spread=0.0
		v.rope_hand=-1
		v.face_to=Vector2.ZERO
		v.sick=0.0
		v.retch=0.0
		v.wipe=0.0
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
	separated=false
	ref_pushing=false
	ref_side=0
	push_time=0.0
	push_spot=Vector2.INF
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
	if b.id==1 and not online:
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
	# The referee walks him back with both hands until there is room to count; he holds there.
	var spot=(b.pos+away*3.3).clamp(-Boxer.LIMIT*.95,Boxer.LIMIT*.95)
	if not fallen_lying(b):
		# Down on one knee: the referee counts in front of him, so the other man goes back and off
		# to the side, straight away from him at first rather than round him.
		var best=-INF
		for turn in [1.25,-1.25]:
			var side_spot=b.pos+(b.dir.rotated(turn)+away).normalized()*3.0
			var room=-absf(side_spot.x)/Boxer.LIMIT.x-absf(side_spot.y)/Boxer.LIMIT.y
			if room>best:
				best=room
				spot=side_spot.clamp(-Boxer.LIMIT*.95,Boxer.LIMIT*.95)
	# Where he is being walked to is settled when the referee starts on him, not re-picked each step.
	if separated or push_spot==Vector2.INF: push_spot=spot
	spot=push_spot
	if not separated and (a.pos.distance_to(spot)<.15 or a.pos.distance_to(b.pos)>=3.0): separated=true
	# Walks back in on the man who is down: the referee comes over and moves him off again.
	if separated and a.pos.distance_to(b.pos)<2.0:
		separated=false
		push_time=0.0
		push_spot=Vector2.INF
	var command=inputs[a.id]
	var move=Vector2.ZERO
	var held=ref_pushing and not separated
	# Free to walk the ring during the count, except while the referee has hands on him.
	if not held and (online or a.id==0) and command.move.length()>.05: move=command.move
	var hand=command.hand if (online or a.id==0) and separated else -1
	var blocking=command.block if online or a.id==0 else false
	a.advance(b,{move=move,hand=hand,block=blocking},now,notify)
	if (ref_pushing or not referee_enabled) and not separated:
		# Walked back step by step: the legs step with it, facing the man he dropped.
		var shoved=a.pos.move_toward(spot,dt*1.3)
		# Pinned on the ropes or held up by his own feet: a firm second and a half is enough.
		push_time+=dt
		if shoved.distance_to(a.pos)<dt*.3 or push_time>1.5: separated=true
		a.vel=(shoved-a.pos)/dt
		a.pos=shoved
		a.gait=lerpf(a.gait,Boxer.sat(a.vel.length()/2.45)+.35,dt*12)
		a.walk+=dt*(2+a.vel.length()*4.3)
	# Reserve the space between heels and head until the count ends.
	var extent=b.fall_pose if b.knockdown_fall and not b.rope_down else 0.0
	var nearest=b.pos
	var clear=a.profile.body_radius+b.profile.body_radius+.09
	if extent>0:
		nearest=Geometry2D.get_closest_point_to_segment(a.pos,b.pos-b.fall_dir*.52*extent,b.pos+b.fall_dir*1.72*extent)
	elif b.kneel>0:
		# On one knee he folds forward: head and gloves reach out in front of his feet.
		nearest=Geometry2D.get_closest_point_to_segment(a.pos,b.pos,b.pos+b.dir*.45*b.kneel)
		clear+=.15*b.kneel
	# The moment he goes down the puncher takes a half step back instead of standing inside him.
	if count_t<.45 and a.pos.distance_to(nearest)<clear+.55:
		var back=nearest.direction_to(a.pos) if a.pos!=nearest else away
		var step_back=a.pos+back*dt*2.0
		a.vel=(step_back-a.pos)/dt
		a.pos=step_back
		a.gait=lerpf(a.gait,.8,dt*12)
		a.walk+=dt*6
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
	if ((online or b.id==0) and fill>=1) or (b.id==1 and rise_at>0 and counted>=rise_at):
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
	if referee_enabled:
		constrain_referee()

func rope_flurry():
	if phase!="fight": return false
	for p in pair:
		if p.hang>0 or p.hang_w>0 or p.rope_drive_timer>0: return true
	return false

func constrain_referee():
	var centre=Vector2(referee_x,referee_z)
	if rope_flurry():
		# The official gives way to the pursuing boxer, keeping physical clearance.
		for p in pair:
			centre=keep_off(centre,p,p.profile.body_radius+REF_BODY)
		referee_x=clampf(centre.x,-3.65,3.65)
		referee_z=clampf(centre.y,-1.72,1.45)
		return
	for fighter in pair:
		var offset=fighter.pos-centre
		# Close work in the sick scene (looking him over, raising the winner's hand): just his roll's
		# width apart, so nobody passes into anybody.
		var radius=fighter.profile.body_radius+(REF_BODY if phase=="sick" else 1.12)
		if offset.length()>=radius: continue
		var normal=offset.normalized() if offset.length()>.001 else Vector2.DOWN
		fighter.pos=centre+normal*radius
		var inward=fighter.vel.dot(normal)
		if inward<0: fighter.vel-=normal*inward
		fighter.pos=fighter.pos.clamp(-Boxer.LIMIT,Boxer.LIMIT)

# The wig lying on the canvas: walked into, it is shoved along (it never goes through a body);
# shoved past the ropes it is gone; the owner walking into it stops to pick it up.
var referee_last=Vector2.ZERO
func move_wig(p):
	if not p.wig_lost or p.wig_gone or p.wig_pick>=0 or now<p.wig_land: return
	if p.pos.distance_to(p.wig_pos)<p.profile.body_radius+Boxer.WIG_R+.14 and p.can_pick():
		p.wig_pick=0.0
		return
	var bodies=[]
	for f in pair: bodies.append([f.pos,f.vel,f.profile.body_radius])
	if referee_enabled:
		var ref=Vector2(referee_x,referee_z)
		bodies.append([ref,(ref-referee_last)/Boxer.DT,.62])   # his roll, not just his feet
		referee_last=ref
	for body in bodies:
		var off:Vector2=p.wig_pos-body[0]
		var clear=body[2]+Boxer.WIG_R
		if off.length()>=clear: continue
		var n=off.normalized() if off.length()>.001 else Vector2.RIGHT
		p.wig_pos=body[0]+n*clear
		var shove=maxf(0.0,body[1].dot(n))
		if p.wig_vel.dot(n)<shove*1.3+.25: p.wig_vel+=n*(shove*1.3+.25-p.wig_vel.dot(n))
	p.wig_pos+=p.wig_vel*Boxer.DT
	p.wig_vel*=exp(-Boxer.DT*3.2)
	for i in 2:
		if absf(p.wig_pos[i])>Boxer.ROPE[i]-.08:
			p.wig_gone=true
			p.wig_land=now
			p.wig_out=p.wig_vel.normalized() if p.wig_vel.length()>.05 else Vector2(signf(p.wig_pos.x),0) if i==0 else Vector2(0,signf(p.wig_pos.y))
			return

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
	for p in pair: move_wig(p)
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
	if phase!="intro" and referee_enabled:
		move_referee()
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
			var released=inputs[i].get("release_right",false)
			if released and pair[i].charging_right and pair[i].release_charge(now): continue
			if inputs[i].hand>=0 and not (released and pair[i].charge_broken):
				pair[i].queue_punch(inputs[i],now)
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
				var preview=preview_shop and a.id==0
				a.pos.x=0.0 if preview else -a.dir.x*2.83+(slide if a.id==select else 0.0)
				a.showcase(demo_clock if a.id==select else 0.0)
				if preview:
					a.pos=Vector2.ZERO
					a.tilt+=inspection
					a.hold_pose(photo_pose,DT)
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
				if inputs[i].hand>=0 or inputs[i].get("mash",false): mash(i)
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
			var sick_one=sick_pending
			sick_pending=-1
			var whirl_one=whirl_pending
			whirl_pending=-1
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
			elif sick_one>=0 and pair[sick_one].hp>0: start_sick(pair[sick_one])
			elif whirl_one>=0 and pair[1-whirl_one].hp>0: start_whirl(pair[whirl_one])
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
		"sick":
			sick_tick(inputs)
		"whirl":
			whirl_tick()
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
