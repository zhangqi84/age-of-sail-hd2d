# 验收：无（线 4，用户 11-02 批准：背包“使用”藏宝图要显示宝图画面，docs/research/map-item-window.md）
# 共用地图面板：2×2 世界区块的地形小图，窗口内全部发现物画 X、港口画成陆地、没有文字；
# 键盘、鼠标、手柄任意键关闭，关掉后 wait_continue 才返回；打开期间吞掉输入，不漏到背后的菜单。
extends UiWalkTest

const SEA: int = 0x10
const LAND: int = 0x41
const PORT: int = 0x74


func _world() -> WorldMapDef:
	# 96×48 的小世界：左半海、右半陆；(50,10) 起一个发现物元图块，(60,20) 一个港口格。
	var columns: int = 96
	var rows: int = 48
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(columns * rows)
	for y: int in rows:
		for x: int in columns:
			tiles[y * columns + x] = SEA if x < 48 else LAND
	for index: int in 4:
		var cell: Vector2i = Vector2i(50 + index % 2, 10 + index / 2)
		tiles[cell.y * columns + cell.x] = MapPanel.SITE_ANCHOR + index
	tiles[20 * columns + 60] = PORT
	return WorldMapDef.new(columns, rows, tiles)


func test_markers_are_every_site_anchor_in_window() -> void:
	var world: WorldMapDef = _world()
	var marks: Array[Vector2i] = MapPanel.site_markers(world, Vector2i(48, 0), Vector2i(48, 48))
	assert_eq(marks, [Vector2i(2, 10)] as Array[Vector2i], "只认元图块左上格，坐标相对窗口")
	var outside: Array[Vector2i] = MapPanel.site_markers(world, Vector2i(0, 0), Vector2i(48, 48))
	assert_eq(outside, [] as Array[Vector2i], "窗口外的发现物不画")


func test_columns_wrap_and_ports_paint_as_land() -> void:
	var world: WorldMapDef = _world()
	assert_eq(MapPanel.cell_tile(world, Vector2i(-46, 10)), MapPanel.SITE_ANCHOR, "列方向回绕")
	var wrapped: Array[Vector2i] = MapPanel.site_markers(world, Vector2i(-48, 0), Vector2i(48, 48))
	assert_eq(wrapped, [Vector2i(2, 10)] as Array[Vector2i], "跨 0 列的窗口照样找到")
	assert_false(MapPanel.is_sea(PORT), "港口按陆地画")
	assert_false(MapPanel.is_sea(MapPanel.SITE_ANCHOR), "发现物按陆地画")
	assert_eq(MapPanel.cell_tile(world, Vector2i(0, 48)), 255, "行越界按陆地哨兵")


func test_closes_by_key_mouse_and_pad_after_delay() -> void:
	var events: Array[InputEvent] = []
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	events.append(key)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	events.append(click)
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_B
	pad.pressed = true
	events.append(pad)
	for event: InputEvent in events:
		var panel: MapPanel = MapPanel.new()
		panel.time_scale = 0.0
		add_child_autofree(panel)
		panel.open_window(Vector2i.ZERO, Vector2i(48, 48), [] as Array[Vector2i])
		panel._input(event)
		assert_true(panel.is_open(), "%s：刚打开时的按键不算（选“使用”那一下）" % event.get_class())
		panel._accept_at = 0
		var released: InputEventKey = InputEventKey.new()
		released.keycode = KEY_SPACE
		released.pressed = false
		panel._input(released)
		assert_true(panel.is_open(), "松开不关")
		watch_signals(panel)
		panel._input(event)
		assert_false(panel.is_open(), "%s 关掉地图" % event.get_class())
		assert_signal_emitted(panel, "closed")
		assert_false(panel.visible)


## 真实数据：背包“使用”藏宝图 → 面板打开、wait_continue 等着；鼠标点一下关掉，流程才往下走。
func test_using_treasure_map_shows_panel_until_closed() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var world: WorldService = ctx.services.world
	var site: DiscoveryDef = data.discovery(2)
	var item: ItemState = ItemState.new()
	item.id = 80
	item.rating_or_discovery = site.id
	main.map_panel.time_scale = 0.0
	var finished: Array[bool] = [false]
	var task: Callable = func() -> void:
		await ItemUseFlow._map(ctx, world, item)
		finished[0] = true
	task.call()
	for frame: int in 4:
		await get_tree().process_frame
	var panel: MapPanel = main.map_panel
	assert_true(panel.is_open(), "宝图面板打开")
	assert_false(finished[0], "还在等玩家关掉")
	var origin: Vector2i = ItemUseRules.map_fragment_origin(Vector2i(site.world_x, site.world_y))
	assert_eq(panel.origin, origin * MapPanel.BLOCK_CELLS, "窗口从区块原点起")
	assert_eq(panel.cells, Vector2i(48, 48))
	var anchor: Vector2i = Vector2i(site.world_x / 2 * 2, site.world_y / 2 * 2) - panel.origin
	anchor.x = posmod(anchor.x, data.world_map().width)
	assert_true(panel.markers.has(anchor), "目标地点画了 X：%s / %s" % [anchor, panel.markers])
	assert_true(panel._frame.visible, "HD 皮肤有黄铜框")
	panel._accept_at = 0
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(960, 540)
	Input.parse_input_event(click)
	# RC-471 同类：按下后必须松开，否则 Input 的左键一直按着，导致后续脚本 UiScale 推迟窗口倍率刷新。
	var release: InputEventMouseButton = click.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	for frame: int in 4:
		await get_tree().process_frame
	assert_false(panel.is_open(), "点一下关掉")
	assert_true(finished[0], "关掉后流程继续")


