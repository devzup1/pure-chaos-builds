extends RefCounted
const NAMES=["Chaos bolts","Charged blast","Telekinesis","Energy shield","Repulsion","Levitation field","Possession","Mind control","Reality distortion","Chaos storm","Matter shift","Chaos vortex","Awakening"]
const HINTS=["Hold to fire a stream of energy","Hold to build force  /  Release to detonate","Hold to lift  /  Aim and release to throw","Toggle a protective sphere","Launch everything around you","Suspend nearby people, cars and objects","Inhabit a pedestrian  /  Punch, grab or throw","Cast on a person  /  Cycle orders before casting","Twist the city and disrupt gravity","Call lightning down across the district","Dissolve a prop  /  Cast again to rebuild","Drag everything toward your aim","Amplify every power for 22 seconds"]
const DUR=[.3,.72,.66,.56,.74,.86,.9,.58,1.3,1.4,.62,.95,1.6]
const ORDERS=["follow","flee","fight"]
var g
var pop
var fx
var sfx
var selected=0
var cast=-1
var phase=0.
var muzzle=Vector3.ZERO
var charging=false
var charge=0.
var held=null # where the charge is, seen from her. Null without one
const SHOT_WINDUP_GAIN:=.7
var hold_action=""
var grab=null
var grip_distance=10.2
var guardian=false
const GUARD_TIME:=5.
const GUARD_REST:=10.
var guard_left:=0.
var host=null
var duel=preload("res://possession.gd").new()
var blast=preload("res://detonate.gd").new()
var rush=preload("res://rush.gd").new()
var host_time=0.
var order=0
var cooldown=0.
var awake=0.
var doom_awake:=false
var field=0.
var field_units=[]
var warp=0.
var warp_center=Vector3.ZERO
var storm=0.
var storm_boss_rest:=0.
const STORM_REHIT:=1.6
const STORM_REACH:=32.
enum BossBlast { NORMAL, STORM, REPULSE }
var storm_center=Vector3.ZERO
var cloud_height=27.
var strike=0.
var vortex=0.
var hole=Vector3.ZERO
var vortex_units=[]
var missiles=[]
const BOLT_FADE:=.16
var fading_bolts:=[]
var focus=null
var aim=Vector3.ZERO
var cinema=0.
var awakening=preload("res://awakening.gd").new()
var cinema_length=1.
var t=0.
var hits=0
var casts=[]
var blast_factor=1.
var guard_hit=0.
var aim_dir=Vector3.FORWARD

# Audio timing is independent of spell time and the gameplay RNG.
var bolt_hit_rest=0.
var miss_rest=0.
var thunder_rest=0.
var thunder_delay=0.
var thunder_origin=Vector3.ZERO
var field_origin=Vector3.ZERO

# Each school remembers its last variant during the session. Ordinary fire
# always returns to bolts. Slot numbers are independent of animation IDs.
var SCHOOLS=WANDA_SCHOOLS
const WANDA_SCHOOLS=["Mind","Matter","Gravity","Tempest","Reality","Awakening"]
var SPELLS=WANDA_SPELLS
const WANDA_SPELLS=[
	["possess","follow","flee","fight","massfollow","massflee","massfight"],
	["shift","unravel","transmute","reverse"],
	["vortex","gravity","crush"],
	["storm","lightning","gale"],
	["warp","rewrite","fracture","portal","luck"],
	["awaken","twins"]]
var TITLES=WANDA_TITLES
const WANDA_TITLES={
	"possess":"Possession","follow":"Follow","flee":"Flee","fight":"Fight",
	"massfollow":"Gather","massflee":"Scatter","massfight":"Uprising",
	"shift":"Matter shift","unravel":"Disintegration","transmute":"Transmutation","reverse":"Time reversal",
	"vortex":"Chaos vortex","gravity":"No more gravity","crush":"Crush",
	"storm":"Chaos storm","lightning":"Chain lightning","gale":"Gale",
	"warp":"Distortion","rewrite":"Reality rewrite","fracture":"Scarlet eclipse",
	"portal":"Pocket dimension","luck":"Probability shift","awaken":"Awakening","twins":"DoppelgÃ¤ngers"}
var TIPS=WANDA_TIPS
const WANDA_TIPS={
	"possess":"Control a pedestrian â€¢ Detonate to blow up the area",
	"follow":"Make a pedestrian follow you","flee":"Drive a pedestrian away","fight":"Turn someone into an ally",
	"massfollow":"Call the crowd to your side","massflee":"Send the crowd running","massfight":"Turn the crowd against your enemies",
	"shift":"Dissolve or restore â€¢ Shield to rebuild the area",
	"unravel":"Draw your target apart in scarlet threads",
	"transmute":"Transform nearby people, cars and objects",
	"reverse":"Rewind recent motion and destruction",
	"vortex":"Draw objects into orbit â€¢ Add a storm to electrify",
	"gravity":"Lift the street â€¢ Cast again to slam it down",
	"crush":"Compress targets at the point of impact",
	"storm":"Call a storm â€¢ Repel a charged vortex to launch it",
	"lightning":"Arc through nearby targets","gale":"Sweep a path through the street",
	"warp":"Bend the skyline and trail scarlet light in flight",
	"rewrite":"Send a wave of change across the district",
	"fracture":"Eclipse your target and fling nearby objects outward",
	"portal":"Collect objects â€¢ Cast again to eject them",
	"luck":"Jam weapons and disrupt traffic",
	"awaken":"Amplify chaos magic â€¢ Boost in flight to break through the city",
	"twins":"Summon spectral copies to fight alongside you"}
# Seconds before a powerful spell can be cast again. Shared by Combat and Free roam, keyed by variant so swapping cannot reset a timer.
var COOLDOWNS=WANDA_COOLDOWNS
const WANDA_COOLDOWNS={"awaken":120.,"rewrite":30.,"luck":26.,"twins":24.,"storm":20.,"gravity":18.,"warp":18.,
	"reverse":15.,"vortex":14.,"fracture":14.,"portal":14.,"transmute":10.,"crush":7.,
	"gale":6.,"lightning":4.,"massfight":8.,"massfollow":6.,"massflee":6.}
