extends Node3D
## Keep imported poses and their proportions in authoring units. Convert once
## at the character's feet, so outfit swaps and hand sockets inherit the scale.
const WORLD_SCALE=.96
## The hero. Three layers make the pose: captured movement on the ground (hero_motion.gd), a small
## procedural driver for flight and planted stances, and hand-keyed casts on top of whichever is
## active. hero_rig.gd puts the result on the chosen costume.
## Positive X is the right side of the body, -Z is ahead. Limbs of the driver rest along -Y.

const O=Vector3.ZERO
const UP=Vector3.UP
const FWD=Vector3.FORWARD
const RIGHT=Vector3.RIGHT

# Each cast is a list of keys: time, easing into it, right wrist, left wrist (metres from the
# shoulder), torso (pitch, yaw, roll) and hips (sideways, down, back).
# Easing, as cubic beziers: "s" smooth, "x" fast out with a dead stop, "b" whips out and overshoots.
# Every cast winds up against its own direction, strikes, carries on past the mark and settles.
# The body is not one piece: hips run ahead of the keys, the torso follows, the off hand comes last.
const Curves=preload("res://gravemaw_rig.gd")
const EASE={s=[.42,0.,.3,1.],x=[.1,.7,.3,1.],b=[.32,0.,.18,1.34]}
const LEAD={hips=.05,torso=.025,off=-.03}
# Finisher is an animation only. Both wrists spiral inward before the
# recoil and extension. The hips lead the release and settle last.
const FINISHER:=13
const CASTS={
	FINISHER:[[0.,"s",Vector3(.29,-.29,-.19),Vector3(-.36,-.3,-.11),Vector3(.02,-.1,.05),O],
		[.14,"s",Vector3(.43,.16,-.19),Vector3(-.33,-.22,-.27),Vector3(.15,-.31,.06),Vector3(.035,-.03,.04)],
		[.29,"s",Vector3(.08,.17,-.46),Vector3(-.12,-.21,-.48),Vector3(-.07,.12,-.08),Vector3(-.03,-.09,.08)],
		[.425,"s",Vector3(.11,-.08,-.25),Vector3(-.08,.08,-.32),Vector3(.17,-.19,.045),Vector3(.01,-.115,.17)],
		[.492,"b",Vector3(-.06,.03,-.56),Vector3(.06,.02,-.56),Vector3(-.29,.055,-.01),Vector3(0,-.18,-.18)],
		[.57,"s",Vector3(-.07,.04,-.52),Vector3(.07,.02,-.53),Vector3(-.12,-.02,.02),Vector3(0,-.06,-.07)],
		[.76,"s",Vector3(-.03,.02,-.56),Vector3(.02,.04,-.55),Vector3(-.19,.045,.03),Vector3(-.02,-.08,-.13)],
		[.875,"s",Vector3(.12,-.05,-.48),Vector3(-.2,-.09,-.46),Vector3(.13,-.11,-.035),Vector3(0,-.07,.055)],
		[1.,"s",Vector3(.24,-.4,-.16),Vector3(-.26,-.35,-.14),O,O]],
	# The charge gathers out in front of her palms, and the shot leaves with a shove. She reaches
	# past her right side, or her own back would hide all of it from the player.
	1:[[0.,"x",Vector3(.06,-.24,-.34),Vector3(.24,-.3,-.33),Vector3(.04,-.3,0),Vector3(.01,-.05,.06)],
		[.2,"s",Vector3(.2,-.02,-.46),Vector3(.32,-.12,-.42),Vector3(-.06,-.3,.03),Vector3(.02,-.07,.02)],
		[.45,"s",Vector3(.24,.08,-.48),Vector3(.34,-.06,-.44),Vector3(-.12,-.34,.05),Vector3(.03,-.11,-.05)],
		[.55,"b",Vector3(.12,.05,-.57),Vector3(.27,.02,-.51),Vector3(-.28,-.12,.02),Vector3(0,-.12,-.2)],
		[.65,"s",Vector3(.18,.2,-.47),Vector3(.26,.14,-.46),Vector3(-.02,-.2,.03),Vector3(0,-.05,-.06)],
		[.82,"s",Vector3(.13,.03,-.5),Vector3(.2,0,-.48),Vector3(-.13,-.1,.01),Vector3(0,-.07,-.1)],
		[1.,"s",Vector3(.05,-.36,-.3),Vector3(-.05,-.36,-.3),O,O]],
	2:[[0.,"x",Vector3(-.05,.09,-.54),Vector3(-.24,-.25,.16),Vector3(-.1,.55,-.04),Vector3(-.03,-.08,-.09)],
		[.18,"s",Vector3(-.01,.16,-.45),Vector3(-.26,-.2,.2),Vector3(.03,.38,-.06),Vector3(-.01,-.05,.01)],
		[.45,"s",Vector3(-.03,.13,-.52),Vector3(-.26,-.23,.18),Vector3(-.02,.42,-.05),Vector3(-.02,-.05,-.03)],
		[.53,"s",Vector3(.26,.34,.1),Vector3(-.06,-.06,-.47),Vector3(.22,-.72,-.14),Vector3(.08,-.08,.14)],
		[.64,"b",Vector3(-.22,-.06,-.54),Vector3(-.26,-.26,.26),Vector3(-.4,.85,.08),Vector3(-.04,-.15,-.2)],
		[.74,"s",Vector3(-.34,-.28,-.36),Vector3(-.3,-.16,.3),Vector3(-.46,1.0,.1),Vector3(-.04,-.14,-.19)],
		[.87,"s",Vector3(-.2,-.34,-.36),Vector3(-.22,-.32,.12),Vector3(-.18,.45,.04),Vector3(-.02,-.06,-.09)],
		[1.,"s",Vector3(.06,-.42,-.2),Vector3(-.12,-.42,0),O,O]],
	3:[[0.,"x",Vector3(-.29,.02,-.33),Vector3(.29,-.02,-.36),Vector3(-.24,0,0),Vector3(0,-.13,.04)],
		[.15,"s",Vector3(-.35,-.05,-.25),Vector3(.35,-.09,-.28),Vector3(-.36,.1,0),Vector3(0,-.2,.07)],
		[.3,"b",Vector3(.13,-.17,-.5),Vector3(-.04,.21,-.54),Vector3(.1,-.36,.06),Vector3(0,-.04,-.11)],
		[.43,"s",Vector3(.22,-.11,-.44),Vector3(-.12,.29,-.47),Vector3(.17,-.45,.09),Vector3(-.01,-.02,-.07)],
		[.74,"s",Vector3(.13,-.2,-.46),Vector3(-.02,.15,-.54),Vector3(.02,-.25,.04),Vector3(0,-.06,-.06)],
		[1.,"s",Vector3(.1,-.45,-.15),Vector3(.02,.02,-.46),O,O]],
	4:[[0.,"x",Vector3(-.36,.06,-.23),Vector3(.36,.02,-.26),Vector3(-.5,0,0),Vector3(0,-.27,.06)],
		[.12,"s",Vector3(-.39,0,-.18),Vector3(.39,-.04,-.21),Vector3(-.64,.05,0),Vector3(0,-.35,.09)],
		[.25,"b",Vector3(.565,.14,.04),Vector3(-.565,.14,.04),Vector3(.36,0,0),Vector3(0,-.02,-.09)],
		[.38,"s",Vector3(.49,.25,.17),Vector3(-.49,.25,.17),Vector3(.48,0,0),Vector3(0,.01,-.11)],
		[.66,"s",Vector3(.55,.02,.04),Vector3(-.55,.02,.04),Vector3(.19,0,0),Vector3(0,-.08,-.03)],
		[1.,"s",Vector3(.25,-.45,-.05),Vector3(-.25,-.45,-.05),O,O]],
	5:[[0.,"x",Vector3(.05,-.53,-.18),Vector3(-.05,-.53,-.18),Vector3(-.34,0,0),Vector3(0,-.2,.05)],
		[.16,"s",Vector3(0,-.51,-.25),Vector3(0,-.51,-.25),Vector3(-.5,0,0),Vector3(0,-.31,.07)],
		[.36,"b",Vector3(.31,.36,-.32),Vector3(-.31,.36,-.32),Vector3(.26,.06,.04),Vector3(0,.01,-.08)],
		[.49,"s",Vector3(.24,.51,-.14),Vector3(-.24,.51,-.14),Vector3(.38,0,0),Vector3(0,.02,-.1)],
		[.82,"s",Vector3(.36,.33,-.28),Vector3(-.36,.36,-.25),Vector3(.18,-.06,-.04),Vector3(0,-.04,-.04)],
		[1.,"s",Vector3(.25,-.35,-.2),Vector3(-.25,-.35,-.2),O,O]],
	6:[[0.,"x",Vector3(.08,-.2,-.3),Vector3(.13,.25,-.12),Vector3(-.08,-.3,.1),Vector3(.04,-.05,.05)],
		[.13,"s",Vector3(.22,-.15,-.06),Vector3(.15,.27,-.1),Vector3(.04,-.6,.17),Vector3(.07,-.09,.11)],
		[.26,"b",Vector3(-.17,.07,-.56),Vector3(.13,.25,-.12),Vector3(-.17,.52,-.08),Vector3(-.03,-.1,-.13)],
		[.4,"s",Vector3(-.12,.16,-.51),Vector3(.14,.27,-.09),Vector3(-.02,.38,-.11),Vector3(-.02,-.04,-.05)],
		[.8,"s",Vector3(-.17,.06,-.54),Vector3(.14,.25,-.11),Vector3(-.1,.34,-.05),Vector3(-.02,-.06,-.07)],
		[1.,"s",Vector3(.08,-.45,-.15),Vector3(-.05,-.3,-.2),O,O]],
	7:[[0.,"x",Vector3(.2,.38,-.02),Vector3(-.02,-.02,-.5),Vector3(.16,-.5,-.1),Vector3(.05,-.03,.07)],
		[.19,"s",Vector3(.25,.35,.17),Vector3(.03,.07,-.53),Vector3(.3,-.82,-.17),Vector3(.08,-.06,.14)],
		[.34,"b",Vector3(-.05,-.02,-.585),Vector3(-.26,-.3,.22),Vector3(-.26,.6,.06),Vector3(-.04,-.12,-.19)],
		[.46,"s",Vector3(-.28,-.32,-.37),Vector3(-.3,-.18,.29),Vector3(-.44,.88,.1),Vector3(-.04,-.14,-.19)],
		[.75,"s",Vector3(-.1,-.24,-.46),Vector3(-.22,-.34,.14),Vector3(-.15,.36,.03),Vector3(-.02,-.06,-.08)],
		[1.,"s",Vector3(.08,-.45,-.15),Vector3(-.15,-.45,0),O,O]],
	8:[[0.,"x",Vector3(-.2,.22,-.37),Vector3(.2,-.26,-.35),Vector3(-.1,-.34,.12),Vector3(.04,-.08,.03)],
		[.2,"s",Vector3(.2,.36,-.34),Vector3(-.2,-.38,-.32),Vector3(.1,-.14,-.22),Vector3(.03,-.05,0)],
		[.38,"s",Vector3(.34,-.24,-.36),Vector3(-.34,.24,-.36),Vector3(-.05,.44,.22),Vector3(-.03,-.1,-.03)],
		[.52,"s",Vector3(-.31,-.18,-.31),Vector3(.31,.12,-.32),Vector3(-.36,.1,.08),Vector3(0,-.22,.06)],
		[.63,"b",Vector3(.53,.24,-.1),Vector3(-.53,.24,-.1),Vector3(.34,0,0),Vector3(0,-.01,-.1)],
		[.73,"s",Vector3(.46,.36,.07),Vector3(-.46,.36,.07),Vector3(.44,0,0),Vector3(0,.01,-.11)],
		[.87,"s",Vector3(.51,.12,-.07),Vector3(-.51,.12,-.07),Vector3(.17,0,0),Vector3(0,-.05,-.04)],
		[1.,"s",Vector3(.2,-.45,-.1),Vector3(-.2,-.45,-.1),O,O]],
	9:[[0.,"x",Vector3(.1,-.5,-.2),Vector3(-.1,-.5,-.2),Vector3(-.34,0,0),Vector3(0,-.2,.03)],
		[.1,"s",Vector3(.04,-.5,-.26),Vector3(-.04,-.5,-.26),Vector3(-.48,0,0),Vector3(0,-.29,.05)],
		[.24,"b",Vector3(.12,.58,-.07),Vector3(-.12,.58,-.07),Vector3(.36,.05,0),Vector3(0,.02,-.08)],
		[.36,"s",Vector3(.2,.54,.08),Vector3(-.2,.54,.08),Vector3(.5,0,0),Vector3(0,.03,-.1)],
		[.52,"s",Vector3(.18,.54,.12),Vector3(-.18,.54,.12),Vector3(.56,-.05,0),Vector3(0,-.03,.03)],
		[.61,"b",Vector3(.18,-.3,-.45),Vector3(-.18,-.3,-.45),Vector3(-.52,0,0),Vector3(0,-.27,-.06)],
		[.7,"s",Vector3(.24,-.44,-.26),Vector3(-.24,-.44,-.26),Vector3(-.6,0,0),Vector3(0,-.33,-.04)],
		[.86,"s",Vector3(.2,-.33,-.4),Vector3(-.2,-.33,-.4),Vector3(-.3,0,0),Vector3(0,-.16,-.03)],
		[1.,"s",Vector3(.15,-.5,-.1),Vector3(-.15,-.5,-.1),O,O]],
	10:[[0.,"x",Vector3(-.22,-.02,-.36),Vector3(.22,-.08,-.37),Vector3(-.14,.1,0),Vector3(0,-.07,.03)],
		[.18,"s",Vector3(-.3,-.12,-.26),Vector3(.28,.03,-.31),Vector3(-.28,-.34,-.07),Vector3(.02,-.15,.08)],
		[.34,"b",Vector3(.18,.26,-.49),Vector3(-.24,-.26,-.42),Vector3(.1,.46,.12),Vector3(-.02,-.03,-.11)],
		[.46,"s",Vector3(.3,.32,-.36),Vector3(-.36,-.28,-.28),Vector3(.18,.58,.17),Vector3(-.02,-.01,-.09)],
		[.75,"s",Vector3(.15,.23,-.47),Vector3(-.21,-.23,-.41),Vector3(.03,.22,.05),Vector3(0,-.05,-.05)],
		[1.,"s",Vector3(.12,-.45,-.15),Vector3(-.12,-.45,-.15),O,O]],
	11:[[0.,"x",Vector3(-.17,.22,-.38),Vector3(.17,-.3,-.34),Vector3(-.05,.3,.1),Vector3(0,-.09,.02)],
		[.15,"s",Vector3(-.05,-.3,-.4),Vector3(.05,.24,-.42),Vector3(-.08,-.3,-.1),Vector3(.02,-.1,.03)],
		[.32,"s",Vector3(.38,.02,-.27),Vector3(-.38,.06,-.27),Vector3(.17,-.1,-.04),Vector3(.01,-.06,.12)],
		[.44,"b",Vector3(-.15,.02,-.56),Vector3(.15,0,-.55),Vector3(-.36,.1,0),Vector3(0,-.16,-.18)],
		[.55,"s",Vector3(-.21,-.1,-.42),Vector3(.21,-.12,-.41),Vector3(-.44,.04,0),Vector3(0,-.21,-.11)],
		[.79,"s",Vector3(-.16,.02,-.49),Vector3(.16,0,-.49),Vector3(-.12,.05,0),Vector3(0,-.08,-.07)],
		[1.,"s",Vector3(.1,-.45,-.15),Vector3(-.1,-.45,-.15),O,O]],
	12:[[0.,"x",Vector3(-.34,.1,-.24),Vector3(.34,.06,-.27),Vector3(-.56,0,0),Vector3(0,-.3,.05)],
		[.2,"s",Vector3(-.37,.06,-.18),Vector3(.37,.02,-.21),Vector3(-.74,0,0),Vector3(0,-.41,.07)],
		[.31,"b",Vector3(.54,.08,-.02),Vector3(-.54,.08,-.02),Vector3(.44,0,0),Vector3(0,.02,-.1)],
		[.45,"s",Vector3(.46,-.16,.26),Vector3(-.46,-.16,.26),Vector3(.62,0,0),Vector3(0,.05,-.13)],
		[.85,"s",Vector3(.47,-.3,.17),Vector3(-.47,-.3,.17),Vector3(.44,0,0),Vector3(0,.01,-.08)],
		[1.,"s",Vector3(.2,-.5,0),Vector3(-.2,-.5,0),O,O]]}
