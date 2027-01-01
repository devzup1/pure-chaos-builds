# The wanted system. Destruction earns points, points earn Scarlet Runes, and each rune sends something worse.
extends Node3D

const STEPS=[300.,900.,2000.,3800.,6200.,9200.] # points for each rune
const NAMES=["Police dispatched","Every unit in the city","SWAT and air support","Military intervention","Rocket teams and gunships","Something is waking up"]
# One small mark per rune, as strokes inside a square from -1 to 1.
const GLYPHS=[
	[[Vector2(0,-1),Vector2(0,1)],[Vector2(-.6,-.35),Vector2(0,.15),Vector2(.6,-.35)]],
	[[Vector2(-.5,-1),Vector2(-.5,1)],[Vector2(-.5,-1),Vector2(.6,-.4),Vector2(-.5,.2),Vector2(.6,1)]],
	[[Vector2(0,-1),Vector2(.65,-.2),Vector2(0,.5),Vector2(-.65,-.2),Vector2(0,-1)],[Vector2(0,.5),Vector2(0,1)]],
	[[Vector2(-.6,-1),Vector2(.6,1)],[Vector2(.6,-1),Vector2(-.6,1)],[Vector2(-.75,0),Vector2(.75,0)]],
	[[Vector2(-.6,1),Vector2(-.6,-.5),Vector2(0,-1),Vector2(.6,-.5),Vector2(.6,1)],[Vector2(0,-.35),Vector2(0,1)]],
	[[Vector2(0,-1),Vector2(.8,.7),Vector2(-.8,.7),Vector2(0,-1)],[Vector2(0,-.2),Vector2(0,1)],[Vector2(-.4,.2),Vector2(.4,.2)]]]
var g
var points:=0.
var runes:=0
var muted:=false   # the forces' own rockets earn the player nothing
var flare:=0.      # the newest rune burns bright for a moment
var units:=[]      # helicopters; everyone else belongs to the crowd
var shells:=[]     # [position, velocity, seconds left, blast radius, push, damage, is a rocket]
var volley:=0.     # a breath between shots, so a squad never fires as one
var accuracy:=1.   # multiplier on each responder's usual chance to hit
var _count_due:=0.
var _officers:=[]
var _vehicles:=[]
var _aim_bias:={}  # one offset for the whole tank warning, including the shot
var seen:=false
var _out_of_sight:=0.
var _last_sighting:=Vector3.ZERO
var _search_center:=Vector3.ZERO
var _search_time:=0.
var unseen:=0.     # seconds since anyone last saw the player
var homeward:=false # they have given up: each one leaves once nobody is looking
var _home_time:=0.
var due:=0.
var rng:=RandomNumberGenerator.new()
var boss=preload("res://gravemaw.gd").new()
var doom
var finale:=-1.    # ten seconds of combat before the encounter
var _guns:={}
var _turret:=[]
var _barrel:=[]

# What answers each rune: vehicles by model, helicopters by operator.
const FORCE=[{},{cop=2},{cop=5},{cop=3,swatvan=2,police=1,swat=1},{swatvan=1,humvee=3,tank=2,swat=1},{humvee=4,tank=2,swat=1,army=2},{humvee=4,tank=2,swat=1,army=2}]
const CREW={cop=[2,"police","pistol",2.],swatvan=[4,"swat","smg",3.],humvee=[3,"army","rifle",3.]}
const ARMS={pistol={hurt=5.,miss=.5,rest=[1.1,2.2],burst=1,reach=46.},smg={hurt=4.,miss=.52,rest=[1.4,2.5],burst=4,reach=50.},
	rifle={hurt=5.,miss=.48,rest=[1.5,2.7],burst=3,reach=66.},law={hurt=0.,miss=0.,rest=[5.,8.],burst=1,reach=85.}}
const PAUSE:=1.75 # vehicle reload multiplier
const FOOT_PAUSE:=2.25 # longer reloads for officers and soldiers
const FOOT_GAP:=.15 # leave room between shots even when a whole squad has a clear view
const RING:=Vector3(0.,1.57,-.383)  # tank turret
const PIN:=Vector3(-.005,1.882,-1.275)-RING
const FLAT:=Vector3(1.,0.,1.)
const SIGHT_HALF_ANGLE:=deg_to_rad(50.)
const SIGHT_COS:=cos(SIGHT_HALF_ANGLE)
const LOST_SIGHT_DELAY:=5. # uninterrupted seconds outside every active field of view
const FORGET:=60. # unseen this long, the runes go out
const AWAY=9 # world_hold of a helicopter that is not here, so no spell can touch it
# main rotor, tail rotor, hits it can take, height of the middle
const AIR={police=["heli_police",Vector3(0.,1.99,0.),Vector3(-.08,1.82,5.76),2.5],swat=["heli_swat",Vector3(.03,3.92,0.),Vector3(.1,4.47,10.84),4.],army=["heli_army",Vector3(0.,3.31,0.),Vector3(-.55,3.6,8.43),5.]}

class Chopper extends "res://population.gd".Citizen:
	var style:String
	var rotor:Node3D
	var tail:Node3D
	var orbit:=0.
	var drift:=.2
	var span:=32.
	var above:=12.
	var dying:=-1.
	var away:=0.
	var yaw:=0.

func setup(main):
	g=main
	rng.randomize()
	g.pop.squad=self
	_officers=g.pop.people.filter(func(a):return a.guard)
	_vehicles=g.pop.cars.filter(func(a):return a.war)
	boss.setup(main)
	var hulk=boss
	tree_exiting.connect(func():hulk.wrath.b=null) # the two hold each other
	g.city.havoc.connect(earn)
	g.pop.havoc.connect(earn)
	for id in ["pistol","smg","rifle","law","missile"]:_guns[id]=g.pop._batch(load("res://assets/war/%s.res"%id),g.pop.FIGHTERS,_look("res://assets/war/%s_t.res"%id),true)
	var steel=g.pop._car_looks[g.pop._autos.find("tank")]
	for lod in 2:
		_turret.append(g.pop._batch(load("res://assets/war/tank_turret_%d.res"%lod),4,steel,true))
		_barrel.append(g.pop._batch(load("res://assets/war/tank_gun_%d.res"%lod),4,steel,true))

