extends RefCounted
## Everything between the two cities: quays and piers, the sea bed, and the suspension bridge.
const City := preload("res://city.gd")
const PAINTED := Color("9c3a2e")
const TOWERS := [411.,609.]
const PEAK := 61.0     # tower height
const SAG := 17.5      # lowest point of the main cable
const HALF := 12.0     # half the width of the deck

## Promenade, quay wall, parapet and piers round one island. The parapet opens where the bridge lands.
static func quay(c,r:Rect2) -> void:
	c._owner = null
	var mid := Vector3(r.get_center().x,0,r.get_center().y)
	for i in 4:
		var rot := Basis(Vector3.UP,i*PI*0.5)
		var out : float = (r.size.x if i%2 else r.size.y)*.5
		var long : float = r.size.y if i%2 else r.size.x
		var edge := mid+rot.z*out
		var gate : bool = absf(edge.x-312.)<1. or absf(edge.x-708.)<1.
		var parts := [[-long*.5,long*.5]]
		if gate:
			parts = [[-long*.5,-HALF],[HALF,long*.5]]
		for p in parts:
			var at : Vector3 = edge+rot.x*(p[0]+p[1])*.5
			var wide : float = p[1]-p[0]
			c._box(at-rot.z*2.4-Vector3.UP*.5,Vector3(wide-(4.8 if not gate else 0.),1.0,4.8),Color("e8e2d8"),0,City.EDGE,rot,3)
			PhysicsServer3D.body_add_shape(c._land,c._shape(Vector3(wide,1,5)),Transform3D(rot,at-rot.z*2.3-Vector3.UP*.5))
			c._box(at-rot.z*.1+Vector3.UP*0.42,Vector3(wide,0.84,0.5),Color("d6d1c6"),0,City.EDGE,rot,9)
			PhysicsServer3D.body_add_shape(c._land,c._shape(Vector3(wide,1.44,.6)),Transform3D(rot,at-rot.z*.1+Vector3.UP*.22))
			c._box(at-rot.z*.1+Vector3.UP*0.89,Vector3(wide+.2,0.1,0.66),Color("8b9196"),0,City.EDGE,rot)
		c._box(edge-rot.z*.4-Vector3.UP*1.9,Vector3(long-.8,3.2,1.2),Color("8f8c86"),0,City.EDGE,rot,9)
		var piers := int(long/52.)
		for n in piers:
			var along := (n-(piers-1)*.5)*52
			if gate and absf(along)<18.:
				continue
			var p := edge+rot.x*along+rot.z*10.6-Vector3.UP*1.05
			c._box(p,Vector3(6.6,0.5,21.),Color("b09a80"),0,City.EDGE,rot,13)
			PhysicsServer3D.body_add_shape(c._land,c._shape(Vector3(6.6,.5,21.)),Transform3D(rot,p))
			for j : int in [-1,1]:
				c._box(p+rot.x*j*3.45+rot.z*9,Vector3(0.45,3.5,0.45),Color("5a4838"),0,City.EDGE,rot)
				c._box(p+rot.x*j*3.45+rot.z*9+Vector3.UP*1.85,Vector3(0.36,0.26,0.36),Color("ffc783"),1.8,City.EDGE,rot)
				for k in 3:
					c.piles.append(p+rot.x*j*2.9+rot.z*(k*8.6-8.6))

