extends Node3D
## Starlake. Every building has a real, walkable ground floor. Upper storeys are single boxes with a
## window shader until something breaks them open or the lift goes there; then that storey is built.
## All dimensions are metres. Pavements are at y 0, roads at y -0.15.

const Rubble := preload("res://rubble.gd")
const Rooms := preload("res://rooms.gd")
const Shore := preload("res://shore.gd")
const Beach := preload("res://beach.gd")
enum { MASS, EDGE, DETAIL, POLE, GLASS, ROUND, BARREL, AD }
const PARKS := [Vector2i(0,0), Vector2i(2,1), Vector2i(-3,2), Vector2i(-2,-3), Vector2i(3,-4), Vector2i(0,3), Vector2i(-4,-2), Vector2i(4,3), Vector2i(-5,-5), Vector2i(14,0), Vector2i(12,2), Vector2i(16,-3)]
const STOREY := 3.3
const GROUND := 4.5
const ROAD_Y := -0.15
const SEA := -2.4
const BED := -24.0
const HIDDEN_BY_WATER := SEA-9. # water.gdshader stops showing submerged objects at this depth
const SEAWAY := Rect2(-600,-600,1920,1200) # how far out Wanda can go
const HOME := Rect2(-312,-312,624,624)
const ISLE := Rect2(708,-192,324,384)    # the second city, on the same 60 m street grid
const LAND := Rect2(-312,-312,1344,624)  # around both
# Bay width, half opening (x, y) as a share of the bay, centre height. Keep in step with facade.gdshader.
const STYLE := [[1.7,.465,.40,.54],[3.0,.25,.29,.55],[2.1,.275,.32,.53],[4.,0.,0.,.5],[1.7,.465,.40,.54],[3.4,.47,.25,.60],[3.3,.23,.31,.53]]
const RECESS := [.05,.2,.2,0.,.05,.35,.2]
const GLASS_TINT := [Color("7f95a3"),Color("8fa3a8"),Color("6d8494"),Color("93a096"),Color("7b8796"),Color("a7a49a")]
const STUCCO := [Color("f2e6d2"),Color("e6c7a4"),Color("d9b7a0"),Color("c8d2cb"),Color("f4efe4"),Color("d8c08c"),Color("b9c6d2"),Color("cf9a80")]
const STONE := [Color("fffaf0"),Color("e4ddd0"),Color("d6cfc6"),Color("f0e2cc")]
const PAINT := [Color("1f3a36"),Color("5a1f24"),Color("1d2738"),Color("6b4a22"),Color("26394f"),Color("2b2b2e"),Color("e9e2d2"),Color("3d5a45"),Color("7a3b1e"),Color("8f8a80")]
const METAL := Color("2b3036")
const STEEL := Color("8b9196")
const DUST := Color(.64,.6,.54)
const LEAVES := [Color("cfe0b0"),Color("b9d8a0"),Color("e2e0a4"),Color("a8cf9c"),Color("f0cf8a"),Color("c8e2a8")]

# A single instance in a shared buffer. It keeps its own transform, so repairs are lossless.
class Piece:
	var xf : Transform3D
	var tone : Color
	var attrib : Color
	var bounds : AABB
	var mm : MultiMesh
	var slot : int
	var solid := -1
	var glass := false
	var roof_cover := false
	var gone := false
	func remove(force:=false) -> void:
		if force or not gone:
			mm.set_instance_transform(slot,Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),xf.origin))
			gone = true
	func shift(by:Transform3D) -> void:
		mm.set_instance_transform(slot,by*xf)
	func restore() -> void:
		mm.set_instance_transform(slot,xf)
		mm.set_instance_color(slot,tone)
		gone = false
	func cut_power() -> void:
		# City material alpha is the electrical supply, independent of surface tint.
		mm.set_instance_color(slot,Color(tone,0.))

# One block of storeys: a box, or a cylinder for round towers.
class Shell:
	var box : AABB
	var round_tower := false
	var style := 0
	var piece : Piece
	var crown : Piece # solid disk until the top floor is split into breakable tiles
	var trim : Array[Piece] = [] # roof cap, doors or aerial attached to a utility enclosure
	var solid := -1
	var occluder : OccluderInstance3D
	var open := {}            # storey index -> Rooms.Floor
	var slices : MultiMeshInstance3D
	var slice_solids : Array[int] = []
	# Indices on a building body must never shift. Reuse a disabled slot
	# from this shell when the next breach moves the intact ranges.
	var slice_pool : Array[int] = []
	# Keep just the existing draw batches during collapse. This preserves
	# holes without holding onto any live interior, furniture or collisions.
	var fragments : Array[Node3D] = []
	var screened := false
	func move_wall(by:Transform3D) -> void:
		if fragments.is_empty():
			piece.shift(by)
		else:
			for section in fragments:
				if screened:section.visible=true
				section.transform=by
		screened=false
	func clear_fragments() -> void:
		for section in fragments:
			section.visible=false
			section.queue_free()
		fragments.clear()
	func storeys() -> int:
		return maxi(1,roundi(box.size.y/STOREY))

class Structure:
	var bounds : AABB
	var rect : Rect2
	var shells : Array[Shell] = []
	var pieces : Array[Piece] = []
	var items : Array = []
	var salvage : Array = [] # floor props still falling after this building was lost
	var hits : Array[Vector4] = []
	var body := RID()
	var solids : Array = []   # centre and on/off for each shape in body
	var units : Array = []
	var walls : Array = []    # interior party walls, as [from, to]
	var ground = null         # Rooms.Floor while someone is near
	var core := Vector3.ZERO  # lift position; y is unused
	var core_turn := 0
	var use := ""
	var title := 0
	var layer := 5
	var tint := Color.WHITE
	var strength := 0.0
	var lost := false
	var damaged := false
	var sink := -1.0
	var rubble : Rubble
	var lean := Vector3.ZERO
	func soften(i:int) -> void:
		PhysicsServer3D.body_set_shape_disabled(body,i,true)
	func top() -> float:
		var h := GROUND
		for s in shells:
			h = maxf(h,s.box.end.y)
		return h

class Chip:
	var source : Vector3
	var returning := false
	var p : Vector3
	var v : Vector3
	var s : Vector3
	var rot : Basis
	var spin : Basis
	var life : float
	var tone : Color
	var rest := 0.0
	var indoor := false
	var impact_speed := 0.0
	var drawn_still := false

signal dust(pos:Vector3,radius:float,amount:int)
signal splash(pos:Vector3,size:float)
signal submerged_motion(pose:Transform3D,bounds:AABB,landed:bool)
signal smoke(pos:Vector3,vel:Vector3,size:float,life:float,tint:Color,alpha:float,core:bool)
var stage:=Vector3.INF # a scene plays here: buildings come down away from it
signal havoc(points:float,pos:Vector3) # something was just wrecked
signal opened(level)
signal closed(level)

var rng := RandomNumberGenerator.new()
var kit : Node3D
var buildings : Array[Structure] = []
var lifts : Array = []
var spots : Array = []        # places outdoors where people sit or stand
var chip_limit := 550
var _batches := {}
var burnt := false # the first city is gone: nobody walks or drives there any more
var burning := [] # items and small structures that still have to go
## The road and pavement shaders share this grid. Red is one socket per pole,
## green is one per quadrant of a lot (one, two or four buildings per block).
var _power:=Image.create(288,144,false,Image.FORMAT_RG8)
var _supply:=ImageTexture.create_from_image(_power)
var _power_dirty:=false

var gloom := 0.0 # lamps come on under a dark sky
var piles : Array[Vector3] = []
var _centre := Vector2(5,-85) # where the towers stand tallest, and how far that reaches
var _spread := 225.0
var _materials : Array[ShaderMaterial] = []
var _fractured : ArrayMesh
var _meshes : Array[Mesh] = []
var _faces : ShaderMaterial
var _trim : ShaderMaterial
var _sign : ShaderMaterial
var _glass : ShaderMaterial
var _land : RID
var _bodies : Array[RID] = []
var _shapes := {}
var prints := preload("res://footprints.gd").new()
var _current_hour := 18.0
var _green := true
var _owner : Structure
var _all : Array[Structure] = []
var _nearby := {}
var _hero := Vector3(4,0.1,17)
var _scattered : Array[Chip] = []
var _last_shards:Array[Chip]=[]
var _shards : MultiMesh
var _warped := false
var _scars : Array[Vector4] = []
var _scorch : MultiMesh
var _scorch_material : ShaderMaterial
var _elapsed := 0.0
var _falling : Array[Structure] = []
var _queue : Array = []       # storeys still to be built after a blast
var _opening_below := false
var _opened_direct := false
var _indirect_frame := -1
var _direct_frame := -1
var _patrol := 0.0
const SCAR_LIFE := 38.0
const SCAR_LIMIT := 42
const POOL_SIZE := 700
const CELL := 60.0
const LIVE_IN := [62.,80.,100.,112.] # by quality: a shop is furnished and staffed this far off, before faces can be told apart
const LIVE_OUT := 38.0 # beyond that, before it is cleared again

# One nearby contact of each kind wins a physics step, even for a block-wide hit.
var audio
const STURDY := 1.9 # how much more of a beating a building takes: about two more solid hits for most
const SOUND_GAPS := {collapse=.32,creak=.47,glass=.12,debris=.28,masonry=.14,crash=.17,blast=.1,
	metal=.18,wood=.18,cloth=.24,splash=.42,car_pass=1.6,horn=9.,skid=3.8}
var _sound_clock := 0.
var _sound_due := {}
var _pending_sounds := {}

func queue_sound(key:String,point:Vector3,gain:float,pitch:=1.) -> void:
	if not audio or _sound_clock < _sound_due.get(key,0.):
		return
	var d := _hero.distance_squared_to(point)
	if d > 180.*180.:
		return
	var score := gain*gain/(64.+d)
	if not _pending_sounds.has(key) or score > _pending_sounds[key][0]:
		_pending_sounds[key] = [score,point,gain,pitch]

func _flush_sounds() -> void:
	for key in _pending_sounds:
		var event : Array = _pending_sounds[key]
		audio.cue(key,event[1],event[2],event[3])
		_sound_due[key] = _sound_clock+SOUND_GAPS.get(key,.15)
	_pending_sounds.clear()

