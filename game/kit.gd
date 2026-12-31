extends Node3D
## Every loose object in the city: furniture, street fittings, trees. Items live in a coarse
## grid; only those near and in front of the camera are written to the instance buffers, so the
## draw cost follows what is visible rather than what exists.

class Item:
	var kind : int
	var xf : Transform3D
	var home : Transform3D
	var tint : Color
	var owner : Object
	var cell : Vector2i
	var gone := false
	var loose := false
	var sinking := false
	var water_drift
	var carried := false
	var past : Transform3D # where it was one update ago, while loose or carried
	var moved := false
	var vel : Vector3
	var spin : Vector3
	var age := 0.0
	var solid := -1        # index of its collision shape in the owner's body
	var link : Object      # the population unit currently standing in for it
	var shattered := false
	var watched := false
	var batch := 0         # where it was drawn last, so a tumbling item can be moved without redoing the lists
	var slot := -1
	var fade := 0.0        # 1 when a tree stands in front of the lens

const LIB := preload("res://assets/props.res")
const CELL := 24.0
const LOOSE_MAX := 110
# name: near-mesh distance, vanishing distance. Unlisted items use FURNITURE.
const FURNITURE := [13.0, 46.0]
const REACH := {lamp=[34.,230.],maple=[42.,170.],oak=[46.,170.],bench=[22.,95.],bin=[18.,75.],hydrant=[18.,75.],stop=[26.,110.],street=[26.,110.],dumpster=[22.,100.],hotdog=[20.,110.],terrace=[14.,80.],planter=[18.,80.],ubox=[20.,85.],jersey=[24.,100.],barrier=[22.,85.],fence=[20.,85.],cone=[16.,70.],recycle=[18.,75.],can=[18.,75.],cans=[18.,75.],crate=[18.,75.],carton=[14.,55.],ac1=[30.,150.],ac2=[30.,150.],ac3=[30.,150.],ac4=[24.,110.],ac5=[20.,90.],
	books=[6.,22.],files=[6.,22.],pot=[7.,24.],till=[8.,30.],lampd=[7.,26.],monitor=[10.,34.],printer=[8.,30.],wet=[8.,34.]}
const TREE_END := [460.,620.,900.,900.] # by quality
# quarter turns that make every seat face +Z
const TURN := {chair=1.82,dchair=.785,ochair=PI*.5}

# This worker only reads the city's stable prop records. Scene nodes and
# MultiMesh uploads stay on the main thread after the visibility pass.
class Visibility:
	var _grid:Dictionary
	var _woods:Array[Item]
	var _occupied:Dictionary
	var _tree:PackedByteArray
	var _reach:Array
	var _seen:Array
	var heights:=PackedFloat32Array()
	var bounds:Array[AABB]=[]
	var head:=Vector3.INF
	var centre:=Vector3.INF

	# Protect both the eyes and the centre of the shot. Leave objects
	# elsewhere in the frame, including the street behind the subject.
	func covers(eye:Vector3,box:AABB) -> bool:
		var margin:=box.grow(.3)
		return margin.has_point(eye) or margin.intersects_segment(eye,head) or margin.intersects_segment(eye,centre)

	func _crowding(it:Item,eye:Vector3,ahead:Vector3,depth:float) -> float:
		if eye.distance_squared_to(it.xf.origin) > 900.:
			return 0.
		var top : Vector3 = it.xf*(Vector3.UP*heights[it.kind]*.8)
		var pair := Geometry3D.get_closest_points_between_segments(it.xf.origin,top,eye,eye+ahead*depth)
		var crown := it.xf.basis.y.length()*.3
		return 1.-smoothstep(crown+.6,crown+2.6,pair[0].distance_to(pair[1]))

	func collect(view:Transform3D,cone:float,quality:int,filming:bool,subject:float,framed:bool) -> void:
		for list in _seen:
			list.clear()
		var eye := view.origin
		var ahead := -view.basis.z
		var flat := Vector2(ahead.x,ahead.z)
		var steep := flat.length() < .35
		flat = flat.normalized()
		var scale_by : float = [.62,.8,1.,1.15][quality]
		var q := scale_by*scale_by
		var reach := 112.0*scale_by
		var home := Vector2i(floori(eye.x/CELL),floori(eye.z/CELL))
		var span := ceili(reach/CELL)
		for x in range(home.x-span,home.x+span+1):
			for z in range(home.y-span,home.y+span+1):
				if not _grid.has(Vector2i(x,z)):
					continue
				var mid := Vector2((x+.5)*CELL-eye.x,(z+.5)*CELL-eye.z)
				var far := mid.length()
				if far > reach+17.0:
					continue
				if far > 36.0 and not steep and mid.dot(flat) < far*cone-17.0:
					continue
				for it : Item in _grid[Vector2i(x,z)]:
					if it.gone or _tree[it.kind]==1 or _occupied.has(it):
						continue
					var to := it.xf.origin-eye
					var d := to.length_squared()
					var r : Array = _reach[it.kind]
					if d > r[1]*q:
						continue
					if d > 60.0 and to.dot(ahead) < sqrt(d)*cone:
						continue
					if framed and d<900. and covers(eye,it.xf*bounds[it.kind]):continue
					_seen[it.kind*3+(0 if d < r[0]*q else 1)].append(it)
		# The seated people have a longer draw range than small furniture. Keep
		# their support visible at low LOD past the normal furniture cutoff.
		for it : Item in _occupied:
			if it.gone or it.moved:
				continue
			var d := it.xf.origin.distance_squared_to(eye)
			if framed and d<900. and covers(eye,it.xf*bounds[it.kind]):continue
			if d < 192.*192.:
				_seen[it.kind*3+(0 if d < _reach[it.kind][0]*q else 1)].append(it)
		for it in _woods:
			it.fade = _crowding(it,eye,ahead,7.) if filming else .86*_crowding(it,eye,ahead,subject)
			if it.gone:
				continue
			var to := it.xf.origin+Vector3.UP*3.-eye
			var d := to.length_squared()
			if not framed and d > TREE_END[quality]*TREE_END[quality]:
				continue
			# trees just behind the lens still throw shadows into view
			if d > 900.0 and to.dot(ahead) < sqrt(d)*cone:
				continue
			var r : Array = _reach[it.kind]
			_seen[it.kind*3+(0 if d < r[0]*q else (1 if d < r[1]*q else 2))].append(it)

