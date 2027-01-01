extends Node
## Only the real player camera is a listener. Beds are stereo, world cues are mono.
const BANK=preload("res://sound_bank.gd").CUES
const BEDS=["street","night","room","shore","wind","rain","pour","coil","aura","gravity","score",
	"sue_focus","sue_field","sue_glide","sue_cloak","wanda_charge"]
const DISTRICT=["car_pass","siren","horn","skid","passerby"]
const LIGHT=["step","indoor","wanda_step","wanda_indoor","cloth","debris","metal","wood","splash","fizzle","glass",
	"sue_step","sue_indoor","sue_empty","sue_swing","sue_charge","sue_coast"]
const HEAVY=["siphon","surge","lance","ruin","evocation","blast","collapse","awaken","thunder","thunderclap","far_thunder","vortex","storm","repulse","charged","rumble",
	"sue_push","sue_finisher","sue_break","sue_building","sue_hurl","sue_ruin","sue_fracture","sue_crash","sue_thud"]
const GAPS={sue_contact=.066,sue_slam=.074,sue_fracture=.09,sue_shield=.11,sue_step=.105,sue_indoor=.105,
	sue_tick=.048,sue_boost=.38,sue_empty=.2,sue_crash=.15,sue_ruin=.32,evocation=4.7,bolt=.058,hit=.064,blast=.122,glass=.12,creak=.72,collapse=.66,thunder=1.3,
	strike=.18,masonry=.14,debris=.3,siren=5.,skid=2.,horn=4.,shot=.075,cloth=.23,
	ui_tick=.048,ui_back=.08,whoosh=.38,car_pass=2.1,rumble=.55,crash=.17,step=.105,indoor=.105,wanda_step=.105,wanda_indoor=.105,passerby=.11,
	swing=.082,punch=.085,grapple=.135}
const CAP={sue_spike=3,sue_shield=2,sue_slam=3,sue_contact=3,sue_crash=2,sue_fracture=2,blast=3,collapse=2,thunder=1,bolt=4,hit=3,glass=2,strike=3,masonry=3,shot=3,debris=2,
	swing=2,punch=2,grapple=2}
const LEVEL={bolt=.77,shot=.82,hit=.76,shield_hit=.76,blast=1.19,collapse=1.06,
	strike=.91,storm=.93,awaken=1.06,rumble=.85,glass=.72,metal=.72,wood=.74,creak=.73,
	car_pass=.48,horn=.45,skid=.54,siren=.64,debris=.64,masonry=.81,crash=.9,
	swing=.92,punch=1.08,grapple=.91}
# evens out the loudness of the samples the bosses use
const FOE={bolt=.62,surge=1.5,siphon=2.,lance=1.05,ruin=1.5,blast=.95,charged=1.35,strike=1.3,thunder=1.75,throw=1.2,rumble=1.2,grip=1.3,pulse=1.2}
const POOL=36
const FALL_VOICES:=3
# The boss theme opens with eleven near-silent seconds. It enters just before its first hit,
# which lands on the transformation, and it loops back to that hit.
const DROP:=11.31
const LEAD:=1.3
const OFF=-80.
var master_volume:=1.:
	set(value):
		master_volume=clampf(value,0.,1.)
		if buses.has("Master"):_fader("Master",master_volume)
var volume=.8
var ambient=.62
var music=.52
var rng=RandomNumberGenerator.new()
var samples={}
var last_take={}
var voices=[]
# One spatial voice per nearby collapse, separate from the short impact pool.
var _fall_idle:Array[AudioStreamPlayer3D]=[]
var _fall_active:={}
var menus=[]
var beds={}
var due={}
var clock=0.
var indoor=0.
var duck=0.
var quiet=0.
var windup=false
var buses={}
var space_filter:AudioEffectLowPassFilter
var rain_filter:AudioEffectLowPassFilter # rain heard from under a roof
var gains={}
var _elapsed=0.
var _menu_index=0
var _last_health=false

func _bus(label:String,send:String="Master"):
	var idx=AudioServer.get_bus_index(label)
	if idx<0:
		AudioServer.add_bus()
		idx=AudioServer.bus_count-1
		AudioServer.set_bus_name(idx,label)
		AudioServer.set_bus_send(idx,send)
	buses[label]=idx
	return idx

