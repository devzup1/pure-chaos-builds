extends "res://doom_attacks.gd"
## The building the Invisible Woman throws. She shuts it in a bubble, works it loose, carries it on her hands and hurls it;
## where it lands the bubble bursts. Only the bookkeeping is shared with Doom's.
const WIND:=.26 # it is drawn back before it goes
var drift:=0.

## How far it is up, 0 to about 1: it sticks, gives, sags into her hands and is heaved.
static func rise(t:float)->float:
	return .04*smoothstep(.38,1.,t)+.2*smoothstep(1.02,1.3,t)-.07*smoothstep(1.3,1.62,t)+.83*smoothstep(1.6,2.16,t)

func flight(from:Vector3)->float:return clampf(from.distance_to(target)/80.,.7,1.7)
func bow(from:Vector3)->float:return 30.+from.distance_to(target)*.16

func throw_building(b,t:float,_player_cast:=true):
	var look=b.look
	var size:Vector3=building.bounds.size
	var half:=size*.5
	var free:=smoothstep(1.02,1.4,t)
	var at:=origin.lerp(launch,smoothstep(1.84,2.34,t))
	at.y=lerpf(origin.y,launch.y,rise(t))
	var tilt:=Basis(Vector3.FORWARD,.035*free*sin(t*3.1))*Basis(Vector3.RIGHT,.05*free*sin(t*2.3+1.))
	var closing:=smoothstep(.06,.72,t)
	var squeeze:=1.
	if t<RELEASE_AT:
		target.y=maxf(target.y,half.y*.56)
		if t<1.1: # it shakes as it works loose
			var hard:=smoothstep(.36,1.,t)*.22
			at+=Vector3(sin(t*71.),0.,cos(t*63.))*hard
		drift=0.
	else:
		var s:=t-RELEASE_AT
		var way:=((target-launch)*Vector3(1.,.3,1.)).normalized()
		var back:=launch-way*5.*sin(minf(1.,s/WIND)*PI*.5)
		squeeze=1.-.1*sin(minf(1.,s/WIND)*PI*.5)*(1.-smoothstep(WIND,WIND+.3,s))
		at=back
		if s>WIND:
			if fired==0:
				fired=1
				b.sound.cue("sue_hurl",b.core(),.93)
				look.ring(at,way,half.length()*1.25,.5,1.)
				look.chip(at,46,46.,.5,.9,way)
				b.fx.shake(.35)
			var run:=s-WIND
			var u:=(run-.1*(1.-exp(-run/.1)))/flight(launch)
			at=back.lerp(target,u)+Vector3.UP*bow(launch)*u*(1.-u)
			tilt=Basis(way.cross(Vector3.UP).normalized(),-.95*smoothstep(0.,1.1,u))*tilt
			squeeze+=.05*sin(run*17.)*exp(-run*3.)
			drift+=at.distance_to(previous)
			if drift>26.: # the air it leaves behind closes again in rings
				drift=0.
				look.ring(previous,at-previous,half.length()*.95,.55,.75)
				look.chip(previous,12,9.,.35,1.1)
				look.linger(previous,10,half.length()*.6,3.2,.24)
	b.g.city.carry_structure(building,Transform3D(tilt,at-tilt*origin))
	look.shell("house",at,half*1.66*squeeze,.95,1.1,tilt,Vector3.DOWN if t<RELEASE_AT else Vector3.BACK,closing)
	if t<RELEASE_AT:_strain(b,t,at,half)
	if t>=2.05 and !fired:_mark(b,at,size,smoothstep(2.05,2.34,t) if t<RELEASE_AT else 1.-(t-RELEASE_AT)/WIND)
	var ground:=at.y<=(absf(tilt.x.y)*size.x+absf(tilt.y.y)*size.y)*.5
	if fired:_smash(b,at,tilt,size)
	previous=at
	if fired and (ground or t>=RELEASE_AT+AIR_LIMIT):
		b.g.city.level_structure(building)
		if ground:at.y=1.
		_landing(b,at,size)
		b.g.city.damage(at,25.,46.)
		b.g.magic.impact(at,34.,70.,2.4)
		building=null

