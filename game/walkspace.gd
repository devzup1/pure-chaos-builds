extends RefCounted
## Small spatial index for instanced objects, which the world ray queries
## cannot see. The same oriented footprint handles steering and hard stops.

const CELL := 5.
const REACH := 2.35 # Steering probe + shoulder radius, in metres
const NONE := []
class Footprint:
	var source:Object
	var car:bool
	var pose:Transform3D
	var size:Vector3
	var center:Vector3
	var right:Vector3
	var back:Vector3
	var half:Vector3
	var low:Vector3i
	var high:Vector3i

var _boxes := {}
var _cells := {}
var _shapes := {}
# Information about the earliest contact in the most recent sweep.
var fraction := 1.
var offset := 0.
var inside := false

func _cell(p:Vector3)->Vector3i:
	return Vector3i(floori(p.x/CELL),floori(p.y/CELL),floori(p.z/CELL))

# Nearby solid geometry for a single flying capsule. Each entry is already
# padded by REACH horizontally and one metre vertically. Extend the lookup
# only for motion beyond those margins (particularly diving across a cell).
func along(center:Vector3, travel:Vector3, radius:float, height:float)->Array:
	var mid:=center+travel*.5
	var extent:=travel.abs()*.5+Vector3(radius,height*.5,radius)
	var extra:=(extent-Vector3(REACH,1.,REACH)).max(Vector3.ZERO)
	var lo:=_cell(mid-extra)
	var hi:=_cell(mid+extra)
	if lo==hi:return _cells.get(lo,NONE)
	var seen:={}
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for z in range(lo.z,hi.z+1):
				for b in _cells.get(Vector3i(x,y,z),NONE):seen[b]=true
	return seen.keys()

func _file(b:Footprint,remove:bool):
	for x in range(b.low.x,b.high.x+1):
		for y in range(b.low.y,b.high.y+1):
			for z in range(b.low.z,b.high.z+1):
				var key:=Vector3i(x,y,z)
				if remove:
					var list:Array=_cells[key]
					list.erase(b)
					if list.is_empty():_cells.erase(key)
				else:
					if not _cells.has(key):_cells[key]=[]
					_cells[key].append(b)

func forget(source:Object):
	var b:Footprint=_boxes.get(source)
	if b:
		_file(b,true)
		_boxes.erase(source)

func item(it:Object,kit:Node3D):
	if it.gone or it.loose or (it.link and it.link.free_fall):
		forget(it)
		return
	if not _shapes.has(it.kind):
		var local:AABB=kit._meshes[it.kind][0].get_aabb()
		# Near-mesh shaft bases, measured in unscaled local coordinates.
		# A centred box would miss the post and block air under its arm.
		if it.kind in [kit.names.lamp,kit.names.stop,kit.names.street]:
			var foot:=Vector3.ZERO
			if it.kind==kit.names.lamp:foot.z=-.42356
			if it.kind==kit.names.street:foot=Vector3(.3726,0.,-.37303)
			local=AABB(foot-Vector3(.193,0.,.193),Vector3(.386,local.size.y,.386))
		elif it.kind==kit.names.maple:
			local=AABB(Vector3(-.019,0.,-.019),Vector3(.038,local.size.y,.038))
		elif it.kind==kit.names.oak:
			local=AABB(Vector3(-.092,0.,-.102),Vector3(.124,local.size.y,.124))
		_shapes[it.kind]=local
	var shape:AABB=_shapes[it.kind]
	if shape.size.y<.16 and shape.size.length_squared()<.5:return
	_put(it,it.xf,shape,false)

func vehicle(c:Node3D):
	if c.broken or not c.visible or c.free_fall:
		forget(c)
		return
	var half:=Vector3(c.width*.5,c.height,c.length*.5)
	_put(c,c.vehicle_transform(),AABB(Vector3(-half.x,0.,-half.z),half*2.),true)

func mast(piece:Object,post:Vector3):
	# Keep the actual destructible piece so damage and repair toggle this
	# obstacle on exactly the same frame as they change its rendering.
	_put(piece,Transform3D(Basis.IDENTITY,post),AABB(Vector3(-.21,0.,-.21),Vector3(.42,5.9,.42)),false)

