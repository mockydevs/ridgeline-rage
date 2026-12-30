extends RefCounted
## Local Z points out of the wheel. Reuse one mesh per vehicle for all four hubs.
const RANGE := 22.0
static var _cache := {}
static var _brakes := {}

# Keep five meshes in memory, independent of fleet size. Bake them during
# map setup so approaching traffic never runs the lathe in a driving frame.
enum Style { SPORT, UTILITY, STEER, TWIN, TRAILER }


static func warm() -> void:
	for style in Style.values():
		if not _cache.has(style):
			_cache[style] = _build(style)


static func fit(wheel: MeshInstance3D, kind: StringName, studio := false, traffic := false) -> void:
	if wheel == null or wheel.has_node("AlloyAndTyre"):
		return
	var radius := wheel.position.y
	if radius < .16 or radius > .65:
		return
	var width := wheel.mesh.get_aabb().size.x
	var style := Style.SPORT
	if radius >= .44:
		style = Style.TWIN if width > .45 else (Style.TRAILER if kind.begins_with("trailer") else Style.STEER)
	elif radius > .36 or kind.begins_with("matatu") or kind == &"tuktuk":
		style = Style.UTILITY
	if not _cache.has(style):
		_cache[style] = _build(style)
	var detail := MeshInstance3D.new()
	detail.name = "AlloyAndTyre"
	detail.mesh = _cache[style]
	var sign_x := -1.0 if wheel.position.x < 0 else 1.0
	detail.rotation.y = sign_x * PI * .5
	var r := .52 if style >= Style.STEER else (.40 if style == Style.UTILITY else .34)
	var w := .58 if style == Style.TWIN else (.28 if style != Style.SPORT else .23)
	var tyre_width := minf(width, radius * (.56 if style >= Style.STEER else .70))
	if style == Style.TWIN:
		tyre_width = minf(width, radius * 1.13)
	detail.scale = Vector3(radius/r, radius/r, tyre_width/w)
	var limit := 150.0 if studio else (10.0 if traffic else RANGE)
	wheel.visibility_range_begin = limit
	detail.visibility_range_end = limit
	wheel.add_child(detail)
	if not traffic and style < Style.STEER:
		if not _brakes.has(style):
			_brakes[style] = _caliper(style == Style.UTILITY)
		var brake := MeshInstance3D.new()
		brake.name = "Caliper"
		brake.mesh = _brakes[style]
		brake.visibility_range_end = limit
		brake.transform = wheel.transform * detail.transform
		# Mount to the upright rather than to the spinning wheel.
		wheel.get_parent().add_child(brake)
		wheel.set_meta("caliper",brake)


static func _build(style: int) -> ArrayMesh:
	var pickup := style == Style.UTILITY
	var heavy := style >= Style.STEER
	var radius := .52 if heavy else (.40 if pickup else .34)
	var width := .14 if heavy or pickup else .115
	var lip := .302 if heavy else (.248 if pickup else .245)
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
	var outer := .15 if style == Style.TWIN else 0.0
	_turn(tool, section, 64, Vector3.BACK * outer)
	if outer > 0:
		_turn(tool, section, 48, Vector3.FORWARD * outer)
	# Raised bead and mould lines. Tread sipes cross the shoulders diagonally.
	for r in [lip+.019, radius-.041]:
		_turn(tool, [Vector3(r-.002,width+.005,.015),Vector3(r,width+.009,.044),
			Vector3(r+.002,width+.005,.018)],64,Vector3.BACK*outer)
	var letter_r := (radius+lip)*.5
	var height := minf(.037, (radius-lip)*.21)
	_letters(tool,"RIDGE",letter_r,width+outer+.009, height, PI*.5)
	_letters(tool,"RADIAL",letter_r,width+outer+.009, height*.71, -PI*.5)
	for i in 96:
		var a := TAU*i/96
		if absf(sin(a)) > .72:
			continue
		var normal := Vector3.RIGHT.rotated(Vector3.BACK,a)
		var across := Vector3.BACK.cross(normal)
		var rib := normal*letter_r+Vector3.BACK*(width+outer+.009)
		var delta := normal*height*.30+across*.004
		_quad(tool,rib-delta,rib+delta,rib+delta+across*.002,rib-delta+across*.002,Vector3.BACK,.043)
	for i in 56:
		var radial := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/56)
		var tangent := Vector3.BACK.cross(radial)
		for side: float in [-1.,1.]:
			var shoulder := radial*(radius-.004)+Vector3.BACK*(outer+side*(width-.011))
			var edge := radial*(radius+.0005)+Vector3.BACK*(outer+side*(width-.03))
			var groove := tangent*(.009 if pickup else .006)
			_quad(tool,shoulder,edge,edge+groove,shoulder+groove,radial,.007)
			var inside := radial*(radius+.0008)+Vector3.BACK*(outer+side*width*.53)+tangent*.016
			_quad(tool, edge, inside, inside+groove*.64, edge+groove, radial, .005)

	tool.index()
	var mesh := tool.commit()
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.roughness = .29
	metal.metallic = .78
	tool.set_material(metal)
	if heavy:
		_commercial(tool, style, outer)
		tool.index()
		tool.commit(mesh)
		return mesh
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
	_hub(tool, width+.014, .063, count, .009)
	var rotor := width-.052
	var edge := .199 if pickup else .182
	_turn(tool, [Vector3(.029,rotor,.054), Vector3(.101,rotor,.104),
		Vector3(.105,rotor-.006,.22), Vector3(.109,rotor-.006,.41),
		Vector3(edge-.009,rotor-.006,.28), Vector3(edge,rotor-.006,.52),
		Vector3(edge+.002,rotor-.018,.065)],56)
	for k in 18:
		for row in 2:
			var angle := TAU*(k+row*.31)/18.
			var hole := Vector3.RIGHT.rotated(Vector3.BACK,angle)*(edge-.017-row*.029)
			_disc(tool, hole+Vector3.BACK*(rotor-.005),.0035,.011,7)
	_valve(tool, lip, width)
	tool.index()
	tool.commit(mesh)
	return mesh


