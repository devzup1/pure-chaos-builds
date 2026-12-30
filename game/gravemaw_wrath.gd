extends RefCounted
## What Hulk does once she has angered him: the rage bar and its thirty seconds, the charged thunderclap
## with the bar that breaks it, the clap that knocks her out of the air, and the wall he tears off and throws.
const FILL:=420.             # damage that fills the rage bar
const SURGE:=30.
const WINDUP:=15.            # seconds until the charged clap lands
const BREAK:=200.            # damage that stops it
const PAUSE:=42.             # at least this long between two of them
const FALLOFF:=100.          # full strength nearby, still dangerous across the map
const DAMAGE_FAR:=65.
const DAMAGE_NEAR:=90.
const CONTACT:=1.27          # when the palms meet in the clap
const CLOSE:=34.             # reach of the smaller clap
const GRID:=Vector2i(22,16)  # the torn-off wall is made of half metre pieces
const CELL:=.5
const GAMMA:=Color(.28,1.,.095)
const EMBER:=Color("ff7a1f")
const FLAT:=Vector3(1.,0.,1.)

var b
var g
var rage:=0.
var shown:=0.
var surge:=0.                # seconds of the supercharge left
var guard:=0.                # what is left of the bar that breaks the charge
var guard_shown:=0.
var rest:=20.                # until the next charged clap may begin
var tremor:=0.
var pulse:=0.
var slab:={}                 # the wall in his hands or in the air
var _node:Node3D
var _brick:MultiMesh
var _pane:MultiMesh
var _cells:=PackedByteArray()
var _tones:=PackedColorArray()
var _whole:=1.

func setup(boss):
	b=boss
	g=b.g

func clear():
	rage=0.
	shown=0.
	surge=0.
	guard=0.
	guard_shown=0.
	tremor=0.
	rest=20.
	drop()

func charging()->bool:return b.state=="storm"

# ---- what her hits do ----

func hurt(amount:float):
	if surge<=0. and b.state!="surge":rage=minf(1.,rage+amount/FILL)
	if !charging() or guard<=0.:return
	guard-=amount
	if guard<=0.:_break()

func _break():
	guard=0.
	b.poise=0.
	var at:Vector3=b.core()
	g.fx.blast(at,9.,GAMMA,1.4)
	g.fx.burst(at,11.,GAMMA,0,.9)
	for i in 3:g.fx.wave(at,9.+i*7.,GAMMA if i%2 else g.fx.LILAC,.45+.15*i)
	for i in 7:g.fx.lightning(at,at+Vector3(randfn(0.,6.),randf_range(-2.,7.),randfn(0.,6.)),.1,GAMMA,.35)
	g.sound.cue("release",at,1.,.7)
	g.sound.cue("thunderclap",at,.7,1.2)
	g.fx.kick=maxf(g.fx.kick,.2)
	b.throw_back(((at-g.body.position)*FLAT).normalized()*34.+Vector3.UP*13.)
	g.notice("Guard Broken!",1.6)

# ---- choosing ----

func odds(list:Dictionary,far:float,high:float,ashore:bool):
	if surge>0.:
		if g.flying and high>4. and (g.body.position-b.core()).length()<CLOSE-6.:list.skyclap=10.
		if slab.is_empty() and far>14.:list.peel=8.
	elif rest<=0.:list.storm=5. if ashore else 2.

## True when it could start.
func begin(kind:String)->bool:
	match kind:
		"surge":
			b._go("surge")
			b.poise=4.5
			b.rig.play("roar")
			g.sound.cue("pulse",b.core(),1.,.55)
			g.sound.cue("creak",b.core(),1.,.5)
		"storm":
			b._go("storm",{next=0.})
			b.poise=WINDUP+2.
			guard=BREAK
			guard_shown=1.
			rest=PAUSE
			b.rig.play("storm")
			g.sound.hulk_line("roar",1.6,.92,5.)
			g.sound.cue("charged",_thunder_origin(),1.,.6)
			g.notice("Break Hulk's Guard!",3.2)
			g.pop.panic(b.unit.position,70.)
		"skyclap":
			b._go("skyclap")
			b.poise=1.6
			b.rig.play("clap",1.2)
			g.sound.cue("creak",b.core(),1.,.7)
			g.sound.cue("swing",b.core(),1.,.5)
		"peel":
			var spot:=facade()
			if spot.is_empty():return false
			b._go("peel",spot)
	return true

