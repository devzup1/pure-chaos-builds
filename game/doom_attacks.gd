extends RefCounted
const GREEN:=Color("32ff63")
const LIME:=Color("bcff52")
const MINT:=Color("c7ffd6")
const ATTACK_RATE:=.85
var attack_started:=0.
var move:=""
var turns:=0
var fired:=0
var target:=Vector3.ZERO
var origin:=Vector3.ZERO
var shots:=[]
var thrown_cars:=[]
var building
var car
var launch:=Vector3.ZERO
var previous:=Vector3.ZERO
var turn_time:=0.
var building_due:=0.
var grab=preload("res://doom_grab.gd").new()
var grab_due:=0.
var barrage_due:=0.
const BARRAGE:=8. # seconds of it, after WINDUP
const WINDUP:=.6
const SEEK:=3.    # each of its missiles follows her this long, then flies straight on

func clear(b):
	grab.clear(b)
	grab_due=b.age+9.
	if building:
		b.g.city.level_structure(building)
		building=null
	if car:
		b.g.pop.impulse(car,Vector3.DOWN*4.)
		car=null
	shots.clear()
	thrown_cars.clear()
	ruins.clear()
	move=""
	turns=0
	building_due=b.age+14.
	barrage_due=b.age+11.
	b.rig.reset_props()

# The clip plays on into its own recovery, and the next attack may break into it at any moment.
func finish(b,cut:=false):
	move=""
	rest(b,.55 if b.locked else .34)
	if cut:b.rig.play("hover",.11)

## Stretch the whole attack cycle by adding recovery only. Grabs reset the
## animation clock on contact, so measure the full move using the fight clock.
func rest(b,pause:float):
	var recovery:float=pause if b.locked else maxf(.04,(b.clock+pause)/1.1-b.clock)
	var duration:float=b.age-attack_started
	b.cooldown=(duration+recovery)/ATTACK_RATE-duration

func choose(b):
	turns+=1
	var skill:="beam" if turns%2 else "missiles"
	if b.age>building_due and turns%3==0:
		skill="building"
		building_due=b.age+b.rng.randf_range(29.,43.)/ATTACK_RATE
	elif b.locked:
		if turns%5==3:skill="charge"
		elif turns%5==0:skill="storm"
	elif turns%3==0:skill="car"
	if b.age>grab_due and skill!="building" and grab.can(b):
		skill="grab"
		grab_due=b.age+b.rng.randf_range(17.,25.)/ATTACK_RATE
	if !b.locked and b.age>barrage_due and skill not in ["building","grab"]:
		skill="barrage"
		barrage_due=b.age+b.rng.randf_range(30.,40.)/ATTACK_RATE
	start(b,skill)

func start(b,skill:String):
	attack_started=b.age
	b.clock=0.
	turn_time=0.
	fired=0
	move=skill
	var hero:Vector3=b.g.magic.mana()
	target=hero
	origin=b.rig.palm()
	if move=="building":
		var best:=225. # none further than 330 m
		for item in b.g.city.buildings:
			if item.lost or item.shells.is_empty() or item.damaged:continue
			var distance:float=item.bounds.get_center().distance_to(hero)
			if distance<=18.:continue
			distance=absf(distance-105.) # from a few streets off, so that it has something to fly through
			if distance<best:
				best=distance
				building=item
		if building:
			b.g.city.uproot(building)
			origin=building.bounds.get_center()
			launch=origin+Vector3.UP*(building.bounds.size.y*.62+22.)
			previous=origin
		else:move="missiles"
	if move=="car":
		var best:=300.
		for item in b.g.pop.cars:
			if !item.visible or item.war or item.broken or item.sinking or item.world_hold or item.buoyancy>0. or item==b.g.magic.grab:continue
			var distance:float=item.position.distance_to(hero)
			if distance<best:
				best=distance
				car=item
		if car:
			origin=car.position
			previous=origin
		else:move="beam"
	if move=="beam":
		turn_time=.5 if b.locked else .3
		target+=b.g.body.velocity.limit_length(55.)*turn_time
		b.rig.play("beam" if b.locked else "dual")
	elif move=="grab":grab.begin(b)
	elif move=="barrage":
		b.rig.play("power")
		b.sound.foe("surge",b.core(),1.,1.1)
	elif move=="missiles":b.rig.play("volley" if b.locked else "volley_fast")
	else:b.rig.play("pull" if move=="car" else move)
	b.sound.foe("pulse",b.core(),.72,.76)

