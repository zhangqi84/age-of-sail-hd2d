# RC-121 / NAV-9：MENU26 第 7 项“航海图”全屏窗口（规则在 SeaChartFlow，原版见 docs/research/sea-chart-window.md）。
# - 全图：90×45 测绘格的羊皮纸世界图，整图右移 30 列（美洲在最左，DS:6D5），未测绘格平涂；旗舰标记；
#   2×2 金框光标，左右回绕、上下 0..43 行回绕；右键、取消键或“返回”退出。
# - 细图：所选 2×2（48×48 世界格），没测绘的象限平涂海色；任意键、点击或“返回”回到全图。
# - 现代补充（主导 2026-10-30，RC-121）：全图与细图都标已知港口点，细图也画旗舰。
# - 现代交互（RC-181，DEC-MODERNIZE）：原版全图固定显示整个世界，已探索的一小块看不清。现在全图
#   打开时按已探索范围加边距自动取景（SeaChartCamera）；滚轮、触控板捏合或右上角“+ −”按钮缩放，
#   拖动（左键或中键）、触控板双指平移，单击选格看细图，“全览”按钮回到自动取景；键盘 PgUp/PgDn、
#   手柄 LB/RB 缩放，Tab / Start 回到自动取景，方向键移光标时地图跟着平移。放大到自动取景那一档以上
#   才写港名（用户 2026-11-02 选 B；按离船由近到远贪心摆放，与别的港名、港口点、船位相撞就换边，放不下的
#   不写），船位标记固定大小并带一圈脉动光环。
# - A4 换皮（用户 2026-11-18 选 图-1 A＋图-3 B，定稿帧 图-02、03、06、07）：羊皮纸大面板、卷轴标题、地图区细墨线
#   内框；未测绘区平涂纸色并描一道墨边，空白处摆古海图纹样（ChartDecor：风神、云、鲸、海蛇、浪纹，纯装饰）；
#   港名写在小纸牌上；缩放钮是木钮，贴在一块纸签底上；细图两侧摆罗盘玫瑰、比例尺花饰（不带数字）；
#   底边是按设备换键帽的提示条；背景压暗加模糊。图上的信息仍只有地形、船位、已知港口点、港名。
# 地图面由 sea_chart.gdshader 按地形码现画，不另用素材。坐标按 1920×1080 设计稿等比放进安全区。
class_name SeaChartView
extends UiScreen

const SHADER: Shader = preload("res://game/ui/hud/sea_chart.gdshader")
const DESIGN: Vector2 = Vector2(1920, 1080)
## 面板下沿收到 988，底边提示条在纸面之外贴屏幕底（主导 11-19 核图第 4 点，定稿帧 图-02）。
const PANEL: Rect2 = Rect2(40, 24, 1840, 964)
## 卷轴标题：高 64，压在面板上沿（顶 2），宽随字。
const TITLE_HEIGHT: float = 64.0
const TITLE_TOP: float = 2.0
const TITLE_ICON: float = 38.0
const MAP: Rect2 = Rect2(160, 104, 1600, 800)
const DETAIL: Rect2 = Rect2(560, 104, 800, 800)
const BUTTON: Rect2 = Rect2(1640, 920, 180, 52)
## 缩放按钮（放大、缩小、全览），竖排在地图区右上角
const ZOOM_BUTTON: Rect2 = Rect2(1680, 124, 60, 60)
const ZOOM_GAP: float = 10.0
## 背后画面压暗比例（与航海日志一致，留六成亮度）。
const DIM: float = 0.4
## 地图区内框：外扩 FRAME_OUT 画两道细墨线（间隔 FRAME_GAP）。
const FRAME_OUT: float = 10.0
const FRAME_GAP: float = 5.0
## 缩放钮组的纸签底：比钮组四周各大 PAD_ZOOM。
const PAD_ZOOM: float = 10.0
## 细图两侧的花饰：罗盘玫瑰（左）、比例尺花饰与鲸（右），1920 设计矩形。
const DETAIL_COMPASS: Rect2 = Rect2(210, 410, 240, 240)
const DETAIL_SCALE: Rect2 = Rect2(1420, 500, 300, 100)
const DETAIL_WHALE: Rect2 = Rect2(1440, 700, 250, 130)
## 纹样、花饰的墨色：切图本色再压深一档（主导 11-19 核图：比定稿略淡）。
const DECOR_INK: Color = Color(0.78, 0.78, 0.78, 1.0)
## 港名纸牌左右、上下内边距（设计像素）。
const LABEL_PAD: Vector2 = Vector2(12, 4)
const FRAME: Color = Color("e0b44a")
const FRAME_SHADOW: Color = Color("2b1d10")
const FLEET: Color = Color("b8321e")
const PORT: Color = Color("46382a")
const PORT_RING: Color = Color("f4e6c8")
const LABEL_PLATE: Color = Color(0.96, 0.9, 0.78, 0.92)  # 港名纸牌切图缺失时的底色
## 鼠标按下后移动超过这么多设计像素算拖动（平移），否则松开算单击（选格）
const DRAG_THRESHOLD: float = 8.0
## 船位光环一圈的秒数
const PULSE_SECONDS: float = 1.6

