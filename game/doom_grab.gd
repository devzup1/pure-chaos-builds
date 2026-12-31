extends RefCounted
## Doom's grip. He closes in and reaches: a dash, the shield, speed or a wall between them makes him miss.
## Once he has her a meter drains to the left, and every press of jump fills it. Full, she breaks free. Empty,
## he throws her into the tallest building near them, and nothing helps her until something solid stops her.
const GREEN:=Color("32ff63")
const LIME:=Color("bcff52")
const MINT:=Color("c7ffd6")
const RED:=Color("ff1c40")
const STRIKE:=.8        # the clip closes its hands here
const COMMIT:=.62       # he stops following her a moment before
const REACH:=9.
const START:=.5
const PRESS:=.089 # a tenth fewer presses than with .08
const LIMIT:=6.
const LET_GO:=.42
const SPEED:=88.
const NEARBY:=175.
const BEYOND:=110. # how far she flies on behind the first wall
var held:=false
var meter:=START
var age:=0.
var glow:=0.
var swing:=-1.          # seconds into the throw, below zero before it
var way:=Vector3.BACK   # from him to her
var flight:={}

func can(b)->bool:
	var g=b.g
	return !g.magic.host and !g.reeling() and g.life>0. and b.core().distance_to(g.magic.mana())<60. and g.trace(b.core(),g.magic.mana()).is_empty()

func begin(b):
	held=false
	swing=-1.
	b.rig.play("grab",.045,"grip")
	b.sound.foe("siphon",b.core(),1.,1.35)

func clear(b):
	if held:
		held=false
		b.g.steady()
	swing=-1.
	flight={}
	b.g.piercing=false

func step(b,dt:float):
	var g=b.g
	if swing>=0.:_throw(b,dt)
	elif held:_hold(b,dt)
	else:_reach(b,b.clock)

func _reach(b,t:float):
	var g=b.g
	var hero:Vector3=g.magic.mana()
	var u:=clampf(t/STRIKE,0.,1.)
	for hand in [b.rig.palm(),b.rig.other()]:
		b.fx.orb("doom hand"+("a" if hand==b.rig.palm() else "b"),hand,.12+.3*u,7,GREEN,1.2)
		b.fx.line(hand,hand.lerp(hero,smoothstep(.62,1.,u)),.05,LIME,u)
	b.attacks.swirl(b,b.core(),1.5,b.age*.5,3,.05)
	# the noose she can see closing around her
	b.fx.ring(hero,lerpf(6.,1.5,u),Vector3.UP,.06,GREEN,.95)
	b.fx.ring(hero,lerpf(6.,1.5,u),b.front,.05,LIME,.6)
	if t<STRIKE:return
	var to:Vector3=hero-b.core()
	if to.length()>REACH or g.magic.host or g.reeling() or g.safe>.5 or !g.trace(b.core(),hero).is_empty():
		_missed(b)
	elif g.magic.guardian or g.dash_time>0.:
		g.harm(1.,b.core())
		if g.magic.guardian:
			b.fx.blast(hero-to.normalized()*1.6,5.,RED,1.)
			b.velocity=-to.normalized()*46.
			b.rig.jolt(-to,1.)
		_missed(b)
	else:_seize(b)

func _missed(b):
	b.attacks.finish(b)
	b.attacks.rest(b,.95)

func _seize(b):
	var g=b.g
	held=true
	meter=START
	age=0.
	glow=0.
	b.clock=0. # the camera moves in from here
	g.steady()
	g.caught=true
	g.flying=true
	g.magic.cancel_hold()
	if g.wheel:g._close_wheel(false)
	g.hero.bind(true)
	g.sound.foe("grip",b.core(),1.,.7)
	g.sound.foe("surge",b.core(),.8,1.2)
	b.fx.wave(g.magic.mana(),7.,LIME,.4)
	b.fx.kick=.2
	g.freeze=.05

## One press of jump.
func struggle(b):
	if !held or swing>=0.:return
	meter+=PRESS
	glow=1.
	var g=b.g
	var heart:Vector3=g.magic.mana()
	g.hero.jolt(Vector3(b.rng.randf_range(-1.,1.),.3,b.rng.randf_range(-1.,1.))*(.7+meter))
	b.fx.wave(heart,2.6+meter*1.6,RED,.22)
	for i in 9:
		var out:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
		b.fx.mote(heart+out*.5,out*b.rng.randf_range(4.,11.),.1,.35,RED)
	b.fx.lightning(heart,heart+Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()*1.5,.03,RED,.12)
	g.sound.cue("shield_hit",heart,.5,.8+meter*.5)

func _carry(b,dt:float,turn:float):
	var g=b.g
	var spot:Vector3=b.core()+way.rotated(Vector3.UP,turn)*4.4-Vector3.UP*1.1
	spot.y=maxf(spot.y,g.city.street_y(spot.x,spot.z)+.15)
	if turn==0. and g.trace(b.core(),spot+Vector3.UP):spot=g.body.position
	g.body.position=g.body.position.lerp(spot,1.-exp(-dt*(9. if turn==0. else 26.)))
	g.body.velocity=Vector3.ZERO
	g.hero.global_position=g.body.position
	var back:Vector3=(b.core()-g.body.position)*Vector3(1.,0.,1.)
	if back.length()>.3:
		g.facing=atan2(-back.x,-back.z)
		g.hero.rotation.y=g.facing