var recharge:={}
# These abilities recharge in both modes.
const PUSH_REST:=5.
const HEAVY_REST:=2.4
const BLINK_REST:=3.
var variants=[0,0,0,0,0,0]
var spell_count=0
var last_spell=""
var arts
var world
var weaving
var armed=false
var slab=false

func change_hero(use_sue:bool):
	SCHOOLS=g.sue.SCHOOLS if use_sue else WANDA_SCHOOLS
	SPELLS=g.sue.SPELLS if use_sue else WANDA_SPELLS
	TITLES=g.sue.TITLES if use_sue else WANDA_TITLES
	TIPS=g.sue.TIPS if use_sue else WANDA_TIPS
	COOLDOWNS=g.sue.COOLDOWNS if use_sue else WANDA_COOLDOWNS
	variants.fill(0)

func spell(school:int)->String:
	return SPELLS[school][variants[school]]

# Letting go of a lifted street or a full pocket finishes the first cast, so it is never blocked.
func wait(id:String)->float:
	if g.invisible and id=="orbit" and !g.sue.orbit.is_empty():return 0.
	if (id=="gravity" and arts.gravity>0.) or (id=="portal" and arts.flow>0):return 0.
	return recharge.get(id,0.)

## She cannot awaken twice.
func spent(id:String)->bool:return id=="awaken" and (doom_awake or awake>0.)

func cycle(school:int,by:int):
	variants[school]=posmod(variants[school]+by,SPELLS[school].size())
	sfx.ui("sue_tick" if g.invisible else "ui_tick",.78,.94+.04*variants[school])

func invoke(school:int):
	if g.wanted.doom and g.wanted.doom.locked:return
	if charging or cinema>0. or g.staged() or g.reeling() or host or school<0 or school>=6:return
	var id=spell(school)
	if spent(id):
		if miss_rest<=0.:
			sfx.cue("sue_empty" if g.invisible else "fizzle",mana(),.32,1.12)
			miss_rest=.38
		g.notice("%s   /   Already active"%TITLES[id],1.1)
		return
	if wait(id)>0.:
		if miss_rest<=0.:
			sfx.cue("sue_empty" if g.invisible else "fizzle",mana(),.32,1.12)
			miss_rest=.38
		g.notice("%s   /   %ds"%[TITLES[id],ceili(wait(id))],1.1)
		return
	if g.invisible:
		sight()
		if g.sue.invoke(id):
			spell_count+=1
			last_spell=id
			recharge[id]=COOLDOWNS[id]
			sfx.ui("sue_accept",.41,1.2)
		return
	var fresh=not (id=="gravity" and arts.gravity>0.) and not (id=="portal" and arts.flow>0)
	sight()
	selected=0
	var done=true
	sfx.ui("ui_accept",.56,.89+.045*school)
	blast_factor=1.65 if awake>0. else 1.
	if id in ORDERS:
		order=ORDERS.find(id)
		done=activate(7)==true
	elif id.begins_with("mass"):
		order=ORDERS.find(id.substr(4))
		cast=7
		phase=0.
		done=arts.invoke("massmind")
	elif id in ["gravity","crush","twins","portal","luck"]:
		cast={"gravity":5,"crush":11,"twins":12,"portal":8,"luck":7}[id]
		phase=0.
		done=arts.invoke(id)
	elif id in ["unravel","reverse","transmute","fracture","rewrite"]:
		cast={"unravel":10,"reverse":8,"transmute":5,"fracture":11,"rewrite":12}[id]
		phase=0.
		done=world.invoke(id)
	elif id in ["lightning","gale"]:
		cast=9 if id=="lightning" else 4
		phase=0.
		weaving.weather(id)
	else:
		done=activate({"possess":6,"shift":10,"vortex":11,"storm":9,"warp":8,"awaken":12}[id])==true
	if done:
		spell_count+=1
		last_spell=id
		if fresh and COOLDOWNS.has(id):recharge[id]=COOLDOWNS[id]

func reset_arts():
	cancel_hold()
	recharge.clear()
	world.reset()
	arts.reset()
	weaving.clear()
	g.sue.reset()

## A fight retry keeps the equipped spell and the world it was cast in.
func reset_for_retry():
	reset_arts()
	blast.stop()
	missiles.clear()
	fading_bolts.clear()
	field_units.clear()
	vortex_units.clear()
	field=0.
	vortex=0.
	storm=0.
	warp=0.
	g.city.warp(warp_center,0.)
	doom_awake=false
	awake=0.
	blast_factor=1.
	guardian=false
	guard_left=0.
	guard_hit=0.
	focus=null
	cast=-1
	phase=0.
	cooldown=0.
	thunder_delay=0.
	thunder_rest=0.
	rush.reset()

func arm():
	if not grab:return
	if armed:return
	armed=true
	sfx.cue("pulse",mana(),.73,.87)
	g.notice("Charged   /   Release to throw",1.2)

func cancel_hold():
	if slab:weaving.slab_drop(false)
	slab=false
	grab=null
	charging=false
	charge=0.
	armed=false
	hold_action=""


func setup(main):
	g=main
	duel.setup(main)
	blast.setup(main)
	rush.setup(main)
	pop=g.pop
	fx=g.fx
	sfx=g.sound
	arts=preload("res://chaos_arts.gd").new()
	g.add_child(arts)
	arts.setup(g)
	world=preload("res://world_hex.gd").new()
	g.add_child(world)
	world.setup(g)
	weaving=preload("res://weaving.gd").new()
	weaving.setup(g)

const SHOT_REACH:=170.
var sight_reach=170.

func mana()->Vector3:
	return g.body.global_position+Vector3.UP*(1.13*g.HERO_SCALE)

