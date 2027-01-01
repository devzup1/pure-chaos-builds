extends Node3D

const SKINS=["Avengers: Age of Ultron","Phoenix Chaos","Seaside Sorceress","Witch of the Evil Eye","Chaos Gown","Immortal Sovereign","Emporium Matron","Twisted Conjurer","Zombie Wanda","Azure Shade","Baxter Building Beauty","Riann Landau","Malice","MCU","Prism Parade","The Life Fantastic"]
const IDS=["1038803","1038301","1038503","1038502","1038500","1038300","1038501","1038304","4024001","1050502","1050310","1050305","1050500","1050800","1050302","1050300"]
const START=Vector3(4,.08,17)
const PERCH=Vector3(85.,23.9,157.) # rooftop at South Quay, facing the downtown towers
const Hero=preload("res://hero.gd")
const Loading=preload("res://loading.gd")
const HERO_SCALE=Hero.WORLD_SCALE
const KEYS={"forward":KEY_W,"back":KEY_S,"left":KEY_A,"right":KEY_D,"flight":KEY_F,"ascend":KEY_SPACE,"descend":KEY_CTRL,"boost":KEY_SHIFT,"cast":-1,"shield":-2,"lift":KEY_Q,"push":KEY_E,"wheel":KEY_TAB,"previous":KEY_BRACKETLEFT,"next":KEY_BRACKETRIGHT,"heavy":KEY_R,"blink":KEY_X,"camera":KEY_C,"clock":KEY_T,"hud":KEY_H,"walk":KEY_V,"freelook":KEY_ALT,"special":KEY_G,
	"quick_1":KEY_1,"quick_2":KEY_2,"quick_3":KEY_3,"quick_4":KEY_4,"quick_5":KEY_5,"quick_6":KEY_6,"pause":KEY_ESCAPE}
const QUICK=["quick_1","quick_2","quick_3","quick_4","quick_5","quick_6"]
var keys=KEYS.duplicate()
var hero
var body
var contacts=preload("res://player_contact.gd").new()
var camera=Camera3D.new()
var lens=CameraAttributesPractical.new()
var title_stage
var lighting=preload("res://atmosphere.gd").new()
var sound=preload("res://sound.gd").new()
const FAST_FLIGHT:=52.0
var city
var pop
var wanted
var fx
var magic
var ui=preload("res://interface.gd").new()
var frame_watch=preload("res://frame_watch.gd").new()
var glide=preload("res://glide.gd").new()
var pad=preload("res://pad.gd").new()
var spare=true          # this picture takes the work that can wait for one without an update
var _owed=true
var config=ConfigFile.new()
var page="title"
var previous_page="title"
var skin_index=6
var wanda_skin:=6
var sue_skin:=13
var invisible:=false
var patrol_only:=false
var sue=preload("res://sue.gd").new()

func choose_hero(use_sue:bool):
	sue.reset()
	invisible=use_sue
	set_skin(sue_skin if invisible else wanda_skin)
	magic.change_hero(invisible)
	equipped=-1
	shock.tint=sue.BLUE if invisible else shock.CHAOS
	if ready_for_input:save()

var combat=false
var doom_selected=false
var flying=false
var cinematic_view=false
var cinematics=true
var show_hud=true
var fps_visible=false
var sensitivity=1.
var shake=.72
var quality=2
var motion_blur:=true
var view_angle:=62.          # field of view, top to bottom, in degrees
var shutter=preload("res://motion_blur.gd").new()
var shade=preload("res://contact_shade.gd").new() # before the shutter, so the blur takes it along
var _waiting_for_dlss:=false
var _applied_quality:=-1
var upscaler=0      # Upscaling.NAMES
var upscale_mode=1  # Upscaling.MODES
var ray_tracing=false
var day_cycle=true
var weather=0       # weather.gd NAMES
var _sky_due=0.        # seconds until the sky catches up with the clock
var invert=false
var vsync=true
var fps_limit=0 # frames per second, 0 for none
var fullscreen=true
var display_mode:=2 # 0 window, 1 borderless desktop, 2 exclusive fullscreen
var resolution:=0
const OUTPUT_SIZES:=[Vector2i.ZERO,Vector2i(960,540),Vector2i(1280,720),Vector2i(1280,800),Vector2i(1366,768),Vector2i(1600,900),Vector2i(1680,1050),Vector2i(1920,1080),Vector2i(1920,1200),Vector2i(2560,1080),Vector2i(2560,1440),Vector2i(2560,1600),Vector2i(3440,1440),Vector2i(3840,2160)]
var _applied_display:=Vector2i(-1,-1)
var gamepad=false
var ready_for_input=false
var wheel=false
var equipped:=-1
var wheel_saved:=[]
var wheel_stick_lock:=false
var wheel_button_lock:=false
var yaw=0.
var facing=0.
const AIM_HOLD=.5      # seconds she stays squared up to the reticle after a bolt
var aiming=0.
var stance_yaw=0.
var looking=false
var travel_yaw=0.
var travel_pitch=0.
var look_button=-1.
var cast_seen=-1
var last_phase=0.
var gaze_pitch=0.
var pitch=-.124
var cine_yaw=0.
var seconds=0.
var flight_time=0.
var step_clock=0.
var menu_angle=0.
var menu_dist=3.06
var menu_height=1.035
var pain=0.
const REGEN_FIGHT:=1.35
const REGEN_REST:=5.4
const REGEN_AWAKENING_BONUS:=2.7
var life=100.
var safe=0.
var note=""
var note_time=0.
var walking=false
var push_time=-1.
var blink_time=-1.
var ls_time=-1.
const HOLD_TIME=.32
var jump_grace=0.
var spam_off=false
var testing=false
var tumble=-1.      # seconds since a blow threw her; below zero she has control
var downed=0.       # seconds left on the ground
var caught=false    # held by something bigger
var piercing:=false # and flies through walls, floors and roofs on the way
var helpless:=false # thrown so hard that she cannot catch herself: ends on solid ground
const DOWNED=1.75
const DEFEAT_SETTLE=.72 # time for the landing pose before the game over screen
var audit=null
var preview_origin=Vector3(4.,32.,15.)
var preview=false
var rim
var key_light
var dash_time=0.
var dash_from=Vector3.ZERO
var dash_to=Vector3.ZERO
var interrupted=false
var trigger_state={}
var room_lamp
var mirror
var verge
var minimap=preload("res://minimap.gd").new()
var freeze=0.          # a few frames of near-stillness when something big lands
var punch=0.           # camera kick, in degrees of view
var lift_here=null     # building whose lift the hero stands in
var lift_time=0.
var lift_goal=0.
var foot=0
var _punched=0.
const DAY_SECONDS=1200. # a full day and night in play
const GRAPHICS=["view_angle","quality","motion_blur","upscaler","upscale_mode","ray_tracing","day_cycle","weather","sensitivity","cinematics","fps_visible","shake","invert","fullscreen","vsync","fps_limit","skin_index"]
const Upscaling=preload("res://upscaling.gd")
var rays=preload("res://rays.gd").new()
var sky_works
var sea
var shock
var camera_cut=false   # the next picture starts somewhere else
const LIFT_SECONDS=1.1
const MAX_FALL=74.     # metres a second, about a hundred and twenty metres of falling
const SLAM=66.         # touching down faster than this sets off the chaos landing
var coasting=false     # flight was cut in the air: her speed carries on until she lands

func _ready():
	testing="--audit" in OS.get_cmdline_user_args() or "--bench" in OS.get_cmdline_user_args() or "--verify" in OS.get_cmdline_user_args()
	# Automated scenes drive actions directly. Ignore unrelated desktop events.
	if testing:set_process_input(false)
	if !testing:config.load("user://preferences.ini")
	# first start on built-in graphics: begin on Low, the player can raise it
	if RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:quality=0
	get_tree().auto_accept_quit=false
	add_child(lighting)
	add_child(sound)
	add_child(camera)
	_create_world()
	camera.current=true
	camera.attributes=lens
	lens.dof_blur_amount=.074
	lens.dof_blur_far_transition=16.
	camera.near=.055
	camera.far=1250
	camera.fov=62.
	add_child(fx)
	fx.eye=camera
	add_child(body)
	var capsule=CollisionShape3D.new()
	capsule.shape=CapsuleShape3D.new()
	capsule.shape.radius=.335*HERO_SCALE
	capsule.shape.height=1.81*HERO_SCALE
	capsule.position.y=capsule.shape.height*.5+.005
	body.add_child(capsule)
	body.collision_layer=2
	body.collision_mask=1
	body.floor_snap_length=.24
	body.position=START
	room_lamp.light_cull_mask=1<<4
	room_lamp.light_color=Color(1.,.94,.86)
	room_lamp.omni_range=5.5
	room_lamp.light_specular=.3
	room_lamp.visible=false
	add_child(room_lamp)
	hero=Hero.new()
	add_child(hero)
	hero.build(clampi(config.get_value("graphics","skin_index",skin_index),0,8))
	add_child(city)
	city.audio=sound
	city.build()
	lighting.plant_mist(city.PARKS)
	minimap.bake(city)
	add_child(verge)
	verge.build(city)
	add_child(mirror)
	mirror.build(city,lighting)
	camera.cull_mask=0xFFFFF&~mirror.sun.layers
	add_child(pop)
	pop.fx=fx
	pop.set_view(camera)
	pop.build(city)
	pop.set_hero(body)
	contacts.setup(self)
	city.dust.connect(fx.dust)
	city.smoke.connect(fx.smoke)
	pop.shot.connect(_shot)
	pop.siren.connect(func(p):sound.cue("siren",p,.72))
	if pop.has_signal("crash"):pop.connect("crash",_crash)
	magic.setup(self)
	add_child(wanted)
	wanted.setup(self)
	for lamp in [rim,key_light]:
		add_child(lamp)
		lamp.omni_range=6.
		lamp.omni_attenuation=1.05
	rim.light_color=Color("fc3455")
	key_light.light_color=Color("ffead8")
	_read_preferences()
	rays.setup(self)
	shade.setup(self)
	shutter.setup(self)
	apply_settings()
	set_hour(config.get_value("world","hour",15.5))
	add_child(sea)
	sea.setup(self)
	city.splash.connect(sea.splash)
	add_child(shock)
	shock.setup(self)
	glide.setup(self)
	add_child(sky_works)
	sky_works.setup(self)
	wanda_skin=clampi(config.get_value("heroes","wanda",skin_index),0,8)
	sue_skin=clampi(config.get_value("heroes","sue",13),9,15)
	sue.setup(self)
	choose_hero(config.get_value("heroes","invisible",false))
	_setup_menu()
	switch_page("title")
	ready_for_input=true
	if testing and !"--verify" in OS.get_cmdline_user_args():
		audit=load("res://audit.gd").new()
		add_child(audit)
		audit.run(self)
	print("PURE CHAOS | READY | ",OS.get_name()," | ",RenderingServer.get_video_adapter_name()," | ",pop.targets.size()," targets")