var _visibility:=Visibility.new()
var names := {}
var city : Node3D
var quality := 2
var loose : Array[Item] = []
signal relinquish(actor:Object)
signal hurl(actor:Object,push:Vector3)
signal reset_link(actor:Object,item:Object)
var _resting : Array[Item] = []
var _check_at := 0
var _check_delay := 0.
var _meshes := []       # kind -> [near, far, card]
var _reach := []        # kind -> [near², end²]
var _tree : PackedByteArray
var _contact : PackedStringArray
var _grid := {}
var walkspace := preload("res://walkspace.gd").new()
var _woods : Array[Item] = []
var _occupied := {}     # occupied terrace sets can support two separate people
var liftable := []
var _slots := []        # kind*3+lod -> MultiMeshInstance3D
var _seen := []
var _solid : ShaderMaterial
var _beams := MultiMeshInstance3D.new()
var _bulbs : Array[SpotLight3D] = []
var _dusk := 0.0
var _leafy : ShaderMaterial
var _clock := 0.0
var _last := Transform3D()
var _dirty := true
var _lamp_dirty:=false
var _seat_dirty := false
var filming := false     # a cutscene is on: trees that crowd the lens vanish. In play a trace of them stays
var _framed := false
var strained := false # the machine is falling behind: changes wait for the regular refresh
var subject := 4.5       # metres from the lens to the hero
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 5
	_solid = ShaderMaterial.new()
	_solid.shader = preload("res://shaders/kit.gdshader")
	_solid.set_shader_parameter("kit",preload("res://assets/kit.res"))
	_leafy = ShaderMaterial.new()
	_leafy.shader = preload("res://shaders/leaf.gdshader")
	_beams.multimesh = MultiMesh.new()
	_beams.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_beams.multimesh.mesh = _beam_mesh()
	_beams.multimesh.instance_count = 200
	_beams.material_override = ShaderMaterial.new()
	_beams.material_override.shader = preload("res://shaders/beam.gdshader")
	_beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beams.custom_aabb = AABB(Vector3(-900,-60,-900),Vector3(2500,420,1800))
	add_child(_beams)
	# the nearest lamps really shine on people and cars; the ground (layer 20) has its pools painted by its shader
	for i in 8:
		var bulb := SpotLight3D.new()
		bulb.rotation.x = -PI*.5
		bulb.spot_range = 8.5
		bulb.spot_angle = 64.0
		bulb.spot_attenuation = .7
		bulb.spot_angle_attenuation = .6
		bulb.light_color = Color(1.0,.78,.5)
		bulb.light_cull_mask = 0xFFFFF&~(1<<19)
		bulb.light_volumetric_fog_energy = 0.0
		bulb.visible = false
		add_child(bulb)
		_bulbs.append(bulb)
	_leafy.set_shader_parameter("leaf",preload("res://assets/leaf.res"))
	_leafy.set_shader_parameter("spray",preload("res://assets/spray.res"))
	for id in LIB.get_item_list():
		var parts : PackedStringArray = LIB.get_item_name(id).rsplit("_",true,1)
		if not names.has(parts[0]):
			names[parts[0]] = _meshes.size()
			_meshes.append([null,null,null])
			var r : Array = REACH.get(parts[0],FURNITURE)
			_reach.append([r[0]*r[0],r[1]*r[1]])
			_tree.append(1 if parts[0] in ["maple","oak"] else (2 if parts[0] in ["plant","pot"] else 0))
			match parts[0]:
				"tv","monitor","pot","plant": _contact.append("glass")
				"sofa","sofa3","armchair","recliner","gbed","bed","clothes","balls","books","files","goods","carton": _contact.append("cloth")
				"jersey","planter": _contact.append("masonry")
				"bench","crate","maple","oak","bookcase","chair","dchair","dchair2","desk","drawer","dtable","mcoffee","night","shelf","stool","wshelf","wtable","cask": _contact.append("wood")
				_: _contact.append("metal")
		_meshes[names[parts[0]]][int(parts[1])] = LIB.get_item_mesh(id)
	# Far trees are the near ones with fewer, larger sprays of leaves: same outline, same light, no swap to see.
	for what in ["maple","oak"]:
		var set_ : Array = _meshes[names[what]]
		set_[0] = _thin(set_[0],1.,1.,.0)
		set_[1] = _thin(set_[0],.42,1.42,.0)
		set_[2] = _thin(set_[0],.26,1.8,.0008)
	for what in names:
		liftable.append(what in preload("res://population.gd").LIFTABLE)
	_slots.resize(_meshes.size()*3)
	for i in _slots.size():
		_seen.append([])
	_visibility._grid=_grid
	_visibility._woods=_woods
	_visibility._occupied=_occupied
	_visibility._tree=_tree
	_visibility._reach=_reach
	_visibility._seen=_seen
	for meshes in _meshes:_visibility.bounds.append(meshes[0].get_aabb())
	_visibility.heights.resize(_meshes.size())
	for kind in [names.maple,names.oak]:
		_visibility.heights[kind]=_meshes[kind][0].get_aabb().size.y