func _look(texture:String)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_texture=load(texture)
	m.roughness=.55
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func begin(battle:bool):
	if battle and g.doom_selected and !doom:
		doom=preload("res://doom.gd").new()
		doom.setup(g)
		boss=doom
	if battle and units.is_empty():
		for style in ["police","swat","swat","army","army"]:_hangar(style)
	if battle and !boss.unit:boss._build()
	clear()

func clear():
	boss.hide()
	volley=0.
	due=0.
	muted=false
	finale=-1.
	points=0.
	runes=0
	flare=0.
	shells.clear()
	stand_down()

## Everyone goes home at once.
func stand_down():
	accuracy=1.
	_count_due=0.
	_aim_bias.clear()
	seen=false
	_out_of_sight=0.
	_last_sighting=Vector3.ZERO
	_search_center=Vector3.ZERO
	_search_time=0.
	unseen=0.
	homeward=false
	for a in g.pop.people:
		if a.guard and a.order!="possess":_dismiss(a)
	for a in g.pop.cars:
		if a.war:_garage(a)
	for a in units:_leave(a)

func _dismiss(a):
	g.magic.arts.detach(a)
	if g.magic.grab==a:g.magic.cancel_hold()
	g.pop._reset(a)
	a.visible=false
	a.hostile=false
	a.set_meta("hostile",false)
	a.arm=""
	a.cover=null
	a.ride=null
	a.order=""

func _garage(a):
	_aim_bias.erase(a)
	g.magic.arts.detach(a)
	if g.magic.grab==a:g.magic.cancel_hold()
	g.pop._reset(a)
	g.pop._mend(a)
	a.visible=false
	a.job=""
	g.pop._walkspace.forget(a)

func earn(amount:float,at:Vector3):
	if !g.combat or muted or amount<=0. or runes>=STEPS.size():return
	var previous:=runes
	points+=amount
	while runes<STEPS.size() and points>=STEPS[runes]:
		runes+=1
		flare=1.
		if runes==STEPS.size() and !g.patrol_only:finale=10.
		due=0.
	if previous!=runes:
		homeward=false
		if !seen:_search_at(at)
		g.notice("Scarlet Rune %d   /   %s"%[runes,("Maximum response" if runes==6 and g.patrol_only else NAMES[runes-1])],2.6)
		g.sound.ui("ui_open",.8,.62)

## How far the next rune has filled, 0 to 1.
func progress()->float:
	if runes>=STEPS.size():return 1.
	var from:float=STEPS[runes-1] if runes else 0.
	return clampf((points-from)/(STEPS[runes]-from),0.,1.)

## The minimap and the responders use the same heading and range.
func sight_range(a)->float:
	if a.kind=="heli":return 78.
	return 95. if a.model=="tank" else 60.

func sight_direction(a)->Vector2:
	return Vector2(-a.basis.z.x,-a.basis.z.z).normalized()

func can_scan(a)->bool:
	if g.invisible and g.sue.blinded.get(a,0.)>g.sue.age:return false
	if !a.visible or a.broken or a.sinking or g.pop._busy(a):return false
	if a.kind=="heli":return a.hostile and a.strength>0. and a.dying<0.
	return a.job!="" and !a.moved and a.wear<.84

func _in_cone(a,here:Vector3)->bool:
	var offset:Vector3=here-a.position
	var reach:=sight_range(a)
	# The map shows a horizontal footprint. Height only enters the sightline
	# check, so flying above the street does not defeat a patrol's vision.
	var flat:=Vector2(offset.x,offset.z)
	if flat.length_squared()>reach*reach:return false
	return flat.is_zero_approx() or sight_direction(a).dot(flat)>=flat.length()*SIGHT_COS

func _observe(a,here:Vector3)->bool:
	if !can_scan(a) or !_in_cone(a,here):return false
	var eye:Vector3=a.position+Vector3.UP*(2. if a.kind=="heli" else 1.55)
	return g.trace(eye,here+Vector3.UP).is_empty()

## Search the block containing a reported incident or the last sighting.
## Never move this point with the player while the patrols are searching.
func _search_at(at:Vector3):
	_search_center=at.snapped(Vector3(60.,20.,60.))
	_search_time=0.

func _spotted(here:Vector3)->bool:
	for a in _vehicles:
		if _observe(a,here):return true
	for a in units:
		if _observe(a,here):return true
	return false

## One decision for the whole force, before anyone moves or fires this tick.
func sense(dt:float,here:Vector3):
	if !g.combat or boss.on or runes==0:
		seen=false
		_out_of_sight=0.
		return
	if g.invisible and g.sue.hidden:
		if seen and g.sue.hidden_time>=2.:
			seen=false
			_out_of_sight=0.
			_search_at(_last_sighting)
			_aim_bias.clear()
			for a in _vehicles:a.aim=-1.
		if !seen:_search_time+=dt
		return
	if g.invisible and g.sue.active("ghost"):here=g.sue.false_position()
	if _spotted(here):
		seen=true
		_last_sighting=here
		_out_of_sight=0.
	elif seen:
		_out_of_sight+=dt
		if _out_of_sight>=LOST_SIGHT_DELAY-.000001:
			seen=false
			_out_of_sight=0.
			_search_at(_last_sighting)
			_aim_bias.clear()
			for a in _vehicles:a.aim=-1.
	else:_search_time+=dt