func _create_world():
	body=CharacterBody3D.new()
	city=preload("res://city.gd").new()
	pop=preload("res://population.gd").new()
	wanted=preload("res://wanted.gd").new()
	fx=preload("res://fx.gd").new()
	magic=preload("res://powers.gd").new()
	rim=OmniLight3D.new()
	key_light=OmniLight3D.new()
	room_lamp=OmniLight3D.new()
	mirror=preload("res://mirror.gd").new()
	verge=preload("res://verge.gd").new()
	sky_works=preload("res://weather.gd").new()
	sea=preload("res://sea.gd").new()
	shock=preload("res://shock.gd").new()

func _read_preferences():
	for prop in GRAPHICS:
		set(prop,config.get_value("graphics",prop,get(prop)))
	display_mode=clampi(int(config.get_value("graphics","display_mode",2 if fullscreen else 0)),0,2)
	resolution=int(config.get_value("graphics","resolution",0))
	if !resolution_fits(resolution):resolution=0
	pad.setup(self)
	if testing:weather=1 # clear, so every run sees the same city
	sound.master_volume=config.get_value("audio","master",1.)
	sound.volume=config.get_value("audio","effects",.8)
	sound.ambient=config.get_value("audio","ambient",.62)
	sound.music=config.get_value("audio","music",0. if sound.volume<.005 and sound.ambient<.005 else .52)
	lighting.env.adjustment_saturation=config.get_value("graphics","saturation",1.09)
	lighting.brightness=config.get_value("graphics","brightness",1.)
	for action in keys:
		var fallback=keys[action]
		if action=="heavy":fallback=config.get_value("controls","order",KEY_R)
		keys[action]=config.get_value("controls",action,fallback)
	# A pre-upgrade binding on G belongs to the player.
	var prior=keys.duplicate()
	prior.erase("special")
	if prior.values().has(keys.special):
		for key in [KEY_G,KEY_Z,KEY_B,KEY_N,KEY_H,KEY_J,KEY_K,KEY_L,KEY_P,KEY_U,KEY_I,KEY_O,KEY_F7,KEY_F8]:
			if !prior.values().has(key):
				keys.special=key
				break
	# Keep a user's prior binding on V even when upgrading from the old layout.
	var occupied=keys.duplicate()
	occupied.erase("walk")
	if keys.walk in occupied.values():
		for key in [KEY_G,KEY_Z,KEY_B,KEY_N,KEY_K,KEY_J,KEY_L,KEY_M,KEY_U,KEY_O,KEY_P,KEY_I,KEY_F8]:
			if key not in occupied.values():
				keys.walk=key
				break
	bind()

func _setup_menu():
	var overlay=CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(ui)
	ui.g=self
	ui.setup()

func bind():
	for act in keys:
		var name_="pc_"+act
		if !InputMap.has_action(name_):InputMap.add_action(name_,.22)
		InputMap.action_erase_events(name_)
		var ev
		if keys[act]<0:
			ev=InputEventMouseButton.new()
			ev.button_index=-keys[act]
		else:
			ev=InputEventKey.new()
			ev.physical_keycode=keys[act]
		InputMap.action_add_event(name_,ev)
		var code:int=pad.map.get(act,pad.NONE)
		InputMap.action_set_deadzone(name_,clampf(pad.pull-.15,.03,.9) if code>=100 else .22)
		if code>=0 and !pad.shared(act):InputMap.action_add_event(name_,pad.event(code)) # tap and hold of one button are told apart in _input

func label(action):
	var v=keys[action]
	if v<0:return {1:"LMB",2:"RMB",3:"MMB",8:"M4",9:"M5"}.get(-v,"Mouse "+str(-v))
	return OS.get_keycode_string(v)

func save():
	if testing:return
	config.set_value("heroes","wanda",wanda_skin)
	config.set_value("heroes","sue",sue_skin)
	config.set_value("heroes","invisible",invisible)
	config.set_value("graphics","display_mode",display_mode)
	config.set_value("graphics","resolution",resolution)
	for prop in GRAPHICS:
		config.set_value("graphics",prop,wanda_skin if prop=="skin_index" else get(prop))
	for action in keys:config.set_value("controls",action,keys[action])
	pad.save()
	config.set_value("audio","master",sound.master_volume)
	config.set_value("audio","effects",sound.volume)
	config.set_value("graphics","saturation",lighting.env.adjustment_saturation)
	config.set_value("graphics","brightness",lighting.brightness)
	config.set_value("audio","ambient",sound.ambient)
	config.set_value("audio","music",sound.music)
	config.set_value("world","hour",lighting.hour)
	config.save("user://preferences.ini")

func _apply_upscaling():
	_waiting_for_dlss=!Upscaling.apply(get_viewport(),upscaler,upscale_mode,quality,rays.enabled)

func resolution_fits(index:int)->bool:
	if index==0:return true
	if index<0 or index>=OUTPUT_SIZES.size():return false
	if DisplayServer.get_name()=="headless":return true
	var monitor:=DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var d:Vector2i=OUTPUT_SIZES[index]
	return d.x<=monitor.x and d.y<=monitor.y

func _apply_display():
	if DisplayServer.get_name()=="headless":return
	if !resolution_fits(resolution):resolution=0
	var key:=Vector2i(display_mode,resolution)
	if key==_applied_display:return
	var mode:DisplayServer.WindowMode=[DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][display_mode]
	var screen:=DisplayServer.window_get_current_screen()
	if DisplayServer.window_get_mode()!=mode:
		if display_mode!=0 and _applied_display.x>0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_mode(mode)
	var target:Vector2i=OUTPUT_SIZES[resolution]
	if display_mode==0:
		var desk:=DisplayServer.screen_get_usable_rect(screen)
		var room:=(desk.size-Vector2i(36,76)).max(Vector2i(320,180))
		var dim:=target if resolution else Vector2i(1600,900)
		var fit:=minf(1.,minf(float(room.x)/dim.x,float(room.y)/dim.y))
		var size:=Vector2i(Vector2(dim)*fit)
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(desk.position+(desk.size-size)/2)
	# Keep the monitor at its desktop timing. Scale the selected output
	# uniformly, then let FSR/DLSS pick its internal size within that output.
	var win:=get_window()
	win.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP if resolution else Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size=target if resolution else Vector2i(1920,1080)
	win.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT if resolution else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_applied_display=key
	Upscaling.cut()

func apply_settings():
	fullscreen=display_mode!=0
	if !testing:_apply_display()
	if _applied_quality!=quality:
		_applied_quality=quality
		lighting.set_quality(quality)
		fx.quality=quality
		pop.quality=quality
		city.kit.quality=quality
		verge.set_quality(quality)
		mirror.quality=quality
		mirror.match_light(lighting)
		if sky_works.g:sky_works.set_quality(quality)
		city.chip_limit=[180,320,520,700][quality]
	rays.switch(ray_tracing)
	shade.enabled=quality>=2 and shade.rd!=null and !rays.enabled
	lighting.env.ssao_enabled=false # contact_shade.gd does this, indoors as well
	_apply_upscaling()
	shutter.enabled=motion_blur and shutter.rd!=null
	if testing:return
	Engine.max_fps=fps_limit
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)

func set_hour(h):
	lighting.set_time(h)
	city.set_time(lighting.hour)
	pop.set_dusk(maxf(1.-lighting.day,smoothstep(.1,.7,lighting.gloom)))
	mirror.match_light(lighting)
	fx.haze_look.set_shader_parameter("daylight",Color(.16,.17,.22).lerp(Color(1.05,1.,.94),lighting.day*(1.-.6*lighting.gloom)))

# The sun glides. The sky, its light on everything and the lamps follow in steps too small to see.
func pass_time(dt:float):
	lighting.hour=fposmod(lighting.hour+dt*24./DAY_SECONDS,24.)
	lighting.aim()
	_sky_due-=dt
	if _sky_due<=0.:
		_sky_due=.25
		set_hour(lighting.hour)

