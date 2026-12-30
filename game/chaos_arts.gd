extends Node3D
## Active spell state lives with the running city. Real citizens and kit items
## keep their identity as they pass through a gate, even when off camera.
const Echo=preload("res://hero.gd")
const EchoSurface=preload("res://arts_echo.gdshader")
const GateSurface=preload("res://arts_gate.gdshader")
const ROSE=Color(1.,.028,.18)
const VEIL=Color(.56,.105,1.)
const IVORY=Color(1.,.53,.22)
const GATE_DURATION=22.
const DOUBLE_DURATION=16.
const LIFT_DURATION=12.
var g
var pop
var fx
var t:=0.
var gravity:=0.
var portal:=0.
var luck:=0.
var twins:=0.
var crush:=0.
var airborne:={}
var lifted_bits:=[]
var lifted_set:={}
var held_walls:=0
var lift_center:=Vector3.ZERO
var torn:=[]
var tearing:=0.
var grip:={}
var pinch:=Vector3.ZERO
var throat:=MeshInstance3D.new()
var cargo:=[]
var flow:=0
var transit:=0.
var mouth:=Vector3.ZERO
var launch:=Vector3.FORWARD
var normal:=Vector3.BACK
var burst:=0.
var pulse:=0.
var hazard:=0.
var chorus:=[]
var whisper:=0.
var echoes:=[]
var echo_wait:=0.
var shots:=0

func setup(main):
	g=main
	fx=g.fx
	pop=g.pop
	pop.misfire.connect(_misfire)
	throat.mesh=QuadMesh.new()
	throat.material_override=ShaderMaterial.new()
	throat.material_override.shader=GateSurface
	throat.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	throat.hide()
	add_child(throat)

func reset():
	for entry in cargo:
		if _stored(entry):_return(entry,entry.base,Vector3.ZERO)
		elif _valid(entry.actor,entry.item):_drop(entry.actor)
	cargo.clear()
	throat.hide()
	flow=0
	portal=0.
	release_gravity(false)
	for a in grip:
		if _valid(a,grip[a][0]):_drop(a)
	grip.clear()
	crush=0.
	twins=0.
	shots=0
	_drop_echoes()
	whisper=0.
	chorus.clear()
	luck=0.
	pop.jinxed=false

func _drop(a):
	a.reform=1.
	if a.buoyancy>0.:pop.impulse(a,Vector3.ZERO)

func invoke(id:String)->bool:
	match id:
		"gravity":
			if gravity>0.:release_gravity(true)
			else:_lift()
		"crush":_compress()
		"portal":_portal()
		"twins":
			twins=DOUBLE_DURATION
			g.sound.cue("possess",g.magic.mana(),.74,1.16)
			fx.wave(g.magic.mana(),5.,ROSE)
			echo_wait=0.
		"luck":
			luck=18.
			hazard=0.
			pop.jinxed=true
			g.sound.cue("warp",g.magic.mana(),.7,1.28)
			fx.wave(g.magic.mana(),29.,IVORY,.82)
		"massmind":_chorus()
		_:return false
	return true

func step(dt:float):
	t+=dt
	pulse-=dt
	if gravity>0.:_drift(dt)
	if crush>0.:_contract(dt)
	if portal>0.:_transit(dt)
	if twins>0.:_doubles(dt)
	if luck>0.:_misfortune(dt)
	if whisper>0.:_telepathy(dt)
	if pulse<=0.:pulse=.047

func _available(a)->bool:
	return a.visible and !a.broken and !a.world_hold and !a.sinking and !a.grappled and a!=g.magic.grab and a!=g.magic.host

func _valid(a,it)->bool:
	return _available(a) and a.item==it and !g.magic.vortex_units.has(a)

func _target(distance:float)->Vector3:
	var a=g.magic.target(2,minf(distance,g.magic.sight_reach))
	if a and _available(a):return g.magic.mid(a)
	var here:Vector3=g.magic.mana()
	var aim:Vector3=g.magic.aim
	return here+(aim-here).limit_length(distance)

func _close(center:Vector3,radius:float,limit:int)->Array:
	var list:=[]
	for a in pop.targets:
		if !_available(a) or g.magic.vortex_units.has(a):continue
		var d=center.distance_squared_to(g.magic.mid(a))
		if d>radius*radius:continue
		# Keep a sprinkling of all three body types even near furnished floors.
		list.append([d*(.27 if a.kind=="car" else (.43 if a.kind=="person" else 1.)),a])
	list.sort_custom(func(a,b):return a[0]<b[0])
	var result:=[]
	var props:=0
	for entry in list:
		var a=entry[1]
		if a.kind=="prop":
			if props>=maxi(3,ceili(limit*.56)):continue
			props+=1
		result.append(a)
		if result.size()>=limit:break
	return result