func _route():
	buses["Master"]=AudioServer.get_bus_index("Master")
	_fader("Master",master_volume)
	var world=_bus("Chaos world")
	_bus("Chaos roar") # past the compressor, which would press a loud roar back into the noise
	_bus("Chaos UI")
	_bus("Chaos city")
	_bus("Chaos score")
	var shower=_bus("Chaos rain","Chaos city")
	if AudioServer.get_bus_effect_count(shower)==0:AudioServer.add_bus_effect(shower,AudioEffectLowPassFilter.new())
	rain_filter=AudioServer.get_bus_effect(shower,0)
	var hall=_bus("Chaos interior","Chaos world")
	# Buses outlive the scene. Do not stack effects when the city restarts.
	if AudioServer.get_bus_effect_count(world)==0:
		space_filter=AudioEffectLowPassFilter.new()
		space_filter.cutoff_hz=19500
		AudioServer.add_bus_effect(world,space_filter)
		var comp=AudioEffectCompressor.new()
		# Let the initial contact through and recover before the next strike.
		comp.threshold=-10.
		comp.ratio=2.15
		comp.attack_us=10000.
		comp.release_ms=105.
		AudioServer.add_bus_effect(world,comp)
	else:
		space_filter=AudioServer.get_bus_effect(world,0)
	if AudioServer.get_bus_effect_count(hall)==0:
		var verb=AudioEffectReverb.new()
		verb.room_size=.38
		verb.predelay_msec=18.
		verb.predelay_feedback=.09
		verb.damping=.67
		verb.wet=.2
		verb.dry=.97
		AudioServer.add_bus_effect(hall,verb)
	if AudioServer.get_bus_effect_count(0)==0:
		var guard=AudioEffectHardLimiter.new()
		guard.ceiling_db=-1.8
		guard.release=.16
		AudioServer.add_bus_effect(0,guard)

var gamma_voice:AudioStreamPlayer
# The camera can travel a kilometre during a shot. These stereo mixes follow
# the scene clock, independent of the 3D attenuation and combat voice pool.
const FILMS={
	"arrive":preload("res://audio/scene_arrive.res"),
	"rise":preload("res://audio/scene_rise.res"),
	"warning":preload("res://audio/scene_warning.res"),
	"impact":preload("res://audio/scene_impact.res"),
	"lost":preload("res://audio/scene_lost.res"),
	"end":preload("res://audio/scene_end.res")
}
var film_player:=AudioStreamPlayer.new()
var film_name:=""
var film_sync:=0.

func _film(b,paused:bool,dt:float):
	var key:String=b.scene if b and b.on else ""
	if key=="impact" and b.expired:key="lost"
	if key!=film_name:
		film_player.stop()
		film_name=key
		film_player.stream=FILMS.get(key)
		if film_player.stream:
			film_player.play(b.time)
			film_sync=.35
	if film_name=="":return
	if paused!=film_player.stream_paused:film_player.stream_paused=paused
	if paused:return
	duck=maxf(duck,.96)
	film_sync-=dt
	if film_sync<=0. and b.time<film_player.stream.get_length()-.1:
		var position:=film_player.get_playback_position()+AudioServer.get_time_since_last_mix()
		if !film_player.playing or absf(position-b.time)>.115:
			film_player.play(b.time)
		film_sync=.24
var gamma_key:=""
var gamma_duration:=0.
var gamma_age:=0.
var gamma_level:=0. # decibels
const GAMMA_VOICES={
	"roar":preload("res://assets/gamma/roar.mp3"),
	"smash":preload("res://assets/gamma/smash.mp3")
}

# A dedicated channel keeps crowd voices from stealing the line mid-word.
func hulk_line(key:String,duration:float,pitch:=1.,louder:=0.):
	gamma_key=key
	gamma_age=0.
	gamma_duration=duration
	gamma_voice.stop()
	gamma_voice.stream=GAMMA_VOICES[key]
	gamma_voice.pitch_scale=pitch
	gamma_level=(-6.5 if key=="smash" else -11.5)+louder
	gamma_voice.volume_db=gamma_level
	gamma_voice.bus="Chaos roar" if louder>0. else "Chaos world"
	gamma_voice.play()

