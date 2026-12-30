extends CompositorEffect
## Hardware ray tracing for the main view, off by default: sky light that knows what stands in its way,
## light bounced off sunlit walls and off spells, and buildings and cars mirrored in glass.
## The city is nearly all boxes held in MultiMeshes. Each of those becomes one block of ray geometry,
## built on the GPU and rebuilt only when its boxes move, so broken and falling buildings stay right.
const THING_LIMIT=4096  # instances in the ray scene
const LAMPS=12
const SWEEP=6000        # boxes compared with the last known state each frame: all of them five times a second
const LIMBS=[["pelvis","neck_01",.3,.2],["neck_01","head",.16,.18],["upperarm_l","lowerarm_l",.09,.09],["upperarm_r","lowerarm_r",.09,.09],
	["lowerarm_l","hand_l",.07,.07],["lowerarm_r","hand_r",.07,.07],["thigh_l","calf_l",.14,.15],["thigh_r","calf_r",.14,.15],["calf_l","foot_l",.1,.11],["calf_r","foot_r",.1,.11]]

## A MultiMesh of boxes.
class Block:
	var node:MultiMeshInstance3D
	var count:int
	var known:PackedFloat32Array # what the ray scene holds
	var fresh:PackedFloat32Array # waiting to be sent
	var boxes:RID
	var corners:RID
	var blas:RID
	var thing:RDAccelerationStructureInstance
	var built:=0             # frame of its last new buffers, 0 = none yet

## A model that appears whole: a car, a tree, a round tower.
class Model:
	var points:RID
	var blas:RID
	var address:int

## A MultiMesh of such models. Its instances stay in the scene until it is written again.
class Group:
	var node:MultiMeshInstance3D
	var mask:int
	var tone:Color
	var known:PackedFloat32Array
	var count:=-1
	var things:Array[RDAccelerationStructureInstance]=[]

var g:Node
var fault:=""              # why it cannot run, for the settings page and the log
var _rd:RenderingDevice
var _shader:={}            # version name: [shader, pipeline]
var _pipeline:RID         # the tracing step
var _hits:RID
var _hit_range:=0
var _blocks:={}            # node: Block
var _order:Array[Block]=[]
var _next:=0
var _models:={}            # mesh: Model
var _car_models:Array[Model]=[]
const PERSON_PROXY=Transform3D(Basis(Vector3(.42,0,0),Vector3(0,1.7,0),Vector3(0,0,.28)),Vector3(0,.87,0))
const PERSON_TONE=Color(.12,.11,.12)
var _groups:={}            # node: Group
var _ground:Array[RDAccelerationStructureInstance]=[]
var _cube:RID
var _cube_blas:RID
var _tlas:RID
var _table:RID
var _view:RID
var _smooth:RID
var _nearest:RID
var _sky:RID
var _ambient:RID
var _things:Array[RDAccelerationStructureInstance]=[]
var _pool:Array[RDAccelerationStructureInstance]=[] # cars, people and limbs, set anew each frame
var _pool_tones:=PackedColorArray()
var _table_changed:=false
var _used:=0
var _rows:PackedByteArray  # the table the shader reads: what each instance is made of
var _free:PackedInt32Array # its unused rows
var _wait:=0
var _frame:=0
var _old_clip:=Projection.IDENTITY
var _guide:RID
var _surface:PackedVector4Array
var _sky_key:=[]
var _sky_wait:=0
var _maps:Array=[]
var _stood:=-1   # the update that the standing things are from, or -1 if one of them is gone
var _solid:=0    # how many of _things and of _pool they take
var _crowd:=0
var _turns:=0
var cost:={blocks=0,rebuilt=0,things=0}

func setup(game:Node):
	g=game
	enabled=false
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_OPAQUE
	needs_motion_vectors=true
	needs_normal_roughness=true
	needs_separate_specular=true
	_rd=RenderingServer.get_rendering_device()
	if _rd==null:fault="no Vulkan or Direct3D device"
	elif !_rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE) or !_rd.has_feature(RenderingDevice.SUPPORTS_BUFFER_DEVICE_ADDRESS):fault="the graphics card or driver has no Vulkan ray tracing"
	if fault:return
	var list:=Compositor.new()
	list.compositor_effects=[self]
	g.camera.compositor=list
	RenderingServer.frame_pre_draw.connect(_watch)
	g.tree_exiting.connect(switch.bind(false))

