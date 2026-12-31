extends Node3D
## Where Wanda meets the bay: flying fast along the surface she draws one line of spray right under her, she can
## dive in, and the lens goes under with her. The surface itself is drawn by water.gdshader.
const SKIM:=3.6        # metres up at which her flight still tears the water
const PATCH:=28.       # half the side of the finely divided piece of surface that can bend
const TRAIL:=14
var g
var skim:=0.           # 0 high up or slow, 1 fast along the surface
var under:=false       # her body is in the water
var lens_under:=false
var drip:=0.           # water still running off the lens
var _look:ShaderMaterial
var _patch:=MeshInstance3D.new()
var _glass:=ColorRect.new()
var _screen:=ShaderMaterial.new()
var _spray:=GPUParticles3D.new()
var _splashes:Array[GPUParticles3D]=[]
var _next_splash:=0
const MAX_MOTES:=384
var _mist:=MultiMesh.new()
var _water_rng:=RandomNumberGenerator.new()
class Mote:
	var start:Vector3
	var speed:Vector3
	var age:=0.
	var life:float
	var size:float
	var phase:float
	var sand:bool
var _motes:Array[Mote]=[]
var _geyser:=GPUParticles3D.new() # a column of water thrown up by something heavy
var _boil:=GPUParticles3D.new()
var _drops:=ShaderMaterial.new()
var _heading:=Vector2(0,-1)
var _wake:=PackedVector4Array() # x, z, age, strength
var _wake_due:=0.
var _ring:=Vector4(0,0,9,0)     # the last splash: x, z, age, size

func setup(game):
	g=game
	var bay:MeshInstance3D=g.city.get_node("Bay")
	_look=bay.material_override
	_look.render_priority=-2 # below panes, smoke and magic, whichever of them is nearer
	var veil:=MultiMeshInstance3D.new()
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/submerged.gdshader")
	mat.set_shader_parameter("surface",g.city.SEA)
	_mist.transform_format=MultiMesh.TRANSFORM_3D
	_mist.use_custom_data=true
	_mist.mesh=QuadMesh.new()
	_mist.mesh.material=mat
	_mist.instance_count=MAX_MOTES
	_mist.visible_instance_count=0
	veil.multimesh=_mist
	veil.custom_aabb=AABB(Vector3(-610,-30,-610),Vector3(1940,33,1220))
	veil.layers=1<<19
	veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)
	g.city.submerged_motion.connect(_submerged_motion)
	# The bay and its moving patch share the same world-space shoreline.
	var islands:=PackedVector4Array()
	for rect:Rect2 in [g.city.HOME,g.city.ISLE]:
		var center:=rect.get_center()
		islands.append(Vector4(center.x,center.y,rect.size.x*.5,rect.size.y*.5))
	_look.set_shader_parameter("islands",islands)
	_look.set_shader_parameter("towers",Vector2(g.city.Shore.TOWERS[0],g.city.Shore.TOWERS[1]))
	var sheet:=PlaneMesh.new()
	sheet.size=Vector2.ONE*PATCH*2.
	sheet.subdivide_width=110
	sheet.subdivide_depth=110
	_patch.mesh=sheet
	_patch.material_override=_look
	_patch.set_instance_shader_parameter("bends",1.)
	_patch.layers=bay.layers
	_patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_patch.extra_cull_margin=6.
	_patch.hide()
	add_child(_patch)
	_wake.resize(TRAIL)
	for i in TRAIL:_wake[i]=Vector4(0,0,99,0)
	_drops.shader=preload("res://shaders/spray.gdshader")
	_drops.render_priority=1 # the bay is see-through as well: without this it paints over the foot of a splash
	_emitter(_spray,2200,1.5,Vector2(.45,1.25),.65)
	var way:ParticleProcessMaterial=_spray.process_material
	way.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.direction=Vector3(0.,1.,.3)
	way.spread=21.
	way.gravity=Vector3(0,-6.5,0)
	# Several things can hit the bay in one step. Keep their spray independent.
	for i in 5:
		var emitter:=GPUParticles3D.new()
		_emitter(emitter,420,1.1,Vector2(.15,.6),.6)
		var up:ParticleProcessMaterial=emitter.process_material
		up.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		up.emission_sphere_radius=.7
		up.direction=Vector3.UP
		up.spread=38.
		up.initial_velocity_min=3.
		up.gravity=Vector3(0,-15.,0)
		emitter.one_shot=true
		emitter.explosiveness=.93
		emitter.emitting=false
		_splashes.append(emitter)
	_emitter(_geyser,1900,3.1,Vector2(.7,2.6),.85)
	_geyser.visibility_aabb=AABB(Vector3(-60,-10,-60),Vector3(120,90,120))
	var jet:ParticleProcessMaterial=_geyser.process_material
	jet.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_RING
	jet.emission_ring_axis=Vector3.UP
	jet.emission_ring_height=.4
	jet.emission_ring_inner_radius=0.
	jet.direction=Vector3.UP
	jet.gravity=Vector3(0,-19.,0)
	_geyser.one_shot=true
	_geyser.explosiveness=.8
	_emitter(_boil,260,.8,Vector2(.4,1.2),.6)
	var foam:ParticleProcessMaterial=_boil.process_material
	foam.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	foam.emission_sphere_radius=2.6
	foam.direction=Vector3.UP
	foam.spread=30.
	foam.initial_velocity_min=2.
	foam.initial_velocity_max=6.
	foam.gravity=Vector3(0,-14.,0)
	var layer:=CanvasLayer.new()
	layer.layer=0 # over the picture, under the interface
	add_child(layer)
	_screen.shader=preload("res://shaders/dive.gdshader")
	_glass.material=_screen
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_glass.hide()
	layer.add_child(_glass)

