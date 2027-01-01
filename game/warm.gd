extends RefCounted
## Draws one of everything the cutscenes and big spells will need, behind the loading screen. The graphics driver
## builds a shader the first time something is drawn with it; on a slow machine that froze the scenes for seconds.
const FEW:=64 # hidden things shown in one frame
const EDGE:=16384. # a margin that keeps a thing in the picture wherever it stands
var g
var plan:Array[Callable]=[]
var done:=0
var showing_glass:=false
var showing_echo:=false
var saved_hour:=-1.
var temporary:Node3D
var pending:=false
var kept:=[] # [object, property, value] to put back once the frame is drawn

func _init(game):
	g=game
	if g.invisible:
		# Render both transparent clothing and glass alone on the live skeleton.
		# A hidden mesh with cover=0 discards every pixel.
		plan.append(_glass.bind(.55))
		plan.append(_glass.bind(1.))
		if RenderingServer.get_rendering_device():plan.append(_decoy)
	elif RenderingServer.get_rendering_device():plan.append(_echo)
	plan.append(_overlays)
	plan.append(_rubble)
	var red:Color=g.fx.CRIMSON
	for mode in [0,1,4,6,7,9]:plan.append(_spell.bind(func(at):g.fx.orb("warm%d"%mode,at,1.,mode)))
	plan.append(_spell.bind(func(at):g.fx.beam("warmbeam",at,at+Vector3.UP*3.,.3,red)))
	plan.append(_spell.bind(func(at):g.fx.strike("warmstrike",at,Vector3.UP,2.,red)))
	plan.append(_spell.bind(func(at):g.fx.aura("warmaura",at,Vector2.ONE*2.,red)))
	plan.append(_spell.bind(func(at):g.fx.cataclysm("warmcloud",at,1.,1.,red)))
	plan.append(_spell.bind(func(at):g.fx.cataclysm("warmball",at,1.,1.,red,1.,470.,0.,1.,1.,1.)))
	plan.append(_spell.bind(_embers))
	if g.combat and !g.doom_selected:
		plan.append(_spell.bind(func(at):g.wanted.boss.gamma.warm(at)))
		plan.append(func():g.wanted.boss.gamma.clear())
	if g.invisible:plan.append(_spell.bind(func(at):g.sue.look.warm(at)))
	plan.append(_spell.bind(_stream))
	plan.append(_spell.bind(_threads))
	# Use the live pool keys so these meshes and materials survive end().
	# Keep the first spell from creating the whole storm in one frame.
	for first in [0,5]:plan.append(_spell.bind(_storm.bind(first)))
	plan.append(_spell.bind(_vortex))
	for start in [0,3]:plan.append(_spell.bind(_shots.bind(start)))
	plan.append(_spell.bind(func(at):
		g.fx.puff(at,Vector3.UP,1.,.1,Color.WHITE,.6,1.)
		for i in 3:g.fx.smoke(at,Vector3.UP,1.,.1,Color.WHITE,.6)
		g.fx.start(0.))) # draws what the lines above have started
	if g.quality>=2:plan.append(_blur)
	# the bosses, their props, and the people, cars and street furniture nobody has met yet
	var kit=g.city.kit
	for i in kit._slots.size():
		if kit._slots[i]!=null or !kit._meshes[i/3][i%3]:continue
		var slot=kit._mesh_slot(i)
		slot.multimesh.visible_instance_count=0
		slot.hide()
	var hidden:=[]
	for n in g.find_children("*","VisualInstance3D",true,false):
		if !(n is GeometryInstance3D or n is ReflectionProbe):continue
		if g.invisible and n in g.sue.glass:continue
		if !n.is_visible_in_tree() or n is MultiMeshInstance3D:hidden.append(n)
	for i in range(0,hidden.size(),FEW):
		var batch:=hidden.slice(i,i+FEW)
		plan.append(_batch.bind(batch,false))
		plan.append(_batch.bind(batch,true))
	if g.combat:
		for offset in [-1.,0.,1.]:plan.append(_patrol.bind(offset))
	if g.combat and g.doom_selected and g.wanted.boss.unit:
		var shell:MeshInstance3D=g.wanted.boss.rig.flash_shell
		plan.append(func():
			_keep(shell.material_override,"shader",preload("res://doom_crust.gdshader"))
			_bare([shell]))
	# Draw real street, skyline and waterfront passes. A shader drawn in the
	# reflection viewport can need a different pipeline from the main view.
	for eye in [Vector3(0.,3.,21.),Vector3(6.,18.,27.),Vector3(130.,100.,140.),Vector3(328.,4.,75.),Vector3(331.,6.,83.),Vector3(354.,-6.,85.)]:
		plan.append(_view.bind(eye,false))
		plan.append(_view.bind(eye,true))
	plan.append(_spray)

