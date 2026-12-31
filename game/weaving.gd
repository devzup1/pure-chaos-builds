extends RefCounted
## Interactions between schools. All jobs below advance on simulation time.
## Reuse the city's actual debris, and stagger launched bodies by distance.
var g
var p:
	get:return g.magic
var fx
var pop
var watch=[]
var salvo=[]
var volley_time=0.
var volley_target=Vector3.ZERO
var spark_time=0.
var vacuum=0.
var halo=[]
var hunk=[]
var center=Vector3.ZERO
var flying_chunk=false
var velocity=Vector3.ZERO
var wall_spin=Basis.IDENTITY
var slab_age=0.
var life=0.
var intensity=0.
var crackle=0.
var constellated=false
var wind=[]
var wind_time=0.
var wind_origin=Vector3.ZERO
var wind_dir=Vector3.ZERO
const PEARL=Color(1.,.59,.46)
const RUBY=Color(1.,.009,.115)
const PLUM=Color(.68,.085,1.)

func setup(main):
	g=main
	fx=g.fx
	pop=g.pop

func clear():
	salvo.clear()
	watch.clear()
	halo.clear()
	wind.clear()
	if flying_chunk:slab_drop(false)
	wind_time=0.
	intensity=0.
	vacuum=0.
	volley_time=0.
	constellated=false

## Anything that can be hit. The boss can be struck, never held.
func _foe(a):return _ok(a) or a and a.kind=="boss" and !a.world_hold
func _ok(a):
	return a and a.kind!="boss" and !a.broken and a.visible and !a.world_hold and !a.sinking and !a.grappled and a!=p.grab and a!=p.host

func weather(id):
	var src=p.mana()
	if id=="gale":
		wind_time=.87
		wind_origin=src
		wind_dir=p.aim_dir
		wind.clear()
		g.sound.cue("repulse",src,.93,1.2)
		g.sound.cue("whoosh",src,.85,.69)
		return
	var origin=g.hero.hand(false)
	var next=p.target(2,p.sight_reach)
	var at=p.mid(next) if next else p.aim
	if !next and at.distance_to(src)>110.:at=src+p.aim_dir*55.
	var struck=[]
	for i in (12 if p.awake>0. else 8):
		if next:
			at=p.mid(next)
			struck.append(next)
		fx.lightning(origin,at,.19 if i==0 else .115,RUBY,.42+.045*i)
		fx.lightning(origin,at,.042,PEARL,.3+.045*i)
		fx.light(at,5.,7.)
		fx.wave(at,3.4,PLUM,.3+.03*i)
		fx.burst(at,3.1,PLUM,3,.4+.05*i)
		if next:
			p.arts.detach(next)
			pop.impulse(next,(at-origin).normalized()*27.+Vector3.UP*10.)
		elif i==0:
			p.impact(at,6.,24.,1.)
		origin=at
		next=null
		var best=18.*18.
		for a in pop.targets:
			if !_foe(a) or struck.has(a):continue
			var d=origin.distance_squared_to(a.position)
			if d<best and !g.trace(origin,p.mid(a)):
				best=d
				next=a
		if !next:break
	g.sound.cue("strike",src,.91,1.13)

func _gust(dt):
	wind_time-=dt
	var d=(.87-wind_time)*53.
	var loc=wind_origin+wind_dir*d
	var right=g.camera.global_basis.x
	var up=right.cross(wind_dir).normalized()
	var r=2.7+d*.18
	if wind_time<.35: r*=smoothstep(0.,.35,wind_time)
	var point=g.trace(loc-wind_dir*minf(3.,d),loc+wind_dir*1.2)
	if point and point.normal.y<.9:
		p.impact(point.position,9.5,38.,1.3)
		fx.surge(point.position,5.)
		wind_time=0.
	fx.ring(loc,r,wind_dir,.046,RUBY,.69)
	fx.ring(loc-wind_dir*1.15,r*.85,wind_dir,.017,PEARL,.62)
	for arm in [2,3,4,5][fx.quality]:
		var pts=PackedVector3Array()
		for j in 9:
			var turn=p.t*11.+arm*TAU/[2,3,4,5][fx.quality]-j*.5
			var tail=r*(1.-.055*j)
			pts.append(loc-wind_dir*minf(d,j*.95)+(right*cos(turn)+up*sin(turn))*tail)
		fx.ribbon(pts,.5,PLUM if arm%2 else RUBY,.9)
	for i in 9:
		var theta=i*2.4+p.t*8.
		var edge=right*cos(theta)+up*sin(theta)
		var pos=loc+edge*r
		fx.mote(pos,wind_dir*26.-edge*3.,.32,.28,PLUM if i%2 else RUBY)
	for a in pop.targets:
		if !_foe(a) or a.position.distance_squared_to(loc)>(r+2.)*(r+2.) or wind.has(a):continue
		wind.append(a)
		p.arts.detach(a)
		pop.impulse(a,wind_dir*58.+Vector3.UP*18.)

