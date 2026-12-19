# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city.md §4.6；hd2d.md §5；hd2d-character-walk.md E3、E9；审计 CITY-20、HD2D-21、ART-27。
# 路人走一格时播 walk 并按 Hd2dCityStroll 匀速走到新格（RC-162）；走完在 walk 留一个格步的宽限期再停步回 idle（E3）；跳格或新出现时直接落位。
# 人物换用人物材质并挂接触影（E1、E2、E7），移轴焦带对准主角所在行（E6）。
# 门由门贴花表现：贴花有图时不画门格占位方块，缺图时才画。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")


func _lisbon() -> CityMapDef:
	return _city("000")


func _city(map_id: String) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%s.json" % map_id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _view(map: CityMapDef, art: ArtResolver, speed: float) -> Hd2dCityView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, art, speed)
	view.enter(0, walk)
	return view


func _door_marks(view: Hd2dCityView) -> int:
	var count: int = 0
	for child: Node in view._geometry.get_children():
		if String(child.name).begins_with("DoorMark_"):
			count += 1
	return count


func _valid_doors(map: CityMapDef) -> int:
	var count: int = 0
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		if Hd2dCitySigns.is_valid_door(map, Vector2i(x, y), building):
			count += 1
	return count


func test_walker_steps_with_walk_frames_and_snaps_on_jump() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 4.0)
	var walker: CityActor = CityActor.new()
	walker.slot = 0
	walker.position = view.walk.position() + Vector2i(2, 0)
	walker.direction = 1
	view.walk.actors = [walker]
	view.refresh()
	var sprite: Hd2dCharacter = view.actors.get_child(0)
	assert_eq(sprite.position, view.feet_point(walker.position), "新出现直接落位")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.IDLE)
	# RC-162：路人按 Hd2dCityStroll 匀速走，_stroll_frame 按固定 1/60 秒推进（不依赖帧率）；连走 20 格。
	# E3：走完一格后在 walk 留宽限期，下一步接着累计相位，8 帧都播得到；E9：位置在 1/64 米网格上。
	var seen: Dictionary = {}
	var tick: float = 1.0 / 60.0
	# 只核对相位跨格累计：去掉换帧上限（行走专项 B1 丙的缺省 1.6），相位才等于走过的距离。
	var cap: float = Hd2dCharacter.walk_cycle_cap_hz
	Hd2dCharacter.walk_cycle_cap_hz = 0.0
	for walked: int in 20:
		var start: Vector3 = sprite.position
		walker.position += Vector2i(1, 0)
		view.refresh()
		assert_eq(sprite.animator.state, Hd2dSpriteAnimator.WALK, "走一格播 walk（第 %d 格）" % walked)
		assert_eq(sprite.position, start, "从原位起走，不瞬移")
		view._stroll_frame(tick)
		var midway: Vector3 = sprite.position
		view.refresh()
		assert_eq(sprite.animator.state, Hd2dSpriteAnimator.WALK, "刷新不打断走到一半的路人")
		assert_eq(sprite.position, midway, "刷新不改走到一半的位置")
		var target: Vector3 = view.feet_point(walker.position)
		for part: int in 600:
			if sprite.position == target:
				break
			view._stroll_frame(tick)
			seen[sprite.animator.frame] = true
			assert_eq(view.snap_point(sprite.position), sprite.position, "位置与镜头取整设置一致")
		assert_almost_eq(sprite.animator.distance_px, 64.0 * (walked + 1), 1.0, "相位跨格累计")
		assert_eq(sprite.position, target, "走完落在新格")
		assert_eq(sprite.animator.state, Hd2dSpriteAnimator.WALK, "宽限期内仍在 walk")
	if sprite.has_art() and sprite.animator.distance_per_cycle_px <= 64.0 * 20.0:
		assert_eq(seen.size(), sprite.animator.frame_count, "一循环的每一帧都播到（不再只播前半）")
	view._stroll_frame(view.step_duration() * 1.01)
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.IDLE, "宽限期过后停步回 idle")
	walker.position += Vector2i(3, 0)
	view.refresh()
	assert_eq(sprite.position, view.feet_point(walker.position), "跳格直接落位")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.IDLE)
	Hd2dCharacter.walk_cycle_cap_hz = cap
	view.leave()


