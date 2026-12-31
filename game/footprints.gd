extends MultiMeshInstance3D
## Prints in the sand of the beaches. The wind fills them in; where the waves reach they are gone after the next one.
const Beach:=preload("res://beach.gd")
const ROOM:=240
const LAST:=45.
const WASHED:=5.
var _next:=0
var _clock:=0.
var _look:=ShaderMaterial.new()

func _init():
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	var sheet:=PlaneMesh.new()
	sheet.size=Vector2.ONE
	multimesh.mesh=sheet
	multimesh.instance_count=ROOM
	for i in ROOM:multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3(0,-90,0)))
	_look.shader=preload("res://shaders/footprint.gdshader")
	material_override=_look
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers=1<<19
	custom_aabb=AABB(Vector3(-420,-4,-420),Vector3(1560,6,840))

func tick(dt:float):
	_clock+=dt
	_look.set_shader_parameter("now",_clock)

## at: under the body. way: where it goes. side: -1 left, 1 right. length of the foot in metres.
func step(at:Vector3,way:Vector3,side:float,length:=.27)->bool:
	way.y=0.
	way=way.normalized() if way.length()>.01 else Vector3.FORWARD
	var right:=way.cross(Vector3.UP)
	var p:=at+right*side*minf(.12,length*.36)
	if Beach.off(p.x,p.z)<=0.:return false
	p.y=Beach.sand(p.x,p.z)
	if p.y<Beach.SEA or absf(at.y-p.y)>.3:return false
	var up:=Beach._normal(p.x,p.z)
	var turn:=Basis(right,up,-way).orthonormalized()*Basis(Vector3.UP,-side*.12)
	multimesh.set_instance_transform(_next,Transform3D(turn.scaled_local(Vector3(length*1.15,1.,length*1.5)),p+up*.006))
	var wet:=p.y<Beach.SEA+.11
	multimesh.set_instance_custom_data(_next,Color(_clock,WASHED if wet else LAST,side,1.))
	_next=(_next+1)%ROOM
	return true