func step(b,dt:float):
	b.cooldown-=dt
	if move=="" and b.cooldown<=0.:choose(b)
	var t:float=b.clock
	if move!="":
		var strike:=move in ["beam","missiles","barrage"] or (move=="charge" and t>1.5) or (move=="car" and (t<.4 or turn_time>0.))
		b.rig.point(target if move=="beam" else b.g.magic.mana(),1. if strike else .3)
	match move:
		"beam":beam(b,t)
		"missiles":
			var gap:=.19 if b.locked else .115
			if fired<6 and t>=.23+gap*fired:
				shoot(b,false)
				fired+=1
			if t>.53+gap*6.:finish(b)
		"barrage":barrage(b,t)
		"charge":
			var at:Vector3=b.rig.palm()
			var r:=.4+2.8*smoothstep(0.,1.7,t)
			b.fx.orb("doom charge",at,r,7,GREEN,1.1)
			b.rig.crackle(at,at,r*1.15,b.age,70)
			b.fx.light(at,3.+r*2.,12.,GREEN)
			swirl(b,at,r*1.5,b.age,3,.05+r*.014)
			for i in 2: # the air itself is drawn into it
				var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
				b.fx.mote(at+way*r*3.4,-way*r*5.6,.07+r*.03,.5,LIME if i else GREEN)
			if t>=1.7:
				shoot(b,true)
				b.rig.gust=15.
				finish(b)
		"storm":
			if t>=fired*.82:
				target=b.g.magic.mana()
				fired+=1
			var above:=target+Vector3.UP*88.
			var due:=clampf((t-(fired-1)*.82)/.57,0.,1.)
			b.fx.ring(target,5.,Vector3.UP,.09,GREEN,.92,true)
			b.fx.ring(target,lerpf(9.,5.,due),Vector3.UP,.05,LIME,due)
			b.fx.line(above,target,.03+.05*due,LIME,.3+.5*due)
			b.fx.orb("doom cloud",above,3.+7.*due,7,GREEN,.9)
			if t>=(fired-1)*.82+.57 and turn_time!=fired:
				turn_time=fired
				# A roof or the bridge deck overhead takes the bolt.
				var roof:Dictionary=b.g.trace(above,target)
				var struck:Vector3=roof.position if roof else target
				b.fx.lightning(above,struck,.5,GREEN,.34)
				b.fx.lightning(above,struck,.26,LIME,.26)
				b.fx.lightning(above,struck,.16,Color.WHITE,.2)
				b.fx.spire(struck,3.2,15.,GREEN,.7)
				b.fx.surge(struck,8.)
				b.fx.wave(struck,11.,LIME,.4)
				b.fx.blast(struck,6.,GREEN,1.)
				b.sound.foe("strike",struck,1.,.78)
				b.rig.gust=6.
				if struck.distance_to(b.g.magic.mana())<5.:b.g.harm(14.,struck)
				if fired==4:finish(b)
		"building":throw_building(b,t)
		"car":throw_car(b,t)
		"grab":grab.step(b,dt)
	in_flight(b,dt)

func in_flight(b,dt:float):
	grab.fly(b,dt)
	projectiles(b,dt)
	_smoke(b,dt)

