# 验收：无（A4 新-01 定稿帧：标题菜单；只换表现，菜单仍是 GameUi 的 app.title）
# 标题菜单换成羊皮纸竖排小面板：行首图标、深墨字、选中行金底加小三角；
# “回想”挪到“结束”之前；“设置”一行收起（右上角齿轮就是它）。
class_name TitleMenu
extends RefCounted

const MENU: StringName = &"app.title"
## 行高（1920 设计值）：五行加面板上下留白约 362。
const ROW: float = 62.0
const ROW_SIZE: int = 30
## 原版四项里“结束”的选项值。
const QUIT: int = 3


static func wants(ui: GameUi) -> bool:
	return ui.menu_id == MENU


## 换纸面；切图不全时不动（沿用原样式）。
static func dress(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if not HdSubPanel.dress(ui, art, k, ""):
		return false
	for button: Button in ui._buttons:
		button.custom_minimum_size.y = ROW * k
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(ROW_SIZE, k))
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
	if is_instance_valid(ui._settings_button):
		ui._settings_button.hide()
	var gallery: Button = ui._gallery_button
	if (
		is_instance_valid(gallery)
		and gallery.get_parent() == ui._list
		and ui._buttons.size() > QUIT
	):
		var quit: Button = ui._buttons[QUIT]
		# RC-344：换装随每次排版重跑；“回想”已在“结束”之前时不再挪，否则第二次排版又把它挪回“结束”之后，
		# 两行随排版来回对调，点到的行与看到的字对不上。
		if (
			quit != gallery
			and quit != ui._settings_button
			and quit.get_parent() == ui._list
			and gallery.get_index() > quit.get_index()
		):
			ui._list.move_child(gallery, quit.get_index())
	return true