func _emitter(node:GPUParticles3D,count:int,life:float,size:Vector2,alpha:float):
	node.amount=count
	node.lifetime=life
	node.local_coords=false
	node.emitting=false
	node.fixed_fps=60
	node.visibility_aabb=AABB(Vector3(-130,-8,-130),Vector3(260,40,260))
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers=1<<19
	var way:=ParticleProcessMaterial.new()
	way.scale_min=size.x
	way.scale_max=size.y
	var grow:=Curve.new()
	grow.max_value=2.
	grow.add_point(Vector2(0.,.5))
	grow.add_point(Vector2(1.,1.7))
	way.scale_curve=CurveTexture.new()
	way.scale_curve.curve=grow
	var fade:=Gradient.new()
	fade.set_color(0,Color(1,1,1,alpha))
	fade.set_color(1,Color(1,1,1,0.))
	way.color_ramp=GradientTexture1D.new()
	way.color_ramp.gradient=fade
	node.process_material=way
	node.draw_pass_1=QuadMesh.new()
	node.draw_pass_1.material=_drops
	add_child(node)

func splash(at:Vector3,size:float):
	_ring=Vector4(at.x,at.z,0.,size)
	var emitter:=_splashes[_next_splash]
	_next_splash=(_next_splash+1)%_splashes.size()
	emitter.global_position=Vector3(at.x,g.city.SEA+.1,at.z)
	emitter.amount_ratio=clampf(size,.25,1.)
	emitter.process_material.initial_velocity_max=5.+8.*size
	emitter.restart()
	g.sound.cue("splash",at,clampf(.45+.6*size,0.,1.15),1.12-.3*size)
	g.fx.kick=maxf(g.fx.kick,.1*size)

## Something the size of Hulk going in (1.5) or coming out again (3).
func plunge(at:Vector3,size:float):
	splash(at,size)
	_boil.emitting=false
	var top:=Vector3(at.x,g.city.SEA+.1,at.z)
	var jet:ParticleProcessMaterial=_geyser.process_material
	jet.emission_ring_radius=1.+.9*size
	jet.spread=30.-5.*size
	jet.scale_min=.45*size
	jet.scale_max=1.9*size
	jet.initial_velocity_min=3.+size
	jet.initial_velocity_max=11.+9.*size
	_geyser.amount_ratio=clampf(size*.45,.4,1.)*[.35,.6,.85,1.][g.quality]
	_geyser.global_position=top
	_geyser.restart()
	g.sound.cue("splash",top,1.4,.6)
	g.sound.cue("blast",top,.35+.2*size,.62)
	g.sound.cue("rumble",top,.9,.7)
	g.fx.kick=maxf(g.fx.kick,.1*size)
	# close by, the water comes down on the lens
	if g.camera.global_position.distance_to(top)<13.*size:drip=1.

