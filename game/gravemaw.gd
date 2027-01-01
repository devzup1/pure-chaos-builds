extends RefCounted
## Sixth rune encounter. The stunt timeline shares the live city, camera and combat rig.
const WORDMARK:Texture2D=preload("res://assets/gamma/hulk_title.png")
# Crop between the two lines for the compact name above the health bar.
const HULK_REGION:=Rect2(0,184,1859,662)
const DEFEATED:Texture2D=preload("res://assets/gamma/hulk_defeated.png")
const DEFEATED_REGION:=Rect2(0,146,2172,462)
const FULL:=1560.
const PULL:=26.              # gravity on its own body
const BOUNCES:=3
const SLIDE_DRAG:=24.        # lose horizontal speed on the ground, in m/s²
const ROCK:=82.              # metres per second. The wind-up is the warning, not the flight
const HEAVY:=74.             # a car
const REACH:=62.             # further than this he comes for her instead of waiting
const CHARGE:=56.            # metres per second, through whatever stands in between
const AWAY:=9                # world_hold while it is not here, so no spell can touch it
const FLAT:=Vector3(1.,0.,1.)
const BULK:=1.15             # his size against the model as it was animated
const SKIN:=.62 # from the middle of his chest to the skin
const CORE:=Vector3(0.,2.5*BULK,0.)
const REVEAL:=5.9            # Banner is gone and the music hits
const SMASH:=3.04            # the fists land, on the second word
const SMASH_REACH:=38.
const TRACK:=8.              # metres per second he can bend a jump towards her
const PUNCH_BEAT:=Rig.BEATS.punch[0]
const PUNCH_START:=.34
const PUNCH_END:=.54
const PUNCH_RADIUS:=1.45 # fist and player collision radii combined
const ROAR:=8.55             # the roar begins
const CLAP:=13.05            # the palms meet
const ARRIVE:=15.8
const END:=10.4
const GAMMA:=Color(.28,1.,.095)
const Rig=preload("res://gravemaw_rig.gd")
var wrath=preload("res://gravemaw_wrath.gd").new() # rage, the charged clap, the torn-off wall

class Giant extends "res://population.gd".Citizen:
	pass

var g
var unit:Giant
var rig
var gamma=preload("res://gamma.gd").new()
var _loud:=0.                # how hard the first roar shakes the camera and smears the picture
var on:=false                # it is here, in a scene or in the fight
var scene:=""                # arrive, end
var time:=0.
var filmed:=false
var life:=FULL
var shown:=1.                # the bar's slower ghost
var state:="idle"
var clock:=0.                # seconds in this state
var rest:=0.                 # until the next attack
var vel:=Vector3.ZERO
var yaw:=0.
var lean:=0.                 # tumbling, about the middle of the body
var grounded:=true
var poise:=0.                # cannot be thrown again while this runs
var spell_push:=Vector3.ZERO
var soaked:=0.               # just been in the bay: until this runs out no blow can put him there again
var drags:=false             # whether the last catch was dragged along the road
var last:=""
var plan:={}                 # what the current attack needs
var item=null                # a car in its hands
var carrying:=false          # a rock in its hands
var holding:=false           # the hero in its hands
var rocks:=[]                # [node, velocity, seconds]
var thrown:=[]               # [car, seconds]
var _spare:=[]
var _seen:=Vector3.ZERO      # the hero's velocity, smoothed
var _turned:=Vector3.ZERO    # and how it is changing
var _shove:=0.
var _carve:=0.
var banner
var wall:MeshInstance3D
var _step:=0                 # beats of a scene already played
var _size:=1.                # his height while he grows, on a spring
var _size_v:=0.
var _swell:=1.               # and where that spring is heading
var _blasts:=[]              # destruction still to spread: [seconds left, middle, radius, force]
var _side:=1.
var _spot:=Vector3.ZERO      # where the hero stands in the last scene
var _hulk_start:=Vector3.INF
var _wanda_start:=Vector3.INF
var _wanda_flying:=false
var rng:=RandomNumberGenerator.new()

func setup(main):
	g=main
	wrath.setup(self)
	g.add_child(gamma)
	gamma.setup(g)
	rng.randomize()

func _build():
	unit=Giant.new()
	unit.name="Hulk"
	unit.kind="boss"
	unit.radius=1.9*BULK
	unit.height=CORE.y
	for tag in ["broken","hostile","wrecked"]:unit.set_meta(tag,false)
	unit.set_meta("kind","boss")
	g.pop.add_child(unit)
	banner=preload("res://banner.gd").new()
	g.pop.add_child(banner)
	banner.setup()
	banner.hide()
	wall=MeshInstance3D.new()
	var slab:=BoxMesh.new()
	slab.size=Vector3(6.,3.7,.76)
	wall.mesh=slab
	var concrete:=StandardMaterial3D.new()
	concrete.albedo_color=Color("767270")
	wall.material_override=concrete
	g.pop.add_child(wall)
	wall.visible=false
	rig=Rig.new()
	unit.add_child(rig)
	rig.beat.connect(_beat)
	rig.step.connect(_stomp)
	rig.tread.connect(_tread)
	wrath.prepare_wall()
	g.pop.targets.append(unit)
	for i in 4:
		var n:=Node3D.new()
		g.pop.add_child(n)
		for k in 3:rig._mesh(n,rig.mats,[[k%2,Vector3(rng.randf_range(-.5,.5),rng.randf_range(-.4,.4),rng.randf_range(-.5,.5)),Vector3(1.7,1.4,1.6)*(1.-.2*k),rng.randf_range(-40.,40.)]],[[Vector3(-.6,.2,.3),Vector3(-1.4,.9,.7),.05]] if k==0 else [])
		n.visible=false
		_spare.append(n)
	hide()

func hide():
	if scene=="arrive":g.hero.visible=true
	if scene!="":g.magic.cinema=0.
	if banner:banner.hide()
	if wall:wall.visible=false
	gamma.clear()
	if g and g.sound:g.sound.stop_hulk()
	if g and g.fx:
		g.fx.haze=1.
		g.fx.stage=null
		g.shock.tint=g.sue.BLUE if g.invisible else g.shock.CHAOS
		_loud=0.
		_deafen(0.)
		g.city.stage=Vector3.INF
	if rig:
		rig.end_arrival()
		rig.dissolve=0.
		rig.flash=0.
	if carrying and plan.has("rock"):_stow(plan.rock)
	on=false
	scene=""
	life=FULL
	spell_push=Vector3.ZERO
	soaked=0.
	if holding:_let_go(Vector3.ZERO)
	if item and is_instance_valid(item) and item.world_hold==4:item.world_hold=0
	item=null
	carrying=false
	thrown.clear()
	_blasts.clear()
	wrath.clear()
	if !unit:return
	unit.visible=false
	unit.world_hold=AWAY
	unit.hostile=false
	unit.set_meta("hostile",false)
	for r in rocks:_stow(r[0])
	rocks.clear()
	g.magic.arts.detach(unit)

func _stow(n:Node3D):
	n.visible=false
	if !n in _spare:_spare.append(n)

func fighting()->bool:return on and scene==""
func busy()->bool:return scene!="" and filmed
func filming()->bool:return busy()
func music()->bool:return on and (scene!="arrive" or time>REVEAL-g.sound.LEAD) and (scene!="end" or time<6.2)
func pace()->float:
	if scene=="arrive":
		# the reveal hangs for a breath, and so does the clap
		if time>REVEAL+.03 and time<REVEAL+.2:return .35
		return .3 if time>CLAP and time<CLAP+.5 else 1.
	return .45 if time>6.1 and time<6.9 else 1.
func core()->Vector3:return unit.position+CORE

# ---- numbers ----

## Metres to the water, whichever shore it is on.
func _dry(p:Vector3)->float:return g.city.inland(p.x,p.z)
func _floor(p:Vector3)->float:return g.city.floor_at(p+Vector3.UP*2.6)
func _easy(a:float,b:float,kind:String)->float:return Rig.bezier(clampf((time-a)/(b-a),0.,1.),Rig.EASE[kind])
func _fury()->float:return 1. if life<FULL*.45 or wrath.surge>0. else 0.

## Where the hero will be. She is read like a ball in flight: speed, and which way that speed is bending.
func _ahead(t:float)->Vector3:
	if g.tumble>=0.:
		var falls:Vector3=g.body.position+Vector3.UP+g.body.velocity*t+Vector3.DOWN*12.*t*t
		falls.y=maxf(falls.y,g.city.street_y(falls.x,falls.z)+.9)
		return falls
	var p:Vector3=g.body.position+Vector3.UP+_seen*t+_turned*.5*pow(minf(t,.7),2.)
	p.y=maxf(p.y,g.city.street_y(p.x,p.z)+.9)
	return p

func _flight(a:Vector3,b:Vector3,t:float,pull:float)->Vector3:return (b-a)/t+Vector3.UP*.5*pull*t

# ---- arrival ----

# Cast against actual ground-floor walls. A façade that has already
# been opened or destroyed is never assumed to be solid.
func _stage_site(here:Vector3):
	var best:=INF
	var front:=Vector3.BACK
	var base:=Vector3.ZERO
	for building in g.city.buildings:
		if building.lost:continue
		var c:Vector2=building.rect.get_center()
		var centre:=Vector3(c.x,0.,c.y)
		if (centre-here*FLAT).length()>minf(100.,best+52.):continue
		for n:Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]:
			var along:=n.cross(Vector3.UP)
			var half:float=(building.rect.size.x if n.x else building.rect.size.y)*.5
			var span:float=(building.rect.size.y if n.x else building.rect.size.x)*.5
			var p:=centre+n*half
			var reach:float=clampf((here-p).dot(along),-span+4.,span-4.)
			p+=along*reach
			var distance:float=absf((here*FLAT-p).length()-24.)
			if distance>best or _dry(p)<15.:continue
			var start:=p+Vector3.UP*1.25
			var hit:Dictionary=g.trace(start+n*2.,start-n*.8)
			if !hit or hit.normal.dot(n)<.96:continue
			var pos:Vector3=hit.position*FLAT+n*.85
			if g.city.building_at(pos.x+n.x*8.,pos.z+n.z*8.,3.):continue
			if g.trace(pos+Vector3.UP,pos+n*9.+Vector3.UP):continue
			if g.trace(pos+Vector3.UP*2.,pos+along*5.+Vector3.UP*2.):continue
			var score:=distance
			if g.trace(pos+n*2.+Vector3.UP*2.,here+Vector3.UP):score+=6.
			for car in g.pop.cars:
				if car.visible and car.position.distance_squared_to(pos+n*3.)<24.:score+=18.
			if score<best:
				best=score
				base=pos
				front=n
	if best==INF:
		# If the district is already levelled, use a broken wall from
		# the rubble for the impact without creating invisible collision.
		base=(here*FLAT).limit_length(260.)
		base.x=roundf(base.x/60.)*60.
		wall.position=base+Vector3(0.,1.8,-1.22)
		wall.visible=true
	base.y=g.city.street_y(base.x,base.z)
	yaw=g.pop._yaw(front)
	unit.position=base
	unit.rotation=Vector3(0.,yaw,0.)
	banner.transform=unit.transform

func arrive():
	if on:return
	if !unit:_build()
	_stage_site(g.body.position)
	_prepare_fight()
	scene="arrive"
	filmed=true
	shown=0.
	unit.visible=false
	unit.world_hold=AWAY
	rig.begin_arrival()
	_size=.5
	_size_v=0.
	_swell=.53
	banner.pose(0.)
	_free_hero()
	g.magic.cinema_length=ARRIVE
	g.magic.cinema=ARRIVE

func _prepare_fight():
	on=true
	time=0.
	_step=0
	life=FULL
	poise=0.
	soaked=0.
	drags=false
	last=""
	lean=0.
	vel=Vector3.ZERO
	unit.vel=Vector3.ZERO
	_seen=Vector3.ZERO
	_turned=Vector3.ZERO
	_shove=0.
	_carve=0.
	_go("idle")
	grounded=true
	unit.damage_cd=0.
	rig.pace=0.
	rig.gaze=Vector2.ZERO
	rig.rage=0.
	rig.maw=0.
	rig.flash=0.
	rig.dissolve=0.
	rig.transform=Transform3D.IDENTITY
	_blasts.clear()
	wrath.clear()

## Spells, wheel, hosts and grips end where a scene begins.
func _free_hero():
	g.magic.unhost()
	g.magic.cancel_hold()
	if g.wheel:g._close_wheel(false)
	g.lift_time=0.
	g.lift_here=null
	g.steady()