# finger spread, finger curl (before and after the strike), how far the arms follow the aim
const HANDS={FINISHER:[.72,.48,.015,1.],1:[.62,.42,.04,1.],2:[.5,.55,.05,1.],3:[.7,.3,.0,.6],4:[.8,.7,.0,0.],5:[-.6,.5,.25,0.],6:[.3,.15,.42,1.],7:[.2,.5,.06,.9],8:[.6,.15,.0,0.],9:[.5,.4,.12,0.],10:[.3,.75,.05,1.],11:[.6,.35,.7,.9],12:[.7,.8,.0,0.]}

var root:Node3D
var chest:Node3D
var arms=[]
var legs=[]
var outfit
var motion=preload("res://hero_motion.gd").new()
var rest_pose=preload("res://hero_rest.gd").new()
var rest_weight:=0.
var clock_s:=0.
var run:=0.             # 0 standing, 1 running
var lift:=0.            # 1 in flight
var soar:=0.            # stretched out in fast flight
var dive:=0.            # headfirst flight, independent of camera yaw
var dive_pitch:=0.
var _dive_progress:=0.
var _dive_angle:=-PI
var air:=0.             # off the ground without flying
var asc:=0.             # just after take-off
var brake:=0.           # pulling up out of fast flight
var sink:=0.            # drifting down at ordinary speed, arms carried upward
var slam:=0.            # down on one fist after a hard landing, 1 at the touch, 0 once she is up
var spin:=0.            # barrel roll, turns
var explode:=0.
var bank:=0.
var previous:=-1
var grounded_last:=true
var flying_last:=false
var capture_legs:=1.    # how much of the pose comes from the captured layer
var capture_arms:=1.
var reach:=[0.,0.]      # how far each arm has been taken over by a cast
var twist:=O            # torso, on top of everything
var hips:=O             # weight shift
var gaze:=Quaternion.IDENTITY
var lean:=Quaternion.IDENTITY
var _brace:=0.
var _shot:=9.           # seconds since the last bolt
var sight:=FWD          # where the firing hand points, in the world
var aimed:=0.           # 1 while that hand is held out
var _pace:=O
var _speed:=0.
var _roll:=1.
var _old_yaw:=0.
var _wrist:=[Vector3(-.13,-.55,-.08),Vector3(.13,-.55,-.08)]
var _wrist_v:=[O,O]
var _twist_v:=O
var _hips_v:=O
var _squat:=0.          # knees giving, on a spring: jumps, landings, hard stops. Below 0 she stretches
var _squat_v:=0.
var _whip:=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO] # upper arm, forearm, hand: each trails the one before
var _whip_v:=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var _settled:=false
var overlook:=false
var poise:=0.           # settled into a stance after standing still for a moment
const RISE:=.74         # seconds from lying to standing
var stunt:=""           # thrown, lying, rising or hanging: a captured move takes the whole body
var _stunt_t:=0.
var _stunt_w:=0.
var _flip:=0.           # backward somersault, turns still to come
var sway:=O             # weight that arrives late: the hips first, then the limbs
var _sway_v:=O
var trail:=O
var _trail_v:=O
var _lean:=Vector2.ZERO
var _lean_v:=Vector2.ZERO
var _cast_was:=-1
var _phase_was:=0.
var _flow:=[O,O]        # how far each hand trails behind its own arm

