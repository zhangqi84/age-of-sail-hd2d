# 验收：无（城市路人行走动画录像夹具；非 GUT，带窗口运行，窗口须在前台）。
# 在港口城市里找一块空地，主角站在中间，两名路人（槽 0 = walker_a、槽 1 = walker_b）依次侧走、朝镜头走、
# 背向镜头走，最后主角下左上右各走 3 格作对比；每帧存一张 PNG，再用 ffmpeg 合成动图。
# 用法（--fixed-fps 让补间与计时按固定步长推进，存图慢也不会丢帧）：
# godot --path . --fixed-fps 30 -s res://tests/visual/capture_npc44_walk.gd --
#   --outpath <目录> --data <内容目录> [--port 0] [--size 1920x1080] [--speed 1.0] [--zoom 1.0]
#   [--sprites '{"pixel_aa": false}']（覆盖城市描述 sprites 段的键，对比人物表现参数用）
#   [--post '{"focus_band": 0.25}']（覆盖城市描述 post 段的键，对比移轴等后期用）
#   [--hero 0]（主角 0–5）[--short]（只录主角下左上右走一圈，路人站着）
#   [--cycle 45]（临时覆盖两名路人走路的 distance_per_cycle_px，对比步长用）
# --zoom：镜头距离倍率（大于 1 拉远）。验收录像一律 1920×1080、默认镜头距离（2026-10-25 主导定）：
# 拉远或小窗口时人物在屏幕上不足 1 倍，描边会丢像素（#556）。只有找不到带前景余量的空地时才自动拉远到
# FALLBACK_ZOOM，并在画面左上角与日志里标明。空地优先选北边（画面后方）紧挨建筑的街道，人物背后有房子。
extends SceneTree