## RC-162（用户 2026-11-01 复看）：core 每个空闲帧以 1/3 概率让路人走一格；画面保留走走停停。
## 行走专项 B1（用户 2026-11-10 选定方案丙）：走的时候速度平滑，最快不超过散步速度的 CATCHUP_MAX 倍，
## 队列超过 CATCHUP_AFTER 格才加速追上，不再瞬移对齐。
func test_walker_walks_smoothly_and_stops_between_steps() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 1.0)
	var walker: CityActor = CityActor.new()
	walker.slot = 0
	walker.position = view.walk.position() + Vector2i(2, 0)
	walker.direction = 1
	view.walk.actors = [walker]
	view.refresh()
	var sprite: Hd2dCharacter = view.actors.get_child(0)
	var stroll: Hd2dCityStroll = view._strolls[0]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 162
	var tick: float = 1.0 / 60.0
	var frame: float = CityActorRules.IDLE_FRAME_MODERN_MSEC / 1000.0
	var pace: float = view.cell_size / Hd2dCityStroll.CELL_S
	var clock: float = 0.0
	var walking: int = 0
	var too_fast: int = 0
	var jerk: int = 0
	var standing: int = 0
	var last_speed: float = 0.0
	for index: int in 60 * 30:
		clock += tick
		if clock >= frame:
			clock -= frame
			if rng.randi_range(0, 2) == 0:
				walker.position += Vector2i(1, 0)
				view.refresh()
		var queued: bool = not stroll.points.is_empty()
		var aligned: int = stroll.aligned
		var before: Vector3 = sprite.position
		view._stroll_frame(tick)
		var speed: float = before.distance_to(sprite.position) / tick
		if not queued:
			standing += 1
		elif not stroll.points.is_empty() and stroll.aligned == aligned:
			# 这一帧从头到尾都在走（没走空）：不超过追赶上限，相邻帧速度变化不超过缓动的加速度。
			walking += 1
			too_fast += 0 if speed <= pace * Hd2dCityStroll.CATCHUP_MAX * 1.02 else 1
			var accel: float = pace / Hd2dCityStroll.EASE_S
			jerk += 0 if absf(speed - last_speed) <= accel * tick * 1.05 + 0.02 * pace else 1
		# 这一帧把队列走空＝到站停下（Hd2dCityStroll 把速度清零）；下一帧若紧接着来新格，是从停下重新缓起，
		# 不拿到站那一帧的余速来比（每格 0.6 秒后这种衔接更常碰到，0.45 秒时同样存在）。
		last_speed = 0.0 if stroll.points.is_empty() else speed
	assert_gt(walking, 600, "大部分时间在走")
	assert_eq(too_fast, 0, "最快不超过散步速度的 CATCHUP_MAX 倍")
	assert_eq(jerk, 0, "速度平滑变化，不突变")
	assert_gt(standing, 60, "core 没给下一格时停下，保留走走停停")
	assert_eq(stroll.aligned, 0, "不再瞬移对齐")
	view.leave()


func test_characters_dressed_and_tilt_focus_follows_hero() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	var walker: CityActor = CityActor.new()
	walker.slot = 0
	walker.position = view.walk.position() + Vector2i(2, 0)
	view.walk.actors = [walker]
	view.refresh()
	var sprite: Hd2dCharacter = view.actors.get_child(0)
	var dressed: Array[Hd2dCharacter] = [view.hero, sprite]
	for character: Hd2dCharacter in dressed:
		assert_not_null(character.sprite_material, "人物材质（E2、E7）：" + character.name)
		assert_not_null(character.contact_shadow, "接触影（E1）：" + character.name)
	# E6：移轴焦带对准主角身体所在的画面行。
	var camera: Camera3D = view.stage.camera()
	var body: Vector3 = view.hero.position + Vector3(0, Hd2dCityView.FADE_CENTER_HEIGHT, 0)
	var size: Vector2 = view.get_viewport().get_visible_rect().size
	var row: float = clampf(camera.unproject_position(body).y / size.y, 0.2, 0.8)
	assert_almost_eq(view.stage.tilt_focus(), row, 0.001)
	view.leave()


