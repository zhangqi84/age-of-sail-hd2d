# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V5（BattleHexProjection、BattleUnitLayer、格子贴花、BattleFxPlayer、
# 演出不改状态不抽随机、动画速度 0 立即完成）；审计 COMBAT-1/2/3/4/6、HD2D-1、ART-3。
extends GutTest


func combat_host() -> CombatViewHost:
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
	return host


func started(host: CombatViewHost) -> Hd2dBattleView:
	host.on_event(event(&"combat.started"))
	return host.battle as Hd2dBattleView


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func fingerprint(host: CombatViewHost) -> String:
	var state: GameState = host.session.ctx.state
	var combat: CombatService = host.session.ctx.services.combat
	var parts: Array[String] = [
		JSON.stringify(state.to_dict()),
		str(state.rng.main.seed_state),
		str(state.rng.story.seed_state),
		str(state.rng.ext.seed_state)
	]
	for unit: BattleUnit in combat.list_visible_units():
		parts.append(
			"%d:%s:%d:%d" % [unit.ship_uid, unit.position, unit.direction, unit.durability]
		)
	return "|".join(parts).sha256_text()


func test_projection_round_trips_every_cell_and_follows_neighbors() -> void:
	var hex: BattleHexProjection = BattleHexProjection.new(2.5)
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var cell: Vector2i = Vector2i(x, y)
			assert_eq(hex.cell_at(hex.center(cell)), cell)
			# 六边形角内侧一点仍属本格（格线与拾取一致）。
			for corner: Vector3 in hex.corners(cell):
				var inside: Vector3 = corner.lerp(hex.center(cell), 0.05)
				if hex.cell_at(inside) != cell:
					fail_test("角内侧点越格：%s" % cell)
					return
	for direction: int in 6:
		var from: Vector2i = Vector2i(9, 9)
		var to: Vector2i = CombatGeometry.neighbor(from, direction)
		assert_eq(BattleHexProjection.step_direction(from, to), direction)
		var delta: Vector2 = hex.center_2d(to) - hex.center_2d(from)
		assert_almost_eq(
			BattleHexProjection.heading(direction).angle_to(delta), 0.0, 0.0001, "船头指向邻格"
		)
		# 船模船头 +X 绕 Y 转 yaw 后指向 heading。
		var bow: Vector3 = Basis(Vector3.UP, BattleHexProjection.yaw(direction)) * Vector3.RIGHT
		assert_almost_eq(Vector2(bow.x, bow.z).angle_to(delta), 0.0, 0.0001)


