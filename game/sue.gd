extends RefCounted

const Moves:=preload("res://sue_moves.gd")
const BLUE=Color(.065,.53,1.4)
const ICE=Color(.49,1.,1.6)
const SCHOOLS=["Precision","Invisibility","Trajectory","Disruption","Destruction","Ultimate"]
const SPELLS=[["crossfire","rain"],["blind","ghost"],["orbit","ricochet"],["deflect","lock"],["fault","skyfall"],["arsenal","building"]]
const TITLES={
	"crossfire":"Crossfire","rain":"Needle Rain","blind":"Blind Spot","ghost":"Ghost Trail",
	"orbit":"Orbit","ricochet":"Ricochet","deflect":"Deflection","lock":"Weapon Lock",
	"fault":"Fault Line","skyfall":"Skyfall","arsenal":"Invisible Arsenal","building":"Building Lift"}
const COOLDOWNS={
	"crossfire":14.,"rain":18.,"blind":7.,"ghost":16.,"orbit":22.,"ricochet":9.,
	"deflect":24.,"lock":12.,"fault":28.,"skyfall":48.,"arsenal":90.,"building":120.}
const TIPS={
	"crossfire":"Two floating fields copy your bolts from the flanks for 7 seconds.",
	"rain":"Rain force needles along a stretch of street.",
	"blind":"Blind one attacker for 5 seconds, interrupting its aim.",
	"ghost":"Slip away for 6 seconds as a decoy draws fire along your path.",
	"orbit":"Orbit three objects around your aim. Cast again to hurl them inward.",
	"ricochet":"Mark a second target. Your next bolt or spike bends toward it after impact.",
	"deflect":"For 6 seconds turn incoming fire back toward your aim.",
	"lock":"Disable nearby enemy fire for 4 seconds. Enemies can still move.",
	"fault":"Trace a line across a building to tear through its supports.",
	"skyfall":"Strike up to four nearby rooftops in sequence.",
	"arsenal":"Three floating fields follow you and fire with you for 20 seconds.",
	"building":"Stand within 55 m of an intact medium building. Lift it, aim and throw."}
var g
var m
var fx
var sound
var rng:=RandomNumberGenerator.new()
var age:=0.
var energy:=1.
var hidden:=false
var hidden_time:=0.
var drained:=false
var last_seen:=Vector3.ZERO
var cloak_actor
var timers:={}
var blinded:={}
var ghost
var ghost_v:=Vector3.ZERO
var points:=[]
var orbit:=[]
var center:=Vector3.ZERO
var second
var jobs:=[]
var shots:=[]
var shot_delay:=0.
var left:=false
var windup:=-1.
var spikes:=0
var queued:=[]
var delay:=0.
var combo:=-1.
var chain:=0
var hit:=0
var foe
var anim_time:=0.
var anim_length:=.3
var thrower=preload("res://sue_house.gd").new()
const HEAVY_REST:=3.
const PUSH_REST:=5.
const PUSH_REACH:=46.
const VEIL_NEED:=.25   # the least she must have left to vanish
const VEIL_TIME:=.28
const FISTS:={20:[0],21:[1],22:[0],26:[1],27:[0],28:[0,1],29:[1]} # the hands each blow uses: 0 left, 1 right
var look=preload("res://sue_fx.gd").new()
var due:=[]            # quick shots whose hand is still on its way: [seconds, left]
var shove:=-1.         # the same for the push
var waves:=[]
var again:=false       # she has asked for the next blow
var round_:=0
var cloak:=0.          # how far she has faded, 0 to 1
var skin:=[]           # the meshes of her costume
var glass:=[]          # the same meshes as blue glass, shown while she is unseen
var panes:=[]          # and what they are made of
var meter:=0.          # how much of the bar beside her shows
var meter_hold:=0.
var refused:=0.
var asked:=false
var glide:=0.
var rush:=0.
var rushed:=false
var charge:=0.
var grip:=0.
var grip_size:=Vector3.ONE
var grip_basis:=Basis.IDENTITY
var mitt:=0.
var flare:=[0.,0.]     # the palms light up as they strike
var drag:=Vector3.ZERO # the splinters lag behind her a little
var beat:=0.
var girth:=.6          # how wide the field around her is in flight
var shot_count:=0
var lift_time:=-1.
var airborne:=false
var throw_time:=0.

func setup(game):
	g=game
	m=g.magic
	fx=g.fx
	sound=g.sound
	look.setup(g)
	rng.randomize()

func valid(a)->bool:
	return is_instance_valid(a) and a.visible and !a.broken and !a.world_hold and !a.sinking and a.kind!="boss"

func core()->Vector3:
	return m.mana()

func active(id:String)->bool:
	return timers.get(id,0.)>age

func disabled(a)->bool:
	return g.invisible and (blinded.get(a,0.)>age or (active("lock") and core().distance_to(a.position)<65.))

func misdirecting()->bool:
	return hidden or active("ghost")

func false_position()->Vector3:
	if active("ghost") and is_instance_valid(ghost):return ghost.position
	return last_seen+Vector3(sin(age*4.)*5.,1.,cos(age*4.)*5.)

func pause():
	windup=-1.
	spikes=0
	queued.clear()
	due.clear()
	shove=-1.
	m.grab=null
	_drop_combo()
	m.cast=-1
	anim_time=0.
	asked=true # a key held through the menu does not count

## Forgets everything she has going: a new game, a retry, another hero.
func reset():
	pause()
	hidden=false
	for list in [jobs,shots,waves,orbit,points]:list.clear()
	for list in [timers,blinded]:list.clear()
	second=null
	energy=1.
	shot_delay=0.
	lift_time=-1.
	airborne=false
	if thrower.building:
		g.city.level_structure(thrower.building)
		thrower.building=null
	if is_instance_valid(ghost):ghost.queue_free()
	ghost=null
	meter=0.
	meter_hold=0.
	refused=0.
	glide=0.
	rush=0.
	charge=0.
	grip=0.
	mitt=0.
	cloak=0.
	_fade()
	look.clear()

## Where she leaves the ground or comes down on it.
func catch_air():
	var at:=core()
	look.dome(at,2.3,.55,.8)
	look.ring(at,Vector3.UP,2.6,.5,1.)
	look.ring(at+Vector3.DOWN*.7,Vector3.UP,1.7,.38,.8)
	look.chip(at,22,7.,.07,.7)
	look.linger(at,12,1.2,2.4)
	for i in 2:look.star(g.hero.hand(i==0),.5,.25,.8)
	fx.light(at,1.8,7.,ICE)

func gust(at:Vector3,weight:float):
	look.ring(at+Vector3.UP*.12,Vector3.UP,2.6*weight,.42,.9*weight)
	look.ring(at+Vector3.UP*.3,Vector3.UP,1.5*weight,.3,.6*weight)
	look.chip(at+Vector3.UP*.2,int(14*weight),6.*weight,.07,.8,Vector3.UP*.6)
	look.linger(at+Vector3.UP*.5,int(9*weight),1.3*weight,2.4)

