extends SceneTree
const Bout=preload("res://bout.gd")
var failures=0
var total=0
func check(ok,desc):
	total+=1
	if not ok:
		failures+=1
		printerr("FAIL ",desc)

func frame(move=Vector2.ZERO,hand=-1,block=false):
	return {move=move,hand=hand,block=block}

func attack(dist,h,expect,block=false,dodge=false):
	var game=Bout.new()
	game.begin()
	game.pair[0].pos.x=-dist/2
	game.pair[1].pos.x=dist/2
	var events=[]
	game.event.connect(func(k,_b,_s):
		if k in ["hit","block"]: events.append(k))
	for n in 95:
		game.now=n*Bout.DT
		game.simulate([frame(Vector2.ZERO,h if n==0 else -1),frame(Vector2.UP if dodge else Vector2.ZERO,-1,block)])
	check("".join(events)==expect,[dist,h,expect,events])
	var stain=[0,0]
	if expect=="hit": stain[mini(1,h)]=1
	check(game.pair[0].wrap_hits==stain and game.pair[1].wrap_hits==[0,0],["only clean hits stain the striking hand",h,expect])

func more_tests():
	var idle=frame()
	for sign_y in [-1,1]:
		var match_game=Bout.new()
		match_game.begin()
		match_game.pair[0].pos.x=-1.52
		match_game.pair[1].pos.x=0
		for n in 160:
			var move=Vector2(1 if n>15 and n<90 else 0,sign_y if n<64 else 0)
			match_game.now=n*Bout.DT
			match_game.simulate([frame(move,1 if n==90 else -1),frame(Vector2.ZERO,-1,true)])
		check(match_game.pair[1].flank and match_game.pair[1].received==1,["flank",match_game.pair[1].flank,match_game.pair[1].received,match_game.pair[0].pos,match_game.pair[0].dir])
	for h in 2:
		var g=Bout.new()
		g.begin()
		for n in 350:
			var strike=n in [40,145,250]
			if strike:
				g.pair[0].pos.x=-.85
				g.pair[1].pos.x=.85
			g.now=n*Bout.DT
			g.simulate([frame(Vector2.ZERO,h if strike else -1),frame(Vector2.ZERO,-1,true)])
		check(g.pair[1].hp<100 and g.pair[1].hp>96 and not g.pair[1].received,"chip")
	for i in 2:
		var g=Bout.new()
		g.begin()
		var a=g.pair[i]
		var b=g.pair[1-i]
		var s=1-2*i
		b.pos.x=0
		var minimum=100.0
		for step in [[Vector2.UP,68],[Vector2.ZERO,28],[Vector2.RIGHT*s,122],[Vector2.ZERO,28],[Vector2.DOWN,62],[Vector2.ZERO,26],[Vector2.ZERO,90,0],[Vector2.DOWN,71],[Vector2.ZERO,28],[Vector2.LEFT*s,122],[Vector2.ZERO,28],[Vector2.UP,65],[Vector2.ZERO,26]]:
			for j in step[1]:
				var inputs=[idle,idle]
				inputs[i]=frame(step[0],0 if step.size()==3 and not j else -1)
				g.now+=Bout.DT
				g.simulate(inputs)
				minimum=minf(minimum,a.pos.distance_to(b.pos))
			if step.size()==3:
				check(a.pos.x*s>0 and b.received==1,"pass and turn")
				b.pos=Vector2.ZERO
		check(minimum>1.434 and a.pos.x*s<0 and absf(a.pos.y)<.42,"orbit")
	for difficulty in 3:
		var g=Bout.new()
		g.begin()
		var ai=preload("res://bot.gd").new()
		g.phase="fight"
		ai.reset(difficulty,405)
		for n in 3600:
			g.tick([idle,ai.sample(g)])
			if g.phase!="fight": break
		print("Bot ",difficulty," hits ",g.pair[0].received," elapsed ",g.now)
		check(g.pair[0].received>=3 and g.pair[1].hp==100,"AI")
	# A whiffed punch should get countered far more often by the hard bot than by the easy one.
	var punished=[0,0,0]
	for difficulty in 3:
		for trial in 20:
			for h in 2:
				var g=Bout.new()
				g.begin()
				g.phase="fight"
				g.pair[0].pos.x=-1.3
				g.pair[1].pos.x=1.3
				var ai=preload("res://bot.gd").new()
				ai.reset(difficulty,trial)
				var a=g.pair[0]
				for n in 150:
					var cmd=ai.sample(g)
					# The bot only acts once the punch has visibly missed.
					if n==0 or (a.attack>=0 and a.t<=preload("res://boxer.gd").LAND[a.attack]+.017): cmd=frame()
					g.tick([frame(Vector2.ZERO,h if n==0 else -1),cmd])
				check(g.pair[1].received==0,"whiff misses")
				if g.pair[0].received: punished[difficulty]+=1
	print("Whiff punished ",punished," of 40")
	check(punished[2]>=28 and punished[2]>punished[0]+12,"whiff punish")
	var pad=preload("res://controls.gd").new()
	pad.layout(Rect2(0,0,1280,720))
	pad.touch(1,pad.stick+Vector2.RIGHT*pad.radius,true,true)   # a full push of the stick
	# Layout: 0 jab, 1 right hook (thrown on release, held to charge), 2 guard, 3 uppercut.
	pad.touch(2,pad.centers[2],true,true)
	var cmd=pad.sample()
	check(cmd.block and cmd.move.x>.99,"simultaneous movement and guard")
	pad.touch(2,Vector2.ZERO,false,true)
	for pair in [[0,0],[3,2]]:
		pad.touch(5,pad.centers[pair[0]],true,true)
		cmd=pad.sample()
		check(cmd.hand==pair[1] and cmd.move.x>.99 and not cmd.block and pad.sample().hand==-1,"multitouch attack")
		pad.touch(5,pad.centers[pair[0]],false,true)
	pad.touch(5,pad.centers[1],true,true)
	cmd=pad.sample()
	check(cmd.hold_right and cmd.hand==-1 and cmd.move.x>.99,"hook button holds")
	pad.touch(5,pad.centers[1],false,true)
	cmd=pad.sample()
	check(cmd.hand==1 and cmd.release_right,"hook thrown on release")
	pad.touch(5,pad.centers[1],true,true)
	var cancel=InputEventScreenTouch.new()
	cancel.index=5
	cancel.canceled=true
	pad.handle(cancel,true)
	cmd=pad.sample()
	check(cmd.hand==-1 and not cmd.hold_right and not cmd.release_right,"cancel touch without firing")
	pad.clear()
	check(not pad.sample().move,"release")
	var frames=preload("res://commands.gd").new()
	check(frames.accept(0,[5,0,0,2,0],4) and not frames.accept(0,[5,0,0,2,0],4),"sequence")
	check(frames.take(0,5).hand==2 and frames.take(0,6).hand==-1,"no repeated attacks")
	check(not frames.accept(0,[7,128,0,1,1],7),"range")

