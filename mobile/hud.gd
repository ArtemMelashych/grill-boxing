extends Control
const BLUE=Color("1478ed")
const RED=Color("dc273e")
const GOLD=Color("ffcc49")
const INK=Color("101428f5")
const MILK=Color("fff6df")
const LIGHT=Color("cdd6ef")
const LEVELS=["Лёгкий","Средний","Тяжёлый"]
const FONT=14
var app
var game
var pad
var area=Rect2()
var buttons=[]
var styles={}
var font=ThemeDB.fallback_font
const CHEF=preload("res://chef.png")
const Boxer=preload("res://boxer.gd")
const I18n=preload("res://i18n.gd")
var bold=FontVariation.new()
var compact=false
# Opacity for what is being drawn: the top bars ease to half once the bout is on, the pad is at half.
var fade=1.0
var top_alpha=1.0
var fight_time=0.0   # seconds the bout has been on, for the slow fade of the top bars
var top_clock=0
# Frame-rate readout beside the round clock: frames in the last second, coloured by the
# slowest single frame in it, so a short hitch shows even when the average looks fine.
var fps_frames=0
var fps_window=0
var fps_last=0
var fps_worst=0
var fps_shown=60
var fps_slowest=0.0

func sample_fps():
	var us=Time.get_ticks_usec()
	if fps_last: fps_worst=maxi(fps_worst,us-fps_last)
	fps_last=us
	fps_frames+=1
	if not fps_window: fps_window=us
	if us-fps_window>=1000000:
		fps_shown=roundi(fps_frames*1e6/(us-fps_window))
		fps_slowest=fps_worst/1000.0
		fps_frames=0
		fps_worst=0
		fps_window=us

func draw_fps(cx,y):
	# Green: smooth. Yellow: a frame over 25 ms in the last second. Red: under 50 fps or a frame over 50 ms.
	var col=Color("5be37a")
	if fps_slowest>25.0: col=GOLD
	if fps_shown<50 or fps_slowest>50.0: col=Color("ff675c")
	panel(Rect2(cx-34,y+3,68,62),INK,15,Color("ffffff33"),1)
	txt(str(mini(fps_shown,999)),cx,y+26,26,col)
	txt("FPS",cx,y+50,13,LIGHT)

# Menu animation: the time since the current screen opened, eased in with a little overshoot.
var screen_seen=""
var screen_clock=0
var bought=-1
var star_clock=0
var bought_clock=0
func since(delay:=0.0) -> float:
	return (Time.get_ticks_msec()-screen_clock)/1000.0-delay
func appear(delay:=0.0,length:=.34) -> float:
	var t=clampf(since(delay)/length,0,1)
	var u=t-1.0
	return 1.0+2.70158*u*u*u+1.70158*u*u
func fade_in(delay:=0.0,length:=.25) -> float:
	return clampf(since(delay)/length,0,1)
# Grow the whole window out of its centre while it fades in; end_pop() puts the canvas back.
func pop_window(center:Vector2):
	var k=lerpf(.9,1.0,appear())
	draw_set_transform(center*(1.0-k),0,Vector2(k,k))
	fade=fade_in()
func end_pop():
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	fade=1.0
# Slide a block up into place (by its own delay) and fade it in.
func slide(delay:float,lift:=18.0):
	var e=appear(delay)
	draw_set_transform(Vector2(0,(1.0-e)*lift),0,Vector2.ONE)
	fade=fade_in(delay)
func pulse(speed:=3.2) -> float:
	return .5+.5*sin(Time.get_ticks_msec()/1000.0*speed)

func a(c):
	return Color(c.r,c.g,c.b,c.a*fade)
# Lobby fighter cards, by model index.
const ROLES=["УНИВЕРСАЛ","СКОРОСТНОЙ","ТАНК","НОКАУТЁР","СУПЕРТЯЖ"]
var drag_from=-1.0
var drag=0.0
var card_anim=0.0
var card_clock=0

var shop_angle=0.
var shop_pitch=0.      # showroom camera raised over the fighter, radians (drag up and down)
var shop_idle=0.
var drag_y=-1.0
var inspection=0.

func orbit_shop(dt):
	inspection*=exp(-dt*7.)
	if drag_from>=0: return
	shop_idle+=minf(dt,.05)
	var speed=smoothstep(2.,2.85,shop_idle)
	shop_angle=wrapf(shop_angle+speed*TAU*minf(dt,.05)/15.,-PI,PI)
	# Left alone, the camera slides back down to eye level as the turntable starts again.
	shop_pitch=lerpf(shop_pitch,0.,1.-exp(-minf(dt,.05)*1.6*speed))

var shop_left=0.0
var frames_rect=Rect2()
var hats_rect=Rect2()
var sliding_frames=false
var sliding_hats=false

func turn_shop(delta):
	shop_idle=0.
	inspection=clampf(inspection+.32*delta,-.19,.19)
	shop_angle=wrapf(shop_angle+delta,-PI,PI)
	queue_redraw()

func drag_start(p):
	if app.flow_screen in app.SHOWROOM:
		if app.flow_screen=="photo" and app.photo_state!="aim": return
		sliding_frames=app.flow_screen=="shop" and frames_rect.has_point(p)
		sliding_hats=app.flow_screen=="shop" and hats_rect.has_point(p)
		if p.x>shop_left and not sliding_frames and not sliding_hats: return
		drag_y=p.y
		shop_idle=0.
	if game.phase=="intro" and game.select<2:
		drag_from=p.x
		drag=0.0

func drag_move(p):
	if drag_from>=0:
		if app.flow_screen in app.SHOWROOM:
			if sliding_frames or sliding_hats:
				drag=p.x-drag_from
				return
			turn_shop((p.x-drag_from)*TAU/maxf(1,shop_left-area.position.x))
			drag_from=p.x
			# Up and down: drag down to look over the top of the head (crown of a hat, top of a cap).
			shop_pitch=clampf(shop_pitch+(p.y-drag_y)*2.4/maxf(1.,area.size.y),-.1,1.25)
			drag_y=p.y
			return
		drag=p.x-drag_from
		queue_redraw()

func drag_end():
	if drag_from<0: return
	drag_from=-1.0
	if sliding_frames and app.flow_screen=="shop" and absf(drag)>32:
		app.action("frame_next" if drag<0 else "frame_prev")
	if sliding_hats and app.flow_screen=="shop" and absf(drag)>32:
		app.action("hat_next" if drag<0 else "hat_prev")
	sliding_frames=false
	sliding_hats=false
	if app.flow_screen!="shop" and absf(drag)>60: swipe(-1 if drag>0 else 1)
	drag=0.0
	queue_redraw()

# Swipe left brings the next fighter in from the right, and the other way round.
func swipe(d):
	var i=app.player_index if app.network.active and app.flow_screen=="fighters" else game.select
	if i>1: return
	app.action("pick%d:%d"%[i,game.picks[i]+d])
	card_anim=float(d)
	game.slide=d*1.7