## Sand, rocks, the feet of both islands and every pile, in one mesh that the puddle mirror leaves out.
static func bed(c) -> void:
	var st := SurfaceTool.new()
	var add := func(mesh:PrimitiveMesh,at:Vector3,rot:=Basis.IDENTITY) -> void:
		st.append_from(mesh,0,Transform3D(rot,at))
	var box := func(size:Vector3) -> BoxMesh:
		var m := BoxMesh.new()
		m.size = size
		return m
	var sand := PlaneMesh.new()
	sand.size = Vector2(3400,2600)
	add.call(sand,Vector3(360,c.BED,0))
	var deep : float = -3.4-c.BED
	for r : Rect2 in [c.HOME,c.ISLE]:
		add.call(box.call(Vector3(r.size.x-.4,deep,r.size.y-.4)),Vector3(r.get_center().x,c.BED+deep*.5,r.get_center().y))
	var post := CylinderMesh.new()
	post.top_radius = .24
	post.bottom_radius = .3
	post.height = -1.2-c.BED
	post.radial_segments = 7
	post.rings = 0
	for p : Vector3 in c.piles:
		add.call(post,Vector3(p.x,c.BED+post.height*.5,p.z))
	for x : float in TOWERS:
		add.call(box.call(Vector3(12,-2.9-c.BED,36)),Vector3(x,(c.BED-2.9)*.5,0))
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in 420:
		var land : Rect2 = c.HOME if i%3 else c.ISLE
		var way := Vector2.from_angle(r.randf()*TAU)
		var from := land.get_center()+way*(land.size.length()*.5+r.randf_range(-30.,130.))
		if c.inland(from.x,from.y)>-3.:
			continue
		var rock := SphereMesh.new()
		rock.radial_segments = 7
		rock.rings = 4
		rock.radius = 1.
		rock.height = 2.
		st.append_from(rock,0,Transform3D(Basis.from_euler(Vector3(r.randf()*.6,r.randf()*TAU,r.randf()*.6)).scaled_local(Vector3(r.randf_range(.6,3.4),r.randf_range(.5,2.6),r.randf_range(.6,3.4))),Vector3(from.x,City.Beach.sand(from.x,from.y)+.1,from.y)))
	var node := MeshInstance3D.new()
	node.name = "Bed"
	node.mesh = st.commit()
	node.material_override = c._shader("bed")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1<<19
	c.add_child(node)
	PhysicsServer3D.body_add_shape(c._land,c._shape(Vector3(3400,4,2600)),Transform3D(Basis.IDENTITY,Vector3(360,c.BED-2.,0)))

static func _cable(x:float) -> float:
	if x<TOWERS[0]:
		return lerpf(1.6,PEAK,pow((x-318.)/(TOWERS[0]-318.),1.25))
	if x>TOWERS[1]:
		return lerpf(1.6,PEAK,pow((702.-x)/(702.-TOWERS[1]),1.25))
	var t : float = (x-510.)/(TOWERS[1]-510.)
	return lerpf(SAG,PEAK,t*t)

