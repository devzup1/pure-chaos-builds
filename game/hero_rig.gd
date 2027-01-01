extends RefCounted
## Puts the pose of hero_motion.gd on the skeleton of the chosen costume.
## All data are cached per costume, including bind rotations and secondary chains.
const Motion=preload("res://hero_motion.gd")
var _blend_rest:=0.
var actor:Node3D
var sk:Skeleton3D
var index=-1
var bones={}
var qr= []
var pre=[]
var pos=[]
var anatomy=[]
var flowing=[]
var cuffs=[]
var skin_materials=[]
var palms=[Vector3.ZERO,Vector3.ZERO]
var shoulders=[Vector3(-.2,1.4,0),Vector3(.2,1.4,0)]
var wind=0.
var slip=0.
var bob=0.
var yaw_drag=0.
var rests=[]
var facial=[]
var eye_pairs=[]
## A fierce face, for those with a full face rig. Millimetres outward, up and forward; then degrees of roll.
const FIERCE:={brow=[-4.,-8.,2.5,-15.],brow_02=[-2.5,-4.5,1.,-13.],brow_03=[0.,2.5,0.,-8.],center_brow=[0.,-7.,2.,0.],
	eye_blink=[0.,-1.7,0.,-7.],eye_lower=[0.,2.,0.,0.],upper_cheek=[0.,2.6,1.2,0.],cheek=[1.6,1.6,1.,0.],nose=[1.8,2.4,0.,0.],
	lip_upper_side=[.4,-.3,-.5,0.],upper_lip=[0.,-.5,-.6,0.],lip_corner=[1.4,-1.8,-.8,0.],lip_lower_corner=[1.4,-1.8,-.8,0.],
	lip_lower_side=[.4,.3,-.4,0.],lower_lip=[0.,.7,-.5,0.]}
var fierce=[]
var orient=Transform3D.IDENTITY
var thigh_pitch=[0.,0.]
var thigh_roll=[0.,0.]
var last_surge=-1.
var last_spell=-1.
var pulse=0.
var settle:=0.
var hair_sim:SpringBoneSimulator3D
var hair_space:Node3D
var hair_guard:HairGuard

func fit(driver:Node3D,which:int)->bool:
	var src="res://skins/%s.glb"%which
	if !ResourceLoader.exists(src):return false
	var scene=load(src)
	if !scene:return false
	actor=scene.instantiate()
	driver.add_child(actor)
	actor.rotate_y(PI)
	var list=actor.find_children("*","Skeleton3D")
	if !list:
		actor.queue_free()
		return false
	sk=list[0]
	index=which
	orient=driver.global_transform.affine_inverse()*sk.global_transform
	orient.basis=orient.basis.orthonormalized()
	sk.reset_bone_poses()
	for i in sk.get_bone_count():
		var name=sk.get_bone_name(i).rsplit("_",false,1)[0].to_lower()
		bones[name]=i
		var world=orient*sk.get_bone_global_rest(i)
		qr.append(world.basis.orthonormalized().get_rotation_quaternion())
		pos.append(world.origin)
		rests.append(sk.get_bone_rest(i).origin)
	for i in sk.get_bone_count():
		var parent=sk.get_bone_parent(i)
		pre.append(qr[parent].inverse() if parent>=0 else orient.basis.get_rotation_quaternion().inverse())
	for key in ["pelvis","spine_01","spine_05","head","upperarm_l","hand_r","thigh_r","foot_l","calf_l"]:
		if !bones.has(key):
			push_warning("Missing joint "+key+" in "+src)
			actor.queue_free()
			return false
	for suffix in ["_l","_r"]:
		var data={}
		for role in ["clavicle","upperarm","lowerarm","hand","thigh","calf","foot","ball","index_01","middle_01","pinky_01","thumb_01"]:
			data[role]=bones[role+suffix]
		# how this body stands at rest, against the rest of the clips: limbs straight down, elbows and
		# knees hinged square to the front, toes ahead. The same frames as in anim/kit.py
		var arm_a:Vector3=pos[data.lowerarm]-pos[data.upperarm]
		var arm_b:Vector3=pos[data.hand]-pos[data.lowerarm]
		var hinge:=arm_a.cross(arm_b)
		if hinge.length()<.02*arm_a.length()*arm_b.length():hinge=Vector3.RIGHT
		data.upper_bind=_square(hinge,arm_a)
		data.lower_bind=_square(hinge,arm_b)
		var toe:Vector3=pos[data.ball]-pos[data.foot]
		var out:=atan2(-toe.x,-toe.z)
		data.thigh_bind=_square(Vector3.RIGHT.rotated(Vector3.UP,out),pos[data.calf]-pos[data.thigh])
		data.calf_bind=_square(Vector3.RIGHT.rotated(Vector3.UP,out),pos[data.foot]-pos[data.calf])
		data.foot_bind=Quaternion(Vector3.UP,-out)
		# Gameplay clips use a straight-down reference for each limb.
		data.upper_game=Quaternion((pos[data.lowerarm]-pos[data.upperarm]).normalized(),Vector3.DOWN)
		data.lower_game=Quaternion((pos[data.hand]-pos[data.lowerarm]).normalized(),Vector3.DOWN)
		data.thigh_game=Quaternion((pos[data.calf]-pos[data.thigh]).normalized(),Vector3.DOWN)
		data.calf_game=Quaternion((pos[data.foot]-pos[data.calf]).normalized(),Vector3.DOWN)
		data.clench=(pos[data.pinky_01]-pos[data.index_01]).normalized() * (1. if suffix=="_l" else -1.)
		data.middle=(pos[data.middle_01]-pos[data.hand]).normalized()
		data.normal=data.clench.cross(data.middle).normalized()
		var facing:Vector3=data.normal
		data.palm=Basis(data.middle,facing,(data.middle as Vector3).cross(facing)).get_rotation_quaternion()
		data.fore=(pos[data.hand]-pos[data.lowerarm]).normalized()
		data.twist=[bones.get("lowerarm_twist_01"+suffix,-1),bones.get("lowerarm_twist_02"+suffix,-1),bones.get("lowerarm_twist_03"+suffix,-1)]
		data.fingers=[]
		for digit in ["index","middle","ring","pinky","thumb"]:
			var phalanx=[]
			for link in ["_01","_02","_03"]:
				phalanx.append(bones[digit+link+suffix])
			data.fingers.append(phalanx)
		var palm:Vector3=(data.clench as Vector3).cross(data.middle).normalized()
		data.thumb=(pos[data.fingers[4][2]]-pos[data.fingers[4][0]]).normalized().cross((data.middle*.3+palm*.8).normalized()).normalized()
		anatomy.append(data)
	_setup_chains()
	_setup_hair()
	_prepare_materials()
	return true