func interrupt(b):
	if move=="building" and fired:return # the projectile continues on its own arc
	if building:
		_landing(b,previous,building.bounds.size)
		b.g.city.level_structure(building)
		building=null
		b.rig.outline.visible=false
	if car and car!=b.g.magic.grab:
		b.g.pop.impulse(car,Vector3.DOWN*4.)
		car.flung=-9.
	car=null
	if move=="grab":
		if grab.held:b.g.hero.bind(false)
		grab.clear(b)
	finish(b)

## Thin arcs that circle a point on tilted orbits.
func swirl(b,at:Vector3,r:float,t:float,n:int,w:float,color:=LIME,alpha:=.85):
	for k in n:
		var tip:=Basis.from_euler(Vector3(k*1.05+.4,k*2.1+t*.7,k*.8))
		var points:=PackedVector3Array()
		for j in 18:
			var a:=t*(7.+k)+j*.17+k*2.1
			points.append(at+tip*Vector3(cos(a),0.,sin(a))*r)
		b.fx.ribbon(points,w,color if k%2 or color!=LIME else GREEN,alpha)

func beam(b,t:float):
	var palm:Vector3=b.rig.palm()
	var other:Vector3=b.rig.other()
	var start_point:=palm if b.locked else palm.lerp(other,.5)
	if t<turn_time:
		var u:=t/turn_time
		b.fx.ring(target,lerpf(4.6,2.6,u),Vector3.UP,.05,GREEN,.9)
		b.fx.ring(target,2.6,Vector3.UP,.05,LIME,u)
		b.fx.line(start_point,target,.03+.05*u,LIME,.35+.5*u)
		b.fx.orb("doom muzzle",start_point,.14+.5*u,7,GREEN,1.2)
		b.rig.crackle(start_point,start_point,.8,b.age,30)
		swirl(b,start_point,.5+.9*(1.-u),b.age*2.,3,.035)
		return
	if fired==0:
		fired=1
		origin=start_point
		target=origin+heading(b,origin,target)*210.
		b.rig.gust=12.
		var ray:Dictionary=b.g.trace(origin,target)
		if ray:target=ray.position
		b.sound.foe("lance",b.core(),1.,1.13 if !b.locked else .9)
		b.fx.kick=.16
	var radius:=3.3*(1.-smoothstep(turn_time+.49,turn_time+.78,t))
	if radius<=.01:
		finish(b)
		return
	var tip:=origin.lerp(target,smoothstep(turn_time,turn_time+.09,t))
	var way:=(target-origin).normalized()
	var strong:=clampf(radius/1.2,0.,1.)
	var hero:Vector3=b.g.magic.mana()
	var ball:=radius*.4
	var point:=Geometry3D.get_closest_point_to_segment(hero,origin,tip)
	if point.distance_to(hero)<radius+.52: # it breaks on her, and does not run on through her
		tip=point-way*.3
		ball=.24 # the lens is just behind her
		if fired==1 and b.g.harm(25.,point,way*19.):fired=2
	b.fx.beam("doom beam",origin-way*radius*.3,tip,radius*1.15,GREEN,1.15*strong,1.)
	b.fx.orb("doom muzzle",start_point,.3+radius*.17,7,GREEN,1.2*strong)
	if !b.locked:b.fx.line(palm,other,.12,GREEN,.8*strong)
	b.fx.strike("doom splash",tip,-way,ball,GREEN,1.2*strong)
	b.fx.light(tip,9.*strong,24.,GREEN)
	b.fx.ring(origin+way*radius,radius*1.5,way,.07,LIME,.8*strong)
	b.rig.crackle(origin,tip,radius*1.15,b.age,240)
	# threads wind round the whole length of it
	var side:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
	var up:=way.cross(side)
	var length:=minf(origin.distance_to(tip),46.)
	for k in 2:
		var points:=PackedVector3Array()
		for j in 56:
			var along:=length*j/55.
			var turn:float=along*.24-b.age*24.+k*PI
			points.append(origin+way*along+(side*cos(turn)+up*sin(turn))*radius*(1.18+.16*sin(along*.7+b.age*9.)))
		b.fx.ribbon(points,.1+radius*.03,LIME if k else GREEN,.85*strong)
	for i in 3:
		var out:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
		b.fx.mote(tip,(out-way*.6)*b.rng.randf_range(9.,26.),.16,.5,LIME if i else MINT,9.)

