extends TestCase
const Kit = preload("res://world/city/building_kit.gd")


func test_kisumu_shop_fronts() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var kit := map.get_node("ShopFronts") as Kit
	var yards := map.get_node("Yards") as TownYards
	var named := TownServices.houses(map)
	var repeat := Kit.new()
	repeat.parts = kit.parts
	repeat.layout(map, yards)
	kit.layout(map, yards)
	check(kit.count >= 10 and kit.bays_built >= 40, "both street sections have shop fronts")
	check(kit.get_child_count() < 100, "parts batched across buildings")
	check(kit.batches == repeat.batches, "same poses, parts and colours on rebuild")
	var doors := 0
	for key: String in kit.batches:
		if not key.begins_with("Display/"):
			continue
		for item: Array in kit.batches[key]:
			var pose: Transform3D = item[0]
			doors += 1
			var at := pose.origin
			var out := pose.basis.z
			var inside := at - out*.15
			var house := yards.house_at(Vector2(inside.x,inside.z))
			check(house >= 0 and not named.has(house), "door belongs to a trading house")
			if house >= 0:
				check_near(at.y,map.floor_of(house),.001,"threshold")
			var outside := at + out*.25
			check(yards.house_at(Vector2(outside.x,outside.z)) < 0, "opening is clear")
	check(doors >= kit.count, "at least one glazed entrance per shop on average")
	repeat.free()
	map.free()