func _square(hinge:Vector3,along:Vector3)->Quaternion:
	var y:=-along.normalized()
	var x:=(hinge-y*hinge.dot(y)).normalized()
	return Basis(x,y,x.cross(y)).get_rotation_quaternion().inverse()

func _prepare_materials():
	for mesh in actor.find_children("*","MeshInstance3D"):
		mesh.extra_cull_margin=2.3
		mesh.lod_bias=3.0
		mesh.layers|=1<<4 # the room lamp in main.gd lights only this layer
		for idx in mesh.mesh.get_surface_count():
			var original=mesh.get_active_material(idx)
			if not original is StandardMaterial3D:continue
			var mat:StandardMaterial3D=original.duplicate()
			var n=original.resource_name.to_lower()
			var hair=n.contains("hair")
			var skin=n.contains("head") or n.contains("body")
			var eyes=n.contains("eyes")
			# These exported billboards expect the original authoring shader,
			# with no usable opacity in the PBR pass. The game supplies new FX.
			if n.contains("rim_herodetails") or n.contains("_fire_") or (index==5 and n.ends_with("equip_04")):
				mesh.visible=false
				continue
			if not mat.albedo_color.a>0.001:
				mesh.visible=false
				continue
			if mat.albedo_texture and (hair or mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED):
				var shader=ShaderMaterial.new()
				shader.shader=preload("res://hero_surface.gdshader")
				var kind=0
				if n.ends_with("body"):kind=1
				elif hair:kind=2
				elif n.ends_with("head"):kind=3
				elif eyes:kind=4
				elif n.ends_with("gem"):kind=5
				shader.set_shader_parameter("kind",kind)
				shader.set_shader_parameter("polar",index>=9)
				shader.set_shader_parameter("pigment",mat.albedo_texture)
				shader.set_shader_parameter("fabric_tint",mat.albedo_color)
				shader.set_shader_parameter("dedicated_iris",eyes and n.ends_with("eyes_01") and index!=7)
				if mat.normal_texture and mat.normal_enabled:
					shader.set_shader_parameter("bump",mat.normal_texture)
					shader.set_shader_parameter("bump_strength",.42 if skin or hair else .74)
				if hair and mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
					shader.set_shader_parameter("threshold",.30)
				if eyes:mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mesh.set_surface_override_material(idx,shader)
				skin_materials.append(shader)
				continue
			if hair:
				if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
					mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.alpha_scissor_threshold=.27
				mat.roughness=.66
			if eyes:
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if skin or hair:
				mat.metallic=0.
				mat.metallic_specular=.27 if skin else .34
				mat.roughness=maxf(mat.roughness,.61)
			else:
				mat.metallic=clampf(mat.metallic,0.,.48)
				mat.roughness=maxf(mat.roughness,.34)
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if mat.albedo_texture and not mat.emission_enabled:
				mat.emission_enabled=true
				mat.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission_texture=mat.albedo_texture
				mat.emission=Color.WHITE
				mat.emission_energy_multiplier=.139 if skin else .065
			mesh.set_surface_override_material(idx,mat)

