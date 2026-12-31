extends Node3D
## Sun, sky, haze and exposure. Nothing here reacts to explosions: that used to pump the
## brightness of the whole city on every hit, which read as flickering.
var env=Environment.new()
var sk=ShaderMaterial.new()
var sun=DirectionalLight3D.new()
var _canopy:=FogMaterial.new()
var hour=15.5
var brightness=1.
var base_color:Color
var base_energy:float
var base_haze:Color
var base_mist:float # density of the thin mist that catches light down in the streets
var quality=2
var day:float
var storm_mix=0.
var blood_mix=0.
var _blood=0.
var cover=0.  # weather.gd: how much of the sky is shut
var gloom=0.  # and how dark those clouds are
var rain=0.
var flash=0.  # lightning
var deep=0.   # 1 while the lens is under water
var _sunk=0.
var _shown=-1.
const SWAP=-.11     # how high the sun stands when it hands over to the moon: both are out for that moment
const GRADES=64     # colour grades per unit of sun height
var _grades={}      # step: finished cube
var _bake:=-1
var _baked=[]       # slices of every step, from the background task

func _ready():
	# Building one grade takes several milliseconds, a hitch if done while the clock runs.
	_bake=WorkerThreadPool.add_task(func():
		var all=[]
		for i in range(roundi(-.17*GRADES),roundi(.75*GRADES)+1):all.append(_grade(i/float(GRADES)))
		_baked=all)
	var node=WorldEnvironment.new()
	node.environment=env
	add_child(node)
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.radiance_size=Sky.RADIANCE_SIZE_128
	env.sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL # the clock changes it all day long
	sk.shader=preload("res://sky.gdshader")
	env.sky.sky_material=sk
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_white=5.5
	# Clear air over the city that melts into the colour of the horizon far out. The sky is drawn in
	# that same colour below the horizon, so land, bay and sky meet without a line.
	env.fog_enabled=true
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_density=1.
	env.fog_depth_begin=75.
	env.fog_depth_curve=1.2
	env.fog_sky_affect=0.
	env.glow_enabled=true
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_strength=1.
	env.glow_hdr_scale=1.8
	env.glow_hdr_luminance_cap=9.
	# most of the light stays close to its source and little of it travels far: a halo that fades fast
	for k in 7:env.set_glow_level(k,[.5,1.,.8,.42,.16,0.,0.][k])
	env.adjustment_enabled=true
	env.adjustment_contrast=1.04
	env.adjustment_saturation=1.06
	# shafts of light in the haze: real ones on High and up, a cheap glow towards the sun everywhere
	env.fog_sun_scatter=.045 # as strong as the glow around the sun in sky.gdshader
	# Give the near field more depth samples without enlarging the fog buffer.
	env.volumetric_fog_length=100.
	env.volumetric_fog_detail_spread=2.3
	env.volumetric_fog_anisotropy=.62
	env.volumetric_fog_sky_affect=0.
	env.volumetric_fog_gi_inject=0.
	add_child(sun)
	sun.shadow_enabled=true
	sun.light_specular=.45 # full strength bleaches whole windows
	sun.shadow_bias=.045
	sun.shadow_normal_bias=1.4
	sun.directional_shadow_blend_splits=true
	sun.directional_shadow_fade_start=.82
	# a point-like sun: the soft-edge search needs many samples and crawls without them
	sun.light_angular_distance=0.
	set_time(hour)

## A single soft volume per park. The alpha-tested branches cast actual shadows
## into it, so gaps move with the wind and open up when a tree falls.
func plant_mist(parks:Array):
	_canopy.edge_fade=.72
	_canopy.albedo=Color(.96,.98,1.)
	for block:Vector2i in parks:
		var mist:=FogVolume.new()
		mist.material=_canopy
		mist.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		mist.position=Vector3(block.x*60+30,3.6,block.y*60+30)
		mist.size=Vector3(55.,17.,55.)
		add_child(mist)

func _exit_tree():
	if _bake>=0:WorkerThreadPool.wait_for_task_completion(_bake)
	_bake=-1

func height_of_sun()->float:
	return sin((hour-6.)/24.*TAU)

