# 本机真实内容入口；摘要仅用于实现回归，不是原版 oracle。
extends SceneTree

const ROUTE_DRIVER: String = "res://tests/scenarios/route/route_driver.gd"

var scenario: Dictionary
var session: GameSession
var input: ScenarioInteraction
var snapshots: Array[Dictionary] = []
var failed: bool = false
var text_service: TextService
var text_issues: Array[Dictionary] = []
var text_keys: Dictionary = {}
var saved_state: Dictionary = {}
var saved_owner: GameState
var saved_rng: Dictionary = {}
var restore_verified: bool = false
var route_events: Array[Dictionary] = []
var advance_batches: Dictionary = {}
var constructed_start: Dictionary = {}
var constructed_audit: ConstructedRunAudit
var constructed_directory: String = ""
## 批量模式：NEWKOUKAI2_SCENARIO 指向目录时，在同一进程内依次运行其中全部场景，
## 减少 Godot 启停次数（macOS 每次启动都会抢占前台焦点）。
var batch_files: Array[String] = []
var batch_results: Array[String] = []
var batch_worst: int = 0
var generation: int = 0
## NEWKOUKAI2_VIEWS=hd2d|release 时挂上阶段视图（只投影事件），用于核对视图不影响规则。
var view_harness: ScenarioViewHarness
## 交给 ScenarioInteraction.hold；只有性能夹具设置。
var input_hold: Callable


func _initialize() -> void:
	var target: String = OS.get_environment("NEWKOUKAI2_SCENARIO")
	if DirAccess.dir_exists_absolute(target):
		var names: Array[String] = []
		for name: String in DirAccess.get_files_at(target):
			if name.ends_with(".json"):
				names.append(name)
		names.sort()
		for name: String in names:
			batch_files.append(target.path_join(name))
		if batch_files.is_empty():
			printerr("场景目录为空：" + target)
			quit(1)
			return
		next_batch.call_deferred()
		return
	run.call_deferred(target)


func next_batch() -> void:
	reset_run_state()
	run(batch_files[batch_results.size()])


func reset_run_state() -> void:
	if input != null and input.before_answer.is_connected(checkpoint):
		input.before_answer.disconnect(checkpoint)
	if session != null and session.events.emitted.is_connected(_event):
		session.events.emitted.disconnect(_event)
	generation += 1
	if is_instance_valid(view_harness):
		view_harness.detach()
		view_harness.queue_free()
	view_harness = null
	scenario = {}
	session = null
	input = null
	snapshots = []
	failed = false
	text_service = null
	text_issues = []
	text_keys = {}
	saved_state = {}
	saved_owner = null
	saved_rng = {}
	restore_verified = false
	route_events = []
	advance_batches = {}
	constructed_start = {}
	constructed_audit = null
	constructed_directory = ""


## 单个场景结束：单场景模式直接退出；批量模式记录结果后继续下一个。
func done(code: int) -> void:
	if batch_files.is_empty():
		quit(code)
		return
	batch_results.append("%s %d" % [batch_files[batch_results.size()].get_file(), code])
	print("SCENARIO_RESULT " + batch_results[-1])
	batch_worst = maxi(batch_worst, code)
	if batch_results.size() < batch_files.size():
		next_batch.call_deferred()
		return
	print("SCENARIO_BATCH " + JSON.stringify(batch_results))
	quit(batch_worst)


