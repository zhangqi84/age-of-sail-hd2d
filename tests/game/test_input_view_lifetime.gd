# 需求：REQ-M13-INPUT   验收：ACC-M13-PRESENT、ACC-M13-INPUT、ACC-X-DEVICE
extends GutTest


class WaitingCity:
	extends CityViewBase
	var before_return: Callable

	func request_input() -> CityCommand:
		await get_tree().process_frame
		before_return.call()
		return CityCommand.new()


class WaitingSea:
	extends SeaViewBase
	var before_return: Callable

	func request_input() -> SeaCommand:
		await get_tree().process_frame
		before_return.call()
		return SeaCommand.new()


## ACC-M13-INPUT-C21
func test_city_replacement_clears_original_wait_only() -> void:
	var interaction: GameInteraction = GameInteraction.new(null, null)
	var original: WaitingCity = WaitingCity.new()
	var replacement: CityViewBase = CityViewBase.new()
	add_child_autofree(original)
	add_child_autofree(replacement)
	replacement.set_input_waiting(true)
	interaction.city_view = original
	original.before_return = func() -> void: interaction.city_view = replacement
	await interaction.city_input()
	assert_false(original.is_input_waiting(), "返回只清理原等待视图")
	assert_true(replacement.is_input_waiting(), "新视图的等待不被旧协程清除")


## ACC-M13-INPUT-C21
func test_sea_replacement_clears_original_wait_only() -> void:
	var interaction: GameInteraction = GameInteraction.new(null, null)
	var original: WaitingSea = WaitingSea.new()
	var replacement: SeaViewBase = SeaViewBase.new()
	add_child_autofree(original)
	add_child_autofree(replacement)
	replacement.set_input_waiting(true)
	interaction.sea_view = original
	original.before_return = func() -> void: interaction.sea_view = replacement
	await interaction.sea_input()
	assert_false(original.is_input_waiting())
	assert_true(replacement.is_input_waiting())


## ACC-M13-INPUT-C21
func test_freed_city_view_is_not_accessed_after_await_returns() -> void:
	var interaction: GameInteraction = GameInteraction.new(null, null, func() -> int: return 100)
	var original: WaitingCity = WaitingCity.new()
	var replacement: CityViewBase = CityViewBase.new()
	add_child(original)
	add_child_autofree(replacement)
	replacement.set_input_waiting(true)
	interaction.city_view = original
	var waits: Array[StringName] = []
	interaction.step_input_changed.connect(func(kind: StringName) -> void: waits.append(kind))
	original.before_return = func() -> void:
		# 等待结束时模拟阶段销毁：旧视图释放，新视图已有自己的等待。
		interaction.city_view = replacement
		original.free()
	var command: CityCommand = await interaction.city_input()
	assert_not_null(command, "旧视图释放后仍安全接收已生成的命令")
	assert_false(is_instance_valid(original))
	assert_true(replacement.is_input_waiting(), "不可清理替换视图的独立等待")
	assert_eq(interaction.step_input_kind, &"")
	assert_eq(waits, [&"city", &""])
	assert_eq(command.wait_units, 0)


## ACC-M13-INPUT-C21
func test_freed_sea_view_is_not_accessed_after_await_returns() -> void:
	var interaction: GameInteraction = GameInteraction.new(null, null, func() -> int: return 100)
	var original: WaitingSea = WaitingSea.new()
	var replacement: SeaViewBase = SeaViewBase.new()
	add_child(original)
	add_child_autofree(replacement)
	replacement.set_input_waiting(true)
	interaction.sea_view = original
	var waits: Array[StringName] = []
	interaction.step_input_changed.connect(func(kind: StringName) -> void: waits.append(kind))
	original.before_return = func() -> void:
		interaction.sea_view = replacement
		original.free()
	var command: SeaCommand = await interaction.sea_input()
	assert_not_null(command)
	assert_false(is_instance_valid(original))
	assert_true(replacement.is_input_waiting())
	assert_eq(interaction.step_input_kind, &"")
	assert_eq(waits, [&"sea", &""])
	assert_eq(command.wait_units, 0)