func set_skin(index:int):
	skin_index=index
	if index>=9:sue_skin=index
	else:wanda_skin=index
	dress(wanda_skin if title_stage and title_stage._active else skin_index) # the title is always Wanda's

## Puts a costume on the model that is shown, with the colours that go with it.
func dress(index:int):
	if hero.has_method("skin"):hero.skin(index)
	fx.palette(index>=9)
	if rim:rim.light_color=Color("58b8ff") if index>=9 else Color("fc3455")

## A costume for the hero it belongs to, whoever is being played.
func wear(index:int):
	if (index>=9)==invisible:
		set_skin(index)
		return
	if index>=9:sue_skin=index
	else:wanda_skin=index
	dress(index)

## A filmed scene is running and the controls wait.
func staged()->bool:return magic.blast.busy() or wanted.boss.busy()
func reeling()->bool:return tumble>=0. or downed>0. or caught

func trace(a:Vector3,b:Vector3)->Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))

func notice(s:String,duration=1.9):
	note=s
	note_time=duration

func switch_page(next:String):
	if ready_for_input and next=="pause":sound.ui("ui_open",.84,.8)
	if page=="looks" and next!="looks":dress(skin_index)
	if next in ["looks","options","keys","guide","changelog"] and page in ["title","pause"]:previous_page=page
	if page=="play" and next!="play":
		stance_yaw=hero.rotation.y
		look_button=-1.
		looking=false
		if wheel:_close_wheel(false)
		push_time=-1.
		blink_time=-1.
		ls_time=-1.
		trigger_state.clear()
		if invisible:sue.pause()
		if magic.charging:magic.cancel_hold()
	page=next
	shutter.playing=page=="play"
	frame_watch.reset()
	preview=page in ["title","characters","costumes","boss_select","looks"] or (page in ["options","keys","guide","changelog"] and previous_page=="title")
	if !testing:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if page=="play" else Input.MOUSE_MODE_VISIBLE
	ui.enter_page()
	if page in ["title","characters","costumes","boss_select","changelog"]:
		if not title_stage:
			title_stage=preload("res://title_stage.gd").new()
			add_child(title_stage)
			title_stage.setup(self)
		title_stage.enter(self)
		return
	if title_stage:title_stage.leave(self)
	if page=="game_over":return # keep the final landing view behind the menu
	if page=="play":
		if title_stage:
			title_stage.queue_free()
			title_stage=null
		rim.visible=false
		key_light.visible=false
		hero.global_position=body.position
		hero.rotation.y=stance_yaw
		camera.fov=64.
		camera_tick(.016,true)
	elif preview:
		hero.reset_dive()
		menu_position(.016)
	else:
		rim.visible=false
		key_light.visible=false
		hero.global_position=body.position
		hero.rotation.y=stance_yaw
		camera_tick(.016,true)

func new_game(battle:bool):
	sue.reset() # a house she was holding goes back
	steady()
	life=100.
	safe=0.
	pain=0.
	hero.reset_dive()
	combat=battle
	patrol_only=battle and (invisible or patrol_only)
	if patrol_only or !battle:doom_selected=false
	wanted.begin(battle)
	yaw=0.
	facing=0.
	stance_yaw=0.
	gaze_pitch=0.
	looking=false
	look_button=-1.
	pitch=-.16
	body.global_position=PERCH
	body.velocity=Vector3.ZERO
	hero.rotation.y=0.
	walking=false
	flying=false
	menu_angle=0.
	switch_page("play")
	notice("Starlake   /   "+("Combat" if combat else "Free roam"),2.2)
	sound.cue("sue_launch" if invisible else "launch",PERCH,.58,1.08)

func retry_hulk():
	steady()
	hero.reset_after_fall()
	magic.reset_for_retry()
	life=100.
	pain=0.
	freeze=0.
	punch=0.
	dash_time=0.
	coasting=false
	jump_grace=0.
	aiming=0.
	note_time=0.
	body.velocity=Vector3.ZERO
	shock.fronts.clear()
	fx.kick=0.
	fx.pulse=0.
	for path in fx.trail:path.clear()
	wanted.boss.retry()
	stance_yaw=facing
	spam_off=Input.is_action_pressed("pc_cast")
	wheel_button_lock=Input.is_action_pressed("pc_ascend") or Input.is_action_pressed("pc_descend")
	switch_page("play")

func restart(home=false):
	magic.reset_arts()
	save()
	if !home:
		get_tree().set_meta("doom_selected",doom_selected)
		get_tree().set_meta("patrol",patrol_only)
		get_tree().set_meta("resume",combat)
	get_tree().reload_current_scene()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ready_for_input and page=="play" and life>0. and !testing:switch_page("pause")
	if what==NOTIFICATION_WM_CLOSE_REQUEST and ready_for_input:shutdown()

func shutdown():
	if interrupted:return
	interrupted=true
	save()
	ready_for_input=false
	sound.stop_all()
	# Leave one mixing cycle to retire queued spatial voices at high frame rates.
	await get_tree().process_frame
	OS.delay_msec(150)
	get_tree().quit()

func _open_wheel():
	if wanted.doom and wanted.doom.locked:return
	if magic.charging or magic.host or magic.cinema>0.:return
	push_time=-1.
	blink_time=-1.
	wheel_saved=magic.variants.duplicate()
	wheel=true
	sound.ui("sue_open" if invisible else "ui_open",.73,1.2)
	ui.pick=-1
	ui.wheel_axis=Vector2.ZERO

func _close_wheel(confirm:bool):
	ui.update_pick()
	var school=ui.pick
	var commit=confirm and school>=0
	# Browsing is provisional. Discard all other schools' previews even
	# on confirmation, so quick casts keep each last deliberate choice.
	if wheel_saved.size()==magic.variants.size():
		for i in wheel_saved.size():
			if !commit or i!=school:magic.variants[i]=wheel_saved[i]
	wheel_saved.clear()
	wheel=false
	wheel_stick_lock=gamepad and stick(true).length()>.22
	if Input.is_action_pressed("pc_cast"):spam_off=true
	if commit:
		equipped=school
		sound.ui("sue_accept" if invisible else "ui_accept",.65,1.12)
		notice("%s   /   %s to cast"%[magic.TITLES[magic.spell(school)],ui.binding("special")],2.15)
	else:sound.ui("sue_back" if invisible else "ui_back",.68)
	ui.pick=-1
	ui.wheel_axis=Vector2.ZERO

func quick_slot(e:InputEvent)->int:
	if !e.is_pressed() or e.is_echo():return -1
	for i in QUICK.size():
		if e.is_action_pressed("pc_"+QUICK[i]):return i
	return -1

func _wheel_input(e):
	# Releasing Tab, LB or the stick never selects or casts.
	if e is InputEventMouseMotion:
		ui.wheel_axis=(ui.wheel_axis+e.relative*.009).limit_length(1.)
		return
	if !e.is_pressed() or e.is_echo():return
	var key=e.keycode if e is InputEventKey else 0
	var pad=e.button_index if e is InputEventJoypadButton else -1
	var button=e.button_index if e is InputEventMouseButton else -1
	if pad==JOY_BUTTON_START or (key!=KEY_ESCAPE and e.is_action_pressed("pc_pause")):
		switch_page("pause")
		return
	if pad in [JOY_BUTTON_A,JOY_BUTTON_B]:wheel_button_lock=true
	if key==KEY_ESCAPE or button==MOUSE_BUTTON_RIGHT or pad==JOY_BUTTON_B or e.is_action_pressed("pc_wheel"):
		_close_wheel(false)
		return
	var slot=quick_slot(e)
	if slot>=0:
		ui.wheel_axis=Vector2.UP.rotated(float(slot)*TAU/6.)
		ui.update_pick()
		return
	ui.update_pick()
	if (button==MOUSE_BUTTON_LEFT or pad==JOY_BUTTON_A or key in [KEY_ENTER,KEY_KP_ENTER] or (e is InputEventAction and e.is_action_pressed("pc_cast"))):
		if button==MOUSE_BUTTON_LEFT or e.is_action_pressed("pc_cast"):spam_off=true
		if ui.pick>=0:_close_wheel(true)
		return
	var next=button==MOUSE_BUTTON_WHEEL_DOWN or e.is_action_pressed("pc_next")
	var prev=button==MOUSE_BUTTON_WHEEL_UP or e.is_action_pressed("pc_previous")
	if ui.pick>=0 and (next or prev):magic.cycle(ui.pick,1 if next else -1)