## Her body and her eyes stay with the reticle while she works.
func aiming()->bool:
	if lifting():return false
	if combo>=0.:return !valid(foe)
	return windup>=0. or !queued.is_empty() or m.grab!=null or m.cast in [Moves.BOLT_L,Moves.BOLT_R,Moves.HURL,Moves.FIELD,Moves.PUSH,Moves.VOLLEY,Moves.THROW]

func input(e):
	if e.is_action_pressed("pc_cast"):fire()
	elif e.is_action_pressed("pc_push"):push()
	elif e.is_action_pressed("pc_shield"):punch()
	elif e.is_action_pressed("pc_lift") and !m.grab:
		m.sight()
		var obj=m.target(2,m.sight_reach)
		if valid(obj):
			orbit.erase(obj)
			m.grab=obj
			m.grip_distance=12.
			pose(Moves.GRIP,.38)
			look.gather(m.mid(obj),m.girth(obj)*1.7,14,.2)
			sound.cue("sue_grip",core(),.72)
		else:g.notice("Aim at a vehicle, person or object",1.)
	elif e.is_action_released("pc_lift"):toss()
	elif e.is_action_pressed("pc_heavy") and windup<0. and queued.is_empty() and combo<0.:
		if m.wait("heavy")>0.:return
		windup=0.
		spikes=0
		pose(Moves.CHARGE,.5)
		sound.cue("sue_gather",core(),.57)
	elif e.is_action_released("pc_heavy"):release_spikes()

func pose(id:int,length:float):
	m.cast=id
	m.phase=0.
	anim_length=length
	anim_time=length

func toss():
	if valid(m.grab):
		m.sight()
		var p:Vector3=m.mid(m.grab)
		var way:Vector3=(m.aim-p).normalized()
		g.pop.impulse(m.grab,way*65.+Vector3.UP*3.)
		look.ring(p,way,m.girth(m.grab)*1.9,.34,1.)
		look.star(p,m.girth(m.grab)*1.1,.2,.7)
		look.chip(p,16,13.,.11,.5,way)
		sound.cue("sue_throw",p,.86)
		pose(Moves.HURL,.52)
	m.grab=null

func push():
	if m.wait("push")>0. or lifting() or combo>=0.:return
	m.sight()
	m.recharge.push=PUSH_REST
	pose(Moves.PUSH,.66)
	shove=.13
	for i in 2:look.gather(g.hero.hand(i==0),.7,7,.13)

## The push leaves her hands: a front of squeezed air that runs ahead of her, and moves what it reaches as it gets there.
func _shove():
	m.sight()
	var at:=core()
	var way:Vector3=m.aim_dir
	# From the ground she pushes along the street, even when the lens looks down on it.
	if way.y<0.:
		var floor_:Dictionary=g.trace(at,at+Vector3.DOWN*6.)
		if floor_ and floor_.normal.y>.6:way=(way*Vector3(1.,0.,1.)).normalized()
	if way.length()<.5:way=-g.hero.global_basis.z.normalized()
	var ray:Dictionary=g.trace(at,at+way*PUSH_REACH)
	var reach:float=at.distance_to(ray.position) if ray else PUSH_REACH
	g.shock.boom(at+way*3.,.75,.62)
	waves.append({at=at,way=way,gone=0.,reach=reach,wall=!ray.is_empty(),met={},mark=0.,front=g.shock.fronts.back()})
	look.ring(at+way*1.,way,2.,.3,.8)
	look.chip(at+way,26,24.,.12,.8,way*1.2)
	look.linger(at+way*2.,12,1.4,2.2,.06,way*3.)
	fx.light(at+way*2.,2.2,9.,ICE)
	g.punch=maxf(g.punch,3.)
	fx.shake(.29)
	sound.cue("sue_push",at,.96)

func _spread(gone:float)->float:return 2.1+gone*.3

func run_waves(dt:float):
	for i in range(waves.size()-1,-1,-1):
		var w:Dictionary=waves[i]
		w.gone+=dt*lerpf(88.,46.,w.gone/PUSH_REACH)
		var head:Vector3=w.at+w.way*minf(w.gone,w.reach)
		w.front[0]=head
		for a in g.pop.targets:
			if !valid(a) or w.met.has(a):continue
			var to:Vector3=m.mid(a)-w.at
			var along:=to.dot(w.way)
			var wide:float=m.girth(a)
			if along<-.3 or along>minf(w.gone,w.reach)+wide:continue
			var off:Vector3=to-w.way*along
			if off.length()>_spread(along)+wide*.6:continue
			w.met[a]=true
			if a==m.grab:m.grab=null
			orbit.erase(a)
			var force:=63.*(1.-.4*along/PUSH_REACH)
			g.pop.impulse(a,(w.way+off*.05).normalized()*force+Vector3.UP*8.)
			look.star(m.mid(a),wide*.8,.2,.7)
		var k:float=w.gone/PUSH_REACH
		var power:float=minf(1.,w.gone/2.5)*pow(maxf(0.,1.-k),.6)
		look.wall("wall%d"%(i*3),head,w.way,_spread(w.gone),k,power*1.15)
		if w.gone>4.:look.wall("wall%d"%(i*3+1),head-w.way*3.6,w.way,_spread(w.gone)*.78,k+.13,power*.75)
		if w.gone>9. and fx.quality>1:look.wall("wall%d"%(i*3+2),head-w.way*8.,w.way,_spread(w.gone)*.58,k+.29,power*.45)
		if w.gone-w.mark>5.:
			w.mark=w.gone
			look.chip(head,9,15.,.11,.75,w.way)
			look.linger(head,6,_spread(w.gone)*.7,2.8,.08,w.way*2.)
			fx.light(head,1.5*power,_spread(w.gone)*2.2,ICE)
			var under:Dictionary=g.trace(head,head+Vector3.DOWN*(_spread(w.gone)+1.5))
			if under: # the street gives up its dust along both edges
				var side:Vector3=w.way.cross(Vector3.UP).normalized()
				for j in [-1.,-.4,.4,1.]:fx.puff(under.position+side*j*_spread(w.gone)*.7+Vector3.UP*.2,w.way*16.+side*j*5.+Vector3.UP*1.6,1.6+w.gone*.04,1.1,Color(.62,.6,.56),.4)
		if w.gone<w.reach:continue
		waves.remove_at(i)
		if w.wall:
			look.ring(head-w.way*.3,w.way,_spread(w.reach)*1.3,.42,1.)
			look.chip(head-w.way*.4,24,15.,.13,.7,-w.way)

func fire():
	if shot_delay>0.00001 or lifting() or combo>=0. or !queued.is_empty() or shove>=0.:return
	m.sight()
	shot_delay=maxf(-.04,shot_delay)+.25
	left=!left
	pose(Moves.BOLT_L if left else Moves.BOLT_R,.36)
	due.append([.045,left])