## 光标左上格（测绘列、行）。
var cursor: Vector2i = Vector2i.ZERO
## 全图的取景（细图不用）。
var camera: SeaChartCamera = SeaChartCamera.new()
## 自动取景时的倍率；放大到它以上才写港名（用户 2026-11-02 选 B：打开那一档只画港点与船位）
var fit_zoom: float = 1.0
## 纹样摆放（未测绘区）。
var decor: ChartDecor = ChartDecor.new()
## 分镜问题图-5“已发现的村落、名胜标不标到图上”：用户未定，主导 11-19 定先按不标做、留开关。
## 为真时才画（现在流程不下发村落位置，打开前要先在 SeaChartFlow 补数据）；默认假，图上只有原版那四样。
var marks_villages: bool = false
var _spec: SeaChartSpec
var _scale: float = 1.0
var _pressed: bool = false
var _panning: bool = false
var _press_at: Vector2 = Vector2.ZERO
var _art: ArtResolver
## 面板底层（压暗模糊、纸面、内框、细图花饰），每次排版重建。
var _under: Control
## 面板上层（标题、提示条），每次排版重建。
var _above: Control
var _title: Label
var _zoom_tag: Panel
var _hints: HdKeyHints
var _decor_rects: Dictionary[String, Rect2] = {}
var _decor_dirty: bool = true
var _decor_textures: Dictionary[String, Texture2D] = {}
var _label_style: StyleBox
## 测绘位图按显示列排（行 × 90）：1 为已测绘。
var _shown_cells: PackedByteArray = PackedByteArray()
var _surface: ColorRect
var _overlay: Control
var _back: Button
var _zoom_buttons: Array[Button] = []
var _material: ShaderMaterial
var _map: WorldMapDef
var _terrain: ImageTexture
var _charted: ImageTexture


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_surface = ColorRect.new()
	_surface.material = _material
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.clip_contents = true
	_overlay.draw.connect(_draw_overlay)
	_overlay.gui_input.connect(_map_input)
	add_child(_overlay)
	_zoom_tag = Panel.new()
	_zoom_tag.name = "ZoomTag"
	_zoom_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zoom_tag)
	for kind: int in 3:
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = ["+", "−", ""][kind]
		button.pressed.connect(_zoom_button.bind(kind))
		if kind == 2:
			button.draw.connect(_draw_fit_glyph.bind(button))
		add_child(button)
		_zoom_buttons.append(button)
	_back = Button.new()
	_back.name = "Back"
	_back.pressed.connect(_go_back)
	add_child(_back)
	UiScale.listen(_layout)
	set_process(false)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is SeaChartSpec:
		return false
	var fresh: bool = not visible
	_spec = menu as SeaChartSpec
	cursor = _spec.cell
	_pressed = false
	_panning = false
	# 刚打开时自动取景；从细图回到全图时保留之前的缩放与位置。
	if fresh and not _spec.detail:
		fit()
	if fresh:
		decor.clear()
	_apply_art()
	_upload()
	_back.text = _text(TextRef.ui("common.back"))
	show()
	set_process(true)
	_layout()
	_back.grab_focus()
	return true


func is_detail() -> bool:
	return _spec != null and _spec.detail


## 按已探索的测绘格、已知港口与旗舰所在格自动取景（全图）。
func fit() -> void:
	var cells: Array[Vector2i] = []
	if _spec != null:
		for row: int in SeaChartRules.ROWS:
			for column: int in SeaChartRules.COLUMNS:
				var index: int = row * SeaChartRules.STRIDE + column
				if index < _spec.charted.size() and _spec.charted[index]:
					cells.append(Vector2i(display_column(column), row))
		var spots: Array[Vector2i] = _spec.ports.duplicate()
		spots.append(_spec.fleet_position)
		for spot: Vector2i in spots:
			var cell: Vector2i = SeaChartRules.start_cell(spot)
			cells.append(Vector2i(display_column(cell.x), cell.y))
	camera.fit(cells)
	fit_zoom = camera.zoom
	_refresh_camera()


## 全图：方向键移光标，确认选中，PgUp/PgDn（LB/RB）缩放，Tab（Start）自动取景；取消交 GameUi。
## 细图：任意键回全图。
func handle_input(event: InputEvent) -> bool:
	if _spec == null:
		return false
	if _spec.detail:
		var any: bool = _any_press(event)
		if any:
			_submit()
		return any
	var moves: Dictionary[StringName, Vector2i] = {
		&"app_left": Vector2i.LEFT,
		&"app_right": Vector2i.RIGHT,
		&"app_up": Vector2i.UP,
		&"app_down": Vector2i.DOWN,
	}
	for action: StringName in moves:
		if GameInputActions.pressed(event, action, true):
			move_cursor(moves[action])
			return true
	if event is InputEventMouseButton:
		return false
	if _view_keys(event):
		return true
	var confirm: bool = GameInputActions.pressed(event, &"app_confirm")
	if confirm:
		_submit()
	return confirm


## PgDn（RB）放大、PgUp（LB）缩小（以光标为中心），Tab（Start）自动取景，M 关闭。
func _view_keys(event: InputEvent) -> bool:
	var factor: float = 0.0
	if GameInputActions.pressed(event, &"app_page_down", true):
		factor = SeaChartCamera.STEP
	elif GameInputActions.pressed(event, &"app_page_up", true):
		factor = 1.0 / SeaChartCamera.STEP
	elif GameInputActions.pressed(event, &"app_menu"):
		fit()
		return true
	elif GameInputActions.pressed(event, &"app_harbor_map"):
		_go_back()
		return true
	if factor > 0.0:
		zoom_by(factor, true)
	return factor > 0.0


