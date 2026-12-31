extends Node3D
## The supplied Bruce mesh has no skeleton. Fit one to its A-pose once,
## preserving the source UVs. All later motion is GPU-skinned.
const BRUCE:=preload("res://assets/gamma/banner.glb")
const U:=1.81/624.4
const DEG:=PI/180.
enum {HIP,WAIST,CHEST,NECK,HEAD,JAW,BROW,
	L_ARM,L_ELBOW,L_HAND,L_THIGH,L_KNEE,L_FOOT,L_GRIP,
	R_ARM,R_ELBOW,R_HAND,R_THIGH,R_KNEE,R_FOOT,R_GRIP,L_TIPS,R_TIPS}
const BODY:=["hips","waist","chest","neck","head","jaw","brow","arm.L","elbow.L","wrist.L","thigh.L","knee.L","ankle.L","grip.L","arm.R","elbow.R","wrist.R","thigh.R","knee.R","ankle.R","grip.R","fingers.L","fingers.R"]
const PARENTS:=[-1,HIP,WAIST,CHEST,NECK,HEAD,HEAD,CHEST,L_ARM,L_ELBOW,HIP,L_THIGH,L_KNEE,L_HAND,CHEST,R_ARM,R_ELBOW,HIP,R_THIGH,R_KNEE,R_HAND,L_GRIP,R_GRIP]
const REST:=[Vector3(0,314,6),Vector3(0,368,8),Vector3(0,432,12),Vector3(0,511,16),Vector3(0,540,11),Vector3(0,560,2),Vector3(0,583,-21),
	Vector3(-58,493,18),Vector3(-106,425,16),Vector3(-151,371,5),Vector3(-30,310,6),Vector3(-36,175,11),Vector3(-42,38,30),Vector3(-175,340,0),
	Vector3(58,493,18),Vector3(106,425,16),Vector3(151,371,5),Vector3(30,310,6),Vector3(36,175,11),Vector3(42,38,30),Vector3(175,340,0),Vector3(-184,321,-4),Vector3(184,321,-4)]
var sk:=Skeleton3D.new()
var suit:=ShaderMaterial.new()
var figure:=MeshInstance3D.new()

func setup():
	if sk.get_parent():return
	visible=false
	sk.name="BannerSkeleton"
	add_child(sk)
	for i in BODY.size():
		sk.add_bone(BODY[i])
		var p:int=PARENTS[i]
		if p>=0:sk.set_bone_parent(i,p)
		var parent:Vector3=REST[p] if p>=0 else Vector3(0,0,6)
		sk.set_bone_rest(i,Transform3D(Basis.IDENTITY,(REST[i]-parent)*U))
	sk.reset_bone_poses()
	var source=BRUCE.instantiate()
	var raw:MeshInstance3D=source.find_children("*","MeshInstance3D")[0]
	var surface:=raw.mesh.surface_get_arrays(0)
	_skin(surface)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface)
	figure.mesh=mesh
	suit.set_shader_parameter("noise_lut",ImageTexture.create_from_image(preload("res://assets/fx_noise.res")))
	suit.shader=Shader.new()
	suit.shader.code=GAMMA
	suit.set_shader_parameter("fabric",raw.mesh.surface_get_material(0).albedo_texture)
	figure.material_override=suit
	figure.name="Bruce"
	sk.add_child(figure)
	figure.skeleton=NodePath("..")
	figure.skin=sk.create_skin_from_rest_transforms()
	figure.custom_aabb=AABB(Vector3(-2.,-1.,-2.),Vector3(4.,5.,4.))
	source.free()