# A counter backed by a wall can require walking away from the exit first.
# Only search after a walker has stalled, and stop at the first clear aisle.
func aisle(city:Node3D,start:Vector3,goal:Vector3,radius:float)->Array[Vector3]:
	const STEP:=.43
	var cells:Array[Vector3i]=[Vector3i.ZERO]
	var prev:={Vector3i.ZERO:Vector3i.ZERO}
	var path:Array[Vector3]=[]
	var best:=Vector3i.ZERO
	var distance:=start.distance_to(goal)
	var target:=distance-1.4
	for i in 112:
		if i>=cells.size() or distance<target:break
		var here:=cells[i]
		var pos:=start+Vector3(here)*STEP
		for step:Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
			var key:=here+step
			if prev.has(key):continue
			var dir:=Vector3(step)
			if sweep(pos,dir*STEP,radius+.018)!=Vector3.ZERO:continue
			var from:=pos+Vector3.UP*.62
			if not city._ray(from,from+dir*(STEP+radius)).is_empty():continue
			prev[key]=here
			cells.append(key)
			var gap:float=goal.distance_to(pos+dir*STEP)
			if gap<distance:
				distance=gap
				best=key
	var turn:=Vector3i.ZERO
	while best!=Vector3i.ZERO:
		var parent:Vector3i=prev[best]
		if best-parent!=turn:path.push_front(start+Vector3(best)*STEP)
		turn=best-parent
		best=parent
	return path

func _put(source:Object,pose:Transform3D,shape:AABB,car:bool):
	var b:Footprint=_boxes.get(source)
	var fresh:=b==null
	if fresh:
		b=Footprint.new()
		b.source=source
		b.car=car
		_boxes[source]=b
	elif b.pose==pose and b.size==shape.size:return
	b.pose=pose
	b.size=shape.size
	b.center=pose*shape.get_center()
	var basis:=pose.basis
	b.back=Vector3(basis.z.x,0.,basis.z.z).normalized()
	if b.back.length_squared()<.5:b.back=Vector3.BACK
	b.right=Vector3.UP.cross(b.back)
	# Project all three local axes for tipped furniture and overturned cars.
	var orient:=Basis(b.right,Vector3.UP,b.back).transposed()*basis
	b.half=(orient.x.abs()*shape.size.x+orient.y.abs()*shape.size.y+orient.z.abs()*shape.size.z)*.5
	var reach:=b.right.abs()*b.half.x+b.back.abs()*b.half.z+Vector3(REACH,b.half.y+1.,REACH)
	var lo:=_cell(b.center-reach)
	var hi:=_cell(b.center+reach)
	if not fresh:
		if b.low==lo and b.high==hi:return
		_file(b,true)
	b.low=lo
	b.high=hi
	_file(b,false)

# Sweep the full segment against the footprint expanded by a walker's
# shoulders. This also covers the longer simulation steps used at distance.
func sweep(start:Vector3,delta:Vector3,radius:float)->Vector3:
	fraction=1.
	offset=0.
	inside=false
	var normal:=Vector3.ZERO
	var point_test:=delta==Vector3.ZERO
	for b:Footprint in _cells.get(_cell(start+Vector3.UP*.9),NONE):
		var diff:=start-b.center
		if diff.y>b.half.y-.16 or diff.y< -b.half.y-1.76:continue
		var x:=diff.dot(b.right)
		var w:=b.half.x+radius
		var dx:=delta.dot(b.right)
		if absf(x)>w+absf(dx):continue
		var z:=diff.dot(b.back)
		var h:=b.half.z+radius
		var dz:=delta.dot(b.back)
		if absf(z)>h+absf(dz):continue
		if b.car:
			if b.source.broken or not b.source.visible or b.source.free_fall:continue
		elif b.source.gone:continue
		if point_test:return b.right
		if absf(x)<w and absf(z)<h:
			inside=true
			# A seated person starts inside their chair. Also let someone
			# step out if an object is repaired or lands on top of them.
			if maxf(absf(x+dx)-w,absf(z+dz)-h)>=maxf(absf(x)-w,absf(z)-h):continue
			normal=b.right*signf(x) if absf(x)-w>absf(z)-h else b.back*signf(z)
			fraction=0.
		else:
			var entry_x:=-INF
			var entry_z:=-INF
			var leave:=1.
			if absf(dx)>.000001:
				entry_x=(-signf(dx)*w-x)/dx
				leave=minf(leave,(signf(dx)*w-x)/dx)
			elif absf(x)>=w:continue
			if absf(dz)>.000001:
				entry_z=(-signf(dz)*h-z)/dz
				leave=minf(leave,(signf(dz)*h-z)/dz)
			elif absf(z)>=h:continue
			var entry:=maxf(entry_x,entry_z)
			if entry<0. or entry>fraction or entry>leave:continue
			fraction=entry
			normal=-b.right*signf(dx) if entry_x>entry_z else -b.back*signf(dz)
		offset=diff.dot(normal.cross(Vector3.UP))
	return normal
