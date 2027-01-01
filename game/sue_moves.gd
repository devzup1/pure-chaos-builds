extends RefCounted
## The Invisible Woman's own movements. hero.gd plays them over whatever her legs are doing.
## A key: time, easing into it, right wrist, left wrist (metres from the shoulder, seen from her body and not from her
## turning chest), torso (pitch, yaw, roll), hips (sideways, up, back), right hand, left hand, right foot, left foot.
## Every move draws back against its own direction, strikes, runs on past the mark and settles into rest.
const O:=Vector3.ZERO
const EASE:={s=[.42,0.,.3,1.],x=[.1,.7,.3,1.],b=[.32,0.,.18,1.34],i=[.5,0.,.85,.6]}
## Which way the fingers point, which way the palm faces, curl, spread, where the elbow goes. For the right hand.
const HANDS:={
	palm=[Vector3(-.08,.95,-.3),Vector3(0.,-.25,-1.),.03,.5,Vector3(.6,-.62,.5)],
	gather=[Vector3(-.55,.5,-.55),Vector3(-.4,.2,-.9),.14,.3,Vector3(.9,-.3,.5)],
	fist=[Vector3(-.1,0.,-1.),Vector3(-.2,-1.,0.),1.,-.3,Vector3(.5,-.7,.4)],
	guard=[Vector3(-.3,.8,-.5),Vector3(-.95,-.1,.15),1.,-.3,Vector3(.35,-1.,.2)],
	hook=[Vector3(-.9,.05,-.4),Vector3(0.,-1.,0.),1.,-.3,Vector3(1.,.25,.3)],
	upper=[Vector3(-.05,.95,-.3),Vector3(-.1,.3,1.),1.,-.3,Vector3(.35,-1.,-.1)],
	lift=[Vector3(.35,.15,-.9),Vector3(-.1,1.,.1),.1,.45,Vector3(.7,-.8,.2)],
	high=[Vector3(.75,.3,.45),Vector3(0.,1.,-.1),.06,.5,Vector3(1.,-.1,-.25)],
	press=[Vector3(.5,-.05,-.85),Vector3(0.,-1.,0.),.06,.45,Vector3(.6,-.4,.75)],
	thrust=[Vector3(.72,-.6,.25),Vector3(-.1,-.75,.6),.07,.4,Vector3(.6,-.2,.9)],
	point=[Vector3(-.06,.1,-1.),Vector3(-.45,-.85,0.),.07,0.,Vector3(.5,-.7,.5)],
	claw=[Vector3(-.05,.68,-.72),Vector3(-.1,-.7,-.7),.27,.75,Vector3(.6,-.7,.5)],
	temple=[Vector3(-.72,.66,.12),Vector3(-.55,-.35,.35),.16,-.2,Vector3(.75,-.6,-.35)],
	rest=[Vector3(0.,-.95,-.3),Vector3(-.9,0.,.4),.2,0.,Vector3(.5,-.5,.8)]}
## Moves that are held: the hands keep weaving at the end of them.
const HELD:=[16,18,23,25]
const BLOWS:=[20,21,22,26,27,28,29]
const BOLT_L:=14
const BOLT_R:=15
const GRIP:=16
const HURL:=17
const CHARGE:=18
const FIELD:=19
const LIFT:=23
const PUSH:=24
const VOLLEY:=25
const CALL:=30
const THROW:=31
const VEIL:=32
const SHIELD:=33
## Three rounds of blows: move, seconds it takes, when it lands, when the next may start.
const ROUNDS:=[
	[[20,.56,.15,.4],[21,.62,.17,.46],[22,.94,.29,.8]],
	[[26,.56,.15,.4],[27,.62,.17,.46],[29,.94,.29,.8]],
	[[20,.56,.15,.4],[21,.62,.17,.46],[28,.94,.29,.8]]]

static var CASTS:=_all()

