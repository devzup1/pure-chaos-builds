extends RefCounted
## Active bodies run only for nearby impacts. The street crowd keeps its baked GPU
## animation. One extra bone texture lets a thrown pedestrian stay in its batch.
## Blows, struggles, guns and leaps are clips from anim/live.py, mixed here bone by bone.
const Bind=preload("res://npc_bind.gd")
const Moves=preload("res://assets/people/moves.gd")
const ROWS=44   # live rows: thrown bodies first, then everyone holding a gun
const BODIES=19
const LIVE=8192
const REST=96 # more rows for people who stay down, each written once
const JOINTS=[0,4,5,7,8,9,11,12,13,14,15,16,17,18,19,20,21]
const RAD=[.158,0.,0.,0.,.13,.152,0.,.105,.078,.075,0.,.105,.078,.075,.117,.088,.077,.044,.117,.088,.077,.044]
const LIMBS=[7,11,14,18]
const LINKS=[[0,4],[4,5],[7,11],[4,7],[4,11],[0,7],[0,11],[0,14],[0,18],[14,18],[14,11],[18,7],[14,7],[18,11],[7,8],[8,9],[11,12],[12,13],[14,15],[15,16],[16,17],[18,19],[19,20],[20,21]]
var atlas:Image
var texture:ImageTexture
var rigs:Array=[]
var count=0
var row=0
var clock=0.
var resting:={}
var _lying:=[null,null] # how the last man and woman came to rest
var _dirty:=false
var rows_written=0
var space:=Basis.IDENTITY
class Rig:
	var base:Array[Transform3D]=[]
	var bind:Array=[]
	var rest=PackedVector3Array()
	var length=PackedFloat32Array()
	var moves:Image
	var frame:Basis
	var table:Dictionary
	var poses:={} # row of the move texture -> every bone's turn, then where the hips are
class Body:
	var rig:Rig
	var p:PackedVector3Array
	var v:PackedVector3Array
	var face:Basis
	var last:Vector3
	var up:Basis
	var time=0.
	var weight=1.
	var ground=0.

# Immutable contact data for one airborne body. No scene objects or shared
# pose scratch are touched by these jobs. Ground recoveries sample clips on
# the main thread, where their shared pose cache and joint scratch live.
class AirStep:
	var body:Body
	var count:int
	var h:float
	var free_fall:=true
	var balance:=false
	var buoyancy:float
	var slot:int
	var vel:Vector3
	var wall_time:float
	var wall_point:Vector3
	var wall_normal:Vector3
	var position:Vector3
	var size:float

var _air:Array[AirStep]=[]

func _bone(source:Image,i:int,f:int)->Transform3D:
	var a:=source.get_pixel(i*3,f)
	var b:=source.get_pixel(i*3+1,f)
	var c:=source.get_pixel(i*3+2,f)
	return Transform3D(Basis(Vector3(a.r,b.r,c.r),Vector3(a.g,b.g,c.g),Vector3(a.b,b.b,c.b)),Vector3(a.a,b.a,c.a))

# ---- clips. A pose is an array: the turn of all 42 bones, then the place of the hips.

const LOWER=[0,14,15,16,17,18,19,20,21]
const ARMS=[7,8,9,22,23,24,25,26,27,28,29,30,31,11,12,13,32,33,34,35,36,37,38,39,40,41]
const OTHER=[0,1,2,3,4,5,10,11,12,13,6,7,8,9,18,19,20,21,14,15,16,17,32,33,34,35,36,37,38,39,40,41,22,23,24,25,26,27,28,29,30,31]
var _at:PackedVector3Array

func _pose(r:Rig,row_:int)->Array:
	if r.poses.has(row_):return r.poses[row_]
	var out:=[]
	for i in 42:
		var t:=_bone(r.moves,i,row_)
		out.append(t.basis.get_rotation_quaternion())
		if i==0:_at[0]=t*r.bind[0].origin
	out.append(_at[0])
	r.poses[row_]=out
	return out

func _mix(a:Array,b:Array,k:float,bones=range(42))->Array:
	if k<=0.:return a
	var out:=a.duplicate()
	for i in bones:out[i]=(a[i] as Quaternion).slerp(b[i],k)
	if bones[0]==0:out[42]=(a[42] as Vector3).lerp(b[42],k)
	return out