## Sample only the response pools, once for everyone. Keep distant arrivals,
## inactive units, empty cars and downed or controlled actors out of the count.
func _crowd_accuracy(here:Vector3)->float:
	var n:=0
	for p in _officers:
		if !p.visible or !p.hostile or p.broken or p.out or p.ragtime>0. or p.arm=="" or g.pop._busy(p):continue
		var reach:float=ARMS[p.arm].reach
		if p.position.distance_squared_to(here)<=reach*reach:n+=1
	for a in _vehicles:
		if !a.visible or a.broken or a.moved or a.model!="tank" or a.job=="" or g.pop._busy(a):continue
		var d:float=a.position.distance_squared_to(here)
		if d>49. and d<95.*95.:n+=1
	for a in units:
		if !a.visible or !a.hostile or a.broken or a.dying>=0. or a.strength<=0. or g.pop._busy(a):continue
		if (a.position+Vector3.UP).distance_squared_to(here)<78.*78.:n+=1
	# One opponent retains normal aim. Eight together each land about half as often.
	return 1./(1.+.14*maxi(0,n-1))

func _miss(base:float)->float:
	return 1.-(1.-base)*accuracy

## A missed area attack lands to the side. It can still hit if Wanda moves
## into it, and it still collides with the city and other actors.
func _scatter(to:Vector3,radius:float)->Vector3:
	if accuracy>=1. or rng.randf()<accuracy:return Vector3.ZERO
	var side:=to.cross(Vector3.UP).normalized()
	if side.is_zero_approx():side=Vector3.RIGHT
	return side*radius*rng.randf_range(1.45,1.95)*(1. if rng.randf()<.5 else -1.)

func step(dt:float,here:Vector3):
	flare=maxf(0.,flare-dt*.7)
	if !g.combat:return
	_count_due-=dt
	if _count_due<=0. and !boss.on:
		accuracy=_crowd_accuracy(here)
		_count_due=.15
	volley=maxf(0.,volley-dt)
	_fly(dt)
	for a in units:_pilot(a,dt,here)
	# Being knocked down while surviving the last wave still counts.
	# Keep the units in shot until the clap, without stray fire spoiling
	# the Banner scene or damaging the wall he is about to hit.
	if finale>=0. and !g.Loading.up and !g.staged():
		finale-=dt
		if finale<0.:
			shells.clear()
			boss.arrive()
	boss.tick(dt)
	if doom and boss.on:return
	if homeward:_go_home(dt)
	unseen=unseen+dt if runes>0 and !seen and !boss.on else 0.
	if unseen>=FORGET:_forget()
	if runes==0:return
	g.pop._alarm=maxf(g.pop._alarm,1.)
	due-=dt
	if due<=0.:
		due=.42 if g.patrol_only and runes==6 else .8
		_muster(here if seen else _search_center)

# ---- who comes, and who goes home ----

func _forget():
	points=0.
	runes=0
	finale=-1.
	unseen=0.
	homeward=true
	_home_time=0.
	due=0.
	g.notice("You lost them   /   Wanted level cleared",2.6)
	g.sound.ui("ui_open",.8,1.2)

## They keep searching while the player looks on, so nobody vanishes in plain sight. After half a minute they go regardless.
func _go_home(dt:float):
	_home_time+=dt
	due-=dt
	if due>0.:return
	due=.8
	var left:=0
	for a in _officers+_vehicles+units:
		if !a.visible or a.order=="possess" or (a.kind=="heli" and a.world_hold==AWAY):continue
		if g.pop._busy(a) or (_home_time<30. and g.pop._watched(a)):left+=1
		elif a.kind=="heli":_leave(a)
		elif a.kind=="car":_garage(a)
		else:_dismiss(a)
	homeward=left>0

func _muster(here:Vector3):
	var ready:={}
	var reserve=null
	var heavy:=false
	for a in g.pop.cars:
		if !a.war or !a.visible or a.job=="":continue
		# Drivers start as far as 138 m out. A parked unit way back
		# on the previous street should not block a fresh response.
		var far:float=((a.position-here)*FLAT).length()
		var spent:bool=a.broken or a.moved or a.wear>=.84 or far>(151. if a.job=="drive" else 105.)
		if a.job=="hold" and CREW.has(a.model):
			var left:=0
			for p in g.pop.people:
				if p.guard and p.ride==a and p.visible and !p.out and !p.broken:left+=1
			a.retire=a.retire+.8 if left==0 else 0.
			spent=spent or a.retire>7.
		if spent:
			if (a.broken or far>30.) and !g.pop._watched(a) and !g.pop._busy(a):_garage(a)
		else:ready[a.model]=ready.get(a.model,0)+1
	for a in g.pop.people:
		if !a.guard or !a.visible or a.order!="" or g.pop._busy(a):continue
		a.retire=a.retire+.8 if a.out or a.broken else 0.
		var far:float=((a.position-here)*FLAT).length()
		if (a.retire>6. or far>100.) and !g.pop._watched(a):
			_dismiss(a)
		elif a.hostile and far<85.:
			if a.arm=="law":heavy=true
			elif a.arm=="rifle" and (!reserve or !g.pop._watched(a)):reserve=a
	for a in units:
		if a.world_hold==0 and a.dying<0.:ready[a.style]=ready.get(a.style,0)+1
	if boss.on:return
	# Squads may already be on foot when five is reached. Let an
	# existing soldier change loadout instead of waiting for a free car.
	if runes>=5 and !heavy and reserve:
		reserve.arm="law"
		reserve.burst=0
		reserve.cooldown=2.8
	# Air support must not wait for the ground queue to clear. Dispatch
	# at most one of each per pass, prioritising the newest arrivals.
	var sent:=false
	var lifted:=false
	var roster:Dictionary=FORCE[runes]
	if runes==6 and g.patrol_only:roster={cop=2,swatvan=2,humvee=5,tank=3,police=1,swat=2,army=2}
	var kinds:=roster.keys()
	kinds.reverse()
	for kind in kinds:
		if ready.get(kind,0)>=roster[kind]:continue
		if AIR.has(kind):
			if !lifted:lifted=_scramble(kind,here)
		elif !sent:sent=_send(kind,here)
		if sent and lifted:break