## 1B0AF..1B17F：左右 1 列并回绕（89↔0）；上下只在 0..43 行，越过一端跳到另一端。光标移出画面时地图跟过去。
func move_cursor(delta: Vector2i) -> void:
	cursor.x = posmod(cursor.x + delta.x, SeaChartRules.COLUMNS)
	var row: int = cursor.y + delta.y
	if row < 0:
		row = SeaChartRules.LAST_ROW
	elif row > SeaChartRules.LAST_ROW:
		row = 0
	cursor.y = row
	camera.ensure_visible(_cursor_rect())
	_refresh_camera()


## 缩放 factor 倍：on_cursor 为真时以光标为中心（键盘、手柄），否则以画面中心（按钮）。
func zoom_by(factor: float, on_cursor: bool = false) -> void:
	var size: Vector2 = _overlay.size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var anchor: Vector2 = size * 0.5
	if on_cursor:
		anchor = camera.to_screen(_cursor_rect().get_center(), size)
	camera.zoom_at(factor, anchor, size)
	if on_cursor:
		camera.ensure_visible(_cursor_rect())
	_refresh_camera()


## 画面位置（相对地图区）对应的光标左上格；2×2 以指针为中心（1AEB1）。行超出 0..43 或在图外返回 (-1, -1)。
func cell_at(local: Vector2) -> Vector2i:
	var size: Vector2 = _overlay.size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2i(-1, -1)
	if local.x < 0.0 or local.x > size.x or local.y < 0.0 or local.y > size.y:
		return Vector2i(-1, -1)
	var display: Vector2 = camera.to_display(local, size)
	var shown: int = roundi(display.x * SeaChartRules.COLUMNS) - 1
	var row: int = roundi(display.y * SeaChartRules.ROWS) - 1
	if row < 0 or row > SeaChartRules.LAST_ROW:
		return Vector2i(-1, -1)
	return Vector2i(posmod(shown - SeaChartRules.DISPLAY_SHIFT, SeaChartRules.COLUMNS), row)


## 测绘列在全图上的显示列（原版整图右移 30 列）。
static func display_column(column: int) -> int:
	return posmod(column + SeaChartRules.DISPLAY_SHIFT, SeaChartRules.COLUMNS)


## 全图：左键单击选格（按下光标跳到指针处，松开选中，1AF76），拖动或中键拖动平移，滚轮、捏合缩放，
## 触控板双指平移，右键退出。细图：任意按键回全图。
func _map_input(event: InputEvent) -> void:
	if _spec == null:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if _spec.detail:
		if button != null and button.pressed:
			_submit()
			_overlay.accept_event()
		return
	if button != null:
		_mouse_button(button)
		_overlay.accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _pressed:
		if not _panning and motion.position.distance_to(_press_at) > DRAG_THRESHOLD * _scale:
			_panning = true
		if _panning:
			camera.pan(motion.relative, _overlay.size)
			_refresh_camera()
		_overlay.accept_event()
		return
	var magnify: InputEventMagnifyGesture = event as InputEventMagnifyGesture
	if magnify != null:
		camera.zoom_at(magnify.factor, magnify.position, _overlay.size)
		_refresh_camera()
		_overlay.accept_event()
		return
	var gesture: InputEventPanGesture = event as InputEventPanGesture
	if gesture != null:
		camera.pan(-gesture.delta * 8.0 * _scale, _overlay.size)
		_refresh_camera()
		_overlay.accept_event()


func _mouse_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_go_back()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				var step: float = SeaChartCamera.STEP
				var factor: float = (
					step if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / step
				)
				camera.zoom_at(factor, button.position, _overlay.size)
				_refresh_camera()
		MOUSE_BUTTON_MIDDLE:
			_pressed = button.pressed
			_panning = button.pressed
		MOUSE_BUTTON_LEFT:
			if button.pressed:
				_pressed = true
				_panning = false
				_press_at = button.position
			elif _pressed:
				_pressed = false
				# 松手后给拖动中拿掉的纹样补位。
				_decor_dirty = true
				if not _panning:
					# 单击：光标跳到指针处并选中；松开在网格外（行 44）这次点击作废（1AF76）。
					var cell: Vector2i = cell_at(button.position)
					if cell.x >= 0:
						cursor = cell
						_overlay.queue_redraw()
						_submit()
				_panning = false


func _zoom_button(kind: int) -> void:
	if kind == 2:
		fit()
	else:
		zoom_by(SeaChartCamera.STEP if kind == 0 else 1.0 / SeaChartCamera.STEP)


