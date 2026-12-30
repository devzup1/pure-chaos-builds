extends Node3D
## Clear, cloudy, rain and thunderstorm. This decides how much cloud, gloom and rain there is; atmosphere.gd
## colours the sky and the light with it, the city shaders get wet, sound.gd plays the recordings.
const NAMES=["Random","Clear","Cloudy","Rain","Thunderstorm"]
#            cloud  gloom  rain
const LOOKS=[[0.,0.,0.],[.82,.16,0.],[.95,.42,.62],[1.,.78,1.]]
const CHANGE=14.       # seconds from one sky to the next
const DROPS=[1400,3200,6500,10000] # by graphics quality
const BOLT=Color(.82,.88,1.)
var g
var kind:=0            # index into LOOKS
var cover:=0.
var gloom:=0.
var rain:=0.
var wet:=0.
var flash:=0.
var left:=0.           # seconds until random weather changes
var next_bolt:=6.
var claps:=[]          # thunder still on its way: [seconds, where from, gain, sound]
var rng:=RandomNumberGenerator.new()
var _choice:=-1
var _due:=0.
var _pulses:=[]        # [seconds, strength]
var _drops:=MeshInstance3D.new()
var _look:=ShaderMaterial.new()
var _roofs:ImageTexture
var roof_map:Image
var _buildings:=[]
var _missing:=PackedByteArray()

func setup(game):
	g=game
	rng.randomize()
	_look.shader=preload("res://shaders/rain.gdshader")
	_look.render_priority=2
	_drops.material_override=_look
	_drops.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.custom_aabb=AABB(-Vector3.ONE*3000.,Vector3.ONE*6000.) # the shader keeps it around the camera
	_drops.layers=1<<19 # left out of the puddle mirror
	_drops.hide()
	add_child(_drops)
	set_quality(g.quality)
	_map_roofs()

func set_quality(q:int):
	var verts:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var seeds:=PackedColorArray()
	var index:=PackedInt32Array()
	var r:=RandomNumberGenerator.new()
	r.seed=41
	for i in DROPS[q]:
		var c:=Color(r.randf(),r.randf(),r.randf(),r.randf())
		for k in 4:
			verts.append(Vector3.ZERO)
			uv.append(Vector2(k&1,k>>1))
			seeds.append(c)
		for k in [0,1,2,2,1,3]:index.append(i*4+k)
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=verts
	a[Mesh.ARRAY_TEX_UV]=uv
	a[Mesh.ARRAY_CUSTOM0]=seeds.to_byte_array().to_float32_array()
	a[Mesh.ARRAY_INDEX]=index
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_drops.mesh=mesh

## Heights of all roofs, a metre to the pixel: what lies below them stays dry.
func _map_roofs():
	var area:Rect2=g.city.LAND
	var first:=roof_map==null
	if first:
		roof_map=Image.create_empty(int(area.size.x),int(area.size.y),false,Image.FORMAT_RF)
		roof_map.fill(Color(-9.,0.,0.)) # open water
		for land:Rect2 in [g.city.HOME,g.city.ISLE]:roof_map.fill_rect(Rect2i(Rect2(land.position-area.position,land.size)),Color(-.2,0.,0.))
		for x in range(312,708): # the bridge keeps the rain off the water below it
			roof_map.fill_rect(Rect2i(x-int(area.position.x),-12-int(area.position.y),1,24),Color(g.city.deck_y(x+.5)-.02,0.,0.))
		for structure in g.city._all:
			if !structure.shells.is_empty():_buildings.append(structure)
		_missing.resize(_buildings.size())
	# A fallen lamp or a smashed storefront has no effect on the roof map.
	# Update only the footprints whose buildings fell or were repaired.
	var changed:=false
	for i in _buildings.size():
		var b=_buildings[i]
		if !first and _missing[i]==int(b.lost):continue
		_missing[i]=int(b.lost)
		changed=true
		for s in b.shells: # each storey block stands on a wider one
			var r:=Rect2(s.box.position.x,s.box.position.z,s.box.size.x,s.box.size.z)
			roof_map.fill_rect(Rect2i(Vector2i((r.position-area.position).round()),Vector2i(r.size.round())),Color(-.2 if b.lost else s.box.end.y,0.,0.))
	if first:
		_roofs=ImageTexture.create_from_image(roof_map)
		RenderingServer.global_shader_parameter_set("roofs",_roofs)
		RenderingServer.global_shader_parameter_set("roofs_area",Vector4(area.position.x,area.position.y,1./area.size.x,1./area.size.y))
	elif changed:_roofs.update(roof_map)

func go(to:int,at_once:=false):
	kind=to
	left=rng.randf_range(100.,240.)
	if !at_once:return
	cover=LOOKS[kind][0]
	gloom=LOOKS[kind][1]
	rain=LOOKS[kind][2]
	wet=1. if rain>0. else 0.
	_apply()

