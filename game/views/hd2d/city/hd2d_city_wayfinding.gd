# A2 城市整屏分镜第 6 节“线 1”四样的视图侧逻辑（local/ui-spec/A2-城市整屏分镜.md 第 3、4 帧、第 2、19 帧）：
# 门与挂牌的悬停命中、设施名签挂点、画面外目标的指引标位置、点地后的落点圈。
# 样式按用户 2026-11-11 选定的 A 版：门描边、名签、指引标画在 CanvasLayer 第 8 层（Hd2dCityWayfindingOverlay，
# 与线 4 约定），落点圈贴地。缺省开（enabled，只在 hd 皮肤下，见 active），开着时城市视图每帧调 update。只读视图与 core 的公有查询，不改规则。
class_name Hd2dCityWayfinding
extends Node3D

signal hover_changed(door: Vector2i, building: int)

const NO_DOOR: Vector2i = Vector2i(-1, -1)
## 名签挂点离地高度（米）：门楣上方，城市 D 档镜头下名签底边贴着门洞上沿。
const TAG_HEIGHT_M: float = 3.0
## 名签底边离石拱门拱顶的空隙（米）。
const TAG_GAP_M: float = 0.3
## 指引标离安全框边的内缩（像素）。
const EDGE_MARGIN_PX: float = 48.0
## 门描边（米）：设施石拱门 door_gate 的外框宽、拱顶高（缺省值；搭城后按贴花实际外框 gate_frames）；
## 民居门 door_house 为方框。
const GATE_SIZE_M: Vector2 = Vector2(2.7, 3.3)
const HOUSE_DOOR_SIZE_M: Vector2 = Vector2(1.4, 2.3)
const ARCH_STEPS: int = 14
## 名签：键盘、手柄走近 NEAR_CELLS 格内出现（鼠标靠悬停出名签，A2 分镜第 3 帧“键盘、手柄为走到门前 3 格内时
## 出现同样名签”）；离门 ENTER_CELLS 格内多一行“▶ 进入”（A2 第 3、4 帧）。
const NEAR_CELLS: int = 3
const ENTER_CELLS: int = 1
## 叠层所在 CanvasLayer 层号（HUD 为 10，菜单压暗层盖得住它；与线 4 约定）。
const OVERLAY_LAYER: int = 8
## 开局目标是 7 号门时按剧情叫府邸（同 GameMain.harbor_labels）。
const RESIDENCE_DOOR: int = 7
## 名签第二行“▶ 进入”的文案键（交线 3 新增；文本包里还没有时用叠层自带的“▶ 进入”）。
const ENTER_TEXT: String = "city.wayfind.enter"
## 落点金环、不可达红叉的世界直径（米，美术 C10 规格）；贴地抬高一点免得和地面打架。
const RING_SIZE_M: float = 0.9
const BLOCKED_SIZE_M: float = 0.8
const GROUND_LIFT_M: float = 0.02
const BLOCKED_SECONDS: float = 0.6
## 不在街上（城市流程没在等走路输入）超过这么久就收起整层（毫秒，RC-347）。
const STREET_GAP_MS: int = 150
## 一到就当帧收起整层的事件：进门、剧情开始（RC-347，见 leave_street）。
const OFF_STREET_EVENTS: Array[StringName] = [&"city.door", &"story.event_started"]
## 门悬停光标（C9 cursor.door，热点在左上）。
const DOOR_CURSOR: StringName = &"ui:hd2d.cursor.door"
## 指引标与 HUD 占用区之间留的空（像素）。
const AVOID_GAP_PX: float = 8.0
const PLACEHOLDER_GOLD: Color = Color(0.95, 0.78, 0.3)

## 总开关：缺省开（A2 实机图经用户确认，主导 2026-11-18 排）；关着时城市视图不建本节点，行为与原来完全一样。
## 总开关开着才生效（active）：名签、指引标、门形光标用 hd 皮肤切图。
static var enabled: bool = true