func prime(a):
	if watch.size()>=8:watch.pop_front()
	watch.append([a,a.item,p.mid(a),0.])

func _charges(dt):
	if p.armed and p.grab:
		var obj=p.mid(p.grab)
		var size=2.55 if p.grab.kind=="car" else 1.1
		fx.ring(obj,size,Vector3(sin(p.t*3.),.37,cos(p.t*3.)),.045,PEARL,.88,true)
		fx.ring(obj,size*.93,p.aim_dir,.023,RUBY,.83)
		fx.flash(obj,size*4.,RUBY,.8)
	for i in range(watch.size()-1,-1,-1):
		var row=watch[i]
		var a=row[0]
		if !is_instance_valid(a) or a.item!=row[1] or a.world_hold or a==p.grab:
			watch.remove_at(i)
			continue
		var point=p.mid(a)
		row[3]+=dt
		var contact=g.trace(row[2],point+(point-row[2]).normalized()*1.5)
		var low=a.position.y-g.city.street_y(a.position.x,a.position.z)<.26
		if a.broken or contact or row[3]>1.52 or (row[3]>.12 and (low or !a.free_fall or a.vel.length_squared()<460.)):
			watch.remove_at(i)
			var src=contact.position if contact else point
			p.impact(src,12.5,40.,1.55)
			g.sound.cue("blast",src,1.14,.84)
		else:
			fx.line(row[2],point,.069,RUBY)
			fx.mote(point,-a.vel*.32,.8,.4,PEARL)
			fx.flash(point,4.6,RUBY,.95)
			row[2]=point

# The same E action throws a suspended field outwards, or directs a
# storm-charged vortex toward the reticle like a volley of meteors.
func scatter():
	if p.vortex>0. and p.storm>0.:
		salvo.clear()
		for a in p.vortex_units:
			if _ok(a) and a.kind=="car":salvo.append(a)
		for a in p.vortex_units:
			if salvo.size()>=28:break
			if _ok(a) and a.kind!="car":salvo.append(a)
		volley_target=p.aim
		if volley_target.distance_to(p.hole)<7.:volley_target=p.hole+p.aim_dir*75.
		volley_time=0.
		p.vortex=0.
		p.vortex_units.clear()
		fx.wave(p.hole,14.,RUBY,.77)
	if p.field>0.:
		for row in p.field_units:
			var a=row[0]
			if !_ok(a) or salvo.has(a):continue
			var dir=p.mid(a)-p.mana()
			pop.impulse(a,dir.normalized()*32.+Vector3.UP*6.)
		p.field_units.clear()
		p.field=0.

func _salvo(dt):
	volley_time-=dt
	if volley_time<=0. and salvo.size():
		var a=salvo.pop_front()
		volley_time=.09
		if _ok(a):
			var dir=(volley_target-p.mid(a)).normalized()
			pop.impulse(a,dir*74.+Vector3.UP*3.5)
			fx.lightning(p.hole,p.mid(a),.061,PEARL,.34)
			g.sound.cue("throw",a.position,.57,1.21)
	for i in salvo.size():
		var a=salvo[i]
		if !_ok(a):continue
		var angle=i*2.4+p.t*1.76
		pop.suspend(a,p.hole+Vector3(cos(angle)*6.,3.+.48*i,sin(angle)*6.),.13)
		fx.flash(p.mid(a),4.,RUBY,.6)

