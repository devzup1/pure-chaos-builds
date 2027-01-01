extends Node3D
## A live scene above the playable map. The title camera has its own
## exposure, lens, weather, and light rig. It borrows the equipped skeleton.
var lens:=Camera3D.new()
var world:=Environment.new()
var vista:=preload("res://title_city.gd").new()
var blaze:=preload("res://title_fire.gd").new()
var sky:=ShaderMaterial.new()
var rock:=ShaderMaterial.new()
var rng:=RandomNumberGenerator.new()
var ledge:=Node3D.new()
var elapsed:=0.
var edge:OmniLight3D
var fill:OmniLight3D
var key:OmniLight3D
var _ratio:=0.
var _prior_sun:=true
var _active:=false
const ASPECT:=16./9.

func setup(g):
	name="Overlook"
	position=Vector3(128.,107.,218.)
	rotation.y=.412
	visible=false
	rng.seed=299414
	add_child(lens)
	lens.current=false
	lens.near=.043
	lens.far=540.
	lens.fov=43.
	lens.rotation.x=deg_to_rad(-8.)
	lens.environment=world
	world.background_mode=Environment.BG_COLOR
	world.background_color=Color("182138")
	world.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	world.tonemap_white=5.
	world.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color=Color("667594")
	world.ambient_light_energy=.24
	world.fog_enabled=true
	world.fog_density=.00139
	world.fog_light_color=Color("292c3b")
	world.fog_sky_affect=0.
	world.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	world.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	world.glow_intensity=.41
	world.glow_strength=.93
	world.glow_hdr_threshold=1.
	world.glow_hdr_scale=1.25
	world.adjustment_enabled=true
	world.adjustment_contrast=1.046
	sky.shader=preload("res://title_sky.gdshader")
	var plane:=MeshInstance3D.new()
	plane.mesh=QuadMesh.new()
	plane.mesh.size=Vector2(2,2)
	plane.material_override=sky
	plane.position=Vector3(0,0,-410.)
	plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.extra_cull_margin=10.
	add_child(plane)
	add_child(vista)
	vista.build(g.city)
	add_child(blaze)
	blaze.build(vista.fires,g.quality)
	add_child(ledge)
	rock.shader=preload("res://title_stone.gdshader")
	_rocks()
	_sparks()
	edge=_lamp(Vector3(.68,1.25,-.92),Color("ff632e"),4.6,3.4)
	fill=_lamp(Vector3(-1.,2.19,.27),Color("97b5ec"),.79,3.6)
	key=_lamp(Vector3(1.5,1.7,.58),Color("ffbb89"),1.21,3.7)
	_lamp(Vector3(.48,-.52,-.6),Color("ff4418"),.88,2.2)
	update_quality(g)

func _lamp(at:Vector3,tone:Color,strength:float,reach:float)->OmniLight3D:
	var light:=OmniLight3D.new()
	ledge.add_child(light)
	light.position=at
	light.light_color=tone
	light.omni_range=reach
	light.light_energy=strength
	light.light_specular=.53
	light.light_cull_mask=1<<4
	return light

func update_quality(g):
	world.tonemap_exposure=g.lighting.brightness
	world.adjustment_saturation=g.lighting.env.adjustment_saturation
	world.glow_enabled=g.quality>0
	sky.set_shader_parameter("simple",g.quality<=1)
	blaze.set_quality(g.quality)

func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3):
	var n:=(b-a).cross(c-a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _boulder(st:SurfaceTool,at:Vector3,size:Vector3,flat:bool):
	var sides:=rng.randi_range(7,11)
	var prev:Array[Vector3]=[]
	var drift:=Vector3(rng.randf_range(-.26,.26),0.,rng.randf_range(-.25,.25))
	var a0:=rng.randf_range(0.,6.)
	for k in 5:
		var level:Array[Vector3]=[]
		for j in sides:
			var a:=a0+(j+rng.randf_range(-.17,.17))*TAU/sides
			var r:float=[.75,.94,1.,.91,.85][k]*rng.randf_range(.86,1.1)
			var y:float=[0.,-.073,-.23,-.46,-1.][k]
			y+=rng.randf_range(-.034,.032) if k>0 else rng.randf_range(-.006,.003) if flat else .087*sin(a+at.x*7.)
			level.append(at+(Vector3(cos(a)*r,y,sin(a)*r)+drift*y)*size)
		for j in sides:
			var next:=(j+1)%sides
			if k==0:_triangle(st,at,level[next],level[j])
			else:
				_triangle(st,prev[j],prev[next],level[j])
				_triangle(st,prev[next],level[next],level[j])
		prev=level

func _rocks():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_boulder(st,Vector3.ZERO,Vector3(.8,1.14,.63),true)
	_boulder(st,Vector3(-.87,-.045,.12),Vector3(.79,1.3,.73),false)
	_boulder(st,Vector3(-.39,-.116,.44),Vector3(.76,.84,.41),false)
	for i in 47:
		var at:=Vector3(rng.randf_range(-1.77,.61),rng.randf_range(-.62,-.109),rng.randf_range(-.09,.6))
		var scale_by:=rng.randf_range(.12,.46)
		_boulder(st,at,Vector3(scale_by,scale_by*1.8,scale_by*.77),false)
	for i in 57:
		var at:=Vector3(rng.randf_range(-1.3,.51),.004,rng.randf_range(-.32,.3))
		if absf(at.x)<.32:continue
		_boulder(st,at,Vector3(.069,.11,.049)*rng.randf_range(.22,1.22),false)
	var stone:=MeshInstance3D.new()
	stone.mesh=st.commit()
	stone.material_override=rock
	ledge.add_child(stone)

func _sparks():
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://title_sparks.gdshader")
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=142
	for i in mm.instance_count:
		var p:=Vector3(rng.randf_range(-2.4,1.68),rng.randf_range(-2.42,-1.26),rng.randf_range(-5.2,-2.33))
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
		mm.set_instance_custom_data(i,Color(rng.randf_range(.09,.25),rng.randf(),rng.randf()*TAU,rng.randf_range(.004,.014)))
	var dust:=MultiMeshInstance3D.new()
	dust.multimesh=mm
	dust.material_override=mat
	dust.custom_aabb=AABB(Vector3(-4,-3,-6),Vector3(8,6,6))
	dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)

