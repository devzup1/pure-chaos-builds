extends RefCounted
## The sixth rune can bring Doom to the city. The same target, camera and
## retry interfaces used by Hulk let the normal spells interact with him.
const FULL:=preload("res://gravemaw.gd").FULL*2.56
const CORE:=Vector3(0.,1.48,0.)
const GREEN:=Color("39ff76")
const MINT:=Color("afffcf")
const RED:=Color("ff133a")
const FLAT:=Vector3(1.,0.,1.)
const INTRO:=19.4+Scenes.OPENING
const RISE:=12.9
const WARNING:=6.
const IMPACT:=10.2
const ESCAPE:=15.
const PYLON=preload("res://assets/doom_pylon.res")
const END:=10.6
const TOWER_HP:=preload("res://gravemaw.gd").FULL*.65
const TITLE=preload("res://assets/doom_doom.res")
const DOCTOR=preload("res://assets/doom_doctor.res")
const DEFEATED=preload("res://assets/doom_def.res")
const Rig=preload("res://doom_rig.gd")
const Scenes=preload("res://doom_scenes.gd")
const Attacks=preload("res://doom_attacks.gd")
var recoil=preload("res://doom_recoil.gd").new()
var g
var unit
var rig
var banner=null
var wall=null
var scenes
var attacks
var on:=false
var scene:=""
var time:=0.
var life:=FULL
var shown:=1.
var phase:=1
var locked:=false
var tower_hp:=TOWER_HP
var tower_base:=Vector3.ZERO
var base:=Vector3.ZERO
var front:=Vector3.BACK
var right:=Vector3.RIGHT
var facing:=0.
var turn_speed:=0.
var refuge:=Vector3(750.,90.,0.)
var velocity:=Vector3.ZERO
var expired:=false
var destroyed:=false
var burnt:=false
var escape_start:=Vector3.ZERO
var demolition:=[]
var clock:=0.
var cooldown:=0.
var repulse:=0.
var age:=0.
var last_hit:=-1.
var final_used:=false
var escape_time:=0.
var rng:=RandomNumberGenerator.new()
var fx
var sound
var allies:=[]
var checkpoint:=false
var stuck:=0.
var fury:=0. # how high the fire around him burns above its usual height
var coast:=Vector3.ZERO # how fast a scene moves the hero, for her flying pose
var hull:PhysicsShapeQueryParameters3D

func setup(game):
	g=game
	fx=g.fx
	sound=g.sound
	rng.randomize()
	scenes=Scenes.new()
	attacks=Attacks.new()

func _build():
	unit=g.pop.Citizen.new()
	unit.name="DoctorDoom"
	unit.kind="boss"
	unit.height=CORE.y
	unit.radius=1.1
	unit.set_meta("kind","boss")
	unit.set_meta("hostile",false)
	g.pop.add_child(unit)
	g.pop.targets.append(unit)
	rig=Rig.new()
	unit.add_child(rig)
	rig.build(g.pop,g.city._shards.mesh)

func core()->Vector3:return unit.position+CORE

func pillar()->Vector3:return tower_base+Vector3.UP*rig.height*.5
func fighting()->bool:return on and scene==""
func busy()->bool:return on and scene!=""
func escaping()->bool:return fighting() and escape_time>0.
func filming()->bool:return busy()
func pace()->float:return 1.
func music()->bool:return on and (scene!="arrive" or time>3.5) and (scene!="end" or time<8.2)
func beaming()->bool:
	return (scene=="end" and time>=.3 and time<3.95) or (scene=="rise" and time>=5. and time<7.95)
## The hero lets go of his hold through these, whichever boss has her.
func _let_go(push:Vector3):
	attacks.grab.held=false
	g.caught=false
	g.hero.bind(false)
	if push!=Vector3.ZERO:g.knock(push)
func watch()->float:return atan2(attacks.grab.way.x,attacks.grab.way.z)+.95
func hero_cast()->Array:
	if scene=="rise":
		return [12,remap(time,5.,6.69,0.,.31) if time<6.69 else remap(time,6.69,7.95,.31,1.)]
	# winds up, fires as the beam starts, holds it, then lowers her hands
	return [g.hero.FINISHER,remap(time,.3,1.34,0.,.46) if time<1.34 else remap(time,1.34,3.15,.46,.8) if time<3.15 else remap(time,3.15,3.95,.8,1.)]