func _any_press(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton:
		return event.is_pressed()
	return false


func _submit() -> void:
	if not visible or host == null or _spec == null:
		return
	host.submit(Choice.answer(0 if _spec.detail else SeaChartRules.cell_value(cursor)))


func _go_back() -> void:
	if not visible or host == null or _spec == null:
		return
	if _spec.detail:
		_submit()
	else:
		host.cancel()


func _process(_delta: float) -> void:
	if not visible:
		set_process(false)
		return
	# 船位光环随时间脉动
	_overlay.queue_redraw()


## 换皮：缩放钮用木钮（深木底奶油字，羊皮纸上唯一允许的浅字），“返回”用金钮；港名纸牌、纹样切图取一次。
func _apply_art() -> void:
	_art = HdMenuLayout.art
	_decor_textures.clear()
	_label_style = null
	if _art == null:
		return
	for row: Array in ChartDecor.ORDER:
		var name: String = row[0]
		var texture: Texture2D = HdWidgets._texture(_art, "chart.decor." + name)
		if texture != null:
			_decor_textures[name] = texture
	if HdWidgets.has_cut(_art, "tag.paper"):
		_label_style = UiSkin.box(_art, &"hd2d.tag.paper")


## 地形码整张上传成单通道贴图（每格一字节）；同一份地图只建一次。测绘位图每次刷新（90×45）。
func _upload() -> void:
	if _spec.map != null and _spec.map != _map:
		_map = _spec.map
		var image: Image = Image.create_from_data(
			_map.width, _map.height, false, Image.FORMAT_R8, _map.bytes()
		)
		_terrain = ImageTexture.create_from_image(image)
		_material.set_shader_parameter(&"terrain", _terrain)
		_material.set_shader_parameter(&"cells", Vector2(_map.width, _map.height))
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(SeaChartRules.COLUMNS * SeaChartRules.ROWS)
	for row: int in SeaChartRules.ROWS:
		for column: int in SeaChartRules.COLUMNS:
			var index: int = row * SeaChartRules.STRIDE + column
			var charted: bool = index < _spec.charted.size() and _spec.charted[index]
			bits[row * SeaChartRules.COLUMNS + column] = 255 if charted else 0
	_shown_cells.resize(SeaChartRules.COLUMNS * SeaChartRules.ROWS)
	for row: int in SeaChartRules.ROWS:
		for column: int in SeaChartRules.COLUMNS:
			_shown_cells[row * SeaChartRules.COLUMNS + display_column(column)] = (
				1 if bits[row * SeaChartRules.COLUMNS + column] > 0 else 0
			)
	_charted = ImageTexture.create_from_image(
		Image.create_from_data(
			SeaChartRules.COLUMNS, SeaChartRules.ROWS, false, Image.FORMAT_R8, bits
		)
	)
	_material.set_shader_parameter(&"charted", _charted)
	_material.set_shader_parameter(&"detail", _spec.detail)
	var quadrants: Vector4 = Vector4.ONE
	for index: int in mini(4, _spec.quadrants.size()):
		quadrants[index] = 1.0 if _spec.quadrants[index] else 0.0
	_material.set_shader_parameter(&"quadrants", quadrants)
	_refresh_camera()


func _refresh_camera() -> void:
	_decor_dirty = true
	if _material != null:
		_material.set_shader_parameter(&"region", region())
	if _overlay != null:
		_overlay.queue_redraw()


## 画面 UV 对应的世界 UV（起点、跨度）。
func region() -> Vector4:
	if _spec != null and _spec.detail:
		var columns: float = SeaChartRules.COLUMNS
		var rows: float = SeaChartRules.ROWS
		return Vector4(_spec.cell.x / columns, _spec.cell.y / rows, 2.0 / columns, 2.0 / rows)
	return camera.region()


## 世界坐标（船位 2×2 的中心）在地图区里的位置；细图外返回 (-1, -1)。全图可能落在地图区外（由裁剪挡掉）。
func world_point(position: Vector2) -> Vector2:
	var size: Vector2 = _overlay.size
	var world: Vector2 = Vector2(SeaChartRules.COLUMNS, SeaChartRules.ROWS) * SeaChartRules.CELL
	if _spec == null or not _spec.detail:
		var shift: float = float(SeaChartRules.DISPLAY_SHIFT) / SeaChartRules.COLUMNS
		var display: Vector2 = Vector2(
			fposmod(position.x / world.x + shift, 1.0), position.y / world.y
		)
		return camera.to_screen(display, size)
	var area: Vector4 = region()
	var local: Vector2 = Vector2(
		fposmod(position.x / world.x - area.x, 1.0), position.y / world.y - area.y
	)
	if local.x > area.z or local.y < 0.0 or local.y > area.w:
		return Vector2(-1, -1)
	return Vector2(local.x / area.z * size.x, local.y / area.w * size.y)


## 光标 2×2 的显示 UV 矩形。
func _cursor_rect() -> Rect2:
	var cell: Vector2 = Vector2(1.0 / SeaChartRules.COLUMNS, 1.0 / SeaChartRules.ROWS)
	return Rect2(Vector2(display_column(cursor.x), cursor.y) * cell, cell * 2.0)


func _draw_overlay() -> void:
	if _spec == null:
		return
	var size: Vector2 = _overlay.size
	var unit: float = maxf(1.0, _scale * 1.5)
	var points: Array[Vector2] = []
	for spot: Vector2i in _spec.ports:
		points.append(world_point(Vector2(spot) + Vector2.ONE))
	var fleet: Vector2 = world_point(Vector2(_spec.fleet_position) + Vector2.ONE)
	var radius: float = (6.0 if _spec.detail else 4.5) * unit
	var labels: Array[Rect2] = []
	var texts: Array[String] = []
	if shows_labels():
		labels = _label_rects(points, fleet, size, unit, texts)
	if not _spec.detail:
		_draw_decor(labels, fleet, size)
	for point: Vector2 in points:
		if _inside(point, size, 0.0):  # 圆心在范围外的不画（主导 11-19：不露半个点）
			_overlay.draw_circle(point, radius + unit * 1.5, PORT_RING)
			_overlay.draw_circle(point, radius, PORT)
	_draw_labels(labels, texts)
	if _inside(fleet, size, 0.0):
		_draw_fleet(fleet, unit)
	if not _spec.detail:
		_draw_cursor(size, unit)


## 写不写港名：细图写；全图放大到自动取景那一档以上才写（自动取景已是最大倍率时也写）。
func shows_labels() -> bool:
	if _spec != null and _spec.detail:
		return true
	return camera.zoom > fit_zoom * 1.01 or fit_zoom >= SeaChartCamera.MAX_ZOOM


func _inside(point: Vector2, size: Vector2, margin: float) -> bool:
	return Rect2(Vector2.ZERO, size).grow(margin).has_point(point)


## 船位（定稿帧 图-02、06，全图与细图同一个）：淡红底圆、两道红圈，中间红菱加白边，菱形外再有一道
## 随时间扩散变淡的光环（一眼找到船在哪）。大小按 1920 设计像素固定，不随地图缩放。
func _draw_fleet(fleet: Vector2, _unit: float) -> void:
	var k: float = _scale
	var glow: Color = FLEET
	glow.a = 0.14
	_overlay.draw_circle(fleet, 30.0 * k, glow)
	var ring: Color = FLEET
	ring.a = 0.45
	_overlay.draw_arc(fleet, 30.0 * k, 0.0, TAU, 48, ring, maxf(1.0, 2.0 * k), true)
	ring.a = 0.7
	_overlay.draw_arc(fleet, 22.0 * k, 0.0, TAU, 40, ring, maxf(1.0, 2.5 * k), true)
	var phase: float = fposmod(Time.get_ticks_msec() / 1000.0, PULSE_SECONDS) / PULSE_SECONDS
	var halo: Color = FLEET
	halo.a = 0.5 * (1.0 - phase)
	_overlay.draw_arc(fleet, (30.0 + phase * 18.0) * k, 0.0, TAU, 48, halo, 2.0 * k, true)
	var half: float = 14.0 * k
	var marker: PackedVector2Array = PackedVector2Array(
		[
			fleet + Vector2(0, -half),
			fleet + Vector2(half * 0.72, 0),
			fleet + Vector2(0, half),
			fleet - Vector2(half * 0.72, 0)
		]
	)
	_overlay.draw_colored_polygon(marker, FLEET)
	marker.append(marker[0])
	_overlay.draw_polyline(marker, PORT_RING, maxf(1.0, 2.0 * k), true)


## 港名：按离船由近到远逐个摆，依次试右、左、上、下四个位置，与已摆的港名、船位、地图边缘相撞就换，
## 四处都不行就不写（缩小看全图时港口密，只写近处的；放大后自然都写得下）。返回各港纸牌矩形，texts 填港名。
func _label_rects(
	points: Array[Vector2], fleet: Vector2, size: Vector2, unit: float, texts: Array[String]
) -> Array[Rect2]:
	var boxes: Array[Vector2] = []
	for index: int in mini(points.size(), _spec.ports.size()):
		var text: String = _port_name(index)
		texts.append(text)
		var box: Vector2 = Vector2.ZERO
		if not text.is_empty() and _inside(points[index], size, 0.0):
			box = SeaChartLabels.box(text, _scale)
		boxes.append(box)
	return place_labels(
		points, boxes, fleet, Rect2(Vector2.ZERO, size), 8.0 * unit, 22.0 * unit, 6.0 * unit
	)


## 港名纸牌：tag.paper 切图（缺图时淡纸色底）上写深墨字。
func _draw_labels(placed: Array[Rect2], texts: Array[String]) -> void:
	var font: Font = UiSkinHd.font(true)
	var font_size: int = _font(UiSkinHd.SECONDARY_SIZE)
	var pad: Vector2 = LABEL_PAD * _scale
	for index: int in mini(placed.size(), texts.size()):
		var rect: Rect2 = placed[index]
		if rect.size == Vector2.ZERO:
			continue
		if _label_style != null:
			_label_style.draw(_overlay.get_canvas_item(), rect)
		else:
			_overlay.draw_rect(rect, LABEL_PLATE)
		var baseline: Vector2 = Vector2(
			rect.position.x + pad.x,
			(
				rect.position.y
				+ (rect.size.y - font.get_height(font_size)) * 0.5
				+ font.get_ascent(font_size)
			)
		)
		_overlay.draw_string(
			font,
			baseline,
			texts[index],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			ParchmentSkin.INK
		)


## 未测绘区纹样：避开港名牌、船位、光标与缩放钮组；拖动中只保留仍合法的，不补摆。
## 船位光环每帧重画，摆放只在取景、测绘、排版变了时重算（_decor_dirty）。
func _draw_decor(labels: Array[Rect2], fleet: Vector2, size: Vector2) -> void:
	if _decor_dirty:
		_decor_dirty = false
		_place_decor(labels, fleet, size)
	var ink: Color = DECOR_INK
	for name: String in _decor_rects:
		_overlay.draw_texture_rect(_decor_textures[name], _decor_rects[name], false, ink)


func _place_decor(labels: Array[Rect2], fleet: Vector2, size: Vector2) -> void:
	_decor_rects.clear()
	if _decor_textures.is_empty() or _shown_cells.is_empty():
		return
	var sizes: Dictionary = {}
	for row: Array in ChartDecor.ORDER:
		var name: String = row[0]
		if not _decor_textures.has(name):
			continue
		var texture: Texture2D = _decor_textures[name]
		var design: float = row[1]
		var wide: float = design * _scale
		sizes[name] = Vector2(wide, wide * texture.get_height() / texture.get_width())
	var taken: Array[Rect2] = []
	for rect: Rect2 in labels:
		if rect.size != Vector2.ZERO:
			taken.append(rect.grow(6.0 * _scale))
	taken.append(Rect2(fleet - Vector2.ONE * 40.0 * _scale, Vector2.ONE * 80.0 * _scale))
	var cursor_area: Rect2 = _cursor_rect()
	var cursor_at: Vector2 = camera.to_screen(cursor_area.position, size)
	taken.append(Rect2(cursor_at, cursor_area.size * size * camera.zoom).grow(8.0 * _scale))
	var zoom_global: Rect2 = _zoom_tag.get_global_rect()
	taken.append(
		Rect2(zoom_global.position - _overlay.global_position, zoom_global.size).grow(
			ChartDecor.INSET * _scale
		)
	)
	var step: float = ChartDecor.STEP * _scale
	var settle: bool = not _pressed
	# 补摆要试很多候选位置，先把屏幕格网算好；拖动中只核对留下的几件，直接按点取样。
	var charted: Callable = func(local: Vector2) -> bool: return _charted_at(local, size)
	var free: Callable = func(rect: Rect2) -> bool: return ChartDecor.rect_free(rect, step, charted)
	if settle:
		var grid: Dictionary = ChartDecor.free_grid(size, step, charted)
		free = func(rect: Rect2) -> bool: return ChartDecor.grid_free(grid, rect)
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(-ChartDecor.INSET * _scale)
	_decor_rects = decor.place(
		sizes,
		area,
		free,
		taken,
		func(display: Vector2) -> Vector2: return camera.to_screen(display, size),
		func(screen: Vector2) -> Vector2: return camera.to_display(screen, size),
		step,
		settle
	)


## 地图区里这一点所在的测绘格是否已测绘（世界上下边外算未测绘）。
func _charted_at(local: Vector2, size: Vector2) -> bool:
	var display: Vector2 = camera.to_display(local, size)
	var row: int = floori(display.y * SeaChartRules.ROWS)
	if row < 0 or row >= SeaChartRules.ROWS:
		return false
	var column: int = posmod(floori(display.x * SeaChartRules.COLUMNS), SeaChartRules.COLUMNS)
	return _shown_cells[row * SeaChartRules.COLUMNS + column] > 0


## 港名摆放（纯计算）：points 为港口画面位置，boxes 为各港名牌大小（零表示不写）。按离船位 fleet 由近到远，
## 依次试点的右、左、上、下（隔 gap），避开船位周围 fleet_half 的方块、各港口点周围 dot_half 的方块
## （dot_half 要小于 gap，免得挡住自己的牌）、已摆的牌与 bounds 外；返回每个港口的牌位置，摆不下的为空矩形。
static func place_labels(
	points: Array[Vector2],
	boxes: Array[Vector2],
	fleet: Vector2,
	bounds: Rect2,
	gap: float,
	fleet_half: float,
	dot_half: float = 0.0
) -> Array[Rect2]:
	var result: Array[Rect2] = []
	result.resize(points.size())
	var order: Array[int] = []
	for index: int in mini(points.size(), boxes.size()):
		if boxes[index] != Vector2.ZERO:
			order.append(index)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return points[a].distance_squared_to(fleet) < points[b].distance_squared_to(fleet)
	)
	var taken: Array[Rect2] = [
		Rect2(fleet - Vector2.ONE * fleet_half, Vector2.ONE * fleet_half * 2.0)
	]
	if dot_half > 0.0:
		for point: Vector2 in points:
			taken.append(Rect2(point - Vector2.ONE * dot_half, Vector2.ONE * dot_half * 2.0))
	for index: int in order:
		var box: Vector2 = boxes[index]
		var point: Vector2 = points[index]
		for spot: Vector2 in [
			point + Vector2(gap, -box.y * 0.5),
			point + Vector2(-gap - box.x, -box.y * 0.5),
			point + Vector2(-box.x * 0.5, -gap - box.y),
			point + Vector2(-box.x * 0.5, gap)
		]:
			var rect: Rect2 = Rect2(spot, box)
			if bounds.encloses(rect) and not _overlaps(rect, taken):
				taken.append(rect)
				result[index] = rect
				break
	return result


