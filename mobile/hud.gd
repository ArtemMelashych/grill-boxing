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
var bold=FontVariation.new()
var compact=false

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
		var data=JSON.parse_string(str(JavaScriptBridge.eval("window.grillSafe?window.grillSafe():''")))
		if data is Dictionary and data.get("w",0)>0:
			var k=v.x/data.w
			cut=Rect2(data.l*k,data.t*k,v.x-(data.l+data.r)*k,v.y-(data.t+data.b)*k)
	area=cut.grow(-16)
	compact=area.size.x<1240
	pad.layout(area)
	queue_redraw()

func panel(rect,color,r=14,border=Color.TRANSPARENT,stroke=0):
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
	var face=bold if heavy else font
	var p=Vector2(x-face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*.5,y+sz*.34).round()
	if outline: draw_string_outline(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,outline,Color("14172c"))
	draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func btn(action,s,x,y,w,h,fill=INK,c=MILK,sz=19,active=false):
	var rect=Rect2(x-w/2,y-h/2,w,h)
	panel(rect,fill,mini(15,int(h*.31)),MILK if active else Color("ffffff44"),2 if active else 1)
	txt(s,x,y-1,sz,c)
	buttons.append([rect,action])

func click(p):
	for b in buttons:
		if b[0].has_point(p):
			app.action(b[1])
			return true
	return false

func draw_corner(i,choosing):
	var a=game.pair[i]
	var col=BLUE if not i else RED
	var w=minf(445,area.size.x*.349)
	var x=area.position.x if not i else area.end.x-w
	var y=area.position.y
	panel(Rect2(x,y,w,97),INK,16,col,2)
	var role="ВЫ" if not i else "БОТ"
	panel(Rect2(x+12,y+10,65,29),col,7)
	txt(role,x+44,y+24,16)
	txt(game.label(i),x+w*.49,y+24,22)
	txt("%d HP"%ceili(a.hp),x+w-63,y+24,19,GOLD)
	for j in 2:
		var rect=Rect2(x+15,y+47+j*23,w-30,16 if not j else 9)
		panel(rect,Color("323852"),4)
		var value=(a.energy if j else a.hp)/100
		rect.size.x*=value
		if value>.005: panel(rect,GOLD if j else col,4)
	for j in 3:
		draw_circle(Vector2(x+w-16-j*16,y+90),4,GOLD if j<a.wins else Color("566480"))
	if choosing:
		var count=game.roster.size()
		var width=w/count
		for j in count:
			var picked=game.picks[i]==j
			btn("pick%d:%d"%[i,j],game.roster[j].title,x+width*(j+.5),y+130,width-6,48,col if picked else INK,MILK,mini(19,int((width-14)/maxf(1,game.roster[j].title.length()*.6))),picked)

func draw_pad():
	var center=pad.stick
	var held=pad.fingers.values()
	draw_circle(center,pad.radius,Color("0a153ec9"))
	draw_arc(center,pad.radius,0,TAU,64,Color("91d7ff"),3,true)
	for j in 4:
		var dir=Vector2.from_angle(PI*.5*j)
		draw_line(center+dir*65,center+dir*76,Color("b1dbff"),4,true)
	var knob=center+pad.move*pad.radius*.64
	draw_circle(knob,40,BLUE)
	draw_arc(knob,39,0,TAU,48,MILK,2,true)
	txt("✦" if font.has_char(10022) else "+",knob.x,knob.y,26)
	for j in 4:
		var p=pad.centers[j]
		var pressed=j in held or [KEY_Q,KEY_E,KEY_Z,KEY_R][j] in pad.keys
		var r=51 if j==3 else 46
		draw_circle(p,r,GOLD if pressed else (Color("17438be9") if j==3 else Color("11162cec")))
		draw_arc(p,r,0,TAU,50,MILK if pressed else (Color("81cfff") if j==3 else GOLD),3,true)
		var color=INK if pressed else MILK
		txt(["Л","П","А","БЛОК"][j],p.x,p.y-8,23 if j==3 else 30,color)
		txt(["Прямой","Хук","Апперкот","Защита"][j],p.x,p.y+18,15,color,false)