func ltxt(s,x,y,sz,c=MILK,heavy=true):
	s=I18n.t(s)
	draw_string(bold if heavy else font,Vector2(x,y+sz*.34).round(),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func rtxt(s,x,y,sz,c=MILK):
	s=I18n.t(s)
	ltxt(s,x-bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x,y,sz,c)

func draw_select():
	var t=Time.get_ticks_msec()
	card_anim*=exp(-minf(.1,(t-card_clock)/1000.0)*10)
	card_clock=t
	var i=app.player_index if app.network.active and app.flow_screen=="fighters" else game.select
	var col=BLUE if i==0 else RED
	var prof=game.roster[game.picks[i]]
	var k=clampi(prof.model_index,0,ROLES.size()-1)
	var s=clampf(minf(area.size.y/600.0,area.size.x/1300.0),.62,1.15)
	var cw=minf(600*s,area.size.x*.47)
	var ch=minf(size.y-28,560*s)
	# Same gap from the screen edge as from the top.
	var margin=maxf(size.y*.5-ch*.5,size.x-area.end.x if i==0 else area.position.x)
	var cx=size.x-margin-cw if i==0 else margin
	var r=Rect2(cx+card_anim*90*s+drag*.3,size.y*.5-ch*.5,cw,ch)   # centred on the full screen height
	panel(r,Color("0d1228ee"),26,Color(col,.85),2)
	var mx=r.get_center().x
	var y=r.position.y
	var pad_x=r.position.x+30*s
	var right=r.end.x-30*s
	var pick_title="ВЫБЕРИ СВОЕГО БОЙЦА" if app.network.active else ("ШАГ %d / 2  •  %s"%[i+1,"ВЫБЕРИ БОЙЦА" if i==0 else "ВЫБЕРИ СОПЕРНИКА"])
	txt(pick_title,mx,y+30*s,roundi(17*s),LIGHT)
	if app.network.active:
		txt("До старта: %d сек"%ceili(app.network.lobby_remaining),mx,y+53*s,roundi(14*s),GOLD,false)
	txt(game.label(i),mx,y+78*s,roundi(50*s),GOLD,true,roundi(6*s))
	var role_w=bold.get_string_size(ROLES[k],HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(17*s)).x+36*s
	panel(Rect2(mx-role_w*.5,y+112*s,role_w,32*s),col,10)
	txt(ROLES[k],mx,y+128*s,roundi(17*s))
	var locked=(i==app.player_index or not app.network.active) and not app.career.fighter_open(game.picks[i])
	var by=r.end.y-52*s
	if locked:
		# Closed fighter: one clean block with a padlock and how to open him, instead of his stats.
		var box=Rect2(pad_x,y+162*s,right-pad_x,by-48*s-(y+162*s))
		panel(box,Color("111830"),16,Color(GOLD,.35),1)
		var c=box.get_center()
		lock(c+Vector2(0,-62*s),s*1.5)
		txt("ЗАКРЫТ",c.x,c.y+4*s,roundi(34*s),GOLD,true,roundi(4*s))
		txt("Открывается в карьере",c.x,c.y+46*s,roundi(17*s),LIGHT,false)
		if k==4:
			txt("Собери все звёзды · %d/%d"%[app.career.total(),app.Career.CORN_STARS],c.x,c.y+74*s,roundi(19*s),GOLD)
		else:
			var rung=app.Career.LADDER[app.career.unlock_rung(game.picks[i])]
			txt("победой над «%s»"%rung.name,c.x,c.y+74*s,roundi(19*s),MILK)
	else:
		var sig_move=prof.signature()
		ltxt(sig_move.title.to_upper(),pad_x,y+181*s,roundi(19*s),GOLD)
		for j in 3:
			var bx=right-(2-j)*57*s-22*s
			var lit=game.pair[i].demo_hand==j and game.pair[i].ext>.3
			panel(Rect2(bx-22*s,y+162*s,44*s,38*s),GOLD if lit else col,9)
			txt(["Л","П","А"][sig_move.hands[j]],bx,y+181*s,roundi(21*s),INK if lit else MILK)
		var stats=[["СКОРОСТЬ",prof.speed],["СИЛА",prof.power],["ВЫНОСЛИВОСТЬ",prof.stamina],["ДОСЯГАЕМОСТЬ",prof.reach]]
		for j in 4:
			var sy=y+(232+j*38)*s
			ltxt(stats[j][0],pad_x,sy,roundi(15*s),LIGHT)
			var bar=Rect2(pad_x+170*s,sy-6*s,right-pad_x-230*s,12*s)
			panel(bar,Color("2a3350"),5)
			var fill=clampf((stats[j][1]-.6)/.75,.05,1.0)
			panel(Rect2(bar.position,Vector2(bar.size.x*fill,bar.size.y)),GOLD if fill>.75 else col,5)
			rtxt("%d"%roundi(stats[j][1]*100),right,sy,roundi(19*s))
		var damage=prof.super_hook_damage()
		var sig=Rect2(pad_x,y+382*s,right-pad_x,66*s)
		panel(sig,Color("1a2240"),14,Color(GOLD,.5),1)
		ltxt("СУПЕР-ХУК",sig.position.x+18*s,sig.position.y+21*s,roundi(19*s),GOLD)
		ltxt("Зажми  П  на 1 секунду и отпусти",sig.position.x+18*s,sig.position.y+46*s,roundi(14*s),LIGHT,false)
		rtxt("%d урона"%roundi(damage),sig.end.x-18*s,sig.position.y+33*s,roundi(22*s))
	var main_w=cw-220*s
	var main_x=mx+80*s
	if app.network.active:
		if locked: closed_btn(mx,by,cw-60*s,66*s,s)
		else: btn("next","ГОТОВО",mx,by,cw-60*s,66*s,GOLD,INK,roundi(30*s))
	else:
		btn("menu" if i==0 else "back","НАЗАД",r.position.x+30*s+70*s,by,140*s,66*s,Color("242d48"),MILK,roundi(22*s))
		if locked: closed_btn(main_x,by,main_w,66*s,s)
		else: btn("next","ДАЛЕЕ" if i==0 else "ВЫБРАТЬ",main_x,by,main_w,66*s,GOLD,INK,roundi(30*s))
	# Fighter side: arrows, dots and a swipe hint.
	var fx=(area.position.x+r.position.x)*.5 if i==0 else (r.end.x+area.end.x)*.5
	var span=absf((r.position.x-area.position.x) if i==0 else (area.end.x-r.end.x))
	var arrow_l="‹" if bold.has_char(8249) else "<"
	var arrow_r="›" if bold.has_char(8250) else ">"
	btn("prev_fighter",arrow_l,fx-span*.42,area.get_center().y,64*s,96*s,Color("0d1228b0"),GOLD,roundi(54*s))
	btn("next_fighter",arrow_r,fx+span*.42,area.get_center().y,64*s,96*s,Color("0d1228b0"),GOLD,roundi(54*s))
	var count=game.roster.size()
	for j in count:
		var dot=Vector2(fx+(j-(count-1)*.5)*26*s,area.end.y-58*s)
		draw_circle(dot,7*s if j==game.picks[i] else 5*s,GOLD if j==game.picks[i] else Color("ffffff66"))
	txt("листай свайпом",fx,area.end.y-28*s,roundi(16*s),MILK,true,roundi(5*s))

func setup(owner_node):
	app=owner_node
	game=app.game
	pad=app.pad
	bold.base_font=font
	bold.variation_embolden=.85
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout()

func layout():
	if not is_inside_tree() or not app: return
	var v=get_viewport().get_visible_rect().size
	var cut=Rect2(Vector2.ZERO,v)
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var screen=Vector2(DisplayServer.screen_get_size())
		var safe=Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area() and screen.x>0 and screen.y>0:
			cut=Rect2(safe.position*v/screen,safe.size*v/screen)
	elif OS.has_feature("web"):
		# The page covers the notch and home bar (viewport-fit=cover); intro.cjs reports their insets.
		var data=JSON.parse_string(str(JavaScriptBridge.eval("window.grillSafe?window.grillSafe():'{}'")))
		if data is Dictionary and data.get("w",0)>0:
			var k=v.x/data.w
			cut=Rect2(data.l*k,data.t*k,v.x-(data.l+data.r)*k,v.y-(data.t+data.b)*k)
	area=cut.grow(-16)
	var top_gap=maxf(20.0,v.y*.035)
	area.position.y+=top_gap
	area.size.y-=top_gap
	compact=area.size.x<1240
	pad.layout(area)
	queue_redraw()

func panel(rect,color,r=14,border=Color.TRANSPARENT,stroke=0):
	color=a(color)
	border=a(border)
	var key=[color,r,border,stroke]
	if not styles.has(key):
		var style=StyleBoxFlat.new()
		style.bg_color=color
		style.set_corner_radius_all(r)
		style.border_color=border
		style.set_border_width_all(stroke)
		styles[key]=style
	draw_style_box(styles[key],rect)

func txt(s,x,y,sz,c=MILK,heavy=true,outline=0):
	s=I18n.t(s)
	var face=bold if heavy else font
	var p=Vector2(x-face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*.5,y+sz*.34).round()
	if outline: draw_string_outline(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,outline,a(Color("14172c")))
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,a(c))

func btn(action,s,x,y,w,h,fill=INK,c=MILK,sz=19,active=false):
	s=I18n.t(s)
	var rect=Rect2(x-w/2,y-h/2,w,h)
	panel(rect,fill,mini(15,int(h*.31)),MILK if active else Color("ffffff44"),2 if active else 1)
	var face=bold
	var text_w=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var fitted=minf(sz,minf((w-18.0)*sz/maxf(1.0,text_w),h*.58))
	txt(s,x,y-1,maxi(10,roundi(fitted)),c)
	buttons.append([rect,action])

func click(p):
	for b in buttons:
		if b[0].has_point(p):
			app.action(b[1])
			return true
	return false

func draw_corner(i,choosing):
	var a=game.pair[i]
	var local=i==app.player_index
	var col=BLUE if local else RED
	var w=minf(445,area.size.x*.349)
	var x=area.position.x if not i else area.end.x-w
	var y=area.position.y
	panel(Rect2(x,y,w,92),Color("10162bea"),18,Color(col,0.82),2)
	var role="ВЫ" if local else "СОП."
	panel(Rect2(x+12,y+11,65,27),col,9)
	txt(role,x+44,y+24,15)
	txt(game.label(i),x+w*.49,y+25,21)
	txt("%d HP"%ceili(a.hp),x+w-63,y+25,18,GOLD)
	for j in 2:
		var rect=Rect2(x+15,y+49+j*21,w-30,13 if not j else 7)
		panel(rect,Color("303a55"),5)
		if j and a.energy_limit()<100:
			var cap=rect.size.x*a.energy_limit()*.01
			draw_rect(Rect2(rect.position+Vector2(cap,0),Vector2(rect.size.x-cap,rect.size.y)),self.a(Color("070a15")))
			draw_rect(Rect2(rect.position+Vector2(cap,-1),Vector2(1.5,rect.size.y+2)),self.a(Color("dfb65b")))
		var value=(a.energy if j else a.hp)/100
		rect.size.x*=value
		if value>.005: panel(rect,GOLD if j else col,4)
	for j in 3:
		draw_circle(Vector2(x+w-17-j*15,y+83),3.5,self.a(GOLD if j<a.wins else Color("566480")))
	if choosing:
		var count=game.roster.size()
		var width=w/count
		for j in count:
			var picked=game.picks[i]==j
			var item_w=width-10
			btn("pick%d:%d"%[i,j],game.roster[j].title,x+width*(j+.5),y+119,item_w,42,col if picked else Color("131a30ed"),MILK,mini(18,int((item_w-18)/maxf(1,game.roster[j].title.length()*.59))),picked)
		var picked_profile=game.roster[game.picks[i]]
		var stats=[["СКОРОСТЬ",picked_profile.speed],["СИЛА",picked_profile.power],["ВЫНОСЛИВОСТЬ",picked_profile.stamina]]
		if compact:
			# Keep all three attributes in the exposed outer columns beside the larger center menu.
			var menu_w=minf(480,area.size.x-32)
			var sx=x+12 if not i else area.get_center().x+menu_w*.5+12
			var row_w=(area.get_center().x-menu_w*.5-8-(x+12)) if not i else (x+w-12-sx)
			var label_w=58.0
			var value_w=29.0
			var bar_w=maxf(24,row_w-label_w-value_w-12)
			for j in 3:
				var sy=y+174+j*22
				txt(stats[j][0],sx+label_w*.5,sy,10,LIGHT)
				var bar=Rect2(sx+label_w+4,sy-4,bar_w,8)
				panel(bar,Color("323852"),4)
				panel(Rect2(bar.position,Vector2(bar.size.x*clampf(stats[j][1],0,1.42)/1.42,bar.size.y)),GOLD if picked_profile.model_index==game.picks[i] else col,4)
				txt("%d"%roundi(stats[j][1]*100),bar.end.x+value_w*.5+3,sy,12,MILK)
		else:
			var stat_w=(w-34)/3.0
			for j in 3:
				var sx=x+17+j*stat_w
				var card=Rect2(sx,y+169,stat_w-8,55)
				panel(card,Color("11172bc9"),11,Color("ffffff18"),1)
				txt(stats[j][0],sx+stat_w*.5,y+181,10,LIGHT)
				var bar=Rect2(sx+9,y+194,stat_w-26,7)
				panel(bar,Color("323852"),4)
				panel(Rect2(bar.position,Vector2(bar.size.x*clampf(stats[j][1],0,1.42)/1.42,bar.size.y)),GOLD if picked_profile.model_index==game.picks[i] else col,4)
				txt("%d"%roundi(stats[j][1]*100),sx+stat_w*.5,y+215,13,MILK)

