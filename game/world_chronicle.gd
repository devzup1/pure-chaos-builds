extends RefCounted
## Local time slice. Sample nearby vehicles at 12 Hz and interpolate their actual
## transforms in reverse. Slabs use the city's original collapse equation; keep
## physics disabled until repair() checks the hero and reinstates the room.
const SPAN:=5.
const HZ:=12.
const LIFE:=2.55
const REACH:=51.
const AURA:=Color(.93,.32,.096)
var g
var cars:={}
var tracks:={}
var chips:=[]
var repairs:=[]
var towers:={}
var ease:=0.
var now:=0.
var sample_in:=0.
var origin:=Vector3.ZERO
var pulse:=0.
var returning:=false
var dial:=Basis.IDENTITY
var dial_pos:=Vector3.ZERO

func _snapshot(a)->Array:
	return [a.transform,a.wear,a.roll,now,a.heading,a.speed,a.moved,a.free_fall,a.vel,a.arc.duplicate(),a.turn_at,a.spin,a.look]

func _record():
	var where=g.body.position
	for a in g.pop.cars:
		if !a.visible or a.sinking or a.world_hold!=0 or a.position.distance_squared_to(where)>78.*78.:
			cars.erase(a)
			continue
		if a.broken:continue
		if !cars.has(a):cars[a]=[]
		var history:Array=cars[a]
		if not history.is_empty():
			var prev=history.back()
			if now-prev[3]>.21 or prev[12]!=a.look or prev[0].origin.distance_squared_to(a.position)>17.*17.:
				history.clear()
		# Stationary vehicles need a single key until they start moving.
		if history.size()>1 and a.transform==history[-1][0] and a.wear==history[-1][1] and a.transform==history[-2][0] and a.wear==history[-2][1]:
			history[-1][3]=now
		else:history.append(_snapshot(a))
		while history.size()>1 and history[1][3]<now-SPAN:history.pop_front()

func start(p:Vector3):
	if returning:return
	origin=p
	dial=g.camera.global_basis
	dial_pos=p-dial.z*5.+Vector3.UP*1.23
	ease=0.
	pulse=0.
	returning=true
	_record()
	for a in cars:
		var h=cars[a]
		if a.world_hold!=0 or !a.visible or h.is_empty() or a.position.distance_to(p)>REACH or h.back()[12]!=a.look or g.magic.grab==a:continue
		if a.broken and h.back()[3]<now-SPAN:continue
		if !a.broken and !a.moved and a.wear<=0. and a.transform==h.front()[0]:continue
		if a.broken:
			a.broken=false
			a.set_meta("broken",false)
			a.reform=.06
		tracks[a]=h
		a.world_hold=2
		a.fuse=-1.
		a.smoke=0.
		a.buoyancy=0.
		a.free_fall=false
		a.vel=Vector3.ZERO
		a.moved=true
		a.speed=0.
		g.pop._walkspace.forget(a)
	cars.clear()
	for c in g.city._scattered:
		if c.source.distance_squared_to(p)>REACH*REACH:continue
		chips.append([c,c.p])
		c.returning=true
		c.life=maxf(.7,c.life)
	for f in g.pop._fragments:
		if f.born.distance_squared_to(p)>REACH*REACH or f.reverse:continue
		f.reverse=true
		f.v=(f.pos-f.born)/.48
		f.pos=f.born
		f.age=0.
		f.time=LIFE*.68
	for b in g.city._lookup(p,REACH):
		if not b.damaged:continue
		repairs.append(b)
		if b.lost and b.sink>=0. and not b.shells.is_empty():
			g.city._falling.erase(b)
			var center=b.rect.get_center()
			var foot=Vector3(center.x,0,center.y)
			towers[b]=[foot]
	for a in g.pop.props:
		if a.item and a.broken and a.world_hold==0 and a.position.distance_squared_to(p)<REACH*REACH:
			g.city.kit.mend(a.item)
	g.fx.wave(p,REACH,AURA,1.4)
	g.fx.light(p,3.,17.,AURA)

func _rise(b,v:Array,f:float):
	if !b.lost:return
	var t=b.sink*(1.-f)
	var drop=6.5*t*t
	var xf=g.city.fall_transform(b,t)
	if b.rubble:b.rubble.pose(t)
	for s in b.shells:
		if (xf*s.box).end.y>g.city.ROAD_Y:s.move_wall(xf)
	for q in b.pieces:
		if (xf*q.bounds).end.y>g.city.ROAD_Y:q.shift(xf)
	var ring_pos=v[0]+Vector3.UP*(b.bounds.end.y-drop)
	if ring_pos.y>0.:
		var r=b.rect.size.length()*.56
		g.fx.ring(ring_pos,r,Vector3.UP,.08,AURA,.73,true)
		g.fx.flash(ring_pos,r*.92,AURA,.47)

