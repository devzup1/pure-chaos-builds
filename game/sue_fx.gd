extends RefCounted
## The Invisible Woman's effects. Everything is one substance: clear air under pressure. It shows by what it bends, by a
## film of colour along its edges and by the chips that come off it. No lightning, no smoke, no fire: those are Wanda's and his.
const BLUE:=Color(.1,.66,1.18)
const ICE:=Color(.5,1.,1.4)
const VIOLET:=Color(.56,.5,1.3)
const RINGS:=[7,10,14,18]
var g
var fx
var live:=[]      # [kind, place, facing, size, age, life, seed, power, tint]
var chips:={}
var trails:={}    # what a hand leaves behind it: [points, strength]
var _cap:ArrayMesh
var _splinter:ArrayMesh
var _slot:={}

func setup(game):
	g=game
	fx=g.fx
	var look:=ShaderMaterial.new()
	look.shader=preload("res://shaders/force_mote.gdshader")
	chips=fx._pool(look,[320,620,1100,1700])
	fx.extra.append(chips)
	_cap=_bowl()
	_splinter=_crystal()

func clear():
	live.clear()
	trails.clear()

## A bowl facing -z, one metre across its lip's radius. UV.x: from its middle to the lip.
func _bowl()->ArrayMesh:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	const R:=12
	const N:=40
	for i in R:
		for j in N:
			for c in [[0,0],[1,0],[1,1],[0,0],[1,1],[0,1]]:
				var u:float=float(i+c[0])/R
				var a:float=(j+c[1])*TAU/N
				var t:=u*1.15
				var n:=Vector3(cos(a)*sin(t),sin(a)*sin(t),-cos(t))
				s.set_normal(n)
				s.set_uv(Vector2(u,a/TAU))
				s.add_vertex((n+Vector3(0.,0.,cos(1.15)))/sin(1.15))
	return s.commit()

