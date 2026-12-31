extends RefCounted
## Awakening turns boosted flight into this: a shock front, a cocoon of chaos magic, and nothing left standing near her path.
const TOP:=132.       # metres a second; boosted flight does 52
const KICK:=88.       # she leaves the shock front at this speed
const REACH:=13.      # everything this near her path is hit
const STRIDE:=9.      # metres between two blows
var g
var on:=false
var heat:=0.          # 0 off, 1 fully wrapped in magic
var blows:=0
var _rest:=0.
var _crack:=0.
var _last:=Vector3.ZERO
var _path:=PackedVector3Array()
var _rings:=[]        # place, direction, age

func setup(game):g=game

func reset():
	on=false
	heat=0.
	_rest=0.
	_crack=0.
	_path.clear()
	_rings.clear()

## Called before she is moved. Returns her velocity, with the kick on the first step.
func steer(direction:Vector3,boost:bool,v:Vector3)->Vector3:
	var go:bool=!g.magic.doom_awake and boost and g.flying and g.magic.awake>0. and !g.magic.host and !g.sea.under and direction.length()>.5
	if go and !on:
		on=true
		_last=g.magic.mana()
		v=direction.normalized()*maxf(v.length(),KICK)
		if _rest<=0.:_boom(direction.normalized())
	elif !go:on=false
	return v

func _boom(way:Vector3):
	_rest=1.1
	var at:Vector3=g.magic.mana()
	g.shock.boom(at,1.5,.85)
	g.fx.wave(at,44.,g.fx.LILAC,.8)
	g.fx.wave(at,20.,g.fx.CRIMSON,.5)
	g.fx.burst(at,13.,g.fx.CRIMSON,0,.6)
	g.fx.surge(at,14.)
	g.fx.light(at,11.,34.)
	g.fx.kick=maxf(g.fx.kick,.42)
	g.fx.pulse=maxf(g.fx.pulse,.9)
	for i in 3:_rings.append([at-way*2.5*i,way,-.05*i])
	# a skirt of torn air behind her, square to the way she goes
	var side:Vector3=way.cross(Vector3.UP if absf(way.y)<.9 else Vector3.RIGHT).normalized()
	for i in [10,16,24,32][g.quality]:
		var out:Vector3=side.rotated(way,i*2.39996)
		g.fx.puff(at-way*2.+out*2.4,out*randf_range(17.,27.)-way*randf_range(3.,9.),randf_range(1.,2.),randf_range(.35,.75),Color(.86,.8,.84),.34)
	g.punch=13.
	g.freeze=.04
	g.sound.cue("thunderclap",at,1.15,.78)
	g.sound.cue("blast",at,1.,.62)
	g.sound.cue("launch",at,.95,.7)
	_blow(at,REACH+3.)

## Walls, vehicles, people and furniture near her path. No flash of its own, so twenty a second stay readable.
func _blow(at:Vector3,reach:float):
	blows+=1
	var m=g.magic
	var way:Vector3=g.body.velocity.normalized()
	g.city.damage(at,reach,30.,true)
	g.pop.panic(at,reach*2.2)
	for a in g.pop.targets:
		if !a.visible or a.broken or a.world_hold or a.kind=="boss" or a==m.grab or a in m.weaving.salvo:continue
		var d:Vector3=m.mid(a)-at
		var far:=d.length()
		if far>reach:continue
		var hard:=1.15-far/reach
		if a.kind=="prop" and hard>.55:g.pop.shatter(a)
		else:g.pop.impulse(a,(d.normalized()+way*.7+Vector3.UP*.6).normalized()*(16.+34.*hard))

func tick(dt:float):
	_rest=maxf(0.,_rest-dt)
	# Landing can end flight after steer() has run, so check again before
	# applying damage or drawing the shell. Releasing boost in flight still fades.
	if !g.flying or g.magic.host or g.sea.under or g.magic.awake<=0.:
		on=false
		heat=0.
	heat=move_toward(heat,1. if on else 0.,dt*(7. if on else 2.4))
	var v:Vector3=g.body.velocity
	var at:Vector3=g.magic.mana()
	if on:
		if at.distance_to(_last)>40.:_last=at # she was put somewhere else
		if at.distance_to(_last)>=STRIDE:
			_last=at
			_blow(at+v.normalized()*7.,REACH)
			g.fx.kick=maxf(g.fx.kick,.13)
	for i in range(_rings.size()-1,-1,-1):
		var r:Array=_rings[i]
		r[2]+=dt
		if r[2]>.7:
			_rings.remove_at(i)
			continue
		if r[2]<0.:continue
		var u:float=r[2]/.7
		g.fx.ring(r[0],2.+30.*(1.-pow(1.-u,2.5)),r[1],.16*(1.-u)+.03,g.fx.CRIMSON if i%2 else g.fx.LILAC,1.-u)
	if heat<=0.:
		_path.clear()
		return
	_cloak(dt,at,v)

