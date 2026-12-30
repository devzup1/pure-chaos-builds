extends RefCounted
## The controller: what its buttons are called, what each of them does, and how it feels in the hand.
const PULL_LEFT:=100+JOY_AXIS_TRIGGER_LEFT # the triggers are axes. Here they count as two more buttons
const PULL_RIGHT:=100+JOY_AXIS_TRIGGER_RIGHT
const NONE:=-1
const START:={"cast":PULL_RIGHT,"heavy":JOY_BUTTON_DPAD_UP,"shield":JOY_BUTTON_RIGHT_SHOULDER,"lift":PULL_LEFT,"push":JOY_BUTTON_X,"blink":JOY_BUTTON_DPAD_DOWN,
	"flight":JOY_BUTTON_Y,"ascend":JOY_BUTTON_A,"descend":JOY_BUTTON_B,"boost":JOY_BUTTON_LEFT_STICK,"walk":JOY_BUTTON_LEFT_STICK,"wheel":JOY_BUTTON_LEFT_SHOULDER,
	"special":JOY_BUTTON_DPAD_RIGHT,"previous":JOY_BUTTON_DPAD_LEFT,"next":JOY_BUTTON_DPAD_RIGHT,"camera":JOY_BUTTON_RIGHT_STICK,"freelook":JOY_BUTTON_RIGHT_STICK,
	"hud":JOY_BUTTON_BACK,"clock":NONE,
	"quick_1":NONE,"quick_2":NONE,"quick_3":NONE,"quick_4":NONE,"quick_5":NONE,"quick_6":NONE,"pause":JOY_BUTTON_START}