func _arrival(dt:float):
	var face:Vector3=-unit.basis.z
	var at:Vector3=banner.position
	banner.pose(time)
	if time>REVEAL+.05:banner.visible=false # the flash covers the change
	if _due(0,.80):
		g.wanted.burst(at+face*6.5+Vector3.UP*.35,4.8,22.,0.)
		g.fx.kick=.20
	if _due(1,1.32):
		var hit:=at-face*.82+Vector3.UP*1.15
		g.fx.dust(hit,1.45,6)
		_shards(hit,9)
		g.sound.cue("crash",hit,.95,.81)
		g.fx.kick=.16
	if _due(2,1.92):
		g.sound.cue("land",at,.92,.78)
		g.fx.dust(at,1.2,4)
	if _due(3,4.53):
		g.sound.cue("rumble",at,.68,.76)
		gamma.crack(at+face*.5,1.7)
	# his pulse, out of control: every beat runs through the street and cracks it
	for i in 3:
		if _due(4+i,[4.86,5.27,5.6][i]):
			var hard:=.5+.25*i
			g.sound.cue("pulse",at,.9+.1*i,.62-.05*i)
			g.sound.cue("masonry",at,.4+.2*i,.7)
			gamma.crack(at+face*.5,2.6+1.7*i)
			g.shock.boom(heart(),.16+.07*i,.55)
			g.fx.dust(at,2.+1.2*i,4+2*i)
			g.city.damage(at+face*1.4+Vector3.UP*.1,1.6+.7*i,12.+5.*i)
			g.fx.kick=maxf(g.fx.kick,.08+.05*i)
			g.pop.panic(at,24.+12.*i)
	if time>4.6 and time<8.65:
		var charge:=smoothstep(4.6,5.92,time)*(1.-smoothstep(6.22,8.65,time))
		var chest:=heart()
		var swell:=smoothstep(5.57,5.99,time)*(1.-smoothstep(6.16,6.79,time))
		g.fx.light(chest+face*1.2,1.+3.4*charge,6.,GAMMA)
		g.fx.flash(chest,1.4+3.*swell,GAMMA,.5*swell)
		gamma.dose=maxf(gamma.dose,.25+.75*charge)
		for i in 2: # it gathers in him
			var way:=Vector3(rng.randfn(0.,1.),rng.randfn(0.,.7),rng.randfn(0.,1.)).normalized()
			if time<REVEAL and rng.randf()<dt*70.*charge:g.fx.mote(chest+way*2.6,-way*5.2,rng.randf_range(.03,.07),.46,gamma.PALE)
		gamma.fume(chest,.7 if time<REVEAL else 1.6,charge,dt)
	if _due(7,REVEAL):
		# it breaks out of him: the wall at his back goes, and the street in front
		unit.visible=true
		rig.snap_to("hunch")
		rig.play("grow")
		_quake(at+Vector3.UP*1.4-face*1.6,[[0.,6.5,48.],[.1,10.,38.]],1.1)
		gamma.xray()
		gamma.burst(at+Vector3.UP*1.28,7.,1.)
		gamma.wall(at,19.,.9,5.)
		gamma.crack(at+face*.5,9.)
		g.fx.shake(.16)
		_throw_out(at,17.,30.)
		g.sound.cue("blast",at,1.,.62)
		g.sound.cue("thunder",at,.9,.7)
	# three surges, each one overshooting and settling before the next
	_size_v+=((_swell-_size)*150.-_size_v*8.4)*minf(dt,.03)
	_size+=_size_v*minf(dt,.03)
	var grow:=clampf((_size-.53)/.47,0.,1.)
	unit.position=at+face*(.2+smoothstep(0.,1.,grow)*1.66)
	rig.flash=maxf(move_toward(rig.flash,0.,dt*2.2),maxf(1.-smoothstep(6.04,6.93,time),clampf(absf(_size_v)*.4,0.,.5)))
	if time>REVEAL and time<ROAR+3.4:
		# what is left of it crawls over him and boils off
		var hot:=1.-smoothstep(7.6,ROAR+3.4,time)
		gamma.dose=maxf(gamma.dose,.35*hot)
		gamma.fume(rig.face()-Vector3.UP*_size*1.1,1.5*_size,.35+.65*rig.flash,dt)
	if time>REVEAL:rig.rage=maxf(.45,grow*.8)
	if time>6.05 and time<6.7 or time>7.7 and time<8.3:rig.maw=move_toward(rig.maw,.85,dt*7.)
	elif time>ROAR+.72 and time<ROAR+3.05:_bellow(dt)
	else:rig.maw=move_toward(rig.maw,0.,dt*4.)
	if _due(8,ROAR):rig.play("roar")
	if _due(9,CLAP-Rig.BEATS.clap[0]):rig.play("clap")
	if time>=ARRIVE:
		rig.end_arrival()
		_hulk_start=unit.position
		_wanda_start=g.body.position
		_wanda_flying=g.flying
		_begin_combat()

func heart()->Vector3:return banner.position+Vector3.UP*1.05-unit.basis.z*.45

func _begin_combat():
	g.wanted.stand_down()
	g.wanted.shells.clear()
	wall.visible=false
	scene=""
	g.hero.visible=true
	unit.visible=true
	unit.world_hold=0
	unit.hostile=true
	unit.set_meta("hostile",true)
	rest=1.4
	g.safe=1.2
	g.camera_cut=true
	g.magic.cinema=0.
	g.face((core()-g.body.position).normalized())

## Replay the fight in the live district, after the entrance has finished.
func retry():
	var cars:=thrown.map(func(row):return row[0])
	if carrying and item:cars.append(item)
	hide()
	for car in cars:
		if !is_instance_valid(car) or car.broken or car.sinking or car.world_hold:continue
		car.vel=Vector3.ZERO
		car.flung=-9.
		car.free_fall=true
	_prepare_fight()
	shown=1.
	filmed=false
	# An encounter started directly in combat has no filmed opening.
	if _hulk_start==Vector3.INF:
		_hulk_start=_ashore(unit.position)
		_wanda_start=_ashore(_hulk_start+Vector3.BACK*24.)
	unit.position=_hulk_start
	unit.position.y=_floor(unit.position)
	g.body.position=_wanda_start
	# Probe with the same capsule and supports she walks on. If the roof
	# collapsed, let her hover over the gap at the original height.
	g.contacts.refresh(g,_wanda_start,Vector3.DOWN*.5)
	g.flying=_wanda_flying or !g.body.test_move(g.body.global_transform,Vector3.DOWN*.5)
	g.flight_time=.5 if g.flying else 0.
	yaw=g.pop._yaw(((g.body.position-unit.position)*FLAT).normalized())
	unit.rotation=Vector3(0.,yaw,0.)
	rig.aloft=false
	rig.snap_to("stand")
	_begin_combat()

## Destruction that spreads outward from a point, ring by ring. The rows: seconds, metres, force.
func _quake(at:Vector3,rings:Array,boom:float):
	for r in rings:_blasts.append([r[0],at,r[1],r[2]])
	g.shock.boom(at,boom,.9)
	if scene!="arrive":
		for i in 3:g.fx.wave(at,rings[-1][1]*(1.1+.6*i),GAMMA,.5+.22*i)
	g.fx.dust(at,rings[-1][1]*.6,14)
	g.fx.kick=maxf(g.fx.kick,.18+.1*boom)

func _spread(dt:float):
	for i in range(_blasts.size()-1,-1,-1):
		var b:Array=_blasts[i]
		b[0]-=dt
		if b[0]>0.:continue
		_blasts.remove_at(i)
		g.city.damage(b[1],b[2],b[3],true)
		if scene=="arrive":g.city.kit.fell(b[1],b[2]*1.9,b[3]) # no tree stands through this
		g.sound.cue("masonry",b[1],1.,.7)

## Everything loose nearby is hurled away from him.
func _throw_out(at:Vector3,reach:float,force:float):
	g.wanted.muted=true
	for a in g.pop.units:
		if a.broken or !a.visible or a.world_hold:continue
		var d:Vector3=a.position-at
		if d.length()>reach:continue
		var near:=1.-.65*d.length()/reach
		if a.kind=="prop" and near>.75:g.pop.shatter(a)
		else:g.pop.impulse(a,((d*FLAT).normalized()+Vector3.UP*rng.randf_range(.45,.85)).normalized()*force*near)
	g.wanted.muted=false

func _due(n:int,when:float)->bool:
	if _step!=n or time<when:return false
	_step+=1
	return true

## A pressure front from the roar, followed by gamma-lit debris.
func _bellow(dt:float):
	rig.maw=move_toward(rig.maw,1.,dt*9.)
	rig.rage=1.
	var mouth:Vector3=rig.furnace()
	plan.ring=plan.get("ring",0.)-dt
	if plan.ring<=0.:
		plan.ring=.2
		if scene=="arrive":
			gamma.wall(unit.position,30.,.8,4.6)
			_loud=1. if !plan.has("front") else maxf(_loud,.8)
			rig.flash=.42
			for i in 2:g.fx.puff(mouth,(-unit.basis.z+Vector3(rng.randfn(0.,.3),rng.randf_range(-.35,0.),0.))*rng.randf_range(5.,9.),.3,.6,Color(.12,.5,.05),.2)
			gamma.beat()
			for i in 9:g.fx.mote(mouth-unit.basis.z*rng.randf_range(.1,1.6)+Vector3(rng.randfn(0.,.25),rng.randfn(-.1,.2),0.),(-unit.basis.z+Vector3(rng.randfn(0.,.35),rng.randfn(-.1,.25),rng.randfn(0.,.35)))*rng.randf_range(6.,15.),rng.randf_range(.03,.09),.5,gamma.PALE if i%2 else GAMMA,6.)
		else:
			g.fx.wave(mouth,16.,GAMMA,.65)
			g.fx.wave(unit.position+Vector3.UP*.1,22.,GAMMA,.8)
		g.fx.kick=maxf(g.fx.kick,.16)
		g.sound.cue("rumble",mouth,.8,.6)
		if scene=="arrive":
			# the sound itself does it: glass along both sides, then the cars start to slide
			plan.front=plan.get("front",0)+1
			var n:int=plan.front
			var side:=unit.basis.x*(1. if n%2 else -1.)
			var hit:Dictionary=g.trace(core(),core()+(side*1.1-unit.basis.z*.35*n).normalized()*46.+Vector3.UP*2.)
			if hit:
				_blasts.append([.05,hit.position,5.2+.25*n,26.])
				g.sound.cue("glass",hit.position,1.,.85)
			if n%3==1:
				_throw_out(unit.position,26.,17.)
			g.shock.boom(mouth,1.35,.62)
	if rng.randf()<dt*30.:g.fx.mote(unit.position+Vector3(rng.randf_range(-6.,6.),.1,rng.randf_range(-6.,6.)),Vector3.UP*rng.randf_range(3.,9.),.12,.9,GAMMA,9.)
	g.fx.light(mouth-unit.basis.z*1.4+unit.basis.x*1.1,3.85,11.,GAMMA)

## What the roar does to the picture: sharp fronts, a longer shutter, and everything around his face smeared outward.
func _deafen(much:float):
	g.shock.crest=1. if much>0. else 0.
	g.shock.spare=_outline
	g.shock.smear=much if g.motion_blur else 0.
	g.shutter.extra=1.+1.1*much

## Bone to bone, and how thick he is there: the waves leave him alone and bend only what is around him.
func _outline()->Array:
	var at:=func(i:int)->Vector3:return rig.skeleton.to_global(rig.skeleton.get_bone_global_pose(i).origin)
	var wide:float=at.call(19).distance_to(at.call(43))
	return [[1,14,.46],[19,43,.27],[15,17,.3],[19,20,.23],[20,21,.27],[43,44,.23],[44,45,.27],[2,3,.27],[3,4,.22],[7,8,.27],[8,9,.22]].map(func(p):
		var a:Vector3=at.call(p[0])
		var b:Vector3=at.call(p[1])
		return [a,b.lerp(a,-.75 if p[1] in [21,45] else -.2 if p[1]==17 else 0.),p[2]*wide]) # past the wrist to the knuckles

## A rough shake: straight jerks between random angles, fifty a second, the same at any frame rate.
func _jolt(cam:Camera3D):
	var t:=time*50.
	var turn:=Vector3.ZERO
	for i in 3:
		var from:=hash(Vector2i(int(t),i))%2001/1000.-1.
		var to:=hash(Vector2i(int(t)+1,i))%2001/1000.-1.
		turn[i]=lerpf(from,to,fposmod(t,1.))
	turn*=_loud*g.shake
	cam.rotate_object_local(Vector3.RIGHT,turn.x*.075)
	cam.rotate_object_local(Vector3.UP,turn.y*.075)
	cam.rotate_object_local(Vector3.BACK,turn.z*.06)

func _voice(pitch:=1.):
	g.sound.hulk_line("roar",3.58 if scene=="arrive" else 1.46,pitch,13. if scene=="arrive" else 0.)
	g.sound.cue("thunder",core(),.46,.67*pitch)