## 空地：宽 WIDTH 格、高 HEIGHT 格都不挡路；主角站在 (4, 2)。街巷窄的港（如 27、42）找不到时退到 SMALL。
const WIDTH: int = 9
const HEIGHT: int = 6
const SMALL: Vector2i = Vector2i(7, 5)
## 找不到带前景余量的空地时自动拉远的倍率。
const FALLBACK_ZOOM: float = 1.25
## 空地四周留 MARGIN 格、镜头一侧（南）再多留 FRONT 行不挡路，免得前景建筑或屋顶挡住人物。
const MARGIN: int = 1
const FRONT: int = 6
var _output: String
var _port: int = 0
var _size: Vector2i = Vector2i(1920, 1080)
var _speed: float = 1.0
var _zoom: float = 1.0
var _sprites: Dictionary = {}
var _post: Dictionary = {}
var _cycle: float = 0.0
var _hero: int = 0
var _short: bool = false
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _frame: int = 0
## 实际用的空地尺寸与主角站位（找不到 WIDTH × HEIGHT 时退到 SMALL）。
var _area: Vector2i = Vector2i(WIDTH, HEIGHT)
var _hero_spot: Vector2i = Vector2i(4, 2)
var _recording: bool = false
var _last: PackedByteArray = PackedByteArray()
var _stale: int = 0


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("npc44-walk")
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
			"--speed":
				_speed = value.to_float()
			"--zoom":
				_zoom = value.to_float()
			"--hero":
				_hero = value.to_int()
			"--short":
				_short = true
				index -= 1
			"--cycle":
				_cycle = value.to_float()
			"--post":
				var post: Variant = JSON.parse_string(value)
				if post is Dictionary:
					_post = post
			"--sprites":
				var parsed: Variant = JSON.parse_string(value)
				if parsed is Dictionary:
					_sprites = parsed
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _recording:
		# 窗口不在前台时 macOS 不再绘制，读回的是旧帧；先强制画一帧再读。
		RenderingServer.force_draw(false)
		var image: Image = root.get_texture().get_image()
		var pixels: PackedByteArray = image.get_data()
		if pixels == _last:
			_stale += 1
		_last = pixels
		image.save_png(_output.path_join("frame_%05d.png" % _frame))
		_frame += 1
	return false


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
	session.adopt(GameState.new_game(data, _hero))
	main.session = session
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	view.animation_speed = _speed
	view.hero.time_scale = _speed
	if not _post.is_empty():
		var desc: Dictionary = view.stage.desc.duplicate(true)
		var post_desc: Dictionary = Hd2dSceneDesc.section(desc, "post")
		post_desc.merge(_post, true)
		desc["post"] = post_desc
		view.stage.configure(desc)
		print("NK2_NPC44 post=%s" % JSON.stringify(post_desc))
	_dress(view)
	while view.is_building():
		await process_frame
	var walk: CityWalkState = city._walk
	var origin: Vector2i = _open_area(walk.map, walk.position(), FRONT)
	# 街巷窄的港（如 27、42）镜头一侧留不出 FRONT 行：先不留前景行，再退到 SMALL；录像里前景可能有屋顶。
	var zoom: float = _zoom
	var reason: String = "--zoom 指定"
	if origin.x < 0:
		origin = _open_area(walk.map, walk.position(), 0)
		zoom = maxf(zoom, FALLBACK_ZOOM)
		reason = "找不到带前景余量的空地"
	if origin.x < 0:
		_area = SMALL
		_hero_spot = Vector2i(3, 2)
		origin = _open_area(walk.map, walk.position(), 0)
	if origin.x < 0:
		push_error("NK2_NPC44 找不到 %d×%d 的空地" % [_area.x, _area.y])
		ToolQuit.quit(self, 1)
		return
	view.stage.rig.distance *= maxf(0.1, zoom)
	if not is_equal_approx(zoom, 1.0):
		_mark_zoom(zoom, reason)
	_place_hero(walk, origin + _hero_spot)
	var walker_a: CityActor = _actor(0, origin + Vector2i(_area.x - 1, 1), 3)
	var walker_b: CityActor = _actor(1, origin + Vector2i(0, 3), 1)
	walk.actors = [walker_a, walker_b]
	view.refresh()
	if _cycle > 0.0:
		for node: Node in view.actors.get_children():
			var sprite: Hd2dCharacter = node as Hd2dCharacter
			for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS:
				var entry: Dictionary = sprite.sequence(Hd2dSpriteAnimator.WALK, direction)
				if not entry.is_empty():
					entry["distance_per_cycle_px"] = _cycle
		print("NK2_NPC44 cycle=%.1f" % _cycle)
	print("NK2_NPC44 origin=%s hero=%s step=%.2f" % [origin, walk.position(), view.step_duration()])
	await _wait(1.0)
	_recording = true
	await _wait(1.0)
	if not _short:
		await _walkers(view, origin, walker_a, walker_b)
	# 第四段：主角下、左、上、右各走 3 格作对比。
	# 主角在空地里走一圈：下、左、上、右各 3 格（四个方向都录到），回到原位。
	var hero_steps: Array[int] = [2, 2, 2, 3, 3, 3, 0, 0, 0, 1, 1, 1]
	for direction: int in hero_steps:
		var start: Vector2i = walk.position()
		if CityWalkRules.step(walk, direction):
			await view.play_step(start, walk.position(), direction)
	view.hero.settle()
	await _wait(1.5)
	_recording = false
	await _wall_shot(view, walk, origin, walker_a, walker_b)
	# 像素动画在 30 fps 下连续几帧不变是正常的，stale 只作参考，不判失败。
	print("NK2_NPC44 frames=%d unchanged=%d path=%s" % [_frame, _stale, _output])
	ToolQuit.quit(self, 0)


## 全图找离主角最近、WIDTH × HEIGHT 连同四周与镜头一侧都不挡路的空地，返回左上格；找不到为 (-1, -1)。
func _open_area(map: CityMapDef, near: Vector2i, front: int) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_gap: int = 1 << 30
	for y: int in range(MARGIN + 2, map.height - _area.y - front - MARGIN):
		for x: int in range(MARGIN, map.width - _area.x - MARGIN):
			if not _is_open(map, Vector2i(x, y), front):
				continue
			# 后方（北边两行）每有一格建筑减一大截：优先背后有房子的街道，再取离主角近的。
			var gap: int = (
				(Vector2i(x, y) + _hero_spot - near).length_squared()
				- _backdrop(map, Vector2i(x, y)) * 4096
			)
			if gap < best_gap:
				best = Vector2i(x, y)
				best_gap = gap
	return best


## 空地北边（画面后方）两行里挡路格（建筑、墙）的数目。
func _backdrop(map: CityMapDef, origin: Vector2i) -> int:
	var count: int = 0
	var rows: Array[int] = [-MARGIN - 2, -MARGIN - 1]
	for dy: int in rows:
		for dx: int in range(-MARGIN, _area.x + MARGIN):
			if CityMapRules.is_blocked(map, origin + Vector2i(dx, dy)):
				count += 1
	return count


func _is_open(map: CityMapDef, origin: Vector2i, front: int) -> bool:
	for dy: int in range(-MARGIN, _area.y + front + MARGIN):
		for dx: int in range(-MARGIN, _area.x + MARGIN):
			if CityMapRules.is_blocked(map, origin + Vector2i(dx, dy)):
				return false
	return true


