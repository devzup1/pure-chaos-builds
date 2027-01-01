extends Control
const C=Vector2(960,540)
const RELEASE_NOTES=preload("res://changelog.gd").NOTES
const RELEASES_PER_PAGE:=8
var versions:=RELEASE_NOTES.keys()
var release_start:=0
var selected_release:=0
const NOTE_AREA:=Rect2(688,375,1060,548)
const NOTE_TRACK:=Rect2(1765,375,7,548)
var note_drag:=-1.

class ReleaseBody extends Control:
	var entries:Array=[]
	var face:Font
	var section_face:Font
	var scroll:=0.
	var limit:=0.
	func load_notes(notes:Array,font_face:Font,heading_face:Font):
		face=font_face
		section_face=heading_face
		entries.clear()
		var y:=0.
		for note:String in notes:
			var heading:=note.begins_with("## ")
			if y>0.:y+=26. if heading else (10. if entries.back()[2] else 16.)
			var text:=note.trim_prefix("## ")
			entries.append([y,text,heading])
			y+=section_face.get_height(31) if heading else face.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,1000,28).y
		limit=maxf(0.,y+10.-size.y)
		scroll=0.
		queue_redraw()
	func _draw():
		for entry in entries:
			var y:float=entry[0]+30.-scroll
			if y>size.y+30.:break
			if entry[2]:
				draw_string(section_face,Vector2(4,y+1.),entry[1],HORIZONTAL_ALIGNMENT_LEFT,1040,31,A)
				continue
			var at:=Vector2(16,y-10.)
			draw_colored_polygon(PackedVector2Array([at+Vector2.UP*6,at+Vector2.RIGHT*6,at+Vector2.DOWN*6,at+Vector2.LEFT*6]),A)
			draw_multiline_string(face,Vector2(50,y),entry[1],HORIZONTAL_ALIGNMENT_LEFT,1000,28,-1,W)

var note_body:=ReleaseBody.new()
var build_version:="v"+str(ProjectSettings.get_setting("application/config/version"))
const W=Color("fff4eb")
const M=Color("d8c5c8")
const A=Color("f6b094")
const RED=Color("ff4363")
const ENEMY_MARK=Color("ff634a")
var _behind_side:=1.
const DK=Color("0c0915")
const DIM=Color(.03,.017,.06,.80)
const BOSS_SYMBOLS=[preload("res://assets/boss_hulk.res"),preload("res://assets/boss_doom.res")]
const BOSS_CARDS=[Rect2(342,460,600,206),Rect2(978,460,600,206)]
const BOSS_BACK=Rect2(820,845,280,72)
const PATROL=Rect2(537,708,846,98)
const CYAN=Color("62d7ff")
const HERO_CARDS=[Rect2(335,225,602,602),Rect2(983,225,602,602)]
var pictures:={} # costume number: its portrait, or null until it has come off the disk
var next_combat:=false
var transition:=0.
var picked_hero:=0
var tug:=0. # a closed fight was asked for: its sign swings
const PORTRAIT:="res://assets/portraits/%d.webp"
const COSTUME_STEP:=Vector2(322,366)
const COSTUME_BACK:=Rect2(820,972,280,66)


const YN=["Off","On"]
const LIMITS=[0,30,60,90,120,144,165,240]
# tab, setting: where its value lives in the game, its choices or its range [from, to, step], and what it does
const SETTINGS={
	"Display":{
		"Display mode":["display_mode",["Windowed","Borderless","Fullscreen"],"Borderless fills the desktop and makes switching apps easy. Fullscreen requests exclusive display access."],
		"Resolution":["resolution",["Auto","960 Ãƒâ€” 540","1280 Ãƒâ€” 720","1280 Ãƒâ€” 800","1366 Ãƒâ€” 768","1600 Ãƒâ€” 900","1680 Ãƒâ€” 1050","1920 Ãƒâ€” 1080","1920 Ãƒâ€” 1200","2560 Ãƒâ€” 1080","2560 Ãƒâ€” 1440","2560 Ãƒâ€” 1600","3440 Ãƒâ€” 1440","3840 Ãƒâ€” 2160"],"Auto uses the desktop or window size. Lower resolutions reduce graphics load. The picture keeps its proportions and fits the screen."],
		"Vertical sync":["vsync",YN,"Stops the picture from tearing. Your controls react slightly later."],
		"Frame rate limit":["fps_limit",["Off","30","60","90","120","144","165","240"],"The most frames per second the game will draw. A limit you can hold all the time feels steadier and keeps the graphics card cooler."],
		"Show frame rate":["fps_visible",YN,"Shows the frames per second while you play."],
		"Graphics quality":["quality",["Performance","Balanced","High","Ultra"],"Shadows, light, crowd detail and how much rubble stays on the ground."],
		"Upscaling":["upscaler",preload("res://upscaling.gd").NAMES,"Draws a smaller picture and rebuilds it at full size, which is faster for the graphics card. Standard leaves the size to the graphics quality."],
		"Upscaling quality":["upscale_mode",preload("res://upscaling.gd").MODES,"How small that picture is. Native looks best, Ultra performance runs fastest. Needs AMD FSR or NVIDIA DLSS."],
		"Motion blur":["motion_blur",YN,"Blurs what moves fast. Wanda, the menus and the HUD stay sharp."],
		"Ray tracing":["ray_tracing",YN,"Traced sky light, bounced light and reflections. Costs a lot of frame rate."]},
	"World":{
		"Weather":["weather",preload("res://weather.gd").NAMES,"Random changes the sky every few minutes. The others hold it."],
		"Time of day":["lighting:hour",[0.,23.5,.5],"The hour in the city."],
		"Day and night cycle":["day_cycle",YN,"Time passes while you play. A full day lasts twenty minutes."],
		"Color saturation":["lighting:env:adjustment_saturation",[.65,1.55,.05],"How strong the colors are."],
		"Exposure":["lighting:brightness",[.55,1.5,.05],"How bright the picture is."]},
	"Gameplay":{
		"Field of view":["view_angle",[50.,90.,1.],"How much the camera takes in, from top to bottom. A higher number shows more of the city, a lower one brings Wanda closer."],
		"Look sensitivity":["sensitivity",[.2,2.5,.1],"How fast the mouse turns the camera. The stick has its own setting under Controller."],
		"Invert vertical look":["invert",YN,"Moving the mouse up looks down, as in a plane."],
		"Camera shake":["shake",[0.,1.,.1],"How hard impacts shake the camera."],
		"Cinematic casts":["cinematics",YN,"Short camera scenes for the largest spells."]},
	"Controller":{
		"Button icons":["pad:icons",["Automatic","PlayStation","Xbox"],"Which buttons the game shows. Choose PlayStation if your DualSense is shown as an Xbox controller, as it is when Steam or another program translates it."],
		"Stick look speed":["pad:look",[.2,2.5,.05],"How fast the stick turns the camera."],
		"Stick look curve":["pad:curve",["Linear","Smooth","Precise"],"Smooth and Precise turn slowly while the stick is only leaned over a little, for finer aim. The full speed stays the same."],
		"Invert stick look":["pad:invert",YN,"Pushing the stick up looks down, as in a plane."],
		"Stick dead zone":["pad:dead",[.05,.5,.01],"How far a stick must lean before it counts. Raise it if the camera drifts by itself, lower it for a quicker answer."],
		"Trigger point":["pad:pull",[.2,.9,.05],"How far a trigger must be pulled before it counts."],
		"Vibration":["pad:rumble",[0.,1.,.1],"How strongly impacts, blows and charged spells are felt in the hand."],
		"Swap sticks":["pad:swap",YN,"Moves with the right stick and looks around with the left one."]},
	"Sound":{
		"Master volume":["sound:master_volume",[0.,1.,.05],"Adjust all game audio together. Your individual volume settings stay the same."],
		"Effects volume":["sound:volume",[0.,1.,.05],"Powers, footsteps, fights, destruction and menu sounds."],
		"City ambience":["sound:ambient",[0.,1.,.05],"Traffic, people, wind, water and rooms."],
		"Music volume":["sound:music",[0.,1.,.05],"Music in the menu, in fights and during Awakening."]}}
const KNOB=Rect2(520,7,730,48) # where a row holds its buttons or its slider
const RAIL=570.
const NICKS=["Move forward","Move back","Strafe left","Strafe right","Toggle flight","Jump / ascend","Descend","Run / boost","Chaos bolts","Shield","Telekinesis","Repel / levitate","School wheel","Previous spell","Next spell","Heavy / charged blast","Blink / phase","Cinema camera","Advance time","Toggle HUD","Toggle walk","Hold free look","Cast equipped spell",
	"Quick cast / Mind","Quick cast / Matter","Quick cast / Gravity","Quick cast / Tempest","Quick cast / Reality","Quick cast / Awakening","Pause"]
const CONTROL_ROWS=16
const CORE=["cast","heavy","shield","lift","push","blink","flight","walk","wheel","special"]
const SHORT_KEYS={"BracketLeft":"[","BracketRight":"]","QuoteLeft":"`","Apostrophe":"'","Comma":",","Period":".","Slash":"/","Semicolon":";","Minus":"-","Equal":"=","Backslash":"\\","PageUp":"PgUp","PageDown":"PgDn","Backspace":"Bksp","CapsLock":"Caps","PrintScreen":"PrtSc","ScrollLock":"ScrLk","NumLock":"Num","Insert":"Ins","Delete":"Del","Kp Enter":"Num Ã¢â€ Âµ"}
var marks=preload("res://glyph_marks.gd").new()
var lesson=preload("res://lessons.gd").new()
var g
var head
var regular
var bold
var letter
var pick=-1
var row=0:
	set(value):
		row=value
		if g and g.page=="boss_select" and value<2:boss_choice=value
		if g and g.page=="changelog" and value<RELEASES_PER_PAGE and release_start+value<versions.size():
			if selected_release!=release_start+value:select_release(release_start+value)
var wheel_axis=Vector2.ZERO
var pointer=Vector2.ZERO
var boxes=[]
var boss_choice:=0
var boss_stick:=Vector2.ZERO
var capture=false
var drag=false
var tab=0
var tabs=[]
var age=0.
var _shown_at=0.
var hdr
var fade
var glow
var shade
var title_face
var chapter
var title_btn
var inset
var accents=[]
var offset=Vector2.ZERO
var ratio=1.
var labels=[]

func font(names,weight=400,spacing=0):
	var base=SystemFont.new()
	base.font_names=PackedStringArray(names)
	base.font_weight=weight
	var f=FontVariation.new()
	f.base_font=base
	f.spacing_glyph=spacing
	return f

func ramp(a:Array,b:Array,vertical=false):
	var tex=GradientTexture2D.new()
	var gr=Gradient.new()
	gr.colors=PackedColorArray(a)
	gr.offsets=PackedFloat32Array(b)
	tex.gradient=gr
	tex.width=2 if vertical else 512
	tex.height=512 if vertical else 2
	if vertical:tex.fill_to=Vector2(0,1)
	return tex

## Signs that belong to a place in the city are drawn again for every picture, or they would swim when the view turns.
class Pins extends Control:
	var ui
	func _draw():
		if !ui.g or ui.g.page!="play" or ui.g.life<=0.:return
		draw_set_transform(ui.offset,0.,Vector2.ONE*ui.ratio)
		ui.pen=self
		ui.draw_pins(Rect2(-ui.offset/ui.ratio,ui.size/ui.ratio))
		ui.pen=ui

## What has to follow every update: the map, the crosshair and what lies over the whole picture. The rest of the
## display is mostly text, costs far more to draw and is only read, so it is drawn again less often.
class Live extends Control:
	var ui
	func _draw():
		if !ui.g or ui.g.page!="play":return
		draw_set_transform(ui.offset,0.,Vector2.ONE*ui.ratio)
		ui.pen=self
		ui.draw_live(Rect2(-ui.offset/ui.ratio,ui.size/ui.ratio))
		ui.pen=ui

const READ_EVERY:=.05 # seconds between two drawings of the text and icons
var pen:CanvasItem=self
var pins:=Pins.new()
var live:=Live.new()
var _unread:=0.
var _mode:=[]

