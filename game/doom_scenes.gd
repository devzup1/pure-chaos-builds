extends RefCounted
const GREEN:=Color("30ff77")
const MINT:=Color("c7ffd6")
const RED:=Color("ff1230")
const LIGHT:=Color("ffae97")
var burst:=false
var step:=0
var blast:=Vector3.ZERO
var last_cut:=-1
var opened:=0
var bomb:=-1. # seconds since the great one went off

func tick(b,dt:float):
	if b.time<=dt+.0001:
		step=0
		last_cut=-1
	smoulder(b,dt)
	match b.scene:
		"arrive":intro(b,dt)
		"rise":rise(b,dt)
		"warning":warning(b)
		"impact":impact(b,dt)
		"end":end(b,dt)

func once(t:float,index:int,when:float)->bool:
	if t<when or (step & (1<<index))!=0:return false
	step|=1<<index
	return true

func portal(b,p:Vector3,r:float,dt:float):
	b.rig.gate.visible=r>.02
	if r<.02:return
	var fx=b.fx
	var n:Vector3=b.front
	var x:Vector3=b.right
	var up:=Vector3.UP
	var t:float=b.time
	b.rig.gate.global_position=p
	b.rig.gate.look_at(p-n)
	b.rig.gate.scale=Vector3.ONE*r*2.
	b.rig.portal_light.set_shader_parameter("turn",t)
	fx.light(p+n,7.,14.,GREEN)
	for i in 4:
		var rad:=r*(.84+i*.057)
		fx.ring(p,rad,n,.026 if i!=2 else .069,MINT if i==2 else GREEN,.56,i==0)
	for i in 6:
		var phase:=i*TAU/6.+t*2.2
		var points:=PackedVector3Array()
		for j in 12:
			var a:=phase+j*.078
			var edge:=r*(.93+.053*sin(a*8.+t*4.))
			points.append(p+(x*cos(a)+up*sin(a))*edge+n*.07)
		fx.ribbon(points,.092,GREEN,.88)
		var spot:=points[0]
		fx.mote(spot,(p-spot)*.42+n*1.4,.1,.48,MINT)
		if b.rng.randf()<dt*6.:fx.lightning(spot,p+(spot-p)*.54,.034,MINT,.16)

## The gate in the ground that the pylon rises from.
func well(b,r:float):
	var gate:MeshInstance3D=b.rig.gate
	gate.visible=r>.1
	if r<=.1:return
	var fx=b.fx
	var t:float=b.time
	var p:=Vector3.UP*.4
	gate.global_transform=Transform3D(Basis(Vector3.RIGHT,-PI*.5).scaled(Vector3.ONE*r*2.),p)
	b.rig.portal_light.set_shader_parameter("turn",t)
	fx.light(p+Vector3.UP*5.,12.,r*2.4,GREEN)
	for i in 3:fx.ring(p+Vector3.UP*(.1+.5*i),r*(1.+.035*i),Vector3.UP,.5 if i==0 else .16,MINT if i==0 else GREEN,.95-.2*i,i==1)
	for i in 5: # tongues of light stand up along its rim
		var a:float=i*TAU/5.+t*1.9
		var points:=PackedVector3Array()
		for j in 14:
			var u:=j/13.
			points.append(Vector3(cos(a-u*.9),0.,sin(a-u*.9))*r*(1.-.12*u)+Vector3.UP*(.5+5.*u*u))
		fx.ribbon(points,.5,GREEN if i%2 else LIGHT,.8)
	for i in 3:
		var a:float=b.rng.randf()*TAU
		fx.mote(Vector3(cos(a),.05,sin(a))*r*b.rng.randf_range(.5,1.),Vector3.UP*b.rng.randf_range(9.,26.),.3,1.,MINT if i else GREEN)

## Read both palms after this frame's skeleton pose, including the aim adjustment.
func lift_beams(b):
	var fx=b.fx
	var t:float=b.time
	var palm:Vector3=b.rig.palm()
	var other:Vector3=b.rig.other()
	for hand in [palm,other]:
		fx.orb("doom lift"+("a" if hand==palm else "b"),hand,.45,7,GREEN,1.3)
		b.rig.crackle(hand,hand,.9,t,30)
	if t<=6.85 or t>=10.3:return
	var power:=smoothstep(6.85,7.,t)*(1.-smoothstep(9.9,10.3,t))
	var r:=maxf(5.,23.*smoothstep(6.95,7.7,t))
	# Sweep each strike through a short arc on its own side of the portal.
	var arc:=.52*sin((t-6.85)*2.15)
	var across:Vector3=b.right if (palm-other).dot(b.right)>0. else -b.right
	for s:float in [-1.,1.]:
		var from:Vector3=palm if s<0. else other
		var on:Vector3=b.tower_base+(b.front*sin(arc)-across*s*cos(arc))*r*.62+Vector3.UP*.5
		var way:=(on-from).normalized()
		var side:=way.cross(Vector3.UP).normalized()
		var up:=side.cross(way)
		var length:=from.distance_to(on)
		fx.beam("doom pull%d"%s,from,on,1.7*power,GREEN,1.25,1.)
		fx.strike("doom grip%d"%s,on,-way,2.6*power,GREEN,1.3)
		fx.light(on+Vector3.UP*2.,14.*power,34.,GREEN)
		b.rig.crackle(from,on,1.3,t,90)
		for k in 3: # forks that jump along it, new ones every few frames
			var points:=PackedVector3Array()
			var beat:=floorf(t*24.+k*.37)
			for j in 26:
				var u:=j/25.
				var wide:=(.35+1.5*u)*sin(PI*minf(1.,u*1.04))
				var a:=fposmod(sin(beat*12.9+j*78.2+k*37.7+s)*43758.5,1.)*2.-1.
				var c:=fposmod(sin(beat*7.7+j*39.3+k*11.1+s)*24634.6,1.)*2.-1.
				points.append(from+way*length*u+(side*a+up*c)*wide)
			for j in 25:fx.line(points[j],points[j+1],.07+.13*j/25.,MINT if k else Color.WHITE,.95*power)
		if b.rng.randf()<fx.pace*20.: # and earth themselves in the street
			var out:=Vector3(b.rng.randf_range(-1.,1.),0.,b.rng.randf_range(-1.,1.)).normalized()
			fx.lightning(on,on+out*b.rng.randf_range(7.,17.)+Vector3.UP*b.rng.randf_range(0.,6.),.3,MINT,.16)
		for i in 2:fx.mote(on,Vector3(b.rng.randf_range(-13.,13.),b.rng.randf_range(8.,24.),b.rng.randf_range(-13.,13.)),.28,.8,MINT if i else GREEN,24.)