func _send(kind:String,here:Vector3)->bool:
	if g.pop._in_ruins(here):return false
	var a=null
	for c in g.pop.cars:
		if c.war and !c.visible:
			a=c
			break
	if !a:return false
	var best:=-INF
	var from:=Vector3.ZERO
	var way:=Vector3.ZERO
	var queue:=0
	for trial in 16:
		var d:Vector3=g.pop.LANES[trial%4]
		var side:=d.cross(Vector3.UP)
		var reach:Vector2=g.pop._span(side)
		var line:float=clampf(roundf(here.dot(side)/60.)*60.,reach.x-reach.y+12.,reach.x+reach.y-12.)
		var p:=d*(here.dot(d)-rng.randf_range(82.,138.))+side*line
		if g.city.inland(p.x,p.z)<8. or g.pop._car_spawn_closed(p):continue
		p.y=g.city.street_y(p.x,p.z)
		if g.pop._in_view(p+Vector3.UP*1.2,3.5) and p.distance_to(here)<120.:continue
		var room:=true
		var same:=0
		for c in g.pop.cars:
			if !c.visible or c.broken:continue
			if c.position.distance_squared_to(p)<90. and (c.war or absf((c.position-p).dot(side))<2.6):room=false
			if c.war and c.job!="" and c.heading.dot(d)>.9 and absf(c.position.dot(side)-line)<5.:same+=1
		if !room:continue
		var score:=rng.randf()-same*1.5
		if score>best:
			best=score
			from=p
			way=d
			queue=same
	if best==-INF:return false
	g.pop._garage(a,g.pop._autos.find(kind))
	g.pop._reset(a)
	g.pop._mend(a)
	a.model=kind
	a.position=from
	a.heading=way
	a.rotation=Vector3(0.,g.pop._yaw(way),0.)
	a.speed=11.
	a.brake=0.
	a.flung=-9.
	a.job="drive"
	a.gap=(rng.randf_range(30.,40.) if kind=="tank" else rng.randf_range(15.,24.))+queue*8.5
	a.slant=rng.randf_range(.45,.85)*(1. if rng.randf()<.5 else -1.)*(.35 if kind=="tank" else 1.)
	a.retire=0.
	a.turret=0.
	a.pitch=0.
	a.aim=-1.
	a.cooldown=rng.randf_range(2.,4.)
	a.visible=true
	g.pop._walkspace.vehicle(a)
	return true

## One step of a patrol car, van or tank down the middle of the street.
func drive(a,dt:float):
	if boss.on or a.sinking:
		a.speed=0.
		return
	if a.model=="tank" and can_scan(a):_gunner(a,dt)
	if a.job!="drive":
		a.speed=0.
		a.brake=1.
		return
	var fwd:Vector3=a.heading
	var side:=fwd.cross(Vector3.UP)
	var here:Vector3=reported_position() if seen else _search_center
	var rest:float=(here-a.position).dot(fwd)-a.gap
	for c in g.pop.cars:
		if c==a or !c.visible or c.broken or c.free_fall:continue
		var off:Vector3=c.position-a.position
		var along:=off.dot(fwd)
		if along<0. or along>32.:continue
		var beside:=off.dot(side)
		var nose:float=absf(c.basis.z.dot(fwd))
		var half:float=lerpf(c.width,c.length,nose)*.5
		if absf(beside)>a.width*.5+lerpf(c.length,c.width,nose)*.5+.12:continue
		var space:float=along-a.length*.5-half
		if c.war:rest=minf(rest,space-3.)
		elif space<1.2 and a.speed>2.:
			# Civilian traffic gets pushed out of the way. That is not the player's doing.
			muted=true
			g.pop.impulse(c,side*(signf(beside) if absf(beside)>.1 else 1.)*6.+fwd*a.speed*.5+Vector3.UP*1.5)
			muted=false
			a.speed*=.8
	for p in g.pop._walkers.get(Vector2i(floori((a.position.x+fwd.x*8.)*.1),floori((a.position.z+fwd.z*8.)*.1)),[]):
		var off:Vector3=p.position-a.position
		var along:=off.dot(fwd)
		if along<0. or along>15. or absf(off.dot(side))>a.width*.5+.5 or p.hostile:continue
		p.scared=maxf(p.scared,2.)
		p.danger=a.position+fwd*along
		rest=minf(rest,along-a.length*.5-2.)
	var ahead:Vector3=a.position+fwd*(a.length*.5+6.)
	if g.city.inland(ahead.x,ahead.z)<3.:rest=minf(rest,0.)
	var top:float=clampf(sqrt(maxf(0.,rest)*13.),0.,8.5 if a.model=="tank" else 18.)
	a.brake=1. if top<a.speed-.5 else 0.
	a.speed=move_toward(a.speed,top,dt*(13. if top<a.speed else 6.5))
	a.position+=fwd*a.speed*dt
	a.position.y=g.city.street_y(a.position.x,a.position.z)
	a.roll=fposmod(a.roll+a.speed*dt/.42,TAU)
	# swing broadside while coming to rest, so there is something to stand behind
	a.rotation.y=g.pop._yaw(fwd)+a.slant*(1.-smoothstep(0.,9.,rest))
	g.pop._walkspace.vehicle(a)
	if rest<.35 and a.speed<.4:
		a.job="hold"
		_unload(a)

func _unload(a):
	if !CREW.has(a.model) or g.pop._in_ruins(a.position):return
	g.sound.cue("metal",a.position,.3,1.5)
	var crew:Array=CREW[a.model]
	var right:Vector3=a.basis.x
	for i in crew[0]:
		var p=null
		for q in g.pop.people:
			if q.guard and !q.visible and q.order=="":
				p=q
				break
		if !p:return
		var at:=Vector3.INF
		for trial in 6:
			var flank:=(1. if (i+trial)%2 else -1.)
			var spot:Vector3=a.position+right*flank*(a.width*.5+.55+.4*int(trial/2.))-a.basis.z*(.7-i*.55)
			if g.pop._in_ruins(spot):continue
			if g.city.building_at(spot.x,spot.z,.4)==null and g.pop._walkspace.sweep(spot,Vector3.ZERO,.36)==Vector3.ZERO:
				at=spot
				break
		if at==Vector3.INF:continue
		enlist(p,at,crew[1],"law" if runes>=5 and i==0 and a.model=="humvee" else crew[2],crew[3])
		p.ride=a
		p.cover=a
		p.perch=(i-(crew[0]-1)*.5)*1.25