var view: Hd2dCityView
## 当前悬停的门位与建筑号；没有时为 NO_DOOR、-1。
var hovered: Vector2i = NO_DOOR
var hovered_building: int = -1
## 文本解析（GameUi.label）；没接时名签显示设施键（测试夹具）。
var label_resolver: Callable
var overlay: Hd2dCityWayfindingOverlay
## 走近出名签（near_tags）：最近一次输入是键盘或手柄时为真，鼠标、触屏为假（同提示条按设备换键帽的口径）。
var near_tags: bool = false
var _last_mouse: Vector2 = Vector2(-INF, -INF)
var _layer: CanvasLayer
var _icons: Dictionary[StringName, Texture2D] = {}
var _ring: MeshInstance3D
var _ring_goal: Vector2i = NO_DOOR
var _door_cursor: bool = false
## 最近一次城市流程在等走路输入的时刻（毫秒，见 update）。
var _street_msec: int = 0
## 进了门或剧情开了头：整层收着，直到城市流程下一次要走路输入（leave_street／back_on_street，RC-347）；
## 不看 controls.waiting（剧情第一屏那一帧它还可能没落下）。
var _off_street: bool = false
var _doors_map: CityMapDef
var _doors_cache: Array[Vector2i] = []
var _overlay_dirty: bool = true


## 城市视图是否建本节点：总开关开着。
static func active() -> bool:
	return enabled


func setup(owner: Hd2dCityView) -> void:
	view = owner
	name = "Wayfinding"
	_layer = CanvasLayer.new()
	_layer.name = "WayfindingLayer"
	_layer.layer = OVERLAY_LAYER
	add_child(_layer)
	overlay = Hd2dCityWayfindingOverlay.new()
	overlay.art = owner.resolver
	_layer.add_child(overlay)
	_ring = _make_ground_mark(&"wayfind.target.ok", RING_SIZE_M, "GoalRing")
	_ring.visible = false
	add_child(_ring)


## 视图的美术解析器换了（进港时视图先挂进树、_ready 里建指引，之后 configure 才给解析器；主导 2026-11-21
## A2 重核：名签、指引标、落点圈全退回代码占位）：叠层换用新解析器并清缓存，落点圈重取切图材质。
func set_art(art: ArtResolver) -> void:
	if overlay != null:
		overlay.set_art(art)
	_icons.clear()
	_overlay_dirty = true
	if _ring != null:
		_ring.material_override = _ground_material(&"wayfind.target.ok")


## 每帧：鼠标动了才重算悬停；走到落点或寻路取消后收起落点圈。
func update(mouse: Vector2, can_hover: bool = true, street: bool = true) -> void:
	if view == null or view.walk == null:
		return
	# 居中确认卡在场时门牌进入提示、名签与指引标一起收起（主导 11-20），卡关了再出来。
	can_hover = can_hover and not (ConfirmCardView.centered_open or FleetPanelShell.open)
	# 城市流程不在等走路输入（进设施、设施剧情与对白、设施界面）超过 STREET_GAP_MS 时整层收起，回街再出来
	# （RC-347：伦敦码头、王宫的剧情插画与对白上还挂着“进入”门牌、金门框、屏外指引箭头）；走路两步之间的短空档不收。
	var now: int = Time.get_ticks_msec()
	if _off_street and view.is_input_waiting():
		back_on_street()
	if _off_street:
		can_hover = false
	elif street:
		_street_msec = now
	elif now - _street_msec > STREET_GAP_MS:
		can_hover = false
	if not can_hover:
		_set_hover(NO_DOOR)
	elif mouse != _last_mouse:
		_last_mouse = mouse
		_set_hover(door_at_screen(view, mouse))
	if _ring.visible and (view.walk.position() == _ring_goal or view._goal != _ring_goal):
		clear_goal()
	_layer.visible = can_hover
	if can_hover:
		_fill_overlay()


## 进门（city.door）或剧情开始（story.event_started）当帧收起整层：名签、门牌、门框、指引标都不再等
## STREET_GAP_MS（RC-347 RC23 复测：府邸剧情第一屏还挂着“府邸 ▶进入”门牌与金门框）。
func leave_street() -> void:
	_off_street = true
	_set_hover(NO_DOOR)
	if _layer != null:
		_layer.visible = false


## 城市流程又来要走路输入（回到街上，交互层 set_input_waiting(true)，update 里查）：解除 leave_street，
## 之后照常按 update 显示。
func back_on_street() -> void:
	if not _off_street:
		return
	_off_street = false
	_street_msec = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		near_tags = true
	elif (
		event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5
	):
		near_tags = true
	elif event is InputEventMouseButton or event is InputEventScreenTouch:
		near_tags = false


