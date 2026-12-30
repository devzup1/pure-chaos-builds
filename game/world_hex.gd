extends Node3D
## Matter and Reality share the same world-space edge, stasis rules and pools.
## Casting does not allocate lights, viewports or copies of city geometry.
var g
var fx
var chronicle=preload("res://world_chronicle.gd").new()
var garden=preload("res://world_garden.gd").new()
var rng:=RandomNumberGenerator.new()
var lacquer:=[]
var rewrite_time:=0.
var rewrite_origin:=Vector3.ZERO
var radius:=0.
var shake_set:=false
var trail:Array[Vector4]=[]
var trail_age:=0.
var trail_wait:=0.
var eclipse=preload("res://world_eclipse.gd").new()
var statues:={}
var coils:=[]
var frame:=0
const GROVE:=Color(1.,.196,.112)
const PEARL:=Color(1.,.52,.28)

func setup(main):
	g=main
	fx=g.fx
	rng.seed=785187
	chronicle.g=g
	add_child(garden)
	add_child(eclipse)
	lacquer.append_array(g.city._materials)
	lacquer.append_array(g.pop._car_looks)
	lacquer.append(g.city.kit._solid)

func _front(r:float):
	radius=r
	var field=Vector4(rewrite_origin.x,rewrite_origin.y,rewrite_origin.z,r)
	for mat in lacquer:mat.set_shader_parameter("rewritten",field)

func tremble(strength:float):
	if strength<=0. and !shake_set:return
	var p=g.body.position
	shake_set=strength>0.
	var val=Vector4(p.x,p.y,p.z,strength)
	for mat in g.city._materials:mat.set_shader_parameter("quiver",val)

func _free_actor(a):
	if a.world_hold==1:
		a.world_hold=0
		a.cooldown=.52
		fx.wave(a.position+Vector3.UP*.8,1.4,PEARL,.32)
	statues.erase(a)

func cleanse(p:Vector3,r:float):
	for a in statues.keys():
		if a.position.distance_to(p)<r:_free_actor(a)
	# Condense the animated petals inside the repair boundary.
	for n in 2:
		var mm=garden.flocks if n==0 else garden.field
		for i in mm.visible_instance_count:
			if mm.get_instance_transform(i).origin.distance_to(p)<r:
				mm.set_instance_custom_data(i,Color(-100.,0.,0.,0.))

func reset():
	_front(0.)
	tremble(0.)
	rewrite_time=0.
	trail.clear()
	trail_wait=0.
	eclipse.reset()
	coils.clear()
	for a in statues.keys():_free_actor(a)
	chronicle.reset()
	garden.reset()

func _lose_focus(a):
	for i in range(g.magic.field_units.size()-1,-1,-1):
		if g.magic.field_units[i][0]==a:g.magic.field_units.remove_at(i)
	g.magic.vortex_units.erase(a)

func invoke(id:String)->bool:
	var src=g.magic.mana()
	match id:
		"rewrite":
			rewrite_time=14.
			rewrite_origin=src
			_front(.02)
			fx.wave(src,9.,fx.CRIMSON,.66)
			fx.spire(src-Vector3.UP,3.6,26.,fx.CRIMSON,1.8)
			fx.light(src,7.,14.,fx.CRIMSON)
			g.sound.cue("warp",src,.87,.81)
		"reverse":
			if chronicle.returning:
				g.notice("Time is already reversing")
				return false
			cleanse(src,chronicle.REACH)
			chronicle.start(src)
			g.sound.cue("restore",src,.88,.73)
		"fracture":
			eclipse.cast(g)
			g.sound.cue("warp",src,.79,.78)
		"transmute":
			_blossom()
			g.sound.cue("shift",src,.82,1.23)
		"unravel":
			if !_unravel():return false
			g.sound.cue("shift",src,.82,.77)
		_:return false
	return true

