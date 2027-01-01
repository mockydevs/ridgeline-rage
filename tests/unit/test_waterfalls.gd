extends TestCase
## Waterfalls stand where the river goes over an edge: water above, a cliff, and a pool below.


func test_water_falls_over_a_real_edge() -> void:
	var rivers: Rivers = Rivers.of(&"aberdares")
	check(rivers.falls.size() >= 5, "the Aberdares have their waterfalls")
	var map := RideMap.new(&"aberdares")
	tree.root.add_child(map.node)
	var tallest: float = 0.0
	for fall: Dictionary in rivers.falls:
		var at := Vector3(fall["at"][0], 0.0, fall["at"][1])
		var way := Vector3(fall["way"][0], 0.0, fall["way"][1])
		var high: float = float(fall["top"]) - float(fall["foot"])
		tallest = maxf(tallest, high)
		var above: float = map.height_at(at - way * 4.0)
		var below: float = map.height_at(at + way * (Waterfalls.reach(high) + 3.0))
		check(above - below > high * 0.75, "%s: the ground drops %.1f m under a fall of %.1f m" % [fall["at"], above - below, high])
		check(below < float(fall["foot"]), "%s: there is a pool below" % [fall["at"]])
	check(tallest > 90.0, "the tallest falls %.0f m" % tallest)
	check(map.node.find_child("Waterfalls", true, false) != null, "the falling water is drawn")
	map.node.free()
	rivers.free()


func test_sheets_reach_from_the_edge_to_the_pool() -> void:
	var box: AABB = Waterfalls.sheets(50.0, 10.0).get_aabb()
	check(box.end.y > 0.0 and box.position.y < -49.0, "it falls all the way: %s" % box)
	check(box.size.x < 20.0, "it stays narrow")


func test_places_without_falls_have_none() -> void:
	var region := Node3D.new()
	check(Waterfalls.put_on(region, []) == null and region.get_child_count() == 0, "nothing is added")
	region.free()
