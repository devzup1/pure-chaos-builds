extends MultiMeshInstance3D
## One persistent draw batch per wreck. Only moving stones need transform
## updates. Scrubbing the same clock backwards also drives time reversal.
class Stone:
	var rest:Transform3D
	var travel:Vector3
	var start:float
	var duration:float
	var arc:float
	var roll:float
	var depth:float

var _stones:Array[Stone]=[]
var time:=-1.
var impact:=0.
var finish:=0.

# The same fractured prism can be scaled to a snapped girder or a slab.
# Worn upper edges catch the light. Dark lower faces bed into the pile.
static func make_mesh() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim:=[Vector3(-.5,0,-.31),Vector3(-.3,0,-.5),Vector3(.38,0,-.46),Vector3(.5,0,-.16),Vector3(.42,0,.5),Vector3(-.17,0,.45),Vector3(-.46,0,.24)]
	for i in rim.size():
		var a:Vector3=rim[i]
		var b:Vector3=rim[(i+1)%rim.size()]
		var low_a:=a-Vector3.UP*.5
		var low_b:=b-Vector3.UP*.5
		var mid_a:=a+Vector3.UP*(.24 if i%3==0 else .37)
		var mid_b:=b+Vector3.UP*(.24 if (i+1)%rim.size()%3==0 else .37)
		var high_a:=a*.9+Vector3.UP*.5
		var high_b:=b*.9+Vector3.UP*.5
		_face(st,Vector3.UP*.5,high_a,high_b)
		_face(st,high_a,mid_a,mid_b)
		_face(st,mid_b,high_b,high_a)
		_face(st,mid_a,low_a,low_b)
		_face(st,low_b,mid_b,mid_a)
		_face(st,Vector3.DOWN*.5,low_b,low_a)
	return st.commit()

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3):
	st.set_normal((c-a).cross(b-a).normalized())
	for p:Vector3 in [a,b,c]:
		st.set_color(Color.WHITE*(.79+p.y*.42))
		st.add_vertex(p)

