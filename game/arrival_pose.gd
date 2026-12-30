extends RefCounted
## The standing part of the 2.9.1 arrival. Drives the same skeleton as the
## combat player, but only while the transformation cinematic is running.
const JOINTS={pel=24.,spi=20.,che=18.,hea=14.,
	aL=17.,eL=14.,hL=11.,aR=17.,eR=14.,hR=11.,
	lL=22.,kL=20.,fL=18.,lR=22.,kR=20.,fR=18.}
const POSES={
	stand={pel=Vector3(-4,0,0),spi=Vector3(-17,2,0),che=Vector3(-19,4,0),hea=Vector3(31,-4,0),aL=Vector3(17,4,-22),eL=Vector3(34,0,0),hL=Vector3(10,0,0),aR=Vector3(9,-4,25),eR=Vector3(40,0,0),hR=Vector3(12,0,0),lL=Vector3(26,0,-12),kL=Vector3(-42,0,0),fL=Vector3(16,0,10),lR=Vector3(16,0,14),kR=Vector3(-44,0,0),fR=Vector3(28,0,-10),at=Vector3(0,-.16,0)},
	kneel={spi=Vector3(-34,0,0),che=Vector3(-30,0,0),hea=Vector3(-6,0,0),aL=Vector3(44,0,-20),eL=Vector3(18,0,0),hL=Vector3(26,0,0),lL=Vector3(84,0,-12),kL=Vector3(-104,0,0),fL=Vector3(20,0,0),lR=Vector3(14,0,10),kR=Vector3(-96,0,0),fR=Vector3(40,0,0),at=Vector3(0,-.59,0)},
	roar_in={spi=Vector3(-36,0,0),che=Vector3(-34,0,0),hea=Vector3(-22,0,0),aL=Vector3(48,24,2),eL=Vector3(74,0,0),lL=Vector3(48,0,-12),kL=Vector3(-78,0,0),fL=Vector3(30,0,0),at=Vector3(0,-.43,.1)},
	roar={spi=Vector3(6,0,0),che=Vector3(12,0,0),hea=Vector3(-10,0,0),aL=Vector3(-30,0,-55),eL=Vector3(72,0,0),hL=Vector3(-12,80,0),lL=Vector3(14,0,-15),kL=Vector3(-30,0,0),fL=Vector3(14,0,12),at=Vector3(0,-.09,0)},
	clap_in={spi=Vector3(10,0,0),che=Vector3(20,0,0),hea=Vector3(4,0,0),aL=Vector3(52,0,-104),eL=Vector3(14,0,0),lL=Vector3(26,0,-14),kL=Vector3(-50,0,0),fL=Vector3(22,0,10),at=Vector3(0,-.18,.1)},
	clap={spi=Vector3(-22,0,0),che=Vector3(-20,0,0),hea=Vector3(20,0,0),aL=Vector3(98,-23,4),eL=Vector3(16,0,0),hL=Vector3(0,0,-24),lL=Vector3(30,0,-14),kL=Vector3(-56,0,0),fL=Vector3(24,0,10),at=Vector3(0,-.22,-.2)},
	quake={spi=Vector3(-62,0,0),che=Vector3(-44,0,0),hea=Vector3(34,0,0),aL=Vector3(99,0,2),eL=Vector3(4,0,0),hL=Vector3(-10,0,0),lL=Vector3(92,0,-18),kL=Vector3(-136,0,0),fL=Vector3(44,0,10),at=Vector3(0,-1.20,-.1)},
	hunch={spi=Vector3(-46,-6,0),che=Vector3(-44,-8,0),hea=Vector3(-30,0,0),aL=Vector3(64,38,4),eL=Vector3(104,0,0),hL=Vector3(24,0,0),lL=Vector3(62,0,-14),kL=Vector3(-96,0,0),fL=Vector3(34,0,10),at=Vector3(0,-.62,.12)},
	arch={spi=Vector3(16,0,0),che=Vector3(24,0,0),hea=Vector3(34,0,0),aL=Vector3(-34,0,-62),eL=Vector3(58,0,0),hL=Vector3(-26,80,0),lL=Vector3(12,0,-17),kL=Vector3(-34,0,0),fL=Vector3(22,0,12),at=Vector3(0,-.16,.12)},
	clap_out={spi=Vector3(-30,0,0),che=Vector3(-26,0,0),hea=Vector3(32,0,0),aL=Vector3(84,0,-44),eL=Vector3(34,0,0),hL=Vector3(-22,0,0),lL=Vector3(40,0,-15),kL=Vector3(-70,0,0),fL=Vector3(30,0,10),at=Vector3(0,-.42,-.26)},
	roar_hi={spi=Vector3(12,7,0),che=Vector3(20,9,0),hea=Vector3(2,-12,0),aL=Vector3(-22,0,-70),eL=Vector3(84,0,0),hL=Vector3(-18,80,0),lL=Vector3(18,0,-17),kL=Vector3(-40,0,0),fL=Vector3(22,0,12),at=Vector3(0,-.16,.08)},
	quake_up={spi=Vector3(30,0,0),che=Vector3(38,0,0),hea=Vector3(-8,0,0),aL=Vector3(149,0,-6),eL=Vector3(48,0,0),hL=Vector3(32,0,0),lL=Vector3(-6,0,-15),kL=Vector3(-18,0,0),fL=Vector3(-14,0,8),at=Vector3(0,.12,.3)},
	quake_deep={spi=Vector3(-70,0,0),che=Vector3(-52,0,0),hea=Vector3(24,0,0),aL=Vector3(94,0,-6),eL=Vector3(24,0,0),hL=Vector3(14,0,0),lL=Vector3(98,0,-18),kL=Vector3(-146,0,0),fL=Vector3(48,0,10),at=Vector3(0,-1.3,-.04)}
}
const CLIPS={
	roar=[[.55,"roar_in","wind"],[.72,"roar_in","io"],[.98,"roar","back"],[1.75,"roar_hi","io"],[2.45,"roar","io"],[2.9,"roar_hi","io"],[3.5,"stand","io"]],
	clap=[[.62,"clap_in","wind"],[.95,"clap_in","io"],[1.13,"clap","hit"],[1.27,"clap","io"],[1.5,"clap_out","back"],[1.95,"clap_out","io"],[2.6,"stand","io"]],
	grow=[[.3,"arch","back"],[.84,"hunch","wind"],[1.02,"quake_up","io"],[1.2,"quake","hit"],[1.52,"quake_deep","out"],[1.92,"arch","back"],[2.4,"stand","io"]]
}
const LAG={spi=.018,che=.04,hea=.055,aL=.045,aR=.045,eL=.075,eR=.075,hL=.105,hR=.105}
const TAIL:=.105
const THIGH:=.96
const CALF:=.724
const ANKLE:=.378

