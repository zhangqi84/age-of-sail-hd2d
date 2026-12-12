# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：海战打磨第 11 项（hd2d-battle.md §3 combat.ship_sunk“船倾斜下沉，气泡与漩涡，残骸漂浮”）：先横倾再船头
# 扎下、水面漂起残骸；用户 2026-10-31 小改：不放漩涡，船身周围冒泡沫与水花，船上烟火跟着船一起沉下收掉。
# 只是画面：残骸与水花按船号散列，不碰规则随机。
extends GutTest


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func _host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = 1.0
	host.on_event(_event(&"combat.started"))
	return host


func test_desc_defaults_keep_old_sink_and_battle_json_turns_it_on() -> void:
	var plain: BattleSinkFx = BattleSinkFx.from_desc({})
	assert_almost_eq(plain.seconds, 1.1, 0.0001, "不写 sink 段时与旧演出同长")
	assert_eq(plain.heel_share, 0.0, "旧演出不分段")
	assert_eq(plain.debris, 0, "旧演出没有残骸")
	assert_false(plain.smoke_follow, "旧演出烟火立即摘掉")
	assert_eq(plain.splashes, 0)
	assert_gt(plain.vortex_alpha, 0.0, "旧演出放漩涡")
	var desc: Dictionary = Hd2dBattleView.merged_desc(Hd2dSceneDesc.new().scene(&"battle"), {})
	var look: BattleSinkFx = BattleSinkFx.from_desc(Hd2dSceneDesc.section(desc, "sink"))
	assert_gt(look.heel_share, 0.0, "先横倾")
	assert_gt(look.pitch_degrees, plain.pitch_degrees, "船头扎得更深")
	assert_gt(look.debris, 0, "有残骸")
	assert_true(look.smoke_follow, "烟火跟着船沉下")
	assert_eq(look.vortex_alpha, 0.0, "不放漩涡")
	assert_gt(look.splashes, 0, "冒水花")
	assert_gt(look.foam_cells, 0.0, "铺白沫")


func test_debris_is_deterministic_per_ship_and_frees_itself() -> void:
	var look: BattleSinkFx = BattleSinkFx.new()
	look.debris = 5
	look.debris_seconds = 0.3
	var parent: Node3D = Node3D.new()
	add_child_autofree(parent)
	var first: Array[Sprite3D] = look.spawn_debris(parent, Vector3.ZERO, 2.0, 7, 2.5, 0.0, 1.0)
	var second: Array[Sprite3D] = look.spawn_debris(parent, Vector3.ZERO, 2.0, 7, 2.5, 0.0, 1.0)
	var other: Array[Sprite3D] = look.spawn_debris(parent, Vector3.ZERO, 2.0, 8, 2.5, 0.0, 1.0)
	assert_eq(first.size(), 5)
	for index: int in first.size():
		assert_eq(first[index].position, second[index].position, "同一艘船同一摆法")
		assert_eq(first[index].texture, second[index].texture)
	var same: bool = true
	for index: int in first.size():
		same = same and first[index].position.is_equal_approx(other[index].position)
	assert_false(same, "不同的船摆法不同")
	assert_true(
		look.spawn_debris(parent, Vector3.ZERO, 2.0, 7, 2.5, 0.0, 0.0).is_empty(), "动画速度 0 不放残骸"
	)
	assert_eq(BattleSinkFx.debris_textures().size(), 5, "断木板、断桅杆、木桶、木箱、破帆")
	BattleSinkFx.warm()
	assert_eq(BattleSinkFx.debris_textures().size(), 5, "已画好时再预画不重复")
	await get_tree().create_timer(0.6).timeout
	for sprite: Sprite3D in first:
		assert_false(is_instance_valid(sprite), "漂完自己释放")


func test_sinking_ship_heels_first_takes_smoke_down_and_churns_water() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var ship: BattleUnit = visible[1]
	ship.durability = ship.max_durability / 5
	view.refresh()
	assert_true(view.fx.damage_effects(ship.id()).has("damage_smoke"), "沉没前在冒烟")
	var entry: BattleUnitLayer.Entry = view.unit_layer.entries[ship.id()]
	var model: Node3D = entry.ship
	var look: BattleSinkFx = view.fx.sink_look
	var kinds: int = BattleSinkFx.debris_textures().size()
	assert_eq(_primed(view), kinds, "开战时每种残骸各放一个几乎透明的预热精灵")
	await get_tree().create_timer(0.3).timeout
	assert_eq(_primed(view), 0, "预热精灵画几帧就释放")
	ship.durability = 0
	host.on_event(_event(&"combat.ship_sunk", {"id": ship.id()}))
	var started: int = Time.get_ticks_msec()
	var drained: Array[int] = []
	var drain: Callable = func() -> void:
		await view.drain_events()
		drained.append(Time.get_ticks_msec() - started)
	drain.call()
	await get_tree().process_frame
	await get_tree().process_frame
	# 漩涡是带峰值不透明度（meta alpha）的序列帧；10-31 起不放。
	for child: Node in view.fx.get_children():
		assert_false(child is Sprite3D and child.has_meta(&"alpha"), "不放漩涡")
	await get_tree().create_timer(look.seconds * look.heel_share * 0.9).timeout
	assert_lt(model.rotation.z, deg_to_rad(-look.heel_degrees * 0.5), "第一段已横倾")
	assert_lt(model.rotation.x, deg_to_rad(look.pitch_degrees * 0.2), "船头还没扎下去")
	assert_true(view.fx.damage_effects(ship.id()).is_empty(), "烟火不再按受损外观刷新")
	var sinking_smoke: int = 0
	for child: Node in model.get_children():
		if child.has_meta(&"loop"):
			sinking_smoke += 1
	assert_gt(sinking_smoke, 0, "烟火挂到船身上跟着沉下")
	var lingering: int = 0
	var debris: int = 0
	var splashes: int = 0
	for child: Node in view.fx.get_children():
		if child.has_meta(&"loop"):
			lingering += 1
		if child.name.begins_with("SinkDebris"):
			debris += 1
		if child.name.begins_with("SinkSplash"):
			splashes += 1
	assert_eq(lingering, 0, "海面上不留烟火")
	assert_eq(debris, look.debris, "残骸已放下")
	assert_gt(splashes, 0, "船身周围已冒起水花")
	while drained.is_empty():
		await get_tree().process_frame
	assert_lt(drained[0], int(look.seconds * 1000.0) - 200, "事件队列不等船沉完，玩家可以接着下令")
	assert_gt(drained[0], int(look.blocking() * 700.0), "等到船身大半沉下")
	assert_true(view.unit_layer.has_unit(ship.id()), "船还在背景里下沉")
	await get_tree().create_timer(look.seconds - look.blocking() + 0.3).timeout
	assert_false(view.unit_layer.has_unit(ship.id()), "沉完后移除")
	host.clear()


func _primed(view: Hd2dBattleView) -> int:
	var count: int = 0
	for child: Node in view.fx.get_children():
		if child.name.begins_with("DebrisPrime"):
			count += 1
	return count
