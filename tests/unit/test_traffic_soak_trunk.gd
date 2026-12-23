extends "res://tests/unit/test_traffic_soak.gd"
## The other quarter of an hour, where the side road meets the highway.


func test_no_overlap_and_no_jam_at_the_junctions() -> void:
	_soak(&"trunk", 9)
