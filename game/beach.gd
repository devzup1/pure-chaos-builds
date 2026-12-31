extends RefCounted
## Strips of sand under the quays of both cities, and what lies on them. The sand's height comes from one formula, which
## shaders/shore.gdshaderinc repeats for the water. Rocks over half a metre are solid, the rest is only to look at.
const SEA:=-2.4
const BED:=-24.
const REACH:=86.  # the slope has met the sea bed by here
const ROWS:=[-.3,1.,2.5,4.,6.,8.,10.,12.,14.,16.,18.,20.,23.,26.,30.,35.,41.,48.,56.,65.,75.,86.]

static func off(x:float,z:float)->float:
	var a:=Vector2(maxf(absf(x)-312.,0.),maxf(absf(z)-312.,0.)).length()
	return minf(a,Vector2(maxf(absf(x-870.)-162.,0.),maxf(absf(z)-192.,0.)).length())

static func width(x:float,z:float)->float:
	return 9.+6.*sin(x*.021+1.7)+5.*sin(z*.026+.6)+2.*sin((x-z)*.07)

static func sand(x:float,z:float)->float:
	var d:=off(x,z)
	if d>=REACH:return BED
	var s:=width(x,z)-d
	var out:=maxf(-s,0.)
	return maxf(minf(SEA+s*.1-.0045*out*out,-1.12),BED)

static func _normal(x:float,z:float)->Vector3:
	return Vector3(sand(x-.3,z)-sand(x+.3,z),.6,sand(x,z-.3)-sand(x,z+.3)).normalized()

## Points along the foot of the quay with the way out from each.
static func _path(r:Rect2)->Array:
	var path:=[]
	var c:=r.get_center()
	for i in 4:
		var out:=Vector2.DOWN.rotated(-i*PI*.5)
		var along:=Vector2(out.y,-out.x)
		var deep:float=(r.size.y if i%2==0 else r.size.x)*.5
		var long:float=r.size.x if i%2==0 else r.size.y
		var n:=int(long/6.)
		for k in n+1:path.append([c+out*deep+along*(k/float(n)-.5)*long,out])
		var corner:Vector2=path.back()[0]
		for k in range(1,8):path.append([corner,out.rotated(-k*PI/16.)])
	path.append(path[0])
	return path

static func build(c)->void:
	var look:ShaderMaterial=c._shader("sand")
	for r:Rect2 in [c.HOME,c.ISLE]:
		var path:=_path(r)
		var from:=0
		while from<path.size()-1:
			var upto:=mini(from+22,path.size()-1)
			_strip(c,path,from,upto,look)
			from=upto
	_dress(c)

static func _strip(c,path:Array,from:int,upto:int,look:Material)->void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wide:=ROWS.size()
	for i in range(from,upto+1):
		for d:float in ROWS:
			var p:Vector2=path[i][0]+path[i][1]*d
			st.set_normal(_normal(p.x,p.y))
			st.add_vertex(Vector3(p.x,sand(p.x,p.y)-(.2 if d>80. else 0.),p.y))
	for i in upto-from:
		for k in wide-1:
			var a:=i*wide+k
			for v in [a,a+wide,a+1,a+1,a+wide,a+wide+1]:st.add_index(v)
	var node:=MeshInstance3D.new()
	node.mesh=st.commit()
	node.material_override=look
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers=1<<19
	node.add_to_group("sand")
	c.add_child(node)
	var shape:=PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(shape,{faces=node.mesh.get_faces(),backface_collision=false})
	c._shapes[shape]=shape
	PhysicsServer3D.body_add_shape(c._land,shape)

# ---- what lies about ----