## The clap that clears the street.
func _clear_street():
	var at:=unit.position+Vector3.UP*1.6
	var hands_:=_hands()
	gamma.burst(hands_,11.,1.25)
	for i in 2:gamma.wall(unit.position,52.+i*26.,1.3+.5*i,9.-3.*i)
	gamma.crack(unit.position,30.)
	gamma.dose=1.
	g.fx.shake(.3)
	for i in 260: # it snows down on the street afterwards
		var p:=unit.position+Vector3(rng.randfn(0.,11.),rng.randf_range(2.,13.),rng.randfn(0.,11.))
		g.fx.mote(p,Vector3(rng.randfn(0.,.5),rng.randf_range(-1.4,-.4),rng.randfn(0.,.5)),rng.randf_range(.03,.08),rng.randf_range(1.5,4.),gamma.PALE if i%3 else GAMMA,.15)
	# the fronts on both sides of the street come down with it
	_quake(at+Vector3.UP*2.,[[0.,13.,62.],[.13,22.,50.],[.3,31.,40.]],2.4)
	_throw_out(unit.position,44.,46.)
	_break_fittings(unit.position,31.*1.9)
	g.fx.kick=.5
	g.sound.cue("collapse",at,1.,.72)
	g.sound.cue("blast",at,1.,.6)
	g.sound.cue("thunderclap",at,1.,.8)
	g.pop.panic(at,70.)
	for a in g.pop.people+g.pop.cars:
		if !(a.guard or a.war) or !a.visible or a.broken:continue
		var d:Vector3=(a.position-unit.position)*FLAT
		g.pop.impulse(a,d.normalized()*clampf(62.-d.length()*.35,24.,58.)*(2.2 if a.model=="tank" else 1.)+Vector3.UP*rng.randf_range(12.,22.))
		if a.guard:g.pop.hurt(a,99.)
	for a in g.wanted.units:
		if a.world_hold==0:
			a.vel+=(a.position-unit.position).normalized()*46.
			a.strength=0.
	g.wanted.shells.clear()

## The clap reaches as far as the trees. Break the smaller street fittings
## on that front without widening the damage to the buildings behind them.
func _break_fittings(at:Vector3,reach:float):
	var city=g.city
	var kit=city.kit
	# Signal masts and park lamps are built from rigid city pieces.
	for s in city._lookup(at,reach):
		if s.lost or !s.shells.is_empty() or s.pieces.is_empty():continue
		if s.pieces[0].mm.mesh!=city._meshes[city.POLE]:continue
		for p in s.pieces:city._add_chips(at,p.xf.origin,p.tone,1,40.)
		city._collapse(s,at,40.)
	# Fittings near Wanda have a population proxy. Keep unbound ones in
	# the same repairable state, including lamps outside the proxy pool.
	for it in kit.near(at,reach):
		if it.owner or it.gone or it.sinking or kit._tree[it.kind]:continue
		if it.link:
			g.pop.shatter(it.link)
			continue
		kit.pry(it)
		it.gone=true
		it.shattered=true
		var point:Vector3=it.xf.origin+Vector3.UP*.5
		kit.contact(it,point,.64)
		city._add_chips(at,point,Color(.24,.23,.22),5,40.)

# ---- each frame ----

func tick(dt:float):
	if !on:return
	time+=dt
	# supercharged, he does everything faster
	var quick:=1.24 if wrath.surge>0. and scene=="" and state!="quake" else 1. # the smash keeps time with his voice
	clock+=dt*quick
	var v:Vector3=g.body.velocity
	_turned=_turned.lerp((v-_seen)/maxf(dt,.001)*.4,1.-exp(-dt*5.)).limit_length(40.)
	_seen=_seen.lerp(v,1.-exp(-dt*11.))
	shown=move_toward(shown,life/FULL,dt*(.5 if scene=="arrive" else .22))
	poise=maxf(0.,poise-dt)
	soaked=maxf(0.,soaked-dt)
	_shove-=dt
	_carve-=dt
	g.fx.haze=.22 if scene=="arrive" and time>4.6 and time<CLAP else 1.
	# what comes down in his scene falls away from him and leaves the camera its view
	g.city.stage=unit.position if scene=="arrive" else Vector3.INF
	g.fx.stage=unit.global_transform if scene=="arrive" else null
	g.shock.tint=gamma.TINT if scene=="arrive" else g.shock.CHAOS
	_loud=move_toward(_loud,0.,dt*1.7) if scene=="arrive" else 0.
	_deafen(_loud)
	_spread(dt)
	gamma.tick(dt)
	if scene=="arrive":_arrival(dt)
	elif scene=="end":_ending(dt)
	else:
		if spell_push!=Vector3.ZERO:
			if grounded and state not in ["hurled","down","sunk","cling"]:
				spell_push=_skid(spell_push,dt,40.)
			else:spell_push=Vector3.ZERO
		_think(dt*quick)
		if fighting():
			_missiles(dt)
			wrath.tick(dt)
	if !on:return
	unit.rotation=Vector3(0.,yaw,0.)
	# thrown over, it turns about its middle and comes to rest on its back
	var recline:=clampf(lean/1.45,0.,1.)
	if state=="hurled":recline=smoothstep(0.,.42,clock-plan.get("first_contact",clock))
	var low:=lerpf(CORE.y,1.2*BULK,recline)
	rig.transform=Transform3D(Basis(Vector3.RIGHT,lean)*BULK,Vector3.UP*low)*Transform3D(Basis.IDENTITY,-CORE/BULK)
	if scene=="":rig.rage=lerpf(rig.rage,.25+.55*_fury(),1.-exp(-dt*3.))
	if scene=="arrive":
		rig.scale=Vector3.ONE*BULK*(clampf(_size,.4,1.12) if time<ROAR+.6 else 1.)
	if busy():g.magic.cinema=maxf(.01,(ARRIVE if scene=="arrive" else END)-time)
	rig.aloft=!grounded and scene==""
	rig.animate(dt*quick)
	if state=="leap" and rig.clip=="punch" and plan.has("swung") and not plan.has("contact"):
		_air_punch()
	if holding:_grip()

func _go(next:String,data:={}):
	state=next
	clock=0.
	plan=data

func _face(dt:float,to:Vector3,rate:=4.):
	var d:=(to-unit.position)*FLAT
	if d.length()>.4:yaw=rotate_toward(yaw,g.pop._yaw(d.normalized()),dt*rate)
	var look:=wrapf(g.pop._yaw(d.normalized())-yaw,-PI,PI) if d.length()>.4 else 0.
	rig.gaze=rig.gaze.lerp(Vector2(clampf(rad_to_deg(look),-55.,55.),clampf(rad_to_deg(atan2(to.y-unit.position.y-3.8*BULK,d.length())),-20.,60.)),1.-exp(-dt*7.))

## Ground movement. Refuses water, slides along what it cannot walk through.
func _walk(dt:float,way:Vector3,speed:float)->bool:
	var free:=true
	var move:=way*speed*dt
	if way!=Vector3.ZERO:
		for up in [1.1,3.4]:
			var hit:Dictionary=g.trace(unit.position+Vector3.UP*up,unit.position+Vector3.UP*up+way*(1.7+speed*dt))
			if hit and hit.normal*FLAT:
				free=false
				move=move.slide((hit.normal*FLAT).normalized())
				break
		var ahead:=_dry(unit.position+move+way*2.)
		if ahead<7. and ahead<=_dry(unit.position):
			move=Vector3.ZERO
			free=false
	rig.pace=lerpf(rig.pace,speed if way!=Vector3.ZERO else 0.,1.-exp(-dt*8.))
	unit.position+=move
	var y:=_floor(unit.position)
	if y<unit.position.y-1.2:
		vel=move/maxf(dt,.001)
		_leave_ground()
	else:unit.position.y=lerpf(unit.position.y,y,1.-exp(-dt*18.))
	if speed>1.:_barge(way,speed)
	return free

func _barge(way:Vector3,speed:float):
	if _shove>0.:return
	_shove=.1
	g.wanted.muted=true
	for a in g.pop.units:
		if a==item or a.broken or !a.visible or a.world_hold:continue
		var d:Vector3=a.position-unit.position
		if absf(d.y)>4. or (d*FLAT).length_squared()>9.5:continue
		if a.kind=="prop" and speed>9.:g.pop.shatter(a)
		else:g.pop.impulse(a,((d*FLAT).normalized()+way).normalized()*(8.+speed*.9)+Vector3.UP*6.)
	g.wanted.muted=false
	if speed>9.:g.city.kit.fell(unit.position,2.8,speed*1.2)

func _leave_ground():
	grounded=false
	if !state in ["leap","hurled","dive","cling"]:
		_go("hurled",{soft=true})
		rig.rest("fall",.3)

## Every footfall at a run cracks the street and sends a ring along it.
func _stomp(left:bool):
	if !on:return
	if rig.pace<7.:
		_tread(left)
		return
	var at:Vector3=(rig._tip(4 if left else 9)*FLAT)+Vector3.UP*(unit.position.y+.12)
	g.fx.wave(at,8.5,GAMMA,.42)
	g.fx.dust(at,2.4,4)
	g.city.prints.step(at,vel,-1. if left else 1.,.62)
	g.sound.cue("rumble",at,.62,1.05)
	g.sound.cue("masonry",at,.4,.7)
	var near:float=at.distance_to(g.camera.global_position)
	g.fx.kick=maxf(g.fx.kick,.13*(1.-near/50.))
	g.pop.panic(at,14.)
	if g.body.is_on_floor() and at.distance_to(g.body.position)<6.5:g.harm(5.,at,(((g.body.position-at)*FLAT).normalized()+Vector3.UP*1.1).normalized()*11.)

## A slower step: a thud, a little dust, nothing cracks.
func _tread(left:bool):
	if !on or !unit.visible:return
	var at:Vector3=(rig._tip(4 if left else 9)*FLAT)+Vector3.UP*(unit.position.y+.08)
	g.fx.dust(at,.8,2)
	g.city.prints.step(at,vel,-1. if left else 1.,.62)
	g.sound.cue("land",at,.42,.62)
	_shake(at,.03,26.)

# ---- deciding ----

func _think(dt:float):
	var here:Vector3=g.body.position
	var to:=here-unit.position
	var far:=(to*FLAT).length()
	unit.vel=vel if !grounded else Vector3.ZERO
	match state:
		"idle":
			_face(dt,here+Vector3.UP)
			# A pier supports his feet but is outside the safe walking area.
			# Jump over the parapet before trying to chase or fetch a car.
			if _dry(unit.position)<7. and !rig.busy():
				_return_to_shore()
				return
			if plan.has("next") and !rig.busy():
				attack(plan.next)
				return
			rest-=dt*(1.45 if _fury()>0. else 1.)*(2.2 if wrath.surge>0. else 1.)
			if wrath.rage>=1. and wrath.surge<=0. and !rig.busy() and !Loading_up():
				attack("surge")
				return
			if far>REACH and !rig.busy() and !Loading_up() and _clear_run(here):
				var up:float=here.y-g.city.street_y(here.x,here.z)
				attack("grab" if up>6.5 and far<95. and last!="grab" and _in_view(here) and rng.randf()<.5 else "charge")
				return
			var way:=(to*FLAT).normalized() if far>13. and !rig.busy() else Vector3.ZERO
			_walk(dt,way,4.6)
			if rest<=0. and !rig.busy() and !Loading_up():_choose(to,far)
		"throw":
			# A car can be destroyed, grabbed or sent flying during the wind-up.
			# Get back into the fight instead of finishing a throw with empty hands.
			if item and (!is_instance_valid(item) or item.broken or !item.visible or item.sinking or
					(item.world_hold!=4 if carrying else (item.world_hold!=0 or item.free_fall or g.magic.grab==item))):
				_drop()
				_done(.2)
				return
			if clock<1.6:_face(dt,_ahead(.45),6.)
			_walk(dt,Vector3.ZERO,0.)
			_carry()
			if !rig.busy() and clock>1.9:_done(.8)
		"fetch":
			if !is_instance_valid(item) or item.broken or !item.visible or item.sinking or item.world_hold or item.free_fall or g.magic.grab==item or clock>3.6:
				item=null
				_done(.2)
				return
			var d:Vector3=(item.position-unit.position)*FLAT
			_face(dt,item.position,7.)
			if d.length()<3.1 or !_walk(dt,d.normalized(),17.):
				if d.length()<5.5:
					_go("throw",plan)
					rig.play("throw")
				else:_done(.1)
		"sprint":_sprint(dt,here,far)
		"charge":_charge(dt,here,far)
		"strike":
			_face(dt,here,3. if clock<.5 else .6)
			# arrives with the fist: whatever is left of the run is spent by the moment of contact
			var left:=.5-clock
			_walk(dt,-unit.basis.z if left>0. else Vector3.ZERO,clampf((far-2.9)/maxf(.05,left),0.,plan.get("speed",9.)))
			if !rig.busy():_done(1.)
		"quake":
			if clock<1.4:_face(dt,here,2.6)
			_walk(dt,Vector3.ZERO,0.)
			if clock<SMASH:
				var u:=clock/SMASH
				g.fx.ring(unit.position+Vector3.UP*.16,SMASH_REACH*Rig.bezier(u,Rig.EASE.out),Vector3.UP,.07+.1*u,GAMMA,.35+.5*u)
				g.fx.light(rig.furnace()-unit.basis.z*1.55,1.+2.6*u,10.,GAMMA)
				rig.maw=clampf(smoothstep(.52,.69,clock)*(1.-smoothstep(1.29,1.59,clock))+.98*smoothstep(2.55,2.9,clock),0.,1.)
				rig.rage=u
				if rng.randf()<dt*40.:g.fx.mote(unit.position+Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*rng.randf_range(2.,13.)+Vector3.UP*.1,Vector3.UP*rng.randf_range(2.,7.),.1,.7,GAMMA)
			elif clock>3.6:rig.maw=move_toward(rig.maw,0.,dt*2.)
			if !rig.busy() and clock>2.6:_done(1.1)
		"coil":
			_face(dt,plan.get("at",here),8.)
			# out of a run he skids into the crouch
			plan.skid=plan.get("skid",0.)*exp(-dt*5.5)
			_walk(dt,-unit.basis.z if plan.skid>1. else Vector3.ZERO,plan.skid)
			if plan.skid>6. and rng.randf()<dt*40.:g.fx.dust(unit.position+Vector3.UP*.1,1.7,2)
		"leap":_leap(dt)
		"cling":
			if clock>.95:_spring(here+Vector3.UP,.55)
		"dive":_dive(dt)
		"hurled":_tumble(dt)
		"sunk":_sunk(dt)
		"down":
			if plan.slide!=Vector3.ZERO:_slide(dt)
			unit.position.y=lerpf(unit.position.y,_floor(unit.position),1.-exp(-dt*14.))
			if clock>.95 and rig.hold=="flat" and !rig.busy():rig.play("rise")
			if clock>.95:lean=1.45*(1.-Rig.bezier(clampf((clock-.95)/.9,0.,1.),Rig.EASE.io))
			if clock>2.95:
				lean=0.
				poise=2.6
				_done(.35)
		_:wrath.think(dt,here)
	if state!="hurled" and state!="down" and lean!=0.:lean=move_toward(lean,0.,dt*4.)
	# nobody walks through it
	if !holding and fighting():
		var gap:Vector3=(here-unit.position)*FLAT
		if gap.length()<1.7*BULK and to.y>-1. and to.y<4.6*BULK:g.body.position+=(gap.normalized() if gap.length()>.05 else Vector3.RIGHT)*(1.7*BULK-gap.length())