func _setup_chains():
	# Classify original joints without altering the hierarchy. Only deformable
	# cloth/hair controls are driven, never the helper tips or physics anchors.
	var levels={}
	for i in sk.get_bone_count():
		var n=sk.get_bone_name(i).to_lower()
		if "_end_" in n or "_root_" in n:continue
		if "sleeve_300_" in n:
			var parent=sk.get_bone_parent(i)
			var level=levels.get(parent,-1)+1
			levels[i]=level
			var child_bones=sk.get_bone_children(i)
			if level<=9 and not child_bones.is_empty():
				var rest_dir=(pos[child_bones[0]]-pos[i]).normalized()
				cuffs.append([i,parent,level,rest_dir,signf(pos[i].x)])
			continue
		var hair="hair" in n and not "facial" in n
		var cloth=("skirt" in n or "hem_" in n or "ribbon" in n or "cloth" in n or "sleeve" in n or (index==1 and ("equipa" in n or "equipb" in n)))
		if hair or cloth:
			var level=levels.get(sk.get_bone_parent(i),-1)+1
			levels[i]=level
			var offset:Vector3=pos[i]
			var seed=offset.x*8.+offset.z*2.
			flowing.append([i,hair,level,seed,offset])
		if "eye_blink_" in n and (n.begins_with("l_") or n.begins_with("r_")):
			facial.append([i,.007])
		elif "eye_lower_" in n and (n.begins_with("l_") or n.begins_with("r_")):
			facial.append([i,-.002])
		elif "eyeliduppera_" in n:facial.append([i,.006])
		elif "eyelidlowera_" in n:facial.append([i,-.002])
		if index>=9:
			var part:String=n.substr(0,n.rfind("_"))
			var side:=-1. if part.begins_with("l_") else (1. if part.begins_with("r_") else 0.)
			if side!=0.:part=part.substr(2)
			if FIERCE.has(part) and !(part=="nose" and side==0.):
				var f:Array=FIERCE[part]
				fierce.append([i,Vector3(f[0]*side,f[1],-f[2])*.001,Quaternion(Vector3.FORWARD,deg_to_rad(f[3]*side))])
		if n.begins_with("l_eye_ball_") or n.begins_with("r_eye_ball_") or "facial_l_eye_" in n or "facial_r_eye_" in n:eye_pairs.append(i)

## Godot 4.7.2 misplaces a hair collider once its wearer is both turned and away from the world's
## origin, and the hair then stands straight out. This runs just before the springs and puts every
## collider where that error lands it in the right place. checks/hair.gd fails when it is no longer needed.
class HairGuard extends SkeletonModifier3D:
	var space:Node3D
	var parts=[] # collider, bone it sits on, bone it turns with, its own turn and offset
	func _process_modification():
		var sk:=get_skeleton()
		var body:=sk.global_transform
		var slip:=body.affine_inverse()*space.global_transform*body*space.global_transform.affine_inverse()*body
		for p in parts:
			var turn:Basis=sk.get_bone_global_pose(p[2]).basis.orthonormalized()*p[3]
			p[0].global_transform=slip*Transform3D(turn,sk.get_bone_global_pose(p[1]).origin+turn*p[4])