func _input(e):
	if !ready_for_input or interrupted or Loading.up:return
	glide.back()
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value)>.4):
		gamepad=true
		pad.touched(e.device)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length()>2.):gamepad=false
	if page!="play":
		ui.handle(e)
		return
	if life<=0.:return
	if e.is_action_released("pc_cast") or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and !e.pressed):spam_off=false
	if ui.lesson_input(e):return
	if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		# a trigger sends its position all the time: act once when it is pulled far enough, once when it is let go
		var held:bool=trigger_state.get(e.axis,false)
		if held==(e.axis_value>(pad.pull-.15 if held else pad.pull)):return
		trigger_state[e.axis]=!held
		for act in pad.map:
			if pad.map[act]!=100+e.axis or pad.shared(act):continue
			var press=InputEventAction.new()
			press.action="pc_"+act
			press.pressed=!held
			press.set_meta("pad",100+e.axis)
			_input(press)
		return
	if wheel and e.has_meta("pad") and e.is_action("pc_cast"): # in the wheel only its own buttons choose
		if e.pressed:spam_off=true
		return
	if wheel:
		_wheel_input(e)
		return
	if e.is_action_pressed("pc_pause") or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_START and e.pressed):
		switch_page("pause")
		return
	if e is InputEventMouseMotion:
		if magic.cinema<=0.:
			yaw-=e.relative.x*.0025*sensitivity
			pitch=clampf(pitch-e.relative.y*.0023*sensitivity*(-1. if invert else 1.),-1.34,1.29)
	if staged() or reeling():return
	if invisible and sue.lifting():
		if e.is_action_pressed("pc_lift"):sue.throw_house()
		return
	if magic.host:
		if e.is_action_pressed("pc_heavy"):magic.blast.start()
		elif e.is_action_pressed("pc_flight"):
			magic.unhost()
			spam_off=Input.is_action_pressed("pc_cast")
		elif e.is_action_pressed("pc_cast"):magic.duel.punch()
		elif e.is_action_pressed("pc_lift") or e.is_action_pressed("pc_shield"):magic.duel.grip()
		elif e.is_action_pressed("pc_push"):magic.duel.drop(true)
		elif e.is_action_pressed("pc_hud"):show_hud=!show_hud
		return
	if magic.charging and e.is_action_released("pc_"+magic.hold_action):
		magic.release()
		return
	if wanted.doom and wanted.doom.locked and e.is_action_pressed("pc_wheel"):return
	if e.is_action_pressed("pc_wheel"):
		_open_wheel()
		return
	if e.is_action_pressed("pc_special") and !((magic.grab or magic.slab) and pad.code(e) in [pad.map.next,pad.map.previous]):
		if equipped<0:_open_wheel()
		else:magic.invoke(equipped)
		return
	if magic.grab or magic.slab:
		var n=0
		if e is InputEventMouseButton and e.pressed and e.button_index in [4,5]:
			n=1 if e.button_index==5 else -1
		elif e.is_action_pressed("pc_previous") or e.is_action_pressed("pc_next"):
			n=1 if e.is_action_pressed("pc_next") else -1
		if n:
			magic.grip_distance=clampf(magic.grip_distance-n*2.,7.,39.)
			return
	var slot=quick_slot(e)
	if slot>=0:
		magic.invoke(slot)
		return
	if e.is_action_pressed("pc_walk"):walking=!walking
	if pad.code(e)==pad.map.boost and pad.shared("walk"):
		if e.pressed:ls_time=0.
		else:
			if ls_time>=0. and ls_time<.20 and !flying:walking=!walking
			ls_time=-1.
	if e.is_action_pressed("pc_hud"):show_hud=!show_hud
	if pad.code(e)==pad.map.camera and pad.shared("freelook"):
		if e.pressed:
			look_button=0.
			_begin_look()
		else:
			if look_button>=0. and look_button<.21:_toggle_camera()
			look_button=-1.
	elif e.is_action_pressed("pc_camera"):_toggle_camera()
	if e.is_action_pressed("pc_freelook"):_begin_look()
	if e.is_action_pressed("pc_clock"):
		set_hour(lighting.hour+2.)
		sound.ui("ui_accept",.64,.83)
		notice(ui.clock_text())
	if e.is_action_pressed("pc_flight"):toggle_flight()
	if invisible:
		sue.input(e)
		return
	if e.is_action_pressed("pc_blink") and magic.wait("blink")<=0.:
		if Input.is_action_pressed("pc_boost"):blink(true)
		else:blink_time=0.
	if e.is_action_released("pc_blink") and blink_time>=0.:
		blink()
		blink_time=-1.
	if e.is_action_pressed("pc_cast"):magic.activate(0)
	if e.is_action_pressed("pc_push"):push_time=0.
	if e.is_action_released("pc_push") and push_time>=0.:
		push_time=-1.
		magic.activate(4)
	if e.is_action_pressed("pc_heavy"):
		if magic.grab:magic.arm()
		else:magic.activate(1,"heavy")
	if e.is_action_pressed("pc_shield"):magic.activate(3)
	if e.is_action_pressed("pc_lift"):magic.activate(2,"lift")

func _holds(delta):
	if ls_time>=0.:ls_time+=delta
	if wheel or magic.host or reeling() or staged():
		push_time=-1.
		blink_time=-1.
		return
	if push_time>=0.:
		push_time+=delta
		if push_time>=HOLD_TIME:
			push_time=-1.
			magic.activate(5)
	if blink_time>=0.:
		blink_time+=delta
		if blink_time>=HOLD_TIME:
			blink_time=-1.
			blink(true)

func select(id:int):
	if magic.charging:magic.release()
	magic.selected=id
	sound.ui("sue_accept" if invisible else "ui_accept",.67,.87+id*.024)
	ui.pick=-1

func toggle_flight():
	flying=!flying
	flight_time=0.
	coasting=!flying
	if flying:
		body.velocity.y=maxf(6.8,body.velocity.y*.33)
		body.global_position.y+=.075
		if invisible:sue.gust(body.position,1.)
		else:fx.wave(body.position,4.3,fx.CRIMSON)
		fx.light(body.position,3.7,6.,sue.ICE if invisible else Color("ff143e"))
		sound.cue("sue_launch" if invisible else "launch",body.position,.84)
		fx.kick=.065
	else:
		sound.cue("sue_coast" if invisible else "cloth",body.position,.51,.85)

func blink(through=false):
	if magic.wait("blink")>0.:return
	var start=body.position
	var path=-camera.global_basis.z
	if !flying and path.y<0.:
		path.y=0.
		path=path.normalized()
	var phase_through=through or Input.is_action_pressed("pc_boost")
	var dest=start+path*(54. if phase_through else (39. if magic.awake>0 else 21.))
	if !phase_through:
		for h in [.43*HERO_SCALE,1.42*HERO_SCALE]:
			var hit=trace(start+Vector3.UP*h,dest+Vector3.UP*h)
			if hit:dest=hit.position-Vector3.UP*h-path*.67
	else:
		# Check the entire capsule at the destination. Never leave the body inside solid walls.
		var point=start
		for i in range(54,1,-1):
			var end=start+path*i
			if city.fence(end)!=end or end.y>255.:continue
			end.y=maxf(city.ground_y(end)+.055,end.y)
			if space_free(end):
				point=end
				break
		dest=point
	dest=city.fence(dest)
	dest.y=maxf(city.ground_y(dest)+.04,dest.y)
	if dest.distance_to(start)<1.1 or !space_free(dest):
		sound.cue("fizzle",start,.46)
		notice("No clear space ahead",1.2)
		return
	magic.recharge.blink=magic.BLINK_REST
	dash_time=.34
	dash_from=start+Vector3.UP*HERO_SCALE
	dash_to=dest+Vector3.UP*HERO_SCALE
	fx.wave(dash_from,3.)
	fx.lightning(dash_from,dash_to,.28,fx.CRIMSON,.33)
	body.position=dest
	body.velocity=Vector3.ZERO
	if dest.y>start.y+2.:flying=true
	hero.arrive()
	fx.wave(dash_to,3.)
	camera_tick(.016,true)
	sound.cue("blink",dest,.89,.86 if phase_through else 1.)

func space_free(pos:Vector3)->bool:
	contacts.refresh(self,pos,Vector3.ZERO)
	var q=PhysicsShapeQueryParameters3D.new()
	q.shape=body.get_child(0).shape
	q.transform=Transform3D(Basis.IDENTITY,pos+body.get_child(0).position)
	q.collision_mask=body.collision_mask
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

## Small arms fire from the ground. Some go wide, past the hero and into whatever is behind.
func _shot(origin,dest,hurt:=8.,miss:=.4):
	if invisible and sue.active("deflect") and !trace(origin,dest):
		sound.cue("sue_shield",sue.core(),.57,1.11)
		sue.shoot(sue.core(),magic.aim,0)
		return
	if invisible and sue.misdirecting():miss=1.
	if !combat or trace(origin,dest):return
	sound.cue("shot",origin,.7)
	if randf()<miss:
		var way=(dest-origin).normalized()
		var side=way.cross(Vector3.UP if absf(way.y)<.9 else Vector3.RIGHT).normalized().rotated(way,randf()*TAU)
		var past=dest+side*randf_range(.85,1.7)
		var end=past+(past-origin).normalized()*24.
		var hit=trace(origin,end)
		if hit:
			end=hit.position
			fx.blast(end,.6,fx.GOLD,.16)
		fx.tracer(origin,end,.024,fx.GOLD,.16)
		sound.cue("whoosh",past,.3,1.9)
		return
	var point=dest+(origin-dest).normalized()*1.32 if magic.guardian or dash_time>0. else dest
	fx.tracer(origin,point,.021,fx.GOLD,.1)
	fx.blast(point,.82,fx.GOLD,.21)
	harm(hurt,point)

