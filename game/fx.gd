extends Node3D
var CRIMSON:=Color(1.0,.014,.065) # these two are the colours of whoever is played: see palette()
const GOLD=Color(1.,.26,.058)
var LILAC:=Color(.6,.12,1.)
const SCARLET=Color(1.,.03,.045)
const EMBER=Color(1.,.2,.05)
var ball=SphereMesh.new()
var dot=SphereMesh.new()
var fine:=SphereMesh.new()
var tube:=CylinderMesh.new()
# A static quad per strip. Its four world-space corners travel in the four
# columns of the instance transform. No mesh rebuilds while bolts are moving.
var beams:=QuadMesh.new()
var _threads:=MultiMesh.new()
var _ribbons:=MultiMesh.new()
var _thread_count:=0
var _ribbon_count:=0
const Beach:=preload("res://beach.gd")
var _noise:=ImageTexture.create_from_image(preload("res://assets/fx_noise.res"))
const FX_LAYER:=1<<19 # the planar lens omits transparent effects
const BOUNDS:=AABB(Vector3(-900,-60,-900),Vector3(2500,600,1800))
var _view:=Transform3D.IDENTITY
var _eye_at:=Vector3.ZERO
var _extent:=Vector2.ZERO
var _busy:=false
var _thin:=0.0
var embers=MultiMesh.new()
var lights=[]
var sparks={}        # pools: a fixed set of instances, reused oldest first
var circles=MultiMesh.new()
var rings=0
var items=[]
var bolts=[]
var auras={}
var eye:Camera3D
var time:=0.
var quality:=2
var kick=0.
var pulse=0.
var trail=[[],[],[]]
var puffs={}
var clouds={}      # the smoke of falling buildings has a supply of its own
var extra:=[]      # more of them, from whoever keeps some of their own
var haze_look=ShaderMaterial.new()

var cold:=false # his magic burns without flame or smoke of its own
var fervor:=0. # how high the fire of her Awakening flares above its usual height
var tremor:=0. # shakes the lens in smooth sways. Magic sets it; a building coming down does not
var rattle:=0. # a hard, rapid shake on top of the sways, for the greatest blasts
var around_hero:=false # a landing: dust leaves her in view, and pavement does not burn

func _ready():
	ball.radial_segments=32
	ball.rings=16
	fine.radial_segments=64
	fine.rings=32
	tube.top_radius=1.
	tube.bottom_radius=1.
	tube.height=1.
	tube.radial_segments=40
	tube.rings=40
	tube.cap_top=false
	tube.cap_bottom=false
	dot.radial_segments=12
	dot.rings=7
	_batch(_threads,2304,false)
	_batch(_ribbons,1792,true)
	embers.transform_format=MultiMesh.TRANSFORM_3D
	embers.use_colors=true
	embers.instance_count=1152
	var quad=QuadMesh.new()
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://flare.gdshader")
	quad.material=mat
	embers.mesh=quad
	embers.visible_instance_count=0
	var instance=MultiMeshInstance3D.new()
	instance.multimesh=embers
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb=BOUNDS
	instance.layers=FX_LAYER
	add_child(instance)
	haze_look.shader=preload("res://shaders/smoke.gdshader")
	haze_look.set_shader_parameter("noise_lut",_noise)
	puffs=_pool(haze_look,[60,110,160,260])
	clouds=_pool(haze_look,[70,120,180,260])
	var glint=ShaderMaterial.new()
	glint.shader=preload("res://shaders/spark.gdshader")
	sparks=_pool(glint,[190,340,520,775])
	circles.transform_format=MultiMesh.TRANSFORM_3D
	circles.use_colors=true
	circles.use_custom_data=true
	circles.mesh=QuadMesh.new()
	circles.instance_count=96
	circles.visible_instance_count=0
	var hoop=MultiMeshInstance3D.new()
	hoop.multimesh=circles
	hoop.material_override=ShaderMaterial.new()
	hoop.material_override.shader=preload("res://shaders/ring.gdshader")
	hoop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hoop.custom_aabb=instance.custom_aabb
	hoop.layers=FX_LAYER
	add_child(hoop)
	for i in 9:
		var l=OmniLight3D.new()
		l.light_energy=0
		l.light_color=Color("ff173f")
		l.omni_attenuation=1.45
		l.shadow_enabled=false
		l.layers=FX_LAYER
		# Brief magic flashes leave streaks in the fog's temporal history.
		l.light_volumetric_fog_energy=0.
		add_child(l)
		lights.append(l)

func _batch(batch:MultiMesh,limit:int,smoky:bool):
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=beams
	batch.instance_count=limit
	batch.visible_instance_count=0
	var look:=ShaderMaterial.new()
	look.shader=preload("res://shaders/strand.gdshader")
	look.set_shader_parameter("noise_lut",_noise)
	look.set_shader_parameter("smoky",smoky)
	var node:=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.custom_aabb=BOUNDS
	node.layers=FX_LAYER
	node.material_override=look
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

# Generous screen bounds allow for the camera moving after the simulation.
func _in_view(at:Vector3,size:float)->bool:
	if _extent.y==0.:return true
	var v:=_view*at
	var pad:=size*1.7+1.5
	return v.z<pad and absf(v.x)<pad-v.z*_extent.x and absf(v.y)<pad-v.z*_extent.y

func _pool(look:ShaderMaterial,sizes:Array)->Dictionary:
	var node=MultiMeshInstance3D.new()
	node.multimesh=MultiMesh.new()
	node.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors=true
	node.multimesh.mesh=QuadMesh.new()
	node.multimesh.instance_count=sizes[3]
	for i in sizes[3]:node.multimesh.set_instance_transform(i,Transform3D(Vector3.ZERO,Vector3(-9.,.1,0.),Vector3.ZERO,Vector3.ZERO))
	node.material_override=look
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=BOUNDS
	node.layers=FX_LAYER
	add_child(node)
	return {node=node,mm=node.multimesh,look=look,sizes=sizes,next=0,until=0.}

func _spawn(pool:Dictionary,xf:Transform3D,tint:Color,life:float):
	var i:int=pool.next%pool.sizes[quality]
	pool.next=i+1
	pool.mm.set_instance_transform(i,xf)
	pool.mm.set_instance_color(i,tint)
	pool.until=maxf(pool.until,time+life)

var glow:=Color("ff143e")

