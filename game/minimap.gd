extends RefCounted
## Round street map in the corner. The island is painted once into a picture; drawing it is one textured polygon.
const SCALE=1.6          # pixels to the metre
const AREA=Rect2(-320,-320,1360,640) # what the picture covers
const R=112.             # radius on the 1080p layout
const SIGHT_OPACITY:=.40
const ALERT_RED:=Color("ff334e")
const ALERT_BLUE:=Color("327dff")
const FOOD=["cafe","bar","restaurant","grocery"]
const TONE={water=Color("16303f"),road=Color("3a3944"),walk=Color("625c67"),park=Color("48704a"),wall=Color("aa9e9c"),rubble=Color("6b4238"),food=Color("ffb45c"),shop=Color("58d6c9"),home=Color("fff4eb")}
var image:Image
var picture:ImageTexture
var metres=90.           # what the radius shows; opens up with height and speed
var _down={}             # buildings painted as rubble
var _check=0.

func bake(city):
	image=Image.create(int(AREA.size.x*SCALE),int(AREA.size.y*SCALE),false,Image.FORMAT_RGBA8)
	image.fill(TONE.water)
	for land:Rect2 in [city.HOME,city.ISLE]:
		_fill(land,TONE.walk)
		_fill(land.grow(-5.),TONE.road)
	_fill(Rect2(306,-12,408,24),TONE.walk)
	_fill(Rect2(306,-7,408,14),TONE.road)
	for x in range(-5,17):
		for z in range(-5,5):
			if city.inland(x*60+30.,z*60+30.)<0.:continue
			_fill(Rect2(x*60+7,z*60+7,46,46),TONE.park if Vector2i(x,z) in city.PARKS else TONE.walk)
	for b in city.buildings:_building(b)
	picture=ImageTexture.create_from_image(image)

func _fill(r:Rect2,c:Color):
	var a=((r.position-AREA.position)*SCALE).round()
	image.fill_rect(Rect2i(a,((r.end-AREA.position)*SCALE).round()-a),c)

func _building(b):
	if !b.rect.has_area():return
	_fill(b.rect,TONE.rubble if b.lost else TONE.wall.darkened(clampf(.34-b.top()*.004,0.,.3)))
	if b.lost:return
	# a coloured mark for every door you can walk through
	for u in b.units:
		for d in u.get("doors",[]):
			_fill(Rect2(d[0].x-1.3,d[0].z-1.3,2.6,2.6),TONE.home if u.type in ["lobby","entry","hotel"] else (TONE.food if u.type in FOOD else TONE.shop))

func tick(dt:float,city,height:float,speed:float):
	metres=lerpf(metres,clampf(82.+height*.7+speed*.9,82.,190.),1.-exp(-dt*2.))
	_check-=dt
	if _check>0. or !picture:return
	_check=.5
	var changed=false
	for b in city.buildings:
		if b.lost!=_down.has(b):
			if b.lost:_down[b]=true
			else:_down.erase(b)
			_building(b)
			changed=true
	if changed:picture.update(image)

## Offset from the middle of the map for a point in the world.
func place(at:Vector3,hero:Vector3,yaw:float)->Vector2:
	return Vector2(at.x-hero.x,at.z-hero.z).rotated(yaw)*R/metres

## Use the actual unit position, even when its icon is pinned to the rim.
func _sight(ui,w,a,hero:Vector3,yaw:float,mid:Vector2,rim:PackedVector2Array,tint:Color):
	var offset:=place(a.position,hero,yaw)
	var reach:float=w.sight_range(a)*R/metres
	if offset.length()>R+reach:return
	var origin:=mid+offset
	var heading:float=w.sight_direction(a).angle()+yaw
	var half:float=w.SIGHT_HALF_ANGLE
	var fan:=PackedVector2Array([origin])
	for i in 13:
		fan.append(origin+Vector2.from_angle(heading+lerpf(-half,half,i/12.))*reach)
	var color:=Color(tint,SIGHT_OPACITY)
	if offset.length()+reach<=R:
		ui.pen.draw_colored_polygon(fan,color)
	else:
		for clipped in Geometry2D.intersect_polygons(fan,rim):
			if clipped.size()>=3:ui.pen.draw_colored_polygon(clipped,color)