## Every strand hangs from the posed skull on springs. The pose supplies the hairstyle; the
## engine's solver adds weight, drift and the lag of a turning head.
func _setup_hair():
	var strands={}
	var kids={}
	for link in flowing:
		if link[1]:strands[link[0]]=true
	for j in strands:
		var parent=sk.get_bone_parent(j)
		kids[parent]=kids.get(parent,0)+1
	hair_space=Node3D.new()
	hair_space.top_level=true
	actor.add_child(hair_space)
	hair_sim=SpringBoneSimulator3D.new()
	sk.modifier_callback_mode_process=Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	hair_guard=HairGuard.new()
	hair_guard.space=hair_space
	sk.add_child(hair_guard)
	sk.add_child(hair_sim)
	for tip in strands:
		if kids.has(tip):continue
		var start=tip
		var steps=1
		while strands.has(sk.get_bone_parent(start)) and kids[sk.get_bone_parent(start)]==1:
			start=sk.get_bone_parent(start)
			steps+=1
		var i=hair_sim.setting_count
		hair_sim.setting_count=i+1
		hair_sim.set_root_bone(i,start)
		hair_sim.set_end_bone(i,tip)
		hair_sim.set_extend_end_bone(i,true)
		hair_sim.set_end_bone_length(i,.09)
		# Follow the body but not its turning, so a spin or a glance still sweeps the hair.
		hair_sim.set_center_from(i,SpringBoneSimulator3D.CENTER_FROM_NODE)
		hair_sim.set_center_node(i,hair_sim.get_path_to(hair_space))
		# Short fringe stays groomed. Long locks are looser, each by its own amount.
		var long=smoothstep(2.,6.,float(steps))
		var own=.5+.5*sin(i*2.4)
		hair_sim.set_stiffness(i,lerpf(3.2,1.02,long)+.22*own)
		hair_sim.set_drag(i,lerpf(.5,.27,long)+.07*own)
		hair_sim.set_gravity(i,lerpf(.1,.42,long)*(1.9 if index==8 else 1.))
		hair_sim.set_radius(i,.012)
	for part in [["head",.082,Vector3(0.,.06,0.)],["spine_05",.105,Vector3.ZERO]]:
		var ball=SpringBoneCollisionSphere3D.new()
		hair_sim.add_child(ball)
		ball.radius=part[1]
		var bone:int=bones[part[0]]
		hair_guard.parts.append([ball,bone,bone,Basis(),sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()*part[2]])
	# Locks that hang down her back may not come round in front of her shoulders and stay there.
	# The wall faces the way her chest does but travels with the head: roots left far in front of it
	# would pull every lock out straight.
	var skull=sk.get_bone_global_rest(bones.head).origin
	var back:Vector3=orient.basis.inverse()*Vector3.BACK
	var wall=SpringBoneCollisionPlane3D.new()
	hair_sim.add_child(wall)
	hair_guard.parts.append([wall,bones.head,bones.spine_05,Basis(Quaternion(Vector3.UP,(sk.get_bone_global_rest(bones.spine_05).basis.orthonormalized().inverse()*back).normalized())),Vector3(0,-.05,0)])
	for i in hair_sim.setting_count:
		var front:=0.
		for k in hair_sim.get_joint_count(i):
			front=minf(front,(sk.get_bone_global_rest(hair_sim.get_joint_bone(i,k)).origin-skull).dot(back)+.03)
		if front<0.:
			hair_sim.set_exclude_collision_count(i,1)
			hair_sim.set_exclude_collision_path(i,0,hair_sim.get_path_to(wall))

func _blow(d,velocity:Vector3):
	# The hair also rides along with most of the head's own travel: a fast crouch lifts it, but no
	# longer throws it over her face.
	hair_space.global_position=d.global_transform*((point(bones.head)-pos[bones.head])*.72)
	var time=d.clock_s
	# Air moving past her, eased off at speed so boosted flight never pulls the hair ruler-straight.
	var air:Vector3=d.global_basis.orthonormalized()*-velocity
	air*=.046/(1.+air.length()*.026)
	var gust=Vector3(sin(time*.83)+.5*sin(time*2.17),.5*sin(time*1.31+.7),cos(time*.71)+.5*sin(time*1.87))
	air+=gust*(.05+.16*air.length())
	air.y+=.3*pulse+(.52+.18*sin(time*1.9))*d.explode*(1.-.6*d.lift)
	hair_sim.external_force=air

func _spin(j:int,delta:Quaternion):
	var rot:Quaternion=(pre[j]*delta*qr[j]).normalized()
	if _blend_rest>0.:rot=sk.get_bone_pose_rotation(j).slerp(rot,_blend_rest)
	sk.set_bone_pose_rotation(j,rot)

func _move(j:int,delta:Vector3):
	sk.set_bone_pose_position(j,rests[j]+pre[j]*delta)

func point(j:int)->Vector3:
	return orient*sk.get_bone_global_pose(j).origin