# From a hand to its mark. With the hero in arm's reach the hand can be past her, so the chest decides.
func heading(b,from:Vector3,to:Vector3)->Vector3:
	if to.distance_to(b.core())<2.2:from=b.core()
	var way:=to-from
	return way.normalized() if way.length()>.05 else -b.unit.global_basis.z

func shoot(b,heavy:bool,index:=-1):
	var at:Vector3=b.rig.palm() if heavy or (fired if index<0 else index)%2==0 else b.rig.other()
	var dir:=heading(b,at,b.g.magic.mana())
	if !heavy:b.rig.gust=4.
	var speed:=57. if heavy else (45. if b.locked else 66.)
	shots.append({at=at,velocity=dir*speed,heavy=heavy,ttl=4.,age=0.})
	b.fx.wave(at,3.4 if heavy else 1.5,LIME,.3)
	b.fx.flash(at,4. if heavy else 1.8,GREEN,1.)
	b.sound.foe("charged" if heavy else "bolt",at,.79,.76 if heavy else 1.14)

## Eight seconds of missiles from both hands. They fan out and then bend in on her.
func barrage(b,t:float):
	var u:=smoothstep(0.,WINDUP,t)
	for hand in [b.rig.palm(),b.rig.other()]:
		b.fx.orb("doom hand"+("a" if hand==b.rig.palm() else "b"),hand,.15+.4*u,7,GREEN,1.3)
		b.rig.crackle(hand,hand,.8*u,b.age,24)
	swirl(b,b.core(),1.7,b.age*.8,4,.05)
	b.fury=maxf(b.fury,.6*u)
	if t<WINDUP:return
	var due:=floori((minf(t,WINDUP+BARRAGE)-WINDUP)*20.)
	if fired<=due and fired%15==0:b.rig.play("volley_fast",.05)
	while fired<=due:
		var at:Vector3=b.rig.palm() if fired%2==0 else b.rig.other()
		var way:=heading(b,at,b.g.magic.mana())
		var side:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
		var a:=fired*2.4
		var out:Vector3=(way+(side*cos(a)+side.cross(way)*sin(a))*b.rng.randf_range(.25,.8)).normalized()
		shots.append({at=at,velocity=out*(b.g.FAST_FLIGHT*.7),heavy=false,seek=SEEK,ttl=SEEK+1.6,age=0.})
		b.fx.flash(at,1.5,GREEN,.9)
		if fired%3==0:b.sound.foe("bolt",at,.62,b.rng.randf_range(1.05,1.3))
		fired+=1
	if t>=WINDUP+BARRAGE:finish(b)

