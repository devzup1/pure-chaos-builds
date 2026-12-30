extends Node3D
## Grass, fallen leaves and litter around the lens. The graphics card places every piece from its own grid cell,
## so nothing is stored for the city and nothing is moved here: the grid just follows the camera.
const TURF:=.34
const SCRAP:=.8
const TURF_REACH:=[0.,10.,16.,25.]
const SCRAP_REACH:=[10.,16.,26.,38.]
var turf:=MultiMeshInstance3D.new()
var scrap:=MultiMeshInstance3D.new()
var parks:Array[Vector3]=[]
var quality:=-1

func build(city:Node3D):
	var plots:=Image.create_empty(22,10,false,Image.FORMAT_L8)
	for p in city.PARKS:
		plots.set_pixel(p.x+5,p.y+5,Color.WHITE)
		parks.append(Vector3(p.x*60+30,0,p.y*60+30))
	var map:=ImageTexture.create_from_image(plots)
	var blades:=SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	blades.set_normal(Vector3.UP)
	for i in 7:
		var a:=i*2.4
		var foot:=Vector3(cos(a),0,sin(a))*(.03+.024*i)
		var wide:=Vector3(cos(a*3.1),0,sin(a*3.1))*.011
		for v in [[foot-wide,0.],[foot+wide,0.],[foot*1.55+Vector3.UP*(1.-.09*(i%4)),1.]]:
			blades.set_uv(Vector2(i/7.,v[1]))
			blades.add_vertex(v[0])
	var sheet:=PlaneMesh.new()
	sheet.size=Vector2.ONE
	sheet.subdivide_depth=1
	for part in [[turf,blades.commit(),"grass"],[scrap,sheet,"litter"]]:
		var node:MultiMeshInstance3D=part[0]
		node.multimesh=MultiMesh.new()
		node.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		node.multimesh.mesh=part[1]
		node.material_override=city._shader(part[2])
		node.material_override.set_shader_parameter("plots",map)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.layers=1<<19 # too small to show in puddles
		add_child(node)

func set_quality(q:int):
	if q==quality:return
	quality=q
	_lay(turf,TURF,TURF_REACH[q])
	_lay(scrap,SCRAP,SCRAP_REACH[q])

func _lay(node:MultiMeshInstance3D,step:float,reach:float):
	var data:=PackedFloat32Array()
	var n:=int(reach/step)
	for x in range(-n,n+1):
		for z in range(-n,n+1):
			if x*x+z*z<=n*n:data.append_array([1,0,0,x*step,0,1,0,0,0,0,1,z*step])
	node.multimesh.instance_count=0 if reach==0. else data.size()/12
	if reach>0.:node.multimesh.buffer=data
	node.custom_aabb=AABB(Vector3(-reach,-.2,-reach),Vector3(reach*2.,.8,reach*2.))
	node.material_override.set_shader_parameter("range",reach)

func tick(eye:Vector3,feet:Vector3):
	var near:=false
	for p in parks:near=near or maxf(absf(p.x-eye.x),absf(p.z-eye.z))<20.+TURF_REACH[quality]
	turf.visible=near and quality>0 and eye.y<TURF_REACH[quality]
	scrap.visible=eye.y<SCRAP_REACH[quality]
	turf.position=Vector3(snappedf(eye.x,TURF),0,snappedf(eye.z,TURF))
	scrap.position=Vector3(snappedf(eye.x,SCRAP),0,snappedf(eye.z,SCRAP))
	turf.material_override.set_shader_parameter("feet",feet)
