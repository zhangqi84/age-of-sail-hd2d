# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第一档（用户 2026-10-26 选定）：暴风观感（海面别压成墨黑、船看得清、海岸绘制图一起变暗）、
# 炮击可读性（粒子整体放大、命中时目标船横抖）。只动画面参数，规则与事件时序不变。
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


func test_light_overrides_merge_per_preset_without_touching_source() -> void:
	var presets: Dictionary = {"presets": {"storm": {"sun_energy": 0.45, "ambient_energy": 0.5}}}
	var merged: Dictionary = BattleLook.merged_presets(
		presets, {"storm": {"sun_energy": 0.8}, "night": {"sun_energy": 0.3}}
	)
	var storm: Hd2dLightPreset = Hd2dLightPreset.from_desc(merged, &"storm")
	assert_almost_eq(storm.sun_energy, 0.8, 0.001, "覆盖暴风太阳亮度")
	assert_almost_eq(storm.ambient_energy, 0.5, 0.001, "没写的字段沿用预设")
	var source: Dictionary = presets["presets"]["storm"]
	var energy: float = source["sun_energy"]
	assert_eq(energy, 0.45, "原表不改")
	assert_eq(BattleLook.merged_presets(presets, {}), presets, "没有覆盖时原样返回")


func test_battle_desc_softens_storm_water_and_lights_ships() -> void:
	var desc: Dictionary = Hd2dBattleView.merged_desc(Hd2dSceneDesc.new().scene(&"battle"), {})
	var water: Dictionary = Hd2dSceneDesc.section(desc, "water")
	assert_lt(Hd2dSceneDesc.number(water, "storm", 1.0), 1.0, "海战暴风海面只压一部分")
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.configure_water(water)
	terrain.set_weather(&"storm", 2, 6)
	assert_almost_eq(terrain._storm, terrain.water_look.storm, 0.001)
	terrain.set_weather(&"clear", 2, 3)
	assert_eq(terrain._storm, 0.0)
	terrain.set_light_tint(Color(0.5, 0.5, 0.5))
	assert_eq(terrain.light_tint, Color(0.5, 0.5, 0.5), "海岸绘制图建好时按它调色")
	var storm: Hd2dLightPreset = Hd2dLightPreset.from_desc(
		BattleLook.merged_presets(
			Hd2dSceneDesc.new().lights(), Hd2dSceneDesc.section(desc, "light_overrides")
		),
		&"storm"
	)
	var plain: Hd2dLightPreset = Hd2dLightPreset.from_desc(Hd2dSceneDesc.new().lights(), &"storm")
	assert_gt(storm.sun_energy, plain.sun_energy, "海战暴风比海上亮一些，船看得清")


## 打磨第 8 项：海战海面闪点比海上少、向逆光处收拢；参数套到海面材质上，海上视图不写时仍为 1、1。
func test_battle_water_sparks_are_sparser_than_sea() -> void:
	var desc: Dictionary = Hd2dBattleView.merged_desc(Hd2dSceneDesc.new().scene(&"battle"), {})
	var look: BattleWaterLook = BattleWaterLook.from_desc(Hd2dSceneDesc.section(desc, "water"))
	assert_lt(look.spark, 1.0, "闪点概率调低")
	assert_gt(look.spark_focus, 1.0, "向逆光处收拢")
	var plain: BattleWaterLook = BattleWaterLook.from_desc({})
	assert_eq(plain.spark, 1.0)
	assert_eq(plain.spark_focus, 1.0)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://game/views/hd2d/sea/runtime/hd2d_sea_water.gdshader")
	look.apply(material)
	var gain: float = material.get_shader_parameter("spark_gain")
	var focus: float = material.get_shader_parameter("spark_focus")
	assert_almost_eq(gain, look.spark, 0.0001)
	assert_almost_eq(focus, look.spark_focus, 0.0001)


func test_hit_shakes_target_and_returns_it_home() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	assert_gt(view.fx.particle_scale, 1.0, "粒子特效整体放大")
	assert_gt(view.fx.hit_shake, 0.0)
	var visible: Array[BattleUnit] = (
		(host.session.ctx.services.combat as CombatService).list_visible_units()
	)
	var target: BattleUnitLayer.Entry = view.unit_layer.entries[visible[1].id()]
	var home: Vector3 = target.root.position
	host.on_event(
		_event(
			&"combat.shot", {"attacker": visible[0].id(), "target": visible[1].id(), "damage": 5}
		)
	)
	await view.drain_events()
	for frame: int in 30:
		await get_tree().process_frame
	assert_false(target.busy, "抖完交还船只层")
	assert_almost_eq(target.root.position.x, home.x, 0.001, "回到原位")
	host.clear()


## 主导 10-27（#694 暴露的同类问题）：命中抖动途中船被击沉并移除，抖动不再写已释放的船节点，也不把沉没中的
## 船标回空闲。
func test_hit_shake_survives_target_sinking_mid_shake() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var visible: Array[BattleUnit] = (
		(host.session.ctx.services.combat as CombatService).list_visible_units()
	)
	var uid: int = visible[1].id()
	var target: BattleUnitLayer.Entry = view.unit_layer.entries[uid]
	view.fx._shake(uid)
	assert_true(target.busy, "开始抖动")
	view.unit_layer.sink(uid, 0.0)
	assert_false(view.unit_layer.entries.has(uid), "动画速度 0 的沉没立即移除")
	for frame: int in 30:
		await get_tree().process_frame
	assert_false(is_instance_valid(target.root), "船节点已释放")
	assert_true(target.busy, "已移除的船不再被标回空闲")
	host.clear()
