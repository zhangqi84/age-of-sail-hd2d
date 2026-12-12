# 验收：无（文本引用、事件总线与诊断基础设施自检）
# T2：文本引用不格式化，事件通知与历史独立，诊断可观测且可清空。
extends GutTest


func after_each() -> void:
	Diagnostics.clear()


func test_text_ref_preserves_nested_arguments() -> void:
	var name: TextRef = TextRef.of(&"person:7")
	var arguments: Array = [12, "自定义船名", name]
	var ref: TextRef = TextRef.ui("trade", arguments)
	arguments.clear()
	assert_eq(ref.id, &"ui:trade")
	assert_eq(ref.args.size(), 3)
	var amount: int = ref.args[0]
	var nested: TextRef = ref.args[2]
	assert_eq(amount, 12)
	assert_eq(nested, name)
	assert_eq(TextRef.of(&"message:3").args, [])


func test_event_history_switch_does_not_disable_signal() -> void:
	var bus: EventBus = EventBus.new()
	var received: Array[GameEvent] = []
	bus.emitted.connect(func(event: GameEvent) -> void: received.append(event))
	var payload: Dictionary = {"amount": 20, "ids": [1, 2]}
	bus.emit(&"economy.money_changed", payload)
	payload["amount"] = 99
	assert_eq(bus.history().size(), 1)
	var amount: int = bus.history()[0].data["amount"]
	assert_eq(amount, 20)
	bus.history().clear()
	assert_eq(bus.history().size(), 1)
	bus.set_history_enabled(false)
	bus.emit(&"text.show")
	assert_eq(bus.history().size(), 1)
	assert_eq(received.size(), 2)
	assert_eq(received[1].type, &"text.show")
	bus.clear_history()
	assert_eq(bus.history().size(), 0)
	bus.set_history_enabled(true)
	bus.emit(&"audio.music", {"track": 3})
	assert_eq(bus.history().size(), 1)


func test_diagnostics_levels_payload_and_clear() -> void:
	Diagnostics.clear()
	assert_eq(Diagnostics.history().size(), 0)
	var payload: Dictionary = {"id": 7}
	Diagnostics.warn(&"test.unknown", payload)
	Diagnostics.error(&"test.invalid")
	payload["id"] = 9
	var records: Array[Dictionary] = Diagnostics.history()
	assert_eq(records.size(), 2)
	var level: StringName = records[0]["level"]
	var code: StringName = records[0]["code"]
	assert_eq(level, &"warning")
	assert_eq(code, &"test.unknown")
	var saved_payload: Dictionary = records[0]["data"]
	var identifier: int = saved_payload["id"]
	var error_level: StringName = records[1]["level"]
	assert_eq(identifier, 7)
	assert_eq(error_level, &"error")
	records.clear()
	assert_eq(Diagnostics.history().size(), 2)
	Diagnostics.clear()
	assert_eq(Diagnostics.history().size(), 0)
