# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-battle.md §3、§4.3、§4.4；审计 HD2D-13、HD2D-14、COMBAT-11、COMBAT-13、COMBAT-14。
# 单挑人物与舞台按数据接入：主角用本人素材，其余对手按海盗与所属港口图块组选对手原型；
# 接舷单挑用甲板六件（缺图时甲板与船舷墙用占位色），剧情单挑在港内借城市侧视取景，不在港内退回甲板。
extends GutTest

const ART_ROOT: String = "user://test_hd2d_duel_cast"


func _data() -> GameData:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("真实数据须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	return GameData.load_from(directory)


func _cast() -> Hd2dDuelCast:
	var scene: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	return Hd2dDuelCast.new(Hd2dSceneDesc.section(scene, "cast"))


func test_duel_desc_validates_and_rejects_bad_cast() -> void:
	var scene: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	assert_false(scene.is_empty(), "单挑场景描述通过校验")
	var cast: Hd2dDuelCast = _cast()
	var heroes: Array[int] = [0, 1, 2, 3, 4, 5]
	assert_eq(cast.heroes, heroes)
	assert_eq(cast.rivals_by_tileset.size(), 7, "七个地域原型")
	var broken: Dictionary = scene.duplicate(true)
	broken["cast"]["rivals_by_tileset"] = []
	broken["deck"]["props"] = [{"cell": 9, "x": 0, "z": 0}]
	var problems: Array[String] = Hd2dDescSchema.check_scene(&"duel", broken)
	assert_true(problems.has("cast.rivals_by_tileset: not a non-empty array"), str(problems))
	assert_true(problems.has("deck.props[0].cell: out of range 0.0..3.0"), str(problems))


## 主角用本人素材；海盗国籍用海盗原型；其余按所属港口的图块组；查不到人或港口时用兜底原型。
func test_prefix_picks_hero_pirate_and_regional_rival() -> void:
	var data: GameData = _data()
	if data == null:
		return
	var state: GameState = GameState.new_game(data, 0)
	var cast: Hd2dDuelCast = _cast()
	assert_eq(cast.prefix(data, state, 3), "original:person:3:duel", "主角恩斯特")
	var person: Person = null
	for candidate: Person in state.persons:
		if not candidate.id in cast.heroes:
			person = candidate
			break
	assert_not_null(person)
	person.nation_id = cast.pirate_nations[0]
	assert_eq(cast.prefix(data, state, person.id), "hd2d:duel:pirate")
	person.nation_id = 0
	var seen: Dictionary = {}
	for row: Dictionary in data.table(&"ports"):
		var port: PortDef = PortDef.new(row)
		if seen.has(port.tileset_id) or port.tileset_id >= cast.rivals_by_tileset.size():
			continue
		seen[port.tileset_id] = true
		person.port_id = port.id
		assert_eq(
			cast.rival_key(data, state, person.id),
			"rival_%d" % port.tileset_id,
			"港口 %d（图块组 %d）" % [port.id, port.tileset_id]
		)
	assert_eq(seen.size(), 7, "七个图块组都有港口")
	person.port_id = -5
	assert_eq(cast.rival_key(data, state, person.id), cast.fallback_rival, "查不到港口")
	assert_eq(cast.rival_key(data, state, 99999), cast.fallback_rival, "查不到人")
	assert_eq(cast.prefix(data, state, -1), "")


## 缺图：甲板与船舷墙为占位色，其余几件不画。
func test_deck_without_art_keeps_floor_and_bulwark_placeholders() -> void:
	var scene: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	var deck: Hd2dDuelDeck = Hd2dDuelDeck.new(Hd2dSceneDesc.section(scene, "deck"))
	var root: Node3D = deck.build(ArtResolver.new(ART_ROOT + "/none", ART_ROOT + "/none"))
	assert_true(deck.textures.is_empty())
	assert_not_null(root.get_node_or_null("Deck"))
	assert_not_null(root.get_node_or_null("Hull"))
	assert_null(root.get_node_or_null("Rail"))
	assert_null(root.get_node_or_null("Mast"))
	var hull: MeshInstance3D = root.get_node("Hull")
	assert_almost_eq(hull.position.z, -deck.depth / 2.0, 0.001, "船舷墙在甲板远端")
	root.free()


## 有图：六件都挂上；地面按 128 像素/米平铺，杂物按图集格取区域、底边落在甲板上，索具在镜头一侧。
func test_deck_with_art_tiles_floor_and_places_standees() -> void:
	var sizes: Dictionary = {
		"deck": Vector2i(256, 256),
		"hull": Vector2i(256, 256),
		"rail": Vector2i(512, 128),
		"mast": Vector2i(256, 512),
		"rigging": Vector2i(512, 512),
		"props": Vector2i(512, 128),
	}
	var assets: Dictionary = {}
	DirAccess.make_dir_recursive_absolute(ART_ROOT + "/art/hd2d/duel/stage")
	for key: String in sizes:
		var size: Vector2i = sizes[key]
		var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.5, 0.4, 0.3, 1.0))
		image.save_png(ART_ROOT + "/art/hd2d/duel/stage/%s.png" % key)
		assets["hd2d:duel:stage:%s" % key] = "duel/stage/%s.png" % key
	var file: FileAccess = FileAccess.open(ART_ROOT + "/art/hd2d/index.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": assets}))
	file.close()
	var scene: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	var deck: Hd2dDuelDeck = Hd2dDuelDeck.new(Hd2dSceneDesc.section(scene, "deck"))
	var root: Node3D = deck.build(ArtResolver.new(ART_ROOT + "/data", ART_ROOT + "/art"))
	assert_eq(deck.textures.size(), 6, "六件都解析到")
	var floor_node: MeshInstance3D = root.get_node("Deck")
	var floor_material: StandardMaterial3D = floor_node.material_override
	assert_almost_eq(floor_material.uv1_scale.x, deck.width * 128.0 / 256.0, 0.001, "按像素密度平铺")
	assert_not_null(root.get_node_or_null("Rail"))
	var mast: Sprite3D = root.get_node("Mast")
	assert_almost_eq(mast.pixel_size, 1.0 / 128.0, 0.0001)
	assert_eq(mast.position, Vector3(deck.mast_at.x, 0.0, deck.mast_at.y))
	var props: Array[Sprite3D] = []
	for child: Node in root.get_children():
		if child is Sprite3D and String(child.name).begins_with("Prop"):
			props.append(child)
	assert_eq(props.size(), deck.props.size(), "杂物按描述摆放")
	assert_eq(props[1].region_rect, Rect2(128, 0, 128, 128), "第 2 件取图集第 2 格")
	var rigging: Sprite3D = root.get_node("Rigging")
	assert_gt(rigging.position.z, deck.depth / 2.0, "索具在镜头一侧的前景")
	root.free()


