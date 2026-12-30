extends Node3D
## The Hulk's animation player. Every clip was keyed in Blender (anim/hulk.py in the work folder) and packed by
## tools/pack_hulk.gd: for each frame the turn of every bone, fingers too, and the travel of the hips.
## On top of the clips it only does what depends on the moment: soles that hold the street, a stride that
## fits the speed, a head that looks at her, and a body that rings when it is struck.
const Moves=preload("res://assets/hulk_moves.gd")
const SIZE:=2.065
const EASE={io=[.65,0.,.35,1.],in_=[.6,0.,.9,.5],out=[.1,.7,.3,1.],hit=[.75,0.,.95,.6],back=[.34,1.5,.55,1.],wind=[.3,0.,.2,1.]}
# Every action and the pose he is left in.
const CLIPS={roar="stand",clap="stand",throw="stand",maul="stand",quake="stand",storm="stand",peel="stand",jump="soar",launch="soar",punch="fall",hook="stand",rush="charge",ram="charge",land="stand",grow="stand",rise="stand"}
# The frames of contact. The rig calls back when a clip passes one.
const BEATS={roar=[.86],clap=[1.27],throw=[.62,1.65],quake=[3.04],jump=[.68],peel=[.56,1.6,3.23],punch=[.43],hook=[.5],grow=[.16,1.35,1.76]} # HULK is said at .6 of quake, SMASH at 2.9
# Seconds an action takes to come out of whatever he was doing. Short where something is hit at once.
const SOFT={maul=.1,land=.06,ram=.07,launch=.08,jump=.1,grow=.1,punch=.13}
# Nothing under the soles in these.
const AIR=["soar","fall","brace","thrown","haul","cling","flat","launch","punch","rise"]
const DUTY={walk=.56,run=.22,charge=.177,tow=.177} # part of the stride each foot is down, as keyed
const TRUNK:=12 # bones from here up are the back, the head and the arms
const LEG=[2,7] # thigh, calf, foot, ball
const THIGH:=.96
const CALF:=.724
const ANKLE:=.378
const BALL:=.041
# Joints that ring after a blow: bone, stiffness.
const JOINTS={spi=[12,20.],che=[14,18.],hea=[16,14.],aL=[43,17.],eL=[44,14.],hL=[45,11.],aR=[19,17.],eR=[20,14.],hR=[21,11.]}

signal beat(clip:String,number:int)
signal step(left:bool)
signal tread(left:bool) # a step while standing

var model:Node3D
var skeleton:Skeleton3D
var frames:Array[Basis]=[] # each bone's rest in his own space
var surfaces:Array[MeshInstance3D]=[]
var facial:Array[MeshInstance3D]=[]
var head:MeshInstance3D
var dissolve:=0.
var flash:=0.
var jaw:=0.
var angle:={}      # joint -> degrees away from the clip
var spin:={}       # joint -> degrees per second
var clip:=""
var tempo:=1.      # how fast this clip runs
var aloft:=false   # in the air: the soles have nothing to stand on
var time:=0.
var hold:="stand"  # the pose between clips
var gait:=0.       # 0..1 through a stride, the left foot lands at 0 and the right one at .5
var pace:=0.       # metres per second over the ground
var gaze:=Vector2.ZERO # yaw and pitch of the head, in degrees
var rage:=0.       # 0 calm, 1 white hot
var clock:=0.
var maw:=0.        # jaws open
var mats:=[]
var _rng:=RandomNumberGenerator.new()
var _last:=0
var _since:=0.         # since the resting pose changed
var _run:=0.           # 1 while the stride drives the legs
var _duty:=.5          # part of a stride each foot spends on the ground
var _travel:=1.        # metres each foot travels while it is down
var _look:=1.
var _sink:=0.
var _rows:PackedFloat32Array
var _road:={}          # stride clip -> frames -> for each leg [ball of the foot, foot, hinge of the knee, toes]
var _arch:=[Vector3.ZERO,Vector3.ZERO] # from the ankle to the ball, along the foot
var _pose:Array[Quaternion]=[]
var _other:Array[Quaternion]=[]
var _shown:Array[Quaternion]=[]
var _gap:Array[Quaternion]=[]  # what a sudden change still owes to the old pose
var _hip:=Vector3.ZERO
var _shown_hip:=Vector3.ZERO
var _gap_hip:=Vector3.ZERO
var _gap_left:=0.
var _gap_time:=.2
var _kind:=""
# per foot, left then right
var _spot:=[Vector3.ZERO,Vector3.ZERO]  # where the ball of the foot is planted, in the world
var _off:=[Vector3.ZERO,Vector3.ZERO]   # how far the foot is kept from where the clip has it, in the world
var _from:=[Vector3.ZERO,Vector3.ZERO]
var _down:=[false,false]
var _stepping:=[1.,1.]
var _loose:=true       # came out of the air: the soles are not planted yet
var _striding:=false
var _arrival