func _blossom():
	var origin=g.magic.mana()
	var focus=g.magic.target(2,g.magic.sight_reach)
	var at=g.magic.mid(focus) if focus else g.magic.aim
	if at.distance_to(origin)>48.:at=origin+g.magic.aim_dir*6.
	var r=24. if g.magic.awake<=0. else 32.
	var count=0
	var units=0
	var cars=0
	var people=0
	for a in g.pop.targets:
		if a.broken or a.sinking or !a.visible or a.world_hold or a.kind=="boss" or a==g.magic.grab or a==g.magic.host or a.grappled:continue
		var p=g.magic.mid(a)
		if p.distance_squared_to(at)>r*r:continue
		if a.kind=="person":
			if a.free_fall or !a.post.is_empty() or people>=26:continue
			people+=1
			_lose_focus(a)
			a.world_hold=1
			a.rig=null
			statues[a]=10.
			fx.mote(a.position,Vector3.UP*2.7,.46,1.,PEARL)
		elif a.kind=="car":
			if cars>=12:continue
			cars+=1
			_lose_focus(a)
			garden.bloom(p,true,[12,17,22,24][g.quality])
			g.pop.shatter(a,false)
		else:
			if units>=15 or !a.item:continue
			units+=1
			_lose_focus(a)
			var q=a.position
			g.pop.shatter(a,false)
			q.y=g.city.floor_at(q+Vector3.UP*.38)
			garden.bloom(q,false,[8,11,16,19][g.quality])
		count+=1
		if count%2==0:fx.wave(p,1.8,GROVE,.52)
		fx.mote(p,Vector3.UP*1.97,.42,.83,GROVE)
	var foot=Vector3(at.x,g.city.floor_at(at+Vector3.UP*.61)+.02,at.z)
	# Street flowers grow in a double spiral between each transformed prop.
	for i in 11:
		var seedpos=foot+Vector3(cos(i*2.4),0.,sin(i*2.4))*(.4+i*.37)
		seedpos.y=g.city.floor_at(seedpos+Vector3.UP*.53)+.014
		garden.bloom(seedpos,false,5 if g.quality>0 else 2)
	fx.wave(at,r,GROVE,.86)
	fx.light(at,4.,12.,GROVE)
	fx.lightning(origin,at,.063,PEARL,.37)
	if people>0:g.notice("Stone spell   /   10 s",1.4)

func _unravel()->bool:
	var a=g.magic.target(2,g.magic.sight_reach)
	if !a or a.world_hold!=0 or a==g.magic.grab:
		g.notice("Aim at a person, vehicle or object")
		g.sound.cue("fizzle",g.magic.mana(),.39)
		return false
	var p=g.magic.mid(a)
	var size=clampf(a.radius,.51,2.1)
	if a.kind=="car":size=a.width
	_lose_focus(a)
	g.pop.shatter(a,false)
	coils.append({p=p,r=size,t=0.,seedval=rng.randf_range(0.,TAU)})
	if coils.size()>4:coils.pop_front()
	fx.light(p,5.,size*4.+3.,fx.CRIMSON)
	fx.wave(p,size*1.28,fx.CRIMSON,.47)
	for i in 24:
		var dir=Vector3(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))
		fx.mote(p+dir*size,-dir*2.+Vector3.UP*.71,.3,.66,PEARL if i%4==0 else fx.CRIMSON)
	return true

func _strands(dt:float):
	var budget=[6,9,13,16][g.quality]
	var strands=maxi(4,int(float(budget)/coils.size()))
	for index in range(coils.size()-1,-1,-1):
		var c=coils[index]
		c.t+=dt
		var start=c.p
		if c.t>=1.47:
			fx.light(g.magic.mana(),2.,3.2,fx.CRIMSON)
			coils.remove_at(index)
			continue
		var count=[9,13,21,24][g.quality]
		for i in strands:
			var dest=g.hero.hand(i%2==0)
			var line=dest-start
			var u=line.cross(Vector3.UP if absf(line.normalized().y)<.95 else Vector3.FORWARD).normalized()
			var v=line.cross(u).normalized()
			var progress=(c.t-.42*i/strands)*1.15
			var head=clampf(progress*1.52,0.,1.)
			var tail=clampf((progress-.38)*1.6,0.,1.)
			if head<=tail:continue
			var last
			var tint=PEARL if i%4==0 else fx.CRIMSON
			var p
			for j in range(count+1):
				var x=lerpf(tail,head,float(j)/count)
				var a=c.seedval+i*2.39996+c.t*6.7-x*8.2
				var r=c.r*(1.-x)*(.44+.29*sin(float(i)))+sin(x*PI)*minf(1.6,line.length()*.094)
				p=start+line*x+(u*cos(a)+v*sin(a))*r+Vector3.UP*sin(PI*x)*1.7
				if j>0:
					var w=(.004+.022*sin(PI*j/(count+1.)))*minf(1.,(head-tail)*6.)
					fx.line(last,p,w,tint,.89)
					if i%2==0:fx.line(last,p,w*3.5,fx.CRIMSON,.21)
					if j==count/2 and i%2==0 and frame%3==0:
						fx.mote(p,(p-last).normalized()*1.45,.14,.32,GROVE)
				last=p
			fx.flash(p,.46,tint,.66)