## A clip at a moment from 0 to 1; loops go round for ever.
func _clip(r:Rig,name:String,at:float,loop:=false)->Array:
	var c:Array=r.table[name]
	var f:float=fposmod(at,1.)*c[1] if loop else clampf(at,0.,1.)*(c[1]-1)
	var i:=int(f)
	return _mix(_pose(r,c[0]+i),_pose(r,c[0]+(i+1)%int(c[1])),f-i)

func _flip(a:Array)->Array:
	var out:=[]
	for i in 42:
		var q:Quaternion=a[OTHER[i]]
		out.append(Quaternion(q.x,-q.y,-q.z,q.w))
	out.append(a[42]*Vector3(-1.,1.,1.))
	return out

func _chain(r:Rig,pose:Array):
	_at[0]=pose[42]
	for i in range(1,42):
		var p:int=0 if i==14 or i==18 else Bind.PARENT[i]
		_at[i]=_at[p]+(pose[p] as Quaternion)*(r.bind[i].origin-r.bind[p].origin)

func _draw(r:Rig,pose:Array):
	_chain(r,pose)
	for i in 42:
		var b:=Basis(pose[i] as Quaternion)
		_write(i,Transform3D(b,_at[i]-b*r.bind[i].origin))

## The clip's own legs while standing, the legs of the street animation while walking.
func _walking(r:Rig,pose:Array,f:int,speed:float)->Array:
	var k:=smoothstep(.25,1.1,speed)
	if k<=0.:return pose
	var out:=_mix(pose,_pose(r,f),k,LOWER)
	out[1]=(out[0] as Quaternion).slerp(out[2],.5)
	return out

func _chest(p:PackedVector3Array)->Basis:
	var y=(p[4]-p[0]).normalized()
	var z=(p[11]-p[7]).cross(y).normalized()
	if z.length_squared()<.99:return Basis.IDENTITY
	return Basis(y.cross(z),y,z)

func setup(f:Texture2D,m:Texture2D):
	atlas=Image.create(126,ROWS+REST,false,Image.FORMAT_RGBAF)
	texture=ImageTexture.create_from_image(atlas)
	_at.resize(42)
	for index in 2:
		var r=Rig.new()
		r.moves=(f if index==0 else m).get_image()
		r.bind=Bind.F if index==0 else Bind.M
		r.table=Moves.F if index==0 else Moves.M
		_chain(r,_pose(r,r.table.stand[0]))
		for i in 42:
			var b:=Basis(_pose(r,r.table.stand[0])[i] as Quaternion)
			r.base.append(Transform3D(b,_at[i]-b*r.bind[i].origin))
			r.rest.append(_at[i])
		# Collision at the centre of the skull instead of its pivot.
		r.rest[5]+=Vector3.UP*.098+Vector3.FORWARD*.045
		r.frame=_chest(r.rest)
		for pair in LINKS:r.length.append(r.rest[pair[0]].distance_to(r.rest[pair[1]]))
		rigs.append(r)

func start():
	count=0

func _init_body(a,r:Rig)->Body:
	var b=Body.new()
	b.rig=r
	b.face=Basis(Vector3.UP,atan2(-a.heading.x,-a.heading.z))
	b.up=b.face
	b.last=a.vel
	b.p=r.rest.duplicate()
	b.v.resize(22)
	var axis:Vector3=(Vector3.UP.cross(a.vel)+Vector3(.5,sin(a.slot*4.1)*2.,.49)).normalized()
	var spin=axis*clampf(2.7+a.vel.length()*.132,3.,9.2)
	if a.balance:spin=b.face.x*2.6
	for i in JOINTS:
		b.p[i]=b.face*b.p[i]
		var flail=sin(a.slot*9.+i*3.4)
		b.v[i]=spin.cross(b.p[i]-b.p[0]) + b.face*Vector3(flail*.7,flail*.45,0.)
		if i in [9,13]:b.v[i]-=a.vel.limit_length(4.)*.6
		if i in [15,19]:b.v[i]-=b.face.z*1.8
		if i in [16,20]:b.v[i]+=b.face.z*1.3
	return b