static func bezier(t:float,c:Array)->float:
	var u:=t
	for i in 5:
		var v:=1.-u
		var x:float=3.*v*v*u*c[0]+3.*v*u*u*c[2]+u*u*u-t
		var slope:float=3.*v*v*c[0]+6.*v*u*(c[2]-c[0])+3.*u*u*(1.-c[2])
		if absf(slope)<.0001:break
		u=clampf(u-x/slope,0.,1.)
	return 3.*(1.-u)*(1.-u)*u*c[1]+3.*(1.-u)*u*u*c[3]+u*u*u

## The intro and the fight have different performances of the roar and clap.
## Keep this choice scoped to the cutscene, including a replay after a reset.
func begin_arrival():
	snap_to("stand")
	skeleton.reset_bone_poses()
	clock=0.
	_arrival=preload("res://arrival_pose.gd").new(self)
	hold="kneel"

func end_arrival():
	if !_arrival:return
	_arrival=null
	hold="stand"
	clip=""
	_since=0.
	# Feed the last keyed pose, including the planted feet, into the existing
	# combat blend so there is no pop when the camera returns to the player.
	for i in Moves.BONES:_shown[i]=skeleton.get_bone_pose_rotation(i)
	_shown_hip=model.position
	_loose=true # let the feet settle into the combat stance before pinning them again
	_cut(.32)

func play(name_:String,speed:=1.):
	if _arrival:
		_arrival.play(name_)
		clip=name_
		time=0.
		return
	_cut(SOFT.get(name_,.22)/maxf(speed,1.))
	clip=name_
	tempo=speed
	time=0.
	_last=0

## Settle into a pose. Never a cut: the old pose fades out of it.
func rest(name_:String,seconds:=.26):
	if hold!=name_ or clip!="":
		_cut(seconds*1.3)
		_since=0.
	hold=name_
	clip=""

func busy()->bool:return clip!=""

func length(name_:String)->float:return (Moves.CLIPS[name_][1]-1)/float(Moves.RATE)

func _cut(over:float):
	for i in Moves.BONES:_gap[i]=_shown[i]
	_gap_hip=_shown_hip
	_gap_time=over
	_gap_left=2. # measured against the new pose when that is known

## One moment of a clip. Loops run on, the others hold their last frame. Gives the travel of the hips.
func _read(name_:String,frame:float,into:Array[Quaternion],first:=0,last:=66)->Vector3:
	var c:Array=Moves.CLIPS[name_]
	var n:int=c[1]
	frame=fposmod(frame,n) if c[3] else clampf(frame,0.,n-1.)
	var f:=mini(int(frame),n-1)
	var u:=frame-f
	var cols:=(Moves.BONES.size()+1)*4
	var a:int=(c[0]+f)*cols
	var b:int=(c[0]+((f+1)%n if c[3] else mini(f+1,n-1)))*cols
	for k in Moves.BONES.size():
		var i:int=Moves.BONES[k]
		if i<first or i>=last:continue
		var o:=k*4
		into[i]=Quaternion(_rows[a+o],_rows[a+o+1],_rows[a+o+2],_rows[a+o+3]).normalized().slerp(Quaternion(_rows[b+o],_rows[b+o+1],_rows[b+o+2],_rows[b+o+3]).normalized(),u)
	var h:=cols-4
	return Vector3(_rows[a+h],_rows[a+h+1],_rows[a+h+2]).lerp(Vector3(_rows[b+h],_rows[b+h+1],_rows[b+h+2]),u)