func _rewrite(dt:float):
	rewrite_time=maxf(0.,rewrite_time-dt)
	var progress=smoothstep(0.,2.95,14.-rewrite_time)*smoothstep(0.,2.21,rewrite_time)
	_front(98.*progress)
	if radius<.05:return
	var center=rewrite_origin
	for i in 6:
		var t=i*TAU/6.
		var next=t+TAU/6.
		var p=center+Vector3(cos(t),0.,sin(t))*radius*1.1547
		var q=center+Vector3(cos(next),0.,sin(next))*radius*1.1547
		fx.line(p,q,.114,fx.CRIMSON,.66)
		fx.line(p,p+Vector3.UP*43.,.081,PEARL,.8)
		fx.flash(p,5.,PEARL,.77)
		if frame%3==0:
			var point=p.lerp(q,rng.randf())
			fx.mote(point,Vector3.UP*6.,.84,2.,GROVE)
	if rewrite_time>11.:
		fx.ring(center,radius*.87,Vector3.UP,.093,PEARL,.8,true)

# A short braided wake follows the actual flight path. A blink or camera
# cut cannot connect two distant points with a screen-spanning beam.
func _trail(dt:float):
	trail_age+=dt
	trail_wait-=dt
	while !trail.is_empty() and trail_age-trail[0].w>.57:trail.pop_front()
	if g.flying and (rewrite_time>0. or g.magic.warp>0.) and trail_wait<=0.:
		var pos:Vector3=g.magic.mana()
		var a=Vector3(trail.back().x,trail.back().y,trail.back().z) if !trail.is_empty() else pos
		if a.distance_squared_to(pos)>36.:trail.clear()
		if trail.is_empty() or a.distance_squared_to(pos)>.08:
			trail.append(Vector4(pos.x,pos.y,pos.z,trail_age))
			trail_wait=.05 if g.quality==0 else .027
			if trail.size()>19:trail.pop_front()
	if trail.size()<2:return
	var prev_l:Vector3
	var prev_r:Vector3
	for i in trail.size():
		var sample=trail[i]
		var p=Vector3(sample.x,sample.y,sample.z)
		var t=clampf((trail_age-sample.w)/.57,0.,1.)
		var angle=sample.w*11.2+t*2.
		var extent=.21+.48*t
		var span=g.camera.global_basis.x*cos(angle)*extent+g.camera.global_basis.y*sin(angle)*extent
		if i:
			var f=(1.-t)*smoothstep(.025,.21,t)
			fx.line(prev_l,p+span,.036*f,fx.CRIMSON,.8*f)
			fx.line(prev_l,p+span,.011*f,PEARL,.93*f)
			fx.line(prev_r,p-span,.025*f,fx.CRIMSON,.88*f)
		prev_l=p+span
		prev_r=p-span

func step(dt:float):
	frame+=1
	chronicle.step(dt)
	garden.step(dt,fx)
	if shake_set and g.magic.awake<=0.:tremble(0.)
	if rewrite_time>0.:_rewrite(dt)
	if eclipse.remaining>0.:eclipse.advance(g,dt)
	if !coils.is_empty():_strands(dt)
	if !statues.is_empty():
		for a in statues.keys():
			statues[a]-=dt
			if a.world_hold!=1 or !a.visible or a.broken or statues[a]<=0.:_free_actor(a)
			elif frame%13==a.slot%13:fx.mote(a.position+Vector3.UP*.2,Vector3.UP*1.9,.16,.83,PEARL)
	_trail(dt)
