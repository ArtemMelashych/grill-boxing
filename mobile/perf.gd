extends SceneTree
# Load check before every deploy. Run windowed (GPU timing needs a real renderer):
#   godot --path mobile --script res://perf.gd --resolution 1688x780
# Plays the menu, a whole countdown and a close-range fight with hits, then prints PASS/FAIL
# and exits with code 1 when over budget.
# - avg GPU: steady load (battery, heat). The 2026-12-19 build: ~4.1 menu, ~4.5-5 fight.
# - worst frame: time from frame start to the end of drawing. On this PC it includes waiting
#   for the monitor (~12-16 ms), so a frame over 24 ms is a real stall: on a phone it is
#   a visible hitch (first-time shader compile, loading a file mid-fight, big allocations).
# Budgets are for Artem's dev PC at iPhone landscape size. GPU timing on this PC varies
# by up to 1.5 ms between runs (the GPU changes clocks), so run three times and judge the
# best run for avg GPU; a worst-frame stall that repeats at the same moment is real.
const BUDGET_FIGHT_MS=5.6
const BUDGET_MENU_MS=4.6
# The shawarma (body, filling, flying bits) adds about 20 calls over the other fighters.
const BUDGET_DRAWS=300   # 280 before the referee; he adds ~40 (27 parts, only his roll casts a shadow)
const BUDGET_WORST_FRAME_MS=24.0

var app
var frames=0
var begin_us=0
var acc=0.0
var ring_ms=0.0
var intervals=[]
var previous_us=0
var n=0
var draws=0.0
var worst=0.0
var worst_at=0
var results={}

func _initialize():
	app=load("res://main.tscn").instantiate()
	# Budgets are for a phone: measure the phone graphics path.
	app.arena.phone=true
	root.add_child(app)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	RenderingServer.frame_post_draw.connect(frame_done)

func frame_done():
	if frames<60 or begin_us==0: return
	var ms=(Time.get_ticks_usec()-begin_us)/1000.0
	if ms>worst:
		worst=ms
		worst_at=frames

func sample():
	if previous_us: intervals.append((begin_us-previous_us)/1000.)
	previous_us=begin_us
	acc+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	if app.ring_view:
		ring_ms+=RenderingServer.viewport_get_measured_render_time_gpu(app.ring_view.get_viewport_rid())
	draws=maxf(draws,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	n+=1

func finish(name):
	var fps=1000.*intervals.size()/intervals.reduce(func(a,b):return a+b,0.)
	intervals.sort()
	print("%s: %.2f fps, p95 %.2f ms, p99 %.2f ms, GPU ring %.2f + output %.2f ms, budget level %d"%[name,fps,intervals[int(intervals.size()*.95)],intervals[int(intervals.size()*.99)],ring_ms/n,acc/n,app.arena.budget_level])
	previous_us=0
	intervals.clear()
	results[name]={"ms":(acc+ring_ms)/n,"draws":draws,"worst":worst,"at":worst_at}
	ring_ms=0.
	acc=0.0;n=0;draws=0.0;worst=0.0

func _process(_dt):
	frames+=1
	# SubViewport is created in Main._ready, after SceneTree._initialize.
	if frames==1 and app.ring_view:
		RenderingServer.viewport_set_measure_render_time(app.ring_view.get_viewport_rid(),true)
	begin_us=Time.get_ticks_usec()
	var g=app.game
	if frames>=60 and frames<180: sample()
	if frames==180:
		finish("menu")
		g.select=2   # skip the fighter pick steps straight to the bout

		app.action("start")
	# Countdown, then fighters held close; a strong hit every 40 frames is the heaviest moment.
	if frames>=420:
		g.pair[0].pos=Vector2(-.85,.3)
		g.pair[1].pos=Vector2(.85,-.1)
		if frames%40==0: app.arena.fx("hit",g.pair[1],true)
	if frames>=460 and frames<760: sample()
	if frames==760:
		finish("fight")
		report()
	return false

func report():
	var ok=true
	for name in results:
		var r=results[name]
		var limit=BUDGET_FIGHT_MS if name=="fight" else BUDGET_MENU_MS
		var good=r.ms>0 and r.ms<=limit and r.draws<=BUDGET_DRAWS and r.worst<=BUDGET_WORST_FRAME_MS
		ok=ok and good
		print("%s: avg GPU %.2f ms (budget %.1f), worst frame %.1f ms at frame %d (budget %.0f), peak draws %d (budget %d) %s"%[name,r.ms,limit,r.worst,r.at,BUDGET_WORST_FRAME_MS,r.draws,BUDGET_DRAWS,"PASS" if good else "FAIL"])
	print("PERF ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