## Points the one light at the city: the sun, or after dark the moon.
func aim():
	var alt=height_of_sun()
	var side=.78*cos((hour-6.)/24.*TAU)
	# east (+x) in the morning, south (+z) at noon, west in the evening. The moon follows the same road,
	# high enough to reach the streets.
	var direction=Vector3(side+.1,maxf(.19,alt*.95+.08),.5) if alt>SWAP else Vector3(.1-side,.8,.5)
	sun.look_at(-direction)

func set_time(h:float):
	hour=fposmod(h,24.)
	var alt=height_of_sun()
	day=smoothstep(-.17,.16,alt)
	var noon=smoothstep(.02,.75,alt)
	var low=1.-smoothstep(0.,.36,absf(alt-.03)) # sunrise and sunset have colours of their own
	aim()
	if alt>SWAP:
		base_color=Color("ffbd8a").lerp(Color("fff1dc"),smoothstep(.1,.5,alt)).lerp(Color("ff9a58"),low*.8)
		base_energy=lerpf(3.4+noon*.8,3.3,low)*smoothstep(SWAP,.08,alt)
	else:
		base_color=Color("8ea6e8")
		base_energy=.62*smoothstep(SWAP,SWAP-.14,alt)
	env.ambient_light_energy=lerpf(lerpf(7.,.8,day),1.25,low)
	base_haze=Color("2b3150").lerp(Color("f2cfb4").lerp(Color("b3d1ec"),noon),day).lerp(Color("f39a72"),low)
	# Under cloud the light comes from everywhere, grey, and the sun is a paler patch at most.
	var grey=Color("20263a").lerp(Color("b4bdc8").lerp(Color("5f6873"),gloom),day).lerp(Color("a58f92"),low*.35*(1.-gloom))
	base_haze=base_haze.lerp(grey,cover)
	base_energy*=1.-cover*lerpf(.72,.93,gloom)
	base_color=base_color.lerp(Color("dfe6f0"),cover*.8*day)
	env.ambient_light_energy*=lerpf(1.,lerpf(1.25,1.1,gloom),cover)
	sk.set_shader_parameter("cover",cover)
	sk.set_shader_parameter("grey",grey)
	sk.set_shader_parameter("horizon",base_haze)
	sk.set_shader_parameter("mid_color",Color("1d2748").lerp(Color("a9b6d2").lerp(Color("7fb2e8"),noon),day).lerp(Color("a9789c"),low))
	sk.set_shader_parameter("top_color",Color("0b1330").lerp(Color("45639c").lerp(Color("2560b2"),noon),day).lerp(Color("30427f"),low))
	sk.set_shader_parameter("ground",Color("3d352f").lerp(Color("7d766e").lerp(Color("8f918c"),noon),day))
	sk.set_shader_parameter("day",day)
	# in the sky the sun does go under
	sk.set_shader_parameter("sunlight",Vector3(.78*cos((hour-6.)/24.*TAU)+.1,alt*.95+.08,.5).normalized())
	base_mist=lerpf(.0036,.0014+.0016*(1.-noon),day)
	env.volumetric_fog_ambient_inject=lerpf(.23,.12,day)
	env.volumetric_fog_albedo=Color(.92,.95,1.).lerp(Color(1.,.93,.84),(1.-noon)*day)
	_canopy.density=lerpf(.0014,.006,day)*(1.-cover*.44)
	sun.light_volumetric_fog_energy=lerpf(.6,1.12,day)
	# lamps, signs and windows bloom at night; in daylight only what is truly bright
	env.glow_hdr_threshold=lerpf(1.02,3.,day) # sunlit white paint stays under it
	env.glow_intensity=lerpf(.85,.5,day)
	env.adjustment_color_correction=_cube(alt)
	_shown=-1.
	tick(0.,0.,0.)

# The colour grade as a lookup cube: soft contrast, cool shadows, warm lights, calmer greens; bluer at night.
func _cube(alt:float)->ImageTexture3D:
	var first=roundi(-.17*GRADES)
	var step=clampi(roundi(alt*GRADES),first,roundi(.75*GRADES))
	if !_grades.has(step):
		var slices=_baked[step-first] if _bake>=0 and WorkerThreadPool.is_task_completed(_bake) else _grade(step/float(GRADES))
		var cube=ImageTexture3D.new()
		cube.create(Image.FORMAT_RGB8,slices.size(),slices.size(),slices.size(),false,slices)
		_grades[step]=cube
	return _grades[step]