## Damage from anything. True when it got through the shield.
func harm(amount:float,point:Vector3,push:=Vector3.ZERO)->bool:
	if !combat or life<=0. or staged():return false
	if magic.guardian or dash_time>0. or (invisible and sue.lifting()):
		sound.cue("sue_shield" if invisible else "shield_hit",point,.8)
		magic.guard_hit=.3
		if invisible:sue.look.ring(point,(point-body.position).normalized(),1.,.35,.8)
		else:fx.wave(point,1.6,fx.CRIMSON,.4)
		return false
	if safe>0.:return false
	if magic.awake>0.:amount*=.5
	sound.cue("sue_hurt" if invisible else "hit",point,.7,.82)
	life=maxf(0.,life-amount)
	safe=.3
	pain=.48
	fx.kick=maxf(fx.kick,.127)
	hero.jolt(hero.global_basis.orthonormalized().transposed()*(hero.global_position+Vector3.UP-point).normalized()*minf(1.5,.4+amount*.05))
	if life==0.:_defeat(push)
	elif push.length()>=15.:knock(push)
	elif push!=Vector3.ZERO and !magic.host:body.velocity+=push
	return true

func _defeat(push:Vector3,disintegrated:=false):
	if caught:wanted.boss._let_go(Vector3.ZERO)
	magic.unhost()
	magic.doom_awake=false
	magic.awake=0.
	magic.cinema=0.
	magic.cast=-1
	lift_time=0.
	lift_here=null
	looking=false
	wanted.shells.clear()
	if disintegrated:
		hero.visible=false
		flying=false
		body.velocity=Vector3.ZERO
		steady()
		switch_page("game_over")
		return
	var velocity:Vector3=push if push.length()>=15. else (body.velocity+push).limit_length(18.)
	_start_fall(velocity)

## Thrown: no steering until she lands or catches herself.
func knock(push:Vector3):
	if life<=0. or magic.host or caught or staged():return
	_start_fall(push)

func _start_fall(push:Vector3):
	magic.cancel_hold()
	if wheel:_close_wheel(false)
	flying=false
	flight_time=0.
	coasting=true
	tumble=0.
	downed=0.
	body.velocity=push
	if Vector2(push.x,push.z).length()>1.:
		facing=atan2(push.x,push.z)
		hero.rotation.y=facing
	hero.toss(push.length())
	fx.shake(clampf(push.length()*.022,.35,.8))
	if invisible:sue.look.hit(body.position+Vector3.UP,2.5,push.normalized(),.6)
	else:fx.wave(body.position+Vector3.UP,3.4,fx.LILAC,.35)
	sound.cue("sue_boost" if invisible else "whoosh",body.position,.8,.75)

## She catches herself in the air.
func recover():
	tumble=-1.
	helpless=false
	downed=0.
	flying=true
	coasting=false
	flight_time=.5
	body.velocity=body.velocity*.2+Vector3.UP*4.5
	safe=maxf(safe,.45)
	hero.right()
	if invisible:sue.catch_air()
	else:
		fx.wave(body.position+Vector3.UP,5.,fx.CRIMSON,.45)
		fx.light(body.position+Vector3.UP,5.,8.)
	for i in (0 if invisible else 18):fx.mote(body.position+Vector3.UP,Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.)).normalized()*randf_range(4.,9.),.13,.45,fx.CRIMSON if i%3 else fx.LILAC)
	fx.kick=maxf(fx.kick,.06)
	sound.cue("sue_launch" if invisible else "launch",body.position,.9,1.15)

func steady():
	tumble=-1.
	downed=0.
	caught=false
	helpless=false
	hero.settle()

## After both skeletons are posed, solve the whole-body rotation around
## the same ankle on every outfit. The camera tracks her hips independently.
func pin(at:Vector3,turn:float,drag:Vector3,floor_y:float):
	hero.hang()
	var kit=hero.outfit
	var ankle:Vector3=kit.point(kit.bones.foot_l)
	var head:Vector3=kit.point(kit.bones.head)
	var pelvis:Vector3=kit.point(kit.bones.pelvis)
	var facing_basis:=Basis(Vector3.UP,turn)
	var axis:Vector3=facing_basis*(head-ankle).normalized()
	var basis:=Basis(Quaternion(axis,drag))*facing_basis
	var anchor:=at
	var chin:=basis*(head-ankle)*HERO_SCALE
	anchor.y=maxf(at.y,floor_y+.17-minf(0.,chin.y))
	hero.global_transform=Transform3D(basis.scaled(Vector3.ONE*HERO_SCALE),anchor-basis*ankle*HERO_SCALE)
	body.position=hero.to_global(pelvis)-Vector3.UP*.82
	body.position.y=maxf(body.position.y,floor_y+.04)
	body.velocity=Vector3.ZERO

func face(way:Vector3):
	yaw=atan2(-way.x,-way.z)
	facing=yaw
	pitch=clampf(atan2(way.y,Vector2(way.x,way.z).length()),-1.,1.)
	gaze_pitch=pitch
	hero.rotation.y=yaw

func _reel(dt):
	var jump=!wheel_button_lock and Input.is_action_just_pressed("pc_ascend")
	var v=body.velocity
	if tumble>=0.:
		tumble+=dt
		if life>0. and ((jump and tumble>.2 and !helpless) or sea.under or tumble>9.):
			recover()
			return
		v*=exp(-dt*.12)
		# between the walls of a building she keeps going level
		v.y=maxf(-MAX_FALL,v.y-(3. if v.length()>13. and city.under_roof(body.position) else 24.)*dt)
	else:
		downed-=dt
		if life<=0.:return
		if jump:downed=minf(downed,hero.RISE)
		v.x=move_toward(v.x,0.,dt*32.)
		v.z=move_toward(v.z,0.,dt*32.)
		v.y=-.6 if body.is_on_floor() else maxf(-MAX_FALL,v.y-24.*dt)
	if life>0.:hero.lie(downed)
	v=contacts.move(self,dt,v,Vector3.ZERO,false,false)
	_place()
	# The bay has a depth limit instead of a collision shape for the seabed.
	var landed:bool=body.is_on_floor() or (life==0. and body.position.y<=city.BED)
	if tumble>=0. and (tumble>.12 or life==0.) and landed:
		var hard=clampf(v.length()/40.,.3,1.)
		tumble=-1.
		helpless=false
		downed=DEFEAT_SETTLE if life==0. else DOWNED
		coasting=false
		if life==0.:body.velocity=Vector3.ZERO
		else:body.velocity*=Vector3(.5,0.,.5)
		hero.drop()
		fx.kick=maxf(fx.kick,.16*hard)
		fx.dust(body.position,2.5,7)
		fx.wave(body.position+Vector3.UP*.08,5.*hard)
		sound.cue("sue_land" if invisible else "land",body.position,1.,.8)
		sound.cue("sue_hurt" if invisible else "hit",body.position,.7*hard,.7)

func _crash(pos:Vector3,strength:float):
	sound.cue("hit",pos,clampf(strength*.52,.18,.64),.75)
	fx.blast(pos,2.2+strength*1.4,fx.GOLD,strength*.5)

func stick(right:bool)->Vector2:
	return pad.stick(right)

func _toggle_camera():
	cinematic_view=!cinematic_view
	notice("Cinema camera" if cinematic_view else "Follow camera")

func _begin_look():
	if looking:return
	travel_yaw=yaw
	travel_pitch=pitch
	looking=true

func _turn_hero(dt,axes,direction):
	# Idle, hover, and vertical thrust keep the last world-space heading.
	# Only directed spells turn Wanda toward the lens' aiming ray.
	var directed=magic.cast in [0,1,2,7,8,9,10,11] and not (magic.cast==10 and magic.guardian)
	var initial=magic.cast!=cast_seen or magic.phase<last_phase
	aiming=maxf(0.,aiming-dt)
	if invisible and sue.aiming():aiming=maxf(aiming,.3)
	if initial and magic.cast>=0 and !invisible:aiming=AIM_HOLD if magic.cast==0 else 0.
	var askew=0.
	if aiming>0.:
		# While she fires, her body stays with the reticle and her legs carry her any which way.
		facing=yaw
		gaze_pitch=pitch
		# Something right in front of her must not drag the arm sideways, so look past it.
		var ray:Vector3=magic.aim-camera.global_position
		var mark=camera.global_position+ray.normalized()*maxf(ray.length(),camera.global_position.distance_to(hero.global_position)+9.)
		hero.sight=hero.sight.slerp((mark-hero.to_global(hero.outfit.shoulders[1])).normalized(),1.-exp(-dt*30.)).normalized()
		if !flying and axes.length()>.12:
			# sidestepping, the hips give way a little; the arm and the eyes stay on target
			var side=wrapf(atan2(-direction.x,-direction.z)-yaw,-PI,PI)
			if absf(side)>PI*.5+.1:side=wrapf(side+PI,-PI,PI)
			askew=side*.45
	elif directed and (initial or magic.charging):
		facing=yaw
		gaze_pitch=pitch
	elif not directed or magic.phase>.65:
		if axes.length()>.12:
			facing=atan2(-direction.x,-direction.z)
		gaze_pitch=atan2(direction.y,maxf(.01,Vector2(direction.x,direction.z).length())) if flying and axes.length()>.12 else 0.
	cast_seen=magic.cast
	last_phase=magic.phase
	var swing=angle_difference(hero.rotation.y,facing+askew)*(1.-exp(-dt*(24. if directed and aiming<=0. else 14.5)))
	# swinging round to fire and back is one smooth turn, never a snap
	if hero.aimed>0. or aiming>0.:swing=clampf(swing,-dt*13.,dt*13.)
	hero.rotation.y=wrapf(hero.rotation.y+swing,-PI,PI)