## Everything below works with turns in the hero's own space.
func _arm(d,i:int,pose:Dictionary,chest:Quaternion,mocap:float):
	var side=2*i-1
	var a=d.arms[i]
	var at:int=Motion.ARM[i]
	# an aiming arm holds its line while the chest rocks with the stride
	var frame:Quaternion=chest.slerp(Quaternion.IDENTITY,d.aimed if i==1 and d.steady==0. else d.steady)
	var upper:Quaternion=(frame*a[0].quaternion).slerp(d.motion.q[at+1],mocap)
	var lower:Quaternion=(frame*a[0].quaternion*a[1].quaternion).slerp(d.motion.q[at+2],mocap)
	var hand:Quaternion=(frame*a[0].quaternion*a[1].quaternion*a[2].quaternion).slerp(d.motion.q[at+3],mocap)
	var arm_dir:Vector3=chest.inverse()*(upper*Vector3.DOWN)
	var clavicle:Quaternion=(chest*Quaternion.from_euler(Vector3(.0,-arm_dir.z*.21*side,.17*side*(.5+arm_dir.y)))).slerp(d.motion.q[at],mocap*.8)
	upper*=pose.upper_game
	lower*=pose.lower_game
	hand*=pose.lower_game
	var roll:=Quaternion.IDENTITY
	if d.palm_w[i]>.001:
		# The hand faces where the move wants it. Half of that turn belongs to the forearm, or the wrist would wring.
		hand=hand.slerp(frame*d.palm[i]*pose.palm.inverse(),d.palm_w[i])
		var bend:Quaternion=lower.inverse()*hand
		if bend.w<0.:bend=-bend
		var along:Vector3=pose.fore*Vector3(bend.x,bend.y,bend.z).dot(pose.fore)
		roll=Quaternion(along.x,along.y,along.z,bend.w).normalized()
		lower*=Quaternion.IDENTITY.slerp(roll,.35)
		roll=Quaternion.IDENTITY.slerp(roll,.65)
	_spin(pose.clavicle,chest.inverse()*clavicle)
	_spin(pose.upperarm,clavicle.inverse()*upper)
	_spin(pose.lowerarm,upper.inverse()*lower)
	_spin(pose.hand,lower.inverse()*hand)
	if index>=9:
		for k in 3: # from the wrist up to the elbow
			if pose.twist[k]>=0:_spin(pose.twist[k],Quaternion.IDENTITY.slerp(roll,[.8,.5,.2][k]))
	var curl=a[3].quaternion.get_angle()
	var open:float=d.reach[i]
	for k in 5:
		var finger=pose.fingers[k]
		# Lead with the index finger and let the little finger lift; a slow ripple follows across.
		var amt=curl*[.62,.98,1.16,.84,1.][k]+(.035+.085*open)*sin(d.clock_s*(2.3+3.4*open)-.85*k+side)
		var offset=(k-1.5)*.075*(1.+.7*open)
		var spread=Quaternion(pose.normal,offset*side)
		if k==4 and index>=9 and curl>.4:
			for link in 3:_spin(finger[link],Quaternion(pose.thumb,curl*[.31,.59,.70][link]))
			continue
		if k==4:
			_spin(finger[0],Quaternion(pose.middle,-.19*side*(1.-amt)))
			_spin(finger[1],Quaternion(pose.normal,.22*side*amt))
			_spin(finger[2],Quaternion.IDENTITY)
			continue
		if index>=9: # her fists close all the way
			var shut:=lerpf(amt,curl,smoothstep(.5,1.,curl))
			_spin(finger[0],Quaternion.IDENTITY.slerp(spread,1.-curl*.8)*Quaternion(pose.clench,1.25*shut))
			_spin(finger[1],Quaternion(pose.clench,1.6*shut))
			_spin(finger[2],Quaternion(pose.clench,1.05*shut))
			continue
		_spin(finger[0],spread*Quaternion(pose.clench,.4*amt))
		_spin(finger[1],Quaternion(pose.clench,.6*amt))
		_spin(finger[2],Quaternion(pose.clench,.41*amt))