func _notification(what:int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# buildings and what stands in them refer to each other: break the rings, or quitting crashes on the leftovers
		for g : Structure in _all:
			for s in g.shells:
				for level in s.open.values():
					level.unlink()
				s.open.clear()
			if g.ground:
				g.ground.unlink()
				g.ground = null
			for it in g.items:
				it.owner = null
			g.items.clear()
			for it in g.salvage:
				it.owner = null
			g.salvage.clear()
			g.units.clear()
		for b in _bodies:
			PhysicsServer3D.free_rid(b)
		for s in _shapes.values():
			PhysicsServer3D.free_rid(s)

func _new_structure() -> Structure:
	_owner = Structure.new()
	_all.append(_owner)
	return _owner

func set_time(hour:float) -> void:
	_current_hour = hour
	var dusk := maxf(1.0 - smoothstep(5.6,6.9,hour)*(1.0-smoothstep(17.3,18.5,hour)),smoothstep(.1,.7,gloom))
	for mat in _materials:
		mat.set_shader_parameter("dusk",dusk)
	if kit:
		kit.set_dusk(dusk)

func set_signal(ns_green:bool) -> void:
	_green = ns_green
	if _trim:
		_trim.set_shader_parameter("ns_go",ns_green)

func warp(center:Vector3, amount:float) -> void:
	var active := amount > 0.005
	if not active and not _warped:
		return
	if active != _warped:
		_warped = active
		get_viewport().use_occlusion_culling = not active
	for mat in _materials:
		mat.set_shader_parameter("chaos",Vector4(center.x,center.y,center.z,amount))

# ---- ground queries ----

static func street_y(x:float,z:float) -> float:
	if absf(x)>312. or absf(z)>312.:
		if on_deck(x,z):
			return deck_y(x)+.15*smoothstep(6.75,7.15,absf(z))
		if inland(x,z)<0.:
			return Beach.sand(x,z)
	var r := minf(absf(fposmod(x+30.,60.)-30.),absf(fposmod(z+30.,60.)-30.))
	return lerpf(ROAD_Y,0.0,smoothstep(6.75,7.15,r))

## Metres to the nearest quay; negative out on the water.
static func inland(x:float,z:float) -> float:
	return maxf(minf(312.-absf(x),312.-absf(z)),minf(162.-absf(x-870.),192.-absf(z)))

static func deck_y(x:float) -> float:
	return ROAD_Y+13.*smoothstep(0.,150.,minf(x-312.,708.-x))

static func on_deck(x:float,z:float) -> bool:
	return x>306.8 and x<713.2 and absf(z)<12.

func open_water(p:Vector3) -> bool:
	return (absf(p.x)>312. or absf(p.z)>312.) and inland(p.x,p.z)<0. and not (on_deck(p.x,p.z) and p.y>deck_y(p.x)-1.5) and Beach.sand(p.x,p.z)<SEA

## Depth used by ground contacts and swimmers. Released props can drift off the sand.
func deep_water(p:Vector3) -> bool:
	return open_water(p) and Beach.sand(p.x,p.z)<SEA-1.2

## Use the swept path to place the spray at the waterline, even for a fast throw.
func enter_water(from:Vector3,to:Vector3,size:float,floatable:=false) -> bool:
	if to.y>SEA or not open_water(to):return false
	if from.y>=SEA:
		var at:=to
		if from.y>to.y:at=from.lerp(to,(from.y-SEA)/(from.y-to.y))
		splash.emit(at,size)
	return floatable or deep_water(to)

## Float out of the shallows, sink, then rest on the actual beach mesh.
class ShoreDrift:
	var outward:Vector3
	var sink_depth:float
	var age:=0.
	var diving:=0.
	var bubbles_due:=0.
	var floating:=true
	var settled:=false

	func step(foot:Vector3,height:float,v:Vector3,dt:float)->Vector3:
		age+=dt
		var depth:=SEA-Beach.sand(foot.x,foot.z)
		if not floating or (age>=1.5 and depth>=sink_depth):
			floating=false
			diving+=dt
			v.y=move_toward(clampf(v.y,-6.,0.),-6. if depth>8. else -3.,dt*3.6)
			var drag:=exp(-dt*2.2)
			v.x*=drag
			v.z*=drag
			return v
		# A damped bob keeps the lower face in the water and off the seabed.
		var draft:=clampf(height*.38,.08,.95)
		var bob:=minf(.065,draft*.4)*sin(age*3.2+foot.x*.1+foot.z*.08)
		var waterline:=SEA-minf(draft+bob,maxf(.01,depth*.76))
		var current:=outward*(1.55+.18*sin(age*2.1))
		var side:=Vector3(v.x,0.,v.z)
		side-=outward*minf(0.,side.dot(outward))
		side=side.limit_length(3.).lerp(current,1.-exp(-dt*2.8))
		side.y=clampf((waterline-foot.y)*6.,-2.,2.)
		return side

	# Test the proposed pose before displaying it. Use the lower corners of
	# the oriented box, not just its centre. The uphill end makes contact first.
	func constrain(city,xf:Transform3D,box:AABB,velocity:Vector3,dt:float)->Vector3:
		if dt<=0.:return Vector3.ZERO
		xf.origin+=velocity*dt
		var world:=xf*box
		if not floating and velocity.y<-.25 and diving>=bubbles_due:
			city.submerged_motion.emit(xf,box,false)
			bubbles_due=diving+.065
		var middle:=world.get_center()
		middle.y=world.position.y
		var room:=middle.y-Beach.sand(middle.x,middle.z)
		if room>1.5+.45*world.size.length():return velocity
		var gap:=INF
		var center:=world.get_center()
		for i in 8:
			var corner:=xf*box.get_endpoint(i)
			if corner.y>center.y:continue
			gap=minf(gap,city.bed_gap(corner))
		# Sample the actual lowest face, since the centre of a world AABB's
		# bottom can sit well below the wheels on a slope.
		var face:=Vector3.ZERO
		for axis in 3:
			var half:=xf.basis[axis]*box.size[axis]*.5
			if absf(half.y)>absf(face.y):face=half
		gap=minf(gap,city.bed_gap(center-face*signf(face.y)))
		if gap<.015:
			velocity.y+=(.015-gap)/dt
			if not floating and world.end.y+.015-gap<SEA-.08:
				settled=true
				xf.origin.y+=.015-gap
				city.submerged_motion.emit(xf,box,true)
			elif not floating:
				# A long hull or a raised patch of sand still protrudes.
				# Keep drifting until the entire object can fit below the waves.
				floating=true
				diving=0.
				bubbles_due=0.
				sink_depth=maxf(sink_depth,SEA-Beach.sand(middle.x,middle.z)+.6)
		return velocity

func bed_gap(p:Vector3)->float:
	var hit:=_ray(Vector3(p.x,SEA+.08,p.z),Vector3(p.x,BED-1.,p.z))
	var floor_y:float=hit.position.y if hit else Beach.sand(p.x,p.z)
	return p.y-floor_y

func out_of_sight_underwater(box:AABB)->bool:
	if box.end.y>=SEA:return false
	var camera:=get_viewport().get_camera_3d()
	if not camera:return box.end.y<HIDDEN_BY_WATER
	var eye:=camera.global_position
	return (eye.y>SEA and box.end.y<HIDDEN_BY_WATER) or box.get_center().distance_squared_to(eye)>150.*150.

static func shore_drift(foot:Vector3,height:float)->ShoreDrift:
	var needed:=clampf(height+.25,1.2,18.)
	var p:=Vector2(foot.x,foot.z)
	var land:=HOME if p.x<510. else ISLE
	var normal:=(p-p.clamp(land.position,land.end)).normalized()
	var drift:=ShoreDrift.new()
	drift.outward=Vector3(normal.x,0.,normal.y)
	drift.floating=SEA-Beach.sand(foot.x,foot.z)<needed
	drift.sink_depth=needed+.55
	return drift

## Drag takes the sideways speed out of the impact. Below the surface, motion
## is always downwards, even if the object was spinning or sliding on entry.
static func sinking_velocity(velocity:Vector3,dt:float) -> Vector3:
	velocity=velocity.limit_length(12.)
	velocity.y=clampf(velocity.y,-10.,-3.)
	return velocity.lerp(Vector3.DOWN*6.,1.-exp(-dt*7.))

## The street, or below the bridge the sea bed.
func ground_y(p:Vector3) -> float:
	var y := street_y(p.x,p.z)
	return Beach.sand(p.x,p.z) if y>p.y+1. and on_deck(p.x,p.z) and inland(p.x,p.z)<0. else y

## Inside one of the buildings, below its roof. One that is just coming down still counts.
func under_roof(p:Vector3) -> bool:
	for g : Structure in _nearby.get(Vector2i(floori(p.x/CELL),floori(p.z/CELL)),[]):
		if g.rect.has_area() and g.rect.grow(.5).has_point(Vector2(p.x,p.z)):
			return p.y < g.top()
	return false

func home_of(p:Vector3) -> Rect2:
	return HOME if p.x<510. else ISLE

func fence(p:Vector3) -> Vector3:
	return Vector3(clampf(p.x,SEAWAY.position.x,SEAWAY.end.x),p.y,clampf(p.z,SEAWAY.position.y,SEAWAY.end.y))

var _ask := PhysicsRayQueryParameters3D.create(Vector3.ZERO,Vector3.UP,1)
func _ray(a:Vector3,b:Vector3) -> Dictionary:
	_ask.from = a
	_ask.to = b
	return get_world_3d().direct_space_state.intersect_ray(_ask)

## Highest surface at or below pos.
func floor_at(pos:Vector3) -> float:
	var hit := _ray(pos,Vector3(pos.x,BED-1.,pos.z))
	return hit.position.y if hit else street_y(pos.x,pos.z)

## Top of whatever stands here.
func roof_at(pos:Vector3) -> float:
	return maxf(0.,floor_at(Vector3(pos.x,330.,pos.z)))

func building_at(x:float,z:float,margin:=0.0) -> Structure:
	for g : Structure in _nearby.get(Vector2i(floori(x/CELL),floori(z/CELL)),[]):
		if g.rect.has_area() and not g.lost and g.rect.grow(margin).has_point(Vector2(x,z)):
			return g
	return null

# ---- construction ----

func build() -> void:
	if _land:
		return
	rng.seed = 120379
	kit = preload("res://kit.gd").new()
	kit.city = self
	add_child(kit)
	_faces = _shader("facade")
	_trim = _shader("trim")
	_fractured = Rubble.make_mesh()
	_sign = _shader("sign")
	_glass = _shader("glass")
	_glass.render_priority = -1 # behind smoke and magic: panes used to glint through a cloud in front of them
	_sign.set_shader_parameter("atlas",preload("res://assets/signs.res"))
	var cube := BoxMesh.new()
	var soft := _rounded_cube()
	_meshes = [soft,soft,soft,_drum(8),cube,_drum(40),_drum(20),cube]
	_land = _body()
	_pave()
	_waterfront()
	for x in range(-5,5):
		for z in range(-5,5):
			var c := Vector3(x*60+30,0,z*60+30)
			if Vector2i(x,z) in PARKS:
				_park(c,x==0 and z==0)
			else:
				_lot(c)
			_avenue(c)
	for x in range(-5,6):
		for z in range(-5,6):
			_signal(Vector3(60*x,0,60*z))
	_isle()
	_flush()
	_index_structures()
	flush_power()
	get_viewport().use_occlusion_culling = true
	RenderingServer.global_shader_parameter_set("ashes",0.)
	set_time(_current_hour)
	set_signal(_green)

## The second city. Its own dice, so the first one stays exactly as it was.
func _isle() -> void:
	var dice := rng.state
	rng.seed = 40127
	_centre = Vector2(870,-20)
	_spread = 205.
	for x in range(12,17):
		for z in range(-3,3):
			var c := Vector3(x*60+30,0,z*60+30)
			if Vector2i(x,z) in PARKS:
				_park(c,x==14)
			elif x==14 and z==-1:
				_tower(c,35,35,46,2)
			else:
				_lot(c)
			_avenue(c)
	for x in range(12,18):
		for z in range(-3,4):
			_signal(Vector3(60*x,0,60*z))
	rng.state = dice

## A cube whose edges and corners have faces of their own. They are folded flat here; the shader opens them to a width that
## suits the size of each box (round_edge in city.gdshaderinc). As many corner points as a plain cube.
static func _rounded_cube() -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var folds := PackedFloat32Array()
	var index := PackedInt32Array()
	var at := {} # [corner, axis of the face]: point
	for corner in 8:
		var way := Vector3(1 if corner&1 else -1,1 if corner&2 else -1,1 if corner&4 else -1)
		for axis in 3:
			var normal := Vector3.ZERO
			normal[axis] = way[axis]
			at[[corner,axis]] = points.size()
			points.append(way*.5)
			normals.append(normal)
			folds.append_array([way.x-normal.x,way.y-normal.y,way.z-normal.z,0.])
	var tri := func(a:int,b:int,c:int) -> void:
		var open := func(i:int) -> Vector3: return points[i]-Vector3(folds[i*4],folds[i*4+1],folds[i*4+2])*.1
		var pa : Vector3 = open.call(a)
		var out : Vector3 = (open.call(b)-pa).cross(open.call(c)-pa)
		index.append_array([a,b,c] if out.dot(pa)<0. else [a,c,b])
	for axis in 3:
		var b := 1<<((axis+1)%3)
		var c := 1<<((axis+2)%3)
		for side in [0,1<<axis]:
			tri.call(at[[side,axis]],at[[side|b,axis]],at[[side|c,axis]])
			tri.call(at[[side|b,axis]],at[[side|b|c,axis]],at[[side|c,axis]])
		# the four edges along this axis, between the faces of the two others
		for q in [0,b,c,b|c]:
			var one := (axis+1)%3
			var two := (axis+2)%3
			tri.call(at[[q,one]],at[[q,two]],at[[q|1<<axis,one]])
			tri.call(at[[q,two]],at[[q|1<<axis,two]],at[[q|1<<axis,one]])
	for corner in 8:tri.call(at[[corner,0]],at[[corner,1]],at[[corner,2]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_CUSTOM0] = folds
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh

func _drum(sides:int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.radial_segments = sides
	m.rings = 0
	m.height = 1
	return m

func _socket(p:Vector2)->Vector2i:
	return Vector2i((p*.2+Vector2(72.5,72.5)).floor())

func lamp_power(home:Vector3,on:bool):
	var cell:=_socket(Vector2(home.x,home.z))
	var value:=_power.get_pixelv(cell)
	value.r=1. if on else 0.
	_power.set_pixelv(cell,value)
	_power_dirty=true

func _lot_power(g:Structure,on:bool):
	if !g.rect.has_area():return
	var block:Vector2=(g.rect.get_center()/60.).floor()*60.+Vector2(30.,30.)
	for x in [-10.,10.]:
		for z in [-10.,10.]:
			var sample_at:=block+Vector2(x,z)
			if !g.rect.has_point(sample_at):continue
			var cell:=_socket(sample_at)
			var value:=_power.get_pixelv(cell)
			value.g=1. if on else 0.
			_power.set_pixelv(cell,value)
			_power_dirty=true

func flush_power():
	if _power_dirty:
		_supply.update(_power)
		_power_dirty=false

func _blackout(g:Structure,keep_mesh:bool):
	_lot_power(g,false)
	if !keep_mesh:return
	for p in g.pieces:p.cut_power()
	for s in g.shells:s.piece.cut_power()

func _shader(name_:String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/%s.gdshader"%name_)
	if name_ in ["road","pave"]:mat.set_shader_parameter("power_grid",_supply)
	mat.set_shader_parameter("skin",preload("res://assets/skin.res"))
	mat.set_shader_parameter("relief",preload("res://assets/relief.res"))
	_materials.append(mat)
	return mat

func _body(attach:=true) -> RID:
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b,PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(b,1)
	PhysicsServer3D.body_set_collision_mask(b,0)
	if attach:PhysicsServer3D.body_set_space(b,get_world_3d().space)
	_bodies.append(b)
	return b

func free_body(b:RID) -> void:
	_bodies.erase(b)
	PhysicsServer3D.free_rid(b)

func _shape(size:Vector3,rounded:=false) -> RID:
	var key := [size.snappedf(.01),rounded]
	if not _shapes.has(key):
		var s := PhysicsServer3D.cylinder_shape_create() if rounded else PhysicsServer3D.box_shape_create()
		if rounded:
			PhysicsServer3D.shape_set_data(s,{height=size.y,radius=size.x*.5})
		else:
			PhysicsServer3D.shape_set_data(s,size*.5)
		_shapes[key] = s
	return _shapes[key]

func _solid(g:Structure,c:Vector3,size:Vector3,rot:=Basis.IDENTITY,rounded:=false) -> int:
	if not g.body:
		g.body = _body()
	PhysicsServer3D.body_add_shape(g.body,_shape(size,rounded),Transform3D(rot,c))
	g.solids.append([c,true])
	return g.solids.size()-1

func _set_solid(g:Structure,i:int,on:bool) -> void:
	if i >= 0 and g.solids[i][1] != on:
		g.solids[i][1] = on
		PhysicsServer3D.body_set_shape_disabled(g.body,i,not on)

func _plane(label:String,side:float,y:float,mat:ShaderMaterial) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = PlaneMesh.new()
	node.mesh.size = Vector2(side,side)
	node.material_override = mat
	node.position.y = y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

# Road, kerbed blocks and bay. One bevelled slab mesh and one bevelled hull serve all hundred blocks.
func _pave() -> void:
	_plane("Roads",614.4,ROAD_Y,_shader("road"))
	_plane("Bay",8000,SEA,_shader("water"))
	var both := SurfaceTool.new()
	for r : Rect2 in [HOME,ISLE]:
		var sheet := PlaneMesh.new()
		sheet.size = r.size-Vector2.ONE*9.6
		both.append_from(sheet,0,Transform3D(Basis.IDENTITY,Vector3(r.get_center().x,0,r.get_center().y)))
		PhysicsServer3D.body_add_shape(_land,_shape(Vector3(r.size.x,ROAD_Y-BED,r.size.y)),Transform3D(Basis.IDENTITY,Vector3(r.get_center().x,(ROAD_Y+BED)*.5,r.get_center().y)))
	get_node("Roads").mesh = both.commit()
	var ring := PackedVector2Array()
	for q in 4:
		for k in 7:
			ring.append(Vector2(20,20).rotated(q*PI*.5)+Vector2.from_angle(q*PI*.5+k*PI/12.)*3.)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i+1)%n]
		st.set_normal(Vector3.UP)
		for p in [Vector2.ZERO,a,b]:
			st.add_vertex(Vector3(p.x,0,p.y))
		var side := Vector3(a.x+b.x,0,a.y+b.y).normalized()
		# a rounded nose, then the kerb face
		var a1 := Vector3(a.x,0,a.y)
		var b1 := Vector3(b.x,0,b.y)
		var a2 := Vector3(a.x*1.0022,-.045,a.y*1.0022)
		var b2 := Vector3(b.x*1.0022,-.045,b.y*1.0022)
		var a3 := Vector3(a.x*1.003,-.2,a.y*1.003)
		var b3 := Vector3(b.x*1.003,-.2,b.y*1.003)
		for face in [[a1,a2,b1,(side+Vector3.UP).normalized()],[b1,a2,b2,(side+Vector3.UP).normalized()],[a2,a3,b2,side],[b2,a3,b3,side]]:
			st.set_normal(face[3])
			for k in 3:
				st.add_vertex(face[k])
	st.index()
	var slab := MultiMesh.new()
	slab.transform_format = MultiMesh.TRANSFORM_3D
	slab.use_custom_data = true
	slab.mesh = st.commit()
	slab.instance_count = 130
	# Two crossed boxes, a ramp along each kerb and a rounded corner between them. The same block as one hull
	# has 56 corners, and every test of a car lying on it took up to a hundred times as long.
	var foot := func(p:Vector2) -> Vector3: return Vector3(p.x*1.014,-.3,p.y*1.014)
	var top := func(p:Vector2) -> Vector3: return Vector3(p.x,0,p.y)
	var ramp := PackedVector3Array()
	for p in [ring[n-1],ring[0]]:
		ramp.append_array([top.call(p),foot.call(p),Vector3(p.x,-.3,p.y)])
	var corner := PackedVector3Array([Vector3(20,0,20),Vector3(20,-.3,20)])
	for p in ring.slice(0,7):
		corner.append_array([top.call(p),foot.call(p)])
	var edges := {}
	for part in {ramp=ramp,corner=corner}:
		edges[part] = PhysicsServer3D.convex_polygon_shape_create()
		PhysicsServer3D.shape_set_data(edges[part],{ramp=ramp,corner=corner}[part])
		_shapes[part] = edges[part]
	for i in 130:
		var cell := Vector2i(i%10-5,i/10-5) if i<100 else Vector2i((i-100)%5+12,(i-100)/5-3)
		var xf := Transform3D(Basis.IDENTITY,Vector3(cell.x*60+30,0,cell.y*60+30))
		slab.set_instance_transform(i,xf)
		slab.set_instance_custom_data(i,Color(0 if not cell in PARKS else (2 if cell==Vector2i.ZERO else 1),0,0,0))
		for size in [Vector3(46,.3,40),Vector3(40,.3,46)]:
			PhysicsServer3D.body_add_shape(_land,_shape(size),xf.translated(Vector3.DOWN*.15))
		for q in 4:
			for part in edges:
				PhysicsServer3D.body_add_shape(_land,edges[part],xf*Transform3D(Basis(Vector3.UP,q*PI*.5),Vector3.ZERO))
	var node := MultiMeshInstance3D.new()
	node.name = "Pavements"
	node.multimesh = slab
	node.material_override = _shader("pave")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _push(kind:int,p:Vector3,size:Vector3,color:Color,data:=Color(0,0,0,0),rot:=Basis.IDENTITY,far:=false) -> Piece:
	var piece := Piece.new()
	piece.xf = Transform3D(rot.scaled_local(size),p)
	piece.tone = color.srgb_to_linear()
	# Facades keep their rest-space origin through tilts, sinking and rewind.
	# Their dimensions come from the scaled instance basis.
	piece.attrib = Color(p.x,p.y,p.z,data.a) if kind==MASS or kind==ROUND else data
	if kind==GLASS:piece.attrib.a=p.x*.37+p.y*1.8+p.z*2.41
	piece.bounds = piece.xf*AABB(Vector3.ONE*(-0.5),Vector3.ONE)
	piece.glass = kind == GLASS
	var cell := Vector4i(floori(p.x/120),floori(p.z/120),kind,1 if far else 0)
	if not _batches.has(cell):
		_batches[cell] = []
	_batches[cell].append(piece)
	if _owner:
		_owner.pieces.append(piece)
	return piece

## A scene that shows the whole city from afar: nothing of it may drop out with the distance.
var distant := false
var _details := []
func far_sight(on:bool) -> void:
	if on == distant:
		return
	distant = on
	for d in _details:
		d[0].visibility_range_end = 0. if on else d[1]

func _flush() -> void:
	var reach := [0.,520.,210.,300.,430.,0.,420.,240.]
	for key in _batches:
		var kind : int = key.z
		var list : Array = _batches[key]
		var node := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _meshes[kind]
		mm.instance_count = list.size()
		for i in list.size():
			var p : Piece = list[i]
			p.mm = mm
			p.slot = i
			mm.set_instance_transform(i,p.xf)
			mm.set_instance_color(i,p.tone)
			mm.set_instance_custom_data(i,p.attrib)
		node.multimesh = mm
		node.material_override = [_faces,_trim,_trim,_trim,_glass,_faces,_trim,_sign][kind]
		if kind in [AD,DETAIL,GLASS]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if reach[kind] > 0. and key.w == 0:
			node.visibility_range_end = reach[kind]
			node.visibility_range_end_margin = 14
			_details.append([node,reach[kind]])
		node.extra_cull_margin = 6
		add_child(node)
	_batches.clear()

func _pick(palette:Array) -> Variant:
	return palette[rng.randi_range(0,palette.size()-1)]

## layer < 0 leaves the box plain-coloured; otherwise it is textured from the surface array.
func _box(c:Vector3,s:Vector3,color:Color,glow:=0.0,kind:=DETAIL,rot:=Basis.IDENTITY,layer:=-1) -> Piece:
	return _push(kind,c,s,color,Color(glow,0,0,layer+1),rot)

func _rod(a:Vector3,b:Vector3,diameter:float,color:Color,kind:=POLE) -> void:
	var line := b-a
	_box((a+b)*0.5,Vector3(diameter,line.length(),diameter),color,0,kind,Basis(Quaternion(Vector3.UP,line.normalized())))

# Link small street structures to their actual instance transforms. The
# same structure owns the collider and visual through collapse and repair.
func _harden(p:Piece,rounded:=false) -> void:
	p.solid = _solid(_owner,p.xf.origin,p.xf.basis.get_scale(),p.xf.basis.orthonormalized(),rounded)

## A ledge that runs round a building. Four bars that never share a plane with the roof or each other.
func _ring(c:Vector3,w:float,d:float,h:float,out:float,thick:float,color:Color,layer:=-1,glow:=0.0) -> void:
	for s : int in [-1,1]:
		_box(c+Vector3(0,0,s*(d*.5+out-thick*.5)),Vector3(w+out*2.,h,thick),color,glow,EDGE,Basis.IDENTITY,layer)
		_box(c+Vector3(s*(w*.5+out-thick*.5),0,0),Vector3(thick,h-.012,d+out*2.-thick*2.-.01),color,glow,EDGE,Basis.IDENTITY,layer)

func _roof_ring(c:Vector3,w:float,d:float,h:float,out:float,thick:float,color:Color,layer:=-1) -> void:
	_ring(c,w,d,h,out,thick,color,layer)
	for p in _owner.pieces.slice(-4):
		_harden(p)

func _mass(base:Vector3,width:float,height:float,depth:float,tone:Color,style:int,layer:int) -> Vector3:
	var size := Vector3(width,height,depth)
	var c := base+Vector3.UP*height*.5
	var round_ := style == 4
	var data := Color(width,height,depth,style+8*layer)
	var owner := _owner
	_owner = null
	var piece := _push(ROUND if round_ else MASS,c,size,tone,data)
	_owner = owner
	var s := Shell.new()
	s.box = AABB(c-size*0.5,size)
	s.round_tower = round_
	s.style = style
	s.piece = piece
	s.solid = _solid(_owner,c,size,Basis.IDENTITY,round_)
	if height > 5.0 and minf(width,depth) > 9.0:
		s.occluder = OccluderInstance3D.new()
		var hull := BoxOccluder3D.new()
		hull.size = size*(Vector3(.68,.96,.68) if round_ else Vector3(.965,.975,.965))
		s.occluder.occluder = hull
		s.occluder.position = c
		add_child(s.occluder)
	_owner.shells.append(s)
	return base+Vector3.UP*height

func _lot(c:Vector3) -> void:
	var urban := clampf(1.16-(Vector2(c.x,c.z)-_centre).length()/_spread,0,1)
	var roll := rng.randf()
	var all := [true,true,true,true]
	if c==Vector3(-30,0,-30):
		_tower(c,32,35,20,2)
	elif c==Vector3(30,0,-30):
		_tower(c,35,34,17,0)
	elif c==Vector3(-30,0,30):
		_walkup(c+Vector3(0,0,10.5),36,15,4,1,[true,true,false,true])
		_walkup(c+Vector3(0,0,-9.5),36,17,6,6,[false,true,true,true])
	elif c==Vector3(30,0,-90):
		_tower(c,36,35,43,2)
	elif c==Vector3(-30,0,-90):
		_tower(c,34,34,30,4)
	elif c==Vector3(90,0,30):
		_tower(c,35,35,26,0)
	elif roll < 0.09+urban*0.60:
		var style : int = _pick([0,0,2,5,5,2,0])
		if rng.randf() < 0.09:
			style = 4
		var side := rng.randf_range(30,37)
		_tower(c,side,side if style==4 else rng.randf_range(30,37),roundi(rng.randf_range(9,17)+urban*rng.randf_range(5,23)),style)
	elif roll < 0.65+urban*0.2:
		var flip := rng.randf()<0.5
		for j : int in [-1,1]:
			var w := rng.randf_range(14.4,16.6)
			var l := rng.randf_range(31,37)
			var open := all.duplicate()
			# sides run +z, +x, -z, -x
			open[(3 if j>0 else 1) if flip else (2 if j>0 else 0)] = false
			_walkup(c+(Vector3.RIGHT if flip else Vector3.BACK)*(10.4*j),w if flip else l,l if flip else w,rng.randi_range(3,6)+roundi(urban*6),_pick([1,1,6,1,5,2]),open)
	else:
		for x : int in [-1,1]:
			for z : int in [-1,1]:
				_walkup(c+Vector3(x*10.6,0,z*10.6),rng.randf_range(14.4,16.6),rng.randf_range(14.0,16.6),rng.randi_range(1,5),_pick([1,1,6,6,1]),[z>0,x>0,z<0,x<0])

func _wall_look(g:Structure,style:int) -> void:
	match style:
		1:
			g.layer = _pick([5,5,6,6,7,8])
			g.tint = Color.WHITE.darkened(rng.randf_range(0.,.16)).lerp(_pick(STONE),.2)
		2:
			g.layer = _pick([11,11,7,6,8,9])
			g.tint = _pick(STONE)
		5:
			g.layer = 9
			g.tint = _pick([Color("ffffff"),Color("dcdedd"),Color("f3e9d8")])
		6:
			g.layer = 10
			g.tint = _pick(STUCCO)
		_:
			g.layer = 12
			g.tint = _pick(GLASS_TINT)

func _tower(c:Vector3,w:float,d:float,floors:int,style:int) -> void:
	var g := _new_structure()
	_wall_look(g,style)
	g.rect = Rect2(c.x-w*.5,c.z-d*.5,w,d)
	g.use = "office" if style in [0,4] or rng.randf()<.62 else _pick(["hotel","homes"])
	g.core = c
	g.core_turn = 0
	# four corner shops around a lobby that runs straight through the block
	var x1 := w*.5-minf(12.5,w*.36)
	var zones := [[-w*.5,-x1],[x1,w*.5]]
	g.units.append({rect=Rect2(c.x-x1,c.z-d*.5,x1*2.,d),type="lobby",sides=[0,2]})
	for i in 2:
		for j in 2:
			var z0 := -d*.5 if j==0 else 0.
			g.units.append({rect=Rect2(c.x+zones[i][0],c.z+z0,zones[i][1]-zones[i][0],d*.5),type="",sides=[2 if j==0 else 0]})
		var x : float = c.x+(-x1 if i==0 else x1)
		g.walls.append([Vector3(x,0,c.z-d*.5),Vector3(x,0,c.z+d*.5)])
		g.walls.append([Vector3(c.x+zones[i][0],0,c.z),Vector3(c.x+zones[i][1],0,c.z)])
	_lease(g)
	_ground_floor(g,c,w,d,[true,true,true,true])
	var stone : Color = _pick(STONE)
	var frame : Color = _pick([Color("d9d6cf"),Color("23282e"),Color("6d747a"),Color("3a4149")])
	var podium := rng.randi_range(1,3) if style != 5 or rng.randf()<.5 else 0
	var base := c+Vector3.UP*GROUND
	if podium > 0:
		var ps := 2 if style in [0,2,4] else 5
		var clad : int = 9 if ps==5 else (g.layer if style==2 else _pick([11,9,12,2]))
		if ps==5 or style==2:
			stone = g.tint
		elif clad!=11:
			stone = stone.darkened(rng.randf_range(0.,.2))
		base = _mass(base,w,podium*STOREY,d,stone,ps,clad)
		_parapet(base,w,d,stone,clad)
	var left := maxi(3,floors-podium)
	var x := w-(rng.randf_range(3,6) if podium>0 else 0.)
	var z := d-(rng.randf_range(4,7) if podium>0 else 0.)
	match style:
		4:
			x = minf(x,z)
			var top := _mass(base,x,left*STOREY,x,g.tint,4,12)
			for k in range(4,left,5):
				_box(base+Vector3.UP*k*STOREY,Vector3(x+.5,.28,x+.5),frame,0,BARREL)
			var cap := _box(top+Vector3.UP*.35,Vector3(x+.6,.9,x+.6),frame,0,BARREL)
			g.shells.back().crown = cap
			cap.roof_cover = true
			_harden(cap,true)
			_mass(top+Vector3.UP*.8,x*.55,STOREY,x*.55,Color("9aa0a4"),3,20)
			_beacon(top+Vector3.UP*(.8+STOREY),7)
			g.shells.back().trim = g.pieces.slice(-3)
		2:
			var cur := base
			for i in 3:
				var n := maxi(1,roundi(left*[.62,.24,.14][i]))
				var top := _mass(cur,x,n*STOREY,z,g.tint,2,g.layer)
				for s : int in [-1,1]:
					for gap : float in [-.47,-.24,.24,.47]:
						_box(Vector3(cur.x+gap*x,(cur.y+top.y)*.5+.45,cur.z+s*(z*.5+.1)),Vector3(.62,n*STOREY+.9,.5),g.tint,0,EDGE,Basis.IDENTITY,g.layer)
						_box(Vector3(cur.x+s*(x*.5+.1),(cur.y+top.y)*.5+.44,cur.z+gap*z),Vector3(.5,n*STOREY+.88,.62),g.tint,0,EDGE,Basis.IDENTITY,g.layer)
				_roof_ring(top+Vector3.UP*.1,x,z,.7,.28,.5,g.tint,g.layer)
				if i<2:
					_ring(top-Vector3.UP*.52,x,z,.09,.3,.1,Color("ffcf8a"),-1,1.1)
				cur = top
				x *= .74
				z *= .74
			_mass(cur,x,STOREY,z,Color("8a8478"),3,9)
			_beacon(cur+Vector3.UP*STOREY,.11*floors*STOREY)
			g.shells.back().trim = g.pieces.slice(-3)
		_:
			var top := _mass(base,x,left*STOREY,z,g.tint,style,g.layer)
			if style==0:
				for i : int in [-1,1]:
					for j : int in [-1,1]:
						_box(top+Vector3(i*(x*.5-.18),-left*STOREY*.5+.3,j*(z*.5-.18)),Vector3(.62,left*STOREY+.62,.62),frame,0,EDGE)
				if rng.randf()<.55:
					# fins catch the light and give the glass some depth
					for s : int in [-1,1]:
						for k in range(-2,3):
							_box(top+Vector3(k*x*.19,-left*STOREY*.5+.2,s*(z*.5+.2)),Vector3(.16,left*STOREY+.4,.55),frame,0,EDGE)
				for k in range(6,left-1,7):
					_ring(base+Vector3.UP*k*STOREY,x,z,.42,.12,.3,frame)
			else:
				for k in range(1,left):
					if k%2==0 or left<14:
						_ring(base+Vector3.UP*(k*STOREY+.12),x,z,.3,.22,.4,g.tint,9)
			_parapet(top,x,z,frame if style==0 else g.tint,-1 if style==0 else 9)
			_roofprops(top,x,z,true)
			if left>22:
				_beacon(top+Vector3(x*.12,0,z*.1),9)

func _parapet(top:Vector3,w:float,d:float,color:Color,layer:int) -> void:
	_roof_ring(top+Vector3.UP*.33,w,d,1.02,.09,.28,color,layer)
	_roof_ring(top+Vector3.UP*.87,w,d,.1,.15,.42,color.darkened(.12),layer)

func _beacon(c:Vector3,h:float) -> void:
	_box(c+Vector3.UP*h*0.18,Vector3(1.1,h*0.36,1.1),STEEL,0,EDGE)
	_box(c+Vector3.UP*h*0.5,Vector3(0.22,h,0.22),Color("b9c2c6"),0,EDGE)
	_box(c+Vector3.UP*h,Vector3(0.3,0.4,0.3),Color("ff3a22"),5.0,EDGE)

func _walkup(c:Vector3,w:float,d:float,floors:int,style:int,open:Array) -> void:
	var g := _new_structure()
	_wall_look(g,style)
	g.rect = Rect2(c.x-w*.5,c.z-d*.5,w,d)
	g.use = "homes" if style in [1,6] else _pick(["office","homes"])
	var along_x := w > d+2.
	var long := w if along_x else d
	# the main front is the open long side
	var front := (0 if open[0] else 2) if along_x else (1 if open[1] else 3)
	if absf(w-d) <= 2.:
		front = 0 if open[0] else 2
		along_x = true
		long = w
	var cuts : Array[float] = [-long*.5]
	var lobby := floors >= 2
	var entry := -1
	if lobby:
		# the stairwell takes a narrow slice, at one end or between two shops
		if long > 24.:
			var mid := rng.randf_range(-2.,2.)
			cuts.append(mid-2.4)
			cuts.append(mid+2.4)
			entry = 1
		else:
			cuts.append(long*.5-4.8)
			entry = 1
	elif long > 24.:
		cuts.append(0.)
	cuts.append(long*.5)
	for i in cuts.size()-1:
		var r := Rect2(c.x+cuts[i],c.z-d*.5,cuts[i+1]-cuts[i],d) if along_x else Rect2(c.x-w*.5,c.z+cuts[i],w,cuts[i+1]-cuts[i])
		g.units.append({rect=r,type="entry" if i==entry else "",sides=[front]})
		if i>0:
			var a := Vector3(c.x+cuts[i],0,c.z-d*.5) if along_x else Vector3(c.x-w*.5,0,c.z+cuts[i])
			g.walls.append([a,a+(Vector3(0,0,d) if along_x else Vector3(w,0,0))])
	if entry>=0:
		var m := (cuts[entry]+cuts[entry+1])*.5
		var back := -1. if front in [0,1] else 1.
		g.core = c+(Vector3(m,0,back*(d*.5-3.2)) if along_x else Vector3(back*(w*.5-3.2),0,m))
		g.core_turn = front
	_lease(g)
	_ground_floor(g,c,w,d,open)
	var height := floors*STOREY
	var top := _mass(c+Vector3.UP*GROUND,w,height,d,g.tint,style,g.layer)
	match style:
		1,2:
			# bracketed cornice
			_roof_ring(top+Vector3.UP*.12,w,d,.42,.42,.7,g.tint.darkened(.25) if style==1 else g.tint,-1 if style==1 else 11)
			_ring(top-Vector3.UP*.28,w,d,.34,.2,.4,g.tint.darkened(.35) if style==1 else g.tint,-1 if style==1 else 11)
			_roof_ring(top+Vector3.UP*.55,w,d,.5,.06,.3,g.tint,g.layer)
		_:
			_parapet(top,w,d,g.tint,g.layer)
	if style==1 and floors>2:
		_fire_escape(c,w,d,front,floors)
	elif style in [5,6]:
		_balconies(c,w,d,front,floors,style)
	_roofprops(top,w,d,false)
	if rng.randf()<.8:
		for i in rng.randi_range(2,6):
			var k := rng.randi_range(1,floors-1) if floors>1 else 0
			var side := (front+rng.randi_range(0,1)*2)%4
			var rot := Basis(Vector3.UP,side*PI*.5)
			var span := w if side%2==0 else d
			var deep := d if side%2==0 else w
			var s : Array = STYLE[style]
			var cols := maxi(2,roundi(span/s[0]))
			var t := ((rng.randi_range(0,cols-1)+.5)/cols-.5)*span
			if s[0]>2.5 and not (style==1 and absf(t)<4. and side==front):
				g.items.append(kit.place("ac5",c+rot.x*t+rot.z*(deep*.5+.12)+Vector3.UP*(GROUND+k*STOREY+.55),side*PI*.5,Color(1.2,1.2,1.2,0),.8,g))

func _fire_escape(c:Vector3,w:float,d:float,side:int,floors:int) -> void:
	var rot := Basis(Vector3.UP,side*PI*.5)
	var half := (d if side%2==0 else w)*.5
	var iron := Color("1c1e20")
	for k in floors:
		var p := c+rot.z*(half+.72)+Vector3.UP*(GROUND+k*STOREY+.42)
		_box(p,Vector3(5.4,.06,1.2),iron,0,DETAIL,rot)
		for y : float in [.45,.95]:
			_box(p+Vector3.UP*y+rot.z*.58,Vector3(5.4,.04,.04),iron,0,DETAIL,rot)
			for s : int in [-1,1]:
				_box(p+Vector3.UP*y+rot.x*s*2.68,Vector3(.04,.04,1.2),iron,0,DETAIL,rot)
		for s in range(-4,5):
			_box(p+Vector3.UP*.5+rot.x*s*.67+rot.z*.58,Vector3(.03,1.,.03),iron,0,DETAIL,rot)
		if k<floors-1:
			var dir := 1. if k%2==0 else -1.
			var tilt := rot*Basis(Vector3.BACK,dir*.82)
			for s : int in [-1,1]:
				_box(p+Vector3.UP*STOREY*.5+rot.z*(.12+s*.28),Vector3(4.5,.1,.05),iron,0,DETAIL,tilt)
			for q in 9:
				_box(p+rot.x*dir*((q+.5)/9.-.5)*3.05+Vector3.UP*((q+.5)/9.*STOREY)+rot.z*.12,Vector3(.26,.03,.56),iron,0,DETAIL,rot)

func _balconies(c:Vector3,w:float,d:float,side:int,floors:int,style:int) -> void:
	var rot := Basis(Vector3.UP,side*PI*.5)
	var span := w if side%2==0 else d
	var half := (d if side%2==0 else w)*.5
	var cols := maxi(2,roundi(span/STYLE[style][0]))
	var wide := span/cols
	for i in cols:
		if i%2==1:
			continue
		for k in floors:
			var p := c+rot.x*((i+.5)*wide-span*.5)+rot.z*(half+.62)+Vector3.UP*(GROUND+k*STOREY+.06)
			_box(p,Vector3(wide*.86,.16,1.25),_owner.tint,0,DETAIL,rot,_owner.layer)
			if style==5:
				_push(GLASS,p+Vector3.UP*.6+rot.z*.58,Vector3(wide*.84,.95,.03),Color("9fb4b8"),Color(0,0,0,0),rot)
				_box(p+Vector3.UP*1.1+rot.z*.58,Vector3(wide*.86,.05,.07),STEEL,0,DETAIL,rot)
			else:
				_box(p+Vector3.UP*1.05+rot.z*.58,Vector3(wide*.86,.05,.05),METAL,0,DETAIL,rot)
				for q in 9:
					_box(p+Vector3.UP*.55+rot.z*.58+rot.x*((q-4)*wide*.105),Vector3(.025,1.,.025),METAL,0,DETAIL,rot)
			for s : int in [-1,1]:
				var brink := p+rot.x*s*wide*.42
				if style==5:
					_push(GLASS,brink+Vector3.UP*.6,Vector3(.03,.95,1.14),Color("9fb4b8"),Color(0,0,0,0),rot)
					_box(brink+Vector3.UP*1.1,Vector3(.07,.05,1.2),STEEL,0,DETAIL,rot)
				else:
					_box(brink+Vector3.UP*1.05,Vector3(.05,.05,1.2),METAL,0,DETAIL,rot)
					for q in 4:
						_box(brink+Vector3.UP*.55+rot.z*(q-1.5)*.3,Vector3(.025,1.,.025),METAL,0,DETAIL,rot)

func _roofprops(c:Vector3,w:float,d:float,big:bool) -> void:
	var g := _owner
	# stair and lift head, with a real door
	var shed := c+Vector3(clampf(g.core.x-c.x,-w*.3,w*.3),0,clampf(g.core.z-c.z,-d*.3,d*.3)) if g.core!=Vector3.ZERO else c+Vector3(w*.28,0,d*.26)
	_mass(shed,4.2,2.7,4.4,Color("b9b4a8"),3,9)
	_harden(_box(shed+Vector3(0,2.78,0),Vector3(4.6,.16,4.8),Color("77746c"),0,EDGE))
	_box(shed+Vector3(2.13,1.05,0),Vector3(.08,2.1,1.),Color("5b3b2c"),0,DETAIL)
	_box(shed+Vector3(2.16,2.35,0),Vector3(.14,.16,.3),Color("ffd9a0"),2.2,DETAIL)
	g.shells.back().trim = g.pieces.slice(-3)
	for j in (3 if big else 1):
		var p := c+Vector3(-w*.3,0,-d*.3+j*2.6)
		g.items.append(kit.place("ac1",p,PI*.5*rng.randi_range(0,3),Color(1.3,1.3,1.3,0),1.35 if big else 1.,g))
	g.items.append(kit.place(_pick(["ac2","ac3","ac4"]),c+Vector3(-w*.1,0,d*.32),rng.randf()*TAU,Color(1.2,1.2,1.2,0),1.2,g))
	for i in rng.randi_range(1,3):
		_box(c+Vector3(rng.randf_range(-.3,.3)*w,.5,rng.randf_range(-.35,-.05)*d),Vector3(.3,1.,.3),STEEL,0,POLE)
	if not big and rng.randf()<0.42:
		var p := c+Vector3(w*0.23,0,-d*0.23)
		for i : int in [-1,1]:
			for j : int in [-1,1]:
				_box(p+Vector3(i*0.91,0.91,j*0.91),Vector3(0.16,1.82,0.16),METAL,0,EDGE)
		var tank := _box(p+Vector3.UP*3.3,Vector3(3.2,3.4,3.2),Color("a58a6c"),0,BARREL,Basis.IDENTITY,13)
		for y : float in [2.1,3.0,4.0,4.8]:
			_box(p+Vector3.UP*y,Vector3(3.27,0.07,3.27),METAL,0,BARREL)
		_box(p+Vector3.UP*5.1,Vector3(3.4,0.24,3.4),Color("50463c"),0,BARREL)
		tank.solid = _solid(g,p+Vector3.UP*2.61,Vector3(3.4,5.22,3.4),Basis.IDENTITY,true)
		# The tank stands on a single cylinder. Its legs, hoops and lid
		# share the cylinder's damage bounds so they cannot hang in midair.
		for part in g.pieces.slice(-10):
			part.bounds = AABB(p-Vector3(1.7,0,1.7),Vector3(3.4,5.22,3.4))

# ---- ground floors ----

## Give every unit a trade and a name.
func _lease(g:Structure) -> void:
	for u in g.units:
		if u.type == "":
			var area : float = u.rect.get_area()
			var pool : Array = Rooms.TRADES_BIG if area>170. else Rooms.TRADES_SMALL
			u.type = _pick(pool)
		elif u.type == "lobby" and g.use == "hotel":
			u.type = "hotel"
		var key : String = {lobby="homes" if g.use=="homes" else "office",entry="homes"}.get(u.type,u.type)
		u.sign = _pick(Rooms.SIGNS[key])
		u.tint = _pick(PAINT) if not u.type in ["lobby","hotel","entry"] else Color("34302c")
		u.seed = rng.randi()
		if u.type in ["lobby","hotel","entry"]:
			g.title = u.sign

func _unit_at(g:Structure,p:Vector3) -> Dictionary:
	for u in g.units:
		if u.rect.has_point(Vector2(p.x,p.z)):
			return u
	return g.units[0]

func _ground_floor(g:Structure,c:Vector3,w:float,d:float,open:Array) -> void:
	var stone : bool = g.layer in [9,11,12]
	for i : int in [-1,1]:
		for j : int in [-1,1]:
			var p := c+Vector3(i*(w*.5-.34),2.18,j*(d*.5-.34))
			_box(p,Vector3(.8,4.36,.8),g.tint,0,EDGE,Basis.IDENTITY,g.layer).solid = _solid(g,p,Vector3(.8,4.36,.8))
	for side in 4:
		var rot := Basis(Vector3.UP,side*PI*.5)
		var span := w if side%2==0 else d
		var half := (d if side%2==0 else w)*.5
		var bays := maxi(3,roundi(span/4.1))
		var bw := span/bays
		var at := func(t:float,y:float,out:float) -> Vector3: return c+rot.x*t+Vector3.UP*y+rot.z*(half+out)
		# which bays belong to which unit, so its door lands in the middle of its own front
		var owners := []
		var mine := {}
		for i in bays:
			var u := _unit_at(g,at.call(-span*.5+bw*(i+.5),0.,-1.))
			owners.append(u)
			if not mine.has(u.seed):
				mine[u.seed] = []
			mine[u.seed].append(i)
		for i in bays:
			var t := -span*.5+bw*(i+.5)
			var u : Dictionary = owners[i]
			if i>0:
				var p : Vector3 = at.call(-span*.5+bw*i,2.18,-.2)
				_box(p,Vector3(.46,4.34,.5),g.tint,0,EDGE,rot,g.layer).solid = _solid(g,p,Vector3(.46,4.34,.5),rot)
			if not open[side]:
				_back_wall(g,at,rot,t,bw,i)
				continue
			var plain : bool = u.type in ["lobby","hotel","entry"]
			var p : Vector3 = at.call(t,3.85,-.2)
			_box(p,Vector3(bw-.02,1.,.42),g.tint if plain else u.tint,0,EDGE,rot,g.layer if plain else -1)
			var door : bool = side in u.sides and i == mine[u.seed][mine[u.seed].size()/2]
			if door:
				_doorway(g,u,at,rot,t,bw,side)
				var width := minf(6.0,mine[u.seed].size()*bw-1.)
				_push(AD,at.call(t,3.86,.06),Vector3(width,width/8.,.09),g.tint.darkened(.8) if plain else u.tint,Color(u.sign,0,0,1),rot)
			else:
				_window(g,u,at,rot,t,bw)
			if u.type in ["cafe","restaurant","grocery","books","boutique","bar"] and not door:
				var cloth : Color = u.tint.lightened(.12) if u.sign%2 else Color("b9402f")
				_box(at.call(t,3.13,.62),Vector3(bw-.35,.05,1.4),cloth,0,DETAIL,rot*Basis(Vector3.RIGHT,.34))
				_box(at.call(t,2.79,1.27),Vector3(bw-.35,.24,.03),cloth.darkened(.2),0,DETAIL,rot)
			if u.type in ["cafe","restaurant"] and not door and rng.randf()<.75:
				var q : Vector3 = at.call(t,0.,1.05)
				g.items.append(kit.place("terrace",q,side*PI*.5+PI*.5,Color(1,1,1,0),1.,g))
				for s : int in [-1,1]:
					if rng.randf()<.55:
						spots.append({pos=q+rot.x*s*.62+Vector3.UP*.47,yaw=side*PI*.5+(PI*.5 if s>0 else -PI*.5),clips=["sit","sit2"],role="any",seat=true})
			elif plain and door and u.type!="entry":
				for s : int in [-1,1]:
					g.items.append(kit.place("planter",at.call(t+s*1.7,0.,.45),side*PI*.5,Color(1,1,1,0),1.,g))
					g.items.append(kit.place("plant",at.call(t+s*1.7,.3,.45),rng.randf()*TAU,Color(1,1,1,0),1.1,g))
		# belt course hides the joint with the storeys above
	_ring(c+Vector3.UP*4.52,w,d,.3,.16,.5,g.tint if stone else Color("cfc6b6"),g.layer if stone else 9)

func _window(g:Structure,u:Dictionary,at:Callable,rot:Basis,t:float,bw:float) -> void:
	var wide := bw-.44
	_box(at.call(t,.26,-.16),Vector3(wide,.52,.3),u.tint.darkened(.1),0,EDGE,rot)
	var pane := _push(GLASS,at.call(t,1.93,-.16),Vector3(wide,2.86,.035),Color("8fa6a4"),Color(0,0,0,0),rot)
	pane.solid = _solid(g,at.call(t,1.7,-.18),Vector3(wide,3.4,.2),rot)
	for s : float in [-.5,0.,.5]:
		_box(at.call(t+s*(wide-.06),1.93,-.16),Vector3(.06,2.86,.1),METAL,0,DETAIL,rot)
	_box(at.call(t,2.62,-.16),Vector3(wide,.05,.09),METAL,0,DETAIL,rot)

func _doorway(g:Structure,u:Dictionary,at:Callable,rot:Basis,t:float,bw:float,side:int) -> void:
	var gap := 1.95
	var lite := (bw-.44-gap)*.5
	for s : int in [-1,1]:
		var x := t+s*(gap+lite)*.5
		var pane := _push(GLASS,at.call(x,1.35,-.16),Vector3(lite-.08,2.4,.035),Color("8fa6a4"),Color(0,0,0,0),rot)
		pane.solid = _solid(g,at.call(x,1.35,-.18),Vector3(lite,2.7,.2),rot)
		_box(at.call(t+s*gap*.5,1.35,-.16),Vector3(.09,2.7,.14),METAL,0,DETAIL,rot)
		_box(at.call(x,.07,-.16),Vector3(lite,.14,.2),METAL,0,DETAIL,rot)
		# leaves stand open, folded back into the room
		var leaf := rot*Basis(Vector3.UP,s*1.42)
		var hinge : Vector3 = at.call(t+s*(gap*.5-.07),1.2,-.24)
		var mid := hinge-leaf.x*s*.46
		_push(GLASS,mid,Vector3(.86,2.2,.03),Color("9db3b0"),Color(0,0,0,0),leaf)
		_box(mid,Vector3(.06,.5,.12),STEEL,0,DETAIL,leaf)
		_box(mid-Vector3.UP*1.13,Vector3(.92,.12,.05),METAL,0,DETAIL,leaf)
	_box(at.call(t,2.68,-.16),Vector3(bw-.44,.1,.16),METAL,0,DETAIL,rot)
	_push(GLASS,at.call(t,3.05,-.16),Vector3(bw-.5,.62,.035),Color("8fa6a4"),Color(0,0,0,0),rot)
	var lintel := _box(at.call(t,3.55,-.2),Vector3(.02,.02,.02),METAL)
	var size := Vector3(bw-.3,1.8,.3)
	lintel.solid = _solid(g,at.call(t,3.6,-.2),size,rot)
	lintel.bounds = Transform3D(rot,at.call(t,3.6,-.2))*AABB(-size*.5,size)
	_box(at.call(t,.012,-.1),Vector3(gap,.024,.9),Color("24221f"),0,DETAIL,rot)
	if not u.has("doors"):
		u.doors = []
	u.doors.append([at.call(t,0.,.9),side])

func _back_wall(g:Structure,at:Callable,rot:Basis,t:float,bw:float,i:int) -> void:
	var p : Vector3 = at.call(t,2.18,-.17)
	_box(p,Vector3(bw-.4,4.34,.32),g.tint,0,EDGE,rot,g.layer).solid = _solid(g,p,Vector3(bw-.4,4.34,.32),rot)
	if i%3==1:
		_box(at.call(t,1.06,.0),Vector3(1.02,2.12,.06),Color("4a4f52"),0,DETAIL,rot)
		_box(at.call(t,2.45,.07),Vector3(.3,.16,.18),Color("ffe0b0"),1.6,DETAIL,rot)
	elif rng.randf()<.35:
		var prop : String = _pick(["dumpster","cans","crate","recycle","carton"])
		g.items.append(kit.place(prop,at.call(t,0.,.75),atan2(rot.z.x,rot.z.z),Color(1,1,1,0),1.,g))

# ---- streets ----

func _avenue(c:Vector3) -> void:
	_owner = null
	for i in 4:
		var turn := i*PI*.5
		var rot := Basis(Vector3.UP,turn)
		var walk := c+rot.z*22.15
		for side : int in [-1,1]:
			var lamp := walk+rot.x*side*15.
			kit.place("lamp",lamp+rot.z*.52,turn,Color(1,1,1,0),1.62)
			if rng.randf()<.8:
				var pit := walk+rot.x*side*7.4
				_box(pit+Vector3.UP*.011,Vector3(1.5,.022,1.3),Color("4a3d31"),0,DETAIL,rot,1)
				var h := rng.randf_range(6.2,8.6)
				kit.place("maple",pit,rng.randf()*TAU,_pick(LEAVES),h)
			if rng.randf()<.55:
				kit.place(_pick(["bin","bin","recycle","ubox"]),walk+rot.x*side*12.4-rot.z*.15,turn,Color(1,1,1,0))
			if rng.randf()<.3:
				kit.place("bench",walk+rot.x*side*4.-rot.z*.25,turn+PI)
				spots.append({pos=walk+rot.x*(side*4.+.35)-rot.z*.25+Vector3.UP*.48,yaw=turn,clips=["sit","sit2"],role="any",seat=true})
		if rng.randf()<.5:
			kit.place("hydrant",walk+rot.x*rng.randf_range(-11.,11.)+rot.z*.2,turn)
		if rng.randf()<.07:
			kit.place("hotdog",walk+rot.x*1.5-rot.z*.4,turn+PI*.5)
			spots.append({pos=walk+rot.x*1.5-rot.z*1.35,yaw=turn+PI,clips=["counter","wait","look"],role="any"})
			spots.append({pos=walk+rot.x*.2-rot.z*.5,yaw=turn-PI*.5,clips=["wait","text"],role="any"})
		if rng.randf()<.05:
			for k in 3:
				kit.place(_pick(["cone","barrier"]),walk+rot.x*(-9.5+k*1.6)+rot.z*.25,turn+rng.randf_range(-.2,.2))

func _signal(c:Vector3) -> void:
	for i in 4:
		var rot := Basis(Vector3.UP,i*PI*0.5)
		_new_structure()
		var post := c - rot.z*8.45+rot.x*8.45
		var elbow := post+Vector3.UP*5.9
		var tip := elbow-rot.x*4.9
		_rod(post,elbow,0.2,METAL)
		kit.walkspace.mast(_owner.pieces.back(),post)
		_box(post+Vector3.UP*.2,Vector3(.42,.4,.42),METAL,0,POLE)
		_rod(elbow,tip-rot.x*0.61,0.13,METAL)
		_harden(_owner.pieces.back(),true)
		_rod(elbow-Vector3.UP*1.2,elbow-rot.x*1.52,0.08,METAL)
		_harden(_owner.pieces.back(),true)
		for k : float in [0.,3.1]:
			var head := (tip if k==0. else elbow+rot.x*.0-rot.x*1.8)-Vector3.UP*.1
			_harden(_box(head-Vector3.UP*0.56,Vector3(0.38,1.12,0.3),Color("c79a1e"),0,DETAIL,rot))
			_box(head-Vector3.UP*0.56+rot.z*.02,Vector3(0.6,1.34,0.04),Color("15181b"),0,DETAIL,rot)
			for j in 3:
				var led := head-Vector3.UP*(0.2+0.36*j)+rot.z*0.17
				_push(POLE,led,Vector3(0.24,0.06,0.24),Color.WHITE,Color(0,(i%2)+1,j,0),rot*Basis(Vector3.RIGHT,PI*0.5))
				_box(led+Vector3.UP*0.13+rot.z*0.09,Vector3(0.28,0.03,0.22),Color("c79a1e"),0,DETAIL,rot)
		# the plate names the street it hangs across
		var line := (roundi(c.x/60.) if i%2==0 else 9+roundi(c.z/60.))+5
		_harden(_push(AD,elbow-Vector3.UP*.32-rot.x*3.3,Vector3(2.,.3,.05),Color.WHITE,Color(46+posmod(line,18),1,0,1),rot))
		_box(post+rot.x*.02+Vector3.UP*1.12-rot.x*.14,Vector3(.16,.3,.16),Color("c79a1e"),0,DETAIL,rot)
	_owner = null

func _park(c:Vector3,plaza:bool) -> void:
	_owner = null
	for i : int in [-1,1]:
		for j : int in [-1,1]:
			var q := c+Vector3(11.7*i,0,11.7*j)
			for k in 4:
				var p := q+Vector3((k%2-0.5)*8.4+rng.randf_range(-1.2,1.2),0,((k>>1)-0.5)*8.4+rng.randf_range(-1.2,1.2))
				if rng.randf()<.8:
					kit.place("oak" if (k+i)%3==0 else "maple",p,rng.randf()*TAU,_pick(LEAVES)*(Color(2.6,2.6,2.) if (k+i)%3==0 else Color.WHITE),rng.randf_range(6.5,10.5))
			if not plaza:
				kit.place("oak",q,rng.randf()*TAU,Color(3.,3.1,2.2),12.5)
			if rng.randf()<.8:
				# someone always lies on the grass on a good day
				spots.append({pos=q+Vector3(rng.randf_range(-2,2),0,rng.randf_range(-2,2)),yaw=rng.randf()*TAU,clips=["photo","dance","read","talk"],role="any"})
	for i in 4:
		var turn := PI*0.5*i
		var rot := Basis(Vector3.UP,turn)
		for j : int in [-1,1]:
			var p := c+rot.z*13.5+rot.x*(j*3.6)
			kit.place("bench",p,turn-j*PI*.5)
			if rng.randf()<.7:
				spots.append({pos=p+Vector3.UP*.48+rot.z*rng.randf_range(-.4,.4),yaw=turn-j*PI*.5+PI,clips=["sit","sit2"],role="any",seat=true})
			var lamp := p+rot.z*3.
			_new_structure()
			_rod(lamp,lamp+Vector3.UP*2.93,0.1,METAL)
			_harden(_owner.pieces.back(),true)
			_harden(_box(lamp+Vector3.UP*3.06,Vector3(0.3,0.42,0.3),Color("ffdcab"),2.4,POLE),true)
			_box(lamp+Vector3.UP*3.31,Vector3(0.44,0.08,0.44),METAL,0,POLE)
			_owner = null
			kit.place("bin",p-rot.z*2.1,0)
	# Tideclock: a bronze armillary over a stone basin.
	_new_structure()
	var scale_factor := 1.0 if plaza else 0.68
	_box(c+Vector3.UP*0.14,Vector3(11.4,0.28,11.4),Color("d8d2c6"),0,BARREL,Basis.IDENTITY,11)
	_box(c+Vector3.UP*0.35,Vector3(10.6,0.26,10.6),Color("e8e2d6"),0,BARREL,Basis.IDENTITY,11)
	_box(c+Vector3.UP*0.42,Vector3(9.8,0.16,9.8),Color("1c4a55"),0,BARREL,Basis.IDENTITY,98)
	_harden(_box(c+Vector3.UP*0.62,Vector3(3.4,0.5,3.4),Color("b8b0a4"),0,BARREL,Basis.IDENTITY,11),true)
	_solid(_owner,c+Vector3.UP*.24,Vector3(11.4,.48,11.4),Basis.IDENTITY,true)
	var origin := c + Vector3.UP*(0.68+3.91*scale_factor)
	for j in (3 if plaza else 1):
		var ring := Basis(Vector3.UP,j*1.13+0.6)*Basis(Vector3.RIGHT,0.17+j*0.32)
		var radius := scale_factor*(3.95-j*0.59)
		for k in 40:
			var m := ring*Basis(Vector3.FORWARD,k*TAU/40.0)
			_harden(_box(origin+m.y*radius,Vector3(radius*0.163,0.2,0.3),Color("8a5f2c"),0,EDGE,m))
	_harden(_box(origin,Vector3.ONE*(1.5*scale_factor),Color("ffb27a"),.7,BARREL),true)
	_rod(c,origin,0.24,Color("6f522a"),BARREL)
	_harden(_owner.pieces.back(),true)
	_owner = null

func _waterfront() -> void:
	for r : Rect2 in [HOME,ISLE]:
		Shore.quay(self,r)
	Shore.bed(self)
	Beach.build(self)
	add_child(prints)
	Shore.bridge(self)
	_owner = null
	# Distant coast. Each slab sits a little lower than the last, so no two tops coincide.
	for k in 90:
		var a := k*TAU/90
		# a long oval round both islands
		var along := k/90.*(TAU*850.+1440.)
		var half := PI*850.
		var out := Vector2.from_angle(along/850.-PI*.5)
		var from := 720.
		if along>half:
			out = Vector2(0,1)
			from = 720.-(along-half)
		if along>half+720.:
			out = Vector2.from_angle((along-720.)/850.-PI*.5)
			from = 0.
		if along>half*2.+720.:
			out = Vector2(0,-1)
			from = along-half*2.-720.
		var coast := Vector3(out.x,0,out.y)*(rng.randf_range(690,770)+95.)+Vector3(from,0,0)
		_push(MASS,coast-Vector3.UP*(0.7+k*.017),Vector3(156,5,140),Color("6f7a72"),Color(156,5,140,3+8*9),Basis.IDENTITY,true)
		for n in 2:
			var floors := roundi(rng.randf_range(4,16)*(1.0+pow(sin(a*3),2)*1.52))
			var h := floors*STOREY
			var span := rng.randf_range(22,48)
			var style : int = _pick([0,1,2,5,6])
			var pos := coast+Vector3(rng.randf_range(-37,37),1.2+h/2,rng.randf_range(-37,37))
			_push(MASS,pos,Vector3(span,h,span*.8),_pick(GLASS_TINT) if style==0 else _pick(STUCCO),Color(span,h,span*.8,style+8*[12,6,11,0,0,9,10][style]),Basis.IDENTITY,true)

# ---- index, damage, repair ----

func _index_structures() -> void:
	_owner = null
	for g in _all:
		if g.pieces.is_empty() and g.shells.is_empty():
			continue
		g.bounds = g.shells[0].box if not g.shells.is_empty() else g.pieces[0].bounds
		for s in g.shells:
			g.bounds = g.bounds.merge(s.box)
		for p in g.pieces:
			g.bounds = g.bounds.merge(p.bounds)
		if g.rect.has_area():
			buildings.append(g)
			_lot_power(g,true)
			if g.core != Vector3.ZERO:
				lifts.append(g)
		for x in range(floori(g.bounds.position.x/CELL),floori(g.bounds.end.x/CELL)+1):
			for z in range(floori(g.bounds.position.z/CELL),floori(g.bounds.end.z/CELL)+1):
				var cell := Vector2i(x,z)
				if not _nearby.has(cell):
					_nearby[cell] = []
				_nearby[cell].append(g)
	_shards = MultiMesh.new()
	_shards.transform_format = MultiMesh.TRANSFORM_3D
	_shards.mesh = _meshes[EDGE]
	_shards.use_colors = true
	_shards.use_custom_data = true
	_shards.instance_count = POOL_SIZE
	for i in POOL_SIZE:_shards.set_instance_custom_data(i,Color(0,0,0,10))
	_shards.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _shards
	node.material_override = _trim
	node.name = "Rubble"
	node.custom_aabb = AABB(Vector3(-700,-30,-700),Vector3(2100,330,1400))
	add_child(node)
	_scorch_material = _shader("scorch")
	_scorch = MultiMesh.new()
	_scorch.transform_format = MultiMesh.TRANSFORM_3D
	var sheet := PlaneMesh.new()
	sheet.subdivide_width = 20 # enough points to follow the slope of the beach
	sheet.subdivide_depth = 20
	_scorch.mesh = sheet
	_scorch.use_custom_data = true
	_scorch.instance_count = SCAR_LIMIT
	_scorch.visible_instance_count = 0
	var ground_marks := MultiMeshInstance3D.new()
	ground_marks.name = "Burns"
	ground_marks.multimesh = _scorch
	ground_marks.material_override = _scorch_material
	ground_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground_marks.custom_aabb = AABB(Vector3(-700,-30,-700),Vector3(2100,330,1400))
	add_child(ground_marks)

func _mark(pos:Vector3,radius:float) -> void:
	var high := pos.y-street_y(pos.x,pos.z)
	if high > radius*.79 or high<-.5:
		return
	var r := clampf(radius*.82-high*.32,1.28,13.7)
	for i in range(_scars.size()-1,-1,-1):
		var spot := _scars[i]
		if Vector2(spot.x-pos.x,spot.y-pos.z).length()<r*.45:
			r = maxf(r,spot.z)
			_scars.remove_at(i)
	if _scars.size()>=SCAR_LIMIT:
		_scars.pop_front()
	_scars.append(Vector4(pos.x,pos.z,r,_elapsed))
	_repaint()

func _repaint() -> void:
	_scorch.visible_instance_count = _scars.size()
	for i in _scars.size():
		var spot := _scars[i]
		# every mark gets its own height, so overlapping burns never flicker
		var y := street_y(spot.x,spot.y)+.034+i*.0016
		_scorch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(spot.z,1,spot.z)),Vector3(spot.x,y,spot.y)))
		var lies := 0. if inland(spot.x,spot.y)>=0. else (2. if on_deck(spot.x,spot.y) else 1.) # street, sand, bridge
		_scorch.set_instance_custom_data(i,Color(spot.w,spot.z,lies,.034+i*.0016))