## Dust and chips from under it while it comes loose, and pulses from her hands.
func _strain(b,t:float,at:Vector3,half:Vector3):
	if b.fx.blind:return
	var foot:=origin-Vector3.UP*half.y
	if t<1.7 and b.rng.randf()<b.fx.pace*34.*smoothstep(.2,.9,t):
		var a:float=b.rng.randf()*TAU
		var edge:=Vector3(cos(a)*half.x,0.,sin(a)*half.z)*1.15
		b.fx.puff(foot+edge+Vector3.UP,edge.normalized()*6.+Vector3.UP*b.rng.randf_range(1.,5.),4.5,2.2,Color(.6,.57,.52),.5)
		b.look.chip(foot+edge,3,7.,.24,1.1,Vector3.UP,-1.)
	if t>1. and t-b.fx.pace<=1.: # it gives
		b.look.ring(foot+Vector3.UP,Vector3.UP,half.length()*1.5,.6,1.1)
		b.look.chip(foot,40,24.,.4,1.5,Vector3.UP)
		b.look.linger(foot+Vector3.UP*2.,40,half.length(),3.6,.22,Vector3.UP*2.)
		b.fx.shake(.5)
		b.sound.cue("sue_break",b.core(),.88)
	for i in 2:
		var p:Vector3=b.g.hero.hand(i==0)
		b.look.shell("lift%d"%i,p,Vector3.ONE*(.11+.03*sin(t*9.+i)),smoothstep(0.,.3,t))

## Where it will come down: the path it takes and the ground it will cover.
func _mark(b,from:Vector3,size:Vector3,alpha:float):
	var last:=from
	for i in range(1,15):
		var u:=i/14.
		var p:=from.lerp(target,u)+Vector3.UP*bow(from)*u*(1.-u)
		if i%2:b.fx.line(last.lerp(p,.2),last.lerp(p,.8),.13,b.look.ICE,alpha*.5*(.35+u*.65))
		last=p
	var spot:=Vector3(target.x,b.g.city.roof_at(target)+.25,target.z)
	var r:=maxf(size.x,size.z)*.62
	b.fx.ring(spot,r,Vector3.UP,.16,b.look.BLUE,alpha*.9)
	b.fx.ring(spot,r*(1.-fposmod(b.age*.8,1.)*.5),Vector3.UP,.06,b.look.ICE,alpha*.45)

func _smash(b,at:Vector3,tilt:Basis,size:Vector3):
	var box:=(Transform3D(tilt,at)*AABB(-size*.5,size)).grow(-2.5)
	for house in b.g.city.buildings:
		if house==building or house.lost or house.shells.is_empty() or !house.bounds.intersects(box):continue
		var both:AABB=house.bounds.intersection(box)
		var p:=both.get_center()
		var c:Vector2=house.rect.get_center()
		var way:=((at-previous)*Vector3(1.,0.,1.)).normalized()
		b.g.city.damage(p,clampf(both.size.length()*.4,6.,15.),40.)
		if !house.lost:b.g.city._collapse(house,Vector3(c.x,p.y,c.y)+way*30.,34.)
		b.look.hit(p,22.,way,1.8)
		b.sound.foe("sue_crash",p,.57,1.12)

func _landing(b,at:Vector3,size:Vector3):
	var fx=b.fx
	var look=b.look
	var r:=maxf(size.x,size.z)
	look.star(at+Vector3.UP*5.,r*1.5,.42,1.3)
	look.dome(at,r*2.1,1.15,1.4)
	look.dome(at,r*1.25,.7,1.2)
	look.ring(at+Vector3.UP*1.2,Vector3.UP,r*3.7,1.15,1.4)
	look.ring(at+Vector3.UP*4.,Vector3.UP,r*2.2,.75,1.1)
	look.ring(at+Vector3.UP*r*.5,Vector3.UP,r*1.4,.9,.8)
	look.chip(at+Vector3.UP*3.,220,78.,.75,2.3,Vector3.UP*.8,24.)
	look.linger(at+Vector3.UP*r*.35,90,r*.9,5.,.34,Vector3.UP*2.)
	fx.dust(at,r*1.2,54)
	for i in 44: # one rolling skirt of dust along the ground
		var a:float=i*TAU/44.+b.rng.randf()*.1
		var out:=Vector3(cos(a),b.rng.randf_range(.04,.2),sin(a))
		fx.puff(at+out*r*.4+Vector3.UP,out*b.rng.randf_range(30.,52.),11.,b.rng.randf_range(2.6,4.4),Color(.6,.58,.54),.6)
	for i in 12: # and a column over the place
		fx.puff(at+Vector3(b.rng.randf_range(-.4,.4)*r,2.,b.rng.randf_range(-.4,.4)*r),Vector3.UP*b.rng.randf_range(14.,34.),10.,b.rng.randf_range(2.6,4.2),Color(.52,.5,.48),.55)
	fx.light(at+Vector3.UP*6.,7.,44.,look.ICE)
	b.g.shock.boom(at+Vector3.UP*4.,1.35,1.)
	fx.kick=maxf(fx.kick,.65)
	fx.shake(clampf(1.7-at.distance_to(b.g.body.position)/160.,.45,1.3))
	b.sound.foe("sue_ruin",at,.72)

func _smoke(_b,_dt:float):pass