## Chaos magic is red and violet; the Invisible Woman's fields are blue.
func palette(blue:bool):
	CRIMSON=Color(.1,.66,1.18) if blue else Color(1.0,.014,.065)
	LILAC=Color(.36,.5,1.15) if blue else Color(.6,.12,1.)
	glow=Color(.49,1.,1.6) if blue else Color("ff143e")

func light(pos:Vector3,intensity:float,reach:float,color=glow):
	if !_in_view(pos,reach) or (_eye_at.distance_squared_to(pos)>pow(115.+reach,2.) and _extent.y>0.):return
	# Repeated hits in one place brighten one lamp; a new place takes the dimmest. Live lamps are never cut off.
	var best:=1
	for i in range(1,[3,4,6,9][quality]):
		var l:OmniLight3D=lights[i]
		if l.light_energy>.02 and l.position.distance_squared_to(pos)<reach*reach*.16 and l.light_color.is_equal_approx(color):
			l.position=l.position.lerp(pos,.5)
			l.light_energy=maxf(l.light_energy,intensity)
			l.omni_range=maxf(l.omni_range,reach)
			l.visible=true
			return
		if l.light_energy<lights[best].light_energy:best=i
	var l:OmniLight3D=lights[best]
	if l.light_energy>intensity:return
	l.position=pos
	l.light_energy=intensity
	l.omni_range=reach
	l.light_color=color
	l.visible=true

func orb(key:String,pos:Vector3,radius:float,mode:int=0,tint:Color=CRIMSON,strength:float=1.,stretch:Vector3=Vector3.ONE):
	if !auras.has(key):
		var node=MeshInstance3D.new()
		node.mesh=dot if mode==1 else fine if mode>=7 else ball
		node.layers=FX_LAYER
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://shaders/doom_star.gdshader") if mode==9 else preload("res://doom_orb.gdshader") if mode>=7 else preload("res://shaders/ripple.gdshader") if mode==6 else (preload("res://tempest.gdshader") if mode>=4 else preload("res://energy.gdshader"))
		mat.set_shader_parameter("seed",randf()*40.)
		if mode!=6:mat.set_shader_parameter("noise_lut",_noise)
		node.material_override=mat
		add_child(node)
		auras[key]=node
	var o:MeshInstance3D=auras[key]
	if mode==4:
		# Fade overlapping clouds out and back in rather than popping
		# individual layers in response to short-lived lightning forks.
		if key in ["storm2","storm5","storm7"]:strength*=1.-_thin
		if strength<.02 or !_in_view(pos,radius*1.45):
			o.visible=false
			return o
	o.visible=true
	o.position=pos
	o.scale=stretch*maxf(.01,radius*(2.64 if mode>=7 else 2.))
	o.material_override.set_shader_parameter("mode",mode)
	o.material_override.set_shader_parameter("power",strength)
	o.material_override.set_shader_parameter("aura",tint)
	return o

## The burning head of a shot. heat 1 burns through its dark crust.
func core(key:String,at:Vector3,radius:float,heat:=0.,strength:=1.):
	if blind or strength<.02 or !_in_view(at,radius*2.):return
	var o:=_piece(key,beams,preload("res://shaders/ember_core.gdshader"),SCARLET,strength)
	o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*radius*4.),at)
	o.material_override.set_shader_parameter("heat",heat)

## The flame a shot drags behind it.
func comet(key:String,head:Vector3,along:Vector3,length:float,width:float,strength:=1.,room:=INF):
	if blind or strength<.02 or length<.05:return
	var side:=along.cross(_eye_at-head).normalized()
	if side.is_zero_approx():return
	var astern:=smoothstep(.75,.97,absf(along.dot((_eye_at-head).normalized())))
	length=minf(length*(1.+.7*astern),maxf(length,head.distance_to(_eye_at)*.7))
	length=minf(length,room) # never back past the hand that threw it
	var o:=_piece(key,beams,preload("res://shaders/ember_tail.gdshader"),SCARLET,strength)
	o.material_override.set_shader_parameter("astern",astern)
	o.transform=Transform3D(-along*length,side*width,side.cross(along),head-along*(length*.5-width*.12))
	o.material_override.set_shader_parameter("span",length/width)

## What a charged shot does where it lands. It throws, lights and shakes what blast() does.
func erupt(pos:Vector3,radius:float,heavy:float):
	var d:float=pos.distance_to(eye.global_position)
	light(pos,4.6*heavy,clampf(radius*1.7,4.,32.),EMBER)
	kick=maxf(kick,heavy*.19/(1.+d*.045))
	pulse=maxf(pulse,.38*heavy)
	if radius>=8.:shake(minf(.3,.05+radius*.011)*heavy/(1.+pow(d/38.,2.)))
	for i in mini(150,int(30+6.*radius)):
		var v:=Vector3(randf_range(-1.,1.),randf_range(-.1,1.1),randf_range(-1.,1.)).normalized()*randf_range(.7,2.6)*maxf(radius,4.)
		mote(pos,v,randf_range(.12,.42),randf_range(.5,1.5),SCARLET.lerp(EMBER,randf()),13.)
	for i in [4,8,12,16][quality]: # what is left hanging is dark
		var way:=Vector3.RIGHT.rotated(Vector3.UP,i*2.39996)
		puff(pos+way*radius*randf_range(.25,.6)+Vector3.UP*randf_range(0.,.3)*radius,way*radius*randf_range(.3,.7)+Vector3.UP*radius*.22,radius*randf_range(.22,.36),randf_range(1.1,2.1),Color(.085,.05,.06),.5)
	for kind in [4,6]:
		if items.size()>=48:items.pop_front()
		var life:=.95 if kind==4 else .8
		items.append([pos,radius*(1.02 if kind==4 else 1.6),SCARLET,life,life,kind,randf()*40.])

## Where a bolt lands.
func snap(pos:Vector3,radius:float,heavy:float):
	light(pos,4.2*heavy,clampf(radius*1.5,4.,30.),EMBER)
	kick=maxf(kick,heavy*.19/(1.+pos.distance_to(eye.global_position)*.045))
	pulse=maxf(pulse,.38*heavy)
	for i in 18:
		mote(pos,Vector3(randf_range(-1.,1.),randf_range(-.3,1.),randf_range(-1.,1.)).normalized()*randf_range(3.,11.),randf_range(.1,.26),randf_range(.25,.7),SCARLET.lerp(EMBER,randf()),12.)
	for i in 3:puff(pos,Vector3(randf_range(-1.,1.),randf_range(.2,1.),randf_range(-1.,1.))*1.6,randf_range(.5,.9),randf_range(.4,.8),Color(.1,.055,.065),.45)
	if items.size()>=48:items.pop_front()
	items.append([pos,radius*1.15,SCARLET,.24,.24,5,randf()*40.])
	if items.size()>=48:items.pop_front()
	items.append([pos,radius*.64,SCARLET,.42,.42,4,randf()*40.])