# Population, debris and water update in _process, after SceneTree.process_frame.
# Submit the sample after those writes so it actually reaches the renderer.
func queue_step()->bool:
	if pending:return true
	if done>=plan.size():return false
	if RenderingServer.get_rendering_device()==null:return step()
	pending=true
	_present.call_deferred()
	return true

func _present():
	if !pending:return
	pending=false
	if is_instance_valid(g):step()

## One step a frame, so the bar moves. False when nothing is left.
func step()->bool:
	undo()
	if done>=plan.size():return false
	plan[done].call()
	done+=1
	if !RenderingServer.frame_post_draw.is_connected(undo):RenderingServer.frame_post_draw.connect(undo,CONNECT_ONE_SHOT)
	return true

## Clears up. The steps hold on to this object, so without it none would ever be freed.
func end():
	pending=false
	if RenderingServer.frame_post_draw.is_connected(undo):RenderingServer.frame_post_draw.disconnect(undo)
	undo()
	for key in g.fx.auras.keys():
		if key.begins_with("warm"):
			g.fx.auras[key].queue_free()
			g.fx.auras.erase(key)
	plan.clear()

func share()->float:return float(done)/plan.size()

func undo():
	if saved_hour>=0.:
		if is_instance_valid(g):g.set_hour(saved_hour)
		saved_hour=-1.
	if showing_echo:
		showing_echo=false
		if is_instance_valid(g):g.magic.arts._drop_echoes()
	if is_instance_valid(temporary):
		temporary.hide()
		temporary.queue_free()
		temporary=null
	if showing_glass:
		showing_glass=false
		if is_instance_valid(g):g.sue._fade()
	for i in range(kept.size()-1,-1,-1):
		if is_instance_valid(kept[i][0]):kept[i][0].set(kept[i][1],kept[i][2])
	kept.clear()

func _glass(cover:float):
	showing_glass=true
	g.sue._fade(cover)

func _decoy():
	temporary=preload("res://hero.gd").new()
	g.add_child(temporary)
	temporary.build(g.skin_index)
	temporary.transform=g.hero.transform

func _echo():
	var arts=g.magic.arts
	if !arts.echoes.is_empty():return
	arts._echo(0)
	showing_echo=true

func _overlays():
	for item in [g.sea._glass,g.shock._copy,g.shock._pane]:_keep(item,"visible",true)

func _rubble():
	# Match the vertex format and instance data of a falling building without
	# touching any building or starting a collapse.
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.use_custom_data=true
	mm.mesh=g.city._fractured
	mm.instance_count=1
	mm.set_instance_transform(0,Transform3D.IDENTITY)
	var sample:=MultiMeshInstance3D.new()
	sample.multimesh=mm
	sample.material_override=g.city._trim
	g.add_child(sample)
	sample.global_position=g.camera.global_position-g.camera.global_basis.z*5.
	temporary=sample

func _batch(things:Array,lit:bool):
	_bare(things)
	if lit:
		var lamp:OmniLight3D=g.fx.lights[0]
		_keep(lamp,"global_position",g.camera.global_position)
		_keep(lamp,"omni_range",64.)
		_keep(lamp,"light_energy",2.)
		_keep(lamp,"visible",true)
		lamp.force_update_transform()
	if g.quality>=2:_keep(g.mirror,"render_target_update_mode",SubViewport.UPDATE_ONCE)

func _patrol(offset:float):
	# A stationary mesh can skip the motion-vector pass. Move the actual
	# parked models across the camera without starting a pursuit.
	var view:Transform3D=g.camera.global_transform
	if g.quality>=2:
		_keep(g.mirror.lens,"global_transform",view)
		g.mirror.lens.force_update_transform()
		g.mirror._last_road=-10
	for unit in g.wanted.units:
		_keep(unit,"global_position",view*Vector3((unit.slot-2)*6.+offset,2.,-23.-offset*3.))
		_keep(unit,"visible",true)
		unit.force_update_transform()
		for part in unit.get_children():
			if part is MeshInstance3D:
				_keep(part,"ignore_occlusion_culling",true)
				part.force_update_transform()
	var models:=[]
	for pool in g.wanted._guns.values()+g.wanted._turret+g.wanted._barrel:
		models.append(pool[2])
	_batch(models,offset>0.)

func _view(eye:Vector3,lit:bool):
	var target:=Vector3(0.,1.,0.) if eye.x<300. else Vector3(311.,-2.,78.)
	var view:=Transform3D(Basis.looking_at(eye.direction_to(target)),eye)
	_keep(g.camera,"global_transform",view)
	g.camera.force_update_transform()
	if lit:
		saved_hour=g.lighting.hour
		g.set_hour(21.)
	if lit and !g.pop._lamps.is_empty():
		_keep(g.pop._beams,"visible_instance_count",1)
		for lamp in g.pop._lamps[0]:
			_keep(lamp,"global_transform",view)
			_keep(lamp,"light_energy",3.)
			_keep(lamp,"visible",true)
			lamp.force_update_transform()
	if g.quality>=2 and eye.y>0.:
		var mirror=g.mirror
		mirror.tick(g.camera)
		mirror._last_road=-10 # force a fresh projection for the restored camera
		mirror.lens.force_update_transform()
	if eye.x>300.:
		_keep(g.sea._patch,"global_position",Vector3(eye.x,g.city.SEA,eye.z))
		g.sea._patch.force_update_transform()
		_keep(g.sea._mist,"visible_instance_count",1)
		_bare([g.sea._patch,g.sea._spray,g.sea._geyser,g.sea._boil])