# Title stance. Keep the boots on separate marks, breathe through the
# ribcage and let the wind in the hair and coat move independently.
func title_pose(dt:float):
	clock_s+=dt
	flying_last=false
	grounded_last=true
	lift=0.
	air=0.
	run=0.
	soar=0.
	reset_dive()
	spin=0.
	bank=0.
	brake=0.
	asc=0.
	explode=0.
	previous=-1
	twist=O
	rest_weight=1.
	rest_pose.sample(clock_s,true)
	_settled=true
	outfit.apply(self,dt,Vector3(.8*sin(clock_s*1.4),.6*sin(clock_s*1.68),-21.-4.*sin(clock_s*1.16)))

func _joint(parent:Node3D,at:Vector3)->Node3D:
	var j:=Node3D.new()
	parent.add_child(j)
	j.position=at
	return j

func build(starting_skin:int=6):
	scale=Vector3.ONE*WORLD_SCALE
	root=_joint(self,Vector3(0,.953,0))
	root.visible=false
	chest=_joint(root,Vector3(0,.146,0))
	for s in [-1,1]:
		var upper:=_joint(chest,Vector3(.229*s,.382,.003))
		var fore:=_joint(upper,Vector3(0,-.315,0))
		var palm:=_joint(fore,Vector3(0,-.278,0))
		arms.append([upper,fore,palm,_joint(palm,Vector3(0,-.09,0))])
		var high:=_joint(root,Vector3(.091*s,-.003,0))
		var low:=_joint(high,Vector3(0,-.445,0))
		legs.append([high,low,_joint(low,Vector3(0,-.425,0))])
	skin(starting_skin)
	animate(.016,O,false,true,0.,-1,0.,false,false,false)

