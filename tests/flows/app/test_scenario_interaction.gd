# 验收：无（回归脚本运行器自检）
extends GutTest
var failures: Array[String] = []


func record_failure(message: String) -> void:
	failures.append(message)


func test_mismatch_reports_expected_and_actual_without_consuming_more_answers() -> void:
	var input: ScenarioInteraction = ScenarioInteraction.new(
		[{"expect": "expected_menu", "choose": 1}, {"expect": "next_menu"}],
		record_failure,
		get_tree()
	)
	var choice: Choice = await input.choose(MenuSpec.make(&"actual_menu"))
	assert_true(choice.cancelled)
	assert_eq(failures.size(), 1)
	assert_string_contains(failures[0], "expected_menu")
	assert_string_contains(failures[0], "actual_menu")
	assert_eq(input.answer_index, 1)
	assert_eq(input.remaining(), 1)


func test_text_observer_receives_title_options_and_prompts() -> void:
	var seen: Array[StringName] = []
	var input: ScenarioInteraction = ScenarioInteraction.new(
		[{"expect": "audit", "choose": 7}], record_failure, get_tree()
	)
	input.text_observer = func(ref: TextRef) -> void: seen.append(ref.id)
	var menu: MenuSpec = MenuSpec.make(&"audit", [MenuOption.make(7, TextRef.ui("audit.option"))])
	await input.choose(menu)
	assert_eq(seen, [&"ui:menu.audit", &"ui:audit.option"])


# RC-345：名单（PickListSpec.make_pick）没有标题；场景框架遇到无标题菜单只检查选项，不把空引用交给文字检查。
func test_untitled_pick_list_skips_title_without_error() -> void:
	var seen: Array[StringName] = []
	var before: int = failures.size()
	var input: ScenarioInteraction = ScenarioInteraction.new(
		[{"expect": "pub.crew.ship", "choose": 7}], record_failure, get_tree()
	)
	input.text_observer = func(ref: TextRef) -> void: seen.append(ref.id)
	var options: Array[MenuOption] = [MenuOption.make(7, TextRef.ui("audit.option"))]
	var menu: PickListSpec = PickListSpec.make_pick(&"pub.crew.ship", options, &"ship")
	assert_null(menu.title, "名单本来就没有标题")
	await input.choose(menu)
	assert_eq(seen, [&"ui:audit.option"])
	assert_eq(failures.size(), before, "不记失败")