func detach(a):
	airborne.erase(a)
	grip.erase(a)
	for i in range(cargo.size()-1,-1,-1):
		if cargo[i].actor==a and a.world_hold!=3:cargo.remove_at(i)

func claimed(a)->bool:
	if airborne.has(a) or grip.has(a):return true
	for c in cargo:
		if c.actor==a and a.item==c.item:return true
	return false

func _pluck(a):
	detach(a)
	for j in range(g.magic.field_units.size()-1,-1,-1):
		if g.magic.field_units[j][0]==a:g.magic.field_units.remove_at(j)

func _lift():
	gravity=LIFT_DURATION
	lift_center=g.magic.mana()
	lifted_bits.clear()
	lifted_set.clear()
	torn.clear()
	tearing=.16
	var radius:=46. if g.magic.awake>0. else 34.
	var i:=0
	for a in _close(lift_center,radius,[17,23,29,34][g.quality]):
		_pluck(a)
		var radial:Vector3=a.position-lift_center
		var shift=Vector3(radial.z,0,-radial.x).normalized()*(.62+.46*sin(i))
		airborne[a]=[a.item,a.position,shift+Vector3.UP*(5.+float(i*7%8)),i*2.4,radial.length()*.016]
		i+=1
	# Pull slabs from real facades and retain the resulting chips. Space
	# out the breaches so multiple interiors never need to open at once.
	var walls:=[]
	for b in g.city._lookup(lift_center,radius):
		if b.lost or !b.shells.size():continue
		var probe:Vector3=lift_center+Vector3.UP*5.
		var side:Vector3=probe.clamp(b.bounds.position,b.bounds.end)
		if side.distance_squared_to(probe)<.25:continue
		walls.append([side.distance_squared_to(probe),side,b])
	walls.sort_custom(func(a,b):return a[0]<b[0])
	torn=walls.slice(0,mini(walls.size(),2 if g.quality<2 else 3))
	held_walls=torn.size()
	_lift_bits()
	g.sound.cue("levitate",lift_center,.95,.78)
	fx.wave(lift_center,radius,VEIL,1.)
	fx.spire(lift_center-Vector3.UP,7.,24.,VEIL,1.8)
	fx.surge(lift_center,10.)
	fx.wave(lift_center,radius*.6,ROSE,.85)

func _lift_bits():
	# Reserve space for a few large slab chunks from each remaining
	# breach, even if the pavement was already covered with debris.
	var budget:int=[26,39,54,69][g.quality]
	var cap:=ceili(float(budget)*(held_walls+1-torn.size())/(held_walls+1))
	if lifted_bits.size()>=cap:return
	for i in range(g.city._scattered.size()-1,-1,-1):
		var chip=g.city._scattered[i]
		if chip.p.distance_squared_to(lift_center)>2500. or lifted_set.has(chip):continue
		lifted_set[chip]=true
		chip.life=LIFT_DURATION+3.6
		var inward=(lift_center-chip.p)*Vector3(.244,0.,.244)
		lifted_bits.append([chip,chip.p+inward+Vector3.UP*(4.+i%6),i*2.4])
		if lifted_bits.size()>=cap:return

