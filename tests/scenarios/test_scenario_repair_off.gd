# 需求：REQ-M13-INPUT   验收：无（场景修复录制默认关闭的自检；独立运行）
# 修复录制、策略表、逃脱机器人、靠港自动驾驶只在显式设置环境变量时启用；
# 不设置时回放与原来一致：对不上的应答照常报“应答顺序不符”，不插入、不丢弃、不代答。
extends GutTest

const REPAIR_ENV: Array[String] = [
	"NEWKOUKAI2_SCENARIO_REPAIR",
	"NEWKOUKAI2_SCENARIO_REPAIR_POLICY",
	"NEWKOUKAI2_SCENARIO_REPAIR_ESCAPE",
	"NEWKOUKAI2_SCENARIO_REPAIR_PILOT"
]
var failures: Array[String] = []


func record_failure(message: String) -> void:
	failures.append(message)


func before_each() -> void:
	failures.clear()


func _repair_env_set() -> bool:
	return REPAIR_ENV.any(func(name: String) -> bool: return OS.get_environment(name) != "")


func test_repair_paths_are_off_without_environment() -> void:
	if _repair_env_set():
		pending("本进程设置了修复录制环境变量，跳过默认关闭检查")
		return
	var input: ScenarioInteraction = ScenarioInteraction.new([], record_failure, get_tree())
	assert_eq(input.repair_path, "")
	assert_true(input.repair_policy.is_empty())
	assert_false(input.repair_escape)
	assert_false(input.repair_pilot_enabled)
	assert_true(input.repair_pilot.is_empty())


func test_mismatch_still_fails_and_consumes_without_repair() -> void:
	if _repair_env_set():
		pending("本进程设置了修复录制环境变量，跳过默认关闭检查")
		return
	var input: ScenarioInteraction = ScenarioInteraction.new(
		[
			{"expect": "show_text:fixture:recorded", "choose": 0},
			{"expect": "sea_input", "action": "move", "choose": 2}
		],
		record_failure,
		get_tree()
	)
	await input.show_text(TextRef.of(&"fixture:actual"))
	assert_eq(failures.size(), 1)
	assert_true(failures[0].begins_with("应答顺序不符"))
	assert_eq(input.remaining(), 1, "错位时照旧消耗一条录制，不插入")
	var command: SeaCommand = await input.sea_input()
	assert_eq(command.action, &"move")
	assert_eq(command.value, 2, "海上输入照录制回放，不走自动驾驶")
	assert_eq(failures.size(), 1)
	assert_true(input.repaired.is_empty())