# Classic console cross: four separate keys pointed at the centre, each with a sunken triangle,
# a diagonal presses the two keys it sits between.
func draw_arrows(center):
	var r=pad.radius*1.3
	var m=pad.move
	if not m:
		for code in pad.keys:
			if code in pad.KEY_DIRS: m+=pad.KEY_DIRS[code]
	var w=r*.52
	for j in 4:
		var d=[Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP][j]
		var n=d.orthogonal()
		var lit=m.dot(d)>.3
		var sink=d*2.0 if lit else Vector2.ZERO   # a pressed key sinks a touch
		var c=center+sink
		var key=PackedVector2Array([c+d*r*.1,c+d*r*.34+n*w*.5,c+d*r*.9+n*w*.5,c+d*r*.9-n*w*.5,c+d*r*.34-n*w*.5])
		var shadow=PackedVector2Array()
		for q in key: shadow.append(q+Vector2(0,4))
		draw_colored_polygon(shadow,a(Color("03060ea0")))
		draw_colored_polygon(key,a(GOLD if lit else Color("2b3350e8")))
		key.append(key[0])
		draw_polyline(key,a(MILK if lit else Color("9bb4dcb0")),2.5,true)
		var tip=c+d*r*.82
		draw_colored_polygon(PackedVector2Array([tip,tip-d*r*.27+n*w*.36,tip-d*r*.27-n*w*.36]),a(INK if lit else Color("c9d6f0e0")))

func draw_pad():
	var center=pad.stick
	var held=pad.fingers.values()
	draw_arrows(center)
	for j in 4:
		var p=pad.centers[j]
		var pressed=j in held or [KEY_Q,KEY_E,KEY_R,KEY_Z][j] in pad.keys
		var r=pad.block_radius if j==2 else pad.action_radius
		# Classic console colours: jab pink (left), hook red (right), block blue (bottom), uppercut green (top).
		var hue=[Color("e88ad0"),Color("ff5a5f"),Color("6aa8ff"),Color("3fd6a0")][j]
		draw_circle(p,r+5,a(Color("07102055")))
		var tint=Color("161b2e").lerp(hue,.3)
		tint.a=.85
		draw_circle(p,r,a(hue if pressed else tint))
		draw_arc(p,r,0,TAU,56,a(MILK if pressed else hue.lightened(.1)),5,true)
		var color=INK if pressed else hue.lightened(.45)
		var glyph_size=clampi(roundi(r*.49),24,32)
		var label_size=clampi(roundi(r*.25),13,16)
		txt(["Л","П","БЛОК","А"][j],p.x,p.y-9,glyph_size,color)
		txt(["Прямой","Хук","Защита","Апперкот"][j],p.x,p.y+roundi(r*.36),label_size,color,false)

# The chef pops out of the bottom-right corner, holds a beat and ducks back (about 1.1 s).
func draw_cameo():
	var t=game.now-game.cameo
	if t<0 or t>1.15: return
	var out=Boxer.curve(t/.14)*(1-Boxer.curve((t-.92)/.2))
	var h=area.size.y*.62
	var w=h*CHEF.get_width()/CHEF.get_height()
	# Head and shoulders show; the rest stays below the screen edge.
	var shown=Vector2(area.end.x-w*.98,area.end.y-h*.66)
	var hidden=Vector2(area.end.x+w*.1,area.end.y+h*.1)
	draw_texture_rect(CHEF,Rect2(hidden.lerp(shown,out),Vector2(w,h)),false)

# Get-up: a round button with a red rim and an up arrow; every tap fills it from the bottom
# with a red gradient, and it is solid red once he is back on his feet.
func draw_getup(c,r):
	var fill=clampf(game.fill,0,1)
	draw_circle(c,r+8,Color("07102088"))
	draw_circle(c,r,Color("101428e6"))
	if fill>0:
		var level=clampf(1.0-2.0*fill,-1,1)
		var a0=asin(level)
		var points=PackedVector2Array()
		var colors=PackedColorArray()
		for k in 41:
			var p=c+Vector2.from_angle(lerpf(a0,PI-a0,k/40.0))*r
			points.append(p)
			# Deep red at the bottom, brighter towards the rising edge.
			colors.append(Color("8e0f1f").lerp(Color("ff3b3b"),clampf((c.y+r-p.y)/(2*r),0,1)))
		if points.size()>2: draw_polygon(points,colors)
	draw_arc(c,r,0,TAU,72,RED,6,true)
	var ink=RED.lerp(MILK,fill)
	var s=r/74.0
	draw_colored_polygon(PackedVector2Array([c+Vector2(0,-42)*s,c+Vector2(32,-6)*s,c+Vector2(13,-6)*s,c+Vector2(13,36)*s,c+Vector2(-13,36)*s,c+Vector2(-13,-6)*s,c+Vector2(-32,-6)*s]),ink)
	buttons.append([Rect2(c-Vector2(r,r)*1.15,Vector2(r,r)*2.3),"getup"])

# Draw the fight layout once at start-up (under the splash) so its fonts and shapes are
# ready; otherwise the first frame of the countdown stalls.
var warm=2

func _draw():
	if not app: return
	sample_fps()
	if warm>0 and game.phase=="intro":
		warm-=1
		if warm==0:
			game.phase="count"
			game.pop="3"
			draw_frame()
			warm_glyphs()
			game.phase="intro"
			game.pop=""
			buttons.clear()
			queue_redraw()
			return
	draw_frame()

# Every glyph the fight and result screens can show, at every size and outline they use,
# drawn once off-screen: rasterising a new glyph mid-fight costs a frame on phones.
func warm_glyphs():
	var abc="АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюяABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?:.,-–«»/%•II "
	for s in [[78,12],[45,12],[24,7],[16,6],[18,6]]: txt(abc,-9000,-9000,s[0],GOLD,true,s[1])
	for s in [17,18,43,46,26,29,23,30,15,51,66,34]:
		txt(abc,-9000,-9000,s,GOLD)
		txt(abc,-9000,-9000,s,GOLD,false)

func draw_loading():
	var x=area.get_center().x
	var y=area.position.y
	var w=minf(area.size.x*.84,870.0)
	var base=area.end.y-84
	draw_rect(Rect2(Vector2.ZERO,size),Color("080b201f"))
	for i in 2:
		var cx=x+(.265 if i else -.265)*w
		panel(Rect2(cx-w*.215,y+20,w*.43,56),RED if i else BLUE,14,Color("ffffff55"),2)
		txt(game.label(i),cx,y+47,mini(29,int(w*.041)),MILK,true,4)
	txt("VS",x,y+46,34,GOLD,true,6)
	panel(Rect2(x-w*.5,base,w,72),INK,16,Color("ffffff44"),1)
	txt(app.load_label,x,base+23,19,MILK)
	txt("%d%%"%roundi(app.load_progress*100),x+w*.5-50,base+23,18,GOLD)
	var track=Rect2(x-w*.5+22,base+45,w-44,10)
	panel(track,Color("39415f"),5)
	track.size.x*=app.load_progress
	if track.size.x>1: panel(track,GOLD,5)

