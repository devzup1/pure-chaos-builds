extends CompositorEffect
## Motion blur over the finished 3D frame. How a pixel moved is worked out from its depth and the last two cameras,
## which holds for the sky as well. The renderer's own motion picture is only used for things that move by themselves:
## it leaves the sky out, and it is wrong for a frame whenever the street's props change places in their lists.
## Wanda stays sharp, along with what is close around her. The HUD and the menus are drawn later.
## Each sample reads an immutable snapshot so parallel pixels can't race.
const EXPOSURE:=.0075   # seconds the shutter is open
const LONGEST:=.034     # of the picture's height
var rd:RenderingDevice
var shader:=RID()
var pipeline:=RID()
var sampler:=RID()
var dispatches:=0
var blocked:=false
var playing:=false
var extra:=1.           # a longer shutter for a moment, for a scene
var shutter:=.45        # share of the frame the shutter is open
var feet:=Vector3.ZERO  # who stays sharp
var head:=Vector3.UP
var _was:=Transform3D.IDENTITY
var _lens:=Projection.IDENTITY
var _frame:=-9
const COMPUTE:="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D source;
layout(set=0,binding=1) uniform sampler2D velocity;
layout(set=0,binding=2) uniform sampler2D depth;
layout(rgba16f,set=0,binding=3) uniform writeonly image2D output_color;
// back: from this picture to the last one. low and high: her feet and head as the camera sees them, w: reach, shutter.
layout(push_constant,std430) uniform Params {mat4 back; vec4 low; vec4 high; vec4 lens; float longest; float pad0; float pad1; float pad2;} p;
vec3 seen(vec2 uv,float z) { // where a pixel is, as the camera sees it
	float far=p.lens.w/max(z+p.lens.z,1e-7);
	return vec3((uv*2.-1.)*far/p.lens.xy,-far);
}
float outside(vec3 at) { // 0 on her, 1 a little away from her
	vec3 along=p.high.xyz-p.low.xyz;
	float t=clamp(dot(at-p.low.xyz,along)/max(dot(along,along),.001),0.,1.);
	return smoothstep(.92,1.,distance(at,p.low.xyz+along*t)/p.low.w);
}
void main() {
	ivec2 xy=ivec2(gl_GlobalInvocationID.xy),size=imageSize(output_color);
	if(any(greaterThanEqual(xy,size))) return;
	vec4 center=texelFetch(source,xy,0);
	float open=p.high.w;
	if(open<=0.) { imageStore(output_color,xy,center); return; }
	vec2 px=vec2(size),uv=(vec2(xy)+.5)/px;
	float z=texelFetch(depth,xy,0).r;
	vec4 then=p.back*vec4(uv*2.-1.,z,1.);
	vec2 v=then.w>.00001?uv-(then.xy/then.w*.5+.5):vec2(0.);
	vec2 own=texelFetch(velocity,xy,0).xy;
	if(z>0. && own.x>-.9 && length((own-v)*px)<.03*px.y) v=own;
	float keep=outside(seen(uv,z));
	// what glows close around her has no depth of its own, so the blur fades out toward her on the picture too
	vec2 a=p.low.xy*p.lens.xy/max(-p.low.z,.1),b=p.high.xy*p.lens.xy/max(-p.high.z,.1);
	vec2 wide=vec2(px.x/px.y,1.),q=(uv*2.-1.)*wide; a*=wide; b*=wide;
	vec2 ab=b-a;
	float tall=max(length(ab),p.low.w*abs(p.lens.y)/max(-p.low.z,.1));
	float gap=distance(q,a+ab*clamp(dot(q-a,ab)/max(dot(ab,ab),.0001),0.,1.))/tall;
	keep*=p.low.z<-.2?mix(.12,1.,smoothstep(.3,1.5,gap)):1.;
	vec2 streak=v*px*open*keep;
	float reach=length(streak);
	if(!(reach>.8)) { imageStore(output_color,xy,center); return; }
	streak*=min(1.,p.longest*px.y/reach)/px;
	float grain=fract(52.9829189*fract(dot(vec2(xy),vec2(.06711056,.00583715))));
	vec3 sum=center.rgb;
	float weight=1.;
	for(int i=0;i<10;i++){
		vec2 at=uv+streak*((float(i)+grain)/10.-.5);
		if(any(lessThan(at,vec2(0.)))||any(greaterThan(at,vec2(1.)))) continue;
		float w=outside(seen(at,textureLod(depth,at,0.).r)); // nothing of her is dragged across the street
		sum+=min(textureLod(source,at,0.).rgb,vec3(12.))*w;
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
	var scene:=data.get_render_scene_data()
	var cam:=scene.get_cam_transform()
	var lens:=scene.get_cam_projection() # already turned and reversed the way the depth picture is
	var back:=_lens*Projection(_was.affine_inverse()*cam)*lens.inverse()
	var now:=Engine.get_frames_drawn()
	# after a pause, a cut or a blink there is no motion to show
	var fresh:=now-_frame>2 or cam.origin.distance_to(_was.origin)>9. or cam.basis.z.dot(_was.basis.z)<.8
	_was=cam
	_lens=lens
	_frame=now
	if fresh:return
	var push:=PackedFloat32Array()
	for k in 4:push.append_array([back[k].x,back[k].y,back[k].z,back[k].w])
	var low:=cam.affine_inverse()*feet
	var high:=cam.affine_inverse()*head
	push.append_array([low.x,low.y,low.z,.82,high.x,high.y,high.z,shutter,lens[0].x,lens[1].y,lens[2].z,lens[3].z,LONGEST*extra,0.,0.,0.])
	var usage:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	var source:=buf.create_texture(&"short_shutter",&"opaque",RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
	# Godot can sample the resolved image but does not grant copy-source usage.
	# Dispatch from scene into scratch, then resolve scratch back to scene.
	_dispatch(dst,motion,depth,source,size,push)
	push[23]=0.
	_dispatch(source,motion,depth,dst,size,push)
	dispatches+=1
func _dispatch(source:RID,motion:RID,depth:RID,dst:RID,size:Vector2i,values:PackedFloat32Array):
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
	var push:=values.to_byte_array()
	var list:=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	rd.compute_list_bind_uniform_set(list,set_id,0)
	rd.compute_list_set_push_constant(list,push,push.size())
	rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1)
	rd.compute_list_end()

