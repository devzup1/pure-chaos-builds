extends CompositorEffect
## Short shutter over the resolved 3D frame. Keep UI and pause menus sharp.
## Each sample reads an immutable snapshot so parallel pixels can't race.
var rd:RenderingDevice
var shader:=RID()
var pipeline:=RID()
var sampler:=RID()
var dispatches:=0
var blocked:=false
var playing:=false
var shutter:=.285
const COMPUTE:="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D source;
layout(set=0,binding=1) uniform sampler2D velocity;
layout(set=0,binding=2) uniform sampler2D depth;
layout(rgba16f,set=0,binding=3) uniform writeonly image2D output_color;
layout(push_constant,std430) uniform Params {vec2 inv_size; float shutter; float limit_px;} p;
void main() {
	ivec2 xy=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(xy,imageSize(output_color)))) return;
	vec4 center=texelFetch(source,xy,0);
	if(p.shutter<0.) { imageStore(output_color,xy,center); return; }
	vec2 v=texelFetch(velocity,xy,0).xy;
	float travel=length(v/p.inv_size);
	// Drop jitter, invalid vectors and discontinuous motion (a cut or respawn).
	if(!(travel>1.4) || travel*p.inv_size.y>.20) { imageStore(output_color,xy,center); return; }
	float reach=min(p.limit_px,(travel-1.4)*p.shutter*.5);
	if(reach<.27) { imageStore(output_color,xy,center); return; }
	vec2 step_uv=v*(reach/travel);
	vec2 uv=(vec2(xy)+.5)*p.inv_size;
	float z=texelFetch(depth,xy,0).r;
	vec3 sum=center.rgb*2.5;
	float weight=2.5;
	for(int i=0;i<4;i++){
		float x=float(i)*.6666667-1.;
		vec2 q=uv+step_uv*x;
		float d=textureLod(depth,q,0.).r;
		float w=(1.-.42*abs(x))*(1.-smoothstep(.035,.19,abs(d-z)/max(z,.0001)));
		sum+=textureLod(source,q,0.).rgb*w;
		weight+=w;
	}
	imageStore(output_color,xy,vec4(sum/weight,center.a));
}
"""
func setup(g):
	enabled=false
	rd=RenderingServer.get_rendering_device()
	if rd==null:return
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color=true
	access_resolved_depth=true
	needs_motion_vectors=true
	var c:Compositor=g.camera.compositor
	if !c:c=Compositor.new()
	var effects:=c.compositor_effects
	effects.append(self)
	c.compositor_effects=effects
	g.camera.compositor=c
	g.tree_exiting.connect(_shutdown)
	RenderingServer.call_on_render_thread(_prepare)
func _prepare():
	var source:=RDShaderSource.new()
	source.source_compute=COMPUTE
	var code:=rd.shader_compile_spirv_from_source(source)
	if !code.compile_error_compute.is_empty():
		push_error(code.compile_error_compute)
		blocked=true
		return
	shader=rd.shader_create_from_spirv(code)
	pipeline=rd.compute_pipeline_create(shader)
	var state:=RDSamplerState.new()
	state.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	state.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler=rd.sampler_create(state)
func _shutdown():
	enabled=false
	RenderingServer.call_on_render_thread(_dispose)
func _dispose():
	if shader.is_valid():rd.free_rid(shader)
	if sampler.is_valid():rd.free_rid(sampler)
	pipeline=RID()
	shader=RID()
	sampler=RID()
func _render_callback(_kind:int,data:RenderData):
	if !enabled or !playing or blocked or !pipeline.is_valid():return
	var buf:RenderSceneBuffersRD=data.get_render_scene_buffers()
	if !buf:return
	var size:=buf.get_internal_size()
	if size.x<8 or size.y<8:return
	var dst:=buf.get_color_layer(0)
	var motion:=buf.get_velocity_layer(0)
	var depth:=buf.get_depth_layer(0)
	if !dst.is_valid() or !motion.is_valid() or !depth.is_valid():return
	var usage:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	var source:=buf.create_texture(&"short_shutter",&"opaque",RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
	# Godot can sample the resolved image but does not grant copy-source usage.
	# Dispatch from scene into scratch, then resolve scratch back to scene.
	_dispatch(dst,motion,depth,source,size,shutter)
	_dispatch(source,motion,depth,dst,size,-1.)
	dispatches+=1
func _dispatch(source:RID,motion:RID,depth:RID,dst:RID,size:Vector2i,amount:float):
	var uniforms:Array[RDUniform]=[]
	for id in [source,motion,depth,dst]:
		var u:=RDUniform.new()
		u.binding=uniforms.size()
		if u.binding==3:u.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
		else:
			u.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.add_id(sampler)
		u.add_id(id)
		uniforms.append(u)
	var set_id:=UniformSetCacheRD.get_cache(shader,0,uniforms)
	var push:=PackedFloat32Array([1./size.x,1./size.y,amount,4.5*size.y/1080.]).to_byte_array()
	var list:=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	rd.compute_list_bind_uniform_set(list,set_id,0)
	rd.compute_list_set_push_constant(list,push,16)
	rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1)
	rd.compute_list_end()