func draw(ui,g,mid:Vector2):
	if !picture:return
	var hero=g.magic.host.position if g.magic.host else g.body.position
	var pts=PackedVector2Array()
	var uv=PackedVector2Array()
	for i in 48:
		var s=Vector2.from_angle(TAU*i/48.)*R
		pts.append(mid+s)
		var w=Vector2(hero.x,hero.z)+s.rotated(-g.yaw)*metres/R
		uv.append((w-AREA.position)/AREA.size)
	ui.pen.draw_circle(mid,R+5.,Color(ui.DK,.8),true,-1.,true)
	ui.pen.draw_colored_polygon(pts,Color(1,1,1,.93),uv,picture)
	if g.combat and !g.wanted.boss.on and g.wanted.seen:
		# Tint the map itself, underneath the markers and compass.
		var phase:=.5-.5*cos(g.seconds*TAU*1.2)
		var tint:=ALERT_RED.lerp(ALERT_BLUE,smoothstep(.15,.85,phase))
		ui.pen.draw_colored_polygon(pts,Color(tint,SIGHT_OPACITY))
	elif g.combat and !g.wanted.boss.on:
		# Draw the fields beneath all the markers. Foot patrols have no cone.
		for a in g.wanted._vehicles:
			if g.wanted.can_scan(a):
				_sight(ui,g.wanted,a,hero,g.yaw,mid,pts,Color("4f9bff") if a.police else Color("ffc170"))
		for a in g.wanted.units:
			if g.wanted.can_scan(a):
				_sight(ui,g.wanted,a,hero,g.yaw,mid,pts,ui.RED)
	for car in g.pop.cars:
		if !car.visible or car.sinking or car.broken or car.wear>=.84:continue
		var responding:bool=g.combat and car.war and !car.moved and car.job!=""
		if !responding and (!car.police or g.combat):continue
		var p=place(car.position,hero,g.yaw)
		if p.length()>R*1.6 or (!responding and p.length()>R-5.):continue
		var pin:Vector2=mid+p.limit_length(R-7.)
		if responding and !car.police:
			if car.job=="drive" or car.model=="tank":
				ui.kite(pin,7.5,ui.DK,true)
				ui.kite(pin,5.6,Color("ffc170"),true)
		else:ui.pen.draw_circle(pin,4.5,Color("4f9bff") if fmod(g.seconds,.5)<.25 else Color.WHITE)
	if g.combat:
		for a in g.pop.people+g.wanted.units:
			if a.hostile and a.visible and !a.broken:
				var p=place(a.position,hero,g.yaw)
				if p.length()<R*1.6:ui.kite(mid+p.limit_length(R-6.),6.,ui.RED,true)
		if g.wanted.boss.on:ui.kite(mid+place(g.wanted.boss.unit.position,hero,g.yaw).limit_length(R-8.),12.,Color("8dff62"),true)
		if g.wanted.doom and g.wanted.doom.escaping():
			var destination:=mid+place(g.wanted.doom.refuge,hero,g.yaw).limit_length(R-12.)
			ui.kite(destination,10.,Color("69fff4"),true)
		if g.wanted.doom and g.wanted.doom.locked:
			var pin:=mid+place(g.wanted.doom.tower_base,hero,g.yaw).limit_length(R-12.)
			ui.pen.draw_circle(pin,10.,Color("210b14"))
			ui.kite(pin,8.,Color("ff3757"),true)
	ui.arc(mid,R+1.,Color(ui.A,.75),2.4)
	var north=mid+Vector2(0,-1).rotated(g.yaw)*(R+1.)
	ui.pen.draw_circle(north,12.,ui.DK,true,-1.,true)
	ui.center("N",north+Vector2(0,6),16,ui.W,ui.bold)
	# the player: an arrow that turns with the hero
	var turn=g.yaw-g.hero.rotation.y
	var arrow=PackedVector2Array()
	for q in [Vector2(0,-12),Vector2(8,9),Vector2(0,5),Vector2(-8,9)]:arrow.append(mid+q.rotated(turn))
	ui.pen.draw_colored_polygon(arrow,ui.RED)
	arrow.append(arrow[0])
	ui.pen.draw_polyline(arrow,ui.W,1.6,true)