func _skin(data:Array):
	var verts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var masks:=PackedColorArray()
	var indices:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	masks.resize(verts.size())
	indices.resize(verts.size()*4)
	weights.resize(verts.size()*4)
	# A right-handed change of axes puts the face towards local -Z.
	var axes:=Basis(Vector3.LEFT,Vector3.BACK,Vector3.UP)
	var smooth_normals:={}
	for i in verts.size():
		var v:=axes*verts[i]
		verts[i]=(v-Vector3(0,0,6))*U
		normals[i]=axes*normals[i]
		var x:=absf(v.x)
		var h:=v.y
		var side:=0 if v.x<0. else R_ARM-L_ARM
		var a:=HIP
		var b:=HIP
		var w:=0.
		var opposite:=0.
		var skin:=0.
		var eye:=0.
		if h>535. or (h>526. and x<25.):
			skin=1. if uv[i].x>.53 else 0.
			if uv[i].x>.67 and uv[i].x<.79 and uv[i].y>.45 and uv[i].y<.565:
				eye=1.
			a=HEAD
			if h<560. and v.z<0.:
				b=JAW
				w=(1.-smoothstep(550.,555.,h))*(1.-smoothstep(-14.,1.,v.z))
			elif h>578. and h<595. and v.z<0. and eye==0.:
				b=BROW
				w=smoothstep(578.,582.,h)*(1.-smoothstep(586.,595.,h))*(1.-smoothstep(7.,20.,x))
			else:
				b=NECK
				w=1.-smoothstep(520.,551.,h)
		elif (x>65. and h>282.) or (x>44. and h>446.):
			skin=1. if uv[i].x>.53 and uv[i].y>.78 else 0.
			# Split finger chains from the thumb. Blend the faceted normals
			# along each forearm before flexing into the close shot.
			if h<450.:
				smooth_normals[verts[i]]=smooth_normals.get(verts[i],Vector3.ZERO)+normals[i]
			if h<331. and x>170.:
				a=L_GRIP+side
				b=L_TIPS if v.x<0. else R_TIPS
				w=1.-smoothstep(314.,329.,h)
			elif h<348.:
				a=L_HAND+side
				b=L_GRIP+side
				w=(1.-smoothstep(331.,348.,h))*smoothstep(157.,170.,x)
			elif h<395.:
				a=L_HAND+side
				b=L_ELBOW+side
				w=smoothstep(354.,383.,h)
			elif h<446.:
				a=L_ELBOW+side
				b=L_ARM+side
				w=smoothstep(398.,444.,h)
			else:
				a=CHEST
				b=L_ARM+side
				w=smoothstep(42.,77.,x)*(1.-.47*smoothstep(503.,530.,h))
		elif h>490.:
			a=CHEST
			b=NECK
			w=smoothstep(496.,534.,h)*(1.-smoothstep(14.,35.,x))
		elif h>398.:
			a=WAIST
			b=CHEST
			w=smoothstep(399.,466.,h)
		elif h>331.:
			a=HIP
			b=WAIST
			w=smoothstep(334.,392.,h)
		elif h>235.:
			b=L_THIGH+side
			w=1.-smoothstep(258.,332.,h)
			# The crotch seam follows both thighs without opening a crack.
			opposite=w*(1.-smoothstep(0.,4.,x))*.5
			if opposite>.0:indices[i*4+2]=R_THIGH-side
		elif h>99.:
			a=L_THIGH+side
			b=L_KNEE+side
			w=1.-smoothstep(143.,209.,h)
		else:
			a=L_KNEE+side
			b=L_FOOT+side
			w=1.-smoothstep(31.,61.,h)
		masks[i]=Color(skin,eye,clampf(h/624.,0.,1.),1.)
		indices[i*4]=a
		indices[i*4+1]=b
		weights[i*4]=1.-w
		weights[i*4+1]=w-opposite
		weights[i*4+2]=opposite
	for i in verts.size():
		if smooth_normals.has(verts[i]):
			normals[i]=normals[i].lerp(smooth_normals[verts[i]].normalized(),.81).normalized()
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_TANGENT]=null
	data[Mesh.ARRAY_COLOR]=masks
	data[Mesh.ARRAY_BONES]=indices
	data[Mesh.ARRAY_WEIGHTS]=weights