# ---- each frame ----

func tick(dt:float):
	shown=move_toward(shown,rage,dt*.7)
	guard_shown=move_toward(guard_shown,guard/BREAK,dt*.8)
	rest-=dt
	if surge>0.:
		surge-=dt
		rage=clampf(surge/SURGE,0.,1.)
		_rampage(dt)
		if surge<=0.:
			rage=0.
			g.sound.cue("release",b.core(),.9,.6)
	_fly(dt)

func think(dt:float,here:Vector3):
	var t:float=b.clock
	match b.state:
		"surge":
			b._face(dt,here,3.)
			b._walk(dt,Vector3.ZERO,0.)
			b.rig.maw=move_toward(b.rig.maw,1. if t>.72 and t<2.7 else 0.,dt*8.)
			b.rig.rage=minf(1.,b.rig.rage+dt*2.)
			if t<.86:
				for i in 3:
					var way:=Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
					g.fx.mote(b.core()+way*randf_range(3.,8.),-way*9.,.13,.4,GAMMA)
			if t>3.:b._done(.3)
		"storm":_gather(dt,here,t)
		"skyclap":
			b._face(dt,here+Vector3.UP,5.)
			b._walk(dt,Vector3.ZERO,0.)
			b.rig.rage=1.
			if t>CONTACT/1.2+.42:
				b.plan={hit="ankle"}
				b._spring(here,.6)
		"peel":_approach(dt)
		"rip":_rip(dt,t)

## The clip callbacks that belong to these moves. True when one was handled.
func beat(clip:String,number:int)->bool:
	match clip:
		"roar":
			if b.state=="surge":_ignite()
			else:return false
		"clap":
			if b.state=="storm":_shatter()
			elif b.state=="skyclap":_pressure()
			else:return false
		"peel":
			if b.state=="rip":[_dig,_tear,_heave][number-1].call()
		_:return false
	return true

# ---- the supercharge ----

func _ignite():
	surge=SURGE
	rage=1.
	tremor=1.
	var at:Vector3=b.unit.position+Vector3.UP
	g.sound.hulk_line("roar",2.3,1.,9.)
	g.sound.cue("thunder",at,1.,.6)
	g.sound.cue("collapse",at,.8,.75)
	g.fx.blast(at,12.,GAMMA,1.6)
	g.fx.spire(b.unit.position,3.,22.,GAMMA,1.3)
	b._quake(at,[[0.,5.,32.],[.14,11.,26.]],1.6)
	b._throw_out(at,28.,26.)
	g.pop.panic(at,60.)
	g.fx.kick=.42
	var gap:Vector3=(g.body.position-at)*FLAT
	if gap.length()<20.:g.harm(4.,at,(gap.normalized()+Vector3.UP*.5)*14.)

func _rampage(dt:float):
	var core:Vector3=b.core()
	b.rig.rage=1.
	g.fx.light(core+b.unit.basis.z*-1.2,2.2+.9*sin(g.seconds*9.),10.,GAMMA)
	if randf()<dt*26.:g.fx.mote(core+Vector3(randfn(0.,1.3),randf_range(-2.4,1.6),randfn(0.,1.3)),Vector3.UP*randf_range(2.,5.),.11,.7,GAMMA)
	if randf()<dt*5.:g.fx.lightning(core+Vector3(randfn(0.,.8),randf_range(-1.,1.8),randfn(0.,.8)),b.unit.position+Vector3(randfn(0.,3.),.1,randfn(0.,3.)),.05,GAMMA,.16)
	# the whole district trembles with him
	tremor-=dt
	if tremor>0.:return
	tremor=randf_range(1.7,2.9)
	g.fx.kick=maxf(g.fx.kick,.13)
	g.sound.cue("rumble",g.body.position,.95,.62)
	g.fx.wave(b.unit.position+Vector3.UP*.12,26.,GAMMA,.9)
	for i in 3:
		var way:=Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
		var from:Vector3=(core if i else g.body.position+Vector3.UP*2.)+Vector3.UP*randf_range(1.,9.)
		var hit:Dictionary=g.trace(from,from+way*48.)
		if !hit:continue
		g.city.smash(hit.position,2.6)
		g.fx.dust(hit.position,1.8,4)

