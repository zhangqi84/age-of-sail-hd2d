# 需求：REQ-M13-INPUT   验收：ACC-X-RNG-BOUND、ACC-X-DEVICE
extends GutTest


## ACC-X-RNG-BOUND-C12、ACC-M13-INPUT-C22
## ACC-X-RNG-BOUND-C01、ACC-X-RNG-BOUND-C03
func test_panels_are_unproved_wait_but_selectors_keep_menu_draws() -> void:
	Diagnostics.clear()
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(7)
	rng.main.set_trace(true)
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "panel", "choose": 0, "wait_units": 9},
			{"expect": "readonly", "cancelled": true, "wait_units": 8},
			{"expect": "table", "choose": 17, "wait_units": 2},
			{"expect": "items", "cancelled": true, "wait_units": 3}
		],
		fail_test
	)
	var ui: UiPort = UiPort.new(script, rng)
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.id = &"panel"
	await ui.choose(panel)
	assert_eq(rng.main.trace().size(), 0)
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"readonly"
	table.selectable = false
	await ui.choose(table)
	assert_eq(rng.main.trace().size(), 0)
	table.id = &"table"
	table.selectable = true
	assert_eq((await ui.choose(table)).value, 17)
	assert_eq(rng.main.trace().size(), 2)
	var items: ItemMenuSpec = ItemMenuSpec.new()
	items.id = &"items"
	assert_true((await ui.choose(items)).cancelled)
	assert_eq(rng.main.trace().size(), 5)
	assert_eq(script.remaining(), 0)
	var panel_warnings: int = 0
	for entry: Dictionary in Diagnostics.history():
		if entry["code"] == &"ui.wait_unverified":
			var data: Dictionary = entry["data"]
			if data.get("kind") == &"panel":
				panel_warnings += 1
	assert_gt(panel_warnings, 0, "未核panel等待必须实际记录诊断")


## ACC-X-RNG-BOUND-C12、ACC-M07-SUMMARY-C13
## 已核面板按原版那一窗的等待分两类：看信息时停在列表/菜单轮询的（船只/人物窗、他方人物窗、粮食分配、
## 水手比例、多页航海日志）每单位一次 R100；自带继续标记 47AB 或只等键的（舰队、主公、积载、建议、
## 发现物、海战船只/敌舰/作战表、侦察舰队窗、王宫港口页、单页航海日志）零消费；两类都不发未核诊断。
func test_verified_panels_follow_original_wait_routine() -> void:
	Diagnostics.clear()
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(7)
	rng.main.set_trace(true)
	var polled: Array[StringName] = [
		&"fleet.information.ship", &"combat.information.person", &"city.sidebar.rations"
	]
	var free: Array[StringName] = [
		&"fleet.information.fleet", &"combat.information.operations", &"voyage.scout.panel"
	]
	var answers: Array[Dictionary] = []
	for id: StringName in polled + free:
		answers.append({"expect": String(id), "choose": 0, "wait_units": 3})
	answers.append({"expect": "fleet.information.log", "cancelled": true, "wait_units": 4})
	answers.append({"expect": "fleet.information.log", "cancelled": true, "wait_units": 5})
	var script: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var ui: UiPort = UiPort.new(script, rng)
	for id: StringName in polled:
		var panel: InfoPanelSpec = InfoPanelSpec.new()
		panel.id = id
		await ui.choose(panel)
	assert_eq(rng.main.trace().size(), 9)
	for id: StringName in free:
		var panel: InfoPanelSpec = InfoPanelSpec.new()
		panel.id = id
		await ui.choose(panel)
	assert_eq(rng.main.trace().size(), 9)
	var single: InfoPanelSpec = InfoPanelSpec.new()
	single.id = &"fleet.information.log"
	await ui.choose(single)
	assert_eq(rng.main.trace().size(), 9, "单页日志 183F9 只等键")
	var paged: InfoPanelSpec = InfoPanelSpec.new()
	paged.id = &"fleet.information.log"
	paged.options = [MenuOption.make(-1, TextRef.of(&"prev"))]
	await ui.choose(paged)
	assert_eq(rng.main.trace().size(), 14, "有翻页按钮才进 38C2 轮询")
	for entry: RngTraceEntry in rng.main.trace():
		assert_eq(entry.tag, &"ui.menu.idle")
	assert_eq(script.remaining(), 0)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"ui.wait_unverified")


## DEC-CREW-ASSIGN-SCREEN：分配画面定总人数（含取消）同原版输数 AB2A 不取随机；
## 比例箭头同舰队“水手比例”1fea:F49D 菜单，每单位一次 R100。
func test_crew_assign_total_is_wait_free_and_ratio_arrow_polls() -> void:
	Diagnostics.clear()
	var rng: RngSet = RngSet.new()
	rng.main = GameRng.create_main(7)
	rng.main.set_trace(true)
	var script: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "pub.crew.assign", "choose": 12, "wait_units": 6},
			{"expect": "pub.crew.assign", "cancelled": true, "wait_units": 5},
			{
				"expect": "pub.crew.assign",
				"choose": CrewAssignSpec.ratio_answer(0, 1),
				"wait_units": 3
			}
		],
		fail_test
	)
	var ui: UiPort = UiPort.new(script, rng)
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(TextRef.ui("test.ship"))
	assert_eq((await ui.choose(spec)).value, 12)
	assert_true((await ui.choose(spec)).cancelled)
	assert_eq(rng.main.trace().size(), 0)
	await ui.choose(spec)
	assert_eq(rng.main.trace().size(), 3)
	assert_eq(script.remaining(), 0)
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		assert_ne(code, &"ui.wait_unverified")