func _aged(key:String,mesh:Mesh,shader:Shader,a:Array,k:float)->MeshInstance3D:
	var o:=_piece(key,mesh,shader,a[2],1.)
	o.material_override.set_shader_parameter("age",1.-k)
	o.material_override.set_shader_parameter("seed",a[6])
	return o

## A smooth tube of energy between two points. flare 1 widens it from its source to where it strikes.
func beam(key:String,a:Vector3,b:Vector3,radius:float,tint:Color,strength:=1.,flare:=0.):
	if !auras.has(key):
		var node:=MeshInstance3D.new()
		node.mesh=tube
		node.layers=FX_LAYER
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override=ShaderMaterial.new()
		node.material_override.shader=preload("res://doom_beam.gdshader")
		node.material_override.set_shader_parameter("noise_lut",_noise)
		node.material_override.set_shader_parameter("seed",randf()*40.)
		add_child(node)
		auras[key]=node
	var length:=a.distance_to(b)
	if length<.05 or radius<.004:return
	var o:MeshInstance3D=auras[key]
	var up:=(b-a)/length
	var side:=up.cross(Vector3.RIGHT if absf(up.x)<.9 else Vector3.BACK).normalized()
	o.visible=true
	o.transform=Transform3D(side*radius,up*length,side.cross(up)*radius,(a+b)*.5)
	o.material_override.set_shader_parameter("span",length/radius)
	o.material_override.set_shader_parameter("flare",flare)
	o.material_override.set_shader_parameter("power",strength)
	o.material_override.set_shader_parameter("aura",tint)

func _piece(key:String,mesh:Mesh,shader:Shader,tint:Color,strength:float)->MeshInstance3D:
	if !auras.has(key):
		var node:=MeshInstance3D.new()
		node.mesh=mesh
		node.layers=FX_LAYER
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=4.
		node.material_override=ShaderMaterial.new()
		node.material_override.shader=shader
		node.material_override.set_shader_parameter("noise_lut",_noise)
		node.material_override.set_shader_parameter("seed",randf()*40.)
		add_child(node)
		auras[key]=node
	var o:MeshInstance3D=auras[key]
	o.visible=true
	o.material_override.set_shader_parameter("aura",tint)
	o.material_override.set_shader_parameter("power",strength)
	return o

## What a beam does where it strikes: a ball of light on the surface, jagged shards around it, and streaks thrown off.
## way points from there back to where the beam comes from. size is the ball's radius.
func strike(key:String,at:Vector3,way:Vector3,size:float,tint:Color,strength:=1.):
	if blind or strength<.02 or size<.01:return
	var o:=_piece(key,beams,preload("res://shaders/strike.gdshader"),tint,strength)
	o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size*10.),at)
	o.material_override.set_shader_parameter("age",time)
	light(at,7.*minf(1.2,strength),4.+size*16.,tint)
	var side:=way.cross(Vector3.UP if absf(way.y)<.94 else Vector3.RIGHT).normalized()
	var up:=way.cross(side)
	var throw:=5.+11.*sqrt(size)
	for i in 5:
		if randf()>pace*60.*strength*[.4,.6,.85,1.][quality]:continue
		var a:=randf()*TAU
		var out:Vector3=side*cos(a)+up*sin(a)
		mote(at+out*size*.8+way*size*.4,(out+way*randf_range(-.05,.6))*throw*randf_range(.6,1.6),(.05+size*.16)*randf_range(.7,1.5),randf_range(.18,.5),tint.lerp(Color.WHITE,.45*randf()),6.)
	if randf()<pace*13.*strength: # it crawls over whatever it hits
		var a:=randf()*TAU
		lightning(at,at+(side*cos(a)+up*sin(a))*size*randf_range(3.,5.5)-way*size*.6,.012+size*.06,tint,.14)

## The fire around an awakened body. size: how wide and how high, stand: which way it burns.
func aura(key:String,at:Vector3,size:Vector2,tint:Color,strength:=1.,stand:=Vector3.UP):
	if blind or strength<.02:return
	var o:=_piece(key,beams,preload("res://shaders/aura.gdshader"),tint,strength)
	o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(size.x,size.y,1.)),at)
	o.extra_cull_margin=size.y
	o.material_override.set_shader_parameter("stand",stand)

var _bank:BoxMesh
## The cloud of a great blast, age seconds after it went off. scale 1 covers the city.
func cataclysm(key:String,at:Vector3,age:float,scale_by:float,tint:Color,fade:=1.,reach:=470.,green:=0.,bank:=1.,roll:=-1.,clock:=-1.):
	if blind or fade<.01:return
	if !_bank:
		_bank=BoxMesh.new()
		_bank.size=Vector3(1520.,1640.,1520.)
	var o:=_piece(key,_bank,preload("res://shaders/doom_cataclysm.gdshader") if clock>=0. else preload("res://shaders/cataclysm.gdshader"),tint,1.)
	o.ignore_occlusion_culling=true # it is drawn over what stands before it, and must never drop out of a picture
	o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale_by),at)
	if clock>=0.:o.material_override.set_shader_parameter("clock",clock)
	for p in [["age",age],["fade",fade],["reach",reach],["green",green],["bank",bank],["roll",roll if roll>=0. else age*(95. if age<2. else 40.)],["steps",[30,40,52,64][quality]]]:o.material_override.set_shader_parameter(p[0],p[1])

