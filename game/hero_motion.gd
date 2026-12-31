extends RefCounted
## Motion-captured base layer for the hero: picks and blends clips from how the body moves.
## Every part is a turn away from a rest pose with hanging limbs, in the hero's own space.
const Moves=preload("res://assets/hero_moves.gd")
const COLS=22
const PELVIS=0
const CHEST=2
const HEAD=4
const ARM=[5,9]   # clavicle, upper, lower, hand
const LEG=[13,17] # thigh, calf, foot, toe
const GAITS=["walk","jog","run","sprint"]
const HIP=.936    # metres; the clips store the hip offset in hip heights
const BOUNCE=1.35 # rise and fall of the everyday run, against the captured one
const SHORT=.68   # length of a backward step against a forward one

var q:Array[Quaternion]=[]
var hip:=Vector3(0,HIP,0)
var force:=""              # development: hold one clip
var stunt:=[]              # [clip, frame] laid over everything else
var stunt_w:=0.
var flip:=0.               # turns the whole body backward about the hips
var gait:=0.               # 0..1 through a stride, left foot forward at 0
var _run_phase:=0.         # the basic run spans several strides
var heading:=0.            # where the legs point, away from where the chest points
var stride_rate:=0.
var airtime:=0.
var landing:=9.
var hard:=0.
var _rows:PackedFloat32Array
var _weights:={}
var _time:=0.
var _filled:=0.
var _back:=1.
var _retreat:=0.           # 1 while running backwards
var _fall_speed:=0.
var _level:=HIP

## Soften the jog's heel lift and arm swing. The run and sprint keep the captured motion.
func _unhurried(dt:float,w:float):
	_level=lerpf(_level,hip.y,1.-exp(-dt*3.))
	if w<.002:return
	# no two strides swing quite alike
	var loose:=1.+.2*sin(_time*1.13)*sin(_time*.71+1.)
	var beat:=TAU*gait
	hip.y=_level+(hip.y-_level)*lerpf(1.,BOUNCE,w)
	# ribs roll over the hips and dip as each foot takes the weight
	q[CHEST]=q[CHEST].slerp(Quaternion(Vector3.RIGHT,-.05),.25*w)*Quaternion.from_euler(Vector3(-.03*cos(2.*beat+.6),.05*sin(beat)*loose,.028*cos(beat-.4))*w)
	for leg in LEG:
		var bend:=q[leg].inverse()*q[leg+1]
		var angle:=bend.get_angle()
		if angle<.7:continue
		_bend_leg(leg,bend,lerpf(1.,(.7+(angle-.7)*.48)/angle,w))
	for arm in ARM:
		var elbow:=q[arm+1].inverse()*q[arm+2]
		var wrist:=q[arm+2].inverse()*q[arm+3]
		q[arm]=q[arm].slerp(Quaternion.IDENTITY,.2*w)
		q[arm+1]=q[arm+1].slerp(Quaternion.IDENTITY,(1.-.8*loose)*w)
		q[arm+2]=q[arm+1]*Quaternion.IDENTITY.slerp(elbow,1.-.3*w)
		q[arm+3]=q[arm+2]*Quaternion.IDENTITY.slerp(wrist,1.-.25*w)

## Scale a knee's bend. The foot below keeps its angle to the shin.
func _bend_leg(leg:int,bend:Quaternion,much:float):
	var calf:=q[leg]*Quaternion.IDENTITY.slerp(bend,much)
	var turn:=calf*q[leg+1].inverse()
	q[leg+1]=calf
	q[leg+2]=turn*q[leg+2]
	q[leg+3]=turn*q[leg+3]

## Running backwards. The stride played in reverse alone looks like film run backwards. People
## take short quick steps instead: knees soft, heels low, chest forward over the toes.
func _backpedal(w:float):
	if w<.002:return
	for leg in LEG:
		var bend:=q[leg].inverse()*q[leg+1]
		var thigh:=q[leg].slerp(Quaternion(Vector3.RIGHT,.3),(1.-SHORT)*w)
		var turn:=thigh*q[leg].inverse()
		for i in 4:q[leg+i]=turn*q[leg+i]
		var angle:=bend.get_angle()
		_bend_leg(leg,bend,lerpf(1.,(.32+angle*.62)/maxf(.1,angle),w))
	var tip:=Quaternion(Vector3.RIGHT,-.17*w)
	q[CHEST]=tip*q[CHEST]
	q[PELVIS]=Quaternion(Vector3.RIGHT,-.07*w)*q[PELVIS]
	for arm in ARM:
		# elbows out a touch, for balance
		var out:=Quaternion(Vector3.BACK,(.16 if arm==ARM[1] else -.16)*w)
		for i in 4:q[arm+i]=out*q[arm+i]

func _init():
	var img:Image=load("res://assets/hero_moves.res").duplicate()
	img.convert(Image.FORMAT_RGBAF)
	_rows=img.get_data().to_float32_array()
	q.resize(COLS-1)
	q.fill(Quaternion.IDENTITY)

func _quat(at:int)->Quaternion:
	return Quaternion(_rows[at],_rows[at+1],_rows[at+2],_rows[at+3]).normalized() # half floats drift

## Blend one clip frame into the pose being built.
func _add(clip:String,frame:float,weight:float):
	if weight<.002:return
	var c:Array=Moves.CLIPS[clip]
	var f:=int(frame)
	var u:=frame-f
	var a:int=(c[0]+f)*COLS*4
	var b:int=(c[0]+(f+1)%int(c[1]))*COLS*4
	_filled+=weight
	var k:=weight/_filled
	for i in COLS-1:
		var pose:=_quat(a+i*4).slerp(_quat(b+i*4),u)
		q[i]=pose if k>.999 else q[i].slerp(pose,k)
	var o:=(COLS-1)*4
	var h:=Vector3(_rows[a+o],_rows[a+o+1],_rows[a+o+2]).lerp(Vector3(_rows[b+o],_rows[b+o+1],_rows[b+o+2]),u)*HIP
	hip=h if k>.999 else hip.lerp(h,k)

