extends RefCounted

# Decisions use only the last observed position and action, never the player's inputs.
const THINK=[.38,.21,.115]
const PRESS=[.46,.76,.93]
const DEFEND=[.22,.55,.84]
const PACE=[.58,.78,1.0]
# Whiff punish: chance to counter a missed punch and how long the bot needs to notice it.
const PUNISH=[.2,.55,.9]
const REACT=[.3,.17,.09]
# Chance to follow a landed punch with the next one of a combination.
const FOLLOW=[.15,.45,.72]
# Super hook: chance per decision to start loading one, and the rest between tries.
const SUPER=[.05,.07,.09]
const SUPER_REST=[14.0,10.0,7.0]
# How often a punch goes to the body, and how keen he is to shove off a fighter crowding him.
const BODY=[.14,.22,.28]
const GROIN=[.02,.03,.04]   # chance a punch is a deliberate low blow (only while he has none)
const SHOVE=[.0,.22,.38]
var tap=Vector2.ZERO
const Boxer=preload("res://boxer.gd")
var level=1
var whiff_seen=-1.0
var whiff_try=false
var whiff_hand=0
var rng=RandomNumberGenerator.new()
var decision=0.0
var cooldown=0.0
var movement=Vector2.ZERO
var blocking=false
var side=1
var circle_until=0.0
var combo=0
var followed=false
var charging=false
var charge_ticks=0
var super_ready=-1.0
var feint_shown=0.0
# Career opponents fight in their own way: "" plain, guard, runner, pressure, slugger, counter,
# champ (reads the punch you lean on most and covers up and counters against it).
var style=""
var seen=[]          # the player's last punches, for the champion
var foe_was_punching=false
const STYLE_PRESS={"guard":.55,"runner":.8,"pressure":1.35,"slugger":.9,"counter":.5}
const STYLE_DEFEND={"guard":1.45,"counter":1.2,"pressure":.65,"runner":1.1}
const STYLE_COOL={"guard":1.3,"pressure":.68,"slugger":1.15,"runner":.9}

# How much the champion has read you: 0 while you mix it up, up to 1 when you lean on one punch.
func read_you() -> float:
	if style!="champ" or seen.size()<4: return 0.0
	var counts=[0,0,0]
	for h in seen: counts[h]+=1
	return clampf((float(counts.max())/seen.size()-.45)/.4,0,1)

func press() -> float: return minf(.97,PRESS[level]*STYLE_PRESS.get(style,1.0))
func defend() -> float: return minf(.97,DEFEND[level]*STYLE_DEFEND.get(style,1.0)+.3*read_you())
func punish_rate() -> float:
	if style=="counter": return .97
	return minf(.97,PUNISH[level]+.35*read_you())
func react() -> float: return REACT[level]*(.65 if style=="counter" else 1.0)
func super_rate() -> float: return SUPER[level]*(3.5 if style=="slugger" else 1.0)
func super_rest() -> float: return SUPER_REST[level]*(.45 if style=="slugger" else 1.0)

func reset(difficulty,seed_value):
	level=clampi(difficulty,0,2)
	rng.seed=seed_value
	decision=.12
	cooldown=0.0
	movement=Vector2.ZERO
	blocking=false
	side=1
	circle_until=0.0
	combo=0
	whiff_seen=-1.0
	whiff_try=false
	whiff_hand=0
	charging=false
	charge_ticks=0
	super_ready=-1.0
	seen=[]
	foe_was_punching=false

# A punch that passed its landing point without contact leaves the attacker open until it ends,
# and the guard needs a moment to come back up, so the bot keeps pressing briefly after that.
func punish(game,me,foe):
	var whiff=foe.attack>=0 and foe.contact<0 and foe.t>Boxer.LAND[foe.attack]+.017
	if whiff and whiff_seen<0:
		whiff_seen=game.now
		whiff_try=rng.randf()<punish_rate()
		whiff_hand=foe.attack
	if whiff_seen<0: return -1
	var age=game.now-whiff_seen
	# Give up once the window closes, the foe covers up, or swings again.
	if age>react()+.45 or foe.guard>.5 or (foe.attack>=0 and not whiff):
		whiff_seen=-1.0
		return -1
	if not whiff_try or age<react(): return -1
	if me.attack>=0 or me.stun or me.broken or me.guard>.2: return -1
	if me.energy<Boxer.COST[0]: return -1
	var dist=me.pos.distance_to(foe.pos)
	# Out of reach: step in while the attacker is still recovering.
	if dist>1.9: return -2
	# The quick jab beats the recovery; the slower hook only pays off up close after a big miss.
	var hand=1 if whiff_hand>0 and dist<1.6 and me.energy>=Boxer.COST[1] else 0
	whiff_try=false
	return hand