func _loose(with_left:bool):
	var goal=aim_point()
	var palm:Vector3=g.hero.hand(with_left)
	flare[0 if with_left else 1]=1.
	shoot(palm,goal,0,true)
	look.chip(palm,3,5.,.045,.28,palm.direction_to(goal))
	if active("crossfire"):
		for p in points:shoot(p,goal,0)
	if active("arsenal"):
		for i in 3:shoot(satellite(i),goal,0)
	sound.cue("sue_bolt",core(),.61,1.04 if with_left else .98)

func aim_point()->Vector3:
	var focus=m.target(0,m.sight_reach)
	return m.mid(focus) if valid(focus) else m.aim

## The splinters fly twice as far as the eye of her other powers reaches.
const SPIKE_REACH:=340.
const PRIMARY_VISUAL_SCALE:=1.15
const SPIKE_VISUAL_SCALE:=1.2
func far_point()->Vector3:
	var focus=m.target(0,m.sight_reach)
	if valid(focus):return m.mid(focus)
	var from:Vector3=g.camera.global_position
	var ray:Dictionary=g.trace(from,from+m.aim_dir*SPIKE_REACH)
	return ray.position if ray else from+m.aim_dir*SPIKE_REACH

func satellite(i:int)->Vector3:
	var a:=i*TAU/3.+age*1.6
	return core()+g.camera.global_basis*Vector3(cos(a)*1.65,1.15+sin(a)*1.25,0.)

func spike(i:int)->Vector3:
	var a:float=(i/2+.6)*PI/5.6*(-1. if i%2 else 1.)
	var bob:=.035*sin(age*2.3+i*1.7)
	return core()-drag+g.camera.global_basis*Vector3(sin(a)*(1.65+bob),.36+cos(a)*(1.32+bob),-.52)

func release_spikes():
	if windup<0.:return
	spikes=maxi(1,spikes) # a tap still looses one
	for i in spikes:queued.append(i)
	sound.cue("sue_volley",core(),.42+.026*spikes)
	windup=-1.
	spikes=0
	m.recharge.heavy=HEAVY_REST
	pose(Moves.VOLLEY,.4)
	delay=.11 # her arm comes down first

func shoot(start:Vector3,goal:Vector3,kind:int,primary:=false):
	var way:=start.direction_to(goal)
	if way.is_zero_approx():return
	var bounce=second if active("ricochet") and kind<2 else null
	if bounce:second=null
	# What is aimed flies on until it meets something. What is sent to a place stops there.
	var reach:float=[m.SHOT_REACH,SPIKE_REACH][kind] if kind<2 else start.distance_to(goal)+.3
	shot_count=(shot_count+1)%36
	shots.append({at=start,way=way,remaining=reach,kind=kind,bounce=bounce,gone=0.,slot=shot_count,mark=0.,visual=PRIMARY_VISUAL_SCALE if primary else 1.})
	look.star(start,.34 if kind!=1 else .7,.12,.55)

func advance_shots(dt:float):
	for i in range(shots.size()-1,-1,-1):
		var s=shots[i]
		var p:Vector3=s.at
		var length:=minf(s.remaining,dt*(190. if s.kind==1 else 135. if s.kind else 118.))
		var end:Vector3=p+s.way*length
		var ray:Dictionary=g.trace(p,end)
		var collided:=!ray.is_empty()
		if collided:end=ray.position
		var struck=null
		var near:=p.distance_to(end)
		for a in g.pop.targets:
			if !valid(a) or a==m.grab or a.position.distance_squared_to(p)>pow(length+6.,2.):continue
			var c:Vector3=m.mid(a)
			var point:=Geometry3D.get_closest_point_to_segment(c,p,end)
			if c.distance_to(point)<m.girth(a) and p.distance_to(point)<=near: # the first thing in its way
				near=p.distance_to(point)
				collided=true
				struck=point
		if struck!=null:end=struck
		s.remaining-=length
		s.gone+=p.distance_to(end)
		s.at=end
		if s.kind==0:
			look.bolt("shot%d"%s.slot,end,s.way,minf(2.5*s.visual,s.gone),.28*s.visual)
			if s.gone-s.mark>11.:
				s.mark=s.gone
				look.linger(end,1,.15,1.3,.035,s.way*2.)
		else:
			look.splinter("fly%d"%s.slot,end-s.way*.5,s.way,1.3*SPIKE_VISUAL_SCALE if s.kind==1 else 1.,1.,1.)
			look.bolt("shot%d"%s.slot,end-s.way*.5,s.way,minf(8.,s.gone),.34,.7,0.)
			if s.kind==1 and s.gone-s.mark>16.:
				s.mark=s.gone
				look.ring(end,s.way,.75,.3,.6)
				look.linger(end,2,.35,1.9,.045,s.way*2.)
		if !collided and s.remaining>.001:continue
		shots.remove_at(i)
		if !collided and s.kind<2: # out of breath: it comes apart in the air
			look.chip(end,6,4.,.07,.4,s.way)
			continue
		if valid(s.bounce):
			var goal:Vector3=m.mid(s.bounce)
			if goal.distance_to(end)>2.:
				var offset:=end.direction_to(goal)*minf(3.4,goal.distance_to(end)*.8)
				look.ring(end,offset,1.1,.3,1.)
				sound.cue("sue_bounce",end,.8)
				shoot(end+offset,goal,3)
		m.impact(end,2.7 if s.kind==0 else 5.2,17. if !s.kind else 34.,.62 if !s.kind else 1.1,s.way)
		sound.cue("sue_contact" if !s.kind else "sue_slam",end,.52 if !s.kind else .62)

## One press, one blow. Press again, or hold, and the next one follows; let go and she drops her guard.
func punch():
	if lifting() or windup>=0. or !queued.is_empty() or shove>=0.:return
	if combo>=0.:
		again=true
		return
	m.sight()
	chain=(chain+rng.randi_range(1,2))%3
	hit=0
	foe=null
	_blow()

func _blow():
	combo=0.
	again=false
	round_=0
	seek()
	sound.cue("sue_swing",core(),.45,1.+.055*hit)
	var b:Array=Moves.ROUNDS[chain][hit]
	pose(b[0],b[1])
	for i in FISTS[b[0]]:look.gather(g.hero.hand(i==0),.5,5,b[2],g.body.velocity)

func _drop_combo():
	combo=-1.
	again=false
	foe=null

## She homes in only on what the reticle is locked to. Without a lock she strikes where she looks.
func seek():
	m.sight()
	if valid(foe) and core().distance_to(m.mid(foe))<12. and core().direction_to(m.mid(foe)).dot(m.aim_dir)>.85:return
	foe=m.target(0,m.sight_reach)
	if !valid(foe) or foe==m.grab or core().distance_to(m.mid(foe))>12.:foe=null

func follow(v:Vector3,dt:float)->Vector3:
	if lifting():return Vector3.ZERO
	if combo<0.:return v
	var b:Array=Moves.ROUNDS[chain][hit]
	if round_>0:return v if combo>b[3] else v.move_toward(Vector3.ZERO,dt*120.) # after the blow her feet are hers again
	var direction:Vector3=m.aim_dir
	var speed:=5.
	if valid(foe):
		var delta:Vector3=m.mid(foe)-core()
		direction=delta.normalized()
		speed=clampf((delta.length()-m.girth(foe)-.62)/maxf(.05,b[2]-combo),0.,44.)
	if !g.flying and g.body.is_on_floor():direction.y=0.
	var goal:=direction*speed
	if !g.flying and g.body.is_on_floor():goal.y=v.y
	return v.lerp(goal,1.-exp(-dt*32.))

