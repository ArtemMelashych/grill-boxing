extends RefCounted

const DT = 1.0/120
const LIMIT = Vector2(4.05,1.94)
# Rope lines (x for the side ropes, z for the front and back ones).
const ROPE = Vector2(4.66,2.57)
const START = [.064,.162,.176]
const LAND = [.205,.352,.324]
const END = [.427,.674,.729]
const REACH = [1.51,1.389,1.115]
const COST = [8,13,16]
# Base damage of a clean jab, hook and uppercut: a fight takes a dozen or more clean shots.
const POWER = [4.3,7.4,8.6]
const DAZE = .95
# The first part of the stagger: forced steps back, no punching.
const DAZE_BACK = .6
# Pinned on the ropes by a clean hit: hangs on them by the arms, then pushes off.
const HANG = 1.05
const HANG_REST = 1.7
const RIG_HEIGHT = 1.306  # third rope, where the arms drape
# Named combinations: the last hands of a chain of clean hits (0 jab, 1 hook, 2 uppercut).
const COMBOS = {
	"0,1,2":"ДЖЕБ · ХУК · АППЕРКОТ",
	"0,0,1":"ТРОЙКА",
	"1,1,2":"ДВА ХУКА + АППЕРКОТ",
	"0,1":"ДВОЙКА",
	"1,2":"ХУК · АППЕРКОТ",
	"0,2":"ДЖЕБ · АППЕРКОТ",
	"0,0":"ДВОЙНОЙ ДЖЕБ",
}
const CHAIN_GAP = 1.13
# Health given back on getting up from the first and the second knockdown.
const RISE_HP = [40.0,25.0]

var profile
var id:int
var pos:Vector2
var dir:Vector2
var vel := Vector2.ZERO
var slip := Vector2.ZERO
var hp := 100.0
var energy := 100.0
var damage := [0.0,0.0]
var received := 0
var score := 0.0
var wins := 0
var guard := 0.0
var held := 0.0
var stun := 0.0
# Seconds left of the stagger after an unblocked right (hook or uppercut): backs off, shakes it off.
var daze := 0.0
var broken := 0.0
var hit := 0.0
var regen := 0.0
var pain := -9.0
var hurt := -9.0
var last_hit := -5.0
var combo := 0
var strike := 0
var flank := false
var attack := -1
var queued := -1
var until := 0.0
var t := 0.0
var contact := -1.0
var drive := 0.0
var fatigue := 0.0
var arc := 0.0
var lean := 0.0
var tilt := 0.0
var lean_v := 0.0
var tilt_v := 0.0
var walk := 0.0
var gait := 0.0
var feet := []
var active := -1
var next := 0
var step_t := 0.0
var origin:Vector2
var head:Vector3
var torso:Vector3
var fists := [Vector3.ZERO,Vector3.ZERO]
var y := .81
var bend := 0.0
var ext := 0.0
var wind := 0.0
var down := 0.0
var lift := 0.0
var vertical := 0.0
var over := false
var landed := false
var cleared := false
var fall_dir := Vector2.ZERO
var launch_dir := Vector2.ZERO
var land_time := -1.0
var spin := 1
# Knockout by a hook: one full turn on the spot before going down (radians, signed).
var twist := 0.0
var face_down := false
var hang := 0.0
var hang_w := 0.0
var hang_cool := 0.0
var rope_n := Vector2.ZERO
# Knockdown: on one knee while the count runs. kneel animates 0..1.
var floored := false
var kneel := 0.0
var knockdowns := 0
var chain := []
var combo_name := ""
var combo_bonus := 1.0
var clinch_t := -1.0
var clinch_role := 0
var break_pose := 0.0

static func sat(x):
	return clampf(x,0,1)

static func curve(x):
	return smoothstep(0.0,1.0,x)

static func xyz(v,h):
	return Vector3(v.x,h,v.y)

func _init(index,data,old=null):
	id=index
	profile=data
	dir=Vector2(1-2*id,0)
	pos=-dir*1.65
	for s in [-1,1]:
		feet.append(xyz(pos+Vector2(.329,-.2)*s*dir.x,0))
	if old:
		hp=minf(100,old.hp+24)
		damage=old.damage.duplicate()
		received=old.received
		wins=old.wins
	energy=100.0
	pose(0,1.97)