func set_dusk(v:float) -> void:
	_beams.material_override.set_shader_parameter("dusk",v)
	_dirty = _dirty or v != _dusk
	_dusk = v
	_solid.set_shader_parameter("dusk",v)
	_leafy.set_shader_parameter("dusk",v)

func size_of(what:String) -> Vector3:
	return _meshes[names[what]][0].get_aabb().size

## Keeps a share of the leaf cards, each grown to fill the gaps, and drops bark smaller than twig.
static func _thin(mesh:Mesh,share:float,grow:float,twig:float) -> ArrayMesh:
	var a := mesh.surface_get_arrays(0)
	var v : PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var part : PackedByteArray = a[Mesh.ARRAY_CUSTOM0] # four half floats each
	var index : PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var stride := part.size()/v.size()
	# corners that share a triangle belong to one card
	var head := PackedInt32Array(range(v.size()))
	var find := func(i:int) -> int:
		while head[i] != i:
			head[i] = head[head[i]]
			i = head[i]
		return i
	for t in range(0,index.size(),3):
		for k in 2:
			head[find.call(index[t+k+1])] = find.call(index[t])
	var cards := {}
	var kept := PackedInt32Array()
	for t in range(0,index.size(),3):
		if part.decode_half(index[t]*stride+4) > 1.5:
			var card : int = find.call(index[t])
			if not cards.has(card):
				cards[card] = PackedInt32Array()
			cards[card].append_array(index.slice(t,t+3))
		elif (v[index[t+1]]-v[index[t]]).cross(v[index[t+2]]-v[index[t]]).length() >= twig:
			kept.append_array(index.slice(t,t+3))
	var due := 0.
	if share == 1.: # the full tree
		var turn := 0
		var met := {}
		var lone := []
		var middle := {}
		for card in cards.keys():
			var own := {}
			var mid := Vector3.ZERO
			for i in cards[card]:
				own[i] = true
			for i in own:
				mid += v[i]/own.size()
				part.encode_half(i*stride+2,turn%4) # one of the four painted sprays
			turn += 1
			middle[card] = mid
			# The model has every card twice in one place. The second one goes across the first: depth from any side.
			var spot := mid.snappedf(.002)
			if met.has(spot):
				var axis := (v[own.keys()[1]]-v[own.keys()[0]]).normalized()
				for i in own:
					v[i] = mid+(v[i]-mid).rotated(axis,1.3+.5*fposmod(turn*.37,1.))
			met[spot] = card
		# a lone sprig above the crown would hang in the air
		for spot in met:
			if spot.y > .9 and met.keys().all(func(o):return o.distance_to(spot) < .02 or o.distance_to(spot) > .07):
				lone.append(spot)
		for card in middle:
			if lone.any(func(o):return o.distance_to(middle[card]) < .004):
				cards.erase(card)
		a[Mesh.ARRAY_CUSTOM0] = part
	for card in cards:
		due += share
		if due < 1.:
			continue
		due -= 1.
		var mid := Vector3.ZERO
		var corners := {}
		for i in cards[card]:
			corners[i] = true
		for i in corners:
			mid += v[i]/corners.size()
		for i in corners:
			v[i] = mid+(v[i]-mid)*grow
		kept.append_array(cards[card])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = kept
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},mesh.surface_get_format(0)&~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return out

