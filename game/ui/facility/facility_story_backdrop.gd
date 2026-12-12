# RC-097：剧情在设施门口（进门后的剧情钩子先于设施会话）或设施里触发时，剧情层下垫这家店的室内背景，
# 不露门外街景。DEC-STORY-A-BACKDROP 的“沿用当前舞台”在设施里取设施画面的背景图；室内 HD-2D 场景
# 交付后换实景。街上走动触发的剧情不垫：主角一走动（city.moved）或重新进城（city.entered）就忘掉门。
class_name FacilityStoryBackdrop
extends CanvasLayer

## C4 第 4 步：室内剧情的立绘乘色；白天、黄昏与设施里店员、女侍同一规则（FacilityView.tint_for），
## 夜晚改用偏暖的烛光色 STORY_NIGHT_TINT（用户 11-12 选 D：整档夜色让脸发灰发蓝）；剧情结束回白色。
signal tint_changed(tint: Color)

## 剧情演出层（StoryOverlay.LAYER 8）之下、城市画面之上，跟着剧情压暗。
const LAYER: int = 7
const NODE_NAME: StringName = &"FacilityStoryBackdrop"
## 7 号门（GameMain.RESIDENCE_DOOR）：设施名是学者/收藏家，开局剧情里是公爵府这类府邸。
const RESIDENCE_DOOR: int = 7
## 剧情府邸底图 facility:residence:<港口键>，夜景加 _night（RC-049，若昂里斯本公爵府）。
const RESIDENCE_PREFIX: String = "facility:residence:"
## 室内夜晚剧情立绘的乘色：偏暖烛光（用户 11-12 从四列对照里选 D）。店员、女侍仍按 FacilityView.tint_for。
const STORY_NIGHT_TINT: Color = Color(0.70, 0.62, 0.52)

var picture: TextureRect
## RC-301：本次剧情垫的底图美术键与剧情入口；回想解锁时记下，重看照它铺底图（StoryGalleryStore）。
var art_key: StringName = &""
## 当前剧情立绘乘色；没垫室内底图（街上、海上剧情）时为白色。
var tint: Color = Color.WHITE
var _door: int = -1
var _entry: String = ""
## 正在进行的海战、单挑层数（接舷单挑叠在海战里）；大于 0 时底图让出画面。
var _fights: int = 0
## 读港口气候表（RC-267，同 FacilityView）。
var _scene_desc: Hd2dSceneDesc = Hd2dSceneDesc.new()


## 宿主下按名字取已有的，没有才建；宿主可多次 configure。
static func of(host: Node) -> FacilityStoryBackdrop:
	var found: FacilityStoryBackdrop = host.get_node_or_null(NodePath(NODE_NAME))
	if found != null:
		return found
	var result: FacilityStoryBackdrop = FacilityStoryBackdrop.new()
	result.name = NODE_NAME
	result.layer = LAYER
	result.picture = TextureRect.new()
	result.picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	result.picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	result.picture.hide()
	result.add_child(result.picture)
	host.add_child(result)
	return result


func on_event(event: GameEvent, session: GameSession, art: ArtResolver) -> void:
	match event.type:
		&"city.door":
			_door = event.data.get("building_id", -1)
		&"city.moved", &"city.entered":
			_door = -1
		&"story.event_started":
			_fights = 0
			var building: int = event.data.get("building_id", -1)
			_entry = str(event.data.get("entry", ""))
			art_key = _key(session, art, building)
			picture.texture = (
				art.resolve(art_key, &"shared") as Texture2D if not art_key.is_empty() else null
			)
			_set_tint(_story_tint(session.ctx) if picture.texture != null else Color.WHITE)
			_refresh()
		&"story.event_finished", &"app.phase_changed":
			_fights = 0
			picture.hide()
			picture.texture = null
			_set_tint(Color.WHITE)
		&"combat.started", &"combat.duel_started":
			# RC-131：剧情中途开打（马修欢迎会的 E8 单挑等）时底图在层 7，会盖住层 5/6 的战斗画面和面板；
			# 开打先收起，全部打完、剧情还没结束再放回来。
			_fights += 1
			_refresh()
		&"combat.ended", &"combat.duel_ended":
			_fights = maxi(0, _fights - 1)
			_refresh()


