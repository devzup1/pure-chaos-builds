# Everyone and everything that moves on its own: people on the street and indoors, traffic,
# parked cars, and whatever furniture or street fitting is near enough to be picked up.
# Positions are at the base of the subject, in world space. Models are drawn in batches by draw().
extends Node3D

signal shot(origin:Vector3,destination:Vector3)
signal misfire(origin:Vector3)
signal havoc(points:float,pos:Vector3)
var jinxed:=false
signal siren(pos:Vector3)
signal crash(pos:Vector3,strength:float)

const Moves=preload("res://assets/people/moves.gd")
const Walkspace=preload("res://walkspace.gd")
const LANES=[Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]
const PHASE=9.5
const DOWN:=1e6  # seconds on the ground, for someone who will not get up
const LANE:=3.4   # from the middle of the street to the middle of a lane
const PARTS:=4
const ROOM:=5.5   # kept in front of a wreck, enough to pull out round it
const SEAT=.47 # how high the sitting clips hold the hips; spots give the height of the seat
const REPEAT=240.
const STREET_CAST=["female_adult_01","male_adult_02","business_female_01","male_adult_04","female_adult_05","business_male_01","female_adult_03","male_adult_10","delivery_male_01","female_adult_02","male_adult_03","business_male_04","female_adult_04","male_adult_06","female_adult_06","male_adult_07","sports_female_02","construction_male_03","female_adult_08","male_adult_09","business_female_03","female_adult_11","male_adult_12","sports_male_04","female_adult_12","male_adult_13","business_male_06","female_adult_13","male_adult_14","female_party_02","female_adult_15","male_adult_17","construction_male_07","male_adult_18"]
const ROLES={business=["business_female_01","business_male_01","business_female_02","business_male_02","business_female_03","business_male_04","business_female_04","business_male_05","business_male_06","business_male_07"],
	staff=["female_adult_02","male_adult_06","female_adult_11","male_adult_03","female_adult_05","male_adult_12","male_adult_17","female_adult_13"],
	medical=["medical_female_01","medical_male_01"],guard=["security_male_01"],police=["police_male_01","police_male_03","police_male_04","police_male_06"],swat=["police_male_02","police_female_01"],army=["military_male_01","military_male_03","military_male_04"],sport=["sports_female_02","sports_male_04"],
	party=["female_party_02","business_male_05","business_female_02","male_adult_14","female_adult_12"],
	home=["female_adult_01","male_adult_02","female_adult_04","male_adult_04","female_adult_08","male_adult_18","female_adult_15","male_adult_09"]}
# width, height, length; share of traffic
const AUTOS={compact=[1.77,1.54,2.75,2],urban=[1.95,1.56,4.4,5],taxi=[2.03,1.73,5.05,6],ace=[1.81,1.52,4.05,4],kiri10=[1.8,1.52,4.6,5],milano=[1.89,1.47,3.95,4],negotiator=[2.04,1.45,5.2,3],pickup=[1.79,1.76,4.95,4],riverside=[1.95,1.38,5.1,3],roadster=[1.87,1.12,3.85,2],sigil=[1.98,1.35,4.3,3],van=[2.37,2.08,4.95,4],lct07=[2.64,2.79,6.3,2],bus=[2.59,2.63,10.6,2],ambulance=[2.44,2.62,5.9,1],cop=[1.87,1.61,5.15,2],swatvan=[2.4,2.9,6.47,0],humvee=[2.2,1.95,5.08,0],tank=[3.66,2.5,7.9,0]}
const PAINT=["e8e8e6","16171a","9aa0a6","5d646c","24344f","6e1f22","c9c1b0","2f4a3c","3a6ea5","b8372f","d9d4c8","454038","7d8a94","c08a3a"]
# street and indoor items that can be lifted, thrown and dissolved
const LIFTABLE=["bench","bin","hydrant","recycle","ubox","hotdog","terrace","dumpster","crate","carton","cone","barrier","cans","can","planter","lamp","maple","stop","street","jersey","ac1","ac2","ac3","ac4",
	"armchair","barber","bed","bookcase","chair","clothes","dchair","dchair2","desk","drawer","dtable","exec","gbed","grocery","balls","rackgym","weights","benches","hospital","mcoffee","night","ochair","plant","rack","recliner","schair","shelf","sofa","sofa3","stool","tv","wshelf","wtable","cask","mcabinet","monitor","till","printer","goods"]
const CROWD=[66,104,150,184]
const INDOOR=[48,90,150,180]
const PATROL:=15   # 5 cruisers, 2 vans, 4 trucks, 2 tanks, and room for wrecks
const FIGHTERS:=28 # officers and soldiers, off the street until the wanted system calls them
const TRAFFIC=[24,35,47,56]
const PARKED=[28,54,80,108]
const DECK_CARS:=Vector2(250.,770.) # stretch of the bridge road where cars for the bridge turn up
const SPECK:=80. # someone this far off is a few pixels tall and may turn up in plain sight
const DECK_WALK:=Vector2(302.,718.)

class Citizen extends Node3D:
	var kind:String
	var slot:int
	var past:Transform3D   # where it was one update ago
	var past_frame:=0.
	var row:=-1            # its live pose in the last list
	var row_at:=-1
	var look:=0            # which model
	var radius:float
	var height:float
	var size:=1.
	var length:=4.4
	var width:=1.95
	var broken:=false
	var world_hold:=0 # statue, time reversal, pocket dimension (1–3)
	var start:=Vector3.ZERO
	var shade:=0.          # clothing seed for people
	var lit:=0.            # indoor light where they are
	var paint:=Color.WHITE
	var speed:=0.
	var top_speed:=0.
	var brake:=0.
	var heading:=Vector3.FORWARD
	var turning:=0.
	var wait:=0.
	var scared:=0.
	var danger:=Vector3.ZERO
	var order:=""
	var guard:=false
	var police:=false
	var owed:=0.             # time since this one was last updated
	var hostile:=false
	var strength:=2.
	var mode:=0.           # 0 calm, 1 afraid, 2 aiming, 3 thrown
	var free_fall:=false
	var sinking:=false
	var water_drift
	var airborne:=0.
	var vel:=Vector3.ZERO
	var buoyancy:=0.
	var point:=Vector3.ZERO
	var cooldown:=0.
	var damage_cd:=0.
	var reform:=1.
	var moved:=false
	var ragtime:=0.
	var out:=false         # down for good
	var hurt_at:=-9.
	var still:=-1          # row that keeps the pose of someone lying there
	var punch_t:=0.
	var punch_side:=1
	var grappling:=false
	var grappled:=false
	var recoil:=0.
	var rig=null
	var landing_y:=0.
	# a possessed body: 1 off the ground, 1 just landed, 1 about to go off
	var aloft:=0.
	var squat:=0.
	var hard:=0.
	var surge:=0.
	var wall_point:=Vector3.ZERO
	var wall_normal:=Vector3.ZERO
	var wall_time:=0.
	var balance:=false
	var impact_rank:=0.
	var wanted_speed:=0.
	var dodge:=Vector3.ZERO
	var host_input:=Vector3.ZERO
	var last_hit:int=-1
	var wear:=0.
	var fuse:=-1.
	var scorched:=false
	var smoke:=0.
	var jet:=0.
	var roll:=0.           # wheel angle
	var rest:=Vector2.ZERO # resting tilt after a tumble
	# Keep position at the bottom of the current vehicle hull, even when
	# inverted. The visual origin was authored on the wheel contact line.
	var hull_offset:=Vector3.ZERO
	var fit_key:=-1
	var fit_axes:=Basis.IDENTITY
	var spin:=Vector3.ZERO
	var sliding:=false
	var landed:=false
	var clearance_time:=0.
	var floor_hit_y:=-INF
	var floor_point:=Vector3.ZERO
	# Wide vehicles keep a hand's breadth further from the parked cars.
	func berth()->float:return minf(0.,1.05-width*.5)
	## Where a picture between two updates shows it. Anything that went further was put there.
	func between(f:float)->Transform3D:
		var t:=transform
		if f>=1. or past==t or past.origin.distance_squared_to(t.origin)>16.:return t
		return past.interpolate_with(t,f)
	func vehicle_transform()->Transform3D:
		return Transform3D(basis,position+hull_offset)
	# animation
	var table:Dictionary
	var gait:="walk"
	var clip:="idle"
	var frames:Array=[0,1,0.]
	var frame:=0.
	var was:=0
	var fade:=0.
	# a place to be, for people indoors and on benches
	var post:Dictionary={}
	var pooled:=false
	var path:Array[Vector3]=[]
	var aisle:Array[Vector3]=[]
	var check_at:=0.
	var door_gap:=0.
	var sidestep:=Vector3.ZERO
	var clear_step:=0.
	var sidestep_until:=0.
	# traffic
	var parked:=false
	var crossing:Array[Citizen]=[]
	var blocker:Citizen=null # the car that keeps this one from moving
	var close:Array[Citizen]=[]
	var company:Array[Citizen]=[] # people within arm's reach
	var swing:=0.          # sideways from the lane, to pass something
	var held:=0.           # seconds without getting anywhere
	var arc:Dictionary={}
	var turn_at:=1e9
	var pass_after:=0.
	# furniture
	var item:Object=null
	var base:=Basis.IDENTITY
	# the wanted system: patrol vehicles, and whoever climbs out of them
	var war:=false
	var collateral:=false  # keep patrol-caused damage out of the score, including delayed impacts
	var flung:=-9.         # when the player last sent it flying
	var model:=""
	var job:=""            # drive, hold
	var gap:=0.            # how short of the player it stops
	var slant:=0.
	var turret:=0.
	var aim:=-1.
	var pitch:=0.
	var retire:=0.
	var arm:=""
	var ride:Citizen=null
	var cover:Citizen=null
	var perch:=0.
	var duck:=0.
	var raised:=0. # how far the gun is up
	var burst:=0
	var jolt:=0.
	var grip:=Transform3D.IDENTITY

var targets:Array[Node3D]=[]
var people:Array[Citizen]=[]
var cars:Array[Citizen]=[]
var props:Array[Citizen]=[]
var units:Array[Citizen]=[]
var squad=null # wanted.gd
var fx:Node3D
var quality:=2:
	set(v):
		quality=v
		_resize()
var _city:Node3D
var _walkspace:Walkspace
var _rng:=RandomNumberGenerator.new()
var _clock:=0.
var _beat:=0
var _plans:=0
var halved:=false # moved every other update: what is spread over updates then takes half as many
var _walkers:={}
var _moving:Array[Citizen]=[]
var _kerb:={}
var _player:=Vector3(4,0,17)
# The simulation centre can follow a possessed pedestrian. Wanda's own body
# remains where she left it, with a different radius and height.
var _hero:CharacterBody3D
var _hero_radius:=0.
var _hero_top:=0.
var _hero_mid:=0.
var _combat:=false
var _ns:=true
var _alarm:=0.
var _alarm_point:=Vector3.ZERO
var _siren_time:=0.
var _dispatch_time:=0.
var _ai_delay:=0.
var _bind_delay:=0.
var _spot_delay:=0.
var _casting:PackedStringArray=[]
var _autos:PackedStringArray=[]
var _people_mm:Array=[]
var _car_mm:Array=[]
var _people_shade:Array=[]  # the coarsest model casts the shadow, whatever is on screen
var _car_shade:Array=[]
var _car_looks:Array[ShaderMaterial]=[]
var _chips:Array[MultiMesh]=[]
var _fragments:Array=[]
var _contacts:MultiMesh
var _beams:MultiMesh
var _crash_delay:=0.
var _emitter_time:=0.
var _spots:Array=[]          # places waiting for somebody
var reactive=preload("res://reactive.gd").new()
var vehicle_motion=preload("res://vehicle_motion.gd").new()
var _impacted:Array[Citizen]=[]
var _view:Camera3D
var _seat_kinds:Dictionary={}
var _home:=Vector3.INF
var _lamps:=[]          # [spot in front, red glow behind] for the nearest cars
var dusk:=0.

func set_view(cam:Camera3D):
	_view=cam

func set_hero(body:CharacterBody3D):
	_hero=body
	var holder:=body.get_child(0) as CollisionShape3D
	var capsule:=holder.shape as CapsuleShape3D
	_hero_radius=capsule.radius
	_hero_mid=holder.position.y
	_hero_top=_hero_mid+capsule.height*.5

# Padded frustum. Candidate and source both need to be out of frame, even
# when the player is looking back, straight down or through a shop window.
func _in_view(pos:Vector3,radius:float=1.2)->bool:
	if not is_instance_valid(_view) or not _view.is_inside_tree():return false
	var local:=_view.to_local(pos)
	if local.z>radius:return false
	var size:=_view.get_viewport().get_visible_rect().size
	var aspect:=size.x/maxf(1.,size.y)
	var half_y:=tan(deg_to_rad(_view.fov)*.5)*(maxf(0.,-local.z)+radius)
	if _view.keep_aspect==Camera3D.KEEP_WIDTH:half_y/=maxf(.1,aspect)
	return absf(local.x)<half_y*aspect+radius and absf(local.y)<half_y+radius

func _busy(a:Citizen)->bool:
	if a.sinking and (a.parked or a.position.distance_squared_to(_player)<10000.):return true
	return a.world_hold!=0 or a.grappled or a.order in ["possess","grapple"] or a.free_fall or a.buoyancy>0.

func _watched(a:Citizen)->bool:
	if not a.visible or a.broken or not is_instance_valid(_view):return false
	var reach:float=(150. if a.kind=="person" else 250.)*[.6,.8,1.,1.25][quality]+4.
	if a.position.distance_squared_to(_view.global_position)>reach*reach:return false
	return _in_view(a.position+Vector3.UP*a.height,1.4 if a.kind=="person" else a.length*.5+1.)

func build(city:Node3D):
	_city=city
	city.kit.relinquish.connect(_unbind)
	city.kit.hurl.connect(impulse)
	city.kit.reset_link.connect(_bind)
	_walkspace=city.kit.walkspace
	for name_ in ["terrace","bench","dchair","dchair2","chair","schair","stool","barber","armchair","sofa","sofa3","recliner","ochair"]:
		if city.kit.names.has(name_):_seat_kinds[city.kit.names[name_]]=true
	_rng.seed=2409917
	_models()
	for i in CROWD[3]+INDOOR[3]+FIGHTERS:
		var a:=_unit("person",i)
		a.pooled=i>=CROWD[3] and i<CROWD[3]+INDOOR[3]
		a.guard=i>=CROWD[3]+INDOOR[3]
		a.radius=.34
		a.height=.93
		a.shade=.01 if a.guard else _rng.randf()
		_cast(a,ROLES.police[i%ROLES.police.size()] if a.guard else STREET_CAST[i%STREET_CAST.size()])
		a.size=_rng.randf_range(.94,1.04)
		a.top_speed=_rng.randf_range(1.05,1.62)
		a.cooldown=_rng.randf_range(.5,2.4)
		a.gait=["walk","walk2","walk3","stroll","brisk"][_rng.randi_range(0,4)]
		people.append(a)
		if a.pooled or a.guard:a.visible=false
		else:a.visible=_spawn_ped(a,true)
	var mix:=[]
	for name_ in _autos:
		for k in AUTOS[name_][3]:mix.append(_autos.find(name_))
	for i in TRAFFIC[3]:
		var a:=_unit("car",i)
		_garage(a,_autos.find("cop") if i in [5,11] else mix[(i*17+3)%mix.size()])
		a.top_speed=_rng.randf_range(8.6,13.)
		_spawn_car(a,true)
		cars.append(a)
	var lots:=[]
	for x in range(-2,2):
		for z in range(-2,2):
			for axis in [Vector3.RIGHT,Vector3.BACK]:
				for side in [-1.,1.]:
					for k in 5:
						if _rng.randf()<.54:lots.append([Vector3(x*60.,0,z*60.)+axis*(17.2+k*6.2)+axis.cross(Vector3.UP)*side*5.93,axis*side])
	# nearest the start first, so lower settings thin out the far kerbs
	lots.sort_custom(func(p,q):return p[0].length_squared()<q[0].length_squared())
	for i in mini(PARKED[3],lots.size()):
		var a:=_unit("car",TRAFFIC[3]+i)
		var kind:=0
		while true:
			kind=mix[_rng.randi_range(0,mix.size()-1)]
			if not _autos[kind] in ["bus","ambulance","cop","lct07"]:break
		_garage(a,kind)
		a.parked=true
		a.start=lots[i][0]+Vector3.UP*city.ROAD_Y
		a.heading=lots[i][1]
		a.position=a.start
		a.rotation.y=_yaw(a.heading)
		cars.append(a)
		_walkspace.vehicle(a)
	for i in PATROL:
		var a:=_unit("car",TRAFFIC[3]+PARKED[3]+i)
		_garage(a,_autos.find("cop"))
		a.war=true
		a.visible=false
		cars.append(a)
	for i in 84:
		var a:=_unit("prop",i)
		a.visible=false
		props.append(a)
	for s in city.spots:
		s.taken=null
		_spots.append(s)
	city.opened.connect(_furnish)
	city.closed.connect(_vacate)
	for g in city.buildings:
		if g.ground:_furnish(g.ground)
	_build_fragments()
	_build_contacts()
	# a readable start: a few passers-by near the crossing
	for i in 8:
		var a:=people[i*3]
		var mark:=Vector3([8.89,-9.15,9.5,-8.91,8.63,-9.35,9.49,-8.91][i],0,[10.4,16.,4.,-12.,-16.,-22.,27.,8.8][i])
		if _walkspace.sweep(mark,Vector3.ZERO,a.radius)!=Vector3.ZERO:continue
		a.position=mark
		a.heading=Vector3.FORWARD if i%3 else Vector3.BACK
		a.rotation.y=_yaw(a.heading)
		a.turning=1.
	_city.set_signal(_ns)
	_resize()
	_bind_props(true)
	_fill_spots(true)

# ---- models ----