func working()->bool:
	return fault==""

func switch(on:bool):
	on=on and working()
	if on==enabled:return
	enabled=on
	if on:
		if _surface.is_empty():_average_surfaces()
		_sky_key=[]
		_wait=0
	else:RenderingServer.call_on_render_thread(_free_all)

# ---- main thread: what is where ----

func _watch():
	if !enabled or !is_instance_valid(g):return
	_wait-=1
	if _wait<0:
		_wait=30
		_scan()
	_compare()
	_look_at_sky()

func _name(mat:Material)->String:
	return mat.shader.resource_path.get_file().get_basename() if mat is ShaderMaterial and mat.shader else ""

## New rooms, broken storeys and props appear as new nodes. Twice a second is soon enough to notice.
func _scan():
	var alive:={}
	for node:MultiMeshInstance3D in g.city.find_children("*","MultiMeshInstance3D",true,false):
		if !node.multimesh or !node.multimesh.mesh:continue
		var mesh:Mesh=node.multimesh.mesh
		match _name(node.material_override):
			"trim","facade","sign":
				if mesh is CylinderMesh and mesh.radial_segments>12:_group(node,1,Color(.45,.44,.43))
				elif !_blocks.has(node): # thin round poles are boxes to a ray
					_blocks[node]=Block.new()
					_blocks[node].node=node
			"kit":_group(node,1,Color(.22,.21,.2))
			"leaf":_group(node,2,Color(.1,.17,.05)) # seen in mirrors only: solid cards would black out the shade under a tree
			"pave":_group(node,1,Color(.3,.29,.27))
			_:continue
		alive[node]=true
	for node in _blocks.keys():
		if !alive.has(node):
			_drop(_blocks[node])
			_blocks.erase(node)
	for node in _groups.keys():
		if !alive.has(node):
			_empty(_groups[node])
			_groups.erase(node)
	_order.assign(_blocks.values())

func _group(node:MultiMeshInstance3D,mask:int,tone:Color):
	if _groups.has(node):return
	var l:=Group.new()
	l.node=node
	l.mask=mask
	l.tone=tone
	_groups[node]=l

func _compare():
	var left:=SWEEP
	for i in _order.size():
		var b:=_order[_next%_order.size()]
		_next+=1
		if !is_instance_valid(b.node) or !b.node.multimesh:continue
		left-=b.node.multimesh.instance_count
		if b.fresh.is_empty():
			var now:=b.node.multimesh.buffer
			if now!=b.known:b.fresh=now
		if left<0 and b.built:return # the first time round, take them all

func _average_surfaces():
	var skin:Texture2DArray=load("res://assets/skin.res")
	for i in 22:
		var c:=Color(.4,.4,.4)
		if i<skin.get_layers():
			var img:=skin.get_layer_data(i)
			if img.is_compressed():img.decompress()
			img.resize(1,1,Image.INTERPOLATE_LANCZOS)
			c=img.get_pixel(0,0).srgb_to_linear()
		_surface.append(Vector4(c.r,c.g,c.b,c.a))

## Rays that leave the city need the sky's own colours. Read them back whenever the hour or the storm changes.
func _look_at_sky():
	if !g.camera.current:return # the title shows another sky, and this one would read black
	var key:=[snappedf(g.lighting.hour,.1),snappedf(g.lighting.blood_mix,.25),snappedf(g.lighting.cover,.1),snappedf(g.lighting.gloom,.1)]
	if key!=_sky_key and _sky_wait<=0: # a running count is never put off, or the moving clock would do so for ever
		_sky_key=key
		_sky_wait=16
	if _sky_wait<=0:return
	_sky_wait-=1
	if _sky_wait==0 or _sky_wait==14 and !_sky.is_valid(): # when the engine has finished its own copy. The first time also at once
		var env:RID=g.lighting.env.get_rid()
		var maps:=[]
		for soft in [false,true]:
			var img:=RenderingServer.environment_bake_panorama(env,soft,Vector2i(128,64))
			if img==null or img.is_empty():return
			img.convert(Image.FORMAT_RGBAF)
			maps.append(img.get_data())
		_maps=maps

