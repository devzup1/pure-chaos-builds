extends RefCounted
## Only the objects that Wanda can reach this tick need a physics shape.
## This layer does not change aiming rays, camera rays or the city's support
## queries. The city owns the compound body and frees it with its other RIDs.
const LAYER := 4
const Space = preload("res://walkspace.gd")
var _rid:=RID()
var _shapes:Array[RID]=[]
var _frames:Array[Transform3D]=[]
var _sources:Array[Object]=[]
var _vehicles
var _capsule:=CapsuleShape3D.new()
var _seated:=CapsuleShape3D.new()
var _used:=0
var _hit:=KinematicCollision3D.new()
var _pressure:=0.
var _against:=Vector3.ZERO
var _effect_delay:=0.
var _bump_delay:=0.

func setup(g):
	_rid=g.city._body()
	PhysicsServer3D.body_set_collision_layer(_rid,LAYER)
	g.body.collision_mask=1|LAYER
	_capsule.radius=.265
	_capsule.height=1.69
	_seated.radius=.29
	_seated.height=1.14
	_vehicles=g.pop.vehicle_motion

# Shape slots are stable while the player stands still. Only cars and people
# normally need transform updates. A disappearing object leaves no blocker.
func _add(source:Object,shape:RID,xf:Transform3D):
	if _used==_shapes.size():
		PhysicsServer3D.body_add_shape(_rid,shape,xf)
		_shapes.append(shape)
		_frames.append(xf)
		_sources.append(source)
	else:
		if _shapes[_used]!=shape:
			PhysicsServer3D.body_set_shape(_rid,_used,shape)
			_shapes[_used]=shape
		if _frames[_used]!=xf:
			PhysicsServer3D.body_set_shape_transform(_rid,_used,xf)
			_frames[_used]=xf
		_sources[_used]=source
	_used+=1

func _vehicle(car):
	_add(car,_vehicles.shape_for(car).get_rid(),car.vehicle_transform())

func refresh(g,at:Vector3,travel:Vector3):
	var par:CollisionShape3D=g.body.get_child(0)
	var capsule:CapsuleShape3D=par.shape
	var center:=at+par.position
	var mid:=center+travel*.5
	var horizontal:=capsule.radius+.13+Vector2(travel.x,travel.z).length()*.5
	var vertical:=capsule.height*.5+.27+absf(travel.y)*.5
	var kit=g.city.kit
	var index:Space=kit.walkspace
	_used=0
	for b:Space.Footprint in index.along(center,travel,capsule.radius+.13,capsule.height+.54):
		var d:=mid-b.center
		if absf(d.y)>vertical+b.half.y:continue
		if absf(d.dot(b.right))>horizontal+b.half.x or absf(d.dot(b.back))>horizontal+b.half.z:continue
		var obj=b.source
		if b.car:
			if not obj.broken and obj.visible and not obj.free_fall and obj.reform>.38:_vehicle(obj)
			continue
		if obj.gone:continue
		var round_post:bool=not ("kind" in obj)
		if not round_post:
			if obj.loose or (obj.link and obj.link.free_fall):continue
			# Upright shafts have custom contact centers in the walking grid.
			# When toppled, the real transformed mesh replaces the shaft.
			round_post=obj.kind in [kit.names.lamp,kit.names.stop,kit.names.street,kit.names.oak,kit.names.maple]
			if obj.moved and absf(obj.xf.basis.y.normalized().y)<.65:
				var bounds:AABB=kit._meshes[obj.kind][0].get_aabb()
				var size:Vector3=bounds.size*obj.xf.basis.get_scale().abs()
				_add(obj,g.city._shape(size),Transform3D(obj.xf.basis.orthonormalized(),obj.xf*bounds.get_center()))
				continue
		var basis:=Basis(b.right,Vector3.UP,b.back)
		_add(obj,g.city._shape(b.half*2.,round_post),Transform3D(basis,b.center))
	var near_sq:=pow(horizontal+.38,2.)
	for npc in g.pop.people:
		if not npc.visible or npc.broken or npc.free_fall or npc.reform<.5 or npc.ragtime>0.:continue
		var d:Vector3=mid-npc.position
		if d.x*d.x+d.z*d.z>near_sq or d.y< -vertical or d.y>vertical+1.8:continue
		var shape:=_seated if npc.post.get("seat",false) else _capsule
		_add(npc,shape.get_rid(),Transform3D(Basis.IDENTITY,npc.position+Vector3.UP*(shape.height*.5+.025)))
	while _shapes.size()>_used:
		PhysicsServer3D.body_remove_shape(_rid,_shapes.size()-1)
		_shapes.pop_back()
		_frames.pop_back()
		_sources.pop_back()

func _strike(g,source,point:Vector3,dir:Vector3,boosted:bool,speed:float)->bool:
	var launch:=dir*clampf(speed*.82,8.,45.)+Vector3.UP*(5.3 if boosted else 2.4)
	if not ("kind" in source):
		g.city.damage(point,1.2,13.)
		return source.gone
	if source is Node3D:
		if source.kind=="car":
			if not boosted:return false
			g.city.queue_sound("metal",point,.87,.81)
		else:
			g.city.queue_sound("cloth",point,.43,.86)
		g.pop.impulse(source,launch)
	else:
		g.city.kit.contact(source,point,.64)
		if source.link:g.pop.impulse(source.link,launch)
		else:g.city.kit.release(source,launch)
	return true

