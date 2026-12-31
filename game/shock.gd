extends Node
## Shock fronts that bend the picture as they pass the lens. Force 1 is a hard blast.
var g
const CHAOS:=Color(1.,.16,.26)
var tint:=CHAOS # the light on the edge of a front
var rush:=0.
var crest:=0.                   # 1: fronts with a sharp bright edge that first show clear of their source
var spare:Callable              # gives what the crested fronts pass by: from, to, thickness
var smear:=0.                   # drags the picture outward from the newest front
var fronts:=[]                  # place, age, life, force
var _look:=ShaderMaterial.new()
var _pane:=ColorRect.new()
var _copy:=BackBufferCopy.new() # the view through the water may be drawn first

func setup(game):
	g=game
	var layer:=CanvasLayer.new()
	layer.layer=0
	add_child(layer)
	_copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	_copy.hide()
	layer.add_child(_copy)
	_look.shader=preload("res://shaders/shock.gdshader")
	_pane.material=_look
	_pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pane.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_pane.hide()
	layer.add_child(_pane)

func boom(at:Vector3,force:=1.,life:=.8):
	if fronts.size()>=3:fronts.pop_front()
	fronts.append([at,0.,life,force])

func tick(dt:float,pull:float,way:Vector3):
	rush=pull
	var cam:Camera3D=g.camera
	var size:=cam.get_viewport().get_visible_rect().size
	var sent:=PackedVector4Array()
	sent.resize(3)
	for i in range(fronts.size()-1,-1,-1):
		var f:Array=fronts[i]
		f[1]+=dt
		if f[1]>=f[2]:
			fronts.remove_at(i)
			continue
		var u:float=f[1]/f[2]
		var at:=Vector2(.5,.5)
		if !cam.is_position_behind(f[0]):at=(cam.unproject_position(f[0])/size).clamp(Vector2(-.6,-.6),Vector2(1.6,1.6))
		# From far off the front crosses less of the picture and bends it less.
		var near:=1./(1.+cam.global_position.distance_to(f[0])*.012)
		sent[i]=Vector4(at.x,at.y,(1.-pow(1.-u,2.2))*1.9*near,f[3]*near*pow(1.-u,1.25))
	_pane.visible=!fronts.is_empty() or rush>.01 or smear>.01
	_copy.visible=_pane.visible
	if !_pane.visible:return
	var ahead:=Vector2(.5,.5)
	if way.length_squared()>1. and way.dot(-cam.global_basis.z)>way.length()*.3:
		ahead=(cam.unproject_position(cam.global_position+way.normalized()*90.)/size).clamp(Vector2.ZERO,Vector2.ONE)
	_look.set_shader_parameter("fronts",sent)
	_look.set_shader_parameter("ahead",ahead)
	_look.set_shader_parameter("tint",tint)
	_look.set_shader_parameter("rush",rush)
	_look.set_shader_parameter("crest",crest)
	_look.set_shader_parameter("smear",smear)
	if crest>0.:
		var limbs:=PackedVector4Array()
		var thick:=PackedFloat32Array()
		var tall:float=.5/tan(deg_to_rad(cam.fov)*.5) # metres to picture heights, a metre away
		for p in spare.call():
			var a:Vector2=cam.unproject_position(p[0])/size
			var b:Vector2=cam.unproject_position(p[1])/size
			limbs.append(Vector4(a.x,a.y,b.x,b.y))
			thick.append(p[2]*tall/maxf(.3,-(cam.global_transform.affine_inverse()*((p[0]+p[1])*.5)).z))
		limbs.resize(11)
		thick.resize(11)
		_look.set_shader_parameter("limbs",limbs)
		_look.set_shader_parameter("thick",thick)
	if fronts:_look.set_shader_parameter("source",Vector2(sent[fronts.size()-1].x,sent[fronts.size()-1].y))
	_look.set_shader_parameter("aspect",size.x/size.y)