func place(what:String,pos:Vector3,yaw:float=0.0,tint:=Color(1,1,1,0),scale_by:=1.0,owner:Object=null) -> Item:
	var it := Item.new()
	it.kind = names[what]
	# a hair above the floor: a base lying exactly on it flickers
	it.xf = Transform3D(Basis(Vector3.UP,yaw+TURN.get(what,0.0)).scaled(Vector3.ONE*scale_by),pos+Vector3.UP*.012)
	it.home = it.xf
	if what=="lamp":city.lamp_power(it.home.origin,true)
	it.tint = tint
	it.owner = owner
	it.age = rng.randf()
	if _tree[it.kind] == 1:
		_woods.append(it)
	_file(it)
	_dirty = true
	return it

func _file(it:Item) -> void:
	it.cell = Vector2i(floori(it.xf.origin.x/CELL),floori(it.xf.origin.z/CELL))
	if not _grid.has(it.cell):
		_grid[it.cell] = []
	_grid[it.cell].append(it)
	walkspace.item(it,self)

func drop(items:Array) -> void:
	for it : Item in items:
		if it.kind==names.lamp:_lamp(it,false)
		if it.link:
			relinquish.emit(it.link)
		walkspace.forget(it)
		_occupied.erase(it)
		if _grid.has(it.cell):
			_grid[it.cell].erase(it)
		it.gone = true
		it.loose = false
	_dirty = true

func seat_use(it:Item,change:int) -> void:
	var users := int(_occupied.get(it,0))+change
	if users<=0:
		_occupied.erase(it)
	else:
		# A just-furnished shop can put its people on screen before the
		# next furniture refresh. Upload the seats in that same picture.
		if not _occupied.has(it):_seat_dirty=true
		_occupied[it]=users
	_dirty = true

func near(pos:Vector3,radius:float) -> Array[Item]:
	var out : Array[Item] = []
	for x in range(floori((pos.x-radius)/CELL),floori((pos.x+radius)/CELL)+1):
		for z in range(floori((pos.z-radius)/CELL),floori((pos.z+radius)/CELL)+1):
			for it : Item in _grid.get(Vector2i(x,z),[]):
				if it.xf.origin.distance_to(pos) < radius:
					out.append(it)
	return out

## Knock everything inside the sphere loose. Whole models tumble away instead of vanishing.
func blast(pos:Vector3,radius:float,force:float) -> int:
	var n := 0
	for it in near(pos+Vector3.UP*.6,radius):
		# linked items are thrown by the population, which tracks their hits
		if it.gone or it.link:
			continue
		var tree := _tree[it.kind] == 1
		if tree and (force < 12. or it.xf.origin.distance_to(pos) > radius*.7):
			continue
		var away := it.xf.origin+Vector3.UP*.5-pos
		var k := clampf(1.15-away.length()/maxf(radius,.1),.15,1.0)
		fling(it,away.normalized()*clampf(force*.42,3.,17.)*k*(.3 if tree else 1.)+Vector3.UP*rng.randf_range(2.,6.5)*(.35 if tree else 1.)*k)
		n += 1
	return n