# ---- the charged thunderclap ----

## Keep the directional warning audible even on the other island.
func _thunder_origin()->Vector3:
	var eye:Vector3=g.camera.global_position
	return eye+(b.core()-eye).limit_length(32.)

func _gather(dt:float,here:Vector3,t:float):
	b._face(dt,here,1.4)
	b._walk(dt,Vector3.ZERO,0.)
	# A collapsing floor can interrupt his charge and replace the attack plan.
	if !charging():
		guard=0.
		return
	var u:=clampf(t/WINDUP,0.,1.)
	b.rig.rage=u
	b.rig.maw=move_toward(b.rig.maw,.35+.5*u if t<WINDUP-.4 else .9,dt*3.)
	if t>=WINDUP-CONTACT and b.rig.clip!="clap" and !b.plan.has("done"):b.rig.play("clap")
	if b.plan.has("done"):
		if !b.rig.busy():b._done(1.8)
		return
	var left:Vector3=b.rig.palm(false)
	var right:Vector3=b.rig.palm(true)
	var foot:Vector3=b.unit.position+Vector3.UP*.14
	for palm in [left,right]:
		g.fx.flash(palm,1.6+3.6*u,GAMMA,.45+.4*u)
		g.fx.light(palm,1.2+3.4*u,7.+6.*u,GAMMA)
	# the street empties into his hands
	for i in 1+int(5.*u):
		var way:=Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)
		var from:Vector3=foot+way*randf_range(6.,12.+20.*u)+Vector3.UP*randf_range(0.,5.)
		g.fx.mote(from,((left if i%2 else right)-from)*1.7,.08+.1*u,.55,GAMMA)
	g.fx.ring(foot,3.+3.*u+.3*sin(t*9.),Vector3.UP,.05+.1*u,GAMMA,.5+.4*u)
	g.fx.ring(foot,maxf(6.,30.*fposmod(-t*.5,1.)),Vector3.UP,.06,GAMMA,.22+.3*u)
	if randf()<dt*(3.+16.*u):g.fx.lightning(left,right,.03+.07*u,GAMMA,.14)
	if randf()<dt*(2.+9.*u):g.fx.lightning(left if randf()<.5 else right,foot+Vector3(randfn(0.,4.),0.,randfn(0.,4.)),.05+.05*u,GAMMA,.2)
	b.plan.next-=dt
	if b.plan.next>0.:return
	b.plan.next=lerpf(1.25,.3,u)
	var source:=_thunder_origin()
	g.sound.cue("pulse",source,.7+.3*u,.55+.55*u)
	g.sound.cue("rumble",source,.5+.5*u,.6+.3*u)
	g.fx.kick=maxf(g.fx.kick,.05+.12*u)
	g.fx.pulse=maxf(g.fx.pulse,.08+.15*u)
	g.fx.wave(foot,7.+16.*u,GAMMA,.5)
	# the ground gives way in a circle round him, so that he himself stays in sight
	var crack:=foot+Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)*randf_range(6.,9.+7.*u)
	g.fx.dust(crack,1.3+u,2)
	if u>.4:g.city.damage(crack,1.4+1.6*u,9.+10.*u)

func _shatter():
	b.plan.done=true
	guard=0.
	b.poise=.6
	var at:Vector3=b.unit.position+Vector3.UP*1.6
	b._clear_street()
	b._blasts.append([.44,at+Vector3.UP*2.,42.,36.])
	g.city.kit.fell(at,58.,60.)
	for i in 3:g.fx.wave(at,60.+i*26.,GAMMA,1.+.3*i)
	g.fx.spire(b.unit.position,6.,46.,GAMMA,1.7)
	g.sound.cue("far_thunder",_thunder_origin(),1.,.7)
	g.freeze=.09
	g.fx.kick=.6
	var gap:Vector3=g.body.position-at
	if g.magic.host:g.magic.unhost()
	var near:=1.-clampf(gap.length()/FALLOFF,0.,1.)
	var impact:Vector3=g.body.position+Vector3.UP-gap.normalized()
	g.harm(lerpf(DAMAGE_FAR,DAMAGE_NEAR,near),impact)
	if !b.on or g.caught or g.life<=0.:return
	# no shield is heavy enough to stand still in this
	g.knock(((gap*FLAT).normalized()+Vector3.UP*.34).normalized()*lerpf(46.,78.,near))