func Loading_up()->bool:return g.Loading.up

func _done(wait:float):
	_go("idle")
	rest=wait*rng.randf_range(.4,.7)
	rig.rest("stand")
	rig.maw=0.

## Nothing stands between them that would stop a jump.
func _in_view(here:Vector3)->bool:return g.trace(core(),here+Vector3.UP).is_empty()

func _choose(to:Vector3,far:float):
	var here:Vector3=g.body.position
	var high:float=here.y-g.city.street_y(here.x,here.z)
	var ashore:=_dry(here)>11.
	var odds:={rock=2.4}
	var car=_near_car()
	if car:odds.car=2.3
	if ashore:
		odds.grab=2.2 if !_in_view(here) else (9. if high>4. else 6.)
		odds.punch=2.
		if _wall_near(here):odds.cling=2.4
		if high<9.:odds.sprint=2.4 if far>14. else .8
		if far<16. and high<12.:odds.quake=4.2
		elif far<75.:odds.smash=3.2
	if far>70.:odds.rock=.8
	wrath.odds(odds,far,high,ashore)
	odds.erase(last)
	var total:=0.
	for k in odds:total+=odds[k]
	var pick:=rng.randf()*total
	for k in odds:
		pick-=odds[k]
		if pick<=0.:
			attack(k,car)
			return
	attack("rock")

func attack(kind:String,car=null):
	last=kind
	match kind:
		"rock":
			if _spare.is_empty():
				_done(.2)
				return
			item=null
			_go("throw")
			rig.play("throw")
		"car":
			item=car if car else _near_car()
			if item:_go("fetch")
			else:attack("rock")
		"sprint":
			_go("sprint",{path=_route(g.body.position)})
			rig.play("rush")
		"charge":
			_go("charge")
			rig.play("rush")
			g.sound.hulk_line("roar",1.2,1.08)
			g.sound.cue("rumble",core(),.7,.6)
		"quake":
			_go("quake")
			rig.play("quake")
			g.sound.hulk_line("smash",4.32,1.,5.)
			g.sound.cue("creak",core(),1.,.55)
			g.sound.cue("rumble",core(),.8,.55)
		"cling":
			var wall:=_wall_near(g.body.position)
			if wall:_crouch({at=wall.at,wall=wall.normal})
			else:attack("grab")
		"surge","storm","skyclap","peel":
			if !wrath.begin(kind):attack("rock")
		_:_crouch({hit=kind}) # "smash" jumps close to her first

func _crouch(data:Dictionary):
	_go("coil",data)
	rig.play("jump",1.4+.3*_fury())
	g.sound.cue("creak",core(),.7,.7)

func _near_car():
	var best=null
	var near:=30.*30.
	for a in g.pop.cars:
		if !a.visible or a.broken or a.sinking or a.world_hold or a.free_fall or a.buoyancy>0. or a.grappled or a==g.magic.grab or a.model=="tank" or a.length>6.6:continue
		var d:float=a.position.distance_squared_to(unit.position)
		if d<near and absf(a.position.y-unit.position.y)<2. and !g.trace(core(),a.position+Vector3.UP):
			near=d
			best=a
	return best

## A wall beside the hero that it can reach in one jump.
func _wall_near(here:Vector3)->Dictionary:
	var from:=unit.position+Vector3.UP*4.
	for i in 10:
		var eye:=here+Vector3.UP*rng.randf_range(7.,19.)
		var hit:Dictionary=g.trace(eye,eye+Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*38.)
		if !hit or absf(hit.normal.y)>.25:continue
		var at:Vector3=hit.position+hit.normal*1.25
		if at.distance_to(here)<9. or at.distance_to(from)>80. or at.y-g.city.street_y(at.x,at.z)<8. or _dry(at)<8.:continue
		if g.trace(from,at):continue
		return {at=at-Vector3.UP*2.6,normal=hit.normal}
	return {}

# ---- running ----

## Straight there if the way is open, otherwise along the middle of the streets with one turn.
func _route(goal:Vector3)->Array:
	var a:=unit.position
	if _open(a,goal):return [goal]
	var ax:=roundf(a.x/60.)*60.
	var az:=roundf(a.z/60.)*60.
	var bx:=roundf(goal.x/60.)*60.
	var bz:=roundf(goal.z/60.)*60.
	var best:=[]
	var short:=INF
	for way in [[Vector3(ax,0,a.z),Vector3(ax,0,bz),Vector3(goal.x,0,bz)],[Vector3(a.x,0,az),Vector3(bx,0,az),Vector3(bx,0,goal.z)]]:
		var length:=0.
		var p:=a
		for q in way:
			length+=(q-p).length()
			if _dry(q)<8.:length+=500.
			p=q
		if length<short:
			short=length
			best=way
	return best+[goal]

## Dry ground for the next strides towards her. Across the bay he has to throw things instead.
func _clear_run(here:Vector3)->bool:
	var way:Vector3=((here-unit.position)*FLAT).normalized()
	return _dry(unit.position+way*9.)>9. and _dry(unit.position+way*22.)>9.

## She got away. Head down and straight at her: along the street while it leads there, and through
## the front and out of the back of every building that does not.
func _charge(dt:float,here:Vector3,far:float):
	var goal:Vector3=here+_seen*.35
	if clock<.62: # paws the ground and draws back first
		_face(dt,goal,8.)
		_walk(dt,Vector3.ZERO,0.)
		return
	var most:=CHARGE+10.*_fury()+clampf((far-90.)*.22,0.,26.)
	plan.speed=minf(most,plan.get("speed",10.)+dt*46.)
	_face(dt,goal,2.6 if plan.speed>30. else 5.)
	var way:=-unit.basis.z
	var pos:=unit.position
	if !_clear_run(pos+way*30.):
		_done(.15)
		last="charge"
		return
	var stride:float=plan.speed*dt
	for up:float in [1.5,3.4]:
		var from:=pos+Vector3.UP*up
		var hit:Dictionary=g.trace(from,from+way*(2.4+stride*2.))
		if !hit or absf(hit.normal.y)>.6 or _carve>0.:continue
		_carve=.07
		plan.walls=plan.get("walls",0)+1
		plan.speed=maxf(26.,plan.speed*.9)
		g.city.damage(hit.position-hit.normal*.9,4.8,40.,true)
		g.fx.dust(hit.position,3.4,9)
		_shards(hit.position,5)
		g.sound.cue("collapse" if plan.walls%3==1 else "masonry",hit.position,1.,.8)
		g.sound.cue("crash",hit.position,.7,.7)
		if !rig.busy():rig.play("ram")
		_shake(hit.position,.2,80.)
		break
	pos+=way*stride
	pos.y=lerpf(pos.y,_floor(pos),1.-exp(-dt*16.))
	unit.position=pos
	rig.pace=lerpf(rig.pace,plan.speed,1.-exp(-dt*9.))
	rig.maw=move_toward(rig.maw,.55,dt*3.)
	_barge(way,plan.speed)
	if rng.randf()<dt*32.:g.fx.puff(pos-way*1.4+Vector3(rng.randf_range(-1.,1.),.3,rng.randf_range(-1.,1.)),way*3.+Vector3.UP*2.,1.3,.8,Color(.52,.48,.42),.4)
	var high:float=here.y-pos.y
	if high<6.5 and far<4.6+plan.speed*.42:
		var speed:float=plan.speed
		_go("strike",{speed=speed})
		rig.play("hook")
		g.sound.cue("swing",core(),.8,.5)
	elif high>=6.5 and far<26.+high*.5:
		var speed:float=plan.speed
		last="grab" if rng.randf()<.7 else "punch"
		_crouch({hit=last,skid=speed*.55})
	elif clock>13.:_done(.2)

func _shake(at:Vector3,much:float,reach:float):
	g.fx.kick=maxf(g.fx.kick,much*(1.-minf(1.,at.distance_to(g.camera.global_position)/reach)))

func _open(a:Vector3,b:Vector3)->bool:
	var side:Vector3=((b-a)*FLAT).normalized().cross(Vector3.UP)*1.5
	return !g.trace(a+Vector3.UP*2.+side,b*FLAT+Vector3.UP*(a.y+2.)+side) and !g.trace(a+Vector3.UP*2.-side,b*FLAT+Vector3.UP*(a.y+2.)-side)

func _sprint(dt:float,here:Vector3,far:float):
	if clock<.62: # lowers its shoulder before it goes
		_face(dt,plan.path[0],7.)
		_walk(dt,Vector3.ZERO,0.)
		return
	var path:Array=plan.path
	if path.size()==1 or _open(unit.position,here) and clock>.7:
		path.assign([here+_seen*.3])
	var d:Vector3=(path[0]-unit.position)*FLAT
	if d.length()<3. and path.size()>1:
		path.remove_at(0)
		return
	_face(dt,path[0],7.5)
	var speed:=minf(25.+4.*_fury(),6.+(clock-.62)*34.)
	var free:=_walk(dt,-unit.basis.z,speed)
	if far<5.5 and here.y-unit.position.y<6.:
		_go("strike",{speed=speed})
		rig.play("hook")
		return
	if clock>5.5 or (!free and clock>1.2):
		plan={}
		if _dry(here)>11.:_crouch({hit="grab"})
		else:_done(.4)

# ---- throwing ----

func _hands()->Vector3:return (rig.palm(true)+rig.palm(false))*.5

func _carry():
	var at:=_hands()+Vector3.UP*.7
	if item and carrying:
		item.transform=Transform3D(Basis(Vector3.UP,yaw+PI*.5),at-Vector3.UP*item.height*.4)
		item.position-=item.hull_offset # a wreck is drawn away from where it stands
	elif carrying and plan.has("rock"):
		plan.rock.global_transform=Transform3D(Basis(Vector3.UP,yaw),at+Vector3.UP*.4)