static func _overlaps(rect: Rect2, taken: Array[Rect2]) -> bool:
	for other: Rect2 in taken:
		if other.intersects(rect):
			return true
	return false


func _port_name(index: int) -> String:
	if index < _spec.port_custom.size() and not _spec.port_custom[index].is_empty():
		return _spec.port_custom[index]
	if index < _spec.port_names.size() and _spec.port_names[index] != null:
		return _text(_spec.port_names[index])
	return ""


## 2×2 金框；回绕时在左右各补画一份（由地图区裁剪，同 1AD71 的 x−540 副本）。
func _draw_cursor(size: Vector2, unit: float) -> void:
	var area: Rect2 = _cursor_rect()
	var origin: Vector2 = camera.to_screen(area.position, size)
	var extent: Vector2 = area.size * size * camera.zoom
	var world: float = size.x * camera.zoom
	for offset: float in [0.0, -world, world]:
		var rect: Rect2 = Rect2(origin + Vector2(offset, 0.0), extent)
		if not rect.intersects(Rect2(Vector2.ZERO, size)):
			continue
		_overlay.draw_rect(rect.grow(unit), FRAME_SHADOW, false, 4.0 * unit)
		_overlay.draw_rect(rect, FRAME, false, 2.5 * unit)


## “全览”按钮的图形：四个角括号（不用文字，按钮只有图形）。
func _draw_fit_glyph(button: Button) -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, button.size).grow(-button.size.x * 0.28)
	var arm: float = rect.size.x * 0.32
	var width: float = maxf(2.0, button.size.x * 0.06)
	# 木钮上的图形用奶油色（深木底，同“+ −”的字色）。
	var ink: Color = UiSkinHd.CREAM
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = rect.position + rect.size * corner
		var sx: float = 1.0 if corner.x == 0.0 else -1.0
		var sy: float = 1.0 if corner.y == 0.0 else -1.0
		button.draw_polyline(
			PackedVector2Array([at + Vector2(sx * arm, 0), at, at + Vector2(0, sy * arm)]),
			ink,
			width
		)