## Puts an armed officer or soldier on the street.
func enlist(p,at:Vector3,role:String,arm:String,strength:=2.):
	if g.pop._in_ruins(at):return
	g.pop._reset(p)
	var look:Array=g.pop.ROLES[role]
	g.pop._cast(p,look[rng.randi()%look.size()])
	p.post={}
	p.path.clear()
	p.order=""
	p.scared=0.
	p.ragtime=0.
	p.position=at
	p.position.y=g.city.street_y(at.x,at.z)
	var target:Vector3=g.pop._player if seen or runes==0 else _search_center
	p.heading=(target-at)*FLAT
	p.heading=p.heading.normalized() if p.heading.length()>.1 else Vector3.FORWARD
	p.rotation=Vector3(0.,g.pop._yaw(p.heading),0.)
	p.strength=strength
	p.arm=arm
	p.ride=null
	p.cover=null
	p.perch=0.
	p.duck=0.
	p.raised=0.
	p.burst=0
	p.retire=0.
	p.jolt=0.
	p.damage_cd=0.
	p.hurt_at=-9.
	p.flung=-9.
	p.sidestep_until=0.
	p.dodge=Vector3.ZERO
	p.turning=0.
	p.check_at=0.
	p.owed=0.
	p.pitch=0.
	p.speed=0.
	p.moved=true
	p.cooldown=rng.randf_range(1.4,3.4)
	p.hostile=true
	p.set_meta("hostile",true)
	p.visible=true

# ---- officers and soldiers on foot ----

## Where this fighter wants to go. The crowd's own walking code takes them there.
func reported_position()->Vector3:
	if g.invisible and g.sue.misdirecting():return g.sue.false_position()
	return g.pop._player

func fight(a,dt:float)->Vector3:
	if boss.on:return Vector3.ZERO
	if (runes>0 or homeward) and !seen:
		a.raised=move_toward(a.raised,0.,dt*5.)
		a.duck=move_toward(a.duck,0.,dt*4.)
		a.pitch=move_toward(a.pitch,0.,dt*5.)
		a.jolt=0.
		a.burst=0
		# Fan out from the cars. Each patrol sweeps a different stretch
		# of pavement instead of following the player's hidden position.
		var origin:Vector3=a.ride.position if a.ride and a.ride.visible else _search_center
		var phase:float=_search_time*.19+float(a.slot)*2.4
		var patrol:=origin+Vector3.RIGHT.rotated(Vector3.UP,phase)*14.
		return ((patrol-a.position)*FLAT).limit_length(3.6)
	var here:Vector3=reported_position()
	var to:Vector3=here-a.position
	var look:Vector3=(to*FLAT).normalized()
	var span:=to.length()
	var arm:Dictionary=ARMS[a.arm]
	a.jolt=maxf(0.,a.jolt-dt*6.)
	a.pitch=lerpf(a.pitch,clampf(atan2(to.y-.3,(to*FLAT).length()),-.8,1.15),1.-exp(-dt*9.))
	if a.cover and (a.cover.broken or !a.cover.visible or a.cover.free_fall or a.cover.speed>1. or a.cover.wear>.8 or span>64. or a.cover.position.distance_squared_to(a.position)>324.):a.cover=null
	if !a.cover and g.pop._clock>a.check_at:
		a.check_at=g.pop._clock+1.6
		var near:=256.
		for c in g.pop.cars:
			if !c.visible or c.broken or c.free_fall or c.speed>.2 or c.wear>.6 or (!c.war and !c.parked and !c.moved):continue
			var d:float=c.position.distance_squared_to(a.position)
			if d<near and span<60.:
				near=d
				a.cover=c
	var go:=Vector3.ZERO
	var settled:=true
	if a.cover:
		var c=a.cover
		var d:Vector3=((here-c.position)*FLAT).normalized()
		var along:float=absf(d.dot(c.basis.z))
		var across:float=absf(d.dot(c.basis.x))
		var deep:float=along*c.length*.5+across*c.width*.5+.62
		var offset:float=a.perch
		if c.height>.95: # too tall to fire over: lean out at the ends
			offset=(1. if a.perch>0. else -1.)*(across*c.length*.5+along*c.width*.5+.35+absf(a.perch)*.5)
		go=(c.position-d*deep+d.cross(Vector3.UP)*offset-a.position)*FLAT
		settled=go.length()<.6
	elif span>30.:go=look*20.
	elif span<8.:go=-look*3.
	else:go=look.cross(Vector3.UP)*sin(g.pop._clock*1.1+a.slot*1.15)*1.5
	var open:bool=a.cover!=null and !settled and go.length()>2.
	if open or span>arm.reach:
		a.duck=move_toward(a.duck,0.,dt*4.)
		a.raised=move_toward(a.raised,0.,dt*4.)
		return go.normalized()*minf(5.4,go.length()*3.)
	a.mode=2.
	a.raised=move_toward(a.raised,1.,dt*4.5)
	a.heading=look
	# heads down between shots, up just before the next one
	var low:=1. if a.cover and settled and a.cooldown>.5 else .22 if a.cover else 0.
	a.duck=move_toward(a.duck,low,dt*4.)
	if a.cooldown<0. and volley<=0. and !g.sue.disabled(a):
		var from:Vector3=a.position+Vector3.UP*(1.43-.4*a.duck)+look*.62
		var chest:Vector3=here+Vector3.UP*1.12
		if g.trace(from,chest):a.cooldown=rng.randf_range(.5,1.)
		elif g.pop.jinxed and span<42.:
			a.recoil=.4
			g.pop.misfire.emit(from)
			a.cooldown=rng.randf_range(arm.rest[0],arm.rest[1])*FOOT_PAUSE
		else:
			volley=FOOT_GAP
			a.jolt=1.
			g.fx.flash(from+look*.3,.7,g.fx.GOLD,.9)
			if a.arm=="law":_aim_rocket(from+look*.4,chest,38.,4.6,19.,20.)
			else:g._shot(from,chest,arm.hurt,_miss(arm.miss))
			a.burst+=1
			if a.burst<arm.burst:a.cooldown=FOOT_GAP
			else:
				a.burst=0
				a.cooldown=rng.randf_range(arm.rest[0],arm.rest[1])*FOOT_PAUSE
	return Vector3.ZERO if a.cover and settled else go.limit_length(1.8)

