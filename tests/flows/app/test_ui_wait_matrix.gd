# 需求：REQ-M13-INPUT、REQ-M03-RNG   验收：ACC-M13-INPUT、ACC-X-RNG-BOUND
# #208 T6 C07：UiPort 等待单位矩阵。合同（ui_port.gd 的 WAIT_DRAWS）：choose 类选择
# 按 wait_units 每单位顺序消耗一次主域 R100（标签 ui.menu.idle）；panel 零消耗并发 ui.wait_unverified。
# 其余输入见 test_ui_wait_consumption。
extends GutTest

const UNITS: Array[int] = [0, 1, 2, 3, 5, 18, 100]
const SEED: int = 7


func _rng() -> RngSet:
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(SEED)
	rng.story = GameRng.create_story(1)
	rng.ext = GameRng.create_ext(5)
	rng.main.set_trace(true)
	return rng


func _menus() -> Array[MenuSpec]:
	var plain: MenuSpec = MenuSpec.make(&"plain")
	var selectable: TableMenuSpec = TableMenuSpec.new()
	selectable.id = &"table"
	var items: ItemMenuSpec = ItemMenuSpec.new()
	items.id = &"items"
	var slots: SaveMenuSpec = SaveMenuSpec.new()
	slots.id = &"slots"
	return [plain, selectable, items, slots]


func _warnings(kind: StringName) -> int:
	var count: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"ui.wait_unverified":
			var data: Dictionary = entry["data"]
			if data.get("kind") == kind:
				count += 1
	return count


## ACC-M13-INPUT-C07
## 每种选择菜单 × 每个 wait_units：恰好消耗 units 次主域 R100，标签、上界、域顺序均符合合同，
## 其后的下一次规则抽取与“直接丢弃 units 次”的参考序列一致；story、ext 域不动。
func test_choose_consumes_one_main_r100_per_wait_unit_for_every_menu_kind() -> void:
	for menu: MenuSpec in _menus():
		for units: int in UNITS:
			for cancelled: bool in [false, true]:
				var script: ScriptedInteraction = ScriptedInteraction.new(
					[
						{
							"expect": String(menu.id),
							"choose": 4,
							"cancelled": cancelled,
							"wait_units": units
						}
					],
					fail_test
				)
				var rng: RngSet = _rng()
				var reference: GameRng = GameRng.create_main(SEED)
				reference.idle_draws(units)
				var context: String = "%s units=%d cancelled=%s" % [menu.id, units, cancelled]
				var result: Choice = await UiPort.new(script, rng).choose(menu)
				assert_eq(result.cancelled, cancelled, context)
				assert_eq(rng.main.trace().size(), units, context)
				for entry: RngTraceEntry in rng.main.trace():
					assert_eq(entry.bound, 100, context)
					assert_eq(entry.source, &"main", context)
					assert_eq(entry.tag, &"ui.menu.idle", context)
				assert_eq(rng.main.seed_state, reference.seed_state, context)
				assert_eq(rng.main.roll(100, &"test.after"), reference.roll(100, &"test.after"))
				assert_eq(rng.story.seed_state, 1, context)
				assert_eq(rng.ext.seed_state, 5, context)
				assert_eq(script.remaining(), 0, context)


## ACC-M13-INPUT-C07
## 连续多次提问按调用先后累计：每次只消耗自己的单位，合计顺序等同一次性丢弃总数。
func test_consecutive_chooses_accumulate_draws_in_call_order() -> void:
	var waits: Array[int] = [2, 0, 3, 1]
	var answers: Array[Dictionary] = []
	for units: int in waits:
		answers.append({"expect": "plain", "choose": 1, "wait_units": units})
	var script: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var rng: RngSet = _rng()
	var ui: UiPort = UiPort.new(script, rng)
	var drawn: int = 0
	for units: int in waits:
		await ui.choose(MenuSpec.make(&"plain"))
		drawn += units
		assert_eq(rng.main.trace().size(), drawn)
	var reference: GameRng = GameRng.create_main(SEED)
	reference.idle_draws(drawn)
	assert_eq(rng.main.seed_state, reference.seed_state)
	for index: int in drawn:
		assert_eq(rng.main.trace()[index].tag, &"ui.menu.idle")


## ACC-M13-INPUT-C07
## panel（只读信息窗、只读表）在任何 wait_units 下零随机，并且每次必发一条 panel 诊断。
func test_panels_never_consume_for_any_wait_units_and_always_diagnose() -> void:
	Diagnostics.clear()
	var rng: RngSet = _rng()
	var calls: int = 0
	for units: int in UNITS:
		var info: InfoPanelSpec = InfoPanelSpec.new()
		info.id = &"info"
		var readonly: TableMenuSpec = TableMenuSpec.new()
		readonly.id = &"readonly"
		readonly.selectable = false
		var script: ScriptedInteraction = ScriptedInteraction.new(
			[
				{"expect": "info", "cancelled": true, "wait_units": units},
				{"expect": "readonly", "choose": 0, "wait_units": units}
			],
			fail_test
		)
		var ui: UiPort = UiPort.new(script, rng)
		await ui.choose(info)
		await ui.choose(readonly)
		calls += 2
		assert_eq(rng.main.trace().size(), 0, "units=%d" % units)
		assert_eq(rng.main.seed_state, SEED)
		assert_eq(_warnings(&"panel"), calls, "每次 panel 等待各发一条诊断")
