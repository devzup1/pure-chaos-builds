extends RefCounted
## Wanda's Awakening on film. The world slows, she draws every spark of it in, there is a held breath, and
## then it breaks out of her. The spell itself takes hold at the burst.
const LENGTH:=4.6
const BREAK:=2.
const RED:=Color("ff1a42")
const ROSE:=Color("ff8f9d")
const GOLD:=Color("ffb35c")
var g
var on:=false
var broke:=false
var shot:=-1
var next_bolt:=0.

func start(game):
	g=game
	on=true
	broke=false
	shot=-1
	next_bolt=.5
	g.magic.cinema_length=LENGTH
	g.magic.cinema=LENGTH
	g.sound.foe("siphon",g.magic.mana(),1.,.8)
	g.sound.cue("pulse",g.magic.mana(),.9,.6)

func time()->float:return g.magic.cinema_length-g.magic.cinema
## Slow, slower, and loose again.
func pace()->float:
	var t:=time()
	return .25 if t<BREAK else .1 if t<BREAK+.16 else .44

func tick():
	if !on:return
	var m=g.magic
	if m.cinema<=0. or g.life<=0.:
		if m.cinema<=0. and !broke and g.life>0.:burst(m.mana())
		on=false
		g.camera_cut=true
		return
	var t:=time()
	var fx=g.fx
	var heart:Vector3=m.mana()
	var foot:Vector3=g.body.position+Vector3.UP*.1
	g.safe=maxf(g.safe,.3)
	if t<BREAK:
		var u:=t/BREAK
		fx.light(heart,2.+9.*u*u,6.+9.*u,RED)
		fx.orb("awakening",heart,.25+.55*u,8,RED,.35+.8*u)
		for i in 5: # everything loose is drawn to her
			var way:=Vector3(randfn(0.,1.),randfn(.1,.6),randfn(0.,1.)).normalized()
			var far:=randf_range(3.,9.)
			fx.mote(heart+way*far,-way*far*2.6,randf_range(.05,.13),.36,RED if i%3 else GOLD)
		for k in 3:
			var points:=PackedVector3Array()
			for j in 26:
				var v:=j/25.
				var a:=v*5.2+k*TAU/3.+t*2.4
				points.append(foot+Vector3(cos(a),0.,sin(a))*lerpf(6.5-3.*u,.35,v)+Vector3.UP*(1.25*v*v+.05))
			fx.ribbon(points,.09,RED if k else ROSE,.35+.6*u)
		fx.ring(foot,lerpf(8.,1.6,smoothstep(0.,1.,u)),Vector3.UP,.05,RED,.9,true)
		if t>next_bolt:
			next_bolt=t+lerpf(.5,.13,u)
			var a:=randf()*TAU
			var at:=foot+Vector3(cos(a),0.,sin(a))*randf_range(9.,24.)
			fx.lightning(at+Vector3.UP*46.,at,.2,RED,.13)
			fx.wave(at,4.,ROSE,.2)
			g.sound.cue("strike",at,.6,1.2-.4*u)
		fx.kick=maxf(fx.kick,.02+.05*u*u)
	elif !broke:burst(heart)
	else:
		var u:=clampf((t-BREAK)/(LENGTH-BREAK),0.,1.)
		fx.light(heart,10.*(1.-u)+3.,18.,RED)
		fx.orb("awakening",heart,1.2+.35*u,8,RED,1.1*(1.-smoothstep(.5,1.,u)))
		for i in 4:
			var way:=Vector3(randfn(0.,1.),randf_range(.1,1.4),randfn(0.,1.)).normalized()
			fx.mote(heart+way*.7,way*randf_range(4.,13.),randf_range(.06,.15),.8,RED if i%3 else GOLD)
		if t>next_bolt:
			next_bolt=t+.2
			var way:=Vector3(randfn(0.,1.),randf_range(-.1,.9),randfn(0.,1.)).normalized()
			fx.lightning(heart,heart+way*randf_range(5.,11.),.05,RED,.12)

## The moment it breaks loose.
func burst(at:Vector3,strike:=true):
	broke=true
	var fx=g.fx if g else null
	if !fx:return
	next_bolt=BREAK+.25
	g.sound.cue("awaken",at,1.,.88)
	g.sound.foe("thunderclap",at,.9,.9)
	g.sound.foe("release",at,1.,.7)
	fx.wave(at,70.,RED,1.3)
	fx.wave(at,38.,GOLD,1.05)
	fx.wave(at,16.,ROSE,.6)
	fx.burst(at,26.,RED,16,1.25)
	fx.lightning(at,at+Vector3.UP*98.,.6,RED,1.1)
	for i in 7:
		var a:=TAU*i/7.
		var foot:=at+Vector3(cos(a),0.,sin(a))*22.-Vector3.UP
		fx.lightning(foot+Vector3.UP*70.,foot,.3,RED if i%2 else ROSE,.45)
	fx.spire(at-Vector3.UP,6.5,58.,GOLD,1.9)
	fx.surge(at,17.)
	fx.kick=.5
	fx.fervor=1.
	fx.shake(.9)
	fx.pulse=1.
	g.punch=7.
	if strike:
		g.magic.awake=22.
		g.magic.impact(at,18.,34.,1.35)

func film(cam:Camera3D):
	var t:=time()
	var hero=g.hero
	var kit=hero.outfit
	var ahead:Vector3=-hero.global_basis.z.normalized()
	var side:Vector3=hero.global_basis.x.normalized()
	var up:=Vector3.UP
	var face:Vector3=hero.to_global(kit.point(kit.bones.head))+up*.08
	var body:Vector3=g.body.position+up*1.05
	var eye:Vector3
	var look:Vector3
	var angle:=40.
	var cut:=0
	if t<1.: # her eyes
		look=face
		eye=face+ahead*lerpf(1.15,.8,smoothstep(0.,1.,t))+side*.28-up*.06
		angle=38.
	elif t<BREAK: # the whole of her, small under it all
		cut=1
		var u:=smoothstep(1.,BREAK,t)
		look=body+up*.25
		eye=body+ahead*lerpf(6.6,4.2,u)-side*1.6-up*.7
		angle=50.
	elif t<3.25:
		cut=2
		var u:=1.-pow(1.-clampf((t-BREAK)/1.25,0.,1.),3.)
		look=body+up*lerpf(.3,1.9,u)
		eye=body+ahead*lerpf(2.9,6.2,u)+side*lerpf(1.,2.6,u)-up*.8
		angle=lerpf(48.,66.,u)
	else: # round to her back, ready to fly
		cut=3
		var u:=smoothstep(3.25,LENGTH,t)
		var turn:=lerpf(2.35,0.,u)
		var back:Vector3=(-ahead).rotated(up,turn)
		look=body+up*.35
		eye=body+back*lerpf(3.4,3.1,u)+up*lerpf(-.75,.7,u)
		angle=lerpf(46.,60.,u)
	if cut!=shot:
		shot=cut
		g.glide.cut=true
		g.Upscaling.cut()
	var wall:Dictionary=g.trace(body,eye)
	if wall:eye=wall.position+(body-wall.position).normalized()*.25
	eye+=Vector3(randfn(0.,1.),randfn(0.,1.),0.)*g.fx.kick*g.shake*.12
	cam.global_position=eye
	if eye.distance_squared_to(look)>.0001:cam.look_at(look,up)
	cam.fov=angle
	g.fx.sway(cam,g.shake)
