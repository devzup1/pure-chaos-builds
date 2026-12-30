extends RefCounted
## Interiors. A Floor owns the boxes, glass, furniture and standing places of one level of one building.
## It is built from a fixed seed when needed and thrown away when not, then any past damage is re-applied.

const TRADES_SMALL := ["cafe","cafe","restaurant","bar","books","grocery","barber","boutique","electronics","gallery","home","clinic"]
const TRADES_BIG := ["restaurant","cafe","bar","books","grocery","gym","bank","clinic","boutique","electronics","gallery","home","restaurant"]
# rows in the sign atlas
const SIGNS := {cafe=[0,1,2,3,8],restaurant=[4,5,6,7,9],bar=[10,11,12],books=[13,14],grocery=[15,16,17],barber=[18,19],clinic=[20,21],bank=[22],gym=[23,24],boutique=[25,26,27],electronics=[28],gallery=[29],home=[30,31],hotel=[32,33],office=[34,35,36,37,38,39,40,41],homes=[42,43,44,45]}
const NAMES := ["Moonrise Coffee","Daily Grind","Juniper Café","Blue Kettle","Lucia's Trattoria","Golden Lantern","Harbor Grill","Saffron House","Slice of Starlake","Dante's Pizza","The Copper Owl","Night Heron","The Velvet Hour","Paper Lantern Books","Folio & Sons","Corner Market","Greenway Foods","Lakeside Grocery","Sharp's Barbershop","Crown & Blade","Starlake Medical","Eastside Clinic","First Meridian Bank","Iron Harbor Gym","Pulse Fitness","Thread & Loom","Ivy Lane","Rosewater","Circuit Works","Meridian Gallery","Hearth & Home","Oak & Linen","The Meridian Hotel","Hotel Aurelia","Stellar Tower","Kestrel & Co.","Lumen Systems","Northlight Media","Halcyon Group","Obelisk Capital","Vantage One","Arcadia Plaza","The Linden","The Marlowe","The Alcott","The Ashby","Meridian Ave","Harbor St","Juniper St","Lakeview Ave","Foundry St","Orchard Ave","Bell St","Kestrel Ave","Mercer Ln","Quay St","Lantern Ave","Willow St","Observatory Ave","Copper St","Union Ave","Garnet St","Tide St","Alder Ave"]
const WALLS := [Color("f3eee4"),Color("d9cdb8"),Color("b9c4bd"),Color("e6dcd2"),Color("8fa3a6"),Color("c9a98a"),Color("5b6b66"),Color("e9e6df")]
const WHITE := Color(1,1,1,0)
const DARK := Color("2a2623")