func skin(index:int):
	if outfit and outfit.index==index:return
	var rig=preload("res://hero_rig.gd").new()
	if not rig.fit(self,index):return
	if outfit:
		outfit.actor.hide()
		outfit.actor.queue_free()
	outfit=rig
	outfit.apply(self,.016,O)

func hand(left:bool)->Vector3:
	return to_global(outfit.palms[0 if left else 1])

## A bolt leaves the right hand, which stays out until the firing stops. Gives the point it will reach.
func jab(aim:Vector3)->Vector3:
	_shot=0.
	# the recoil runs back through the shoulder into the hips
	_twist_v+=Vector3(1.1,-2.4,-.5)
	_hips_v+=Vector3(0.,-.15,.5)
	sight=aim if aimed==0. else sight.slerp(aim,.35).normalized()
	return to_global(outfit.shoulders[1])+aim*(.56*WORLD_SCALE)

## The line of fire in her own space, however she is turned or tilted.
func _line()->Vector3:
	var way:Vector3=global_basis.orthonormalized().inverse()*sight
	# an arm cannot reach round her back while she is still turning
	var flat:=clampf(atan2(-way.x,-way.z),-1.9,1.1)
	way=Vector3(0.,way.y,-sqrt(maxf(0.,1.-way.y*way.y))).rotated(UP,flat)
	return Quaternion(RIGHT,-dive_pitch)*way

func _ease(kind:String,u:float)->float:
	return Curves.bezier(u,EASE[kind])

## Pulls a value to its goal on a damped spring: below 1 it swings past and comes back.
func _springy(x:Vector3,v:Vector3,goal:Vector3,dt:float,stiff:float,damp:float)->Array:
	var h:=dt*.25
	var w:=minf(stiff,.8/h)
	for i in 4:
		v+=((goal-x)*w*w-v*2.*damp*w)*h
		x+=v*h
	return [x,v]

func _keys(id:int,t:float)->Array:
	var list:Array=CASTS[id]
	for i in range(1,list.size()):
		if t<=list[i][0] or i==list.size()-1:
			var a:Array=list[i-1]
			var b:Array=list[i]
			var e:=_ease(b[1],clampf((t-a[0])/(b[0]-a[0]),0.,1.))
			# Round the corners: hands travel on arcs through the keys instead of straight lines.
			var before:Array=list[maxi(0,i-2)]
			var after:Array=list[mini(list.size()-1,i+1)]
			return range(2,6).map(func(k):return a[k].cubic_interpolate(b[k],before[k],after[k],e))
	return []

func _sweep(old:Quaternion,goal:Quaternion,dt:float,rate:float)->Quaternion:
	return old.slerp(goal,1.-exp(-dt*rate)).normalized() if _settled else goal

# Two-link reach. The elbow or knee bends towards the pole.
func _reach(one:Node3D,two:Node3D,target:Vector3,pole:Vector3,l1:float,l2:float,dt:float,rate:float):
	var dir:=target.normalized()
	var dist:=clampf(target.length(),absf(l1-l2)+.005,l1+l2-.0002)
	var h:=(dist*dist+l1*l1-l2*l2)/(2.*dist)
	var bend:=(pole-dir*dir.dot(pole)).normalized()
	if bend.length_squared()<.05:bend=dir.cross(RIGHT).normalized()
	var mid:=dir*h+bend*sqrt(maxf(0.,l1*l1-h*h))
	var qa:=Quaternion(Vector3.DOWN,mid.normalized())
	one.quaternion=_sweep(one.quaternion,qa,dt,rate)
	two.quaternion=_sweep(two.quaternion,Quaternion(Vector3.DOWN,(qa.inverse()*(dir*dist-mid)).normalized()),dt,rate)

