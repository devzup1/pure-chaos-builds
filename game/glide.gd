extends RefCounted
## The game moves on sixty times a second, and a screen can show more pictures than that. Each picture is placed between
## the last two updates, so motion is even at any frame rate. Before the next update everything goes back to where the
## game left it, so no rule of the game ever sees these places.
const JUMP:=5.          # metres in one update. Further, and it was put somewhere else: no gliding there
const FILM:=70.          # the same in a filmed scene, where only a cut puts anything somewhere else
const TURN:=.82         # the camera turning by more than this cosine in one update is a cut
const NEAR:=4.          # effects this near to her move with her, further than FAR they stay in the world
const FAR:=13.
var g
var on:=true
var part:=1.            # where this picture lies between the last two updates
var street:=1.          # the same for the crowd, which may skip an update
var rubble:=1.          # and for loose things in the city
var slip:=Vector3.ZERO  # how far from her true place she is shown
var view:=[]            # set by the follow camera: pivot, arm and turn as seen along the aim. Empty for a filmed scene
var cut:=false
var _held:=[null,null]  # the charge in her hands, seen from her
var _moving:={}         # node: [before, now, shown, was visible]
var _views:=[[],[]]
var _fov:=[62.,62.,62.]
var _carried:=[]        # lamps and glows moved along with her: [node, true place]
var _limbs:={}          # skeleton: its Limbs
var _crowd:=[1,0]       # updates behind the last move of the crowd, and since
var _loose:=[1,0]       # the same for the loose things
var _steps:=0           # updates since the last picture
var _due:=0             # when the next picture should leave, in microseconds

## A skeleton as the renderer has it, hair and cloth included.
class Limbs:
	var pose:RID
	var used:=PackedInt32Array()
	var was:Array[Transform3D]=[]
	var now:Array[Transform3D]=[]
	var fresh:=false
	var span:=1

func setup(game):
	g=game
	var args:=OS.get_cmdline_user_args()
	on="--smooth" in args or !("--verify" in args)
	# the engine would bend the clock to give every picture whole updates; this needs the true time
	if !on:return
	Engine.physics_jitter_fix=0.
	RenderingServer.frame_pre_draw.connect(_pace)

## The engine's own limit waits before an update, and the update then delays its picture: at 144 a second they left after
## 3 and 12 milliseconds by turns. This waits when the picture is ready, so they leave at even intervals.
func _pace():
	var limit:=Engine.max_fps
	if limit<=0 or !g.ready_for_input:return
	var gap:=1000000/limit
	var now:=Time.get_ticks_usec()
	var left:=_due-now
	if left>0 and left<=gap:
		if left>2500:OS.delay_usec(left-1500) # it may sleep a millisecond too long
		while Time.get_ticks_usec()<_due:pass
		now=_due
	# after a late one the next may come a little sooner, never at once
	_due=now+gap-clampi(-left,0,gap/8)

func moved_street(crowd:bool,loose:bool):
	for m in [[_crowd,crowd],[_loose,loose]]:
		if m[1]:m[0].assign([m[0][1]+1,0])
		else:m[0][1]+=1

## Before an update or an input: everything back to its true place.
func back():
	for n in _moving:
		if is_instance_valid(n):
			var m:Array=_moving[n]
			if n.transform==m[2]:n.transform=m[1] # unless somebody has moved it since
	if g.camera.fov==_fov[2]:g.camera.fov=_fov[1]
	for c in _carried:
		if is_instance_valid(c[0]):c[0].position=c[1]
	_carried.clear()

## After an update: remember where everything is.
func mark():
	if !on:return
	_steps+=1
	var list:=[g.hero,g.camera]
	var boss=g.wanted.boss
	if boss.unit:
		list.append(boss.unit)
		list.append_array([boss.banner,boss.wall])
	list.append_array(g.wanted.units)
	for e in g.magic.arts.echoes:list.append(e.node)
	var film:bool=g.wanted.boss.filming()
	if film:list.append_array(g.fx.auras.values())
	var jump:=FILM if film else JUMP
	var kept:={}
	for n in list:
		if !is_instance_valid(n):continue
		var t:Transform3D=n.transform
		var m:Array=_moving.get(n,[t,t,t,false])
		m[0]=m[1]
		m[1]=t
		if !m[3] or m[0].origin.distance_squared_to(t.origin)>jump*jump or (film and cut):m[0]=t
		m[2]=t
		m[3]=n.visible
		kept[n]=m
	_moving=kept
	_views=[_views[1],view]
	_held=[_held[1],g.magic.held]
	_fov=[_fov[1],g.camera.fov,g.camera.fov]
	var c:Array=_moving[g.camera]
	if cut or c[0].basis.z.dot(c[1].basis.z)<TURN or c[0]==c[1]:
		c[0]=c[1]
		_views[0]=view
		_fov[0]=_fov[1]
	cut=false

## Before a picture.
func show():
	if !on:return
	back()
	var steps:=_steps
	_steps=0
	part=Engine.get_physics_interpolation_fraction()
	street=minf((_crowd[1]+part)/_crowd[0],1.) # evenly over all the updates it rests
	rubble=clampf(1.+(_loose[1]-1.+part)/_loose[0],0.,1.)
	for n in _moving:
		if !is_instance_valid(n) or !n.visible:continue
		var m:Array=_moving[n]
		if n.transform!=m[1]: # moved by an input or a page change
			m[0]=n.transform
			m[1]=m[0]
			if n==g.camera:_views=[[],[]]
		if m[0]!=m[1]:n.transform=m[0].interpolate_with(m[1],part)
		m[2]=n.transform
	if _fov[0]!=_fov[1]:
		g.camera.fov=lerpf(_fov[0],_fov[1],part)
		_fov[2]=g.camera.fov
	if g.page=="play" and !_views[1].is_empty():_aim()
	_effects()
	for s in [g.hero.outfit.sk if g.hero.outfit else null,g.wanted.boss.rig.skeleton if g.wanted.boss.unit and g.wanted.boss.unit.visible else null]:
		if s:_pose(s,steps)