# ---- render thread ----

func _render_callback(_type:int,data:RenderData):
	if !enabled or fault:return
	var buffers:RenderSceneBuffersRD=data.get_render_scene_buffers()
	var scene:=data.get_render_scene_data()
	if !buffers or !scene or buffers.get_internal_size().x<8 or !buffers.has_texture("forward_clustered","specular"):return
	if _shader.is_empty() and !_prepare():return
	if _maps.is_empty() and !_sky.is_valid():return
	_rd.draw_command_begin_label("Ray tracing",Color.CRIMSON)
	_upload_sky()
	_frame+=1
	_build()
	if cost.blocks:_trace(buffers,scene)
	_rd.draw_command_end_label()

func _prepare()->bool:
	for key in ["corners","gather","smooth","blend","trace"]:
		var code:RDShaderSPIRV=load("res://shaders/rays_trace.glsl").get_spirv() if key=="trace" else load("res://shaders/rays.glsl").get_spirv(key)
		var wrong:=code.compile_error_compute+code.compile_error_raygen+code.compile_error_miss+code.compile_error_closest_hit
		var shader:=_rd.shader_create_from_spirv(code) if wrong=="" else RID()
		if !shader.is_valid():
			fault=key+": "+(wrong if wrong else "the driver refused it")
			push_error("Ray tracing is off. ",fault)
			return false
		_shader[key]=[shader,RID() if key=="trace" else _rd.compute_pipeline_create(shader)]
	var part:=RDPipelineShader.new()
	part.shader=_shader.trace[0]
	var group:=RDHitGroup.new()
	group.closest_hit_shader=part
	_pipeline=_rd.raytracing_pipeline_create([part],[part],[group],1)
	_hits=_rd.hit_sbt_create(_pipeline,1)
	_hit_range=_rd.hit_sbt_range_alloc(_hits,1)
	_rd.hit_sbt_range_update(_hits,_hit_range,0,[0])
	var points:=PackedVector3Array()
	for c in [0,2,6,0,6,4,1,5,7,1,7,3,0,4,5,0,5,1,2,3,7,2,7,6,0,1,3,0,3,2,4,6,7,4,7,5]: # as SIDES in rays.glsl
		points.append(Vector3(c&1,(c>>1)&1,c>>2)-Vector3.ONE*.5)
	_cube=_rd.vertex_buffer_create(36*12,points.to_byte_array(),_input_bits())
	_cube_blas=_blas(_cube,36)
	_rd.blas_build(_cube_blas)
	_table=_rd.storage_buffer_create(THING_LIMIT*32)
	_view=_rd.uniform_buffer_create(64*4+16*6+16*LAMPS*2+16*22)
	var s:=RDSamplerState.new()
	_nearest=_rd.sampler_create(s)
	s.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	s.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	s.repeat_u=RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_smooth=_rd.sampler_create(s)
	_rows.resize(THING_LIMIT*32)
	_free.clear()
	for i in THING_LIMIT:_free.append(THING_LIMIT-1-i)
	for floor_ in [["Roads",Color(.07,.07,.075)],["Bay",Color(.03,.07,.09)]]:
		var node:MeshInstance3D=g.city.get_node(floor_[0])
		var m:=_model(node.mesh)
		var t:=_thing(1)
		t.transform=node.global_transform
		t.blas=m.blas
		_describe(t,m.address,floor_[1],1.)
		_ground.append(t)
	return true

func _input_bits()->int:
	return RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT|RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT|RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT

func _blas(points:RID,point_count:int)->RID:
	var shape:=RDAccelerationStructureGeometry.new()
	shape.flags=RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	shape.vertex_buffer=points
	shape.vertex_stride=12
	shape.vertex_format=RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	shape.vertex_count=point_count
	return _rd.blas_create([shape],RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)