func _drift(dt:float):
	gravity=maxf(0.,gravity-dt)
	var life=LIFT_DURATION-gravity
	tearing-=dt
	if tearing<=0. and torn.size():
		tearing=.24
		var wall=torn.pop_front()
		if !wall[2].lost:
			var point=wall[1]
			g.city.damage(point,3.6,14.,true)
			g.city._add_chips(point+Vector3.DOWN*3.,point,wall[2].tint,5,12.,true)
			_lift_bits()
			fx.lightning(lift_center,point,.061,ROSE,.29)
			fx.wave(point,6.,VEIL,.52)
	for a in airborne.keys():
		var d=airborne[a]
		if !_valid(a,d[0]):
			airborne.erase(a)
			continue
		var k=life-d[4]
		if k<0.:continue
		if k>.11 and a.buoyancy<=0. and a.free_fall and a.vel.length_squared()>150.:
			airborne.erase(a)
			continue
		var w=d[3]+life*.77
		var point=d[1]+d[2]*smoothstep(0.,2.36,k)+Vector3(cos(w)*.57,sin(w*1.6)*.36,sin(w)*.57)*minf(1.,k)
		pop.suspend(a,point,.095)
		var mid=g.magic.mid(a)
		fx.flash(mid,2.3,VEIL,.29)
		# Bind the vertical motion to a small rotating seal below each
		# large body. The moving motes read even against a bright sky.
		var radius:float=minf(2.1,maxf(.45,a.radius*1.17))
		var bottom=a.position-Vector3.UP*.16
		if a.kind!="prop" and k>.21:
			fx.ring(bottom,radius,Vector3(.16*cos(w),1.,.16*sin(w)),.014,ROSE,.63,true)
		if pulse<=0. and k>.21:
			var near=Vector3(cos(w*4.),0.,sin(w*4.))*radius
			fx.mote(bottom+near,(Vector3.UP+near.cross(Vector3.UP))*2.2,.19,.62,VEIL)
			if a.kind=="car":fx.mote(bottom-near,Vector3.UP*4.,.37,.62,ROSE)
	for row in lifted_bits:
		var chunk=row[0]
		var dest=row[1]+Vector3(sin(life+row[2]),.64*cos(life*1.4+row[2]),cos(life+row[2]))
		chunk.rest=0.
		chunk.v=((dest-chunk.p)*1.36).limit_length(9.)
		chunk.v.y+=18.*dt
	var center=lift_center+Vector3.UP*minf(6.,life*3.)
	for j in 3:
		fx.ring(center+Vector3.UP*(j-1)*2.,(5.+j*3.)*smoothstep(0.,.7,life),Vector3(.28*sin(t+j),1.,.25*cos(t+j)),.019,VEIL,.36,true)
	if gravity<=0.:release_gravity(true)

func release_gravity(slam:bool):
	for a in airborne:
		if !_valid(a,airborne[a][0]) or !a.buoyancy:continue
		pop.impulse(a,Vector3.DOWN*(29.+a.slot%11) if slam else Vector3.ZERO)
	for row in lifted_bits:
		row[0].v=Vector3.DOWN*(22.+sin(row[2])*7.)
		row[0].life=minf(5.,row[0].life)
	if slam:
		fx.wave(lift_center,34.,ROSE,.56)
		fx.wave(lift_center,24.,VEIL,.8)
		fx.wave(lift_center,46.,ROSE,1.05)
		fx.surge(lift_center,14.)
		# A thread of force drives each big body down.
		var shown=0
		for a in airborne:
			if shown<8 and a.kind!="prop":
				var at=g.magic.mid(a)
				fx.lightning(at+Vector3.UP*14.,at,.1,ROSE,.34)
				shown+=1
		fx.kick=maxf(fx.kick,.4)
		g.punch=maxf(g.punch,6.)
		g.sound.cue("rumble",lift_center,.84,.87)
	gravity=0.
	airborne.clear()
	lifted_bits.clear()
	lifted_set.clear()
	torn.clear()

func _compress():
	if crush>0.:_finish_crush()
	pinch=_target(36.)
	pinch.y=maxf(1.57,pinch.y)
	crush=1.25
	for a in _close(pinch,10.,11):
		_pluck(a)
		grip[a]=[a.item,a.position,a.wear]
	g.sound.cue("grip",pinch,.93,.68)

func _contract(dt:float):
	crush=maxf(0.,crush-dt)
	var k=1.-crush/1.25
	for a in grip.keys():
		var d=grip[a]
		if !_valid(a,d[0]):
			grip.erase(a)
			continue
		pop.suspend(a,d[1].lerp(pinch-Vector3.UP*a.height,smoothstep(.04,.84,k)),.11)
		# Use each car's authored dent progression while the rings close.
		# The final squeeze crosses the fuse threshold, never the windup.
		if a.kind=="car":
			var dent=maxf(d[2],.74*smoothstep(.19,.87,k))-a.wear
			if dent>.095:pop._dent(a,dent)
		else:a.reform=1.-smoothstep(.58,.99,k)*.54
		if pulse<=0.:fx.mote(g.magic.mid(a),(pinch-g.magic.mid(a))*3.,.33,.28,IVORY)
	for j in 4:
		var angle=t*3.+j*1.6
		fx.ring(pinch,.31+7.*(1.-k)*(1.-k),Vector3(cos(angle),sin(angle*1.1),sin(angle)),.047,ROSE,.94,true)
	fx.orb("pinch",pinch,.35+sin(k*PI)*.62,5,IVORY)
	for arm in [2,3,4,5][fx.quality]:
		var pts=PackedVector3Array()
		for j in 8:
			var far=(.4+j*.95)*(1.15-k)
			var ang=t*8.+arm*2.4-j*.3
			pts.append(pinch+Vector3(cos(ang)*far,sin(ang*1.3+arm)*far*.6,sin(ang)*far))
		fx.ribbon(pts,.4,ROSE,.4+.6*k)
	if crush<=0.:_finish_crush()

