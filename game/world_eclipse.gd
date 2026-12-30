extends Node3D
## One solar limb and two counter-rotating belts of faceted embers.
## Build the three meshes once. Recasting only relocates this instance.
const LIFE:=7.8
const SUN:=Color(1.,.062,.025)
var remaining:=0.
var radius:=3.5
var corona:=MeshInstance3D.new()
var look:=ShaderMaterial.new()
var belts:Array[MeshInstance3D]=[]
var spark_time:=0.
var clock:=0.
var quality:=-1
var next_light:=0.
var rng:=RandomNumberGenerator.new()

func _ready():
	hide()
	rng.seed=57308
	look.shader=preload("res://world_rift.gdshader")
	var quad=QuadMesh.new()
	quad.size=Vector2(4.48,4.48)
	corona.mesh=quad
	corona.material_override=look
	corona.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corona.extra_cull_margin=4.
	add_child(corona)
	for k in 2:
		var node=MeshInstance3D.new()
		node.mesh=_belt(k)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		belts.append(node)

func _belt(k:int)->Mesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	for i in (85 if k==0 else 49):
		var a=rng.randf()*TAU
		var outward=Vector3(cos(a),0.,sin(a))
		var tangent=outward.cross(Vector3.UP)
		var r=1.32+k*.34+rng.randfn(0.,.15)
		var center=outward*r+Vector3.UP*rng.randfn(0.,.061)
		var scale_=.007+pow(rng.randf(),4.)*.049
		var spine=(tangent+Vector3.UP*rng.randf_range(-.85,.85)).normalized()*scale_*rng.randf_range(1.8,4.2)
		var side=spine.normalized().cross(outward)*scale_
		var face=outward*scale_*.69
		var ring=[side,face,-side,-face,side]
		var tip=Color(1.,.58,.22) if i%4==0 else Color(1.,.052,.018)
		for j in 4:
			for end in [1.,-1.]:
				var edge=Color(.93,.16,.05) if j==0 else (Color(.25,.008,.013) if j==2 else Color(.07,.002,.012))
				st.set_color(tip if end>0 else edge)
				st.add_vertex(center+spine*end)
				st.set_color(edge)
				st.add_vertex(center+ring[j])
				st.set_color(edge.lerp(tip,.43))
				st.add_vertex(center+ring[j+1])
	return st.commit()

func reset():
	remaining=0.
	hide()

func cast(g):
	var src:Vector3=g.magic.mana()
	var eye:Vector3=g.camera.global_position
	var dir:Vector3=g.magic.aim_dir.normalized()
	var reach=clampf(g.magic.sight_reach-1.65,eye.distance_to(src)+2.3,22.)
	var at=eye+dir*reach
	at.y=maxf(4.8,at.y)
	var hit=g.trace(src,at)
	if hit:at=hit.position+hit.normal*1.08
	global_position=at
	radius=clampf(eye.distance_to(at)*.189,1.32,3.8)
	var pole=Vector3.FORWARD if absf(dir.y)>.95 else Vector3.UP
	basis=Basis.looking_at(dir,pole)
	remaining=LIFE
	clock=0.
	next_light=.16
	spark_time=0.
	show()
	_pose(g)
	# Preserve the original knockback, including the momentum reversal.
	for a in g.pop.targets:
		if !a.visible or a.broken or a.world_hold or a==g.magic.grab:continue
		var delta:Vector3=g.magic.mid(a)-at
		if delta.length_squared()>196.:continue
		var sign_x=1. if delta.dot(basis.x)>0. else -1.
		g.pop.impulse(a,basis.x*10.*sign_x+Vector3.UP*14.-a.vel*.82)
	g.fx.light(at,7.,19.,SUN)
	g.fx.wave(at,14.,g.fx.CRIMSON,.74)
	g.fx.burst(at,11.,SUN,0,1.)

func _pose(g):
	if quality!=g.quality:
		quality=g.quality
		look.set_shader_parameter("detail",quality>=2)
	var d=global_position.distance_to(g.camera.global_position)
	var q=smoothstep(0.,.48,clock)*smoothstep(0.,.83,remaining)
	q*=smoothstep(radius*.73,radius*2.12,d)
	var scale_=radius*maxf(.001,q*(1.+.069*sin(clock*9.)*exp(-clock*1.5)))
	corona.scale=Vector3.ONE*scale_
	look.set_shader_parameter("age_s",clock)
	look.set_shader_parameter("strength",q)
	for k in 2:
		var tilt=Basis(Vector3.BACK,.26 if k==0 else -.53)*Basis(Vector3.RIGHT,.22 if k==0 else -.42)
		belts[k].basis=(tilt*Basis(Vector3.UP,clock*(.79 if k==0 else -.48))).scaled(Vector3.ONE*scale_)
		belts[k].visible=(k==0 or g.quality>0) and q>.1
	return q

func advance(g,dt:float):
	remaining=maxf(0.,remaining-dt)
	if remaining<=0.:
		# The dying star goes out with a last flare.
		g.magic.impact(global_position,14.,38.,1.4)
		g.fx.wave(global_position,24.,g.fx.GOLD,1.)
		g.fx.spire(global_position-Vector3.UP*3.,3.,16.,SUN,1.2)
		g.sound.cue("blast",global_position,1.,.66)
		reset()
		return
	clock=LIFE-remaining
	var q=_pose(g)
	next_light-=dt
	if next_light<=0.:
		# Reuse a light from the shared FX pool.
		next_light=.17
		g.fx.light(global_position,2.2*q,4.1*radius,SUN)
	spark_time-=dt
	if spark_time<=0. and q>.14:
		spark_time=.055 if g.quality<2 else .026
		var a=rng.randf()*TAU
		var radial=basis*Vector3(cos(a),sin(a),.08)
		var v=basis*Vector3(-sin(a),cos(a),.04)
		var spot=global_position+radial*radius*q*rng.randf_range(1.01,1.36)
		g.fx.mote(spot,(v+radial*.75)*radius,.135,.86,g.fx.GOLD if rng.randf()<.39 else g.fx.CRIMSON)