func _city_map() -> CityMapDef:
	var map: CityMapDef = CityMapDef.new()
	map.width = 4
	map.height = 4
	map.tiles.assign([0, 1, 2, 3, 16, 17, 18, 19, 0, 0, 0, 0, 999, 0, 0, 0])
	map.collision_meta.assign([0, 1, 2, 3])
	return map


## 海港地图：整张城市按图块集拼图（16 列一行），越界图块号留空。
func test_city_image_tiles_from_tileset_rows() -> void:
	var tiles: Image = Image.create_empty(16 * 16, 2 * 16, false, Image.FORMAT_RGBA8)
	for index: int in 32:
		var color: Color = Color8(index * 7, 255 - index * 7, 40, 255)
		tiles.fill_rect(Rect2i((index % 16) * 16, (index / 16) * 16, 16, 16), color)
	var image: Image = MapPanel.city_image(_city_map(), tiles)
	assert_eq(image.get_size(), Vector2i(64, 64), "4×4 格 × 16 像素")
	assert_eq(image.get_pixel(1 * 16 + 3, 3), tiles.get_pixel(1 * 16 + 3, 3), "图块 1")
	assert_eq(image.get_pixel(5, 16 + 5), tiles.get_pixel(5, 16 + 5), "图块 16 在第二行首")
	assert_eq(image.get_pixel(3 * 16 + 8, 16 + 8), tiles.get_pixel(3 * 16 + 8, 16 + 8), "图块 19")
	assert_eq(image.get_pixel(8, 3 * 16 + 8).a, 0.0, "越界图块号留空")


## 海港地图：标签与站位按城市格画，打开即全图（不做像素整倍放大），任意键关掉。
func test_open_city_keeps_labels_and_player_then_closes() -> void:
	var panel: MapPanel = MapPanel.new()
	panel.time_scale = 0.0
	add_child_autofree(panel)
	var names: Array[Dictionary] = [{"cell": Vector2i(1, 1), "text": "交易所"}]
	var tiles: Image = Image.create_empty(256, 240, false, Image.FORMAT_RGBA8)
	panel.open_city(_city_map(), tiles, Vector2i(2, 2), names)
	assert_true(panel.is_open())
	assert_eq(panel.cells, Vector2i(4, 4))
	assert_eq(panel.player, Vector2i(2, 2))
	assert_eq(panel.labels.size(), 1)
	assert_true(panel.markers.is_empty(), "城市图不画宝图 X")
	var view: Vector2 = panel._root.get_viewport_rect().size
	assert_almost_eq(panel._map.size.y, floorf(view.y * MapPanel.MAP_HEIGHT_RATIO), 1.0, "按高度缩放")
	panel._accept_at = 0
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	panel._input(key)
	assert_false(panel.is_open())
	panel.open_window(Vector2i.ZERO, Vector2i(48, 48), [] as Array[Vector2i])
	assert_true(panel.labels.is_empty(), "换回宝图清掉城市标签")
	assert_eq(panel.player, MapPanel.NO_CELL)


## 真实数据：设施名标签每个建筑一条，取现行设施名（与设施标题同一取法）。
func test_harbor_labels_use_current_facility_names() -> void:
	if not ready_to_walk():
		return
	var port_id: int = session.ctx.state.player_fleet().home_port_id
	var map: CityMapDef = data.city_map(port_id)
	var labels: Array[Dictionary] = main.harbor_labels(map, main.ui)
	assert_gt(labels.size(), 5, "主要设施都有标签")
	var texts: Array[String] = []
	for label: Dictionary in labels:
		var text: String = label["text"]
		assert_false(text.begins_with("ui:"), "文案键已解析：%s" % text)
		texts.append(text)
	var market: String = main.ui.label(TextRef.ui("facility.name.market"))
	assert_true(texts.has(market), "交易所在列：%s" % [texts])


## 真实数据：补给港只有码头是真门，其余 0/0 占位不上标签（原来交易所标到左上角框外）。
func test_harbor_labels_skip_placeholder_doors() -> void:
	if not ready_to_walk():
		return
	var labels: Array[Dictionary] = main.harbor_labels(data.city_map(107), main.ui)
	assert_eq(labels.size(), 1, "补给港只标码头")
	var cell: Vector2i = labels[0]["cell"]
	assert_ne(cell, Vector2i.ZERO)


