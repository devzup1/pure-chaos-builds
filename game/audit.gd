extends Node
## Reproducible rendered smoke test and GPU benchmark for both editor and release builds.
var g
var step=0
var bench=false
var save_root=""
var samples=[]
var then=0
var reports=[]
var frame_id=0
var sweep=[]
var skin_mode=false
var headless=false
var cinematic=false

func run(main):
	g=main
	headless=DisplayServer.get_name()=="headless"
	var args=OS.get_cmdline_user_args()
	bench="--bench" in args
	if bench and "--load-times" in args:
		set_process(false)
		_time_load(args)
		return
	skin_mode="--skin-check" in args
	save_root=OS.get_user_data_dir()
	if OS.has_feature("editor"):
		save_root=ProjectSettings.globalize_path("res://../checks").simplify_path()
		DirAccess.make_dir_recursive_absolute(save_root)
	elif OS.has_feature("standalone") or OS.has_feature("template"):
		save_root=OS.get_executable_path().get_base_dir()
	if !headless:DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--ultra" in args:g.quality=3
	if "--balanced" in args:g.quality=1
	if "--fast" in args:g.quality=0
	if "--fsr" in args:g.upscaler=1
	if "--dlss" in args:g.upscaler=2
	g.ray_tracing="--rays" in args
	g.day_cycle="--cycle" in args # pictures and timings need steady light
	g.apply_settings()
	DisplayServer.window_set_title("Pure Chaos | Rendering audit")
	print("QA directory ",save_root," resolution ",get_viewport().get_texture().get_size() if !headless else "headless")
	if "--licenses" in args:
		var out=FileAccess.open(save_root+"/Godot notices.txt",FileAccess.WRITE)
		if out:
			out.store_string(Engine.get_license_text()+"\n\n")
			for part in Engine.get_copyright_info():
				out.store_string("\n"+part.name+"\n")
				for section in part.parts:out.store_string("\n"+"\n".join(section.copyright)+"\n"+section.license+"\n")
			var info=Engine.get_license_info()
			for key in info:out.store_string("\n\n"+key+"\n"+info[key])
			out.close()
	then=Time.get_ticks_usec()
	if bench and "--fight" in args:
		set_process(false)
		var fight=preload("res://fight_audit.gd").new()
		add_child(fight)
		fight.begin(g)

func save_shot(id):
	if headless:return
	var im=get_viewport().get_texture().get_image()
	if im:
		im.save_png(save_root+"/"+id+".png")
		print("RENDER ",id," | ",im.get_size()," | ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," draws | ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," primitives")

func _process(_dt):
	if !g:return
	step+=1
	if step==1:print("QA START")
	if !headless and DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_MINIMIZED:RenderingServer.force_draw(false)
	if bench:
		benchmark()
		return
	if skin_mode:
		if step==2:g.switch_page("looks")
		if step%18==1 and step<=162:
			g.set_skin(step/18)
			g.ui.row=g.skin_index
			g.menu_angle=.2
			g.menu_dist=2.96
		if step%18==0:save_shot("wardrobe"+str(g.skin_index))
		if step>=162:g.shutdown()
		return
	match step:
		22:save_shot("title")
		24:g.switch_page("looks")
		45:save_shot("skins")
		46:g.switch_page("options")
		58:save_shot("options")
		59:g.switch_page("keys")
		74:save_shot("controls")
		75:g.switch_page("guide")
		90:save_shot("guide")
		91:g.new_game(false)
		100:save_shot("rooftop")
		101:g.body.position=g.START
		125:save_shot("street")
		126:
			g.wheel=true
			g.ui.wheel_axis=Vector2(.8,.2)
		143:save_shot("wheel")
		144:
			g.wheel=false
			g.toggle_flight()
			Input.action_press("pc_forward")
			Input.action_press("pc_ascend")
		192:save_shot("fly")
		207:
			Input.action_release("pc_forward")
			Input.action_release("pc_ascend")
			g.body.position=Vector3(3.,32.,-30.)
			g.body.velocity=Vector3.ZERO
			g.yaw=-PI/2
			g.pitch=-.15
		218:
			g.select(1)
			g.magic.activate(1)
		267:save_shot("charge")
		281:
			g.magic.charge=1. # pictures, not seconds, count here
			g.magic.release()
		300:save_shot("impact")
		343:save_shot("broken")
		345:
			g.magic.activate(3)
			g.yaw=0.
			g.body.position=Vector3(4.,52.,35.)
			g.pitch=-.34
			g.set_hour(20.)
		369:save_shot("night")
		370:g.magic.activate(12)
		414:save_shot("awake")
		508:
			g.magic.guardian=false
			g.set_hour(13.)
			g.body.position=Vector3(4.,7.,3.)
			g.pitch=-.43
			g.select(9)
			g.magic.activate(9,"silent")
		562:save_shot("storm")
		571:
			g.select(11)
			g.magic.activate(11)
		619:save_shot("vortex")
		620:
			_picture_mode()
			print("QA END")
			g.shutdown()

