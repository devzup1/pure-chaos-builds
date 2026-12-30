extends RefCounted
## From inside a host: chaos magic builds up in the body until it goes off. Filmed as a short scene.
const BUILD:=2.45     # seconds until the blast
const AFTER:=1.9      # and how long the camera stays on it
const WIDE:=27.       # everything within this many metres goes
const RINGS:=[[.0,11.,58.],[.1,19.,46.],[.24,WIDE,38.]] # the blast grows outward: when, how far, how hard
const BEATS:=[.0,.62,1.13,1.54,1.86,2.1,2.28]
var g
var time:=-1.         # below zero nothing is happening
var at:=Vector3.ZERO  # the middle of it
var gone:=false       # the body has gone off
var filmed:=false
var _foot:=Vector3.ZERO
var _yaw:=0.
var _side:=1.
var _far:=Vector3.ZERO
var _beat:=0
var _ring:=0
var _lifted:=[]
var _was:=Transform3D.IDENTITY
var _crack:=0.

func setup(game):g=game

func busy()->bool:return time>=0.
func filming()->bool:return busy() and filmed

func start()->bool:
	var h=g.magic.host
	if !h or busy() or h.broken:return false
	g.magic.duel.leave()
	time=0.
	gone=false
	filmed=g.cinematics
	_beat=0
	_ring=0
	_foot=h.position
	at=h.position+Vector3.UP*1.1
	_yaw=atan2(-h.heading.x,-h.heading.z)
	_was=g.camera.global_transform
	# film from the side with more room
	_side=1. if _room(_yaw+PI-.7,4.)>=_room(_yaw+PI+.7,4.) else -1.
	if filmed:
		g.magic.cinema_length=BUILD+AFTER
		g.magic.cinema=g.magic.cinema_length
	_lifted.clear()
	for a in g.pop.targets:
		if _lifted.size()>=[8,11,14,18][g.quality]:break
		if a==h or !g.magic.weaving._ok(a) or a.position.distance_squared_to(_foot)>150.:continue
		g.magic.arts.detach(a)
		_lifted.append([a,a.position+Vector3.UP*randf_range(1.1,3.4),randf()*.9])
	g.pop.panic(_foot,34.)
	g.sound.cue("possess",at,1.,.7)
	g.sound.cue("evocation",at,1.1,.8)
	g.fx.wave(_foot+Vector3.UP*.1,9.,g.fx.LILAC,.7)
	return true

func _room(turn:float,far:float)->float:
	var way:=Vector3.BACK.rotated(Vector3.UP,turn)
	var hit:Dictionary=g.trace(at,at+way*far)
	return at.distance_to(hit.position) if hit else far

func stop():
	if !busy():return
	if g.magic.host:g.magic.host.surge=0.
	time=-1.
	if filmed:
		g.magic.cinema=0.
		filmed=false
		g.camera_cut=true
	_lifted.clear()

## How fast the world runs meanwhile. The moment of the blast is drawn out.
func pace()->float:
	if !gone:return 1.
	return lerpf(.3,1.,smoothstep(.15,.85,time-BUILD))

func step(dt:float,real_dt:float):
	if !busy():return
	time+=real_dt
	g.safe=maxf(g.safe,.6)
	if !gone:
		var h=g.magic.host
		if !h or h.broken or !h.visible:
			stop()
			return
		if time<BUILD:_gather(h,dt)
		else:_burst(h)
	if gone:
		var since:=time-BUILD
		while _ring<RINGS.size() and since>=RINGS[_ring][0]:
			var r:Array=RINGS[_ring]
			g.magic.impact(at,r[1],r[2],1.9 if _ring else 2.6)
			_ring+=1
		if _ring>=RINGS.size() and (!filmed or since>=AFTER):stop()