func _exit_tree() -> void:
	if hovered.x >= 0:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _door_cursor:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)
		_door_cursor = false


## 每帧填叠层：悬停门描边；名签（悬停、走近、目标）；目标在安全框外时的指引标。内容无变化时跳过重绘。
func _fill_overlay() -> void:
	var hero: Vector2i = view.walk.position()
	var goals: Array[Vector2i] = target_doors(view)
	var shown: Array[Vector2i] = []
	if hovered.x >= 0:
		shown.append(hovered)
	for door: Vector2i in _valid_doors():
		var near: bool = near_tags and door_distance(hero, door) <= NEAR_CELLS
		if not shown.has(door) and (goals.has(door) or near):
			shown.append(door)
	if (
		not _overlay_dirty
		and shown.is_empty()
		and hovered.x < 0
		and overlay.tags.is_empty()
		and overlay.markers.is_empty()
		and overlay.outline.is_empty()
	):
		return
	var screen: Vector2 = view.get_viewport().get_visible_rect().size
	var safe: Rect2 = safe_rect(screen)
	var k: float = Hd2dCityWayfindingOverlay.scale_k()
	var reserved: Array[Rect2] = GameHud.reserved_rects()
	var camera: Camera3D = view.stage.camera()
	var origin: Vector2 = camera.unproject_position(view.feet_point(hero))
	var tags: Array[Dictionary] = []
	var markers: Array[Dictionary] = []
	for door: Vector2i in shown:
		var anchor: Vector3 = tag_anchor(view, door)
		var building: int = CityMapRules.door_at(view.walk.map, door)
		var goal: bool = goals.has(door)
		var edge: Dictionary = edge_marker(camera, anchor, safe, origin)
		var entry: Dictionary = {"name": door_name(building, goal), "icon": _icon(building)}
		if edge["inside"]:
			entry["point"] = edge["point"]
			entry["goal"] = goal
			entry["enter"] = door_distance(hero, door) <= ENTER_CELLS
			tags.append(entry)
		elif goal:
			var angle: float = edge["angle"]
			var text: String = entry["name"]
			var tip: Vector2 = edge["point"]
			entry["door"] = door
			entry["angle"] = angle
			entry["box"] = marker_box(
				tip,
				angle,
				Hd2dCityWayfindingOverlay.marker_size(text, k),
				edge_box(safe).grow(-Hd2dCityWayfindingOverlay.arrow_reach(k)),
				reserved,
				Hd2dCityWayfindingOverlay.arrow_reach(k)
			)
			markers.append(entry)
	var outline: PackedVector2Array = (
		door_outline(view, hovered) if hovered.x >= 0 else PackedVector2Array()
	)
	if (
		not _overlay_dirty
		and tags == overlay.tags
		and markers == overlay.markers
		and outline == overlay.outline
	):
		return
	_overlay_dirty = false
	overlay.tags = tags
	overlay.markers = markers
	overlay.outline = outline
	overlay.queue_redraw()


func _valid_doors() -> Array[Vector2i]:
	if view.walk.map != _doors_map:
		_doors_map = view.walk.map
		_doors_cache = valid_doors(view)
	return _doors_cache


## 主角格到门的距离（格）：门占两格宽（x、x+1），两脚站在门格或门下一行，取切比雪夫距离。
static func door_distance(hero: Vector2i, door: Vector2i) -> int:
	var dx: int = 0
	if hero.x < door.x:
		dx = door.x - hero.x
	elif hero.x > door.x + 1:
		dx = hero.x - door.x - 1
	var dy: int = 0
	if hero.y < door.y:
		dy = door.y - hero.y
	elif hero.y > door.y + 1:
		dy = hero.y - door.y - 1
	return maxi(dx, dy)


## 地图上所有有效设施门（每格一条）。
static func valid_doors(owner: Hd2dCityView) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for door: Dictionary in owner.walk.map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		var building: int = door["building_id"]
		if (
			not result.has(cell)
			and CityMapRules.door_at(owner.walk.map, cell) == building
			and Hd2dCitySigns.is_valid_door(owner.walk.map, cell, building)
		):
			result.append(cell)
	return result