func build(g:Object,mesh:Mesh,mat:Material,lean:Vector3,roof:float):
	var center:Vector2=g.rect.get_center()
	position=Vector3(center.x,0.,center.y)
	var span:Vector2=g.rect.size
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([center,span,roof])
	impact=sqrt(roof/6.5)
	var nx:=clampi(roundi(span.x/4.4),3,9)
	var nz:=clampi(roundi(span.y/4.4),3,9)
	var base:=nx*nz
	var count:=base+clampi(roundi(span.x*span.y*.245),85,264)
	var wall:Color=g.shells[0].piece.tone
	var layer:=int(g.shells[0].piece.attrib.a)/8
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=count
	# Keep culling local and independent of the position of a moving stone.
	mm.custom_aabb=AABB(Vector3(-span.x*.5-9.,-5.,-span.y*.5-9.),Vector3(span.x+18.,14.,span.y+18.))
	material_override=mat
	multimesh=mm
	for i in count:
		var stone:=Stone.new()
		var bed:=i<base
		var steel:=not bed and i%9==0
		var chips:=not bed and not steel and i%5<2
		var remnant:=not bed and not steel and not chips and i%7==0
		var u:=Vector2(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))
		if bed:
			u=Vector2((i%nx+rng.randf_range(.36,.64))/nx,(i/nx+rng.randf_range(.36,.64))/nz)*2.-Vector2.ONE
		elif remnant:
			u*=.92/maxf(.01,maxf(absf(u.x),absf(u.y)))
		elif chips:
			u*=1.16
		var flat:=u*span*.5
		var out:=Vector3(u.x,0.,u.y).normalized()
		var rim:=maxf(absf(u.x),absf(u.y))
		var mound:=(.22+minf(1.18,.59+roof*.007)*(1.-smoothstep(.08,1.06,rim)))*rng.randf_range(.78,1.12)
		var size:Vector3
		var rest_y:float
		var yaw:=rng.randf()*TAU
		var angle:=.38
		if bed:
			size=Vector3(span.x/nx*1.39,mound+.5,span.y/nz*1.39)
			rest_y=mound-size.y*.5
			yaw=rng.randf_range(-.33,.33)
			angle=.095
		else:
			if steel:
				size=Vector3(rng.randf_range(4.8,8.2),.31,.33)
				angle=.42
			elif remnant:
				size=Vector3(rng.randf_range(2.6,5.2),rng.randf_range(1.4,2.5),.45)
				yaw=(PI*.5 if absf(u.x)>absf(u.y) else 0.)+rng.randf_range(-.18,.18)
				angle=.6
			elif chips:
				size=Vector3(rng.randf_range(.42,1.55),rng.randf_range(.26,.58),rng.randf_range(.4,1.3))
			else:
				size=Vector3(rng.randf_range(2.1,5.1),rng.randf_range(.38,.89),rng.randf_range(1.1,3.25))
			rest_y=maxf(.055,mound*(1.-smoothstep(.86,1.03,rim))-.11+size.y*.4)
			if remnant:rest_y=size.y*.22
			elif steel:rest_y+=.19
		var rot:=Basis.from_euler(Vector3(rng.randf_range(-angle,angle),yaw,rng.randf_range(-angle,angle)))
		stone.rest=Transform3D(rot.scaled_local(size),Vector3(flat.x,rest_y,flat.y))
		stone.travel=(out+lean*.29)*rng.randf_range(.6,1.8 if bed else 3.9)
		var bias:=clampf(.5-.35*out.dot(lean),.1,.9)
		if bed:
			stone.start=.08+bias*.34+rng.randf_range(0.,.21)
			stone.duration=rng.randf_range(.48,.78)
			stone.roll=rng.randf_range(-.09,.09)
			stone.arc=0.
		else:
			var wave:=rng.randf()
			# Pressure along the walls first, then roof plates on the stack.
			stone.start=lerpf(.19+bias*.31,impact-.19,wave)
			stone.duration=rng.randf_range(.49,.82)
			stone.roll=rng.randf_range(-.61,.61)
			stone.arc=rng.randf_range(.28,.96) if not chips else rng.randf_range(.8,1.64)
		var b:=stone.rest.basis.rotated(Vector3.FORWARD,stone.roll)
		stone.depth=rest_y+.5*(absf(b.x.y)+absf(b.y.y)+absf(b.z.y))+.19
		finish=maxf(finish,stone.start+stone.duration+.26)
		_stones.append(stone)
		var tint:=Color(.57,.65,.72)*rng.randf_range(.46,1.08)
		var surface:=10
		if steel:
			surface=0
			tint=Color("59463c").srgb_to_linear() if i%2 else Color("434a51").srgb_to_linear()
		elif bed:
			surface=19 if i%4!=0 else 2
			tint=Color(.49,.48,.47)*rng.randf_range(.6,.95)
		elif remnant or i%4==1:
			surface=layer+1 if layer!=12 else 21
			tint=wall.lerp(tint,.27)
		elif i%3==1:
			surface=19
			tint*=1.24
		elif chips:
			surface=3
		mm.set_instance_color(i,tint)
		mm.set_instance_custom_data(i,Color(0,0,0,surface))
	pose(0.)

func transform_at(i:int,t:float) -> Transform3D:
	var s:=_stones[i]
	var age:=t-s.start
	if age>=s.duration+.26:return s.rest
	var xf:=s.rest
	var u:=clampf(age/s.duration,0.,1.)
	var drag:=(1.-u)*(1.-u)
	xf.origin-=s.travel*drag
	if s.arc==0.:
		xf.origin.y-=s.depth*(1.-smoothstep(0.,1.,u))
	else:
		# Clear the base first, then follow a low arc into a short rebound.
		xf.origin.y+=4.*s.arc*u*(1.-u)-s.depth*(1.-smoothstep(0.,.52,u))
	var bounce:=clampf((age-s.duration)/.26,0.,1.)
	var hop:=bounce*(1.-bounce)*4.
	xf.origin.y+=s.arc*.11*hop
	xf.basis=xf.basis.rotated(Vector3.FORWARD,s.roll*(drag-.11*hop))
	return xf

func pose(t:float):
	t=clampf(t,0.,finish)
	if t==time:return
	var early:=minf(time,t)
	var late:=maxf(time,t)
	for i in _stones.size():
		var s:=_stones[i]
		if time>=0. and (late<s.start or early>s.start+s.duration+.26):continue
		multimesh.set_instance_transform(i,transform_at(i,t))
	time=t