func boil(at:Vector3,much:float):
	_boil.global_position=at
	_boil.amount_ratio=clampf(much,.1,1.)
	_boil.emitting=true

## Emit around the actual hull, including cars lying on a door or roof.
## The effects share a single draw and never consume gameplay random numbers.
func _submerged_motion(xf:Transform3D,box:AABB,landed:bool):
	var world:=xf*box
	var center:=world.get_center()
	var eye:Vector3=g.camera.global_position
	if eye.distance_squared_to(center)>85.*85.:return
	if eye.y>g.city.SEA and world.end.y<g.city.HIDDEN_BY_WATER:return
	var up:=0
	for i in [1,2]:
		if absf(xf.basis[i].normalized().y)>absf(xf.basis[up].normalized().y):up=i
	var a:=(up+1)%3
	var b:=(up+2)%3
	var x:=xf.basis[a]*box.size[a]*.5
	var z:=xf.basis[b]*box.size[b]*.5
	var down:=-xf.basis[up]*signf(xf.basis[up].y)*box.size[up]*.5
	var scale_:=clampf((x.length()+z.length())*.36,.35,1.25)
	var amount:=roundi((22. if landed else 5.)*scale_*[.55,.7,.85,1.][g.quality])
	for i in mini(maxi(1,amount),MAX_MOTES-_motes.size()):
		var angle:=TAU*(i+_water_rng.randf())/maxi(1,amount)
		var rim:=Vector2(cos(angle),sin(angle))
		rim/=maxf(absf(rim.x),absf(rim.y))
		var offset:=x*rim.x+z*rim.y
		var side:=Vector3(offset.x,0.,offset.z).normalized()
		var m:=Mote.new()
		m.phase=_water_rng.randf()*TAU
		m.sand=landed
		if landed:
			m.start=center+offset*.91+down+Vector3.UP*.08
			m.speed=(side*_water_rng.randf_range(.45,1.35)+Vector3.UP*_water_rng.randf_range(.22,.64))*scale_
			m.life=_water_rng.randf_range(1.45,2.45)
			m.size=_water_rng.randf_range(.85,1.55)*scale_
		else:
			m.start=center+offset+side*_water_rng.randf_range(.02,.16)
			m.start.y=minf(m.start.y+down.y*_water_rng.randf_range(-.8,.72),g.city.SEA-_water_rng.randf_range(.12,.35))
			m.speed=side*_water_rng.randf_range(.04,.28)+Vector3.UP*_water_rng.randf_range(.8,1.55)
			m.life=_water_rng.randf_range(1.3,2.1)
			m.size=_water_rng.randf_range(.048,.16)*sqrt(scale_)
		_motes.append(m)

func _tick_motes(dt:float):
	if _motes.is_empty():return
	var light:float=.22+.78*g.lighting.day*(1.-.5*g.lighting.gloom)
	_mist.mesh.material.set_shader_parameter("daylight",light)
	var i:=0
	while i<_motes.size():
		var m:=_motes[i]
		m.age+=dt
		var t:=m.age/m.life
		var pos:=m.start+m.speed*((1.-exp(-m.age*2.2))*.84 if m.sand else m.age)
		if not m.sand:
			pos+=Vector3(sin(m.age*8.+m.phase),0.,cos(m.age*6.+m.phase))*.052
		if t>=1. or pos.y>=g.city.SEA:
			_motes[i]=_motes.back()
			_motes.pop_back()
			continue
		var diameter:=m.size*(.32+1.16*sqrt(t) if m.sand else .78+.42*t)
		_mist.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*diameter),pos))
		_mist.set_instance_custom_data(i,Color(t,m.phase,1. if m.sand else 0.,1.))
		i+=1
	_mist.visible_instance_count=i

