extends Node3D
const Model=preload("res://assets/victor.res")
const Tower=preload("res://assets/doom.res")
const GREEN:=Color("32ff80")
var skeleton:Skeleton3D
var model:Node3D
var tower:Node3D
var head:int
var hand:int
var motion:AnimationPlayer
var plates:=[]
var wires:=[]
var armor:={}
var flash_shell:MeshInstance3D
var surf:MeshInstance3D
var shield:MeshInstance3D
var district:MeshInstance3D
var outline:MeshInstance3D
var ink:=MultiMeshInstance3D.new()
var count:=0
var left:int
var rubble:=MultiMeshInstance3D.new()
var piles:={}
var height:=0.
const RADIUS:=21.
var light:=OmniLight3D.new()
var beacon:=OmniLight3D.new()
var circuit:=[] # one for each tier, so power can climb the pylon
var works:=[]   # its moving parts, tier by tier: [node, kind, tier, turn]
var steps:=[]   # a frame in plain metres inside each stretched tier
var opened:=-1.
const Brushed=preload("res://brushed_metal.gd")
const METAL:=1<<16  # the pylon's own layer: only it takes the probe's picture, and it is not in that picture
const GROUND:=1<<15 # roads, bay and pavements, for the probe
const FRESH:=6.     # seconds between two pictures of the city
var probe:ReflectionProbe
var probe_due:=0.
var turning:=0.
var gate:=MeshInstance3D.new()
var portal_light:=ShaderMaterial.new()

func build(parent:Node3D,stone:Mesh):
	gate.mesh=QuadMesh.new()
	gate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal_light.shader=preload("res://doom_gate.gdshader")
	gate.material_override=portal_light
	gate.visible=false
	parent.add_child(gate)
	body()
	tower=Tower.instantiate()
	parent.add_child(tower)
	for i in 6:plates.append(tower.get_node("Slab"+str(i)))
	for part in model.find_children("*","MeshInstance3D",true,false):
		var material:StandardMaterial3D=part.mesh.surface_get_material(0)
		if material.resource_name in ["material_5","material_9","material_10","material_8","material_4"]:
			var heated:StandardMaterial3D=material.duplicate()
			heated.emission_enabled=true
			heated.emission_texture=material.albedo_texture
			heated.emission=Color(1.,.014,.004)
			armor[part]=heated
	for part in tower.find_children("*","MeshInstance3D",true,false):
		if part.mesh.surface_get_material(0).resource_name=="Arc":
			part.material_override=null
			wires.append(part)
	flash_shell=field(parent,SphereMesh.new(),GREEN,1.)
	flash_shell.material_override.set_shader_parameter("nova",true)
	# Separate from the small splash patch that follows the player.
	var surface:=PlaneMesh.new()
	surface.size=Vector2(1440.,1440.)
	surface.subdivide_width=191
	surface.subdivide_depth=191
	var foam:=ShaderMaterial.new()
	foam.shader=preload("res://doom_surf.gdshader")
	# After the sea (-2), before the fire; the far crest is behind the cloud.
	foam.render_priority=-1
	surf=_prop(parent,surface,foam)
	surf.position.y=parent.get_parent().city.SEA+.35
	surf.extra_cull_margin=42.
	for i in 6:
		var lit:=StandardMaterial3D.new()
		lit.emission_enabled=true
		lit.albedo_color=Color("103326")
		lit.emission_energy_multiplier=3.
		circuit.append(lit)
	_machinery()
	Brushed.apply(tower)
	_mirror(parent)
	shield=field(parent,CylinderMesh.new(),GREEN,.12)
	district=field(parent,BoxMesh.new(),Color("ff1235"),.19)
	for part in [shield,district]:part.layers=METAL
	outline=field(parent,BoxMesh.new(),GREEN,.24)
	var sphere:=SphereMesh.new()
	sphere.radial_segments=16
	sphere.rings=8
	batch(parent,ink,sphere,560,true)
	batch(parent,rubble,stone,parent.get_parent().city.buildings.size()*20+56,false)
	light.light_color=GREEN
	light.omni_range=8.
	light.light_energy=1.5
	add_child(light)
	beacon.light_color=GREEN
	beacon.omni_range=12.
	beacon.position=Vector3.UP*5.
	tower.add_child(beacon)
	spark(0.)
	heat(0.)
	play("hover",0.)