class Floor:
	var city : Node3D
	var g : Object
	var y := 0.0
	var rect : Rect2
	var street := false
	var body := RID()
	var solids := []
	var node : Node3D
	var boxes := []        # [xf, tint, custom, solid, bounds, gone]
	var panes := []
	# Storeys are generated in order: floor slabs, roof tiles, facade,
	# then partitions and fittings. Keep the ranges explicit: a thin desk
	# divider or a rug is not a structural slab.
	var slab_end := 0
	var roof_end := 0
	var interior_box := 0
	var interior_pane := 0
	var holes : Array[AABB] = []
	var missing_ceiling : Array[AABB] = []
	var glass_hit := Vector4.ZERO
	var items := []
	var raised := []
	var spots := []
	var lights : Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	var _mm : MultiMesh
	var _gm : MultiMesh
	var lit := 1.0         # indoor light: 1 bright, .5 for bars and restaurants
	var dead := false

	func solid(c:Vector3,size:Vector3,rot:=Basis.IDENTITY) -> int:
		if not body:
			body = city._body(false)
		PhysicsServer3D.body_add_shape(body,city._shape(size),Transform3D(rot,c))
		solids.append(true)
		return solids.size()-1

	func soften(i:int) -> void:
		if i>=0 and body and solids[i]:
			solids[i] = false
			PhysicsServer3D.body_set_shape_disabled(body,i,true)

	## layer -1 = plain colour. under = 3 gives the lower face a lit ceiling. fixed boxes survive any blast.
	func box(c:Vector3,size:Vector3,tint:Color,layer:=-1,glow:=0.0,hard:=false,rot:=Basis.IDENTITY,under:=0.0,fixed:=false) -> void:
		var xf := Transform3D(rot.scaled_local(size),c)
		# Overlap roof colliders by 12 mm at each edge. Shape caching
		# rounds to centimetres and could leave seams between adjacent tiles.
		# Keep the actual mesh and local breakage bounds unchanged.
		var hull := size+Vector3(.024,0.,.024) if hard and under>2.5 and slab_end>0 else size
		boxes.append([xf,tint.srgb_to_linear(),Color(glow,under,lit,layer+1),solid(c,hull,rot) if hard else -1,xf*AABB(Vector3.ONE*-.5,Vector3.ONE),fixed])

	## frame: 0 bare glass, else the window style + 1, so an opened storey keeps the bars its facade had
	func pane(c:Vector3,size:Vector3,rot:=Basis.IDENTITY,hard:=true,frame:=0) -> void:
		var xf := Transform3D(rot.scaled_local(size),c)
		panes.append([xf,Color("9fb3b4").srgb_to_linear(),Color(size.x,size.y,frame,c.x*.37+c.y*1.8+c.z*2.41),solid(c,Vector3(size.x,size.y,.12),rot) if hard else -1,xf*AABB(Vector3.ONE*-.5,Vector3.ONE),false])

	func prop(what:String,pos:Vector3,yaw:float,tint:=WHITE,scale_by:=1.0,hard:=false) -> Object:
		tint.a += 8. if lit > .7 else 4.
		var it = city.kit.place(what,pos,yaw,tint,scale_by,self)
		if hard:
			var s : Vector3 = city.kit.size_of(what)*scale_by
			it.solid = solid(pos+Vector3.UP*s.y*.5,s*Vector3(.92,1,.92),Basis(Vector3.UP,yaw))
		items.append(it)
		if it.home.origin.y-y>.18:raised.append(it)
		return it

	func spot(pos:Vector3,yaw:float,clips:Array,role:="any",seat:=false,support:Object=null) -> void:
		spots.append({pos=pos,yaw=yaw,clips=clips,role=role,seat=seat,floor=self,lit=lit})
		# Interior seats are known when the room is furnished. Keep the
		# exact chair even if a neighbouring table or chair is moved later.
		if support:spots[-1].support=support

	## Partition in short lengths, so a blast bites a piece out of it.
	func wall(a:Vector3,b:Vector3,h:float,tint:Color,layer:=10,thick:=.16) -> void:
		var run := b-a
		var n := maxi(1,ceili(run.length()/2.1))
		var rot := Basis(Vector3.UP,atan2(-run.z,run.x))
		for i in n:
			box(a+run*(i+.5)/n+Vector3.UP*h*.5,Vector3(run.length()/n,h,thick),tint,layer,0.,true,rot)

	func commit(parent:Node3D) -> void:
		node = Node3D.new()
		_mm = _batch(boxes,city._trim,true)
		_gm = _batch(panes,city._glass,false)
		parent.add_child(node)

	func _batch(list:Array,mat:Material,shade:bool) -> MultiMesh:
		if list.is_empty():
			return null
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = city._meshes[0]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i,list[i][0])
			mm.set_instance_color(i,list[i][1])
			mm.set_instance_custom_data(i,list[i][2])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shade and not street else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)
		return mm

	func _over_void(p:Vector3,tiles:Array) -> bool:
		# Test the centre of gravity against the actual tile footprint,
		# including far corners outside the blast sphere.
		for b : AABB in tiles:
			if p.x>=b.position.x and p.x<b.end.x and p.z>=b.position.z and p.z<b.end.z:
				return true
		return false

	func _remove(list:Array,mm:MultiMesh,i:int,shards:bool) -> void:
		var b : Array = list[i]
		b[5] = true
		soften(b[3])
		if list==panes and i<interior_pane:_wall_up(b[4])
		mm.set_instance_transform(i,Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),b[0].origin))
		if shards:
			city._add_chips(b[0].origin,b[0].origin,b[1],3,3.,false,true)

	# One collider covers a whole bay while its glass holds. After that the brick around the opening needs its own.
	func _wall_up(opening:AABB) -> void:
		for i in range(roof_end,interior_box):
			var b : Array = boxes[i]
			var size : Vector3 = b[0].basis.get_scale()
			if not b[5] and b[3]<0 and size.z>.2 and b[4].intersects(opening.grow(.3)):
				b[3] = solid(b[0].origin,size,b[0].basis.orthonormalized())

	# A lifted, shattered or sliding table must take the support out from
	# under its small accessories even when the floor itself is untouched.
	func unseat_contents(base:Object) -> void:
		if dead or g.lost or base.home.origin.y-y>.2:
			return
		var size : Vector3 = city.kit.shape_of(base)
		var inv : Transform3D = base.home.orthonormalized().affine_inverse()
		for it in raised:
			if it.moved or it.gone or it==base:
				continue
			var p : Vector3 = inv*it.home.origin
			if p.y>.18 and p.y<1.6 and p.y<=size.y+.22 and absf(p.x)<size.x*.5+.13 and absf(p.z)<size.z*.5+.13:
				city.kit.release(it)
		# Bottles are instanced geometry on the bar shelves.
		if base.kind==city.kit.names.wshelf:
			for i in range(interior_box,boxes.size()):
				var b : AABB = boxes[i][4]
				var p := inv*b.get_center()
				if not boxes[i][5] and b.size.y<.4 and p.y>.6 and p.y<size.y+.2 and absf(p.x)<size.x*.5+.12 and absf(p.z)<size.z*.5+.12:
					_remove(boxes,_mm,i,true)

	# A ceiling is usually the underside of the storey above. The street
	# has a separate suspended ceiling, and setbacks can have a roof cap.
	func lose_ceiling(tiles:Array,shards:bool) -> void:
		if tiles.is_empty():
			return
		var ceiling := tiles.duplicate()
		for i in range(slab_end,boxes.size() if street else roof_end):
			var b : AABB = boxes[i][4]
			if boxes[i][5] or (street and b.position.y<3.35):
				continue
			for tile : AABB in tiles:
				if b.position.x<tile.end.x-.01 and b.end.x>tile.position.x+.01 and b.position.z<tile.end.z-.01 and b.end.z>tile.position.z+.01:
					_remove(boxes,_mm,i,shards)
					ceiling.append(b)
					break
		missing_ceiling.append_array(ceiling)
		for it in items:
			if not it.moved and it.kind==city.kit.names.pendant and _over_void(it.home.origin,ceiling):
				city.kit.release(it)
		for i in range(lights.size()-1,-1,-1):
			if _over_void(lights[i],ceiling):
				lights.remove_at(i)
		if not street:
			for it in g.items:
				if not it.moved and absf(it.home.origin.y-y-3.3)<.35 and _over_void(it.home.origin,ceiling):
					city.kit.release(it)

	func _lost_support(p:Vector3,supports:Array) -> bool:
		for b : AABB in supports:
			if absf(p.y-b.end.y)<.18 and b.grow(.18).has_point(p):
				return true
			# Thin wall panels, art, mirrors and their frames.
			if b.size.y>1.7 and minf(b.size.x,b.size.z)<.43 and b.grow(.39).has_point(p):
				return true
		return false

	# Matter Shift can restore an individual prop while the building is
	# still damaged. Only recreate a solid mounting if its support survived.
	func restore_mount(it:Object) -> bool:
		var p : Vector3 = it.home.origin
		if it.kind==city.kit.names.pendant:
			return not _over_void(p,missing_ceiling)
		if _over_void(p,holes):
			return false
		if p.y-y>.2 and p.y-y<1.6:
			for base in items:
				if base==it or base.home.origin.y-y>.2:
					continue
				var delta : Vector3 = base.home.orthonormalized().affine_inverse()*p
				var size : Vector3 = city.kit.shape_of(base)
				if absf(delta.x)<size.x*.5+.13 and absf(delta.z)<size.z*.5+.13 and absf(size.y-delta.y)<.22:
					return not base.moved and not base.gone
			if city.floor_at(p+Vector3.UP*.05)<p.y-.16:
				return false
		if it.solid>=0 and body:
			PhysicsServer3D.body_set_shape_disabled(body,it.solid,false)
			solids[it.solid] = true
		return true

	## w is the blast radius; a negative one means only glass breaks. True if anything did.
	func strike(hit:Vector4,loud:bool) -> bool:
		var pos := Vector3(hit.x,hit.y,hit.z)
		var bits := 0
		var broke := false
		var lost : Array[AABB] = []
		var ceiling : Array[AABB] = []
		var supports : Array[AABB] = []
		if street and hit.w>0.:
			for piece in g.pieces:
				if piece.gone and piece.solid>=0 and piece.bounds.position.y<3.4 and city._distance(piece.bounds,pos)<hit.w*1.5:
					supports.append(piece.bounds)
		var pairs := [[boxes,_mm,.86],[panes,_gm,1.7]] if hit.w>0. else [[panes,_gm,-1.]]
		for pair in pairs:
			var removed := 0
			for i in pair[0].size():
				var b : Array = pair[0][i]
				if b[5]:
					continue
				var bounds : AABB = b[4]
				if pos.distance_to(pos.clamp(bounds.position,bounds.end)) < hit.w*pair[2]:
					removed += 1
					broke = true
					_remove(pair[0],pair[1],i,false)
					if pair[1]==_mm:
						if i<slab_end:
							lost.append(bounds)
						elif i<roof_end or (street and bounds.position.y>3.35):
							ceiling.append(bounds)
						elif b[3]>=0 or (bounds.size.y>.5 and minf(bounds.size.x,bounds.size.z)<.14):
							supports.append(bounds)
					if loud and bits<26:
						bits += 1
						city._add_chips(pos,b[0].origin,Color(.55,.66,.68) if pair[0]==panes else b[1],2,absf(hit.w)*2.)
			if removed and hit.w>0.:
				if pair[1] == _gm:
					glass_hit = hit
					if loud:
						city.queue_sound("glass",pos,minf(.82,.44+.045*removed))
				elif loud:
					city.queue_sound("masonry",pos,minf(.72,.28+.024*removed))
		if hit.w<0.:
			return broke
		if not lost.is_empty() or not supports.is_empty():
			for i in range(interior_box,boxes.size()):
				var b : Array = boxes[i]
				if b[5]:
					continue
				var bounds : AABB = b[4]
				var p := bounds.get_center()
				if _over_void(p,lost) or (b[3]<0 and (bounds.size.y<.55 or bounds.position.y>y+.5) and _lost_support(p,supports)):
					_remove(boxes,_mm,i,bits<18)
					bits += 1
					if b[3]>=0:
						supports.append(bounds)
			for i in range(interior_pane,panes.size()):
				if not panes[i][5] and _over_void(panes[i][0].origin,lost):
					_remove(panes,_gm,i,bits<18)
					bits += 1
		lose_ceiling(ceiling,loud)
		holes.append_array(lost)
		for it in items:
			if it.gone or it.moved:
				continue
			var p : Vector3 = it.home.origin
			if (_over_void(p,lost) and it.kind!=city.kit.names.pendant) or (p.y>y+.2 and _lost_support(p,supports)) or (not loud and p.distance_to(pos)<hit.w):
				city.kit.release(it)
		for s in spots:
			if s.pos.distance_to(pos)<hit.w*1.1 or _over_void(s.pos,lost):
				s.broken = true
		if loud and not lost.is_empty():
			city.expose_below(self,lost)
		return broke

	## Floors, furniture and spots all point at one another; without this none of them would ever be released.
	func unlink() -> void:
		for it in items:
			it.owner = null
		items.clear()
		raised.clear()
		spots.clear()
		city = null
		g = null

	func free_all() -> void:
		dead = true
		city.kit.drop(items)
		if body:
			city.free_body(body)
			body = RID()
		if node:
			node.queue_free()

