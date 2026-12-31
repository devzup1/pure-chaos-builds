extends RefCounted
## Vehicle dynamics for impacts, telekinesis and wrecks. Traffic uses the lane
## controller until an impulse takes over. All positions denote the bottom of
## the oriented body, including while the vehicle is on its side or roof.
var _hulls:Dictionary={}
var _points:Dictionary={}
var _bounds:Dictionary={}
var _bodies:Dictionary={}
var _profiles:Dictionary={}
var _probe:=KinematicCollision3D.new()
const QUARTER:=PI*.5

func load_model(id:int,model:String,length:float):
	_hulls[id]=load("res://assets/cars/%s_body.res"%model)
	# Cache the deformation samples during loading. A chain reaction can
	# cross several damage grades for every model in a single tick.
	_points[id]=_hulls[id].points
	for grade in range(1,7):
		_points[id+grade*32]=_crumple(_points[id].duplicate(),length,grade/6.)

func _crumple(points:PackedVector3Array,length:float,hurt:float)->PackedVector3Array:
	var crush:=smoothstep(.14,1.,hurt)
	for i in points.size():
		var p:=points[i]
		var nose:=smoothstep(.35,1.,-p.z*2./length)
		var tail:=smoothstep(.4,1.,p.z*2./length)
		var crease:=sin(9.9*p.x+7.*p.z)*.05+sin(p.y*13.+p.z*8.)*.04
		var lift:=hurt*(nose*(.18+crease*2.)+tail*(crease*1.6+.08))
		lift+=crush*(smoothstep(.8,1.5,p.y)*(-.36+.12*p.x+crease*1.6)-.09)
		p.z+=hurt*(nose*(.62-p.x*.1)-tail*.3)
		p.x+=hurt*(nose*.12+crease*.55)
		p.y=maxf(.01,p.y+lift)
		points[i]=p
	return points

func shape_for(car)->ConvexPolygonShape3D:
	# Full-detail bodywork, baked by tools/vehicle_hulls.gd. Match the
	# vertex deformation of car.gdshader in six cached stages after a hit.
	var grade:=roundi(car.wear*6.)
	var key:int=car.look+grade*32
	if not _hulls.has(key):
		var hull:=ConvexPolygonShape3D.new()
		hull.points=_points[key]
		hull.margin=.008
		_hulls[key]=hull
	return _hulls[key]

func body_for(pop,car)->CharacterBody3D:
	# Reuse a shape cast per model and damage stage. Query bodies live off
	# the map and never occupy a collision layer.
	var key:int=car.look+roundi(car.wear*6.)*32
	if not _bodies.has(key):
		var body:=CharacterBody3D.new()
		body.collision_layer=0
		body.collision_mask=1
		body.position.y=-500.
		# Convex against convex is especially costly on the city's rounded
		# pavement blocks. Use fitted chassis and cabin boxes for world motion.
		# Player contacts and the visual rest height keep the full hull.
		var box:=bounds(car)
		var cut:=box.position.y+box.size.y*.61
		var roof:=AABB()
		var found:=false
		for point:Vector3 in _points[key]:
			if point.y<cut:continue
			roof=roof.expand(point) if found else AABB(point,Vector3.ZERO)
			found=true
		var base:=box
		base.end.y=cut
		roof.position.y=cut
		roof.size.y=box.end.y-cut
		var profile:Array[AABB]=[base,roof]
		if roof.size.x<.1 or roof.size.z<.1 or (roof.size.x>box.size.x*.92 and roof.size.z>box.size.z*.92):
			profile=[box]
		_profiles[key]=profile
		for section in profile:
			var part:=CollisionShape3D.new()
			var solid:=BoxShape3D.new()
			solid.size=section.size
			part.shape=solid
			part.position=section.get_center()
			body.add_child(part)
		pop.add_child(body)
		_bodies[key]=body
	return _bodies[key]

func sweep_transform(car)->Transform3D:
	var key:int=car.look+roundi(car.wear*6.)*32
	var xf:Transform3D=car.vehicle_transform()
	var up:=xf.basis.transposed().y
	var low:=INF
	for box:AABB in _profiles[key]:
		low=minf(low,up.dot(box.get_center())-.5*up.abs().dot(box.size))
	xf.origin.y=car.position.y-low
	return xf