func run(filename: String) -> void:
	var run_generation: int = generation
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(filename))
	if not parsed is Dictionary:
		failure("脚本JSON无效：" + filename)
		return
	scenario = parsed
	var data: GameData = GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))
	if data == null:
		failure("内容包加载失败")
		return
	# 版本只作记录（#176）：内容变化是否影响玩法由检查点摘要判定，不因版本号不同拒绝运行。
	if scenario.get("data_version", data.data_version()) != data.data_version():
		print(
			(
				"SCENARIO_DATA_VERSION 冻结 %s，当前 %s"
				% [scenario.get("data_version"), data.data_version()]
			)
		)
	if scenario.get("mode", "") in ["route", "scholar"]:
		if scenario.mode == "route":
			await run_route(data, run_generation)
		else:
			var result: Dictionary = await ScholarScenario.new().run(data, scenario)
			print("SCENARIO_SCHOLAR " + JSON.stringify(result))
			var scholar_failures: Array = result.get("failures", ["missing_result"])
			done(0 if scholar_failures.is_empty() else 1)
		return
	var answers: Array[Dictionary] = []
	for item: Dictionary in scenario.get("answers", []):
		answers.append(item)
	input = ScenarioInteraction.new(
		answers,
		func(message: String) -> void:
			if run_generation == generation:
				failure(message),
		self
	)
	input.before_answer.connect(checkpoint)
	input.hold = input_hold
	session = GameSession.new(
		data, input, EventBus.new(), OS.get_environment("NEWKOUKAI2_DATA"), func() -> int: return 0
	)
	input.recording_end = _recording_end
	input.flow_context = func() -> FlowContext: return session.ctx
	if input.repair_pilot_enabled:
		input.repair_pilot = pilot_targets(scenario)
		print("SCENARIO_REPAIR pilot_targets %s" % [input.repair_pilot])
	input.battle_state = func() -> BattleState:
		var combat: CombatService = session.ctx.services.combat
		return combat._battle if combat != null else null
	session.events.emitted.connect(_event)
	view_harness = ScenarioViewHarness.from_environment(OS.get_environment("NEWKOUKAI2_VIEWS"))
	if view_harness != null:
		root.add_child(view_harness)
		view_harness.attach(session, OS.get_environment("NEWKOUKAI2_DATA"))
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, session.events)
	# 录制自原版三按钮单挑的应答（duel.attack/duel.defend）在 JSON 里写 "duel_rules": "classic"。
	var duel_rules: String = scenario.get("duel_rules", String(CombatService.DUEL_DECK))
	session.duel_rules = StringName(duel_rules)
	if not session.reset_title():
		failure("初始状态装配失败")
		return
	text_service = TextService.load_from(OS.get_environment("NEWKOUKAI2_DATA").path_join("text"))
	input.text_observer = inspect_text
	session.session_rng.main.seed_state = scenario.get("seed", 0)
	if scenario.get("origin", "") == "constructed_save":
		if not await prepare_constructed_start(data):
			return
	await GameFlow.run(session)
	if failed or run_generation != generation:
		return
	finish(data)


## 七份旧录制 JSON 和摘要保持原样，末尾取消仅是录制停止点。
## 显式走与平台退出相同的 owner 失效路径，保留活态供最后检查点读取。
func _recording_end() -> void:
	print("SCENARIO_RECORDING_END city_cancel")
	session.abandon_for_quit()


## 旧第二构造清单只冻结海战内单挑链，不包含败战终局画面。
## 正常GameFlow已采用败战结果进入ENDING才停止；不替换领域服务或吞掉CANCELLED。
func _recorded_duel_ending() -> void:
	if (
		failed
		or input == null
		or input.remaining() != 0
		or not input.mismatches.is_empty()
		or constructed_audit == null
		or not constructed_audit.errors(false, true, true).is_empty()
	):
		return
	var lost_duel: bool = false
	for event: Dictionary in constructed_audit.events:
		var payload: Dictionary = event["data"]
		if event["type"] == "combat.ended" and payload.get("result_code") == 7:
			lost_duel = true
	if not lost_duel:
		return
	print("SCENARIO_RECORDING_END secondduel_only ENDING result7")
	session.abandon_for_quit()