static func _turn(tool: SurfaceTool, profile: Array[Vector3], steps: int, centre := Vector3.ZERO) -> void:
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
				tool.add_vertex(centre+dir*point.x+Vector3.BACK*point.y)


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


static func _quad(t: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, shade: float) -> void:
	t.set_normal(n)
	t.set_color(Color(shade,shade*1.025,shade*1.05))
	if (b-a).cross(c-a).dot(n) > 0:
		for p in [a,d,c,a,c,b]:
			t.add_vertex(p)
	else:
		for p in [a,b,c,a,c,d]:
			t.add_vertex(p)


static func _disc(t: SurfaceTool, centre: Vector3, r: float, shade: float, sides: int) -> void:
	t.set_normal(Vector3.BACK)
	t.set_color(Color(shade,shade,shade))
	for i in sides:
		t.add_vertex(centre)
		t.add_vertex(centre+Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+1)/sides)*r)
		t.add_vertex(centre+Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/sides)*r)


static func _hub(t: SurfaceTool, z: float, pitch: float, count: int, nut: float) -> void:
	var cap := pitch*.63
	_disc(t,Vector3.BACK*(z+.015),cap,.065,32)
	_turn(t,[Vector3(cap*.76,z+.016,.076), Vector3(cap*.88,z+.016,.65),
		Vector3(cap,z+.013,.34),Vector3(cap+.006,z,.115)],40)
	for i in count:
		var pos := Vector3.RIGHT.rotated(Vector3.BACK, TAU*i/count)*pitch
		_disc(t,pos+Vector3.BACK*(z+.001),nut*1.57,.023,12)
		_turn(t,[Vector3(nut*.69,z+nut,.67), Vector3(nut,z+nut*.78,.30),
			Vector3(nut,z+.003,.15),Vector3(nut*1.19,z+.002,.45)],6,pos)
		_disc(t,pos+Vector3.BACK*(z+nut),nut*.70,.36,6)


static func _valve(t: SurfaceTool, lip: float, z: float) -> void:
	var at := Vector3.RIGHT.rotated(Vector3.BACK,.51)*(lip-.022)
	_turn(t,[Vector3(.003,z+.014,.07),Vector3(.005,z+.013,.024),
		Vector3(.005,z+.004,.045),Vector3(.004,z+.003,.61),
		Vector3(.006,z-.025,.24)],8,at)
	_disc(t,at+Vector3.BACK*(z+.014),.003,.02,8)