func reset(car):
	car.hull_offset=Vector3.ZERO
	car.fit_key=-1
	car.spin=Vector3.ZERO
	car.sliding=false
	car.landed=false
	car.clearance_time=0.
	car.floor_hit_y=-INF
	car.last_hit=-1
	car.damage_cd=0.
	car.roll=0.
	car.wall_time=0.
	car.wall_normal=Vector3.ZERO

func fit(car):
	# Project the actual hull onto world up. Rotate around the mass centre
	# instead of the axle line. A crumpled roof has a different rest height.
	var axes:Basis=car.basis
	var up:=axes.transposed().y
	var key:int=car.look+roundi(car.wear*6.)*32
	if car.fit_key==key and car.fit_axes==axes:return
	car.fit_key=key
	car.fit_axes=axes
	var low:=INF
	for v:Vector3 in _points[key]:low=minf(low,up.dot(v))
	var pivot:Vector3=-axes.y*car.height
	pivot.y=-low
	car.hull_offset=pivot

func kick(car,v:Vector3,held:bool):
	if not car.free_fall or held:
		car.spin=Vector3.ZERO
		car.landed=false
		car.clearance_time=0.
		car.airborne=0.
		car.wall_time=0.
	car.sliding=false
	# The same shove has a smaller angular effect on a long chassis.
	# A straight drop has no artificial spin.
	var local:=Basis(Vector3.UP,-car.rotation.y)*v
	var weight:=clampf(4.5/car.length,.4,1.25)
	var leverage:=.38 if held else 1.
	car.spin.x=clampf(car.spin.x+local.z*.027*weight*leverage,-1.9,1.9)
	car.spin.y=clampf(car.spin.y-local.x*.022*weight*leverage,-2.6,2.6)
	car.spin.z=clampf(car.spin.z-local.x*.094*leverage*minf(1.,1.9/car.width),-5.7,5.7)
	fit(car)

func wall(car,lever:Vector3,normal:Vector3,speed:float):
	car.wall_normal=normal
	car.wall_time=.17
	var torque:Vector3=(lever-Vector3.UP*car.height).cross(normal*speed)
	var relative:=Basis(Vector3.UP,-car.rotation.y)*torque
	car.spin.x=clampf(car.spin.x+relative.x*.14/car.length,-2.,2.)
	car.spin.y=clampf(car.spin.y+relative.y*.19/car.length,-3.,3.)
	car.spin.z=clampf(car.spin.z+relative.z*.15/car.width,-5.7,5.7)

func bounds(car)->AABB:
	var key:int=car.look+roundi(car.wear*6.)*32
	if not _bounds.has(key):
		var pts:PackedVector3Array=_points[key]
		var box:=AABB(pts[0],Vector3.ZERO)
		for point in pts:box=box.expand(point)
		_bounds[key]=box
	return _bounds[key]

func reach(car,axis:Vector3)->float:
	return (car.basis.transposed()*axis).abs().dot(bounds(car).size)*.5

func velocity(car)->Vector3:
	if car.kind=="car" and not car.free_fall and not car.moved:
		return car.heading*car.speed
	return car.vel