# ---- the clap that takes her out of the air ----

func _pressure():
	var hands:Vector3=(b.rig.palm(true)+b.rig.palm(false))*.5
	var to:Vector3=g.body.position+Vector3.UP-hands
	var way:=to.normalized()
	g.sound.cue("thunderclap",hands,1.,1.05)
	g.sound.cue("blast",hands,.8,.75)
	g.fx.kick=maxf(g.fx.kick,.24)
	g.fx.blast(hands,6.,GAMMA,1.2)
	g.shock.boom(hands,1.2,.6)
	for i in 5:g.fx.ring(hands+way*(3.+i*5.5),2.4+i*1.9,way,.16-.02*i,GAMMA,.9-.13*i)
	for i in 2:g.fx.wave(hands,CLOSE*(.6+.5*i),GAMMA,.4+.15*i)
	b._throw_out(b.unit.position,18.,20.)
	if to.length()>CLOSE or !g.magic.host and g.body.is_on_floor():return
	if !g.harm(6.,hands):return
	if b.on:g.knock(way*FLAT*6.+Vector3.UP*4.)

# ---- the wall ----

## The nearest front he can reach on foot, a damaged one first.
func facade()->Dictionary:
	var from:Vector3=b.unit.position
	var best:={}
	var score:=INF
	for s in g.city.buildings:
		if s.lost:continue
		var c:Vector2=s.rect.get_center()
		var half:Vector2=s.rect.size*.5
		if absf(from.x-c.x)>half.x+36. or absf(from.z-c.y)>half.y+36.:continue
		for n:Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]:
			var face:=Vector3(c.x,0.,c.y)+n*(half.x if n.x else half.y)
			var out:float=(from-face).dot(n)
			if out<1.5:continue
			var along:=n.cross(Vector3.UP)
			var span:float=(half.y if n.x else half.x)-6.
			var at:=face+along*clampf((from-face).dot(along),-maxf(0.,span),maxf(0.,span))
			at.y=g.city.street_y(at.x+n.x*3.,at.z+n.z*3.)
			var far:float=((from-at)*FLAT).length()
			var cost:float=far-(22. if s.damaged else 0.)
			if far>36. or cost>=score or b._dry(at+n*4.)<9.:continue
			if g.trace(from+Vector3.UP*2.5,at+n*2.2+Vector3.UP*2.5):continue
			var solid:=0
			for spot in [Vector2(-3.,2.4),Vector2(3.,2.4),Vector2(0.,6.4),Vector2(-3.4,7.6),Vector2(3.4,7.6)]:
				var eye:Vector3=at+along*spot.x+Vector3.UP*spot.y
				var hit:Dictionary=g.trace(eye+n*2.6,eye-n*1.4)
				if hit and hit.normal.dot(n)>.8:solid+=1
			if solid<3:continue
			score=cost
			best={at=at,normal=n,tone=s.shells[0].piece.tone if s.shells else Color("a08f80")}
	return best

func _approach(dt:float):
	var goal:Vector3=b.plan.at+b.plan.normal*2.5
	var d:Vector3=(goal-b.unit.position)*FLAT
	if b.clock>4.:
		b._done(.2)
		return
	if d.length()>1.1:
		b._face(dt,goal,9.)
		var free:bool=b._walk(dt,d.normalized(),minf(19.,6.+b.clock*30.))
		if free or d.length()>3.:return
	b._go("rip",b.plan)
	b.poise=2.
	b.rig.play("peel")
	g.sound.hulk_line("roar",1.1,1.1)