## The man alone. The loading screen shows him without his pylon.
func body():
	var stage:Node3D=Model.instantiate()
	add_child(stage)
	model=stage.get_node("Victor")
	skeleton=model.find_child("Skeleton3D",true,false)
	head=skeleton.find_bone("Head")
	hand=skeleton.find_bone("RightHand")
	left=skeleton.find_bone("LeftHand")
	motion=stage.get_node("Motion")
	motion.add_animation_library("doom",preload("res://assets/doom_moves.res"))
	motion.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_limbs()

func _prop(parent:Node3D,mesh:Mesh,mat:Material)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=mat
	part.visible=false
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

## The city as the pylon's metal shows it.
func _mirror(parent:Node3D):
	probe=Brushed.surroundings(parent,Vector3.ONE*90.)
	for part in tower.find_children("*","MeshInstance3D",true,false):part.layers=METAL
	for part in ["Roads","Bay","Pavements"]:parent.get_parent().city.get_node(part).layers|=GROUND
	probe.reflection_mask=METAL
	probe.cull_mask=1|GROUND
	probe.intensity=1.8
	probe.max_distance=700.
	probe.mesh_lod_threshold=4.
	probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
	probe.visible=false

## One picture when the pylon appears and then one every few seconds, for the clock and for fallen houses.
func _refresh(dt:float):
	if probe.visible!=tower.visible:
		probe.visible=tower.visible
		probe_due=FRESH
	if !tower.visible:return
	probe_due-=dt
	if probe_due<0.:
		probe_due=FRESH
		probe.position.x=.01-probe.position.x # it draws anew when it has moved

func reset_props():
	count=0
	ink.multimesh.visible_instance_count=0
	outline.visible=false
	flash_shell.visible=false
	surf.visible=false

## Movement. A new clip starts at once at full strength; what is left between the old pose and the new one,
## with the speed the limbs had, dies away on a critically damped spring. Cross-fades would water down a strike.
var parts:=PackedInt32Array()
var shown:Array[Quaternion]=[]
var before:Array[Quaternion]=[]
var gap:Array[Vector3]=[]
var drift:Array[Vector3]=[]
var hips:int
var hips_shown:=Vector3.ZERO
var hips_gap:=Vector3.ZERO
var easing:=0.
var half:=.05
var tick:=1./60.
var after:="hover"
var spine:=PackedInt32Array()
var arms:=PackedInt32Array()
var aim:=Vector3.INF
var aiming:=0.
var aim_goal:=0.
var tilt:=Vector2.ZERO
var tilt_goal:=Vector2.ZERO
var flinch:=Vector2.ZERO
var flinch_speed:=Vector2.ZERO
var cape:SpringBoneSimulator3D
var ties:=[]
var chest_rest:Transform3D
var wind:=Vector3.ZERO
var gust:=0.
var stood:=Vector3.INF
var clock:=0.
const CORE:=Vector3(0.,1.48,0.)