const MISS:=Vector4(0.,0.,0.,2.)
func sweep_pair(a,b,delta:Vector3)->Vector4:
	# Sweep the oriented damage envelopes against each other. The interval
	# must overlap on the face axes and on each possible edge contact axis.
	# A bus can strike a bumper long before its centre reaches the other car.
	var ba:=bounds(a)
	var bb:=bounds(b)
	var size_a:=ba.size*.5
	var size_b:=bb.size*.5
	var d:Vector3=b.vehicle_transform()*bb.get_center()-(a.vehicle_transform()*ba.get_center()-delta)
	if d.length()>size_a.length()+size_b.length()+delta.length()+.02:return MISS
	var x:Basis=a.basis
	var y:Basis=b.basis
	var tx:=x.transposed()
	var ty:=y.transposed()
	var entry:=-INF
	var leave:=1.
	var normal:=Vector3.ZERO
	for i in 15:
		var axis:Vector3
		if i<3:axis=x[i]
		elif i<6:axis=y[i-3]
		else:
			axis=x[floori((i-6)/3.)].cross(y[i%3])
			if axis.length_squared()<.00001:continue
			axis=axis.normalized()
		var extent:=(tx*axis).abs().dot(size_a)+(ty*axis).abs().dot(size_b)+.008
		var offset:=d.dot(axis)
		var travel:=delta.dot(axis)
		if absf(travel)<.000001:
			if absf(offset)>extent:return MISS
			continue
		var t0:=(offset-extent)/travel
		var t1:=(offset+extent)/travel
		var near_t:=minf(t0,t1)
		if near_t>entry:
			entry=near_t
			normal=axis*signf(travel)
		leave=minf(leave,maxf(t0,t1))
		if entry>leave or leave<0.:return MISS
	if normal.dot(d)<=0.:return MISS
	return Vector4(normal.x,normal.y,normal.z,maxf(0.,entry))

func support(pop,car,depth:float)->float:
	# Probe with the same oriented shape used in flight. A centre ray can
	# miss a curb or intact strips on either side of a hole in the floor.
	var body:=body_for(pop,car)
	body.collision_mask=1
	var xf:=sweep_transform(car)
	const RISE:=.12
	xf.origin.y+=RISE
	if body.test_move(xf,Vector3.DOWN*(RISE+depth),_probe,.004,false,4):
		for i in _probe.get_collision_count():
			if _probe.get_normal(i).y>.65:
				return car.position.y+RISE+_probe.get_travel().y
	# The deck is only a floor from above. A car under the bridge should
	# fall through the waterline rather than snap up onto the roadway.
	if pop._city.deep_water(car.position):return -INF
	var street:float=pop._city.ground_y(car.position)
	if car.position.y<=street+depth:return street
	return -INF

func _rotate(car,dt:float,held:bool,time:float)->float:
	var angles:Vector3=car.rotation
	var before:float=car.hull_offset.y+car.height*car.basis.y.y
	if held:
		car.spin=Vector3.ZERO
		angles.y+=dt*.52
		angles.x=lerp_angle(angles.x,.12*cos(time*2.77+car.slot),1.-exp(-dt*4.))
		angles.z=lerp_angle(angles.z,.19*sin(time*1.83+car.slot),1.-exp(-dt*3.))
	elif car.sliding:
		# A damped rocking motion settles onto the nearest stable side.
		var side:=roundf((angles.z+car.spin.z*.11)/QUARTER)*QUARTER
		var accel:=Vector3(-angles.x*162.,0.,angle_difference(angles.z,side)*132.)
		car.spin=(car.spin+accel*dt)*exp(-15.*dt)
		angles+=car.spin*dt
	else:
		car.spin*=exp(-.44*dt)
		angles+=car.spin*dt
	if absf(angles.x)>.64:
		angles.x=clampf(angles.x,-.64,.64)
		car.spin.x*=-.28
	car.rotation=angles
	fit(car)
	# Keep the centre of mass on its arc as the lowest corner changes.
	if car.sliding or held:return 0.
	return before-(car.hull_offset.y+car.height*car.basis.y.y)

func _skid(car,dt:float):
	var v:=Vector3(car.vel.x,0.,car.vel.z)
	var forward:Vector3=Basis(Vector3.UP,car.rotation.y)*Vector3.FORWARD
	var upright:bool=car.basis.y.y>.78
	if upright:
		var along:=forward.dot(v)
		var slip:=v-forward*along
		# Tyres resist motion across the axle more than along the road.
		v-=slip*minf(1.,dt*3.9)
		car.roll=fposmod(car.roll+along*dt/.345,TAU)
	var drag:float=(10.2 if upright else 15.5)+car.wear*4.4
	v=v.move_toward(Vector3.ZERO,(drag+.42*v.length())*dt)
	car.vel=v
	car.brake=move_toward(car.brake,1.,dt*6.)
	var side:=roundf(car.rotation.z/QUARTER)*QUARTER
	if v.length_squared()>.035 or car.spin.length_squared()>.015:return
	if absf(car.rotation.x)>.015 or absf(angle_difference(car.rotation.z,side))>.015:return
	car.free_fall=false
	car.sliding=false
	car.airborne=0.
	car.mode=0.
	car.vel=Vector3.ZERO
	car.speed=0.
	car.spin=Vector3.ZERO
	car.rotation=Vector3(0.,car.rotation.y,side)
	car.rest=Vector2(0.,side)
	if not car.parked:car.heading=forward
	fit(car)