var _flow:MultiMesh
## Power leaving a body along a bowed path. limbs: ten pairs of joints. head and tail say how much of the way is filled.
func stream(key:String,limbs:PackedVector3Array,to:Vector3,bow:Vector3,from_tint:Color,to_tint:Color,strength:float,head:=1.,tail:=0.,girth:=1.,mouth:=3.,into:=false):
	if blind or strength<.02:return
	if !_flow:
		var bent:=PlaneMesh.new() # a strip with enough joints to bend along the path
		bent.subdivide_depth=9
		bent.size=Vector2.ONE
		_flow=MultiMesh.new()
		_flow.transform_format=MultiMesh.TRANSFORM_3D
		_flow.use_custom_data=true
		_flow.mesh=bent
		_flow.instance_count=1500
		var rng:=RandomNumberGenerator.new()
		rng.seed=11
		for i in 1500:
			_flow.set_instance_transform(i,Transform3D.IDENTITY)
			_flow.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	if !auras.has(key):
		var node:=MultiMeshInstance3D.new()
		node.multimesh=_flow
		node.layers=FX_LAYER
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=BOUNDS
		node.material_override=ShaderMaterial.new()
		node.material_override.shader=preload("res://shaders/stream.gdshader")
		add_child(node)
		auras[key]=node
	var o:MultiMeshInstance3D=auras[key]
	o.visible=true
	_flow.visible_instance_count=[500,800,1150,1500][quality]
	for p in [["limbs",limbs],["far_end",to],["bow",bow],["tone_a",from_tint],["tone_b",to_tint],["clock",time],["power",strength],["front",head*1.05],["tail",tail],["girth",girth],["mouth",mouth],["into",into]]:
		o.material_override.set_shader_parameter(p[0],p[1])

func shake(amount:float):tremor=maxf(tremor,amount)

## Sways the lens by up to a few degrees. Smooth, so it looks the same at any frame rate.
func sway(cam:Camera3D,setting:float):
	var s:=minf(tremor,1.6)*setting
	var t:=time
	if rattle>.01: # eleven to twenty times a second
		var hard:=minf(rattle,1.)*setting*.013
		cam.rotate_object_local(Vector3.RIGHT,hard*(sin(t*97.)+.7*sin(t*127.+1.)))
		cam.rotate_object_local(Vector3.UP,hard*(sin(t*89.+4.)+.7*sin(t*119.+3.)))
		cam.rotate_object_local(Vector3.BACK,hard*.8*sin(t*71.+2.))
	if s<.002:return
	cam.rotate_object_local(Vector3.RIGHT,s*.02*(sin(t*41.)+.7*sin(t*67.+1.)+.5*sin(t*23.+2.)))
	cam.rotate_object_local(Vector3.UP,s*.02*(sin(t*37.+4.)+.7*sin(t*71.+3.)+.5*sin(t*19.+5.)))
	cam.rotate_object_local(Vector3.BACK,s*.017*(sin(t*31.+2.)+.6*sin(t*53.)))

func mote(pos:Vector3,vel:Vector3,size:float,life:float,color:Color=CRIMSON,fall:float=0.):
	_spawn(sparks,Transform3D(vel,Vector3(time,life,size),Vector3(fall,.018,0.),pos),color,life)

func flash(pos:Vector3,radius:float,color:Color=CRIMSON,alpha:float=1.):
	if blind or count>=1152 or alpha<.012 or !_in_view(pos,radius*.5):return
	var distance:=pos.distance_to(_eye_at)
	if distance<.21:return
	alpha*=smoothstep(.21,.8,distance)*clampf(distance/maxf(.01,radius*1.8),.07,1.)
	if alpha<.009:return
	embers.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*minf(radius,distance*(.83-.15*_thin))),pos))
	embers.set_instance_color(count,Color(color,alpha))
	count+=1

func blast(pos:Vector3,radius:float,tint:Color=CRIMSON,heavy:float=1.):
	var clear=radius>=10. or around_hero
	var d=pos.distance_to(eye.global_position)
	light(pos,3.6*heavy,clampf(radius*1.5,4.,30.),tint)
	kick=maxf(kick,heavy*.19/(1.+d*.045))
	pulse=maxf(pulse,.38*heavy)
	if radius>=8. and tint!=GOLD:shake(minf(.3,.05+radius*.011)*heavy/(1.+pow(d/38.,2.))) # magic only: shells burst in gold
	for i in mini(130,int(16+4.*radius)):
		var v=Vector3(randf_range(-1,1),randf_range(-.42,1.),randf_range(-1,1)).normalized()*randf_range(.5,1.15)*maxf(radius,4.)*1.5
		mote(pos,v,randf_range(.2,.65)*sqrt(heavy),randf_range(.35,1.2),tint.lerp(GOLD,randf()*.65),9.)
	wave(pos,radius,tint,.35+radius*.012)
	if radius>2. and !cold:
		for i in mini(22,6+int(radius*1.8)):
			var side=Vector3(randf_range(-1,1),randf_range(-.1,1.),randf_range(-1,1)).normalized()
			var v=side*radius*randf_range(.5,1.4)
			# large blasts leave their middle clear, so the hero stays in view inside a nova
			puff(pos+side*radius*.45 if clear else pos+side*radius*randf_range(.05,.4),v,minf(3.4,radius*randf_range(.26,.5)),randf_range(.5,1.4)*sqrt(heavy),Color(.2,.17,.18).lerp(tint*.4,.35),.62,(0. if around_hero else randf_range(0.,.6)) if clear else randf_range(.4,1.))
	if items.size()>=48:items.pop_front()
	items.append([pos,radius*.53,tint,.42,.42,1])
	if radius>3.5 and heavy>.6:
		burst(pos,radius,tint)
		for i in [1,2,3,4][quality]:
			var way=Vector3(randfn(0.,1.),randf_range(-.2,1.),randfn(0.,1.)).normalized()
			lightning(pos,pos+way*radius*randf_range(.55,.95),.022+radius*.003,tint.lerp(GOLD,.25),randf_range(.16,.34))

## Curling arms of chaos energy thrown out of a point. Drawn in start() from their age.
func burst(pos:Vector3,radius:float,tint:Color=CRIMSON,arms:=0,life:=.72):
	if items.size()>=48:items.pop_front()
	items.append([pos,radius,tint,life,life,2,randf()*TAU,arms if arms>0 else [3,5,7,9][quality]])

## Ribbons that wind up out of the ground around a lit sigil.
func spire(pos:Vector3,radius:float,height:float,tint:Color=CRIMSON,life:=1.):
	if items.size()>=48:items.pop_front()
	items.append([pos,radius,tint,life,life,3,randf()*TAU,height])

## A low skirt of dust and embers racing out along the ground. Nothing happens high in the air.
func surge(pos:Vector3,radius:float):
	if pos.y>radius*.6+2.5:return
	var base=Vector3(pos.x,maxf(.15,pos.y-1.),pos.z)
	for i in [6,10,16,22][quality]:
		var way=Vector3.RIGHT.rotated(Vector3.UP,i*2.39996)
		puff(base+way*radius*.22,way*radius*randf_range(1.1,1.7)+Vector3.UP*.5,minf(2.6,radius*.2),randf_range(.7,1.4),Color(.34,.27,.27),.42)
		mote(base+way*radius*.2,way*radius*randf_range(1.6,3.)+Vector3.UP*randf_range(.6,3.),.2,randf_range(.4,.9),CRIMSON.lerp(GOLD,randf()*.6),4.)