func step(a,dt:float,feminine:bool,queue:=false):
	if a.broken or !a.visible or a.order=="possess" or a.grappled or !(a.free_fall or a.ragtime>0.):
		a.rig=null
		return
	if count>=BODIES:
		a.rig=null
		return
	count+=1
	if !a.rig:a.rig=_init_body(a,rigs[0 if feminine else 1])
	var b:Body=a.rig
	# Two substeps for the closest three bodies. The rest use one normal
	# 60 Hz step, subdividing only when a longer tick would lose stability.
	var count_steps=clampi(ceili(dt*(75. if count<=3 else 59.9)),1,5)
	var h=clampf(dt/count_steps,.0002,.018)
	var delta_v:Vector3=(a.vel-b.last).limit_length(16.)
	b.last=a.vel
	b.ground=clampf((a.landing_y-a.position.y)/a.size,-6.,0.) if a.free_fall else 0.
	for i in JOINTS:
		# Torso receives impulse first, then head, knees and wrists follow.
		var distal=i in [5,9,13,16,17,20,21]
		b.v[i]-=delta_v*(.41 if distal else .095)
	if queue and a.free_fall and !a.balance:
		var job:=AirStep.new()
		job.body=b
		job.count=count_steps
		job.h=h
		job.buoyancy=a.buoyancy
		job.slot=a.slot
		job.vel=a.vel
		job.wall_time=a.wall_time
		job.wall_point=a.wall_point
		job.wall_normal=a.wall_normal
		job.position=a.position
		job.size=a.size
		_air.append(job)
	else:
		for n in count_steps:_integrate(a,b,h)
	b.weight=1. if a.free_fall else smoothstep(.0,.35,a.ragtime)
	if !a.free_fall and a.ragtime<.4:
		a.rotation=Vector3(0.,atan2(-a.heading.x,-a.heading.z),0.)

func _fly(index:int):
	var job:=_air[index]
	for n in job.count:_integrate(job,job.body,job.h)

func start_airborne()->int:
	if _air.size()<2:
		if !_air.is_empty():_fly(0)
		_air.clear()
		return -1
	return WorkerThreadPool.add_group_task(_fly,_air.size(),mini(_air.size(),4),true,"Airborne poses")

func finish_airborne(task:int):
	if task<0:return
	WorkerThreadPool.wait_for_group_task_completion(task)
	_air.clear()

## Where a clip has the joints of the loose body, at a moment from 0 to 1.
func _joints(r:Rig,name:String,at:float,flipped:bool)->PackedVector3Array:
	var pose:=_clip(r,name,at)
	_chain(r,_flip(pose) if flipped else pose)
	var out:=_at.duplicate()
	out[5]+=Vector3.UP*.098+Vector3.FORWARD*.045
	return out