func _models():
	for who in STREET_CAST:_casting.append(who)
	for role in ROLES:
		for who in ROLES[role]:
			if not who in _casting:_casting.append(who)
	var shader:=preload("res://shaders/crowd.gdshader")
	var bones:={f=load("res://assets/people/moves_f.res"),m=load("res://assets/people/moves_m.res")}
	reactive.setup(bones.f,bones.m)
	for who in _casting:
		for lod in 3:
			var mat:=ShaderMaterial.new()
			mat.shader=shader
			mat.set_shader_parameter("moves",bones.f if "female" in who else bones.m)
			mat.set_shader_parameter("live_bones",reactive.texture)
			mat.set_shader_parameter("look",load("res://assets/people/%s_t.res"%who))
			mat.set_shader_parameter("cut",.4 if lod==0 else 0.)
			_people_mm.append(_batch(load("res://assets/people/%s_%d.res"%[who,lod]),4,mat,false))
			if lod==2:_people_shade.append(_shade(_people_mm[-1][0].mesh,mat))
	for name_ in AUTOS:
		vehicle_motion.load_model(_autos.size(),name_,AUTOS[name_][2])
		_autos.append(name_)
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://shaders/car.gdshader")
		mat.set_shader_parameter("look",load("res://assets/cars/%s_t.res"%name_))
		mat.set_shader_parameter("half_length",AUTOS[name_][2]*.5)
		_car_looks.append(mat)
		for lod in 2:_car_mm.append(_batch(load("res://assets/cars/%s_%d.res"%[name_,lod]),4,mat,false))
		_car_shade.append(_shade(_car_mm[-1][0].mesh,mat))

func _shade(mesh:Mesh,mat:Material)->Array:
	var b:=_batch(mesh,4,mat,true)
	b[2].cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return b

func _batch(mesh:Mesh,count:int,mat:Material,shadow:bool)->Array:
	var node:=MultiMeshInstance3D.new()
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_custom_data=true
	m.use_colors=true
	m.mesh=mesh
	m.instance_count=count
	m.visible_instance_count=0
	node.multimesh=m
	node.material_override=mat
	node.visible=false
	node.custom_aabb=AABB(Vector3(-900,-60,-900),Vector3(2500,600,1800))
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return [m,0,node]

func _put(batch:Array,xf:Transform3D,data:Color,tint:Color):
	var m:MultiMesh=batch[0]
	var i:int=batch[1]
	batch[1]=i+1
	if i>=m.instance_count:return # draw() makes room for the next frame
	m.set_instance_transform(i,xf)
	m.set_instance_custom_data(i,data)
	m.set_instance_color(i,tint)

func _cast(a:Citizen,who:String):
	a.look=_casting.find(who)
	a.table=Moves.F if "female" in who else Moves.M
	a.frames=a.table[a.clip]
	a.frame=fmod(a.frame,a.frames[1])
	if who.get_slice("_",0) in ["police","security","medical","construction","delivery"]:a.shade=.01

func _garage(a:Citizen,kind:int):
	var name_:=_autos[kind]
	var s:Array=AUTOS[name_]
	a.look=kind
	a.length=s[2]
	a.width=s[0]
	a.radius=1.31
	a.height=s[1]*.5
	a.police=name_ in ["cop","swatvan"]
	a.paint=Color(PAINT[_rng.randi_range(0,PAINT.size()-1)]).srgb_to_linear()
	a.shade=_rng.randf()

func _unit(kind:String,i:int)->Citizen:
	var a:=Citizen.new()
	a.name=kind+"_"+str(i)
	add_child(a)
	a.kind=kind
	a.slot=i
	a.set_meta("kind",kind)
	a.set_meta("broken",false)
	a.set_meta("hostile",false)
	a.set_meta("wrecked",false)
	targets.append(a)
	units.append(a)
	return a

## Lower settings simply send some of them home.
func _resize():
	if people.is_empty():return
	for i in people.size():
		var a:=people[i]
		if a.guard or _busy(a):continue
		if a.pooled:
			if i-CROWD[3]>=INDOOR[quality] and a.visible:_retire(a)
		elif i>=CROWD[quality]:a.visible=false
		elif not a.visible:a.visible=_spawn_ped(a,false)
	for i in cars.size():
		var a:=cars[i]
		if _busy(a) or a.war:continue
		var on:bool=i<TRAFFIC[quality] if not a.parked else i-TRAFFIC[3]<PARKED[quality]
		if a.parked and _car_spawn_closed(a.position):on=false
		if on and not a.visible and not a.parked:on=_spawn_car(a,false)
		a.visible=on
		_walkspace.vehicle(a)

# ---- animation ----

func _play(a:Citizen,name_:String,blend:=.22):
	if name_=="run" and not a.guard and a.mode!=3:
		name_="injured_run" if a.strength<=1. and not a.out else "civilian_run"
	if a.clip==name_:return
	a.was=a.frames[0]+int(a.frame)
	a.fade=1.
	a.set_meta("blend",blend)
	var keep:float=a.frame/a.frames[1]
	var moving:bool=a.frames[2]>0.
	a.clip=name_
	a.frames=a.table[name_]
	# keep step when changing gait; otherwise start anywhere, so no two people move in unison
	a.frame=(keep if moving and a.frames[2]>0. else _rng.randf())*a.frames[1]
	a.past_frame=a.frame

func _animate(a:Citizen,dt:float):
	var rate:=1.
	if a.frames[2]>0.:rate=clampf(a.speed/(a.frames[2]*a.size),.35,1.9) if a.mode!=3. and not a.post.has("pos") else 1.
	var foot_before:bool=a.frame<a.frames[1]*.5
	a.frame=fposmod(a.frame+dt*Moves.FPS*rate,a.frames[1])
	if a.frames[2]>0. and a.speed>.5 and not a.free_fall and foot_before!=(a.frame<a.frames[1]*.5):
		if a.position.y<-.9:_city.prints.step(a.position,a.heading,1. if foot_before else -1.,.29*a.size)
		if a.order=="possess":
			_city.queue_sound("indoor" if a.lit>.3 else "step",a.position,.44,.9)
		elif a.position.distance_squared_to(_player)<81.:
			_city.queue_sound("passerby",a.position,.24 if a.speed>3. else .16,clampf(1./a.size,.81,1.12))
	if a.fade>0.:a.fade=maxf(0.,a.fade-dt/float(a.get_meta("blend",.22)))

## Writes everything near and in front of the lens into the instance buffers.
## Before an update moves them.
func remember():
	for list in [people,cars]:
		for a in list:
			a.past=a.transform
			a.past_frame=a.frame

var part:=1. # where the picture lies between the last two updates
var _drawn:=0
## Pictures that share an update also share its live poses.
func draw(cam:Camera3D,fresh:=true):
	var eye:=cam.global_position
	var framed:bool=_city.kit._framed
	var ahead:=-cam.global_basis.z
	var cone:=cos(minf(deg_to_rad(cam.fov)*.5*1.95+.12,1.5))
	var all:=[_people_mm,_car_mm,_people_shade,_car_shade]
	for list in all:
		for b in list:b[1]=0
	var q:float=[.6,.8,1.,1.25][quality]*(.86 if fight_lod else 1.)
	var contact:=0
	var beam:=0
	var near:=[]
	if squad:squad.open()
	if fresh:
		_drawn+=1
		reactive.begin()
	for a in people:
		if a.broken or not a.visible:continue
		var to:=a.position-eye
		var d:=to.length()
		if d>150.*q:continue
		if d>7. and to.dot(ahead)<d*cone-1.2:continue
		if framed and d<30.:
			var body:=AABB(Vector3(-.4,0.,-.4),Vector3(.8,1.88,.8)*a.size)
			if _city.kit.covers_subject(eye,a.between(part)*body):continue
		var lod:=0 if d<9.*q else (1 if d<30.*q else 2)
		var f:=a.frames
		var data:Color
		if a.fade>0.:data=Color(a.was,f[0]+int(a.frame),1.-a.fade*a.fade*(3.-2.*a.fade),a.shade)
		else:
			var ran:=a.frame-a.past_frame
			var now:=a.frame-ran*(1.-part) if ran>0. and ran<4. else a.frame
			var i:=int(now)
			data=Color(f[0]+i,f[0]+(i+1)%int(f[1]),now-i,a.shade)
		data.a+=2.*ceilf(a.lit*2.)
		if a.world_hold==1:data.a+=8.
		var xf:=a.between(part)
		var foot:=xf.origin
		if a.surge>0.:data.a+=16.*ceilf(a.surge*8.)
		var armed:bool=a.hostile and a.arm!="" and d<90.*q
		if armed or a.rig or a.aloft>0. or a.punch_t>0. or a.grappling or a.grappled or a.recoil>0. or a.still>=0:
			var frame=f[0]+int(a.frame)
			var live:=a.row if !fresh and a.row_at==_drawn else -1
			if fresh:
				live=reactive.render(a,"female" in _casting[a.look],frame)
				a.row=live
				a.row_at=_drawn
			if live>=0:
				data.r=frame
				data.g=live
				if a.rig:
					xf.basis=a.rig.face
					data.b=a.rig.weight
				else:
					data.b=smoothstep(0.,1.,a.aloft) if a.aloft>0. else 1. if a.grappling or a.grappled or armed else maxf(smoothstep(0.,.095,a.punch_t),smoothstep(0.,.14,a.recoil))
				if armed and not a.rig and a.recoil<=0.:squad.hold(a,xf*a.grip)
		xf.basis=xf.basis.scaled(Vector3.ONE*maxf(.01,a.size*smoothstep(0.,1.,a.reform)))
		_put(_people_mm[a.look*3+lod],xf,data,Color.WHITE)
		if d<34.*q and a.lit==0.:_put(_people_shade[a.look],xf,data,Color.WHITE)
		if d<42. and a.mode!=3. and not a.post.get("seat",false):
			_contacts.set_instance_transform(contact,Transform3D(Basis.from_scale(Vector3(1.05,1.,1.05)),foot+Vector3.UP*.022))
			contact+=1
	if fresh:reactive.finish()
	for a in cars:
		if a.broken or not a.visible:continue
		var to:=a.position-eye
		var d:=to.length()
		if d>250.*q:continue
		if d>14. and to.dot(ahead)<d*cone-4.:continue
		var xf:=a.between(part)
		var foot:=xf.origin
		var turn:=atan2(xf.basis.z.x,xf.basis.z.z)
		xf.origin+=a.hull_offset
		if framed and d<30.:
			var hull:=AABB(Vector3(-a.width*.5,0.,-a.length*.5),Vector3(a.width,a.height*2.,a.length))
			if _city.kit.covers_subject(eye,xf*hull):continue
		if a.reform<1.:xf.basis=xf.basis.scaled(Vector3.ONE*maxf(.01,smoothstep(0.,1.,a.reform)))
		var lit:=1. if a.parked else 0.
		var data:=Color(a.roll,a.wear,a.mode if a.mode<2. else 0.,a.brake-lit)
		_put(_car_mm[a.look*2+(0 if d<20.*q else 1)],xf,data,a.paint)
		if d<75.*q:_put(_car_shade[a.look],xf,data,a.paint)
		if a.war:squad.turret(a,xf,data,d>28.*q)
		if d<60. and not a.free_fall:
			_contacts.set_instance_transform(contact,Transform3D(Basis(Vector3.UP,turn).scaled_local(Vector3(AUTOS[_autos[a.look]][0]*1.7,1.,a.length*1.3)),foot+Vector3.UP*.02))
			contact+=1
		var shining:bool=dusk>.25 and not a.parked and a.wear<.6 and not a.free_fall and a.basis.y.y>.8
		if shining and d<46.:near.append([d,foot,a])
		if shining and d<130. and beam<_beams.instance_count:
			_beams.set_instance_transform(beam,Transform3D(Basis(Vector3.UP,turn).scaled_local(Vector3(4.6,1.,11.)),foot+a.heading*(a.length*.5+4.6)+Vector3.UP*.028))
			beam+=1
	if squad:squad.close()
	_shine(near)
	_contacts.visible_instance_count=contact
	_beams.visible_instance_count=beam
	for list in all:
		for b in list:
			b[0].visible_instance_count=mini(b[1],b[0].instance_count)
			b[2].visible=b[1]>0
			if b[1]>b[0].instance_count:
				b[0].instance_count=b[1]*2
				b[0].visible_instance_count=0
	for m in _car_looks:m.set_shader_parameter("clock",_clock)

## The nearest cars on the road really light what is in front of them, and glow red behind.
func _shine(near:Array):
	near.sort_custom(func(a,b):return a[0]<b[0])
	for i in _lamps.size():
		var on:bool=i<near.size() and i<[0,2,4,6][quality]
		for l in _lamps[i]:l.visible=on
		if !on:continue
		var car=near[i][2]
		var fade:float=dusk*(1.-smoothstep(28.,46.,near[i][0]))
		var ahead:Vector3=car.heading*car.length*.5
		var front:SpotLight3D=_lamps[i][0]
		front.look_at_from_position(near[i][1]+ahead*1.02+Vector3.UP*.72,near[i][1]+ahead+car.heading*9.+Vector3.UP*.1)
		front.light_energy=5.*fade
		var back:OmniLight3D=_lamps[i][1]
		back.position=near[i][1]-ahead*1.38+Vector3.UP*.6
		back.light_energy=(.45+1.6*clampf(car.brake,0.,1.))*fade

func _build_lamps():
	for i in 6:
		var front:=SpotLight3D.new()
		front.spot_range=20.
		front.spot_angle=34.
		front.spot_attenuation=1.1
		front.spot_angle_attenuation=1.6
		front.light_color=Color(1.,.9,.74)
		var back:=OmniLight3D.new()
		back.omni_range=3.6
		back.light_color=Color(1.,.1,.05)
		for l:Light3D in [front,back]:
			l.visible=false
			l.light_volumetric_fog_energy=0.
			l.light_specular=.4
			add_child(l)
		_lamps.append([front,back])

func set_dusk(v:float):
	dusk=v
	for m in _car_looks:m.set_shader_parameter("dusk",v)

func _build_contacts():
	_build_lamps()
	# Soft contact darkening keeps soles and tyres on the ground where no direct sun reaches.
	for k in 2:
		var falloff:=Gradient.new()
		falloff.colors=PackedColorArray([Color(1.,1.,1.,.55),Color(1.,1.,1.,.34),Color(1.,1.,1.,.0)])
		falloff.offsets=PackedFloat32Array([0.,.44,1.])
		var texture:=GradientTexture2D.new()
		texture.gradient=falloff
		texture.fill=GradientTexture2D.FILL_RADIAL
		texture.width=64
		texture.height=64
		texture.fill_from=Vector2(.5,.5)
		texture.fill_to=Vector2(.5,1.)
		var material:=StandardMaterial3D.new()
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color=Color("0b0b12") if k==0 else Color(1.,.86,.62,.2)
		material.albedo_texture=texture
		if k==1:material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		var plane:=PlaneMesh.new()
		plane.size=Vector2.ONE
		var m:=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.mesh=plane
		m.instance_count=units.size() if k==0 else 48
		m.visible_instance_count=0
		var node:=MultiMeshInstance3D.new()
		node.multimesh=m
		node.material_override=material
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=AABB(Vector3(-900,-60,-900),Vector3(2500,600,1800))
		add_child(node)
		if k==0:_contacts=m
		else:_beams=m

# ---- placing people and cars ----

func _yaw(direction:Vector3)->float:
	return atan2(-direction.x,-direction.z)

func _flat(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z)

func _reset(a:Citizen):
	a.world_hold=0
	a.sinking=false
	a.water_drift=null
	a.collateral=false
	a.flung=-9.
	if a.kind=="car":vehicle_motion.reset(a)
	reactive.release(a)
	a.out=false
	a.rig=null
	a.balance=false
	a.wall_time=0.
	a.punch_t=0.
	a.grappled=false
	a.grappling=false
	a.recoil=0.
	a.ragtime=0.
	a.free_fall=false
	a.airborne=0.
	a.buoyancy=0.
	a.moved=false
	a.vel=Vector3.ZERO
	a.mode=0.
	a.rest=Vector2.ZERO
	a.broken=false
	a.set_meta("broken",false)
	a.reform=1.
	a.lit=0.

## How much of the bridge the player can take in: 0 from the middle of town, 1 on it.
func _bridge_near(from:float)->float:
	return 1.-smoothstep(40.,from,Vector2(maxf(absf(_player.x-510.)-198.,0.),_player.z).length())

func _on_bridge(a:Citizen,span:Vector2)->bool:
	return a.position.x>span.x and a.position.x<span.y and absf(a.position.z)<12.

## Nobody sees something turn up there: too far to be drawn, outside the picture, or behind a building.
func _out_of_sight(p:Vector3,radius:float,reach:float)->bool:
	if not is_instance_valid(_view):return true
	var eye:=_view.global_position
	if p.distance_squared_to(eye)>reach*reach or not _in_view(p,radius):return true
	var side:=(p-eye).cross(Vector3.UP).normalized()*radius
	for to:Vector3 in [p+side,p-side,p+Vector3.UP*.8]:
		if _city._ray(eye,to).is_empty():return false
	return true

## Sends people and cars that nobody sees over to the bridge as the player gets near it, and back to the streets later.
func _fill_bridge():
	for list in [people,cars]:
		var walk:bool=list==people
		if not walk and _city.burnt:continue
		var span:=DECK_WALK if walk else DECK_CARS
		var room:int=(CROWD if walk else TRAFFIC)[quality]
		var want:=roundi(room*(.36 if walk else .75)*_bridge_near(200. if walk else 330.))
		if want==0:continue
		var pick:Citizen=null # the one furthest from the player, one a call
		var far:=0.
		for a:Citizen in list:
			if a.pooled or a.guard or a.parked or a.war or a.slot>=room or a.order!="":continue
			if a.visible and _on_bridge(a,span):
				want-=1
				continue
			var d:=a.position.distance_squared_to(_player) if a.visible else 1e9
			if d>far and not _busy(a) and not _watched(a):
				far=d
				pick=a
		if want>0 and pick and (_spawn_ped(pick,false,true) if walk else _spawn_car(pick,false,false,true)):pick.visible=true

