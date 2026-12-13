# 留住父菜单的纸面、可见行和原选项值，不读回屏幕像素。副本没有脚本、焦点或原按钮的信号。
class_name HdMenuSnapshot
extends TextureRect

var menu_id: StringName
var selected: int
var rows: Dictionary[Button,int] = {}
var _content: Control
var _extent: Vector2


static func take(ui: GameUi, value: int) -> HdMenuSnapshot:
	var menu: MenuSpec = ui.navigation.menu
	if menu == null or menu.id != ui.menu_id or ui._buttons.is_empty():
		return null
	var box: Rect2 = ui._panel.get_global_rect()
	if not box.has_area():
		return null
	if ui._title.is_visible_in_tree():
		box = box.merge(ui._title.get_global_rect())
	var ghost: HdMenuSnapshot = HdMenuSnapshot.new()
	ghost.menu_id = ui.menu_id
	ghost.selected = value
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.position = box.position
	ghost.size = box.size
	ghost._extent = box.size
	ghost._content = Control.new()
	ghost._content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.add_child(ghost._content)
	ghost.resized.connect(ghost._resize)
	var paper: Panel = Panel.new()
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override(&"panel", ui._panel.get_theme_stylebox(&"panel"))
	ghost._content.add_child(paper)
	paper.position = ui._panel.global_position - box.position
	paper.size = ui._panel.size
	ghost._copy(ui._title)
	var options: Array[MenuOption] = InfoWindow.buttons_of(menu)
	for i: int in mini(options.size(), ui._buttons.size()):
		var row: Button = ui._buttons[i]
		if not ui._whole_button_visible(row):
			continue
		var shown: Button = ghost._copy(row) as Button
		if shown == null:
			continue
		var option: MenuOption = options[i]
		if option.value == value:
			shown.add_theme_stylebox_override(&"normal", row.get_theme_stylebox(&"focus"))
			shown.add_theme_color_override(&"font_color", row.get_theme_color(&"font_focus_color"))
		if option.enabled and not row.disabled:
			ghost.rows[shown] = option.value
	if is_instance_valid(ui._facility_back):
		ghost._copy(ui._facility_back)
	for child: Node in ui._menu_column.get_children():
		if child.name in [SeaSubPanel.NOTE_BOX, SeaSubPanel.RULE_NODE]:
			ghost._copy(child as Control)
	return ghost


func _resize() -> void:
	_content.scale = size / _extent


func _copy(source: Control) -> Control:
	if source == null or not source.is_visible_in_tree() or source.modulate.a == 0:
		return null
	var clone: Control = source.duplicate(0) as Control
	clone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clone.focus_mode = Control.FOCUS_NONE
	for child: Node in clone.find_children("*", "Control", true, false):
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(clone)
	clone.position = source.global_position - position
	clone.size = source.size
	return clone