## One button does both of a pair: a tap is the first, holding it the second.
const PAIRS:={"walk":"boost","freelook":"camera"}
const XBOX:={JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",JOY_BUTTON_BACK:"View",JOY_BUTTON_START:"Menu",JOY_BUTTON_LEFT_STICK:"LS",JOY_BUTTON_RIGHT_STICK:"RS",
	JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB",PULL_LEFT:"LT",PULL_RIGHT:"RT",JOY_BUTTON_MISC1:"Share"}
const SONY:={JOY_BUTTON_A:"✕",JOY_BUTTON_B:"○",JOY_BUTTON_X:"□",JOY_BUTTON_Y:"△",JOY_BUTTON_BACK:"Create",JOY_BUTTON_START:"Options",JOY_BUTTON_LEFT_STICK:"L3",JOY_BUTTON_RIGHT_STICK:"R3",
	JOY_BUTTON_LEFT_SHOULDER:"L1",JOY_BUTTON_RIGHT_SHOULDER:"R1",PULL_LEFT:"L2",PULL_RIGHT:"R2",JOY_BUTTON_MISC1:"Mute",JOY_BUTTON_TOUCHPAD:"Touchpad"}
const BOTH:={NONE:"None",JOY_BUTTON_DPAD_UP:"D-pad up",JOY_BUTTON_DPAD_DOWN:"D-pad down",JOY_BUTTON_DPAD_LEFT:"D-pad left",JOY_BUTTON_DPAD_RIGHT:"D-pad right",
	JOY_BUTTON_PADDLE1:"Paddle 1",JOY_BUTTON_PADDLE2:"Paddle 2",JOY_BUTTON_PADDLE3:"Paddle 3",JOY_BUTTON_PADDLE4:"Paddle 4"}
const PROPS:=["icons","look","curve","invert","dead","pull","rumble","swap"]
const TINT:={JOY_BUTTON_A:[Color("7ddc86"),Color("8db7ff")],JOY_BUTTON_B:[Color("ff8076"),Color("ff8a84")],JOY_BUTTON_X:[Color("7db4ff"),Color("f3a0dc")],JOY_BUTTON_Y:[Color("ffd86b"),Color("7fe0c4")]}
var g
var id:=0              # the controller last touched
var map:=START.duplicate()
var icons:=0           # by itself, PlayStation, Xbox
var sony:=false
var look:=1.
var curve:=0
var invert:=false
var dead:=.19
var pull:=.35
var rumble:=.7
var swap:=false
var _beat:=0
var _box:=StyleBoxFlat.new()

func setup(game):
	g=game
	for p in PROPS:
		var was=g.sensitivity if p=="look" else g.invert if p=="invert" else get(p) # both once had one setting for mouse and stick
		set(p,g.config.get_value("controller",p,was))
	for a in START:map[a]=g.config.get_value("controller","button_"+a,START[a])
	Input.joy_connection_changed.connect(_plugged) # not a lambda: Input outlives the scripts, and the engine crashed on quitting
	refresh()

func _plugged(_device:int,_there:bool):refresh()

func save():
	for p in PROPS:g.config.set_value("controller",p,get(p))
	for a in map:g.config.set_value("controller","button_"+a,map[a])

## Sony by its maker's number, else by name. A driver or launcher may pass it off as an Xbox controller; the setting is for that.
static func made_by_sony(name_:String,guid:String,info:Dictionary)->bool:
	if str(info.get("vendor_id","")).to_lower() in ["1356","054c","0x054c"] or guid.substr(8,4)=="4c05":return true
	var s:=(name_+" "+str(info.get("raw_name",""))).to_lower()
	for word in ["dualsense","dualshock","playstation","ps5","ps4","ps3","sony"]:
		if word in s:return true
	return false

func refresh():
	sony=icons==1
	if icons:return
	for i in Input.get_connected_joypads():
		sony=sony or made_by_sony(Input.get_joy_name(i),Input.get_joy_guid(i),Input.get_joy_info(i))

func touched(device:int):
	if device==id:return
	id=device
	refresh()

func title(code:int)->String:
	return BOTH.get(code,(SONY if sony else XBOX).get(code,"Button %d"%code))

## The stick that moves her, or the one that looks
func stick_name(looks:bool)->String:return "right stick" if looks!=swap else "left stick"

func binding(action:String)->String:return title(map.get(action,NONE))

## Which button an event presses or lets go, or -2 for none.
func code(e:InputEvent)->int:
	if e is InputEventJoypadButton:return e.button_index
	return e.get_meta("pad",-2)

func shared(action:String)->bool:return PAIRS.has(action) and map[action]==map[PAIRS[action]]

func down(c:int)->bool:
	return Input.get_joy_axis(id,c-100)>pull-.15 if c>=100 else c>=0 and Input.is_joy_button_pressed(id,c)

func event(c:int)->InputEvent:
	var e:InputEvent
	if c>=100:
		e=InputEventJoypadMotion.new()
		e.axis=c-100
		e.axis_value=1.
	else:
		e=InputEventJoypadButton.new()
		e.button_index=c
	e.device=-1
	return e

## Gives an action a button. Whatever had that button takes the old one; browsing spells may share any.
func assign(action:String,c:int):
	var old:int=map[action]
	if old==c:return
	map[action]=c
	for pair in PAIRS:
		if PAIRS[pair]==action and map[pair]==old:map[pair]=c
	if action in ["next","previous"]:return
	var free:=NONE if old==JOY_BUTTON_START else old
	for a in map:
		if a!=action and map[a]==old and !a in ["next","previous"]:free=NONE
	for a in map:
		if a!=action and map[a]==c and !a in ["next","previous"] and PAIRS.get(a)!=action and PAIRS.get(action)!=a:map[a]=free

func reset():map=START.duplicate()

func stick(right:bool)->Vector2:
	if swap:right=!right
	var v:=Vector2(Input.get_joy_axis(id,JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X),Input.get_joy_axis(id,JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y))
	if v.length()<dead:return Vector2.ZERO
	return v.normalized()*clampf((v.length()-dead)/(1.-dead),0.,1.)

## Turn of the view for this moment, in shares of the full speed.
func aim()->Vector2:
	var v:=stick(true)
	v*=pow(v.length(),[0.,.6,1.4][curve])*look
	return Vector2(v.x,-v.y if invert else v.y)

## Impacts shake the hand as they shake the picture. A blow to her and a spell being charged can be felt as well.
func feel():
	_beat+=1
	if _beat%3 or rumble<=0. or !g.gamepad or g.page!="play":return
	var heavy:=clampf(g.fx.kick*1.5,0.,1.)
	var light:=clampf(g.fx.kick*.7+g.pain*.8+(.12+.28*g.magic.charge if g.magic.charging else 0.),0.,1.)
	if heavy+light>.05:Input.start_joy_vibration(id,light*rumble,heavy*rumble,.1)

## How wide a button is drawn
func wide(ui,c:int,h:float)->float:
	if c in TINT or c in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:return h
	return maxf(h*1.3,ui.bold.get_string_size(title(c),HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(h*.62)).x+h*.55)

func draw(ui,c:int,at:Vector2,h:float,tone:=Color("f4ead9")):
	var pen:CanvasItem=ui.pen
	var r:=h*.5
	var ink:=Color("17111f")
	if c in TINT:
		var col:Color=TINT[c][int(sony)]
		pen.draw_circle(at,r,ink,true,-1.,true)
		pen.draw_arc(at,r-.6,0.,TAU,40,Color(tone,.55),1.2,true)
		var w:=maxf(1.6,h*.085)
		if !sony:
			var px:=roundi(h*.68)
			pen.draw_string(ui.bold,at+Vector2(-ui.bold.get_string_size(XBOX[c],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,px*.36),XBOX[c],HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)
		elif c==JOY_BUTTON_A:
			for s in [-1.,1.]:pen.draw_line(at+Vector2(-s,-1.)*r*.4,at+Vector2(s,1.)*r*.4,col,w,true)
		elif c==JOY_BUTTON_B:pen.draw_arc(at,r*.47,0.,TAU,32,col,w,true)
		elif c==JOY_BUTTON_X:pen.draw_polyline(PackedVector2Array([at+Vector2(-.4,-.4)*r,at+Vector2(.4,-.4)*r,at+Vector2(.4,.4)*r,at+Vector2(-.4,.4)*r,at+Vector2(-.4,-.47)*r]),col,w,true)
		else:pen.draw_polyline(PackedVector2Array([at+Vector2(0.,-.52)*r,at+Vector2(.5,.33)*r,at+Vector2(-.5,.33)*r,at+Vector2(0.,-.52)*r,at+Vector2(.1,-.35)*r]),col,w,true)
		return
	var way:Vector2={JOY_BUTTON_DPAD_UP:Vector2.UP,JOY_BUTTON_DPAD_DOWN:Vector2.DOWN,JOY_BUTTON_DPAD_LEFT:Vector2.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2.RIGHT}.get(c,Vector2.ZERO)
	if way:
		var q:=r*.34 # half as wide as an arm
		var side:=Vector2(-way.y,way.x)
		var cross:=PackedVector2Array()
		for d:Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
			var n:=Vector2(-d.y,d.x)
			cross.append_array([at+(d-n)*q,at+d*r*.98-n*q,at+d*r*.98+n*q])
		pen.draw_colored_polygon(cross,ink)
		pen.draw_colored_polygon(PackedVector2Array([at+way*r*.08,at+way*q+side*q,at+way*r*.98+side*q,at+way*r*.98-side*q,at+way*q-side*q]),tone)
		cross.append(cross[0])
		pen.draw_polyline(cross,Color(tone,.55),1.2,true)
		return
	var s:=title(c)
	var px:=roundi(h*.62)
	var w:=wide(ui,c,h)
	_box.bg_color=ink
	_box.border_color=Color(tone,.55)
	_box.set_border_width_all(1)
	_box.set_corner_radius_all(roundi(h*.28))
	if c>=100: # a trigger is rounder at the top
		_box.corner_radius_top_left=roundi(h*.5)
		_box.corner_radius_top_right=roundi(h*.5)
	pen.draw_style_box(_box,Rect2(at-Vector2(w,h)*.5,Vector2(w,h)))
	pen.draw_string(ui.bold,at+Vector2(-ui.bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,px*.36),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tone)
