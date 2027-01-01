extends SubViewportContainer
## Who waits with the player: a portrait from the waist up of Wanda in the outfit she has on, Doom or the Hulk.
## Each has a place, a light and a lens of their own. The place is one picture made in Blender (anim-redo/plates.py),
## so all a weak graphics card has to draw is the figure. The poses are packed as turns away from the rest pose
## and fit every outfit. A world of its own: nothing in the city can touch it.
const POSES:=preload("res://assets/loading_poses.res")
var lens:=26.
var spot:=.15 # how far left of the middle the figure stands, as a part of the picture's width
# tall: metres from top to bottom of the picture. drop: from the head to its middle. turn, low: where the lens stands, in degrees. edge: how strong the lamps behind are.
const CAST:={
	sue={tint=Color("3dcaff"),key=Color("fff1e0"),fill=Color("6aacf4"),haze=Color("1076bd"),tall=1.02,drop=.13,turn=-13.,low=-7.,drift=Vector3(.35,.85,.45),gain=1.1,edge=.85},
	wanda={tint=Color("ff2036"),key=Color("ffd9c2"),fill=Color("7d8fd0"),haze=Color("a03038"),tall=.78,drop=.065,turn=30.,low=-7.,drift=Vector3(.15,1.1,.5),gain=1.,edge=.55},
	doom={tint=Color("22e06c"),key=Color("dfe8f2"),fill=Color("6f8fae"),haze=Color("3f7f60"),tall=1.03,drop=.19,turn=27.,low=-10.,drift=Vector3(.1,.8,.3),gain=1.,edge=1.},
	hulk={tint=Color("ff7a2a"),key=Color("dce6f5"),fill=Color("6d86b8"),haze=Color("a06a40"),tall=2.02,drop=.33,turn=28.,low=-11.,drift=Vector3(1.4,1.5,.5),gain=1.,edge=1.}}
var who:=""
var time:=0.
var view:=SubViewport.new()
var cam:=Camera3D.new()
var unit:=Node3D.new()
var rig
var sk:Skeleton3D
var clip:Animation
var turns:=[]       # for every bone: its track or -1, its parent, its rest turn, its parent's rest turn
var middle:=Vector3.ZERO
var rim:SpotLight3D
var orb:MeshInstance3D
var glow:OmniLight3D
var shards:=[]

func show_one(name_:String,skin:int,quality:int):
	who=name_
	if who=="sue":lens=36. # wide and close, so the arm she throws out comes at the lens
	var c:Dictionary=CAST[who]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	view.own_world_3d=true
	view.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_4X][quality]
	view.scaling_3d_scale=[.6,.77,1.,1.][quality]
	add_child(view)
	view.add_child(unit)
	view.add_child(cam)
	clip=POSES.get_animation("wanda" if who=="sue" else who)
	match who:
		"wanda","sue":
			rig=preload("res://hero.gd").new()
			unit.add_child(rig)
			rig.build(skin)
			sk=rig.outfit.sk
			_magic(c)
		"doom":
			rig=preload("res://doom_rig.gd").new()
			unit.add_child(rig)
			rig.body()
			for spare in [rig.gate,rig.ink,rig.rubble,rig.beacon,rig.light]:spare.free() # they belong to the fight
			sk=rig.skeleton
			_bind((rig.model.global_transform.affine_inverse()*sk.global_transform).basis.orthonormalized())
			_polish()
		"hulk":
			rig=preload("res://gravemaw_rig.gd").new()
			unit.add_child(rig)
			sk=rig.skeleton
			rig.rage=1.
			rig.maw=.16
			_bind((rig.global_transform.affine_inverse()*sk.global_transform).basis.orthonormalized())
	for i in 90:_pose(1./30.) # cloth and hair are already hanging when the picture comes up
	middle=_head()-Vector3(0.,c.drop,0.)
	_place(c,quality)
	_lights(c,quality)
	_cinders(c)
	_frame()
	if who=="sue":
		for i in 12:_pose(1./30.) # her eyes are on the lens from the first picture

func _head()->Vector3:
	var i:int=rig.outfit.bones.head if who in ["wanda","sue"] else sk.find_bone("Head" if who=="doom" else "head.x_014")
	return sk.to_global(sk.get_bone_global_pose(i).origin)