func mid(obj)->Vector3:
	if obj.kind=="car":return obj.vehicle_transform()*(Vector3.UP*obj.height)
	if obj.kind in ["heli","boss"]:return obj.global_position+Vector3.UP*obj.height
	return obj.global_position+Vector3.UP*(.78 if obj.kind!="prop" else .65)

# How wide a target is, for aiming and for blasts that reach its side before its middle.
func girth(obj)->float:return {"car":1.7,"heli":3.1,"boss":2.5}.get(obj.kind,.72)

func probe():
	if sight():focus=target(selected,sight_reach)

# Where the lens points. Cheap enough for every tick; picking a target is not.
func sight()->bool:
	if cinema>0.0 or host:return false
	var from=g.camera.global_position
	aim_dir=-g.camera.global_basis.z
	var ray=g.trace(from,from+aim_dir*170.)
	var dist=from.distance_to(ray.position) if ray else 170.
	aim=from+aim_dir*dist
	sight_reach=dist
	return true

func target(skill:int,limit=100.,attackers_only:=false):
	var origin=g.camera.global_position
	var best=null
	var score=100000.
	var line:Vector3=aim_dir
	var deep:=minf(limit,88.)+16.
	for a:Node3D in pop.targets:
		# cheap test first: most of the street is behind her, too far off or well beside the reticle
		var rough:Vector3=a.position-origin
		var along:=rough.dot(line)
		if along<-4. or along>deep:continue
		var off:=rough.length_squared()
		if off>9025. or off-along*along>256.:continue
		if a.world_hold or a.sinking:continue
		if attackers_only and !(a.hostile or a.war):continue
		if !a.visible and !(skill==10 and a.broken):continue
		if a.broken and skill!=10:continue
		if skill in [6,7] and a.kind!="person":continue
		if a.kind=="boss" and skill in [2,10]:continue # too much of it to lift or remake
		if skill==10 and a.kind=="person":continue
		var offset=mid(a)-origin
		var d=offset.dot(aim_dir)
		if d<1.5 or d>minf(limit+1.,88.):continue
		var miss=(offset-aim_dir*d).length()
		var radius=girth(a)
		var assist=clampf(d*.092,.56,4.8) if skill in [2,6,7,10] else clampf(d*.032,.25,2.2)
		if miss>radius+assist:continue
		var w=miss/(radius+assist)+d*.0055
		if w<score:
			best=a
			score=w
	if best and g.trace(origin,mid(best)):return null
	return best

