# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE、ACC-X-SAVE-RECOVER
# #293 独立真实内容场景；构造入口状态，非自然开局、非原版运行 oracle。
class_name ScholarScenario
extends RefCounted

var failures: Array[String] = []


func record_failure(message: String) -> void:
	failures.append(message)


func check(condition: bool, message: String) -> void:
	if not condition:
		record_failure(message)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


## 完整比较不忽略字段；仅在失败时列出精确的叶节点路径用于诊断。
static func differences(before: Variant, after: Variant, path: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if EntrySelector._equal(before, after):
		return result
	if before is Dictionary and after is Dictionary:
		var left: Dictionary = before
		var right: Dictionary = after
		var keys: Array = left.keys()
		for key: Variant in right:
			if not keys.has(key):
				keys.append(key)
		for key: Variant in keys:
			result.append_array(differences(left.get(key), right.get(key), path + "/" + str(key)))
	elif before is Array and after is Array:
		var left: Array = before
		var right: Array = after
		if left.size() != right.size():
			result.append({"path": path, "before": before, "after": after})
		else:
			for index: int in left.size():
				result.append_array(differences(left[index], right[index], path + "/" + str(index)))
	else:
		result.append({"path": path, "before": before, "after": after})
	return result


func run(data: GameData, definition: Dictionary) -> Dictionary:
	failures.clear()
	var discovery_text: String = definition.get("discovery", "")
	var hero_text: String = definition.get("hero", "")
	var port_text: String = definition.get("collector_port", "")
	var discovery_key: StringName = StringName(discovery_text)
	var hero_key: StringName = StringName(hero_text)
	var port_key: StringName = StringName(port_text)
	var expected_reward: int = definition.get("expected_reward", 0)
	var answers: Array[Dictionary] = [
		show_answer(),
		{"expect": "world.collector", "choose": 0},
		show_answer(),
		{"expect": "confirm:ui:world.confirm", "choose": 1},
		show_answer(),
		{"expect": "world.collector", "cancelled": true},
		show_answer(),
		{"expect": "world.discovery_card"},
		show_answer(),
		{"expect": "world.collector", "choose": 1},
		show_answer(),
		{"expect": "world.discovery.report", "choose": data.id_of(discovery_key)},
		show_answer(),
		{"expect": "world.collector", "cancelled": true}
	]
	var input: ScriptedInteraction = ScriptedInteraction.new(answers, record_failure)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	session.session_rng.main.seed_state = definition.seed
	if not session.reset_title():
		return {"failures": ["template_initialization"], "restore_verified": false}
	check(NewGameFlow.commit(session).kind == FlowResult.Kind.OK, "新游戏初始化")
	var ctx: FlowContext = session.ctx
	check(ctx.state.player.hero_id == data.id_of(hero_key), "若昂身份")
	var port_id: int = data.id_of(port_key)
	ctx.state.world.current_port_id = port_id
	# 经真实日入口建立去重标记，保持与读档事务采用当日后的完整状态一致。
	await ctx.services.story.run_sea_day_entry(ctx)
	var world: WorldService = ctx.services.world
	var site: DiscoveryState = world.discovery(data.id_of(discovery_key))
	if site == null or ctx.state.player_fleet() == null:
		return {"failures": ["scenario_preconditions"], "restore_verified": false}
	site.excluded = false
	site.discovered = false
	site.reported = false
	# 仅场景夹具写入，不作为生产给予玩家舰船的规则。
	var ship_record: Dictionary = SyntheticData.record("Ship")
	ship_record.merge({"slot": 0, "uid": 900001, "type_id": 0}, true)
	var inventory_record: Dictionary = SyntheticData.record("ShipInventory")
	inventory_record.merge({"slot": 0, "uid": 900002, "ship_uid": 900001, "food": 100}, true)
	var descriptor: FleetShip = FleetShip.new()
	descriptor.uid = 900003
	descriptor.ship_uid = 900001
	descriptor.ship_link = "ship"
	descriptor.activity = 1
	ship_record["slot"] = ctx.state.ships.size()
	ctx.state.ships.append(Ship.from_dict(ship_record))
	ctx.state.inventories.append(ShipInventory.from_dict(inventory_record))
	ctx.state.player_fleet().ships.append(descriptor)
	ctx.state.meta.next_uid = 900004
	var money: int = ctx.state.player.money
	await PortFlow.default_facility(ctx, port_id, 7)
	check(ctx.state.notables[0].contract_condition_4, "建筑7接契约")
	var landing: LandingFlow = LandingFlow.new(ctx, world, site.id, 1)
	await landing.search()
	check(site.discovered, "搜索流程实际产生发现")
	await PortFlow.default_facility(ctx, port_id, 7)
	check(site.reported, "建筑7实际报告")
	check(ctx.state.player.money == money + expected_reward, "真实难度奖励")
	check(input.remaining() == 0, "全部脚本输入已消费")
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data)
	session.timestamp_clock = func() -> int: return 1
	check(SaveEntryFlow.write(session, "slot_01", &"manual", &"port") == OK, "保存")
	var expected: Dictionary = ctx.state.to_dict()
	ctx.state.player.money = 1
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	check(loaded.error == OK, "加载")
	var restored: bool = SaveEntryFlow.adopt_loaded(session, loaded)
	check(restored, "采用完整读档事务")
	var restore_verified: bool = (
		restored and EntrySelector._equal(expected, session.ctx.state.to_dict())
	)
	check(restore_verified, "完整状态及随机回读一致")
	var result: Dictionary = {
		"name": definition.name,
		"origin": definition.origin,
		"hero_id": session.ctx.state.player.hero_id,
		"discovery_id": site.id,
		"contract": session.ctx.state.notables[0].contract_condition_4,
		"reported": session.ctx.state.discoveries[site.id].reported,
		"reward": expected_reward,
		"restore_verified": restore_verified,
		"restore_differences": differences(expected, session.ctx.state.to_dict()),
		"failures": failures,
		"state_digest": JSON.stringify(expected, "", true).sha256_text()
	}
	var expected_result: Dictionary = definition.get("expect", {})
	for key: String in expected_result:
		check(
			result.has(key) and EntrySelector._equal(result[key], expected_result[key]),
			"expect:" + key
		)
	result["failures"] = failures.duplicate()
	return result