const OPENING:=3.2 # the pylon unfolds; everything after it waits
func _clock(b)->float:return b.time if b.scene!="arrive" or b.time<10.6 else maxf(10.6,b.time-OPENING)

## Ten limbs of the hero, as pairs of joints: her power is torn out of all of her.
func limbs(b)->PackedVector3Array:
	var kit=b.g.hero.outfit
	var out:=PackedVector3Array()
	for bone in ["pelvis","spine_05","spine_03","head","upperarm_l","lowerarm_l","upperarm_r","lowerarm_r","lowerarm_l","hand_l","lowerarm_r","hand_r","thigh_l","calf_l","thigh_r","calf_r","calf_l","foot_l","calf_r","foot_r"]:
		out.append(b.g.hero.to_global(kit.point(kit.bones[bone])))
	return out

func _open(b,u:float):
	var fx=b.fx
	b.rig.unfold(u)
	var beat:=[b.rig.FEET-.02] # the feet, each tier, the crown
	for i in 5:beat.append(b.rig.FEET+.12+.085*(i+1))
	beat.append(.92)
	while opened<beat.size() and u>=beat[opened]:
		var high:float=b.rig.height*.14*opened
		if opened==0:
			for k in 6:
				var foot:=Vector3(0.,.3,21.).rotated(Vector3.UP,k*TAU/6.)
				fx.dust(foot,4.6,7)
				fx.wave(foot,7.,GREEN,.5)
				for i in 5:fx.mote(foot,Vector3(b.rng.randf_range(-6.,6.),b.rng.randf_range(5.,14.),b.rng.randf_range(-6.,6.)),.2,.9,MINT,16.)
			b.g.city._mark(Vector3.ZERO,24.)
			fx.shake(.75)
			fx.kick=.3
		elif opened<6:
			fx.ring(Vector3.UP*high,19.,Vector3.UP,.3,MINT,1.)
			fx.wave(Vector3.UP*high,24.,GREEN,.35)
			fx.shake(.3)
		else:
			fx.wave(Vector3.UP*b.rig.height,70.,MINT,.9)
			fx.burst(Vector3.UP*b.rig.height*.93,34.,GREEN,10,1.)
			fx.shake(.5)
		opened+=1
	b.rig.spark(1.+1.6*smoothstep(b.rig.FEET,.9,u)+.5*sin(b.time*31.)*smoothstep(.8,1.,u)*(1.-smoothstep(1.,1.12,u)))

func intro(b,dt:float):
	var t:=_clock(b)
	var gate:Vector3=b.base+Vector3.UP*1.85
	var fx=b.fx
	var post:Vector3=Vector3(0.,13.5,27.)-b.right*9. # where he waits while the pylon drains her
	if t<4.9:portal(b,gate,3.25*smoothstep(0.,1.1,t),dt)
	elif t<6.75:b.rig.gate.visible=false
	else:well(b,23.*smoothstep(6.95,7.7,b.time)*(1.-smoothstep(10.9,11.6,b.time)))
	if t>=.86 and t<6.62:
		if !b.unit.visible:
			b.unit.visible=true
			b.rig.play("march",0.)
		b.unit.position=b.base+b.front*lerpf(-1.13,3.4,smoothstep(.86,4.12,t))
	if t>=.86:
		b.rig.crackle(b.unit.position,b.core()+Vector3.UP,.84,b.age,24)
		fx.light(b.core(),3.,9.,GREEN)
	if once(t,1,4.22):
		b.rig.play("banish",.06)
	if t>=4.3 and t<5.5:
		var hand:Vector3=b.rig.palm()
		var size:=smoothstep(4.3,5.5,t)
		fx.orb("doom_blast",hand,.08+.3*size,7,GREEN,1.2)
		b.rig.crackle(hand,hand,.4*size,b.age,30)
		b.attacks.swirl(b,hand,.3+.35*size,b.age,3,.025)
	if once(t,2,5.5):
		blast=b.base+b.front*9.6+Vector3.UP*1.35 # the breast of the man in the middle
		fx.blast(blast,11.,GREEN,1.5)
		fx.burst(blast,13.,GREEN,9,.9)
		fx.wave(blast,20.,GREEN,.7)
		for a in b.allies:
			var d:Vector3=a.position-blast
			b.g.pop.impulse(a,(d.normalized()*.44+b.front+Vector3.UP*.56).normalized()*26.)
	if t>=5.5 and t<5.95:
		var fade:=1.-smoothstep(5.75,5.95,t)
		var way:Vector3=(b.rig.palm()-blast).normalized()
		fx.beam("doom_beam",b.rig.palm(),blast,.3*fade,GREEN,1.2,1.)
		fx.strike("doom hit",blast,way,.34*fade+.02,GREEN,1.2)
		fx.orb("doom_blast",b.rig.palm(),.3*fade+.05,7,GREEN,1.2)
	if once(t,3,6.62):
		b.g.wanted.stand_down()
		b.allies.clear()
		b.unit.rotation.y=b.g.pop._yaw(-b.front) # he turns to the square, where it will stand
		b.rig.play("raise",0.)
		b.rig.tower.visible=true
		b.rig.unfold(0.)
		opened=0
		b.rig.spark(1.)
	if t>=6.62 and t<10.6:
		var u:=smoothstep(7.55,10.35,t)
		b.unit.position=b.base+b.front*3.4+Vector3.UP*7.*smoothstep(6.65,7.7,t)
		b.rig.point(Vector3.ZERO,1.)
		b.rig.tower.position.y=-b.rig.height*(1.-u)
		var tip:Vector3=Vector3.UP*b.rig.height*u
		if once(t,9,6.86):
			fx.wave(Vector3.UP,34.,MINT,.7)
			b.g.city.kit.blast(Vector3.UP,23.,26.) # what stood there is thrown aside
			fx.burst(Vector3.UP,22.,GREEN,10,.8)
			fx.kick=.35
		fx.shake(.24)
		b.rig.crackle(tip,tip,9.,b.age,90)
		fx.light(tip,9.,40.,GREEN)
	if b.time>=10.6 and b.time<10.6+OPENING+.1:
		b.rig.tower.position=Vector3.ZERO
		_open(b,(b.time-10.6)/(OPENING-.35))
	if once(t,4,10.601):
		b.rig.unfold(1.)
		b.unit.position=post
		b.g.hero.visible=true
		b._place(Vector3(0.,19.,112.),post)
		b.rig.play("hover",0.)
	if t>10.6 and t<12.5: # she comes in fast and pulls up
		var u:=1.-pow(1.-clampf((t-10.6)/1.55,0.,1.),2.2)
		var was:Vector3=b.g.body.position
		b.g.body.position=Vector3(0.,lerpf(19.,13.,u),lerpf(112.,61.,u))
		b.coast=(b.g.body.position-was)/maxf(dt,.001)
		b.g.hero.global_position=b.g.body.position
		for i in 2:fx.mote(b.g.body.position+Vector3(b.rng.randf_range(-.4,.4),b.rng.randf_range(.3,1.4),.5),-b.coast*.1,.09,.5,RED)
	if once(t,5,12.5):
		b.coast=Vector3.ZERO
		b.face(b.g.body.position)
		b.unit.rotation.y=b.facing
		b.rig.play("siphon")
		b.g.hero.bind(true)
	if t>=12.5:
		var fall:=smoothstep(15.75,16.6,t)
		b.g.body.position.y=13.-fall*fall*12.98
		b.g.hero.global_position=b.g.body.position
		var heart:Vector3=b.g.body.position+Vector3.UP*1.2
		if t<15.9:
			var loss:=smoothstep(12.6,15.7,t)
			siphon(b,DRAIN,t,1.,smoothstep(12.5,13.7,t),1.05*smoothstep(15.1,15.9,t),RED,GREEN)
			fx.aura("wanda fire",b.g.body.position+Vector3.UP*1.05,Vector2(2.7,3.3)*(1.-.35*loss),RED,1.1*(1.-loss),(DRAIN-heart).normalized()+Vector3.UP*.4)
			b.rig.fill(smoothstep(13.4,15.9,t),t)
			fx.shake(.1+.16*loss)
			if b.rng.randf()<dt*9.:b.g.hero.jolt(Vector3(b.rng.randf_range(-1.,1.),.4,-.8))
	if once(t,6,15.9):
		b.rig.play("hover",.14)
		b.g.hero.toss(10.)
		b.g.flying=false
		fx.wave(Vector3(0.,24.,0.),40.,GREEN,.8)
	if once(t,7,16.6):
		b.g.hero.drop()
		fx.dust(b.g.body.position,1.6,6)
	if t>=15.9:
		b.unit.position=post.lerp(Vector3(0.,17.,28.),smoothstep(15.9,17.3,t))
	if once(t,8,17.3):
		b.rig.shield.visible=true
		b.unit.rotation.y=b.g.pop._yaw(b.front)
		fx.wave(Vector3(0.,17.,0.),46.,GREEN,.9)
	# INTRO already includes OPENING. The retimed clock pauses for the unfolding.
	if b.time>=b.INTRO:b._enter()