func tick(dt:float):
	_tick_motes(dt)
	var sea:float=g.city.SEA
	var at:Vector3=g.body.position
	var v:Vector3=g.body.velocity
	var flat_:=Vector2(v.x,v.z)
	var h:=at.y-sea
	var open:bool=!g.magic.host and g.city.open_water(at)
	var want:=0.
	if open and g.flying and h>-.9:want=(1.-smoothstep(SKIM*.55,SKIM,h))*smoothstep(9.,30.,flat_.length())
	skim=lerpf(skim,want,1.-exp(-dt*9.))
	if skim<.004:skim=0.
	if flat_.length()>2.:_heading=_heading.lerp(flat_.normalized(),1.-exp(-dt*9.)).normalized()
	var now:bool=open and h<-.9
	if now!=under:
		under=now
		splash(at,clampf(.3+v.length()/45.,.35,1.15))
	if under and g.life>0. and !g.flying and !g.body.is_on_floor():
		# The water catches her: no sinking like a stone.
		g.flying=true
		g.flight_time=.5
		g.body.velocity*=.35
	# the wake
	_wake_due-=dt
	for i in TRAIL:_wake[i].z+=dt
	if _wake_due<=0. and (skim>.05 or _wake[0].w>0.):
		_wake_due=.16
		for i in range(TRAIL-1,0,-1):_wake[i]=_wake[i-1]
		_wake[0]=Vector4(at.x,at.z,0.,skim)
	_ring.z+=dt
	var bent:=_ring.z<3.
	_patch.visible=bent
	_look.set_shader_parameter("patch",PATCH if bent else 0.)
	if bent:
		_patch.global_position=Vector3(_ring.x,sea,_ring.y)
		_look.set_shader_parameter("spot",Vector2(_ring.x,_ring.y))
		_look.set_shader_parameter("ring",_ring)
	var wakes:=_wake[TRAIL-1].z<4.
	_look.set_shader_parameter("wakes",wakes)
	if wakes:_look.set_shader_parameter("wake",_wake)
	var white:Color=Color(.2,.24,.32).lerp(Color(.95,.98,1.),g.lighting.day)*(1.-.4*g.lighting.gloom)
	_drops.set_shader_parameter("white",Vector3(white.r,white.g,white.b))
	var e:=_spray
	e.emitting=skim>.03
	if e.emitting:
		e.amount_ratio=clampf(skim,.05,1.)*[.3,.5,.75,1.][g.quality]
		e.global_basis=Basis(Vector3.UP,atan2(-_heading.x,-_heading.y))
		e.global_position=Vector3(at.x,sea+.1,at.z)
		# spread over the way she covers in one step, so the line has no gaps
		e.process_material.emission_box_extents=Vector3(.3,.05,flat_.length()/120.+.1)
		e.process_material.initial_velocity_min=2.+2.*skim
		e.process_material.initial_velocity_max=3.+5.*skim
	_lens(dt,sea)

## Again for a picture between two updates.
func look():_lens(0.,g.city.SEA)

func _lens(dt:float,sea:float):
	var cam:Camera3D=g.camera
	var eye:=cam.global_position
	var deep:=sea-eye.y
	var wet:bool=g.city.open_water(eye)
	var was:=lens_under
	lens_under=wet and deep>0.
	if was and !lens_under:drip=1.
	drip=maxf(0.,drip-dt*.55)
	g.lighting.deep=1. if lens_under else 0.
	_glass.visible=wet and deep>-.6 or drip>0.
	if !_glass.visible:return
	# the waterline runs across an imagined pane of glass half a metre wide in front of the lens
	var b:=cam.global_basis
	var tall:=.45*tan(deg_to_rad(cam.fov)*.5)
	var size:=cam.get_viewport().get_visible_rect().size
	_screen.set_shader_parameter("pane",Vector4(eye.y-sea-b.z.y*.45,b.x.y*tall*size.x/size.y,b.y.y*tall,1. if wet else 0.))
	_screen.set_shader_parameter("depth",maxf(0.,deep))
	_screen.set_shader_parameter("day",g.lighting.day*(1.-.55*g.lighting.gloom))
	_screen.set_shader_parameter("up",clampf(-b.z.y,-1.,1.))
	_screen.set_shader_parameter("aspect",size.x/size.y)
	_screen.set_shader_parameter("drip",0. if lens_under else drip)