func constellation(dt):
	if !constellated:
		constellated=true
		g.notice("Scarlet constellation   /   "+(g.pad.binding("push") if g.gamepad else g.label("push"))+" to launch",2.9)
		g.sound.cue("strike",p.hole,.84,.86)
	spark_time-=dt
	var burst=spark_time<=0.
	if burst:spark_time=.117
	var height=20.
	var prev=p.hole
	for i in p.vortex_units.size():
		var a=p.vortex_units[i]
		if !_ok(a):continue
		var angle=p.t*(2.35-i*.014)+i*2.4
		var h=2.+fmod(i*3.9,height)
		var radius=2.9+h*.44
		var target=p.hole+Vector3(cos(angle)*radius,h,sin(angle)*radius)
		pop.suspend(a,target,.18)
		var at=p.mid(a)
		fx.flash(at,3.8,RUBY,.78)
		if burst and i<8+g.quality*3:fx.lightning(prev,at,.044,PEARL if i%3==0 else RUBY,.157)
		prev=at
	for j in 4:
		var z=2.+fposmod(p.t*7.+j*5.,height)
		var a=p.t*5.+j
		fx.ring(p.hole+Vector3.UP*z,2.7+z*.42,Vector3(.18*sin(a),1.,.18*cos(a)),.048,RUBY,.42)
		var pos=p.hole+Vector3(cos(a)*(2.+z*.5),z,sin(a)*(2.+z*.5))
		fx.mote(pos,Vector3(-sin(a)*14.,6.,cos(a)*14.),.75,.65,PLUM)

# Tear actual chunks from a facade. Carry the fragments in their original
# stone/metal colors as one cluster, then sweep the cluster along the throw.
func tear(at:Vector3)->bool:
	if flying_chunk or at.y<.36 or at.distance_to(p.mana())>88.:return false
	var b=g.city.building_at(at.x,at.z,1.3)
	if !b or b.lost:return false
	var city=g.city
	# Reserve a slab before ordinary debris fills the pool. Recycle the
	# oldest small fragments first if the city has reached its preset cap.
	var pool=city._scattered
	var need=25+pool.size()-mini(city.POOL_SIZE,city.chip_limit)
	if need>0:
		var j=0
		while j<pool.size() and need>0:
			var c=pool[j]
			if !c.returning and c.life<7.:
				pool[j]=pool.back()
				pool.pop_back()
				need-=1
			else:j+=1
	# When every slot holds long-lived rubble, reclaim distant debris.
	if need>0:
		var j=pool.size()-1
		while j>=0 and need>0:
			var c=pool[j]
			if !c.returning and c.p.distance_squared_to(at)>400. and !p.arts.lifted_set.has(c):
				pool.remove_at(j)
				need-=1
			j-=1
	if pool.size()>=mini(city.POOL_SIZE,city.chip_limit)-5:return false
	var was=pool.size()
	city._add_chips(at-Vector3.UP,at,b.tint,25,7.,true)
	center=at
	hunk.clear()
	velocity=Vector3.ZERO
	wall_spin=Basis(Vector3.UP,g.yaw)
	slab_age=0.
	for i in range(was,pool.size()):
		var c=pool[i]
		c.life=28.
		# Work outwards from the centre so that even a partial slab has a core.
		var col=(i-was)%5
		var row=floori((i-was)/5.)
		var x=[0.,-1.,1.,-2.,2.][col]
		var y=[0.,-1.,1.,-2.,2.][row]
		var pane=abs(y)<1.1 and x!=0.
		c.s=Vector3(.77,.78,.21 if pane else .54)*randf_range(.9,1.04)
		c.tone=Color(.11,.23,.31) if pane else b.tint.lerp(c.tone,.58)
		c.rot=wall_spin
		c.spin=Basis.IDENTITY
		hunk.append([c,Vector3(x*.83,y*.84,randf_range(-.095,.095))])
	city.damage(at,4.2,26.,true)
	g.sound.cue("masonry",at,1.)
	g.sound.cue("grip",p.mana(),.85,.64)
	return true