func floor_fighter(victim):
	var g=Bout.new()
	g.begin()
	g.phase="fight"
	g.pair[victim].hp=1
	g.pair[0].pos.x=-.8
	g.pair[1].pos.x=.8
	var inputs=[frame(),frame()]
	inputs[1-victim]=frame(Vector2.ZERO,1)
	g.tick(inputs)
	for n in 110: g.tick([frame(),frame()])
	return g

func knockdown_tests():
	var idle=[frame(),frame()]
	# A jab never floors anyone, even on empty health.
	var j=Bout.new()
	j.begin()
	j.phase="fight"
	j.pair[1].hp=.5
	j.pair[0].pos.x=-.8
	j.pair[1].pos.x=.8
	j.tick([frame(Vector2.ZERO,0),frame()])
	for n in 60: j.tick(idle)
	check(j.phase=="fight" and j.pair[1].received==1 and j.pair[1].hp>0,"jab cannot knock down")
	# The bot always gets up from its first knockdown, with some health back.
	var g=floor_fighter(1)
	# A hook to the head with nothing left puts him down: on one knee or flat on his back.
	check(g.phase=="down" and g.downed==1 and (g.pair[1].kneel>.3 or g.pair[1].knockdown_fall),"knockdown starts")
	for n in 1500:
		g.tick(idle)
		if g.phase=="fight": break
	check(g.phase=="fight" and g.pair[1].hp==40 and not g.pair[1].floored and g.pair[1].knockdowns==1,"bot gets up")
	# A player who does not tap is counted out.
	g=floor_fighter(0)
	for n in 1700: g.tick(idle)
	check(g.phase=="end" and g.winner==1 and g.knockout,"counted out")
	# Tapping fills the bar and gets the player up.
	g=floor_fighter(0)
	for n in 1500:
		g.tick([frame(Vector2.ZERO,0 if n%14==0 else -1),frame()])
		if g.phase=="fight": break
	check(g.phase=="fight" and g.pair[0].hp==40,"player gets up")
	# Jab then hook in a chain is a named combination and hits harder.
	g=Bout.new()
	g.begin()
	g.phase="fight"
	g.pair[0].pos.x=-.75
	g.pair[1].pos.x=.75
	var names=[]
	var striker=g.pair[0]
	g.event.connect(func(k,_b,_s): if k=="hit": names.append(striker.combo_name))
	for n in 140:
		g.pair[1].pos=Vector2(.75,0)
		g.tick([frame(Vector2.ZERO,0 if n==0 else (1 if n>=30 and n<40 else -1)),frame()])
	check(names.size()==2 and names[1]=="ДВОЙКА" and g.pair[0].combo==2,["combo",names])
	# Hit clean against the ropes: hangs on them for a moment, no punching meanwhile.
	g=Bout.new()
	g.begin()
	g.phase="fight"
	g.pair[0].pos=Vector2(2.9,0)
	g.pair[1].pos=Vector2(4.0,0)
	g.pair[0].dir=Vector2.RIGHT
	g.pair[1].dir=Vector2.LEFT
	for n in 40: g.tick([frame(Vector2.ZERO,1 if n==0 else -1),frame()])
	check(g.pair[1].hang>0 and g.pair[1].rope_n==Vector2.RIGHT,"rope hang")
	for n in 10: g.tick([frame(),frame(Vector2.ZERO,0)])
	check(g.pair[1].attack<0,"no punching while hanging")
	for n in 400: g.tick(idle)
	check(g.pair[1].hang==0 and g.pair[1].hang_w==0,"pushes off the ropes")

func recovery_tests():
	var g=Bout.new()
	g.begin()
	g.phase="fight"
	for fighter in g.pair:
		for health in [100,50,40,30,10,3,2,1,.4]:
			fighter.hp=health
			fighter.energy=0
			fighter.pain=g.now
			for i in 650: fighter.advance(g.pair[1-fighter.id],frame(),g.now,g.notify)
			check(is_equal_approx(fighter.energy,clampf(health+50,51,100)),["limit",health])
	g.reset(true)
	check(is_equal_approx(g.pair[0].energy,74.4),"round recovery limit")
	var victim=g.pair[1]
	victim.hp=0
	victim.launch(Vector2.RIGHT,15,1)
	var peaks=[0,0]
	var climbing=[false,false]
	for i in 320:
		var before=[victim.heel_height(0),victim.heel_height(1)]
		victim.fly(g.notify)
		if not victim.landed: continue
		for j in 2:
			var up=victim.heel_height(j)>before[j]
			if up and not climbing[j]: peaks[j]+=1
			climbing[j]=up
			if victim.shoe_release[j]>=0 and (peaks[j]!=2 or victim.heel_height(j)>0):
				check(false,"early boot release")
				return
	check(peaks==[2,2] and victim.shoe_release.min()>0,"boots release after two bounces")

func last_hp_tests():
	var g=Bout.new()
	g.begin()
	g.phase="fight"
	var a=g.pair[0]
	var b=g.pair[1]
	a.hp=1
	a.energy=51
	b.energy=51
	a.pain=g.now
	for i in 65: g.tick([frame(),frame()])
	check(a.exhaustion==1 and b.exhaustion==0 and a.slip.length()>.05,"sway at one HP")
	g.tick([frame(Vector2.ZERO,0),frame(Vector2.ZERO,0)])
	for i in 12: g.tick([frame(),frame()])
	check(a.attack==0 and a.t<b.t,"slower jab at one HP")
	for i in 100: g.tick([frame(),frame()])
	for i in 28: g.tick([frame(Vector2.ZERO,-1,true),frame()])
	check(a.guard>.9,"can defend at one HP")
	# Worn out grows from 10 HP down: strong at 5, gone above 10.
	a.hp=5
	for i in 60: g.tick([frame(),frame()])
	check(a.exhaustion>.6 and a.exhaustion<.95,"strong sway at five HP")
	a.hp=20
	for i in 60: g.tick([frame(),frame()])
	check(a.exhaustion==0,"balance restored")