func activate(skill:int,action="cast"):
	if g.staged() or g.reeling():return
	var doom=g.wanted.doom
	if doom and doom.locked and skill not in [0,2,3,4]:return
	if skill==12 and spent("awaken"):return
	if host:
		unhost()
		return
	if cinema>.0:return
	if charging:
		if skill==2 and grab:release()
		else:return
	if skill==0 and cooldown>0.:return
	if recharge.has({1:"heavy",3:"shield",4:"push"}.get(skill,"")):
		if miss_rest<=0.:
			sfx.cue("fizzle",mana(),.24,1.2)
			miss_rest=.38
		return
	if skill==10 and guardian:
		restore_area()
		return true
	var a=null
	if skill in [2,6,7,10]:
		a=target(skill,g.camera.global_position.distance_to(aim))
		if skill==2 and awake>0.:
			# When the reticle hits a facade, a prop merely inside the
			# generous grab-assist cone shouldn't steal an entire wall.
			var direct=false
			if a:
				var on_axis=Geometry3D.get_closest_point_to_segment(mid(a),g.camera.global_position,aim)
				var radius=1.28 if a.kind=="car" else (.62 if a.kind=="person" else .45)
				direct=mid(a).distance_to(on_axis)<radius
			slab=not direct and weaving.tear(aim)
			if slab:
				charging=true
				charge=0.
				cast=2
				phase=0.
				hold_action=action
				grip_distance=12.
				return
		if !a:
			if skill==10 and g.city.has_method("repair") and g.city.repair(aim,12.):
				cast=10
				phase=0.
				fx.blast(aim,7.,fx.GOLD,.9)
				sfx.cue("restore",aim,.89)
				if mana().distance_squared_to(aim)>900.:sfx.cue("spark",mana(),.44,1.08)
				g.notice("Structure restored")
				return true
			if miss_rest<=0.:
				sfx.cue("fizzle",mana(),.32)
				miss_rest=.38
			g.notice("Aim at "+("a pedestrian" if skill in [6,7] else ("a street prop" if skill==10 else ("a wall, person, vehicle or prop" if awake>0. else "a person, vehicle or prop"))))
			return
	cast=skill
	phase=0.
	casts.append(skill)
	if casts.size()>40:casts.pop_front()
	var src=mana()
	var pos=aim
	var locked:bool=focus and !focus.broken and !focus.world_hold and !focus.sinking and selected==skill
	if locked:pos=mid(focus)
	var dir=(pos-src).normalized()
	blast_factor=1.65 if awake>0 else 1.
	if skill in [8,9] and g.cinematics and action!="silent":
		cinema_length=1.55
		cinema=cinema_length
		g.cine_yaw=g.yaw
	match skill:
		0:
			cooldown=.102 if awake>0 else .192
			muzzle=g.hero.jab(dir)
			# One launch per volley, even when Awakening splits it into three.
			sfx.cue("bolt",muzzle,.49 if awake>0. else .57,.87 if awake>0. else 1.)
			# a red reticle is a lock: the bolt follows whatever it was on
			shoot(pos,false,focus if locked and weaving._foe(focus) else null)
			if awake>0:
				# A wide fan turns toward different visible targets as the bolts travel.
				var sought=[]
				for signum in [-1.,1.]:
					var best=null
					var score=INF
					for candidate in pop.targets:
						if candidate==focus or candidate in sought or !weaving._ok(candidate):continue
						var off=mid(candidate)-muzzle
						var ahead=off.dot(dir)
						if ahead<2. or ahead>87.:continue
						var lateral=off.dot(g.camera.global_basis.x)*signum
						var cost=(off-dir*ahead).length()+ahead*.16-3.*clampf(lateral,-1.,1.)
						if cost<score and cost<24. and !g.trace(muzzle,mid(candidate)):
							score=cost
							best=candidate
					shoot(pos+g.camera.global_basis.x*signum*maxf(1.6,pos.distance_to(muzzle)*.28),false,best)
					if best:sought.append(best)
		1,2:
			charging=true
			charge=0.
			hold_action=action
			grab=a
			grip_distance=10.2
			if skill==1:sfx.cue("wanda_ignite",src,.69*SHOT_WINDUP_GAIN)
			else:sfx.cue("grip",src,.73,.86 if grab.kind=="car" else 1.)
			if grab:
				arts.detach(grab)
				for j in range(field_units.size()-1,-1,-1):
					if field_units[j][0]==grab:field_units.remove_at(j)
				vortex_units.erase(grab)
		3:
			if guardian:return
			guardian=true
			guard_left=GUARD_TIME
			sfx.cue("shield",src,.81)
			fx.wave(src,2.8)
			g.notice("Shield raised")
		4:
			recharge.push=PUSH_REST
			sfx.cue("repulse",src,.98,.87 if awake>0. else 1.)
			weaving.scatter()
			impact(src,17.*blast_factor,42.*blast_factor,1.75,Vector3.ZERO,false,false,BossBlast.REPULSE)
			fx.wave(src,23.*blast_factor,fx.LILAC,.85)
			fx.surge(src,8.*blast_factor)
			if vortex>0 and src.distance_to(hole)<28.:
				vortex=.01
		5:
			field=8.
			field_origin=src
			sfx.cue("levitate",src,.87)
			field_units.clear()
			var r=21.*blast_factor
			for b in pop.targets:
				if b.broken or b.world_hold or !b.visible or b.kind=="boss" or src.distance_to(mid(b))>r:continue
				arts.detach(b)
				field_units.append([b,b.global_position+Vector3.UP*randf_range(2.8,6.5),randf()*TAU])
			fx.blast(src,r,fx.LILAC,1.1)
			pop.panic(src,r)
		6:
			sfx.cue("possess",src,.84)
			host=a
			host_time=24.
			pop.command(a,"possess")
			duel.enter()
			g.body.velocity=Vector3.ZERO
			fx.lightning(src,mid(a),.125,fx.LILAC,.65)
			fx.wave(mid(a),4.,fx.LILAC)
			g.notice("Possessed   /   "+(g.pad.binding("flight") if g.gamepad else g.label("flight"))+" to return")
		7:
			sfx.cue("command",src,.73,[1.,1.15,.85][order])
			pop.command(a,ORDERS[order])
			fx.lightning(src,mid(a),.065,fx.LILAC,.5)
			fx.wave(mid(a),2.6,fx.LILAC)
			g.notice("Command   /   "+ORDERS[order].capitalize())
		8:
			sfx.cue("warp",src,.95)
			warp=10.
			warp_center=src
			fx.blast(src,32.,fx.LILAC,1.65)
			fx.spire(src-Vector3.UP,4.5,20.,fx.LILAC,1.3)
			pop.panic(src,42.)
		9:
			sfx.cue("storm",src,.91)
			thunder_rest=maxf(thunder_rest,1.6)
			storm=10.
			storm_boss_rest=0.
			strike=0.
			storm_center=Vector3(src.x,1.,src.z)
			cloud_height=maxf(27.,src.y+20.)
			pop.panic(storm_center,70.)
			fx.wave(src,42.,fx.CRIMSON,1.5)
			fx.spire(src-Vector3.UP,2.6,cloud_height-src.y,fx.CRIMSON,1.5)
			fx.surge(src,9.)
		10:
			var was=a.global_position
			if a.broken or a.get_meta("wrecked",false) or a.get("out"):
				sfx.cue("restore",src,.8,1.1)
				pop.restore(a)
				g.notice("Matter restored" if a.kind!="person" else "Back on their feet")
			else:
				sfx.cue("shift",src,.8)
				pop.shatter(a)
				g.notice("Matter dissolved")
			fx.blast(was+Vector3.UP,3.5,fx.GOLD)
			fx.lightning(src,was+Vector3.UP,.056,fx.GOLD,.32)
		11:
			hole=src+dir*clampf(src.distance_to(pos),3.,22.)
			hole.y=maxf(hole.y,3.)
			sfx.cue("vortex",hole,.98)
			vortex=7.
			vortex_units.clear()
			fx.blast(hole,12.,fx.LILAC)
			fx.burst(hole,9.,fx.LILAC,0,1.1)
			pop.panic(hole,32.)
		12:
			awake=22.
			if g.cinematics and action!="silent":
				awakening.start(g)
				return true
			sfx.cue("awaken",src,.88)
			fx.wave(src,23.,fx.GOLD,1.17)
			fx.lightning(src,src+Vector3.UP*98.,.54,fx.CRIMSON,1.24)
			fx.spire(src-Vector3.UP,3.4,30.,fx.GOLD,1.9)
			fx.spire(src-Vector3.UP,1.7,17.,fx.CRIMSON,1.4)
			fx.surge(src,11.)
			impact(src,18.,34.,1.35)

	return true

func restore_area():
	cast=10
	phase=0.
	var origin=mana()
	var r=45. if awake>0. else 28.
	g.city.repair(origin,r)
	world.cleanse(origin,r)
	for a in pop.targets:
		if a.world_hold or a.kind=="person" or mid(a).distance_to(origin)>r:continue
		if a.broken or a.get_meta("wrecked",false):
			pop.restore(a)
			fx.lightning(origin,mid(a),.028,fx.GOLD,.36)
	fx.wave(origin,r,fx.GOLD,1.)
	fx.light(origin,4.,r*.55,fx.GOLD)
	sfx.cue("restore",origin,.95,.8)
	g.notice("Nearby structures and objects restored")

