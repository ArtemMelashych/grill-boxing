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

func a(c):
	return Color(c.r,c.g,c.b,c.a*fade)
# Lobby fighter cards, by model index.
const ROLES=["УНИВЕРСАЛ","СКОРОСТНОЙ","ТАНК","НОКАУТЁР"]
var drag_from=-1.0
var drag=0.0
var card_anim=0.0
var card_clock=0

func drag_start(p):
	if game.phase=="intro" and game.select<2:
		drag_from=p.x
		drag=0.0

func drag_move(p):
	if drag_from>=0:
		drag=p.x-drag_from
		queue_redraw()

func drag_end():
	if drag_from<0: return
	drag_from=-1.0
	if absf(drag)>60: swipe(-1 if drag>0 else 1)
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
	var k=clampi(prof.model_index,0,3)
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
	var damage=lerpf(10.0,20.0,clampf((prof.power-.82)/.48,0,1))
	var sig=Rect2(pad_x,y+382*s,right-pad_x,66*s)
	panel(sig,Color("1a2240"),14,Color(GOLD,.5),1)
	ltxt("СУПЕР-ХУК",sig.position.x+18*s,sig.position.y+21*s,roundi(19*s),GOLD)
	ltxt("Зажми  П  на 1 секунду и отпусти",sig.position.x+18*s,sig.position.y+46*s,roundi(14*s),LIGHT,false)
	rtxt("%d урона"%roundi(damage),sig.end.x-18*s,sig.position.y+33*s,roundi(22*s))
	var by=r.end.y-52*s
	if app.network.active:
		btn("next","ГОТОВО",mx,by,cw-60*s,66*s,GOLD,INK,roundi(30*s))
	elif i==0:
		btn("next","ДАЛЕЕ",mx,by,cw-60*s,66*s,GOLD,INK,roundi(30*s))
	else:
		btn("back","НАЗАД",r.position.x+30*s+70*s,by,140*s,66*s,Color("242d48"),MILK,roundi(22*s))
		btn("next","ВЫБРАТЬ",mx+80*s,by,cw-220*s,66*s,GOLD,INK,roundi(30*s))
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
				panel(Rect2(bar.position,Vector2(bar.size.x*clampf(stats[j][1],0,1.3)/1.3,bar.size.y)),GOLD if picked_profile.model_index==game.picks[i] else col,4)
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
				panel(Rect2(bar.position,Vector2(bar.size.x*clampf(stats[j][1],0,1.3)/1.3,bar.size.y)),GOLD if picked_profile.model_index==game.picks[i] else col,4)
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
	if app.flow_screen=="mode":
		draw_mode()
		return
	if app.flow_screen=="connect":
		draw_connect()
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
	fight_time=fight_time+elapsed if game.phase in ["fight","down","ko","break","foul","sick"] else 0.0
	top_alpha=1.0-.5*smoothstep(0.0,5.0,fight_time)
	fade=snappedf(top_alpha,.004)
	for i in 2: draw_corner(i,game.phase=="end")
	panel(Rect2(x-105,y,210,97),INK,17,Color("fbbc51"),2)
	txt("РАУНД  %d / 3"%game.round_no,x,y+21,18,GOLD)
	var sec=ceili(game.remaining)
	txt("%d:%02d"%[int(sec/60.0),sec%60],x,y+60,43,MILK if sec>10 else Color("ff675c"))
	if playing or game.phase in ["ko","break","down","foul","sick"]:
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
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228ee"),28,Color("f5cb7277"),2)
	txt("GRILL BOXING",x,cy-h*.5+60,roundi(clampf(w*.065,34,52)),GOLD,true,6)
	txt("ВЫБЕРИТЕ РЕЖИМ ИГРЫ",x,cy-h*.5+116,roundi(clampf(w*.032,19,25)),LIGHT)
	var bw=minf(300.0,(w-54.0)*.5)
	var gap=18.0
	var by=cy+12
	btn("mode_single","ОДИНОЧНАЯ ИГРА",x-(bw+gap)*.5,by,bw,92,GOLD,INK,roundi(clampf(bw*.075,20,26)))
	btn("mode_online","ИГРА ПО СЕТИ",x+(bw+gap)*.5,by,bw,92,BLUE,MILK,roundi(clampf(bw*.075,20,26)))
	txt("Один игрок против бота",x-(bw+gap)*.5,by+72,16,LIGHT,false)
	txt("Комната с другом по коду",x+(bw+gap)*.5,by+72,16,LIGHT,false)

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
