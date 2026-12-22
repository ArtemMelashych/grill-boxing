extends RefCounted

# Career: a ladder of six opponents, each with his own way of fighting, ending in the champion.
# Each bout pays up to three stars: a win, a win by knockout, and not going down yourself.
# A win opens the next rung. Progress lives in the settings file.
const LADDER=[
	{name="ТЮФЯК",model=2,level=1,style="guard",line="Прячется за перчатками. Ищи, где открыт."},
	{name="ШУСТРИК",model=1,level=1,style="runner",line="Бегает по рингу и колет издали. Зажми в угол."},
	{name="БУЛЬДОГ",model=0,level=1,style="pressure",line="Прёт вперёд без остановки. Встречай на входе."},
	{name="ТЯЖЕЛОВЕС",model=3,level=2,style="slugger",line="Медленный, но супер-хук сносит с ног."},
	{name="ХИТРЕЦ",model=1,level=2,style="counter",line="Ждёт твоего промаха и сразу наказывает."},
	{name="ЧЕМПИОН",model=3,level=2,style="champ",line="Читает твои любимые удары. Меняй тактику."}]
const SECTION="career"
# Only the sausage at first. The squash joins after you have beaten a squash, a cucumber and a
# shawarma (rung 4), the cucumber after rung 5, the shawarma after the champion (fighter -> rung).
const UNLOCKS={2:3,1:4,3:5}
const CORN_STARS=18

var stars=[0,0,0,0,0,0]   # best stars per rung, as a bit mask: 1 win, 2 knockout, 4 not down
var fighter=0             # the player's fighter
var current=-1            # the rung being fought, -1 outside the career
var last_gain=0           # stars newly earned in the bout just finished (mask)
var last_mask=0           # stars earned in the bout just finished (mask)
var newly_open=-1         # the fighter this win just opened, -1 if none
var coins=0
var levels={}             # fighter -> [speed, power, stamina, reach] training levels
var last_coins=0          # coins paid for the bout just finished
var scored=false          # this bout is already counted
var glasses_style=0
var owned=[]              # shop items bought (Gear.ITEMS ids)
var worn=[]               # of those, the ones on

# Progress also goes to a separate backup file, so a damaged settings file never wipes it.
const BACKUP="user://career_backup.cfg"

func load(settings:ConfigFile):
	if not settings.has_section(SECTION):
		var spare=ConfigFile.new()
		if spare.load(BACKUP)==OK and spare.has_section(SECTION):
			for key in spare.get_section_keys(SECTION): settings.set_value(SECTION,key,spare.get_value(SECTION,key))
	var saved=settings.get_value(SECTION,"stars",[])
	for i in LADDER.size():
		stars[i]=int(saved[i]) if i<saved.size() else 0
	fighter=int(settings.get_value(SECTION,"fighter",0))
	if not fighter_open(fighter): fighter=0
	coins=int(settings.get_value(SECTION,"coins",0))
	var saved_levels=settings.get_value(SECTION,"levels",{})
	levels={}
	for k in saved_levels: levels[int(k)]=Array(saved_levels[k])
	glasses_style=clampi(int(settings.get_value(SECTION,"glasses_style",0)),0,preload("res://gear.gd").STYLES.size()-1)
	owned=Array(settings.get_value(SECTION,"owned",[])).duplicate()
	# Earlier builds sold the whole set together.
	if "glasses" in owned:
		owned.erase("glasses")
		for i in preload("res://gear.gd").STYLES.size(): owned.append("glasses_%d"%i)
	worn=Array(settings.get_value(SECTION,"worn",[]))

func save(settings:ConfigFile):
	settings.set_value(SECTION,"stars",stars)
	settings.set_value(SECTION,"fighter",fighter)
	settings.set_value(SECTION,"coins",coins)
	settings.set_value(SECTION,"levels",levels)
	settings.set_value(SECTION,"glasses_style",glasses_style)
	settings.set_value(SECTION,"owned",owned)
	settings.set_value(SECTION,"worn",worn)
	settings.save("user://boxing.cfg")
	var spare=ConfigFile.new()
	for key in settings.get_section_keys(SECTION): spare.set_value(SECTION,key,settings.get_value(SECTION,key))
	spare.save(BACKUP)

static func count(mask:int) -> int:
	return int(mask&1!=0)+int(mask&2!=0)+int(mask&4!=0)

func total() -> int:
	var n=0
	for m in stars: n+=count(m)
	return n

func unlocked(i:int) -> bool:
	return i==0 or stars[i-1]&1!=0

func fighter_open(m:int) -> bool:
	if m==4: return champion() and total()>=CORN_STARS
	return not UNLOCKS.has(m) or stars[UNLOCKS[m]]&1!=0

func unlock_rung(m:int) -> int:
	return UNLOCKS.get(m,-1)