func _leg(d,i:int,pose:Dictionary,pelvis:Quaternion,mocap:float):
	var legs=d.legs[i]
	var at:int=Motion.LEG[i]
	var thigh:Quaternion=(d.root.quaternion*legs[0].quaternion).slerp(d.motion.q[at],mocap)
	var calf:Quaternion=(d.root.quaternion*legs[0].quaternion*legs[1].quaternion).slerp(d.motion.q[at+1],mocap)
	var point_toe=Quaternion(Vector3.RIGHT,.69*maxf(d.air,d.lift))
	var foot:Quaternion=(d.root.quaternion*legs[0].quaternion*legs[1].quaternion*legs[2].quaternion*point_toe).slerp(d.motion.q[at+2],mocap)
	var leg_axis:Vector3=pelvis.inverse()*(thigh*Vector3.DOWN)
	thigh_pitch[i]=atan2(-leg_axis.z,-leg_axis.y)
	thigh_roll[i]=atan2(leg_axis.x,-leg_axis.y)
	thigh*=pose.thigh_game
	calf*=pose.calf_game
	_spin(pose.thigh,pelvis.inverse()*thigh)
	_spin(pose.calf,thigh.inverse()*calf)
	_spin(pose.foot,calf.inverse()*foot)
	_spin(pose.ball,Quaternion.IDENTITY.slerp(foot.inverse()*d.motion.q[at+3],mocap*.8))

func _rest_arm(d,i:int,pose:Dictionary,chest:Quaternion):
	var side=2*i-1
	var at:int=Motion.ARM[i]
	var clavicle:Quaternion=d.rest_pose.q[at]
	var upper:Quaternion=d.rest_pose.q[at+1]*pose.upper_bind
	var lower:Quaternion=d.rest_pose.q[at+2]*pose.lower_bind
	var hand:Quaternion=d.rest_pose.q[at+3]*pose.lower_bind
	_spin(pose.clavicle,chest.inverse()*clavicle)
	_spin(pose.upperarm,clavicle.inverse()*upper)
	_spin(pose.lowerarm,upper.inverse()*lower)
	_spin(pose.hand,lower.inverse()*hand)
	var grip:Vector4=d.rest_pose.grip[i] # fingers, index, thumb, spread
	for k in 5:
		var finger=pose.fingers[k]
		if k==4:
			for link in 3:_spin(finger[link],Quaternion(pose.thumb,grip.z*[.31,.59,.70][link]))
			continue
		var amt:=grip.y if k==0 else grip.x
		_spin(finger[0],Quaternion(pose.normal,(k-1.4)*.157*grip.w*side)*Quaternion(pose.clench,1.26*amt))
		_spin(finger[1],Quaternion(pose.clench,1.54*amt))
		_spin(finger[2],Quaternion(pose.clench,1.05*amt))

func _rest_leg(d,i:int,pose:Dictionary,pelvis:Quaternion):
	var at:int=Motion.LEG[i]
	var thigh:Quaternion=d.rest_pose.q[at]
	var leg_axis:Vector3=pelvis.inverse()*(thigh*Vector3.DOWN)
	var mix:=_blend_rest if _blend_rest>0. else 1.
	thigh_pitch[i]=lerp_angle(thigh_pitch[i],atan2(-leg_axis.z,-leg_axis.y),mix)
	thigh_roll[i]=lerp_angle(thigh_roll[i],atan2(leg_axis.x,-leg_axis.y),mix)
	thigh*=pose.thigh_bind
	var calf:Quaternion=d.rest_pose.q[at+1]*pose.calf_bind
	var foot:Quaternion=d.rest_pose.q[at+2]*pose.foot_bind
	_spin(pose.thigh,pelvis.inverse()*thigh)
	_spin(pose.calf,thigh.inverse()*calf)
	_spin(pose.foot,calf.inverse()*foot)
	_spin(pose.ball,foot.inverse()*d.rest_pose.q[at+3]*pose.foot_bind)