func _distance(box:AABB, point:Vector3) -> float:
	return point.distance_to(point.clamp(box.position,box.end))

func _lookup(pos:Vector3,radius:float) -> Array:
	var found := {}
	for x in range(floori((pos.x-radius)/CELL),floori((pos.x+radius)/CELL)+1):
		for z in range(floori((pos.z-radius)/CELL),floori((pos.z+radius)/CELL)+1):
			for g in _nearby.get(Vector2i(x,z),[]):
				if not found.has(g) and _distance(g.bounds,pos)<radius:
					found[g]=true
	return found.keys()

func _touches(s:Shell,pos:Vector3,radius:float) -> bool:
	if not s.round_tower:
		return _distance(s.box,pos)<radius
	var v := pos-s.box.get_center()
	if s.crown and pos.y>s.box.end.y-radius:
		var edge := maxf(0.,Vector2(v.x,v.z).length()-s.crown.bounds.size.x*.5)
		if Vector2(edge,maxf(0.,pos.y-s.crown.bounds.end.y)).length()<radius:
			return true
	var d := Vector2(maxf(0.0,Vector2(v.x,v.z).length()-s.box.size.x*0.5),maxf(0.0,absf(v.y)-s.box.size.y*0.5))
	return d.length()<radius

func _add_chips(from:Vector3,point:Vector3,tone:Color,count:int,force:float,large:bool=false,indoor:=false) -> void:
	var n := (point-from).normalized()
	for k in mini(mini(POOL_SIZE,chip_limit)-_scattered.size(),count):
		var item := Chip.new()
		item.source = point
		item.indoor = indoor
		var side := Vector3(rng.randf_range(-1.,1.),rng.randf_range(-.46,1.1),rng.randf_range(-1.,1.))
		item.p = point+side*rng.randf_range(.08,1.2)
		item.v = side*rng.randf_range(3.1,7.9) + n*clampf(force*.28,1.9,13.5) + Vector3.UP*rng.randf_range(2.1,6.9)
		item.rot = Basis(Vector3.UP,rng.randf_range(0,TAU))
		item.spin = Basis(Vector3(.34,.27,.8).normalized(),rng.randf_range(-.19,.19))
		item.life = rng.randf_range(2.5,6.0)
		item.s = Vector3(rng.randf_range(.28,1.),rng.randf_range(.13,.45),rng.randf_range(.47,1.))*rng.randf_range(.14,.61)
		item.tone = tone.lerp(Color(.24,.23,.22),rng.randf_range(.2,.7))
		if large:
			item.s *= rng.randf_range(2.6,5.4)
			item.v *= .7
			item.life += rng.randf_range(8.,16.)
			item.spin = Basis(Vector3(.64,.27,.62).normalized(),rng.randf_range(-.05,.05))
		_scattered.append(item)

