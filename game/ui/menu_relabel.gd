# RC-217：切换语言时让正开着的菜单当场换字：标题、选项、“返回”、确认框的是 / 否与底部提示。
# 列表面板、信息窗的表格内容不在此列，关掉重开时换字。
class_name MenuRelabel
extends RefCounted


## menu：这次 choose 的菜单；已经换成别的菜单或确认框时只重设通用按钮。
static func apply(ui: GameUi, menu: MenuSpec) -> void:
	var pages: A3Screens = A3Screens.of(ui)
	if pages.choice.visible:
		pages.choice.relabel()
		return
	if ui._kind == &"confirm" and ui._buttons.size() >= 2:
		ui._buttons[0].text = ui.label(TextRef.ui("common.yes"))
		ui._buttons[1].text = ui.label(TextRef.ui("common.no"))
	elif menu != null and menu.id == ui.menu_id:
		if menu.title != null and is_instance_valid(ui._title):
			ui._title.text = ui.label(menu.title)
		var options: Array[MenuOption] = InfoWindow.buttons_of(menu)
		for index: int in mini(options.size(), ui._buttons.size()):
			_row(ui, ui._buttons[index], options[index])
	if is_instance_valid(ui._gallery_button):
		ui._gallery_button.text = ui.label(TextRef.ui("gallery.menu_entry"))
	if is_instance_valid(ui._settings_button):
		ui._settings_button.text = ui.label(TextRef.ui("preferences.menu_entry"))
	for holder: Node in [ui._list, ui._menu_column]:
		for child: Node in holder.get_children():
			if child is Button and not ui._buttons.has(child):
				(child as Button).text = ui.label(TextRef.ui("common.back"))
	ui._update_hint()


## HD 设施行的附注（Note）和靠右的金额（Amount）是按钮的子控件，要分开重设，不能写回名字里。
static func _row(ui: GameUi, button: Button, option: MenuOption) -> void:
	var text: String = ui.label(option.label)
	if HdMenuLayout.art != null:
		# RC-020 余差：HD 版式排版时去掉原版字间空格（HdMenuLayout 同一规则）；存设置后重设字也要去，
		# 否则标题菜单“开    始    新    航    海”被撑开、行首全角空格让各行起点不齐。
		text = UiSkinHd.tighten(text)
	if option.note != null:
		var note: String = ui.label(option.note)
		button.set_meta(&"note_text", note)
		var shown: Label = button.get_node_or_null(^"Note") as Label
		if shown != null:
			shown.text = note
	button.text = _split_amount(text, button.get_node_or_null(^"Amount") as Label)


## 把行尾金额放回靠右标签，返回余下的名字；没有金额标签时原样返回（拆法同 UiSkinHd.dress_row）。
static func _split_amount(text: String, amount: Label) -> String:
	var found: RegExMatch = UiSkinHd._amount.search(text) if amount != null else null
	if found == null:
		return text
	amount.text = found.get_string(2)
	return found.get_string(1)