func _pose_legs(dt:float,wide:float):
	var upright:=root.basis.inverse()
	for i in 2:
		var s:=2*i-1
		# planted: left foot leading, right foot turned out behind
		var stance:=Vector3(s*(.115+.075*wide),.081,.17*s*wide)
		# the front foot steps into the blow, and the back heel comes up behind it
		var drive:=maxf(0.,-hips.z)*wide
		if s<0:stance+=Vector3(0.,clampf(absf(_hips_v.z)*.03,0.,.07)+maxf(0.,hips.z)*.35,hips.z*.95)*wide
		else:stance.y+=drive*.4
		var ground:Vector3=upright*(stance-root.position)-legs[i][0].position
		# hovering: one knee drawn up, the other leg long with a pointed toe
		var hover:=Vector3(.05,-.66,-.27) if s>0 else Vector3(-.045,-.845,.10)
		hover+=Vector3(.02*sin(clock_s*1.4+s),.03*sin(clock_s*1.9+s),.035*sin(clock_s*1.6+s*.6))
		var fast:=Vector3(.055*s,-.862,.075+.055*s+.02*sin(clock_s*5.+s))
		var tuck:=Vector3(.09*s,-.60+.09*s,-.36-.10*s)
		var flight:=hover.lerp(fast,soar).lerp(tuck,brake).lerp(Vector3(.05*s,-.865,.10+.05*s),asc)
		flight=flight.lerp(Vector3(.028*s,-.866,.032+.033*s),dive)+trail*(1.3 if s<0 else .95)*(1.-dive)*(1.-.7*soar)
		flight+=Vector3(0.,.42,-.2)*_squat*(1.-dive)
		var goal:=ground.lerp(flight,lift)
		_reach(legs[i][0],legs[i][1],goal,Vector3(.16*s,0,-1),.445,.425,dt,lerpf(34.,18.,lift))
		var flat:Quaternion=(upright*Basis.from_euler(Vector3(-2.2*drive if s>0 else 0.,-s*(.16+.3*wide),0))).get_rotation_quaternion()
		var pointed:=Quaternion.from_euler(Vector3(lerpf(-1.05-.2*soar+.35*brake,-1.35,dive),-s*.1,0))
		var bent:Quaternion=(legs[i][0].quaternion*legs[i][1].quaternion).inverse()
		legs[i][2].quaternion=_sweep(legs[i][2].quaternion,(bent*flat).slerp(pointed,lift),dt,30.)