func _rip(dt:float,t:float):
	b._walk(dt,Vector3.ZERO,0.)
	if t<1.7:b._face(dt,b.unit.position-b.plan.normal*9.,8.)
	else:b._face(dt,b._ahead(.6),4.6)
	b.rig.maw=move_toward(b.rig.maw,.8 if t>.7 and t<1.9 or t>2.9 and t<3.5 else 0.,dt*7.)
	if t>.6 and t<1.6 and randf()<dt*36.:
		var hand:Vector3=b.rig.palm(randf()<.5)
		g.fx.dust(hand,.9,2)
		b._shards(hand,1)
	if slab.has("held"):
		_hold(dt)
		# If Wanda shatters the wall in his hands, there is nothing left to hurl.
		if slab.is_empty():
			b.poise=0.
			b._done(.25)
			return
	if !b.rig.busy() and t>3.4:b._done(.7)

func _dig():
	for side in [true,false]:
		var hand:Vector3=b.rig.palm(side)-b.plan.normal*.6
		g.city.damage(hand,1.5,14.)
		g.fx.dust(hand,1.6,5)
		b._shards(hand,5)
	g.sound.cue("masonry",b.core(),1.,.75)
	g.sound.cue("creak",b.core(),1.,.6)
	g.fx.kick=maxf(g.fx.kick,.1)

func _tear():
	g.frame_watch.mark("wall_rip",b.plan.at)
	var n:Vector3=b.plan.normal
	var mid:Vector3=b.plan.at+Vector3.UP*(CELL*GRID.y*.5+1.)
	_build(b.plan.tone)
	slab={held=0.,from=Transform3D(Basis(Vector3.UP,b.g.pop._yaw(-n)),mid+n*.3),vel=Vector3.ZERO,left=7.,nick=0.}
	_node.global_transform=slab.from
	_node.visible=true
	g.city.damage(mid-n*.4,5.6,30.,true)
	g.fx.dust(mid,6.,14)
	b._shards(mid,18)
	g.sound.cue("collapse",mid,1.,.8)
	g.sound.cue("crash",mid,1.,.6)
	g.fx.kick=maxf(g.fx.kick,.24)

func _grip()->Transform3D:
	var hands:Vector3=b._hands()
	var back:float=clampf((hands-b.core()).dot(b.unit.basis.z),-1.5,1.5)*.3
	var turn:=Basis(Vector3.UP,b.yaw)*Basis(Vector3.RIGHT,back)
	return Transform3D(turn,hands+turn.y*(CELL*GRID.y*.5-.3))

func _hold(dt:float):
	slab.held+=dt
	var to:=_grip()
	var u:float=b.Rig.bezier(clampf(slab.held/.5,0.,1.),b.Rig.EASE.io)
	_node.global_transform=slab.from.interpolate_with(to,u) if u<1. else to
	_shots(dt,_node.global_transform)
	if randf()<dt*9.:g.fx.dust(_node.global_position-Vector3.UP*3.,1.2,1)

func _heave():
	if !slab.has("held"):return
	g.frame_watch.mark("wall_throw",_node.global_position)
	slab.erase("held")
	var from:Vector3=_node.global_position
	var speed:float=40.
	var t:=.5
	for i in 5:t=clampf(from.distance_to(b._ahead(t))/speed,.2,3.)
	slab.vel=b._flight(from,b._ahead(t),t,6.)
	g.sound.cue("throw",from,1.,.5)
	g.sound.cue("whoosh",from,1.,.55)
	g.fx.wave(from,7.,GAMMA,.4)
	g.fx.kick=maxf(g.fx.kick,.12)

