extends TestCase
## The lamps along a town's streets.


func test_masts_stand_clear_and_the_nearest_shine_after_dark() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	var lights := StreetLights.new()
	lights.setup(map)
	map.add_child(lights)
	check(lights.places.size() > 500, "only %d masts" % lights.places.size())
	for place: Transform3D in lights.places:
		check(map.road_clearance(place.origin) > 0.1, "a mast in the road at %s" % place.origin)
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.global_position = map.global_transform * lights.places[40].origin + Vector3.UP * 2.0
	camera.make_current()
	for dark: bool in [false, true, false]:
		map.light_windows(0.5 if dark else 0.0)
		await tree.create_timer(0.3).timeout
		var shining: int = 0
		for light: Node in lights.find_children("*", "SpotLight3D", true, false):
			shining += int((light as SpotLight3D).is_visible_in_tree())
		check(shining > 0 and shining <= StreetLights.SHINING if dark else shining == 0, "%d shine, dark: %s" % [shining, dark])
	camera.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()