# A unit seen from its own door: +z is the street, x runs along the front.
class Room:
	var f : Floor
	var o : Vector3
	var rot : Basis
	var turn : float
	var hx : float
	var hz : float
	var door := 0.0
	var flip := 1.         # -1 mirrors the plan, to keep tall fittings off the glazed side
	var rng : RandomNumberGenerator
	func at(x:float,y:float,z:float) -> Vector3:
		return o+rot.x*x*flip+rot.z*z+Vector3.UP*y
	func put(what:String,x:float,z:float,yaw:=0.0,tint:=WHITE,y:=0.0,hard:=false,scale_by:=1.0) -> Object:
		return f.prop(what,at(x,y,z),turn+yaw*flip,tint,scale_by,hard)
	func box(x:float,y:float,z:float,size:Vector3,tint:Color,layer:=-1,glow:=0.0,hard:=false) -> void:
		f.box(at(x,y,z),size,tint,layer,glow,hard,rot)
	func who(x:float,z:float,yaw:float,clips:Array,role:="any",seat:=0.0,support:Object=null) -> void:
		f.spot(at(x,seat,z),turn+yaw*flip+PI,clips,role,seat>0.,support)
	func aisle(x:float) -> bool:
		return absf(x-door) < 1.15
	func counter(x:float,z:float,length:float,side:=false,tint:=Color("8a5d3c"),layer:=19) -> void:
		var n := maxi(1,roundi(length/1.6))
		for i in n:
			var k := ((i+.5)/n-.5)*length
			var p := Vector3(0,0,k) if side else Vector3(k,0,0)
			var s := Vector3(.62,.94,length/n-.01) if side else Vector3(length/n-.01,.94,.62)
			box(x+p.x,.47,z+p.z,s,tint,layer,0.,true)
			box(x+p.x,.97,z+p.z,s*Vector3(1,.06,1)+(Vector3(.14,0,0) if side else Vector3(0,0,.14)),Color("cfcac2"),12)
	func dine(x:float,z:float,table:String,chair:String,seat:float,busy:=.5,seats:=2,tint:=WHITE) -> void:
		put(table,x,z,rng.randf()*.2)
		var a := rng.randf_range(-.2,.2)
		for i in seats:
			var t := a+TAU*i/seats
			var p := Vector2(x+sin(t)*.88,z+cos(t)*.88)
			var support := put(chair,p.x,p.y,t+PI,tint)
			if rng.randf()<busy:
				who(p.x,p.y,t+PI,["sit","sit2","sit"],"any",seat,support)
	func art(x:float,z:float,yaw:float,w:float,h:float) -> void:
		var tone := Color.from_hsv(rng.randf(),rng.randf_range(.25,.8),rng.randf_range(.3,.9))
		var r := rot*Basis(Vector3.UP,yaw*flip)
		var p := at(x,1.75,z)
		f.box(p,Vector3(w,h,.05),Color("1d1a17"),-1,0.,false,r)
		f.box(p+r.z*.03,Vector3(w-.1,h-.1,.02),tone,[10,18,11,1][rng.randi()%4],.12,false,r)
		f.box(p+r.z*.043+r.x*w*rng.randf_range(-.2,.2)+Vector3.UP*h*rng.randf_range(-.2,.2),Vector3(w*rng.randf_range(.15,.5),h*rng.randf_range(.1,.5),.012),Color.from_hsv(rng.randf(),.7,.8),-1,.1,false,r)

static func _new(city:Node3D,g:Object,y:float,rect:Rect2,salt:int) -> Floor:
	var f := Floor.new()
	f.city = city
	f.g = g
	f.y = y
	f.rect = rect
	f.rng.seed = hash([roundi(g.rect.position.x),roundi(g.rect.position.y),salt])
	return f

static func _finish(f:Floor) -> Floor:
	f.commit(f.city)
	for hit in f.g.hits:
		var reach := absf(hit.w)*1.7
		if hit.y+reach > f.y-.24 and hit.y-reach < f.y+4.5:
			f.strike(hit,false)
	# Attach once after replay, so destroyed fittings and windows never
	# enter the live collision index only to be taken out of it again.
	if f.body:PhysicsServer3D.body_set_space(f.body,f.city.get_world_3d().space)
	return f

# ---- street level ----

static func ground(city:Node3D,g:Object) -> Floor:
	var f := _new(city,g,0.,g.rect,-1)
	f.street = true
	for u in g.units:
		var side : int = u.sides[0]
		var r := Room.new()
		r.f = f
		r.rng = RandomNumberGenerator.new()
		r.rng.seed = u.seed
		var c : Vector2 = u.rect.get_center()
		r.o = Vector3(c.x,0,c.y)
		r.turn = side*PI*.5
		r.rot = Basis(Vector3.UP,r.turn)
		r.hx = (u.rect.size.x if side%2==0 else u.rect.size.y)*.5-.42
		r.hz = (u.rect.size.y if side%2==0 else u.rect.size.x)*.5-.48
		if u.has("doors"):
			r.door = (u.doors[0][0]-r.o).dot(r.rot.x)
		# corner shops have glass down one side: mirror the plan so that side is always +x
		var west := r.at(-r.hx-1.,0,0)
		if not g.rect.has_point(Vector2(west.x,west.z)):
			r.flip = -1.
			r.door = -r.door
		var dim : bool = u.type in ["bar","restaurant"]
		f.lit = .5 if dim else 1.
		var wood : bool = u.type in ["cafe","books","boutique","home","bar"]
		var floor_layer : int = {grocery=16,barber=15,clinic=17,gym=21,bank=11,lobby=11,hotel=11,entry=15,gallery=9,electronics=9,restaurant=14}.get(u.type,13 if wood else 16)
		r.box(0,.009,0,Vector3(r.hx*2.+.5,.018,r.hz*2.+.6),Color.WHITE if floor_layer!=17 else Color("c9d2d4"),floor_layer)
		f.boxes[-1][5] = true
		var nx := maxi(1,roundi(r.hx*2./4.6))
		var nz := maxi(1,roundi(r.hz*2./4.6))
		for i in nx:
			for j in nz:
				f.box(r.at(((i+.5)/nx-.5)*(r.hx*2.+.4),3.47,((j+.5)/nz-.5)*(r.hz*2.+.2)),Vector3((r.hx*2.+.4)/nx,.1,(r.hz*2.+.2)/nz),Color("3a2f28") if dim else Color("d8d6d0"),-1 if dim else 9,0.,false,r.rot,0. if dim else 3.)
		f.lights.append(r.at(0,2.7,r.hz*.25))
		match u.type:
			"cafe": _cafe(r)
			"restaurant": _restaurant(r)
			"bar": _bar(r)
			"books": _books(r)
			"grocery": _grocery(r)
			"barber": _barber(r)
			"clinic": _clinic(r)
			"bank": _bank(r)
			"gym": _gym(r)
			"boutique": _boutique(r)
			"electronics": _electronics(r)
			"gallery": _gallery(r)
			"home": _home_store(r)
			"lobby","hotel": _lobby(r,u.type=="hotel")
			"entry": _entry(r)
	f.lit = .8
	var tone : Color = WALLS[f.rng.randi()%WALLS.size()]
	for w in g.walls:
		var run : Vector3 = (w[1]-w[0]).normalized()
		f.wall(w[0]+run*.45,w[1]-run*.45,3.45,tone)
	if g.core != Vector3.ZERO:
		_lift(f,g,0.)
	return _finish(f)

static func _cafe(r:Room) -> void:
	var len_ := minf(r.hx*2.-2.6,6.4)
	var z := -r.hz+2.3
	r.counter(0,z,len_)
	r.put("till",-len_*.5+.7,z,PI,WHITE,1.0)
	r.put("pot",len_*.5-.4,z,0.,WHITE,1.0)
	r.put("pot",len_*.5-.8,z+.1,1.,WHITE,1.0,false,.8)
	r.box(len_*.2,1.24,z,Vector3(1.3,.42,.45),Color("b8c4c6"),-1,.25)
	for i in 3:
		r.box(-2.+i*2.,2.62,-r.hz+.1,Vector3(1.7,.8,.05),Color("1c1d1c"),-1)
		for k in 4:
			r.box(-2.+i*2.-.2,2.86-k*.15,-r.hz+.135,Vector3(1.05-.12*(k%2),.035,.012),Color("e9e2d0"),-1,.5)
	r.put("wshelf",-r.hx+1.,-r.hz+.4,0.,WHITE,0.,true)
	r.put("rack",r.hx-.8,-r.hz+.25,0.,Color("a98a6a",0.),0.,true)
	r.who(-len_*.5+.8,z-.75,0.,["counter"],"staff")
	if len_>4.:
		r.who(len_*.25,z-.75,0.,["counter","drink"],"staff")
	r.who(-len_*.5+.8,z+1.,PI,["wait","text","look"])
	r.who(-len_*.5+.9,z+2.,PI,["text","wait","listen"])
	_tables(r,z+2.6,"dtable","dchair",.44,2.5,true)
	r.put("plant",r.hx-.5,r.hz-.5,1.,WHITE,0.,false,1.4)