func stop_hulk():
	gamma_key=""
	gamma_age=0.
	if gamma_voice:
		gamma_voice.stop()
		gamma_voice.stream_paused=false

func _ready():
	# A dedicated generator prevents audio variants from changing simulation outcomes.
	rng.seed=512497
	_route()
	film_player.bus="Chaos roar"
	add_child(film_player)
	for key in BANK:
		var group=[]
		for i in BANK[key]:
			group.append(load("res://audio/%s_%d.wav"%[key,i]))
		samples[key]=group
	for key in ["siphon","surge","lance","ruin"]:
		samples[key]=[load("res://audio/doom_"+key+".res")]
	samples.awaken=samples.surge
	for i in 5:
		var p=AudioStreamPlayer.new()
		p.bus="Chaos UI"
		add_child(p)
		menus.append(p)
	for i in POOL:
		var p=AudioStreamPlayer3D.new()
		p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.attenuation_filter_cutoff_hz=10400.
		p.attenuation_filter_db=-10.
		p.panning_strength=.87
		p.max_db=0.
		p.bus="Chaos world"
		add_child(p)
		voices.append({node=p,key="",start=-100.,priority=0.,level=0.,radius=1.,range_gain=0.})
	var crumble:AudioStreamWAV=load("res://audio/crumbling.wav")
	crumble.loop_mode=AudioStreamWAV.LOOP_FORWARD
	crumble.loop_begin=0
	crumble.loop_end=roundi(crumble.get_length()*crumble.mix_rate)
	for i in FALL_VOICES:
		var p:=AudioStreamPlayer3D.new()
		p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength=.87
		p.bus="Chaos world"
		p.stream=crumble
		add_child(p)
		_fall_idle.append(p)
	for key in BEDS:
		var stream:AudioStreamWAV=load("res://audio/"+key+".wav")
		var frames=roundi(stream.get_length()*stream.mix_rate)
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=frames
		var p=AudioStreamPlayer.new()
		p.bus="Chaos score" if key=="score" else "Chaos rain" if key in ["rain","pour"] else ("Chaos city" if key in ["street","night","shore","room","wind"] else "Chaos world")
		p.stream=stream
		p.volume_db=OFF
		add_child(p)
		beds[key]=p
		gains[key]=0.
	var theme:AudioStreamMP3=preload("res://assets/gamma/battle.mp3")
	theme.loop=true
	theme.loop_offset=DROP
	var battle:=AudioStreamPlayer.new()
	battle.stream=theme
	battle.bus="Chaos score"
	battle.volume_db=OFF
	add_child(battle)
	beds["battle"]=battle
	gains["battle"]=0.
	gamma_voice=AudioStreamPlayer.new()
	gamma_voice.bus="Chaos world"
	add_child(gamma_voice)
	_faders()

func _exit_tree():
	stop_all()

func stop_all():
	film_player.stop()
	film_name=""
	stop_hulk()
	for p in _fall_active.values():
		p.stop()
		_fall_idle.append(p)
	_fall_active.clear()
	for v in voices:
		v.node.stop()
		v.node.stream=null
	for player in menus+beds.values():
		player.stop()
		player.stream=null

func _take(key):
	var choices=samples[key]
	if choices.size()==1:return choices[0]
	var pick=rng.randi_range(0,choices.size()-1)
	if pick==last_take.get(key,-1):pick=(pick+1)%choices.size()
	last_take[key]=pick
	return choices[pick]

func _db(value:float)->float:
	return maxf(OFF,linear_to_db(maxf(.00001,value)))

func _fader(label,value):
	var idx=buses[label]
	var mute=value<.005
	if AudioServer.is_bus_mute(idx)!=mute:AudioServer.set_bus_mute(idx,mute)
	var target=_db(value)
	if absf(AudioServer.get_bus_volume_db(idx)-target)>.04:AudioServer.set_bus_volume_db(idx,target)