func _disable_shell(s:Shell) -> void:
	s.piece.remove()
	if s.occluder:
		s.occluder.visible = false

# Unopened storeys of a broken shell stay as plain slices of the original box.
func _reslice(g:Structure,s:Shell) -> void:
	_set_solid(g,s.solid,false)
	for i in s.slice_solids:
		_set_solid(g,i,false)
	s.slice_solids.clear()
	var n := s.storeys()
	var runs := []
	var from := -1
	for k in n+1:
		if k<n and not s.open.has(k):
			if from<0:
				from = k
		elif from>=0:
			runs.append([from,k])
			from = -1
	if runs.is_empty():
		if s.slices:s.slices.visible=false
		return
	if not s.slices:
		var pool:=MultiMesh.new()
		pool.transform_format=MultiMesh.TRANSFORM_3D
		pool.use_colors=true
		pool.use_custom_data=true
		pool.mesh=_meshes[ROUND if s.round_tower else MASS]
		# Alternating broken and intact levels need at most ceil(n/2) spans.
		pool.instance_count=ceili(n*.5)
		s.slices=MultiMeshInstance3D.new()
		s.slices.multimesh=pool
		s.slices.material_override=_faces
		add_child(s.slices)
	var mm:=s.slices.multimesh
	mm.visible_instance_count=runs.size()
	s.slices.visible=true
	for i in runs.size():
		var h : float = (runs[i][1]-runs[i][0])*STOREY
		var c := s.box.get_center()
		c.y = s.box.position.y+runs[i][0]*STOREY+h*.5
		var size := Vector3(s.box.size.x,h,s.box.size.z)
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(size),c))
		mm.set_instance_color(i,s.piece.tone)
		mm.set_instance_custom_data(i,Color(c.x,c.y,c.z,s.piece.attrib.a))
		if i>=s.slice_pool.size():
			s.slice_pool.append(_solid(g,c,size,Basis.IDENTITY,s.round_tower))
		else:
			var slot:int=s.slice_pool[i]
			PhysicsServer3D.body_set_shape(g.body,slot,_shape(size,s.round_tower))
			PhysicsServer3D.body_set_shape_transform(g.body,slot,Transform3D(Basis.IDENTITY,c))
			g.solids[slot][0]=c
			_set_solid(g,slot,true)
		s.slice_solids.append(s.slice_pool[i])