static func _tables(r:Room,from:float,table:String,chair:String,seat:float,step:float,lamps:bool,busy:=.5) -> void:
	var tints := [Color(1,1,1,0),Color(.35,.55,.75,0),Color(.9,.45,.35,0),Color(.55,.75,.5,0)]
	var tint : Color = tints[r.rng.randi()%4] if chair=="dchair" else WHITE
	var nx := maxi(1,floori((r.hx*2.-.8)/step))
	var nz := maxi(1,floori((r.hz-.7-from)/step))
	for i in nx:
		for j in nz:
			var x := ((i+.5)/nx-.5)*(r.hx*2.-.8)
			var z := from+(j+.5)*((r.hz-.7-from)/nz)
			if r.aisle(x) or r.rng.randf()<.14:
				continue
			r.dine(x,z,table,chair,seat,busy,2 if r.rng.randf()<.6 else 4,tint)
			if lamps:
				r.put("pendant",x,z,0.,Color(1,1,1,.6),2.46)

static func _restaurant(r:Room) -> void:
	r.counter(0,-r.hz+1.9,minf(r.hx*1.1,5.),false,Color("5a3626"))
	r.put("till",.6,-r.hz+1.9,PI,WHITE,1.0)
	r.who(.6,-r.hz+1.15,0.,["counter"],"staff")
	r.who(-1.4,-r.hz+3.,.6,["notes","wait"],"staff")
	for i in range(-1,2):
		r.art(i*2.4,-r.hz+.1,0.,1.5,1.)
	for s : int in [-1,1]:
		r.put("mcabinet",s*(r.hx-.4),-r.hz+3.2,-s*PI*.5,WHITE,0.,true)
		r.put("plant",s*(r.hx-.5),r.hz-.5,s,WHITE,0.,false,1.5)
	_tables(r,-r.hz+3.4,"dtable","dchair2",.44,2.7,true,.62)

static func _bar(r:Room) -> void:
	var n := maxi(3,floori((r.hz*2.-4.)/1.25))
	var len_ := n*1.25
	var x := -r.hx+2.1
	var z := -r.hz+1.3+len_*.5
	r.counter(x,z,len_,true,Color("4a2b1b"))
	for i in n:
		var q := z-len_*.5+(i+.5)*1.25
		var stool := r.put("stool",x+.75,q,-PI*.5)
		if r.rng.randf()<.55:
			r.who(x+.75,q,-PI*.5,["sit","sit2"],"any",.7,stool)
	for i in maxi(1,floori(len_/1.45)):
		var q := z-len_*.5+(i+.5)*1.45
		r.put("wshelf",-r.hx+.35,q,PI*.5,WHITE,0.,true)
		for k in 9:
			r.box(-r.hx+.5,.98+(k%3)*.38,q-.5+(k/3)*.45+.1*sin(k*3.),Vector3(.08,.3,.08),[Color("3c6b35"),Color("7a3e14"),Color("c8c2a8"),Color("36506b")][k%4],-1,.35)
	r.who(x-.75,z,PI*.5,["counter","drink"],"staff")
	r.who(x-.75,z+len_*.3,PI*.5,["counter"],"staff")
	for i in 3:
		r.put("cask",r.hx-.5,-r.hz+.6+i*.9,i,WHITE,0.,true)
	r.put("tv",r.hx-.35,0,-PI*.5,Color(1,1,1,.8),2.0)
	for q in maxi(1,floori((r.hz*2.-4.5)/3.)):
		var k := -r.hz+4.4+q*3.
		r.dine(r.hx-1.7,k,"dtable","dchair2",.44,.7,3)
		r.put("pendant",r.hx-1.7,k,0.,Color(1,.7,.4,1.4),2.46)
		if r.hx>4.6 and k+1.4<r.hz-1.35 and not r.aisle(.6):
			r.dine(.6,k+1.4,"dtable","dchair2",.44,.6,2)

static func _books(r:Room) -> void:
	for i in maxi(1,floori(r.hx*2./2.05)):
		r.put("bookcase",-r.hx+1.03+i*2.05,-r.hz+.2,0.,WHITE,0.,true)
	for i in maxi(0,floori((r.hz*2.-3.)/2.05)):
		for s : int in [-1,1]:
			r.put("bookcase",s*(r.hx-.2),-r.hz+1.6+i*2.05,-s*PI*.5,WHITE,0.,true)
	var rows := floori((r.hz*2.-6.5)/2.6)
	for j in rows:
		for i in range(-1,2):
			var x := i*r.hx*.5
			if absf(x)+1.1>r.hx-1.3:
				continue
			var z := -r.hz+2.7+j*2.6
			r.put("bookcase",x,z-.19,PI,WHITE,0.,true,.8)
			r.put("bookcase",x,z+.19,0.,WHITE,0.,true,.8)
			if r.rng.randf()<.6:
				r.who(x+r.rng.randf_range(-.6,.6),z+1.05,PI,["read","reach","look","think"])
	var side := -1. if r.door>0. else 1.
	r.counter(side*(r.hx-2.2),r.hz-2.4,2.2)
	r.put("till",side*(r.hx-2.2),r.hz-2.4,0.,WHITE,1.0)
	r.who(side*(r.hx-2.2),r.hz-1.65,PI,["counter","read"],"staff")
	var chair := r.put("armchair",-side*(r.hx-1.4),r.hz-2.,-side*.6)
	r.who(-side*(r.hx-1.4),r.hz-2.,-side*.6,["sit2","sit"],"any",.49,chair)
	r.put("lampd",-side*(r.hx-.8),r.hz-2.8,0.,Color(1,1,1,1))

static func _grocery(r:Room) -> void:
	for i in maxi(1,floori((r.hx*2.-.4)/.74)):
		r.put("grocery",-r.hx+.55+i*.74,-r.hz+.72,0.,Color(1,1,1,.5),0.,true)
	var aisles := maxi(1,floori((r.hx*2.-1.6)/2.3))
	var rows := maxi(1,floori((r.hz*2.-6.4)/2.05))
	for i in aisles:
		var x := ((i+.5)/aisles-.5)*(r.hx*2.-1.2)
		for j in rows:
			r.put("goods",x,-r.hz+3.4+j*2.05,PI*.5,Color.from_hsv(r.rng.randf(),.1,.72,0.),0.,true)
		if r.rng.randf()<.75:
			r.who(x+.95,-r.hz+3.2+r.rng.randf()*rows*1.9,-PI*.5,["reach","look","think","text"])
	r.who(-r.hx*.4,-r.hz+2.2,PI,["reach","look"])
	var side := -1. if r.door>0. else 1.
	for i in 2:
		var x := side*(r.hx-1.3-i*2.3)
		r.counter(x,r.hz-2.6,2.,true,Color("6c7a80"),-1)
		r.put("till",x,r.hz-2.,side*PI*.5,WHITE,1.0)
		r.who(x+side*.75,r.hz-2.1,-side*PI*.5,["counter"],"staff")
		if i==0:
			r.who(x-side*.85,r.hz-2.3,side*PI*.5,["wait","text"])
	r.put("carton",-side*(r.hx-.6),r.hz-.8,.4)
	r.put("crate",-side*(r.hx-.7),r.hz-1.7,.1)

static func _barber(r:Room) -> void:
	var n := maxi(2,floori((r.hz*2.-3.)/1.9))
	for i in n:
		var z := -r.hz+1.5+i*1.9
		var chair := r.put("barber",-r.hx+1.55,z,-PI*.5,WHITE,0.,true)
		r.box(-r.hx+.03,1.65,z,Vector3(.04,1.3,1.05),Color("cfdadd"),-1,.12)
		r.box(-r.hx+.2,.86,z,Vector3(.4,.06,1.3),Color("e8e2d8"),12)
		r.box(-r.hx+.03,2.42,z,Vector3(.06,.1,1.),Color("fff0d8"),-1,2.2)
		if r.rng.randf()<.75:
			r.who(-r.hx+1.5,z,-PI*.5,["sit2"],"any",.78,chair)
			r.who(-r.hx+2.25,z+.2,-PI*.5,["reach","counter"],"staff")
	for i in maxi(2,floori((r.hz*2.-2.5)/.8)):
		var chair := r.put("schair",r.hx-.45,-r.hz+1.2+i*.8,-PI*.5,Color(1.3,.5,.45,0) if i%2 else WHITE)
		if r.rng.randf()<.4:
			r.who(r.hx-.45,-r.hz+1.2+i*.8,-PI*.5,["sit","sit2"],"any",.52,chair)
	r.art(0,-r.hz+.1,0.,1.6,1.)
	r.put("tv",r.hx-1.,-r.hz+.4,-.4,Color(1,1,1,.8),1.9)
	r.put("plant",r.hx-.5,r.hz-.5,0.,WHITE,0.,false,1.3)