func _secondary(d,dt:float,velocity:Vector3):
	var drag=1.-exp(-dt*5.6)
	wind=lerpf(wind,clampf(-velocity.z*.038,-.22,1.),drag)
	slip=lerpf(slip,clampf(velocity.x*.029,-.4,.4),drag)
	bob=lerpf(bob,clampf(velocity.y*.04,-.7,.58),drag)
	yaw_drag=lerpf(yaw_drag,d.bank,drag)
	var motion=clampf(d.run*.85+d.lift+absf(wind)*.33+d.explode,0.,1.)
	var time=d.clock_s
	# Long hanging sleeves on the sovereign outfit pivot at the elbow. Let
	# the top of the cuff follow the arm while gravity pulls on the tassel.
	for item in cuffs:
		var j:int=item[0]
		var parent:int=item[1]
		var level:int=item[2]
		var rest_dir:Vector3=item[3]
		var side:float=item[4]
		var q=(orient.basis*sk.get_bone_global_pose(parent).basis).orthonormalized().get_rotation_quaternion()
		var rel=q*qr[parent].inverse()
		var wave=.08*sin(time*4.5-.57*level+side)
		var pull=Vector3((.32 if level<5 else .06)*side+wave-slip*.51,lerpf(-1.+.34*wind,1.,d.dive),.23+.73*wind+wave)
		var current:Vector3=rel*rest_dir
		var fix=Quaternion(current,pull.normalized())
		var strength=.13 if level==0 else (.46 if level==1 else .69)
		var local=rel.inverse()*Quaternion.IDENTITY.slerp(fix,strength)*rel
		var goal=(pre[j]*local*qr[j]).normalized()
		var actual=sk.get_bone_pose_rotation(j)
		var fraction=minf(1.-exp(-dt*22.),(dt*14.)/maxf(.001,actual.angle_to(goal)))
		sk.set_bone_pose_rotation(j,actual.slerp(goal,fraction).normalized())
	for link in flowing:
		var j:int=link[0]
		var hair:bool=link[1]
		var level:int=link[2]
		var seed:float=link[3]
		var p:Vector3=link[4]
		var wave=sin(time*3.2-.72*level+seed)*.015+sin(time*6.1-.68*level+seed*.61)*.011
		wave*=.56+1.37*motion
		var turn=(-slip-yaw_drag*.5)*.086
		var side=signf(p.x)
		var pitch=0.
		if hair:
			pitch=-.02*(wind+d.explode)+.012*bob
			# A slow swell runs from root to tip. The springs turn it into an S-curve.
			var swell=sin(time*1.75-.62*level+seed*.55)*minf(1.,level*.3)
			wave=wave*.6+swell*(.018+.034*motion)
			if d.overlook:
				wave+=swell*.026
			# The last outfit was authored mid-gust, so ease it down from the roots.
			if index==8 and level<4:pitch+=.17
			if p.z<-.04:pitch*=.34
			if level==0:pitch-=.2*d.soar
		else:
			# Thigh-aware cloth envelope. A front panel must clear the leading
			# leg, while rear panels follow the trailing one. The cloth below
			# the knees is progressively freer to lag or catch the wind.
			var leg=1 if p.x>0. else 0
			var front=clampf(.5-p.z*9.,0.,1.)
			var mid=1.-smoothstep(.0,.066,absf(p.x))
			var near=thigh_pitch[leg]
			var lead=lerpf(near,maxf(thigh_pitch[0],thigh_pitch[1]),mid)
			var trail=lerpf(near,minf(thigh_pitch[0],thigh_pitch[1]),mid)
			if level==0:
				var forward=(.153+maxf(0.,lead)*.89)
				var backward=-.047+minf(0.,trail)*.87
				pitch=lerpf(backward,forward,front)
				turn+=side*maxf(thigh_roll[leg]*side-.045,0.)*(1.-mid)
			elif level==1 and index in [0,1,2,6]:
				pitch+=front*.083
			if front<.4:
				pitch-=(.056*wind+.032*d.lift)
				if d.overlook:pitch-=.15*wind if level==0 else .036*wind
				pitch*=1.-.69*d.soar
				if index in [0,2] and level==0:pitch+=.107*d.soar
			elif front>.6:
				pitch+=.012*d.lift
			turn+=side*(d.lift*.017+.009*wind)
		_spin(j,Quaternion.from_euler(Vector3(pitch+wave,.59*wave,turn+wave*.76)))
	var span=fmod(time,4.85)
	var blink=smoothstep(.0,.068,span)*(1.-smoothstep(.069,.192,span))
	for pair in facial:
		_move(pair[0],Vector3.DOWN*blink*pair[1])
	if d.glare>0.:
		for f in fierce:
			var shut:float=blink if "_eye_" in sk.get_bone_name(f[0]) else 0. # a blink still closes the eyes, no further
			_move(f[0],f[1]*d.glare*(1.-shut)+Vector3.DOWN*shut*(.007 if f[1].y<0. else -.002))
			_spin(f[0],Quaternion.IDENTITY.slerp(f[2],d.glare*(1.-shut)))
	for eye in eye_pairs:
		_spin(eye,Quaternion.from_euler(d.glimpse+Vector3(-.116+.018*sin(time*2),.026*cos(time*1.4),0.)*(.3 if d.watch.is_finite() else 1.)))