func _hurl():
	carrying=false
	var from:=_hands()+Vector3.UP*.9
	var speed:=ROCK+10.*_fury()
	var pull:=9.
	if item:
		pull=24.
		speed=HEAVY+8.*_fury()
	var t:=.5
	for i in 5:t=clampf(from.distance_to(_ahead(t))/speed,.12,4.6)
	var goal:=from+(_ahead(t)-from).limit_length(t*speed)
	g.sound.cue("throw",from,1.,.6)
	g.sound.cue("whoosh",from,.9,.6)
	g.fx.wave(from,3.6,GAMMA,.35)
	if item:
		item.world_hold=0
		g.wanted.muted=true
		g.pop.impulse(item,_flight(from,goal,t,pull))
		g.wanted.muted=false
		item.vel=_flight(from,goal,t,pull)
		thrown.append([item,4.])
		item=null
	elif plan.has("rock"):rocks.append([plan.rock,_flight(from,goal,t,pull),6.])
	plan.erase("rock")

func _missiles(dt:float):
	var chest:Vector3=g.body.position+Vector3.UP
	for i in range(rocks.size()-1,-1,-1):
		var r:Array=rocks[i]
		var n:Node3D=r[0]
		var a:=n.position
		r[1].y-=9.*dt
		r[2]-=dt
		var b:Vector3=a+r[1]*dt
		var hit:Dictionary=g.trace(a,b)
		n.position=b
		var axis:Vector3=r[1].cross(Vector3.UP).normalized()
		if axis:n.rotate(axis,-dt*5.) # dropped straight down it does not roll
		g.fx.puff(b,Vector3.ZERO,.5,.7,Color(.55,.52,.48),.4)
		g.fx.flash(b,2.2,GAMMA,.35)
		var near:=Geometry3D.get_closest_point_to_segment(chest,a,b)
		if hit or near.distance_to(chest)<2. or r[2]<0. or b.y<g.city.SEA:
			g.wanted.burst(hit.position if hit else near,5.4,30.,24.)
			if !on:return
			_shards(hit.position if hit else near,12)
			_stow(n)
			rocks.remove_at(i)
	for i in range(thrown.size()-1,-1,-1):
		var c=thrown[i][0]
		thrown[i][1]-=dt
		if thrown[i][1]<0. or !is_instance_valid(c) or c.broken or !c.free_fall:
			thrown.remove_at(i)
			continue
		var gap:Vector3=chest-(c.position+Vector3.UP*c.height)
		if gap.length()<2.9 and c.vel.length()>12.:
			g.harm(24.,c.position,c.vel.normalized()*30.+Vector3.UP*8.)
			if !on:return
			g.sound.cue("crash",c.position,1.,.8)
			thrown.remove_at(i)
	# what she throws back at it
	if unit.world_hold==0 and !state in ["hurled","down"]:
		for a in g.pop.cars:
			if !a.free_fall or a.broken or !a.visible or a.world_hold or a.vel.length_squared()<200. or g.pop._clock-a.flung>4. or a.position.distance_squared_to(core())>13.:continue
			struck(a.vel.normalized()*40.)
			a.vel*=.2
			break

func _shards(at:Vector3,n:int):
	for i in n:
		var v:=Vector3(rng.randf_range(-1.,1.),rng.randf_range(.1,1.4),rng.randf_range(-1.,1.)).normalized()*rng.randf_range(5.,14.)
		g.pop._fragment(at,v,Vector3(.5,.35,.42)*rng.randf_range(.4,1.3),Color("6f6a62"),1,rng.randf_range(2.,4.),g.city.floor_at(at+Vector3.UP))

# ---- in the air ----

func _spring(goal:Vector3,quick:=1.):
	var from:=unit.position
	var t:=clampf(from.distance_to(goal)/(64.+10.*_fury()),.42,1.3)*lerpf(1.,quick,.4)
	if plan.has("shore"):t=1.85
	elif !plan.has("wall"):
		goal=_ahead(t)-Vector3.UP*(CORE.y+.1)
		if plan.get("hit")=="smash": # down in the street, a few strides short of her
			goal-=((goal-from)*FLAT).normalized()*6.
			goal.y=g.city.street_y(goal.x,goal.z)
		# her feet are on the ground: aiming any lower would put him down half way there
		goal.y=maxf(goal.y,g.city.street_y(goal.x,goal.z)+.1)
		if _dry(goal)<9.:goal=goal.lerp(from,.5)
	vel=_flight(from,goal,t,PULL)
	grounded=false
	if state!="cling":
		g.fx.wave(from+Vector3.UP*.1,11.,GAMMA,.5)
		g.fx.dust(from,4.,8)
		g.city.damage(from+Vector3.UP*.1,2.2,16.)
	else:g.city.damage(from+Vector3.UP*2.4,2.4,18.)
	g.sound.cue("launch",from,1.,.55)
	g.sound.cue("masonry",from,.8,.7)
	var keep:=plan
	if state=="cling":keep={hit="punch" if rng.randf()<.3 else "grab"}
	keep.goal=goal
	keep.left=t
	if keep.has("hit") and !keep.has("wall") and !keep.has("shore"):
		keep.target_at_launch=_ahead(t)
		keep.duration=t
		keep.correction=Vector3.ZERO
	_go("leap",keep)
	rig.play("launch")

func _leap(dt:float):
	plan.left-=dt
	var chest:Vector3=g.body.position+Vector3.UP
	vel.y-=PULL*dt
	if plan.has("target_at_launch") and plan.left>.14:
		# He bends his jump after her when she turns. Leave the final 140 ms
		# ballistic, keep the smash short and never steer a scenery jump.
		var t:float=plan.left
		var drift:Vector3=_ahead(t)-plan.target_at_launch
		var hunts:bool=plan.hit in ["grab","punch"]
		drift.y*=0. if plan.hit=="smash" else (.7 if hunts else .4)
		var cap:=1.25 if plan.hit=="ankle" and !g.reeling() else (TRACK if hunts else 4.25)
		var turn:Vector3=(drift*(.5 if hunts else .32)/maxf(t,.32)).limit_length(cap)
		var blend:=smoothstep(0.,.095,plan.duration-t)*smoothstep(.14,.32,t)
		var next:Vector3=plan.correction.move_toward(turn,dt*(20. if hunts else 11.)*blend)
		vel+=next-plan.correction
		plan.correction=next
	_face(dt,unit.position+vel if plan.has("wall") or plan.has("shore") else chest,6.)
	var reach:float=core().distance_to(chest)
	if plan.has("hit"):
		if plan.hit=="punch" and !plan.has("swung") and plan.left<=PUNCH_BEAT:
			# Start the windup in time for the fist to arrive with the jump,
			# including short, steep jumps and a launch from a wall.
			plan.swung=true
			rig.play("punch")
			plan.palm=rig.palm(true)
			plan.chest=chest
			plan.core=core()
		elif plan.hit=="grab" and reach<3.7 or plan.hit=="ankle" and reach<(4.4 if g.reeling() else 1.9):
			if _catch():return
	# Use her position before the body collision pushes her out of Hulk.
	if plan.has("swung"):plan.target=chest
	# past her, or never near: he drops, limbs going, and gets his feet under him for the ground
	if !plan.has("wall") and !rig.busy():
		var drop:=unit.position.y-_floor(unit.position)
		if vel.y<0. and drop<-vel.y*.34:
			if rig.hold!="brace":rig.rest("brace",.2)
		elif (vel.y<-3. or plan.left<-.1) and rig.hold!="fall":rig.rest("fall",.34)
	if _air_step(dt):return
	if plan.has("wall") and plan.left<=0.:
		if _dry(plan.goal)<7.:
			_go("hurled",{soft=true})
			return
		unit.position=plan.goal
		vel=Vector3.ZERO
		yaw=g.pop._yaw(-plan.wall*FLAT)
		_go("cling",{})
		rig.rest("cling",.12)
		rig.jar(Vector3.DOWN*8.)
		g.city.kit.blast(core(),4.,10.)
		g.fx.dust(core(),2.5,8)
		g.sound.cue("crash",core(),.9,.65)
		g.fx.kick=maxf(g.fx.kick,.08)

## Test the moving fist against Wanda's body after the skeleton has been posed.
## Relative motion catches a crossing even when both actors move in the same tick.
func _air_punch():
	var palm:Vector3=rig.palm(true)
	var chest:Vector3=plan.target
	var old_hand:Vector3=plan.palm-plan.chest
	var old_core:Vector3=plan.core-plan.chest
	plan.palm=palm
	plan.core=core()
	plan.chest=chest
	if rig.time<PUNCH_START or rig.time>PUNCH_END or g.magic.host:return
	var half:=Vector3.UP*.58
	var sweep:=Geometry3D.get_closest_points_between_segments(old_hand,palm-chest,-half,half)
	var contact:=sweep[0].distance_squared_to(sweep[1])<=PUNCH_RADIUS*PUNCH_RADIUS
	if !contact:
		# A close intercept can put her against his shoulder before the fist
		# extends. Only count the front of the body during the forward swing.
		if rig.time<.37 or rig.time>.49:return
		var body:=Geometry3D.get_closest_points_between_segments(old_core,core()-chest,-half,half)
		var gap:=body[1]-body[0]
		var radius:=unit.radius+.42
		if gap.length_squared()>radius*radius or gap.dot(-unit.basis.z)<-.4:return
	if g.trace(core(),chest):return
	# A block, dodge or invulnerability also consumes this swing.
	plan.contact=true
	_punch_hit(chest-core())

func _punch_hit(reach:Vector3):
	var way:=(vel.normalized()*.6+reach.normalized()).normalized() if state=="leap" else (reach*FLAT).normalized()
	if g.harm(20.,core()+reach*.6,(way+Vector3.UP*.22).normalized()*52.):
		g.sound.cue("punch",core(),1.,.6)
		g.sound.cue("blast",core(),.7,.8)
		g.fx.wave(core()+reach*.7,7.,GAMMA,.4)
		g.freeze=.06

## Moves through the air. True when that ended the state.
func _air_step(dt:float)->bool:
	var move:=vel*dt
	var through:=_crashing()
	var hit:Dictionary={} if plan.has("shore") else g.trace(core(),core()+move+vel.normalized()*(2.4 if through and vel.y>0. else 1.3))
	if through and hit and hit.normal.y<.6:
		if _carve<=0.:_smash(hit.position,hit.normal)
		hit={}
	if hit and absf(hit.normal.y)<.3 and plan.has("wall") and unit.position.y>g.city.street_y(unit.position.x,unit.position.z)+5.:
		# another wall came first: that one will do
		plan.goal=hit.position+hit.normal*1.25-CORE
		plan.wall=hit.normal
		plan.left=0.
		return false
	if hit and absf(hit.normal.y)<.6 and !(plan.has("wall") and plan.left<.2):
		if state=="hurled" and !plan.has("soft") and vel.length()>15. and _carve<=0. and plan.get("walls",0)<14:
			# straight through the building
			_smash(hit.position,hit.normal)
			vel*=.94
			vel.y=clampf(vel.y,.8,4.)
			return false
		if _carve<=0.:
			vel=vel.bounce(hit.normal)*.25
			move=vel*dt
	elif hit and hit.normal.y<-.6:vel.y=minf(0.,vel.y)
	var next:=unit.position+move
	# he never goes into the water by himself, but a hard enough hit can put him there
	if _dry(next)<minf(7.,_dry(unit.position)) and !plan.has("shore") and (state!="hurled" or plan.has("soft") or soaked>0.):
		next.x=unit.position.x
		next.z=unit.position.z
		vel*=Vector3(.2,1.,.2)
	unit.position=next
	if state=="hurled" and next.y<g.city.SEA-.5 and g.city.open_water(next):
		_plunge()
		return true
	var y:=_floor(unit.position)
	if vel.y<0. and unit.position.y<=y+.05:
		if through and _through_floor(y):return false
		unit.position.y=y
		_land()
		return true
	return false

## A normal leap breaks through the building on the way up as well as down.
## A deliberate wall grab and the return from the bay have their own paths.
func _crashing()->bool:
	return !plan.has("wall") and !plan.has("shore") and (state=="leap" or state=="dive" and (vel.y<0. or g.city.under_roof(unit.position)))

func _smash(at:Vector3,normal:Vector3):
	plan.walls=plan.get("walls",0)+1
	_carve=.05
	g.city.damage(at-normal*.8,4.6,34.,true)
	g.fx.dust(at,3.,8)
	g.sound.cue("collapse" if plan.walls%3==1 else "masonry",at,.95,.85)
	g.fx.kick=maxf(g.fx.kick,.12)

## True when this height is a roof or an upper floor, which he falls through.
func _through_floor(y:float)->bool:
	var at:=Vector3(unit.position.x,y,unit.position.z)
	if y<g.city.street_y(at.x,at.z)+1.5 or !g.city.under_roof(at-Vector3.UP):return false
	if _carve<=0.:_smash(at,Vector3.UP)
	return true

## Into the bay. A moment later he comes back out of it, onto the road along the quay.
func _plunge():
	soaked=45.
	_go("sunk",{wait=0.})
	g.sea.plunge(unit.position,1.5)
	unit.visible=false
	unit.world_hold=AWAY
	unit.position.y=g.city.SEA-4.5
	vel=Vector3.ZERO
	lean=0.
	rig.rest("coil",.2)