func unhost():
	if !host:return
	blast.stop()
	duel.leave()
	fx.lightning(mid(host),mana(),.09,fx.LILAC,.52)
	pop.command(host,"release")
	sfx.cue("release",mana(),.78,1.08)
	host=null
	host_time=0.
	g.notice("Returned to your body")

func release():
	if !charging:return
	if cast==1 and charge<1.:
		# let go too early: the energy is lost and nothing is fired
		cancel_hold()
		cast=-1
		sfx.cue("fizzle",mana(),.3,1.1)
		return
	charging=false
	phase=.45
	var src=mana()
	if cast==1:
		g.frame_watch.mark("charged_release",src)
		recharge.heavy=HEAVY_REST
		shoot(mid(focus) if focus else aim,true)
		if _doom_lock(focus):
			missiles.back().append(focus)
			missiles.back()[5]=1000.
		sfx.cue("charged",src,.97,.84)
	elif slab:
		weaving.slab_drop(true)
		slab=false
	elif grab:
		if armed:weaving.prime(grab)
		var dir=(aim-mid(grab)).normalized()
		if dir.dot(aim_dir)<.5:dir=aim_dir
		pop.impulse(grab,dir*(31.+charge*28.)*blast_factor+Vector3.UP*4.)
		fx.blast(mid(grab),2.2,fx.GOLD,.64)
		sfx.cue("throw",mid(grab),.72+.24*charge,(.8 if grab.kind=="car" else 1.)+.1*charge)
		grab=null
	armed=false
	charge=0.

func _doom_lock(obj)->bool:
	var boss=g.wanted.doom
	return boss!=null and boss==g.wanted.boss and boss.vulnerable() and obj==boss.unit

func shoot(pos:Vector3,big:bool,seek=null):
	var src=(g.hero.hand(true)+g.hero.hand(false))*.5 if big else muzzle
	if g.trace(mana(),src):src=mana() # up against a wall her palms reach through it
	var vel=(pos-src).normalized()*(80. if big else 104.)
	var shot:=[src,vel,2.,(4.5+charge*9. if big else 2.5)*blast_factor,big,1000. if seek else src.distance_to(pos)]
	# Slot 6 is the optional target. Only Wanda's primary has a fade time in slot 7.
	if !big:shot.append_array([seek,BOLT_FADE])
	missiles.append(shot)
	fx.light(src,4.,4.)
	fx.kick=maxf(fx.kick,.12 if big else .024)
	g.punch=maxf(g.punch,4. if big else .7)

# Use the storm's footprint so a hovering boss can attract a bolt too.
func _storm_boss()->Vector3:
	var b=g.wanted.boss
	if storm_boss_rest>0. or !b.unit or !b.vulnerable():return Vector3.INF
	var at:Vector3=b.core()
	if Vector2(at.x-storm_center.x,at.z-storm_center.z).length()>STORM_REACH:return Vector3.INF
	if at.y>cloud_height+STORM_REACH or g.trace(Vector3(at.x,maxf(cloud_height,at.y+1.),at.z),at):return Vector3.INF
	return at

## way is the direction of the shot. What it hits is sent along it. A blast without one lifts everything around it.
func impact(pos:Vector3,radius:float,push:float,weight:float,way:=Vector3.ZERO,charged:=false,bolt:=false,boss_blast:=BossBlast.NORMAL):
	if g.wanted.doom:g.wanted.doom.blast_contact(pos,radius,weight)
	var center=pos
	if center.y<.2:center.y=.2
	if g.invisible:g.sue.look.hit(center,radius,way,weight)
	elif charged:fx.erupt(center,radius,weight)
	elif bolt:fx.snap(center,radius,weight)
	else:fx.blast(center,radius,fx.CRIMSON,weight)
	var near=center.distance_to(g.camera.global_position)
	if weight>1.3 and near<45.:
		# The camera supplies impact recoil. Repeated ranged impacts must
		# never slow time or postpone the next input.
		g.punch=5.*(1.-near/60.)
	if g.city.has_method("damage"):g.city.damage(center,radius,push,radius>=7.)
	pop.panic(center,maxf(15.,radius*1.85))
	for a in pop.targets:
		if !a.visible or a.broken or a.sinking or a.world_hold or a==grab or a in weaving.salvo:continue
		var d=mid(a)-center
		var near_=maxf(0.,d.length()-(girth(a) if a.kind in ["heli","boss"] else 0.))
		if near_>radius:continue
		var factor=1.-near_/radius
		if a.kind=="boss" and boss_blast!=BossBlast.NORMAL:
			var b=g.wanted.boss
			if a!=b.unit or !b.vulnerable():continue
			var lightning:=boss_blast==BossBlast.STORM
			if lightning:
				# Adjacent splash and awakened strikes share the same limit.
				if storm_boss_rest>0.:continue
				storm_boss_rest=STORM_REHIT
			var away:Vector3=mid(a)-(mana() if lightning else center)
			away.y=0.
			if away.is_zero_approx():away=Vector3.FORWARD.rotated(Vector3.UP,g.yaw)
			var scale:float=.5+.5*factor
			b.spell_hit(away.normalized()*(10. if lightning else 20.)*scale,(8. if lightning else 40.)*scale)
		elif a.kind=="prop" and push*factor>10.:pop.shatter(a)
		else:
			for j in range(field_units.size()-1,-1,-1):
				if field_units[j][0]==a:field_units.remove_at(j)
			var launch:Vector3=d.normalized()+Vector3.UP*.78
			if Vector2(way.x,way.z).length()>.2:
				d.y=0.
				launch=(Vector3(way.x,0.,way.z).normalized()*1.1+d/maxf(1.5,d.length())).normalized()+Vector3.UP*.24
			if charged and _doom_lock(a):
				g.wanted.doom.struck(way.normalized()*push*(.33+.85*factor),true,near_<=3.)
			else:
				pop.impulse(a,launch.normalized()*push*(.33+.85*factor))
		hits+=1