func advance(b,input,now,emit):
	var move:Vector2=input.move
	if clinch_t>=0.0:
		clinch_t+=DT
		if clinch_t>.48:
			clinch_t=-1.0
			clinch_role=0
	if input.hand>=0:
		queued=input.hand
		until=now+.18
	stun=maxf(0,stun-DT)
	daze=maxf(0,daze-DT)
	var backing=daze>DAZE-DAZE_BACK
	if backing: move=-dir*.48
	hang=maxf(0,hang-DT)
	hang_cool=maxf(0,hang_cool-DT)
	hang_w=move_toward(hang_w,1.0 if hang>.12 else 0.0,DT*(5.0 if hang>.12 else 3.2))
	var hanging=hang>0
	if hanging:
		move=rope_n*.3
		guard=0
	broken=maxf(0,broken-DT)
	regen=maxf(0,regen-DT)
	hit=maxf(0,hit-DT)
	if attack>=0:
		# Tired punches take longer to extend and recover.
		t+=DT*(.58+.42*sat(fatigue/50.0))
		if t>=END[attack]:
			attack=-1
			t=0
			contact=-1
	if now>until: queued=-1
	if hp>0 and now-pain>3: hp=minf(100,hp+.45*DT)
	var blocking=input.block and attack<0 and stun==0 and broken==0 and not hanging
	held=held+DT if blocking else 0.0
	guard=sat(guard+DT*(9 if blocking else -9))
	var gap=pos.distance_to(b.pos)
	if attack<0 or t<START[attack]*.58 or t>LAND[attack]+.055:
		var steering=queued>=0 or attack>=0 or gait>.45
		var rate=10.0 if steering else (1.1 if stun else (1.55 if blocking else 3.1))
		var follow=23.0 if steering else (1.43 if blocking else 2.55)
		dir=dir.rotated(clampf(dir.angle_to(b.pos-pos)*(1-exp(-DT*follow)),-rate*DT,rate*DT)).normalized()
	# Combination: once a punch has connected, the next one (another hand, or a second jab)
	# starts straight from the landing instead of waiting out the recovery.
	if queued>=0 and attack>=0 and contact>=0 and t>=LAND[attack]+.045 and (queued!=attack or attack==0) and energy>=COST[queued]:
		attack=-1
		t=0
		contact=-1
	if queued>=0 and attack<0 and not blocking and not stun and not backing and not hanging and guard<.2:
		if energy>=COST[queued]:
			attack=queued
			t=0
			contact=-1
			drive=clampf(vel.dot(dir)*.11,-.13,.19)
			fatigue=energy
			arc=maxf(.92,minf(REACH[attack]*profile.reach,gap-.31))
			energy-=COST[attack]
			regen=.16
			emit.call("swing",self,false)
		queued=-1
	if not regen and attack<0: energy=minf(100,energy+DT*(16 if blocking else 25)*profile.stamina)
	var stamina_drive=.42+.58*sat(energy/65.0)
	var speed=(1.12 if attack>=0 else (1.46 if blocking else 3.26))*stamina_drive*profile.speed
	var planted=1.0 if active<0 else .86+.14*cos(step_t*TAU)
	vel=vel.move_toward(move.limit_length()*(0.0 if stun else speed),(15 if move else 19)*DT*(.31 if stun else 1.0)*planted)
	if attack>=0 and t>=START[attack] and t<START[attack]+DT and gap>1.45:
		vel+=dir*[1.15,1.35,.72][attack]*sat((gap-1.45)/.36)
	pos+=vel*DT
	# Punching with a sideways direction held: throws it leaning off to that side.
	var side_lean=Vector2.ZERO
	if attack>=0 and move:
		var lat=move.project(dir.orthogonal())
		if lat.length()>.3: side_lean=lat.normalized()*.24
	slip=slip.lerp(move.normalized()*.34 if blocking else side_lean,1-exp(-DT*11))
	lean_v+=(-87*lean-12*lean_v)*DT
	lean+=lean_v*DT
	tilt_v+=(-102*tilt-13*tilt_v)*DT
	tilt+=tilt_v*DT
	gait=lerpf(gait,sat(vel.length()/2.45),DT*16)
	walk+=DT*(2+vel.length()*4.3)

func footwork(emit):
	var stride=dir*(.292+.046*guard)+dir.orthogonal()*.2
	var targets=[pos-stride+vel*.085,pos+stride+vel*.085]
	if active<0:
		var i=next
		var dist=[]
		for j in 2: dist.append(Vector2(feet[j].x,feet[j].z).distance_to(targets[j]))
		if dist[1-i]>dist[i]+.18: i=1-i
		if dist[i]>(.235 if gait>.2 else .105):
			active=i
			step_t=0
			origin=Vector2(feet[i].x,feet[i].z)
			next=1-i
	if active>=0:
		step_t=sat(step_t+DT/(.16-.05*gait))
		feet[active]=xyz(origin.lerp(targets[active],curve(step_t)),sin(PI*step_t)*.126)
		if step_t==1:
			active=-1
			if gait>.52: emit.call("step",self,false)
	for i in 2:
		var f=feet[i]
		feet[i]=xyz(pos+(Vector2(f.x,f.z)-pos).limit_length(.668),f.y)