var actor
var model:Node3D
var skeleton:Skeleton3D
var frames:Array[Basis]=[]
var inv:Array[Basis]=[]
var fingers:=[]
var curl:=.7
var angle:={}
var spin:={}
var body:=Vector3.ZERO
var body_v:=Vector3.ZERO
var clip:=""
var hold:="kneel"
var time:=0.
var from:={}
var _last:=0
var _plant:=0.
var _breath:=0.
var _sink:=0.
var _feet:=[Vector3.ZERO,Vector3.ZERO]  # in the world, left then right
var _from_feet:=[Vector3.ZERO,Vector3.ZERO]
var _stepping:=[1.,1.]

func _init(rig):
	actor=rig
	model=rig.model
	skeleton=rig.skeleton
	_axes()
	snap_to("kneel")

static func pose(name_:String,joint:String)->Vector3:
	var p:Dictionary=POSES[name_]
	if p.has(joint):return p[joint]
	if joint.ends_with("R") and p.has(joint.left(1)+"L"):return p[joint.left(1)+"L"]*Vector3(1,-1,-1)
	return Vector3.ZERO

func play(name_:String):
	clip=name_
	time=0.
	_last=0
	from=angle.duplicate()
	from.at=body


func _want(joint:String)->Vector3:
	if clip=="":return _pose_of(hold,joint)
	var late:float=LAG.get(joint,0.)
	var was:Vector3=from[joint]
	var t0:=0.
	var t:=maxf(0.,time-late)
	for key in CLIPS[clip]:
		var goal:=_pose_of(key[1],joint)
		if t<key[0]:return was.lerp(goal,actor.bezier((t-t0)/(key[0]-t0),actor.EASE[key[2]]))
		was=goal
		t0=key[0]
	return was