func movement(dt):
	if wanted.boss.busy():
		body.velocity=wanted.doom.coast if wanted.doom else Vector3.ZERO
		hero.global_position=body.position
		return
	var axes=(Input.get_vector("pc_left","pc_right","pc_forward","pc_back")+stick(false)).limit_length()
	if caught:
		body.velocity=Vector3.ZERO
		hero.global_position=body.position
		return
	if reeling():
		_reel(dt)
		return
	if Loading.up or staged() or magic.awakening.on or (invisible and sue.lifting()):axes=Vector2.ZERO # no walking off the roof before the player can see it
	var speed=Input.is_action_pressed("pc_boost") and (ls_time<0. or ls_time>=.2 or flying)
	var rising=!wheel_button_lock and Input.is_action_pressed("pc_ascend")
	var sinking=!wheel_button_lock and Input.is_action_pressed("pc_descend")
	if look_button>=0.:
		look_button+=get_physics_process_delta_time()
		if not pad.down(pad.map.camera):look_button=-1.
	var free=not magic.host and (Input.is_action_pressed("pc_freelook") or look_button>=0.)
	if free:_begin_look()
	else:looking=false
	var turn=Basis(Vector3.UP,travel_yaw if looking else yaw)
	var direction=turn*Vector3(axes.x,0,axes.y)
	var jump=!wheel_button_lock and Input.is_action_just_pressed("pc_ascend")
	if magic.blast.busy() and magic.host:return
	if magic.host:
		var gait=2.9 if magic.duel.held else (7.5 if speed else 4.6)
		if magic.host.punch_t>.12:gait*=.43
		if jump and !magic.duel.held and !magic.host.free_fall:sound.cue("jump",magic.host.position,.5)
		pop.move_host(magic.host,direction*gait+Vector3.UP*(6.4 if jump and !magic.duel.held else 0.),dt)
		return
	var grounded=body.is_on_floor()
	var v=body.velocity
	if flying:
		flight_time+=dt
		var forward=Basis(Vector3.RIGHT,travel_pitch if looking else pitch)*Vector3(0,0,axes.y)
		direction=turn*(forward+Vector3(axes.x,float(rising)-float(sinking),0)).limit_length(1.)
		v=magic.rush.steer(direction,speed,v)
		var target_speed=magic.rush.TOP if magic.rush.on else (FAST_FLIGHT if speed else 16.)*(1.37 if magic.awake>0 and !magic.doom_awake else 1.)*(.55 if sea.under else 1.)
		if wanted.doom and wanted.doom.locked:target_speed*=.5
		var desired=direction*target_speed
		if flight_time<.43 and !sinking:desired.y=maxf(desired.y,(.43-flight_time)*14.)
		v=v.lerp(desired,1.-exp(-dt*(5.7 if direction.length()>.12 else 8.4)))
		if sinking and grounded and flight_time>.24:toggle_flight()
	else:
		jump_grace=.12 if grounded else jump_grace-dt
		var planar=direction*(9.5 if speed else (1.24 if walking else 4.8))
		if grounded:coasting=false
		if coasting:
			# Steering bends the path. Only the air slows her.
			var drift=Vector3(v.x,0.,v.z)*exp(-dt*.22)
			if axes.length()>.12:drift=drift.move_toward(direction.normalized()*maxf(drift.length(),planar.length()),dt*24.)
			v.x=drift.x
			v.z=drift.z
		else:
			v.x=move_toward(v.x,planar.x,dt*45.)
			v.z=move_toward(v.z,planar.z,dt*45.)
		if jump and jump_grace>0:
			v.y=8.15
			jump_grace=0.
			sound.cue("sue_jump" if invisible else "jump",body.position,.54)
		elif !grounded:v.y=maxf(-MAX_FALL,v.y-22.*dt)
		elif v.y<0.:v.y=-.6
		# a footstep each time a heel comes down
		var beat=int(hero.motion.gait*2.)
		if beat!=foot and grounded and axes.length()>.23:
			var footfall=("sue_" if invisible else "wanda_")+("indoor" if sound.indoor>.37 else "step")
			sound.cue(footfall,body.position,.55 if speed else (.29 if walking else .41),1.08 if speed else (.94 if walking else 1.))
			city.prints.step(body.position+direction*(.24 if speed else .16),direction,1. if beat%2 else -1.,.27*HERO_SCALE)
		foot=beat
	if invisible:
		v=sue.follow(v,dt)
	_turn_hero(dt,axes,direction)
	if invisible:sue.face_target(dt)
	v=contacts.move(self,dt,v,direction,speed,sinking)
	# Flying steeply into the ground is a landing. A shallow brush keeps her in the air.
	if flying and body.is_on_floor() and !grounded and flight_time>.24 and v.y< -10. and v.y< -.5*v.length():
		flying=false
		flight_time=0.
	if body.is_on_floor() and !grounded and v.y< -5.:
		var weight=clampf(absf(v.y)/24.,.28,1.3)
		sound.cue("sue_land" if invisible else "land",body.position,.35+.5*weight,1.17-.25*weight)
		if v.y< -21.:sound.cue("sue_thud" if invisible else "rumble",body.position,.49*weight)
		fx.kick=.15*weight
		if invisible:sue.gust(body.position+Vector3.UP*.08,weight)
		else:fx.wave(body.position+Vector3.UP*.08,3.5*weight,fx.CRIMSON)
		# Flight contact decides whether to breach. Residual speed after
		# releasing boost must never blow away a roof we just landed on.
		var street=body.position.y<city.GROUND-.3
		if !flying and v.y< -21.:hero.crouch(1. if v.y<= -SLAM else .72)
		fx.around_hero=true
		if invisible:
			if speed and v.y< -21.:magic.impact(body.position,8.*weight,26.,1.3)
		elif v.y<= -SLAM:_chaos_landing(street)
		elif v.y< -21.:
			if street:magic.impact(body.position,6.*weight,15.,1.1)
			else:fx.blast(body.position,6.*weight,fx.CRIMSON,1.1)
		fx.around_hero=false
	_place()

func _place():
	var p=city.fence(body.position)
	p.y=clampf(p.y,city.BED if city.inland(p.x,p.z)<0. else -.2,255.)
	if p.y>=255.:body.velocity.y=minf(body.velocity.y,0.)
	body.position=p
	hero.global_position=p

# The hardest landing. On a street it breaks what stands close by. A roof keeps her up, as in any landing.
func _chaos_landing(street:bool):
	var at=body.position+Vector3.UP*.15
	if street:magic.impact(at,12.,32.,1.5)
	else:
		fx.blast(at,9.,fx.CRIMSON,1.4)
		pop.panic(at,22.)
	fx.wave(at,17.,fx.LILAC,.85)
	fx.wave(at,8.,fx.GOLD,.5)
	fx.surge(at,9.)
	fx.spire(at,2.8,13.,fx.CRIMSON,1.2)
	fx.spire(at,1.3,7.,fx.GOLD,.9)
	for i in 6:
		var way=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/6.+randf()*.6)
		fx.lightning(at,at+way*randf_range(6.,11.)+Vector3.UP*randf_range(0.,1.6),.09,fx.LILAC if i%2 else fx.CRIMSON,.4)
	fx.light(at+Vector3.UP,9.,20.)
	freeze=.05
	punch=5.
	sound.cue("blast",at,.95,.8)

# Standing in a lift: ascend and descend choose a floor. The ride is a short fade.
func use_lift(dt)->bool:
	if lift_time>0.:
		var before=lift_time
		lift_time-=dt
		if before>LIFT_SECONDS*.5 and lift_time<=LIFT_SECONDS*.5:
			body.position=Vector3(lift_here.core.x,lift_goal+.06,lift_here.core.z)
			hero.global_position=body.position
		return true
	lift_here=null if flying or magic.host else city.lift_at(body.position)
	if !lift_here:return false
	var way=0 if wheel_button_lock else int(Input.is_action_just_pressed("pc_ascend"))-int(Input.is_action_just_pressed("pc_descend"))
	if way==0:return false
	var best=null
	for y in city.stops(lift_here):
		if (y-body.position.y)*way>1. and (best==null or absf(y-body.position.y)<absf(best-body.position.y)):best=y
	if best!=null:
		lift_goal=best
		lift_time=LIFT_SECONDS
		city.ride(lift_here,best)
		body.velocity=Vector3.ZERO
		sound.cue("lift",body.position,.54)
	return true

# Rooms are lit in their shaders; one lamp that touches only the hero keeps her matched to them.
func room_light(dt):
	var level=city.indoor_at(magic.host.position if magic.host else body.position)
	room_lamp.light_energy=lerpf(room_lamp.light_energy,level*1.5,1.-exp(-dt*7.))
	room_lamp.visible=room_lamp.light_energy>.02
	room_lamp.position=body.position+Vector3(0,2.5,0)+camera.global_basis.z*1.1