func _finish_crush():
	for a in grip:
		if !_valid(a,grip[a][0]):continue
		a.reform=1.
		if a.kind=="prop":pop.shatter(a)
		else:
			if a.kind=="car":pop._dent(a,.94)
			pop.impulse(a,Vector3.DOWN*16.)
	grip.clear()
	crush=0.
	# Everything squeezed in comes back out at once.
	g.magic.impact(pinch,8.5,36.,1.5)
	fx.wave(pinch,13.,IVORY,.7)
	fx.surge(pinch,6.)
	g.sound.cue("metal",pinch,.91,.68)
	g.sound.cue("blast",pinch,.64,.76)

# Pocket Dimension has three phases: inward spiral, sealed, vent. The
# dimensions of the quad exceed its luminous edge so it fades into air.
func _portal():
	if flow==-1:return
	if flow>0:
		_vent(false)
		return
	mouth=_target(36.)
	mouth.y=maxf(3.52,mouth.y)
	mouth=g.city.fence(mouth.clamp(Vector3(-2000.,.2,-2000.),Vector3(2000.,250.,2000.)))
	normal=(g.camera.global_position-mouth).normalized()
	if normal.is_zero_approx():normal=Vector3.BACK
	_gate(1.)
	cargo.clear()
	for a in _close(mouth,13.5,11):
		var mid=g.magic.mid(a)
		# Don't pull someone through a solid wall. Small occluders right
		# at the gate are safe because the last bit of travel is magical.
		var trace=g.trace(mid,mouth)
		if trace and trace.position.distance_squared_to(mouth)>1.44:continue
		_pluck(a)
		cargo.append({actor=a,item=a.item,base=a.position,delay=cargo.size()*.058})
	flow=1
	portal=GATE_DURATION
	transit=0.
	g.sound.cue("vortex",mouth,.87,1.23)
	fx.wave(mouth,9.,VEIL,.68)
	
func _gate(dir:float):
	throat.position=mouth
	throat.basis=Basis.looking_at(-normal,Vector3.UP if absf(normal.y)<.95 else Vector3.RIGHT)
	throat.scale=Vector3.ONE*.01
	throat.material_override.set_shader_parameter("polarity",dir)
	throat.show()

func _stored(entry)->bool:
	return entry.actor.world_hold==3 and entry.actor.item==entry.item

func _swallow(entry):
	var a=entry.actor
	if _stored(entry) or !_valid(a,entry.item):return
	pop.suspend(a,mouth,.11)
	a.world_hold=3
	a.visible=false
	a.vel=Vector3.ZERO
	if a.item:
		a.item.gone=true
		g.city.kit._dirty=true
	fx.flash(mouth,4.,VEIL,.93)
	fx.wave(mouth,2.,ROSE,.27)

func _vent(expired:bool):
	# Catch an immediate second cast before the particles finish spiralling.
	for entry in cargo:_swallow(entry)
	if expired:launch=normal
	else:
		launch=g.magic.aim_dir.normalized()
		var desired:Vector3=g.magic.aim
		var pos:Vector3=g.magic.mana()
		var point=pos+(desired-pos).limit_length(58.)
		# Leave some travel for the ejected car before it hits the facade.
		mouth=point-launch*minf(6.,point.distance_to(pos)*.42)
		mouth.y=maxf(mouth.y,3.35)
		mouth=g.city.fence(mouth.clamp(Vector3(-2000.,.2,-2000.),Vector3(2000.,250.,2000.)))
		normal=-launch
	_gate(-1.)
	flow=-1
	transit=0.
	burst=.22
	portal=2.7
	g.sound.cue("blink",mouth,.86,.71)
	fx.wave(mouth,7.,ROSE,.44)
	if !cargo.size():fx.wave(mouth,5.2,ROSE,.45)