func pose(now,target_height):
	var h=maxi(0,attack)
	var u=t if attack>=0 else 0.0
	var start=START[h]
	var land=LAND[h]
	ext=curve((u-start)/(land-start)) if u<land else 1-curve((u-land)/(END[h]-land))
	if attack>=0 and contact>=0:
		ext=maxf(.16,curve((contact-start)/(land-start)))*(1-curve((u-contact)/(END[h]-contact)))
	wind=curve(u/start) if u<start else 1-curve((u-start)/.11)
	var flex=.027*sin(now*5+id*2)+.042*gait*cos(walk)-guard*.098-[.018,.053,.27][h]*wind+(.105*ext if h==2 else 0.0)-.24*maxf(feet[0].y,feet[1].y)
	var dodge=curve(guard)*.322
	bend=.068+ext*(.228 if h else .148)-wind*.117-lean-dodge
	y=.81+flex
	keep_inside_ropes()
	var shift=Vector2(sin(slip.x),sin(slip.y))
	var sink=1.16*(2-cos(slip.x)-cos(slip.y))
	head=xyz(pos+dir*bend+shift*1.16,profile.head_height*profile.stature+flex-.41*bend*bend-sink)
	torso=xyz(pos+dir*bend*.52+shift*.55,profile.torso_height*profile.stature-.75*sink)
	for i in 2:
		var s=2*i-1
		var punching=attack>=0 and mini(1,h)==i
		var front=.555-.14*s*(1-guard)+.025*guard-dodge*.81-(wind*.149 if punching else 0.0)-lean*.69
		var side=s*(.418-.224*guard)+.038*sin(now*4+id)
		var height=1.54*profile.stature-.121*s*(1-guard)+flex+.51*guard+.024*cos(now*7+i)+profile.head_height-1.97
		if punching:
			var target=target_height+.045
			match h:
				0:
					front=lerpf(.695,REACH[0]*profile.reach,ext)
					side=lerpf(-.418,0,ext)
					height=lerpf(1.661*profile.stature+profile.head_height-1.97,target,ext)
				1:
					var sweep=sin(PI*ext)*(1-curve((u-(contact if contact>=0 else land))/.135))
					front=lerpf(front,arc,ext)+.235*sweep
					side=lerpf(side+.18*wind,.055,ext)+.46*sweep
					height=lerpf(height+.35*wind,target,ext)+.145*sweep
				2:
					front=lerpf(front,arc,1-pow(1-ext,2))
					side=lerpf(side,.043,ext)
					height=lerpf(height-.23*wind,target+.22,ext*ext)-.16*sin(PI*ext)
		fists[i]=xyz(pos+dir*front-dir.orthogonal()*side+shift*.9,height-.75*sink)
	if hang_w>0:
		head+=xyz(rope_n*.27*hang_w,-.17*hang_w)
		for i in 2: fists[i]=fists[i].lerp(xyz(rope_grip(2*i-1),RIG_HEIGHT+.05),curve(hang_w))

# Where a glove rests on the rope while hanging: either side of him along the rope line.
func rope_grip(s):
	var along=rope_n.orthogonal()*s*.8
	var p=pos+along
	var ax=0 if absf(rope_n.x)>.5 else 1
	p[ax]=ROPE[ax]*signf(rope_n[ax])
	return p

# Only the fighter's centre is held inside LIMIT; leaning back or slipping toward the ropes
# could still carry the upper body through them. Scale both down to the room that is left.
func keep_inside_ropes():
	if hp<=0: return
	var offset=dir*bend+Vector2(sin(slip.x),sin(slip.y))*1.16
	var scale_by=1.0
	for i in 2:
		var outward=offset[i]*signf(pos[i])
		if outward<=0: continue
		var room=maxf(0,ROPE[i]-profile.head_radius-.06-absf(pos[i]))
		scale_by=minf(scale_by,room/outward)
	if scale_by<1:
		bend*=scale_by
		slip*=scale_by