func animate(dt:float):
	clock+=dt
	if _arrival:
		time=_arrival.time+dt
		_arrival.animate(dt)
		clip=_arrival.clip
		hold=_arrival.hold
		_expression(dt)
		return
	_since+=dt
	if clip!="":
		time+=dt*tempo
		var beats:Array=BEATS.get(clip,[])
		if _last<beats.size() and time>=beats[_last]:
			_last+=1
			beat.emit(clip,_last)
		if clip!="" and time>=length(clip):
			hold=CLIPS[clip]
			_cut(.3)
			clip=""
			_since=0.
	# ---- the stride
	var swift:=pace/global_basis.x.length() # in his own metres: a bigger body takes longer strides
	var legs_go:=false
	match clip:
		"":legs_go=hold in ["stand","charge","tow"]
		"ram":legs_go=true
		"rush":legs_go=time>.56
		"hook":legs_go=time<(.42 if pace>7. else .3) # runs into the blow, then plants the foot for it
	_run=lerpf(_run,smoothstep(.3,2.6,swift) if legs_go else 0.,1.-exp(-dt*(12. if legs_go else 20.)))
	var fast:=smoothstep(7.,24.,swift)
	var half:=lerpf(1.04,1.155,fast)
	var ground:=lerpf(.56,.22,fast)
	var cycle:=maxf(.42,2.*half/(ground*maxf(swift,.6)))
	_duty=clampf(2.*half/(cycle*maxf(swift,.6)),.08,ground)
	_travel=_duty*cycle*swift
	var before:=gait
	if _run>.02:gait=fposmod(gait+dt/cycle,1.)
	# ---- the pose
	var kind:=hold if hold in ["charge","tow"] else "charge" if clip=="rush" else ""
	if kind!=_kind and _run>.3:_cut(.16)
	_kind=kind
	if clip!="":_hip=_read(clip,time*Moves.RATE,_pose)
	elif kind:_hip=_read(kind,gait*Moves.CLIPS[kind][1],_pose)
	else:_hip=_read(hold,_since*Moves.RATE,_pose)
	if _run>.01 and (clip!="" or !kind):
		var top:=66 if clip=="" else TRUNK # an action keeps the back and the arms to itself
		if kind:_blend(kind,_run,top)
		else:
			_blend("walk",_run,top)
			if fast>.01:_blend("run",_run*fast,top)
	# ---- pay back what is left of the old pose
	if _gap_left>1.:
		if dt==0.:_gap_left=0.
		else:
			for i in Moves.BONES:_gap[i]=(_pose[i].inverse()*_gap[i]).normalized()
			_gap_hip-=_hip
			_gap_left=1.
	if _gap_left>0.:
		_gap_left=maxf(0.,_gap_left-dt/_gap_time)
		var k:=_gap_left*_gap_left*(3.-2.*_gap_left)
		for i in Moves.BONES:_pose[i]=(_pose[i]*Quaternion.IDENTITY.slerp(_gap[i],k)).normalized()
		_hip+=_gap_hip*k
	for i in Moves.BONES:_shown[i]=_pose[i]
	_shown_hip=_hip
	# ---- what the moment adds: her place, and the last blow
	if clip=="storm":_draw_power()
	_look=lerpf(_look,1. if clip in ["","throw","rush","hook","land","ram"] and not hold in ["flat","thrown","kneel","stagger","burn"] else 0.,1.-exp(-dt*9.))
	for j in JOINTS:
		var w:float=JOINTS[j][1]
		var steps:=maxi(1,ceili(dt*w/.4))
		for i in steps:
			spin[j]+=(-angle[j]*w*w-spin[j]*1.24*w)*dt/steps
			angle[j]+=spin[j]*dt/steps
		if angle[j].length_squared()>.0004:_add(JOINTS[j][0],angle[j])
	if _look>.01:
		_add(15,Vector3(gaze.y,gaze.x,0.)*.33*_look)
		_add(16,Vector3(gaze.y,gaze.x,0.)*.67*_look)
	_deform(dt)
	if _run>.3:
		for start in [0.,.5]:
			if fposmod(gait-start,1.)<fposmod(before-start,1.):step.emit(start==0.)

