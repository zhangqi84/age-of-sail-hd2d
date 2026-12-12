class_name MenuSpec
extends RefCounted
var id: StringName
var title: TextRef
var options: Array[MenuOption] = []
var cancellable: bool = true
## 表现附带数据（只给界面层画图用，规则不读）。被袭三选（combat.encounter）带：
## "line" 敌方开场白 TextRef（817/818/819，含参数），"speaker_id" 敌方提督人物 id（A2 海上 12）。
var context: Dictionary = {}
## 打开时焦点落在哪个选项值上（A2 城市 07：子画面关闭后回到原行）；-1 表示照常落在第一个可用行。
## 只给界面层用，规则不读；不影响其他菜单的默认焦点。
var initial_focus: int = -1


static func make(key: StringName, entries: Array[MenuOption] = []) -> MenuSpec:
	var menu: MenuSpec = MenuSpec.new()
	menu.id = key
	menu.title = TextRef.ui("menu." + String(key))
	menu.options = entries.duplicate()
	return menu
