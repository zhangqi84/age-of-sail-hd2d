# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第二档“受损外观”（用户 2026-10-26 选定）：耐久低于 damage.wear_percent 起船体烧出焦黑斑块，
# 越低越重；满耐久不挂；帆、旗、缆绳保持原色（用户 2026-10-27 定）。只是画面，只读 BattleUnit.durability。
extends GutTest


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func test_low_durability_ships_get_scorch_overlay() -> void:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	var combat: CombatService = battle_session.services.combat
	combat._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var visible: Array[BattleUnit] = combat.list_visible_units()
	visible[0].max_durability = 100
	visible[0].durability = 100
	visible[1].max_durability = 100
	visible[1].durability = 20
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, ArtResolver.new())
	host.speed = 1.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	view.refresh()
	assert_gt(view.fx.wear_from, 0.0)
	var healthy: BattleUnitLayer.Entry = view.unit_layer.entries[visible[0].id()]
	var hurt: BattleUnitLayer.Entry = view.unit_layer.entries[visible[1].id()]
	if hurt.ship.model == null:
		pending("船模素材不可用")
		host.clear()
		return
	assert_null(healthy.wear, "满耐久不挂受损层")
	assert_not_null(hurt.wear, "低耐久挂上焦黑斑块")
	var amount: float = hurt.wear.get_shader_parameter("wear")
	assert_gt(amount, 0.5, "耐久 20% 时受损较重")
	var scorched: int = 0
	var spared: int = 0
	for node: Node in hurt.ship.model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node
		for index: int in mesh_node.mesh.get_surface_count():
			var material: Material = mesh_node.get_surface_override_material(index)
			if material == null:
				material = mesh_node.mesh.surface_get_material(index)
			var burnt: bool = BattleUnitLayer.is_scorched(material, hurt.wear)
			if material.resource_name in BattleUnitLayer.SPARED_MATERIALS:
				assert_false(burnt, "帆、旗、缆绳不烧：%s" % material.resource_name)
				spared += 1
			elif burnt:
				if BattleUnitLayer.RigDamage.is_damage_material(material):
					assert_null(material.next_pass, "裁切破损材质已折叠焦黑，不应挂第二遍 next_pass")
				scorched += 1
	assert_gt(scorched, 0, "船体挂上焦黑斑块")
	assert_gt(spared, 0, "船模有帆面，且保持原色")
	view.unit_layer.set_wear(visible[1].id(), 0.6)
	var again: int = 0
	for node: Node in hurt.ship.model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node
		for index: int in mesh_node.mesh.get_surface_count():
			var material: Material = mesh_node.get_surface_override_material(index)
			if BattleUnitLayer.is_scorched(material, hurt.wear):
				again += 1
	assert_eq(again, scorched, "再次调用只改深浅，不重复复制材质")
	host.clear()
