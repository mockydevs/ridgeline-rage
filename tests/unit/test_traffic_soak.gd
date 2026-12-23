extends TestCase
## Ten minutes by the busiest junction; test_traffic_soak_trunk does the same beside the highway.


func test_ten_minutes_at_the_junctions() -> void:
	TrafficSoak.run(self, &"junction", 2)