# ---- tanks ----

func _gunner(a,dt:float):
	a.cooldown-=dt
	var pin:Vector3=a.vehicle_transform()*(RING+PIN)
	var to:Vector3=reported_position()+Vector3.UP*1.1-pin
	if !seen or g.sue.disabled(a) or to.length()>sight_range(a) or g.trace(pin,pin+to):
		a.aim=-1.
		_aim_bias.erase(a)
		return
	if a.aim>=0.:to+=_aim_bias.get(a,Vector3.ZERO)
	var local:Vector3=a.basis.inverse()*to
	var want:=atan2(-local.x,-local.z)
	a.turret=rotate_toward(a.turret,want,dt*.95)
	a.pitch=move_toward(a.pitch,clampf(atan2(local.y,Vector2(local.x,local.z).length()),-.12,.62),dt*.7)
	var on:bool=absf(angle_difference(a.turret,want))<.05 and to.length()>7. and local.y<=Vector2(local.x,local.z).length()*tan(.62)
	if a.aim<0.:
		if a.cooldown<0. and on:
			a.aim=.95
			_aim_bias[a]=_scatter(to,6.)
			g.sound.cue("metal",pin,.5,.62)
		return
	a.aim-=dt
	var bore:Vector3=a.basis*(Basis(Vector3.UP,a.turret)*(Basis(Vector3.RIGHT,a.pitch)*Vector3.FORWARD))
	var muzzle:Vector3=pin+bore*4.7
	# The rocket follows the bore, including the miss offset chosen at the start of the warning.
	g.fx.line(muzzle,muzzle+bore*minf(60.,to.length()),.012,g.fx.GOLD,.25+.5*(1.-a.aim))
	if a.aim>0.:return
	a.cooldown=rng.randf_range(4.2,6.4)*PAUSE
	a.aim=-1.
	_aim_bias.erase(a)
	_launch_rocket(muzzle,bore*56.,6.,27.,26.)
	g.fx.blast(muzzle,2.2,g.fx.GOLD,.8)

## The crowd draws its cars; the turret and barrel ride on top.
func turret(a,xf:Transform3D,data:Color,far:bool):
	if a.model!="tank":return
	var lod:=1 if far else 0
	var top:=xf*Transform3D(Basis(Vector3.UP,a.turret),RING)
	g.pop._put(_turret[lod],top,data,Color.WHITE)
	g.pop._put(_barrel[lod],top*Transform3D(Basis(Vector3.RIGHT,a.pitch),PIN),data,Color.WHITE)

func hold(a,xf:Transform3D):g.pop._put(_guns[a.arm],xf,Color.WHITE,Color.WHITE)

func open():
	for b in _guns.values()+_turret+_barrel:b[1]=0

func close():
	for s in shells:
		if s[6]:g.pop._put(_guns.missile,Transform3D(Basis.looking_at(s[1],Vector3.UP if absf(s[1].normalized().y)<.98 else Vector3.RIGHT).scaled(Vector3.ONE*.62),s[0]),Color.WHITE,Color.WHITE)
	for b in _guns.values()+_turret+_barrel:
		b[0].visible_instance_count=mini(b[1],b[0].instance_count)
		b[2].visible=b[1]>0

# ---- rockets ----

func _aim_rocket(from:Vector3,at:Vector3,speed:float,radius:float,push:float,hurt:float):
	var to:=at-from
	_launch_rocket(from,(to+_scatter(to,radius)).normalized()*speed,radius,push,hurt)

func _launch_rocket(from:Vector3,velocity:Vector3,radius:float,push:float,hurt:float):
	shells.append([from,velocity,4.5,radius,push,hurt,true])
	g.sound.cue("launch",from,.62,1.3)

func _fly(dt:float):
	for i in range(shells.size()-1,-1,-1):
		# A lethal hit can clear all remaining projectiles mid-loop.
		if shells.is_empty():break
		var s=shells[i]
		var next:Vector3=s[0]+s[1]*dt
		var hit=g.trace(s[0],next)
		var chest:Vector3=g.pop._player+Vector3.UP
		var pass_:=Geometry3D.get_closest_point_to_segment(chest,s[0],next)
		s[2]-=dt
		if g.invisible and g.sue.active("deflect") and pass_.distance_squared_to(chest)<10.:
			shells.remove_at(i)
			g.sound.cue("sue_shield",pass_,.72,.84)
			g.sue.shoot(pass_,g.magic.aim,2)
			continue
		if hit or pass_.distance_squared_to(chest)<1.7 or s[2]<=0. or next.y<g.city.SEA-1.:
			shells.remove_at(i)
			burst(hit.position if hit else pass_,s[3],s[4],s[5])
			continue
		s[0]=next
		g.fx.flash(next,2.,g.fx.GOLD,.9)
		g.fx.puff(next-s[1]*.012,-s[1]*.05,.34,.8,Color(.72,.7,.68),.5,.5)