## Turn one storey into real rooms. Used by blasts and by the lift.
func open_storey(g:Structure,s:Shell,k:int) -> Object:
	if s.open.has(k) or g.lost or s.style==3:
		return s.open.get(k)
	_disable_shell(s)
	if s.crown and k==s.storeys()-1:
		s.crown.remove()
		_set_solid(g,s.crown.solid,false)
	var level := Rooms.storey(self,g,s,k)
	s.open[k] = level
	_reslice(g,s)
	if not level.holes.is_empty():
		expose_below(level,level.holes)
	opened.emit(level)
	return level

# A sealed slice ends at the underside of the floor above. Its solid top
# would catch debris at the old floor height even after that slab was gone.
func expose_below(level:Object,holes:Array) -> void:
	var g : Structure = level.g
	if level.y<GROUND+.1:
		if g.ground:
			g.ground.lose_ceiling(holes,true)
		return
	for s in g.shells:
		if s.style==3:
			continue
		var k := roundi((level.y-s.box.position.y)/STOREY)-1
		if k<0 or k>=s.storeys() or absf(s.box.position.y+(k+1)*STOREY-level.y)>.1:
			continue
		# Large blasts may breach many contiguous floors. Unseal the first
		# one now and leave further work to the usual per-frame budget.
		if _opening_below and not s.open.has(k):
			_queue_room(g,s,k,holes)
		else:
			var previous := _opening_below
			_opening_below = true
			var below := open_storey(g,s,k)
			_opening_below = previous
			if below:
				below.lose_ceiling(holes,true)