func _layout() -> void:
	if not visible or _spec == null:
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	_scale = minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	var origin: Vector2 = safe.position + (safe.size - DESIGN * _scale) * 0.5
	_decor_dirty = true
	_build_under(origin, viewport)
	var area: Rect2 = DETAIL if _spec.detail else MAP
	_place(_surface, area, origin)
	_place(_overlay, area, origin)
	var count: int = _zoom_buttons.size()
	var column: Rect2 = Rect2(
		ZOOM_BUTTON.position,
		Vector2(ZOOM_BUTTON.size.x, count * ZOOM_BUTTON.size.y + (count - 1) * ZOOM_GAP)
	)
	_zoom_tag.visible = not _spec.detail
	_place(_zoom_tag, column.grow(PAD_ZOOM), origin)
	if _art != null and HdWidgets.has_cut(_art, "tag.paper"):
		_zoom_tag.add_theme_stylebox_override(
			&"panel", HdPaper.nine(_art, "tag.paper", 0.6, _scale)
		)
	for index: int in count:
		var button: Button = _zoom_buttons[index]
		button.visible = not _spec.detail
		var offset: Vector2 = Vector2(0, (ZOOM_BUTTON.size.y + ZOOM_GAP) * index)
		_place(button, Rect2(ZOOM_BUTTON.position + offset, ZOOM_BUTTON.size), origin)
		if _art != null:
			ParchmentSkin.button(button, _art, "step", _font(UiSkinHd.TITLE_SIZE))
		_set_font(button, UiSkinHd.TITLE_SIZE)
		_floor_touch(button)
	_place(_back, BUTTON, origin)
	if _art != null:
		ParchmentSkin.button(_back, _art, "primary", TextFit.font_size(26, _scale))
		_back.add_theme_stylebox_override(&"focus", HdKeyCell.frame(_scale, 4.0))
	_floor_touch(_back)
	_build_above(origin, viewport)
	_overlay.queue_redraw()