func face_target(dt:float):
	if lifting():
		g.gaze_pitch=.33
		g.hero.rotation.y=lerp_angle(g.hero.rotation.y,g.yaw,1.-exp(-dt*9.))
		return
	if combo<0. or !valid(foe):return
	var d:Vector3=m.mid(foe)-core()
	g.facing=atan2(-d.x,-d.z)
	g.hero.rotation.y=lerp_angle(g.hero.rotation.y,g.facing,1.-exp(-dt*38.))
	g.gaze_pitch=atan2(d.y,Vector2(d.x,d.z).length())

func boxing(dt:float):
	combo+=dt
	var b:Array=Moves.ROUNDS[chain][hit]
	if round_==0 and combo>=b[2]:
		round_=1
		_land(b[0],hit==2)
	if combo<b[3]:return
	if again or (!g.testing and Input.is_action_pressed("pc_shield") and !g.wheel):
		if hit==2:
			chain=(chain+rng.randi_range(1,2))%3
			hit=0
		else:hit+=1
		_blow()
	elif combo>=b[1]:_drop_combo()

func _land(move:int,finish:bool):
	var way:Vector3=core().direction_to(m.mid(foe)) if valid(foe) else m.aim_dir
	var at:=core()+way*1.45
	var touched:=false
	for a in g.pop.targets:
		if !valid(a) or a==m.grab:continue
		var point:Vector3=m.mid(a)
		if point.distance_to(at)>m.girth(a)+(4.6 if finish else 1.7) or (point-core()).dot(way)<-.3:continue
		touched=true
		var force:Vector3=way*4.4+Vector3.UP
		if finish:force=way*24.+Vector3.UP*34. if move==29 else way*60.+Vector3.UP*12.
		g.pop.impulse(a,force)
	var out:=Vector3.UP if move==29 else way
	look.star(at,1.9 if finish else .95,.26 if finish else .2,.8)
	look.ring(at,out,3.4 if finish else 1.,.42 if finish else .24,1.2)
	look.chip(at,34 if finish else 9,19. if finish else 8.,.12 if finish else .07,.9 if finish else .55,out)
	look.linger(at,16 if finish else 4,1.6 if finish else .5,2.6 if finish else 1.7,.06 if finish else .045,out*(3. if finish else 1.))
	fx.light(at,1.2 if finish else .7,9. if finish else 4.,ICE)
	fx.shake(.4 if finish else .1 if touched else .03)
	g.punch=maxf(g.punch,4. if finish else 1.2 if touched else 0.)
	sound.cue("sue_finisher" if finish else "sue_punch",at,.82,1. if finish else 1.+hit*.06)
	if finish:
		look.ring(at+out*1.6,out,4.6,.5,.7)
		g.shock.boom(at,.6,.45)
		g.city.damage(at,6.,31.)

func _cloak(on:bool):
	if on==hidden:return
	hidden=on
	if on:
		last_seen=g.body.position
		hidden_time=0.
		if m.cast<0 and !g.flying and g.body.velocity.length()<3.:pose(Moves.VEIL,.42)
		look.chip(core(),16,2.6,.06,.9,Vector3.ZERO,-1.,.25)
		look.linger(core(),10,.8,2.2,.04)
		sound.cue("sue_vanish",core(),.75)
	else:
		sound.cue("sue_appear",core(),.64)
		look.chip(core(),10,2.,.05,.5,Vector3.ZERO,1.,.2)
	look.ring(core(),Vector3.UP,1.3,.45,.7)

## Blue glass closes over her and opens again. It lies over the costume, which goes once it is covered.
func _fade(cover:float=cloak):
	var actor=g.hero.outfit.actor
	if actor!=cloak_actor:
		if is_instance_valid(cloak_actor): # a costume that was taken off comes back whole
			for part in skin:
				if is_instance_valid(part):
					part.transparency=0.
					part.sorting_offset=0.
			for pane in glass:
				if is_instance_valid(pane):pane.queue_free()
		cloak_actor=actor
		skin=actor.find_children("*","MeshInstance3D",true,false)
		glass=[]
		panes=[]
		if g.hero.outfit.index<9:skin=[] # Wanda never needs it
		for part in skin:glass.append(_pane(part))
	var on:=cover>0.
	# A costume with any transparency is left out of the picture that the glass bends.
	var t:=0. if !on else 1. if cover>=1. else .002
	for i in skin.size():
		if !is_instance_valid(skin[i]):continue
		if skin[i].transparency!=t:
			skin[i].transparency=t
			skin[i].sorting_offset=-2. if on else 0.
		glass[i].visible=on
	if !on:return
	var waist:float=core().y
	for pane in panes:
		pane.set_shader_parameter("cover",cover)
		pane.set_shader_parameter("middle",waist)

## One mesh of her costume again, in glass.
func _pane(part:MeshInstance3D)->MeshInstance3D:
	var o:=MeshInstance3D.new()
	o.mesh=part.mesh
	o.skin=part.skin
	o.layers=part.layers
	o.extra_cull_margin=part.extra_cull_margin
	o.lod_bias=part.lod_bias
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.sorting_offset=-1. # over the costume, under every other effect
	o.visible=false
	for i in part.mesh.get_surface_count():
		var from:=part.get_active_material(i)
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://shaders/force_cloak.gdshader")
		mat.set_shader_parameter("noise_lut",fx._noise)
		if from is ShaderMaterial:
			mat.set_shader_parameter("pigment",from.get_shader_parameter("pigment"))
			if from.get_shader_parameter("threshold"):mat.set_shader_parameter("cut",from.get_shader_parameter("threshold"))
		elif from is BaseMaterial3D:
			if from.albedo_texture:mat.set_shader_parameter("pigment",from.albedo_texture)
			if from.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:mat.set_shader_parameter("cut",.27)
		o.set_surface_override_material(i,mat)
		panes.append(mat)
	part.add_child(o)
	o.skeleton=o.get_path_to(part.get_node(part.skeleton))
	return o

## One press hides her, the next shows her again.
func veil(dt:float,real_dt:float):
	var down:bool=Input.is_action_pressed("pc_blink") and !g.Loading.up
	var pressed:=down and !asked
	if hidden and (pressed or lifting()):_cloak(false)
	elif pressed and !lifting():
		if energy>=VEIL_NEED:_cloak(true)
		else: # not enough: the bar shows why
			refused=.55
			sound.cue("sue_empty",core(),.48)
	asked=down
	if hidden:
		hidden_time+=dt
		energy=maxf(0.,energy-dt/10.)
		if energy<=.00001:
			energy=0.
			_cloak(false)
	else:energy=minf(1.,energy+dt/15.)
	cloak=move_toward(cloak,1. if hidden or active("ghost") else 0.,real_dt/VEIL_TIME)
	_fade()
	refused=maxf(0.,refused-real_dt)
	meter_hold=.9 if hidden or refused>0. else maxf(0.,meter_hold-real_dt)
	meter=move_toward(meter,1. if meter_hold>0. else 0.,real_dt/(.16 if meter_hold>0. else .5))
	if active("ghost"):
		ghost.position+=ghost_v*dt
		ghost.animate(dt,Vector3(0,0,-ghost_v.length()),true,false,0.,-1,0.,false,false,false)
	elif is_instance_valid(ghost):
		look.chip(ghost.position+Vector3.UP,26,3.,.08,.8,Vector3.ZERO,-1.,.3)
		look.ring(ghost.position+Vector3.UP,Vector3.UP,1.6,.5,.8)
		ghost.queue_free()
		ghost=null