# Draw the fight layout once at start-up (under the splash) so its fonts and shapes are
# ready; otherwise the first frame of the countdown stalls.
var warm=2

func _draw():
	if not app: return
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
	for i in 2: draw_corner(i,choosing)
	panel(Rect2(x-105,y,210,97),INK,17,Color("fbbc51"),2)
	txt("РАУНД  %d / 3"%game.round_no,x,y+21,18,GOLD)
	var sec=ceili(game.remaining)
	txt("%d:%02d"%[int(sec/60.0),sec%60],x,y+60,43,MILK if sec>10 else Color("ff675c"))
	if playing or game.phase in ["ko","break","down"]:
		btn("pause","II",x+144,y+34,60,62,INK,GOLD,26)
		if playing: draw_pad()
		var counting=game.phase=="down"
		if game.pop: txt(game.pop,x,center-70 if counting else (center if game.phase=="count" else y+170),78 if game.phase=="count" or (counting and game.pop.length()<3) else 45,GOLD,true,12)
		if counting and game.downed==0 and not game.rising:
			# Get-up: tap the big button; the bar shows how close you are.
			var bar=Rect2(x-190,center+150,380,22)
			draw_rect(bar.grow(3),Color("14172c"))
			draw_rect(Rect2(bar.position,Vector2(bar.size.x*game.fill,bar.size.y)),GOLD)
			btn("getup","ВСТАВАЙ!",x,center+75,320,100,GOLD,INK,34)
			txt("Жми быстрее, пока не досчитали до 10!",x,center+195,18,MILK,true,6)
		if game.status: txt(game.status,x,bottom-125,24,MILK,true,7)
		if not OS.has_feature("mobile") and not pad.touch_active: txt("WASD    •    Q  Прямой    E  Хук    Z  Апперкот    R  Блок",x,bottom-28,16,MILK,true,6)
		return
	var paused=game.phase=="pause"
	var cy=center+6
	var w=422
	var h=310 if paused else 388
	panel(Rect2(x-w*.5,cy-h*.5,w,h),Color("0d1228f3"),26,Color("f5cb7277"),2)
	if paused:
		txt("ПАУЗА",x,cy-101,46,GOLD)
		btn("start","ПРОДОЛЖИТЬ",x,cy-22,344,66,GOLD,INK,26)
		btn("menu","В меню",x,cy+63,344,54)
	else:
		if game.phase=="intro":
			txt("ГРИЛЬ",x,cy-140,51)
			txt("БОКС",x,cy-82,66,GOLD)
		else:
			var result="НИЧЬЯ" if game.winner<0 else ("ПОБЕДА" if game.winner==0 else "ПОРАЖЕНИЕ")
			txt("НОКАУТ" if game.knockout else "РЕШЕНИЕ СУДЕЙ",x,cy-159,17,LIGHT)
			txt(result,x,cy-114,43,GOLD)
			var a=game.pair[0]
			var b=game.pair[1]
			txt("Удары  %d : %d     Раунды  %d : %d"%[b.received,a.received,a.wins,b.wins],x,cy-69,18)
		txt("СЛОЖНОСТЬ БОТА",x,cy-19,17,LIGHT)
		for j in 3:
			var chosen=app.level==j
			btn("level"+str(j),LEVELS[j],x+(j-1)*131,cy+28,125,51,BLUE if chosen else Color("242d48"),MILK,18,chosen)
		btn("start","НАЧАТЬ БОЙ" if game.phase=="intro" else "РЕВАНШ",x,cy+115,380,78,GOLD,INK,29)
	var labels=["Звук" if app.sound.on else "Без звука","Комментатор" if app.sound.commentary else "Без голоса","Экономия" if app.arena.low else "Графика HD","Полный экран"]
	var count=3 if OS.has_feature("mobile") or OS.has_feature("web") else 4
	for j in count:
		btn(["sound","comment","quality","full"][j],labels[j],x+(j-(count-1)*.5)*171,bottom-30,163,49,INK,MILK,17)