func film(cam:Camera3D):scenes.film(self,cam)

func hide():
	recoil.reset()
	_far(false)
	if on:
		g.magic.doom_awake=false
		g.magic.awake=0.
		g.magic.blast_factor=1.
		g.hero.visible=true
		g.magic.cinema=0.
		g.city.stage=Vector3.INF
	on=false
	coast=Vector3.ZERO
	g.lighting.clear=0.
	g.hero.bind(false)
	locked=false
	scene=""
	escape_time=0.
	if !unit:return
	unit.visible=false
	unit.world_hold=9
	unit.hostile=false
	unit.set_meta("hostile",false)
	for node in [rig.tower,rig.gate,rig.shield,rig.district]:node.visible=false
	rig.heat(0.)
	attacks.clear(self)
	allies.clear()

## In a scene the whole city is drawn, however far off the lens is.
func _far(on_:bool):
	g.city.far_sight(on_)
	g.camera.far=4200. if on_ else 1250.

func _reset():
	recoil.reset()
	on=true
	age=0.
	last_hit=-1.
	life=FULL
	shown=1.
	tower_hp=TOWER_HP
	phase=1
	final_used=false
	fury=0.
	scenes.bomb=-1.
	expired=false
	escape_time=0.
	repulse=0.
	velocity=Vector3.ZERO
	demolition.clear()
	base=Vector3(0.,0.,39.)
	tower_base=Vector3.ZERO
	right=front.cross(Vector3.UP)
	rig.tower.position=tower_base
	var tallest:=0.
	for structure in g.city.buildings:tallest=maxf(tallest,structure.bounds.end.y)
	rig.fit_pylon(tallest)
	rig.spark(1.)
	rig.heat(0.)
	attacks.clear(self)

func arrive():
	if on:return
	if !unit:_build()
	checkpoint=false
	_reset()
	_cut("arrive",INTRO)
	g.wanted.stand_down()
	g.wanted.shells.clear()
	g.hero.visible=false
	g.body.position=base+front*26.
	unit.position=base-front*1.5
	unit.rotation.y=g.pop._yaw(front)
	unit.visible=false
	rig.tower.visible=false
	rig.play("march",0.)
	for i:int in g.wanted._officers.size():
		var officer=g.wanted._officers[i]
		var at:=base+front*(10.+float(i/7)*2.)+right*(float(i%7)-3.)*1.4
		var police:=i<14
		g.wanted.enlist(officer,at,"police" if police else "army","pistol" if police else "rifle")
		officer.heading=-front
		officer.rotation.y=g.pop._yaw(-front)
		officer.raised=1.
		officer.pitch=.17
		allies.append(officer)

func _cut(name:String,duration:float):
	recoil.reset()
	scene=name
	coast=Vector3.ZERO
	g.hero.bind(false)
	time=0.
	clock=0.
	unit.world_hold=9
	unit.hostile=false
	unit.set_meta("hostile",false)
	g.magic.unhost()
	g.magic.cancel_hold()
	if g.wheel:g._close_wheel(false)
	g.steady()
	g.hero.reset_after_fall()
	g.magic.reset_for_retry()
	g.magic.cinema_length=duration
	g.magic.cinema=duration
	g.lift_time=0.
	g.lift_here=null
	g.body.velocity=Vector3.ZERO
	g.camera_cut=true
	g.city.stage=base
	g.magic.cast=-1
	g.note_time=0.
	attacks.clear(self)


func _place(at:Vector3,look:Vector3):
	g.body.position=at
	g.hero.global_position=at
	g.body.velocity=Vector3.ZERO
	g.flying=true
	g.flight_time=1.
	g.coasting=false
	g.face((look-at).normalized())
	g.camera_cut=true

func _empower():
	g.magic.doom_awake=true
	g.magic.awake=22.
	g.magic.blast_factor=1.65
	g.magic.recharge.clear()