func menu_position(dt):
	var wardrobe=page=="looks"
	var focus=preview_origin+Vector3.UP*(1.08*HERO_SCALE)
	hero.global_position=preview_origin
	hero.rotation.y=PI+(.14 if !wardrobe else menu_angle)
	hero.animate(dt,Vector3.ZERO,true,false,-.08,-1,0.,false,false,false)
	var d=(menu_dist if wardrobe else 2.34)*HERO_SCALE
	var target=preview_origin+Vector3.UP*(menu_height if wardrobe else 1.28)*HERO_SCALE
	target.x-=d*(.36 if wardrobe else .348)
	camera.fov=44.
	lens.dof_blur_far_enabled=quality>=2
	lens.dof_blur_far_distance=d+1.6
	camera.global_position=target+Vector3(sin(seconds*.22)*.1,.015,d)
	camera.look_at(target)
	rim.visible=true
	key_light.visible=true
	rim.position=focus+Vector3(1.5,.78,-1.25)
	key_light.position=focus+Vector3(-.7,1.4,1.86)
	rim.light_energy=3.2
	key_light.light_energy=2.25

var _step_clock:=0.  # runs with her strides, with the air she flies through, or with a fall
var _pace_view:=0.   # how much each of them moves the lens
var _air_view:=0.
var _reel_view:=0.
var _roll:=0.
## The lens is carried, not bolted on: it nods with her strides, drifts in flight, and is thrown about when a blow
## knocks her out of the air. It shifts and rolls but does not turn, so her aim stays where it was.
func _wobble(dt:float,b:Basis)->Vector3:
	var speed:float=body.velocity.length()
	var calm:bool=magic.host!=null or magic.cinema>0. or caught or life<=0.
	var run:bool=!calm and !flying and tumble<0. and downed<=0. and body.is_on_floor()
	_pace_view=lerpf(_pace_view,smoothstep(2.,9.,speed) if run else 0.,1.-exp(-dt*7.))
	_air_view=lerpf(_air_view,.35+.65*smoothstep(8.,60.,speed) if flying and !calm else 0.,1.-exp(-dt*3.))
	_reel_view=lerpf(_reel_view,(1. if tumble>=0. else .3) if (tumble>=0. or downed>0.) and life>0. and !caught and magic.cinema<=0. else 0.,1.-exp(-dt*(11. if tumble>=0. else 4.)))
	_step_clock+=dt*(lerpf(12.,17.,smoothstep(6.,18.,speed)) if run else 13. if tumble>=0. else lerpf(2.2,7.5,smoothstep(10.,60.,speed)))
	var t:=_step_clock
	_roll=shake*(.0055*_pace_view*sin(t*.5)+.0075*_air_view*(sin(t*.61)+.5*sin(t*1.13+2.))+.085*_reel_view*(sin(t*.71)+.35*sin(t*1.37+1.)))
	return shake*(b.y*(.03*_pace_view*absf(sin(t*.5))+.035*_air_view*sin(t*.73+1.)+.2*_reel_view*sin(t*.93))
		+b.x*(.018*_pace_view*sin(t*.5)+.04*_air_view*sin(t*.47)+.24*_reel_view*sin(t*.67+2.)))

func camera_tick(dt:float,snap=false):
	glide.view=[]
	if invisible and sue.film(camera):return
	for scene in [magic.blast,wanted.boss]:
		if !scene.filming():continue
		lens.dof_blur_far_enabled=false
		_punched=0.
		scene.film(camera)
		return
	if magic.awakening.on and magic.cinema>0.:
		lens.dof_blur_far_enabled=quality>=2 and magic.awakening.time()<1.
		lens.dof_blur_far_distance=2.2
		_punched=0.
		magic.awakening.film(camera)
		return
	snap=snap or camera_cut
	camera_cut=false
	if snap:
		Upscaling.cut()
		glide.cut=true
	var unit=magic.host.global_position if magic.host else body.position
	var pivot=unit+Vector3.UP*(1.51 if magic.host else 1.36*HERO_SCALE)
	var b=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
	var speed=body.velocity.length() if !magic.host else 0.
	var dest_fov=minf(108.,view_angle+clampf(speed*.33,0.,18.)+13.*magic.rush.heat-(7. if magic.charging else 0.))
	var dist=2.6+minf(speed,60.)*.038
	if cinematic_view:dist+=2.7
	if invisible and sue.aiming_house():
		dist=6.5
		dest_fov=maxf(79.,view_angle)
	dist*=1.-.3*clampf(room_lamp.light_energy,0.,1.) # rooms are small: stay close
	if caught:
		var monster=wanted.boss
		var u=smoothstep(0.,.32,monster.clock)
		var view_turn=lerp_angle(yaw,monster.watch(),u)
		b=Basis(Vector3.UP,view_turn)*Basis(Vector3.RIGHT,lerpf(pitch,-.16,u))
		dist=lerpf(4.,7.7,u)
		dest_fov=view_angle
		pivot=pivot.lerp(monster.core(),.68)
	if magic.host:
		dist=2.8
		dest_fov=view_angle+5.
	var shoulder=.62 if !cinematic_view else 1.16
	# looking over her instead of at her back
	var lift=0. if caught or magic.host else .42
	var next=pivot+b.z*dist+b.x*shoulder+Vector3.UP*lift
	var target=pivot+b.x*shoulder+Vector3.UP*lift
	var blend=0.
	lens.dof_blur_far_enabled=magic.cinema>0 and quality>=2
	if magic.cinema>0.:
		var phase=1.-magic.cinema/magic.cinema_length
		blend=smoothstep(0.,.25,phase)*(1.-smoothstep(.63,1.,phase))
		var pivot2=hero.to_global(Vector3.UP*(1.47-phase*.27))
		target=target.lerp(pivot2,blend)
		var az=lerp_angle(yaw,cine_yaw,blend)+(PI*.76+phase*1.33)*blend
		var offset=Vector3(shoulder,lift,0.).lerp(Vector3(.27,.24-phase*.92,0.),blend)
		var radius=lerpf(dist,1.52+phase*1.1,blend)
		next=pivot.lerp(pivot2,blend)+Basis(Vector3.UP,az)*(Basis(Vector3.RIGHT,pitch*(1.-blend))*Vector3.BACK*radius+offset)
		dest_fov=lerpf(dest_fov,46.,blend)
		lens.dof_blur_far_distance=lerpf(85.,3.2,blend)
	var hit=trace(pivot,next)
	if hit:
		next=hit.position+(pivot-hit.position).normalized()*.21
	if pivot.distance_to(next)<.39:
		next=pivot+b.z*.26
		target=pivot-b.z*2.
	if shake>0. and fx.kick>.001:
		next+=Vector3(randfn(0.,1.),randfn(0.,1.),0.)*fx.kick*shake*.34
	next+=_wobble(dt,b)
	camera.global_position=next
	if next.distance_squared_to(target)>.0001:
		if blend<.001:camera.global_basis=b
		else:camera.look_at(target)
	camera.fov=dest_fov if snap else lerpf(camera.fov-_punched,dest_fov,1.-exp(-dt*8.8))+punch
	_punched=0. if snap else punch
	if magic.warp>0.:camera.rotate_object_local(Vector3.BACK,sin(seconds*2.7)*.034*minf(1.,magic.warp))
	if cinematic_view:camera.rotate_object_local(Vector3.BACK,.038*sin(seconds*.5))
	camera.rotate_object_local(Vector3.BACK,_roll)
	if _reel_view>.001:camera.rotate_object_local(Vector3.RIGHT,_reel_view*shake*.035*sin(_step_clock*.83+1.))
	fx.sway(camera,shake)
	var along:Basis=b.transposed()
	if magic.cinema<=0. and !caught:glide.view=[pivot,along*(camera.global_position-pivot),(along*camera.global_basis).orthonormalized()]

func _dive_clearance()->float:
	# Leave room for a feet-first landing. Keep diving through breakable
	# roofs and floor slabs on boosted and steep forward approaches.
	var down:float=-body.velocity.y
	if !flying or down<1.3:return 1.
	var reserve:=.34+down*.21
	var height:float=body.position.y-city.ground_y(body.position)
	if Input.is_action_pressed("pc_descend") and !Input.is_action_pressed("pc_boost"):
		var start:Vector3=body.position+Vector3.UP*.15
		var ray:=PhysicsRayQueryParameters3D.create(start,body.position+body.velocity*(reserve/down),1|4)
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if hit:height=minf(height,body.position.y-hit.position.y)
	return clampf((height-.24)/(reserve-.24),0.,1.)

var battle_lod:=0. # Small visual concessions for overlapping powers and intensive destruction.
var street_dt:=0. # how far the rubble is behind
var crowd_dt:=0. # and the crowd
## The crowd costs the most and every picture shows it between two updates, so every other update is enough for it.
## Not while she holds or is one of them, or a scene films them: then they have to keep step.
func _crowd_rests()->bool:
	return glide.on and !magic.host and !magic.grab and !magic.slab and magic.cinema<=0. and !staged() and !caught and !wanted.boss.filming()
func _process(delta):
	if _waiting_for_dlss:_apply_upscaling()
	shutter.shutter=clampf(shutter.EXPOSURE*shutter.extra/maxf(.001,delta),.2,.95)
	if !ready_for_input:return
	_keep_sharp.call_deferred()
	if page!="play":
		pop.part=1.
		city.kit.part=1.
		city.kit.carried_part=1.
		glide.show()
	else:
		_look(minf(delta,.05))
		# A long impact can cause several simulation steps before the next
		# draw. Upload only their final poses and the final reflection view.
		var fresh:bool=frame_watch.steps>0
		if fresh or glide.on:
			var start=Time.get_ticks_usec()
			glide.show()
			pop.part=glide.street
			city.kit.part=glide.rubble
			city.kit.carried_part=glide.street
			city.kit.filming=magic.cinema>0. or staged()
			city.kit.subject=camera.global_position.distance_to(body.position+Vector3.UP)
			spare=_owed or !glide.on
			_owed=fresh
			var visibility:int=city.kit.begin_draw(camera,spare)
			pop.draw(camera,fresh)
			if fresh:city.draw_debris()
			if fresh:verge.tick(camera.global_position,body.position)
			if spare:mirror.tick(camera)
			else:mirror.rest()
			city.kit.finish_draw(visibility)
			if glide.on:
				# what is laid over the picture follows the camera that is shown
				sea.look()
				shock.tick(0.,magic.rush.heat,body.velocity)
			var elapsed=Time.get_ticks_usec()-start
			frame_watch.draw+=elapsed
			frame_watch.cpu+=elapsed
		frame_watch.present(self,Time.get_ticks_usec())