## A new instance with a row of its own. Null when the scene is full.
func _thing(mask:int)->RDAccelerationStructureInstance:
	if _free.is_empty():return null
	var t:=RDAccelerationStructureInstance.new()
	t.id=_free[-1]
	_free.resize(_free.size()-1)
	t.mask=mask
	t.hit_sbt_range=_hit_range
	return t

func _describe(t:RDAccelerationStructureInstance,address:int,tone:Color,kind:float):
	_table_changed=true
	var at:=t.id*32
	_rows.encode_s64(at,address)
	_rows.encode_float(at+16,tone.r)
	_rows.encode_float(at+20,tone.g)
	_rows.encode_float(at+24,tone.b)
	_rows.encode_float(at+28,kind)

func _empty(l:Group):
	_stood=-1
	for t in l.things:_free.append(t.id)
	l.things.clear()

func _upload_sky():
	if _maps.is_empty():return
	if !_sky.is_valid():
		var f:=RDTextureFormat.new()
		f.width=128
		f.height=64
		f.format=RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
		f.usage_bits=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
		_sky=_rd.texture_create(f,RDTextureView.new())
		_ambient=_rd.texture_create(f,RDTextureView.new())
	_rd.texture_update(_sky,0,_maps[0])
	_rd.texture_update(_ambient,0,_maps[1])
	_maps=[]