## 指引标的安全框：视口去掉 HUD 横贯的顶栏、底栏（GameHud.reserved_rects 里宽过半屏的，当帧生效）。
## 目标条、齿轮、右下入口这些角上的小块不收窄整条边，由 marker_box 逐块避让。
static func safe_rect(size: Vector2) -> Rect2:
	var top: float = 0.0
	var bottom: float = size.y
	for rect: Rect2 in GameHud.reserved_rects():
		if rect.size.x <= size.x * 0.5:
			continue
		if rect.position.y <= size.y * 0.25:
			top = maxf(top, rect.end.y)
		elif rect.end.y >= size.y * 0.75:
			bottom = minf(bottom, rect.position.y)
	return Rect2(0.0, top, size.x, maxf(bottom - top, 1.0))


## 门框的实际外沿由描边和射线点击共用。
static func door_size(
	owner: Hd2dCityView, door: Vector2i, fallback: Vector2 = Vector2.ZERO
) -> Vector2:
	if owner.geometry != null and owner.geometry.houses != null:
		if owner.geometry.houses.gate_frames.has(door):
			return owner.geometry.houses.gate_frames[door]
		if fallback == Vector2.ZERO and owner.geometry.door_decals.get(door, "") == "door_gate":
			return GATE_SIZE_M
	return HOUSE_DOOR_SIZE_M if fallback == Vector2.ZERO else fallback


## 悬停门的描边（屏幕坐标折线）：设施石拱门画拱形，民居门画方框；底边开口。
static func door_outline(owner: Hd2dCityView, door: Vector2i) -> PackedVector2Array:
	var camera: Camera3D = owner.stage.camera()
	var anchor: Vector3 = tag_anchor(owner, door)
	var gate: bool = (
		owner.geometry != null and owner.geometry.door_decals.get(door, "") == "door_gate"
	)
	var size: Vector2 = door_size(owner, door)
	var half: float = size.x * 0.5
	var spring: float = size.y - half if gate else size.y
	var points: PackedVector2Array = PackedVector2Array()
	var world: Array[Vector3] = [Vector3(anchor.x - half, 0.0, anchor.z)]
	if gate:
		for step: int in ARCH_STEPS + 1:
			var a: float = PI - PI * step / ARCH_STEPS
			world.append(Vector3(anchor.x + cos(a) * half, spring + sin(a) * half, anchor.z))
	else:
		world.append(Vector3(anchor.x - half, spring, anchor.z))
		world.append(Vector3(anchor.x + half, spring, anchor.z))
	world.append(Vector3(anchor.x + half, 0.0, anchor.z))
	for point: Vector3 in world:
		if camera.is_position_behind(point):
			return PackedVector2Array()
		points.append(camera.unproject_position(point))
	return points


## 名签上的设施名：与设施标题同一取法（facility.name.<图标键>）；目标 7 号门叫府邸。
func door_name(building: int, goal: bool) -> String:
	if goal and building == RESIDENCE_DOOR:
		return _label(TextRef.ui("goal.residence"), "residence")
	var key: StringName = _facility_key(building)
	return _label(TextRef.ui("facility.name." + String(key)), String(key))


func _facility_key(building: int) -> StringName:
	if building < 0 or building >= FacilityMenuFlow.BUILDINGS.size():
		return &"house"
	return FacilityView.icon_key(FacilityMenuFlow.BUILDINGS[building], view.walk.map.tileset_id)


func _label(ref: TextRef, fallback: String) -> String:
	if not label_resolver.is_valid():
		return fallback
	var text: String = label_resolver.call(ref)
	return text


## 设施图标（HD 图标），按键缓存；没有时为 null（叠层画圆点占位）。
func _icon(building: int) -> Texture2D:
	var key: StringName = _facility_key(building)
	if not _icons.has(key):
		var found: Texture2D = null
		if view.resolver != null:
			var id: StringName = StringName("ui:hd2d.icon.facility." + String(key))
			if FacilityView.indexed(view.resolver, id):
				found = view.resolver.resolve(id, &"shared") as Texture2D
		_icons[key] = found
	return _icons[key]


## 城市左键点选目标格：优先命中屏外目标方向牌，否则退回 3D 地面拾取（UX-001）。
static func click_goal(owner: Hd2dCityView, point: Vector2) -> Vector2i:
	if owner.wayfinding != null:
		var marked: Vector2i = owner.wayfinding.marker_door_at(point)
		if marked.x >= 0:
			return marked
	return Hd2dCityClick.goal(owner, point)


