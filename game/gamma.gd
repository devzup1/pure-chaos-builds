extends Node
## Radiation, for the scene in which Banner changes: light that eats through the street, plasma that bursts in rays,
## curtains of it that run along the ground, and what all of it does to the film camera.
const TINT:=Color(.13,1.,.03)
const PALE:=Color(.62,1.,.3)
var g
var rng:=RandomNumberGenerator.new()
var dose:=0.          # speckles on the sensor
var _xray:=0.
var _cracks:=[]       # [place, reach now, reach wanted, age since it last grew, pulses]
var _bursts:=[]       # [place, radius, age, life, seed]
var _walls:=[]        # [place, radius, age, life, height]
var _box:=BoxMesh.new()
var _look:=ShaderMaterial.new()
var _pane:=ColorRect.new()
var _copy:=BackBufferCopy.new()

func setup(game):
	g=game
	var layer:=CanvasLayer.new()
	layer.layer=0
	add_child(layer)
	_copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(_copy)
	_look.shader=preload("res://shaders/gamma_sensor.gdshader")
	_pane.material=_look
	_pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pane.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(_pane)
	clear()

func clear():
	for list in [_cracks,_bursts,_walls]:list.clear()
	dose=0.
	_xray=0.
	_copy.hide()
	_pane.hide()

## The street splits further. One net of cracks grows from every place.
func crack(at:Vector3,reach:float):
	for c in _cracks:
		if c[0].distance_to(at)<2.5:
			c[2]=maxf(c[2],reach)
			c[3]=0.
			c[4].append(0.)
			return
	if _cracks.size()>=3:_cracks.pop_front()
	_cracks.append([at,0.,reach,0.,[0.]])

## A pulse runs out along the cracks there are.
func beat():
	for c in _cracks:
		c[3]=0.
		c[4].append(0.)

func burst(at:Vector3,radius:float,life:float):
	if _bursts.size()>=3:_bursts.pop_front()
	_bursts.append([at,radius,0.,life,rng.randf()*40.])
	g.fx.light(at,6.,minf(32.,radius*3.),TINT)
	g.fx.pulse=1.
	for i in int(30+radius*8.):
		var way:=Vector3(rng.randfn(0.,1.),rng.randfn(.35,.9),rng.randfn(0.,1.)).normalized()
		g.fx.mote(at+way*radius*.3,way*radius*rng.randf_range(1.6,5.),rng.randf_range(.05,.2),rng.randf_range(.3,1.1),TINT.lerp(PALE,rng.randf()),7.)

func wall(at:Vector3,radius:float,life:float,height:float):
	if _walls.size()>=4:_walls.pop_front()
	_walls.append([at,radius,0.,life,height])

func xray():_xray=1.

## Vapour that boils off him.
func fume(at:Vector3,size:float,much:float,dt:float):
	if rng.randf()<dt*20.*much:
		var side:=Vector3(rng.randfn(0.,.5),rng.randf_range(-.6,.8),rng.randfn(0.,.4))*size
		g.fx.puff(at+side,Vector3(side.x*.5,rng.randf_range(1.2,3.),side.z*.5),size*rng.randf_range(.25,.5),rng.randf_range(.7,1.5),Color(.1,.34,.05),.2*much)

func tick(dt:float):
	var fx=g.fx
	for i in range(_cracks.size()-1,-1,-1):
		var c:Array=_cracks[i]
		c[1]=lerpf(c[1],c[2],1.-exp(-dt*7.))
		c[3]+=dt
		var heat:=lerpf(1.,.3,smoothstep(0.,1.6,c[3]))*(1.-smoothstep(3.,6.,c[3]))
		for k in range(c[4].size()-1,-1,-1):
			c[4][k]+=dt*(7.+c[2]*1.5)
			if c[4][k]>c[2]*1.3:c[4].remove_at(k)
		if heat<=0.:
			_cracks.remove_at(i)
			continue
		if fx.blind:continue
		var o:MeshInstance3D=fx._piece("gamma crack%d"%i,_box,preload("res://shaders/gamma_crack.gdshader"),TINT,heat)
		o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(c[2]*2.3,.9,c[2]*2.3)),c[0])
		o.material_override.set_shader_parameter("reach",c[1])
		o.material_override.set_shader_parameter("beat",c[4][-1] if c[4] else 1e3)
		o.material_override.set_shader_parameter("seed",float(int(c[0].x*7.+c[0].z*3.)%40))
	_age(_bursts,dt)
	for i in _bursts.size():
		var b:Array=_bursts[i]
		if fx.blind:break
		var o:MeshInstance3D=fx._piece("gamma burst%d"%i,fx.fine,preload("res://shaders/gamma_burst.gdshader"),TINT,1.)
		o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*b[1]*2.),b[0])
		o.material_override.set_shader_parameter("age",b[2]/b[3])
		o.material_override.set_shader_parameter("seed",b[4])
		o.material_override.set_shader_parameter("steps",[12,16,22,28][fx.quality])
	_age(_walls,dt)
	for i in _walls.size():
		var w:Array=_walls[i]
		if fx.blind:break
		var u:float=w[2]/w[3]
		var r:float=w[1]*(1.-pow(1.-u,2.4))+.4
		var o:MeshInstance3D=fx._piece("gamma wall%d"%i,fx.tube,preload("res://shaders/gamma_wall.gdshader"),TINT,pow(1.-u,1.3))
		o.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(r,w[4],r)),w[0]+Vector3.UP*w[4]*.5)
	_xray=move_toward(_xray,0.,dt*6.)
	dose=move_toward(dose,0.,dt*.5)
	_pane.visible=(dose>.01 or _xray>.01) and !fx.blind
	_copy.visible=_pane.visible
	_look.set_shader_parameter("dose",dose)
	_look.set_shader_parameter("xray",_xray)

func _age(list:Array,dt:float):
	for i in range(list.size()-1,-1,-1):
		list[i][2]+=dt
		if list[i][2]>=list[i][3]:list.remove_at(i)

## One of each, for the loading screen.
func warm(at:Vector3):
	crack(at,1.);burst(at,1.,1.);wall(at,1.,1.,1.)
	dose=1.
	tick(.1)