func invoke(id:String)->bool:
	if lifting():return false
	var aim:=aim_point()
	var target=m.target(2,m.sight_reach,id=="blind")
	var side:Vector3=g.camera.global_basis.x
	match id:
		"crossfire":
			points=[core()+side*3.6+Vector3.UP*1.7+m.aim_dir*2.,core()-side*3.6+Vector3.UP*1.7+m.aim_dir*2.]
			timers.crossfire=age+7.
		"rain":
			for i in 16:
				var at:Vector3=aim+m.aim_dir*(i-7)*1.6+side*rng.randf_range(-2.,2.)
				at.y=g.city.roof_at(at)+.1
				jobs.append([age+i*.065,at+Vector3.UP*27.,at,2])
		"blind":
			if !valid(target) or !(target.hostile or target.war):
				g.notice("Aim at an active attacker")
				return false
			blinded[target]=age+5.
			look.gather(m.mid(target)+Vector3.UP*.7,1.2,12,.2)
			look.ring(m.mid(target),Vector3.UP,1.8,.5,1.)
		"ghost":
			if is_instance_valid(ghost):ghost.queue_free()
			ghost=preload("res://hero.gd").new()
			g.add_child(ghost)
			ghost.build(g.skin_index)
			ghost.transform=g.hero.transform
			ghost_v=g.body.velocity.limit_length(14.)
			if ghost_v.length()<2.:ghost_v=m.aim_dir*6.
			ghost.rotation.y=atan2(-ghost_v.x,-ghost_v.z)
			timers.ghost=age+6.
			look.ring(core(),Vector3.UP,2.2,.5,1.)
			look.chip(core(),24,4.,.08,.7)
		"orbit":
			if !orbit.is_empty():
				send_orbit()
				return false
			center=aim+Vector3.UP*2.
			for a in g.pop.targets:
				if !valid(a) or a.kind not in ["prop","car"] or a==m.grab:continue
				if a.position.distance_to(center)<31.:orbit.append(a)
				if orbit.size()==3:break
			if orbit.is_empty():
				g.notice("Aim near vehicles or loose objects")
				return false
			timers.orbit=age+6.
		"ricochet":
			if !valid(target):
				g.notice("Aim at a second target")
				return false
			second=target
			timers.ricochet=age+9.
		"deflect":timers.deflect=age+6.
		"lock":
			timers.lock=age+4.
			look.dome(core(),62.,1.,1.2)
			look.ring(core(),Vector3.UP,40.,.8,1.)
		"fault":
			var hit=g.trace(g.camera.position,g.camera.position+m.aim_dir*170.)
			if !hit or !g.city.building_at(aim.x,aim.z,1.):
				g.notice("Aim at a building")
				return false
			var cut:Vector3=hit.normal.cross(Vector3.UP).normalized()
			if cut.is_zero_approx():cut=side
			for i in 11:
				var p:Vector3=aim+cut*(i-5)*2.4
				jobs.append([age+i*.045,p+hit.normal*2.,p-hit.normal*2.,4])
		"skyfall":
			var nearby=[]
			for house in g.city.buildings:
				if !house.lost and !house.shells.is_empty() and house.bounds.get_center().distance_to(aim)<100.:nearby.append(house)
			if nearby.is_empty():
				for house in g.city.buildings:
					if !house.lost and !house.shells.is_empty() and house.bounds.get_center().distance_to(core())<100.:nearby.append(house)
			if nearby.is_empty():
				g.notice("Aim closer to the skyline")
				return false
			nearby.sort_custom(func(a,b):return a.bounds.get_center().distance_squared_to(aim)<b.bounds.get_center().distance_squared_to(aim))
			for i in mini(4,nearby.size()):
				var roof:Vector3=nearby[i].bounds.get_center()
				roof.y=nearby[i].bounds.end.y
				jobs.append([age+.52+i*.36,roof+Vector3.UP*42.,roof,5])
		"arsenal":timers.arsenal=age+20.
		"building":return lift_house()
	pose(Moves.CALL if id in ["rain","skyfall","fault"] else Moves.FIELD,.85 if id in ["rain","skyfall","fault"] else .7)
	for i in 2:look.gather(g.hero.hand(i==0),.8,8,.16)
	look.linger(core()+m.aim_dir*.8,12,1.1,2.4)
	sound.cue("sue_"+id,core(),.79)
	return true

func send_orbit():
	var i:=0
	for a in orbit:
		if valid(a):
			jobs.append([age+.13*i,a,center,6])
			i+=1
	if i:sound.cue("sue_send",core(),.8)
	orbit.clear()
	m.recharge.orbit=COOLDOWNS.orbit
	pose(Moves.HURL,.52)