static func _clinic(r:Room) -> void:
	r.counter(-r.hx*.35,-r.hz*.1,3.2,false,Color("e9eef0"),-1)
	r.put("monitor",-r.hx*.35,-r.hz*.1,PI,WHITE,1.0)
	r.who(-r.hx*.35,-r.hz*.1-.8,0.,["counter","notes"],"medical")
	for i in maxi(2,floori(r.hx*1.5/.75)):
		var x := -r.hx+.6+i*.75
		if r.aisle(x):
			continue
		var chair := r.put("schair",x,r.hz-1.1,PI)
		if r.rng.randf()<.45:
			r.who(x,r.hz-1.1,PI,["sit","sit2"],"any",.52,chair)
	var beds := maxi(1,floori(r.hx*2./2.7))
	for i in beds:
		var x := ((i+.5)/beds-.5)*r.hx*2.
		r.put("hospital",x,-r.hz+1.5,PI*.5,WHITE,0.,true)
		r.put("night",x+.95,-r.hz+.4,0.)
		if i>0:
			r.box(x-r.hx/beds,1.15,-r.hz+1.4,Vector3(.05,2.1,2.4),Color("a8cdc8"),10)
		if r.rng.randf()<.6:
			r.who(x+.95,-r.hz+1.7,-PI*.5,["notes","think","listen"],"medical")
	r.put("wet",r.hx*.5,r.hz*.3,.4)

static func _bank(r:Room) -> void:
	var n := maxi(2,floori((r.hx*2.-2.)/2.2))
	for i in n:
		var x := ((i+.5)/n-.5)*(r.hx*2.-1.6)
		r.counter(x,-r.hz+2.6,2.1,false,Color("d9d2c4"),11)
		r.f.pane(r.at(x,1.6,-r.hz+2.6),Vector3(1.9,1.1,.03),r.rot)
		r.put("monitor",x+.5,-r.hz+2.5,PI,WHITE,1.0)
		if r.rng.randf()<.75:
			r.who(x,-r.hz+1.8,0.,["counter"],"business")
		if r.rng.randf()<.5:
			r.who(x,-r.hz+3.5,PI,["wait","counter","look"])
	for s : int in [-1,1]:
		r.put("exec",s*(r.hx-1.6),r.hz*.1,PI*.5 if s<0 else -PI*.5,WHITE,0.,true)
		var sofa := r.put("sofa",s*(r.hx-2.2),r.hz-1.2,PI)
		r.who(s*(r.hx-2.),r.hz-1.2,PI,["sit","sit2"],"business",.41,sofa)
		r.put("plant",s*(r.hx-.5),r.hz-.5,0.,WHITE,0.,false,1.6)
	r.who(r.door+1.8,r.hz-1.,PI,["wait","look"],"guard")

static func _gym(r:Room) -> void:
	var lanes := maxi(2,floori((r.hx*2.-3.)/1.7))
	for i in lanes:
		var x := ((i+.5)/lanes-.5)*(r.hx*2.-2.)
		if r.aisle(x):
			continue
		var z := r.hz-2.2
		r.box(x,.1,z,Vector3(.85,.18,1.9),Color("1d1f21"),-1,0.,true)
		r.box(x,.195,z,Vector3(.55,.012,1.7),Color("37393c"))
		for s : int in [-1,1]:
			r.box(x+s*.4,.7,z+.72,Vector3(.06,1.1,.06),Color("8b9196"))
		r.box(x,1.22,z+.78,Vector3(.86,.3,.06),Color("22262a"))
		r.box(x,1.24,z+.745,Vector3(.4,.2,.01),Color("6fd0ff"),-1,.9)
		if r.rng.randf()<.7:
			r.who(x,z-.05,0.,["run_on_spot"],"sport",.2)
			r.f.spots[-1].seat = false
	r.put("rackgym",-r.hx+1.6,-r.hz+2.4,0.,WHITE,0.,true)
	r.put("balls",r.hx-1.2,-r.hz+1.6,-PI*.5,WHITE,0.,true)
	r.put("weights",r.hx-1.8,-r.hz+4.6,PI)
	r.put("benches",0,-r.hz+3.2,0.)
	r.who(-1.2,-r.hz+5.,0.,["cheer","dance2"],"sport")
	r.who(1.3,-r.hz+5.4,PI,["wait","drink","laugh"],"sport")
	for i in 3:
		r.box(-r.hx*.6+i*r.hx*.6,1.5,-r.hz+.03,Vector3(r.hx*.57,2.2,.04),Color("bfcace"),-1,.06)

static func _boutique(r:Room) -> void:
	for i in maxi(1,floori((r.hz*2.-3.4)/2.)):
		for s : int in [-1,1]:
			var z := -r.hz+1.6+i*2.
			r.put("clothes",s*(r.hx-.5),z,PI*.5)
			r.put("garments",s*(r.hx-.5),z,PI*.5,Color.from_hsv(r.rng.randf(),.2,1.1,0.))
			if r.rng.randf()<.35:
				r.who(s*(r.hx-1.35),z,s*PI*.5,["reach","look","think"])
	for j in maxi(1,floori((r.hz*2.-6.)/2.6)):
		var z := -r.hz+3.6+j*2.6
		for s : int in [-1,1]:
			var x := r.door*.3+s*1.9
			if absf(x)<r.hx-1.6:
				r.put("clothes",x,z,0.)
				r.put("garments",x,z,0.,Color.from_hsv(r.rng.randf(),.25,1.1,0.))
	r.counter(0,-r.hz+1.4,2.4,false,Color("e7e0d6"),11)
	r.put("till",.4,-r.hz+1.4,PI,WHITE,1.0)
	r.who(.2,-r.hz+.65,0.,["counter"],"staff")
	r.box(-r.hx+.6,1.1,r.hz-1.2,Vector3(.06,1.9,.8),Color("cfdadd"),-1,.1)
	r.who(r.hx*.3,r.hz*.4,2.,["text","talk","listen"])

static func _electronics(r:Room) -> void:
	var n := maxi(1,floori((r.hz*2.-4.)/2.2))
	for j in n:
		for s : int in [-1,1]:
			var x := s*r.hx*.46
			var z := -r.hz+3.4+j*2.2
			if absf(x-r.door)<1.6:
				x = s*(r.hx-1.4)
			r.box(x,.4,z,Vector3(2.,.8,.8),Color("eceae4"),-1,0.,true)
			for k in 3:
				r.put("monitor",x-.65+k*.65,z-.12,0.,WHITE,.8)
			if r.rng.randf()<.55:
				r.who(x+r.rng.randf_range(-.6,.6),z+.85,PI,["counter","look","think","photo"])
	for i in maxi(2,floori(r.hx*2./1.3)):
		var x := -r.hx+.7+i*1.3
		r.box(x,1.9,-r.hz+.06,Vector3(1.15,.68,.06),Color("111214"))
		r.box(x,1.9,-r.hz+.095,Vector3(1.09,.62,.01),Color.from_hsv(r.rng.randf(),.6,.9),-1,1.)
	r.counter(0,-r.hz+1.5,2.6,false,Color("30363c"),-1)
	r.put("till",.5,-r.hz+1.5,PI,WHITE,1.0)
	r.who(0,-r.hz+.8,0.,["counter","text"],"staff")

static func _gallery(r:Room) -> void:
	for i in maxi(1,floori(r.hx*2./2.6)):
		r.art(((i+.5)/maxi(1,floori(r.hx*2./2.6))-.5)*r.hx*2.,-r.hz+.08,0.,1.8,1.3)
	for i in maxi(1,floori((r.hz*2.-2.)/2.8)):
		for s : int in [-1,1]:
			var z := -r.hz+1.8+i*2.8
			r.art(s*(r.hx-.06),z,-s*PI*.5,1.7,1.4)
			if r.rng.randf()<.5:
				r.who(s*(r.hx-2.),z+r.rng.randf_range(-.4,.4),s*PI*.5,["look","think","photo","talk"],"party")
	for i in maxi(1,floori((r.hz*2.-4.)/4.)):
		var z := -r.hz+3.2+i*4.
		r.box(r.door*.2-1.6,.5,z,Vector3(.7,1.,.7),Color("f4f2ee"),10,0.,true)
		var p := r.at(r.door*.2-1.6,1.35,z)
		for k in 5:
			r.f.box(p+Vector3(sin(k*2.),k*.16-.3,cos(k*2.))*.16,Vector3(.32-.03*k,.2,.32-.04*k),Color("a97b43"),-1,0.,false,Basis(Vector3.UP,k*.6))
		r.put("wtable",r.door*.2+1.5,z,PI*.5,WHITE,0.,true)
	r.who(r.hx-1.,r.hz-1.2,PI,["wait","look"],"guard")