func _spawn_ped(a:Citizen,initial:bool,bridge:=false)->bool:
	if not bridge and _in_ruins(_player):return false
	if not initial and (_busy(a) or _watched(a)):return false
	var base:=_flat(_player)
	var rmax:=94. if initial else 104.
	var rmin:=19. if initial else 40. # out of sight is enough
	var found:=false
	for trial in 36:
		var d:Vector3=LANES[_rng.randi_range(0,3)]
		var side:=d.cross(Vector3.UP)
		var lane:=clampf(roundf((base.dot(side)+_rng.randf_range(-rmax,rmax))/60.)*60.,_span(side).x-_span(side).y+12.,_span(side).x+_span(side).y-12.)
		var along:=clampf(base.dot(d)+_rng.randf_range(-rmax,rmax),_span(d).x-_span(d).y+5.,_span(d).x+_span(d).y-5.)
		var p:=d*along+side*(lane+_rng.randf_range(8.58,9.63)*(-1 if _rng.randf()<.5 else 1))
		if bridge:
			d=Vector3.RIGHT*signf(_rng.randf()-.5)
			p=Vector3(_rng.randf_range(DECK_WALK.x,DECK_WALK.y),0.,_rng.randf_range(8.5,10.4)*signf(_rng.randf()-.5))
			p.y=_city.street_y(p.x,p.z)
			if p.distance_squared_to(_player)>240.*240. or not _out_of_sight(p+Vector3.UP,1.5,SPECK):continue
		else:
			if p.distance_to(base)<rmin:continue
			if not initial and (p.distance_to(base)>rmax or not _out_of_sight(p+Vector3.UP,1.2,SPECK)):continue
		if _in_ruins(p) or _city.building_at(p.x,p.z,.38):continue
		if _walkspace.sweep(p,Vector3.ZERO,a.radius+.05)!=Vector3.ZERO:continue
		var clear:=true
		for other in people:
			if other!=a and other.visible and not other.broken and p.distance_squared_to(other.position)<1.:
				clear=false
				break
		if not clear:continue
		a.heading=d
		a.position=p
		found=true
		break
	if not found:return false
	_reset(a)
	a.position.y=_city.street_y(a.position.x,a.position.z)
	a.rotation=Vector3(0,_yaw(a.heading),0)
	a.speed=a.top_speed
	a.wait=0.
	a.order=""
	a.strength=2.
	a.scared=0.
	a.ragtime=0.
	a.path.clear()
	a.owed=0.
	a.sidestep_until=0.
	a.dodge=Vector3.ZERO
	a.host_input=Vector3.ZERO
	a.aloft=0.
	a.squat=0.
	a.surge=0.
	a.turning=0.
	if not initial:_play(a,a.gait)
	a.fade=0.
	return true

func _car_spawn_closed(p:Vector3)->bool:
	return _in_ruins(p) or (_city.burnt and _city.on_deck(p.x,p.z))

func _spawn_car(a:Citizen,initial:bool,respond:bool=false,bridge:=false)->bool:
	if bridge and _city.burnt:return false
	if not bridge and _in_ruins(_alarm_point if respond else _player):return false
	if not initial and (_busy(a) or _watched(a)):return false
	if not initial and _hero and a.visible and not a.broken and a.position.distance_squared_to(_hero.position)<49.:return false
	var base:=_flat(_alarm_point if respond else _player)
	var chosen:=Vector3.ZERO
	var best:=-1.
	var direction:=Vector3.FORWARD
	for trial in 26:
		var d:Vector3=LANES[_rng.randi_range(0,3)]
		var lane:=d.cross(Vector3.UP)
		var rail:=clampf(roundf((base.dot(lane)+(_rng.randf_range(-96.,96.) if not respond else 0.))/60.)*60.,_span(lane).x-_span(lane).y+12.,_span(lane).x+_span(lane).y-12.)
		var along:=_rng.randf_range(-118.,110.) if initial else -_rng.randf_range(95.,140.)
		if respond:along=-_rng.randf_range(57.,79.)
		var length:=base.dot(d)+along
		if bridge:
			d=Vector3.RIGHT*signf(_rng.randf()-.5)
			lane=d.cross(Vector3.UP)
			rail=0.
			length=_rng.randf_range(DECK_CARS.x,DECK_CARS.y)*d.x
		var p:=d*length+lane*(rail+LANE+a.berth())
		p.y=_city.street_y(p.x,p.z) # the bridge deck is far above the streets
		if absf(length-_span(d).x)>_span(d).y-22. and not (absf(d.x)>.5 and _city.on_deck(p.x,p.z)):continue
		if _car_spawn_closed(p) or bridge and p.distance_squared_to(_player)>340.*340.:continue
		if not initial and (not _out_of_sight(p+Vector3.UP*a.height,a.length*.5+1.,254.*[.6,.8,1.,1.25][quality]) or p.distance_squared_to(_player)<24.*24.):continue
		if initial and cars.size()<4:
			p=[Vector3(-3.4,0,-17),Vector3(3.4,0,-14),Vector3(23.,0,-3.4),Vector3(-19.,0,3.4)][cars.size()]
			p.y=_city.street_y(p.x,p.z)
			d=[Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT][cars.size()]
		if _hero and p.distance_squared_to(_hero.position)<49.:continue
		var clearance:=400.
		for w in people:
			if w.visible and not w.broken and w.position.distance_squared_to(p)<49.:
				var diff:=w.position-p
				if absf(diff.dot(d))<a.length*.5+w.radius and absf(diff.dot(d.cross(Vector3.UP)))<a.width*.5+w.radius:
					clearance=0.
					break
		if clearance==0.:continue
		var next:=fposmod(-p.dot(d),60.)
		# not on a junction, nor too close before one to stop for its light. The first four have set places
		if next<(9. if respond or initial and cars.size()<4 else 18.)+a.length*.5 or next>51.-a.length*.5:continue
		for car in cars:
			if car==a or car.broken or not car.visible or car.parked and not car.moved:continue
			var space:=p.distance_to(car.position)
			clearance=minf(clearance,space*space if space>(a.length+car.length)*.5+3. else 0.)
		if clearance==0.:continue
		if initial and p.distance_squared_to(base)<200.:clearance=0.
		if clearance>best:
			best=clearance
			chosen=p
			direction=d
		if clearance>150.:break
	if best<0. or (not initial and best<64.) or _car_spawn_closed(chosen):return false
	_reset(a)
	a.position=chosen
	a.heading=direction
	a.rotation=Vector3(0,_yaw(direction),0)
	a.speed=a.top_speed
	a.wanted_speed=a.top_speed
	a.arc={}
	a.swing=a.berth()
	a.held=0.
	a.turn_at=1e9
	a.pass_after=0.
	a.crossing.clear()
	a.blocker=null
	a.close.clear()
	_walkspace.vehicle(a)
	_mend(a)
	a.brake=0.
	return true

func _mend(a:Citizen):
	a.wear=0.
	a.fuse=-1.
	a.scorched=false
	a.smoke=0.
	a.set_meta("wrecked",false)

# Parked cars sit on a repeating lattice, so the same kerbs are full wherever you look.
func _scatter_parked():
	for a in cars:
		if not a.parked or a.free_fall or a.buoyancy>0. or a.world_hold!=0:continue
		var pos:=a.start
		pos.x+=roundf((_player.x-pos.x)/REPEAT)*REPEAT
		pos.z+=roundf((_player.z-pos.z)/REPEAT)*REPEAT
		if _car_spawn_closed(pos):
			# The repeating parking layout must not move a live car onto a ruined kerb.
			if a.visible and _car_spawn_closed(a.position):_retire_ruins(a)
			continue
		if pos!=a.start:
			if a.sinking and a.position.distance_squared_to(_player)<10000.:continue
			if _watched(a) or _in_view(pos+Vector3.UP,a.length*.5+1.):continue
			if _hero and (pos.distance_squared_to(_hero.position)<49. or a.position.distance_squared_to(_hero.position)<49.):continue
			a.start=pos
			a.visible=a.slot-TRAFFIC[3]<PARKED[quality]
			_reset(a)
			_mend(a)
			a.position=pos
			a.rotation=Vector3(0,_yaw(a.heading),0)
			a.broken=_city.inland(pos.x,pos.z)<10.
			a.set_meta("broken",a.broken)
			_walkspace.vehicle(a)

# ---- people with somewhere to be ----

func _furnish(level:Object):
	for s in level.spots:
		if s.has("broken"):continue
		s.taken=null
		_spots.append(s)
	# When arriving by teleport, a shop can be assembled right beside the
	# camera. Seat its initial occupants in the same frame as the furniture,
	# before the room has ever been drawn. Never do this for a blasted room.
	if level.street and _clock>0. and not level.g.damaged and level.rect.grow(_city.LIVE_IN[quality]+2.).has_point(Vector2(_player.x,_player.z)):
		_fill_spots(false,level)
	_spot_delay=0.

func _vacate(level:Object):
	for a in people:
		if a.post.has("floor") and a.post.floor==level:
			if _busy(a) or _watched(a) or a.position.distance_squared_to(_player)<40.*40.:
				_stand(a)
				a.lit=0.
				a.path.clear()
				if not _busy(a) and not level.street:
					a.free_fall=true
					a.vel=Vector3.ZERO
			else:_retire(a)
	_spots=_spots.filter(func(s):return not s.has("floor") or s.floor!=level)

# Bind each sitting marker once to its actual original chair. Using the home
# transform prevents another passing or overturned chair taking its place.
func _spot_intact(s:Dictionary)->bool:
	if s.get("broken",false):return false
	if s.has("floor") and (s.floor.dead or not s.floor.g or s.floor.g.lost):return false
	if not s.get("seat",false):return true
	if not s.has("support"):
		var best:=.68*.68
		var items:Array=s.floor.items if s.has("floor") else _city.kit.near(s.pos,1.1)
		var nearest:Object=null
		for it in items:
			if not _seat_kinds.has(it.kind):continue
			if not s.has("floor") and it.kind not in [_city.kit.names.bench,_city.kit.names.terrace]:continue
			var diff:Vector3=s.pos-it.home.origin
			if diff.y<.25 or diff.y>.85:continue
			var d:=diff.x*diff.x+diff.z*diff.z
			if d<best:
				nearest=it
				best=d
		if not nearest:return false
		s.support=nearest
	var support:Object=s.support
	return not (support.gone or support.shattered or support.moved or support.loose)

func _leave_post(a:Citizen):
	if a.post.is_empty():return
	if a.post.get("support"):_city.kit.seat_use(a.post.support,-1)
	a.post.taken=null
	a.post={}

func _retire(a:Citizen):
	if _busy(a):return
	_leave_post(a)
	a.path.clear()
	a.visible=false
	a.order=""
	a.hostile=false
	a.set_meta("hostile",false)
	_reset(a)
	a.position=Vector3(0,-50,0)

## A falling body can be held above the bay. Only a released body entering
## the water starts a splash and leaves the normal collision simulation.
func sink(a:Citizen,old:Vector3)->bool:
	var contact:=a.position
	if contact.y>_city.SEA:
		# The uphill wheel can stop a broad hull a little above the waterline
		# while its centre is already over wet sand. Require actual contact.
		if a.kind!="car" or not is_finite(a.floor_hit_y) or contact.y>_city.SEA+.25:return false
		contact.y=_city.SEA
	var size:=clampf(.42+a.radius*.38+a.vel.length()*.015,.45,1.65)
	var floatable:=a.kind=="car" or a.item!=null
	if not _city.enter_water(old,contact,size,floatable):return false
	if a.order=="possess" and squad:squad.g.magic.unhost()
	a.sinking=true
	a.vel=Vector3(a.vel.x*.18,minf(a.vel.y,-3.),a.vel.z*.18)
	if a.item:_carry(a)
	if floatable:
		var box:AABB=_city.kit.bounds_of(a.item) if a.item else a.vehicle_transform()*vehicle_motion.bounds(a)
		a.water_drift=_city.shore_drift(a.position,box.size.y)
		a.position.y+=maxf(0.,_city.SEA-.16-box.position.y)
		if a.item:_carry(a)
	_leave_post(a)
	a.path.clear()
	a.order=""
	a.hostile=false
	a.set_meta("hostile",false)
	a.smoke=0.
	a.fuse=-1.
	a.balance=false
	_grid_fresh=false
	return true

func _submerge(a:Citizen,dt:float):
	var drift=a.water_drift
	if drift:
		var local:AABB=_city.kit.local_bounds(a.item) if a.item else vehicle_motion.bounds(a)
		if not drift.settled:
			if not a.item:
				# Ease onto the nearest side and pitch with the sloping seabed.
				var upright:=Basis(Vector3.UP,a.rotation.y)*Basis(Vector3.BACK,roundf(a.rotation.z/(PI*.5))*PI*.5)
				if not drift.floating:
					var normal:Vector3=_city.Beach._normal(a.position.x,a.position.z)
					upright=Basis(Quaternion(Vector3.UP,normal))*upright
				a.basis=a.basis.orthonormalized().slerp(upright,1.-exp(-dt*3.8))
				vehicle_motion.fit(a)
			var xf:Transform3D=a.item.xf if a.item else a.vehicle_transform()
			var box:=xf*local
			var foot:=box.get_center()
			foot.y=box.position.y
			a.vel=drift.step(foot,box.size.y,a.vel,dt)
			a.vel=drift.constrain(_city,xf,local,a.vel,dt)
			a.position+=a.vel*dt
			if drift.settled:a.vel=Vector3.ZERO
			if a.item:_carry(a)
		var pose:Transform3D=a.item.xf if a.item else a.vehicle_transform()
		if not _city.out_of_sight_underwater(pose*local):return
	else:
		a.vel=_city.sinking_velocity(a.vel,dt)
		a.position+=a.vel*dt
		if a.position.y+2.*a.height>_city.HIDDEN_BY_WATER:return
	# Retire the model only once the whole thing is out of sight. Never
	# register a submerged wreck as a road obstacle or restore its footing.
	a.visible=false
	a.free_fall=false
	a.vel=Vector3.ZERO
	reactive.release(a)
	if a.item:_city.kit.drop([a.item])

# Middle and half width of the island the player is on, along one axis.
func _span(axis:Vector3)->Vector2:
	var land:Rect2=_city.home_of(_player)
	return Vector2(land.get_center().dot(Vector2(axis.x,axis.z)),land.size.dot(Vector2(absf(axis.x),absf(axis.z)))*.5)

func _fill_spots(initial:=false,fresh:Object=null):
	var free:Array[Citizen]=[]
	for i in range(CROWD[3],CROWD[3]+INDOOR[quality]):
		var a:=people[i]
		if _busy(a) or not a.order.is_empty():continue
		if a.visible:
			if not a.post.is_empty() and not _spot_intact(a.post):_stand(a)
			var reach:float=70. if a.post.is_empty() else (_city.LIVE_IN[quality]+_city.LIVE_OUT if a.post.has("floor") else 90.)
			if a.position.distance_squared_to(_player)>reach*reach and not _watched(a):_retire(a)
		if not a.visible:free.append(a)
	# With nobody free, only a place much nearer than the last person will do.
	var limit:=80.
	if free.is_empty() and not fresh:
		limit=-14.
		for i in range(CROWD[3],CROWD[3]+INDOOR[quality]):
			var resident:=people[i]
			if resident.visible and not _busy(resident):limit=maxf(limit,resident.position.distance_to(_player)-14.)
		if limit<16.:return
	# nearest places first, so the room the player is in never goes short
	var open:=[]
	var candidates:Array=fresh.spots if fresh else _spots
	for s in candidates:
		if _in_ruins(s.pos):continue
		if s.get("taken") or s.get("available",0.)>_clock:continue
		var d:float=s.pos.distance_to(_player)
		if not fresh and (d>limit or d>(46. if s.has("floor") else 80.)):continue
		if not initial and (d<6. or (not fresh and _in_view(s.pos+Vector3.UP*.75,1.5))):continue
		if _spot_intact(s):open.append([d,s])
	open.sort_custom(func(p,q):return p[0]<q[0])
	# A shop in the distance gets a few people by the windows, so there are enough for the whole street.
	# The rest come when she is close and looking elsewhere.
	if fresh:open=open.slice(0,clampi(ceili(open.size()*.4),2,8))
	var far:=[]
	if open.size()>free.size():
		for i in range(CROWD[3],CROWD[3]+INDOOR[quality]):
			var resident:=people[i]
			if not resident.visible or _busy(resident) or not resident.order.is_empty() or _watched(resident):continue
			if resident.scared>0. or resident.ragtime>0.:continue
			far.append([resident.position.distance_to(_player),resident])
		far.sort_custom(func(p,q):return p[0]<q[0])
	for pair in open:
		var s:Dictionary=pair[1]
		if free.is_empty():
			# everyone is busy: call someone over from a shop well down the street
			if far.is_empty() or far.back()[0]<maxf(30.,pair[0]*.6 if fresh else pair[0]+14.):return
			var who:Citizen=far.pop_back()[1]
			_retire(who)
			free.append(who)
		var a:Citizen=free.pop_back()
		_reset(a)
		a.post=s
		s.taken=a
		if s.has("support"):_city.kit.seat_use(s.support,1)
		a.lit=s.get("lit",0.)
		var pool:Array=ROLES.get(s.role,STREET_CAST)
		a.shade=_rng.randf()
		_cast(a,pool[_rng.randi_range(0,pool.size()-1)])
		a.position=s.pos-Vector3.UP*(SEAT*a.size if s.get("seat",false) else 0.)
		a.heading=-Basis(Vector3.UP,s.yaw).z
		a.rotation=Vector3(0,s.yaw,0)
		a.scared=0.
		a.ragtime=0.
		a.strength=2.
		a.speed=0.
		a.order=""
		a.path.clear()
		a.owed=0.
		a.sidestep_until=0.
		a.dodge=Vector3.ZERO
		a.host_input=Vector3.ZERO
		a.wait=0.
		_occupy(a,0.)
		a.visible=true
		a.fade=0.

func _occupy(a:Citizen,dt:float):
	if not _spot_intact(a.post):
		_stand(a)
		return
	a.wait-=dt
	if a.wait<=0.:
		var c:String=a.post.clips[_rng.randi_range(0,a.post.clips.size()-1)]
		_play(a,"run" if c=="run_on_spot" else c,.45)
		a.wait=_rng.randf_range(5.,13.)