func spells(dt:float):
	if active("crossfire"):
		var w:=_shown("crossfire",7.)
		for i in points.size():
			look.shell("cross%d"%i,points[i],Vector3.ONE*.46*w,w)
			look.splinter("crossed%d"%i,points[i],points[i].direction_to(m.aim),.62,w,.4)
	if active("arsenal"):
		var w:=_shown("arsenal",20.)
		for i in 3:
			look.shell("arms%d"%i,satellite(i),Vector3.ONE*.33*w,w)
			look.splinter("armed%d"%i,satellite(i),satellite(i).direction_to(m.aim),.5,w,.5)
	if active("ricochet") and valid(second):
		var r:float=m.girth(second)+.7
		fx.ring(m.mid(second),r,m.aim_dir,.04,ICE,.9)
		for i in 3: # three splinters close in on it
			var out:Vector3=g.camera.global_basis*Vector3(cos(age*1.4+i*TAU/3.),sin(age*1.4+i*TAU/3.),0.)
			look.splinter("mark%d"%i,m.mid(second)+out*(r+.35+.1*sin(age*5.)),-out,.5,1.,.5)
	if active("deflect"):
		var w:=_shown("deflect",6.)
		look.shell("deflect",core(),Vector3(1.4,1.6,1.4)*lerpf(.7,1.,w),w*.8,1.2,Basis(Vector3.UP,age))
	if active("lock"):
		var n:=0
		for a in g.pop.targets:
			if n>=6:break
			if !valid(a) or !(a.hostile or a.war) or core().distance_to(a.position)>65.:continue
			look.shell("lock%d"%n,m.mid(a),Vector3.ONE*m.girth(a)*1.25,_shown("lock",4.)*.9)
			n+=1
	var dark:=0
	for a in blinded.keys():
		if !valid(a) or blinded[a]<=age:
			blinded.erase(a)
			continue
		if dark<6:look.shell("blind%d"%dark,m.mid(a)+Vector3.UP*(.72 if a.kind=="person" else 0.),Vector3.ONE*(.36 if a.kind=="person" else m.girth(a)*1.1),clampf(minf((blinded[a]-age)*3.,(5.-blinded[a]+age)*5.),0.,1.)*1.3,1.8,Basis.IDENTITY,Vector3.RIGHT,1.,look.VIOLET)
		dark+=1
	if !orbit.is_empty():
		if !active("orbit"):send_orbit()
		for i in orbit.size():
			var a=orbit[i]
			if !valid(a):continue
			var loc:Vector3=center+Vector3(7.,2.,0.).rotated(Vector3.UP,age*2.6+i*TAU/orbit.size())
			g.pop.suspend(a,loc,.15)
			look.shell("orbit%d"%i,m.mid(a),Vector3.ONE*m.girth(a)*1.36,_shown("orbit",6.))
			look.trail("orbit%d"%i,m.mid(a),.5,.3,14)
	for i in range(jobs.size()-1,-1,-1):
		var j=jobs[i]
		if j[0]>age:
			if j[3]==5: # a lance takes shape over the roof, hangs there, and drops
				var wait_:float=j[0]-age
				var fall:=1.-clampf(wait_/.15,0.,1.)
				var grown:=1.-clampf((wait_-.2)/.45,0.,1.)
				look.splinter("sky%d"%(i%4),j[2]+Vector3.UP*(8.+26.*(1.-fall*fall)),Vector3.DOWN,17.,grown,fall)
				if grown>0.:fx.ring(j[2]+Vector3.UP*.3,4.+9.*clampf(wait_/.6,0.,1.),Vector3.UP,.16,BLUE,grown*.8)
			continue
		jobs.remove_at(i)
		match j[3]:
			6:
				if valid(j[1]) and j[1]!=m.grab:g.pop.impulse(j[1],m.mid(j[1]).direction_to(j[2])*52.)
			4,5:
				var radius:=14. if j[3]==5 else 5.
				if j[3]==4:look.add_lance(j[1],j[1].direction_to(j[2]),6.)
				else:look.add_lance(j[2]+Vector3.UP*6.,Vector3.DOWN,17.)
				look.linger(j[2],8 if j[3]==4 else 16,2. if j[3]==4 else 6.,3.,.1)
				m.impact(j[2],radius,55.,1.5 if j[3]==5 else 1.3,Vector3.DOWN if j[3]==5 else j[1].direction_to(j[2]))
				if j[3]==5:
					for floor_ in range(6,mini(120,int(j[2].y)),9):g.city.damage(j[2]-Vector3.UP*floor_,9.,48.,true)
				sound.cue("sue_crash" if j[3]==5 else "sue_fracture",j[2],.84 if j[3]==5 else .56)
			_:shoot(j[1],j[2],j[3])
	if thrower.building:building_step(dt)

## A spell's field swells in and thins out.
func _shown(id:String,length:float)->float:
	var left_:float=timers[id]-age
	return smoothstep(0.,1.,clampf(minf(left_*3.,(length-left_)*4.),0.,1.))

func lifting()->bool:return lift_time>=0.
func aiming_house()->bool:return lift_time>=thrower.RELEASE_AT

func lift_house()->bool:
	if thrower.building:return false
	var best:=INF
	var house
	for item in g.city.buildings:
		if item.lost or item.shells.is_empty() or item.damaged:continue
		var bounds:AABB=item.bounds
		if bounds.size.y<12. or bounds.size.y>52. or maxf(bounds.size.x,bounds.size.z)>56.:continue
		var dist:=core().distance_to(core().clamp(bounds.position,bounds.end))
		if dist>55. or item.rect.grow(2.).has_point(Vector2(core().x,core().z)):continue
		var score:=dist+20.*(1.-core().direction_to(bounds.get_center()).dot(m.aim_dir))
		if score<best:
			best=score
			house=item
	if !house:
		g.notice("Move within 55 m of an intact medium building",2.4)
		return false
	pause()
	thrower.building=house
	thrower.fired=0
	thrower.origin=house.bounds.get_center()
	thrower.previous=thrower.origin
	thrower.launch=core()+Vector3.UP*(house.bounds.size.y*.83+6.) # the whole bubble clears her head
	shot=-1
	var face_:Vector3=house.bounds.get_center()-core()
	g.yaw=atan2(-face_.x,-face_.z) # she turns to what she lifts
	lift_time=0.
	g.city.uproot(house)
	sound.cue("sue_building",core(),.94)
	g.body.velocity=Vector3.ZERO
	g.gaze_pitch=.32
	pose(Moves.LIFT,3.6)
	return true

func throw_house():
	if !aiming_house():return
	m.sight()
	thrower.target=m.aim
	thrower.target.y=maxf(thrower.target.y,thrower.building.bounds.size.y*.28)
	throw_time=thrower.RELEASE_AT
	lift_time=-1.
	airborne=true
	g.camera_cut=true
	pose(Moves.THROW,.95)

func building_step(dt:float):
	if airborne:
		throw_time+=dt
		thrower.throw_building(self,throw_time,true)
		if !thrower.building:airborne=false
		return
	# filmed, it takes its time
	var pace:=1. if !g.cinematics else .8 if lift_time<CUTS[0] else .62 if lift_time<CUTS[1] else .52
	lift_time=minf(thrower.RELEASE_AT,lift_time+dt*pace)
	if aiming_house() and g.cinematics:g.camera_cut=true
	m.cast=Moves.LIFT
	m.phase=lift_time/3.6
	anim_time=.1
	m.sight()
	thrower.target=m.aim
	thrower.throw_building(self,minf(lift_time,thrower.RELEASE_AT-.001),true)
	if lift_time<1.9:
		fx.shake(.11)
		g.hero.strain=smoothstep(.3,.9,lift_time)