## A long four-sided crystal from z .5 to its point at z -.5.
func _crystal()->ArrayMesh:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tail:=Vector3(0.,0.,.5)
	var tip:=Vector3(0.,0.,-.5)
	for k in 4:
		var a:=Vector3(cos(k*PI*.5),sin(k*PI*.5),0.)*.058+Vector3(0.,0.,.2)
		var b:=Vector3(cos((k+1)*PI*.5),sin((k+1)*PI*.5),0.)*.058+Vector3(0.,0.,.2)
		for tri in [[tail,a,b],[tip,b,a]]:
			var n:Vector3=(tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
			if n.dot((tri[0]+tri[1]+tri[2])/3.-Vector3(0.,0.,.2))<0.:
				n=-n
				tri=[tri[0],tri[2],tri[1]]
			for i in 3:
				s.set_normal(n)
				s.set_color(Color(1. if i==0 else 0.,1. if i==1 else 0.,1. if i==2 else 0.))
				s.add_vertex(tri[i])
	return s.commit()

func _put(o:MeshInstance3D,what:StringName,v):o.material_override.set_shader_parameter(what,v)

static func facing(way:Vector3)->Basis:
	return Basis.looking_at(way,Vector3.UP if absf(way.normalized().y)<.95 else Vector3.RIGHT)

## A standing field, shown for this update. size: its three radii.
func shell(key:String,at:Vector3,size:Vector3,power:=1.,bend:=1.,turn:=Basis.IDENTITY,flow:=Vector3.DOWN,built:=1.,tint:=BLUE)->MeshInstance3D:
	if power<.01 or fx.blind:return null # nobody will see this update
	var o:MeshInstance3D=fx._piece("f_"+key,fx.fine if maxf(size.x,size.y)>1. else fx.ball,preload("res://shaders/force_shell.gdshader"),tint,power)
	o.global_transform=Transform3D(turn.scaled_local(size*2.),at)
	_put(o,"bend",bend)
	_put(o,"flow",flow)
	_put(o,"built",built)
	return o

func splinter(key:String,at:Vector3,way:Vector3,length:float,grown:=1.,heat:=0.,power:=1.):
	if grown<.02 or power<.01 or fx.blind:return
	var o:MeshInstance3D=fx._piece("f_"+key,_splinter,preload("res://shaders/force_spike.gdshader"),BLUE,power)
	o.global_transform=Transform3D(facing(way).scaled_local(Vector3(.72+.28*grown,.72+.28*grown,1.)*length),at)
	_put(o,"grown",grown)
	_put(o,"heat",heat)

## A streak that ends at a point, turned to the lens.
func bolt(key:String,tip:Vector3,way:Vector3,length:float,width:float,power:=1.,head:=1.):
	if length<.05 or power<.01 or fx.blind:return
	var mid:=tip-way*length*.5
	var side:Vector3=way.cross(fx._eye_at-mid).normalized()
	if side.is_zero_approx():return
	var o:MeshInstance3D=fx._piece("f_"+key,fx.beams,preload("res://shaders/force_bolt.gdshader"),BLUE,power)
	o.global_transform=Transform3D(way*length,side*width,way.cross(side),mid)
	_put(o,"head",head)

func wall(key:String,at:Vector3,way:Vector3,r:float,age:float,power:float):
	if power<.01 or fx.blind:return
	var o:MeshInstance3D=fx._piece("f_"+key,_cap,preload("res://shaders/force_wall.gdshader"),BLUE,power)
	o.global_transform=Transform3D(facing(way).scaled_local(Vector3.ONE*r),at)
	_put(o,"age",age)

func _add(kind:String,at:Vector3,n:Vector3,size:float,life:float,power:float,tint:=BLUE):
	if live.size()>=RINGS[fx.quality]:live.pop_front()
	live.append([kind,at,n,size,0.,life,randf()*10.,power,tint])

## A ring of bent air that opens around a line.
func ring(at:Vector3,n:Vector3,size:float,life:=.4,power:=1.,tint:=BLUE):_add("ring",at,n.normalized(),size,life,power,tint)
func star(at:Vector3,size:float,life:=.26,power:=1.,tint:=BLUE):_add("star",at,Vector3.UP,size,life,power,tint)
func dome(at:Vector3,size:float,life:=.6,power:=1.):_add("dome",at,Vector3.UP,size,life,power)

## A splinter that has struck: it stands a moment and is gone.
func add_lance(at:Vector3,way:Vector3,size:float):_add("lance",at,way,size,.34,1.)

## Chips thrown out, mostly along a line if there is one.
func chip(at:Vector3,n:int,speed:float,size:float,life:float,way:=Vector3.ZERO,fall:=3.,swirl:=.1):
	if fx.blind and n<4:return
	n=maxi(1,int(n*[.35,.6,1.,1.35][fx.quality]))
	for i in n:
		var out:=Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.)).normalized()
		out=(out*.75+way*randf_range(.3,1.5)).limit_length(1.5)
		var tint:=BLUE.lerp(ICE,randf()) if randf()>.16 else VIOLET
		fx._spawn(chips,Transform3D(out*speed*randf_range(.35,1.1),Vector3(fx.time-randf()*.03,life*randf_range(.5,1.1),size*randf_range(.25,.85)),Vector3(fall,swirl,randf()),at+out*size),tint,life*1.1)

## Glitter that stays: it hangs where something happened, turns in the light and drifts away.
func linger(at:Vector3,n:int,spread:float,life:=2.6,size:=.05,drift:=Vector3.ZERO):
	if fx.blind:return
	for i in maxi(1,int(n*[.35,.6,1.,1.3][fx.quality])):
		var out:=Vector3(randfn(0.,.6),randfn(0.,.6),randfn(0.,.6)).limit_length(1.3)
		var tint:=BLUE.lerp(ICE,randf()) if randf()>.22 else VIOLET
		var last:=life*randf_range(.6,1.25)
		fx._spawn(chips,Transform3D(out*spread*.5+drift,Vector3(fx.time-randf()*.08,last,size*randf_range(.35,1.)),Vector3(randf_range(-.22,.12),.25+spread*.12,randf()),at+out*spread),tint,last)

## Chips drawn in to a point before something leaves it.
func gather(at:Vector3,r:float,n:int,life:=.16,carry:=Vector3.ZERO):
	for i in n:
		var out:=Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.)).normalized()*r*randf_range(.6,1.)
		var k:=(1.-exp(-2.1*life))/2.1
		fx._spawn(chips,Transform3D(carry-out/k,Vector3(fx.time,life,.07+r*.05),Vector3(0.,0.,randf()),at+out),ICE,life)