# Get up from the chair or stop what they were doing.
func _stand(a:Citizen):
	var s:=a.post
	if s.is_empty():return
	s.available=_clock+16.
	_leave_post(a)
	a.aisle.clear()
	a.door_gap=0.
	a.check_at=0.
	a.moved=true
	a.wait=0.
	_play(a,"nervous",.16)
	if s.has("floor"):
		a.set_meta("floor",s.floor.y)
		if s.floor.street and s.floor.g and not s.floor.g.lost:
			_head_out(a,s.floor.g)
	var h:float=_city.floor_at(a.position+Vector3.UP*.35)
	if h<a.position.y-.55:
		a.free_fall=true
		a.lit=0.
		a.path.clear()
	else:a.position.y=h

# To the door of the shop they are in, and out onto the pavement.
func _head_out(a:Citizen,building:Object):
	var u:Dictionary=_city._unit_at(building,a.position)
	if u.get("doors",[]).is_empty():return
	var out:=Basis(Vector3.UP,u.doors[0][1]*PI*.5).z
	a.path=[u.doors[0][0]-out*2.2,u.doors[0][0]+out*1.2]

# ---- traffic ----

# Plans every car, or one of PARTS shares of them. The walkers are filed in
# 10 m squares once per round, so a driver only looks at the street ahead.
func _drive_plan(part:=-1):
	if part<=0:
		_walkers.clear()
		for w in people:
			if not w.visible or w.broken or w.free_fall or w.position.y>=2.7 and w.position.y-_city.street_y(w.position.x,w.position.z)>=2.7:continue
			var cell:=Vector2i(floori(w.position.x*.1),floori(w.position.z*.1))
			if not _walkers.has(cell):_walkers[cell]=[]
			_walkers[cell].append(w)
		_kerb.clear()
		_moving.clear()
		for c in cars:
			if not c.visible or c.broken or c.world_hold>1:continue
			if not c.parked or c.moved:
				_moving.append(c)
				continue
			var cell:=Vector2i(floori(c.position.x*.05),floori(c.position.z*.05))
			if not _kerb.has(cell):_kerb[cell]=[]
			_kerb[cell].append(c)
	for i in range(maxi(0,part),cars.size(),PARTS if part>=0 else 1):
		var c:=cars[i]
		if c.world_hold>1:
			_walkspace.forget(c)
			continue
		_walkspace.vehicle(c)
	for i in range(maxi(0,part),cars.size(),PARTS if part>=0 else 1):
		var a:=cars[i]
		if a.parked or a.war or a.free_fall or a.broken or a.moved or not a.visible:continue
		# far away, four plans a second are enough
		if part>=0 and (i/PARTS+_plans/4)%2 and a.position.distance_squared_to(_player)>4900.:continue
		_plan_car(a,_moving)

# How far a car reaches from its middle along a level direction.
func _reach(o:Citizen,n:Vector3)->float:
	if o.moved:return vehicle_motion.reach(o,n)
	return absf(o.basis.z.dot(n))*o.length*.5+absf(o.basis.x.dot(n))*o.width*.5

# How deep car a would sit inside car o if it stood at pos facing d.
func _depth(a:Citizen,pos:Vector3,d:Vector3,o:Citizen)->float:
	var to:=o.position-pos
	if absf(to.y)>1.8:return -9.
	var rail:=d.cross(Vector3.UP)
	var back:=_flat(o.basis.z if absf(o.basis.z.y)<.8 else o.basis.x).normalized()
	var least:=INF
	for n:Vector3 in [d,rail,back,back.cross(Vector3.UP)]:
		least=minf(least,absf(d.dot(n))*a.length*.5+absf(rail.dot(n))*a.width*.5+_reach(o,n)-absf(to.dot(n)))
		if least<-.4:break
	return least

# Sideways distance from the middle of this car's own lane.
func _drift(a:Citizen)->float:
	var perp:=a.position.dot(a.heading.cross(Vector3.UP))-LANE
	return perp-roundf(perp/60.)*60.

# Where the street stops at the quay, some cars have to turn left.
func _turns_left(a:Citizen)->bool:
	var next:=fposmod(-a.position.dot(a.heading),60.)
	var past:=a.position+a.heading*(next+20.)
	if _city.inland(past.x,past.z)>=0. or _city.on_deck(past.x,past.z):return false
	var r:=a.heading.cross(Vector3.UP)*40.
	var to:=a.position+r
	var other:=a.position-r
	return _city.inland(to.x,to.z)<0. or (a.slot%2==0 and _city.inland(other.x,other.z)>0.)

# Only drive onto a junction that is empty and can be left again.
func _junction_free(a:Citizen,mid:Vector3,live:Array[Citizen])->bool:
	var d:=a.heading
	var rail:=d.cross(Vector3.UP)
	var turning:=a.turn_at<900.
	var out:=d
	if turning:out=-rail if _turns_left(a) else rail
	var beside:=out.cross(Vector3.UP)
	for o in live:
		if o==a or o.moved or o.parked:continue
		var to:=o.position-mid
		if absf(to.y)>2.5 or to.length_squared()>900.:continue
		if absf(to.dot(d))-_reach(o,d)<5.6 and absf(to.dot(rail))-_reach(o,rail)<5.6:
			var along:=o.heading.dot(d) if o.arc.is_empty() else 0.
			if along<.9 and (turning or along>-.9):return false
		var ahead:=to.dot(out)
		if ahead>0. and o.speed<3. and absf(to.dot(beside)-LANE)<2.4 and ahead-_reach(o,out)<9.5+a.length:return false
	return true

# A stretch of road, sideways offset aim from here, free of everything that moves or lies there.
func _lane_open(a:Citizen,aim:float,live:Array[Citizen],past:float)->bool:
	var rail:=a.heading.cross(Vector3.UP)
	for o in live:
		if o==a or o.parked and not o.moved:continue
		var to:=o.position-a.position
		if absf(to.y)>2.5 or absf(to.dot(rail)-aim)>a.width*.5+_reach(o,rail)+.3:continue
		var ahead:=to.dot(a.heading)
		if ahead>-a.length-2. and ahead<(60. if o.heading.dot(a.heading)<.5 and not o.moved else past+10.):return false
	return true

# Metres to the middle of the nearest junction, negative once past it.
func _to_middle(a:Citizen)->float:
	return fposmod(30.-a.position.dot(a.heading),60.)-30.

# Two cars met nose to flank and neither can go on. The one with less of the junction behind it
# backs out of the other's way. A car on the arc of a turn cannot, nor can one with a queue behind.
func _gives_way(a:Citizen)->bool:
	if a.held<3. or a.blocker==null or not a.arc.is_empty():return false
	for o in a.close:
		if o.blocker!=a or o.held<3. or o.heading.dot(a.heading)>.7:continue
		if not _back_free(a):return false
		if a.blocker!=o or not o.arc.is_empty() or not _back_free(o):return true
		var mine:=_to_middle(a)
		var theirs:=_to_middle(o)
		return mine>theirs if absf(mine-theirs)>.5 else a.slot>o.slot
	return false

func _plan_car(a:Citizen,live:Array[Citizen]):
	var d:=a.heading
	var rail:=d.cross(Vector3.UP)
	var perp:=a.position.dot(rail)
	var here:=a.position.dot(d)
	var nose:=a.length*.5
	var half:=a.width*.5
	var want:=a.top_speed
	var gap:=200.
	var patrol:=a.police and _alarm>0.
	if patrol:want=18.
	var straight:=a.arc.is_empty()
	var lat:=_drift(a) if straight else 0.
	var aim:=a.swing-lat if straight else 0.
	a.held=a.held+(.133 if a.position.distance_squared_to(_player)<=4900. else .267) if a.speed<.5 else 0.
	# Something lying in the lane: a wreck, or a person who will not get up.
	var wall:=INF # its sideways distance
	var wall_gap:=INF
	var wall_reach:=0.
	var beside_wall:=false
	a.crossing.clear()
	var near:=nose+7.
	var from:=a.position-d*near
	var to_:=a.position+d*30.
	for x in range(floori((minf(from.x,to_.x)-near)*.1),floori((maxf(from.x,to_.x)+near)*.1)+1):
		for z in range(floori((minf(from.z,to_.z)-near)*.1),floori((maxf(from.z,to_.z)+near)*.1)+1):
			for w:Citizen in _walkers.get(Vector2i(x,z),[]):
				var to:=w.position-a.position
				if to.length_squared()>900. or to.y>a.height*2. or to.y< -1.76:continue
				if to.length_squared()<near*near:a.crossing.append(w)
				var ahead:=to.dot(d)
				var across:=to.dot(rail)
				var bulk:=_bulk(w)
				var room:=ahead-nose-bulk
				if w.out and straight and _between(across,-lat,half+bulk+.3) and ahead>-nose-bulk-1. and room<9.:beside_wall=true
				if ahead<=0. or across<minf(0.,aim)-half-bulk-.01 or across>maxf(0.,aim)+half+bulk+.01:continue
				if w.out and straight:
					if room<-.6:continue # already beside it
					if a.swing<a.berth() and absf(across-aim)>=half+bulk+.01:continue
					if room<wall_gap:wall=across;wall_gap=room;wall_reach=bulk
					gap=minf(gap,room-(ROOM if a.swing>=a.berth() else 1.2))
				else:gap=minf(gap,room-.8)
	if _hero:
		var room:=_hero_braking_gap(a)
		if straight and (room<8. or a.swing<a.berth()):
			# Wanda gets a few seconds before drivers go round her too.
			var to:=_hero.position-a.position
			var across:=to.dot(rail)
			var ahead:=to.dot(d)
			if _between(across,-lat,half+_hero_radius+.3) and ahead>-nose-1.5 and ahead<nose+9.:beside_wall=true
			if room<8. and a.held>5. and room+.78<wall_gap:wall=across;wall_gap=room+.78;wall_reach=_hero_radius
			if a.swing<a.berth() and absf(across-aim)>=half+_hero_radius+.01:room=INF
		gap=minf(gap,room)
	a.close.clear()
	var ahead_of:Citizen=null
	for o in live:
		if o==a:continue
		var to:=o.position-a.position
		var span:=to.length_squared()
		if span>2025. or absf(to.y)>(1.7 if o.moved else 2.5):continue
		if span<324.:a.close.append(o)
		if not straight:continue
		var ahead:=to.dot(d)
		var across:=to.dot(rail)
		var bulk:=_reach(o,rail)
		if absf(across)>half+bulk+7.2:continue
		var tail:=_reach(o,d)
		var room:=ahead-nose-tail
		var still:=o.moved and not o.free_fall
		if still and _between(across,-lat,half+bulk+.3) and ahead>-nose-tail-1. and room<9.:beside_wall=true
		if ahead<=0. or across<minf(0.,aim)-half-bulk-.25 or across>maxf(0.,aim)+half+bulk+.25:continue
		if still:
			if room<-.6:continue
			if a.swing<a.berth() and absf(across-aim)>=half+bulk+.25:continue
			if room<wall_gap:wall=across;wall_gap=room;wall_reach=bulk
			gap=minf(gap,room-(ROOM if a.swing>=a.berth() else 1.2))
		elif room-1.3<gap:
			gap=room-1.3
			ahead_of=o
	a.blocker=ahead_of if gap<1. else null
	if not straight or absf(aim)>.05 or a.swing<a.berth():
		for x in range(floori((a.position.x-14.)*.05),floori((a.position.x+14.)*.05)+1):
			for z in range(floori((a.position.z-14.)*.05),floori((a.position.z+14.)*.05)+1):
				for o:Citizen in _kerb.get(Vector2i(x,z),[]):
					if o.position.distance_squared_to(a.position)<324.:a.close.append(o)
	if _gives_way(a):
		a.wanted_speed=-1.4
		return
	# still stuck, and nobody is looking: it turns up somewhere else
	if a.held>12. and a.blocker and not _returning(a) and _spawn_car(a,false):return
	if not straight:
		want=4.3 if a.arc.sweep==PI else 5.2
		gap=minf(gap,_arc_gap(a))
		a.wanted_speed=clampf(minf(want,sqrt(maxf(0.,gap)*13.8)),0.,want)
		return
	# Start braking before signal changes if too far to clear cross traffic.
	var ns_active:bool=absf(d.z)>.5
	var remain:float=PHASE-fmod(_clock,PHASE)
	var next_light:float=fposmod(-here,60.)
	var stop:=11.7+nose
	var ahead_:=a.position+d*next_light
	if next_light>stop-2.5 and next_light<stop+27. and _city.inland(ahead_.x,ahead_.z)>0.:
		if ns_active!=_ns or remain<((next_light+6.)/maxf(7.,a.speed)):gap=minf(gap,next_light-stop)
		elif fmod(_clock,PHASE)<.57 and next_light<stop+2.:gap=minf(gap,next_light-stop)
		elif next_light<stop+5.+a.speed*1.2 and not _junction_free(a,ahead_-rail*(lat+LANE),live):gap=minf(gap,next_light-stop)
	elif next_light<=stop-2.5 and next_light>nose+6. and not _junction_free(a,ahead_-rail*(lat+LANE),live):gap=minf(gap,next_light-nose-5.9)
	if a.turn_at<900. and next_light<30.:want=minf(want,5.6)
	if patrol:
		var offset:=_alarm_point-a.position
		if absf(offset.dot(rail))<34. and offset.dot(d)>-.6:gap=minf(gap,offset.dot(d)-5.6)
	# Go round whatever lies there, once nothing is coming the other way.
	if a.swing<a.berth():
		want=minf(want,5.)
		if not beside_wall:a.swing=a.berth()
		elif wall<INF and a.held>1.5:
			# and there lies the next one: wider still, or back in between
			var shift:=lat+wall-half-wall_reach-.6
			a.swing=shift if shift>-8. and _lane_open(a,shift-lat,live,wall_gap+nose+wall_reach*2.) else a.berth()
	elif wall<INF and a.held>5. and a.turn_at<900.:a.turn_at=1e9 # straight on, then
	elif wall<INF and a.held>1.5 and not (a.turn_at<900. and next_light<30.):
		var shift:=lat+wall-half-wall_reach-.6
		if wall_gap<ROOM-1.2:
			if _back_free(a):
				a.wanted_speed=-1.4
				return
		elif shift>-8. and _lane_open(a,shift-lat,live,wall_gap+nose+wall_reach*2.):
			a.swing=shift
			gap=maxf(gap,2.)
	a.wanted_speed=clampf(minf(want,sqrt(maxf(0.,gap)*13.8)),0.,maxf(0.,gap)*1.77)
	# Use the existing traffic planner's cadence, with one pass per approach.
	var diff:=_player-a.position
	if diff.length_squared()<22.*22.:
		var ahead:=diff.dot(d)
		var across:=absf(diff.dot(rail))
		if a.speed-a.wanted_speed>6. and a.brake<.5:
			_city.queue_sound("skid",a.position,.39)
		if diff.y<=a.height*2. and diff.y> -1.74 and across<half+.34 and ahead>0. and ahead<nose+6. and a.speed<4.:
			_city.queue_sound("horn",a.position+Vector3.UP*.6,.34,.89 if a.length>5.4 else 1.05)
		elif _clock>=a.pass_after and a.speed>6.5 and ahead>0. and ahead<a.speed*.62 and across<15.:
			a.pass_after=_clock+5.
			_city.queue_sound("car_pass",a.position+d*ahead+Vector3.UP*.56,.43,clampf(.8+a.speed*.02-a.length*.013,.83,1.1))

# In the way of a move sideways from here to there?
func _between(at:float,there:float,margin:float)->bool:
	return at>minf(0.,there)-margin and at<maxf(0.,there)+margin

# Someone lying down takes up more street than someone standing.
func _bulk(w:Citizen)->float:
	return .95 if w.out else w.radius

func _back_free(a:Citizen)->bool:
	var back:=a.position-a.heading*2.6
	for o in a.close:
		if _depth(a,back,a.heading,o)>-.2 and (o.position-a.position).dot(a.heading)<0.:return false
	return true

# Look along the rest of the turn and a little way into the next street.
func _arc_gap(a:Citizen)->float:
	var c:=a.arc
	var remain:float=(1.-c.t)*c.k*c.sweep
	for i in range(1,8):
		var along:=i*.9
		var ang:float=c.t*c.sweep+minf(along,remain)/c.k
		var dir:Vector3=c.d*cos(ang)+c.r*sin(ang)
		var dest:Vector3=c.o+(c.d*sin(ang)-c.r*cos(ang))*c.k+dir*maxf(0.,along-remain)
		for o in a.close:
			if o.broken or not o.visible or o.free_fall:continue
			var depth:=_depth(a,dest,dir,o)
			if depth>0. and depth>_depth(a,a.position,a.heading,o):
				if along<2.6:a.blocker=o
				return along-1.5
	return INF

# Last resort between plans: never move deeper into another car.
func _hits_car(a:Citizen,pos:Vector3,d:Vector3)->bool:
	if a.speed==0.:return false
	for o in a.close:
		if o.position.distance_squared_to(pos)>pow((a.length+o.length)*.5+.5,2.):continue
		if o.broken or not o.visible or o.free_fall:continue
		var depth:=_depth(a,pos,d,o)
		if depth<=0. or depth<=_depth(a,a.position,_flat(-a.basis.z).normalized(),o)+.0001:continue
		a.blocker=o
		return true
	return false

# Positive distance outside a car aligned to the supplied heading.
func _edge_gap(a:Citizen,to:Vector3,d:Vector3)->float:
	return maxf(absf(to.dot(d))-a.length*.5,absf(to.dot(d.cross(Vector3.UP)))-a.width*.5)

# Brake well before reaching the capsule, including on the arc of a turn.
# Check only the near part of that arc and only for nearby vehicles.
func _hero_braking_gap(a:Citizen)->float:
	var to:=_hero.position-a.position
	if to.y>a.height*2.+.025 or to.y< -_hero_top or to.length_squared()>1600.:return INF
	if a.arc.is_empty():
		var ahead:=to.dot(a.heading)
		if ahead>0. and absf(to.dot(a.heading.cross(Vector3.UP)))<a.width*.5+_hero_radius:
			return ahead-a.length*.5-_hero_radius-.78
	elif to.length_squared()<100.:
		var c:=a.arc
		var remain:float=(1.-c.t)*c.k*c.sweep
		for i in range(1,10):
			var along:=minf(remain,i*.46)
			var ang:float=c.t*c.sweep+along/c.k
			var dir:Vector3=c.d*cos(ang)+c.r*sin(ang)
			var dest:Vector3=c.o+(c.d*sin(ang)-c.r*cos(ang))*c.k
			if _edge_gap(a,_hero.position-dest,dir)<_hero_radius:return along-.8
			if along>=remain:break
	return INF