func setup():
	note_body.clip_contents=true
	note_body.mouse_filter=MOUSE_FILTER_IGNORE
	note_body.size=NOTE_AREA.size
	note_body.hide()
	add_child(note_body)
	pins.ui=self
	pins.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(pins)
	pins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	live.ui=self
	live.mouse_filter=MOUSE_FILTER_IGNORE
	live.show_behind_parent=true
	add_child(live)
	live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks.setup(self)
	lesson.setup(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	head=font(["Georgia","Cambria","Times New Roman"],400,1)
	regular=font(["Segoe UI","Arial"])
	bold=font(["Segoe UI","Arial"],650,1)
	letter=font(["Segoe UI","Arial"],620,5)
	title_face=font(["Baskerville Old Face","Garamond","Palatino Linotype","Georgia"],400,1)
	chapter=font(["Georgia","Cambria","Times New Roman"],400,6)
	title_btn=font(["Georgia","Cambria","Times New Roman"],400,1)
	shade=ramp([Color("08080e00"),Color("0b071018"),Color("0b04098d"),Color("090508e6"),Color("070408ee")],[0.,.45,.644,.775,1.])
	inset=ramp([Color("6b0c1200"),Color("ad14234a"),Color("f93a485e"),Color("ad14234a"),Color("6b0c1200")],[0.,.3,.5,.7,1.])
	hdr=ramp([Color("090813"),Color("120918ef"),Color("16091cbc"),Color("1c0c2400")],[0.,.22,.38,.7])
	fade=ramp([Color("060712db"),Color("04031200"),Color("04031200"),Color("080410ee")],[0.,.17,.74,1.],true)
	glow=ramp([Color("e0164870"),Color("ac143b49"),Color("ff194600")],[0.,.62,1.])
	for i in 24:
		accents.append(Vector2(randf_range(50.,750.),randf_range(80.,980.)))

func enter_page():
	_last_health=-1.
	_strike_at=-10.
	_lens_events.clear()
	_ink_events.clear()
	_previous_hp=-1.
	_hp_echo=0.
	_hit_at=-10.
	transition=0.
	if g.page=="characters":
		fetch([g.wanda_skin,g.sue_skin])
	elif g.page=="costumes":fetch(costume_list())
	elif !(g.page in ["boss_select","looks"]):pictures.clear()
	note_body.visible=g.page=="changelog"
	note_drag=-1.
	if g.page=="play" and !g.invisible:lesson.start()
	else:lesson.held=false
	age=0.
	capture=false
	row=0
	if g.page=="looks":browse(g.invisible)
	drag=false
	boxes.clear()
	if g.page=="options":turn(tab)
	if g.page=="changelog":show_releases(0)
	if g.page=="game_over":labels=["Restart","Main Menu"]
	if g.page=="boss_select":
		labels=["Hulk","Doctor Doom","Law enforcement only","Back"]
		if g.invisible:row=2
		boss_stick=Vector2.ZERO
		boxes.assign(BOSS_CARDS)
		boxes.append(PATROL)
		boxes.append(BOSS_BACK)
	if g.page=="characters":
		labels=["Scarlet Witch","Invisible Woman","Back"]
		row=int(g.invisible)
		boss_stick=Vector2.ZERO
		boxes.assign(HERO_CARDS)
		boxes.append(BOSS_BACK)
	if g.page=="costumes":
		labels=costume_list().map(func(i):return g.SKINS[i])
		labels.append("Back")
		row=costume_list().find(g.skin_index)
		boss_stick=Vector2.ZERO
		for i in labels.size()-1:boxes.append(costume_box(i))
		boxes.append(COSTUME_BACK)
	queue_redraw()

func costume_list()->Array:return range(9,g.SKINS.size()) if g.invisible else range(9)

## Two rows, the lower one centred under the upper.
func costume_box(i:int)->Rect2:
	var n:=costume_list().size()
	var top:=ceili(n*.5)
	var many:=top if i<top else n-top
	return Rect2(960.+(i%top-many*.5)*COSTUME_STEP.x+12.,226.+(i/top)*COSTUME_STEP.y,COSTUME_STEP.x-24.,COSTUME_STEP.y-20.)

## Where the arrows lead from here. way: left, right, up, down.
func costume_step(way:int)->int:
	var n:=costume_list().size()
	var top:=ceili(n*.5)
	if row>=n:return row if way in [1,3] else (n-1 if way==0 else top+(n-top)/2)
	if way<2:return posmod(row+(1 if way else -1),n)
	if way==2:return row if row<top else _closest(0,top)
	return _closest(top,n) if row<top else n

func _closest(from:int,to:int)->int:
	var best:=from
	for i in range(from,to):
		if absf(costume_box(i).get_center().x-costume_box(row).get_center().x)<absf(costume_box(best).get_center().x-costume_box(row).get_center().x)-1.:best=i
	return best

## Asks for portraits. They come in on another thread, so no page waits for them.
func fetch(which:Array):
	for i in pictures.keys():
		if !(i in which):pictures.erase(i)
	for i in which:
		if !pictures.has(i):
			ResourceLoader.load_threaded_request(PORTRAIT%i)
			pictures[i]=null

func portrait(i:int)->Texture2D:
	if pictures.has(i) and pictures[i]==null and ResourceLoader.load_threaded_get_status(PORTRAIT%i)==ResourceLoader.THREAD_LOAD_LOADED:pictures[i]=ResourceLoader.load_threaded_get(PORTRAIT%i)
	return pictures.get(i)

func _process(dt):
	age+=dt
	tug=maxf(0.,tug-dt)
	if transition>0.:
		transition+=dt
		if transition>=.53:
			transition=0.
			if g.page=="characters":
				g.choose_hero(picked_hero==1)
				g.switch_page("costumes")
			elif next_combat:g.switch_page("boss_select")
			else:g.Loading.travel(g,g.new_game.bind(false))
	if g.page=="looks" and g.gamepad:g.menu_angle+=g.stick(true).x*dt*3.
	if g.wheel:update_pick()
	lesson.tick(dt)
	# In play the numbers change with the simulation step, not with every picture. What marks a place in the city does.
	_unread+=dt
	if g.page!="play" or (g.spare if g.glide.on else g.seconds!=_shown_at):
		live.queue_redraw()
		var mode:=[g.page,g.show_hud,_lively()]
		if mode[2] or mode!=_mode or _unread>=READ_EVERY-.004:
			_unread=0.
			_mode=mode
			queue_redraw()
	_shown_at=g.seconds
	pins.queue_redraw()

func update_pick():
	var former=pick
	pick=posmod(roundi((wheel_axis.angle()+PI*.5)/TAU*6.),6) if wheel_axis.length()>.22 else -1
	if pick>=0 and former!=pick:g.sound.ui("sue_tick" if g.invisible else "ui_tick",.56,.9+pick*.044)

func lesson_input(e)->bool:
	return lesson.input(e)

func keycap(action):
	var key=g.label(action)
	return SHORT_KEYS.get(key,key)

func binding(action):
	return g.pad.binding(action) if g.gamepad else keycap(action)

## A line of text with buttons of the controller in it. Whole numbers are buttons.
func hints(p:Vector2,px:int,col:Color,parts:Array,align:=0,f=null):
	if f==null:f=regular
	var h:=px*1.42
	var spans:=[]
	var total:=0.
	for part in parts:
		var w:float=g.pad.wide(self,part,h) if part is int else f.get_string_size(part,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		spans.append(w)
		total+=w
	p.x-=total*align*.5
	for i in parts.size():
		if parts[i] is int:g.pad.draw(self,parts[i],p+Vector2(spans[i]*.5,-px*.35),h)
		else:txt(parts[i],p,px,col,f)
		p.x+=spans[i]

func fit_line(s,p,length,px,col,f=null,align=0):
	if f==null:f=regular
	var w=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	if w>length:px=maxi(12,floori(px*length/w))
	txt(s,p,px,col,f,align)

func txt(s,p,px=26,col=W,f=null,align=0):
	if f==null:f=regular
	var x=p.x
	if align:x-=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align*.5
	# over the city, a shadow keeps text legible on bright sky and ceilings
	if g.page=="play":pen.draw_string(f,Vector2(roundf(x)+1.,roundf(p.y)+2.),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(DK,.62*col.a))
	pen.draw_string(f,Vector2(roundf(x),roundf(p.y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)

func center(s,p,px=26,col=W,f=null):
	txt(s,p,px,col,f,1)

func rule(a,b,col=Color("ddb49c74"),w=1.0):draw_line(a,b,col,w,true)
func arc(c,r,col,w=1.,start=0.,end=TAU):pen.draw_arc(c,r,start,end,80,col,w,true)
func kite(c,r,col,solid=false):
	var pts=PackedVector2Array([c+Vector2.UP*r,c+Vector2.RIGHT*r,c+Vector2.DOWN*r,c+Vector2.LEFT*r,c+Vector2.UP*r])
	if solid:pen.draw_colored_polygon(pts.slice(0,4),col)
	else:pen.draw_polyline(pts,col,1.7,true)

func star(c,r,col):
	var p=PackedVector2Array()
	for i in 8:p.append(c+Vector2.UP.rotated(i*PI/4.)*r*(1. if i%2==0 else .26))
	draw_colored_polygon(p,col)

func clock_text():
	var mins=roundi(g.lighting.hour*60.)%1440
	return "%02d:%02d"%[mins/60,mins%60]

func _draw():
	if !g:return
	ratio=minf(size.x/1920.,size.y/1080.)
	offset=(size-Vector2(1920,1080)*ratio)*.5
	draw_set_transform(offset,0.,Vector2.ONE*ratio)
	var full=Rect2(-offset/ratio,size/ratio)
	if g.page=="play":
		hud(full)
		return
	if g.page=="characters":
		characters(full)
		return
	if g.page=="costumes":
		costumes(full)
		return
	if g.page=="boss_select":
		boss_screen(full)
		return
	boxes.clear()
	if g.page=="title":
		title_screen(full)
		return
	if g.page=="game_over":
		draw_rect(full,Color(.025,.009,.035,.72))
		center("Game Over",Vector2(960,422),116,W,title_face)
		rule(Vector2(720,465),Vector2(1200,465),Color(A,.65))
		kite(Vector2(960,465),9,RED,true)
		for i in labels.size():button(i,labels[i],Rect2(720,528+i*92,480,78),"",34)
		return
	draw_texture_rect(fade,full,false,Color(1,1,1,.63))
	draw_texture_rect(hdr,full,false)
	if g.page in ["guide","keys","options","changelog"]:draw_rect(full,Color(.022,.012,.045,.79))
	if g.page=="pause":
		draw_rect(full,Color(.015,.008,.036,.39))
		for i in accents.size():
			var a=accents[i]
			var k=.5+.48*sin(g.seconds*.7+i)
			draw_circle(a+Vector2(0,-22.*k),1.+k,Color(RED,.65*k))
		var y=92
		star(Vector2(136,y-8),15,RED)
		txt("INVISIBLE WOMAN" if g.invisible else "S C A R L E T    W I T C H",Vector2(172,y),21,A,bold)
		txt("Paused",Vector2(114,y+135),119,W,head)
		rule(Vector2(125,y+181),Vector2(620,y+181))
		kite(Vector2(635,y+181),6,A)
		labels=["Resume","Skins","Settings","Controls","Power guide","Force field controls" if g.invisible else ("Skip tutorial" if lesson.active else "Replay tutorial"),"Restart city","Main menu","Quit to desktop"]
		for i in labels.size():button(i,labels[i],Rect2(119,304+i*70,551,65))
		if g.gamepad:hints(Vector2(130,1000),20,M,[JOY_BUTTON_B,"    Resume"],0,bold)
		else:txt("ESC    /    Resume",Vector2(130,1000),20,M,bold)
	elif g.page=="looks":
		header("Skins","WARDROBE")
		for i in 2:
			var r:Rect2=SKIN_TABS[i]
			var on:bool=(i==1)==wardrobe
			var edge:=CYAN if i else RED
			if on or r.has_point(pointer):draw_rect(r,Color(edge,.2 if on else .08))
			if on:draw_rect(Rect2(r.position.x,r.end.y-4,r.size.x,4),edge)
			txt(["Scarlet Witch","Invisible Woman"][i],r.get_center()+Vector2(0,9),26,W if on else M,bold if on else regular,1)
			var at:=Vector2(142. if i==0 else 748.,251.)
			if g.gamepad:g.pad.draw(self,[JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER][i],at,32.)
			else:txt(["Q","E"][i],at+Vector2(0,7),20,A,bold,1)
		for i in labels.size():
			button(i,labels[i],Rect2(116,292+i*66,638,60),"Equipped" if i+(9 if wardrobe else 0)==worn() else "")
		center("Drag to rotate    /    Scroll to zoom" if !g.gamepad else ("Left" if g.pad.swap else "Right")+" stick to rotate",Vector2(1452,1000),22,W,bold)
		txt("MODEL   "+g.IDS[worn()]+("    /    NPC" if worn()==8 else ""),Vector2(128,993),17,A,letter)
	elif g.page=="options":
		draw_settings()
	elif g.page=="keys":
		header("Controls","KEYBOARD   /   MOUSE   /   CONTROLLER")
		labels=NICKS.duplicate()
		if g.invisible:
			for index in [8,9,10,11,15,16]:
				labels[index]={8:"Force bolts",9:"Boxing combo",10:"Force grab",11:"Force push",15:"Force spikes",16:"Invisibility"}[index]
		labels.append_array(["Reset defaults","Back"])
		for i in labels.size():
			var key=keycap(g.keys.keys()[i]) if i<NICKS.size() else ""
			if capture and i==row:key="Press a key or button"
			var r:=Rect2(125+(i/CONTROL_ROWS)*856,223+(i%CONTROL_ROWS)*43,770,40)
			button(i,labels[i],r,key,23)
			if i<NICKS.size() and !(capture and i==row):
				var act:String=g.keys.keys()[i]
				var at:=Vector2(r.position.x+505,r.get_center().y)
				if g.pad.map.get(act,-1)>=0:g.pad.draw(self,g.pad.map[act],at,32.,W if i==row else Color(W,.82))
				else:txt(("Right stick" if g.pad.swap else "Left stick") if i<4 else "Ã¢â‚¬â€œ",at+Vector2(0,8),20,M,regular,1)
		txt("Select a row, then press a key, mouse button or controller button    /    Esc cancels",Vector2(130,951),22,M)
		hints(Vector2(130,1004),20,A,["In the wheel:   ",JOY_BUTTON_A,"  equips     ",JOY_BUTTON_B,"  cancels     ",g.pad.map.previous," ",g.pad.map.next,"  browse          ",JOY_BUTTON_START,"  always pauses, and cancels here          Holding ",g.pad.map.freelook,"  looks around freely"])
	elif g.page=="guide":
		draw_guide()
	elif g.page=="changelog":
		draw_changelog()
	if age<.25:draw_rect(full,Color(.015,.002,.032,.37*(1.-age/.25)))

func percent(x):return str(roundi(x*100))+"%"

func header(s,t):
	txt(t,Vector2(130,95),17,A,letter)
	txt(s,Vector2(124,179),69,W,head)
	rule(Vector2(126,209),Vector2(720,209))
	kite(Vector2(730,209),5,A,true)

## The skins page has a tab for each hero. Looking at the other one does not change who is played.
var wardrobe:=false # the Invisible Woman's tab is open
const SKIN_TABS:=[Rect2(170,226,250,50),Rect2(430,226,290,50)]
func browse(blue:bool):
	wardrobe=blue
	row=worn()%9
	labels=(g.SKINS.slice(9) if blue else g.SKINS.slice(0,9))+["Back"]
	g.dress(worn())

func worn()->int:return g.sue_skin if wardrobe else g.wanda_skin

## Opens a tab of the settings page, or the tab and row of one setting.
func turn(to:int):
	tab=posmod(to,SETTINGS.size())
	labels=SETTINGS.values()[tab].keys()+["Back"]
	row=0
	drag=false

func seek(s:String):
	for i in SETTINGS.size():
		if SETTINGS.values()[i].has(s):
			turn(i)
			row=labels.find(s)

func spec(s:String)->Array:return SETTINGS.values()[tab][s]

func chosen(s:String)->int:
	match s:
		"Upscaling":return g.Upscaling.usable(g.upscaler)
		"Upscaling quality":return g.upscale_mode if g.Upscaling.usable(g.upscaler) else -1
		"Ray tracing":return int(g.ray_tracing and g.rays.working())
		"Frame rate limit":return LIMITS.find(g.fps_limit)
	return int(g.get_indexed(spec(s)[0]))

## A choice that this computer or another setting rules out.
func barred(s:String,k:int)->bool:
	match s:
		"Resolution":return !g.resolution_fits(k)
		"Upscaling":return k==2 and !g.Upscaling.has_dlss()
		"Upscaling quality":return g.Upscaling.usable(g.upscaler)==0
		"Ray tracing":return k==1 and !g.rays.working()
	return false

func choose(s:String,k:int):
	var o:=spec(s)
	g.set_indexed(o[0],LIMITS[k] if s=="Frame rate limit" else (k==1 if o[1]==YN else k))
	if tab==0:g.apply_settings()
	if s=="Button icons":g.pad.refresh()

func slide(s:String,to:float):
	var o:=spec(s)
	to=snappedf(to,o[1][2])
	if s=="Time of day":g.set_hour(fposmod(to,24.))
	else:g.set_indexed(o[0],clampf(to,o[1][0],o[1][1]))
	if s=="Trigger point":g.bind()
	if s=="Vibration":Input.start_joy_vibration(g.pad.id,to*.5,to,.15)

## One step with the arrow keys or the gamepad
func nudge(s:String,dir:int):
	var o:=spec(s)
	if o[1][0] is String:
		var n:int=o[1].size()
		for i in range(1,n):
			var k:=posmod(maxi(0,chosen(s))+dir*i,n)
			if !barred(s,k):
				choose(s,k)
				break
	else:slide(s,g.get_indexed(o[0])+o[1][2]*dir)
	g.save()

## The buttons of a row, each as wide as its text needs
func cells(r:Rect2,names:Array)->Array:
	var out:=[]
	var x:=KNOB.position.x
	for s in names:
		var w:=maxf(120. if names.size()<4 else 86.,bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x+26.)
		out.append(Rect2(x,r.get_center().y-22.,w,44.))
		x+=w
	return out

## The mouse on the buttons or the slider of the current row
func touch(press:bool):
	var s:String=labels[row]
	var o:=spec(s)
	if s=="Resolution":
		if press:
			for dir in [-1,1]:
				if _res_arrow(boxes[row],dir).has_point(pointer):
					nudge(s,dir)
					sound()
					break
		return
	if o[1][0] is String:
		var spots:=cells(boxes[row],o[1])
		for k in spots.size():
			if press and spots[k].has_point(pointer) and k!=chosen(s) and !barred(s,k):
				choose(s,k)
				g.save()
				sound()
		return
	var u:float=(pointer.x-KNOB.position.x-14.)/RAIL
	if press:drag=u>-.04 and u<1.04
	if !drag:return
	var was:float=g.get_indexed(o[0])
	slide(s,lerpf(o[1][0],o[1][1],clampf(u,0.,1.)))
	if !is_equal_approx(was,g.get_indexed(o[0])):sound()

func _res_arrow(r:Rect2,dir:int)->Rect2:
	return Rect2(KNOB.position.x+(300. if dir>0 else 0.),r.get_center().y-22.,64.,44.)

func draw_settings():
	header("Settings","PREFERENCES")
	tabs.clear()
	for i in SETTINGS.size():
		var r:=Rect2(176+i*190,232,180,56)
		tabs.append(r)
		var on:bool=i==tab
		if on or r.has_point(pointer):draw_rect(r,Color(RED,.2 if on else .08))
		if on:draw_rect(Rect2(r.position.x,r.end.y-4,r.size.x,4),RED)
		txt(SETTINGS.keys()[i],r.get_center()+Vector2(0,9),26,W if on else M,bold if on else regular,1)
	for i in 2:
		var at:=Vector2(142. if i==0 else 200.+SETTINGS.size()*190.,262.)
		if g.gamepad:g.pad.draw(self,[JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER][i],at,32.)
		else:txt(["Q","E"][i],at+Vector2(0,7),20,A,bold,1)
	var pitch:=57 if labels.size()>10 else 63 if labels.size()>9 else 70
	for i in labels.size()-1:_draw_setting(i,labels[i],Rect2(125,312+i*pitch,1150,pitch-6))
	button(labels.size()-1,"Back",Rect2(125,890,360,56),"",26)
	_explain()
	if g.gamepad:hints(Vector2(130,1010),21,M,["D-pad   Move and change        ",JOY_BUTTON_LEFT_SHOULDER," ",JOY_BUTTON_RIGHT_SHOULDER,"   Next tab        ",JOY_BUTTON_B,"   Back"])
	else:txt("Click a choice or drag a slider      Arrow keys   Move and change      Q / E   Next tab      Esc   Back",Vector2(130,1010),21,M)

func _draw_setting(i:int,s:String,r:Rect2):
	boxes.append(r)
	var on:bool=i==row
	var o:=spec(s)
	if on:
		draw_texture_rect(glow,r,false)
		rule(r.position,r.position+Vector2(0,r.size.y),RED,3.)
	else:rule(Vector2(r.position.x,r.end.y+4),Vector2(r.end.x,r.end.y+4),Color(A,.13))
	txt(s,Vector2(r.position.x+28,r.get_center().y+9),26,W if on else M,bold if on else regular)
	if s=="Resolution":
		for dir in [-1,1]:
			var c:=_res_arrow(r,dir)
			draw_rect(c,RED if c.has_point(pointer) else Color(.09,.055,.12,.93))
			draw_rect(c,Color(A,.32),false,1.)
			txt("<" if dir<0 else ">",c.get_center()+Vector2(0,8),23,W,bold,1)
		var middle:=Rect2(KNOB.position.x+67.,r.get_center().y-22.,230.,44.)
		draw_rect(middle,Color("b3163a"))
		txt(o[1][chosen(s)],middle.get_center()+Vector2(0,8),22,W,bold,1)
		return
	if o[1][0] is String:
		var spots:=cells(r,o[1])
		var now:=chosen(s)
		for k in spots.size():
			var c:Rect2=spots[k]
			var off:=barred(s,k)
			draw_rect(c,Color("b3163a") if k==now else Color(.09,.055,.12,.93))
			if !off and k!=now and c.has_point(pointer):draw_rect(c,Color(RED,.27))
			draw_rect(c,Color(A,.32),false,1.)
			txt(o[1][k],c.get_center()+Vector2(0,8),22,Color(M,.32) if off else (W if k==now else M),bold if k==now else regular,1)
		return
	var v:float=g.get_indexed(o[0])
	var from:=Vector2(KNOB.position.x+14.,r.get_center().y)
	var at:=from+Vector2(RAIL*clampf(inverse_lerp(o[1][0],o[1][1],v),0.,1.),0)
	draw_rect(Rect2(from-Vector2(0,4),Vector2(RAIL,8)),Color(.2,.14,.23,.95))
	draw_rect(Rect2(from-Vector2(0,4),Vector2(at.x-from.x,8)),Color("b3163a"))
	draw_circle(at,14. if on else 12.,W if on else M)
	draw_circle(at,6.,Color("b3163a"))
	txt(clock_text() if s=="Time of day" else "%dÃ‚Â°"%roundi(v) if s=="Field of view" else percent(v),Vector2(KNOB.end.x-14.,r.get_center().y+9),26,W,bold,2)

## What the current setting does, and on the display tab what is being drawn
func _explain():
	var x:=1345.
	var lines:=[]
	var s:String=labels[row]
	if row<labels.size()-1:
		txt(s,Vector2(x,346),40,W,head)
		draw_multiline_string(regular,Vector2(x,396),spec(s)[2],HORIZONTAL_ALIGNMENT_LEFT,500,24,-1,M)
	if SETTINGS.keys()[tab]=="Controller":_try_pad(Vector2(x,640))
	if tab:return
	var up=g.Upscaling
	var kind:int=up.usable(g.upscaler)
	var traced:bool=g.rays.working()
	var whole:Vector2i=g.OUTPUT_SIZES[g.resolution] if g.resolution else DisplayServer.window_get_size()
	var scale_:float=g.get_viewport().scaling_3d_scale
	var temporal:bool=g.get_viewport().scaling_3d_mode==Viewport.SCALING_3D_MODE_FSR2
	var drawn:=Vector2i(Vector2(whole)*scale_)
	lines.append("Output   %d Ãƒâ€” %d"%[whole.x,whole.y])
	var rate:=roundi(DisplayServer.screen_get_refresh_rate())
	if rate>0:lines.append("Your screen shows up to %d frames per second"%rate)
	lines.append(["No sun shadows","Two shadow cascades","Four shadow cascades","Four shadow cascades"][g.quality]+", "+(["FXAA","FXAA","2Ãƒâ€” MSAA","4Ãƒâ€” MSAA"][g.quality] if !temporal else "edges smoothed over time"))
	if !traced:lines.append("Ray tracing needs a card and driver with Vulkan ray queries")
	if !up.has_dlss():lines.append("DLSS needs a GeForce RTX card and a current driver")
	if kind==2:lines.append("NVIDIA DLSS. Ã‚Â© NVIDIA Corporation. All rights reserved.")
	txt("RENDERING",Vector2(x+3,616),17,A,letter)
	txt("%d Ãƒâ€” %d"%[drawn.x,drawn.y],Vector2(x,670),36,W,head)
	for i in lines.size():fit_line(lines[i],Vector2(x,714+i*36),520,21,M)

## What the sticks and triggers do right now, to try the settings without leaving the page
func _try_pad(at:Vector2):
	var found:=Input.get_connected_joypads()
	txt("TRY IT",at+Vector2(3,0),17,A,letter)
	fit_line(Input.get_joy_name(g.pad.id) if g.pad.id in found else "No controller connected",at+Vector2(0,42),520,24,W if found else M)
	for i in 2:
		var c:=at+Vector2(75+i*190,140)
		var axes:=[JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] if i==0 else [JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]
		var v:=Vector2(Input.get_joy_axis(g.pad.id,axes[0]),Input.get_joy_axis(g.pad.id,axes[1])).limit_length()
		draw_circle(c,66.,Color(DK,.6),true,-1.,true)
		arc(c,66.,Color(A,.4),1.4)
		draw_circle(c,66.*g.pad.dead,Color(RED,.22),true,-1.,true)
		draw_circle(c+v*66.,8.,W if v.length()>=g.pad.dead else M,true,-1.,true)
		var t:=Input.get_joy_axis(g.pad.id,JOY_AXIS_TRIGGER_LEFT if i==0 else JOY_AXIS_TRIGGER_RIGHT)
		var bar:=Rect2(c+Vector2(-66,86),Vector2(132,10))
		draw_rect(bar,Color(DK,.6))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(t,0.,1.),10)),RED if t>g.pad.pull else M)
		rule(bar.position+Vector2(bar.size.x*g.pad.pull,-4),bar.position+Vector2(bar.size.x*g.pad.pull,14),A,2.)

func characters(full:Rect2):
	draw_rect(full,Color("050916de"))
	center("Choose your character",Vector2(960,148),80,W,title_face)
	center("COMBAT" if next_combat else "SANDBOX",Vector2(960,194),20,A,letter)
	for i in 2:
		var edge=CYAN if i else Color("ff655f")
		var card:Rect2=HERO_CARDS[i]
		var on:bool=row==i
		var reveal:=smoothstep(0.,.37,age)
		card.position.x+=(1.-reveal)*(-125. if !i else 125.)
		var selected:=smoothstep(0.,.44,transition)
		card.position.x+=selected*((960.-card.get_center().x) if picked_hero==i else (990. if i else -990.))
		picture(g.sue_skin if i else g.wanda_skin,card,on)
		draw_rect(card,edge if on else Color(edge,.38),false,3. if on else 1.)
		var at:=card.get_center()+Vector2(0,166)
		center(labels[i],at+Vector2(0,72),46,W if on else M,title_btn)
		center(g.SKINS[g.sue_skin if i else g.wanda_skin],at+Vector2(0,110),23,edge,bold)
		if on:
			for sign_ in [-1,1]:kite(at+Vector2(268*sign_,58),6.,edge,true)
	center("Back",BOSS_BACK.get_center()+Vector2(0,12),32,W if row==2 else M,title_btn)
	_sweep(full)

## The page closes over in the hero's colour.
func _sweep(full:Rect2):
	if transition<=0.:return
	var col:=CYAN if picked_hero else RED
	var t:=smoothstep(.13,.53,transition)
	draw_circle(C,1170.*t,Color(col,t*.67))
	arc(C,1170.*t,col,5.)
	draw_rect(full,Color(.02,.03,.075,smoothstep(.31,.53,transition)))

## A portrait that fills its card, with a shade at the foot for the words.
func picture(i:int,card:Rect2,on:bool,grow:=1.,seen:=1.):
	draw_rect(card,Color(.04,.06,.12,seen))
	var image:=portrait(i)
	if image:
		var size_:=image.get_size()
		var part:=Vector2(size_.y*card.size.x/card.size.y,size_.y)/grow
		if part.x>size_.x:part*=size_.x/part.x
		draw_texture_rect_region(image,card,Rect2(Vector2((size_.x-part.x)*.5,(size_.y-part.y)*.25),part),Color(Color.WHITE if on else Color(.64,.68,.78),seen))
	var high:=minf(card.size.y*.42,210.)
	var clear_:=Color(.015,.02,.045,0.)
	var dark:=Color(.015,.02,.045,.94*seen)
	var low:=card.end.y
	draw_polygon(PackedVector2Array([Vector2(card.position.x,low-high),Vector2(card.end.x,low-high),card.end,Vector2(card.position.x,low)]),PackedColorArray([clear_,clear_,dark,dark]))

## Every costume of the hero who was picked.
func costumes(full:Rect2):
	draw_rect(full,Color("050916e8"))
	var edge:=CYAN if g.invisible else Color("ff655f")
	center("Choose a costume",Vector2(960,128),70,W,title_face)
	center("INVISIBLE WOMAN" if g.invisible else "SCARLET WITCH",Vector2(960,176),20,edge,letter)
	var list:=costume_list()
	for i in list.size():
		var on:bool=row==i
		var come:=smoothstep(i*.025,.26+i*.025,age)
		var card:=costume_box(i)
		card.position.y+=(1.-come)*46.
		if on:card=card.grow(7.)
		picture(list[i],card,on,1.06 if on else 1.,come)
		draw_rect(card,Color(edge,(1. if on else .32)*come),false,3. if on else 1.)
		fit_line(labels[i],Vector2(card.get_center().x,card.end.y-22.),card.size.x-28.,25,Color(W if on else M,come),bold if on else regular,1)
		if list[i]==g.skin_index:
			var chip:=Rect2(card.position+Vector2(12,12),Vector2(112,30))
			draw_rect(chip,Color(.015,.03,.07,.86*come))
			draw_rect(chip,Color(edge,.8*come),false,1.)
			center("EQUIPPED",chip.get_center()+Vector2(1,6),15,Color(W,come),bold)
	var last:bool=row==list.size()
	if last:draw_texture_rect(inset,COSTUME_BACK,false)
	center("Back",COSTUME_BACK.get_center()+Vector2(0,11),32,W if last else M,title_btn)
	if age<.3:draw_rect(full,Color(.02,.03,.075,1.-smoothstep(0.,.3,age)))
	_sweep(full)

func boss_screen(full:Rect2):
	var gold:=Color("e5b081")
	draw_rect(full,Color(.025,.009,.025,.7))
	draw_texture_rect(fade,full,false,Color(1.,1.,1.,.6))
	center("Choose your encounter",Vector2(960,324),90,W,title_face)
	for side in [-1.,1.]:
		rule(Vector2(960.+side*18.,355),Vector2(960.+side*246.,355),Color(gold,.64))
	kite(Vector2(960,355),8.,gold)
	kite(Vector2(960,355),4.,RED,true)
	center("These fights are still being built for the Invisible Woman." if g.invisible and row<2 else "Rune VI brings extra reinforcements." if g.invisible or row==2 else "Earn all six Scarlet Runes to start the boss fight.",Vector2(960,408),27,M,regular)
	for i in BOSS_CARDS.size():
		var card:Rect2=BOSS_CARDS[i]
		var selected:bool=row==i
		var shut:bool=g.invisible
		var edge:=gold if selected else Color(gold,.38)
		if shut:edge=Color("7fb4d6") if selected else Color("5f7f9a70")
		draw_rect(card,Color("0b1019ed") if shut else Color("110a13ed"))
		if selected and !shut:draw_texture_rect(glow,card,false)
		draw_rect(card,edge,false,2. if selected else 1.)
		var badge:=card.position+Vector2(110,103)
		_draw_boss_symbol(i,badge,Color(.36,.42,.52) if shut else Color.WHITE)
		var anchor:=card.position+Vector2(396,58 if shut else 103)
		center(labels[i],anchor+Vector2(0,15),42 if shut else 48,Color("a9b9cb") if shut else W if selected else M,title_btn)
		if selected and !shut:
			var mark:=anchor+Vector2(0,48)
			rule(mark-Vector2(96,0),mark-Vector2(12,0),edge)
			rule(mark+Vector2(12,0),mark+Vector2(96,0),edge)
			kite(mark,5.,gold,true)
		if shut:_closed_sign(card.position+Vector2(396,98),selected,i)
	var edge:=CYAN if g.invisible else gold
	draw_rect(PATROL,Color("0d1323ee"))
	draw_rect(PATROL,edge if row==2 else Color(edge,.46),false,3. if row==2 else 1.)
	center(labels[2],PATROL.get_center()+Vector2(0,12),37,W if row==2 else M,title_btn)
	if row==3:draw_texture_rect(inset,BOSS_BACK,false)
	center(labels[3],BOSS_BACK.get_center()+Vector2(0,12),32,W if row==3 else M,title_btn)
	if age<.44:draw_rect(full,Color(.02,.03,.075,1.-smoothstep(0.,.44,age)))

## An enamel plate on two short chains, under the name of a fight that is not ready.
func _closed_sign(peg:Vector2,selected:bool,i:int):
	const WIDE:=318.
	const HIGH:=66.
	const DROP:=17.
	var hit:=tug if row==i else 0.
	var turn_:=.011*sin(age*1.3+i*1.9)+.075*hit/.7*sin((.7-hit)*24.)
	var bright:=1. if selected else .72
	var ice:=Color("8fdcff")*Color(bright,bright,bright)
	var steel:=Color("6d8296")*Color(bright,bright,bright)
	draw_set_transform(offset+peg*ratio,turn_,Vector2.ONE*ratio)
	for side in [-1.,1.]:
		for k in 3:draw_arc(Vector2(side*116.,3.+k*6.),3.6,0.,TAU,14,steel,1.7,true)
	var plate:=Rect2(-WIDE*.5,DROP,WIDE,HIGH)
	draw_rect(Rect2(plate.position+Vector2(3,5),plate.size),Color(0.,0.,0.,.4))
	draw_rect(plate,Color("0e2036"))
	# the slanted bars that mark a building site, in her blue
	for edge_ in 2:
		var y:=DROP+(HIGH-9. if edge_ else 0.)
		draw_rect(Rect2(-WIDE*.5,y,WIDE,9.),Color("081322"))
		for k in 16:
			var x:=-WIDE*.5+k*20.
			draw_colored_polygon(PackedVector2Array([Vector2(x+6.,y),Vector2(minf(x+16.,WIDE*.5),y),Vector2(minf(x+10.,WIDE*.5),y+9.),Vector2(x,y+9.)]),Color(ice,.62))
	draw_rect(plate,ice,false,1.6)
	# a padlock
	var lock:=Vector2(-119.,DROP+HIGH*.5+4.)
	draw_arc(lock+Vector2(0,-5),6.,PI,TAU,14,ice,2.4,true)
	draw_rect(Rect2(lock+Vector2(-9,-5),Vector2(18,14)),ice)
	draw_circle(lock+Vector2(0,1.5),2.2,Color("0e2036"))
	fit_line("WORK IN PROGRESS",Vector2(18.,DROP+HIGH*.5+7.),216.,19,Color("eef9ff")*Color(bright,bright,bright),letter,1)
	draw_set_transform(offset,0.,Vector2.ONE*ratio)

func _draw_boss_symbol(i:int,at:Vector2,tone:=Color.WHITE):
	var texture:Texture2D=BOSS_SYMBOLS[i]
	if i==0:
		# Include the transparent padding around the 1022 px fist emblem.
		draw_texture_rect_region(texture,Rect2(at-Vector2(77,77),Vector2(154,154)),Rect2(88,99,1064,1064),tone)
		return
	# Clip the original Doom art to the circular rim.
	var origin:=Vector2(247.5,249.5)
	var radius:=243.
	var points:=PackedVector2Array()
	var uv:=PackedVector2Array()
	for j in 80:
		var dir:=Vector2.from_angle(TAU*j/80.)
		points.append(at+dir*74.)
		uv.append((origin+dir*radius)/texture.get_size())
	draw_polygon(points,PackedColorArray([tone]),uv,texture)

func title_screen(full):
	var x:=1512.
	var ivory:=Color("fff1d5")
	var gold:=Color("e5b081")
	var energy:=.5+.5*sin(g.seconds*2.2)
	draw_texture_rect(shade,Rect2(0.,full.position.y,1920.,full.size.y),false)
	if full.end.x>1920.:draw_rect(Rect2(1920.,full.position.y,full.end.x-1920.,full.size.y),Color("070408ee"))
	draw_texture_rect(fade,full,false,Color(1,1,1,.37))
	txt(build_version,Vector2(full.end.x-44.,full.position.y+48.),20,Color("e5c3a3"),bold,2)
	# A hand-drawn, mirrored diadem in the same gold as the menu filigree.
	var crest:=Vector2(x,124.)
	for side in [-1.,1.]:
		var pts:=PackedVector2Array()
		for pt in [Vector2(0,16),Vector2(15,-2),Vector2(29,-9),Vector2(43,-35),Vector2(40,-10),Vector2(29,4),Vector2(19,6),Vector2(0,29)]:
			pts.append(crest+pt*Vector2(side,1.))
		draw_colored_polygon(pts,Color("ac1b2e"))
		draw_polyline(pts,gold,1.3,true)
		rule(crest+Vector2(8*side,4),crest+Vector2(21*side,-23),gold,1.45)
		rule(crest+Vector2(55*side,0),crest+Vector2(126*side,0),Color(gold,.42))
		kite(crest+Vector2(53*side,0),3.,gold,true)
	star(crest-Vector2(0,8),13.+2.*energy,ivory)
	# The title stage always dresses Wanda, even after a session as Sue.
	center("SCARLET WITCH",Vector2(x+3,211),26,gold,chapter)
	center("Pure Chaos",Vector2(x,325),111,ivory,title_face)
	for s in [-1.,1.]:
		rule(Vector2(x+s*19,372),Vector2(x+s*242,372),Color(gold,.57))
		kite(Vector2(x+s*14,372),3.,gold,true)
	kite(Vector2(x,372),8.,gold)
	kite(Vector2(x,372),5.,Color("fd5051"),true)
	labels=["Sandbox","Combat","Skins","Settings","Controls","Power guide","Changelog","Quit to desktop"]
	for i in labels.size():
		var cy:float=434.+i*57.
		var r:=Rect2(x-275.,cy-27.,550.,54.)
		boxes.append(r)
		var selected=i==row
		var col:=Color("d9ccbd")
		if selected:
			draw_texture_rect(inset,r,false,Color(1.,1.,1.,.86+.14*energy))
			for s in [-1.,1.]:
				var a:=Vector2(x+s*(160.+energy*4.),cy)
				rule(a+Vector2(s*10.,0.),a+Vector2(s*77.,0.),Color(gold,.63))
				kite(a,6.,gold)
				kite(a,3.,ivory,true)
			col=ivory
		center(labels[i],Vector2(x,cy+10.),32 if selected else 29,col,title_btn)
	kite(Vector2(x,909),4.,gold,true)
	center("EQUIPPED",Vector2(x+2,956),15,Color("ce987d"),letter)
	center(g.SKINS[g.wanda_skin],Vector2(x,992),23,Color("ecdbcb"),title_btn)
	if age<.47:draw_rect(full,Color(.012,.004,.008,1.-smoothstep(.0,.47,age)))

func button(i,s,r,value="",px=28):
	boxes.append(r)
	var on=i==row
	var h=r.get_center().y
	if on:
		draw_texture_rect(glow,r,false)
		rule(r.position,r.position+Vector2(0,r.size.y),RED,3.)
		kite(Vector2(r.position.x+29,h),9,A)
		kite(Vector2(r.position.x+29,h),4,W,true)
	else:kite(Vector2(r.position.x+29,h),4,Color(A,.69))
	txt(s,Vector2(r.position.x+56+(7 if on else 0),h+px*.34),px,W if on else M,bold if on else regular)
	if value!="":
		txt(value,Vector2(r.end.x-22,h+px*.32),px-2,A if on or g.page=="looks" else M,bold,2)

func sound():
	g.sound.ui("ui_tick",.81)

func back():
	if g.page=="game_over":return
	g.sound.ui("ui_back",.86)
	capture=false
	g.save()
	match g.page:
		"title":row=labels.size()-1
		"characters":g.switch_page("title")
		"costumes":g.switch_page("characters")
		"boss_select":g.switch_page("costumes")
		"pause":g.switch_page("play")
		"looks":
			g.menu_angle=0.
			g.menu_dist=3.06
			g.menu_height=1.035
			g.switch_page(g.previous_page)
		_:g.switch_page(g.previous_page)

func activate(dir=1):
	if g.page=="options" and row<labels.size()-1:sound()
	elif g.page=="looks" and row<9:g.sound.ui("ui_open",.85,.9+row*.032)
	elif g.page in ["title","characters","costumes","boss_select","pause","keys","game_over"]:g.sound.ui("ui_accept",.89)
	match g.page:
		"game_over":
			if row==0 and g.wanted.boss.fighting():g.retry_hulk()
			elif row==0:g.Loading.travel(g,g.restart)
			else:g.Loading.travel(g,g.restart.bind(true))
		"title":
			if row<2:
				next_combat=row==1
				g.switch_page("characters")
			elif row==labels.size()-1:quit_game()
			else:g.switch_page(["looks","options","keys","guide","changelog"][row-2])
		"characters":
			if row==2:back()
			else:
				picked_hero=row
				transition=.001
		"costumes":
			if row==labels.size()-1:back()
			else:
				g.set_skin(costume_list()[row])
				g.save()
				picked_hero=int(g.invisible)
				transition=.001
		"boss_select":
			if row==3:back()
			elif row<2 and g.invisible:
				tug=.7
				g.sound.ui("ui_back",.7)
			else:
				g.patrol_only=row==2
				g.doom_selected=row==1
				g.Loading.travel(g,g.new_game.bind(true))
		"pause":
			if row==0:back()
			elif row<=4:g.switch_page(["looks","options","keys","guide"][row-1])
			elif row==5 and g.invisible:g.switch_page("guide")
			elif row==5:
				back()
				if lesson.active:lesson.skip()
				else:lesson.start(true)
			elif row==6:g.Loading.travel(g,g.restart)
			elif row==7:g.Loading.travel(g,g.restart.bind(true))
			else:quit_game()
		"looks":
			if row==labels.size()-1:back()
			else:
				g.wear(row+(9 if wardrobe else 0))
				g.save()
		"options":
			if row==labels.size()-1:back()
			else:nudge(labels[row],dir)
		"keys":
			if row<NICKS.size():capture=true
			elif row==NICKS.size():
				g.keys=g.KEYS.duplicate()
				g.pad.reset()
				g.bind()
				g.save()
			else:back()
		"changelog":
			match labels[row]:
				"Back":back()
				"Older releases":show_releases(release_start+RELEASES_PER_PAGE)
				"Newer releases":show_releases(release_start-RELEASES_PER_PAGE)
				_:sound()
		"guide":
			if row>=7:back()
			else:sound()

func quit_game():
	g.shutdown()

func hover(p):
	for i in boxes.size():
		if boxes[i].has_point(p):return i
	return -1

func handle(e):
	if transition>0.:return
	if capture:
		var v=0
		var code:int=g.pad.code(e) if e.is_pressed() else -2
		if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT] and e.axis_value>.6:code=100+e.axis
		if code>=0:
			var act:String=g.keys.keys()[row]
			if code!=JOY_BUTTON_START:
				if !g.pad.map.has(act):return # walking stays on the stick
				g.pad.assign(act,code)
				g.bind()
				g.save()
			capture=false
			sound()
			return
		if e is InputEventKey and e.pressed and !e.echo:
			if e.keycode==KEY_ESCAPE:
				capture=false
				return
			v=e.physical_keycode
		if e is InputEventMouseButton and e.pressed and e.button_index in [1,2,3,8,9]:v=-int(e.button_index)
		if v!=0:
			var action=g.keys.keys()[row]
			var conflict=g.keys.find_key(v)
			if conflict!=null:g.keys[conflict]=g.keys[action]
			g.keys[action]=v
			g.bind()
			capture=false
			g.save()
		return
	if e is InputEventMouse:
		pointer=(e.position-offset)/ratio
		if g.page=="changelog" and note_body.limit>0.:
			if e is InputEventMouseMotion and note_drag>=0.:
				scroll_to_thumb(pointer.y)
				return
			if e is InputEventMouseButton:
				if e.button_index==1:
					if not e.pressed:note_drag=-1.
					elif NOTE_TRACK.grow(15.).has_point(pointer):
						var thumb:=note_thumb()
						note_drag=clampf(pointer.y-thumb.position.y,0.,thumb.size.y) if thumb.has_point(Vector2(thumb.get_center().x,pointer.y)) else thumb.size.y*.5
						scroll_to_thumb(pointer.y)
						return
				if e.pressed and e.button_index in [4,5] and pointer.x>=NOTE_AREA.position.x-40.:
					scroll_notes((1. if e.button_index==5 else -1.)*104.*e.factor)
					return
		var match_i=hover(pointer)
		if e is InputEventMouseMotion:
			if drag and g.page=="looks":g.menu_angle+=e.relative.x*.009
			elif drag:touch(false)
			elif match_i>=0 and row!=match_i:
				row=match_i
				sound()
		elif e is InputEventMouseButton:
			if g.page=="looks" and e.button_index==1 and match_i<0:drag=e.pressed
			if !e.pressed:
				if drag and g.page=="options":g.save()
				drag=false
			if e.pressed and e.button_index==1 and match_i>=0:
				row=match_i
				if g.page=="options" and row<labels.size()-1:touch(true)
				else:activate()
			elif e.pressed and e.button_index==1 and g.page=="options":
				for i in tabs.size():
					if tabs[i].has_point(pointer):
						turn(i)
						sound()
			elif e.pressed and e.button_index==1 and g.page=="looks":
				for i in 2:
					if SKIN_TABS[i].has_point(pointer):
						drag=false
						if (i==1)!=wardrobe:
							browse(i==1)
							sound()
			if e.pressed and e.button_index==2:back()
			if e.pressed and e.button_index in [4,5]:
				var dir=1 if e.button_index==5 else -1
				if g.page=="changelog":
					var next:=clampi(selected_release+dir,0,versions.size()-1)
					show_releases(next)
				elif g.page=="looks":
					g.menu_dist=clampf(g.menu_dist+.22*dir,1.01,3.9)
					g.menu_height=lerpf(1.63,1.035,smoothstep(1.,2.95,g.menu_dist))
		return
	var k=0
	if e is InputEventKey and e.pressed:k=e.keycode
	if e is InputEventJoypadButton and e.pressed:
		k={JOY_BUTTON_A:KEY_ENTER,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_START:KEY_ESCAPE,JOY_BUTTON_DPAD_UP:KEY_UP,JOY_BUTTON_DPAD_DOWN:KEY_DOWN,JOY_BUTTON_DPAD_LEFT:KEY_LEFT,JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,JOY_BUTTON_LEFT_SHOULDER:KEY_Q,JOY_BUTTON_RIGHT_SHOULDER:KEY_E}.get(e.button_index,0)
	if g.page in ["boss_select","characters","costumes"]:
		if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			var previous:=boss_stick[e.axis]
			boss_stick[e.axis]=e.axis_value
			if absf(previous)<.55 and absf(e.axis_value)>=.55:
				if e.axis==JOY_AXIS_LEFT_X:k=KEY_LEFT if e.axis_value<0. else KEY_RIGHT
				else:k=KEY_UP if e.axis_value<0. else KEY_DOWN
		var before:int=row
		if g.page=="costumes":
			var way:int={KEY_LEFT:0,KEY_A:0,KEY_RIGHT:1,KEY_D:1,KEY_UP:2,KEY_W:2,KEY_DOWN:3,KEY_S:3}.get(k,-1)
			if way>=0:
				row=costume_step(way)
				if row!=before:sound()
				return
			before=-1
		else:
			match k:
				KEY_LEFT,KEY_A:row=0
				KEY_RIGHT,KEY_D:row=1
				KEY_UP,KEY_W:row=2 if row==3 else boss_choice
				KEY_DOWN,KEY_S:row=3 if row>=2 and g.page=="boss_select" else 2
				_:before=-1
		if before>=0:
			if row!=before:sound()
			return
	if !k or labels.is_empty():return
	if g.page=="changelog" and k in [KEY_PAGEUP,KEY_PAGEDOWN,KEY_Q,KEY_E,KEY_HOME,KEY_END]:
		var amount:=NOTE_AREA.size.y-64.
		if k in [KEY_HOME,KEY_END]:amount=note_body.limit
		scroll_notes(-amount if k in [KEY_PAGEUP,KEY_Q,KEY_HOME] else amount)
		return
	if k in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
		row=posmod(row+(-1 if k in [KEY_UP,KEY_W] else 1),labels.size())
		sound()
	elif k in [KEY_LEFT,KEY_RIGHT]:
		if g.page=="changelog":
			show_releases(clampi(selected_release+(1 if k==KEY_RIGHT else -1),0,versions.size()-1))
			sound()
		elif g.page=="keys":row=mini(row+CONTROL_ROWS,labels.size()-1) if row<CONTROL_ROWS else row-CONTROL_ROWS
		elif g.page=="guide":
			row=posmod(row+(1 if k==KEY_RIGHT else -1),7)
			sound()
		elif g.page=="options" and row!=labels.size()-1:activate(1 if k==KEY_RIGHT else -1)
		elif g.page=="looks":g.menu_angle+=.41 if k==KEY_RIGHT else -.41
	elif k in [KEY_Q,KEY_E]:
		if g.page=="options":
			turn(tab+(1 if k==KEY_E else -1))
			sound()
		elif g.page=="looks":
			browse(!wardrobe)
			sound()
	elif k==KEY_ESCAPE:back()
	elif k in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and !(e is InputEventKey and e.echo):activate()