func _faders():
	_fader("Chaos UI",volume)
	_fader("Chaos world",volume*(1.-.89*quiet))
	_fader("Chaos roar",volume*(1.-.89*quiet))
	_fader("Chaos city",ambient*(1.-.84*quiet)*(1.-.53*duck))
	_fader("Chaos score",music*(1.-.41*duck))

func ui(key:String,gain:float=1.,pitch:float=1.):
	if volume<.005 or clock<due.get(key,0.):return
	due[key]=clock+GAPS.get(key,.065)
	var p=menus[_menu_index]
	_menu_index=(_menu_index+1)%menus.size()
	p.stop()
	p.stream=_take(key)
	p.volume_db=_db(.39*gain)
	p.pitch_scale=pitch*rng.randf_range(.985,1.015)
	p.play()

func _gain(distance:float,radius:float)->float:
	# Smooth falloff from the close camera to the edge of the audible district.
	return (1.-smoothstep(radius*6.,radius*10.,distance))/sqrt(1.+pow(distance/radius,2.))

## A boss's own sounds. They carry across the arena, skip the compressor, hold the music down, and never
## share a voice limit with the same sample in the hero's hands.
func foe(key:String,at:Vector3,gain:float=1.,pitch:float=1.):cue(key,at,gain,pitch,true)

func cue(key:String,at:Vector3,gain:float=1.,pitch:float=1.,boss:=false):
	var street=key in DISTRICT
	var tag="boss "+key if boss else key
	if gain<=0. or (ambient if street else volume)<.005 or clock<due.get(tag,0.):return
	var g=get_parent()
	if g.page!="play":return
	var heavy=key in HEAVY
	var light=key in LIGHT
	var radius=35. if heavy else (17. if street else (9. if light else 14.))
	if key=="passerby":radius=3.8
	if boss:radius=90.
	var attenuation=_gain(g.camera.global_position.distance_to(at),radius)
	if attenuation<.022:return
	var weight=5. if boss else 3. if heavy else (1. if light or street else 2.)
	var best=null
	var oldest=null
	var count=0
	var least=1000.
	# Prefer an idle voice. During a burst retire a distant tail before a nearby attack.
	for v in voices:
		if !v.node.playing and clock-v.start>.035:
			best=v
			least=-1.
			continue
		if v.key==tag:
			count+=1
			if oldest==null or v.start<oldest.start:oldest=v
		if least<0.:continue
		var score=v.priority*v.range_gain/(.18+clock-v.start)
		if score<least:
			least=score
			best=v
	if count>=CAP.get(key,3):best=oldest
	elif least>weight*attenuation*4.:return
	if best==null:return
	due[tag]=clock+minf(GAPS.get(key,.046),.2 if boss else 99.)
	var p=best.node
	p.stop()
	var source=key
	if key=="passerby":source="indoor" if indoor>.37 else "step"
	p.stream=_take(source)
	p.bus="Chaos roar" if boss else "Chaos city" if street else ("Chaos interior" if indoor>.36 else "Chaos world")
	p.max_db=6. if boss else 0.
	p.global_position=at
	p.pitch_scale=clampf(pitch*rng.randf_range(.961,1.04),.55,1.7)
	best.key=tag
	best.level=gain*(1.75*FOE.get(key,1.) if boss else LEVEL.get(key,1.)*.84)
	best.radius=radius
	best.start=clock
	best.priority=weight
	best.range_gain=attenuation
	p.volume_db=_db(best.level*attenuation)
	p.play()
	if boss:duck=maxf(duck,minf(1.35,gain*attenuation*1.5))
	elif heavy:duck=maxf(duck,minf(1.,gain*attenuation*1.45))
	elif key=="punch" or key=="grapple":duck=maxf(duck,.44*gain*attenuation)

func _bed(key:String,target:float,pitch:float,dt:float,rate:float=4.):
	var p=beds[key]
	var level=lerpf(gains[key],target,1.-exp(-rate*dt))
	gains[key]=level
	if level<.0005 and target<.0005:
		if p.playing:p.stop()
		return
	p.volume_db=_db(level)
	p.pitch_scale=lerpf(p.pitch_scale,pitch,1.-exp(-6.*dt))
	if !p.playing:
		p.pitch_scale=pitch
		p.play(DROP-LEAD if key=="battle" else 0.)