const DRAIN:=Vector3(0.,24.,10.8) # where the pylon drinks
## Her power on its way between her and z. head and tail: how much of the way it fills. into: it comes home to her.
func siphon(b,z:Vector3,t:float,power:float,head:float,tail:float,from:Color,to:Color,into:=false):
	var fx=b.fx
	var joints:=limbs(b)
	var heart:Vector3=joints[1]
	var way:=(z-heart).normalized()
	var side:=way.cross(Vector3.UP).normalized()
	var bow:=heart.lerp(z,.5)+Vector3.UP*(5.+1.5*sin(t*1.7))+side*(4.*sin(t*1.1))
	fx.stream("stolen stream",joints,z,bow,from,to,power,head,tail,1.15,2.6 if !into else 9.,into)
	var out:Vector3=(bow-heart).normalized() # it leaves her, and comes home, along the bow
	var skin:=heart+out*.2
	var hers:=power*(smoothstep(.0,.1,head)*(1.-smoothstep(.0,.35,tail)) if !into else smoothstep(.9,1.,head)*(1.-smoothstep(.85,1.,tail)))
	fx.strike("torn out",skin,out,.13+.02*sin(t*19.),from,hers)
	var arrived:=power*smoothstep(.92,1.,head)*(1.-smoothstep(.9,1.05,tail)) if !into else 0.
	fx.strike("drunk in",z,(bow-z).normalized(),.85,to,arrived)
	fx.light(heart.lerp(z,clampf(fposmod(t*.9,1.),tail,head)),6.*power,16.,from.lerp(to,.5))
	if b.rng.randf()<b.fx.pace*8.*power:
		var a:Vector3=joints[b.rng.randi_range(0,19)]
		fx.lightning(a,a+(way+Vector3(b.rng.randf_range(-.8,.8),b.rng.randf_range(-.4,.9),b.rng.randf_range(-.8,.8)))*1.6,.02,from,.14)