func enter(g):
	if _active:return
	_active=true
	g.dress(g.wanda_skin)
	_prior_sun=g.lighting.sun.visible
	g.lighting.sun.visible=false
	g.city.set_time(22.)
	g.city._faces.set_shader_parameter("title_burn",true)
	g.city.kit.draw(lens)
	g.rim.visible=false
	g.key_light.visible=false
	g.hero.overlook=true
	visible=true
	g.fx.eye=lens
	lens.make_current()
	update_quality(g)
	tick(g,.016)

func leave(g):
	if not _active:return
	_active=false
	g.dress(g.skin_index)
	visible=false
	g.lighting.sun.visible=_prior_sun
	g.city._faces.set_shader_parameter("title_burn",false)
	g.city.set_time(g.lighting.hour)
	g.camera.make_current()
	g.fx.eye=g.camera
	g.fx.trail=[[],[],[]]
	g.hero.overlook=false
	g.hero._settled=false
	g.hero.outfit.wind=0.
	g.hero._old_yaw=g.stance_yaw
	g.hero.rotation.y=g.stance_yaw
	g.hero.global_position=g.body.position
	g.hero.animate(.016,Vector3.ZERO,false,true,0.,-1,0.,false,false,false)

func tick(g,dt:float):
	elapsed+=dt
	var window:=get_viewport().get_visible_rect().size
	var ratio:=window.x/maxf(1.,window.y)
	if not is_equal_approx(ratio,_ratio):
		_ratio=ratio
		lens.fov=rad_to_deg(2.*atan(tan(deg_to_rad(21.5))*maxf(1.,ASPECT/ratio)))
		ledge.position=Vector3(-1.195,-1.298,-2.975)
		sky.set_shader_parameter("aspect",ratio)
	var breath:=sin(elapsed*.42)
	lens.position=Vector3(.029*sin(elapsed*.2),.009*breath,.026*cos(elapsed*.25))
	edge.light_energy=4.39+.39*sin(elapsed*2.7)+.12*sin(elapsed*5.1)
	key.light_energy=1.05+.095*cos(elapsed*1.8)
	g.hero.global_position=ledge.global_position
	g.hero.rotation.y=rotation.y-1.48
	g.hero.title_pose(dt)
	_flame(g,dt)

# Chaos magic burning over the near palm, lit onto her face, with a faint echo in the far hand.
func _flame(g,dt:float):
	var fx=g.fx
	fx.start(dt)
	var palm:Vector3=g.hero.hand(false)
	var at:=palm+Vector3.UP*(.115+.012*sin(elapsed*1.9))
	var beat:=.5+.5*sin(elapsed*1.35)
	fx.orb("title",at,.033+.005*beat,1,fx.CRIMSON,.8)
	fx.flash(at,.3+.04*beat,fx.CRIMSON,.42)
	for i in 5:
		var pts:=PackedVector3Array()
		var turn:=1. if i%2 else -1.
		for j in 10:
			var u:=j/9.
			var w:=elapsed*(2.1+.25*i)*turn-u*4.6*turn+i*TAU/5.
			var r:=.052+.075*sin(PI*pow(u,.8))
			pts.append(at+Vector3(cos(w)*r,sin(w*.7+i)*.05+u*u*(.12+.035*i),sin(w)*r)+global_basis*Vector3(-.1*u*u,0.,0.))
		fx.ribbon(pts,.03,fx.CRIMSON if i<3 else fx.LILAC.lerp(fx.CRIMSON,.7),.62,i<2)
	var facing:=(lens.global_position-at).normalized()+Vector3(sin(elapsed*.6),.5,cos(elapsed*.6))*.5
	fx.ring(at,.135+.006*beat,facing,.0011,fx.GOLD.lerp(fx.CRIMSON,.5),.34,true)
	if randf()<dt*22.:fx.mote(at,Vector3(randfn(0.,.12),randf_range(.16,.5),randfn(0.,.12)),randf_range(.018,.05),1.1,fx.GOLD if randf()<.3 else fx.CRIMSON)
	var far:Vector3=g.hero.hand(true)
	for i in 2:
		var pts:=PackedVector3Array()
		for j in 7:
			var u:=j/6.
			var w:=elapsed*(2.4+i)-u*4.+i*PI
			pts.append(far+Vector3(cos(w),.6*sin(w*.8)+u*.8,sin(w))*.075*(.6+u))
		fx.ribbon(pts,.02,fx.CRIMSON,.5)
	fx.light(at,.3+.08*beat,1.5)
	fx.finish()
