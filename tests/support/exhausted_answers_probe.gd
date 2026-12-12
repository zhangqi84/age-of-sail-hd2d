# 验收：无（#179 独立进程验证应答耗尽终止，不拖死 GUT）
extends SceneTree
var failures: int = 0


func _initialize() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new([], _failure)
	for index: int in 100:
		await input.choose(MenuSpec.make(&"probe.empty"))
	print("EXHAUSTION_RETURNED_TO_LOOP")
	quit(2)


func _failure(_message: String) -> void:
	failures += 1
	if failures == 1:
		print("EXHAUSTION_FAILURE")