## RC-163（RC5 多城）：主角贴门站着时身后的立面越往上越靠近镜头，屏幕圆按深度把它当成挡人的、大片抖动透明。
## 视图把主角脚下的 z 交给淡出材质（focus_z），着色器只淡出比它更靠南的面。
func test_circle_fade_only_south_of_hero() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	view._focus(view.hero.position)
	var materials: Array[ShaderMaterial] = (
		view.geometry.fade_materials + view.geometry.tree_fade_materials
	)
	assert_gt(materials.size(), 0, "有淡出材质")
	for material: ShaderMaterial in materials:
		var feet: float = material.get_shader_parameter(&"focus_z")
		assert_almost_eq(feet, view.hero.position.z, 0.001, "屏幕圆的南北分界是主角脚下")
	view.leave()


func test_door_placeholder_only_when_door_decal_art_missing() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	assert_eq(_door_marks(view), 0, "门贴花有图时不画占位方块")
	view.leave()
	var bare: Hd2dCityView = _view(
		map, ArtResolver.new("user://missing-data", "user://missing-art"), 0.0
	)
	assert_eq(_door_marks(bare), _valid_doors(map), "缺图时每个有效门一块占位")
	bare.leave()


## 门左右两格的路人与站位人物（CityActorRules.initial_actors）原版站在建筑格上：画面挪到墙外，
## 两脚下那一行不是盒体，人不再卡在墙里（用户 2026-11-06 指出马六甲；新大陆 42–56 号港每港 3–7 人）；
## core 的格子不动。取 42 号港。
func test_door_side_actors_stand_clear_of_walls() -> void:
	var map: CityMapDef = _city("042")
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	var moved: int = 0
	for actor: CityActor in CityActorRules.initial_actors(map):
		if actor.position.x >= 200:
			continue
		var feet: Vector3 = view.feet_point(actor.position)
		var shown: Vector3 = view._actor_point(actor.position)
		assert_eq(shown.x, feet.x, "只往南挪")
		assert_gte(shown.z, feet.z)
		if shown.z > feet.z:
			moved += 1
		var row: int = floori(shown.z / view.cell_size)
		for column: int in [actor.position.x, actor.position.x + 1]:
			assert_false(
				view.geometry.is_solid(Vector2i(column, row)),
				"槽 %d %s 两脚不在盒体里" % [actor.slot, actor.position]
			)
	assert_gt(moved, 0, "42 号港门旁有人原本站在建筑格上")


## RC-254：补给港地图除码头外的门都是 0/0 占位，跟着这些门的开局人物站在地图左上角，画面不画；
## 跟着码头（真门）的人照常画。
func test_actors_of_placeholder_doors_are_not_drawn() -> void:
	var map: CityMapDef = _city("100")
	if map == null:
		return
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	view.walk.actors = CityActorRules.initial_actors(map)
	view.refresh()
	var corner: int = 0
	var drawn: int = 0
	for actor: CityActor in view.walk.actors:
		# 地图外（255,255 或 u8 回绕到 254）的人照常建节点，只是不在画面里。
		if maxi(actor.position.x, actor.position.y) <= 3:
			corner += 1
		else:
			drawn += 1
	assert_gt(corner, 0, "补给港有跟着占位门站在角落的人")
	assert_eq(view.actors.get_child_count(), drawn, "角落的人不画，其余照常")


