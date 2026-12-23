extends TestCase


func test_default_bike_sag_is_about_a_third_of_travel() -> void:
	var spec: BikeSpec = BikeSpec.new()
	var sag: float = spec.total_mass() * 9.81 * 0.5 / spec.spring_rate
	check_between(sag / spec.front_travel, 0.28, 0.40, "front sag fraction")


func test_physics_settings() -> void:
	check(Engine.physics_ticks_per_second == 120, "physics must run at 120 steps per second")
	check(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "Jolt must be selected")