# A step off the curb or a landing on the roof can happen between plans.
# Check the proposed car pose each tick, up to the actual roof of that model.
func _yield_to_hero(a:Citizen,pos:Vector3,d:Vector3)->bool:
	var to:=_hero.position-pos
	if to.y>a.height*2.+.025 or to.y< -_hero_top or to.length_squared()>64.:return false
	var gap:=_edge_gap(a,to,d)
	var before:=_edge_gap(a,_hero.position-a.position,a.heading)
	# The hood and trunk can also support feet, even below roof height.
	# At street level allow an already clearing bumper to continue moving.
	var supported:=to.y>.24 and before<.12
	if not supported and (gap>=_hero_radius+.012 or gap>=before):return false
	a.speed=0.
	a.wanted_speed=0.
	a.brake=1.
	return true

# A runner may step into the lane between traffic decisions. Test the
# proposed pose, including the swinging ends of a car taking a corner.
func _yield_to_walker(a:Citizen,pos:Vector3,d:Vector3)->bool:
	if _hero and _yield_to_hero(a,pos,d):return true
	if _hits_car(a,pos,d):
		a.speed=0.
		a.wanted_speed=0.
		a.brake=1.
		return true
	for w in a.crossing:
		if w.broken or not w.visible or w.free_fall:continue
		var to:=w.position-pos
		if to.y>a.height*2. or to.y< -1.76:continue
		var margin:=_bulk(w)+(-.1 if w.out else .01)
		var forward:=absf(to.dot(d))-a.length*.5
		var side:=absf(to.dot(d.cross(Vector3.UP)))-a.width*.5
		if maxf(forward,side)>=margin:continue
		var before:=w.position-a.position
		# Don't immobilize a car already clearing someone behind its bumper.
		if maxf(forward,side)+(.001 if w.out else 0.)>maxf(absf(before.dot(a.heading))-a.length*.5,absf(before.dot(a.heading.cross(Vector3.UP)))-a.width*.5):continue
		a.speed=0.
		a.wanted_speed=0.
		a.brake=1.
		return true
	return false

# After the strike, let traffic already leaving finish crossing. Drivers
# approaching from the surviving island turn just beyond its last junction.
func _returning(a:Citizen)->bool:
	if not _city.burnt or a.moved or a.broken:return false
	if not a.arc.is_empty():return a.arc.sweep==PI
	return a.heading==Vector3.LEFT and a.position.x<=_city.ISLE.position.x and _city.on_deck(a.position.x,a.position.z)

func _return_lane_clear(a:Citizen)->bool:
	for o in cars:
		if o==a or not o.visible or o.broken or o.free_fall:continue
		var dx:=o.position.x-a.position.x
		var room:=(a.length+o.length)*.5+1.2
		if dx>room or dx< -room-3.5-maxf(0.,o.speed*1.35) or absf(o.position.z)>7.:continue
		# Yield to through traffic and let the driver in front swing clear first.
		if o.moved or o.heading.x>0. or not o.arc.is_empty() or (dx<0. and dx> -room-3.5):return false
	return true

func _prepare_return(a:Citizen,dt:float):
	a.turn_at=1e9
	a.swing=a.berth()
	# A car right at the ruined end needs space to swing its nose around.
	var margin:float=a.position.x-_city.HOME.end.x-4.-a.length*.5
	# Leave enough room for the driver ahead to back up as well. Otherwise
	# a tight queue can pin the first car against the ruined shoreline.
	for o in a.close:
		if o.heading!=Vector3.LEFT or not o.visible or not _returning(o):continue
		var ahead:=a.position.x-o.position.x
		if ahead>0.:margin=minf(margin,ahead-(a.length+o.length)*.5-5.)
	if margin<0.:
		a.speed=minf(0.,a.speed)
		a.wanted_speed=-2.4 if _back_free(a) else 0.
		return
	a.wanted_speed=clampf(a.wanted_speed,0.,4.3)
	a.speed=clampf(a.speed,0.,maxf(4.3,sqrt(4.3*4.3+28.*margin)))
	if a.speed>4.3 or a.position.z> -1.5:return
	if not _return_lane_clear(a):
		a.wanted_speed=0.
		a.speed=minf(a.speed,margin/maxf(dt,.001))
		return
	var radius:=(LANE+a.berth()-a.position.z)*.5
	a.arc={d=Vector3.LEFT,r=Vector3.BACK,t=0.,k=radius,o=a.position+Vector3.BACK*radius,sweep=PI}
	a.held=0.

func _follow_deck(a:Citizen):
	var x:=a.position.x
	a.position.y=_city.street_y(x,a.position.z)
	a.rotation.x=atan((_city.deck_y(x+1.)-_city.deck_y(x-1.))*.5*a.heading.x)

func _traffic(a:Citizen,dt:float):
	a.mode=1. if a.police and _alarm>0. else 0.
	if a.moved:
		a.speed=0.
		_walkspace.vehicle(a)
		return
	if a.arc.is_empty() and _returning(a):_prepare_return(a,dt)
	var slowing:=a.wanted_speed<a.speed-.3
	a.brake=move_toward(a.brake,1. if slowing or a.speed<.32 else 0.,dt*6.)
	a.speed=move_toward(a.speed,a.wanted_speed,dt*(15. if slowing and a.speed>.3 else 3.45))
	if not a.arc.is_empty():
		# A quarter circle at junctions, a half circle on the closed bridge.
		a.speed=maxf(0.,a.speed)
		var c:=a.arc
		var step:=minf(1.,c.t+a.speed*dt/(c.k*c.sweep))
		var ang:float=step*c.sweep
		var dir:Vector3=(c.d*cos(ang)+c.r*sin(ang)).normalized()
		var dest:Vector3=c.o+(c.d*sin(ang)-c.r*cos(ang))*c.k
		if _yield_to_walker(a,dest,dir):return
		c.t=step
		a.roll=fposmod(a.roll+a.speed*dt/.345,TAU)
		a.heading=dir
		a.position=dest
		a.rotation.y=_yaw(a.heading)
		if c.sweep==PI:_follow_deck(a)
		_walkspace.vehicle(a)
		if c.t>=1.:
			a.heading=-c.d if c.sweep==PI else c.r
			a.arc={}
			a.turn_at=1e9
		return
	var here:=a.position.dot(a.heading)
	var next:=fposmod(-here,60.)
	if a.turn_at>900. and next>25. and next<27. and a.length<6.5:
		var ahead:=a.position+a.heading*next
		a.turn_at=next if _rng.randf()<.045 and _city.inland(ahead.x,ahead.z)>17. else 1e9
	var past:Vector3=a.position+a.heading*(next+20.)
	var ends:bool=next<27. and _city.inland(past.x,past.z)<0. and not _city.on_deck(past.x,past.z)
	if ends:a.turn_at=next # the street stops at the quay
	# Hold the middle of the lane, or swing wide of something lying in it.
	var rail:=a.heading.cross(Vector3.UP)
	var lean:=clampf((a.swing-_drift(a))*.9,-.55,.55)
	if a.speed<0.:lean=0.
	var look:=(a.heading+rail*lean).normalized()
	var dest:=a.position+(a.heading+rail*lean)*a.speed*dt
	look=_flat(-a.basis.z).normalized().slerp(look,minf(1.,absf(a.speed)*dt*.9)) if absf(lean)>.001 or a.basis.z.dot(a.heading)>-.9999 else a.heading
	if absf(lean)>.01 and _hits_car(a,dest,look):
		# no room to move over yet: keep straight on beside it
		look=_flat(-a.basis.z).normalized()
		dest=a.position+a.heading*a.speed*dt
	if _yield_to_walker(a,dest,look):return
	a.rotation.y=_yaw(look)
	a.roll=fposmod(a.roll+a.speed*dt/.345,TAU)
	a.position=dest
	if dest.x>300. and dest.x<720. and absf(a.heading.x)>.5:
		# over the bridge
		_follow_deck(a)
	_walkspace.vehicle(a)
	if a.turn_at<900. and next<8.85 and next>7.5:
		var r:=rail
		var wide:=5.4
		if _turns_left(a):
			r=-r
			wide=12.2
		a.arc={d=a.heading,r=r,t=0.,k=wide,o=a.position+r*wide,sweep=PI*.5}
	if _city.inland(a.position.x,a.position.z)<-3. and not _city.on_deck(a.position.x,a.position.z) and not _spawn_car(a,false):
		# In plain sight it cannot just vanish, so it goes into the bay.
		_wrench(a)
		a.vel=a.heading*8.

## Ease a tumbled object onto the face it came to rest on.
func _settle(a:Citizen,dt:float):
	var k:=minf(1.,dt*9.)
	a.rotation.x=lerp_angle(a.rotation.x,a.rest.x,k)
	a.rotation.z=lerp_angle(a.rotation.z,a.rest.y,k)

# ---- walking ----

func _avoidance():
	# Rebuilt at the logic rate. A sidestep avoids oncoming walkers, anyone
	# sitting or standing at their post, and people lying on the ground.
	var blocks:Dictionary={}
	var mobile:Array[Citizen]=[]
	for a in people:
		a.dodge=Vector3.ZERO
		if not a.company.is_empty():a.company.clear()
		if a.broken or a.free_fall or not a.visible:continue
		var p:=a.position
		if not a.out and a.post.is_empty():
			mobile.append(a)
			p+=a.heading*.34
		var cell:=Vector2i(floori(p.x/1.8),floori(p.z/1.8))
		if not blocks.has(cell):blocks[cell]=[]
		blocks[cell].append(a)
	for a in mobile:
		var cell:=Vector2i(floori((a.position.x+a.heading.x*.34)/1.8),floori((a.position.z+a.heading.z*.34)/1.8))
		for x in range(cell.x-1,cell.x+2):
			for z in range(cell.y-1,cell.y+2):
				var here=blocks.get(Vector2i(x,z))
				if here==null:continue
				for other:Citizen in here:
					var still:=other.out or not other.post.is_empty()
					if other==a or not still and other.slot<a.slot:continue # each pair once
					var diff:=a.position-other.position
					if absf(diff.y)>1.3:continue
					diff.y=0.
					var far:=diff.length()-(.45 if other.out else 0.)
					if far>1.5:continue
					a.company.append(other)
					if not still:other.company.append(a)
					if far>1.2:continue
					if diff.length_squared()<.002:diff=Vector3.RIGHT.rotated(Vector3.UP,a.slot)
					if still:
						a.dodge+=_pass_by(a,diff)
						continue
					var push:=diff.normalized()*(.7+clampf((.8-far)*3.,0.,1.5))
					if other.heading.dot(a.heading)<-.5:push+=a.heading.cross(Vector3.UP)*.68
					a.dodge+=push
					other.dodge-=push
	for a in mobile:a.dodge=a.dodge.limit_length(2.6)

# Round someone who will not move: sideways, whichever side is nearer.
func _pass_by(a:Citizen,away:Vector3)->Vector3:
	var n:=away.normalized()
	if a.heading.dot(n)>-.1:return n*.4
	var side:=a.heading-n*a.heading.dot(n)
	if side.length_squared()<.01:side=a.heading.cross(Vector3.UP)
	return side.normalized()*1.7+n*.5

# Shoulders meet, bodies do not: drop the part of a step that closes in further.
func _make_way(a:Citizen,delta:Vector3,dt:float)->Vector3:
	for o in a.company:
		if o.broken or not o.visible or o.free_fall or o.grappled:continue
		var to:=o.position-a.position
		if absf(to.y)>1.3:continue
		to.y=0.
		var room:=.95 if o.out else .56
		var after:=(to-delta).length_squared()
		var apart:=to.length()
		if apart<room*.85 and apart>.01:delta-=to/apart*minf(room-apart,dt*2.5) # squeezed together
		if after>=room*room or after>=to.length_squared():continue
		var n:=to.normalized() if to.length_squared()>.0001 else a.heading
		delta-=n*maxf(0.,delta.dot(n))
	return delta

# However two people came to share a spot (a fall, a crush, getting up beside somebody), they shuffle apart.
func _unmix(a:Citizen,dt:float):
	if a.out or a.free_fall or a.ragtime>.2 or a.grappling or a.order=="possess" or not a.post.is_empty():return
	for o in a.company:
		if o.broken or not o.visible or o.free_fall or o.grappled:continue
		var to:=a.position-o.position
		if absf(to.y)>1.3:continue
		to.y=0.
		var gap:=(.8 if o.out or o.ragtime>.5 and not o.balance else .56)-to.length()
		if gap<=0.:continue
		_step(a,(to.normalized() if to.length()>.02 else Vector3.RIGHT.rotated(Vector3.UP,a.slot))*minf(gap,dt*1.8),true)
		if a.free_fall:return

# Prefer the nearest end of the obstruction for a head-on approach. Hold
# that choice through small heading changes, e.g. a follower tracking the
# player across a bus, or a walker drifting back to the pavement centre.
func _bypass(a:Citizen,normal:Vector3,travel:Vector3,offset:float)->Vector3:
	var tangent:=normal.cross(Vector3.UP)
	if tangent.length_squared()<.5:tangent=travel.cross(Vector3.UP)
	var align:=tangent.dot(travel)
	if a.sidestep_until>_clock and absf(tangent.dot(a.sidestep))>.65:
		if tangent.dot(a.sidestep)<0.:tangent=-tangent
	elif absf(align)>.46 or absf(offset)<.08:
		if align<-.06 or (absf(align)<=.06 and a.slot%2==0):tangent=-tangent
	elif offset<0.:tangent=-tangent
	return tangent

# The scenery uses oriented boxes. The hero is a cylinder in the same
# horizontal sweep. Keep the first contact for both steering and sliding.
func _walk_sweep(start:Vector3,delta:Vector3,radius:float)->Vector3:
	var normal:=_walkspace.sweep(start,delta,radius)
	if not _hero:return normal
	var diff:=start-_hero.position
	if diff.y>=_hero_top or diff.y<= -1.76 or diff.length_squared()>12.:return normal
	diff.y=0.
	var inward:=-diff.dot(delta)
	if inward<=0.:return normal
	var span:=delta.length_squared()
	var clearance:=diff.length_squared()-pow(radius+_hero_radius,2)
	var disc:=inward*inward-span*clearance
	if disc<0. or span<1.e-12:return normal
	var at:=maxf(0.,(inward-sqrt(disc))/span)
	if at>_walkspace.fraction:return normal
	_walkspace.fraction=at
	_walkspace.offset=0.
	return (diff+delta*at).normalized()

func _steer(a:Citizen,travel:Vector3)->Vector3:
	var ahead:=clampf(.58+a.speed*.24,.83,1.74)
	var normal:=_walk_sweep(a.position,travel*ahead,a.radius+.025)
	if normal==Vector3.ZERO:
		# A clear look-ahead also covers the shorter straight step in this
		# tick. Recheck if starting inside an object, such as a seat.
		if !_walkspace.inside:a.clear_step=ahead
		return travel
	var tangent:=_bypass(a,normal,travel,_walkspace.offset)
	a.sidestep=tangent
	a.sidestep_until=_clock+.55
	# Turn early on approach, then follow the edge until the corner clears.
	var approach:=smoothstep(.05,1.,_walkspace.fraction)
	return tangent.lerp(travel,approach*.86).normalized()