func _return(entry,at:Vector3,velocity:Vector3):
	var a=entry.actor
	a.world_hold=0
	a.visible=true
	a.reform=.17
	a.position=at
	if a.item:
		a.item.gone=false
		pop._carry(a)
	pop.impulse(a,velocity)

func _transit(dt:float):
	transit+=dt
	portal=maxf(.001,portal-dt)
	if flow==1:
		for i in range(cargo.size()-1,-1,-1):
			var c=cargo[i]
			var a=c.actor
			if _stored(c):continue
			if !_valid(a,c.item):
				cargo.remove_at(i)
				continue
			var k=clampf((transit-c.delay)*1.33,0.,1.)
			if k>=1.:
				_swallow(c)
				continue
			var tangent=normal.cross(c.base-mouth).normalized()*sin(k*PI)*2.3
			var target:Vector3=c.base.lerp(mouth-Vector3.UP*a.height,smoothstep(.05,.98,k))+tangent
			pop.suspend(a,target,.13)
			a.reform=1.-smoothstep(.53,1.,k)
			if pulse<=0.:
				var mid=g.magic.mid(a)
				fx.mote(mid,(mouth-mid)*2.94,.41,.33,VEIL)
		if transit>1.85:
			if !cargo.size():
				portal=0.
				flow=0
				g.notice("No targets in reach")
			else:
				flow=2
				g.notice("Pocket dimension   /   Cast again to release")
			throat.hide()
			return
	elif flow==2:
		if portal<=.01:_vent(true)
		else:
			if pulse<=0.:
				var hand=g.hero.hand(true)
				fx.mote(hand,Vector3(sin(t*4.),1.,cos(t*4.))*.69,.17,.52,VEIL)
			return
	else:
		burst-=dt
		if burst<=0. and cargo.size():
			var c=cargo.pop_front()
			if _stored(c):
				var a=c.actor
				var away=launch*39.+Vector3.UP*3.2+throat.basis.x.normalized()*sin(c.delay*28.)*4.
				_return(c,mouth-Vector3.UP*a.height+Vector3.UP*absf(cos(c.delay*27.)),away)
				fx.wave(mouth,3.4,ROSE,.28)
				g.sound.cue("throw",mouth,.4,.82)
				burst=.179 if a.kind=="car" else .106
		if !cargo.size() and transit>2.49:
			throat.hide()
			portal=0.
			flow=0
			return
	var end:=1.84 if flow==1 else 2.49
	var scale_fac=smoothstep(0.,.31,transit)*(1.-smoothstep(end-.48,end,transit))
	var r=3.37*scale_fac
	throat.scale=Vector3.ONE*maxf(.013,r*2.94)
	throat.material_override.set_shader_parameter("clock_s",t)
	fx.ring(mouth+normal*.15,r*1.12,normal,.021,ROSE,.52,true)
	fx.light(mouth+normal*1.3,1.8*scale_fac,8.,ROSE if flow==1 else VEIL)
	if pulse<=0.:
		var angle=t*15.
		var offset=throat.basis.orthonormalized()*Vector3(cos(angle),sin(angle),0.)
		for j in 3:
			fx.mote(mouth+offset*r,normal.cross(offset)*7.-normal*flow*2.,.29,.49,IVORY)
			offset=offset.rotated(normal,TAU/3.)

# The doubles share the active GLB and its textures. Each has independent
# joints, cast timing, heading and sight checks. Warm only one rig per beat.
func _echo(index:int):
	var actor=Echo.new()
	add_child(actor)
	actor.position=g.hero.position
	actor.rotation.y=g.hero.rotation.y
	actor.build(g.skin_index)
	actor.clock_s=t+.37*index
	actor.outfit.skin_materials.clear()
	var surfaces:=[]
	for model in actor.outfit.actor.find_children("*","MeshInstance3D"):
		if !model.visible:continue
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.lod_bias=.78
		surfaces.append(model)
		for j in model.mesh.get_surface_count():
			var orig=model.get_active_material(j)
			var shade:=ShaderMaterial.new()
			shade.shader=EchoSurface
			if orig is ShaderMaterial:
				shade.set_shader_parameter("pigment",orig.get_shader_parameter("pigment"))
				shade.set_shader_parameter("threshold",orig.get_shader_parameter("threshold"))
			elif orig is StandardMaterial3D:
				shade.set_shader_parameter("pigment",orig.albedo_texture)
				if orig.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:shade.set_shader_parameter("threshold",.27)
			model.set_surface_override_material(j,shade)
	echoes.append({node=actor,look=g.skin_index,surfaces=surfaces,age=0.,rest=.51+index*.17,wind=0.,cast=1.,gaze=0.,target=null,anim=0.})