## Every tree within reach comes out of the ground and goes over, away from the blast.
func fell(pos:Vector3,reach:float,force:float) -> void:
	for it in _woods:
		if it.gone or it.loose or it.xf.origin.distance_to(pos) > reach or it.xf.basis.y.normalized().y < .4:
			continue
		var away := (it.xf.origin-pos)*Vector3(1,0,1)
		var near := 1.-.6*away.length()/reach
		var push := (away.normalized() if away.length() > .1 else Vector3.RIGHT)*force*.42*near+Vector3.UP*(4.+force*.16*near)
		if it.link:
			hurl.emit(it.link,push)
		else:
			fling(it,push)

# Hand a static prop back to the lightweight integrator without fighting a
# throw or a telekinetic hold already in progress in Population.
func release(it:Item,vel:=Vector3.DOWN*.35) -> void:
	if it.gone or it.loose or (it.link and it.link.free_fall):
		return
	if it.link:
		relinquish.emit(it.link)
	fling(it,vel)

func _upright(it:Item) -> bool:
	return it.xf.basis.y.normalized().y > .16

func _lamp(it:Item,on:bool):
	city.lamp_power(it.home.origin,on)
	_lamp_dirty=true

func fling(it:Item,vel:Vector3) -> void:
	if it.sinking:return
	walkspace.forget(it)
	it.vel = vel
	it.spin = Vector3(rng.randf_range(-1,1),rng.randf_range(-.5,.5),rng.randf_range(-1,1))*(.9 if _tree[it.kind]==1 else clampf(vel.length()*.55,.8,7.))
	if _tree[it.kind]==1 and _upright(it):
		var way := Vector3(vel.x,0,vel.z)
		it.spin = Vector3.UP.cross(way.normalized() if way.length() > .2 else Vector3.RIGHT.rotated(Vector3.UP,it.age*TAU))*1.2
	it.age = 0.0
	var mounted := not it.moved
	if mounted and it.kind==names.lamp:_lamp(it,false)
	it.moved = true
	if it.solid >= 0 and it.owner:
		it.owner.soften(it.solid)
	if not it.loose:
		it.loose = true
		it.past = it.xf
		loose.append(it)
		_dirty = true
	if loose.size() > LOOSE_MAX:
		# Retire the oldest tumble as fragments. Never freeze the model
		# in mid-air just because the active physics budget was reached.
		# A tree still going over is the last thing that may vanish.
		var first := 0
		while first < loose.size()-1 and _tree[loose[first].kind]==1 and loose[first].age < 6.:
			first += 1
		var old : Item = loose.pop_at(first)
		if old.loose and not old.gone:
			old.loose = false
			old.gone = true
			city._add_chips(old.xf.origin,old.xf.origin,old.tint,3,4.)
	if mounted and it.owner and it.owner.has_method("unseat_contents"):
		it.owner.unseat_contents(it)

## Take it off its mounting: it no longer blocks the way or belongs to the scenery.
func pry(it:Item) -> void:
	walkspace.forget(it)
	var mounted := not it.moved
	if mounted and it.kind==names.lamp:_lamp(it,false)
	it.moved = true
	it.loose = false
	if it.solid >= 0 and it.owner:
		it.owner.soften(it.solid)
	if mounted and it.owner and it.owner.has_method("unseat_contents"):
		it.owner.unseat_contents(it)
	_dirty = true

func refile(it:Item) -> void:
	_dirty = true
	if Vector2i(floori(it.xf.origin.x/CELL),floori(it.xf.origin.z/CELL)) != it.cell:
		_grid[it.cell].erase(it)
		_file(it)
	else:
		walkspace.item(it,self)

func shape_of(it:Item) -> Vector3:
	return _meshes[it.kind][0].get_aabb().size*it.xf.basis.get_scale()

func bounds_of(it:Item) -> AABB:
	return it.xf*local_bounds(it)

func local_bounds(it:Item) -> AABB:
	return _meshes[it.kind][0].get_aabb()

# Keep yaw and scale. Rotate the closest local face onto the ground so a
# hollow chair or a table never balances on an empty corner of its box.
func stable_basis(rot:Basis,weight:float=1.) -> Basis:
	var axes := rot.orthonormalized()
	var up := axes.transposed()*Vector3.UP
	var normal := axes[up.abs().max_axis_index()]
	if normal.y<0.:
		normal = -normal
	var correction := Quaternion(normal,Vector3.UP)
	if weight<1. and normal.y<.99975:
		correction = Quaternion.IDENTITY.slerp(correction,weight)
	return Basis(correction)*rot