static func _commercial(t: SurfaceTool, style: int, offset: float) -> void:
	# A convex steering hub, dished drive-wheel pair and shallow trailer hub.
	var face := .14+offset
	var z := .032 if style == Style.TWIN else (.09 if style == Style.TRAILER else .151)
	_turn(t, [Vector3(.001,z-.035,.036), Vector3(.244,z-.035,.043),
		Vector3(.261,z-.014,.082),Vector3(.272,face-.026,.25),
		Vector3(.279,face-.008,.42),Vector3(.285,face+.003,.18),
		Vector3(.291,face+.009,.64),Vector3(.30,face+.008,.52),
		Vector3(.304,face,.19),Vector3(.301,-face,.069)],64)
	_turn(t,[Vector3(.001,z,.24),Vector3(.09,z,.39),Vector3(.098,z+.003,.18),
		Vector3(.105,z,.43),Vector3(.173,z,.38),Vector3(.182,z-.005,.24)],60)
	# Rounded ventilation windows with a rolled edge, open to the dark barrel.
	var vents := 10 if style != Style.TRAILER else 8
	var rim_z := minf(face-.022,z+.056)
	_turn(t,[Vector3(.261,rim_z,.25),Vector3(.264,z-.014,.104)],64)
	for i in vents:
		var axis := Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+.5)/vents)
		var tangent := Vector3.BACK.cross(axis)
		var centre := axis*.221 + Vector3.BACK*lerpf(z-.005,rim_z,.49)
		var normal := (Vector3.BACK-axis*((rim_z-z+.005)/.079)).normalized()
		var previous := PackedVector3Array()
		for j in 17:
			var angle := TAU*j/16
			var u := cos(angle)
			var v := sin(angle)
			var edge := Vector3.RIGHT.rotated(Vector3.BACK,TAU*(i+.5)/vents + PI/vents*clampf(v*1.415,-1,1))
			var f := clampf(.5+.70711*u,0,1)
			var hole := axis*.032*u+tangent*.04*v+Vector3.BACK*(rim_z-z+.005)*.405*u
			var row := PackedVector3Array([edge*lerpf(.182,.261,f)+Vector3.BACK*lerpf(z-.005,rim_z,f),
				centre+hole, centre+hole*.87-Vector3.BACK*.004, centre+hole*.84-Vector3.BACK*.021])
			if j > 0:
				_quad(t,previous[0],row[0],row[1],previous[1],normal,.36)
				_quad(t,previous[1],row[1],row[2],previous[2],(normal-hole.normalized()).normalized(),.53)
				_quad(t,previous[2],row[2],row[3],previous[3],-hole.normalized(),.083)
			previous = row
	_hub(t,z,.139,10,.018)
	_valve(t,.302,face)


# Raised lettering follows the tyre, including wheel spin, without extra textures.
const GLYPH := {
	"R":"06004051524303 2356",
	"I":"0050 2026 0656",
	"D":"06004051554606",
	"G":"5110000606565323",
	"E":"50000656 0343",
	"A":"060120305156 0353",
	"L":"000656",
}


static func _letters(t: SurfaceTool, word: String, radius: float, z: float, height: float, angle: float) -> void:
	for i in word.length():
		var step := (i-(word.length()-1)*.5)*height*1.14/radius
		var up := Vector3.RIGHT.rotated(Vector3.BACK,angle-step)
		var right := up.cross(Vector3.BACK)
		for stroke in GLYPH[word[i]].split(" "):
			var prev := Vector3.ZERO
			for j in range(0,stroke.length(),2):
				var point := up*(radius+height*(3-int(stroke[j+1]))/6.0) + right*height*(int(stroke[j])-2.5)/6.0 + Vector3.BACK*z
				if j > 0:
					var span := (point-prev).normalized().cross(Vector3.BACK)*height*.083
					_quad(t,prev-span,point-span,point+span,prev+span,Vector3.BACK,.068)
				prev = point


static func _caliper(utility: bool) -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = .39
	mat.roughness = .36
	t.set_material(mat)
	var radius := .199 if utility else .182
	var z := .14 if utility else .115
	for i in 8:
		var a := Vector3.RIGHT.rotated(Vector3.BACK,(i-4)*.114)
		var b := Vector3.RIGHT.rotated(Vector3.BACK,(i-3)*.114)
		var inner := radius-(.028 if i in [0,7] else .05)
		var outer := radius+(.007 if i in [0,7] else .014)
		var front := Vector3.BACK*(z-.032)
		var back := Vector3.BACK*(z-.09)
		_quad(t,a*inner+front,a*outer+front,b*outer+front,b*inner+front,Vector3.BACK,.18)
		_quad(t,a*outer+back,b*outer+back,b*outer+front,a*outer+front,(a+b).normalized(),.087)
		_quad(t,a*inner+front,b*inner+front,b*inner+back,a*inner+back,-(a+b).normalized(),.044)
		if i in [1,6]:
			var bolt := (a+b).normalized()*(radius-.017)+front+Vector3.BACK*.001
			_disc(t,bolt,.008,.045,10)
			_disc(t,bolt+Vector3.BACK*.002,.005,.45,6)
	t.index()
	return t.commit()
