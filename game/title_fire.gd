extends Node3D
## Title-only effects. Roof and window positions come from the model builder.
## Three depth bands let the closest columns of smoke veil more distant fires.

const FLAME := preload("res://title_fire.gdshader")
const SMOKE := preload("res://title_fire_smoke.gdshader")
const LIGHT := preload("res://title_fire_haze.gdshader")
const EMBER := preload("res://title_fire_sparks.gdshader")

var _materials:Array[ShaderMaterial]=[]
var _rng:=RandomNumberGenerator.new()
var _mesh:=QuadMesh.new()

func set_quality(q:int):
	for mat in _materials:mat.set_shader_parameter("detail",clampi(q,0,3))

func _draw_batch(entries:Array,program:Shader,priority:int):
	if entries.is_empty():return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=_mesh
	mm.instance_count=entries.size()
	for i in entries.size():
		mm.set_instance_transform(i,entries[i][0])
		mm.set_instance_custom_data(i,entries[i][1])
	var mat:=ShaderMaterial.new()
	mat.shader=program
	mat.render_priority=priority
	_materials.append(mat)
	var batch:=MultiMeshInstance3D.new()
	batch.multimesh=mm
	batch.material_override=mat
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	batch.extra_cull_margin=12.
	add_child(batch)

func _plane(p:Vector3,w:float,h:float,info:Color)->Array:
	return [Transform3D(Basis.from_scale(Vector3(w,h,1.)),p),info]

# Keep several prominent, widely spaced smoke columns. Smaller fires feed
# low drifts of smoke. Spacing is measured as an angle from the title camera.
func _prominence(v:Vector4)->float:
	var r:=v.y/-v.z
	# Favour exposed roof edges over intersections hidden behind towers.
	var roof:=1.-smoothstep(.12,.45,absf(r+.076))
	var near:=1.-smoothstep(175.,400.,-v.z)
	return (v.w/-v.z)*(.31+.69*near)*(.16+.84*roof)

func _chimneys(sources:Array[Vector4])->Dictionary:
	var ranked:=sources.duplicate()
	ranked.sort_custom(func(a:Vector4,b:Vector4):return _prominence(a)>_prominence(b))
	var tall:={}
	for v in ranked:
		if v.w<2.1 or v.w/(-v.z)<.014 or v.y/-v.z>.15:continue
		var x:float=v.x/-v.z
		if x<-.57 or x>.55:continue
		var clear:=true
		for other:Vector4 in tall:
			if absf(other.x/-other.z-x)<.118:
				clear=false
				break
		if clear:tall[v]=true
		if tall.size()>=9:break
	return tall

func build(fires:Array[Vector4],quality:int):
	_rng.seed=636944
	_mesh.size=Vector2.ONE
	var sources:Array[Vector4]=[]
	for v in fires:
		if v.w>.05 and v.z< -1. and absf(v.x)< -v.z*.90+v.w*3.:sources.append(v)
	sources.sort_custom(func(a:Vector4,b:Vector4):return a.z<b.z)
	var tall:=_chimneys(sources)
	var bands:=[ [[],[],[],[]], [[],[],[],[]], [[],[],[],[]] ]
	for v in sources:
		var dist:float=-v.z
		var band:Array=bands[0 if dist>150. else (1 if dist>83. else 2)]
		var p:=Vector3(v.x,v.y,v.z+.135)
		var w:=v.w
		var screen:=w/dist
		var seed_:=_rng.randf()
		var intensity:=_rng.randf_range(.76,1.)
		var data:=Color(seed_,intensity,_rng.randf(),clampf((dist-35.)/295.,0.,1.))
		var h:=w*_rng.randf_range(1.35,2.06)
		band[1].append(_plane(p+Vector3.UP*h*.365,w*2.26,h,data))
		band[2].append(_plane(p+Vector3(0.,w*.19,.31),w*4.28,w*3.18,data))
		if screen>.016:
			# A front of independent fires spreads across the opening. Lower,
			# wider jets wrap in front of the ledge and the higher tongues.
			for dir:float in [-1.,1.]:
				var jet:=p+Vector3(w*dir*_rng.randf_range(.21,.44),w*_rng.randf_range(-.044,.066),w*.12)
				var reach:=h*_rng.randf_range(.39,.85)
				band[1].append(_plane(jet+Vector3.UP*reach*.365,w*1.46,reach,Color(_rng.randf(),intensity*.89,_rng.randf(),data.a)))
			for i in clampi(ceili(screen*196.),4,16):
				var radius:=maxf(dist*.0013,w*.023)*_rng.randf_range(.77,1.45)
				band[3].append(_plane(p,radius,radius*_rng.randf_range(1.55,3.85),Color(_rng.randf(),_rng.randf(),_rng.randf(),w*.06)))
		var major:=tall.has(v)
		if major or screen>.019 or (screen>.008 and _rng.randf()<.65):
			# Each volume has an independent buoyancy, turbulence and shear.
			var rise:=clampf(w*_rng.randf_range(9.,13.),dist*.36,dist*.65) if major else minf(dist*.26,w*_rng.randf_range(3.4,5.45))
			var breadth:=maxf(w*2.64,rise*_rng.randf_range(.59,.81))
			var plume:=p+Vector3(breadth*.20,rise*.48,minf(w*.27,1.8))
			band[0].append(_plane(plume,breadth,rise,Color(seed_,1. if major else .0,data.b,data.a)))
	for i in bands.size():
		var band:Array=bands[i]
		var first:=i*4
		_draw_batch(band[0],SMOKE,first)
		_draw_batch(band[1],FLAME,first+1)
		_draw_batch(band[2],LIGHT,first+2)
		_draw_batch(band[3],EMBER,first+3)
	set_quality(quality)