## RC-301：某个剧情入口垫的底图键；不是最近一次开始的剧情（或没垫底图）时为空。
## 剧情结束不清：导演组件与本层收到 story.event_finished 的先后不定，解锁时仍要取得到。
func key_for(entry: String) -> StringName:
	return art_key if entry == _entry else &""


func _refresh() -> void:
	picture.visible = picture.texture != null and _fights == 0


## 剧情底图的美术键（空为不垫）。剧情所在的建筑（C4，StageResolver.story_building）：进行中的设施会话 > 刚走进的门 >
## 剧情触发的城内活动（RC-049）。
func _key(session: GameSession, art: ArtResolver, trigger_building: int) -> StringName:
	if session == null or session.ctx == null or art == null:
		return &""
	var ctx: FlowContext = session.ctx
	var port: int = ctx.state.world.current_port_id if ctx.state.world != null else -1
	var current: FacilitySession = (
		ctx.services.economy.active_facility() if ctx.services.economy != null else null
	)
	var place: Dictionary = StageResolver.story_building(
		current.facility if current != null else &"", _door, trigger_building
	)
	var kind: StringName = place["facility"]
	var door: int = place["building"]
	if current != null:
		port = current.port_id
	elif door >= 0 and door < FacilityMenuFlow.BUILDINGS.size():
		kind = FacilityMenuFlow.BUILDINGS[door]
	var residence_first: bool = place["residence"]
	return _place_key(ctx.data, art, port, kind, residence_first, _time(ctx))


## RC-301 跟进：回想重看时解锁记录里没有底图键（旧版本解锁）就按剧情触发数据推：触发的城内活动定建筑、
## 触发港口定港口，白天变体。没写港口或活动（街上、海上、海战前后的剧情）时为空。
func trigger_key(data: GameData, art: ArtResolver, entry: Dictionary) -> StringName:
	if data == null or art == null:
		return &""
	var building: int = EventRunner.trigger_building(entry)
	var trigger: Dictionary = entry.get("trigger", {})
	var params: Dictionary = trigger.get("params", {})
	var where: Variant = params.get("port", {})
	var port: int = -1
	if where is Dictionary:
		var row: Dictionary = where
		var number: Variant = row.get("_id", -1)
		if number is int or number is float:
			var value: float = number
			port = int(value)
	if building < 0 or building >= FacilityMenuFlow.BUILDINGS.size() or port < 0:
		return &""
	var place: Dictionary = StageResolver.story_building(&"", -1, building)
	var residence_first: bool = place["residence"]
	return _place_key(
		data, art, port, FacilityMenuFlow.BUILDINGS[building], residence_first, &"day"
	)


## 某港某类建筑的剧情底图键：府邸剧情先试府邸底图，否则按设施室内图；按港口气候与时段取变体（RC-267）。
func _place_key(
	data: GameData,
	art: ArtResolver,
	port: int,
	kind: StringName,
	residence_first: bool,
	time: StringName
) -> StringName:
	var definition: PortDef = data.port(port) if port >= 0 else null
	if kind.is_empty() or definition == null:
		return &""
	var port_key: StringName = data.key_of(&"ports", port)
	var climate: StringName = _scene_desc.port_climate(String(port_key))
	if residence_first:
		# 府邸剧情（7 号门，不是可进设施）：这座港登记了府邸底图就用它，按钟点换夜景；没登记退回学者店室内。
		var base: StringName = StringName(RESIDENCE_PREFIX + String(port_key))
		if FacilityView.indexed(art, base):
			return FacilityView.background_variant(art, base, climate, time)
	var key: StringName = FacilityView.regional_background(
		art, FacilityView.background_key(kind, definition.tileset_id, port_key), port_key
	)
	return FacilityView.background_variant(art, key, climate, time)


func _story_tint(ctx: FlowContext) -> Color:
	return _tint_for_time(_time(ctx))


func _tint_for_time(time: StringName) -> Color:
	if time == &"night":
		return STORY_NIGHT_TINT
	return FacilityView.tint_for(_scene_desc, time)


func _set_tint(value: Color) -> void:
	if value == tint:
		return
	tint = value
	tint_changed.emit(tint)


## 当前时段（day、dusk、night），与设施服务同一套规则色表选择；缺服务时按白天。
static func _time(ctx: FlowContext) -> StringName:
	if ctx.services == null or ctx.services.city == null or ctx.services.calendar == null:
		return &"day"
	return FacilityView.lighting_for(
		ctx.services.city.get_palette_selection(ctx.services.calendar.get_clock())
	)