func _limbs():
	var clip:=motion.get_animation("doom/hover")
	for i in clip.get_track_count():
		if clip.track_get_type(i)==Animation.TYPE_ROTATION_3D:parts.append(skeleton.find_bone(clip.track_get_path(i).get_subname(0)))
	for list in [shown,before]:
		list.resize(parts.size())
		list.fill(Quaternion.IDENTITY)
	gap.resize(parts.size())
	drift.resize(parts.size())
	hips=skeleton.find_bone("Hips")
	for bone in ["Spine","Spine1","Spine2","Neck"]:spine.append(skeleton.find_bone(bone))
	for bone in ["RightArm","LeftArm"]:arms.append(skeleton.find_bone(bone))
	# The cape hangs from nothing in his skeleton, so its four seams are tied to the chest here.
	chest_rest=skeleton.get_bone_global_rest(spine[2])
	skeleton.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	cape=SpringBoneSimulator3D.new()
	skeleton.add_child(cape)
	cape.setting_count=4
	for i in 4:
		var seam:int=skeleton.find_bone(["Cloak","Cloak007","Cloak014","Cloak021"][i])
		ties.append([seam,chest_rest.affine_inverse()*skeleton.get_bone_global_rest(seam)])
		cape.set_root_bone_name(i,skeleton.get_bone_name(seam))
		cape.set_end_bone_name(i,["Cloak006_end","Cloak013_end","Cloak020_end","Cloak027_end"][i])
		cape.set_center_from(i,SpringBoneSimulator3D.CENTER_FROM_NODE)
		cape.set_center_node(i,cape.get_path_to(model))
		cape.set_radius(i,.08)
		cape.set_stiffness(i,.55)
		cape.set_drag(i,.32)
		cape.set_gravity(i,.0)
		cape.set_enable_all_child_collisions(i,true)
	for limb in [["LeftUpLeg","LeftLeg",.13],["RightUpLeg","RightLeg",.13],["LeftLeg","LeftFoot",.11],["RightLeg","RightFoot",.11],["Hips","Spine2",.19],["LeftArm","LeftForeArm",.09],["RightArm","RightForeArm",.09]]:
		var bone:int=skeleton.find_bone(limb[0])
		var from:=skeleton.get_bone_global_rest(bone)
		var to:=skeleton.get_bone_global_rest(skeleton.find_bone(limb[1])).origin
		var block:=SpringBoneCollisionCapsule3D.new()
		cape.add_child(block)
		block.bone_name=limb[0]
		block.radius=limb[2]
		block.height=from.origin.distance_to(to)+limb[2]*2.
		var along:=Quaternion(Vector3.UP,(to-from.origin).normalized())
		block.position_offset=from.affine_inverse()*((from.origin+to)*.5)
		block.rotation_offset=from.basis.get_rotation_quaternion().inverse()*along
	# Whatever he does, cloth stays behind his back.
	var back:=SpringBoneCollisionPlane3D.new()
	cape.add_child(back)
	back.bone_name="Spine1"
	var at:=skeleton.get_bone_global_rest(spine[1])
	back.position_offset=at.affine_inverse()*Vector3(0.,1.35,.1)
	back.rotation_offset=at.basis.get_rotation_quaternion().inverse()*Quaternion(Vector3.UP,Vector3(0.,.0,1.))

func play(clip:String,blend:=.045,then:="hover"):
	motion.stop(true)
	motion.speed_scale=1.
	motion.play("doom/"+clip,0.)
	motion.advance(0.)
	after=then
	half=blend
	easing=blend*9.
	for i in parts.size():
		if blend<=0.:
			gap[i]=Vector3.ZERO
			drift[i]=Vector3.ZERO
			shown[i]=skeleton.get_bone_pose_rotation(parts[i])
			before[i]=shown[i]
			continue
		gap[i]=_turn(shown[i]*skeleton.get_bone_pose_rotation(parts[i]).inverse())
		drift[i]=(_turn(shown[i]*before[i].inverse())/tick).limit_length(14.)
	var at:=skeleton.get_bone_pose_position(hips)
	hips_gap=hips_shown-at if blend>0. else Vector3.ZERO
	if blend<=0.:hips_shown=at

func _turn(q:Quaternion)->Vector3:
	if q.w<0.:q=-q
	var v:=Vector3(q.x,q.y,q.z)
	var s:=v.length()
	return v*2. if s<.0001 else v*(2.*atan2(s,q.w)/s)