func _sunk(dt:float):
	var top:=Vector3(unit.position.x,g.city.SEA+.1,unit.position.z)
	# clear of the quay wall before he jumps
	var out:=_ashore(unit.position)-unit.position
	if _dry(unit.position)>-7.:unit.position-=(out*FLAT).normalized()*dt*9.
	plan.wait-=dt
	if plan.wait<=0. and clock>.5:
		# the water boils over him
		plan.wait=.16
		g.sea.boil(top,clock/1.7)
		g.sound.cue("rumble",top,.5+.3*clock,.8)
		g.fx.light(top,1.+3.*clock,9.,GAMMA)
	if clock<1.7:return
	unit.visible=true
	unit.world_hold=0
	g.sea.plunge(top,3.)
	g.sound.hulk_line("roar",1.4,1.05,5.)
	_return_to_shore()

func _return_to_shore():
	poise=4. # nothing knocks him back down before he is home
	plan={shore=true}
	_spring(_ashore(unit.position))

## The middle of the road that runs along the water, across from this point.
func _ashore(p:Vector3)->Vector3:
	var road:Rect2=g.city.home_of(p).grow(-12.)
	var at:=Vector3(clampf(p.x,road.position.x,road.end.x),0.,clampf(p.z,road.position.y,road.end.y))
	at.y=g.city.street_y(at.x,at.z)
	return at

func _land():
	var hard:=absf(vel.y)
	var was:=state
	var before:=plan
	var at:=unit.position+Vector3.UP*.2
	if was=="hurled" and g.city.inland(at.x,at.z)<0.:
		# sand: he lands on his feet and jumps straight back to the road
		plan.soft=true
		poise=4.
		lean=wrapf(lean,-PI,PI)
	if was=="hurled" and !plan.has("soft") and plan.get("bounces",0)<BOUNCES:
		var count:int=plan.get("bounces",0)
		plan.bounces=count+1
		var lift:=clampf(hard*.6,6.,9.) if count==0 else maxf(3.4,hard*.7)
		vel=vel*FLAT*.66+Vector3.UP*lift
		unit.position.y+=.06
		g.fx.wave(at,6.-count,GAMMA,.36)
		g.fx.dust(at,3.-count*.6,5-count)
		g.sound.cue("land",at,.86-.17*count,.65+.08*count)
		rig.jar(Vector3.DOWN*hard*.4)
		if count==0:
			plan.first_contact=clock
			g.city.damage(at,3.,22.)
		return
	grounded=true
	g.fx.wave(at,10.,GAMMA,.6)
	g.fx.dust(at,5.,9)
	g.sound.cue("blast",at,.75,.62)
	g.fx.kick=maxf(g.fx.kick,.2*(1.-at.distance_to(g.camera.global_position)/70.))
	g.city.damage(at,3.,22.)
	rig.jar(Vector3.DOWN*hard*.4)
	if was=="hurled":
		if plan.has("soft"):
			if g.city.inland(at.x,at.z)>=0.:lean=0.
			_done(.3)
			vel=Vector3.ZERO
			rig.play("land")
			return
		plan.slide=(vel*FLAT).limit_length(18.)
		vel=Vector3.ZERO
		_go("down",plan)
		lean=1.45
		rig.rest("flat",.12)
		return
	g.wanted.muted=true
	for b in g.pop.units:
		if b.broken or !b.visible or b.world_hold:continue
		var d:Vector3=b.position-at
		if d.length()<7.:g.pop.impulse(b,(d.normalized()+Vector3.UP).normalized()*20.)
	g.wanted.muted=false
	var gap:Vector3=g.body.position-at
	if was=="leap" and gap.length()<7. and g.body.is_on_floor():g.harm(14.,at,((gap*FLAT).normalized()+Vector3.UP*.8).normalized()*24.)
	vel=Vector3.ZERO
	rig.play("land")
	_go("idle")
	rest=.3
	plan={next="quake"} if was=="leap" and before.get("hit")=="smash" else {}
	if before.has("shore"):poise=4.

## The last impact leaves him sliding on his back. A wall or the edge of
## the quay stops the slide; on open pavement it dies away before he rises.
func _slide(dt:float):
	plan.slide=_skid(plan.slide,dt,SLIDE_DRAG)

func _skid(speed:Vector3,dt:float,drag:float)->Vector3:
	var movement:Vector3=speed*dt
	var next:=unit.position+movement
	var low:=unit.position+Vector3.UP*.7
	if _dry(next)<7. or g.trace(low,low+movement+movement.normalized()*1.5) or absf(_floor(next)-unit.position.y)>.5:
		return Vector3.ZERO
	unit.position=next
	if rng.randf()<dt*22.:g.fx.dust(unit.position+Vector3.UP*.1,1.2,1)
	return speed.move_toward(Vector3.ZERO,drag*dt)

# ---- the grab ----

func _catch()->bool:
	if g.magic.guardian or g.dash_time>0.:
		g.harm(1.,core())
		if g.magic.guardian:
			# the shield holds, and it takes the fall
			g.magic.fx.blast(core(),6.,g.fx.CRIMSON,1.2)
			poise=0.
			struck((unit.position-g.body.position).normalized()*30.)
			return true
		return false
	# never beside the water: neither of them may end up in it
	if g.safe>.5 or g.magic.host or _dry(g.body.position)<16. or _dry(unit.position)<12.:return false
	holding=true
	g.steady()
	g.caught=true
	g.flying=false
	g.magic.cancel_hold()
	g.sound.cue("grapple",core(),1.,.6)
	g.sound.cue("grip",core(),1.,.7)
	g.fx.kick=.16
	vel=Vector3(vel.x*.15,9.,vel.z*.15)
	_go("dive")
	rig.rest("lift",.16)
	return true

# The grip stays on the same ankle from the intercept through release.
# Three distinct ground contacts share one animation clock, including hit stop.
func _dive(dt:float):
	if plan.has("way"):
		_drag(dt)
		return
	if plan.has("down"):
		plan.down+=dt
		vel=Vector3.ZERO
		if plan.down>2.31:
			var out:=-unit.basis.z*11.+unit.basis.x*rng.randf_range(-4.,4.)
			_let_go(_inland(unit.position,Vector3.UP*43.+out,60.))
			g.sound.cue("throw",core(),1.,.55)
			g.fx.wave(_hands(),6.,GAMMA,.5)
			_done(1.3)
		return
	if clock>.38:
		vel.y=maxf(-62.,vel.y-190.*dt)
		if rig.hold!="haul":rig.rest("haul",.24)
		for i in 2:
			var p:=core()+Vector3(rng.randf_range(-1.6,1.6),rng.randf_range(0.,3.),rng.randf_range(-1.6,1.6))
			g.fx.line(p,p+Vector3.UP*4.5,.03,GAMMA,.6)
	var next:=unit.position+vel*dt
	if _dry(next)<7.:vel*=Vector3.UP
	unit.position+=vel*dt
	var y:=_floor(unit.position)
	if vel.y<0. and unit.position.y<=y+.1:
		if _through_floor(y):return
		unit.position.y=y
		grounded=true
		drags=!drags
		var run:=_drag_way() if drags else {}
		if run:
			plan=run
			vel=Vector3.ZERO
			rig.rest("tow",.22)
			_slam(g.body.position,5.,20.)
			return
		plan.down=0.
		plan.hits=0
		rig.play("maul")
		g.fx.dust(unit.position,1.6,3)
	elif clock>6.:
		_let_go(Vector3.UP*12.)
		grounded=false
		_go("hurled",{soft=true})

## A long, dry, open stretch from here with a building near its end. Empty when there is none.
func _drag_way()->Dictionary:
	var here:=unit.position
	var best:={}
	var most:=0.
	for i in 16:
		var way:=Vector3.BACK.rotated(Vector3.UP,TAU*i/16.)
		var open:=0.
		while open<56. and _dry(here+way*(open+8.))>16.:open+=4.
		for side:float in [-1.6,0.,1.6]:
			var from:=here+Vector3.UP*1.7+way.cross(Vector3.UP)*side
			var hit:Dictionary=g.trace(from,from+way*open)
			if hit:open=minf(open,from.distance_to(hit.position)-6.)
		if open<24. or open*1.2<most:continue
		var wall_:=_wall_ahead(here+way*open,way)
		var score:=open*rng.randf_range(.85,1.15)
		if wall_ and score>most:
			most=score
			best={way=way,left=open,speed=6.,at=wall_.at}
	return best

## Where to throw her: a façade in front of him or to either side, with dry land behind it.
func _wall_ahead(from:Vector3,way:Vector3)->Dictionary:
	from.y=g.city.street_y(from.x,from.z)+4.
	for turn:float in [0.,.45,-.45,.9,-.9,1.35,-1.35]:
		var d:=way.rotated(Vector3.UP,turn)
		var hit:Dictionary=g.trace(from,from+d*42.)
		if !hit or absf(hit.normal.y)>.3 or d.dot(-hit.normal)<.55 or from.distance_to(hit.position)<7.:continue
		var deep:Vector3=hit.position+d*2.
		if g.city.building_at(deep.x,deep.z,0.)==null or _dry(deep+d*30.)<16.:continue
		return {at=hit.position+Vector3.UP*1.5}
	return {}

## He runs with her by the ankle, scraping her along the road, and hurls her into a building.
func _drag(dt:float):
	var goal:Vector3=unit.position+plan.way*20.
	if plan.has("sling"):
		goal=plan.at
		plan.speed*=exp(-dt*5.)
		plan.sling+=dt
	else:
		plan.speed=minf(33.+4.*_fury(),plan.speed+dt*30.)
		plan.left-=plan.speed*dt
		plan.ran=plan.get("ran",0.)+dt
	_face(dt,goal,9.)
	var next:Vector3=unit.position+plan.way*plan.speed*dt
	var stop:bool=_dry(next)<12. or !g.trace(core(),core()+plan.way*(2.6+plan.speed*dt)).is_empty()
	if !stop:unit.position=next
	unit.position.y=lerpf(unit.position.y,_floor(unit.position),1.-exp(-dt*18.))
	rig.pace=lerpf(rig.pace,plan.speed,1.-exp(-dt*9.))
	if plan.speed>8.:_barge(plan.way,plan.speed)
	if plan.has("sling"):
		if holding and plan.sling>1.: # the swing was cut short
			_sling()
		elif !holding and !rig.busy():_done(1.1)
		return
	var at:Vector3=g.body.position
	at.y=g.city.street_y(at.x,at.z)+.1
	g.fx.puff(at,plan.way*4.+Vector3.UP*1.5,.9,.7,Color(.52,.48,.42),.4)
	for i in 2:g.fx.mote(at+Vector3(rng.randf_range(-.4,.4),.05,rng.randf_range(-.4,.4)),-plan.way*rng.randf_range(4.,11.)+Vector3.UP*rng.randf_range(1.,5.),.07,.4,g.fx.GOLD)
	plan.scrape=plan.get("scrape",0.)-dt
	if plan.scrape<=0.:
		plan.scrape=.11
		plan.bumps=plan.get("bumps",0)+1
		g.city.damage(at,2.,15.)
		g.sound.cue("masonry",at,.6,1.1)
		_shake(at,.09,40.)
		if plan.bumps%3==0:
			_shards(at,3)
			g.safe=0.
			g.harm(2.5,at)
			if !holding:return
	if stop or plan.left<=0. or clock>7.:
		plan.sling=0.
		var wall_:=_wall_ahead(unit.position+plan.way*4.,plan.way)
		if wall_:plan.at=wall_.at
		rig.play("hook")
		g.sound.cue("swing",core(),1.,.5)

func _sling():
	var from:Vector3=g.body.position
	g.safe=0.
	g.harm(9.,from)
	if !holding:return
	var t:=maxf(.1,from.distance_to(plan.at)/52.)
	_let_go(_flight(from,plan.at,t,24.))
	g.safe=.6
	g.sound.cue("throw",core(),1.,.6)
	g.sound.cue("blast",core(),.6,.9)
	g.fx.wave(core(),7.,GAMMA,.4)
	g.punch=maxf(g.punch,3.)

## Her body into the ground: the street breaks, and so does what stands close by.
func _slam(at:Vector3,reach:float,force:float):
	g.city.damage(at,reach,force,true)
	_blasts.append([.09,at+Vector3.UP*1.5,reach*2.,force*1.1])
	_throw_out(at,reach*2.6,force*.85)
	g.city.kit.fell(at,reach*2.2,force*1.2)
	g.fx.dust(at,reach,8)
	_shake(at,.3,60.)

## Which way the camera looks while he has her: at his face, or from beside him as he runs.
func watch()->float:return yaw+lerpf(PI+.73,.85,smoothstep(0.,.8,plan.get("ran",0.)))