func _blend(name_:String,weight:float,top:int):
	var h:=_read(name_,gait*Moves.CLIPS[name_][1],_other,0,top)
	for i in Moves.BONES:
		if i<top:_pose[i]=_pose[i].slerp(_other[i],weight)
	_hip=_hip.lerp(h,weight)

## Turns a joint further, in degrees about the axes it has when he stands straight.
func _add(i:int,e:Vector3):
	_pose[i]=(_pose[i]*(frames[i].transposed()*Basis.from_euler(e*(PI/180.))*frames[i]).get_rotation_quaternion()).normalized()

## Pull the energy in with the chest leading each sweep. The hands follow
## a beat later, accelerating into the final clap rather than hanging open.
func _draw_power():
	var t:=maxf(0.,time-.8)
	var phase:=TAU*(.48*t+.018*t*t)
	var weight:=smoothstep(0.,.5,t)
	var pull:=.5+.5*sin(phase-.7)
	_add(14,Vector3(-7.*sin(phase),3.*cos(phase),0.)*weight)
	for side in [1,-1]:
		var upper:=19 if side==1 else 43
		_add(upper,Vector3(10.*cos(phase-.7),side*14.*pull,side*19.*pull)*weight)
		_add(upper+1,Vector3(8.*sin(phase-1.1),0.,side*14.*pull)*weight)

## A knock travels through the body from the hips outward.
func jar(push:Vector3):
	var local:=global_basis.inverse()*push
	for j in JOINTS:spin[j]+=Vector3(local.z,0.,-local.x)*randf_range(8.,20.)*(1. if j in ["spi","che"] else 1.8)

func snap_to(name_:String):
	if _arrival:
		_arrival.snap_to(name_)
		hold=name_
		clip=""
		return
	hold=name_
	clip=""
	for j in JOINTS:
		angle[j]=Vector3.ZERO
		spin[j]=Vector3.ZERO
	_since=0.
	_run=0.
	_sink=0.
	_gap_left=0.
	_stepping=[1.,1.]
	_down=[false,false]
	_off=[Vector3.ZERO,Vector3.ZERO]
	_loose=true
	_striding=false
	animate(0.)

func _ready():
	_rng.seed=61
	var img:Image=load("res://assets/hulk_moves.res").duplicate()
	img.convert(Image.FORMAT_RGBAF)
	_rows=img.get_data().to_float32_array()
	for list in [_pose,_other,_shown,_gap]:
		list.resize(66)
		list.fill(Quaternion.IDENTITY)
	var stone:=_stone(Color("7f7a72"),Color("55514b"),.8)
	var tar:=_stone(Color("35343a"),Color("1c1b1f"),.9)
	var rust:=StandardMaterial3D.new()
	rust.albedo_color=Color("6b3b22")
	rust.metallic=.55
	rust.roughness=.72
	mats=[stone,tar,rust,stone]
	var scene:PackedScene=load("res://assets/gamma/hulk.glb")
	model=scene.instantiate()
	model.rotation.y=PI
	model.scale=Vector3.ONE*SIZE
	add_child(model)
	skeleton=model.find_children("*","Skeleton3D")[0]
	assert(skeleton.get_bone_name(16)=="head.x_014")
	for m:MeshInstance3D in model.find_children("*","MeshInstance3D"):
		_skin(m)
	var fixed:Basis=(global_transform.affine_inverse()*skeleton.global_transform).basis.orthonormalized()
	for i in skeleton.get_bone_count():frames.append(fixed*skeleton.get_bone_global_rest(i).basis.orthonormalized())
	for c in DUTY:_survey(c)
	snap_to("stand")

