extends RefCounted
## Count all catch-up ticks in one display interval. The unaccounted time
## includes the renderer, engine physics, input and OS waits, not just GPU.
const LIMIT_US:=250000
const LOG_PATH:="user://stalls.log"
const KEEP:=32
var previous:=0
var logged:=0
var steps:=0
var strain:=1 # updates behind the last picture: above 1 the machine is falling behind
var cpu:=0
var spell:=0
var crowd:=0
var city:=0
var draw:=0
var event:=""
var event_us:=0
var position:=Vector3.ZERO
var last_line:=""

func reset():
	previous=0
	strain=1
	event=""
	_clear()

func mark(action:String,where:Vector3):
	event=action
	event_us=Time.get_ticks_usec()
	position=where

func tick(start:int,a:int,b:int,c:int,d:int,e:int,finish:int):
	steps+=1
	cpu+=finish-start
	spell+=b-a
	crowd+=d-c
	city+=e-d
	draw+=finish-e

func _clear():
	steps=0
	cpu=0
	spell=0
	crowd=0
	city=0
	draw=0

func present(g,now:int):
	var gap:=now-previous
	if previous and gap>=LIMIT_US and (gap>=1000000 or !logged or now-logged>1500000):
		logged=now
		var since:=now-event_us
		var phase:="charging" if g.magic.charging else "play"
		if !event.is_empty() and since<=gap+4000000:
			phase+=" %s+%dms at %s"%[event,since/1000,position.round()]
		last_line="%s v%s quality=%d %s | frame=%dms steps=%d script=%dms magic=%dms population=%dms city=%dms draw_setup=%dms other=%dms | shots=%d queued=%d falling=%d debris=%d loose=%d"%[
			Time.get_datetime_string_from_system(),ProjectSettings.get_setting("application/config/version"),g.quality,phase,
			gap/1000,steps,cpu/1000,spell/1000,crowd/1000,city/1000,draw/1000,maxi(0,gap-cpu)/1000,
			g.magic.missiles.size(),g.city._queue.size(),g.city._falling.size(),g.city._scattered.size(),g.city.kit.loose.size()]
		if !g.testing:save(LOG_PATH)
	strain=maxi(1,steps)
	_clear()
	previous=now

func save(path:String):
	# No file traffic on normal frames. Keep recent events between runs.
	var lines:=PackedStringArray()
	if FileAccess.file_exists(path):
		var previous_file:=FileAccess.open(path,FileAccess.READ)
		if previous_file:
			if previous_file.get_length()<32768:
				lines=previous_file.get_as_text().split("\n",false)
			previous_file.close()
	if lines.size()>=KEEP:lines=lines.slice(1-KEEP)
	lines.append(last_line)
	var log_file:=FileAccess.open(path,FileAccess.WRITE)
	if log_file:
		log_file.store_line("\n".join(lines))
		log_file.close()
