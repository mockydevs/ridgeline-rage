extends TestCase
## The other ten minutes, where the side road meets the highway.


func test_ten_minutes_beside_the_highway() -> void:
	TrafficSoak.run(self, &"trunk", 9)