func draw_frame():
	buttons.clear()
	var screen=app.flow_screen+"/"+(game.phase if game.phase in ["intro","end"] else "play")+str(game.select if game.phase=="intro" else 0)
	if screen!=screen_seen:
		screen_seen=screen
		screen_clock=Time.get_ticks_msec()
		star_clock=0
	var x=area.get_center().x
	var y=area.position.y
	var center=area.get_center().y
	var bottom=area.end.y
	var choosing=game.phase in ["intro","end"]
	var playing=game.phase in ["count","fight"]
	if size.y>size.x:
		draw_rect(Rect2(Vector2.ZERO,size),INK)
		txt("Поверните телефон",x,center,40,GOLD)
		return
	if app.flow_screen=="loading":
		draw_loading()
		return
	if app.flow_screen=="mode" and game.phase=="intro":
		draw_mode()
		return
	if app.flow_screen=="connect" and game.phase=="intro":
		draw_connect()
		return
	if app.flow_screen=="career" and game.phase=="intro":
		draw_career()
		return
	if app.flow_screen=="train" and game.phase=="intro":
		draw_train()
		return
	if app.flow_screen=="shop" and game.phase=="intro":
		draw_shop()
		return
	if app.flow_screen=="card" and game.phase=="intro":
		draw_card()
		return
	if app.flow_screen=="photo" and game.phase=="intro":
		draw_photo()
		return
	if app.flow_screen=="fighters" and app.network.active and game.phase=="intro" and game.select>=2:
		draw_online_ready()
		return
	if game.phase=="intro" and game.select<2:
		draw_select()
		return
	var t=Time.get_ticks_msec()
	var elapsed=minf(.1,(t-top_clock)/1000.0)
	top_clock=t
	# Top bars: a slow, smooth ease to half over five seconds once the bout is on; back at once otherwise.
	fight_time=fight_time+elapsed if game.phase in ["fight","down","ko","break","foul","sick","whirl"] else 0.0
	top_alpha=1.0-.5*smoothstep(0.0,5.0,fight_time)
	fade=snappedf(top_alpha,.004)
	for i in 2: draw_corner(i,game.phase=="end")
	panel(Rect2(x-105,y,210,97),INK,17,Color("fbbc51"),2)
	txt("РАУНД  %d / 3"%game.round_no,x,y+21,18,GOLD)
	var sec=ceili(game.remaining)
	txt("%d:%02d"%[int(sec/60.0),sec%60],x,y+60,43,MILK if sec>10 else Color("ff675c"))
	if playing or game.phase in ["ko","break","down","foul","sick","whirl"]:
		if app.network.in_bout: draw_fps(x-144,y)   # online only
		if app.network.in_bout and app.network.pause_used:
			panel(Rect2(x+114,y+3,60,62),Color("20263b99"),15,Color("ffffff33"),1)
			txt("II",x+144,y+34,26,Color("ffffff77"))
		else:
			btn("pause","II",x+144,y+34,60,62,INK,GOLD,26)
		if app.net_stats and app.network.in_bout:
			txt(app.stats_text,x,y+113,16,MILK,true,4)
		draw_cameo()   # under the pad: the chef peeks out from behind the buttons
		fade=.5 if game.phase!="count" else 1.0
		if playing or game.phase in ["foul","sick"] or (game.phase=="down" and game.downed!=app.player_index): draw_pad()
		fade=1.0
		var counting=game.phase=="down"
		if game.pop:
			txt(game.pop,x,center-70 if counting else (center if game.phase=="count" else y+170),78 if game.phase=="count" or (counting and game.pop.length()<3) else 45,GOLD,true,12)
		if counting and game.downed==app.player_index:   # stays up, solid red, while he gets to his feet
			# Get-up: tap the big button; the bar shows how close you are.
			draw_getup(Vector2(x,center+80),74.0)
			if not game.rising: txt("Жми быстрее, пока не досчитали до 10!",x,center+190,18,MILK,true,6)
		if game.status: txt(game.status,x,bottom-125,24,MILK,true,7)
		if not OS.has_feature("mobile") and not pad.touch_active: txt("Стрелки/WASD    Q  Прямой    E  Хук    Z  Апперкот    R  Блок    ↓+удар  в корпус    ↓↓+удар  в пах    R+→→  толчок    ←←  отскок",x,bottom-28,15,MILK,true,6)
		return
	var paused=game.phase=="pause"
	if game.phase=="end":
		fade=game.card_alpha()
		if fade<1.0: buttons.append([Rect2(Vector2.ZERO,size),"skip_end"])   # a tap brings the card up at once
		if fade<.02: return
		if app.career.current>=0 and not app.network.active:
			draw_career_end()
			fade=1.0
			return
	var cy=center+10 if game.phase=="intro" else center+6
	var w=minf(620,area.size.x-32) if game.phase=="intro" else minf(422,area.size.x-32)
	var h=250 if game.phase=="intro" else minf(310 if paused else 388,area.size.y-32)
	var vertical_scale=1.0 if game.phase=="intro" else h/(310.0 if paused else 388.0)
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228f3"),26,Color("f5cb7277"),2)
	if paused:
		txt("ПАУЗА",x,cy-101,46,GOLD)
		if app.network.in_bout and app.network.pause_remaining>0.0:
			txt("Осталось %d сек"%ceili(app.network.pause_remaining),x,cy-66,18,LIGHT,false)
		btn("start","ПРОДОЛЖИТЬ",x,cy-22,344,66,GOLD,INK,26)
		btn("menu","В меню",x,cy+63,344,54)
	else:
		if game.phase!="intro":
			var result="НИЧЬЯ" if game.winner<0 else ("ПОБЕДА" if game.winner==app.player_index else "ПОРАЖЕНИЕ")
			txt("НОКАУТ" if game.knockout else ("ДИСКВАЛИФИКАЦИЯ" if game.dq else "РЕШЕНИЕ СУДЕЙ"),x,cy-159*vertical_scale,roundi(17*vertical_scale),LIGHT)
			txt(result,x,cy-114*vertical_scale,roundi(43*vertical_scale),GOLD)
			var a=game.pair[0]
			var b=game.pair[1]
			txt("Удары  %d : %d     Раунды  %d : %d"%[b.received,a.received,a.wins,b.wins],x,cy-69*vertical_scale,roundi(18*vertical_scale))
			if app.career.scored:
				txt("+%d монет  ·  всего %d"%[app.career.last_coins,app.career.coins],x,cy-44*vertical_scale,roundi(15*vertical_scale),GOLD,false)
			if app.network.in_bout:
				btn("menu","В МЕНЮ",x,cy+16*vertical_scale,320,54*vertical_scale,INK,MILK,22)
				if app.network.host:
					btn("start","РЕВАНШ",x,cy+108*vertical_scale,320,72*vertical_scale,GOLD,INK,30)
				else:
					txt("Ждём решения о реванше",x,cy+108*vertical_scale,20,GOLD)
				fade=1.0
				return
		txt("СЛОЖНОСТЬ БОТА",x,cy-87 if game.phase=="intro" else cy-19*vertical_scale,28 if game.phase=="intro" else roundi(17*vertical_scale),LIGHT)
		var difficulty_step=166.0
		var difficulty_button_w=156.0
		var difficulty_size=26
		if game.phase=="intro":
			var group_w=minf(408.0 if compact else 462.0,w-40.0)
			var gap=clampf(w*.014,6.0,12.0)
			difficulty_button_w=(group_w-gap*2.0)/3.0
			difficulty_step=difficulty_button_w+gap
			difficulty_size=clampi(roundi(difficulty_button_w*.16),16,24)
		else:
			var group_w=minf(462.0,w-40.0)
			var gap=clampf(w*.02,8.0,12.0)
			difficulty_button_w=(group_w-gap*2.0)/3.0
			difficulty_step=difficulty_button_w+gap
			difficulty_size=clampi(roundi(difficulty_button_w*.15*vertical_scale),14,18)
		for j in 3:
			var chosen=app.level==j
			btn("level"+str(j),LEVELS[j],x+(j-1)*difficulty_step,cy-20 if game.phase=="intro" else cy+28*vertical_scale,difficulty_button_w,62 if game.phase=="intro" else 51*vertical_scale,BLUE if chosen else Color("242d48"),MILK,difficulty_size,chosen)
		var start_x=x
		var start_w=420.0
		if game.phase=="intro":
			# Back sits right beside the start button, like on the pick cards.
			var row=minf(560.0,w-40.0)
			btn("back","НАЗАД",x-row*.5+70,cy+61,140,76,Color("242d48"),MILK,24)
			start_w=row-152.0
			start_x=x+row*.5-start_w*.5
		var start_label="НАЧАТЬ БОЙ" if game.phase=="intro" else "РЕВАНШ"
		btn("start",start_label,start_x,cy+61 if game.phase=="intro" else cy+115*vertical_scale,start_w if game.phase=="intro" else minf(380,w-32),76 if game.phase=="intro" else 78*vertical_scale,GOLD,INK,36 if game.phase=="intro" else roundi(29*vertical_scale))
	var labels=["ЗВУК ВКЛ" if app.sound.on else "ЗВУК ВЫКЛ","КОММЕНТ. ВКЛ" if app.sound.commentary else "КОММЕНТ. ВЫКЛ","РЕФЕРИ ВКЛ" if app.arena.referee_enabled else "РЕФЕРИ ВЫКЛ","ЭКОНОМИЯ" if app.arena.low else "ГРАФИКА HDR","ПОЛНЫЙ ЭКРАН"]
	var actions=["sound","comment","referee","quality","full"]
	var count=4
	var group_w=minf(590,area.size.x-24)
	var gap=10.0
	var tile_w=(group_w-gap*(count-1))/count
	for j in count:
		var selected=(j==0 and app.sound.on) or (j==1 and app.sound.commentary) or (j==2 and app.arena.referee_enabled) or (j==3 and not app.arena.low)
		btn(actions[j],labels[j],x+(j-(count-1)*.5)*(tile_w+gap),bottom-30,tile_w,55,Color("11182db8"),MILK,clampi(roundi(tile_w*.092),15,18),selected)

func draw_mode():
	var x=area.get_center().x
	var cy=area.get_center().y
	var w=minf(760.0,area.size.x-32.0)
	var h=minf(420.0,area.size.y-32.0)
	pop_window(Vector2(x,cy))
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228ee"),28,Color("f5cb7277"),2)
	txt("GRILL BOXING",x,cy-h*.5+60,roundi(clampf(w*.065,34,52)),GOLD,true,6)
	txt("ВЫБЕРИТЕ РЕЖИМ ИГРЫ",x,cy-h*.5+116,roundi(clampf(w*.032,19,25)),LIGHT)
	var bw=minf(300.0,(w-54.0)*.5)
	var gap=18.0
	var by=cy+12
	bw=minf(230.0,(w-36.0-gap*2.0)/3.0)
	var step=bw+gap
	end_pop()
	var modes=[["career","КАРЬЕРА",RED,MILK,"%d из 6 соперников · Звёзды %d"%[app.career.stars.filter(func(m): return m&1!=0).size(),app.career.total()]],
		["mode_single","БЫСТРЫЙ БОЙ",GOLD,INK,"Любой боец, любой бот"],["mode_online","ИГРА ПО СЕТИ",BLUE,MILK,"С другом по коду"]]
	for j in 3:
		slide(.1+j*.07,26)
		var m=modes[j]
		var mx=x+(j-1)*step
		btn(m[0],m[1],mx,by,bw,92,m[2],m[3],roundi(clampf(bw*.1,20,26)))
		txt(m[4],mx,by+72,15,LIGHT,false)
	end_pop()

	if app.reminder_state!="":
		var label="НАПОМНИТЬ ЧЕРЕЗ 3 ДНЯ БЕЗ ИГРЫ"
		if app.reminder_state=="on": label="НАПОМИНАНИЕ ВКЛ · ОТКЛЮЧИТЬ"
		if app.reminder_state=="blocked": label="УВЕДОМЛЕНИЯ · ОТКРЫТЬ НАСТРОЙКИ"
		if app.update_activity:
			btn("reminder",label,x-109,cy+h*.5-44,404,52,Color("242d48"),GOLD,18)
			btn("updates","ОБНОВЛЕНИЯ",x+210,cy+h*.5-44,202,52,Color("242d48"),GOLD,18)
		else:
			btn("reminder",label,x,cy+h*.5-44,minf(w-40,460),52,Color("242d48"),GOLD,19)

