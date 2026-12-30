class_name CityCrowd
extends CountryTown
## The people of a big city that is driven through: they walk along its pavements. What CountryTown is
## to the villages by the highway, for a CityMap.

const CROWD: float = 1.0 ## of the most people there may be about at once

var _city: CityMap


static func put_on_city(map: CityMap) -> CityCrowd:
	var crowd := CityCrowd.new()
	crowd.name = "Town"
	crowd._city = map
	crowd.id = map.id
	map.add_child(crowd)
	crowd.people()
	return crowd


func people() -> void:
	var yards: TownYards = _city.get_node(^"Yards")
	life = TownLife.new()
	add_child(life)
	life.most = SELLERS
	life.setup(_city, yards.posts)
	Person.settle()
	passers = Passers.new()
	add_child(passers)
	passers.setup(_city, yards)
	passers.share = CROWD
	passers.around = life.around


func height_at(at: Vector3) -> float:
	return _city.height_at(at)