func _grip():
	var palm:Vector3=rig.palm(true)
	if plan.has("way"):
		var road:float=unit.position.y
		var out:Vector3=-plan.way
		if plan.has("sling"):out=((palm-unit.position)*FLAT).normalized()
		else:
			# low enough for her head to reach the road
			var fall:=clampf(palm.y-road-.25,0.,.93) # she is about a metre long in his grip
			out=out*sqrt(1.-fall*fall)+Vector3.DOWN*fall+unit.basis.x*.1*sin(clock*17.)
		g.pin(palm,yaw,out.normalized(),road)
		return
	var floor_y:float=unit.position.y if plan.has("down") else g.city.street_y(palm.x,palm.z)
	var direction:Vector3=-unit.basis.z
	var t:float=plan.get("down",0.)
	var high:=smoothstep(.45,3.6,palm.y-floor_y)
	# The torso trails the wrist through the swings, then goes flat at impact.
	var sweep:=.43*sin(t*PI/.79+1.4)
	var drag:=direction.rotated(Vector3.UP,sweep)+Vector3.DOWN*minf(1.3*high,maxf(0.,palm.y-floor_y-.33)*.64)
	if t>1.79:drag=drag.lerp(Vector3.UP+direction*.32,smoothstep(1.79,2.31,t))
	g.pin(palm,yaw,drag.normalized(),floor_y)
	if !plan.has("down") or plan.hits>=3 or t<[.13,.83,1.62][plan.hits]:return
	plan.hits+=1
	var at:=palm+direction*.85
	at.y=floor_y+.21
	var first:bool=plan.hits==1
	rig.jar(Vector3.DOWN*(28. if first else 16.))
	# Throw dust out of the frame instead of hiding the next swing.
	_slam(at,6.4 if first else 4.6,30. if first else 20.)
	for i in 8:
		var dir:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/8.)
		g.fx.puff(at+dir*.7,dir*4.6+Vector3.UP*.55,1.04,.56,Color(.52,.48,.42),.4)
	g.fx.flash(at,3.,GAMMA,.51)
	g.sound.cue("masonry",at,.74,.89)
	g.sound.cue("blast",at,.56,.71)
	g.fx.wave(at,15. if first else 8.,GAMMA,.55)
	g.sound.cue("punch",at,.95,.65+.04*plan.hits)
	g.fx.kick=.27
	g.freeze=.052
	_shards(at,9)
	g.safe=0.
	g.harm(14. if first else 8.,at)
func _let_go(push:Vector3):
	holding=false
	g.caught=false
	g.hero.rotation=Vector3(0.,g.facing,0.)
	g.hero.global_position=g.body.position
	if push!=Vector3.ZERO:g.knock(push)

# ---- being hit ----

func vulnerable()->bool:
	return fighting() and life>0. and unit.visible and !unit.world_hold and state!="sunk"

# A short skid leaves the current attack intact. Poise prevents a second launch.
func spell_hit(push:Vector3,damage:float):
	if !vulnerable():return
	if poise>0. or state in ["hurled","down","cling"]:
		damage*=.5
		push*=.35
	if state not in ["hurled","down","cling"]:
		if grounded:spell_push=(spell_push+push).limit_length(20.)
		elif poise<=0.:vel+=push
	rig.jar(push*.6)
	_take_hit(damage)

## Bolts chip; strong hits send it through the block.
func struck(v:Vector3):
	if !fighting() or unit.damage_cd>g.seconds or state=="sunk":return
	unit.damage_cd=g.seconds+.07
	var force:=v.length()
	var heavy:=force>13.
	# a hit on its middle has no direction of its own: send it away from her
	if (v*FLAT).length()<force*.35:v=(((unit.position-g.body.position)*FLAT).normalized()*.9+Vector3.UP*.42)*force
	var harm_:=clampf(force*1.75,24.,95.) if heavy else 3.6
	rig.jar(v.limit_length(40.)*(.6 if heavy else .35))
	if heavy:
		g.fx.blast(core(),3.2,GAMMA,.6)
		_shards(core(),7)
		g.sound.cue("masonry",core(),.9,.8)
	elif rng.randf()<.35:_shards(core(),1)
	_take_hit(harm_)
	if life<=0.:return
	if !heavy or poise>0. or state=="hurled":return
	if state=="down" and clock>.9:return
	throw_back(v.normalized()*clampf(force*1.25,30.,62.))

func _take_hit(amount:float):
	life=maxf(0.,life-amount)
	if life<=0.:finish()
	else:wrath.hurt(amount)

## The same push, turned until it no longer ends in the bay.
func _inland(from:Vector3,push:Vector3,reach:float)->Vector3:
	for turn:float in [0.,.5,-.5,1.,-1.,1.6,-1.6,2.3,-2.3,PI]:
		var p:=push.rotated(Vector3.UP,turn)
		var way:=(p*FLAT).normalized()
		if _dry(from+way*reach*.5)>14. and _dry(from+way*reach)>14.:return p
	return Vector3.UP*push.y

## Off his feet and through whatever stands behind him.
func throw_back(push:Vector3):
	if soaked>0.:push=_inland(unit.position,push,75.)
	if holding:_let_go(Vector3.UP*9.)
	if state=="quake":g.sound.stop_hulk()
	_drop()
	vel=push
	vel.y=maxf(vel.y,11.)
	unit.position.y+=.3
	grounded=false
	yaw=g.pop._yaw(-(vel*FLAT).normalized()) if (vel*FLAT).length()>1. else yaw
	_go("hurled")
	rig.rest("thrown",.14)
	g.sound.cue("creak",core(),1.,.5)
	g.punch=maxf(g.punch,3.)

func _drop():
	if carrying and is_instance_valid(item) and item.world_hold==4:
		item.world_hold=0
		if !item.broken and !item.sinking:g.pop.impulse(item,Vector3.UP*4.)
	item=null
	if plan.has("rock"):rocks.append([plan.rock,Vector3.UP*3.,3.])
	plan.erase("rock")
	carrying=false

func _tumble(dt:float):
	# between the walls of a building he keeps going level instead of dropping on its floor
	vel.y-=PULL*(.12 if !plan.has("bounces") and plan.get("walls",0)>0 and g.city.under_roof(unit.position) else 1.)*dt
	if !plan.has("soft"):
		if plan.has("bounces"):
			# Settle onto his back, rocking a little on each impact.
			lean=lerp_angle(lean,1.45+vel.y*.04,1.-exp(-dt*10.))
		else:lean=fposmod(lean+dt*7.5,TAU)
		if rng.randf()<dt*60.:g.fx.puff(core(),vel*.1,.8,.9,Color(.5,.47,.43),.5)
	_air_step(dt)

# ---- animation beats ----

func _beat(clip:String,number:int):
	if !on or wrath.beat(clip,number):return
	match clip:
		"grow":
			if scene!="arrive":return
			_swell=[.68,.84,1.][number-1]
			_size_v+=1.1
			var at:=unit.position+Vector3.UP*.4
			g.sound.cue("creak",at,1.,.5+.06*number)
			if number==2:
				# both fists into the street
				var fists:Vector3=(rig.palm(true)+rig.palm(false))*.5
				_quake(fists,[[0.,5.4,44.],[.09,10.5,36.],[.2,15.,30.]],1.5)
				gamma.burst(fists,6.5,.85)
				gamma.wall(fists,24.,.9,4.)
				gamma.crack(fists,13.)
				g.fx.shake(.16)
				_shards(fists,14)
				_throw_out(fists,22.,34.)
				g.sound.cue("thunderclap",at,1.,.72)
				g.sound.cue("collapse",at,.9,.8)
			else:
				gamma.wall(at-Vector3.UP*.4,9.+4.*number,.6,2.5)
				gamma.beat()
				g.shock.boom(at,.6+.2*number,.7)
				g.sound.cue("pulse",at,1.,.5)
				g.fx.kick=maxf(g.fx.kick,.16)
		"roar":_voice()
		"clap":
			if scene=="arrive":_clear_street()
		"throw":
			if state!="throw":return
			if number==1:
				carrying=true
				if item:
					g.magic.arts.detach(item)
					item.world_hold=4
					item.moved=true
					g.pop._walkspace.forget(item)
					g.sound.cue("metal",item.position,1.,.7)
				elif _spare:
					plan.rock=_spare.pop_back()
					plan.rock.visible=true
					var at:=_hands()
					g.fx.dust(at,3.,9)
					g.city.damage(unit.position-unit.basis.z*2.+Vector3.UP*.1,1.9,14.)
					g.sound.cue("masonry",at,1.,.62)
					_shards(at,8)
					g.fx.kick=maxf(g.fx.kick,.07)
				else:carrying=false
			elif carrying:_hurl()
		"jump":
			if state=="coil":
				if plan.has("wall"):_spring(plan.at)
				else:_spring(g.body.position)
		"punch","hook":
			if plan.has("sling"):
				if holding:_sling()
				return
			var reach:Vector3=g.body.position+Vector3.UP-core()
			g.sound.cue("swing",core(),1.,.55)
			if state!="leap" and reach.length()<5.6 and g.magic.host==null:_punch_hit(reach)
		"quake":
			if state!="quake":return
			var at:=unit.position-unit.basis.z*2.+Vector3.UP*.4
			g.sound.cue("thunderclap",at,.84,.72)
			g.sound.cue("collapse",at,.9,.77)
			_quake(at+Vector3.UP*2.,[[0.,9.,84.],[.1,17.,60.],[.22,SMASH_REACH,44.]],1.7)
			_throw_out(at,SMASH_REACH+4.,46.)
			g.city.kit.fell(at,SMASH_REACH+6.,40.)
			g.fx.spire(at,4.,19.,GAMMA,1.1)
			for i in 3:g.fx.wave(at,lerpf(14.,SMASH_REACH,i*.5),GAMMA,.5+.2*i)
			for i in 7:
				var way:=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/7.+rng.randf()*.5)
				g.fx.lightning(at,at+way*rng.randf_range(7.,14.),.1,GAMMA,.4)
			_shards(at,20)
			g.fx.kick=.36
			var gap:Vector3=g.body.position-at
			if gap.length()<SMASH_REACH:g.harm(lerpf(38.,14.,gap.length()/SMASH_REACH),at,((gap*FLAT).normalized()+Vector3.UP*.6).normalized()*lerpf(46.,26.,gap.length()/SMASH_REACH))

# ---- the end of it ----

func finish():
	_drop()
	wrath.clear()
	if _dry(unit.position)<9.:unit.position=_ashore(unit.position)
	if holding:_let_go(Vector3.ZERO)
	for r in rocks:_stow(r[0])
	rocks.clear()
	thrown.clear()
	scene="end"
	time=0.
	_step=0
	filmed=true
	unit.world_hold=AWAY
	unit.hostile=false
	unit.set_meta("hostile",false)
	vel=Vector3.ZERO
	lean=0.
	unit.position.y=_floor(unit.position)
	rig.pace=0.
	rig.rest("stagger")
	_free_hero()
	if filmed:
		g.magic.cinema_length=END
		g.magic.cinema=END
	# she takes a place in the air with a clear line to it
	var at:=unit.position
	var way:Vector3=((g.body.position-at)*FLAT).normalized()
	if way==Vector3.ZERO:way=Vector3.BACK
	_spot=at+way*13.+Vector3.UP*5.
	for i in 12:
		var d:=way.rotated(Vector3.UP,[0.,.4,-.4,.8,-.8,1.3,-1.3,1.9,-1.9,2.5,-2.5,PI][i])
		var p:=at+d*15.+Vector3.UP*5.
		if !g.trace(core(),p) and !g.trace(p,p+d*4.) and g.city.building_at(p.x,p.z,1.)==null:
			_spot=p
			break
	yaw=g.pop._yaw(((_spot-at)*FLAT).normalized())
	_side=1. if !g.trace(core(),core()+(_spot-core()).cross(Vector3.UP).normalized()*14.) else -1.

## True while the hero is holding the great beam, for her pose.
func beaming()->bool:return scene=="end" and time>1.46 and time<7.1
func hero_cast()->Array:
	var u:=remap(time,1.46,3.96,0.,.425)
	if time>=3.96:u=remap(time,3.96,4.19,.425,.492)
	if time>=4.19:u=remap(time,4.19,6.30,.492,.76)
	if time>=6.3:u=remap(time,6.30,7.1,.76,1.)
	return [g.hero.FINISHER,clampf(u,0.,1.)]