func _magic(c:Dictionary):
	orb=MeshInstance3D.new()
	orb.mesh=SphereMesh.new()
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/force_shell.gdshader") if who=="sue" else preload("res://doom_orb.gdshader")
	mat.set_shader_parameter("noise_lut",ImageTexture.create_from_image(preload("res://assets/fx_noise.res")))
	mat.set_shader_parameter("aura",c.tint)
	mat.set_shader_parameter("power",1.2)
	if who=="sue":
		orb.mesh.radial_segments=96
		orb.mesh.rings=48
		orb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mat.set_shader_parameter("bend",2.)
		var cut:ArrayMesh=preload("res://sue_fx.gd").new()._crystal()
		for i in 9:
			var chip:=MeshInstance3D.new()
			chip.mesh=cut
			chip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var glass:=ShaderMaterial.new()
			glass.shader=preload("res://shaders/force_spike.gdshader")
			glass.set_shader_parameter("noise_lut",mat.get_shader_parameter("noise_lut"))
			glass.set_shader_parameter("aura",c.tint)
			glass.set_shader_parameter("power",1.)
			glass.set_shader_parameter("grown",1.)
			glass.set_shader_parameter("heat",.25)
			chip.material_override=glass
			view.add_child(chip)
			shards.append(chip)
	orb.material_override=mat
	view.add_child(orb)
	glow=OmniLight3D.new()
	glow.light_color=c.tint
	glow.omni_range=1.2
	view.add_child(glow)

## The armour is mirror smooth under a rough relief, and this close every bump throws a spark. Dulled on copies: the fight keeps its own.
func _polish():
	for m in rig.model.find_children("*","MeshInstance3D",true,false):
		for i in m.mesh.get_surface_count():
			var mat=m.get_active_material(i)
			if !(mat is StandardMaterial3D):continue
			mat=mat.duplicate()
			mat.normal_scale*=.55
			mat.roughness=1. # leaves it to the texture
			if mat.metallic>.1:mat.metallic=.8
			m.set_surface_override_material(i,mat)

func _place(c:Dictionary,quality:int):
	var picture:Texture2D=load("res://assets/loading/%s.webp"%who)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.BLACK
	# metal needs something to mirror: the place itself
	env.sky=Sky.new()
	env.sky.radiance_size=Sky.RADIANCE_SIZE_128
	env.sky.sky_material=PanoramaSkyMaterial.new()
	env.sky.sky_material.panorama=picture
	env.sky.sky_material.energy_multiplier=1.6
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=c.fill
	env.ambient_light_energy=.10
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_white=4.
	env.glow_enabled=quality>0
	env.glow_intensity=.35
	env.glow_hdr_threshold=1.1
	cam.environment=env
	var back:=MeshInstance3D.new()
	back.mesh=QuadMesh.new()
	back.mesh.size=Vector2(2.3333,1.)*2.*14.*tan(deg_to_rad(21.))*(2.2 if who=="sue" else 1.)
	back.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/loading_place.gdshader")
	mat.set_shader_parameter("place",picture)
	mat.set_shader_parameter("noise_lut",ImageTexture.create_from_image(preload("res://assets/fx_noise.res")))
	mat.set_shader_parameter("haze",c.haze)
	mat.set_shader_parameter("gain",c.gain)
	back.material_override=mat
	view.add_child(back)
	var out:=_way(c.turn,0.)
	# its far end, the brightest part, shows beside the figure and not behind it
	back.position=middle-_way(c.turn,c.low)*14.-out.cross(Vector3.UP)*3.6+Vector3.UP*.2
	back.basis=Basis.looking_at(-out,Vector3.UP)

## From the figure towards the lens. The figures look along -Z.
func _way(turn:float,low:float)->Vector3:
	return Vector3.FORWARD.rotated(Vector3.RIGHT,deg_to_rad(low)).rotated(Vector3.UP,-deg_to_rad(turn))

func _lamp(turn:float,high:float,far:float,tone:Color,power:float,angle:float,shade:=false)->SpotLight3D:
	var k:float=CAST[who].tall
	var l:=SpotLight3D.new()
	view.add_child(l)
	l.position=middle+_way(turn,high)*far*k
	l.look_at(middle+Vector3.UP*.12*k)
	l.light_color=tone
	l.light_energy=power*k*k
	l.spot_range=far*k*2.2
	l.spot_angle=angle
	l.spot_attenuation=.6
	l.shadow_enabled=shade
	l.shadow_blur=1.6
	return l