func pose(dt:float):
	motion.advance(dt)
	if !motion.is_playing() and after!="":play(after,.11)
	easing=maxf(0.,easing-dt)
	var y:=1.386/maxf(half,.001)
	var fade:=exp(-y*dt)
	for i in parts.size():
		var goal:=skeleton.get_bone_pose_rotation(parts[i])
		before[i]=shown[i]
		if easing>0.:
			var pull:=drift[i]+gap[i]*y
			gap[i]=(gap[i]+pull*dt)*fade
			drift[i]=(drift[i]-pull*y*dt)*fade
			var size:=gap[i].length()
			if size>.0001:goal=Quaternion(gap[i]/size,size)*goal
		shown[i]=goal
		skeleton.set_bone_pose_rotation(parts[i],goal)
	hips_gap*=exp(-dt*.693/maxf(half,.001))
	hips_shown=skeleton.get_bone_pose_position(hips)+hips_gap
	skeleton.set_bone_pose_position(hips,hips_shown)
	if dt>0.:tick=dt
	_bend(dt)
	_drape(dt)
	_refresh(dt)
	if tower.visible and opened>=1.: # the gears never stop
		turning=fposmod(turning+dt*.22,TAU)
		unfold(1.)
	light.global_position=face()+Vector3.UP*.32-model.global_basis.z*.86

## Turns a bone, and all that hangs from it, about an axis of the whole model.
func _swing(bone:int,turn:Quaternion):
	var base:=skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone,base.inverse()*turn*base*skeleton.get_bone_pose_rotation(bone))

## Points the strike: legs and hips take a third of the height difference, the waist and the arms the rest.
func _bend(dt:float):
	aiming=lerpf(aim_goal,aiming,exp(-dt*22.))
	tilt=tilt_goal+(tilt-tilt_goal)*exp(-dt*6.5)
	var spring:=-flinch*480.-flinch_speed*17.
	for i in 4:
		flinch_speed+=spring*dt*.25
		flinch+=flinch_speed*dt*.25
		spring=-flinch*480.-flinch_speed*17.
	model.basis=Basis.from_euler(Vector3(tilt.x,0.,tilt.y))
	model.position=CORE-model.basis*CORE
	var raise:=0.
	var turn:=0.
	if aiming>.002 and aim.is_finite():
		var to:=model.global_basis.inverse()*(aim-model.to_global(CORE+Vector3.UP*.44))
		var flat:=Vector2(to.x,to.z).length()
		raise=clampf(atan2(to.y,flat),-1.45,1.45)*aiming
		turn=clampf(atan2(-to.x,-to.z),-.8,.8)*aiming*smoothstep(.5,3.,flat)
	for i in 3:_swing(spine[i],Quaternion(Vector3.UP,turn*.33)*Quaternion(Vector3.RIGHT,raise*.13+flinch.x*.4)*Quaternion(Vector3.BACK,flinch.y*.4))
	_swing(spine[3],Quaternion(Vector3.RIGHT,raise*.3-flinch.x*.5))
	for bone in arms:_swing(bone,Quaternion(Vector3.RIGHT,raise*.61))
	aim_goal=0.
	tilt_goal=Vector2.ZERO

func point(at:Vector3,amount:=1.):
	aim=at
	aim_goal=amount

## Leans into his flight; velocity in the world, height the angle up to his enemy.
func lean(velocity:Vector3,height:float):
	var v:Vector3=velocity*get_parent().global_basis
	tilt_goal=Vector2(clampf(v.z/58.,-1.,.45)*.42+height*.36,clampf(-v.x/34.,-1.,1.)*.3)

func jolt(force:Vector3,strength:float):
	var v:Vector3=(force*get_parent().global_basis).normalized()*strength
	flinch_speed=(flinch_speed+Vector2(v.z,-v.x)*9.).limit_length(9.)