## Three plain pictures: over her shoulder as the field closes round the house, its foot as it tears out of the street,
## and from low behind her as she heaves it up over her head, the way she will then aim it.
const CUTS:=[1.02,1.6]
var shot:=-1
var eye:=Vector3.ZERO
var wide_view:=60.
func film(cam:Camera3D)->bool:
	if !lifting() or aiming_house() or !g.cinematics:return false
	var t:=lift_time
	var now:=0 if t<CUTS[0] else 1 if t<CUTS[1] else 2
	var half:Vector3=thrower.building.bounds.size*.5
	var to:Vector3=((thrower.origin-core())*Vector3(1.,0.,1.)).normalized()
	var side:=to.cross(Vector3.UP)
	var cut:bool=now!=shot
	shot=now
	var house:=_corners(thrower.previous,half)
	var see:=[]
	match now:
		0:
			if cut:eye=_clear(core(),[core()-to*3.4+side*1.5+Vector3.UP*.1,core()-to*3.4-side*1.5+Vector3.UP*.1])
			see=house+[core()-Vector3.UP*.95,core()+Vector3.UP*.9]
		1:
			var reach:=maxf(half.x,half.z)
			var foot:Vector3=thrower.origin-Vector3.UP*half.y
			if cut:
				var from:Vector3=foot-to*(reach+2.)+Vector3.UP*3.
				eye=_clear(from,[from-to*13.+side*15.-Vector3.UP*1.2,from-to*13.-side*15.-Vector3.UP*1.2,from-to*16.-Vector3.UP*1.2])
			for p in house:
				if p.y<thrower.previous.y:see.append(p)
			see.append(foot+Vector3.UP*half.y*.9)
			see.append(foot-Vector3.UP)
		2:
			if cut:eye=_clear(core(),[core()-to*5.5+side*2.6-Vector3.UP*.45,core()-to*5.5-side*2.6-Vector3.UP*.45])
			see=[core()-Vector3.UP*1.1]
			for p in house: # its underside passes overhead, so only what is in front of the lens counts
				if (p-eye).dot(to)>2.:see.append(p)
	_frame(cam,see,cut)
	cam.global_position+=Vector3(sin(age*23.),cos(age*19.),0.)*.02*half.y*.1*g.shake*(1. if t<1.7 else .3)
	if cut:
		g.Upscaling.cut()
		g.glide.cut=true
	return true

func _corners(mid:Vector3,half:Vector3)->Array:
	var list:=[]
	for x in [-1.,1.]:
		for y in [-1.,1.]:
			for z in [-1.,1.]:list.append(mid+half*Vector3(x,y,z))
	return list

## The first of these places with nothing in the way, or else the one that gets furthest.
func _clear(from:Vector3,places:Array)->Vector3:
	var best:=from
	var most:=-1.
	for p in places:
		var ray:Dictionary=g.trace(from,p)
		if !ray:return p
		var got:float=from.distance_to(ray.position)/from.distance_to(p)
		if got>most:
			most=got
			best=ray.position+from.direction_to(p)*-.4
	return best

## Turns and opens the lens until every one of these points is inside the picture.
func _frame(cam:Camera3D,points_:Array,cut:bool):
	var mean:=Vector3.ZERO
	for p in points_:mean+=eye.direction_to(p)
	var b:=Basis.looking_at(mean.normalized())
	var size:Vector2=g.get_viewport().get_visible_rect().size
	var ratio:=size.x/maxf(1.,size.y)
	var open:=.3
	for pass_ in 3: # centre it, then measure
		var low:=Vector2.ONE*INF
		var high:=-low
		for p in points_:
			var v:Vector3=b.inverse()*(p-eye)
			var q:=Vector2(v.x,v.y)/maxf(.2,-v.z)
			low=low.min(q)
			high=high.max(q)
		low=low.max(Vector2.ONE*-4.)
		high=high.min(Vector2.ONE*4.)
		var c:=(low+high)*.5
		b=Basis.looking_at((b*Vector3(c.x,c.y,-1.)).normalized())
		open=maxf((high.y-low.y)*.5,(high.x-low.x)*.5/ratio)
	var goal:=clampf(rad_to_deg(2.*atan(open*1.22)),38.,100.) # the black bars take a little of it
	wide_view=goal if cut else lerpf(wide_view,goal,.2)
	cam.fov=wide_view
	cam.global_transform=Transform3D(b if cut else cam.global_basis.orthonormalized().slerp(b,.2),eye)

func step(dt:float,real_dt:float):
	age+=dt
	m.t+=dt
	m.sight()
	for id in m.recharge.keys():
		m.recharge[id]-=real_dt
		if m.recharge[id]<=.00001:m.recharge.erase(id)
	anim_time=maxf(0.,anim_time-dt)
	m.phase=1.-anim_time/anim_length
	if anim_time<=0.:m.cast=-1
	for i in 2:flare[i]=move_toward(flare[i],0.,dt*6.)
	drag=drag.lerp((g.body.velocity*.035).limit_length(.55),1.-exp(-dt*7.))
	shot_delay=maxf(0.,shot_delay-dt) if !Input.is_action_pressed("pc_cast") else maxf(-dt,shot_delay-dt)
	var controls:bool=!g.wheel and !g.reeling() and !g.Loading.up and !lifting()
	if controls and !g.spam_off and Input.is_action_pressed("pc_cast"):fire()
	for i in range(due.size()-1,-1,-1):
		due[i][0]-=dt
		if due[i][0]>.0001:continue
		_loose(due[i][1])
		due.remove_at(i)
	if shove>=0.:
		shove-=dt
		if shove<=.0001:
			shove=-1.
			_shove()
	if windup>=0.:
		windup=minf(2.,windup+dt)
		if int(windup*5.+.0001)>spikes:
			spikes=mini(10,int(windup*5.+.0001))
			look.star(spike(spikes-1),.5,.18,.7)
			if spikes==10:sound.cue("sue_full",core(),.54)
			else:sound.cue("sue_charge",core(),.32,.75+spikes*.062)
		if !g.testing and !Input.is_action_pressed("pc_heavy"):release_spikes()
		elif anim_time<=0.:_hold(Moves.CHARGE)
	if m.grab:
		if !valid(m.grab):m.grab=null
		elif !g.testing and !Input.is_action_pressed("pc_lift"):toss()
		else:
			var dest:Vector3=g.camera.position+m.aim_dir*m.grip_distance
			var ray=g.trace(core(),dest)
			if ray:dest=ray.position+ray.normal*1.4
			dest.y=maxf(.85,dest.y)
			g.pop.suspend(m.grab,dest,.11)
			if anim_time<=0. and windup<0.:_hold(Moves.GRIP)
	delay-=dt
	if !queued.is_empty():
		if anim_time<=0.:_hold(Moves.VOLLEY)
		if delay<=.0001:
			# Each one goes where she looks at the moment it leaves.
			var from:=spike(queued.pop_front())
			shoot(from,far_point(),1)
			look.chip(from,5,6.,.06,.35,m.aim_dir)
			g.hero.recoil(.5)
			g.punch=maxf(g.punch,1.)
			sound.cue("sue_spike",core(),.56)
			delay=.1
			if queued.is_empty():pose(Moves.VOLLEY,.3)
	if combo>=0.:boxing(dt)
	veil(dt,real_dt)
	spells(dt)
	run_waves(dt)
	advance_shots(dt)

## Stays at the end of a move, where the hands keep weaving.
func _hold(id:int):
	m.cast=id
	m.phase=1.