func _pose_arms(id:int,t:float,charging:bool,guard:bool,aim_pitch:float,dt:float):
	var keys:=_keys(id,t) if CASTS.has(id) else []
	var goal_twist:=O
	var goal_hips:=O
	var cover:=0.
	if keys:
		cover=1.-smoothstep(.76,1.,t)
		var held_back:=.45 if charging else 1.
		var early:=minf(maxf(t,held_back),t+LEAD.torso)
		goal_twist=_keys(id,early)[2]*(1.-smoothstep(.76,1.,early))
		early=minf(maxf(t,held_back),t+LEAD.hips)
		goal_hips=_keys(id,early)[3]*(1.-smoothstep(.76,1.,early))
	goal_twist.y+=.2*bank*(1.-dive) # shoulders into a turn before the hips
	for i in 2:
		var s:=2*i-1
		# relaxed positions in the air
		# One hand leads high while the other trails low, trading places every few seconds.
		var lead:=.5+.5*s*sin(clock_s*.42)
		lead=lead*lead*(3.-2.*lead)
		var hover:=Vector3(.37*s,-.41,.07).lerp(Vector3(.31*s,-.12,-.29),lead)
		hover+=Vector3(.02*s*sin(clock_s*1.3+s),.032*sin(clock_s*1.6+1.4*s),.02*cos(clock_s*1.1+s))
		# standing: palms open at the hips, clear of any skirt
		var stand:=Vector3(.27*s,-.40+.05*s,-.2-.07*s)+Vector3(.012*sin(clock_s*.8+s),.016*sin(clock_s*1.15+s),0.)
		hover=stand.lerp(hover,lift)
		var fast:=Vector3(.21*s,-.49+.012*sin(clock_s*7.+s),.24)
		var target:=hover.lerp(fast,soar).lerp(Vector3(.47*s,.06,-.30),brake).lerp(Vector3(.17*s,-.56,.05),asc)
		target=target.lerp(Vector3(.136*s,-.535+.009*sin(clock_s*6.+s),.165+.017*s),dive)
		target=target.lerp(Vector3(.45*s,.03+.05*sin(clock_s*1.5+s),-.06),sink*(1.-soar*.6))
		var fan:=.5+.15*sin(clock_s*1.4+.86*s)
		var curl:=.3-.12*lead
		var held:=0.
		var rate:=16.
		if explode>.01:
			target=target.lerp(Vector3(.44*s,-.36+.03*sin(clock_s*1.9),.08),explode*.7*(1.-soar)*(1.-dive))
			held=explode*.55*(1.-run)
			fan=.6
		if slam>0.:
			# one fist on the ground, the other arm swept up behind her
			var down:=smoothstep(0.,.45,slam)
			var upright:=(root.basis*chest.basis).inverse()
			target=target.lerp(upright*(Vector3(.05,-.585,-.1) if s>0 else Vector3(-.42,.16,.3)),down)
			held=maxf(held,down)
			curl=lerpf(curl,.95 if s>0 else .1,down)
			rate=40.
		if guard and s<0:
			target=Vector3(.05,.05+.012*sin(clock_s*3.),-.53)
			held=1.
			fan=.7
			curl=.03
		if keys:
			if s<0:keys=_keys(id,maxf(0.,t+LEAD.off))
			elif i==1:keys=_keys(id,t)
			var hand:Array=HANDS[id]
			var fired:=smoothstep(.42,.5,t) if id in [1,2,FINISHER] else smoothstep(.1,.25,t)
			# the wrists keep weaving small opposed circles while a spell is held
			var weave:=Vector3(cos(clock_s*6.2)*s,sin(clock_s*6.2+.6*s),0.)*.026*smoothstep(.0,.2,t)
			var tremble:=weave+Vector3(sin(clock_s*41.+s),sin(clock_s*37.),0)*.006*(1. if charging or id in [6,11] else .25)
			target=target.lerp((keys[1-i]+tremble).rotated(RIGHT,clampf(aim_pitch,-1.2,1.2)*hand[3]*(1.-soar*.6)),cover)
			held=maxf(held*(1.-cover),cover)
			fan=lerpf(fan,hand[0],cover)
			curl=lerpf(curl,lerpf(hand[1],hand[2],fired),cover)
			rate=52.
		# bolts: the arm stays out along the line of fire and gives a little with every shot
		if s>0 and aimed>.001:
			var kick:=(1.-smoothstep(.02,.17,_shot))*aimed
			# out past the shoulder and a little low, which puts the raised palm itself on the line
			target=target.lerp(_line()*(.575-.075*kick)+Vector3(.07,-.03+.035*kick,0.),aimed)
			held=maxf(held,aimed)
			fan=lerpf(fan,.3+.3*kick,aimed)
			curl=lerpf(curl,.1,aimed)
			rate=48.
			goal_twist+=Vector3(-.03,.2-.09*kick,-.03)*aimed
			goal_hips+=Vector3(-.012,-.015,-.02-.02*kick)*aimed
		reach[i]=lerpf(reach[i],held,1.-exp(-dt*(42. if held>reach[i] else 13.)))
		# late weight in the free hands, the trailing one a little more
		target+=(trail*(1.15 if s<0 else .85)+Vector3(.12*s,-.05,.42)*_squat*lift)*(1.-reach[i])*(1.-.6*soar)
		var behind:Vector3=target-_wrist[i] if _settled else O
		if _settled:
			# a hand has weight: it swings past where it was sent. A hand taking aim does not
			var sure:=aimed if s>0 else maxf(slam,1. if guard else 0.)
			var pull:=_springy(_wrist[i],_wrist_v[i],target,dt,lerpf(rate*(.86 if keys else 1.35),rate*1.8,sure),lerpf(.56 if keys else .72,1.,sure))
			_wrist[i]=pull[0]
			_wrist_v[i]=pull[1]
		else:
			_wrist[i]=target
			_wrist_v[i]=O
		_reach(arms[i][0],arms[i][1],_wrist[i],Vector3(.55*s,-.62,.75),.315,.278,dt,rate*1.7)
		arms[i][2].quaternion=_sweep(arms[i][2].quaternion,Quaternion.from_euler(Vector3(-.13*held+.5*held*fan,-s*fan*.6,-s*(.06+.3*fan))),dt,30.)
		# Fingers follow the wrist like a brush: they trail a moving arm and unroll when it stops.
		var local:Vector3=(arms[i][0].quaternion*arms[i][1].quaternion).inverse()*behind
		_flow[i]=_flow[i].lerp((local*rate*.075).limit_length(.85),1.-exp(-dt*13.))
		var brush:=Quaternion(Vector3.DOWN,(Vector3.DOWN-_flow[i]*Vector3(1.,.2,1.)).normalized())
		arms[i][2].quaternion=(arms[i][2].quaternion*Quaternion.IDENTITY.slerp(brush,.35)).normalized()
		arms[i][3].quaternion=_sweep(arms[i][3].quaternion,Quaternion(FWD,s*curl),dt,30.)
	var quick:=34. if keys else (30. if aimed>.5 else 17.)
	var turned:=_springy(twist,_twist_v,goal_twist,dt,quick,.58 if keys else .7)
	twist=turned[0]
	_twist_v=turned[1]
	var moved:=_springy(hips,_hips_v,goal_hips,dt,quick,.62 if keys else .7)
	hips=moved[0]
	_hips_v=moved[1]

func crouch(power:float):
	slam=power

## Out of a dash: the feet stop first and the rest of her catches up.
func arrive():
	_squat_v+=15.
	_lean_v.x-=5.5
	_sway_v+=Vector3(0.,-1.2,-3.4)
	_twist_v+=Vector3(-3.,2.2*_roll,0.)

## Weight in the captured layer. The knees give under a jump, a landing or a hard stop, and the arms
## hang from the body as a chain: whatever tips it reaches the hands last, and they swing through.
func _carry(dt:float,braking:float):
	var h:=dt*.25
	for n in 4:
		_squat_v+=((braking-_squat)*400.-_squat_v*17.)*h
		_squat=clampf(_squat+_squat_v*h,-.22,.75)
		var before:=_lean*1.5-Vector2(_squat*.95,0.)
		for i in 3:
			_whip_v[i]+=((before-_whip[i])*[130.,95.,80.][i]-_whip_v[i]*[11.,8.5,7.][i])*h
			_whip[i]=(_whip[i]+_whip_v[i]*h).limit_length(.9)
			before=_whip[i]*1.12
	var give:=maxf(0.,_squat)
	motion.q[motion.CHEST]=Quaternion(RIGHT,-.55*_squat)*motion.q[motion.CHEST]
	for leg in motion.LEG:
		motion.q[leg]=Quaternion(RIGHT,give)*motion.q[leg]
		motion.q[leg+1]=Quaternion(RIGHT,-give)*motion.q[leg+1]
	motion.hip.y-=.87*(1.-cos(give))
	for arm in motion.ARM:
		var out:=.2*give*(1. if arm==motion.ARM[1] else -1.)
		for i in 3:
			motion.q[arm+1+i]=Quaternion.from_euler(Vector3(_whip[i].x,0.,_whip[i].y+out))*motion.q[arm+1+i]

## A blow: the body gives at the hips and the limbs follow.
func jolt(push:Vector3):
	_sway_v+=push.limit_length(2.)*1.5
	twist+=Vector3(push.z*.2,-push.x*.3,push.x*.12)

func toss(force:float):
	stunt="toss"
	_stunt_t=0.
	_flip=TAU*(2. if force>42. else 1. if force>24. else 0.)

func drop():
	stunt="lie"
	_stunt_t=0.
	_flip=0.

func lie(left:float):
	if stunt=="lie" and left<RISE:
		stunt="rise"
		_stunt_t=0.

func hang():
	stunt="hang"