func rise(b,dt:float):
	var t:float=b.time
	var fx=b.fx
	if once(t,0,.04):
		fx.wave(b.pillar(),68.,GREEN,1.22)
		fx.blast(Vector3(0.,48.,9.),16.,GREEN,1.4)
	if t<3.6:
		b.rig.collapse(t)
		b.rig.spark(2.5*(.5+.5*sin(t*37.))*(1.-smoothstep(1.,3.,t)))
		var height:float=b.rig.height*(1.-smoothstep(.4,3.55,t))
		# Fixed bursts keep the central column dense through the last falling plate.
		for wave in 9:
			if !once(t,12+wave,1.25+.255*wave):continue
			for i in 10:
				var out:=Vector3.FORWARD.rotated(Vector3.UP,TAU*i/10.+wave*1.52)
				var outer:=i%2==0
				var y:float=b.rng.randf_range(2.,8.) if outer else b.rng.randf_range(6.,16.)
				var origin:Vector3=out*(13. if outer else 5.)+Vector3.UP*y
				var wind:Vector3=out*(29. if outer else 7.)+Vector3.UP*(5. if outer else 16.)
				var color:Color=Color(.57,.52,.46)*b.rng.randf_range(.75,1.12)
				fx.puff(origin,wind,b.rng.randf_range(19.,34.),3.5,color,.88)
		for i in 2:
			var dir:=Vector3(sin(i*3.+t*9.),0.,cos(i*3.+t*9.))
			fx.mote(dir*9.+Vector3.UP*height,dir*8.,1.,1.6,GREEN,24.)
		if b.rng.randf()<dt*12.:
			var way:=Vector3(b.rng.randf_range(-1.,1.),0.,b.rng.randf_range(-1.,1.)).normalized()
			fx.lightning(Vector3.UP*height*b.rng.randf(),way*24.+Vector3.UP*height*b.rng.randf(),.5,GREEN,.22)
	if once(t,1,3.5):
		b.rig.tower.visible=false
		b.rig.pile(b.rig.tower,Vector3.ZERO,Vector2(39.,39.))
		fx.wave(Vector3.ZERO,75.,LIGHT,1.4)
		fx.dust(Vector3.ZERO,34.,24)
	var heart:Vector3=b.g.body.position+Vector3.UP*1.29
	if t>3.6 and t<6.5:
		var u:=smoothstep(3.6,4.,t)*(1.-smoothstep(5.6,6.4,t))
		siphon(b,Vector3(0.,6.,0.),t,1.,smoothstep(3.6,4.8,t),1.05*smoothstep(5.5,6.4,t),RED,LIGHT.lerp(RED,.6),true)
		fx.light(Vector3(0.,6.,0.),9.*u,34.,RED)
	if once(t,2,5.):
		b.rig.play("spent")
	if t>=5. and t<6.69:
		var r:=smoothstep(5.,6.6,t)
		fx.aura("wanda fire",b.g.body.position+Vector3.UP*1.05,Vector2(2.4,2.8)*(1.+.5*r),RED,1.3*r)
		fx.shake(.22*r)
		for i in 3:fx.ring(heart,3.4-2.6*r,Vector3(sin(t*2.+i*2.),.7,cos(t*2.+i*2.)),.028,RED,.9)
		fx.orb("wanda magic",heart,.3+.75*r,8,RED,.5+r)
		fx.light(heart,8.*r,14.,RED)
		for i in 4:
			var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
			fx.mote(heart+way*5.,-way*9.,.1,.5,RED if i else LIGHT)
	if once(t,3,6.69):
		b._empower()
		b.g.magic.awakening.g=b.g
		b.g.magic.awakening.burst(heart,false)
		b.g.hero.jolt(Vector3.UP*.8)
		fx.fervor=1.
		fx.shake(1.)
	if t>6.69:fx.fervor=maxf(fx.fervor,.85-.25*smoothstep(11.,b.RISE,t))
	if once(t,4,8.2):
		b.rig.play("power",.07)
	if t>=8.2:
		var force:=smoothstep(8.2,10.2,t)
		b.fury=maxf(b.fury,.75*force)
		if t<10.25:fx.shake(.3*force)
		elif b.rng.randf()<dt*7.: # what each of them gives off meets in the middle
			var heart_:Vector3=b.g.magic.mana()
			var mid:Vector3=b.core().lerp(heart_,b.rng.randf_range(.35,.65))+Vector3(b.rng.randf_range(-2.,2.),b.rng.randf_range(-2.,2.),b.rng.randf_range(-2.,2.))
			fx.lightning(b.core(),mid,.07,GREEN,.2)
			fx.lightning(heart_,mid,.07,RED,.2)
			fx.flash(mid,2.4,MINT.lerp(LIGHT,b.rng.randf()),.8)
		b.rig.crackle(b.unit.position,b.core()+Vector3.UP,1.,t,60)
		fx.light(b.core(),force*9.,15.,GREEN)
		if t<10.25:
			b.attacks.swirl(b,b.core(),2.7-1.5*force,b.age*.6,4,.05)
			for i in 3:
				var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
				fx.mote(b.core()+way*4.5,-way*8.,.09,.5,MINT if i else GREEN)
	if once(t,5,10.25):
		fx.blast(b.core(),12.,GREEN,1.6)
		fx.burst(b.core(),15.,GREEN,12,1.1)
		fx.wave(b.core(),53.,MINT,1.25)
		fx.spire(b.core(),3.,40.,GREEN,1.24)
		fx.kick=.3
		b.fury=1.
		fx.shake(1.1)
	if t>=b.RISE:b._enter()

func apex(b)->Vector3:return Vector3.UP*(b.rig.height+84.)
const BALL:=108.
func orb(b,r:float):
	var center:Vector3=b.core()+Vector3.UP*(r+minf(5.,1.+r*.2))
	b.fx.orb("doom_star",center,r,9,GREEN,1.05)
	b.fx.ring(center,r*1.22,Vector3(.18,1.,.1),.12+r*.004,MINT,.8)
	b.fx.ring(center,r*1.3,Vector3(-.3,1.,-.22),.1+r*.003,GREEN,.7)
	b.rig.crackle(center,center,r*1.12,b.age,300)
	b.attacks.swirl(b,center,r*1.16,b.age*.12,5,.12+r*.008)
	b.fx.light(center-Vector3.UP*r,12.,40.,GREEN)
	b.fx.line(b.rig.palm(),center-Vector3.UP*r*.9,.07+r*.004,GREEN,.9)
	b.fx.line(b.rig.other(),center-Vector3.UP*r*.9,.07+r*.004,GREEN,.9)

const ALOFT:=4.2 # he is up, and the film turns to the way out
static func _ease(a:float,z:float,t:float)->float: # starts and ends with no jerk at all
	var u:=clampf((t-a)/(z-a),0.,1.)
	return u*u*u*(u*(u*6.-15.)+10.)