const STATS=["speed","power","stamina","reach"]
const STAT_NAMES=["СКОРОСТЬ","СИЛА","ВЫНОСЛИВОСТЬ","ДОСЯГАЕМОСТЬ"]
# Five bars a stat, each bought a third at a time: 15 steps, +5% of the base stat per full bar.
const BARS=5
const PARTS=3
const MAX_LEVEL=BARS*PARTS
# A long climb: each third costs 28% more than the last, 30 coins at first and about 950 for the
# last one (about 4200 a stat, 17000 a fighter, so hundreds of bouts to max one out).
static func step_cost(i:int) -> int: return int(round(30.0*pow(1.28,i)/5.0))*5
# Gain per step, per stat (speed, power, stamina, reach), over the base value. Power climbs the
# most: the weak career sausage (57) reaches 90, where the super hook opens, late in its bar.
const STEPS=[.25/MAX_LEVEL,.8/MAX_LEVEL,.4/MAX_LEVEL,.2/MAX_LEVEL]

# Shop: buy an item once (it goes on at once); after that it is put on and taken off for free.
func purchase_key(item:Dictionary) -> String:
	return "glasses_%d"%item.get("style",0) if item.id=="glasses" else item.id

func equipped(item:Dictionary) -> bool:
	return item.id in worn and (item.id!="glasses" or item.get("style",0)==glasses_style)

func shop(item:Dictionary) -> bool:
	var key=purchase_key(item)
	if key not in owned:
		if coins<item.price: return false
		coins-=item.price
		owned.append(key)
	elif equipped(item):
		worn.erase(item.id)
		return true
	if item.id=="glasses": glasses_style=item.get("style",0)
	# One thing on the head: the hat and the cap swap each other off.
	if item.id in ["hat","cap"]:
		worn.erase("hat")
		worn.erase("cap")
	if item.id not in worn: worn.append(item.id)
	return true

func levels_of(m:int) -> Array:
	if not levels.has(m): levels[m]=[0,0,0,0]
	return levels[m]

func cost(m:int,stat:int) -> int:
	var l=levels_of(m)[stat]
	return step_cost(l) if l<MAX_LEVEL else -1

func train(m:int,stat:int) -> bool:
	var c=cost(m,stat)
	if c<0 or coins<c: return false
	coins-=c
	levels_of(m)[stat]+=1
	return true

# The roster profile with your training on top (and how muscled his arms are).
# In the career the untrained sausage is a touch weaker still: the ladder is his to climb.
# The untrained career sausage is a weakling: training is how he climbs the ladder.
const CAREER_SAUSAGE={power=.7,stamina=.72,speed=.88,reach=.96}
func trained(base,m:int,in_career:=false):
	var p=base.duplicate()
	var l=levels_of(m)
	var soft=CAREER_SAUSAGE if in_career and m==0 else {power=1.0,stamina=1.0,speed=1.0,reach=1.0}
	p.speed=base.speed*soft.speed*(1+STEPS[0]*l[0])
	p.mobility=base.mobility*soft.speed*(1+STEPS[0]*l[0])
	p.power=base.power*soft.power*(1+STEPS[1]*l[1])
	p.stamina=base.stamina*soft.stamina*(1+STEPS[2]*l[2])
	p.reach=base.reach*soft.reach*(1+STEPS[3]*l[3])
	p.brawn=(l[0]+l[1]+l[2]+l[3])/float(MAX_LEVEL*4)
	return p

# Career opponents get a little stronger up the ladder.
static func opponent(base,rung:int):
	var p=base.duplicate()
	var k=1.05+.05*rung
	p.power=base.power*k
	p.stamina=base.stamina*k
	p.speed=base.speed*(1.02+.02*rung)
	p.mobility=p.speed
	p.brawn=.12*rung
	return p

# Fixed reward per completed match. A draw retains the non-win payout.
func pay(game,local_player:int) -> int:
	last_coins=200 if game.winner==local_player else 50
	coins+=last_coins
	return last_coins

func champion() -> bool:
	return stars[LADDER.size()-1]&1!=0

# The bout is over: work out the stars (the player is fighter 0) and keep the best.
func finish(game,local_player:=0) -> int:
	if scored: return 0
	scored=true
	pay(game,local_player)
	newly_open=-1
	if current<0 or game.online: return 0
	var me=game.pair[0]
	var mask=0
	if game.winner==0:
		mask|=1
		if game.knockout: mask|=2
		if me.knockdowns==0: mask|=4
	last_mask=mask
	last_gain=mask&~stars[current]
	# A fighter beaten for the first time joins your side.
	newly_open=-1
	for m in UNLOCKS:
		if UNLOCKS[m]==current and mask&1 and stars[current]&1==0: newly_open=m
	var had_corn=fighter_open(4)
	stars[current]|=mask
	if not had_corn and fighter_open(4): newly_open=4
	return mask