## #231 路线场景：由 RouteDriver 按步骤推进主线；摘要与 JSON 冻结的 expect 逐项比较。
func run_route(data: GameData, run_generation: int) -> void:
	# 推进器（或它依赖的脚本）编译失败时 RouteDriver.new 只报 SCRIPT ERROR 并中止本协程，
	# 不会走到 done()，进程一直挂到作业超时（12-08 l2-jia9 挂了两个多小时）。先确认能实例化，否则按失败退出。
	var driver_script: GDScript = load(ROUTE_DRIVER)
	if driver_script == null or not driver_script.can_instantiate():
		failure("推进器脚本加载失败（编译错误见上方 SCRIPT ERROR）：" + ROUTE_DRIVER)
		return
	var driver: RouteDriver = driver_script.new(scenario)
	var code: int = await driver.run(data, OS.get_environment("NEWKOUKAI2_DATA"))
	if run_generation != generation:
		return
	var summary: Dictionary = driver.summary()
	var digest: String = JSON.stringify(summary, "", true).sha256_text()
	print("SCENARIO_ROUTE_SUMMARY " + JSON.stringify(summary))
	print("SCENARIO_ROUTE_DIGEST %s %s" % [scenario.get("name"), digest])
	if code != 0:
		failure("路线未完成：" + JSON.stringify(summary["problems"]))
		return
	var expected: Dictionary = scenario.get("expect", {})
	var actual: Dictionary = JSON.parse_string(JSON.stringify(summary))
	for key: String in expected:
		if key == "digest":
			continue
		var actual_value: Variant = actual.get(key)
		if not EntrySelector._equal(expected[key], actual_value):
			failure("路线摘要 %s 不符：期望 %s，实际 %s" % [key, expected[key], actual_value])
			return
	if expected.get("digest", digest) != digest:
		failure("路线摘要散列不符：期望 %s，实际 %s" % [expected["digest"], digest])
		return
	done(0)