func _ending(dt:float):
	var at:=unit.position
	var fx=g.fx
	if time>1.4:
		g.flying=true
		g.body.position=g.body.position.lerp(_spot,1.-exp(-dt*(60. if time<1.5 else 6.)))
		g.body.velocity=Vector3.ZERO
		g.face((core()-g.body.position).normalized())
	if _due(0,.02):
		_voice(.9)
		fx.blast(core(),5.,GAMMA,1.)
		_shards(core(),16)
	if _due(1,1.9):
		g.sound.cue("awaken",g.magic.mana(),1.,.8)
		g.sound.cue("evocation",g.magic.mana(),1.,.7)
	var palms:Vector3=(g.hero.hand(false)+g.hero.hand(true))*.5
	var breast:Vector3=rig._tip(14)
	var line:=(breast-palms).normalized()
	breast-=line*SKIN
	if time>1.7 and time<4.05:
		# everything red in the street comes to her hands
		var u:=smoothstep(1.7,4.,time)
		var r:=.12+.75*u*u
		fx.orb("finisher",palms+line*(r+.1),r,1)
		fx.flash(palms+line*r,r*6.4,fx.CRIMSON,.46)
		fx.light(palms+line*.64,2.4+4.7*u,12.)
		for i in 5:
			var p:=palms+Vector3(rng.randfn(0.,1.),rng.randfn(0.,1.),rng.randfn(0.,1.)).normalized()*rng.randf_range(3.,8.)
			fx.mote(p,(palms-p)*2.4,.13,.4,fx.CRIMSON if i%2 else fx.LILAC)
		for i in 3:fx.ring(palms+line*r,1.+i*.8+u*1.6,Basis(line,time*(2.+i))*Vector3(sin(i*2.),1.,.3),.035,fx.CRIMSON if i%2 else fx.GOLD,.75*u,i==1)
		if rng.randf()<dt*14.:fx.lightning(palms,palms+Vector3(rng.randfn(0.,3.),rng.randfn(0.,3.),rng.randfn(0.,3.)),.05,fx.LILAC,.2)
	if _due(2,4.1):
		g.sound.cue("charged",palms,1.,.6)
		g.sound.cue("thunderclap",palms,1.,.9)
		fx.wave(palms,9.,fx.LILAC,.5)
		fx.kick=.3
		rig.rest("burn",.12)
	if time>4.1 and time<6.45:
		var u:=smoothstep(4.1,4.22,time)*(1.-smoothstep(6.2,6.45,time))
		var tip:=palms+line*breast.distance_to(palms)*minf(1.,(time-4.1)/.1) # it meets his chest and goes no further
		var thick:=(1.05+.16*sin(time*43.))*u
		fx.beam("finisher beam",palms,tip,thick*.62,fx.CRIMSON,1.25*u,1.)
		if time>4.19:fx.strike("on hulk",tip,-line,(.5+.05*sin(time*43.))*u,fx.CRIMSON,1.25*u)
		fx.shake(.34)
		var a:=line.cross(Vector3.UP).normalized()
		var b:=line.cross(a)
		for k in 3:
			var path:=PackedVector3Array()
			for i in 15:
				var s:=i/14.
				var w:=s*19.-time*21.+k*TAU/3.
				path.append(palms.lerp(tip,s)+(a*cos(w)+b*sin(w))*thick*(.35+.75*s))
			fx.ribbon(path,.2*u,fx.GOLD if k==0 else fx.CRIMSON,.9)
		fx.flash(tip,8.*u,fx.CRIMSON,.55)
		fx.light(tip,13.*u,24.)
		fx.light(palms,8.*u,12.)
		fx.kick=maxf(fx.kick,.1)
		if rng.randf()<dt*22.:fx.lightning(tip,tip+Vector3(rng.randfn(0.,5.),rng.randf_range(-2.,6.),rng.randfn(0.,5.)),.09,fx.CRIMSON,.2)
		plan.hum=plan.get("hum",0.)-dt
		if plan.hum<=0.:
			plan.hum=.3
			g.sound.cue("strike",core(),.75,.7)
			g.sound.cue("rumble",core(),.7,.8)
		rig.rage=1.
		var gone:=smoothstep(4.45,6.2,time)
		rig.dissolve=.6*gone # nothing of him is left at .6: the beam must not burn on against thin air
		for i in 5:
			var offset:Vector3=a*rng.randf_range(-1.4,1.4)+b*(gone*4.2-2.1+rng.randf_range(-.58,.58))
			fx.mote(core()+offset,line*rng.randf_range(5.,16.)+offset*1.7,.14,.66,fx.CRIMSON if i%3 else GAMMA)
	if _due(3,6.2):
		unit.visible=false
		fx.blast(core(),19.,fx.CRIMSON,1.8)
		for i in 4:fx.wave(at+Vector3.UP*(.2+i*1.2),16.+i*9.,fx.LILAC if i%2 else fx.CRIMSON,.7+.2*i)
		fx.spire(at,5.,34.,fx.CRIMSON,1.5)
		fx.burst(core(),13.,fx.GOLD)
		fx.kick=.4
		fx.shake(1.2)
		g.sound.cue("blast",at,1.,.55)
		g.sound.cue("thunder",at,1.,.7)
		g.sound.cue("release",at,1.,.6)
	if time>=END:
		g.magic.cinema=0.
		hide()
		g.wanted.clear()
		g.safe=2.
		g.life=100.
		g.camera_cut=true


# ---- the camera ----

func film(cam:Camera3D):
	var at:=unit.position
	var mid:=at+CORE
	var face:=Vector3(-sin(yaw),0.,-cos(yaw))
	var side:=face.cross(Vector3.UP)
	var eye:Vector3
	var look:Vector3
	var view:=50.
	var roll:=0.
	if scene=="arrive":
		var base:Vector3=banner.position
		if time<2.22:
			# Wide enough to hold both ends of the blast path.
			var u:=_easy(.4,2.2,"io")
			var head:Vector3=banner.head()
			eye=base+side*lerpf(6.6,4.7,u)+face*lerpf(4.5,2.9,u)+Vector3.UP*lerpf(1.32,.57,u)
			look=base.lerp(head,.52)+face*1.16+Vector3.UP*.43
			view=48.
			roll=.045*sin(u*PI)
		elif time<5.96:
			var u:=_easy(2.22,5.96,"io")
			var head:Vector3=banner.head()
			eye=head+face*lerpf(3.4,1.84,u)+side*lerpf(1.55,.24,u)-Vector3.UP*lerpf(.48,.22,u)
			look=head-Vector3.UP*lerpf(.27,.09,u)
			view=lerpf(39.,30.,u)
		elif time<ROAR:
			# low, and backing off as he outgrows the frame
			var u:=_easy(5.96,ROAR,"io")
			eye=at+face*lerpf(3.4,8.6,u)+side*lerpf(.7,3.6,u)+Vector3.UP*lerpf(.62,.9,u)
			look=at+Vector3.UP*(.35+2.35*BULK*_size)+face*.4
			view=lerpf(48.,55.,u)
			roll=-.045*u+.02*sin(time*3.)
		elif time<11.75:
			var u:=_easy(ROAR,11.75,"io")
			var skull:Vector3=rig.face()
			eye=skull+face*lerpf(3.,6.6,u)-side*lerpf(.62,1.8,u)-Vector3.UP*lerpf(.42,2.,u)
			look=skull-Vector3.UP*lerpf(.3,.94,u)
			view=lerpf(39.,47.,u)
		else:
			var u:=_easy(11.75,ARRIVE,"out")
			# far enough out to see the block around him come down
			eye=mid+face*lerpf(6.,19.,u)+side*lerpf(2.,8.5,u)+Vector3.UP*lerpf(-1.,6.2,u)
			look=mid+face*(1.+1.5*u)+Vector3.UP*lerpf(-.5,1.6,u)
			view=lerpf(54.,70.,u)
	else:
		var hers:Vector3=g.body.position+Vector3.UP*1.3
		var line:=(mid-hers).normalized()
		var across:=line.cross(Vector3.UP).normalized()*_side
		if time<1.45:
			var u:=_easy(0.,1.45,"out")
			eye=at+face*lerpf(6.4,5.4,u)+side*2.2+Vector3.UP*1.2
			look=mid+Vector3.UP*.7
		elif time<4.05: # round her as the charge builds
			var u:=_easy(1.45,4.05,"io")
			var turn:=lerpf(1.29,.89,u)*_side
			eye=hers+line.rotated(Vector3.UP,turn)*lerpf(3.95,3.34,u)+Vector3.UP*lerpf(-.5,-.15,u)
			look=hers+Vector3.UP*.02+line*.27
			view=lerpf(44.,36.,u)
			roll=.05*_side*u
		elif time<4.98: # over her shoulder, down the beam
			var u:=_easy(4.05,4.98,"out")
			eye=hers-line*lerpf(3.8,2.65,u)+across*1.58+Vector3.UP*.94
			look=hers.lerp(mid,.51)
			view=53.
		elif time<7.:
			var u:=_easy(4.98,7.,"io")
			eye=mid-line*lerpf(4.6,7.8,u)+across*lerpf(4.6,6.8,u)+Vector3.UP*1.25
			look=mid-line*.4
			view=53.
		else:
			var u:=_easy(7.,END,"io")
			eye=hers+line.rotated(Vector3.UP,.62*_side)*lerpf(3.1,4.6,u)+Vector3.UP*lerpf(-.3,.5,u)
			look=hers+Vector3.UP*.05
			view=46.
	var from:=look if scene=="arrive" else look+Vector3.UP*.3
	var hit:Dictionary=g.trace(from,eye)
	if hit:eye=hit.position+(from-hit.position).normalized()*.25
	eye.y=maxf(eye.y,g.city.street_y(eye.x,eye.z)+.3)
	if g.shake>0. and g.fx.kick>.001:eye+=Vector3(rng.randfn(0.,1.),rng.randfn(0.,1.),rng.randfn(0.,1.))*g.fx.kick*g.shake*.55
	cam.global_position=eye
	if eye.distance_squared_to(look)>.01:cam.look_at(look)
	cam.rotate_object_local(Vector3.BACK,roll)
	cam.fov=view+g.punch
	if scene=="end":g.fx.sway(cam,g.shake)
	if _loud>.01:_jolt(cam)
	if scene=="arrive":
		var head:Vector3=banner.head() if time<5.96 else rig.face()
		g.city.kit.frame_subject(head,look)
		var body:=AABB(g.hero.global_position-Vector3(.6,.1,.6),Vector3(1.2,2.5,1.2))
		g.hero.visible=!g.city.kit.covers_subject(eye,body)
		g.fx.frame_subject(head,look)

# ---- lettering ----

## Align the lettering by its lower edge above the cinematic bars.
func _wordmark(ui,texture:Texture2D,region:Rect2,bottom:float,width:float,alpha:float):
	var size:=region.size*(width/region.size.x)
	var bounds:=Rect2(Vector2(960.-size.x*.5,bottom-size.y),size)
	ui.draw_texture_rect_region(texture,bounds,region,Color(1.,1.,1.,alpha))

func card(ui,full:Rect2):
	if !busy():return
	var title:=Rect2(Vector2.ZERO,WORDMARK.get_size())
	if scene=="arrive" and time>9.62 and time<11.94:
		var fade:=1.-smoothstep(11.55,11.94,time)
		var reveal:=smoothstep(9.62,9.94,time)
		var scale:=Rig.bezier(clampf((time-9.62)/.48,0.,1.),Rig.EASE.back)
		_wordmark(ui,WORDMARK,title,full.end.y-90.,lerpf(390.,560.,scale),fade*reveal)
	elif scene=="end" and time>7.2:
		var out:=1.-smoothstep(END-.5,END,time)
		var reveal:=smoothstep(7.2,7.5,time)
		_wordmark(ui,WORDMARK,title,full.end.y-172.,432.,out*reveal)
		var result:=smoothstep(7.38,7.8,time)
		_wordmark(ui,DEFEATED,DEFEATED_REGION,full.end.y-90.,354.,out*result)

func bar(ui):
	if !on:return
	var w:=846.
	var at:=Vector2(960.-w*.5,92.)
	_wordmark(ui,WORDMARK,HULK_REGION,at.y-7.,212.,1.)
	ui.draw_rect(Rect2(at-Vector2(5.,5.),Vector2(w+10.,32.)),Color(.04,.02,.02,.82))
	ui.draw_rect(Rect2(at,Vector2(w,22.)),Color(.038,.14,.053,.9))
	ui.draw_rect(Rect2(at,Vector2(w*shown,22.)),Color(.89,1.,.66,.62))
	var full:=w*clampf(life/FULL,0.,1.)*(clampf(shown*FULL/maxf(1.,life),0.,1.) if scene=="arrive" else 1.)
	ui.draw_rect(Rect2(at,Vector2(full,22.)),Color(.19,.77,.075))
	ui.draw_rect(Rect2(at,Vector2(full,8.)),Color(.62,1.,.19,.84))
	for i in range(1,10):ui.draw_line(at+Vector2(w*i*.1,0.),at+Vector2(w*i*.1,22.),Color(.04,.02,.02,.7),2.)
	if scene!="end":wrath.bars(ui,at,w)