## 镜头不是默认距离时在画面左上角标明（验收看录像时知道人物比实际游戏小）。
func _mark_zoom(zoom: float, reason: String) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 100
	var label: Label = Label.new()
	label.text = "镜头拉远 ×%.2f（%s）" % [zoom, reason]
	label.position = Vector2(16, 16)
	label.add_theme_font_size_override(&"font_size", 28)
	label.add_theme_color_override(&"font_color", Color.YELLOW)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 6)
	layer.add_child(label)
	root.add_child(layer)
	print("NK2_NPC44 zoom=%.2f（%s）" % [zoom, reason])


## 按 --sprites 覆盖人物表现参数并重新装扮主角（路人在 refresh 时按同一份描述装扮）。
## 旧版视图没有 dress() 时跳过。
func _dress(view: Hd2dCityView) -> void:
	if _sprites.is_empty() or not view.hero.has_method(&"dress"):
		return
	var merged: Dictionary = view.get(&"_sprites_desc")
	merged = merged.duplicate(true)
	merged.merge(_sprites, true)
	view.set(&"_sprites_desc", merged)
	view.hero.call(&"dress", merged)
	print("NK2_NPC44 sprites=%s" % JSON.stringify(merged))


## 路人三段：侧走、朝镜头走、背向镜头走。
func _walkers(
	view: Hd2dCityView, origin: Vector2i, walker_a: CityActor, walker_b: CityActor
) -> void:
	# 第一段：侧走，walker_a 向左、walker_b 向右，各 8 格。
	for step: int in _area.x - 1:
		_move(walker_a, 3)
		_move(walker_b, 1)
		view.refresh()
		await _wait(view.step_duration())
	await _wait(1.5)
	# 第二段：朝镜头走（向下），各 5 格。
	_jump(walker_a, origin + Vector2i(1, 0), 2)
	_jump(walker_b, origin + Vector2i(_area.x - 2, 0), 2)
	view.refresh()
	await _wait(1.0)
	for step: int in _area.y - 1:
		_move(walker_a, 2)
		_move(walker_b, 2)
		view.refresh()
		await _wait(view.step_duration())
	await _wait(1.5)
	# 第三段：背向镜头走（向上），各 5 格。
	for step: int in _area.y - 1:
		_move(walker_a, 0)
		_move(walker_b, 0)
		view.refresh()
		await _wait(view.step_duration())
	await _wait(1.5)


## 贴墙站位截图 wall.png：两名路人站到空地北边紧挨建筑的格子上朝镜头，核对后仰（头部后移）与拉伸（变高）
## 会不会插进背后的墙或顶到屋檐。
func _wall_shot(
	view: Hd2dCityView, walk: CityWalkState, origin: Vector2i, a: CityActor, b: CityActor
) -> void:
	var spots: Array[Vector2i] = []
	for dx: int in range(-MARGIN, _area.x + MARGIN):
		var cell: Vector2i = origin + Vector2i(dx, -MARGIN)
		if CityMapRules.is_blocked(walk.map, cell + Vector2i(0, -1)):
			spots.append(cell)
	if spots.size() < 2:
		print("NK2_NPC44 wall=none")
		return
	_jump(a, spots[0], 2)
	_jump(b, spots[spots.size() - 1], 2)
	_place_hero(walk, spots[0] + Vector2i(2, 2))
	view.refresh()
	await _wait(1.0)
	RenderingServer.force_draw(false)
	var path: String = _output.path_join("wall.png")
	root.get_texture().get_image().save_png(path)
	print("NK2_NPC44 wall=%s %s path=%s" % [spots[0], spots[spots.size() - 1], path])


func _place_hero(walk: CityWalkState, cell: Vector2i) -> void:
	walk.camera = Vector2i(clampi(cell.x - 11, 0, 72), clampi(cell.y - 11, 0, 72))
	walk.relative = cell - walk.camera


func _actor(slot: int, cell: Vector2i, direction: int) -> CityActor:
	var actor: CityActor = CityActor.new()
	actor.slot = slot
	actor.position = cell
	actor.direction = direction
	return actor


## core 城市方向：0 上、1 右、2 下、3 左。
func _move(actor: CityActor, direction: int) -> void:
	var steps: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	actor.direction = direction
	actor.position += steps[direction]


func _jump(actor: CityActor, cell: Vector2i, direction: int) -> void:
	actor.position = cell
	actor.direction = direction


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
