extends RefCounted

# Listen to actual game state. Merely tapping a key on a blocked cast or
# closing the wheel never credits a completed lesson.
const ACTIONS=["move","cast","heavy","shield","push","lift","blink","flight","wheel"]
const HEADINGS=["Explore Starlake","Chaos bolts","Charged blast","Scarlet shield","Mass levitation","Telekinesis","Blink","Take flight","Schools of magic"]
const FLAG="tutorial_seen"
var u
var active=false
var step=0
var age=0.
var earned=0.
var point=Vector3.ZERO
var casts=0
var held=false
var card

func setup(ui):
	u=ui
	card=u.ramp([Color("0d0714ef"),Color("170b19e3"),Color("160919cd"),Color("17071700")],[0.,.58,.83,1.])

func start(manual=false):
	var g=u.g
	if !manual:
		if g.testing or g.config.get_value("onboarding",FLAG,false):return
	# Mark on entry so even closing the app mid-lesson doesn't start it
	# over next time. A full replay remains available from the pause menu.
	g.config.set_value("onboarding",FLAG,true)
	g.save()
	active=true
	step=0
	prepare()

func prepare():
	point=u.g.body.position
	casts=u.g.magic.spell_count
	age=0.
	earned=0.
	held=false

func action()->String:
	return ACTIONS[step] if active and step<ACTIONS.size() else ""

func skip():
	active=false
	u.g.notice("Tutorial skipped",1.4)

func input(e)->bool:
	if !active or u.g.wheel:return false
	if e is InputEventKey and e.pressed and !e.echo and e.physical_keycode==KEY_ENTER and !u.g.keys.values().has(KEY_ENTER):
		skip()
		return true
	return false

func tick(dt):
	if !active or u.g.page!="play":return
	var g=u.g
	var m=g.magic
	if g.wheel or m.cinema>0.:return
	age+=dt
	if step==ACTIONS.size():
		if age>=4.:active=false
		return
	if earned>0.:
		earned+=dt
		if earned>.57:
			step+=1
			prepare()
		return
	if m.host and action()!="wheel":return
	var done=false
	match action():
		"move":done=Vector2(g.body.position.x-point.x,g.body.position.z-point.z).length_squared()>4.
		"cast":done=m.cast==0
		"heavy":
			if m.cast==1 and m.charging and m.charge>=1.:held=true
			done=held and m.cast==1 and !m.charging
		"shield":done=m.guardian
		"push":done=m.field>0.
		"lift":
			if m.grab!=null or m.slab:held=true
			done=held and m.grab==null and !m.slab
		"blink":done=g.dash_time>0.
		"flight":done=g.flying
		"wheel":done=m.spell_count>casts
	if done:
		earned=.001
		g.sound.ui("ui_tick",.45,1.06+.035*step)

func message():
	var g=u.g
	var key=u.binding(action()) if action()!="move" else ""
	match action():
		"move":
			var move="the "+g.pad.stick_name(false) if g.gamepad else "%s %s %s %s"%[u.keycap("forward"),u.keycap("left"),u.keycap("back"),u.keycap("right")]
			return ["Move with "+move+".","Tap %s to walk. Hold %s to sprint."%[u.binding("walk"),u.binding("boost")]]
		"cast":return ["Aim down the street and fire with "+key+".","Hold it for a continuous stream."]
		"heavy":
			if held:return ["Release %s to fire."%key,"Aim at a wall to open a path."]
			return ["Hold %s until the ring fills."%key,"Release to blast through a wall."]
		"shield":return ["Press %s to protect yourself."%key,"It holds for five seconds, then rests for ten."]
		"push":return ["Hold %s to lift everything nearby."%key,"A quick tap repels it instead."]
		"lift":
			if held:return ["Aim and release %s to throw."%key,"Press %s before throwing to arm it."%u.binding("heavy")]
			return ["Aim at a vehicle or prop and hold %s."%key,"Try a parked car or streetlight."]
		"blink":return ["Face open space and tap %s to blink."%key,"Hold to phase. Both recharge in %d seconds."%g.magic.BLINK_REST]
		"flight":return ["Press %s to take flight."%key,"Rise with %s. Dive with %s."%[u.binding("ascend"),u.binding("descend")]]
		"wheel":
			if g.equipped>=0:
				return ["Aim and press %s to cast."%u.binding("special"),"Your spell stays equipped. Use %s to change it."%key]
			return ["Tap %s and point to a school."%key,"Use the D-pad to browse. Press %s to equip."%g.pad.title(JOY_BUTTON_A) if g.gamepad else "Scroll to browse. Click to equip a spell."]
	return []

func draw():
	if !active:return
	var g=u.g
	var done=step==ACTIONS.size()
	var host=g.magic.host!=null and !done
	var t=smoothstep(0.,.28,age)
	var p=Vector2(59.-14.*(1.-t),197.)
	var box=Rect2(p,Vector2(598,192 if !done else 147))
	u.draw_texture_rect(card,box,false)
	var tint=Color("ffe5b2") if earned>0. or done else u.RED
	u.rule(p,p+Vector2(0,box.size.y),tint,2.5)
	var tag="TUTORIAL     %02d / %02d"%[mini(step+1,ACTIONS.size()),ACTIONS.size()]
	u.txt(tag,p+Vector2(24,29),15,u.A,u.bold)
	for j in ACTIONS.size():
		var a=p+Vector2(224+j*26,23)
		var clear=j<step or (j==step and earned>0.)
		u.rule(a,a+Vector2(20,0),u.A if clear else (u.RED if j==step else Color(u.M,.26)),2.6)
	var symbol="awakening" if done else ("exit" if host else action())
	u.marks.draw(symbol,p+Vector2(42,65),17,tint)
	var title="Tutorial complete" if done else ("Return to Wanda" if host else HEADINGS[step])
	u.txt(title,p+Vector2(73,76),31,u.W,u.head)
	if done:
		u.txt("Find more spells in the Power guide.",p+Vector2(24,118),23,u.M)
		return
	var lines=["Press %s to leave your host."%u.binding("flight"),"Your lesson will continue."] if host else message()
	for i in 2:
		u.fit_line(lines[i],p+Vector2(24,111+i*30),472,22,u.W if i==0 else u.M)
	var skip_label=g.pad.title(JOY_BUTTON_START)+"    /    Skip tutorial" if g.gamepad else ("Esc    /    Skip tutorial" if g.keys.values().has(KEY_ENTER) else "Enter    /    Skip tutorial")
	if earned>0.:skip_label="Complete"
	u.txt(skip_label,p+Vector2(24,174),16,u.A,u.bold)
