# #424 用户验收：HD 标题画面把“显示偏好”收成右上角齿轮，按下功能不变；
# 悬停或聚焦时在齿轮下方显示“显示偏好”，键盘与手柄可用上下键选到。
# 10-26 用户要求统一（“残留的显示偏好入口没有改成齿轮”）：HD 下所有画面都是同一个右上角齿轮，
# 位置与尺寸一致，菜单里上下键可选到，不抢默认焦点；海战时不获焦点，方向键留给指令面板。
class_name PreferenceGear
extends RefCounted

const GEAR: Vector2 = Vector2(56, 56)
const TEXT: Vector2 = Vector2(132, 44)

var button: Button
var tip: PanelContainer
var on: bool = false
## 标题菜单要齿轮且可获焦点；HD 海战面板在场时（battle）也收成齿轮，但不抢面板的焦点。
var title: bool = false
var battle: bool = false
var _label: Label
var _art: ArtResolver
## 点过齿轮后提示收起，直到指针离开或焦点移走（#667 评审 10：设置页打开后提示不再挂在右上角）。
var _pressed: bool = false
## RC-278：最近一次输入是鼠标。用鼠标点“返回”关掉设置后，焦点会被还回齿轮；
## 这种焦点不是玩家用键盘、手柄移过来的，不该挂出提示，提示只跟悬停走。
var _pointer: bool = false


## 记最近一次输入的设备；鼠标一动就按悬停重算，指针离开后提示当场收起。
class InputWatch:
	extends Node
	var gear: PreferenceGear

	func _input(event: InputEvent) -> void:
		if gear == null:
			return
		if event is InputEventMouse or event is InputEventScreenTouch:
			gear._pointer = true
			# 按钮在 mouse_entered 之后才记悬停；延到本帧末尾按真实悬停重算。
			gear.update.call_deferred()
		elif (
			event is InputEventKey
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			if gear._pointer and event.is_pressed():
				gear._pointer = false


## RC-408：最近一次输入是鼠标或触屏；齿轮由指针点开时为真，协调器据此不把焦点还给齿轮。
func pointer_input() -> bool:
	return _pointer


func _init(target: Button, art: ArtResolver, host: Control) -> void:
	button = target
	MenuFocus.follow_pointer(button, func() -> bool: return title and not battle)
	_art = art
	tip = PanelContainer.new()
	tip.name = "PreferenceTip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_theme_stylebox_override(&"panel", UiSkin.box(art, &"hd2d.button.normal"))
	_label = Label.new()
	_label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	tip.add_child(_label)
	tip.hide()
	host.add_child(tip)
	var watch: InputWatch = InputWatch.new()
	watch.name = "PreferenceTipWatch"
	watch.gear = self
	host.add_child(watch)
	for shown: Signal in [button.mouse_entered, button.focus_entered]:
		shown.connect(update, CONNECT_DEFERRED)
	for gone: Signal in [button.mouse_exited, button.focus_exited]:
		gone.connect(_rearm, CONNECT_DEFERRED)
	button.pressed.connect(
		func() -> void:
			_pressed = true
			update()
	)


## gear 为真时显示齿轮；focusable 为假时（HD 海战）齿轮不获焦点，方向键留给指令面板。
## caption 是“显示偏好”的当前语言文案。
func apply(gear: bool, caption: String, focusable: bool = true) -> void:
	on = gear
	button.text = "" if gear else caption
	button.icon = UiSkinHd.icon_or_blank(_art, "verb.settings") if gear else null
	button.expand_icon = gear
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if gear:
		UiSkinHd.icon_only(button)
	else:
		for state: StringName in [
			&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
		]:
			button.remove_theme_stylebox_override(state)
	button.focus_mode = Control.FOCUS_ALL if gear and focusable else Control.FOCUS_NONE
	if button.focus_mode == Control.FOCUS_NONE and button.has_focus():
		button.release_focus()
	UiScale.touch_minimum(button, GEAR if gear else TEXT)
	_label.text = caption
	update()


## 标题菜单开合时由组合根调用；海战状态由 follow_battle 跟踪。HD 下一律是齿轮，只有海战时不获焦点。
func set_title(gear: bool, caption: String) -> void:
	title = gear
	apply(true, caption, not battle)


## 右上角齿轮的底边（离安全区顶）：与 game_ui_coordinator 摆放一致（上留 8、边长 GEAR）。
static func bottom() -> float:
	return UiScale.px(8) + UiScale.target(GEAR.y)


## 右上角齿轮占的横向宽度（含右侧留白与和顶栏的间隔）；满宽顶栏按此让出位置。
static func slot_width() -> float:
	return UiScale.target(GEAR.x) + UiScale.px(16 + 8)


## 每帧跟踪 HD 海战面板是否在场；有变化时返回 true，组合根据此重新 set_title 并重排。
func follow_battle(host: CombatViewHost) -> bool:
	var active: bool = (
		is_instance_valid(host)
		and is_instance_valid(host.battle_hud)
		and host.battle_hud.root.visible
	)
	if active == battle:
		return false
	battle = active
	return true


func update() -> void:
	# 悬停、焦点重算都延到帧末；那时齿轮或提示可能已随画面释放。
	if not is_instance_valid(tip) or not is_instance_valid(button):
		return
	tip.visible = (
		on
		and not _pressed
		and button.is_visible_in_tree()
		and ((button.has_focus() and not _pointer) or button.is_hovered())
	)
	place()


func _rearm() -> void:
	if not is_instance_valid(button):
		return
	if not button.has_focus() and not button.is_hovered():
		_pressed = false
	update()


## 提示贴在齿轮下方、与右缘对齐。
func place() -> void:
	if not tip.visible:
		return
	tip.reset_size()
	var anchor: Rect2 = button.get_global_rect()
	tip.position = Vector2(anchor.end.x - tip.size.x, anchor.end.y + UiScale.px(6))


static func preference_position(
	safe: Rect2, button_size: Vector2, protected: Array[Rect2]
) -> Vector2:
	var margin: float = UiScale.px(8)
	var left: float = maxf(margin, UiScale.px(UiSkin.SELECTION_GUTTER))
	var candidates: Array[Vector2] = [
		safe.position + Vector2(left, safe.size.y - button_size.y - margin),
		safe.position + Vector2(left, (safe.size.y - button_size.y) * 0.5),
		safe.position + Vector2(left, margin),
		safe.end - button_size - Vector2.ONE * margin
	]
	var best: Vector2 = candidates[0]
	var least: float = INF
	for point: Vector2 in candidates:
		var rect: Rect2 = Rect2(point, button_size)
		if not safe.encloses(rect):
			continue
		var area: float = 0.0
		for region: Rect2 in protected:
			area += rect.intersection(region).get_area()
		if area < least:
			least = area
			best = point
	return best