func _fly(dt:float):
	if slab.is_empty() or slab.has("held"):return
	slab.vel.y-=6.*dt
	slab.left-=dt
	slab.nick-=dt
	var was:Transform3D=_node.global_transform
	var next:=was
	next.origin+=slab.vel*dt
	# broadside on to where it is going, leaning back a little
	var flat:Vector3=(slab.vel*FLAT).normalized()
	next.basis=was.basis.slerp(Basis(Vector3.UP,g.pop._yaw(flat))*Basis(Vector3.RIGHT,.09)*Basis(Vector3.BACK,.12*sin(slab.left*1.7)),1.-exp(-dt*5.)).orthonormalized()
	_shots(dt,was)
	if slab.is_empty():return
	var mid:Vector3=next.origin
	var hit:Dictionary=g.trace(was.origin,mid+slab.vel.normalized()*.5)
	if hit or slab.left<0. or mid.y<g.city.street_y(mid.x,mid.z)+1.2:
		_crash(hit.position if hit else mid)
		return
	_node.global_transform=next
	if randf()<dt*22.:g.fx.dust(mid+next.basis*Vector3(randf_range(-5.,5.),-3.,0.),.8,1)
	if slab.nick<=0.:
		# an edge that clips a building breaks off and takes some of it along
		slab.nick=.06
		for corner in [Vector2(-4.6,-3.2),Vector2(4.6,-3.2),Vector2(-4.6,3.2),Vector2(4.6,3.2)]:
			var a:Vector3=was*Vector3(corner.x,corner.y,0.)
			var touch:Dictionary=g.trace(a,a+slab.vel*.07)
			if touch and punch(corner,1.5)>0:
				g.city.damage(touch.position,2.2,22.)
				g.sound.cue("masonry",touch.position,.8,.8)
		g.wanted.muted=true
		for a in g.pop.units:
			if a.broken or !a.visible or a.world_hold:continue
			var p:Vector3=next.affine_inverse()*g.magic.mid(a)
			if absf(p.x)<5.4 and absf(p.y)<4. and absf(p.z)<2.6:g.pop.impulse(a,slab.vel*.6+Vector3.UP*6.)
		g.wanted.muted=false
	_meet(was,next)

## Her bolts chip it, a charged blast goes straight through. Either opens a hole she fits into.
func _shots(dt:float,was:Transform3D):
	var list:Array=g.magic.missiles
	for i in range(list.size()-1,-1,-1):
		var m:Array=list[i]
		var path:Vector3=(m[1]-slab.vel)*dt
		var a:Vector3=was.affine_inverse()*(m[0]-path*1.05)
		var c:Vector3=was.affine_inverse()*(m[0]+path*.1)
		if a.z*c.z>0. or is_equal_approx(a.z,c.z):continue
		var p:=a.lerp(c,a.z/(a.z-c.z))
		if !_solid(Vector2(p.x,p.y),.2):continue
		var big:bool=m[4]
		punch(Vector2(p.x,p.y),(2.1+1.1*clampf((m[3]-4.5)/9.,0.,1.)) if big else 1.25)
		var at:Vector3=was*Vector3(p.x,p.y,0.)
		g.fx.blast(at,4.5 if big else 1.9,g.fx.CRIMSON,1.2 if big else .6)
		g.sound.cue("blast" if big else "masonry",at,.9,1.1)
		list.remove_at(i)
		if _left()<.42:
			_crash(was.origin,false)
			return

func _index(x:int,y:int)->int:return y*GRID.x+x

func _solid(p:Vector2,room:float)->bool:
	for y in range(floori((p.y-room)/CELL+GRID.y*.5),floori((p.y+room)/CELL+GRID.y*.5)+1):
		for x in range(floori((p.x-room)/CELL+GRID.x*.5),floori((p.x+room)/CELL+GRID.x*.5)+1):
			if x>=0 and y>=0 and x<GRID.x and y<GRID.y and _cells[_index(x,y)]==1:return true
	return false

func _left()->float:return _cells.count(1)/_whole