func test_terrain_fields_follow_battle_classes() -> void:
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	var open_sea: Dictionary = BattleTerrainFields.fields_for(classes, 2.5)
	var open_land: bool = open_sea["any_land"]
	assert_false(open_land)
	for y: int in range(10, 20):
		for x: int in range(30, 40):
			classes[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	var island: Dictionary = BattleTerrainFields.fields_for(classes, 2.5)
	var island_land: bool = island["any_land"]
	assert_true(island_land)
	var hmap: Image = island["hmap"]
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + BattleTerrain.MARGIN * 2
	assert_eq(hmap.get_size(), grid * BattleTerrain.FINE + Vector2i.ONE)
	var land_px: Vector2i = (Vector2i(35, 15) + BattleTerrain.MARGIN) * BattleTerrain.FINE
	var sea_px: Vector2i = (Vector2i(10, 40) + BattleTerrain.MARGIN) * BattleTerrain.FINE
	var land_h: Color = hmap.get_pixelv(land_px)
	var sea_h: Color = hmap.get_pixelv(sea_px)
	assert_gt(land_h.r8 * 256 + land_h.g8, sea_h.r8 * 256 + sea_h.g8, "岛上高于海面")
	# 离岸越远越高（效果图第四轮的岸后山坡）：岛心高于岸边一格处。
	var height: Image = island["height"]
	var middle: float = height.get_pixelv(land_px).r
	var edge_px: Vector2i = (Vector2i(31, 15) + BattleTerrain.MARGIN) * BattleTerrain.FINE
	assert_gt(middle, height.get_pixelv(edge_px).r, "内陆起伏高于岸边")


func test_terrace_profile_has_cliff_terrace_and_hills() -> void:
	var land: Dictionary = {"profile": "terrace"}
	var point: Vector2 = Vector2(7.0, 11.0)
	var shore: float = BattleTerrainFields.terrace_height(0.1, point, land)
	var cliff_top: float = BattleTerrainFields.terrace_height(1.3, point, land)
	var terrace_end: float = BattleTerrainFields.terrace_height(3.9, point, land)
	var hills: float = BattleTerrainFields.terrace_height(9.0, point, land)
	assert_gt(cliff_top - shore, 1.5, "岩岸陡坎：一格内升起约一格高")
	assert_lt(absf(terrace_end - cliff_top), 1.5, "台地平缓")
	assert_gt(hills - terrace_end, 3.0, "山坡逐级升高")
	# 陡坎收窄到半格（用户 2026-10-24：34° 俯角下靠地形补层次）。
	var narrow: Dictionary = {"profile": "terrace", "cliff_from": 0.25, "cliff_to": 0.75}
	var below: float = BattleTerrainFields.terrace_height(0.0, point, narrow)
	var above: float = BattleTerrainFields.terrace_height(1.1, point, narrow)
	var top: float = BattleTerrainFields.terrace_height(1.6, point, narrow)
	assert_gt(above - below, 1.5, "半格陡坎在一格内升完")
	assert_lt(absf(top - above), 0.6, "陡坎以上就是台地")
	# 第二道坎：step_at 处再升 step_height。
	var second: Dictionary = {"profile": "terrace", "step_at": 2.5, "step_height": 2.0}
	var before: float = BattleTerrainFields.terrace_height(2.2, point, second)
	var after: float = BattleTerrainFields.terrace_height(3.4, point, second)
	assert_gt(after - before, 1.5, "第二道坎升起一层台地")
	var color: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	color.set_pixel(0, 0, Color(0.2, 0.2, 0.2, 0.6))
	var green: Color = BattleTerrain.recolored(color, Color("6f8a3a")).get_pixel(0, 0)
	assert_almost_eq(green.g, Color("6f8a3a").g, 0.01)
	assert_almost_eq(green.a, 0.6, 0.01, "A 通道是岩地参数，不动")


func test_water_grade_darkens_sea_and_town_sits_inland() -> void:
	var blue: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	blue.set_pixel(0, 0, Color("1b48b6", 0.5))
	var graded: Color = BattleTerrain.graded(blue, Vector3(0.2, 0.8, 0.3)).get_pixel(0, 0)
	assert_lt(graded.b, 0.6, "压暗蓝色")
	assert_almost_eq(graded.a, 0.5, 0.01, "A 通道是别的参数，不动")
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	for y: int in BattleMap.HEIGHT:
		for x: int in range(30, BattleMap.WIDTH):
			classes[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.projection = BattleHexProjection.new(2.5)
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + BattleTerrain.MARGIN * 2
	terrain.region = Rect2(Vector2(-BattleTerrain.MARGIN) * 2.5, Vector2(grid) * 2.5)
	var fields: Dictionary = BattleTerrainFields.fields_for(classes, 2.5)
	terrain._height = fields["height"]
	terrain._inland = fields["inland"]
	var town: BattleShoreTown = BattleShoreTown.new()
	add_child_autofree(town)
	var desc: Dictionary = (
		Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"battle"), "town").duplicate()
	)
	desc["layout"] = "scatter"
	town.build(terrain, desc, &"south_europe", null)
	assert_gt(town.count, 20, "岸后摆了房屋")
	assert_eq(town.points.size(), town.count)
	for point: Vector2 in town.points:
		assert_true(terrain.inland_cells(point) >= 0.9, "房屋不在水上或沙滩：%s" % point)
	# 聚成小镇：房屋都在某个镇心半径内。
	var clustered: BattleShoreTown = BattleShoreTown.new()
	add_child_autofree(clustered)
	var cluster_desc: Dictionary = desc.duplicate()
	cluster_desc.merge({"layout": "cluster", "clusters": 2, "radius_cells": 4.0}, true)
	clustered.build(terrain, cluster_desc, &"south_europe", null)
	assert_gt(clustered.count, 5, "镇里有房屋")
	assert_lt(clustered.count, town.count, "聚成小镇比沿岸散布少")
	# 陡坎岩壁：沿离岸 0.3 格的等值线立墙，海在西、陆地在东，墙朝西（侧面）也建。
	var walls: BattleCliffs = BattleCliffs.new()
	add_child_autofree(walls)
	var steps: Array[Vector2] = [Vector2(0.3, 1.2)]
	walls.build(terrain, steps, null, {}, Color.GRAY, 0.12, Hd2dStage.TIER_HIGH)
	assert_gt(walls.segments, 10, "沿岸立了墙")
	assert_eq(walls.vertices % 6, 0)
	assert_eq(walls.get_child_count(), 1)
	# 地表换草原：森林权重让给草原，A 通道（水田）同比缩小。
	var mode: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	mode.set_pixel(0, 0, Color(0.2, 0.0, 0.0, 0.0))
	var grass: Color = BattleTerrain.grassed(mode, 0.5).get_pixel(0, 0)
	assert_almost_eq(grass.r, 0.1, 0.01)
	assert_almost_eq(grass.b, 0.5, 0.01)
	# 比较方案按段覆盖场景描述。
	var merged: Dictionary = Hd2dBattleView.merged_desc(
		{"town": {"density": 0.6, "band_cells": 5.0}}, {"town": {"density": 0.9}}
	)
	var merged_town: Dictionary = merged["town"]
	var density: float = merged_town["density"]
	var band: float = merged_town["band_cells"]
	assert_eq(density, 0.9)
	assert_eq(band, 5.0)
	# 焦点朝陆地偏移：陆地在东（x 30 以后），焦点往东推，视窗落到画面西侧；未配置时不偏。
	var view: Rect2i = Rect2i(10, 10, 13, 12)
	var framing: Dictionary = {"land_bias_x_cells": 3.0, "land_bias_y_cells": 1.0}
	var bias: Vector2 = Hd2dBattleView.land_bias(classes, view, framing)
	assert_gt(bias.x, 2.0, "朝东偏")
	assert_lt(absf(bias.y), 0.5, "南北几乎不偏")
	assert_eq(Hd2dBattleView.land_bias(classes, view, {}), Vector2.ZERO)