## 点中画面外目标指引标（纸签或箭头）时返回对应设施门格，未点中为 NO_DOOR（UX-001）。
## 必须校验离街态、父 CanvasLayer 与树可见性；按绘制反序（视觉上层优先）命中。
func marker_door_at(point: Vector2) -> Vector2i:
	if (
		_off_street
		or _layer == null
		or not _layer.visible
		or overlay == null
		or not overlay.is_visible_in_tree()
	):
		return NO_DOOR
	var k: float = Hd2dCityWayfindingOverlay.scale_k()
	var reach: float = Hd2dCityWayfindingOverlay.arrow_reach(k)
	for index: int in range(overlay.markers.size() - 1, -1, -1):
		var marker: Dictionary = overlay.markers[index]
		if not marker.has("door") or not marker.has("box"):
			continue
		var box: Rect2 = marker["box"]
		var hit: Rect2 = box.grow(4.0 * k)
		var angle: float = marker.get("angle", 0.0)
		if Hd2dCityWayfindingOverlay.pointing_right(angle):
			hit.size.x += reach
		else:
			hit.position.x -= reach
			hit.size.x += reach
		if hit.has_point(point):
			return marker["door"]
	return NO_DOOR


## 点地成功：在目标格的两脚落点放落点圈（第 2 帧）；门、人物也放，走到或换目标即收。
func mark_goal(cell: Vector2i) -> void:
	_ring_goal = cell
	_ring.position = view.feet_point(cell) + Vector3(0, GROUND_LIFT_M, 0)
	_ring.visible = true


func clear_goal() -> void:
	_ring_goal = NO_DOOR
	_ring.visible = false


## 屏幕点悬停到的设施门：点到门格、挂牌、房子（DOOR_RADIUS 格内的门）都算这道门，与左键点选同一套规则
## （Hd2dCityClick.goal），所以“悬停有反馈的地方点下去就走到这道门”。点到人物、空地或无效门时为 NO_DOOR。
static func door_at_screen(owner: Hd2dCityView, point: Vector2) -> Vector2i:
	if owner.walk == null or owner.stage == null:
		return NO_DOOR
	var cell: Vector2i = Hd2dCityClick.goal(owner, point)
	if cell.x < 0:
		return NO_DOOR
	var building: int = CityMapRules.door_at(owner.walk.map, cell)
	if building < 0 or not Hd2dCitySigns.is_valid_door(owner.walk.map, cell, building):
		return NO_DOOR
	return cell


## 设施名签的世界挂点（米）：门洞中线、离地 TAG_HEIGHT_M（石拱门取拱顶加 TAG_GAP_M，取较高者），墙面取该门挂牌所在的墙（没有挂牌时按两脚格南沿）。
static func tag_anchor(owner: Hd2dCityView, door: Vector2i) -> Vector3:
	var front: float = (door.y + 2.0) * owner.cell_size
	var building: int = CityMapRules.door_at(owner.walk.map, door) if owner.walk != null else -1
	var sign: Node3D = _sign_node(owner, building)
	if sign != null:
		front = sign.position.z
	# 名签浮在拱顶之上（主导 2026-11-21：定稿第 3 帧木牌与拱顶留空隙，不压拱顶与阳台）：石拱门按实际外框高抬。
	var height: float = TAG_HEIGHT_M
	if owner.geometry != null and owner.geometry.houses.gate_frames.has(door):
		height = maxf(height, owner.geometry.houses.gate_frames[door].y + TAG_GAP_M)
	return Vector3((door.x + 1.0) * owner.cell_size, height, front)


## 世界点在屏幕上的位置与是否可见（在镜头前且落在视口内）：{"point": Vector2, "visible": bool}。
static func screen_anchor(owner: Hd2dCityView, world: Vector3) -> Dictionary:
	var camera: Camera3D = owner.stage.camera()
	var size: Vector2 = owner.get_viewport().get_visible_rect().size
	if camera.is_position_behind(world):
		return {"point": Vector2(-1, -1), "visible": false}
	var point: Vector2 = camera.unproject_position(world)
	return {"point": point, "visible": Rect2(Vector2.ZERO, size).has_point(point)}