# #137批准6227319274：仅提供指定存档入口，仍由标题load正常装配活动会话。
func prepare_constructed_start(data: GameData) -> bool:
	var problem: String = constructed_start_error(scenario)
	if not problem.is_empty():
		failure(problem)
		return false
	var changes: Array[Dictionary] = []
	for change: Dictionary in scenario["setup"]:
		changes.append(change)
	var directory: String = (
		"user://m5a_constructed_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	var seed: int = scenario.get("construction_seed", 0)
	constructed_directory = directory
	# verify_fixture 只由 RC8 验证存档脚本（make_verify_saves.gd）设置，放行验证专用字段。
	var verify: bool = scenario.get("verify_fixture", false)
	constructed_start = await ConstructedSaveSetup.build(data, changes, directory, seed, verify)
	if constructed_start.get("error", FAILED) != OK:
		failure("构造存档失败：" + JSON.stringify(constructed_start))
		return false
	if (
		constructed_start.get("directory") != directory
		or constructed_start.get("slot_id") != "slot_01"
		or constructed_start.get("path") != directory.path_join("slot_01.json")
	):
		failure("构造存档返回入口与隔离目录不一致")
		return false
	session.save_store = SaveStore.new(UserDirSaveBackend.new(directory), data, session.events)
	constructed_audit = ConstructedRunAudit.new()
	constructed_audit.attach(session)
	print("SCENARIO_CONSTRUCTED_START " + JSON.stringify(constructed_start))
	return true


static func constructed_start_error(definition: Dictionary) -> String:
	if definition.get("origin", "") != "constructed_save":
		return ""
	if definition.get("constructed_audit_mode", "complete") not in ["complete", "secondduel_only"]:
		return "未知构造场景审计模式"
	var setup_value: Variant = definition.get("setup")
	if not setup_value is Array:
		return "构造存档必须给出setup清单"
	var setup: Array = setup_value
	for change: Variant in setup:
		if not change is Dictionary:
			return "setup每项必须为字段修改对象"
	var answers_value: Variant = definition.get("answers")
	if not answers_value is Array:
		return "构造存档必须从标题读取开始"
	var answers: Array = answers_value
	if answers.size() < 2:
		return "构造存档缺少标题与读取槽位应答"
	for index: int in 2:
		if not answers[index] is Dictionary:
			return "构造存档读取应答格式不符"
		var answer: Dictionary = answers[index]
		var expected: String = "app.title" if index == 0 else "app.load"
		if (
			answer.get("expect") != expected
			or answer.get("choose", -1) != 0
			or answer.get("cancelled", false)
		):
			return "构造存档必须选择标题读取与slot_01，不得绕过正常读取入口"
	return ""


func finish(data: GameData) -> void:
	if not text_issues.is_empty():
		failure("切片文案缺键或缺参：" + JSON.stringify(text_issues))
		return
	checkpoint(input.answer_index, "finished")
	if failed:
		return
	var requested: Array = scenario.get("checkpoints", [])
	if snapshots.size() != requested.size():
		failure("存在未到达的检查点")
		return
	if scenario.get("verify_restore", false) and not restore_verified:
		failure("未触发存档恢复一致性检查")
		return
	if input.remaining() != 0:
		failure("结束后仍有 %d 个未消费应答" % input.remaining())
		return
	if constructed_audit != null:
		var require_duel: bool = scenario.get("require_naval_duel", false)
		var duel_only: bool = (
			scenario.get("constructed_audit_mode", "complete") == "secondduel_only"
		)
		var problems: Array[String] = constructed_audit.errors(
			restore_verified, require_duel, duel_only
		)
		print("SCENARIO_CONSTRUCTED_AUDIT " + JSON.stringify(constructed_audit.events))
		if not problems.is_empty():
			failure("构造场景路径未完成：" + JSON.stringify(problems))
			return
	if scenario.get("route_audit", false):
		print(
			(
				"SCENARIO_ROUTE_AUDIT "
				+ JSON.stringify(
					{
						"ports": route_ports(),
						"events": route_events,
						"advance_batches": advance_batches
					}
				)
			)
		)
	print(
		JSON.stringify(
			{
				"name": scenario.get("name"),
				"data_version": data.data_version(),
				"provenance": scenario.get("provenance", "非原版 oracle，首次人工确认"),
				"snapshots": snapshots,
				"text_keys": text_keys.size(),
				"restore_verified": restore_verified,
				"text_issues": text_issues
			}
		)
	)
	if view_harness != null:
		print("SCENARIO_VIEWS " + JSON.stringify(view_harness.seen))
		if view_harness.resolver.strict:
			print("SCENARIO_ART_STRICT " + JSON.stringify(view_harness.resolver.strict_report()))
		# M7-17：HD-2D 占位（灰盒、剪影）只记 warn，严格报告里看不到；单列出来才算完整的缺图清单。
		var gaps: Array[Dictionary] = []
		for issue: Dictionary in Diagnostics.history():
			if issue["code"] in [&"view.hd2d_placeholder", &"view.hd2d_scene_missing"]:
				gaps.append({"code": issue["code"], "data": issue.get("data", {})})
		print("SCENARIO_VIEW_GAPS " + JSON.stringify(gaps))
	cleanup_constructed()
	done(0)


func checkpoint(index: int, expected: String) -> void:
	if failed:
		return
	if not input.repair_path.is_empty():
		input.repair_digests[index] = state_digest(session.ctx.state)
		return
	for entry: Dictionary in scenario.get("checkpoints", []):
		var after: int = entry.get("after", -1)
		if after != index:
			continue
		if snapshots.any(func(row: Dictionary) -> bool: return row["after"] == index):
			continue
		if not verify_checkpoint(entry):
			return
		var digest: String = state_digest(session.ctx.state)
		var state: GameState = session.ctx.state
		var fleet: Fleet = state.player_fleet()
		var inventory_rows: Array[Dictionary] = []
		for inventory: ShipInventory in state.inventories:
			inventory_rows.append(inventory.to_dict())
		snapshots.append(
			{
				"after": index,
				"digest": digest,
				"calendar": state.calendar.to_dict(),
				"port": state.world.current_port_id,
				"player": state.player.to_dict(),
				"fleet": fleet.to_dict() if fleet != null else {},
				"inventories": inventory_rows,
				"rng":
				{
					"main": state.rng.main.seed_state,
					"story": state.rng.story.seed_state,
					"ext": state.rng.ext.seed_state
				}
			}
		)
		if scenario.get("route_audit", false):
			snapshots[-1]["ports"] = route_ports()
			snapshots[-1]["advance_batches"] = advance_batches.duplicate()
			print("SCENARIO_CHECKPOINT " + JSON.stringify(snapshots[-1]))
		if entry.get("digest", "") != "" and entry["digest"] != digest:
			failure("检查点 %d 摘要不符：期望 %s，实际 %s" % [index, entry["digest"], digest])
	print("SCENARIO_STEP %d %s" % [index, expected])


## 摘要只覆盖玩法状态；数据版本是元数据，不参与（#176）。
static func state_digest(state: GameState) -> String:
	var snapshot: Dictionary = state.to_dict()
	var stored: Dictionary = snapshot.get("meta", {})
	var meta: Dictionary = stored.duplicate()
	meta.erase("data_version")
	snapshot["meta"] = meta
	return JSON.stringify(snapshot, "", true).sha256_text()


func failure(message: String) -> void:
	if failed:
		return
	failed = true
	var index: int = input.answer_index if input != null else 0
	printerr("场景 %s 应答 %d：%s" % [scenario.get("name", "?"), index, message])
	if input != null and not input.repair_path.is_empty():
		dump_repair(message)
	cleanup_constructed()
	done(1)


func _event(event: GameEvent) -> void:
	if event.type == &"combat.move_preview" and input != null:
		input.move_preview = event.data
	if (
		event.type == &"app.phase_changed"
		and event.data.get("phase") == GameFlow.Phase.ENDING
		and scenario.get("origin", "") == "constructed_save"
		and scenario.get("constructed_audit_mode", "") == "secondduel_only"
	):
		_recorded_duel_ending()

	if scenario.get("route_audit", false):
		if event.type == &"time.tick":
			var source: String = str(event.data.get("source", ""))
			advance_batches[source] = advance_batches.get(source, 0) + 1
		elif (
			event.type
			in [&"world.port_discovered", &"voyage.departed", &"voyage.arrived", &"city.door"]
		):
			var row: Dictionary = {
				"type": event.type,
				"data": event.data,
				"after": input.answer_index,
				"calendar": session.ctx.state.calendar.to_dict()
			}
			var fleet: Fleet = session.ctx.state.player_fleet()
			if fleet != null:
				row["position"] = [fleet.world_x, fleet.world_y]
			route_events.append(row)
			print("SCENARIO_ROUTE_EVENT " + JSON.stringify(row))
	if scenario.get("verify_restore", false):
		if event.type == &"persist.saved" and event.data.get("slot") == "slot_01":
			# 比较基准来自保存瞬间的活动内存；回读payload会掩盖序列化丢字段。
			saved_owner = session.ctx.state
			saved_state = normalized(session.ctx.state.to_dict())
			saved_rng = rng_snapshot()
		elif (
			event.type == &"app.phase_changed"
			and event.data.get("phase") == GameFlow.Phase.SEA
			and not saved_state.is_empty()
			and session.ctx.state != saved_owner
		):
			restore_verified = (
				EntrySelector._equal(saved_state, normalized(session.ctx.state.to_dict()))
				and EntrySelector._equal(saved_rng, rng_snapshot())
			)
			if not restore_verified:
				failure("读档adopt后、环境准备前完整状态或三个随机流与保存时内存不同")
	if event.type == &"app.game_started" and event.data.get("hero") != scenario.get("hero"):
		failure("选定主角与脚本hero不符")


func rng_snapshot() -> Dictionary:
	var rng: RngSet = session.ctx.rng
	return {"main": rng.main.seed_state, "story": rng.story.seed_state, "ext": rng.ext.seed_state}


func inspect_text(ref: TextRef) -> void:
	text_keys[String(ref.id)] = true
	var displayed: TextRef = PresentationRefs.resolve(ref, session.ctx.state, session.data)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text_service.set_locale(locale)
		var before: int = Diagnostics.history().size()
		text_service.format(displayed)
		for issue: Dictionary in Diagnostics.history().slice(before):
			if (
				issue["code"]
				in [
					&"text.missing",
					&"text.variant_missing",
					&"text.argument_missing",
					&"text.argument_type",
					&"text.reference_cycle"
				]
			):
				text_issues.append({"ref": ref.id, "locale": locale, "issue": issue})


static func normalized(state: Dictionary) -> Dictionary:
	# 容器顺序不是业务值；其余字段全部保留，数字叶子按JSON语义比较。
	var copy: Dictionary = state.duplicate(true)
	var story: Dictionary = copy.get("story", {})
	var slots: Array = story.get("runtime_slots", [])
	slots.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (
				str(a.get("bank")) + ":" + str(a.get("name"))
				< str(b.get("bank")) + ":" + str(b.get("name"))
			)
	)
	return copy