func warning(b):
	var t:float=b.time
	b.unit.position=b.escape_start.lerp(apex(b),_ease(-.25,ALOFT-.3,t))
	b.unit.rotation.y=b.g.pop._yaw(Vector3.RIGHT)
	orb(b,.4*pow(60.,_ease(.2,ALOFT,t)))
	b.fury=1.
	b.fx.shake(.08+.2*_ease(.3,ALOFT,t))
	for i in 2: # what he leaves behind on his way up
		b.fx.mote(b.unit.position+Vector3(b.rng.randf_range(-.6,.6),b.rng.randf_range(0.,1.5),b.rng.randf_range(-.6,.6)),Vector3(b.rng.randf_range(-1.,1.),-6.,b.rng.randf_range(-1.,1.)),.14,.9,GREEN if i else MINT)
	if t>ALOFT-.1: # two posts of light mark the way out
		for z:float in [-14.,14.]:b.fx.line(Vector3(316.,0.,z),Vector3(316.,190.,z),1.6,MINT,.85)
		b.fx.ring(Vector3(330.,b.g.city.deck_y(330.)+2.,0.),20.+4.*sin(t*6.),Vector3.UP,.5,MINT,.9,true)
	if t>=b.WARNING:
		b.scene=""
		b.escape_time=b.ESCAPE
		b.g.magic.cinema=0.
		b.g.city.stage=Vector3.INF
		b.g.camera_cut=true
		b._empower()
		b.g.face(Vector3.RIGHT)
		b.rig.play("nova_hold",.11)

const HIT:=2.75      # the ball meets the ground
const REACH:=546.    # over the last house, short of the second shore
const COOL:=2.58    # measured from ground contact, after demolition
const CLEAR:=5.72
const LOST:=3.78     # let the blast expand before cutting back to her
const REACHED:=4.3   # it is upon her
const THROW:=Vector3(-.54,0.,.84) # over his head and down on this side
## Where the ball is on its way down. It rolls over his head and falls past him, so it never touches him.
func ball(b,t:float)->Vector3:
	var a:=_ease(.35,1.75,t)*1.95
	var over:Vector3=apex(b)+b.CORE+(THROW*sin(a)+Vector3.UP*cos(a))*(BALL+lerpf(5.,16.,sin(minf(a,PI*.5))))
	return over.lerp(Vector3(0.,40.,0.),pow(clampf((t-.95)/(HIT-.95),0.,1.),2.3))

## How white the picture is. Straight after the hit it is all there is to see.
func glare(b)->float:
	if b.scene!="impact":return 0.
	if b.expired and b.time>=LOST:
		return .8*smoothstep(REACHED-.1,REACHED+.03,b.time)*(1.-smoothstep(REACHED+.03,REACHED+.38,b.time))
	return smoothstep(HIT-.05,HIT+.03,b.time)*(1.-smoothstep(HIT+.05,HIT+.4,b.time))*.8

## When she did not get out: how far the wall has come that rolls up behind her.
func _wall(b)->float:
	return maxf(20.,b.g.body.position.length()-lerpf(150.,5.,_ease(LOST,REACHED,b.time)))

## The cloud and its solid core clear in this shot, before control returns.
func smoulder(b,dt:float):
	if bomb<0.:return
	bomb+=dt
	if bomb>=CLEAR or b.scene!="impact":
		bomb=-1.
		return
	var age:=minf(bomb,1.15)+maxf(0.,bomb-1.15)*.1
	var reach:=REACH
	if b.expired and b.scene=="impact" and b.time>=LOST:
		age=1.15
		reach=_wall(b)
	var opacity:=1. if b.expired else 1.-smoothstep(COOL,CLEAR,bomb)
	b.fx.cataclysm("doom cloud",Vector3.ZERO,age,1.,GREEN,opacity,reach,1.,1.,bomb*48.,bomb)