func _salvage(g:Structure,level:Object) -> void:
	# Retain some recognisable furniture amidst the collapse rubble. A held
	# object keeps its actor and momentum even if its old room disappears.
	var discard := []
	var count := 0
	for it in level.items:
		var active : bool = it.link!=null and it.link.free_fall
		if it.gone or (not active and not it.loose and (count>=5 or g.salvage.size()>=30)):
			discard.append(it)
			continue
		it.owner = g
		# Furniture that falls from the destroyed room loses its baked indoor light.
		it.tint.a = 0.
		it.solid = -1
		g.salvage.append(it)
		count += 1
		if not active:
			kit.release(it,Vector3(rng.randf_range(-3.,3.),-.6,rng.randf_range(-3.,3.)))
	level.items = discard

func _drop_level(level:Object) -> void:
	closed.emit(level)
	if level.g.lost:
		_salvage(level.g,level)
	level.free_all()
	level.unlink()

func _close_shell(g:Structure,s:Shell,falling:=false) -> void:
	if not falling:s.clear_fragments()
	for level in s.open.values():
		if falling and level.node:
			for batch in level.node.get_children():
				if batch is GeometryInstance3D:batch.set_instance_shader_parameter("outage",1.)
			s.fragments.append(level.node)
			level.node=null
		_drop_level(level)
	s.open.clear()
	for i in s.slice_solids:
		_set_solid(g,i,false)
	s.slice_solids.clear()
	if s.slices:
		if falling and s.slices.visible:
			s.slices.set_instance_shader_parameter("outage",1.)
			s.fragments.append(s.slices)
		else:s.slices.queue_free()
		s.slices = null