func _integrate(a,b:Body,h:float):
	var p=b.p
	var rest=b.rig.rest
	var old=p.duplicate()
	var t:float=b.time
	b.time+=h
	var held:bool=a.buoyancy>0.
	var rising=0. if a.free_fall else 1.-smoothstep(.07,1.10,a.ragtime)
	var landing:bool=!a.free_fall or (b.ground>-.32 and a.vel.y< -1.)
	if a.balance:
		landing=false
		rising=.63+.37*smoothstep(.16,.51,t)
	var pose=b.up
	var weight=h*h
	var age=clampf(1.-t*1.4,0.,1.)
	var center_height=.17 if landing else (.94 if held else .61+.26*age)
	var goal:PackedVector3Array=rest
	if rising>0.:
		goal=_joints(b.rig,"stagger" if a.balance else "getup",t/.58 if a.balance else rising,a.slot%2==0)
		center_height=lerpf(center_height,goal[0].y,rising)
	var focus=Vector3.UP*center_height+b.face*Vector3(goal[0].x,0.,goal[0].z)*rising
	for i in JOINTS:
		var acc=Vector3.DOWN*(19. if landing else (12. if held else 3.))
		if i==0:
			acc+=(focus-p[i])*190.-b.v[i]*18.
		elif held:
			var hang=Vector3(sin(t*3.+a.slot)*.2,0.,cos(t*4.2)*.15)
			acc+=(b.face*rest[i]+hang-p[i])*36.-b.v[i]*4.
		elif i==5:
			acc+=(p[4]+pose*(rest[5]-rest[4])-p[i])*155.
		elif i==9 or i==13:
			# Extend a hand towards an approaching floor. Shield the head in flight.
			var side=-1. if i==9 else 1.
			var brace=Vector3(side*.31,-.1,-.31)
			if landing:
				var palm=p[4]+pose*brace
				palm.y=b.ground+.065
				acc+=(palm-p[i])*48.*(1.-rising)
			else:
				var guard_pos=p[5]+pose*Vector3(.21*side,-.12,-.22)
				acc+=(guard_pos-p[i])*(14.+age*43.)+pose.x*sin(t*12.+i)*4.
		elif i==15 or i==19:
			acc+=-pose.z*(4.+age*9.)*(1.-rising)
		if rising>0.:
			acc+=(b.face*goal[i]-p[i])*310.*rising-b.v[i]*18.*rising
		p[i]+=b.v[i]*h+acc*weight
	# Solve distance constraints, limits and contacts together. The chest,
	# shoulder girdle and hips have cross-braces to resist folding in half.
	for iteration in 4:
		var n=0
		for link in LINKS:
			var u:int=link[0]
			var w:int=link[1]
			var offset=p[w]-p[u]
			var fix=offset*(.5-.5*b.rig.length[n]/maxf(.00001,offset.length()))
			p[u]+=fix
			p[w]-=fix
			n+=1
		for j in LIMBS:
			var line=p[j+2]-p[j]
			var span=line.length()
			var low=.172 if j<14 else .304
			if span<low:
				var push=line.normalized()*(low-span)
				p[j+2]+=push*.72
				p[j]-=push*.28
			# Bias knee bend towards the front, elbow bend to the rear.
			var pole=pose*Vector3(-.44 if j==7 or j==14 else .44,0.,1. if j<14 else -1.)
			var bend=(p[j+1]-(p[j]+p[j+2])*.5).dot(pole)
			if bend<-.012:p[j+1]-=pole*bend*.41
		for i in JOINTS:
			p[i].y=maxf(p[i].y,b.ground+RAD[i])
			if a.wall_time>0.:
				var depth:float=(a.position+a.size*p[i]-a.wall_point).dot(a.wall_normal)
				if depth<RAD[i]:p[i]+=a.wall_normal*(RAD[i]-depth)/a.size
	var drag:=exp(-h*(4.8 if landing else 1.9))
	for i in JOINTS:
		var v=(p[i]-old[i])/h
		if p[i].y<=b.ground+RAD[i]+.002:
			v.x*=.67
			v.z*=.67
			v.y=maxf(0.,v.y)
		b.v[i]=v.limit_length(11.)*drag
	b.up=_chest(p)*b.rig.frame.transposed()

func begin():
	row=0

func finish():
	if row or _dirty:texture.update(atlas)
	_dirty=false
	rows_written=row

func _write(i:int,t:Transform3D):
	t=Transform3D(space*t.basis,space*t.origin)
	var b=t.basis
	atlas.set_pixel(i*3,row,Color(b.x.x,b.y.x,b.z.x,t.origin.x))
	atlas.set_pixel(i*3+1,row,Color(b.x.y,b.y.y,b.z.y,t.origin.y))
	atlas.set_pixel(i*3+2,row,Color(b.x.z,b.y.z,b.z.z,t.origin.z))

func _swing(from:Vector3,to:Vector3)->Basis:
	if minf(from.length_squared(),to.length_squared())<.000001:return Basis.IDENTITY
	return Basis(Quaternion(from.normalized(),to.normalized()).normalized())

func _segment(i:int,r:Rig,rot:Basis,point:Vector3)->Transform3D:
	var fix=Transform3D(rot,point-rot*r.rest[i])
	_write(i,fix*r.base[i])
	return fix