func combo_and_evade_tests():
	# A punch thrown inside a combination travels faster than a fresh one.
	var g=Bout.new()
	g.begin()
	g.phase="fight"
	var a=g.pair[0]
	a.combo=2
	a.last_hit=g.now
	g.pair[0].pos=Vector2(-3,0)
	g.pair[1].pos=Vector2(3,0)
	g.tick([frame(Vector2.ZERO,0),frame()])
	for i in 10: g.tick([frame(),frame()])
	var fast=a.t
	var h=Bout.new()
	h.begin()
	h.phase="fight"
	h.pair[0].pos=Vector2(-3,0)
	h.pair[1].pos=Vector2(3,0)
	h.tick([frame(Vector2.ZERO,0),frame()])
	for i in 10: h.tick([frame(),frame()])
	check(fast>h.pair[0].t*1.2,"combo punches are faster")
	# Behind the guard he slips an incoming jab and bobs under a hook.
	for hand in [0,1]:
		var e=Bout.new()
		e.begin()
		e.phase="fight"
		e.pair[0].pos=Vector2(-.8,0)
		e.pair[1].pos=Vector2(.8,0)
		for i in 20: e.tick([frame(),frame(Vector2.ZERO,-1,true)])
		e.tick([frame(Vector2.ZERO,hand),frame(Vector2.ZERO,-1,true)])
		var most=0.0
		for i in 40:
			e.tick([frame(),frame(Vector2.ZERO,-1,true)])
			most=maxf(most,e.pair[1].evade)
		check(most>.6 and e.pair[1].evade_kind==hand,"guard reacts to the punch")

# Supers need power 90: give a fighter just that (a copy, the roster stays as it is).
func super_ready(b):
	b.profile=b.profile.duplicate()
	b.profile.power=maxf(b.profile.power,.9)

func fight_at(gap):
	var g=Bout.new()
	g.begin()
	g.phase="fight"
	g.pair[0].pos=Vector2(-gap*.5,0)
	g.pair[1].pos=Vector2(gap*.5,0)
	for i in 20: g.tick([frame(),frame()])
	return g

func arrows_and_foul_tests():
	# Guard up and a double tap forward: both gloves shove him back with his guard knocked open.
	var g=fight_at(1.3)
	var e0=g.pair[0].energy
	for i in 10: g.tick([frame(Vector2.ZERO,-1,true),frame()])
	var cmd=frame(Vector2.ZERO,-1,true)
	cmd.double=Vector2.RIGHT
	g.tick([cmd,frame()])
	check(g.pair[0].shove_t>0 and g.pair[1].broken>0 and g.pair[1].vel.x>3,"shove pushes him off")
	for i in 40: g.tick([frame(),frame()])
	check(g.pair[1].pos.x>1.2,"shoved back a step")
	# Without the guard a double tap forward is no shove.
	g=fight_at(1.3)
	cmd=frame()
	cmd.double=Vector2.RIGHT
	g.tick([cmd,frame()])
	check(g.pair[0].shove_t==0,"no shove without the guard")
	# Double tap away hops back; up or down steps aside.
	g=fight_at(2.0)
	cmd=frame()
	cmd.double=Vector2.LEFT
	g.tick([cmd,frame()])
	check(g.pair[0].vel.x<-4,"hop back")
	g=fight_at(2.0)
	cmd=frame()
	cmd.double=Vector2.DOWN
	g.tick([cmd,frame()])
	check(g.pair[0].vel.y>4,"step aside")
	# Down arrow with the jab: it goes to the body.
	seed(3)
	var body=0
	for n in 6:
		g=fight_at(1.6)
		cmd=frame(Vector2.ZERO,0)
		cmd.low=true
		g.tick([cmd,frame()])
		check(g.pair[0].low_attack,"body jab thrown low")
		var e1=g.pair[1].energy
		for i in 60:
			g.tick([frame(),frame()])
		if g.pair[1].received==1 and g.pair[1].energy<e1-3: body+=1
	check(body>=4,"body jab lands and drains stamina")
	# ▼ + punch into a covered-up fighter is a clean body shot, never a foul.
	var clean=true
	for n in 8:
		g=fight_at(1.5)
		for i in 10: g.tick([frame(),frame(Vector2.ZERO,-1,true)])
		cmd=frame(Vector2.ZERO,n%2)
		cmd.low=true
		g.tick([cmd,frame(Vector2.ZERO,-1,true)])
		for i in 80:
			g.tick([frame(),frame(Vector2.ZERO,-1,true)])
			if g.phase=="foul": clean=false
	check(clean,"plain body shot never fouls")
	# A body hook into a fighter bobbing under it behind his guard: a low blow; the clock stops,
	# he doubles over, then the bout goes on. The third one disqualifies.
	var fouls=0
	var resumed=false
	var bent=0.0
	g=fight_at(1.5)
	for n in 40:
		if g.phase=="end": break
		g.pair[0].pos=Vector2(-.75,0)
		g.pair[1].pos=Vector2(.75,0)
		g.pair[0].energy=100
		for i in 10: g.tick([frame(),frame(Vector2.ZERO,-1,true)])
		cmd=frame(Vector2.ZERO,1)
		cmd.groin=true
		g.tick([cmd,frame(Vector2.ZERO,-1,true)])
		for i in 80:
			g.tick([frame(),frame(Vector2.ZERO,-1,true)])
			if g.phase=="foul": break
		if g.phase=="foul":
			fouls+=1
			var clock=g.remaining
			for i in 1200:   # a right-hand low blow keeps him down longer
				if g.phase!="foul": break
				bent=maxf(bent,g.pair[1].groin)
				g.tick([frame(Vector2.ZERO,0),frame(Vector2.ZERO,0)])
			check(g.remaining==clock or g.phase=="end","clock stops for the foul")
			if g.phase=="fight": resumed=true
	check(fouls==2 and bent>.9,"low blows double him over")
	check(resumed,"bout goes on after a low blow")
	check(g.phase=="end" and g.dq and g.winner==1,"second low blow disqualifies")
	var stopped=g.pair[1].pos
	for i in 420: g.tick([frame(),frame()])
	check(g.pair[1].pos==stopped and g.pair[1].kneel==0 and g.pair[1].groin==0,"DQ victim recovers in place")

func ending_tests():
	# Decision, DQ (victim still on his knee) and draw: the winner celebrates, the loser kneels, the card fades in.
	for kind in 3:
		var g=fight_at(1.6)
		if kind==1: g.pair[0].kneel=1.0
		g.finish(-1 if kind==2 else 0,false)
		var won=0.0
		var lost=0.0
		var inside=true
		for i in 960:
			g.tick([frame(),frame()])
			if kind<2:
				won=maxf(won,g.pair[0].victory)
				lost=maxf(lost,g.pair[1].defeat)
			for a in g.pair: inside=inside and absf(a.pos.x)<=preload("res://boxer.gd").LIMIT.x+.01 and absf(a.pos.y)<=preload("res://boxer.gd").LIMIT.y+.01
		check(g.card_alpha()>.99,"results card shows after the celebration")
		check(inside,"victory lap stays inside the ropes")
		if kind<2: check(won>.99 and lost>.99 and g.pair[0].kneel==0.0,"winner celebrates, loser kneels")

