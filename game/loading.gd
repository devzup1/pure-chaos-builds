extends CanvasLayer
## The curtain between the menu and a mode. It hangs on the window's root, so it stays up while
## the city is rebuilt behind it, and it lifts once the picture runs smoothly.
const IVORY:=Color("fff1d5")
const GOLD:=Color("e5b081")
const LEAST:=.9 # seconds down, enough to read the card
const MOST:=6.
static var up:=false
var card:=Control.new()
var title:=""
var face:Font
var small:Font
var full:=0.
var goal:=.3

static func travel(g,name_:String,go:Callable):
	if up:return
	up=true
	var curtain=new()
	curtain.title=name_
	curtain.face=g.ui.title_face
	curtain.small=g.ui.chapter
	g.get_tree().root.add_child(curtain)
	curtain._run(go)

func _ready():
	layer=50
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.modulate.a=0.
	card.draw.connect(_draw_card)

func _exit_tree():
	up=false

func _process(dt):
	full=move_toward(full,goal,dt*1.4)
	card.queue_redraw()

func _run(go:Callable):
	var tree:=get_tree()
	await create_tween().tween_property(card,"modulate:a",1.,.3).finished
	goal=.7
	# the closed curtain has to reach the screen before the work holds up the next frame
	for i in 3:await tree.process_frame
	go.call()
	var waited:=0.
	var smooth:=0
	while waited<MOST and (full<1. or waited<LEAST):
		await tree.process_frame
		var dt:=get_process_delta_time()
		waited+=dt
		var ready_:bool=tree.current_scene!=null and tree.current_scene.ready_for_input
		smooth=smooth+1 if ready_ and dt<.05 else 0
		if smooth>=8:goal=1.
	await create_tween().tween_property(card,"modulate:a",0.,.5).finished
	queue_free()

func _draw_card():
	var size:=card.size
	card.draw_rect(Rect2(Vector2.ZERO,size),Color("08050c"))
	var k:=minf(size.x/1920.,size.y/1080.)
	card.draw_set_transform(size*.5,0.,Vector2.ONE*k)
	_center(face,title,-8.,92,IVORY)
	_center(small,"LOADING",122.,22,GOLD)
	card.draw_line(Vector2(-210,62),Vector2(210,62),Color(GOLD,.28),2.)
	card.draw_line(Vector2(-210,62),Vector2(-210+420.*full,62),Color("fd5051"),3.)
	var tip:=Vector2(-210+420.*full,62)
	card.draw_colored_polygon(PackedVector2Array([tip+Vector2.UP*7,tip+Vector2.RIGHT*7,tip+Vector2.DOWN*7,tip+Vector2.LEFT*7]),GOLD)

func _center(font:Font,text:String,y:float,px:int,tint:Color):
	card.draw_string(font,Vector2(-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