## 底层：压暗模糊（按视口直接摆，父节点可能是零尺寸容器）、羊皮纸大面板、地图区两道细墨线内框、
## 细图两侧花饰（罗盘玫瑰、比例尺花饰、鲸）。
func _build_under(origin: Vector2, viewport: Vector2) -> void:
	if is_instance_valid(_under):
		remove_child(_under)
		_under.queue_free()
	_under = Control.new()
	_under.name = "Under"
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_under)
	move_child(_under, 0)
	var shade: ColorRect = ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0, 0, 0, DIM)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = Shader.new()
	shader.code = PreferencesPanel.BLUR_SHADER
	var blur: ShaderMaterial = ShaderMaterial.new()
	blur.shader = shader
	blur.set_shader_parameter(&"dim", 1.0 - DIM)
	shade.material = blur
	_under.add_child(shade)
	shade.global_position = Vector2.ZERO
	shade.size = viewport
	var paper: Panel = Panel.new()
	paper.name = "Paper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _art != null:
		# 中心整张拉伸，不平铺（平铺在细图两侧大片纸面上会露出一格格接缝，定稿是整张纸）。
		var sheet: StyleBoxTexture = HdPaper.panel(_art, _scale, Vector2.ZERO)
		sheet.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sheet.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		paper.add_theme_stylebox_override(&"panel", sheet)
	_under.add_child(paper)
	_place(paper, PANEL, origin)
	var frame: Control = Control.new()
	frame.name = "MapFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.add_child(frame)
	var area: Rect2 = DETAIL if _spec.detail else MAP
	_place(frame, area.grow(FRAME_OUT), origin)
	frame.draw.connect(_draw_frame.bind(frame))
	if not _spec.detail:
		return
	for pair: Array in [
		["chart.compass_rose", DETAIL_COMPASS],
		["chart.scale_bar", DETAIL_SCALE],
		["chart.decor.whale_b", DETAIL_WHALE]
	]:
		var key: String = pair[0]
		var spot: Rect2 = pair[1]
		var texture: Texture2D = HdWidgets._texture(_art, key) if _art != null else null
		if texture == null:
			continue
		var ornament: TextureRect = TextureRect.new()
		ornament.name = "Ornament"
		ornament.texture = texture
		ornament.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ornament.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ornament.modulate = DECOR_INK
		ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_under.add_child(ornament)
		_place(ornament, spot, origin)