static func _home_store(r:Room) -> void:
	r.put("bed",-r.hx+1.6,-r.hz+1.4,0.,WHITE,0.,true)
	r.put("night",-r.hx+.4,-r.hz+.5)
	r.put("gbed",r.hx-1.6,-r.hz+1.5,0.,WHITE,0.,true)
	r.put("drawer",0,-r.hz+.4,0.,WHITE,0.,true)
	r.art(0,-r.hz+.08,0.,1.4,.9)
	for j in maxi(1,floori((r.hz*2.-5.)/3.6)):
		var z := -r.hz+4.6+j*3.6
		for s : int in [-1,1]:
			var x := s*(r.hx-1.7)
			var what : String = ["sofa3","sofa","recliner","armchair"][r.rng.randi()%4]
			var seat := r.put(what,x,z,-s*PI*.5,WHITE,0.,true)
			r.put("mcoffee",x-s*1.4,z,0.)
			r.put("pendant",x-s*1.4,z,0.,Color(1,1,1,1.),2.46)
			if what in ["sofa","sofa3"] and r.rng.randf()<.6:
				r.who(x,z+(.3 if what=="sofa" else .1),-s*PI*.5,["sit","sit2"],"any",.41 if what=="sofa" else .5,seat)
	r.counter(r.hx*.2,r.hz-2.4,2.)
	r.put("till",r.hx*.2,r.hz-2.4,0.,WHITE,1.0)
	r.who(r.hx*.2,r.hz-1.7,PI,["counter"],"staff")
	r.who(0,0,1.,["think","look","talk"])

static func _lobby(r:Room,hotel:bool) -> void:
	# the lift core stands in the middle; both ends open onto a street
	var side := 1.
	r.counter(side*(r.hx-1.8),4.6 if r.hz>9. else r.hz*.4,3.6,true,Color("3b2a20") if hotel else Color("e4ded2"),19 if hotel else 11)
	var z := 4.6 if r.hz>9. else r.hz*.4
	r.put("monitor",side*(r.hx-1.8),z-.7,side*PI*.5,WHITE,1.0)
	r.put("monitor",side*(r.hx-1.8),z+.7,side*PI*.5,WHITE,1.0)
	r.who(side*(r.hx-1.),z-.6,-side*PI*.5,["counter"],"business")
	r.who(side*(r.hx-1.),z+.7,-side*PI*.5,["counter","listen"],"business")
	r.who(side*(r.hx-2.8),z,side*PI*.5,["wait","talk"],"business")
	r.who(r.door-1.9,r.hz-1.1,PI,["wait","look"],"guard")
	for e : int in [-1,1]:
		var q := e*(r.hz-3.4)
		r.box(-r.hx+2.4,.02,q,Vector3(3.6,.024,3.4),Color("6b2f33") if hotel else Color("4b5a66"),10)
		var sofa := r.put("sofa",-r.hx+1.,q,PI*.5,WHITE,0.,true)
		var chair := r.put("armchair",-r.hx+3.6,q-.7,-PI*.5)
		r.put("mcoffee",-r.hx+2.3,q,0.)
		r.put("plant",-r.hx+.5,q+1.5,0.,WHITE,0.,false,1.7)
		if r.rng.randf()<.7:
			r.who(-r.hx+1.,q+.3,PI*.5,["sit","sit2"],"business",.41,sofa)
		if r.rng.randf()<.6:
			r.who(-r.hx+3.6,q-.7,-PI*.5,["sit2","sit"],"business",.49,chair)
		if r.rng.randf()<.6:
			r.who(.8,q,1.,["talk","excited"],"business")
			r.who(1.7,q+.35,-2.,["listen","laugh"],"business")
		for s : int in [-1,1]:
			r.art(s*(r.hx-.06),e*(r.hz-6.5),-s*PI*.5,2.2,1.4)

static func _entry(r:Room) -> void:
	r.box(-r.hx+.14,1.35,r.hz-2.,Vector3(.2,.9,1.7),Color("a08a55"),-1)
	for i in 4:
		for j in 6:
			r.box(-r.hx+.25,1.05+i*.21,r.hz-2.66+j*.26,Vector3(.02,.18,.23),Color("c9b070"),-1)
	r.put("plant",r.hx-.45,r.hz-.6,0.,WHITE,0.,false,1.3)
	r.put("wtable",r.hx-.4,r.hz-3.,PI*.5,WHITE,0.,false,.8)
	r.art(r.hx-.06,r.hz-3.,-PI*.5,1.2,.8)
	if r.rng.randf()<.6:
		r.who(0.,r.hz-3.2,.5,["text","wait"])

# ---- lift ----

static func _lift(f:Floor,g:Object,y:float) -> void:
	var rot := Basis(Vector3.UP,g.core_turn*PI*.5)
	var o := Vector3(g.core.x,y,g.core.z)
	var h := 3.42 if y<1. else 3.0
	var clad := Color("cdbfa8")
	var steel := Color("9aa1a6")
	f.box(o+rot.z*-1.12+Vector3.UP*h*.5,Vector3(2.5,h,.18),clad,19,0.,true,rot)
	for s : int in [-1,1]:
		f.box(o+rot.x*s*1.16+Vector3.UP*h*.5,Vector3(.18,h,2.1),clad,19,0.,true,rot)
		f.box(o+rot.x*s*.86+rot.z*1.03+Vector3.UP*1.12,Vector3(.5,2.24,.07),steel,-1,0.,true,rot)
		f.box(o+rot.x*s*1.05+Vector3.UP*1.3,Vector3(.03,2.3,1.9),Color("b9c0c4"),-1,.04,false,rot)
	f.box(o+rot.z*-1.01+Vector3.UP*1.3,Vector3(2.1,2.3,.03),Color("c3cacd"),-1,.04,false,rot)
	f.box(o+rot.z*1.05+Vector3.UP*(2.24+(h-2.24)*.5),Vector3(2.4,h-2.24,.14),clad,19,0.,true,rot)
	f.box(o+rot.z*1.13+Vector3.UP*2.45,Vector3(.5,.18,.03),Color("ffb45a"),-1,2.4,false,rot)
	f.box(o+rot.x*1.02+rot.z*1.1+Vector3.UP*1.15,Vector3(.09,.22,.03),Color("ffe2b0"),-1,1.6,false,rot)
	f.box(o+Vector3.UP*2.5,Vector3(2.1,.05,1.95),Color("fff2dc"),-1,1.1,false,rot)
	f.box(o+Vector3.UP*.016,Vector3(2.1,.03,2.1),Color("50555a"),12,0.,false,rot,0.,f.street)

# ---- upper storeys ----

static func storey(city:Node3D,g:Object,s:Object,k:int) -> Floor:
	var y : float = s.box.position.y+k*3.3
	var rect := Rect2(s.box.position.x,s.box.position.z,s.box.size.x,s.box.size.z)
	var f := _new(city,g,y,rect,k*7+roundi(s.box.position.y))
	_shell(f,g,s,k)
	f.interior_box = f.boxes.size()
	f.interior_pane = f.panes.size()
	f.lit = 1.
	var c := Vector3(rect.get_center().x,y,rect.get_center().y)
	var has_core : bool = g.core!=Vector3.ZERO and city._covers(s,g.core)
	if has_core:
		_lift(f,g,y)
	var inner := rect.grow(-.7)
	if s.round_tower:
		var q : float = rect.size.x*.34
		inner = Rect2(c.x-q,c.z-q,q*2.,q*2.)
	if g.use=="office":
		_offices(f,g,inner,y,has_core)
	else:
		_flats(f,g,inner,y,has_core,g.use=="hotel")
	f.lights.append(c+Vector3.UP*2.4)
	return _finish(f)