func _pose_of(name_:String,joint:String)->Vector3:
	return POSES[name_].get("at",Vector3.ZERO) if joint=="at" else pose(name_,joint)

func animate(dt:float):
	var rage:float=actor.rage
	var clock:float=actor.clock
	_breath+=dt*(1.6+2.*rage)
	if clip!="":
		time+=dt
		var beats:Array=actor.BEATS[clip]
		if _last<beats.size() and time>=beats[_last]:
			_last+=1
			actor.beat.emit(clip,_last)
		if time>=CLIPS[clip][-1][0]+TAIL:
			hold=CLIPS[clip][-1][1]
			clip=""
	var idle:=(1. if hold=="stand" else .35) if clip=="" else 0.
	var slow:=_breath*.33
	for j in JOINTS:
		var goal:=_want(j)
		var s:=-1. if j.ends_with("L") else 1.
		match j.left(1):
			"a":goal+=Vector3(2.6*sin(slow-.5+s*.4),0.,s*3.*sin(_breath-.55))*idle
			"e":goal.x+=3.4*sin(slow-.9+s*.4)*idle
			"h":goal.x+=3.*sin(_breath-1.1)*idle
		match j:
			"pel":goal.z-=2.6*sin(slow)*idle
			"spi":goal+=Vector3(1.4*sin(_breath-.2),0.,2.4*sin(slow-.35))*idle
			"che":goal+=Vector3(3.6*sin(_breath),1.6*sin(slow-.6),0.)*idle
			"hea":goal+=Vector3(-2.6*sin(_breath-.7),3.*sin(slow*.7),0.)*idle
		if rage>0. and clip in ["roar","grow"]:
			var strain:=Vector3(sin(clock*31.),sin(clock*27.+s),sin(clock*38.4+s))
			var weight:=1.3 if j in ["che","spi","hea"] else .65
			goal+=strain*weight*rage*(2.2 if clip=="grow" else 1.)
			if clip=="roar" and j=="hea":
				goal.x-=10.*smoothstep(.95,1.62,time)
				goal.y+=6.*sin((time-1.)*3.)
		_spring(j,goal,dt)
	var at:=_want("at")
	at+=Vector3(.085*sin(slow),.02*sin(_breath),0.)*idle
	var substeps:=maxi(2,ceili(dt*40.))
	for i in substeps:
		body_v+=((at-body)*380.-body_v*30.)*dt/substeps
		body+=body_v*dt/substeps
	_deform(dt)

func _spring(j:String,goal:Vector3,dt:float):
	var w:float=JOINTS[j]*(1.5 if clip=="clap" else 1.)
	var damping:=.62
	var steps:=maxi(2,ceili(dt*w/.52))
	var h:=dt/steps
	for i in steps:
		spin[j]+=((goal-angle[j])*w*w-spin[j]*2.*damping*w)*h
		angle[j]+=spin[j]*h

func snap_to(name_:String):
	hold=name_
	clip=""
	for j in JOINTS:
		angle[j]=pose(name_,j)
		spin[j]=Vector3.ZERO
	body=POSES[name_].get("at",Vector3.ZERO)
	body_v=Vector3.ZERO
	_sink=0.
	_stepping=[1.,1.]
	_plant=0.
	_deform(0.)