func check_contact(b):
	if attack<0 or contact>=0 or t<START[attack] or t>LAND[attack]+.017: return {}
	var p=fists[mini(1,attack)]
	var alignment=(pos-b.pos).normalized().dot(b.dir)
	var around=attack==1 and alignment<.82
	var block=b.guard>.67 and not b.broken and not around and alignment>.32 and minf(p.distance_to(b.fists[0]),p.distance_to(b.fists[1]))<profile.glove_radius+b.profile.glove_radius-.01
	if attack==2 and p.y<b.head.y-.41: return {}
	var head_dist=p.distance_to(b.head)
	var torso_dist=p.distance_to(b.torso)
	var head_hit=head_dist<=profile.glove_radius+b.profile.head_radius
	var torso_hit=torso_dist<=profile.glove_radius+b.profile.torso_radius
	if not block and not head_hit and not torso_hit: return {}
	if not block and torso_hit and (not head_hit or torso_dist<head_dist):
		var body_scale=clampf(1.0-absf(p.y-b.torso.y)/maxf(.1,profile.glove_radius+b.profile.torso_radius),.45,1.0)
		contact=t
		return {hand=attack,block=block,flank=around,counter=b.attack>=0 and b.contact<0,zone="body",zone_scale=body_scale}
	contact=t
	var head_scale=clampf(1.0-head_dist/maxf(.1,profile.glove_radius+b.profile.head_radius),.45,1.0)
	return {hand=attack,block=block,flank=around,counter=b.attack>=0 and b.contact<0,zone="head",zone_scale=head_scale}

func resolve(b,c,now,emit):
	var h=c.hand
	var hard=h!=0
	var parry=c.block and b.held<.21
	var stamina_impact=.38+.62*sat(fatigue/65.0)
	var impulse=(.88 if c.block else [2.17,3.5,2.45][h]*stamina_impact)*clampf(1+.058*(vel-b.vel).dot(dir),.8,1.26)
	var power=POWER[h]*profile.power
	if c.block:
		if not parry and b.hp>1:
			b.hp=maxf(1,b.hp-power*.07)
			b.pain=now
		b.energy=maxf(0,b.energy-(2 if parry else (8 if hard else 4)))
		b.regen=.32
		if not b.energy:
			b.guard=0
			b.broken=.92
			b.stun=.43
		chain=[]
		combo=0
		if parry:
			stun=.235
			vel-=dir*.68
		emit.call("block",b,parry)
	else:
		chain=chain+[h] if now-last_hit<CHAIN_GAP else [h]
		combo=chain.size()
		combo_name=""
		if combo>=3: combo_name=COMBOS.get(",".join(chain.slice(-3).map(func(x): return str(x))),"")
		if combo>=2 and not combo_name: combo_name=COMBOS.get(",".join(chain.slice(-2).map(func(x): return str(x))),"")
		# Every clean hit in a chain lands a little harder; a named combination adds more.
		combo_bonus=(1+.06*mini(combo-1,5))*(1.1 if combo_name else 1.0)
		power*=(1+drive)*(1.18 if c.counter else 1.0)*(1.14 if c.flank else 1.0)*(.82+.18*sat(fatigue/50))*combo_bonus
		# No two punches land the same: a glancing one takes less, a flush one more.
		power*=c.zone_scale*randf_range(.92,1.08)
		power*=(.30+.70*sat(fatigue/65.0))
		# Only a right hook or an uppercut can put a man down: the jab leaves him on 1 at worst.
		if hard and fatigue>=50.0:
			b.hp=maxf(0,b.hp-power)
		else:
			b.hp=maxf(b.hp-power,1.0)
		b.pain=now
		b.chain=[]
		b.combo=0
		var direct_ko = hard and c.zone=="head" and h>=1 and fatigue>=95.0 and c.zone_scale>=.88 and b.knockdowns==0 and power>=8.5 and randf()<.24
		if direct_ko:
			b.hp=0.0
			b.launch(dir,power,h)
		elif not b.hp:
			# Two knockdowns already: the third one stays down.
			if b.knockdowns>=2: b.launch(dir,power,h)
			else: b.knock_down(dir)
		b.hit=.17
		b.received+=1
		b.damage[int(hard)]+=1.32 if hard else 1.0
		b.stun=.233 if hard else .142
		b.hurt=now
		b.strike=h
		b.flank=c.flank
		if c.zone=="body":
			# Body shots wear down the opponent's gas tank even when their raw damage is modest.
			b.energy=maxf(0,b.energy-7.0*c.zone_scale)
			b.regen=maxf(b.regen,.58)
		b.tilt_v=[-2.65,5.8,.7][h]
		if b.hp>0 and not b.hang and not b.hang_cool and b.against_rope(dir):
			b.hang=HANG
			b.hang_cool=HANG+HANG_REST
			b.daze=0
			emit.call("rope",b,true)
		elif hard and b.hp>0:
			b.daze=DAZE
			b.vel+=dir*.5
		b.attack=-1
		last_hit=now
		score+=power
		emit.call("hit",b,hard)
	lean_recoil(b,impulse,h,c.block)

