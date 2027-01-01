extends CanvasLayer
## The curtain between the menu and a mode: a portrait of Wanda, Doom or the Hulk. It hangs on the window's root, so it
## stays up while the city is rebuilt behind it. It lifts once everything the mode will show has been drawn once.
const Stage:=preload("res://loading_stage.gd")
const Warm:=preload("res://warm.gd")
const IVORY:=Color("fff1d5")
const GOLD:=Color("e5b081")
const RED:=Color("e8202c")
const LEAST:=1.5 # seconds of the portrait, at the least
const MOST:=20.  # fallback for a renderer that stops presenting or never settles
const STALL:=.25 # what one long frame counts for, so a freeze cannot use up the time by itself
const CALM:=12   # consecutive frames without a new pipeline
static var up:=false
static var portraits:=[]
var icy:=false
var card:=ColorRect.new()
var words:=Control.new()
var face:Font
var full:=0.
var goal:=.1

static func travel(g,go:Callable):
	if up:return
	up=true
	var curtain=new()
	curtain.face=g.ui.title_face
	g.get_tree().root.add_child(curtain)
	curtain._run(go,g.wanda_skin,g.sue_skin,g.quality,g.invisible)

func _ready():
	layer=50
	card.color=Color.BLACK
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.modulate.a=0.
	card.add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.draw.connect(_draw_words)

func _exit_tree():
	up=false

func _process(dt):
	full=move_toward(full,goal,minf(dt,.05)*1.4)
	words.queue_redraw()

func _run(go:Callable,wanda:int,sue:int,quality:int,hers:bool):
	var tree:=get_tree()
	await create_tween().tween_property(card,"modulate:a",1.,.3).finished
	# the closed curtain has to reach the screen before the work holds up the next frame
	for i in 3:await tree.process_frame
	var dice:=RandomNumberGenerator.new() # the game's own dice stay as they were
	dice.randomize()
	var stage:=Stage.new()
	card.add_child(stage)
	card.move_child(stage,0)
	var portrait="sue" # her game has her own; Wanda's takes turns with the two she fights
	if !hers:
		if portraits.is_empty():portraits=["wanda","doom","hulk"]
		portrait=portraits.pop_at(dice.randi_range(0,portraits.size()-1))
	icy=hers
	stage.show_one(portrait,sue if icy else wanda,quality)
	stage.modulate.a=0.
	goal=.2
	for i in 2:await tree.process_frame
	await create_tween().tween_property(stage,"modulate:a",1.,.4).finished
	go.call()
	var warm=null
	var waited:=0.
	var calm:=0
	var before:=-1
	var stalled:=0.
	var completed:=-1
	while true:
		await tree.process_frame
		var elapsed:=minf(get_process_delta_time(),STALL)
		waited+=elapsed
		stalled+=elapsed
		if stalled>=MOST:
			push_warning("Graphics warm-up timed out waiting for the renderer.")
			break
		var g=tree.current_scene
		if g==null or !g.is_node_ready() or !g.ready_for_input:continue
		if warm==null:warm=Warm.new(g)
		if warm.queue_step():
			if completed!=warm.done:
				completed=warm.done
				stalled=0.
			goal=.2+.7*warm.share()
			continue
		var now:=_shaders()
		calm=calm+1 if now==before else 0
		before=now
		if calm>=CALM:goal=1.
		if calm>=CALM and full>=1. and waited>=LEAST:break
	if warm:warm.end()
	await create_tween().tween_property(card,"modulate:a",0.,.5).finished
	queue_free()

## How many shaders the driver has built so far.
static func _shaders()->int:
	var n:=0
	for kind in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:n+=RenderingServer.get_rendering_info(kind)
	return n

func _draw_words():
	var size:=words.size
	var k:=minf(size.x/1920.,size.y/1080.)
	# a shade in the corner keeps the words clear of the picture
	var a:=Color(0.,0.,0.,0.)
	var b:=Color(0.,0.,0.,.82)
	words.draw_polygon(PackedVector2Array([Vector2(size.x*.45,size.y),Vector2(size.x*.62,size.y*.68),Vector2(size.x,size.y*.6),size]),PackedColorArray([a,a,a,b]))
	words.draw_set_transform(size-Vector2(620.,150.)*k,0.,Vector2.ONE*k)
	words.draw_string(face,Vector2(2.,3.),"Loading...",HORIZONTAL_ALIGNMENT_LEFT,-1,64,Color(0.,0.,0.,.6))
	words.draw_string(face,Vector2.ZERO,"Loading...",HORIZONTAL_ALIGNMENT_LEFT,-1,64,Color("eef9ff") if icy else IVORY)
	var trim:=Color("8fdcff") if icy else GOLD
	words.draw_rect(Rect2(0.,30.,500.,8.),Color(0.,0.,0.,.55))
	words.draw_rect(Rect2(0.,30.,500.*full,8.),Color("29beff") if icy else RED)
	words.draw_rect(Rect2(0.,30.,500.*full,2.),Color(.8,.96,1.,.7) if icy else Color(1.,.55,.5,.7))
	words.draw_rect(Rect2(-4.,26.,508.,16.),Color(trim,.6),false,1.5)
	for x in [-4.,504.]:words.draw_colored_polygon(PackedVector2Array([Vector2(x,26.),Vector2(x+8.,34.),Vector2(x,42.),Vector2(x-8.,34.)]),trim)
