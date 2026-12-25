class_name MissionMarkers
extends Node3D
## Simple placeholder beacon markers for mission starts and active goals in the world.
## Proper props and people come later from Claude's agents.

const FADES_AT: Vector2 = Vector2(22.0, 60.0) ## m from the eye: nothing left of it, and all of it

var _goal_marker: Node3D
var _goal_mesh: MeshInstance3D
var _goal_radius: float = 0.0
var _start_markers: Dictionary[StringName, Node3D] = {}


func setup(defs: Array[MissionDef]) -> void:
	clear()
	for def: MissionDef in defs:
		if def == null or def.id == &"":
			continue
		var color: Color = Color(0.28, 0.85, 0.42, 0.72) if def.kind == "farm_delivery" else Color(0.98, 0.72, 0.20, 0.72)
		var marker: Node3D = _build_beacon(def.display_name, color, def.start_radius)
		marker.name = "Start_%s" % String(def.id)
		marker.position = def.start_position
		add_child(marker)
		_start_markers[def.id] = marker

	_goal_radius = 14.0
	_goal_marker = _build_beacon("GOAL", Color(0.25, 0.78, 1.0, 0.78), _goal_radius)
	_goal_marker.name = "ActiveGoal"
	_goal_marker.visible = false
	_goal_mesh = _goal_marker.get_node_or_null("BeaconMesh") as MeshInstance3D
	add_child(_goal_marker)


func set_active_goal(def: MissionDef) -> void:
	if _goal_marker == null:
		return
	if def == null:
		_goal_marker.visible = false
		return
	_goal_marker.position = def.goal_position
	_goal_radius = maxf(def.goal_radius, 1.0)
	if _goal_mesh != null and _goal_mesh.mesh is CylinderMesh:
		var cyl := _goal_mesh.mesh as CylinderMesh
		var visual_radius: float = clampf(_goal_radius * 0.22, 0.6, 12.0)
		cyl.top_radius = visual_radius
		cyl.bottom_radius = visual_radius
	_goal_marker.visible = true


func active_goal_radius() -> float:
	return _goal_radius


func active_goal_mesh_radius() -> float:
	if _goal_mesh != null and _goal_mesh.mesh is CylinderMesh:
		return (_goal_mesh.mesh as CylinderMesh).top_radius
	return 0.0


func marker_count() -> int:
	return _start_markers.size()


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_start_markers.clear()
	_goal_marker = null


func _build_beacon(label_text: String, color: Color, radius: float) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Seen from afar, gone before one is inside it.
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = FADES_AT.x
	mat.distance_fade_max_distance = FADES_AT.y

	var cyl := CylinderMesh.new()
	cyl.top_radius = clampf(radius * 0.22, 0.6, 12.0)
	cyl.bottom_radius = cyl.top_radius
	cyl.height = 18.0
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BeaconMesh"
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, 9.0, 0.0)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh_inst)

	var tag := Label3D.new()
	tag.text = label_text
	tag.visibility_range_begin = FADES_AT.x
	tag.position = Vector3(0.0, 20.5, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 44
	tag.pixel_size = 0.012
	tag.modulate = Color(1.0, 1.0, 1.0)
	tag.outline_size = 10
	tag.outline_modulate = Color(0.05, 0.06, 0.08, 0.92)
	root.add_child(tag)
	return root