static func _grade(alt:float)->Array[Image]:
	const N=20
	var day=smoothstep(-.17,.16,alt)
	var noon=smoothstep(.02,.75,alt)
	var slices:Array[Image]=[]
	var warm=lerpf(.35,1.,day)*(1.-.45*noon)
	for b in N:
		var data=PackedByteArray()
		data.resize(N*N*3)
		var at=0
		for g in N:
			for r in N:
				# texel centres, except the ends, which must stay pure black and white
				var c=Vector3(r,g,b)
				for i in 3:c[i]=0. if c[i]==0. else (1. if c[i]==N-1 else (c[i]+.5)/N)
				c=c.lerp(c*c*(Vector3.ONE*3.-2.*c),lerpf(-.12,.17,day))
				var l=c.dot(Vector3(.2126,.7152,.0722))
				var leaf=maxf(0.,c.y-maxf(c.x,c.z))
				c+=Vector3(.16,-.17,.02)*leaf
				c+=Vector3(-.016,.002,.024)*(1.-l)*(1.-l)*minf(1.,l*9.+.25)*lerpf(1.5,1.,day)
				c+=Vector3(.05,.018,-.042)*l*l*(1.-l*.55)*warm
				for i in 3:
					data[at]=clampi(roundi(c[i]*255.),0,255)
					at+=1
		slices.append(Image.create_from_data(N,N,false,Image.FORMAT_RGB8,data))
	return slices

func set_quality(q):
	quality=q
	sun.shadow_enabled=q>0
	sun.directional_shadow_max_distance=[60,110,300,420][q] # rooftops seen from the air need theirs too
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q>=2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	RenderingServer.directional_shadow_atlas_set_size([1024,2048,4096,4096][q],true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,RenderingServer.SHADOW_QUALITY_SOFT_LOW,RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	env.glow_enabled=q>0
	env.volumetric_fog_enabled=q>=2
	RenderingServer.environment_set_volumetric_fog_volume_size(64 if q==2 else 96,64)

var clear:=0. # 1 lifts the distance haze for a shot from far away

func tick(dt,storm,_pulse,ascended=false,height:=0.):
	env.fog_density=1.-.9*clear*(1.-deep)
	# The mist lies in the streets. Without this the view from the air was a white wall.
	env.volumetric_fog_density=(base_mist+.0022*rain)*exp(-maxf(0.,height-4.)/22.)
	# Updating a sky also rebuilds its lighting cube. Only change it during transitions.
	blood_mix=move_toward(blood_mix,1. if ascended else 0.,dt*1.12)
	var level=snappedf(blood_mix,.0625)
	if level!=_blood:
		_blood=level
		sk.set_shader_parameter("blood_moon",level)
		_shown=-1.
	storm_mix=move_toward(storm_mix,storm,dt*1.25)
	env.tonemap_exposure=brightness
	env.background_energy_multiplier=1.+1.6*flash # sky, its light and its reflections together
	env.fog_light_energy=1.+1.1*flash
	if deep!=_sunk:_shown=-1.
	_sunk=deep
	if storm_mix==_shown:return
	_shown=storm_mix
	sun.light_color=base_color.lerp(Color("ff416d"),storm_mix*.8)
	sun.light_energy=base_energy*(1.-.34*storm_mix)
	env.fog_light_color=base_haze.lerp(Color("a81c35"),blood_mix)
	env.fog_depth_curve=1.2
	env.fog_sky_affect=deep
	env.volumetric_fog_sky_affect=deep
	env.fog_depth_begin=lerpf(75.,25.,rain)
	env.fog_depth_end=lerpf(lerpf(1180.,760.,storm_mix),640.,rain)
	if deep>0.:
		env.fog_light_color=Color("0c4f5e")*lerpf(.07,1.,day)*(1.-.45*gloom)
		env.fog_depth_begin=0.
		env.fog_depth_end=78.
		env.fog_depth_curve=.7
