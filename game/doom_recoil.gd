extends RefCounted
## Heavy hits share one recovery window across vehicles and charged shots.
enum {READY, AIR, SUBMERGED, COUNTER}
var state:=READY
var elapsed:=0.
var last_heavy:=-100.
var resistance:=0.
var last_carve:=Vector3.INF
var bounced:=false
var volley:=0

func reset():
	state=READY
	elapsed=0.
	last_heavy=-100.
	resistance=0.

func vehicle_hit(b,a,old:Vector3)->bool:
	if !b.fighting() or b.escaping() or a.broken or a.world_hold or a.sinking or a==b.g.magic.grab:return false
	var to:Vector3=b.g.magic.mid(a)
	var from:Vector3=old+(to-a.position)
	var point:Vector3
	if b.locked:
		var axis:Vector3=b.tower_base+Vector3.UP*b.rig.height
		var near:=Geometry3D.get_closest_points_between_segments(from,to,b.tower_base,axis)
		if near[0].distance_to(near[1])>b.rig.RADIUS+1.5:return false
		point=near[0]
	else:
		if !b.vulnerable():return false
		point=Geometry3D.get_closest_point_to_segment(b.core(),from,to)
		if point.distance_to(b.core())>3.25:return false
	# Consume a primed vehicle here so its delayed fuse cannot damage the boss twice.
	var watch:Array=b.g.magic.weaving.watch
	var primed:=false
	for i in range(watch.size()-1,-1,-1):
		if watch[i][0]==a:
			primed=true
			watch.remove_at(i)
	a.flung=-9.
	if b.locked:
		b.tower_hp=maxf(0.,b.tower_hp-(83. if primed else 61.))
		b.fx.wave(point,13.,b.MINT,.55)
	else:
		b.struck(a.vel.normalized()*(66. if primed else clampf(a.vel.length(),39.,58.)),true)
	b.g.pop.shatter(a)
	b.fx.blast(point,11. if primed else 8.,Color("ff6528"),1.35)
	b.g.sound.cue("blast",point,1.08,.82)
	return true

func current_resistance(age:float)->float:
	return clampf(resistance-maxf(0.,age-last_heavy-3.)*.2,0.,.6)

func hit(b,v:Vector3,direct:bool)->float:
	var gap:float=b.age-last_heavy
	resistance=current_resistance(b.age)
	last_heavy=b.age
	var scale:=1.-resistance
	resistance=minf(.6,resistance+.3)
	if !direct or state!=READY or gap<3.6 or scale<.7:
		b.fx.wave(b.core(),3.6,b.MINT,.28)
		return scale
	b.attacks.interrupt(b)
	state=AIR
	elapsed=0.
	bounced=false
	last_carve=Vector3.INF
	var dir:=v.normalized()
	b.velocity=dir*74.*scale
	b.velocity.y=clampf(b.velocity.y+9.,-38.,29.)
	b.rig.play("stagger",.06)
	b.rig.gust=10.
	return scale

func step(b,dt:float)->bool:
	if state==READY:return false
	elapsed+=dt
	# Throws and missiles that already left his hands remain live during recoil.
	if b.attacks.move=="building":b.attacks.throw_building(b,b.clock)
	b.attacks.in_flight(b,dt)
	match state:
		AIR:_fly(b,dt)
		SUBMERGED:
			if elapsed>=.64:
				b.g.sea.plunge(b.unit.position,2.8)
				b.unit.position.y=b.g.city.SEA+.8
				b.unit.visible=true
				b.unit.world_hold=0
				b.velocity=Vector3.UP*39.
				b.face(b.g.magic.mana())
				b.unit.rotation.y=b.facing
				b.turn_speed=0.
				b.rig.play("volley_fast",.07)
				volley=0
				elapsed=0.
				state=COUNTER
				_counter(b,0.)
		COUNTER:_counter(b,dt)
	return true

func _counter(b,dt:float):
	b.unit.position+=b.velocity*dt
	b.velocity*=exp(-dt*2.1)
	b.rig.point(b.g.magic.mana())
	if volley<6 and elapsed>=volley*.115:
		b.attacks.shoot(b,false,volley)
		volley+=1
	if elapsed>=.84:_recover(b)

func _recover(b):
	state=READY
	b.cooldown=.32
	b.rig.play("hover",.18)
	b.face(b.g.magic.mana())

func _fly(b,dt:float):
	var city=b.g.city
	var vel:Vector3=b.velocity
	vel.y-=42.*dt
	vel*=exp(-dt*.30)
	var next:Vector3=city.fence(b.unit.position+vel*dt)
	var water:bool=city.open_water(next)
	var floor_y:float=city.SEA if water else city.street_y(next.x,next.z)
	var wall:Dictionary=b.g.trace(b.core(),next+b.CORE+vel.normalized()*.8)
	if wall and wall.position.y>floor_y+.65 and last_carve.distance_squared_to(wall.position)>7.:
		last_carve=wall.position
		city.damage(wall.position-wall.normal*.8,4.6,34.,true)
		b.fx.dust(wall.position,3.,8)
		b.g.sound.cue("collapse",wall.position,.95,.85)
		vel*=.95
	b.unit.position=next
	b.velocity=vel
	var local:Vector3=vel.normalized()*b.unit.global_basis
	b.rig.tilt_goal=Vector2(local.z*1.24,-local.x*1.04)
	if next.y<=floor_y and vel.y<0.:
		if water:
			b.g.sea.plunge(next,1.65)
			b.unit.visible=false
			b.unit.world_hold=9
			b.unit.position.y=city.SEA-4.5
			b.velocity=Vector3.ZERO
			state=SUBMERGED
			elapsed=0.
			return
		b.unit.position.y=floor_y+.05
		b.fx.dust(b.unit.position,4.,10)
		if !bounced:
			bounced=true
			b.velocity=vel*.64
			b.velocity.y=clampf(-vel.y*.42,7.,16.)
			b.rig.jolt(vel,1.)
		else:
			b.velocity=Vector3.UP*14.
			_recover(b)
			return
	# Keep travelling until clear of a building or all the way down into the bay.
	if elapsed>1.42 and !water:
		var house=city.building_at(next.x,next.z,1.)
		if !house or house.lost or next.y>house.bounds.end.y or elapsed>2.6:
			b.velocity=vel*.32+Vector3.UP*16.
			_recover(b)