# Match the sealed disk at the same elevation. Tangent rim blocks bridge
# the staircase of the inner tiles, and all pieces can be broken separately.
static func _crown(f:Floor,cap:Object) -> void:
	var c := f.rect.get_center()
	var y:float = cap.bounds.end.y
	var radius:float = cap.bounds.size.x*.5
	var tint:Color = cap.tone.linear_to_srgb()
	var depth := 1.06
	var width := radius*.125
	const SIDES := 40
	for i in SIDES:
		var rot := Basis(Vector3.UP,TAU*(i+.5)/SIDES)
		var center := Vector3(c.x,y-depth*.5,c.y)+rot.z*(radius-width*.5)
		f.box(center,Vector3(2.*radius*tan(PI/SIDES),depth,width),tint,-1,0.,true,rot,3.)
	# Equal angular steps bound each strip's radial error, including at
	# the poles. Recess the inner surface slightly to avoid z-fighting.
	const STEPS := 20
	var inner := radius-width*.5
	for i in STEPS:
		var lo := inner*sin(PI*(float(i)/STEPS-.5))
		var hi := inner*sin(PI*(float(i+1)/STEPS-.5))
		var half := inner*cos(PI*((i+.5)/STEPS-.5))
		var n := maxi(1,roundi(half*2./4.4))
		var size := Vector3(hi-lo,depth-.024,half*2./n)
		for j in n:
			f.box(Vector3(c.x+(lo+hi)*.5,y-depth*.5,c.y-half+(j+.5)*size.z),size,tint,-1,0.,true,Basis.IDENTITY,3.)

static func _tiles(f:Floor,s:Object,y:float,layer:int,tint:Color,roof:=false) -> void:
	var thick := .26
	var r := f.rect.grow(-.01 if roof else -.3)
	if s.round_tower:
		var radius := r.size.x*.5
		var c := r.get_center()
		for i in 14:
			var strip := r.size.x/14.
			var u := -radius+strip*(i+.5)
			var half := sqrt(maxf(.1,radius*radius-u*u))
			var n := maxi(1,roundi(half*2./5.))
			for j in n:
				f.box(Vector3(c.x+u,y-thick*.5,c.y-half+(j+.5)*half*2./n),Vector3(strip,thick,half*2./n),tint,layer,0.,true,Basis.IDENTITY,3.)
		return
	var nx := maxi(1,roundi(r.size.x/4.4))
	var nz := maxi(1,roundi(r.size.y/4.4))
	for i in nx:
		for j in nz:
			f.box(Vector3(r.position.x+(i+.5)*r.size.x/nx,y-thick*.5,r.position.y+(j+.5)*r.size.y/nz),Vector3(r.size.x/nx,thick,r.size.y/nz),tint,layer,0.,true,Basis.IDENTITY,3.)

# Outer walls in bays that match the window shader exactly, so an opened storey looks unchanged from outside.
static func _shell(f:Floor,g:Object,s:Object,k:int) -> void:
	var S : Array = f.city.STYLE[s.style]
	var layer : int = int(s.piece.attrib.a)/8
	var tint : Color = s.piece.tone.linear_to_srgb()
	var plain : bool = s.style in [0,4]
	if plain:
		tint = tint.darkened(.05)
		layer = -1
	var office : bool = g.use=="office"
	_tiles(f,s,f.y+.02,10 if office else [13,14,13][k%3],[Color("5d6670"),Color("6e6a62"),Color("4d5a5c")][k%3] if office else Color.WHITE)
	f.slab_end = f.boxes.size()
	if k==s.storeys()-1:
		if s.crown:
			_crown(f,s.crown)
		else:
			_tiles(f,s,f.y+3.3,18,Color("e8e8e8"),true)
	f.roof_end = f.boxes.size()
	f.lit = 0. # these faces are seen from the street
	var low : float = (S[3]-S[2])*3.3
	var high : float = (S[3]+S[2])*3.3
	var deep : float = f.city.RECESS[s.style]
	if s.round_tower:
		var cols := maxi(2,roundi(PI*f.rect.size.x/S[0]))
		var facets := cols/2
		var c := Vector3(f.rect.get_center().x,f.y,f.rect.get_center().y)
		var radius := f.rect.size.x*.5
		for i in facets:
			var rot := Basis(Vector3.UP,TAU*(i+.5)/facets)
			var w := 2.*radius*tan(PI/facets)
			_bay(f,c+rot.z*(radius*cos(PI/facets)+.0),rot,w,w*.5,S[1],low,high,deep,tint,layer,2,s.style)
		return
	for side in 4:
		var rot := Basis(Vector3.UP,side*PI*.5)
		var width : float = f.rect.size.x if side%2==0 else f.rect.size.y
		var half : float = (f.rect.size.y if side%2==0 else f.rect.size.x)*.5
		var cols := maxi(2,roundi(width/S[0]))
		var m := width/cols
		var step := 1 if m>2.5 else 2
		var i := 0
		while i<cols:
			var n := mini(step,cols-i)
			var t := (i+n*.5)*m-width*.5
			_bay(f,Vector3(f.rect.get_center().x,f.y,f.rect.get_center().y)+rot.x*t+rot.z*half,rot,n*m,m,S[1],low,high,deep,tint,layer,n,s.style)
			i += n

static func _bay(f:Floor,o:Vector3,rot:Basis,w:float,m:float,open:float,low:float,high:float,deep:float,tint:Color,layer:int,n:int,style:int) -> void:
	const T := .28
	var pier := m*(1.-2.*open)
	var side := w*.5
	f.box(o+rot.z*-T*.5+Vector3.UP*low*.5,Vector3(w,low,T),tint if layer>=0 else tint*Color(.3,.35,.42),layer,0.,false,rot)
	f.box(o+rot.z*-T*.5+Vector3.UP*(high+3.3)*.5,Vector3(w,3.3-high,T),tint,layer,0.,false,rot)
	for i in n+1:
		var edge := i==0 or i==n
		var pw := pier*.5 if edge else pier
		var x := -side+i*m+(pw*.5 if i==0 else (-pw*.5 if i==n else 0.))
		f.box(o+rot.x*x+rot.z*-T*.5+Vector3.UP*(low+high)*.5,Vector3(pw,high-low,T),tint,layer,0.,false,rot)
	for i in n:
		var mid := o+rot.x*(-side+(i+.5)*m)
		f.pane(mid+rot.z*-(deep+.03)+Vector3.UP*(low+high)*.5,Vector3(m-pier,high-low,.03),rot,false,style+1)
		if style in [1,2,6]:
			f.box(mid+rot.z*.02+Vector3.UP*(low-.09),Vector3(m-pier+.24,.18,.06),Color(.84,.82,.77) if style==6 else Color(.8,.77,.72),-1,0.,false,rot)
		# one collider per bay, tied to the glass, so a broken window is a way in
		f.panes[-1][3] = f.solid(mid+rot.z*-T*.5+Vector3.UP*1.65,Vector3(m,3.28,T),rot)

static func _clear_of_core(g:Object,has:bool,p:Vector3,gap:float) -> bool:
	return not has or absf(p.x-g.core.x)>gap or absf(p.z-g.core.z)>gap