static func _all()->Dictionary:
	var moves:={
	# One palm strikes while the other draws back: the end of one is the start of the other.
	BOLT_L:[[0.,"s",Vector3(.03,.04,-.54),Vector3(-.17,-.05,-.13),Vector3(-.05,.26,-.03),Vector3(0.,-.03,-.05),"palm","gather"],
		[.07,"s",Vector3(.06,.03,-.47),Vector3(-.19,-.02,-.05),Vector3(.05,.31,-.05),Vector3(-.02,-.03,.02),"palm","gather"],
		[.2,"x",Vector3(.18,-.1,-.16),Vector3(.02,.04,-.588),Vector3(-.13,-.4,.06),Vector3(.01,-.05,-.12),"gather","palm"],
		[.36,"s",Vector3(.2,-.13,-.1),Vector3(.0,.1,-.5),Vector3(-.03,-.33,.05),Vector3(.01,-.03,-.05),"gather","palm"],
		[.6,"s",Vector3(.18,-.12,-.14),Vector3(.0,.05,-.56),Vector3(-.06,-.28,.03),Vector3(0.,-.03,-.06),"gather","palm"],
		[1.,"s",Vector3(.16,-.18,-.24),Vector3(-.05,-.04,-.46),Vector3(-.02,-.12,.01),Vector3(0.,-.01,-.02),"gather","palm"]],
	GRIP:[[0.,"s",Vector3(.2,-.3,-.2),Vector3(-.16,-.25,-.2),O,O,"rest","rest"],
		[.24,"s",Vector3(.3,-.06,-.1),Vector3(-.02,.02,-.26),Vector3(.1,-.34,.05),Vector3(.03,-.05,.07),"gather","temple"],
		[.52,"b",Vector3(.01,.1,-.57),Vector3(.11,.2,-.15),Vector3(-.13,.3,-.04),Vector3(-.02,-.06,-.1),"claw","temple"],
		[1.,"s",Vector3(.05,.13,-.52),Vector3(.11,.21,-.14),Vector3(-.05,.22,-.03),Vector3(-.01,-.04,-.05),"claw","temple"]],
	HURL:[[0.,"s",Vector3(.05,.13,-.5),Vector3(.06,.14,-.2),Vector3(-.04,.2,-.02),Vector3(0.,-.03,-.04),"claw","temple"],
		[.13,"s",Vector3(.3,.24,-.02),Vector3(-.1,.02,-.42),Vector3(.2,-.5,.1),Vector3(.05,-.07,.13),"claw","palm",Vector3(.02,0.,.08)],
		[.31,"b",Vector3(-.08,.06,-.58),Vector3(-.26,-.26,.1),Vector3(-.24,.6,-.07),Vector3(-.03,-.12,-.22),"palm","rest",O,Vector3(0.,0.,-.16)],
		[.5,"s",Vector3(-.26,-.2,-.44),Vector3(-.3,-.2,.18),Vector3(-.32,.76,-.05),Vector3(-.03,-.11,-.18),"point","rest",O,Vector3(0.,0.,-.16)],
		[.76,"s",Vector3(-.06,-.28,-.38),Vector3(-.24,-.32,-.02),Vector3(-.12,.34,-.02),Vector3(-.01,-.05,-.08),"rest","rest"],
		[1.,"s",Vector3(.18,-.36,-.22),Vector3(-.18,-.38,-.14),O,O,"rest","rest"]],
	# Arms sweep low, open and rise: the spikes take shape behind them.
	CHARGE:[[0.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"],
		[.26,"s",Vector3(-.02,-.34,-.34),Vector3(.02,-.34,-.34),Vector3(-.2,0.,0.),Vector3(0.,-.11,.05),"press","press"],
		[.6,"s",Vector3(.47,.04,-.17),Vector3(-.47,.04,-.17),Vector3(.17,0.,0.),Vector3(0.,-.01,-.06),"lift","lift",Vector3(.05,0.,.05),Vector3(-.05,0.,-.05)],
		[.8,"s",Vector3(.45,.17,-.2),Vector3(-.45,.17,-.2),Vector3(.2,0.,0.),Vector3(0.,0.,-.07),"lift","lift",Vector3(.05,0.,.05),Vector3(-.05,0.,-.05)],
		[1.,"s",Vector3(.44,.1,-.24),Vector3(-.44,.1,-.24),Vector3(.13,0.,0.),Vector3(0.,-.03,-.05),"lift","lift",Vector3(.05,0.,.05),Vector3(-.05,0.,-.05)]],
	VOLLEY:[[0.,"s",Vector3(.44,.1,-.24),Vector3(-.44,.1,-.24),Vector3(.13,0.,0.),Vector3(0.,-.03,-.05),"lift","lift"],
		[.22,"s",Vector3(.36,.3,-.03),Vector3(-.36,.12,-.2),Vector3(.21,-.42,.05),Vector3(.04,-.06,.1),"gather","lift",Vector3(0.,0.,.08)],
		[.52,"b",Vector3(-.01,.07,-.585),Vector3(-.42,-.1,.12),Vector3(-.17,.46,-.05),Vector3(-.02,-.09,-.17),"point","press",O,Vector3(0.,0.,-.18)],
		[1.,"s",Vector3(.01,.05,-.56),Vector3(-.4,-.14,.1),Vector3(-.1,.4,-.04),Vector3(-.01,-.07,-.13),"point","press",O,Vector3(0.,0.,-.18)]],
	FIELD:[[0.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"],
		[.17,"s",Vector3(-.26,-.16,-.34),Vector3(.02,.02,-.38),Vector3(-.08,.5,-.07),Vector3(-.04,-.09,.06),"gather","gather"],
		[.4,"b",Vector3(.34,.24,-.4),Vector3(-.3,-.1,-.3),Vector3(.1,-.42,.08),Vector3(.03,-.03,-.09),"palm","press",Vector3(.08,0.,0.)],
		[.56,"s",Vector3(.46,.3,-.2),Vector3(-.4,-.14,-.14),Vector3(.15,-.56,.1),Vector3(.04,-.01,-.09),"palm","press",Vector3(.08,0.,0.)],
		[.8,"s",Vector3(.34,.06,-.3),Vector3(-.3,-.22,-.16),Vector3(.05,-.24,.04),Vector3(.02,-.02,-.04),"press","rest"],
		[1.,"s",Vector3(.22,-.34,-.2),Vector3(-.2,-.36,-.16),O,O,"rest","rest"]],
	# Reaches up for it, and brings it down.
	CALL:[[0.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"],
		[.16,"s",Vector3(.14,-.42,-.24),Vector3(-.14,-.42,-.24),Vector3(-.24,0.,0.),Vector3(0.,-.16,.05),"lift","lift"],
		[.38,"b",Vector3(.2,.54,-.1),Vector3(-.2,.5,-.12),Vector3(.26,0.,0.),Vector3(0.,.04,-.08),"high","high"],
		[.52,"s",Vector3(.18,.55,.02),Vector3(-.18,.52,0.),Vector3(.34,-.06,0.),Vector3(0.,.04,-.03),"high","high"],
		[.66,"x",Vector3(.1,-.16,-.55),Vector3(-.1,-.12,-.55),Vector3(-.38,.05,0.),Vector3(0.,-.2,-.14),"press","press"],
		[.78,"s",Vector3(.14,-.3,-.47),Vector3(-.14,-.28,-.47),Vector3(-.42,.03,0.),Vector3(0.,-.22,-.1),"press","press"],
		[1.,"s",Vector3(.2,-.36,-.2),Vector3(-.2,-.36,-.2),O,O,"rest","rest"]],
	# Hands under the whole weight of it: it sticks, comes loose, is caught again and goes up.
	LIFT:[[0.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"],
		[.05,"s",Vector3(.34,-.14,-.2),Vector3(-.34,-.14,-.2),Vector3(.14,0.,0.),Vector3(0.,.01,0.),"press","press"],
		[.1,"s",Vector3(.22,-.47,-.28),Vector3(-.22,-.47,-.28),Vector3(-.48,0.,0.),Vector3(0.,-.33,.06),"lift","lift",Vector3(.13,0.,0.),Vector3(-.13,0.,0.)],
		[.17,"s",Vector3(.24,-.42,-.32),Vector3(-.24,-.42,-.32),Vector3(-.4,.05,.03),Vector3(0.,-.31,.04),"lift","lift",Vector3(.13,0.,0.),Vector3(-.13,0.,0.)],
		[.3,"s",Vector3(.31,-.06,-.42),Vector3(-.31,-.06,-.42),Vector3(-.06,-.05,-.03),Vector3(0.,-.19,-.02),"lift","lift",Vector3(.13,0.,0.),Vector3(-.13,0.,0.)],
		[.37,"s",Vector3(.32,.1,-.38),Vector3(-.32,.06,-.38),Vector3(.1,.04,0.),Vector3(0.,-.1,-.04),"lift","lift",Vector3(.13,0.,0.),Vector3(-.13,0.,0.)],
		[.45,"s",Vector3(.3,-.04,-.34),Vector3(-.3,-.02,-.34),Vector3(-.16,0.,0.),Vector3(0.,-.25,.04),"lift","lift",Vector3(.13,0.,0.),Vector3(-.13,0.,0.)],
		[.6,"b",Vector3(.2,.54,-.13),Vector3(-.2,.54,-.13),Vector3(.2,0.,0.),Vector3(0.,-.02,-.05),"high","high",Vector3(.1,0.,0.),Vector3(-.1,0.,0.)],
		[1.,"s",Vector3(.21,.52,-.1),Vector3(-.21,.52,-.1),Vector3(.15,0.,0.),Vector3(0.,-.06,-.03),"high","high",Vector3(.1,0.,0.),Vector3(-.1,0.,0.)]],
	THROW:[[0.,"s",Vector3(.21,.52,-.1),Vector3(-.21,.52,-.1),Vector3(.15,0.,0.),Vector3(0.,-.06,-.03),"high","high"],
		[.17,"s",Vector3(.22,.46,.2),Vector3(-.22,.46,.2),Vector3(.44,0.,0.),Vector3(0.,-.1,.19),"high","high",Vector3(.06,0.,.14)],
		[.35,"b",Vector3(.1,.12,-.57),Vector3(-.1,.12,-.57),Vector3(-.46,0.,0.),Vector3(0.,-.17,-.28),"palm","palm",Vector3(.05,.04,-.02),Vector3(0.,0.,-.3)],
		[.5,"s",Vector3(.16,-.28,-.46),Vector3(-.16,-.28,-.46),Vector3(-.62,.04,0.),Vector3(0.,-.24,-.24),"press","press",Vector3(.05,.04,-.02),Vector3(0.,0.,-.3)],
		[.76,"s",Vector3(.24,-.36,-.26),Vector3(-.24,-.36,-.26),Vector3(-.26,.02,0.),Vector3(0.,-.11,-.1),"press","press",O,Vector3(0.,0.,-.15)],
		[1.,"s",Vector3(.2,-.4,-.14),Vector3(-.2,-.4,-.14),O,O,"rest","rest"]],
	# Both hands close on the middle of her, and a whole street is shoved away.
	PUSH:[[0.,"s",Vector3(.18,-.3,-.22),Vector3(-.18,-.3,-.22),O,O,"rest","rest"],
		[.13,"s",Vector3(-.06,-.13,-.2),Vector3(.06,-.13,-.2),Vector3(.24,0.,0.),Vector3(0.,-.15,.17),"gather","gather",Vector3(.03,0.,.12)],
		[.23,"b",Vector3(-.08,.05,-.575),Vector3(.08,.05,-.575),Vector3(-.36,0.,0.),Vector3(0.,-.15,-.27),"palm","palm",Vector3(.02,.03,.02),Vector3(0.,0.,-.24)],
		[.36,"s",Vector3(0.,.1,-.56),Vector3(0.,.1,-.56),Vector3(-.27,0.,0.),Vector3(0.,-.11,-.21),"palm","palm",Vector3(.02,0.,.02),Vector3(0.,0.,-.24)],
		[.6,"s",Vector3(.13,.03,-.52),Vector3(-.13,.03,-.52),Vector3(-.17,.02,0.),Vector3(0.,-.09,-.14),"palm","palm",O,Vector3(0.,0.,-.2)],
		[.8,"s",Vector3(.26,-.16,-.38),Vector3(-.26,-.16,-.38),Vector3(-.05,0.,0.),Vector3(0.,-.04,-.05),"press","press"],
		[1.,"s",Vector3(.2,-.36,-.2),Vector3(-.2,-.36,-.2),O,O,"rest","rest"]],
	# Draws the veil down over herself.
	VEIL:[[0.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"],
		[.24,"s",Vector3(-.16,.3,-.28),Vector3(.16,.34,-.24),Vector3(.1,0.,0.),Vector3(0.,.02,0.),"gather","gather"],
		[.62,"s",Vector3(.28,-.24,-.34),Vector3(-.28,-.24,-.34),Vector3(-.15,0.,0.),Vector3(0.,-.09,0.),"press","press"],
		[1.,"s",Vector3(.24,-.42,-.1),Vector3(-.24,-.42,-.1),O,O,"rest","rest"]],
	# For the loading picture: she throws a shield up at the lens. It gives a little and is pressed out again.
	SHIELD:[[0.,"s",Vector3(.4,.1,.3),Vector3(-.4,-.12,-.43),Vector3(-.2,-.62,.2),Vector3(.02,-.14,-.2),"thrust","palm",Vector3(.06,0.,.1),Vector3(0.,.06,-.2)],
		[1.,"s",Vector3(.42,.16,.27),Vector3(-.36,-.08,-.47),Vector3(-.15,-.72,.24),Vector3(.03,-.1,-.24),"thrust","palm",Vector3(.06,0.,.1),Vector3(0.,.06,-.2)]],
	# Jab, left. The other fist stays at her chin.
	20:[[0.,"s",Vector3(.01,.08,-.25),Vector3(-.03,.07,-.31),Vector3(-.04,-.1,0.),Vector3(0.,-.06,-.02),"guard","guard"],
		[.11,"s",Vector3(.01,.09,-.24),Vector3(-.12,.02,-.17),Vector3(.05,.3,-.05),Vector3(-.03,-.08,.07),"guard","guard"],
		[.27,"x",Vector3(.03,.06,-.19),Vector3(.1,.07,-.58),Vector3(-.13,-.46,.07),Vector3(.02,-.08,-.19),"guard","fist",Vector3(.03,.02,0.),Vector3(0.,0.,-.2)],
		[.4,"s",Vector3(.03,.07,-.2),Vector3(.12,.05,-.55),Vector3(-.15,-.52,.07),Vector3(.02,-.08,-.18),"guard","fist",Vector3(.03,.02,0.),Vector3(0.,0.,-.2)],
		[.7,"s",Vector3(.01,.08,-.25),Vector3(-.03,.07,-.33),Vector3(-.05,-.12,.02),Vector3(0.,-.06,-.05),"guard","guard",O,Vector3(0.,0.,-.1)],
		[1.,"s",Vector3(.06,-.06,-.26),Vector3(-.06,-.06,-.28),O,Vector3(0.,-.02,0.),"guard","guard"]],
	# Cross, right, off the back foot.
	21:[[0.,"s",Vector3(.02,.07,-.24),Vector3(.02,.07,-.4),Vector3(-.05,-.2,.02),Vector3(0.,-.06,-.05),"guard","guard",O,Vector3(0.,0.,-.1)],
		[.13,"s",Vector3(.19,0.,-.08),Vector3(-.01,.08,-.3),Vector3(.08,-.5,.07),Vector3(.05,-.1,.1),"guard","guard",Vector3(.02,0.,.05)],
		[.28,"x",Vector3(-.12,.06,-.58),Vector3(-.01,.08,-.2),Vector3(-.22,.72,-.1),Vector3(-.03,-.12,-.25),"fist","guard",Vector3(0.,.05,-.1),Vector3(0.,0.,-.2)],
		[.42,"s",Vector3(-.16,.02,-.54),Vector3(-.01,.08,-.2),Vector3(-.26,.82,-.1),Vector3(-.03,-.12,-.24),"fist","guard",Vector3(0.,.05,-.1),Vector3(0.,0.,-.2)],
		[.72,"s",Vector3(.01,.06,-.3),Vector3(-.02,.08,-.25),Vector3(-.06,.22,-.02),Vector3(0.,-.07,-.07),"guard","guard",O,Vector3(0.,0.,-.1)],
		[1.,"s",Vector3(.06,-.06,-.26),Vector3(-.06,-.06,-.26),O,Vector3(0.,-.02,0.),"guard","guard"]],
	# The great hook, left: her whole body unwinds behind it.
	22:[[0.,"s",Vector3(-.05,.06,-.4),Vector3(-.03,.08,-.25),Vector3(-.08,.3,-.03),Vector3(0.,-.07,-.08),"guard","guard"],
		[.19,"s",Vector3(.01,.09,-.3),Vector3(-.44,0.,.12),Vector3(.1,.85,-.13),Vector3(-.07,-.17,.11),"guard","hook",O,Vector3(-.05,0.,.05)],
		[.32,"b",Vector3(.03,.08,-.2),Vector3(.24,.08,-.45),Vector3(-.17,-.8,.14),Vector3(.05,-.13,-.24),"guard","hook",Vector3(.04,.03,0.),Vector3(0.,0.,-.26)],
		[.46,"s",Vector3(.06,.04,-.14),Vector3(.4,.03,-.2),Vector3(-.13,-1.12,.15),Vector3(.06,-.12,-.2),"guard","hook",Vector3(.04,.03,0.),Vector3(0.,0.,-.26)],
		[.74,"s",Vector3(.04,.02,-.26),Vector3(.06,0.,-.36),Vector3(-.05,-.34,.04),Vector3(.01,-.06,-.08),"guard","guard",O,Vector3(0.,0.,-.1)],
		[1.,"s",Vector3(.16,-.3,-.24),Vector3(-.16,-.3,-.24),O,O,"rest","rest"]],
	# Both palms, from the hip.
	28:[[0.,"s",Vector3(-.05,.04,-.4),Vector3(-.03,.06,-.25),Vector3(-.08,.3,-.03),Vector3(0.,-.07,-.08),"guard","guard"],
		[.19,"s",Vector3(.06,-.3,.0),Vector3(.3,-.22,-.12),Vector3(.06,-.72,.08),Vector3(.06,-.22,.15),"gather","gather",Vector3(.03,0.,.06)],
		[.32,"b",Vector3(-.1,.02,-.57),Vector3(.1,.02,-.57),Vector3(-.38,.06,0.),Vector3(0.,-.17,-.32),"palm","palm",Vector3(.02,.05,0.),Vector3(0.,0.,-.34)],
		[.48,"s",Vector3(-.02,.1,-.55),Vector3(.02,.1,-.55),Vector3(-.28,.03,0.),Vector3(0.,-.13,-.26),"palm","palm",Vector3(.02,.03,0.),Vector3(0.,0.,-.34)],
		[.74,"s",Vector3(.18,-.1,-.42),Vector3(-.18,-.1,-.42),Vector3(-.1,0.,0.),Vector3(0.,-.06,-.1),"palm","palm",O,Vector3(0.,0.,-.15)],
		[1.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"]],
	# Uppercut, right, out of a deep crouch and up onto her toes.
	29:[[0.,"s",Vector3(.03,.08,-.25),Vector3(.05,.06,-.4),Vector3(-.08,-.3,.03),Vector3(0.,-.07,-.08),"guard","guard"],
		[.19,"s",Vector3(.2,-.45,.02),Vector3(-.02,.1,-.3),Vector3(-.3,-.68,.14),Vector3(.06,-.3,.07),"upper","guard",Vector3(.02,0.,.04)],
		[.32,"b",Vector3(-.1,.4,-.38),Vector3(-.06,.02,-.2),Vector3(.24,.62,-.13),Vector3(-.03,.05,-.2),"upper","guard",Vector3(0.,.1,-.12),Vector3(0.,.03,-.16)],
		[.47,"s",Vector3(-.13,.53,-.16),Vector3(-.1,-.02,-.16),Vector3(.34,.8,-.15),Vector3(-.03,.08,-.17),"upper","guard",Vector3(0.,.12,-.12),Vector3(0.,.05,-.16)],
		[.74,"s",Vector3(.02,.1,-.34),Vector3(-.1,-.04,-.26),Vector3(.02,.2,-.02),Vector3(0.,-.1,-.06),"guard","guard",O,Vector3(0.,0.,-.1)],
		[1.,"s",Vector3(.18,-.34,-.2),Vector3(-.18,-.34,-.2),O,O,"rest","rest"]]}
	moves[BOLT_R]=_mirror(moves[BOLT_L])
	moves[26]=_mirror(moves[20])
	moves[27]=_mirror(moves[21])
	for list in moves.values():
		for key in list:
			while key.size()<10:key.append(O)
	return moves

static func _mirror(list:Array)->Array:
	var flip:=Vector3(-1.,1.,1.)
	var turn:=Vector3(1.,-1.,-1.)
	var made:=[]
	for k in list:
		var feet:Array=[k[9] if k.size()>9 else O,k[8] if k.size()>8 else O]
		made.append([k[0],k[1],k[3]*flip,k[2]*flip,k[4]*turn,k[5]*flip,k[7],k[6],feet[0]*flip,feet[1]*flip])
	return made

## The pose at a time: wrists, torso, hips and feet on smooth arcs through the keys.
static func at(id:int,t:float,curves)->Array:
	var list:Array=CASTS[id]
	var i:=1
	while i<list.size()-1 and t>list[i][0]:i+=1
	var a:Array=list[i-1]
	var b:Array=list[i]
	var p:Array=list[maxi(0,i-2)]
	var q:Array=list[mini(list.size()-1,i+1)]
	var span:float=b[0]-a[0]
	var e:float=curves.bezier(clampf((t-a[0])/span,0.,1.),EASE[b[1]])
	var pose:=[]
	for k in [2,3,4,5,8,9]:
		pose.append(a[k].cubic_interpolate_in_time(b[k],p[k],q[k],e,span,p[0]-a[0] if i>1 else -span,q[0]-a[0] if i<list.size()-1 else span*2.))
	for k in [6,7]: # right hand, left hand: from one shape to the next
		pose.append([a[k],b[k],clampf(e,0.,1.)])
	return pose

## A hand's shape as a turn: x along the fingers, y out of the palm. side: 1 right, -1 left.
static func turn(shape:String,side:int)->Quaternion:
	var f:Vector3=(HANDS[shape][0]*Vector3(side,1.,1.)).normalized()
	var n:Vector3=HANDS[shape][1]*Vector3(side,1.,1.)
	n=(n-f*f.dot(n)).normalized()
	return Basis(f,n,f.cross(n)).get_rotation_quaternion()