func contact(it:Item,point:Vector3,gain:float) -> void:
	var key := _contact[it.kind]
	var pitch := .74 if _tree[it.kind]==1 else 1.
	city.queue_sound(key,point,gain,pitch)

func mend(it:Item) -> void:
	_grid[it.cell].erase(it)
	# A repair above a gap can immediately wake the same item again.
	# Remove its old entry before re-testing support.
	if it.loose:
		loose.erase(it)
	it.xf = it.home
	it.moved = false
	it.loose = false
	it.sinking = false
	it.water_drift = null
	it.gone = false
	it.shattered = false
	if it.owner and it.owner.has_method("restore_mount") and not it.owner.restore_mount(it):
		it.moved = true
		watch_rest(it)
	elif it.owner and "lost" in it.owner and it.owner.lost:
		it.moved = true
		watch_rest(it)
	if it.link:
		reset_link.emit(it.link,it)
	if it.kind==names.lamp:_lamp(it,!it.moved)
	_file(it)
	_dirty = true

func restore(owner:Object) -> void:
	for it : Item in owner.items:
		if it.moved or it.gone:
			mend(it)
	loose = loose.filter(func(i):return i.loose)
	_dirty = true

# Keep a bounded, round-robin check on pieces which landed on another
# storey, a table or even a different building. Their owner is no longer
# a reliable way to find the surface that is carrying them.
func watch_rest(it:Item) -> void:
	if not it.watched and it.xf.origin.y>.12:
		it.watched = true
		_resting.append(it)

func _check_rest(dt:float) -> void:
	_check_delay -= dt
	if _check_delay>0. or _resting.is_empty():
		return
	_check_delay = .04
	for i in mini(24,_resting.size()):
		if _check_at>=_resting.size():
			_check_at = 0
		if _resting.is_empty():
			break
		var it := _resting[_check_at]
		if it.moved and not it.gone and not it.loose and not (it.link and it.link.free_fall):
			var bounds := bounds_of(it)
			var foot := bounds.get_center()
			foot.y = bounds.position.y
			if foot.y>.10:
				if city.floor_at(foot+Vector3.UP*.08)>=foot.y-.09:
					_check_at += 1
					continue
				release(it)
		it.watched = false
		_resting[_check_at] = _resting.back()
		_resting.pop_back()

func tick(dt:float) -> void:
	_clock += dt
	_check_rest(dt)
	for i in range(loose.size()-1,-1,-1):
		var it := loose[i]
		if it.gone or not it.loose:
			loose.remove_at(i)
			continue
		it.age += dt
		if it.sinking:
			if not it.water_drift.settled:
				var box:=bounds_of(it)
				var base:=box.get_center()
				base.y=box.position.y
				it.vel=it.water_drift.step(base,box.size.y,it.vel,dt)
				it.vel=it.water_drift.constrain(city,it.xf,local_bounds(it),it.vel,dt)
				it.xf.origin+=it.vel*dt
				if it.water_drift.settled:it.vel=Vector3.ZERO
			if city.out_of_sight_underwater(bounds_of(it)):
				drop([it])
				loose.remove_at(i)
			continue
		it.vel.y = maxf(-65.,it.vel.y-19.0*dt)
		var mesh_box : AABB = _meshes[it.kind][0].get_aabb()
		var bounds := bounds_of(it)
		var step := it.vel*dt
		# Sweep the centre for walls/ceilings. Sweep the lower face separately
		# so tumbling does not drive a chair through the next intact slab.
		if step.y>0. or step.x*step.x+step.z*step.z>.000025:
			var mid := bounds.get_center()
			var hit : Dictionary = city._ray(mid,mid+step)
			if hit and hit.normal.y<.6:
				step = hit.position-mid+hit.normal*.02
				it.vel = it.vel.bounce(hit.normal)*.42
				it.spin *= .65
		var o := it.xf.origin+step
		# a tree that has started to go goes all the way over
		var felling := _tree[it.kind]==1 and _upright(it) and it.age < 5.
		if felling:
			it.spin = (it.spin*Vector3(1,0,1)).normalized()*minf(2.9,it.spin.length()+dt*2.2)
		var turn := it.spin.length()
		if turn > .01:
			it.xf.basis = Basis(it.spin/turn,turn*dt)*it.xf.basis
		var projected := Transform3D(it.xf.basis,o)*mesh_box
		if projected.position.y<=city.SEA:
			var from := bounds.get_center()
			from.y = bounds.position.y
			var foot := projected.get_center()
			foot.y = projected.position.y
			if city.enter_water(from,foot,clampf(.4+projected.size.length()*.13,.45,1.6),true):
				it.xf.origin = o
				it.water_drift=city.shore_drift(foot,projected.size.y)
				it.xf.origin.y+=maxf(0.,city.SEA-.16-foot.y)
				it.vel *= Vector3(.18,1.,.18)
				it.sinking = true
				continue
		var bottom := projected.position.y-o.y
		var rest := false
		if it.vel.y <= 0. or o.y+bottom<bounds.position.y:
			var foot := projected.get_center()
			foot.y = bounds.position.y+.085
			var floor_y : float = city.floor_at(foot)
			if o.y+bottom < floor_y+.012:
				o.y = floor_y+.012-bottom
				if it.vel.y < -4.5:
					contact(it,o,clampf(-it.vel.y*.04,.2,.53))
				if not felling and (it.vel.length() < 2.2 or it.age > 6.0):
					var before := it.xf.basis
					it.xf.basis = stable_basis(before,minf(1.,dt*19.))
					var up := it.xf.basis.orthonormalized().transposed()*Vector3.UP
					rest = up.abs()[up.abs().max_axis_index()]>.999999
					o.y = floor_y+.012-(Transform3D(it.xf.basis,Vector3.ZERO)*mesh_box).position.y
					it.spin = Vector3.ZERO
				it.vel = Vector3(it.vel.x*.55,absf(it.vel.y)*.28,it.vel.z*.55)
				if not felling:
					it.spin *= .5
		it.xf.origin = o
		if rest:
			it.loose = false
			loose.remove_at(i)
			it.vel = Vector3.ZERO
			refile(it)
			watch_rest(it)