func _land(pop,car,dt:float,ground:float,held:bool):
	car.position.y=ground
	car.landing_y=ground
	car.airborne=0.
	car.clearance_time=0.
	var impact:float=maxf(0.,-car.vel.y)
	car.vel.y=0.
	if held:return
	var fresh:bool=not car.landed
	car.landed=true
	if fresh and impact>5.5:
		var at:Vector3=car.floor_point if is_finite(car.floor_hit_y) else car.position
		pop._contact_sound(car,at,impact)
		if pop.fx:pop.fx.dust(at,car.radius+.4,3)
		if impact>10.:
			pop._dent(car,impact*.027)
			pop._crash(at+Vector3.UP*.38,impact*.046)
		var retention:=1.-clampf(impact*.007,.06,.38)
		car.vel*=retention
		car.spin*=.58
		# Restitution depends only on the normal speed. A fast parallel
		# slide never creates vertical energy or retriggers landing effects.
		if impact>14.:
			car.vel.y=minf(4.4,(impact-8.)*.138)
			car.sliding=false
			return
	car.sliding=true
	_skid(car,dt)

func step(pop,car,dt:float):
	if dt<=0.:return
	if car.damage_cd<=0.:car.last_hit=-1
	car.airborne+=dt
	car.wall_time=maxf(0.,car.wall_time-dt)
	var held:bool=car.buoyancy>0.
	var old:Vector3=car.position
	if held:
		car.sliding=false
		car.landed=false
		car.buoyancy=maxf(0.,car.buoyancy-dt)
		var desired:Vector3=car.point
		desired.y+=.11*sin(pop._clock*3.42+car.slot)
		car.vel=((desired-old)*10.8).limit_length(76.)
	else:
		car.vel.y=maxf(-78.,car.vel.y-24.*dt)
		car.vel.x*=exp(-.135*dt)
		car.vel.z*=exp(-.135*dt)
	var shift:=_rotate(car,dt,held,pop._clock)
	var to:Vector3=old+car.vel*dt+Vector3.UP*shift
	to=pop._city.fence(to)
	car.floor_hit_y=-INF
	car.position=pop._sweep(car,to,held)
	if not held and pop.squad and pop.squad.doom and pop._clock-car.flung<4. and car.vel.length_squared()>196.:
		var doom=pop.squad.doom
		if doom.recoil.vehicle_hit(doom,car,old):return
	if not held and pop.sink(car,old):return
	var end:Vector3=car.position
	if not held and car.vel.length_squared()>27.:pop._impact(car,old)
	car.mode=3.
	# Keep the sweep result unless a collision shortened the path. Probe
	# again at the end of a slide so driving past an edge can release it.
	var hit:bool=is_finite(car.floor_hit_y) and end.distance_squared_to(car.position)<.0004
	var ground:=-INF
	if hit:
		ground=car.floor_hit_y
		if car.sliding and (end-old).length_squared()>.001:
			ground=support(pop,car,.05)
	elif car.sliding or (car.vel.y<=0. and (!held or car.position.y<.5)):
		# A suspended vehicle already swept its entire oriented hull above.
		# Save the extra resting contact probe until release or ground approach.
		ground=support(pop,car,.065 if car.sliding else .012)
	var road:float=minf(pop._city.ground_y(car.position),pop._city.ROAD_Y)
	if car.position.y<road:
		car.position.y=road
		ground=maxf(road,ground)
	if is_finite(ground) and car.vel.y<=0.:
		_land(pop,car,dt,maxf(road,ground),held)
	else:
		car.sliding=false
		car.clearance_time+=dt
		if car.clearance_time>.105:car.landed=false