func _burst(g,point:Vector3,dir:Vector3,boosted:bool,building:bool):
	if _effect_delay>0.:return
	_effect_delay=.095 if building else .07
	var scale:=1. if boosted else .72
	if not building:scale*=.62
	g.fx.kick=maxf(g.fx.kick,.17*scale)
	g.punch=maxf(g.punch,2.4*scale)
	g.fx.light(point,4.*scale,5.*scale)
	g.fx.wave(point,4.6*scale,g.fx.CRIMSON,.25)
	for i in (14 if boosted else 8):
		var scatter:=Vector3(randf_range(-1.,1.),randf_range(-1.,1.),randf_range(-1.,1.))
		g.fx.mote(point+scatter*.3,dir*randf_range(6.,15.)+scatter*7.,randf_range(.07,.16),randf_range(.13,.37))
	if building:g.sound.cue("hit",point,scale*.82,.85)
	g.pop.panic(point,12. if boosted else 7.)

# Probe with the actual capsule BEFORE move_and_slide would remove velocity
# into a wall. Re-query after every break: it can expose a slab, furniture,
# or another wall within the same physics step. Never skip through a solid.
func move(g,dt:float,v:Vector3,drive:Vector3,boost:bool,landing:bool)->Vector3:
	var body:CharacterBody3D=g.body
	_effect_delay=maxf(0.,_effect_delay-dt)
	_bump_delay=maxf(0.,_bump_delay-dt)
	var thrust:bool=g.flying and drive.length_squared()>.16
	var flung:bool=g.tumble>=0. # thrown by a blow: walls do not stop her either
	var boosting:=thrust and boost or flung
	var held:=false
	var punched:=false
	refresh(g,body.position,v*dt)
	if thrust or v.length_squared()>73.96:
		for i in 4:
			if not body.test_move(body.global_transform,v*dt,_hit,.003):break
			var normal:=_hit.get_normal()
			var point:=_hit.get_position()
			var shape:=_hit.get_collider_shape_index()
			var ob:=_hit.get_collider_rid()==_rid
			var closing:float=-v.dot(normal)
			var lean:float=-drive.dot(normal)
			if _hit.get_collider_rid()==g.city._land:break
			var vertical:=absf(normal.y)>.68
			var can_hit:=thrust and lean>.32 and closing>.1 or flung and normal.y<.68 and closing>10.
			# A capsule grazing a ledge reports a diagonal normal. Protect
			# those landings too, while leaving head-on wall flight intact.
			if not boosting:
				if normal.y>.68 or (normal.y>.12 and landing):
					can_hit=can_hit and not landing and drive.y<-.75
				elif normal.y<-.68:
					can_hit=can_hit and not landing and drive.y>.47
			if can_hit and not punched:
				if _against.dot(normal)<.82:_pressure=0.
				_against=normal
				held=true
				_pressure+=dt
			# Sliding on a chair can hide a second collision against the
			# slab behind it. Brush loose props away at cruise speed, then
			# sweep the complete path again before committing the step.
			var brush:=ob and thrust and not vertical and closing>.1 and lean>.01 and v.length_squared()>90.25 and shape>=0 and shape<_used and not (_sources[shape] is Node3D) and "kind" in _sources[shape]
			if not brush and (not can_hit or (not boosting and (closing<5. or v.length()<9.5) and _pressure<.18)):
				if not g.flying and not ob and not vertical and closing>8.6 and g.city.smash(point,1.5):
					g.fx.kick=maxf(g.fx.kick,.09)
					g.pop.panic(point,9.)
					v*=.9
					refresh(g,body.position,v*dt)
					continue
				break
			var dir:=v.normalized()
			var target:=v.length() if flung else maxf(v.length(),18. if boosting else 10.)
			if ob:
				if shape<0 or shape>=_used:break
				if not _strike(g,_sources[shape],point,dir,boosting,target):break
			elif not g.city.flight_breach(point,dir,boosting):break
			if flung and not ob and _effect_delay<=0.:
				g.sound.cue("crash",point,.9,.85)
				g.fx.dust(point,2.2,6)
				g.hero.jolt(g.hero.global_basis.orthonormalized().transposed()*-dir)
			_burst(g,point,dir,boosting,not ob)
			if flung and not ob:v.y=clampf(v.y,.8,4.)
			if not punched:
				v=dir*target*(.96 if boosting else .92)
				punched=true
			_pressure=0.
			refresh(g,body.position,v*dt)
	if not held:_pressure=0.
	# move_and_slide uses engine time. Preserve slow motion from the power
	# wheel, cinematic casts and hit stop for both the sweep and actual move.
	var ratio:=dt/maxf(.00001,body.get_physics_process_delta_time())
	var before:=body.position
	body.velocity=v*ratio
	body.move_and_slide()
	body.velocity/=maxf(.00001,ratio)
	# At a floor/bumper seam the capsule can report only a floor even
	# though its horizontal travel was clipped. Don't keep a running gait
	# or let the automatic floor snap drag feet below the road.
	if _used>0 and body.is_on_floor() and not g.flying:
		if body.position.y<g.city.ROAD_Y-.012:body.position.y=g.city.ROAD_Y-.012
		var step:=body.position-before
		if step.x*step.x+step.z*step.z<.00000004 and v.length_squared()>1.:
			body.velocity.x=0.
			body.velocity.z=0.
	if not punched and _bump_delay<=0.:
		for i in body.get_slide_collision_count():
			var hit:=body.get_slide_collision(i)
			if hit.get_collider_rid()!=_rid or absf(hit.get_normal().y)>.64:continue
			var who=_sources[hit.get_collider_shape_index()]
			var push:float=-v.dot(hit.get_normal())
			if push<3.8:continue
			if who is Node3D and who.kind=="person":
				if push>6.:g.pop.impulse(who,-hit.get_normal()*2.5+Vector3.UP*.45)
			elif who is Node3D or not ("kind" in who):g.city.queue_sound("metal",hit.get_position(),.24,.93)
			else:g.city.kit.contact(who,hit.get_position(),.24)
			_bump_delay=.24
			break
	return v