func _build():
	# boxes that changed since the last look
	cost.rebuilt=0
	for b in _order:
		if b.fresh.is_empty():continue
		var count:=b.fresh.size()/20
		if count<1:
			b.fresh=PackedFloat32Array()
			continue
		var bytes:=b.fresh.to_byte_array()
		if count==b.count:_rd.buffer_update(b.boxes,0,count*80,bytes)
		else:
			_drop(b)
			b.count=count
			b.boxes=_rd.storage_buffer_create(count*80,bytes,0,RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT)
			b.corners=_rd.vertex_buffer_create(count*36*12,PackedByteArray(),_input_bits())
			b.blas=_blas(b.corners,count*36)
			var kind:=_name(b.node.material_override) if is_instance_valid(b.node) else "trim"
			b.thing=_thing(1)
			if !b.thing:continue
			_describe(b.thing,_rd.buffer_get_device_address(b.boxes),Color(1. if kind=="facade" else 0.,1. if kind=="sign" else 0.,0.),0.)
			b.thing.blas=b.blas
		b.known=b.fresh
		b.fresh=PackedFloat32Array()
		var list:=_rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list,_shader.corners[1])
		_rd.compute_list_bind_uniform_set(list,_bind("corners",0,[_buffer(0,b.boxes),_buffer(1,b.corners)]),0)
		_rd.compute_list_set_push_constant(list,PackedInt32Array([count,20,0,0]).to_byte_array(),16)
		_rd.compute_list_dispatch(list,ceili(count/64.),1,1)
		_rd.compute_list_end()
		_rd.blas_build(b.blas)
		if !b.built:b.built=_frame
		cost.rebuilt+=1
	# Everything standing in the scene. Several pictures can fall into one update, and only she moves between them.
	var tick:=Engine.get_physics_frames()
	if _stood!=tick:
		_stood=tick
		_stand_all()
		_solid=_things.size()
		_crowd=_used
	_things.resize(_solid)
	_used=_crowd
	_stand_her()
	_things.append_array(_pool.slice(0,_used))
	cost.things=_things.size()
	if _table_changed:
		_rd.buffer_update(_table,0,_rows.size(),_rows)
		_table_changed=false
	if !_tlas.is_valid():_tlas=_rd.tlas_create(THING_LIMIT,RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	_rd.tlas_build(_tlas,_things)

func _stand_all():
	_things.clear()
	_used=0
	_turns+=1
	for b in _order:
		# Rays read these buffers by address, which the engine does not see, so give the upload a frame to arrive.
		if b.built and b.built<_frame and is_instance_valid(b.node) and b.node.is_visible_in_tree():
			b.thing.transform=b.node.global_transform
			_things.append(b.thing)
	cost.blocks=_things.size()
	_things.append_array(_ground.slice(0,1) if g.sea.lens_under else _ground) # no lid of water over a diver
	var turn:=0
	for l:Group in _groups.values():
		if !is_instance_valid(l.node) or !l.node.is_visible_in_tree():continue
		turn+=1
		if l.count<0 or (turn+_turns)%8==0:_refresh(l)
		_things.append_array(l.things)
	var eye:Vector3=g.camera.global_position
	# The population already owns the low-detail car meshes. Resolve each
	# model once per ray scene instead of loading a path for every car.
	var pop=g.pop
	if _car_models.is_empty():_car_models.resize(pop._autos.size())
	for a in pop.people:
		if a.visible and a.position.distance_squared_to(eye)<=14400.:
			_stand(a.global_transform*PERSON_PROXY,null,PERSON_TONE)
	for a in pop.cars:
		if !a.visible or a.position.distance_squared_to(eye)>14400.:continue
		var model:Model=_car_models[a.look]
		if !model:
			model=_model(pop._car_mm[a.look*2+1][0].mesh)
			_car_models[a.look]=model
		_stand(a.vehicle_transform(),model,Color(a.paint.r*.8+.02,a.paint.g*.8+.02,a.paint.b*.8+.02))

func _stand_her():
	if g.hero.is_visible_in_tree() and !g.magic.host:
		var rig=g.hero.outfit
		for l in LIMBS:
			var a:Vector3=g.hero.to_global(rig.point(rig.bones[l[0]]))
			var b:Vector3=g.hero.to_global(rig.point(rig.bones[l[1]]))
			var line:=b-a
			if line.length_squared()<1e-4:continue
			var direction:=line.normalized()
			var way:=Basis(Quaternion(Vector3.UP,direction) if direction.y>-.999 else Quaternion(Vector3.RIGHT,PI))
			_stand(Transform3D(way.scaled_local(Vector3(l[2],line.length()*1.05,l[3])),(a+b)*.5),null,Color(.16,.04,.06))

func _refresh(l:Group):
	var mm:=l.node.multimesh
	var n:=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
	var now:=mm.buffer
	if n==l.count and now==l.known:return
	l.count=n
	l.known=now
	_empty(l)
	var m:=_model(mm.mesh)
	for i in n:
		var xf:=mm.get_instance_transform(i)
		if xf.basis.x.length_squared()<1e-5:continue
		var t:=_thing(l.mask)
		if !t:return
		t.transform=l.node.global_transform*xf
		t.blas=m.blas
		_describe(t,m.address,l.tone,1.)
		l.things.append(t)

func _stand(xf:Transform3D,m:Model,tone:Color):
	if _used>=_pool.size():
		var fresh:=_thing(1)
		if !fresh:return
		_pool.append(fresh)
		_pool_tones.append(Color.TRANSPARENT)
	var t:=_pool[_used]
	t.transform=xf
	var model:=m.blas if m else _cube_blas
	# Instances move every frame. Their material row only changes if a
	# different model or a different paint color takes the same slot.
	if t.blas!=model or _pool_tones[_used]!=tone:
		t.blas=model
		_pool_tones[_used]=tone
		_describe(t,m.address if m else 0,tone,1. if m else 2.)
	_used+=1

func _model(mesh:Mesh)->Model:
	if _models.has(mesh):return _models[mesh]
	var m:=Model.new()
	var points:=PackedVector3Array()
	for s in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(s)
		if a[Mesh.ARRAY_INDEX]:
			for i in a[Mesh.ARRAY_INDEX]:points.append(a[Mesh.ARRAY_VERTEX][i])
		else:points.append_array(a[Mesh.ARRAY_VERTEX])
	m.points=_rd.vertex_buffer_create(points.size()*12,points.to_byte_array(),_input_bits())
	m.blas=_blas(m.points,points.size())
	_rd.blas_build(m.blas)
	m.address=_rd.buffer_get_device_address(m.points)
	_models[mesh]=m
	return m

func _trace(buffers:RenderSceneBuffersRD,scene:RenderSceneData):
	var size:=buffers.get_internal_size()
	var use:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var half:=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	var t:={}
	for key in ["light_raw","mirror_raw","light_a","light_b","mirror_a","mirror_b","guide_a","guide_b","light_c","light_d","mirror_c","mirror_d","sun"]:
		var format:=RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT if key.begins_with("guide") else (RenderingDevice.DATA_FORMAT_R16_SFLOAT if key=="sun" else half)
		t[key]=buffers.create_texture("rays",key,format,use,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
	if t.guide_a!=_guide: # new textures hold whatever was in memory. Depth 0 matches nothing, so no history is taken from them
		_guide=t.guide_a
		for key in ["guide_a","guide_b"]:_rd.texture_clear(t[key],Color(0,0,0,0),0,1,0,1)
	var now:="a" if _frame%2 else "b"
	var old:="b" if _frame%2 else "a"
	_update_view(scene,size)
	var depth:=buffers.get_depth_layer(0)
	var colour:=buffers.get_color_layer(0)
	var normals:=buffers.get_texture("forward_clustered","normal_roughness")
	var specular:=buffers.get_texture("forward_clustered","specular")
	var motion:=buffers.get_velocity_layer(0)
	var x:=ceili(size.x/8.)
	var y:=ceili(size.y/8.)
	var first:=_bind("trace",0,[_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER,0,_view),_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,1,_tlas),_buffer(2,_table),_sampled(3,_sky,true),_sampled(4,_ambient,true)])
	var second:=_bind("trace",1,[_sampled(0,depth),_sampled(1,normals),_sampled(2,colour),_image(3,t.light_raw),_image(4,t.mirror_raw),_image(5,t["guide_"+now])])
	var list:=_rd.raytracing_list_begin()
	_rd.raytracing_list_bind_raytracing_pipeline(list,_pipeline)
	_rd.raytracing_list_bind_uniform_set(list,first,0)
	_rd.raytracing_list_bind_uniform_set(list,second,1)
	_rd.raytracing_list_trace_rays(list,0,_hits,size.x,size.y,1)
	_rd.raytracing_list_end()
	var view:=[_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER,0,_view)]
	_pass("gather",view,[_sampled(0,t.light_raw),_sampled(1,t.mirror_raw),_sampled(2,t["guide_"+now]),_sampled(3,motion),_sampled(4,t["light_"+old]),_sampled(5,t["mirror_"+old]),_sampled(6,t["guide_"+old]),
		_image(7,t["light_"+now]),_image(8,t["mirror_"+now]),_image(9,t.sun)],x,y)
	var from:=now
	for i in 5:
		var to:="c" if i%2==0 else "d"
		_pass("smooth",view,[_sampled(0,t["light_"+from]),_sampled(1,t["mirror_"+from]),_sampled(2,t["guide_"+now]),_image(3,t["light_"+to]),_image(4,t["mirror_"+to])],x,y,PackedInt32Array([1<<i,0,0,0]).to_byte_array())
		from=to
	_pass("blend",view+[_sampled(4,_ambient,true)],[_sampled(0,t["light_"+from]),_sampled(1,t["mirror_"+from]),_sampled(2,t["guide_"+now]),_sampled(3,t.sun),_image(4,colour),_image(5,specular)],x,y)