## 反馈第 2 批（#9）：连续移动开启时，即使动画速度设为“立即”(0.0)，漫步 NPC 走 1 格或 2 格仍走平滑过渡
## 而非逐格瞬移，且朝向按实际步差派生、停步宽限期封顶 0.25 秒；跳 3 格仍直接落位。
func test_walker_strolls_smoothly_when_anim_speed_zero_and_on_two_cell_step() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var was_continuous: bool = Hd2dCityView.continuous_default
	Hd2dCityView.continuous_default = true
	var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 0.0)
	var walker: CityActor = CityActor.new()
	walker.slot = 0
	walker.position = view.walk.position() + Vector2i(2, 0)
	walker.direction = 0
	view.walk.actors = [walker]
	view.refresh()
	var sprite: Hd2dCharacter = view.actors.get_child(0)
	var start: Vector3 = sprite.position
	# 1 格步进：动画速度=0 但连续移动开启，仍平滑走过去而不瞬移；朝向按实际东移派生为 right。
	walker.position += Vector2i(1, 0)
	view.refresh()
	assert_eq(sprite.position, start, "anim_speed=0 时走 1 格不瞬移")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.WALK, "播行走态")
	assert_eq(sprite.animator.direction, &"right", "朝向按实际位移派生")
	view._stroll_frame(0.1)
	assert_gt(sprite.position.x, start.x, "平滑前移")
	assert_lt(sprite.position.x, view.feet_point(walker.position).x, "尚未一步跳到终点")
	# 2 格步进（偶发连步追帧）：同样走平滑过渡不瞬移。
	var mid: Vector3 = sprite.position
	walker.position += Vector2i(2, 0)
	view.refresh()
	assert_eq(sprite.position, mid, "2 格内步进仍平滑过渡不瞬移")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.WALK)
	# 跳 3 格（大跳/重置）：直接落位回 idle。
	walker.position += Vector2i(3, 0)
	view.refresh()
	assert_eq(sprite.position, view.feet_point(walker.position), "跳 3 格直接落位")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.IDLE)
	assert_almost_eq(
		Hd2dCityStroll.grace_seconds(0.8, true),
		Hd2dCityStroll.MAX_GRACE_S,
		0.001,
		"有步长时宽限期封顶 0.25 秒"
	)
	assert_almost_eq(
		Hd2dCityStroll.grace_seconds(0.0, true),
		Hd2dCityStroll.MAX_GRACE_S,
		0.001,
		"连续行走下 anim_speed=0 仍保留 0.25 秒平滑宽限"
	)
	assert_eq(Hd2dCityStroll.grace_seconds(0.0, false), 0.0, "非连续模式零步长无宽限")
	# leave 后再复用同图 enter：清掉残留漫步队列，不会继续走离开前的旧队列。
	walker.position += Vector2i(1, 0)
	view.refresh()
	var queued: Hd2dCityStroll = view._strolls[0]
	assert_gt(queued.points.size(), 0, "离开前队列有未走完的格")
	view.leave()
	assert_true(view._strolls.is_empty(), "leave 后清空残留漫步队列")
	view.enter(0, view.walk)
	var reopened: Hd2dCityStroll = view._strolls[0]
	assert_true(reopened.points.is_empty(), "重进同图后直接按规则落位、队列为空")
	view.leave()
	Hd2dCityView.continuous_default = was_continuous


## 真实城市地图回归（里斯本 000、新大陆 042、马六甲 086）：
## 进城 clear_door_zones 后，所有有效 0..3 号漫步路人都在可走空地且离门 > 2 格。
func test_real_cities_clear_door_zones_keeps_all_walkers_out_of_doors() -> void:
	for map_id: String in ["000", "042", "086"]:
		var map: CityMapDef = _city(map_id)
		if map == null:
			return
		var walk: CityWalkState = CityWalkRules.enter(map, int(map_id))
		var actors: Array[CityActor] = CityActorRules.initial_actors(map)
		CityActorRules.clear_door_zones(map, actors, walk.position())
		for slot: int in 4:
			var pos: Vector2i = actors[slot].position
			assert_false(
				CityMapRules.is_blocked(map, pos), "城 %s 槽 %d 落在可走空地 %s" % [map_id, slot, pos]
			)
			assert_gt(
				CityActorRules.nearest_door_distance(map, pos),
				CityActorRules.DOOR_KEEP_OUT_RADIUS,
				"城 %s 槽 %d 离所有有效门 > 2 格：%s" % [map_id, slot, pos]
			)