func _walk(a:Citizen,dt:float):
	if not a.post.is_empty() and a.order=="":
		_occupy(a,dt)
		return
	var panic_run:=a.scared>0. and not a.hostile
	var control:=a.order
	var desired:=Vector3.ZERO
	var target_vec:=_flat(_player-a.position)
	var distance:=a.position.distance_to(_player)
	var signal_stop:=false
	var aisle_step:=0.
	a.turning-=dt
	a.wait-=dt
	a.cooldown-=dt
	a.scared=maxf(0.,a.scared-dt)
	a.mode=0.
	if a.ragtime>0.:
		# flat out, then back on their feet
		a.ragtime-=dt
		a.speed=0.
		var down:=a.ragtime>.5 and !a.balance
		if a.balance and a.ragtime>.22:
			_step(a,a.heading*dt*(a.ragtime-.22)*3.,true)
		a.rotation.x=lerp_angle(a.rotation.x,1.5 if down else 0.,minf(1.,dt*(12. if down else 6.)))
		a.rotation.z=lerp_angle(a.rotation.z,0.,minf(1.,dt*9.))
		_play(a,"idle" if down else "nervous",.3)
		return
	if control=="possess":
		desired=a.host_input
		a.host_input=Vector3.ZERO
	elif a.hostile:desired=squad.fight(a,dt)
	elif control=="fight":
		var foe:Citizen=null
		var nearest:=54.
		for candidate in people:
			if not candidate.hostile or candidate.broken:continue
			var span:=candidate.position.distance_to(a.position)
			if span<nearest:foe=candidate;nearest=span
		if foe:
			var toward:=_flat(foe.position-a.position).normalized()
			a.heading=toward
			desired=toward*5.5
			if nearest<2.3:
				a.mode=2.
				desired=Vector3.ZERO
				if a.cooldown<0.:
					impulse(foe,toward*10.+Vector3.UP*4.7)
					a.cooldown=1.5
		elif distance>4.:desired=target_vec.normalized()*4.1
		elif a.cooldown<0.:a.mode=2.
	elif control=="follow":
		if target_vec.length()>2.85:desired=target_vec.normalized()*minf(5.48,target_vec.length()-.8)
	elif not a.path.is_empty():
		# out through the shop door
		var leg:=_flat(a.path[0]-a.position)
		a.mode=1.
		if _clock>=a.check_at:
			if a.door_gap>0. and a.door_gap-leg.length()<.35:
				a.aisle=_walkspace.aisle(_city,a.position,a.path[0],a.radius)
			a.check_at=_clock+.65+(a.slot%7)*.024
			a.door_gap=leg.length()
		if leg.length()<.7:
			a.aisle.clear()
			a.door_gap=0.
			a.path.pop_front()
			if a.path.is_empty():
				a.lit=0.
				a.scared=maxf(a.scared,3.)
		while not a.aisle.is_empty():
			var toward:=_flat(a.aisle[0]-a.position)
			if toward.length()>.045:
				leg=toward
				aisle_step=toward.length()
				break
			a.aisle.pop_front()
		desired=leg.normalized()*4.6
	elif control=="flee" or panic_run:
		a.mode=1.
		if a.lit>0. and a.slot%5<3:
			# nowhere to run upstairs: most people get down
			_play(a,"cower",.25)
			a.speed=0.
			return
		desired=_flat(a.position-a.danger).normalized()*4.93
		if a.lit>0.:desired=desired.rotated(Vector3.UP,sin(_clock*.7+a.slot)*1.6)
		if desired.length_squared()<.05:desired=a.heading*4.55
		if control=="flee" and a.scared<=0.:a.order=""
	elif a.moved and a.lit>0.:
		pass
	elif a.moved:
		if _clock>=a.check_at and a.position.y<1.:
			# Someone who ran or was thrown into a shop has to use its door.
			a.check_at=_clock+1.
			var inside:Object=_city.building_at(a.position.x,a.position.z,-.3)
			if inside:
				_head_out(a,inside)
				if not a.path.is_empty():return
		# Return to the nearest pavement after a disturbance.
		var dx:=a.position.x-roundf(a.position.x/60.)*60.
		var dz:=a.position.z-roundf(a.position.z/60.)*60.
		var use_x:=absf(absf(dx)-9.)<absf(absf(dz)-9.)
		var diff:=dx if use_x else dz
		var distance_to_walk:=9.07-absf(diff)
		var axis:=Vector3.RIGHT if use_x else Vector3.BACK
		if _city.on_deck(a.position.x,a.position.z): # only the walkways along the bridge
			diff=a.position.z
			distance_to_walk=9.07-absf(diff)
			axis=Vector3.BACK
		if absf(distance_to_walk)<.22:
			a.heading=axis.cross(Vector3.UP)*(-1. if _rng.randf()<.5 else 1.)
			a.moved=false
		else:desired=axis*signf(distance_to_walk)*(-1. if diff<0 else 1.)*2.13
	else:
		var along:=a.position.dot(a.heading)
		var crossing:=fposmod(-along,60.)
		var land:Rect2=_city.home_of(a.position)
		var deck:bool=absf(a.heading.x)>.5 and _city.on_deck(a.position.x+a.heading.x*9.,a.position.z)
		if deck:pass # over the bridge: no quay to turn at, no crossings
		elif along>land.get_center().dot(Vector2(a.heading.x,a.heading.z))+land.size.dot(Vector2(absf(a.heading.x),absf(a.heading.z)))*.5-4.:
			a.heading=-a.heading
			a.turning=1.3
		elif crossing>8.83 and crossing<9.5 and a.turning<=0.:
			var turn:=_rng.randf()
			if turn<.39:
				a.heading=a.heading.cross(Vector3.UP)*(-1. if turn<.17 else 1.)
				a.turning=2.1
			elif (absf(a.heading.z)>.5)!=_ns or PHASE-fmod(_clock,PHASE)<3.:
				signal_stop=true
			else:a.turning=2.1
		if not signal_stop and a.wait<=0.:
			desired=a.heading*a.top_speed*(1.5 if a.position.y<-.05 else 1.)
			# Return to the sidewalk centre after sidestepping somebody. Without
			# this correction, small avoidance offsets accumulate into the shops.
			var side:=a.heading.cross(Vector3.UP)
			var stripe:=fposmod(a.position.dot(side)+30.,60.)-30.
			desired+=side*clampf((signf(stripe)*9.07-stripe)*1.4,-.7,.7)
		if _rng.randf()<dt*.012 and crossing>12. and crossing<48.:a.wait=_rng.randf_range(2.5,8.)
	if control!="possess" and aisle_step==0. and (desired.length_squared()>.01 or a.dodge.length_squared()>1.):desired+=a.dodge
	var amount:=desired.length()
	a.speed=move_toward(a.speed,amount,dt*8.7)
	var roaming:=a.moved or control!="" or a.hostile or panic_run
	var face:=a.heading
	if amount>.05:
		var travel:=desired.normalized()
		a.clear_step=0.
		if control!="possess" and aisle_step==0.:travel=_steer(a,travel)
		if a.mode!=2. and roaming and !a.grappling and a.punch_t<=.12:a.heading=travel
		var delta:=travel*dt*a.speed
		if aisle_step>0.:delta=delta.limit_length(aisle_step)
		if control!="possess":
			var free:=_make_way(a,delta,dt)
			if free!=delta:
				delta=free
				a.clear_step=0.
		if roaming:a.moved=true
		var before:=a.position
		_step(a,delta,control=="possess",a.clear_step)
		face=a.heading
		if not roaming and a.position!=before:face=_flat(a.position-before).normalized()
	a.rotation.y=lerp_angle(a.rotation.y,_yaw(face),minf(1.,dt*10.))
	a.rotation.z=lerp_angle(a.rotation.z,0.,minf(1.,dt*9.))
	a.rotation.x=lerp_angle(a.rotation.x,0.,minf(1.,dt*9.))
	# what the body does
	if a.hostile and a.arm!="":_play(a,"run" if a.speed>4.2 else ("jog" if a.speed>2.2 else ("walk" if a.speed>.3 else "idle")),.18)
	elif a.mode==2.:_play(a,"photo" if a.speed<.5 else "walk",.18)
	elif a.speed>4.2:_play(a,"run")
	elif a.speed>2.2:_play(a,"jog")
	elif a.speed>.3:_play(a,a.gait)
	elif a.lit>0. and a.moved:_play(a,"nervous",.4)
	elif not a.clip in ["wait","look","text","idle","nervous"] or a.wait>0. and a.clip=="idle":_play(a,["wait","look","text","text"][_rng.randi_range(0,3)],.3)

# A wall tangent is followed consistently until the corner clears, rather
# than switching left/right when the goal happens to be straight ahead.
func _step(a:Citizen,delta:Vector3,forced:bool,clear_step:=0.):
	var distance:=delta.length()
	if distance<.00001:return
	var from:=a.position+Vector3.UP*.62
	var travel:=delta/distance
	var tangent:=Vector3.ZERO
	var go:=delta
	for attempt in 3:
		if attempt==1:
			if forced:
				go=tangent*delta.dot(tangent)
				if go.length_squared()<1e-8:break
			else:go=tangent*distance
		elif attempt==2:
			if forced:break
			go=-tangent*distance
		# a turn along a wall must not lead through somebody either
		if attempt>0 and not forced and _make_way(a,go,0.)!=go:continue
		var dir:=go.normalized()
		# Shop waypoints need collision tests too. A door path is not a
		# guarantee the straight segment is clear of a counter or partition.
		var normal:=Vector3.ZERO if attempt==0 and distance<=clear_step else _walk_sweep(a.position,go,a.radius+.015)
		if normal!=Vector3.ZERO:
			if attempt==0:tangent=_bypass(a,normal,travel,_walkspace.offset)
			continue
		var hit:Dictionary=_city._ray(from,from+go+dir*a.radius)
		if not hit.is_empty():
			if attempt==0:tangent=_bypass(a,_flat(hit.normal).normalized(),travel,0.)
			continue
		var to:=a.position+go
		# whoever was thrown down onto the beach walks about there, but not into the water
		var ashore:bool=_city.inland(a.position.x,a.position.z)<0. and _city.Beach.sand(to.x,to.z)>minf(_city.SEA+.2,_city.Beach.sand(a.position.x,a.position.z))
		if _city.inland(to.x,to.z)<3. and not _city.on_deck(to.x,to.z) and not ashore:
			if attempt==0:tangent=travel.cross(Vector3.UP)
			continue
		var h:float=_city.floor_at(to+Vector3.UP*.62) if a.moved else _city.street_y(to.x,to.z)
		if h<a.position.y-.5:
			if a.lit>0. and not forced:
				if attempt==0:tangent=travel.cross(Vector3.UP)
				continue
			a.free_fall=true
			a.vel=go.normalized()*a.speed
		else:to.y=h
		if attempt>0 and not forced:
			a.sidestep=dir
			a.sidestep_until=_clock+.6
			if a.moved and a.mode!=2.:a.heading=dir
		a.position=to
		return
	# A blocked actor should stop stepping in place. Possession never chooses
	# an arbitrary side when the player pushes straight into a wall.
	a.speed=0.

# ---- commands from the powers ----

func command(target:Node3D,order:String):
	var a:=target as Citizen
	if not a or a.kind!="person" or a.broken or a.sinking:return
	if order not in ["follow","fight","flee","release","possess"]:return
	if a.out:
		if order!="possess":return
		wake(a)
	_stand(a)
	a.path.clear()
	a.order="" if order=="release" else order
	a.moved=true
	a.hostile=false
	a.set_meta("hostile",false)
	a.ragtime=0.
	a.balance=false
	a.rig=null
	a.scared=0.
	a.host_input=Vector3.ZERO
	a.aloft=0.
	a.squat=0.
	a.surge=0.
	if a.order=="flee":
		a.scared=10.
		a.danger=_player

func move_host(target:Node3D,velocity:Vector3,_dt:float):
	var a:=target as Citizen
	if not a or a.kind!="person" or a.broken or a.order!="possess":return
	a.host_input=_flat(velocity).limit_length(12.)*(1.-.8*a.squat*a.hard)
	if velocity.y>.1 and not a.free_fall:
		a.free_fall=true
		a.vel=a.host_input+Vector3.UP*minf(10.,velocity.y)
	elif a.free_fall and a.buoyancy<=0.:
		a.vel.x=lerpf(a.vel.x,a.host_input.x,.13)
		a.vel.z=lerpf(a.vel.z,a.host_input.z,.13)

func panic(pos:Vector3,radius:float):
	for a in people:
		if a.broken or a.hostile or a.order!="" or not a.visible:continue
		if a.position.distance_squared_to(pos)<radius*radius:
			_stand(a)
			a.danger=pos
			a.scared=maxf(a.scared,_rng.randf_range(3.75,7.4))
			a.moved=true
	if radius>=8.6:
		_alarm=maxf(_alarm,14.)
		_alarm_point=pos
		if _dispatch_time<.05 and not _combat: # in combat the wanted system sends the cars
			_dispatch_time=15.
			var best:Citizen=null
			var far:=0.
			for car in cars:
				if not car.police or car.free_fall or car.broken or not car.visible:continue
				var d:=car.position.distance_to(_player)
				if d>far:best=car;far=d
			if best and far>48.:_spawn_car(best,false,true)

func _wrench(a:Citizen):
	# anything picked up or knocked over stops being part of the scenery
	if a.item and not a.moved:_city.kit.pry(a.item)
	if a.kind=="person":
		_stand(a)
		a.path.clear()
	a.arc={}
	a.moved=true
	a.free_fall=true
	if a.kind=="car":_walkspace.forget(a)
	a.speed=0.
	a.mode=3.

## Hard hits add up. At nothing left a person stays down until Wanda brings them round.
func hurt(a:Citizen,amount:float):
	if a.kind!="person" or a.out or a.broken or a.order=="possess":return
	a.strength-=amount
	if a.strength>0.:return
	a.out=true
	havoc.emit(10.,a.position)
	a.hostile=false
	a.set_meta("hostile",false)
	a.order=""
	a.scared=0.
	a.balance=false
	a.path.clear()
	a.ragtime=DOWN

func wake(a:Citizen):
	reactive.release(a)
	a.out=false
	a.strength=2.
	a.ragtime=1.3

func impulse(target:Node3D,velocity:Vector3):
	var a:=target as Citizen
	if not a or a.broken or a.sinking or a.world_hold>1:return
	if a.kind=="boss":
		squad.boss.struck(velocity)
		return
	if a.world_hold==1:a.world_hold=0
	a.collateral=squad!=null and squad.muted
	a.flung=-9. if a.collateral else _clock
	var was_lifted:=a.buoyancy>0.
	if a.model=="tank":velocity*=.42 # sixty tonnes
	if a.kind=="person":
		# A glancing shove gets a corrective step. A second impact while
		# off balance, a lift or a strong launch knocks the body over.
		a.balance=!a.free_fall and a.ragtime<=0. and velocity.length_squared()<23. and velocity.y<2.
		if a.balance and _flat(velocity).length_squared()>.01:
			a.heading=_flat(velocity).normalized()
	if was_lifted:a.vel=Vector3.ZERO
	if a.kind=="car":
		if not a.free_fall and not a.moved:a.vel=a.heading*a.speed
		vehicle_motion.kick(a,velocity,was_lifted)
	a.vel=(a.vel+velocity).limit_length(115.)
	a.buoyancy=0.
	_wrench(a)
	a.last_hit=-1
	if a.kind=="car" and not was_lifted and velocity.length()>5.:_dent(a,clampf(velocity.length()*.023,.11,.84))
	if a.kind=="person":
		# one blow counts once; damage_cd would also stop the body from hitting others
		if absf(_clock-a.hurt_at)>.35 and not a.balance:
			hurt(a,clampf(velocity.length()/15.,.5,2.))
			a.hurt_at=_clock
	elif a.hostile and a.damage_cd<=0.:
		a.strength-=clampf(velocity.length()/15.,.5,2.)
		a.damage_cd=.35

func suspend(target:Node3D,point:Vector3,seconds:float):
	var a:=target as Citizen
	if not a or a.broken or a.sinking or a.world_hold>1 or a.kind=="boss":return
	if a.world_hold==1:a.world_hold=0
	a.collateral=false
	a.buoyancy=maxf(.04,seconds)
	a.balance=false
	a.point=point
	if !a.free_fall or !a.moved or a.mode!=3. or !a.arc.is_empty():_wrench(a)

func shatter(target:Node3D,scatter:=true):
	var a:=target as Citizen
	if not a or a.broken or a.sinking or a.world_hold>1 or a.kind=="boss":return
	if a.world_hold==1:a.world_hold=0
	if a.item:
		_city.kit.contact(a.item,a.position,.64)
		_city.kit.pry(a.item)
		a.item.gone=true
		a.item.shattered=true
		_city.kit._dirty=true
		if a.item.kind==_city.kit.names.hydrant and not a.moved:
			a.jet=7.2
			_city.queue_sound("splash",a.position,.68)
	elif a.kind=="car":
		_city.queue_sound("metal",a.position,.65,.78)
		_walkspace.forget(a)
	if a.kind=="person":_stand(a)
	a.broken=true
	reactive.release(a)
	a.out=false
	a.rig=null
	a.set_meta("broken",true)
	a.set_meta("hostile",false)
	a.hostile=false
	a.free_fall=false
	a.buoyancy=0.
	a.vel=Vector3.ZERO
	havoc.emit({"car":20.,"person":10.}.get(a.kind,3.),a.position)
	if scatter:_debris(a,false)

func restore(target:Node3D):
	var a:=target as Citizen
	if not a or a.sinking or (not a.broken and a.wear<=0. and not a.out):return
	if a.out and not a.broken:
		wake(a)
		return
	if a.kind=="prop":
		if not a.item:return
		_city.kit.mend(a.item)
		_bind(a,a.item)
		a.jet=0.
	elif a.kind=="car":
		_mend(a)
		vehicle_motion.reset(a)
		a.vel=Vector3.ZERO
		a.free_fall=false
		a.buoyancy=0.
		a.airborne=0.
		a.mode=0.
		a.rotation=Vector3(0,_yaw(a.heading),0)
		a.position.y=maxf(_city.ROAD_Y,_city.floor_at(a.position+Vector3.UP*.8))
	a.rest=Vector2.ZERO
	a.broken=false
	a.set_meta("broken",false)
	a.reform=.01
	if a.kind=="car":_walkspace.vehicle(a)
	a.strength=2.
	a.speed=0.
	a.ragtime=0.
	a.scared=0.
	_debris(a,true)

# ---- furniture and street fittings within reach ----

func _bind(a:Citizen,it:Object):
	a.world_hold=0
	a.sinking=false
	a.water_drift=null
	a.item=it
	it.link=a
	a.base=it.xf.basis
	a.position=it.xf.origin
	a.rotation=Vector3.ZERO
	a.rest=Vector2.ZERO
	a.moved=false
	a.free_fall=false
	a.buoyancy=0.
	a.vel=Vector3.ZERO
	a.reform=1.
	var s:Vector3=_city.kit.shape_of(it)
	a.height=clampf(s.y*.5,.2,1.2)
	a.radius=clampf(maxf(s.x,s.z)*.5,.3,1.)
	a.broken=it.gone
	a.set_meta("broken",a.broken)
	a.visible=true

func _unbind(a:Citizen):
	a.world_hold=0
	a.sinking=false
	a.water_drift=null
	if a.item:a.item.link=null
	a.item=null
	a.visible=false
	a.free_fall=false
	a.buoyancy=0.
	a.broken=false
	a.set_meta("broken",false)

func _bind_props(all:=false):
	var free:Array[Citizen]=[]
	for a in props:
		if a.world_hold!=0:continue
		if a.item:
			if a.item.gone!=a.broken or (a.item.xf.origin.distance_to(_player)>50. and not a.free_fall):_unbind(a)
			elif not a.moved and a.position!=a.item.xf.origin:_bind(a,a.item)
		if not a.item:free.append(a)
	if free.is_empty():return
	var kit:Node3D=_city.kit
	var list:Array=kit.near(_player+Vector3.UP,40. if all else 36.)
	list.sort_custom(func(p,q):return p.xf.origin.distance_squared_to(_player)<q.xf.origin.distance_squared_to(_player))
	for it in list:
		if free.is_empty():return
		if it.link or it.loose or (it.gone and not it.shattered) or not kit.liftable[it.kind]:continue
		_bind(free.pop_back(),it)