func _update_view(scene:RenderSceneData,size:Vector2i):
	var lens:=scene.get_view_projection(0) # already in Vulkan depth and screen order. Correcting it twice puts every ray at the camera
	var place:=scene.get_cam_transform()
	var to_view:=Projection(place.affine_inverse())
	var clip:=lens*to_view
	var out:=PackedFloat32Array()
	for m:Projection in [clip.inverse(),clip,_old_clip,to_view]:
		for c in 4:
			for r in 4:out.append(m[c][r])
	_old_clip=clip
	var l=g.lighting
	var sun:Color=l.sun.light_color*l.sun.light_energy
	var to_sun:Vector3=l.sun.global_basis.z
	var lamps:Array=g.fx.lights+[g.rim,g.key_light]
	lamps=lamps.filter(func(a):return a.visible and a.light_energy>.03)
	lamps.sort_custom(func(a,b):return a.light_energy*a.omni_range>b.light_energy*b.omni_range)
	lamps.resize(mini(LAMPS,lamps.size()))
	var o:=place.origin
	out.append_array([1./lens[0][0],1./lens[1][1],lens[2][0],lens[2][1], o.x,o.y,o.z,_frame%65536, to_sun.x,to_sun.y,to_sun.z,.012, sun.r,sun.g,sun.b,lamps.size(),
		size.x,size.y,1./size.x,1./size.y, l.env.ambient_light_energy,1.-l.day,320.,620.])
	for i in LAMPS:
		if i<lamps.size():
			var a:OmniLight3D=lamps[i]
			var c:=a.light_color.srgb_to_linear()*a.light_energy
			out.append_array([a.global_position.x,a.global_position.y,a.global_position.z,a.omni_range,c.r,c.g,c.b,0.])
		else:out.append_array([0.,0.,0.,1.,0.,0.,0.,0.])
	for v in _surface:out.append_array([v.x,v.y,v.z,v.w])
	_rd.buffer_update(_view,0,out.size()*4,out.to_byte_array())