func test_units_are_ship_nodes_facing_rule_direction_with_side_rings() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	assert_eq(view.unit_layer.entries.size(), visible.size())
	for unit: BattleUnit in visible:
		var entry: BattleUnitLayer.Entry = view.unit_layer.entries[unit.id()]
		assert_true(entry.ship is Hd2dSeaShip)
		assert_almost_eq(entry.yaw, BattleHexProjection.yaw(unit.direction), 0.0001)
		assert_eq(entry.root.position, view.projection.center(unit.position))
		var ring: ShaderMaterial = entry.ring.material_override
		var ally: bool = combat.get_battle_state().sides[unit.side].is_player
		assert_eq(entry.ally, ally)
		var mode: int = ring.get_shader_parameter("mode")
		assert_eq(mode, BattleUnitLayer.MODE_ALLY if ally else BattleUnitLayer.MODE_ENEMY)
		assert_eq(entry.flag.visible, unit.ordinal == 0, "旗舰标记")
	host.clear()


func test_events_play_without_touching_state_or_random_streams() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var mover: BattleUnit = visible[0]
	var other: BattleUnit = visible[1]
	await view.drain_events()
	var start: Vector3 = view.unit_layer.entries[mover.id()].root.position
	var path: Array[Vector2i] = [
		CombatGeometry.neighbor(mover.position, 1),
		CombatGeometry.neighbor(CombatGeometry.neighbor(mover.position, 1), 2)
	]
	# 与 core 相同：先改规则位置与朝向，再发 combat.moved。
	mover.position = path[-1]
	mover.direction = 2
	var before: String = fingerprint(host)
	host.on_event(event(&"combat.moved", {"id": mover.id(), "positions": path, "direction": 2}))
	host.on_event(
		event(&"combat.shot", {"attacker": mover.id(), "target": other.id(), "damage": 5})
	)
	host.on_event(event(&"combat.boarded", {"attacker": mover.id(), "target": other.id()}))
	await view.drain_events()
	assert_eq(fingerprint(host), before, "演出前后状态与三个随机流不变")
	var entry: BattleUnitLayer.Entry = view.unit_layer.entries[mover.id()]
	assert_eq(entry.root.position, view.projection.center(path[-1]), "速度 0 时直接到终点")
	assert_almost_eq(entry.yaw, BattleHexProjection.yaw(2), 0.0001)
	host.clear()