## Out of the tumble and into the air, the last of the turn carried through.
func right():
	if stunt!="":asc=1.
	stunt=""
	_sway_v+=Vector3(0.,-2.6,1.6)

func settle():
	stunt=""
	_flip=0.

func reset_after_fall():
	reset_dive()
	_stunt_w=0.
	motion.stunt.clear()
	motion.stunt_w=0.
	motion.flip=0.
	motion.airtime=0.
	motion.landing=1.
	_shot=1.
	aimed=0.

func _stunts(dt:float):
	_stunt_t+=dt
	_stunt_w=move_toward(_stunt_w,1. if stunt!="" else 0.,dt*(11. if stunt!="" else 4.6))
	# most of the somersault happens early, and it eases into the last quarter
	var turn:=minf(_flip,dt*(2.2+_flip*1.9)*(1. if stunt=="toss" else 2.4))
	_flip-=turn
	var frame:=0.
	match stunt:
		"toss":frame=lerpf(1.,7.,_ease("s",clampf(_stunt_t/.3,0.,1.)))+.8*sin(_stunt_t*5.)
		"lie":frame=8.+15.*_ease("s",clampf(_stunt_t/.6,0.,1.))
		"hang":frame=8.+1.5*sin(clock_s*9.)
		"rise":
			frame=21.+21.*_ease("s",clampf(_stunt_t/RISE,0.,1.))
			if _stunt_t>=RISE:
				stunt=""
				_sway_v+=Vector3(0.,-1.4,0.)
	if stunt!="":motion.stunt=["roll" if stunt=="rise" else "knock",frame]
	motion.stunt_w=smoothstep(0.,1.,_stunt_w)
	motion.flip=_flip

# Two springs in a chain. Speed changes push the hips; the hips' lag pulls the hands and feet,
# so they start late, swing past and settle after everything else has stopped.
func _weight(dt:float,push:Vector3,cast:int,phase:float):
	if cast>0 and cast!=_cast_was:_sway_v+=Vector3(0.,-.5,.95)       # draws back before the spell
	if cast>0 and phase>=.45 and _phase_was<.45:_sway_v+=Vector3(0.,.35,-1.9) # and goes through with it
	_cast_was=cast
	_phase_was=phase if cast>=0 else 0.
	var h:=dt*.5
	for i in 2:
		_sway_v+=(-push.limit_length(90.)*.05-sway*120.-_sway_v*10.)*h
		sway=(sway+_sway_v*h).limit_length(.17)
		_trail_v+=((sway*1.7-trail)*64.-_trail_v*7.)*h
		trail=(trail+_trail_v*h).limit_length(.24)

func reset_dive():
	slam=0.
	sink=0.
	_dive_progress=0.
	dive=0.
	dive_pitch=0.

func _dive(dt:float,down:float,flat:float,flying:bool,clearance:float):
	# The line from hips to head starts upright. Pitch it forward a quarter
	# turn, then follow the descent angle. Keep the sign through the pullout
	# so the skeleton never switches rotation directions at 180 degrees.
	var slope:=atan2(maxf(0.,down),maxf(.0001,flat))
	# Headfirst belongs to boosted flight. At cruising speed she sinks upright.
	var want:=smoothstep(.31,1.06,slope)*smoothstep(28.,42.,Vector2(down,flat).length()) if flying else 0.
	if want>.001:
		var angle:=-PI*.5-slope
		_dive_angle=move_toward(_dive_angle,angle,dt*6.) if dive>.01 else angle
	var goal:=minf(want,clearance)
	_dive_progress=move_toward(_dive_progress,goal,dt*(4.45 if goal>_dive_progress else (5.6 if flying or grounded_last else 2.4)))
	dive=smoothstep(0.,1.,_dive_progress)
	dive_pitch=_dive_angle*dive