func _cloak(dt:float,at:Vector3,v:Vector3):
	var fx=g.fx
	var way:Vector3=v.normalized() if v.length()>2. else -g.hero.global_basis.z.normalized()
	var side:Vector3=way.cross(Vector3.UP if absf(way.y)<.95 else Vector3.RIGHT).normalized()
	var fast:=smoothstep(30.,110.,v.length())*heat
	if _path.is_empty() or _path[0].distance_to(at)>1.:_path.insert(0,at)
	if _path.size()>40:_path.resize(40)
	if _path.size()>1 and _path[0].distance_to(_path[1])>9.:_path.resize(1)
	# the shell of magic pressed around her, blunt in front and drawn out behind
	for i in 2:
		var o=fx.orb("rush%d"%i,at-way*(1.3+1.2*i),1.,2+i,fx.CRIMSON,(.42-.17*i)*heat)
		o.basis=Basis(side,way,side.cross(way)).orthonormalized()*Basis.from_scale(Vector3(3.1+.7*i,7.+2.*i,3.1+.7*i))
	fx.flash(at-way*.6,3.,fx.CRIMSON,.22*heat)
	fx.light(at,5.*heat,17.)
	# strands wound around the shell
	for k in [4,5,7,8][g.quality]:
		var pts:=PackedVector3Array()
		for j in 12:
			var u:=j/11.
			var ang:float=fx.time*13.+k*2.39996-u*5.2
			var r:float=(.75+1.2*sqrt(u))*(1.-.35*u)*(1.+.12*sin(fx.time*31.+k*3.))
			pts.append(at+way*(1.9-u*(5.+1.5*fast))+side.rotated(way,ang)*r)
		fx.ribbon(pts,.2,fx.CRIMSON if k%3 else fx.LILAC.lerp(fx.GOLD,.3*(k%2)),heat,k%2==0)
	# air breaking over her: cones of thin rings
	for i in 4:
		var u:=fposmod(fx.time*3.2+i*.25,1.)
		fx.ring(at+way*(1.7-u*9.),.5+u*4.6,way,.035,fx.GOLD if i==0 else fx.CRIMSON,fast*(1.-u)*.75)
	# the scar she leaves in the air
	if _path.size()>4:
		for s in [-1.,0.,1.]:
			var pts:=PackedVector3Array()
			# it ends short of the lens, or it would fill the picture
			for j in _path.size():
				var spot:Vector3=_path[j]-Vector3.UP*(.35+j*.12)+side.rotated(way,fx.time*4.+j*.3)*s*(.45+j*.06)
				if j and spot.distance_squared_to(g.camera.global_position)<14.:break
				pts.append(spot)
			if pts.size()>2:fx.ribbon(pts,.4 if s==0. else .2,fx.CRIMSON if s==0. else fx.LILAC,.6*heat,true)
	for i in [2,3,4,6][g.quality]:
		var out:Vector3=side.rotated(way,randf()*TAU)
		fx.mote(at+out*randf_range(.6,1.8)+way*randf_range(-3.,1.),-way*randf_range(4.,16.)+out*randf_range(2.,9.),randf_range(.12,.34),randf_range(.3,.8),fx.CRIMSON.lerp(fx.GOLD,randf()*.7))
	_crack-=dt
	if _crack<=0. and fast>.3:
		_crack=randf_range(.045,.1)
		var out:Vector3=side.rotated(way,randf()*TAU)
		fx.lightning(at+out,at+out*randf_range(4.,8.)-way*randf_range(4.,12.),.045,fx.LILAC if randf()<.4 else fx.CRIMSON,.16)
		if at.y<24.:
			var foot:Vector3=at-way*randf_range(0.,10.)+side*randf_range(-9.,9.)
			foot.y=g.city.roof_at(foot)+.1
			if foot.y<at.y+4.:fx.lightning(at,foot,.08,fx.CRIMSON,.2)