func _loop(clip:String,weight:float,rate:=1.):
	_add(clip,fposmod(_time*Moves.RATE*rate,Moves.CLIPS[clip][1]),weight)

func _once(clip:String,seconds:float,weight:float):
	_add(clip,clampf(seconds*Moves.RATE,0.,Moves.CLIPS[clip][1]-1.01),weight)

func _want(clip:String,goal:float,k:float):
	_weights[clip]=lerpf(_weights.get(clip,0.),goal,k)

func tick(dt:float,velocity:Vector3,grounded:bool):
	_time+=dt
	_filled=0.
	if force:
		_loop(force,1.)
		return
	var speed:=Vector2(velocity.x,velocity.z).length()
	# legs point along the travel direction; past a right angle they run backwards instead
	if speed>.4:
		var way:=atan2(-velocity.x,-velocity.z)
		if absf(way)>PI*.5+.2*_back:
			_back=-1.
			way=wrapf(way+PI,-PI,PI)
		else:_back=1.
		heading=lerp_angle(heading,clampf(way,-1.45,1.45),1.-exp(-dt*14.))
	else:heading=lerp_angle(heading,0.,1.-exp(-dt*9.))
	# ground speed decides the gait, and the gait's own pace decides how fast the feet go round
	var k:=1.-exp(-dt*13.)
	var moving:=smoothstep(.25,1.1,speed)
	var paces:=[]
	for g in GAITS:paces.append(Moves.CLIPS[g][2]*HIP)
	var cycle:=0.
	var pace:=0.
	# nobody sprints backwards: past a run the feet only go faster
	var quick:=speed if _back>0. else minf(speed,paces[2])
	for i in GAITS.size():
		var lower:float=0. if i==0 else paces[i-1]
		var upper:float=1e4 if i==GAITS.size()-1 else paces[i+1]
		var w:=0.
		if quick<=paces[i]:w=1. if i==0 else clampf((quick-lower)/(paces[i]-lower),0.,1.)
		else:w=1. if i==GAITS.size()-1 else clampf((upper-quick)/(upper-paces[i]),0.,1.)
		_want(GAITS[i],w*moving,k)
		pace+=_weights[GAITS[i]]*paces[i]
		var clip:Array=Moves.CLIPS[GAITS[i]]
		var duration:float=clip[1]/Moves.RATE
		if GAITS[i]=="run":duration=Moves.RUN_STRIDE_METRES/paces[i]
		cycle+=_weights[GAITS[i]]*duration
	var total:=0.
	for g in GAITS:total+=_weights[g]
	_want("idle",1.-moving,k)
	if total>.01:
		stride_rate=clampf(speed/maxf(.5,pace/total),.55,1.5)/maxf(.3,cycle/total)
		stride_rate/=lerpf(1.,SHORT+.1,_retreat) # shorter steps come quicker
		_run_phase=fposmod(_run_phase+dt*stride_rate*_back, float(Moves.RUN_STRIDES))
		gait=fposmod(_run_phase,1.)
	_retreat=lerpf(_retreat,moving if _back<0. else 0.,k)
	# in the air
	if grounded:
		if airtime>.12:
			landing=0.
			hard=clampf(-_fall_speed/16.,.25,1.)
		airtime=0.
		landing+=dt
	else:
		if airtime==0.:landing=9.
		airtime+=dt
		_fall_speed=velocity.y
	_want("air",0. if grounded else 1.,1.-exp(-dt*(20. if not grounded else 26.)))
	var ground:float=1.-_weights.air
	_loop("idle",_weights.idle*ground)
	for g in GAITS:
		var c:Array=Moves.CLIPS[g]
		var phase:=_run_phase/float(Moves.RUN_STRIDES) if g=="run" else gait
		_add(g,fposmod(phase*c[1]+c[3],c[1]),_weights[g]*ground)
	_unhurried(dt,_weights.jog*ground)
	_backpedal(_retreat*ground)
	if _weights.air>.002:
		var falling:=smoothstep(.22,.5,airtime)
		_once("jump",.42+airtime,_weights.air*(1.-falling))
		_loop("fall",_weights.air*falling)
	if landing<.55:
		var w:=hard*(1.-smoothstep(.12,.55,landing))*(1.-.65*moving)
		_once("land",landing*1.35,w/maxf(.05,1.-w)*_filled)
	if stunt and stunt_w>.002:
		_add(stunt[0],clampf(stunt[1],0.,Moves.CLIPS[stunt[0]][1]-1.01),stunt_w/maxf(.0001,1.-stunt_w)*_filled)
		if flip>.001:
			var over:=Quaternion(Vector3.RIGHT,flip)
			for i in q.size():q[i]=over*q[i]
	if absf(heading)>.01:
		var turn:=Quaternion(Vector3.UP,heading)
		q[PELVIS]=turn*q[PELVIS]
		for leg in LEG:
			for i in 4:q[leg+i]=turn*q[leg+i]
		# the waist takes up the difference, so the chest still faces the aim
		var half:=Quaternion(Vector3.UP,heading*.28)
		q[CHEST]=half*q[CHEST]
		for arm in ARM:
			for i in 4:q[arm+i]=half*q[arm+i]
		hip=turn*hip