func bot_foul_tests():
	# Once the bot has fouled, it throws no more body punches, so it can never foul twice.
	for level in 3:
		var g=fight_at(1.4)
		var b=preload("res://bot.gd").new()
		b.reset(level,7)
		g.pair[1].fouls=1
		var low=0
		for i in 6000:
			var cmd=b.sample(g)
			if cmd.get("groin",false): low+=1
			g.tick([frame(),cmd])
			if g.phase!="fight": break
		check(low==0,"bot never goes low after a foul")

func auto_release_tests():
	# Holding the hook button: the super hook fires by itself at 2 s; letting go later throws nothing more.
	var g=fight_at(3.0)
	super_ready(g.pair[0])
	var hold=frame()
	hold.hold_right=true
	var fired=-1.0
	for i in 300:
		g.tick([hold,frame()])
		if g.pair[0].attack==1 and g.pair[0].charged_attack and fired<0: fired=g.now
	check(fired>0,"super hook fires by itself")
	for i in 120: g.tick([hold,frame()])
	var rel=frame(Vector2.ZERO,1)
	rel.release_right=true
	g.tick([rel,frame()])
	for i in 5: g.tick([frame(),frame()])
	check(g.pair[0].attack<0,"release after the auto throw does nothing")
	# Under power 90 there is no super: holding the button charges nothing.
	g=fight_at(3.0)
	g.pair[0].profile=g.pair[0].profile.duplicate()
	g.pair[0].profile.power=.85
	var weak=false
	for i in 300:
		g.tick([hold,frame()])
		if g.pair[0].charging_right or g.pair[0].charged_attack: weak=true
	check(not weak,"no super under power 90")

func wig_tests():
	for striker in 2:
		for mode in ["normal","miss","block","super","drive"]:
			var g=Bout.new()
			g.rng.seed=1234
			g.choose(0,1)
			g.choose(1,1)
			g.begin()
			g.phase="fight"
			var gap=3.0 if mode=="miss" else 1.66
			g.pair[0].pos.x=-gap*.5
			g.pair[1].pos.x=gap*.5
			var attacker=g.pair[striker]
			var victim=g.pair[1-striker]
			super_ready(attacker)
			for i in 255:
				var inputs=[frame(),frame()]
				var right=inputs[striker]
				if mode!="normal": right.hold_right=i>=52 and i<195
				if i==195:
					right.hand=1
					right.release_right=mode!="normal"
				if mode=="drive" and i>=190: right.move=attacker.dir
				inputs[1-striker].block=mode=="block"
				g.tick(inputs)
			var hit=mode in ["super","drive"]
			check(not attacker.wig_lost and victim.wig_lost==hit,["wig",mode,striker])
			if mode=="normal": check(victim.received==1,"ordinary right hit")
			if mode=="block": check(victim.hp<100 and not victim.received,"super hit the guard")
			if hit:
				g.phase="break"
				g.begin(true)
				check(g.pair[1-striker].wig_lost and not g.pair[striker].wig_lost,"bare until the bell")
				g.phase="end"
				g.begin()
				check(not g.pair[1-striker].wig_lost,"wig restored for rematch")

# The wig on the canvas: shoved by bodies (never overlapped), lost past the ropes, picked up by the pickle.
# Knocked off anywhere, even against the ropes or in a corner, it lands inside the ring.
func wig_landing_tests():
	var landed=0
	for spot in [Vector2(3.3,1.5),Vector2(-3.3,-1.5),Vector2(3.4,-1.6),Vector2(0,1.7),Vector2(-3.5,0),Vector2(0,0)]:
		for facing in [1.0,-1.0]:
			var g=Bout.new()
			g.rng.seed=99
			g.choose(0,0)
			g.choose(1,1)
			g.begin()
			g.phase="fight"
			var a=g.pair[0]
			var v=g.pair[1]
			v.pos=spot
			a.pos=spot-Vector2(1.66*facing,0)
			a.dir=Vector2(facing,0)
			v.dir=-a.dir
			super_ready(a)
			for i in 255:
				var inputs=[frame(),frame()]
				inputs[0].hold_right=i>=52 and i<195
				if i==195:
					inputs[0].hand=1
					inputs[0].release_right=true
				g.tick(inputs)
			landed+=int(v.wig_lost)
			if not v.wig_lost: continue
			for i in 240:
				if g.phase!="fight": break
				g.tick([frame(),frame()])
			check(not v.wig_gone and absf(v.wig_pos.x)<v.LIMIT.x and absf(v.wig_pos.y)<v.LIMIT.y,["wig lands in the ring",spot,facing,v.wig_pos])
	check(landed>=8,["supers that knocked the wig off",landed])

# The bot goes for his own wig and puts it back on.
func wig_bot_tests():
	var bot=preload("res://bot.gd").new()
	bot.reset(1,7)
	var g=Bout.new()
	g.choose(0,0)
	g.choose(1,1)
	g.begin()
	g.phase="fight"
	var p=g.pair[1]
	g.pair[0].pos=Vector2(-3.0,1.5)
	p.pos=Vector2(2.5,-1.2)
	p.wig_lost=true
	p.wig_pos=Vector2(1.5,-.4)
	p.wig_land=g.now
	for i in 900:
		g.tick([frame(),bot.sample(g)])
		if not p.wig_lost: break
	check(not p.wig_lost,"bot fetches his wig lying close by")
	# Far off he leaves it be.
	g=Bout.new()
	g.choose(0,0)
	g.choose(1,1)
	g.begin()
	g.phase="fight"
	p=g.pair[1]
	g.pair[0].pos=Vector2(3.0,1.5)
	p.pos=Vector2(2.5,-1.2)
	p.wig_lost=true
	p.wig_pos=Vector2(-3.0,1.0)
	p.wig_land=g.now
	for i in 120: g.tick([frame(),bot.sample(g)])
	check(p.wig_lost and p.wig_pick<0,"bot leaves a far wig alone")

# Five lefts in a row make him sick; the referee then lets it go on or stops it.
func sick_run(hp_left,seed):
	var g=Bout.new()
	g.rng.seed=seed
	g.choose(0,0)
	g.choose(1,2)
	g.begin()
	g.phase="fight"
	g.referee_enabled=true
	var a=g.pair[0]
	var v=g.pair[1]
	a.pos=Vector2(-.65,0)
	v.pos=Vector2(.65,0)
	v.hp=hp_left
	var started=-1
	var overlap=false
	for i in 2400:
		var hand=0 if g.phase=="fight" and i%56==0 else -1
		var chase=a.pos.direction_to(v.pos)*.7 if g.phase=="fight" and a.pos.distance_to(v.pos)>1.3 else Vector2.ZERO
		g.tick([frame(chase,hand),frame()])
		if g.phase=="sick" and started<0: started=i
		if g.phase=="sick":
			var reach=v.pos+v.dir*.85*v.sick
			var near=Geometry2D.get_closest_point_to_segment(a.pos,v.pos,reach)
			if a.pos.distance_to(near)<a.profile.body_radius+v.profile.body_radius-.02: overlap=true
			# Nor through the referee (his roll and arms), standing or folded over.
			var ref=Vector2(g.referee_x,g.referee_z)
			if ref.distance_to(a.pos)<a.profile.body_radius+g.REF_BODY-.03: overlap=true
			var vnear=Geometry2D.get_closest_point_to_segment(ref,v.pos,reach)
			if ref.distance_to(vnear)<v.profile.body_radius+g.REF_BODY-.03: overlap=true
		if started>=0 and g.phase!="sick": break
	return [g,started,overlap]