func _collapse(g:Structure,pos:Vector3,force:float) -> void:
	g.lost = true
	_blackout(g,!g.shells.is_empty())
	havoc.emit(120.,pos)
	g.damaged = true
	_queue = _queue.filter(func(job): return job[0]!=g)
	for i in g.solids.size():
		_set_solid(g,i,false)
	if g.shells.is_empty():
		queue_sound("metal",pos.clamp(g.bounds.position,g.bounds.end),.45,.86)
		for p in g.pieces:
			p.remove()
		return
	if g.ground:
		_drop_level(g.ground)
		g.ground = null
	for s in g.shells:
		_close_shell(g,s,true)
		if s.occluder:
			s.occluder.visible = false
	# The shop windows burst. Walls and pillars stay and go down with the rest.
	for p in g.pieces:
		if p.glass and p.bounds.end.y < 4.9:
			p.remove()
	for it in g.items:
		kit.release(it,Vector3(rng.randf_range(-6,6),rng.randf_range(2,8),rng.randf_range(-6,6)))
	g.sink = 0.0
	_falling.append(g)
	var c := g.rect.get_center()
	var toward := Vector3(pos.x-c.x,0.,pos.z-c.y)
	if stage!=Vector3.INF:toward=Vector3(c.x-stage.x,0.,c.y-stage.z)
	g.lean = toward.normalized() if toward.length()>.1 else Vector3.ZERO
	var roof := GROUND
	for s in g.shells:
		if s.style!=3:
			roof=maxf(roof,s.crown.bounds.end.y if s.crown else s.box.end.y)
	g.rubble=Rubble.new()
	g.rubble.build(g,_fractured,_trim,g.lean,roof)
	add_child(g.rubble)
	queue_sound("creak",Vector3(c.x,minf(13.,g.bounds.end.y*.5),c.y),.95,.94)
	_mark(Vector3(c.x,0,c.y),minf(16.,g.rect.size.x*.54))
	_billow(g,0,1.)
	for k in 26:
		var at := Vector3(g.rect.position.x+rng.randf()*g.rect.size.x,rng.randf_range(1.,7.),g.rect.position.y+rng.randf()*g.rect.size.y)
		_add_chips(pos,at,g.shells[0].piece.tone,4,force,true)

# Pivot nearer the descending contact line as the lower floors crush.
# A tall roof then lands over its own wreckage instead of the next street.
func fall_transform(g:Structure,t:float) -> Transform3D:
	var drop := 6.5*t*t
	var center := g.rect.get_center()
	var c := Vector3(center.x,0.,center.y)
	var angle := minf(.13,t*t*.04)
	var tilt := Basis.IDENTITY if g.lean.is_zero_approx() else Basis(Vector3.UP.cross(g.lean),angle)
	var offset := g.lean*maxf(0.,drop-16.)*tan(angle)
	return Transform3D(tilt,c-tilt*c-Vector3.UP*drop-offset)

func _fall(g:Structure,dt:float) -> bool:
	g.sink += dt
	var t := g.sink
	var c := g.rubble.position
	var impact := g.rubble.impact
	var by := fall_transform(g,t)
	g.rubble.pose(t)
	# Cull only after the highest rotated corner is under the pavement.
	for s in g.shells:
		if s.piece.gone and s.fragments.is_empty():
			continue
		if (by*s.box).end.y<ROAD_Y:
			s.clear_fragments()
			s.piece.remove()
		else:
			s.move_wall(by)
	for p in g.pieces:
		if p.gone:continue
		if (by*p.bounds).end.y<ROAD_Y:
			p.remove()
		else:
			p.shift(by)
	# Start under the descending roof. The dust shader takes 6% of a
	# puff's lifetime to reach full opacity, before the roof disappears.
	var cover_time := maxf(0.01,impact-.34)
	if t>=cover_time and t-dt<cover_time:
		_cover_wreck(g)
	var last := t>=impact and t-dt<impact
	if last:
		queue_sound("masonry",c+Vector3.UP,.89,.71)
	if last or (t<impact and floori(t/.145)>floori((t-dt)/.145)):
		_billow(g,2 if last else 1,t/impact)
		for k in (9 if last else 1):
			var foot:Vector3=_kerb(g,rng.randf())[0]
			_add_chips(c,foot+Vector3.UP*rng.randf_range(.38,1.48),g.shells[0].piece.tone,3 if last else 5,13.,true)
	return t>=g.rubble.finish and (by*g.bounds).end.y<ROAD_Y

## A point on the foot of its walls, u of the way round, and the way out from there.
func _kerb(g:Structure,u:float) -> Array:
	var s := g.rect.size
	var c := g.rect.get_center()
	var d := fposmod(u,1.)*2.*(s.x+s.y)
	var out := Vector3.FORWARD
	for side in 4:
		var length := s.y if side%2 else s.x
		if d<=length:
			var along := out.cross(Vector3.UP)
			# near a corner the way out turns towards the diagonal, or the cloud parts there
			var f := (d/length-.5)*2.
			return [Vector3(c.x,0.,c.y)+out*(s.x if side%2 else s.y)*.5+along*(d-length*.5),(out+along*f*f*f*.9).normalized()]
		d -= length
		out = Vector3(-out.z,0.,out.x)
	return [Vector3(c.x,0.,c.y),out]

## Cover the footprint evenly. Keep this layer low as the outer plumes
## spread away, with fewer, wider puffs if several roofs land together.
func _cover_wreck(g:Structure) -> void:
	var span:=g.rect.size
	var spacing:float=[12.,10.,9.,8.5][kit.quality]*sqrt(maxf(1.,_falling.size()*.5))
	var nx:=clampi(ceili(span.x/spacing),2,4)
	var nz:=clampi(ceili(span.y/spacing),2,4)
	var cell:=span/Vector2(nx,nz)
	var width:=minf(34.,maxf(cell.x,cell.y)*2.65)
	for z in nz:
		for x in nx:
			var p:=g.rect.position+cell*Vector2(x+rng.randf_range(.4,.6),z+rng.randf_range(.4,.6))
			var at:=Vector3(p.x,rng.randf_range(3.5,4.7),p.y)
			var drift:=Vector3(rng.randf_range(-.95,.95),rng.randf_range(.8,2.6),rng.randf_range(-.95,.95))
			smoke.emit(at,drift,width*rng.randf_range(.96,1.1),rng.randf_range(3.9,5.1),DUST*rng.randf_range(.77,1.03),1.,true)

## The dust it stands in while it falls. It hides the line where the walls meet the street and the
## rubble growing behind it. step 0: the ground floor gives way, 1: storeys crush, 2: the roof is down.
func _billow(g:Structure,step:int,u:float) -> void:
	var round_it := 2.*(g.rect.size.x+g.rect.size.y)
	var top := g.bounds.end.y
	var size := clampf(5.5+top*.1,6.5,12.)
	var share := 1./maxf(1.,_falling.size()*.5) # a whole block coming down shares one supply
	var count := ceili(round_it/[4.6,14.,5.5][step]*share)
	var turn := rng.randf()
	for k in count:
		var at := _kerb(g,turn+(k+rng.randf_range(-.3,.3))/count)
		var foot : Vector3 = at[0]
		var out : Vector3 = at[1]
		var side := out.cross(Vector3.UP)*rng.randf_range(-3.,3.)
		var shade := rng.randf_range(.72,.98)
		match step:
			0:smoke.emit(foot+out*1.2+Vector3.UP*size*.2,out*rng.randf_range(6.,12.)+side+Vector3.UP,size*rng.randf_range(.8,1.1),rng.randf_range(2.6,3.8),DUST*shade,.9,false)
			1:
				# low skirt and, higher up, what the crushed storeys blow out through the windows
				var high := rng.randf()*minf(top*(1.-u*u)*.8,2.+top*.5*u) # the cloud climbs as the roof comes down
				shade *= 1.+.14*minf(1.,high/12.)
				smoke.emit(foot+out*1.4+Vector3.UP*(size*.25+high),out*rng.randf_range(5.,11.)+side+Vector3.UP*rng.randf_range(0.,3.),size*rng.randf_range(.9,1.3),rng.randf_range(3.4,5.),DUST*shade,.92,false)
			2:smoke.emit(foot-out*rng.randf_range(0.,2.)+Vector3.UP*size*.3,out*rng.randf_range(9.,20.)+side+Vector3.UP*rng.randf_range(0.,3.),size*rng.randf_range(1.1,1.5),rng.randf_range(3.4,5.2),DUST*shade,.9,false)
	if step==2: # and up through the middle, where the walls stood
		var inner := g.rect.grow(-1.)
		for k in ceili(clampf(inner.get_area()/145.,2.,6.)*share):
			var at := inner.position+inner.size*Vector2(rng.randf(),rng.randf())
			smoke.emit(Vector3(at.x,size*.3,at.y),Vector3(rng.randf_range(-3.,3.),rng.randf_range(4.,15.),rng.randf_range(-3.,3.)),size*rng.randf_range(1.2,1.6),rng.randf_range(3.6,5.6),DUST*rng.randf_range(.92,1.12),.85,false)

func damage(pos:Vector3,radius:float,force:float,spread_rooms:=false) -> void:
	if radius<=0.0 or force<=0.0:
		return
	_mark(pos,radius)
	kit.blast(pos,radius*1.12,force)
	if _fracture(pos,radius,force,false,spread_rooms):havoc.emit(minf(radius,14.)*1.2,pos)

## Called at the first solid contact of a swept flight step. Cut a local
## opening synchronously so the remaining motion can use it this frame.
## Debris follows the direction of travel rather than scattering symmetrically.
func flight_breach(at:Vector3,direction:Vector3,boosted:bool) -> bool:
	if at.y<.02 or direction.is_zero_approx():
		return false
	var axis := direction.normalized()
	var radius := 2.66 if boosted else 1.84
	var force := 32. if boosted else 20.
	var first := _scattered.size()
	if not _fracture(at,radius,force,true):
		return false
	havoc.emit(8.,at)
	_mark(at,radius)
	for i in range(first,_scattered.size()):
		_scattered[i].v += axis*rng.randf_range(.27,.52)*force
	# Do this after opening a storey. A previously sealed slice can now
	# contain a desk, shelf or divider right behind the broken window.
	for it in kit.near(at,radius+3.5):
		if it.gone or (it.link and it.link.free_fall):
			continue
		var box : AABB = kit.bounds_of(it)
		var d := _distance(box,at)
		if d>radius:
			continue
		var shove := (axis*force*.54 + (box.get_center()-at).limit_length(1.)*4. + Vector3.UP*3.5)*(1.-.5*d/radius)
		if it.loose:
			if it.age==0. and it.vel.length_squared()<1.:
				it.vel = shove
		else:
			kit.release(it,shove)
	return true

func _queue_room(g:Structure,s:Shell,k:int,tiles:Array=[]):
	# Keep the roof damage with a pending opening, never build it twice.
	# The array of lost tiles can belong to another live floor.
	for i in _queue.size():
		var job:Array=_queue[i]
		if job[1]!=s or job[2]!=k:continue
		if tiles.size():
			if job.size()==3:job.append(tiles.duplicate())
			else:job[3].append_array(tiles)
			if i>0:
				_queue.remove_at(i)
				_queue.push_front(job)
		return
	if tiles.is_empty():_queue.append([g,s,k])
	else:_queue.push_front([g,s,k,tiles.duplicate()])

func _fracture(pos:Vector3,radius:float,force:float,flight:bool,spread_rooms:=false) -> bool:
	var struck := false
	# A flight cut belongs to the object actually touched. An explosion
	# still reaches every structure within its full damage radius.
	for g : Structure in _lookup(pos,.45 if flight else radius):
		if g.lost:
			continue
		if g.shells.is_empty():
			for p in g.pieces:
				if _distance(p.bounds,pos)<=radius:
					struck = true
					for q in g.pieces:
						_add_chips(pos,q.xf.origin,q.tone,1,force)
					_collapse(g,pos,force)
					break
			continue
		struck = true
		var near := _distance(g.bounds,pos)
		var maximum := clampf(1.-near/radius,.12,1.0)
		var hit := Vector4(pos.x,pos.y,pos.z,radius)
		g.hits.append(hit)
		g.damaged = true
		# One pass can punch through dozens of slabs. A concentrated hole
		# costs less structural integrity than an explosion of equal force.
		g.strength += force*maximum*(.08 if flight else 1.)
		if g.strength > STURDY*(53.+g.bounds.size.y*.65+minf(g.rect.size.x,g.rect.size.y)*.47):
			_collapse(g,pos,force)
			continue
		var bits := 0
		var glass_count := 0
		for p in g.pieces:
			if p.gone or p.roof_cover:
				continue
			var d := _distance(p.bounds,pos)
			if d < radius*(1.5 if p.glass else .9):
				if p.glass:
					glass_count += 1
				p.remove()
				_set_solid(g,p.solid,false)
				if bits<16:
					bits += 1
					_add_chips(pos,p.xf.origin,Color(.5,.6,.6) if p.glass else p.tone,3 if p.glass else 2,force)
		if glass_count:
			queue_sound("glass",pos,minf(.85,.48+.06*glass_count))
		if flight and bits>0 and pos.y<GROUND:
			queue_sound("masonry",pos,.58,.94)
			dust.emit(pos,radius,5)
		if g.ground and pos.y-radius*1.7<GROUND:
			g.ground.strike(hit,true)
		for s in g.shells:
			if not _touches(s,pos,radius):
				continue
			if s.style==3:
				# Rooftop utility enclosures are solid caps, not storeys.
				if s.piece.gone:
					continue
				_disable_shell(s)
				_set_solid(g,s.solid,false)
				for part in s.trim:
					part.remove()
					_set_solid(g,part.solid,false)
			var point := pos.clamp(s.box.position,s.box.end)
			if s.crown and pos.y>s.box.end.y:
				point.y = minf(pos.y,s.crown.bounds.end.y)
			queue_sound("masonry",point,clampf(.26+force*.014,.32,.91),clampf(1.15-force*.009,.78,1.13))
			_add_chips(pos,point,s.piece.tone,mini(34,int(9+force)),force)
			dust.emit(point,clampf(radius*.7,1.5,9.),mini(12,3+int(radius)))
			if s.style==3:
				continue
			var reach := sqrt(maxf(.01,radius*radius-pow(pos.distance_to(point),2.)))
			var order := []
			# Unseal the struck wall immediately, but do not synchronously
			# construct a second furnished floor under every new hole.
			var prior_below:=_opening_below
			if spread_rooms and not flight:_opening_below=true
			for k in s.storeys():
				var y0 := s.box.position.y+k*STOREY
				var top := s.crown.bounds.end.y if s.crown and k==s.storeys()-1 else y0+STOREY
				if top>pos.y-reach*.92 and y0-.24<pos.y+reach*.92:
					if s.open.has(k):
						s.open[k].strike(hit,true)
					else:
						order.append([absf(y0+STOREY*.5-minf(pos.y,s.box.end.y)),k])
			order.sort()
			for i in order.size():
				# Keep the collision path open in this simulation step. Only
				# unfurnished neighbours share the city's per-frame room budget.
				var direct:bool=order[i][0]<=STOREY*.5+.26 and pos.distance_squared_to(point)<.36
				if flight or direct or (not spread_rooms and i<2):
					if spread_rooms:
						_opened_direct=true
						_direct_frame=Engine.get_process_frames()
					var level := open_storey(g,s,order[i][1])
					# New floors replay hits silently. Only the current breach should sound.
					if level and level.glass_hit == hit:
						queue_sound("glass",point,.54,.95)
				else:
					_queue_room(g,s,order[i][1])
			_opening_below=prior_below
	return struck