func _action(d)->Vector3:
	var m=d.motion
	var low:float=d.capture_legs
	var up:float=d.capture_arms
	var p:Vector3=d.root.position.lerp(m.hip,low)
	var pelvis:Quaternion=d.root.quaternion.slerp(d.lean*m.q[Motion.PELVIS],low)
	var chest:Quaternion=(d.root.quaternion*d.chest.quaternion).slerp(d.lean*m.q[Motion.CHEST],up)*Quaternion.from_euler(d.twist)
	pelvis*=Quaternion.from_euler(d.twist*Vector3(.25,.4,.3)*(1.-d.run))
	# Rotate the whole hierarchy once, after blending the local flight pose.
	_spin(bones.pelvis,Quaternion(Vector3.RIGHT,d.dive_pitch)*pelvis)
	var last:=pelvis
	for i in 5:
		var next:=pelvis.slerp(chest,(i+1)*.2)
		_spin(bones["spine_0"+str(i+1)],last.inverse()*next)
		last=next
	# the face goes where the player looks, as far as a neck allows
	var gaze:Quaternion=d.gaze.slerp(m.q[Motion.HEAD],up*.4)
	var strain:=chest.angle_to(gaze)
	gaze=gaze.slerp(chest,smoothstep(0.,.25,d.spin))
	if strain>1.15:gaze=chest.slerp(gaze,1.15/strain)
	for i in 3:
		var next:=chest.slerp(gaze,[.28,.56,1.][i])
		_spin(bones[["neck_01","neck_02","head"][i]],last.inverse()*next)
		last=next
	for side in 2:
		_arm(d,side,anatomy[side],chest,up*(1.-d.reach[side]))
		_leg(d,side,anatomy[side],pelvis,low)
	return p-Vector3(0,Motion.HIP,0)

func _rest(d)->Vector3:
	var m=d.rest_pose
	var pelvis:Quaternion=m.q[Motion.PELVIS]
	var waist:Quaternion=m.q[1]
	var chest:Quaternion=m.q[Motion.CHEST]*Quaternion.from_euler(d.twist)
	pelvis*=Quaternion.from_euler(d.twist*Vector3(.25,.4,.3)*(1.-d.run))
	# Rotate the whole hierarchy once, after blending the local flight pose.
	_spin(bones.pelvis,Quaternion(Vector3.RIGHT,d.dive_pitch)*pelvis)
	var last:=pelvis
	for i in 5:
		var next:=pelvis.slerp(waist,[.4,.75][i]) if i<2 else waist.slerp(chest,[0.,.55,1.][i-2])
		_spin(bones["spine_0"+str(i+1)],last.inverse()*next)
		last=next
	# the face goes where the player looks, as far as a neck allows
	var gaze:Quaternion=d.gaze.slerp(m.q[Motion.HEAD],m.face)
	var strain:=chest.angle_to(gaze)
	gaze=gaze.slerp(chest,smoothstep(0.,.25,d.spin))
	if strain>1.15:gaze=chest.slerp(gaze,1.15/strain)
	for i in 3:
		var next:=chest.slerp(gaze,[.28,.56,1.][i])
		_spin(bones[["neck_01","neck_02","head"][i]],last.inverse()*next)
		last=next
	for side in 2:
		_rest_arm(d,side,anatomy[side],chest)
		_rest_leg(d,side,anatomy[side],pelvis)
	return m.hip

func apply(d,dt:float,velocity:Vector3):
	# Blend in costume-local space, after the two different reference poses have
	# been resolved. Evaluate feet, cloth, hair and spell sockets just once.
	var w:=smoothstep(0.,1.,d.rest_weight)
	var hip:Vector3
	if w>=1.:
		hip=_rest(d)
	else:
		hip=_action(d)
		if w>0.:
			_blend_rest=w
			hip=hip.lerp(_rest(d),w)
			_blend_rest=0.
	_move(bones.pelvis,hip)
	if d.grounded_last and not d.flying_last:
		var soles=minf(point(bones.ball_l).y,point(bones.ball_r).y)
		var adjust=clampf(.046-soles,-.09*(1.-d.run)*(1.-d.air),.12)
		settle=lerpf(settle,adjust,1.-exp(-dt*30.))
		_move(bones.pelvis,hip+Vector3(0,settle,0))
	_secondary(d,dt,velocity)
	_blow(d,velocity)
	for side in 2:
		var data=anatomy[side]
		shoulders[side]=point(data.upperarm)
		palms[side]=point(data.hand).lerp(point(data.middle_01),.78)
	pulse=move_toward(pulse,1. if d.previous>=0 else 0.,dt*7.)
	if absf(last_surge-d.explode)>.01 or absf(last_spell-pulse)>.01:
		last_surge=d.explode
		last_spell=pulse
		for e in skin_materials:
			e.set_shader_parameter("surge",last_surge)
			e.set_shader_parameter("spell",last_spell)