# Lit bulb and cone of light, in the lamp's own space so both leave with it.
func _beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0,3.1,.4)
	for i in 14:
		var a := Vector3(cos(i*TAU/14.),0,sin(i*TAU/14.))
		var b := Vector3(cos((i+1)*TAU/14.),0,sin((i+1)*TAU/14.))
		for v in [[a*.1,a,1.],[b*.1,b,1.],[a*1.45,a,0.],[b*.1,b,1.],[b*1.45,b,0.],[a*1.45,a,0.]]:
			st.set_normal(v[1])
			st.set_color(Color(0,0,0,v[2]))
			st.add_vertex(top+v[0]-Vector3.UP*(3.05 if v[2]==0. else 0.))
		for v in [[a*.09,b*.09],[a*.075-Vector3.UP*.09,b*.075-Vector3.UP*.09]]: # the glass hangs out of the shade, so it is seen from the side too
			var low:Vector3=Vector3.UP*(-.09 if v[0].y==0. else -.13)
			for p in [v[0],v[1],a*(.075 if v[0].y==0. else .0)+low,v[1],b*(.075 if v[0].y==0. else .0)+low,a*(.075 if v[0].y==0. else .0)+low]:
				st.set_normal(a)
				st.set_color(Color(1,0,0,1))
				st.add_vertex(top+p)
		for v in [Vector3.ZERO,a*.12,b*.12]:
			st.set_normal(Vector3.DOWN)
			st.set_color(Color(1,0,0,1))
			st.add_vertex(top+v)
	return st.commit()

func _mesh_slot(at:int) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var kind := at/3
	var lod := at%3
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = true
	node.multimesh.mesh = _meshes[kind][lod]
	node.multimesh.instance_count = 16
	node.custom_aabb = AABB(Vector3(-900,-60,-900),Vector3(2500,420,1800))
	node.material_override = _solid if _tree[kind]==0 else _leafy
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 or (_tree[kind]==1 and lod==1) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_slots[at] = node
	return node

# How much of a tree has to go so that it does not hang in front of the lens.
func _crowding(it:Item,eye:Vector3,ahead:Vector3,depth:float) -> float:
	return _visibility._crowding(it,eye,ahead,depth)

# A tree's colour has an alpha of 1. What lies between that and 4 tells the leaf shader how much is gone.
func _faded(it:Item) -> Color:
	return Color(it.tint,1.+2.9*it.fade)

## Rewrites the instance buffers. Skipped while the view is still and nothing moves.
var part := 1.0 # where the picture lies between the last two updates
var carried_part := 1.0 # the same for what the crowd moves
var _held : Array[Item] = []