## Wind on the cape: the air he flies through, a slow breeze, and gusts from his own spells.
func _drape(dt:float):
	clock+=dt
	var chest:=skeleton.get_bone_global_pose(spine[2])
	for tie in ties:
		var at:Transform3D=chest*tie[1]
		skeleton.set_bone_pose_position(tie[0],at.origin)
		skeleton.set_bone_pose_rotation(tie[0],at.basis.get_rotation_quaternion())
	var here:Vector3=get_parent().global_position
	if dt<=0.:return
	var speed:Vector3=(here-stood)/dt if stood.is_finite() else Vector3.ZERO
	stood=here
	if speed.length()>240.:
		wind=Vector3.ZERO
		cape.reset()
		return
	wind=wind.lerp(-speed.limit_length(46.),1.-exp(-dt*5.))
	var back:=get_parent().global_basis.z as Vector3
	var breeze:Vector3=back*(.9+.5*sin(clock*1.7)+.3*sin(clock*3.9))+get_parent().global_basis.x*(.35*sin(clock*1.1+.6))
	# The simulator takes its force in the skeleton's own space, not the world's.
	var force:Vector3=(Vector3.DOWN*2.6+breeze+back*gust+wind*.16)*skeleton.global_basis.orthonormalized()
	# Bent over or falling, the wind may lift the cape off his back but never up past his shoulders.
	var up:=(skeleton.get_bone_global_pose(spine[3]).origin-skeleton.get_bone_global_pose(hips).origin).normalized()
	cape.external_force=force-up*maxf(0.,force.dot(up)+1.2)
	gust*=exp(-dt*3.6)
	skeleton.advance(dt)

## The middle of his breastplate, whichever way he is bent.
func chest()->Vector3:return skeleton.to_global(skeleton.get_bone_global_pose(spine[2]).origin)
func palm()->Vector3:return skeleton.to_global(skeleton.get_bone_global_pose(hand)*Vector3(-.028,-.08,-.025))
func face()->Vector3:return skeleton.to_global(skeleton.get_bone_global_pose(head)*Vector3(0.,.09,-.19))
func spark(value:float):
	for lit in circuit:lit.emission=GREEN*value
	beacon.light_energy=value*4.
	beacon.light_color=GREEN

## Stolen power climbs from tier to tier: red as it comes in, green once the pylon has made it its own.
func fill(level:float,t:float):
	for i in 6:
		var u:=clampf(level*7.-i,0.,1.)
		var own:=smoothstep(0.,1.,clampf(level*7.-i-1.1,0.,1.))
		circuit[i].emission=GREEN*(.55+.25*sin(t*9.+i))*(1.-u)+Color(1.,.03,.12).lerp(GREEN,own)*u*(2.6+1.2*sin(t*23.-i*1.3))
	beacon.light_color=Color(1.,.05,.14).lerp(GREEN,level)
	beacon.light_energy=5.+7.*level

const TIER:=35.8 # metres the parts were made for
## Shutters over every tier, gears between them, six legs with piles at the foot and a crown around the spire.
func _machinery():
	var set_:Node3D=preload("res://assets/doom_parts.res").instantiate()
	var paint:={}
	for part in tower.find_children("*","MeshInstance3D",true,false):paint[part.mesh.surface_get_material(0).resource_name]=part.mesh.surface_get_material(0)
	for i in 6:
		var plain:=Node3D.new()
		plates[i].add_child(plain)
		steps.append(plain)
	var add:=func(kind:String,tier:int,turn:float,under:Node3D=null):
		var node:=MeshInstance3D.new()
		node.mesh=set_.get_node(kind).mesh
		for i in node.mesh.get_surface_count():
			var name_:String=node.mesh.surface_get_name(i)
			node.set_surface_override_material(i,circuit[tier] if name_=="Arc" else paint[name_])
		(under if under else steps[tier]).add_child(node)
		works.append([node,kind,tier,turn])
		return node
	for i in range(1,6):
		for k in 4:add.call("Vane",i,k*PI*.5+(i%2)*PI*.25)
	for i in 5:add.call("Gear",i,i*.4)
	for k in 6:
		var leg:Node3D=add.call("Leg",0,k*TAU/6.)
		var stake:Node3D=add.call("Stake",0,k,leg)
		add.call("Pile",0,k,stake)
	for k in 4:add.call("Prong",5,k*PI*.5+PI*.25)
	set_.free()

static func _snap(u:float)->float: # out fast, a little too far, and home with a clunk
	u=clampf(u,0.,1.)
	return 1.-pow(1.-u,3.)*cos(u*7.5)

