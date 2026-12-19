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


## 每个循环独立持有；优先按值恢复，条目离表或禁用时取距原行最近的可用项。
class Cursor:
	var value: int = -1
	var row: int = -1

	func restore(menu: MenuSpec) -> void:
		if row < 0:
			return
		var nearest: int = -1
		for i: int in menu.options.size():
			var option: MenuOption = menu.options[i]
			if not option.enabled:
				continue
			if option.value == value:
				nearest = i
				break
			if nearest < 0 or absi(i - row) < absi(nearest - row):
				nearest = i
		menu.initial_focus = menu.options[nearest].value if nearest >= 0 else -1
		if menu is PickListSpec:
			(menu as PickListSpec).focus_value = menu.initial_focus

	func remember(menu: MenuSpec, selected: int) -> void:
		for i: int in menu.options.size():
			if menu.options[i].value == selected:
				value = selected
				row = i
				return

	func choose(ctx: FlowContext, menu: MenuSpec) -> Choice:
		restore(menu)
		var answer: Choice = await ctx.ui.choose(menu)
		if not answer.cancelled:
			remember(menu, answer.value)
		return answer