func _enter():
	scene=""
	time=0.
	clock=0.
	cooldown=1.6
	g.city.stage=Vector3.INF
	g.magic.cinema=0.
	g.hero.visible=true
	g.hero.settle()
	g.hero.reset_after_fall()
	g.safe=1.5
	unit.visible=true
	unit.world_hold=0
	unit.hostile=true
	unit.set_meta("hostile",true)
	locked=phase==1
	rig.shield.visible=locked
	rig.tower.visible=locked
	if !locked:_empower()
	var start:=Vector3(760.,48.,0.) if destroyed else Vector3(0.,38.,72.)
	unit.position=start+Vector3(-14.,5.,-21.)
	_place(start,Vector3(0.,38.,0.) if locked else core())
	face(start)
	unit.rotation.y=facing
	turn_speed=0.
	rig.play("hover",.11)

func retry():
	hide()
	_reset()
	if checkpoint:phase=2
	if destroyed:
		final_used=true
		life=FULL*.25
		shown=.25
	_enter()

func tick(dt:float):
	if !on:return
	fx.cold=true
	_step(dt)
	fx.cold=false

func _step(dt:float):
	rig.reset_props()
	_far(busy())
	g.lighting.clear=1. if busy() else 0. # a scene seen from afar must not vanish in the haze
	age+=dt
	time+=dt
	clock+=dt
	if busy():
		g.city.stage=base
		g.magic.cinema=maxf(.01,g.magic.cinema_length-time)
		scenes.tick(self,dt)
	elif locked and tower_hp<=0.:
		checkpoint=true
		locked=false
		phase=2
		rig.shield.visible=false
		_cut("rise",RISE)
		unit.position=Vector3(0.,47.,44.)
		unit.rotation.y=g.pop._yaw(front)
		_place(Vector3(0.,45.,57.),core())
		rig.play("stagger")
	elif life<=0.:_ending()
	elif escaping():_escape(dt)
	elif !locked and !final_used and life<=FULL*.25:
		final_used=true
		_cut("warning",WARNING)
		_empower()
		escape_start=unit.position
		rig.play("nova")
		rig.district.position=Vector3(0.,rig.height*.6,0.)
		rig.district.scale=Vector3(624.,rig.height*1.2,624.)
		rig.district.visible=true
		refuge.y=minf(239.,rig.height+24.)
		var center:Vector2=g.city.HOME.get_center()
		_place(Vector3(center.x,refuge.y,center.y),refuge)
	else:
		if locked:_shield(dt)
		if !recoil.step(self,dt):
			_hover(dt)
			attacks.step(self,dt)
		shown=move_toward(shown,tower_hp/TOWER_HP if locked else life/FULL,dt*.38)
	if !busy():scenes.smoulder(self,dt)
	rig.pose(dt)
	if scene=="arrive" and time>=6.62 and time<10.6:scenes.lift_beams(self)
	_burn(dt)

## The green fire that stands around him once he has awakened.
func _burn(dt:float):
	fury=move_toward(fury,0.,dt*.8)
	if phase<2 or !unit.visible or scene=="end" or (scene=="rise" and fury<=0.):return
	var lean_:Vector3=Vector3.UP-(velocity*.022 if fighting() else Vector3.ZERO).limit_length(1.1)
	fx.aura("doom fire",unit.position+Vector3.UP*1.1,Vector2(2.9,3.5)*(1.+.75*fury),GREEN,(.6 if fighting() else .8*minf(1.,fury*1.5))+.8*fury,lean_)
	if rng.randf()<dt*(12.+40.*fury):fx.mote(unit.position+Vector3(rng.randf_range(-.8,.8),rng.randf_range(0.,1.),rng.randf_range(-.8,.8)),Vector3(rng.randf_range(-.4,.4),rng.randf_range(1.5,4.),rng.randf_range(-.4,.4)),.08,.7,MINT)