# Dust and smoke. size grows to twice its start; heat 1 is flame, cooling to smoke.
func puff(pos:Vector3,vel:Vector3,size:float,life:float,tint=Color(.62,.58,.53),alpha=.6,heat=0.,initial_age:=0.):
	_spawn(puffs,Transform3D(vel,Vector3(time-initial_age,life,size),Vector3(heat,alpha,randf()),pos),tint,life-initial_age)

var stage=null # Transform3D of a scene's subject, looking down -z at the camera
var _owed:=0.
var _shot_start:=-1.

## Only the smoke already in flight as the camera cuts in can mask the subject.
func frame_subject(head:Vector3,centre:Vector3):
	if _shot_start<0.:_shot_start=time
	haze_look.set_shader_parameter("shot",Vector4(head.x,head.y,head.z,_shot_start))
	haze_look.set_shader_parameter("shot_centre",centre)

## Dust in a scene stays behind its subject. Gives [place, velocity], or nothing for a puff the film would only see as a veil.
func _staged(pos:Vector3,vel:Vector3,size:float)->Array:
	if stage==null:return [pos,vel]
	var d:Vector3=stage.affine_inverse()*pos
	if d.z<4. and d.x>-5.-size*.6 and d.x<10.+size*.6: # the film camera ends up on this side
		if d.z<-3.:return []
		pos=stage*Vector3(d.x,d.y,4.)
	var way:Vector3=((stage.origin-pos)*Vector3(1,0,1)).normalized()
	return [pos,vel-way*maxf(0.,vel.dot(way))]

## The cloud of a falling building.
func smoke(pos:Vector3,vel:Vector3,size:float,life:float,tint:Color,alpha:float,core:=false):
	# The ground layer already scales with quality. Thinning it twice
	# would leave regularly spaced holes on lower settings.
	if !core:
		_owed+=[.45,.65,.85,1.][quality]
		if _owed<1.:return
		_owed-=1.
	var at:=_staged(pos,vel,size)
	if at:_spawn(clouds,Transform3D(at[1],Vector3(time,life,size),Vector3(0.,alpha,randf()),at[0]),tint,life)

var haze:=1. # share of the dust that shows; a scene thins it to keep its subject in sight
func dust(pos:Vector3,radius:float,amount:int):
	for i in roundi(amount*haze):
		var side=Vector3(randf_range(-1,1),randf_range(-.1,.7),randf_range(-1,1))
		var size:=radius*randf_range(.45,.9)
		var at:=_staged(pos+side*radius*.45,side*radius*randf_range(.35,1.)+Vector3.UP*randf_range(.3,1.8),size)
		if at:puff(at[0],at[1],size,randf_range(1.6,3.9),Color(.62,.58,.53)*randf_range(.8,1.1),randf_range(.35,.65))

func wave(pos:Vector3,radius:float,tint=CRIMSON,life=.6):
	if items.size()>=48:items.pop_front()
	items.append([pos,radius,tint,life,life,0])

func lightning(a:Vector3,b:Vector3,width=.16,tint:Color=CRIMSON,life=.19):
	# Split and kink repeatedly: large bends first, fine crackle last.
	var pts=[a,b]
	var span=a.distance_to(b)
	var throw=minf(maxf(3.4,span*.055),span*.085)
	for pass_ in (5 if quality>1 and width>.1 and span>12. else (4 if span>6. else 3)):
		var next=[pts[0]]
		for i in range(1,pts.size()):
			next.append((pts[i-1]+pts[i])*.5+Vector3(randfn(0,1),randfn(0,1),randfn(0,1))*throw)
			next.append(pts[i])
		pts=next
		throw*=.52
	if bolts.size()>=34:bolts.pop_front()
	bolts.append([pts,width,tint,life,life])
	# Forks leave the trunk near its direction and die sooner.
	if width>.04 and quality>0:
		for i in (3 if width>.12 else 1):
			var at=randi_range(pts.size()/5,pts.size()*2/3)
			var root_=pts[at]
			var way=(pts[at+2]-root_).normalized()+Vector3(randfn(0,.55),randfn(0,.55),randfn(0,.55))
			var fork=[root_]
			var reach=a.distance_to(b)*randf_range(.05,.1)
			for k in 4:
				root_+=(way+Vector3(randfn(0,.5),randfn(0,.5),randfn(0,.5)))*reach*(1.-.17*k)
				fork.append(root_)
			if bolts.size()>=34:bolts.pop_front()
			bolts.append([fork,width*.45,tint,life*.7,life*.7])

## A straight streak, for shots.
func tracer(a:Vector3,b:Vector3,width:float,tint:Color,life:float):
	if bolts.size()>=34:bolts.pop_front()
	bolts.append([[a,a.lerp(b,.33),a.lerp(b,.67),b],width,tint,life,life])