func animate(delta:float,velocity:Vector3,flying:bool,grounded:bool,aim_pitch:float,cast:int,phase:float,charging:bool,shield:bool,awakened:bool,clearance:=1.):
	var dt:=clampf(delta,.0001,.066)
	clock_s+=dt
	previous=cast
	_shot+=dt
	aimed=move_toward(aimed,1. if _shot<.5 else 0.,dt*(14. if _shot<.5 else 4.5))
	var flat:=Vector2(velocity.x,velocity.z).length()
	var speed:=velocity.length()
	_dive(dt,-velocity.y,flat,flying,clearance)
	if flying and not flying_last:
		asc=1.
		_squat_v+=15. if grounded_last else 6.
	elif grounded_last and !grounded and velocity.y>3.:_squat_v+=17.        # pushes off
	elif grounded and !grounded_last and !flying and slam<=0. and motion.airtime>.12:
		_squat_v+=clampf(-motion._fall_speed*1.5,4.,20.)                     # and takes it in the knees
	if flying_last and not flying and grounded:
		motion.landing=0.
		motion.hard=.8
	grounded_last=grounded
	flying_last=flying
	asc=move_toward(asc,0.,dt*2.6)
	explode=lerpf(explode,1. if awakened else 0.,1.-exp(-dt*6.))
	# cut in mid-air, the flying pose loosens into the fall instead of snapping
	lift=lerpf(lift,1. if flying else 0.,1.-exp(-dt*(15. if flying else (22. if grounded else 5.))))
	air=lerpf(air,0. if grounded or flying else 1.,1.-exp(-dt*16.))
	run=lerpf(run,smoothstep(.3,3.,flat) if grounded and not flying else 0.,1.-exp(-dt*14.))
	# flight: stretch out with speed, tuck and lean back when it is suddenly gone
	var ahead:=clampf((-velocity.z+absf(velocity.y)*.4)/maxf(1.,speed),0.,1.)
	var casting:=1. if CASTS.has(cast) else 0.
	soar=lerpf(soar,smoothstep(3.,26.,speed)*ahead*lift*(1.-casting*.75),1.-exp(-dt*9.))
	var fast:=smoothstep(28.,42.,speed)
	sink=lerpf(sink,smoothstep(2.5,12.,-velocity.y)*(1.-fast)*(1.-casting) if flying else 0.,1.-exp(-dt*5.))
	slam=move_toward(slam,0.,dt*(1.15 if flat<2. or flat>11. else 3.2)) if grounded and not flying else 0.
	var slowing:=clampf((_speed-speed)/dt/90.,0.,1.) if flying else 0.
	brake=lerpf(brake,slowing*smoothstep(6.,20.,_speed),1.-exp(-dt*(16. if slowing>brake else 5.)))
	# a corkscrew as the boost kicks in
	if flying and _speed<34. and speed>=34. and spin<=0. and velocity.y>-.66*speed and aimed==0.:
		spin=1.
		_roll=-1. if velocity.x>0. or (absf(velocity.x)<1. and bank<0.) else 1.
	_speed=speed
	spin=move_toward(spin,0.,dt*1.9)
	var turn:=clampf(angle_difference(_old_yaw,rotation.y)/dt*.26,-1.,1.)
	_old_yaw=rotation.y
	bank=lerpf(bank,turn,1.-exp(-dt*9.))
	var stride=velocity
	if grounded and !flying:
		stride.x/=WORLD_SCALE
		stride.z/=WORLD_SCALE
	_stunts(dt)
	# The clip sampler owns only motion data. Blend it while the main
	# thread prepares the procedural pose, then join before using its bones.
	var blend:=WorkerThreadPool.add_task(motion.tick.bind(dt,stride,grounded or flying),true,"Wanda motion")
	_pose_arms(cast,phase,charging,shield,aim_pitch-dive_pitch,dt)
	# plant the feet for a cast unless on the move
	var still:=1.-smoothstep(.4,2.,flat)
	_brace=lerpf(_brace,(maxf(casting*(1.-smoothstep(.8,1.,phase)),aimed)) if grounded and not flying else 0.,1.-exp(-dt*(26. if casting else 12.)))
	var wide:=_brace*still
	var knelt:=smoothstep(0.,.45,slam)
	# Standing still, she settles: weight on one hip, hands open, the recorded idle underneath.
	var calm:=grounded and not flying and flat<.25 and casting==0. and _shot>.7 and not shield
	poise=move_toward(poise,1. if calm else 0.,dt*(1.3 if calm else 4.5))
	var ease:=smoothstep(0.,1.,poise)
	var drift:=sin(clock_s*.62)
	var bob:=sin(clock_s*2.1)
	root.position=Vector3(0,.936-.035*wide+lift*(.10+.05*bob)+.05*asc,0)+hips*(lift*.5+wide)+Vector3(.03+.008*drift,-.012,0.)*ease+Vector3(.03*sin(clock_s*.84),0.,.02*sin(clock_s*1.68))*lift*(1.-soar)
	root.position.y-=.87*(1.-cos(maxf(0.,_squat)))*(1.-lift)
	root.position+=Vector3(0.,-.53,.1)*knelt+sway*(.55+.25*lift)*(1.-dive)
	var climb:=atan2(velocity.y,maxf(1.,flat))
	var glide:=clampf(-1.22+.8*climb,-lerpf(1.05,1.9,fast),-.2)
	# drifting backwards she leans into it, legs trailing in front
	var retreat:=lift*clampf(velocity.z*.022,0.,.42)*(1.-dive)
	root.quaternion=Quaternion.from_euler(Vector3(soar*glide+retreat+.42*brake*lift+.1*asc-.9*knelt,0,lift*(bank*.75-clampf(velocity.x*.022,-.5,.5)+.07*sin(clock_s*.84)*(1.-.5*soar))+.045*ease)*(1.-dive))
	if spin>0.:root.quaternion*=Quaternion(UP,_roll*TAU*_ease("s",1.-spin))
	chest.quaternion=Quaternion.from_euler(Vector3(.05*lift-.014*bob+.12*soar,.03*sin(clock_s*.9)-.1*ease,-.09*sin(clock_s*.84-.5)*lift*(1.-soar)-.07*ease)*(1.-dive))
	_pose_legs(dt,maxf(maxf(wide,.42*ease),2.*knelt))
	WorkerThreadPool.wait_for_task_completion(blend)
	_carry(dt,clampf((velocity.z-_pace.z)/dt*.005,0.,.3)*run)
	capture_legs=maxf((1.-lift)*(1.-maxf(maxf(wide,.7*ease),knelt)),motion.stunt_w)
	capture_arms=maxf((1.-lift)*(1.-maxf(.88*ease,knelt)),motion.stunt_w)
	# a dancer's walk: hips and shoulders counter each other, less so at a run
	var step:=run*(1.-smoothstep(4.,9.,flat))
	lean*=Quaternion.from_euler(Vector3(0.,0.,.012*sin(TAU*motion.gait)*step))
	twist+=Vector3(0.,.11*sin(TAU*motion.gait),.05*sin(TAU*motion.gait+.6))*step*dt*12.
	# throw the weight into starts, stops and turns
	var push:Vector3=(velocity-_pace)/dt
	_pace=velocity
	# and into the line of a long fall
	var line:=clampf(velocity.z*.012,-.5,.3)*air
	# on a spring: she tips into it, passes it a little and comes back
	var tip:=Vector2(clampf(push.z*.007,-.24,.24)+line,clampf(-push.x*.006,-.2,.2)+bank*.2*run)
	for i in 2:
		_lean_v+=((tip-_lean)*115.-_lean_v*13.)*dt*.5
		_lean+=_lean_v*dt*.5
	lean=Quaternion.from_euler(Vector3(_lean.x,0.,_lean.y))
	_weight(dt,push,cast,phase)
	var glance:=wrapf(atan2(-sight.x,-sight.z)-rotation.y,-PI,PI)*aimed
	var look:=Vector3(clampf(aim_pitch*.75,-.8,.85),.34*bank+clampf(glance,-1.,1.),0).lerp(Vector3(1.04,0.,0.),dive)
	gaze=gaze.slerp(Quaternion.from_euler(look),1.-exp(-dt*16.))
	# Let landings, casts, grapples and recovery finish before entering idle.
	# Both controllers keep their own clock so a transition never restarts a loop.
	var idle:bool=calm and not charging and not awakened and not shield and cast<0 \
		and aimed==0. and slam==0. and stunt=="" and motion.stunt_w<.002 \
		and motion.landing>=.55 and motion.force==""
	if not _settled:
		rest_weight=1. if idle else 0.
	else:
		rest_weight=move_toward(rest_weight,1. if idle else 0.,dt*(5. if idle else 15.))
	if rest_weight>0.:rest_pose.sample(motion._time,false)
	_settled=true
	outfit.apply(self,dt,velocity)