func test_sunk_ship_leaves_layer_and_low_durability_smokes_and_burns() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	await view.drain_events()
	var burning: BattleUnit = visible[0]
	burning.durability = burning.max_durability / 5
	view.refresh()
	var effects: Array[String] = view.fx.damage_effects(burning.id())
	assert_has(effects, "damage_smoke")
	assert_has(effects, "fire")
	# 粒子版（用户 2026-10-24 嫌单张序列帧不自然）：有素材时冒烟、着火挂粒子，缺图退回单张序列帧。
	# #544：用 CPUParticles3D（GPU 粒子的着色器随海战场次累积泄漏），无头下也照常建。
	var particles: BattleFxParticles = BattleFxParticles.new(null, 2.5, Hd2dStage.TIER_LOW)
	assert_false(particles.available(), "无美术时不用粒子版")
	var low_node: Node3D = particles.fire(1)
	var high: BattleFxParticles = BattleFxParticles.new(null, 2.5, Hd2dStage.TIER_HIGH)
	var high_node: Node3D = high.fire(1)
	assert_lt(
		BattleFxParticles.emitters_of(low_node).size(),
		BattleFxParticles.emitters_of(high_node).size(),
		"低档火舌更少"
	)
	var puff: Node3D = high.cannon_smoke(Vector2.RIGHT, 1.0, 2)
	assert_gt(BattleFxParticles.emitters_of(puff)[0].direction.x, 0.9, "炮烟顺炮口朝外喷")
	var flash: Node3D = high.muzzle_flash(3, Vector2.RIGHT, 0.0)
	assert_eq(BattleFxParticles.emitters_of(flash)[0].amount, 1, "炮口火光一个粒子")
	for node: Node in [low_node, high_node, puff, flash]:
		node.free()
	var burning_entry: BattleUnitLayer.Entry = view.unit_layer.entries[burning.id()]
	var burning_root: Node3D = burning_entry.root
	var kinds: Array[String] = []
	for child: Node in burning_root.get_children():
		if child.has_meta(&"loop"):
			kinds.append("sprite" if child is Sprite3D else "particles")
	assert_eq(kinds.size(), 2, "冒烟、着火各一个")
	assert_false(view.fx.uses_particles(), "无美术时退回单张序列帧")
	if view.fx.uses_particles():
		assert_false(kinds.has("sprite"), "有粒子素材时不再用单张序列帧")
	var smoking: BattleUnit = visible[1]
	smoking.durability = smoking.max_durability * 2 / 5
	view.refresh()
	var only_smoke: Array[String] = ["damage_smoke"]
	assert_eq(view.fx.damage_effects(smoking.id()), only_smoke)
	var sunk: int = smoking.id()
	smoking.durability = 0
	host.on_event(event(&"combat.ship_sunk", {"id": sunk}))
	await view.drain_events()
	assert_false(view.unit_layer.has_unit(sunk), "沉没后移除")
	assert_true(view.fx.damage_effects(sunk).is_empty())
	host.clear()