func sick_tests():
	var run=sick_run(100.0,3)
	var g=run[0]
	check(run[1]>=0,"six lefts in a row: sick")
	check(not run[2],"nobody walks through the sick man")
	check(g.phase in ["fight","end"],["sick resolves",g.phase])
	check(g.pair[1].knockdowns==1,"sick counts as a knockdown")
	run=sick_run(12.0,3)
	g=run[0]
	check(run[1]>=0 and g.phase=="end" and g.winner==0 and g.knockout,["badly hurt: stopped, the puncher wins",g.phase,g.winner])
	var went_on=false
	for seed in 6:
		run=sick_run(100.0,seed+10)
		if run[0].phase=="fight": went_on=true
	check(went_on,"fresh: he is usually let go on")
	# Sick right by the ropes, facing them: head, wig and held-out glove stay off them.
	for side in [1.0,-1.0]:
		var g2=Bout.new()
		g2.rng.seed=5
		g2.choose(0,0)
		g2.choose(1,1)
		g2.begin()
		g2.phase="fight"
		g2.referee_enabled=true
		var v=g2.pair[1]
		v.pos=Vector2(3.9*side,.5)
		v.dir=Vector2(side,0)
		g2.pair[0].pos=Vector2(1.6*side,-.6)
		g2.start_sick(v)
		var worst=-INF
		for i in 900:
			if g2.phase!="sick": break
			g2.tick([frame(),frame()])
			var front=v.pos+v.dir*(.95*v.sick+.25)
			worst=maxf(worst,absf(front.x)-(v.ROPE.x-.42))
		check(worst<.02,["sick man kept off the ropes",side,worst])

func wig_floor_tests():
	var g=Bout.new()
	g.choose(0,0)
	g.choose(1,1)
	g.begin()
	g.phase="fight"
	g.referee_enabled=false
	var p=g.pair[1]
	var s=g.pair[0]
	p.pos=Vector2(-3.5,-1.6)
	s.pos=Vector2(0,0)
	p.wig_lost=true
	p.wig_pos=Vector2(1.2,0)
	p.wig_land=g.now
	var overlap=false
	for i in 600:
		g.tick([frame(Vector2.RIGHT),frame()])
		if not p.wig_gone and s.pos.distance_to(p.wig_pos)<s.profile.body_radius+p.WIG_R-.02: overlap=true
		if p.wig_gone: break
	check(not overlap,"wig is shoved, never walked through")
	check(p.wig_gone and p.wig_lost,"wig shoved off the ring")
	g=Bout.new()
	g.choose(0,0)
	g.choose(1,1)
	g.begin()
	g.phase="fight"
	g.referee_enabled=false
	p=g.pair[1]
	g.pair[0].pos=Vector2(-3.5,-1.6)
	p.pos=Vector2(.5,0)
	p.wig_lost=true
	p.wig_pos=Vector2(1.9,0)
	p.wig_land=g.now
	var started=false
	for i in 480:
		g.tick([frame(),frame(Vector2.RIGHT)])
		started=started or p.wig_pick>=0
	check(started and not p.wig_lost and p.wig_pick<0,"pickle picks his wig up and puts it on")

func ring_tests():
	var doll=preload("res://doll.gd")
	var boxer=Bout.new().pair[0]
	var ropes=[]
	for axis in 2:
		for side in [-1,1]:
			ropes.append({at=0.0,sag=0.0,bend=0.0})
			var c=Vector3.AXIS_X if axis==0 else Vector3.AXIS_Z
			var fist=Vector3(.6,1.31,-.5)
			fist[c]=side*boxer.ROPE[axis]
			boxer.fists[1]=fist
			boxer.clamp_gloves_to_ropes()
			check(absf(boxer.fists[1][c])<absf(fist[c]) and boxer.fists[1].y==fist.y,"rope axes")
			check(boxer.rope_push[ropes.size()-1]>0,"rope yields")
	for hand in 2:
		var shape=preload("res://glove_shape.gd").mesh(hand)
		var verts=shape.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for n in 12:
			var axes=Basis.from_euler(Vector3(n*.82,n*.53,n*.31)).scaled(Vector3.ONE*1.09)
			var corner=Vector3(4.65*(-1 if n%2 else 1),.12+n*.14,2.52*(-1 if n%3 else 1))
			var center=doll.ring_clearance(corner,axes,hand,ropes)
			var clear=true
			for v in verts:
				var q=center+axes*v
				if q.y<.002 or (absf(q.x)>4.485 and absf(q.z)>2.394): clear=false
				for line in 4:
					var dy=q.y-(boxer.ROPE_LOW+boxer.ROPE_STEP*line)
					if absf(dy)>=boxer.ROPE_RADIUS: continue
					if absf(q.x)>boxer.ROPE.x-boxer.ROPE_RADIUS or absf(q.z)>boxer.ROPE.y-boxer.ROPE_RADIUS: clear=false
			check(clear,["glove at ropes, floor and corner pad",hand,n])

func language_tests():
	var L=preload("res://i18n.gd")
	var was=L.lang
	L.cache.clear()
	L.lang="en"
	check(L.t("НАЧАТЬ БОЙ")=="START FIGHT","English button")
	check(L.t("Л")=="L" and L.t("П")=="R","short pad labels only as whole words")
	check(L.t("ГОРЧИЦА берёт раунд  ·  +24 здоровья")=="MUSTARD takes the round  ·  +24 health","status with a name")
	check(L.t("ТРОЙКА!   КОМБО ×3")=="THREE!   COMBO ×3","combo call")
	check(L.t("ГОРЯЧАЯ ТРОЙКА")=="HOT THREE","signature in capitals")
	check(L.t("Кукурузина")=="Corn","fighter five")
	for item in preload("res://gear.gd").ITEMS:
		check(L.t(item.name)!=item.name and L.t(item.line)!=item.line,item.id)
	check(L.t("Сосиска")=="Sausage","fighter name in title case")
	check(L.t("РАУНД  2 / 3")=="ROUND  2 / 3","round counter")
	# Every line the game writes must come out without Cyrillic in English.
	var left=[]
	var cyrillic=RegEx.create_from_string("[а-яё]")
	for phrase in L.PHRASES:
		if cyrillic.search(L.t(phrase).to_lower()): left.append(phrase)
	check(left.is_empty(),"all phrases translated "+str(left))
	L.lang="ru"
	L.cache.clear()
	check(L.t("НАЧАТЬ БОЙ")=="НАЧАТЬ БОЙ","Russian unchanged")
	L.lang=was
	L.cache.clear()

