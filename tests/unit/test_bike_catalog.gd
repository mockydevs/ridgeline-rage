extends TestCase


func test_every_bike_is_usable() -> void:
	check(BikeCatalog.bikes().size() >= 1, "at least one bike")
	for model: BikeModel in BikeCatalog.bikes():
		check(model.id != &"" and not model.display_name.is_empty(), "%s has a name" % model.id)
		check(model.spec != null and model.look != null, "%s has numbers and a look" % model.id)
		check(BikeCatalog.bike(model.id) == model, "%s is found by id" % model.id)


func test_unknown_ids_give_null() -> void:
	check(BikeCatalog.bike(&"nothing") == null, "unknown bike")
	check(BikeCatalog.part(&"nothing") == null, "unknown part")