## Follow the same clock as the falling slabs. The city may retain the last
## wall below the street after the stones have settled, or rewind a fall early.
func _crumbling(g,paused:bool,pace:float):
	var falling:Array=g.city._falling
	if falling.is_empty() and _fall_active.is_empty():return
	for building in _fall_active.keys():
		var player:AudioStreamPlayer3D=_fall_active[building]
		if !falling.has(building) or !building.rubble or building.sink>=building.rubble.finish:
			player.stop()
			_fall_idle.append(player)
			_fall_active.erase(building)
		else:
			player.stream_paused=paused
	if paused:return
	for building in falling:
		if !building.rubble or building.sink>=building.rubble.finish:continue
		var player:AudioStreamPlayer3D=_fall_active.get(building)
		if !player and _fall_idle.is_empty():continue
		var at:Vector3=building.rubble.position+Vector3.UP*3.
		var distance:float=g.camera.global_position.distance_to(at)
		var gain:=_gain(distance,35.)
		if !player and gain<.022:continue
		var progress:float=building.sink/building.rubble.finish
		var settling:=smoothstep(.52,1.,progress)
		var level:=smoothstep(0.,.12,building.sink)*(1.-smoothstep(.64,1.,progress))
		if !player:
			player=_fall_idle.pop_back()
			_fall_active[building]=player
			player.stream_paused=false
			player.global_position=at
			player.bus="Chaos interior" if indoor>.36 else "Chaos world"
			duck=maxf(duck,minf(1.,gain))
		player.pitch_scale=lerpf(1.04,.32,settling)*maxf(.18,pace)
		player.volume_db=_db(.92*gain*level)
		if !player.playing:player.play()

# Only the sustained part of a field loops. Every release, pause or hero swap fades it out.
func _sue_layers(g,air:float,dt:float):
	var sue=g.sue
	var live:bool=g.invisible and g.page=="play" and !g.Loading.up and g.life>0.
	var charge:float=clampf(sue.windup*.5,0.,1.)
	var focus:=0.
	var shield:=0.
	if live:
		if sue.windup>=0.:focus=.14+.23*charge
		elif g.magic.grab or !sue.orbit.is_empty():focus=.14
		if sue.lifting():shield=.26
		elif sue.active("deflect") or sue.active("lock"):shield=.13
	_bed("sue_focus",focus,.88+charge*.58,dt,17.)
	_bed("sue_field",shield,.87 if sue.lifting() else 1.14,dt,9.)
	_bed("sue_glide",.042+.103*air if live and g.flying else 0.,.74+.43*air,dt,8.)
	_bed("sue_cloak",.115*sue.cloak if live else 0.,.95,dt,12.)