func _shape():
	var spin=wall_spin*Basis(Vector3.UP,sin(slab_age*2.)*.45)*Basis(Vector3.FORWARD,sin(slab_age*2.)*.27)
	for row in hunk:
		var c=row[0]
		if c.returning:continue
		c.life=28.
		c.rest=0.
		c.p=center+spin*row[1]*(1.+.07*sin(slab_age*6.+row[1].x))
		c.v=Vector3.ZERO
		c.rot=c.rot.slerp(spin,.11)
	fx.ring(center,2.89,p.aim_dir,.036,RUBY,.72,true)
	fx.flash(center,8.,RUBY,.37)
	for i in [-1.,1.]:
		var side=spin.x*.415*i+spin.z*.34
		fx.line(center+side-spin.y*1.98,center+side+spin.y*1.98,.016,RUBY,.92)
		if randf()<.24:fx.mote(center+side+spin.y*randf_range(-2.,2.),Vector3.UP*1.85,.16,.26,PEARL)

func slab_hold(dt):
	slab_age+=dt
	var dest=g.camera.global_position+p.aim_dir*p.grip_distance
	dest.y=maxf(2.8,dest.y)
	var wall=g.trace(p.mana(),dest)
	if wall:dest=wall.position+wall.normal*2.6
	center=center.lerp(dest,1.-exp(-dt*7.4))
	_shape()
	fx.line(g.hero.hand(true),center,.028,RUBY,.89)

func slab_drop(launch):
	flying_chunk=launch
	if launch:
		velocity=p.aim_dir*69.
		life=1.9
		g.sound.cue("throw",center,1.,.66)
	else:
		for row in hunk:
			row[0].life=2.7
			row[0].v=velocity*.27+row[1]*6.
		hunk.clear()

func _fly_chunk(dt):
	slab_age+=dt
	life-=dt
	var end=center+velocity*dt+velocity.normalized()*1.1
	var hit=g.trace(center,end)
	if !hit:
		for side in [wall_spin.x*1.75,-wall_spin.x*1.75,Vector3.UP*1.75,Vector3.DOWN*1.75]:
			hit=g.trace(center+side,end+side)
			if hit:break
	center+=velocity*dt
	var impact=life<=0. or center.y<1.75 or !hit.is_empty()
	if !impact:
		for a in pop.targets:
			if _foe(a) and p.mid(a).distance_squared_to(center)<(9. if a.kind=="boss" else 6.):
				impact=true
				break
	if impact:
		slab_drop(false)
		p.impact(hit.position if hit else center,13.,43.,1.49)
		g.sound.cue("blast",center,.99,.79)
	else:_shape()

func _occupied(a):
	if p.arts.claimed(a) or a in p.vortex_units or a in salvo:return true
	if g.doom_selected and g.wanted.boss and a==g.wanted.boss.attacks.car:return true # Doom has it
	if p.field>0.:
		for row in p.field_units:
			if row[0]==a:return true
	return false

func _awaken(dt):
	var src=p.mana()
	vacuum-=dt
	if vacuum<=0.:
		vacuum=.17
		halo.clear()
		for a in pop.targets:
			if a.kind=="person" or !_ok(a) or a.free_fall and a.buoyancy<=0.:continue
			if a.position.distance_squared_to(src)>121. or _occupied(a):continue
			halo.append(a)
			if halo.size()>=12:break
	for a in halo:
		if !_ok(a) or _occupied(a):continue
		var dest=a.position
		dest.y=src.y+.8+sin(p.t*2.+a.get_index())*1.02
		pop.suspend(a,dest,.105)
		if randf()<dt*4.:fx.mote(p.mid(a),Vector3.UP*1.95,.29,.51,RUBY)
	crackle-=dt
	if crackle<0.:
		crackle=1.52
		g.sound.cue("rumble",src,.38,.65)
		var angle=p.t*2.4
		var at=src+Vector3(33.*sin(angle),13.,33.*cos(angle))
		fx.lightning(at+Vector3.UP*66.,at,.082,RUBY,.37)
	if p.world:p.world.tremble(0. if p.doom_awake else intensity)

func step(dt):
	if p.awake>0. or intensity>0.:
		intensity=move_toward(intensity,1. if p.awake>0. else 0.,dt*2.6)
		if p.awake>0.:_awaken(dt)
		elif p.world:p.world.tremble(0. if p.doom_awake else intensity)
	if wind_time>0.:_gust(dt)
	if watch.size() or p.armed:_charges(dt)
	if salvo.size():_salvo(dt)
	if flying_chunk:_fly_chunk(dt)
	if p.vortex<=0. or p.storm<=0.:constellated=false