func _arm(i:int,r:Rig,torso:Basis,shoulder:Vector3,elbow:Vector3,wrist:Vector3,curl:float):
	var rest=r.rest
	var arm=_swing(torso*(rest[i+1]-rest[i]),elbow-shoulder)*torso
	var fore=_swing(arm*(rest[i+2]-rest[i+1]),wrist-elbow)*arm
	var fix=_segment(i,r,arm,shoulder)
	fix=_segment(i+1,r,fore,fix*rest[i+1])
	fix=_segment(i+2,r,fore,fix*rest[i+2])
	var first=22 if i==7 else 32
	for j in range(first,first+10,2):
		var finger=fix
		for k in [j,j+1]:
			if curl>0.:
				var axis=(rest[first+8]-rest[first+2]).normalized()*(1. if i==7 else -1.)
				var rot=Basis(fore*axis,curl*(.47 if j==first else 1.29))
				var joint:Vector3=finger*rest[k]
				finger=Transform3D(rot,joint-rot*joint)*finger
			_write(k,finger*r.base[k])

func _rag(b:Body):
	var r=b.rig
	var p=b.p
	var rest=r.rest
	var chest=Transform3D(b.up,p[0]-b.up*rest[0])
	for i in [0,1,2,3,4,6,10]:_write(i,chest*r.base[i])
	var turn=_swing(b.up*(rest[5]-rest[4]),p[5]-p[4])
	turn=Basis(Quaternion.IDENTITY.slerp(turn.get_rotation_quaternion(),.54))
	var root:Vector3=chest*r.base[5]*r.bind[5].origin
	_write(5,Transform3D(turn,root-turn*root)*chest*r.base[5])
	for i in [7,11]:
		_arm(i,r,b.up,chest*rest[i],p[i+1],p[i+2],.1)
	for i in [14,18]:
		var hip=chest*rest[i]
		var thigh=_swing(b.up*(rest[i+1]-rest[i]),p[i+1]-hip)*b.up
		var shin=_swing(thigh*(rest[i+2]-rest[i+1]),p[i+2]-p[i+1])*thigh
		var foot=_swing(shin*(rest[i+3]-rest[i+2]),p[i+3]-p[i+2])*shin
		var fix=_segment(i,r,thigh,hip)
		fix=_segment(i+1,r,shin,fix*rest[i+1])
		fix=_segment(i+2,r,foot,fix*rest[i+2])
		_write(i+3,fix*r.base[i+3])

## Blows and struggles. The strikes land when possession.gd says they do.
func _fight(a,r:Rig,f:int):
	var beat:float=clock+a.slot*.37
	var pose:Array
	if a.punch_t>0.:pose=_clip(r,"pummel" if a.grappling else "punch" if a.punch_side>0 else "hook",1.-a.punch_t/.39)
	elif a.grappling:pose=_clip(r,"clinch",beat*.5,true)
	elif a.grappled:pose=_clip(r,"caught",beat*.625,true)
	if a.recoil>0.:
		var at:=1.-clampf(a.recoil/.31,0.,1.)
		var hurt:=_clip(r,"flinch",at)
		pose=_mix(pose,hurt,smoothstep(0.,.12,at)*(1.-smoothstep(.45,1.,at))) if pose else hurt
	_draw(r,_walking(r,pose,f,a.speed))

# The gun from the right wrist, along the line of fire
const HOLDS={pistol=Vector3(0.,.05,-.09),smg=Vector3(0.,.05,-.08),rifle=Vector3(0.,.05,-.08),law=Vector3(0.,.13,.02)}
const LOW=-.7156 # how far a lowered barrel dips