func _place(a,h:Array,u:float):
	# The endpoint is the cast time, even after newer samples get popped.
	var stamp=lerpf(now-ease,maxf(h.front()[3],now-ease-SPAN),u)
	while h.size()>2 and h[-2][3]>=stamp:h.pop_back()
	var b=h.back()
	var c=h[-2] if h.size()>1 else b
	var f=inverse_lerp(c[3],b[3],stamp) if b[3]>c[3] else 1.
	f=clampf(f,0.,1.)
	a.transform=c[0].interpolate_with(b[0],f)
	a.wear=lerpf(c[1],b[1],f)
	a.roll=lerpf(c[2],b[2],f)
	a.reform=minf(1.,a.reform+.035)
	g.pop.vehicle_motion.fit(a)
	if pulse<=0.:
		g.fx.flash(g.magic.mid(a),2.65,AURA,.69)
		g.fx.mote(g.magic.mid(a),Vector3.UP*1.7,.34,.6,AURA)
		g.fx.ring(a.position+Vector3.UP*.21,a.width*1.27,Vector3.UP,.033,AURA,.52,true)

func _release_car(a,h:Array):
	if a.world_hold!=2:return
	a.world_hold=0
	var key=h.front()
	g.pop._mend(a)
	g.pop.vehicle_motion.reset(a)
	a.transform=key[0]
	a.roll=key[2]
	a.heading=key[4]
	a.speed=key[5]
	a.moved=key[6]
	a.free_fall=key[7]
	a.vel=key[8]
	a.arc=key[9]
	a.turn_at=key[10]
	a.spin=key[11]
	a.airborne=0.
	a.reform=1.
	a.mode=0.
	a.rest=Vector2.ZERO
	a.broken=false
	a.set_meta("broken",false)
	g.pop.vehicle_motion.fit(a)
	if !a.free_fall:g.pop._walkspace.vehicle(a)

func _remove_tower(b):
	if not towers.has(b):return
	if b.lost:
		# Repair refused because the player occupies the original structure.
		# Rewind displays sunk pieces without clearing damage flags. Hide
		# even these already-gone pieces if the footprint is occupied.
		for s in b.shells:
			s.clear_fragments()
			s.piece.remove(true)
			if s.occluder:s.occluder.visible=false
		for q in b.pieces:q.remove(true)
		if b.rubble:
			b.rubble.pose(b.rubble.finish)
			b.sink=maxf(b.rubble.finish,sqrt((b.bounds.end.y+b.rect.size.length()*.27+1.)/6.5))
	towers.erase(b)

func _end():
	for a in tracks:_release_car(a,tracks[a])
	tracks.clear()
	for q in chips:
		q[0].returning=false
		q[0].life=0.
	chips.clear()
	for b in towers.keys():_remove_tower(b)
	repairs.clear()
	returning=false
	sample_in=0.

func step(dt:float):
	now+=dt
	if !returning:
		sample_in-=dt
		if sample_in<=0.:
			sample_in+=1./HZ
			_record()
		return
	ease+=dt
	pulse-=dt
	var t=clampf(ease/LIFE,0.,1.)
	var f=smoothstep(0.,1.,t)
	for a in tracks:
		if a.world_hold==2:_place(a,tracks[a],f)
	for q in chips:
		var c=q[0]
		c.p=q[1].lerp(c.source,f)+Vector3.UP*(3.8*sin(f*PI))
		c.rot=c.rot*c.spin.transposed()
	for b in towers:_rise(b,towers[b],f)
	if pulse<=0.:pulse=.093
	if t<1.:
		g.fx.ring(origin,REACH*(1.-f)+.22,Vector3.UP,.11,AURA,.85,true)
		_clock(t)
		for i in 2:
			var a=t*TAU*2.+PI*i
			g.fx.flash(origin+Vector3(cos(a),0.,sin(a))*3.,1.21,AURA,.9)
	# Rebuild at most one structure per frame. Finish without blocking if
	# further repairs are needed after the animated return.
	if t>=.92 and !repairs.is_empty():
		var b=repairs.pop_back()
		if b.damaged:
			g.city.repair(origin,REACH,[b])
			var dest=origin.clamp(b.bounds.position,b.bounds.end)
			g.fx.flash(dest,5.,AURA,.84)
		_remove_tower(b)
	if t>=1. and repairs.is_empty():
		g.city.repair(origin,REACH,[])
		_end()

func _clock(t:float):
	# A pair of backward-running hands above the city. A vertical dial
	# makes the arc visible to a ground-level observer as well.
	var k=smoothstep(0.,.12,t)*smoothstep(0.,.24,1.-t)
	var size=2.8*k
	if size<.035:return
	var fx=g.fx
	var center=dial_pos
	var normal=dial.z
	fx.ring(center,size,normal,.024,AURA,.46*k,true)
	fx.ring(center,size*.83,normal,.013,AURA,.38*k)
	for i in 36:
		var phase=TAU*i/36.
		var axis=dial.x*sin(phase)+dial.y*cos(phase)
		var hour=i%3==0
		fx.line(center+axis*size*(.84 if hour else .9),center+axis*size*.94,.016 if hour else .008,AURA,.82*k)
	for i in 2:
		var angle=-TAU*t*(3. if i else .55)+i*PI
		var axis=(dial.x*sin(angle)+dial.y*cos(angle))*size
		var tip=center+axis*(.78 if i else .47)
		fx.line(center-axis*.09,tip,.015 if i else .021,AURA,.92*k)
		fx.line(center,tip,.061,AURA,.19*k)
		fx.flash(tip,.59,AURA,.91*k)
	fx.flash(center,1.,AURA,.9*k)

func reset():
	_end()
	cars.clear()