func _carry(a:Citizen):
	var it:=a.item
	_city.kit.carry(it)
	it.xf=Transform3D(a.basis.orthonormalized()*a.base,a.position)
	if not a.free_fall:
		# The actual lower face depends on the mesh, the original scale and
		# which side landed. A generic radius leaves thin props hovering.
		var tilt:=maxf(absf(angle_difference(a.rotation.z,a.rest.y)),absf(a.rotation.x))
		if tilt<.27:it.xf.basis=_city.kit.stable_basis(it.xf.basis,1.-smoothstep(.015,.27,tilt))
		var bounds:AABB=_city.kit.bounds_of(it)
		it.xf.origin.y+=a.position.y+.012-bounds.position.y
		if a.position.y>.1:_city.kit.watch_rest(it)
	_city.kit.refile(it)

# ---- debris ----

func _build_fragments():
	var panel:=BoxMesh.new()
	var shard:=PrismMesh.new()
	shard.left_to_right=.31
	var rim:=TorusMesh.new()
	rim.inner_radius=.203
	rim.outer_radius=.50
	rim.rings=13
	rim.ring_segments=7
	var spark:=SphereMesh.new()
	spark.radial_segments=5
	spark.rings=3
	for mesh in [panel,shard,rim,spark]:
		var mat:=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.roughness=.18 if mesh==shard else .67
		if mesh==spark:
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color=Color(1.,.88,.59)
			mat.emission_enabled=true
			mat.emission=Color("ff8b39")
			mat.emission_energy_multiplier=3.6
		var b:=_batch(mesh,280,mat,false)
		b[2].visible=true
		_chips.append(b[0])

class Fragment:
	var born:Vector3
	var pos:Vector3
	var v:Vector3
	var angle:float
	var axis:Vector3
	var spin:float
	var size:Vector3
	var tint:Color
	var age:=0.
	var time:float
	var shape:int
	var reverse:=false
	var ground:=0.
	var settled:=false

func _fragment(pos:Vector3,v:Vector3,size:Vector3,tint:Color,shape:int,life:float,ground:float,reverse:=false):
	if _fragments.size()>=280:_fragments.pop_front()
	var f:=Fragment.new()
	f.pos=pos
	f.born=pos
	f.v=v
	f.size=size
	f.tint=tint
	f.shape=shape
	f.time=.71 if reverse else life
	f.reverse=reverse
	f.axis=Vector3(_rng.randf_range(-1,1),1.,_rng.randf_range(-1,1)).normalized()
	f.angle=_rng.randf_range(0.,TAU)
	f.spin=_rng.randf_range(-9.,12.)
	f.ground=minf(pos.y,ground)
	_fragments.append(f)

func _debris(a:Citizen,reverse:bool,small:=false):
	var center:=a.position+Vector3.UP*a.height
	var ground:float=_city.floor_at(center)
	var body:=a.paint if a.kind=="car" else Color(["8a5d3c","6e7478","4c4a46","2f3a3c","a8a49a"][a.slot%5])
	var panel:=Vector3(.47,.057,.263) if a.kind=="car" else Vector3(.3,.05,.17)*(.6+a.radius)
	for i in (11 if small else (37 if a.kind=="car" else 20)):
		var v:=Vector3(_rng.randf_range(-1,1),_rng.randf_range(.1,1.6),_rng.randf_range(-1,1)).normalized()*_rng.randf_range(2.7,10.3)
		var shape:=i%2
		var size:=panel*_rng.randf_range(.41,1.25)
		var color:=body if i%3!=1 else Color("242735")
		var life:=_rng.randf_range(3.9,7.7)
		if i%5==0:
			shape=3
			size=Vector3(.032,.19,.037)
			life=_rng.randf_range(.28,.86)
			v*=1.52
		elif i in [1,6] and a.kind=="car" and not small:
			shape=2
			color=Color("201e21")
			size=Vector3.ONE*.61
			life=9.
		elif i%3==0 and a.kind=="car":
			shape=1
			color=Color("b0d6e4")
			size=Vector3(.102,.14,.022)*_rng.randf_range(.41,1.46)
		_fragment(center+v*.023,v,size,color,shape,life,ground,reverse)

func _fragments_tick(dt:float):
	var counts:=[0,0,0,0]
	for i in range(_fragments.size()-1,-1,-1):
		var f:Fragment=_fragments[i]
		f.age+=dt
		if f.age>=f.time:
			_fragments.remove_at(i)
			continue
		var p:=f.pos
		var shrink:=1.-smoothstep(f.time*.77,f.time,f.age)
		if f.reverse:
			var t:=1.-f.age/f.time
			p+=f.v*(t*t*.48)
		elif not f.settled:
			f.v.y-=dt*19.
			f.pos+=f.v*dt
			f.angle+=dt*f.spin
			p=f.pos
			var ground:=f.ground+(.145 if f.shape==2 else .045)
			if f.pos.y<ground:
				f.pos.y=ground
				f.v*=.67
				f.v.y*=-.64
				f.spin*=.54
				if f.v.length_squared()<2.6:
					f.settled=true
					if f.shape in [0,2]:f.angle=0.
		var axis:=Basis(f.axis,f.angle).scaled_local(f.size*maxf(.001,shrink))
		var index:int=counts[f.shape]
		_chips[f.shape].set_instance_transform(index,Transform3D(axis,p))
		_chips[f.shape].set_instance_color(index,f.tint)
		counts[f.shape]+=1
	for k in 4:_chips[k].visible_instance_count=counts[k]

# ---- wrecks ----

func _crash(point:Vector3,power:float):
	if _crash_delay>0. or _player.distance_squared_to(point)>110.*110.:return
	_crash_delay=.134
	crash.emit(point,clampf(power,.25,1.5))

func _dent(a:Citizen,amount:float):
	if a.scorched or a.broken or a.world_hold!=0:return
	if a.model=="tank":amount*=.36
	var old:=a.wear
	a.wear=minf(1.,a.wear+amount)
	vehicle_motion.fit(a)
	a.set_meta("wrecked",true)
	if old<.35 and a.wear>=.35:
		_city.queue_sound("metal",a.position,.57,.83)
		_debris(a,false,true)
	if a.wear>=.37:a.smoke=6.
	if a.wear>=.84 and a.fuse<0.:
		a.collateral=squad!=null and squad.muted
		a.fuse=_rng.randf_range(.49,1.11)
		a.smoke=12.

func _detonate(a:Citizen):
	var muted:bool=squad!=null and squad.muted
	if squad and a.collateral:squad.muted=true
	a.fuse=-1.
	a.scorched=true
	a.wear=1.
	vehicle_motion.fit(a)
	a.smoke=14.
	var core:=a.position+Vector3.UP*.81
	_city.queue_sound("blast",core,1.,.9)
	_debris(a,false)
	panic(core,25.)
	# A chain reaction can have several detonations inside one FX cooldown.
	_city.damage(core,6.9,30.,true)
	_crash(core,1.38)
	havoc.emit(35.,core)
	for b in units:
		if b==a or b.broken or not b.visible or b.buoyancy>0.:continue
		var d:=b.position+Vector3.UP*b.height-core
		if d.length_squared()>80.:continue
		var strength:=1.-d.length()/9.
		if b.kind=="prop" and strength>.55:shatter(b)
		else:
			impulse(b,(d.normalized()+Vector3.UP*.62).normalized()*(7.+strength*19.))
			if b.kind=="car" and strength>.29:_dent(b,.52)
	if a.buoyancy<=0.:impulse(a,Vector3.UP*5.24)
	if squad:squad.muted=muted

func _ambient_damage(dt:float):
	_emitter_time-=dt
	var emit:=_emitter_time<=0.
	if emit:_emitter_time=.07
	for a in cars:
		if !a.visible or a.broken or a.wear<=0. or a.world_hold!=0:continue
		if a.fuse>0.:
			a.fuse-=dt
			if a.fuse<=0.:_detonate(a)
		if a.smoke<=0.:continue
		a.smoke-=dt
		if not emit or not fx or _player.distance_squared_to(a.position)>90.*90.:continue
		var vent:=a.vehicle_transform()*Vector3(0.,a.height,-a.length*.32)
		var burning:=a.fuse>0. or a.smoke>8.
		fx.puff(vent+Vector3(_rng.randf_range(-.4,.4),0,_rng.randf_range(-.4,.4)),Vector3(.5,_rng.randf_range(1.6,2.8),.2),_rng.randf_range(.7,1.1),_rng.randf_range(1.4,2.6),Color(.09,.088,.09),.62*minf(1.,a.smoke*.5),1. if burning and _rng.randf()<.55 else 0.)
		if burning and _rng.randf()<.2:fx.light(vent+Vector3.UP*.5,1.7,7.,Color("ff8a3c"))
	if not emit:return
	for a in props:
		if a.jet<=0.:continue
		a.jet-=.07
		if _player.distance_squared_to(a.position)>44.*44.:continue
		for j in 3:
			_fragment(a.position+Vector3.UP*.11,Vector3(_rng.randf_range(-1.44,1.44),_rng.randf_range(8.4,12.7),_rng.randf_range(-1.4,1.4)),Vector3(.075,.24,.071),Color("b1e2ec"),1,1.06,a.position.y)

# ---- flight and impact ----

func _contact_sound(a:Citizen,point:Vector3,speed:float):
	var gain:=clampf(speed*.032,.2,.92)
	if a.kind=="car":
		_city.queue_sound("crash",point,gain,.9 if a.length>5.4 else 1.)
	elif a.item:
		_city.kit.contact(a.item,point,gain*.79)
	else:
		_city.queue_sound("cloth",point,gain*.54,.86)

var _colliders:Dictionary={}
var _grid_fresh:=false

# A handful of reusable query bodies, independent of the crowd render batches.
# They occupy no collision layer and never move. test_move sweeps the full hull
# from the supplied transform, including the edges of a vehicle and thin floors.
var _hulls:Dictionary={}
var _sweep_hit:=KinematicCollision3D.new()
func _hull(a:Citizen)->CharacterBody3D:
	if a.kind=="car":return vehicle_motion.body_for(self,a)
	var key:int=-1 if a.kind=="person" else 100+a.item.kind
	if _hulls.has(key):return _hulls[key]
	var body:=CharacterBody3D.new()
	body.collision_layer=0
	body.collision_mask=1
	body.position.y=-500.
	var solid:=CollisionShape3D.new()
	if a.kind=="person":
		var capsule:=CapsuleShape3D.new()
		capsule.radius=.34
		capsule.height=1.58
		solid.shape=capsule
		solid.position.y=.84
	else:
		var box:=BoxShape3D.new()
		box.size=Vector3(a.radius*1.65,a.height*1.8,a.radius*1.65)
		solid.shape=box
		solid.position.y=box.size.y*.5+.045
	body.add_child(solid)
	add_child(body)
	_hulls[key]=body
	return body

func _sweep(a:Citizen,to:Vector3,held:bool)->Vector3:
	var body:=_hull(a)
	var vehicle:=a.kind=="car"
	var from:Transform3D=vehicle_motion.sweep_transform(a) if vehicle else Transform3D(Basis.IDENTITY,a.position)
	var offset:=from.origin-a.position
	var motion:=to-a.position
	# Falling behind, a line is enough for small things high up in the open. What it touches is swept in full.
	if strained and not vehicle and not held and a.position.y>a.landing_y+2.5:
		var core:=a.position+Vector3.UP*a.height
		if _city._ray(core,core+motion+motion.normalized()*(a.radius+.3)).is_empty():return to
	# Hero collides on layer 2. Reuse the same shape cast so a wall or
	# glass panel can still take the hit before she does. A telekinetically
	# held object and a throw leaving her hands must travel unobstructed.
	var mask:=1
	if _hero and not held and a.kind!="person":
		var toward:=_hero.position+Vector3.UP*(_hero_mid-a.height)-a.position
		if toward.dot(motion)>0.:mask|=2
	if body.collision_mask!=mask:body.collision_mask=mask
	var hit:=_sweep_hit
	for layer in 4:
		if motion.length_squared()<.00000001:return from.origin-offset
		if not body.test_move(from,motion,hit,.008):return from.origin+motion-offset
		var normal:=hit.get_normal()
		var point:=hit.get_position()
		var speed:=maxf(0.,-normal.dot(a.vel))
		var floor_hit:=normal.y>.68 and (motion.y<=0. if vehicle else a.vel.y<=0.)
		from.origin+=hit.get_travel()
		if mask==3 and hit.get_collider_rid()==_hero.get_rid():
			if speed>4.:
				_contact_sound(a,point,speed)
				_crash(point,speed*(.033 if vehicle else .021))
				if vehicle:_dent(a,minf(.8,speed*.021))
				elif speed>19.:
					a.position=from.origin
					shatter(a)
					return from.origin
			# Carry a glancing impact past the player. A falling item needs
			# a lateral kick too, or it can keep bouncing on her head.
			a.vel=a.vel.slide(normal)*.78+normal*maxf(2.7,speed*.43)
			if normal.y>.55:
				var side:=_flat(from.origin-_hero.position).normalized()
				if side==Vector3.ZERO:side=Vector3.RIGHT
				a.vel+=side*3.8
			return from.origin-offset
		var threshold:=14. if vehicle else (24. if a.kind=="person" else 21.)
		# A forceful impact can breach masonry. Slow throws only break glass.
		# Never accept a nearby pane breaking as proof that the path is clear.
		var pierced:=false
		var repeated:=vehicle and (a.landed if floor_hit else (a.wall_time>0. and normal.dot(a.wall_normal)>.91))
		if not held and not repeated and hit.get_collider_rid()!=_city._land and speed>threshold:
			var radius:=clampf(2.1+speed*.043,2.7,5.9) if vehicle else clampf(.8+speed*.032,1.5,3.1)
			var force:=clampf(speed*(.62 if vehicle else .29),6.,52.)
			# Centre the hole on the thing itself: a contact point can be one of its corners.
			var middle:=point if vehicle else from.origin-offset+Vector3.UP*a.height
			if not vehicle:middle-=normal*normal.dot(middle-point)
			_city.damage(middle,radius,force,vehicle)
			pierced=true
		elif not repeated and absf(normal.y)<.45 and speed>9.:
			pierced=_city.smash(point,1.1+a.radius*.5)
		if pierced:
			var remaining:=hit.get_remainder()
			var step:=motion.normalized()*.065
			if not body.test_move(from,step,null,.006):
				_contact_sound(a,point,speed)
				_crash(point,speed*(.03 if vehicle else .018))
				if vehicle:_dent(a,minf(1.,speed*.018))
				var keep:=.8 if speed<=threshold else (.72 if vehicle else .57)
				a.vel*=keep
				motion=remaining*keep
				continue
		# Floor restitution and the transition back to walking happen in _fall.
		if floor_hit:
			if vehicle:
				# A wheel may touch a ledge while the centre is above a hole.
				# Preserve the whole hull's safe travel, then spend the rest
				# of this step sliding instead of losing horizontal motion.
				a.floor_hit_y=from.origin.y-offset.y
				a.floor_point=point
				from.origin.y+=.004
				motion=_flat(hit.get_remainder())
				continue
			from.origin.y=point.y
			return from.origin
		if not held and not repeated and speed>6.:
			_contact_sound(a,point,speed)
			if speed>10.:
				_crash(point,speed*(.034 if vehicle else .018))
				if vehicle:_dent(a,minf(1.,speed*.026))
				elif a.kind=="person" and speed>14.:hurt(a,(speed-6.)/14.)
				elif a.kind=="prop" and speed>19.:
					a.position=from.origin
					shatter(a)
					return from.origin
		var tangent:=a.vel.slide(normal)
		if vehicle and not held and speed>1.:
			vehicle_motion.wall(a,point-(from.origin-offset),normal,speed)
		if a.kind=="person":
			a.wall_normal=normal
			a.wall_point=point
			a.wall_time=.28
		a.vel=tangent*.74+normal*speed*(.23 if vehicle else .32)
		if held:return from.origin-offset
		motion=hit.get_remainder().slide(normal)*.74
	return from.origin-offset

func _inertia(a:Citizen)->float:
	if a.kind=="car":return clampf(3.+a.width*a.length*maxf(.86,a.height),8.,37.)
	if a.kind=="person":return 1.
	return clampf(a.radius*a.height*2.4,.28,2.65)