## Three points: a key across the face, a dim fill from the other side, and rims in the place's own colour.
func _lights(c:Dictionary,quality:int):
	_lamp(c.turn-52.,34.,2.2,c.key,2.7,34.,quality>0)
	_lamp(c.turn+48.,6.,2.4,c.fill,.55,40.)
	rim=_lamp(c.turn+152.,24.,2.,c.tint,11.*c.edge,36.,quality>1)
	_lamp(c.turn-148.,30.,2.1,c.tint.lerp(c.key,.35),6.*c.edge,36.,quality>1)

func _cinders(c:Dictionary):
	var rng:=RandomNumberGenerator.new()
	rng.seed=8
	var k:float=c.tall
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=70
	for i in 70:
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,middle-c.drift*.5+Vector3(rng.randf_range(-1.7,1.7),rng.randf_range(-.8,.5),rng.randf_range(-.3,2.2))*k))
		mm.set_instance_custom_data(i,Color(rng.randf_range(.06,.17),rng.randf(),rng.randf()*TAU,rng.randf_range(.0035,.008)*k))
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.custom_aabb=AABB(Vector3(-9.,-9.,-9.),Vector3(18.,18.,18.))
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/loading_motes.gdshader")
	mat.set_shader_parameter("tint",c.tint)
	mat.set_shader_parameter("drift",c.drift)
	node.material_override=mat
	view.add_child(node)

func _bind(fixed:Basis):
	for i in sk.get_bone_count():
		var up:=sk.get_bone_parent(i)
		turns.append([clip.find_track(NodePath(".:"+sk.get_bone_name(i)),Animation.TYPE_ROTATION_3D),up,
			(fixed*sk.get_bone_global_rest(i).basis.orthonormalized()).get_rotation_quaternion(),
			(fixed*(sk.get_bone_global_rest(up).basis.orthonormalized() if up>=0 else Basis.IDENTITY)).get_rotation_quaternion()])

func _process(dt:float):
	if who=="":return
	_pose(minf(dt,.05)) # a long wait must not throw the cloth about
	_frame()

func _pose(dt:float):
	time+=dt
	var t:=fposmod(time,clip.length)
	var hip:=clip.position_track_interpolate(0,t)
	if who=="sue":
		rig.glare=.9+.1*sin(time*1.5) # it tightens as she pushes
		rig.animate(dt,Vector3(3.*sin(time*.7),0.,-11.-4.*sin(time*.9)),true,false,0.,preload("res://sue_moves.gd").SHIELD,.5-.5*cos(time*1.5),false,false,false)
		# the shield stands between her palm and the lens, and the splinters race round it
		var palm:Vector3=rig.hand(true)
		var out:=_way(CAST[who].turn,-4.)
		orb.position=palm+out*.13
		orb.scale=Vector3(.35,.35,.15)*(1.+.02*sin(time*2.3))
		orb.basis=Basis.looking_at(-out,Vector3.UP).scaled_local(orb.scale)
		glow.position=palm+out*.1
		glow.light_energy=.22+.05*sin(time*2.3)
		for i in shards.size():
			var a:=time*(.75+.07*(i%3))+i*TAU/shards.size()
			var r:=.5+.13*(i%3)
			var lean:=Basis(out,-.5)*Basis(Vector3.UP.cross(out).normalized(),.35)
			var ring:=Basis.looking_at(-out,Vector3.UP)
			var at:=Vector3(cos(a)*r*1.5,-.06-sin(a)*r*.5,sin(a+.3)*.5)
			var ahead:=Vector3(-sin(a)*r*1.5,-cos(a)*r*.5,cos(a+.3)*.5).normalized()
			shards[i].transform=Transform3D(lean*ring*Basis.looking_at(ahead,Vector3.UP).scaled_local(Vector3.ONE*(.2+.07*(i%4))),middle+lean*ring*at)
		return
	if who=="wanda":
		_wear(hip,t,dt)
		return
	var now:Array[Quaternion]=[]
	for i in turns.size():
		var b:Array=turns[i]
		var over:Quaternion=now[b[1]] if b[1]>=0 else Quaternion.IDENTITY
		now.append(clip.rotation_track_interpolate(b[0],t) if b[0]>=0 else over)
		sk.set_bone_pose_rotation(i,((over*b[3]).inverse()*now[i]*b[2]).normalized())
	if who=="hulk":
		rig.model.position=hip
		rig.clock+=dt
		rig._expression(dt)
		# the glow under his skin is for the fight. Here the light does the work; only his eyes burn.
		for m in rig.surfaces:
			if m.material_override.get_shader_parameter("part") in [1,5]:m.set_instance_shader_parameter("gamma_state",Vector4(0.,0.,0.,rig.jaw))
	else:
		sk.set_bone_pose_position(rig.hips,sk.get_bone_rest(rig.hips).origin+(rig.model.global_transform.affine_inverse()*sk.global_transform).basis.orthonormalized().inverse()*hip)
		rig.gust=4.+1.6*sin(time*.9)+.9*sin(time*2.3)
		rig._drape(dt)