func test_attack_pick_marks_fire_range_and_targets() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var shooter: BattleUnit = visible[0]
	var enemy: BattleUnit = visible[1]
	view._selected_uid = shooter.id()
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	spec.options = [MenuOption.make(enemy.id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var wait: Callable = func() -> void: choices.append(await view.pick_on_map(spec))
	wait.call()
	await get_tree().process_frame
	assert_eq(view.grid.mark_at(enemy.position, 2), 1, "目标标记")
	var fire_cells: int = 0
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var cell: Vector2i = Vector2i(x, y)
			var marked: bool = view.grid.mark_at(cell, 0) == BattleGrid.RANGE_FIRE
			var aimable: bool = cell != shooter.position and CombatGeometry.can_shoot(shooter, cell)
			assert_eq(marked, aimable, "射程不含自己所在格")
			fire_cells += 1 if marked else 0
	assert_gt(fire_cells, 0)
	assert_eq(view.grid.cursor, shooter.position)
	assert_true(view.select_map_cell(enemy.position))
	await get_tree().process_frame
	assert_eq(choices[0].value, enemy.id())
	assert_eq(view.grid.mark_at(enemy.position, 2), 0, "选完清掉提示")
	host.clear()


func test_move_preview_draws_path_and_next_steps() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = combat.list_visible_units()[0]
	var first: Vector2i = CombatGeometry.neighbor(unit.position, 0)
	host.on_event(
		event(
			&"combat.move_preview",
			{
				"point": first,
				"direction": 0,
				"budget": 3,
				"count": 1,
				"reach": {CombatGeometry.neighbor(first, 0): PackedByteArray([0])}
			}
		)
	)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = unit.id()
	var commands: Array[BattleCommand] = []
	var wait: Callable = func() -> void: commands.append(await view.request_input(spec))
	wait.call()
	await get_tree().process_frame
	assert_eq(view.grid.mark_at(first, 1), 1, "路径第 1 步")
	assert_eq(view.grid.cursor, first)
	var entry: BattleUnitLayer.Entry = view.unit_layer.entries[unit.id()]
	assert_eq(entry.root.position, view.projection.center(first), "船画在预览格")
	assert_eq(entry.cell, unit.position, "规则格不变")
	var next: Vector2i = CombatGeometry.neighbor(first, 0)
	assert_eq(view.grid.mark_at(next, 0), BattleGrid.RANGE_MOVE, "只亮 core 给的范围")
	var behind: Vector2i = CombatGeometry.neighbor(first, 3)
	assert_eq(view.grid.mark_at(behind, 0), 0, "走不到的格不亮")
	assert_true(view.submit_command(&"cancel", 0))
	await get_tree().process_frame
	host.clear()


func test_duel_hibernates_battle_terrain_and_viewport_then_rebuilds() -> void:
	# 线 6 10-25 显存：接舷单挑期间海战被盖住，地形贴图与子视口渲染缓冲要放掉，单挑结束按原参数重建。
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	await view.terrain.wait_built()
	var full: Vector2i = view.board.viewport.size
	view.hibernate()
	assert_true(view.is_hibernating())
	assert_true(view.terrain.released, "地形已释放")
	assert_false(view.terrain.is_ready(), "地形节点已放掉")
	assert_eq(view.board.viewport.size, Vector2i(2, 2), "子视口缩到 2×2")
	for uid: int in view.unit_layer.entries:
		assert_true(view.fx.damage_effects(uid).is_empty(), "冒烟着火已摘掉")
	view.wake()
	assert_false(view.terrain.released)
	await view.terrain.wait_built()
	assert_true(view.terrain.is_ready(), "按原参数重建")
	assert_eq(view.board.viewport.size, full, "子视口恢复原尺寸")
	host.clear()


func test_coast_paint_loads_chosen_image_outside_cache_and_ship_models_drop() -> void:
	# 线 6 10-25 显存第二轮：海岸图只载挑中的那张、不进解析器缓存，能压缩时压成 BC1；单挑休眠时船模放掉、
	# 开战后载入的条目移出缓存，醒来按原船型重建。
	var art: ArtResolver = ArtResolver.new()
	var mark: Dictionary = art.cache_mark()
	assert_true(BattleCoastPaint.available(art, &"south_europe", "east"))
	assert_eq(art.cache_mark().size(), mark.size(), "查有无不解码、不进缓存")
	var key: StringName = BattleCoastPaint.key_of("mediterranean", "east", 1)
	var texture: ImageTexture = BattleCoastPaint.paint_texture(art, key)
	assert_not_null(texture)
	assert_eq(texture.get_width(), 2048, "分辨率不变")
	assert_eq(art.cache_mark().size(), mark.size(), "绘制图不进解析器缓存")
	assert_eq(
		texture.get_format() == Image.FORMAT_DXT1, BattleCoastPaint.compressible(), "能压缩时为 BC1"
	)
	# #555：同一帧里建了船模马上换船型、马上放掉，以及无头（Dummy 渲染器）下，都不能报材质 RID 无效。
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	add_child_autofree(ship)
	ship.show_placeholder(Color.WHITE)
	ship.show_type(art, {}, 0, Color.RED)
	assert_not_null(ship.model, "船模载入")
	ship.show_type(art, {}, 1, Color.BLUE)
	assert_eq(ship.ship_type, 1, "同一帧换船型")
	ship.drop_model()
	assert_null(ship.model, "休眠放掉船模")
	assert_true(ship.placeholder.visible)
	assert_gt(art.evict_since(mark), 0, "开战后载入的船模移出缓存")
	assert_eq(art.cache_mark().size(), mark.size())
	ship.show_type(art, {}, ship.ship_type, ship.flag_color)
	assert_not_null(ship.model, "按原船型重建")
	assert_false(ship.placeholder.visible)
	await get_tree().process_frame
	ship.drop_model()


func test_open_sea_battle_has_only_water_and_near_coast_paints_land_side_only() -> void:
	# 用户 10-25：“在海中央海战，就不需要海岸线”。陆地只按原版规则格局（世界图 6×6 采样，BattleMap 展开）。
	# 远洋：大西洋中部世界格 (2100, 358)，80 格内没有陆地，6×6 采样全为海 → 只有海面，没有地面、海岸图、
	# 程序地形与城镇。近岸：里斯本外海 (118, 358)，采样只有东侧两列是陆地 → 只画东侧那一张，规则海格上完全透明。
	var art: ArtResolver = ArtResolver.new()
	var open_samples: PackedByteArray = []
	open_samples.resize(36)
	var open_sea: BattleTerrain = await _rule_terrain(open_samples, Vector2i(2100, 358), art)
	var names: Array[String] = []
	for child: Node in open_sea.get_children():
		names.append(String(child.name))
	assert_eq(names, ["Water"] as Array[String], "远洋只有海面")
	assert_null(open_sea.paint, "远洋不画海岸图")
	assert_null(open_sea.ground, "远洋没有陆地网格")
	assert_true(open_sea.town == null and open_sea.trees == null and open_sea.cliffs == null)
	var coast_samples: PackedByteArray = PackedByteArray(
		(
			[0, 0, 0, 5, 65, 65, 0, 0, 0, 5, 65, 65, 0, 0, 0, 5, 116, 117]
			+ [0, 0, 0, 5, 118, 119, 0, 0, 0, 0, 66, 66, 0, 0, 0, 5, 65, 65]
		)
	)
	var near: BattleTerrain = await _rule_terrain(coast_samples, Vector2i(118, 358), art)
	for y: int in BattleMap.HEIGHT:
		for x: int in 26:  # 西半边（52 列的前 26 列）
			assert_eq(
				near.rule_classes[y * BattleMap.WIDTH + x],
				CombatService.TerrainClass.WATER,
				"规则格局西半边全是海"
			)
	assert_not_null(near.paint, "近岸画海岸图")
	assert_true(near.paint.painted)
	assert_eq(near.paint.chosen, "east", "只画陆地所在的东侧")
	assert_eq(
		BattleCoastPaint.sea_leaks(
			near, near.paint.signed_image, near.paint.hex_image, near.rule_classes
		),
		0,
		"规则海格上海岸图完全透明"
	)


## 原版规则格局：世界图 6×6 采样经 BattleMap.from_samples 展开（固定种子），类别同 CombatService。
func _rule_terrain(
	samples: PackedByteArray, world_cell: Vector2i, art: ArtResolver
) -> BattleTerrain:
	var map: BattleMap = BattleMap.from_samples(samples, GameRng.create_main(1))
	var classes: PackedByteArray = []
	for tile: int in map.tiles:
		var kind: int = tile & 0x1f
		var terrain_class: int = CombatService.TerrainClass.WATER
		if kind == 4:
			terrain_class = CombatService.TerrainClass.LAND
		elif kind >= 5 and kind <= 12:
			terrain_class = CombatService.TerrainClass.COAST
		classes.append(terrain_class)
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"battle")
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.art = art
	terrain.town_region = &"south_europe"
	terrain.land_desc = Hd2dSceneDesc.section(desc, "land")
	terrain.town_desc = Hd2dSceneDesc.section(desc, "town")
	terrain.build(classes, 2.5, Hd2dSeaGround.chunk_root("", art), world_cell)
	await terrain.wait_built()
	return terrain


func test_scene_desc_has_battle_sections() -> void:
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"battle")
	assert_false(desc.is_empty(), "battle.json 校验通过")
	var broken: Dictionary = desc.duplicate(true)
	broken["damage"] = {"smoke_percent": 150, "fire_percent": 25}
	assert_false(Hd2dDescSchema.check_scene(&"battle", broken).is_empty())