func _axes():
	var fixed:Basis=(actor.global_transform.affine_inverse()*skeleton.global_transform).basis.orthonormalized()
	var child:={2:3,3:4,7:8,8:9,19:20,20:21,21:30,43:44,44:45,45:54}
	for i in skeleton.get_bone_count():
		var b:=skeleton.get_bone_global_rest(i)
		var align:=Basis.IDENTITY
		if child.has(i):
			var d:=fixed*(skeleton.get_bone_global_rest(child[i]).origin-b.origin)
			align=Basis(Quaternion(d.normalized(),Vector3.DOWN))
		frames.append(align*fixed*b.basis.orthonormalized())
		var parent:=skeleton.get_bone_parent(i)
		inv.append(frames[parent].transposed() if parent>=0 else Basis.IDENTITY)
	# The hands close the way they do in the fight, a little harder, and the thumb presses on the fingers.
	var fist:Array[Quaternion]=[]
	fist.resize(66)
	actor._read("roar",actor.Moves.RATE,fist)
	for hand in [21,45]:
		for id in range(hand+1,hand+21):
			var rest:Quaternion=skeleton.get_bone_rest(id).basis.get_rotation_quaternion()
			var close:=rest.inverse()*fist[id]
			if close.w<0.:close=-close
			if close.get_angle()>.001:fingers.append([id,close.get_axis(),close.get_angle()*(2. if id-hand in [2,3] else 1.2),rest])

## roll: degrees about the bone's own length, on top of the bend
func _rotate(i:int,e:Vector3,roll:=0.):
	var q:=(inv[i]*Basis.from_euler(e*(PI/180.))*Basis(Vector3.UP,deg_to_rad(roll))*frames[i]).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(i,q)

func _turn(i:int,b:Basis,weight:float):
	var q:=(inv[i]*b*frames[i]).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(i,skeleton.get_bone_pose_rotation(i).slerp(q,weight) if weight<.999 else q)

## Hip and knee solved for an ankle in the rig's own space, the foot at its own pitch in degrees.
func _leg(right:bool,hip:Vector3,ankle:Vector3,pitch:float,weight:float):
	var i:=7 if right else 2
	var hips:=Basis.from_euler(angle.pel*(PI/180.))
	var to:=hips.transposed()*(ankle-hip)
	var d:=clampf(to.length(),.42,THIGH+CALF-.006)
	var line:=to.normalized()
	var out:=-.2 if right else .2
	var x:=Vector3.RIGHT.rotated(Vector3.UP,out)
	x=(x-line*x.dot(line)).normalized()
	var frame:=Basis(x,-line,x.cross(-line))
	var rise:=acos(clampf((THIGH*THIGH+d*d-CALF*CALF)/(2.*THIGH*d),-1.,1.))
	var fold:=PI-acos(clampf((THIGH*THIGH+CALF*CALF-d*d)/(2.*THIGH*CALF),-1.,1.))
	var thigh:=frame*Basis(Vector3.RIGHT,rise)
	var shin:=Basis(Vector3.RIGHT,-fold)
	_turn(i,thigh,weight)
	_turn(i+1,shin,weight)
	_turn(i+2,(hips*thigh*shin).transposed()*Basis.from_euler(Vector3(deg_to_rad(pitch),out,0.)),weight)