## What was struck. weight .6 for a quick shot, 1.1 for a splinter, 2 for a house.
func hit(at:Vector3,radius:float,way:Vector3,weight:float):
	var back:=-way*.6 if way!=Vector3.ZERO else Vector3.UP*.5
	if weight<.9: # a tap: a glint, a ring no wider than a person, a few chips
		star(at,.75,.2,.9)
		ring(at,way if way else Vector3.UP,.62,.24,.55)
		chip(at,8,5.5,.07,.55,back)
		linger(at,3,.5,1.8,.045,back*.5)
		fx.light(at,.9,3.2,ICE)
		return
	star(at,minf(radius*.5,5.),.3+weight*.05,1.15)
	ring(at,way if way else Vector3.UP,minf(radius*.62,16.),.34+weight*.1,1.)
	chip(at,int(13*weight),minf(7.+radius*1.1,34.),.1+radius*.014,.75+weight*.3,back,6.)
	linger(at,int(9*weight),minf(radius*.35,7.),2.+weight*.7,.05+radius*.006,back*1.2)
	fx.light(at,1.6*weight,clampf(radius*1.3,4.,24.),ICE)
	fx.kick=maxf(fx.kick,weight*.12/(1.+at.distance_to(fx._eye_at)*.05))
	if weight>=1.4:
		dome(at,radius*.95,.42+radius*.014,1.)
		if !fx.cold:fx.dust(at,radius*.5,int(7+radius))

## A band of light behind a moving hand. It runs out by itself once it is no longer fed.
func trail(key:String,at:Vector3,strength:float,width:float,keep:=9):
	if !trails.has(key):
		if strength<.02:return
		trails[key]=[PackedVector3Array(),0.,width]
	var t:Array=trails[key]
	t[1]=lerpf(t[1],strength,.35)
	t[2]=width
	t[0].insert(0,at)
	if t[0].size()>keep:t[0].resize(keep)
	if t[1]<.02:
		trails.erase(key)
		return
	fx.ribbon(t[0],width,BLUE,t[1]*.45,false)
	fx.ribbon(t[0],width*.22,ICE,t[1]*.5,false)

func draw(dt:float):
	_slot={ring=0,star=0,dome=0,lance=0}
	for i in range(live.size()-1,-1,-1):
		var a:Array=live[i]
		a[4]+=dt
		var k:float=a[4]/a[5]
		if k>=1.:
			live.remove_at(i)
			continue
		if fx.blind or !fx._in_view(a[1],a[3]):continue
		var n:int=_slot[a[0]]
		_slot[a[0]]=n+1
		if a[0]=="dome":
			var r:float=a[3]*(1.-pow(1.-k,3.))
			if n<[1,2,3,4][fx.quality] and fx._eye_at.distance_to(a[1])>r*.98:
				shell("dome%d"%n,a[1],Vector3.ONE*r,a[7]*pow(1.-k,1.5),1.5)
			continue
		if a[0]=="lance":
			splinter("lance%d"%n,a[1]+a[2]*a[3]*.12*(1.-pow(1.-k,4.)),a[2],a[3],1.,1.-k,pow(1.-k,1.3))
			continue
		var o:MeshInstance3D=fx._piece("f_%s%d"%[a[0],n],fx.beams,preload("res://shaders/force_hit.gdshader"),a[8],a[7])
		var flat:bool=a[0]=="ring"
		o.global_transform=Transform3D((facing(a[2]) if flat else Basis.IDENTITY).scaled_local(Vector3.ONE*a[3]*2.),a[1])
		_put(o,"board",0. if flat else 1.)
		_put(o,"rays",0. if flat else 1.)
		_put(o,"age",k)
		_put(o,"seed",a[6])

## One of everything, for the loading screen: see warm.gd.
func warm(at:Vector3):
	shell("warm",at,Vector3.ONE)
	splinter("spike0",at,Vector3.RIGHT,1.)
	for i in 3:bolt("shot%d"%i,at,Vector3.RIGHT,2.,.3)
	for i in 3:wall("wall%d"%i,at,Vector3.FORWARD,2.,.3,1.)
	for i in 3:
		ring(at,Vector3.UP,1.,.02)
		star(at,1.,.02)
	dome(at+Vector3.DOWN*3.,1.,.02)
	chip(at,6,1.,.1,.1)
	draw(.001)
	clear()