func impact(b,dt:float):
	var t:float=b.time
	var fx=b.fx
	var since:=t-HIT
	if t<HIT:
		var p:=ball(b,t)
		b.unit.position=apex(b)-THROW*46.*_ease(.5,2.3,t)+Vector3.UP*14.*_ease(.5,2.3,t)
		b.unit.rotation.y=b.g.pop._yaw(THROW)
		b.fury=1.
		fx.orb("doom_star",p,BALL,9,GREEN,1.1)
		fx.ring(p,BALL*1.38,Vector3(.35,1.,.1),1.6,GREEN,.8)
		b.attacks.swirl(b,p,BALL*1.16,b.age*.12,5,1.)
		fx.light(p-Vector3.UP*BALL,14.,60.,GREEN)
		fx.shake(.12+.5*_ease(1.,HIT,t))
		if t<1.2: # he lets go of it
			var grip:=1.-smoothstep(.75,1.2,t)
			for hand in [b.rig.palm(),b.rig.other()]:fx.line(hand,hand+(p-hand).normalized()*(hand.distance_to(p)-BALL*.98),.5,GREEN,.9*grip)
	if once(t,0,.72):
		fx.burst(b.core(),46.,GREEN,9,.7)
		fx.shake(.8)
	if once(t,1,HIT):
		bomb=0.
		var shell:MeshInstance3D=b.rig.flash_shell
		shell.material_override.shader=preload("res://doom_crust.gdshader")
		shell.material_override.set_shader_parameter("noise_lut",fx._noise)
		shell.ignore_occlusion_culling=true
		fx.kick=1.
		fx.pulse=1.
		fx.rattle=1.
		b.rig.district.visible=false
	if since>=0. and (b.expired or since<CLEAR):
		# A second, solid front travels underneath the cloud. This is independent of
		# the effect budget and the depth texture used by the outer layer.
		var shell:MeshInstance3D=b.rig.flash_shell
		var radius:=lerpf(80.,528.,1.-pow(1.-minf(1.,since/1.15),2.6))
		shell.position=Vector3.ZERO
		if b.expired and t>=LOST:
			# The close-up must work even if she hasn't moved from the exact center.
			var away:Vector3=(b.g.body.position*Vector3(1.,0.,1.)).normalized()
			if away.is_zero_approx():away=Vector3.RIGHT
			shell.position=b.g.body.position+Vector3.UP-away*60.
			radius=lerpf(49.,64.,_ease(LOST,REACHED+.1,t))
		shell.scale=Vector3(1.,.78,1.)*radius*2.*(1. if b.expired and t>=LOST else lerpf(.6,1.,smoothstep(.25,.75,since)))
		shell.material_override.set_shader_parameter("age",since)
		var gone:=0. if b.expired else smoothstep(COOL,COOL+1.6,since)
		shell.material_override.set_shader_parameter("gone",gone)
		shell.visible=gone<1.
		if since<2.2 and !(b.expired and t>LOST): # a front of light over the bay, and one straight up
			var front:MeshInstance3D=fx._piece("doom front",fx.beams,preload("res://shaders/ember_front.gdshader"),GREEN,1.3*smoothstep(0.,.12,since))
			front.transform=Transform3D(Vector3.RIGHT*2300.,Vector3.BACK*2300.,Vector3.UP,Vector3.UP*4.)
			front.material_override.render_priority=-1
			front.material_override.set_shader_parameter("age",since/2.2)
			front.material_override.set_shader_parameter("thin",1.6)
			if since<.8:fx.beam("doom pillar",Vector3.ZERO,Vector3.UP*1500.,lerpf(75.,4.,smoothstep(0.,.8,since)),GREEN,1.6*(1.-smoothstep(.25,.8,since)))
		fx.shake(lerpf(1.6,.35,smoothstep(.5,4.2,since)))
		fx.kick=maxf(fx.kick,lerpf(.6,.1,smoothstep(.5,4.,since)))
		fx.rattle=maxf(fx.rattle,1.-smoothstep(3.,4.5,since))
		if since>.12 and (!b.expired or t<LOST):
			var shore:MeshInstance3D=b.rig.surf
			shore.visible=true
			shore.material_override.set_shader_parameter("age",since)
			shore.material_override.set_shader_parameter("reach",REACH)
			shore.material_override.set_shader_parameter("quay",b.g.city.HOME.size.x*.5)
		if since<3.2 and !(b.expired and t>LOST):
			var r:=lerpf(110.,450.,1.-pow(1.-minf(1.,since/1.15),2.6))
			for i in 9: # burning wreckage
				var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(.15,1.),b.rng.randf_range(-1.,1.)).normalized()
				fx.mote(way*r*.9,way*b.rng.randf_range(90.,260.),b.rng.randf_range(2.,6.),b.rng.randf_range(1.2,2.8),GREEN if i%3 else MINT,52.)
			if b.rng.randf()<dt*11.:
				var a:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(.1,.8),b.rng.randf_range(-1.,1.)).normalized()
				fx.lightning(a*r*1.06,(a+Vector3(b.rng.randf_range(-.5,.5),b.rng.randf_range(-.1,.4),b.rng.randf_range(-.5,.5))).normalized()*r*1.12,2.4,MINT,.24)
		if shell.is_visible_in_tree() and radius>=500.:
			b.flatten(2.5-since,dt,radius*.94)
		elif b.expired and t>REACHED+.05: # only the cloud is in the picture now
			b.flatten(REACHED+1.2-t,dt)
	if b.expired:
		if t>LOST and t<REACHED: # it reaches her
			var near:Vector3=b.g.body.position+Vector3.UP
			fx.light(near,10.*smoothstep(LOST,REACHED,t),14.,GREEN)
			for i in 5:fx.mote(near+Vector3(b.rng.randf_range(-3.,3.),b.rng.randf_range(-1.5,2.5),b.rng.randf_range(-3.,3.)),(near*Vector3(1.,0.,1.)).normalized()*18.,.12,.4,MINT if i%2 else GREEN)
		if once(t,3,REACHED):
			var center:Vector3=b.g.body.position+Vector3.UP
			fx.flash(center,4.7,MINT,1.)
			fx.light(center,12.,10.,GREEN)
			for i in 90:
				var p:=center+Vector3(b.rng.randf_range(-.34,.34),b.rng.randf_range(-.91,.91),b.rng.randf_range(-.21,.21))
				fx.mote(p,Vector3(b.rng.randf_range(2.,8.),b.rng.randf_range(-2.,3.),b.rng.randf_range(-2.,2.)),.09,.75,MINT if i%3 else RED)
			b.g.hero.visible=false
			b.g.magic.awake=0.
			b.g.magic.doom_awake=false
		if t>=REACHED+1.3:
			b.rig.flash_shell.visible=false
			b.aftermath()
		return
	if t>=b.IMPACT-2.4:
		b.unit.visible=true
		var dest:Vector3=b.g.body.position+((-b.g.body.position*Vector3(1.,0.,1.)).normalized()*24.+Vector3.UP*6.)
		b.unit.position=dest-(b.g.body.position*Vector3(1.,0.,1.)).normalized()*160.*(1.-smoothstep(b.IMPACT-2.4,b.IMPACT-.4,t))
		b.face(b.g.body.position)
		b.unit.rotation.y=b.facing
	if t>=b.IMPACT:b.aftermath()