func _spray():
	# An idle emitter skips particle processing. Exercise the real draw and
	# process materials using disposable emitters, with no live splashes.
	temporary=Node3D.new()
	g.add_child(temporary)
	for emitter in [g.sea._spray,g.sea._splashes[0],g.sea._geyser,g.sea._boil]:
		var sample:=GPUParticles3D.new()
		sample.amount=4
		sample.process_material=emitter.process_material
		sample.draw_pass_1=emitter.draw_pass_1
		sample.cast_shadow=emitter.cast_shadow
		sample.layers=emitter.layers
		sample.preprocess=.1
		temporary.add_child(sample)
		sample.global_position=g.camera.global_position-g.camera.global_basis.z*4.
		sample.emitting=true

func _keep(o:Object,what:String,now):
	kept.append([o,what,o.get(what)])
	o.set(what,now)

func _empty(n:Node)->bool:return n is MultiMeshInstance3D and n.multimesh!=null and n.multimesh.visible_instance_count==0

## Hidden things, shown for this one frame.
func _bare(things:Array):
	for n in things:
		if !is_instance_valid(n):continue
		if _empty(n) and n.multimesh.instance_count>0:_keep(n.multimesh,"visible_instance_count",1)
		if n is GeometryInstance3D:
			_keep(n,"extra_cull_margin",EDGE)
			_keep(n,"ignore_occlusion_culling",true)
		elif n is ReflectionProbe:_keep(n,"size",Vector3.ONE*2000.)
		var up:Node=n
		while up is Node3D and up!=g:
			if !up.visible:_keep(up,"visible",true)
			up=up.get_parent()

func _spell(cast:Callable):
	_keep(g.fx,"blind",false)
	g.fx.start(0.)
	cast.call(g.camera.global_position-g.camera.global_basis.z*6.)
	g.fx.finish()

func _embers(at:Vector3):
	g.fx.erupt(at,2.,.1)
	g.fx.snap(at,2.,.1)
	g.fx.start(0.) # hides what was drawn before it
	g.fx.core("warmcore",at,.5)
	g.fx.comet("warmcomet",at,g.camera.global_basis.x,3.,.5)
	g.fx.seal(at,1.,Vector3.UP,.05,g.fx.SCARLET)

func _storm(at:Vector3,first:int):
	for i in range(first,mini(first+5,10 if g.quality>0 else 6)):
		g.fx.orb("storm"+str(i),at+Vector3.RIGHT*(i-first-2)*.6,.35,4)

func _vortex(at:Vector3):
	g.fx.orb("star",at,.5,5)
	g.fx.orb("well",at,.7,0)
	for i in 2:g.fx.orb("w"+str(i),at,.5,6)
	for i in [2,3,4,6][g.quality]:g.fx.orb("r"+str(i),at,.5,3)

func _shots(at:Vector3,first:int):
	for i in range(first,first+3):
		var pos:=at+Vector3.UP*(i-first-1)*.6
		g.fx.core("shot"+str(i),pos,.2)
		g.fx.comet("tail"+str(i),pos,g.camera.global_basis.x,1.5,.3)

func _threads(at:Vector3):
	g.fx.lightning(at,at+Vector3.UP*3.,.2,g.fx.CRIMSON,.1)
	g.fx.burst(at,2.,g.fx.CRIMSON,0,.1)
	g.fx.spire(at,2.,3.,g.fx.CRIMSON,.1)
	g.fx.wave(at,4.,g.fx.CRIMSON,.1)
	g.fx.flash(at,1.)
	g.fx.start(0.)
	g.fx.ribbon(PackedVector3Array([at,at+Vector3.UP,at+Vector3.RIGHT]),.08)
	g.fx.ribbon(PackedVector3Array([at,at+Vector3.UP,at+Vector3.RIGHT]),.08,g.fx.GOLD,.9,false)

func _stream(at:Vector3):
	var limbs:=PackedVector3Array()
	for i in 20:limbs.append(at+Vector3.UP*i*.1)
	g.fx.stream("warmstream",limbs,at+Vector3.UP*3.,Vector3.RIGHT,g.fx.CRIMSON,g.fx.GOLD,1.)

## The scenes throw the background out of focus. The camera sets this anew every frame, so it has to go in last.
func _blur():
	_keep(g.lens,"dof_blur_far_enabled",true)