static func _offices(f:Floor,g:Object,r:Rect2,y:float,core:bool) -> void:
	var rng := f.rng
	var nx := maxi(1,floori(r.size.x/4.6))
	var nz := maxi(1,floori(r.size.y/4.2))
	var staff := 0
	var turn : float = [0.,PI*.5,PI][rng.randi()%3]
	for i in nx:
		for j in nz:
			var p := Vector3(r.position.x+(i+.5)*r.size.x/nx,y+.02,r.position.y+(j+.5)*r.size.y/nz)
			if not _clear_of_core(g,core,p,3.3):
				continue
			var corner := (i==0 or i==nx-1) and (j==0 or j==nz-1)
			var roll := rng.randf()
			if corner and nx>2 and nz>2:
				# glass-walled meeting room
				var sx := 1. if i==0 else -1.
				var sz := 1. if j==0 else -1.
				var hx := r.size.x/nx*.5
				var hz := r.size.y/nz*.5
				f.pane(p+Vector3(sx*hx,1.3,0),Vector3(hz*2.-1.2,2.6,.03),Basis(Vector3.UP,PI*.5))
				f.pane(p+Vector3(0,1.3,sz*hz),Vector3(hx*2.,2.6,.03))
				f.prop("wtable",p+Vector3.UP*.0,0.,WHITE,1.35,true)
				for q in 4:
					var at := p+Vector3((q%2-.5)*1.3,0,(-1. if q<2 else 1.)*.95)
					var chair := f.prop("ochair",at,0. if q<2 else PI,Color(.6,.65,.7,0))
					if staff<13 and rng.randf()<.5:
						staff += 1
						f.spot(at+Vector3.UP*.51,(0. if q<2 else PI)+PI,["sit","sit2","desk2"],"business",true,chair)
			elif roll<.62:
				var rot := Basis(Vector3.UP,turn)
				f.prop("desk",p,turn,WHITE,.92,true)
				f.prop("monitor",p-rot.z*.12+Vector3.UP*.73,turn)
				if rng.randf()<.5:
					f.prop(["files","pot","lampd","books"][rng.randi()%4],p+rot.x*.7+Vector3.UP*.73,turn,Color(1,1,1,.4))
				var seat := p+rot.z*.95
				var chair := f.prop("ochair",seat,turn+PI,[Color(.5,.55,.62,0),Color(.7,.4,.35,0),Color(.8,.8,.8,0)][rng.randi()%3])
				if staff<13 and rng.randf()<.62:
					staff += 1
					f.spot(seat+Vector3.UP*.51,turn,["desk","desk2","desk"],"business",true,chair)
				# low screen between neighbours
				f.box(p-rot.z*.5+Vector3.UP*.62,Vector3(1.9,1.22,.05),Color("8a949c"),10,0.,false,rot)
			elif roll<.72:
				var sofa := f.prop("sofa",p,turn,WHITE,1.,true)
				f.prop("mcoffee",p+Basis(Vector3.UP,turn).z*1.2,turn+PI*.5)
				f.prop("plant",p+Basis(Vector3.UP,turn).x*1.3,0.,WHITE,1.6)
				if staff<13 and rng.randf()<.5:
					staff += 1
					f.spot(p+Vector3.UP*.41,turn+PI,["sit","sit2"],"business",true,sofa)
			elif roll<.82:
				f.box(p+Vector3.UP*.45,Vector3(1.7,.9,.6),Color("e6e4de"),-1,0.,true)
				f.prop("printer",p+Vector3(-.3,.9,0),0.)
				if staff<13 and rng.randf()<.6:
					staff += 1
					f.spot(p+Vector3(0,0,.9),0.,["think","counter","notes"],"business")
			elif roll<.9 and staff<12:
				staff += 2
				f.spot(p,rng.randf()*TAU,["talk","excited"],"business")
				f.spots[-1].yaw = PI*.5
				f.spot(p+Vector3(-1.,0,.1),-PI*.5,["listen","laugh"],"business")
			else:
				f.prop("bookcase",p,turn,WHITE,.9,true)

static func _flats(f:Floor,g:Object,r:Rect2,y:float,core:bool,hotel:bool) -> void:
	var rng := f.rng
	var nx := maxi(1,roundi(r.size.x/6.4))
	var nz := maxi(1,roundi(r.size.y/6.4))
	var cx := r.size.x/nx
	var cz := r.size.y/nz
	var tone : Color = WALLS[rng.randi()%WALLS.size()]
	var people := 0
	for i in nx:
		for j in nz:
			var o := Vector3(r.position.x+(i+.5)*cx,y+.02,r.position.y+(j+.5)*cz)
			# partitions along two sides, each with a doorway
			if i>0:
				var w := o+Vector3(-cx*.5,0,0)
				if _clear_of_core(g,core,w,1.5):
					f.wall(w+Vector3(0,0,-cz*.5),w+Vector3(0,0,-.6),2.98,tone)
					f.wall(w+Vector3(0,0,.6),w+Vector3(0,0,cz*.5),2.98,tone)
			if j>0:
				var w := o+Vector3(0,0,-cz*.5)
				if _clear_of_core(g,core,w,1.5):
					f.wall(w+Vector3(-cx*.5,0,0),w+Vector3(-.6,0,0),2.98,tone)
					f.wall(w+Vector3(.6,0,0),w+Vector3(cx*.5,0,0),2.98,tone)
			if not _clear_of_core(g,core,o,maxf(cx,cz)*.5+.6) and core:
				continue
			var what := 1 if hotel and rng.randf()<.75 else (i+j*2+roundi(y))%3
			match what:
				0: # living room
					var style : String = ["sofa3","sofa"][rng.randi()%2]
					var sofa_pos := o+Vector3(0,0,-cz*.5+.75)
					var sofa := f.prop(style,sofa_pos,0.,WHITE,1.,true)
					f.prop("mcoffee",o+Vector3(0,0,-.6),PI*.5)
					f.prop("books",o+Vector3(-.3,.39,-.6),PI*.5)
					f.prop("drawer",o+Vector3(0,0,cz*.5-.55),PI,WHITE,1.,true)
					f.prop("tv",o+Vector3(0,.96,cz*.5-.55),PI,Color(1,1,1,.8))
					f.prop("armchair",o+Vector3(cx*.5-1.1,0,-.8),-PI*.5)
					f.prop("plant",o+Vector3(-cx*.5+.6,0,-cz*.5+.6),0.,WHITE,1.5)
					f.box(o+Vector3(0,.01,-.6),Vector3(2.8,.02,2.2),[Color("7a3f38"),Color("3f5a6b"),Color("8a7a5a")][rng.randi()%3],10)
					if rng.randf()<.7:
						people += 1
						var cushion := Vector3(.4,.41,.05) if style=="sofa" else Vector3(.1,.5,.05)
						f.spot(sofa_pos+cushion,PI,["sit","sit2"],"home",true,sofa)
					if rng.randf()<.35:
						f.spot(o+Vector3(-1.4,0,.6),rng.randf()*TAU,["dance","text","talk","photo"],"home")
				1: # bedroom
					f.prop("bed" if rng.randf()<.7 else "gbed",o+Vector3(0,0,-cz*.5+1.15),0.,WHITE,1.,true)
					for s : int in [-1,1]:
						f.prop("night",o+Vector3(s*1.2,0,-cz*.5+.35),0.)
					f.prop("lampd",o+Vector3(1.2,.58,-cz*.5+.35),PI*.5,Color(1,1,1,1.4),.6)
					f.prop("books",o+Vector3(-1.2,.58,-cz*.5+.35),PI*.5)
					f.prop("shelf",o+Vector3(-cx*.5+1.1,0,cz*.5-.5),PI,WHITE,1.,true)
					if hotel:
						f.prop("armchair",o+Vector3(cx*.5-1.2,0,cz*.5-1.3),PI+.6)
					if rng.randf()<.4:
						f.spot(o+Vector3(1.3,0,.6),rng.randf()*TAU,["think","text","look"],"home")
				2: # kitchen and table
					for q in 4:
						var x := -cx*.5+.6+q*.9
						f.box(o+Vector3(x,.45,-cz*.5+.42),Vector3(.88,.9,.6),Color("e9e5dc"),-1,0.,true)
						f.box(o+Vector3(x,.92,-cz*.5+.42),Vector3(.9,.05,.66),Color("d5d0c6"),12)
						f.box(o+Vector3(x,1.95,-cz*.5+.28),Vector3(.88,.7,.34),Color("e9e5dc"),-1)
						f.box(o+Vector3(x,.72,-cz*.5+.74),Vector3(.28,.035,.058),Color("736b60"))
						f.box(o+Vector3(x,1.73,-cz*.5+.47),Vector3(.28,.035,.058),Color("736b60"))
					f.box(o+Vector3(-cx*.5+1.95,1.27,-cz*.5+.12),Vector3(3.6,.65,.024),Color("a7b6b1"),17)
					f.box(o+Vector3(-cx*.5+1.95,1.59,-cz*.5+.29),Vector3(3.55,.02,.34),Color("fff6df"),-1,.92)
					f.box(o+Vector3(cx*.5-.9,.95,-cz*.5+.45),Vector3(.75,1.9,.7),Color("c2c7ca"),-1,0.,true)
					f.box(o+Vector3(cx*.5-1.15,1.23,-cz*.5+.83),Vector3(.055,.68,.07),Color("67737c"))
					f.prop("dtable",o+Vector3(.4,0,.8),0.)
					f.prop("pendant",o+Vector3(.4,2.09,.8),0.,Color(1,1,1,1.2))
					for q in 4:
						var t := q*PI*.5
						var at := o+Vector3(.4+sin(t)*.9,0,.8+cos(t)*.9)
						var chair := f.prop("dchair",at,t+PI,[Color(1,1,1,0),Color(.5,.7,.8,0)][rng.randi()%2])
						if rng.randf()<.3:
							f.spot(at+Vector3.UP*.44,t,["sit","sit2"],"home",true,chair)
					if rng.randf()<.5:
						f.spot(o+Vector3(-cx*.5+1.5,0,-cz*.5+1.2),0.,["counter"],"home")
