# 验收：无（城市人物俯角补偿核对截图；非 GUT，带窗口运行，窗口须在前台）。
# hd2d.md §5 城市人物的俯角补偿（2026-10-25 用户批准 stretch）：拉伸后人物高约 1.39 倍，
# 核对门口、屋檐下、拱廊下几类站位会不会顶穿或被切掉。
# 每处站位同一机位拍三张：<名>_off.png（不补偿）、<名>_stretch.png（拉伸）、<名>_contact.png（拉伸并加深接触影）；
# 第一处屋檐下站位另拍夜晚一张 <名>_night.png。
# 用法：godot --path . -s res://tests/visual/capture_char_stretch.gd --
#   --outpath <目录> --data <内容目录> [--port 0] [--size 1920x1080] [--contact 0.4]
extends SceneTree

## 每类站位最多拍几处。
const PER_KIND: int = 2
## 算作建筑立面的图块类别（屋檐下站位的头部两行须都是）。不含屋顶：头部一带是屋顶的格子在建筑背后，
## 屋顶挡在镜头前，拍到的是遮挡半透明而不是屋檐下（2026-10-25 spots22 复验发现）。
const FACADE: Array[String] = ["wall", "window", "door", "arcade", "sign"]
var _output: String
var _port: int = 0
var _size: Vector2i = Vector2i(1920, 1080)
var _contact: float = 0.4
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("char-stretch")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--port":
				_port = value.to_int()
			"--contact":
				_contact = value.to_float()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(_size)
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	if not _data.is_empty():
		main.content_directory = _data
	var data: GameData = GameData.load_from(main.content_directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	while view.is_building():
		await process_frame
	var walk: CityWalkState = city._walk
	var base: Dictionary = view._sprites_desc.duplicate(true)
	var spots: Array = _spots(walk.map)
	print("NK2_STRETCH port=%d spots=%s" % [_port, spots])
	for spot: Array in spots:
		var label: String = spot[0]
		var cell: Vector2i = spot[1]
		_place_hero(walk, cell)
		walk.actors = _companions(walk.map, cell)
		view.refresh()
		var variants: Dictionary = {
			"off": {"lean": "off"},
			"stretch": {"lean": "stretch"},
			"contact": {"lean": "stretch", "contact_shadow": {"opacity": _contact}},
		}
		for suffix: String in variants:
			var override: Dictionary = variants[suffix]
			var merged: Dictionary = base.duplicate(true)
			merged.merge(override, true)
			if override.has("contact_shadow"):
				var shadow: Dictionary = base.get("contact_shadow", {})
				shadow = shadow.duplicate()
				var deeper: Dictionary = override["contact_shadow"]
				shadow.merge(deeper, true)
				merged["contact_shadow"] = shadow
			_dress(view, merged)
			await _wait(0.6)
			RenderingServer.force_draw(false)
			var path: String = _output.path_join("p%d_%s_%s.png" % [_port, label, suffix])
			root.get_texture().get_image().save_png(path)
	# 夜晚：第一处屋檐下站位再拍一张（拉伸、缺省接触影），核对夜晚调色下的接触影与投影。
	for spot: Array in spots:
		var label: String = spot[0]
		if not label.begins_with("eave"):
			continue
		var cell: Vector2i = spot[1]
		_place_hero(walk, cell)
		walk.actors = _companions(walk.map, cell)
		view.refresh()
		_dress(view, base)
		var night: Hd2dLightPreset = Hd2dLightPreset.from_desc(
			Hd2dSceneDesc.new().lights(), &"night"
		)
		view.stage.apply_light(night)
		view.hero.set_sprite_tint(night.sprite_tint)
		for node: Node in view.actors.get_children():
			var sprite: Hd2dCharacter = node as Hd2dCharacter
			if sprite != null:
				sprite.set_sprite_tint(night.sprite_tint)
		await _wait(0.6)
		RenderingServer.force_draw(false)
		var path: String = _output.path_join("p%d_%s_night.png" % [_port, label])
		root.get_texture().get_image().save_png(path)
		break
	print("NK2_STRETCH done path=%s" % _output)
	ToolQuit.quit(self, 0)


## 站位：门口（door 格，主角站门前）、屋檐下（头部所在两行都是建筑图块的可走格）、拱廊下（头部一带有拱廊
## 或垂檐图块的可走格）。图块类别取自 content/hd2d/tileset_<组>.json；水面、岸边不算建筑。
## 两两相隔至少 6 格，免得几张图拍到同一处。
func _spots(map: CityMapDef) -> Array:
	var categories: Dictionary = _categories(map.tileset_id)
	var result: Array = []
	var taken: Array[Vector2i] = []
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		if _count(result, "door") < PER_KIND and _usable(map, cell, taken):
			result.append(["door%d" % _count(result, "door"), cell])
			taken.append(cell)
	for y: int in range(2, map.height - 3):
		for x: int in range(2, map.width - 3):
			var cell: Vector2i = Vector2i(x, y)
			if not _usable(map, cell, taken):
				continue
			var head: Array[String] = []
			for dy: int in [-1, 0]:
				for dx: int in [0, 1]:
					var tile: int = map.tiles[(y + dy) * map.width + x + dx]
					var kind: String = categories.get(tile, "")
					head.append(kind)
			if _count(result, "arcade") < PER_KIND and head.has("arcade"):
				result.append(["arcade%d" % _count(result, "arcade"), cell])
				taken.append(cell)
			elif (
				_count(result, "eave") < PER_KIND
				and CityMapRules.door_at(map, cell) < 0
				and FACADE.has(head[0])
				and FACADE.has(head[2])
			):
				result.append(["eave%d" % _count(result, "eave"), cell])
				taken.append(cell)
	return result


## 图块号 → 类别；拱廊（arch）与带垂檐贴花（awning）的图块记作 "arcade"。
func _categories(tileset_id: int) -> Dictionary:
	var result: Dictionary = {}
	var rows: Variant = Hd2dSceneDesc.new().tileset(tileset_id).get("tiles", [])
	if not rows is Array:
		return result
	var list: Array = rows
	for row: Variant in list:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		var tile: int = int(Hd2dSceneDesc.number(entry, "id", -1.0))
		var kind: String = Hd2dSceneDesc.text(entry, "category", "")
		if kind == "arch" or Hd2dSceneDesc.text(entry, "decal", "") == "awning":
			kind = "arcade"
		result[tile] = kind
	return result


## 可走且离已选站位至少 6 格。
func _usable(map: CityMapDef, cell: Vector2i, taken: Array[Vector2i]) -> bool:
	if cell.x < 3 or cell.y < 3 or cell.x >= map.width - 4 or cell.y >= map.height - 4:
		return false
	if CityMapRules.is_blocked(map, cell):
		return false
	for other: Vector2i in taken:
		if absi(other.x - cell.x) + absi(other.y - cell.y) < 6:
			return false
	return true


## 两名路人：同一行左右各找最近的可走格（相隔 2–4 格）；找不到就少放一个，不放进墙里
## （放进墙里会被主角周围的遮挡半透明透出来，看着像穿墙）。
func _companions(map: CityMapDef, cell: Vector2i) -> Array[CityActor]:
	var result: Array[CityActor] = []
	for side: int in [-1, 1]:
		for distance: int in range(2, 5):
			var spot: Vector2i = cell + Vector2i(side * distance, 0)
			if not CityMapRules.is_blocked(map, spot):
				result.append(_actor(result.size(), spot, 2))
				break
	return result


func _count(result: Array, kind: String) -> int:
	var total: int = 0
	for spot: Array in result:
		var label: String = spot[0]
		if label.begins_with(kind):
			total += 1
	return total


func _dress(view: Hd2dCityView, sprites: Dictionary) -> void:
	view._sprites_desc = sprites
	view.hero.dress(sprites)
	for node: Node in view.actors.get_children():
		var sprite: Hd2dCharacter = node as Hd2dCharacter
		if sprite != null:
			sprite.dress(sprites)


func _place_hero(walk: CityWalkState, cell: Vector2i) -> void:
	walk.camera = Vector2i(clampi(cell.x - 11, 0, 72), clampi(cell.y - 11, 0, 72))
	walk.relative = cell - walk.camera


func _actor(slot: int, cell: Vector2i, direction: int) -> CityActor:
	var actor: CityActor = CityActor.new()
	actor.slot = slot
	actor.position = cell
	actor.direction = direction
	return actor


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