## The closest field that holds all of her, whatever way she is stretched: its middle, its radii and the way it points.
func _wrap(dt:float)->Array:
	var kit=g.hero.outfit
	var spots:=[]
	for bone in ["head","foot_l","foot_r","calf_l","calf_r","hand_l","hand_r","upperarm_l","upperarm_r"]:spots.append(g.hero.to_global(kit.point(kit.bones[bone])))
	var line:Vector3=(spots[0]-(spots[1]+spots[2])*.5).normalized()
	spots[0]+=line*.13 # the middle of her head, not its root
	var low:=INF
	var high:=-INF
	for p in spots:
		var u:float=(p-spots[0]).dot(line)
		low=minf(low,u)
		high=maxf(high,u)
	var half:=(high-low)*.5+.27 # past her crown and her toes
	var mid:Vector3=spots[0]+line*(high+low)*.5
	# her hands trail beside her, so the middle is a little off her spine
	var wide:=.5
	for p in spots:
		var d:Vector3=p-mid
		var u:=d.dot(line)
		wide=maxf(wide,((d-line*u).length()+.13)/sqrt(maxf(.2,1.-pow(u/half,2.))))
	girth=lerpf(girth,minf(wide,.95),1.-exp(-dt*12.))
	return [mid,Vector3(girth,girth,half),line]

func effects():
	var dt:float=fx.pace
	var at:=core()
	var faint:=lerpf(1.,.36,cloak) # unseen, she leaves only a shimmer
	var velocity:Vector3=g.body.velocity
	var speed:=velocity.length()
	var fast:bool=g.flying and combo<0. and speed>16. and Input.is_action_pressed("pc_boost")
	glide=move_toward(glide,1. if g.flying and combo<0. and !lifting() else 0.,dt*4.2)
	rush=move_toward(rush,1. if fast else 0.,dt*(4.5 if fast else 3.))
	var hover:=smoothstep(0.,1.,glide)*faint
	var racing:=smoothstep(0.,1.,rush)*faint
	var ahead:Vector3=velocity/speed if speed>1. else -g.hero.global_basis.z.normalized()
	beat+=dt
	var tick:=false
	if beat>(.13 if rush>.5 else .42):
		beat=0.
		tick=true
	if fast and !rushed: # the bubble snaps shut and the air claps behind her
		look.ring(at-ahead*.6,ahead,2.3,.38,faint*.7)
		look.chip(at,int(20*faint),9.,.09,.6,-ahead)
	rushed=fast
	# Hands: a lens of pressed air under each palm, drawn out behind her when she races.
	for i in 2:
		var p:Vector3=g.hero.hand(i==0)
		var on:float=maxf(hover,flare[i]*.9)
		if on>.01:
			var size:Vector3=Vector3(.078,.078,.078).lerp(Vector3(.07,.07,.13),rush)*(1.+.07*sin(age*5.+i*2.)+.3*flare[i])
			look.shell("palm%d"%i,p-ahead*.07*rush,size,on*(1.+flare[i]),.9,look.facing(ahead) if rush>.02 else Basis.IDENTITY,Vector3.BACK if rush>.5 else Vector3.UP)
		look.trail("hand%d"%i,p,racing*.7,.05,6)
		if tick and glide>.5 and !fx.blind:
			if rush<.5:look.ring(p+Vector3.DOWN*.08,Vector3.DOWN,.15,.5,hover*.45)
			if rng.randf()<faint:
				look.chip(p,2,3.5+speed*.1,.03,.6,-ahead if rush>.5 else Vector3.DOWN,1.,.05)
				look.linger(p,1,.12,1.9,.032,-ahead*rush*2.)
	if racing>.01:
		var swell:=1.+.015*sin(age*9.)
		var fit:=_wrap(dt)
		look.shell("bubble",fit[0],fit[1]*swell,racing*.27,.36,look.facing(fit[2]),Vector3.BACK)
		if tick and !fx.blind:look.ring(at-ahead*.9,ahead,.9,.34,racing*.35)
	# What she holds
	var held:bool=valid(m.grab)
	grip=move_toward(grip,1. if held else 0.,dt*(5. if held else 7.))
	if held:
		var a=m.grab
		grip_size=Vector3(.81,1.53,.84)*m.girth(a)
		if a.kind=="car":grip_size=Vector3(a.width*.62,maxf(a.height*1.32,1.),a.length*.6)
		elif a.kind=="heli":grip_size=Vector3.ONE*4.
		grip_basis=a.vehicle_transform().basis.orthonormalized() if a.kind=="car" else Basis.IDENTITY
		var mid:Vector3=m.mid(a)
		var w:=smoothstep(0.,1.,grip)
		look.shell("grip",mid,grip_size*(1.+.12*(1.-w)+.015*sin(age*6.)),w,1.1,grip_basis,Vector3.UP,lerpf(.1,1.,w))
		var palm:Vector3=g.hero.hand(false)
		var way:=palm.direction_to(mid)
		look.bolt("tether",mid-way*grip_size.x*.8,way,maxf(0.,palm.distance_to(mid)-grip_size.x*.8),.2,w*.4,0.)
		look.shell("claw",palm,Vector3.ONE*.11,w,.9)
		if tick:look.chip(mid-Vector3.UP*grip_size.y*.6,3,1.6,.07,.9,Vector3.UP,-2.,.3)
	# The splinters, taking shape one after another and then leaving one after another
	charge=move_toward(charge,1. if windup>=0. else 0.,dt*5.)
	if charge>.01:
		for i in 2:look.shell("raise%d"%i,g.hero.hand(i==0),Vector3.ONE*(.085+.035*spikes*.1),charge)
	var goal:=Vector3.ZERO
	if windup>=0. or !queued.is_empty():goal=far_point()
	if windup>=0.:
		for i in 10:
			var k:=clampf(windup*5.-i,0.,1.)
			if k<=0.:break
			var p:=spike(i)
			if k<1. and !fx.blind and rng.randf()<dt*50.:look.gather(p,.5,1,.15,velocity)
			look.splinter("spike%d"%i,p,p.direction_to(goal),1.05*SPIKE_VISUAL_SCALE,1.-pow(1.-k,2.),0.)
	for j in queued.size():
		var p:=spike(queued[j])
		var way:=p.direction_to(goal)
		var next:=clampf(1.-(j*.1+delay)/.2,0.,1.) # draws back just before it goes
		look.splinter("spike%d"%queued[j],p-way*.3*next,way,1.05*SPIKE_VISUAL_SCALE,1.,.25+.75*next)
	# Her fists
	mitt=move_toward(mitt,1. if combo>=0. else 0.,dt*(10. if combo>=0. else 4.))
	if mitt>.01:
		var b:Array=Moves.ROUNDS[chain][hit]
		for i in 2:
			var works:bool=combo>=0. and i in FISTS[b[0]]
			var palm:Vector3=g.hero.hand(i==0)
			var swell:=0.
			if works:swell=smoothstep(b[2]-.1,b[2],combo)*(1.-smoothstep(b[2]+.03,b[2]+.22,combo))
			var front:Vector3=-g.hero.global_basis.z.normalized()
			look.shell("mitt%d"%i,palm+front*.12*swell,Vector3(.078,.078,.095)*(1.+swell*(1.5 if hit==2 else .9)),smoothstep(0.,1.,mitt)*(1.+.6*swell),1.,g.hero.global_basis.orthonormalized(),Vector3.BACK)
			look.trail("fist%d"%i,palm,1. if works and combo<b[2]+.08 else 0.,.2 if hit==2 else .13,10)
	look.draw(dt)