## Knocks a round piece out of the wall. The pieces that came loose.
func punch(p:Vector2,radius:float)->int:
	var n:=0
	var frame:=_node.global_transform
	# A full collapse is immediately hidden. No need to zero 704 transforms or
	# raycast the ground for each fleck. Reuse one floor result per 2 m patch.
	var all:=radius>=20.
	var floors:={}
	for y in GRID.y:
		for x in GRID.x:
			var i:=_index(x,y)
			if _cells[i]==0:continue
			var at:=(Vector2(x+.5,y+.5)-Vector2(GRID)*.5)*CELL
			if at.distance_to(p)>radius*(.93+.14*fposmod(i*.618,1.)):continue
			var glass:=_cells[i]==2
			_cells[i]=0
			if !all:
				var layer:=_pane if glass else _brick
				layer.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
			n+=1
			if n%(3 if all and g.quality<3 else 2):continue
			var from:Vector3=frame*Vector3(at.x,at.y,0.)
			var push:Vector3=slab.get("vel",Vector3.ZERO)*.35+frame.basis*Vector3(at.x-p.x,at.y-p.y,randf_range(-2.,2.))*3.+Vector3.UP*3.
			var key:=Vector2i(floori(from.x*.5),floori(from.z*.5))
			if !floors.has(key):floors[key]=g.city.floor_at(from)
			g.pop._fragment(from,push,Vector3(.42,.34,.3)*randf_range(.5,1.2),_tones[i],0 if glass else 1,randf_range(1.6,3.2),floors[key])
	return n

## Does she hit it, or go through?
func _meet(was:Transform3D,next:Transform3D):
	var step:float=g.get_physics_process_delta_time()
	var a:Vector3=was.affine_inverse()*(g.body.position-g.body.velocity*step+Vector3.UP)
	var c:Vector3=next.affine_inverse()*(g.body.position+Vector3.UP)
	if a.z*c.z>0. and minf(absf(a.z),absf(c.z))>.5 or slab.has("met"):return
	if absf(c.x)>CELL*GRID.x*.5+.2 or absf(c.y)>CELL*GRID.y*.5+.8:return
	var blocked:=false
	for up in [-.75,-.3,.15,.6]:blocked=blocked or _solid(Vector2(c.x,c.y+up),.22)
	slab.met=true
	var at:Vector3=next*Vector3(c.x,c.y,0.)
	if !blocked:
		# through the hole, or a window
		punch(Vector2(c.x,c.y),.6)
		g.sound.cue("whoosh",at,1.,1.2)
		g.fx.wave(at,4.,g.fx.CRIMSON,.35)
		return
	if g.magic.host:return
	if !g.harm(30.,at,slab.vel.normalized()*46.+Vector3.UP*7.):
		if g.magic.guardian:_crash(at,false)
		return
	if slab.is_empty() or !b.on:return
	g.sound.cue("crash",at,1.,.7)
	g.fx.dust(at,3.,8)
	punch(Vector2(c.x,c.y),1.6)

func _crash(at:Vector3,wide:=true):
	g.frame_watch.mark("wall_crash",at)
	var vel:Vector3=slab.vel
	punch(Vector2.ZERO,99.)
	drop()
	g.fx.dust(at,6.,14)
	g.sound.cue("collapse",at,1.,.85)
	g.sound.cue("masonry",at,1.,.7)
	if wide:
		b._shards(at,14)
		g.city.damage(at+vel.normalized(),6.,36.,true)
		g.wanted.burst(at,6.5,30.,18.)

func drop():
	slab={}
	if _node:_node.visible=false

# Allocate during Combat setup and share the city's existing rubble pipeline.
# The first rip must never create a new triplanar material or compile a shader.
func prepare_wall():
	if _node:return
	_node=Node3D.new()
	_node.name="TornFacade"
	_node.visible=false
	g.pop.add_child(_node)
	for glass in [false,true]:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=g.city._shards.mesh
		mm.instance_count=GRID.x*GRID.y
		mm.custom_aabb=AABB(Vector3(-6.,-4.5,-1.),Vector3(12.,9.,3.))
		for i in mm.instance_count:mm.set_instance_custom_data(i,Color(0,0,0,0 if glass else 10))
		var item:=MultiMeshInstance3D.new()
		item.multimesh=mm
		item.material_override=g.city._trim
		_node.add_child(item)
		if glass:_pane=mm
		else:_brick=mm
	var decor:=RandomNumberGenerator.new()
	decor.seed=1949
	# bent reinforcement along the torn edges
	var rods:=[]
	for i in 26:
		var side:=i%4
		var s:=decor.randf_range(-1.,1.)
		var p:=Vector3(s*5.,3.6*(1. if side==0 else -1.),.1) if side<2 else Vector3(5.*(1. if side==2 else -1.),s*3.6,.1)
		rods.append([p,p*Vector3(1.16,1.2,1.)+Vector3(decor.randfn(0.,.2),decor.randfn(0.,.2),decor.randf_range(-.1,.6)),.035])
	b.rig._mesh(_node,b.rig.mats,[],rods)
	_cells.resize(GRID.x*GRID.y)
	_tones.resize(GRID.x*GRID.y)