const FEET:=.34 # when the piles strike, as a share of the whole
## 0 folded for the way up, 1 open and standing. Feet first, then tier after tier to the crown.
func unfold(u:float):
	if is_equal_approx(u,opened) and u<1.:return
	opened=u
	for w in works:
		var node:Node3D=w[0]
		match w[1]:
			"Leg":
				var v:=clampf((u-.02-.012*fmod(w[3]*3.,2.))/.2,0.,1.)
				var fold:=lerpf(-PI*.5,.8,v*v*(1.+.12*sin(v*PI)))
				var at:=Basis(Vector3.UP,w[3])
				node.transform=Transform3D(at*Basis(Vector3.RIGHT,fold),at*Vector3(0.,11.6,12.9))
			"Stake": # stays upright whatever the leg does
				var v:=clampf((u-.02-.012*fmod(w[3]*TAU/6.*3.,2.))/.2,0.,1.)
				var fold:=lerpf(-PI*.5,.8,v*v*(1.+.12*sin(v*PI)))
				node.transform=Transform3D(Basis(Vector3.RIGHT,-fold*smoothstep(.1,.8,v)),Vector3(0.,-.3,11.))
			"Pile":
				var v:=clampf((u-.24-.02*w[3]/6.)/(FEET-.25),0.,1.)
				node.position=Vector3.UP*(4.-5.6*v*v*v)
			"Vane":
				var begin:float=FEET+.02+.085*w[2]
				var out:=_snap((u-begin)/.2)
				var lean_:=_snap((u-begin-.1)/.2)
				var at:=Basis(Vector3.UP,w[3])
				node.transform=Transform3D(at,at*Vector3(0.,6.3-.9*lean_,5.4*out))*Transform3D(Basis(Vector3.RIGHT,.1*lean_),Vector3.ZERO)
			"Gear":
				var begin:float=FEET+.05+.085*w[2]
				node.position=Vector3.UP*33.
				node.rotation.y=w[3]+(1. if w[2]%2 else -1.)*(_snap((u-begin)/.24)*PI/3.+turning)
			"Prong":
				var v:=_snap((u-.8)/.2)
				var at:=Basis(Vector3.UP,w[3])
				node.transform=Transform3D(at*Basis(Vector3.RIGHT,lerpf(-.03,.52,v)),at*Vector3(0.,38.5,8.8))

func heat(value:float):
	light.light_color=GREEN.lerp(Color("ff240d"),value)
	light.light_energy=1.4+value*6.
	for part in armor:
		var material:StandardMaterial3D=armor[part]
		material.emission_energy_multiplier=value*6.8
		material.albedo_color=Color.WHITE.lerp(Color(1.,.15,.065),value)
		part.material_override=material if value>.001 else null

func rebuild():
	for i in 6:
		var part:Node3D=plates[i]
		part.transform=Transform3D(Basis.IDENTITY,Vector3.UP*i*.93)
	unfold(1.)

func other()->Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(left)*Vector3(.028,-.08,-.025))

func field(parent,mesh,color,opacity)->MeshInstance3D:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://doom_field.gdshader")
	mat.set_shader_parameter("tint",color)
	mat.set_shader_parameter("opacity",opacity)
	return _prop(parent,mesh,mat)

func fit_pylon(tallest:float):
	height=tallest*1.5
	rebuild()
	var top:=0.
	for m in tower.find_children("Slab*_*","MeshInstance3D",true,false):
		var local:Transform3D=tower.global_transform.affine_inverse()*m.global_transform
		var bounds:AABB=local*m.get_aabb()
		top=maxf(top,bounds.end.y)
	tower.scale=Vector3(11.,height/top,11.)
	for plain in steps:plain.scale=Vector3(1./11.,.93/TIER,1./11.)
	var hull:CylinderMesh=shield.mesh
	hull.top_radius=RADIUS
	hull.bottom_radius=RADIUS
	hull.height=height+6.
	shield.position=Vector3.UP*(height*.5+2.)
	probe.size=Vector3(90.,height*1.3,90.)
	probe.position=Vector3.UP*height*.5
	probe.origin_offset=Vector3.DOWN*height*.28

