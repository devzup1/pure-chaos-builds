extends SubViewport
## Puddles and the bay share one reflection view. At the waterfront the lens must be
## mirrored in the water itself, otherwise the reflection slides away from the piers.
const SHARE:=[0.,0.,.4,.5] # of the main picture's width and height
const TOP:=42.             # metres up where puddles are too small to bother
const BAY_TOP:=82.         # the bay remains visible from rooftops
var lens:=Camera3D.new()
var sun:=DirectionalLight3D.new()
var _city:Node3D
var _roads:ShaderMaterial
var _bay:ShaderMaterial
var quality:=2
var _last_road:=-10
var _last_view:=Transform3D.IDENTITY

func build(city:Node3D,lighting:Node3D):
	use_hdr_2d=true
	use_occlusion_culling=true
	positional_shadow_atlas_size=0
	mesh_lod_threshold=6.
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(lens)
	lens.far=240.
	lens.near=.1
	# the real sun would redraw every shadow for this view; a plain copy lights it instead
	add_child(sun)
	sun.layers=1<<18
	lighting.sun.layers=1<<17
	lens.cull_mask=0xFFFFF&~(1<<17)&~(1<<19)&~(1<<15) # the last: ground drawn for reflection probes
	_city=city
	_roads=city.get_node("Roads").material_override
	_bay=city.get_node("Bay").material_override
	_roads.set_shader_parameter("mirror",get_texture())
	_bay.set_shader_parameter("mirror",get_texture())
	for part in ["Roads","Bay","Pavements"]:city.get_node(part).layers=1<<19

func match_light(lighting:Node3D):
	var env:=lens.environment
	if !env:
		env=lighting.env.duplicate()
		env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure=1.
		env.ssao_enabled=false
		env.glow_enabled=false
		env.adjustment_enabled=false
		env.volumetric_fog_enabled=false
		lens.environment=env
	# all that the hour changes and this view uses
	env.ambient_light_energy=lighting.env.ambient_light_energy
	env.fog_light_color=lighting.env.fog_light_color
	env.fog_depth_curve=lighting.env.fog_depth_curve
	env.fog_depth_begin=lighting.env.fog_depth_begin
	env.fog_depth_end=lighting.env.fog_depth_end
	sun.global_basis=lighting.sun.global_basis
	sun.light_color=lighting.sun.light_color
	sun.light_energy=lighting.sun.light_energy*.6 # no shadows here, so split the difference

## Runs at most once per simulation step, and not at all above the horizon.
## Pictures in between look the same reflection up through the view it was drawn for.
func rest():render_target_update_mode=SubViewport.UPDATE_DISABLED

func tick(cam:Camera3D):
	var eye:=cam.global_position
	# Fade out before moving the shared lens, then fade the other surface in.
	var inland:float=_city.inland(eye.x,eye.z)
	var over_bay:=inland<22.
	var plane:float=_city.SEA if over_bay else _city.ROAD_Y
	var up:=eye.y-plane
	var ceiling:=BAY_TOP if over_bay else TOP
	var shown:=0. if quality<2 else smoothstep(.05,.55,up)*(1.-smoothstep(ceiling*.7,ceiling,up))
	var rect:=cam.get_viewport().get_visible_rect().size
	var t:=cam.global_transform
	# Y of the lowest corner ray, including camera roll.
	var lowest:float=-t.basis.z.y-tan(deg_to_rad(cam.fov*.5))*(absf(t.basis.y.y)+absf(t.basis.x.y)*rect.aspect())
	if lowest>=0.:shown=0.
	var water:=shown*(1.-smoothstep(8.,22.,inland))
	var road:=shown*smoothstep(22.,36.,inland)
	_bay.set_shader_parameter("mirrored",water)
	_roads.set_shader_parameter("mirrored",road)
	if road<=0. and water<=0.:
		_last_road=-10
		rest()
		return
	var want:=Vector2i(rect*cam.get_viewport().get_final_transform().get_scale()*SHARE[quality])
	# Small street puddles can reuse the previous projection on High. Never
	# skip the water, a cut, a sharp turn, a resize or a change of lens.
	var frame:=Engine.get_physics_frames()
	if road>0. and quality==2 and frame-_last_road<2 and size==want and absf(cam.fov-lens.fov)<.5 \
			and t.origin.distance_squared_to(_last_view.origin)<.25 and t.basis.z.dot(_last_view.basis.z)>.998:
		if frame!=_last_road:rest()
		return
	_last_road=frame if road>0. else -10
	_last_view=t
	render_target_update_mode=SubViewport.UPDATE_ONCE
	if size!=want:size=want
	# Across the channel the opposite skyline is over 400 m away.
	lens.far=480. if over_bay else 240.
	var flip:=Vector3(1.,-1.,1.)
	lens.global_transform=Transform3D(Basis(flip*t.basis.x,-flip*t.basis.y,flip*t.basis.z),Vector3(eye.x,2.*plane-eye.y,eye.z))
	lens.fov=cam.fov
	var seen:=cam.get_camera_projection()*Projection(t.affine_inverse())
	_roads.set_shader_parameter("seen",seen)
	_bay.set_shader_parameter("seen",seen)
