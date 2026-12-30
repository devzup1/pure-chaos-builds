extends RefCounted
## How the 3D picture is scaled: the quality preset's own way, AMD FSR 2.2 (part of Godot)
## or NVIDIA DLSS (the add-on in addons/latency_upscaling, on GeForce RTX cards).
const NAMES=["Standard","AMD FSR 2.2","NVIDIA DLSS"]
const MODES=["Native","Quality","Balanced","Performance","Ultra performance"]
const SHARE=[1.,.667,.588,.5,.333] # of the width and height; DLSS picks almost the same sizes

static func addon()->Object:
	return Engine.get_singleton("LatencyUpscaling") if Engine.has_singleton("LatencyUpscaling") else null

static func has_dlss()->bool:
	var a=addon()
	return a!=null and a.is_dlss_supported()

## The choice that will really run. A preference file may come from another computer.
static func usable(kind:int)->int:
	return 1 if kind==2 and !has_dlss() else clampi(kind,0,2)

## Apply a single set of viewport options. DLSS owns Godot's FSR2 slot until
## the add-on returns it after drawing. Retry the latest selection then.
static func apply(view:Viewport,kind:int,mode:int,quality:int,traced:bool)->bool:
	kind=usable(kind)
	var a=addon()
	if a:
		if kind==2:
			a.dlss_quality=mode+1
			a.dlss_enabled=true
		else:
			a.dlss_enabled=false
			if a.get_status().upscaling.viewport_taken_over:return false
	if kind==0 and !traced:
		view.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR if quality<2 else Viewport.SCALING_3D_MODE_BILINEAR
		view.scaling_3d_scale=[.6,.77,1.,1.][quality]
		view.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][quality]
		view.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
		return true

	view.msaa_3d=Viewport.MSAA_DISABLED
	view.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	# The add-on selects its own exact DLSS render size. Standard with ray
	# tracing still uses native FSR2 for the temporal filter.
	if kind!=2:
		view.scaling_3d_scale=SHARE[mode] if kind==1 else 1.
		view.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR2
	return true

## A blink or a new shot: nothing of the old picture belongs in the new one.
static func cut():
	var a=addon()
	if a:a.reset_dlss_history()