## 视图：接舷单挑用甲板；剧情单挑不在港内（构造战斗里没有当前港）时退回甲板；对手按原型取素材，
## 缺素材仍是剪影。开打时换下开场的默认甲板，只留一个舞台根节点。
func test_view_picks_deck_for_naval_and_off_port_story_duels() -> void:
	var host: CombatViewHost = _combat_host(ArtResolver.new(ART_ROOT + "/none", ART_ROOT + "/none"))
	var started: Dictionary = {
		"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0
	}
	host.on_event(_event(&"combat.duel_started", started))
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	await view.drain_events()
	assert_true(view.naval)
	assert_eq(view.stage_root.name, &"DuelDeck")
	assert_true(view.fighters[1].visible, "对手缺素材仍是剪影")
	var ctx: FlowContext = view.session.ctx
	ctx.state.world.current_port_id = -1
	var story: Dictionary = started.duplicate()
	story["naval"] = false
	host.on_event(_event(&"combat.duel_started", story))
	view = host.duel as Hd2dDuelView
	await view.drain_events()
	await get_tree().process_frame
	assert_false(view.naval)
	assert_eq(view.stage_root.name, &"DuelDeck", "不在港内退回甲板")
	var roots: int = 0
	for child: Node in view.board.stage.world.get_children():
		if child.name == &"DuelDeck" or child.name == &"CitySideFraming":
			roots += 1
	assert_eq(roots, 1, "旧舞台已释放")
	host.clear()
	await get_tree().process_frame


## RC1 预检：宿主先入树后 configure，_ready 不能拿空解析器先搭甲板、把六件都记成缺图占位。
func test_view_added_before_configure_does_not_report_deck_placeholder() -> void:
	Hd2dPlaceholder._warned.erase(&"duel_stage")
	Diagnostics.clear()
	var host: CombatViewHost = _combat_host(ArtResolver.new())
	var started: Dictionary = {
		"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0
	}
	host.on_event(_event(&"combat.duel_started", started))
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	await view.drain_events()
	assert_eq(view.stage_root.name, &"DuelDeck", "开打时搭甲板")
	for entry: Dictionary in Diagnostics.history():
		var data: Dictionary = entry.get("data", {})
		var key: StringName = data.get("key", &"")
		assert_ne(key, &"duel_stage", "甲板素材齐全，不记占位")
	host.clear()


func _combat_host(art: ArtResolver) -> CombatViewHost:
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
	host.configure(session, GameInteraction.new(ui, text), ui, art)
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


## 默认摆放不遮挡对峙的两人（用户 10-23 看示意图时指出索具挡住右侧对手）：从镜头（单挑中心正前方
## camera.distance 处）看过去，桅杆（256 像素宽）与前景索具（512 像素宽）横向投影都在两人外侧；
## 人物按站位外扩 0.8 米（身体半宽加守方后撤）。
func test_default_mast_and_rigging_leave_both_fighters_clear() -> void:
	var scene: Dictionary = Hd2dSceneDesc.new().scene(&"duel")
	var deck: Hd2dDuelDeck = Hd2dDuelDeck.new(Hd2dSceneDesc.section(scene, "deck"))
	var camera: Dictionary = Hd2dSceneDesc.section(scene, "camera")
	var distance: float = Hd2dSceneDesc.number(camera, "distance", 9.0)
	var outer: float = Hd2dDuelView.STANDS[1] + 0.8
	var rigging_half: float = 512.0 / deck.texels_per_meter / 2.0
	var rigging_inner: float = deck.rigging_at.x - rigging_half
	assert_gt(rigging_inner * distance / (distance - deck.rigging_at.y), outer, "索具在右侧对手外侧")
	var mast_half: float = 256.0 / deck.texels_per_meter / 2.0
	var mast_inner: float = deck.mast_at.x + mast_half
	assert_lt(mast_inner * distance / (distance - deck.mast_at.y), -outer, "桅杆在左侧玩家外侧")