# The charge grows in front of her outstretched palms. Keep it beyond the
# animated torso as well, even in a dive or a fast turn. The actual release
# sweep starts at the palms so it cannot skip a near wall.
func _charge_plane(axis:Vector3)->float:
	var hero=g.hero
	var rig=hero.outfit
	var chest:Vector3=(rig.shoulders[0]+rig.shoulders[1])*.5
	var edge:float=hero.to_global(chest).dot(axis)
	edge=maxf(edge,hero.to_global(rig.point(rig.bones.head)).dot(axis))
	edge=maxf(edge,hero.to_global(rig.point(rig.bones.pelvis)).dot(axis))
	return edge+.24

func _draw_charge(hands:Vector3):
	var view:=Basis(Vector3.UP,g.yaw)*Basis(Vector3.RIGHT,g.pitch)
	var ahead:=-view.z
	var radius:float=.123+charge*.35
	var point:=hands+view.x*.12
	point+=ahead*(maxf(_charge_plane(ahead),hands.dot(ahead)+.1)+radius-point.dot(ahead))
	held=point-g.hero.position
	fx.core("charge",point,radius)
	fx.flash(point,1.1+charge*2.2,fx.SCARLET,.5)
	fx.seal(point,.36+charge*.64,ahead,.018,fx.EMBER.lerp(fx.SCARLET,.55),.97)
	for arm in 5:
		# Threads wind into the ball, in the plane of the seal.
		var prev:=Vector3.INF
		for j in 6:
			var u:=j/5.
			var way:float=arm*TAU/5.-t*5.-u*2.3
			var to:=point+(view.x*cos(way)+view.y*sin(way))*radius*lerpf(1.,2.05+.25*sin(t*9.+arm*2.),u)
			if j:fx.line(prev,to,.013+.012*charge,fx.EMBER if arm%2 else fx.SCARLET,(1.-u)*.95)
			prev=to
	if randf()<fx.pace*30.:
		var v:=view*Vector3(randfn(0,.6),randfn(0,.6),0.)
		fx.mote(point+v,-v*4.,.14,.24,fx.EMBER)

## Cosmetic only. A spent bolt cannot hit anything while its glow dies away.
func _fade_bolts(dt:float):
	for i in range(fading_bolts.size()-1,-1,-1):
		var bolt=fading_bolts[i]
		var u:float=bolt.age/bolt.duration
		if u>=1.:
			fading_bolts.remove_at(i)
			continue
		var opacity:=1.-smoothstep(0.,1.,u)
		var at:Vector3=bolt.end+bolt.dir*(2.4*(1.-pow(1.-u,4.)))
		var radius:=.135*sqrt(opacity)
		fx.core("spent_bolt"+str(i),at,radius,1.,opacity)
		fx.comet("spent_tail"+str(i),at,bolt.dir,4.*opacity,radius*4.6,opacity)
		bolt.age+=dt

func projectiles(dt):
	# where everything that can be hit is, looked up once for all shots
	var marks:=PackedVector3Array()
	var foes:=[]
	if !missiles.is_empty():
		# Reject distant centres before the inner loop. Include the full
		# travel radius because seeking bolts can change direction this tick.
		var bounds:=AABB(missiles[0][0],Vector3.ZERO)
		var speed:=104.
		for shot in missiles:
			bounds=bounds.expand(shot[0])
			speed=maxf(speed,shot[1].length())
		bounds=bounds.grow(3.5+speed*dt)
		for obj in pop.targets:
			if obj.broken or obj.sinking or obj.world_hold or !obj.visible:continue
			var center:=mid(obj)
			if !bounds.has_point(center):continue
			foes.append(obj)
			marks.append(center)
	for i in range(missiles.size()-1,-1,-1):
		var m=missiles[i]
		var a=m[0]
		var fade_time:float=m[7] if m.size()>7 else 0.
		var primary:=fade_time>0.
		if m.size()>6 and m[6] and weaving._foe(m[6]) and (!m[4] or _doom_lock(m[6])):
			var toward=mid(m[6])-a
			var steering=1.-exp(-dt*(44. if toward.length()<9. else 11.))
			var speed:=80. if m[4] else 104.
			m[1]=m[1].lerp(toward.normalized()*speed,steering).normalized()*speed
			if !primary and toward.length()<dt*(speed+1.):m[5]=0.
		var b=a+m[1]*dt
		if primary:
			# Sweep the last segment too, including a wall exactly at the aim point.
			b=a+(m[1]*minf(dt,m[2])).limit_length(m[5]+.01)
		m[2]-=dt
		m[5]-=a.distance_to(b)
		var hit=g.trace(a,b)
		var point=hit.position if hit else b
		var collided=!hit.is_empty() or (!primary and m[5]<=0.)
		if g.wanted.doom and g.wanted.doom.locked:
			var contact:Vector3=g.wanted.doom.contact(a,point)
			if contact.is_finite():
				collided=true
				point=contact
		if !collided:
			var reach_sq:float=pow(a.distance_to(b)+2.5,2.) if primary else 12.
			for n in marks.size():
				var ctr:=marks[n]
				if ctr.distance_squared_to(b)>reach_sq:continue
				var obj=foes[n]
				if obj.broken or obj.world_hold or !obj.visible:continue
				var size=1.48 if obj.kind=="car" else (girth(obj) if obj.kind in ["heli","boss"] else .74)
				if Geometry3D.get_closest_point_to_segment(ctr,a,b).distance_to(ctr)<=size:
					collided=true
					point=ctr
					break
		if collided or m[2]<=0. or m[5]<=0.:
			if collided:
				if m[4]:g.frame_watch.mark("charged_impact",point)
				impact(point,m[3],m[3]*(3.4 if m[4] else 2.6),1.6 if m[4] else .51,m[1].normalized(),m[4],primary)
				if m[4]:
					# Use the radius recorded at launch, even after charge has reset.
					var power=clampf((m[3]-4.5)/9.,0.,1.)
					sfx.cue("blast",point,.72+.28*power,1.12-.31*power)
				elif bolt_hit_rest<=0.:
					sfx.cue("hit",point,.48,1.23 if m[3]<3. else .98)
					bolt_hit_rest=.074
			elif primary:
				fading_bolts.append({end=b,dir=m[1].normalized(),age=0.,duration=fade_time})
			missiles.remove_at(i)
		else:
			m[0]=b
			# Grow the streak and spiral behind the projectile as it travels.
			# A full 3.78 m trail on the first step extended behind the caster.
			var along:Vector3=m[1].normalized()
			var travel:float=m[1].length()*maxf(0.,2.-m[2])
			# A boosted caster can keep pace long after the initial release.
			if m[4] and b.distance_squared_to(g.hero.global_position)<49.:
				travel=minf(travel,b.dot(along)-_charge_plane(along))
				if travel<.02:continue
			var r:=minf(.34,travel) if m[4] else .135
			fx.comet("tail"+str(i),b,along,minf(travel,5.6 if m[4] else 4.4),r*(4.4 if m[4] else 4.6),1.,travel)
			fx.core("shot"+str(i),b,r,.35 if m[4] else 1.)
			fx.flash(b,r*(8. if m[4] else 9.),fx.SCARLET,.7)
			if !fx.blind and i<24:
				# Threads wind round the flame and open out behind it.
				var side=along.cross(Vector3.UP if absf(along.y)<.97 else Vector3.BACK).normalized()
				var across=along.cross(side)
				for arm in (3 if m[4] else 1):
					var prev=b
					for j in range(1,17):
						if .25*j>travel:break
						var q=j*.31+t*22.+arm*TAU/3.
						var to=b-along*(.25*j)+(cos(q)*side+sin(q)*across)*r*(.7+.08*j)
						fx.line(prev,to,r*.07,fx.EMBER if arm!=1 else fx.SCARLET,.9-.05*j)
						prev=to
			var life:=.31
			if m[4]:
				# A slow spark can be overtaken even when its parent is clear.
				var closing:float=maxf(0.,g.body.velocity.dot(along))+m[1].length()*.036
				life=minf(life,travel/closing)
			if life>.025 and randf()<dt*60.:fx.mote(b,-m[1]*.05+Vector3(randfn(0.,1.),randfn(0.,1.),randfn(0.,1.)),r*1.1,life,fx.EMBER,3.)
	if !fading_bolts.is_empty():_fade_bolts(dt)

