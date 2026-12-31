extends TestCase
## The one side stand every motorbike carries.


func test_every_bike_stands_on_it() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var id: StringName = model.id
		var build: BikeBuild = BikeBuild.stock(id)
		var bike := BikeVisual.new()
		tree.root.add_child(bike)
		bike.build(build.effective_spec(), build.effective_look())
		var stands: Array = bike.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SideStand)
		check(stands.size() == 1 and stands[0] == bike.stand, "%s: one stand, not %d" % [id, stands.size()])
		check(bike.stand.out == 0.0, "%s: folded to begin with" % id)
		check(_lowest(bike.stand) > 0.16, "%s: folded, nothing scrapes: %.2f m" % [id, _lowest(bike.stand)])
		bike.stand.out = 1.0
		bike.rotation.z = SideStand.LEANS
		bike.position.y = SideStand.UNLADEN # nobody sits on it, as wherever one is parked (see OffBike)
		check_near(_lowest(bike.stand), 0.0, 0.012, "%s: leaning, its foot is on the ground" % id)
		check(_gap(bike, bike.stand.position) < 0.03, "%s: it hangs on the frame: %.3f m off" % [id, _gap(bike, bike.stand.position)])
		bike.free()


func _lowest(stand: SideStand) -> float:
	var low: float = INF
	for point: Vector3 in (stand.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		low = minf(low, (stand.global_transform * point).y)
	return low


## m from a spot to the nearest corner of the frame and engine.
func _gap(bike: BikeVisual, spot: Vector3) -> float:
	var least: float = INF
	var mesh := bike.part_node(&"chassis").mesh as ArrayMesh
	for i: int in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			least = minf(least, point.distance_to(spot))
	return least
