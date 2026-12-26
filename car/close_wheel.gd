extends RefCounted
## Local Z points out of the wheel. Reuse one mesh per vehicle for all four hubs.
const RANGE := 22.0
static var _cache := {}

static func fit(wheel: MeshInstance3D, pickup: bool) -> void:
	if not _cache.has(pickup):
		_cache[pickup] = _build(pickup)
	var detail := MeshInstance3D.new()
	detail.name = "AlloyAndTyre"
	detail.mesh = _cache[pickup]
	detail.rotation.y = signf(wheel.position.x)*PI*.5
	wheel.visibility_range_begin = RANGE
	detail.visibility_range_end = RANGE
	wheel.add_child(detail)


static func _build(pickup: bool) -> ArrayMesh:
	var radius := .40 if pickup else .34
	var width := .14 if pickup else .115
	var lip := .248 if pickup else .245
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rubber := StandardMaterial3D.new()
	rubber.vertex_color_use_as_albedo = true
	rubber.roughness = .74
	rubber.metallic_specular = .22
	tool.set_material(rubber)
	# Section from outer bead, over the shoulders, to the inner bead.
	var section: Array[Vector3] = [Vector3(lip-.006,width-.009,.019),
		Vector3(lip+.006,width+.004,.029),Vector3(lip+.01,width+.002,.016),
		Vector3(lip+.013,width+.004,.025),Vector3((lip+radius)*.5,width+.008,.031),
		Vector3(radius-.036,width+.004,.025),Vector3(radius-.018,width,.021),
		Vector3(radius-.006,width-.012,.024),Vector3(radius,width-.03,.021)]
	for band in [0.46,0.0,-0.46]:
		var z := width*float(band)
		section.append_array([Vector3(radius,z+.006,.022),Vector3(radius-.007,z+.003,.006),
			Vector3(radius-.007,z-.003,.006),Vector3(radius,z-.006,.022)])
	section.append_array([Vector3(radius,-width+.03,.022),Vector3(radius-.01,-width+.009,.021),
		Vector3(radius-.029,-width,.019),Vector3(lip,-width,.012)])
	_turn(tool,section,72)
	tool.index()
	var mesh := tool.commit()
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.roughness = .29
	metal.metallic = .78
	tool.set_material(metal)
	_turn(tool,[Vector3(.05,width-.08,.046),Vector3(lip-.021,width-.08,.041),
		Vector3(lip-.016,width-.018,.072),Vector3(lip-.013,width+.002,.23),
		Vector3(lip-.008,width+.008,.66),Vector3(lip,width+.007,.4),
		Vector3(lip+.001,width-.004,.17)],72)
	var count := 6 if pickup else 5
	for k in count:
		for side: float in [-1.0,1.0]:
			_blade(tool,TAU*k/count,side,width,lip,pickup)
	_turn(tool,[Vector3(.042,width+.014,.32),Vector3(.074,width+.014,.16),
		Vector3(.085,width+.008,.077),Vector3(.089,width-.019,.061)],48)
	tool.index()
	tool.commit(mesh)
	return mesh


static func _turn(tool: SurfaceTool, profile: Array[Vector3], steps: int) -> void:
	for j in profile.size()-1:
		var a := profile[j]
		var b := profile[j+1]
		for i in steps:
			for corner: int in [0,3,2,0,1,3]:
				var point := a if corner < 2 else b
				var dir := Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+corner%2)/steps)
				var value := point.z
				tool.set_color(Color(value,value*1.03,value*1.08))
				tool.set_normal((dir*(a.y-b.y)+Vector3.BACK*(b.x-a.x)).normalized())
				tool.add_vertex(dir*point.x+Vector3.BACK*point.y)


static func _blade(tool: SurfaceTool, angle: float, side: float, width: float, lip: float, pickup: bool) -> void:
	var prev := PackedVector3Array()
	var shades := [.07,.33,.49,.16,.045]
	for t: float in [0.0,.24,.66,1.0]:
		var dir := Vector3.RIGHT.rotated(Vector3.BACK,angle+side*(.088+.226*t*t))
		var tangent := Vector3.BACK.cross(dir)
		var centre := dir*lerpf(.072,lip-.009,t)+Vector3.BACK*(width+.007+.008*sin(PI*t)-.006*t)
		var w := lerpf(.013,.021 if pickup else .013,t)
		var row := PackedVector3Array()
		for offset: Vector2 in [Vector2(-1,-.027),Vector2(-1,-.005),Vector2(-.65,0),Vector2(.42,.001),Vector2(1,-.006),Vector2(1,-.027)]:
			row.append(centre+tangent*w*offset.x+Vector3.BACK*offset.y)
		if not prev.is_empty():
			for k in 5:
				var v: float = shades[k]
				tool.set_color(Color(v,v*1.04,v*1.09))
				tool.set_normal((row[k]-prev[k]).cross(prev[k+1]-prev[k]).normalized())
				for p: Vector3 in [prev[k],prev[k+1],row[k+1],prev[k],row[k+1],row[k]]:
					tool.add_vertex(p)
		prev = row