func projectiles(b,dt:float):
	for i in range(thrown_cars.size()-1,-1,-1):
		var flight=thrown_cars[i]
		var vehicle=flight.vehicle
		flight.ttl-=dt
		if flight.ttl<=0. or vehicle.sinking or vehicle.buoyancy>0. or vehicle==b.g.magic.grab:
			thrown_cars.remove_at(i)
			continue
		var center:Vector3=vehicle.position+Vector3.UP*vehicle.height
		var aim:Vector3=b.g.magic.mana()
		var near:=Geometry3D.get_closest_point_to_segment(aim,flight.at,center)
		if near.distance_to(aim)<2.5:
			b.g.harm(21.,near,flight.direction*23.)
			b.fx.blast(near,4.,GREEN,.84)
			thrown_cars.remove_at(i)
		elif vehicle.broken or !vehicle.free_fall:thrown_cars.remove_at(i)
		else:flight.at=center
	for i in range(shots.size()-1,-1,-1):
		var shot=shots[i]
		var at:Vector3=shot.at
		var hero:Vector3=b.g.magic.mana()
		var v:Vector3=shot.velocity
		var swarm:bool=shot.has("seek")
		if swarm:
			if shot.age<shot.seek: # straight for her, wherever she goes
				v=v.normalized().slerp((hero-at).normalized(),1.-exp(-dt*minf(9.,2.+shot.age*8.))).normalized()*v.length() if v.normalized().dot((hero-at).normalized())>-.99 else v.rotated(Vector3.UP,dt*4.)
				shot.velocity=v
		elif !shot.heavy:
			var aim:Vector3=(hero-at).normalized()
			if v.normalized().dot(aim)>.1:
				v=v.normalized().lerp(aim,1.-exp(-dt*1.55)).normalized()*v.length()
				shot.velocity=v
		var next:=at+v*dt
		var hit:Dictionary=b.g.trace(at,next)
		if hit:next=hit.position
		shot.ttl-=dt
		var radius:=2.24 if shot.heavy else .48
		var point:=Geometry3D.get_closest_point_to_segment(hero,at,next)
		if hit or point.distance_to(hero)<radius+.6 or shot.ttl<=0.:
			var area:=10. if shot.heavy else 1.7
			b.fx.blast(point,area,GREEN,1.1)
			if shot.heavy:
				b.fx.burst(point,area*1.3,GREEN,9,.9)
				b.fx.wave(point,area*1.8,LIME,.55)
				b.fx.spire(point-Vector3.UP,3.,14.,GREEN,.9)
			if point.distance_to(hero)<area:b.g.harm(24. if shot.heavy else 5. if swarm else 7.,point,v.normalized()*(24. if shot.heavy else 3.))
			if shot.heavy:
				b.g.city.damage(point,area,26.)
				b.sound.foe("blast",point,.94,.82)
			shots.remove_at(i)
			continue
		shot.at=next
		shot.age+=dt
		var way:Vector3=v.normalized()
		var tail:Vector3=next-way*minf(v.length()*.13,shot.age*v.length())
		b.fx.orb("doom shot"+str(i),next,radius*(1.25 if shot.heavy else .7 if swarm else 1.),7,GREEN,1.2)
		b.fx.beam("doom tail"+str(i),tail,next,radius*.62,GREEN,.8)
		if swarm and i%6: # dozens fly at once: the plain ones have no threads and light
			continue
		# two threads corkscrew behind it
		var side:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
		var up:=way.cross(side)
		for k in 2:
			var points:=PackedVector3Array()
			for j in 14:
				var u:=j/13.
				var turn:float=u*7.+k*PI-shot.age*19.
				points.append(next.lerp(tail,u*1.25)+(side*cos(turn)+up*sin(turn))*radius*(.95-.5*u))
			b.fx.ribbon(points,.045+radius*.05,LIME if k else GREEN,.8)
		b.fx.mote(next+side*b.rng.randf_range(-radius,radius)+up*b.rng.randf_range(-radius,radius),-way*4.,.05+radius*.05,.35,MINT)
		b.fx.light(next,3.+radius*2.,7.+radius*4.,GREEN)
		b.rig.crackle(next,next-v*.06,radius*1.1,b.age,46 if shot.heavy else 10)