## Where the feet go in a stride, frame by frame, so that it can be fitted to any speed.
func _survey(name_:String):
	var list:=[]
	for f in Moves.CLIPS[name_][1]:
		model.position=_read(name_,f,_pose)
		for i in Moves.BONES:skeleton.set_bone_pose_rotation(i,_pose[i])
		var bones:=_bones()
		var row:=[]
		for k in 2:
			var foot:=bones*skeleton.get_bone_global_pose(LEG[k]+2)
			var ball:=bones*skeleton.get_bone_global_pose(LEG[k]+3).origin
			var turn:=foot.basis.get_rotation_quaternion()
			_arch[k]=turn.inverse()*(ball-foot.origin)
			row.append([ball,turn,_hinge(bones,LEG[k]+1),(bones*skeleton.get_bone_global_pose(LEG[k]+3)).basis.get_rotation_quaternion()])
		list.append(row)
	_road[name_]=list

func _bones()->Transform3D:return global_transform.affine_inverse()*skeleton.global_transform

## The axis a knee folds about, in his own space.
func _hinge(bones:Transform3D,calf:int)->Vector3:
	return ((bones.basis*skeleton.get_bone_global_pose(calf).basis).orthonormalized()*(frames[calf].transposed()*Vector3.RIGHT)).normalized()

func _skin(m:MeshInstance3D):
	var src:StandardMaterial3D=m.get_active_material(0)
	var part:=src.resource_name
	if part=="EyeReflect":
		# The source's translucent eye shell would mask the lit irises.
		m.visible=false
		return
	if part in ["Head","Teeth","Tongue","Mouth"]:
		m.mesh=load("res://assets/gamma/pose_"+part+".res")
		facial.append(m)
		if part=="Head":head=m
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://assets/gamma/gamma_skin.gdshader")
	mat.set_shader_parameter("albedo_tex",src.albedo_texture)
	mat.set_shader_parameter("normal_tex",src.normal_texture)
	mat.set_shader_parameter("rough_tex",src.roughness_texture)
	# The original teeth and tongue were lit as if outside the face.
	var tint:Color=src.albedo_color
	if part=="Teeth":tint=Color("a69982")
	elif part=="Tongue":tint=Color("74393f")
	elif part=="Mouth":tint=Color("351619")
	mat.set_shader_parameter("tint",tint)
	mat.set_shader_parameter("roughness",src.roughness)
	mat.set_shader_parameter("relief",.84 if src.normal_texture else 0.)
	mat.set_shader_parameter("part",{"Head":5,"Body":1,"Hair":2,"Iris":3,"Pupil":4,"Sclera":4}.get(part,0))
	m.material_override=mat
	# Vertices are in centimetres under the imported root's axis conversion.
	m.custom_aabb=AABB(Vector3(-190.,-175.,-100.),Vector3(380.,350.,430.))
	surfaces.append(m)

## One leg at one moment of the stride. The part on the ground is stretched or squeezed to the time it has
## at this speed, and its length to the ground covered, so the sole never slips.
func _path(name_:String,k:int)->Array:
	var p:=fposmod(gait+.5*k,1.)
	var keyed:float=DUTY[name_]
	p=p/_duty*keyed if p<_duty else keyed+(p-_duty)/(1.-_duty)*(1.-keyed)
	# the right foot lands half a stride after the left one
	var c:Array=Moves.CLIPS[name_]
	var list:Array=_road[name_]
	var at:float=fposmod(p-.5*k,1.)*c[1]
	var a:Array=list[int(at)%list.size()][k]
	var b:Array=list[(int(at)+1)%list.size()][k]
	var u:=at-floorf(at)
	var ball:Vector3=a[0].lerp(b[0],u)
	ball.z*=_travel/(keyed*c[1]/float(Moves.RATE)*c[2])
	return [ball,a[1].slerp(b[1],u),a[2].lerp(b[2],u),a[3].slerp(b[3],u)]