## An explosion the player did not cause: it wrecks the street, throws people about, and earns nothing.
func burst(at:Vector3,radius:float,push:float,hurt:float,visual_radius:=0.):
	muted=true
	var size:=maxf(radius,visual_radius)
	g.fx.blast(at,size,g.fx.GOLD,1.2)
	g.fx.dust(at,size*.8,6)
	g.sound.cue("blast",at,.86,1.08)
	g.city.damage(at,radius,push,false)
	for b in g.pop.units:
		if b.broken or !b.visible or b.world_hold:continue
		var d:Vector3=g.magic.mid(b)-at
		if d.length()<radius:g.pop.impulse(b,(d.normalized()+Vector3.UP*.7).normalized()*push*(1.15-d.length()/radius))
	muted=false
	var off:Vector3=g.magic.mana()-at
	if hurt>0. and off.length()<radius*1.1:
		var near:=1.-.6*off.length()/(radius*1.1)
		g.harm(hurt*near,at,(off.normalized()+Vector3.UP*.5).normalized()*push*near)

# ---- helicopters ----

func _hangar(style:String):
	var a:=Chopper.new()
	var air:Array=AIR[style]
	a.name="heli_%d"%units.size()
	a.kind="heli"
	a.style=style
	a.slot=units.size()
	a.radius=3.
	a.height=2.
	for tag in ["broken","hostile","wrecked"]:a.set_meta(tag,false)
	a.set_meta("kind","heli")
	g.pop.add_child(a)
	var skin:=_look("res://assets/war/%s_t.res"%air[0])
	for part in ["","_rotor","_tail"]:
		var n:=MeshInstance3D.new()
		n.mesh=load("res://assets/war/%s%s.res"%[air[0],part])
		n.material_override=skin
		a.add_child(n)
		if part=="_rotor":
			n.position=air[1]
			a.rotor=n
		elif part=="_tail":
			n.position=air[2]
			a.tail=n
	g.pop.targets.append(a)
	units.append(a)
	_leave(a)

func _leave(a):
	a.yaw=0.
	a.basis=Basis.IDENTITY
	a.world_hold=AWAY
	a.away=rng.randf_range(5.,8.)
	a.visible=false
	a.broken=true
	a.hostile=false
	a.free_fall=false
	a.buoyancy=0.
	a.vel=Vector3.ZERO
	a.dying=-1.
	a.set_meta("hostile",false)
	a.set_meta("broken",true)
	g.magic.arts.detach(a)
	if g.magic.grab==a:g.magic.cancel_hold()

func _scramble(style:String,here:Vector3)->bool:
	for a in units:
		if a.style!=style or a.world_hold!=AWAY or a.away>0.:continue
		for trial in 8:
			var p:Vector3=here+Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(95.,130.)
			p.y=maxf(here.y+22.,g.city.roof_at(p)+12.)
			if trial<6 and g.pop._in_view(p,8.):continue
			a.position=p
			a.vel=((here-p)*FLAT).normalized()*18.
			a.orbit=atan2(p.z-here.z,p.x-here.x)
			a.drift=rng.randf_range(.1,.22)*(1. if rng.randf()<.5 else -1.)
			a.span=rng.randf_range(24.,38.)
			a.above=rng.randf_range(8.,17.)
			a.yaw=g.pop._yaw(a.vel.normalized())
			a.basis=Basis(Vector3.UP,a.yaw)
			a.cooldown=rng.randf_range(3.,5.)
			a.strength=AIR[style][3]
			a.order=""
			a.burst=0
			a.airborne=0.
			a.world_hold=0
			a.broken=false
			a.hostile=true
			a.set_meta("hostile",true)
			a.set_meta("broken",false)
			a.visible=true
			return true
	return false