func _hover(dt:float):
	var delta:=angle_difference(facing,unit.rotation.y)
	var decay:=exp(-dt*12.)
	var slope:=turn_speed+delta*12.
	unit.rotation.y=wrapf(facing+(delta+slope*dt)*decay,-PI,PI)
	turn_speed=(turn_speed-slope*dt*12.)*decay
	var to:Vector3=g.body.position-unit.position
	var dir:=to.normalized()
	var speed:=27. if locked else 43.
	var pursuit:=dir*clampf((to.length()-25.)*1.6,-11.,speed)
	pursuit+=dir.cross(Vector3.UP)*sin(age*.86)*10.+Vector3.UP*(3.+sin(age*1.4)*2.)
	if to.length()>65.:pursuit=dir*maxf(58.,to.length()*.68)
	if attacks.move in ["beam","charge","building"]:pursuit*=.19
	var room:=to.length()
	var rush:float=3.8
	if attacks.move=="grab":
		var hands=attacks.grab
		pursuit=Vector3.ZERO
		rush=9.
		if !hands.held and hands.swing<0. and clock<hands.COMMIT:
			hands.way=(to*FLAT).normalized() if (to*FLAT).length()>.5 else -unit.global_basis.z
			pursuit=(to-hands.way*4.4+Vector3.UP*.3).limit_length(15.)*6.
	elif room<6.: # never nose to nose: he slips back and up, whatever he is casting
		if room<.1:dir=-unit.global_basis.z
		pursuit=(Vector3.UP*.35-dir)*34.*(1.-room/6.)+pursuit*.3
	velocity=velocity.lerp(pursuit,1.-exp(-dt*rush))
	var goal:Vector3=unit.position+velocity*dt
	if locked and (goal*FLAT).length()<24.:goal+=goal.normalized()*dt*20.
	var wall:Dictionary=g.trace(core(),goal+CORE+velocity.normalized()*2.)
	if wall:
		velocity=velocity.slide(wall.normal)
		velocity.y=maxf(velocity.y,move_toward(velocity.y,32.,dt*190.)) # over the top, not along it
		goal=unit.position+velocity*dt
	goal.y=maxf(goal.y,maxf(g.city.street_y(goal.x,goal.z)+1.6,1.))
	if !g.trace(core(),goal+CORE):
		unit.position=goal
		stuck=0.
	else: # boxed in: over the top, and after half a second straight through whatever holds him
		stuck+=dt
		var over:Vector3=unit.position+Vector3.UP*dt*34.
		if stuck>.5 or !g.trace(core(),over+CORE):unit.position=over
	_clear(dt)
	face(g.magic.mana())
	var up:Vector3=g.magic.mana()-core()
	rig.lean(velocity,atan2(up.y,Vector2(up.x,up.z).length()))
	fx.mote(unit.position,Vector3.DOWN*2.,.18,.4,GREEN)
	if phase==2:
		rig.crackle(unit.position,core()+Vector3.UP,.84,age,26)
		fx.light(core(),2.6,7.,GREEN)

# Keeps his body, not only his middle, out of the masonry. If a wall has closed around him he rises out of it.
func _clear(dt:float):
	if !hull:
		hull=PhysicsShapeQueryParameters3D.new()
		hull.shape=SphereShape3D.new()
		hull.shape.radius=1.15
		hull.collision_mask=1
	var house=g.city.building_at(core().x,core().z,-.3)
	if house and core().y<house.bounds.end.y+1.2:
		unit.position.y+=dt*52.
		velocity=Vector3(velocity.x*.8,maxf(velocity.y,0.),velocity.z*.8)
		return
	hull.transform.origin=core()
	var touch:Dictionary=g.get_world_3d().direct_space_state.get_rest_info(hull)
	if !touch:return
	var normal:Vector3=touch.normal
	unit.position+=normal*minf(maxf(0.,1.15-(core()-touch.point).length()),dt*14.)
	velocity-=normal*minf(0.,velocity.dot(normal))

func face(point:Vector3):
	# Straight above or below him there is no side to turn to.
	var way:Vector3=(point-unit.position)*FLAT
	if way.length()>.2+absf(point.y-core().y)*.05:facing=g.pop._yaw(way.normalized())

func contact(a:Vector3,b:Vector3)->Vector3:
	var pts:=Geometry3D.get_closest_points_between_segments(a,b,tower_base,tower_base+Vector3.UP*rig.height)
	return pts[0] if pts[0].distance_to(pts[1])<=12. else Vector3.INF

func _shield(dt:float):
	repulse=maxf(0.,repulse-dt)
	var p:Vector3=g.body.position
	if p.y>rig.height+5. or (p*FLAT).length()>rig.RADIUS+.55:return
	var out:Vector3=(p*FLAT).normalized()
	if out.is_zero_approx():out=front
	g.body.position=out*(rig.RADIUS+1.)+Vector3.UP*p.y
	if repulse>0.:return
	repulse=.55
	fx.blast(p,9.,GREEN,1.4)
	fx.wave(p,16.,MINT,.6)
	sound.foe("lance",p,.72,.78)
	g.knock(out*38.+Vector3.UP*16.)