static func _stone(seed_:int)->ArrayMesh:
	var ball:=SphereMesh.new()
	ball.radius=1.
	ball.height=2.
	ball.radial_segments=14
	ball.rings=8
	var rough:=FastNoiseLite.new()
	rough.seed=seed_
	rough.frequency=.75
	var planes:=[]
	var r:=RandomNumberGenerator.new()
	r.seed=seed_
	for i in 9:planes.append(Plane(Vector3(r.randfn(),r.randfn(),r.randfn()).normalized(),r.randf_range(.62,.9)))
	var arrays:=ball.get_mesh_arrays()
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p:=points[i]*(1.+.35*rough.get_noise_3dv(points[i]))
		for cut:Plane in planes: # broken faces
			var over:=cut.distance_to(p)
			if over>0.:p-=cut.normal*over*.9
		points[i]=p
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i:int in arrays[Mesh.ARRAY_INDEX]:st.add_vertex(points[i])
	st.index()
	st.generate_normals()
	return st.commit()

static func _tuft()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r:=RandomNumberGenerator.new()
	r.seed=5
	for i in 16:
		var turn:=Basis(Vector3.UP,r.randf()*TAU)
		var foot:=Vector3(r.randfn(0.,.1),-.03,r.randfn(0.,.1))
		var tall:=r.randf_range(.35,.8)
		var lean:=r.randf_range(.1,.45)
		var last:=[]
		for k in 4:
			var t:=k/3.
			var mid:=foot+turn*Vector3(0.,tall*t*(1.-.25*lean*t),-lean*t*t)
			var side:=turn*Vector3(.02*(1.-t*.95),0.,0.)
			if k>0:
				for v in [[last[0],last[2]],[last[1],last[2]],[mid-side,t],[mid-side,t],[last[1],last[2]],[mid+side,t]]:
					st.set_normal(turn.z)
					st.set_uv(Vector2(0.,v[1]))
					st.add_vertex(v[0])
			last=[mid-side,mid+side,t]
	return st.commit()

static func _shell()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a:=lerpf(-1.25,1.25,i/8.)
		var b:=lerpf(-1.25,1.25,(i+1)/8.)
		for p in [Vector3(0,.1,.9),Vector3(sin(a),.0,-cos(a)*.9+.1),Vector3(sin((a+b)*.5)*.6,.34,-cos((a+b)*.5)*.5+.2),Vector3(sin((a+b)*.5)*.6,.34,-cos((a+b)*.5)*.5+.2),Vector3(sin(a),0.,-cos(a)*.9+.1),Vector3(sin(b),0.,-cos(b)*.9+.1),Vector3(0,.1,.9),Vector3(sin((a+b)*.5)*.6,.34,-cos((a+b)*.5)*.5+.2),Vector3(sin(b),0.,-cos(b)*.9+.1)]:st.add_vertex(p)
	st.generate_normals()
	return st.commit()

static func _star()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a:=Vector2.from_angle(i*TAU/10.)*(1. if i%2==0 else .36)
		var b:=Vector2.from_angle((i+1)*TAU/10.)*(1. if i%2 else .36)
		for p in [Vector3(0,.26,0),Vector3(a.x,.02,a.y),Vector3(b.x,.02,b.y)]:st.add_vertex(p)
	st.generate_normals()
	return st.commit()

static func _log()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring:=func(k:int,j:int)->Vector3:
		var t:=k/7.
		var wide:=(.13-.06*t)*(1.+.14*sin(k*2.3))
		return Vector3(t*2.6-1.3,.09+sin(t*4.)*.09,sin(t*2.6)*.24)+Vector3(0.,cos(j*TAU/7.),sin(j*TAU/7.))*wide
	for k in 7:
		for j in 7:
			for v in [[k,j],[k,j+1],[k+1,j],[k+1,j],[k,j+1],[k+1,j+1]]:st.add_vertex(ring.call(v[0],v[1]))
	for k in [0,7]:
		for j in range(1,6):
			for v:int in ([0,j,j+1] if k==0 else [0,j+1,j]):st.add_vertex(ring.call(k,v))
	st.index()
	st.generate_normals()
	return st.commit()