# Driven into the ropes: close to a rope line and pushed toward it.
func against_rope(push):
	for i in 2:
		if absf(pos[i])>LIMIT[i]-.3 and push[i]*signf(pos[i])>.4:
			rope_n=Vector2.ZERO
			rope_n[i]=signf(pos[i])
			return true
	return false

func knock_down(push):
	floored=true
	face_down=false
	knockdowns+=1
	kneel=0.0
	fall_dir=push
	vel=push*.9
	attack=-1
	guard=0
	hang=0
	daze=0
	vertical=0.0
	down=0.0
	landed=false

# Back on his feet after a knockdown.
func get_up():
	floored=false
	hp=maxf(hp,RISE_HP[mini(knockdowns,2)-1])
	energy=maxf(energy,60)
	vel=Vector2.ZERO

func lean_recoil(b,impulse,h,block):
	b.lean_v+=impulse*(2.18 if h==2 else 1.42)
	b.vel+=dir*impulse+dir.orthogonal()*(impulse*.44 if h==1 and not block else 0.0)
	vel-=dir*.33

# The finishing punch decides the fall. Nobody is thrown out of the ring any more:
# jab - slumps down almost on the spot; hook - spins round once, then drops;
# uppercut - lifted a little up and back, lands on the back.
func launch(axis,power,h):
	launch_dir=(axis-axis.orthogonal()*clampf(axis.cross(vel)*.065,-.19,.19)).normalized()
	fall_dir=launch_dir
	face_down=false
	over=false
	spin=1 if h else -1
	twist=0.0
	match h:
		0:
			vel=launch_dir*1.2
			vertical=0.0
		1:
			twist=TAU*spin
			vel=launch_dir*1.1
			vertical=1.1
		_:
			vel=launch_dir*2.0
			vertical=4.3
	# Preserve a little of the receiving fighter's momentum; this keeps falls
	# responsive to the actual hit instead of playing one fixed animation.
	vel+=launch_dir*clampf(power*.035,.12,.48)
	lean_v+=clampf(power*.22,1.0,2.4)

func countout_fall():
	# Losing balance after the count: knees release, then chest and limbs follow
	# the remaining shove into a low, face-down canvas impact.
	floored=false
	# Keep the counted-out fighter's kneeling support pose as the chest starts to tip.
	kneel=1.0
	face_down=true
	over=false
	landed=false
	cleared=false
	down=0.0
	lift=0.0
	vertical=.52
	vel=fall_dir.normalized()*.58
	spin=1
	twist=0.0
	land_time=-1.0

func fly(emit):
	down+=DT
	if over:
		var drag=7.4 if landed else .15
		var decay=exp(-drag*DT)
		pos+=vel*((1-decay)/drag)
		vel*=decay
		lift+=vertical*DT-4.905*DT*DT
		vertical-=9.81*DT
		if not cleared and (absf(pos.x)>=4.66 or absf(pos.y)>=2.57):
			cleared=true
			emit.call("clear",self,true)
		if lift<=-.66:
			if not landed:
				emit.call("land",self,true)
				land_time=down
			landed=true
			lift=-.66
			vertical=-vertical*.24 if vertical<-.9 else 0.0
		return
	vertical-=11.4*DT
	lift+=vertical*DT
	if lift<0:
		if not landed:
			if vertical< -2: emit.call("land",self,false)
			land_time=down
		landed=true
		lift=0
		vertical=-.22*vertical if vertical< -1 else 0.0
	pos+=vel*DT
	for i in 2:
		if absf(pos[i])>LIMIT[i]:
			pos[i]=signf(pos[i])*LIMIT[i]
			vel[i]*=-.36
	vel*=exp(-DT*(2.55 if lift>0 else 9.0))
	if down<.4:
		var best=-INF
		var prev=fall_dir
		for n in 72:
			var v=Vector2.from_angle(n*PI/36)
			var excess=((pos+v*1.92).abs()-Vector2(4.21,2.11)).max(Vector2.ZERO)
			var rank=v.dot(launch_dir)-4*(excess.x+excess.y)+(.42*v.dot(prev) if down>DT else 0.0)
			if rank>best:
				best=rank
				fall_dir=v