func _build(tone:Color):
	tone=tone.lerp(Color("8a7463"),.45)*.88
	if !_node:prepare_wall()
	for y in GRID.y:
		for x in GRID.x:
			var i:=_index(x,y)
			var edge:=mini(mini(x,GRID.x-1-x),mini(y,GRID.y-1-y))
			# two storeys of three windows, with the edge of the floor between them
			var bay:=posmod(x-1,7)
			var row:=posmod(y,8)
			var window:bool=bay>=2 and bay<5 and row>=2 and row<6 and x>0 and x<GRID.x-1
			var sill:bool=bay>=1 and bay<6 and row in [1,6]
			var kind:=2 if window else 1
			if edge==0 and randf()<.62 or edge==1 and randf()<.24 or window and randf()<.3:kind=0
			_cells[i]=kind
			var at:=Vector3((x+.5-GRID.x*.5)*CELL,(y+.5-GRID.y*.5)*CELL,0.)
			var none:=Transform3D(Basis.from_scale(Vector3.ZERO),at)
			var deep:=.46
			var shift:=0.
			if sill:
				deep=.68
				shift=-.1
			elif row==7:
				deep=randf_range(.9,1.7) # what is left of the floor behind it
				shift=deep*.5-.23
			_tones[i]=Color(.16,.22,.26) if window else (tone.lightened(.22) if sill else tone*randf_range(.82,1.08))
			_brick.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(CELL,CELL,deep)),at+Vector3(0.,0.,shift)) if kind==1 else none)
			_brick.set_instance_color(i,_tones[i])
			_pane.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(CELL,CELL,.05)),at+Vector3(0.,0.,.08)) if kind==2 else none)
			_pane.set_instance_color(i,_tones[i])
	_whole=maxf(1.,_cells.count(1))

# ---- the bars ----

func bars(ui,at:Vector2,w:float):
	var hot:=surge>0.
	var beat_:=.5+.5*sin(g.seconds*11.)
	var y:=at.y+32.
	ui.draw_rect(Rect2(at.x-4.,y-4.,w+8.,20.),Color(.04,.02,.02,.82))
	ui.draw_rect(Rect2(at.x,y,w,12.),Color(.17,.06,.02,.9))
	var tint:=EMBER.lerp(Color("ffe08a"),.5*beat_) if hot else Color("b8361a").lerp(EMBER,shown)
	ui.draw_rect(Rect2(at.x,y,w*shown,12.),tint)
	ui.draw_rect(Rect2(at.x,y,w*shown,4.),Color(1.,.86,.55,.55))
	ui.txt("RAGE",Vector2(at.x-16.,y+12.),20,tint if hot else Color(1.,.78,.6,.9),ui.bold,2)
	if !charging() or b.plan.has("done"):return
	y+=30.
	var left:=maxf(0.,WINDUP-b.clock)
	ui.draw_rect(Rect2(at.x-4.,y-4.,w+8.,24.),Color(.04,.02,.02,.82))
	ui.draw_rect(Rect2(at.x,y,w,16.),Color(.1,.08,.12,.9))
	ui.draw_rect(Rect2(at.x,y,w*guard_shown,16.),Color(1.,1.,1.,.5))
	ui.draw_rect(Rect2(at.x,y,w*clampf(guard/BREAK,0.,1.),16.),Color("e8c8ff").lerp(Color("ff5a7a"),beat_*clampf(1.-left/5.,0.,1.)))
	ui.txt("BREAK",Vector2(at.x-16.,y+15.),20,Color("e8c8ff"),ui.bold,2)
	ui.txt("%d"%ceili(left),Vector2(at.x+w+16.,y+16.),26,Color(1.,.9,.8),ui.bold)
