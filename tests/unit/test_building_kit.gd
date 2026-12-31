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
	repeat.parapets = kit.parapets
	repeat.layout(map, yards)
	kit.layout(map, yards)
	check(kit.count >= 10 and kit.bays_built >= 40, "both street sections have shop fronts")
	check(kit.count==kit.parapets.size(), "every removed wall is replaced")
	check(kit.count>450,"shops across Kisumu")
	check(kit.towers.size()==3 and map.find_child("BlueBelts",true,false)!=null,"three tall blocks and the real office by the roundabout")
	check(kit.has_node("DistantFronts"),"far walls close every opening")
	var cells: Dictionary = {}
	for key: String in kit.batches:
		var cell: String = key.get_slice("/",1)+"/"+key.get_slice("/",2)
		cells[cell] = int(cells.get(cell,0))+1
	for cell: String in cells:
		check(cells[cell]<100,"parts batched across buildings in "+cell)
	check(kit.batches == repeat.batches, "same poses, parts and colours on rebuild")
	check(kit.openings*5 >= kit.bays_built*2,"two fifths of the bays are open")
	check(kit.parts["Room"].get_aabb().position.z < -1.0,"room back is recessed")
	check(kit.advert_placed,"painted side advertisement")
	var stock_count: int = 0
	var sign_count: int = 0
	for key: String in kit.batches:
		var group: Array = kit.batches[key]
		if key.get_slice("/",0) in ["Pantry","Fabric","Parts","Bottles","Footwear"]:
			stock_count += group.size()
		if key.begins_with("Sign/"):
			sign_count += group.size()
	check(stock_count == kit.openings, "every open bay has stock")
	check(sign_count == kit.signs.size()+1, "unique fascia per shop and a single mural advertisement")
	print("Shop kit: %d shops, %d open bays of %d" % [kit.signs.size(),kit.openings,kit.bays_built])
	check(Kit.CLOCK.distance_to(Vector2(-30,-8))>15.5,"island clears the mission approach")
	check(map.road_clearance(Vector3(Kit.CLOCK.x,0,Kit.CLOCK.y))>3.48,"clock is inside the island")
	check(kit._customer != null and kit._customer.sitting, "shop bench has a seated visitor")
	var minute: float = kit._face.get_shader_parameter("minutes")
	kit._process(60.)
	check_near(kit._face.get_shader_parameter("minutes"),minute+1.,.001,"clock advances with simulation")
	var doors := 0
	for key: String in kit.batches:
		if not key.begins_with("Display/") or key.ends_with("/hero"):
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