## 真实数据：发布模式不读原版图，每个港的图块组都有现代底图，地图用到的图块都不透明。
func test_harbor_tiles_cover_every_port_without_classic_art() -> void:
	if not ready_to_walk():
		return
	var art: ArtResolver = ArtResolver.new(main.content_directory)
	art.strict = true
	var checked: Dictionary[int, bool] = {}
	for row: Dictionary in data.rows_for_test(&"ports"):
		var port_id: int = row["id"]
		var map: CityMapDef = data.city_map(port_id)
		if map == null or checked.has(map.map_id):
			continue
		checked[map.map_id] = true
		var id: StringName = StringName("hd2d:harbor_map:tileset_%d" % map.tileset_id)
		var texture: Texture2D = art.resolve(id, &"hd2d") as Texture2D
		assert_not_null(texture, "港 %d 有底图" % port_id)
		if texture == null:
			continue
		var tiles: Image = texture.get_image()
		tiles.decompress()
		var columns: int = tiles.get_width() / MapPanel.CITY_TILE
		for index: int in map.tiles:
			var corner: Vector2i = Vector2i(index % columns, index / columns) * MapPanel.CITY_TILE
			var block: Image = tiles.get_region(
				Rect2i(corner, Vector2i(MapPanel.CITY_TILE, MapPanel.CITY_TILE))
			)
			if block.is_invisible():
				fail_test("港 %d 的图块 %d 是空的" % [port_id, index])
				return
	assert_true(art.strict_report().is_empty(), "严格模式无缺图")


## 真实数据（RC-229）：目标设施标成目标牌，7 号门叫府邸；每条目标的设施在所在港都有门。
func test_goal_labels_exist_for_every_opening_goal() -> void:
	if not ready_to_walk():
		return
	var map: CityMapDef = data.city_map(0)
	var labels: Array[Dictionary] = main.harbor_labels(map, main.ui, [7] as Array[int])
	var marked: Array[String] = []
	for label: Dictionary in labels:
		var text: String = label["text"]
		if label["goal"]:
			marked.append(text)
	var residence: String = main.ui.label(TextRef.ui("goal.residence"))
	assert_eq(marked, [residence] as Array[String], "目标牌只写设施名（府邸），不加“目标：”")
	# 主导 11-20：目标牌与普通牌同宽，不压邻居——同一设施当不当目标，牌上的字一样。
	var plain: Array[Dictionary] = main.harbor_labels(map, main.ui)
	var market: Array[Dictionary] = main.harbor_labels(map, main.ui, [0] as Array[int])
	for index: int in plain.size():
		var goal_text: String = market[index]["text"]
		var plain_text: String = plain[index]["text"]
		assert_eq(goal_text, plain_text, "牌上文字不因当目标而变")
	for hero: int in OpeningGoal.GOALS:
		for entry: Dictionary in OpeningGoal.GOALS[hero]:
			var port: int = entry.get("to_port", OpeningGoal.HOME_PORTS[hero])
			var buildings: Array = entry["to"]
			for building: int in buildings:
				var wanted: Array[int] = [building]
				var found: bool = false
				for label: Dictionary in main.harbor_labels(data.city_map(port), main.ui, wanted):
					found = found or label["goal"]
				assert_true(found, "%s：%d 港 %d 号门" % [entry["text"], port, building])


## A2 城市 07：HD 皮肤下目标设施用红蜡封、主角位置用金环（有切图时）；像素皮肤仍程序画。
func test_city_markers_use_cut_art_in_hd() -> void:
	var panel: MapPanel = MapPanel.new()
	panel.art = ArtResolver.new()
	add_child_autofree(panel)
	assert_not_null(panel._marker("goal"), "目标红蜡封")
	assert_not_null(panel._marker("self"), "主角金环")


## A2 城市 07：HD 海港地图换羊皮纸面板，卷轴标题写宿主给的标题。
func test_city_map_paper_frame_and_title_in_hd() -> void:
	var panel: MapPanel = MapPanel.new()
	panel.time_scale = 0.0
	panel.art = ArtResolver.new()
	add_child_autofree(panel)
	panel.title = "海港地图"
	var tiles: Image = Image.create_empty(256, 240, false, Image.FORMAT_RGBA8)
	panel.open_city(_city_map(), tiles, Vector2i(2, 2), [] as Array[Dictionary])
	assert_true(panel._title.visible, "卷轴标题")
	assert_eq(panel._title.text, "海港地图")
	assert_true(panel._frame.get_theme_stylebox(&"panel") is StyleBoxTexture)
	assert_lt(panel._title.position.y, panel._frame.position.y, "卷轴压在面板顶边上")