func _bonds(b,force:float):
	var heart:Vector3=b.g.magic.mana()-Vector3.UP*.15
	var tight:=lerpf(1.12,1.55,clampf(meter,0.,1.))+.05*sin(b.age*31.)*force
	b.fx.orb("doom cage",heart,tight,8,GREEN,1.+.35*glow)
	b.attacks.swirl(b,heart,tight*1.08,b.age*.7,3,.035)
	b.rig.crackle(heart,heart+Vector3.UP*.4,tight*1.1,b.age,24)
	b.fx.light(heart,4.+3.*glow,8.,GREEN)
	for k in 4: # ropes of light from his hands, wound around each other
		var from:Vector3=b.rig.palm() if k%2 else b.rig.other()
		var axis:=(heart-from).normalized()
		var side:=axis.cross(Vector3.UP if absf(axis.y)<.94 else Vector3.RIGHT).normalized()
		var up:=axis.cross(side)
		var points:=PackedVector3Array()
		for j in 22:
			var u:=j/21.
			var a:float=u*9.-b.age*11.+k*PI*.5
			points.append(from.lerp(heart-axis*tight,u)+(side*cos(a)+up*sin(a))*sin(u*PI)*(.3+.1*sin(b.age*17.+k)))
		b.fx.ribbon(points,.07,LIME if k<2 else GREEN,.9)

func _hold(b,dt:float):
	var g=b.g
	age+=dt
	glow=move_toward(glow,0.,dt*5.)
	g.safe=maxf(g.safe,.2)
	g.life=maxf(1.,g.life-dt*2.5)
	if Input.is_action_just_pressed("pc_ascend"):struggle(b)
	meter-=dt*(.2+.035*age)*(1. if b.phase==1 else 1.25)
	_carry(b,dt,0.)
	_bonds(b,1.)
	if meter>=1.:_break(b)
	elif meter<=0. or age>LIMIT:
		meter=0.
		swing=0.
		b.rig.play("fling",.06)
		b.sound.foe("charged",b.core(),1.,1.25)

func _break(b):
	var g=b.g
	var heart:Vector3=g.magic.mana()
	held=false
	g.steady()
	g.hero.right()
	g.flying=true
	g.flight_time=.5
	g.safe=1.
	g.body.velocity=way*17.+Vector3.UP*6.
	g.face(((b.core()-g.body.position)-Vector3.UP).normalized())
	b.fx.blast(heart,9.,RED,1.3)
	b.fx.burst(heart,10.,RED,9,.8)
	b.fx.wave(heart,18.,RED,.6)
	g.sound.foe("repulse",heart,.8,.9)
	g.sound.foe("release",heart,.8)
	g.punch=4.
	b.velocity=-way*52.
	b.rig.jolt(-way,1.)
	b.attacks.finish(b)
	b.attacks.rest(b,1.6)

func _throw(b,dt:float):
	var g=b.g
	swing+=dt
	if held:
		g.safe=maxf(g.safe,.2)
		_carry(b,dt,2.1*smoothstep(0.,.3,swing)*(1.-smoothstep(.31,LET_GO,swing)))
		_bonds(b,2.)
		if swing<LET_GO:return
		held=false
		g.caught=false
		g.hero.bind(false)
		flight=target(b)
		var go:Vector3=(flight.at-g.body.position-Vector3.UP).normalized()
		g.knock(go*SPEED)
		g.helpless=true
		g.piercing=flight.house!=null
		flight.way=go
		flight.speed=SPEED
		g.face(go)
		g.hero.rotation.y=atan2(go.x,go.z)
		b.fx.wave(g.magic.mana(),9.,LIME,.4)
		b.sound.foe("throw",b.core(),1.,.7)
		b.sound.foe("lance",b.core(),.9,1.3)
		b.fx.kick=.25
	elif swing>1.:
		swing=-1.
		b.attacks.finish(b)
		b.attacks.rest(b,1.1)

## The line through the most buildings near her. With none left, the ground.
func target(b)->Dictionary:
	var g=b.g
	var from:Vector3=g.body.position+Vector3.UP
	var flat:=Vector2(from.x,from.z)
	var list:=[]
	var reach:=[] # everything the longest line could touch
	for house in g.city.buildings:
		if house.lost or house==b.attacks.building:continue
		var gap:float=house.rect.get_center().distance_to(flat)
		if gap<NEARBY+BEYOND:reach.append(house.bounds)
		if gap<NEARBY and !house.rect.grow(3.).has_point(flat):list.append(house)
	list.sort_custom(func(p,q):return p.bounds.end.y>q.bounds.end.y)
	var best:=0
	var go:=Vector3.ZERO
	for house in list.slice(0,16):
		var c:Vector2=house.rect.get_center()
		for share:float in [.75,.5,.28]:
			var aim:=Vector3(c.x,maxf(6.,house.bounds.end.y*share),c.y)
			var way_:=from.direction_to(aim)
			if way_.y>.5:continue
			var end:=aim+way_*BEYOND*.7
			if b.locked: # never through the pylon's shield
				var pass_by:=Geometry3D.get_closest_points_between_segments(from,end,b.tower_base,b.tower_base+Vector3.UP*b.rig.height)
				if pass_by[0].distance_to(pass_by[1])<26.:continue
			var n:=0
			for box:AABB in reach:
				if box.intersects_segment(from,end):n+=1
			if n>best:
				best=n
				go=aim
				list[0]=house
	if best:return {at=go,house=list[0],left=4.}
	var ground:=from+way*18.
	ground.y=g.city.floor_at(ground)+.4
	return {at=ground,house=null,left=2.}