func _gather(h,dt:float):
	var fx=g.fx
	var u:=clampf(time/BUILD,0.,1.)
	var k:=u*u
	h.surge=clampf(u*1.25,.02,1.)
	var shake:=Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.))*.012*k
	g.pop.suspend(h,_foot+Vector3.UP*(1.35*smoothstep(0.,.75,u))+shake,.12)
	at=h.position+Vector3.UP*1.12
	for item in _lifted:
		var a=item[0]
		if !g.magic.weaving._ok(a) or u<item[2]*.5:continue
		g.pop.suspend(a,item[1]+Vector3.UP*k*1.6,.12)
	while _beat<BEATS.size() and time>=BEATS[_beat]:
		g.sound.cue("pulse",at,.75+.07*_beat,.72+.07*_beat)
		fx.wave(at,2.5+_beat*1.1,fx.CRIMSON,.35)
		fx.kick=maxf(fx.kick,.05+.025*_beat)
		_beat+=1
	# a sigil under the body
	fx.ring(_foot+Vector3.UP*.12,.5+2.6*smoothstep(0.,.5,u),Vector3.UP,.045,fx.CRIMSON,minf(1.,u*4.),true)
	fx.ring(_foot+Vector3.UP*.14,.4+4.6*smoothstep(.2,.9,u),Vector3.UP,.03,fx.LILAC,.7*smoothstep(.2,.4,u))
	# threads drawn in from all around, tighter and faster
	for i in [4,6,8,10][g.quality]:
		var pull:=fposmod(time*(.7+1.1*u)+i*.31,1.)
		var tilt:float=sin(i*2.1)*.9
		var pts:=PackedVector3Array()
		for j in 10:
			var w:=clampf(pull-j*.045,0.,1.)
			var r:=lerpf(5.4,.12,pow(w,.7))
			var ang:float=i*2.39996+w*6.5+time*1.5
			pts.append(at+Vector3(cos(ang)*r,tilt*r*.55,sin(ang)*r))
		fx.ribbon(pts,.1+.2*u,fx.CRIMSON if i%3 else fx.LILAC,smoothstep(0.,.2,u)*sin(PI*pull),i%2==0)
	fx.orb("fuse",at+Vector3.UP*.12,.1+.34*k+.03*sin(time*40.)*u,1,fx.CRIMSON,.45+.5*u)
	if u>.35:fx.orb("fuse2",at,.9+.5*k,2,fx.LILAC,.75*smoothstep(.35,.7,u))
	fx.flash(at,1.4+4.2*k,fx.CRIMSON,.35+.5*u)
	fx.light(at,1.5+7.*k,6.+13.*u)
	for i in 3:
		var out:=Vector3(randfn(0.,1.),randfn(0.,.6),randfn(0.,1.)).normalized()
		fx.mote(at+out*randf_range(2.,4.5),-out*randf_range(3.,7.)*(.5+u),randf_range(.08,.2),.5,fx.CRIMSON.lerp(fx.GOLD,randf()*.5))
	_crack-=dt
	if _crack<=0.:
		_crack=lerpf(.17,.035,u)
		var way:=Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
		var foot:=_foot+way*randf_range(1.5,3.+6.*u)
		foot.y=g.city.floor_at(foot+Vector3.UP*1.4)+.05
		fx.lightning(at+way*.2,foot if randf()<.7 else at+way*2.6+Vector3.UP*randf_range(.5,2.4),.025+.035*u,fx.LILAC if randf()<.4 else fx.CRIMSON,.13)
		if randf()<.4:g.sound.cue("spark",at,.3+.3*u,.9+.5*u)

func _burst(h):
	gone=true
	var fx=g.fx
	h.surge=0.
	g.magic.host=null
	g.magic.host_time=0.
	g.pop.command(h,"release")
	g.pop.shatter(h)
	g.shock.boom(at,2.4,1.25)
	fx.burst(at,17.,fx.CRIMSON,0,1.1)
	fx.burst(at,11.,fx.LILAC,0,.8)
	fx.wave(at,52.,fx.LILAC,1.2)
	fx.wave(at,30.,fx.GOLD,.8)
	fx.spire(_foot,4.2,34.,fx.CRIMSON,1.7)
	fx.spire(_foot,2.,20.,fx.GOLD,1.3)
	fx.surge(at,17.)
	fx.light(at+Vector3.UP*2.,16.,55.)
	fx.kick=.6
	fx.pulse=1.4
	g.punch=9.
	g.sound.cue("blast",at,1.2,.56)
	g.sound.cue("thunderclap",at,1.15,.66)
	g.sound.cue("collapse",at,.95,.8)
	if !filmed:
		g.notice("Detonated   /   Returned to your body")
		return
	# the side on which the lens can stand furthest back
	var best:=-1.
	for i in 12:
		var turn:float=_yaw+PI+i*TAU/12.
		var way:=Vector3(sin(turn)*.9,.43,cos(turn)*.9).normalized()
		var eye:=at+Vector3.UP*2.
		var hit:Dictionary=g.trace(eye,eye+way*38.)
		var far:float=eye.distance_to(hit.position)-.6 if hit else 38.
		if far>best+.5:
			best=far
			_far=way*far
	_was=Transform3D.IDENTITY

func film(cam:Camera3D):
	var fx=g.fx
	var eye:Vector3
	var look:Vector3
	var view:=46.
	if !gone:
		var u:=clampf(time/BUILD,0.,1.)
		# in front of the body and a little below it, circling closer
		var turn:float=_yaw+PI+_side*lerpf(1.05,.18,smoothstep(0.,1.,u))
		look=at+Vector3.UP*lerpf(.0,.3,u)
		eye=look+Vector3(sin(turn),lerpf(.05,-.34,u),cos(turn)).normalized()*lerpf(4.3,1.9,smoothstep(0.,.95,u))
		view=lerpf(50.,40.,u)
		var hit:Dictionary=g.trace(look,eye)
		if hit:eye=hit.position+(look-hit.position).normalized()*.2
		eye.y=maxf(eye.y,g.city.floor_at(look)+.18)
	else:
		var u:=(time-BUILD)/AFTER
		look=at+Vector3.UP*lerpf(2.,5.,u)
		eye=at+Vector3.UP*2.+_far.rotated(Vector3.UP,_side*.16*u)*lerpf(.86,1.,1.-pow(1.-u,2.))
		view=62.
	if g.shake>0. and fx.kick>.001:
		eye+=Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.))*fx.kick*g.shake*(.12 if !gone else .7)
	cam.global_position=eye
	cam.look_at(look)
	if !gone and time<.35:
		# slide over from the view behind the body
		var k:=smoothstep(0.,.35,time)
		cam.global_transform=_was.interpolate_with(cam.global_transform,k)
	cam.fov=view+g.punch