func _pass(key:String,first:Array,second:Array,x:int,y:int,push:=PackedByteArray()):
	var a:=_bind(key,0,first)
	var b:=_bind(key,1,second)
	var list:=_rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list,_shader[key][1])
	_rd.compute_list_bind_uniform_set(list,a,0)
	_rd.compute_list_bind_uniform_set(list,b,1)
	if push.size():_rd.compute_list_set_push_constant(list,push,push.size())
	_rd.compute_list_dispatch(list,x,y,1)
	_rd.compute_list_end()

func _bind(key:String,at:int,uniforms:Array)->RID:
	var list:Array[RDUniform]=[]
	list.assign(uniforms)
	return UniformSetCacheRD.get_cache(_shader[key][0],at,list)

func _uniform(type:int,at:int,id:RID)->RDUniform:
	var u:=RDUniform.new()
	u.uniform_type=type
	u.binding=at
	u.add_id(id)
	return u

func _buffer(at:int,id:RID)->RDUniform:return _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,at,id)
func _image(at:int,id:RID)->RDUniform:return _uniform(RenderingDevice.UNIFORM_TYPE_IMAGE,at,id)
func _sampled(at:int,id:RID,smooth_:=false)->RDUniform:
	var u:=RDUniform.new()
	u.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u.binding=at
	u.add_id(_smooth if smooth_ else _nearest)
	u.add_id(id)
	return u

func _drop(b:Block):
	_stood=-1
	for id in [b.blas,b.corners,b.boxes]:
		if id.is_valid():_rd.free_rid(id)
	b.blas=RID()
	b.corners=RID()
	b.boxes=RID()
	if b.thing:_free.append(b.thing.id)
	b.thing=null
	b.count=0
	b.built=0
	b.known=PackedFloat32Array()

## Everything goes back when the option is switched off.
func _free_all():
	if _tlas.is_valid():_rd.free_rid(_tlas)
	_tlas=RID()
	for b in _blocks.values():_drop(b)
	_blocks.clear()
	_order.clear()
	for m in _models.values():
		for id in [m.blas,m.points]:_rd.free_rid(id)
	_models.clear()
	_car_models.clear()
	for id in [_cube_blas,_cube,_table,_view,_smooth,_nearest,_sky,_ambient]:
		if id.is_valid():_rd.free_rid(id)
	_sky=RID()
	_ambient=RID()
	if _pipeline.is_valid():_rd.free_rid(_pipeline) # takes its hit table along
	_pipeline=RID()
	for s in _shader.values():_rd.free_rid(s[0]) # and these their pipelines
	_shader.clear()
	for list in [_groups,_things,_pool,_ground]:list.clear()
	_pool_tones.clear()
	_used=0