## The follow camera takes the aim fresh for every picture, so looking around never waits for an update.
func _aim():
	var b:Array=_views[1]
	var a:Array=_views[0] if _views[0] else b
	if a[0].distance_squared_to(b[0])>JUMP*JUMP:a=b
	var aim:Basis=Basis(Vector3.UP,g.yaw)*Basis(Vector3.RIGHT,g.pitch)
	var pivot:Vector3=a[0].lerp(b[0],part)
	var at:Vector3=pivot+aim*a[1].lerp(b[1],part)
	var hit:Dictionary=g.trace(pivot,at)
	if hit:at=hit.position+(pivot-hit.position).normalized()*.21
	if pivot.distance_to(at)<.39:at=pivot+aim.z*.26
	g.camera.transform=Transform3D(aim*a[2].slerp(b[2],part),at)
	_moving[g.camera][2]=g.camera.transform

## Magic is placed around where she truly is. Near her it moves along with the picture of her.
func _effects():
	var fx=g.fx
	var host=g.magic.host
	var at:Vector3=g.hero.position
	slip=at-_moving[g.hero][1].origin if _moving.has(g.hero) else Vector3.ZERO
	if host:
		at=host.between(street).origin
		slip=at-host.position
	var wide:=1. # a scene is filmed from further off
	var boss=g.wanted.boss
	if boss.filming() and _moving.has(boss.unit):
		var his:Vector3=boss.unit.position-_moving[boss.unit][1].origin
		if his.length_squared()>slip.length_squared():
			slip=his
			at=boss.unit.position
			wide=9.
	at-=slip-Vector3.UP
	RenderingServer.global_shader_parameter_set("slip",Vector4(slip.x,slip.y,slip.z,0.))
	RenderingServer.global_shader_parameter_set("slip_at",Vector4(at.x,at.y,at.z,wide))
	var held:=Vector3.ZERO
	if _held[0]!=null and _held[1]!=null:
		held=(_held[0]-_held[1])*(1.-part)
		var spot:Vector3=at-Vector3.UP+_held[1]
		RenderingServer.global_shader_parameter_set("held_at",Vector4(spot.x,spot.y,spot.z,0.))
	RenderingServer.global_shader_parameter_set("held",Vector4(held.x,held.y,held.z,0.))
	for pool in [fx.sparks,fx.puffs]:pool.look.set_shader_parameter("now",fx.time-(1.-part)*fx.pace)
	if slip.length_squared()+held.length_squared()<.000004:return
	for o in fx.lights+fx.auras.values():
		if !o.visible or _moving.has(o):continue
		var w:=1.-smoothstep(NEAR*wide,FAR*wide,o.position.distance_to(at))
		if w<=0.:continue
		_carried.append([o,o.position])
		o.position+=slip*w
		if held and o==fx.auras.get("charge"):o.position+=held

func _pose(s:Skeleton3D,steps:int):
	var l:Limbs=_limbs.get(s)
	if !l:
		for old in _limbs.keys():
			if !is_instance_valid(old):_limbs.erase(old)
		l=_study(s)
		_limbs[s]=l
	if l.used.is_empty():return
	var RS:=RenderingServer
	if steps>0:
		l.was=l.now
		if l.fresh:
			var read:Array[Transform3D]=[]
			for i in l.used:read.append(RS.skeleton_bone_get_transform(l.pose,i))
			l.now=read
			l.fresh=false
			l.span=steps
	if l.was.size()!=l.used.size() or l.now.size()!=l.used.size():return
	var f:=1.-(1.-part)/l.span
	var was:=l.was
	var now:=l.now
	for k in l.used.size():
		var p:=was[k]
		var q:=now[k]
		var x:=p.basis
		var y:=q.basis
		RS.skeleton_bone_set_transform(l.pose,l.used[k],Transform3D(x.x.lerp(y.x,f),x.y.lerp(y.y,f),x.z.lerp(y.z,f),p.origin.lerp(q.origin,f)))

## Only bones that carry part of the model are worth moving: about half of a costume's.
func _study(s:Skeleton3D)->Limbs:
	var l:=Limbs.new()
	var used:={}
	for m:MeshInstance3D in s.find_children("*","MeshInstance3D",true,false):
		var skin:=m.get_skin_reference()
		if !m.mesh or !skin:continue
		l.pose=skin.get_skeleton() # the parts of these models share one skin
		for j in m.mesh.get_surface_count():
			var a:Array=m.mesh.surface_get_arrays(j)
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES] else PackedInt32Array()
			var weights=a[Mesh.ARRAY_WEIGHTS]
			for k in bones.size():
				if weights[k]>.004:used[bones[k]]=true
	if l.pose.is_valid() and RenderingServer.skeleton_get_bone_count(l.pose)>0:l.used=PackedInt32Array(used.keys())
	s.skeleton_updated.connect(func():l.fresh=true)
	return l