# Persistent material. Green rises along the body as the shoulders swell.
const GAMMA:="""
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D fabric : source_color, filter_linear_mipmap_anisotropic;
uniform float change = 0.;
uniform float surge = 0.;
uniform float beat = 0.;
#include "res://shaders/fx_noise.gdshaderinc"
void fragment() {
	vec3 base = texture(fabric, UV).rgb;
	float live = smoothstep(.12*COLOR.b, .64+.33*COLOR.b, change);
	float power = mix(.12, 1., COLOR.r)*live;
	float value = dot(base, vec3(.54,.36,.1));
	vec3 lit = mix(base*1.5,vec3(.26,1.25,.18)*value,power);
	float rim = pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	vec3 aura = vec3(.2,1.,.08);
	EMISSION = lit*.33 + aura*(surge*(.04+.65*rim) + COLOR.g*live*1.9);
	// before his skin turns, what runs in his veins shows through it
	vec2 bend = vec2(flow_noise(vec3(UV*22.,1.)), flow_noise(vec3(UV*22.,6.)))-.5;
	float net = abs(flow_noise(vec3(UV*21.+bend*1.8+.37,13.))-.5), twig = abs(flow_noise(vec3(UV*58.+bend*4.,9.))-.5);
	float vein = smoothstep(.034,0.,net)+.5*smoothstep(.034,0.,twig)*smoothstep(.2,.03,net);
	vein *= smoothstep(.1,.22,dot(base,vec3(.4,.4,.2))); // not in his hair
	EMISSION += mix(aura,vec3(.6,1.,.3),vein*.6)*vein*COLOR.r*(1.-COLOR.g)*beat*mix(1.6,.8,smoothstep(.8,.86,COLOR.b));
	ALBEDO = lit;
	SPECULAR = .2;
	ROUGHNESS = .71;
}
"""
# Pose beats use local time so skips, slow motion and restarts match the shot.
# Each row is a time, then the pelvis, spine and head angles, the two
# shoulders, arm bends, and the two leg chains (thigh, knee, ankle).
# Side by side joints lag by slightly different amounts.
const KEYS:=[
	[0.,    Vector3(0,12,0), Vector3(-5,0,0),Vector3(1,-29,1),Vector3(7,0,9),Vector3(-6,0,6),Vector3(12,8,0),Vector3(9,-13,4),Vector3(3,-8,5)],
	[.47,   Vector3(0,5,0), Vector3(-7,-4,0),Vector3(9,12,0),Vector3(12,0,9),Vector3(2,0,10),Vector3(17,13,0),Vector3(10,-15,4),Vector3(4,-9,5)],
	[.77,   Vector3(0,-5,0),Vector3(-28,22,-7),Vector3(-24,-10,12),Vector3(62,-27,13),Vector3(8,-12,23),Vector3(66,37,6),Vector3(31,-48,16),Vector3(18,-36,19)],
	[.94,   Vector3(-2,-7,7),Vector3(20,-12,1),Vector3(24,15,-6),Vector3(84,-9,51),Vector3(30,10,48),Vector3(21,17,11),Vector3(62,-32,-26),Vector3(15,-23,-19)],
	[1.19,  Vector3(1,11,7),Vector3(18,-20,3),Vector3(-9,-18,-14),Vector3(96,8,70),Vector3(39,17,68),Vector3(25,15,20),Vector3(85,-64,-24),Vector3(42,-34,-12)],
	[1.32,  Vector3(0,3,2),Vector3(5,-2,0),Vector3(14,-3,1),Vector3(34,4,86),Vector3(15,6,68),Vector3(11,14,4),Vector3(71,-51,-28),Vector3(45,-29,-16)],
	[1.48,  Vector3(1,0,-6),Vector3(-34,9,6),Vector3(-32,-4,4),Vector3(42,-18,26),Vector3(43,16,48),Vector3(58,42,-5),Vector3(77,-40,-19),Vector3(65,-44,-9)],
	[1.82,  Vector3(-2,-6,-4),Vector3(-18,8,-4),Vector3(-14,20,16),Vector3(36,2,27),Vector3(30,-6,32),Vector3(34,9,6),Vector3(76,-63,-11),Vector3(75,-38,-32)],
	[2.0,   Vector3(0,-7,0),Vector3(-58,15,4),Vector3(-23,-21,-14),Vector3(65,-12,12),Vector3(40,5,11),Vector3(31,53,4),Vector3(123,-58,-64),Vector3(104,-16,-82)],
	[2.18,  Vector3(0,-5,0),Vector3(3,4,2),Vector3(-43,5,-13),Vector3(33,-4,21),Vector3(15,3,18),Vector3(15,16,-12),Vector3(124,-58,-61),Vector3(106,-16,-83)],
	[2.63,  Vector3(0,-4,0),Vector3(-26,1,-6),Vector3(-42,6,7),Vector3(43,-21,13),Vector3(14,5,26),Vector3(32,23,-11),Vector3(123,-54,-65),Vector3(106,-16,-83)],
	[3.02,  Vector3(0,-5,0),Vector3(-30,6,-9),Vector3(-12,23,9),Vector3(44,-20,16),Vector3(8,2,25),Vector3(26,20,-7),Vector3(129,-74,-55),Vector3(114,-35,-77)],
	[3.52,  Vector3(0,-13,-7),Vector3(-56,13,-6),Vector3(-10,-1,7),Vector3(61,-5,19),Vector3(37,3,15),Vector3(23,12,6),Vector3(130,-119,-11),Vector3(110,-110,0)],
	[3.99,  Vector3(0,-14,1),Vector3(-51,12,-5),Vector3(15,-4,6),Vector3(74,-28,16),Vector3(43,14,25),Vector3(43,11,10),Vector3(101,-116,19),Vector3(75,-121,34)],
	[4.46,  Vector3(0,-4,3),Vector3(-46,3,0),Vector3(22,-4,-2),Vector3(46,-12,16),Vector3(21,6,23),Vector3(16,23,0),Vector3(71,-95,26),Vector3(25,-81,52)],
	[4.92,  Vector3(0,3,0),Vector3(-16,-4,3),Vector3(-27,1,0),Vector3(20,-23,12),Vector3(16,20,18),Vector3(85,73,-12),Vector3(25,-37,8),Vector3(12,-32,17)],
	[5.29,  Vector3(0,0,0),Vector3(-5,-3,0),Vector3(-3,-4,7),Vector3(20,-20,18),Vector3(20,24,17),Vector3(86,80,-18),Vector3(17,-33,13),Vector3(15,-30,12)],
	[5.62,  Vector3(0,-5,0),Vector3(-41,8,-7),Vector3(-3,-12,7),Vector3(41,-31,23),Vector3(50,24,24),Vector3(81,84,8),Vector3(57,-90,31),Vector3(51,-87,30)],
	[5.91,  Vector3(0,1,0),Vector3(13,-2,1),Vector3(15,6,-1),Vector3(-11,-8,59),Vector3(-7,6,58),Vector3(53,59,14),Vector3(29,-57,28),Vector3(22,-53,28)],
	[6.2,   Vector3(0,1,0),Vector3(-22,0,-1),Vector3(14,-2,3),Vector3(10,-11,29),Vector3(3,10,32),Vector3(60,56,8),Vector3(48,-83,36),Vector3(41,-79,34)]
]