func collapse(t:float):
	for i in plates.size():
		var block:Node3D=plates[i]
		var u:=clampf((t-.095*i)/2.85,0.,1.)
		var fall:=u*u
		block.position=Vector3(sin(i*5.)*fall*1.35,lerpf(i*.93,-.05,fall),cos(i*5.)*fall*1.35)
		block.rotation=Vector3(fall*.13,fall*i*.2,fall*.16)
		block.scale.y=1.-.94*smoothstep(.57,1.,u)

func batch(parent,node,mesh,total,flat):
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=total
	mm.visible_instance_count=0
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	if flat:mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override=mat
	parent.add_child(node)

# Fine black and lime specks around his energy. Small enough that he is always in plain sight.
func crackle(a:Vector3,b:Vector3,r:float,t:float,n:int):
	var axis:Vector3=(b-a).normalized()
	if axis.is_zero_approx():axis=Vector3.UP
	var side:=axis.cross(Vector3.UP if absf(axis.y)<.94 else Vector3.RIGHT).normalized()
	var up:=axis.cross(side)
	var mm:=ink.multimesh
	for i in mini(n,mm.instance_count-count):
		var k:=float(i/4)
		var angle:=k*2.4+sin(k+t*6.)*.45+i*.21
		var size:=(.011+.032*pow(.5+.5*sin(i*3.77+t*9.),3.))*minf(r,1.+r*.05)
		var along:=fposmod(k*.618+t*.37,1.)
		var p:=a.lerp(b,along)+(side*cos(angle)+up*sin(angle))*r*(.67+.5*sin(k*9.+t*5.))
		p+=axis*r*sin(i*4.32+t*6.)
		mm.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p))
		mm.set_instance_color(count,Color("040507") if i%4 else Color("aeff37"))
		count+=1
	mm.visible_instance_count=count

func pile(key,at:Vector3,extent:Vector2,razed:=false):
	if piles.has(key):return
	var mm:=rubble.multimesh
	var start:=mm.visible_instance_count
	var number:=42 if key==tower else 20 if razed else 7
	if start+number>mm.instance_count:return
	piles[key]=start
	for j in number:
		var a:=j*2.4+at.x
		var width:=.23 if key==tower else .39
		var size:=Vector3(extent.x*width,1.+absf(sin(a))*2.,extent.y*width)
		var point:=at+Vector3(cos(a)*extent.x*.31,.24,sin(a)*extent.y*.31)
		var spin:=Basis.from_euler(Vector3(sin(a)*.4,a,cos(a)*.34))
		var tone:=Color(.27,.24,.22).lightened(.17*absf(sin(a)))
		if razed:
			tone=Color(.05,.047,.043).lightened(.1*absf(sin(a*1.7)))
			if j>=16: # a stump of wall still stands here and there
				size=Vector3(extent.x*(.07+.08*absf(sin(a*3.))),3.+7.*pow(absf(sin(a*5.+at.z)),2.),.8)
				spin=Basis.from_euler(Vector3(.12*sin(a*2.),PI*.5*(j%2),.1*cos(a*3.)))
				point=at+Vector3(cos(a)*extent.x*.42,size.y*.4,sin(a)*extent.y*.42)
			elif j>=6: # broken blocks, out into the street
				size=Vector3(1.5+2.6*absf(sin(a*4.)),.8+2.2*absf(sin(a*7.)),1.5+2.4*absf(cos(a*3.)))
				var out:=.25+.4*absf(sin(a*11.+at.x))
				point=at+Vector3(cos(a*1.9)*extent.x*out,size.y*.3,sin(a*1.9)*extent.y*out)
		mm.set_instance_transform(start+j,Transform3D(spin.scaled_local(size),point))
		mm.set_instance_color(start+j,tone)
	mm.visible_instance_count=start+number