var count:int=0
var blind:=false # this update will not be shown: things age, but nothing is drawn
var pace:=0. # seconds in the last update
func start(dt:float):
	pace=dt
	time+=dt
	_busy=items.size()>10 or bolts.size()>16
	_thin=move_toward(_thin,1. if _busy and quality<3 else 0.,dt*(5. if _busy else 2.4))
	if eye:
		_eye_at=eye.global_position
		_view=eye.global_transform.affine_inverse()
		var height:=tan(deg_to_rad(eye.fov*.5))
		_extent=Vector2(height*eye.get_viewport().get_visible_rect().size.aspect()+.24,height+.2)
	pulse=move_toward(pulse,0.,dt*2.25)
	kick=move_toward(kick,0.,dt*.98)
	tremor=maxf(0.,tremor-dt*(.35+tremor*1.9))
	rattle=move_toward(rattle,0.,dt*1.5)
	fervor=move_toward(fervor,0.,dt*.7)
	var decay:=exp(-dt*6.)
	for i in range(1,lights.size()):
		var l:OmniLight3D=lights[i]
		l.light_energy*=decay
		l.visible=l.light_energy>.035 and _in_view(l.position,l.omni_range)
	if blind:
		for list in [items,bolts]:
			for i in range(list.size()-1,-1,-1):
				list[i][3]-=dt
				if list[i][3]<=0.:list.remove_at(i)
		return
	count=0
	rings=0
	for o in auras.values():o.visible=false
	_thread_count=0
	_ribbon_count=0
	for pool in [sparks,puffs,clouds]+extra:
		pool.node.visible=time<pool.until
		if pool.node.visible:pool.look.set_shader_parameter("now",time)
	var burst_count:=0
	var shells:=0
	var cores:=0
	var burning:=0
	var fronts:=0
	var snaps:=0
	for i in range(items.size()-1,-1,-1):
		var a:Array=items[i]
		a[3]-=dt
		if a[3]<=0.:
			items.remove_at(i)
			continue
		var k:float=float(a[3])/a[4]
		var r:float=a[1]*(1.-k*k)
		if k<.025 or !_in_view(a[0],maxf(a[1],a[7]) if a[5]==3 else a[1]*1.15):continue
		if a[5]==0:
			ring(a[0],r,_lie(a[0]),.022+r*.009,a[2],k)
			if !_busy or shells<2:ring(a[0],r*.96,Vector3(.14,.98,.1),.018+r*.002,a[2],k)
			# Backface culling makes spheres invisible from inside.
			if _eye_at.distance_squared_to(a[0])>r*r and shells<[2,3,4,6][quality]:
				orb("r"+str(shells),a[0],r,3,a[2],k*.7)
				if shells<(1 if _busy else 2) and quality>=2 and a[1]>3.5:orb("w"+str(shells),a[0],r*1.04,6,a[2],k)
			shells+=1
		elif a[5]==2:
			if burst_count>=[2,3,4,6][quality]:continue
			_curl(a,k)
			burst_count+=1
		elif a[5]==3:
			_wind(a,k)
		elif a[5]==4:
			if burning>=[2,3,4,6][quality]:continue
			var o:=_aged("erupt%d"%burning,fine,preload("res://shaders/ember_burst.gdshader"),a,k)
			o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*a[1]*2.),a[0])
			o.material_override.set_shader_parameter("steps",[10,14,18,24][quality])
			burning+=1
		elif a[5]==6:
			var n:=_lie(a[0])
			var x:=n.cross(Vector3.BACK).normalized()
			_aged("front%d"%(fronts%3),beams,preload("res://shaders/ember_front.gdshader"),a,k).transform=Transform3D(x*a[1]*2.,n.cross(x)*a[1]*2.,n,a[0]+n*.1)
			seal(a[0]+n*.14,a[1]*.42*minf(1.,(1.-k)*7.),n,.05,SCARLET,minf(1.,k*1.5),true)
			fronts+=1
		elif a[5]==5:
			_aged("snap%d"%(snaps%6),beams,preload("res://shaders/ember_snap.gdshader"),a,k).transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*a[1]*2.),a[0])
			snaps+=1
		else:
			flash(a[0],a[1]*2.8*k,a[2],k*.76)
			if cores<4:
				orb("f"+str(cores),a[0],r*sqrt(k),2,a[2],k*.42)
				cores+=1
	for i in range(bolts.size()-1,-1,-1):
		var b:Array=bolts[i]
		b[3]-=dt
		if b[3]<=0.:
			bolts.remove_at(i)
			continue
		var k:float=b[3]/b[4]
		var pts:Array=b[0]
		var span:float=pts[0].distance_to(pts[-1])
		if k<.045 or !_in_view((pts[0]+pts[-1])*.5,span*.64+b[1]*2.):continue
		var stride:=2 if _busy and pts.size()>7 and b[1]<.1 else 1
		for j in range(stride,pts.size(),stride):
			# flicker along the length, so the bolt is alive for its few frames
			var live:=k*(.72+.28*sin(time*70.+j*2.1))
			line(pts[j-stride],pts[j],b[1]*(.5+.5*k),b[2],live)
			if j%4==0 and (!_busy or b[1]>.07):line(pts[j-4],pts[j],b[1]*(1.2+2.4*k),b[2],live*.24)
			if j%4==2 and (!_busy or j%8==2):flash(pts[j],b[1]*13.,b[2],live*.8)

func finish():
	if _shot_start>=0. and stage==null:
		_shot_start=-1.
		haze_look.set_shader_parameter("shot",Vector4(0.,0.,0.,-1.))
	if blind:return
	_threads.visible_instance_count=_thread_count
	_ribbons.visible_instance_count=_ribbon_count
	embers.visible_instance_count=count
	circles.visible_instance_count=rings

func line(a:Vector3,b:Vector3,w:float,c:Color=CRIMSON,alpha:float=1.,round_tip:=false):
	if blind or alpha<.015:return
	if w>.14:
		var near:=_eye_at.distance_to(Geometry3D.get_closest_point_to_segment(_eye_at,a,b))
		w=minf(w,near*.073)
		alpha*=smoothstep(.2,2.3,near)
	# The strip is wider than the thread. The shader fades its outer part into a glow.
	var side:=(b-a).cross(_eye_at-a).normalized()*w*2.3
	_strip(a-side,a+side,b-side,b+side,Color(c,alpha))
	if round_tip and w>.001:
		# Extend the glow past the impact in the same draw call. A short
		# curved cap keeps the advancing front soft in profile.
		var axis:=(b-a).normalized()*w
		var lip:=b+axis*.42
		var edge:=b+axis*.77
		var end:=b+axis*.98
		_strip(b-side,b+side,lip-side*.86,lip+side*.86,Color(c,alpha))
		_strip(lip-side*.86,lip+side*.86,edge-side*.53,edge+side*.53,Color(c,alpha*.78))
		_strip(edge-side*.53,edge+side*.53,end,end,Color(c,alpha*.38))

func _strip(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color):
	if _thread_count>=_threads.instance_count:return
	_threads.set_instance_transform(_thread_count,Transform3D(a,b,c,d))
	_threads.set_instance_color(_thread_count,tint)
	_thread_count+=1