## A gun in both hands, raised or carried low. The legs walk, or fold behind cover.
func _aim(a,r:Rig,f:int):
	var hold:String="rifle" if a.arm=="smg" else a.arm
	var beat:float=(clock+a.slot*.37)/3.
	var up:float=smoothstep(0.,1.,a.raised)
	var pose:=_clip(r,hold,beat,true) if up>0. else _clip(r,hold+"_low",beat,true)
	if up>0. and up<1.:pose=_mix(_clip(r,hold+"_low",beat,true),pose,up)
	if a.duck>.03 and a.speed<.6:
		var k:float=smoothstep(0.,1.,a.duck)
		pose=_mix(pose,_clip(r,"kneel",k),smoothstep(0.,.25,k),LOWER)
		pose[1]=(pose[0] as Quaternion).slerp(pose[2],.5)
	else:pose=_walking(r,pose,f,a.speed)
	pose=pose.duplicate()
	# Aim up or down: the back takes part of the angle, the arms the rest, the kick runs through both.
	var tilt:float=a.pitch*up
	var back:=Quaternion(Vector3.RIGHT,tilt*.42+a.jolt*.05)
	var arms:=Quaternion(Vector3.RIGHT,tilt+a.jolt*.07)
	pose[2]=Quaternion(Vector3.RIGHT,tilt*.2)*pose[2]
	for i in [3,4,6,10]:pose[i]=back*pose[i]
	pose[5]=Quaternion(Vector3.RIGHT,tilt*.75)*pose[5]
	for i in ARMS:pose[i]=arms*pose[i]
	_draw(r,pose)
	var line:=Basis(Vector3.RIGHT,lerpf(LOW,tilt,up)+a.jolt*.07)
	a.grip=Transform3D(line,_at[13]+line*HOLDS[a.arm]+Vector3(0.,.006,.03)*a.jolt)

## A possessed body off the ground: push-off, top, drop, reaching for the floor, and the crouch that takes the landing.
## The same skeleton hangs open-armed while chaos magic builds up in it.
func _leap(a,r:Rig):
	var pose:Array
	if a.surge>0.:
		pose=_clip(r,"surge",smoothstep(0.,.7,a.surge)).duplicate()
		var shake:float=a.surge*a.surge*.05
		for i in [2,3,4,5,7,8,11,12]:pose[i]=Quaternion.from_euler(Vector3(randfn(0.,shake),0.,randfn(0.,shake)))*pose[i]
	elif a.free_fall:
		var fast:float=-a.vel.y
		var at:=remap(clampf(fast,-5.,0.),-5.,0.,0.,.4)+remap(clampf(fast,0.,6.),0.,6.,0.,.32)
		var brace:=smoothstep(0.,3.,fast)*(1.-smoothstep(.25,.6+.16*maxf(0.,fast),a.position.y-a.landing_y))
		pose=_clip(r,"leap",at)
		var wild:=smoothstep(8.,17.,fast)
		if wild>0.:pose=_mix(pose,_clip(r,"flail",a.airborne*(1.2+.7*wild),true),wild)
		if brace>0.:pose=_mix(pose,_clip(r,"leap",1.),brace)
	else:
		var age:float=1.-a.squat
		pose=_mix(_clip(r,"soft",age),_clip(r,"land",age),a.hard)
	_draw(r,_flip(pose) if a.slot%2 else pose)

## Keeps the pose of someone who came to rest, so nothing has to simulate it any more.
func settle(a,feminine:bool)->bool:
	var sex=0 if feminine else 1
	var free=0
	while resting.has(free):free+=1
	if free>=REST or !a.rig and !_lying[sex]:return false
	if a.rig:
		var turned:Basis=a.rig.face.transposed()
		var p=a.rig.p.duplicate()
		for i in p.size():p[i]=turned*p[i]
		_lying[sex]=[p,turned*a.rig.up]
	else:
		a.rotation.x=0.
		a.rig=_init_body(a,rigs[sex])
		for i in a.rig.p.size():a.rig.p[i]=a.rig.face*_lying[sex][0][i]
		a.rig.up=a.rig.face*_lying[sex][1]
	a.rig.weight=1.
	a.rig.v.fill(Vector3.ZERO)
	resting[free]=true
	a.still=ROWS+free
	var keep=row
	row=a.still
	space=a.rig.face.transposed()
	_rag(a.rig)
	row=keep
	_dirty=true
	return true

func release(a):
	resting.erase(a.still-ROWS)
	a.still=-1

func render(a,feminine:bool,frame:int)->int:
	if a.still>=0:return LIVE+a.still
	if row>=ROWS:return -1
	space=a.rig.face.transposed() if a.rig else Basis.IDENTITY
	if a.rig:_rag(a.rig)
	elif a.aloft>0.:_leap(a,rigs[0 if feminine else 1])
	elif a.punch_t>0. or a.grappling or a.grappled or a.recoil>0.:_fight(a,rigs[0 if feminine else 1],frame)
	elif a.arm!="":_aim(a,rigs[0 if feminine else 1],frame)
	else:return -1
	row+=1
	return LIVE+row-1