## 真实 035、098 港夜间往返回归（Astra 二轮复审 P2）：夜间进城后主角走入 2 号漫步路人落点再退回，
## 路人格位与画面脚点均不发生 4 格往返瞬移、零随机、无误进门；夜间读档同格避让在首拍与转昼后同样稳定。
func test_night_round_trip_across_walker_in_real_ports_035_and_098_stays_put() -> void:
	var cases: Array = [
		["035", 35, Vector2i(72, 50), 2, 0, Vector2i(72, 51)],
		["098", 98, Vector2i(21, 81), 1, 3, Vector2i(22, 81)]
	]
	for item: Array in cases:
		var map_id: String = item[0]
		var port_id: int = item[1]
		var start_cell: Vector2i = item[2]
		var forward_dir: int = item[3]
		var back_dir: int = item[4]
		var walker_cell: Vector2i = item[5]
		var map: CityMapDef = _city(map_id)
		if map == null:
			return
		var view: Hd2dCityView = _view(map, ArtResolver.new("user://missing-data"), 1.0)
		var ctx: FlowContext = view.session.ctx
		ctx.state.calendar.tick = 2
		var walk: CityWalkState = view.walk
		walk.port_id = port_id
		CityActorFlow.initialize(ctx, walk)
		assert_false(walk.daylight)
		assert_eq(walk.actors[2].position, walker_cell, "城 %s 2 号路人夜间清门落点" % map_id)
		walk.camera = Vector2i(clampi(start_cell.x - 12, 0, 72), clampi(start_cell.y - 13, 0, 72))
		walk.relative = start_cell - walk.camera
		view.refresh()
		var sprite: Hd2dCharacter = view.actors.get_node("Actor2")
		var before_world: Vector3 = sprite.position
		var seed_before: int = ctx.rng.main.seed_state
		var flow: CityWalkFlow = CityWalkFlow.new()
		for step_dir: int in [forward_dir, back_dir, forward_dir, back_dir]:
			var exit: CityExit = await flow._step(ctx, ctx.state, walk, step_dir)
			assert_null(exit, "城 %s 夜间往返不误进门" % map_id)
			view.refresh()
			assert_eq(walk.actors[2].position, walker_cell, "城 %s 2 号路人不随主角往返瞬移" % map_id)
			assert_eq(sprite.position, before_world, "城 %s 2 号路人画面位置保持不动" % map_id)
		assert_eq(ctx.rng.main.seed_state, seed_before, "城 %s 夜间往返零随机" % map_id)
		# 夜间读档落在 walker_cell：clear_hero_overlap 分离后，连跑 3 拍夜间空闲零跳位，转昼后仍不重叠。
		CityActorFlow.initialize(ctx, walk)
		walk.camera = Vector2i(clampi(walker_cell.x - 12, 0, 72), clampi(walker_cell.y - 13, 0, 72))
		walk.relative = walker_cell - walk.camera
		CityActorRules.clear_hero_overlap(map, walk.actors, walk.position())
		var separated: Vector2i = walk.actors[2].position
		assert_ne(separated, walker_cell, "城 %s 夜间读档同格已避让" % map_id)
		var seed_night: int = ctx.rng.main.seed_state
		for _idle_i: int in 3:
			flow._idle(ctx, walk)
			assert_eq(walk.actors[2].position, separated, "城 %s 夜间读档连拍不跳位" % map_id)
		assert_eq(ctx.rng.main.seed_state, seed_night, "城 %s 夜间读档空闲零随机" % map_id)
		ctx.state.calendar.tick = 16
		flow._sync_daylight(ctx, walk)
		assert_true(walk.daylight)
		assert_eq(CityActorRules.occupied(walk, walker_cell), 0, "城 %s 跨拂晓不与主角同格" % map_id)
		assert_eq(walk.actors[2].position, separated, "城 %s 跨拂晓落点稳定不跳" % map_id)
		view.leave()