func _mixed(a:Array,b:Array,u:float)->Array:
	return [a[0].lerp(b[0],u),a[1].slerp(b[1],u),a[2].lerp(b[2],u),a[3].slerp(b[3],u)]

## Standing, each sole stays where it was put while the clip has it on the ground. When the body has
## moved away from it, it takes a step.
func _stand(dt:float,k:int,ankle:Vector3,ball:Vector3):
	var turn:=global_transform.basis.orthonormalized()
	var low:=minf(ball.y-BALL,ankle.y-ANKLE)
	ball=global_transform*ball
	if _stepping[k]<1.:
		_stepping[k]=minf(1.,_stepping[k]+dt/(.13 if clip in ["throw","hook","clap","land"] else .25))
		var u:float=_stepping[k]
		_off[k]=_from[k]*(1.-u*u*(3.-2.*u))+turn.y*.3*sin(PI*u)
		if u>=1.:
			_spot[k]=ball
			_down[k]=true
			tread.emit(k==0)
		return
	if low>.05 or _loose: # the clip lifts this foot, or he is still coming down
		_off[k]*=exp(-dt*12.)
		_down[k]=false
		return
	if !_down[k]:
		_down[k]=true
		_spot[k]=ball+_off[k]
		if clip!="" and time>.12:tread.emit(k==0)
	var y:float=_off[k].y*exp(-dt*24.)
	_off[k]=_spot[k]-ball
	_off[k].y=y
	var far:=Vector2(_off[k].x,_off[k].z).length()
	if far>3.4:
		_spot[k]=ball
		_off[k]=Vector3.ZERO
	elif far>(.36 if clip!="" else .46) and _stepping[1-k]>=1.:
		_from[k]=_off[k]
		_stepping[k]=0.

func _legs(dt:float):
	var bones:=_bones()
	var home:=global_transform.basis.inverse()
	var stride:=_run>.5
	var free:bool=!stride and (aloft or (clip if clip!="" else hold) in AIR)
	if free:
		_loose=true
		_down=[false,false]
		_stepping=[1.,1.]
	elif _gap_left<=0. or stride:_loose=false
	var fast:=smoothstep(7.,24.,pace/global_basis.x.length())
	var goals:=[]
	var drop:=0.
	var moved:=false
	for k in 2:
		var hip:=bones*skeleton.get_bone_global_pose(LEG[k]).origin
		var foot:=bones*skeleton.get_bone_global_pose(LEG[k]+2)
		var ankle:=foot.origin
		var way:=[ankle,foot.basis.get_rotation_quaternion(),_hinge(bones,LEG[k]+1),(bones*skeleton.get_bone_global_pose(LEG[k]+3)).basis.get_rotation_quaternion()]
		if _run>.01:
			var path:=_path(_kind if _kind else "walk",k)
			if !_kind and fast>.01:path=_mixed(path,_path("run",k),fast)
			path[0]=path[0]-path[1]*_arch[k] if stride else ankle
			way=_mixed(way,path,_run)
			if stride:
				way[0]=path[0]
				# taking over from the stand, the foot is brought in from where it was
				if !_striding:_from[k]=home.inverse()*(ankle-path[0])+_off[k]
				_from[k]*=exp(-dt*13.)
				_off[k]=home.inverse()*(path[0]-ankle)+_from[k]
				way[0]+=home*_from[k]
				_spot[k]=global_transform*(bones*skeleton.get_bone_global_pose(LEG[k]+3).origin)+_off[k]
				_down[k]=true
				_stepping[k]=1.
		if !stride:
			if free:_off[k]*=exp(-dt*12.)
			elif dt>0.:_stand(dt,k,ankle,bones*skeleton.get_bone_global_pose(LEG[k]+3).origin)
			way[0]=ankle+home*_off[k]
		if !free: # between two poses a foot turns and travels on its own terms: keep its ball out of the road
			way[0].y+=maxf(0.,BALL-way[0].y-(way[1]*_arch[k]).y)
		if way[0].distance_squared_to(ankle)>1e-6 or _run>.01:moved=true
		drop=maxf(drop,_short(hip,way[0]))
		goals.append([hip,way])
	_striding=stride
	# only what the clip itself does not ask for: he reaches for the ground, not for the air
	_sink=lerpf(_sink,minf(drop,.6) if moved and !free else 0.,1.-exp(-dt*28.))
	if !moved and _sink<.001:return
	model.position.y-=_sink
	for k in 2:_leg(k,goals[k][0]-Vector3.UP*_sink,goals[k][1],bones)

