@tool
extends Node
## Brushed metal for everything under this node's parent. In the editor: add this node, press Apply.
## In the game: apply() and surroundings() can be called without the node.
const LOOK:=preload("res://shaders/brushed_metal.gdshader")
@export var probe_size:=Vector3(40.,40.,40.)
@export var live:=false ## The probe redraws its surroundings every frame. Slow in a big scene.
@export_tool_button("Apply") var press:=func():
	var host:=get_parent() as Node3D
	if !host:return
	apply(host)
	surroundings(host,probe_size,live)

static func metal(tint:Color)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=LOOK
	mat.set_shader_parameter("tint",tint)
	return mat

## Every metallic surface under root turns to brushed metal of its own colour. Returns how many did.
static func apply(root:Node)->int:
	var made:={}
	var count:=0
	for part:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if !part.mesh:continue
		for i in part.mesh.get_surface_count():
			var old:=part.get_active_material(i) as BaseMaterial3D
			if !old or old.metallic<.5:continue
			if !made.has(old):
				var c:=old.albedo_color
				c.v=clampf(c.v*1.3,.42,.95) # bare metal is brighter than paint, and a dark one would mirror nothing
				c.s*=.55 if c.h>.4 else 1. # steel takes its blue from the sky
				made[old]=metal(c)
			part.set_surface_override_material(i,made[old])
			count+=1
	return count

## Makes sure there is a sky to mirror, and puts a probe around host's place for what stands near it.
static func surroundings(host:Node3D,size:Vector3,always:=false)->ReflectionProbe:
	var top:Node=host.get_tree().edited_scene_root if Engine.is_editor_hint() else host.get_tree().root
	if top.find_children("*","WorldEnvironment",true,false).is_empty(): # a scene's own sky is left alone
		var env:=Environment.new()
		env.background_mode=Environment.BG_SKY
		env.sky=Sky.new()
		env.sky.sky_material=ProceduralSkyMaterial.new()
		env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		var world:=WorldEnvironment.new()
		world.name="WorldEnvironment"
		world.environment=env
		top.add_child(world)
		if Engine.is_editor_hint():world.owner=top
	var probe:=host.get_node_or_null("MetalProbe") as ReflectionProbe
	if !probe:
		probe=ReflectionProbe.new()
		probe.name="MetalProbe"
		host.add_child(probe)
		if Engine.is_editor_hint():probe.owner=top
	probe.size=size
	probe.box_projection=true
	probe.update_mode=ReflectionProbe.UPDATE_ALWAYS if always else ReflectionProbe.UPDATE_ONCE
	return probe