# T7：断言只观察真实活动状态，不提供任何状态覆写入口。
## 修复录制的靠港自动驾驶：每次入港确认后第一个 port≥0 的检查点就是该段目标港；缺失时报错不猜。
func pilot_targets(definition: Dictionary) -> Array[int]:
	var targets: Array[int] = []
	var answers: Array = definition.get("answers", [])
	var checkpoints: Array = definition.get("checkpoints", [])
	for index: int in answers.size():
		var row: Dictionary = answers[index]
		if row.get("expect", "") != "confirm:ui:voyage.enter_port":
			continue
		var port: int = -1
		for entry: Dictionary in checkpoints:
			var after: int = entry.get("after", -1)
			var candidate: int = entry.get("port", -1)
			if after > index and candidate >= 0:
				port = candidate
				break
		if port < 0:
			failure("靠港自动驾驶：第 %d 条入港确认之后没有带 port 的检查点" % index)
			return []
		targets.append(port)
	return targets


## 修复录制结果：新应答、旧新序号映射与逐步摘要，由 tools 侧脚本写回场景 JSON。
func dump_repair(message: String) -> void:
	var file: FileAccess = FileAccess.open(input.repair_path, FileAccess.WRITE)
	if file == null:
		printerr("修复录制输出失败：" + input.repair_path)
		return
	file.store_string(
		JSON.stringify(
			{
				"message": message,
				"answers": input.repaired,
				"map": input.repair_map,
				"digests": input.repair_digests,
				"consumed": input.repair_consumed,
				"remaining": input.remaining()
			}
		)
	)
	file.close()