## A soft band of smoky energy through a list of points, swelling behind its head and fading to its tail.
func ribbon(pts:PackedVector3Array,w:float,c:Color=CRIMSON,alpha:=1.,threaded:=true):
	var n:=pts.size()
	if blind or n<2:return
	var cam:=_eye_at
	var middle:=pts[n/2]
	if !_in_view(middle,maxf(middle.distance_to(pts[0]),middle.distance_to(pts[-1]))+w):return
	var near:=minf(cam.distance_to(pts[0]),minf(cam.distance_to(middle),cam.distance_to(pts[-1])))
	# A wide band close to the lens would white out the screen, so it thins as it nears.
	alpha*=smoothstep(.25,1.1,near)*clampf(1.2-w/maxf(near,.1)*6.,.12,1.)
	if alpha<.01:return
	w=minf(w,near*.12)
	var a:Vector3
	var b:Vector3
	for i in n:
		var u:=float(i)/(n-1)
		var side:=(pts[mini(i+1,n-1)]-pts[maxi(i-1,0)]).cross(cam-pts[i]).normalized()*w*(.25+.75*sin(PI*pow(u,.6)))
		if i>0 and _ribbon_count<_ribbons.instance_count:
			_ribbons.set_instance_transform(_ribbon_count,Transform3D(a,b,pts[i]-side,pts[i]+side))
			_ribbons.set_instance_color(_ribbon_count,Color(c,alpha*(1.-pow(u,1.6))))
			_ribbon_count+=1
			if threaded:line(pts[i-1],pts[i],w*.075,c,alpha*(1.-u)*.75)
		a=pts[i]-side
		b=pts[i]+side

func _curl(a:Array,k:float):
	var age=1.-k
	var open=1.-pow(k,2.6)
	for arm in mini(a[7],4) if _busy and quality<3 else a[7]:
		var phi=a[6]+arm*2.39996
		var y=.62*sin(arm*1.7+a[6])+.22
		var out=Vector3(cos(phi)*sqrt(maxf(.1,1.-y*y)),y,sin(phi)*sqrt(maxf(.1,1.-y*y)))
		var bend=out.cross(Vector3.UP).normalized()
		var lift_=bend.cross(out)
		var pts=PackedVector3Array()
		for j in 8:
			# head first, tail towards the middle; the whole arm winds up as it flies
			var u=maxf(0.,open-j*.085)
			var wind=u*2.7+age*1.6+arm
			pts.append(a[0]+a[1]*(out*u+(bend*sin(wind)+lift_*cos(wind))*.24*u))
		ribbon(pts,minf(.62,a[1]*.075)*(.5+k),a[2] if arm%3 else a[2].lerp(LILAC,.55),k*1.1,arm%2==0)
		flash(pts[0],a[1]*.13,a[2].lerp(GOLD,.4),k*.8)

func _wind(a:Array,k:float):
	var age=1.-k
	var top=1.-k*k*k
	var arms:int=[2,3,4,5][quality]
	ring(a[0]+Vector3.UP*.12,a[1]*1.5*minf(1.,age*6.),Vector3.UP,.03,a[2],minf(1.,k*1.6),true)
	for arm in arms:
		var pts=PackedVector3Array()
		for j in 11:
			var u=maxf(0.,top-j*.075)
			var ang=a[6]+arm*TAU/arms+u*6.4+age*3.4
			var r=a[1]*(.45+.55*(1.-u))*(.7+.5*age)
			pts.append(a[0]+Vector3(cos(ang)*r,a[7]*u,sin(ang)*r))
		ribbon(pts,minf(.6,a[1]*.2)*(.5+.5*k),a[2] if arm%2 else a[2].lerp(LILAC,.4),minf(1.,k*1.7),arm%2==0)

## Which way the ground faces under a ring: up, except on the beaches.
func _lie(at:Vector3)->Vector3:
	return Beach._normal(at.x,at.z) if Beach.off(at.x,at.z)>0. and absf(at.y-Beach.sand(at.x,at.z))<1. else Vector3.UP

func ring(center:Vector3,r:float,normal:Vector3,w:float,c:Color,alpha:float=1.,sigil:bool=false):
	if blind or rings>=96 or alpha<.015 or r<.001 or !_in_view(center,r*1.25):return
	var n=normal.normalized()
	var u=n.cross(Vector3.FORWARD if absf(n.z)<.92 else Vector3.UP).normalized()
	var size=r*2.5
	circles.set_instance_transform(rings,Transform3D(u*size,n.cross(u)*size,n,center))
	circles.set_instance_color(rings,Color(c,alpha))
	circles.set_instance_custom_data(rings,Color(w/maxf(r,.01),1. if sigil else 0.,0.,0.))
	rings+=1

## Her seal, for the charged shot.
func seal(center:Vector3,r:float,normal:Vector3,w:float,c:Color,alpha:=1.,flat:=false):
	var had:int=rings
	ring(center,r,normal,w,c,alpha,true)
	if rings>had:circles.set_instance_custom_data(had,Color(w/maxf(r,.01),2.,1. if flat else 0.,0.))