## Her own driver puts on hair, coat and fingers; the pose goes over the limbs, whichever outfit they belong to.
func _wear(hip:Vector3,t:float,dt:float):
	var o=rig.outfit
	var cuffs:Array=o.cuffs
	o.cuffs=[] # long sleeves hang from the arm, so they wait for the pose
	rig.animate(dt,Vector3(1.5*sin(time*.7),0.,-10.-3.*sin(time*.5)),true,false,0.,-1,0.,false,false,false)
	var home:Quaternion=o.orient.basis.inverse().get_rotation_quaternion()
	var pelvis:int=o.bones.pelvis
	sk.set_bone_pose_position(pelvis,sk.get_bone_global_pose(sk.get_bone_parent(pelvis)).affine_inverse()*(o.orient.affine_inverse()*(o.pos[pelvis]+hip/rig.scale.x)))
	for k in range(1,clip.get_track_count()):
		var i:int=o.bones.get(clip.track_get_path(k).get_concatenated_subnames(),-1)
		if i<0:continue
		var up:=sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(i,(up.inverse()*(home*(clip.rotation_track_interpolate(k,t)*o.qr[i]))).normalized())
	var turn:Quaternion=(o.orient.basis*sk.get_bone_global_pose(pelvis).basis).orthonormalized().get_rotation_quaternion()*o.qr[pelvis].inverse()
	for s in 2:
		var leg:Vector3=turn.inverse()*(o.point(o.anatomy[s].calf)-o.point(o.anatomy[s].thigh)).normalized()
		o.thigh_pitch[s]=clampf(atan2(-leg.z,-leg.y),-.55,1.25)
		o.thigh_roll[s]=clampf(atan2(leg.x,maxf(-leg.y,.35)),-.4,.4) # a level thigh would flip the skirt over
	o.cuffs=cuffs
	o.wind*=.3 # and her raised arm keeps the wind out of them
	o._secondary(rig,dt,Vector3.ZERO)
	var palm:Vector3=rig.to_global(o.point(o.anatomy[1].hand).lerp(o.point(o.anatomy[1].middle_01),.8))
	orb.position=palm+Vector3.UP*(.11+.01*sin(time*1.9))
	orb.scale=Vector3.ONE*(.078+.004*sin(time*2.7))
	glow.position=orb.position+Vector3.UP*.04
	glow.light_energy=1.1+.18*sin(time*7.)+.1*sin(time*11.3)

## A slow orbit about the figure, who keeps the same place in the picture whatever the shape of the window.
func _frame():
	var c:Dictionary=CAST[who]
	cam.fov=lens
	var far:float=c.tall*.5/tan(deg_to_rad(lens*.5))
	cam.look_at_from_position(middle+_way(c.turn+6.*sin(time*.16),c.low+1.2*sin(time*.11))*far*(1.+.02*sin(time*.13)),middle)
	if who=="sue":cam.rotate_object_local(Vector3.FORWARD,.13+.03*sin(time*.5))
	cam.h_offset=c.tall*spot*maxf(size.x/maxf(size.y,1.),1.)
	if who=="sue":rig.watch=cam.get_camera_transform().origin # the sideways shift moves the lens itself
	rim.light_energy=11.*c.edge*c.tall*c.tall*(1.+.07*sin(time*7.1)*sin(time*2.3))