## Break the glass at this point and nothing else. True if there was any.
func smash(pos:Vector3,radius:float) -> bool:
	var broke := false
	for g : Structure in _lookup(pos,radius):
		if g.lost or g.shells.is_empty():
			continue
		var before := broke
		for p in g.pieces:
			if p.glass and not p.gone and p.solid>=0 and _distance(p.bounds,pos)<radius*.6:
				p.remove()
				_set_solid(g,p.solid,false)
				_add_chips(pos,p.xf.origin,Color(.6,.7,.72),9,8.)
				broke = true
		for s in g.shells:
			if s.style==3 or not _touches(s,pos,radius*.6):
				continue
			var k := clampi(floori((pos.y-s.box.position.y)/STOREY),0,s.storeys()-1)
			var level = open_storey(g,s,k)
			if level and level.strike(Vector4(pos.x,pos.y,pos.z,-radius*.6),true):
				broke = true
		if broke and not before:
			g.damaged = true
			g.hits.append(Vector4(pos.x,pos.y,pos.z,-radius*.6))
	if broke:
		queue_sound("glass",pos,.86,1.06)
	return broke

func repair(pos:Vector3,radius:float,selection=null) -> bool:
	var rebuilt := false
	var erased := false
	for i in range(_scars.size()-1,-1,-1):
		var st := _scars[i]
		if Vector3(st.x,0,st.y).distance_to(pos)<radius+st.z*.28:
			_scars.remove_at(i)
			erased = true
	if erased:
		_repaint()
	for it in kit.near(pos,radius):
		if (it.moved or it.shattered) and not it.owner:
			kit.mend(it)
	for g : Structure in (_lookup(pos,radius) if selection==null else selection):
		if not g.damaged:
			continue
		# never rebuild a wall through the player
		var me := AABB(_hero-Vector3(.4,-.1,.4),Vector3(.8,1.7,.8))
		var blocked := false
		for s in g.shells:
			if s.box.intersects(me):
				blocked = true
		for p in g.pieces:
			if (p.solid>=0 or g.shells.is_empty()) and p.gone and p.bounds.grow(.1).intersects(me):
				blocked = true
		if blocked:
			continue
		_queue = _queue.filter(func(job): return job[0]!=g)
		kit.drop(g.salvage)
		for it in g.salvage:
			it.owner = null
		g.salvage.clear()
		if g.ground:
			_drop_level(g.ground)
			g.ground = null
		for s in g.shells:
			_close_shell(g,s)
			s.piece.restore()
			if s.occluder:
				s.occluder.visible = true
		var spare := {}
		for s in g.shells:
			spare[s.solid] = true
		for p in g.pieces:
			p.restore()
			_set_solid(g,p.solid,true)
		for i in spare:
			_set_solid(g,i,true)
		if g.shells.is_empty():
			for i in g.solids.size():
				_set_solid(g,i,true)
		if g.rubble:
			g.rubble.visible=false
			g.rubble.queue_free()
			g.rubble = null
		kit.restore(g)
		g.hits.clear()
		g.lost = false
		_lot_power(g,true)
		g.damaged = false
		g.strength = 0.0
		g.sink = -1.0
		_falling.erase(g)
		rebuilt = true
	return rebuilt

# ---- running ----

func _watch(player:Vector3) -> void:
	# Furnish the nearest ground floor that needs it, one per visit, and clear the ones left behind.
	var best : Structure = null
	var live : float = LIVE_IN[kit.quality]
	var best_d := live
	var p := Vector2(player.x,player.z)
	for g in buildings:
		var d := p.distance_to(p.clamp(g.rect.position,g.rect.end))
		if g.ground:
			if d > live+LIVE_OUT or player.y > 95.:
				_drop_level(g.ground)
				g.ground = null
		elif d < best_d and not g.lost and player.y < 70.:
			best_d = d
			best = g
	if best:
		best.ground = Rooms.ground(self,best)
		for s in best.shells:
			if absf(s.box.position.y-GROUND)<.1 and s.open.has(0):
				best.ground.lose_ceiling(s.open[0].holes,false)
		opened.emit(best.ground)

# Only outdoor shards are independent of the physics space. Their owner
# and the array order stay fixed until the task has completed.
static func _outdoor_shards(chunks:Array[Chip],dt:float) -> void:
	for chunk in chunks:
		if not chunk.indoor and not chunk.returning:_advance_shard(chunk,dt)

static func _advance_shard(chunk:Chip,dt:float,city:Node3D=null) -> void:
	chunk.impact_speed=0.
	chunk.life-=dt
	if chunk.life<=0.:return
	if chunk.rest>.4:
		if not chunk.indoor:return
		# A second hit can remove a floor beneath a resting shard.
		chunk.rest-=dt
		if chunk.rest>.4:return
		chunk.rest=0.
	var prev_y:=chunk.p.y
	chunk.v.y-=18.*dt
	chunk.p+=chunk.v*dt
	var low:=street_y(chunk.p.x,chunk.p.z)+chunk.s.y*.4
	if chunk.indoor and chunk.v.y<0. and prev_y>.12:
		low=city.floor_at(Vector3(chunk.p.x,prev_y+.04,chunk.p.z))+chunk.s.y*.4
	if chunk.p.y<low:
		chunk.p.y=low
		chunk.impact_speed=-chunk.v.y
		chunk.v*=Vector3(.5,-.22,.5)
		if chunk.v.length()<1.2:
			chunk.rest=.74 if chunk.indoor else chunk.rest+dt*8.
	else:
		chunk.rot=chunk.rot*chunk.spin

func tick(dt:float,player:Vector3,defer_rooms:=false) -> void:
	_hero = player
	_sound_clock += dt
	prints.tick(dt)
	_patrol -= dt
	# Catch-up ticks share a rendered frame. Never let them multiply
	# interior construction after a charged hit or a chain explosion.
	var frame:=Engine.get_process_frames()
	var direct:=_opened_direct or frame==_direct_frame
	_opened_direct=false
	var watched:=false
	if _patrol<=0. and not direct:
		_patrol=.05
		var before:=Time.get_ticks_usec()
		_watch(player)
		watched=Time.get_ticks_usec()-before>1200
	if not defer_rooms and not direct and not watched and frame!=_indirect_frame and not _queue.is_empty():
		_indirect_frame=frame
		var job:Array=_queue.pop_front()
		_opening_below=true
		var level:=open_storey(job[0],job[1],job[2])
		_opening_below=false
		if job.size()>3 and level:level.lose_ceiling(job[3],true)
	for i in range(_falling.size()-1,-1,-1):
		if _fall(_falling[i],dt):
			_falling.remove_at(i)
	var shard_task:=-1
	if _scattered.size()>=192:
		shard_task=WorkerThreadPool.add_task(_outdoor_shards.bind(_scattered,dt),false,"Outdoor debris")
	kit.tick(dt)
	if not _scars.is_empty():
		_elapsed += dt
		_scorch_material.set_shader_parameter("clock_s",_elapsed)
		if _elapsed-_scars[0].w>SCAR_LIFE:
			_scars.pop_front()
			_repaint()
	if shard_task>=0:WorkerThreadPool.wait_for_task_completion(shard_task)
	# Keep removals and the order of impact sounds identical to the serial
	# path. Indoor floor queries share the city's main-thread ray caster.
	for index in range(_scattered.size()-1,-1,-1):
		var chunk:=_scattered[index]
		if chunk.returning:continue
		if chunk.indoor or shard_task<0:_advance_shard(chunk,dt,self)
		if chunk.life<=0.:
			_scattered[index]=_scattered.back()
			_scattered.pop_back()
			continue
		if chunk.impact_speed>6. and chunk.p.distance_squared_to(player)<48.*48.:
			queue_sound("debris",chunk.p,clampf(.13+chunk.impact_speed*.013,.21,.5),.85 if chunk.s.y>.3 else 1.12)
	_flush_sounds()

## A wall already on its way down when the scene starts can lean across
## the shot. Mask just the intersecting pieces for this picture. The next
## fall update restores their live transforms, without altering the fall.
func _screen_falls(eye:Vector3) -> void:
	var hidden:=Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO)
	for building in _falling:
		var by:=fall_transform(building,building.sink)
		if not kit.covers_subject(eye,by*building.bounds):continue
		for shell in building.shells:
			if not kit.covers_subject(eye,by*shell.box):continue
			shell.screened=true
			if shell.fragments.is_empty():
				if not shell.piece.gone:shell.piece.shift(hidden)
			else:
				for section in shell.fragments:section.visible=false
		for piece in building.pieces:
			if not piece.gone and kit.covers_subject(eye,by*piece.bounds):piece.shift(hidden)

func draw_debris() -> void:
	if kit._framed and not _falling.is_empty():_screen_falls(kit._last.origin)
	# Do not resubmit the hundreds of motionless fragments between explosions.
	# Undo/rewind and recycled slots still need their transform and tint refreshed.
	if _last_shards.size()!=_scattered.size():_last_shards.resize(_scattered.size())
	for i in _scattered.size():
		var chunk := _scattered[i]
		var still:bool=chunk.rest>.4 and !chunk.returning and chunk.life>.5
		if _last_shards[i]!=chunk:
			_last_shards[i]=chunk
			_shards.set_instance_color(i,chunk.tone*1.6)
		elif still and chunk.drawn_still:continue
		chunk.drawn_still=still
		_shards.set_instance_transform(i,Transform3D(chunk.rot.scaled_local(chunk.s*clampf(chunk.life*2.,.01,1.)),chunk.p))
	_shards.visible_instance_count = _scattered.size()

## The lift the player is standing in, if any.
func lift_at(pos:Vector3) -> Structure:
	for g : Structure in _nearby.get(Vector2i(floori(pos.x/CELL),floori(pos.z/CELL)),[]):
		if g.core!=Vector3.ZERO and not g.lost and Vector2(pos.x-g.core.x,pos.z-g.core.z).length() < 1.15:
			for stop in stops(g):
				if absf(pos.y-stop)<.35:
					return g
	return null

## How bright the room around this point is: 0 outdoors, 1 under office lighting.
func indoor_at(pos:Vector3) -> float:
	var g := building_at(pos.x,pos.z)
	if g == null:
		return 0.
	if pos.y < GROUND-.1:
		return .6 if _unit_at(g,pos).get("type","") in ["bar","restaurant"] else 1.
	for s in g.shells:
		if s.box.has_point(pos+Vector3.UP*.2):
			return .9 if s.open.has(floori((pos.y+.2-s.box.position.y)/STOREY)) else 0.
	return 0.

## Storeys the lift serves, as heights: street, second, a few on the way, top.
func stops(g:Structure) -> Array:
	var out := [0.0]
	for s in g.shells:
		if s.style==3 or not _covers(s,g.core):
			continue
		var n := s.storeys()
		for k in n:
			if k==0 or k==n-1 or k%5==2:
				out.append(s.box.position.y+k*STOREY)
	return out

func _covers(s:Shell,p:Vector3) -> bool:
	return p.x-s.box.position.x>2.3 and s.box.end.x-p.x>2.3 and p.z-s.box.position.z>2.3 and s.box.end.z-p.z>2.3

func ride(g:Structure,y:float) -> void:
	if y < 1.:
		return
	for s in g.shells:
		if s.style!=3 and y>s.box.position.y-.1 and y<s.box.end.y-.1:
			open_storey(g,s,roundi((y-s.box.position.y)/STOREY))
			return

# Detach the live facade and turn off the same solids used by normal demolition.
# Suppress per-floor simulations when the entire district is inside the blast.
func uproot(g:Structure,keep_mesh:=true):
	if g.lost:return
	g.lost=true
	_blackout(g,keep_mesh)
	g.damaged=true
	for i in g.solids.size():_set_solid(g,i,false)
	if g.ground:
		_drop_level(g.ground)
		g.ground=null
	for shell in g.shells:
		_close_shell(g,shell)
		if shell.occluder:shell.occluder.visible=false
	kit.drop(g.items)
	kit.drop(g.salvage)

func carry_structure(g:Structure,by:Transform3D):
	for shell in g.shells:
		if !shell.piece.gone:shell.piece.shift(by)
	for piece in g.pieces:
		if !piece.gone:piece.shift(by)

## What stands between the houses goes too: trees, lamps, benches, signals. The ground is left black.
## This only lists them. Taking all away in one frame held up the picture, so burn_on does it bit by bit.
func burn_down():
	burnt = true
	RenderingServer.global_shader_parameter_set("ashes",1.)
	for cell in kit._grid.values():
		for it in cell:
			# what houses still standing own goes with them; what fell out of others would stay behind
			if (not it.owner or it.owner.get("lost")!=false) and HOME.has_point(Vector2(it.xf.origin.x,it.xf.origin.z)):burning.append(it)
	var houses := {}
	for g in buildings:houses[g] = true
	for g in _all:
		var c:Vector3 = g.bounds.get_center()
		if not g.lost and not houses.has(g) and HOME.has_point(Vector2(c.x,c.z)):burning.append(g)

func burn_on(count:int):
	var bare := []
	for i in mini(count,burning.size()):
		var next = burning.pop_back()
		if next is Structure:level_structure(next)
		else:bare.append(next)
	if bare:kit.drop(bare)

func level_structure(g:Structure):
	if g.sink>=0.:
		_falling.erase(g)
		g.sink=-1.
		if g.rubble:
			g.rubble.queue_free()
			g.rubble=null
	uproot(g,false)
	for shell in g.shells:
		shell.clear_fragments()
		shell.piece.remove(true)
	for piece in g.pieces:piece.remove(true)
