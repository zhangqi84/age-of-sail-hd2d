# 需求：REQ-M08-WEATHER   验收：ACC-M08-WEATHER
extends GutTest


class SequenceRng:
	extends GameRng
	var values: Array[int] = []
	var bounds: Array[int] = []

	func _init(sequence: Array[int]) -> void:
		values = sequence.duplicate()

	func roll(bound: int, _tag: StringName) -> int:
		bounds.append(bound)
		return values.pop_front() if not values.is_empty() else 0


## ACC-M08-WEATHER-C03
func test_wind_variation_order_clamp_and_direction_wrap() -> void:
	var rng: SequenceRng = SequenceRng.new([1, 0, 4])
	# MOD08 wind-season：风向0向左转一格，速度7饱和；高位不写回普通风。
	assert_eq(WeatherRules.varied_wind(0xc7, rng), 63)
	assert_eq(rng.bounds, [2, 3, 5])
	rng = SequenceRng.new([0, 2, 3])
	assert_eq(WeatherRules.varied_wind(0x3a, rng), 58)
	assert_eq(rng.bounds, [2, 3, 5])


## ACC-M08-WEATHER-C06
func test_admission_eligibility_short_circuits_and_empty_fleet_draw_order() -> void:
	var rng: SequenceRng = SequenceRng.new([154, 10])
	assert_false(WeatherRules.admission_gate(0x40, 0, 0, 1, rng))
	assert_eq(rng.bounds, [])
	assert_true(WeatherRules.admission_gate(0x80, 100, 9, 1, rng))
	assert_eq(rng.bounds, [155, 11])
	rng = SequenceRng.new([50])
	assert_false(WeatherRules.admission_gate(0x80, 0, 0, 1, rng))
	assert_eq(rng.bounds, [155])
	rng = SequenceRng.new([154, 10])
	Diagnostics.clear()
	assert_false(WeatherRules.admission_gate(0x80, 0, 0, 0, rng))
	assert_eq(rng.bounds, [155, 11], "原DIV0位于R11后，安全拒绝也保留已发生的抽取")
	var code: StringName = Diagnostics.history()[0].code
	assert_eq(code, &"world.weather_empty_fleet")


## ACC-M08-WEATHER-C10
func test_type_gate_rolls_before_balm_and_fog_has_conditional_second_draw() -> void:
	var rng: SequenceRng = SequenceRng.new([6])
	assert_eq(WeatherRules.admit_kind(0x40, 7, 1, rng), 0)
	assert_eq(rng.bounds, [7])
	rng = SequenceRng.new([0, 5])
	assert_eq(WeatherRules.admit_kind(0xc0, 5, 0, rng), 3)
	assert_eq(rng.bounds, [10, 6])
	rng = SequenceRng.new([1])
	assert_eq(WeatherRules.admit_kind(0xc0, 0, 0, rng), 0)
	assert_eq(rng.bounds, [10])
	rng = SequenceRng.new([])
	assert_eq(WeatherRules.admit_kind(0, 0, 0, rng), 0)
	assert_eq(rng.bounds, [])


## ACC-M08-WEATHER-C15
func test_expiry_announced_guard_and_no_wind_ending_still_zeroes_speed() -> void:
	var control: VoyageControl = VoyageControl.new()
	control.anomaly = 1
	control.announced = true
	control.wind_speed = 2
	var rng: SequenceRng = SequenceRng.new([])
	assert_eq(WeatherRules.expire(control, 0, rng), 0)
	assert_eq(control.wind_speed, 7)
	assert_eq(rng.bounds, [])
	control.announced = false
	control.wind_region = 0
	rng = SequenceRng.new([7])
	assert_eq(WeatherRules.expire(control, 0, rng), 360)
	assert_eq(rng.bounds, [8], "失去地区80仍先抽R8")
	assert_eq(control.anomaly, 0)
	control.anomaly = 2
	control.wind_speed = 6
	rng = SequenceRng.new([0])
	assert_eq(WeatherRules.expire(control, 1, rng), 362)
	assert_eq(control.wind_speed, 0)
	assert_eq(control.anomaly, 0)
	assert_eq(rng.bounds, [20])


## ACC-M08-WEATHER-C17
func test_storm_damage_integer_stages_and_unsigned_maximum_underflow() -> void:
	# MOD08 storm-effects：100/3+1取unsigned min10，R2=1后非保护船乘5。
	var rng: SequenceRng = SequenceRng.new([1])
	assert_eq(WeatherRules.storm_damage(0, 0, false, rng), 55)
	assert_eq(rng.bounds, [2])
	rng = SequenceRng.new([0])
	assert_eq(WeatherRules.storm_damage(100, 50, true, rng), 1)
	var result: Dictionary = WeatherRules.damaged_condition(80, 80, 10, 30, 100, 55)
	assert_eq(result, {"durability": 25, "max_durability": 79, "rudder": 0, "sails": 3})
	result = WeatherRules.damaged_condition(10, 0, 10, 10, 100, 1)
	var maximum: int = result.max_durability
	var durability: int = result.durability
	assert_eq(maximum, 255, "WORD 0-1后取max，再存BYTE，不做现代下限修正")
	assert_eq(durability, 9)


## ACC-M08-WEATHER-C22
func test_disease_generation_boundaries_and_short_circuit() -> void:
	var rng: SequenceRng = SequenceRng.new([0, 104])
	assert_false(WeatherRules.new_rats(30, false, false, 10, 0, rng))
	assert_true(WeatherRules.new_rats(31, false, false, 10, 0, rng))
	assert_eq(rng.bounds, [4, 105])
	rng = SequenceRng.new([])
	assert_false(WeatherRules.new_rats(255, false, true, 0, 0, rng))
	assert_false(WeatherRules.new_rats(255, true, false, 0, 0, rng))
	assert_false(WeatherRules.new_scurvy(60, false, 0, rng))
	assert_false(WeatherRules.new_scurvy(0, false, 0, rng))
	assert_eq(rng.bounds, [])
	rng = SequenceRng.new([104])
	assert_true(WeatherRules.new_scurvy(61, false, 100, rng))
	assert_eq(rng.bounds, [105])
	rng = SequenceRng.new([1])
	assert_false(WeatherRules.new_rats(31, false, false, 0, 0, rng))
	assert_eq(rng.bounds, [2])