## Whoever is played stays out of the motion blur, where this picture shows her.
func _keep_sharp():
	var who:Node3D=wanted.doom.unit if wanted.doom and wanted.doom.filming() and wanted.doom.scene in ["warning","impact"] and wanted.doom.unit.visible else magic.host if magic.host else hero
	var t:=who.global_transform
	shutter.feet=t*Vector3(0.,.35,0.)
	shutter.head=t*Vector3(0.,1.45,0.)

## The right stick turns the view, a little for every picture.
func _look(dt:float):
	if life<=0. or !gamepad or wheel or wheel_stick_lock or magic.cinema>0.:return
	var a=pad.aim()
	yaw-=a.x*dt*3.15
	pitch=clampf(pitch-a.y*dt*2.22,-1.34,1.29)

func _physics_process(delta):
	if !ready_for_input:return
	glide.back()
	_update(delta)
	pad.feel()
	glide.mark()

func _update(delta):
	if get_tree().has_meta("resume"):
		var battle=get_tree().get_meta("resume")
		get_tree().remove_meta("resume")
		doom_selected=get_tree().get_meta("doom_selected",false)
		get_tree().remove_meta("doom_selected")
		patrol_only=get_tree().get_meta("patrol",false)
		new_game(battle)
	var real_dt=minf(delta,.05)
	seconds+=real_dt
	if page=="play" and life==0. and tumble<0. and downed<=0.:switch_page("game_over")
	if page!="play":
		fx.blind=false
		if page in ["title","characters","costumes","boss_select","changelog"]:
			title_stage.tick(self,real_dt)
		elif preview:
			fx.start(real_dt)
			menu_position(real_dt)
			city.tick(real_dt,START)
			city.draw_debris()
			city.kit.draw(camera)
			verge.tick(camera.global_position,body.position)
			mirror.tick(camera)
			pop.draw(camera)
			if hero.outfit.index<9:fx.hands(hero,real_dt,.22,false,0.,false,false)
			var p=hero.to_global(Vector3.UP*1.06)
			for i in 2:
				var ang=seconds*.61+PI*i
				fx.mote(p+Vector3(randfn(0,.98),randfn(0,.62),randf_range(-.85,.47)),Vector3(cos(ang)*.18,randf_range(.18,.84),.07),randf_range(.05,.17),1.38)
			fx.finish()
			pop.tick(real_dt,START,false) if previous_page=="title" else null
		sky_works.tick(0.)
		sound.tick(self,real_dt)
		return
	var tick_start=Time.get_ticks_usec()
	var dt=real_dt*(.11 if wheel else (magic.blast.pace() if magic.blast.busy() else wanted.boss.pace() if wanted.boss.busy() else ((magic.awakening.pace() if magic.awakening.on else .36) if magic.cinema>0 else 1.)))
	if invisible and sue.aiming_house():dt*=.12
	if freeze>0.:
		freeze-=real_dt
		dt*=.08
	punch=lerpf(punch,0.,1.-exp(-real_dt*11.))
	if gamepad:
		var a=stick(true)
		if wheel:
			# A neutral stick keeps the last highlighted school for the A press.
			if a.length()>.37:ui.wheel_axis=a
		elif wheel_stick_lock and a.length()<.2:wheel_stick_lock=false
	_holds(real_dt)
	if !Loading.up:note_time-=real_dt
	pain=maxf(0.,pain-dt)
	safe-=dt
	dash_time-=dt
	# Keep the existing faster recovery after a lull. Combat healing
	# uses simulation time, so the wheel cannot accelerate it.
	if life>0. and life<100.:
		var rate:=REGEN_REST if safe< -4. else REGEN_FIGHT
		if magic.awake>0.:rate+=REGEN_AWAKENING_BONUS
		life=minf(100.,life+dt*rate*(.75 if invisible else 1.))
	# Several updates behind one picture make a slow frame slower still. The crowd and the rubble then move
	# once a picture, by all the time that passed, and effects are only drawn for the update that will be seen.
	var late:bool=frame_watch.strain>1
	var once:bool=frame_watch.steps==0 or street_dt>.03
	var rests:=_crowd_rests()
	var walk:bool=(frame_watch.steps==0 or crowd_dt>.03) and (!rests or crowd_dt>.015 or pop._clock==0.)
	pop.halved=rests and !late
	glide.moved_street(walk,once)
	if walk:
		pop.remember()
		city.kit.remember_carried()
	if once:city.kit.remember()
	fx.blind=frame_watch.steps+1<frame_watch.strain
	# a frame rate limit below 60 is a choice, not a machine that needs relief
	var short:bool=late and (Engine.max_fps==0 or frame_watch.strain>ceili(60./Engine.max_fps))
	var heavy:bool=fx._busy or (magic.vortex>0. and magic.storm>0.) or city._falling.size()>0 or (city._scattered.size()>180 and (fx.items.size()>4 or magic.missiles.size()>=3))
	battle_lod=move_toward(battle_lod,1. if heavy else 0.,real_dt*(12. if heavy else 1.8))
	var busy:bool=battle_lod>.2
	pop.fight_lod=busy
	pop.strained=short
	city.kit.strained=short or busy
	# Throttle new decorative fragments. Existing ones fade in their own time.
	city.chip_limit=([160,260,370,580] if busy else [180,320,520,700])[quality]
	fx.start(dt)
	sky_works.tick(dt)
	if life==0. or !use_lift(real_dt):movement(dt)
	if wheel_button_lock and !Input.is_action_pressed("pc_ascend") and !Input.is_action_pressed("pc_descend"):wheel_button_lock=false
	room_light(real_dt)
	minimap.tick(real_dt,city,body.position.y,body.velocity.length())
	if !invisible and !wheel and !magic.host and !reeling() and !staged() and !spam_off and !Loading.up and Input.is_action_pressed("pc_cast") and !magic.charging:magic.activate(0)
	if magic.charging and !Input.is_action_pressed("pc_"+magic.hold_action) and !testing:magic.release()
	var t_magic=Time.get_ticks_usec()
	if life>0.:
		if invisible:sue.step(dt,real_dt)
		else:magic.step(dt,real_dt)
	else:magic.rush.tick(dt)
	var t_hero=Time.get_ticks_usec()
	var act=wanted.boss.hero_cast() if wanted.boss.beaming() else [magic.cast,magic.phase]
	hero.animate(dt,hero.global_basis.orthonormalized().transposed()*body.velocity,flying,body.is_on_floor(),gaze_pitch,act[0],act[1],magic.charging,magic.guardian,magic.awake>0.,_dive_clearance())
	if invisible and life>0.:sue.effects()
	elif hero.visible and (!wanted.doom or !wanted.doom.locked or magic.cast==0):
		fx.hands(hero,dt,magic.charge+(.56 if magic.cast>=0 else 0.),flying,body.velocity.length(),magic.awake>0.,magic.guardian)
	if dash_time>0.:
		for i in 5:fx.mote(dash_from.lerp(dash_to,randf()),Vector3.UP*randf_range(.25,1.3),.47,.46)
	var here=magic.blast.at if magic.blast.busy() else magic.host.position if magic.host else body.position # the street stays awake until the scene is over
	var t_crowd=Time.get_ticks_usec()
	if life>0.:wanted.sense(dt,here)
	street_dt+=dt
	crowd_dt+=dt
	pop._player=here # a shop built in this update fills its seats by it
	if walk:
		pop.tick(crowd_dt,here,combat)
		crowd_dt=0.
	elif busy and rests and !late:pop.plan_between_updates()
	if life>0.:wanted.step(real_dt if wanted.doom and wanted.doom.escaping() else dt,here)
	var t_city=Time.get_ticks_usec()
	if once:
		city.tick(street_dt,here,busy and walk and rests and !late)
		street_dt=0.
	var t_draw=Time.get_ticks_usec()
	if life==0.:pitch=lerpf(pitch,-.65,1.-exp(-dt*5.))
	if page!="game_over":camera_tick(real_dt)
	sea.tick(dt)
	shock.tick(dt,magic.rush.heat,body.velocity)
	if Engine.get_physics_frames()%2==0 and !fx.blind:magic.probe()
	else:magic.sight()
	fx.finish()
	sound.tick(self,real_dt,dt/maxf(real_dt,.001))
	if day_cycle:pass_time(real_dt)
	var sky_awake=magic.awake>0. and !magic.doom_awake
	lighting.tick(dt,1. if magic.storm>0. or sky_awake or magic.warp>0. else 0.,fx.pulse,sky_awake,camera.global_position.y)
	frame_watch.tick(tick_start,t_magic,t_hero,t_crowd,t_city,t_draw,Time.get_ticks_usec())