func end(b,dt:float):
	var t:float=b.time
	var fx=b.fx
	var at:Vector3=b.core()
	var head:Vector3=b.rig.face()
	var her:Vector3=b.g.body.position+Vector3.UP*1.2
	if once(t,0,.04):
		b.fx.wave(at,5.,GREEN,.44)
	if t<1.3: # she gathers it between her hands
		var palms:Vector3=(b.g.hero.hand(true)+b.g.hero.hand(false))*.5
		fx.orb("wanda magic",palms,.08+.2*smoothstep(0.,1.2,t),7,RED,1.1)
		fx.light(palms,6.*smoothstep(0.,1.2,t),9.,RED)
		for i in 2:
			var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
			fx.mote(palms+way*1.8,-way*5.,.05,.35,RED)
	if t<6.5:
		b.unit.position.y+=dt*.14*sin(t*2.5)
		b.g.body.position.y+=dt*.1*sin(t*1.3)
		b.g.hero.global_position=b.g.body.position
		b.g.face((b.core()-b.g.body.position-Vector3.UP).normalized())
		b.g.hero.sight=-b.front
	if t<6.5:
		# the beam pours into him until its tail leaves her hands, and what it carried closes around him
		var u:=smoothstep(1.32,3.1,t)
		var near:=smoothstep(2.7,4.1,t)       # beam to magic all round him
		var burn:=smoothstep(3.6,5.7,t)
		var last:=smoothstep(5.5,6.25,t)
		var palms:Vector3=(b.g.hero.hand(true)+b.g.hero.hand(false))*.5
		var back_:Vector3=(palms-b.rig.chest()).normalized()
		var hit:Vector3=b.rig.chest()+back_*.27 # on his breastplate, not in it
		if t>1.28 and t<3.6:
			var tail:Vector3=palms.lerp(hit,smoothstep(3.1,3.6,t))
			fx.beam("wanda beam",tail,hit,.13+.07*u,RED,1.1-.4*smoothstep(3.3,3.6,t),1.)
			fx.strike("on his chest",hit,back_,.13+.07*u,RED,1.25*smoothstep(1.28,1.36,t)*(1.-smoothstep(3.3,3.65,t)))
			fx.shake(.16)
			if b.rng.randf()<dt*11.:b.rig.jolt(-back_,.35)
			fx.orb("wanda magic",palms,.26*(1.-smoothstep(3.05,3.4,t))+.02,7,RED,1.1*(1.-smoothstep(3.1,3.5,t)))
		if near>0.:
			fx.orb("wanda strike",hit.lerp(at,near),lerpf(.14+.09*u,1.75-.55*last,near),8 if near>.45 else 7,RED,1.-.55*sin(PI*clampf(near/.9,0.,1.))+.5*last)
		fx.light(at,2.+3.*u+5.*burn+12.*last,15.,RED)
		b.rig.heat(.05*u+.24*burn+.62*last*last)
		if near>0.:
			var r:=lerpf(2.7,1.45,burn)-.35*last
			b.attacks.swirl(b,at,r,t*(.5+.5*burn),4,.05+.04*burn,RED,.95*near)
			for i in 2:fx.ring(at,r*(1.12+.12*i),Vector3(sin(t*2.6+i*2.),.8,cos(t*2.6+i*2.)),.03,LIGHT if i else RED,.8*near)
			for i in 3: # drawn in at first, driven out at the last
				var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
				fx.mote(at+way*lerpf(4.4,.5,last),way*lerpf(-6.5,9.,last),.05+.04*burn,.55,RED if i else LIGHT)
			if b.rng.randf()<dt*(5.+16.*burn):
				var way:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
				fx.lightning(at,at+way*r,.03+.03*last,RED,.16)
			fx.kick=maxf(fx.kick,.03*burn+.1*last)
		if t>2.45:
			var side:Vector3=b.right*sin(t*8.)
			if b.rng.randf()<dt*(10.+14.*burn):
				fx.puff(head+side*.17,Vector3.UP*1.46+side*.52,.24,.87,Color(.89,.86,.82),.5)
				fx.mote(head+side*.14,side*1.7+Vector3.UP*2.7,.064,.48,LIGHT,3.)
	if once(t,5,6.28):
		burst=true
		blast=at
		b.fx.blast(at,26.,RED,2.3)
		b.fx.wave(at,55.,RED,1.18)
		b.fx.wave(at,34.,LIGHT,.73)
		b.fx.burst(at,32.,RED,14,1.56)
		b.fx.spire(at,8.,42.,RED,1.32)
		b.fx.kick=.45
		b.fx.shake(1.3)
		b.unit.visible=false
		for i in 90:
			var v:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
			b.fx.mote(at,v*b.rng.randf_range(14.,47.),.24,1.7,RED,7.)
		for i in 16:
			var v:=Vector3(b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.),b.rng.randf_range(-1.,1.)).normalized()
			b.fx.lightning(at,at+v*b.rng.randf_range(11.,24.),.21,RED,.46)
	if burst and t<7.7:
		var u:=smoothstep(6.28,7.7,t)
		b.fx.light(blast,14.*(1.-u),46.,RED)
		b.fx.orb("doom_nova",blast,1.+15.*pow(u,.6),7,RED,1.2*(1.-u))
		b.fx.ring(blast,5.+36.*u,b.front,.2,RED,1.-u)
		b.fx.ring(blast,5.+31.*u,Vector3.UP,.2,LIGHT,1.-u)
	if t>7.9: # embers drift down around her
		for i in 2:b.fx.mote(her+Vector3(b.rng.randf_range(-5.,5.),b.rng.randf_range(1.,4.),b.rng.randf_range(-5.,5.)),Vector3(.4,-1.1,.2),b.rng.randf_range(.03,.07),1.6,RED if i else LIGHT)
	if t>=b.END:
		b.hide()
		b.g.wanted.clear()
		b.g.life=100.
		b.g.safe=2.
		b.g.camera_cut=true