func directional_tests():
	var pad=preload("res://controls.gd").new()
	var wire=preload("res://netplay.gd").new()
	var replay=preload("res://replay.gd").new()
	pad.layout(Rect2(0,0,1280,720))
	pad.touch(1,pad.stick+Vector2.DOWN*pad.radius,true,true)
	pad.touch(2,pad.centers[2],true,true)
	var cmd=wire._unpack_input(wire._pack_input(pad.sample()))
	var cover=replay.command(replay.command_row(cmd))
	check(cover.low and cover.block and cover.move.y>.99,"low guard survives both network formats")
	for hand in 3:
		for body in [true,false]:
			var g=fight_at(1.53)
			var events=[]
			g.event.connect(func(k,_b,_s):
				if k in ["block","hit"]: events.append(k))
			for j in 35: g.tick([frame(),cover])
			var b=g.pair[1]
			check(b.low_guard>.99 and b.fists[0].y<b.torso.y+.2 and absf(b.pos.y)<.01,"planted rib guard")
			var punch=frame(Vector2.DOWN if body else Vector2.ZERO,hand)
			punch.low=body
			g.tick([punch,cover])
			for j in 65: g.tick([frame(),cover])
			check(events==(["block"] if body else ["hit"]),["rib guard",hand,body,events])
	for s in [-1,1]:
		for hand in 3:
			var g=fight_at(1.65)
			pad.clear()
			var v=Vector2(s,1).normalized()
			pad.touch(1,pad.stick+v*pad.radius,true,true)
			pad.touch(2,pad.centers[[0,1,3][hand]],true,true)
			if hand==1: pad.touch(2,Vector2.ZERO,false,true)
			cmd=replay.command(replay.command_row(wire._unpack_input(wire._pack_input(pad.sample()))))
			g.tick([cmd,frame()])
			for i in 12: g.tick([pad.sample(),frame()])
			var a=g.pair[0]
			check(a.attack==hand and not a.low_attack and a.slip.dot(v)>.2 and absf(a.slip.cross(v))<.01,["diagonal attack",s,hand])
	wire.free()

func rope_follow_up_tests():
	for s in [-1,1]:
		for heavy in [true,false]:
			var g=fight_at(2)
			g.referee_enabled=true
			var a=g.pair[0]
			var b=g.pair[1]
			a.pos=Vector2(1.2*s,0)
			b.pos=Vector2(4.0*s,0)
			a.dir=Vector2(s,0)
			b.dir=-a.dir
			g.referee_x=2.66*s
			g.referee_z=-1.52
			b.start_stagger(a.dir,g.notify)
			if heavy:
				b.hang=2.15
				b.stagger=0
				b.slow_hang_exit=true
			for j in 134:
				var hand=0 if j==62 else (1 if j==97 else -1)
				g.tick([frame(Vector2(s,0),hand),frame()])
			check(b.received>=2,["pursue and land two punches against ropes",s,heavy,b.received,a.pos,b.pos])

func lunge_tests():
	var pad=preload("res://controls.gd").new()
	pad.layout(Rect2(0,0,1280,720))
	for side in [-1,1]:
		var g=fight_at(2.42)
		var a=g.pair[0]
		var b=g.pair[1]
		for p in g.pair:
			p.pos.x*=side
			p.dir.x*=side
			for j in 2: p.feet[j].x*=side
		pad.clear()
		for i in 2:
			pad.touch(1,pad.stick+Vector2.RIGHT*side*pad.radius,true,true)
			g.tick([pad.sample(),frame()])
			pad.touch(1,pad.stick,false,true)
		pad.touch(2,pad.centers[1],true,true)
		g.tick([pad.sample(),frame()])
		pad.touch(2,pad.centers[1],false,true)
		g.tick([pad.sample(),frame()])
		check(a.lunging and not a.spin_active and not a.charged_attack,"double toward plus right")
		var lifts=[]
		var raised=[false,false]
		var lean=0.0
		var back=0.0
		var spread=0.0
		for i in 165:
			g.tick([frame(),frame()])
			lean=maxf(lean,a.bend)
			if b.rock_left>0:
				back=minf(back,b.bend)
				spread=maxf(spread,b.fists[0].distance_to(b.fists[1]))
				for j in 2:
					if not raised[j] and b.feet[j].y>.05: lifts.append(j)
					raised[j]=b.feet[j].y>.05
		check(b.received==1 and a.pos.x*side>-.5 and lean>.35,["lunge reach",b.received,a.pos,lean])
		check(lifts==[0,1,0] and back<-.25 and spread>1.8,["three steps and arms wide",lifts,back,spread])
		check(b.pos.x*side>2 and b.rock_left==0 and not b.rocked,"back on feet after lunge")
	var damage=[]
	for lunge in [false,true]:
		var g=fight_at(1.6)
		g.rng.seed=1234
		var a=g.pair[0]
		a.lunging=lunge
		a.fatigue=82
		a.resolve(g.pair[1],{hand=1,block=false,counter=false,flank=false,zone="head",zone_scale=1.0},g.now,g.notify)
		damage.append(100.0-g.pair[1].hp)
	check(is_equal_approx(damage[1]/damage[0],1.15),["lunge bonus",damage])
	var g=fight_at(1.55)
	var guard=frame(Vector2.ZERO,-1,true)
	for i in 36: g.tick([guard,guard])
	var shove=frame(Vector2.RIGHT,-1,true)
	shove.double=Vector2.RIGHT
	g.tick([shove,guard])
	for i in 18: g.tick([frame(),guard])
	check(g.pair[1].broken>0 and g.pair[1].guard==0,"shove breaks held block")
	g=fight_at(1.6)
	for i in 35: g.tick([frame(),guard])
	var cmd=frame(Vector2.RIGHT,1)
	cmd.double=Vector2.RIGHT
	g.tick([cmd,guard])
	for i in 75: g.tick([frame(),guard])
	var chip=g.pair[0].POWER[1]*g.pair[0].profile.power*g.pair[0].LUNGE_DAMAGE*.07
	check(is_equal_approx(g.pair[1].hp,100.0-chip) and g.pair[1].received==0 and not g.pair[1].three_steps,"guard absorbs running right with normal chip damage")