func blast_contact(at:Vector3,radius:float,weight:float):
	if !locked or !fighting():return
	var near:=Geometry3D.get_closest_point_to_segment(at,tower_base,tower_base+Vector3.UP*rig.height)
	if near.distance_to(at)>12.1+radius:return
	tower_hp=maxf(0.,tower_hp-(9. if weight<1. else 24.))
	fx.flash(at,3.,RED,.94)

func vulnerable()->bool:
	return fighting() and !locked and !escaping() and unit.visible and !unit.world_hold and life>(0. if final_used else FULL*.25)

# Let hover steering absorb the push without interrupting an attack or
# restarting the heavy-hit recovery window on every lightning strike.
func spell_hit(push:Vector3,damage:float):
	if !vulnerable():return
	var resist:float=recoil.current_resistance(age)
	push*=1.-resist
	if recoil.state==recoil.READY:velocity+=push
	_take_hit(push,damage*(1.-resist))

func struck(v:Vector3,heavy:=false,direct:=true):
	if !vulnerable() or (!heavy and age-last_hit<.064):return
	last_hit=age
	var damage:=clampf(v.length()*1.36,4.,76.)
	if heavy:damage*=recoil.hit(self,v,direct)
	_take_hit(v,damage)

func _take_hit(v:Vector3,damage:float):
	life=maxf(0. if final_used else FULL*.25,life-damage)
	rig.jolt(v,remap(damage,4.,76.,.22,1.))
	fx.flash(core(),1.7,RED,.82)

func safe_city()->bool:
	# Everything outside the red walls is safe: the bridge, and also the bay and the air beside it.
	var pos:Vector3=g.magic.host.position if g.magic.host else g.body.position
	return g.city.on_deck(pos.x,pos.z) or !g.city.HOME.has_point(Vector2(pos.x,pos.z))

func _escape(dt:float):
	escape_time=maxf(0.,escape_time-dt)
	if escape_time<.00001:escape_time=0.
	scenes.orb(self,lerpf(24.,scenes.BALL,smoothstep(0.,1.,1.-escape_time/ESCAPE)))
	if escape_time>0.:return
	expired=!safe_city()
	_cut("impact",IMPACT)
	_empower()
	rig.play("nova_drop")
	for structure in g.city.buildings:
		if g.city.HOME.has_point(structure.rect.get_center()):demolition.append(structure)
	demolition.sort_custom(func(p,q):return p.rect.get_center().length()>q.rect.get_center().length())

## Trees, lamps, cars and people go with it.
func burn():
	if burnt:return
	burnt=true
	g.city.burn_down()
	g.pop.clear_ruins()

## Takes the city away evenly over the seconds that are left, while something hides it.
func flatten(left:float,dt:float,within:=INF):
	var share:=minf(1.,dt/maxf(dt,left))
	burn()
	g.city.burn_on(ceili(g.city.burning.size()*share))
	level(ceili(demolition.size()*share),within)

## Takes away the next few houses, from the middle outwards, but none that reaches further out than within.
func level(count:int,within:=INF):
	for i in mini(count,demolition.size()):
		var structure=demolition[-1]
		if structure.rect.get_center().length()+structure.rect.size.length()*.5>within:return
		demolition.pop_back()
		g.city.level_structure(structure)
		var c:Vector2=structure.rect.get_center()
		rig.pile(structure,Vector3(c.x,0.,c.y),structure.rect.size,true)

func aftermath():
	flatten(0.,1.)
	destroyed=true
	rig.district.visible=false
	scene=""
	g.city.stage=Vector3.INF
	g.magic.cinema=0.
	g.camera_cut=true
	g.safe=1.4
	unit.world_hold=0
	unit.hostile=true
	unit.set_meta("hostile",true)
	cooldown=1.6
	rig.play("hover",.11)
	if expired:
		g.life=0.
		g._defeat(Vector3.ZERO,true)
	else:
		face(g.body.position)
		g.face((core()-g.body.position).normalized())