func _impact(a:Citizen,old:Vector3):
	# Slow non-vehicles cannot hit anything. Skip building the spatial grid.
	if a.kind!="car" and (a.damage_cd>.10 or a.vel.length_squared()<10.24*10.24):return
	if not _grid_fresh:
		_grid_fresh=true
		_colliders.clear()
		for unit in units:
			if unit.broken or not unit.visible or unit.sinking or unit.world_hold>1:continue
			var cell:=Vector2i(floori(unit.position.x*.2),floori(unit.position.z*.2))
			if not _colliders.has(cell):_colliders[cell]=[]
			_colliders[cell].append(unit)
	var center:=a.position+Vector3.UP*a.height
	var origin:=old+Vector3.UP*a.height
	var delta:=center-origin
	var speed:=a.vel.length()
	var length_sq:=delta.length_squared()
	if length_sq<.000001:return
	var first:Citizen=null
	var fraction:=2.
	var toward:=Vector3.ZERO
	var reach:=a.length*.5+6.7 if a.kind=="car" else a.radius+1.51
	var min_p:=Vector2i(floori((minf(center.x,origin.x)-reach)*.2),floori((minf(center.z,origin.z)-reach)*.2))
	var max_p:=Vector2i(floori((maxf(center.x,origin.x)+reach)*.2),floori((maxf(center.z,origin.z)+reach)*.2))
	for x in range(min_p.x,max_p.x+1):
		for z in range(min_p.y,max_p.y+1):
			for b:Citizen in _colliders.get(Vector2i(x,z),[]):
				if b==a or b.broken or b.buoyancy>0. or b.get_instance_id()==a.last_hit:continue
				if (a.kind!="car" or b.kind!="car") and (a.damage_cd>.10 or b.damage_cd>.14):continue
				var point:=b.position+Vector3.UP*b.height
				var offset:=point-origin
				var forward:=offset.dot(delta)
				if a.kind=="car" and b.kind=="car":
					if forward<=0. or absf(offset.y)>a.height+b.height+delta.length()+2.2:continue
					var contact:Vector4=vehicle_motion.sweep_pair(a,b,delta)
					if contact.w>=fraction:continue
					var normal:=Vector3(contact.x,contact.y,contact.z)
					if (a.vel-vehicle_motion.velocity(b)).dot(normal)<4.:continue
					if not _city._ray(origin+delta*contact.w,point).is_empty():continue
					first=b
					fraction=contact.w
					toward=normal
					continue
				if speed<10.24:continue
				if forward<=0. or (b.vel-a.vel).length_squared()<42.25:continue
				var radius:=a.radius+b.radius+.13
				var discriminant:=forward*forward-length_sq*(offset.length_squared()-radius*radius)
				if discriminant<0.:continue
				var u:=maxf(0.,(forward-sqrt(discriminant))/length_sq)
				if u>1. or u>=fraction:continue
				if not _city._ray(origin+delta*u,point).is_empty():continue
				first=b
				fraction=u
				toward=(point-origin-delta*u).normalized()
	if not first:return
	var contact:=origin+delta*fraction
	var closing:float=(a.vel-vehicle_motion.velocity(first)).dot(toward)
	if closing<4.:return
	# Share normal momentum according to mass. A body cannot launch a truck as
	# far as another truck can, and a glancing hit retains tangential speed.
	var mass:=_inertia(a)
	var share:=mass/(mass+_inertia(first))
	var shove:=minf(66.,closing*1.24*share)
	var spot:=contact+toward*a.radius
	var yaw_kick:=0.
	if a.kind=="car" and first.kind=="car":
		var side:=Vector3.UP.cross(toward).normalized()
		var arm:float=clampf((first.position-contact).dot(side)*.5,-vehicle_motion.reach(a,side),vehicle_motion.reach(a,side))
		spot=contact+toward*vehicle_motion.reach(a,toward)+side*arm
		a.spin.y=clampf(a.spin.y-arm*closing*(1.-share)*.37/a.length,-3.,3.)
		yaw_kick=arm*closing*share*.37/first.length
	a.position=contact-Vector3.UP*a.height
	_contact_sound(first if first.kind=="car" else a,spot,closing)
	if first.kind=="prop" and shove>24.:shatter(first)
	else:
		impulse(first,toward*shove+Vector3.UP*minf(4.,shove*.14))
		if yaw_kick!=0.:first.spin.y=clampf(first.spin.y+yaw_kick,-3.,3.)
		first.damage_cd=.26
		first.last_hit=a.get_instance_id()
	a.last_hit=first.get_instance_id()
	a.vel-=toward*closing*1.24*(1.-share)
	a.damage_cd=.18
	if a.kind=="car":_dent(a,closing*.026*(1.-share))
	if closing>10.:_crash(spot,closing*(.031 if a.kind=="car" or first.kind=="car" else .017))
	if speed>18.:panic(spot,11.)

func _fall(a:Citizen,dt:float):
	if a.sinking:
		_submerge(a,dt)
		return
	# Pass the cause on through secondary collisions. Restore it here,
	# including paths where movement returned early after a wall impact.
	if a.collateral and squad and !squad.muted:
		squad.muted=true
		_fall_motion(a,dt)
		squad.muted=false
	else:_fall_motion(a,dt)

func _fall_motion(a:Citizen,dt:float):
	if a.kind=="car":
		vehicle_motion.step(self,a,dt)
		return
	a.airborne+=dt
	var old:=a.position
	var held:=a.buoyancy>0.
	if held:
		a.buoyancy=maxf(0.,a.buoyancy-dt)
		var desired:=a.point
		desired.y+=.11*sin(_clock*3.42+a.slot)
		a.vel=((desired-old)*10.8).limit_length(76.)
		if a.surge<=0.:
			a.rotation.y+=dt*.52
			a.rotation.x=lerp_angle(a.rotation.x,.12*cos(_clock*2.77+a.slot),minf(1.,dt*4.))
			a.rotation.z=lerp_angle(a.rotation.z,.19*sin(_clock*1.83+a.slot),minf(1.,dt*3.))
	else:
		a.vel.y=maxf(-62.,a.vel.y-24.*dt)
		a.vel.x*=1.-.235*dt
		a.vel.z*=1.-.235*dt
		if a.order!="possess":
			a.rotation.y+=dt*minf(3.,.11*a.vel.length())
			if a.kind=="person":a.rotation.x+=dt*minf(7.,1.+a.vel.length()*.22)
			else:a.rotation.z+=dt*2.6
		elif a.host_input.length_squared()>1.:
			a.heading=a.host_input.normalized()
			a.rotation.y=lerp_angle(a.rotation.y,_yaw(a.heading),minf(1.,dt*7.))
	var to:=old+a.vel*dt
	to=_city.fence(to)
	var wish:=to.y
	to=_sweep(a,to,held)
	if a.broken:return
	a.position=to
	if not held and sink(a,old):return
	if not held and a.vel.length_squared()>(105. if to.distance_squared_to(_player)<4900. else 400.):_impact(a,old)
	a.mode=3.
	if a.broken:return
	if a.kind=="person":_play(a,"run" if not held else "excited",.15)
	# A contact with another moving body may have shortened this step.
	# High up, the ground below is looked for less often. It is measured at once when something stopped the fall.
	var ground:=a.landing_y
	if held and a.position.y>1.5:ground=_city.street_y(a.position.x,a.position.z)
	elif a.airborne<.05 or a.position.y>wish+.004 or (a.vel.y<=0. and a.position.y+a.vel.y*.12<ground+.6) or (_beat+a.slot)%(2 if halved else 4)==0:ground=_city.floor_at(a.position+Vector3.UP*.13)
	a.landing_y=ground
	if a.position.y<=ground and a.vel.y<=0.:
		a.position.y=ground
		if held:return
		if a.vel.y< -5.5:
			_contact_sound(a,a.position,-a.vel.y)
		if a.vel.y< -17.:hurt(a,2.) # six metres or more
		if a.vel.y< -17. and a.kind=="prop":
			shatter(a)
			return
		if a.order=="possess":
			a.squat=1.
			a.hard=smoothstep(4.,18.,-a.vel.y)
			if a.hard>.4 and fx:fx.dust(a.position,a.radius+.5,4)
		if a.order!="possess" and (a.vel.y< -9.5 or _flat(a.vel).length_squared()>130.):
			a.vel.y=absf(a.vel.y)*.31
			a.vel.x*=.69
			a.vel.z*=.69
			if fx:fx.dust(a.position,a.radius+.4,3)
		else:
			a.free_fall=false
			a.airborne=0.
			a.vel=Vector3.ZERO
			a.speed=0.
			a.mode=0.
			var side:=roundf(wrapf(a.rotation.z,-PI,PI)/(PI*.5))*PI*.5
			# an uprooted tree comes to lie on its side, never on its roots or its crown
			if a.item and _city.kit._tree[a.item.kind]==1 and absf(absf(side)-PI*.5)>.1:side=PI*(.5 if a.slot%2 else -.5)
			a.rest=Vector2(0.,side)
			if a.kind=="person" and a.order!="possess":
				a.rotation.z=0.
				a.ragtime=DOWN if a.out else maxf(a.ragtime,.58 if a.balance else 1.5)
				a.scared=maxf(a.scared,5.)
				a.danger=_player
	elif not held and a.airborne>15.:a.vel.y=minf(a.vel.y,-20.)

# ---- running ----

func _impulse_before(a:Citizen,b:Citizen)->bool:
	return a.impact_rank<b.impact_rank

## Movement checks steps and ledges. A stationary occupant or a wreck that
## landed on a floor needs a fresh check when the building changes below it.
## Stagger casts above street level so unaffected street traffic pays nothing.
func _check_footing(a:Citizen):
	if a.free_fall or a.buoyancy>0. or a.position.y<.32:return
	if a.order!="possess" and (_beat+a.slot)%(2 if halved else 4)!=0:return
	if a.post.get("seat",false) and _spot_intact(a.post):return
	if a.kind=="car" and vehicle_motion.support(self,a,.09)>-INF:return
	var below:float=_city.floor_at(a.position+Vector3.UP*.18)
	if a.position.y-below<.38:return
	if a.kind=="car":
		_walkspace.forget(a)
		a.sliding=false
		a.landed=false
	if a.kind=="person":
		_stand(a)
		a.path.clear()
		a.lit=0.
		a.balance=false
		a.ragtime=0.
		a.host_input=Vector3.ZERO
	a.vel=_flat(a.heading)*minf(a.speed,5.)
	a.speed=0.
	a.airborne=0.
	a.moved=true
	a.free_fall=true
	a.mode=3.
	a.landing_y=below

var _turn:=0
var _turn_car:=0
func _in_ruins(p:Vector3)->bool:
	return _city.burnt and _city.HOME.has_point(Vector2(p.x,p.z))

func _retire_ruins(a:Citizen):
	if a.guard:
		squad._dismiss(a)
	elif a.war:
		squad._garage(a)
	elif a.kind=="person":
		_retire(a)
	else:
		a.visible=false
		_walkspace.forget(a)
		_reset(a)
		_mend(a)

## The bomb leaves nobody and no car behind.
func clear_ruins():
	for a:Citizen in people+cars:
		if not a.visible or not _in_ruins(a.position):continue
		# The blast also consumes airborne vehicles, seated people and ragdolls.
		if _busy(a):
			_reset(a)
			a.order=""
		_retire_ruins(a)

func _refresh():
	# only a few searches for a free place at a time: beside the water most of them find none
	var tries:=0
	for k in CROWD[3]:
		if tries>=5:break
		_turn=(_turn+1)%CROWD[3]
		var a:=people[_turn]
		if _busy(a):continue
		if not a.visible:
			if a.slot>=CROWD[quality]:continue
			tries+=1
			a.visible=_spawn_ped(a,false)
			if not a.visible:continue
		var d:=_flat(a.position-_player).length_squared()
		if a.order=="" and (d>(250.*250. if _on_bridge(a,DECK_WALK) else 112.*112.) or ((a.broken or a.out) and d>84.*84.)) and not _watched(a):
			tries+=1
			_spawn_ped(a,false)
	tries=0
	for k in TRAFFIC[3]:
		if tries>=3:break
		_turn_car=(_turn_car+1)%TRAFFIC[3]
		var a:=cars[_turn_car]
		if _busy(a) or (a.visible and _returning(a)):continue
		if not a.visible:
			if a.slot<TRAFFIC[quality]:
				tries+=1
				a.visible=_spawn_car(a,false)
			continue
		var d:=_flat(a.position-_player).length_squared()
		if d>(350.*350. if _on_bridge(a,DECK_CARS) else 158.*158.) or a.held>30. or ((a.broken or a.moved) and d>99.*99.):
			if _watched(a):continue
			tries+=1
			_spawn_car(a,false)
			if strained:break # one at a time
	if _player.x>0.:_fill_bridge()
	_avoidance()
	if _home.distance_squared_to(_flat(_player))>144.:
		_home=_flat(_player)
		_scatter_parked()

var fight_lod:=false
var _planned_early:=false

# At 30 Hz the intermediate physics tick has no crowd movement. Use it
# for the next group of drivers, without changing the planning rate.
func plan_between_updates():
	if _planned_early:return
	_drive_plan(_plans%PARTS)
	_plans+=1
	_planned_early=true
var strained:=false # the machine is falling behind: far people and loose limbs get less
func tick(dt:float,player:Vector3,combat:bool):
	_player=player
	_clock+=dt
	_combat=combat
	_alarm=maxf(0.,_alarm-dt)
	_dispatch_time-=dt
	_siren_time-=dt
	_crash_delay-=dt
	_ai_delay-=dt
	_bind_delay-=dt
	_spot_delay-=dt
	_grid_fresh=false
	var now_ns:=int(_clock/PHASE)%2==0
	if _ns!=now_ns:
		_ns=now_ns
		_city.set_signal(_ns)
		_ai_delay=0.
	# slow work is spread over different frames
	if _ai_delay<=0.:
		_refresh()
		_ai_delay=.238 if strained or fight_lod else .119
	elif _bind_delay<=0.:
		_bind_props()
		_bind_delay=.4
	elif _spot_delay<=0.:
		_fill_spots()
		_spot_delay=.6 if strained or fight_lod else .3
	# a quarter of the drivers every other step, each of them eight times a second
	if _planned_early:
		_planned_early=false
	elif halved or _beat%2==0:
		_drive_plan(_plans%PARTS)
		_plans+=1
	_beat+=1
	reactive.start()
	reactive.clock=_clock
	_impacted.clear()
	for a in people:
		if a.broken or not a.visible or a.world_hold!=0:continue
		a.wall_time=maxf(0.,a.wall_time-dt)
		a.recoil=maxf(0.,a.recoil-dt)
		# A chair can be lifted between AI updates. Release the seated pose
		# before the next draw even when this person's movement is throttled.
		if a.post.get("seat",false) and not _spot_intact(a.post):_stand(a)
		if a.position.y>.32:_check_footing(a)
		if a.grappled and !a.free_fall:
			a.rig=null
			_animate(a,dt)
			continue
		if a.still>=0:
			if a.free_fall:reactive.release(a)
			else:
				a.damage_cd=maxf(0.,a.damage_cd-dt)
				continue
		elif a.out and not a.free_fall and a.ragtime<DOWN-2.6 and a.ragtime>DOWN-9.:
			if reactive.settle(a,"female" in _casting[a.look]):continue
		if a.free_fall:_fall(a,dt)
		else:
			# people further off think less often, in longer steps
			var far:=a.position.distance_squared_to(player)
			var every:=1 if far<(400. if strained else 900.) or a.order=="possess" or a.rig else (2 if far<3600. else (4 if far<8100. else 6))
			a.owed+=dt
			if fight_lod and far>324. and !a.hostile and a.order=="" and !a.rig and !a.grappled:
				every=2 if far<900. else (3 if far<3600. else 6)
			elif fight_lod and every>1 and not a.hostile and not a.free_fall:
				every=3 if far<3600. else 6
			if halved:every=(every+1)/2
			if fight_lod and halved and far>3600. and a.order=="" and !a.hostile and !a.rig and !a.grappled and a.ragtime<=0.:
				every=4 if far<8100. else 5
			if (_beat+a.slot)%every:continue
			_walk(a,a.owed)
			if not a.company.is_empty():_unmix(a,a.owed)
		var step:=a.owed if a.owed>0. else dt
		a.owed=0.
		if (a.free_fall or a.ragtime>0.) and a.order!="possess" and !a.broken:
			var weight=a.position.distance_squared_to(player)
			if weight<(2704. if a.rig else 2116.) and (a.rig or a.free_fall or not a.out):
				# Prefer held and close bodies. Hysteresis keeps two
				# similarly distant actors from swapping detail every tick.
				a.impact_rank=(weight*(.69 if a.rig else 1.))-(400. if a.buoyancy>0. else 0.)
				_impacted.append(a)
			else:a.rig=null
		else:
			a.rig=null
			a.balance=false
		if a.reform<1.:a.reform=minf(1.,a.reform+step*3.2)
		a.damage_cd=maxf(0.,a.damage_cd-step)
		if a.order=="possess":
			a.squat=maxf(0.,a.squat-step/lerpf(.32,.75,a.hard))
			a.aloft=move_toward(a.aloft,1. if a.free_fall else smoothstep(0.,.45,a.squat),step*(9. if a.free_fall or a.squat>0. else 6.))
		_animate(a,step)
	# Everyone still uses swept collisions. Only limb work has a distance
	# budget. Three atlas rows stay free for close combat and recoil.
	var budget:int=8 if strained else ([6,7,9,13] if fight_lod else [8,12,17,19])[quality]
	if _impacted.size()>3:_impacted.sort_custom(_impulse_before)
	for n in _impacted.size():
		var actor=_impacted[n]
		if n<budget:reactive.step(actor,dt,"female" in _casting[actor.look],true)
		else:actor.rig=null
	var airborne:int=reactive.start_airborne()
	for a in cars:
		if a.broken or not a.visible or a.world_hold!=0:continue
		if a.moved and a.position.y>.32:_check_footing(a)
		if a.reform<1.:a.reform=minf(1.,a.reform+dt*3.2)
		a.damage_cd=maxf(0.,a.damage_cd-dt)
		if a.free_fall:
			_fall(a,dt)
			if not a.free_fall and not a.sinking:_walkspace.vehicle(a)
		elif a.war and not a.moved:squad.drive(a,dt)
		elif not a.parked or a.moved:_traffic(a,dt)
	reactive.finish_airborne(airborne)
	# Check after motion, before drawing. Even a long, throttled walking step
	# cannot leave a new arrival in the ruins for a frame. Keep held objects.
	if _city.burnt:
		for a in people:
			if a.visible and _in_ruins(a.position) and not _busy(a):_retire_ruins(a)
		for a in cars:
			if a.visible and _in_ruins(a.position) and not _busy(a):_retire_ruins(a)
	for a in props:
		if a.broken or not a.item or a.world_hold!=0:continue
		if a.reform<1.:a.reform=minf(1.,a.reform+dt*3.2)
		if not a.moved:continue
		a.damage_cd=maxf(0.,a.damage_cd-dt)
		if a.free_fall:_fall(a,dt)
		else:_settle(a,dt)
		if a.item and not a.broken and not a.sinking:_carry(a)
	if _alarm>0. and _siren_time<=0.:
		var near:Citizen=null
		var best:=150.
		for car in cars:
			if not car.police or car.sinking or car.broken or not car.visible:continue
			var dist:=_player.distance_to(car.position)
			if dist<best:near=car;best=dist
		if near:siren.emit(near.position+Vector3.UP)
		_siren_time=3.4
	if fx and _alarm>0.:
		for car in cars:
			if car.police and car.visible and not car.sinking and not car.broken and car.wear<.6 and car.position.distance_squared_to(_player)<8100.:
				var left:=sin(_clock*16.)>0.
				fx.flash(car.position+Vector3.UP*(car.height*2.+.05)+car.basis.x*(.35 if left else -.35),1.5,Color(1.,.1,.12) if left else Color(.15,.3,1.),.8)
	_ambient_damage(dt)
	if not _fragments.is_empty():_fragments_tick(dt)