func report(label):
	if samples.is_empty():return
	var total=0.
	for ms in samples:total+=ms
	samples.sort()
	print("BENCH ",label," quality=",g.quality," frames=",samples.size()," mean_fps=",snappedf(samples.size()*1000./total,.1)," p50_ms=",snappedf(samples[samples.size()/2],.01)," p95_ms=",snappedf(samples[int(samples.size()*.95)],.01)," p99_ms=",snappedf(samples[int(samples.size()*.99)],.01)," calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," GPU MB=",roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.))
	samples.clear()

func _picture_mode():
	if headless:return
	var dlss=g.Upscaling.addon()
	print("PICTURE hour=",snappedf(g.lighting.hour,.001)," upscaler=",g.Upscaling.NAMES[g.upscaler]," 3d_mode=",get_viewport().scaling_3d_mode," scale=",snappedf(get_viewport().scaling_3d_scale,.001)," dlss=",dlss.get_dlss_status() if dlss else "absent"," rays=",g.ray_tracing and g.rays.working()," ",g.rays.fault)

func benchmark():
	var now=Time.get_ticks_usec()
	var dt=(now-then)*.001
	then=now
	if step==8:
		g.new_game(true)
		g.body.position=g.START # the street, as in every earlier benchmark
	if step>95 and step<=335:samples.append(dt)
	if step==335:
		report("street")
		g.toggle_flight()
		g.body.position=Vector3(4,64,135)
		g.pitch=-.21
		Input.action_press("pc_forward")
		Input.action_press("pc_boost")
	if step>385 and step<=625:samples.append(dt)
	if step==625:
		report("flight")
		Input.action_release("pc_forward")
		Input.action_release("pc_boost")
		g.body.position=Vector3(3,8,14)
		g.body.velocity=Vector3.ZERO
		g.pitch=-.21
		g.cinematics=false
		g.magic.activate(9)
		g.magic.activate(12)
		g.magic.activate(11)
	if step>660 and step<=900:
		if step%15==0:g.magic.activate(0)
		samples.append(dt)
	if step==900:
		report("chaos")
		_picture_mode()
		print("BENCH END")
		g.shutdown()

# Measure a normal launch without skipping the portrait or changing the frame cap.
func _time_load(args):
	print("PROFILE ",OS.get_user_data_dir()," ",get_viewport().get_texture().get_size()," quality ",g.quality)
	await RenderingServer.frame_post_draw
	print("TITLE_MS ",Time.get_ticks_msec()," pipelines ",g.Loading._shaders())
	for page in ["characters","costumes","boss_select"]:
		if page=="boss_select" and g.invisible:break
		if page=="costumes":g.choose_hero("--sue" in args)
		g.switch_page(page)
		for i in 12:await RenderingServer.frame_post_draw
	g.doom_selected="--doom" in args
	g.Loading.portraits=["wanda"]
	var start:=Time.get_ticks_msec()
	g.Loading.travel(g,g.new_game.bind(true))
	while g.Loading.up:await RenderingServer.frame_post_draw
	var prepared:int=g.Loading._shaders()
	print("LOAD_MS ",Time.get_ticks_msec()-start," pipelines ",prepared)
	for i in 60:await RenderingServer.frame_post_draw
	print("LOAD END idle pipelines ",g.Loading._shaders()-prepared)
	g.shutdown()