func _sample(t:float,col:int)->Vector3:
	for k in range(1,KEYS.size()):
		if t<=KEYS[k][0]:
			var f:=smoothstep(KEYS[k-1][0],KEYS[k][0],t)
			return KEYS[k-1][col].lerp(KEYS[k][col],f)
	return KEYS[-1][col]

func _rotate(i:int,r:Vector3):
	sk.set_bone_pose_rotation(i,Quaternion.from_euler(r*DEG))

func _limb(t:float,s:int,growth:float):
	var base:=L_ARM if s<0 else R_ARM
	var arm:=_sample(t,4 if s<0 else 5)
	arm.z*=s
	# Cancel the sloping arm bind pose before using anatomical bend axes.
	var axis:=Quaternion(Vector3.BACK,float(s)*.64)
	sk.set_bone_pose_rotation(base,Quaternion.from_euler(arm*DEG)*axis.inverse())
	var bend:=_sample(t-.033,6)
	var curl:=_sample(t-.073,6).z
	sk.set_bone_pose_rotation(base+1,axis*Quaternion(Vector3.RIGHT,(bend.x if s<0 else bend.y)*DEG)*axis.inverse())
	sk.set_bone_pose_rotation(base+2,axis*Quaternion(Vector3.RIGHT,curl*DEG)*axis.inverse())
	var grip:=smoothstep(5.09,5.58,t)
	sk.set_bone_pose_rotation(base+6,Quaternion(Vector3.BACK,-s*(grip*1.13+.21)))
	sk.set_bone_pose_rotation(L_TIPS if s<0 else R_TIPS,Quaternion(Vector3.BACK,-s*(grip*1.32+.19)))
	var leg:=_sample(t,7 if s<0 else 8)
	var spread:=5.+smoothstep(1.5,2.,t)*10.-smoothstep(3.,4.5,t)*11.+growth*6.
	_rotate(base+3,Vector3(leg.x,-s*spread*.74,s*spread))
	_rotate(base+4,Vector3(leg.y,0,0))
	_rotate(base+5,Vector3(leg.z,0,-s*spread*.67))
	sk.set_bone_pose_scale(base,Vector3(1.+.16*growth,1.,1.+.21*growth))