func step(dt:float,real_dt:float):
	t+=dt
	held=null
	bolt_hit_rest=maxf(0.,bolt_hit_rest-real_dt)
	miss_rest=maxf(0.,miss_rest-real_dt)
	thunder_rest=maxf(0.,thunder_rest-real_dt)
	if thunder_delay>0.:
		thunder_delay-=real_dt
		if thunder_delay<=0.:sfx.cue("thunder",thunder_origin,.85)
	cooldown-=dt
	for id in recharge.keys():
		recharge[id]-=real_dt
		if recharge[id]<=.000001:
			recharge.erase(id)
			# a key kept down through the rest starts the next charge by itself
			if id=="heavy" and !charging and !grab and !host and Input.is_action_pressed("pc_heavy"):activate(1,"heavy")
			if g.equipped>=0 and spell(g.equipped)==id:sfx.ui("ui_tick",.7,1.34)
	if awake>0. and awake<=dt:sfx.cue("release",mana(),.58,.72)
	awake=22. if doom_awake else maxf(0.,awake-dt)
	cinema=maxf(0.,cinema-real_dt)
	awakening.tick()
	guard_hit=maxf(0.,guard_hit-dt)
	if guardian:
		guard_left-=dt
		if guard_left<=0.:
			guardian=false
			recharge.shield=GUARD_REST
			sfx.cue("shield_off",mana(),.61)
			fx.wave(mana(),2.8)
	blast.step(dt,real_dt)
	rush.tick(dt)
	if host and !blast.busy():
		host_time-=dt
		if host_time<=0 or host.broken:unhost()
		else:duel.step(dt)
	arts.step(dt)
	world.step(dt)
	weaving.step(dt)
	if cast!=-1:
		phase+=dt/DUR[cast]
		if charging:phase=minf(.45,phase)
		if phase>=1.:cast=-1
	if charging:
		var building=charge<1.
		charge=minf(1.,charge+dt*.86)
		var palm=g.hero.hand(false)
		if building and charge==1.:
			var gain:=.46*SHOT_WINDUP_GAIN if cast==1 else .46
			if cast==1:sfx.cue("wanda_ready",palm,gain)
			else:sfx.cue("spark",palm,gain,.88 if grab else 1.18)
		if slab:
			weaving.slab_hold(dt)
		elif grab:
			var dest=g.camera.global_position+aim_dir*grip_distance
			dest.y=maxf(.85,dest.y)
			var wall=g.trace(mana(),dest)
			if wall:dest=wall.position+wall.normal*1.4
			pop.suspend(grab,dest,.11)
			fx.orb("grip",mid(grab),1.73 if grab.kind=="car" else 1.06,2,fx.CRIMSON,.8)
			fx.line(palm,mid(grab),.018,fx.CRIMSON,.77)
			if randf()<dt*14.:fx.lightning(palm,mid(grab),.026,fx.CRIMSON,.13)
		else:
			_draw_charge((palm+g.hero.hand(true))*.5)
	projectiles(dt)
	if field>0.:
		field-=dt
		if field<=0.:sfx.cue("release",field_origin,.48,.95)
		for item in field_units:
			var a=item[0]
			if a==grab or a.broken or a.sinking or a.world_hold or a in vortex_units or a in weaving.salvo:continue
			var p=item[1]+Vector3.UP*sin(t*1.8+item[2])*.47
			pop.suspend(a,p,.14)
			fx.flash(mid(a),2.7,fx.LILAC,.53)
			if randf()<dt*5.:fx.mote(mid(a),Vector3.UP*1.84,.32,.8,fx.LILAC)
	if warp>0.:
		warp=maxf(0.,warp-dt)
		if warp==0.:sfx.cue("restore",warp_center,.62,.83)
		var w=minf(1.,minf(warp,10.-warp))
		g.city.warp(warp_center,w)
		for i in 3:
			fx.ring(warp_center,7.+fmod(t*5.+i*15.,45.),Vector3(sin(t+i)*.3,1.,cos(t+i)*.3),.061,fx.LILAC,w*.61)
		if randf()<dt*4.:
			for a in pop.targets:
				if !a.broken and a.visible and a!=grab and mid(a).distance_to(warp_center)<25.:
					pop.impulse(a,Vector3(randf_range(-3,3),randf_range(3.,6.),randf_range(-3,3)))
	if storm>0.:
		storm-=dt
		storm_boss_rest=maxf(0.,storm_boss_rest-dt)
		strike-=dt
		var sky=Vector3(storm_center.x,cloud_height,storm_center.z)
		for i in (10 if fx.quality>0 else 6):
			var angle=t*.21+i*2.4
			var p=sky+Vector3(sin(angle)*(i+5.),sin(i*2.)*3.,cos(angle)*(i+5.))
			var separation=absf(g.camera.global_position.y-p.y)
			var opacity=minf(.94,storm*.96)*smoothstep(1.,10.,separation)
			fx.orb("storm"+str(i),p,13.,4,fx.CRIMSON,opacity,Vector3(1.45,.54,1.))
		if strike<=0. and vortex>0.:
			strike=.41
			fx.lightning(hole+Vector3(5.*sin(t*4.),38.,5.*cos(t*4.)),hole,.17,fx.CRIMSON,.24)
			fx.light(hole,6.,13.)
			sfx.cue("strike",hole,.51,1.1)
		elif strike<=0.:
			strike=randf_range(.29,.61) if awake<=0. else .2
			var target_pos=storm_center+Vector3(randf_range(-23,23),0.,randf_range(-23,23))
			target_pos.y=g.city.roof_at(target_pos)+.32
			var boss_pos:=_storm_boss()
			if boss_pos!=Vector3.INF:
				target_pos=boss_pos
			elif randf()<.67:
				var nearest=18.
				for a in pop.targets:
					if a.broken or a.sinking or !a.visible or a.kind=="boss":continue
					var d=mid(a).distance_to(target_pos)
					if d<nearest:
						nearest=d
						target_pos=mid(a)
			var source=sky+Vector3(randfn(0.,9.),1.,randfn(0.,9.))
			fx.lightning(source,target_pos,.36,fx.CRIMSON,.44)
			fx.lightning(source,target_pos,.09,fx.GOLD,.3)
			fx.spire(target_pos,2.3*blast_factor,8.,fx.CRIMSON,.62)
			impact(target_pos,7.6*blast_factor,27.,1.25,Vector3.ZERO,false,false,BossBlast.STORM)
			sfx.cue("strike",target_pos,.64 if awake>0. else .77)
			# Each arc cracks at the impact. Space out the low rolling tails.
			if thunder_rest<=0.:
				thunder_origin=target_pos.lerp(sky,.45)
				thunder_delay=clampf(g.camera.global_position.distance_to(thunder_origin)/343.,.08,.48)
				thunder_rest=2.3
	if vortex>0.:
		vortex-=dt
		fx.orb("well",hole,1.95,0,fx.LILAC)
		fx.orb("star",hole,.93,5)
		fx.flash(hole,6.,fx.LILAC,.63)
		# Matter spirals in along glowing arms, tight at the core and thin at the rim.
		var open=minf(1.,(7.-vortex)*1.6)*minf(1.,vortex*2.)
		for arm in [2,3,4,6][fx.quality]:
			var pts=PackedVector3Array()
			for j in 11:
				var far=(1.1+j*.62)*open
				var ang=t*5.2+arm*TAU/[2,3,4,6][fx.quality]-j*.36
				pts.append(hole+Vector3(cos(ang)*far,sin(ang*1.4+arm)*far*.27,sin(ang)*far))
			fx.ribbon(pts,.62,fx.LILAC if arm%2 else fx.CRIMSON,.85*open,arm%2==0)
		for i in 3:
			var ang=t+i*2.
			fx.ring(hole,2.4+i*.7,Vector3(cos(ang),.6,sin(ang)),.048,fx.CRIMSON,.79,true)
			var offset=Vector3(sin(ang*6.),sin(ang*5.)*.6,cos(ang*6.))*7.
			fx.mote(hole+offset,-offset*2.8,.55,.39,fx.LILAC)
		var coupled=storm>0.
		var limit=30 if coupled else 24
		var reach=33. if coupled else 22.
		for i in range(vortex_units.size()-1,-1,-1):
			if !weaving._ok(vortex_units[i]):vortex_units.remove_at(i)
		if vortex_units.size()<limit:
			for a in pop.cars if coupled else pop.targets:
				if !weaving._ok(a) or a in vortex_units or a in weaving.salvo:continue
				if mid(a).distance_squared_to(hole)<pow(reach*blast_factor,2.):
					arts.detach(a)
					vortex_units.append(a)
					if vortex_units.size()>=limit:break
		if coupled:weaving.constellation(dt)
		else:
			for a in vortex_units:
				var p=t*2.9+a.get_index()
				pop.suspend(a,hole+Vector3(cos(p)*2.8,sin(p*.63)*2.,sin(p)*2.8),.16)
		if vortex<=0.:
			impact(hole,16.,46.,1.7)
			fx.wave(hole,24.,fx.LILAC,1.)
			fx.spire(hole-Vector3.UP*3.,3.,14.,fx.LILAC,1.1)
			fx.surge(hole,9.)
			sfx.cue("blast",hole,1.,.7)
			vortex_units.clear()