func verify_checkpoint(entry: Dictionary) -> bool:
	var state: GameState = session.ctx.state
	if entry.has("port") and state.world.current_port_id != entry.get("port", -1):
		failure("检查点港口不符：期望 %s，实际 %s" % [entry.port, state.world.current_port_id])
		return false
	var expected_known: Dictionary = entry.get("known", {})
	for identifier: String in expected_known:
		var location: PortLocation = LookoutFlow.find_port(state, identifier.to_int())
		if location == null or location.known != expected_known.get(identifier, false):
			failure("检查点已知港状态不符：" + identifier)
			return false
	return true


func route_ports() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for identifier: int in [0, 1, 26]:
		var location: PortLocation = LookoutFlow.find_port(session.ctx.state, identifier)
		var definition: PortDef = session.data.port(identifier)
		var map: CityMapDef = session.data.city_map(identifier)
		var doors: Array[Dictionary] = []
		for door: Dictionary in map.doors:
			var x: int = door.get("x", 255)
			var y: int = door.get("y", 255)
			var position: Vector2i = Vector2i(x, y)
			if position == Vector2i(255, 255):
				continue
			var resolved: int = CityMapRules.door_at(map, position)
			if resolved != door.get("building_id", -1):
				failure("门解析不符：港 %d，门 %s" % [identifier, position])
			doors.append({"building_id": resolved, "x": position.x, "y": position.y})
		rows.append(
			{
				"id": identifier,
				"nation": location.nation_id,
				"known": location.known,
				"world": [definition.world_x, definition.world_y],
				"map": map.map_id,
				"tileset": map.tileset_id,
				"doors": doors
			}
		)
	return rows


# 仅清理由本进程创建的单层隔离存档目录，不遍历用户其他路径。
func cleanup_constructed() -> void:
	if not constructed_directory.begins_with("user://m5a_constructed_%d_" % OS.get_process_id()):
		return
	var directory: DirAccess = DirAccess.open(constructed_directory)
	if directory == null:
		return
	for filename: String in directory.get_files():
		directory.remove(filename)
	DirAccess.remove_absolute(constructed_directory)
	constructed_directory = ""