static func _dress(c)->void:
	var r:=RandomNumberGenerator.new()
	r.seed=2212
	var piles:={} # mesh and cell: transforms, tints, kind and seed
	var meshes:={stone=_stone(3),slab=_stone(8),tuft=_tuft(),shell=_shell(),star=_star(),log=_log()}
	var see:={stone=300.,slab=300.,tuft=95.,shell=32.,star=38.,log=150.}
	var put:=func(what:String,at:Vector3,turn:Basis,tint:Color,kind:float)->void:
		var key:=[what,Vector2i(floori(at.x/80.),floori(at.z/80.))]
		if !piles.has(key):piles[key]=[]
		piles[key].append([Transform3D(turn,at),tint.srgb_to_linear(),Color(kind,r.randf(),0.,0.)])
	var grey:=[Color("8b867d"),Color("77726b"),Color("9a9184"),Color("6b6a69"),Color("a1957f")]
	var spot:=func(near:float,far:float)->Vector3: # near..far: share of the beach from the wall to the water, over 1 is in it
		for _k in 30:
			var land:Rect2=c.HOME if r.randf()<.66 else c.ISLE
			var u:=r.randf()*TAU
			var out:=Vector2.from_angle(u)
			var edge:=out*minf(land.size.x*.5/maxf(absf(out.x),.001),land.size.y*.5/maxf(absf(out.y),.001))
			var p:=land.get_center()+edge
			var way:=Vector2(signf(out.x),0.) if absf(edge.x)>land.size.x*.5-.1 else Vector2(0.,signf(out.y))
			var wide:=width(p.x,p.y)
			if wide<3.:continue
			p+=way*maxf(1.,wide*r.randf_range(near,far))
			if absf(p.y)<16. and p.x>300. and p.x<720.:continue # the bridge lands here
			return Vector3(p.x,sand(p.x,p.y),p.y)
		return Vector3(0.,-99.,0.)
	var rock:=func(at:Vector3,size:float)->void:
		var turn:=Basis.from_euler(Vector3(r.randfn(0.,.3),r.randf()*TAU,r.randfn(0.,.3)))
		var s:=Vector3(r.randf_range(.8,1.3),r.randf_range(.55,.95),r.randf_range(.8,1.2))*size
		at.y=sand(at.x,at.z)+s.y*.18
		put.call("stone" if r.randf()<.5 else "slab",at,turn.scaled_local(s),grey[r.randi()%5].darkened(r.randf()*.18),1.)
		if size>.5:PhysicsServer3D.body_add_shape(c._land,c._shape(Vector3(s.x*1.35,s.y*1.5,s.z*1.35)),Transform3D(turn,at))
	var guests:=_visitors(c,r,spot)
	# groups of rocks: a few big ones, smaller ones and pebbles around them
	for i in 480:
		var at:Vector3=spot.call(.06,1.75)
		if at.y<-90. or guests.any(func(p):return p.distance_to(at)<5.):continue
		var big:=r.randf_range(.3,1.25)*(1. if r.randf()<.8 else 1.6)
		rock.call(at,big)
		for k in r.randi_range(5,12):
			var way:=Vector2.from_angle(r.randf()*TAU)*big*r.randf_range(1.,3.4)
			if off(at.x+way.x,at.z+way.y)<.8:continue
			rock.call(at+Vector3(way.x,0.,way.y),big*r.randf_range(.1,.5))
	for i in 6500: # pebbles, most of them where the waves leave them
		var at:Vector3=spot.call(.05,1.15) if i%4==0 else spot.call(.7,1.04)
		if at.y<-90.:continue
		var s:=r.randf_range(.025,.12)
		put.call("stone",at+Vector3.UP*s*.2,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3(s*1.3,s*.6,s)),grey[r.randi()%5].lightened(r.randf()*.25),1.)
	for i in 1500:
		var at:Vector3=spot.call(.45,1.02)
		if at.y<-90.:continue
		var s:=r.randf_range(.022,.055)
		put.call("shell",at+Vector3.UP*.004,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3.ONE*s),[Color("f1e6d6"),Color("e2b9a0"),Color("d9cbb5"),Color("c99a86")][r.randi()%4],0.)
	for i in 110:
		var at:Vector3=spot.call(.65,1.2)
		if at.y>-90.:put.call("star",at,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3.ONE*r.randf_range(.07,.13)),[Color("c8582f"),Color("b8433a"),Color("d28a4a")][r.randi()%3],0.)
	for i in 70:
		var at:Vector3=spot.call(.25,.85)
		if at.y>-90.:put.call("log",at-Vector3.UP*.03,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3.ONE*r.randf_range(.45,1.25)),[Color("a3917a"),Color("8d7a63"),Color("b5a691")][r.randi()%3],0.)
	for i in 620: # dune grass keeps to the wall
		var at:Vector3=spot.call(.02,.34)
		if at.y<-90.:continue
		for k in r.randi_range(2,6):
			var p:=at+Vector3(r.randfn(0.,.6),0.,r.randfn(0.,.6))
			if off(p.x,p.z)<.35:continue
			p.y=sand(p.x,p.z)
			put.call("tuft",p,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3.ONE*r.randf_range(.55,1.1)),Color("6f7a3c").lerp(Color("9c8f55"),r.randf()),2.)
	var look:ShaderMaterial=c._shader("shore_bits")
	for key in piles:
		var list:Array=piles[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=meshes[key[0]]
		mm.instance_count=list.size()
		for i in list.size():
			mm.set_instance_transform(i,list[i][0])
			mm.set_instance_color(i,list[i][1])
			mm.set_instance_custom_data(i,list[i][2])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=look
		node.visibility_range_end=see[key[0]]+60.
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[0] in ["stone","slab","log","tuft"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.layers=1<<19
		c.add_child(node)

## Shore.quay puts a pier every 52 m along each side.
static func _under_pier(c,at:Vector3)->bool:
	var land:Rect2=c.home_of(at)
	var from:=Vector2(at.x,at.z)-land.get_center()
	var side:bool=absf(from.x)>land.size.x*.5
	var long:float=land.size.y if side else land.size.x
	var along:float=(from.y if side else from.x)+(int(long/52.)-1)*26.
	return absf(fposmod(along+26.,52.)-26.)<5.4

## Umbrellas with towels, near the docks.
static func _visitors(c,r:RandomNumberGenerator,spot:Callable)->Array:
	const CLOTH:=[Color("d8473f"),Color("2f7fb5"),Color("e8b23a"),Color("3f9c80"),Color("e9e3d6")]
	var taken:=[]
	for i in 60:
		if taken.size()>=22:break
		var at:Vector3=spot.call(.25,.6)
		if at.y<-2. or taken.any(func(p):return p.distance_to(at)<14.):continue
		if width(at.x,at.z)<9. or _under_pier(c,at):continue
		taken.append(at)
		var tone:Color=CLOTH[r.randi()%5]
		var turn:=Basis(Vector3.UP,r.randf()*TAU)*Basis(Vector3.RIGHT,.12)
		c._rod(at-Vector3.UP*.2,at+turn*Vector3(0.,2.1,0.),.05,Color("e4ded2"))
		for k in 8:
			var leaf:=turn*Basis(Vector3.UP,k*TAU/8.)*Basis(Vector3.RIGHT,.36)
			c._box(at+turn*Vector3(0.,2.1,0.)+leaf*Vector3(0.,0.,.56),Vector3(.8,.035,1.1),tone if k%2 else CLOTH[4],0.,c.DETAIL,leaf)
		var flat:=Basis(_normal(at.x,at.z).cross(Vector3.BACK).normalized()*-1.,_normal(at.x,at.z),Vector3.BACK).orthonormalized()*Basis(Vector3.UP,r.randf()*TAU)
		for side in [-1.,1.]:
			var p:Vector3=at+flat*Vector3(side*.95,0.,.5)
			p.y=sand(p.x,p.z)+.02
			c._box(p,Vector3(.85,.035,1.8),CLOTH[r.randi()%5],0.,c.DETAIL,flat)
	return taken