func throw_car(b,t:float):
	if !is_instance_valid(car) or car.broken or car.sinking or car==b.g.magic.grab or (t>.05 and !car.point.is_equal_approx(previous)): # one of her spells took it
		car=null
		finish(b,true)
		return
	var duration:=clampf(origin.distance_to(b.core())/62.,1.,2.4)
	if t>=duration and turn_time==0.:
		turn_time=t
		b.rig.play("hurl")
	var point:Vector3=origin.lerp(b.core()+Vector3.UP*5.,smoothstep(0.,duration,t))
	b.g.pop.suspend(car,point,.12)
	previous=point
	b.fx.line(b.rig.palm(),car.position,.1,GREEN,.87)
	b.rig.crackle(car.position,car.position,2.4,b.age,50)
	swirl(b,car.position+Vector3.UP*car.height,3.1,b.age*.6,3,.07)
	if t>=duration+.32:
		var center:Vector3=car.position+Vector3.UP*car.height
		var delta:Vector3=b.g.magic.mana()-center
		var travel:=clampf(delta.length()/65.,.12,1.5)
		var v:=delta/travel
		v.y+=12.*travel
		b.g.pop.impulse(car,v)
		car.flung=-9. # only player launches can hit Doom
		thrown_cars.append({vehicle=car,at=center,direction=v.normalized(),ttl=2.6})
		b.sound.foe("throw",car.position,1.,.74)
		car=null
		finish(b)

var ruins:=[] # clouds of thrown buildings: [place, age, size]
## What it flies through comes down, and it flies on.
func _smash(b,at:Vector3,tilt:Basis,size:Vector3):
	var box:=(Transform3D(tilt,at)*AABB(-size*.5,size)).grow(-2.5)
	for house in b.g.city.buildings:
		if house==building or house.lost or house.shells.is_empty() or !house.bounds.intersects(box):continue
		var both:AABB=house.bounds.intersection(box)
		var p:=both.get_center()
		var c:Vector2=house.rect.get_center()
		var way:Vector3=(at-previous)*Vector3(1.,0.,1.)
		b.g.city.damage(p,clampf(both.size.length()*.4,6.,15.),40.)
		b.g.city._collapse(house,Vector3(c.x,p.y,c.y)+way.normalized()*30.,34.) # it goes over the way it was hit
		b.fx.wave(p,34.,LIME,.6)
		b.fx.burst(p,26.,GREEN,7,.8)
		for i in 14:
			var out:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-.2,.8),b.rng.randf_range(-1.,1.)).normalized()
			b.fx.puff(p+out*7.,out*13.+way.normalized()*16.,7.,2.6,Color(.6,.57,.52),.7)
			b.fx.mote(p,out*30.+way.normalized()*24.,.7,1.4,MINT if i%3 else Color(1.,.6,.3),24.)
		b.sound.foe("ruin",p,1.,1.15)

func _landing(b,at:Vector3,size:Vector3):
	var fx=b.fx
	fx.blast(at,46.,GREEN,2.4)
	fx.burst(at+Vector3.UP*8.,72.,GREEN,16,1.5)
	fx.wave(at,95.,LIME,1.5)
	fx.wave(at+Vector3.UP*6.,60.,MINT,.9)
	fx.spire(at,14.,70.,GREEN,1.6)
	fx.dust(at,34.,45)
	for i in 40:
		var out:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(.05,.5),b.rng.randf_range(-1.,1.)).normalized()
		fx.puff(at+out*8.,out*b.rng.randf_range(20.,46.),11.,b.rng.randf_range(2.6,4.4),Color(.58,.56,.5),.75)
	for i in 110:
		var out:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(.2,1.3),b.rng.randf_range(-1.,1.)).normalized()
		fx.mote(at+Vector3.UP*3.,out*b.rng.randf_range(24.,85.),b.rng.randf_range(.4,1.5),b.rng.randf_range(1.2,2.8),MINT if i%3 else Color(1.,.6,.28),30.)
	for i in 9:
		var a:=i*TAU/9.
		fx.lightning(at+Vector3.UP*4.,at+Vector3(cos(a)*b.rng.randf_range(22.,44.),b.rng.randf_range(4.,34.),sin(a)*b.rng.randf_range(22.,44.)),.5,GREEN if i%2 else MINT,.5)
	fx.kick=maxf(fx.kick,.5)
	fx.shake(clampf(1.4-at.distance_to(b.g.body.position)/160.,.35,1.1))
	ruins.append([at,0.,clampf(maxf(size.x,size.z)*.0035,.07,.12)])
	if ruins.size()>3:ruins.pop_front()
	b.sound.foe("ruin",at,1.)
	b.sound.foe("blast",at,1.,.55)
	b.sound.foe("thunder",at,1.,.7)

