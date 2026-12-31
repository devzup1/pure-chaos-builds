extends CompositorEffect
## Soft shade where things meet: under furniture and cars, along skirtings, in corners and gaps. Worked out from the depth
## picture at half size, smoothed, and applied to opaque surfaces, because rooms are lit by their own shaders and the
## engine's version only dims skylight. Bright things keep their light, and nothing further than REACH away casts any,
## so there are no dark lines around people in front of a street.
const REACH:=1.7       # metres
const DARK:=.7         # at the very most
var rd:RenderingDevice
var _shaders:Array[RID]=[]
var _pipes:Array[RID]=[]
var _sampler:=RID()
var dispatches:=0
var debug:=false
var blocked:=false
const HEAD:="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(push_constant,std430) uniform Params {vec4 lens; vec2 full; float reach; float dark;} p;
"""
const SHADE:=HEAD+"""
layout(set=0,binding=0) uniform sampler2D depth;
layout(rg16f,set=0,binding=1) uniform writeonly image2D shade;
float far_of(ivec2 at) { return p.lens.w/max(texelFetch(depth,clamp(at,ivec2(0),ivec2(p.full)-1),0).r+p.lens.z,1e-6); }
vec3 seen(ivec2 at) { float f=far_of(at); vec2 uv=(vec2(at)+.5)/p.full; return vec3((uv*2.-1.)*f/p.lens.xy,-f); }
void main() {
	ivec2 xy=ivec2(gl_GlobalInvocationID.xy),size=imageSize(shade);
	if(any(greaterThanEqual(xy,size))) return;
	ivec2 at=xy*2;
	vec3 o=seen(at);
	float away=-o.z;
	if(away>75.) { imageStore(shade,xy,vec4(1.,away,0.,0.)); return; }
	// the flatter of the two neighbours on each side belongs to the same surface
	vec3 l=o-seen(at-ivec2(1,0)),r=seen(at+ivec2(1,0))-o,u=o-seen(at-ivec2(0,1)),d=seen(at+ivec2(0,1))-o;
	vec3 n=normalize(cross(abs(l.z)<abs(r.z)?l:r,abs(u.z)<abs(d.z)?u:d));
	if(dot(n,o)>0.) n=-n;
	float span=min(p.reach*abs(p.lens.y)/away*.5*p.full.y,p.full.y*.16);
	if(span<2.) { imageStore(shade,xy,vec4(1.,away,0.,0.)); return; }
	int cell=(xy.x&3)+4*(xy.y&3); // sixteen turns of the pattern, and the smoothing covers exactly one of each
	float turn=(float((cell*7+(xy.y&3)*5)&15)+.5)/16.;
	float lift=.02+away*.0022,sum=0.;
	const int N=14;
	for(int i=0;i<N;i++){
		float k=(float(i)+turn)/float(N),a=float(i)*2.39996+turn*6.2832;
		vec3 v=seen(at+ivec2(vec2(cos(a),sin(a))*max(1.5,span*k*sqrt(k))))-o;
		float vv=dot(v,v),near=max(0.,1.-vv/(p.reach*p.reach));
		sum+=near*max(0.,dot(v,n)-lift)/sqrt(vv+.0004);
	}
	float s=1.-exp(-sum*10./float(N));
	imageStore(shade,xy,vec4(1.-s*(1.-smoothstep(45.,75.,away)),away,0.,0.));
}
"""
const LAY:=HEAD+"""
layout(set=0,binding=0) uniform sampler2D source;
layout(set=0,binding=1) uniform sampler2D depth;
layout(set=0,binding=2) uniform sampler2D shade;
layout(rgba16f,set=0,binding=3) uniform writeonly image2D result;
void main() {
	ivec2 xy=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(xy,ivec2(p.full)))) return;
	vec4 c=texelFetch(source,xy,0);
	float away=p.lens.w/max(texelFetch(depth,xy,0).r+p.lens.z,1e-6);
	if(p.dark>0. && away<75.) {
		float sum=0.,all=0.;
		ivec2 half_=(xy+1)/2,edge=textureSize(shade,0)-1;
		for(int y=-2;y<2;y++) for(int x=-2;x<2;x++) {
			vec2 s=texelFetch(shade,clamp(half_+ivec2(x,y),ivec2(0),edge),0).rg;
			float w=exp(-abs(s.g-away)/(.03+away*.012))+.0001;
			sum+=s.r*w; all+=w;
		}
		float s=1.-sum/all,bright=max(c.r,max(c.g,c.b));
		s*=p.dark;
		if(p.dark>5.) { c.rgb=vec3(1.-s/p.dark); imageStore(result,xy,c); return; }
		c.rgb*=mix(vec3(1.),vec3(.0,.015,.04)*s+1.-s,1.-smoothstep(.8,2.2,bright));
	}
	imageStore(result,xy,c);
}
"""
func setup(g):
	enabled=false
	rd=RenderingServer.get_rendering_device()
	if rd==null:return
	# Transparent billboards do not write depth. Shade the rubble before
	# blending dust, or its silhouette gets painted on top of the cloud.
	effect_callback_type=EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_color=true
	access_resolved_depth=true
	var c:Compositor=g.camera.compositor
	if !c:c=Compositor.new()
	var effects:=c.compositor_effects
	effects.append(self)
	c.compositor_effects=effects
	g.camera.compositor=c
	g.tree_exiting.connect(_shutdown)
	RenderingServer.call_on_render_thread(_prepare)

func _prepare():
	for text:String in [SHADE,LAY]:
		var source:=RDShaderSource.new()
		source.source_compute=text.strip_edges()
		var code:=rd.shader_compile_spirv_from_source(source)
		if !code.compile_error_compute.is_empty():
			push_error(code.compile_error_compute)
			blocked=true
			return
		_shaders.append(rd.shader_create_from_spirv(code))
		_pipes.append(rd.compute_pipeline_create(_shaders.back()))
	_sampler=rd.sampler_create(RDSamplerState.new())

func _shutdown():
	enabled=false
	RenderingServer.call_on_render_thread(func():
		for s in _shaders:rd.free_rid(s)
		_shaders.clear()
		_pipes.clear()
		if _sampler.is_valid():rd.free_rid(_sampler)
		_sampler=RID())

func _render_callback(_kind:int,data:RenderData):
	if !enabled or blocked or _pipes.size()<2:return
	var buf:RenderSceneBuffersRD=data.get_render_scene_buffers()
	if !buf:return
	var size:=buf.get_internal_size()
	if size.x<16 or size.y<16:return
	var color:=buf.get_color_layer(0)
	var depth:=buf.get_depth_layer(0)
	if !color.is_valid() or !depth.is_valid():return
	var lens:=data.get_render_scene_data().get_cam_projection()
	var usage:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	var half:=Vector2i(ceili(size.x*.5),ceili(size.y*.5))
	var shade:=buf.create_texture(&"contact_shade",&"half",RenderingDevice.DATA_FORMAT_R16G16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,half,1,1,true,false)
	var spare:=buf.create_texture(&"contact_shade",&"frame",RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
	var push:=PackedFloat32Array([lens[0].x,lens[1].y,lens[2].z,lens[3].z,size.x,size.y,REACH,9. if debug else DARK])
	_dispatch(0,[depth,shade],half,push)
	_dispatch(1,[color,depth,shade,spare],size,push)
	push[7]=0.
	_dispatch(1,[spare,depth,shade,color],size,push)
	dispatches+=1

## The last picture in the list is written, the others are read.
func _dispatch(which:int,pictures:Array,size:Vector2i,values:PackedFloat32Array):
	var uniforms:Array[RDUniform]=[]
	for id in pictures:
		var u:=RDUniform.new()
		u.binding=uniforms.size()
		if u.binding==pictures.size()-1:u.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
		else:
			u.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.add_id(_sampler)
		u.add_id(id)
		uniforms.append(u)
	var set_id:=UniformSetCacheRD.get_cache(_shaders[which],0,uniforms)
	var push:=values.to_byte_array()
	var list:=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,_pipes[which])
	rd.compute_list_bind_uniform_set(list,set_id,0)
	rd.compute_list_set_push_constant(list,push,push.size())
	rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1)
	rd.compute_list_end()