# Camera-space directions stay meaningful for targets behind the near
# plane, where unproject_position would mirror the point across the screen.
func _boss_bearing(local:Vector3)->Vector2:
	var d:=Vector2(local.x,-local.y)
	if local.z>=0.:
		# Commit to a turn side in the small blind spot directly behind
		# the camera, so camera shake does not alternate left and right.
		if absf(local.x)>local.z*.045:_behind_side=signf(local.x)
		d.x=_behind_side*maxf(absf(local.x),local.z)
	return d.normalized() if d.length_squared()>.000001 else Vector2(_behind_side,0.)

# Follow the screen edge around each reserved HUD corner. Once the
# pointer reaches a panel, each pixel of travel along the blocked edge
# moves it one pixel along the inside edge instead of jumping across it.
func _boss_edge(d:Vector2,full:Rect2)->Vector2:
	var half:=full.size*.5-Vector2(46.,46.)
	var span:=1./maxf(absf(d.x)/half.x,absf(d.y)/half.y)
	if d.y<0. and full.position.y> -60.:
		span=minf(span,(full.get_center().y-156.)/-d.y)
	var pos:=full.get_center()+d*span
	var wanted_corner:=Vector2(full.end.x-310.,full.position.y+188.)
	var map_corner:=Vector2(full.position.x+310.,full.end.y-310.)
	var keys_corner:=full.end-Vector2(770.,165.)
	if pos.x>wanted_corner.x and pos.y<wanted_corner.y:
		var t:=pos.x-wanted_corner.x+pos.y-wanted_corner.y
		pos=wanted_corner+Vector2(maxf(0.,t),minf(0.,t))
	elif pos.x<map_corner.x and pos.y>map_corner.y:
		var t:=pos.x-map_corner.x+pos.y-map_corner.y
		pos=map_corner+Vector2(minf(0.,t),maxf(0.,t))
	elif pos.x>keys_corner.x and pos.y>keys_corner.y:
		var t:=pos.x-keys_corner.x-pos.y+keys_corner.y
		pos=keys_corner+Vector2(maxf(0.,t),-minf(0.,t))
	return pos