func test_terrace_coast_is_smooth_and_town_stays_before_second_step() -> void:
	# 陆地在北（y < 14）、岸线横平：六边格的扇贝岸线经平滑后，离岸 0.5 格的等值线不再一格一齿。
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	for y: int in 14:
		for x: int in BattleMap.WIDTH:
			classes[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	var land: Dictionary = {
		"profile": "terrace",
		"cliff_from": 0.25,
		"cliff_to": 0.75,
		"terrace_to": 4.0,
		"step_at": 2.6,
		"step_height": 2.2,
	}
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.projection = BattleHexProjection.new(2.5)
	terrain.land_desc = land
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + BattleTerrain.MARGIN * 2
	terrain.region = Rect2(Vector2(-BattleTerrain.MARGIN) * 2.5, Vector2(grid) * 2.5)
	var fields: Dictionary = BattleTerrainFields.fields_for(classes, 2.5, land)
	terrain._height = fields["height"]
	terrain._inland = fields["inland"]
	var contour: Array[PackedVector2Array] = BattleCliffs.contour(terrain, 0.5)
	assert_gt(contour.size(), 20)
	# 战场中段（x 10–40 格）的等值线点，南北起伏不超过 0.3 格。
	var low: float = INF
	var high: float = -INF
	for segment: PackedVector2Array in contour:
		for point: Vector2 in segment:
			if point.x > 25.0 and point.x < 100.0:
				low = minf(low, point.y)
				high = maxf(high, point.y)
	assert_lt((high - low) / 2.5, 0.3, "岸后陡坎沿平滑曲线走：%.2f–%.2f" % [low, high])
	# 小镇只在第二道坎前的台地上，而且确实建了。
	assert_almost_eq(terrain.town_limit(), 2.2, 0.001)
	var town: BattleShoreTown = BattleShoreTown.new()
	add_child_autofree(town)
	var desc: Dictionary = (
		Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"battle"), "town").duplicate()
	)
	desc.merge({"layout": "cluster", "clusters": 2, "steep": 0.6}, true)
	town.build(terrain, desc, &"south_europe", null)
	assert_gt(town.count, 5, "第二道坎前仍有小镇")
	for point: Vector2 in town.points:
		var inland: float = terrain.inland_cells(point)
		assert_true(inland >= 0.9 and inland <= 2.25, "房屋在坎前台地上：%.2f" % inland)
	var walls: BattleCliffs = BattleCliffs.new()
	add_child_autofree(walls)
	var steps: Array[Vector2] = [Vector2(0.25, 0.75), Vector2(2.6, 3.1)]
	walls.build(terrain, steps, null, {}, Color.GRAY, 0.12, Hd2dStage.TIER_HIGH)
	assert_gt(walls.segments, 40, "两道坎都立了墙")