func _ending():
	_cut("end",END)
	rig.play("burn",.03,"")
	rig.tower.visible=false
	g.flying=true
	g.hero.visible=true
	var at:Vector3=unit.position
	at.y=maxf(at.y,g.city.floor_at(at+Vector3.UP*3.)+12.)
	if g.city.building_at(at.x,at.z,5.) or g.trace(at,at+front*9.):at=base+Vector3.UP*18.
	unit.position=at
	unit.rotation.y=g.pop._yaw(front)
	facing=unit.rotation.y
	turn_speed=0.
	g.body.position=at+front*6.2
	g.hero.global_position=g.body.position
	g.face(-front)
	g.hero.sight=-front
	scenes.burst=false


func _text(ui,tex:Texture2D,region:Rect2,width:float,bottom:float,alpha:float):
	var size:=region.size*(width/region.size.x)
	var rect:=Rect2(Vector2(960.-width*.5,bottom-size.y),size)
	ui.draw_texture_rect_region(tex,rect,region,Color(1.,1.,1.,alpha))

func card(ui,full:Rect2):
	var white:float=scenes.glare(self)
	if white>0.:ui.draw_rect(full.grow(900.),Color(.68,1.,.77,white))
	if scene=="arrive" and time>2.95 and time<4.9:
		var alpha:=smoothstep(2.95,3.2,time)*(1.-smoothstep(4.65,4.9,time))
		var w:=lerpf(376.,469.,smoothstep(2.95,3.35,time))
		var offset:=full.end.y-101.
		_text(ui,DOCTOR,Rect2(86,171,2000,432),w*.78,offset-w*.465,alpha)
		_text(ui,TITLE,Rect2(127,10,1676,768),w,offset,alpha)
	elif scene=="end" and time>8.2:
		var alpha:=smoothstep(8.2,8.5,time)*(1.-smoothstep(END-.35,END,time))
		_text(ui,TITLE,Rect2(127,10,1676,768),360.,full.end.y-218.,alpha)
		_text(ui,DEFEATED,Rect2(0,52,2152,650),410.,full.end.y-90.,alpha)


func escape_hud(ui):
	var safe:=safe_city()
	ui.center("ESCAPE TO THE OTHER CITY!",Vector2(960,173),39,Color.WHITE,ui.bold)
	ui.center("%.1f"%(ceilf(escape_time*10.)*.1),Vector2(960,242),62,MINT if safe else RED,ui.bold)
	if safe:ui.center("SAFE   •   Stay outside the red walls",Vector2(960,281),24,MINT,ui.bold)
	else:ui.hints(Vector2(960,281),24,MINT,["Get outside the red walls   •   Hold ",ui.binding("boost")," to boost"],1,ui.bold)

func bar(ui):
	if !fighting():return
	var at:=Vector2(537.,92.)
	if locked:_text(ui,PYLON,Rect2(0,152,2172,460),320.,84.,1.)
	else:_text(ui,TITLE,Rect2(127,10,1676,768),164.,85.,1.)
	ui.draw_rect(Rect2(at-Vector2(5.,5.),Vector2(856.,32.)),Color(.02,.025,.025,.9))
	ui.draw_rect(Rect2(at,Vector2(846.,22.)),Color(.05,.14,.085,.94))
	ui.draw_rect(Rect2(at,Vector2(846.*shown,22.)),Color(.96,1.,.87,.7))
	ui.draw_rect(Rect2(at,Vector2(846.*(tower_hp/TOWER_HP if locked else life/FULL),22.)),GREEN)
	for i in range(1,10):ui.draw_line(at+Vector2(84.6*i,0.),at+Vector2(84.6*i,22.),Color(.03,.02,.02,.6),2.)
	attacks.grab.hud(ui)
	if escaping():escape_hud(ui)
	elif locked and !attacks.grab.held:
		if time<4.:ui.center("POWERS STOLEN",Vector2(960,329),48,RED,ui.bold)
		ui.center("DESTROY THE PYLON",Vector2(960,167),29,MINT,ui.bold)
		var cam:Camera3D=g.camera
		if !cam.is_position_behind(pillar()):
			var pin:Vector2=(cam.unproject_position(pillar())-ui.offset)/ui.ratio
			if Rect2(0,200,1920,770).has_point(pin):ui.kite(pin,14.,RED,true)