func draw_connect():
	var x=area.get_center().x
	var cy=area.get_center().y
	var w=minf(620.0,area.size.x-32.0)
	var h=minf(360.0,area.size.y-32.0)
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228ee"),26,Color("f5cb7277"),2)
	txt("ОНЛАЙН-БОЙ",x,cy-h*.5+52,roundi(clampf(w*.055,28,40)),GOLD,true,5)
	if app.network.active:
		txt(app.online_status_text,x,cy-26,roundi(clampf(w*.028,17,22)),LIGHT)
		if app.network.peer_ready:
			txt("До старта: %d сек"%ceili(app.network.lobby_remaining),x,cy+18,18,MILK,false)
		btn("online_back","ОТМЕНА",x,cy+82,minf(300,w-48),62,Color("242d48"),MILK,22)
	else:
		txt("Введите один общий код комнаты",x,cy-76,roundi(clampf(w*.028,17,22)),LIGHT)
		btn("online_create","СОЗДАТЬ КОМНАТУ",x-w*.23,cy+50,minf(250,w*.42),58,GOLD,INK,20)
		btn("online_join","ПОДКЛЮЧИТЬСЯ",x+w*.23,cy+50,minf(250,w*.42),58,BLUE,MILK,20)
		btn("online_back","НАЗАД",x,cy+124,180,48,Color("242d48"),MILK,18)
func draw_online_ready():
	var x=area.get_center().x
	var cy=area.get_center().y
	var w=minf(620.0,area.size.x-32.0)
	var h=minf(330.0,area.size.y-32.0)
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228ee"),26,Color("f5cb7277"),2)
	txt("БОЕЦ ВЫБРАН",x,cy-h*.5+54,roundi(clampf(w*.055,28,40)),GOLD,true,5)
	txt(game.label(app.player_index),x,cy-h*.5+112,roundi(clampf(w*.07,36,52)),MILK)
	var all_ready=app.network.host and app.network.remote_fighter_ready
	var status="Оба бойца готовы" if all_ready else "Ждём, пока соперник выберет бойца…"
	txt(status,x,cy-5,roundi(clampf(w*.028,17,22)),LIGHT)
	if app.network.host:
		btn("start","НАЧАТЬ БОЙ" if all_ready else "ЖДЁМ СОПЕРНИКА",x,cy+88,minf(420,w-48),72,GOLD,INK,roundi(clampf(w*.05,22,32)))
	else:
		txt("Хост начнёт бой, когда оба будут готовы",x,cy+90,roundi(clampf(w*.024,15,19)),LIGHT,false)

# A five-pointed star, filled gold or just an outline.
func star(c:Vector2,r:float,filled:bool,turn:=0.0):
	var pts=PackedVector2Array()
	for k in 10:
		var ang=-PI/2+k*PI/5+turn
		pts.append(c+Vector2(cos(ang),sin(ang))*(r if k%2==0 else r*.45))
	if filled: draw_colored_polygon(pts,a(GOLD))
	else:
		pts.append(pts[0])
		draw_polyline(pts,a(Color("ffffff55")),1.6,true)

func stars_row(c:Vector2,r:float,mask:int):
	for k in 3: star(c+Vector2((k-1)*r*2.4,0),r,mask&(1<<k)!=0)