func _pilot(a,dt:float,here:Vector3):
	if a.world_hold==AWAY:
		a.away-=dt
		return
	if a.world_hold:return
	if a.broken: # dissolved by a spell
		_leave(a)
		return
	a.damage_cd=maxf(0.,a.damage_cd-dt)
	a.reform=minf(1.,a.reform+dt*3.)
	a.rotor.rotate_y(dt*(26. if a.dying<0. else 13.))
	a.tail.rotate_x(dt*31.)
	var core:Vector3=a.position+Vector3.UP*2.
	var plunge:bool=core.y<=g.city.SEA+1. and g.city.open_water(core)
	if plunge:a.strength=0.
	if a.strength<=0. and a.dying<0.:
		a.dying=rng.randf_range(2.2,3.4)
		a.hostile=false
		a.set_meta("hostile",false)
		g.sound.cue("metal",core,.8,.6)
	if a.dying>=0.:
		# tail gone: round and round, all the way down
		a.dying-=dt
		a.yaw+=dt*(3.+3.*(3.4-a.dying))
		a.vel=a.vel.lerp(Vector3(a.vel.x*.6,-24.,a.vel.z*.6),1.-exp(-dt*1.1))
		if rng.randf()<dt*40.:g.fx.puff(core,Vector3.UP*2.,1.1,1.3,Color(.12,.12,.13),.75,.6)
		var hit=g.trace(core,core+a.vel*dt+a.vel.normalized()*1.4)
		if hit or a.dying<=0. or core.y<g.city.SEA+1.:
			if plunge:g.city.splash.emit(Vector3(core.x,g.city.SEA,core.z),1.5)
			# The large blast normally leaves its centre clear. Fill the
			# fuselage with fire as the model disappears, then let it cool.
			g.fx.flash(core,18.,g.fx.GOLD,1.35)
			# Start past the smoke shader's fade-in on the very frame the
			# model goes away. Cover the nose, cabin and tail of each airframe.
			var tail:Vector3=a.tail.global_position
			for spot in [core-a.basis.z*2.5,core,core.lerp(tail,.5),tail]:
				g.fx.puff(spot,Vector3.UP*2.5,7.5,1.4,Color(.13,.11,.11),.98,1.,.09)
			_leave(a)
			for i in 16:
				var v:=Vector3(rng.randf_range(-1.,1.),rng.randf_range(0.,1.3),rng.randf_range(-1.,1.)).normalized()*rng.randf_range(5.,15.)
				g.pop._fragment(core,v,Vector3(.7,.08,.4)*rng.randf_range(.4,1.5),Color("2a2c30"),i%2,rng.randf_range(3.,6.),g.city.floor_at(core))
			burst(core,8.,30.,14.,16.)
			earn(60.,core)
			return
	elif a.buoyancy>0.:
		a.buoyancy=maxf(0.,a.buoyancy-dt)
		a.vel=((a.point-a.position)*7.).limit_length(60.)
		a.yaw+=dt*1.4
	elif a.free_fall:
		# knocked sideways: it fights for control before coming back
		a.airborne+=dt
		a.yaw+=dt*4.*(1.-a.airborne/1.3)
		a.vel*=exp(-dt*1.5)
		var hit=g.trace(core,core+a.vel*dt+a.vel.normalized()*2.)
		if hit:
			if a.vel.length()>9.:a.strength-=2.
			a.vel=a.vel.bounce(hit.normal)*.4
		if a.airborne>1.3:
			a.free_fall=false
			a.airborne=0.
	else:
		a.orbit+=dt*a.drift
		if g.invisible:here=reported_position()
		var last:Vector3=here if seen else _search_center
		var want:Vector3=last+Vector3(cos(a.orbit),0.,sin(a.orbit))*a.span
		want.y=maxf(last.y+a.above,maxf(g.city.SEA,g.city.roof_at(want))+8.)
		var pull:Vector3=((want-a.position)*.9).limit_length(27.)
		for b in units:
			if b!=a and b.world_hold==0 and b.position.distance_squared_to(a.position)<260.:pull+=(a.position-b.position).normalized()*9.
		# climb over a building instead of flying into it
		if g.trace(core,core+a.vel*1.1):pull=Vector3(pull.x*.15,16.,pull.z*.15)
		a.vel=a.vel.lerp(pull,1.-exp(-dt*1.5))
		var to:Vector3=last+Vector3.UP-core
		if seen and (to*FLAT).length_squared()>.01:a.yaw=rotate_toward(a.yaw,g.pop._yaw((to*FLAT).normalized()),dt*1.7)
		else:a.yaw+=dt*.8*signf(a.drift)
		a.cooldown-=dt
		if seen and !g.sue.disabled(a) and a.cooldown<0. and volley<=0. and to.length()<=sight_range(a) and !g.trace(core,here+Vector3.UP):
			volley=.045
			var muzzle:=core+to.normalized()*2.6
			var target:Vector3=here+Vector3.UP+(Vector3.ZERO if g.sue.misdirecting() else g.body.velocity*.35)
			if a.style=="army":
				a.burst+=1
				var first:bool=a.burst%2==1
				muzzle+=a.basis.x*(1.7 if first else -1.7)
				_aim_rocket(muzzle,target,46.,4.4,18.,16.)
				a.cooldown=.34 if first else rng.randf_range(5.,7.5)*PAUSE
			else:
				_aim_rocket(muzzle,target,46.,4.4,14.,12.)
				a.cooldown=rng.randf_range(3.5,5.5)*PAUSE
	a.position+=a.vel*dt
	var flat:Vector3=Basis(Vector3.UP,-a.yaw)*a.vel
	var tilt:=Basis(Vector3.UP,a.yaw)*Basis(Vector3.RIGHT,clampf(flat.z*.014,-.3,.3))*Basis(Vector3.BACK,clampf(-flat.x*.017,-.4,.4))
	a.basis=a.basis.orthonormalized().slerp(tilt,1.-exp(-dt*4.))

# The six sigils mark the wanted level. Both light level and stroke weight
# change as they fill so the count remains legible against bright skies.
func draw(ui,row:Vector2):
	boss.bar(ui)
	var warm:=Color("ffd9bf")
	var ink:=Color("130c1ae3")
	var full:=runes==STEPS.size()
	var pulse:=.5+.5*sin(g.seconds*6.) if full and !boss.on else 0.
	var band:=PackedVector2Array([Vector2(-129,0),Vector2(-109,-23),Vector2(109,-23),Vector2(129,0),Vector2(109,23),Vector2(-109,23)])
	for k in band.size():band[k]+=row
	ui.draw_colored_polygon(band,ink)
	band.append(band[0])
	ui.draw_polyline(band,Color(ui.RED,.82) if full else Color(ui.A,.44),1.3,true)
	for i in STEPS.size():
		var at:=row+Vector2((i-2.5)*39.,0.)
		var lit:=i<runes
		var glow:=flare if i==runes-1 else 0.
		if lit:
			ui.kite(at,18.+glow*4.,Color("9b153e").lerp(Color("ee2f4f"),.38*glow+.25*pulse),true)
			ui.kite(at,18.+glow*4.,Color(ui.RED,.7+glow*.3),false)
		elif i==runes and progress()>.005:
			ui.arc(at,16.5,Color(ui.RED,.95),2.2,-PI*.5,TAU*progress()-PI*.5)
		for stroke in GLYPHS[i]:
			var line:=PackedVector2Array()
			for p in stroke:line.append(at+p*Vector2(8.25,10.25)*(1.+.2*glow))
			if lit:ui.draw_polyline(line,Color(ui.RED,.48),5.,true)
			ui.draw_polyline(line,warm.lerp(Color.WHITE,minf(1.,glow+.32*pulse)) if lit else Color(ui.W,.43),2.5 if lit else 1.6,true)
	var tally:=str(floori(points))+"  /  "+str(int(STEPS[runes])) if !full else str(floori(points))+"  PTS"
	if finale>=0.:tally+="    "+str(maxi(1,ceili(finale)))+"s"
	if runes>0 and !boss.on:tally=("SEEN" if seen else "SEARCHING   %ds"%ceili(FORGET-unseen))+"    Â·    "+tally
	var half:float=ui.bold.get_string_size(tally,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x*.5+16.
	ui.draw_rect(Rect2(row+Vector2(-half,23),Vector2(half*2.,27.)),ink)
	ui.center(tally,row+Vector2(0.,43.),18,warm if full else ui.W,ui.bold)