func sample(game):
	var hand=-1
	if game.phase!="fight": return {move=Vector2.ZERO,hand=-1,block=false}
	var me=game.pair[1]
	var foe=game.pair[0]
	var dt=game.DT
	decision-=dt
	cooldown-=dt
	if super_ready<0: super_ready=game.now+rng.randf_range(4.0,8.0)
	if foe.attack>=0 and not foe_was_punching and style=="champ":
		seen.append(mini(foe.attack,2))
		if seen.size()>8: seen.pop_front()
	foe_was_punching=foe.attack>=0
	if charging:
		var reply=load_super(game,me,foe)
		if reply: return reply
	# His wig is lying close by and there is a moment (the other one is not attacking and is
	# either not right on him or busy: stunned, staggering, on the ropes): step over and pick it up
	# (he does on reaching it). Far away, or under attack, he just fights on.
	if me.wig_lost and not me.wig_gone and game.now>=me.wig_land and me.wig_pick<0 and not me.charging_right:
		var busy=foe.stun>0 or foe.stagger>0 or foe.hang>0 or foe.lost>0 or foe.floored
		var moment=foe.attack<0 and not foe.charging_right and (busy or me.pos.distance_to(foe.pos)>1.6)
		if moment and me.pos.distance_to(me.wig_pos)<1.8:
			return {move=me.pos.direction_to(me.wig_pos),hand=-1,block=false}
	if me.wig_pick>=0: return {move=Vector2.ZERO,hand=-1,block=false}
	if me.attack<0 or me.contact<0: followed=false
	elif me.contact>=0 and not followed and foe.hp>0:
		followed=true
		if rng.randf()<FOLLOW[level]:
			var close=me.pos.distance_to(foe.pos)<1.73
			var next_hand=-1
			match me.attack:
				0: next_hand=1 if rng.randf()<.6 and me.energy>=Boxer.COST[1]+4 else 0
				1: next_hand=2 if close and me.energy>=Boxer.COST[2]+4 else -1
			var series=me.profile.signature().hands
			if me.combo>=2 and me.chain.slice(-2)==series.slice(0,2):
				if close or series[2]!=2: next_hand=series[2]
			elif me.combo>0 and me.chain[-1]==series[0]:
				next_hand=series[1]
			if next_hand>=0 and me.energy>=Boxer.COST[next_hand]:
				return {move=me.pos.direction_to(foe.pos)*.2,hand=next_hand,block=false}
	var counter=punish(game,me,foe)
	if counter==-2:
		return {move=me.pos.direction_to(foe.pos)*PACE[level],hand=-1,block=false}
	if counter>=0:
		hand=counter
		blocking=false
		movement=me.pos.direction_to(foe.pos)*.25*PACE[level]
		cooldown=maxf(cooldown,[1.0,.6,.4][level])
		decision=maxf(decision,.06)
		return {move=movement,hand=hand,block=false}
	if decision<=0:
		decision=THINK[level]*rng.randf_range(.8,1.24)
		var dist=me.pos.distance_to(foe.pos)
		var axis=me.pos.direction_to(foe.pos)
		var approach=axis.dot(foe.vel)<-.9
		var threat=foe.attack>=0 and foe.contact<0 and dist<2.52
		var reserve=minf(58.0,me.energy_limit())
		var edge=absf(me.pos.x)>3.55 or absf(me.pos.y)>1.55
		if game.now>=circle_until:
			side=1 if rng.randf()<.5 else -1
			circle_until=game.now+rng.randf_range(.48,1.27)
		var across=axis.orthogonal()*side
		if edge and across.dot(me.pos)>0:
			side=-side
			across=-across
		blocking=false
		movement=Vector2.ZERO
		if me.stun or me.broken:
			movement=-axis*.4
		elif me.energy<Boxer.COST[1]+3 or (me.energy<Boxer.COST[2]+4 and cooldown>0):
			movement=across if edge else -axis
			blocking=threat and me.energy>8
			combo=0
		elif me.attack<0 and (threat or (approach and dist<2.18 and rng.randf()<.4)) and rng.randf()<defend():
			blocking=true
			if level and rng.randf()<.58: movement=across if edge else -axis
		elif me.attack<0 and game.now>=super_ready and me.energy>maxf(Boxer.CHARGE_MIN,reserve-4.0) and dist>1.2 and dist<3.1 and foe.attack<0 and rng.randf()<super_rate()*(3.0 if foe.lost>0 or foe.stun>0 else 1.0):
			# Wind up the super hook from just outside reach, then step in to throw it.
			charging=true
			charge_ticks=0
			return {move=-axis*.2,hand=-1,block=false,hold_right=true}
		elif style=="runner" and dist<1.75 and me.attack<0 and rng.randf()<.7:
			# Too close for him: slide out and round, then come back in with the jab.
			movement=-axis*.7+across*.6
		elif dist>2.04 or me.dir.dot(axis)<.72:
			movement=axis+across*(.16*level if dist>2.7 else .03)
		elif foe.guard>.6 and level>0 and foe.dir.dot(-axis)>.81 and me.energy>=Boxer.COST[1]+4 and rng.randf()<.84:
			movement=across+axis*.38
		elif me.attack<0 and cooldown<=0 and level>0 and dist<2.3 and game.now>feint_shown and rng.randf()<.16:
			# A feint: a sharp half step in with the shoulders, no punch; then the real thing.
			feint_shown=game.now+rng.randf_range(2.0,4.0)
			movement=axis*.65
			decision=minf(decision,.16)
		elif me.attack<0 and cooldown<=0 and rng.randf()<press() and not (game.now>=super_ready and me.energy<reserve):
			# (When a super hook is due, he holds his punches a moment to save the stamina for it.)
			var close=dist<1.73
			var flank=foe.dir.dot(-axis)<.82
			var roll=rng.randf()
			if style=="runner": roll=roll*1.6+.35   # mostly the jab, from range
			elif style=="slugger": roll*=.7
			if close and me.energy>=Boxer.COST[2]+4 and roll<.33 and not flank: hand=2
			elif me.energy>=Boxer.COST[1]+4 and (flank or roll<.63): hand=1
			else: hand=0
			cooldown=[1.44,.81,.52][level]*rng.randf_range(.88,1.32)*STYLE_COOL.get(style,1.0)
			combo+=1
			if combo>level+1:
				cooldown+=.44
				combo=0
			movement=axis*.25
		elif me.attack<0 and style=="pressure":
			movement=axis*.55+across*.25
		elif me.attack<0:
			movement=across*.54 if edge or rng.randf()<.55 else -axis*.35
			blocking=dist<1.97 and rng.randf()<defend()*.65
		if blocking and dist<1.55 and me.energy>20 and rng.randf()<SHOVE[level]: tap=axis
		elif me.energy<18 and dist<1.6 and level>0 and rng.randf()<.25: tap=-axis
		if movement==Vector2.ZERO and not blocking:
			# Never planted: a little drift in and out and round him while he waits.
			movement=(across*.6*sin(game.now*.7+me.id)+axis*.45*sin(game.now*1.1))*.28
		if edge and movement.dot(me.pos)>0: movement=across
		movement=movement.limit_length()*PACE[level]
	# After one low blow he stays off the body for the rest of the bout: never a second foul, on any level.
	var cmd={move=movement,hand=hand,block=blocking,low=hand>=0 and rng.randf()<BODY[level],groin=hand>=0 and me.fouls==0 and rng.randf()<GROIN[level],double=tap}
	tap=Vector2.ZERO
	return cmd

# Holding the super hook: keep a little room while it loads, step in once it is ready, throw it
# in range (or anyway if it has been held too long). A hit that breaks the wind-up ends the try.
func load_super(game,me,foe):
	charge_ticks+=1
	if charge_ticks>2 and not me.charging_right:
		charging=false
		super_ready=game.now+super_rest()*rng.randf_range(.8,1.3)
		return null
	var dist=me.pos.distance_to(foe.pos)
	var axis=me.pos.direction_to(foe.pos)
	var ready=me.charge_time>=1.0
	if ready and (dist<2.0 or me.charge_time>2.4):
		charging=false
		super_ready=game.now+super_rest()*rng.randf_range(.8,1.3)
		return {move=axis*.3,hand=1,block=false,hold_right=false,release_right=true}
	var step=axis*.5 if ready else (-axis*.3 if dist<1.6 else axis.orthogonal()*.3)
	return {move=step*PACE[level],hand=-1,block=false,hold_right=true}