func _drop_echoes():
	for entry in echoes:
		entry.node.hide()
		entry.node.queue_free()
	echoes.clear()

func _foe(row):
	var start=row.node.position+Vector3.UP*1.35
	var list:=[]
	var source:Vector3=g.magic.mana()
	for a in pop.targets:
		if !_available(a) or a.buoyancy>0.:continue
		var span=source.distance_squared_to(a.position)
		if span>50.*50.:continue
		var priority=span
		if a.hostile:priority-=6000.
		elif a.kind=="person" or a.scorched or a.fuse>=0.:continue
		else:
			var alignment=(g.magic.mid(a)-source).normalized().dot(g.magic.aim_dir)
			if alignment<.91:continue
			priority+=(1.-alignment)*2600.+(0. if a.kind=="car" else 460.)
		for other in echoes:
			if other!=row and other.target==a:priority+=700.
		list.append([priority,a])
	list.sort_custom(func(a,b):return a[0]<b[0])
	for i in mini(5,list.size()):
		var a=list[i][1]
		if !g.trace(start,g.magic.mid(a)):return a
	return null

func _doubles(dt:float):
	twins=maxf(0.,twins-dt)
	if twins<=0.:
		for row in echoes:fx.wave(row.node.position+Vector3.UP,1.7,VEIL,.4)
		_drop_echoes()
		return
	if echoes.size() and echoes[0].look!=g.skin_index:_drop_echoes()
	echo_wait-=dt
	if echoes.size()<2 and echo_wait<=0.:
		echo_wait=.155
		_echo(echoes.size())
	for i in echoes.size():
		var row=echoes[i]
		var actor=row.node
		row.age+=dt
		row.rest-=dt
		row.cast+=dt
		row.anim+=dt
		var side=2*i-1
		var phi=t*.78+i*PI
		var offset=Vector3(side*(2.67+.58*sin(phi)),1.05+.42*cos(phi),-1.23+.76*sin(phi*1.27))
		var dest:Vector3=g.body.position+offset.rotated(Vector3.UP,g.yaw)
		var origin:Vector3=g.magic.mana()
		var wall=g.trace(origin,dest+Vector3.UP)
		if wall:dest=wall.position-Vector3.UP+wall.normal*.62
		if dest.distance_squared_to(actor.position)>225.:actor.position=dest
		else:actor.position=actor.position.lerp(dest,1.-exp(-dt*8.))
		if row.rest<=0.:
			row.target=_foe(row)
			row.rest=.89+.09*i if row.target else .32
			row.wind=.14 if row.target else 0.
		var focus=row.target
		if focus and !_available(focus):
			focus=null
			row.target=null
		var dir:Vector3=(g.magic.mid(focus)-(actor.position+Vector3.UP*1.4)).normalized() if focus else g.magic.aim_dir
		actor.rotation.y=lerp_angle(actor.rotation.y,atan2(-dir.x,-dir.z),1.-exp(-dt*14.))
		row.gaze=lerpf(row.gaze,asin(clampf(dir.y,-1.,1.)),1.-exp(-dt*14.))
		var fire=row.wind>0. and row.wind<=dt
		if row.wind>0.:row.wind-=dt
		if focus and fire and twins>.44:
			var shot=actor.jab(dir)
			var target=g.magic.mid(focus)
			var velocity=(target-shot).normalized()*94.
			g.magic.missiles.append([shot,velocity,1.4,3.15 if g.magic.awake>0. else 2.5,false,shot.distance_to(target)])
			fx.light(shot,1.9,3.2,VEIL)
			g.sound.cue("bolt",shot,.34,1.24-.19*i)
			shots+=1
			row.cast=0.
		if row.anim>=(.032 if g.quality<2 else .016) or row.cast<dt:
			actor.animate(row.anim,Vector3.ZERO,true,false,row.gaze,0 if row.cast<.3 else -1,minf(1.,row.cast/.3),false,false,true)
			var fade=smoothstep(0.,.43,row.age)*smoothstep(0.,.61,twins)
			for surface in row.surfaces:
				surface.set_instance_shader_parameter("presence",fade)
				surface.set_instance_shader_parameter("phase",t*3.6+2.*i)
			row.anim=0.
		var hand=actor.hand(side<0)
		fx.flash(hand,1.18,VEIL,.52)
		if pulse<=0.:
			fx.mote(hand,Vector3(sin(phi),1.,cos(phi)),.29,.63,VEIL)
			fx.mote(actor.position+Vector3.UP*.2,Vector3(sin(t*4.),-1.2,cos(t*4.)),.36,.8,ROSE)