var _stood:=Vector3.INF # where she was, and how she has been moving
var _wake:=Vector3.ZERO
func hands(hero,dt:float,power:float,flight:bool,speed:float,awakened:bool,shield:bool):
	var center=hero.to_global(Vector3.UP*1.1)
	var strong=1. if awakened else 0.
	lights[0].position=center-hero.global_basis.z*.65
	lights[0].omni_range=3.+power*2.+strong*4.
	lights[0].light_energy=.45+power*1.33+strong*.67
	for i in 2:
		var p=hero.hand(i==0)
		var rad=(.045+.034*power+.048*strong)*(1.+sin(time*11.+i)*.13)
		orb("hand"+str(i),p,rad,1,CRIMSON,.68)
		flash(p,rad*10.,CRIMSON,.67)
		# Wisps unwind from the palm: they circle it, then stream off behind the moving hand.
		var last=trail[i][mini(6,trail[i].size()-1)] if trail[i].size() else p
		var stream=((last-p)*.9).limit_length(.5)+Vector3.UP*(.1+.1*power)
		for k in (0 if blind else [1,2,3,3][quality]):
			var pts=PackedVector3Array()
			for j in 8:
				var u=j/7.
				var w=time*(3.1+k*.7)*(1. if (k+i)%2 else -1.)-u*4.4+k*TAU/3.+i
				var r=rad*(1.5+2.2*sin(PI*minf(1.,u*1.2)))*(.8+.2*sin(time*2.3+k))
				pts.append(p+Vector3(cos(w)*r,sin(w*.83+k)*r*.75,sin(w)*r)+stream*u*u*(1.+power))
			ribbon(pts,rad*(.55+.4*power),CRIMSON if k<2 else LILAC.lerp(CRIMSON,.5),.5+.4*minf(1.,power+strong),k==0)
		for k in 2:
			var phi=time*(4.4+k*2.5)+PI*(k+i)
			var q=p+Vector3(cos(phi),sin(phi),sin(2.*phi)*.4)*rad*2.3
			flash(q,rad*2.2,CRIMSON,.87)
			if randf()<dt*17.:mote(q,(q-p)*2.5+Vector3.UP*.65,.09,.31)
		if randf()<dt*(16.+power*35.):
			mote(p,Vector3(randfn(0,.55),randf_range(.35,1.85),randfn(0,.55)),.15+power*.06,.46)
		var a=trail[i]
		if a.size()>0 and a[0].distance_to(p)>3.:a.clear()
		a.push_front(p)
		if a.size()>(14 if speed<80. else 3):a.resize(14 if speed<80. else 3) # at full rush a long one would run through the lens
		if flight or power>.4:
			ribbon(PackedVector3Array(a),rad*1.5,CRIMSON,.95)
			for j in range(2,a.size(),3):
				var t=1.-float(j)/a.size()
				flash(a[j],rad*5.*t,CRIMSON,t*.6)
	if flight and speed>22:
		for i in 2:
			var p=center+Vector3(randfn(0,1.5),randfn(0,1.3),randfn(0,1.4))
			mote(p,hero.global_basis.z*2.,.24,.43,GOLD)
	if shield:
		orb("guard",center,1.53,0,Color(1.,.075,.29),.54)
		for i in 3:
			ring(center,1.53,Vector3(sin(time+i*2.),.65,cos(time+i*2.)),.011,CRIMSON,.64)
	if awakened:
		var drift:Vector3=((center-_stood)/maxf(dt,.001)).limit_length(60.) if _stood.distance_to(center)<8. else Vector3.ZERO
		_wake=_wake.lerp(drift,1.-exp(-dt*6.))
		aura("hero fire",hero.to_global(Vector3.UP),Vector2(1.8,2.5)*(1.+1.3*fervor),CRIMSON,.4+1.05*fervor,Vector3.UP-_wake*.022)
		if randf()<dt*40.*fervor:mote(center+Vector3(randfn(0.,.8),-.9,randfn(0.,.8)),Vector3(0.,randf_range(3.,8.),0.),.1,.7,GOLD)
		ring(center-Vector3.UP*.95,1.26,Vector3.UP,.02,GOLD,.9,true)
		for i in 3:
			var az=time*3.+i*2.09
			var pos=center+Vector3(cos(az),sin(az*2.)*.74,sin(az))*.98
			if randf()<dt*25.:mote(pos,Vector3.UP*1.65,.18,.58,GOLD)
			flash(pos,.48,GOLD,.65)
	_stood=center
	if awakened and flight:_wings(hero,clampf(speed/40.,0.,1.))

## Two burning wings. They grow out of her back at the shoulder blades: each has an arm that starts under the skin there,
## and long feathers that leave the arm one after another, the first of them from the root itself.
func _wings(hero,sweep:float):
	var rig=hero.outfit
	# Follow the animated outfit through rolls and dives, including inverted poses.
	var l:Vector3=hero.to_global(rig.shoulders[0])
	var r:Vector3=hero.to_global(rig.shoulders[1])
	var spine:Vector3=hero.to_global(rig.point(rig.bones.spine_05))
	var up:Vector3=(spine-hero.to_global(rig.point(rig.bones.spine_02))).normalized()
	var rear:Vector3=(r-l).cross(up).normalized()
	if !rear.is_normalized() or !up.is_normalized():return
	var out:=up.cross(rear)
	var tall:=(l+r)*.5
	for i in 2:
		var s:=1. if i else -1.
		var beat:=sin(time*2.4)*(.2-.12*sweep)
		var root:=tall+out*s*.075-up*.09+rear*.05 # inside her back: what shows begins at the skin
		var arm:=PackedVector3Array()
		for j in 10:
			var u:=j/9.
			var x:=.95*sin(u*1.45)*(1.-.42*sweep)
			var y:=1.12*sin(u*2.35)*(1.-.35*sweep)+beat*u*u+.1*u
			var z:=.17*minf(1.,u*5.)+(.25+1.25*sweep)*u*u
			arm.append(root+out*s*x+up*y+rear*z)
		_quill(arm,.17,.07,CRIMSON,1.)
		_quill(arm,.05,.02,GOLD,.9)
		var feathers:int=[4,5,6,7][quality]
		for f in feathers:
			var v:=float(f)/(feathers-1)
			var from:=arm[mini(8,roundi(v*8.))]
			var reach:=lerpf(.62,1.2,sin(v*2.2))
			var fall:=out*s*lerpf(.12,.95,v)*(1.-.5*sweep)-up*lerpf(1.,.5,v)*(1.-.45*sweep)+rear*(.22+1.1*sweep)
			var pts:=PackedVector3Array()
			for j in 7:
				var u:=j/6.
				pts.append(from+fall*reach*u-up*.16*u*u+rear*.05*sin(time*5.-u*5.+f)*u+up*beat*.4*u*v)
			_quill(pts,.13,.012,CRIMSON if f%3 else LILAC.lerp(CRIMSON,.6),.85)
		flash(root+rear*.09,.5,CRIMSON,.85) # the glow where they come out
		flash(root+rear*.09,.2,GOLD,.9)
		if randf()<pace*22.:mote(arm[randi_range(3,9)],rear*1.4-up*.7,.09,.6,CRIMSON if randf()<.6 else GOLD,1.)

## A band that is broad at its root and runs out to a point.
func _quill(pts:PackedVector3Array,w:float,tip:float,c:Color,alpha:float):
	if blind or !_in_view(pts[pts.size()/2],2.):return
	var a:Vector3
	var b:Vector3
	alpha*=smoothstep(.3,1.3,_eye_at.distance_to(pts[0]))
	for i in pts.size():
		var u:=float(i)/(pts.size()-1)
		var side:=(pts[mini(i+1,pts.size()-1)]-pts[maxi(i-1,0)]).cross(_eye_at-pts[i]).normalized()*lerpf(w,tip,u*u)*(.8+.45*sin(PI*u))
		if i>0 and _ribbon_count<_ribbons.instance_count:
			_ribbons.set_instance_transform(_ribbon_count,Transform3D(a,b,pts[i]-side,pts[i]+side))
			_ribbons.set_instance_color(_ribbon_count,Color(c,alpha*(1.-.6*u*u)))
			_ribbon_count+=1
			line(pts[i-1],pts[i],w*.1,c,alpha*(1.-.7*u))
		a=pts[i]-side
		b=pts[i]+side