const STAR_NAMES=["Победа","Нокаутом","Без нокдауна"]
func draw_career():
	var C=app.Career
	var cr=app.career
	var sc=clampf(minf(area.size.x/980.0,area.size.y/600.0),.6,1.15)
	var w=minf(940.0*sc,area.size.x-24.0)
	var h=minf(580.0*sc,area.size.y-16.0)
	var x=area.get_center().x
	var top=area.get_center().y-h*.5
	var left=x-w*.5
	var pad=22.0*sc
	pop_window(Vector2(x,top+h*.5))
	panel(Rect2(left,top,w,h),Color("0d1228f2"),24,Color("f5cb7266"),2)
	# Header: title in the middle, stars and coins as pills in the corners.
	txt("КАРЬЕРА",x,top+36*sc,roundi(34*sc),GOLD,true,roundi(4*sc))
	pill("Звёзды %d / 18"%cr.total(),left+pad,top+36*sc,sc,false)
	pill("%d монет"%cr.coins,left+w-pad,top+36*sc,sc,true)
	# Your fighter between two arrows.
	var fy=top+92*sc
	txt("ТВОЙ БОЕЦ",x,fy-20*sc,roundi(13*sc),LIGHT,false)
	txt(game.roster[cr.fighter].title.to_upper(),x,fy+6*sc,roundi(24*sc),MILK)
	btn("career_fighter_prev","‹",x-150*sc,fy,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	btn("career_fighter_next","›",x+150*sc,fy,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	# Six rungs in a 3 x 2 grid.
	var gap=12.0*sc
	var gx=left+pad
	var gy=top+134*sc
	var cw=(w-pad*2-gap*2)/3.0
	var foot=80.0*sc
	var ch=(top+h-foot-gy-gap)/2.0
	end_pop()
	for i in C.LADDER.size():
		slide(.12+i*.055)
		var rung=C.LADDER[i]
		var r=Rect2(gx+(i%3)*(cw+gap),gy+(i/3)*(ch+gap),cw,ch)
		var open=cr.unlocked(i)
		var won=cr.stars[i]&1!=0
		var champ=i==C.LADDER.size()-1
		var fill=Color("5a2330") if champ and open else (Color("1f2742") if open else Color("131829"))
		var next=open and not won
		# The next fight breathes: its gold frame glows in and out.
		if next: panel(r.grow(3+2*pulse()),Color(GOLD,.06+.08*pulse()),19)
		panel(r,fill,16,Color(GOLD,.6+.4*pulse()) if next else Color("ffffff22"),2 if next else 1)
		var ix=r.position.x+18*sc
		var iy=r.position.y+18*sc
		# Number badge, then name and fighter on the left.
		panel(Rect2(ix,iy,30*sc,30*sc),GOLD if open else Color("2a3150"),8)
		txt(str(i+1),ix+15*sc,iy+15*sc,roundi(17*sc),INK if open else Color("6b7390"))
		ltxt(rung.name,ix+42*sc,iy+8*sc,roundi(20*sc),GOLD if open else Color("6b7390"))
		ltxt(game.roster[rung.model].title,ix+42*sc,iy+29*sc,roundi(13*sc),LIGHT if open else Color("4f5770"),false)
		if open:
			wrap_left(rung.line,ix,iy+64*sc,r.size.x-36*sc,roundi(13*sc),LIGHT)
			for k in 3: star(Vector2(ix+10*sc+k*25*sc,r.end.y-24*sc),10.0*sc,cr.stars[i]&(1<<k)!=0)
			if won: rtxt("ПРОЙДЕН",r.end.x-18*sc,r.end.y-24*sc,roundi(13*sc),Color("8fd18a"))
			else: rtxt("В БОЙ ›",r.end.x-18*sc-3*sc*pulse(5.0),r.end.y-24*sc,roundi(15*sc),GOLD)
			buttons.append([r,"rung%d"%i])
		else:
			lock(Vector2(r.get_center().x,r.position.y+ch*.58),sc)
			txt("Победи «%s»"%C.LADDER[i-1].name,r.get_center().x,r.end.y-24*sc,roundi(13*sc),Color("6b7390"),false)
	slide(.45)
	var by=top+h-foot*.5+2*sc
	btn("menu","НАЗАД",left+pad+80*sc,by,160*sc,46*sc,Color("242d48"),MILK,roundi(18*sc))
	btn("card","КАРТОЧКА",left+w-pad-480*sc,by,170*sc,46*sc,Color("1f8a70"),MILK,roundi(18*sc))
	btn("shop","МАГАЗИН",left+w-pad-300*sc,by,170*sc,46*sc,Color("7a3fb0"),MILK,roundi(18*sc))
	btn("train","ПРОКАЧКА",left+w-pad-100*sc,by,200*sc,46*sc,BLUE,MILK,roundi(18*sc))
	if cr.champion(): txt("ТЫ ЧЕМПИОН ГРИЛЬ-БОКСА!",x,fy+29*sc,roundi(14*sc),GOLD,true,roundi(3*sc))
	end_pop()

# A rounded label in a header corner: left-aligned from x, or right-aligned to x.
func pill(s,x,y,sc,right):
	var sz=roundi(15*sc)
	var tw=bold.get_string_size(I18n.t(s),HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x+28*sc
	var r=Rect2((x-tw) if right else x,y-15*sc,tw,30*sc)
	panel(r,Color("1f2742"),15,Color(GOLD,.45),1)
	txt(s,r.get_center().x,y,sz,GOLD)

func lock(c:Vector2,sc:float):
	var col=Color("5d6680")
	draw_arc(c+Vector2(0,-8*sc),11*sc,PI,TAU,18,col,4*sc,true)
	draw_line(c+Vector2(-11*sc,-8*sc),c+Vector2(-11*sc,-2*sc),col,4*sc)
	draw_line(c+Vector2(11*sc,-8*sc),c+Vector2(11*sc,-2*sc),col,4*sc)
	panel(Rect2(c+Vector2(-17,-3)*sc,Vector2(34,26)*sc),col,6)
	draw_circle(c+Vector2(0,9*sc),3.5*sc,Color("131829"))

# Left-aligned text broken into lines to fit a width.
func wrap_left(s,x,y,width,sz,col):
	s=I18n.t(s)
	var line=""
	var ln=0
	for wd in s.split(" "):
		var t=(line+" "+wd).strip_edges()
		if font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>width and line!="":
			ltxt(line,x,y+ln*(sz+5),sz,col,false)
			ln+=1
			line=wd
		else: line=t
	if line!="": ltxt(line,x,y+ln*(sz+5),sz,col,false)

# Centred text broken into lines to fit a width.
func ltxt_wrap(s,cx,y,width,sz):
	s=I18n.t(s)
	var words=s.split(" ")
	var line=""
	var ln=0
	for wd in words:
		var tryl=(line+" "+wd).strip_edges()
		if font.get_string_size(tryl,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>width and line!="":
			txt(line,cx,y+ln*(sz+4),sz,LIGHT,false)
			ln+=1
			line=wd
		else: line=tryl
	if line!="": txt(line,cx,y+ln*(sz+4),sz,LIGHT,false)

# The shop: cosmetic items for coins; bought ones are put on and taken off for free.
func draw_shop():
	var G=app.Gear
	var cr=app.career
	var sc=clampf(minf(area.size.x/900.0,area.size.y/600.0),.6,1.15)
	# The window keeps to the right: your fighter stands on the left wearing what you try on.
	var w=minf(600.0*sc,area.size.x*.6)
	var h=minf(580.0*sc,area.size.y-16.0)
	var x=area.end.x-w*.5-16.0*sc
	var top=area.get_center().y-h*.5
	var left=x-w*.5
	shop_left=left
	txt("‹   ПОВЕРНУТЬ 360°   ›",(area.position.x+left)*.5,area.end.y-22*sc,roundi(16*sc),MILK,true,roundi(4*sc))
	var pad=26.0*sc
	pop_window(Vector2(x,top+h*.5))
	panel(Rect2(left,top,w,h),Color("0d1228f2"),24,Color("f5cb7266"),2)
	# Same rhythm as the training window: pad round it, gap between blocks, ip inside a row.
	var gap=12.0*sc
	var ip=11.0*sc
	var head_y=top+pad+10*sc
	txt("МАГАЗИН",x,head_y,roundi(34*sc),GOLD,true,roundi(4*sc))
	pill("%d монет"%cr.coins,left+w-pad,head_y,sc,true)
	var gy=head_y+24*sc+gap
	var back_h=46.0*sc
	var note_y=top+h-pad-back_h-gap-8*sc
	var n=G.ITEMS.size()
	var rh=(note_y-8*sc-gap-gy-gap*(n-1))/n
	var bw=170.0*sc
	end_pop()
	for j in n:
		var item=G.product(j,app.frame_index,app.hat_index)
		var owned=cr.purchase_key(item) in cr.owned
		slide(.1+j*.07)
		var r=Rect2(left+pad,gy+j*(rh+gap),w-pad*2,rh)
		var trying=item.id in app.trying
		var on=cr.equipped(item) or trying
		panel(r,Color("1f2742"),14,Color(GOLD,.6) if on else Color(0,0,0,0),2)
		var flash=1.0-clampf((Time.get_ticks_msec()-bought_clock)/450.0,0,1) if bought==j else 0.0
		if flash>0: panel(r,Color(GOLD,.35*flash),14,Color(GOLD,flash),2)
		var cy=r.get_center().y
		var ix=r.position.x+ip
		var bh=(rh-ip*1.5)*.5 if not owned else rh-ip
		var available=r.size.x-bw-ip*3
		if item.id=="glasses":
			frames_rect=Rect2(ix,r.position.y,available,rh)
			var mid=ix+available*.5
			txt("ОЧКИ  ·  %d / %d"%[app.frame_index+1,G.STYLES.size()],mid,cy-14*sc,roundi(14*sc),LIGHT)
			txt(G.STYLES[app.frame_index],mid,cy+10*sc,roundi(18*sc),GOLD if on else MILK)
			for side in [-1,1]:
				btn("frame_prev" if side<0 else "frame_next","‹" if side<0 else "›",mid+side*(available*.5-21*sc),cy,42*sc,rh-ip,Color("303d60"),MILK,roundi(27*sc))
		elif item.id in ["hat","cap"]:
			hats_rect=Rect2(ix,r.position.y,available,rh)
			var mid=ix+available*.5
			txt("НА ГОЛОВУ  ·  %d / %d"%[app.hat_index+1,G.HATS.size()],mid,cy-14*sc,roundi(14*sc),LIGHT)
			txt(item.name,mid,cy+10*sc,roundi(18*sc),GOLD if on else MILK)
			for side in [-1,1]:
				btn("hat_prev" if side<0 else "hat_next","‹" if side<0 else "›",mid+side*(available*.5-21*sc),cy,42*sc,rh-ip,Color("303d60"),MILK,roundi(27*sc))
		else:
			ltxt(item.name,ix,cy-14*sc,roundi(19*sc),GOLD if on else MILK)
			wrap_left(item.line,ix,cy+12*sc,available,roundi(12*sc),LIGHT)
		var bx=r.end.x-ip-bw*.5
		if owned:
			btn("shop%d"%j,"СНЯТЬ" if cr.equipped(item) else "НАДЕТЬ",bx,cy,bw,bh,Color("242d48") if on else BLUE,MILK,roundi(17*sc))
		else:
			var can=cr.coins>=item.price
			btn("try%d"%j,"СНЯТЬ" if trying else "ПРИМЕРИТЬ",bx,cy-bh*.5-ip*.25,bw,bh,Color("242d48") if trying else BLUE,MILK,roundi(15*sc))
			btn("shop%d"%j,"КУПИТЬ  ·  %d"%item.price,bx,cy+bh*.5+ip*.25,bw,bh,GOLD if can else Color("2a3150"),INK if can else Color("7a83a0"),roundi(15*sc))
	slide(.35)
	txt("Примеряй бесплатно. Купленное носишь в карьере, быстрых и онлайн-боях.",x,note_y,roundi(13*sc),LIGHT,false)
	btn("career","НАЗАД",x,top+h-pad-back_h*.5,200*sc,back_h,Color("242d48"),MILK,roundi(18*sc))
	end_pop()

# The fighter card: your fighter turning on the left, his card on the right, a camera to photograph him.
func draw_card():
	var C=app.Career
	var G=app.Gear
	var cr=app.career
	var m=cr.fighter
	var who=game.roster[m]
	var sc=clampf(minf(area.size.x/900.0,area.size.y/600.0),.6,1.15)
	var w=minf(560.0*sc,area.size.x*.56)
	var h=minf(580.0*sc,area.size.y-16.0)
	var x=area.end.x-w*.5-16.0*sc
	var top=area.get_center().y-h*.5
	var left=x-w*.5
	shop_left=left
	txt("‹   ПОВЕРНУТЬ 360°   ›",(area.position.x+left)*.5,area.end.y-22*sc,roundi(16*sc),MILK,true,roundi(4*sc))
	var pad=24.0*sc
	pop_window(Vector2(x,top+h*.5))
	panel(Rect2(left,top,w,h),Color("0d1228f2"),24,Color("f5cb7266"),2)
	var head_y=top+pad+10*sc
	txt("КАРТОЧКА БОЙЦА",x,head_y,roundi(30*sc),GOLD,true,roundi(4*sc))
	var fy=head_y+56*sc
	txt(who.title.to_upper(),x,fy,roundi(26*sc),MILK)
	txt(ROLES[clampi(who.model_index,0,ROLES.size()-1)],x,fy+25*sc,roundi(14*sc),GOLD,false)
	btn("career_fighter_prev","‹",left+pad+24*sc,fy+10*sc,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	btn("career_fighter_next","›",left+w-pad-24*sc,fy+10*sc,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	end_pop()
	# His numbers, with the training on top: a bar each.
	slide(.1)
	var p=cr.trained(who,m,true)
	var vals=[p.speed,p.power,p.stamina,p.reach]
	var sy=fy+58*sc
	var row=30.0*sc
	for j in 4:
		var ry=sy+j*row
		ltxt(C.STAT_NAMES[j],left+pad,ry,roundi(14*sc),LIGHT,false)
		var bar=Rect2(left+pad+150*sc,ry-6*sc,w-pad*2-210*sc,12*sc)
		panel(bar,Color("2f3858"),3)
		var f=clampf(vals[j]/1.25,0.,1.)
		if f>0: panel(Rect2(bar.position,Vector2(bar.size.x*f,bar.size.y)),GOLD,3)
		rtxt("%d"%roundi(vals[j]*100),left+w-pad,ry,roundi(18*sc),MILK)
	# What he has on.
	slide(.18)
	var wy=sy+4*row+16*sc
	# Only what you bought and put on (try-ons stay in the shop).
	var worn=[]
	for id in cr.worn:
		if who.model_index in G.NOT_ON.get(id,[]): continue
		match id:
			"glasses": worn.append("Очки «%s»"%G.STYLES[cr.glasses_style].capitalize())
			"stubble": worn.append("Щетина")
			"hat": worn.append("Шапка-петушок")
			"cap": worn.append("Кепка-сеточка")
			"wraps": worn.append("Бинты")
	ltxt("НА НЁМ",left+pad,wy,roundi(13*sc),LIGHT,false)
	wrap_left(", ".join(worn) if worn else "Ничего из магазина",left+pad+80*sc,wy,w-pad*2-80*sc,roundi(14*sc),MILK)
	# The camera.
	slide(.26)
	var back_h=46.0*sc
	var cy=top+h-pad-back_h-14*sc-34*sc
	var cam=Rect2(left+pad,cy-32*sc,w-pad*2,64*sc)
	var glow=.5+.5*pulse(2.4)
	panel(cam.grow(2+2*glow),Color(GOLD,.08+.06*glow),18)
	panel(cam,GOLD,16,Color("fff2c0"),2)
	var label="СФОТОГРАФИРОВАТЬ"
	var lw=bold.get_string_size(I18n.t(label),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(21*sc)).x
	camera_icon(Vector2(cam.get_center().x-lw*.5-26*sc,cam.get_center().y),17*sc,INK)
	txt(label,cam.get_center().x+18*sc,cam.get_center().y,roundi(21*sc),INK)
	buttons.append([cam,"photo"])
	slide(.34)
	btn("career","НАЗАД",x,top+h-pad-back_h*.5,200*sc,back_h,Color("242d48"),MILK,roundi(18*sc))
	end_pop()

# A camera: body, the bump on top, the lens in a ring, a small flash window.
func camera_icon(c:Vector2,s:float,col:Color):
	panel(Rect2(c+Vector2(-s,-s*.62),Vector2(s*2,s*1.42)),col,maxi(2,roundi(s*.28)))
	panel(Rect2(c+Vector2(-s*.42,-s*.9),Vector2(s*.84,s*.4)),col,maxi(1,roundi(s*.12)))
	draw_circle(c+Vector2(0,s*.1),s*.52,a(GOLD))
	draw_circle(c+Vector2(0,s*.1),s*.36,a(col))
	draw_circle(c+Vector2(-s*.12,-s*.02),s*.1,a(Color(GOLD,.8)))
	draw_rect(Rect2(c+Vector2(s*.5,-s*.42),Vector2(s*.28,s*.16)),a(GOLD))

var shot_clock=0        # when the shutter went (ms)
var review_seen=false
var review_clock=0
func draw_photo():
	var Photo=preload("res://photo.gd")
	var full=Rect2(Vector2.ZERO,size)
	var fr=Photo.frame(size)
	shop_left=size.x
	var sc=clampf(size.y/700.0,.6,1.4)
	var now=Time.get_ticks_msec()
	var shot=(now-shot_clock)/1000.0
	if app.photo_state=="review":
		if not review_seen:
			review_seen=true
			review_clock=now
		draw_review(fr,sc,(now-review_clock)/1000.0)
		return
	review_seen=false
	# Outside the picture: dimmed, like the sides of a phone's camera in portrait.
	var dim=Color(0,0,0,.62)
	draw_rect(Rect2(0,0,fr.position.x,size.y),dim)
	draw_rect(Rect2(fr.end.x,0,size.x-fr.end.x,size.y),dim)
	# Thirds and corner marks.
	for k in [1,2]:
		draw_line(Vector2(fr.position.x+fr.size.x*k/3.,0),Vector2(fr.position.x+fr.size.x*k/3.,size.y),Color(1,1,1,.13),1.)
		draw_line(Vector2(fr.position.x,size.y*k/3.),Vector2(fr.end.x,size.y*k/3.),Color(1,1,1,.13),1.)
	var cl=26*sc
	for corner in [fr.position,Vector2(fr.end.x,0),Vector2(fr.position.x,size.y),fr.end]:
		var sx=1. if corner.x<fr.get_center().x else -1.
		var sy=1. if corner.y<fr.get_center().y else -1.
		var o=corner+Vector2(sx,sy)*10*sc
		draw_line(o,o+Vector2(sx*cl,0),Color(1,1,1,.85),3.)
		draw_line(o,o+Vector2(0,sy*cl),Color(1,1,1,.85),3.)
	# Pose: ‹ name › across the top of the frame.
	var py=34*sc
	var pw=minf(fr.size.x-40*sc,330*sc)
	panel(Rect2(fr.get_center().x-pw*.5,py-21*sc,pw,42*sc),Color(0,0,0,.45),21)
	txt("ПОЗА",fr.get_center().x,py-8*sc,roundi(11*sc),LIGHT,false)
	txt(app.Boxer.POSES[app.pose_index],fr.get_center().x,py+8*sc,roundi(18*sc),GOLD)
	btn("pose_prev","‹",fr.get_center().x-pw*.5+24*sc,py,44*sc,38*sc,Color(0,0,0,0),MILK,roundi(28*sc))
	btn("pose_next","›",fr.get_center().x+pw*.5-24*sc,py,44*sc,38*sc,Color(0,0,0,0),MILK,roundi(28*sc))
	var hint=1.0-clampf((since()-3.0)/.6,0.,1.)
	if hint>0: txt("Крути бойца пальцем",fr.get_center().x,py+44*sc,roundi(14*sc),Color(MILK,hint),true,roundi(3*sc))
	# The shutter: a white disc in a ring; it squeezes in as it fires.
	var sc_c=Vector2(fr.get_center().x,size.y-62*sc)
	var squeeze=1.0-.16*sin(clampf(shot/.22,0.,1.)*PI) if shot_clock>0 else 1.0
	draw_arc(sc_c,40*sc,0,TAU,64,Color(1,1,1,.95),4*sc,true)
	draw_circle(sc_c,32*sc*squeeze,Color(1,1,1,.95) if not app.photo.busy else Color(.85,.85,.85,.95))
	buttons.append([Rect2(sc_c-Vector2(44,44)*sc,Vector2(88,88)*sc),"shutter"])
	# Back on the left; the last shot as a little thumbnail on the right (opens it again).
	btn("photo_close","‹  НАЗАД",fr.position.x*.5,size.y-62*sc,minf(fr.position.x-30*sc,170*sc),46*sc,Color("242d48"),MILK,roundi(17*sc))
	if app.photo.texture and app.photo_state=="aim":
		var th=Rect2(fr.end.x+(size.x-fr.end.x)*.5-34*sc,size.y-62*sc-42*sc,68*sc,84*sc)
		draw_rect(th.grow(3),Color(1,1,1,.9))
		draw_texture_rect(app.photo.texture,th,false)
		buttons.append([th,"photo_review"])
	# The flash: white, gone in a fifth of a second, after a blink of dark as the shutter closes.
	if shot_clock>0 and shot<.4:
		if shot<.06: draw_rect(full,Color(0,0,0,.55))
		else: draw_rect(full,Color(1,1,1,.9*(1.0-clampf((shot-.06)/.3,0.,1.))))

func draw_review(fr:Rect2,sc:float,t:float):
	draw_rect(Rect2(Vector2.ZERO,size),Color("070a1ad8"))
	var tex=app.photo.texture
	if not tex: return
	# The shot flies from the frame on screen down into place, settling from a slight tilt.
	var ph=size.y*.84
	var target=Rect2(size.x*.36-ph*.4,size.y*.08,ph*.8,ph)
	var e=clampf(t/.45,0.,1.)
	e=1.0-pow(1.0-e,3)
	var r=Rect2(fr.position.lerp(target.position,e),fr.size.lerp(target.size,e))
	var turn=deg_to_rad(-4.0)*sin(e*PI)
	draw_set_transform(r.get_center(),turn,Vector2.ONE)
	var local=Rect2(-r.size*.5,r.size)
	draw_rect(local.grow(8*sc*e),Color(1,1,1))
	draw_texture_rect(tex,local,false)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	if t<.12: draw_rect(Rect2(Vector2.ZERO,size),Color(1,1,1,.6*(1.-t/.12)))
	# Where it goes.
	var bx=size.x*.79
	var bw=minf(320*sc,size.x*.34)
	var bh=54*sc
	var gap=14*sc
	var y0=size.y*.5-(bh*4+gap*3)*.5-20*sc
	var come=func(i): return clampf((t-.25-i*.06)/.25,0.,1.)
	var k=come.call(0)
	draw_set_transform(Vector2((1-k)*60,0),0,Vector2.ONE)
	fade=k
	share_btn("photo_tiktok","TIKTOK",bx,y0+bh*.5,bw,bh,Color("111111"),sc,0)
	k=come.call(1)
	draw_set_transform(Vector2((1-k)*60,0),0,Vector2.ONE)
	fade=k
	share_btn("photo_instagram","INSTAGRAM",bx,y0+bh*1.5+gap,bw,bh,Color("c1357f"),sc,1)
	k=come.call(2)
	draw_set_transform(Vector2((1-k)*60,0),0,Vector2.ONE)
	fade=k
	share_btn("photo_save","СОХРАНИТЬ В ГАЛЕРЕЮ",bx,y0+bh*2.5+gap*2,bw,bh,BLUE,sc,2)
	k=come.call(3)
	draw_set_transform(Vector2((1-k)*60,0),0,Vector2.ONE)
	fade=k
	btn("photo_again","ЕЩЁ СНИМОК",bx,y0+bh*3.5+gap*3,bw,bh,Color("242d48"),MILK,roundi(18*sc))
	end_pop()
	if app.photo_note!="": txt(app.photo_note,bx,y0+bh*4+gap*3+30*sc,roundi(14*sc),GOLD,true,roundi(3*sc))

# A share button: the app's colours and a small mark of our own (not their logos).
func share_btn(action,s,x,y,w,h,fill,sc,kind):
	var rect=Rect2(x-w/2,y-h/2,w,h)
	panel(rect,fill,14,Color("ffffff55"),1)
	if kind==1:
		# A sunset sweep across the Instagram button.
		for i in 6:
			var band=Rect2(rect.position.x+rect.size.x*i/6.,rect.position.y,rect.size.x/6.,rect.size.y).grow_individual(0,-2,0,-2)
			if i==0: band.position.x+=6; band.size.x-=6
			if i==5: band.size.x-=6
			draw_rect(band,a(Color("8a3ab9").lerp(Color("f58529"),i/5.)*Color(1,1,1,.55)))
	# The label centred in the room right of the icon, shrunk to fit it.
	var room=rect.size.x-56*sc-14*sc
	var tx=rect.position.x+56*sc+room*.5
	var sz=roundi(minf(19*sc,19*sc*room/maxf(1.,bold.get_string_size(I18n.t(s),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(19*sc)).x)))
	if kind==0:
		txt(s,tx-1.5*sc,y-1.5*sc,sz,Color("25f4ee"))
		txt(s,tx+1.5*sc,y+1.5*sc,sz,Color("fe2c55"))
	var ic=Vector2(rect.position.x+28*sc,y)
	if kind==2:
		draw_line(ic+Vector2(0,-11)*sc,ic+Vector2(0,7)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(-7,0)*sc,ic+Vector2(0,7)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(7,0)*sc,ic+Vector2(0,7)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(-10,12)*sc,ic+Vector2(10,12)*sc,a(MILK),3*sc)
	else:
		# "Send": an arrow out of a box.
		draw_line(ic+Vector2(-9,0)*sc,ic+Vector2(-9,10)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(-9,10)*sc,ic+Vector2(9,10)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(9,10)*sc,ic+Vector2(9,0)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(0,4)*sc,ic+Vector2(0,-12)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(-6,-6)*sc,ic+Vector2(0,-12)*sc,a(MILK),3*sc)
		draw_line(ic+Vector2(6,-6)*sc,ic+Vector2(0,-12)*sc,a(MILK),3*sc)
	txt(s,tx,y,sz,MILK)
	buttons.append([rect,action])

func draw_train():
	var C=app.Career
	var cr=app.career
	var m=cr.fighter
	var sc=clampf(minf(area.size.x/900.0,area.size.y/600.0),.6,1.15)
	var w=minf(760.0*sc,area.size.x-24.0)
	var h=minf(560.0*sc,area.size.y-16.0)
	var x=area.get_center().x
	var top=area.get_center().y-h*.5
	var left=x-w*.5
	var pad=26.0*sc
	pop_window(Vector2(x,top+h*.5))
	panel(Rect2(left,top,w,h),Color("0d1228f2"),24,Color("f5cb7266"),2)
	# One rhythm for every gap: pad round the window, gap between blocks, ip inside a row.
	var gap=12.0*sc
	var ip=16.0*sc
	var head_y=top+pad+16*sc
	txt("ПРОКАЧКА",x,head_y,roundi(34*sc),GOLD,true,roundi(4*sc))
	pill("%d монет"%cr.coins,left+w-pad,head_y,sc,true)
	var fy=head_y+32*sc+gap+22*sc
	txt("БОЕЦ",x,fy-20*sc,roundi(13*sc),LIGHT,false)
	txt(game.roster[m].title.to_upper(),x,fy+6*sc,roundi(24*sc),MILK)
	btn("career_fighter_prev","‹",x-150*sc,fy,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	btn("career_fighter_next","›",x+150*sc,fy,48*sc,44*sc,Color("242d48"),GOLD,roundi(30*sc))
	var p=cr.trained(game.roster[m],m,true)
	var lv=cr.levels_of(m)
	var vals=[p.speed,p.power,p.stamina,p.reach]
	var gy=fy+22*sc+gap
	var back_h=46.0*sc
	var note_y=top+h-pad-back_h-gap-8*sc
	var rh=(note_y-8*sc-gap-gy-gap*3)/4.0
	var bw=160.0*sc
	end_pop()
	for j in 4:
		slide(.1+j*.06)
		var r=Rect2(left+pad,gy+j*(rh+gap),w-pad*2,rh)
		panel(r,Color("1f2742"),14)
		# A bought level flashes the row gold for a moment.
		var flash=1.0-clampf((Time.get_ticks_msec()-bought_clock)/450.0,0,1) if bought==j else 0.0
		if flash>0: panel(r,Color(GOLD,.35*flash),14,Color(GOLD,flash),2)
		var cy=r.get_center().y
		var ix=r.position.x+ip
		ltxt(C.STAT_NAMES[j],ix,cy-11*sc,roundi(17*sc),MILK)
		# Five bars, each filling a third at a time, with faint marks where the thirds meet.
		var bar=Vector2(42*sc,13*sc)
		var last=(lv[j]-1)/C.PARTS
		for k in C.BARS:
			var cell=Rect2(ix+k*(bar.x+6*sc),cy+5*sc,bar.x,bar.y)
			if flash>0 and k==last: cell=cell.grow(flash*3*sc)
			panel(cell,Color("2f3858"),2)
			var part=clampi(lv[j]-k*C.PARTS,0,C.PARTS)
			if part>0: panel(Rect2(cell.position,Vector2(cell.size.x*part/float(C.PARTS),cell.size.y)),GOLD,2)
			for d in range(1,C.PARTS): draw_line(cell.position+Vector2(cell.size.x*d/float(C.PARTS),0),cell.position+Vector2(cell.size.x*d/float(C.PARTS),cell.size.y),a(Color(INK,.55)),maxf(1.0,sc))
		rtxt("%d"%roundi(vals[j]*100),r.end.x-ip-bw-ip*1.5,cy,roundi(26*sc),GOLD if lv[j]>0 else MILK)
		var c=cr.cost(m,j)
		var bx=r.end.x-ip-bw*.5
		if c<0: txt("МАКС",bx,cy,roundi(18*sc),GOLD)
		else:
			var can=cr.coins>=c
			btn("buy%d"%j,"+%.1f%%  ·  %d"%[C.STEPS[j]*game.roster[m].get(C.STATS[j])*100.0,c],bx,cy,bw,rh-ip,GOLD if can else Color("2a3150"),INK if can else Color("7a83a0"),roundi(17*sc))
	slide(.4)
	txt("Деление качается по трети. Супер-удар (зажать П) открывается с силой 90.",x,note_y,roundi(13*sc),LIGHT,false)
	btn("career","НАЗАД",x,top+h-pad-back_h*.5,200*sc,back_h,Color("242d48"),MILK,roundi(18*sc))
	end_pop()

# The main button while a closed fighter is shown: greyed out, nothing to press.
func closed_btn(x,y,w,h,s):
	panel(Rect2(x-w*.5,y-h*.5,w,h),Color("242d48"),15)
	txt("ЛИСТАЙ ДАЛЬШЕ",x,y,roundi(24*s),Color("7a83a0"))

# The career result card: the outcome, the score, three stars that pop in one by one with a
# shadow, glow and sparks, the coins counting up, then the buttons.
func draw_career_end():
	var C=app.Career
	var cr=app.career
	var cur=cr.current
	var won=game.winner==0
	var card=fade
	if star_clock==0 and card>.98: star_clock=Time.get_ticks_msec()
	var t=(Time.get_ticks_msec()-star_clock)/1000.0 if star_clock else 0.0
	var sc=clampf(minf(area.size.x/900.0,area.size.y/600.0),.62,1.12)
	var w=minf(560.0*sc,area.size.x-24.0)
	var h=minf(470.0*sc,area.size.y-12.0)
	var x=area.get_center().x
	var cy=area.get_center().y
	var top=cy-h*.5
	var k=lerpf(.88,1.0,card)
	draw_set_transform(Vector2(x,cy)*(1.0-k),0,Vector2(k,k))
	panel(Rect2(x-w*.5,top,w,h),Color("0d1228f5"),26,Color(GOLD if won else RED,.55),2)
	# Outcome.
	var how="НОКАУТ" if game.knockout else ("ДИСКВАЛИФИКАЦИЯ" if game.dq else "РЕШЕНИЕ СУДЕЙ")
	txt(how+"  ·  "+C.LADDER[cur].name,x,top+30*sc,roundi(15*sc),LIGHT)
	var title="ПОБЕДА" if won else ("НИЧЬЯ" if game.winner<0 else "ПОРАЖЕНИЕ")
	var title_size=roundi(48*sc)
	txt(title,x+3*sc,top+76*sc+4*sc,title_size,Color(0,0,0,.45))
	txt(title,x,top+76*sc,title_size,GOLD if won else Color("ff6b6b"),true,roundi(4*sc))
	# Score in two even boxes.
	var a=game.pair[0]
	var b=game.pair[1]
	var bw=(w-56.0*sc-12.0*sc)/2.0
	var sy=top+128*sc
	for j in 2:
		var r=Rect2(x-w*.5+28*sc+j*(bw+12*sc),sy,bw,44*sc)
		panel(r,Color("1a2240"),12)
		ltxt(["УДАРЫ","РАУНДЫ"][j],r.position.x+14*sc,r.get_center().y,roundi(13*sc),LIGHT,false)
		rtxt("%d : %d"%([b.received,a.received] if j==0 else [a.wins,b.wins]),r.end.x-14*sc,r.get_center().y,roundi(20*sc),MILK)
	# Stars.
	var mask=cr.last_mask
	var row=top+236*sc
	var step=118.0*sc
	for j in 3:
		var c=Vector2(x+(j-1)*step,row)
		var got=mask&(1<<j)!=0
		var st=(t-.15-j*.28)/.42
		# Empty slot first, the star lands into it.
		star(c+Vector2(0,3*sc),30*sc,false)
		if st>0:
			var u=clampf(st,0,1)-1.0
			var e=1.0+2.70158*u*u*u+1.70158*u*u
			var turn=(1.0-clampf(st,0,1))*-.9
			if got:
				# Soft glow behind, a drop shadow, then the star itself.
				var glow=.18+.1*pulse(2.6)
				draw_circle(c,44*sc*e,Color(GOLD,glow*.45*card))
				draw_circle(c,32*sc*e,Color(GOLD,glow*.5*card))
				star_shade(c+Vector2(4,6)*sc,30*sc*e,turn)
				star(c,30*sc*e,true,turn)
				# A burst of sparks right after it lands.
				var spark=clampf(st-1.0,0,1)
				if spark>0 and spark<1:
					for n in 8:
						var dir=Vector2.from_angle(n*TAU/8+.3)
						draw_line(c+dir*(34+30*spark)*sc,c+dir*(40+38*spark)*sc,Color(GOLD,(1.0-spark)*card),2.5*sc,true)
			else:
				star(c,30*sc*e,false,turn)
		txt(STAR_NAMES[j],c.x,row+48*sc,roundi(13*sc),GOLD if got else Color("6b7390"),false)
	# Coins counting up, then news.
	var ny=top+322*sc
	var count=roundi(cr.last_coins*clampf((t-1.1)/.7,0,1))
	var coin_text="+%d монет"%count
	var cw=bold.get_string_size(I18n.t(coin_text),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(18*sc)).x+44*sc
	panel(Rect2(x-cw*.5,ny-17*sc,cw,34*sc),Color("1f2742"),17,Color(GOLD,.5),1)
	txt(coin_text,x,ny,roundi(18*sc),GOLD)
	var news=""
	if cr.newly_open>=0: news="ОТКРЫТ НОВЫЙ БОЕЦ: "+game.roster[cr.newly_open].title.to_upper()
	elif won and cur==C.LADDER.size()-1: news="ТЫ ЧЕМПИОН ГРИЛЬ-БОКСА!"
	elif cr.last_gain: news="Новые звёзды: +%d"%C.count(cr.last_gain)
	if news!="" and t>1.6: txt(news,x,ny+38*sc,roundi(17*sc),GOLD if cr.newly_open>=0 or cur==C.LADDER.size()-1 else MILK,true,roundi(3*sc))
	# Buttons on one baseline.
	var by=top+h-44*sc
	var gbw=(w-56.0*sc-12.0*sc)/2.0
	var lx=x-w*.5+28*sc+gbw*.5
	var rx=x+w*.5-28*sc-gbw*.5
	btn("career","К ЛЕСТНИЦЕ",lx,by,gbw,56*sc,Color("242d48"),MILK,roundi(20*sc))
	if won and cur+1<C.LADDER.size(): btn("rung%d"%(cur+1),"СЛЕДУЮЩИЙ ›",rx,by,gbw,56*sc,GOLD,INK,roundi(20*sc))
	else: btn("start","РЕВАНШ",rx,by,gbw,56*sc,GOLD,INK,roundi(20*sc))
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

# Darken a star (for its drop shadow) by drawing it again in translucent ink.
func star_shade(c:Vector2,r:float,turn:float):
	var pts=PackedVector2Array()
	for n in 10:
		var ang=-PI/2+n*PI/5+turn
		pts.append(c+Vector2(cos(ang),sin(ang))*(r if n%2==0 else r*.45))
	draw_colored_polygon(pts,Color(0,0,0,.5*fade))