## 画面外目标的指引标（第 3、19 帧）：目标点投到屏幕后落在 safe 内则 inside 为真、不画；否则沿“主角 →
## 目标”方向（origin 为主角两脚的屏幕点，缺省或在框外时取 safe 中心）贴到 safe 边内缩 EDGE_MARGIN_PX 处，
## angle 为该方向（弧度，0 朝右、顺时针为正，与屏幕 y 向下一致）。目标在镜头后面时投影会翻转，按反方向处理。
static func edge_marker(
	camera: Camera3D, world: Vector3, safe: Rect2, origin: Vector2 = Vector2(-INF, -INF)
) -> Dictionary:
	var behind: bool = camera.is_position_behind(world)
	var point: Vector2 = camera.unproject_position(world)
	var center: Vector2 = origin if edge_box(safe).has_point(origin) else safe.get_center()
	if not behind and safe.has_point(point):
		return {"inside": true, "point": point, "angle": 0.0}
	var direction: Vector2 = point - center
	if behind:
		direction = -direction
	if direction.length_squared() < 1e-6:
		direction = Vector2.DOWN
	return {
		"inside": false,
		"point": clamp_to_edge(center, direction, edge_box(safe)),
		"angle": direction.angle()
	}


## 指引标整块（纸签加箭头，大小 size）的屏幕矩形：朝目标的一端贴着贴边点 point，整块收进 box；
## 压到 HUD 占用区 avoid（GameHud.reserved_rects）时沿所在边滑开：贴左右边的上下滑，贴上下边的左右滑，
## 取离原位近、仍在 box 里的一侧。reach 为箭头伸出纸签外的长度：避让时占用区按它外扩，
## 免得箭尖顶到目标条等 HUD 上、像在指它（主导 11-20 看 A2 对账②截图提出）。
static func marker_box(
	point: Vector2, angle: float, size: Vector2, box: Rect2, avoid: Array[Rect2], reach: float = 0.0
) -> Rect2:
	var direction: Vector2 = Vector2.from_angle(angle)
	var right: bool = Hd2dCityWayfindingOverlay.pointing_right(angle)
	var anchor: Vector2 = Vector2(point.x - size.x if right else point.x, point.y - size.y * 0.5)
	if absf(direction.y) > absf(direction.x) * 2.0:
		# 朝上、朝下：箭头那端仍在左右，整块按方向收到边内，横向以贴边点为中心。
		anchor = Vector2(point.x - size.x * 0.5, point.y - (size.y if direction.y > 0.0 else 0.0))
	var result: Rect2 = Rect2(_clamp_into(anchor, size, box), size)
	var vertical_edge: bool = absf(direction.x) >= absf(direction.y)
	for _round: int in 3:
		var moved: bool = false
		for reserved: Rect2 in avoid:
			var rect: Rect2 = reserved.grow(reach)
			if not rect.intersects(result):
				continue
			var options: Array[Vector2] = []
			if vertical_edge:
				options.append(Vector2(result.position.x, rect.position.y - size.y - AVOID_GAP_PX))
				options.append(Vector2(result.position.x, rect.end.y + AVOID_GAP_PX))
			else:
				options.append(Vector2(rect.position.x - size.x - AVOID_GAP_PX, result.position.y))
				options.append(Vector2(rect.end.x + AVOID_GAP_PX, result.position.y))
			var best: Vector2 = result.position
			var best_distance: float = INF
			for option: Vector2 in options:
				if not box.encloses(Rect2(option, size)):
					continue
				var distance: float = option.distance_to(result.position)
				if distance < best_distance:
					best = option
					best_distance = distance
			if best != result.position:
				result.position = best
				moved = true
		if not moved:
			break
	return result


static func _clamp_into(position: Vector2, size: Vector2, box: Rect2) -> Vector2:
	return Vector2(
		clampf(position.x, box.position.x, maxf(box.position.x, box.end.x - size.x)),
		clampf(position.y, box.position.y, maxf(box.position.y, box.end.y - size.y))
	)


## 指引标贴边的框：safe 内缩 EDGE_MARGIN_PX；画面太小（不够两倍内缩）时按一半尺寸内缩，不翻转。
static func edge_box(safe: Rect2) -> Rect2:
	var margin: Vector2 = Vector2(EDGE_MARGIN_PX, EDGE_MARGIN_PX).min(safe.size * 0.25)
	return Rect2(safe.position + margin, safe.size - margin * 2.0)