func _apply():
	g.lighting.cover=cover
	g.lighting.gloom=gloom
	g.lighting.rain=rain
	g.city.gloom=gloom
	g.set_hour(g.lighting.hour)

func tick(dt:float):
	var dry:=rain<=0. and wet<=0.
	if g.weather!=_choice: # the first time, and when the player picks another
		var first:=_choice<0
		_choice=g.weather
		if _choice>0:go(_choice-1,first or g.page!="play")
		elif first:go(rng.randi_range(0,3),true)
		else:left=0.
	if _choice==0:
		left-=dt
		if left<=0.:go((kind+rng.randi_range(1,3))%4)
	var want=LOOKS[kind]
	var step:=dt/CHANGE
	var before:=[cover,gloom,rain]
	cover=move_toward(cover,want[0],step)
	gloom=move_toward(gloom,want[1],step*.8)
	# the sky closes before the first drops fall, and it stops raining before it opens
	rain=move_toward(rain,want[2] if cover>.85 else 0.,step*1.6)
	wet=move_toward(wet,1. if rain>.1 else 0.,dt/(16. if rain>.1 else 70.))
	_due-=dt
	if _due<=0. and before!=[cover,gloom,rain]:
		_due=.25
		_apply()
	elif _due<=0. and g.lighting.cover!=cover:_apply()
	RenderingServer.global_shader_parameter_set("wet",wet)
	RenderingServer.global_shader_parameter_set("rain",rain)
	if (rain>0. or wet>0.) and (dry or Engine.get_physics_frames()%30==0):_map_roofs()
	_drops.visible=rain>.01 and g.camera.current and g.camera.global_position.y>g.city.SEA
	if _drops.visible:
		_look.set_shader_parameter("amount",rain)
		var c:Color=g.lighting.env.fog_light_color
		_look.set_shader_parameter("tone",c.lerp(Color(1,1,1)*maxf(.16,c.get_luminance()),.5)*(1.+2.*flash))
	_storm(dt)

func _storm(dt:float):
	if kind==3 and rain>.7 and g.page=="play":
		next_bolt-=dt
		if next_bolt<=0.:
			next_bolt=rng.randf_range(4.,15.)
			strike()
	for i in range(claps.size()-1,-1,-1):
		claps[i][0]-=dt
		if claps[i][0]>0.:continue
		var c=claps.pop_at(i)
		g.sound.cue(c[3],g.camera.global_position+c[1]*6.,c[2],1.)
	var glow:=0.
	for i in range(_pulses.size()-1,-1,-1):
		_pulses[i][0]-=dt
		if _pulses[i][0]<0.:glow+=_pulses[i][1]*exp(_pulses[i][0]*9.)
		if _pulses[i][0]<-.7:_pulses.remove_at(i)
	flash=minf(1.,glow)
	g.lighting.flash=flash

## One bolt. Half of them come down in front of the player.
func strike(at=null):
	var eye:Vector3=g.camera.global_position
	if at==null:
		var turn:float=rng.randf()*TAU
		if rng.randf()<.55:turn=atan2(-g.camera.global_basis.z.x,-g.camera.global_basis.z.z)+rng.randf_range(-.7,.7)
		var d:=rng.randf_range(130.,900.)
		at=eye+Vector3(sin(turn),0.,cos(turn))*d
		at.y=g.city.roof_at(at)
	var far:=Vector2(at.x-eye.x,at.z-eye.z).length()
	var top:Vector3=at+Vector3(rng.randf_range(-60.,60.),340.-at.y,rng.randf_range(-60.,60.))
	var bend:Vector3=at.lerp(top,.55)+Vector3(rng.randf_range(-25.,25.),0.,rng.randf_range(-25.,25.))
	var thick:=.5+far*.0022
	for part in [[top,bend,1.],[bend,at,1.],[bend,bend+Vector3(rng.randf_range(-70.,70.),-rng.randf_range(50.,110.),rng.randf_range(-70.,70.)),.45]]:
		g.fx.lightning(part[0],part[1],thick*part[2],BOLT,.42)
	g.fx.flash(top,190.,BOLT,.8)
	g.fx.flash(at+Vector3.UP*2.,14.,BOLT,1.)
	var near:=1.-smoothstep(120.,1000.,far)
	_pulses=[[0.,.35+.65*near],[rng.randf_range(.09,.16),.25+.4*near]] # two soft beats, not a strobe
	var way:Vector3=(at+Vector3.UP*60.-eye).normalized()
	claps.append([far/340.,way,lerpf(.5,1.,near),"thunderclap" if far<480. else "far_thunder"])