static func bridge(c) -> void:
	c._owner = null
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := func(at:Vector3,size:Vector3,rot:=Basis.IDENTITY,tone:=PAINTED,kind:=City.EDGE,far:=true) -> void:
		c._push(kind,at,size,tone,Color(0,0,0,0),rot,far)
	var solid := func(at:Vector3,size:Vector3,rot:=Basis.IDENTITY) -> void:
		PhysicsServer3D.body_add_shape(c._land,c._shape(size),Transform3D(rot,at))
	const STEP := 6.35
	const FROM := 306.8
	for k in 64:
		var x0 := FROM+k*STEP
		var x1 := x0+STEP
		var a := Vector3(x0,c.deck_y(x0),0)
		var b := Vector3(x1,c.deck_y(x1),0)
		var way := (b-a).normalized()
		var rot := Basis(way,way.cross(Vector3.FORWARD)*-1.,Vector3.BACK)
		rot.y = rot.z.cross(rot.x)
		var mid := (a+b)*.5
		var long := a.distance_to(b)
		for v in [[a,-1],[b,-1],[b,1],[a,-1],[b,1],[a,1]]:
			road.set_normal(rot.y)
			road.add_vertex(v[0]+Vector3.BACK*7.*v[1])
		var shut := x0>311. and x1<709.
		# the slab under the road, the walkways on both sides and the girders that carry them
		steel.call(mid-rot.y*.52,Vector3(long+.02,1.,23.6),rot,Color("6f7277"))
		solid.call(mid-rot.y*.5,Vector3(long+.05,1.,24.),rot)
		for s : int in [-1,1]:
			var side := mid+Vector3.BACK*s*9.4
			c._push(City.EDGE,side+rot.y*.02,Vector3(long+.01,.26,4.8),Color("cfc9bf"),Color(0,0,0,4),rot,true)
			solid.call(side+rot.y*.05,Vector3(long+.05,.2,4.8),rot)
			if not shut:
				continue
			var rim := mid+Vector3.BACK*s*11.8
			steel.call(rim-rot.y*1.1,Vector3(long+.02,2.6,.5),rot)
			steel.call(rim+rot.y*1.24,Vector3(long+.02,.12,.16),rot)
			steel.call(rim+rot.y*.72,Vector3(long+.02,.06,.08),rot,PAINTED,City.DETAIL,false)
			solid.call(rim+rot.y*.7,Vector3(long+.05,1.2,.3),rot)
			for q in 3:
				steel.call(rim+way*((q+.5)/3.-.5)*long+Vector3.UP*.68,Vector3(.1,1.1,.12),Basis.IDENTITY,PAINTED,City.DETAIL,false)
			if k%2==0:
				# cross-bracing between the girders
				steel.call(mid-rot.y*1.9+Vector3.BACK*s*5.9,Vector3(.35,.35,12.6),rot*Basis(Vector3.UP,s*(.45 if k%4 else -.45)),PAINTED,City.EDGE,false)
	var x := 330.
	while x<=690.:
		for s : int in [-1,1]:
			var foot := Vector3(x,c.deck_y(x)+.1,s*11.8)
			var up := _cable(x)-foot.y
			if up>1.5 and absf(x-TOWERS[0])>4. and absf(x-TOWERS[1])>4.:
				steel.call(foot+Vector3.UP*up*.5,Vector3(.13,up,.13),Basis.IDENTITY,Color("7d3328"),City.POLE,false)
		x += 7.5
	for s : int in [-1,1]:
		var last := Vector3(318.,1.6,s*11.8)
		for k in range(1,65):
			var at := Vector3(318.+k*6.,0,s*11.8)
			at.y = _cable(at.x)
			steel.call((last+at)*.5,Vector3(.62,last.distance_to(at)+.12,.62),Basis(Quaternion(Vector3.UP,(at-last).normalized())),PAINTED,City.BARREL)
			last = at
		for end : float in [318.,702.]:
			c._push(City.EDGE,Vector3(end,.7,s*12.9),Vector3(9.,3.6,3.2),Color("c9c3b8"),Color(0,0,0,10),Basis.IDENTITY,true)
			solid.call(Vector3(end,.7,s*12.9),Vector3(9.,3.6,3.2))
	for t : float in TOWERS:
		var deck : float = c.deck_y(t)
		c._push(City.EDGE,Vector3(t,-1.2,0),Vector3(13,3.6,37),Color("b9b3a8"),Color(0,0,0,10),Basis.IDENTITY,true)
		solid.call(Vector3(t,-11.7,0),Vector3(13,24.6,37))
		for s : int in [-1,1]:
			var z := s*14.4
			for part in [[.5,20.,5.2,3.4],[20.,44.,4.4,3.],[44.,PEAK+1.2,3.7,2.6]]:
				var size := Vector3(part[2],part[1]-part[0],part[3])
				var at := Vector3(t,(part[0]+part[1])*.5,z)
				steel.call(at,size)
				solid.call(at,size)
				steel.call(at,Vector3(size.x*.45,size.y-1.4,size.z+.3),Basis.IDENTITY,PAINTED.darkened(.25))
				steel.call(Vector3(t,part[1],z),Vector3(size.x+.5,.6,size.z+.5))
			steel.call(Vector3(t,PEAK+2.4,z),Vector3(1.6,2.,1.6))
			c._push(City.EDGE,Vector3(t,PEAK+3.8,z),Vector3(.7,.8,.7),Color("ff3a22"),Color(5.,0,0,0),Basis.IDENTITY,true)
		for y : float in [deck-2.6,34.,46.,PEAK-1.6]:
			var tall := 3.2 if y>PEAK-3. else 2.2
			steel.call(Vector3(t,y,0),Vector3(2.6,tall,27.))
			solid.call(Vector3(t,y,0),Vector3(2.6,tall,27.))
			if y>30. and y<PEAK-3.:
				# the crossed braces above the traffic
				for s : int in [-1,1]:
					var tip := 46. if y<40. else PEAK-3.
					var d := Vector3(0,tip-y,s*25.6)
					steel.call(Vector3(t,(y+tip)*.5,0),Vector3(1.1,d.length(),1.),Basis(Quaternion(Vector3.UP,d.normalized())))
	road.index()
	var node := MeshInstance3D.new()
	node.name = "Deck"
	node.mesh = road.commit()
	node.material_override = c._shader("road")
	node.material_override.set_shader_parameter("bridge",true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(node)
	for k in 13:
		var lx := 330.+k*30.
		for s : int in [-1,1]:
			c.kit.place("lamp",Vector3(lx,c.deck_y(lx)+.14,s*8.),PI if s>0 else 0.,Color(1,1,1,0),1.62)