func _boss_arrow(at:Vector2,d:Vector2):
	var cross_dir:=d.orthogonal()
	var tip:=at+d*15.
	var back:=at-d*10.
	var left:=back+cross_dir*15.
	var right:=back-cross_dir*15.
	var notch:=at-d*2.
	var arrow:=PackedVector2Array([left,tip,right,notch])
	var border:=arrow.duplicate()
	border.append(left)
	pen.draw_polyline(border,Color(DK,.94),6.,true)
	pen.draw_colored_polygon(arrow,ENEMY_MARK)
	pen.draw_polyline(PackedVector2Array([left,tip,right]),Color("ffdfcf"),1.8,true)
	kite(at-d*14.,7.,DK,true)
	kite(at-d*14.,4.5,ENEMY_MARK,true)

func _draw_boss_marker(boss,full:Rect2):
	if !boss.fighting() or !boss.unit.visible:return
	var cam:Camera3D=g.camera
	var eye:=cam.get_camera_transform()
	var head_pos:Vector3=boss.rig.face()
	var chest:Vector3=boss.core()
	var mark:=head_pos+Vector3.UP*.95
	# If only the head or chest is in frame, keep the marker beside it
	# until the entire upper body leaves the screen.
	for target in [mark,head_pos,chest]:
		if cam.is_position_behind(target):continue
		var screen:Vector2=(cam.unproject_position(target)-offset)/ratio
		if !screen.is_finite() or !full.has_point(screen):continue
		if target!=mark:screen.y-=24.
		var inner:=full.grow(-18.)
		screen=screen.clamp(inner.position,inner.end)
		if screen.y<136. and absf(screen.x-C.x)<442.:screen.y=136.
		var blocked:bool=!g.trace(eye.origin,head_pos).is_empty()
		kite(screen,11.,Color(DK,.92),true)
		kite(screen,8.5,ENEMY_MARK,!blocked)
		return
	var bearing:=_boss_bearing(eye.affine_inverse()*chest)
	_boss_arrow(_boss_edge(bearing,full),bearing)