## Hip and knee solved for an ankle in his own space. The foot keeps its own angle and the knee its side.
func _leg(k:int,hip:Vector3,way:Array,bones:Transform3D):
	var i:int=LEG[k]
	var turn:=bones.basis.orthonormalized()
	var thigh:=turn*skeleton.get_bone_global_pose(i).basis.orthonormalized()
	var calf:=turn*skeleton.get_bone_global_pose(i+1).basis.orthonormalized()
	var over:=turn*skeleton.get_bone_global_pose(1).basis.orthonormalized()
	var knee:=(bones*skeleton.get_bone_global_pose(i+1).origin)-(bones*skeleton.get_bone_global_pose(i).origin)
	var shin:=(bones*skeleton.get_bone_global_pose(i+2).origin)-(bones*skeleton.get_bone_global_pose(i+1).origin)
	var was:=_hinge(bones,i+1)
	var to:Vector3=way[0]-hip
	var d:=clampf(to.length(),.42,THIGH+CALF-.004)
	var line:=to.normalized()
	var axis:Vector3=way[2]
	axis=(axis-line*axis.dot(line)).normalized()
	var fore:=axis.cross(line)
	var c:=(THIGH*THIGH+d*d-CALF*CALF)/(2.*THIGH*d)
	var up:=line*c+fore*sqrt(maxf(0.,1.-c*c))
	var down:=(line*d-up*THIGH).normalized()
	thigh=_swing(was,knee,axis,up)*thigh
	calf=_swing(was,shin,axis,down)*calf
	skeleton.set_bone_pose_rotation(i,(over.transposed()*thigh).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(i+1,(thigh.transposed()*calf).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(i+2,(calf.transposed()*Basis(way[1])).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(i+3,(way[1].inverse()*way[3]).normalized())

## The turn that takes one bone and its hinge to another.
func _swing(axis:Vector3,bone:Vector3,axis_to:Vector3,bone_to:Vector3)->Basis:
	return _square(axis_to,bone_to)*_square(axis,bone).transposed()

func _square(axis:Vector3,bone:Vector3)->Basis:
	bone=bone.normalized()
	var x:=(axis-bone*axis.dot(bone)).normalized()
	return Basis(x,-bone,bone.cross(x))

## How far the hip must come down before the foot can touch its mark.
func _short(hip:Vector3,ankle:Vector3)->float:
	var span:=THIGH+CALF-.02
	var flat:=Vector2(hip.x-ankle.x,hip.z-ankle.z).length()
	return maxf(0.,hip.y-ankle.y-sqrt(maxf(.04,span*span-flat*flat)))

func _tip(i:int)->Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(i).origin)

func palm(right:=true)->Vector3:
	return (_tip(21)+_tip(30))*.5 if right else (_tip(45)+_tip(54))*.5

func face()->Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(16)*Vector3(0.,12.,16.))

func furnace()->Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(16)*Vector3(0.,4.-jaw*2.6,20.))

func _deform(dt:float):
	for i in Moves.BONES:skeleton.set_bone_pose_rotation(i,_pose[i])
	model.position=_hip
	_legs(dt)
	_expression(dt)

func _expression(dt:float):
	var breathe:=.032*(1.+sin(clock*3.7))
	var gap:=maxf(maw*(.96+.04*sin(clock*31.)),breathe)
	jaw=lerpf(jaw,gap,1.-exp(-dt*20.))
	for m in facial:m.set_blend_shape_value(0,jaw)
	head.set_blend_shape_value(1,clampf(.36+rage*.6,0.,1.)*(1.-jaw))
	var state:=Vector4(dissolve,flash,rage,jaw)
	for m in surfaces:m.set_instance_shader_parameter("gamma_state",state)