## 从 center 沿 direction 射出，与矩形 box 边界的交点。
static func clamp_to_edge(center: Vector2, direction: Vector2, box: Rect2) -> Vector2:
	var scale: float = INF
	if absf(direction.x) > 1e-6:
		var edge_x: float = box.end.x if direction.x > 0.0 else box.position.x
		scale = minf(scale, (edge_x - center.x) / direction.x)
	if absf(direction.y) > 1e-6:
		var edge_y: float = box.end.y if direction.y > 0.0 else box.position.y
		scale = minf(scale, (edge_y - center.y) / direction.y)
	return center + direction * maxf(scale, 0.0)


## 目标条设施的门位（TaskGoal.strip_targets：开局目标或委托下一站，每个建筑取第一个有效门，与海港地图的目标牌同一取法）。
static func target_doors(owner: Hd2dCityView) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if owner.session == null or owner.walk == null:
		return result
	var goals: Array[int] = TaskGoal.strip_targets(owner.session.ctx)
	for door: Dictionary in owner.walk.map.doors:
		var building: int = door["building_id"]
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		if goals.has(building) and Hd2dCitySigns.is_valid_door(owner.walk.map, cell, building):
			if not result.has(cell):
				result.append(cell)
				goals.erase(building)
	return result


func _set_hover(door: Vector2i) -> void:
	if door == hovered:
		return
	hovered = door
	hovered_building = CityMapRules.door_at(view.walk.map, door) if door.x >= 0 else -1
	# 门形光标（C9 cursor.door）：挂在手形光标上，悬停门时切过去；缺图时就是系统手形。
	if door.x >= 0 and not _door_cursor:
		var image: Texture2D = _art_texture(DOOR_CURSOR)
		if image != null:
			Input.set_custom_mouse_cursor(image, Input.CURSOR_POINTING_HAND, Vector2.ZERO)
			_door_cursor = true
	Input.set_default_cursor_shape(
		Input.CURSOR_POINTING_HAND if door.x >= 0 else Input.CURSOR_ARROW
	)
	hover_changed.emit(hovered, hovered_building)


static func _sign_node(owner: Hd2dCityView, building: int) -> Node3D:
	if owner.signs == null or building < 0:
		return null
	for child: Node in owner.signs.get_children():
		if child.get_meta(&"building_id", -1) == building:
			return child as Node3D
	return null


## 点地不可达：在屏幕点 point 对应的地面放红叉（C10 wayfind.target.blocked），渐隐后删掉；缺图时用原来的红叉。
func mark_blocked(point: Vector2) -> void:
	var camera: Camera3D = view.stage.camera()
	var origin: Vector3 = camera.project_ray_origin(point)
	var direction: Vector3 = camera.project_ray_normal(point)
	if absf(direction.y) < 1e-4 or _art_texture(&"ui:hd2d.wayfind.target.blocked") == null:
		Hd2dCityClick.mark_refused(view.stage, point)
		return
	var mark: MeshInstance3D = _make_ground_mark(
		&"wayfind.target.blocked", BLOCKED_SIZE_M, "ClickRefused"
	)
	mark.position = origin + direction * (-origin.y / direction.y) + Vector3(0, GROUND_LIFT_M, 0)
	add_child(mark)
	var material: StandardMaterial3D = mark.material_override
	var tween: Tween = mark.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, BLOCKED_SECONDS)
	tween.tween_callback(mark.queue_free)


## 贴地的正俯视标记（金环、红叉）：边长 size 米的水平方片，贴图 ui:hd2d.<key>；缺图时画占位金色方片。
func _make_ground_mark(key: StringName, size: float, node_name: String) -> MeshInstance3D:
	var mark: MeshInstance3D = MeshInstance3D.new()
	mark.name = node_name
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(size, size)
	mark.mesh = plane
	mark.material_override = _ground_material(key)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark


func _ground_material(key: StringName) -> StandardMaterial3D:
	var material: StandardMaterial3D = _placeholder_material()
	var image: Texture2D = _art_texture(StringName("ui:hd2d." + String(key)))
	if image != null:
		material.albedo_texture = image
		material.albedo_color = Color.WHITE
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _art_texture(id: StringName) -> Texture2D:
	if view == null or view.resolver == null or not FacilityView.indexed(view.resolver, id):
		return null
	return view.resolver.resolve(id, &"shared") as Texture2D


static func _placeholder_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = PLACEHOLDER_GOLD
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 10
	return material