var _foes:=[] # enemies in sight at the last update

func draw_pins(full:Rect2):
	var m=g.magic
	if m.cinema>0. or g.cinematic_view or !g.show_hud or g.wheel:return
	if g.combat:
		for a in _foes:
			if !is_instance_valid(a) or !a.visible or a.broken:continue
			var pos:Vector3=_at(a)+Vector3.UP*(5.7 if a.kind=="heli" else 2.25)
			if !g.camera.is_position_in_frustum(pos):continue
			var screen=(g.camera.unproject_position(pos)-offset)/ratio
			if screen.is_finite() and full.has_point(screen):kite(screen,7,ENEMY_MARK,true)
		_draw_boss_marker(g.wanted.boss,full)
	if !m.focus:return
	var mid:Vector3=m.mid(m.focus)-m.focus.position+_at(m.focus)
	if g.camera.is_position_behind(mid):return
	var scr=(g.camera.unproject_position(mid)-offset)/ratio
	arc(scr,23,Color(RED,.83),2.2,-.57,.57)
	arc(scr,23,Color(RED,.83),2.2,PI-.57,PI+.57)
	if m.host:
		center("HELD" if m.duel.held else "IN REACH",scr+Vector2(0,49),16,A,bold)
	elif m.selected in [2,6,7,10]:
		var text=m.focus.get_meta("kind").to_upper()
		if m.focus.get_meta("broken") or m.focus.get_meta("wrecked",false):text="REBUILD"
		center(text,scr+Vector2(0,49),16,A,bold)

## Where this picture shows someone. The boss and the helicopters are already there.
func _at(a)->Vector3:
	return a.position if a.kind in ["boss","heli"] else a.between(g.glide.street).origin

## Menus, scenes and what moves with the picture or runs against the clock are drawn at every update.
func _lively()->bool:
	if g.page!="play":return true
	var doom=g.wanted.doom
	return g.wheel or g.magic.cinema>0. or g.cinematic_view or g.life<=0. or (doom and (doom.locked or doom.escaping() or doom.attacks.grab.held))

func draw_live(full):
	if g.invisible and g.sue.lifting() and !g.sue.aiming_house():return
	var m=g.magic
	if g.life<=0. or ((m.cinema>0. or g.cinematic_view) and !g.wheel):return
	if g.lift_time>0.:pen.draw_rect(full,Color(0,0,0,clampf(sin(PI*g.lift_time/g.LIFT_SECONDS)*1.5,0.,1.)))
	if !g.show_hud and !g.wheel:return
	pen.draw_texture_rect(fade,full,false,Color(1.,1.,1.,.68))
	if g.pain>0.:pen.draw_rect(full,Color(.85,0.,.08,g.pain*.32))
	if g.wheel:return
	g.minimap.draw(self,g,Vector2(full.position.x+156.,full.end.y-156.))
	var color=(CYAN if g.invisible else RED) if m.focus else W
	arc(C,9,Color(DK,.55),3.)
	arc(C,9,color,1.6)
	pen.draw_circle(C,2.1,W)
	if g.invisible:
		# the bar of her invisibility stands beside her while she uses it, and for a moment after
		var seen:float=g.sue.meter
		if seen>.01:
			var loc:=C+Vector2(150,80)
			var at:Vector3=g.hero.global_position+Vector3.UP
			if !g.camera.is_position_behind(at):
				loc=(g.camera.unproject_position(at)-offset)/ratio
			loc.x=clampf(loc.x,175.,1750.)
			loc.y=clampf(loc.y,145.,935.)
			var soft:=smoothstep(0.,1.,seen)
			var origin:=loc+Vector2(108.+12.*(1.-soft),0)
			var low:bool=g.sue.energy<g.sue.VEIL_NEED and !g.sue.hidden
			var tone:=W if g.sue.hidden else CYAN
			if low:tone=Color("ff7d86")
			if g.sue.refused>0.:tone=tone.lerp(Color("ff3045"),.5+.5*sin(g.sue.refused*34.))
			arc(origin,227.,Color(.02,.09,.16,.69*soft),10.,PI-.45,PI+.45)
			arc(origin,227.,Color(tone,.25*soft),5.,PI-.45,PI+.45)
			if g.sue.energy>.004:arc(origin,227.,Color(tone,soft),5.,PI-.45,PI-.45+.9*g.sue.energy)
			# as much as it takes to vanish
			var notch:=Vector2.from_angle(PI-.45+.9*g.sue.VEIL_NEED)
			pen.draw_line(origin+notch*220.,origin+notch*235.,Color(W,.8*soft),2.,true)
		if g.sue.windup>=0.:
			for i in 10:
				var p:=C+Vector2.UP.rotated((i-4.5)*.235)*42.
				pen.draw_circle(p,3.8,CYAN if i<g.sue.spikes else DIM)
	if m.charging:
		var ready:bool=m.charge>=1.
		if ready:arc(C,22,Color(DK,.75),11.)
		arc(C,22 if ready else 19,Color("ffd27a") if ready else RED,6. if ready else 3.,-PI/2.,TAU*m.charge-PI/2.)

func hud(full):
	var m=g.magic
	_foes.clear()
	if g.invisible and g.sue.lifting():
		if g.sue.aiming_house():
			draw_rect(Rect2(738,806,444,68),Color("031229dd"))
			center(binding("lift")+"    Throw building",Vector2(960,850),28,CYAN,bold)
		else:
			for y in [0,1000]:draw_rect(Rect2(0,y,1920,80),Color.BLACK)
		return
	if g.life<=0.:
		draw_rect(full,Color(.85,0.,.08,g.pain*.32))
		return
	if m.cinema>0. or g.cinematic_view:
		var a=1. if m.cinema<=0 else minf(1.,minf(m.cinema,m.cinema_length-m.cinema)*6.)
		var h=80.*a
		draw_rect(Rect2(full.position,Vector2(full.size.x,h)),Color.BLACK)
		draw_rect(Rect2(Vector2(full.position.x,full.end.y-h),Vector2(full.size.x,h)),Color.BLACK)
		g.wanted.boss.card(self,full)
		if !g.wheel:return
	if !g.show_hud and !g.wheel:return
	if g.wheel:
		draw_wheel(full)
		if g.wanted.doom and g.wanted.doom.escaping():g.wanted.doom.escape_hud(self)
		return
	var hero=m.host.position if m.host else g.body.position
	var area="Meridian Square"
	if hero.z< -65:area="Glass District"
	elif hero.x>105:area="East Gardens"
	elif hero.x< -86:area="West Market"
	elif hero.z>91:area="South Quay"
	var shore=g.city.inland(hero.x,hero.z)
	if hero.x>510. and shore>0.:area="Eastmere"
	elif shore<47.:area="Waterfront" if shore>0. else ("Starlake Bridge" if g.city.on_deck(hero.x,hero.z) and hero.y>g.city.deck_y(hero.x)-2. else ("Under the Bay" if hero.y<g.city.SEA else ("Starlake Beach" if g.city.street_y(hero.x,hero.z)>g.city.SEA else "Starlake Bay")))
	if g.invisible and g.combat:_sue_health(area)
	elif !g.invisible and g.combat:_ink_health(area)
	else:
		star(Vector2(71,67),12,RED)
		txt(area,Vector2(96,75),27,W,head)
		txt(clock_text()+"     /     "+("COMBAT" if g.combat else "SANDBOX"),Vector2(98,109),15,M,bold)
	if g.fps_visible:txt("%d FPS"%Engine.get_frames_per_second(),Vector2(full.end.x-44.,full.position.y+35.),18,W,bold,2)
	if g.combat:
		g.wanted.draw(self,Vector2(full.end.x-156.,full.position.y+76.))
		for a in g.pop.people+g.wanted.units:
			if a.visible and a.hostile and !a.broken and a.position.distance_squared_to(hero)<4900.:
				if g.trace(g.camera.position,a.position+Vector3.UP*(5.7 if a.kind=="heli" else 2.25)).is_empty():_foes.append(a)
	if g.tumble>.2 and !g.staged() and !g.helpless:
		var k=.75+.25*sin(g.seconds*11.)
		if g.gamepad:hints(Vector2(960,862),30,Color(W,k),[g.pad.map.ascend,"     CATCH YOURSELF"],1,letter)
		else:center(g.label("ascend").to_upper()+"     CATCH YOURSELF",Vector2(960,862),30,Color(W,k),letter)
	if g.flying:
		txt("%03d m   /   %03d km/h"%[roundi(hero.y),roundi(g.body.velocity.length()*3.6)],Vector2(full.end.x-44.,full.position.y+(160. if g.combat else 76.)),21,M,bold,2)
	if g.lift_here:
		if g.gamepad:hints(Vector2(960,820),24,W,["Lift   /   ",g.pad.map.ascend,"  Up      ",g.pad.map.descend,"  Down"],1,bold)
		else:center("Lift   /   %s  Up      %s  Down"%[g.label("ascend"),g.label("descend")],Vector2(960,820),24,W,bold)
	if g.note_time>0. and !(g.wanted.doom and g.wanted.doom.escaping()):
		center(g.note,Vector2(960,220 if g.wanted.boss.on else 115),26,Color(W,clampf(g.note_time*3.,0.,1.)),bold)
	draw_bindings(full)
	lesson.draw()

# The lower-right strip is deliberately wordless. A gold glint calls out
# the current lesson and the fill tracks latched states and held inputs.
func draw_bindings(full):
	var m=g.magic
	var lenses:bool=g.invisible and !m.host
	var actions=CORE if !m.host else ["cast","lift","push","heavy","flight"]
	var count:int=actions.size()-(1 if !m.host and g.equipped<0 else 0)
	var slot:Vector2=_sue_rail(full,g.equipped>=0) if lenses else _ink_rail(full,count)
	var focus=lesson.action()
	for i in range(actions.size()-1,-1,-1):
		var action=actions[i]
		if action=="special" and g.equipped<0:continue
		var mark=action
		var lit=Input.is_action_pressed("pc_"+action)
		var charge=0.
		if m.host:
			match action:
				"cast":
					mark="punch"
					lit=m.duel.punching
				"flight":
					mark="exit"
					charge=m.host_time/24.
				"lift":lit=m.duel.held!=null
				"heavy":
					mark="detonate"
					lit=m.blast.busy()
		else:
			match action:
				"special":
					mark=marks.SCHOOLS[g.equipped]
					lit=lit or (m.last_spell==m.spell(g.equipped) and m.phase<.48 and m.cast>4)
				"cast":lit=m.cast==0
				"flight":lit=g.flying
				"shield":
					lit=m.guardian
					if lit:charge=m.guard_left/m.GUARD_TIME
				"lift":lit=m.grab!=null or m.slab
				"heavy":
					lit=m.armed or m.cast==1
					if m.cast==1:charge=m.charge
				"walk":lit=g.walking and !g.flying and !Input.is_action_pressed("pc_boost")
				"blink":
					lit=g.dash_time>0.
					charge=g.blink_time/g.HOLD_TIME
				"push":
					lit=m.field>0. or m.cast==4
					charge=g.push_time/g.HOLD_TIME
		if lenses:
			match action:
				"shield":
					mark="punch"
					lit=g.sue.combo>=0.
				"heavy":
					lit=g.sue.windup>=0.
					charge=g.sue.spikes*.1
				"cast":lit=m.cast in [14,15]
				"push":lit=m.cast==24
				"blink":lit=g.sue.hidden
			_sue_lens(action,mark,slot,lit,charge)
			slot.x-=78.
			continue
		var guided=(focus==action and (action!="wheel" or g.equipped<0) or (focus=="wheel" and action=="special")) and !m.host
		_ink_slot(action,mark,slot,lit,charge,guided)
		slot.x-=INK_STEP
	# Distances and timers stay beside their glyphs. No names on the HUD.
	if m.host:
		center("%ds"%ceili(m.host_time),full.end-Vector2(92,156),20,PAPER,_slash_face)
	elif m.grab:
		var distance_at:=Vector2(92.+INK_STEP*(6 if g.equipped>=0 else 5),156)
		if lenses:distance_at=Vector2(558 if g.equipped>=0 else 480,165)
		center("%dm"%roundi(m.grip_distance),full.end-distance_at,19,FIELD_ICE if lenses else A,bold)
	if m.awake>0.:
		var p=Vector2(full.position.x+88,full.end.y-85.)
		draw_circle(p,34.,Color(DK,.84),true,-1.,true)
		arc(p,33.,A,2.7,-PI*.5,TAU*clampf(m.awake/22.,0.,1.)-PI*.5)
		marks.draw("awakening",p,23.,A)
		txt("Ã¢Ë†Å¾" if m.doom_awake else "%ds"%ceili(m.awake),p+Vector2(47,9),25,W,bold)

# Sue's combat overlay. Only the visual transitions live here. Durations, charges,
# spell identities and input bindings all come from the current game state.
var _glass_lens:GradientTexture2D
var _glass_active:GradientTexture2D
var _health_fill:GradientTexture2D
var _health_low:GradientTexture2D
var _lost_health:=0.
var _last_health:=-1.
var _strike_at:=-10.
var _lens_events:={}

func _lens_texture(lit:bool)->GradientTexture2D:
	var tex:=GradientTexture2D.new()
	tex.width=160
	tex.height=160
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(.5,.5)
	tex.fill_to=Vector2(1.,.5)
	var gr:=Gradient.new()
	gr.offsets=PackedFloat32Array([0.,.62,.81,.88,.92,.96,.985,1.])
	if lit:
		gr.colors=PackedColorArray([Color("095f99fb"),Color("023965fc"),Color("0677b7"),Color("24cdf3"),Color("87faff"),Color("1dbff8"),Color("1570bc"),Color("0e97ee00")])
	else:
		gr.colors=PackedColorArray([Color("071127f2"),Color("091832f6"),Color("102851"),Color("1d4171"),Color("0e213c"),Color("649ac1"),Color("1e4979"),Color("19478000")])
	tex.gradient=gr
	return tex

