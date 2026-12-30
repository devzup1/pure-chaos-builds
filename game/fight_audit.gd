extends Node
## Repeatable release-build test. The real-time run counts displayed frames
## over a fixed number of simulation ticks, with VSync and frame caps off.
var g
var b
var rng:=RandomNumberGenerator.new()
var rows:=PackedFloat32Array()
var prev:=0
var peak:=0
var particles:=0
var measuring:=false
var blur_start:=0
var casts:=0
var ripping:=false
var flying:=false
var records:=[]
func begin(main):
	g=main
	rng.seed=240
	call_deferred("_run")
func _process(_dt):
	var now:=Time.get_ticks_usec()
	if measuring:
		rows.append(float(now-prev)*.001)
		peak=maxi(peak,g.city._scattered.size())
		if b and b.on and !b.wrath.slab.is_empty():
			if b.wrath.slab.has("held"):ripping=true
			else:flying=true
	prev=now
func _report(name_:String):
	measuring=false
	var sum:=0.
	for r in rows:sum+=r
	var n:=rows.size()
	if n==0:return
	rows.sort()
	var slow:=0.
	var low:=maxi(1,n/100)
	for i in low:slow+=rows[n-i-1]
	var line:="FIGHT %s frames=%d mean_fps=%.1f low1=%.1f p95_ms=%.2f p99_ms=%.2f worst_ms=%.2f peak_rubble=%d extra_sparks=%d wall_held=%s wall_thrown=%s blur_frames=%d"%[name_,n,n*1000./sum,low*1000./slow,rows[int(n*.95)],rows[int(n*.99)],rows[-1],peak,particles,ripping,flying,g.shutter.dispatches-blur_start]
	print(line)
	records.append(line)
	peak=0
	rows.clear()
func _wall()->Vector3:
	for s in g.city.buildings:
		if s.lost or s.damaged:continue
		var c:Vector2=s.rect.get_center()
		var half:float=s.rect.size.y*.5
		if half<8. or half>17. or maxf(absf(c.x),absf(c.y))>180.:continue
		var point:=Vector3(c.x,0.,c.y+half+7.)
		point.y=g.city.street_y(point.x,point.z)
		if !g.trace(point+Vector3.UP*2.4,point+Vector3.UP*2.4-Vector3.BACK*5.5) and g.trace(point+Vector3.UP*2.4,point+Vector3.UP*2.4-Vector3.BACK*12.):return point
	return Vector3.ZERO
func _ticks(n:int):
	for i in n:await get_tree().physics_frame
func _run():
	seed(11)
	g.cinematics=false
	await _ticks(48)
	g.new_game(true)
	b=g.wanted.boss
	b.rng.seed=5
	g.body.position=Vector3(0,.1,22)
	await _ticks(60)
	var wall:=_wall()
	g.steady()
	b.on=true;b.scene="";b.life=b.FULL;b.unit.visible=true;b.unit.world_hold=0;b.poise=0.;b.soaked=0.;b.vel=Vector3.ZERO;b.lean=0.;b.grounded=true
	b.unit.position=wall+Vector3.BACK*4.
	b.yaw=PI;b.rig.snap_to("stand");b._go("idle");b.rest=99.;b.last=""
	g.body.position=wall+Vector3(24,7,9)
	g.body.velocity=Vector3.ZERO;g.flying=true;g.yaw=1.33;g.pitch=-.18
	await _ticks(30)
	b.wrath.surge=25.
	blur_start=g.shutter.dispatches
	measuring=true
	var ok:bool=b.wrath.begin("peel")
	for i in 540:
		await get_tree().physics_frame
		if flying and b.wrath.slab.is_empty():
			await _ticks(40)
			break
	_report("wall")
	if !ok or !ripping or !flying:push_error("Wall audit incomplete")
	b.hide()
	ripping=false
	flying=false
	g.new_game(false)
	g.flying=true;g.yaw=0.;g.pitch=-.19;g.body.velocity=Vector3.ZERO
	var origin:=_wall()+Vector3(0,4,-6)
	g.body.position=origin+Vector3(2,3,22)
	await _ticks(60)
	blur_start=g.shutter.dispatches
	measuring=true
	g.magic.activate(9)
	g.magic.activate(12)
	g.magic.activate(11)
	for i in 420:
		var p:=origin+Vector3(6.*sin(i*.023),2.*sin(i*.12),4.)
		for j in 17:
			g.fx.mote(p,Vector3(rng.randfn(0,6),rng.randfn(1,4),rng.randfn(0,6)),rng.randf_range(.18,.42),1.05)
			particles+=1
		if i%24==0:
			g.fx.blast(p,5.5)
			g.city.damage(p-Vector3(0,0,4),5.2,32.,true)
		if i%12==0:
			g.magic.muzzle=g.body.position+Vector3.UP*1.4
			g.magic.shoot(p-Vector3(0.,0.,9.),i%60==0)
		await get_tree().physics_frame
	_report("magic_and_destruction")
	g.audit._picture_mode()
	var up=g.Upscaling.addon()
	var f:=FileAccess.open("user://fight-"+str(g.upscaler)+".txt",FileAccess.WRITE)
	if f:
		f.store_line("%s | %s | Preset %s | %s %s | DLSS %s"%[RenderingServer.get_video_adapter_name(),get_viewport().size,["Performance","Balanced","High","Ultra"][g.quality],g.Upscaling.NAMES[g.Upscaling.usable(g.upscaler)],g.Upscaling.MODES[g.upscale_mode],up.get_dlss_status() if up else "unavailable"])
		for record in records:f.store_line(record)
		f.close()
	print("FIGHT END")
	g.shutdown()