func _misfire(origin:Vector3):
	fx.wave(origin,1.46,IVORY,.19)
	fx.lightning(origin,origin+Vector3.UP*(1.65+sin(t)),.023,IVORY,.22)
	g.sound.cue("fizzle",origin,.68,.83)
	for i in 6:
		fx.mote(origin,Vector3(sin(t+i*1.7),.7,cos(t+i*1.7))*3.2,.18,.51,IVORY,5.)

func _misfortune(dt:float):
	luck=maxf(0.,luck-dt)
	hazard-=dt
	var core:Vector3=g.magic.mana()
	if hazard<=0.:
		hazard=.37
		var car=null
		var best=42.*42.
		for a in pop.cars:
			if !_available(a) or a.parked or a.moved or a.speed<1.8 or a.free_fall:continue
			var d=a.position.distance_squared_to(core)
			if d<best:
				car=a
				best=d
		if car:
			var side=car.heading.cross(Vector3.UP).normalized()
			if side.dot(car.position-core)<0.:side=-side
			var point=g.magic.mid(car)
			pop.impulse(car,side*9.+Vector3.UP*.56)
			car.spin.y+=signf(side.dot(car.heading.cross(Vector3.UP)))*2.6
			g.sound.cue("skid",point,.68,.93)
			fx.lightning(core,point,.046,IVORY,.17)
			fx.wave(point,3.2,IVORY,.38)
			hazard=1.23
	for i in 5:
		var angle=t*1.54+i*TAU*.2
		var radial=Vector3(cos(angle),0.,sin(angle))
		var pw=core+radial*1.22+Vector3.UP*(.36*cos(t*2.3+i)-.7)
		fx.flash(pw,.58,IVORY,.39)
		if pulse<=0.:fx.mote(pw,Vector3.UP*.65,.125,.55,IVORY)
	fx.ring(core-Vector3.UP*.81,1.17,Vector3.UP,.012,IVORY,.42,true)
	if luck<=0.:pop.jinxed=false

func _chorus():
	var source=g.magic.mana()
	var order=g.magic.ORDERS[g.magic.order]
	chorus.clear()
	for a in pop.people:
		if !_available(a) or a.position.distance_squared_to(source)>32.*32.:continue
		if order=="fight" and a.hostile:continue
		pop.command(a,order)
		chorus.append(a)
		if chorus.size()>=30:break
	if chorus.size():
		g.sound.cue("command",source,.92,.83)
		fx.wave(source,31.,VEIL,.69)
		whisper=2.24
		g.notice("%s   /   %d"%[order.capitalize(),chorus.size()])
	else:
		g.notice("No minds in reach")
		g.sound.cue("fizzle",source,.42)

func _telepathy(dt:float):
	whisper=maxf(0.,whisper-dt)
	var age=2.24-whisper
	var source=g.hero.hand(false)
	for i in chorus.size():
		var a=chorus[i]
		if !_available(a):continue
		var head=a.position+Vector3.UP*1.88
		var k=age-i*.029
		if k<=0.:continue
		var amount=smoothstep(0.,.12,k)*smoothstep(0.,.71,whisper)
		fx.ring(head,.236,Vector3(.3*sin(i+t),1.,.28*cos(i+t)),.024,VEIL,.83*amount,true)
		fx.flash(head,1.,VEIL,.44*amount)
		if k<.47 and g.camera.global_position.direction_to(head).dot(-g.camera.global_basis.z)>.62:
			var end=source.lerp(head,smoothstep(0.,.27,k))
			var last=source
			for part in range(1,14):
				var q=part/13.
				var point=source.lerp(end,q)+Vector3.UP*sin(q*PI)*1.37
				fx.line(last,point,.011,VEIL,.79*(1.-smoothstep(.27,.47,k)))
				last=point
			fx.flash(end,.76,ROSE,.67)
	if whisper<=0.:chorus.clear()
