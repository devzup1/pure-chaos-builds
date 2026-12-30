extends RefCounted
## Close-range controls for an inhabited body. One captive at most, released on every exit.
const REACH=1.68
const CONTACT=.115
const DURATION=.39
var g
var held=null
var focus=null
var age=0.
var combo=0
var next_side=1
var locked=Vector3.FORWARD
var punching=false
var buffered=false
var since=2.
var shots=0
var check_in=0.
var strain=0.
var approach=null

func setup(game):
	g=game

func forward()->Vector3:
	return Basis(Vector3.UP,g.yaw)*Vector3.FORWARD

func face(a,d:Vector3):
	a.heading=d
	a.rotation=Vector3(0,atan2(-d.x,-d.z),0)

func candidate(host,reach:float,aim:Vector3):
	var best=null
	var score=INF
	var chest=host.position+Vector3.UP*1.15
	for who in g.pop.people:
		if who==host or not who.visible or who.broken or who.free_fall or who.ragtime>.18 or who.grappled:continue
		var diff:Vector3=who.position-host.position
		if absf(diff.y)>.94:continue
		diff.y=0.
		var distance=diff.length()
		if distance>reach:continue
		var facing=aim.dot(diff.normalized()) if distance>.08 else 1.
		if facing<.26 and distance>.44:continue
		var rank=distance+(1.-facing)*1.45
		if rank>=score or g.trace(chest,who.position+Vector3.UP*1.08):continue
		score=rank
		best=who
	return best

func enter():
	approach=null
	age=0.
	combo=0
	since=2.
	punching=false
	buffered=false
	check_in=0.
	focus=null
	g.magic.focus=null

func leave():
	approach=null
	if held:drop(false)
	var host=g.magic.host
	if host:
		host.punch_t=0.
		host.grappling=false
		host.punch_side=1
	buffered=false
	punching=false
	focus=null
	g.magic.focus=null

func punch():
	var host=g.magic.host
	if !host or host.free_fall:return
	if host.punch_t>0.:
		if host.punch_t<.19:buffered=true
		return
	if since>.88:combo=0
	since=0.
	combo=combo%3+1
	var other=held if held else candidate(host,REACH,forward())
	approach=other if !held else null
	var dir:Vector3=other.position-host.position if other else forward()
	dir.y=0.
	locked=dir.normalized() if dir.length_squared()>.005 else forward()
	host.punch_side=1 if held else next_side
	next_side=-host.punch_side
	face(host,locked)
	host.punch_t=DURATION
	punching=true
	g.sound.cue("swing",host.position+Vector3.UP*1.35,.46,.95 if combo==3 else 1.1)

func connect_fist(host):
	approach=null
	if host.free_fall:return
	var who=held if held else candidate(host,1.10,locked)
	if !who:return
	shots+=1
	var hit=who.position+Vector3.UP*(1.23 if held else 1.43)
	var finisher=combo==3
	g.sound.cue("punch",hit,.97 if finisher else .81,.84 if finisher else 1.)
	g.fx.kick=maxf(g.fx.kick,.1 if finisher else .058)
	g.freeze=maxf(g.freeze,.052 if finisher else .029)
	g.punch=maxf(g.punch,1.7 if finisher else .81)
	g.pop.panic(who.position,5.2)
	who.recoil=.31
	if held:
		if finisher:drop(true)
		return
	var side=locked.cross(Vector3.UP)*float(host.punch_side)
	var speed=10.8 if finisher else 5.8
	g.pop.impulse(who,locked*speed+side*.92+Vector3.UP*(4.1 if finisher else 2.65))

func grip():
	var host=g.magic.host
	if held:
		drop(false)
		return
	if !host or host.free_fall or host.punch_t>.14:return
	var who=candidate(host,REACH,forward())
	if !who:
		g.notice("Face a nearby person to grab",.95)
		return
	g.pop._stand(who)
	if who.free_fall:return
	who.path.clear()
	who.order="grapple"
	who.ragtime=0.
	who.vel=Vector3.ZERO
	who.speed=0.
	who.grappled=true
	who.moved=true
	who.mode=3.
	g.pop._play(who,"nervous",.12)
	held=who
	host.grappling=true
	combo=0
	age=0.
	strain=0.
	g.sound.cue("grapple",host.position,.79)
	face(host,forward())
	face(who,-forward())

func drop(throwing:bool):
	var host=g.magic.host
	if host:host.grappling=false
	if !held:return
	var who=held
	held=null
	who.grappled=false
	who.mode=0.
	who.order=""
	who.danger=host.position if host else who.position-forward()
	who.scared=5.
	who.recoil=.28
	if who.broken or !who.visible:return
	if throwing:
		g.sound.cue("throw",who.position,.79,.87)
		g.pop.impulse(who,forward()*(12.5+minf(3.,age*3.))+Vector3.UP*(4.6+clampf(g.pitch*3.,-.8,2.4)))
		g.fx.kick=maxf(g.fx.kick,.09)
		if host:
			host.punch_side=1
			host.punch_t=.275
			punching=false
	else:
		g.sound.cue("cloth",who.position,.38,.8)

func hold(host,dt:float):
	var who=held
	if host.free_fall or who.free_fall or who.broken or !who.visible or who.position.distance_to(host.position)>2.25:
		drop(false)
		return
	age+=dt
	var d=forward()
	face(host,d)
	# Keep both feet on the same story. Sweep turns and stop the grip at a wall.
	var origin=host.position+Vector3.UP
	var goal=host.position+d*.745-d.cross(Vector3.UP)*.07
	var from=who.position+Vector3.UP
	var ray=g.trace(origin,goal+Vector3.UP+d*.29)
	if !ray:ray=g.trace(from,goal+Vector3.UP)
	# An instanced vehicle or furnishing need not have a physics body.
	# The captive must clear the same footprint as an unassisted walker.
	var pull:Vector3=goal-who.position
	pull.y=0.
	var blocked=pull.length_squared()>.000001 and g.pop._walkspace.sweep(who.position,pull,who.radius)!=Vector3.ZERO
	if ray or blocked:
		strain+=dt
		if strain>.2:drop(false)
		return
	strain=0.
	goal.y=g.city.floor_at(goal+Vector3.UP*.6)
	if absf(goal.y-host.position.y)>.65:
		drop(false)
		return
	who.position=who.position.lerp(goal,1.-exp(-22.*dt))
	face(who,-d)

func step(dt:float):
	var host=g.magic.host
	if !host:return
	since+=dt
	if held:hold(host,dt)
	if host.punch_t>0.:
		host.punch_t=maxf(0.,host.punch_t-dt)
		if host.punch_t>.12 and !held:face(host,locked)
		# Close a short gap with a collision-tested step. Only register a
		# free hit if the target is still within arm's reach at contact.
		if punching and approach and !host.free_fall and !approach.broken and approach.visible:
			var separation:float=(approach.position-host.position).dot(locked)
			if separation>.87:g.pop._step(host,locked*minf(separation-.87,dt*7.15),true)
		if punching and host.punch_t<=DURATION-CONTACT:
			punching=false
			connect_fist(host)
		if host.punch_t==0. and buffered:
			buffered=false
			punch()
	check_in-=dt
	if check_in<=0.:
		check_in=.07
		focus=held if held else candidate(host,REACH,forward())
		g.magic.focus=focus