func _stone(light:Color,dark:Color,grain:float)->StandardMaterial3D:
	var noise:=FastNoiseLite.new()
	noise.seed=_rng.randi()
	noise.frequency=.045
	noise.fractal_octaves=6
	noise.fractal_gain=.62
	var tone:=Gradient.new()
	tone.colors=PackedColorArray([dark,light.lerp(dark,.35),light])
	tone.offsets=PackedFloat32Array([.18,.5,.86])
	var m:=StandardMaterial3D.new()
	for normal in [false,true]:
		var t:=NoiseTexture2D.new()
		t.width=256
		t.height=256
		t.seamless=true
		t.noise=noise
		if normal:
			t.as_normal_map=true
			t.bump_strength=9.
			m.normal_enabled=true
			m.normal_texture=t
		else:
			t.color_ramp=tone
			m.albedo_texture=t
	m.roughness=.93
	m.uv1_triplanar=true
	m.uv1_scale=Vector3.ONE*grain
	return m

func _mesh(to:Node3D,mats:Array,rocks:Array,rods:Array):
	var tools:=[]
	for i in 4:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append([st,0])
	for r in rocks:
		_rock(tools[r[0]][0],r[1],r[2],deg_to_rad(r[3]))
		tools[r[0]][1]+=1
	for r in rods:
		_rod(tools[2][0],r[0],r[1],r[2])
		tools[2][1]+=1
	var mesh:ArrayMesh=null
	for i in 4:
		if tools[i][1]==0:continue
		tools[i][0].set_material(mats[i])
		mesh=tools[i][0].commit(mesh)
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	to.add_child(node)

# A broken block: a box of 26 points with its corners knocked in, each nudged a little, flat shaded.
func _rock(st:SurfaceTool,middle:Vector3,size:Vector3,tilt:float):
	var turn:=Basis(Vector3.BACK,tilt)*Basis(Vector3.UP,_rng.randf_range(-.16,.16))
	var at:={}
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			for z in [-1,0,1]:
				var v:=Vector3(x,y,z)
				var pull:float=[1.,1.04,.97,.84][absi(x)+absi(y)+absi(z)]
				at[Vector3i(x,y,z)]=middle+turn*(v*size*.5*pull+Vector3(_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.))*size*.055)
	for axis in 3:
		for side in [-1,1]:
			for u in [-1,0]:
				for w in [-1,0]:
					var quad:=[]
					for c in [[u,w],[u+1,w],[u+1,w+1],[u,w+1]]:
						var k:=Vector3i.ZERO
						k[axis]=side
						k[(axis+1)%3]=c[0]
						k[(axis+2)%3]=c[1]
						quad.append(at[k])
					for t in [[0,1,2],[0,2,3]]:_face(st,quad[t[0]],quad[t[1]],quad[t[2]],middle)

func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,inside:Vector3):
	var n:=(b-a).cross(c-a).normalized()
	if n.dot((a+b+c)/3.-inside)<0.:
		n=-n
		var keep:=b
		b=c
		c=keep
	for p in [a,c,b]: # clockwise is the front
		st.set_normal(n)
		st.add_vertex(p)

# Rebar, bent once on the way.
func _rod(st:SurfaceTool,a:Vector3,b:Vector3,r:float):
	var bend:=(a+b)*.5+Vector3(_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.))*a.distance_to(b)*.13
	for leg in [[a,bend],[bend,b]]:
		var d:Vector3=(leg[1]-leg[0]).normalized()
		var x:=d.cross(Vector3.RIGHT if absf(d.x)<.8 else Vector3.UP).normalized()
		var y:=d.cross(x)
		for i in 5:
			var p:=x.rotated(d,TAU*i/5.)*r
			var q:=x.rotated(d,TAU*(i+1)/5.)*r
			var mid:Vector3=(leg[0]+leg[1])*.5
			_face(st,leg[0]+p,leg[0]+q,leg[1]+q,mid)
			_face(st,leg[0]+p,leg[1]+q,leg[1]+p,mid)