func _hip(t:float)->Vector3:
	if t<=.8:return Vector3(0.,.894,-4.15)
	if t<1.32:
		var u:=(t-.8)/.52
		return Vector3(-.12*u,.796+u*.53+4.*u*(1.-u)*.42,-4.15+4.793*u)
	if t<2.:
		var u:=(t-1.32)/.68
		return Vector3(-.12+.09*u,1.326-1.199*u*u,.643-.443*(1.-(1.-u)*(1.-u)))
	var rise:=smoothstep(3.04,4.7,t)
	return Vector3(-.03+.03*rise,.127+.031*sin(PI*smoothstep(2.,2.3,t))+.63*rise,.2-.2*rise)

func _sole()->float:
	var low:=INF
	for joint in [L_FOOT,R_FOOT]:
		var f:=sk.get_bone_global_pose(joint)
		low=minf(low,(f*(Vector3(0.,-38.,-69.)*U)).y)
		low=minf(low,(f*(Vector3(0.,-38.,23.)*U)).y)
	return low

func pose(t:float):
	visible=t>=0. and t<6.2
	if !visible:return
	var growth:=smoothstep(4.75,5.98,t)
	var surge:=smoothstep(5.54,5.95,t)
	var tremor:=sin(t*48.)*smoothstep(4.88,5.64,t)
	var breathing:=1.2*sin(t*6.3)
	suit.set_shader_parameter("change",growth)
	suit.set_shader_parameter("surge",surge*(1.+.14*tremor))
	var beat:=0.
	for at in [4.53,4.86,5.27,5.6]:
		if t>=at:beat=maxf(beat,exp(-(t-at)*4.5))
	suit.set_shader_parameter("beat",smoothstep(4.3,4.6,t)*(.25+1.1*beat)+surge*.8)
	var pelvis:=_hip(t)
	sk.position=Vector3.ZERO
	sk.scale=Vector3.ONE*(1.+.24*growth)
	sk.set_bone_pose_position(HIP,pelvis)
	_rotate(HIP,_sample(t,1))
	_rotate(WAIST,_sample(t,2)*.47)
	_rotate(CHEST,_sample(t-.023,2)*.53+Vector3(breathing+tremor,0.,0.))
	_rotate(NECK,_sample(t-.046,3)*.42)
	_rotate(HEAD,_sample(t-.058,3)*.58+Vector3(-breathing,tremor*.94,tremor*.62))
	var gasp:=smoothstep(.76,.95,t)-smoothstep(1.38,1.61,t)+.62*(smoothstep(1.86,2.02,t)-smoothstep(2.11,2.37,t))
	_rotate(JAW,Vector3(-13.*gasp-23.*surge+.45*tremor,0.,0.))
	sk.set_bone_pose_position(BROW,sk.get_bone_rest(BROW).origin-Vector3.UP*(.003*growth))
	sk.set_bone_pose_scale(CHEST,Vector3(1.+growth*.26,1.,1.+growth*.31))
	_limb(t,-1,growth)
	_limb(t-.013,1,growth)
	# Pin the lower sole to the pavement while weight-bearing. The ballistic
	# portion and the seated recovery have their own contact points.
	var planted:=1.-smoothstep(.8,.94,t)+smoothstep(2.99,3.23,t)
	var low:=_sole()
	var seat:=smoothstep(1.89,2.,t)*(1.-smoothstep(3.62,3.92,t))
	sk.position.y=(.021*seat-minf(low,low*planted))*sk.scale.y

func head()->Vector3:
	return sk.global_transform*(sk.get_bone_global_pose(HEAD)*(Vector3(0.,34.,-26.)*U))