func _stand(dt:float,bones:Transform3D):
	if dt==0. or (clip=="" and hold=="kneel"):
		_plant=0.
		return
	var fresh:=_plant<.02
	_plant=move_toward(_plant,1.,dt*9.)
	var wants:=[bones*skeleton.get_bone_global_pose(4).origin,bones*skeleton.get_bone_global_pose(9).origin]
	var lowest:float=minf(wants[0].y,wants[1].y)
	for k in 2:
		# one foot always carries him
		var want:Vector3=wants[k]
		want.y=ANKLE+(0. if _stepping[1-k]<1. else clampf(want.y-lowest,0.,.27))
		var spot:Vector3=actor.global_transform*want
		if fresh or spot.distance_to(_feet[k])>3.4:
			_feet[k]=spot
			_stepping[k]=1.
		elif _stepping[k]<1.:
			_stepping[k]=minf(1.,_stepping[k]+dt/(.13 if clip=="clap" else .25))
			var u:float=_stepping[k]
			_feet[k]=_from_feet[k].lerp(spot,u*u*(3.-2.*u))+Vector3.UP*.3*sin(PI*u)
			if u>=1.:actor.tread.emit(k==0)
			continue
		_feet[k].y=lerpf(_feet[k].y,spot.y,1.-exp(-dt*24.))
		if spot.distance_to(_feet[k])>(.36 if clip!="" else .46) and _stepping[1-k]>=1.:
			_from_feet[k]=_feet[k]
			_stepping[k]=0.

func _legs(dt:float):
	var bones:Transform3D=actor.global_transform.affine_inverse()*skeleton.global_transform
	_stand(dt,bones)
	var weight:=_plant
	if weight<.01:return
	var ankles:=[]
	var drop:=0.
	for k in 2:
		var hip:=bones*skeleton.get_bone_global_pose(7 if k else 2).origin
		var here:Vector3=actor.global_transform.affine_inverse()*_feet[k]
		var pitch:=-rad_to_deg(asin(clampf((here.y-ANKLE)/.56,0.,.6))) if _stepping[k]>=1. else 0.
		drop=maxf(drop,_short(hip,here))
		ankles.append([hip,here,pitch])
	_sink=lerpf(_sink,minf(drop,.6)*weight,1.-exp(-dt*28.))
	model.position.y-=_sink
	for k in 2:_leg(k==1,ankles[k][0]-Vector3.UP*_sink,ankles[k][1],ankles[k][2],weight)

## How far the hip must come down before the foot can touch its mark.
func _short(hip:Vector3,ankle:Vector3)->float:
	var span:=THIGH+CALF-.02
	var flat:=Vector2(hip.x-ankle.x,hip.z-ankle.z).length()
	return maxf(0.,hip.y-ankle.y-sqrt(maxf(.04,span*span-flat*flat)))

func _deform(dt:float):
	var bend:Vector3=angle.spi*.83
	var chest:Vector3=angle.che*.83
	var look:Vector3=angle.hea
	var y:=body.y
	_rotate(1,angle.pel)
	_rotate(12,bend*.63)
	_rotate(13,bend*.37+chest*.32)
	_rotate(14,chest*.68)
	_rotate(15,look*.33)
	_rotate(16,look*.67)
	var squeeze:=.08 if clip=="clap" else (.97 if clip in ["roar","grow"] else .72)
	curl=lerpf(curl,squeeze,1.-exp(-dt*14.))
	for side in ["L","R"]:
		var arm:=43 if side=="L" else 19
		var leg:=2 if side=="L" else 7
		var shoulder:Vector3=angle["a"+side]
		var collar:=Vector3(maxf(0.,shoulder.x-54.)*.14,shoulder.y*.18,shoulder.z*.2)
		_rotate(arm-1,collar)
		_rotate(arm,shoulder-collar)
		# the fist turns with the forearm, not by a kink in the wrist
		var fist:Vector3=angle["h"+side]
		_rotate(arm+1,angle["e"+side],fist.y*.5)
		_rotate(arm+2,fist*Vector3(1.,.5,1.))
		_rotate(leg,angle["l"+side])
		_rotate(leg+1,angle["k"+side])
		_rotate(leg+2,angle["f"+side])
	for item in fingers:
		skeleton.set_bone_pose_rotation(item[0],item[3]*Quaternion(item[1],item[2]*curl))
	model.position=Vector3(body.x,y,body.z)
	_legs(dt)