# The rig is not in a tree here, so its cached global poses never refresh: chain the local ones.
func bone_world(sk:Skeleton3D,bone:int) -> Transform3D:
	var t=sk.get_bone_pose(bone)
	var p=sk.get_bone_parent(bone)
	while p>=0:
		t=sk.get_bone_pose(p)*t
		p=sk.get_bone_parent(p)
	return t

func ringside_tests():
	var nurse=preload("res://ringside.gd").new()
	var lap=nurse.lap
	var length=lap.get_baked_length()
	var sides=[false,false,false,false]
	var clear=true
	var previous=lap.sample_baked(length-.05)
	for i in 800:
		var point=lap.sample_baked(length*i/800)
		clear=clear and point.distance_to(previous)<.06 and (absf(point.x)>5.65 or absf(point.y)>3.56)
		for axis in 2:
			if absf(point[axis])<.1: sides[axis*2+int(point[1-axis]>0)]=true
		previous=point
	check(clear and length>37 and not false in sides,"continuous lap past all posts")
	var g=fight_at(1.6)
	for i in 300: nurse.update(g,.05,null)
	check(nurse.state==nurse.AWAY,"no nurse during normal play")
	# Apply the procedural layer to a neutral base as the referee counts.
	nurse.state=nurse.WAITING
	g.phase="down"
	var motion=nurse.motion
	var sk=motion.rig
	var deepest=0.0
	var steady=true
	var blinking=false
	for i in 210:
		g.counted=i/60
		g.rising=i>=150
		sk.reset_bone_poses()
		motion.animate(nurse,g,1.0/60,0)
		var nod=bone_world(sk,motion.head).basis.get_euler().x
		deepest=minf(deepest,nod)
		steady=steady and bone_world(sk,motion.tray).basis.y.dot(Vector3.UP)>.99
		blinking=blinking or sk.get_bone_pose(motion.eyes[0][0]).basis.get_euler().x<-.65
	check(steady and deepest<-.2,"tray stays level during inspection")
	check(blinking and motion.relief>.95 and bone_world(sk,motion.head).basis.get_euler().x>deepest+.15,"blink and look up on recovery")
	for start in [Vector2(-2,3.89),Vector2(5.98,-1),Vector2(-5.98,2.4)]:
		for at in [Vector2(4,0),Vector2(-4,1),Vector2(-1,-1),Vector2(2,1)]:
			nurse.offset=lap.get_closest_offset(start)
			var destination=nurse.station(at)
			nurse.route_to(lap.get_closest_offset(destination))
			var safe=nurse.remaining<=length*.5
			for j in 128:
				var p=nurse.point_at(nurse.offset+nurse.travel*nurse.remaining*j/127.0).abs()
				safe=safe and (p.x>=5.65 or p.y>=3.56) and p.x<nurse.EDGE.x and p.y<nurse.EDGE.y
			var end=nurse.point_at(nurse.offset+nurse.travel*nurse.remaining)
			check(safe and end.distance_to(destination)<.01,["route stays on apron",start,at,end])
	nurse.actor.free()
	nurse.free()

func career_tests():
	var C=load("res://career.gd")
	var cr=C.new()
	check(cr.fighter_open(0) and not cr.fighter_open(1) and not cr.fighter_open(2) and not cr.fighter_open(3) and not cr.fighter_open(4),"only sausage available at first")
	check(cr.unlocked(0) and not cr.unlocked(1),"first rung open, second shut")
	var g=Bout.new()
	g.choose(0,0)
	g.choose(1,2)
	g.begin()
	g.winner=0
	g.knockout=true
	cr.current=0
	cr.finish(g)
	var paid=cr.coins
	check(cr.stars[0]==7 and cr.unlocked(1) and not cr.fighter_open(2) and cr.newly_open==-1,["KO win, never down: three stars and the next rung, no fighter yet",cr.stars[0],cr.newly_open])
	cr.stars=[1,1,1,0,0,0]
	cr.current=3
	cr.scored=false
	cr.finish(g)
	check(cr.fighter_open(2) and cr.newly_open==2 and not cr.fighter_open(1),"the squash joins after the fourth rung")
	cr.stars[0]=7
	cr.coins=50
	check(paid==200,["career pay",paid])
	cr.finish(g)
	check(cr.coins==50,"a bout pays once")
	var base=g.roster[0]
	check(cr.train(0,1) and cr.levels_of(0)[1]==1 and cr.coins==20,"training costs coins")
	check(not cr.train(0,1),"not enough coins")
	var p=cr.trained(base,0)
	check(is_equal_approx(p.power,base.power*(1.0+C.STEPS[1])) and p.brawn>0 and base.brawn==0.0,"trained copy is stronger, the roster untouched")
	check(g.roster[0].power<g.roster[1].power+.01 and g.roster[0].power<g.roster[3].power,"the sausage starts weakest in power")

	cr.stars=[7,7,7,7,7,5]
	check(cr.fighter_open(3) and not cr.fighter_open(4),"corn stays locked at 17 stars")
	cr.current=5
	cr.scored=false
	cr.finish(g)
	check(cr.newly_open==4 and cr.fighter_open(4) and cr.total()==18,"corn joins on last star in rematch")
	check(g.roster[4].power>g.roster[3].power and g.roster[4].stamina>g.roster[3].stamina,"corn outclasses shawarma")
	check(is_equal_approx(g.roster[4].super_hook_damage(),22.0) and is_equal_approx(g.roster[3].super_hook_damage(),20.0),"super hook damage matches the fighter cards")
	g.online=true
	cr.scored=false
	cr.finish(g,1)
	check(cr.last_coins==50,"online guest loss")
	cr.scored=false
	g.winner=1
	cr.finish(g,1)
	check(cr.last_coins==200,"online guest win")
	cr.scored=false
	cr.finish(g,0)
	check(cr.last_coins==50,"online host loss")

func whirl_tests():
	# Two lefts landed, then forward + right: the whirl plays out and the bout goes on.
	var g=fight_at(1.5)
	var a=g.pair[0]
	a.chain=[0,0]
	a.last_hit=g.now
	var hp=g.pair[1].hp
	g.tick([frame(Vector2.RIGHT,1),frame()])
	g.tick([frame(),frame()])
	check(g.phase=="whirl",["forward + right after two lefts starts the whirl",g.phase])
	var sat=false
	var lowest_sit=0.0
	for i in 1300:
		g.tick([frame(),frame()])
		lowest_sit=maxf(lowest_sit,g.pair[1].sit)
		if g.phase!="whirl": break
	var v=g.pair[1]
	check(g.phase=="fight" and v.hp<hp and v.hp>0 and lowest_sit>.99 and v.sit==0.0 and v.climb==0.0,["whirl: hit, sat down, back up and fighting",g.phase,v.hp,lowest_sit])
	check(absf(v.pos.x)<4.66 and absf(v.pos.y)<2.57,"whirl leaves him inside the ropes")
	# Not without the two lefts.
	g=fight_at(1.5)
	g.tick([frame(Vector2.RIGHT,1),frame()])
	g.tick([frame(),frame()])
	check(g.phase=="fight","no whirl without the two lefts")