func _smoke(b,dt:float):
	for i in range(ruins.size()-1,-1,-1):
		var r:Array=ruins[i]
		r[1]+=dt
		if r[1]>6.5:ruins.remove_at(i)
		else:b.fx.cataclysm("ruin cloud%d"%i,r[0],.15+r[1]*1.7,r[2],GREEN,1.-smoothstep(3.,6.5,r[1]))

const RELEASE_AT:=2.38
const AIR_LIMIT:=6.
func throw_building(b,t:float,player_cast:=false):
	var size:Vector3=building.bounds.size
	var lift:=smoothstep(.55,2.33,t)
	var at:=origin.lerp(launch,lift)
	if t<RELEASE_AT:
		if player_cast:
			# Clear the neighbouring roofs before carrying the building over Sue.
			var above:=Vector3(origin.x,launch.y,origin.z)
			at=origin.lerp(above,smoothstep(.42,1.64,t)).lerp(launch,smoothstep(1.53,2.33,t))
		else:target=b.g.magic.mana()
		target.y=maxf(target.y,size.y*.28)
	else:
		# Continue along the arc after a dodge, until a corner hits the ground.
		var u:=(t-RELEASE_AT)/1.85
		at=launch.lerp(target,u)+Vector3.UP*30.*u*(1.-u) # low enough to go through what stands in the way
		if fired==0:
			fired=1
			b.sound.foe("throw",b.core(),1.,.56)
	var tilt:=Basis(Vector3.FORWARD,.11*lift+.83*smoothstep(2.38,4.23,t))
	b.g.city.carry_structure(building,Transform3D(tilt,at-tilt*origin))
	var shell:MeshInstance3D=b.rig.outline
	shell.visible=true
	shell.transform=Transform3D(tilt.scaled_local(size+Vector3.ONE*.55),at)
	for i in 8:
		var corner:=Vector3(1. if i&1 else -1.,1. if i&2 else -1.,1. if i&4 else -1.)
		var a:=at+tilt*(corner*size*.5)
		for axis in 3:
			if corner[axis]<0.:continue
			var end:=a-tilt[axis]*size[axis]
			b.fx.line(a,end,.2,b.BLUE if player_cast else GREEN,.9)
			if !player_cast:b.rig.crackle(a,end,1.18,b.age,18)
	b.fx.ring(target,14.,Vector3.UP,.28,b.BLUE if player_cast else GREEN,.86,!player_cast)
	var hero:Vector3=b.g.magic.mana()
	var near:=Geometry3D.get_closest_point_to_segment(hero,previous,at)
	var local:=tilt.transposed()*(hero-near)
	var close:=local.clamp(-size*.5,size*.5).distance_to(local)<.75
	var ground:=at.y<=(absf(tilt.x.y)*size.x+absf(tilt.y.y)*size.y)*.5
	if fired:_smash(b,at,tilt,size)
	previous=at
	if fired and (ground or (close and !player_cast) or t>=RELEASE_AT+AIR_LIMIT):
		shell.visible=false
		b.g.city.level_structure(building)
		if ground:
			at.y=1.
			if !b.g.city.open_water(at):b.rig.pile(building,at,Vector2(size.x,size.z))
		_landing(b,at,size)
		b.g.city.damage(at,18.,42.)
		if player_cast:b.g.magic.impact(at,25.,62.,2.)
		elif close or hero.distance_to(at)<24.:b.g.harm(38.,at,Vector3.UP*27.)
		building=null
		if !player_cast:finish(b)