## Before an update moves them.
func remember_carried() -> void:
	for it in _held:
		it.carried = false
	_held.clear()

func remember() -> void:
	for it in loose:
		it.past = it.xf

func carry(it:Item) -> void:
	if it.carried:
		return
	it.carried = true
	it.past = it.xf
	_held.append(it)

func _shown(it:Item) -> Transform3D:
	var f := carried_part if it.carried else part
	if f >= 1.0 or it.past.origin.distance_squared_to(it.xf.origin) > 16.0:
		return it.xf
	return it.past.interpolate_with(it.xf,f)

func draw(cam:Camera3D,spare:=true) -> void:
	begin_draw(cam,spare,false)

func frame_subject(head:Vector3,centre:Vector3) -> void:
	_visibility.head=head
	_visibility.centre=centre

func covers_subject(eye:Vector3,box:AABB) -> bool:
	return _visibility.covers(eye,box)

func begin_draw(cam:Camera3D,spare:bool,parallel:=true) -> int:
	city.flush_power()
	var view := cam.global_transform
	var turned := 1.0-view.basis.z.dot(_last.basis.z)
	var gone := view.origin.distance_squared_to(_last.origin)
	# A camera cut, blink or fast orbit can expose a different set of props
	# before the normal 20 Hz refresh. Never reuse the old view across a cut.
	# Moving objects can cross a close-up in a single frame. Rebuild
	# the visible list on the return to gameplay even if the eye is still.
	var framed:bool=filming and city.stage!=Vector3.INF and _visibility.head!=Vector3.INF
	var cut := gone > 36.0 or turned > .06 or framed or _framed or _lamp_dirty
	_lamp_dirty=false
	_framed=framed
	if not cut and not _seat_dirty and (not spare or (_dirty and strained and _clock < .05) or (not _dirty and (_clock < .05 or (turned < .0004 and gone < .04)))):
		for list in [loose,_held]:
			for it : Item in list:
				if it.slot >= 0:
					_slots[it.batch].multimesh.set_instance_transform(it.slot,_shown(it))
		return -1
	for list in [loose,_held]:
		for it : Item in list:
			it.slot = -1
	_clock = 0.0
	_dirty = false
	_seat_dirty = false
	_last = view
	var cone := cos(minf(deg_to_rad(cam.fov)*.5*1.95+.2,1.5))
	var collect := _visibility.collect.bind(view,cone,quality,filming,subject,framed)
	if parallel:
		return WorkerThreadPool.add_task(collect,false,"City visibility")
	collect.call()
	_upload(view.origin)
	return -1

func finish_draw(task:int) -> void:
	if task<0:return
	WorkerThreadPool.wait_for_task_completion(task)
	_upload(_last.origin)

func _upload(eye:Vector3) -> void:
	var lit := 0
	var bright := []
	for lod in 2:
		for it : Item in _seen[names.lamp*3+lod]:
			if not it.moved and not it.gone and lit < _beams.multimesh.instance_count:
				_beams.multimesh.set_instance_transform(lit,it.xf)
				lit += 1
				var d := it.xf.origin.distance_to(eye)
				if d < 34.0:
					bright.append([d,it.xf*Vector3(0,3.0,.4)])
	_beams.multimesh.visible_instance_count = lit
	bright.sort()
	for i in _bulbs.size():
		var bulb := _bulbs[i]
		bulb.visible = _dusk > .05 and i < bright.size() and i < [0,3,6,8][quality]
		if bulb.visible:
			bulb.position = bright[i][1]
			bulb.light_energy = 3.4*_dusk*(1.0-smoothstep(24.0,34.0,bright[i][0]))
	for at in _seen.size():
		var list : Array = _seen[at]
		var node : MultiMeshInstance3D = _slots[at]
		if node == null:
			if list.is_empty():
				continue
			node = _mesh_slot(at)
		var mm := node.multimesh
		if list.size() > mm.instance_count:
			mm.instance_count = maxi(list.size(),mm.instance_count*2)
		for i in list.size():
			mm.set_instance_transform(i,_shown(list[i]) if list[i].loose or list[i].carried else list[i].xf)
			mm.set_instance_color(i,list[i].tint if list[i].fade<=0. else _faded(list[i]))
			if list[i].loose or list[i].carried:
				list[i].batch = at
				list[i].slot = i
		mm.visible_instance_count = list.size()
		node.visible = not list.is_empty()