func outfit_tests():
	var g=Bout.new()
	g.choose(0,4)
	g.choose(1,4)
	g.preview_shop=true
	for i in 200: g.tick([frame(),frame()])
	check(g.pair[0].pos.is_zero_approx(),"shop footwork stays centred")
	g.begin()
	check(g.pair[0].profile.model_index==4 and not g.preview_shop,"corn ready to box")
	g.pair[0].wrap_hits=[4,6]
	g.reset(true)
	check(g.pair[0].wrap_hits==[4,6],"wraps carry across rounds")
	g.reset()
	check(g.pair[0].wrap_hits==[0,0],"fresh wraps in a new bout")
	var c=preload("res://career.gd").new()
	var wraps=preload("res://gear.gd").ITEMS[3]
	c.coins=wraps.price
	check(c.shop(wraps) and "wraps" in c.worn and c.coins==0,"wear new wraps")
	check(c.shop(wraps) and not "wraps" in c.worn and c.shop(wraps) and "wraps" in c.worn,"toggle wraps for free")
	var gear=preload("res://gear.gd")
	check(gear.ITEMS[1].price==500 and gear.ITEMS[2].price==10000,"stubble and hat prices")
	for i in 3:
		var frame_item=gear.product(0,i)
		c.coins=[1500,2000,4000][i]-1
		check(not c.shop(frame_item),"frames charged separately")
		c.coins+=1
		check(c.shop(frame_item) and c.coins==0 and c.equipped(frame_item),"correct frame price")
	check(c.shop(gear.product(0,0)) and c.glasses_style==0 and c.worn.count("glasses")==1,"swap owned frames for free")
	var cap=gear.product(2,0,1)
	check(cap.id=="cap" and cap.price==15000 and gear.product(2,0,0).id=="hat","hat row flips to the 15000 cap")
	c.coins=15000
	check(c.shop(cap) and c.coins==0 and "cap" in c.worn,"buy the cap")
	c.owned.append("hat")
	check(c.shop(gear.product(2,0,0)) and "hat" in c.worn and not "cap" in c.worn,"hat takes the cap off")
	check(c.shop(cap) and "cap" in c.worn and not "hat" in c.worn and c.coins==0,"owned cap goes back on free")
	var shot=preload("res://photo.gd").frame(Vector2(1688,780))
	check(is_equal_approx(shot.size.x,624.0) and is_equal_approx(shot.get_center().x,844.0),"photo frame is the 4:5 middle of the screen")
	check(preload("res://boxer.gd").POSES.size()==8,"eight photo poses")
	var hud=preload("res://hud.gd").new()
	hud.turn_shop(PI*.5)
	var at=hud.shop_angle
	for i in 100: hud.orbit_shop(1./60)
	check(at==hud.shop_angle,"inspect a detail")
	for i in 60: hud.orbit_shop(1./60)
	check(hud.shop_angle>at,"orbit resumes")
	hud.free()

func mobile_render_tests():
	var arena=preload("res://arena.gd")
	var small=Vector2i(844,390)
	check(arena.mobile_size(small,false,0).y>small.y,"supersample small HD screens")
	check(arena.mobile_size(small,true,0)==small,"economy preserves small screens")
	for size in [small,Vector2i(1688,780),Vector2i(3200,1440),Vector2i(720,1280)]:
		for economy in [true,false]:
			var last=INF
			for level in 3:
				var dims=arena.mobile_size(size,economy,level)
				var pixels=dims.x*dims.y
				check(pixels<last and pixels<=746000 and absf(dims.aspect()-size.aspect())<.005,"bounded phone target, same framing")
				last=pixels
	var scene=preload("res://boxing.glb").instantiate()
	for i in 2:
		var tag="P%dK2"%i
		var body=scene.find_child(tag,true,false)
		var parts={Ribbon=body.find_child("Ribbon"+tag,true,false)}
		preload("res://gear.gd").tie_bandana(body,parts)
		check(parts.Ribbon.position.z<-.4 and parts.Ribbon.get_parent()==parts.kerchief,"squash ties pivot at the back")
		check(parts.Ribbon.material_override.albedo_texture==preload("res://paisley.svg"),"patterned cloth")
		check(body.find_child("Ribbon"+tag,true,false)==null,"no old ribbon")
	scene.free()

func _initialize():
	mobile_render_tests()
	outfit_tests()
	whirl_tests()
	career_tests()
	ringside_tests()
	lunge_tests()
	directional_tests()
	rope_follow_up_tests()
	wig_tests()
	wig_floor_tests()
	sick_tests()
	wig_bot_tests()
	wig_landing_tests()
	ring_tests()
	auto_release_tests()
	bot_foul_tests()
	ending_tests()
	arrows_and_foul_tests()
	combo_and_evade_tests()
	last_hp_tests()
	recovery_tests()
	more_tests()
	for h in 2:
		for dist in [1.435,1.6,1.9,2.0]:
			attack(dist,h,"hit")
			attack(dist,h,"block",true)
		attack(2.8,h,"")
	attack(2.14,1,"hit")
	attack(2.14,1,"",false,true)
	attack(1.55,2,"hit")
	attack(1.55,2,"block",true)
	attack(2.05,2,"")
	var game=Bout.new()
	var idle=[frame(),frame()]
	game.begin()
	# Three 60 s rounds plus the walk-offs between them.
	for n in 40000:
		game.tick(idle)
		if game.phase=="end": break
	check(game.phase=="end" and game.round_no==3 and game.winner==-1,"draw")
	game.begin()
	game.pause()
	game.tick(idle)
	check(game.wait==3.0 and game.phase=="pause","pause")
	game.begin()
	game.phase="fight"
	game.pair[1].hp=0
	game.pair[1].knockdowns=2
	game.pair[0].pos.x=-.8
	game.pair[1].pos.x=.8
	game.tick([frame(),frame()])
	check(game.phase=="ko" and game.pair[1].hp<=0,"KO resolves normally")
	for n in 600: game.tick(idle)
	check(game.phase=="end" and game.winner==0 and game.pair[1].landed,"regular KO finish")
	var counted=Bout.new()
	counted.begin()
	counted.phase="down"
	counted.downed=1
	counted.count_t=9.9
	counted.counted=9
	counted.pair[1].hp=0
	counted.tick(idle)
	check(counted.phase=="ko","bot countout ends in regular KO")
	for n in 600: counted.tick(idle)
	check(counted.phase=="end" and counted.winner==0,"normal finisher KO")
	knockdown_tests()
	language_tests()
	print(total," checks, ",failures," failures")
	quit(int(failures>0))
