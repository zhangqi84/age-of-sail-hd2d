class_name MenuFocus
extends RefCounted
## 普通菜单建完后的初始焦点（A2 城市 07）：MenuSpec.initial_focus 指定选项值时，焦点改落到那一行；
## 没指定、那行灰掉或不是逐行按钮（表格、存档列表等）时，保持 HdConfirmLayout.focus_default 的结果。


static func finish(ui: GameUi, menu: MenuSpec) -> void:
	ui._finish_build()
	var row: Button = button_for(ui, menu)
	if row != null:
		row.grab_focus()


## initial_focus 对应的那一行按钮；找不到或不可选时返回 null。
static func button_for(ui: GameUi, menu: MenuSpec) -> Button:
	if menu.initial_focus < 0 or is_instance_valid(ui._table_panel):
		return null
	var options: Array[MenuOption] = InfoWindow.buttons_of(menu)
	for index: int in mini(options.size(), ui._buttons.size()):
		if options[index].value == menu.initial_focus:
			var button: Button = ui._buttons[index]
			return null if button.disabled else button
	return null