## 地图区内框：外圈一道、内圈一道细墨线（定稿帧 图-02）。
func _draw_frame(frame: Control) -> void:
	var width: float = maxf(1.0, roundf(1.5 * _scale))
	var outer: Rect2 = Rect2(Vector2.ZERO, frame.size)
	frame.draw_rect(outer, ParchmentSkin.INK, false, width)
	frame.draw_rect(outer.grow(-FRAME_GAP * _scale), ParchmentSkin.INK, false, width)


## 上层：卷轴标题（图标＋“航海图”，宽随字）与底边提示条。
func _build_above(origin: Vector2, viewport: Vector2) -> void:
	if is_instance_valid(_above):
		remove_child(_above)
		_above.queue_free()
	_above = Control.new()
	_above.name = "Above"
	_above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_above)
	var bar: PanelContainer = PanelContainer.new()
	bar.name = "Title"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _art != null:
		bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(_art, _scale, 75.0))
	_above.add_child(bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", roundi(12 * _scale))
	bar.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.icon_or_blank(_art, "info.sea_chart") if _art != null else null
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(TITLE_ICON, TITLE_ICON) * _scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var words: String = _text(_spec.title) if _spec.title != null else ""
	_title = HdWidgets.line(row, words, 28, ParchmentSkin.INK, _scale, true)
	_title.name = "TitleText"
	var wide: float = maxf(240.0 * _scale, bar.get_combined_minimum_size().x)
	bar.size = Vector2(wide, TITLE_HEIGHT * _scale).round()
	bar.position = (origin + Vector2(960.0 * _scale - wide * 0.5, TITLE_TOP * _scale)).round()
	_hints = HdKeyHints.new()
	_hints.steady = true
	_hints.follows_input = true
	_hints.drawn_caps = true
	_hints.min_width = 0.0
	_above.add_child(_hints)
	if _art != null:
		_hints.set_art(_art)
	_hints.show_hints(_hint_sets())
	_hints.fit(Rect2(Vector2.ZERO, viewport), _scale)


## 提示条三套（定稿帧 图-02、03、06）：全图写移动、看细图、缩放、全览、返回；细图只写“返回全图”。
func _hint_sets() -> Dictionary:
	var sets: Dictionary = {}
	var back: String = _text(TextRef.ui("common.back"))
	for pair: Array in [[&"keyboard", "keyboard"], [&"controller", "gamepad"]]:
		var kind: String = pair[1]
		var items: Array = []
		if _spec.detail:
			items.append(_cap(&"app_confirm", kind, _text(TextRef.ui("chart.hint.back_world"))))
		else:
			items.append(_pair(&"app_up", &"app_down", kind, ""))
			items.append(
				_pair(&"app_left", &"app_right", kind, _text(TextRef.ui("chart.hint.move")))
			)
			items.append(_cap(&"app_confirm", kind, _text(TextRef.ui("chart.hint.detail"))))
			items.append(
				_pair(&"app_page_up", &"app_page_down", kind, _text(TextRef.ui("chart.hint.zoom")))
			)
			items.append(_cap(&"app_menu", kind, _text(TextRef.ui("chart.hint.fit"))))
			items.append(_cap(&"app_cancel", kind, back))
		sets[pair[0]] = items
	var mouse: Array = []
	if _spec.detail:
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.click_back_world"))])
	else:
		mouse.append(["mouse_wheel", "", _text(TextRef.ui("chart.hint.zoom"))])
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.drag"))])
		mouse.append(["mouse_left", "", _text(TextRef.ui("chart.hint.click_detail"))])
		mouse.append(["mouse_right", "", back])
	sets[&"mouse"] = mouse
	return sets


func _cap(action: StringName, kind: String, words: String) -> Array:
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		action, kind, host.text_service if host != null else null
	)
	if caps.is_empty():
		return ["", "", words]
	return [caps[0][0], caps[0][1], words]


func _pair(first: StringName, second: StringName, kind: String, words: String) -> Array:
	var lead: Array = _cap(first, kind, "")
	var item: Array = _cap(second, kind, words)
	item.append_array([lead[0], lead[1]])
	return item


## 点按热区不低于 44 像素（缩放钮 1280 档只有 40，按中线上下撑开）。
func _floor_touch(button: Button) -> void:
	var least: float = 44.0
	if UiScale.touch_probe.call():
		least = maxf(least, 44.0 * UiScale.device_factor)
	for axis: int in 2:
		if button.size[axis] < least:
			button.position[axis] -= roundf((least - button.size[axis]) * 0.5)
			button.size[axis] = least


func _place(control: Control, rect: Rect2, origin: Vector2) -> void:
	control.position = origin + rect.position * _scale
	control.size = rect.size * _scale


## 登记逻辑字号，免得宿主换倍率时被 UiScale.rescale_controls 再放大一次（同 VoyageLogView）。
func _set_font(control: Control, units: float) -> void:
	var pixels: int = _font(units)
	control.add_theme_font_size_override(&"font_size", pixels)
	control.set_meta(&"ui_logical_font", pixels / UiScale.factor)


func _font(units: float) -> int:
	return ceili(units * 1.5 * _scale)


func _text(ref: TextRef) -> String:
	if host != null:
		return host.label(ref)
	return String(ref.id)