func _glass_disc(p:Vector2,r:float,lit:bool,phase:float):
	if _glass_lens==null:
		_glass_lens=_lens_texture(false)
		_glass_active=_lens_texture(true)
	var pulse:=.5+.5*sin(age*3.4+phase)
	draw_circle(p+Vector2(0,3),r,Color("010c2077"),true,-1.,true)
	if lit:_field_glow(p,r*1.66,Color(CYAN,.55+.22*pulse))
	draw_texture_rect(_glass_active if lit else _glass_lens,Rect2(p-Vector2.ONE*r,Vector2.ONE*(2.*r)),false)
	# Two opposing reflections across the rounded edge of the force field.
	var a:float=-2.12+.21*sin(age*1.7+phase)
	arc(p,r*.963,Color("c5ecff"),1.45,a-.68,a+.82)
	arc(p,r*.84,Color("97c9ff70"),2.,a-.46,a+.49)
	_field_glow(p+Vector2.from_angle(a)*r*.79,r*.48,Color("c8edff77"))
	arc(p,r*.89,Color("f6feffda"),2.4,a-.17,a+.15)
	arc(p,r*.954,Color("4ddfff"),1.85,.63,2.19)
	_field_glow(p+Vector2.from_angle(a+PI+.35)*r*.86,r*.51,Color(CYAN,.4+.26*pulse))

func _glass_plate(left:float,right:float,y:float,h:float,point:float):
	var outline:=PackedVector2Array([Vector2(left,y-h),Vector2(right-point,y-h),Vector2(right,y),Vector2(right-point,y+h),Vector2(left,y+h),Vector2(left-point,y)])
	var shadow:=Transform2D(0.,Vector2(0,4))*outline
	draw_colored_polygon(shadow,Color("01081565"))
	draw_polygon(outline,PackedColorArray([Color("254975f7"),Color("254975f7"),Color("0a1829fb"),Color("07152df7"),Color("07152df7"),Color("0a1829fb")]))
	outline.append(outline[0])
	draw_polyline(outline,Color("83ceffcb"),1.5,true)
	rule(Vector2(left,y-h+2.),Vector2(right-point,y-h+2.),Color("80d9ff69"),1.4)
	rule(Vector2(left,y+h-2.),Vector2(right-point,y+h-2.),Color("1c7fbe99"),2.)

func _sue_health(area:String):
	var hp:=clampf(g.life,0.,100.)
	if _last_health<0. or hp>=100.:_lost_health=hp
	elif hp<_last_health:
		_strike_at=age
		_lost_health=maxf(_lost_health,_last_health)
	_last_health=hp
	var since:float=age-_strike_at
	var loss:=lerpf(maxf(hp,_lost_health),hp,smoothstep(.15,.68,since))
	if since>=.68:_lost_health=hp
	var low:=hp<=25.
	var pulse:=.5+.5*sin(age*(8. if low else 2.6))
	if _health_fill==null:
		var stops:=[0.,.085,.26,.67,.94,1.]
		_health_fill=ramp([Color("f2ffff"),Color("99ffff"),Color("15f7ff"),Color("00bfe8"),Color("24faff"),Color("0094ca")],stops,true)
		_health_low=ramp([Color("fff1e0"),Color("ffb9a9"),Color("ff645a"),Color("ee3754"),Color("ff8271"),Color("ac2740")],stops,true)
	var bright:=Color("ffe5b8") if low else Color("a5ffff")
	var crest:=Vector2(83,104)
	var rail:=Rect2(122,91,239,26)
	var amount:=rail.size.x*hp*.01
	var y:=rail.get_center().y
	var line:String=area+"    /    "+clock_text()+"    /    COMBAT"
	fit_line(line,Vector2(250,55),402,21,FIELD_WHITE,bold,1)
	_glass_plate(87,452,y,28,23)
	var inset:=rail.grow(3.)
	var well:=PackedVector2Array([inset.position,Vector2(inset.end.x,inset.position.y),Vector2(inset.end.x+10.,y),inset.end,Vector2(inset.position.x,inset.end.y),inset.position])
	draw_colored_polygon(well,Color("020b20"))
	draw_polyline(well,Color("4977ab"),1.4,true)
	if loss>hp:
		draw_rect(Rect2(rail.position,Vector2(rail.size.x*loss*.01,26)),Color("ff9b88"))
	if amount>0.:
		var bar:=Rect2(rail.position,Vector2(amount,26))
		draw_texture_rect(_health_low if low else _health_fill,bar,false)
		var end:=bar.end.x
		draw_arc(Vector2(end-15.,y),19.,-.69,.69,18,Color.WHITE,2.5,true)
		_field_glow(Vector2(end,y),23.,Color(bright,.52+.25*pulse))
		# A narrow moving reflection clipped to the filled part of the bar.
		var pass_x:=rail.position.x+fmod(age*102.,410.)-44.
		for j in 6:
			var x:=pass_x+4.*j
			if x<rail.position.x or x+5.>end:continue
			rule(Vector2(x+4.,y-12.),Vector2(x,y+12.),Color(Color.WHITE,.29*(1.-absf(j-2.5)/3.)),4.)
	var tint:=FIELD_WHITE if !low else FIELD_WHITE.lerp(Color("ff777b"),pulse)
	center(str(ceili(hp)),Vector2(401,y+11),31,tint,bold)
	_glass_disc(crest,37.,false,0.)
	arc(crest,24.,FIELD_WHITE,2.6)
	draw_polyline(PackedVector2Array([crest+Vector2(4,16),crest+Vector2(4,-14),crest+Vector2(1,-14),crest+Vector2(-12,5),crest+Vector2(14,5)]),FIELD_WHITE,4.6,true)
	if low or since<.42:
		var shine:=maxf(1.-since/.42,.36+.60*pulse if low else 0.)
		arc(crest,37.,Color("ff6269",shine),3.)
		_field_glow(crest,58.,Color("ff4356",shine*.35))

func _sue_rail(full:Rect2,show_special:bool):
	var base:=full.end-Vector2(90,118)
	var first:=base.x-78.*(CORE.size()-(1 if show_special else 2))
	_glass_plate(first-32.,base.x+46.,base.y+54.,17.,15.)
	for j in (CORE.size()-(1 if show_special else 2)):
		var p:=base+Vector2(-39.-78.*j,54.)
		rule(p-Vector2(0,9),p+Vector2(0,9),Color("8fd9ff7e"),1.3)
	return base

func _sue_lens(action:String,mark:String,slot:Vector2,lit:bool,charge:float):
	var m=g.magic
	var id:=action
	var left:=0.
	var duration:=1.
	var special:=action=="special"
	if special:
		id=m.spell(g.equipped)
		left=m.wait(id)
		duration=m.COOLDOWNS.get(id,1.)
	elif action in ["heavy","push","blink","shield"]:
		left=m.wait(action)
		match action:
			"heavy":duration=g.sue.HEAVY_REST
			"push":duration=g.sue.PUSH_REST
			"blink":duration=m.BLINK_REST
			"shield":duration=m.GUARD_REST
	var cooling:=left>0.
	var event:Dictionary=_lens_events.get(id,{at=-10.,active=false,cooling=false})
	if (lit and !event.active) or cooling!=event.cooling:event.at=age
	event.active=lit
	event.cooling=cooling
	_lens_events[id]=event
	var t:=clampf((age-event.at)/.42,0.,1.)
	var phase:=slot.x*.015
	var pulse:=.5+.5*sin(age*4.2+phase)
	var active:=lit and !cooling
	var p:=slot
	if active:p.y-=2.+pulse*1.6
	var r:float=(37. if special else 32.)+(2. if active else 0.)+sin(t*PI)*1.8
	if t<1.:
		arc(p,r+3.+t*12.,Color(FIELD_ICE,(1.-t)*.94),2.7-t*1.6)
		_field_glow(p,56.,Color(CYAN,.84*(1.-t)))
	_glass_disc(p,r,active,phase)
	if cooling:
		var done:=clampf(1.-left/maxf(.001,duration),0.,1.)
		if done>0.:draw_arc(p,r-3.5,-PI*.5,TAU*done-PI*.5,48,FIELD_ICE,4.,true)
		center(str(ceili(left)),p+Vector2(0,9),26,FIELD_WHITE,bold)
	elif special:force_icon(g.equipped,p,.79,FIELD_WHITE)
	else:marks.draw(mark,p,18.5,FIELD_WHITE)
	if special:
		var n:int=m.SPELLS[g.equipped].size()
		for j in n:
			var spot:=p+Vector2.UP.rotated((j-.5*(n-1))*.29)*(r+4.)
			if j==m.variants[g.equipped]:kite(spot,4.1,FIELD_ICE,true)
			else:draw_circle(spot,2.,FIELD_WHITE,true,-1.,true)
	if action=="heavy" and lit:
		for j in 10:
			var a:float=-PI*.5+TAU*.1*j
			var built:bool=j<g.sue.spikes
			draw_arc(p,r+5.,a+.044,a+TAU*.1-.044,10,FIELD_ICE if built else Color("164261da"),4.,true)
	elif charge>0. and !cooling:
		arc(p,r+3.,FIELD_ICE,3.,-PI*.5,TAU*minf(1.,charge)-PI*.5)
	if active or t<1.:
		var intensity:=maxf(1.-t,.58+.37*pulse if active else 0.)
		_field_glow(slot+Vector2(0,56),34.,Color(CYAN,intensity*.67))
		rule(slot+Vector2(-18,70),slot+Vector2(18,70),Color(FIELD_ICE,intensity),2.5)
	if g.gamepad:g.pad.draw(self,g.pad.map[action],slot+Vector2(0,54),28.,FIELD_ICE if active else FIELD_WHITE)
	else:fit_line(binding(action),slot+Vector2(0,61),70.,20,FIELD_ICE if active else FIELD_WHITE,bold,1)

# Fractured Reality. All animations use UI time and read the existing action states.
const SCARLET:=Color("ff163c")
const BLOOD:=Color("ae0021")
const PAPER:=Color("fff4df")
const INK:=Color("0d0910f5")
const INK_STEP:=79.
var _slash_face:FontVariation
var _print_dots:ImageTexture
var _ink_events:={}
var _previous_hp:=-1.
var _hp_echo:=0.
var _hit_at:=-10.

func _ink_setup():
	if _slash_face:return
	_slash_face=font(["Impact","Arial Black","Segoe UI"],700,1)
	# Staggered print screen, fading out as it moves away from the torn edge.
	var image:=Image.create(128,32,false,Image.FORMAT_RGBA8)
	for y in 32:
		for x in 128:
			var d:=Vector2((x+4*(y/8))%8-4,y%8-4).length()
			image.set_pixel(x,y,Color(Color.WHITE,clampf(3.5-y*.10-d,0.,1.)))
	_print_dots=ImageTexture.create_from_image(image)

func _ink_cut(p:Vector2,length:float,h:float,col:Color):
	draw_colored_polygon(PackedVector2Array([p,p+Vector2(length*.25,-h),p+Vector2(length,-h*1.55),p+Vector2(length*.67,-h*.42)]),col)

func _ink_label(value:String,p:Vector2,px:int,tint:Color,width:=76.):
	# Slant the whole word on a level baseline, including remapped keys.
	var actual:=_slash_face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var sx:=minf(1.,width/maxf(1.,actual))
	draw_set_transform_matrix(Transform2D(Vector2(sx,0)*ratio,Vector2(-.21,1)*ratio,offset+(p-Vector2(px*.08,0))*ratio))
	center(value,Vector2.ZERO,px,tint,_slash_face)
	draw_set_transform(offset,0.,Vector2.ONE*ratio)

func _ink_health(area:String):
	_ink_setup()
	var hp:=clampf(g.life,0.,100.)
	var elapsed:float=age-_hit_at
	var ghost:=lerpf(_hp_echo,_previous_hp,smoothstep(.1,.62,elapsed))
	if hp<_previous_hp:
		_hp_echo=maxf(ghost,_previous_hp)
		_hit_at=age
		elapsed=0.
	_previous_hp=hp
	var impact:=1.-smoothstep(.0,.35,elapsed)
	var danger:=hp<=25.
	var pulse:float=.5+.5*sin(age*(8.5 if danger else 2.8))
	var p:=Vector2(56.+impact*4.,100.)
	fit_line(area.to_upper()+"     /     "+clock_text()+"     /     COMBAT",Vector2(62,55),410,20,PAPER,bold)
	# The black silhouette keeps the amount visible even against bright clouds.
	var strip:=PackedVector2Array([Vector2(-7,16),Vector2(14,-15),Vector2(64,-16),Vector2(57,-12),Vector2(197,-19),Vector2(188,-14),Vector2(323,-19),Vector2(311,-11),Vector2(413,-19),Vector2(390,18),Vector2(300,22),Vector2(309,15),Vector2(157,21),Vector2(165,16),Vector2(34,22),Vector2(48,13)])
	draw_colored_polygon(Transform2D(0.,p)*strip,INK)
	var w:=hp*2.84
	if elapsed<.62:
		var old:=lerpf(_hp_echo,hp,smoothstep(.1,.62,elapsed))*2.84
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,12),p+Vector2(19,-12),p+Vector2(old+19,-12),p+Vector2(old,12)]),Color("ffb8a3"))
	var color:=SCARLET.lerp(Color("ffad8c"),impact*.72+(.42*pulse if danger else .06*pulse))
	draw_colored_polygon(PackedVector2Array([p+Vector2(0,12),p+Vector2(19,-12),p+Vector2(19+w,-12),p+Vector2(w,12)]),color)
	var tip:=p+Vector2(w,0)
	if w>20.:
		_ink_cut(p+Vector2(13,12),w*.93,7.,Color("990019a8"))
		_ink_cut(p+Vector2(28,-8),w*.66,4.,Color("ffd7b955"))
		draw_texture_rect(_print_dots,Rect2(p+Vector2(17,-12),Vector2(minf(w-12.,120.),22)),false,Color(INK,.44))
		var streak:float=fmod(age*123.,410.)-44.
		if streak>0. and streak+37.<w:_ink_cut(p+Vector2(streak,10),34.,13.,Color(PAPER,.35))
	rule(tip+Vector2(0,12),tip+Vector2(19,-12),Color(PAPER,.88),2.4)
	_ink_cut(p+Vector2(-18,3),41.,15.,SCARLET)
	_ink_cut(p+Vector2(24,-21),61.,5.,SCARLET)
	_ink_cut(p+Vector2(6.,26.),45.,6.,BLOOD)
	_ink_cut(p+Vector2(378,25),50.,13.,SCARLET)
	_ink_cut(p+Vector2(409,-4),23.,6.,SCARLET)
	for i in 4:
		var phase:float=age*2.2+i*2.
		var at:=p+Vector2(-13.+i*12.,-4.-(i%2)*14.)+Vector2(sin(phase)*3.,cos(phase)*3.)
		_ink_cut(at+Vector2(-20.,-10.)*impact,9.+i*2.,5.,color)
	var number:=str(ceili(hp))
	_ink_label(number,p+Vector2(355,19),48,Color("620523"))
	_ink_label(number,p+Vector2(352,16),48,PAPER.lerp(SCARLET,pulse*.6 if danger else 0.))

func _ink_rail(full:Rect2,count:int)->Vector2:
	_ink_setup()
	var slot:=full.end-Vector2(92,112)
	var start:=slot-Vector2((count-1)*INK_STEP+48.,0)
	var w:float=(count-1)*INK_STEP+96.
	var shape:=PackedVector2Array([Vector2(-6,7),Vector2(12,-36),Vector2(74,-37),Vector2(90,-44),Vector2(84,-37),Vector2(w*.39,-40),Vector2(w*.39-7,-35),Vector2(w*.64,-42),Vector2(w*.67,-36),Vector2(w-55,-40),Vector2(w-64,-34),Vector2(w+13,-41),Vector2(w-4,12),Vector2(w+4,8),Vector2(w-10,62),Vector2(w*.69,62),Vector2(w*.69-23.,67),Vector2(w*.69-18.,61),Vector2(w*.31,64),Vector2(w*.31+6,59),Vector2(34,64),Vector2(14,70),Vector2(20,62),Vector2(-12,64),Vector2(2,2)])
	draw_colored_polygon(Transform2D(0.,start+Vector2(2,4))*shape,BLOOD)
	draw_colored_polygon(Transform2D(0.,start+Vector2(-2,-3))*shape,SCARLET)
	draw_colored_polygon(Transform2D(0.,start)*shape,INK)
	for i in count:
		var pos:=start+Vector2(13.+i*INK_STEP,-36.)
		draw_texture_rect(_print_dots,Rect2(pos,Vector2(INK_STEP,20)),false,Color(SCARLET,.31 if i%3 else .55))
	for i in 3:
		var x:float=[.08,.44,.83][i]*w
		_ink_cut(start+Vector2(x,-37),58.+i*9.,6.,SCARLET)
		_ink_cut(start+Vector2(x+10.,66),72.,4.,SCARLET)
	_ink_cut(start+Vector2(-22,34),26.,20.,SCARLET)
	_ink_cut(start+Vector2(w-22,73),31.,11.,SCARLET)
	return slot

