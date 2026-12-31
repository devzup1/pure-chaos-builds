extends RefCounted
## Draws one of everything the cutscenes and big spells will need, behind the loading screen. The graphics driver
## builds a shader the first time something is drawn with it; on a slow machine that froze the scenes for seconds.
const FEW:=8 # hidden things shown in one frame
const EDGE:=16384. # a margin that keeps a thing in the picture wherever it stands
var g
var plan:Array[Callable]=[]
var done:=0
var kept:=[] # [object, property, value] to put back once the frame is drawn

func _init(game):
	g=game
	var red:Color=g.fx.CRIMSON
	for mode in [0,4,6,7,9]:plan.append(_spell.bind(func(at):g.fx.orb("warm%d"%mode,at,1.,mode)))
	plan.append(_spell.bind(func(at):g.fx.beam("warmbeam",at,at+Vector3.UP*3.,.3,red)))
	plan.append(_spell.bind(func(at):g.fx.strike("warmstrike",at,Vector3.UP,2.,red)))
	plan.append(_spell.bind(func(at):g.fx.aura("warmaura",at,Vector2.ONE*2.,red)))
	plan.append(_spell.bind(func(at):g.fx.cataclysm("warmcloud",at,1.,1.,red)))
	plan.append(_spell.bind(func(at):g.fx.cataclysm("warmball",at,1.,1.,red,1.,470.,0.,1.,1.,1.)))
	plan.append(_spell.bind(_embers))
	if g.combat and !g.doom_selected:
		plan.append(_spell.bind(func(at):g.wanted.boss.gamma.warm(at)))
		plan.append(func():g.wanted.boss.gamma.clear())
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
	var hidden:=[]
	for n in g.find_children("*","VisualInstance3D",true,false):
		if !n.is_visible_in_tree() or _empty(n):hidden.append(n)
	for i in range(0,hidden.size(),FEW):plan.append(_bare.bind(hidden.slice(i,i+FEW)))
	if g.combat and g.doom_selected and g.wanted.boss.unit:
		var shell:MeshInstance3D=g.wanted.boss.rig.flash_shell
		plan.append(func():
			_keep(shell.material_override,"shader",preload("res://doom_crust.gdshader"))
			_bare([shell]))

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
	undo()
	for key in g.fx.auras.keys():
		if key.begins_with("warm"):
			g.fx.auras[key].queue_free()
			g.fx.auras.erase(key)
	plan.clear()

func share()->float:return float(done)/plan.size()

func undo():
	for i in range(kept.size()-1,-1,-1):
		if is_instance_valid(kept[i][0]):kept[i][0].set(kept[i][1],kept[i][2])
	kept.clear()

func _keep(o:Object,what:String,now):
	kept.append([o,what,o.get(what)])
	o.set(what,now)

func _empty(n:Node)->bool:return n is MultiMeshInstance3D and n.multimesh!=null and n.multimesh.visible_instance_count==0

## Hidden things, shown for this one frame.
func _bare(things:Array):
	for n in things:
		if !is_instance_valid(n):continue
		if _empty(n) and n.multimesh.instance_count>0:_keep(n.multimesh,"visible_instance_count",1)
		if n is GeometryInstance3D:_keep(n,"extra_cull_margin",EDGE)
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

func _stream(at:Vector3):
	var limbs:=PackedVector3Array()
	for i in 20:limbs.append(at+Vector3.UP*i*.1)
	g.fx.stream("warmstream",limbs,at+Vector3.UP*3.,Vector3.RIGHT,g.fx.CRIMSON,g.fx.GOLD,1.)

## The scenes throw the background out of focus. The camera sets this anew every frame, so it has to go in last.
func _blur():
	# a named function: a lambda that no frame ever calls (a minimised window) crashes the engine when it closes
	if !RenderingServer.frame_pre_draw.is_connected(_soften):RenderingServer.frame_pre_draw.connect(_soften,CONNECT_ONE_SHOT)

func _soften():_keep(g.lens,"dof_blur_far_enabled",true)