func tick(g,dt:float,pace:=1.):
	clock+=dt
	_elapsed+=dt
	if _elapsed<.012:return
	dt=_elapsed
	_elapsed=0.
	var paused=g.page!="play"
	var m=g.magic
	var here=m.host.position if m.host else g.body.position
	var speed=g.body.velocity.length() if !m.host else 0.
	var blend=1.-exp(-dt*6.)
	indoor=lerpf(indoor,clampf(g.room_lamp.light_energy/1.5,0.,1.),blend)
	quiet=lerpf(quiet,1. if paused else (.58 if g.wheel else 0.),blend)
	duck=move_toward(duck,0.,dt*1.65)
	_film(g.wanted.doom,paused,dt)
	var sunk=1. if g.sea.lens_under else 0.
	# A gentler possession filter keeps the snap of a nearby hand strike audible.
	space_filter.cutoff_hz=lerpf(19500.,1550.,maxf(maxf(quiet,.9*sunk),.39 if m.host else (.66 if m.warp>0 else 0.)))
	_faders()
	_crumbling(g,paused,pace)
	for v in voices:
		if !v.node.playing:continue
		var d=v.node.global_position.distance_to(g.camera.global_position)
		v.range_gain=_gain(d,v.radius)
		v.node.volume_db=_db(v.level*v.range_gain)
	var street_level=(1.-.85*smoothstep(7.,133.,here.y))*(1.-.86*indoor)
	var night=1.-smoothstep(5.,7.,g.lighting.hour)+smoothstep(17.5,20.,g.lighting.hour)
	var shore=g.city.inland(here.x,here.z)
	street_level*=smoothstep(-90.,0.,shore)
	var active=0. if paused else 1.
	var air=smoothstep(2.,52.,speed) if g.flying else smoothstep(10.,41.,speed)*.52
	var power=clampf(m.charge,0.,1.)
	var shield=maxf(.24 if m.guardian else 0.,.3 if m.awake>0 else 0.)
	var gravity=.36 if m.vortex>0. else (.21 if m.warp>0. or m.host else (.16 if m.storm>0. else 0.))
	if m.vortex>0.:gravity*=_gain(here.distance_to(m.hole),31.)
	if m.grab and !g.invisible:gravity=maxf(gravity,.14+.07*power)
	var boost=g.flying and speed>32. and !paused
	if boost and !windup:cue("sue_boost" if g.invisible else "whoosh",here,.76,.8)
	if speed<22. or !g.flying or paused:windup=false
	elif boost:windup=true
	var weak=g.combat and g.life<26. and !paused
	if weak and !_last_health:cue("sue_weak" if g.invisible else "pulse",here,.55,.63)
	_last_health=weak
	_bed("street",street_level*(.31-.22*night),1.,dt)
	_bed("night",night*street_level*.31,1.,dt)
	_bed("room",indoor*.32,1.,dt)
	_bed("shore",active*g.sea.skim*.4,.75,dt)
	_bed("wind",active*(.019+.093*smoothstep(3.,107.,here.y)+air*.61)*(1.-.83*indoor),.73+.47*air,dt,6.)
	var falling=(1.-.75*sunk)*(1.-.45*smoothstep(12.,140.,here.y))*(1.-.42*indoor)
	rain_filter.cutoff_hz=lerpf(19500.,850.,maxf(sunk,sqrt(indoor)))
	_bed("rain",falling*1.25*smoothstep(0.,.6,g.sky_works.rain),1.,dt,1.5)
	_bed("pour",falling*1.2*smoothstep(.62,1.,g.sky_works.rain),1.,dt,1.5)
	# Keep the old coil for telekinesis. The charged shot ramps with its actual progress.
	var charging_shot:bool=m.charging and m.cast==1 and !g.invisible and !paused
	_bed("wanda_charge",(.26+.52*power)*m.SHOT_WINDUP_GAIN if charging_shot else 0.,.74+.61*power,dt,13. if charging_shot else 44.)
	_bed("coil",active*(.18+.49*power) if m.charging and m.cast!=1 and !g.invisible else 0.,.65+.82*power,dt,12.)
	_sue_layers(g,air,dt)
	_bed("aura",active*maxf(shield,.17 if m.field>0. else 0.),.8 if m.guardian else 1.13,dt)
	_bed("gravity",active*gravity,.82 if m.host else 1.,dt,4.)
	# The two music beds are mutually exclusive. Narration and screams
	# ride the effects fader and leave the score down another 4 dB.
	var boss=g.wanted.boss
	if gamma_key!="":
		gamma_voice.stream_paused=paused
		if !paused:
			gamma_age+=dt
			var remain:=gamma_duration-gamma_age
			if remain<=0. or !boss.on:stop_hulk()
			else:
				gamma_voice.volume_db=gamma_level+_db(smoothstep(0.,.23,remain))
	var battle_on:bool=boss.music() and !g.Loading.up
	# The title theme belongs to the title screen and the pages opened from it, never to a running game.
	var score:=.76 if g.title_stage and paused and !g.Loading.up else 0.
	_bed("score",score,1.,dt,1.65 if score>0. else 6.)
	var level:=.45 if battle_on else 0.
	if paused:level*=.28
	elif gamma_key!="":level*=.63 if gamma_level<-4. else .36
	_bed("battle",level,1.,dt,3.3 if battle_on else 6.)