# Large, open silhouettes for the nine core powers. School and possession glyphs
# use the same paths as the wheel so their identities stay consistent.
func _ink_symbol(mark:String,p:Vector2,k:float,c:Color):
	if mark not in ["cast","heavy","shield","lift","push","blink","flight","walk","wheel"]:
		marks.draw(mark,p,20.*k,c)
		return
	draw_set_transform(offset+p*ratio,0.,Vector2.ONE*k*ratio)
	match mark:
		"cast":
			draw_colored_polygon(PackedVector2Array([Vector2(-22,8),Vector2(23,-19),Vector2(-6,21),Vector2(2,5),Vector2(-19,18),Vector2(-2,0)]),c)
			rule(Vector2(-18,11),Vector2(-28,18),c,2.)
			rule(Vector2(-9,15),Vector2(-16,22),c,1.6)
		"heavy":
			var burst:=PackedVector2Array()
			for i in 16:
				var r:=6. if i%2 else (24. if i%4==0 else 15.)
				burst.append(Vector2.UP.rotated(TAU*i/16.)*r)
			draw_colored_polygon(burst,c)
		"shield":
			draw_polyline(PackedVector2Array([Vector2(0,-19),Vector2(17,-13),Vector2(15,3),Vector2(10,12),Vector2(0,20),Vector2(-10,12),Vector2(-15,3),Vector2(-17,-13),Vector2(0,-19)]),c,4.5,true)
			draw_colored_polygon(PackedVector2Array([Vector2(-10,-9),Vector2(0,-13),Vector2(10,-9),Vector2(0,-6),Vector2(-7,6)]),c)
		"lift":
			kite(Vector2(0,-10),11.,c)
			kite(Vector2(0,-10),5.,c,true)
			draw_colored_polygon(PackedVector2Array([Vector2(-23,12),Vector2(-10,5),Vector2(3,6),Vector2(5,10),Vector2(-3,11),Vector2(6,13),Vector2(21,3),Vector2(23,6),Vector2(8,20),Vector2(-9,17),Vector2(-19,21)]),c)
		"push":
			for side in [-1,1]:
				var curve:=PackedVector2Array()
				for j in 21:curve.append(Vector2((j-10)*2.1,sin(PI*j/20.)*side*11.))
				draw_polyline(curve,c,3.2,true)
				for j in [-1,0,1]:rule(Vector2(j*11.,side*14.),Vector2(j*14.,side*20.),c,2.)
			kite(Vector2.ZERO,7.,c,true)
		"blink":
			for j in [-1,0,1]:
				var a:=Vector2(j*14.,0.)
				draw_colored_polygon(PackedVector2Array([a+Vector2(-10,-15),a+Vector2(-3,-15),a+Vector2(10,0),a+Vector2(-3,15),a+Vector2(-10,15),a+Vector2(2,0)]),c)
		"flight":
			for side in [-1,1]:
				var x:=Vector2(side,0.)
				var y:=Vector2.DOWN
				draw_colored_polygon(PackedVector2Array([x+y*16.,x*2.-y*3.,x*10.-y*9.,x*26.-y*17.,x*19.-y*5.,x*7.+y,x*21.-y*2.,x*15.+y*5.,x*6.+y*8.,x*13.+y*8.,x*5.+y*15.]),c)
			kite(Vector2(0,14),5.,c,true)
		"walk":
			draw_circle(Vector2(3,-16),5.,c,true,-1.,true)
			draw_polyline(PackedVector2Array([Vector2(-15,2),Vector2(-10,-5),Vector2(1,-9),Vector2(9,0),Vector2(16,1)]),c,4.,true)
			rule(Vector2(1,-9),Vector2(-3,4),c,7.)
			draw_polyline(PackedVector2Array([Vector2(-16,19),Vector2(-8,13),Vector2(-3,3),Vector2(6,10),Vector2(10,20)]),c,4.8,true)
		"wheel":
			draw_arc(Vector2.ZERO,17.,0.,TAU,40,c,3.,true)
			for i in 8:
				var d:=Vector2.UP.rotated(TAU*i/8.)
				rule(d*19.,d*23.,c,2.)
			star(Vector2.ZERO,16.,c)
	draw_set_transform(offset,0.,Vector2.ONE*ratio)

func _ink_slot(action:String,mark:String,slot:Vector2,lit:bool,charge:float,guided:bool):
	var m=g.magic
	var special:=action=="special"
	var id:String=m.spell(g.equipped) if special else action
	var left:=0.
	var duration:=1.
	var spent:bool=special and m.spent(id)
	if special:
		left=m.wait(id)
		duration=m.COOLDOWNS.get(id,1.)
	elif !m.host and action in ["heavy","push","blink","shield"]:
		left=m.wait(action)
		match action:
			"heavy":duration=m.HEAVY_REST
			"push":duration=m.PUSH_REST
			"blink":duration=m.BLINK_REST
			"shield":duration=m.GUARD_REST
	var cooling:=left>0. and !spent
	var active:=lit and !spent and !cooling
	var event:Dictionary=_ink_events.get(id,{at=-10.,active=false,cooling=false})
	if (active and !event.active) or cooling!=event.cooling:event.at=age
	event.active=active
	event.cooling=cooling
	_ink_events[id]=event
	var t:=clampf((age-event.at)/.38,0.,1.)
	var pulse:float=.5+.5*sin(age*5.+slot.x*.06)
	var p:=slot-Vector2(0,(2.+1.6*pulse if active else 0.)+3.*sin(PI*t))
	if active or t<1.:
		var amount:=.9+.1*pulse if active else 1.-t
		var ray:=PackedVector2Array()
		for i in 24:
			var a:float=TAU*i/24.+.08*sin(age*3.)
			var r:float=(21. if i%2 else 33.+6.*sin(i*3.37+age*2.))*(1.+.14*sin(PI*t))
			ray.append(p+Vector2.from_angle(a)*r)
		draw_colored_polygon(ray,Color(SCARLET,amount))
		_ink_cut(p+Vector2(-34,24),70.,25.,Color(SCARLET,amount))
		_ink_cut(p+Vector2(-26,32),55.,13.,Color(BLOOD,amount))
		# Fade out before the shrinking fragments become subpixel polygons.
		if t<.8:
			for i in 5:
				var d:=Vector2.UP.rotated(i*1.29+.34)
				kite(p+d*(23.+t*25.),4.*(1.-t),Color(PAPER,1.-smoothstep(.48,.8,t)),true)
	if cooling:
		_ink_label(str(ceili(left)),slot+Vector2(0,11),31,PAPER)
	elif spent:_ink_symbol(mark,p,1.,Color(PAPER,.34))
	else:
		var scale_by:=1.+.1*sin(t*PI)
		_ink_symbol(mark,p+Vector2(-1,2),scale_by,Color("5e0018") if active else Color.BLACK)
		_ink_symbol(mark,p,scale_by,PAPER)
	if special:
		var n:int=m.SPELLS[g.equipped].size()
		for j in n:
			var spot:=slot+Vector2((j-(n-1)*.5)*11.,-31.)
			kite(spot,4. if j==m.variants[g.equipped] else 2.,PAPER,true)
	if cooling or charge>0.:
		var fraction:=clampf(1.-left/maxf(duration,.001) if cooling else charge,0.,1.)
		var start:=slot+Vector2(-24,25)
		rule(start,start+Vector2(48,0),Color("582335"),4.)
		if fraction>0.:rule(start,start+Vector2(48.*fraction,0),SCARLET if cooling else PAPER,4.)
	if guided:star(slot-Vector2(0,47),6.+pulse*2.,A)
	if action=="shield" and m.guardian and !guided:center("%ds"%ceili(m.guard_left),slot+Vector2.UP*44.,20,PAPER,_slash_face)
	if g.wanted.doom and g.wanted.doom.locked and !m.host and action in ["heavy","wheel","special"]:
		for way in [Vector2(18,18),Vector2(18,-18)]:
			rule(slot-way,slot+way,INK,9.)
			rule(slot-way,slot+way,SCARLET,4.5)
	var key_color:=A if guided else PAPER
	if g.gamepad:g.pad.draw(self,g.pad.map[action],slot+Vector2(0,45),27.,key_color)
	else:_ink_label(binding(action),slot+Vector2(-1,53),23,key_color,68.)

func note_thumb()->Rect2:
	var h:=maxf(48.,NOTE_TRACK.size.y*NOTE_AREA.size.y/(NOTE_AREA.size.y+note_body.limit))
	var y:=(NOTE_TRACK.size.y-h)*note_body.scroll/note_body.limit
	return Rect2(NOTE_TRACK.position+Vector2(0,y),Vector2(NOTE_TRACK.size.x,h))

func scroll_to_thumb(y:float):
	var travel:=NOTE_TRACK.size.y-note_thumb().size.y
	scroll_notes((y-NOTE_TRACK.position.y-note_drag)*note_body.limit/travel-note_body.scroll)

func scroll_notes(amount:float):
	note_body.scroll=clampf(note_body.scroll+amount,0.,note_body.limit)
	note_body.queue_redraw()
	queue_redraw()

func select_release(index:int):
	selected_release=index
	note_drag=-1.
	note_body.load_notes(RELEASE_NOTES[versions[index]],regular,bold)

func show_releases(index:int):
	select_release(index)
	release_start=index-index%RELEASES_PER_PAGE
	labels=versions.slice(release_start,release_start+RELEASES_PER_PAGE)
	if release_start>0:labels.append("Newer releases")
	if release_start+RELEASES_PER_PAGE<versions.size():labels.append("Older releases")
	labels.append("Back")
	row=index-release_start
	boxes.clear()
	queue_redraw()

func draw_changelog():
	header("Changelog","PURE CHAOS")
	var count:=mini(RELEASES_PER_PAGE,versions.size()-release_start)
	for i in count:
		button(i,"v"+labels[i],Rect2(126,246+i*66,440,59),"",26)
	for i in range(count,labels.size()-1):
		button(i,labels[i],Rect2(126,796+(i-count)*57,440,51),"",22)
	button(labels.size()-1,"Back",Rect2(126,929,440,61),"",25)
	var version:String=versions[selected_release]
	txt("v"+version,Vector2(693,313),62,W,head)
	rule(Vector2(698,346),Vector2(1740,346),Color(A,.55))
	kite(Vector2(1750,346),5,A,true)
	note_body.position=offset+NOTE_AREA.position*ratio
	note_body.scale=Vector2.ONE*ratio
	if note_body.limit>0.:
		draw_rect(NOTE_TRACK,Color(M,.22))
		draw_rect(note_thumb(),A)
	if g.gamepad:
		hints(Vector2(698,975),21,M,[JOY_BUTTON_DPAD_LEFT," ",JOY_BUTTON_DPAD_RIGHT,"    Versions      ",JOY_BUTTON_LEFT_SHOULDER," ",JOY_BUTTON_RIGHT_SHOULDER,"    Scroll notes      ",JOY_BUTTON_B,"    Back"])
	else:
		txt("Arrow keys   Versions        Mouse wheel or PgUp / PgDn   Scroll notes        Esc   Back",Vector2(698,975),21,M)

func draw_guide():
	var m=g.magic
	header("Power guide","FIELD NOTES")
	labels=["Essentials"]
	labels.append_array(m.SCHOOLS)
	labels.append("Back")
	for i in labels.size():
		var r=Rect2(122,257+i*81+(73 if i==7 else 0),492,72)
		button(i,labels[i],r,"" if i==0 or i==7 or g.gamepad else str(i),27)
		if i>0 and i<7:
			if g.invisible:force_icon(i-1,r.position+Vector2(430,36),.86,CYAN)
			else:marks.draw(marks.SCHOOLS[i-1],r.position+Vector2(395,36),20.,A if i==row else M)
	var school=row-1 if row>0 and row<7 else -1
	var x=730
	if school<0:
		var names=["Chaos bolts","Heavy blast","Shield","Telekinesis","Repulsion","Blink","Flight","Walk","Schools","Equipped spell"]
		var hints=[
			"Hold to keep firing. Aim at a wall to break through.",
			"Hold until the ring is full, then release. Let go early and nothing fires.",
			"Protects for 5 seconds, then rests for 10. Combine with Matter Shift to rebuild.",
			"Hold to lift. Press %s to arm it. Aim and release to throw."%binding("heavy"),
			"Hold to suspend a group, then tap to scatter it. A tap rests 5 seconds.",
			"Tap to teleport or hold to phase. Both recharge in %d seconds."%m.BLINK_REST,
			"Toggle flight. Hold %s to boost and %s to dive."%[binding("boost"),binding("descend")],
			"Tap to walk. Hold %s to sprint."%binding("boost"),
			"Point and scroll. Click or press Enter to equip." if !g.gamepad else "Use the %s and D-pad. Press %s to equip."%[g.pad.stick_name(true),g.pad.title(JOY_BUTTON_A)],
			"Aim and cast. The spell stays equipped for repeat casts."]
		if g.invisible:
			names=["Force bolts","Force spikes","Boxing combo","Force grab","Force push","Invisibility","Flight","Walk","Fields","Equipped spell"]
			hints[0]="Hold for four bolts per second."
			hints[1]="Build ten spikes in two seconds. Release early for a shorter volley."
			hints[2]="Lunge into three strikes on the ground or in the air."
			hints[3]="Hold to lift. Aim and release to throw."
			hints[4]="Send nearby targets along your aim. Recharges in five seconds."
			hints[5]="Hold for up to ten seconds. Release to refill in fifteen."
			hints[6]="Fly freely. Hold %s to breach buildings inside a force bubble."%binding("boost")
		for i in CORE.size():
			var line=Vector2(x,285+i*69)
			var mark=CORE[i]
			if mark=="special":mark=marks.SCHOOLS[g.equipped] if g.equipped>=0 else "reality"
			marks.draw(mark,line-Vector2(0,7),18,A)
			if g.gamepad:g.pad.draw(self,g.pad.map[CORE[i]],line+Vector2(82,-7),33.)
			else:fit_line(binding(CORE[i]),line+Vector2(82,0),93,21,A,bold,1)
			txt(names[i],line+Vector2(160,0),26,W,head)
			fit_line(hints[i],line+Vector2(365,0),705,22,M)
			rule(line+Vector2(-14,26),line+Vector2(1050,26),Color(A,.15))
	else:
		var page_spells=m.SPELLS[school]
		for i in page_spells.size():
			var id=page_spells[i]
			var line=Vector2(x,299+i*91)
			kite(line-Vector2(0,10),6,A,i==m.variants[school])
			txt(m.TITLES[id],line+Vector2(33,0),30,W,head)
			fit_line(m.TIPS[id],line+Vector2(34,32),1000,22,M)
			if m.COOLDOWNS.has(id):txt("Recharge   %d s"%m.COOLDOWNS[id],line+Vector2(1036,0),18,A,bold,2)
		var hints=[
			"In a host: %s punches, %s grabs, %s throws, %s detonates and %s returns."%[binding("cast"),binding("lift"),binding("push"),binding("heavy"),binding("flight")],
			"Raise your shield before casting Matter Shift to repair nearby buildings.",
			"Cast a storm over a vortex. Repel to launch the orbiting debris.",
			"Call down a storm near a vortex to electrify its orbit.",
			"Fly during Distortion or Reality Rewrite to leave a trail of scarlet light.",
			"While awakened, hold %s in flight to tear through the city. Hold %s at a wall to rip out a slab."%[binding("boost"),binding("lift")]]
		if !g.invisible:fit_line(hints[school],Vector2(x+32,927),1010,22,A)
	if g.gamepad:
		hints(Vector2(x+32,996),22,A,[g.pad.map.wheel,"  opens the wheel.   ",JOY_BUTTON_A,"  equips.   ",JOY_BUTTON_B,"  cancels.   ",g.pad.map.special,"  casts."])
		return
	var help="%s opens the wheel. Click to equip, then %s to cast. Use a school's shortcut to quick cast."%[binding("wheel"),binding("special")]
	fit_line(help,Vector2(x+32,996),1020,22,A)

