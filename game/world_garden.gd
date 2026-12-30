extends Node3D
## Fixed-size buffers. Butterfly wings and flower heads animate on the GPU.
var flocks
var field
var materials:=[]
var age:=0.
var rng:=RandomNumberGenerator.new()
var index:=[0,0]
var expiry:=[0.,0.]
const LIMITS:=[288,304]

func _ready():
	rng.seed=3071
	flocks=_pool(_butterfly(),0)
	field=_pool(_flower(),1)

func _pool(mesh:Mesh,n:int):
	var m=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_custom_data=true
	m.mesh=mesh
	m.instance_count=LIMITS[n]
	m.visible_instance_count=0
	var obj=MultiMeshInstance3D.new()
	obj.multimesh=m
	obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.custom_aabb=AABB(Vector3(-900,-60,-900),Vector3(2500,600,1800))
	var look=ShaderMaterial.new()
	look.shader=preload("res://world_bloom.gdshader")
	look.set_shader_parameter("wings",n==0)
	materials.append(look)
	obj.material_override=look
	add_child(obj)
	return m

func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,base:Color,tip:Color):
	st.set_color(base)
	st.add_vertex(a)
	st.set_color(tip)
	st.add_vertex(b)
	st.add_vertex(c)

func _butterfly():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts=[Vector2(.01,-.065),Vector2(.085,-.187),Vector2(.192,-.21),Vector2(.181,-.109),Vector2(.115,-.016),Vector2(.148,.058),Vector2(.106,.127),Vector2(.096,.079),Vector2(.04,.125),Vector2(0,.065)]
	for s in [-1.,1.]:
		for i in range(1,pts.size()):
			var a=Vector3(pts[i-1].x*s,0.,pts[i-1].y)
			var b=Vector3(pts[i].x*s,0.,pts[i].y)
			var p=Vector3(.014*s,0.,0.)
			_tri(st,p,a*.83,b*.83,Color(.24,.003,.042),Color(1.8,.105,.09) if i<5 else Color(1.5,.39,.22))
			_tri(st,a*.83,a,b,Color(.036,.001,.013),Color(1.,.64,.29) if i in [1,4,8] else Color(.042,.005,.029))
			_tri(st,b,b*.83,a*.83,Color(.042,.005,.029),Color(.036,.001,.013))
		_tri(st,Vector3(0,.005,-.12),Vector3(.012*s,.005,0),Vector3(0,.005,.11),Color.BLACK,Color(.19,.01,.033))
	return st.commit()

func _flower():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem:=Color(.015,.069,.061)
	var heart:=Vector3.UP*.68
	for i in 3:
		var dir=Vector3(cos(i*TAU/3.),0,sin(i*TAU/3.))
		_tri(st,heart,dir*.022,Vector3.ZERO,Color(.36,.29,.064),stem)
		_tri(st,heart*.35,dir*.25+heart*.68,dir*.19+heart*.39,stem,Color(.087,.32,.172))
	for i in 17:
		var a:=float(i)*2.39996
		var dir=Vector3(cos(a),0,sin(a))
		var side=dir.cross(Vector3.UP)
		var size=.081+i*.009
		var crest=heart+dir*size+Vector3.UP*(.21-i*.008)
		var petal:=Color(.92,.01,.048).lerp(Color(2.2,.66,.12),1.-i/17.)
		var edge=side*size*.73
		_tri(st,heart,crest-edge,crest+edge,Color(.21,.003,.047),petal)
		_tri(st,crest+dir*.063+Vector3.UP*.036,crest+edge,crest-edge,Color(1.95,.13,.17),petal)
	return st.commit()

func bloom(p:Vector3,car:bool,count:int):
	var n=0 if car else 1
	var mm=flocks if car else field
	for i in count:
		var slot=index[n]%LIMITS[n]
		index[n]+=1
		var a=rng.randf()*TAU
		var tilt=Vector3(rng.randf_range(-.62,.62) if car else .0,a,rng.randf_range(-.67,.67) if car else .0)
		var scale_=rng.randf_range(.81,1.74)
		var xf=Basis.from_euler(tilt).scaled(Vector3.ONE*scale_)
		var start=p+Vector3(sin(a),0.,cos(a))*rng.randf_range(.04,1.32 if car else .98)
		if car:start.y+=rng.randf_range(-.42,.57)
		mm.set_instance_transform(slot,Transform3D(xf,start))
		var life=rng.randf_range(2.65,5.1) if car else rng.randf_range(8.1,12.)
		var begin=age+rng.randf_range(.0,.32)
		mm.set_instance_custom_data(slot,Color(begin,a,rng.randf(),life))
		mm.visible_instance_count=mini(index[n],LIMITS[n])
		expiry[n]=maxf(expiry[n],begin+life)

func step(dt:float,fx):
	age+=dt
	for i in 2:
		var mm=flocks if i==0 else field
		if mm.visible_instance_count==0:continue
		if age>expiry[i]:
			index[i]=0
			mm.visible_instance_count=0
		else:materials[i].set_shader_parameter("age_s",age)

func reset():
	for pool in [field,flocks]:pool.visible_instance_count=0
	index=[0,0]