## Whether another building stands in her way.
func _ahead(b,at:Vector3)->bool:
	for house in b.g.city.buildings:
		if !house.lost and house.bounds.intersects_segment(at,at+flight.way*55.):return true
	return false

## Through the first building, wall or roof, and out on the far side, and through whatever comes next.
func fly(b,dt:float):
	if flight.is_empty():return
	var g=b.g
	if g.life<=0. or !g.helpless:
		flight={}
		g.piercing=false
		return
	flight.left-=dt
	var at:Vector3=g.body.position+Vector3.UP
	var go:Vector3=flight.way
	b.fx.orb("doom cage",at,1.2,8,GREEN,.6)
	for i in 4:b.fx.mote(at,-go*12.+Vector3(b.rng.randf_range(-3.,3.),b.rng.randf_range(-3.,3.),b.rng.randf_range(-3.,3.)),.16,.5,GREEN if i%2 else LIME)
	if flight.house==null: # nothing but the ground near her
		if at.distance_to(flight.at)>maxf(2.4,SPEED*dt*1.4) and flight.left>0.:
			g.body.velocity=go*SPEED
			return
		_slam(b,at,flight.at)
		flight={}
		return
	var house=g.city.building_at(at.x,at.z,.4)
	if house and at.y>house.bounds.end.y+.6:house=null
	if house!=flight.get("inside"):
		_slam(b,at,at+go*1.5)
		if house: # each one takes some of her speed
			flight.speed*=.9
			if !flight.has("first"):
				flight.first=at
				flight.left=2.4
		flight.inside=house
	if flight.has("first") and go.y<-.1: # from above: she levels out inside, and leaves by a wall and not by the cellar
		var flat:Vector3=(go*Vector3(1.,0.,1.)).normalized()
		if flat!=Vector3.ZERO:flight.way=go.lerp((flat-Vector3.UP*.06).normalized(),1.-exp(-dt*7.)).normalized()
	if flight.left<=0. or flight.has("first") and !house and (at.distance_to(flight.first)>BEYOND*1.5 or !_ahead(b,at)):
		g.piercing=false
		g.body.velocity=flight.way*flight.speed*.5 # and down to the street
		flight={}
		return
	g.body.velocity=flight.way*flight.speed

func _slam(b,at:Vector3,wall:Vector3):
	var g=b.g
	b.fx.blast(at,11.,GREEN,1.5)
	b.fx.wave(at,20.,LIME,.6)
	b.fx.dust(at,6.,22)
	g.city.damage(wall,6.,20.,true)
	g.sound.foe("ruin",at,.9,1.25)
	g.sound.foe("blast",at,1.,.8)
	b.fx.kick=.42
	g.punch=6.
	if !flight.has("first"): # she is hurt once
		g.freeze=.07
		g.safe=0.
		g.harm(20.,wall)

func hud(ui):
	if !held:return
	var beat:=.5+.5*sin(b_time(ui)*18.)
	var full:=clampf(meter,0.,1.)
	var bar:=Rect2(660.,846.,600.,32.)
	ui.center("BREAK FREE!",Vector2(960.,776.),46,Color.WHITE,ui.bold)
	ui.hints(Vector2(960.,824.),30,Color(MINT,.72+.28*beat),["Mash  ",ui.binding("ascend")],1,ui.bold)
	ui.draw_rect(bar.grow(6.),Color(.02,.025,.025,.92))
	ui.draw_rect(bar,Color(.05,.14,.085,.95))
	var color:=RED.lerp(GREEN,smoothstep(.15,.7,full)).lerp(Color.WHITE,glow*.55)
	ui.draw_rect(Rect2(bar.position,Vector2(bar.size.x*full,bar.size.y)),color)
	# arrows show which way it is draining
	for i in 5:
		var x:=bar.end.x-30.-i*46.-fposmod(b_time(ui)*70.,46.)
		if x<bar.position.x+bar.size.x*full+16.:continue
		ui.draw_polyline(PackedVector2Array([Vector2(x+8.,bar.position.y+7.),Vector2(x,bar.get_center().y),Vector2(x+8.,bar.end.y-7.)]),Color(MINT,.4),3.,true)
	ui.draw_rect(Rect2(bar.end.x-5.,bar.position.y-9.,5.,bar.size.y+18.),Color.WHITE)

func b_time(ui)->float:return ui.g.seconds