func force_icon(slot:int,at:Vector2,k:float,tint:Color):
	var x:=Vector2.RIGHT*k
	var y:=Vector2.DOWN*k
	var w:=2.8*k
	match slot:
		0:
			arc(at,14.*k,tint,w)
			draw_circle(at,3.*k,tint)
			for i in 4:
				var d:=x.rotated(i*PI*.5)
				rule(at+d*9.,at+d*23.,tint,w)
		1:
			for side in [-1,1]:
				var line:=PackedVector2Array()
				for j in 17:line.append(at+x*(j-8)*2.8+y*side*12.*sin(PI*j/16.))
				draw_polyline(line,tint,w,true)
			arc(at,6.*k,tint,w)
			rule(at-17.*x+18.*y,at+17.*x-18.*y,tint,w)
		2:
			arc(at,19.*k,tint,w,0.,PI*1.62)
			draw_circle(at,7.*k,tint)
			draw_circle(at+19.*x,5.*k,tint)
		3:
			for j in [-1,0,1]:
				var p:Vector2=at+j*14.*x
				rule(p+5.*x-18.*y,p-4.*x,tint,w)
				rule(p-4.*x,p+4.*x,tint,w)
				rule(p+4.*x,p-5.*x+18.*y,tint,w)
		4:
			for j in [-1,0,1]:
				var p:Vector2=at+j*14.*x
				rule(p+18.*y,p-(20.-absf(j)*12.)*y,tint,8.*k)
			rule(at-20.*x+14.*y,at+22.*x-11.*y,CYAN,w)
		5:
			for i in 8:
				var d:=x.rotated(i*PI*.25)
				rule(at+d*9.,at+d*(23. if i%2==0 else 15.),tint,w)
			arc(at,7.*k,tint,w)

const FIELD_WHITE:=Color("f3fcff")
const FIELD_ICE:=Color("8beaff")
const FIELD_SOFT:=Color("c4dcf4")
var field_light:GradientTexture2D

func _field_glow(at:Vector2,r:float,tint:Color):
	if field_light==null:
		field_light=GradientTexture2D.new()
		field_light.width=256
		field_light.height=256
		field_light.fill=GradientTexture2D.FILL_RADIAL
		field_light.fill_from=Vector2(.5,.5)
		field_light.fill_to=Vector2(1.,.5)
		var gr:=Gradient.new()
		gr.colors=PackedColorArray([Color.WHITE,Color(Color.WHITE,.35),Color(Color.WHITE,0.)])
		gr.offsets=PackedFloat32Array([0.,.46,1.])
		field_light.gradient=gr
	draw_texture_rect(field_light,Rect2(at-Vector2.ONE*r,Vector2.ONE*r*2.),false,tint)

func _field_crest(at:Vector2,k:float):
	_field_glow(at,93.*k,Color("168bff77"))
	var x:=Vector2.RIGHT*k
	var y:=Vector2.DOWN*k
	arc(at,43.*k,Color("76deff88"),1.5)
	arc(at,37.*k,FIELD_ICE,3.*k,.32,TAU-.32)
	draw_polyline(PackedVector2Array([at+7.*x+25.*y,at+7.*x-22.*y,at+3.*x-22.*y,at-19.*x+8.*y,at+23.*x+8.*y]),FIELD_WHITE,6.*k,true)

func _field_sector(i:int):
	var m=g.magic
	var angle:=TAU*i/6.-PI*.5
	var dir:=Vector2.from_angle(angle)
	var active:bool=pick==i
	var ink:=FIELD_WHITE if active else FIELD_SOFT
	# Separate panes leave a narrow gap on each side of the actual pick boundary.
	var edge:=444. if active else 435.
	var pane:=PackedVector2Array()
	var colors:=PackedColorArray()
	for j in 33:
		var t:=j/16.-1.
		pane.append(C+Vector2.from_angle(angle+.511*t)*edge)
		colors.append(Color("16b9ed").lerp(Color("395ee5"),absf(t)) if active else Color("1b5384e8").lerp(Color("173164df"),absf(t)))
	for j in 33:
		var t:=1.-j/16.
		pane.append(C+Vector2.from_angle(angle+.503*t)*249.)
		colors.append(Color("064795") if active else Color("051632ed"))
	draw_polygon(pane,colors)
	pane.append(pane[0])
	draw_polyline(pane,FIELD_ICE if active else Color("81ccff66"),2. if active else 1.25,true)
	if active:
		_field_glow(C+dir*441.,115.,Color("5cf6ff52"))
		arc(C,edge,FIELD_WHITE,4.,angle-.38,angle+.38)
		arc(C,239.,FIELD_ICE,4.,angle-.40,angle+.40)
		kite(C+dir*edge,7.,FIELD_WHITE,true)
	else:
		arc(C,edge,Color("96e8ff88"),2.,angle-.23,angle+.23)
	var point:=C+dir*(358. if i in [1,5] else 338.)
	var time_left:float=m.wait(m.spell(i))
	var icon:=point-Vector2(0,36)
	_field_glow(icon,70.,Color("06359b91") if active else Color("198fff50"))
	force_icon(i,icon,1.23,FIELD_WHITE if active else FIELD_ICE)
	center(m.SCHOOLS[i],point+Vector2(0,29),26,ink,bold)
	if time_left>0. or !g.gamepad:
		var label:String="%ds"%ceili(time_left) if time_left>0. else binding(g.QUICK[i])
		var half:=clampf(bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x*.5+11.,17.,67.)
		var p:=point+Vector2(0,56)
		var key:=Rect2(p-Vector2(half,14),Vector2(half*2.,28))
		draw_rect(key,Color("041630bf"))
		draw_rect(key,Color("a4e9ff88"),false,1.5,true)
		fit_line(label,p+Vector2(0,6),half*2.-6.,18,FIELD_WHITE if active else FIELD_ICE,bold,1)

func _field_center():
	var m=g.magic
	draw_circle(C,233.,Color("041127f5"),true,-1.,true)
	_field_glow(C-Vector2(0,73),225.,Color("10479468"))
	arc(C,233.,Color("7cdfff88"),1.6)
	if pick<0:
		_field_crest(C-Vector2(0,88),1.38)
		center("FORCE FIELDS",C+Vector2(0,25),34,FIELD_WHITE,letter)
		center("Choose a field",C+Vector2(0,65),24,FIELD_SOFT)
		if g.equipped>=0:
			center("EQUIPPED",C+Vector2(0,123),15,FIELD_ICE,letter)
			center(m.TITLES[m.spell(g.equipped)],C+Vector2(0,156),25,FIELD_WHITE,bold)
		return
	_field_crest(C-Vector2(0,146),.91)
	center(m.SCHOOLS[pick].to_upper(),C-Vector2(0,78),17,FIELD_ICE,letter)
	for i in 2:
		var id=m.SPELLS[pick][i]
		var selected:bool=m.variants[pick]==i
		var p:=C+Vector2(0,-32+i*55)
		var row_box:=Rect2(p-Vector2(198,24),Vector2(396,48))
		if selected:
			draw_polygon(PackedVector2Array([row_box.position,Vector2(row_box.end.x,row_box.position.y),row_box.end,Vector2(row_box.position.x,row_box.end.y)]),
				PackedColorArray([Color("167ed1"),Color("114880"),Color("0c335e"),Color("115baf")]))
			draw_rect(row_box,Color("7ceaffbb"),false,1.5,true)
			kite(p-Vector2(175,0),6.,FIELD_WHITE,true)
		else:
			draw_rect(row_box,Color("6091c521"))
			kite(p-Vector2(175,0),5.,Color("8aa9cb"))
		fit_line(m.TITLES[id],p+Vector2(-156,9),247,25,FIELD_WHITE if selected else FIELD_SOFT,bold)
		var left:float=m.wait(id)
		txt("READY" if left<=0. else "%ds"%ceili(left),p+Vector2(178,7),18,FIELD_ICE if left<=0. else FIELD_WHITE,bold,2)
	var id=m.spell(pick)
	var tip=m.TIPS[id]
	if id=="orbit" and !g.sue.orbit.is_empty():tip="Cast again to launch the orbiting objects."
	var lines=wrap_tip(tip)
	for i in lines.size():fit_line(lines[i],C+Vector2(0,91+i*27),385-i*25,22,FIELD_SOFT,regular,1)
	var wait_time:float=m.wait(id)
	var status:String="Ready" if wait_time<=0. else "Recharging   %ds"%ceili(wait_time)
	center(status,C+Vector2(0,178),20,FIELD_ICE,bold)

func force_wheel(full):
	draw_rect(full,Color("020a21bd"))
	_field_glow(C,630.,Color("196afa70"))
	draw_circle(C,449.,Color("010c2099"))
	arc(C,455.,Color("94dcff60"),1.2)
	_field_center()
	for i in 6:_field_sector(i)
	var foot:=C+Vector2(0,500)
	draw_rect(Rect2(foot-Vector2(459,31),Vector2(918,48)),Color("030e24c9"))
	if g.gamepad:
		hints(foot,21,FIELD_WHITE,[g.pad.map.previous," ",g.pad.map.next,"   Browse        ",JOY_BUTTON_A,"   Equip        ",JOY_BUTTON_B,"   Cancel        ",g.pad.map.special,"   Cast"],1,bold)
	else:
		var keys:=["Scroll","Click","Esc",binding("special")]
		for i in 4:
			var pos:=foot+Vector2((i-1.5)*215.,0)
			fit_line(keys[i],pos-Vector2(6,0),102,20,FIELD_ICE,bold,2)
			txt(["Browse","Equip","Cancel","Cast"][i],pos+Vector2(6,0),21,FIELD_WHITE)
			if i<3:rule(pos+Vector2(108,-18),pos+Vector2(108,4),Color("76c8ff66"))

func draw_wheel(full):
	if g.invisible:
		force_wheel(full)
		return
	var m=g.magic
	var pulse=.5+.5*sin(g.seconds*3.4)
	var gold=Color("e4ae83")
	var soft=Color("f2d2b9")
	draw_rect(full,Color(.024,.012,.048,.63))
	draw_circle(C,434.,Color("0c0511cc"))
	draw_circle(C,239.,Color("090711d2"))
	arc(C,437,Color(gold,.54),1.3)
	arc(C,423,Color(gold,.33),1.)
	arc(C,245,Color(gold,.5),1.)
	arc(C,238,Color(gold,.42),1.)
	for j in 72:
		var dir=Vector2.UP.rotated(TAU*j/72.)
		rule(C+dir*426.,C+dir*(433. if j%3==0 else 429.),Color(gold,.52),1.)
	for j in 6:
		var dir=Vector2.UP.rotated(TAU*j/6.+g.seconds*.12)
		star(C+dir*437.,4.+pulse*2.,gold)
	for i in 6:
		var a=TAU*i/6.-PI*.5
		var dir=Vector2.from_angle(a)
		var split=Vector2.from_angle(a-PI/6.)
		var on=i==pick
		# Give the longer upper captions room to clear the inner rim.
		var pos=C+dir*(355. if i in [1,5] else 335.)-Vector2(0,8)
		var tint=W if on else soft
		rule(C+split*251.,C+split*416.,Color(gold,.41))
		kite(C+split*421.,5.,gold)
		kite(C+split*249.,3.,gold,true)
		if on:
			var sector=PackedVector2Array()
			for j in 25:sector.append(C+Vector2.from_angle(a-PI/6.+j*PI/72.)*421.)
			for j in range(24,-1,-1):sector.append(C+Vector2.from_angle(a-PI/6.+j*PI/72.)*246.)
			draw_colored_polygon(sector,Color(.55,.035,.133,.54))
			arc(C,421.,RED,4.,a-.492,a+.492)
			arc(C,246.,Color(gold,.8),2.,a-.45,a+.45)
			draw_circle(pos,48.+pulse*3.,Color(RED,.09+.09*pulse),true,-1.,true)
			for side in [-1.,1.]:
				var start=g.seconds*.56+side*PI*.5
				arc(pos,44.,Color(gold,.85),1.35,start,start+2.12)
				star(pos+Vector2.from_angle(start)*44.,4.,W)
		marks.draw(marks.SCHOOLS[i],pos,33.+pulse*1.4 if on else 29.,tint)
		center(m.SCHOOLS[i],pos+Vector2(0,72),28 if on else 25,tint,head)
		if !g.gamepad or g.pad.map[g.QUICK[i]]>=0:center(binding(g.QUICK[i]),pos-Vector2(0,51),18,gold,bold)
	if wheel_axis.length()>.08:
		var dir=wheel_axis.normalized()
		kite(C+dir*242.,10.,gold,true)
		kite(C+dir*242.,5.,DK,true)
	if pick<0:
		marks.draw("wheel",C-Vector2(0,99),36.,gold)
		center("Chaos magic",C-Vector2(0,17),47,W,head)
		center("Point to a school",C+Vector2(0,38),23,M)
		if g.gamepad:hints(C+Vector2(0,72),21,M,[g.pad.map.previous," ",g.pad.map.next,"  to choose a spell"],1)
		else:center("Scroll to choose a spell",C+Vector2(0,72),21,M)
		if g.equipped>=0:
			center("EQUIPPED",C+Vector2(0,119),14,gold,letter)
			var saved=g.wheel_saved if g.wheel_saved.size()==6 else m.variants
			var slot=m.SPELLS[g.equipped][saved[g.equipped]]
			fit_line(m.TITLES[slot],C+Vector2(0,152),300,24,W,head,1)
		elif g.gamepad:hints(C+Vector2(0,137),20,gold,[JOY_BUTTON_A,"  to equip"],1,bold)
		else:center("Click to equip",C+Vector2(0,137),20,gold,bold)
	else:
		var school_spells=m.SPELLS[pick]
		var selected=m.spell(pick)
		var y=-42.-(school_spells.size()-1)*15.5
		var tag="SPELL   %02d / %02d"%[m.variants[pick]+1,school_spells.size()]
		center(tag,C+Vector2(1,y-42),16,gold,letter)
		for i in school_spells.size():
			var id=school_spells[i]
			var active=id==selected
			var p=C+Vector2(0,y+31.*i)
			if active:
				draw_texture_rect(inset,Rect2(p-Vector2(169,27),Vector2(338,38)),false)
				for s in [-1.,1.]:kite(p+Vector2(s*171,-8),4.,gold,true)
			var left=m.wait(id)
			fit_line(m.TITLES[id]+("   Active" if m.spent(id) else "" if left<=0. else "   %ds"%ceili(left)),p,322,27 if active else 21,Color(M,.62) if left>0. or m.spent(id) else (W if active else M),head if active else regular,1)
		var lines=wrap_tip(m.TIPS[selected])
		for j in lines.size():
			fit_line(lines[j],C+Vector2(0,100+j*25),369-j*24,20,soft,regular,1)
		if g.gamepad:hints(C+Vector2(0,178),20,gold,[JOY_BUTTON_A,"  to equip"],1,bold)
		else:center("Click to equip",C+Vector2(0,178),20,gold,bold)
	if g.gamepad:
		hints(C+Vector2(0,501),21,W,[g.pad.map.previous," ",g.pad.map.next,"   Browse        ",JOY_BUTTON_A,"   Equip        ",JOY_BUTTON_B,"   Cancel        ",g.pad.map.special,"   Cast after equipping"],1,bold)
		return
	var help="Scroll   Browse        Click or Enter   Equip        Esc   Cancel        %s   Cast after equipping"%binding("special")
	center(help,C+Vector2(0,501),21,W,bold)

func wrap_tip(s:String)->Array:
	if regular.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x<=369.:return [s]
	var mid=int(s.length()*.55)
	var split=s.rfind(" ",mid)
	if split<=0:return [s]
	return [s.left(split),s.substr(split+1)]