func test_coast_paint_weights_and_painted_profile_flattens_land() -> void:
	# 整张海岸绘制图（hd2d-battle-coast-paintings.md）：岸线朝向决定四张图的权重。
	var east: Dictionary = BattleCoastPaint.weights(Vector2(1, 0))
	var east_east: float = east["east"]
	var east_north: float = east["north"]
	assert_almost_eq(east_east, 1.0, 0.001)
	assert_almost_eq(east_north, 0.0, 0.001)
	var corner: Dictionary = BattleCoastPaint.weights(Vector2(1, -1).normalized())
	var corner_east: float = corner["east"]
	var corner_north: float = corner["north"]
	assert_almost_eq(corner_east, 0.5, 0.001, "东北岸东、北各半")
	assert_almost_eq(corner_north, 0.5, 0.001)
	# painted 剖面：陆地压平到 PAINTED_LAND，并给出有符号离岸距离场。
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	for y: int in BattleMap.HEIGHT:
		for x: int in range(30, BattleMap.WIDTH):
			classes[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	var fields: Dictionary = BattleTerrainFields.fields_for(classes, 2.5, {"profile": "painted"})
	var signed: Image = fields["signed"]
	var height: Image = fields["height"]
	var row: int = (24 + BattleTerrain.MARGIN.y) * BattleTerrain.COARSE
	var inland_x: int = (45 + BattleTerrain.MARGIN.x) * BattleTerrain.COARSE
	var sea_x: int = (10 + BattleTerrain.MARGIN.x) * BattleTerrain.COARSE
	assert_gt(signed.get_pixel(inland_x, row).r, 5.0, "内陆为正")
	assert_lt(signed.get_pixel(sea_x, row).r, -5.0, "海上为负")
	var fine_row: int = (24 + BattleTerrain.MARGIN.y) * BattleTerrain.FINE
	var fine_x: int = (45 + BattleTerrain.MARGIN.x) * BattleTerrain.FINE
	assert_almost_eq(height.get_pixel(fine_x, fine_row).r, BattleTerrain.PAINTED_LAND, 0.05)
	# 找不到图时不建平面，交回程序装饰。
	var terrain: BattleTerrain = BattleTerrain.new()
	add_child_autofree(terrain)
	terrain.projection = BattleHexProjection.new(2.5)
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + BattleTerrain.MARGIN * 2
	terrain.region = Rect2(Vector2(-BattleTerrain.MARGIN) * 2.5, Vector2(grid) * 2.5)
	# 刚性铺法：陆地在东（x ≥ 30 格），挑东图，岸线中位数约在 x = 30 格。
	var window: Rect2 = Rect2(Vector2(20, 10) * 2.5, Vector2(20, 20) * 2.5)
	var toward: Vector2 = BattleCoastPaint.land_direction(terrain, signed, window)
	assert_gt(toward.x, 0.9, "陆地在东")
	var available: Array[String] = ["north", "east"]
	assert_eq(BattleCoastPaint.pick(toward, available), "east")
	assert_eq(BattleCoastPaint.direction_of(classes, terrain.projection, window), "east")
	assert_false(BattleCoastPaint.available(null, &"south_europe", "east"), "无美术时视为缺图")
	# 变体（用户 2026-10-24）：同一海战地点每次选同一张；地点不同能选到不同的变体；缺时退回 v1、再退回旧图。
	var spot: Vector2i = Vector2i(118, 358)
	assert_eq(BattleCoastPaint.variant_for(spot), BattleCoastPaint.variant_for(spot), "同一地点选图确定")
	var seen: Dictionary = {}
	for step: int in 12:
		var picked: int = BattleCoastPaint.variant_for(spot + Vector2i(step, step * 3))
		assert_between(picked, 1, BattleCoastPaint.VARIANTS)
		seen[picked] = true
	assert_eq(seen.size(), BattleCoastPaint.VARIANTS, "不同地点能选到每一种变体")
	var order: Array[int] = [3, 1, 0]
	assert_eq(BattleCoastPaint.variant_order(3), order, "缺 v3 退回 v1，再退回不带编号的旧图")
	var first: Array[int] = [1, 0]
	assert_eq(BattleCoastPaint.variant_order(1), first)
	assert_eq(
		BattleCoastPaint.key_of("mediterranean", "east", 2),
		&"hd2d:battle:coast:mediterranean:east:v2"
	)
	assert_eq(
		BattleCoastPaint.key_of("mediterranean", "east", 0), &"hd2d:battle:coast:mediterranean:east"
	)
	# 用户 2026-10-24：船不能进到贴图的过渡带。规则海格的格心和六边中点上绘制图必须完全透明；
	# 用锯齿岸线（每行岸线位置不同）也要成立。
	var hex: Image = fields["hex"]
	assert_not_null(hex, "painted 给出细格到规则海格的距离")
	assert_eq(BattleCoastPaint.sea_leaks(terrain, signed, hex, classes), 0, "直岸规则海格无过渡带")
	var jagged: PackedByteArray = classes.duplicate()
	for y: int in BattleMap.HEIGHT:
		var edge: int = 26 + (y * 7) % 5
		for x: int in BattleMap.WIDTH:
			jagged[y * BattleMap.WIDTH + x] = (
				CombatService.TerrainClass.LAND if x >= edge else CombatService.TerrainClass.WATER
			)
	var jagged_fields: Dictionary = BattleTerrainFields.fields_for(
		jagged, 2.5, {"profile": "painted"}
	)
	var jagged_signed: Image = jagged_fields["signed"]
	var jagged_hex: Image = jagged_fields["hex"]
	assert_eq(
		BattleCoastPaint.sea_leaks(terrain, jagged_signed, jagged_hex, jagged), 0, "锯齿岸规则海格无过渡带"
	)
	assert_gt(
		BattleCoastPaint.sea_leaks(terrain, jagged_signed, null, jagged), 0, "不收边时会漏到海格（检查有效）"
	)
	var line: float = BattleCoastPaint.coast_line(terrain, signed, window, "east")
	assert_almost_eq(line, 30.0, 1.0, "岸线约在第 30 列西缘")
	var paint: BattleCoastPaint = BattleCoastPaint.new()
	add_child_autofree(paint)
	paint.build(terrain, signed, null, &"south_europe")
	assert_false(paint.painted)
	assert_eq(paint.biome, "mediterranean")


## 用户 2026-11-05 定：鼠标和键盘手柄同一套。确认键在船上是原地转向，在目的地是落定；取消走过时退回，没走时退出。
func test_move_answers_share_one_flow() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = combat.list_visible_units()[0]
	var ahead: Vector2i = CombatGeometry.neighbor(unit.position, 0)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = unit.id()
	var commands: Array[BattleCommand] = []
	var wait: Callable = func() -> void: commands.append(await view.request_input(spec))
	var clicks: Hd2dBattleClickMove = view._clicks
	clicks.on_preview({"reach": {ahead: PackedByteArray([0])}})
	wait.call()
	await get_tree().process_frame
	assert_true(clicks.answer(view, &"pick", 0), "光标在船上，确认键进原地转向")
	await get_tree().process_frame
	assert_true(commands[0].cancelled)
	wait.call()
	await get_tree().process_frame
	clicks.hover(view, CombatGeometry.neighbor(ahead, 0))
	assert_false(clicks.answer(view, &"pick", 0), "到不了不动")
	clicks.hover(view, ahead)
	assert_eq(view.grid.cursor, ahead, "光标跟着走")
	assert_true(clicks.answer(view, &"pick", 0), "落定")
	await get_tree().process_frame
	assert_eq(commands[1].action, &"step")
	host.on_event(
		event(&"combat.move_preview", {"point": ahead, "direction": 0, "budget": 3, "count": 1})
	)
	wait.call()
	await get_tree().process_frame
	assert_true(clicks.answer(view, &"cancel", 0), "走过时取消是退回")
	await get_tree().process_frame
	assert_eq(commands[2].action, &"undo")
	host.on_event(
		event(
			&"combat.move_preview",
			{"point": unit.position, "direction": 0, "budget": 3, "count": 0}
		)
	)
	wait.call()
	await get_tree().process_frame
	assert_true(clicks.answer(view, &"cancel", 0), "没走时取消是退出")
	await get_tree().process_frame
	assert_true(commands[3].cancelled)
	var turn: BattleInputSpec = BattleInputSpec.new()
	turn.id = &"combat.turn"
	turn.unit_uid = unit.id()
	var turned: Array[BattleCommand] = []
	var ask: Callable = func() -> void: turned.append(await view.request_input(turn))
	ask.call()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(turned.size(), 1, "退出时转向菜单自动取消")
	assert_true(turned[0].cancelled)