## Every shot answers one question: who is acting, on what, and what came of it.
func film(b,cam:Camera3D):
	var t:=_clock(b)
	var x:Vector3=b.right
	var f:Vector3=b.front
	var up:=Vector3.UP
	var mid:Vector3=b.core()
	var head:Vector3=b.rig.face()
	var her:Vector3=b.g.body.position
	var tall:float=b.rig.height
	var eye:Vector3
	var look:Vector3
	var angle:=46.
	var cut:=0
	var walls:=true
	match b.scene:
		"arrive":
			if t<2.9: # over the police line, at the portal
				look=b.base+up*1.9
				eye=b.base+f*lerpf(17.6,16.,smoothstep(0.,2.9,t))+x*2.1+up*2.7
				angle=42.
			elif t<4.9: # face to face with him
				cut=1
				look=head-up*.12
				eye=head+f*lerpf(3.9,3.1,smoothstep(2.9,4.9,t))+x*.75-up*.75
				angle=44.
			elif t<6.62: # over his shoulder, at the police
				cut=2
				look=b.base+f*13.+up*1.
				eye=mid-f*3.1-x*1.75+up*1.
				angle=56.
			elif t<8.9: # behind him, as it comes out of the ground
				cut=3
				var u:=smoothstep(6.9,8.9,t)
				look=Vector3(0.,lerpf(1.,15.,u*u),0.)
				# Start low enough to see both palms above the cinematic matte.
				eye=mid+f*lerpf(10.,12.,u)+x*lerpf(1.55,2.6,u)+up*lerpf(5.1,4.6,u)
				angle=lerpf(56.,70.,u)
				walls=false
			elif b.time>=10.6 and t<=10.6: # it digs in and opens, from the street to the crown
				cut=10
				var u:=clampf((b.time-10.6)/OPENING,0.,1.)
				look=Vector3(0.,lerpf(6.,tall*.36,_ease(.2,1.,u)),0.)
				eye=Vector3(4.5,2.6,49.).lerp(Vector3(1.5,9.,122.),_ease(.05,.95,u))
				angle=lerpf(60.,74.,_ease(.2,1.,u))
				walls=false
			elif t<10.6: # the whole of it, over the city
				cut=4
				look=up*tall*.5
				eye=f*(tall*1.1+50.)+x*tall*.38+up*(tall*.62+6.*(t-8.9))
				angle=58.
				walls=false
			elif t<12.5: # she comes flying in
				cut=5
				look=her+up*1.1
				eye=Vector3(0.,13.4,56.8)-x*1.9
				angle=46.
			elif t<14.1: # it is torn out of her
				cut=6
				look=her+up*1.15-f*1.1
				eye=her+f*2.4+x*3.4+up*1.
				angle=50.
			elif t<15.9: # from her, into the pylon
				cut=7
				look=Vector3(0.,19.,20.)
				eye=her+f*4.6+x*2.9+up*1.7
				angle=64.
				walls=false
			elif t<17.3: # powerless on the street
				cut=8
				look=her+up*lerpf(1.,.4,smoothstep(16.3,16.8,t))
				eye=her-f*3.4+x*2.6+up*1.3
				angle=48.
			else: # what she has to destroy
				cut=9
				look=mid+up*(2.+3.*(t-17.3))
				eye=mid+f*11.-up*5.+x*3.
				angle=64.
				walls=false
		"rise":
			if t<1.15:
				look=mid+up*.3
				eye=her+f*2.4+x*1.5+up*1.9
				angle=48.
			elif t<3.7:
				cut=1
				var u:=smoothstep(.4,3.6,t)
				look=up*tall*lerpf(.5,.12,u)
				eye=f*(tall*.95+40.)+x*tall*.35+up*tall*lerpf(.62,.44,u)
				angle=62.
				walls=false
			elif t<5.4:
				cut=2
				look=her-f*9.-up*4.
				eye=her+f*5.2-x*4.6+up*2.6
				angle=58.
			elif t<8.2:
				cut=3
				var turn:=lerpf(.5,2.3,smoothstep(5.4,8.2,t))
				var back:=lerpf(2.7,2.2,smoothstep(5.4,6.6,t))+3.6*smoothstep(6.66,7.2,t)
				look=her+up*(1.25+.9*smoothstep(6.66,7.2,t))
				eye=her+up*(1.-1.1*smoothstep(6.66,7.4,t))+(x*sin(turn)-f*cos(turn))*back
				angle=lerpf(42.,56.,smoothstep(6.66,7.1,t))
			elif t<10.7:
				cut=4
				look=mid+up*.35
				eye=mid+f*(4.1+5.5*smoothstep(10.2,10.55,t))+x*1.3-up*.8
				angle=46.
			else: # face to face
				cut=5
				look=(mid+her+up)*.5
				eye=look+x*(14.-1.2*(t-10.7))+up*.8
				angle=54.
		"warning":
			walls=false
			if t<ALOFT: # one move: up with him, and out until the whole city lies under it
				var u:=_ease(.15,ALOFT+.35,t)
				var out:=7.5*pow(84.,u)
				var turn:=lerpf(-.25,.62,u)
				var rise_:=lerpf(-.3,.16,u)
				look=mid.lerp(up*tall*.8,u*u*u)+up*lerpf(.5,0.,u)
				eye=look+(Vector3(cos(turn),0.,sin(turn))*cos(rise_)+up*sin(rise_))*out
				angle=54.
			else:
				cut=2
				look=Vector3(470.,30.,0.)
				eye=her+Vector3(-9.-(t-ALOFT)*1.5,5.5,-5.)
				angle=52.
		"impact":
			walls=false
			var lost:bool=b.expired and t>=LOST
			if !lost: # one unbroken move from his throw to the ruined waterfront
				var u:=_ease(.1,2.45,t)
				var reveal:=_ease(HIT+2.2,b.IMPACT+.25,t)
				var goal:=Vector3(8.,108.,0.).lerp(Vector3.ZERO,reveal)
				look=(mid+up*lerpf(3.,0.,u)).lerp(goal,_ease(.7,2.6,t))
				var to:=Vector3(1035.,598.,659.).lerp(Vector3(563.,502.,352.),reveal)-goal
				var dir:=(Vector3(.8,-.16,.58).normalized()).slerp(to.normalized(),u)
				eye=look+dir*10.*pow(to.length()/10.,u)
				angle=lerpf(66.,61.,u)-8.*reveal
			else:
				cut=2
				look=her+up*1.05
				var away:=(her*Vector3(1.,0.,1.)).normalized() if (her*Vector3(1.,0.,1.)).length()>1. else Vector3.RIGHT
				eye=look+away*3.2+away.cross(up)*1.7+up*.3
				angle=47.
				walls=true
		"end":
			if t<1.42: # over her shoulder
				look=mid+up*.1
				eye=her+f*2.2+x*1.25+up*1.75
				angle=42.
			elif t<6.27: # both of them and the beam between, then in to him without a cut as it takes hold
				cut=1
				var u:=smoothstep(2.6,4.5,t)
				var wide:Vector3=(mid+her+up*1.2)*.5
				look=wide.lerp(mid+up*.12,smoothstep(2.5,4.1,t))
				eye=(wide+x*lerpf(8.2,7.4,smoothstep(1.4,3.1,t))+up*.5).lerp(mid+f*(3.9-.5*smoothstep(4.5,6.,t))+x*2.2+up*.2,u)
				angle=lerpf(52.,46.,u)
			elif t<7.95:
				cut=3
				look=blast
				eye=look+x*14.+f*(19.+8.*smoothstep(6.27,7.52,t))+up*5.
				angle=66.
			else: # she is still here
				cut=4
				look=her+up*1.2
				eye=look-f*(2.7+.9*smoothstep(7.95,b.END,t))+x*1.1-up*.35
				angle=44.
	if cut!=last_cut:
		last_cut=cut
		b.g.glide.cut=true
		b.g.Upscaling.cut()
	if walls:
		var wall:Dictionary=b.g.trace(look,eye)
		if wall:eye=wall.position+(look-wall.position).normalized()*.34
	cam.global_position=eye
	cam.look_at(look,up)
	cam.fov=angle
	b.fx.sway(cam,b.g.shake)
	b.g.city.kit.frame_subject(head,look)
	b.g.fx.frame_subject(head,look)
